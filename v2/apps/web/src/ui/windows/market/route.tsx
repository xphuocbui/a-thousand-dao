/**
 * Auto-registered `market` panel implementing v1 `06_market.png` warm parchment parity.
 *
 * Layout:
 * - Top parchment bar: Pool balance · Reserve Stash · World Economy › · Spirit Stones pill.
 * - 4 v1 tabs with real painted icons: Buy | Sell | Pavilion | Auctions.
 * - Search row (`<UncontrolledTextInput>` + category & sort dropdowns).
 * - 2-column split body: grouped listings on left, `SELECTED` detail card on right.
 */

import { useMemo, useState } from "react";
import type {
  AuctionDetailView,
  EconomyDetailView,
  InventoryView,
  MarketView,
  SectView,
} from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  PANEL_CARD_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  buildMarketListings,
  extractMarketSectId,
  formatMarketTitle,
  formatPriceDelta,
  marketIconSocketStyle,
  type MarketCategoryFilter,
  type MarketListing,
  type MarketSortMode,
  type MarketTabId,
} from "./market_helpers.js";
import { MarketDetailPane } from "./MarketDetailPane.js";
import { MarketListPane } from "./MarketListPane.js";
import { MarketShadowDeskTab } from "./MarketShadowDeskTab.js";

export const route: WindowRouteMeta = {
  kind: "market",
  surface: "panel",
  hotkey: "m",
  titleKey: "ui.market.title",
};

const TABS: ReadonlyArray<{
  readonly id: MarketTabId;
  readonly en: string;
  readonly vi: string;
  readonly icon: string;
}> = [
  { id: "buy", en: "Buy", vi: "Mua", icon: "/assets/icons/ui/bubble_market.png" },
  { id: "sell", en: "Sell", vi: "Bán", icon: "/assets/icons/hud/res_linh_thach.png" },
  { id: "pavilion", en: "Pavilion", vi: "Bảo các", icon: "/assets/icons/ui/win_provinces.png" },
  { id: "auctions", en: "Auctions", vi: "Đấu giá", icon: "/assets/icons/ui/medallion_auction_bell.png" },
  { id: "shadow_desk", en: "Shadow", vi: "Chợ Đen", icon: "/assets/icons/symbols/elem_am.png" },
];

function MarketPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedMarketId = useResolvedSubject("market", subject);
  const [selectedMarketId, setSelectedMarketId] = useState("");
  const [activeTab, setActiveTab] = useState<MarketTabId>("buy");
  const [foldedSearch, setFoldedSearch] = useState("");
  const [catFilter, setCatFilter] = useState<MarketCategoryFilter>("all");
  const [sortMode, setSortMode] = useState<MarketSortMode>("default");
  const [selectedListingId, setSelectedListingId] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const effectiveMarketId = selectedMarketId || resolvedMarketId;

  const query = useWindowQuery<MarketView & { readonly kind: "market_detail" }>(
    `market_detail:${effectiveMarketId || "default"}`,
    { kind: "market_detail", market_id: effectiveMarketId.length > 0 ? effectiveMarketId : null },
  );
  const economyQuery = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>(
    "economy_detail:market_panel",
    { kind: "economy_detail" },
  );
  const auctionQuery = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    "auction_detail:market_panel",
    { kind: "auction_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "inventory:market_sell",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 60 },
  );

  const data = query.data;
  const ownerSectId = data !== null ? extractMarketSectId(data.market_id) : null;
  const sectQuery = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:mkt:${ownerSectId ?? "none"}`,
    ownerSectId !== null ? { kind: "sect_detail", sect_id: ownerSectId } : { kind: "sect_detail", sect_id: null },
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
      invQuery.refetch();
    }
  };

  const spreads = economyQuery.data?.spreads ?? [];
  const spreadLabel = data !== null ? (spreads.find((s) => s.market_id === data.market_id)?.label ?? null) : null;
  const resolvedSectName =
    spreadLabel ?? (ownerSectId !== null && sectQuery.data?.sect_id === ownerSectId ? sectQuery.data.name : null);
  const marketTitle = data !== null ? formatMarketTitle(data.name, data.market_id, resolvedSectName, lang) : "";

  const allListings = useMemo(() => {
    if (data === null) return [];
    return buildMarketListings(data.prices, data.showcase_lots, lang);
  }, [data, lang]);

  const filteredListings = useMemo(() => {
    const out = allListings.filter((item) => {
      if (catFilter !== "all" && item.category !== catFilter) return false;
      if (foldedSearch.length > 0) {
        const hay = `${item.name} ${item.subtitle} ${item.goodId ?? ""}`.toLowerCase();
        if (!hay.includes(foldedSearch)) return false;
      }
      return true;
    });
    if (sortMode === "price_asc") out.sort((a, b) => a.priceLt - b.priceLt);
    else if (sortMode === "price_desc") out.sort((a, b) => b.priceLt - a.priceLt);
    else if (sortMode === "delta_desc" || sortMode === "default") out.sort((a, b) => b.priceIndex - a.priceIndex);
    else if (sortMode === "stock_desc") out.sort((a, b) => b.stock - a.stock);
    return out;
  }, [allListings, catFilter, foldedSearch, sortMode]);

  const activeListing: MarketListing | null =
    filteredListings.find((l) => l.id === selectedListingId) ?? filteredListings[0] ?? null;

  const readyArbitrageCount = useMemo(
    () => allListings.filter((l) => Math.abs(l.priceIndex - 1) >= 0.1).length,
    [allListings],
  );

  const handleBuy = (listing: MarketListing, qty: number): void => {
    if (data === null) return;
    if (listing.source === "showcase" && listing.itemId !== undefined) {
      void runAction(() =>
        dispatchWindowCommand({
          kind: "market_buy_showcase",
          market_id: data.market_id,
          item_id: listing.itemId!,
        }),
      );
      return;
    }
    if (listing.goodId !== undefined) {
      void runAction(() =>
        dispatchWindowCommand({
          kind: "market_trade",
          market_id: data.market_id,
          good_id: listing.goodId!,
          side: "buy",
          qty,
        }),
      );
    }
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }} data-testid="window-market">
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
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading regional market...", "Đang tải phường thị...")}</div>
      )}
      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <>
          {/* Top parchment bar matching 06_market.png */}
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: 6,
              padding: "4px 6px",
              borderRadius: 3,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-card)",
              fontSize: 11,
              fontVariantNumeric: "tabular-nums",
            }}
          >
            <img src="/assets/map/symbols/market.png" alt="" width={18} height={18} style={{ borderRadius: 2, objectFit: "contain" }} />
            <strong
              data-testid="market-name"
              style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 14, color: "var(--ttd-ink-dark)", maxWidth: 225, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}
            >
              {marketTitle}
            </strong>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Pool:", "Quỹ:")} <strong style={{ color: "var(--ttd-ink-dark)" }}>{formatLt(data.pool_balance_lt)}</strong>
            </span>
            <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 4 }}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-active"
                style={{ fontSize: 10, padding: "2px 7px", display: "inline-flex", alignItems: "center", gap: 4 }}
                onClick={() => navigateToWindow("economy")}
              >
                <img src="/assets/icons/ui/win_economy.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "World Economy ›", "Kinh Tế ›")}
              </button>
              <span
                data-testid="market-player-balance"
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 3,
                  padding: "2px 7px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-brass-bright)",
                  backgroundColor: "var(--ttd-tab-active-bg)",
                  color: "var(--ttd-gold-tab)",
                  fontWeight: 700,
                  fontSize: 11,
                }}
              >
                <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
                {formatLt(data.player_balance_lt)}
              </span>
            </div>
          </div>

          {/* 5 v1 tabs (incl. restored Shadow Desk / Chợ Đen) */}
          <div role="tablist" style={{ display: "grid", gridTemplateColumns: "repeat(5, minmax(0, 1fr))", gap: 3 }}>
            {TABS.map((t) => {
              const active = activeTab === t.id;
              return (
                <button
                  key={t.id}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => setActiveTab(t.id)}
                  data-testid={`market-tab-${t.id}`}
                  style={{
                    ...PANEL_TAB_STYLE,
                    border: active
                      ? "1px solid var(--ttd-brass-bright)"
                      : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: active
                      ? "var(--ttd-tab-active-bg)"
                      : "var(--ttd-parchment-tab)",
                    color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                    justifyContent: "center",
                    fontSize: 11.5,
                    padding: "4px 6px",
                  }}
                >
                  <img src={t.icon} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                  {uiText(lang, t.en, t.vi)}
                </button>
              );
            })}
          </div>

          {/* Search & filter row */}
          {(activeTab === "buy" || activeTab === "sell") && (
            <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 92px 92px", gap: 4 }}>
              <UncontrolledTextInput
                id="market-search-input"
                className="ttd-input"
                type="search"
                ariaLabel={uiText(lang, "Search market items", "Tìm vật phẩm phường thị")}
                placeholder={uiText(lang, "Search items... (Ctrl+F)", "Tìm vật phẩm...")}
                debounceMs={80}
                onDebouncedChange={(_raw, folded) => setFoldedSearch(folded)}
              />
              <select
                className="ttd-input"
                aria-label={uiText(lang, "Category filter", "Lọc loại")}
                value={catFilter}
                onChange={(e) => setCatFilter(e.target.value as MarketCategoryFilter)}
                style={{ fontSize: 11, padding: "2px 4px" }}
              >
                <option value="all">{uiText(lang, "All", "Tất cả")}</option>
                <option value="herb">{uiText(lang, "Herbs", "Linh thảo")}</option>
                <option value="ore">{uiText(lang, "Ores", "Linh khoáng")}</option>
                <option value="beast">{uiText(lang, "Beast", "Yêu tài")}</option>
                <option value="special">{uiText(lang, "Special", "Kỳ vật")}</option>
                <option value="gear">{uiText(lang, "Gear", "Pháp bảo")}</option>
                <option value="art">{uiText(lang, "Arts", "Công pháp")}</option>
              </select>
              <select
                className="ttd-input"
                aria-label={uiText(lang, "Sort order", "Sắp xếp")}
                value={sortMode}
                onChange={(e) => setSortMode(e.target.value as MarketSortMode)}
                style={{ fontSize: 11, padding: "2px 4px" }}
              >
                <option value="default">{uiText(lang, "Default", "Mặc định")}</option>
                <option value="delta_desc">{uiText(lang, "Spread ↓", "Biến động ↓")}</option>
                <option value="price_asc">{uiText(lang, "Price ↑", "Giá ↑")}</option>
                <option value="price_desc">{uiText(lang, "Price ↓", "Giá ↓")}</option>
                <option value="stock_desc">{uiText(lang, "Stock ↓", "Tồn kho ↓")}</option>
              </select>
            </div>
          )}

          {/* BUY: 2-column split body */}
          {activeTab === "buy" && (
            <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.32fr) minmax(0, 0.94fr)", gap: 7, alignItems: "start" }}>
              <MarketListPane
                listings={filteredListings}
                selectedId={activeListing?.id ?? null}
                onSelect={setSelectedListingId}
                spreadsCount={spreads.length}
                readyRoutes={readyArbitrageCount}
                lang={lang}
              />
              <MarketDetailPane
                listing={activeListing}
                playerBalanceLt={data.player_balance_lt}
                busy={busyCmd}
                marketLabel={marketTitle}
                lang={lang}
                onBuy={handleBuy}
              />
            </div>
          )}

          {/* SELL: player inventory items */}
          {activeTab === "sell" && (
            <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
                <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13 }}>
                  {uiText(lang, "YOUR INVENTORY TO SELL", "VẬT PHẨM CÓ THỂ BÁN")}
                </strong>
                <span style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>{invQuery.data?.items.length ?? 0}</span>
              </div>
              {(invQuery.data?.items.length ?? 0) === 0 ? (
                <div style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "8px 4px" }}>
                  {uiText(lang, "No tradeable items in your satchel right now.", "Hành trang hiện chưa có vật phẩm để bán.")}
                </div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 320, overflowY: "auto" }}>
                  {(invQuery.data?.items ?? [])
                    .filter((it) => foldedSearch.length === 0 || it.name.toLowerCase().includes(foldedSearch))
                    .map((it) => (
                      <div
                        key={it.id}
                        style={{
                          display: "flex",
                          alignItems: "center",
                          gap: 7,
                          padding: "5px 6px",
                          borderRadius: 3,
                          border: "1px solid var(--ttd-parchment-border)",
                          backgroundColor: "var(--ttd-parchment-recess)",
                          fontSize: 11.5,
                        }}
                      >
                        <span style={marketIconSocketStyle(30)}>
                          <img src={resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)} alt="" width={26} height={26} style={{ objectFit: "contain" }} />
                        </span>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                          <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{humanizeSlug(it.kind)} · ×{formatNum(it.qty, 0)}</div>
                        </div>
                        <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                          {formatLt(it.value_lt)}
                        </span>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "market_trade",
                                market_id: data.market_id,
                                good_id: it.template_id ?? it.id,
                                side: "sell",
                                qty: 1,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Sell", "Bán")}
                        </button>
                      </div>
                    ))}
                </div>
              )}
            </section>
          )}

          {/* PAVILION: Great Markets network switcher + featured lots */}
          {activeTab === "pavilion" && (
            <section style={{ ...PANEL_CARD_STYLE, gap: 6 }}>
              <div style={{ borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3, fontFamily: "var(--ttd-font-heading)", fontSize: 13, fontWeight: 700 }}>
                {uiText(lang, "GREAT MARKETS NETWORK", "MẠNG LƯỚI ĐẠI PHƯỜNG THỊ")} ({spreads.length})
              </div>
              <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
                {spreads.map((sp) => {
                  const delta = formatPriceDelta(sp.price_index);
                  const current = sp.market_id === data.market_id;
                  return (
                    <button
                      key={sp.market_id}
                      type="button"
                      onClick={() => {
                        setSelectedMarketId(sp.market_id);
                        setActiveTab("buy");
                      }}
                      style={{
                        display: "flex",
                        alignItems: "center",
                        gap: 6,
                        padding: "6px 7px",
                        borderRadius: 3,
                        border: current ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                        backgroundColor: current ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-recess)",
                        color: current ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                        fontFamily: "inherit",
                        textAlign: "left",
                        cursor: "pointer",
                      }}
                    >
                      <img src="/assets/map/symbols/market.png" alt="" width={22} height={22} style={{ borderRadius: 2, objectFit: "contain", flexShrink: 0 }} />
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <div style={{ fontSize: 11.5, fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{sp.label}</div>
                        <div style={{ fontSize: 10, opacity: 0.8 }}>{uiText(lang, "Pool", "Quỹ")}: {formatLt(sp.pool_balance_lt)}</div>
                      </div>
                      <span style={{ fontSize: 10, fontWeight: 700, color: current ? "var(--ttd-gold-tab)" : delta.colorVar }}>{delta.label}</span>
                    </button>
                  );
                })}
              </div>
            </section>
          )}

          {/* AUCTIONS: scheduled & live lots */}
          {activeTab === "auctions" && (
            <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
                <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13 }}>
                  {uiText(lang, "AUCTION SCHEDULE", "LỊCH ĐẤU GIÁ")} ({data.auctions.length})
                </strong>
                <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => navigateToWindow("auction")}>
                  {uiText(lang, "Auction House ›", "Đấu Giá Hành ›")}
                </button>
              </div>
              <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 330, overflowY: "auto" }}>
                {data.auctions.slice(0, 18).map((auc) => (
                  <div
                    key={auc.auction_id}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 7,
                      padding: "5px 7px",
                      borderRadius: 3,
                      border: "1px solid var(--ttd-parchment-border)",
                      backgroundColor: "var(--ttd-parchment-recess)",
                      fontSize: 11.5,
                    }}
                  >
                    <span style={marketIconSocketStyle(26)}>
                      <img src="/assets/icons/ui/medallion_auction_bell.png" alt="" width={20} height={20} style={{ objectFit: "contain" }} />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                        {auc.place_name} {auc.is_great_seat ? "★" : ""}
                      </div>
                      <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
                        {humanizeSlug(auc.status)} · S{auc.fire_season} · {auc.lot_count} lots
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-active"
                      disabled={busyCmd}
                      onClick={() => void runAction(() => dispatchWindowCommand({ kind: "auction_enter", auction_id: auc.auction_id }))}
                    >
                      {uiText(lang, "Enter", "Vào")}
                    </button>
                  </div>
                ))}
              </div>
            </section>
          )}
          {/* SHADOW DESK (Chợ Đen / Hắc Thị) */}
          {activeTab === "shadow_desk" && (
            <MarketShadowDeskTab
              marketId={data.market_id}
              showcaseLots={data.showcase_lots}
              inventoryItems={invQuery.data?.items ?? []}
              busy={busyCmd}
              lang={lang}
              onRunAction={runAction}
            />
          )}
        </>
      )}
    </div>
  );
}

export default MarketPanel;
