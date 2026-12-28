/**
 * Pure zero-JSX preview & outcome computation helpers for Artifact Refining & Alchemy.
 *
 * Mirrors canonical constants in `assets/data/crafting_refining.json`:
 * - Grade odds (`Hạ / Trung / Thượng / Cực / Tuyệt`), `grade_cap`, `Khí Vận` crit (`+1 rank`)
 * - Affix bias multipliers (`f4_element_affixes`, `f4_kind_affixes`, `affix_bias_k`)
 * - Itemized fuel breakdown (`hoa_fuel_cut_per_purity`, `furnace_fuel_cut_per_level`, burn vs fee)
 * - Pre-commit Forge confirmation reasons (cracked billet risk, high rarity, high rho, personal bind)
 * - R6 outcome parsing from command replies + view deltas
 */

import type { CharacterView, ItemCardDto, RefiningItemDto, RefiningRecipeDto } from "@ttd/bridge-types";
import type { UiLang, WindowCommandResult } from "../../components/index.js";
import { uiText } from "../../components/panel_styles.js";
import {
  TIER_DIFFICULTIES,
  TIER_FUEL_RATES,
  TIER_V_MAT_TARGETS,
} from "./refining_logic.js";

/** Canonical 5-grade names matching v1 `refining_window.gd` (`Hạ` .. `Tuyệt`). */
export const GRADE_LABELS: ReadonlyArray<{
  readonly idx: number;
  readonly vi: string;
  readonly en: string;
  readonly zh: string;
  readonly barColorVar: string;
  readonly textColorVar: string;
}> = [
  { idx: 0, vi: "Hạ Phẩm", en: "Hạ (Low)", zh: "下品", barColorVar: "var(--ttd-rarity-bar-0)", textColorVar: "var(--ttd-rarity-0)" },
  { idx: 1, vi: "Trung Phẩm", en: "Trung (Mid)", zh: "中品", barColorVar: "var(--ttd-rarity-bar-1)", textColorVar: "var(--ttd-rarity-1)" },
  { idx: 2, vi: "Thượng Phẩm", en: "Thượng (High)", zh: "上品", barColorVar: "var(--ttd-rarity-bar-2)", textColorVar: "var(--ttd-rarity-2)" },
  { idx: 3, vi: "Cực Phẩm", en: "Cực (Peak)", zh: "极品", barColorVar: "var(--ttd-rarity-bar-3)", textColorVar: "var(--ttd-rarity-3)" },
  { idx: 4, vi: "Tuyệt Phẩm", en: "Tuyệt (Peerless)", zh: "绝品", barColorVar: "var(--ttd-rarity-bar-4)", textColorVar: "var(--ttd-rarity-4)" },
];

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

const AFFIX_DISPLAY_LABELS: Readonly<Record<string, { readonly en: string; readonly vi: string; readonly zh: string }>> = {
  liet: { en: "Fierce (ATK)", vi: "Liệt (Công)", zh: "烈（攻）" },
  thiet_bich: { en: "Iron Wall (DEF)", vi: "Thiết Bích (Thủ)", zh: "铁壁（防）" },
  chi_mang: { en: "Crit Strike", vi: "Chí Mạng", zh: "暴击" },
  pha_sat: { en: "Slaying Break", vi: "Phá Sát", zh: "破煞" },
  xuyen_giap: { en: "Armor Pierce", vi: "Xuyên Giáp", zh: "穿甲" },
  kim_than: { en: "Golden Body", vi: "Kim Thân", zh: "金身" },
  linh: { en: "Spirit Surge", vi: "Linh", zh: "灵" },
  cuong_cong: { en: "Heavy Strike", vi: "Cường Công", zh: "强攻" },
  pha_khang: { en: "Resist Break", vi: "Phá Kháng", zh: "破抗" },
  tich_the: { en: "Momentum", vi: "Tích Thế", zh: "积势" },
  kien: { en: "Stalwart", vi: "Kiên", zh: "坚" },
  tinh_tam: { en: "Calm Mind", vi: "Tĩnh Tâm", zh: "静心" },
  hoi_linh: { en: "Qi Recovery", vi: "Hồi Linh", zh: "回灵" },
  ho_the: { en: "Body Ward", vi: "Hộ Thể", zh: "护体" },
  an_hon: { en: "Soul Guard", vi: "An Hồn", zh: "安魂" },
  ho_than: { en: "Ward Shield", vi: "Hộ Thân", zh: "护身" },
  tu_khi: { en: "Gather Qi", vi: "Tụ Khí", zh: "聚气" },
  duong_sinh: { en: "Nourish Life", vi: "Dưỡng Sinh", zh: "养生" },
  hoi_huyet: { en: "HP Regen", vi: "Hồi Huyết", zh: "回血" },
  truong_ton: { en: "Longevity", vi: "Trường Tồn", zh: "长存" },
  tat_phat: { en: "Swift Strike", vi: "Tất Phát", zh: "疾发" },
  ngu_thu: { en: "Beast Command", vi: "Ngự Thú", zh: "御兽" },
  phuc_duyen: { en: "Karma Luck", vi: "Phúc Duyên", zh: "福缘" },
};

export interface CrafterStatsSnapshot {
  readonly skillLevel: number;
  readonly skillMaxLevel: number;
  readonly skillXp: number;
  readonly skillNextXp: number;
  readonly metalPurity: number;
  readonly firePurity: number;
  readonly waterPurity: number;
  readonly soul: number;
  readonly khiVan: number;
  readonly focusPct: number;
  readonly furnaceLevel: number;
  readonly facilityLabel: string;
  readonly isSeatForge: boolean;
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

/** Derives crafter status bar readouts from `CharacterView` with honest defaults when fields are absent from DTO. */
export function deriveCrafterSnapshot(
  charView: CharacterView | null | undefined,
  opts?: { readonly facilityOverride?: string; readonly furnaceLevel?: number; readonly skillKey?: "luyen_khi" | "phu_luc" },
): CrafterStatsSnapshot {
  const skillKey = opts?.skillKey ?? "luyen_khi";
  const rawSkill = readCharacterStat(charView, [skillKey, `${skillKey}_level`, skillKey === "luyen_khi" ? "refining_level" : "talisman_level"], 0);
  const skillLevel = Math.max(0, Math.min(9, Math.floor(rawSkill)));
  const skillXp = Math.max(0, Math.round(readCharacterStat(charView, [`${skillKey}_xp`], 0)));
  const metalPurity = Math.max(0, Math.round(readCharacterStat(charView, ["kim_purity", "el_kim_purity", "metal_purity"], 25)));
  const firePurity = Math.max(0, Math.round(readCharacterStat(charView, ["hoa_purity", "el_hoa_purity", "fire_purity"], 20)));
  const waterPurity = Math.max(0, Math.round(readCharacterStat(charView, ["thuy_purity", "el_thuy_purity", "water_purity"], 20)));
  const soul = Math.max(0, Math.round(readCharacterStat(charView, ["than_hon", "soul", "divine_sense"], 50)));
  const khiVan = Math.max(0, Math.round(readCharacterStat(charView, ["khi_van", "luck", "fortune"], 50)));
  const focusPct = Math.max(10, Math.min(150, Math.round(readCharacterStat(charView, ["focus_yield_pct", "cult_focus_pct"], 100))));
  const hasForgeScarred = charView?.traits.some((t) => t.id.toLowerCase().includes("forge_scarred")) ?? false;
  const isSeatForge = charView?.sect_id !== null && charView?.sect_id !== undefined;
  const furnaceLevel = opts?.furnaceLevel ?? (isSeatForge ? 1 : 0);
  const facilityLabel = opts?.facilityOverride
    ?? (furnaceLevel > 0 ? "Home Earth-Fire Furnace" : "Portable Furnace");
  return {
    skillLevel,
    skillMaxLevel: 9,
    skillXp,
    skillNextXp: 100,
    metalPurity,
    firePurity,
    waterPurity,
    soul,
    khiVan,
    focusPct,
    furnaceLevel,
    facilityLabel,
    isSeatForge,
    hasForgeScarred,
  };
}

export interface GradeOddsResult {
  readonly probs: readonly [number, number, number, number, number];
  readonly gradeCap: number;
  readonly pCritPct: number;
  readonly rho: number;
}

/**
 * Computes live 5-segment grade odds matching `crafting_refining.json` (`grade_mod_k`,
 * `rho_grade_k`, `rarity_heat_k`, `furnace_grade_heat`, `crit_per_khi_van`, `crit_cap`).
 */
export function computeRefiningGradeOdds(params: {
  readonly zeroBasedTier: number;
  readonly skillLevel: number;
  readonly hoaPurity: number;
  readonly furnaceLevel: number;
  readonly khiVan: number;
  readonly slottedMatValueLt: number;
  readonly avgMatRarity: number;
  readonly hasForgeScarred: boolean;
}): GradeOddsResult {
  const tierIdx = Math.max(0, Math.min(4, Math.trunc(params.zeroBasedTier)));
  const vReq = Math.max(1, TIER_V_MAT_TARGETS[tierIdx] ?? 30);
  const rho = params.slottedMatValueLt > 0 ? params.slottedMatValueLt / vReq : 1.0;
  const minRarity = Math.max(1, Math.min(4, tierIdx + 1));
  const rawCap = Math.min(4, Math.floor(params.skillLevel / 2) + (rho >= 1.5 ? 1 : 0));
  const gradeCap = Math.max(0, Math.min(4, rawCap + (tierIdx >= 2 ? 1 : 0)));
  const heat =
    0.8 +
    Math.min(1.8, params.skillLevel * 0.14) +
    Math.max(-0.4, (rho - 1.0) * 0.65) +
    Math.max(0, params.avgMatRarity - minRarity) * 0.25 +
    params.furnaceLevel * 0.08 +
    params.hoaPurity * 0.008 -
    (params.hasForgeScarred ? 0.35 : 0);

  const weights = [0, 0, 0, 0, 0];
  for (let i = 0; i <= gradeCap; i += 1) {
    const dist = Math.abs(i - heat);
    weights[i] = Math.exp(-dist * dist * 0.9);
  }
  if (params.hasForgeScarred) weights[0] = (weights[0] ?? 0) * 1.45;
  const sum = weights.reduce((acc, v) => acc + v, 0) || 1;
  const probs: [number, number, number, number, number] = [
    (weights[0] ?? 0) / sum,
    (weights[1] ?? 0) / sum,
    (weights[2] ?? 0) / sum,
    (weights[3] ?? 0) / sum,
    (weights[4] ?? 0) / sum,
  ];
  const pCrit = Math.min(0.5, Math.max(0.015, params.khiVan * 0.0015));
  return { probs, gradeCap, pCritPct: pCrit * 100, rho };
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

export interface ItemizedFuelBreakdown {
  readonly fireCutPct: number;
  readonly burnFeeLt: number;
  readonly commissionFeeLt: number;
  readonly payeeLabel: string;
  readonly totalFeeLt: number;
  readonly balanceAfterLt: number;
  readonly unboundFeeLt: number;
  readonly personalFeeLt: number;
  readonly personalSavingsLt: number;
  readonly xpSuccess: number;
  readonly xpFail: number;
}

/** Computes itemized fuel, Fire-root cut %, post-craft balance, forge mode savings, and XP preview. */
export function computeItemizedFuelBreakdown(params: {
  readonly zeroBasedTier: number;
  readonly baseKilnFeeLt: number;
  readonly playerBalance: number;
  readonly hoaPurity: number;
  readonly furnaceLevel: number;
  readonly isBoundMode: boolean;
  readonly isNamedBlueprint: boolean;
  readonly isCommission?: boolean;
}): ItemizedFuelBreakdown {
  const tierIdx = Math.max(0, Math.min(4, Math.trunc(params.zeroBasedTier)));
  const rawCut = params.hoaPurity * 0.003 + params.furnaceLevel * 0.03;
  const fireCutFrac = Math.min(0.4, (rawCut / (rawCut + 0.3)) * 0.4);
  const fireCutPct = Math.round(fireCutFrac * 1000) / 10;
  const vReq = TIER_V_MAT_TARGETS[tierIdx] ?? 30;
  const tierFuelRate = TIER_FUEL_RATES[tierIdx] ?? 0.58;
  const namedMult = params.isNamedBlueprint ? 1.35 : 1.0;
  const unboundRaw = params.baseKilnFeeLt > 0
    ? params.baseKilnFeeLt
    : Math.max(1, Math.round(vReq * tierFuelRate * namedMult * (1 - fireCutFrac)));
  const unboundFeeLt = Math.max(1, Math.round(unboundRaw));
  const personalFeeLt = Math.max(1, Math.round(unboundFeeLt * 0.78));
  const activeFee = params.isBoundMode ? personalFeeLt : unboundFeeLt;
  const commissionFeeLt = params.isCommission ? Math.round(activeFee * 0.5) : 0;
  const burnFeeLt = activeFee;
  const totalFeeLt = burnFeeLt + commissionFeeLt;
  const xpBaseTable = [40, 80, 140, 220, 320];
  const baseXp = Math.round((xpBaseTable[tierIdx] ?? 40) * (params.isNamedBlueprint ? 1.5 : 1.0));
  return {
    fireCutPct,
    burnFeeLt,
    commissionFeeLt,
    payeeLabel: params.isCommission ? "Sect Kiln" : "burn_craft",
    totalFeeLt,
    balanceAfterLt: Math.floor(params.playerBalance) - totalFeeLt,
    unboundFeeLt,
    personalFeeLt,
    personalSavingsLt: Math.max(0, unboundFeeLt - personalFeeLt),
    xpSuccess: params.isCommission ? 0 : baseXp,
    xpFail: params.isCommission ? 0 : Math.round(baseXp * 0.5),
  };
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
  readonly zeroBasedTier: number;
  readonly successRate: number;
  readonly rho: number;
  readonly isBoundMode: boolean;
  readonly isNamedBlueprint: boolean;
  readonly totalCostLt: number;
  readonly lang: UiLang;
}): ForgeConfirmCheck {
  const reasons: string[] = [];
  const minRarity = Math.max(1, Math.min(4, Math.trunc(params.zeroBasedTier) + 1));
  if (params.successRate < 0.75) {
    reasons.push(
      uiText(
        params.lang,
        `Cracked billet risk (~${Math.round((1 - params.successRate) * 100)}% failure chance).`,
        `Nguy cơ nứt phôi (~${Math.round((1 - params.successRate) * 100)}% thất bại).`,
        `坯体开裂风险（约 ${Math.round((1 - params.successRate) * 100)}% 失败）。`,
      ),
    );
  }
  const hasHighRarity = params.selectedMaterials.some((m) => (m.rarity ?? 1) > minRarity);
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
    focusCancel: params.successRate < 0.5 || hasHighRarity,
    reasons,
    totalCostLt: params.totalCostLt,
  };
}

export type RefiningOutcomeKind = "success" | "crit" | "safe_fail" | "cracked_billet" | "natal_attuned";

export interface RefiningOutcomePayload {
  readonly outcome: RefiningOutcomeKind;
  readonly isNatal?: boolean;
  readonly itemName: string;
  readonly tierLabel: string;
  readonly rolledStats: readonly string[];
  readonly oddsPct: number;
  readonly fuelBurnedLt: number;
  readonly commissionFeeLt: number;
  readonly xpGained: number;
  readonly leveledUp: boolean;
  readonly oldLevel: number;
  readonly newLevel: number;
  readonly message: string;
}

/** Builds an R6 Outcome Overlay payload from a command result and active forge preview context. */
export function buildRefiningOutcomePayload(params: {
  readonly result: WindowCommandResult;
  readonly itemName: string;
  readonly tierLabel: string;
  readonly oddsPct: number;
  readonly fuelBurnedLt: number;
  readonly commissionFeeLt?: number;
  readonly xpSuccess: number;
  readonly xpFail: number;
  readonly isNatal?: boolean;
  readonly oldLevel: number;
  readonly newLevel: number;
  readonly rolledStats?: readonly string[];
}): RefiningOutcomePayload {
  const msg = params.result.message || "";
  const lower = msg.toLowerCase();
  let outcome: RefiningOutcomeKind = "success";
  if (params.isNatal) {
    outcome = "natal_attuned";
  } else if (!params.result.ok) {
    outcome = lower.includes("safe") || lower.includes("intact") ? "safe_fail" : "cracked_billet";
  } else if (lower.includes("crit") || lower.includes("tuyệt") || lower.includes("khi van") || lower.includes("masterwork")) {
    outcome = "crit";
  }
  const xpGained = params.isNatal ? 0 : params.result.ok ? params.xpSuccess : params.xpFail;
  return {
    outcome,
    itemName: params.itemName,
    tierLabel: params.tierLabel,
    rolledStats: params.rolledStats ?? [],
    oddsPct: params.oddsPct,
    fuelBurnedLt: params.fuelBurnedLt,
    commissionFeeLt: params.commissionFeeLt ?? 0,
    xpGained,
    leveledUp: !params.isNatal && params.newLevel > params.oldLevel,
    oldLevel: params.oldLevel,
    newLevel: params.newLevel,
    message: msg,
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
  readonly difficulty: number;
} {
  const zeroTier = Math.max(0, Math.min(4, Math.trunc(item.tier)));
  const nextTier = Math.min(4, zeroTier + 1);
  const gradeCap = Math.min(4, zeroTier + 2);
  const nextGrade = Math.min(gradeCap, item.grade + 1);
  const difficulty = TIER_DIFFICULTIES[zeroTier] ?? 40;
  const candidateArts = recipes
    .filter((r) => r.category.trim().toLowerCase() !== "alchemy")
    .slice(0, 4)
    .map((r) => r.name);
  return {
    nextTierDisplay: nextTier,
    nextGradeDisplay: nextGrade,
    gradeCapDisplay: gradeCap,
    candidateArts,
    difficulty,
  };
}
