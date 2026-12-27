/**
 * Shared warm-parchment helpers, verified v1 painted icon maps, v1 ladder curve
 * math (from `cultivation_realms.json`), and localized formatters for the Character Window.
 *
 * Strictly zero raw `#hex` literals — references CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { humanizeSlug, type UiLang } from "../../components/panel_styles.js";
import { getWindowL10n, navigateToWindow } from "../../components/window_runtime.js";
import { resolveTieIcon } from "../../components/asset_resolvers.js";

export type CharacterTabId = "overview" | "biography" | "combat" | "equipment" | "fate" | "interact";

/** Normalizes a character route section token (including v1 `"fight"` -> `"combat"` alias). */
export function resolveCharacterTab(section: string | undefined): CharacterTabId | null {
  if (section === undefined) return null;
  const norm = section.trim().toLowerCase();
  if (norm === "fight") return "combat";
  return norm === "overview" || norm === "biography" || norm === "combat" || norm === "equipment" || norm === "fate" || norm === "interact"
    ? norm
    : null;
}

export interface CharacterTabSpec {
  readonly id: CharacterTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}

/** Canonical v1 Character tab strip (`interact` is hidden on the player's own sheet). */
export const CHARACTER_TABS: readonly CharacterTabSpec[] = [
  { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", icon: "/assets/icons/ui/win_character.png" },
  { id: "biography", en: "Biography", vi: "Tiểu sử", zh: "生平", icon: "/assets/icons/ui/badge_biography_scroll.png" },
  { id: "combat", en: "Combat", vi: "Chiến đấu", zh: "斗法", icon: "/assets/icons/ui/badge_combat_jian.png" },
  { id: "equipment", en: "Equipment", vi: "Trang bị", zh: "装备", icon: "/assets/icons/ui/win_inventory.png" },
  { id: "fate", en: "Fate & life", vi: "Mệnh & thọ", zh: "命数与寿元", icon: "/assets/icons/ui/badge_star_dao.png" },
  { id: "interact", en: "Interact", vi: "Tương tác", zh: "交互", icon: "/assets/icons/ui/bubble_people.png" },
];

export interface TalentSpec {
  readonly key: string;
  readonly viLabel: string;
  readonly enLabel: string;
  readonly zhLabel: string;
  readonly glossEn: string;
  readonly icon: string;
}

/** The 6 Thiên Phú tiles in v1's exact 2×3 column order. */
export const TALENT_SPECS: readonly TalentSpec[] = [
  { key: "ngo_tinh", viLabel: "Ngộ tính", enLabel: "Ngộ tính", zhLabel: "悟性", glossEn: "Comprehension", icon: "/assets/icons/ui/tp_ngo_tinh.png" },
  { key: "can_cot", viLabel: "Căn cốt", enLabel: "Căn cốt", zhLabel: "根骨", glossEn: "Physique", icon: "/assets/icons/ui/tp_can_cot.png" },
  { key: "than_hon", viLabel: "Thần hồn", enLabel: "Thần hồn", zhLabel: "神魂", glossEn: "Soul Strength", icon: "/assets/icons/ui/tp_than_hon.png" },
  { key: "khi_van", viLabel: "Khí vận", enLabel: "Khí vận", zhLabel: "气运", glossEn: "Fortune", icon: "/assets/icons/ui/tp_khi_van.png" },
  { key: "dao_tam", viLabel: "Đạo tâm", enLabel: "Đạo tâm", zhLabel: "道心", glossEn: "Dao Heart", icon: "/assets/icons/ui/tp_dao_tam.png" },
  { key: "mi_luc", viLabel: "Mị lực", enLabel: "Mị lực", zhLabel: "魅力", glossEn: "Presence", icon: "/assets/icons/ui/tp_mi_luc.png" },
];

export interface ElementRootSpec {
  readonly key: string;
  readonly label: string;
  readonly zhLabel: string;
  readonly enHint: string;
  readonly barColorVar: string;
  readonly icon: string;
}

/** Five classical Spirit Root (Linh Căn) bars in v1's exact vertical order and muted gauge hues. */
export const ELEMENT_ROOT_SPECS: readonly ElementRootSpec[] = [
  { key: "moc", label: "Mộc", zhLabel: "木", enHint: "Wood", barColorVar: "var(--ttd-el-moc-gauge)", icon: "/assets/icons/symbols/elem_moc.png" },
  { key: "hoa", label: "Hỏa", zhLabel: "火", enHint: "Fire", barColorVar: "var(--ttd-el-hoa-gauge)", icon: "/assets/icons/symbols/elem_hoa.png" },
  { key: "tho", label: "Thổ", zhLabel: "土", enHint: "Earth", barColorVar: "var(--ttd-el-tho-gauge)", icon: "/assets/icons/symbols/elem_tho.png" },
  { key: "kim", label: "Kim", zhLabel: "金", enHint: "Metal", barColorVar: "var(--ttd-el-kim-gauge)", icon: "/assets/icons/symbols/elem_kim.png" },
  { key: "thuy", label: "Thủy", zhLabel: "水", enHint: "Water", barColorVar: "var(--ttd-el-thuy-gauge)", icon: "/assets/icons/symbols/elem_thuy.png" },
];

export const VITAL_ICON_URLS: Readonly<Record<string, string>> = {
  health: "/assets/icons/symbols/sym_hp.png",
  linh_luc: "/assets/icons/symbols/sym_qi.png",
  than_thuc: "/assets/icons/symbols/sym_than_thuc.png",
  vitality: "/assets/icons/hud/res_lifespan.png",
  dan_doc: "/assets/icons/symbols/sym_dan_doc.png",
  tam_ma: "/assets/icons/symbols/sym_heart_demon.png",
};

const REALM_ICON_URLS: readonly string[] = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
];

/** Default shipped realm longevity caps (`cultivation_realms.json`). */
export const REALM_LONGEVITY_CAPS: readonly number[] = [120, 200, 500, 1000, 2000];

/** Realm curve record read directly from `/assets/data/cultivation_realms.json`. */
export interface RealmLadderSpec {
  readonly id: string;
  readonly levels: readonly [number, number];
  readonly climb_total: number;
  readonly climb_growth: number;
  readonly base_rate: number;
  readonly lifespan?: number;
}

let cachedRealmSpecs: readonly RealmLadderSpec[] | null = null;
let realmSpecsPromise: Promise<readonly RealmLadderSpec[]> | null = null;

/** Loads and caches the shipped cultivation realm ladder definitions once per session. */
export function loadRealmLadderSpecs(): Promise<readonly RealmLadderSpec[]> {
  if (cachedRealmSpecs !== null) return Promise.resolve(cachedRealmSpecs);
  if (realmSpecsPromise !== null) return realmSpecsPromise;
  realmSpecsPromise = fetch("/assets/data/cultivation_realms.json")
    .then(async (res) => {
      if (!res.ok) {
        realmSpecsPromise = null;
        return [];
      }
      const json = (await res.json()) as { realms?: unknown };
      if (!Array.isArray(json.realms)) {
        realmSpecsPromise = null;
        return [];
      }
      const parsed: RealmLadderSpec[] = [];
      for (const item of json.realms) {
        if (typeof item !== "object" || item === null) continue;
        const r = item as Record<string, unknown>;
        const lv = Array.isArray(r["levels"]) ? r["levels"] : [1, 10];
        parsed.push({
          id: typeof r["id"] === "string" ? r["id"] : "",
          levels: [Number(lv[0] ?? 1), Number(lv[1] ?? 10)],
          climb_total: Number(r["climb_total"] ?? 0),
          climb_growth: Number(r["climb_growth"] ?? 1),
          base_rate: Number(r["base_rate"] ?? 0),
          lifespan: Number(r["lifespan"] ?? REALM_LONGEVITY_CAPS[parsed.length] ?? 0),
        });
      }
      cachedRealmSpecs = parsed;
      return parsed;
    })
    .catch(() => {
      realmSpecsPromise = null;
      return [];
    });
  return realmSpecsPromise;
}

export function getCachedRealmLadderSpecs(): readonly RealmLadderSpec[] | null {
  return cachedRealmSpecs;
}

/** Returns the authoritative longevity cap (years) for realm index `0..=4`. */
export function getRealmLongevityCap(specs: readonly RealmLadderSpec[] | null, realmIndex: number): number {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  const fromSpec = specs?.[idx]?.lifespan;
  if (typeof fromSpec === "number" && Number.isFinite(fromSpec) && fromSpec > 0) return Math.round(fromSpec);
  return REALM_LONGEVITY_CAPS[idx] ?? 120;
}

/**
 * Exact v1 `ladder.gd` `level_cost()` curve computed from shipped `cultivation_realms.json`.
 * Returns `null` when the realm specification is unavailable (never guesses constants).
 */
export function computeLevelCostFromSpec(
  specs: readonly RealmLadderSpec[] | null,
  realmIndex: number,
  level: number,
): number | null {
  if (specs === null || specs.length === 0) return null;
  const spec = specs[Math.max(0, Math.min(specs.length - 1, Math.trunc(realmIndex)))];
  if (spec === undefined || !Number.isFinite(spec.climb_total) || spec.climb_total <= 0) {
    return null;
  }
  const m = Math.max(1, spec.levels[1] - spec.levels[0]);
  if (m <= 1) return spec.climb_total;
  const growth = spec.climb_growth;
  if (!Number.isFinite(growth) || growth <= 0 || Math.abs(growth - 1.0) < 1e-6) {
    return spec.climb_total / m;
  }
  const ratio = Math.pow(growth, 1.0 / (m - 1));
  if (Math.abs(ratio - 1.0) < 1e-6) {
    return spec.climb_total / m;
  }
  const c0 = (spec.climb_total * (ratio - 1.0)) / (Math.pow(ratio, m) - 1.0);
  const clampedDelta = Math.max(0, Math.min(m - 1, Math.trunc(level) - spec.levels[0]));
  return c0 * Math.pow(ratio, clampedDelta);
}

/** Locale-aware Character UI copy helper supporting `en`, `vi`, and `zh_CN`. */
export function trChar(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh, getWindowL10n());
}

/** Returns the verified painted realm badge PNG for realm index `0..=4`. */
export function realmIconUrl(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return REALM_ICON_URLS[idx] ?? "/assets/icons/symbols/realm_luyen_khi.png";
}

/** Formats cultivation realm name strictly in the active locale. */
export function formatCharRealm(realmIndex: number, lang: UiLang): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  if (lang === "vi") {
    return (["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"] as const)[idx] ?? `Cảnh ${idx}`;
  }
  if (lang === "zh_CN") {
    return (["练气", "筑基", "结丹", "元婴", "化神"] as const)[idx] ?? `第${idx}境`;
  }
  return (["Qi Refining", "Foundation Establishment", "Golden Core", "Nascent Soul", "Deity Transformation"] as const)[idx] ?? `Realm ${idx}`;
}

/** Returns concise Early/Mid/Late/Peak stage text matching active locale. */
export function formatStageLabel(stage: number, lang: UiLang): string {
  const idx = Math.max(0, Math.min(3, Math.trunc(stage)));
  if (lang === "vi") {
    return (["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Viên mãn"] as const)[idx] ?? "Sơ kỳ";
  }
  if (lang === "zh_CN") {
    return (["初期", "中期", "后期", "大圆满"] as const)[idx] ?? "初期";
  }
  return (["Early", "Mid", "Late", "Peak"] as const)[idx] ?? "Early";
}

/** Clamps and formats combat rating cleanly so negative raw Elo offsets never confuse players. */
export function formatCombatRating(
  rating: number | null,
  lang: UiLang,
  maxDigits = 0,
): { readonly text: string; readonly clamped: boolean } {
  if (rating === null || !Number.isFinite(rating)) {
    return {
      text: trChar(lang, "Unrated", "Chưa xếp hạng", "未评级"),
      clamped: false,
    };
  }
  const clamped = rating < 0;
  const display = Math.max(0, rating);
  return {
    text: display.toLocaleString("en-US", { maximumFractionDigits: maxDigits }),
    clamped,
  };
}

/** Computes a v1-style quality grade label and color token for a 0-100 talent or root score. */
export function qualityGrade(value: number, lang: UiLang = "vi"): { readonly label: string; readonly colorVar: string } {
  if (lang === "zh_CN") {
    if (value >= 85) return { label: "极", colorVar: "var(--ttd-rarity-4)" };
    if (value >= 60) return { label: "上", colorVar: "var(--ttd-delta-pos)" };
    if (value >= 30) return { label: "中", colorVar: "var(--ttd-ink-gilt)" };
    return { label: "下", colorVar: "var(--ttd-ink-muted)" };
  }
  if (lang === "en") {
    if (value >= 85) return { label: "Apex", colorVar: "var(--ttd-rarity-4)" };
    if (value >= 60) return { label: "High", colorVar: "var(--ttd-delta-pos)" };
    if (value >= 30) return { label: "Mid", colorVar: "var(--ttd-ink-gilt)" };
    return { label: "Low", colorVar: "var(--ttd-ink-muted)" };
  }
  if (value >= 85) return { label: "Cực", colorVar: "var(--ttd-rarity-4)" };
  if (value >= 60) return { label: "Thượng", colorVar: "var(--ttd-delta-pos)" };
  if (value >= 30) return { label: "Trung", colorVar: "var(--ttd-ink-gilt)" };
  return { label: "Hạ", colorVar: "var(--ttd-ink-muted)" };
}

const VERIFIED_TECH_ICON_SLUGS: ReadonlySet<string> = new Set([
  "afterimage_sword_canon", "am_anh_bi_thuat", "anvil_thunder_canon", "appraisers_eye",
  "armillary_array_canon", "army_breaker_spear", "ashen_phoenix_canon", "asking_blade_canon",
  "autumn_grave_canon", "bark_and_timber_breath", "bellows_and_hearth_breath", "bich_ngoc_chisel_canon",
  "black_ice_method", "black_toad_venom_manual", "black_wind_blood_sabre", "blood_ink_canon",
  "body_body_high", "body_body_low", "borrowed_wick_sutra", "boundary_stele_array_canon",
  "bowing_stars_canon", "bronze_sounding_canon", "brook_wash_breath", "broth_kettle_breath",
  "brushed_sleeve_step", "buried_vault_coin_canon", "burning_feather_body_canon", "calm_wind_staff_canon",
  "canglang_body_canon", "canon_of_longing", "canopy_bell_canon", "canopy_furnace_canon",
  "censer_smoke_manual", "charcoal_burners_primer", "charcoal_pit_breath", "cinnabar_washing_primer",
  "clay_mould_primer", "clear_frost_breath", "cliff_hearth_breath", "cloud_herd_body_canon",
  "cloud_mother_seal", "cold_plum_sword_primer", "contract_sword_canon", "copper_mountain_bell_canon",
  "crane_bond_rite", "debt_ledger_blade", "deep_vein_scripture", "dew_gathering_breath", "dia_hoa",
  "dia_kim", "dia_moc", "dia_tho", "dia_thuy", "dipper_handle_canon", "drawn_out_edge_canon",
  "dry_road_sword_primer", "duckweed_drift_primer", "dusk_gathering_primer", "emerald_haze_canon",
  "empty_mountain_sutra", "evening_dust_primer", "evening_ferry_breath", "evening_haze_furnace",
  "evening_song_of_the_boats", "fallen_star_forging_rite", "falling_plum_flute_canon", "ferry_pole_primer",
  "fire_in_the_thread", "five_virtue_phoenix_canon", "flooded_field_verse", "formless_ruin_canon",
  "frost_lotus_array_canon", "frost_pine_ward_canon", "furrow_iron_breath", "gale_courier_scripture",
  "gale_step_sword_rite", "gate_sword_primer", "gathered_haze_canon", "golden_valley_ledger_canon",
  "good_rain_canon", "grain_rain_canon", "grave_sweeping_chant", "green_furnace_canon",
  "hanging_bells_array", "haze_walk", "hearth_ash_breath", "hearth_simmer_breath",
  "heaven_treasure_refining_canon", "heavenly_pivot_true_canon", "heavenly_tribulation_scripture",
  "herd_call", "hidden_gate_array", "hollow_bell_canon", "hollow_tide_scripture",
  "hundred_arts_sage_canon", "hundred_blades_canon", "hundred_call_breath", "hundred_echo_palm_scripture",
  "hundred_herb_mending_scripture", "hundred_herbs_tasting", "hundred_refinings_art",
  "hunters_reach_canon", "ice_fish_boat_breath", "idle_cloud_reflection_canon", "indigo_vat_canon",
  "ink_grinding_breath", "ink_grinding_primer", "iron_hide_manual", "jade_of_resentment_ward",
  "jade_vessel_ice_heart_canon", "khoi_minh_quang_quyet", "kim_cang_the", "lamp_ward_seal_canon",
  "lantern_ward_art", "last_lamp_vigil", "lightning_rod_sword", "lingzhi_pickers_song",
  "listening_bell_seal", "listening_pine_primer", "listening_rain_sutra", "living_scroll_art",
  "locust_shade_breathing", "loi_de_chan_kinh", "lone_branch_sword", "lone_crane_metal_canon",
  "lone_line_sitting_canon", "long_sky_one_colour", "long_tuong_cong", "loom_of_letters_array",
  "main_hoa_high", "main_hoa_low", "main_kim_high", "main_kim_low", "main_moc_high", "main_moc_low",
  "main_multi_high", "main_multi_low", "main_tho_high", "main_tho_low", "main_thuy_high", "main_thuy_low",
  "market_scale_breath", "marsh_reed_breath", "mist_lock_array_canon", "molten_bronze_litany",
  "moon_holding_scripture", "morning_sun_feather_fan", "moulted_feather_fan", "mountain_bone_body_art",
  "mountain_heart_canon", "mulberry_ink_primer", "mulberry_leaf_breath", "mulberry_row_breath",
  "nacre_over_grit_canon", "nhat_nguyet_phan_hanh_kinh", "nhat_thuc_huyen_quang_kinh",
  "night_beside_the_tree", "night_glow_blood_sabre_canon", "night_moth_karst_canon", "nine_bends_art",
  "nine_cycle_mercury_art", "nine_seal_ledger", "nine_shao_advent", "nine_temper_scripture",
  "north_wind_cold_light_sword", "old_reflection_art", "one_cut_wandering_sword_canon",
  "opening_thunder_canon", "painted_beams_dawn_flight", "painted_dipper_canon", "pear_blossom_snow_sword",
  "pearl_diver_breath", "phong_hanh_quyet", "pine_paper_talisman_primer", "pine_rain_canon",
  "pine_warden_staff_and_bow_canon", "pine_wave_true_canon", "pine_wind_fingering",
  "plum_through_snow_sword_canon", "purple_smoke_furnace_canon", "raft_and_root_primer",
  "rain_chain_sword_scripture", "rain_cistern_breath", "rain_on_bamboo_breath", "rain_on_bronze_primer",
  "rainfast_ink_art", "red_bean_primer", "red_debt_rite", "red_sand_sabre_primer", "red_sun_scripture",
  "red_wall_rebirth", "reeling_thread_breath", "returning_swallow_breath", "returning_wake_verse",
  "rite_of_the_grain_rain", "river_ice_groom_breath", "river_road_breath", "road_mist_primer",
  "rock_splitting_root", "roosting_branch_canon", "rotting_canopy_canon", "ruin_ledger_scripture",
  "sand_holding_sabre_canon", "sand_wall_primer", "satchel_hall_healing_canon", "scorch_fist_primer",
  "seal_listening_art", "sealed_cold_sutra", "second_spring_needle_art", "secret_hoa_high",
  "secret_hoa_low", "secret_kim_high", "secret_kim_low", "secret_moc_high", "secret_moc_low",
  "secret_multi_high", "secret_multi_low", "secret_tho_high", "secret_tho_low", "secret_thuy_high",
  "secret_thuy_low", "seed_and_soil_primer", "seed_store_method", "seedling_breath_primer",
  "shade_orchid_breath", "shang_mountain_lingzhi_canon", "shao_remnant_score", "singing_luan_bell_canon",
  "sitting_cloud_canon", "sixty_year_flower", "slow_hour_scripture", "snow_hearth_primer",
  "snow_plum_sword", "southern_shore_cloud_canon", "spring_flood_raft_art", "spring_levy_drum",
  "star_lake_mirror", "star_pacing_primer", "star_quench_canon", "startled_goose_step",
  "still_moon_tide_scripture", "still_water_mirror_canon", "stilled_hour_sutra", "stone_stove_breath",
  "straw_sandal_step_primer", "sulphur_lung_breath", "sunset_cloud_canon", "sweet_spring_wine_rite",
  "sword_washing_temper", "tearing_force_rites", "ten_thousand_ravines_zither_canon",
  "thanh_nang_balm_canon", "the_monks_rest", "thien_hoa", "thien_kim", "thien_moc", "thien_tho",
  "thien_thuy", "thorn_and_ink_verses", "thousand_bolt_scripture", "three_nights_on_the_road",
  "thunder_in_the_rain_canon", "tide_reading_gaze", "tinh_quang_xu_kinh", "touchstone_primer",
  "tracker_sword_primer", "true_gold_canon", "twin_span_pillar_method", "u_xu_anh_kinh",
  "unbroken_flesh_canon", "unbroken_thread_canon", "undertow_litany", "unheeding_rain_heart_method",
  "unstruck_bell_canon", "vat_stirring_breath", "vent_sitting_breath", "verdant_cycle_scripture",
  "vermilion_tide_breath", "walking_out_of_the_grey", "warm_hearth_breath", "warm_nurtured_treasure_sutra",
  "washing_waves_canon", "water_clock_breath", "water_ends_primer", "water_over_fire_canon",
  "weighing_stone_primer", "whale_line_harpoon", "whale_road_harpoon", "wild_geese_formation_canon",
  "winter_toll_canon", "withered_branch_method", "wolf_winter_arrow", "woven_cage_breath",
  "wutong_dawn_breath", "yoke_and_axle_breath",
]);

function normalizeTechElementKey(raw: string): string {
  const s = raw.trim().toLowerCase();
  if (s === "kim" || s === "metal" || s === "gold") return "kim";
  if (s === "moc" || s === "wood" || s === "mộc") return "moc";
  if (s === "thuy" || s === "water" || s === "thủy") return "thuy";
  if (s === "hoa" || s === "fire" || s === "hỏa") return "hoa";
  if (s === "tho" || s === "earth" || s === "thổ") return "tho";
  return "multi";
}

/** Resolves a verified on-disk technique icon (matching v1 `query_common.gd` `tech_icon()`), never 404ing. */
export function resolveTechniqueIconUrl(
  techId: string | null | undefined,
  elements: readonly string[],
  techKind?: string | null,
): string {
  const clean = (techId ?? "").trim().toLowerCase().replace(/[^a-z0-9_]+/g, "_");
  if (clean.length > 0 && VERIFIED_TECH_ICON_SLUGS.has(clean)) {
    return `/assets/icons/techniques/tech_${clean}.png`;
  }
  const normKind = (techKind ?? "").trim().toLowerCase();
  const kind = normKind === "secret" || normKind === "body" ? normKind : "main";
  const firstEl = elements[0];
  const el = kind === "body" ? "body" : elements.length === 1 && firstEl !== undefined ? normalizeTechElementKey(firstEl) : "multi";
  const archetypeStem = `${kind}_${el}_low`;
  if (VERIFIED_TECH_ICON_SLUGS.has(archetypeStem)) {
    return `/assets/icons/techniques/tech_${archetypeStem}.png`;
  }
  return resolveCongPhapIconUrl(elements);
}

/** Computes root tier label & cultivation speed multiplier from active root count (`V07` LINH CĂN header). */
export function describeSpiritRootTier(
  rootCount: number,
  lang: UiLang,
): { readonly label: string; readonly speedMult: number } {
  const n = Math.max(0, Math.min(5, Math.trunc(rootCount)));
  if (n === 1) return { label: trChar(lang, "HEAVENLY ROOT", "THIÊN LINH CĂN", "天灵根"), speedMult: 1.5 };
  if (n === 2) return { label: trChar(lang, "DUAL ROOT", "SONG LINH CĂN", "双灵根"), speedMult: 0.9 };
  if (n === 3) return { label: trChar(lang, "TRIPLE ROOT", "TAM LINH CĂN", "三灵根"), speedMult: 0.5 };
  if (n === 4) return { label: trChar(lang, "QUAD ROOT", "TỨ LINH CĂN", "四灵根"), speedMult: 0.3 };
  if (n === 5) return { label: trChar(lang, "FIVE-ELEMENT ROOT", "NGŨ LINH CĂN", "五灵根"), speedMult: 0.2 };
  return { label: trChar(lang, "NO ROOT", "VÔ LINH CĂN", "无灵根"), speedMult: 0 };
}

/** Looks up a live stat total from `CharacterView.stats` by key. */
export function findStatTotal(data: CharacterView, key: string): number | null {
  const row = data.stats.find((s) => s.key === key);
  return row !== undefined && Number.isFinite(row.total) ? row.total : null;
}

/** Opens the Fight screen directly on its Formation/Diagram Editor tab without triggering a duel. */
export function openFormationBoard(): void {
  navigateToWindow("fight", "", "formation");
}

/** Resolves a verified painted gear/equipment icon URL from slot and item name. */
export function resolveGearIconUrl(slot: string, itemName: string | null): string {
  const hay = `${slot} ${itemName ?? ""}`.toLowerCase();
  if (hay.includes("kiem") || hay.includes("sword") || hay.includes("blade")) {
    return "/assets/icons/items/artifact_phi_kiem.png";
  }
  if (hay.includes("robe") || hay.includes("bao") || hay.includes("giap") || hay.includes("armor")) {
    return "/assets/icons/items/artifact_dao_bao.png";
  }
  if (hay.includes("ring") || hay.includes("nhan")) {
    return "/assets/icons/items/artifact_nhan.png";
  }
  if (hay.includes("jade") || hay.includes("ngoc") || hay.includes("pendant")) {
    return "/assets/icons/items/artifact_ngoc_boi.png";
  }
  if (hay.includes("bell") || hay.includes("chuong")) {
    return "/assets/icons/items/artifact_chuong.png";
  }
  if (hay.includes("diagram") || hay.includes("formation")) {
    return "/assets/icons/items/diagram_manual.png";
  }
  return "/assets/icons/items/treasure_dao_an.png";
}

/** Resolves a verified painted Cong Phap manual icon from element tokens. */
export function resolveCongPhapIconUrl(elements: readonly string[]): string {
  const joined = elements.join(" ").toLowerCase();
  if (joined.includes("hoa") || joined.includes("fire") || joined.includes("hỏa")) {
    return "/assets/icons/items/cong_phap_hoa.png";
  }
  if (joined.includes("moc") || joined.includes("wood") || joined.includes("mộc")) {
    return "/assets/icons/items/cong_phap_moc.png";
  }
  if (joined.includes("thuy") || joined.includes("water") || joined.includes("thủy")) {
    return "/assets/icons/items/cong_phap_thuy.png";
  }
  if (joined.includes("tho") || joined.includes("earth") || joined.includes("thổ")) {
    return "/assets/icons/items/cong_phap_tho.png";
  }
  return "/assets/icons/items/cong_phap_kim.png";
}

/** Resolves a verified painted relationship tie icon URL via shared `resolveTieIcon` (`RC608-P2-27`). */
export function resolveTieIconUrl(relation: string): string {
  return resolveTieIcon(relation);
}

/** Shared dark-wood brass-rimmed icon socket matching v1 parchment panels. */
export function iconSocketStyle(size: number): CSSProperties {
  return {
    width: size,
    height: size,
    flexShrink: 0,
    borderRadius: 3,
    border: "1px solid var(--ttd-brass-line)",
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxShadow: "inset 0 1px 2px var(--ttd-shadow)",
  };
}

/** Compact warm parchment tile styling for 2-column Thiên Phú / Vitals grids (`2px` sepia bevel). */
export const PARCHMENT_TILE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "flex-start",
  gap: 6,
  padding: "5px 6px",
  borderRadius: 2,
  border: "1px solid rgba(122, 92, 56, 0.78)",
  borderBottom: "2px solid rgba(122, 92, 56, 0.78)",
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  minWidth: 0,
  boxShadow: "0 1px 2px rgba(26, 15, 8, 0.14)",
};

/** Compact section header row with dark-ink gilt title. */
export const PARCHMENT_SUBHEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  paddingBottom: 3,
  borderBottom: "1px solid var(--ttd-parchment-border)",
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-small)",
  fontWeight: 700,
  letterSpacing: "0.04em",
  textTransform: "uppercase",
  color: "var(--ttd-ink-dark)",
};

const CORE_VITAL_STAT_KEYS: ReadonlySet<string> = new Set([
  "khi_huyet_max",
  "hp_cur",
  "linh_luc_max",
  "than_thuc",
  "tu_vi_rate_season",
]);

const ACCENTED_TERM_MAP: Readonly<Record<string, string>> = {
  moc: "Mộc", wood: "Mộc", hoa: "Hỏa", fire: "Hỏa", tho: "Thổ", earth: "Thổ",
  kim: "Kim", metal: "Kim", thuy: "Thủy", water: "Thủy", bang: "Băng", ice: "Băng",
  phong: "Phong", wind: "Phong", quang: "Quang", light: "Quang", loi: "Lôi", thunder: "Lôi", lightning: "Lôi",
  am: "Ám", dark: "Ám", shadow: "Ám", hon_don: "Hỗn Độn", chaos: "Hỗn Độn",
  huyet: "Huyết", blood: "Huyết", hu_khong: "Hư Không", void: "Hư Không", khong_gian: "Không Gian",
  phi_kiem: "Phi Kiếm", dao_bao: "Đạo Bào", ngoc_boi: "Ngọc Bội", cong_phap: "Công Pháp",
  ngung_khi_thao: "Ngưng Khí Thảo", truc_co_dan: "Trúc Cơ Đan", ngung_nguyen_dan: "Ngưng Nguyên Đan",
  hoa_anh_dan: "Hóa Anh Đan", hoa_than_dan: "Hóa Thần Đan",
};

/** Formats canonical Vietnamese element/item slugs with proper diacritics (Rule C9, `RC17-8B-07`). */
export function formatAccentedSlug(raw: string): string {
  const key = raw.trim().toLowerCase().replace(/[\s-]+/g, "_");
  return ACCENTED_TERM_MAP[key] ?? raw;
}

/** Strictly checks whether a Cong Phap slot has a real assigned `tech_id` (`IC-W19-CONG-PHAP-EMPTY`). */
export function isCongPhapSlotFilled(slot: { readonly tech_id?: string | null }): boolean {
  return (slot.tech_id ?? "").trim().length > 0;
}

/** Formats a Cong Phap slot key with consistent 1-based `Aux 1`/`Aux 2` numbering across EN/VI/ZH. */
export function formatCongPhapSlotLabel(slotKey: string, lang: UiLang): string {
  const norm = slotKey.trim().toLowerCase();
  if (norm === "main") return trChar(lang, "Main", "Chính", "主修");
  if (norm === "second") return trChar(lang, "Second", "Song tu", "副主修");
  if (norm.startsWith("aux:")) {
    const idx = Number(norm.slice(4));
    const n = Number.isFinite(idx) && idx >= 0 ? Math.trunc(idx) + 1 : 1;
    return trChar(lang, `Aux ${n}`, `Phụ ${n}`, `辅修 ${n}`);
  }
  return humanizeSlug(slotKey);
}

/** Partitions Character Combat stats into core/non-zero stats vs collapsed zero modifiers (`IC-W17-M3-09`). */
export function partitionCombatStats<T extends { readonly key: string; readonly total: number }>(
  stats: readonly T[],
): { readonly active: readonly T[]; readonly zero: readonly T[] } {
  const active: T[] = [];
  const zero: T[] = [];
  for (const row of stats) {
    if (CORE_VITAL_STAT_KEYS.has(row.key) || Math.abs(row.total) > 1e-9) active.push(row);
    else zero.push(row);
  }
  return { active, zero };
}
