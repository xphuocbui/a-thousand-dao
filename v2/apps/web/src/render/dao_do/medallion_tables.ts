/**
 * Pure static lookup tables & shared types for Dao Do and 301-Way painted
 * medallions (`icons.json`) and additive PoE halos (`dao_do_halos.json`).
 * Zero Three.js, zero React, zero `#` hex literals.
 */

export const ICONS_JSON_URL = "/assets/icons/dao_do/game/icons.json";
export const HALOS_JSON_URL = "/assets/data/dao_do_halos.json";
export const SHEET_COUNT = 4;
/** Native 4096 px max side keeps `di-sheet-0..2` (`2048x4032..4096`) at 100% texel crispness. */
export const SHEET_MAX_SIDE_PX = 4096;
/** Halos upload at 1:1 native 512x512 disk resolution (zero 4x downsampling blur). */
export const HALO_TARGET_SIZE = 512;
/** Bounded LRU halo texture cache covering 36 painted slots + Start Vortex + Awakening Pulse. */
export const MAX_CACHED_HALOS = 38;
export const DEFAULT_HOLE = 0.30;
export const DEFAULT_TINT_SRGB: readonly [number, number, number] = [0.91, 0.82, 0.54];
export const HARD_FALLBACK_KEY = "start_hon_don_start";

/** Exact v1 `dao_do_canvas.gd` icon diameters in spread world units. */
export const ICON_DIAMETER_BY_FRAME: Readonly<Record<string, number>> = {
  road: 0.53,
  small: 0.68,
  notable: 1.02,
  capability: 1.15,
  keystone: 1.62,
  start: 1.79,
};

export interface SheetMeta {
  readonly file: string;
  readonly url: string;
  readonly width: number;
  readonly height: number;
}

export interface AtlasRectEntry {
  readonly sheetIndex: number;
  readonly x: number;
  readonly y: number;
  readonly size: number;
}

export interface NodeIconRecord {
  readonly iconKey: string;
  readonly frameKind: string;
  readonly tintSrgb: readonly [number, number, number];
}

export interface DaoIconsCatalog {
  readonly sheets: readonly SheetMeta[];
  readonly holeByFrame: Readonly<Record<string, number>>;
  readonly atlas: ReadonlyMap<string, AtlasRectEntry>;
  readonly nodes: ReadonlyMap<number, NodeIconRecord>;
  readonly keystones: readonly string[];
  readonly effects: readonly string[];
  readonly caps: readonly string[];
  readonly notables: readonly string[];
  readonly statc: readonly string[];
}

export interface DaoHaloCatalog {
  readonly awakeningPulseUrl: string | null;
  readonly byNodeId: ReadonlyMap<number, string>;
  readonly byMasteryGroup: ReadonlyMap<string, string>;
  readonly byBorderArea: ReadonlyMap<string, string>;
  readonly notableByStatFamily: ReadonlyMap<string, string>;
  readonly byAreaFallback: ReadonlyMap<string, string>;
}

export interface MedallionSpriteEntry {
  readonly sheetIndex: number;
  readonly u0: number;
  readonly v0: number;
  readonly u1: number;
  readonly v1: number;
  readonly frameKind: string;
  readonly holeRatio: number;
  readonly diameter: number;
  readonly tintLinear: readonly [number, number, number];
  readonly isCapability: boolean;
}

export interface WayIconContext {
  readonly wayId: string;
  readonly category: string;
  readonly element: string | null;
}

export const ELEMENT_START_KEYS: Readonly<Record<string, string>> = {
  kim: "start_kim_start", moc: "start_moc_start", thuy: "start_thuy_start",
  hoa: "start_hoa_start", tho: "start_tho_start", loi: "start_loi_start",
  bang: "start_bang_start", phong: "start_phong_start", quang: "start_quang_start",
  am: "start_am_start", hon_don: "start_hon_don_start",
};

export const ELEMENT_POOLS: Readonly<Record<string, readonly string[]>> = {
  hoa: ["start_hoa_start", "keystone_fire_lotus_keystone", "keystone_fire_feeds_fire_keystone", "keystone_ever_burning_furnace_keystone", "keystone_overheat_keystone", "effect_wildfire_notable", "effect_eruption_notable", "effect_burning_ground_notable", "note_pillar_of_flame_notable", "note_sun_essence_notable"],
  thuy: ["start_thuy_start", "keystone_flowing_water_keystone", "keystone_still_water_keystone", "keystone_boundless_sea_keystone", "keystone_rising_tide_keystone", "keystone_ebb_tide_keystone", "keystone_returning_wave_keystone", "effect_tide_notable", "note_wellspring_notable", "note_calm_pool_notable"],
  moc: ["start_moc_start", "keystone_ageless_pine_keystone", "keystone_spirit_garden_keystone", "keystone_strangling_vines_keystone", "keystone_wood_begets_fire_keystone", "keystone_petrified_heartwood_keystone", "effect_thorns_notable", "note_green_root_notable", "note_forest_floor_notable", "note_rising_sap_notable"],
  kim: ["start_kim_start", "keystone_keen_edge_keystone", "keystone_hundred_refinements_keystone", "keystone_metal_begets_water_keystone", "keystone_unstruck_bronze_unending_ring_keystone", "note_metal_marrow_notable", "note_fine_steel_notable", "note_golden_glow_notable", "note_edge_of_autumn_notable", "note_metal_seal_notable"],
  tho: ["start_tho_start", "keystone_immovable_mountain_keystone", "keystone_earth_vein_tap_keystone", "keystone_layered_earth_keystone", "keystone_mountains_weight_keystone", "keystone_earthen_armour_keystone", "keystone_gravity_of_the_mountain_keystone", "effect_grinding_weight_notable", "note_central_peak_notable", "note_five_peaks_notable"],
  loi: ["start_loi_start", "effect_first_thunder_notable", "effect_heavens_verdict_notable", "note_storm_heart_notable", "note_spring_thunder_notable", "note_thunder_root_notable", "note_thunder_seed_notable", "note_bursting_sparks_notable"],
  bang: ["start_bang_start", "keystone_frost_seal_keystone", "note_first_frost_notable", "note_still_ice_notable", "note_frost_seed_notable", "note_frost_moon_notable", "note_snow_blade_notable", "note_frost_descent_notable"],
  phong: ["start_phong_start", "keystone_open_sky_keystone", "note_wind_start_notable", "note_wind_edge_notable", "note_open_sky_breath_notable", "note_wind_rider_notable", "note_cloud_head_notable", "note_light_feet_notable"],
  quang: ["start_quang_start", "keystone_sun_that_never_sets_keystone", "keystone_utmost_yang_keystone", "keystone_heavens_eye_keystone", "effect_daybreak_notable", "note_twin_suns_notable", "note_dawn_light_notable", "note_light_root_notable"],
  am: ["start_am_start", "keystone_hidden_moon_keystone", "keystone_utmost_yin_keystone", "effect_dark_of_the_moon_notable", "note_night_eye_notable", "note_shadow_seed_notable", "note_dark_root_notable", "note_waning_moon_notable"],
  hon_don: ["start_hon_don_start", "note_chaos_seed_notable", "note_the_limitless_notable", "note_five_talents_notable", "note_five_phases_notable", "note_chaos_edge_notable", "note_gift_of_chaos_notable", "note_primal_body_notable"],
};

export const CATEGORY_FALLBACKS: Readonly<Record<string, string>> = {
  arms: "keystone_keen_edge_keystone", arts: "keystone_thousand_talismans_keystone",
  companion: "keystone_spiritual_aid_of_the_hundred_birds_keystone",
  craft: "keystone_hundred_refinements_keystone", defense: "keystone_immovable_mountain_keystone",
  element: "keystone_fire_feeds_fire_keystone", heaven: "keystone_heavens_eye_keystone",
  life: "keystone_endless_road_steady_pace_keystone", rules: "keystone_unbroken_measure_keystone",
  soul: "keystone_glass_meridians_keystone",
};

export const CATEGORY_POOLS: Readonly<Record<string, readonly string[]>> = {
  arms: ["keystone_keen_edge_keystone", "keystone_called_blow_keystone", "keystone_one_sword_only_keystone", "keystone_ten_thousand_swords_return_keystone", "note_sword_spine_notable", "note_burning_blade_notable", "note_cold_steel_notable", "note_red_edge_notable", "note_small_sword_notable", "note_chisel_strike_notable", "note_throwing_knives_notable", "note_tiger_head_hooks_notable", "note_flying_sword_notable"],
  arts: ["keystone_thousand_talismans_keystone", "keystone_unstruck_bronze_unending_ring_keystone", "note_night_eye_notable", "note_flowing_thought_notable", "note_light_veil_notable", "note_hidden_spring_notable", "note_moon_embers_notable", "note_charm_coin_notable", "note_grotto_heaven_array_notable", "cap_cap_1_capability", "cap_cap_2_capability", "cap_cap_3_capability"],
  companion: ["keystone_spiritual_aid_of_the_hundred_birds_keystone", "note_phoenix_rising_notable", "note_paired_phoenixes_notable", "note_phoenix_plume_notable", "note_phoenix_cry_notable", "note_crane_wing_notable", "note_tiger_claw_notable", "note_eagle_claw_notable", "note_sun_crows_wing_notable", "note_golden_feathers_notable", "note_burning_wings_notable"],
  craft: ["keystone_hundred_refinements_keystone", "keystone_alchemists_heart_keystone", "keystone_ever_burning_furnace_keystone", "keystone_keeper_of_the_shard_keystone", "note_pill_cauldron_notable", "note_jade_pill_notable", "note_furnace_heart_notable", "note_twin_furnace_notable", "note_forge_arm_notable", "note_forge_glow_notable"],
  defense: ["keystone_immovable_mountain_keystone", "keystone_earthen_armour_keystone", "keystone_layered_earth_keystone", "keystone_no_ward_keystone", "keystone_iron_covenant_keystone", "effect_reflection_notable", "note_turtle_shell_notable", "note_great_wall_notable", "note_steadfast_citadel_notable", "note_guardian_array_notable", "note_mountain_bones_notable"],
  element: ["keystone_fire_feeds_fire_keystone", "keystone_fire_lotus_keystone", "keystone_frost_seal_keystone", "keystone_flowing_water_keystone", "keystone_boundless_sea_keystone", "effect_wildfire_notable", "effect_eruption_notable", "effect_tide_notable", "effect_thorns_notable", "effect_first_thunder_notable", "note_storm_heart_notable", "note_five_phases_notable"],
  heaven: ["keystone_heavens_eye_keystone", "keystone_sun_that_never_sets_keystone", "keystone_hidden_moon_keystone", "keystone_utmost_yang_keystone", "keystone_utmost_yin_keystone", "effect_heavens_verdict_notable", "effect_before_heaven_notable", "note_heaven_trigram_notable", "note_falling_star_notable", "note_heavy_star_notable", "note_twin_suns_notable"],
  life: ["keystone_endless_road_steady_pace_keystone", "keystone_ageless_pine_keystone", "keystone_spirit_garden_keystone", "keystone_autumn_harvest_keystone", "note_warm_blood_notable", "note_second_breath_notable", "note_candle_warmth_notable", "note_winding_path_notable", "note_heart_spring_notable", "note_stone_hut_notable"],
  rules: ["keystone_unbroken_measure_keystone", "keystone_ledger_of_coin_and_debt_keystone", "keystone_iron_covenant_keystone", "keystone_ten_thousand_poisons_keystone", "note_spirit_coin_notable", "note_treasury_seal_notable", "note_binding_chain_notable", "note_fire_seal_notable", "note_earth_seal_notable", "note_water_seal_notable"],
  soul: ["keystone_glass_meridians_keystone", "keystone_nirvana_keystone", "keystone_utmost_yin_keystone", "note_still_heart_notable", "note_clear_heart_notable", "note_steeled_heart_notable", "note_warm_heart_notable", "note_heart_of_flame_notable", "note_ember_eye_notable", "note_night_watch_notable"],
};

export const AREA_ATTACK_FAMILY: Readonly<Record<string, string>> = {
  "el:hoa": "attack_fire", "el:kim": "attack_metal", "el:moc": "attack_wood",
  "el:thuy": "attack_water", "el:tho": "attack_earth", "var:loi": "attack_thunder",
  "var:am": "attack_dark", "var:quang": "attack_light", "var:phong": "speed_tempo", chaos: "chaos",
};

export const ATTACK_STATS = new Set<string>([
  "attack_pct", "resist_pen_pct", "pierce_pct", "artifact_attack_pct", "element_affinity_pct",
]);

export const NOTABLE_STAT_FAMILY: Readonly<Record<string, string>> = {
  crit_chance_pct: "crit", crit_damage_pct: "crit", accuracy_pct: "crit", linh_luc_on_crit_pct: "crit",
  art_speed_pct: "speed_tempo", basic_speed_pct: "speed_tempo", travel_speed_pct: "speed_tempo",
  escape_pct: "speed_tempo", art_cost_pct: "speed_tempo",
  khi_huyet_pct: "vitality_regen", health_regen_pct: "vitality_regen", health_regen_inc_pct: "vitality_regen",
  healing_pct: "vitality_regen", healing_taken_pct: "vitality_regen", can_cot: "vitality_regen", lifespan_pct: "vitality_regen",
  block_rating: "defense_block", defense_pct: "defense_block", artifact_defense_pct: "defense_block",
  ward_efficiency_pct: "defense_block", ward_bill_pct: "defense_block", body_shield_pct: "defense_block",
  evade_pct: "attack_dark", stealth: "attack_dark",
  resist_pct: "resist_ice", status_resist_pct: "resist_ice", timer_resist_pct: "resist_ice",
  breakthrough_chance: "breakthrough_destiny", cultivation_speed_pct: "breakthrough_destiny",
  ngo_tinh: "breakthrough_destiny", khi_van: "breakthrough_destiny", co_duyen_pct: "breakthrough_destiny",
  dao_tam: "breakthrough_destiny", mi_luc: "breakthrough_destiny", density_bonus: "breakthrough_destiny",
  mission_income_pct: "breakthrough_destiny",
  refining_success: "craft_alchemy", alchemy_success: "craft_alchemy", pill_effect_pct: "craft_alchemy",
  herb_growth_pct: "craft_alchemy", formation_power_pct: "craft_alchemy",
  artifact_power_pct: "craft_alchemy", dan_doc_resist_pct: "craft_alchemy", dan_doc_decay: "craft_alchemy",
  than_hon: "soul_mind", than_thuc_pct: "soul_mind", soul_res_pct: "soul_mind", tam_ma_resist_pct: "soul_mind",
  x_soul: "soul_mind", linh_luc_pct: "soul_mind", linh_luc_regen_pct: "soul_mind",
  linh_luc_regen_inc_pct: "soul_mind", linh_luc_on_hit_pct: "soul_mind", leech_linh_luc_pct: "soul_mind",
  reserve_eff_pct: "soul_mind",
  stack_effect_pct: "ailment_poison", status_duration_pct: "ailment_poison",
  curse_effect_pct: "ailment_poison", stack_duration_pct: "ailment_poison",
  companion_power_pct: "companion", companion_health_pct: "companion", companion_speed_pct: "companion",
  convert_pct: "chaos", qi_deviation_pct: "chaos",
};
