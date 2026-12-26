/**
 * Auto-registered `market` panel implementing v1 `06_market.png` warm parchment parity.
 *
 * Fixes RC08-P0-18 (`isAtMarketHere` matches ALL 501 regional market towns via server
 * `is_local_market` or exact `market_detail(playerLocationId).market_id === data.market_id`),
 * RC08-P1-33 (item lock filtering & pagination > 500), RC08-P1-34 (cargo capacity,
 * Formula G sell quote, black-market hub fallback, gated Auction enter nav, claim box count),
 * RC08-P1-47 (`locked`), RC08-P2-15 (removed dead `auctionQuery`, dynamic tier badge),
 * and RC08-P3-09 (removed redundant `<WindowTooltipPortal />`).
 */

import { useEffect, useMemo, useState } from "react";
import type {
  CharacterView,
  EconomyDetailView,
  InventoryView,
  MarketView,
  PlaceDetailView,
  SectView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { fold } from "../../../l10n/text_norm.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { PANEL_TAB_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  formatUserCommandError,
  useResolvedSection,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  buildMarketListings,
  computeArbitrageSummary,
  computeCargoCapacity,
  computeCarryWeight,
  extractMarketSectId,
  formatMarketTitle,
  isMarketShadowDeskActive,
  isShowcaseLotBuyableHere,
  resolveMarketClassId,
  trMarket,
  type ExtendedMarketItemDto,
  type MarketCategoryFilter,
  type MarketListing,
  type MarketSortMode,
  type MarketTabId,
} from "./market_helpers.js";
import { MarketDetailPane } from "./MarketDetailPane.js";
import { MarketHeaderBar } from "./MarketHeaderBar.js";
import { MarketListPane } from "./MarketListPane.js";
import { MarketAuctionsTab, MarketPavilionTab } from "./MarketNetworkTabs.js";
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

function MarketPanel({ subject, section, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedMarketId = useResolvedSubject("market", subject);
  const resolvedSection = useResolvedSection("market", section);
  const [selectedMarketId, setSelectedMarketId] = useState("");
  const [activeTab, setActiveTab] = useState<MarketTabId>("buy");
  const [rawSearch, setRawSearch] = useState("");
  const [foldedSearch, setFoldedSearch] = useState("");
  const [catFilter, setCatFilter] = useState<MarketCategoryFilter>("all");
  const [sortMode, setSortMode] = useState<MarketSortMode>("default");
  const [selectedListingId, setSelectedListingId] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [extraInvItems, setExtraInvItems] = useState<readonly ExtendedMarketItemDto[]>([]);
  const [invPageError, setInvPageError] = useState<string | null>(null);

  const effectiveMarketId = selectedMarketId || resolvedMarketId;

  useEffect(() => {
    setSelectedMarketId("");
  }, [resolvedMarketId]);

  useEffect(() => {
    if (resolvedSection.length === 0) return;
    setActiveTab("buy");
    setCatFilter("all");
    setRawSearch("");
    setFoldedSearch("");
    setSelectedListingId(`bulk:${resolvedSection}`);
  }, [resolvedSection]);

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const el = document.getElementById("market-search-input");
        if (el instanceof HTMLInputElement) {
          ev.preventDefault();
          el.focus();
          el.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const query = useWindowQuery<MarketView & { readonly kind: "market_detail" }>(
    `market_detail:${effectiveMarketId || "default"}`,
    { kind: "market_detail", market_id: effectiveMarketId.length > 0 ? effectiveMarketId : null },
  );
  const economyQuery = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>(
    "economy_detail:market_panel",
    { kind: "economy_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "inventory:market_sell",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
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
  // Resolve the player's own regional market ID directly via Rust `market_of_region`.
  const playerMarketQuery = useWindowQuery<MarketView & { readonly kind: "market_detail" }>(
    `market_detail:local_loc:${playerLocationId ?? "none"}`,
    { kind: "market_detail", market_id: playerLocationId ?? null },
    playerLocationId !== null && playerLocationId.length > 0 && placeQuery.data?.has_market === true,
  );

  // Paginate inventory past 500 items so Sell / Shadow Desk never truncate large satchels.
  useEffect(() => {
    const total = invQuery.data?.total ?? 0;
    if (total <= 500) {
      setExtraInvItems([]);
      setInvPageError(null);
      return undefined;
    }
    let cancelled = false;
    setInvPageError(null);
    const offsets: number[] = [];
    for (let off = 500; off < total; off += 500) offsets.push(off);
    void Promise.all(
      offsets.map((offset) =>
        fetchWindowView<InventoryView & { readonly kind: "inventory" }>({
          kind: "inventory",
          filter: null,
          category: null,
          offset,
          limit: 500,
        })
          .then((r) => ({ items: r.items as readonly ExtendedMarketItemDto[], err: null as string | null }))
          .catch((e: unknown) => ({ items: [] as readonly ExtendedMarketItemDto[], err: e instanceof Error ? e.message : String(e) })),
      ),
    ).then((chunks) => {
      if (cancelled) return;
      setExtraInvItems(chunks.flatMap((c) => c.items));
      setInvPageError(chunks.find((c) => c.err !== null)?.err ?? null);
    });
    return () => {
      cancelled = true;
    };
  }, [invQuery.data?.total, invQuery.data?.items.length, revision]);

  const data = query.data;
  const ownerSectId = data !== null ? extractMarketSectId(data.market_id) : null;
  const sectQuery = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:mkt:${ownerSectId ?? "none"}`,
    { kind: "sect_detail", sect_id: ownerSectId },
    ownerSectId !== null,
  );

  // Key Shadow Desk strictly on the viewed market (`RC608-P0-05`), never `playerLocationId`.
  const hasShadowDesk = isMarketShadowDeskActive(data);
  const shadowFenceRate = data !== null ? data.shadow_fence_mult : 0;
  const visibleTabs = hasShadowDesk ? BASE_TABS : BASE_TABS.filter((t) => t.id !== "shadow_desk");
  const effectiveTab: MarketTabId = !hasShadowDesk && activeTab === "shadow_desk" ? "buy" : activeTab;

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<boolean> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      query.refetch();
      invQuery.refetch();
    }
    return res.ok;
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

  const tierRangeLabel = useMemo(() => {
    if (allListings.length === 0) return "";
    let minT = Infinity;
    let maxT = -Infinity;
    for (const l of allListings) {
      if (l.grade < minT) minT = l.grade;
      if (l.grade > maxT) maxT = l.grade;
    }
    if (!Number.isFinite(minT) || !Number.isFinite(maxT)) return "";
    return minT === maxT ? ` (T${minT})` : ` (T${minT}–T${maxT})`;
  }, [allListings]);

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

  const allInvItems = useMemo<readonly ExtendedMarketItemDto[]>(
    () => [...((invQuery.data?.items ?? []) as readonly ExtendedMarketItemDto[]), ...extraInvItems],
    [extraInvItems, invQuery.data?.items],
  );
  const arbitrage = useMemo(() => computeArbitrageSummary(spreads), [spreads]);
  const cargoVerified =
    data !== null &&
    typeof data.cargo_weight === "number" &&
    typeof data.cargo_capacity === "number" &&
    data.cargo_capacity > 0;
  const carryWeight = cargoVerified ? data.cargo_weight : computeCarryWeight(allInvItems);
  const cargoCap = cargoVerified ? data.cargo_capacity : computeCargoCapacity(allInvItems);

  // Fail closed while location queries resolve; separate market Open/Closed from remote read-only.
  const locationPending =
    data !== null &&
    typeof data.is_local_market !== "boolean" &&
    (playerQuery.loading ||
      placeQuery.loading ||
      (placeQuery.data?.has_market === true && !data.market_id.startsWith("l") && playerMarketQuery.loading));
  const isAtMarketHere = useMemo(() => {
    if (data === null) return false;
    if (typeof data.is_local_market === "boolean") return data.is_local_market;
    if (playerLocationId === null || placeQuery.data === null || placeQuery.loading) return false;
    if (!placeQuery.data.has_market) return false;
    if (data.market_id.startsWith("l")) return data.market_id === playerLocationId;
    if (playerMarketQuery.loading || playerMarketQuery.data === null) return false;
    return playerMarketQuery.data.market_id === data.market_id;
  }, [data, placeQuery.data, placeQuery.loading, playerLocationId, playerMarketQuery.data, playerMarketQuery.loading]);
  const isMarketOpen = data !== null && (data.prices.length > 0 || data.showcase_lots.length > 0);
  const disabledAll = busyCmd || locked;

  const handleBuy = (listing: MarketListing, qty: number): void => {
    if (data === null || !isAtMarketHere) return;
    const showcaseItemId = listing.itemId;
    if (listing.source === "showcase" && showcaseItemId !== undefined) {
      if (!isShowcaseLotBuyableHere({ place_id: listing.placeId ?? null }, playerLocationId, isAtMarketHere)) {
        return;
      }
      void runAction(() =>
        dispatchWindowCommand({ kind: "market_buy_showcase", market_id: data.market_id, item_id: showcaseItemId }),
      );
      return;
    }
    const targetGoodId =
      listing.goodId ??
      listing.classId ??
      resolveMarketClassId(listing.id, listing.category, listing.grade);
    if (targetGoodId.length > 0) {
      void runAction(() =>
        dispatchWindowCommand({
          kind: "market_trade",
          market_id: data.market_id,
          good_id: targetGoodId,
          side: "buy",
          qty,
        }),
      );
    }
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }} data-testid="window-market">
      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="market-command-status"
        >
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{trMarket(lang, "Loading regional market...", "Đang tải phường thị...", "正在载入坊市...")}</div>
      )}
      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {invPageError !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="market-inv-page-warning">
          {trMarket(
            lang,
            `Partial satchel loaded (pagination error: ${invPageError}).`,
            `Chỉ tải được một phần hành trang (lỗi phân trang: ${invPageError}).`,
            `仅载入部分行囊（分页失败：${invPageError}）。`,
          )}
        </div>
      )}

      {data !== null && (
        <>
          {!locationPending && !isAtMarketHere && (
            <div style={NOTICE_STYLE} role="status" data-testid="market-remote-readonly">
              {trMarket(
                lang,
                "Browsing a remote market (read-only). Travel to a market town in this region to trade.",
                "Đang xem phường thị ở xa (chỉ đọc). Hãy tới trấn/thành có chợ trong khu vực này để mua bán.",
                "正在远程浏览坊市（只读）。请前往此区域内的坊市城镇进行交易。",
              )}
            </div>
          )}

          <MarketHeaderBar
            marketTitle={marketTitle}
            tierRangeLabel={tierRangeLabel}
            isMarketOpen={isMarketOpen}
            isRemoteMarket={!isAtMarketHere}
            locationPending={locationPending}
            poolBalanceLt={data.pool_balance_lt}
            playerBalanceLt={data.player_balance_lt}
            carryWeight={carryWeight}
            cargoCap={cargoCap}
            cargoVerified={cargoVerified}
            lang={lang}
          />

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
                    fontSize: "var(--ttd-text-compact)",
                    padding: "4px 6px",
                  }}
                >
                  <img src={t.icon} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                  {trMarket(lang, t.en, t.vi, t.zh)}
                </button>
              );
            })}
          </div>

          {(effectiveTab === "buy" || effectiveTab === "sell") && (
            <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 104px 104px", gap: 4 }}>
              <UncontrolledTextInput
                id="market-search-input"
                className="ttd-input"
                type="search"
                defaultValue={rawSearch}
                ariaLabel={trMarket(lang, "Search market items", "Tìm vật phẩm phường thị", "搜索坊市货品")}
                placeholder={trMarket(lang, "Search items... (Ctrl+F)", "Tìm vật phẩm...", "搜索物品...")}
                debounceMs={80}
                onDebouncedChange={(raw, folded) => {
                  setRawSearch(raw);
                  setFoldedSearch(folded);
                }}
              />
              <select
                className="ttd-input"
                aria-label={trMarket(lang, "Category filter", "Lọc loại", "分类筛选")}
                value={catFilter}
                onChange={(e) => setCatFilter(e.target.value as MarketCategoryFilter)}
                style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }}
              >
                <option value="all">{trMarket(lang, "All", "Tất cả", "全部")}</option>
                <option value="herb">{trMarket(lang, "Herbs", "Linh thảo", "灵草")}</option>
                <option value="pill">{trMarket(lang, "Pills", "Đan dược", "丹药")}</option>
                <option value="talisman">{trMarket(lang, "Talismans", "Phù lục", "符箓")}</option>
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
                style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }}
              >
                <option value="default">{trMarket(lang, "Default", "Mặc định", "默认")}</option>
                <option value="delta_desc">{trMarket(lang, "Spread ↓", "Biến động ↓", "价差 ↓")}</option>
                <option value="price_asc">{trMarket(lang, "Price ↑", "Giá ↑", "价格 ↑")}</option>
                <option value="price_desc">{trMarket(lang, "Price ↓", "Giá ↓", "价格 ↓")}</option>
                <option value="stock_desc">{trMarket(lang, "Stock ↓", "Tồn kho ↓", "库存 ↓")}</option>
              </select>
            </div>
          )}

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
                playerLocationId={playerLocationId}
                isLocalMarket={isAtMarketHere}
                busy={disabledAll || !isAtMarketHere}
                marketLabel={marketTitle}
                lang={lang}
                onBuy={handleBuy}
              />
            </div>
          )}

          {effectiveTab === "sell" && (
            <MarketSellTab
              items={allInvItems}
              prices={data.prices}
              placeKind={placeQuery.data?.place_kind ?? null}
              foldedSearch={foldedSearch}
              catFilter={catFilter}
              sortMode={sortMode}
              busy={disabledAll || !isAtMarketHere}
              lang={lang}
              onSell={(itemId, qty) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "market_trade",
                    market_id: data.market_id,
                    good_id: itemId,
                    side: "sell",
                    qty,
                  }),
                )
              }
              onPawn={(itemId) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "pawn_item",
                    market_id: data.market_id,
                    item_id: itemId,
                  }),
                )
              }
              onSellCollector={(itemId, quoteLt) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "auction_extra_op",
                    op: "sell_phu_bao_collector",
                    auction_id: data.market_id,
                    lot_id: itemId,
                    bid_lt: quoteLt,
                  }),
                )
              }
            />
          )}

          {effectiveTab === "pavilion" && (
            <MarketPavilionTab
              data={data}
              spreads={spreads}
              busyCmd={disabledAll}
              isAtMarketHere={isAtMarketHere}
              playerLocationId={playerLocationId}
              {...(data.claim_box_count !== undefined ? { claimBoxCount: data.claim_box_count } : {})}
              lang={lang}
              onRunAction={runAction}
              onSelectMarket={(marketId) => {
                setSelectedMarketId(marketId);
                setActiveTab("buy");
              }}
            />
          )}

          {effectiveTab === "auctions" && (
            <MarketAuctionsTab
              data={data}
              busyCmd={disabledAll}
              isAtMarketHere={isAtMarketHere}
              playerLocationId={playerLocationId}
              {...(data.claim_box_count !== undefined ? { claimBoxCount: data.claim_box_count } : {})}
              lang={lang}
              onRunAction={runAction}
            />
          )}

          {effectiveTab === "shadow_desk" && (
            <MarketShadowDeskTab
              marketId={data.market_id}
              isBlackMarket={hasShadowDesk}
              isAtMarketHere={isAtMarketHere}
              playerBalanceLt={data.player_balance_lt}
              fenceRate={shadowFenceRate}
              {...(data.shadow_lots !== undefined ? { shadowLots: data.shadow_lots } : {})}
              inventoryItems={allInvItems}
              busy={disabledAll}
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
