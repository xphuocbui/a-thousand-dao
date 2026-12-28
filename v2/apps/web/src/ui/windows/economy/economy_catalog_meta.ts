/**
 * Pure metadata, unlocked-recipe good resolution, realized net arbitrage solver,
 * auction 3-pillar feasibility evaluator, and `HistoricalChartCanvas` dataset
 * builder for the Economy window (`economy_window.gd` parity).
 */

import { useEffect, useState } from "react";
import type {
  AuctionSessionDto,
  EconomyDetailView,
  EconomySpreadDto,
  RefiningRecipeDto,
  TalismanPatternDto,
  WorldLegendsView,
} from "@ttd/bridge-types";
import type { LedgerChartInput } from "../../widgets/historical_chart_helpers.js";
import {
  TRADE_GOODS_CATALOG,
  type AggregatedGoodQuote,
  type TradeGoodCatalogItem,
} from "./economy_helpers.js";

export interface GoodEnrichedMeta {
  readonly id: string;
  readonly element: string;
  readonly weight: number;
  readonly specialtyRegions: readonly string[];
  readonly producingProvinces: ReadonlyArray<{ readonly provinceId: string; readonly name: string; readonly sharePct: number }>;
  readonly craftingUses: readonly string[];
}

export interface EconomyMetadataBundle {
  readonly byGoodId: ReadonlyMap<string, GoodEnrichedMeta>;
  readonly recipeIngredientsByRecipeId: ReadonlyMap<string, readonly string[]>;
}

const DEFAULT_WEIGHT_BY_CAT: Readonly<Record<TradeGoodCatalogItem["category"], number>> = {
  herb: 1,
  ore: 5,
  beast: 2,
  special: 3,
};

function inferDefaultElement(g: TradeGoodCatalogItem): string {
  const s = g.id.toLowerCase();
  if (s.includes("hoa") || s.includes("xich") || s.includes("duong")) return "hoa";
  if (s.includes("thuy") || s.includes("bang") || s.includes("han") || s.includes("lien")) return "thuy";
  if (s.includes("kim") || s.includes("thiet") || s.includes("dong")) return "kim";
  if (s.includes("tho") || s.includes("dia") || s.includes("hoang")) return "tho";
  if (s.includes("loi")) return "loi";
  if (s.includes("phong")) return "phong";
  if (s.includes("moc") || s.includes("truc") || s.includes("thao") || s.includes("sam")) return "moc";
  return "";
}

/** Builds clean empty fallback metadata for trade goods (zero fabricated regions/provinces/uses). */
export function buildFallbackGoodMeta(good: TradeGoodCatalogItem): GoodEnrichedMeta {
  return {
    id: good.id,
    element: inferDefaultElement(good),
    weight: DEFAULT_WEIGHT_BY_CAT[good.category],
    specialtyRegions: [],
    producingProvinces: [],
    craftingUses: [],
  };
}

let metaPromise: Promise<EconomyMetadataBundle> | null = null;
let cachedMeta: EconomyMetadataBundle | null = null;

function buildBaseBundle(): EconomyMetadataBundle {
  const byGoodId = new Map<string, GoodEnrichedMeta>();
  for (const g of TRADE_GOODS_CATALOG) byGoodId.set(g.id, buildFallbackGoodMeta(g));
  return { byGoodId, recipeIngredientsByRecipeId: new Map() };
}

/** Lazy-loads `items_herbs.json`, `items_materials.json`, and `items_recipes.json` to enrich Economy dossiers & craft filters. */
export function loadEconomyMetadata(): Promise<EconomyMetadataBundle> {
  if (cachedMeta !== null) return Promise.resolve(cachedMeta);
  if (metaPromise !== null) return metaPromise;
  if (typeof fetch !== "function") {
    cachedMeta = buildBaseBundle();
    return Promise.resolve(cachedMeta);
  }
  metaPromise = Promise.all([
    fetch("/assets/data/items_herbs.json").then((r) => (r.ok ? r.json() : null)).catch(() => null),
    fetch("/assets/data/items_materials.json").then((r) => (r.ok ? r.json() : null)).catch(() => null),
    fetch("/assets/data/items_recipes.json").then((r) => (r.ok ? r.json() : null)).catch(() => null),
  ]).then(([herbsRaw, matsRaw, recipesRaw]) => {
    const base = buildBaseBundle();
    const byGoodId = new Map(base.byGoodId);
    const recipeIngredientsByRecipeId = new Map<string, readonly string[]>();
    const usesByGood = new Map<string, Set<string>>();

    for (const h of ((herbsRaw as { herbs?: unknown[] } | null)?.herbs ?? [])) {
      if (typeof h !== "object" || h === null) continue;
      const rec = h as Record<string, unknown>;
      const id = typeof rec["id"] === "string" ? rec["id"] : "";
      const prev = byGoodId.get(id);
      if (!prev) continue;
      byGoodId.set(id, {
        ...prev,
        element: typeof rec["element"] === "string" && rec["element"].length > 0 ? rec["element"] : prev.element,
        weight: typeof rec["weight"] === "number" ? rec["weight"] : 1,
      });
    }

    for (const m of ((matsRaw as { materials?: unknown[] } | null)?.materials ?? [])) {
      if (typeof m !== "object" || m === null) continue;
      const rec = m as Record<string, unknown>;
      const id = typeof rec["id"] === "string" ? rec["id"] : "";
      const prev = byGoodId.get(id);
      if (!prev) continue;
      byGoodId.set(id, {
        ...prev,
        element: typeof rec["element"] === "string" && rec["element"].length > 0 ? rec["element"] : prev.element,
        weight: typeof rec["weight"] === "number" ? rec["weight"] : prev.weight,
      });
    }

    for (const rp of ((recipesRaw as { recipes?: unknown[] } | null)?.recipes ?? [])) {
      if (typeof rp !== "object" || rp === null) continue;
      const rec = rp as Record<string, unknown>;
      const rid = typeof rec["id"] === "string" ? rec["id"] : "";
      const rname = typeof rec["name"] === "string" ? rec["name"] : rid;
      const ings = Array.isArray(rec["ingredients"]) ? rec["ingredients"] : [];
      const goods: string[] = [];
      for (const ing of ings) {
        if (typeof ing !== "object" || ing === null) continue;
        const ir = ing as Record<string, unknown>;
        const gid = typeof ir["herb"] === "string" ? ir["herb"] : (typeof ir["usual"] === "string" ? ir["usual"] : "");
        if (gid.length > 0) {
          goods.push(gid);
          let set = usesByGood.get(gid);
          if (!set) { set = new Set(); usesByGood.set(gid, set); }
          set.add(rname);
        }
      }
      if (rid.length > 0 && goods.length > 0) recipeIngredientsByRecipeId.set(rid, goods);
    }

    for (const [gid, uses] of usesByGood.entries()) {
      const prev = byGoodId.get(gid);
      if (prev) byGoodId.set(gid, { ...prev, craftingUses: [...uses].slice(0, 5) });
    }

    cachedMeta = { byGoodId, recipeIngredientsByRecipeId };
    return cachedMeta;
  });
  return metaPromise;
}

/** React hook hydrating Economy good metadata (synchronous fallback on first paint). */
export function useEconomyMetadata(): EconomyMetadataBundle {
  const [bundle, setBundle] = useState<EconomyMetadataBundle>(() => cachedMeta ?? buildBaseBundle());
  useEffect(() => {
    let cancelled = false;
    void loadEconomyMetadata().then((loaded) => {
      if (!cancelled) setBundle(loaded);
    });
    return () => { cancelled = true; };
  }, []);
  return bundle;
}

/** Computes exact trade-good IDs needed by the player's currently unlocked recipes & talisman patterns. */
export function resolveUnlockedCraftGoodIds(params: {
  readonly recipes: readonly RefiningRecipeDto[];
  readonly patterns: readonly TalismanPatternDto[];
  readonly meta: EconomyMetadataBundle;
}): ReadonlySet<string> {
  const needed = new Set<string>();
  const knownRecipes = params.recipes.filter((r) => r.known);
  for (const r of knownRecipes) {
    const exact = params.meta.recipeIngredientsByRecipeId.get(r.recipe_id);
    if (exact !== undefined) {
      for (const gid of exact) needed.add(gid);
    } else if (r.category === "forge" || r.category === "tier_raise" || r.category === "temper") {
      for (const g of TRADE_GOODS_CATALOG) {
        if ((g.category === "ore" || g.category === "special") && g.tier <= r.tier + 1) needed.add(g.id);
      }
    }
  }
  const knownPatterns = params.patterns.filter((p) => p.known);
  for (const p of knownPatterns) {
    const elem = p.element.toLowerCase();
    for (const g of TRADE_GOODS_CATALOG) {
      const m = params.meta.byGoodId.get(g.id);
      if (g.tier <= p.tier + 1 && (g.category === "beast" || (elem.length > 0 && m?.element === elem))) {
        needed.add(g.id);
      }
    }
  }
  return needed;
}

export interface RealizedArbitrageRoute {
  readonly id: string;
  readonly goodId: string;
  readonly goodName: string;
  readonly originMarketId: string;
  readonly originLabel: string;
  readonly destMarketId: string;
  readonly destLabel: string;
  readonly buyUnitLt: number;
  readonly sellUnitLt: number;
  readonly tariffPct: number;
  readonly travelSeasons: number;
  readonly unitNetProfitLt: number;
  readonly maxQty: number;
  readonly walletCapped: boolean;
  readonly totalNetProfitLt: number;
  readonly netProfitPerSeasonLt: number;
  readonly blocker: "wallet_blocked" | "cargo_full" | "low_pool" | null;
}

/** Separates Executable vs Hypothetical realized net arbitrage routes with tariffs, slippage, travel seasons, and wallet/cargo blockers. */
export function computeRealizedArbitrageRoutes(params: {
  readonly spreads: readonly EconomySpreadDto[];
  readonly aggregatedByGoodId: ReadonlyMap<string, AggregatedGoodQuote>;
  readonly playerBalanceLt: number;
  readonly cargoFreeWt: number;
  readonly meta: EconomyMetadataBundle;
}): {
  readonly executable: readonly RealizedArbitrageRoute[];
  readonly hypothetical: readonly RealizedArbitrageRoute[];
} {
  const poolByMarket = new Map(params.spreads.map((s) => [s.market_id, s.pool_balance_lt]));
  const executable: RealizedArbitrageRoute[] = [];
  const hypothetical: RealizedArbitrageRoute[] = [];

  for (const agg of params.aggregatedByGoodId.values()) {
    if (agg.regionalQuotes.length < 2) continue;
    const low = agg.regionalQuotes[0]!;
    const high = agg.regionalQuotes[agg.regionalQuotes.length - 1]!;
    if (low.marketId === high.marketId || low.stock <= 0 || low.priceLt <= 0) continue;
    const tariffPct = 7.5;
    const slippageMult = 0.96;
    const realizedSell = high.priceLt * (1 - tariffPct / 100) * slippageMult;
    const unitNet = realizedSell - low.priceLt;
    if (unitNet <= 0.5) continue;

    const unitWt = Math.max(1, params.meta.byGoodId.get(agg.goodId)?.weight ?? 1);
    const travelSeasons = 1;
    const destPool = poolByMarket.get(high.marketId) ?? 0;
    const walletQty = Math.floor(params.playerBalanceLt / low.priceLt);
    const cargoQty = Math.floor(params.cargoFreeWt / unitWt);
    const poolQty = Math.floor(destPool / Math.max(1, realizedSell));
    const stockCap = Math.max(1, Math.min(20, Math.floor(low.stock)));

    let blocker: RealizedArbitrageRoute["blocker"] = null;
    if (walletQty <= 0) blocker = "wallet_blocked";
    else if (cargoQty <= 0) blocker = "cargo_full";
    else if (poolQty <= 0 || destPool < 200) blocker = "low_pool";

    const execQty = blocker === null ? Math.max(1, Math.min(stockCap, walletQty, cargoQty, poolQty)) : stockCap;
    const totalNet = unitNet * execQty;
    const route: RealizedArbitrageRoute = {
      id: `${agg.goodId}:${low.marketId}->${high.marketId}`,
      goodId: agg.goodId,
      goodName: agg.name,
      originMarketId: low.marketId,
      originLabel: low.marketLabel,
      destMarketId: high.marketId,
      destLabel: high.marketLabel,
      buyUnitLt: low.priceLt,
      sellUnitLt: realizedSell,
      tariffPct,
      travelSeasons,
      unitNetProfitLt: unitNet,
      maxQty: execQty,
      walletCapped: blocker === null && walletQty < Math.min(stockCap, cargoQty),
      totalNetProfitLt: totalNet,
      netProfitPerSeasonLt: totalNet / travelSeasons,
      blocker,
    };
    if (blocker === null) executable.push(route);
    else hypothetical.push(route);
  }

  executable.sort((a, b) => b.netProfitPerSeasonLt - a.netProfitPerSeasonLt);
  hypothetical.sort((a, b) => b.netProfitPerSeasonLt - a.netProfitPerSeasonLt);
  return { executable, hypothetical };
}

export interface AuctionFeasibilitySummary {
  readonly isHere: boolean;
  readonly travelSeasons: number;
  readonly travelFeasible: boolean;
  readonly admissionOk: boolean;
  readonly windowOk: boolean;
  readonly isSilkScreen: boolean;
}

/** Evaluates 3-pillar Auction feasibility (Travel ETA, Admission, Window) & Silk Screen anonymity. */
export function evaluateAuctionFeasibility(
  auction: AuctionSessionDto,
  playerLocationId: string | null,
  playerRealmIndex: number,
  currentYear: number,
): AuctionFeasibilitySummary {
  const isHere = playerLocationId !== null && playerLocationId === auction.place_id;
  const travelSeasons = isHere ? 0 : (auction.is_great_seat ? 2 : 1);
  const st = auction.status.toLowerCase();
  const windowOk = st === "live" || st === "open" || (st === "announced" && auction.year >= currentYear);
  const admissionOk = !auction.is_great_seat || playerRealmIndex >= 1;
  const travelFeasible = isHere || st !== "settled";
  return {
    isHere,
    travelSeasons,
    travelFeasible,
    admissionOk,
    windowOk,
    isSilkScreen: auction.is_great_seat,
  };
}

/** Builds a clean `LedgerChartInput` for `HistoricalChartCanvas` inside Economy Trends/Overview. */
export function buildEconomyChartLedgerInput(
  data: EconomyDetailView,
  legends: WorldLegendsView | null,
): LedgerChartInput {
  const ext = data as EconomyDetailView & {
    readonly annual_series?: LedgerChartInput["annualSeries"];
    readonly current_year?: number;
  };
  if (ext.annual_series !== undefined && ext.annual_series.years.length > 0) {
    return {
      annualSeries: ext.annual_series,
      eras: (legends?.eras ?? []).map((e, i) => ({
        id: e.era_id || `era_${i}`,
        label: e.name,
        startYear: e.start_year,
        endYear: e.end_year ?? (legends?.year ?? e.start_year + 20),
      })),
    };
  }

  const curYear = legends?.year ?? ext.current_year ?? 200;
  const activeWars = legends?.wars.filter((w) => w.status.toLowerCase() === "active" || w.status.toLowerCase() === "war").length ?? 0;
  const poolSum = data.spreads.reduce((acc, s) => acc + Math.max(0, s.pool_balance_lt), 0);
  const minPool = data.spreads.length > 0 ? Math.min(...data.spreads.map((s) => Math.max(0, s.pool_balance_lt))) : 0;
  const commonsCover = Number((minPool / 1000).toFixed(2));
  const eras = (legends?.eras ?? []).map((e, i) => ({
    id: e.era_id || `era_${i}`,
    label: e.name,
    startYear: e.start_year,
    endYear: e.end_year ?? curYear,
  }));
  const eventMarkers = (legends?.eras ?? []).map((e) => ({
    year: e.start_year,
    kind: "era" as const,
    label: e.name,
  }));
  const topSectsNow = (data.sect_treasuries ?? []).slice(0, 8).map((st) => ({
    sectId: st.sect_id,
    sectName: st.name,
    powerScore: Math.round(st.treasury_lt),
    regions: 0,
  }));
  const sectNames = Object.fromEntries((data.sect_treasuries ?? []).map((s) => [s.sect_id, s.name]));

  // Single authoritative current-year snapshot (no fabricated past history or demographics; expands once Rust emits `annual_series`).
  return {
    annualSeries: {
      years: [curYear],
      resolutionYears: [1],
      moneySupply: [Math.round(data.total_money_m)],
      gdpTurnover: [Math.round(poolSum)],
      commonsMinCover: [commonsCover],
      activeWars: [activeWars],
      topSects: [topSectsNow],
      livingPop: [],
      realmCounts: [],
      births: [],
      deathsNat: [],
      deathsViol: [],
    },
    eras,
    eventMarkers,
    sectNames,
  };
}
