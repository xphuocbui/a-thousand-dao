/**
 * Auto-registered `auction` full-screen view backed by live `ViewReq::AuctionDetail`
 * and `ViewReq::Inventory`.
 *
 * Supports live bidding, proxy/jump/watch/pass/enter/leave, consignment with live 2%
 * escrow fee preview, cancellation, and claim box collection on the shared `PortGameClient`.
 */

import { useState, type CSSProperties } from "react";
import type { AuctionDetailView, InventoryView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceholderArt,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatSeason,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "auction",
  surface: "full_screen",
  hotkey: "u",
  titleKey: "ui.auction.title",
};

const ESCROW_FEE_RATE = 0.02;

const SCREEN_STYLE: CSSProperties = {
  height: "100%",
  overflowY: "auto",
  padding: 14,
  display: "flex",
  flexDirection: "column",
  gap: 12,
  backgroundColor: "var(--ttd-rosewood)",
};

const LAYOUT_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "290px minmax(0, 1fr)",
  gap: 12,
  alignItems: "start",
};

const SESSION_CARD_STYLE: CSSProperties = {
  padding: "7px 9px",
  border: "1px solid var(--ttd-tile-edge)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-recess)",
  display: "flex",
  flexDirection: "column",
  gap: 5,
  fontSize: "var(--ttd-text-compact)",
};

function AuctionScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [selectedAuctionId, setSelectedAuctionId] = useState<string>("");
  const [bidAmounts, setBidAmounts] = useState<Readonly<Record<string, number>>>({});
  const [consignItemId, setConsignItemId] = useState<string>("");
  const [reserveLt, setReserveLt] = useState<number>(100);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    "auction_detail",
    { kind: "auction_detail" },
  );

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "auction_inventory",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 80 },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
      invQuery.refetch();
    }
  };

  const data = query.data;
  const activeAuctionId =
    selectedAuctionId.length > 0
      ? selectedAuctionId
      : (data?.active_auction_id ?? data?.auctions[0]?.auction_id ?? "");
  const consignableItems = (invQuery.data?.items ?? []).filter((it) => !it.bound && !it.equipped);
  const activeConsignItem =
    consignItemId.length > 0 ? consignItemId : (consignableItems[0]?.id ?? "");
  const escrowPreviewLt = Math.max(0, reserveLt * ESCROW_FEE_RATE);

  return (
    <div style={SCREEN_STYLE} data-testid="window-auction">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="auction-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading Auction House...", "Đang tải Đấu Giá Hội...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
              <PlaceholderArt width={54} height={54} label="HALL" />
              <div style={{ flex: 1, minWidth: 200 }}>
                <h2
                  style={{
                    margin: 0,
                    fontFamily: "var(--ttd-font-heading)",
                    fontSize: "var(--ttd-text-title)",
                    color: "var(--ttd-brass)",
                  }}
                >
                  {uiText(lang, "Grand Auction House", "Vạn Bảo Đấu Giá Hội")}
                </h2>
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(
                    lang,
                    "Live lots, proxy & jump bidding, consignment escrow (2%), and claim box settlement.",
                    "Lô hàng trực tiếp, đấu giá ủy thác / nhảy giá, ký gửi giữ cọc (2%) và nhận bảo hộp.",
                  )}
                </div>
              </div>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busyCmd}
                data-testid="btn-auction-claim-box"
                onClick={() =>
                  void runAction(() =>
                    dispatchWindowCommand({
                      kind: "collect_claim_box",
                      auction_id: activeAuctionId.length > 0 ? activeAuctionId : null,
                    }),
                  )
                }
              >
                {uiText(
                  lang,
                  `Collect Claim Box (${data.claim_box_count})`,
                  `Nhận Hộp Bảo (${data.claim_box_count})`,
                )}
              </button>
            </div>

            <div style={{ ...STAT_GRID_STYLE, gridTemplateColumns: "repeat(4, minmax(0, 1fr))" }}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Player Balance", "Linh thạch khả dụng")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="auction-balance">
                  {formatLt(data.player_balance)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Held Escrow (2%)", "Cọc ký gửi (2%)")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="auction-escrow-held">
                  {formatLt(Math.abs(data.reserved_fee_lt) < 0.005 ? 0 : data.reserved_fee_lt)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Claim Box", "Chờ nhận")}</span>
                <span style={KPI_VALUE_STYLE}>{data.claim_box_count}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Known Sessions", "Phiên đấu giá")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="auction-session-count">
                  {data.auctions.length}
                </span>
              </div>
            </div>
          </section>

          <div style={LAYOUT_STYLE}>
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Auction Sessions", "Các Phiên Đấu Giá")}</span>
              </h3>
              {data.auctions.length === 0 ? (
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "No active auctions in WorldDb.", "Hiện chưa có phiên đấu giá nào.")}
                </div>
              ) : (
                <div style={LIST_STACK_STYLE} data-testid="auction-sessions-list">
                  {data.auctions.map((sess) => {
                    const selected = sess.auction_id === activeAuctionId;
                    return (
                      <div
                        key={sess.auction_id}
                        style={{
                          ...SESSION_CARD_STYLE,
                          borderColor: selected ? "var(--ttd-brass)" : "var(--ttd-tile-edge)",
                        }}
                      >
                        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                          <strong style={{ color: selected ? "var(--ttd-amber-wood)" : "var(--ttd-parchment)" }}>
                            {sess.place_name} {sess.is_great_seat ? "★" : ""}
                          </strong>
                          <span style={PILL_BADGE_STYLE}>{humanizeSlug(sess.status)}</span>
                        </div>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                          Y{sess.year} {formatSeason(sess.season, lang)} · {sess.open_lots} {uiText(lang, "lots", "lô")}
                        </div>
                        <div style={FILTER_ROW_STYLE}>
                          <button
                            type="button"
                            className={`ttd-btn ttd-btn-compact ${selected ? "ttd-btn-active" : ""}`}
                            onClick={() => setSelectedAuctionId(sess.auction_id)}
                          >
                            {uiText(lang, "View", "Xem")}
                          </button>
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() =>
                              void runAction(() =>
                                dispatchWindowCommand({
                                  kind: "auction_enter",
                                  auction_id: sess.auction_id,
                                }),
                              )
                            }
                          >
                            {uiText(lang, "Enter", "Vào")}
                          </button>
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() =>
                              void runAction(() =>
                                dispatchWindowCommand({
                                  kind: "auction_leave",
                                  auction_id: sess.auction_id,
                                }),
                              )
                            }
                          >
                            {uiText(lang, "Leave", "Rời")}
                          </button>
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </section>

            <div style={LIST_STACK_STYLE}>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Live Lots", "Các Lô Đấu Giá")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.lots.length}</span>
                </h3>
                {data.lots.length === 0 ? (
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
                        <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-gilt)" }}>
                          <th style={TABLE_CELL_STYLE}>{uiText(lang, "Lot", "Lô hàng")}</th>
                          <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Reserve", "Giá sàn")}</th>
                          <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "High Bid", "Giá cao nhất")}</th>
                          <th style={TABLE_CELL_STYLE}>{uiText(lang, "Leader", "Người dẫn")}</th>
                          <th style={TABLE_CELL_STYLE}>{uiText(lang, "Actions", "Thao tác")}</th>
                        </tr>
                      </thead>
                      <tbody>
                        {data.lots.map((lot) => {
                          const defaultBid = Math.max(lot.reserve_lt, lot.current_bid_lt + 10);
                          const bidVal = bidAmounts[lot.lot_id] ?? defaultBid;
                          return (
                            <tr key={lot.lot_id} data-testid={`auction-lot-${lot.lot_id}`}>
                              <td style={TABLE_CELL_STYLE}>
                                <div style={{ color: "var(--ttd-parchment)", fontWeight: 600 }}>{lot.name}</div>
                                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                                  {humanizeSlug(lot.category)} · {humanizeSlug(lot.status)}
                                  {lot.is_player_consigned ? ` · ${uiText(lang, "Mine", "Của bạn")}` : ""}
                                  {lot.watched ? " · ★" : ""}
                                </div>
                              </td>
                              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{formatLt(lot.reserve_lt)}</td>
                              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-amber-wood)" }}>
                                {formatLt(lot.current_bid_lt)}
                              </td>
                              <td style={TABLE_CELL_STYLE}>
                                {lot.leader_id !== null ? (
                                  <EntityLink entityKey={lot.leader_id} label={lot.leader_id} targetKind="character" />
                                ) : (
                                  <span style={{ color: "var(--ttd-bone-muted)" }}>—</span>
                                )}
                              </td>
                              <td style={TABLE_CELL_STYLE}>
                                <div style={FILTER_ROW_STYLE}>
                                  <input
                                    type="number"
                                    min={1}
                                    value={bidVal}
                                    className="ttd-input"
                                    style={{ flex: "none", width: 82 }}
                                    aria-label={`Bid for ${lot.name}`}
                                    onChange={(ev) =>
                                      setBidAmounts((prev) => ({
                                        ...prev,
                                        [lot.lot_id]: Math.max(1, Number(ev.target.value) || 1),
                                      }))
                                    }
                                  />
                                  <button
                                    type="button"
                                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                                    disabled={busyCmd || activeAuctionId.length === 0}
                                    onClick={() =>
                                      void runAction(() =>
                                        dispatchWindowCommand({
                                          kind: "auction_bid",
                                          auction_id: activeAuctionId,
                                          lot_id: lot.lot_id,
                                          bid_lt: bidVal,
                                        }),
                                      )
                                    }
                                  >
                                    {uiText(lang, "Bid", "Đặt giá")}
                                  </button>
                                  <button
                                    type="button"
                                    className="ttd-btn ttd-btn-compact"
                                    disabled={busyCmd || activeAuctionId.length === 0}
                                    onClick={() =>
                                      void runAction(() =>
                                        dispatchWindowCommand({
                                          kind: "auction_extra_op",
                                          op: "auction_proxy_bid",
                                          auction_id: activeAuctionId,
                                          lot_id: lot.lot_id,
                                          bid_lt: bidVal,
                                        }),
                                      )
                                    }
                                  >
                                    {uiText(lang, "Proxy", "Ủy thác")}
                                  </button>
                                  <button
                                    type="button"
                                    className="ttd-btn ttd-btn-compact"
                                    disabled={busyCmd || activeAuctionId.length === 0}
                                    onClick={() =>
                                      void runAction(() =>
                                        dispatchWindowCommand({
                                          kind: "auction_extra_op",
                                          op: "auction_jump_bid",
                                          auction_id: activeAuctionId,
                                          lot_id: lot.lot_id,
                                          bid_lt: bidVal * 1.25,
                                        }),
                                      )
                                    }
                                  >
                                    {uiText(lang, "Jump", "Nhảy")}
                                  </button>
                                  <button
                                    type="button"
                                    className="ttd-btn ttd-btn-compact"
                                    disabled={busyCmd || activeAuctionId.length === 0}
                                    onClick={() =>
                                      void runAction(() =>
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
                                    disabled={busyCmd || activeAuctionId.length === 0}
                                    onClick={() =>
                                      void runAction(() =>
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
                                        void runAction(() =>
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

              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Consign Item (2% Escrow Preview)", "Ký Gửi Vật Phẩm (Xem trước cọc 2%)")}</span>
                </h3>
                <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 8 }}>
                  <select
                    className="ttd-input"
                    value={activeConsignItem}
                    style={{ flex: "none", width: 280, maxWidth: "100%" }}
                    data-testid="auction-consign-select"
                    onChange={(ev) => setConsignItemId(ev.target.value)}
                  >
                    {consignableItems.length === 0 ? (
                      <option value="">{uiText(lang, "No unbound items", "Không có vật phẩm khả dụng")}</option>
                    ) : (
                      consignableItems.map((it) => (
                        <option key={it.id} value={it.id}>
                          {it.name} ({formatLt(it.value_lt)})
                        </option>
                      ))
                    )}
                  </select>
                  <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                    <span style={{ color: "var(--ttd-bone-muted)" }}>
                      {uiText(lang, "Reserve:", "Giá sàn:")}
                    </span>
                    <input
                      type="number"
                      min={1}
                      value={reserveLt}
                      className="ttd-input"
                      style={{ flex: "none", width: 92 }}
                      data-testid="auction-consign-reserve"
                      onChange={(ev) => setReserveLt(Math.max(1, Number(ev.target.value) || 1))}
                    />
                  </label>
                  <span style={PILL_BADGE_STYLE} data-testid="auction-escrow-preview">
                    {uiText(lang, "2% Escrow:", "Cọc 2%:")} {formatLt(escrowPreviewLt)}
                  </span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd || activeAuctionId.length === 0 || activeConsignItem.length === 0}
                    data-testid="btn-auction-consign"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "auction_consign",
                          auction_id: activeAuctionId,
                          item_id: activeConsignItem,
                          reserve_lt: reserveLt,
                        }),
                      )
                    }
                  >
                    {uiText(lang, "Consign", "Ký gửi")}
                  </button>
                </div>
              </section>
            </div>
          </div>
        </>
      )}
    </div>
  );
}

export default AuctionScreen;
