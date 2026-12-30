/**
 * Pure zero-JSX quote resolution & preview helpers for Artifact Refining (`refining/`).
 *
 * Odds, fuel, savings, XP, grade distribution and requirements all come from the server's
 * `RefiningTierQuoteDto` / `CrafterVenueQuoteDto` / `RefiningRecipeDto` (`T-048`, `RC24-001`).
 * Nothing here recomputes a craft formula: a value the server did not quote is `null` and
 * the UI shows a dash.
 */

import type {
  CharacterView,
  CrafterVenueQuoteDto,
  ItemCardDto,
  RefiningItemDto,
  RefiningRecipeDto,
  RefiningTierQuoteDto,
} from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { uiText } from "../../components/panel_styles.js";
import { AFFIX_DISPLAY_LABELS, GRADE_LABELS } from "./refining_labels.js";

export { GRADE_LABELS };

/** Canonical F4 elemental affix pools from `assets/data/crafting_refining.json`. */
const F4_ELEMENT_AFFIXES: Readonly<Record<string, readonly string[]>> = {
  kim: ["liet", "thiet_bich", "chi_mang", "pha_sat", "xuyen_giap", "kim_than"],
  hoa: ["liet", "linh", "cuong_cong", "pha_khang", "tich_the"],
  thuy: ["kien", "linh", "tinh_tam", "hoi_linh", "ho_the", "an_hon"],
  moc: ["ho_than", "tu_khi", "duong_sinh", "hoi_huyet", "truong_ton", "tat_phat"],
  tho: ["kien", "thiet_bich", "ho_than", "kim_than", "ho_the"],
};

const F4_KIND_AFFIXES: Readonly<Record<string, readonly string[]>> = {
  beast: ["ho_than", "liet", "kien", "ngu_thu", "cuong_cong", "hoi_huyet"],
  special: ["linh", "tu_khi", "phuc_duyen", "tat_phat", "hoi_linh", "an_hon", "chi_mang"],
};

export interface CrafterStatsSnapshot {
  /** False until the server venue quote arrives; stats then fall back to the character sheet. */
  readonly quoted: boolean;
  readonly skillLevel: number;
  readonly skillMaxLevel: number;
  readonly skillXp: number;
  /** XP needed for the next level, or `0` at max level. */
  readonly skillNextXp: number;
  readonly metalPurity: number;
  readonly firePurity: number;
  readonly waterPurity: number;
  readonly soul: number;
  readonly khiVan: number;
  /** Season time still available to craft with (`0..100`). */
  readonly focusPct: number;
  readonly furnaceLevel: number;
  readonly furnaceSuccessPts: number;
  readonly sectHallLevel: number;
  readonly sectHallSuccessPts: number;
  readonly facilityKind: string;
  readonly isSeatForge: boolean;
  readonly kilnFeeLt: number;
  readonly fuelCutPct: number | null;
  readonly critPct: number | null;
  readonly hasForgeScarred: boolean;
}

/** Safely extracts a numeric stat total from `CharacterView.stats`. */
export function readCharacterStat(charView: CharacterView | null | undefined, keys: readonly string[], fallback: number): number {
  if (charView === null || charView === undefined) return fallback;
  for (const k of keys) {
    const row = charView.stats.find((s) => s.key.toLowerCase() === k.toLowerCase());
    if (row !== undefined && Number.isFinite(row.total)) return row.total;
  }
  return fallback;
}

function finite(value: number, fallback = 0): number {
  return Number.isFinite(value) ? value : fallback;
}

/** Builds the crafter status readout from the server venue quote, or the character sheet while it loads. */
export function deriveCrafterSnapshot(
  charView: CharacterView | null | undefined,
  venue?: CrafterVenueQuoteDto | null,
): CrafterStatsSnapshot {
  if (venue !== null && venue !== undefined) {
    return {
      quoted: true,
      skillLevel: venue.skill_level,
      skillMaxLevel: venue.skill_max_level,
      skillXp: Math.max(0, Math.floor(finite(venue.skill_xp))),
      skillNextXp: Math.max(0, Math.round(finite(venue.skill_next_xp))),
      metalPurity: Math.round(finite(venue.kim_purity)),
      firePurity: Math.round(finite(venue.hoa_purity)),
      waterPurity: Math.round(finite(venue.thuy_purity)),
      soul: Math.round(finite(venue.than_hon)),
      khiVan: Math.round(finite(venue.khi_van)),
      focusPct: Math.max(0, Math.min(100, Math.round(finite(venue.focus_remaining_pct)))),
      furnaceLevel: venue.home_work_level,
      furnaceSuccessPts: finite(venue.home_work_success_pts),
      sectHallLevel: venue.sect_hall_level,
      sectHallSuccessPts: finite(venue.sect_hall_success_pts),
      facilityKind: venue.facility_kind,
      isSeatForge: venue.kiln_active,
      kilnFeeLt: finite(venue.kiln_fee_lt),
      fuelCutPct: finite(venue.fire_fuel_cut_pct),
      critPct: finite(venue.p_crit_pct),
      hasForgeScarred: venue.has_forge_scarred,
    };
  }
  const stat = (keys: readonly string[]): number => Math.max(0, Math.round(readCharacterStat(charView, keys, 0)));
  return {
    quoted: false,
    skillLevel: Math.min(9, stat(["luyen_khi", "luyen_khi_level", "refining_level"])),
    skillMaxLevel: 9,
    skillXp: stat(["luyen_khi_xp"]),
    skillNextXp: 0,
    metalPurity: stat(["kim_purity", "el_kim_purity", "metal_purity"]),
    firePurity: stat(["hoa_purity", "el_hoa_purity", "fire_purity"]),
    waterPurity: stat(["thuy_purity", "el_thuy_purity", "water_purity"]),
    soul: stat(["than_hon", "soul", "divine_sense"]),
    khiVan: stat(["khi_van", "luck", "fortune"]),
    focusPct: 100,
    furnaceLevel: 0,
    furnaceSuccessPts: 0,
    sectHallLevel: 0,
    sectHallSuccessPts: 0,
    facilityKind: "portable",
    isSeatForge: false,
    kilnFeeLt: 0,
    fuelCutPct: null,
    critPct: null,
    hasForgeScarred: charView?.traits.some((t) => t.id.toLowerCase().includes("forge_scarred")) ?? false,
  };
}

/** Localized facility name for a `CrafterVenueQuoteDto.facility_kind` slug. */
export function formatFacilityLabel(kind: string, level: number, lang: UiLang): string {
  const lv = level > 0 ? uiText(lang, ` Lv.${level}`, ` C${level}`, ` ${level}级`) : "";
  switch (kind) {
    case "home_furnace":
      return uiText(lang, `Home Earth-Fire Furnace${lv}`, `Địa Hỏa Lò (Động Phủ)${lv}`, `洞府地火炉${lv}`);
    case "seat_kiln":
      return uiText(lang, "Great Kiln", "Đại Đan Lô", "宗门大丹炉");
    case "home_altar":
      return uiText(lang, `Home Talisman Altar${lv}`, `Phù Án (Động Phủ)${lv}`, `洞府符案${lv}`);
    case "sect_hall":
      return uiText(lang, `Sect Hall${lv}`, `Đường Tông Môn${lv}`, `宗门堂口${lv}`);
    default:
      return uiText(lang, "Portable Kit", "Bộ Đồ Nghề Di Động", "便携器具");
  }
}

/** Server-quoted numbers for one forge target. `null` means "not quoted". */
export interface ForgeQuote {
  /** 1-based tier shown and sent on the wire. */
  readonly displayTier: number;
  readonly zeroTier: number;
  readonly isNamed: boolean;
  readonly oddsPct: number | null;
  readonly unboundLt: number | null;
  readonly personalLt: number | null;
  readonly savingsLt: number | null;
  /** True when that mode's fuel is the reference quote scaled to this base's own value. */
  readonly unboundIsScaled: boolean;
  readonly personalIsScaled: boolean;
  readonly vMatReq: number | null;
  readonly minRarity: number | null;
  readonly minSkillLevel: number | null;
  readonly xpSuccess: number | null;
  readonly xpFail: number | null;
  readonly gradeCap: number | null;
  readonly gradeProbs: readonly number[] | null;
  readonly realmOk: boolean;
  readonly skillOk: boolean;
}

/** Base shape whose value the server's per-tier fuel quotes are computed for. */
export const REFERENCE_BASE_ID = "phi_kiem";

/** Scales fuel but not the flat Great Kiln fee, which is in the quote only if the purse covers it (`quote_gp_kiln_strict`). */
function scaleFuel(totalLt: number, ratio: number, feeLt = 0, balanceLt = totalLt): number {
  if (ratio === 1) return totalLt;
  const fee = feeLt > 0 && totalLt > feeLt && balanceLt >= totalLt ? feeLt : 0;
  return Math.max(1, Math.round((totalLt - fee) * ratio)) + fee;
}

/**
 * Resolves the server quote for a forge target.
 *
 * Tier quotes are issued for the reference base, and fuel is proportional to a base's own
 * value, so other bases scale it by `baseValueRatio` (exact to rounding). The recipe row's own
 * fee is preferred wherever it covers the selected tier and mode.
 */
export function resolveForgeQuote(params: {
  readonly recipe: RefiningRecipeDto | null;
  readonly selectedTier: number;
  readonly tierQuotes: readonly RefiningTierQuoteDto[];
  readonly baseValueRatio?: number | undefined;
  readonly kilnFeeLt?: number;
  readonly balanceLt?: number;
}): ForgeQuote {
  const { recipe } = params;
  const isNamed = recipe?.category.trim().toLowerCase() === "named_forge";
  const recipeTier = Math.max(1, Math.min(5, Math.trunc(recipe?.tier ?? 1)));
  const displayTier = isNamed ? recipeTier : Math.max(1, Math.min(5, Math.trunc(params.selectedTier) || recipeTier));
  const zeroTier = displayTier - 1;
  const own = recipe !== null && recipeTier === displayTier ? recipe : null;
  const base = { displayTier, zeroTier, isNamed };
  const quote = isNamed ? undefined : params.tierQuotes.find((q) => q.tier === zeroTier);
  if (quote === undefined) {
    const fee = own?.kiln_fee_lt ?? null;
    return {
      ...base,
      oddsPct: own !== null ? own.success_rate * 100 : null,
      unboundLt: isNamed ? null : fee,
      personalLt: isNamed ? fee : null,
      savingsLt: null,
      unboundIsScaled: false,
      personalIsScaled: false,
      vMatReq: own?.v_mat_req ?? null,
      minRarity: own?.min_rarity ?? null,
      minSkillLevel: own?.min_skill_level ?? null,
      xpSuccess: own?.xp_success ?? null,
      xpFail: own?.xp_fail ?? null,
      gradeCap: null,
      gradeProbs: null,
      realmOk: true,
      skillOk: true,
    };
  }
  const ratio = params.baseValueRatio !== undefined && params.baseValueRatio > 0 ? params.baseValueRatio : 1;
  const unboundLt = own !== null ? own.kiln_fee_lt : scaleFuel(quote.unbound_fuel_lt, ratio, params.kilnFeeLt, params.balanceLt);
  const personalLt = scaleFuel(quote.personal_fuel_lt, ratio, params.kilnFeeLt, params.balanceLt);
  return {
    ...base,
    oddsPct: quote.base_odds_pct,
    unboundLt,
    personalLt,
    savingsLt: Math.max(0, unboundLt - personalLt),
    unboundIsScaled: own === null && ratio !== 1,
    personalIsScaled: ratio !== 1,
    vMatReq: quote.v_mat_req,
    minRarity: quote.min_rarity,
    minSkillLevel: quote.min_skill_level,
    xpSuccess: quote.xp_success,
    xpFail: quote.xp_fail,
    gradeCap: quote.grade_cap,
    gradeProbs: quote.grade_probs,
    realmOk: quote.realm_ok,
    skillOk: quote.skill_ok,
  };
}

/** Fuel charged for the chosen mode; named artifacts are always forged Personal. */
export function forgeCostLt(quote: ForgeQuote, isBound: boolean): number | null {
  return quote.isNamed || isBound ? quote.personalLt : quote.unboundLt;
}

/**
 * True when the slots hold more value or rarity than the tier asks for. The server quotes
 * fuel at exactly the required materials and charges more for better ones, because they raise
 * the expected grade, so the quoted cost is then only a minimum. Named forges have a fixed cost.
 */
export function forgeCostIsMinimum(quote: ForgeQuote, units: readonly ItemCardDto[], rarityByTemplate?: ReadonlyMap<string, number>): boolean {
  if (quote.isNamed || quote.vMatReq === null) return false;
  const floor = quote.minRarity ?? 1;
  return units.reduce((sum, u) => sum + Math.max(0, u.value_lt), 0) > quote.vMatReq || units.some((u) => resolveMaterialRarity(u, rarityByTemplate) > floor);
}

/** Resolves a material's rarity the way the server does: item value, then template, then 1. */
export function resolveMaterialRarity(item: ItemCardDto, rarityByTemplate?: ReadonlyMap<string, number>): number {
  if (item.rarity > 0) return item.rarity;
  return rarityByTemplate?.get(item.template_id ?? item.id) ?? 1;
}

export interface SlottedMaterialSummary {
  readonly totalValueLt: number;
  /** Units below the tier's minimum rarity; the server refuses a custom forge with any. */
  readonly tooCommon: number;
}

/** Sums slotted material units (one array entry per unit) against a tier's rarity floor. */
export function summarizeSlottedMaterials(
  units: readonly ItemCardDto[],
  minRarity: number,
  rarityByTemplate?: ReadonlyMap<string, number>,
): SlottedMaterialSummary {
  let totalValueLt = 0;
  let tooCommon = 0;
  for (const unit of units) {
    if (resolveMaterialRarity(unit, rarityByTemplate) < minRarity) tooCommon += 1;
    else totalValueLt += Math.max(0, unit.value_lt);
  }
  return { totalValueLt, tooCommon };
}

/** First reason the server would refuse this forge, or `null` when the commit is valid. */
export function forgeBlockReason(params: {
  readonly recipe: RefiningRecipeDto | null;
  readonly quote: ForgeQuote;
  readonly slotted: SlottedMaterialSummary;
  readonly slottedCount: number;
  readonly costLt: number | null;
  readonly balanceLt: number;
  readonly canAutoFill: boolean;
  readonly lang: UiLang;
}): string | null {
  const { recipe, quote, slotted, lang } = params;
  if (recipe === null) return uiText(lang, "Select an artifact base to begin forging.", "Chọn một phôi pháp bảo để bắt đầu.", "请选择一种法宝器型。");
  if (!recipe.known) return uiText(lang, "Blueprint locked — learn the matching scroll first.", "Đồ phổ chưa mở — cần học quyển đồ phổ trước.", "图谱未解锁——请先学习对应图谱。");
  if (!quote.realmOk) return uiText(lang, `Your realm is too low to forge T${quote.zeroTier}.`, `Cảnh giới chưa đủ để rèn T${quote.zeroTier}.`, `境界不足，无法炼制 T${quote.zeroTier}。`);
  if (!quote.skillOk) {
    const need = Math.max(0, (quote.minSkillLevel ?? 1) - 1);
    return uiText(lang, `Needs Khí Đạo Lv.${need} or higher.`, `Cần Khí Đạo C${need} trở lên.`, `需器道 ${need} 级以上。`);
  }
  if (params.slottedCount === 0) {
    return params.canAutoFill
      ? uiText(lang, "Slot at least 1 structural material (or click Auto-Fill).", "Cần đặt ít nhất 1 nguyên liệu cấu trúc (hoặc nhấn Tự Chọn).", "请至少置入1件主材（或点击自动填材）。")
      : uiText(lang, "Acquire structural materials from Market or Exploration to forge.", "Hãy tìm nguyên liệu cấu trúc từ Phường Thị hoặc Thám Hiểm để khai lò.", "请先通过坊市或探索获取主材后再开炉。");
  }
  if (slotted.tooCommon > 0 && !quote.isNamed) {
    return uiText(lang, `Remove ${slotted.tooCommon} material(s) below rarity ${quote.minRarity}.`, `Gỡ ${slotted.tooCommon} nguyên liệu dưới phẩm ${quote.minRarity}.`, `请移除 ${slotted.tooCommon} 件低于 ${quote.minRarity} 阶的材料。`);
  }
  if (quote.vMatReq !== null && slotted.totalValueLt < quote.vMatReq) {
    const have = Math.floor(slotted.totalValueLt);
    return uiText(lang, `Materials are worth ${have} of the ${quote.vMatReq} LT required.`, `Nguyên liệu trị giá ${have} / ${quote.vMatReq} LT cần có.`, `材料价值 ${have} / 需 ${quote.vMatReq} 灵石。`);
  }
  if (params.costLt !== null && params.balanceLt < params.costLt) {
    const have = Math.floor(params.balanceLt);
    return uiText(lang, `Insufficient Spirit Stones (need ${params.costLt} LT, have ${have} LT).`, `Không đủ Linh Thạch (cần ${params.costLt} LT, có ${have} LT).`, `灵石不足（需 ${params.costLt} 灵石，当前 ${have} 灵石）。`);
  }
  return null;
}

/** Warning shown when this season has too little time left; not a hard block, since rollover may apply. */
export function seasonTimeWarning(focusPct: number, lang: UiLang, neededPct = 100): string | null {
  if (focusPct >= neededPct) return null;
  return uiText(
    lang,
    `Season time left: ${focusPct}% (this needs ${neededPct}%).`,
    `Thời gian mùa còn: ${focusPct}% (cần ${neededPct}%).`,
    `本季剩余时间 ${focusPct}%（需 ${neededPct}%）。`,
  );
}

export interface AutoFillPlan {
  /** Units to slot per item ID. */
  readonly counts: Readonly<Record<string, number>>;
  readonly totalValueLt: number;
  readonly meetsRequirement: boolean;
}

const FORGE_MATERIAL_KINDS: ReadonlySet<string> = new Set(["material", "ore", "beast_material", "special", "beast_core"]);

/** Picks the commonest, cheapest owned materials that satisfy a tier's rarity and value floor. */
export function planAutoFillMaterials(params: {
  readonly invItems: readonly ItemCardDto[];
  readonly minRarity: number;
  readonly vMatReq: number;
  readonly rarityByTemplate?: ReadonlyMap<string, number> | undefined;
}): AutoFillPlan {
  const usable = params.invItems
    .filter((it) =>
      FORGE_MATERIAL_KINDS.has(it.kind.trim().toLowerCase()) &&
      (it.template_id ?? it.id) !== "linh_thach_khoang" &&
      it.qty >= 1 && it.value_lt > 0 &&
      !it.bound && !it.equipped && !it.reserved && !it.consigned && !it.lost &&
      resolveMaterialRarity(it, params.rarityByTemplate) >= params.minRarity)
    .sort((a, b) =>
      resolveMaterialRarity(a, params.rarityByTemplate) - resolveMaterialRarity(b, params.rarityByTemplate) ||
      a.value_lt - b.value_lt ||
      a.id.localeCompare(b.id));
  const counts: Record<string, number> = {};
  let totalValueLt = 0;
  for (const it of usable) {
    if (totalValueLt >= params.vMatReq) break;
    const wanted = Math.ceil((params.vMatReq - totalValueLt) / it.value_lt);
    const take = Math.max(1, Math.min(Math.floor(it.qty), wanted));
    counts[it.id] = take;
    totalValueLt += take * it.value_lt;
  }
  return { counts, totalValueLt, meetsRequirement: totalValueLt >= params.vMatReq && totalValueLt > 0 };
}

export interface AffixBiasEntry {
  readonly key: string;
  readonly label: string;
  readonly multiplier: number;
  readonly source: "element" | "beast" | "special";
}

/** Computes sorted Affix Weight Bias pills (`stat: ×mult`) matching `crafting_refining.json`. */
export function computeAffixBiasWeights(params: {
  readonly selectedMaterials: readonly ItemCardDto[];
  readonly variantElem: string;
  readonly lang: UiLang;
}): readonly AffixBiasEntry[] {
  const counts = new Map<string, { score: number; source: "element" | "beast" | "special" }>();
  const bump = (key: string, weight: number, source: "element" | "beast" | "special"): void => {
    const prev = counts.get(key);
    counts.set(key, { score: (prev?.score ?? 1.0) + weight, source: prev?.source ?? source });
  };
  const elemShare = new Map<string, number>();
  let totalMat = 0;
  for (const it of params.selectedMaterials) {
    const qty = Math.max(1, Math.floor(it.qty || 1));
    totalMat += qty;
    const el = (it.element ?? "").trim().toLowerCase();
    if (el.length > 0) elemShare.set(el, (elemShare.get(el) ?? 0) + qty);
    const kind = it.kind.trim().toLowerCase();
    if (kind.includes("beast") || kind.includes("core")) {
      for (const k of F4_KIND_AFFIXES.beast ?? []) bump(k, 0.35, "beast");
    }
    if ((it.rarity ?? 1) >= 3) {
      for (const k of F4_KIND_AFFIXES.special ?? []) bump(k, 0.25, "special");
    }
  }
  const vElem = params.variantElem.trim().toLowerCase();
  if (vElem.length > 0) elemShare.set(vElem, (elemShare.get(vElem) ?? 0) + Math.max(1, totalMat));
  const denom = Math.max(1, totalMat + (vElem.length > 0 ? Math.max(1, totalMat) : 0));
  for (const [el, cnt] of elemShare.entries()) {
    const share = cnt / denom;
    if (share < 0.25) continue;
    const pool = F4_ELEMENT_AFFIXES[el] ?? [];
    for (const k of pool) {
      bump(k, share * 2.0, "element");
    }
  }
  const entries: AffixBiasEntry[] = [];
  for (const [key, info] of counts.entries()) {
    if (info.score <= 1.05) continue;
    const lbl = AFFIX_DISPLAY_LABELS[key];
    entries.push({
      key,
      label: lbl !== undefined ? uiText(params.lang, lbl.en, lbl.vi, lbl.zh) : key,
      multiplier: Math.round(info.score * 10) / 10,
      source: info.source,
    });
  }
  return entries.sort((a, b) => b.multiplier - a.multiplier || a.key.localeCompare(b.key)).slice(0, 8);
}

export interface ForgeConfirmCheck {
  readonly required: boolean;
  readonly focusCancel: boolean;
  readonly reasons: readonly string[];
  readonly totalCostLt: number;
}

/** Evaluates pre-commit forge confirmation reasons matching v1 `refining_window.gd:3916-3966`. */
export function evaluateForgeConfirmReasons(params: {
  readonly selectedMaterials: readonly ItemCardDto[];
  readonly minRarity: number;
  /** Quoted odds (`0..1`), or `null` when the server gave none. */
  readonly successRate: number | null;
  /** Slotted material value over the required value. */
  readonly rho: number;
  readonly isBoundMode: boolean;
  readonly isNamedBlueprint: boolean;
  readonly totalCostLt: number;
  readonly rarityByTemplate?: ReadonlyMap<string, number> | undefined;
  readonly lang: UiLang;
}): ForgeConfirmCheck {
  const reasons: string[] = [];
  const { minRarity } = params;
  if (params.successRate !== null && params.successRate < 0.75) {
    reasons.push(
      uiText(
        params.lang,
        `Cracked billet risk (~${Math.round((1 - params.successRate) * 100)}% failure chance).`,
        `Nguy cơ nứt phôi (~${Math.round((1 - params.successRate) * 100)}% thất bại).`,
        `坯体开裂风险（约 ${Math.round((1 - params.successRate) * 100)}% 失败）。`,
      ),
    );
  }
  const hasHighRarity = params.selectedMaterials.some((m) => resolveMaterialRarity(m, params.rarityByTemplate) > minRarity);
  if (hasHighRarity) {
    reasons.push(
      uiText(
        params.lang,
        `Uses material rarer than required (R${minRarity}).`,
        `Dùng nguyên liệu hiếm hơn yêu cầu (R${minRarity}).`,
        `使用了高于最低要求（R${minRarity}）的稀有材料。`,
      ),
    );
  }
  if (params.rho >= 2.0) {
    reasons.push(
      uiText(
        params.lang,
        `High over-investment (rho ${params.rho.toFixed(2)}x).`,
        `Đầu tư vượt mức cao (rho ${params.rho.toFixed(2)}x).`,
        `超额投入较高（rho ${params.rho.toFixed(2)}x）。`,
      ),
    );
  }
  if (params.isBoundMode) {
    reasons.push(
      uiText(
        params.lang,
        "Personal Soul-Imprint binds the crafted artifact to you (cannot be traded).",
        "Hồn Ấn Cá Nhân sẽ khóa pháp bảo (không thể giao dịch).",
        "个人魂印将绑定成器（不可交易）。",
      ),
    );
  } else if (params.isNamedBlueprint) {
    reasons.push(
      uiText(
        params.lang,
        "Named blueprint forge commits rare materials on ignition.",
        "Rèn danh bảo sẽ tiêu hao nguyên liệu quý khi khai lò.",
        "名器炼制开炉即消耗珍稀主材。",
      ),
    );
  }
  return {
    required: reasons.length > 0,
    focusCancel: (params.successRate !== null && params.successRate < 0.5) || hasHighRarity,
    reasons,
    totalCostLt: params.totalCostLt,
  };
}

/** Computes a before -> after stat diff summary for `RefiningItemsTab` upgrade preview. */
export function computeUpgradeDiffPreview(
  item: RefiningItemDto,
  recipes: readonly RefiningRecipeDto[],
): {
  readonly nextTierDisplay: number;
  readonly nextGradeDisplay: number;
  readonly gradeCapDisplay: number;
  readonly candidateArts: readonly string[];
} {
  const zeroTier = Math.max(0, Math.min(4, Math.trunc(item.tier)));
  const nextTier = Math.min(4, zeroTier + 1);
  const gradeCap = Math.min(4, zeroTier + 2);
  const nextGrade = Math.min(gradeCap, item.grade + 1);
  const candidateArts = recipes
    .filter((r) => r.category.trim().toLowerCase() !== "alchemy")
    .slice(0, 4)
    .map((r) => r.name);
  return {
    nextTierDisplay: nextTier,
    nextGradeDisplay: nextGrade,
    gradeCapDisplay: gradeCap,
    candidateArts,
  };
}
