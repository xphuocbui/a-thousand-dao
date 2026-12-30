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

export type ExtendedMarketItemDto = Omit<ItemCardDto, "lost" | "planted" | "is_bt" | "is_combat_pill"> & {
  readonly lost?: boolean;
  readonly planted?: boolean;
  readonly is_bt?: boolean;
  readonly is_combat_pill?: boolean;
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

/** True when an item cannot be sold/fenced directly due to equip, bind, reserve, consign, natal, lost, or planted lock (`RC16-8C-P1-02`). */
export function isItemMarketLocked(it: ExtendedMarketItemDto): boolean {
  return Boolean(it.bound || it.equipped || it.reserved || it.consigned || it.is_natal || it.lost || it.planted);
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

/** Computes black-market fence payout from `max(appraised_lt, value_lt)` matching `world_misc_auction.rs:212,226` (`RC16-8C-P1-02`). */
export function computeFencePayoutLt(
  it: Pick<ExtendedMarketItemDto, "value_lt" | "appraised_lt">,
  fenceRate: number,
): number {
  const appraised = typeof it.appraised_lt === "number" && Number.isFinite(it.appraised_lt) ? it.appraised_lt : 0;
  const baseVal = Number.isFinite(it.value_lt) ? it.value_lt : 0;
  return computeMarketFloorQuote(Math.max(appraised, baseVal), fenceRate);
}

export type MarketBuyRefusalReason =
  | "out_of_stock"
  | "insufficient_pool"
  | "insufficient_stones"
  | "cargo_full"
  | null;

export interface MarketDetailBuyEval {
  readonly estPoolUnits: number | null;
  readonly maxStock: number;
  readonly effectiveQty: number;
  readonly unitCost: number;
  readonly roundedTotal: number;
  readonly deficit: number;
  readonly outOfStock: boolean;
  readonly insufficientPool: boolean;
  readonly cargoFull: boolean;
  readonly cargoShortfall: number;
  readonly afterCarry: number;
  readonly refusalReason: MarketBuyRefusalReason;
  readonly canAfford: boolean;
}

export interface MarketSellLiquidityEval {
  readonly blocked: boolean;
  readonly spendableLt: number;
  readonly shortfallLt: number;
}

/**
 * Evaluates merchant liquidity pool guard strictly for Sells, Pawns & Collector payouts (`W5B-T042-01`).
 * Never applies to player Buys (player buys deposit LT into the market pool!).
 */
export function evaluateMarketSellLiquidity(
  payoutLt: number,
  poolSpendableLt: number | null | undefined,
  poolBalanceLt?: number | null,
  poolReserveFloorLt?: number | null,
): MarketSellLiquidityEval {
  const safePayout = Number.isFinite(payoutLt) ? Math.max(0, payoutLt) : 0;
  const spendable =
    typeof poolSpendableLt === "number" && Number.isFinite(poolSpendableLt)
      ? Math.max(0, poolSpendableLt)
      : typeof poolBalanceLt === "number" && Number.isFinite(poolBalanceLt)
        ? Math.max(0, poolBalanceLt - Math.max(0, poolReserveFloorLt ?? 0))
        : Number.POSITIVE_INFINITY;
  if (!Number.isFinite(spendable) || safePayout <= 0) {
    return { blocked: false, spendableLt: Number.isFinite(spendable) ? spendable : 0, shortfallLt: 0 };
  }
  const blocked = spendable + 0.001 < safePayout;
  return {
    blocked,
    spendableLt: spendable,
    shortfallLt: blocked ? Math.ceil(safePayout - spendable) : 0,
  };
}

/**
 * Computes maximum affordable & carryable buy quantity for `Max Affordable` CTA (`T-042`).
 */
export function computeMaxAffordableMarketQty(
  listing: {
    readonly source: "bulk" | "showcase";
    readonly stock: number;
    readonly priceLt: number;
    readonly maxBuyQty?: number;
    readonly unitWeight?: number;
  },
  playerBalanceLt: number,
  cargo?: { readonly carryWeight: number; readonly cargoCap: number; readonly unitWeight?: number },
): number {
  const safeStock = Math.max(0, Number.isFinite(listing.stock) ? listing.stock : 0);
  const unitCost = Math.max(1, Math.ceil((Number.isFinite(listing.priceLt) ? listing.priceLt : 1) - 1e-6));
  const walletCap = Math.max(0, Math.floor((Number.isFinite(playerBalanceLt) ? playerBalanceLt : 0) / unitCost));
  const unitWt = Math.max(0, cargo?.unitWeight ?? listing.unitWeight ?? 0);
  const cargoCapQty =
    cargo !== undefined && unitWt > 0
      ? Math.max(0, Math.floor(Math.max(0, Math.max(1, cargo.cargoCap) - Math.max(0, cargo.carryWeight)) / unitWt))
      : 99;
  if (listing.source === "showcase") {
    return safeStock > 0 && walletCap >= 1 && cargoCapQty >= 1 ? 1 : 0;
  }
  const stockCap =
    typeof listing.maxBuyQty === "number"
      ? Math.max(0, Math.min(99, Math.floor(listing.maxBuyQty)))
      : Math.max(0, Math.min(99, Math.floor(safeStock / unitCost)));
  return Math.max(0, Math.min(stockCap, walletCap, cargoCapQty));
}

/**
 * Evaluates purchasability in `MarketDetailPane` using authoritative `maxBuyQty` when
 * supplied and enforcing carry-capacity (`afterCarry > cargoCap` -> `"cargo_full"`).
 * Per `W5B-T042-01`: `poolBalanceLt` NEVER blocks player Buys (player buys deposit LT into pool!).
 */
export function evaluateMarketDetailBuy(
  listing: {
    readonly source: "bulk" | "showcase";
    readonly stock: number;
    readonly priceLt: number;
    readonly maxBuyQty?: number;
    readonly unitWeight?: number;
  },
  playerBalanceLt: number,
  requestedQty: number,
  _poolBalanceLt?: number,
  cargo?: { readonly carryWeight: number; readonly cargoCap: number; readonly unitWeight?: number },
): MarketDetailBuyEval {
  const safeStock = Math.max(0, Number.isFinite(listing.stock) ? listing.stock : 0);
  const estPoolUnits =
    listing.source === "bulk" && listing.maxBuyQty === undefined
      ? Math.max(0, Math.floor(safeStock / Math.max(1, listing.priceLt)))
      : null;
  const rawStockZero =
    listing.source === "showcase"
      ? safeStock <= 0
      : typeof listing.maxBuyQty === "number"
        ? listing.maxBuyQty <= 0
        : safeStock <= 0;
  const poolUnitsZero =
    listing.source === "bulk" &&
    listing.maxBuyQty === undefined &&
    safeStock > 0 &&
    estPoolUnits !== null &&
    estPoolUnits <= 0;
  const outOfStock = rawStockZero || poolUnitsZero;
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
  const insufficientPool = poolUnitsZero;
  const unitWt = Math.max(0, cargo?.unitWeight ?? listing.unitWeight ?? 0);
  const carryNow = Math.max(0, cargo?.carryWeight ?? 0);
  const capLimit = Math.max(1, cargo?.cargoCap ?? MARKET_CARRY_CAP_WT);
  const addedWeight = unitWt * effectiveQty;
  const afterCarry = carryNow + addedWeight;
  const cargoShortfall = cargo !== undefined && addedWeight > 0 ? Math.max(0, afterCarry - capLimit) : 0;
  const cargoFull = cargoShortfall > 0;
  const refusalReason: MarketBuyRefusalReason = rawStockZero
    ? "out_of_stock"
    : insufficientPool
      ? "insufficient_pool"
      : deficit > 0.001
        ? "insufficient_stones"
        : cargoFull
          ? "cargo_full"
          : null;
  const canAfford = refusalReason === null;
  return {
    estPoolUnits,
    maxStock,
    effectiveQty,
    unitCost,
    roundedTotal,
    deficit,
    outOfStock,
    insufficientPool,
    cargoFull,
    cargoShortfall,
    afterCarry,
    refusalReason,
    canAfford,
  };
}

/** Formula G buy-side constants matching `assets/data/economy.json` & `market_ops.rs:485-496`. */
const BUY_MARGIN_BY_PLACE_KIND: Readonly<Record<string, number>> = {
  city: 1.0,
  great_seat: 1.0,
  town: 1.05,
  sect_hall: 1.05,
  market: 1.05,
  minor_seat: 1.05,
  village: 1.15,
};
const RETAIL_CRAFTED_KINDS = ["artifact", "pill", "talisman", "cong_phap", "manual", "diagram", "storage"] as const;

export interface RetailMarkupBreakdown {
  readonly baseValueLt: number;
  readonly marketIndex: number;
  readonly retailSpread: number;
  readonly settlementMargin: number;
  readonly isCrafted: boolean;
  readonly combinedMult: number;
  readonly expectedUnitLt: number;
  readonly actualUnitLt: number;
  readonly residualMult: number;
  readonly hasActorModifier: boolean;
}

/** Computes the complete multiplicative Formula G retail markup chain for Buy `(Breakdown)` (`W21-10-06`). */
export function computeRetailMarkupBreakdown(
  listing: {
    readonly priceLt: number;
    readonly priceIndex: number;
    readonly baseValueLt?: number;
    readonly kind?: string;
    readonly v1Group: string;
    readonly category: string;
  },
  placeKind?: string | null,
): RetailMarkupBreakdown {
  const kindHay = `${listing.kind ?? ""} ${listing.v1Group} ${listing.category}`.toLowerCase();
  const isCrafted = RETAIL_CRAFTED_KINDS.some((tok) => kindHay.includes(tok));
  const retailSpread = isCrafted ? 1.5 : 1.1;
  const settlementMargin = BUY_MARGIN_BY_PLACE_KIND[(placeKind ?? "").toLowerCase()] ?? 1.05;
  const marketIndex = Number.isFinite(listing.priceIndex) && listing.priceIndex > 0 ? listing.priceIndex : 1.0;
  const actualUnitLt = Math.max(1, Math.ceil((Number.isFinite(listing.priceLt) ? listing.priceLt : 1) - 1e-6));
  const baseValueLt =
    typeof listing.baseValueLt === "number" && Number.isFinite(listing.baseValueLt) && listing.baseValueLt > 0
      ? listing.baseValueLt
      : actualUnitLt / (marketIndex * retailSpread * settlementMargin);
  const combinedMult = marketIndex * retailSpread * settlementMargin;
  const expectedUnitLt = baseValueLt * combinedMult;
  const residualMult = expectedUnitLt > 0 ? actualUnitLt / expectedUnitLt : 1.0;
  const expectedCeil = Math.max(1, Math.ceil(expectedUnitLt - 1e-6));
  const hasActorModifier = expectedCeil !== actualUnitLt && Math.abs(residualMult - 1.0) >= 0.015;
  return {
    baseValueLt,
    marketIndex,
    retailSpread,
    settlementMargin,
    isCrafted,
    combinedMult,
    expectedUnitLt,
    actualUnitLt,
    residualMult,
    hasActorModifier,
  };
}

/**
 * FP-35 predicate for `"Common T1 Surplus"` batch sell (`LP-03` P2):
 * strictly gates to unlocked, fungible, non-breakthrough `tier === 1` items (never `T0` talismans like `Phá Cảnh Phù`).
 */
export function isCommonT1SurplusItem(it: ExtendedMarketItemDto): boolean {
  if (isItemMarketLocked(it) || isPhuBaoItem(it) || isTier2PawnableItem(it)) return false;
  if (it.is_bt === true) return false;
  const k = it.kind.toLowerCase();
  if (k.includes("pill") || k.includes("material") || k.includes("ore") || k.includes("storage")) return false;
  const effectiveTier =
    typeof it.tier === "number" && Number.isFinite(it.tier) ? Math.trunc(it.tier) : Math.trunc(it.grade);
  return effectiveTier === 1 && it.rarity <= 0 && it.qty >= 1;
}

/** Synthesizes an `ItemCardDto` dossier for Market Buy `ItemCardView` rendering (`W21-10-04`). */
export function buildListingItemCard(listing: {
  readonly id: string;
  readonly source: "bulk" | "showcase";
  readonly name: string;
  readonly kind?: string;
  readonly v1Group: string;
  readonly category: string;
  readonly grade: number;
  readonly rarity: number;
  readonly priceLt: number;
  readonly stock: number;
  readonly maxBuyQty?: number;
  readonly itemId?: string;
  readonly goodId?: string;
  readonly placeName?: string | null;
  readonly element?: string | null;
  readonly setId?: string | null;
  readonly statLabels?: readonly string[];
}): ItemCardDto {
  const kind = listing.kind ?? listing.v1Group;
  const statLabels: string[] = [...(listing.statLabels ?? [])];
  if (listing.source === "showcase") {
    if (statLabels.length === 0) statLabels.push("Named lot");
    if (listing.placeName) statLabels.push(`Venue: ${listing.placeName}`);
  } else if (statLabels.length === 0) {
    statLabels.push(listing.maxBuyQty !== undefined ? `Max/trade: ${listing.maxBuyQty}` : `Pool: ${Math.round(listing.stock)} LT`);
  }
  if (listing.v1Group === "cong_phap" || listing.category === "art") {
    statLabels.push("Resale cap: 0.55×");
  }
  const unitLt = Math.max(1, Math.ceil((Number.isFinite(listing.priceLt) ? listing.priceLt : 1) - 1e-6));
  return {
    id: listing.itemId ?? listing.goodId ?? listing.id,
    name: listing.name,
    kind,
    template_id: listing.goodId ?? null,
    element: listing.element ?? null,
    grade: Math.max(0, Math.trunc(listing.grade)),
    rarity: Math.max(0, Math.min(5, Math.trunc(listing.rarity))),
    qty: listing.source === "showcase" ? 1 : Math.max(0, Math.floor(listing.maxBuyQty ?? 1)),
    value_lt: unitLt,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: listing.source === "showcase",
    overflow: false,
    set_id: listing.setId ?? null,
    stat_labels: statLabels,
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: kind.toLowerCase().includes("phu_bao"),
    is_non_fungible: listing.source === "showcase",
    fence_eligible: false,
    consign_eligible: listing.source === "showcase",
    charges: null,
    max_charges: null,
    appraised_lt: unitLt,
    lost: false,
    planted: false,
    is_bt: false,
    is_combat_pill: listing.category === "pill",
    tier: Math.max(1, Math.trunc(listing.grade) + 1),
  };
}

/** Sequential batch executor for `Sell Common T1 Surplus` (`W21-10-07`). */
export async function executeSurplusBatchSell<TRes extends { readonly ok: boolean; readonly errorCode: string | null }>(
  batch: ReadonlyArray<{ readonly itemId: string; readonly qty: number; readonly itemLabel: string }>,
  sellOne: (itemId: string, qty: number) => Promise<TRes>,
): Promise<{ readonly sold: number; readonly total: number; readonly lastErr: TRes | null }> {
  let sold = 0;
  for (const entry of batch) {
    const res = await sellOne(entry.itemId, entry.qty);
    if (!res.ok) {
      return { sold, total: batch.length, lastErr: res };
    }
    sold += 1;
  }
  return { sold, total: batch.length, lastErr: null };
}
