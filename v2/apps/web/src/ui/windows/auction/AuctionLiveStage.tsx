/**
 * Live bidding showcase orchestrator combining `AuctionLiveFloor`, `AuctionBidConsole`,
 * and collapsible `AuctionLotsManifest` (`V13` A3/A4/A6).
 *
 * Keeps all authoritative bid-step, draft-clearing, and Consignor Spectator lock rules
 * centralized with zero repeated per-row bid buttons and <= 1 antique-gold Commit CTA.
 */

import { useEffect, useState } from "react";
import type { AuctionLotDto } from "@ttd/bridge-types";
import {
  dispatchWindowCommand,
  formatLt,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  AUCTION_DISABLED_CONTROL_STYLE,
  auctionBidDraftKey,
  canBidOnAuctionLot,
  computeAuctionDefaultBid,
} from "./auction_helpers.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { computeEffectiveAuctionMinBid } from "./auction_logic.js";
import { AuctionLiveFloor } from "./AuctionLiveFloor.js";
import { AuctionBidConsole } from "./AuctionBidConsole.js";
import { AuctionLotsManifest } from "./AuctionLotsManifest.js";

export { computeEffectiveAuctionMinBid };

/** Clamps and floors a raw bid draft to an integer Spirit Stone amount (`>= effectiveMin`, supporting legal all-in bids). */
export function sanitizeAuctionBidAmount(
  rawDraft: string | undefined,
  defaultBid: number,
  currentBid?: number,
  playerBalance?: number,
  reserveLt?: number,
  hasLeader?: boolean,
): number {
  const parsed = Number(rawDraft);
  const minInt = computeEffectiveAuctionMinBid(defaultBid, currentBid, playerBalance, reserveLt, hasLeader);
  if (!Number.isFinite(parsed)) return minInt;
  return Math.max(minInt, Math.floor(parsed));
}

/** Composite lot identity `${lot.lot_id}:${lot.item_id || idx}` (`IC-W14-M4-05`). */
export function buildAuctionLotCompositeId(
  lot: Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx: number,
): string {
  return `${lot.lot_id}:${lot.item_id || idx}`;
}

/** Session-scoped composite key for rows and `bidDrafts` (`IC-W14-M4-05`, unified with `auctionBidDraftKey`). */
export function buildAuctionLotDraftKey(
  auctionId: string,
  lot: Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx: number,
): string {
  return auctionBidDraftKey(auctionId, lot, idx);
}

/** Returns draft keys that became strictly lower than `defaultBid` while unfocused (`RC8C-P1-04`). */
export function findStaleAuctionBidDraftKeys(
  bidDrafts: Readonly<Record<string, string>>,
  entries: readonly { readonly draftKey: string; readonly defaultBid: number }[],
  focusedDraftKey: string | null,
): string[] {
  const stale: string[] = [];
  for (const entry of entries) {
    if (entry.draftKey === focusedDraftKey) continue;
    const raw = bidDrafts[entry.draftKey];
    if (raw === undefined) continue;
    const parsed = Number(raw);
    if (!Number.isFinite(parsed) || Math.floor(parsed) < Math.floor(entry.defaultBid)) {
      stale.push(entry.draftKey);
    }
  }
  return stale;
}

export type ExtendedAuctionLotDto = AuctionLotDto & {
  readonly leader_name?: string | null;
};

export interface AuctionSessionHeaderInfo {
  readonly place_name: string;
  readonly year: number;
  readonly season: number;
  readonly status: string;
  readonly is_great_seat?: boolean;
}

export interface AuctionLiveStageProps {
  readonly lots: readonly ExtendedAuctionLotDto[];
  readonly activeAuctionId: string;
  readonly activeSession?: AuctionSessionHeaderInfo | null;
  readonly spotlightLotId: string;
  readonly onSelectSpotlight: (lotId: string) => void;
  readonly bidDrafts: Readonly<Record<string, string>>;
  readonly onChangeBidDraft: (draftKey: string, raw: string) => void;
  readonly onClearBidDraft?: (draftKey: string) => void;
  readonly busyCmd: boolean;
  readonly playerEntered?: boolean;
  readonly canEnterSession?: boolean;
  readonly sessionWatched?: boolean;
  readonly playerBalance?: number;
  readonly reservedFeeLt?: number;
  readonly stoneMode?: "plain" | "graded";
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: "auction_bid" | "auction_won",
    winBurst?: boolean,
  ) => Promise<boolean>;
}

/** Builds the canonical session-watch command shared by `AuctionMetaBar` and live floor controls. */
export function buildWatchAuctionCommand(auctionId: string, firstLotId: string | null) {
  return {
    kind: "auction_extra_op" as const,
    op: "watch_auction" as const,
    auction_id: auctionId,
    lot_id: firstLotId,
    bid_lt: null,
  };
}

/** Orchestrates the 50/50 floor, active-lot gold bidding console, and collapsible manifest. */
export function AuctionLiveStage({
  lots,
  activeAuctionId,
  activeSession,
  spotlightLotId,
  onSelectSpotlight,
  bidDrafts,
  onChangeBidDraft,
  onClearBidDraft,
  busyCmd,
  playerEntered,
  canEnterSession = true,
  playerBalance,
  reservedFeeLt = 0,
  stoneMode = "plain",
  lang,
  onRunAction,
}: AuctionLiveStageProps) {
  const [focusedDraftKey, setFocusedDraftKey] = useState<string | null>(null);

  const liveLotIndex = lots.findIndex((l) => l.status === "live" || l.status === "active");
  const liveCompositeId =
    liveLotIndex >= 0 && lots[liveLotIndex] !== undefined
      ? buildAuctionLotCompositeId(lots[liveLotIndex], liveLotIndex)
      : "";

  const featuredIndex = (() => {
    const byComp = lots.findIndex((l, i) => buildAuctionLotCompositeId(l, i) === spotlightLotId);
    if (byComp >= 0) return byComp;
    const byId = lots.findIndex((l) => l.lot_id === spotlightLotId);
    if (byId >= 0) return byId;
    if (liveLotIndex >= 0) return liveLotIndex;
    return lots.length > 0 ? 0 : -1;
  })();

  const featuredLot = featuredIndex >= 0 ? (lots[featuredIndex] ?? null) : null;
  const featuredCompositeId =
    featuredLot !== null ? buildAuctionLotCompositeId(featuredLot, featuredIndex) : "";
  const entryBlocked = playerEntered === false;

  useEffect(() => {
    if (onClearBidDraft === undefined) return;
    const entries = lots.map((lot, idx) => {
      const lotHasLeader = lot.leader_id !== null && lot.leader_id.trim().length > 0;
      return {
        draftKey: buildAuctionLotDraftKey(activeAuctionId, lot, idx),
        defaultBid: computeEffectiveAuctionMinBid(
          computeAuctionDefaultBid(lot),
          lot.current_bid_lt,
          playerBalance,
          lot.reserve_lt,
          lotHasLeader,
        ),
      };
    });
    const staleKeys = findStaleAuctionBidDraftKeys(bidDrafts, entries, focusedDraftKey);
    for (const key of staleKeys) {
      onClearBidDraft(key);
    }
  }, [activeAuctionId, bidDrafts, focusedDraftKey, lots, onClearBidDraft, playerBalance]);

  const draftKey =
    featuredLot !== null ? buildAuctionLotDraftKey(activeAuctionId, featuredLot, featuredIndex) : "";
  const featuredHasLeader =
    featuredLot !== null && featuredLot.leader_id !== null && featuredLot.leader_id.trim().length > 0;
  const defaultBid = featuredLot !== null ? computeAuctionDefaultBid(featuredLot) : 0;
  const minBidVal =
    featuredLot !== null
      ? computeEffectiveAuctionMinBid(
          defaultBid,
          featuredLot.current_bid_lt,
          playerBalance,
          featuredLot.reserve_lt,
          featuredHasLeader,
        )
      : 0;
  const bidDraft = draftKey.length > 0 ? (bidDrafts[draftKey] ?? String(minBidVal)) : "";
  const clampedBidVal =
    featuredLot !== null
      ? sanitizeAuctionBidAmount(
          bidDraft,
          defaultBid,
          featuredLot.current_bid_lt,
          playerBalance,
          featuredLot.reserve_lt,
          featuredHasLeader,
        )
      : 0;

  const isLive =
    featuredLot !== null &&
    !entryBlocked &&
    liveCompositeId.length > 0 &&
    featuredCompositeId === liveCompositeId &&
    featuredLot.status !== "sold" &&
    featuredLot.status !== "unsold" &&
    featuredLot.status !== "pending";
  const lot = featuredLot;
  const isConsignorSpectator = isLive && lot !== null && lot.is_player_consigned === true;
  const bidEligible = lot !== null && canBidOnAuctionLot(isLive, lot.is_player_consigned === true);
  const cannotAffordMin =
    bidEligible &&
    typeof playerBalance === "number" &&
    Number.isFinite(playerBalance) &&
    Math.floor(playerBalance) < minBidVal;
  const canBid = bidEligible && !cannotAffordMin;

  const notLiveTitle = entryBlocked
    ? !canEnterSession && activeSession != null
      ? uiText(
          lang,
          `Travel to ${activeSession.place_name} to enter this auction session.`,
          `Hãy tới ${activeSession.place_name} để vào phiên đấu giá này.`,
          `请前往${activeSession.place_name}入场参加此场拍卖。`,
        )
      : uiText(lang, "Enter this auction session before bidding.", "Hãy vào phiên đấu giá trước khi đặt giá.", "请先入场再参与竞拍。")
    : !isLive
      ? uiText(lang, "Only the active live lot accepts bids or passes.", "Chỉ lô đang đấu giá trực tiếp mới nhận đặt giá hoặc bỏ qua.", "仅当前正在竞拍的拍品可出价或弃拍。")
      : undefined;
  const bidBlockedTitle = isConsignorSpectator
    ? uiText(lang, "Consignor Spectator — you cannot bid on your own consigned lot.", "Bạn ký gửi lô này — không thể tự đặt giá.", "您寄售了此拍品，无法自行出价。")
    : cannotAffordMin
      ? lot !== null && lot.current_bid_lt <= 0
        ? uiText(
            lang,
            `Requires ${formatLt(minBidVal, lang, stoneMode)} reserve`,
            `Cần đủ ${formatLt(minBidVal, lang, stoneMode)} giá sàn`,
            `需满足 ${formatLt(minBidVal, lang, stoneMode)} 起拍价`,
          )
        : uiText(
            lang,
            `Requires ${formatLt(minBidVal, lang, stoneMode)}`,
            `Cần tối thiểu ${formatLt(minBidVal, lang, stoneMode)}`,
            `需至少 ${formatLt(minBidVal, lang, stoneMode)}`,
          )
      : notLiveTitle;

  const handleBid = (amount: number): void => {
    if (featuredLot === null) return;
    onChangeBidDraft(draftKey, String(amount));
    void onRunAction(
      () =>
        dispatchWindowCommand({
          kind: "auction_bid",
          auction_id: activeAuctionId,
          lot_id: featuredLot.lot_id,
          bid_lt: amount,
        }),
      "auction_bid",
    ).then((ok) => {
      if (ok) onClearBidDraft?.(draftKey);
    });
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      <AuctionLiveFloor
        featuredLot={lot}
        featuredIndex={featuredIndex}
        totalLots={lots.length}
        stoneMode={stoneMode}
        lang={lang}
      />

      {isConsignorSpectator && (
        <div
          style={{
            padding: "5px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-row-paper-sel)",
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-ink-dark)",
          }}
          data-testid="auction-consignor-spectator-banner"
        >
          {uiText(
            lang,
            "Consignor Spectator — you consigned this lot; self-bidding is disabled while rivals compete.",
            "Chế độ Quan Sát Ký Gửi — bạn là người ký gửi lô này; không thể tự đặt giá khi khách khác đấu giá.",
            "寄售观拍模式——此拍品为您寄售，竞价期间不可自行出价。",
          )}
        </div>
      )}

      <AuctionBidConsole
        lot={lot}
        minBidVal={minBidVal}
        {...(playerBalance !== undefined ? { playerBalance } : {})}
        reservedFeeLt={reservedFeeLt}
        cannotAffordMin={cannotAffordMin}
        stoneMode={stoneMode}
        lang={lang}
        actionsSlot={
          lot !== null && (() => {
            const bidCtrlDisabled = busyCmd || !canBid || activeAuctionId.length === 0;
            const passCtrlDisabled = busyCmd || !isLive || activeAuctionId.length === 0;
            const bidMinTip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: "ui:auction:bid_min",
              disabled: bidBlockedTitle === undefined,
              placement: "top-left",
              inlineFallback: bidBlockedTitle !== undefined
                ? buildInlineTooltip("ui:auction:bid_min", uiText(lang, "Bid Min", "Đặt tối thiểu", "最低出价"), bidBlockedTitle)
                : undefined,
            });
            const jump15Tip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: "ui:auction:jump_15",
              placement: "top-left",
              inlineFallback: buildInlineTooltip(
                "ui:auction:jump_15",
                uiText(lang, "Jump Bid +15%", "Nhảy giá +15%", "加价 +15%"),
                bidBlockedTitle ?? uiText(lang, "Jump bid +15% over current price.", "Nhảy giá +15%.", "加价 +15%。"),
              ),
            });
            const jump30Tip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: "ui:auction:jump_30",
              placement: "top-left",
              inlineFallback: buildInlineTooltip(
                "ui:auction:jump_30",
                uiText(lang, "Jump Bid +30%", "Nhảy giá +30%", "加价 +30%"),
                bidBlockedTitle ?? uiText(lang, "Jump bid +30% over current price.", "Nhảy giá +30%.", "加价 +30%。"),
              ),
            });
            const placeBidTip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: "ui:auction:place_bid",
              disabled: bidBlockedTitle === undefined,
              placement: "top-left",
              inlineFallback: bidBlockedTitle !== undefined
                ? buildInlineTooltip("ui:auction:place_bid", uiText(lang, "Place Bid", "Đặt giá", "出价"), bidBlockedTitle)
                : undefined,
            });
            const proxyBidTip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: "ui:auction:proxy_bid",
              disabled: bidBlockedTitle === undefined,
              placement: "top-left",
              inlineFallback: bidBlockedTitle !== undefined
                ? buildInlineTooltip("ui:auction:proxy_bid", uiText(lang, "Proxy Max", "Ủy thác", "代理最高"), bidBlockedTitle)
                : undefined,
            });
            const passLotTip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: "ui:auction:pass_lot",
              disabled: notLiveTitle === undefined,
              placement: "top-left",
              inlineFallback: notLiveTitle !== undefined
                ? buildInlineTooltip("ui:auction:pass_lot", uiText(lang, "Pass Lot", "Bỏ qua", "弃拍"), notLiveTitle)
                : undefined,
            });
            return (
            <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
              <span {...bidMinTip} style={{ display: "inline-flex" }}>
                <button
                  type="button"
                  className="ttd-btn-gold"
                  disabled={bidCtrlDisabled}
                  style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                  data-testid="btn-auction-bid-min"
                  onClick={() => handleBid(minBidVal)}
                >
                  {uiText(
                    lang,
                    `Bid Min (${formatLt(minBidVal, lang, stoneMode)})`,
                    `Đặt tối thiểu (${formatLt(minBidVal, lang, stoneMode)})`,
                    `最低出价 (${formatLt(minBidVal, lang, stoneMode)})`,
                  )}
                </button>
              </span>

              <span {...jump15Tip} style={{ display: "inline-flex" }}>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  disabled={bidCtrlDisabled}
                  style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                  data-testid="btn-auction-jump-15"
                  onClick={() => {
                    void onRunAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "auction_extra_op",
                          op: "auction_jump_bid",
                          auction_id: activeAuctionId,
                          lot_id: lot.lot_id,
                          bid_lt: 0.15,
                        }),
                      "auction_bid",
                    ).then((ok) => {
                      if (ok) onClearBidDraft?.(draftKey);
                    });
                  }}
                >
                  +15%
                </button>
              </span>
              <span {...jump30Tip} style={{ display: "inline-flex" }}>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  disabled={bidCtrlDisabled}
                  style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                  data-testid="btn-auction-jump-30"
                  onClick={() => {
                    void onRunAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "auction_extra_op",
                          op: "auction_jump_bid",
                          auction_id: activeAuctionId,
                          lot_id: lot.lot_id,
                          bid_lt: 0.3,
                        }),
                      "auction_bid",
                    ).then((ok) => {
                      if (ok) onClearBidDraft?.(draftKey);
                    });
                  }}
                >
                  +30%
                </button>
              </span>

              <label style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                <span>{uiText(lang, "Custom:", "Tự nhập:", "自定：")}</span>
                <input
                  type="number"
                  min={minBidVal}
                  step={1}
                  value={bidDraft}
                  disabled={!canBid}
                  className="ttd-input"
                  style={{ width: 92, height: 28, padding: "2px 6px", ...(!canBid ? { opacity: 0.52, cursor: "not-allowed" } : {}) }}
                  aria-label={`Bid for ${lot.name}`}
                  onFocus={() => setFocusedDraftKey(draftKey)}
                  onChange={(ev) => onChangeBidDraft(draftKey, ev.target.value)}
                  onBlur={() => {
                    setFocusedDraftKey((prev) => (prev === draftKey ? null : prev));
                    onChangeBidDraft(draftKey, String(clampedBidVal));
                  }}
                />
              </label>

              <span {...placeBidTip} style={{ display: "inline-flex" }}>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  disabled={bidCtrlDisabled}
                  style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                  onClick={() => handleBid(clampedBidVal)}
                >
                  {uiText(lang, `Place Bid (${formatLt(clampedBidVal, lang, stoneMode)})`, "Đặt giá", "出价")}
                </button>
              </span>

              <span {...proxyBidTip} style={{ display: "inline-flex" }}>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  disabled={bidCtrlDisabled}
                  style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                  onClick={() => {
                    onChangeBidDraft(draftKey, String(clampedBidVal));
                    void onRunAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "auction_extra_op",
                          op: "auction_proxy_bid",
                          auction_id: activeAuctionId,
                          lot_id: lot.lot_id,
                          bid_lt: clampedBidVal,
                        }),
                      "auction_bid",
                    ).then((ok) => {
                      if (ok) onClearBidDraft?.(draftKey);
                    });
                  }}
                >
                  {uiText(lang, "Proxy Max", "Ủy thác", "代理最高")}
                </button>
              </span>

              <span {...passLotTip} style={{ display: "inline-flex" }}>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  disabled={passCtrlDisabled}
                  style={passCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                  onClick={() =>
                    void onRunAction(() =>
                      dispatchWindowCommand({
                        kind: "auction_pass",
                        auction_id: activeAuctionId,
                        lot_id: lot.lot_id,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Pass Lot", "Bỏ qua", "弃拍")}
                </button>
              </span>

              {lot.is_player_consigned && lot.status === "pending" && (
                <button
                  type="button"
                  className="ttd-wood-btn"
                  disabled={busyCmd || activeAuctionId.length === 0}
                  style={busyCmd || activeAuctionId.length === 0 ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                  onClick={() =>
                    void onRunAction(() =>
                      dispatchWindowCommand({
                        kind: "auction_cancel_consign",
                        auction_id: activeAuctionId,
                        lot_id: lot.lot_id,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Cancel Consign", "Hủy ký gửi", "撤回寄售")}
                </button>
              )}
            </div>
            );
          })()
        }
      />

      <AuctionLotsManifest
        lots={lots}
        activeAuctionId={activeAuctionId}
        liveCompositeId={liveCompositeId}
        featuredCompositeId={featuredCompositeId}
        entryBlocked={entryBlocked}
        stoneMode={stoneMode}
        onSelectSpotlight={onSelectSpotlight}
        lang={lang}
      />
    </div>
  );
}
