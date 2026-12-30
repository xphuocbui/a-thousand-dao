/**
 * Paginated satchel loader and derived category-count helpers extracted from
 * `market/route.tsx` to keep every file strictly `<= 550` LOC.
 */

import { useEffect, useMemo, useState } from "react";
import type { AuctionSummaryDto, InventoryView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { fetchWindowView, useWindowLocale, type UiLang } from "../../components/index.js";
import {
  evaluateMarketDetailBuy,
  isRemoteShowcaseListing,
  matchesMarketBuyCategory,
  matchesMarketSellCategory,
  orderListingsByCategory,
  sortDefaultMarketListings,
  trMarket,
  type ExtendedMarketItemDto,
  type MarketCategoryFilter,
  type MarketListing,
  type MarketListingLocalityContext,
  type MarketSortMode,
  type MarketTabId,
} from "./market_helpers.js";
import type { MarketTabDescriptor } from "./MarketFilterChrome.js";
import { MARKET_CATEGORY_PILLS } from "./MarketListPane.js";

export const MARKET_BASE_TABS: ReadonlyArray<{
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

export interface MarketFilterOrderOptions extends MarketListingLocalityContext {
  readonly canAffordOnly?: boolean;
  readonly playerBalanceLt?: number;
}

/** Filters, sorts, and orders Buy listings placing local buyable T0/T1 stock strictly before remote showcase lots (`T-042`). */
export function filterAndOrderMarketListings(
  allListings: readonly MarketListing[],
  catFilter: MarketCategoryFilter,
  foldedSearch: string,
  sortMode: MarketSortMode,
  opts?: MarketFilterOrderOptions,
): MarketListing[] {
  const localityCtx =
    opts !== undefined && (opts.playerLocationId !== undefined || opts.isLocalMarket !== undefined)
      ? { playerLocationId: opts.playerLocationId ?? null, isLocalMarket: opts.isLocalMarket ?? true }
      : undefined;
  const out = allListings.filter((item) => {
    if (!matchesMarketBuyCategory(item, catFilter)) return false;
    if (opts?.canAffordOnly === true) {
      if (isRemoteShowcaseListing(item, localityCtx)) return false;
      if (!evaluateMarketDetailBuy(item, opts.playerBalanceLt ?? 0, 1).canAfford) return false;
    }
    if (foldedSearch.length > 0) {
      const hay = fold(`${item.name} ${item.subtitle} ${item.goodId ?? ""} ${item.classId ?? ""}`);
      if (!hay.includes(foldedSearch)) return false;
    }
    return true;
  });
  if (sortMode === "price_asc") out.sort((a, b) => a.priceLt - b.priceLt);
  else if (sortMode === "price_desc") out.sort((a, b) => b.priceLt - a.priceLt);
  else if (sortMode === "delta_desc") out.sort((a, b) => b.priceIndex - a.priceIndex);
  else if (sortMode === "default") out.sort((a, b) => sortDefaultMarketListings(a, b, localityCtx));
  else if (sortMode === "stock_desc") out.sort((a, b) => b.stock - a.stock);
  if (localityCtx === undefined) return orderListingsByCategory(out);
  const localItems: MarketListing[] = [];
  const remoteShowcase: MarketListing[] = [];
  for (const item of out) {
    if (isRemoteShowcaseListing(item, localityCtx)) remoteShowcase.push(item);
    else localItems.push(item);
  }
  return [...orderListingsByCategory(localItems), ...orderListingsByCategory(remoteShowcase)];
}

/** Builds localized tab labels with live counts and open-auction badge. */
export function buildMarketTabDescriptors(params: {
  readonly visibleTabs: typeof MARKET_BASE_TABS;
  readonly buyCount: number;
  readonly sellCount: number;
  readonly pavilionCount: number;
  readonly auctions: readonly AuctionSummaryDto[];
  readonly lang: UiLang;
}): readonly MarketTabDescriptor[] {
  const openAuction = params.auctions.some((a) => a.status.toLowerCase() === "open");
  return params.visibleTabs.map((t) => {
    const tabCount =
      t.id === "buy"
        ? params.buyCount
        : t.id === "sell"
          ? params.sellCount
          : t.id === "pavilion"
            ? params.pavilionCount
            : t.id === "auctions"
              ? params.auctions.length
              : null;
    const base = trMarket(params.lang, t.en, t.vi, t.zh);
    const countText = tabCount !== null ? ` (${tabCount})` : "";
    const auctionTag =
      t.id === "auctions" && openAuction ? ` · ${trMarket(params.lang, "Open", "Mở", "开拍")}` : "";
    return { id: t.id, label: `${base}${countText}${auctionTag}`, icon: t.icon };
  });
}

/** Paginates inventory past the initial 500 items so Sell/Consign/Shadow never truncate. */
export function useMarketExtraInventory(
  total: number,
  initialLen: number,
  revision: number,
): {
  readonly extraInvItems: readonly ExtendedMarketItemDto[];
  readonly invPageError: string | null;
} {
  const lang = useWindowLocale();
  const [extraInvItems, setExtraInvItems] = useState<readonly ExtendedMarketItemDto[]>([]);
  const [invPageError, setInvPageError] = useState<string | null>(null);

  useEffect(() => {
    if (total <= 500) {
      setExtraInvItems([]);
      setInvPageError(null);
      return undefined;
    }
    const controller = new AbortController();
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
        }, undefined, controller.signal)
          .then((r) => ({ items: r.items as readonly ExtendedMarketItemDto[], err: null as string | null }))
          .catch((e: unknown) => ({ items: [] as readonly ExtendedMarketItemDto[], err: e instanceof Error ? e.message : String(e) })),
      ),
    ).then((chunks) => {
      if (controller.signal.aborted) return;
      setExtraInvItems(chunks.flatMap((c) => c.items));
      setInvPageError(chunks.find((c) => c.err !== null)?.err ?? null);
    });
    return () => controller.abort();
  }, [total, initialLen, lang, revision]);

  return { extraInvItems, invPageError };
}

/** Computes visible category pills and `(n)` counts for the active Buy or Sell tab. */
export function useMarketCategoryCounts(
  effectiveTab: MarketTabId,
  allListings: readonly MarketListing[],
  allInvItems: readonly ExtendedMarketItemDto[],
): {
  readonly presentCategories: ReadonlySet<MarketCategoryFilter>;
  readonly categoryCounts: ReadonlyMap<MarketCategoryFilter, number>;
} {
  return useMemo(() => {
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
}
