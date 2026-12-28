/**
 * Trait artwork resolver (all 156 verified `assets/icons/traits/*.png` slugs),
 * Roman-numeral tier badge helper, and canonical `character_elements.json`
 * Variant Root catalog for Overview & Interact tabs.
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw checkmarks.
 */

import type { TraitRowDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { trChar } from "./character_helpers.js";

/** Exact disk-verified set of all 156 painted trait icons in `assets/icons/traits/`. */
export const VERIFIED_TRAIT_ICON_SET: ReadonlySet<string> = new Set(
  [
    "alchemist ambitious arbitrary array_bound arrogant battle_hardened beast_bonded beast_tamer blind bloodline_awakened body_tempered brave buddhist_path buried_in_seclusion calligrapher callous calm cautious chronicler clan_heir cold_detachment cold_toxin collector comely compassionate content cracked_dantian cruel deceitful demonic_path demon_seeded demon_tainted deviation_survivor devout diligent diplomat disgraced drinker drowns_in_wine dual_cultivator duelist duel_seeker dull_witted embittered enlightened faithless faith_found fickle fire_poison fire_tempered flawed_foundation forge_scarred forgiving formation_master formation_mind frail frail_frame frost_veined gambler gardener generous go_player greedy gregarious grieving grudge heart_demon_victor heaven_favoured herbalist hermit_taught hoarding hollow_souled homely honest humble humbled hunted hunter ill_starred impatient indulgent iron_boned just keen_soul lazy life_debt lingering_poison long_seclusion lovestruck loyal lucky maimed merchant merchant_child meridian_scar mortal_noble oath_bound obsessive_training old_wound paranoid patient peaceable perfect_foundation pilgrim pill_fed pill_master_tongue poet poison_proof pragmatic pure_hearted pure_root_devotee qin_player quick_minded rage_flares reborn_soul reclusive refiner renowned restless_heart scarred schemer scholar_family sect_raised servant_born shaken slow_witted soul_wound spirit_eyed steady_heart steward strategist street_orphan stubborn sturdy_frame sword_heart sworn_sibling talisman_maker teacher teacher_at_heart tea_master temperate temple_raised thin_soul thunder_struck tribulation_survivor trusting unlucky vengeance_vow vengeful village_born wanderer waning_years warlike war_orphan wild_raised wise_born wrathful",
  ]
    .join(" ")
    .split(" "),
);

const ROMAN_NUMERALS: readonly string[] = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"];

/** Formats a positive integer tier as Roman numeral (`"I"`, `"II"`, `"III"`, ...). */
export function formatTraitTierRoman(tier: number): string {
  const n = Math.trunc(tier);
  if (n <= 0) return "";
  return ROMAN_NUMERALS[n] ?? String(n);
}

/** Resolves a trait's 1-based tier (0 when untiered) from optional `tier` field or id/name suffix. */
export function resolveTraitTier(trait: TraitRowDto & { readonly tier?: number | null }): number {
  if (typeof trait.tier === "number" && Number.isFinite(trait.tier) && trait.tier > 0) {
    return Math.trunc(trait.tier);
  }
  const idMatch = /(?:_|t)(\d+)$/i.exec(trait.id.trim());
  if (idMatch !== null) {
    const parsed = Number.parseInt(idMatch[1] ?? "0", 10);
    if (parsed >= 1 && parsed <= 9) return parsed;
  }
  const romanMatch = /\b(I|II|III|IV|V)\b$/.exec(trait.name.trim());
  if (romanMatch !== null) {
    const idx = ROMAN_NUMERALS.indexOf(romanMatch[1] ?? "");
    if (idx > 0) return idx;
  }
  return 0;
}

/** Resolves a verified `/assets/icons/traits/<slug>.png` icon URL or falls back to `badge_star_dao.png`. */
export function resolveTraitIconUrl(traitId: string): string {
  const base = traitId
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_]+/g, "_")
    .replace(/^_+|_+$/g, "");
  if (VERIFIED_TRAIT_ICON_SET.has(base)) {
    return `/assets/icons/traits/${base}.png`;
  }
  const stripped = base.replace(/_(?:[1-5]|i|ii|iii|iv|v)$/, "");
  if (VERIFIED_TRAIT_ICON_SET.has(stripped)) {
    return `/assets/icons/traits/${stripped}.png`;
  }
  return "/assets/icons/ui/badge_star_dao.png";
}

export interface VariantRootMeta {
  readonly id: string;
  readonly enName: string;
  readonly viName: string;
  readonly zhName: string;
  readonly origin: "innate" | "convergence" | "transmutation";
  readonly requires: readonly string[];
  readonly descEn: string;
  readonly descVi: string;
  readonly descZh: string;
  readonly effects: readonly { readonly statLabelEn: string; readonly statLabelVi: string; readonly statLabelZh: string; readonly perPurity: number; readonly unit: string }[];
}

/** Authoritative 8 variant spiritual roots matching `assets/data/character_elements.json`. */
export const VARIANT_ROOT_CATALOG: Readonly<Record<string, VariantRootMeta>> = {
  phong: {
    id: "phong",
    enName: "Wind",
    viName: "Phong",
    zhName: "风",
    origin: "innate",
    requires: [],
    descEn: "Travel: the road shortens under your feet.",
    descVi: "Hành tẩu: đường xa thu ngắn dưới bước chân.",
    descZh: "遁速：缩地成寸，千里一瞬。",
    effects: [{ statLabelEn: "Travel Speed", statLabelVi: "Tốc độ hành trình", statLabelZh: "赶路速度", perPurity: 1.0, unit: "%" }],
  },
  huyet: {
    id: "huyet",
    enName: "Blood",
    viName: "Huyết",
    zhName: "血",
    origin: "innate",
    requires: [],
    descEn: "Vitality: blood that refuses to run out.",
    descVi: "Sinh cơ: khí huyết cuồn cuộn khó cạn.",
    descZh: "气血：生机绵长，血脉不竭。",
    effects: [{ statLabelEn: "Max Health", statLabelVi: "Khí huyết tối đa", statLabelZh: "气血上限", perPurity: 0.25, unit: "%" }],
  },
  hu_khong: {
    id: "hu_khong",
    enName: "Void",
    viName: "Hư Không",
    zhName: "虚空",
    origin: "innate",
    requires: [],
    descEn: "Secret realms and fortunate encounters find you.",
    descVi: "Bí cảnh và cơ duyên tự tìm đến cửa.",
    descZh: "机缘：秘境奇遇常伴左右。",
    effects: [{ statLabelEn: "Encounter Chance", statLabelVi: "Cơ duyên", statLabelZh: "奇遇概率", perPurity: 1.0, unit: "%" }],
  },
  loi: {
    id: "loi",
    enName: "Thunder",
    viName: "Lôi",
    zhName: "雷",
    origin: "convergence",
    requires: ["hoa", "kim"],
    descEn: "Offense: Fire and Metal strike as one.",
    descVi: "Công phạt: Hỏa và Kim hợp nhất thành thiên lôi.",
    descZh: "攻伐：火金交汇，雷霆万钧。",
    effects: [{ statLabelEn: "Attack Power", statLabelVi: "Công kích", statLabelZh: "攻击力", perPurity: 0.3, unit: "%" }],
  },
  am: {
    id: "am",
    enName: "Darkness",
    viName: "Ám",
    zhName: "暗",
    origin: "convergence",
    requires: ["tho", "thuy"],
    descEn: "Stealth and ambush: Earth and Water hide you.",
    descVi: "Ẩn nấp & phục kích: Thổ Thủy che giấu tung tích.",
    descZh: "潜行：土水相融，隐匿伏杀。",
    effects: [{ statLabelEn: "Stealth", statLabelVi: "Ẩn thân", statLabelZh: "潜行", perPurity: 0.2, unit: "" }],
  },
  hon_don: {
    id: "hon_don",
    enName: "Primordial Chaos",
    viName: "Hỗn Độn",
    zhName: "混沌",
    origin: "convergence",
    requires: ["moc", "hoa", "tho", "kim", "thuy"],
    descEn: "Cultivation and breakthrough: all five return to one.",
    descVi: "Tu luyện & đột phá: ngũ hành quy nhất.",
    descZh: "修炼与突破：五行归一，演化混沌。",
    effects: [
      { statLabelEn: "Cultivation Speed", statLabelVi: "Tốc độ tu luyện", statLabelZh: "修炼速度", perPurity: 0.2, unit: "%" },
      { statLabelEn: "Breakthrough Chance", statLabelVi: "Tỷ lệ đột phá", statLabelZh: "突破成功率", perPurity: 0.06, unit: " pp" },
      { statLabelEn: "Attack Power", statLabelVi: "Công kích", statLabelZh: "攻击力", perPurity: 0.3, unit: "%" },
    ],
  },
  quang: {
    id: "quang",
    enName: "Light",
    viName: "Quang",
    zhName: "光",
    origin: "transmutation",
    requires: ["hoa"],
    descEn: "Heart-demon ward: Fire purified to Light.",
    descVi: "Kháng tâm ma: Hỏa tinh luyện hóa Quang minh.",
    descZh: "抗心魔：纯火化光，照破虚妄。",
    effects: [{ statLabelEn: "Heart Demon Resist", statLabelVi: "Kháng Tâm ma", statLabelZh: "心魔抗性", perPurity: 0.2, unit: "%" }],
  },
  bang: {
    id: "bang",
    enName: "Ice",
    viName: "Băng",
    zhName: "冰",
    origin: "transmutation",
    requires: ["thuy"],
    descEn: "Pill-toxicity resistance: Water purified to Ice.",
    descVi: "Kháng đan độc: Thủy tinh luyện hóa Huyền Băng.",
    descZh: "抗丹毒：纯水化冰，清涤药毒。",
    effects: [{ statLabelEn: "Pill Toxicity Resist", statLabelVi: "Kháng Đan độc", statLabelZh: "丹毒抗性", perPurity: 0.18, unit: "%" }],
  },
};

export function localizeVariantOrigin(origin: VariantRootMeta["origin"], lang: UiLang): string {
  if (origin === "innate") return trChar(lang, "Innate", "Tiên thiên", "先天");
  if (origin === "convergence") return trChar(lang, "Convergence", "Hợp lưu", "五行交汇");
  return trChar(lang, "Transmutation", "Biến hóa", "纯化蜕变");
}
