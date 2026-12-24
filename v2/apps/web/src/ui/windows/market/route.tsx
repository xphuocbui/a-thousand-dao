/**
 * Auto-registered `market` panel implementing v1 `06_market.png` warm parchment parity.
 *
 * - Exact Rust `market_ops` class keys for Buy/Sell payloads.
 * - Full NFD diacritic-folded search (`fold()`) across both query and listings.
 * - Header shows tier range `(T0–T3)`, Open badge, carry weight, and balance.
 * - Pavilion tab includes curated showcase lots + Claim Box + Great Markets network.
 * - Shadow Desk tab is gated to live black-market locations (`place_kind === "black_market"`).
 */

import { useMemo, useState } from "react";
import type {
  AuctionDetailView,
  CharacterView,
  EconomyDetailView,
  InventoryView,
  MarketView,
  PlaceDetailView,
  SectView,
} from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { PANEL_CARD_STYLE, PANEL_TAB_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  humanizeSlug,
  navigateToWindow,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  MARKET_CARRY_CAP_WT,
  buildMarketListings,
  computeArbitrageSummary,
  computeCarryWeight,
  extractMarketSectId,
  formatMarketItemKind,
  formatMarketTitle,
  formatPriceDelta,
  marketIconSocketStyle,
  resolveItemIconUrl,
  resolveMarketClassId,
  trMarket,
  type MarketCategoryFilter,
  type MarketListing,
  type MarketSortMode,
  type MarketTabId,
} from "./market_helpers.js";
import { MarketDetailPane } from "./MarketDetailPane.js";
import { MarketListPane } from "./MarketListPane.js";
import { MarketSellTab } from "./MarketSellTab.js";
import { MarketShadowDeskTab } from "./MarketShadowDeskTab.js";

export const route: WindowRouteMeta = {
  kind: "market",
  surface: "panel",
  hotkey: "m",
  titleKey: "ui.market.title",
};

const BASE_TABS: ReadonlyArray<{
  readonly id: MarketTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}> = [
  { id: "buy", en: "Buy", vi: "Mua", zh: "购买", icon: "/assets/icons/ui/bubble_market.png" },
  { id: "sell", en: "Sell", vi: "Bán", zh: "出售", icon: "/assets/icons/hud/res_linh_thach.png" },
  { id: "pavilion", en: "Pavilion", vi: "Bảo các", zh: "宝阁", icon: "/assets/icons/ui/win_provinces.png" },
  { id: "auctions", en: "Auctions", vi: "Đấu giá", zh: "拍卖", icon: "/assets/icons/ui/medallion_auction_bell.png" },
  { id: "shadow_desk", en: "Shadow", vi: "Chợ Đen", zh: "黑市", icon: "/assets/icons/symbols/elem_am.png" },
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
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 100 },
  );
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "character_detail:market_player",
    { kind: "character_detail", person_id: null },
  );
  const playerLocationId = playerQuery.data?.location_id ?? null;
  const placeQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:mkt:${playerLocationId ?? "none"}`,
    { kind: "place_detail", place_id: playerLocationId ?? "" },
    playerLocationId !== null && playerLocationId.length > 0,
  );
  const isBlackMarket = placeQuery.data?.place_kind === "black_market";

  const data = query.data;
  const ownerSectId = data !== null ? extractMarketSectId(data.market_id) : null;
  const sectQuery = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:mkt:${ownerSectId ?? "none"}`,
    ownerSectId !== null ? { kind: "sect_detail", sect_id: ownerSectId } : { kind: "sect_detail", sect_id: null },
  );

  const visibleTabs = isBlackMarket ? BASE_TABS : BASE_TABS.filter((t) => t.id !== "shadow_desk");
  const effectiveTab: MarketTabId = !isBlackMarket && activeTab === "shadow_desk" ? "buy" : activeTab;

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
        const hay = fold(`${item.name} ${item.subtitle} ${item.goodId ?? ""} ${item.classId ?? ""}`);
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

  const arbitrage = useMemo(() => computeArbitrageSummary(spreads), [spreads]);
  const carryWeight = useMemo(() => computeCarryWeight(invQuery.data?.items ?? []), [invQuery.data?.items]);
  const isOpen = data !== null && (data.prices.length > 0 || data.showcase_lots.length > 0);

  const handleBuy = (listing: MarketListing, qty: number): void => {
    if (data === null) return;
    if (listing.source === "showcase" && listing.itemId !== undefined) {
      void runAction(() =>
        dispatchWindowCommand({ kind: "market_buy_showcase", market_id: data.market_id, item_id: listing.itemId! }),
      );
      return;
    }
    const targetClassId =
      listing.classId ??
      (listing.goodId !== undefined ? resolveMarketClassId(listing.goodId, listing.category, listing.grade) : "");
    if (targetClassId.length > 0) {
      void runAction(() =>
        dispatchWindowCommand({
          kind: "market_trade",
          market_id: data.market_id,
          good_id: targetClassId,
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
        <div style={NOTICE_STYLE}>{trMarket(lang, "Loading regional market...", "Đang tải phường thị...", "正在载入坊市...")}</div>
      )}
      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <>
          {/* Top parchment bar matching 06_market.png: tier range, Open badge, Pool, Carry wt, Balance */}
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: 6,
              padding: "4px 7px",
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
              style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 14, color: "var(--ttd-ink-dark)", whiteSpace: "nowrap" }}
            >
              {marketTitle} (T0–T3)
            </strong>
            <span
              data-testid="market-status-badge"
              style={{
                padding: "1px 6px",
                borderRadius: 2,
                border: `1px solid ${isOpen ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)"}`,
                backgroundColor: isOpen ? "var(--ttd-delta-pos-bg)" : "var(--ttd-parchment-recess)",
                color: isOpen ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                fontSize: 10,
                fontWeight: 700,
              }}
            >
              {isOpen ? trMarket(lang, "Open", "Mở cửa", "营业中") : trMarket(lang, "Closed", "Đóng cửa", "已歇业")}
            </span>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {trMarket(lang, "Pool:", "Quỹ:", "公池：")} <strong style={{ color: "var(--ttd-ink-dark)" }}>{formatLt(data.pool_balance_lt)}</strong>
            </span>
            <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 4 }}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                data-testid="market-carry-weight"
                onClick={() => navigateToWindow("inventory")}
                style={{ fontSize: 10, padding: "2px 6px" }}
              >
                {carryWeight}/{MARKET_CARRY_CAP_WT} wt ›
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-active"
                style={{ fontSize: 10, padding: "2px 7px", display: "inline-flex", alignItems: "center", gap: 4 }}
                onClick={() => navigateToWindow("economy")}
              >
                <img src="/assets/icons/ui/win_economy.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
                {trMarket(lang, "World Economy ›", "Kinh Tế ›", "天下经济 ›")}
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

          {/* Tabs */}
          <div role="tablist" style={{ display: "grid", gridTemplateColumns: `repeat(${visibleTabs.length}, minmax(0, 1fr))`, gap: 3 }}>
            {visibleTabs.map((t) => {
              const active = effectiveTab === t.id;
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
                    border: active ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: active ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
                    color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                    justifyContent: "center",
                    fontSize: 11.5,
                    padding: "4px 6px",
                  }}
                >
                  <img src={t.icon} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                  {trMarket(lang, t.en, t.vi, t.zh)}
                </button>
              );
            })}
          </div>

          {/* Search & filter row */}
          {(effectiveTab === "buy" || effectiveTab === "sell") && (
            <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 104px 104px", gap: 4 }}>
              <UncontrolledTextInput
                id="market-search-input"
                className="ttd-input"
                type="search"
                ariaLabel={trMarket(lang, "Search market items", "Tìm vật phẩm phường thị", "搜索坊市货品")}
                placeholder={trMarket(lang, "Search items... (Ctrl+F)", "Tìm vật phẩm...", "搜索物品...")}
                debounceMs={80}
                onDebouncedChange={(_raw, folded) => setFoldedSearch(fold(folded))}
              />
              <select
                className="ttd-input"
                aria-label={trMarket(lang, "Category filter", "Lọc loại", "分类筛选")}
                value={catFilter}
                onChange={(e) => setCatFilter(e.target.value as MarketCategoryFilter)}
                style={{ fontSize: 11, padding: "2px 4px" }}
              >
                <option value="all">{trMarket(lang, "All", "Tất cả", "全部")}</option>
                <option value="herb">{trMarket(lang, "Herbs", "Linh thảo", "灵草")}</option>
                <option value="ore">{trMarket(lang, "Ores", "Linh khoáng", "灵矿")}</option>
                <option value="beast">{trMarket(lang, "Beast", "Yêu tài", "妖材")}</option>
                <option value="special">{trMarket(lang, "Special", "Kỳ vật", "奇物")}</option>
                <option value="gear">{trMarket(lang, "Gear", "Pháp bảo", "法宝")}</option>
                <option value="art">{trMarket(lang, "Arts", "Công pháp", "功法")}</option>
              </select>
              <select
                className="ttd-input"
                aria-label={trMarket(lang, "Sort order", "Sắp xếp", "排序")}
                value={sortMode}
                onChange={(e) => setSortMode(e.target.value as MarketSortMode)}
                style={{ fontSize: 11, padding: "2px 4px" }}
              >
                <option value="default">{trMarket(lang, "Default", "Mặc định", "默认")}</option>
                <option value="delta_desc">{trMarket(lang, "Spread ↓", "Biến động ↓", "价差 ↓")}</option>
                <option value="price_asc">{trMarket(lang, "Price ↑", "Giá ↑", "价格 ↑")}</option>
                <option value="price_desc">{trMarket(lang, "Price ↓", "Giá ↓", "价格 ↓")}</option>
                <option value="stock_desc">{trMarket(lang, "Stock ↓", "Tồn kho ↓", "库存 ↓")}</option>
              </select>
            </div>
          )}

          {/* BUY: 2-column split body */}
          {effectiveTab === "buy" && (
            <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.32fr) minmax(0, 0.94fr)", gap: 7, alignItems: "start" }}>
              <MarketListPane
                listings={filteredListings}
                selectedId={activeListing?.id ?? null}
                onSelect={setSelectedListingId}
                spreadsCount={spreads.length}
                readyRoutes={arbitrage.readyRoutes}
                blockedRoutes={arbitrage.blockedRoutes}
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

          {/* SELL: 2-column split with qty controls, filters & detail pane */}
          {effectiveTab === "sell" && (
            <MarketSellTab
              items={invQuery.data?.items ?? []}
              foldedSearch={foldedSearch}
              catFilter={catFilter}
              sortMode={sortMode}
              busy={busyCmd}
              lang={lang}
              onSell={(classId, qty) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "market_trade",
                    market_id: data.market_id,
                    good_id: classId,
                    side: "sell",
                    qty,
                  }),
                )
              }
            />
          )}

          {/* PAVILION: Curated shop showcase lots + Claim Box + Great Markets network */}
          {effectiveTab === "pavilion" && (
            <div style={{ display: "flex", flexDirection: "column", gap: 7 }} data-testid="market-pavilion-tab">
              <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13 }}>
                    {trMarket(lang, "PAVILION SHOWCASE LOTS", "VẬT PHẨM BẢO CÁC", "宝阁珍品")} ({data.showcase_lots.length})
                  </strong>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-active"
                    disabled={busyCmd}
                    data-testid="btn-market-collect-claim-box"
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "collect_claim_box", auction_id: null }))}
                  >
                    {trMarket(lang, "Collect Claim Box", "Nhận Hòm Lưu Giữ", "领取拍品")}
                  </button>
                </div>
                {data.showcase_lots.length === 0 ? (
                  <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
                    {trMarket(lang, "No Pavilion showcase lots stocked this season.", "Mùa này Bảo Các chưa có hàng trưng bày.", "本季宝阁暂无陈列珍品。")}
                  </div>
                ) : (
                  <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
                    {data.showcase_lots.map((lot) => (
                      <div key={lot.item_id} style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: 11 }}>
                        <span style={marketIconSocketStyle(30)}>
                          <img src={resolveItemIconUrl(lot.kind, lot.name)} alt="" width={26} height={26} style={{ objectFit: "contain" }} />
                        </span>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{lot.name}</div>
                          <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{formatMarketItemKind(lot.kind, lang)} · T{lot.grade}</div>
                        </div>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          disabled={busyCmd || data.player_balance_lt < lot.price_lt}
                          onClick={() => void runAction(() => dispatchWindowCommand({ kind: "market_buy_showcase", market_id: data.market_id, item_id: lot.item_id }))}
                        >
                          {formatLt(lot.price_lt)}
                        </button>
                      </div>
                    ))}
                  </div>
                )}
              </section>

              <section style={{ ...PANEL_CARD_STYLE, gap: 6 }}>
                <div style={{ borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3, fontFamily: "var(--ttd-font-heading)", fontSize: 13, fontWeight: 700 }}>
                  {trMarket(lang, "GREAT MARKETS NETWORK", "MẠNG LƯỚI ĐẠI PHƯỜNG THỊ", "大坊市网络")} ({spreads.length})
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
                          <div style={{ fontSize: 10, opacity: 0.8 }}>{trMarket(lang, "Pool", "Quỹ", "公池")}: {formatLt(sp.pool_balance_lt)}</div>
                        </div>
                        <span style={{ fontSize: 10, fontWeight: 700, color: current ? "var(--ttd-gold-tab)" : delta.colorVar }}>{delta.label}</span>
                      </button>
                    );
                  })}
                </div>
              </section>
            </div>
          )}

          {/* AUCTIONS: scheduled & live lots */}
          {effectiveTab === "auctions" && (
            <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
                <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13 }}>
                  {trMarket(lang, "AUCTION SCHEDULE", "LỊCH ĐẤU GIÁ", "拍卖日程")} ({data.auctions.length})
                </strong>
                <div style={{ display: "flex", gap: 4 }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "collect_claim_box", auction_id: null }))}
                  >
                    {trMarket(lang, "Claim Box", "Nhận Hòm", "领取箱")}
                  </button>
                  <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => navigateToWindow("auction")}>
                    {trMarket(lang, "Auction House ›", "Đấu Giá Hành ›", "拍卖行 ›")}
                  </button>
                </div>
              </div>
              <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 330, overflowY: "auto" }}>
                {data.auctions.slice(0, 18).map((auc) => (
                  <div
                    key={auc.auction_id}
                    style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 7px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: 11.5 }}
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
                      {trMarket(lang, "Enter", "Vào", "进入")}
                    </button>
                  </div>
                ))}
              </div>
            </section>
          )}

          {/* SHADOW DESK (gated to live black markets only) */}
          {effectiveTab === "shadow_desk" && (
            <MarketShadowDeskTab
              marketId={data.market_id}
              isBlackMarket={isBlackMarket}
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
