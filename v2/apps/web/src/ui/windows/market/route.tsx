/**
 * Auto-registered `market` panel backed by live `ViewReq::MarketDetail`.
 *
 * Shows live player purse, pool/stash liquidity from `MoneyLedger`, regional bulk
 * buy/sell (`MarketTrade`), showcase lots (`MarketBuyShowcase`), and auction
 * schedule links (`AuctionEnter`).
 */

import { useState } from "react";
import type { MarketView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  humanizeSlug,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "market",
  surface: "panel",
  hotkey: "m",
  titleKey: "ui.market.title",
};

function MarketPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedMarketId = useResolvedSubject("market", subject);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<MarketView & { readonly kind: "market_detail" }>(
    `market_detail:${resolvedMarketId || "default"}`,
    {
      kind: "market_detail",
      market_id: resolvedMarketId.length > 0 ? resolvedMarketId : null,
    },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
    }
  };

  const data = query.data;

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-market">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="market-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading regional market...", "Đang tải phường thị...")}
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
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 8 }}>
              <h2
                style={{
                  margin: 0,
                  fontFamily: "var(--ttd-font-heading)",
                  fontSize: "var(--ttd-text-heading)",
                  color: "var(--ttd-brass)",
                }}
                data-testid="market-name"
              >
                {data.name}
              </h2>
              <span style={PILL_BADGE_STYLE}>{data.market_id}</span>
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Player Balance", "Linh thạch hiện có")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="market-player-balance">
                  {formatLt(data.player_balance_lt)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Pool Liquidity", "Thanh khoản quỹ")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(data.pool_balance_lt)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Reserve Stash", "Dự trữ")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(data.stash_balance_lt)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Auctions", "Đấu giá")}</span>
                <span style={KPI_VALUE_STYLE}>{data.auctions.length}</span>
              </div>
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Regional Bulk Goods", "Hàng Hóa Số Lượng Lớn")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.prices.length}</span>
            </h3>
            {data.prices.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                {uiText(lang, "No bulk commodity quotes listed.", "Chưa có báo giá hàng hóa.")}
              </div>
            ) : (
              <table style={TABLE_STYLE}>
                <thead>
                  <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-gilt)" }}>
                    <th style={TABLE_CELL_STYLE}>{uiText(lang, "Good", "Hàng")}</th>
                    <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Price", "Giá")}</th>
                    <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Stock", "Tồn")}</th>
                    <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Trade", "Giao dịch")}</th>
                  </tr>
                </thead>
                <tbody>
                  {data.prices.map((quote) => (
                    <tr key={quote.good_id}>
                      <td style={TABLE_CELL_STYLE}>{quote.name}</td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-amber-wood)" }}>
                        {formatLt(quote.price_lt)}
                      </td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-bone-muted)" }}>
                        {formatNum(quote.stock, 0)}
                      </td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", whiteSpace: "nowrap" }}>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          style={{ marginRight: 4 }}
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "market_trade",
                                market_id: data.market_id,
                                good_id: quote.good_id,
                                side: "buy",
                                qty: 1,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Buy", "Mua")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "market_trade",
                                market_id: data.market_id,
                                good_id: quote.good_id,
                                side: "sell",
                                qty: 1,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Sell", "Bán")}
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Showcase Lots", "Lô Hàng Trưng Bày")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.showcase_lots.length}</span>
            </h3>
            {data.showcase_lots.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                {uiText(lang, "No showcase lots currently on shelf.", "Hiện không có lô trưng bày.")}
              </div>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.showcase_lots.map((lot) => (
                  <div
                    key={lot.item_id}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                      gap: 6,
                      padding: "5px 6px",
                      border: "1px solid var(--ttd-tile-edge)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-recess)",
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div style={{ color: "var(--ttd-parchment)" }}>{lot.name}</div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {humanizeSlug(lot.kind)} · G{lot.grade}
                      </div>
                    </div>
                    <span style={{ color: "var(--ttd-amber-wood)" }}>{formatLt(lot.price_lt)}</span>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd}
                      onClick={() =>
                        void runAction(() =>
                          dispatchWindowCommand({
                            kind: "market_buy_showcase",
                            market_id: data.market_id,
                            item_id: lot.item_id,
                          }),
                        )
                      }
                    >
                      {uiText(lang, "Buy", "Mua")}
                    </button>
                  </div>
                ))}
              </div>
            )}
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Auction Schedule", "Lịch Đấu Giá")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.auctions.length}</span>
            </h3>
            {data.auctions.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                {uiText(lang, "No upcoming auctions scheduled.", "Chưa có buổi đấu giá sắp tới.")}
              </div>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.auctions.slice(0, 16).map((auc) => (
                  <div
                    key={auc.auction_id}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                      gap: 6,
                      padding: "5px 6px",
                      border: "1px solid var(--ttd-tile-edge)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-recess)",
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div style={{ color: "var(--ttd-parchment)" }}>
                        {auc.place_name} {auc.is_great_seat ? "★" : ""}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {humanizeSlug(auc.status)} · S{auc.fire_season} · {auc.lot_count} lots
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyCmd}
                      onClick={() =>
                        void runAction(() =>
                          dispatchWindowCommand({
                            kind: "auction_enter",
                            auction_id: auc.auction_id,
                          }),
                        )
                      }
                    >
                      {uiText(lang, "Enter", "Vào")}
                    </button>
                  </div>
                ))}
              </div>
            )}
          </section>
        </>
      )}
    </div>
  );
}

export default MarketPanel;
