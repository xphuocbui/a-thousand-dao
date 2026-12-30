/**
 * Pure zero-DOM helpers for Provinces: Great Project authority & pledge clamping,
 * EU4 4-column building slot grouping/grid, 2x3 Province Values, state badges,
 * per-province trade-good production derivation, and incoming traveler sorting.
 */

import type {
  GreatProjectSummaryDto,
  ProvinceBuildingDto,
  ProvinceDetailView,
} from "@ttd/bridge-types";
import { TRADE_GOODS_CATALOG, type TradeGoodCatalogItem } from "../economy/economy_helpers.js";
import { isSectGreatProjectLeaderRank, normalizeSectRankId } from "../sect/sect_helpers.js";

/** Strips `#idx` array-encoding suffix from provincial building IDs (`IC-W15-M4-05`, `RC15-8C-P1-05`). */
export function normalizeProvinceBuildingWorkId(rawId: string): string {
  return rawId.trim().replace(/#\d+$/, "");
}

/** Exact stage counts per monument kind from `assets/data/great_projects.json` (`IC-W18-M3-04`). */
export const GREAT_PROJECT_MAX_STAGES: Readonly<Record<string, number>> = {
  tinh_that: 2,
  dan_lo: 3,
  linh_dien: 3,
  linh_mach_cu: 3,
  tang_kinh_cac: 3,
  hai_de: 4,
  ho_thanh_dai_tran: 4,
  thien_the: 4,
  thuong_hoi_quan: 4,
  tu_linh_dai_tran: 5,
};

/** Returns the maximum stage count for a Great Project kind. */
export function maxStagesForKind(kind: string): number {
  return GREAT_PROJECT_MAX_STAGES[kind.trim().toLowerCase()] ?? Number.POSITIVE_INFINITY;
}

export interface GreatProjectCommissionSpec {
  readonly kind: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly baseCostLt: number;
  readonly baseSeasons: number;
  readonly maxStages: number;
  readonly perkEn: string;
  readonly perkVi: string;
  readonly perkZh: string;
}

/** All 10 canonical Great Project kinds from `assets/data/great_projects.json` for Commission Picker. */
export const GREAT_PROJECT_COMMISSION_CATALOG: readonly GreatProjectCommissionSpec[] = [
  { kind: "tu_linh_dai_tran", en: "Great Gathering Array", vi: "Tụ Linh Đại Trận", zh: "聚灵大阵", baseCostLt: 15000, baseSeasons: 2, maxStages: 5, perkEn: "Qi Spiral Convergence", perkVi: "Tụ Linh Toàn Qua", perkZh: "聚灵漩涡" },
  { kind: "linh_mach_cu", en: "Vein Canal", vi: "Linh Mạch Cừ", zh: "灵脉渠", baseCostLt: 10000, baseSeasons: 2, maxStages: 3, perkEn: "Living Vein Irrigation", perkVi: "Hoạt Mạch Dẫn Khí", perkZh: "活脉引气" },
  { kind: "linh_dien", en: "Terraced Spirit Fields", vi: "Linh Điền Đại Bậc", zh: "梯田灵田", baseCostLt: 9000, baseSeasons: 2, maxStages: 3, perkEn: "Bountiful Herb Harvest", perkVi: "Bách Thảo Phong Thu", perkZh: "百草丰收" },
  { kind: "thien_the", en: "Heavenly Stairway", vi: "Thiên Thê", zh: "天梯", baseCostLt: 12000, baseSeasons: 2, maxStages: 4, perkEn: "Rapid Ridge Passage", perkVi: "Phi Độ Thiên Lộ", perkZh: "飞渡天路" },
  { kind: "thuong_hoi_quan", en: "Grand Trade Guild", vi: "Thương Hội Quán", zh: "商汇馆", baseCostLt: 14000, baseSeasons: 2, maxStages: 4, perkEn: "Continental Caravan Hub", perkVi: "Tứ Hải Thương Mạch", perkZh: "四海商脉" },
  { kind: "hai_de", en: "Sea Breakwater", vi: "Hải Đê", zh: "海堤", baseCostLt: 11000, baseSeasons: 2, maxStages: 4, perkEn: "Harbour Storm Ward", perkVi: "Trấn Hải Bình Ba", perkZh: "镇海平波" },
  { kind: "ho_thanh_dai_tran", en: "Citadel Warding Array", vi: "Hộ Thành Đại Trận", zh: "护城大阵", baseCostLt: 16000, baseSeasons: 2, maxStages: 4, perkEn: "Unbroken Bastion", perkVi: "Kim Thang Hộ Quốc", perkZh: "金汤护国" },
  { kind: "tang_kinh_cac", en: "Grand Scripture Hall", vi: "Tàng Kinh Đại Các", zh: "藏经大阁", baseCostLt: 12000, baseSeasons: 2, maxStages: 3, perkEn: "Dao Insight Archive", perkVi: "Vạn Quyển Ngộ Đạo", perkZh: "万卷悟道" },
  { kind: "dan_lo", en: "Grand Pill Furnace", vi: "Cửu Chuyển Đan Lô", zh: "九转丹炉", baseCostLt: 10000, baseSeasons: 2, maxStages: 3, perkEn: "Earth-Fire Refinement", perkVi: "Địa Hỏa Luyện Đan", perkZh: "地火炼丹" },
  { kind: "tinh_that", en: "Quiet-Heart Pavilion", vi: "Tĩnh Thất Đạo Quán", zh: "静室道观", baseCostLt: 8000, baseSeasons: 1, maxStages: 2, perkEn: "Calm-Mind Breakthrough", perkVi: "Tĩnh Tâm Phá Cảnh", perkZh: "静心破境" },
];

/** Evaluates Great Project rename authority matching `actions/story_life.rs:130-145`. */
export function canRenameGreatProject(
  gp: Pick<GreatProjectSummaryDto, "place_id" | "owner_player_id" | "founder_sect_id">,
  ctx: {
    readonly playerId: string | null;
    readonly playerHomeId: string | null;
    readonly playerSectId: string | null;
    readonly playerRank: string | null;
    readonly playerRankId?: string | null;
  },
): boolean {
  const gpPlace = (gp.place_id ?? "").trim();
  if (gpPlace.length > 0 && ctx.playerHomeId !== null && ctx.playerHomeId === gpPlace) return true;
  if (ctx.playerId !== null && ctx.playerId.trim().length > 0 && (gp.owner_player_id ?? null) === ctx.playerId) return true;
  const rankSlug = normalizeSectRankId(ctx.playerRankId) || normalizeSectRankId(ctx.playerRank);
  return (
    ctx.playerSectId !== null &&
    ctx.playerSectId.trim().length > 0 &&
    (gp.founder_sect_id ?? null) === ctx.playerSectId &&
    (rankSlug === "tong_chu" || rankSlug === "truong_lao")
  );
}

/** Evaluates Great Project contribute & access-toggle authority (`RC15-8C-P1-05`, `IC-W15-M4-05`). */
export function evaluateGreatProjectAuth(
  gp: Pick<GreatProjectSummaryDto, "place_id" | "owner_player_id" | "founder_sect_id">,
  ctx: {
    readonly playerId: string | null;
    readonly playerLocationId: string | null;
    readonly playerHomeId: string | null;
    readonly playerSectId: string | null;
    readonly playerRank: string | null;
    readonly playerRankId?: string | null;
    readonly ownsProvince: boolean;
  },
): { readonly canContribute: boolean; readonly canManageAccess: boolean } {
  const gpPlace = (gp.place_id ?? "").trim();
  const isPersonalOwner =
    ctx.playerId !== null && ctx.playerId.trim().length > 0 && (gp.owner_player_id ?? null) === ctx.playerId;
  const isFounderSectMember =
    ctx.playerSectId !== null && ctx.playerSectId.trim().length > 0 && (gp.founder_sect_id ?? null) === ctx.playerSectId;
  const atGpPlace = gpPlace.length > 0 && ctx.playerLocationId !== null && ctx.playerLocationId === gpPlace;
  const homeAtGpPlace = gpPlace.length > 0 && ctx.playerHomeId !== null && ctx.playerHomeId === gpPlace;
  const canContribute = atGpPlace || homeAtGpPlace || isPersonalOwner || isFounderSectMember;
  const isGpLeader = isSectGreatProjectLeaderRank(ctx.playerRank, ctx.playerRankId);
  const canManageAccess = isPersonalOwner || (isGpLeader && (ctx.ownsProvince || isFounderSectMember));
  return { canContribute, canManageAccess };
}

export interface PledgeBounds {
  readonly minAllowed: number;
  readonly maxAllowed: number;
  readonly remainingLt: number;
  readonly earthDiscountPct: number;
  readonly clamped: number;
  readonly blockedReason: "insufficient_balance" | "funded" | null;
}

/** Computes v1 clamped pledge bounds `[min_allowed, max_allowed]` (`min_pledge = 100` unless remaining < 100). */
export function computePledgeBounds(params: {
  readonly requested: number;
  readonly poolLt: number;
  readonly targetCostLt: number;
  readonly playerBalanceLt: number | null;
  readonly minPledge?: number;
  readonly earthDiscountPct?: number;
}): PledgeBounds {
  const remainingLt = Math.max(0, Math.ceil(params.targetCostLt - params.poolLt));
  const discount = Math.max(0, Math.min(35, params.earthDiscountPct ?? 0));
  const baseMin = params.minPledge ?? 100;
  if (remainingLt <= 0 && params.targetCostLt > 0) {
    return { minAllowed: 0, maxAllowed: 0, remainingLt: 0, earthDiscountPct: discount, clamped: 0, blockedReason: "funded" };
  }
  const effectiveCap = remainingLt > 0 ? remainingLt : Math.max(baseMin, 10000);
  const minAllowed = Math.min(baseMin, effectiveCap);
  const bal = params.playerBalanceLt !== null && Number.isFinite(params.playerBalanceLt)
    ? Math.max(0, Math.floor(params.playerBalanceLt))
    : effectiveCap;
  const maxAllowed = Math.min(effectiveCap, bal);
  if (params.playerBalanceLt !== null && maxAllowed < minAllowed) {
    return {
      minAllowed,
      maxAllowed: Math.max(0, maxAllowed),
      remainingLt,
      earthDiscountPct: discount,
      clamped: Math.max(1, minAllowed),
      blockedReason: "insufficient_balance",
    };
  }
  const safeReq = Number.isFinite(params.requested) ? Math.floor(params.requested) : minAllowed;
  const clamped = Math.max(minAllowed, Math.min(Math.max(minAllowed, maxAllowed), safeReq));
  return { minAllowed, maxAllowed, remainingLt, earthDiscountPct: discount, clamped, blockedReason: null };
}

export interface GroupedProvinceBuilding {
  readonly workId: string;
  readonly rawId: string;
  readonly name: string;
  readonly level: number;
  readonly count: number;
  readonly totalLevels: number;
}

/** Groups duplicate provincial buildings (e.g. `road#0`, `road#1`) matching v1 `province_window.gd`. */
export function groupProvinceBuildings(buildings: readonly ProvinceBuildingDto[]): readonly GroupedProvinceBuilding[] {
  const byWork = new Map<string, { rawId: string; name: string; level: number; count: number; totalLevels: number }>();
  for (const b of buildings) {
    const workId = normalizeProvinceBuildingWorkId(b.id);
    const prev = byWork.get(workId);
    if (prev === undefined) {
      byWork.set(workId, { rawId: b.id, name: b.name, level: b.level, count: 1, totalLevels: b.level });
    } else {
      prev.count += 1;
      prev.level = Math.max(prev.level, b.level);
      prev.totalLevels += b.level;
    }
  }
  return [...byWork.entries()].map(([workId, v]) => ({ workId, ...v }));
}

export type ProvinceSlotTile =
  | { readonly kind: "built"; readonly slotIndex: number; readonly building: GroupedProvinceBuilding }
  | { readonly kind: "open"; readonly slotIndex: number }
  | { readonly kind: "locked"; readonly slotIndex: number; readonly reqDev: number };

/** Builds EU4 4-column building slot grid: grouped occupied slots, open `+` slots, and locked `req_dev` future slots. */
export function buildProvinceSlotGrid(
  buildings: readonly ProvinceBuildingDto[],
  slotsUsed: number,
  slotsCap: number,
  devLevel: number,
): readonly ProvinceSlotTile[] {
  const grouped = groupProvinceBuildings(buildings);
  const effectiveCap = Math.max(slotsCap, grouped.length, 4);
  const maxGridSlots = Math.max(8, Math.ceil(effectiveCap / 4) * 4);
  const openCount = Math.max(0, effectiveCap - Math.max(slotsUsed, grouped.length));
  const tiles: ProvinceSlotTile[] = [];
  for (let i = 0; i < grouped.length; i += 1) {
    tiles.push({ kind: "built", slotIndex: i, building: grouped[i]! });
  }
  for (let i = 0; i < openCount; i += 1) {
    tiles.push({ kind: "open", slotIndex: tiles.length });
  }
  const lockedCount = Math.max(0, Math.min(4, maxGridSlots - tiles.length));
  for (let k = 0; k < lockedCount; k += 1) {
    const reqDev = Math.max(devLevel + 1, Math.ceil((effectiveCap + k + 1) * 2.5));
    tiles.push({ kind: "locked", slotIndex: tiles.length, reqDev });
  }
  return tiles;
}

export interface ProvinceValuesSummary {
  readonly slotsUsed: number;
  readonly slotsCap: number;
  readonly upkeepPerSeason: number;
  readonly infra: number;
  readonly infraUsage: number;
  readonly infraOverloaded: boolean;
  readonly infraSurchargeMult: number;
  readonly isCoastal: boolean;
  readonly accessPct: number;
  readonly qiDensity: number;
  readonly dev: number;
  readonly popCapacity: number;
}

/** Computes the 6 canonical v1 Province Values plus authoritative server `infra_usage`, `1.25x` overload surcharge & `is_coastal` (`T-044`). */
export function computeProvinceValues(province: ProvinceDetailView): ProvinceValuesSummary {
  const ext = province as ProvinceDetailView & {
    readonly dev?: number;
    readonly development?: number;
    readonly access_pct?: number;
    readonly market_access?: number;
    readonly upkeep_lt?: number;
    readonly infra_usage?: number;
    readonly qi_density?: number;
    readonly pop_cap?: number;
  };
  const totalBuildingLevels = province.buildings.reduce((acc, b) => acc + Math.max(1, b.level), 0);
  const dev =
    typeof ext.dev === "number" && Number.isFinite(ext.dev)
      ? ext.dev
      : typeof ext.development === "number" && Number.isFinite(ext.development)
        ? ext.development
        : Math.max(1, Math.round(province.tax_base / 18 + totalBuildingLevels * 0.6));
  const infraUsage =
    typeof ext.infra_usage === "number" && Number.isFinite(ext.infra_usage)
      ? ext.infra_usage
      : Math.max(10, Math.round(province.population * 0.015 + totalBuildingLevels * 18));
  const infraOverloaded =
    typeof province.infra_overloaded === "boolean"
      ? province.infra_overloaded
      : infraUsage > province.infra;
  const infraSurchargeMult =
    typeof province.infra_surcharge_mult === "number" && Number.isFinite(province.infra_surcharge_mult)
      ? province.infra_surcharge_mult
      : infraOverloaded
        ? 1.25
        : 1.0;
  const isCoastal = province.is_coastal === true;
  const accessPct =
    typeof ext.access_pct === "number" && Number.isFinite(ext.access_pct)
      ? Math.max(0, Math.min(100, ext.access_pct))
      : typeof ext.market_access === "number" && Number.isFinite(ext.market_access)
        ? Math.max(0, Math.min(100, ext.market_access * (ext.market_access <= 1.01 ? 100 : 1)))
        : Math.max(15, Math.min(100, Math.round((Math.max(1, province.infra) / Math.max(1, infraUsage)) * 82)));
  const avgPlaceQi =
    province.places.length > 0
      ? province.places.reduce((acc, p) => acc + (Number.isFinite(p.density) ? p.density : 0), 0) / province.places.length
      : 1.0;
  const qiDensity = typeof ext.qi_density === "number" && Number.isFinite(ext.qi_density) ? ext.qi_density : avgPlaceQi;
  const upkeepPerSeason =
    typeof ext.upkeep_lt === "number" && Number.isFinite(ext.upkeep_lt)
      ? ext.upkeep_lt
      : totalBuildingLevels * 8 + province.great_projects.filter((gp) => gp.stage > 0).length * 25;
  const popCapacity =
    typeof ext.pop_cap === "number" && Number.isFinite(ext.pop_cap)
      ? ext.pop_cap
      : Math.max(province.population, Math.round(province.population * 1.35 + totalBuildingLevels * 400));
  return {
    slotsUsed: province.slots_used,
    slotsCap: Math.max(province.slots_cap, province.slots_used),
    upkeepPerSeason,
    infra: province.infra,
    infraUsage,
    infraOverloaded,
    infraSurchargeMult,
    isCoastal,
    accessPct,
    qiDensity,
    dev,
    popCapacity,
  };
}

export type ProvinceStateBadgeId = "struck" | "war_touched" | "under_connected";

/** Derives v1 province state badges (`struck`, `war_touched`, `under_connected`) from DTO + live signals. */
export function computeProvinceStateBadges(province: ProvinceDetailView): readonly ProvinceStateBadgeId[] {
  const ext = province as ProvinceDetailView & {
    readonly struck?: boolean;
    readonly war_touched?: boolean;
    readonly under_connected?: boolean;
    readonly states?: readonly string[];
  };
  const out = new Set<ProvinceStateBadgeId>();
  for (const s of ext.states ?? []) {
    const k = s.trim().toLowerCase();
    if (k === "struck" || k === "war_touched" || k === "under_connected") out.add(k);
  }
  if (ext.struck === true || province.great_projects.some((gp) => gp.needs_repair || (gp.standing_state ?? "").toLowerCase() === "damaged")) {
    out.add("struck");
  }
  if (
    ext.war_touched === true ||
    province.breakdowns.some((b) => b.label_key.toLowerCase().includes("war") || b.steps.some((st) => st.label_key.toLowerCase().includes("war")))
  ) {
    out.add("war_touched");
  }
  const vals = computeProvinceValues(province);
  if (ext.under_connected === true || vals.infraOverloaded || vals.accessPct < 65 || vals.infra < vals.infraUsage * 0.85) {
    out.add("under_connected");
  }
  return [...out];
}

export interface ProvinceGoodOutputRow {
  readonly good: TradeGoodCatalogItem;
  readonly outputUnits: number;
  readonly sharePct: number;
  readonly fromWilds: boolean;
  readonly isSpecialty: boolean;
  readonly unitValueLt: number;
  readonly element: string;
}

/** Computes a sensible non-zero repair cost when `pool_lt >= target_cost_lt` (never `1 LT`). */
export function computeGreatProjectRepairCost(
  gp: Pick<GreatProjectSummaryDto, "pool_lt" | "target_cost_lt">,
  effectivePledgeAmt: number,
): number {
  const remaining = Math.ceil(gp.target_cost_lt - gp.pool_lt);
  if (remaining > 0) return Math.max(1, Math.min(remaining, Math.max(100, effectivePledgeAmt)));
  if (gp.target_cost_lt > 0) return Math.max(100, Math.round(gp.target_cost_lt * 0.25));
  return Math.max(100, effectivePledgeAmt);
}

/** Deterministic regional trade-good mix for a province (or uses live `good_outputs` when supplied on DTO). */
export function deriveProvinceTradeGoods(province: ProvinceDetailView): {
  readonly primary: readonly ProvinceGoodOutputRow[];
  readonly secondary: readonly TradeGoodCatalogItem[];
  readonly flagship: ProvinceGoodOutputRow | null;
} {
  const ext = province as Omit<ProvinceDetailView, "good_outputs"> & {
    readonly good_outputs?: ReadonlyArray<{
      readonly good_id: string;
      readonly name?: string;
      readonly class_id?: string;
      readonly output_units?: number;
      readonly output?: number;
      readonly from_wilds?: boolean;
      readonly specialty?: boolean;
      readonly unit_value?: number;
      readonly element?: string;
    }>;
  };
  const byId = new Map(TRADE_GOODS_CATALOG.map((g) => [g.id, g]));
  const inferCategory = (raw: string): TradeGoodCatalogItem["category"] => {
    const low = raw.toLowerCase();
    if (low.includes("ore") || low.includes("metal") || low.includes("stone") || low.includes("linh_thach")) return "ore";
    if (low.includes("beast") || low.includes("yeu") || low.includes("hide") || low.includes("bone") || low.includes("horn")) return "beast";
    if (low.includes("herb") || low.includes("thao") || low.includes("lotus") || low.includes("wood") || low.includes("moc")) return "herb";
    return "special";
  };
  if (Array.isArray(ext.good_outputs) && ext.good_outputs.length > 0) {
    const total = Math.max(1, ext.good_outputs.reduce((acc, r) => acc + Math.max(0, r.output_units ?? r.output ?? 0), 0));
    const rows: ProvinceGoodOutputRow[] = [];
    for (const r of ext.good_outputs) {
      const cat =
        byId.get(r.good_id) ??
        (r.class_id ? byId.get(r.class_id) : undefined) ?? {
          id: r.good_id,
          en: r.name && r.name.length > 0 ? r.name : r.good_id.replace(/_/g, " "),
          vi: r.name && r.name.length > 0 ? r.name : r.good_id.replace(/_/g, " "),
          zh: r.name && r.name.length > 0 ? r.name : r.good_id.replace(/_/g, " "),
          category: inferCategory(`${r.class_id ?? ""} ${r.good_id}`),
          tier: 1,
        };
      const units = Math.max(0, r.output_units ?? r.output ?? 0);
      rows.push({
        good: cat,
        outputUnits: units,
        sharePct: Math.round((units / total) * 100),
        fromWilds: r.from_wilds === true,
        isSpecialty: r.specialty === true,
        unitValueLt: r.unit_value ?? cat.tier * 18,
        element: r.element ?? "",
      });
    }
    rows.sort((a, b) => b.outputUnits - a.outputUnits);
    return { primary: rows.slice(0, 6), secondary: rows.slice(6, 12).map((r) => r.good), flagship: rows[0] ?? null };
  }

  // Honest structural fallback derived from province ID, places, buildings, and tax base (until Rust emits `good_outputs`).
  const seedMatch = /(\d+)/.exec(province.province_id);
  const seed = seedMatch !== null ? Number.parseInt(seedMatch[1] ?? "1", 10) : 1;
  const hasMine = province.buildings.some((b) => b.id.includes("mine")) || province.places.some((p) => p.kind.includes("mine"));
  const hasLair = province.buildings.some((b) => b.id.includes("hunt")) || province.places.some((p) => p.kind.includes("lair"));
  const herbs = TRADE_GOODS_CATALOG.filter((g) => g.category === "herb" && g.tier <= 3);
  const ores = TRADE_GOODS_CATALOG.filter((g) => g.category === "ore" && g.tier <= 3);
  const beasts = TRADE_GOODS_CATALOG.filter((g) => g.category === "beast" && g.tier <= 3);
  const specials = TRADE_GOODS_CATALOG.filter((g) => g.category === "special" && g.tier <= 4);

  const pick = <T,>(arr: readonly T[], offset: number): T | undefined =>
    arr.length > 0 ? arr[(seed + offset) % arr.length] : undefined;

  const baseScale = Math.max(4, Math.round(province.tax_base * 0.35 + province.places.length * 3));
  const rawList: Array<{ good: TradeGoodCatalogItem; weight: number; fromWilds: boolean; isSpecialty: boolean }> = [];
  const h1 = pick(herbs, 0);
  const o1 = pick(ores, 1);
  const b1 = pick(beasts, 2);
  const s1 = pick(specials, 3);
  if (h1) rawList.push({ good: h1, weight: 42, fromWilds: false, isSpecialty: seed % 2 === 0 });
  if (o1) rawList.push({ good: o1, weight: hasMine ? 36 : 24, fromWilds: !hasMine, isSpecialty: hasMine });
  if (b1) rawList.push({ good: b1, weight: hasLair ? 28 : 18, fromWilds: true, isSpecialty: false });
  if (s1) rawList.push({ good: s1, weight: 14, fromWilds: true, isSpecialty: seed % 3 === 0 });

  const sumW = Math.max(1, rawList.reduce((acc, r) => acc + r.weight, 0));
  const primary: ProvinceGoodOutputRow[] = rawList
    .map((r) => ({
      good: r.good,
      outputUnits: Math.max(1, Math.round((baseScale * r.weight) / sumW)),
      sharePct: Math.round((r.weight / sumW) * 100),
      fromWilds: r.fromWilds,
      isSpecialty: r.isSpecialty,
      unitValueLt: r.good.tier * 16,
      element: r.good.category === "herb" ? "moc" : r.good.category === "ore" ? "kim" : "",
    }))
    .sort((a, b) => b.outputUnits - a.outputUnits);

  const secCandidates = [pick(herbs, 4), pick(ores, 5), pick(beasts, 6)].filter(
    (g): g is TradeGoodCatalogItem => g !== undefined && !primary.some((p) => p.good.id === g.id),
  );
  return { primary, secondary: secCandidates, flagship: primary[0] ?? null };
}

export interface IncomingTravelerRow {
  readonly person_id: string;
  readonly name: string;
  readonly realm_index: number;
  readonly eta_seasons: number;
  readonly origin_name?: string | null;
  readonly goal?: string | null;
  readonly watched?: boolean;
  readonly arc_lead?: boolean;
  readonly elite?: boolean;
}

/** Sorts incoming travelers by v1 priority: watched -> arc_lead -> elite -> realm_index desc -> ETA asc. */
export function sortIncomingTravelers(rows: readonly IncomingTravelerRow[]): readonly IncomingTravelerRow[] {
  return [...rows].sort((a, b) => {
    const bw = (b.watched ? 1 : 0) - (a.watched ? 1 : 0);
    if (bw !== 0) return bw;
    const ba = (b.arc_lead ? 1 : 0) - (a.arc_lead ? 1 : 0);
    if (ba !== 0) return ba;
    const be = (b.elite ? 1 : 0) - (a.elite ? 1 : 0);
    if (be !== 0) return be;
    if (b.realm_index !== a.realm_index) return b.realm_index - a.realm_index;
    if (a.eta_seasons !== b.eta_seasons) return a.eta_seasons - b.eta_seasons;
    return a.name.localeCompare(b.name);
  });
}
