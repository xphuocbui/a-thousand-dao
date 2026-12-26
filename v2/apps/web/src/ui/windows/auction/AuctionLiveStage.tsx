/**
 * Live bidding showcase stage and lot catalogue manifest for Grand Auction House.
 */

import { useEffect, useState } from "react";
import type { AuctionLotDto } from "@ttd/bridge-types";
import {
  EntityLink,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  dispatchWindowCommand,
  formatLt,
  humanizeSlug,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  AUCTION_LT_URL,
  AUCTION_SEAL_URL,
  AUCTION_SOCKET_STYLE,
  AUCTION_WATCH_URL,
  auctionBidDraftKey,
  canBidOnAuctionLot,
  computeAuctionDefaultBid,
  resolveAuctionLotIcon,
} from "./auction_helpers.js";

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

/** Clamps and floors a raw bid draft to an integer Spirit Stone amount (`>= defaultBid`). */
export function sanitizeAuctionBidAmount(rawDraft: string | undefined, defaultBid: number): number {
  const parsed = Number(rawDraft);
  const minInt = Math.max(1, Math.floor(defaultBid));
  if (!Number.isFinite(parsed)) return minInt;
  return Math.max(minInt, Math.floor(parsed));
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

export interface AuctionLiveStageProps {
  readonly lots: readonly ExtendedAuctionLotDto[];
  readonly activeAuctionId: string;
  readonly spotlightLotId: string;
  readonly onSelectSpotlight: (lotId: string) => void;
  readonly bidDrafts: Readonly<Record<string, string>>;
  readonly onChangeBidDraft: (draftKey: string, raw: string) => void;
  readonly onClearBidDraft?: (draftKey: string) => void;
  readonly busyCmd: boolean;
  readonly playerEntered?: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: "auction_bid" | "auction_won",
    winBurst?: boolean,
  ) => Promise<boolean>;
}

/** Renders the featured lot bidding plinth alongside the full lot catalogue table. */
export function AuctionLiveStage({
  lots,
  activeAuctionId,
  spotlightLotId,
  onSelectSpotlight,
  bidDrafts,
  onChangeBidDraft,
  onClearBidDraft,
  busyCmd,
  playerEntered,
  lang,
  onRunAction,
}: AuctionLiveStageProps) {
  const [focusedDraftKey, setFocusedDraftKey] = useState<string | null>(null);
  // Require explicit live/active lot status — never promote lot 0 "open" before entering.
  const liveLotIndex = lots.findIndex((l) => l.status === "live" || l.status === "active");
  const liveCompositeId =
    liveLotIndex >= 0 && lots[liveLotIndex] !== undefined
      ? buildAuctionLotCompositeId(lots[liveLotIndex], liveLotIndex)
      : "";
  const lotIdCounts = new Map<string, number>();
  for (const lot of lots) {
    lotIdCounts.set(lot.lot_id, (lotIdCounts.get(lot.lot_id) ?? 0) + 1);
  }
  const sessionWatched = lots.some((l) => l.watched);
  const firstWatchLotId = lots[0]?.lot_id ?? null;
  const featuredLot =
    lots.find((l, i) => buildAuctionLotCompositeId(l, i) === spotlightLotId) ??
    lots.find((l) => l.lot_id === spotlightLotId) ??
    (liveLotIndex >= 0 ? lots[liveLotIndex] : undefined) ??
    lots[0] ??
    null;
  const entryBlocked = playerEntered === false;
  const entryUnverified = playerEntered === undefined;

  useEffect(() => {
    if (onClearBidDraft === undefined) return;
    const entries = lots.map((lot, idx) => ({
      draftKey: buildAuctionLotDraftKey(activeAuctionId, lot, idx),
      defaultBid: computeAuctionDefaultBid(lot),
    }));
    const staleKeys = findStaleAuctionBidDraftKeys(bidDrafts, entries, focusedDraftKey);
    for (const key of staleKeys) {
      onClearBidDraft(key);
    }
  }, [activeAuctionId, bidDrafts, focusedDraftKey, lots, onClearBidDraft]);

  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Live Lots", "Các Lô Đấu Giá", "拍卖拍品")}</span>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          {activeAuctionId.length > 0 && (
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${sessionWatched ? "ttd-btn-active" : ""}`}
              aria-pressed={sessionWatched}
              disabled={busyCmd}
              data-testid="btn-auction-watch-session"
              title={
                sessionWatched
                  ? uiText(lang, "Watching this auction session.", "Đang theo dõi phiên đấu giá này.", "已关注本场拍卖。")
                  : uiText(lang, "Watch this auction session.", "Theo dõi phiên đấu giá này.", "关注本场拍卖。")
              }
              onClick={() =>
                void onRunAction(() =>
                  dispatchWindowCommand({
                    kind: "auction_extra_op",
                    op: "watch_auction",
                    auction_id: activeAuctionId,
                    lot_id: firstWatchLotId,
                    bid_lt: null,
                  }),
                )
              }
            >
              {sessionWatched
                ? uiText(lang, "Watching ✦", "Đang dõi ✦", "已关注 ✦")
                : uiText(lang, "Watch Auction", "Theo dõi phiên", "关注本场")}
            </button>
          )}
          <span style={SUBTLE_LABEL_STYLE}>{lots.length}</span>
        </span>
      </h3>

      {entryBlocked && (
        <div style={NOTICE_STYLE} data-testid="auction-enter-prompt">
          {uiText(
            lang,
            "Enter this auction session before placing bids or passing.",
            "Hãy vào phiên đấu giá này trước khi đặt giá hoặc bỏ qua.",
            "请先点击入场再参与竞拍或弃拍。",
          )}
        </div>
      )}
      {entryUnverified && lots.length > 0 && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="auction-entry-server-note">
          {uiText(
            lang,
            "Hall entry status is verified by the server on each bid.",
            "Trạng thái vào phiên được máy chủ kiểm tra khi đặt giá.",
            "入场资格将于每次出价时由服务器校验。",
          )}
        </div>
      )}

      {featuredLot !== null && (
        <div
          style={{
            display: "flex",
            gap: 12,
            flexWrap: "wrap",
            alignItems: "center",
            padding: 10,
            borderRadius: 4,
            border: "1.5px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-parchment-light)",
            color: "var(--ttd-ink-dark)",
          }}
          data-testid="auction-live-stage"
        >
          <div style={{ ...AUCTION_SOCKET_STYLE, width: 76, height: 76, borderColor: "var(--ttd-brass-bright)" }}>
            <img
              src={resolveAuctionLotIcon(featuredLot)}
              alt={featuredLot.name}
              width={66}
              height={66}
              style={{ objectFit: "contain" }}
            />
          </div>
          <div style={{ flex: 1, minWidth: 200, display: "flex", flexDirection: "column", gap: 6 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
              <strong
                style={{
                  fontFamily: "var(--ttd-font-heading)",
                  fontSize: "var(--ttd-text-large)",
                  color: "var(--ttd-ink-gilt)",
                }}
              >
                {featuredLot.name}
              </strong>
              <span style={PILL_BADGE_STYLE}>{humanizeSlug(featuredLot.category)}</span>
              {featuredLot.watched && (
                <img src={AUCTION_WATCH_URL} alt="" aria-hidden="true" width={15} height={15} />
              )}
              {featuredLot.status === "sold" && (
                <img src={AUCTION_SEAL_URL} alt="" aria-hidden="true" width={18} height={18} />
              )}
            </div>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(110px, 1fr))", gap: 6 }}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Reserve", "Giá sàn", "起拍价")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(featuredLot.reserve_lt)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                  <img src={AUCTION_LT_URL} alt="" aria-hidden="true" width={11} height={11} />
                  {uiText(lang, "High Bid", "Giá cao nhất", "当前最高")}
                </span>
                <span style={{ ...KPI_VALUE_STYLE, color: "var(--ttd-ink-link)" }}>
                  {formatLt(featuredLot.current_bid_lt)}
                </span>
              </div>
            </div>
            {featuredLot.is_player_consigned && (featuredLot.status === "live" || featuredLot.status === "active") && (
              <div style={NOTICE_STYLE} data-testid="auction-consignor-spectator-banner">
                {uiText(
                  lang,
                  "Consignor Spectator — you consigned this lot; self-bidding is disabled while rivals compete.",
                  "Chế độ Quan Sát Ký Gửi — bạn là người ký gửi lô này; không thể tự đặt giá khi khách khác đấu giá.",
                  "寄售观拍模式——此拍品为您寄售，竞价期间不可自行出价。",
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {lots.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="auction-lots-empty">
          {uiText(
            lang,
            "No open lots in the selected session.",
            "Phiên hiện tại chưa có lô hàng nào.",
            "当前场次暂无拍品。",
          )}
        </div>
      ) : (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Lot", "Lô hàng", "拍品")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Reserve", "Giá sàn", "起拍价")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "High Bid", "Giá cao nhất", "最高价")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Leader", "Người dẫn", "领先者")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Actions", "Thao tác", "操作")}</th>
              </tr>
            </thead>
            <tbody>
              {lots.map((lot, idx) => {
                // v1 auction_house.gd: bid_step(bid) = max(10, ceil(0.05 * bid)).
                const defaultBid = computeAuctionDefaultBid(lot);
                const lotCompositeId = buildAuctionLotCompositeId(lot, idx);
                const draftKey = buildAuctionLotDraftKey(activeAuctionId, lot, idx);
                const bidDraft = bidDrafts[draftKey] ?? String(defaultBid);
                const clampedBidVal = sanitizeAuctionBidAmount(bidDraft, defaultBid);
                const isSpot =
                  featuredLot !== null &&
                  (spotlightLotId.length > 0
                    ? lotCompositeId === spotlightLotId || lot.lot_id === spotlightLotId
                    : lotCompositeId === liveCompositeId || (liveCompositeId.length === 0 && idx === 0));
                const isLive =
                  !entryBlocked &&
                  liveCompositeId.length > 0 &&
                  lotCompositeId === liveCompositeId &&
                  lot.status !== "sold" &&
                  lot.status !== "unsold" &&
                  lot.status !== "pending";
                const isConsignorSpectator = isLive && lot.is_player_consigned === true;
                const canBid = canBidOnAuctionLot(isLive, lot.is_player_consigned === true);
                const rowTestId =
                  (lotIdCounts.get(lot.lot_id) ?? 0) > 1
                    ? `auction-lot-${lotCompositeId}`
                    : `auction-lot-${lot.lot_id}`;
                const notLiveTitle = entryBlocked
                  ? uiText(lang, "Enter this auction session before bidding.", "Hãy vào phiên đấu giá trước khi đặt giá.", "请先入场再参与竞拍。")
                  : !isLive
                    ? uiText(lang, "Only the active live lot accepts bids or passes.", "Chỉ lô đang đấu giá trực tiếp mới nhận đặt giá hoặc bỏ qua.", "仅当前正在竞拍的拍品可出价或弃拍。")
                    : undefined;
                const bidBlockedTitle = isConsignorSpectator
                  ? uiText(lang, "Consignor Spectator — you cannot bid on your own consigned lot.", "Bạn ký gửi lô này — không thể tự đặt giá.", "您寄售了此拍品，无法自行出价。")
                  : notLiveTitle;
                return (
                  <tr
                    key={draftKey}
                    data-testid={rowTestId}
                    data-live={isLive ? "true" : "false"}
                    style={{
                      backgroundColor: isSpot ? "var(--ttd-parchment-recess)" : "transparent",
                    }}
                  >
                    <td style={TABLE_CELL_STYLE}>
                      <button
                        type="button"
                        onClick={() => onSelectSpotlight(lotCompositeId)}
                        style={{
                          display: "flex",
                          alignItems: "center",
                          gap: 8,
                          border: "none",
                          padding: 0,
                          background: "transparent",
                          color: "inherit",
                          textAlign: "left",
                          cursor: "pointer",
                        }}
                      >
                        <span style={{ ...AUCTION_SOCKET_STYLE, width: 32, height: 32 }}>
                          <img
                            src={resolveAuctionLotIcon(lot)}
                            alt={lot.name}
                            width={26}
                            height={26}
                            style={{ objectFit: "contain" }}
                          />
                        </span>
                        <div>
                          <div style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>{lot.name}</div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            {humanizeSlug(lot.category)} · {humanizeSlug(lot.status)}
                            {lot.is_player_consigned ? ` · ${uiText(lang, "Mine", "Của bạn", "寄售")}` : ""}
                            {lot.watched ? " · ✦" : ""}
                          </div>
                        </div>
                      </button>
                    </td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{formatLt(lot.reserve_lt)}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                      {formatLt(lot.current_bid_lt)}
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      {lot.leader_id !== null ? (
                        <EntityLink entityKey={lot.leader_id} label={lot.leader_name?.trim() || lot.leader_id} targetKind="character" />
                      ) : (
                        <span style={{ color: "var(--ttd-ink-muted)" }}>—</span>
                      )}
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      <div style={FILTER_ROW_STYLE}>
                        <input
                          type="number"
                          min={defaultBid}
                          step={1}
                          value={bidDraft}
                          disabled={!canBid}
                          className="ttd-input"
                          style={{ flex: "none", width: 80 }}
                          aria-label={`Bid for ${lot.name}`}
                          onFocus={() => setFocusedDraftKey(draftKey)}
                          onChange={(ev) => onChangeBidDraft(draftKey, ev.target.value)}
                          onBlur={() => {
                            setFocusedDraftKey((prev) => (prev === draftKey ? null : prev));
                            onChangeBidDraft(draftKey, String(clampedBidVal));
                          }}
                        />
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          disabled={busyCmd || !canBid || activeAuctionId.length === 0}
                          title={bidBlockedTitle}
                          onClick={() => {
                            onChangeBidDraft(draftKey, String(clampedBidVal));
                            void onRunAction(
                              () =>
                                dispatchWindowCommand({
                                  kind: "auction_bid",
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
                          {uiText(lang, "Bid", "Đặt giá", "出价")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || !canBid || activeAuctionId.length === 0}
                          title={bidBlockedTitle}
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
                          {uiText(lang, "Proxy", "Ủy thác", "代理")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || !canBid || activeAuctionId.length === 0}
                          title={bidBlockedTitle ?? uiText(lang, "Jump bid +15% over current price.", "Nhảy giá +15%.", "加价 +15%。")}
                          onClick={() =>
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
                            })
                          }
                        >
                          +15%
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || !canBid || activeAuctionId.length === 0}
                          title={bidBlockedTitle ?? uiText(lang, "Jump bid +30% over current price.", "Nhảy giá +30%.", "加价 +30%。")}
                          onClick={() =>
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
                            })
                          }
                        >
                          +30%
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || !isLive || activeAuctionId.length === 0}
                          title={notLiveTitle}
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
                          {uiText(lang, "Pass", "Bỏ qua", "弃拍")}
                        </button>
                        {lot.is_player_consigned && lot.status === "pending" && (
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd || activeAuctionId.length === 0}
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
                            {uiText(lang, "Cancel", "Hủy", "撤回")}
                          </button>
                        )}
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}
