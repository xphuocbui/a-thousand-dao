/**
 * Live bidding showcase orchestrator combining `AuctionLiveFloor`, `AuctionBidConsole`,
 * `AuctionLotsManifest`, `AuctionBidLogSection`, and `AuctionSettlementViews` (`V13` + Wave 25b).
 *
 * Uses CSS custom properties from `rosewood.css` and Rosewood hover tooltips.
 */

import { useEffect, useMemo, useState } from "react";
import type { AuctionLotDto, ItemCardDto } from "@ttd/bridge-types";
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
import {
  buildSkipToNextStarredCommand,
  buildWatchLotCommand,
  collectUpcomingStarredLotIds,
  computeAuctionJumpBidAmount,
  computeAuctionSettlementSummary,
  computeEffectiveAuctionMinBid,
  findNextStarredLotIndex,
  isAuctionAllInEligible,
  isAuctionLotStarred,
  isPlayerAuctionLeader,
  loadPersistedAuctionStars,
  parseAuctionBidLogLine,
  sanitizeAuctionBidAmount,
  savePersistedAuctionStars,
  type AuctionBidLogEntry,
  type ExtendedAuctionLotDto,
} from "./auction_logic.js";
import { useModalEscLayer } from "../../overlays/modal_focus.js";
import { AuctionBidConsole } from "./AuctionBidConsole.js";
import { AuctionBidLogSection } from "./AuctionBidLogSection.js";
import { AuctionLiveFloor } from "./AuctionLiveFloor.js";
import { AuctionLotsManifest } from "./AuctionLotsManifest.js";
import { AuctionFinalSummaryCard, AuctionLotSettledCard } from "./AuctionSettlementViews.js";

export { computeEffectiveAuctionMinBid, sanitizeAuctionBidAmount, type ExtendedAuctionLotDto };

/** Composite lot identity `${lot.lot_id}:${lot.item_id || idx}` (`IC-W14-M4-05`). */
export function buildAuctionLotCompositeId(lot: Pick<AuctionLotDto, "lot_id" | "item_id">, idx: number): string {
  return `${lot.lot_id}:${lot.item_id || idx}`;
}

/** Session-scoped composite key for rows and `bidDrafts` (`IC-W14-M4-05`). */
export function buildAuctionLotDraftKey(auctionId: string, lot: Pick<AuctionLotDto, "lot_id" | "item_id">, idx: number): string {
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
    if (!Number.isFinite(parsed) || Math.floor(parsed) < Math.floor(entry.defaultBid)) stale.push(entry.draftKey);
  }
  return stale;
}

export interface AuctionSessionHeaderInfo {
  readonly place_name: string;
  readonly year: number;
  readonly season: number;
  readonly status: string;
  readonly is_great_seat?: boolean;
  readonly sealed_screen?: boolean | null;
  readonly specialty_categories?: readonly string[] | null;
  readonly specialty?: string | null;
  readonly route_eta_seasons?: number | null;
  readonly is_grand_venue?: boolean | null;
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
  readonly dataSealedScreen?: boolean;
  readonly canEnterSession?: boolean;
  readonly sessionWatched?: boolean;
  readonly playerBalance?: number;
  readonly playerId?: string | null;
  readonly equippedItems?: readonly ItemCardDto[];
  readonly reservedFeeLt?: number;
  readonly stoneMode?: "plain" | "graded";
  readonly lang: UiLang;
  readonly onFinishAuction?: () => void;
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

/** Orchestrates the 50/50 floor, active-lot gold console, settlement views, manifest & bid log. */
const EMPTY_EQUIPPED: readonly ItemCardDto[] = [];
export function AuctionLiveStage({
  lots, activeAuctionId, activeSession, spotlightLotId, onSelectSpotlight,
  bidDrafts, onChangeBidDraft, onClearBidDraft, busyCmd, playerEntered,
  dataSealedScreen, canEnterSession = true, sessionWatched = false, playerBalance, playerId = null,
  equippedItems = EMPTY_EQUIPPED, reservedFeeLt = 0, stoneMode = "plain", lang,
  onFinishAuction, onRunAction,
}: AuctionLiveStageProps) {
  const [focusedDraftKey, setFocusedDraftKey] = useState<string | null>(null);
  const [starredIds, setStarredIds] = useState<ReadonlySet<string>>(() => loadPersistedAuctionStars(activeAuctionId));
  const [localProxyByLot, setLocalProxyByLot] = useState<Readonly<Record<string, number>>>({});
  const [localLogByLot, setLocalLogByLot] = useState<Readonly<Record<string, readonly AuctionBidLogEntry[]>>>({});
  const [showFinalSummary, setShowFinalSummary] = useState(false);
  const [armedJumpPct, setArmedJumpPct] = useState<0.15 | 0.3 | null>(null);

  useEffect(() => {
    setStarredIds(loadPersistedAuctionStars(activeAuctionId));
    setShowFinalSummary(false);
    setArmedJumpPct(null);
  }, [activeAuctionId]);
  useModalEscLayer(() => setArmedJumpPct(null), armedJumpPct !== null);

  const liveLotIndex = lots.findIndex((l) => l.status === "live" || l.status === "active");
  const liveCompositeId = liveLotIndex >= 0 && lots[liveLotIndex] !== undefined ? buildAuctionLotCompositeId(lots[liveLotIndex], liveLotIndex) : "";
  const featuredIndex = (() => {
    const byComp = lots.findIndex((l, i) => buildAuctionLotCompositeId(l, i) === spotlightLotId);
    if (byComp >= 0) return byComp;
    const byId = lots.findIndex((l) => l.lot_id === spotlightLotId);
    if (byId >= 0) return byId;
    return liveLotIndex >= 0 ? liveLotIndex : lots.length > 0 ? 0 : -1;
  })();
  const featuredLot = featuredIndex >= 0 ? (lots[featuredIndex] ?? null) : null;
  const featuredCompositeId = featuredLot !== null ? buildAuctionLotCompositeId(featuredLot, featuredIndex) : "";
  const entryBlocked = playerEntered === false;
  const sealedScreen = typeof activeSession?.sealed_screen === "boolean" ? activeSession.sealed_screen : dataSealedScreen === true;

  useEffect(() => {
    if (onClearBidDraft === undefined) return;
    const entries = lots.map((lot, idx) => ({
      draftKey: buildAuctionLotDraftKey(activeAuctionId, lot, idx),
      defaultBid: computeEffectiveAuctionMinBid(computeAuctionDefaultBid(lot), lot.current_bid_lt, playerBalance, lot.reserve_lt, lot.leader_id !== null && lot.leader_id.trim().length > 0),
    }));
    for (const key of findStaleAuctionBidDraftKeys(bidDrafts, entries, focusedDraftKey)) onClearBidDraft(key);
  }, [activeAuctionId, bidDrafts, focusedDraftKey, lots, onClearBidDraft, playerBalance]);

  const draftKey =
    featuredLot !== null ? buildAuctionLotDraftKey(activeAuctionId, featuredLot, featuredIndex) : "";
  const featuredHasLeader =
    featuredLot !== null && featuredLot.leader_id !== null && featuredLot.leader_id.trim().length > 0;
  const defaultBid = featuredLot !== null ? computeAuctionDefaultBid(featuredLot) : 0;
  const minBidVal = featuredLot !== null ? computeEffectiveAuctionMinBid(defaultBid, featuredLot.current_bid_lt, playerBalance, featuredLot.reserve_lt, featuredHasLeader) : 0;
  const bidDraft = draftKey.length > 0 ? (bidDrafts[draftKey] ?? String(minBidVal)) : "";
  const clampedBidVal = featuredLot !== null ? sanitizeAuctionBidAmount(bidDraft, defaultBid, featuredLot.current_bid_lt, playerBalance, featuredLot.reserve_lt, featuredHasLeader) : 0;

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
  const isPlayerLeading = isLive && isPlayerAuctionLeader(lot, playerId);
  const bidEligible = lot !== null && canBidOnAuctionLot(isLive, lot.is_player_consigned === true) && !isPlayerLeading;
  const cannotAffordMin =
    bidEligible &&
    typeof playerBalance === "number" &&
    Number.isFinite(playerBalance) &&
    Math.floor(playerBalance) < minBidVal;
  const canBid = bidEligible && !cannotAffordMin;

  useEffect(() => {
    setArmedJumpPct(null);
  }, [lot?.lot_id, lot?.current_bid_lt, isLive]);

  const allInEligible =
    lot !== null &&
    isAuctionAllInEligible({
      isLive,
      isConsignor: isConsignorSpectator,
      leaderId: lot.leader_id,
      playerId,
      currentBidLt: lot.current_bid_lt,
      playerBalance,
    });
  const nextStarredIdx = findNextStarredLotIndex(lots, featuredIndex, starredIds, sessionWatched);
  const upcomingStarredLotIds = collectUpcomingStarredLotIds(lots, featuredIndex, starredIds, sessionWatched);
  const featuredStarred = lot !== null && isAuctionLotStarred(lot, featuredCompositeId, starredIds, sessionWatched);
  const canSkipToStarred = isLive && lot !== null && !featuredStarred && nextStarredIdx >= 0;

  const settlementSummary = useMemo(() => computeAuctionSettlementSummary(lots, playerId), [lots, playerId]);
  const allLotsSettled = lots.length > 0 && lots.every((l) => l.status === "sold" || l.status === "unsold");
  const sessionSettled = activeSession?.status.toLowerCase() === "settled" || allLotsSettled;
  const featuredSettledRow =
    lot !== null && (lot.status === "sold" || lot.status === "unsold") ? (settlementSummary.rows[featuredIndex] ?? null) : null;

  const mergedLogEntries = useMemo<readonly AuctionBidLogEntry[]>(() => {
    if (lot === null) return [];
    if (Array.isArray(lot.bid_log) && lot.bid_log.length > 0) return lot.bid_log;
    if (Array.isArray(lot.live_log) && lot.live_log.length > 0) return lot.live_log.map((line, i) => parseAuctionBidLogLine(line, i));
    const local = localLogByLot[lot.lot_id] ?? [];
    if (local.length > 0) return local;
    if (lot.current_bid_lt > 0 && lot.leader_id !== null) {
      return [{ bidder_id: lot.leader_id, bidder_name: lot.leader_name ?? null, amount: lot.current_bid_lt, opening: true }];
    }
    return [];
  }, [localLogByLot, lot]);

  const spiteBidCount =
    lot?.spite_bid_count ??
    (mergedLogEntries.filter((e) => e.spite_bid === true).length || (lot?.spite_bid === true ? 1 : 0));
  const spiteBidActive = lot?.spite_bid_active === true || lot?.spite_bid === true || spiteBidCount > 0;
  const proxyMaxBid = lot !== null ? (lot.proxy_max_bid ?? localProxyByLot[lot.lot_id] ?? 0) : 0;
  const proxyActive =
    lot !== null &&
    proxyMaxBid > 0 &&
    (lot.proxy_active ?? (proxyMaxBid >= lot.current_bid_lt && (playerId === null || lot.leader_id === playerId)));

  const notLiveTitle = entryBlocked
    ? !canEnterSession && activeSession != null
      ? uiText(lang, `Travel to ${activeSession.place_name} to enter this auction session.`, `Hãy tới ${activeSession.place_name} để vào phiên đấu giá này.`, `请前往${activeSession.place_name}入场参加此场拍卖。`)
      : uiText(lang, "Enter this auction session before bidding.", "Hãy vào phiên đấu giá trước khi đặt giá.", "请先入场再参与竞拍。")
    : !isLive
      ? uiText(lang, "Only the active live lot accepts bids or passes.", "Chỉ lô đang đấu giá trực tiếp mới nhận đặt giá hoặc bỏ qua.", "仅当前正在竞拍的拍品可出价或弃拍。")
      : undefined;
  const bidBlockedTitle = isConsignorSpectator
    ? uiText(lang, "Consignor Spectator — you cannot bid on your own consigned lot.", "Bạn ký gửi lô này — không thể tự đặt giá.", "您寄售了此拍品，无法自行出价。")
    : isPlayerLeading
      ? uiText(lang, "You are already the highest bidder on this lot.", "Bạn đang là người dẫn đầu lô này — không thể tự nâng giá.", "您当前已是此拍品最高出价者，不可自行加价。")
      : cannotAffordMin
        ? uiText(lang, `Requires ${formatLt(minBidVal, lang, stoneMode)}`, `Cần tối thiểu ${formatLt(minBidVal, lang, stoneMode)}`, `需至少 ${formatLt(minBidVal, lang, stoneMode)}`)
        : notLiveTitle;

  const appendLocalBid = (lotId: string, amount: number, allIn = false): void => {
    setLocalLogByLot((prev) => ({
      ...prev,
      [lotId]: [
        ...(prev[lotId] ?? []),
        { bidder_id: playerId ?? "player", bidder_name: uiText(lang, "You", "Bạn", "你"), amount, all_in: allIn },
      ],
    }));
  };

  const handleBid = (amount: number, allIn = false): void => {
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
      if (ok) {
        appendLocalBid(featuredLot.lot_id, amount, allIn);
        onClearBidDraft?.(draftKey);
      }
    });
  };

  const handleToggleStar = (compositeId: string, lotId: string, currentlyStarred: boolean): void => {
    const nextStarred = !currentlyStarred;
    setStarredIds((prev) => {
      const next = new Set(prev);
      if (nextStarred) next.add(compositeId);
      else next.delete(compositeId);
      savePersistedAuctionStars(activeAuctionId, next);
      return next;
    });
    if (activeAuctionId.length > 0 && lotId.length > 0) {
      void onRunAction(() => dispatchWindowCommand(buildWatchLotCommand(activeAuctionId, lotId, nextStarred)));
    }
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      {(sessionSettled || showFinalSummary) && lots.length > 0 ? (
        <AuctionFinalSummaryCard
          summary={settlementSummary}
          placeName={activeSession?.place_name ?? ""}
          playerId={playerId}
          sealedScreen={sealedScreen}
          stoneMode={stoneMode}
          lang={lang}
          onFinish={() => {
            setShowFinalSummary(false);
            onFinishAuction?.();
          }}
        />
      ) : featuredSettledRow !== null ? (
        <AuctionLotSettledCard
          row={featuredSettledRow}
          totalLots={lots.length}
          hasMorePending={liveLotIndex >= 0}
          placeName={activeSession?.place_name ?? ""}
          playerId={playerId}
          sealedScreen={sealedScreen}
          stoneMode={stoneMode}
          lang={lang}
          onAdvance={() => {
            if (liveCompositeId.length > 0) onSelectSpotlight(liveCompositeId);
            else setShowFinalSummary(true);
          }}
        />
      ) : (
        <>
          <AuctionLiveFloor
            featuredLot={lot}
            featuredIndex={featuredIndex}
            totalLots={lots.length}
            equippedItems={equippedItems}
            playerId={playerId}
            sealedScreen={sealedScreen}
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
            isPlayerLeading={isPlayerLeading}
            playerId={playerId}
            sealedScreen={sealedScreen}
            spiteBidActive={spiteBidActive}
            spiteBidCount={spiteBidCount}
            proxyMaxBid={proxyMaxBid}
            proxyActive={proxyActive}
            stoneMode={stoneMode}
            lang={lang}
            actionsSlot={
              lot !== null && (() => {
                const bidCtrlDisabled = busyCmd || !canBid || activeAuctionId.length === 0;
                const passCtrlDisabled = busyCmd || !isLive || activeAuctionId.length === 0;
                const allInDisabled = busyCmd || !allInEligible || activeAuctionId.length === 0;
                const skipDisabled = busyCmd || !canSkipToStarred || activeAuctionId.length === 0;
                const mkTip = (id: string, title: string, reason: string | undefined) =>
                  createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: id,
                    disabled: reason === undefined,
                    placement: "top-left",
                    inlineFallback: reason !== undefined ? buildInlineTooltip(id, title, reason) : undefined,
                  });
                const bidMinTip = mkTip("ui:auction:bid_min", uiText(lang, "Bid Min", "Đặt tối thiểu", "最低出价"), bidBlockedTitle);
                const jump15Tip = mkTip("ui:auction:jump_15", uiText(lang, "Jump Bid +15%", "Nhảy giá +15%", "加价 +15%"), bidBlockedTitle ?? uiText(lang, "Jump bid +15% over current price.", "Nhảy giá +15%.", "加价 +15%。"));
                const jump30Tip = mkTip("ui:auction:jump_30", uiText(lang, "Jump Bid +30%", "Nhảy giá +30%", "加价 +30%"), bidBlockedTitle ?? uiText(lang, "Jump bid +30% over current price.", "Nhảy giá +30%.", "加价 +30%。"));
                const placeBidTip = mkTip("ui:auction:place_bid", uiText(lang, "Place Bid", "Đặt giá", "出价"), bidBlockedTitle);
                const proxyBidTip = mkTip("ui:auction:proxy_bid", uiText(lang, "Proxy Max", "Ủy thác", "代理最高"), bidBlockedTitle);
                const allInTip = mkTip(
                  "ui:auction:all_in",
                  uiText(lang, "All-In Bid", "Tất Tay", "全押出价"),
                  allInEligible
                    ? undefined
                    : uiText(lang, "All-In is available only when your spendable purse sits between current bid and next minimum.", "Tất tay chỉ mở khi linh thạch khả dụng nằm giữa giá hiện tại và mức tối thiểu tiếp theo.", "仅当可用灵石介于当前最高价与最低加价之间时可全押。"),
                );
                const passLotTip = mkTip("ui:auction:pass_lot", uiText(lang, "Pass Lot", "Bỏ qua", "弃拍"), notLiveTitle);
                const skipTip = mkTip(
                  "ui:auction:skip_starred",
                  uiText(lang, "Skip to Starred", "Tới lô đánh dấu", "跳至星标拍品"),
                  canSkipToStarred
                    ? undefined
                    : uiText(lang, "Star an upcoming lot in the manifest to skip unstarred lots.", "Hãy đánh dấu sao một lô sắp tới trong danh mục để bỏ qua các lô không đánh dấu.", "请在拍品清单中收藏后续拍品以跳过未收藏项。"),
                );

                return (
                  <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                    <span {...bidMinTip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-btn-gold" disabled={bidCtrlDisabled} style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} data-testid="btn-auction-bid-min" onClick={() => handleBid(minBidVal)}>
                        {uiText(lang, `Bid Min (${formatLt(minBidVal, lang, stoneMode)})`, `Đặt tối thiểu (${formatLt(minBidVal, lang, stoneMode)})`, `最低出价 (${formatLt(minBidVal, lang, stoneMode)})`)}
                      </button>
                    </span>
                    <span {...jump15Tip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-wood-btn" disabled={bidCtrlDisabled} style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} data-testid="btn-auction-jump-15" onClick={() => setArmedJumpPct(0.15)}>+15%</button>
                    </span>
                    <span {...jump30Tip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-wood-btn" disabled={bidCtrlDisabled} style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} data-testid="btn-auction-jump-30" onClick={() => setArmedJumpPct(0.3)}>+30%</button>
                    </span>
                    <label style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                      <span>{uiText(lang, "Custom:", "Tự nhập:", "自定：")}</span>
                      <input type="number" min={minBidVal} step={1} value={bidDraft} disabled={!canBid} className="ttd-input" style={{ width: 92, height: 28, padding: "2px 6px", ...(!canBid ? { opacity: 0.52, cursor: "not-allowed" } : {}) }} aria-label={`Bid for ${lot.name}`} onFocus={() => setFocusedDraftKey(draftKey)} onChange={(ev) => onChangeBidDraft(draftKey, ev.target.value)} onBlur={() => { setFocusedDraftKey((prev) => (prev === draftKey ? null : prev)); onChangeBidDraft(draftKey, String(clampedBidVal)); }} />
                    </label>
                    <span {...placeBidTip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-wood-btn" disabled={bidCtrlDisabled} style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} onClick={() => handleBid(clampedBidVal)}>
                        {uiText(lang, `Place Bid (${formatLt(clampedBidVal, lang, stoneMode)})`, "Đặt giá", "出价")}
                      </button>
                    </span>
                    <span {...proxyBidTip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-wood-btn" disabled={bidCtrlDisabled} style={bidCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} onClick={() => { onChangeBidDraft(draftKey, String(clampedBidVal)); void onRunAction(() => dispatchWindowCommand({ kind: "auction_extra_op", op: "auction_proxy_bid", auction_id: activeAuctionId, lot_id: lot.lot_id, bid_lt: clampedBidVal }), "auction_bid").then((ok) => { if (ok) { setLocalProxyByLot((p) => ({ ...p, [lot.lot_id]: clampedBidVal })); onClearBidDraft?.(draftKey); } }); }}>
                        {uiText(lang, "Proxy Max", "Ủy thác", "代理最高")}
                      </button>
                    </span>
                    <span {...allInTip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-wood-btn" disabled={allInDisabled} style={allInDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} data-testid="btn-auction-all-in-bid" onClick={() => { if (typeof playerBalance === "number") handleBid(Math.floor(playerBalance), true); }}>
                        {allInEligible && typeof playerBalance === "number"
                          ? uiText(lang, `All-In (${formatLt(Math.floor(playerBalance), lang, stoneMode)})`, `Tất tay (${formatLt(Math.floor(playerBalance), lang, stoneMode)})`, `全押 (${formatLt(Math.floor(playerBalance), lang, stoneMode)})`)
                          : uiText(lang, "All-In Bid", "Tất Tay", "全押出价")}
                      </button>
                    </span>
                    <span {...passLotTip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-wood-btn" disabled={passCtrlDisabled} style={passCtrlDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "auction_pass", auction_id: activeAuctionId, lot_id: lot.lot_id }))}>
                        {uiText(lang, "Pass Lot", "Bỏ qua", "弃拍")}
                      </button>
                    </span>
                    <span {...skipTip} style={{ display: "inline-flex" }}>
                      <button type="button" className="ttd-wood-btn" disabled={skipDisabled} style={skipDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined} data-testid="btn-auction-skip-starred" onClick={() => void onRunAction(() => dispatchWindowCommand(buildSkipToNextStarredCommand(activeAuctionId, upcomingStarredLotIds)))}>
                        {uiText(lang, "Skip to Next Starred", "Tới Lô Đánh Dấu", "跳至下一星标")}
                      </button>
                    </span>
                    {lot.is_player_consigned && lot.status === "pending" && (
                      <button type="button" className="ttd-wood-btn" disabled={busyCmd || activeAuctionId.length === 0} style={busyCmd || activeAuctionId.length === 0 ? AUCTION_DISABLED_CONTROL_STYLE : undefined} onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "auction_cancel_consign", auction_id: activeAuctionId, lot_id: lot.lot_id }))}>
                        {uiText(lang, "Cancel Consign", "Hủy ký gửi", "撤回寄售")}
                      </button>
                    )}
                    {armedJumpPct !== null && (() => {
                      const jumpTarget = computeAuctionJumpBidAmount(lot, armedJumpPct);
                      const jumpTooCostly = typeof playerBalance === "number" && Math.floor(playerBalance) < jumpTarget;
                      const pctInt = Math.round(armedJumpPct * 100);
                      return (
                        <div role="alertdialog" data-testid="auction-jump-confirm" style={{ width: "100%", display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap", padding: "6px 8px", borderRadius: 2, border: "1.5px solid var(--ttd-delta-warn)", backgroundColor: "var(--ttd-parchment-well)", fontSize: "var(--ttd-text-xs)" }}>
                          <span style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
                            {uiText(lang, `Confirm Jump Bid +${pctInt}% to ${formatLt(jumpTarget, lang, stoneMode)}?`, `Xác nhận nhảy giá +${pctInt}% lên ${formatLt(jumpTarget, lang, stoneMode)}?`, `确认加价 +${pctInt}% 至 ${formatLt(jumpTarget, lang, stoneMode)}？`)}
                            {jumpTooCostly ? ` (${uiText(lang, "Exceeds purse", "Vượt linh thạch", "超出余额")})` : ""}
                          </span>
                          <span style={{ display: "inline-flex", gap: 6 }}>
                            <button type="button" className="ttd-wood-btn" autoFocus data-testid="btn-auction-jump-cancel" onClick={() => setArmedJumpPct(null)}>{uiText(lang, "Cancel", "Hủy", "取消")}</button>
                            <button
                              type="button"
                              className="ttd-wood-btn"
                              style={{ borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontWeight: 700 }}
                              disabled={busyCmd || jumpTooCostly}
                              data-testid="btn-auction-jump-confirm"
                              onClick={() => {
                                const pct = armedJumpPct;
                                setArmedJumpPct(null);
                                if (pct === 0.3) {
                                  void onRunAction(() => dispatchWindowCommand({ kind: "auction_extra_op", op: "auction_jump_bid", auction_id: activeAuctionId, lot_id: lot.lot_id, bid_lt: 0.3 }), "auction_bid").then((ok) => { if (ok) onClearBidDraft?.(draftKey); });
                                } else {
                                  void onRunAction(() => dispatchWindowCommand({ kind: "auction_extra_op", op: "auction_jump_bid", auction_id: activeAuctionId, lot_id: lot.lot_id, bid_lt: 0.15 }), "auction_bid").then((ok) => { if (ok) onClearBidDraft?.(draftKey); });
                                }
                              }}
                            >{uiText(lang, `Confirm +${pctInt}%`, `Xác nhận +${pctInt}%`, `确认 +${pctInt}%`)}</button>
                          </span>
                        </div>
                      );
                    })()}
                  </div>
                );
              })()
            }
          />
        </>
      )}

      <AuctionLotsManifest
        lots={lots}
        activeAuctionId={activeAuctionId}
        liveCompositeId={liveCompositeId}
        featuredCompositeId={featuredCompositeId}
        entryBlocked={entryBlocked}
        stoneMode={stoneMode}
        playerId={playerId}
        sealedScreen={sealedScreen}
        sessionWatched={sessionWatched}
        starredIds={starredIds}
        onToggleStar={handleToggleStar}
        onSelectSpotlight={onSelectSpotlight}
        lang={lang}
      />

      <AuctionBidLogSection
        entries={mergedLogEntries}
        playerId={playerId}
        sealedScreen={sealedScreen}
        stoneMode={stoneMode}
        lang={lang}
      />
    </div>
  );
}
