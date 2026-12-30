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
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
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
  computeCargoCapacity, computeCarryWeight, evaluateMarketDetailBuy, executeSurplusBatchSell,
  extractMarketSectId, formatMarketTitle, isMarketShadowDeskActive, isRemoteShowcaseListing,
  isShowcaseLotBuyableHere, resolveMarketClassId, trMarket,
  type ExtendedMarketItemDto, type MarketCategoryFilter, type MarketListing,
  type MarketSortMode, type MarketStoneFormat, type MarketTabId,
} from "./market_helpers.js";
import {
  MARKET_BASE_TABS,
  buildMarketTabDescriptors,
  filterAndOrderMarketListings,
  useMarketCategoryCounts,
  useMarketExtraInventory,
} from "./market_hooks.js";
import {
  buildCollectClaimBoxCommand,
  resolveMarketDisruptions,
  type ExtendedMarketView,
} from "./market_parity_helpers.js";
import { MarketClaimBoxInset } from "./MarketClaimBoxInset.js";
import { MarketDetailPane } from "./MarketDetailPane.js";
import { MarketFilterChrome } from "./MarketFilterChrome.js";
import { MarketHeaderBar } from "./MarketHeaderBar.js";
import { MarketListPane } from "./MarketListPane.js";
import { MarketAuctionsTab, MarketPavilionTab } from "./MarketNetworkTabs.js";
import { MarketSellTab } from "./MarketSellTab.js";
import { MarketShadowDeskTab } from "./MarketShadowDeskTab.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

export const route: WindowRouteMeta = {
  kind: "market",
  surface: "panel",
  hotkey: "m",
  titleKey: "ui.market.title",
};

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
  const [canAffordOnly, setCanAffordOnly] = useState(false);
  const [sortMode, setSortMode] = useState<MarketSortMode>("default");
  const [stoneFormat, setStoneFormat] = useState<MarketStoneFormat>("plain");
  const [selectedListingId, setSelectedListingId] = useState<string | null>(null);
  const [claimBoxOpen, setClaimBoxOpen] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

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
  const economyQuery = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>("economy_detail:market_panel", { kind: "economy_detail" });
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>("inventory:market_sell", { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 });
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>("character_detail:market_player", { kind: "character_detail", person_id: null });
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

  const { extraInvItems, invPageError } = useMarketExtraInventory(
    invQuery.data?.total ?? 0,
    invQuery.data?.items.length ?? 0,
    revision,
  );

  const data = query.data;
  const ownerSectId = data !== null ? extractMarketSectId(data.market_id) : null;
  const sectQuery = useWindowQuery<SectView & { readonly kind: "sect_detail" }>(
    `sect_detail:mkt:${ownerSectId ?? "none"}`,
    { kind: "sect_detail", sect_id: ownerSectId },
    ownerSectId !== null,
  );

  const hasShadowDesk = isMarketShadowDeskActive(data);
  const shadowFenceRate = data !== null ? data.shadow_fence_mult : 0;
  const visibleTabs = hasShadowDesk ? MARKET_BASE_TABS : MARKET_BASE_TABS.filter((t) => t.id !== "shadow_desk");
  const effectiveTab: MarketTabId = !hasShadowDesk && activeTab === "shadow_desk" ? "buy" : activeTab;

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<boolean> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) playGameSfx("sfx_trade_spirit_stones");
    else playUiCue("refusal");
    return res.ok;
  };

  const spreads = economyQuery.data?.spreads ?? [];
  const spreadLabel = data !== null ? (spreads.find((s) => s.market_id === data.market_id)?.label ?? null) : null;
  const resolvedSectName = spreadLabel ?? (ownerSectId !== null && sectQuery.data?.sect_id === ownerSectId ? sectQuery.data.name : null);
  const marketTitle = data !== null ? formatMarketTitle(data.name, data.market_id, resolvedSectName, lang) : "";
  const allListings = useMemo(() => (data === null ? [] : buildMarketListings(data.prices, data.showcase_lots, lang)), [data, lang]);

  const tierRangeLabel = useMemo(() => {
    if (allListings.length === 0) return "";
    let minT = Infinity;
    let maxT = -Infinity;
    for (const l of allListings) {
      if (l.grade < minT) minT = l.grade;
      if (l.grade > maxT) maxT = l.grade;
    }
    return !Number.isFinite(minT) || !Number.isFinite(maxT) ? "" : minT === maxT ? ` (T${minT})` : ` (T${minT}–T${maxT})`;
  }, [allListings]);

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

  const localityCtx = useMemo(() => ({ playerLocationId, isLocalMarket: isAtMarketHere }), [isAtMarketHere, playerLocationId]);
  const orderedListings = useMemo(
    () =>
      filterAndOrderMarketListings(allListings, catFilter, foldedSearch, sortMode, {
        ...localityCtx,
        canAffordOnly,
        playerBalanceLt: data?.player_balance_lt ?? 0,
      }),
    [allListings, canAffordOnly, catFilter, data?.player_balance_lt, foldedSearch, localityCtx, sortMode],
  );
  const canAffordCount = useMemo(() => {
    const bal = data?.player_balance_lt ?? 0;
    return allListings.filter(
      (item) => !isRemoteShowcaseListing(item, localityCtx) && evaluateMarketDetailBuy(item, bal, 1).canAfford,
    ).length;
  }, [allListings, data?.player_balance_lt, localityCtx]);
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
  const equippedInvItems = useMemo(() => allInvItems.filter((it) => it.equipped), [allInvItems]);
  const playerRoots = useMemo<readonly string[]>(() => {
    const raw = (playerQuery.data as (CharacterView & { readonly spiritual_roots?: readonly string[]; readonly root_elements?: readonly string[] }) | null);
    return raw?.root_elements ?? raw?.spiritual_roots ?? [];
  }, [playerQuery.data]);
  const disruptions = useMemo(
    () => resolveMarketDisruptions(data as ExtendedMarketView | null),
    [data],
  );
  const arbitrage = useMemo(() => {
    const srv = economyQuery.data?.arbitrage_routes;
    if (Array.isArray(srv)) {
      const readyRoutes = srv.filter((r) => r.executable).length;
      return { readyRoutes, blockedRoutes: srv.length - readyRoutes };
    }
    return computeArbitrageSummary(spreads);
  }, [economyQuery.data?.arbitrage_routes, spreads]);
  const cargoVerified =
    data !== null &&
    typeof data.cargo_weight === "number" &&
    typeof data.cargo_capacity === "number" &&
    data.cargo_capacity > 0;
  const carryWeight = cargoVerified ? data.cargo_weight : computeCarryWeight(allInvItems);
  const cargoCap = cargoVerified ? data.cargo_capacity : computeCargoCapacity(allInvItems);
  const poolSpendableLt =
    data !== null
      ? (data.pool_spendable_lt ?? Math.max(0, data.pool_balance_lt - Math.max(0, data.pool_reserve_floor_lt ?? 0)))
      : null;

  const locationPending =
    data !== null &&
    typeof data.is_local_market !== "boolean" &&
    (playerQuery.loading ||
      placeQuery.loading ||
      (placeQuery.data?.has_market === true && !data.market_id.startsWith("l") && playerMarketQuery.loading));

  const placeKindLabel = placeQuery.data?.place_kind ? humanizeSlug(placeQuery.data.place_kind) : "";
  const dynamicTitle = data !== null ? `${marketTitle}${placeKindLabel.length > 0 && isAtMarketHere ? ` · ${placeKindLabel}` : ""}${tierRangeLabel} · ${isMarketOpen ? trMarket(lang, "Open", "Mở cửa", "营业中") : trMarket(lang, "Closed", "Đóng cửa", "已歇业")}` : null;
  useWindowDynamicTitle("market", dynamicTitle);
  const { presentCategories, categoryCounts } = useMarketCategoryCounts(effectiveTab, allListings, allInvItems);
  const tabDescriptors = useMemo(
    () => buildMarketTabDescriptors({ visibleTabs, buyCount: allListings.length, sellCount: allInvItems.length, pavilionCount: data?.showcase_lots.length ?? 0, auctions: data?.auctions ?? [], lang }),
    [allInvItems.length, allListings.length, data?.auctions, data?.showcase_lots.length, lang, visibleTabs],
  );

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
    <div style={{ display: "flex", flexDirection: "column", gap: 5, color: "var(--ttd-ink-dark)" }} data-testid="window-market">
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
      <QueryErrorNotice query={query} lang={lang} />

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
            claimBoxOpen={claimBoxOpen}
            canClaimHere={isExactPlace}
            onToggleClaimBox={() => setClaimBoxOpen((v) => !v)}
            onClaimBox={() => void runAction(() => dispatchWindowCommand({ kind: "collect_claim_box", auction_id: null }))}
            busyCmd={disabledAll}
            lang={lang}
          />

          {claimBoxOpen && (
            <MarketClaimBoxInset
              placeName={marketTitle}
              claimBoxCount={data.claim_box_count ?? 0}
              claimBoxItems={(data as ExtendedMarketView).claim_box_items ?? []}
              carryWeight={carryWeight}
              cargoCap={cargoCap}
              canClaimHere={isExactPlace}
              busy={disabledAll}
              lang={lang}
              onCollectAllFitting={(fittingIds) => void runAction(() => dispatchWindowCommand(buildCollectClaimBoxCommand(null, fittingIds)))}
              onCollectSingle={(item) => {
                const cid = item.id ?? item.item_id ?? "";
                if (cid.length > 0) void runAction(() => dispatchWindowCommand(buildCollectClaimBoxCommand(item.auction_id ?? null, [cid])));
              }}
              onClose={() => setClaimBoxOpen(false)}
            />
          )}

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
            canAffordOnly={canAffordOnly}
            canAffordCount={canAffordCount}
            onToggleCanAfford={() => setCanAffordOnly((v) => !v)}
            lang={lang}
          />

          {effectiveTab === "buy" && (
            <div
              className="ttd-v1-ground"
              style={{
                display: "grid",
                gridTemplateColumns: "minmax(0, 1fr) minmax(290px, 324px)",
                gap: 6,
                padding: 5,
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
                equippedItems={equippedInvItems}
                playerRoots={playerRoots}
                placeKind={placeQuery.data?.place_kind ?? null}
                playerLocationId={playerLocationId}
                isLocalMarket={isAtMarketHere}
                disruptions={disruptions}
                spreadsCount={spreads.length}
                readyRoutes={arbitrage.readyRoutes}
                blockedRoutes={arbitrage.blockedRoutes}
                lang={lang}
              />
              <MarketDetailPane
                listing={activeListing}
                itemCard={activeItemCard}
                equippedItems={equippedInvItems}
                playerRoots={playerRoots}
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
              poolSpendableLt={poolSpendableLt}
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
              equippedItems={equippedInvItems}
              carryWeight={carryWeight}
              cargoCap={cargoCap}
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
              inventoryItems={allInvItems}
              carryWeight={carryWeight}
              cargoCap={cargoCap}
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
