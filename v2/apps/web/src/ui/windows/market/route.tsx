/**
 * Auto-registered `market` panel implementing v1 `17_market.png` warm parchment parity (`V12`).
 *
 * Pushes dynamic `WindowHost` title via `useWindowDynamicTitle`, mounts frameless
 * `MarketHeaderBar` + dark R-3 `MarketFilterChrome`, groups Buy/Sell into v1's 10-slot
 * `MARKET_CATEGORY_ORDER` inside `.ttd-v1-ground` `minmax(0, 1fr) 350px` split panes,
 * and preserves all live colocation, pagination, cargo, pawn, collector & shadow contracts.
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
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { fold } from "../../../l10n/text_norm.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  formatUserCommandError,
  humanizeSlug,
  useResolvedSection,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  buildListingItemCard, buildMarketListings, computeArbitrageSummary,
  computeCargoCapacity, computeCarryWeight, executeSurplusBatchSell,
  extractMarketSectId, formatMarketTitle, isMarketShadowDeskActive,
  isShowcaseLotBuyableHere, matchesMarketBuyCategory, matchesMarketSellCategory,
  orderListingsByCategory, resolveMarketClassId, sortDefaultMarketListings, trMarket,
  type ExtendedMarketItemDto, type MarketCategoryFilter, type MarketListing,
  type MarketSortMode, type MarketStoneFormat, type MarketTabId,
} from "./market_helpers.js";
import { MarketDetailPane } from "./MarketDetailPane.js";
import { MarketFilterChrome, type MarketTabDescriptor } from "./MarketFilterChrome.js";
import { MarketHeaderBar } from "./MarketHeaderBar.js";
import { MARKET_CATEGORY_PILLS, MarketListPane } from "./MarketListPane.js";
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
  const [stoneFormat, setStoneFormat] = useState<MarketStoneFormat>("plain");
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
    if (res.ok) {
      playGameSfx("sfx_trade_spirit_stones");
      query.refetch();
      invQuery.refetch();
    } else {
      playUiCue("refusal");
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
      if (!matchesMarketBuyCategory(item, catFilter)) return false;
      if (foldedSearch.length > 0) {
        const hay = fold(`${item.name} ${item.subtitle} ${item.goodId ?? ""} ${item.classId ?? ""}`);
        if (!hay.includes(foldedSearch)) return false;
      }
      return true;
    });
    if (sortMode === "price_asc") out.sort((a, b) => a.priceLt - b.priceLt);
    else if (sortMode === "price_desc") out.sort((a, b) => b.priceLt - a.priceLt);
    else if (sortMode === "delta_desc") out.sort((a, b) => b.priceIndex - a.priceIndex);
    else if (sortMode === "default") out.sort(sortDefaultMarketListings);
    else if (sortMode === "stock_desc") out.sort((a, b) => b.stock - a.stock);
    return out;
  }, [allListings, catFilter, foldedSearch, sortMode]);

  const orderedListings = useMemo(() => orderListingsByCategory(filteredListings), [filteredListings]);
  const activeListing: MarketListing | null =
    orderedListings.find((l) => l.id === selectedListingId) ?? orderedListings[0] ?? null;
  const activeItemCard = useMemo(
    () => (activeListing !== null ? buildListingItemCard(activeListing) : null),
    [activeListing],
  );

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
  const isExactPlace =
    data !== null && typeof data.is_exact_place === "boolean" ? data.is_exact_place : isAtMarketHere;
  const isMarketOpen = data !== null && (data.prices.length > 0 || data.showcase_lots.length > 0);
  const disabledAll = busyCmd || locked;

  const placeKindLabel = placeQuery.data?.place_kind ? humanizeSlug(placeQuery.data.place_kind) : "";
  const dynamicTitle =
    data !== null
      ? `${marketTitle}${placeKindLabel.length > 0 && isAtMarketHere ? ` · ${placeKindLabel}` : ""}${tierRangeLabel} · ${
          isMarketOpen ? trMarket(lang, "Open", "Mở cửa", "营业中") : trMarket(lang, "Closed", "Đóng cửa", "已歇业")
        }`
      : null;
  useWindowDynamicTitle("market", dynamicTitle);

  const { presentCategories, categoryCounts } = useMemo(() => {
    const set = new Set<MarketCategoryFilter>(["all"]);
    const counts = new Map<MarketCategoryFilter, number>();
    if (effectiveTab === "sell") {
      const sellable = allInvItems.filter((it) => it.planted !== true);
      counts.set("all", sellable.length);
      for (const pill of MARKET_CATEGORY_PILLS) {
        if (pill.id === "all") continue;
        const c = sellable.filter((it) => matchesMarketSellCategory(it, pill.id)).length;
        if (c > 0) {
          set.add(pill.id);
          counts.set(pill.id, c);
        }
      }
    } else {
      counts.set("all", allListings.length);
      for (const pill of MARKET_CATEGORY_PILLS) {
        if (pill.id === "all") continue;
        const c = allListings.filter((item) => matchesMarketBuyCategory(item, pill.id)).length;
        if (c > 0) {
          set.add(pill.id);
          counts.set(pill.id, c);
        }
      }
    }
    return { presentCategories: set, categoryCounts: counts };
  }, [allInvItems, allListings, effectiveTab]);

  const tabDescriptors = useMemo<readonly MarketTabDescriptor[]>(() => {
    const openAuction = data?.auctions.some((a) => a.status.toLowerCase() === "open") ?? false;
    return visibleTabs.map((t) => {
      const tabCount =
        t.id === "buy"
          ? allListings.length
          : t.id === "sell"
            ? allInvItems.length
            : t.id === "pavilion"
              ? (data?.showcase_lots.length ?? 0)
              : t.id === "auctions"
                ? (data?.auctions.length ?? 0)
                : null;
      const base = trMarket(lang, t.en, t.vi, t.zh);
      const countText = tabCount !== null ? ` (${tabCount})` : "";
      const auctionTag =
        t.id === "auctions" && openAuction
          ? ` · ${trMarket(lang, "Open", "Mở", "开拍")}`
          : "";
      return {
        id: t.id,
        label: `${base}${countText}${auctionTag}`,
        icon: t.icon,
      };
    });
  }, [allInvItems.length, allListings.length, data?.auctions, data?.showcase_lots.length, lang, visibleTabs]);

  const handleSellSurplusBatch = async (
    batch: ReadonlyArray<{ readonly itemId: string; readonly qty: number; readonly itemLabel: string }>,
  ): Promise<void> => {
    if (data === null || !isAtMarketHere || batch.length === 0) return;
    setBusyCmd(true);
    setCmdStatus(null);
    const { sold, total, lastErr } = await executeSurplusBatchSell(batch, (itemId, qty) =>
      dispatchWindowCommand({ kind: "market_trade", market_id: data.market_id, good_id: itemId, side: "sell", qty }),
    );
    setBusyCmd(false);
    playUiCue(lastErr === null ? "button_click" : sold > 0 ? "button_click" : "refusal");
    if (lastErr === null) playGameSfx("sfx_trade_spirit_stones");
    setCmdStatus({
      ok: lastErr === null || sold > 0,
      message:
        lastErr === null
          ? trMarket(lang, `Sold ${sold} of ${total} surplus stack(s).`, `Đã bán ${sold}/${total} lô hàng dư.`, `已出售 ${sold}/${total} 批余货。`)
          : sold > 0
            ? trMarket(lang, `Sold ${sold} of ${total} stack(s) before stopping: ${formatUserCommandError(lastErr, lang)}`, `Đã bán ${sold}/${total} lô trước khi dừng: ${formatUserCommandError(lastErr, lang)}`, `已售 ${sold}/${total} 批后停止：${formatUserCommandError(lastErr, lang)}`)
            : formatUserCommandError(lastErr, lang),
      errorCode: lastErr?.errorCode ?? null,
    });
    query.refetch();
    invQuery.refetch();
  };

  const handleBuy = (listing: MarketListing, qty: number): void => {
    if (data === null || !isAtMarketHere) return;
    const showcaseItemId = listing.itemId;
    if (listing.source === "showcase" && showcaseItemId !== undefined) {
      if (!isShowcaseLotBuyableHere({ place_id: listing.placeId ?? null }, playerLocationId, isAtMarketHere)) return;
      void runAction(() => dispatchWindowCommand({ kind: "market_buy_showcase", market_id: data.market_id, item_id: showcaseItemId }));
      return;
    }
    const targetGoodId = listing.goodId ?? listing.classId ?? resolveMarketClassId(listing.id, listing.category, listing.grade);
    if (targetGoodId.length > 0) {
      void runAction(() => dispatchWindowCommand({ kind: "market_trade", market_id: data.market_id, good_id: targetGoodId, side: "buy", qty }));
    }
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7, color: "var(--ttd-ink-dark)" }} data-testid="window-market">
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
              {trMarket(lang, "Browsing a remote market (read-only). Travel to a market town in this region to trade.", "Đang xem phường thị ở xa (chỉ đọc). Hãy tới trấn/thành có chợ trong khu vực này để mua bán.", "正在远程浏览坊市（只读）。请前往此区域内的坊市城镇进行交易。")}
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
            stoneFormat={stoneFormat}
            onToggleStoneFormat={() => setStoneFormat((prev) => (prev === "plain" ? "graded" : "plain"))}
            claimBoxCount={data.claim_box_count ?? 0}
            canClaimHere={isExactPlace}
            onClaimBox={() => void runAction(() => dispatchWindowCommand({ kind: "collect_claim_box", auction_id: null }))}
            busyCmd={disabledAll}
            lang={lang}
          />

          <MarketFilterChrome
            tabs={tabDescriptors}
            activeTab={effectiveTab}
            onSelectTab={setActiveTab}
            showFilters={effectiveTab === "buy" || effectiveTab === "sell"}
            rawSearch={rawSearch}
            onSearchChange={(raw, folded) => {
              setRawSearch(raw);
              setFoldedSearch(folded);
            }}
            sortMode={sortMode}
            onSortChange={setSortMode}
            catFilter={catFilter}
            onCatChange={setCatFilter}
            presentCategories={presentCategories}
            categoryCounts={categoryCounts}
            lang={lang}
          />

          {effectiveTab === "buy" && (
            <div
              className="ttd-v1-ground"
              style={{
                display: "grid",
                gridTemplateColumns: "minmax(0, 1fr) 350px",
                gap: 8,
                padding: 6,
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                alignItems: "start",
              }}
            >
              <MarketListPane
                listings={orderedListings}
                selectedId={activeListing?.id ?? null}
                onSelect={setSelectedListingId}
                playerBalanceLt={data.player_balance_lt}
                stoneFormat={stoneFormat}
                spreadsCount={spreads.length}
                readyRoutes={arbitrage.readyRoutes}
                blockedRoutes={arbitrage.blockedRoutes}
                lang={lang}
              />
              <MarketDetailPane
                listing={activeListing}
                itemCard={activeItemCard}
                placeKind={placeQuery.data?.place_kind ?? null}
                playerBalanceLt={data.player_balance_lt}
                poolBalanceLt={data.pool_balance_lt}
                carryWeight={carryWeight}
                cargoCap={cargoCap}
                stoneFormat={stoneFormat}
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
              playerBalanceLt={data.player_balance_lt}
              carryWeight={carryWeight}
              cargoCap={cargoCap}
              stoneFormat={stoneFormat}
              foldedSearch={foldedSearch}
              catFilter={catFilter}
              sortMode={sortMode}
              busy={disabledAll || !isAtMarketHere}
              lang={lang}
              onSell={(itemId, qty) => void runAction(() => dispatchWindowCommand({ kind: "market_trade", market_id: data.market_id, good_id: itemId, side: "sell", qty }))}
              onSellSurplusBatch={handleSellSurplusBatch}
              onPawn={(itemId) => void runAction(() => dispatchWindowCommand({ kind: "pawn_item", market_id: data.market_id, item_id: itemId }))}
              onSellCollector={(itemId, quoteLt) => void runAction(() => dispatchWindowCommand({ kind: "auction_extra_op", op: "sell_phu_bao_collector", auction_id: data.market_id, lot_id: itemId, bid_lt: quoteLt }))}
            />
          )}

          {effectiveTab === "pavilion" && (
            <MarketPavilionTab
              data={data}
              spreads={spreads}
              busyCmd={disabledAll}
              isAtMarketHere={isAtMarketHere}
              isExactPlace={isExactPlace}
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
              isExactPlace={isExactPlace}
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
              isExactPlace={isExactPlace}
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
