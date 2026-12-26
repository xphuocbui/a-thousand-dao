/**
 * Pure market domain predicates, floor-quote helpers, and buy-state evaluation
 * extracted from `market_helpers.ts` / `MarketDetailPane.tsx` / `MarketShadowDeskTab.tsx`
 * (`RC608-P0-05`, `RC608-P1-33`, `RC608-P1-34`, `RC608-P1-35`).
 */

import type { ItemCardDto } from "@ttd/bridge-types";

export const PAWN_APPRAISAL_RATE = 0.55;
export const PHU_BAO_COLLECTOR_RATE = 0.6;
export const MARKET_CARRY_CAP_WT = 30;
const STORAGE_CAPACITY_BY_RARITY = [150, 400, 1000, 2500, 6000, 15_000] as const;

export type ExtendedMarketItemDto = Omit<ItemCardDto, "lost" | "planted" | "is_bt"> & {
  readonly lost?: boolean;
  readonly planted?: boolean;
  readonly is_bt?: boolean;
  readonly contraband_tag?: string | null;
  readonly contraband_tags?: readonly string[];
  readonly sect_owner_id?: string | null;
};

/** Computes total carried satchel weight matching `market_eval::item_weight_unit` (`storage`/planted = `0`, else `ceili(qty)`). */
export function computeCarryWeight(items: readonly ExtendedMarketItemDto[]): number {
  let total = 0;
  for (const it of items) {
    if (it.kind.toLowerCase() === "storage" || it.planted === true) continue;
    const qty = Math.max(0, Number.isFinite(it.qty) ? it.qty : 1);
    total += Math.ceil(qty);
  }
  return total;
}

/** Computes satchel cargo capacity matching `market_eval.rs:243-248` (`storage_capacity_by_rarity`). */
export function computeCargoCapacity(items: readonly ExtendedMarketItemDto[]): number {
  let best = MARKET_CARRY_CAP_WT;
  for (const it of items) {
    if (it.kind.toLowerCase().includes("storage")) {
      const idx = Math.max(0, Math.min(STORAGE_CAPACITY_BY_RARITY.length - 1, Math.trunc(it.rarity) - 1));
      const cap = STORAGE_CAPACITY_BY_RARITY[idx] ?? MARKET_CARRY_CAP_WT;
      if (cap > best) best = cap;
    }
  }
  return best;
}

/** Returns true when a viewed market exposes an active Shadow Desk (`RC608-P0-05`). */
export function isMarketShadowDeskActive(
  view: { readonly has_shadow_desk: boolean; readonly shadow_fence_mult: number } | null,
): boolean {
  return view !== null && view.has_shadow_desk === true && view.shadow_fence_mult > 0;
}

/** True when an item cannot be sold/fenced directly due to equip, bind, reserve, consign, or natal lock. */
export function isItemMarketLocked(it: ExtendedMarketItemDto): boolean {
  return Boolean(it.bound || it.equipped || it.reserved || it.consigned || it.is_natal);
}

/** True when an item is an authentic Phù Bảo talisman eligible for the Private Collector desk (`0.60x`). */
export function isPhuBaoItem(it: ExtendedMarketItemDto): boolean {
  return it.is_phu_bao === true;
}

/** True when a Phù Bảo has 0 charges remaining (or zero appraised value) and cannot be sold to collectors. */
export function isPhuBaoSpent(it: ExtendedMarketItemDto): boolean {
  if (!isPhuBaoItem(it)) return false;
  if (typeof it.charges === "number" && it.charges <= 0) return true;
  if (typeof it.appraised_lt === "number" && Number.isFinite(it.appraised_lt) && it.appraised_lt <= 0) {
    return true;
  }
  return !Number.isFinite(it.value_lt) || it.value_lt <= 0;
}

/**
 * Computes the Private Collector (`0.60x`) quote for a Phù Bảo (`IC-W15-M4-01`):
 * uses authoritative `appraised_lt` when emitted by Rust (already charge-prorated),
 * falling back to `value_lt * (charges / max_charges)` when absent.
 */
export function computePhuBaoCollectorQuote(it: ExtendedMarketItemDto): number {
  if (isPhuBaoSpent(it)) return 0;
  if (typeof it.appraised_lt === "number" && Number.isFinite(it.appraised_lt)) {
    if (it.appraised_lt <= 0) return 0;
    return computeMarketFloorQuote(it.appraised_lt, PHU_BAO_COLLECTOR_RATE);
  }
  const safeVal = Number.isFinite(it.value_lt) ? Math.max(0, it.value_lt) : 0;
  if (safeVal <= 0) return 0;
  let prorated = safeVal;
  if (
    typeof it.charges === "number" &&
    typeof it.max_charges === "number" &&
    it.max_charges > 0
  ) {
    prorated = safeVal * Math.max(0, Math.min(1, it.charges / it.max_charges));
  }
  if (prorated <= 0) return 0;
  return computeMarketFloorQuote(prorated, PHU_BAO_COLLECTOR_RATE);
}

/** Fixed buyback price in Linh Thạch for Spirit Stone Ore (`linh_thach_khoang`, Rust `market_ops.rs`). */
export const SPIRIT_ORE_FIXED_SELL_LT = 7;

/**
 * True when a regional Pavilion Showcase lot can be bought at the player's current town (`IC-W15-M4-03`).
 * Requires both local market membership AND matching `lot.place_id === playerLocationId` when `place_id` is present.
 */
export function isShowcaseLotBuyableHere(
  lot: { readonly place_id?: string | null },
  playerLocationId: string | null,
  isLocalMarket: boolean,
): boolean {
  if (!isLocalMarket) return false;
  const hostPlace = lot.place_id?.trim() ?? "";
  if (hostPlace.length > 0) {
    return playerLocationId !== null && playerLocationId.trim() === hostPlace;
  }
  return true;
}

/**
 * Computes live bulk commodity sell unit quote using `linh_thach_khoang` fixed `7 LT` buyback,
 * `appraised_lt` (when present), `sellMult`, and live regional `price_index` (`RC15-8C-P1-01`).
 */
export function computeBulkSellUnitQuote(
  it: ExtendedMarketItemDto,
  sellMult: number,
  livePriceIndex = 1.0,
): number {
  const tpl = (it.template_id ?? "").trim().toLowerCase();
  if (tpl === "linh_thach_khoang") {
    return SPIRIT_ORE_FIXED_SELL_LT;
  }
  const baseVal =
    typeof it.appraised_lt === "number" && Number.isFinite(it.appraised_lt) && it.appraised_lt > 0
      ? it.appraised_lt
      : Number.isFinite(it.value_lt)
        ? Math.max(0, it.value_lt)
        : 0;
  const safeIdx = Number.isFinite(livePriceIndex) && livePriceIndex > 0 ? livePriceIndex : 1.0;
  const safeMult = Number.isFinite(sellMult) && sellMult > 0 ? sellMult : 0;
  return baseVal * safeMult * safeIdx;
}

/**
 * True when an item is eligible to be fenced at a black-market shadow desk.
 * Consumes authoritative Rust SSOT `ItemCardDto.fence_eligible` (`IC-W14-M1-02`).
 */
export function isEligibleFenceItem(it: ExtendedMarketItemDto): boolean {
  if (isItemMarketLocked(it)) return false;
  return Boolean(it.fence_eligible);
}

/**
 * True when an item belongs in the Tier-2 Pavilion Pawn view (`pawn_item`, `0.55x`).
 * Based strictly on authoritative `ItemCardDto.is_non_fungible` (separate from `isItemMarketLocked`
 * so locked Tier-2 items stay in disabled Pawn UI rather than falling back to bulk sell, `RC15-8C-P1-01`).
 */
export function isTier2PawnableItem(it: ExtendedMarketItemDto): boolean {
  return Boolean(it.is_non_fungible);
}

/** Integer floor payout quote matching Rust `floor(value * rate).max(1)` (`RC608-P0-05`, `RC608-P1-35`). */
export function computeMarketFloorQuote(valueLt: number, rate: number): number {
  const safeVal = Number.isFinite(valueLt) ? Math.max(0, valueLt) : 0;
  const safeRate = Number.isFinite(rate) ? Math.max(0, rate) : 0;
  return Math.max(1, Math.floor(safeVal * safeRate));
}

export interface MarketDetailBuyEval {
  readonly estPoolUnits: number | null;
  readonly maxStock: number;
  readonly effectiveQty: number;
  readonly unitCost: number;
  readonly roundedTotal: number;
  readonly deficit: number;
  readonly outOfStock: boolean;
  readonly canAfford: boolean;
}

/**
 * Evaluates purchasability in `MarketDetailPane` using authoritative `maxBuyQty` when
 * supplied so pool-value stock never causes `"Need 0 more"` or disables buyable units (`RC608-P1-34`).
 */
export function evaluateMarketDetailBuy(
  listing: {
    readonly source: "bulk" | "showcase";
    readonly stock: number;
    readonly priceLt: number;
    readonly maxBuyQty?: number;
  },
  playerBalanceLt: number,
  requestedQty: number,
): MarketDetailBuyEval {
  const safeStock = Math.max(0, Number.isFinite(listing.stock) ? listing.stock : 0);
  const estPoolUnits =
    listing.source === "bulk" && listing.maxBuyQty === undefined
      ? Math.max(0, Math.floor(safeStock / Math.max(1, listing.priceLt)))
      : null;
  const outOfStock =
    listing.source === "showcase"
      ? safeStock <= 0
      : typeof listing.maxBuyQty === "number"
        ? listing.maxBuyQty <= 0
        : estPoolUnits !== null
          ? estPoolUnits <= 0
          : safeStock <= 0;
  const maxStock =
    listing.source === "showcase"
      ? 1
      : typeof listing.maxBuyQty === "number" && listing.maxBuyQty > 0
        ? Math.max(1, Math.min(99, Math.floor(listing.maxBuyQty)))
        : Math.max(1, Math.min(99, estPoolUnits !== null ? Math.max(1, estPoolUnits) : Math.max(1, Math.floor(safeStock))));
  const effectiveQty = listing.source === "showcase" ? 1 : Math.max(1, Math.min(maxStock, requestedQty));
  const unitCost = Math.max(1, Math.ceil(listing.priceLt - 1e-6));
  const roundedTotal = listing.source === "showcase" ? unitCost : unitCost * effectiveQty;
  const deficit = Math.max(0, roundedTotal - playerBalanceLt);
  const canAfford = !outOfStock && deficit <= 0.001;
  return {
    estPoolUnits,
    maxStock,
    effectiveQty,
    unitCost,
    roundedTotal,
    deficit,
    outOfStock,
    canAfford,
  };
}
