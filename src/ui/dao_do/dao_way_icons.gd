class_name DaoWayIcons
extends RefCounted
## Pure, read-only, deterministic 4-tier painted medallion resolver for all 301 Dao Ways
## and `WayGraphView` nodes (`R-8` / Art Bible §7.19, `ADR-0006`).
##
## Cascade priority (zero `WorldDB` access, zero `sym_*` fallbacks):
## 1. Tier 1 — Curated hero overrides (`way_id -> painted medallion`).
## 2. Tier 2 — 11 elemental roots (`start_<elem>_start` and elemental keystones/notables in `icons.json`).
## 3. Tier 3 — Deterministic domain pools across `assets/icons/dao_do/game/icons.json` (`di-sheet-0..3.webp`),
##    `assets/icons/arts/`, `assets/icons/techniques/`, and `assets/icons/traits/`, seeded by
##    `way.id`, `category`, and `theme_stats[0]`.
## 4. Tier 4 — 10 distinct category medallion fallbacks from `icons.json`.

## Packed Đạo Đồ medallion atlas catalog (`di-sheet-0..3.webp`, 1,693 painted icons).
const ICONS_JSON_PATH := "res://assets/icons/dao_do/game/icons.json"
## Default antique-brass rim tint when a Way dictionary omits or carries an invalid `accent` hex.
const DEFAULT_ACCENT := Color("#C9A25A")
## Ultimate atlas fallback medallion when a Way dictionary is empty or unknown.
const HARD_FALLBACK_REF := "atlas:start_hon_don_start"

## Tier 2 canonical elemental root -> start medallion atlas key.
const ELEMENT_START_KEYS := {
	"kim": "atlas:start_kim_start",
	"moc": "atlas:start_moc_start",
	"thuy": "atlas:start_thuy_start",
	"hoa": "atlas:start_hoa_start",
	"tho": "atlas:start_tho_start",
	"loi": "atlas:start_loi_start",
	"bang": "atlas:start_bang_start",
	"phong": "atlas:start_phong_start",
	"quang": "atlas:start_quang_start",
	"am": "atlas:start_am_start",
	"hon_don": "atlas:start_hon_don_start",
}

## Tier 2 per-element painted medallion pools (strictly verified `icons.json` atlas keys).
const ELEMENT_POOLS := {
	"hoa": [
		"atlas:start_hoa_start",
		"atlas:keystone_fire_lotus_keystone",
		"atlas:keystone_fire_feeds_fire_keystone",
		"atlas:keystone_ever_burning_furnace_keystone",
		"atlas:keystone_overheat_keystone",
		"atlas:effect_wildfire_notable",
		"atlas:effect_eruption_notable",
		"atlas:effect_burning_ground_notable",
		"atlas:note_pillar_of_flame_notable",
		"atlas:note_sun_essence_notable",
	],
	"thuy": [
		"atlas:start_thuy_start",
		"atlas:keystone_flowing_water_keystone",
		"atlas:keystone_still_water_keystone",
		"atlas:keystone_boundless_sea_keystone",
		"atlas:keystone_rising_tide_keystone",
		"atlas:keystone_ebb_tide_keystone",
		"atlas:keystone_returning_wave_keystone",
		"atlas:effect_tide_notable",
		"atlas:note_wellspring_notable",
		"atlas:note_calm_pool_notable",
	],
	"moc": [
		"atlas:start_moc_start",
		"atlas:keystone_ageless_pine_keystone",
		"atlas:keystone_spirit_garden_keystone",
		"atlas:keystone_strangling_vines_keystone",
		"atlas:keystone_wood_begets_fire_keystone",
		"atlas:keystone_petrified_heartwood_keystone",
		"atlas:effect_thorns_notable",
		"atlas:note_green_root_notable",
		"atlas:note_forest_floor_notable",
		"atlas:note_rising_sap_notable",
	],
	"kim": [
		"atlas:start_kim_start",
		"atlas:keystone_keen_edge_keystone",
		"atlas:keystone_hundred_refinements_keystone",
		"atlas:keystone_metal_begets_water_keystone",
		"atlas:keystone_unstruck_bronze_unending_ring_keystone",
		"atlas:note_metal_marrow_notable",
		"atlas:note_fine_steel_notable",
		"atlas:note_golden_glow_notable",
		"atlas:note_edge_of_autumn_notable",
		"atlas:note_metal_seal_notable",
	],
	"tho": [
		"atlas:start_tho_start",
		"atlas:keystone_immovable_mountain_keystone",
		"atlas:keystone_earth_vein_tap_keystone",
		"atlas:keystone_layered_earth_keystone",
		"atlas:keystone_mountains_weight_keystone",
		"atlas:keystone_earthen_armour_keystone",
		"atlas:keystone_gravity_of_the_mountain_keystone",
		"atlas:effect_grinding_weight_notable",
		"atlas:note_central_peak_notable",
		"atlas:note_five_peaks_notable",
	],
	"loi": [
		"atlas:start_loi_start",
		"atlas:effect_first_thunder_notable",
		"atlas:effect_heavens_verdict_notable",
		"atlas:note_storm_heart_notable",
		"atlas:note_spring_thunder_notable",
		"atlas:note_thunder_root_notable",
		"atlas:note_thunder_seed_notable",
		"atlas:note_bursting_sparks_notable",
	],
	"bang": [
		"atlas:start_bang_start",
		"atlas:keystone_frost_seal_keystone",
		"atlas:note_first_frost_notable",
		"atlas:note_still_ice_notable",
		"atlas:note_frost_seed_notable",
		"atlas:note_frost_moon_notable",
		"atlas:note_snow_blade_notable",
		"atlas:note_frost_descent_notable",
	],
	"phong": [
		"atlas:start_phong_start",
		"atlas:keystone_open_sky_keystone",
		"atlas:note_wind_start_notable",
		"atlas:note_wind_edge_notable",
		"atlas:note_open_sky_breath_notable",
		"atlas:note_wind_rider_notable",
		"atlas:note_cloud_head_notable",
		"atlas:note_light_feet_notable",
	],
	"quang": [
		"atlas:start_quang_start",
		"atlas:keystone_sun_that_never_sets_keystone",
		"atlas:keystone_utmost_yang_keystone",
		"atlas:keystone_heavens_eye_keystone",
		"atlas:effect_daybreak_notable",
		"atlas:note_twin_suns_notable",
		"atlas:note_dawn_light_notable",
		"atlas:note_light_root_notable",
	],
	"am": [
		"atlas:start_am_start",
		"atlas:keystone_hidden_moon_keystone",
		"atlas:keystone_utmost_yin_keystone",
		"atlas:effect_dark_of_the_moon_notable",
		"atlas:note_night_eye_notable",
		"atlas:note_shadow_seed_notable",
		"atlas:note_dark_root_notable",
		"atlas:note_waning_moon_notable",
	],
	"hon_don": [
		"atlas:start_hon_don_start",
		"atlas:note_chaos_seed_notable",
		"atlas:note_the_limitless_notable",
		"atlas:note_five_talents_notable",
		"atlas:note_five_phases_notable",
		"atlas:note_chaos_edge_notable",
		"atlas:note_gift_of_chaos_notable",
		"atlas:note_primal_body_notable",
	],
}

## Tier 1 curated flagship Way overrides (`way_id -> verified painted medallion ref`).
const HERO_ICONS := {
	# 11 Elemental roots
	"hoa": "atlas:start_hoa_start",
	"thuy": "atlas:start_thuy_start",
	"moc": "atlas:start_moc_start",
	"kim": "atlas:start_kim_start",
	"tho": "atlas:start_tho_start",
	"loi": "atlas:start_loi_start",
	"bang": "atlas:start_bang_start",
	"phong": "atlas:start_phong_start",
	"quang": "atlas:start_quang_start",
	"am": "atlas:start_am_start",
	"hon_don": "atlas:start_hon_don_start",
	# Flagship Arms
	"kiem": "atlas:keystone_ten_thousand_swords_return_keystone",
	"kiem_y": "atlas:keystone_ten_thousand_swords_return_keystone",
	"song_kiem": "atlas:keystone_one_sword_only_keystone",
	"dao_arm": "res://assets/icons/arts/art_ember_quench_blood_sabre.png",
	"dao_blade": "res://assets/icons/arts/art_ember_quench_blood_sabre.png",
	"thuong": "res://assets/icons/arts/art_spear_thrust.png",
	"phu_axe": "res://assets/icons/arts/art_mountain_cleave.png",
	"con": "res://assets/icons/arts/art_staff_sky_breaker.png",
	"quyen": "res://assets/icons/arts/art_iron_fist.png",
	"chuong": "res://assets/icons/arts/art_bell_struck_palm.png",
	"chuong_bell": "res://assets/icons/arts/art_bell_of_waking.png",
	"am_khi": "res://assets/icons/arts/art_fire_silk_needle.png",
	"phien": "res://assets/icons/arts/art_evening_market_fan.png",
	"xich_chain": "res://assets/icons/arts/art_chain_arc.png",
	"thuan_bash": "res://assets/icons/arts/art_iron_mountain_shield.png",
	# Flagship Craft, Arts, Companions & Defense
	"dan": "atlas:note_pill_cauldron_notable",
	"ren": "atlas:keystone_ever_burning_furnace_keystone",
	"ky_craft": "atlas:keystone_hundred_refinements_keystone",
	"tran_array": "res://assets/icons/traits/formation_master.png",
	"thu": "res://assets/icons/traits/beast_tamer.png",
	"cam": "res://assets/icons/techniques/tech_ten_thousand_ravines_zither_canon.png",
	"ky_go": "res://assets/icons/traits/go_player.png",
	"hoa_paint": "res://assets/icons/arts/art_vermilion_brushstroke.png",
	"mac_ink": "res://assets/icons/arts/art_ink_rain.png",
	"thu_keep": "atlas:keystone_immovable_mountain_keystone",
	"kinh_guong": "atlas:effect_reflection_notable",
	"quy_shell": "atlas:note_turtle_shell_notable",
	"luy": "atlas:note_great_wall_notable",
	"phuong": "res://assets/icons/arts/art_phoenix_sings_high_ridge.png",
	"hac": "res://assets/icons/arts/art_crane_descends.png",
	"long": "atlas:keystone_rising_tide_keystone",
	"bach_ho": "atlas:keystone_called_blow_keystone",
	"phan_than": "atlas:keystone_spiritual_aid_of_the_hundred_birds_keystone",
	# Flagship Heaven, Life, Rules & Soul
	"tieu_dao": "atlas:keystone_open_sky_keystone",
	"nhan_qua": "atlas:keystone_ledger_of_coin_and_debt_keystone",
	"vo_vi": "atlas:keystone_still_water_keystone",
	"luc_dao": "atlas:keystone_returning_wave_keystone",
	"luan_hoi": "atlas:keystone_returning_wave_keystone",
	"bo_de": "atlas:keystone_nirvana_keystone",
	"doc": "atlas:keystone_ten_thousand_poisons_keystone",
	"phung_hoa": "atlas:keystone_fire_lotus_keystone",
	"nhat_duong": "atlas:keystone_sun_that_never_sets_keystone",
	"thai_am": "atlas:keystone_hidden_moon_keystone",
	"thien_co": "atlas:keystone_heavens_eye_keystone",
	"thien_dao": "atlas:effect_heavens_verdict_notable",
	"bat_quai": "atlas:effect_before_heaven_notable",
	"ngu_hanh": "atlas:note_five_phases_notable",
	"tinh_tu": "res://assets/icons/arts/art_north_star_writ.png",
	"can_khon": "atlas:keystone_boundless_sea_keystone",
	"duong_sinh": "atlas:keystone_ageless_pine_keystone",
	"truong_sinh": "atlas:keystone_spirit_garden_keystone",
	"huyet": "atlas:keystone_blood_debt_petrification_keystone",
	"ma": "atlas:keystone_utmost_yin_keystone",
	"tam": "atlas:note_clear_heart_notable",
	"an_tinh": "atlas:note_still_heart_notable",
	"chan_nga": "atlas:keystone_glass_meridians_keystone",
	"tuu": "res://assets/icons/traits/drinker.png",
}

## Tier 4 distinct fallback medallions for the 10 `dao.json` categories (strictly `icons.json`).
const CATEGORY_FALLBACKS := {
	"arms": "atlas:keystone_keen_edge_keystone",
	"arts": "atlas:keystone_thousand_talismans_keystone",
	"companion": "atlas:keystone_spiritual_aid_of_the_hundred_birds_keystone",
	"craft": "atlas:keystone_hundred_refinements_keystone",
	"defense": "atlas:keystone_immovable_mountain_keystone",
	"element": "atlas:keystone_fire_feeds_fire_keystone",
	"heaven": "atlas:keystone_heavens_eye_keystone",
	"life": "atlas:keystone_endless_road_steady_pace_keystone",
	"rules": "atlas:keystone_unbroken_measure_keystone",
	"soul": "atlas:keystone_glass_meridians_keystone",
}

## Tier 3 curated thematic pools per `dao.json` category (100% verified disk/atlas assets, zero `sym_*`).
const CATEGORY_POOLS := {
	"arms": [
		"atlas:keystone_keen_edge_keystone",
		"atlas:keystone_called_blow_keystone",
		"atlas:keystone_one_sword_only_keystone",
		"atlas:keystone_ten_thousand_swords_return_keystone",
		"atlas:note_sword_spine_notable",
		"atlas:note_burning_blade_notable",
		"atlas:note_cold_steel_notable",
		"atlas:note_red_edge_notable",
		"atlas:note_small_sword_notable",
		"atlas:note_chisel_strike_notable",
		"atlas:note_throwing_knives_notable",
		"atlas:note_tiger_head_hooks_notable",
		"atlas:note_flying_sword_notable",
		"res://assets/icons/arts/art_blade_sword_rain.png",
		"res://assets/icons/arts/art_blade_thousand_cut_return.png",
		"res://assets/icons/arts/art_spear_thrust.png",
		"res://assets/icons/arts/art_mountain_cleave.png",
		"res://assets/icons/arts/art_staff_sky_breaker.png",
		"res://assets/icons/arts/art_iron_fist.png",
		"res://assets/icons/arts/art_answering_palm.png",
		"res://assets/icons/arts/art_chain_sword.png",
		"res://assets/icons/arts/art_bell_of_waking.png",
		"res://assets/icons/techniques/tech_army_breaker_spear.png",
		"res://assets/icons/techniques/tech_asking_blade_canon.png",
		"res://assets/icons/techniques/tech_afterimage_sword_canon.png",
		"res://assets/icons/traits/sword_heart.png",
	],
	"arts": [
		"atlas:keystone_thousand_talismans_keystone",
		"atlas:keystone_unstruck_bronze_unending_ring_keystone",
		"atlas:note_night_eye_notable",
		"atlas:note_flowing_thought_notable",
		"atlas:note_light_veil_notable",
		"atlas:note_hidden_spring_notable",
		"atlas:note_moon_embers_notable",
		"atlas:note_charm_coin_notable",
		"atlas:note_grotto_heaven_array_notable",
		"atlas:cap_cap_1_capability",
		"atlas:cap_cap_2_capability",
		"atlas:cap_cap_3_capability",
		"res://assets/icons/arts/art_vermilion_brushstroke.png",
		"res://assets/icons/arts/art_ink_rain.png",
		"res://assets/icons/arts/art_aloud_verse_chime.png",
		"res://assets/icons/arts/art_song_of_heavens_pipes.png",
		"res://assets/icons/arts/art_evening_market_fan.png",
		"res://assets/icons/arts/art_painted_rain.png",
		"res://assets/icons/arts/art_the_ninth_verse.png",
		"res://assets/icons/arts/art_canal_skiff_omen.png",
		"res://assets/icons/arts/art_soul_song_seal_raindrop_pluck.png",
		"res://assets/icons/techniques/tech_ten_thousand_ravines_zither_canon.png",
		"res://assets/icons/techniques/tech_painted_dipper_canon.png",
		"res://assets/icons/techniques/tech_ink_grinding_primer.png",
		"res://assets/icons/traits/calligrapher.png",
		"res://assets/icons/traits/go_player.png",
		"res://assets/icons/traits/scholar_family.png",
	],
	"companion": [
		"atlas:keystone_spiritual_aid_of_the_hundred_birds_keystone",
		"atlas:note_phoenix_rising_notable",
		"atlas:note_paired_phoenixes_notable",
		"atlas:note_phoenix_plume_notable",
		"atlas:note_phoenix_cry_notable",
		"atlas:note_crane_wing_notable",
		"atlas:note_tiger_claw_notable",
		"atlas:note_eagle_claw_notable",
		"atlas:note_sun_crows_wing_notable",
		"atlas:note_golden_feathers_notable",
		"atlas:note_burning_wings_notable",
		"atlas:cap_cap_4_capability",
		"atlas:cap_cap_5_capability",
		"res://assets/icons/arts/art_phoenix_sings_high_ridge.png",
		"res://assets/icons/arts/art_crane_descends.png",
		"res://assets/icons/arts/art_crane_edge_draw.png",
		"res://assets/icons/arts/art_pack_fang_pounce.png",
		"res://assets/icons/techniques/tech_ashen_phoenix_canon.png",
		"res://assets/icons/techniques/tech_five_virtue_phoenix_canon.png",
		"res://assets/icons/techniques/tech_lone_crane_metal_canon.png",
		"res://assets/icons/traits/beast_tamer.png",
		"res://assets/icons/traits/beast_bonded.png",
	],
	"craft": [
		"atlas:keystone_hundred_refinements_keystone",
		"atlas:keystone_alchemists_heart_keystone",
		"atlas:keystone_ever_burning_furnace_keystone",
		"atlas:keystone_keeper_of_the_shard_keystone",
		"atlas:keystone_steeped_to_saturation_keystone",
		"atlas:note_pill_cauldron_notable",
		"atlas:note_jade_pill_notable",
		"atlas:note_furnace_heart_notable",
		"atlas:note_twin_furnace_notable",
		"atlas:note_crown_of_the_furnace_notable",
		"atlas:note_forge_arm_notable",
		"atlas:note_forge_glow_notable",
		"atlas:note_pill_pouch_notable",
		"atlas:note_warm_jade_notable",
		"res://assets/icons/arts/art_furnace_heart.png",
		"res://assets/icons/arts/art_pill_smoke.png",
		"res://assets/icons/arts/art_seven_star_talisman.png",
		"res://assets/icons/techniques/tech_heaven_treasure_refining_canon.png",
		"res://assets/icons/techniques/tech_armillary_array_canon.png",
		"res://assets/icons/techniques/tech_fallen_star_forging_rite.png",
		"res://assets/icons/traits/alchemist.png",
		"res://assets/icons/traits/formation_master.png",
		"res://assets/icons/traits/talisman_maker.png",
		"res://assets/icons/traits/forge_scarred.png",
	],
	"defense": [
		"atlas:keystone_immovable_mountain_keystone",
		"atlas:keystone_earthen_armour_keystone",
		"atlas:keystone_layered_earth_keystone",
		"atlas:keystone_no_ward_keystone",
		"atlas:keystone_iron_covenant_keystone",
		"atlas:effect_reflection_notable",
		"atlas:note_turtle_shell_notable",
		"atlas:note_great_wall_notable",
		"atlas:note_steadfast_citadel_notable",
		"atlas:note_guardian_array_notable",
		"atlas:note_mountain_bones_notable",
		"atlas:note_stone_skin_notable",
		"atlas:note_tempered_bone_notable",
		"atlas:note_vermilion_guard_notable",
		"atlas:note_ember_armour_notable",
		"atlas:note_molten_shell_notable",
		"atlas:note_furnace_wall_notable",
		"atlas:note_fire_lotus_ward_notable",
		"res://assets/icons/arts/art_iron_mountain_shield.png",
		"res://assets/icons/arts/art_iron_hide_stance.png",
		"res://assets/icons/arts/art_clear_heart_mirror.png",
		"res://assets/icons/arts/art_echo_wall.png",
		"res://assets/icons/techniques/tech_iron_hide_manual.png",
		"res://assets/icons/techniques/tech_frost_pine_ward_canon.png",
		"res://assets/icons/traits/iron_boned.png",
	],
	"element": [
		"atlas:keystone_fire_feeds_fire_keystone",
		"atlas:keystone_fire_lotus_keystone",
		"atlas:keystone_frost_seal_keystone",
		"atlas:keystone_flowing_water_keystone",
		"atlas:keystone_boundless_sea_keystone",
		"atlas:keystone_strangling_vines_keystone",
		"atlas:keystone_earth_vein_tap_keystone",
		"atlas:keystone_metal_begets_water_keystone",
		"atlas:keystone_water_begets_wood_keystone",
		"atlas:keystone_wood_begets_fire_keystone",
		"atlas:keystone_sun_and_rain_keystone",
		"atlas:effect_wildfire_notable",
		"atlas:effect_eruption_notable",
		"atlas:effect_tide_notable",
		"atlas:effect_thorns_notable",
		"atlas:effect_first_thunder_notable",
		"atlas:effect_daybreak_notable",
		"atlas:effect_dark_of_the_moon_notable",
		"atlas:note_magma_vein_notable",
		"atlas:note_storm_heart_notable",
		"atlas:note_frost_moon_notable",
		"atlas:note_cloud_head_notable",
		"atlas:note_five_phases_notable",
		"res://assets/icons/arts/art_rolling_thunder.png",
		"res://assets/icons/arts/art_red_lotus_ring.png",
		"res://assets/icons/arts/art_ice_moon_stills_tide.png",
		"res://assets/icons/arts/art_gale_crown.png",
		"res://assets/icons/arts/art_chaos_bolt.png",
	],
	"heaven": [
		"atlas:keystone_heavens_eye_keystone",
		"atlas:keystone_sun_that_never_sets_keystone",
		"atlas:keystone_hidden_moon_keystone",
		"atlas:keystone_utmost_yang_keystone",
		"atlas:keystone_utmost_yin_keystone",
		"atlas:keystone_returning_wave_keystone",
		"atlas:keystone_open_sky_keystone",
		"atlas:effect_heavens_verdict_notable",
		"atlas:effect_before_heaven_notable",
		"atlas:effect_daybreak_notable",
		"atlas:note_heaven_trigram_notable",
		"atlas:note_falling_star_notable",
		"atlas:note_heavy_star_notable",
		"atlas:note_twin_suns_notable",
		"atlas:note_sky_bearing_pillar_notable",
		"atlas:note_horizon_heat_notable",
		"atlas:note_the_limitless_notable",
		"atlas:note_five_virtues_notable",
		"atlas:cap_cap_6_capability",
		"atlas:cap_cap_7_capability",
		"res://assets/icons/arts/art_north_star_writ.png",
		"res://assets/icons/arts/art_eclipse_heaven_light_slash.png",
		"res://assets/icons/arts/art_red_sun_descends.png",
		"res://assets/icons/arts/art_sun_stele_verdict.png",
		"res://assets/icons/techniques/tech_heavenly_pivot_true_canon.png",
		"res://assets/icons/techniques/tech_bowing_stars_canon.png",
		"res://assets/icons/techniques/tech_moon_holding_scripture.png",
		"res://assets/icons/traits/heaven_favoured.png",
	],
	"life": [
		"atlas:keystone_endless_road_steady_pace_keystone",
		"atlas:keystone_ageless_pine_keystone",
		"atlas:keystone_spirit_garden_keystone",
		"atlas:keystone_autumn_harvest_keystone",
		"atlas:keystone_unyielding_breath_keystone",
		"atlas:keystone_burning_lifespan_keystone",
		"atlas:keystone_still_water_keystone",
		"atlas:keystone_sun_and_rain_keystone",
		"atlas:note_warm_blood_notable",
		"atlas:note_second_breath_notable",
		"atlas:note_candle_warmth_notable",
		"atlas:note_road_of_stones_notable",
		"atlas:note_winding_path_notable",
		"atlas:note_warm_sunlight_notable",
		"atlas:note_rice_reaping_notable",
		"atlas:note_five_grains_notable",
		"atlas:note_heart_spring_notable",
		"atlas:note_stone_hut_notable",
		"atlas:cap_cap_8_capability",
		"atlas:cap_cap_9_capability",
		"atlas:cap_cap_10_capability",
		"res://assets/icons/arts/art_a_thousand_years.png",
		"res://assets/icons/arts/art_a_branch_in_spring.png",
		"res://assets/icons/arts/art_falling_leaf.png",
		"res://assets/icons/arts/art_call_the_grain_rain.png",
		"res://assets/icons/techniques/tech_satchel_hall_healing_canon.png",
		"res://assets/icons/techniques/tech_good_rain_canon.png",
		"res://assets/icons/traits/hermit_taught.png",
		"res://assets/icons/traits/calm.png",
		"res://assets/icons/traits/lucky.png",
	],
	"rules": [
		"atlas:keystone_unbroken_measure_keystone",
		"atlas:keystone_ledger_of_coin_and_debt_keystone",
		"atlas:keystone_iron_covenant_keystone",
		"atlas:keystone_never_drawn_blood_keystone",
		"atlas:keystone_blood_debt_petrification_keystone",
		"atlas:keystone_mithridatic_vessel_keystone",
		"atlas:keystone_ten_thousand_poisons_keystone",
		"atlas:keystone_untaught_root_surge_keystone",
		"atlas:keystone_bare_rack_keystone",
		"atlas:keystone_gravity_of_the_mountain_keystone",
		"atlas:note_spirit_coin_notable",
		"atlas:note_treasury_seal_notable",
		"atlas:note_binding_chain_notable",
		"atlas:note_measured_breath_notable",
		"atlas:note_fire_balance_notable",
		"atlas:note_fire_seal_notable",
		"atlas:note_earth_seal_notable",
		"atlas:note_water_seal_notable",
		"atlas:note_wood_seal_notable",
		"atlas:cap_cap_11_capability",
		"atlas:cap_cap_12_capability",
		"atlas:cap_cap_13_capability",
		"atlas:cap_cap_14_capability",
		"res://assets/icons/arts/art_binding_seal.png",
		"res://assets/icons/arts/art_blood_ink_edict.png",
		"res://assets/icons/arts/art_soul_ledger_chime.png",
		"res://assets/icons/arts/art_force_chaos_settle_the_account.png",
		"res://assets/icons/arts/art_lotus_seal_ground.png",
		"res://assets/icons/techniques/tech_nine_seal_ledger.png",
		"res://assets/icons/techniques/tech_contract_sword_canon.png",
		"res://assets/icons/traits/bloodline_awakened.png",
	],
	"soul": [
		"atlas:keystone_glass_meridians_keystone",
		"atlas:keystone_nirvana_keystone",
		"atlas:keystone_utmost_yin_keystone",
		"atlas:keystone_unyielding_breath_keystone",
		"atlas:note_still_heart_notable",
		"atlas:note_clear_heart_notable",
		"atlas:note_steeled_heart_notable",
		"atlas:note_warm_heart_notable",
		"atlas:note_heart_of_flame_notable",
		"atlas:note_ember_eye_notable",
		"atlas:note_unwavering_faith_notable",
		"atlas:note_furnace_spirit_notable",
		"atlas:note_night_watch_notable",
		"atlas:cap_cap_15_capability",
		"atlas:cap_cap_16_capability",
		"atlas:cap_cap_17_capability",
		"res://assets/icons/arts/art_the_road_in_a_dream.png",
		"res://assets/icons/arts/art_mind_thorn.png",
		"res://assets/icons/arts/art_mind_blanking_ink_curse.png",
		"res://assets/icons/arts/art_the_moon_in_the_water.png",
		"res://assets/icons/arts/art_nirvana_of_the_red_wall.png",
		"res://assets/icons/techniques/tech_empty_mountain_sutra.png",
		"res://assets/icons/techniques/tech_still_water_mirror_canon.png",
		"res://assets/icons/traits/enlightened.png",
		"res://assets/icons/traits/keen_soul.png",
		"res://assets/icons/traits/reborn_soul.png",
		"res://assets/icons/traits/spirit_eyed.png",
	],
}

## Ordered category list for deterministic fallback rotation when >25 Ways of one category compete.
const _ALL_CATEGORIES: Array[String] = [
	"arms", "arts", "companion", "craft", "defense", "element", "heaven", "life", "rules", "soul"
]

## Immutable read-only caches strictly keyed by resource path / atlas key (zero unkeyed state).
static var _atlas_by_path: Dictionary = {}  # json_path -> Dictionary
static var _sheet_cache: Dictionary = {}  # sheet_path -> Texture2D
static var _atlas_tex_cache: Dictionary = {}  # "json_path|key" -> AtlasTexture
static var _file_tex_cache: Dictionary = {}  # res_path -> Texture2D


## Returns the deterministic painted medallion reference key for [param way_dict]
## (`"atlas:<key>"` or `"res://assets/icons/..."`), never a `sym_*` symbol.
static func icon_key(way_dict: Dictionary, gd: GameData = null) -> String:
	var cands: Array[String] = _candidate_refs(way_dict, gd)
	for ref in cands:
		if _ref_exists(ref):
			return ref
	return HARD_FALLBACK_REF


## Resolves the painted medallion [Texture2D] for [param way_dict] using the 4-tier cascade
## (hero override -> element start/pool -> domain pool -> category fallback). Never returns null
## for valid game assets and never falls back to `sym_*` stickers.
static func icon_texture(way_dict: Dictionary, gd: GameData = null) -> Texture2D:
	var cands: Array[String] = _candidate_refs(way_dict, gd)
	for ref in cands:
		var tex: Texture2D = _load_ref(ref)
		if tex != null:
			return tex
	return _load_ref(HARD_FALLBACK_REF)


## Resolves painted medallions for every Way in [param ways] (Array of Way Dictionaries),
## returning `{way_id: Texture2D}` while guaranteeing zero duplicate icon keys across all
## simultaneously offered Ways (stepping deterministically through each Way's domain pool on collision).
static func icon_textures_unique(ways: Array, gd: GameData = null) -> Dictionary:
	var out: Dictionary = {}
	var used_refs: Dictionary = {}
	var atlas_data: Dictionary = _load_atlas_index(ICONS_JSON_PATH)
	var extra_pool: Array = Array(atlas_data.get("keystones", [])) + Array(atlas_data.get("effects", [])) + Array(atlas_data.get("caps", []))
	for i in ways.size():
		var raw_w: Variant = ways[i]
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		var wid: String = str(w.get("id", "")).strip_edges()
		var map_key: String = wid if wid != "" else str(i)
		var cands: Array[String] = _candidate_refs(w, gd)
		var chosen_ref: String = ""
		var chosen_tex: Texture2D = null
		for ref in cands:
			if used_refs.has(ref):
				continue
			var tex: Texture2D = _load_ref(ref)
			if tex != null:
				chosen_ref = ref
				chosen_tex = tex
				break
		if chosen_tex == null and not extra_pool.is_empty():
			var h: int = _fnv1a("%s|%d|extra" % [map_key, i])
			var n: int = extra_pool.size()
			for step in n:
				var k: String = "atlas:" + str(extra_pool[(h + step) % n])
				if used_refs.has(k):
					continue
				var tex2: Texture2D = _load_ref(k)
				if tex2 != null:
					chosen_ref = k
					chosen_tex = tex2
					break
		if chosen_tex == null:
			chosen_ref = HARD_FALLBACK_REF
			chosen_tex = _load_ref(HARD_FALLBACK_REF)
		if chosen_ref != "":
			used_refs[chosen_ref] = true
		out[map_key] = chosen_tex
	return out


## Safely parses [code]way_dict.accent[/code] into a [Color], falling back to antique brass
## ([constant DEFAULT_ACCENT]) when missing, empty, or malformed.
static func accent_color(way_dict: Dictionary) -> Color:
	var raw: String = str(way_dict.get("accent", "")).strip_edges()
	if raw == "":
		return DEFAULT_ACCENT
	return Color.from_string(raw, DEFAULT_ACCENT)


## Resolves a packed `di-sheet-0..3.webp` [AtlasTexture] medallion for a Start, Notable,
## Capstone, Small, or Road node on `WayGraphView` so Way graphs share visual parity with `Đạo Đồ`.
static func node_texture(node_dict: Dictionary, way_dict: Dictionary, gd: GameData = null) -> Texture2D:
	var enriched_way: Dictionary = _enrich_way(way_dict, gd)
	var wid: String = str(enriched_way.get("id", "")).strip_edges()
	var cat: String = str(enriched_way.get("category", "")).strip_edges().to_lower()
	var kind_raw: String = str(node_dict.get("kind", "notable")).strip_edges()
	var kind: String = _normalize_node_kind(kind_raw)
	var nid: String = str(node_dict.get("id", ""))
	var nname: String = str(node_dict.get("name", ""))
	var effect_s: String = str(node_dict.get("effect", "")).strip_edges()
	var atlas_data: Dictionary = _load_atlas_index(ICONS_JSON_PATH)
	var atlas_map: Dictionary = atlas_data.get("atlas", {}) as Dictionary

	if kind == "start":
		var elem_k: String = _element_key_of(enriched_way)
		if elem_k != "" and ELEMENT_START_KEYS.has(elem_k):
			var etex: Texture2D = _load_ref(str(ELEMENT_START_KEYS[elem_k]))
			if etex != null:
				return etex
		for ref in _candidate_refs(enriched_way, null):
			if ref.begins_with("atlas:"):
				var atex: Texture2D = _load_ref(ref)
				if atex != null:
					return atex
		return _load_ref(str(CATEGORY_FALLBACKS.get(cat, HARD_FALLBACK_REF)))

	if kind == "capstone":
		var keystones: Array = Array(atlas_data.get("keystones", []))
		var cat_ks: Array[String] = []
		var elem_k: String = _element_key_of(enriched_way)
		if elem_k != "" and ELEMENT_POOLS.has(elem_k):
			for r in Array(ELEMENT_POOLS[elem_k]):
				var rs: String = str(r)
				if rs.begins_with("atlas:keystone_"):
					cat_ks.append(rs.trim_prefix("atlas:"))
		if CATEGORY_POOLS.has(cat):
			for r in Array(CATEGORY_POOLS[cat]):
				var rs: String = str(r)
				if rs.begins_with("atlas:keystone_"):
					var ak: String = rs.trim_prefix("atlas:")
					if not cat_ks.has(ak):
						cat_ks.append(ak)
		var seed_str: String = "%s|cap|%s|%s|%s" % [wid, nid, nname, effect_s]
		var pool: Array = cat_ks if cat_ks.size() >= 4 else keystones
		if not pool.is_empty():
			var idx: int = _fnv1a(seed_str) % pool.size()
			var ktex: Texture2D = atlas_texture(str(pool[idx]))
			if ktex != null:
				return ktex
		return _load_ref(str(CATEGORY_FALLBACKS.get(cat, HARD_FALLBACK_REF)))

	if kind == "small" or kind == "road":
		var mods: Array = Array(node_dict.get("mods", []))
		if not mods.is_empty() and mods[0] is Dictionary:
			var stat_k: String = str((mods[0] as Dictionary).get("stat", "")).strip_edges()
			if stat_k != "":
				var sc_key: String = "statc_%s_small" % stat_k
				if atlas_map.has(sc_key):
					var stex: Texture2D = atlas_texture(sc_key)
					if stex != null:
						return stex
		if kind == "road":
			var elem_r: String = _element_key_of(enriched_way)
			var rkey: String = "road_%s_%d" % [elem_r if elem_r != "" else "hub", _fnv1a("%s|%s" % [wid, nid]) % 2]
			if atlas_map.has(rkey):
				var rtex: Texture2D = atlas_texture(rkey)
				if rtex != null:
					return rtex
			return atlas_texture("road_hub_0")
		var stats_list: Array = Array(atlas_data.get("statc", []))
		if not stats_list.is_empty():
			var sidx: int = _fnv1a("%s|small|%s|%s" % [wid, nid, cat]) % stats_list.size()
			var sm_tex: Texture2D = atlas_texture(str(stats_list[sidx]))
			if sm_tex != null:
				return sm_tex

	# Notable (and fallback): prefer thematic atlas notables/effects from category + element pools, then all notables
	var notable_pool: Array[String] = []
	var elem_n: String = _element_key_of(enriched_way)
	if elem_n != "" and ELEMENT_POOLS.has(elem_n):
		for r in Array(ELEMENT_POOLS[elem_n]):
			var rs: String = str(r)
			if rs.begins_with("atlas:note_") or rs.begins_with("atlas:effect_"):
				notable_pool.append(rs.trim_prefix("atlas:"))
	if CATEGORY_POOLS.has(cat):
		for r in Array(CATEGORY_POOLS[cat]):
			var rs: String = str(r)
			if rs.begins_with("atlas:note_") or rs.begins_with("atlas:effect_") or rs.begins_with("atlas:cap_"):
				var ak: String = rs.trim_prefix("atlas:")
				if not notable_pool.has(ak):
					notable_pool.append(ak)
	if notable_pool.is_empty():
		for ek in Array(atlas_data.get("effects", [])):
			notable_pool.append(str(ek))
		for nk in Array(atlas_data.get("notables", [])):
			notable_pool.append(str(nk))
			if notable_pool.size() >= 64:
				break
	if not notable_pool.is_empty():
		var nseed: String = "%s|notable|%s|%s|%s" % [wid, nid, nname, effect_s]
		var nidx: int = _fnv1a(nseed) % notable_pool.size()
		var ntex: Texture2D = atlas_texture(notable_pool[nidx])
		if ntex != null:
			return ntex
	return _load_ref(str(CATEGORY_FALLBACKS.get(cat, HARD_FALLBACK_REF)))


## Loads and returns an immutable cached [AtlasTexture] for [param atlas_key] from
## [param json_path] (`assets/icons/dao_do/game/icons.json`), or null if unknown.
static func atlas_texture(atlas_key: String, json_path: String = ICONS_JSON_PATH) -> Texture2D:
	var clean_key: String = atlas_key.strip_edges()
	if clean_key == "":
		return null
	var cache_key: String = "%s|%s" % [json_path, clean_key]
	if _atlas_tex_cache.has(cache_key):
		return _atlas_tex_cache[cache_key] as Texture2D
	var idx_data: Dictionary = _load_atlas_index(json_path)
	var atlas_map: Dictionary = idx_data.get("atlas", {}) as Dictionary
	if not atlas_map.has(clean_key):
		return null
	var entry: Array = Array(atlas_map[clean_key])
	if entry.size() < 4:
		return null
	var sheet_idx: int = int(entry[0])
	var sheet_paths: Array = Array(idx_data.get("sheet_paths", []))
	if sheet_idx < 0 or sheet_idx >= sheet_paths.size():
		return null
	var sheet_tex: Texture2D = _load_sheet(str(sheet_paths[sheet_idx]))
	if sheet_tex == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = sheet_tex
	at.region = Rect2(float(entry[1]), float(entry[2]), float(entry[3]), float(entry[3]))
	_atlas_tex_cache[cache_key] = at
	return at


# --- Pure internal helpers -------------------------------------------------------------------------


static func _candidate_refs(way_dict: Dictionary, gd: GameData) -> Array[String]:
	var w: Dictionary = _enrich_way(way_dict, gd)
	var wid: String = str(w.get("id", "")).strip_edges().to_lower()
	var cat: String = str(w.get("category", "")).strip_edges().to_lower()
	var theme_stats: Array = Array(w.get("theme_stats", []))
	var primary_stat: String = str(theme_stats[0]).strip_edges() if not theme_stats.is_empty() else ""
	var out: Array[String] = []
	var seen: Dictionary = {}

	# Tier 1: Curated hero override
	if wid != "" and HERO_ICONS.has(wid):
		_push_unique(out, seen, str(HERO_ICONS[wid]))

	# Tier 2: Element start medallion / elemental pool
	var elem_k: String = _element_key_of(w)
	if elem_k != "" and ELEMENT_POOLS.has(elem_k):
		var epool: Array = Array(ELEMENT_POOLS[elem_k])
		if wid == elem_k or str(w.get("element", "")).strip_edges().to_lower() == elem_k:
			for r in epool:
				_push_unique(out, seen, str(r))
		else:
			var eh: int = _fnv1a("%s|%s|elem" % [wid, elem_k])
			for step in epool.size():
				_push_unique(out, seen, str(epool[(eh + step) % epool.size()]))

	# Tier 3: Deterministic category domain pool seeded by way.id + category + theme_stats[0]
	var seed_key: String = "%s|%s|%s" % [wid, cat, primary_stat]
	var h: int = _fnv1a(seed_key)
	if CATEGORY_POOLS.has(cat):
		var cpool: Array = Array(CATEGORY_POOLS[cat])
		var n: int = cpool.size()
		for step in n:
			_push_unique(out, seen, str(cpool[(h + step) % n]))

	# Tier 3b: Theme-stat bronze medallions from icons.json (deep uniqueness reserve)
	var atlas_map: Dictionary = _load_atlas_index(ICONS_JSON_PATH).get("atlas", {}) as Dictionary
	for raw_st in theme_stats:
		var st_key: String = "statc_%s_small" % str(raw_st).strip_edges()
		if atlas_map.has(st_key):
			_push_unique(out, seen, "atlas:" + st_key)

	# Tier 4: Category medallion fallback
	if CATEGORY_FALLBACKS.has(cat):
		_push_unique(out, seen, str(CATEGORY_FALLBACKS[cat]))

	# Cross-category deterministic reserve (strictly for extreme >25 same-category unique batches)
	var cat_start: int = h % _ALL_CATEGORIES.size()
	for ci in _ALL_CATEGORIES.size():
		var other_cat: String = _ALL_CATEGORIES[(cat_start + ci) % _ALL_CATEGORIES.size()]
		if other_cat == cat:
			continue
		var opool: Array = Array(CATEGORY_POOLS.get(other_cat, []))
		if not opool.is_empty():
			_push_unique(out, seen, str(opool[(h + ci) % opool.size()]))

	_push_unique(out, seen, HARD_FALLBACK_REF)
	return out


static func _push_unique(out: Array[String], seen: Dictionary, ref: String) -> void:
	if ref == "" or seen.has(ref):
		return
	seen[ref] = true
	out.append(ref)


static func _enrich_way(way_dict: Dictionary, gd: GameData) -> Dictionary:
	if gd == null or way_dict.is_empty():
		return way_dict
	var has_cat: bool = str(way_dict.get("category", "")).strip_edges() != ""
	var has_stats: bool = not Array(way_dict.get("theme_stats", [])).is_empty()
	var has_req: bool = way_dict.has("req")
	if has_cat and has_stats and has_req:
		return way_dict
	var wid: String = str(way_dict.get("id", "")).strip_edges()
	if wid == "" or gd.registry == null or not gd.registry.has_file("dao"):
		return way_dict
	var dao_doc: Dictionary = gd.file("dao")
	for raw_w in Array(dao_doc.get("ways", [])):
		if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) == wid:
			var merged: Dictionary = (raw_w as Dictionary).duplicate()
			for k in way_dict:
				merged[k] = way_dict[k]
			return merged
	return way_dict


static func _element_key_of(way_dict: Dictionary) -> String:
	var wid: String = str(way_dict.get("id", "")).strip_edges().to_lower()
	if ELEMENT_START_KEYS.has(wid):
		return wid
	var explicit: String = str(way_dict.get("element", "")).strip_edges().to_lower()
	if ELEMENT_START_KEYS.has(explicit):
		return explicit
	var req_v: Variant = way_dict.get("req", null)
	if req_v is Dictionary:
		var req: Dictionary = req_v as Dictionary
		for sub_key in ["elements", "variants"]:
			var sub_v: Variant = req.get(sub_key, null)
			if sub_v is Dictionary and (sub_v as Dictionary).size() == 1:
				var only_k: String = str((sub_v as Dictionary).keys()[0]).strip_edges().to_lower()
				if ELEMENT_START_KEYS.has(only_k):
					return only_k
	return ""


static func _normalize_node_kind(raw: String) -> String:
	if raw == "S":
		return "start"
	match raw.to_lower():
		"start":
			return "start"
		"capstone", "keystone", "k":
			return "capstone"
		"notable", "n":
			return "notable"
		"small", "s":
			return "small"
		"road", "r":
			return "road"
	return "notable"


static func _ref_exists(ref: String) -> bool:
	if ref.begins_with("atlas:"):
		var atlas_map: Dictionary = _load_atlas_index(ICONS_JSON_PATH).get("atlas", {}) as Dictionary
		return atlas_map.has(ref.trim_prefix("atlas:"))
	if ref.begins_with("res://"):
		return ResourceLoader.exists(ref)
	return false


static func _load_ref(ref: String) -> Texture2D:
	if ref.begins_with("atlas:"):
		return atlas_texture(ref.trim_prefix("atlas:"))
	if ref.begins_with("res://"):
		if _file_tex_cache.has(ref):
			return _file_tex_cache[ref] as Texture2D
		if not ResourceLoader.exists(ref):
			return null
		var loaded: Resource = load(ref)
		if loaded is Texture2D:
			_file_tex_cache[ref] = loaded
			return loaded as Texture2D
	return null


static func _load_sheet(sheet_path: String) -> Texture2D:
	if _sheet_cache.has(sheet_path):
		return _sheet_cache[sheet_path] as Texture2D
	if not ResourceLoader.exists(sheet_path):
		return null
	var loaded: Resource = load(sheet_path)
	if loaded is Texture2D:
		_sheet_cache[sheet_path] = loaded
		return loaded as Texture2D
	return null


static func _load_atlas_index(json_path: String) -> Dictionary:
	if _atlas_by_path.has(json_path):
		return _atlas_by_path[json_path] as Dictionary
	var empty_doc: Dictionary = {
		"sheet_paths": [],
		"atlas": {},
		"keystones": [],
		"effects": [],
		"caps": [],
		"notables": [],
		"statc": [],
	}
	if not FileAccess.file_exists(json_path):
		_atlas_by_path[json_path] = empty_doc
		return empty_doc
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (parsed is Dictionary):
		_atlas_by_path[json_path] = empty_doc
		return empty_doc
	var d: Dictionary = parsed as Dictionary
	var base_dir: String = json_path.get_base_dir()
	var sheet_paths: Array = []
	for sh in Array(d.get("sheets", [])):
		if sh is Array and not (sh as Array).is_empty():
			sheet_paths.append(base_dir.path_join(str((sh as Array)[0])))
	var atlas_map: Dictionary = d.get("atlas", {}) if d.get("atlas") is Dictionary else {}
	var keystones: Array = []
	var effects: Array = []
	var caps: Array = []
	var notables: Array = []
	var statc: Array = []
	for raw_k in atlas_map.keys():
		var k: String = str(raw_k)
		if k.begins_with("keystone_"):
			keystones.append(k)
		elif k.begins_with("effect_"):
			effects.append(k)
		elif k.begins_with("cap_"):
			caps.append(k)
		elif k.begins_with("note_"):
			notables.append(k)
		elif k.begins_with("statc_"):
			statc.append(k)
	keystones.sort()
	effects.sort()
	caps.sort()
	notables.sort()
	statc.sort()
	var doc: Dictionary = {
		"sheet_paths": sheet_paths,
		"atlas": atlas_map,
		"keystones": keystones,
		"effects": effects,
		"caps": caps,
		"notables": notables,
		"statc": statc,
	}
	_atlas_by_path[json_path] = doc
	return doc


static func _fnv1a(text: String) -> int:
	var h: int = 2166136261
	var bytes: PackedByteArray = text.to_utf8_buffer()
	for b in bytes:
		h = ((h ^ int(b)) * 16777619) & 0x7FFFFFFF
	return h
