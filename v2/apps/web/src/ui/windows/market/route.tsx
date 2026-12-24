/**
 * Auto-registered `market` panel backed by live `ViewReq::MarketDetail`,
 * enriched with `EconomyDetail` regional market names/spreads and `AuctionDetail`
 * live lots so headings and shelves always read cleanly without raw `mk:*` IDs.
 */

import { useState } from "react";
import type {
  AuctionDetailView,
  EconomyDetailView,
  MarketView,
  SectView,
} from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  MARKET_CARD_STYLE,
  MARKET_ICON_BADGE_STYLE,
  extractMarketSectId,
  formatMarketTitle,
  formatPriceDelta,
} from "./market_helpers.js";

export const route: WindowRouteMeta = {
  kind: "market",
  surface: "panel",
  hotkey: "m",
  titleKey: "ui.market.title",
};

type MarketTabId = "all" | "bulk" | "showcase" | "auctions";

function MarketPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedMarketId = useResolvedSubject("market", subject);
  const [selectedMarketId, setSelectedMarketId] = useState<string>("");
  const [activeTab, setActiveTab] = useState<MarketTabId>("all");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const effectiveMarketId = selectedMarketId || resolvedMarketId;

  const query = useWindowQuery<MarketView & { readonly kind: "market_detail" }>(
    `market_detail:${effectiveMarketId || "default"}`,
    {
      kind: "market_detail",
      market_id: effectiveMarketId.length > 0 ? effectiveMarketId : null,
    },
  );

  const economyQuery = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>(
    "economy_detail:market_panel",
    { kind: "economy_detail" },
  );

  const auctionQuery = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    "auction_detail:market_panel",
    { kind: "auction_detail" },
  );

  const data = query.data;
  const ownerSectId = data !== null ? extractMarketSectId(data.market_id) : null;
  const sectQuery = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:mkt:${ownerSectId ?? "none"}`,
    ownerSectId !== null
      ? { kind: "sect_detail", sect_id: ownerSectId }
      : { kind: "sect_detail", sect_id: null },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
      auctionQuery.refetch();
    }
  };

  const spreads = economyQuery.data?.spreads ?? [];
  const spreadLabel =
    data !== null
      ? (spreads.find((s) => s.market_id === data.market_id)?.label ?? null)
      : null;
  const resolvedSectName =
    spreadLabel ?? (ownerSectId !== null && sectQuery.data?.sect_id === ownerSectId ? sectQuery.data.name : null);
  const marketTitle =
    data !== null ? formatMarketTitle(data.name, data.market_id, resolvedSectName, lang) : "";
  const featuredAuctionLots = auctionQuery.data?.lots ?? [];

  const tabs: ReadonlyArray<{ readonly id: MarketTabId; readonly en: string; readonly vi: string }> = [
    { id: "all", en: "All", vi: "Tất cả" },
    { id: "bulk", en: "Bulk", vi: "Hàng hóa" },
    { id: "showcase", en: "Showcase", vi: "Trưng bày" },
    { id: "auctions", en: "Auctions", vi: "Đấu giá" },
  ];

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
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8 }}>
              <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0 }}>
                <img
                  src="/assets/map/symbols/market.png"
                  alt=""
                  width={28}
                  height={28}
                  style={{
                    borderRadius: 3,
                    border: "1px solid var(--ttd-brass)",
                    backgroundColor: "var(--ttd-recess)",
                    flexShrink: 0,
                  }}
                />
                <h2
                  style={{
                    margin: 0,
                    fontFamily: "var(--ttd-font-heading)",
                    fontSize: "var(--ttd-text-heading)",
                    color: "var(--ttd-brass)",
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    whiteSpace: "nowrap",
                  }}
                  data-testid="market-name"
                >
                  {marketTitle}
                </h2>
              </div>
              <span style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-amber-wood)" }}>
                {uiText(lang, "Great Market", "Đại Phường Thị")}
              </span>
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

            <div style={FILTER_ROW_STYLE}>
              {tabs.map((t) => (
                <button
                  key={t.id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${activeTab === t.id ? "ttd-btn-active" : ""}`}
                  onClick={() => setActiveTab(t.id)}
                  data-testid={`market-tab-${t.id}`}
                >
                  {uiText(lang, t.en, t.vi)}
                </button>
              ))}
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                style={{ marginLeft: "auto" }}
                onClick={() => navigateToWindow("economy")}
              >
                {uiText(lang, "Economy", "Kinh Tế")}
              </button>
            </div>
          </section>

          {(activeTab === "all" || activeTab === "bulk") && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>
                  {data.prices.length > 0
                    ? uiText(lang, "Regional Bulk Goods", "Hàng Hóa Số Lượng Lớn")
                    : uiText(lang, "Regional Markets Network", "Mạng Lưới Phường Thị")}
                </span>
                <span style={SUBTLE_LABEL_STYLE}>
                  {data.prices.length > 0 ? data.prices.length : spreads.length}
                </span>
              </h3>
              {data.prices.length > 0 ? (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {data.prices.map((quote) => {
                    const delta = formatPriceDelta(quote.price_index);
                    return (
                      <div key={quote.good_id} style={MARKET_CARD_STYLE}>
                        <div style={MARKET_ICON_BADGE_STYLE}>
                          {(quote.name.trim()[0] ?? "G").toUpperCase()}
                        </div>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <div style={{ color: "var(--ttd-parchment)", fontWeight: 600 }}>
                            {quote.name}
                          </div>
                          <div style={{ display: "flex", alignItems: "center", gap: 6, marginTop: 2 }}>
                            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                              {uiText(lang, "Stock", "Tồn")}: {formatNum(quote.stock, 0)}
                            </span>
                            <span
                              style={{
                                ...PILL_BADGE_STYLE,
                                padding: "0 5px",
                                borderColor: delta.borderVar,
                                color: delta.colorVar,
                              }}
                            >
                              {delta.label}
                            </span>
                          </div>
                        </div>
                        <span style={{ color: "var(--ttd-amber-wood)", fontWeight: 600, whiteSpace: "nowrap" }}>
                          {formatLt(quote.price_lt)}
                        </span>
                        <div style={{ display: "flex", gap: 4 }}>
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
                        </div>
                      </div>
                    );
                  })}
                </div>
              ) : spreads.length > 0 ? (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {spreads.map((sp) => {
                    const delta = formatPriceDelta(sp.price_index);
                    const isCurrent = sp.market_id === data.market_id;
                    return (
                      <button
                        key={sp.market_id}
                        type="button"
                        onClick={() => setSelectedMarketId(sp.market_id)}
                        style={{
                          ...MARKET_CARD_STYLE,
                          width: "100%",
                          textAlign: "left",
                          cursor: "pointer",
                          color: "inherit",
                          fontFamily: "inherit",
                          borderColor: isCurrent ? "var(--ttd-brass)" : "var(--ttd-tile-edge)",
                          backgroundColor: isCurrent ? "var(--ttd-rosewood-hover)" : "var(--ttd-recess)",
                        }}
                      >
                        <div style={MARKET_ICON_BADGE_STYLE}>
                          {(sp.label.trim()[0] ?? "市").toUpperCase()}
                        </div>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <div style={{ color: "var(--ttd-parchment)", fontWeight: 600 }}>
                            {formatMarketTitle(sp.label, sp.market_id, sp.label, lang)}
                          </div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                            {uiText(lang, "Pool", "Quỹ")}: {formatLt(sp.pool_balance_lt)}
                          </div>
                        </div>
                        <span
                          style={{
                            ...PILL_BADGE_STYLE,
                            padding: "0 5px",
                            borderColor: delta.borderVar,
                            color: delta.colorVar,
                          }}
                        >
                          {delta.label}
                        </span>
                      </button>
                    );
                  })}
                </div>
              ) : (
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "No bulk commodity quotes listed.", "Chưa có báo giá hàng hóa.")}
                </div>
              )}
            </section>
          )}

          {(activeTab === "all" || activeTab === "showcase") && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>
                  {data.showcase_lots.length > 0
                    ? uiText(lang, "Showcase Lots", "Lô Hàng Trưng Bày")
                    : uiText(lang, "Featured Auction Lots", "Vật Phẩm Đấu Giá Nổi Bật")}
                </span>
                <span style={SUBTLE_LABEL_STYLE}>
                  {data.showcase_lots.length > 0
                    ? data.showcase_lots.length
                    : featuredAuctionLots.length}
                </span>
              </h3>
              {data.showcase_lots.length > 0 ? (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {data.showcase_lots.map((lot) => (
                    <div key={lot.item_id} style={MARKET_CARD_STYLE}>
                      <div style={MARKET_ICON_BADGE_STYLE}>G{lot.grade}</div>
                      <div style={{ minWidth: 0, flex: 1 }}>
                        <div style={{ color: "var(--ttd-parchment)", fontWeight: 600 }}>{lot.name}</div>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                          {humanizeSlug(lot.kind)} · G{lot.grade}
                        </div>
                      </div>
                      <span style={{ color: "var(--ttd-amber-wood)", fontWeight: 600 }}>
                        {formatLt(lot.price_lt)}
                      </span>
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
              ) : featuredAuctionLots.length > 0 ? (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {featuredAuctionLots.slice(0, 6).map((lot) => (
                    <div key={lot.lot_id} style={MARKET_CARD_STYLE}>
                      <div style={MARKET_ICON_BADGE_STYLE}>
                        {(lot.category.trim()[0] ?? "宝").toUpperCase()}
                      </div>
                      <div style={{ minWidth: 0, flex: 1 }}>
                        <div style={{ color: "var(--ttd-parchment)", fontWeight: 600 }}>{lot.name}</div>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                          {humanizeSlug(lot.category)} · {humanizeSlug(lot.status)}
                        </div>
                      </div>
                      <span style={{ color: "var(--ttd-amber-wood)", fontWeight: 600 }}>
                        {formatLt(lot.current_bid_lt > 0 ? lot.current_bid_lt : lot.reserve_lt)}
                      </span>
                    </div>
                  ))}
                </div>
              ) : (
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "No showcase lots currently on shelf.", "Hiện không có lô trưng bày.")}
                </div>
              )}
            </section>
          )}

          {(activeTab === "all" || activeTab === "auctions") && (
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
                    <div key={auc.auction_id} style={MARKET_CARD_STYLE}>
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
          )}
        </>
      )}
    </div>
  );
}

export default MarketPanel;
