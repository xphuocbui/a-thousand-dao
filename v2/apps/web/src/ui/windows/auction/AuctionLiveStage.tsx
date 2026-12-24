/**
 * Live bidding showcase stage and lot catalogue manifest for Grand Auction House.
 */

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
  resolveAuctionLotIcon,
} from "./auction_helpers.js";

export interface AuctionLiveStageProps {
  readonly lots: readonly AuctionLotDto[];
  readonly activeAuctionId: string;
  readonly spotlightLotId: string;
  readonly onSelectSpotlight: (lotId: string) => void;
  readonly bidAmounts: Readonly<Record<string, number>>;
  readonly onChangeBid: (lotId: string, amount: number) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: "auction_bid" | "auction_won",
    winBurst?: boolean,
  ) => Promise<void>;
}

/** Renders the featured lot bidding plinth alongside the full lot catalogue table. */
export function AuctionLiveStage({
  lots,
  activeAuctionId,
  spotlightLotId,
  onSelectSpotlight,
  bidAmounts,
  onChangeBid,
  busyCmd,
  lang,
  onRunAction,
}: AuctionLiveStageProps) {
  const liveLotId =
    lots.find((l) => l.status === "live" || l.status === "active")?.lot_id ??
    lots.find((l) => l.status === "open")?.lot_id ??
    lots[0]?.lot_id ??
    "";
  const featuredLot = lots.find((l) => l.lot_id === spotlightLotId) ?? lots.find((l) => l.lot_id === liveLotId) ?? lots[0] ?? null;

  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Live Lots", "Các Lô Đấu Giá")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{lots.length}</span>
      </h3>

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
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Reserve", "Giá sàn")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(featuredLot.reserve_lt)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                  <img src={AUCTION_LT_URL} alt="" aria-hidden="true" width={11} height={11} />
                  {uiText(lang, "High Bid", "Giá cao nhất")}
                </span>
                <span style={{ ...KPI_VALUE_STYLE, color: "var(--ttd-ink-link)" }}>
                  {formatLt(featuredLot.current_bid_lt)}
                </span>
              </div>
            </div>
          </div>
        </div>
      )}

      {lots.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="auction-lots-empty">
          {uiText(
            lang,
            "No open lots in the selected session.",
            "Phiên hiện tại chưa có lô hàng nào.",
          )}
        </div>
      ) : (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Lot", "Lô hàng")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Reserve", "Giá sàn")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "High Bid", "Giá cao nhất")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Leader", "Người dẫn")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Actions", "Thao tác")}</th>
              </tr>
            </thead>
            <tbody>
              {lots.map((lot) => {
                const defaultBid = Math.max(lot.reserve_lt, lot.current_bid_lt + 10);
                const bidVal = bidAmounts[lot.lot_id] ?? defaultBid;
                const isSpot = featuredLot?.lot_id === lot.lot_id;
                const isLive = lot.lot_id === liveLotId && lot.status !== "sold" && lot.status !== "unsold";
                const notLiveTitle = !isLive
                  ? uiText(lang, "Only the active live lot accepts bids or passes.", "Chỉ lô đang đấu giá trực tiếp mới nhận đặt giá hoặc bỏ qua.")
                  : undefined;
                return (
                  <tr
                    key={lot.lot_id}
                    data-testid={`auction-lot-${lot.lot_id}`}
                    style={{
                      backgroundColor: isSpot ? "var(--ttd-parchment-recess)" : "transparent",
                    }}
                  >
                    <td style={TABLE_CELL_STYLE}>
                      <button
                        type="button"
                        onClick={() => onSelectSpotlight(lot.lot_id)}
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
                            {lot.is_player_consigned ? ` · ${uiText(lang, "Mine", "Của bạn")}` : ""}
                            {lot.watched ? " · ★" : ""}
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
                        <EntityLink entityKey={lot.leader_id} label={lot.leader_id} targetKind="character" />
                      ) : (
                        <span style={{ color: "var(--ttd-ink-muted)" }}>—</span>
                      )}
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      <div style={FILTER_ROW_STYLE}>
                        <input
                          type="number"
                          min={1}
                          value={bidVal}
                          disabled={!isLive}
                          className="ttd-input"
                          style={{ flex: "none", width: 80 }}
                          aria-label={`Bid for ${lot.name}`}
                          onChange={(ev) => onChangeBid(lot.lot_id, Math.max(1, Number(ev.target.value) || 1))}
                        />
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          disabled={busyCmd || !isLive || activeAuctionId.length === 0}
                          title={notLiveTitle}
                          onClick={() =>
                            void onRunAction(
                              () =>
                                dispatchWindowCommand({
                                  kind: "auction_bid",
                                  auction_id: activeAuctionId,
                                  lot_id: lot.lot_id,
                                  bid_lt: bidVal,
                                }),
                              "auction_bid",
                            )
                          }
                        >
                          {uiText(lang, "Bid", "Đặt giá")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || !isLive || activeAuctionId.length === 0}
                          title={notLiveTitle}
                          onClick={() =>
                            void onRunAction(
                              () =>
                                dispatchWindowCommand({
                                  kind: "auction_extra_op",
                                  op: "auction_proxy_bid",
                                  auction_id: activeAuctionId,
                                  lot_id: lot.lot_id,
                                  bid_lt: bidVal,
                                }),
                              "auction_bid",
                            )
                          }
                        >
                          {uiText(lang, "Proxy", "Ủy thác")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || !isLive || activeAuctionId.length === 0}
                          title={notLiveTitle ?? uiText(lang, "Jump bid +15% over current price.", "Nhảy giá +15%.")}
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
                            )
                          }
                        >
                          +15%
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || !isLive || activeAuctionId.length === 0}
                          title={notLiveTitle ?? uiText(lang, "Jump bid +30% over current price.", "Nhảy giá +30%.")}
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
                            )
                          }
                        >
                          +30%
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd || activeAuctionId.length === 0}
                          onClick={() =>
                            void onRunAction(() =>
                              dispatchWindowCommand({
                                kind: "auction_extra_op",
                                op: "watch_auction",
                                auction_id: activeAuctionId,
                                lot_id: lot.lot_id,
                                bid_lt: null,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Watch", "Theo dõi")}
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
                          {uiText(lang, "Pass", "Bỏ qua")}
                        </button>
                        {lot.is_player_consigned && (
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
                            {uiText(lang, "Cancel", "Hủy")}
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
