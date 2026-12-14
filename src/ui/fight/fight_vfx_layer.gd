class_name FightVfxLayer
extends Node

## Emitted when opposing projectiles collide mid-stage (`is_tier3` is true for Tier-3 clashes).
signal mid_stage_clash_triggered(is_tier3: bool)
## Option 1: Restrained Sumi-Ink & Physical Choreography combat VFX layer for [FightScreen].
##
## Replaces static sprite stamps with hand-painted procedural calligraphy brush strokes (`Line2D`
## + `vfx_ink_ribbon.gdshader`), organic wet-ink shockwave rings (`vfx_ink_ring.gdshader`),
## lightweight batched ink/ember/petal/shard motes, tactile portrait lunge/recoil/tilt choreography,
## restrained classical scroll typography, sleek Option B rectangular portrait Ward barrier frames,
## and full HD panoramic Tier-3 Domain Background Takeovers (`assets/vfx/masks/domains/*.webp`
## + watercolor ink-bleed `vfx_domain_wash.gdshader`).
##
## Strictly respects Song-Ming mineral-pigment Palette v2 & colourblind remaps, 1x/2x/4x speed
## compression with a hard >= 120 ms beat floor, <= 3 flashes/s photosensitivity cap, reduced_motion
## calm fallbacks, LogDrawer suppression, and deterministic scrub-safe teardown.

const SHADER_INK_RIBBON: Shader = preload("res://src/ui/fight/shaders/vfx_ink_ribbon.gdshader")
const SHADER_INK_RING: Shader = preload("res://src/ui/fight/shaders/vfx_ink_ring.gdshader")
const SHADER_WARD_MANDALA: Shader = preload("res://src/ui/fight/shaders/vfx_ward_mandala.gdshader")
const SHADER_DOMAIN_WASH: Shader = preload("res://src/ui/fight/shaders/vfx_domain_wash.gdshader")
const SHADER_PORTRAIT_JUICE: Shader = preload("res://src/ui/fight/shaders/vfx_portrait_juice.gdshader")
const SHADER_PROP_BURN: Shader = preload("res://src/ui/fight/shaders/vfx_prop_burn.gdshader")
const SHADER_EARTH_FISSURE: Shader = preload("res://src/ui/fight/shaders/vfx_earth_fissure.gdshader")
const SHADER_BLADE_ARC: Shader = preload("res://src/ui/fight/shaders/vfx_blade_arc.gdshader")
const SHADER_ENERGY_BOLT: Shader = preload("res://src/ui/fight/shaders/vfx_energy_bolt.gdshader")
const SHADER_IMPACT_BLOOM: Shader = preload("res://src/ui/fight/shaders/vfx_impact_bloom.gdshader")
const SHADER_QI_BEAM: Shader = preload("res://src/ui/fight/shaders/vfx_qi_beam.gdshader")
const SHADER_FLIPBOOK: Shader = preload("res://src/ui/fight/shaders/vfx_flipbook.gdshader")
const SHADER_FLIPBOOK_ADD: Shader = preload("res://src/ui/fight/shaders/vfx_flipbook_add.gdshader")
const SHADER_AURA_COLUMN: Shader = preload("res://src/ui/fight/shaders/vfx_aura_column.gdshader")
const SHADER_DAO_ARRAY: Shader = preload("res://src/ui/fight/shaders/vfx_dao_array.gdshader")

const PROP_TEX_TALISMAN := "res://assets/vfx/props/talisman_slip.webp"
const PROP_TEX_LOTUS_PETAL := "res://assets/vfx/props/lotus_petal.webp"
const PROP_TEX_MIST_PUFF := "res://assets/vfx/props/soft_mist_puff.webp"
const PROP_TEX_PHOENIX_FEATHER := "res://assets/vfx/props/phoenix_feather.webp"
const PROP_TEX_ICE_SHARD := "res://assets/vfx/props/ice_shard.webp"
const PROP_TEX_BAMBOO_LEAF := "res://assets/vfx/props/bamboo_leaf.webp"
const PROP_TEX_GOLD_COIN := "res://assets/vfx/props/gold_coin.webp"
const PROP_TEX_SOUL_WISP := "res://assets/vfx/props/soul_wisp.webp"
const PROP_TEX_STAR_SPARK := "res://assets/vfx/props/star_spark.webp"
const PROP_TEX_WATER_SPLASH := "res://assets/vfx/props/water_splash.webp"
const PROP_TEX_RUNE_MOTE := "res://assets/vfx/props/rune_mote.webp"
const PROP_TEX_EMBER_SPARK := "res://assets/vfx/props/ember_spark.webp"
const PROP_TEX_ACUPUNCTURE_NEEDLE := "res://assets/vfx/props/acupuncture_needle.webp"
const PROP_TEX_CRIMSON_THORN := "res://assets/vfx/props/crimson_thorn.webp"
const PROP_TEX_PHUBAO_CHANNEL_SEAL := "res://assets/vfx/props/prop_phubao_channel_seal.webp"

## Maximum simultaneous persistent portrait status aura overlays per side.
const MAX_STATUS_AURAS: int = 3
## Bounded particle pool size for matchup-reactive Duel Scroll arena weather.
const MAX_WEATHER_MOTES: int = 18

## Persistent additive portrait status & debuff aura textures (`512x682`, empty 55% center oval).
const STATUS_AURA_TEXTURES := {
	"burn": "res://assets/vfx/status_auras/aura_burn.webp",
	"bleed": "res://assets/vfx/status_auras/aura_bleed.webp",
	"frost": "res://assets/vfx/status_auras/aura_frost.webp",
	"poison": "res://assets/vfx/status_auras/aura_poison.webp",
	"shadow_curse": "res://assets/vfx/status_auras/aura_shadow_curse.webp",
	"sealed_bound": "res://assets/vfx/status_auras/aura_sealed_bound.webp",
	"empowered": "res://assets/vfx/status_auras/aura_empowered.webp",
	"regen_vitality": "res://assets/vfx/status_auras/aura_regen_vitality.webp",
}

## Additive horizontal phantom strike sprites for Spirit Beasts & Spirit Insects (`512x256`).
const COMPANION_STRIKE_TEXTURES := {
	"dragon": "res://assets/vfx/companions/comp_dragon_claw.webp",
	"phoenix": "res://assets/vfx/companions/comp_phoenix_dive.webp",
	"tiger": "res://assets/vfx/companions/comp_tiger_fang.webp",
	"wolf": "res://assets/vfx/companions/comp_wolf_frost_lunge.webp",
	"tortoise": "res://assets/vfx/companions/comp_tortoise_stomp.webp",
	"insect": "res://assets/vfx/companions/comp_insect_swarm.webp",
	"crane": "res://assets/vfx/companions/comp_crane_gale.webp",
	"fox": "res://assets/vfx/companions/comp_spirit_fox_wisp.webp",
}

const RIG_TEX_SWORD_INTENT := "res://assets/vfx/xianxia/sword_intent_blade.webp"
const RIG_TEX_IRON_CHAIN := "res://assets/vfx/xianxia/iron_chain_link.webp"
const RIG_TEX_CURSE_SEAL := "res://assets/vfx/xianxia/curse_seal_lock.webp"
const RIG_TEX_TEMPLE_BELL := "res://assets/vfx/xianxia/golden_temple_bell.webp"
const RIG_TEX_BRONZE_FURNACE := "res://assets/vfx/xianxia/bronze_furnace_crest.webp"
const RIG_TEX_JADE_VINE := "res://assets/vfx/xianxia/jade_vine_crest.webp"
const RIG_TEX_SPIRIT_LANTERN := "res://assets/vfx/xianxia/spirit_lantern_rig.webp"
const RIG_TEX_TALISMAN_FAN := "res://assets/vfx/xianxia/talisman_fan_rig.webp"
const RIG_TEX_FROST_CROWN := "res://assets/vfx/xianxia/frost_crown_rig.webp"
const RIG_TEX_CRANE_GALE := "res://assets/vfx/xianxia/crane_gale_ribbon.webp"
const RIG_TEX_PHOENIX_PLUME := "res://assets/vfx/xianxia/phoenix_plume_crest.webp"
const RIG_TEX_STONE_STELE := "res://assets/vfx/xianxia/stone_stele_pillar.webp"
const RIG_TEX_THUNDER_DRUM := "res://assets/vfx/xianxia/thunder_drum_coil.webp"
const RIG_TEX_GUQIN_CHORD := "res://assets/vfx/xianxia/guqin_chord_arc.webp"

const FLIPBOOK_HEAL_LOTUS := "res://assets/vfx/flipbooks/heal_lotus_bloom.webp"
const FLIPBOOK_HEAL_SPRING := "res://assets/vfx/flipbooks/heal_spirit_spring.webp"
const FLIPBOOK_HEAL_FURNACE := "res://assets/vfx/flipbooks/heal_golden_furnace.webp"
const FLIPBOOK_HEAL_LANTERN := "res://assets/vfx/flipbooks/heal_soul_lantern.webp"
const FLIPBOOK_HEAL_CRIMSON := "res://assets/vfx/flipbooks/heal_crimson_rebirth.webp"
const FLIPBOOK_HEAL_JADE_RAIN := "res://assets/vfx/flipbooks/heal_jade_rain.webp"
const FLIPBOOK_HEAL_NEEDLE := "res://assets/vfx/flipbooks/heal_needle_meridian.webp"
const FLIPBOOK_HEAL_STARLIGHT := "res://assets/vfx/flipbooks/heal_starlight_dew.webp"

const FLIPBOOK_IMP_CLASH := "res://assets/vfx/flipbooks/imp_clash_shockwave.webp"
const FLIPBOOK_IMP_KO := "res://assets/vfx/flipbooks/imp_ko_heaven_shatter.webp"
const FLIPBOOK_IMP_WARD_SHATTER := "res://assets/vfx/flipbooks/imp_ward_shatter_shards.webp"
const FLIPBOOK_IMP_TALISMAN := "res://assets/vfx/flipbooks/imp_talisman_detonate.webp"
const FLIPBOOK_IMP_MARTIAL := "res://assets/vfx/flipbooks/imp_body_martial_burst.webp"
const FLIPBOOK_IMP_POISON := "res://assets/vfx/flipbooks/imp_poison_blight_bloom.webp"

const WARD_SPIRIT_BARRIER_PATH := "res://assets/vfx/wards/ward_spirit_barrier.webp"
const WARD_HEX_CLOUD_SHELL_PATH := "res://assets/vfx/wards/ward_hex_cloud_shell.webp"
const WARD_BRASS_BELL_DOME_PATH := "res://assets/vfx/wards/ward_brass_bell_dome.webp"
const WARD_SWORD_ARRAY_RING_PATH := "res://assets/vfx/wards/ward_sword_array_ring.webp"
const WARD_FROST_GLACIER_WALL_PATH := "res://assets/vfx/wards/ward_frost_glacier_wall.webp"
const WARD_JADE_LOTUS_VEIL_PATH := "res://assets/vfx/wards/ward_jade_lotus_veil.webp"
const WARD_OBSIDIAN_VOID_MIRROR_PATH := "res://assets/vfx/wards/ward_obsidian_void_mirror.webp"
const WARD_FLAME_PHOENIX_AEGIS_PATH := "res://assets/vfx/wards/ward_flame_phoenix_aegis.webp"
const WARD_EARTH_MOUNTAIN_STELE_PATH := "res://assets/vfx/wards/ward_earth_mountain_stele.webp"
const WARD_TALISMAN_VAJRA_SEAL_PATH := "res://assets/vfx/wards/ward_talisman_vajra_seal.webp"

## Maximum number of simultaneous concentric stacked ward barrier layers rendered per side.
const MAX_STACKED_WARDS: int = 4

const _WARD_STYLE_TEXTURES := {
	"brass_bell": WARD_BRASS_BELL_DOME_PATH,
	"bell": WARD_BRASS_BELL_DOME_PATH,
	"sword": WARD_SWORD_ARRAY_RING_PATH,
	"blade": WARD_SWORD_ARRAY_RING_PATH,
	"frost_aegis": WARD_FROST_GLACIER_WALL_PATH,
	"frost": WARD_FROST_GLACIER_WALL_PATH,
	"ice": WARD_FROST_GLACIER_WALL_PATH,
	"jade_lotus": WARD_JADE_LOTUS_VEIL_PATH,
	"lotus": WARD_JADE_LOTUS_VEIL_PATH,
	"obsidian": WARD_OBSIDIAN_VOID_MIRROR_PATH,
	"void": WARD_OBSIDIAN_VOID_MIRROR_PATH,
	"flame": WARD_FLAME_PHOENIX_AEGIS_PATH,
	"fire": WARD_FLAME_PHOENIX_AEGIS_PATH,
	"phoenix": WARD_FLAME_PHOENIX_AEGIS_PATH,
	"earth": WARD_EARTH_MOUNTAIN_STELE_PATH,
	"mountain": WARD_EARTH_MOUNTAIN_STELE_PATH,
	"talisman": WARD_TALISMAN_VAJRA_SEAL_PATH,
	"vajra": WARD_TALISMAN_VAJRA_SEAL_PATH,
	"hex_cloud": WARD_HEX_CLOUD_SHELL_PATH,
	"porcelain": WARD_SPIRIT_BARRIER_PATH,
}
const PROJECTILE_SHADER_PATH := "res://src/ui/fight/shaders/vfx_projectile_sprite.gdshader"

const TRIB_VORTEX_HALO_PATH := "res://assets/vfx/tribulation/trib_sky_vortex_halo.webp"
const TRIB_PHASE2_SEAL_PATH := "res://assets/vfx/tribulation/trib_phase2_seal_burst.webp"
const TRIB_BOLT_PILLAR_PATH := "res://assets/vfx/tribulation/trib_heaven_bolt_pillar.webp"

## Portrait-synchronized fallback themes for all 15 Act XI + 8 Lv 110 Ascension Heavenly Tribulation bosses
## (overridden cleanly by authored entries in `vfx_recipes.json["tribulation_bosses"]`).
const _TRIBULATION_BOSS_DEFAULTS := {
	"tk_na_canh_loi_chuy": {
		"primary": "#E8C15A",
		"core": "#FFF4C8",
		"shadow": "#261C0A",
		"backdrop_primary": "#D4A43C",
		"backdrop_shadow": "#140F08",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_na_canh_loi_chuy.webp",
		"projectile_sprite": "proj_heavy_cleaver",
		"secondary_projectile": "proj_lightning_fork",
		"element": "metal",
		"mandala": "metal_anvil",
	},
	"tk_na_xich_phong_tuy": {
		"primary": "#E84B35",
		"core": "#FFD2B8",
		"shadow": "#2B0D0A",
		"backdrop_primary": "#D63F2B",
		"backdrop_shadow": "#190908",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_na_xich_phong_tuy.webp",
		"projectile_sprite": "proj_wind_crescent",
		"secondary_projectile": "proj_fire_phoenix",
		"element": "wind",
		"mandala": "crimson_gale",
	},
	"tk_na_thanh_loi_kiet": {
		"primary": "#2FD6B8",
		"core": "#D2FFF6",
		"shadow": "#0A2422",
		"backdrop_primary": "#28BFA6",
		"backdrop_shadow": "#081618",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_na_thanh_loi_kiet.webp",
		"projectile_sprite": "proj_lightning_fork",
		"secondary_projectile": "proj_water_dragon",
		"element": "lightning",
		"mandala": "jade_thunder",
	},
	"tk_na_cuu_viem_hoa": {
		"primary": "#F2542D",
		"core": "#FFE5A3",
		"shadow": "#2E0F08",
		"backdrop_primary": "#DF4A26",
		"backdrop_shadow": "#1A0A06",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_na_cuu_viem_hoa.webp",
		"projectile_sprite": "proj_fire_phoenix",
		"secondary_projectile": "proj_earth_meteor",
		"element": "fire",
		"mandala": "kiln_lotus",
	},
	"tk_na_tam_ma_dao_anh": {
		"primary": "#B482F5",
		"core": "#F2E5FF",
		"shadow": "#1B0F2E",
		"backdrop_primary": "#9A6CE0",
		"backdrop_shadow": "#10091E",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_na_tam_ma_dao_anh.webp",
		"projectile_sprite": "proj_eclipse_orb",
		"secondary_projectile": "proj_soul_wisp_skull",
		"element": "soul",
		"mandala": "phantom_mirror",
	},
	"tk_na_am_phong_hon": {
		"primary": "#66DFC4",
		"core": "#E2FFF7",
		"shadow": "#0B2220",
		"backdrop_primary": "#52C7AE",
		"backdrop_shadow": "#081515",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_na_am_phong_hon.webp",
		"projectile_sprite": "proj_guqin_wave",
		"secondary_projectile": "proj_soul_wisp_skull",
		"element": "soul",
		"mandala": "ghost_bell",
	},
	"tk_kim_loi_ton": {
		"primary": "#C98AE8",
		"core": "#FFEBA8",
		"shadow": "#20112E",
		"backdrop_primary": "#A86FD4",
		"backdrop_shadow": "#130A1E",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_kim_loi_ton.webp",
		"projectile_sprite": "proj_golden_palm",
		"secondary_projectile": "proj_lightning_fork",
		"element": "lightning",
		"mandala": "imperial_thunder",
	},
	"tk_cuu_tieu_hinh": {
		"primary": "#B8C9E8",
		"core": "#F2F7FF",
		"shadow": "#151B2B",
		"backdrop_primary": "#97ADD4",
		"backdrop_shadow": "#0D111C",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_cuu_tieu_hinh.webp",
		"projectile_sprite": "proj_spirit_sword",
		"secondary_projectile": "proj_heavy_cleaver",
		"element": "metal",
		"mandala": "iron_execution",
	},
	"tk_huyen_nhac_loi": {
		"primary": "#E0A23B",
		"core": "#FFF0BD",
		"shadow": "#1F170C",
		"backdrop_primary": "#C98C2E",
		"backdrop_shadow": "#130E08",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_huyen_nhac_loi.webp",
		"projectile_sprite": "proj_earth_meteor",
		"secondary_projectile": "proj_golden_palm",
		"element": "earth",
		"mandala": "mountain_seal",
	},
	"tk_thien_hoa_kiem": {
		"primary": "#E83A30",
		"core": "#FFD9A8",
		"shadow": "#2D0A0A",
		"backdrop_primary": "#D43228",
		"backdrop_shadow": "#190707",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_thien_hoa_kiem.webp",
		"projectile_sprite": "proj_fire_phoenix",
		"secondary_projectile": "proj_spirit_sword",
		"element": "fire",
		"mandala": "cauldron_flame",
	},
	"tk_huyen_bang_loi": {
		"primary": "#4A9EFF",
		"core": "#E3F6FF",
		"shadow": "#0B1A33",
		"backdrop_primary": "#3B86E8",
		"backdrop_shadow": "#071122",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_huyen_bang_loi.webp",
		"projectile_sprite": "proj_ice_lance",
		"secondary_projectile": "proj_lightning_fork",
		"element": "ice",
		"mandala": "frost_thunder",
	},
	"tk_ngu_hanh_loi": {
		"primary": "#E6C46A",
		"core": "#FFFBF0",
		"shadow": "#181F26",
		"backdrop_primary": "#68B8A4",
		"backdrop_shadow": "#0D141B",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_ngu_hanh_loi.webp",
		"projectile_sprite": "proj_star_comet",
		"secondary_projectile": "proj_lightning_fork",
		"element": "chaos",
		"mandala": "five_elements",
	},
	"tk_tam_ma_loi_anh": {
		"primary": "#8BA4F0",
		"core": "#F2F6FF",
		"shadow": "#101730",
		"backdrop_primary": "#728CE0",
		"backdrop_shadow": "#0A0F22",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_tam_ma_loi_anh.webp",
		"projectile_sprite": "proj_eclipse_orb",
		"secondary_projectile": "proj_star_comet",
		"element": "soul",
		"mandala": "astral_mirror",
	},
	"tk_u_minh_than_kiep": {
		"primary": "#A8C8D4",
		"core": "#EFFBFF",
		"shadow": "#121B21",
		"backdrop_primary": "#87AEB8",
		"backdrop_shadow": "#0A1014",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_u_minh_than_kiep.webp",
		"projectile_sprite": "proj_spear_lance",
		"secondary_projectile": "proj_soul_wisp_skull",
		"element": "soul",
		"mandala": "nether_fissure",
	},
	"tk_nghiep_hoa_loi_kiep": {
		"primary": "#DC2E3E",
		"core": "#FFD4B8",
		"shadow": "#29090D",
		"backdrop_primary": "#C42434",
		"backdrop_shadow": "#170609",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_nghiep_hoa_loi_kiep.webp",
		"projectile_sprite": "proj_blood_sickle",
		"secondary_projectile": "proj_lightning_fork",
		"element": "blood",
		"mandala": "karmic_chains",
	},
	# --- 8 Lv 110 Ascension Heavenly Tribulation Bosses (Celestial / Void-Gold Immediate VFX + SFX Fallbacks) ---
	"tk_asc_kim_cuong_thien_hinh": {
		"primary": "#F2CF66",
		"core": "#FFFBE0",
		"shadow": "#1D1608",
		"backdrop_primary": "#D9AF3E",
		"backdrop_shadow": "#100C06",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_kim_loi_ton.webp",
		"projectile_sprite": "proj_golden_palm",
		"secondary_projectile": "proj_lightning_fork",
		"element": "metal",
		"mandala": "imperial_thunder",
		"sfx_boss_id": "tk_kim_loi_ton",
	},
	"tk_asc_thai_son_ap_dinh": {
		"primary": "#E6B44C",
		"core": "#FFF5CF",
		"shadow": "#21170B",
		"backdrop_primary": "#C99636",
		"backdrop_shadow": "#130D07",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_huyen_nhac_loi.webp",
		"projectile_sprite": "proj_earth_meteor",
		"secondary_projectile": "proj_golden_palm",
		"element": "earth",
		"mandala": "mountain_seal",
		"sfx_boss_id": "tk_huyen_nhac_loi",
	},
	"tk_asc_cuu_tieu_loi_bao": {
		"primary": "#D6A8FF",
		"core": "#FFF5C2",
		"shadow": "#1A102E",
		"backdrop_primary": "#A67CE8",
		"backdrop_shadow": "#0E081C",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_cuu_tieu_hinh.webp",
		"projectile_sprite": "proj_lightning_fork",
		"secondary_projectile": "proj_star_comet",
		"element": "lightning",
		"mandala": "imperial_thunder",
		"sfx_boss_id": "tk_cuu_tieu_hinh",
	},
	"tk_asc_thai_duong_chan_hoa": {
		"primary": "#FF8C3A",
		"core": "#FFF2B2",
		"shadow": "#2A1108",
		"backdrop_primary": "#E66D24",
		"backdrop_shadow": "#170906",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_thien_hoa_kiem.webp",
		"projectile_sprite": "proj_fire_phoenix",
		"secondary_projectile": "proj_star_comet",
		"element": "fire",
		"mandala": "cauldron_flame",
		"sfx_boss_id": "tk_thien_hoa_kiem",
	},
	"tk_asc_van_dao_tam_ma": {
		"primary": "#C492FF",
		"core": "#FFEBA8",
		"shadow": "#170D2B",
		"backdrop_primary": "#9E6EE0",
		"backdrop_shadow": "#0C071A",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_tam_ma_loi_anh.webp",
		"projectile_sprite": "proj_eclipse_orb",
		"secondary_projectile": "proj_soul_wisp_skull",
		"element": "soul",
		"mandala": "astral_mirror",
		"sfx_boss_id": "tk_tam_ma_loi_anh",
	},
	"tk_asc_thai_hu_hon_kiep": {
		"primary": "#8FD6F5",
		"core": "#FFF6D6",
		"shadow": "#0E1A2B",
		"backdrop_primary": "#6AB6DC",
		"backdrop_shadow": "#08101C",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_u_minh_than_kiep.webp",
		"projectile_sprite": "proj_ice_lance",
		"secondary_projectile": "proj_soul_wisp_skull",
		"element": "soul",
		"mandala": "nether_fissure",
		"sfx_boss_id": "tk_u_minh_than_kiep",
	},
	"tk_asc_khong_gian_liet_kiep": {
		"primary": "#EBC86E",
		"core": "#FFFDF2",
		"shadow": "#141026",
		"backdrop_primary": "#9C78DB",
		"backdrop_shadow": "#0A0817",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_ngu_hanh_loi.webp",
		"projectile_sprite": "proj_eclipse_orb",
		"secondary_projectile": "proj_lightning_fork",
		"element": "chaos",
		"mandala": "five_elements",
		"sfx_boss_id": "tk_ngu_hanh_loi",
	},
	"tk_asc_cuu_thien_pha_gioi": {
		"primary": "#F5C451",
		"core": "#FFF9DC",
		"shadow": "#240E16",
		"backdrop_primary": "#D94452",
		"backdrop_shadow": "#14070D",
		"flipbook": "res://assets/vfx/flipbooks/trib_tk_nghiep_hoa_loi_kiep.webp",
		"projectile_sprite": "proj_spirit_sword",
		"secondary_projectile": "proj_star_comet",
		"element": "metal",
		"mandala": "iron_execution",
		"sfx_boss_id": "tk_nghiep_hoa_loi_kiep",
	},
}

const _ELEMENT_PROJECTILE_SPRITES := {
	"kim": "proj_spirit_sword",
	"metal": "proj_spirit_sword",
	"moc": "proj_vine_spear",
	"wood": "proj_vine_spear",
	"thuy": "proj_water_dragon",
	"water": "proj_water_dragon",
	"hoa": "proj_fire_phoenix",
	"fire": "proj_fire_phoenix",
	"tho": "proj_earth_meteor",
	"earth": "proj_earth_meteor",
	"loi": "proj_lightning_fork",
	"lightning": "proj_lightning_fork",
	"thunder": "proj_lightning_fork",
	"bang": "proj_ice_lance",
	"ice": "proj_ice_lance",
	"cold": "proj_ice_lance",
	"phong": "proj_wind_crescent",
	"wind": "proj_wind_crescent",
	"am": "proj_soul_wisp_skull",
	"dark": "proj_soul_wisp_skull",
	"darkness": "proj_soul_wisp_skull",
	"soul": "proj_soul_wisp_skull",
	"duong": "proj_star_comet",
	"quang": "proj_star_comet",
	"light": "proj_star_comet",
	"blood": "proj_blood_sickle",
	"hon_don": "proj_eclipse_orb",
	"chaos": "proj_eclipse_orb",
	"neutral": "proj_golden_palm",
	"phys": "proj_golden_palm",
	"physical": "proj_golden_palm",
	"force": "proj_golden_palm",
}

## Maximum number of large Tier-3 flipbook textures retained in `_flipbook_cache` at once.
const MAX_T3_FLIPBOOK_CACHE: int = 16

## Hard minimum duration (milliseconds) for any combat VFX beat at every playback speed.
const MIN_BEAT_MS: int = 120
## Shared screen-wide photosensitivity flash cap (maximum flashes per 1000 ms sliding window).
const MAX_FLASHES_PER_SEC: int = 3
## Sliding window width (milliseconds) for the screen-wide flash budget.
const FLASH_WINDOW_MS: int = 1000
## Ward shield ratio threshold at or below which fracture notches and amber stress rim appear.
const WARD_LOW_RATIO: float = 0.30
## Default Ward barrier perimeter flow speed (degrees per second) when a recipe omits it.
const DEFAULT_WARD_ROT_DEG_PER_SEC: float = 12.0
## Minimum per-side/per-kind cooldown (milliseconds) between reactive playback status pulses.
const STATUS_PULSE_COOLDOWN_MS: int = 240
## Contrasting multi-ring spin speed/direction profiles for Daoist casting mandala stages.
const _DAO_SPIN_PROFILES: Array = [
	[0.62, -1.18, 0.88],   # Stately counter-spin
	[1.12, -0.58, 1.32],   # Brisk outer / slow counter inner
	[0.52, 1.22, -0.78],   # Co-rotating differential clockwork
	[-0.84, 0.48, -1.26],  # Reverse-lead asymmetric
]

## All 28 canonical combat VFX motion archetypes.
const ARCHETYPES: PackedStringArray = [
	"single_slash",
	"cross_x_cleave",
	"crescent_wave",
	"triple_flurry",
	"spear_pierce",
	"sword_rain_barrage",
	"giant_descending_blade",
	"palm_imprint_slam",
	"chain_bind_pull",
	"lightning_pillar",
	"chain_lightning_fork",
	"phoenix_sweep",
	"tidal_surge",
	"ice_lance_shatter",
	"vine_snare_bloom",
	"meteor_stone_drop",
	"gale_vortex",
	"eclipse_shadow_tear",
	"starlight_constellation_drop",
	"bagua_array_lock",
	"calligraphy_talisman_stamp",
	"guqin_acoustic_ripples",
	"bell_shockwave_toll",
	"soul_lantern_drain",
	"blood_lotus_burst",
	"spirit_beast_swoop",
	"insect_swarm_cloud",
	"mirror_reflect_prism",
]

const _COLOR_INK_BG := Color("#120B08")
const _COLOR_BRASS := Color("#C9A25A")
const _COLOR_BRASS_INNER := Color("#E4CA86")
const _COLOR_ROSEWOOD_MAT := Color("#160D08")
const _COLOR_CALLOUT_MAT := Color("#140D08")
const _COLOR_CALLOUT_IVORY := Color("#F4E5C0")
const _COLOR_IVORY := Color("#F4E8CF")
const _COLOR_BONE := Color("#DFD1B4")
const _COLOR_SEAL_VERMILION := Color("#A8382B")
const _COLOR_CINNABAR_SEAL := Color("#B83227")
const _COLOR_WARD_DEFAULT := Color("#7BAEC2")
const _COLOR_WARD_CB := Color("#56B4E9")
const _COLOR_KIM_CUONG := Color("#D2C5AC")

## Painterly Song-Ming mineral-pigment palette (zero electric arcade neons).
const _PALETTE_NORMAL := {
	"kim": Color("#E6DFCE"),
	"metal": Color("#E6DFCE"),
	"moc": Color("#5B9678"),
	"wood": Color("#5B9678"),
	"thuy": Color("#4F75A8"),
	"water": Color("#4F75A8"),
	"hoa": Color("#CF5D3B"),
	"fire": Color("#CF5D3B"),
	"tho": Color("#B98B52"),
	"earth": Color("#B98B52"),
	"bang": Color("#A9CBD6"),
	"ice": Color("#A9CBD6"),
	"cold": Color("#A9CBD6"),
	"loi": Color("#9B7EC4"),
	"lightning": Color("#9B7EC4"),
	"thunder": Color("#9B7EC4"),
	"phong": Color("#98C4B4"),
	"wind": Color("#98C4B4"),
	"quang": Color("#E4CA86"),
	"light": Color("#E4CA86"),
	"am": Color("#7C5899"),
	"dark": Color("#7C5899"),
	"darkness": Color("#7C5899"),
	"hon_don": Color("#A6528C"),
	"chaos": Color("#A6528C"),
	"phys": Color("#D2C5AC"),
	"physical": Color("#D2C5AC"),
	"force": Color("#C98395"),
	"soul": Color("#B8ADD9"),
	"blood": Color("#A83B3B"),
	"heal": Color("#6CA87C"),
	"ward": Color("#7BAEC2"),
}

## Okabe-Ito colourblind-safe high-contrast remaps.
const _PALETTE_CB := {
	"kim": Color("#FFFFFF"),
	"metal": Color("#FFFFFF"),
	"moc": Color("#00B4D8"),
	"wood": Color("#00B4D8"),
	"thuy": Color("#3B6EF5"),
	"water": Color("#3B6EF5"),
	"hoa": Color("#E69F00"),
	"fire": Color("#E69F00"),
	"tho": Color("#D4A359"),
	"earth": Color("#D4A359"),
	"bang": Color("#B8EEFF"),
	"ice": Color("#B8EEFF"),
	"cold": Color("#B8EEFF"),
	"loi": Color("#F0E442"),
	"lightning": Color("#F0E442"),
	"thunder": Color("#F0E442"),
	"phong": Color("#88CCEE"),
	"wind": Color("#88CCEE"),
	"quang": Color("#FFF6CC"),
	"light": Color("#FFF6CC"),
	"am": Color("#AA4499"),
	"dark": Color("#AA4499"),
	"darkness": Color("#AA4499"),
	"hon_don": Color("#CC6677"),
	"chaos": Color("#CC6677"),
	"phys": Color("#F2E6D0"),
	"physical": Color("#F2E6D0"),
	"force": Color("#88CCEE"),
	"soul": Color("#DDD0FF"),
	"blood": Color("#D55E00"),
	"heal": Color("#2B7BBA"),
	"ward": Color("#56B4E9"),
}


## Lightweight single-draw-call batched particle canvas for fine ink droplets, embers,
## falling petals, frost/porcelain shards, starlight points, and atmospheric domain drift.
class _InkMoteCanvas:
	extends Node2D

	var motes: Array[Dictionary] = []
	var progress: float = 0.0
	var style: String = "ink_drop"
	var primary_color: Color = Color.WHITE
	var core_color: Color = Color.WHITE
	var shadow_color: Color = Color(0.07, 0.045, 0.038)
	var opacity: float = 0.92
	var reduced_motion: bool = false

	func _draw() -> void:
		if motes.is_empty():
			return
		var p: float = clampf(progress, 0.0, 1.0)
		var env_in: float = clampf(p / 0.14, 0.0, 1.0)
		var env_out: float = 1.0 - clampf((p - 0.58) / 0.42, 0.0, 1.0)
		var base_alpha: float = env_in * env_out * opacity
		if base_alpha <= 0.004:
			return
		var motion_mult: float = 0.25 if reduced_motion else 1.0

		for m in motes:
			var mp: float = clampf((p - float(m.get("delay_f", 0.0))) / maxf(0.15, 1.0 - float(m.get("delay_f", 0.0))), 0.0, 1.0)
			if mp <= 0.0 or mp >= 1.0:
				continue
			var m_in: float = clampf(mp / 0.14, 0.0, 1.0)
			var m_out: float = 1.0 - clampf((mp - 0.52) / 0.48, 0.0, 1.0)
			var a: float = m_in * m_out * float(m.get("alpha", 1.0)) * opacity
			if a <= 0.005:
				continue

			var pos: Vector2
			if m.has("p0") and m.has("p1") and m.has("ctrl"):
				var q0: Vector2 = (m["p0"] as Vector2).lerp(m["ctrl"] as Vector2, mp)
				var q1: Vector2 = (m["ctrl"] as Vector2).lerp(m["p1"] as Vector2, mp)
				pos = q0.lerp(q1, mp)
				var wave: float = float(m.get("wave", 0.0))
				if not is_zero_approx(wave) and not reduced_motion:
					pos.y += sin(mp * TAU * 2.5 + float(m.get("phase", 0.0))) * wave
					pos.x += cos(mp * TAU * 1.8 + float(m.get("phase", 0.0))) * wave * 0.45
			else:
				var origin: Vector2 = m["pos"] as Vector2
				var vel: Vector2 = (m["vel"] as Vector2) * motion_mult
				var grav: float = float(m.get("grav", 0.0)) * motion_mult
				var ease_t: float = 1.0 - pow(1.0 - mp, 2.1)
				pos = origin + vel * ease_t + Vector2(0.0, 0.5 * grav * mp * mp)
				if style == "petal" or style == "atmosphere":
					pos.x += sin(mp * TAU * 1.4 + float(m.get("phase", 0.0))) * float(m.get("sway", 10.0)) * motion_mult

			var sz: float = float(m.get("size", 3.0)) * lerpf(1.0, 0.55, mp)
			var rot: float = float(m.get("rot", 0.0)) + float(m.get("spin", 0.0)) * mp * motion_mult
			var col: Color = (m.get("col", primary_color) as Color)
			col.a = a
			var c_core: Color = core_color
			c_core.a = a * 0.82

			match style:
				"shard":
					var pts := PackedVector2Array([
						pos + Vector2(sz * 1.8, 0.0).rotated(rot),
						pos + Vector2(0.0, sz * 0.65).rotated(rot),
						pos + Vector2(-sz * 1.4, 0.0).rotated(rot),
						pos + Vector2(0.0, -sz * 0.65).rotated(rot),
					])
					draw_colored_polygon(pts, col)
					draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), c_core, 1.0, true)
				"petal":
					var p_pts := PackedVector2Array([
						pos + Vector2(sz * 1.5, 0.0).rotated(rot),
						pos + Vector2(sz * 0.3, sz * 0.85).rotated(rot),
						pos + Vector2(-sz * 1.2, 0.0).rotated(rot),
						pos + Vector2(sz * 0.3, -sz * 0.85).rotated(rot),
					])
					draw_colored_polygon(p_pts, col)
				"star":
					var arm: float = sz * 2.1
					draw_line(pos - Vector2(arm, 0.0), pos + Vector2(arm, 0.0), c_core, 1.4, true)
					draw_line(pos - Vector2(0.0, arm), pos + Vector2(0.0, arm), c_core, 1.4, true)
					draw_circle(pos, maxf(1.2, sz * 0.55), col)
				"moth":
					var dir_v := Vector2(cos(rot), sin(rot))
					var perp_v := Vector2(-dir_v.y, dir_v.x)
					var w_pts := PackedVector2Array([
						pos + dir_v * sz * 1.4,
						pos + perp_v * sz * 1.15 - dir_v * sz * 0.5,
						pos - dir_v * sz * 1.1,
						pos - perp_v * sz * 1.15 - dir_v * sz * 0.5,
					])
					draw_colored_polygon(w_pts, Color(shadow_color.r, shadow_color.g, shadow_color.b, a * 0.92))
					draw_circle(pos + dir_v * sz * 0.3, maxf(1.1, sz * 0.42), col)
				_:
					# Tapered ink droplet / warm ember / wisp / atmospheric dust mote.
					draw_circle(pos, maxf(1.2, sz), Color(shadow_color.r, shadow_color.g, shadow_color.b, a * 0.58))
					draw_circle(pos, maxf(0.9, sz * 0.82), col)
					if sz >= 2.2:
						draw_circle(pos, maxf(0.6, sz * 0.36), c_core)


## Lightweight persistent corner-lock tether canvas drawn strictly around portrait corners
## when Bound / Sundered / Stagnation is active (zero center-face obstruction).
class _BindTetherCanvas:
	extends Node2D

	var target_rect: Rect2 = Rect2(0.0, 0.0, 200.0, 250.0)
	var primary_color: Color = Color("#C9A25A")
	var core_color: Color = Color("#F4E8CF")
	var shadow_color: Color = Color("#120B08")
	var pulse_phase: float = 0.0
	var strength: float = 1.0
	var reduced_motion: bool = false

	func _draw() -> void:
		if strength <= 0.01:
			return
		var r: Rect2 = target_rect.grow(5.0)
		var pulse: float = 0.88 if reduced_motion else (0.76 + 0.24 * sin(pulse_phase * 2.8))
		var alpha: float = clampf(0.46 + 0.44 * strength, 0.0, 0.94) * pulse
		var col_ink := Color(shadow_color.r, shadow_color.g, shadow_color.b, alpha * 0.78)
		var col_main := Color(primary_color.r, primary_color.g, primary_color.b, alpha * 0.90)
		var col_hot := Color(core_color.r, core_color.g, core_color.b, alpha * 0.76)
		var arm: float = minf(r.size.x, r.size.y) * 0.22

		var tl: Vector2 = r.position
		var tr := Vector2(r.end.x, r.position.y)
		var br: Vector2 = r.end
		var bl := Vector2(r.position.x, r.end.y)

		# Faint tethering ink-gold energy lines connecting the 4 locked corners along outer perimeter.
		var tether_col := Color(primary_color.r, primary_color.g, primary_color.b, alpha * 0.36)
		draw_line(tl + Vector2(arm * 0.72, 0.0), tr - Vector2(arm * 0.72, 0.0), tether_col, 1.5, true)
		draw_line(bl + Vector2(arm * 0.72, 0.0), br - Vector2(arm * 0.72, 0.0), tether_col, 1.5, true)
		draw_line(tl + Vector2(0.0, arm * 0.72), bl - Vector2(0.0, arm * 0.72), tether_col, 1.5, true)
		draw_line(tr + Vector2(0.0, arm * 0.72), br - Vector2(0.0, arm * 0.72), tether_col, 1.5, true)

		# Crisp inked corner lock brackets hugging each outer corner.
		var corners: Array = [
			[tl + Vector2(arm, 0.0), tl, tl + Vector2(0.0, arm)],
			[tr + Vector2(-arm, 0.0), tr, tr + Vector2(0.0, arm)],
			[br + Vector2(-arm, 0.0), br, br + Vector2(0.0, -arm)],
			[bl + Vector2(arm, 0.0), bl, bl + Vector2(0.0, -arm)],
		]
		for cpts in corners:
			var arr := PackedVector2Array([cpts[0] as Vector2, cpts[1] as Vector2, cpts[2] as Vector2])
			draw_polyline(arr, col_ink, 5.2, true)
			draw_polyline(arr, col_main, 2.8, true)
			draw_polyline(arr, col_hot, 1.2, true)


## Lightweight persistent single-draw-call ambient qi-mote pool (12 drifting luminous motes)
## floating organically across the Duel Scroll stage with zero per-frame node creation.
class _AmbientStageCanvas:
	extends Node2D

	var stage_size: Vector2 = Vector2(1200.0, 360.0)
	var motes: Array[Dictionary] = []
	var lead_bias: float = 0.0  # -1..+1 (>0 side A leads, <0 side B leads)
	var desperation: bool = false
	var reduced_motion: bool = false
	var time_s: float = 0.0
	var color_a: Color = Color("#7EC8A4")
	var color_b: Color = Color("#DF7B4E")
	var color_neutral: Color = Color("#E6D2A2")

	func init_pool() -> void:
		motes.clear()
		for i in 12:
			var fi: float = float(i)
			var h1: float = fposmod(sin(fi * 12.9898 + 1.37) * 43758.5453, 1.0)
			var h2: float = fposmod(sin(fi * 78.233 + 4.19) * 43758.5453, 1.0)
			var h3: float = fposmod(sin(fi * 39.425 + 9.11) * 43758.5453, 1.0)
			motes.append({
				"u": 0.08 + 0.84 * ((fi + 0.5) / 12.0),
				"v": 0.14 + 0.72 * h1,
				"vx": (0.012 + 0.016 * h2) * (1.0 if i % 2 == 0 else -1.0),
				"vy": -(0.018 + 0.022 * h3),
				"size": 1.9 + 1.9 * h2,
				"phase": fi * 1.17 + h1 * TAU,
				"alpha": 0.24 + 0.26 * h3,
			})

	func step_pool(delta: float) -> void:
		if motes.is_empty():
			return
		var speed_mult: float = 1.5 if desperation else 1.0
		var dt_eff: float = 0.0 if reduced_motion else (delta * speed_mult)
		time_s += dt_eff
		if not reduced_motion:
			for m in motes:
				var u: float = float(m["u"]) + (float(m["vx"]) + lead_bias * 0.024) * dt_eff
				var v: float = float(m["v"]) + float(m["vy"]) * dt_eff
				if u > 0.96:
					u = 0.04
				elif u < 0.04:
					u = 0.96
				if v < 0.06:
					v = 0.94
				elif v > 0.94:
					v = 0.06
				m["u"] = u
				m["v"] = v
		queue_redraw()

	func _draw() -> void:
		if motes.is_empty() or stage_size.x <= 4.0 or stage_size.y <= 4.0:
			return
		var tint_target: Color = color_neutral
		if lead_bias > 0.02:
			tint_target = color_neutral.lerp(color_a, clampf(lead_bias * 0.65, 0.0, 0.65))
		elif lead_bias < -0.02:
			tint_target = color_neutral.lerp(color_b, clampf(-lead_bias * 0.65, 0.0, 0.65))
		var base_op: float = 0.52 if reduced_motion else (0.95 if desperation else 0.78)
		for m in motes:
			var ph: float = float(m["phase"])
			var sway_x: float = 0.0 if reduced_motion else sin(time_s * 1.35 + ph) * 9.0
			var pos := Vector2(float(m["u"]) * stage_size.x + sway_x, float(m["v"]) * stage_size.y)
			var tw: float = 0.78 if reduced_motion else (0.58 + 0.42 * sin(time_s * 2.4 + ph * 1.7))
			var a: float = clampf(float(m["alpha"]) * tw * base_op, 0.0, 0.75)
			if a <= 0.01:
				continue
			var sz: float = float(m["size"])
			var halo := Color(tint_target.r, tint_target.g, tint_target.b, a * 0.34)
			var core := Color(minf(1.0, tint_target.r + 0.22), minf(1.0, tint_target.g + 0.22), minf(1.0, tint_target.b + 0.20), a * 0.92)
			draw_circle(pos, sz * 2.2, halo)
			draw_circle(pos, sz, core)


## Lightweight bounded Duel Scroll arena weather overlay (<= 18 motes, zero per-frame allocations).
## Renders matchup-reactive elemental atmosphere (`snow`, `rain`, `embers`, `sword_motes`, `mist`)
## for non-tribulation fights; strictly disabled under `reduced_motion` or `"none"`.
class _ArenaWeatherCanvas:
	extends Node2D

	var stage_size: Vector2 = Vector2(1200.0, 360.0)
	var weather_kind: String = "none"
	var custom_tint: Color = Color.TRANSPARENT
	var reduced_motion: bool = false
	var time_s: float = 0.0
	var motes: Array[Dictionary] = []

	func init_pool() -> void:
		motes.clear()
		for i in MAX_WEATHER_MOTES:
			var fi: float = float(i)
			var h1: float = fposmod(sin(fi * 17.31 + 2.13) * 43758.5453, 1.0)
			var h2: float = fposmod(sin(fi * 53.79 + 6.41) * 43758.5453, 1.0)
			var h3: float = fposmod(sin(fi * 91.17 + 1.89) * 43758.5453, 1.0)
			motes.append({
				"u": fposmod(0.05 + (fi + 0.5) / float(MAX_WEATHER_MOTES) * 0.90 + (h1 - 0.5) * 0.06, 1.0),
				"v": 0.05 + 0.90 * h2,
				"spd": 0.65 + 0.70 * h3,
				"size": 1.8 + 2.4 * h1,
				"phase": fi * 1.43 + h2 * TAU,
				"alpha": 0.26 + 0.34 * h3,
			})

	func step_pool(delta: float) -> void:
		if reduced_motion or weather_kind == "none" or weather_kind == "" or motes.is_empty():
			return
		time_s += delta
		for m in motes:
			var spd: float = float(m["spd"])
			var u: float = float(m["u"])
			var v: float = float(m["v"])
			match weather_kind:
				"snow":
					u += 0.014 * spd * delta
					v += 0.058 * spd * delta
				"rain":
					u -= 0.145 * spd * delta
					v += 0.420 * spd * delta
				"embers":
					u += (0.018 if int(m["phase"]) % 2 == 0 else -0.018) * spd * delta
					v -= 0.088 * spd * delta
				"sword_motes":
					u += 0.036 * spd * delta
					v -= 0.024 * spd * delta
				_:  # "mist"
					u += 0.020 * spd * delta
					v -= 0.015 * spd * delta
			if u > 1.02:
				u -= 1.04
			elif u < -0.02:
				u += 1.04
			if v > 1.02:
				v -= 1.04
			elif v < -0.02:
				v += 1.04
			m["u"] = u
			m["v"] = v
		queue_redraw()

	func _draw() -> void:
		if reduced_motion or weather_kind == "none" or weather_kind == "" or motes.is_empty():
			return
		if stage_size.x <= 4.0 or stage_size.y <= 4.0:
			return
		var base_col: Color = custom_tint
		if base_col.a <= 0.01:
			match weather_kind:
				"snow":
					base_col = Color("#CFEAF4")
				"rain":
					base_col = Color("#B4C8D8")
				"embers":
					base_col = Color("#E87442")
				"sword_motes":
					base_col = Color("#E8D292")
				_:
					base_col = Color("#B8D9C4")
		for m in motes:
			var ph: float = float(m["phase"])
			var sz: float = float(m["size"])
			var tw: float = 0.62 + 0.38 * sin(time_s * 2.6 + ph)
			var a: float = clampf(float(m["alpha"]) * tw, 0.0, 0.72)
			if a <= 0.01:
				continue
			var sway_x: float = 0.0 if weather_kind == "rain" else sin(time_s * 1.45 + ph) * (12.0 if weather_kind == "snow" else 7.0)
			var pos := Vector2(float(m["u"]) * stage_size.x + sway_x, float(m["v"]) * stage_size.y)
			var col := Color(base_col.r, base_col.g, base_col.b, a)
			var core := Color(minf(1.0, base_col.r + 0.18), minf(1.0, base_col.g + 0.18), minf(1.0, base_col.b + 0.16), a * 0.95)
			match weather_kind:
				"snow":
					var arm: float = sz * 1.55
					draw_circle(pos, sz * 1.9, Color(base_col.r, base_col.g, base_col.b, a * 0.25))
					draw_line(pos - Vector2(arm, 0.0), pos + Vector2(arm, 0.0), core, 1.1, true)
					draw_line(pos - Vector2(0.0, arm), pos + Vector2(0.0, arm), core, 1.1, true)
					draw_circle(pos, maxf(1.0, sz * 0.45), core)
				"rain":
					var streak := Vector2(-6.5, 19.0) * (0.75 + 0.35 * float(m["spd"]))
					draw_line(pos, pos + streak, col, 1.25, true)
				"embers":
					draw_circle(pos, sz * 2.1, Color(base_col.r, base_col.g * 0.65, base_col.b * 0.4, a * 0.32))
					draw_circle(pos, sz * 0.85, core)
				"sword_motes":
					var dir_v := Vector2(sz * 2.4, -sz * 0.75)
					draw_line(pos - dir_v, pos + dir_v, col, 1.4, true)
					draw_circle(pos, maxf(1.0, sz * 0.55), core)
				_:
					draw_circle(pos, sz * 2.6, Color(base_col.r, base_col.g, base_col.b, a * 0.22))
					draw_circle(pos, sz * 1.15, col)


var _anchors: Dictionary = {}
var _recipes: Dictionary = {}
var _domain_cache: Dictionary = {}
var _icon_cache: Dictionary = {}
var _prop_cache: Dictionary = {}
var _flipbook_cache: Dictionary = {}
var _projectile_tex_cache: Dictionary = {}
var _ward_tex_cache: Dictionary = {}
var _ward_shell_tex: Texture2D = null
var _ward_shell_loaded: bool = false
var _projectile_sprite_shader: Shader = null
var _projectile_shader_loaded: bool = false
var _white_tex: ImageTexture = null
var _spark_tex: ImageTexture = null
var _archetype_set: Dictionary = {}

var _speed: float = 1.0
var _reduced_motion: bool = false
var _colourblind: bool = false
var _suppressed: bool = false

var _active_beats: Array[Dictionary] = []
var _active_props: Array[Dictionary] = []
var _active_gpu_emitters: Array[Dictionary] = []
var _active_domains: Array[Dictionary] = []
var _active_ribbons: Array[Dictionary] = []
var _active_cutins: Array[Dictionary] = []
var _active_sparks: Array[Dictionary] = []
var _pending_impacts: Array[Dictionary] = []
var _portrait_motions: Dictionary = {}
var _portrait_base_pos: Dictionary = {}
var _portrait_juice: Dictionary = {}
var _back_rig_hosts: Dictionary = {}
var _ward_nodes: Dictionary = {}
var _ward_states: Dictionary = {}
var _ward_stack_states: Dictionary = {"A": [], "B": []}
var _stance_nodes: Dictionary = {}
var _persistent_effects: Dictionary = {}
var _persistent_motes: Array[Dictionary] = []
var _status_pulse_last_ms: Dictionary = {}
var _buff_mist_nodes: Dictionary = {}
var _buff_mist_states: Dictionary = {}
var _charge_anticipation: Dictionary = {}
var _ambient_canvas: _AmbientStageCanvas = null
var _arena_weather_canvas: _ArenaWeatherCanvas = null
var _arena_weather_kind: String = "none"
var _arena_weather_tint: Color = Color.TRANSPARENT
var _status_aura_nodes: Dictionary = {}
var _status_aura_keys: Dictionary = {"A": [], "B": []}
var _status_aura_tex_cache: Dictionary = {}
var _pb_channel_seals: Dictionary = {}
var _heal_wash_last_sec: Dictionary = {"A": -10.0, "B": -10.0}
var _portrait_fade_pulses: Dictionary = {}
var _momentum_hp_a: float = 1.0
var _momentum_hp_b: float = 1.0
var _hp_ratios: Dictionary = {"A": 1.0, "B": 1.0}
var _idle_breath_time: float = 0.0
var _idle_breath_offset: Dictionary = {"A": 0.0, "B": 0.0}
var _idle_breath_scale: Dictionary = {"A": 1.0, "B": 1.0}
var _combat_live: bool = false
var _side_ko: Dictionary = {"A": false, "B": false}
var _defeat_vignettes: Dictionary = {}
var _basic_arc_toggle: Dictionary = {"A": 1.0, "B": -1.0}
var _basic_choreo_step: Dictionary = {"A": 0, "B": 0}
var _active_proj_ctx: Dictionary = {}
var _trib_boss_themes: Dictionary = {}
var _trib_vortex_halos: Dictionary = {}
var _visual_clock_sec: float = 0.0
var _mid_stage_crossings: Dictionary = {"A": {}, "B": {}}
var _pending_clashes: Array[Dictionary] = []
var _last_clash_sec: float = -10.0
var _ward_absorb_last_sec: Dictionary = {"A": -10.0, "B": -10.0}

var _hit_stop_remaining: float = 0.0
var _shake_remaining: float = 0.0
var _shake_duration: float = 0.0
var _shake_amplitude: float = 0.0
var _shake_phase: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _stage_base_pos: Vector2 = Vector2.ZERO
var _stage_base_captured: bool = false

var _camera_targets: Array[Control] = []
var _cam_active: bool = false
var _cam_focus_pt: Vector2 = Vector2.ZERO
var _cam_target_zoom: float = 1.0
var _cam_current_zoom: float = 1.0
var _cam_in_sec: float = 0.14
var _cam_hold_sec: float = 0.0
var _cam_return_sec: float = 0.42
var _cam_elapsed: float = 0.0

var _spotlight_dim: ColorRect = null
var _spotlight_elapsed: float = 0.0
var _spotlight_duration: float = 0.0
var _spotlight_peak_alpha: float = 0.0
var _spotlight_hold_frac: float = 0.65

var _impact_flash: ColorRect = null
var _impact_flash_elapsed: float = 0.0
var _impact_flash_duration: float = 0.0
var _impact_flash_peak_alpha: float = 0.34

var _flash_clock_ms: int = 0
var _flash_timestamps_ms: Array[int] = []
var _last_flash_downgraded: bool = false
var _seed_counter: int = 1
var _hit_rng := RandomNumberGenerator.new()
var _last_hit_offset: Dictionary = {}


func _init() -> void:
	_hit_rng.randomize()
	for arch in ARCHETYPES:
		_archetype_set[arch] = true
	for side in ["A", "B"]:
		_ward_states[side] = {
			"ward_id": "",
			"ratio": 0.0,
			"active": false,
			"active_count": 0,
			"wards": [],
			"angle_rad": 0.0,
			"rot_deg_per_sec": DEFAULT_WARD_ROT_DEG_PER_SEC,
			"absorb_pulse": 0.0,
			"ripple_progress": 1.0,
			"ripple_strength": 0.0,
			"ripple_elapsed": 0.0,
			"ripple_duration": 0.38,
			"hit_uv": Vector2(0.66 if side == "A" else 0.34, 0.50),
			"squish_elapsed": 0.0,
			"squish_duration": 0.0,
			"crack_seed": 1.7 if side == "A" else 4.3,
			"shatter_active": false,
			"shatter_elapsed": 0.0,
			"shatter_duration": 0.42,
			"color": _COLOR_WARD_DEFAULT,
			"style": "porcelain",
			"texture_path": WARD_SPIRIT_BARRIER_PATH,
		}
		var init_stack: Array[Dictionary] = []
		for wi in MAX_STACKED_WARDS:
			init_stack.append(_make_ward_layer_state(side, wi))
		_ward_stack_states[side] = init_stack
		_persistent_effects[side] = _make_empty_persistent_state()
		_buff_mist_states[side] = {
			"active": false,
			"stack_count": 0,
			"empowered": false,
			"dominant_element": "",
			"tint": _COLOR_BRASS,
			"core_col": _COLOR_IVORY,
			"target_intensity": 0.0,
			"cur_intensity": 0.0,
			"target_opacity": 0.0,
			"cur_opacity": 0.0,
			"ignite_boost": 0.0,
			"time_s": 0.0 if side == "A" else 2.3,
			"spark_accum": 0.0,
		}
		_charge_anticipation[side] = {
			"art_id": "",
			"ratio": 0.0,
			"tint": _COLOR_BRASS,
			"tier": 0,
			"wisp_accum": 0.0,
			"active": false,
		}


func _process(delta: float) -> void:
	step_visuals(delta)


func _exit_tree() -> void:
	clear_all()


## Completely clears all transient VFX beats, pools, persistent overlays, and cached helper nodes.
func clear_all() -> void:
	clear_transient()
	_free_persistent_helpers()


## Binds this VFX layer to the named anchor dictionary returned by [method FightScreen.vfx_anchors]
## and caches the parsed [param recipes] table (matching the vfx_recipes.json schema).
func configure(anchors: Dictionary, recipes: Dictionary) -> void:
	clear_all()
	_anchors = anchors.duplicate()
	_recipes = recipes.duplicate(true) if recipes != null else {}
	_stage_base_captured = false
	_portrait_base_pos.clear()
	_last_hit_offset.clear()
	_idle_breath_offset = {"A": 0.0, "B": 0.0}
	_idle_breath_scale = {"A": 1.0, "B": 1.0}
	_hp_ratios = {"A": 1.0, "B": 1.0}
	_momentum_hp_a = 1.0
	_momentum_hp_b = 1.0
	_status_aura_keys = {"A": [], "B": []}
	_heal_wash_last_sec = {"A": -10.0, "B": -10.0}
	_side_ko = {"A": false, "B": false}
	_ward_absorb_last_sec = {"A": -10.0, "B": -10.0}
	_trib_boss_themes.clear()
	_setup_persistent_ward_rings()
	_setup_portrait_juice_overlays()
	_setup_status_aura_overlays()
	_setup_back_rig_hosts()
	_setup_ambient_motes()
	_setup_arena_weather()
	for side in ["A", "B"]:
		var st: Dictionary = _ward_states[side]
		sync_ward_state(side, str(st.get("ward_id", "")), float(st.get("ratio", 0.0)), bool(st.get("active", false)))


## Sets playback speed multiplier (0.5, 1.0, 2.0, or 4.0) used to slow down or compress beat
## timing while keeping every beat strictly >= [constant MIN_BEAT_MS].
func set_speed(speed_mult: float) -> void:
	_speed = maxf(0.25, speed_mult)
	if _speed >= 3.5:
		reset_camera_focus()


## Sets a deterministic RNG seed for randomized portrait hit scatter (for reproducible tests).
func set_hit_seed(seed_val: int) -> void:
	_hit_rng.seed = seed_val
	_last_hit_offset.clear()


## Enables or disables reduced-motion mode (zero hit-stop, zero scroll shake, zero portrait
## lunge/recoil/tilt, static Ward barriers, calm rim highlights, static fades for typography).
func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	var eff: bool = _effective_reduced_motion()
	if eff:
		_hit_stop_remaining = 0.0
		_reset_shake()
		reset_camera_focus()
		_reset_portrait_positions()
		_clear_impact_flash()
		if _spotlight_peak_alpha > 0.24:
			_spotlight_peak_alpha = 0.24
			if is_instance_valid(_spotlight_dim) and _spotlight_dim.color.a > 0.24:
				_spotlight_dim.color.a = 0.24
	for beat in _active_beats:
		var btype: String = str(beat.get("type", ""))
		if btype != "flipbook" and btype != "art_pip":
			var mat: ShaderMaterial = beat.get("mat") as ShaderMaterial
			if is_instance_valid(mat):
				mat.set_shader_parameter("reduced_motion", 1.0 if eff else 0.0)
		var nd: Variant = beat.get("node")
		if is_instance_valid(nd) and nd is _InkMoteCanvas:
			(nd as _InkMoteCanvas).reduced_motion = eff
	for dom in _active_domains:
		var dmat: ShaderMaterial = dom.get("mat") as ShaderMaterial
		if is_instance_valid(dmat):
			dmat.set_shader_parameter("reduced_motion", 1.0 if eff else 0.0)
	for side in ["A", "B"]:
		if _portrait_juice.has(side):
			var pmat: ShaderMaterial = _portrait_juice[side].get("mat") as ShaderMaterial
			if is_instance_valid(pmat):
				pmat.set_shader_parameter("reduced_motion", 1.0 if eff else 0.0)
		if _buff_mist_nodes.has(side):
			var raw_bm_mat: Variant = (_buff_mist_nodes[side] as Dictionary).get("mat")
			if is_instance_valid(raw_bm_mat) and raw_bm_mat is ShaderMaterial:
				(raw_bm_mat as ShaderMaterial).set_shader_parameter("reduced_motion", 1.0 if eff else 0.0)
		if _stance_nodes.has(side):
			_layout_stance_rig(side, _stance_nodes[side])
		_refresh_persistent_reduced_motion(side)
		_refresh_ward_visual(side)
		_refresh_status_auras_visual(side)
		_refresh_portrait_rim_baseline(side)
	if is_instance_valid(_ambient_canvas):
		_ambient_canvas.reduced_motion = eff
		_ambient_canvas.queue_redraw()
	_sync_arena_weather_visibility()


## Enables or disables Okabe-Ito colourblind-safe Palette v2 remapping and dashed-double-ring
## geometric redundancy on persistent Ward barrier frames.
func set_colourblind(enabled: bool) -> void:
	_colourblind = enabled
	for side in ["A", "B"]:
		var st: Dictionary = _ward_states[side]
		_apply_ward_recipe_color(side, str(st.get("ward_id", "")))
		var stack_arr: Array = _ward_stack_states.get(side, []) as Array
		for raw_ls in stack_arr:
			if raw_ls is Dictionary:
				var ls: Dictionary = raw_ls as Dictionary
				var lwid: String = str(ls.get("ward_id", ""))
				if lwid != "":
					ls["color"] = _resolve_ward_color(lwid)
		_refresh_ward_visual(side)
		_refresh_stance_colors(side)
		_refresh_persistent_colors(side)
		_refresh_status_auras_visual(side)
		_refresh_portrait_rim_baseline(side)


## Suppresses transient VFX playback (e.g. while LogDrawer is open). Enabling suppression
## clears active transient overlays while preserving deterministic Ward barrier state.
func set_suppressed(suppressed: bool) -> void:
	if _suppressed == suppressed:
		return
	_suppressed = suppressed
	if _suppressed:
		clear_transient()
		if is_instance_valid(_ambient_canvas):
			_ambient_canvas.visible = false
		_sync_arena_weather_visibility()
		for side in ["A", "B"]:
			_refresh_status_auras_visual(side)
			if _buff_mist_nodes.has(side):
				var raw_bm_n: Variant = (_buff_mist_nodes[side] as Dictionary).get("node")
				if is_instance_valid(raw_bm_n) and raw_bm_n is CanvasItem:
					(raw_bm_n as CanvasItem).visible = false
	else:
		if is_instance_valid(_ambient_canvas):
			_ambient_canvas.visible = true
		_sync_arena_weather_visibility()
		for side in ["A", "B"]:
			_refresh_status_auras_visual(side)
			_apply_buff_qi_mist_uniforms(side)


## Resolves the VFX recipe dictionary for [param art_id] with optional [param meta]:
## checks `arts[art_id]` first, then `tal:<template_id>:t<tier>` in `talismans`,
## then Phù Bảo strikes (`meta.hit_kind == "phu_bao"` or `art_id == "phu_bao"` / `"phu_bao_*"`:
## `meta.sealed_art_id` in `arts` -> `talismans["phu_bao_<elem>"]` -> `"phu_bao_t<tier>"` -> `"phu_bao"`),
## direct `talismans[art_id]`, and finally `special[art_id]` (including `"pb_start"` / `"pb_interrupt"`).
## Returns `{}` if no authored recipe matches.
func recipe_for(art_id: String, meta: Dictionary = {}) -> Dictionary:
	var clean_id: String = art_id.strip_edges()
	var arts_raw: Variant = _recipes.get("arts", {})
	var arts: Dictionary = arts_raw as Dictionary if arts_raw is Dictionary else {}
	if clean_id != "" and arts.has(clean_id):
		var a_entry: Variant = arts[clean_id]
		if a_entry is Dictionary:
			return a_entry as Dictionary

	var tals_raw: Variant = _recipes.get("talismans", {})
	var tals: Dictionary = tals_raw as Dictionary if tals_raw is Dictionary else {}
	if clean_id.begins_with("tal:"):
		var parts: PackedStringArray = clean_id.split(":")
		if parts.size() >= 2:
			var tpl_id: String = parts[1].strip_edges()
			if tpl_id != "" and tals.has(tpl_id) and tals[tpl_id] is Dictionary:
				return tals[tpl_id] as Dictionary

	var hit_kind: String = str(meta.get("hit_kind", "")).strip_edges().to_lower()
	if hit_kind == "phu_bao" or clean_id == "phu_bao" or clean_id.begins_with("phu_bao_") or clean_id.begins_with("pb:"):
		var sealed_id: String = str(meta.get("sealed_art_id", "")).strip_edges()
		if sealed_id != "" and arts.has(sealed_id) and arts[sealed_id] is Dictionary:
			return arts[sealed_id] as Dictionary
		if clean_id.begins_with("phu_bao_") and tals.has(clean_id) and tals[clean_id] is Dictionary:
			return tals[clean_id] as Dictionary
		var elem_slug: String = _normalize_element_slug(str(meta.get("element", "")))
		if elem_slug != "":
			var pb_el_key: String = "phu_bao_" + elem_slug
			if tals.has(pb_el_key) and tals[pb_el_key] is Dictionary:
				return tals[pb_el_key] as Dictionary
		var pb_tier: int = int(meta.get("tier", meta.get("tier_override", 0)))
		if pb_tier > 0:
			var pb_t_key: String = "phu_bao_t" + str(pb_tier)
			if tals.has(pb_t_key) and tals[pb_t_key] is Dictionary:
				return tals[pb_t_key] as Dictionary
		if tals.has("phu_bao") and tals["phu_bao"] is Dictionary:
			return tals["phu_bao"] as Dictionary

	if clean_id != "" and tals.has(clean_id) and tals[clean_id] is Dictionary:
		return tals[clean_id] as Dictionary

	var special_raw: Variant = _recipes.get("special", {})
	var special: Dictionary = special_raw as Dictionary if special_raw is Dictionary else {}
	if clean_id != "" and special.has(clean_id) and special[clean_id] is Dictionary:
		return special[clean_id] as Dictionary
	return {}


## Lazily preloads ONLY the textures (`impact_flipbook`, `heal_flipbook`, `domain_mask`,
## `props/<prop_id>.webp`, `xianxia/<support_rig>.webp`) referenced by [param art_ids] and
## [param extra_paths] for the active fight so VRAM stays bounded with zero first-cast hitch,
## and evicts stale `t3_*` flipbooks from previous fights. Returns the number of unique textures loaded.
func preload_fight_assets(art_ids: Array, extra_paths: Array = []) -> int:
	var keep_t3: Dictionary = {}
	var loaded_paths: Dictionary = {}
	var flipbooks_to_load: Array[String] = []
	var domains_to_load: Array[String] = []
	var props_to_load: Array[String] = []
	var projectiles_to_load: Array[String] = []

	var collect_from_recipe := func(rec: Dictionary) -> void:
		if rec.is_empty():
			return
		var dmask: String = str(rec.get("domain_mask", "")).strip_edges()
		if dmask != "":
			domains_to_load.append(dmask)
		var rec_elem: String = str(rec.get("element", "")).strip_edges()
		var sig_v: Variant = rec.get("signature", {})
		var proj_key: String = ""
		if sig_v is Dictionary:
			var sig: Dictionary = sig_v as Dictionary
			var imp_fb: String = str(sig.get("impact_flipbook", "")).strip_edges()
			if imp_fb != "":
				flipbooks_to_load.append(imp_fb)
				if imp_fb.contains("t3_"):
					keep_t3[imp_fb] = true
			var hl_fb: String = str(sig.get("heal_flipbook", "")).strip_edges()
			if hl_fb != "":
				flipbooks_to_load.append(hl_fb)
			var pid: String = str(sig.get("prop_id", "")).strip_edges()
			if pid != "":
				props_to_load.append(_prop_path_for_id(pid))
			var srig: String = str(sig.get("support_rig", "")).strip_edges()
			if srig != "":
				var rpath: String = _rig_texture_path_for_key(srig)
				if rpath != "":
					props_to_load.append(rpath)
			proj_key = str(sig.get("projectile_sprite", "")).strip_edges()
		if proj_key != "" or str(rec.get("cast_role", "attack")).to_lower() == "attack":
			var ppath: String = _resolve_projectile_sprite_path(proj_key, rec_elem)
			if ppath != "":
				projectiles_to_load.append(ppath)

	var trib_boss_ids: Dictionary = {}
	var has_trib_fight: bool = false
	for side_k in _trib_boss_themes:
		var tb_v: Variant = _trib_boss_themes[side_k]
		if tb_v is Dictionary:
			var bid: String = str((tb_v as Dictionary).get("boss_id", "")).strip_edges()
			if bid != "":
				trib_boss_ids[bid] = true
				has_trib_fight = true

	for item in art_ids:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			var d_boss: String = str(d.get("boss_id", "")).strip_edges()
			if d_boss != "":
				trib_boss_ids[d_boss] = true
				has_trib_fight = true
			var aid: String = str(d.get("id", d.get("art", ""))).strip_edges()
			if aid == "tribulation_strike":
				has_trib_fight = true
			var r_meta: Dictionary = d.get("meta", d) as Dictionary
			collect_from_recipe.call(recipe_for(aid, r_meta))
		else:
			var aid_s: String = str(item).strip_edges()
			if aid_s.begins_with("trib_boss:"):
				var bid_tok: String = aid_s.substr(10).strip_edges()
				if bid_tok != "":
					trib_boss_ids[bid_tok] = true
					has_trib_fight = true
			elif aid_s != "":
				if aid_s == "tribulation_strike":
					has_trib_fight = true
				collect_from_recipe.call(recipe_for(aid_s))

	if has_trib_fight:
		props_to_load.append(TRIB_VORTEX_HALO_PATH)
		props_to_load.append(TRIB_PHASE2_SEAL_PATH)
		props_to_load.append(TRIB_BOLT_PILLAR_PATH)
		for bid_k in trib_boss_ids:
			var th: Dictionary = tribulation_boss_theme(str(bid_k))
			if not th.is_empty():
				var fb_path: String = str(th.get("flipbook", "")).strip_edges()
				if fb_path != "":
					flipbooks_to_load.append(fb_path)
				var p1: String = _resolve_projectile_sprite_path(
					str(th.get("projectile_sprite", "")), str(th.get("element", ""))
				)
				if p1 != "":
					projectiles_to_load.append(p1)
				var p2: String = _resolve_projectile_sprite_path(
					str(th.get("secondary_projectile", "")), str(th.get("element", ""))
				)
				if p2 != "":
					projectiles_to_load.append(p2)

	for raw_ep in extra_paths:
		var ep: String = str(raw_ep).strip_edges()
		if ep == "":
			continue
		if ep.contains("/flipbooks/"):
			flipbooks_to_load.append(ep)
			if ep.contains("t3_"):
				keep_t3[ep] = true
		elif ep.contains("/masks/domains/"):
			domains_to_load.append(ep)
		elif ep.contains("/projectiles/"):
			projectiles_to_load.append(ep)
		else:
			props_to_load.append(ep)

	# Evict stale large Tier-3 flipbooks not referenced by this fight before loading new ones.
	var stale_t3: Array[String] = []
	for raw_k in _flipbook_cache.keys():
		var k: String = str(raw_k)
		if k.contains("t3_") and not keep_t3.has(k):
			stale_t3.append(k)
	for sk in stale_t3:
		_flipbook_cache.erase(sk)

	for fb_p in flipbooks_to_load:
		if not loaded_paths.has(fb_p):
			if _load_flipbook_texture(fb_p) != null:
				loaded_paths[fb_p] = true
	for dm_p in domains_to_load:
		if not loaded_paths.has(dm_p):
			if _resolve_domain_texture(dm_p) != null:
				loaded_paths[dm_p] = true
	for pr_p in props_to_load:
		if not loaded_paths.has(pr_p):
			if _load_prop_texture(pr_p) != null:
				loaded_paths[pr_p] = true
	for pj_p in projectiles_to_load:
		if not loaded_paths.has(pj_p):
			if _load_projectile_texture(pj_p) != null:
				loaded_paths[pj_p] = true
	_get_ward_shell_texture()
	return loaded_paths.size()


## Plays the Phù Bảo channeling start spectacle (`talisman_fan_rig` + inward gathering qi-sparks
## around [param side]'s portrait) when a `pb_start` row fires during forward playback.
func play_pb_start(side: String, art_id: String = "", meta: Dictionary = {}) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		return {"played": false, "kind": "pb_start", "side": s, "beats_scheduled": 0, "suppressed": true}
	var recipe: Dictionary = recipe_for("pb_start", meta)
	var pal: Dictionary = _resolve_recipe_palette(recipe, meta) if not recipe.is_empty() else {
		"primary": _COLOR_BRASS,
		"highlight": _COLOR_BRASS_INNER,
		"shadow": _COLOR_INK_BG.lerp(_COLOR_BRASS, 0.28),
	}
	var tint: Color = pal["primary"] as Color
	var core_col: Color = pal["highlight"] as Color
	var shadow_col: Color = pal["shadow"] as Color
	var reduced: bool = _effective_reduced_motion()
	var p_rect: Rect2 = _portrait_local_rect(s)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var dur_ms: int = _scale_beat_ms(int(recipe.get("duration_ms", 680)))
	var beats_cnt: int = 0

	if not reduced:
		_trigger_portrait_lift(s, 6.5, _scale_beat_ms(380))
	_trigger_portrait_hero_glow(s, tint, float(dur_ms) / 1000.0, 0.95)
	beats_cnt += _spawn_support_rig_assembly("talisman_fan", s, tint, core_col, shadow_col, 0.0, dur_ms, 2, PROP_TEX_TALISMAN)
	var pb_sig: Dictionary = recipe.get("signature", {}) as Dictionary if recipe.get("signature") is Dictionary else {}
	if not pb_sig.is_empty():
		var pb_arr: Dictionary = _spawn_dao_casting_array(
			s,
			"B" if s == "A" else "A",
			int(recipe.get("tier", 2)),
			"self_buff",
			str(recipe.get("archetype", "calligraphy_talisman_stamp")),
			pb_sig,
			art_id if art_id != "" else "pb_start",
			tint,
			core_col,
			1.0 if s == "A" else -1.0
		)
		beats_cnt += int(pb_arr.get("count", 0))
	_spawn_impact_bloom(center, tint, core_col, 190.0 * scale_r, 0.0, _scale_beat_ms(360), 0.36 if reduced else 0.78, 1.0, Vector2.ZERO, 1)
	_spawn_ink_ring(center, center, tint, core_col, 210.0 * scale_r, 2.0, 0.062, 0.0, _scale_beat_ms(440), 0.50 if reduced else 0.84, 0.0, false, true)
	var tal_fb_res: Dictionary = _spawn_flipbook_beat({
		"path": FLIPBOOK_IMP_TALISMAN,
		"cols": 4,
		"rows": 4,
		"duration_ms": 620,
		"size_px": 250.0,
		"max_size_px": 340.0,
		"behind_portrait": false,
		"keep_natural_color": not _colourblind,
		"anchor_pos": center,
		"node_name": "VfxTalismanDetonate",
		"opacity": 0.62 if reduced else 0.90,
		"additive": true,
	}, s, 2, tint, 0.04, 0.0)
	if bool(tal_fb_res.get("ok", false)):
		beats_cnt += 1
	beats_cnt += 2
	if not reduced:
		var gather_motes: Array[Dictionary] = _build_inward_charge_motes(center, core_col, 14)
		_spawn_mote_burst(gather_motes, "star", tint, core_col, 0.0, _scale_beat_ms(440), 0.90, "vfx_stage", shadow_col)
		beats_cnt += 1
	beats_cnt += _spawn_rising_portrait_props(s, PROP_TEX_TALISMAN, "pb_channel_tal", 6, tint, core_col, 0.04, dur_ms, 18.0, 28.0, 0.94)
	if _spawn_pb_channel_seal(s, tint, core_col):
		beats_cnt += 1
	return {"played": true, "kind": "pb_start", "side": s, "art_id": art_id, "beats_scheduled": beats_cnt, "channel_seal": has_active_pb_seal(s)}


## Plays the Phù Bảo channel interrupt recoil spectacle (snaps the hovering channel seal cleanly in
## two tumbling halves + crimson-amber recoil flash + shattering `talisman_slip` and `ember_spark`
## scatter) when a `pb_interrupt` row fires during forward playback.
func play_pb_interrupt(side: String, art_id: String = "", meta: Dictionary = {}) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		_clear_pb_channel_seal(s)
		return {"played": false, "kind": "pb_interrupt", "side": s, "beats_scheduled": 0, "suppressed": true}
	var recipe: Dictionary = recipe_for("pb_interrupt", meta)
	var reduced: bool = _effective_reduced_motion()
	var crimson: Color = palette_color_for("blood") if _colourblind else Color("#D94A32")
	var amber: Color = palette_color_for("fire") if _colourblind else _COLOR_BRASS_INNER
	var core_col: Color = amber.lerp(_COLOR_IVORY, 0.52)
	var shadow_col: Color = _COLOR_INK_BG.lerp(crimson, 0.35)
	var p_rect: Rect2 = _portrait_local_rect(s)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var dur_ms: int = _scale_beat_ms(int(recipe.get("duration_ms", 420)))
	var dir_back: float = -1.0 if s == "A" else 1.0
	var flash_ok: bool = _try_consume_flash_slot()
	var beats_cnt: int = 0

	var seal_split_cnt: int = _snap_pb_channel_seal_in_two(s, crimson, amber, core_col, scale_r)
	beats_cnt += seal_split_cnt
	_trigger_portrait_hit_flash(s, crimson, flash_ok and not reduced, 0.0)
	if not reduced:
		_trigger_portrait_recoil(s, dir_back * 9.5, dir_back * 2.4, 0, _scale_beat_ms(260))
		if _speed < 3.5:
			_trigger_shake(2.6, 0.18)
	_spawn_ink_ring(center, center, crimson, core_col, 198.0 * scale_r, 2.0, 0.072, 0.0, dur_ms, 0.52 if reduced else 0.88)
	beats_cnt += 1
	beats_cnt += _spawn_prop_radial_burst(PROP_TEX_TALISMAN, "pb_int_tal", 4 if reduced else 8, center, Vector2(dir_back * 0.35, -0.45), crimson, amber, 0.0, _scale_beat_ms(440), scale_r, 0.45, 22.0, 34.0, 90.0, 210.0, 210.0)
	beats_cnt += _spawn_prop_radial_burst(PROP_TEX_EMBER_SPARK, "pb_int_emb", 5 if reduced else 10, center, Vector2(0.0, -0.35), amber, core_col, 0.02, _scale_beat_ms(380), scale_r, 0.35, 16.0, 26.0, 100.0, 240.0, 140.0)
	if not reduced:
		var recoil_motes: Array[Dictionary] = _build_element_motes(center, "fire", crimson, 10, dir_back, false)
		_spawn_mote_burst(recoil_motes, "shard", crimson, core_col, 0.0, _scale_beat_ms(320), 0.90, "vfx_stage", shadow_col)
		beats_cnt += 1
	return {"played": true, "kind": "pb_interrupt", "side": s, "art_id": art_id, "beats_scheduled": beats_cnt, "seal_snapped": seal_split_cnt > 0}


## Schedules and plays the multi-beat calligraphic ink choreography for [param art_id] cast by
## [param caster_side] ("A" or "B") against [param target_side] ("A" or "B").
## Optional [param meta] keys: art_name (String), caster_name (String), element (String),
## slot_global_center (Vector2), is_crit (bool), tier_override (int), absorbed_by_ward (bool).
## Returns a deterministic summary dictionary:
## {"tier": int, "archetype": String, "beats_scheduled": int, "clamped_min_ms": int, "domain_takeover": bool}.
func play_art(art_id: String, caster_side: String, target_side: String, meta: Dictionary = {}) -> Dictionary:
	var c_side: String = _norm_side(caster_side)
	var t_side: String = _norm_side(target_side, "B" if c_side == "A" else "A")
	var hk_low: String = str(meta.get("hit_kind", "")).strip_edges().to_lower()
	if hk_low == "phu_bao" or art_id.begins_with("phu_bao") or art_id.begins_with("pb:"):
		_clear_pb_channel_seal(c_side)
	var recipe: Dictionary = _lookup_art_recipe(art_id, meta)
	return _execute_recipe(art_id, recipe, c_side, t_side, meta)


## Returns the portrait-synchronized Tribulation Boss VFX theme dictionary for [param boss_id].
func tribulation_boss_theme(boss_id: String) -> Dictionary:
	var clean_id: String = boss_id.strip_edges()
	if clean_id == "":
		return {}
	var rec_tbl_v: Variant = _recipes.get("tribulation_bosses", {})
	var rec_entry: Dictionary = {}
	if rec_tbl_v is Dictionary and (rec_tbl_v as Dictionary).has(clean_id):
		var raw_e: Variant = (rec_tbl_v as Dictionary)[clean_id]
		if raw_e is Dictionary:
			rec_entry = raw_e as Dictionary
	var def_entry: Dictionary = {}
	if _TRIBULATION_BOSS_DEFAULTS.has(clean_id) and _TRIBULATION_BOSS_DEFAULTS[clean_id] is Dictionary:
		def_entry = _TRIBULATION_BOSS_DEFAULTS[clean_id] as Dictionary
	if rec_entry.is_empty() and def_entry.is_empty():
		return {}

	var merged: Dictionary = def_entry.duplicate(true)
	for k in rec_entry:
		merged[k] = rec_entry[k]

	var def_pri: Color = _parse_theme_color(merged.get("primary", merged.get("primary_hex", "#8F5CE0")), Color("#8F5CE0"))
	var def_core: Color = _parse_theme_color(
		merged.get("core", merged.get("core_hex", merged.get("highlight", merged.get("highlight_hex", "")))),
		def_pri.lerp(_COLOR_IVORY, 0.68)
	)
	var def_shd: Color = _parse_theme_color(
		merged.get("shadow", merged.get("shadow_hex", "")),
		_COLOR_INK_BG.lerp(def_pri, 0.22)
	)
	var def_bd_pri: Color = _parse_theme_color(
		merged.get("backdrop_primary", merged.get("backdrop_primary_hex", "")),
		def_pri
	)
	var def_bd_shd: Color = _parse_theme_color(
		merged.get("backdrop_shadow", merged.get("backdrop_shadow_hex", "")),
		def_shd
	)
	var fb_path: String = str(
		merged.get("flipbook", merged.get("flipbook_path", merged.get("impact_flipbook", "")))
	).strip_edges()
	if fb_path == "":
		fb_path = "res://assets/vfx/flipbooks/trib_%s.webp" % clean_id
	elif not fb_path.begins_with("res://"):
		fb_path = "res://assets/vfx/flipbooks/" + fb_path
	var elem: String = str(merged.get("element", "lightning")).strip_edges().to_lower()
	if elem == "":
		elem = "lightning"
	var proj_pri: String = str(merged.get("projectile_sprite", "")).strip_edges()
	if proj_pri == "":
		proj_pri = str(_ELEMENT_PROJECTILE_SPRITES.get(elem, "proj_lightning_fork"))
	var proj_sec: String = str(merged.get("secondary_projectile", "")).strip_edges()
	if proj_sec == "":
		proj_sec = "proj_lightning_fork" if proj_pri != "proj_lightning_fork" else "proj_star_comet"

	var out: Dictionary = merged.duplicate(true)
	out["boss_id"] = clean_id
	out["primary"] = def_pri
	out["core"] = def_core
	out["shadow"] = def_shd
	out["backdrop_primary"] = def_bd_pri
	out["backdrop_shadow"] = def_bd_shd
	out["flipbook"] = fb_path
	out["projectile_sprite"] = proj_pri
	out["secondary_projectile"] = proj_sec
	out["element"] = elem
	out["mandala"] = str(merged.get("mandala", "imperial_thunder")).strip_edges()
	return out


## Binds a portrait-synchronized Heavenly Tribulation boss calamity theme & spinning storm vortex halo to [param side].
func set_tribulation_boss_theme(side: String, boss_id: String, phase: int = 1) -> void:
	var s: String = _norm_side(side)
	var clean_id: String = boss_id.strip_edges()
	if clean_id == "":
		_trib_boss_themes.erase(s)
		_clear_trib_vortex_halo(s)
		return
	var theme: Dictionary = tribulation_boss_theme(clean_id)
	if theme.is_empty():
		_trib_boss_themes.erase(s)
		_clear_trib_vortex_halo(s)
		return
	var prev_count: int = 0
	if _trib_boss_themes.has(s):
		var prev_d: Dictionary = _trib_boss_themes[s] as Dictionary
		if str(prev_d.get("boss_id", "")) == clean_id:
			prev_count = int(prev_d.get("cast_counter", 0))
	var eff_phase: int = clampi(phase, 1, 2)
	var stored: Dictionary = {
		"boss_id": clean_id,
		"primary": theme["primary"],
		"core": theme["core"],
		"shadow": theme["shadow"],
		"backdrop_primary": theme["backdrop_primary"],
		"backdrop_shadow": theme["backdrop_shadow"],
		"flipbook": theme["flipbook"],
		"projectile_sprite": theme["projectile_sprite"],
		"secondary_projectile": theme["secondary_projectile"],
		"element": theme["element"],
		"mandala": theme["mandala"],
		"phase": eff_phase,
		"cast_counter": prev_count,
	}
	_trib_boss_themes[s] = stored
	_mount_or_update_trib_vortex_halo(s, stored)


## Plays the dramatic Heavenly Tribulation Phase 1 -> Phase 2 Boss Awakening climax on [param side].
func play_tribulation_phase2_awakening(side: String, boss_id: String, boss_name: String = "") -> void:
	var s: String = _norm_side(side)
	var clean_id: String = boss_id.strip_edges()
	if clean_id == "" and _trib_boss_themes.has(s):
		clean_id = str((_trib_boss_themes[s] as Dictionary).get("boss_id", "")).strip_edges()
	if clean_id != "":
		set_tribulation_boss_theme(s, clean_id, 2)
	elif _trib_boss_themes.has(s):
		var cur_th: Dictionary = _trib_boss_themes[s] as Dictionary
		cur_th["phase"] = 2
		_mount_or_update_trib_vortex_halo(s, cur_th)

	if _suppressed:
		return

	var theme: Dictionary = tribulation_boss_theme(clean_id)
	if theme.is_empty() and _trib_boss_themes.has(s):
		theme = _trib_boss_themes[s] as Dictionary
	var pri_col: Color = theme.get("primary", Color("#B482F5")) as Color
	var core_col: Color = theme.get("core", Color("#FFF2D0")) as Color
	var fb_path: String = str(theme.get("flipbook", "")).strip_edges()
	if fb_path == "" and clean_id != "":
		fb_path = "res://assets/vfx/flipbooks/trib_%s.webp" % clean_id

	var reduced: bool = _effective_reduced_motion()
	if not reduced and _speed < 3.5:
		_hit_stop_remaining = maxf(_hit_stop_remaining, 0.12)
		_trigger_shake(4.2, 0.34)
	_trigger_spotlight_dim(0.42, _scale_beat_ms(760), 0.52)
	_trigger_portrait_hero_glow(s, core_col, float(_scale_beat_ms(820)) / 1000.0, 1.35)

	var p_rect: Rect2 = _portrait_local_rect(s)
	var center_pt: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.30)
	trigger_camera_focus(center_pt, 1.06, 0.40, 0.55)

	# 1. Vertical heaven bolt pillar slamming from top of stage directly onto the boss portrait (0.42 s).
	_spawn_trib_bolt_pillar(center_pt, pri_col, core_col, 0.0, _scale_beat_ms(420), 0.96, 1.18 * scale_r)
	# 2. Erupting Phase-2 Seal Burst scaling 0.45 -> 1.45 with spin & fade over 0.78 s.
	_spawn_trib_seal_burst(center_pt, pri_col, core_col, 0.04, _scale_beat_ms(780), 260.0 * scale_r)
	# 3. Boss's bespoke 4x4 additive flipbook centered over the boss portrait (360 px, 0.85 s).
	if fb_path != "":
		_spawn_trib_boss_flipbook(fb_path, s, center_pt, pri_col, core_col, 0.06, 850, 360.0)
	# 4. Boss-tinted expanding shockwave ring + 16 outward celestial sparks.
	_spawn_ink_ring(
		center_pt,
		center_pt,
		pri_col,
		core_col,
		310.0 * scale_r,
		2.0,
		0.075,
		0.05,
		_scale_beat_ms(520),
		0.56 if reduced else 0.94
	)
	_spawn_prop_radial_burst(
		PROP_TEX_STAR_SPARK,
		"trib_p2_spark_%s" % (clean_id if clean_id != "" else s),
		16,
		center_pt,
		Vector2(0.0, -0.35),
		pri_col,
		core_col,
		0.05,
		_scale_beat_ms(560),
		1.12 * scale_r,
		0.65,
		18.0,
		32.0,
		110.0,
		265.0,
		80.0
	)
	if boss_name.strip_edges() != "":
		_spawn_calligraphy_ribbon(boss_name.strip_edges(), pri_col, theme.get("shadow", _COLOR_INK_BG) as Color, s, _scale_beat_ms(720), null)


## Triggers the Tier-3 Heavenly Tribulation (Thiên Kiếp) lightning & storm domain choreography
## against [param target_side] ("A" or "B"), reading special.tribulation_strike or a built-in fallback.
func play_tribulation_strike(target_side: String, meta: Dictionary = {}) -> Dictionary:
	var t_side: String = _norm_side(target_side)
	var c_side: String = "B" if t_side == "A" else "A"
	var boss_id: String = str(meta.get("boss_id", "")).strip_edges()
	if boss_id == "" and _trib_boss_themes.has(c_side):
		boss_id = str((_trib_boss_themes[c_side] as Dictionary).get("boss_id", "")).strip_edges()
	var boss_theme: Dictionary = tribulation_boss_theme(boss_id) if boss_id != "" else {}

	var special: Dictionary = _recipes.get("special", {})
	var recipe: Dictionary = {}
	if special is Dictionary and special.has("tribulation_strike") and special["tribulation_strike"] is Dictionary:
		recipe = (special["tribulation_strike"] as Dictionary).duplicate(true)
	else:
		recipe = {
			"tier": 3,
			"group": "heavenly-tribulation",
			"element": "thunder",
			"archetype": "lightning_pillar",
			"duration_ms": 1050,
			"accent_hue_shift": 0.0,
			"scale": 1.30,
			"ribbon": true,
			"domain_mask": "res://assets/vfx/masks/domains/tribulation_strike.webp",
			"hit_stop_ms": 48,
			"shake_px": 4.8,
			"beats": [
				{
					"delay_ms": 0,
					"duration_ms": 1050,
					"kind": "domain_wash",
					"stroke_style": "domain_wash",
					"scale": 1.0,
					"rotation_deg": 0.0,
					"intensity": 1.35,
				},
				{
					"delay_ms": 40,
					"duration_ms": 220,
					"kind": "cast_sigil",
					"stroke_style": "ring_pulse",
					"scale": 1.15,
					"rotation_deg": 0.0,
					"intensity": 1.2,
				},
				{
					"delay_ms": 190,
					"duration_ms": 400,
					"kind": "strike",
					"stroke_style": "plunge",
					"scale": 1.30,
					"rotation_deg": 0.0,
					"intensity": 1.45,
				},
				{
					"delay_ms": 480,
					"duration_ms": 340,
					"kind": "impact",
					"stroke_style": "ring_pulse",
					"scale": 1.25,
					"rotation_deg": 0.0,
					"intensity": 1.30,
				},
			],
		}
	var trib_meta: Dictionary = meta.duplicate()
	if not trib_meta.has("art_name"):
		trib_meta["art_name"] = "Heavenly Tribulation"
	if not trib_meta.has("element"):
		trib_meta["element"] = str(boss_theme.get("element", "thunder")) if not boss_theme.is_empty() else "thunder"
	if boss_id != "":
		trib_meta["boss_id"] = boss_id
	var res: Dictionary = _execute_recipe("tribulation_strike", recipe, c_side, t_side, trib_meta)
	if not _suppressed and not boss_theme.is_empty():
		var target_pt: Vector2 = res.get("target_pt", _portrait_hit_center(t_side)) as Vector2
		var arrive_sec: float = maxf(0.0, float(int(res.get("strike_arrival_ms", 180))) / 1000.0)
		var pri_col: Color = boss_theme["primary"] as Color
		var core_col: Color = boss_theme["core"] as Color
		_spawn_trib_bolt_pillar(target_pt, pri_col, core_col, maxf(0.0, arrive_sec - 0.06), _scale_beat_ms(420), 0.94)
		var fb_path: String = str(boss_theme.get("flipbook", "")).strip_edges()
		if fb_path != "":
			var fb_res: Dictionary = _spawn_trib_boss_flipbook(fb_path, t_side, target_pt, pri_col, core_col, arrive_sec, 780, 340.0)
			if bool(fb_res.get("ok", false)):
				res["used_flipbook"] = true
				res["beats_scheduled"] = int(res.get("beats_scheduled", 0)) + 2
	if boss_id != "":
		res["boss_id"] = boss_id
	return res


## Deterministically synchronizes up to [constant MAX_STACKED_WARDS] (`4`) simultaneous concentric
## Ward barrier layers on [param side] ("A" or "B"), ordered inner-to-outer. Scrub-safe: preserves
## per-layer phase/ripple animation when an existing ward remains active, renders distinct painted
## silhouettes and Song-Ming tints per layer, and mirrors the outermost active ward into
## [method ward_state] for backwards compatibility.
func sync_ward_stack(side: String, wards: Array) -> void:
	var s: String = _norm_side(side)
	var stack: Array = _ensure_ward_stack_slots(s)
	var prev_by_id: Dictionary = {}
	for raw_old in stack:
		if raw_old is Dictionary:
			var od: Dictionary = raw_old as Dictionary
			var oid: String = str(od.get("ward_id", ""))
			if oid != "" and bool(od.get("active", false)):
				prev_by_id[oid] = od

	var active_inputs: Array[Dictionary] = []
	for raw_w in wards:
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var w_ratio: float = clampf(float(wd.get("ratio", 1.0)), 0.0, 1.0)
		var w_on: bool = bool(wd.get("active", true)) and w_ratio > 0.0
		if not w_on:
			continue
		active_inputs.append({
			"ward_id": str(wd.get("ward_id", wd.get("id", ""))).strip_edges(),
			"ratio": w_ratio,
			"style": str(wd.get("style", "")).strip_edges(),
			"texture_path": str(wd.get("texture_path", "")).strip_edges(),
			"is_talisman": bool(wd.get("is_talisman", false)),
		})
	if active_inputs.size() > MAX_STACKED_WARDS:
		active_inputs = active_inputs.slice(active_inputs.size() - MAX_STACKED_WARDS)

	var wards_tbl: Variant = _recipes.get("wards", {})
	for i in MAX_STACKED_WARDS:
		var slot: Dictionary = stack[i] as Dictionary
		if i < active_inputs.size():
			var inp: Dictionary = active_inputs[i]
			var wid: String = str(inp["ward_id"])
			var wrec: Dictionary = (
				wards_tbl.get(wid, {})
				if (wards_tbl is Dictionary and (wards_tbl as Dictionary).get(wid) is Dictionary)
				else {}
			)
			var w_style: String = str(inp["style"])
			if w_style == "":
				w_style = str(wrec.get("style", "talisman" if bool(inp["is_talisman"]) else "porcelain"))
			var w_tex: String = str(inp["texture_path"])
			if w_tex == "":
				w_tex = _resolve_ward_texture_path(wid, w_style)
			var keep_anim: Dictionary = prev_by_id.get(wid, {}) as Dictionary
			slot["ward_id"] = wid
			slot["ratio"] = float(inp["ratio"])
			slot["active"] = true
			slot["rot_deg_per_sec"] = float(wrec.get("rotation_deg_per_sec", DEFAULT_WARD_ROT_DEG_PER_SEC))
			slot["style"] = w_style
			slot["texture_path"] = w_tex
			slot["color"] = _resolve_ward_color(wid)
			slot["shatter_active"] = false
			slot["shatter_elapsed"] = 0.0
			if not keep_anim.is_empty():
				slot["angle_rad"] = float(keep_anim.get("angle_rad", float(i) * 0.72))
				slot["absorb_pulse"] = float(keep_anim.get("absorb_pulse", 0.0))
				slot["ripple_progress"] = float(keep_anim.get("ripple_progress", 1.0))
				slot["ripple_strength"] = float(keep_anim.get("ripple_strength", 0.0))
				slot["ripple_elapsed"] = float(keep_anim.get("ripple_elapsed", 0.0))
				slot["hit_uv"] = keep_anim.get("hit_uv", Vector2(0.66 if s == "A" else 0.34, 0.50))
				slot["squish_elapsed"] = float(keep_anim.get("squish_elapsed", 0.0))
				slot["squish_duration"] = float(keep_anim.get("squish_duration", 0.0))
			else:
				slot["angle_rad"] = float(i) * 0.72
				slot["absorb_pulse"] = 0.0
				slot["ripple_progress"] = 1.0
				slot["ripple_strength"] = 0.0
				slot["ripple_elapsed"] = 0.0
				slot["squish_elapsed"] = 0.0
				slot["squish_duration"] = 0.0
		else:
			slot["active"] = false
			slot["ratio"] = 0.0
			if not bool(slot.get("shatter_active", false)):
				slot["ward_id"] = ""

	_sync_ward_summary_from_stack(s)
	_refresh_ward_visual(s)


## Deterministically synchronizes the persistent Option B rectangular Ward barrier frame on
## [param side] ("A" or "B"). Scrub-safe: hiding when [param active] is false or [param ratio] <= 0.0,
## showing amber fracture notches when [param ratio] <= 0.30, applying dashed double-ring geometry
## under colourblind mode, and freezing perimeter motion under reduced_motion.
func sync_ward_state(side: String, ward_id: String, ratio: float, active: bool) -> void:
	var s: String = _norm_side(side)
	var clamped_ratio: float = clampf(ratio, 0.0, 1.0)
	var is_on: bool = active and clamped_ratio > 0.0
	if is_on:
		sync_ward_stack(s, [{"ward_id": ward_id, "ratio": clamped_ratio, "active": true}])
	else:
		var stack: Array = _ensure_ward_stack_slots(s)
		for i in MAX_STACKED_WARDS:
			var slot: Dictionary = stack[i] as Dictionary
			slot["active"] = false
			slot["ratio"] = 0.0
			slot["shatter_active"] = false
			slot["shatter_elapsed"] = 0.0
			slot["ward_id"] = ward_id if i == 0 else ""
		_sync_ward_summary_from_stack(s)
		var st: Dictionary = _ward_states[s]
		st["ward_id"] = ward_id
		st["ratio"] = clamped_ratio
		st["active"] = false
		_apply_ward_recipe_color(s, ward_id)
		_refresh_ward_visual(s)


## Triggers a forward-playback-only luminous crescent arc flash + gentle rising gold/jade motes
## along [param side]'s forward-standing curved Ward shield when a ward raises.
func trigger_ward_raise(side: String, ward_id: String = "") -> void:
	if _suppressed:
		return
	var s: String = _norm_side(side)
	var st: Dictionary = _ward_states[s]
	var eff_id: String = ward_id if ward_id != "" else str(st.get("ward_id", ""))
	if eff_id != "":
		_apply_ward_recipe_color(s, eff_id)
	var reduced: bool = _effective_reduced_motion()
	var outer_idx: int = _find_ward_layer_index(s, eff_id)
	if outer_idx < 0:
		outer_idx = _outermost_active_ward_index(s)
	var tint: Color = st.get("color", _COLOR_WARD_DEFAULT) as Color
	if outer_idx >= 0:
		var slot: Dictionary = (_ward_stack_states[s] as Array)[outer_idx] as Dictionary
		slot["absorb_pulse"] = maxf(float(slot.get("absorb_pulse", 0.0)), 0.28 if reduced else 0.72)
		tint = slot.get("color", tint) as Color
		st["absorb_pulse"] = float(slot["absorb_pulse"])
		_refresh_ward_visual(s)
	elif bool(st.get("active", false)):
		st["absorb_pulse"] = maxf(float(st.get("absorb_pulse", 0.0)), 0.28 if reduced else 0.72)
		_refresh_ward_visual(s)
	var core: Color = tint.lerp(_COLOR_IVORY, 0.74)
	var dur_ms: int = _scale_beat_ms(360)

	# Sleek luminous crescent arc calligraphy flash tracing right along the curved front shield edge.
	var arc_pts: PackedVector2Array = _ward_crescent_arc_points(s, 18)
	_spawn_ink_ribbon(arc_pts, tint, core, 7.0, 0.0, dur_ms, 0.22, 0.78 if not reduced else 0.48, 0.58, _COLOR_INK_BG.lerp(tint, 0.30))

	# 8 tiny rising gold/jade motes lifting smoothly along the front curved shield arc.
	var arc_motes: Array[Dictionary] = []
	var seed_v: int = _next_seed()
	var out_sign: float = 1.0 if s == "A" else -1.0
	var n_pts: int = arc_pts.size()
	for i in 8:
		var idx: int = clampi(int(round(lerpf(1.0, float(maxi(1, n_pts - 2)), (float(i) + 0.5) / 8.0))), 0, maxi(0, n_pts - 1))
		var pt: Vector2 = arc_pts[idx] if n_pts > 0 else _ward_barrier_local_center(s)
		arc_motes.append({
			"pos": pt + Vector2(-out_sign * (2.0 + 10.0 * _hash01(seed_v + i * 7)), 0.0),
			"vel": Vector2(out_sign * (6.0 + 10.0 * _hash01(seed_v + i * 13)), -32.0 - 24.0 * _hash01(seed_v + i * 19)),
			"grav": -10.0,
			"size": 2.2 + 1.3 * _hash01(seed_v + i * 23),
			"alpha": 0.84,
			"delay_f": float(i) * 0.035,
			"col": tint.lerp(_COLOR_BRASS, 0.42),
		})
	_spawn_mote_burst(arc_motes, "ember", tint, core, 0.0, _scale_beat_ms(420), 0.82)


## Triggers a forward-playback-only directional deflection pulse & exact-hit concentric dome ripple
## on [param side]'s curved Ward shield + 140 ms spring squish recoil + deflected sparks.
func trigger_ward_absorb(side: String) -> void:
	trigger_ward_absorb_at_y(side, -1.0, Vector2(-1.0, -1.0), false)


## Triggers a forward-playback-only concentric shockwave ripple on [param side]'s painted
## outermost active Spirit-Barrier at normalized vertical coordinate [param hit_y_norm]
## (0..1, or < 0 for random), optionally anchored at [param impact_pt_override] in stage space
## and throttled by ~90 ms when [param use_throttle] is true so rapid multi-hit volleys ripple smoothly.
func trigger_ward_absorb_at_y(
	side: String,
	hit_y_norm: float = -1.0,
	impact_pt_override: Vector2 = Vector2(-1.0, -1.0),
	use_throttle: bool = true
) -> void:
	if _suppressed:
		return
	var s: String = _norm_side(side)
	var outer_idx: int = _outermost_active_ward_index(s)
	var st: Dictionary = _ward_states[s]
	if outer_idx < 0 and not bool(st.get("active", false)):
		return
	if use_throttle and (_visual_clock_sec - float(_ward_absorb_last_sec.get(s, -10.0))) < 0.09:
		return
	_ward_absorb_last_sec[s] = _visual_clock_sec
	var reduced: bool = _effective_reduced_motion()
	var hit_x: float = 0.66 if s == "A" else 0.34
	var hit_y: float = clampf(hit_y_norm, 0.20, 0.80) if hit_y_norm >= 0.0 else _hit_rng.randf_range(0.28, 0.72)
	var target_slot: Dictionary = (_ward_stack_states[s] as Array)[outer_idx] as Dictionary if outer_idx >= 0 else st
	target_slot["absorb_pulse"] = 0.35 if reduced else 1.0
	target_slot["hit_uv"] = Vector2(hit_x, hit_y)
	target_slot["ripple_progress"] = 0.0
	target_slot["ripple_strength"] = 0.45 if reduced else 1.0
	target_slot["ripple_elapsed"] = 0.0
	target_slot["ripple_duration"] = 0.38
	target_slot["squish_elapsed"] = 0.0
	target_slot["squish_duration"] = 0.0 if reduced else 0.14
	if target_slot != st:
		st["absorb_pulse"] = target_slot["absorb_pulse"]
		st["hit_uv"] = target_slot["hit_uv"]
		st["ripple_progress"] = 0.0
		st["ripple_strength"] = target_slot["ripple_strength"]
		st["ripple_elapsed"] = 0.0
		st["ripple_duration"] = 0.38
		st["squish_elapsed"] = 0.0
		st["squish_duration"] = target_slot["squish_duration"]
	_refresh_ward_visual(s)
	var tint: Color = target_slot.get("color", _COLOR_WARD_DEFAULT) as Color
	var core: Color = tint.lerp(_COLOR_IVORY, 0.78)
	var impact_pt: Vector2 = (
		impact_pt_override
		if impact_pt_override.x >= 0.0
		else _portrait_random_hit_point(s, true, 0.85)
	)
	var out_sign: float = 1.0 if s == "A" else -1.0

	# Sleek small wet-ink deflection ping right on the painted Spirit-Barrier outer arc.
	_spawn_ink_ring(
		impact_pt,
		impact_pt,
		tint,
		core,
		118.0 * _portrait_scale_ratio(s),
		1.0,
		0.082,
		0.0,
		_scale_beat_ms(280),
		0.52 if reduced else 0.82
	)
	if not reduced:
		var sparks: Array[Dictionary] = []
		var seed_v: int = _next_seed()
		for i in 7:
			var ang: float = deg_to_rad(-62.0 + float(i) * 20.5 + (_hash01(seed_v + i * 5) - 0.5) * 10.0)
			var spd: float = 48.0 + 42.0 * _hash01(seed_v + i * 11)
			sparks.append({
				"pos": impact_pt + Vector2(0.0, (_hash01(seed_v + i * 3) - 0.5) * 28.0),
				"vel": Vector2(cos(ang) * out_sign * spd, sin(ang) * spd),
				"grav": 58.0,
				"size": 2.6 + 1.5 * _hash01(seed_v + i * 17),
				"rot": ang,
				"spin": 2.4 * out_sign,
				"alpha": 0.90,
				"col": tint.lerp(_COLOR_IVORY, 0.35),
			})
		_spawn_mote_burst(sparks, "shard", tint, core, 0.0, _scale_beat_ms(300), 0.88)


## Alias for [method trigger_ward_absorb] driving the exact-hit curved shield dome ripple & recoil.
func play_ward_absorb(side: String) -> void:
	trigger_ward_absorb(side)


## Triggers a forward-playback-only outward breakup of the matching (or outermost active) curved
## shield dome on [param side], preserving any remaining inner stacked wards, playing the 4x4
## `imp_ward_shatter_shards.webp` flipbook, 14 spinning glowing shards, shockwave ring, and a
## brief 90 ms dramatic hit-stop (skipped under reduced_motion or 4x speed).
func trigger_ward_shatter(side: String, ward_id: String = "") -> void:
	if _suppressed:
		return
	var s: String = _norm_side(side)
	var st: Dictionary = _ward_states[s]
	var stack: Array = _ensure_ward_stack_slots(s)
	var target_idx: int = _find_ward_layer_index(s, ward_id)
	if target_idx < 0:
		target_idx = _outermost_active_ward_index(s)
	var dur_ms: int = _scale_beat_ms(440)
	var dur_sec: float = float(dur_ms) / 1000.0
	var tint: Color = st.get("color", _COLOR_WARD_DEFAULT) as Color
	var eff_id: String = ward_id if ward_id != "" else str(st.get("ward_id", ""))
	if target_idx >= 0:
		var slot: Dictionary = stack[target_idx] as Dictionary
		if eff_id == "":
			eff_id = str(slot.get("ward_id", ""))
		if eff_id != "":
			slot["ward_id"] = eff_id
			slot["color"] = _resolve_ward_color(eff_id)
			slot["texture_path"] = _resolve_ward_texture_path(eff_id, str(slot.get("style", "")))
		tint = slot.get("color", tint) as Color
		slot["active"] = false
		slot["ratio"] = 0.0
		slot["shatter_active"] = true
		slot["shatter_elapsed"] = 0.0
		slot["shatter_duration"] = dur_sec
		slot["ripple_strength"] = 0.0
		slot["ripple_progress"] = 1.0
		slot["squish_duration"] = 0.0
	else:
		var slot0: Dictionary = stack[0] as Dictionary
		if eff_id != "":
			slot0["ward_id"] = eff_id
			slot0["color"] = _resolve_ward_color(eff_id)
			slot0["texture_path"] = _resolve_ward_texture_path(eff_id, str(slot0.get("style", "")))
		tint = slot0.get("color", tint) as Color
		slot0["active"] = false
		slot0["ratio"] = 0.0
		slot0["shatter_active"] = true
		slot0["shatter_elapsed"] = 0.0
		slot0["shatter_duration"] = dur_sec

	_sync_ward_summary_from_stack(s)
	st["shatter_active"] = true
	st["shatter_elapsed"] = 0.0
	st["shatter_duration"] = dur_sec
	_refresh_ward_visual(s)

	var reduced: bool = _effective_reduced_motion()
	if not reduced and _speed < 3.5:
		_hit_stop_remaining = maxf(_hit_stop_remaining, 0.09)
		_trigger_shake(3.4, 0.20)
	var core: Color = tint.lerp(_COLOR_BRASS, 0.42).lerp(_COLOR_IVORY, 0.45)
	var deflect_pt: Vector2 = _ward_barrier_local_center(s)
	var away_x: float = -1.0 if s == "A" else 1.0

	# 4x4 cinematic ward shatter shard explosion flipbook right on the breaking barrier arc!
	_spawn_flipbook_beat({
		"path": FLIPBOOK_IMP_WARD_SHATTER,
		"cols": 4,
		"rows": 4,
		"duration_ms": 580,
		"size_px": 280.0,
		"max_size_px": 360.0,
		"behind_portrait": false,
		"keep_natural_color": not _colourblind,
		"anchor_pos": deflect_pt,
		"node_name": "VfxWardShatterFlipbook",
		"opacity": 0.65 if reduced else 0.94,
		"additive": true,
	}, s, 2, tint, 0.0, 0.0)

	# Crisp breaking shockwave ring at the facing dome wall.
	_spawn_ink_ring(
		deflect_pt,
		deflect_pt,
		tint.lerp(_COLOR_BRASS, 0.35),
		core,
		186.0 * _portrait_scale_ratio(s),
		2.0,
		0.072,
		0.0,
		dur_ms,
		0.50 if reduced else 0.90
	)

	# 14 spinning glowing diamond/hex shield shards bursting outward from the curved crescent shield.
	var arc_pts: PackedVector2Array = _ward_crescent_arc_points(s, 14)
	var center: Vector2 = _portrait_local_rect(s).get_center()
	var shards: Array[Dictionary] = []
	var seed_v: int = _next_seed()
	var count: int = 8 if reduced else 14
	var n_arc: int = arc_pts.size()
	for i in count:
		var idx: int = clampi(int(round(lerpf(0.0, float(maxi(0, n_arc - 1)), float(i) / float(maxi(1, count - 1))))), 0, maxi(0, n_arc - 1))
		var pt: Vector2 = arc_pts[idx] if n_arc > 0 else deflect_pt
		var rad_dir: Vector2 = (pt - center).normalized()
		var out_dir: Vector2 = (rad_dir + Vector2(-away_x * 0.55, (_hash01(seed_v + i * 5) - 0.5) * 0.45 - 0.12)).normalized()
		var spd: float = (26.0 if reduced else 82.0) + (22.0 if reduced else 74.0) * _hash01(seed_v + i * 9)
		var warm_mix: float = _hash01(seed_v + i * 19) * 0.55
		shards.append({
			"pos": pt,
			"vel": out_dir * spd,
			"grav": 45.0 if reduced else 128.0,
			"size": 3.8 + 2.6 * _hash01(seed_v + i * 13),
			"rot": out_dir.angle(),
			"spin": (5.2 if i % 2 == 0 else -5.6) * (0.2 if reduced else 1.0),
			"alpha": 0.95,
			"col": tint.lerp(_COLOR_BRASS, warm_mix),
		})
	_spawn_mote_burst(shards, "shard", tint, core, 0.0, _scale_beat_ms(460), 0.94)


## Alias for [method trigger_ward_shatter] animating curved shield shatter, shards, and 90 ms hit-stop.
func play_ward_shatter(side: String, ward_id: String = "") -> void:
	trigger_ward_shatter(side, ward_id)


## Synchronizes the persistent radiating Chân Khí buff mist aura (`BuffQiMistA`/`BuffQiMistB`)
## behind [param side]'s portrait across 3 power tiers (1-2 stacks, 3-5 stacks, 6+ or empowered).
func sync_buff_aura_state(
	side: String,
	stack_count: int,
	dominant_element: String,
	tint: Color,
	core_col: Color,
	empowered: bool
) -> void:
	var s: String = _norm_side(side)
	var st: Dictionary = _buff_mist_states[s]
	var is_on: bool = (stack_count > 0 or empowered) and not _suppressed
	st["active"] = is_on
	st["stack_count"] = maxi(0, stack_count)
	st["empowered"] = empowered
	st["dominant_element"] = dominant_element
	if is_on:
		var eff_tint: Color = tint
		if eff_tint.a <= 0.01:
			eff_tint = palette_color_for(dominant_element if dominant_element != "" else "light")
		var eff_core: Color = core_col if core_col.a > 0.01 else eff_tint.lerp(_COLOR_IVORY, 0.68)
		st["tint"] = eff_tint
		st["core_col"] = eff_core
		if stack_count >= 6 or empowered:
			st["target_intensity"] = 1.18
			st["target_opacity"] = 0.96
		elif stack_count >= 3:
			st["target_intensity"] = 0.76
			st["target_opacity"] = 0.82
		else:
			st["target_intensity"] = 0.42
			st["target_opacity"] = 0.58
	else:
		st["target_intensity"] = 0.0
		st["target_opacity"] = 0.0
	_apply_buff_qi_mist_uniforms(s)


## Plays a Buff-Cast Ignition Burst on [param side]: a snappy 180 ms inward qi convergence pull
## onto the portrait followed by an outward expanding shockwave ring and a brief intensity surge
## on the persistent `BuffQiMist` overlay.
func play_buff_ignite(side: String, tint: Color, core_col: Color) -> void:
	if _suppressed:
		return
	var s: String = _norm_side(side)
	var reduced: bool = _effective_reduced_motion()
	var center: Vector2 = _portrait_local_center(s)
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var shadow_col: Color = _COLOR_INK_BG.lerp(tint, 0.28)
	var pull_ms: int = _scale_beat_ms(180)
	var pull_sec: float = float(pull_ms) / 1000.0

	# 1. Snappy 180 ms inward qi convergence pull onto the portrait.
	_spawn_ink_ring(
		center,
		center,
		tint,
		core_col,
		186.0 * scale_r,
		1.0,
		0.064,
		0.0,
		pull_ms,
		0.42 if reduced else 0.80,
		0.0,
		false,
		true
	)
	if not reduced:
		var gather_motes: Array[Dictionary] = _build_inward_charge_motes(center, core_col, 10)
		_spawn_mote_burst(gather_motes, "star", tint, core_col, 0.0, pull_ms, 0.88, "vfx_stage", shadow_col)

	# 2. Outward expanding shockwave ring right after convergence + BuffQiMist intensity surge.
	_spawn_ink_ring(
		center,
		center,
		tint.lerp(core_col, 0.30),
		core_col,
		224.0 * scale_r,
		2.0,
		0.062,
		pull_sec,
		_scale_beat_ms(360),
		0.48 if reduced else 0.90
	)
	if _buff_mist_states.has(s):
		var bm: Dictionary = _buff_mist_states[s]
		bm["ignite_boost"] = 0.24 if reduced else 0.48
		if not bool(bm.get("active", false)):
			bm["tint"] = tint
			bm["core_col"] = core_col
		_apply_buff_qi_mist_uniforms(s)


## Synchronizes pre-cast charge anticipation ("Inhale") for [param side] when an art charges
## from 75% to 100%: spawns inward-spiraling qi wisps and softly brightens the caster rim halo.
func sync_charge_anticipation(side: String, art_id: String, charge_ratio: float, tint: Color, tier: int) -> void:
	var s: String = _norm_side(side)
	var ca: Dictionary = _charge_anticipation[s]
	var active_now: bool = (charge_ratio >= 0.75) and not _suppressed and not bool(_side_ko.get(s, false))
	ca["active"] = active_now
	ca["art_id"] = art_id if active_now else ""
	ca["ratio"] = clampf(charge_ratio, 0.0, 1.0) if active_now else 0.0
	ca["tier"] = clampi(tier, 0, 3)
	if active_now:
		ca["tint"] = tint
	else:
		ca["wisp_accum"] = 0.0
	_refresh_portrait_rim_baseline(s)


## Enables or disables live-combat idle breathing sway on fighter portraits (active during live
## forward playback; returns portraits cleanly to exact rest positions while paused or ended).
func set_combat_live(live: bool) -> void:
	_combat_live = live
	if not _combat_live:
		_clear_idle_breath_on_side("A")
		_clear_idle_breath_on_side("B")


## Synchronizes Duel Scroll ambient momentum & Low-HP desperation pulse rims from
## live normalized HP ratios for sides A and B.
func sync_battle_momentum(hp_ratio_a: float, hp_ratio_b: float) -> void:
	_momentum_hp_a = clampf(hp_ratio_a, 0.0, 1.0)
	_momentum_hp_b = clampf(hp_ratio_b, 0.0, 1.0)
	_hp_ratios["A"] = _momentum_hp_a
	_hp_ratios["B"] = _momentum_hp_b
	if is_instance_valid(_ambient_canvas):
		_ambient_canvas.lead_bias = clampf(_momentum_hp_a - _momentum_hp_b, -1.0, 1.0)
		_ambient_canvas.desperation = (
			(_momentum_hp_a > 0.0 and _momentum_hp_a < 0.35)
			or (_momentum_hp_b > 0.0 and _momentum_hp_b < 0.35)
		)
	_refresh_portrait_rim_baseline("A")
	_refresh_portrait_rim_baseline("B")


## Synchronizes living fighters' normalized HP ratios (`0.0..1.0`) for the Low-HP (<= 25%)
## crimson urgency rim pulse on `_portrait_juice` (static low rim under `reduced_motion`).
func sync_hp_ratios(ratio_a: float, ratio_b: float) -> void:
	sync_battle_momentum(ratio_a, ratio_b)


## Synchronizes up to [constant MAX_STATUS_AURAS] persistent additive portrait status aura overlays
## (`StatusAura_<side>_0..2`) for [param side] from canonical or aliased aura keys.
## Scrub-safe: passing `[]` or when the fighter is KO'd hides all slots immediately.
func sync_status_auras(side: String, aura_keys: Array) -> void:
	var s: String = _norm_side(side)
	var active: Array[String] = []
	if not _suppressed and not bool(_side_ko.get(s, false)):
		var seen: Dictionary = {}
		for raw_k in aura_keys:
			var canon: String = _normalize_status_aura_key(str(raw_k))
			if canon != "" and not seen.has(canon):
				seen[canon] = true
				active.append(canon)
				if active.size() >= MAX_STATUS_AURAS:
					break
	_status_aura_keys[s] = active
	_refresh_status_auras_visual(s)


## Returns the ordered array of currently active canonical status aura keys on [param side].
func active_status_auras(side: String) -> Array:
	var s: String = _norm_side(side)
	return (_status_aura_keys.get(s, []) as Array).duplicate()


## Resolves a Spirit Beast or Spirit Insect companion ID & metadata dictionary to the matching
## `res://assets/vfx/companions/comp_*.webp` phantom strike texture path.
func resolve_companion_sprite_path(comp_id: String, comp_info: Dictionary = {}) -> String:
	var key: String = _resolve_companion_sprite_key(comp_id, comp_info)
	return str(COMPANION_STRIKE_TEXTURES.get(key, COMPANION_STRIKE_TEXTURES["fox"]))


## Launches an additive phantom companion strike sprite (`assets/vfx/companions/comp_*.webp`)
## across the Clash Stage from [param caster_side]'s facing edge to the opposing portrait,
## leaving trailing elemental motes and bursting on arrival with an elemental flash/ring & recoil.
func play_companion_strike(caster_side: String, comp_id: String, comp_info: Dictionary = {}) -> Dictionary:
	var c_side: String = _norm_side(caster_side)
	var t_side: String = "B" if c_side == "A" else "A"
	var sprite_key: String = _resolve_companion_sprite_key(comp_id, comp_info)
	var tex_path: String = str(COMPANION_STRIKE_TEXTURES.get(sprite_key, COMPANION_STRIKE_TEXTURES["fox"]))
	if _suppressed:
		return {
			"played": false,
			"caster_side": c_side,
			"target_side": t_side,
			"comp_id": comp_id,
			"sprite_key": sprite_key,
			"texture_path": tex_path,
			"beats_scheduled": 0,
			"suppressed": true,
		}
	var reduced: bool = _effective_reduced_motion()
	var dir_sign: float = 1.0 if c_side == "A" else -1.0
	var elem_raw: String = str(comp_info.get("element", "")).strip_edges().to_lower()
	if elem_raw == "":
		var meta_sub: Variant = comp_info.get("meta", {})
		if meta_sub is Dictionary:
			elem_raw = str((meta_sub as Dictionary).get("element", "")).strip_edges().to_lower()
	if elem_raw == "" or elem_raw == "phys" or elem_raw == "physical":
		elem_raw = _default_element_for_companion_key(sprite_key)
	var tint: Color = palette_color_for(elem_raw)
	var core_col: Color = tint.lerp(_COLOR_IVORY, 0.62)
	var shadow_col: Color = _COLOR_INK_BG.lerp(tint, 0.30)
	var scale_r: float = clampf(_portrait_scale_ratio(t_side), 0.72, 1.25)
	var origin_pt: Vector2 = _portrait_facing_edge(c_side) + Vector2(dir_sign * 8.0, -8.0 * scale_r)
	var target_pt: Vector2 = _portrait_hit_center(t_side)
	var ctrl_pt: Vector2 = origin_pt.lerp(target_pt, 0.48) + Vector2(0.0, -34.0 * scale_r)
	var flight_ms: int = _scale_flight_ms(340)
	var beats_cnt: int = 0

	var stage: Control = _anchor_control("vfx_stage")
	var tex: Texture2D = _load_prop_texture(tex_path)
	var sprite_rect: TextureRect = null
	var spr_sz := Vector2(224.0, 112.0) * scale_r
	if stage != null and tex != null:
		sprite_rect = TextureRect.new()
		sprite_rect.name = "VfxCompanionStrike"
		sprite_rect.texture = tex
		sprite_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sprite_rect.flip_h = (c_side == "B")
		sprite_rect.z_index = 1
		sprite_rect.size = spr_sz
		sprite_rect.pivot_offset = spr_sz * 0.5
		sprite_rect.position = (target_pt if reduced else origin_pt) - spr_sz * 0.5
		var cmat := CanvasItemMaterial.new()
		cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		sprite_rect.material = cmat
		stage.add_child(sprite_rect)

	var strike_entry: Dictionary = {
		"type": "companion_strike",
		"node": sprite_rect,
		"p0": origin_pt,
		"ctrl": ctrl_pt,
		"p1": target_pt,
		"size": spr_sz,
		"tint": tint.lerp(Color.WHITE, 0.55) if not _colourblind else tint,
		"dir_sign": dir_sign,
		"delay": 0.0,
		"elapsed": 0.0,
		"duration": float(maxi(MIN_BEAT_MS, flight_ms)) / 1000.0,
	}
	_apply_beat_visual(strike_entry, 0.0)
	_active_beats.append(strike_entry)
	beats_cnt += 1

	# Trailing elemental motes along the surge arc (skipped under reduced_motion).
	if not reduced:
		var trail_motes: Array[Dictionary] = _build_trail_motes(origin_pt, ctrl_pt, target_pt, tint, 12)
		var m_style: String = "moth" if sprite_key == "insect" else ("shard" if sprite_key == "wolf" else "ink_drop")
		_spawn_mote_burst(trail_motes, m_style, tint, core_col, 0.0, _scale_beat_ms(flight_ms + 90), 0.88, "vfx_stage", shadow_col)
		beats_cnt += 1

	# Arrival impact burst: flash/bloom + ink ring + portrait recoil.
	var arrival_sec: float = (0.04 if reduced else (float(flight_ms) / 1000.0 * 0.82))
	var flash_ok: bool = _try_consume_flash_slot()
	_pending_impacts.append({
		"delay_sec": arrival_sec,
		"target_side": t_side,
		"dir_sign": dir_sign,
		"struck_side_dir": -1.0 if t_side == "B" else 1.0,
		"tint": tint,
		"core_col": core_col,
		"shadow_col": shadow_col,
		"target_pt": target_pt,
		"tier": 1,
		"hit_stop_sec": 0.0,
		"shake_px": 0.0 if (reduced or _speed >= 3.5) else 2.2,
		"shake_dur": 0.14,
		"recoil_px": 9.0,
		"tilt_deg": 2.2,
		"recoil_dur_ms": _scale_beat_ms(220),
		"should_flash": true,
		"flash_allowed": flash_ok,
		"bloom_size": 175.0 * scale_r,
		"bloom_opacity": 0.45 if reduced else 0.82,
		"bloom_ms": _scale_beat_ms(260),
		"shock_veil_ms": _scale_beat_ms(280),
		"impact_flipbook": "",
		"impact_style": "",
		"prop_id": "",
		"s_eff": scale_r,
		"energy_boost": 1.0,
		"element": elem_raw,
		"art_id": comp_id,
		"ward_intercept": bool(comp_info.get("absorbed_by_ward", false)),
	})
	_spawn_ink_ring(target_pt, target_pt, tint, core_col, 176.0 * scale_r, 2.0, 0.068, arrival_sec, _scale_beat_ms(320), 0.44 if reduced else 0.86)
	beats_cnt += 1

	return {
		"played": true,
		"caster_side": c_side,
		"target_side": t_side,
		"comp_id": comp_id,
		"sprite_key": sprite_key,
		"texture_path": tex_path,
		"flight_ms": flight_ms,
		"beats_scheduled": beats_cnt,
	}


## Plays the `CULL` execution spectacle: crimson-gold diagonal cross-slash ribbons + execution
## seal burst on [param target_side] (+ subtle 1.04x focus zoom when not `reduced_motion`).
func play_cull_execute(caster_side: String, target_side: String) -> Dictionary:
	var c_side: String = _norm_side(caster_side)
	var t_side: String = _norm_side(target_side, "B" if c_side == "A" else "A")
	if _suppressed:
		return {"played": false, "kind": "cull", "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var crimson: Color = palette_color_for("blood") if _colourblind else Color("#CC2E2B")
	var gold: Color = Color("#F0E442") if _colourblind else _COLOR_BRASS_INNER
	var core_col: Color = _COLOR_IVORY
	var shadow_col: Color = _COLOR_INK_BG.lerp(crimson, 0.38)
	var p_rect: Rect2 = _portrait_local_rect(t_side)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(t_side), 0.72, 1.25)
	var span_x: float = p_rect.size.x * 0.74
	var span_y: float = p_rect.size.y * 0.56
	var slash_ms: int = _scale_beat_ms(360)
	var beats_cnt: int = 0

	# Diagonal X cross-slash ribbons across target portrait.
	var pts1 := PackedVector2Array([
		center + Vector2(-span_x, -span_y),
		center + Vector2(-span_x * 0.15, -span_y * 0.12),
		center + Vector2(span_x, span_y),
	])
	var pts2 := PackedVector2Array([
		center + Vector2(span_x, -span_y),
		center + Vector2(span_x * 0.15, -span_y * 0.12),
		center + Vector2(-span_x, span_y),
	])
	_spawn_ink_ribbon(pts1, crimson, gold, 18.0 * scale_r, 0.0, slash_ms, 0.25, 0.65 if reduced else 0.96, 0.62, shadow_col)
	_spawn_ink_ribbon(pts2, gold, core_col, 15.0 * scale_r, 0.05, slash_ms, 0.22, 0.65 if reduced else 0.96, 0.62, shadow_col)
	beats_cnt += 2

	# Execution seal burst + radial impact bloom.
	_spawn_ink_ring(center, center, crimson, gold, 238.0 * scale_r, 2.0, 0.072, 0.02, _scale_beat_ms(440), 0.52 if reduced else 0.92)
	_spawn_impact_bloom(center, crimson, core_col, 210.0 * scale_r, 0.02, _scale_beat_ms(340), 0.42 if reduced else 0.88, 0.0, Vector2.ZERO, 1)
	_spawn_dao_array(center, 224.0 * scale_r, Vector2.ONE, gold, core_col, 0.0, _scale_beat_ms(520), 1.0, 0.44 if reduced else 0.86, 1, crimson, 6.0, 0.0, 0.0, 2.0)
	beats_cnt += 3

	var flash_ok: bool = _try_consume_flash_slot()
	_trigger_portrait_hit_flash(t_side, crimson, flash_ok and not reduced, -1.0 if t_side == "B" else 1.0)
	if not reduced:
		var dir_push: float = 1.0 if t_side == "B" else -1.0
		_trigger_portrait_recoil(t_side, dir_push * 13.0, dir_push * 3.2, 0, _scale_beat_ms(300))
		trigger_camera_focus(center, 1.04, 0.22, 0.34)
		if _speed < 3.5:
			_trigger_shake(4.2, 0.24)
		var cull_motes: Array[Dictionary] = _build_element_motes(center, "fire", crimson, 14, dir_push, false)
		_spawn_mote_burst(cull_motes, "shard", crimson, gold, 0.02, _scale_beat_ms(400), 0.92, "vfx_stage", shadow_col)
		beats_cnt += 1
	return {"played": true, "kind": "cull", "caster_side": c_side, "target_side": t_side, "beats_scheduled": beats_cnt}


## Plays the `FEED` formation qi-stream arc & charge sparkle rising around [param side]'s portrait.
func play_engine_feed(side: String, from_slot: int, to_slot: int) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		return {"played": false, "kind": "feed", "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var jade: Color = palette_color_for("wood") if _colourblind else Color("#5FD2A2")
	var gold: Color = Color("#F0E442") if _colourblind else _COLOR_BRASS_INNER
	var core_col: Color = _COLOR_IVORY
	var p_rect: Rect2 = _portrait_local_rect(s)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var dir_s: float = 1.0 if s == "A" else -1.0
	var slot_bias: float = clampf(float(to_slot - from_slot) * 0.14, -0.45, 0.45)
	var arc_pts := PackedVector2Array([
		center + Vector2(-dir_s * p_rect.size.x * 0.44, p_rect.size.y * (0.42 + slot_bias * 0.2)),
		center + Vector2(dir_s * p_rect.size.x * 0.48, 0.0),
		center + Vector2(dir_s * p_rect.size.x * 0.14, -p_rect.size.y * 0.44),
	])
	var beats_cnt: int = 0
	_spawn_ink_ribbon(arc_pts, jade, gold, 10.0 * scale_r, 0.0, _scale_beat_ms(360), 0.18, 0.50 if reduced else 0.86, 0.56)
	beats_cnt += 1
	beats_cnt += _spawn_rising_portrait_props(s, PROP_TEX_STAR_SPARK, "eng_feed", 3 if reduced else 6, gold, core_col, 0.0, _scale_beat_ms(440), 12.0, 20.0, 0.88)
	_trigger_portrait_hero_glow(s, jade.lerp(gold, 0.45), 0.42, 0.55)
	return {"played": true, "kind": "feed", "side": s, "from_slot": from_slot, "to_slot": to_slot, "beats_scheduled": beats_cnt}


## Plays the `BANK` condensing golden charge ring shrinking inward onto [param side]'s portrait.
func play_engine_bank(side: String, scale_val: float) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		return {"played": false, "kind": "bank", "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var gold: Color = Color("#F0E442") if _colourblind else _COLOR_BRASS_INNER
	var core_col: Color = _COLOR_IVORY
	var center: Vector2 = _portrait_local_center(s)
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var mag: float = clampf(0.90 + absf(scale_val) * 0.14, 0.90, 1.35)
	var beats_cnt: int = 0

	# Reverse ink ring condenses tightly inward onto portrait.
	_spawn_ink_ring(center, center, gold, core_col, 214.0 * scale_r * mag, 2.0, 0.062, 0.0, _scale_beat_ms(420), 0.48 if reduced else 0.88, 0.0, false, true)
	beats_cnt += 1
	if not reduced:
		var inward: Array[Dictionary] = _build_inward_charge_motes(center, gold, 10)
		_spawn_mote_burst(inward, "star", gold, core_col, 0.0, _scale_beat_ms(380), 0.86, "vfx_stage")
		beats_cnt += 1
	_trigger_portrait_hero_glow(s, gold, 0.52, 0.68)
	return {"played": true, "kind": "bank", "side": s, "scale_val": scale_val, "beats_scheduled": beats_cnt}


## Plays the `STEP` ascending golden Dao-seal ring around [param side], scaling subtly with [param step_num].
func play_combo_step(side: String, step_num: int) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		return {"played": false, "kind": "step", "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var st_n: int = maxi(1, step_num)
	var step_mult: float = 1.0 + minf(0.32, float(st_n - 1) * 0.08)
	var gold: Color = Color("#F0E442") if _colourblind else _COLOR_BRASS_INNER
	var amber: Color = _COLOR_BRASS
	var core_col: Color = _COLOR_IVORY
	var p_rect: Rect2 = _portrait_local_rect(s)
	var from_pt: Vector2 = p_rect.get_center() + Vector2(0.0, p_rect.size.y * 0.18)
	var to_pt: Vector2 = p_rect.get_center() - Vector2(0.0, p_rect.size.y * 0.12)
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var beats_cnt: int = 0

	_spawn_ink_ring(from_pt, to_pt, gold, core_col, 178.0 * scale_r * step_mult, minf(3.0, float(st_n)), 0.056, 0.0, _scale_beat_ms(380), 0.46 if reduced else 0.86)
	_spawn_dao_array(p_rect.get_center(), 188.0 * scale_r * step_mult, Vector2.ONE, gold, core_col, 0.0, _scale_beat_ms(460), 1.0, 0.36 if reduced else 0.72, 1, amber, 5.0, 0.0, 0.0, 1.5)
	beats_cnt += 2
	_trigger_portrait_hero_glow(s, gold, 0.44, 0.56 + minf(0.30, float(st_n) * 0.08))
	return {"played": true, "kind": "step", "side": s, "step_num": st_n, "beats_scheduled": beats_cnt}


## Plays the `EMPOWER` luminous champagne-gold rising spark burst & hero rim glow on [param side].
func play_empower_glow(side: String, tint_override: Color = Color.TRANSPARENT) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		return {"played": false, "kind": "empower", "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var champagne: Color = tint_override if tint_override.a > 0.01 else (Color("#FFF2A8") if _colourblind else Color("#F4D88A"))
	var core_col: Color = _COLOR_IVORY
	var center: Vector2 = _portrait_local_center(s)
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var beats_cnt: int = 0

	_trigger_portrait_hero_glow(s, champagne, 0.76, 1.05)
	_spawn_ink_ring(center, center, champagne, core_col, 206.0 * scale_r, 2.0, 0.058, 0.0, _scale_beat_ms(440), 0.48 if reduced else 0.86)
	beats_cnt += 1
	beats_cnt += _spawn_rising_portrait_props(s, PROP_TEX_STAR_SPARK, "empower_spark", 4 if reduced else 8, champagne, core_col, 0.0, _scale_beat_ms(560), 14.0, 24.0, 0.94)
	if not reduced:
		_trigger_portrait_lift(s, 5.5, _scale_beat_ms(340), 1.03)
	return {"played": true, "kind": "empower", "side": s, "beats_scheduled": beats_cnt}


## Plays the `ESCAPE` ink-mist vanish swirl & brief ethereal portrait fade-out pulse on [param side].
func play_escape_vanish(side: String) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		return {"played": false, "kind": "escape", "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var mist_col: Color = palette_color_for("wind") if _colourblind else Color("#B4D4DC")
	var core_col: Color = _COLOR_IVORY
	var shadow_col: Color = _COLOR_INK_BG.lerp(mist_col, 0.28)
	var center: Vector2 = _portrait_local_center(s)
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var dir_back: float = -1.0 if s == "A" else 1.0
	var dur_ms: int = _scale_beat_ms(520)
	var beats_cnt: int = 0

	_spawn_ink_ring(center, center + Vector2(dir_back * 26.0, -10.0), mist_col, core_col, 224.0 * scale_r, 2.0, 0.072, 0.0, dur_ms, 0.48 if reduced else 0.86)
	beats_cnt += 1
	beats_cnt += _spawn_prop_radial_burst(PROP_TEX_MIST_PUFF, "esc_mist", 4 if reduced else 8, center, Vector2(dir_back * 0.55, -0.35), mist_col, core_col, 0.0, dur_ms, scale_r, 0.42, 34.0, 56.0, 65.0, 145.0, -35.0)
	if not reduced:
		var swirl_motes: Array[Dictionary] = _build_element_motes(center, "wind", mist_col, 12, dir_back, true)
		_spawn_mote_burst(swirl_motes, "ink_drop", mist_col, core_col, 0.0, dur_ms, 0.84, "vfx_stage", shadow_col)
		beats_cnt += 1
		_spawn_portrait_afterimage(s, Vector2(dir_back * 28.0, 0.0), mist_col)
		_trigger_portrait_fade_pulse(s, 0.36, float(dur_ms) / 1000.0)
	return {"played": true, "kind": "escape", "side": s, "beats_scheduled": beats_cnt}


## Plays a crisp `EVADE` / `DECOY` / `UNTARGETABLE` sidestep shimmer and afterimage on [param side].
func play_evade_step(side: String, evade_kind: String = "evade") -> Dictionary:
	var s: String = _norm_side(side)
	var ev_k: String = evade_kind.strip_edges().to_lower()
	if ev_k == "":
		ev_k = "evade"
	if _suppressed:
		return {"played": false, "kind": "evade", "evade_kind": ev_k, "side": s, "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var step_col: Color = (
		Color("#8BE6D8")
		if ev_k == "decoy"
		else (Color("#C5B4F0") if ev_k == "untargetable" else (palette_color_for("wind") if _colourblind else Color("#B4E2F0")))
	)
	var core_col: Color = _COLOR_IVORY
	var center: Vector2 = _portrait_local_center(s)
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var dir_back: float = -1.0 if s == "A" else 1.0
	var dur_ms: int = _scale_beat_ms(340)
	var beats_cnt: int = 0

	_spawn_ink_ring(
		center,
		center + Vector2(dir_back * 18.0, -4.0),
		step_col,
		core_col,
		176.0 * scale_r,
		1.8,
		0.056,
		0.0,
		dur_ms,
		0.42 if reduced else 0.78
	)
	beats_cnt += 1
	if not reduced:
		var puffs: int = 5 if ev_k == "decoy" else 3
		beats_cnt += _spawn_prop_radial_burst(
			PROP_TEX_MIST_PUFF,
			"evade_" + ev_k,
			puffs,
			center,
			Vector2(dir_back * 0.45, -0.20),
			step_col,
			core_col,
			0.0,
			dur_ms,
			scale_r,
			0.34,
			22.0,
			38.0,
			45.0,
			105.0,
			-20.0
		)
		_spawn_portrait_afterimage(s, Vector2(dir_back * 20.0, -3.0), step_col)
		if ev_k == "untargetable":
			_trigger_portrait_fade_pulse(s, 0.55, float(dur_ms) / 1000.0)
	return {"played": true, "kind": "evade", "evade_kind": ev_k, "side": s, "beats_scheduled": beats_cnt}


## Plays the `MOVEMENT` stance shift cue: warm crimson-gold forward surge arc for `"pressing"`
## vs calm jade balancing ring for `"composed"`.
func play_movement_shift(side: String, stance_id: String) -> Dictionary:
	var s: String = _norm_side(side)
	var st_low: String = stance_id.strip_edges().to_lower()
	var is_pressing: bool = st_low.contains("press")
	if _suppressed:
		return {"played": false, "kind": "movement", "stance": "pressing" if is_pressing else "composed", "beats_scheduled": 0, "suppressed": true}
	var reduced: bool = _effective_reduced_motion()
	var p_rect: Rect2 = _portrait_local_rect(s)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var dir_fwd: float = 1.0 if s == "A" else -1.0
	var beats_cnt: int = 0

	if is_pressing:
		var press_col: Color = palette_color_for("fire") if _colourblind else Color("#DF5A38")
		var gold_col: Color = Color("#F0E442") if _colourblind else _COLOR_BRASS_INNER
		var arc_pts := PackedVector2Array([
			center + Vector2(-dir_fwd * p_rect.size.x * 0.32, p_rect.size.y * 0.34),
			center + Vector2(dir_fwd * p_rect.size.x * 0.62, 0.0),
			center + Vector2(dir_fwd * p_rect.size.x * 0.32, -p_rect.size.y * 0.36),
		])
		_spawn_ink_ribbon(arc_pts, press_col, gold_col, 14.0 * scale_r, 0.0, _scale_beat_ms(340), 0.24, 0.55 if reduced else 0.90, 0.58)
		beats_cnt += 1
		_trigger_portrait_hero_glow(s, press_col.lerp(gold_col, 0.35), 0.54, 0.82)
		if not reduced:
			_trigger_portrait_lunge(s, dir_fwd * 14.0, -dir_fwd * 3.0, _scale_beat_ms(260), 0, 1.03)
			_spawn_portrait_afterimage(s, Vector2(dir_fwd * 16.0, 0.0), press_col)
	else:
		var jade_col: Color = palette_color_for("heal") if _colourblind else Color("#5EC99A")
		var core_col: Color = _COLOR_IVORY
		_spawn_ink_ring(center, center, jade_col, core_col, 206.0 * scale_r, 2.0, 0.056, 0.0, _scale_beat_ms(440), 0.48 if reduced else 0.84)
		beats_cnt += 1
		if not reduced:
			var calm_motes: Array[Dictionary] = _build_element_motes(center, "wood", jade_col, 8, dir_fwd, true)
			_spawn_mote_burst(calm_motes, "petal", jade_col, core_col, 0.0, _scale_beat_ms(460), 0.80, "vfx_stage")
			beats_cnt += 1
		_trigger_portrait_hero_glow(s, jade_col, 0.54, 0.66)
	return {"played": true, "kind": "movement", "side": s, "stance": "pressing" if is_pressing else "composed", "beats_scheduled": beats_cnt}


## Plays a soft emerald/jade rising-mote heal wash on [param side] (throttled ~0.45 s so HoTs stay
## smooth). When `amount / max_hp >= 0.12`, also plays a crisp 4x4 spring/lotus heal flipbook pulse.
func play_heal_wash(side: String, amount: float, max_hp: float) -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed or amount <= 0.0:
		return {"played": false, "kind": "heal", "side": s, "beats_scheduled": 0, "throttled": false}
	var last_t: float = float(_heal_wash_last_sec.get(s, -10.0))
	if _visual_clock_sec - last_t < 0.45:
		return {"played": false, "kind": "heal", "side": s, "beats_scheduled": 0, "throttled": true}
	_heal_wash_last_sec[s] = _visual_clock_sec
	var reduced: bool = _effective_reduced_motion()
	var heal_col: Color = palette_color_for("heal") if _colourblind else Color("#5EE37B")
	var core_col: Color = heal_col.lerp(_COLOR_IVORY, 0.64)
	var p_rect: Rect2 = _portrait_local_rect(s)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var ratio: float = amount / maxf(1.0, max_hp)
	var beats_cnt: int = 0
	var used_fb: bool = false

	# Soft rising emerald-jade motes around portrait.
	var motes: Array[Dictionary] = []
	var seed_v: int = _next_seed()
	var cnt: int = 6 if reduced else 12
	for i in cnt:
		var u: float = (float(i) + 0.5) / float(cnt)
		var px: float = p_rect.position.x + p_rect.size.x * lerpf(0.08, 0.92, u)
		var py: float = p_rect.position.y + p_rect.size.y * lerpf(0.65, 0.98, _hash01(seed_v + i * 5))
		motes.append({
			"pos": Vector2(px, py),
			"vel": Vector2((_hash01(seed_v + i * 7) - 0.5) * 18.0, -lerpf(42.0, 96.0, _hash01(seed_v + i * 11))),
			"grav": -12.0,
			"size": 2.4 + 2.2 * _hash01(seed_v + i * 13),
			"phase": float(i) * 0.9,
			"sway": 8.0,
			"alpha": 0.88,
			"col": heal_col if i % 3 != 0 else core_col,
		})
	_spawn_mote_burst(motes, "petal", heal_col, core_col, 0.0, _scale_beat_ms(520), 0.78 if reduced else 0.90, "vfx_stage")
	beats_cnt += 1
	_trigger_portrait_hero_glow(s, heal_col, 0.56, 0.62)

	if ratio >= 0.12:
		var fb_path: String = FLIPBOOK_HEAL_SPRING if (_next_seed() % 2 == 0) else FLIPBOOK_HEAL_LOTUS
		var fb_res: Dictionary = _spawn_flipbook_beat({
			"path": fb_path,
			"cols": 4,
			"rows": 4,
			"duration_ms": 620,
			"size_px": 250.0 * scale_r,
			"max_size_px": 340.0,
			"behind_portrait": false,
			"keep_natural_color": not _colourblind,
			"anchor_pos": center,
			"node_name": "VfxHealWashFlipbook",
			"opacity": 0.58 if reduced else 0.88,
			"additive": true,
		}, s, 1, heal_col, 0.0, 0.0)
		if bool(fb_res.get("ok", false)):
			used_fb = true
			beats_cnt += 1
	return {"played": true, "kind": "heal", "side": s, "ratio": ratio, "flipbook": used_fb, "beats_scheduled": beats_cnt}


## Plays an elixir shimmer burst on [param side] when a Combat Belt Pill triggers mid-fight (W2-05).
## Renders luminous jade-gold rising motes, an expanding shimmer ring, and a warm portrait rim glow.
func play_elixir_shimmer(side: String, pill_id: String = "") -> Dictionary:
	var s: String = _norm_side(side)
	if _suppressed:
		return {"played": false, "kind": "elixir", "side": s, "pill_id": pill_id, "beats_scheduled": 0}
	var reduced: bool = _effective_reduced_motion()
	var elixir_col: Color = palette_color_for("heal") if _colourblind else Color("#6FE6A6")
	var core_col: Color = Color("#F5E2A8") if not _colourblind else elixir_col.lerp(_COLOR_IVORY, 0.70)
	var p_rect: Rect2 = _portrait_local_rect(s)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var beats_cnt: int = 0

	var motes: Array[Dictionary] = []
	var seed_v: int = _next_seed()
	var cnt: int = 6 if reduced else 14
	for i in cnt:
		var u: float = (float(i) + 0.5) / float(cnt)
		var px: float = p_rect.position.x + p_rect.size.x * lerpf(0.06, 0.94, u)
		var py: float = p_rect.position.y + p_rect.size.y * lerpf(0.45, 0.96, _hash01(seed_v + i * 5))
		motes.append({
			"pos": Vector2(px, py),
			"vel": Vector2((_hash01(seed_v + i * 7) - 0.5) * 28.0, -lerpf(48.0, 112.0, _hash01(seed_v + i * 11))),
			"grav": -14.0,
			"size": 2.6 + 2.4 * _hash01(seed_v + i * 13),
			"phase": float(i) * 0.85,
			"sway": 10.0,
			"alpha": 0.92,
			"col": core_col if (i % 3 == 0) else elixir_col,
		})
	_spawn_mote_burst(motes, "petal", elixir_col, core_col, 0.0, _scale_beat_ms(560), 0.80 if reduced else 0.94, "vfx_stage")
	beats_cnt += 1
	var ring_ms: int = _scale_beat_ms(440)
	_spawn_ink_ring(center, center, elixir_col, core_col, 108.0 * scale_r, 1.0, 0.060, 0.0, ring_ms, 0.52 if reduced else 0.82)
	beats_cnt += 1
	_trigger_portrait_hero_glow(s, elixir_col, 0.65, 0.74)
	return {"played": true, "kind": "elixir", "side": s, "pill_id": pill_id, "beats_scheduled": beats_cnt}


## Resolves weapon-aware basic-attack choreography (`"staff"`, `"sword"`, `"saber"`, `"palm"`) from [param meta]
## (`weapon_class`, `weapon_kind`, `weapon`, `weapon_tags`, `tags`), falling back to `fallback_step % 3`
## (`sword` / `saber` / `palm`) only when no weapon hint is present (W2-18).
static func resolve_basic_choreography(meta: Dictionary, fallback_step: int = 0) -> String:
	var tokens: Array[String] = []
	for k in ["weapon_class", "weapon_kind", "weapon"]:
		var raw_v: Variant = meta.get(k, null)
		if raw_v is String and str(raw_v).strip_edges() != "":
			tokens.append(str(raw_v).strip_edges().to_lower())
		elif raw_v is Dictionary:
			var wd: Dictionary = raw_v as Dictionary
			for wk in ["weapon_class", "kind", "class", "id", "name"]:
				var wv: String = str(wd.get(wk, "")).strip_edges().to_lower()
				if wv != "":
					tokens.append(wv)
			for wt in Array(wd.get("tags", [])):
				var wts: String = str(wt).strip_edges().to_lower()
				if wts != "":
					tokens.append(wts)
	for tk in ["weapon_tags", "tags"]:
		var raw_t: Variant = meta.get(tk, null)
		if raw_t is Array:
			for it in raw_t as Array:
				var ts: String = str(it).strip_edges().to_lower()
				if ts != "":
					tokens.append(ts)
		elif raw_t is String and str(raw_t).strip_edges() != "":
			tokens.append(str(raw_t).strip_edges().to_lower())
	var hay: String = " ".join(tokens)
	if hay != "":
		for kw in ["staff", "polearm", "spear", "halberd", "lance", "quarterstaff", "pike", "rod", "thuong", "con"]:
			if _contains_word_token(hay, kw):
				return "staff"
		for kw in ["saber", "sabre", "cleaver", "broadblade", "axe", "dao"]:
			if _contains_word_token(hay, kw):
				return "saber"
		for kw in ["sword", "blade", "rapier", "dagger", "kiem"]:
			if _contains_word_token(hay, kw):
				return "sword"
		for kw in ["unarmed", "palm", "fist", "claw", "hand", "chuong", "quyen"]:
			if _contains_word_token(hay, kw):
				return "palm"
	var cycle: Array[String] = ["sword", "saber", "palm"]
	return cycle[posmod(fallback_step, 3)]


static func _contains_word_token(hay: String, token: String) -> bool:
	var norm: String = hay.replace("-", " ").replace("_", " ").replace("/", " ").replace(":", " ")
	for part in norm.split(" ", false):
		if part == token:
			return true
	return false


static func _meta_has_weapon_hint(meta: Dictionary) -> bool:
	for k in ["weapon_class", "weapon_kind", "weapon", "weapon_tags"]:
		var v: Variant = meta.get(k, null)
		if v is String and str(v).strip_edges() != "":
			return true
		if v is Array and not (v as Array).is_empty():
			return true
		if v is Dictionary and not (v as Dictionary).is_empty():
			return true
	return false


## Sets the matchup-reactive Duel Scroll arena weather (`"snow"`, `"rain"`, `"embers"`,
## `"sword_motes"`, `"mist"`, or `"none"` to disable). Strictly disabled under `reduced_motion`.
func set_arena_weather(weather_kind: String, tint: Color = Color.TRANSPARENT) -> void:
	var norm: String = weather_kind.strip_edges().to_lower()
	if not (norm in ["snow", "rain", "embers", "sword_motes", "mist"]):
		norm = "none"
	_arena_weather_kind = norm
	_arena_weather_tint = tint
	if is_instance_valid(_arena_weather_canvas):
		_arena_weather_canvas.weather_kind = norm
		_arena_weather_canvas.custom_tint = tint
	_sync_arena_weather_visibility()


## Returns the currently configured Duel Scroll arena weather kind (`"none"` when disabled).
func active_arena_weather() -> String:
	return _arena_weather_kind


## Returns true while a floating Phù Bảo channel seal is hovering in front of [param side]'s portrait.
func has_active_pb_seal(side: String) -> bool:
	var s: String = _norm_side(side)
	if not _pb_channel_seals.has(s):
		return false
	var rec: Dictionary = _pb_channel_seals[s] as Dictionary
	return is_instance_valid(rec.get("node"))


## Resets transient stage VFX, floating Phù Bảo channel seals, portrait offsets, and status auras.
func reset_stage() -> void:
	clear_transient()


## Plays the dramatic KO Finishing Climax on live playback end: a 180 ms finishing hit-stop
## (skipped under reduced_motion or 4x speed), defeated portrait lacquer ink-shatter particle
## burst + darkened defeat vignette on [param loser_side], and a golden Dao-seal triumph flare
## on [param winner_side].
func play_ko_climax(loser_side: String, winner_side: String) -> void:
	if _suppressed:
		return
	var l_side: String = _norm_side(loser_side, "B")
	var w_side: String = _norm_side(winner_side, "B" if l_side == "A" else "A")
	var reduced: bool = _effective_reduced_motion()
	_side_ko[l_side] = true
	_clear_idle_breath_on_side(l_side)
	sync_status_auras(l_side, [])
	_clear_pb_channel_seal(l_side)

	# 1. 180 ms dramatic finishing hit-stop + micro-shake (skipped under reduced_motion or 4x).
	if not reduced and _speed < 3.5:
		_hit_stop_remaining = maxf(_hit_stop_remaining, 0.18)
		_trigger_shake(6.8, 0.34)
		_trigger_impact_flash(75, 0.36)

	# 2. Defeated portrait lacquer ink-shatter particle burst + darkened defeat vignette.
	var l_rect: Rect2 = _portrait_local_rect(l_side)
	var l_center: Vector2 = l_rect.get_center()
	var l_scale: float = clampf(_portrait_scale_ratio(l_side), 0.72, 1.25)
	var crimson_ink: Color = palette_color_for("blood") if _colourblind else Color("#B83227")
	var gold_edge: Color = _COLOR_BRASS_INNER
	var lacquer_ink: Color = Color("#160D09")

	# Cinema focus zoom onto the defeated cultivator + 4x4 Heaven-Shatter KO finisher flipbook
	# (under reduced_motion, skip the 4x4 flipbook to prevent frame-strobe and use a calm static flash/fade).
	trigger_camera_focus(l_center, 1.07, 0.45, 0.65)
	if not reduced:
		_spawn_flipbook_beat({
			"path": FLIPBOOK_IMP_KO,
			"cols": 4,
			"rows": 4,
			"duration_ms": 840,
			"size_px": 410.0,
			"max_size_px": maxf(340.0, _stage_size().y * 0.94),
			"behind_portrait": false,
			"keep_natural_color": not _colourblind,
			"anchor_pos": l_center,
			"node_name": "VfxKoFinisherFlipbook",
			"opacity": 0.96,
			"additive": true,
		}, l_side, 3, crimson_ink, 0.0, 0.0)
	else:
		_spawn_ko_reduced_motion_flash(l_rect, crimson_ink.lerp(gold_edge, 0.35), _scale_beat_ms(520))

	_spawn_ink_ring(
		l_center,
		l_center,
		crimson_ink,
		gold_edge,
		268.0 * l_scale,
		3.0,
		0.072,
		0.0,
		_scale_beat_ms(620),
		0.54 if reduced else 0.92
	)
	var shatter_motes: Array[Dictionary] = []
	var seed_v: int = _next_seed()
	var shard_cnt: int = 10 if reduced else 24
	for i in shard_cnt:
		var ang: float = (float(i) / float(shard_cnt)) * TAU + (_hash01(seed_v + i * 7) - 0.5) * 0.32
		var dir_v := Vector2(cos(ang), sin(ang))
		var spd: float = (34.0 if reduced else 108.0) + (28.0 if reduced else 118.0) * _hash01(seed_v + i * 13)
		var start_p: Vector2 = l_center + Vector2(
			(_hash01(seed_v + i * 3) - 0.5) * l_rect.size.x * 0.72,
			(_hash01(seed_v + i * 5) - 0.5) * l_rect.size.y * 0.72
		)
		var col_s: Color = lacquer_ink.lerp(crimson_ink, 0.45 if i % 3 == 0 else 0.18)
		if i % 5 == 0:
			col_s = gold_edge
		shatter_motes.append({
			"pos": start_p,
			"vel": dir_v * spd + Vector2(0.0, -32.0),
			"grav": 65.0 if reduced else 185.0,
			"size": 4.2 + 3.6 * _hash01(seed_v + i * 19),
			"rot": ang,
			"spin": (5.5 if i % 2 == 0 else -5.5) * (0.2 if reduced else 1.0),
			"alpha": 0.96,
			"col": col_s,
		})
	_spawn_mote_burst(shatter_motes, "shard", crimson_ink, gold_edge, 0.0, _scale_beat_ms(760), 0.96, "vfx_stage", lacquer_ink)
	_mount_defeat_vignette(l_side)

	# 3. Winner golden Dao-seal triumph flare!
	if w_side != l_side:
		var w_center: Vector2 = _portrait_local_center(w_side)
		var w_scale: float = clampf(_portrait_scale_ratio(w_side), 0.72, 1.25)
		var triumph_gold: Color = _COLOR_BRASS_INNER if not _colourblind else Color("#F0E442")
		var triumph_core: Color = _COLOR_IVORY
		_trigger_portrait_hero_glow(w_side, triumph_gold, 1.40, 1.28)
		if not reduced:
			_trigger_portrait_lift(w_side, 9.5, _scale_beat_ms(560), 1.08)
		_spawn_dao_array(w_center, 260.0 * w_scale, Vector2.ONE, triumph_gold, triumph_core, 0.0, _scale_beat_ms(1080), 1.0, 0.50 if reduced else 0.92, 1, _COLOR_BRASS, 8.0, 0.0, 0.0, 3.0)
		_spawn_ink_ring(w_center, w_center, triumph_gold, triumph_core, 290.0 * w_scale, 2.0, 0.056, 0.06, _scale_beat_ms(680), 0.46 if reduced else 0.88)
		_spawn_rising_portrait_props(w_side, PROP_TEX_STAR_SPARK, "ko_triumph_spark", 6 if reduced else 12, triumph_gold, triumph_core, 0.04, _scale_beat_ms(840), 18.0, 30.0, 0.96)


func _spawn_ko_reduced_motion_flash(target_rect: Rect2, tint: Color, dur_ms: int) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var dur_sec: float = float(clamped_ms) / 1000.0
	var pad_rect: Rect2 = target_rect.grow(14.0)
	var rect := ColorRect.new()
	rect.name = "VfxKoReducedMotionFlash"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.position = pad_rect.position
	rect.size = pad_rect.size
	rect.color = Color(tint.r, tint.g, tint.b, 1.0)
	rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	stage.add_child(rect)
	var entry: Dictionary = {
		"type": "ko_static_flash",
		"node": rect,
		"peak_alpha": 0.36,
		"delay": 0.0,
		"elapsed": 0.0,
		"duration": dur_sec,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


## Immediately cancels and frees all active transient VFX nodes, Domain washes, ribbons,
## cut-ins, qi threads, portrait lunge/recoil/tilt offsets, hit-stop timers, and Duel Scroll
## micro-shake offsets. Persistent Ward barrier state remains intact for scrub safety.
func clear_transient() -> void:
	_pending_impacts.clear()
	_free_entry_nodes(_active_beats)
	_active_beats.clear()
	_free_entry_nodes(_active_props)
	_active_props.clear()
	_free_entry_nodes(_active_gpu_emitters)
	_active_gpu_emitters.clear()
	_free_entry_nodes(_active_domains)
	_active_domains.clear()
	_free_entry_nodes(_active_ribbons)
	_active_ribbons.clear()
	_free_entry_nodes(_active_cutins)
	_active_cutins.clear()
	_free_entry_nodes(_active_sparks)
	_active_sparks.clear()
	_clear_stance_nodes()
	_clear_persistent_effects()
	_clear_buff_qi_mists()
	_clear_defeat_vignettes()
	_clear_pb_channel_seals()
	_clear_portrait_fade_pulses()
	_status_pulse_last_ms.clear()
	_heal_wash_last_sec = {"A": -10.0, "B": -10.0}
	for s_au in ["A", "B"]:
		_status_aura_keys[s_au] = []
		_refresh_status_auras_visual(s_au)
	_mid_stage_crossings = {"A": {}, "B": {}}
	_pending_clashes.clear()
	_last_clash_sec = -10.0
	_ward_absorb_last_sec = {"A": -10.0, "B": -10.0}
	_active_proj_ctx.clear()
	for side_tb in _trib_boss_themes:
		if _trib_boss_themes[side_tb] is Dictionary:
			(_trib_boss_themes[side_tb] as Dictionary)["cast_counter"] = 0

	_portrait_motions.clear()
	_side_ko = {"A": false, "B": false}
	_reset_portrait_positions()
	_reset_portrait_juice()

	_hit_stop_remaining = 0.0
	_reset_shake()
	reset_camera_focus()
	_clear_spotlight_dim()
	_clear_impact_flash()

	for side in ["A", "B"]:
		var st: Dictionary = _ward_states[side]
		st["absorb_pulse"] = 0.0
		st["ripple_progress"] = 1.0
		st["ripple_strength"] = 0.0
		st["ripple_elapsed"] = 0.0
		st["squish_elapsed"] = 0.0
		st["squish_duration"] = 0.0
		st["shatter_active"] = false
		st["shatter_elapsed"] = 0.0
		for raw_ls in _ensure_ward_stack_slots(side):
			if raw_ls is Dictionary:
				var ls: Dictionary = raw_ls as Dictionary
				ls["absorb_pulse"] = 0.0
				ls["ripple_progress"] = 1.0
				ls["ripple_strength"] = 0.0
				ls["ripple_elapsed"] = 0.0
				ls["squish_elapsed"] = 0.0
				ls["squish_duration"] = 0.0
				ls["shatter_active"] = false
				ls["shatter_elapsed"] = 0.0
		_refresh_ward_visual(side)
		if _buff_mist_states.has(side):
			var bm: Dictionary = _buff_mist_states[side]
			bm["ignite_boost"] = 0.0
			if not bool(bm.get("active", false)):
				bm["cur_opacity"] = 0.0
				bm["cur_intensity"] = 0.0
		if _charge_anticipation.has(side):
			var ca: Dictionary = _charge_anticipation[side]
			ca["active"] = false
			ca["ratio"] = 0.0
			ca["art_id"] = ""
			ca["wisp_accum"] = 0.0
		_refresh_portrait_rim_baseline(side)


## Advances all active VFX timelines, Domain washes, ribbons, cut-ins, portrait physics/juice,
## hit-stop, micro-shake decay, and persistent Ward perimeter flow by [param delta] seconds.
## Directly callable in headless unit tests for deterministic stepping.
func step_visuals(delta: float) -> void:
	if delta <= 0.0:
		return
	var dt_ms: int = maxi(1, int(round(delta * 1000.0)))
	_flash_clock_ms += dt_ms
	_visual_clock_sec += delta
	_prune_flash_window(_flash_clock_ms)

	# Step synchronized impact triggers FIRST so hit-stop, shake, recoil, hit-flash,
	# and additive radiance bloom fire on the exact frame the strike connects.
	var had_hs: bool = _hit_stop_remaining > 0.0
	var had_shake: bool = _shake_remaining > 0.0
	var had_dim: bool = _spotlight_duration > 0.0
	var had_flash: bool = _impact_flash_duration > 0.0
	var imp_res: Dictionary = _step_pending_impacts(delta)
	var fresh_impact: bool = bool(imp_res.get("triggered", false))
	var post_impact_dt: float = float(imp_res.get("post_dt", 0.0))

	# Decay hit-stop; only the post-impact hit-stop slice slows strike motion so large test steps stay accurate.
	var motion_dt: float = delta
	if _hit_stop_remaining > 0.0:
		var hs_avail: float = delta if had_hs else (post_impact_dt if fresh_impact else delta)
		var hs_used: float = minf(_hit_stop_remaining, hs_avail)
		_hit_stop_remaining = maxf(0.0, _hit_stop_remaining - hs_used)
		motion_dt = hs_used * 0.08 + (delta - hs_used)

	var shake_dt: float = delta if had_shake else (post_impact_dt if fresh_impact else delta)
	var dim_dt: float = delta if had_dim else (post_impact_dt if fresh_impact else delta)
	var flash_dt: float = delta if had_flash else (post_impact_dt if fresh_impact else delta)
	_step_shake(shake_dt)
	_step_camera_focus(delta)
	_step_stage_overlays(dim_dt, flash_dt)
	_step_wards(delta)
	_step_stances(delta)
	_step_persistent_effects(delta)
	_step_status_auras(delta)
	_step_pb_channel_seals(delta)
	_step_buff_qi_mists(delta)
	_step_trib_vortex_halos(delta)
	_step_charge_anticipation(delta)
	_update_ambient_motes(delta)
	_update_arena_weather(delta)
	_step_portrait_motions(motion_dt)
	_step_portrait_fade_pulses(delta)
	_step_portrait_juice(delta)
	_step_domains(delta)
	_step_ribbons(delta)
	_step_cutins(delta)
	_step_sparks(motion_dt)
	_step_beats(motion_dt)
	_step_props(motion_dt)
	_step_gpu_emitters(delta)


## Returns the total number of currently active transient visual beats (ink strokes, rings,
## painted props, GPU particle bursts, fissure/blade shaders, flipbooks, mote bursts,
## domain washes, calligraphy ribbons, cut-in strips, and qi threads).
func active_beat_count() -> int:
	return (
		_active_beats.size()
		+ _active_props.size()
		+ _active_gpu_emitters.size()
		+ _active_domains.size()
		+ _active_ribbons.size()
		+ _active_cutins.size()
		+ _active_sparks.size()
	)


## Returns the number of currently active Prototype A painted prop nodes.
func active_prop_count() -> int:
	return _active_props.size()


## Returns the number of currently active traveling procedural elemental projectile beats.
func active_projectile_count() -> int:
	var n: int = 0
	for beat in _active_beats:
		if str(beat.get("type", "")) == "energy_bolt":
			n += 1
	return n


## Returns the number of currently active sustained procedural Qi-Beam beats.
func active_beam_count() -> int:
	var n: int = 0
	for beat in _active_beats:
		if str(beat.get("type", "")) == "qi_beam":
			n += 1
	return n


## Returns the number of currently active 4x4 animated Flipbook beats.
func active_flipbook_count() -> int:
	var n: int = 0
	for beat in _active_beats:
		if str(beat.get("type", "")) == "flipbook":
			n += 1
	return n


## Returns the number of currently active Spinning Daoist Casting Array beats.
func active_dao_array_count() -> int:
	var n: int = 0
	for beat in _active_beats:
		if str(beat.get("type", "")) == "dao_array":
			n += 1
	return n


## Returns true while the Stage Twilight Spotlight Dim overlay is mounted and active.
func is_spotlight_dim_active() -> bool:
	return is_instance_valid(_spotlight_dim) and _spotlight_duration > 0.0


## Returns true while the brief Tier-3 sumi-gold anime impact-frame flash is active.
func is_impact_flash_active() -> bool:
	return is_instance_valid(_impact_flash) and _impact_flash_duration > 0.0


## Plays a Prototype B WebP flipbook sprite-sheet ([param cols] x [param rows]) live on VfxStage
## using `vfx_flipbook.gdshader` with smooth inter-frame crossfade, luminance black-keying, and
## soft elliptical edge feathering. Returns true if the texture loaded and was scheduled.
func play_flipbook_test(
	webp_path: String,
	cols: int = 4,
	rows: int = 4,
	side: String = "A",
	target_side: String = "B",
	duration_ms: int = 900
) -> bool:
	if _suppressed:
		return false
	var tex: Texture2D = _load_external_texture(webp_path)
	if tex == null:
		return false
	var c_side: String = _norm_side(side)
	var t_side: String = _norm_side(target_side, "B" if c_side == "A" else "A")
	var c_cols: int = maxi(1, cols)
	var c_rows: int = maxi(1, rows)
	var clamped_ms: int = _scale_beat_ms(maxi(MIN_BEAT_MS, duration_ms))
	var target_pt: Vector2 = _portrait_hit_center(t_side)
	var origin_pt: Vector2 = _portrait_facing_edge(c_side)
	var center_pt: Vector2 = target_pt.lerp(origin_pt, 0.22)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: TextureRect = null
	var mat: ShaderMaterial = null
	var sz: float = 240.0

	if stage != null:
		rect = TextureRect.new()
		rect.name = "VfxFlipbookTest"
		rect.texture = tex
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = Vector2(sz, sz)
		rect.pivot_offset = Vector2(sz * 0.5, sz * 0.5)
		rect.position = center_pt - Vector2(sz * 0.5, sz * 0.5)
		rect.z_index = 1
		mat = ShaderMaterial.new()
		mat.shader = SHADER_FLIPBOOK
		mat.set_shader_parameter("cols", c_cols)
		mat.set_shader_parameter("rows", c_rows)
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("black_key", 1.0)
		mat.set_shader_parameter("edge_vignette", 1.0)
		mat.set_shader_parameter("tint_color", Color.WHITE)
		mat.set_shader_parameter("opacity", 0.96)
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "flipbook",
		"node": rect,
		"mat": mat,
		"delay": 0.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)
	return true


## Returns true while a Tier-3 Domain Takeover backdrop wash is active on DomainBackdropLayer.
func is_domain_active() -> bool:
	return not _active_domains.is_empty()


## Returns the remaining hit-stop time in seconds (always 0.0 under reduced_motion or 4x).
func current_hit_stop_remaining() -> float:
	return _hit_stop_remaining


## Returns the current Duel-Scroll-only micro-shake offset in pixels (always Vector2.ZERO under
## reduced_motion, 4x, or after clear_transient()).
func current_shake_offset() -> Vector2:
	return _shake_offset


## Returns true when the most recent flash request was downgraded to a steady rim highlight
## due to reduced_motion or exceeding the <= 3 flashes/s photosensitivity budget.
func last_flash_downgraded() -> bool:
	return _last_flash_downgraded


## Resolves the Song-Ming mineral-pigment Palette v2 color for [param element] (accepts both
## Vietnamese/Hán-Việt keys like "hoa"/"loi"/"bang" and English keys like "fire"/"thunder"/"ice"/"phys"),
## respecting the active Okabe-Ito colourblind remap when enabled.
func palette_color_for(element: String) -> Color:
	var key: String = element.strip_edges().to_lower()
	var table: Dictionary = _PALETTE_CB if _colourblind else _PALETTE_NORMAL
	if table.has(key):
		return table[key] as Color
	return Color("#F2E6D0") if _colourblind else Color("#D2C5AC")


## Resolves the active 3-stop combat palette for [param art_id] (respecting real painted icon
## pigments `icon_primary_hex`, `icon_highlight_hex`, `icon_shadow_hex` in normal mode, with
## clean element fallback for `basic_attack` / `tribulation_strike` / synthetic meta, and strict
## Okabe-Ito `_PALETTE_CB` override when colourblind mode is enabled).
func resolved_art_palette(art_id: String, meta: Dictionary = {}) -> Dictionary:
	var recipe: Dictionary = _lookup_art_recipe(art_id, meta)
	return _resolve_recipe_palette(recipe, meta)


## Returns a read-only snapshot of the current persistent Ward barrier state for [param side].
func ward_state(side: String) -> Dictionary:
	var s: String = _norm_side(side)
	return (_ward_states.get(s, {}) as Dictionary).duplicate()


## Returns the ordered array (inner-to-outer) of currently active stacked ward dictionaries on [param side].
func ward_stack(side: String) -> Array[Dictionary]:
	var s: String = _norm_side(side)
	var out: Array[Dictionary] = []
	for raw_ls in _ensure_ward_stack_slots(s):
		if raw_ls is Dictionary and bool((raw_ls as Dictionary).get("active", false)):
			out.append((raw_ls as Dictionary).duplicate())
	return out


## Returns the number of currently active simultaneous concentric ward barriers on [param side].
func active_ward_count(side: String) -> int:
	var s: String = _norm_side(side)
	var cnt: int = 0
	for raw_ls in _ensure_ward_stack_slots(s):
		if raw_ls is Dictionary and bool((raw_ls as Dictionary).get("active", false)):
			cnt += 1
	return cnt


## Registers the clipped Duel Scroll stage layer [Control] nodes scaled together by [method trigger_camera_focus].
func set_camera_targets(targets: Array) -> void:
	reset_camera_focus()
	for old_t in _camera_targets:
		if is_instance_valid(old_t):
			old_t.offset_transform_position = Vector2.ZERO
			old_t.offset_transform_enabled = false
	_camera_targets.clear()
	for raw_t in targets:
		if raw_t is Control and is_instance_valid(raw_t):
			_camera_targets.append(raw_t as Control)


## Triggers a smooth, clipped Duel Scroll camera focus zoom onto [param stage_focus_pt]
## (stage-local coordinates), easing in over `0.14 s`, holding for [param hold_sec], and returning
## cleanly to `1.0` over [param return_sec]. Strictly locked at `1.0` when reduced_motion is active
## or playback speed `>= 3.5x`.
func trigger_camera_focus(
	stage_focus_pt: Vector2,
	zoom: float = 1.045,
	hold_sec: float = 0.28,
	return_sec: float = 0.42
) -> void:
	if _suppressed or _effective_reduced_motion() or _speed >= 3.5:
		reset_camera_focus()
		return
	var target_z: float = clampf(zoom, 1.0, 1.12)
	if target_z <= 1.001:
		return
	var stage_sz: Vector2 = _stage_size()
	var clamped_pt := Vector2(
		clampf(stage_focus_pt.x, stage_sz.x * 0.12, stage_sz.x * 0.88),
		clampf(stage_focus_pt.y, stage_sz.y * 0.15, stage_sz.y * 0.85)
	)
	if _cam_active and _cam_target_zoom > target_z:
		return
	_cam_active = true
	_cam_focus_pt = clamped_pt
	_cam_target_zoom = target_z
	_cam_in_sec = 0.14
	_cam_hold_sec = maxf(0.04, hold_sec)
	_cam_return_sec = maxf(0.12, return_sec)
	_cam_elapsed = 0.0
	_apply_camera_zoom_sample()


## Returns the current Duel Scroll camera focus zoom factor (`1.0` at rest).
func current_camera_zoom() -> float:
	return _cam_current_zoom


## Immediately resets any active Duel Scroll camera focus zoom back to `1.0`.
func reset_camera_focus() -> void:
	_cam_active = false
	_cam_target_zoom = 1.0
	_cam_current_zoom = 1.0
	_cam_elapsed = 0.0
	_apply_camera_targets_scale(Vector2.ONE, Vector2.ZERO)


## Plays a mid-stage projectile clash burst at [param pos] with `imp_clash_shockwave.webp` 4x4
## flipbook, opposing ink rings, sparks, optional Tier-3 focus zoom, and emits
## [signal mid_stage_clash_triggered].
func play_clash(pos: Vector2, col_a: Color, col_b: Color, is_tier3: bool = false) -> void:
	_play_mid_stage_clash(pos, col_a, col_b, is_tier3)


## Returns the behind-portrait rig host Control (`BackRigHost_A` / `BackRigHost_B`) mounted inside
## `PortraitStageA/B` (or `vfx_stage` fallback when `portrait_stage_a/b` was not supplied).
func back_rig_host(side: String) -> Control:
	var s: String = _norm_side(side)
	if _back_rig_hosts.has(s):
		var h: Control = (_back_rig_hosts[s] as Dictionary).get("node") as Control
		if is_instance_valid(h):
			return h
	return _anchor_control("vfx_stage")


## Resolves which of the 4 creative 4x4 bottom-of-portrait Heal Flipbooks to play for a
## `self_heal` art based on its [param art_id], [param element], and [param archetype].
static func resolve_heal_flipbook_path(
	art_id: String,
	element: String = "",
	archetype: String = ""
) -> String:
	var aid_l: String = art_id.strip_edges().to_lower()
	var el: String = element.strip_edges().to_lower()
	var arch_l: String = archetype.strip_edges().to_lower()

	# 1. Soul / Metal / Wind / Starlight / Acoustic / Moon-Lantern heals
	if (
		aid_l.contains("voice")
		or aid_l.contains("song")
		or aid_l.contains("bell")
		or aid_l.contains("lantern")
		or aid_l.contains("lamp")
		or aid_l.contains("star")
		or aid_l.contains("moon")
		or aid_l.contains("echo")
		or aid_l.contains("verse")
		or aid_l.contains("eclipse")
		or aid_l.contains("re-temper")
		or aid_l.contains("returning-light")
		or arch_l in [
			"guqin_acoustic_ripples",
			"bell_shockwave_toll",
			"soul_lantern_drain",
			"starlight_constellation_drop",
			"gale_vortex",
			"eclipse_shadow_tear",
			"mirror_reflect_prism",
		]
	):
		return FLIPBOOK_HEAL_LANTERN

	# 2. Explicit Furnace / Kiln / Bedrock / Iron / Marrow / Hearth heals
	if (
		aid_l.contains("furnace")
		or aid_l.contains("kiln")
		or aid_l.contains("bedrock")
		or aid_l.contains("iron")
		or aid_l.contains("marrow")
		or aid_l.contains("hearth")
		or aid_l.contains("broth")
		or aid_l.contains("ash")
		or aid_l.contains("warm")
	):
		return FLIPBOOK_HEAL_FURNACE

	# 3. Water / Ice / Dew / Rain / Lake / Brook / Tide / Spirit-Spring heals
	if (
		aid_l.contains("bend-not-break")
		or aid_l.contains("brook")
		or aid_l.contains("tide")
		or aid_l.contains("rain")
		or aid_l.contains("dew")
		or aid_l.contains("lake")
		or aid_l.contains("pool")
		or aid_l.contains("cistern")
		or aid_l.contains("wave")
		or aid_l.contains("well-mouth")
		or el in ["water", "thuy", "ice", "cold", "bang"]
	):
		return FLIPBOOK_HEAL_SPRING

	# 4. Explicit Wood / Lotus / Spring / Herb / Banyan / Leaf / Root heals
	if (
		aid_l.contains("lotus")
		or aid_l.contains("apricot")
		or aid_l.contains("banyan")
		or aid_l.contains("herb")
		or aid_l.contains("leaf")
		or aid_l.contains("root")
		or aid_l.contains("pine")
		or aid_l.contains("moss")
		or aid_l.contains("seedling")
		or aid_l.contains("sap")
		or aid_l.contains("spring")
	):
		return FLIPBOOK_HEAL_LOTUS

	# 5. Remaining Fire / Earth / Phys / Breath heals
	if aid_l.contains("breath") or el in ["fire", "hoa", "earth", "tho", "phys", "physical"]:
		return FLIPBOOK_HEAL_FURNACE

	# 6. Remaining Soul / Metal / Wind / Chaos / Light / Dark / Thunder heals
	if el in ["soul", "metal", "kim", "wind", "phong", "chaos", "hon_don", "dark", "am", "light", "quang", "thunder", "lightning", "loi"]:
		return FLIPBOOK_HEAL_LANTERN

	# 7. Wood / Lotus fallback
	return FLIPBOOK_HEAL_LOTUS


## Activates, updates, or clears the persistent Portrait-Frame-Native Bottom-Edge Elemental
## Stance Bed (`StanceBed_<side>`) + subtle frame-corner emblems (`StanceCornerL/R_<side>`)
## along the bottom rim of [param side]'s portrait (0% face overlap, zero behind-portrait circles,
## 100% stackable with Buff, Ward, Burn, Frost, Bind & Curse). Cleaned up on [method clear_transient].
func sync_stance_state(
	side: String,
	active: bool,
	tint: Color = Color.WHITE,
	core_col: Color = Color.WHITE,
	element: String = ""
) -> void:
	var s: String = _norm_side(side)
	if not active or _suppressed:
		if _stance_nodes.has(s):
			_free_stance_entry(_stance_nodes[s] as Dictionary)
			_stance_nodes.erase(s)
		_prune_persistent_motes(s, "stance")
		return

	var base_tint: Color = palette_color_for(element) if (_colourblind and element != "") else tint
	if base_tint == Color.WHITE and element != "":
		base_tint = palette_color_for(element)
	if base_tint == Color.WHITE:
		base_tint = _COLOR_BRASS
	var eff_core: Color = (
		base_tint.lerp(_COLOR_IVORY, 0.74)
		if (_colourblind or core_col == Color.WHITE)
		else core_col
	)
	var eff_tint: Color = _stance_bed_tint(element, base_tint)
	var prop_path: String = _element_prop_for_stance(element)

	if _stance_nodes.has(s):
		var rec_old: Dictionary = _stance_nodes[s]
		var old_bed: TextureRect = rec_old.get("bed_node") as TextureRect
		if is_instance_valid(old_bed):
			var prev_elem: String = str(rec_old.get("element", ""))
			var prev_tint: Color = rec_old.get("tint", Color.BLACK) as Color
			var same_stance: bool = (prev_elem == element) and prev_tint.is_equal_approx(tint)
			rec_old["tint"] = tint
			rec_old["core_col"] = core_col
			rec_old["element"] = element
			rec_old["active"] = true
			if not same_stance:
				rec_old["fade_elapsed"] = 0.0
				var new_tex: Texture2D = _load_prop_texture(prop_path)
				if new_tex != null:
					for ck in ["corner_l", "corner_r"]:
						var cnd: TextureRect = rec_old.get(ck) as TextureRect
						if is_instance_valid(cnd):
							cnd.texture = new_tex
			_apply_stance_bed_colors(rec_old, eff_tint, eff_core)
			_layout_stance_rig(s, rec_old)
			return
		_free_stance_entry(rec_old)
		_stance_nodes.erase(s)

	var stage: Control = _anchor_control("vfx_stage")
	var bed_rect: TextureRect = null
	var bed_mat: ShaderMaterial = null
	var corner_l: TextureRect = null
	var corner_l_mat: ShaderMaterial = null
	var corner_r: TextureRect = null
	var corner_r_mat: ShaderMaterial = null

	if stage != null:
		bed_rect = TextureRect.new()
		bed_rect.name = "StanceBed_" + s
		bed_rect.texture = _get_white_texture()
		bed_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bed_rect.stretch_mode = TextureRect.STRETCH_SCALE
		bed_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bed_rect.z_index = 1
		bed_mat = ShaderMaterial.new()
		bed_mat.shader = SHADER_AURA_COLUMN
		bed_mat.set_shader_parameter("mode", 4.0)
		bed_mat.set_shader_parameter("progress", 1.0)
		bed_mat.set_shader_parameter("opacity", 0.90)
		bed_mat.set_shader_parameter("seed", float(_next_seed() % 97) + 1.0)
		bed_mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
		bed_rect.material = bed_mat
		stage.add_child(bed_rect)

		var corner_tex: Texture2D = _load_prop_texture(prop_path)
		if corner_tex != null:
			var bl: Dictionary = _make_xianxia_rig_rect(
				"StanceCornerL_" + s,
				corner_tex,
				eff_tint,
				0.34,
				eff_core,
				0.96,
				eff_core,
				1
			)
			corner_l = bl["node"] as TextureRect
			corner_l_mat = bl["mat"] as ShaderMaterial
			stage.add_child(corner_l)

			var br: Dictionary = _make_xianxia_rig_rect(
				"StanceCornerR_" + s,
				corner_tex,
				eff_tint,
				0.34,
				eff_core,
				0.96,
				eff_core,
				1
			)
			corner_r = br["node"] as TextureRect
			corner_r_mat = br["mat"] as ShaderMaterial
			stage.add_child(corner_r)

	var new_rec: Dictionary = {
		"bed_node": bed_rect,
		"bed_mat": bed_mat,
		"corner_l": corner_l,
		"corner_l_mat": corner_l_mat,
		"corner_r": corner_r,
		"corner_r_mat": corner_r_mat,
		"pulse_phase": 0.0,
		"emit_accum": 0.0,
		"active": true,
		"fade_elapsed": 0.0,
		"tint": tint,
		"core_col": core_col,
		"element": element,
	}
	_stance_nodes[s] = new_rec
	_apply_stance_bed_colors(new_rec, eff_tint, eff_core)
	_layout_stance_rig(s, new_rec)


## Returns true if a persistent Stance Perimeter Aura is currently active on [param side].
func active_stance_side(side: String) -> bool:
	var s: String = _norm_side(side)
	if not _stance_nodes.has(s):
		return false
	return bool((_stance_nodes[s] as Dictionary).get("active", false))


## Deterministically synchronizes scrub-safe persistent lingering portrait visuals for [param side]
## ("A" or "B") from active playback state. Every zone is spatially distinct and 100% stackable;
## keys omitted from [param effects] preserve their current active state so adding one effect never
## clobbers another (pass explicit `0.0` / `false` to extinguish):
## - `"buff_strength"` (`0.0..1.0`) + `"buff_element"` (String): behind-portrait Floating Fan of 3..5 Spirit Swords (`Kiếm Ý`) fanned unmistakably above/outside the upper brass corners
## - `"regen"` (`0.0..1.0` or bool, alias `"hot"`) + optional `"regen_tint"` (Color): gentle ascending jade/vitality regeneration sparkles & lotus petals rising along lower portrait flanks (0% face obstruction, 100% stackable)
## - `"burn"` (`0.0..1.0`): 2 persistent flickering cinnabar-gold flame-lick puffs (`BurnFlame_<side>_0/1`) hugging lower-left & lower-right portrait edges (`y = 66%`) + rising ember sparks
## - `"frost"` (`0.0..1.0`): 4 persistent crystalline `ice_shard` corner clusters (`FrostCap_<side>_0..3`) pinned at upper-left & upper-right portrait corners + gentle downward frost specks
## - `"bind"` (`0.0..1.0`): exclusively owns 2 Crossed Black-Iron Spirit Chains (`IronChain_<side>_0/1`) + Cinnabar Seal Lock (`CurseSealLock_<side>`) across lower chest (`y = 76%`), shattering cleanly on release
## - `"curse"` (`0.0..1.0`): exclusively owns persistent dark-violet bottom-corner miasma puffs (`CurseMiasma_<side>_0/1`) + 2 hovering pulsing `soul_wisp` spirit-flames (`CurseWisp_<side>_0/1`) at lower-outer flanks (`y = 84%`) + creeping wisps — fully coexisting with Bind
## - `"stance_active"` (optional bool) + optional `"stance_tint"`, `"stance_core"`, `"stance_element"`: crisp bottom-edge Elemental Stance Ground Bed (`StanceBed_<side>`, shader mode 4.0) + 36x36 frame-corner emblems + slow rising school props
## Setting any flag to `0.0` / `false` immediately extinguishes its lingering nodes and motes with zero leaks.
func sync_persistent_effects(side: String, effects: Dictionary) -> void:
	var s: String = _norm_side(side)
	if not _persistent_effects.has(s):
		_persistent_effects[s] = _make_empty_persistent_state()
	var st: Dictionary = _persistent_effects[s] as Dictionary

	if _suppressed:
		_clear_persistent_side(s)
		if effects.has("stance_active"):
			sync_stance_state(s, false)
		return

	var prev_regen: float = float(st.get("regen", 0.0))
	var prev_burn: float = float(st.get("burn", 0.0))
	var prev_frost: float = float(st.get("frost", 0.0))
	var prev_bind: float = float(st.get("bind", 0.0))
	var prev_curse: float = float(st.get("curse", 0.0))

	var buff_v: float = clampf(float(effects.get("buff_strength", st.get("buff_strength", 0.0))), 0.0, 1.0)
	var buff_el: String = str(effects.get("buff_element", st.get("buff_element", ""))).strip_edges().to_lower()
	var regen_v: float = prev_regen
	if effects.has("regen"):
		var raw_rg: Variant = effects["regen"]
		regen_v = (0.75 if bool(raw_rg) else 0.0) if (raw_rg is bool) else clampf(float(raw_rg), 0.0, 1.0)
	elif effects.has("hot"):
		var raw_ht: Variant = effects["hot"]
		regen_v = (0.75 if bool(raw_ht) else 0.0) if (raw_ht is bool) else clampf(float(raw_ht), 0.0, 1.0)
	var regen_tint: Color = (
		effects["regen_tint"] as Color
		if (effects.has("regen_tint") and effects["regen_tint"] is Color)
		else (st.get("regen_tint", Color("#5EE37B")) as Color)
	)
	var burn_v: float = clampf(float(effects.get("burn", st.get("burn", 0.0))), 0.0, 1.0)
	var frost_v: float = clampf(float(effects.get("frost", st.get("frost", 0.0))), 0.0, 1.0)
	var bind_v: float = clampf(float(effects.get("bind", st.get("bind", 0.0))), 0.0, 1.0)
	var curse_v: float = clampf(float(effects.get("curse", st.get("curse", 0.0))), 0.0, 1.0)
	var silent_sync: bool = bool(effects.get("silent", false))

	st["buff_strength"] = buff_v
	st["buff_element"] = buff_el
	st["regen"] = regen_v
	st["regen_tint"] = regen_tint
	st["burn"] = burn_v
	st["frost"] = frost_v
	st["bind"] = bind_v
	st["curse"] = curse_v

	# Sync optional stance flag only when explicitly supplied so direct sync_stance_state() calls stay intact.
	if effects.has("stance_active"):
		var st_on: bool = bool(effects.get("stance_active", false))
		if st_on:
			var st_el: String = str(effects.get("stance_element", ""))
			var st_tint: Color = effects.get("stance_tint", Color.WHITE) as Color
			var st_core: Color = effects.get("stance_core", Color.WHITE) as Color
			if st_tint == Color.WHITE and st_el != "":
				st_tint = palette_color_for(st_el)
			if st_core == Color.WHITE and st_tint != Color.WHITE:
				st_core = st_tint.lerp(_COLOR_IVORY, 0.72)
			sync_stance_state(s, true, st_tint, st_core, st_el)
		else:
			sync_stance_state(s, false)

	# Mount / update behind-portrait Spirit Sword Fan (`Kiếm Ý`) for buffs.
	_sync_persistent_sword_fan(s, st, buff_v, buff_el)

	# Mount / update continuous every-frame Burn lower-flank flame-licks & Frost upper-corner crystal clusters.
	_sync_persistent_burn_flames(s, st, burn_v)
	_sync_persistent_frost_caps(s, st, frost_v)

	# Bind exclusively owns the crossed Black-Iron Spirit Chains + Cinnabar Hex Seal Lock (shatters cleanly when Bind ends).
	var shatter_on_release: bool = (prev_bind > 0.001) and (bind_v <= 0.001) and (not silent_sync)
	_sync_persistent_chains(s, st, bind_v, shatter_on_release)

	# Curse exclusively owns persistent dark-violet bottom-corner miasma + hovering pulsing soul_wisp flames (coexists with Bind).
	_sync_persistent_curse_aura(s, st, curse_v)

	# Seed 1 immediate painterly mote when regen/burn/frost/curse freshly activates so it reads on frame 0.
	if regen_v > 0.001 and prev_regen <= 0.001:
		_spawn_persistent_mote(s, "regen", regen_v, st)
	if burn_v > 0.001 and prev_burn <= 0.001:
		_spawn_persistent_mote(s, "burn", burn_v, st)
	if frost_v > 0.001 and prev_frost <= 0.001:
		_spawn_persistent_mote(s, "frost", frost_v, st)
	if curse_v > 0.001 and prev_curse <= 0.001:
		_spawn_persistent_mote(s, "curse", curse_v, st)

	# Immediately prune lingering motes for any effect that dropped to 0.0 (expired / cleansed / scrubbed out).
	if buff_v <= 0.001:
		_prune_persistent_motes(s, "buff")
	if regen_v <= 0.001:
		_prune_persistent_motes(s, "regen")
	if burn_v <= 0.001:
		_prune_persistent_motes(s, "burn")
	if frost_v <= 0.001:
		_prune_persistent_motes(s, "frost")
	if curse_v <= 0.001:
		_prune_persistent_motes(s, "curse")


## Returns a deterministic snapshot of active lingering effects and live lingering node count on [param side].
func persistent_effect_summary(side: String) -> Dictionary:
	var s: String = _norm_side(side)
	var st: Dictionary = _persistent_effects.get(s, {}) as Dictionary
	return {
		"stance": active_stance_side(s),
		"stance_element": str((_stance_nodes.get(s, {}) as Dictionary).get("element", "")),
		"buff": float(st.get("buff_strength", 0.0)),
		"buff_element": str(st.get("buff_element", "")),
		"regen": float(st.get("regen", 0.0)),
		"burn": float(st.get("burn", 0.0)),
		"frost": float(st.get("frost", 0.0)),
		"bind": float(st.get("bind", 0.0)),
		"curse": float(st.get("curse", 0.0)),
		"node_count": _count_persistent_nodes(s),
	}


## Plays a throttled, scrub-safe localized VFX pulse for playback event rows:
## `"stacks"`, `"status"`, `"cleanse"`, `"empower"`, `"tick"`, `"qi_tick"`, or `"soul"`.
## Returns true if scheduled, or false when suppressed or throttled (`>= 240 ms` per side/kind/effect_id).
func play_status_pulse(
	side: String,
	kind: String,
	effect_id: String = "",
	is_buff: bool = false,
	source_side: String = ""
) -> bool:
	if _suppressed:
		return false
	var s: String = _norm_side(side)
	var k: String = kind.strip_edges().to_lower()
	if k == "":
		return false
	var tkey: String = "%s|%s|%s" % [s, k, effect_id.strip_edges().to_lower()]
	if _status_pulse_last_ms.has(tkey) and (_flash_clock_ms - int(_status_pulse_last_ms[tkey])) < STATUS_PULSE_COOLDOWN_MS:
		return false
	_status_pulse_last_ms[tkey] = _flash_clock_ms

	var reduced: bool = _effective_reduced_motion()
	var pal: Dictionary = _resolve_status_palette(effect_id, k, is_buff)
	var tint: Color = pal["primary"] as Color
	var core_col: Color = pal["highlight"] as Color
	var shadow_col: Color = pal["shadow"] as Color
	var elem: String = str(pal.get("element", "phys"))
	var p_rect: Rect2 = _portrait_local_rect(s)
	var c_pt: Vector2 = p_rect.get_center()
	var scale_r: float = _portrait_scale_ratio(s)

	match k:
		"stacks":
			var dur_st: int = _scale_beat_ms(440)
			if is_buff:
				_spawn_ink_ring(c_pt + Vector2(0.0, 14.0), c_pt + Vector2(0.0, -18.0), tint, core_col, 168.0 * scale_r, 2.0, 0.066, 0.0, dur_st, 0.50 if reduced else 0.82)
				_spawn_rising_portrait_props(s, PROP_TEX_STAR_SPARK, "buff_stack", 8, tint, core_col, 0.0, dur_st, 16.0, 26.0, 0.92)
				_spawn_rising_portrait_props(s, PROP_TEX_RUNE_MOTE, "buff_stack_r", 4, tint.lerp(_COLOR_BRASS, 0.30), core_col, 0.04, dur_st, 16.0, 24.0, 0.88)
				_pulse_sword_fan_flare(s)
				_trigger_portrait_hero_glow(s, tint, float(dur_st) / 1000.0, 0.68)
			else:
				_spawn_ink_ring(c_pt, c_pt, tint, core_col, 174.0 * scale_r, 2.0, 0.068, 0.0, dur_st, 0.50 if reduced else 0.82, 0.0, false, true)
				_spawn_prop_orbit_ring(PROP_TEX_SOUL_WISP, "debuff_stack", 6, c_pt, 54.0 * scale_r, 88.0 * scale_r, tint, core_col, 0.0, dur_st, 0.92, -1.0 if s == "A" else 1.0, 0.48, 18.0, 28.0)
				_trigger_chain_tremble(s, 0.24)
				_trigger_portrait_hero_glow(s, tint, float(dur_st) / 1000.0, 0.58)
			return true

		"status":
			var dur_su: int = _scale_beat_ms(520)
			var eid_l: String = effect_id.strip_edges().to_lower()
			if eid_l.contains("burn") or eid_l.contains("fire") or eid_l.contains("scorch") or eid_l.contains("ember"):
				_spawn_impact_bloom(c_pt, tint, core_col, 165.0 * scale_r, 0.0, _scale_beat_ms(360), 0.36 if reduced else 0.72, 0.0, Vector2.ZERO, 1)
				_spawn_rising_portrait_props(s, PROP_TEX_STAR_SPARK, "status_burn", 9, tint, core_col, 0.0, dur_su, 16.0, 26.0, 0.94)
				_spawn_rising_portrait_props(s, PROP_TEX_MIST_PUFF, "status_flame", 6, tint, core_col, 0.03, dur_su, 24.0, 38.0, 0.82)
				if not reduced:
					var em_motes: Array[Dictionary] = _build_element_motes(c_pt, "fire", tint, 14, 1.0 if s == "A" else -1.0, true)
					_spawn_mote_burst(em_motes, "ember", tint, core_col, 0.0, dur_su, 0.90, "vfx_stage", shadow_col)
			elif eid_l.contains("frost") or eid_l.contains("cold") or eid_l.contains("chill") or eid_l.contains("ice") or eid_l.contains("freez"):
				_spawn_ink_ring(c_pt, c_pt, tint, core_col, 182.0 * scale_r, 2.0, 0.066, 0.0, dur_su, 0.54 if reduced else 0.86, 0.0, false, true)
				_spawn_prop_orbit_ring(PROP_TEX_ICE_SHARD, "status_frost", 9, c_pt, 56.0 * scale_r, 94.0 * scale_r, tint, core_col, 0.0, dur_su, 0.95, 1.0 if s == "A" else -1.0, 0.42, 20.0, 30.0)
				_spawn_impact_bloom(c_pt, tint, core_col, 152.0 * scale_r, 0.0, _scale_beat_ms(340), 0.34 if reduced else 0.64, 0.0, Vector2.ZERO, 1)
			elif eid_l.contains("bound") or eid_l.contains("sunder") or eid_l.contains("stagnat") or eid_l.contains("slow") or eid_l.contains("root") or eid_l.contains("time") or eid_l.contains("off_guard"):
				_spawn_transient_chain_slam(s, tint, core_col, 0.0, dur_su)
				_spawn_ink_ring(c_pt, c_pt, tint, core_col, 198.0 * scale_r, 3.0, 0.066, 0.0, dur_su, 0.56 if reduced else 0.88, 0.0, false, true)
				_spawn_prop_orbit_ring(PROP_TEX_RUNE_MOTE, "status_hex", 7, c_pt, 58.0 * scale_r, 96.0 * scale_r, tint, core_col, 0.0, dur_su, 0.96, -1.0 if s == "A" else 1.0, 0.45, 20.0, 30.0)
				_trigger_chain_tremble(s, 0.30)
			elif eid_l.contains("poison") or eid_l.contains("venom") or eid_l.contains("rot") or eid_l.contains("wood"):
				_spawn_prop_radial_burst(PROP_TEX_MIST_PUFF, "status_poison", 8, c_pt, Vector2(0.0, -0.35), tint, core_col, 0.0, dur_su, 0.92, 0.52, 28.0, 46.0)
				_spawn_prop_orbit_ring(PROP_TEX_SOUL_WISP, "status_poison_w", 6, c_pt, 52.0 * scale_r, 88.0 * scale_r, tint, core_col, 0.03, dur_su, 0.90, 1.0, 0.48, 18.0, 28.0)
				_trigger_chain_tremble(s, 0.24)
			else:
				_spawn_ink_ring(c_pt, c_pt, tint, core_col, 182.0 * scale_r, 2.0, 0.068, 0.0, dur_su, 0.54 if reduced else 0.86, 0.0, false, true)
				_spawn_prop_orbit_ring(PROP_TEX_SOUL_WISP, "status_curse", 8, c_pt, 54.0 * scale_r, 92.0 * scale_r, tint, core_col, 0.0, dur_su, 0.94, 1.0, 0.46, 20.0, 32.0)
				_trigger_chain_tremble(s, 0.26)
			_trigger_portrait_hero_glow(s, tint, float(dur_su) / 1000.0, 0.66)
			return true

		"cleanse":
			var dur_cl: int = _scale_beat_ms(660)
			_spawn_cleanse_temple_bell_rig(s, tint, core_col, dur_cl, 1)
			_trigger_portrait_hero_glow(s, _COLOR_BRASS_INNER if not _colourblind else tint, float(dur_cl) / 1000.0, 0.84)
			return true

		"empower":
			var dur_em: int = _scale_beat_ms(620)
			var emp_tint: Color = tint if _colourblind else _COLOR_BRASS
			var emp_core: Color = _COLOR_IVORY
			# Behind-portrait Floating Fan of 5 Glowing Spirit Swords + golden rings & ascending sparks!
			play_buff_ignite(s, emp_tint, emp_core)
			_spawn_sword_intent_fan_burst(s, emp_tint, emp_core, 0.0, dur_em, 5)
			_pulse_sword_fan_flare(s)
			_spawn_ink_ring(c_pt + Vector2(0.0, 14.0), c_pt + Vector2(0.0, -22.0), emp_tint, emp_core, 184.0 * scale_r, 2.0, 0.068, 0.04, dur_em, 0.54 if reduced else 0.88)
			_spawn_ink_ring(c_pt, c_pt + Vector2(0.0, -26.0), emp_tint.lerp(emp_core, 0.35), emp_core, 228.0 * scale_r, 2.0, 0.056, 0.12, _scale_beat_ms(440), 0.46 if reduced else 0.78)
			_spawn_rising_portrait_props(s, PROP_TEX_RUNE_MOTE, "empower_rune", 6, emp_tint, emp_core, 0.04, dur_em, 18.0, 28.0, 0.94)
			_spawn_rising_portrait_props(s, PROP_TEX_STAR_SPARK, "empower_spark", 8, emp_tint.lerp(emp_core, 0.30), emp_core, 0.06, dur_em, 16.0, 28.0, 0.96)
			_spawn_gpu_particles(
				c_pt + Vector2(0.0, p_rect.size.y * 0.32),
				16,
				0.58,
				0.05,
				emp_core,
				emp_tint,
				Vector2(0.0, -1.0),
				40.0,
				55.0,
				135.0,
				Vector2(0.0, -54.0),
				0.26,
				0.58,
				p_rect.size.x * 0.46,
				0.56
			)
			_trigger_portrait_hero_glow(s, emp_tint, float(dur_em) / 1000.0, 0.88)
			return true

		"tick":
			var dur_tk: int = _scale_beat_ms(360)
			var hit_pt: Vector2 = _portrait_random_hit_point(s, false, 0.65)
			_trigger_chain_tremble(s, 0.24)
			_spawn_ink_ring(hit_pt, hit_pt, tint, core_col, 114.0 * scale_r, 1.0, 0.072, 0.0, dur_tk, 0.50 if reduced else 0.82)
			_spawn_impact_bloom(hit_pt, tint, core_col, 108.0 * scale_r, 0.0, _scale_beat_ms(260), 0.32 if reduced else 0.62, 0.0, Vector2.ZERO, 1)
			if not reduced:
				var tk_motes: Array[Dictionary] = _build_element_motes(hit_pt, elem, tint, 10, 1.0 if s == "A" else -1.0, true)
				_spawn_mote_burst(tk_motes, _mote_style_for_element(elem), tint, core_col, 0.0, dur_tk, 0.88, "vfx_stage", shadow_col)
				# Falling crimson/violet DoT embers around portrait for crisp 1-second pulse feedback.
				var dot_embers: Array[Dictionary] = []
				var dseed: int = _next_seed()
				var dot_col: Color = tint.lerp(palette_color_for("blood"), 0.40)
				for di in 7:
					dot_embers.append({
						"pos": c_pt + Vector2((_hash01(dseed + di * 5) - 0.5) * p_rect.size.x * 0.76, (_hash01(dseed + di * 7) - 0.72) * p_rect.size.y * 0.50),
						"vel": Vector2((_hash01(dseed + di * 11) - 0.5) * 26.0, 28.0 + 36.0 * _hash01(dseed + di * 13)),
						"grav": 52.0,
						"size": 2.4 + 1.4 * _hash01(dseed + di * 17),
						"alpha": 0.88,
						"delay_f": float(di) * 0.03,
						"col": dot_col,
					})
				_spawn_mote_burst(dot_embers, "ember", dot_col, core_col, 0.0, _scale_beat_ms(400), 0.86, "vfx_stage", shadow_col)
			var tk_prop: String = (
				PROP_TEX_ICE_SHARD if elem in ["ice", "cold", "bang"]
				else (PROP_TEX_SOUL_WISP if elem in ["soul", "dark", "am"]
				else (PROP_TEX_MIST_PUFF if elem in ["wood", "moc"]
				else PROP_TEX_STAR_SPARK))
			)
			_spawn_prop_radial_burst(tk_prop, "dot_tick", 6, hit_pt, Vector2(0.0, -0.25), tint, core_col, 0.0, dur_tk, 0.88, 0.50, 18.0, 28.0)
			_trigger_portrait_hero_glow(s, tint, float(dur_tk) / 1000.0, 0.52)
			return true

		"heal_pulse", "pulse":
			var dur_hp: int = _scale_beat_ms(440)
			var jade_tint: Color = palette_color_for("heal") if _colourblind else Color("#5EE37B")
			var jade_core: Color = jade_tint.lerp(_COLOR_IVORY, 0.65)
			var h_motes: Array[Dictionary] = []
			var hseed: int = _next_seed()
			var hcnt: int = 5 if reduced else 9
			for hi in hcnt:
				h_motes.append({
					"pos": c_pt + Vector2((_hash01(hseed + hi * 5) - 0.5) * p_rect.size.x * 0.78, (_hash01(hseed + hi * 9) - 0.15) * p_rect.size.y * 0.45),
					"vel": Vector2((_hash01(hseed + hi * 13) - 0.5) * 18.0, -(36.0 + 38.0 * _hash01(hseed + hi * 17))),
					"grav": -18.0,
					"size": 2.4 + 1.6 * _hash01(hseed + hi * 19),
					"alpha": 0.86,
					"delay_f": float(hi) * 0.035,
					"col": jade_tint.lerp(jade_core, 0.30 * _hash01(hseed + hi * 23)),
				})
			_spawn_mote_burst(h_motes, "star", jade_tint, jade_core, 0.0, dur_hp, 0.84, "vfx_stage", _COLOR_INK_BG.lerp(jade_tint, 0.25))
			_trigger_portrait_hero_glow(s, jade_tint, float(dur_hp) / 1000.0, 0.46)
			return true

		"qi_tick", "soul":
			var src: String = _norm_side(source_side, "B" if s == "A" else "A")
			if src == s:
				src = "B" if s == "A" else "A"
			var dst_center: Vector2 = _portrait_local_center(src)
			var dst_pt: Vector2 = _portrait_facing_edge(src).lerp(dst_center, 0.35)
			var src_pt: Vector2 = _portrait_random_hit_point(s, false, 0.55)
			var dur_dr: int = _scale_flight_ms(340)
			var arrive_sec: float = float(dur_dr) * 0.00078
			var arc_y: float = -66.0 if k == "soul" else 56.0
			var c1: Vector2 = src_pt.lerp(dst_pt, 0.34) + Vector2(0.0, arc_y)
			var c2: Vector2 = src_pt.lerp(dst_pt, 0.68) + Vector2(0.0, -arc_y * 0.52)
			var mid_ctrl: Vector2 = src_pt.lerp(dst_pt, 0.50) + Vector2(0.0, arc_y * 0.85)
			var wisp_cnt: int = 5 if k == "soul" else 4

			# 1. Contracting extraction pull-ring + rip flare on drained portrait.
			_spawn_ink_ring(src_pt, src_pt, tint, core_col, 134.0 * scale_r, 2.0, 0.068, 0.0, _scale_beat_ms(320), 0.50 if reduced else 0.84, 0.0, false, true)
			_spawn_impact_bloom(src_pt, tint, core_col, 118.0 * scale_r, 0.0, _scale_beat_ms(260), 0.34 if reduced else 0.64, 1.0, Vector2.ZERO, 1)

			# 2. Graceful curved siphon stream + glowing traveling siphon orb + 4-5 ripped soul_wisp orbs across Clash Stage.
			var rib_pts := PackedVector2Array([
				src_pt,
				src_pt.lerp(c1, 0.60),
				c1.lerp(c2, 0.45),
				c2,
				dst_pt,
			])
			_spawn_ink_ribbon(rib_pts, tint, core_col, 11.5, 0.0, dur_dr, 0.28, 0.56 if reduced else 0.88, 0.70, shadow_col)
			var rib_pts2 := PackedVector2Array([
				src_pt + Vector2(0.0, 14.0),
				src_pt.lerp(mid_ctrl, 0.55) + Vector2(0.0, -arc_y * 0.28),
				mid_ctrl + Vector2(0.0, -arc_y * 0.22),
				mid_ctrl.lerp(dst_pt, 0.55),
				dst_pt,
			])
			_spawn_ink_ribbon(rib_pts2, core_col, tint, 6.5, 0.04, dur_dr, 0.34, 0.46 if reduced else 0.74, 0.62, shadow_col)
			_spawn_energy_bolt_cubic(3, src_pt, c1, c2, dst_pt, Vector2(106.0, 76.0), shadow_col, tint, core_col, 0.0, dur_dr, 0.90, 1, 1.15, 0)
			_spawn_prop_stream(PROP_TEX_SOUL_WISP, "drain_wisp", wisp_cnt, src_pt, mid_ctrl, dst_pt, tint, core_col, 0.0, dur_dr, 1.0, 0.48, 22.0, 32.0)

			# 3. Crisp luminous absorption glow, expanding ring & star sparkles on caster portrait right at arrival!
			var dst_scale: float = _portrait_scale_ratio(src)
			_spawn_ink_ring(dst_center, dst_center, tint, core_col, 174.0 * dst_scale, 2.0, 0.064, arrive_sec, _scale_beat_ms(380), 0.54 if reduced else 0.88)
			_spawn_impact_bloom(dst_center, tint, core_col, 168.0 * dst_scale, arrive_sec, _scale_beat_ms(340), 0.38 if reduced else 0.78, 0.0, Vector2.ZERO, 1)
			_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "drain_absorb_spark", 7, dst_pt, (dst_center - dst_pt).normalized(), tint, core_col, arrive_sec, _scale_beat_ms(340), 0.90, 0.40, 16.0, 26.0)
			_pending_impacts.append({
				"delay_sec": arrive_sec,
				"target_side": src,
				"dir_sign": 1.0 if src == "A" else -1.0,
				"struck_side_dir": -1.0 if src == "B" else 1.0,
				"tint": tint,
				"core_col": core_col,
				"target_pt": dst_center,
				"tier": 1,
				"hit_stop_sec": 0.0,
				"shake_px": 0.0,
				"shake_dur": 0.0,
				"recoil_px": 0.0,
				"tilt_deg": 0.0,
				"recoil_dur_ms": 0,
				"should_flash": false,
				"flash_allowed": false,
				"bloom_size": 0.0,
				"bloom_opacity": 0.0,
				"bloom_ms": MIN_BEAT_MS,
				"no_shock_veil": true,
				"hero_glow_strength": 0.82,
				"hero_glow_dur": float(_scale_beat_ms(360)) / 1000.0,
			})
			_trigger_portrait_hero_glow(s, tint, float(_scale_beat_ms(320)) / 1000.0, 0.48)
			return true

	return false


## Plays a crisp mirror-prism deflection flash ring + star_spark burst on [param reflector_side],
## followed by twin rapid counter-arcs + refracted prism beam snapping sharply back into
## [param attacker_side]'s portrait with crisp impact sparks & mini-recoil.
func play_reflect_counter(reflector_side: String, attacker_side: String, element: String = "metal") -> bool:
	if _suppressed:
		return false
	var r_side: String = _norm_side(reflector_side)
	var a_side: String = _norm_side(attacker_side, "B" if r_side == "A" else "A")
	var tkey: String = "%s|reflect" % r_side
	if _status_pulse_last_ms.has(tkey) and (_flash_clock_ms - int(_status_pulse_last_ms[tkey])) < STATUS_PULSE_COOLDOWN_MS:
		return false
	_status_pulse_last_ms[tkey] = _flash_clock_ms

	var reduced: bool = _effective_reduced_motion()
	var elem_key: String = element if element != "" else "metal"
	var tint: Color = palette_color_for(elem_key)
	var core_col: Color = tint.lerp(_COLOR_IVORY, 0.80)
	var shadow_col: Color = _COLOR_INK_BG.lerp(tint, 0.26)
	var scale_r: float = _portrait_scale_ratio(r_side)
	var dir_sign: float = 1.0 if r_side == "A" else -1.0

	var deflect_pt: Vector2 = _portrait_facing_edge(r_side)
	var reflect_ward: bool = _should_ward_intercept(a_side, elem_key, {})
	var hit_pt: Vector2 = _portrait_random_hit_point(a_side, reflect_ward, 0.78)
	var mid_upper: Vector2 = deflect_pt.lerp(hit_pt, 0.50) + Vector2(0.0, -52.0)
	var mid_lower: Vector2 = deflect_pt.lerp(hit_pt, 0.50) + Vector2(0.0, 48.0)
	var flight_ms: int = _scale_flight_ms(220)
	var arrive_sec: float = float(flight_ms) * 0.00072

	# 1. Crisp mirror-prism double deflection flash ring + prism bloom + star_spark burst on reflector.
	_spawn_ink_ring(deflect_pt, deflect_pt, tint, core_col, 152.0 * scale_r, 2.0, 0.072, 0.0, _scale_beat_ms(280), 0.56 if reduced else 0.92)
	_spawn_ink_ring(deflect_pt, deflect_pt, core_col, _COLOR_IVORY, 108.0 * scale_r, 1.0, 0.062, 0.04, _scale_beat_ms(240), 0.50 if reduced else 0.84)
	_spawn_impact_bloom(deflect_pt, tint, core_col, 156.0 * scale_r, 0.0, _scale_beat_ms(260), 0.38 if reduced else 0.84, 0.0, Vector2.ZERO, 1)
	_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "reflect_prism_spark", 8, deflect_pt, (hit_pt - deflect_pt).normalized(), tint, core_col, 0.0, _scale_beat_ms(280), 0.94, 0.38, 16.0, 26.0)

	# 2. Twin rapid counter-arcs + sharp refracted prism beam snapping back into attacker's portrait (or Ward barrier).
	var prev_ctx: Dictionary = _active_proj_ctx
	_active_proj_ctx = {"sprite_key": "", "element": elem_key, "tier": 1, "volley_count": 2, "caster_side": r_side, "ward_intercept": reflect_ward, "target_side": a_side}
	_spawn_energy_bolt(2, deflect_pt + Vector2(0.0, -10.0), mid_upper, hit_pt, Vector2(106.0, 74.0), shadow_col, tint, core_col, 0.0, flight_ms, 0.96, 1, 1.32, 0)
	_spawn_energy_bolt(2, deflect_pt + Vector2(0.0, 10.0), mid_lower, hit_pt, Vector2(100.0, 70.0), shadow_col, tint.lerp(core_col, 0.25), core_col, 0.03, flight_ms, 0.92, 1, 1.24, 0)
	_spawn_qi_beam(deflect_pt, hit_pt, 32.0, shadow_col, tint, core_col, 2.0, 0.02, _scale_beat_ms(260), 0.44 if reduced else 0.82, 1.30)
	_active_proj_ctx = prev_ctx

	# 3. Crisp metallic impact sparks + mini-recoil on arrival at attacker.
	_spawn_projectile_hit_ping(hit_pt, hit_pt - deflect_pt, tint, core_col, shadow_col, arrive_sec, 0.96, "shard", reduced)
	_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "reflect_hit_spark", 7, hit_pt, (hit_pt - deflect_pt).normalized(), tint, core_col, arrive_sec, _scale_beat_ms(260), 0.92, 0.40, 16.0, 26.0)
	_pending_impacts.append({
		"delay_sec": arrive_sec,
		"target_side": a_side,
		"dir_sign": dir_sign,
		"struck_side_dir": -1.0 if a_side == "B" else 1.0,
		"tint": tint,
		"core_col": core_col,
		"target_pt": hit_pt,
		"tier": 1,
		"hit_stop_sec": 0.0,
		"shake_px": 1.6 if not reduced else 0.0,
		"shake_dur": 0.14,
		"recoil_px": 5.0 if not reduced else 0.0,
		"tilt_deg": 2.0 if not reduced else 0.0,
		"recoil_dur_ms": _scale_beat_ms(200),
		"should_flash": true,
		"flash_allowed": _try_consume_flash_slot(),
		"bloom_size": 124.0 * _portrait_scale_ratio(a_side),
		"bloom_opacity": 0.34 if reduced else 0.74,
		"bloom_ms": _scale_beat_ms(240),
		"no_shock_veil": true,
		"ward_intercept": reflect_ward,
	})
	_trigger_portrait_hero_glow(r_side, core_col, float(_scale_beat_ms(280)) / 1000.0, 0.76)
	return true


# ---------------------------------------------------------------------------
# Internal: Recipe Resolution & Tier Execution
# ---------------------------------------------------------------------------

func _resolve_recipe_palette(recipe: Dictionary, meta: Dictionary, caster_side: String = "") -> Dictionary:
	var element: String = str(recipe.get("element", meta.get("element", "phys")))
	var hue_shift: float = float(recipe.get("accent_hue_shift", 0.0))
	var icon_path: String = str(recipe.get("icon_path", meta.get("icon_path", ""))).strip_edges()

	if _colourblind:
		var cb_primary: Color = _apply_hue_shift(palette_color_for(element), hue_shift)
		return {
			"primary": cb_primary,
			"highlight": cb_primary.lerp(_COLOR_IVORY, 0.72),
			"shadow": _COLOR_INK_BG.lerp(cb_primary, 0.24),
			"icon_path": icon_path,
			"used_icon_palette": false,
		}

	var out: Dictionary
	var p_hex: String = str(recipe.get("icon_primary_hex", "")).strip_edges()
	if p_hex != "":
		var h_hex: String = str(recipe.get("icon_highlight_hex", "")).strip_edges()
		var s_hex: String = str(recipe.get("icon_shadow_hex", "")).strip_edges()
		var fb_primary: Color = _apply_hue_shift(palette_color_for(element), hue_shift)
		var primary: Color = Color.from_string(p_hex, fb_primary)
		var highlight: Color = (
			Color.from_string(h_hex, primary.lerp(_COLOR_IVORY, 0.72))
			if h_hex != ""
			else primary.lerp(_COLOR_IVORY, 0.72)
		)
		var shadow: Color = (
			Color.from_string(s_hex, _COLOR_INK_BG.lerp(primary, 0.28))
			if s_hex != ""
			else _COLOR_INK_BG.lerp(primary, 0.28)
		)
		out = {
			"primary": primary,
			"highlight": highlight,
			"shadow": shadow,
			"icon_path": icon_path,
			"used_icon_palette": true,
		}
	else:
		var norm_primary: Color = _apply_hue_shift(palette_color_for(element), hue_shift)
		out = {
			"primary": norm_primary,
			"highlight": norm_primary.lerp(_COLOR_IVORY, 0.72),
			"shadow": _COLOR_INK_BG.lerp(norm_primary, 0.28),
			"icon_path": icon_path,
			"used_icon_palette": false,
		}

	# Portrait-to-Skill Palette Synchronization for Heavenly Tribulation bosses (0.80 strong blend).
	var eff_caster: String = caster_side.strip_edges()
	if eff_caster == "":
		eff_caster = str(meta.get("caster_side", "")).strip_edges()
	var boss_theme: Dictionary = _active_trib_boss_theme(eff_caster) if eff_caster != "" else {}
	if boss_theme.is_empty():
		var meta_bid: String = str(meta.get("boss_id", "")).strip_edges()
		if meta_bid != "":
			boss_theme = tribulation_boss_theme(meta_bid)
	if not boss_theme.is_empty():
		var b_pri: Color = boss_theme["primary"] as Color
		var b_core: Color = boss_theme["core"] as Color
		var b_shd: Color = boss_theme["shadow"] as Color
		out["primary"] = (out["primary"] as Color).lerp(b_pri, 0.80)
		out["highlight"] = (out["highlight"] as Color).lerp(b_core, 0.80)
		out["shadow"] = (out["shadow"] as Color).lerp(b_shd, 0.80)
		out["tribulation_boss_synced"] = true
	return out


func _tier_profile(tier: int, is_crit: bool, recipe: Dictionary) -> Dictionary:
	match tier:
		1:
			return {
				"tier_scale": 1.00,
				"energy_boost": 1.08,
				"particle_mult": 1.0,
				"hit_stop_ms": 28,
				"shake_px": 2.4,
				"recoil_px": 8.5,
				"tilt_deg": 1.8,
				"bloom_size": 135.0,
				"bloom_opacity": 0.58,
				"bloom_ms": 280,
				"lunge_px": 11.0,
				"pullback_px": 3.5,
			}
		2:
			return {
				"tier_scale": 1.28,
				"energy_boost": 1.38,
				"particle_mult": 1.5,
				"hit_stop_ms": 52,
				"shake_px": 4.4,
				"recoil_px": 13.0,
				"tilt_deg": 2.8,
				"bloom_size": 215.0,
				"bloom_opacity": 0.78,
				"bloom_ms": 340,
				"lunge_px": 16.5,
				"pullback_px": 5.0,
			}
		3:
			return {
				"tier_scale": 1.62,
				"energy_boost": 1.78,
				"particle_mult": 2.1,
				"hit_stop_ms": maxi(115, int(recipe.get("hit_stop_ms", 115))),
				"shake_px": clampf(maxf(8.5, float(recipe.get("shake_px", 4.8)) * 1.85), 7.5, 11.0),
				"recoil_px": 18.0,
				"tilt_deg": 4.0,
				"bloom_size": 335.0,
				"bloom_opacity": 0.96,
				"bloom_ms": 420,
				"lunge_px": 26.0,
				"pullback_px": 9.0,
			}
		_:
			return {
				"tier_scale": 0.78,
				"energy_boost": 0.85,
				"particle_mult": 0.6,
				"hit_stop_ms": 24 if is_crit else 0,
				"shake_px": 1.8 if is_crit else 0.0,
				"recoil_px": 5.0,
				"tilt_deg": 1.1,
				"bloom_size": 75.0,
				"bloom_opacity": 0.35,
				"bloom_ms": 220,
				"lunge_px": 14.0,
				"pullback_px": 2.5,
			}


func _should_ward_intercept(
	target_side: String,
	element: String,
	meta: Dictionary,
	recipe: Dictionary = {}
) -> bool:
	if bool(meta.get("ignores_ward", false)) or bool(meta.get("true_damage", false)) or bool(meta.get("bypass_ward", false)):
		return false
	if bool(recipe.get("ignores_ward", false)) or bool(recipe.get("true_damage", false)) or bool(recipe.get("bypass_ward", false)):
		return false
	var dmg_type: String = str(meta.get("damage_type", meta.get("hit_kind", ""))).strip_edges().to_lower()
	if dmg_type in ["true", "true_damage", "soul", "soul_bypass"]:
		return false
	var explicit_ward: bool = bool(meta.get("absorbed_by_ward", false)) or bool(meta.get("target_ward_barrier", false))
	var el_l: String = element.strip_edges().to_lower()
	if el_l == "soul" and not explicit_ward:
		return false
	var s: String = _norm_side(target_side)
	var target_ws: Dictionary = _ward_states.get(s, {}) as Dictionary
	if bool(target_ws.get("active", false)):
		return true
	if explicit_ward and bool(target_ws.get("shatter_active", false)):
		return true
	return false


func _execute_recipe(
	art_id: String,
	recipe: Dictionary,
	caster_side: String,
	target_side: String,
	meta: Dictionary
) -> Dictionary:
	var tier: int = clampi(int(meta.get("tier_override", recipe.get("tier", 0))), 0, 3)
	var archetype: String = _resolve_archetype(str(recipe.get("archetype", "single_slash")))
	var cast_role: String = str(meta.get("cast_role", recipe.get("cast_role", "attack"))).strip_edges().to_lower()
	if not (cast_role in ["attack", "self_buff", "self_stance", "self_heal", "self_cleanse", "debuff_curse"]):
		cast_role = "attack"
	if _suppressed:
		return {
			"tier": tier,
			"archetype": archetype,
			"cast_role": cast_role,
			"beats_scheduled": 0,
			"clamped_min_ms": 0,
			"domain_takeover": false,
			"strike_arrival_ms": 0,
			"used_flipbook": false,
			"suppressed": true,
		}
	if cast_role != "attack":
		return _execute_non_attack_recipe(art_id, recipe, cast_role, caster_side, target_side, meta, tier, archetype)

	var fb_cfg: Dictionary = _resolve_flipbook_cfg(recipe, meta)
	var has_flipbook: bool = not fb_cfg.is_empty() and _load_flipbook_texture(str(fb_cfg.get("path", ""))) != null
	var used_flipbook: bool = false

	var element: String = str(recipe.get("element", meta.get("element", "phys")))
	var is_crit: bool = bool(meta.get("is_crit", false))
	var pal: Dictionary = _resolve_recipe_palette(recipe, meta, caster_side)
	var tint: Color = pal["primary"] as Color
	var core_col: Color = pal["highlight"] as Color
	var shadow_col: Color = pal["shadow"] as Color
	var used_icon_palette: bool = bool(pal.get("used_icon_palette", false))
	var bright_core: Color = core_col if used_icon_palette else core_col.lerp(_COLOR_IVORY, 0.35)
	var art_icon: Texture2D = _resolve_art_icon_texture(recipe, meta)
	var sig: Dictionary = recipe.get("signature", {}) as Dictionary if recipe.get("signature") is Dictionary else {}
	var has_signature: bool = not sig.is_empty() and str(sig.get("path_style", "")).strip_edges() != ""
	var ward_intercept: bool = _should_ward_intercept(target_side, element, meta, recipe)
	var boss_theme: Dictionary = _active_trib_boss_theme(caster_side)
	var boss_cast_count: int = 0
	var proj_sprite_key: String = str(sig.get("projectile_sprite", "")).strip_edges()
	if not boss_theme.is_empty():
		boss_cast_count = int(boss_theme.get("cast_counter", 0)) + 1
		boss_theme["cast_counter"] = boss_cast_count
		var bp_pri: String = str(boss_theme.get("projectile_sprite", "")).strip_edges()
		var bp_sec: String = str(boss_theme.get("secondary_projectile", "")).strip_edges()
		if bp_pri != "" or bp_sec != "":
			proj_sprite_key = bp_pri if ((boss_cast_count % 2) == 1 or bp_sec == "") else bp_sec
	var prev_proj_ctx: Dictionary = _active_proj_ctx
	_active_proj_ctx = {
		"sprite_key": proj_sprite_key,
		"element": element,
		"archetype": archetype,
		"art_id": art_id,
		"tier": tier,
		"volley_count": clampi(int(sig.get("projectile_count", 1)), 1, 11),
		"caster_side": caster_side,
		"ward_intercept": ward_intercept,
		"target_side": target_side,
	}
	var recipe_scale: float = clampf(float(recipe.get("scale", 1.0)), 0.55, 1.85)
	var reduced: bool = _effective_reduced_motion()
	var dir_sign: float = 1.0 if caster_side == "A" else -1.0

	var tp: Dictionary = _tier_profile(tier, is_crit, recipe)
	var tier_scale: float = float(tp["tier_scale"])
	var energy_boost: float = float(tp["energy_boost"])
	var particle_mult: float = float(tp["particle_mult"])
	var hs_base_ms: int = int(tp["hit_stop_ms"])
	var shake_px: float = float(tp["shake_px"])
	var recoil_px: float = float(tp["recoil_px"])
	var tilt_deg: float = float(tp["tilt_deg"])
	var bloom_size: float = float(tp["bloom_size"])
	var bloom_opacity: float = float(tp["bloom_opacity"])
	var bloom_raw_ms: int = int(tp["bloom_ms"])
	var lunge_px: float = float(tp["lunge_px"])
	var pullback_px: float = float(tp["pullback_px"])

	var origin_pt: Vector2 = _origin_point_for_archetype(archetype, caster_side, tier)
	var target_pt: Vector2 = _portrait_random_hit_point(target_side, ward_intercept, 0.85)
	var stage_sz: Vector2 = _stage_size()

	var raw_beats: Array = _extract_or_synthesize_beats(recipe, tier, archetype, element)
	var beats_scheduled: int = 0
	var min_scheduled_ms: int = 999999
	var domain_takeover: bool = false
	var saw_domain_beat: bool = false
	var saw_cutin_beat: bool = false
	var saw_qi_spark: bool = false
	var saw_strike_beat: bool = false
	var basic_choreo_used: String = ""
	var strike_arrival_ms: int = _scale_delay_ms(140)
	var tier3_charge_ms: int = 0

	# Tier-1 (strong signature arts), Tier-2 & Tier-3 Casting Formation:
	# Telescoping Sacred-Geometry Mandala Rings (+ Focal Prop Emblem for T2/T3,
	# Caster Dao-Light Pillar for T2/T3, Stage Twilight Spotlight Dim & Sky Shafts for T3).
	if tier >= 1:
		var form_res: Dictionary = _spawn_grand_cast_formation(
			caster_side,
			target_side,
			tier,
			"attack",
			archetype,
			sig,
			art_id,
			origin_pt,
			tint,
			bright_core,
			shadow_col,
			dir_sign,
			meta.has("tier_override") and int(recipe.get("tier", -1)) != tier
		)
		beats_scheduled += int(form_res.get("count", 0))
		min_scheduled_ms = mini(min_scheduled_ms, int(form_res.get("min_ms", 999999)))

	# Tier-3 Charge-Up Beat (t = 0): additive inward-converging Charge-Up Gather (mode = 1, 230 px)
	# + inward-swirling mist & sparks right as the HD Domain backdrop washes in and Hero Medallion glides in.
	if tier >= 3:
		var charge_dur_ms: int = _scale_beat_ms(220)
		if not reduced and _speed < 3.5:
			tier3_charge_ms = _scale_delay_ms(175)
		_spawn_impact_bloom(
			origin_pt,
			tint,
			bright_core,
			230.0,
			0.0,
			charge_dur_ms,
			0.35 if reduced else 0.90,
			1.0,
			Vector2.ZERO,
			6
		)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, charge_dur_ms)
		if not reduced:
			var gather_motes: Array[Dictionary] = _build_inward_charge_motes(origin_pt, bright_core, 12)
			_spawn_mote_burst(gather_motes, "ember", tint, bright_core, 0.0, charge_dur_ms, 0.90, "vfx_stage", shadow_col)
			_spawn_mist_particles(
				origin_pt,
				10,
				0.32,
				0.0,
				tint.lerp(bright_core, 0.32),
				shadow_col,
				Vector2(dir_sign * 0.25, -0.35).normalized(),
				180.0,
				14.0,
				48.0,
				Vector2(0.0, -24.0),
				0.26,
				0.54,
				42.0,
				0.55
			)
			beats_scheduled += 1

	# Tier 2+: delicate qi-thread + rising motes from FormationBoard slot to caster portrait.
	if tier >= 2 and meta.has("slot_global_center") and meta["slot_global_center"] is Vector2:
		var spark_ms: int = _scale_beat_ms(260)
		_spawn_qi_spark(meta["slot_global_center"] as Vector2, caster_side, tint, core_col, shadow_col, spark_ms)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, spark_ms)
		saw_qi_spark = true

	# Tier 0: Compact 28x28 framed art icon pip beside caster portrait (zero big ribbon/text clutter);
	# basic_attack has no icon_path so it remains completely clean.
	# Tier 1 & Tier 2: Compact framed painted icon (36x36) + calligraphy art name beside attacker's shoulder.
	if tier == 1 or tier == 2 or (tier == 0 and has_flipbook):
		var rib_raw: int = maxi(520 if tier <= 1 else 580, int(recipe.get("duration_ms", 560 if tier <= 1 else 620)))
		var rib_ms: int = _scale_beat_ms(rib_raw)
		var label_text: String = str(meta.get("art_name", art_id))
		_spawn_calligraphy_ribbon(label_text, tint, shadow_col, caster_side, rib_ms, art_icon)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, rib_ms)
	elif tier == 0 and art_icon != null:
		var pip_ms: int = _scale_beat_ms(580)
		_spawn_tier0_art_pip(caster_side, art_icon, tint, shadow_col, pip_ms)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, pip_ms)

	if has_flipbook:
		# Native 4x4 Flipbook attack choreography: optional sleek incoming energy bolt across Clash Stage,
		# followed by exact-arrival full-size animated Flipbook burst centered cleanly on target portrait
		# (or on the painted Spirit-Barrier outer wall when intercepted by active Ward).
		var fb_target_pt: Vector2 = target_pt if ward_intercept else _portrait_local_center(target_side)
		target_pt = fb_target_pt
		var fb_cfg_eff: Dictionary = fb_cfg.duplicate()
		if ward_intercept:
			fb_cfg_eff["anchor_pos"] = fb_target_pt
		var with_proj: bool = bool(fb_cfg.get("with_projectile", true))
		if with_proj:
			var bolt_mode: int = _bolt_mode_for_element(element)
			var fb_flight_ms: int = _scale_flight_ms(320 + tier * 20)
			var launch_delay_ms: int = tier3_charge_ms
			var arc_mid: Vector2 = origin_pt.lerp(fb_target_pt, 0.48) + Vector2(0.0, -34.0 * _portrait_scale_ratio(target_side))
			var bolt_sz := Vector2(138.0 + float(tier) * 18.0, 96.0 + float(tier) * 12.0) * _portrait_scale_ratio(target_side)
			_spawn_energy_bolt(
				bolt_mode,
				origin_pt,
				arc_mid,
				fb_target_pt,
				bolt_sz,
				shadow_col,
				tint,
				bright_core,
				float(launch_delay_ms) / 1000.0,
				fb_flight_ms,
				0.96,
				1,
				energy_boost,
				tier
			)
			strike_arrival_ms = launch_delay_ms + int(round(float(fb_flight_ms) * 0.78))
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, fb_flight_ms)
		else:
			strike_arrival_ms = tier3_charge_ms + _scale_delay_ms(90)
		var fb_res: Dictionary = _spawn_flipbook_beat(
			fb_cfg_eff,
			target_side,
			tier,
			tint,
			float(strike_arrival_ms) / 1000.0,
			0.0
		)
		if bool(fb_res.get("ok", false)):
			used_flipbook = true
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, int(fb_res.get("duration_ms", MIN_BEAT_MS)))
		saw_strike_beat = true
	else:
		# Process authored / synthesized beats.
		for raw_item in raw_beats:
			if not (raw_item is Dictionary):
				continue
			var beat: Dictionary = raw_item as Dictionary
			var kind: String = str(beat.get("kind", "strike")).to_lower()
			var delay_ms: int = _scale_delay_ms(int(beat.get("delay_ms", 0)))
			var raw_dur_ms: int = int(beat.get("duration_ms", 320))
			var dur_ms: int = _scale_beat_ms(raw_dur_ms)
			var raw_b_scale: float = float(beat.get("scale", 1.0)) * recipe_scale
			var art_var: float = clampf(1.0 + (raw_b_scale - 1.25) * 0.14, 0.92, 1.12)
			var b_scale: float = clampf(art_var * tier_scale, 0.62, 1.85)
			var rot_deg: float = float(beat.get("rotation_deg", 0.0))
			var intensity: float = clampf(float(beat.get("intensity", 1.1)), 0.4, 1.8)

			if kind == "domain_wash":
				var dmask: String = str(recipe.get("domain_mask", ""))
				if dmask == "":
					dmask = str(beat.get("mask", ""))
				var dom_ms: int = _scale_beat_ms(clampi(maxi(raw_dur_ms, 1560), 1450, 1850))
				_spawn_domain_wash(dmask, tint, core_col, shadow_col, element, delay_ms, dom_ms)
				domain_takeover = true
				saw_domain_beat = true
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, dom_ms)
			elif kind == "cutin":
				var cutin_name: String = str(meta.get("art_name", art_id))
				var caster_name: String = str(meta.get("caster_name", ""))
				var cut_ms: int = _scale_beat_ms(clampi(maxi(raw_dur_ms, 920), 820, 1380))
				_spawn_cutin_banner(cutin_name, caster_name, tint, core_col, caster_side, delay_ms, cut_ms, art_icon)
				saw_cutin_beat = true
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, cut_ms)
			elif kind == "qi_spark":
				if not saw_qi_spark:
					var slot_pt: Vector2 = (
						meta["slot_global_center"] as Vector2
						if meta.has("slot_global_center") and meta["slot_global_center"] is Vector2
						else _portrait_global_center(caster_side) + Vector2(0.0, 96.0)
					)
					_spawn_qi_spark(slot_pt, caster_side, tint, core_col, shadow_col, dur_ms, delay_ms)
					beats_scheduled += 1
					min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
					saw_qi_spark = true
			elif kind == "cast_sigil":
				# Subtle wet-ink gathering ring right at the caster's facing weapon edge.
				var ring_sz: float = clampf(88.0 * b_scale, 64.0, 200.0)
				var sig_delay_ms: int = mini(delay_ms, _scale_delay_ms(40)) if tier >= 3 else delay_ms
				_spawn_ink_ring(
					origin_pt,
					origin_pt,
					tint,
					core_col,
					ring_sz,
					1.0 if tier < 3 else 2.0,
					0.068,
					float(sig_delay_ms) / 1000.0,
					dur_ms,
					0.52 if reduced else 0.76
				)
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
			elif kind == "afterglow":
				# Gentle elemental drift motes on the target edge aligned after strike arrival.
				var ag_ms: int = _scale_beat_ms(maxi(raw_dur_ms, 420))
				var ag_delay_ms: int = maxi(delay_ms, strike_arrival_ms) if saw_strike_beat else delay_ms
				var ag_cnt: int = maxi(4, int(round(float(8 if tier >= 2 else 5) * particle_mult)))
				var ag_motes: Array[Dictionary] = _build_element_motes(target_pt, element, tint, ag_cnt, dir_sign, true)
				_spawn_mote_burst(ag_motes, _mote_style_for_element(element), tint, core_col, float(ag_delay_ms) / 1000.0, ag_ms, 0.80, "vfx_stage", shadow_col)
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, ag_ms)
			elif kind == "impact":
				var imp_delay_ms: int = strike_arrival_ms if saw_strike_beat else delay_ms
				var imp_sz: float = clampf(114.0 * b_scale, 72.0, 320.0)
				_spawn_ink_ring(
					target_pt,
					target_pt,
					tint,
					core_col,
					imp_sz,
					1.0 if tier < 2 else 2.0,
					0.072,
					float(imp_delay_ms) / 1000.0,
					dur_ms,
					0.55 if reduced else 0.84
				)
				if not reduced:
					var imp_cnt: int = maxi(4, int(round(float(6 + tier * 3) * particle_mult)))
					var imp_motes: Array[Dictionary] = _build_element_motes(target_pt, element, tint, imp_cnt, dir_sign, false)
					_spawn_mote_burst(imp_motes, _mote_style_for_element(element), tint, core_col, float(imp_delay_ms) / 1000.0, _scale_beat_ms(320), 0.88, "vfx_stage", shadow_col)
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
			else:
				# "travel" or "strike" -> expand using the 28-archetype calligraphic ink choreography.
				var strike_delay_ms: int = delay_ms
				if tier >= 3:
					if not reduced and _speed < 3.5:
						strike_delay_ms = clampi(maxi(delay_ms, tier3_charge_ms), tier3_charge_ms, _scale_delay_ms(230))
					else:
						strike_delay_ms = mini(delay_ms, _scale_delay_ms(60))
				var strike_dur_ms: int = _scale_beat_ms(maxi(raw_dur_ms, 280 + tier * 75))
				var use_signature_path: bool = (
					has_signature
					and not (
						tier == 0
						and archetype == "single_slash"
						and (art_id == "basic_attack" or _meta_has_weapon_hint(meta))
					)
				)
				var spawned_info: Dictionary = (
					_spawn_signature_attack_choreography(
						sig,
						archetype,
						element,
						tint,
						core_col,
						shadow_col,
						used_icon_palette,
						origin_pt,
						target_pt,
						stage_sz,
						dir_sign,
						strike_delay_ms,
						strike_dur_ms,
						b_scale,
						rot_deg,
						intensity,
						tier,
						energy_boost,
						particle_mult,
						art_id,
						target_side,
						ward_intercept
					)
					if use_signature_path
					else _spawn_archetype_choreography(
						archetype,
						element,
						tint,
						core_col,
						shadow_col,
						used_icon_palette,
						origin_pt,
						target_pt,
						stage_sz,
						dir_sign,
						strike_delay_ms,
						strike_dur_ms,
						b_scale,
						rot_deg,
						intensity,
						tier,
						energy_boost,
						particle_mult,
						art_id,
						target_side,
						ward_intercept,
						meta
					)
				)
				if str(spawned_info.get("basic_choreography", "")) != "":
					basic_choreo_used = str(spawned_info.get("basic_choreography", ""))
				beats_scheduled += int(spawned_info.get("count", 0))
				min_scheduled_ms = mini(min_scheduled_ms, int(spawned_info.get("min_ms", strike_dur_ms)))
				strike_arrival_ms = strike_delay_ms + int(spawned_info.get("arrival_ms", int(round(float(strike_dur_ms) * 0.42))))
				saw_strike_beat = true

	# Guarantee Tier-3 Domain Takeover + Classical Scroll Cut-In Strip even if beats omitted them.
	if tier >= 3:
		var dom_total_ms: int = _scale_beat_ms(clampi(maxi(int(recipe.get("duration_ms", 950)), 1620), 1450, 1850))
		if not saw_domain_beat:
			var dmask_fb: String = str(recipe.get("domain_mask", ""))
			_spawn_domain_wash(dmask_fb, tint, core_col, shadow_col, element, 0, dom_total_ms)
			domain_takeover = true
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, dom_total_ms)
		if not saw_cutin_beat:
			var cut_fb_ms: int = _scale_beat_ms(clampi(int(round(float(dom_total_ms) * 0.68)), 880, 1320))
			_spawn_cutin_banner(
				str(meta.get("art_name", art_id)),
				str(meta.get("caster_name", "")),
				tint,
				core_col,
				caster_side,
				_scale_delay_ms(45),
				cut_fb_ms,
				art_icon
			)
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, cut_fb_ms)

		# Caster portrait gilded hero-glow rim harmonized with icon pigment.
		_trigger_portrait_hero_glow(caster_side, tint.lerp(_COLOR_BRASS, 0.35), float(dom_total_ms) / 1000.0, 1.25)

	# Photosensitivity flash budget checked immediately at dispatch time (<= 3 flashes/s deterministic cap).
	var struck_side_dir: float = -1.0 if target_side == "B" else 1.0
	var should_flash: bool = tier >= 1 or is_crit
	var flash_allowed: bool = _try_consume_flash_slot() if should_flash else false

	if tier == 2:
		_trigger_portrait_hero_glow(caster_side, tint, float(_scale_beat_ms(380)) / 1000.0, 0.85 if flash_allowed else 0.44)

	# Attacker portrait anticipation + lunge + heroic scale surge (1.06 T2, 1.12 T3) fires immediately at launch (t = 0);
	# Tier 3 holds deeper -9 px pullback during charge-up before lunging +26 px at unleash.
	var speed_amp: float = 1.0 if _speed < 1.75 else (0.75 if _speed < 3.5 else 0.48)
	var surge_s: float = 1.12 if tier >= 3 else (1.06 if tier == 2 else 1.0)
	if not reduced:
		var lunge_dur_ms: int = _scale_beat_ms(140 if tier == 0 else (260 + tier * 30)) + tier3_charge_ms
		_trigger_portrait_lunge(
			caster_side,
			dir_sign * lunge_px * speed_amp,
			-dir_sign * pullback_px * speed_amp,
			lunge_dur_ms,
			tier3_charge_ms,
			surge_s
		)
		var is_dash_arch: bool = archetype in [
			"single_slash",
			"cross_x_cleave",
			"triple_flurry",
			"spear_pierce",
			"crescent_wave",
			"sword_rain_barrage",
			"phoenix_sweep",
			"gale_vortex",
			"spirit_beast_swoop",
		]
		if _speed < 3.5 and (is_dash_arch or absf(lunge_px) >= 12.0):
			_spawn_portrait_afterimage(caster_side, Vector2(dir_sign * lunge_px * speed_amp, 0.0), tint)

	# Compute impact-synced hit-stop & Duel Scroll shake (zero under reduced_motion or 4x)
	# and schedule them in _pending_impacts to fire on the EXACT arrival frame (strike_arrival_ms).
	var eff_hs_sec: float = 0.0
	var eff_shake_px: float = 0.0
	var eff_shake_dur: float = 0.16 + float(tier) * 0.045
	if not reduced and _speed < 3.5:
		if hs_base_ms > 0:
			var eff_hs_ms: int = int(round(float(hs_base_ms) * (0.55 if _speed >= 1.75 else 1.0)))
			eff_hs_sec = float(eff_hs_ms) / 1000.0
		if shake_px > 0.0:
			eff_shake_px = shake_px * (0.65 if _speed >= 1.75 else 1.0)

	var impact_delay_sec: float = maxf(0.0, float(strike_arrival_ms) / 1000.0)
	_pending_impacts.append({
		"delay_sec": impact_delay_sec,
		"target_side": target_side,
		"dir_sign": dir_sign,
		"struck_side_dir": struck_side_dir,
		"tint": tint,
		"core_col": bright_core,
		"shadow_col": shadow_col,
		"target_pt": target_pt,
		"tier": tier,
		"hit_stop_sec": eff_hs_sec,
		"shake_px": eff_shake_px,
		"shake_dur": eff_shake_dur,
		"recoil_px": recoil_px * speed_amp,
		"tilt_deg": tilt_deg * speed_amp,
		"recoil_dur_ms": _scale_beat_ms(190 if tier == 0 else (240 + tier * 35)),
		"should_flash": should_flash,
		"flash_allowed": flash_allowed,
		"bloom_size": bloom_size,
		"bloom_opacity": bloom_opacity * (0.55 if used_flipbook else 1.0),
		"bloom_ms": _scale_beat_ms(bloom_raw_ms),
		"shock_veil_ms": _scale_beat_ms(380 if tier == 2 else 480),
		"impact_flipbook": "" if used_flipbook else _resolve_impact_flipbook_fallback(art_id, element, archetype, str(sig.get("impact_flipbook", "")).strip_edges()),
		"impact_style": str(sig.get("impact_style", "")).strip_edges(),
		"prop_id": str(sig.get("prop_id", "")).strip_edges(),
		"s_eff": tier_scale,
		"energy_boost": energy_boost,
		"element": element,
		"art_id": art_id,
		"ward_intercept": ward_intercept,
	})

	# Boss Calamity Climax Accent: Tier-2/3 arts OR every 3rd cast in Phase 2 layers a boss-tinted
	# descending heaven bolt pillar + bespoke boss 4x4 additive flipbook over the target.
	if (
		not boss_theme.is_empty()
		and art_id != "tribulation_strike"
		and (tier >= 2 or (int(boss_theme.get("phase", 1)) >= 2 and (boss_cast_count % 3) == 0))
	):
		var b_pri: Color = boss_theme["primary"] as Color
		var b_core: Color = boss_theme["core"] as Color
		_spawn_trib_bolt_pillar(
			target_pt,
			b_pri,
			b_core,
			maxf(0.0, impact_delay_sec - 0.06),
			_scale_beat_ms(380),
			0.88
		)
		beats_scheduled += 1
		var b_fb: String = str(boss_theme.get("flipbook", "")).strip_edges()
		if b_fb != "":
			var fb_acc: Dictionary = _spawn_trib_boss_flipbook(
				b_fb, target_side, target_pt, b_pri, b_core, impact_delay_sec, 720, 300.0
			)
			if bool(fb_acc.get("ok", false)):
				used_flipbook = true
				beats_scheduled += 1

	if beats_scheduled == 0:
		min_scheduled_ms = 0
	_active_proj_ctx = prev_proj_ctx

	var exec_out := {
		"tier": tier,
		"archetype": archetype,
		"cast_role": "attack",
		"beats_scheduled": beats_scheduled,
		"clamped_min_ms": min_scheduled_ms,
		"domain_takeover": domain_takeover,
		"strike_arrival_ms": strike_arrival_ms,
		"tier_scale": tier_scale,
		"bloom_size": bloom_size,
		"target_pt": target_pt,
		"ward_intercept": ward_intercept,
		"used_flipbook": used_flipbook,
	}
	if basic_choreo_used != "":
		exec_out["basic_choreography"] = basic_choreo_used
	return exec_out


func _execute_non_attack_recipe(
	art_id: String,
	recipe: Dictionary,
	cast_role: String,
	caster_side: String,
	target_side: String,
	meta: Dictionary,
	tier: int,
	archetype: String
) -> Dictionary:
	var fb_cfg: Dictionary = _resolve_flipbook_cfg(recipe, meta)
	var has_flipbook: bool = not fb_cfg.is_empty() and _load_flipbook_texture(str(fb_cfg.get("path", ""))) != null
	var used_flipbook: bool = false

	var element: String = str(recipe.get("element", meta.get("element", "phys")))
	var pal: Dictionary = _resolve_recipe_palette(recipe, meta, caster_side)
	var tint: Color = pal["primary"] as Color
	var core_col: Color = pal["highlight"] as Color
	var shadow_col: Color = pal["shadow"] as Color
	var used_icon_palette: bool = bool(pal.get("used_icon_palette", false))
	var bright_core: Color = core_col if used_icon_palette else core_col.lerp(_COLOR_IVORY, 0.35)
	var art_icon: Texture2D = _resolve_art_icon_texture(recipe, meta)
	var sig: Dictionary = recipe.get("signature", {}) as Dictionary if recipe.get("signature") is Dictionary else {}
	var boss_theme_na: Dictionary = _active_trib_boss_theme(caster_side)
	var na_proj_key: String = str(sig.get("projectile_sprite", "")).strip_edges()
	if not boss_theme_na.is_empty():
		var na_cnt: int = int(boss_theme_na.get("cast_counter", 0)) + 1
		boss_theme_na["cast_counter"] = na_cnt
		var np_pri: String = str(boss_theme_na.get("projectile_sprite", "")).strip_edges()
		var np_sec: String = str(boss_theme_na.get("secondary_projectile", "")).strip_edges()
		if np_pri != "" or np_sec != "":
			na_proj_key = np_pri if ((na_cnt % 2) == 1 or np_sec == "") else np_sec
	var prev_proj_ctx: Dictionary = _active_proj_ctx
	_active_proj_ctx = {
		"sprite_key": na_proj_key,
		"element": element,
		"tier": tier,
		"volley_count": clampi(int(sig.get("projectile_count", 1)), 1, 11),
		"caster_side": caster_side,
	}
	var sig_prop_id: String = str(sig.get("prop_id", "")).strip_edges()
	var sig_prop_path: String = _prop_path_for_id(sig_prop_id) if sig_prop_id != "" else ""
	var sig_rig: String = str(sig.get("support_rig", "")).strip_edges()
	var sig_imp_fb: String = str(sig.get("impact_flipbook", "")).strip_edges()
	var sig_heal_fb: String = str(sig.get("heal_flipbook", "")).strip_edges()
	var reduced: bool = _effective_reduced_motion()
	var dir_sign: float = 1.0 if caster_side == "A" else -1.0
	var tp: Dictionary = _tier_profile(tier, false, recipe)
	var tier_scale: float = float(tp["tier_scale"])

	var caster_rect: Rect2 = _portrait_local_rect(caster_side)
	var caster_center: Vector2 = caster_rect.get_center()
	var caster_scale: float = _portrait_scale_ratio(caster_side)
	var anchor_pt: Vector2 = caster_center

	var beats_scheduled: int = 0
	var min_scheduled_ms: int = 999999
	var domain_takeover: bool = false
	var arrival_ms: int = _scale_delay_ms(140)
	var bloom_size: float = float(tp["bloom_size"]) * 0.72

	# Tier 2+: delicate qi-thread connecting FormationBoard slot to caster portrait.
	if tier >= 2 and meta.has("slot_global_center") and meta["slot_global_center"] is Vector2:
		var spark_ms: int = _scale_beat_ms(260)
		_spawn_qi_spark(meta["slot_global_center"] as Vector2, caster_side, tint, core_col, shadow_col, spark_ms)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, spark_ms)

	# Tier 1 & Tier 2 (and Tier 0 when flipbook active): Framed 36x36 painted icon callout beside caster's shoulder.
	# Tier 0 (non-flipbook): Compact 28x28 framed art icon pip beside caster portrait.
	if tier == 1 or tier == 2 or (tier == 0 and has_flipbook):
		var rib_raw: int = maxi(520 if tier <= 1 else 580, int(recipe.get("duration_ms", 560 if tier <= 1 else 620)))
		var rib_ms: int = _scale_beat_ms(rib_raw)
		_spawn_calligraphy_ribbon(str(meta.get("art_name", art_id)), tint, shadow_col, caster_side, rib_ms, art_icon)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, rib_ms)
	elif tier == 0 and art_icon != null:
		var pip_ms: int = _scale_beat_ms(580)
		_spawn_tier0_art_pip(caster_side, art_icon, tint, shadow_col, pip_ms)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, pip_ms)
	elif tier >= 3:
		var dom_total_ms: int = _scale_beat_ms(clampi(maxi(int(recipe.get("duration_ms", 950)), 1560), 1450, 1850))
		_spawn_domain_wash(str(recipe.get("domain_mask", "")), tint, core_col, shadow_col, element, 0, dom_total_ms)
		domain_takeover = true
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, dom_total_ms)
		var cut_ms: int = _scale_beat_ms(clampi(int(round(float(dom_total_ms) * 0.68)), 880, 1320))
		_spawn_cutin_banner(
			str(meta.get("art_name", art_id)),
			str(meta.get("caster_name", "")),
			tint,
			core_col,
			caster_side,
			_scale_delay_ms(45),
			cut_ms,
			art_icon
		)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, cut_ms)

	var should_flash: bool = tier >= 1
	var flash_allowed: bool = _try_consume_flash_slot() if should_flash else false

	# Tier-1 (strong signature arts), Tier-2 & Tier-3 Casting Formation for support/stance/heal/cleanse/curse arts.
	if tier >= 1:
		var na_origin: Vector2 = _portrait_facing_edge(caster_side) if cast_role == "debuff_curse" else caster_center
		var na_form: Dictionary = _spawn_grand_cast_formation(
			caster_side,
			target_side,
			tier,
			cast_role,
			archetype,
			sig,
			art_id,
			na_origin,
			tint,
			bright_core,
			shadow_col,
			dir_sign,
			meta.has("tier_override") and int(recipe.get("tier", -1)) != tier
		)
		beats_scheduled += int(na_form.get("count", 0))
		min_scheduled_ms = mini(min_scheduled_ms, int(na_form.get("min_ms", 999999)))
		if tier >= 3 and cast_role != "debuff_curse":
			var na_stage_h: float = maxf(240.0, _stage_size().y)
			var na_ring_diam: float = 780.0 * clampf(caster_scale, 0.72, 1.25)
			_spawn_ink_ring(
				caster_center,
				caster_center,
				tint.lerp(bright_core, 0.30),
				bright_core,
				na_ring_diam,
				3.0,
				0.056,
				float(_scale_delay_ms(80)) / 1000.0,
				_scale_beat_ms(520),
				0.32 if reduced else 0.86
			)
			beats_scheduled += 1
			if not reduced and _speed < 3.5 and flash_allowed and na_stage_h > 0.0:
				_trigger_impact_flash(55, 0.28)

	if has_flipbook:
		if cast_role == "debuff_curse":
			var origin_pt_fb: Vector2 = _portrait_facing_edge(caster_side)
			var foe_center_fb: Vector2 = _portrait_local_center(target_side)
			anchor_pt = foe_center_fb
			var foe_scale_fb: float = _portrait_scale_ratio(target_side)
			var curse_tint_fb: Color = tint if (_colourblind or used_icon_palette) else tint.lerp(palette_color_for("dark"), 0.42)
			var curse_core_fb: Color = bright_core
			var curse_shadow_fb: Color = _COLOR_INK_BG.lerp(curse_tint_fb, 0.34)
			var with_proj_c: bool = bool(fb_cfg.get("with_projectile", true))
			var arrive_sec_fb: float = 0.0
			if with_proj_c:
				var c_flight_ms: int = _scale_flight_ms(340)
				arrival_ms = int(round(float(c_flight_ms) * 0.78))
				arrive_sec_fb = float(arrival_ms) / 1000.0
				if not reduced:
					_trigger_portrait_lunge(caster_side, dir_sign * (float(tp["lunge_px"]) * 0.45), -dir_sign * 2.5, _scale_beat_ms(260), 0)
				_trigger_portrait_hero_glow(caster_side, curse_tint_fb, float(_scale_beat_ms(400)) / 1000.0, 0.68)
				var mid_c: Vector2 = origin_pt_fb.lerp(foe_center_fb, 0.50) + Vector2(0.0, -42.0 * foe_scale_fb)
				_spawn_energy_bolt(
					3,
					origin_pt_fb,
					mid_c,
					foe_center_fb,
					Vector2(134.0, 96.0) * clampf(tier_scale, 0.88, 1.38),
					curse_shadow_fb,
					curse_tint_fb,
					curse_core_fb,
					0.0,
					c_flight_ms,
					0.94,
					1,
					1.08 + float(tier) * 0.14,
					0
				)
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, c_flight_ms)
			else:
				arrival_ms = _scale_delay_ms(90)
				arrive_sec_fb = float(arrival_ms) / 1000.0
			var fb_c_res: Dictionary = _spawn_flipbook_beat(fb_cfg, target_side, tier, curse_tint_fb, arrive_sec_fb, 0.0)
			if bool(fb_c_res.get("ok", false)):
				used_flipbook = true
				var fb_c_dur: int = int(fb_c_res.get("duration_ms", MIN_BEAT_MS))
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, fb_c_dur)
				var chill_shake_fb: float = 0.0
				if not reduced and _speed < 3.5 and tier >= 2:
					chill_shake_fb = (1.8 if tier == 2 else 2.8) * (0.65 if _speed >= 1.75 else 1.0)
				_pending_impacts.append({
					"delay_sec": arrive_sec_fb,
					"target_side": target_side,
					"dir_sign": dir_sign,
					"struck_side_dir": -1.0 if target_side == "B" else 1.0,
					"tint": curse_tint_fb,
					"core_col": curse_core_fb,
					"target_pt": foe_center_fb,
					"tier": tier,
					"hit_stop_sec": 0.0,
					"shake_px": chill_shake_fb,
					"shake_dur": 0.18,
					"recoil_px": 0.0,
					"tilt_deg": 0.0,
					"recoil_dur_ms": 0,
					"should_flash": should_flash,
					"flash_allowed": false,
					"bloom_size": (128.0 + float(tier) * 14.0) * foe_scale_fb,
					"bloom_opacity": 0.22 if reduced else 0.40,
					"bloom_ms": _scale_beat_ms(300),
					"no_shock_veil": true,
					"hero_glow_strength": 0.65,
					"hero_glow_dur": float(fb_c_dur) / 1000.0,
				})
		else:
			# Pure self-cast 4x4 Flipbook on caster_side (no duplicate Path-2 lotus/bagua/sword-fan/bell rig stacked).
			var y_off_fb: float = 0.08 if (cast_role == "self_heal" and not bool(fb_cfg.get("behind_portrait", false))) else 0.0
			var fb_s_res: Dictionary = _spawn_flipbook_beat(fb_cfg, caster_side, tier, tint, 0.0, y_off_fb)
			if bool(fb_s_res.get("ok", false)):
				used_flipbook = true
				var fb_s_dur: int = int(fb_s_res.get("duration_ms", MIN_BEAT_MS))
				if not reduced:
					_trigger_portrait_lift(caster_side, 7.0 + float(tier) * 1.1, _scale_beat_ms(460))
				_trigger_portrait_hero_glow(caster_side, tint, float(fb_s_dur) / 1000.0, 0.85 if flash_allowed else 0.55)
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, fb_s_dur)

	if used_flipbook:
		if beats_scheduled == 0:
			min_scheduled_ms = 0
		_active_proj_ctx = prev_proj_ctx
		return {
			"tier": tier,
			"archetype": archetype,
			"cast_role": cast_role,
			"beats_scheduled": beats_scheduled,
			"clamped_min_ms": min_scheduled_ms,
			"domain_takeover": domain_takeover,
			"strike_arrival_ms": arrival_ms,
			"tier_scale": tier_scale,
			"bloom_size": bloom_size,
			"target_pt": anchor_pt,
			"ward_intercept": false,
			"used_flipbook": true,
		}

	var heal_flipbook_used: String = ""
	var support_rig_used: String = sig_rig
	match cast_role:
		"self_buff":
			var fan_ms: int = _scale_beat_ms(840 + tier * 100)
			var ring_ms: int = _scale_beat_ms(520 + tier * 70)
			var prop_ms: int = _scale_beat_ms(740 + tier * 90)
			var prop_cnt: int = clampi(14 + tier * 2, 14, 20)
			var gold_tint: Color = tint if _colourblind else tint.lerp(_COLOR_BRASS, 0.36)
			if not reduced:
				_trigger_portrait_lift(caster_side, 7.5 + float(tier) * 1.25, _scale_beat_ms(460))
			_trigger_portrait_hero_glow(caster_side, gold_tint, float(fan_ms) / 1000.0, 1.05 if flash_allowed else 0.68)
			play_buff_ignite(caster_side, gold_tint, bright_core)
			# 1. Exact matched painted Xianxia support rig from signature.support_rig (all 11 buff/stance rigs, 0% face overlap!).
			var eff_rig_b: String = sig_rig if sig_rig != "" else "sword_fan"
			support_rig_used = eff_rig_b
			var rig_beats_b: int = _spawn_support_rig_assembly(eff_rig_b, caster_side, gold_tint, bright_core, shadow_col, 0.0, fan_ms, tier, sig_prop_path)
			# 2. Concentric ascending golden calligraphic rings framing the empowered cultivator.
			_spawn_ink_ring(
				caster_center + Vector2(0.0, 18.0),
				caster_center + Vector2(0.0, -24.0),
				tint,
				bright_core,
				(192.0 + float(tier) * 20.0) * caster_scale,
				2.0,
				0.068,
				0.04,
				ring_ms,
				0.56 if reduced else 0.90
			)
			_spawn_ink_ring(
				caster_center + Vector2(0.0, 8.0),
				caster_center + Vector2(0.0, -32.0),
				gold_tint,
				bright_core,
				(236.0 + float(tier) * 20.0) * caster_scale,
				2.0,
				0.056,
				float(_scale_delay_ms(95)) / 1000.0,
				_scale_beat_ms(480 + tier * 60),
				0.48 if reduced else 0.80
			)
			# 3. Ascending signature prop + star_spark surge + GPU spark shower.
			var n_runes: int = prop_cnt / 2
			var n_stars: int = prop_cnt - n_runes
			var primary_buff_prop: String = sig_prop_path if sig_prop_path != "" else PROP_TEX_RUNE_MOTE
			_spawn_rising_portrait_props(caster_side, primary_buff_prop, "buff_rune", n_runes, tint, bright_core, 0.04, prop_ms, 18.0, 28.0, 0.95)
			_spawn_rising_portrait_props(caster_side, PROP_TEX_STAR_SPARK, "buff_star", n_stars, gold_tint, bright_core, 0.06, prop_ms, 16.0, 28.0, 0.96)
			if not reduced:
				var buff_motes: Array[Dictionary] = _build_element_motes(caster_center + Vector2(0.0, caster_rect.size.y * 0.25), element, gold_tint, 14 + tier * 3, dir_sign, true)
				_spawn_mote_burst(buff_motes, "star", gold_tint, bright_core, 0.04, prop_ms, 0.90, "vfx_stage", shadow_col)
			_spawn_gpu_particles(
				caster_center + Vector2(0.0, caster_rect.size.y * 0.34),
				18 + tier * 4,
				0.70,
				0.05,
				bright_core,
				gold_tint,
				Vector2(0.0, -1.0),
				42.0,
				55.0,
				140.0,
				Vector2(0.0, -56.0),
				0.28,
				0.60,
				caster_rect.size.x * 0.48,
				0.58
			)
			# 4. Tier-3 bespoke ultimate climax flipbook (additive aura halo at lower/outer portrait).
			if tier >= 3 and sig_imp_fb != "":
				var t3_b_stage_h: float = maxf(240.0, _stage_size().y)
				var t3_b_cfg := {
					"path": sig_imp_fb,
					"cols": 4,
					"rows": 4,
					"duration_ms": 820,
					"size_px": 390.0,
					"max_size_px": t3_b_stage_h * 0.90,
					"behind_portrait": false,
					"keep_natural_color": not _colourblind,
					"anchor_pos": Vector2(caster_center.x, caster_rect.end.y - 24.0 * caster_scale),
					"node_name": "VfxImpactFlipbook",
					"opacity": 0.94,
					"additive": true,
				}
				var t3_b_res: Dictionary = _spawn_flipbook_beat(t3_b_cfg, caster_side, tier, tint, float(_scale_delay_ms(75)) / 1000.0, 0.0)
				if bool(t3_b_res.get("ok", false)):
					used_flipbook = true
					beats_scheduled += 1
			beats_scheduled += 4 + rig_beats_b + prop_cnt
			min_scheduled_ms = mini(min_scheduled_ms, mini(ring_ms, fan_ms))

		"self_stance":
			var st_ring_ms: int = _scale_beat_ms(560 + tier * 70)
			var st_prop_ms: int = _scale_beat_ms(760 + tier * 80)
			var st_prop_cnt: int = clampi(14 + tier * 2, 14, 18)
			var base_rim_pt := Vector2(caster_center.x, caster_rect.end.y - 14.0 * caster_scale)
			if not reduced:
				var st_surge: float = 1.12 if tier >= 3 else (1.06 if tier == 2 else 1.0)
				_trigger_portrait_lift(caster_side, 6.5 + float(tier) * 1.0, _scale_beat_ms(420), st_surge)
			_trigger_portrait_hero_glow(caster_side, tint, float(st_ring_ms) / 1000.0, 0.96 if flash_allowed else 0.62)
			play_buff_ignite(caster_side, tint, bright_core)
			# 1. Mount Portrait-Frame-Native Bottom-Edge Elemental Stance Bed + Frame-Corner Emblems (ZERO behind-portrait circles!).
			sync_stance_state(caster_side, true, tint, bright_core, element)
			# 1b. Pair with exact matched painted Xianxia support rig from signature.support_rig (0% face overlap!).
			var rig_beats_s: int = 0
			if sig_rig != "":
				rig_beats_s = _spawn_support_rig_assembly(sig_rig, caster_side, tint, bright_core, shadow_col, 0.0, _scale_beat_ms(780 + tier * 90), tier, sig_prop_path)
			# 2. Crisp expanding bottom-base elemental ripple strictly along the bottom rim (0% face overlap).
			_spawn_ink_ring(
				base_rim_pt,
				base_rim_pt + Vector2(0.0, -10.0 * caster_scale),
				tint,
				bright_core,
				(192.0 + float(tier) * 16.0) * caster_scale,
				2.0,
				0.058,
				0.0,
				st_ring_ms,
				0.52 if reduced else 0.88
			)
			# 3. 14-18 upward-drifting signature props (`sig.prop_id` or elemental fallback).
			var elem_prop: String = sig_prop_path if sig_prop_path != "" else _element_prop_for_stance(element)
			var elem_cnt: int = maxi(10, int(round(float(st_prop_cnt) * 0.72)))
			var rune_cnt: int = maxi(4, st_prop_cnt - elem_cnt)
			_spawn_rising_portrait_props(caster_side, elem_prop, "stance_elem", elem_cnt, tint, bright_core, 0.0, st_prop_ms, 18.0, 28.0, 0.95)
			_spawn_rising_portrait_props(caster_side, PROP_TEX_RUNE_MOTE, "stance_rune", rune_cnt, tint.lerp(_COLOR_BRASS, 0.30), bright_core, 0.04, st_prop_ms, 16.0, 24.0, 0.90)
			# 4. Tier-3 bespoke ultimate climax flipbook at cast climax!
			if tier >= 3 and sig_imp_fb != "":
				var t3_s_stage_h: float = maxf(240.0, _stage_size().y)
				var t3_s_cfg := {
					"path": sig_imp_fb,
					"cols": 4,
					"rows": 4,
					"duration_ms": 840,
					"size_px": 395.0,
					"max_size_px": t3_s_stage_h * 0.90,
					"behind_portrait": false,
					"keep_natural_color": not _colourblind,
					"anchor_pos": base_rim_pt,
					"node_name": "VfxImpactFlipbook",
					"opacity": 0.94,
					"additive": true,
				}
				var t3_s_res: Dictionary = _spawn_flipbook_beat(t3_s_cfg, caster_side, tier, tint, float(_scale_delay_ms(70)) / 1000.0, 0.0)
				if bool(t3_s_res.get("ok", false)):
					used_flipbook = true
					beats_scheduled += 1
			beats_scheduled += 3 + rig_beats_s + st_prop_cnt
			min_scheduled_ms = mini(min_scheduled_ms, mini(st_ring_ms, st_prop_ms))

		"self_heal":
			var hl_fb_path: String = (
				sig_heal_fb if (sig_heal_fb != "" and _load_flipbook_texture(sig_heal_fb) != null)
				else resolve_heal_flipbook_path(art_id, element, archetype)
			)
			var hl_fb_ms: int = 1250 + tier * 90
			var hl_ring_ms: int = _scale_beat_ms(560 + tier * 60)
			var hl_prop_ms: int = _scale_beat_ms(820 + tier * 70)
			var heal_tint: Color = tint if (_colourblind or used_icon_palette) else tint.lerp(palette_color_for("heal"), 0.32)
			var heal_core: Color = bright_core.lerp(_COLOR_IVORY, 0.42)
			var heal_base_pt := Vector2(caster_center.x, caster_rect.end.y - 18.0 * caster_scale)
			if not reduced:
				var hl_surge: float = 1.12 if tier >= 3 else (1.06 if tier == 2 else 1.0)
				_trigger_portrait_lift(caster_side, 6.8 + float(tier) * 1.0, _scale_beat_ms(480), hl_surge)
			_trigger_portrait_hero_glow(caster_side, heal_tint.lerp(_COLOR_BRASS_INNER, 0.24), float(_scale_beat_ms(hl_fb_ms)) / 1000.0, 0.92 if flash_allowed else 0.62)
			play_buff_ignite(caster_side, heal_tint, heal_core)
			# 1. Lush 4x4 Painterly Heal Flipbook (all 8 heal_*.webp sheets) anchored strictly at portrait bottom-center (0% face overlap!).
			var hl_fb_cfg := {
				"path": hl_fb_path,
				"cols": 4,
				"rows": 4,
				"duration_ms": hl_fb_ms,
				"size_px": 225.0 + float(tier) * 14.0,
				"behind_portrait": false,
				"keep_natural_color": not _colourblind,
				"anchor_pos": heal_base_pt,
				"node_name": "VfxHealFlipbook_" + caster_side,
				"opacity": 0.96,
			}
			var hl_fb_res: Dictionary = _spawn_flipbook_beat(hl_fb_cfg, caster_side, tier, heal_tint, 0.0, 0.0)
			var hl_actual_ms: int = int(hl_fb_res.get("duration_ms", _scale_beat_ms(hl_fb_ms)))
			if bool(hl_fb_res.get("ok", false)):
				used_flipbook = true
				heal_flipbook_used = hl_fb_path
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, hl_actual_ms)
			# 1b. Tier-3 heals ALSO play their bespoke t3_<art_id>.webp as an additive climax aura halo at lower portrait!
			if tier >= 3 and sig_imp_fb != "":
				var t3_h_stage_h: float = maxf(240.0, _stage_size().y)
				var t3_h_cfg := {
					"path": sig_imp_fb,
					"cols": 4,
					"rows": 4,
					"duration_ms": 920,
					"size_px": 390.0,
					"max_size_px": t3_h_stage_h * 0.90,
					"behind_portrait": false,
					"keep_natural_color": not _colourblind,
					"anchor_pos": heal_base_pt + Vector2(0.0, -8.0 * caster_scale),
					"node_name": "VfxImpactFlipbook",
					"opacity": 0.92,
					"additive": true,
				}
				var t3_h_res: Dictionary = _spawn_flipbook_beat(t3_h_cfg, caster_side, tier, heal_tint, float(_scale_delay_ms(120)) / 1000.0, 0.0)
				if bool(t3_h_res.get("ok", false)):
					beats_scheduled += 1
			# 2. Soft bottom-rim concentric ink ripple.
			_spawn_ink_ring(
				heal_base_pt,
				heal_base_pt + Vector2(0.0, -20.0 * caster_scale),
				heal_tint,
				heal_core,
				(186.0 + float(tier) * 16.0) * caster_scale,
				2.0,
				0.056,
				0.04,
				hl_ring_ms,
				0.48 if reduced else 0.80
			)
			# 3. Soft rising dew / vitality sparkles matched to signature.prop_id (fallback to heal theme).
			var hl_stars: int = 8 + tier * 2
			var hl_accent_prop: String = (
				sig_prop_path if sig_prop_path != ""
				else (PROP_TEX_WATER_SPLASH if hl_fb_path == FLIPBOOK_HEAL_SPRING
				else (PROP_TEX_LOTUS_PETAL if hl_fb_path == FLIPBOOK_HEAL_LOTUS else PROP_TEX_STAR_SPARK))
			)
			_spawn_rising_portrait_props(caster_side, PROP_TEX_STAR_SPARK, "heal_dew", hl_stars, heal_tint.lerp(_COLOR_BRASS_INNER, 0.44), heal_core, 0.05, hl_prop_ms, 14.0, 22.0, 0.92)
			if hl_accent_prop != PROP_TEX_STAR_SPARK:
				_spawn_rising_portrait_props(caster_side, hl_accent_prop, "heal_accent", 5 + tier, heal_tint, heal_core, 0.08, hl_prop_ms, 16.0, 26.0, 0.90)
			_spawn_gpu_particles(
				heal_base_pt,
				12 + tier * 3,
				0.74,
				0.04,
				heal_core,
				heal_tint.lerp(_COLOR_BRASS_INNER, 0.36),
				Vector2(0.0, -1.0),
				46.0,
				36.0,
				96.0,
				Vector2(0.0, -44.0),
				0.22,
				0.50,
				caster_rect.size.x * 0.42,
				0.44
			)
			beats_scheduled += 3 + hl_stars + (5 + tier if hl_accent_prop != PROP_TEX_STAR_SPARK else 0)
			min_scheduled_ms = mini(min_scheduled_ms, mini(hl_actual_ms, hl_ring_ms))

		"self_cleanse":
			var cl_rig_ms: int = _scale_beat_ms(760 + tier * 80)
			var clean_tint: Color = tint if _colourblind else tint.lerp(_COLOR_BRASS_INNER, 0.48)
			if not reduced:
				_trigger_portrait_lift(caster_side, 7.2 + float(tier) * 1.1, _scale_beat_ms(420))
			_trigger_portrait_hero_glow(caster_side, clean_tint, float(cl_rig_ms) / 1000.0, 1.04 if flash_allowed else 0.68)
			# Branch cleanly on signature.support_rig (temple_bell, jade_vine, effigy_burn, spring_rain, needle_draw) — ALL shatter latched chains!
			var eff_cl_rig: String = sig_rig if sig_rig != "" else "temple_bell"
			support_rig_used = eff_cl_rig
			var cl_beats: int = _spawn_cleanse_rig_by_key(eff_cl_rig, caster_side, tint, bright_core, shadow_col, cl_rig_ms, tier, sig_prop_path)
			beats_scheduled += cl_beats
			min_scheduled_ms = mini(min_scheduled_ms, cl_rig_ms)

		"debuff_curse":
			var origin_pt: Vector2 = _portrait_facing_edge(caster_side)
			var foe_pt: Vector2 = _portrait_random_hit_point(target_side, false, 0.78)
			anchor_pt = foe_pt
			var foe_center: Vector2 = _portrait_local_center(target_side)
			var foe_scale: float = _portrait_scale_ratio(target_side)
			var curse_flight_ms: int = int(round(float(_scale_flight_ms(380)) * 1.15))
			var arrive_sec: float = float(curse_flight_ms) * 0.00074
			arrival_ms = int(round(float(curse_flight_ms) * 0.74))
			var stream_cnt: int = clampi(3 + tier, 3, 5)
			var curse_tint: Color = tint if (_colourblind or used_icon_palette) else tint.lerp(palette_color_for("dark"), 0.42)
			var curse_core: Color = bright_core
			var curse_shadow: Color = _COLOR_INK_BG.lerp(curse_tint, 0.34)
			if not reduced:
				_trigger_portrait_lunge(caster_side, dir_sign * (float(tp["lunge_px"]) * 0.45), -dir_sign * 2.5, _scale_beat_ms(260), 0)
			_trigger_portrait_hero_glow(caster_side, curse_tint, float(_scale_beat_ms(400)) / 1000.0, 0.68)

			# 1. Multi-directional creeping curse assault: 3-5 twisting S-curve & orbital-spiral dark-crimson/violet hex streams!
			for i in stream_cnt:
				var sgn: float = -1.0 if (i % 2 == 0) else 1.0
				var wave_amp: float = (64.0 + float(i) * 24.0) * sgn
				var hit_i: Vector2 = foe_pt if i == 0 else _portrait_random_hit_point(target_side, false, 0.80)
				var launch_i: Vector2 = origin_pt + Vector2(0.0, sgn * (16.0 + float(i) * 8.0))
				var c1 := Vector2(lerpf(launch_i.x, hit_i.x, 0.34), lerpf(launch_i.y, hit_i.y, 0.34) + wave_amp)
				var c2 := Vector2(lerpf(launch_i.x, hit_i.x, 0.68), lerpf(launch_i.y, hit_i.y, 0.68) - wave_amp * 0.88)
				var dt_i: float = float(i * _scale_delay_ms(48)) / 1000.0
				if i % 2 == 1:
					_spawn_energy_bolt_spiral(
						3,
						foe_center,
						hit_i,
						(142.0 + float(i) * 24.0) * foe_scale,
						(PI if target_side == "B" else 0.0) + sgn * (0.75 + float(i) * 0.35),
						sgn * (TAU * 0.62),
						Vector2(120.0, 92.0) * clampf(tier_scale, 0.88, 1.38),
						curse_shadow,
						curse_tint,
						curse_core,
						dt_i,
						curse_flight_ms,
						0.92,
						1,
						1.08 + float(tier) * 0.14,
						0
					)
				else:
					_spawn_energy_bolt_cubic(
						3,
						launch_i,
						c1,
						c2,
						hit_i,
						Vector2(126.0, 96.0) * clampf(tier_scale, 0.88, 1.38),
						curse_shadow,
						curse_tint,
						curse_core,
						dt_i,
						curse_flight_ms,
						0.94,
						1,
						1.08 + float(tier) * 0.14,
						0
					)
				var p_tex_c: String = sig_prop_path if (sig_prop_path != "" and i % 2 == 0) else (PROP_TEX_SOUL_WISP if (i % 2 == 0) else PROP_TEX_RUNE_MOTE)
				_spawn_prop_stream(
					p_tex_c,
					"curse_hex_%d" % i,
					4,
					launch_i,
					c1.lerp(c2, 0.5),
					hit_i,
					curse_tint,
					curse_core,
					dt_i,
					curse_flight_ms,
					0.96,
					0.52,
					20.0,
					30.0
				)
				beats_scheduled += 5

			# 2. On arrival: Branch cleanly on signature.support_rig (iron_chains, hex_seal, curse_lantern, crimson_thorn_bind)!
			var chain_ms: int = _scale_beat_ms(760 + tier * 100)
			var hex_ms: int = _scale_beat_ms(580 + tier * 70)
			var eff_cur_rig: String = sig_rig if sig_rig != "" else "iron_chains"
			support_rig_used = eff_cur_rig
			var cur_rig_beats: int = _spawn_curse_rig_by_key(eff_cur_rig, target_side, curse_tint, curse_core, curse_shadow, arrive_sec, chain_ms, tier, sig_prop_path)
			_spawn_ink_ring(
				foe_center,
				foe_center,
				curse_tint,
				curse_core,
				(224.0 + float(tier) * 20.0) * foe_scale,
				3.0,
				0.068,
				arrive_sec,
				hex_ms,
				0.58 if reduced else 0.92,
				0.0,
				false,
				true
			)
			var seal_cnt: int = 8 + tier * 2
			var orbit_prop: String = sig_prop_path if sig_prop_path != "" else PROP_TEX_RUNE_MOTE
			_spawn_prop_orbit_ring(orbit_prop, "curse_seal", seal_cnt / 2, foe_center, 62.0 * foe_scale, 108.0 * foe_scale, curse_tint, curse_core, arrive_sec, hex_ms, 0.96, -dir_sign, 0.48, 20.0, 30.0)
			_spawn_prop_orbit_ring(PROP_TEX_SOUL_WISP, "curse_wisp", seal_cnt - seal_cnt / 2, foe_center, 58.0 * foe_scale, 102.0 * foe_scale, curse_tint, curse_core, arrive_sec + 0.04, hex_ms, 0.96, dir_sign, 0.52, 20.0, 32.0)
			_spawn_prop_radial_burst(PROP_TEX_MIST_PUFF, "curse_miasma", 7 + tier, foe_center + Vector2(0.0, -10.0), Vector2(0.0, 0.35), curse_shadow.lerp(curse_tint, 0.55), curse_tint, arrive_sec, chain_ms, 0.88, 0.68, 30.0, 48.0)
			_spawn_mist_particles(
				foe_center + Vector2(0.0, -24.0),
				14 + tier * 3,
				0.74,
				arrive_sec,
				curse_tint,
				curse_shadow,
				Vector2(0.0, 1.0),
				56.0,
				22.0,
				58.0,
				Vector2(0.0, 32.0),
				0.28,
				0.60,
				42.0,
				0.48
			)
			beats_scheduled += 4 + cur_rig_beats + seal_cnt + (7 + tier)
			min_scheduled_ms = mini(min_scheduled_ms, mini(curse_flight_ms, hex_ms))

			# 3. Arrival eerie dark rim-flash, chill glow, and Tier-2/3 curse climax flipbook (zero physical hit-stop / knockback).
			var chill_shake: float = 0.0
			if not reduced and _speed < 3.5 and tier >= 2:
				chill_shake = (1.8 if tier == 2 else 2.8) * (0.65 if _speed >= 1.75 else 1.0)
			_pending_impacts.append({
				"delay_sec": arrive_sec,
				"target_side": target_side,
				"dir_sign": dir_sign,
				"struck_side_dir": -1.0 if target_side == "B" else 1.0,
				"tint": curse_tint,
				"core_col": curse_core,
				"shadow_col": curse_shadow,
				"target_pt": foe_pt,
				"tier": tier,
				"hit_stop_sec": 0.0,
				"shake_px": chill_shake,
				"shake_dur": 0.18,
				"recoil_px": 0.0,
				"tilt_deg": 0.0,
				"recoil_dur_ms": 0,
				"should_flash": should_flash,
				"flash_allowed": false,
				"bloom_size": (146.0 + float(tier) * 18.0) * foe_scale,
				"bloom_opacity": 0.32 if reduced else 0.62,
				"bloom_ms": _scale_beat_ms(340),
				"no_shock_veil": true,
				"hero_glow_strength": 0.72,
				"hero_glow_dur": float(chain_ms) / 1000.0,
				"impact_flipbook": sig_imp_fb,
				"impact_style": str(sig.get("impact_style", "")).strip_edges(),
				"prop_id": sig_prop_id,
				"s_eff": tier_scale,
				"energy_boost": 1.15,
				"element": element,
				"art_id": art_id,
			})

	if beats_scheduled == 0:
		min_scheduled_ms = 0
	_active_proj_ctx = prev_proj_ctx

	return {
		"tier": tier,
		"archetype": archetype,
		"cast_role": cast_role,
		"beats_scheduled": beats_scheduled,
		"clamped_min_ms": min_scheduled_ms,
		"domain_takeover": domain_takeover,
		"strike_arrival_ms": arrival_ms,
		"tier_scale": tier_scale,
		"bloom_size": bloom_size,
		"target_pt": anchor_pt,
		"ward_intercept": false,
		"used_flipbook": used_flipbook,
		"heal_flipbook": heal_flipbook_used,
		"support_rig": support_rig_used,
	}


func _resolve_flipbook_cfg(recipe: Dictionary, meta: Dictionary) -> Dictionary:
	var raw: Variant = meta.get("flipbook_override", null)
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		raw = recipe.get("flipbook", null)
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return {}
	var fb: Dictionary = raw as Dictionary
	if str(fb.get("path", "")).strip_edges() == "":
		return {}
	return fb


func _load_flipbook_texture(raw_path: String) -> Texture2D:
	var clean: String = raw_path.strip_edges()
	if clean == "":
		return null
	if _flipbook_cache.has(clean):
		var cached: Variant = _flipbook_cache[clean]
		if cached is Texture2D:
			return cached as Texture2D
	var tex: Texture2D = _load_external_texture(clean)
	if tex != null:
		if clean.contains("t3_"):
			var t3_keys: Array[String] = []
			for raw_k in _flipbook_cache.keys():
				var k: String = str(raw_k)
				if k.contains("t3_"):
					t3_keys.append(k)
			while t3_keys.size() >= MAX_T3_FLIPBOOK_CACHE:
				var oldest: String = t3_keys.pop_front()
				_flipbook_cache.erase(oldest)
		_flipbook_cache[clean] = tex
	return tex


static func _bolt_mode_for_element(element: String) -> int:
	var el: String = element.strip_edges().to_lower()
	if el in ["ice", "cold", "bang", "metal", "kim", "thunder", "lightning", "loi"]:
		return 2
	if el in ["fire", "hoa", "wind", "phong"]:
		return 1
	if el in ["dark", "darkness", "am", "soul", "chaos", "hon_don", "wood", "moc", "water", "thuy", "blood"]:
		return 3
	return 0


func _spawn_flipbook_beat(
	fb_cfg: Dictionary,
	anchor_side: String,
	tier: int,
	tint: Color,
	delay_sec: float = 0.0,
	y_offset_ratio: float = 0.0
) -> Dictionary:
	var path: String = str(fb_cfg.get("path", "")).strip_edges()
	var tex: Texture2D = _load_flipbook_texture(path)
	if tex == null:
		return {"ok": false, "duration_ms": 0}
	var s: String = _norm_side(anchor_side)
	var c_cols: int = maxi(1, int(fb_cfg.get("cols", 4)))
	var c_rows: int = maxi(1, int(fb_cfg.get("rows", 4)))
	var raw_dur_ms: int = maxi(MIN_BEAT_MS, int(fb_cfg.get("duration_ms", 1200)))
	var clamped_ms: int = _scale_beat_ms(raw_dur_ms)
	var default_sz: float = 250.0 if tier <= 0 else (265.0 if tier == 1 else (285.0 if tier == 2 else 315.0))
	var req_sz: float = float(fb_cfg.get("size_px", 0.0))
	var base_sz: float = req_sz if req_sz > 0.0 else default_sz
	var scale_r: float = _portrait_scale_ratio(s)
	var max_sz_cap: float = float(fb_cfg.get("max_size_px", 440.0))
	var sz: float = clampf(base_sz * scale_r, 120.0, maxf(120.0, max_sz_cap))
	var behind_portrait: bool = bool(fb_cfg.get("behind_portrait", false))
	var keep_natural: bool = bool(fb_cfg.get("keep_natural_color", true))
	var tint_col: Color = Color.WHITE if keep_natural else tint
	var reduced: bool = _effective_reduced_motion()
	var base_op: float = 0.78 if reduced else float(fb_cfg.get("opacity", 0.96))
	var d_sec: float = maxf(0.0, delay_sec)

	var parent: Control = null
	var center_pt: Vector2 = Vector2.ZERO
	var z_idx: int = 1
	var has_explicit_anchor: bool = fb_cfg.has("anchor_pos") and fb_cfg["anchor_pos"] is Vector2
	if behind_portrait:
		var bp: Dictionary = _back_rig_parent(s)
		parent = bp.get("parent") as Control
		var local_to_portrait: bool = bool(bp.get("local_to_portrait", false))
		var rig_rect: Rect2 = _rig_rect_in_parent(s, local_to_portrait)
		center_pt = (fb_cfg["anchor_pos"] as Vector2) if has_explicit_anchor else (rig_rect.get_center() + Vector2(0.0, rig_rect.size.y * y_offset_ratio))
		z_idx = int(bp.get("z_index", 0))
	else:
		parent = _anchor_control("vfx_stage")
		var p_rect: Rect2 = _portrait_local_rect(s)
		center_pt = (fb_cfg["anchor_pos"] as Vector2) if has_explicit_anchor else (p_rect.get_center() + Vector2(0.0, p_rect.size.y * y_offset_ratio))
		z_idx = 1

	var node_name: String = str(fb_cfg.get("node_name", "VfxFlipbook"))
	var use_additive: bool = bool(fb_cfg.get("additive", false))
	var init_el: float = maxf(0.0, float(fb_cfg.get("initial_elapsed", 0.0)))
	var skip_first: bool = bool(fb_cfg.get("skip_first_step", false))
	var dur_sec: float = float(clamped_ms) / 1000.0
	var init_p: float = clampf(init_el / maxf(0.001, dur_sec), 0.0, 1.0)
	var rect: TextureRect = null
	var mat: ShaderMaterial = null
	if parent != null:
		rect = TextureRect.new()
		rect.name = node_name
		rect.texture = tex
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = Vector2(sz, sz)
		rect.pivot_offset = Vector2(sz * 0.5, sz * 0.5)
		rect.position = center_pt - Vector2(sz * 0.5, sz * 0.5)
		rect.z_index = z_idx
		rect.visible = d_sec <= 0.0001
		mat = ShaderMaterial.new()
		mat.shader = SHADER_FLIPBOOK_ADD if use_additive else SHADER_FLIPBOOK
		mat.set_shader_parameter("cols", c_cols)
		mat.set_shader_parameter("rows", c_rows)
		mat.set_shader_parameter("progress", 0.48 if reduced else init_p)
		mat.set_shader_parameter("black_key", float(fb_cfg.get("black_key", 1.0)))
		mat.set_shader_parameter("edge_vignette", float(fb_cfg.get("edge_vignette", 1.0)))
		mat.set_shader_parameter("tint_color", tint_col)
		mat.set_shader_parameter("opacity", base_op)
		rect.material = mat
		parent.add_child(rect)

	var entry: Dictionary = {
		"type": "flipbook",
		"path": path,
		"additive": use_additive,
		"node": rect,
		"mat": mat,
		"delay": d_sec,
		"elapsed": init_el,
		"duration": dur_sec,
		"base_opacity": base_op,
		"behind_portrait": behind_portrait,
	}
	if skip_first:
		entry["skip_first_step"] = true
	_apply_beat_visual(entry, init_p)
	_active_beats.append(entry)
	return {"ok": true, "duration_ms": clamped_ms, "node": rect, "path": path}


func _element_prop_for_stance(element: String) -> String:
	var el: String = element.strip_edges().to_lower()
	if el in ["fire", "hoa"]:
		return PROP_TEX_PHOENIX_FEATHER
	if el in ["wood", "moc", "wind", "phong"]:
		return PROP_TEX_BAMBOO_LEAF
	if el in ["ice", "cold", "bang"]:
		return PROP_TEX_ICE_SHARD
	if el in ["water", "thuy"]:
		return PROP_TEX_WATER_SPLASH
	if el in ["metal", "kim", "light", "quang"]:
		return PROP_TEX_STAR_SPARK
	return PROP_TEX_RUNE_MOTE


func _heal_prop_for_art(art_id: String, element: String) -> String:
	var el: String = element.strip_edges().to_lower()
	var aid_l: String = art_id.strip_edges().to_lower()
	if el in ["water", "thuy"] or aid_l.contains("spring-water") or aid_l.contains("rain") or aid_l.contains("dew") or aid_l.contains("tide"):
		return PROP_TEX_WATER_SPLASH
	if _art_is_pine_bamboo(art_id) or aid_l.contains("banyan") or aid_l.contains("herb") or aid_l.contains("leaf") or aid_l.contains("bark"):
		return PROP_TEX_BAMBOO_LEAF
	return PROP_TEX_LOTUS_PETAL


func _resolve_status_palette(effect_id: String, kind: String, is_buff: bool) -> Dictionary:
	var eid_l: String = effect_id.strip_edges().to_lower()
	var elem: String = "heal" if is_buff else "dark"
	if kind == "cleanse":
		elem = "heal"
	elif kind == "empower":
		elem = "light"
	elif kind == "soul":
		elem = "soul"
	elif kind == "qi_tick":
		elem = "water"
	elif eid_l.contains("burn") or eid_l.contains("fire") or eid_l.contains("hoa") or eid_l.contains("ember") or eid_l.contains("scorch"):
		elem = "fire"
	elif eid_l.contains("frost") or eid_l.contains("cold") or eid_l.contains("ice") or eid_l.contains("chill") or eid_l.contains("bang"):
		elem = "ice"
	elif eid_l.contains("poison") or eid_l.contains("venom") or eid_l.contains("wood") or eid_l.contains("moc") or eid_l.contains("rot"):
		elem = "wood"
	elif eid_l.contains("water") or eid_l.contains("thuy") or eid_l.contains("drunk"):
		elem = "water"
	elif eid_l.contains("earth") or eid_l.contains("tho") or eid_l.contains("sunder"):
		elem = "earth"
	elif eid_l.contains("metal") or eid_l.contains("kim"):
		elem = "metal"
	elif eid_l.contains("thunder") or eid_l.contains("lightning") or eid_l.contains("loi") or eid_l.contains("shock"):
		elem = "thunder"
	elif eid_l.contains("wind") or eid_l.contains("phong"):
		elem = "wind"
	elif eid_l.contains("light") or eid_l.contains("quang") or eid_l.contains("blind"):
		elem = "light"
	elif eid_l.contains("soul") or eid_l.contains("heavy_breath"):
		elem = "soul"
	elif eid_l.contains("blood") or eid_l.contains("bleed"):
		elem = "blood"
	elif eid_l.contains("chaos") or eid_l.contains("hon_don"):
		elem = "chaos"
	elif eid_l.contains("bound") or eid_l.contains("slow") or eid_l.contains("stagnat") or eid_l.contains("curse") or eid_l.contains("dark"):
		elem = "dark"
	var pri: Color = palette_color_for(elem)
	return {
		"element": elem,
		"primary": pri,
		"highlight": pri.lerp(_COLOR_IVORY, 0.72),
		"shadow": _COLOR_INK_BG.lerp(pri, 0.28),
	}


func _spawn_aura_column(
	side: String,
	mode_f: float,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float,
	grow_x: float = 28.0,
	grow_y: float = 32.0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var p_rect: Rect2 = _portrait_local_rect(side).grow_individual(grow_x, grow_y, grow_x, grow_y)
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var seed_f: float = float(_next_seed() % 97) + 1.0
	var reduced: bool = _effective_reduced_motion()

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxAuraColumn"
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.position = p_rect.position
		rect.size = p_rect.size
		rect.pivot_offset = p_rect.size * 0.5
		rect.z_index = 1
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_AURA_COLUMN
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("ink_color", ink_col)
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("mode", clampf(mode_f, 0.0, 3.0))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "aura_column",
		"node": rect,
		"mat": mat,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _is_sky_overhead_art(archetype: String, sig: Dictionary, art_id: String) -> bool:
	var ps: String = str(sig.get("path_style", "")).strip_edges().to_lower()
	if ps == "sky_rain":
		return true
	if art_id == "tribulation_strike":
		return true
	return archetype in [
		"meteor_stone_drop",
		"lightning_pillar",
		"sword_rain_barrage",
		"giant_descending_blade",
		"starlight_constellation_drop",
	]


func _spawn_dao_array(
	center_pt: Vector2,
	diameter_px: float,
	scale_xy: Vector2,
	primary_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	spin_speed: float = 1.0,
	opacity: float = 0.92,
	z_idx: int = 0,
	accent_col: Color = Color(0.95, 0.72, 0.30, 1.0),
	symmetry_n: float = 8.0,
	inner_motif: float = 0.0,
	outer_band_style: float = 0.0,
	ring_count: float = 2.0,
	counter_spin: float = 1.0,
	node_name: String = "VfxDaoArray",
	complexity: float = 0.85,
	sub_circles: float = 0.75
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var sz: float = clampf(diameter_px, 84.0, 440.0)
	var seed_f: float = float(_next_seed() % 97) + 1.0
	var reduced: bool = _effective_reduced_motion()

	if stage != null:
		rect = ColorRect.new()
		rect.name = node_name
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = Vector2(sz, sz)
		rect.pivot_offset = Vector2(sz * 0.5, sz * 0.5)
		rect.position = center_pt - Vector2(sz * 0.5, sz * 0.5)
		rect.scale = scale_xy
		rect.z_index = mini(z_idx, 1)
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_DAO_ARRAY
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("spin_speed", clampf(spin_speed, -4.0, 4.0))
		mat.set_shader_parameter("counter_spin", clampf(counter_spin, -3.0, 3.0))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		mat.set_shader_parameter("symmetry_n", clampf(symmetry_n, 3.0, 12.0))
		mat.set_shader_parameter("inner_motif", clampf(inner_motif, 0.0, 7.0))
		mat.set_shader_parameter("outer_band_style", clampf(outer_band_style, 0.0, 5.0))
		mat.set_shader_parameter("ring_count", clampf(ring_count, 2.0, 4.0))
		mat.set_shader_parameter("complexity", clampf(complexity, 0.0, 1.0))
		mat.set_shader_parameter("sub_circles", clampf(sub_circles, 0.0, 1.0))
		mat.set_shader_parameter("primary_color", primary_col)
		mat.set_shader_parameter("accent_color", accent_col)
		mat.set_shader_parameter("core_color", core_col)
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "dao_array",
		"node": rect,
		"mat": mat,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_dao_focal_emblem(
	center_pt: Vector2,
	emblem_px: float,
	prop_id: String,
	tint: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int
) -> int:
	if prop_id == "" or _effective_reduced_motion():
		return 0
	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return 0
	var tex: Texture2D = _load_prop_texture(_prop_path_for_id(prop_id))
	if tex == null:
		return 0
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var sz_f: float = clampf(emblem_px, 36.0, 96.0)
	var tr := TextureRect.new()
	tr.name = "VfxDaoFocalEmblem"
	tr.texture = tex
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size = Vector2(sz_f, sz_f)
	tr.pivot_offset = Vector2(sz_f * 0.5, sz_f * 0.5)
	tr.position = center_pt - Vector2(sz_f * 0.5, sz_f * 0.5)
	tr.z_index = 2
	tr.visible = delay_sec <= 0.0
	var cmat := CanvasItemMaterial.new()
	cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	tr.material = cmat
	var emblem_tint: Color = tint.lerp(core_col, 0.42)
	tr.modulate = Color(emblem_tint.r, emblem_tint.g, emblem_tint.b, 0.0)
	stage.add_child(tr)

	var entry: Dictionary = {
		"type": "dao_focal_emblem",
		"node": tr,
		"tint": emblem_tint,
		"peak_alpha": 0.55,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)
	return 1


static func _parse_dao_spin_dir(raw: Variant) -> float:
	if raw is int or raw is float:
		var v: float = float(raw)
		if v > 0.0:
			return 1.0
		if v < 0.0:
			return -1.0
		return 0.0
	if raw is String:
		var s: String = (raw as String).strip_edges().to_lower()
		if s in ["cw", "clockwise", "+", "+1", "1", "right"]:
			return 1.0
		if s in ["ccw", "counterclockwise", "counter_clockwise", "counter-clockwise", "-", "-1", "left"]:
			return -1.0
	return 0.0


## Resolves deterministic per-stage rotational speed and signed direction for a Daoist casting mandala ring.
## Supports optional data-driven overrides (`spin_dir`, `spin_speed`, `counter_spin`) on `sv` / `mandala`
## while producing varied multi-ring speeds and flexible CW/CCW directions by default.
func _resolve_dao_stage_spin(
	art_id: String,
	caster_side: String,
	stage_idx: int,
	mandala: Dictionary,
	sv: Dictionary,
	base_spin: float
) -> Dictionary:
	var hash_key: String = "%s|%d|%d|%d" % [
		art_id,
		int(round(float(mandala.get("inner_motif", 0.0)))),
		int(round(float(mandala.get("outer_band_style", 0.0)))),
		int(round(float(mandala.get("symmetry_n", 8.0)))),
	]
	var h: int = 2166136261
	for i in range(hash_key.length()):
		h = int((h ^ hash_key.unicode_at(i)) * 16777619) & 0x7FFFFFFF

	var profile: Array = _DAO_SPIN_PROFILES[(h >> 3) % _DAO_SPIN_PROFILES.size()] as Array
	var idx: int = clampi(stage_idx, 0, profile.size() - 1)
	var prof_val: float = float(profile[idx])
	var prof_lead_sign: float = -1.0 if float(profile[0]) < 0.0 else 1.0

	var resolved_speed: float
	if sv.has("spin_speed"):
		resolved_speed = clampf(absf(float(sv.get("spin_speed", base_spin))), 0.25, 1.85)
	else:
		var t_norm: float = clampf((absf(base_spin) - 0.45) / 1.40, 0.0, 1.0)
		resolved_speed = clampf(lerpf(0.65, 1.38, t_norm), 0.55, 1.45)

	var sv_dir: float = _parse_dao_spin_dir(sv.get("spin_dir", null))
	var mandala_dir: float = _parse_dao_spin_dir(mandala.get("spin_dir", null))
	var resolved_cs: float
	if sv.has("counter_spin"):
		var raw_cs: float = clampf(float(sv.get("counter_spin", 1.0)), -2.2, 2.2)
		if absf(raw_cs) < 0.05:
			raw_cs = 0.25 * (sv_dir if not is_zero_approx(sv_dir) else 1.0)
		resolved_cs = absf(raw_cs) * sv_dir if not is_zero_approx(sv_dir) else raw_cs
	else:
		var lead_dir: float
		if not is_zero_approx(mandala_dir):
			lead_dir = mandala_dir * prof_lead_sign
		else:
			var side_flip: float = -1.0 if (caster_side == "B" and ((h >> 1) & 1) == 1) else 1.0
			lead_dir = (1.0 if (h & 1) == 0 else -1.0) * side_flip
		resolved_cs = prof_val * lead_dir
		if not is_zero_approx(sv_dir):
			resolved_cs = absf(resolved_cs) * sv_dir

	return {
		"spin_speed": resolved_speed,
		"counter_spin": clampf(resolved_cs, -2.2, 2.2),
	}


func _spawn_dao_casting_array(
	caster_side: String,
	target_side: String,
	tier: int,
	cast_role: String,
	archetype: String,
	sig: Dictionary,
	art_id: String,
	tint: Color,
	bright_core: Color,
	dir_sign: float,
	tier_overridden: bool = false
) -> Dictionary:
	var mandala_v: Variant = sig.get("mandala", {})
	var mandala: Dictionary = mandala_v as Dictionary if mandala_v is Dictionary else {}
	var reduced: bool = _effective_reduced_motion()
	var is_self_support: bool = cast_role in ["self_buff", "self_stance", "self_heal", "self_cleanse"]
	var is_sky: bool = not is_self_support and _is_sky_overhead_art(archetype, sig, art_id)
	var default_stages: int = 3 if tier >= 3 else (2 if tier == 2 else 0)
	var stages: int = default_stages if (tier_overridden or not mandala.has("stages")) else int(mandala.get("stages", default_stages))
	if tier <= 0:
		stages = 0
	stages = clampi(stages, 0, 3)
	if is_sky:
		stages = mini(stages, 2)
	if reduced:
		stages = mini(stages, 1)
	if stages <= 0:
		return {"count": 0, "min_ms": 999999, "sky_pt": Vector2.ZERO, "is_sky": false}

	var scale_r: float = clampf(_portrait_scale_ratio(caster_side), 0.72, 1.25)
	var caster_rect: Rect2 = _portrait_local_rect(caster_side)
	var caster_center: Vector2 = caster_rect.get_center()
	var target_center: Vector2 = _portrait_local_center(target_side)
	var stage_sz: Vector2 = _stage_size()

	var gold_tint: Color = tint.lerp(_COLOR_BRASS_INNER, 0.32)
	var gold_core: Color = bright_core.lerp(_COLOR_IVORY, 0.35)
	var sym_n: float = clampf(float(mandala.get("symmetry_n", 8.0)), 3.0, 12.0)
	var inner_m: float = clampf(float(mandala.get("inner_motif", 0.0)), 0.0, 7.0)
	var outer_s: float = clampf(float(mandala.get("outer_band_style", 0.0)), 0.0, 5.0)
	var ring_cnt: float = clampf(float(mandala.get("ring_count", 3.0 if tier >= 2 else 2.0)), 2.0, 4.0)
	var base_complexity: float = clampf(float(mandala.get("complexity", 0.90 if tier >= 3 else (0.85 if tier == 2 else 0.78))), 0.0, 1.0)
	var base_sub_circles: float = clampf(float(mandala.get("sub_circles", 0.85 if tier >= 3 else (0.72 if tier == 2 else 0.56))), 0.0, 1.0)
	var base_spin: float = clampf(float(mandala.get("spin_speed", 1.15 if tier >= 3 else (1.0 if tier == 2 else 0.90))), 0.25, 1.85)
	var fallback_accent: Color = (
		tint.lerp(bright_core, 0.45)
		if _colourblind
		else _apply_hue_shift(tint, 28.0 if int(round(inner_m)) % 2 == 0 else -28.0).lerp(_COLOR_BRASS_INNER, 0.38)
	)
	var stage_variants_v: Variant = mandala.get("stage_variants", [])
	var stage_variants: Array = stage_variants_v as Array if stage_variants_v is Array else []
	var prop_id: String = str(sig.get("prop_id", "")).strip_edges()

	var arr_ms: int = _scale_beat_ms(960 if tier >= 3 else (580 if tier == 2 else 440))
	var delays: Array[float] = [
		0.0,
		float(_scale_delay_ms(65)) / 1000.0,
		float(_scale_delay_ms(130)) / 1000.0,
	]
	var names: Array[String] = ["VfxDaoArray", "VfxDaoArray_S1", "VfxDaoArray_S2"]

	var aim_vec: Vector2 = target_center - caster_center
	var aim_dir: Vector2 = aim_vec.normalized() if aim_vec.length_squared() > 1.0 else Vector2(dir_sign, 0.0)
	var sky_x: float = clampf(target_center.x, 80.0, maxf(84.0, stage_sz.x - 80.0))
	var sky_pt := Vector2(sky_x, 32.0 * scale_r)

	var count: int = 0
	var min_ms: int = arr_ms
	for stage_idx in range(stages):
		var sv: Dictionary = (
			stage_variants[stage_idx] as Dictionary
			if stage_idx < stage_variants.size() and stage_variants[stage_idx] is Dictionary
			else {}
		)
		var st_sym_n: float = clampf(float(sv.get("symmetry_n", sym_n)), 3.0, 12.0)
		var st_inner_m: float = clampf(float(sv.get("inner_motif", inner_m)), 0.0, 7.0)
		var st_outer_s: float = clampf(float(sv.get("outer_band_style", outer_s)), 0.0, 5.0)
		var st_ring_cnt: float = clampf(float(sv.get("ring_count", ring_cnt)), 2.0, 4.0)
		var st_complexity: float = clampf(float(sv.get("complexity", base_complexity)), 0.0, 1.0)
		var st_sub_circles: float = clampf(float(sv.get("sub_circles", base_sub_circles)), 0.0, 1.0)

		var st_primary: Color
		var st_accent: Color
		var st_core: Color
		if _colourblind:
			# Colourblind-safe per-stage luminance & contrast stepping within Okabe-Ito palette
			if stage_idx == 0:
				st_primary = tint
				st_accent = tint.lerp(bright_core, 0.50)
				st_core = bright_core.lerp(_COLOR_IVORY, 0.35)
			elif stage_idx == 1:
				st_primary = tint.lerp(bright_core, 0.34)
				st_accent = bright_core
				st_core = Color.WHITE
			else:
				st_primary = bright_core
				st_accent = tint.lerp(Color.WHITE, 0.60)
				st_core = Color.WHITE
		else:
			var p_hex: String = str(sv.get("primary_hex", mandala.get("primary_hex", ""))).strip_edges()
			var a_hex: String = str(sv.get("accent_hex", mandala.get("accent_hex", ""))).strip_edges()
			var c_hex: String = str(sv.get("core_hex", mandala.get("core_hex", ""))).strip_edges()
			st_primary = Color.from_string(p_hex, gold_tint) if p_hex != "" else gold_tint
			st_accent = Color.from_string(a_hex, fallback_accent) if a_hex != "" else fallback_accent
			st_core = Color.from_string(c_hex, gold_core) if c_hex != "" else gold_core

		var pos: Vector2
		var diam: float
		var scl: Vector2
		var op: float
		var z_i: int = 1
		if is_sky:
			if stage_idx == 0:
				diam = (305.0 if tier >= 3 else (210.0 if tier == 2 else 142.0)) * scale_r
				scl = Vector2(1.18, 0.42)
				pos = sky_pt
				op = 0.94 if tier >= 3 else (0.86 if tier == 2 else 0.78)
			else:
				diam = (196.0 if tier >= 3 else 132.0) * scale_r
				scl = Vector2(1.14, 0.42)
				pos = Vector2(sky_x, 88.0 * scale_r)
				op = 0.96 if tier >= 3 else 0.90
		elif is_self_support:
			if stage_idx == 0:
				diam = (290.0 if tier >= 3 else (195.0 if tier == 2 else 138.0)) * scale_r
				scl = Vector2(1.12, 0.45)
				pos = Vector2(caster_center.x, caster_rect.end.y - 24.0 * scale_r)
				z_i = 0
				op = 0.92 if tier >= 3 else (0.84 if tier == 2 else 0.76)
			elif stage_idx == 1:
				diam = (182.0 if tier >= 3 else 124.0) * scale_r
				scl = Vector2(1.06, 0.40)
				pos = Vector2(caster_center.x, caster_rect.end.y - 52.0 * scale_r)
				z_i = 0
				op = 0.95 if tier >= 3 else 0.88
			else:
				diam = 114.0 * scale_r
				scl = Vector2(1.02, 0.38)
				pos = Vector2(caster_center.x, maxf(24.0, caster_rect.position.y - 16.0 * scale_r))
				z_i = 1
				op = 0.98
		else:
			if stage_idx == 0:
				diam = (300.0 if tier >= 3 else (205.0 if tier == 2 else 135.0)) * scale_r
				scl = Vector2(0.54, 1.0)
				pos = caster_center + aim_dir * (48.0 * scale_r)
				op = 0.95 if tier >= 3 else (0.86 if tier == 2 else 0.78)
			elif stage_idx == 1:
				diam = (192.0 if tier >= 3 else 122.0) * scale_r
				scl = Vector2(0.50, 1.0)
				pos = caster_center + aim_dir * ((135.0 if tier >= 3 else 118.0) * scale_r)
				op = 0.97 if tier >= 3 else 0.90
			else:
				diam = 112.0 * scale_r
				scl = Vector2(0.46, 1.0)
				pos = caster_center + aim_dir * (215.0 * scale_r)
				op = 0.99

		var st_delay: float = delays[stage_idx]
		var st_dur: int = maxi(MIN_BEAT_MS, arr_ms - int(round(st_delay * 500.0)))
		var st_spin: Dictionary = _resolve_dao_stage_spin(art_id, caster_side, stage_idx, mandala, sv, base_spin)
		_spawn_dao_array(
			pos,
			diam,
			scl,
			st_primary,
			st_core,
			st_delay,
			st_dur,
			float(st_spin["spin_speed"]),
			op,
			z_i,
			st_accent,
			st_sym_n,
			st_inner_m,
			st_outer_s,
			st_ring_cnt,
			float(st_spin["counter_spin"]),
			names[stage_idx],
			st_complexity,
			st_sub_circles
		)
		count += 1
		min_ms = mini(min_ms, st_dur)

		# Focal Painted Prop Emblem (T2 & T3) softly ghost-pulses inside the final magnifier lens!
		if stage_idx == stages - 1 and tier >= 2 and prop_id != "" and not reduced:
			var emb_sz: float = (68.0 if tier >= 3 else 52.0) * scale_r
			count += _spawn_dao_focal_emblem(pos, emb_sz, prop_id, st_primary, st_core, st_delay, st_dur)

	return {"count": count, "min_ms": min_ms, "sky_pt": sky_pt, "is_sky": is_sky}


func _spawn_caster_dao_pillar(
	side: String,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	tier: int
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var p_rect: Rect2 = _portrait_local_rect(side)
	var grow_x: float = 34.0 if tier >= 3 else 22.0
	var pillar_rect := Rect2(
		Vector2(p_rect.position.x - grow_x, 0.0),
		Vector2(p_rect.size.x + grow_x * 2.0, maxf(120.0, p_rect.end.y + 18.0))
	)
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var seed_f: float = float(_next_seed() % 97) + 1.0
	var reduced: bool = _effective_reduced_motion()
	var pillar_op: float = (0.36 if reduced else 0.78) if tier >= 3 else (0.28 if reduced else 0.48)

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxCasterDaoPillar"
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.position = pillar_rect.position
		rect.size = pillar_rect.size
		rect.pivot_offset = pillar_rect.size * 0.5
		rect.z_index = 0
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_AURA_COLUMN
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("ink_color", ink_col)
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("opacity", clampf(pillar_op, 0.0, 1.0))
		mat.set_shader_parameter("mode", 0.0)
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "aura_column",
		"node": rect,
		"mat": mat,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_sky_light_shafts(
	target_side: String,
	array_center: Vector2,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	delay_sec: float,
	dur_ms: int
) -> int:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var t_rect: Rect2 = _portrait_local_rect(target_side)
	var scale_r: float = clampf(_portrait_scale_ratio(target_side), 0.72, 1.25)
	var reduced: bool = _effective_reduced_motion()
	var offsets: Array[float] = [-68.0 * scale_r, 0.0, 68.0 * scale_r]
	var widths: Array[float] = [44.0 * scale_r, 64.0 * scale_r, 44.0 * scale_r]
	var opacities: Array[float] = [0.24, 0.36, 0.24]
	var top_y: float = maxf(0.0, array_center.y - 12.0)
	var shaft_h: float = maxf(140.0, t_rect.end.y - top_y + 14.0)
	var spawned: int = 0

	for i in offsets.size():
		var rect: ColorRect = null
		var mat: ShaderMaterial = null
		var w_i: float = widths[i]
		var d_i: float = maxf(0.0, delay_sec + float(i) * 0.035)
		var op_i: float = opacities[i] * (0.65 if reduced else 1.0)
		if stage != null:
			rect = ColorRect.new()
			rect.name = "VfxSkyDaoShaft"
			rect.color = Color.WHITE
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.position = Vector2(array_center.x + offsets[i] - w_i * 0.5, top_y)
			rect.size = Vector2(w_i, shaft_h)
			rect.pivot_offset = Vector2(w_i * 0.5, shaft_h * 0.5)
			rect.z_index = 0
			rect.visible = d_i <= 0.0
			mat = ShaderMaterial.new()
			mat.shader = SHADER_AURA_COLUMN
			mat.set_shader_parameter("progress", 0.0)
			mat.set_shader_parameter("ink_color", shadow_col)
			mat.set_shader_parameter("mid_color", tint.lerp(_COLOR_BRASS_INNER, 0.28))
			mat.set_shader_parameter("core_color", core_col)
			mat.set_shader_parameter("opacity", clampf(op_i, 0.0, 1.0))
			mat.set_shader_parameter("mode", 0.0)
			mat.set_shader_parameter("seed", float(_next_seed() % 97) + 1.0)
			mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
			rect.material = mat
			stage.add_child(rect)
		var entry: Dictionary = {
			"type": "aura_column",
			"node": rect,
			"mat": mat,
			"delay": d_i,
			"elapsed": 0.0,
			"duration": float(clamped_ms) / 1000.0,
		}
		_apply_beat_visual(entry, 0.0)
		_active_beats.append(entry)
		spawned += 1
	return spawned


func _spawn_grand_cast_formation(
	caster_side: String,
	target_side: String,
	tier: int,
	cast_role: String,
	archetype: String,
	sig: Dictionary,
	art_id: String,
	_origin_pt: Vector2,
	tint: Color,
	bright_core: Color,
	shadow_col: Color,
	dir_sign: float,
	tier_overridden: bool = false
) -> Dictionary:
	var count: int = 0
	var min_ms: int = 999999
	if tier < 1:
		return {"count": 0, "min_ms": min_ms}

	var gold_tint: Color = tint.lerp(_COLOR_BRASS_INNER, 0.32)
	var gold_core: Color = bright_core.lerp(_COLOR_IVORY, 0.35)

	# Blazing Dao-Light Pillar rising behind caster portrait to top of Duel Scroll (Tier 2 & Tier 3).
	if tier >= 2:
		var pillar_ms: int = _scale_beat_ms(760 if tier >= 3 else 480)
		_spawn_caster_dao_pillar(caster_side, shadow_col, gold_tint, gold_core, 0.0, pillar_ms, tier)
		count += 1
		min_ms = mini(min_ms, pillar_ms)

	# Tier 3: Stage Twilight Spotlight Dim before telescoping grand array locks in.
	if tier >= 3:
		_trigger_spotlight_dim(0.52, _scale_beat_ms(1420), 0.68)

	# Telescoping Sacred-Geometry Casting Mandala Rings (+ Focal Painted Prop Emblem for T2/T3).
	var arr_res: Dictionary = _spawn_dao_casting_array(
		caster_side,
		target_side,
		tier,
		cast_role,
		archetype,
		sig,
		art_id,
		tint,
		bright_core,
		dir_sign,
		tier_overridden
	)
	count += int(arr_res.get("count", 0))
	min_ms = mini(min_ms, int(arr_res.get("min_ms", 999999)))

	# Tier-3 overhead sky-drop ultimates also project volumetric descending Dao light-shafts.
	if tier >= 3 and bool(arr_res.get("is_sky", false)):
		var shaft_ms: int = _scale_beat_ms(620)
		count += _spawn_sky_light_shafts(
			target_side,
			arr_res.get("sky_pt", Vector2.ZERO) as Vector2,
			gold_tint,
			gold_core,
			shadow_col,
			0.03,
			shaft_ms
		)
		min_ms = mini(min_ms, shaft_ms)

	return {"count": count, "min_ms": min_ms}


func _trigger_spotlight_dim(peak_alpha: float, dur_ms: int, hold_frac: float = 0.62) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	var reduced: bool = _effective_reduced_motion()
	var eff_peak: float = minf(peak_alpha, 0.24) if reduced else clampf(peak_alpha, 0.0, 0.68)
	var eff_dur: float = float(maxi(MIN_BEAT_MS, dur_ms)) / 1000.0
	if not is_instance_valid(_spotlight_dim):
		_spotlight_dim = ColorRect.new()
		_spotlight_dim.name = "StageSpotlightDim"
		_spotlight_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_spotlight_dim.z_index = -1
		_spotlight_dim.color = Color(0.035, 0.022, 0.018, 0.0)
		stage.add_child(_spotlight_dim)
	var ssz: Vector2 = _stage_size()
	_spotlight_dim.position = Vector2.ZERO
	_spotlight_dim.size = ssz
	_spotlight_peak_alpha = maxf(_spotlight_peak_alpha, eff_peak) if _spotlight_duration > 0.0 else eff_peak
	_spotlight_duration = maxf(_spotlight_duration - _spotlight_elapsed, eff_dur) if _spotlight_duration > 0.0 else eff_dur
	_spotlight_elapsed = 0.0
	_spotlight_hold_frac = clampf(hold_frac, 0.30, 0.80)


func _clear_spotlight_dim() -> void:
	_detach_and_free(_spotlight_dim)
	_spotlight_dim = null
	_spotlight_elapsed = 0.0
	_spotlight_duration = 0.0
	_spotlight_peak_alpha = 0.0


func _trigger_impact_flash(dur_ms: int = 55, peak_alpha: float = 0.34) -> void:
	# Strictly disabled under reduced_motion or 4x speed for photosensitivity safety.
	if _effective_reduced_motion() or _speed >= 3.5:
		return
	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	if not is_instance_valid(_impact_flash):
		_impact_flash = ColorRect.new()
		_impact_flash.name = "StageImpactFlash"
		_impact_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_impact_flash.z_index = 1
		stage.add_child(_impact_flash)
	var ssz: Vector2 = _stage_size()
	_impact_flash.position = Vector2.ZERO
	_impact_flash.size = ssz
	_impact_flash_peak_alpha = clampf(peak_alpha, 0.05, 0.42)
	_impact_flash_duration = clampf(float(maxi(25, dur_ms)) / 1000.0, 0.025, 0.12)
	_impact_flash_elapsed = 0.0
	_impact_flash.color = Color(0.99, 0.94, 0.78, _impact_flash_peak_alpha)


func _clear_impact_flash() -> void:
	_detach_and_free(_impact_flash)
	_impact_flash = null
	_impact_flash_elapsed = 0.0
	_impact_flash_duration = 0.0


func _step_stage_overlays(dim_delta: float, flash_delta: float) -> void:
	if _spotlight_duration > 0.0:
		_spotlight_elapsed += dim_delta
		if _spotlight_elapsed >= _spotlight_duration or not is_instance_valid(_spotlight_dim):
			_clear_spotlight_dim()
		else:
			var p: float = clampf(_spotlight_elapsed / _spotlight_duration, 0.0, 1.0)
			var ramp_in: float = smoothstep_f(0.0, 0.14, p)
			var ramp_out: float = 1.0 - smoothstep_f(_spotlight_hold_frac, 1.0, p)
			var a: float = _spotlight_peak_alpha * ramp_in * ramp_out
			if _effective_reduced_motion():
				a = minf(a, 0.24)
			var ssz: Vector2 = _stage_size()
			_spotlight_dim.size = ssz
			_spotlight_dim.color = Color(0.035, 0.022, 0.018, a)

	if _impact_flash_duration > 0.0:
		if _effective_reduced_motion():
			_clear_impact_flash()
			return
		_impact_flash_elapsed += flash_delta
		if _impact_flash_elapsed >= _impact_flash_duration or not is_instance_valid(_impact_flash):
			_clear_impact_flash()
		else:
			var fp: float = clampf(_impact_flash_elapsed / _impact_flash_duration, 0.0, 1.0)
			var fa: float = _impact_flash_peak_alpha * (1.0 - _ease_out_cubic(fp))
			var fsz: Vector2 = _stage_size()
			_impact_flash.size = fsz
			_impact_flash.color = Color(0.99, 0.94, 0.78, fa)


func _spawn_rising_portrait_props(
	side: String,
	tex_path: String,
	tag_prefix: String,
	cnt: int,
	tint: Color,
	bright_core: Color,
	d_sec: float,
	dur_ms: int,
	sz_min: float = 16.0,
	sz_max: float = 26.0,
	opacity: float = 0.92
) -> int:
	var n: int = maxi(0, cnt)
	var s_id: int = _next_seed()
	var eff_dur: int = maxi(MIN_BEAT_MS, dur_ms)
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.80, 1.25)
	for i in n:
		var u_x: float = (float(i) + 0.5) / maxf(1.0, float(n))
		var x_spread: float = lerpf(-p_rect.size.x * 0.56, p_rect.size.x * 0.56, u_x) + (_hash01(s_id + i * 5) - 0.5) * 18.0
		var y_start: float = p_rect.position.y + p_rect.size.y * lerpf(0.62, 0.98, _hash01(s_id + i * 7))
		var rise_h: float = p_rect.size.y * lerpf(0.62, 0.98, _hash01(s_id + i * 13))
		var psz: float = lerpf(sz_min, sz_max, _hash01(s_id + i * 11)) * scale_r
		_spawn_painted_prop({
			"tag": "%s_%d" % [tag_prefix, i],
			"tex_path": tex_path,
			"mode": "rising_aura",
			"pos": Vector2(p_rect.get_center().x + x_spread, y_start),
			"rise_px": rise_h,
			"sway": lerpf(8.0, 18.0, _hash01(s_id + i * 17)),
			"sway_freq": lerpf(1.2, 2.2, _hash01(s_id + i * 19)),
			"phase": float(i) * 0.78,
			"spin": lerpf(-1.6, 1.6, _hash01(s_id + i * 23)),
			"size": Vector2(psz, psz),
			"tint": tint,
			"tint_strength": 0.44,
			"rim_color": bright_core,
			"rim_strength": 0.96,
			"burn_color": bright_core,
			"burn_dir": 0.0,
			"delay": d_sec + float(i % 5) * 0.035,
			"dur_ms": eff_dur,
			"opacity": opacity,
			"z_index": 1,
		})
	return n


func _lookup_art_recipe(art_id: String, meta: Dictionary) -> Dictionary:
	var authored: Dictionary = recipe_for(art_id, meta)
	if not authored.is_empty():
		return authored
	var elem: String = str(meta.get("element", "phys"))
	var arch: String = _resolve_archetype(str(meta.get("archetype", art_id)))
	return {
		"tier": int(meta.get("tier_override", 0)),
		"group": "fallback",
		"element": elem,
		"archetype": arch,
		"duration_ms": 340,
		"accent_hue_shift": 0.0,
		"scale": 1.0,
		"ribbon": false,
		"domain_mask": "",
		"hit_stop_ms": 0,
		"shake_px": 0.0,
		"beats": [
			{
				"delay_ms": 0,
				"duration_ms": 320,
				"kind": "strike",
				"stroke_style": "ink_slash",
				"scale": 1.0,
				"rotation_deg": 0.0,
				"intensity": 1.1,
			},
		],
	}


func _extract_or_synthesize_beats(recipe: Dictionary, tier: int, archetype: String, element: String) -> Array:
	var beats_val: Variant = recipe.get("beats", [])
	if beats_val is Array and not (beats_val as Array).is_empty():
		return beats_val as Array
	var total_ms: int = maxi(280, int(recipe.get("duration_ms", 320 + tier * 200)))
	var out: Array = []
	if tier >= 3:
		out.append({
			"delay_ms": 0,
			"duration_ms": total_ms,
			"kind": "domain_wash",
			"stroke_style": "domain_wash",
			"scale": 1.0,
			"rotation_deg": 0.0,
			"intensity": 1.3,
		})
	if tier >= 1:
		out.append({
			"delay_ms": 0,
			"duration_ms": mini(240, int(round(float(total_ms) * 0.36))),
			"kind": "cast_sigil",
			"stroke_style": "ring_pulse",
			"scale": 0.92 + 0.08 * float(tier),
			"rotation_deg": 0.0,
			"intensity": 1.0,
		})
	out.append({
		"delay_ms": 0 if tier == 0 else int(round(float(total_ms) * 0.18)),
		"duration_ms": int(round(float(total_ms) * (0.95 if tier == 0 else 0.58))),
		"kind": "strike",
		"stroke_style": archetype,
		"scale": 1.0 + 0.10 * float(tier),
		"rotation_deg": 0.0,
		"intensity": 1.1 + 0.10 * float(tier),
	})
	if tier >= 2:
		out.append({
			"delay_ms": int(round(float(total_ms) * 0.52)),
			"duration_ms": 420,
			"kind": "afterglow",
			"stroke_style": "mote_burst",
			"scale": 1.0,
			"rotation_deg": 0.0,
			"intensity": 0.9,
		})
	return out


func _resolve_archetype(raw: String) -> String:
	var key: String = raw.strip_edges().to_lower()
	return key if _archetype_set.has(key) else "single_slash"


static func _normalize_element_slug(raw: String) -> String:
	var el: String = raw.strip_edges().to_lower()
	match el:
		"hoa", "fire":
			return "fire"
		"moc", "wood":
			return "wood"
		"thuy", "water":
			return "water"
		"tho", "earth":
			return "earth"
		"kim", "metal":
			return "metal"
		"bang", "cold", "ice":
			return "ice"
		"phong", "wind":
			return "wind"
		"loi", "lightning", "thunder":
			return "thunder"
		"hon_don", "chaos":
			return "chaos"
		"soul":
			return "soul"
		"phys", "physical":
			return "phys"
		"blood":
			return "blood"
		"light", "quang":
			return "light"
		"dark", "darkness", "am":
			return "dark"
		_:
			return el


static func _prop_path_for_id(prop_id: String) -> String:
	var clean: String = prop_id.strip_edges()
	if clean == "":
		return PROP_TEX_RUNE_MOTE
	if clean.begins_with("res://"):
		return clean
	var fname: String = clean if clean.ends_with(".webp") else (clean + ".webp")
	return "res://assets/vfx/props/" + fname


static func _rig_texture_path_for_key(rig_key: String) -> String:
	var key: String = rig_key.strip_edges().to_lower()
	if key == "" or key.begins_with("heal_"):
		return ""
	match key:
		"sword_fan", "sword_intent_blade":
			return RIG_TEX_SWORD_INTENT
		"furnace_crest", "bronze_furnace_crest":
			return RIG_TEX_BRONZE_FURNACE
		"jade_vine", "jade_vine_crest", "crimson_thorn_bind":
			return RIG_TEX_JADE_VINE
		"spirit_lantern", "spirit_lantern_rig", "curse_lantern":
			return RIG_TEX_SPIRIT_LANTERN
		"talisman_fan", "talisman_fan_rig", "effigy_burn":
			return RIG_TEX_TALISMAN_FAN
		"frost_crown", "frost_crown_rig", "spring_rain":
			return RIG_TEX_FROST_CROWN
		"crane_gale", "crane_gale_ribbon":
			return RIG_TEX_CRANE_GALE
		"phoenix_plume", "phoenix_plume_crest":
			return RIG_TEX_PHOENIX_PLUME
		"stone_stele", "stone_stele_pillar":
			return RIG_TEX_STONE_STELE
		"thunder_drum", "thunder_drum_coil":
			return RIG_TEX_THUNDER_DRUM
		"guqin_chord", "guqin_chord_arc":
			return RIG_TEX_GUQIN_CHORD
		"temple_bell", "golden_temple_bell":
			return RIG_TEX_TEMPLE_BELL
		"iron_chains", "iron_chain_link":
			return RIG_TEX_IRON_CHAIN
		"hex_seal", "curse_seal_lock":
			return RIG_TEX_CURSE_SEAL
		"needle_draw", "acupuncture_needle":
			return PROP_TEX_ACUPUNCTURE_NEEDLE
		_:
			return ""


func _spawn_tier0_art_pip(
	caster_side: String,
	art_icon: Texture2D,
	tint: Color,
	shadow_col: Color,
	dur_ms: int
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var p_rect: Rect2 = _portrait_local_rect(caster_side)
	var is_a: bool = caster_side == "A"
	var pip_outer: float = 34.0
	var base_x: float = (p_rect.end.x + 12.0) if is_a else (p_rect.position.x - 12.0 - pip_outer)
	var base_y: float = maxf(8.0, p_rect.position.y + 8.0)
	var base_pos := Vector2(base_x, base_y)
	var panel: PanelContainer = null

	if stage != null and art_icon != null:
		panel = PanelContainer.new()
		panel.name = "ArtPip_" + caster_side
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.z_index = 1
		var sb := StyleBoxFlat.new()
		sb.bg_color = _COLOR_CALLOUT_MAT.lerp(shadow_col, 0.28)
		sb.border_color = tint.lerp(_COLOR_BRASS, 0.50)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 2
		sb.content_margin_right = 2
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		panel.add_theme_stylebox_override(&"panel", sb)

		var icon_rect := TextureRect.new()
		icon_rect.name = "ArtPipIcon"
		icon_rect.texture = art_icon
		icon_rect.custom_minimum_size = Vector2(28, 28)
		icon_rect.size = Vector2(28, 28)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(icon_rect)

		panel.position = base_pos
		stage.add_child(panel)
		panel.reset_size()

	var entry: Dictionary = {
		"type": "art_pip",
		"node": panel,
		"base_pos": base_pos,
		"delay": 0.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


static func _head_style_profile(head_style: String, element: String) -> Dictionary:
	match head_style:
		"crescent_slash":
			return {"mode": 1, "size": Vector2(118.0, 128.0), "speed_mult": 1.0, "mote": "shard"}
		"lance_bolt":
			return {"mode": 2, "size": Vector2(174.0, 62.0), "speed_mult": 0.92, "mote": "star"}
		"heavy_orb":
			return {"mode": 0, "size": Vector2(146.0, 118.0), "speed_mult": 1.06, "mote": "ember"}
		"whip_ribbon":
			return {"mode": 3, "size": Vector2(152.0, 86.0), "speed_mult": 1.0, "mote": "petal"}
		"needle_dart":
			return {"mode": 2, "size": Vector2(128.0, 44.0), "speed_mult": 0.90, "mote": "shard"}
		"seismic_spike":
			return {"mode": 0, "size": Vector2(154.0, 112.0), "speed_mult": 1.08, "mote": "shard"}
		"sonic_ring":
			return {"mode": 3, "size": Vector2(124.0, 116.0), "speed_mult": 0.98, "mote": "star"}
		"swarm_wisp":
			return {"mode": 3, "size": Vector2(102.0, 76.0), "speed_mult": 1.04, "mote": "moth"}
		_:
			return {"mode": _bolt_mode_for_element(element), "size": Vector2(132.0, 96.0), "speed_mult": 1.0, "mote": "ember"}


static func _beam_style_for_element(element: String, archetype: String) -> float:
	var el: String = _normalize_element_slug(element)
	if el == "thunder" or archetype in ["lightning_pillar", "chain_lightning_fork"]:
		return 1.0
	if archetype in ["mirror_reflect_prism", "eclipse_shadow_tear", "starlight_constellation_drop"] or el in ["ice", "dark", "soul"]:
		return 2.0
	return 0.0


# ---------------------------------------------------------------------------
# Internal: Full 6-Axis Signature Attack Choreography (Tier-C)
# ---------------------------------------------------------------------------

func _spawn_signature_attack_choreography(
	sig: Dictionary,
	archetype: String,
	element: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	used_icon_palette: bool,
	origin_pt: Vector2,
	target_pt: Vector2,
	stage_sz: Vector2,
	dir_sign: float,
	base_delay_ms: int,
	base_dur_ms: int,
	b_scale: float,
	rot_deg: float,
	intensity: float,
	tier: int,
	energy_boost: float = 1.0,
	particle_mult: float = 1.0,
	art_id: String = "",
	target_side: String = "B",
	ward_intercept: bool = false
) -> Dictionary:
	var reduced: bool = _effective_reduced_motion()
	var count: int = 0
	var min_ms: int = 999999
	var s_eff: float = clampf(b_scale * (0.82 if tier == 0 else 1.0), 0.58, 1.85)
	var sc_p := func(n: int) -> int: return maxi(4, int(round(float(n) * particle_mult)))
	var hit_pt_fn := func() -> Vector2:
		return _portrait_random_hit_point(target_side, ward_intercept, 1.0)
	var d_sec: float = float(base_delay_ms) / 1000.0
	var anchor_center: Vector2 = _ward_barrier_local_center(target_side) if ward_intercept else _portrait_hit_center(target_side)
	var mid_pt: Vector2 = origin_pt.lerp(anchor_center, 0.5)
	var sky_y: float = maxf(10.0, stage_sz.y * 0.04)
	var top_y: float = clampf(stage_sz.y * 0.08, 22.0, 46.0)
	var floor_y: float = minf(stage_sz.y - 10.0, stage_sz.y * 0.94)
	var bot_y: float = maxf(top_y + 110.0, stage_sz.y - 20.0)
	var behind_x: float = (
		clampf(anchor_center.x - dir_sign * 36.0, 22.0, maxf(24.0, stage_sz.x - 22.0))
		if ward_intercept
		else clampf(anchor_center.x + dir_sign * 145.0, 22.0, maxf(24.0, stage_sz.x - 22.0))
	)
	var front_ang: float = PI if dir_sign > 0.0 else 0.0
	var bright_core: Color = core_col if used_icon_palette else core_col.lerp(_COLOR_IVORY, 0.35)
	var scale_r: float = clampf(_portrait_scale_ratio(target_side), 0.72, 1.25)

	var path_style: String = str(sig.get("path_style", "high_arc")).strip_edges().to_lower()
	var volley_pattern: String = str(sig.get("volley_pattern", "single_heavy")).strip_edges().to_lower()
	var raw_pcount: int = clampi(int(sig.get("projectile_count", 1)), 1, 7)
	var head_style: String = str(sig.get("head_style", "heavy_orb")).strip_edges().to_lower()
	var prop_id: String = str(sig.get("prop_id", "")).strip_edges()
	var prop_path: String = _prop_path_for_id(prop_id) if prop_id != "" else ""

	var hp: Dictionary = _head_style_profile(head_style, element)
	var bolt_mode: int = int(hp["mode"])
	var base_bolt_sz: Vector2 = (hp["size"] as Vector2) * s_eff * (1.20 if volley_pattern == "single_heavy" else 1.0)
	var head_mote_style: String = str(hp["mote"])
	var base_flight_raw: int = int(round(float(285 if tier <= 1 else (315 if tier == 2 else 345)) * float(hp["speed_mult"])))
	var travel_ms: int = _scale_flight_ms(base_flight_raw)
	var arrival_ms: int = int(round(float(travel_ms) * 0.72))
	var arrive_sec: float = d_sec + float(arrival_ms) / 1000.0
	var bolt_op: float = 0.84 if tier == 0 else 0.96

	# Launch flare at caster edge for Tier >= 1 arts.
	if tier >= 1:
		var flare_ms: int = _spawn_launch_flare(origin_pt, target_pt, tint, bright_core, shadow_col, d_sec, tier)
		count += 1
		min_ms = mini(min_ms, flare_ms)

	# Determine effective projectile count and stagger cadence from volley_pattern.
	# Escalate multi-projectile volleys ("Ten Thousand Swords" / Vạn Kiếm Quy Tông grandeur):
	# Tier-2 -> 5..7 projectiles, Tier-3 -> 7..11 projectiles across a wide vertical sweep!
	var n_proj: int = raw_pcount
	var stagger_ms: int = _scale_delay_ms(38)
	var is_grand_volley: bool = (
		volley_pattern in ["fan_barrage", "triple_burst", "staggered_echo", "converging_ring"]
		or path_style in ["sky_rain", "orbital_spiral"]
	)
	match volley_pattern:
		"single_heavy":
			n_proj = maxi(1, raw_pcount)
			stagger_ms = _scale_delay_ms(26)
		"twin_parallel":
			n_proj = maxi(2, raw_pcount)
			stagger_ms = _scale_delay_ms(22)
		"triple_burst":
			n_proj = maxi(3, raw_pcount)
			stagger_ms = _scale_delay_ms(44)
		"fan_barrage":
			n_proj = maxi(3, raw_pcount)
			stagger_ms = _scale_delay_ms(40)
		"staggered_echo":
			n_proj = maxi(2, raw_pcount)
			stagger_ms = _scale_delay_ms(52)
		"converging_ring":
			n_proj = maxi(3, raw_pcount)
			stagger_ms = _scale_delay_ms(38)
		"sustained_beam":
			n_proj = maxi(1, raw_pcount)
			stagger_ms = _scale_delay_ms(52)
	if is_grand_volley and not reduced:
		if tier == 2:
			n_proj = clampi(maxi(raw_pcount, 5), 5, 7)
			stagger_ms = _scale_delay_ms(46)
		elif tier >= 3:
			n_proj = clampi(maxi(raw_pcount, 7), 7, 11)
			stagger_ms = _scale_delay_ms(42)
	if not _active_proj_ctx.is_empty():
		_active_proj_ctx["volley_count"] = n_proj

	# Sustained Qi-Beam layer when path_style == "qi_beam" OR volley_pattern == "sustained_beam".
	var fires_beam: bool = (path_style == "qi_beam" or volley_pattern == "sustained_beam")
	if fires_beam:
		var b_style: float = _beam_style_for_element(element, archetype)
		var beam_w: float = clampf((34.0 + float(tier) * 14.0) * s_eff, 26.0, 118.0)
		if tier >= 3:
			beam_w *= 2.1
		var beam_dur_ms: int = _scale_beat_ms(maxi(360 + tier * 70, base_dur_ms))
		var beam_start: Vector2 = origin_pt
		if path_style == "sky_rain":
			beam_start = Vector2(target_pt.x - dir_sign * 42.0, sky_y)
		elif path_style == "ground_up":
			beam_start = Vector2(target_pt.x - dir_sign * 28.0, floor_y)
		count += _spawn_qi_beam(beam_start, target_pt, beam_w, shadow_col, tint, bright_core, b_style, d_sec, beam_dur_ms, 0.96, energy_boost)
		# Tier-3 Beam Grandeur: 4 foreshortened energy rings expanding along the beam shaft!
		if tier >= 3:
			var beam_ang: float = (target_pt - beam_start).angle()
			var ring_fracs: Array[float] = [0.16, 0.38, 0.62, 0.84]
			var ring_diam: float = clampf(beam_w * 1.15, 145.0, 275.0)
			for ri in ring_fracs.size():
				var r_pt: Vector2 = beam_start.lerp(target_pt, ring_fracs[ri])
				var r_delay: float = d_sec + float(ri * _scale_delay_ms(48)) / 1000.0
				_spawn_ink_ring(
					r_pt,
					r_pt,
					tint.lerp(bright_core, 0.32),
					bright_core,
					ring_diam,
					2.0,
					0.064,
					r_delay,
					_scale_beat_ms(340),
					0.46 if reduced else 0.90,
					0.0,
					false,
					false,
					Vector2(0.38, 1.0),
					beam_ang
				)
				count += 1
		if tier >= 3 and archetype == "mirror_reflect_prism":
			var prism_pts: Array[Vector2] = [
				Vector2(mid_pt.x, top_y + 18.0),
				Vector2(mid_pt.x, bot_y - 18.0),
				Vector2(lerpf(origin_pt.x, mid_pt.x, 0.55), top_y + 42.0),
			]
			for pp in prism_pts:
				count += _spawn_qi_beam(pp, hit_pt_fn.call(), beam_w * 0.42, shadow_col, tint.lerp(bright_core, 0.26), bright_core, b_style, d_sec + 0.05, beam_dur_ms, 0.88, energy_boost)
		min_ms = mini(min_ms, beam_dur_ms)

	# Radial wave front shockwave at launch when path_style == "radial_wave".
	if path_style == "radial_wave":
		var rw_ms: int = _scale_beat_ms(340 + tier * 50)
		_spawn_ink_ring(origin_pt, target_pt, tint, bright_core, (164.0 + float(tier) * 24.0) * s_eff, 2.0, 0.068, d_sec, rw_ms, 0.56 if reduced else 0.88)
		count += 1
		min_ms = mini(min_ms, rw_ms)

	# Spawn every projectile along the exact authored path_style + volley_pattern + head_style.
	var rot_off: float = clampf(rot_deg, -35.0, 35.0) * 0.6
	for i in n_proj:
		var frac: float = 0.0 if n_proj <= 1 else (float(i) / float(n_proj - 1) - 0.5) * 2.0  # [-1..+1]
		var sgn: float = -1.0 if (i % 2 == 0) else 1.0
		var dt_i: float = d_sec + float(i * stagger_ms) / 1000.0
		var hit_i: Vector2 = target_pt if i == 0 else hit_pt_fn.call()
		var col_i: Color = tint if (i % 2 == 0) else tint.lerp(bright_core, 0.22)
		var size_mult: float = 1.0
		if volley_pattern == "staggered_echo":
			size_mult = lerpf(0.88, 1.22, float(i) / maxf(1.0, float(n_proj - 1)))
		elif volley_pattern == "fan_barrage":
			size_mult = 1.06 if tier >= 3 else (0.98 if tier == 2 else 0.88)
		elif is_grand_volley and tier >= 2:
			size_mult = 1.12 if tier >= 3 else 1.04
		var sz_i: Vector2 = base_bolt_sz * size_mult
		var bolt_dur_i: int = travel_ms

		# Volley launch offset (wider vertical sweep across Clash Stage for Tier-2/3 grand volleys!)
		var launch_off_y: float = 0.0
		if volley_pattern == "twin_parallel":
			launch_off_y = sgn * (28.0 + float(i / 2) * 16.0) * scale_r
		elif volley_pattern == "fan_barrage" or volley_pattern == "triple_burst" or (is_grand_volley and tier >= 2):
			var sweep_span: float = (84.0 if tier >= 3 else (64.0 if tier == 2 else 44.0)) * scale_r
			launch_off_y = frac * sweep_span
		var p0_i: Vector2 = origin_pt + Vector2(0.0, launch_off_y)
		p0_i.y = clampf(p0_i.y, top_y + 8.0, maxf(top_y + 12.0, bot_y - 8.0))

		if volley_pattern == "converging_ring" and path_style not in ["sky_rain", "ground_up", "ceiling_ricochet", "floor_skitter"]:
			var ring_ang: float = front_ang + frac * PI * 0.72 + deg_to_rad(rot_off)
			var ring_r: float = clampf((190.0 + float(tier) * 22.0) * scale_r, 140.0, 290.0)
			var start_ring: Vector2 = anchor_center + Vector2(cos(ring_ang) * ring_r, sin(ring_ang) * ring_r * 0.78)
			start_ring.x = clampf(start_ring.x, 18.0, maxf(24.0, stage_sz.x - 18.0))
			start_ring.y = clampf(start_ring.y, 14.0, maxf(24.0, stage_sz.y - 14.0))
			var ctrl_ring: Vector2 = start_ring.lerp(hit_i, 0.5) + Vector2(-sin(ring_ang), cos(ring_ang)) * (32.0 * sgn)
			_spawn_energy_bolt(bolt_mode, start_ring, ctrl_ring, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
		else:
			match path_style:
				"high_arc":
					var arc_y: float = clampf(top_y + absf(frac) * 44.0, 12.0, mid_pt.y - 24.0)
					var c1_ha := Vector2(lerpf(p0_i.x, hit_i.x, 0.30), arc_y)
					var c2_ha := Vector2(lerpf(p0_i.x, hit_i.x, 0.76), arc_y - 8.0)
					_spawn_energy_bolt_cubic(bolt_mode, p0_i, c1_ha, c2_ha, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"low_sweep":
					var low_y: float = clampf(bot_y - absf(frac) * 40.0, mid_pt.y + 28.0, stage_sz.y - 12.0)
					var c1_ls := Vector2(lerpf(p0_i.x, hit_i.x, 0.32), low_y)
					var c2_ls := Vector2(lerpf(p0_i.x, hit_i.x, 0.76), low_y + 6.0)
					_spawn_energy_bolt_cubic(bolt_mode, p0_i, c1_ls, c2_ls, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"s_curve":
					var amp_s: float = (74.0 + absf(frac) * 36.0) * sgn
					var c1_sc := Vector2(lerpf(p0_i.x, hit_i.x, 0.33), lerpf(p0_i.y, hit_i.y, 0.33) + amp_s)
					var c2_sc := Vector2(lerpf(p0_i.x, hit_i.x, 0.68), lerpf(p0_i.y, hit_i.y, 0.68) - amp_s * 0.92)
					_spawn_energy_bolt_cubic(bolt_mode, p0_i, c1_sc, c2_sc, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"twin_pincer":
					var lane_y: float = top_y + float(i / 2) * 20.0 if (i % 2 == 0) else (bot_y - float(i / 2) * 20.0)
					var c1_tp := Vector2(lerpf(p0_i.x, hit_i.x, 0.34), lane_y)
					var c2_tp := Vector2(hit_i.x - dir_sign * 56.0, lane_y)
					_spawn_energy_bolt_cubic(bolt_mode, p0_i, c1_tp, c2_tp, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"orbital_spiral":
					var sp_rad: float = (148.0 + float(i) * 18.0) * scale_r
					var sp_ang0: float = front_ang + frac * 1.15
					var sp_sweep: float = sgn * deg_to_rad(235.0 + float(tier) * 25.0)
					var sp_center: Vector2 = (anchor_center - Vector2(dir_sign * 56.0, 0.0)) if ward_intercept else anchor_center
					_spawn_energy_bolt_spiral(bolt_mode, sp_center, hit_i, sp_rad, sp_ang0, sp_sweep, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"sky_rain":
					var sky_x: float = clampf(anchor_center.x - dir_sign * (80.0 + frac * 95.0), 20.0, maxf(24.0, stage_sz.x - 20.0))
					var sky_p0 := Vector2(sky_x, sky_y)
					var sky_ctrl: Vector2 = sky_p0.lerp(hit_i, 0.45) + Vector2(-dir_sign * 22.0 * frac, -10.0)
					_spawn_energy_bolt(bolt_mode, sky_p0, sky_ctrl, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"ground_up":
					var gnd_x: float = clampf(anchor_center.x - dir_sign * (42.0 - frac * 76.0), 20.0, maxf(24.0, stage_sz.x - 20.0))
					var gnd_p0 := Vector2(gnd_x, floor_y)
					var gnd_ctrl: Vector2 = gnd_p0.lerp(hit_i, 0.48) + Vector2(dir_sign * 26.0 * frac, 18.0)
					_spawn_energy_bolt(bolt_mode, gnd_p0, gnd_ctrl, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"ceiling_ricochet":
					var bx_c: float = clampf(lerpf(p0_i.x, hit_i.x, 0.50 + frac * 0.14), 32.0, maxf(36.0, stage_sz.x - 32.0))
					var bounce_c := Vector2(bx_c, top_y + 4.0)
					_spawn_energy_bolt_ricochet(bolt_mode, p0_i, bounce_c, hit_i, 0.48, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"floor_skitter":
					var bx_f: float = clampf(lerpf(p0_i.x, hit_i.x, 0.48 + frac * 0.14), 32.0, maxf(36.0, stage_sz.x - 32.0))
					var bounce_f := Vector2(bx_f, bot_y - 4.0)
					_spawn_energy_bolt_ricochet(bolt_mode, p0_i, bounce_f, hit_i, 0.46, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"behind_encircle":
					var flank_y: float = top_y + 18.0 if (i % 2 == 0) else (bot_y - 18.0)
					var c1_be := Vector2(lerpf(p0_i.x, behind_x, 0.56), flank_y)
					var c2_be := Vector2(behind_x, lerpf(flank_y, hit_i.y, 0.52))
					_spawn_energy_bolt_cubic(bolt_mode, p0_i, c1_be, c2_be, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"qi_beam":
					var b_ctrl: Vector2 = p0_i.lerp(hit_i, 0.50) + Vector2(0.0, frac * 22.0)
					_spawn_energy_bolt(bolt_mode, p0_i, b_ctrl, hit_i, sz_i * 0.90, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				"radial_wave":
					var rw_ctrl: Vector2 = p0_i.lerp(hit_i, 0.45) + Vector2(0.0, frac * 78.0 + rot_off * 0.5)
					_spawn_energy_bolt(bolt_mode, p0_i, rw_ctrl, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)
				_:
					var fb_ctrl: Vector2 = p0_i.lerp(hit_i, 0.50) + Vector2(0.0, -34.0 + frac * 38.0)
					_spawn_energy_bolt(bolt_mode, p0_i, fb_ctrl, hit_i, sz_i, shadow_col, col_i, bright_core, dt_i, bolt_dur_i, bolt_op, 1, energy_boost, tier)

		count += 1
		min_ms = mini(min_ms, bolt_dur_i)

		# Individual hit ping on secondary volley hits so multi-bolt barrages read clearly.
		if i > 0:
			count += _spawn_projectile_hit_ping(hit_i, hit_i - p0_i, col_i, bright_core, shadow_col, dt_i + float(bolt_dur_i) * 0.00072, s_eff, head_mote_style, reduced)

	# Head-style secondary accents (sonic_ring acoustic mid-wave, crescent_slash arrival blade glint, seismic_spike dust cloud, swarm_wisp fluttering motes).
	match head_style:
		"sonic_ring":
			var sr_ms: int = _scale_beat_ms(300)
			_spawn_ink_ring(origin_pt.lerp(target_pt, 0.35), target_pt, tint, bright_core, 138.0 * s_eff, 2.0, 0.056, d_sec + 0.05, sr_ms, 0.50 if reduced else 0.84)
			count += 1
		"crescent_slash":
			var cs_ms: int = _scale_beat_ms(250 + tier * 35)
			var cs_ang: float = (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(18.0 * dir_sign) + deg_to_rad(rot_deg * 0.35)
			_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, (148.0 + float(tier) * 22.0) * s_eff, cs_ang, dir_sign, 0.28, arrive_sec, cs_ms, 0.90, energy_boost)
			count += 1
		"seismic_spike":
			_spawn_mist_particles(target_pt + Vector2(0.0, 12.0), sc_p.call(10), 0.52, arrive_sec, tint, shadow_col, Vector2(0.0, -0.7), 120.0, 42.0, 118.0, Vector2(0.0, 48.0), 0.28, 0.58, 22.0, 0.65)
			count += 1
		"swarm_wisp":
			if not reduced:
				var sw_motes: Array[Dictionary] = _build_trail_motes(origin_pt, mid_pt + Vector2(0.0, -30.0), target_pt, bright_core, sc_p.call(14))
				_spawn_mote_burst(sw_motes, "moth", tint, bright_core, d_sec, travel_ms, 0.90, "vfx_stage", shadow_col)
				count += 1

	# Thicker glowing calligraphic ribbon sweeps on Tier-2/3 grand volleys for dramatic donghua sky-arcs.
	if is_grand_volley and tier >= 2 and not reduced:
		var rib_cnt: int = 3 if tier >= 3 else 2
		for ri in rib_cnt:
			var r_frac: float = 0.0 if rib_cnt <= 1 else (float(ri) / float(rib_cnt - 1) - 0.5) * 2.0
			var r_start: Vector2 = origin_pt + Vector2(0.0, r_frac * 64.0 * scale_r)
			var r_ctrl: Vector2 = mid_pt + Vector2(0.0, r_frac * 96.0 * scale_r - 22.0)
			var r_pts: PackedVector2Array = _quad_bezier(r_start, r_ctrl, target_pt, 18)
			_spawn_ink_ribbon(
				r_pts,
				tint.lerp(bright_core, 0.28),
				bright_core,
				(22.0 if tier >= 3 else 16.0) * s_eff,
				d_sec + float(ri) * 0.045,
				travel_ms,
				0.26,
				0.84,
				0.64,
				shadow_col
			)
			count += 1

	# Bespoke painted prop trail / scatter using exact signature.prop_id (all 26 props supported!).
	if prop_path != "":
		var prop_cnt: int = 4 if reduced else (5 if tier == 0 else (8 if tier == 1 else ((15 if is_grand_volley else 12) if tier == 2 else (22 if is_grand_volley else 16))))
		var prop_tag: String = "sig_" + (prop_id if prop_id != "" else "prop")
		match path_style:
			"sky_rain":
				count += _spawn_prop_sky_rain(prop_path, prop_tag, prop_cnt, anchor_center, sky_y, dir_sign, tint, bright_core, d_sec, travel_ms, _scale_delay_ms(26), s_eff, 0.38, 18.0, 30.0)
			"orbital_spiral", "behind_encircle":
				count += _spawn_prop_orbit_ring(prop_path, prop_tag, prop_cnt, anchor_center, 54.0 * scale_r, 126.0 * scale_r, tint, bright_core, d_sec + 0.03, _scale_beat_ms(440 + tier * 60), s_eff, dir_sign, 0.42, 18.0, 30.0)
			"ground_up":
				count += _spawn_prop_radial_burst(prop_path, prop_tag, prop_cnt, Vector2(anchor_center.x, floor_y - 16.0), Vector2(0.0, -1.0), tint, bright_core, d_sec + 0.02, _scale_beat_ms(460 + tier * 50), s_eff, 0.40, 20.0, 32.0, 110.0, 250.0, 140.0)
			_:
				var ctrl_p: Vector2 = mid_pt + Vector2(0.0, -44.0 if path_style == "high_arc" else (44.0 if path_style == "low_sweep" else -16.0))
				count += _spawn_prop_stream(prop_path, prop_tag, prop_cnt, origin_pt, ctrl_p, target_pt, tint, bright_core, d_sec, travel_ms, s_eff, 0.42, 18.0, 30.0)

	# Crisp GPU impact spark burst on arrival.
	_spawn_gpu_particles(target_pt, sc_p.call(14 + tier * 5), 0.38, arrive_sec, bright_core, tint, Vector2(dir_sign * 0.85, -0.35).normalized(), 64.0, 120.0, 290.0, Vector2(0.0, 280.0), 0.34, 0.84, 14.0, 0.88)
	count += 1

	return {"count": count, "min_ms": min_ms, "arrival_ms": arrival_ms}


func _spawn_impact_style_finisher(
	impact_style: String,
	target_pt: Vector2,
	target_side: String,
	dir_sign: float,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	tier: int,
	s_eff: float,
	energy_boost: float,
	prop_id: String,
	post_dt: float
) -> void:
	var style: String = impact_style.strip_edges().to_lower()
	if style == "":
		return
	var reduced: bool = _effective_reduced_motion()
	var scale_r: float = clampf(_portrait_scale_ratio(target_side), 0.72, 1.25)
	var base_diam: float = (146.0 + float(tier) * 24.0) * scale_r * clampf(s_eff, 0.78, 1.35)
	match style:
		"x_cleave":
			var xc_ms: int = _scale_beat_ms(260 + tier * 40)
			var base_ang: float = 0.0 if dir_sign > 0.0 else PI
			_spawn_blade_arc(target_pt, shadow_col, tint, core_col, base_diam, base_ang + deg_to_rad(32.0), dir_sign, 0.30, 0.0, xc_ms, 0.94, energy_boost)
			_spawn_blade_arc(target_pt, shadow_col, tint.lerp(core_col, 0.22), core_col, base_diam * 0.96, base_ang - deg_to_rad(32.0), -dir_sign, 0.30, 0.03, xc_ms, 0.90, energy_boost)
		"earth_fissure":
			var ef_ms: int = _scale_beat_ms(400 + tier * 60)
			_spawn_earth_fissure(target_pt, tint, core_col, shadow_col, base_diam * 1.15, 0.0, ef_ms, 0.60 if reduced else 0.94, energy_boost)
		"ink_ring_ripple":
			var ir_ms: int = _scale_beat_ms(340 + tier * 45)
			_spawn_ink_ring(target_pt, target_pt, tint, core_col, base_diam * 1.08, 2.0, 0.068, 0.0, ir_ms, 0.54 if reduced else 0.90, post_dt, true)
			_spawn_ink_ring(target_pt, target_pt, tint.lerp(core_col, 0.32), core_col, base_diam * 1.38, 2.0, 0.052, float(_scale_delay_ms(55)) / 1000.0, ir_ms, 0.44 if reduced else 0.78)
		"shatter_burst":
			var sb_prop: String = _prop_path_for_id(prop_id) if prop_id != "" else PROP_TEX_STAR_SPARK
			var sb_cnt: int = 4 if reduced else (6 + tier * 2)
			_spawn_prop_radial_burst(sb_prop, "imp_shatter", sb_cnt, target_pt, Vector2(dir_sign * 0.5, -0.35), tint, core_col, 0.0, _scale_beat_ms(380 + tier * 40), scale_r, 0.36, 18.0, 30.0, 95.0, 235.0, 180.0)
			if not reduced:
				var sh_motes: Array[Dictionary] = _build_element_motes(target_pt, "ice", tint, 8 + tier * 2, dir_sign, false)
				_spawn_mote_burst(sh_motes, "shard", tint, core_col, 0.0, _scale_beat_ms(280), 0.88, "vfx_stage", shadow_col)
		"vortex_implosion":
			var vx_ms: int = _scale_beat_ms(340 + tier * 45)
			_spawn_ink_ring(target_pt, target_pt, tint, core_col, base_diam * 1.22, 2.0, 0.066, 0.0, vx_ms, 0.52 if reduced else 0.90, post_dt, true, true)
			if not reduced:
				var vx_motes: Array[Dictionary] = _build_inward_charge_motes(target_pt, core_col, 10 + tier * 2)
				_spawn_mote_burst(vx_motes, "ember", tint, core_col, 0.0, _scale_beat_ms(260), 0.88, "vfx_stage", shadow_col)
		"seal_stamp":
			var ss_ms: int = _scale_beat_ms(360 + tier * 50)
			_spawn_ink_ring(target_pt, target_pt, tint, core_col, base_diam * 1.05, 3.0, 0.064, 0.0, ss_ms, 0.56 if reduced else 0.92, post_dt, true)
			var seal_tex: String = _prop_path_for_id(prop_id) if prop_id != "" else PROP_TEX_TALISMAN
			_spawn_painted_prop({
				"node_name": "VfxSealStamp_" + target_side,
				"tag": "imp_seal_stamp",
				"tex_path": seal_tex,
				"mode": "glint_beacon",
				"pos": target_pt,
				"rot0": 0.0,
				"spin": 0.6 * dir_sign,
				"size": Vector2(58.0, 58.0) * scale_r,
				"tint": tint,
				"tint_strength": 0.38,
				"rim_color": core_col,
				"rim_strength": 1.15,
				"burn_color": core_col,
				"burn_dir": 0.0,
				"delay": 0.0,
				"dur_ms": ss_ms,
				"opacity": 0.94,
				"z_index": 1,
			})
		"radial_bloom":
			var rb_ms: int = _scale_beat_ms(280 + tier * 35)
			_spawn_ink_ring(target_pt, target_pt, tint, core_col, base_diam * 0.94, 1.0, 0.058, 0.0, rb_ms, 0.42 if reduced else 0.72, post_dt, true)


# ---------------------------------------------------------------------------
# Internal: All 28 Living Calligraphic Brush-Stroke Archetypes
# ---------------------------------------------------------------------------

func _spawn_archetype_choreography(
	archetype: String,
	element: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	used_icon_palette: bool,
	origin_pt: Vector2,
	target_pt: Vector2,
	stage_sz: Vector2,
	dir_sign: float,
	base_delay_ms: int,
	base_dur_ms: int,
	b_scale: float,
	rot_deg: float,
	intensity: float,
	tier: int,
	energy_boost: float = 1.0,
	particle_mult: float = 1.0,
	art_id: String = "",
	target_side: String = "B",
	ward_intercept: bool = false,
	weapon_meta: Dictionary = {}
) -> Dictionary:
	var reduced: bool = _effective_reduced_motion()
	var count: int = 0
	var min_ms: int = 999999
	var basic_choreo_style: String = ""
	var s_eff: float = clampf(b_scale, 0.65, 1.85)
	var sc_p := func(n: int) -> int: return maxi(4, int(round(float(n) * particle_mult)))
	var hit_pt_fn := func() -> Vector2:
		return _portrait_random_hit_point(target_side, ward_intercept, 1.0)
	var elem_mote_style: String = _mote_style_for_element(element)
	var base_w: float = clampf((15.0 + float(tier) * 4.0) * s_eff * clampf(intensity * 0.85, 0.75, 1.35), 9.0, 52.0)
	var rot_rad: float = deg_to_rad(clampf(rot_deg, -35.0, 35.0)) * 0.45
	var d_sec: float = float(base_delay_ms) / 1000.0
	var anchor_center: Vector2 = _ward_barrier_local_center(target_side) if ward_intercept else _portrait_hit_center(target_side)
	var mid_pt: Vector2 = origin_pt.lerp(anchor_center, 0.5)
	var sky_y: float = maxf(10.0, stage_sz.y * 0.04)
	var top_y: float = clampf(stage_sz.y * 0.08, 22.0, 44.0)
	var floor_y: float = minf(stage_sz.y - 10.0, stage_sz.y * 0.94)
	var bot_y: float = maxf(top_y + 110.0, stage_sz.y - 20.0)
	var behind_x: float = (
		clampf(anchor_center.x - dir_sign * 36.0, 22.0, maxf(24.0, stage_sz.x - 22.0))
		if ward_intercept
		else clampf(anchor_center.x + dir_sign * 145.0, 22.0, maxf(24.0, stage_sz.x - 22.0))
	)
	var far_front_x: float = clampf(mid_pt.x - dir_sign * 42.0, 22.0, maxf(24.0, stage_sz.x - 22.0))
	var behind_ang: float = 0.0 if dir_sign > 0.0 else PI
	var front_ang: float = PI if dir_sign > 0.0 else 0.0
	var dur_s: int = maxi(MIN_BEAT_MS, base_dur_ms)
	var bright_core: Color = core_col if used_icon_palette else core_col.lerp(_COLOR_IVORY, 0.35)
	var travel_ms: int = _scale_flight_ms(290 if tier <= 1 else (315 if tier == 2 else 345))
	var arrive_sec: float = d_sec + float(travel_ms) * 0.00072
	var arrival_ms: int = int(round(float(travel_ms) * 0.72))
	var is_coin_art: bool = _art_is_coin(art_id)
	var is_pine_art: bool = _art_is_pine_bamboo(art_id)
	var is_feather_art: bool = _art_is_feather(art_id, element)

	# Launch Flare at Attacker's launch edge for all real arts (Tier >= 1).
	if tier >= 1:
		var flare_ms: int = _spawn_launch_flare(origin_pt, target_pt, tint, bright_core, shadow_col, d_sec, tier)
		count += 1
		min_ms = mini(min_ms, flare_ms)

	match archetype:
		# ---- SWORD / BLADE FAMILY (Multi-Lane High/Low Pincer Volleys + Crossing Blade Arcs) ----
		"single_slash":
			if tier == 0:
				# W2-18 + MP-15: weapon-aware basic-attack choreography (staff/polearm thrust & blunt sweep,
				# sword lunge, saber cleave, palm shockwave), falling back to choreo_idx % 3 when unspecified.
				var c_side_b: String = "A" if dir_sign > 0.0 else "B"
				var arc_sgn: float = float(_basic_arc_toggle.get(c_side_b, 1.0))
				_basic_arc_toggle[c_side_b] = -arc_sgn
				var step_i: int = int(_basic_choreo_step.get(c_side_b, 0))
				_basic_choreo_step[c_side_b] = step_i + 1
				basic_choreo_style = resolve_basic_choreography(weapon_meta, step_i)
				var t0_travel: int = _scale_flight_ms(
					225 if basic_choreo_style == "staff" else (235 if basic_choreo_style == "sword" else (260 if basic_choreo_style == "saber" else 245))
				)
				var t0_arrive: float = d_sec + float(t0_travel) * 0.00068
				arrival_ms = int(round(float(t0_travel) * 0.68))
				if basic_choreo_style == "staff":
					# Staff / Polearm — alternates linear shaft thrust vs wide blunt sweep (zero blade arc).
					var is_sweep: bool = (step_i % 2) == 1
					var st_ctrl: Vector2 = mid_pt + Vector2(0.0, (46.0 if is_sweep else 10.0) * arc_sgn)
					if not reduced:
						var st_pts: PackedVector2Array = _quad_bezier(origin_pt, st_ctrl, target_pt, 14)
						_spawn_ink_ribbon(st_pts, tint, bright_core, (13.0 if is_sweep else 10.5) * s_eff, d_sec, t0_travel, 0.26, 0.84, 0.56, shadow_col)
						count += 1
					_spawn_energy_bolt(1, origin_pt, st_ctrl, target_pt, Vector2(88.0, 88.0) * s_eff, shadow_col, tint, bright_core, d_sec, t0_travel, 0.82, 1, energy_boost, tier)
					var st_ring_ms: int = _scale_beat_ms(215)
					_spawn_ink_ring(target_pt, target_pt, tint, bright_core, (98.0 if is_sweep else 76.0) * s_eff, 1.0, 0.065, t0_arrive, st_ring_ms, 0.86)
					if not reduced:
						var st_sparks: Array[Dictionary] = _build_directional_motes(target_pt, Vector2(dir_sign, 0.18 * arc_sgn if is_sweep else 0.0), bright_core, sc_p.call(11))
						_spawn_mote_burst(st_sparks, "shard", tint, bright_core, t0_arrive, _scale_beat_ms(205), 0.84, "vfx_stage", shadow_col)
						count += 1
					count += 2
					min_ms = mini(min_ms, mini(t0_travel, st_ring_ms))
				elif basic_choreo_style == "sword":
					# Beat 0 — Sword lunge & angled parry flick
					var sw_ctrl: Vector2 = mid_pt + Vector2(0.0, -34.0 * arc_sgn)
					if not reduced:
						var sw_pts: PackedVector2Array = _quad_bezier(origin_pt, sw_ctrl, target_pt, 14)
						_spawn_ink_ribbon(sw_pts, tint, bright_core, 9.5 * s_eff, d_sec, t0_travel, 0.24, 0.80, 0.52, shadow_col)
						_spawn_ink_ring(mid_pt, mid_pt, tint, bright_core, 42.0 * s_eff, 1.0, 0.055, d_sec + float(t0_travel) * 0.00038, _scale_beat_ms(140), 0.62)
						count += 2
					_spawn_energy_bolt(1, origin_pt, sw_ctrl, target_pt, Vector2(82.0, 82.0) * s_eff, shadow_col, tint, bright_core, d_sec, t0_travel, 0.82, 1, energy_boost, tier)
					var sw_arc_ms: int = _scale_beat_ms(195)
					_spawn_blade_arc(target_pt + Vector2(-dir_sign * 10.0, 0.0), shadow_col, tint, bright_core, 134.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(18.0 * dir_sign * arc_sgn) + rot_rad, dir_sign * arc_sgn, 0.22, t0_arrive, sw_arc_ms, 0.84, energy_boost)
					if not reduced:
						var sw_sparks: Array[Dictionary] = _build_directional_motes(target_pt, Vector2(dir_sign, -0.25 * arc_sgn), bright_core, sc_p.call(10))
						_spawn_mote_burst(sw_sparks, "shard", tint, bright_core, t0_arrive, _scale_beat_ms(195), 0.84, "vfx_stage", shadow_col)
						count += 1
					count += 2
					min_ms = mini(min_ms, mini(t0_travel, sw_arc_ms))
				elif basic_choreo_style == "saber":
					# Beat 1 — Heavy Saber crescent cleave
					var sb_ctrl: Vector2 = mid_pt + Vector2(0.0, -58.0 * arc_sgn)
					if not reduced:
						var sb_pts: PackedVector2Array = _quad_bezier(origin_pt, sb_ctrl, target_pt, 16)
						_spawn_ink_ribbon(sb_pts, tint.lerp(bright_core, 0.16), bright_core, 12.5 * s_eff, d_sec, t0_travel, 0.30, 0.84, 0.60, shadow_col)
						count += 1
					_spawn_energy_bolt(1, origin_pt, sb_ctrl, target_pt, Vector2(92.0, 92.0) * s_eff, shadow_col, tint, bright_core, d_sec, t0_travel, 0.84, 1, energy_boost, tier)
					var sb_arc_ms: int = _scale_beat_ms(220)
					_spawn_blade_arc(target_pt + Vector2(-dir_sign * 8.0, 0.0), shadow_col, tint.lerp(bright_core, 0.12), bright_core, 152.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) - deg_to_rad(24.0 * dir_sign * arc_sgn) + rot_rad, -dir_sign * arc_sgn, 0.30, t0_arrive, sb_arc_ms, 0.88, energy_boost)
					if not reduced:
						var sb_sparks: Array[Dictionary] = _build_directional_motes(target_pt, Vector2(dir_sign, 0.30 * arc_sgn), bright_core, sc_p.call(12))
						_spawn_mote_burst(sb_sparks, "shard", tint, bright_core, t0_arrive, _scale_beat_ms(215), 0.86, "vfx_stage", shadow_col)
						count += 1
					count += 2
					min_ms = mini(min_ms, mini(t0_travel, sb_arc_ms))
				else:
					# Beat 2 — Twin Palm qi clash & shockwave pulse
					var pm_ctrl_a: Vector2 = mid_pt + Vector2(0.0, -30.0)
					var pm_ctrl_b: Vector2 = mid_pt + Vector2(0.0, 30.0)
					if not reduced:
						_spawn_ink_ribbon(_quad_bezier(origin_pt, pm_ctrl_a, target_pt, 12), tint, bright_core, 8.0 * s_eff, d_sec, t0_travel, 0.22, 0.72, 0.48, shadow_col)
						_spawn_ink_ribbon(_quad_bezier(origin_pt, pm_ctrl_b, target_pt, 12), tint.lerp(bright_core, 0.20), bright_core, 8.0 * s_eff, d_sec + 0.015, t0_travel, 0.22, 0.72, 0.48, shadow_col)
						count += 2
					_spawn_energy_bolt(1, origin_pt, mid_pt, target_pt, Vector2(86.0, 86.0) * s_eff, shadow_col, tint, bright_core, d_sec, t0_travel, 0.82, 1, energy_boost, tier)
					var pm_ring_ms: int = _scale_beat_ms(210)
					_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 86.0 * s_eff, 1.0, 0.068, t0_arrive, pm_ring_ms, 0.84)
					if not reduced:
						var pm_sparks: Array[Dictionary] = _build_directional_motes(target_pt, Vector2(dir_sign, 0.0), bright_core, sc_p.call(11))
						_spawn_mote_burst(pm_sparks, "ember", tint, bright_core, t0_arrive, _scale_beat_ms(205), 0.82, "vfx_stage", shadow_col)
						count += 1
					count += 2
					min_ms = mini(min_ms, mini(t0_travel, pm_ring_ms))
			else:
				# Bold full-stage high & low cubic sweeps diving steeply (55..78 deg) / hooking upward (-50..-75 deg) into portrait center!
				var sq_stag: int = _scale_delay_ms(34 if tier >= 3 else 46)
				var sq_sz: Vector2 = Vector2(124.0, 124.0) * s_eff
				var sq_lanes: Array = (
					[[top_y, -1.0], [bot_y, 1.0]] if tier == 1
					else ([[top_y, -1.0], [bot_y, 1.0], [mid_pt.y, 0.0]] if tier == 2
					else [[top_y, -1.0], [bot_y, 1.0], [lerpf(top_y, mid_pt.y, 0.45), -0.5], [lerpf(mid_pt.y, bot_y, 0.55), 0.5], [mid_pt.y, 0.0]])
				)
				var sq_hits: Array[Vector2] = []
				for i in sq_lanes.size():
					var lane_y: float = float(sq_lanes[i][0])
					var lane_sgn: float = float(sq_lanes[i][1])
					var p0_i: Vector2 = origin_pt + Vector2(0.0, lane_sgn * 18.0)
					var hit_i: Vector2 = target_pt if i == 0 else hit_pt_fn.call()
					sq_hits.append(hit_i)
					var dt_i: float = d_sec + float(i * sq_stag) / 1000.0
					var col_i: Color = tint if (i % 2 == 0) else tint.lerp(bright_core, 0.22)
					if is_zero_approx(lane_sgn):
						_spawn_energy_bolt(1, p0_i, mid_pt + Vector2(0.0, -18.0), hit_i, sq_sz * 0.96, shadow_col, col_i, bright_core, dt_i, travel_ms, 0.96, 1, energy_boost, tier)
					else:
						var c1_i := Vector2(lerpf(p0_i.x, hit_i.x, 0.34), lane_y)
						var c2_i := Vector2(hit_i.x - dir_sign * 64.0, lane_y)
						_spawn_energy_bolt_cubic(1, p0_i, c1_i, c2_i, hit_i, sq_sz * (1.06 if i == 0 else 0.96), shadow_col, col_i, bright_core, dt_i, travel_ms, 0.96, 1, energy_boost, tier)
					count += 1
					if i > 0:
						count += _spawn_projectile_hit_ping(hit_i, hit_i - p0_i, col_i, bright_core, shadow_col, dt_i + float(travel_ms) * 0.00072, s_eff, "shard", reduced)
				if tier >= 3:
					# Behind-target sweeping orbital spiral blade whipping in from the defender's outer flank!
					var sp_hit: Vector2 = hit_pt_fn.call()
					var sp_dur_ms: int = _scale_flight_ms(360)
					_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 16.0, 0.0), sp_hit, 152.0, front_ang - 0.35 * dir_sign, deg_to_rad(250.0) * dir_sign, sq_sz * 1.04, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + 0.04, sp_dur_ms, 0.96, 1, energy_boost, tier)
					count += 1 + _spawn_projectile_hit_ping(sp_hit, Vector2(-dir_sign, -0.25), tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.04 + float(sp_dur_ms) * 0.00078, s_eff, "shard", reduced)
				if not reduced:
					var wake_motes: Array[Dictionary] = _build_trail_motes(origin_pt, Vector2(mid_pt.x, top_y), target_pt, bright_core, sc_p.call(10))
					_spawn_mote_burst(wake_motes, "shard", tint, bright_core, d_sec + 0.02, travel_ms, 0.86, "vfx_stage", shadow_col)
					count += 1
				var arc_dur: int = _scale_beat_ms(maxi(290, base_dur_ms))
				var slash_ang: float = (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(20.0 * dir_sign) + rot_rad
				var arc2_pt: Vector2 = sq_hits[1] if sq_hits.size() > 1 else target_pt
				_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, 202.0 * s_eff, slash_ang, dir_sign, 0.31, arrive_sec, arc_dur, 0.98, energy_boost)
				_spawn_blade_arc(arc2_pt, shadow_col, tint.lerp(bright_core, 0.18), bright_core, 196.0 * s_eff, slash_ang - deg_to_rad(46.0 * dir_sign), -dir_sign, 0.30, arrive_sec + 0.04, arc_dur, 0.94, energy_boost)
				count += 2
				if tier >= 3:
					var arc3_pt: Vector2 = sq_hits[2] if sq_hits.size() > 2 else hit_pt_fn.call()
					_spawn_blade_arc(arc3_pt, shadow_col, tint, bright_core, 224.0 * s_eff, slash_ang + deg_to_rad(64.0 * dir_sign), dir_sign, 0.36, arrive_sec + 0.075, arc_dur, 0.98, energy_boost)
					count += 1
				if is_coin_art:
					count += _spawn_prop_radial_burst(PROP_TEX_GOLD_COIN, "coin_slash", 6 if reduced else (10 + tier * 3), target_pt, Vector2(dir_sign, -0.35), tint, bright_core, arrive_sec, _scale_beat_ms(480), s_eff, 0.22, 22.0, 32.0, 95.0, 235.0, 240.0)
				elif is_feather_art:
					count += _spawn_prop_radial_burst(PROP_TEX_PHOENIX_FEATHER, "feather_slash", 6 if reduced else (10 + tier * 4), target_pt, Vector2(dir_sign * 0.7, -0.55), tint, bright_core, arrive_sec, _scale_beat_ms(520), s_eff, 0.50, 24.0, 38.0, 85.0, 215.0, 60.0)
				var ping_ms: int = _scale_beat_ms(230)
				_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 114.0 * s_eff, 1.0 if tier < 2 else 2.0, 0.064, arrive_sec, ping_ms, 0.80)
				_spawn_gpu_particles(target_pt, sc_p.call(20), 0.40, arrive_sec, bright_core, tint, Vector2(dir_sign * 0.85, -0.35).normalized(), 58.0, 130.0, 315.0, Vector2(0.0, 320.0), 0.38, 0.92, 14.0, 0.92)
				count += 1
				min_ms = mini(min_ms, mini(travel_ms, mini(arc_dur, ping_ms)))

		"cross_x_cleave":
			var cx_travel: int = _scale_flight_ms(295)
			var cx_dur: int = _scale_beat_ms(maxi(300, base_dur_ms))
			var cx_stag: int = _scale_delay_ms(42 if tier >= 3 else 58)
			var arr_a: float = d_sec + float(cx_travel) * 0.00072
			var arr_b: float = d_sec + float(cx_stag) / 1000.0 + float(cx_travel) * 0.00072
			arrival_ms = int(round(float(cx_travel) * 0.72))
			# Full-stage top-border steep dive + bottom-border upward hook crossing into scattered portrait strikes!
			var cx_sz: Vector2 = Vector2(128.0, 128.0) * s_eff
			var cx_hit_b: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(1, origin_pt + Vector2(0.0, -18.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.34), top_y), Vector2(target_pt.x - dir_sign * 62.0, top_y), target_pt, cx_sz, shadow_col, tint, bright_core, d_sec, cx_travel, 0.96, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(1, origin_pt + Vector2(0.0, 18.0), Vector2(lerpf(origin_pt.x, cx_hit_b.x, 0.34), bot_y), Vector2(cx_hit_b.x - dir_sign * 62.0, bot_y), cx_hit_b, cx_sz, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + float(cx_stag) / 1000.0, cx_travel, 0.96, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(cx_hit_b, Vector2(dir_sign, -0.45), tint.lerp(bright_core, 0.22), bright_core, shadow_col, arr_b, s_eff, "shard", reduced)
			var cx_hit_c: Vector2 = target_pt
			if tier >= 2:
				# Sweeping orbital spiral cleave looping around behind the defender's outer flank!
				var cx_s1: Vector2 = hit_pt_fn.call()
				var cx_s1_ms: int = _scale_flight_ms(345)
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 18.0, 0.0), cx_s1, 152.0, front_ang - 0.45 * dir_sign, deg_to_rad(245.0) * dir_sign, cx_sz * 1.02, shadow_col, tint.lerp(bright_core, 0.20), bright_core, d_sec + 0.032, cx_s1_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(cx_s1, Vector2(-dir_sign, -0.2), tint.lerp(bright_core, 0.20), bright_core, shadow_col, d_sec + 0.032 + float(cx_s1_ms) * 0.00078, s_eff, "shard", reduced)
			if tier >= 3:
				# Counter-rotating rear-flank orbital cleave + piercing center cross-lance!
				var cx_s2: Vector2 = hit_pt_fn.call()
				var cx_s2_ms: int = _scale_flight_ms(360)
				cx_hit_c = hit_pt_fn.call()
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 18.0, 0.0), cx_s2, 158.0, front_ang + 0.45 * dir_sign, -deg_to_rad(255.0) * dir_sign, cx_sz * 1.06, shadow_col, tint, bright_core, d_sec + 0.048, cx_s2_ms, 0.96, 1, energy_boost, tier)
				_spawn_energy_bolt(2, origin_pt, origin_pt.lerp(cx_hit_c, 0.5), cx_hit_c, Vector2(188.0, 74.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + 0.06, cx_travel, 0.98, 1, energy_boost, tier)
				count += 2
				count += _spawn_projectile_hit_ping(cx_s2, Vector2(-dir_sign, 0.25), tint, bright_core, shadow_col, d_sec + 0.048 + float(cx_s2_ms) * 0.00078, s_eff, "shard", reduced)
				count += _spawn_projectile_hit_ping(cx_hit_c, cx_hit_c - origin_pt, tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.06 + float(cx_travel) * 0.00072, s_eff, "shard", reduced)
			_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, 200.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(-30.0 * dir_sign) + rot_rad, dir_sign, 0.31, arr_a, cx_dur, 0.96, energy_boost)
			_spawn_blade_arc(cx_hit_b, shadow_col, tint, bright_core, 204.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(32.0 * dir_sign) + rot_rad, -dir_sign, 0.32, arr_b, cx_dur, 0.96, energy_boost)
			count += 2
			if tier >= 3:
				_spawn_blade_arc(cx_hit_c, shadow_col, tint.lerp(bright_core, 0.22), bright_core, 224.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + rot_rad, dir_sign, 0.36, arr_b + 0.04, cx_dur, 0.98, energy_boost)
				count += 1
			if is_feather_art:
				count += _spawn_prop_radial_burst(PROP_TEX_PHOENIX_FEATHER, "feather_x", 6 if reduced else (10 + tier * 4), target_pt, Vector2(dir_sign * 0.6, -0.5), tint, bright_core, arr_b, _scale_beat_ms(520), s_eff, 0.48, 24.0, 36.0, 88.0, 215.0, 55.0)
			var ping_ms: int = _scale_beat_ms(260)
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 128.0 * s_eff, 2.0, 0.068, arr_b, ping_ms, 0.80)
			_spawn_gpu_particles(target_pt, sc_p.call(24), 0.42, arr_b, bright_core, tint, Vector2(dir_sign, -0.20).normalized(), 72.0, 135.0, 330.0, Vector2(0.0, 340.0), 0.42, 0.96, 16.0, 0.92)
			count += 1
			min_ms = mini(min_ms, mini(cx_travel, mini(cx_dur, ping_ms)))

		"triple_flurry":
			var fl_cnt: int = 3 if tier <= 1 else (4 if tier == 2 else 6)
			var angles: Array[float] = [-34.0, 26.0, -24.0, 32.0, -40.0, 14.0]
			var fl_lane_ys: Array[float] = [top_y, bot_y, lerpf(top_y, mid_pt.y, 0.40), lerpf(mid_pt.y, bot_y, 0.60), top_y + 10.0, bot_y - 10.0]
			var stag_ms: int = _scale_delay_ms(38 if tier >= 3 else 52)
			var fl_travel: int = _scale_flight_ms(280)
			var sub_dur: int = _scale_beat_ms(maxi(240, int(round(float(base_dur_ms) * 0.82))))
			arrival_ms = int(round(float(fl_travel) * 0.72))
			for i in fl_cnt:
				var rad: float = deg_to_rad(angles[i % angles.size()] * dir_sign) + rot_rad * 0.4
				var c_pt: Vector2 = target_pt if i == 0 else hit_pt_fn.call()
				var t_d: float = d_sec + float(i * stag_ms) / 1000.0
				var t_arr: float = t_d + float(fl_travel) * 0.00072
				var is_fin: bool = (i == fl_cnt - 1 and tier >= 3)
				var b_sz_f: Vector2 = (Vector2(142.0, 142.0) if is_fin else Vector2(114.0, 114.0)) * s_eff
				var ly: float = fl_lane_ys[i % fl_lane_ys.size()]
				var p0_f: Vector2 = origin_pt + Vector2(0.0, -18.0 if ly < mid_pt.y else 18.0)
				var fl_col: Color = tint if i % 2 == 0 else tint.lerp(bright_core, 0.22)
				_spawn_energy_bolt_cubic(1, p0_f, Vector2(lerpf(p0_f.x, c_pt.x, 0.34), ly), Vector2(c_pt.x - dir_sign * 64.0, ly), c_pt, b_sz_f, shadow_col, fl_col, bright_core, t_d, fl_travel, 0.96, 1, energy_boost, tier)
				_spawn_blade_arc(c_pt, shadow_col, tint, bright_core, (172.0 + float(i) * 8.0) * s_eff, (0.0 if dir_sign > 0.0 else PI) + rad, dir_sign if (i % 2 == 0) else -dir_sign, 0.28 + (0.05 if is_fin else 0.0), t_arr, sub_dur, 0.95, energy_boost)
				count += 2
				if i > 0:
					count += _spawn_projectile_hit_ping(c_pt, c_pt - p0_f, fl_col, bright_core, shadow_col, t_arr, s_eff, "shard", reduced)
				min_ms = mini(min_ms, mini(fl_travel, sub_dur))
			if tier >= 3:
				var fl_sp_hit: Vector2 = hit_pt_fn.call()
				var fl_sp_ms: int = _scale_flight_ms(345)
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 18.0, 0.0), fl_sp_hit, 150.0, behind_ang - 0.5 * dir_sign, deg_to_rad(235.0) * dir_sign, Vector2(138.0, 138.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.06, fl_sp_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(fl_sp_hit, Vector2(-dir_sign, -0.2), tint, bright_core, shadow_col, d_sec + 0.06 + float(fl_sp_ms) * 0.00078, s_eff, "shard", reduced)
			var fl_imp: float = d_sec + float(stag_ms) / 1000.0 + float(fl_travel) * 0.00072
			if is_feather_art:
				count += _spawn_prop_radial_burst(PROP_TEX_PHOENIX_FEATHER, "feather_flurry", 6 if reduced else (12 + tier * 4), target_pt, Vector2(dir_sign * 0.7, -0.45), tint, bright_core, fl_imp, _scale_beat_ms(540), s_eff, 0.48, 22.0, 36.0, 90.0, 220.0, 50.0)
			_spawn_gpu_particles(target_pt, sc_p.call(24), 0.42, fl_imp, bright_core, tint, Vector2(dir_sign, -0.15).normalized(), 70.0, 125.0, 310.0, Vector2(0.0, 310.0), 0.38, 0.92, 18.0, 0.86)

		"blood_lotus_burst":
			var crimson: Color = tint if (used_icon_palette or _colourblind) else tint.lerp(_PALETTE_NORMAL["blood"], 0.45)
			var bl_hi: Vector2 = Vector2(mid_pt.x, top_y + 12.0)
			var bl_lo: Vector2 = Vector2(mid_pt.x, bot_y - 12.0)
			# Twin full-stage cubic S-curves sweeping top-to-bottom & bottom-to-top + counter-rotating orbital maelstrom spirals + ground-up pillar!
			var bl_h2: Vector2 = hit_pt_fn.call()
			var bl_h3: Vector2 = hit_pt_fn.call()
			var bl_h4: Vector2 = hit_pt_fn.call()
			var bl_hup: Vector2 = hit_pt_fn.call()
			var bl_sp_ms: int = _scale_flight_ms(355)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, -14.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.30), top_y), Vector2(lerpf(origin_pt.x, target_pt.x, 0.74), bot_y), target_pt, Vector2(154.0, 84.0) * s_eff, shadow_col, crimson, bright_core, d_sec, travel_ms, 0.96, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 14.0), Vector2(lerpf(origin_pt.x, bl_h2.x, 0.30), bot_y), Vector2(lerpf(origin_pt.x, bl_h2.x, 0.74), top_y), bl_h2, Vector2(148.0, 80.0) * s_eff, shadow_col, crimson.lerp(bright_core, 0.22), bright_core, d_sec + 0.032, travel_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, bl_h3, 148.0, front_ang, deg_to_rad(265.0) * dir_sign, Vector2(144.0, 80.0) * s_eff, shadow_col, crimson, bright_core, d_sec + 0.025, bl_sp_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, bl_h4, 148.0, behind_ang, -deg_to_rad(265.0) * dir_sign, Vector2(144.0, 80.0) * s_eff, shadow_col, crimson.lerp(bright_core, 0.24), bright_core, d_sec + 0.045, bl_sp_ms, 0.94, 1, energy_boost, tier)
			var bl_up_p0 := Vector2(bl_hup.x, floor_y)
			var bl_up_p1 := bl_hup + Vector2(0.0, -68.0)
			_spawn_energy_bolt(0, bl_up_p0, bl_up_p0.lerp(bl_up_p1, 0.5), bl_up_p1, Vector2(156.0, 92.0) * s_eff, shadow_col, crimson, bright_core, arrive_sec - 0.04, _scale_flight_ms(285), 0.94, 1, energy_boost, tier)
			count += 5
			count += _spawn_projectile_hit_ping(bl_h2, Vector2(dir_sign, 0.35), crimson.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.032 + float(travel_ms) * 0.00072, s_eff, "petal", reduced)
			count += _spawn_projectile_hit_ping(bl_h3, Vector2(dir_sign, -0.35), crimson, bright_core, shadow_col, d_sec + 0.025 + float(bl_sp_ms) * 0.00078, s_eff, "petal", reduced)
			count += _spawn_projectile_hit_ping(bl_h4, Vector2(-dir_sign, -0.35), crimson.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.045 + float(bl_sp_ms) * 0.00078, s_eff, "petal", reduced)
			if tier >= 3:
				var bl_h5: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt(0, origin_pt, origin_pt.lerp(bl_h5, 0.5), bl_h5, Vector2(162.0, 96.0) * s_eff, shadow_col, crimson, bright_core, d_sec + 0.055, travel_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(bl_h5, bl_h5 - origin_pt, crimson, bright_core, shadow_col, d_sec + 0.055 + float(travel_ms) * 0.00072, s_eff, "petal", reduced)
			var stream_cnt: int = 4 if reduced else (8 if tier <= 1 else (10 if tier == 2 else 12))
			count += _spawn_prop_stream(PROP_TEX_LOTUS_PETAL, "lotus_blood_hi", stream_cnt / 2, origin_pt + Vector2(0.0, -10.0), bl_hi, target_pt, crimson, bright_core, d_sec, travel_ms, s_eff, 0.64, 20.0, 30.0)
			count += _spawn_prop_stream(PROP_TEX_LOTUS_PETAL, "lotus_blood_lo", stream_cnt - (stream_cnt / 2), origin_pt + Vector2(0.0, 12.0), bl_lo, target_pt, crimson, bright_core, d_sec + 0.03, travel_ms, s_eff, 0.64, 20.0, 30.0)
			var ring_ms: int = _scale_beat_ms(maxi(360, base_dur_ms))
			_spawn_ink_ring(target_pt, target_pt, crimson, bright_core, 162.0 * s_eff, 2.0, 0.064, arrive_sec, ring_ms, 0.86)
			var pet_count: int = 10 if reduced else (20 if tier <= 1 else (24 if tier == 2 else 30))
			var pet_dur: int = _scale_beat_ms(maxi(580, base_dur_ms + 140))
			var s_pet: int = _next_seed()
			for i in pet_count:
				var base_ang: float = (float(i) / float(pet_count)) * TAU + _hash01(s_pet + i * 7) * 0.45
				var p_sz: float = (22.0 + 16.0 * _hash01(s_pet + i * 13)) * clampf(s_eff, 0.80, 1.48)
				_spawn_painted_prop({
					"tag": "lotus_blood_%d" % i,
					"tex_path": PROP_TEX_LOTUS_PETAL,
					"mode": "petal_vortex",
					"center": Vector2(target_pt.x, minf(floor_y - 16.0, target_pt.y + 42.0)),
					"base_ang": base_ang,
					"r0": 14.0 + 18.0 * _hash01(s_pet + i * 5),
					"r1": (66.0 + 58.0 * _hash01(s_pet + i * 11)) * clampf(s_eff, 0.85, 1.45),
					"orbit_speed": (2.3 + 1.6 * _hash01(s_pet + i * 17)) * (1.0 if i % 2 == 0 else -1.0),
					"rise_px": 94.0 + 76.0 * _hash01(s_pet + i * 19),
					"flutter_freq": 1.6 + 1.3 * _hash01(s_pet + i * 23),
					"flutter_amp": 10.0 + 9.0 * _hash01(s_pet + i * 29),
					"phase": float(i) * 0.85,
					"size": Vector2(p_sz, p_sz),
					"tint": crimson,
					"tint_strength": 0.64,
					"rim_color": bright_core,
					"rim_strength": 0.92,
					"burn_color": bright_core,
					"burn_dir": 0.0,
					"delay": arrive_sec + float(i % 5) * 0.020,
					"dur_ms": pet_dur,
					"opacity": 0.94,
					"z_index": 1,
				})
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.58, arrive_sec, crimson, shadow_col, Vector2(0.0, -0.5), 160.0, 32.0, 96.0, Vector2(0.0, -40.0), 0.28, 0.58, 26.0, 0.74)
			_spawn_gpu_particles(target_pt + Vector2(0.0, 22.0), sc_p.call(24), 0.62, arrive_sec, bright_core, crimson, Vector2(0.0, -1.0), 70.0, 50.0, 140.0, Vector2(0.0, -75.0), 0.38, 0.88, 38.0, 0.52)
			count += 1 + pet_count
			min_ms = mini(min_ms, mini(travel_ms, mini(ring_ms, pet_dur)))

		# ---- PROJECTILE / SWEEPING ARC FAMILY ----
		"crescent_wave":
			var cw_stag: int = _scale_delay_ms(32 if tier >= 3 else 46)
			var cw_sz: Vector2 = Vector2(138.0, 138.0) * s_eff
			# Wide full-stage high dive (top_y) + low upward hook (bot_y) + S-curve / orbital flank waves on T2/T3!
			var cw_hit2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(1, origin_pt + Vector2(0.0, -16.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.32), top_y), Vector2(target_pt.x - dir_sign * 66.0, top_y), target_pt, cw_sz, shadow_col, tint, bright_core, d_sec, travel_ms, 0.96, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(1, origin_pt + Vector2(0.0, 16.0), Vector2(lerpf(origin_pt.x, cw_hit2.x, 0.32), bot_y), Vector2(cw_hit2.x - dir_sign * 66.0, bot_y), cw_hit2, cw_sz * 0.96, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + float(cw_stag) / 1000.0, travel_ms, 0.96, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(cw_hit2, Vector2(dir_sign, -0.4), tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + float(cw_stag) / 1000.0 + float(travel_ms) * 0.00072, s_eff, elem_mote_style, reduced)
			if tier >= 2:
				var cw_s1: Vector2 = hit_pt_fn.call()
				var cw_s1_ms: int = _scale_flight_ms(350)
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 18.0, 0.0), cw_s1, 152.0, front_ang - 0.40 * dir_sign, deg_to_rad(245.0) * dir_sign, cw_sz * 0.98, shadow_col, tint, bright_core, d_sec + 0.036, cw_s1_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(cw_s1, Vector2(-dir_sign, -0.25), tint, bright_core, shadow_col, d_sec + 0.036 + float(cw_s1_ms) * 0.00078, s_eff, elem_mote_style, reduced)
			if tier >= 3:
				var cw_s2: Vector2 = hit_pt_fn.call()
				var cw_s2_ms: int = _scale_flight_ms(365)
				var cw_s3: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 18.0, 0.0), cw_s2, 158.0, front_ang + 0.40 * dir_sign, -deg_to_rad(265.0) * dir_sign, cw_sz * 1.04, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + 0.052, cw_s2_ms, 0.96, 1, energy_boost, tier)
				_spawn_energy_bolt_cubic(1, origin_pt, Vector2(lerpf(origin_pt.x, cw_s3.x, 0.34), top_y + 18.0), Vector2(lerpf(origin_pt.x, cw_s3.x, 0.72), bot_y - 18.0), cw_s3, cw_sz * 0.96, shadow_col, tint, bright_core, d_sec + 0.068, travel_ms, 0.94, 1, energy_boost, tier)
				count += 2
				count += _spawn_projectile_hit_ping(cw_s2, Vector2(-dir_sign, 0.25), tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.052 + float(cw_s2_ms) * 0.00078, s_eff, elem_mote_style, reduced)
				count += _spawn_projectile_hit_ping(cw_s3, cw_s3 - origin_pt, tint, bright_core, shadow_col, d_sec + 0.068 + float(travel_ms) * 0.00072, s_eff, elem_mote_style, reduced)
			if not reduced:
				var cw_wake: Array[Dictionary] = _build_trail_motes(origin_pt, Vector2(mid_pt.x, top_y), target_pt, bright_core, sc_p.call(10))
				_spawn_mote_burst(cw_wake, "shard", tint, bright_core, d_sec + 0.02, travel_ms, 0.84, "vfx_stage", shadow_col)
				count += 1
			var cw_arc_ms: int = _scale_beat_ms(maxi(280, int(round(float(base_dur_ms) * 0.85))))
			_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, 206.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + rot_rad, dir_sign, 0.32, arrive_sec, cw_arc_ms, 0.96, energy_boost)
			_spawn_blade_arc(cw_hit2, shadow_col, tint.lerp(bright_core, 0.20), bright_core, 198.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) - rot_rad + deg_to_rad(36.0 * dir_sign), -dir_sign, 0.31, arrive_sec + 0.04, cw_arc_ms, 0.94, energy_boost)
			count += 2
			if is_feather_art:
				count += _spawn_prop_radial_burst(PROP_TEX_PHOENIX_FEATHER, "feather_cw", 6 if reduced else (10 + tier * 4), target_pt, Vector2(dir_sign * 0.7, -0.45), tint, bright_core, arrive_sec, _scale_beat_ms(520), s_eff, 0.48, 22.0, 36.0, 88.0, 215.0, 50.0)
			elif element.to_lower() in ["thuy", "water"]:
				count += _spawn_prop_radial_burst(PROP_TEX_WATER_SPLASH, "water_cw", 6 if reduced else (10 + tier * 4), target_pt, Vector2(dir_sign * 0.5, -0.7), tint, bright_core, arrive_sec, _scale_beat_ms(480), s_eff, 0.36, 22.0, 34.0, 95.0, 230.0, 220.0)
			elif element.to_lower() in ["bang", "ice", "cold"]:
				count += _spawn_prop_radial_burst(PROP_TEX_ICE_SHARD, "ice_cw", 6 if reduced else (10 + tier * 4), target_pt, Vector2(dir_sign * 0.5, -0.5), tint, bright_core, arrive_sec, _scale_beat_ms(480), s_eff, 0.34, 20.0, 32.0, 105.0, 250.0, 210.0)
			_spawn_gpu_particles(target_pt, sc_p.call(20), 0.40, arrive_sec, bright_core, tint, Vector2(dir_sign, -0.25).normalized(), 62.0, 115.0, 290.0, Vector2(0.0, 280.0), 0.40, 0.92, 14.0, 0.88)
			min_ms = mini(min_ms, mini(travel_ms, cw_arc_ms))

		"spear_pierce":
			var sp_travel: int = _scale_flight_ms(285)
			var start_sp: Vector2 = origin_pt + Vector2(-dir_sign * 10.0, 0.0)
			var end_sp: Vector2 = target_pt
			# Lead forward piercing qi-lance.
			_spawn_energy_bolt(2, start_sp, start_sp.lerp(end_sp, 0.5), end_sp, Vector2(166.0, 60.0) * s_eff, shadow_col, tint, bright_core, d_sec, sp_travel, 0.98, 1, energy_boost, tier)
			count += 1
			var sp_arr: float = d_sec + float(sp_travel) * 0.00072
			arrival_ms = int(round(float(sp_travel) * 0.72))
			# Blazing sustained Spirit-Lance Qi Beam (34 px narrow beam on T1; 64 px T2 / 96 px T3 colossal beam!).
			var sp_beam_w: float = 34.0 if tier <= 1 else (64.0 if tier == 2 else 96.0)
			var sp_beam_dur: int = _scale_beat_ms(340 if tier <= 1 else (495 if tier == 2 else 615))
			var sp_beam_delay: float = d_sec + (float(_scale_delay_ms(65)) / 1000.0 if tier >= 2 else 0.02)
			count += _spawn_qi_beam(start_sp, end_sp, sp_beam_w, shadow_col, tint, bright_core, 0.0, sp_beam_delay, sp_beam_dur, 0.96, energy_boost)
			min_ms = mini(min_ms, sp_beam_dur)
			if is_coin_art:
				# Bank-shot ricochet coins (e.g. general-last-coin-flick): banking off ceiling, floor, and behind-target outer flank!
				var ric_dur: int = _scale_flight_ms(340)
				var b_top := Vector2(lerpf(origin_pt.x, anchor_center.x, 0.56), top_y)
				var b_bot := Vector2(lerpf(origin_pt.x, anchor_center.x, 0.50), bot_y)
				var coin_h1: Vector2 = hit_pt_fn.call()
				var coin_h2: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt_ricochet(2, start_sp, b_top, coin_h1, 0.48, Vector2(146.0, 52.0) * s_eff, shadow_col, tint.lerp(_COLOR_BRASS, 0.35), bright_core, d_sec + 0.018, ric_dur, 0.98, 1, energy_boost, tier)
				_spawn_energy_bolt_ricochet(2, start_sp, b_bot, coin_h2, 0.48, Vector2(146.0, 52.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.25), bright_core, d_sec + 0.036, ric_dur, 0.98, 1, energy_boost, tier)
				count += 4
				count += _spawn_projectile_hit_ping(coin_h1, coin_h1 - b_top, tint.lerp(_COLOR_BRASS, 0.35), bright_core, shadow_col, d_sec + 0.018 + float(ric_dur) * 0.00080, s_eff, "shard", reduced)
				count += _spawn_projectile_hit_ping(coin_h2, coin_h2 - b_bot, tint.lerp(bright_core, 0.25), bright_core, shadow_col, d_sec + 0.036 + float(ric_dur) * 0.00080, s_eff, "shard", reduced)
				if tier >= 3:
					var b_back := Vector2(behind_x, lerpf(top_y, anchor_center.y, 0.38))
					var coin_h3: Vector2 = hit_pt_fn.call()
					var ric3_dur: int = _scale_flight_ms(365)
					_spawn_energy_bolt_ricochet(2, start_sp, b_back, coin_h3, 0.54, Vector2(158.0, 58.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.052, ric3_dur, 0.98, 1, energy_boost, tier)
					count += 2 + _spawn_projectile_hit_ping(coin_h3, coin_h3 - b_back, tint, bright_core, shadow_col, d_sec + 0.052 + float(ric3_dur) * 0.00082, s_eff, "shard", reduced)
				min_ms = mini(min_ms, ric_dur)
			if tier >= 2:
				# True 360-degree Off-Axis & Behind-Target Bombardment (8 on T2, 10 on T3 like corona-lance-of-totality)!
				var enc_cnt: int = 8 if tier == 2 else 10
				var enc_info: Dictionary = _spawn_radial_encirclement(target_pt, stage_sz, enc_cnt, 2, PROP_TEX_STAR_SPARK, shadow_col, tint, bright_core, d_sec, sp_travel, s_eff, energy_boost, tier, 80, target_side, ward_intercept)
				count += int(enc_info["count"])
				min_ms = mini(min_ms, int(enc_info["min_ms"]))
				arrival_ms = int(enc_info["arrival_ms"])
				sp_arr = d_sec + float(arrival_ms) / 1000.0
			elif tier == 1:
				# Tier 1: twin wide top/bottom flanking spears diving & hooking steeply onto scattered portrait spots!
				var sp_h1: Vector2 = hit_pt_fn.call()
				var sp_h2: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt_cubic(2, start_sp + Vector2(0.0, -18.0), Vector2(lerpf(start_sp.x, sp_h1.x, 0.36), top_y + 12.0), Vector2(sp_h1.x - dir_sign * 72.0, top_y + 12.0), sp_h1, Vector2(146.0, 50.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + 0.032, sp_travel, 0.94, 1, energy_boost, tier)
				_spawn_energy_bolt_cubic(2, start_sp + Vector2(0.0, 18.0), Vector2(lerpf(start_sp.x, sp_h2.x, 0.36), bot_y - 12.0), Vector2(sp_h2.x - dir_sign * 72.0, bot_y - 12.0), sp_h2, Vector2(146.0, 50.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + 0.048, sp_travel, 0.94, 1, energy_boost, tier)
				count += 2
				count += _spawn_projectile_hit_ping(sp_h1, Vector2(dir_sign, 0.45), tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.032 + float(sp_travel) * 0.00072, s_eff, "shard", reduced)
				count += _spawn_projectile_hit_ping(sp_h2, Vector2(dir_sign, -0.45), tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.048 + float(sp_travel) * 0.00072, s_eff, "shard", reduced)
			if is_coin_art:
				count += _spawn_prop_radial_burst(PROP_TEX_GOLD_COIN, "coin_spear", 6 if reduced else (10 + tier * 4), target_pt, Vector2(dir_sign, -0.35), tint, bright_core, sp_arr, _scale_beat_ms(480), s_eff, 0.20, 22.0, 32.0, 100.0, 240.0, 250.0)
			var tip_ring_ms: int = _scale_beat_ms(240)
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 118.0 * s_eff, 1.0 if tier < 2 else 2.0, 0.068, sp_arr, tip_ring_ms, 0.84)
			_spawn_mist_particles(target_pt, sc_p.call(10), 0.44, sp_arr, tint, shadow_col, Vector2(dir_sign, 0.0), 75.0, 48.0, 130.0, Vector2.ZERO, 0.24, 0.50, 14.0, 0.85)
			_spawn_gpu_particles(target_pt, sc_p.call(22), 0.38, sp_arr, bright_core, tint, Vector2(dir_sign, -0.10).normalized(), 64.0, 140.0, 340.0, Vector2(0.0, 240.0), 0.36, 0.88, 12.0, 0.92)
			count += 1
			min_ms = mini(min_ms, mini(sp_travel, tip_ring_ms))

		"phoenix_sweep":
			var ph_stag: int = _scale_delay_ms(32 if tier >= 3 else 44)
			var ph_arc_sz: Vector2 = Vector2(154.0, 132.0) * s_eff
			var ph_comet_sz: Vector2 = Vector2(144.0, 88.0) * s_eff
			# Wide full-stage high dive (top_y) + low upward hook (bot_y) + rear-flank orbital spiral phoenix waves on T2/T3!
			var ph_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(1, origin_pt + Vector2(0.0, -16.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.32), top_y), Vector2(target_pt.x - dir_sign * 64.0, top_y), target_pt, ph_arc_sz, shadow_col, tint, bright_core, d_sec, travel_ms, 0.96, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(0, origin_pt + Vector2(0.0, 16.0), Vector2(lerpf(origin_pt.x, ph_h2.x, 0.32), bot_y), Vector2(ph_h2.x - dir_sign * 64.0, bot_y), ph_h2, ph_comet_sz, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + float(ph_stag) / 1000.0, travel_ms, 0.96, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(ph_h2, Vector2(dir_sign, -0.45), tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + float(ph_stag) / 1000.0 + float(travel_ms) * 0.00072, s_eff, "ember", reduced)
			if tier >= 2:
				var ph_s1: Vector2 = hit_pt_fn.call()
				var ph_s1_ms: int = _scale_flight_ms(355)
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 18.0, 0.0), ph_s1, 154.0, front_ang - 0.35 * dir_sign, deg_to_rad(255.0) * dir_sign, ph_arc_sz * 1.02, shadow_col, tint, bright_core, d_sec + 0.032, ph_s1_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(ph_s1, Vector2(-dir_sign, -0.3), tint, bright_core, shadow_col, d_sec + 0.032 + float(ph_s1_ms) * 0.00078, s_eff, "ember", reduced)
			if tier >= 3:
				var ph_s2: Vector2 = hit_pt_fn.call()
				var ph_s2_ms: int = _scale_flight_ms(375)
				var ph_s3: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt_spiral(0, anchor_center + Vector2(dir_sign * 18.0, 0.0), ph_s2, 162.0, front_ang + 0.35 * dir_sign, -deg_to_rad(280.0) * dir_sign, ph_comet_sz * 1.08, shadow_col, tint.lerp(bright_core, 0.26), bright_core, d_sec + 0.052, ph_s2_ms, 0.96, 1, energy_boost, tier)
				_spawn_energy_bolt_cubic(1, origin_pt, Vector2(lerpf(origin_pt.x, ph_s3.x, 0.30), top_y + 12.0), Vector2(lerpf(origin_pt.x, ph_s3.x, 0.72), bot_y - 12.0), ph_s3, ph_arc_sz, shadow_col, tint, bright_core, d_sec + 0.068, travel_ms, 0.96, 1, energy_boost, tier)
				count += 2
				count += _spawn_projectile_hit_ping(ph_s2, Vector2(-dir_sign, 0.3), tint.lerp(bright_core, 0.26), bright_core, shadow_col, d_sec + 0.052 + float(ph_s2_ms) * 0.00078, s_eff, "ember", reduced)
				count += _spawn_projectile_hit_ping(ph_s3, ph_s3 - origin_pt, tint, bright_core, shadow_col, d_sec + 0.068 + float(travel_ms) * 0.00072, s_eff, "ember", reduced)
			# Swirling phoenix_feather.webp plumes streaming along the sweep AND bursting into a fiery vortex!
			var pf_stream_cnt: int = 4 if reduced else (6 if tier <= 1 else (8 if tier == 2 else 10))
			count += _spawn_prop_stream(PROP_TEX_PHOENIX_FEATHER, "phoenix_stream", pf_stream_cnt, origin_pt, Vector2(mid_pt.x, top_y), target_pt, tint, bright_core, d_sec, travel_ms, s_eff, 0.50, 24.0, 38.0)
			var pf_burst_cnt: int = 6 if reduced else (10 if tier <= 1 else (14 if tier == 2 else 18))
			count += _spawn_prop_radial_burst(PROP_TEX_PHOENIX_FEATHER, "phoenix_burst", pf_burst_cnt, target_pt, Vector2(dir_sign * 0.55, -0.70), tint, bright_core, arrive_sec, _scale_beat_ms(580), s_eff, 0.52, 26.0, 42.0, 85.0, 225.0, 40.0)
			if tier >= 2:
				_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, 214.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) - deg_to_rad(24.0 * dir_sign), dir_sign, 0.34, arrive_sec, _scale_beat_ms(340), 0.96, energy_boost)
				count += 1
			if tier >= 3:
				_spawn_blade_arc(ph_h2, shadow_col, tint.lerp(bright_core, 0.20), bright_core, 224.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(28.0 * dir_sign), -dir_sign, 0.36, arrive_sec + 0.04, _scale_beat_ms(360), 0.96, energy_boost)
				count += 1
			var ph_ring_ms: int = _scale_beat_ms(320)
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 152.0 * s_eff, 2.0, 0.068, arrive_sec, ph_ring_ms, 0.84)
			_spawn_mist_particles(target_pt, sc_p.call(14), 0.58, arrive_sec, tint, shadow_col, Vector2(dir_sign * 0.4, -0.8), 115.0, 42.0, 128.0, Vector2(0.0, -72.0), 0.30, 0.64, 24.0, 0.78)
			_spawn_gpu_particles(target_pt, sc_p.call(26), 0.54, arrive_sec, bright_core, tint, Vector2(dir_sign * 0.5, -0.85).normalized(), 86.0, 80.0, 225.0, Vector2(0.0, -90.0), 0.38, 0.94, 24.0, 0.78)
			count += 1
			min_ms = mini(min_ms, mini(travel_ms, ph_ring_ms))

		"tidal_surge":
			var w_start := Vector2(origin_pt.x, lerpf(origin_pt.y, stage_sz.y * 0.64, 0.45))
			var w_end := target_pt
			var w_stag: int = _scale_delay_ms(34 if tier >= 3 else 46)
			# Dramatic full-stage cubic S-curves weaving top-to-bottom & bottom-to-top + counter-rotating water maelstrom orbital spirals!
			var ts_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(0, w_start + Vector2(0.0, -14.0), Vector2(lerpf(w_start.x, w_end.x, 0.30), top_y), Vector2(lerpf(w_start.x, w_end.x, 0.72), bot_y), w_end, Vector2(166.0, 102.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.96, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(1, w_start + Vector2(0.0, 14.0), Vector2(lerpf(w_start.x, ts_h2.x, 0.30), bot_y), Vector2(lerpf(w_start.x, ts_h2.x, 0.72), top_y), ts_h2, Vector2(148.0, 128.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.25), bright_core, d_sec + float(w_stag) / 1000.0, travel_ms, 0.96, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(ts_h2, Vector2(dir_sign, 0.35), tint.lerp(bright_core, 0.25), bright_core, shadow_col, d_sec + float(w_stag) / 1000.0 + float(travel_ms) * 0.00072, s_eff, "ink_drop", reduced)
			if tier >= 2:
				var ts_s1: Vector2 = hit_pt_fn.call()
				var ts_s2: Vector2 = hit_pt_fn.call()
				var ts_s1_ms: int = _scale_flight_ms(355)
				var ts_s2_ms: int = _scale_flight_ms(365)
				_spawn_energy_bolt_spiral(0, anchor_center, ts_s1, 152.0, front_ang, deg_to_rad(260.0) * dir_sign, Vector2(152.0, 96.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.032, ts_s1_ms, 0.96, 1, energy_boost, tier)
				_spawn_energy_bolt_spiral(3, anchor_center, ts_s2, 152.0, behind_ang, -deg_to_rad(260.0) * dir_sign, Vector2(150.0, 86.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + 0.052, ts_s2_ms, 0.94, 1, energy_boost, tier)
				count += 2
				count += _spawn_projectile_hit_ping(ts_s1, Vector2(dir_sign, -0.35), tint, bright_core, shadow_col, d_sec + 0.032 + float(ts_s1_ms) * 0.00078, s_eff, "ink_drop", reduced)
				count += _spawn_projectile_hit_ping(ts_s2, Vector2(-dir_sign, -0.35), tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.052 + float(ts_s2_ms) * 0.00078, s_eff, "ink_drop", reduced)
			# 20-26 luminous water_splash.webp droplets/curls crashing from attacker & splashing high overhead!
			var ws_stream_cnt: int = 4 if reduced else (8 if tier <= 1 else (10 if tier == 2 else 12))
			count += _spawn_prop_stream(PROP_TEX_WATER_SPLASH, "water_stream", ws_stream_cnt, w_start, Vector2(mid_pt.x, top_y + 12.0), w_end, tint, bright_core, d_sec, travel_ms, s_eff, 0.36, 24.0, 38.0)
			var ws_burst_cnt: int = 6 if reduced else (12 if tier <= 1 else (14 if tier == 2 else 16))
			count += _spawn_prop_radial_burst(PROP_TEX_WATER_SPLASH, "water_burst", ws_burst_cnt, target_pt, Vector2(dir_sign * 0.35, -0.90), tint, bright_core, arrive_sec, _scale_beat_ms(560), s_eff, 0.36, 26.0, 42.0, 105.0, 260.0, 280.0)
			_spawn_ink_ribbon(_wave_curve(w_start, w_end, 34.0, 2.0, 0.0, 26), tint, core_col, base_w * 0.95, d_sec + 0.02, dur_s, 0.56, 0.78, 0.58, shadow_col)
			_spawn_mist_particles(w_start, sc_p.call(12), 0.48, d_sec, tint.lerp(bright_core, 0.30), shadow_col, Vector2(dir_sign * 0.3, -0.8), 115.0, 22.0, 72.0, Vector2(0.0, -24.0), 0.26, 0.56, 18.0, 0.0, w_start, Vector2(mid_pt.x, top_y + 20.0), w_end, float(travel_ms) * 0.00078)
			_spawn_mist_particles(target_pt, sc_p.call(14), 0.56, arrive_sec, tint.lerp(bright_core, 0.25), shadow_col, Vector2(dir_sign * 0.45, -0.75), 125.0, 52.0, 140.0, Vector2(0.0, 48.0), 0.30, 0.64, 24.0, 0.80)
			_spawn_gpu_particles(target_pt, sc_p.call(22), 0.48, arrive_sec, bright_core, tint, Vector2(dir_sign * 0.5, -0.85).normalized(), 88.0, 88.0, 240.0, Vector2(0.0, 320.0), 0.36, 0.88, 22.0, 0.84)
			count += 1
			min_ms = mini(min_ms, mini(travel_ms, dur_s))

		"ice_lance_shatter":
			# Wide crisscrossing steep sky-rain (45..135 deg across mid-stage to behind defender) + full-stage flank lances!
			var ice_cnt: int = 5 if (reduced or tier <= 1) else (7 if tier == 2 else 10)
			var stag_i: int = _scale_delay_ms(30 if tier >= 3 else 42)
			var l_travel: int = _scale_flight_ms(285)
			arrival_ms = int(round(float(l_travel) * 0.72))
			for i in ice_cnt:
				var frac: float = float(i) / maxf(1.0, float(ice_cnt - 1))
				var p_from: Vector2
				var p_to: Vector2 = target_pt if i == 0 else hit_pt_fn.call()
				var ice_d: float = d_sec + float(i * stag_i) / 1000.0
				var ice_col: Color = tint if i % 2 == 0 else tint.lerp(bright_core, 0.24)
				if i % 3 != 2:
					# Crisscrossing steep sky frost lance spread from mid-stage all the way past defender's outer flank (45..135 deg)!
					var sky_x: float = lerpf(far_front_x, behind_x, frac)
					p_from = Vector2(sky_x, sky_y + float(i % 2) * 10.0)
					_spawn_energy_bolt(2, p_from, p_from.lerp(p_to, 0.5), p_to, Vector2(148.0, 54.0) * s_eff, shadow_col, ice_col, bright_core, ice_d, l_travel, 0.96, 1, energy_boost, tier)
				else:
					# Wide low upward-hooking frost lance from attacker flank.
					p_from = origin_pt + Vector2(0.0, 18.0)
					_spawn_energy_bolt_cubic(2, p_from, Vector2(lerpf(p_from.x, p_to.x, 0.36), bot_y), Vector2(p_to.x - dir_sign * 66.0, bot_y), p_to, Vector2(146.0, 54.0) * s_eff, shadow_col, ice_col, bright_core, ice_d, l_travel, 0.96, 1, energy_boost, tier)
				count += 1
				if i > 0:
					count += _spawn_projectile_hit_ping(p_to, p_to - p_from, ice_col, bright_core, shadow_col, ice_d + float(l_travel) * 0.00072, s_eff, "shard", reduced)
				min_ms = mini(min_ms, l_travel)
			var sh_delay: float = d_sec + float(stag_i) / 1000.0 + float(l_travel) * 0.00072
			# Shatter on hit into 18-26 glittering ice_shard.webp crystals bursting radially!
			var shard_cnt: int = 8 if reduced else (18 if tier <= 1 else (22 if tier == 2 else 26))
			count += _spawn_prop_radial_burst(PROP_TEX_ICE_SHARD, "ice_shard", shard_cnt, target_pt, Vector2(dir_sign * 0.35, -0.50), tint, bright_core, sh_delay, _scale_beat_ms(560), s_eff, 0.34, 20.0, 36.0, 105.0, 265.0, 230.0)
			var sh_ring_ms: int = _scale_beat_ms(280)
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 134.0 * s_eff, 2.0, 0.064, sh_delay, sh_ring_ms, 0.82)
			_spawn_mist_particles(target_pt, sc_p.call(14), 0.58, sh_delay, bright_core.lerp(tint, 0.45), shadow_col, Vector2(0.0, -0.3), 175.0, 38.0, 110.0, Vector2(0.0, 22.0), 0.28, 0.62, 24.0, 0.84)
			_spawn_gpu_particles(target_pt, sc_p.call(24), 0.46, sh_delay, bright_core, tint, Vector2(dir_sign * 0.5, -0.5).normalized(), 120.0, 105.0, 280.0, Vector2(0.0, 290.0), 0.34, 0.86, 18.0, 0.90)
			count += 1
			min_ms = mini(min_ms, sh_ring_ms)

		"gale_vortex":
			# Dramatic full-stage cubic S-curves weaving top-to-bottom & bottom-to-top + counter-rotating orbital vortex spirals!
			var g_c1: Vector2 = Vector2(mid_pt.x, top_y + 10.0)
			var g_c2: Vector2 = Vector2(mid_pt.x, bot_y - 10.0)
			var gv_h2: Vector2 = hit_pt_fn.call()
			var gv_s1: Vector2 = hit_pt_fn.call()
			var gv_s2: Vector2 = hit_pt_fn.call()
			var gv_s1_ms: int = _scale_flight_ms(355)
			var gv_s2_ms: int = _scale_flight_ms(365)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, -14.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.30), top_y), Vector2(lerpf(origin_pt.x, target_pt.x, 0.74), bot_y), target_pt, Vector2(160.0, 88.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.96, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 14.0), Vector2(lerpf(origin_pt.x, gv_h2.x, 0.30), bot_y), Vector2(lerpf(origin_pt.x, gv_h2.x, 0.74), top_y), gv_h2, Vector2(154.0, 84.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.28), bright_core, d_sec + 0.032, travel_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, gv_s1, 152.0, front_ang, deg_to_rad(270.0) * dir_sign, Vector2(150.0, 84.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.020, gv_s1_ms, 0.95, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, gv_s2, 152.0, behind_ang, -deg_to_rad(270.0) * dir_sign, Vector2(150.0, 84.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + 0.044, gv_s2_ms, 0.94, 1, energy_boost, tier)
			count += 4
			count += _spawn_projectile_hit_ping(gv_h2, Vector2(dir_sign, 0.3), tint.lerp(bright_core, 0.28), bright_core, shadow_col, d_sec + 0.032 + float(travel_ms) * 0.00072, s_eff, "petal", reduced)
			count += _spawn_projectile_hit_ping(gv_s1, Vector2(dir_sign, -0.35), tint, bright_core, shadow_col, d_sec + 0.020 + float(gv_s1_ms) * 0.00078, s_eff, "petal", reduced)
			count += _spawn_projectile_hit_ping(gv_s2, Vector2(-dir_sign, -0.35), tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.044 + float(gv_s2_ms) * 0.00078, s_eff, "petal", reduced)
			if tier >= 2:
				var gv_h3: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt(1, origin_pt, mid_pt + Vector2(0.0, -18.0), gv_h3, Vector2(146.0, 136.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.026, travel_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(gv_h3, gv_h3 - origin_pt, tint, bright_core, shadow_col, d_sec + 0.026 + float(travel_ms) * 0.00072, s_eff, "shard", reduced)
			if tier >= 3:
				var gv_s3: Vector2 = hit_pt_fn.call()
				var gv_s3_ms: int = _scale_flight_ms(385)
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 14.0, 0.0), gv_s3, 172.0, -PI * 0.5, deg_to_rad(310.0) * dir_sign, Vector2(156.0, 128.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + 0.055, gv_s3_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(gv_s3, Vector2(-dir_sign, 0.25), tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.055 + float(gv_s3_ms) * 0.00078, s_eff, "shard", reduced)
			# 20-28 swirling bamboo_leaf.webp & phoenix_feather.webp spiraling across high/low currents into whirlwind!
			var gv_stream_cnt: int = 4 if reduced else (8 if tier <= 1 else (10 if tier == 2 else 12))
			count += _spawn_prop_stream(PROP_TEX_BAMBOO_LEAF, "gale_leaf_hi", gv_stream_cnt / 2, origin_pt + Vector2(0.0, -12.0), g_c1, target_pt, tint, bright_core, d_sec, travel_ms, s_eff, 0.56, 22.0, 34.0)
			count += _spawn_prop_stream(PROP_TEX_PHOENIX_FEATHER, "gale_feath_lo", gv_stream_cnt - (gv_stream_cnt / 2), origin_pt + Vector2(0.0, 12.0), g_c2, target_pt, tint, bright_core, d_sec + 0.03, travel_ms, s_eff, 0.52, 22.0, 34.0)
			var gv_vortex_cnt: int = 6 if reduced else (12 if tier <= 1 else (14 if tier == 2 else 16))
			var gv_vortex_dur: int = _scale_beat_ms(maxi(560, base_dur_ms + 140))
			var s_gv: int = _next_seed()
			for i in gv_vortex_cnt:
				var tex_v: String = PROP_TEX_BAMBOO_LEAF if (i % 3 != 0) else PROP_TEX_PHOENIX_FEATHER
				var g_sz: float = (22.0 + 14.0 * _hash01(s_gv + i * 11)) * clampf(s_eff, 0.82, 1.44)
				_spawn_painted_prop({
					"tag": "gale_vortex_%d" % i,
					"tex_path": tex_v,
					"mode": "petal_vortex",
					"center": target_pt + Vector2(0.0, 26.0),
					"base_ang": (float(i) / float(gv_vortex_cnt)) * TAU,
					"r0": 18.0 + 16.0 * _hash01(s_gv + i * 5),
					"r1": (74.0 + 56.0 * _hash01(s_gv + i * 13)) * clampf(s_eff, 0.85, 1.42),
					"orbit_speed": (3.2 + 1.8 * _hash01(s_gv + i * 17)) * dir_sign,
					"rise_px": 88.0 + 64.0 * _hash01(s_gv + i * 19),
					"flutter_freq": 2.0 + 1.2 * _hash01(s_gv + i * 23),
					"flutter_amp": 12.0 + 8.0 * _hash01(s_gv + i * 29),
					"phase": float(i) * 0.72,
					"size": Vector2(g_sz, g_sz),
					"tint": tint,
					"tint_strength": 0.54,
					"rim_color": bright_core,
					"rim_strength": 0.92,
					"burn_color": bright_core,
					"burn_dir": 0.0,
					"delay": arrive_sec + float(i % 4) * 0.020,
					"dur_ms": gv_vortex_dur,
					"opacity": 0.94,
					"z_index": 1,
				})
			count += gv_vortex_cnt
			var gv_ring_ms: int = _scale_beat_ms(320)
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 148.0 * s_eff, 2.0, 0.058, arrive_sec, gv_ring_ms, 0.82)
			_spawn_mist_particles(target_pt, sc_p.call(14), 0.56, arrive_sec, tint.lerp(bright_core, 0.35), shadow_col, Vector2(dir_sign * 0.4, -0.5), 165.0, 44.0, 134.0, Vector2(0.0, -34.0), 0.30, 0.64, 26.0, 0.78)
			_spawn_gpu_particles(target_pt, sc_p.call(20), 0.48, arrive_sec, bright_core, tint, Vector2(dir_sign * 0.6, -0.4).normalized(), 98.0, 76.0, 210.0, Vector2(0.0, -45.0), 0.34, 0.84, 22.0, 0.74)
			count += 1
			min_ms = mini(min_ms, mini(travel_ms, gv_ring_ms))

		"eclipse_shadow_tear":
			var dark_ink: Color = tint if (used_icon_palette or _colourblind) else tint.lerp(Color("#241538"), 0.32)
			# Sweeping Eclipse Corona Beam slicing horizontally across the Clash Stage + orbital wisps & S-curves!
			var ec_beam_w: float = 52.0 if tier <= 1 else (72.0 if tier == 2 else 92.0)
			var ec_beam_dur: int = _scale_beat_ms(440 if tier <= 1 else (540 if tier == 2 else 640))
			var ec_corona_core: Color = bright_core.lerp(_COLOR_BRASS_INNER, 0.35)
			count += _spawn_qi_beam(origin_pt, target_pt, ec_beam_w, shadow_col.lerp(Color("#1A0D2E"), 0.45), dark_ink, ec_corona_core, 2.0, d_sec + 0.02, ec_beam_dur, 0.96, energy_boost)
			min_ms = mini(min_ms, ec_beam_dur)
			# Dramatic full-stage cubic S-curves + counter-rotating eclipse orbital spirals tearing scattered spots across the portrait!
			var ec_h2: Vector2 = hit_pt_fn.call()
			var ec_s1: Vector2 = hit_pt_fn.call()
			var ec_s2: Vector2 = hit_pt_fn.call()
			var ec_s1_ms: int = _scale_flight_ms(355)
			var ec_s2_ms: int = _scale_flight_ms(365)
			_spawn_energy_bolt_cubic(0, origin_pt + Vector2(0.0, -14.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.30), top_y), Vector2(lerpf(origin_pt.x, target_pt.x, 0.74), bot_y), target_pt, Vector2(154.0, 92.0) * s_eff, shadow_col, dark_ink, bright_core, d_sec, travel_ms, 0.96, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 14.0), Vector2(lerpf(origin_pt.x, ec_h2.x, 0.30), bot_y), Vector2(lerpf(origin_pt.x, ec_h2.x, 0.74), top_y), ec_h2, Vector2(150.0, 84.0) * s_eff, shadow_col, dark_ink.lerp(bright_core, 0.22), bright_core, d_sec + 0.032, travel_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, ec_s1, 150.0, front_ang, deg_to_rad(260.0) * dir_sign, Vector2(146.0, 82.0) * s_eff, shadow_col, dark_ink, bright_core, d_sec + 0.025, ec_s1_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(0, anchor_center, ec_s2, 150.0, behind_ang, -deg_to_rad(260.0) * dir_sign, Vector2(148.0, 86.0) * s_eff, shadow_col, dark_ink.lerp(bright_core, 0.24), bright_core, d_sec + 0.046, ec_s2_ms, 0.94, 1, energy_boost, tier)
			count += 4
			count += _spawn_projectile_hit_ping(ec_h2, Vector2(dir_sign, 0.35), dark_ink.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.032 + float(travel_ms) * 0.00072, s_eff, "ink_drop", reduced)
			count += _spawn_projectile_hit_ping(ec_s1, Vector2(dir_sign, -0.35), dark_ink, bright_core, shadow_col, d_sec + 0.025 + float(ec_s1_ms) * 0.00078, s_eff, "ink_drop", reduced)
			count += _spawn_projectile_hit_ping(ec_s2, Vector2(-dir_sign, -0.35), dark_ink.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.046 + float(ec_s2_ms) * 0.00078, s_eff, "ink_drop", reduced)
			if tier >= 2:
				var ec_h3: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt(2, origin_pt, origin_pt.lerp(ec_h3, 0.5), ec_h3, Vector2(186.0, 74.0) * s_eff, shadow_col, dark_ink.lerp(bright_core, 0.25), bright_core, d_sec + 0.052, travel_ms, 0.98, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(ec_h3, ec_h3 - origin_pt, dark_ink.lerp(bright_core, 0.25), bright_core, shadow_col, d_sec + 0.052 + float(travel_ms) * 0.00072, s_eff, "shard", reduced)
			var tear_ms: int = _scale_beat_ms(maxi(300, base_dur_ms))
			_spawn_blade_arc(target_pt, shadow_col, dark_ink, bright_core, 198.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(-26.0 * dir_sign) + rot_rad, dir_sign, 0.31, arrive_sec, tear_ms, 0.96, energy_boost)
			_spawn_blade_arc(ec_h2, shadow_col, dark_ink.lerp(bright_core, 0.18), bright_core, 212.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(30.0 * dir_sign) + rot_rad, -dir_sign, 0.34, arrive_sec + 0.04, tear_ms, 0.96, energy_boost)
			count += 2
			# 16-24 glowing soul_wisp.webp wisps spiraling from shadow flanks!
			var ec_wisp_cnt: int = 6 if reduced else (16 if tier <= 1 else (20 if tier == 2 else 24))
			count += _spawn_prop_orbit_ring(PROP_TEX_SOUL_WISP, "eclipse_wisp", ec_wisp_cnt / 2, target_pt, 36.0, 128.0 * s_eff, dark_ink, bright_core, arrive_sec, _scale_beat_ms(540), s_eff, -dir_sign, 0.56, 22.0, 34.0)
			count += _spawn_prop_stream(PROP_TEX_SOUL_WISP, "eclipse_drain", ec_wisp_cnt - (ec_wisp_cnt / 2), target_pt, Vector2(mid_pt.x, bot_y - 24.0), origin_pt, dark_ink, bright_core, arrive_sec + 0.04, _scale_beat_ms(440), s_eff, 0.54, 20.0, 30.0)
			_spawn_ink_ring(target_pt, target_pt, dark_ink, bright_core, 146.0 * s_eff, 2.0, 0.060, arrive_sec, tear_ms, 0.84)
			_spawn_mist_particles(target_pt, sc_p.call(14), 0.58, arrive_sec, dark_ink, shadow_col, Vector2(0.0, -0.2), 180.0, 38.0, 118.0, Vector2(0.0, -18.0), 0.30, 0.64, 24.0, 0.82)
			_spawn_gpu_particles(target_pt, sc_p.call(20), 0.46, arrive_sec, bright_core, dark_ink, Vector2(dir_sign * 0.5, -0.3).normalized(), 95.0, 80.0, 225.0, Vector2(0.0, 80.0), 0.36, 0.86, 18.0, 0.84)
			count += 1
			min_ms = mini(min_ms, mini(travel_ms, tear_ms))

		"mirror_reflect_prism":
			# 2-segment Refracted Prismatic Laser Beams (X-intersection on Tier 2/3!) + bank-shot ricochets!
			var pr_ric_ms: int = _scale_flight_ms(355)
			var b_top := Vector2(lerpf(origin_pt.x, anchor_center.x, 0.54), top_y)
			var b_bot := Vector2(lerpf(origin_pt.x, anchor_center.x, 0.48), bot_y)
			var prism_col: Color = tint.lerp(_COLOR_BRASS, 0.22 if used_icon_palette else 0.48)
			var pr_h2: Vector2 = hit_pt_fn.call()
			# Segment 1 & 2 Refracted Prismatic Beam #1: attacker -> top prism mirror node -> defender portrait!
			var pr_beam_w: float = 40.0 if tier <= 1 else (52.0 if tier == 2 else 64.0)
			var pr_seg_dur: int = _scale_beat_ms(440 if tier <= 1 else (520 if tier == 2 else 600))
			var pr_seg2_delay: float = d_sec + float(pr_seg_dur) * 0.00014
			count += _spawn_qi_beam(origin_pt, b_top, pr_beam_w * 0.90, shadow_col, tint, bright_core, 2.0, d_sec, pr_seg_dur, 0.94, energy_boost)
			count += _spawn_qi_beam(b_top, target_pt, pr_beam_w, shadow_col, tint.lerp(bright_core, 0.16), bright_core, 2.0, pr_seg2_delay, pr_seg_dur, 0.98, energy_boost)
			var pr_node_sz: float = (42.0 if tier <= 1 else (48.0 if tier == 2 else 56.0)) * clampf(s_eff, 0.85, 1.35)
			_spawn_painted_prop({
				"tag": "prism_mirror_top",
				"tex_path": PROP_TEX_STAR_SPARK,
				"mode": "glint_beacon",
				"pos": b_top,
				"rot0": 0.0,
				"spin": 2.4,
				"size": Vector2(pr_node_sz, pr_node_sz),
				"tint": tint,
				"tint_strength": 0.28,
				"rim_color": bright_core,
				"rim_strength": 1.35,
				"burn_color": bright_core,
				"burn_dir": 0.0,
				"delay": d_sec,
				"dur_ms": pr_seg_dur,
				"opacity": 0.98,
				"z_index": 1,
			})
			_spawn_ink_ring(b_top, b_top, tint, bright_core, 96.0 * clampf(s_eff, 0.85, 1.35), 2.0, 0.068, pr_seg2_delay, _scale_beat_ms(260), 0.54 if reduced else 0.90)
			count += 2
			# On Tier 2 / Tier 3: 2nd opposite-edge refracted prismatic beam forming an intersecting X of laser beams!
			if tier >= 2:
				var pr_b2_d: float = d_sec + 0.045
				var pr_b2_seg2_d: float = pr_b2_d + float(pr_seg_dur) * 0.00014
				count += _spawn_qi_beam(origin_pt, b_bot, pr_beam_w * 0.90, shadow_col, prism_col, bright_core, 2.0, pr_b2_d, pr_seg_dur, 0.94, energy_boost)
				count += _spawn_qi_beam(b_bot, pr_h2, pr_beam_w, shadow_col, prism_col.lerp(bright_core, 0.16), bright_core, 2.0, pr_b2_seg2_d, pr_seg_dur, 0.98, energy_boost)
				_spawn_painted_prop({
					"tag": "prism_mirror_bot",
					"tex_path": PROP_TEX_STAR_SPARK,
					"mode": "glint_beacon",
					"pos": b_bot,
					"rot0": 0.4,
					"spin": -2.4,
					"size": Vector2(pr_node_sz, pr_node_sz),
					"tint": prism_col,
					"tint_strength": 0.28,
					"rim_color": bright_core,
					"rim_strength": 1.35,
					"burn_color": bright_core,
					"burn_dir": 0.0,
					"delay": pr_b2_d,
					"dur_ms": pr_seg_dur,
					"opacity": 0.98,
					"z_index": 1,
				})
				_spawn_ink_ring(b_bot, b_bot, prism_col, bright_core, 96.0 * clampf(s_eff, 0.85, 1.35), 2.0, 0.068, pr_b2_seg2_d, _scale_beat_ms(260), 0.54 if reduced else 0.90)
				count += 2
			min_ms = mini(min_ms, pr_seg_dur)
			_spawn_energy_bolt_ricochet(2, origin_pt, b_top, target_pt, 0.48, Vector2(152.0, 56.0) * s_eff, shadow_col, tint, bright_core, d_sec, pr_ric_ms, 0.98, 1, energy_boost, tier)
			_spawn_energy_bolt_ricochet(2, origin_pt, b_bot, pr_h2, 0.48, Vector2(152.0, 56.0) * s_eff, shadow_col, prism_col, bright_core, d_sec + 0.022, pr_ric_ms, 0.98, 1, energy_boost, tier)
			count += 4 + _spawn_projectile_hit_ping(pr_h2, pr_h2 - b_bot, prism_col, bright_core, shadow_col, d_sec + 0.022 + float(pr_ric_ms) * 0.00080, s_eff, "star", reduced)
			if tier >= 2:
				var b_back_hi := Vector2(behind_x, lerpf(top_y, anchor_center.y, 0.42))
				var pr_h3: Vector2 = hit_pt_fn.call()
				var pr3_ms: int = _scale_flight_ms(375)
				_spawn_energy_bolt_ricochet(2, origin_pt, b_back_hi, pr_h3, 0.54, Vector2(158.0, 58.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + 0.040, pr3_ms, 0.98, 1, energy_boost, tier)
				count += 2 + _spawn_projectile_hit_ping(pr_h3, pr_h3 - b_back_hi, tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.040 + float(pr3_ms) * 0.00082, s_eff, "star", reduced)
			if tier >= 3:
				var b_back_lo := Vector2(behind_x, lerpf(anchor_center.y, bot_y, 0.62))
				var pr_h4: Vector2 = hit_pt_fn.call()
				var pr4_ms: int = _scale_flight_ms(385)
				_spawn_energy_bolt_ricochet(2, origin_pt, b_back_lo, pr_h4, 0.54, Vector2(158.0, 58.0) * s_eff, shadow_col, prism_col, bright_core, d_sec + 0.056, pr4_ms, 0.98, 1, energy_boost, tier)
				count += 2 + _spawn_projectile_hit_ping(pr_h4, pr_h4 - b_back_lo, prism_col, bright_core, shadow_col, d_sec + 0.056 + float(pr4_ms) * 0.00082, s_eff, "star", reduced)
			# Plus 360-degree prism convergence ring (6 T1 / 8 T2 / 10 T3)!
			var refl_delay: float = d_sec + float(pr_ric_ms) * 0.00038
			var leg2_ms: int = _scale_flight_ms(280)
			var pr_ring_cnt: int = 6 if tier <= 1 else (8 if tier == 2 else 10)
			var pr_enc: Dictionary = _spawn_radial_encirclement(target_pt, stage_sz, pr_ring_cnt, 2, PROP_TEX_STAR_SPARK, shadow_col, tint.lerp(bright_core, 0.16), bright_core, refl_delay, leg2_ms, s_eff, energy_boost, tier, 70, target_side, ward_intercept)
			count += int(pr_enc["count"])
			min_ms = mini(min_ms, mini(pr_ric_ms, mini(leg2_ms, int(pr_enc["min_ms"]))))
			arrival_ms = int(round(float(pr_ric_ms) * 0.82))
			var pr_arr: float = d_sec + float(arrival_ms) / 1000.0
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.48, pr_arr, bright_core, tint, Vector2(dir_sign * 0.4, -0.3), 145.0, 42.0, 114.0, Vector2.ZERO, 0.24, 0.52, 16.0, 0.84)
			_spawn_gpu_particles(target_pt, sc_p.call(22), 0.42, pr_arr, bright_core, tint, Vector2(dir_sign * 0.7, -0.25).normalized(), 78.0, 115.0, 280.0, Vector2(0.0, 180.0), 0.36, 0.88, 14.0, 0.90)

		# ---- BARRAGE & HEAVY DESCENDING FAMILY ----
		"sword_rain_barrage":
			var stag_sw: int = _scale_delay_ms(28 if tier >= 3 else 38)
			var sw_travel: int = _scale_flight_ms(290)
			# Wide crisscrossing steep sky-rain (45, 70, 90, 115, 135 deg) from mid-stage past defender's outer flank intersecting dead-center!
			var blade_cnt: int = 5 if reduced else (11 if tier >= 3 else (7 if tier == 2 else 5))
			arrival_ms = int(round(float(sw_travel) * 0.72))
			# Lead full-stage high-arc Qi-Lance connecting attacker -> portrait center.
			_spawn_energy_bolt_cubic(2, origin_pt, Vector2(lerpf(origin_pt.x, target_pt.x, 0.34), top_y + 14.0), Vector2(target_pt.x - dir_sign * 66.0, top_y + 14.0), target_pt, Vector2(150.0, 56.0) * s_eff, shadow_col, tint, bright_core, d_sec, sw_travel, 0.94, 1, energy_boost, tier)
			count += 1
			min_ms = mini(min_ms, sw_travel)
			for i in blade_cnt:
				var frac: float = float(i) / maxf(1.0, float(blade_cnt - 1))
				var p_top := Vector2(lerpf(far_front_x, behind_x, frac), sky_y + float(i % 2) * 12.0)
				# Each sky blade peppers its own fresh randomized spot across the portrait interior!
				var p_bot: Vector2 = hit_pt_fn.call()
				var p_mid := p_top.lerp(p_bot, 0.5)
				var sw_d: float = d_sec + 0.024 + float(i * stag_sw) / 1000.0
				var sw_col: Color = tint if i % 2 == 0 else tint.lerp(bright_core, 0.22)
				_spawn_energy_bolt(2, p_top, p_mid, p_bot, Vector2(148.0, 54.0) * s_eff, shadow_col, sw_col, bright_core, sw_d, sw_travel, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(p_bot, p_bot - p_top, sw_col, bright_core, shadow_col, sw_d + float(sw_travel) * 0.00072, s_eff, "shard", reduced)
				min_ms = mini(min_ms, sw_travel)
			# Context-matched ethereal painted prop sky-showers!
			if is_coin_art:
				var coin_cnt: int = 8 if reduced else (18 if tier <= 1 else (22 if tier == 2 else 26))
				count += _spawn_prop_sky_rain(PROP_TEX_GOLD_COIN, "gold_coin_rain", coin_cnt, target_pt, sky_y, dir_sign, tint, bright_core, d_sec, _scale_flight_ms(340), _scale_delay_ms(22), s_eff, 0.18, 26.0, 38.0)
			elif is_pine_art or element.to_lower() in ["moc", "wood"]:
				var lf_cnt: int = 8 if reduced else (16 if tier <= 1 else (20 if tier == 2 else 24))
				count += _spawn_prop_sky_rain(PROP_TEX_BAMBOO_LEAF, "pine_leaf_rain", lf_cnt, target_pt, sky_y, dir_sign, tint, bright_core, d_sec, _scale_flight_ms(340), _scale_delay_ms(24), s_eff, 0.54, 22.0, 34.0)
			elif element.to_lower() in ["bang", "ice", "cold"]:
				var ic_cnt: int = 8 if reduced else (16 if tier <= 1 else (20 if tier == 2 else 24))
				count += _spawn_prop_sky_rain(PROP_TEX_ICE_SHARD, "ice_rain", ic_cnt, target_pt, sky_y, dir_sign, tint, bright_core, d_sec, _scale_flight_ms(325), _scale_delay_ms(24), s_eff, 0.34, 22.0, 34.0)
			var rain_imp: float = d_sec + float(stag_sw * 2) / 1000.0 + float(sw_travel) * 0.00070
			var rain_arc_ms: int = _scale_beat_ms(290)
			_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, 192.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(28.0 * dir_sign), dir_sign, 0.29, rain_imp, rain_arc_ms, 0.94, energy_boost)
			if tier >= 2:
				_spawn_blade_arc(hit_pt_fn.call(), shadow_col, tint, bright_core, 214.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) - deg_to_rad(28.0 * dir_sign), -dir_sign, 0.34, rain_imp + 0.04, rain_arc_ms, 0.96, energy_boost)
				count += 1
			_spawn_gpu_particles(target_pt, sc_p.call(26), 0.44, rain_imp, bright_core, tint, Vector2(dir_sign * 0.65, -0.75).normalized(), 76.0, 115.0, 300.0, Vector2(0.0, 380.0), 0.38, 0.90, 24.0, 0.82)
			count += 1
			min_ms = mini(min_ms, rain_arc_ms)

		"giant_descending_blade":
			var gd_travel: int = _scale_flight_ms(330)
			var gd_arr: float = d_sec + float(gd_travel) * 0.00072
			arrival_ms = int(round(float(gd_travel) * 0.72))
			var bot_b := Vector2(target_pt.x, minf(floor_y, target_pt.y + 42.0))
			# Full-stage sweeping launch wave from attacker soaring high to summon the converging sky-blades.
			_spawn_energy_bolt_cubic(1, origin_pt, Vector2(lerpf(origin_pt.x, target_pt.x, 0.34), top_y), Vector2(target_pt.x - dir_sign * 64.0, top_y), target_pt, Vector2(134.0, 124.0) * s_eff, shadow_col, tint, bright_core, d_sec, _scale_flight_ms(285), 0.90, 1, energy_boost, tier)
			count += 1
			# Massive vertical Heaven-Pressing Golden Qi Beam Pillar slamming straight down onto blade impact!
			var gd_beam_w: float = 68.0 if tier <= 1 else (90.0 if tier == 2 else 114.0)
			var gd_beam_dur: int = _scale_beat_ms(460 if tier <= 1 else (560 if tier == 2 else 660))
			var gd_beam_col: Color = tint.lerp(_COLOR_BRASS, 0.25 if used_icon_palette else 0.45)
			var gd_beam_delay: float = maxf(d_sec, gd_arr - float(gd_beam_dur) * 0.00014)
			count += _spawn_qi_beam(Vector2(target_pt.x, sky_y), target_pt, gd_beam_w, shadow_col, gd_beam_col, bright_core, 0.0, gd_beam_delay, gd_beam_dur, 0.96, energy_boost)
			min_ms = mini(min_ms, gd_beam_dur)
			# Wide crisscrossing converging colossal sky-blades intersecting dead-center on portrait!
			var gd_tops: Array[Vector2] = [Vector2(target_pt.x, sky_y)]
			if tier >= 2:
				gd_tops.append(Vector2(far_front_x, sky_y))
			if tier >= 3:
				gd_tops.append(Vector2(behind_x, sky_y))
			for i in gd_tops.size():
				var t_b: Vector2 = gd_tops[i]
				var hit_b: Vector2 = bot_b if i == 0 else hit_pt_fn.call()
				var sz_b: Vector2 = (Vector2(224.0, 102.0) if i == 0 else Vector2(198.0, 88.0)) * s_eff
				var b_d: float = d_sec + 0.025 + float(i) * 0.028
				var col_b: Color = tint if i == 0 else tint.lerp(bright_core, 0.24)
				_spawn_energy_bolt(2, t_b, t_b.lerp(hit_b, 0.5), hit_b, sz_b, shadow_col, col_b, bright_core, b_d, gd_travel, 0.98, 1, energy_boost, tier)
				count += 1
				if i > 0:
					count += _spawn_projectile_hit_ping(hit_b, hit_b - t_b, col_b, bright_core, shadow_col, b_d + float(gd_travel) * 0.00072, s_eff, "shard", reduced)
			var shock_ms: int = _scale_beat_ms(390)
			_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, 214.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) + deg_to_rad(14.0 * dir_sign), dir_sign, 0.34, gd_arr, shock_ms, 0.96, energy_boost)
			if tier >= 2:
				_spawn_blade_arc(hit_pt_fn.call(), shadow_col, tint, bright_core, 228.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) - deg_to_rad(28.0 * dir_sign), -dir_sign, 0.36, gd_arr + 0.04, shock_ms, 0.96, energy_boost)
				count += 1
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 188.0 * s_eff, 2.0 if tier < 3 else 3.0, 0.074, gd_arr, shock_ms, 0.86)
			_spawn_mist_particles(target_pt, sc_p.call(18), 0.60, gd_arr, tint, shadow_col, Vector2(0.0, -0.4), 165.0, 56.0, 152.0, Vector2(0.0, 30.0), 0.34, 0.72, 28.0, 0.86)
			_spawn_gpu_particles(target_pt, maxi(36, sc_p.call(24)) if tier >= 3 else sc_p.call(24), 0.50, gd_arr, bright_core, tint, Vector2(0.0, -1.0), 100.0, 115.0, 310.0, Vector2(0.0, 360.0), 0.36, 0.90, 24.0, 0.90)
			count += 2
			min_ms = mini(min_ms, mini(_scale_beat_ms(220), mini(gd_travel, shock_ms)))

		"palm_imprint_slam", "meteor_stone_drop":
			# Wide low-arc surging Seismic Wave (mode = 0) from attacker +
			#   3 wide-angle crisscrossing sky pillars (upper-front, overhead, behind-target) on T3 +
			#   upward ground-burst pillar erupting directly from beneath the portrait,
			#   all converging dead-center onto the 360 px Voronoi crater!
			var is_meteor: bool = (archetype == "meteor_stone_drop")
			var crater_pt: Vector2 = target_pt + Vector2(0.0, 12.0)
			var slam_travel: int = _scale_flight_ms(345 if is_meteor else 325)
			var slam_delay: float = d_sec + float(slam_travel) * 0.00074
			arrival_ms = int(round(float(slam_travel) * 0.74))
			var comet_p0: Vector2 = origin_pt + Vector2(0.0, 16.0)
			var comet_c1 := Vector2(lerpf(comet_p0.x, crater_pt.x, 0.34), bot_y)
			var comet_c2 := Vector2(crater_pt.x - dir_sign * 66.0, bot_y)
			var comet_ctrl: Vector2 = comet_p0.lerp(crater_pt, 0.5) + Vector2(0.0, 74.0)
			# FIRST VfxEnergyBolt MUST stay mode = 0 (wide low-arc surging seismic wave from attacker).
			_spawn_energy_bolt_cubic(0, comet_p0, comet_c1, comet_c2, crater_pt, Vector2(158.0, 96.0) * s_eff, shadow_col, tint, bright_core, d_sec, slam_travel, 0.98, 1, energy_boost, tier)
			count += 1
			if is_meteor or tier >= 3:
				# Tier-3 Meteor (earth-mountain-presses-sky) & Tier-3 Palm Slam (aftershock-slam):
				# Vertical Heaven-Pressing / Golden Seismic Qi Beam Pillar slamming straight down onto Voronoi crater!
				if tier >= 3:
					var slam_beam_w: float = 118.0 if is_meteor else 94.0
					var slam_beam_dur: int = _scale_beat_ms(660 if is_meteor else 600)
					var slam_beam_col: Color = tint.lerp(_COLOR_BRASS, 0.22 if used_icon_palette else 0.45)
					var slam_beam_delay: float = maxf(d_sec, slam_delay - float(slam_beam_dur) * 0.00014)
					count += _spawn_qi_beam(Vector2(crater_pt.x, sky_y), crater_pt, slam_beam_w, shadow_col, slam_beam_col, bright_core, 0.0, slam_beam_delay, slam_beam_dur, 0.96, energy_boost)
					min_ms = mini(min_ms, slam_beam_dur)
				# Wide-angle crisscrossing sky pillars: upper-left/front, straight overhead (meteor), upper-right behind target!
				var m_tops: Array[Vector2] = []
				if is_meteor:
					m_tops.append(Vector2(crater_pt.x, sky_y))
				if tier >= 2:
					m_tops.append(Vector2(far_front_x, sky_y))
				if tier >= 3:
					m_tops.append(Vector2(behind_x, sky_y))
				for i in m_tops.size():
					var pt_top: Vector2 = m_tops[i]
					var is_center_pil: bool = (is_meteor and i == 0)
					var m_dest: Vector2 = crater_pt if is_center_pil else hit_pt_fn.call()
					var pil_sz: Vector2 = (Vector2(226.0, 112.0) if is_center_pil else Vector2(198.0, 94.0)) * s_eff
					var m_d: float = d_sec + 0.015 + float(i) * 0.025
					var m_col: Color = tint if is_center_pil else tint.lerp(bright_core, 0.24)
					_spawn_energy_bolt(2, pt_top, pt_top.lerp(m_dest, 0.5), m_dest, pil_sz, shadow_col, m_col, bright_core, m_d, slam_travel, 0.98, 1, energy_boost, tier)
					count += 1
					if not is_center_pil:
						count += _spawn_projectile_hit_ping(m_dest, m_dest - pt_top, m_col, bright_core, shadow_col, m_d + float(slam_travel) * 0.00074, s_eff, "shard", reduced)
			# Upward ground-burst pillar(s) erupting directly from beneath the defender's portrait!
			var er_x_offs: PackedFloat32Array = (
				PackedFloat32Array([0.0]) if (is_meteor or tier <= 1)
				else (PackedFloat32Array([-32.0, 32.0]) if tier == 2 else PackedFloat32Array([0.0, -44.0, 44.0]))
			)
			for i in er_x_offs.size():
				var er_hit: Vector2 = crater_pt if i == 0 else hit_pt_fn.call()
				var er_bot := Vector2(clampf(er_hit.x + er_x_offs[i] * 0.35, 24.0, stage_sz.x - 24.0), floor_y)
				var er_top := er_hit + Vector2(0.0, -54.0 if tier >= 3 else -38.0)
				var er_sz: Vector2 = (Vector2(204.0, 98.0) if i == 0 else Vector2(172.0, 78.0)) * s_eff
				var er_d: float = slam_delay - 0.03 + float(i) * 0.024
				var er_ms: int = _scale_flight_ms(295)
				var er_col: Color = tint if i == 0 else tint.lerp(bright_core, 0.24)
				_spawn_energy_bolt(2, er_bot, er_bot.lerp(er_top, 0.5), er_top, er_sz, shadow_col, er_col, bright_core, er_d, er_ms, 0.96, 1, energy_boost, tier)
				count += 1
				if i > 0:
					count += _spawn_projectile_hit_ping(er_hit, Vector2(0.0, -1.0), er_col, bright_core, shadow_col, er_d + float(er_ms) * 0.00060, s_eff, "shard", reduced)
			# Billowing warm golden dust puffs & glowing ember specks trailing along the comet's flight!
			_spawn_mist_particles(comet_p0, sc_p.call(14), 0.50, d_sec, tint.lerp(bright_core, 0.28), shadow_col, Vector2(-dir_sign * 0.5, -0.5).normalized(), 95.0, 22.0, 68.0, Vector2(0.0, -28.0), 0.26, 0.56, 16.0, 0.0, comet_p0, comet_ctrl, crater_pt, float(slam_travel) * 0.00078)
			if not reduced:
				var flight_embers: Array[Dictionary] = _build_trail_motes(comet_p0, comet_ctrl, crater_pt, bright_core, sc_p.call(10))
				_spawn_mote_burst(flight_embers, "ember", tint, bright_core, d_sec + 0.02, slam_travel, 0.88, "vfx_stage", shadow_col)
				count += 1
			# On impact: colossal incandescent Voronoi earth fissure crater (360 px at Tier 3!).
			var fissure_ms: int = _scale_beat_ms(maxi(580, base_dur_ms + 180))
			var fissure_sz: float = maxf(360.0, 220.0 * s_eff) if tier >= 3 else (220.0 * s_eff)
			_spawn_earth_fissure(crater_pt, tint, bright_core, shadow_col, fissure_sz, slam_delay, fissure_ms, 0.98, energy_boost)
			# Towering billowing radial shockwave dust cloud.
			_spawn_mist_particles(crater_pt, sc_p.call(20), 0.68, slam_delay, tint.lerp(bright_core, 0.30), shadow_col, Vector2(0.0, -0.45).normalized(), 175.0, 62.0, 185.0 * clampf(s_eff, 0.85, 1.35), Vector2(0.0, -48.0), 0.36, 0.78 * clampf(s_eff, 0.85, 1.25), 28.0, 0.88)
			# 38+ incandescent sparks flying radially outward at Tier 3!
			var spark_cnt: int = maxi(38, sc_p.call(22)) if tier >= 3 else sc_p.call(22)
			_spawn_gpu_particles(crater_pt, spark_cnt, 0.56, slam_delay, bright_core, tint, Vector2(0.0, -0.85).normalized(), 130.0, 130.0, 335.0 * clampf(s_eff, 0.85, 1.30), Vector2(0.0, 480.0), 0.28, 0.76, 22.0, 0.94)
			count += 1
			min_ms = mini(min_ms, mini(slam_travel, fissure_ms))

		"lightning_pillar":
			var lp_travel: int = _scale_flight_ms(285)
			var lp_arr: float = d_sec + float(lp_travel) * 0.00068
			arrival_ms = int(round(float(lp_travel) * 0.68))
			var sky_bot := target_pt
			# Roaring vertical Heavenly Thunder Beam plunging straight from top sky margin onto portrait!
			var lp_beam_w: float = 58.0 if tier <= 1 else (84.0 if tier == 2 else 112.0)
			var lp_beam_dur: int = _scale_beat_ms(450 if tier <= 1 else (550 if tier == 2 else 660))
			var lp_beam_delay: float = maxf(d_sec, lp_arr - float(lp_beam_dur) * 0.00014)
			count += _spawn_qi_beam(Vector2(target_pt.x, sky_y), sky_bot, lp_beam_w, shadow_col, tint, bright_core, 1.0, lp_beam_delay, lp_beam_dur, 0.98, energy_boost)
			min_ms = mini(min_ms, lp_beam_dur)
			# Multi-angle storm lightning converging directly onto portrait center from sky & outer flanks!
			var bolt_origins: Array[Vector2] = [
				Vector2(target_pt.x, sky_y),
				Vector2(far_front_x, sky_y + 12.0),
			]
			if tier >= 2:
				bolt_origins.append(Vector2(behind_x, sky_y + 12.0))
			if tier >= 3:
				bolt_origins.append(Vector2(clampf(mid_pt.x - dir_sign * 110.0, 20.0, stage_sz.x - 20.0), lerpf(sky_y, target_pt.y, 0.38)))
				bolt_origins.append(Vector2(behind_x, lerpf(target_pt.y, bot_y, 0.55)))
			for i in bolt_origins.size():
				var bo: Vector2 = bolt_origins[i]
				var b_dest: Vector2 = sky_bot if i == 0 else hit_pt_fn.call()
				var b_d: float = d_sec + float(i) * 0.022
				var b_col: Color = tint if i == 0 else tint.lerp(bright_core, 0.24)
				_spawn_energy_bolt(2, bo, bo.lerp(b_dest, 0.5), b_dest, (Vector2(204.0, 78.0) if i == 0 else Vector2(174.0, 64.0)) * s_eff, shadow_col, b_col, bright_core, b_d, lp_travel, 0.98, 1, energy_boost, tier)
				var j_pts: PackedVector2Array = _jagged_bolt(bo, b_dest, 12, (24.0 if i == 0 else 18.0) * clampf(s_eff, 0.85, 1.35), _next_seed())
				_spawn_ink_ribbon(j_pts, tint if i == 0 else tint.lerp(bright_core, 0.22), bright_core, base_w * (0.78 if i == 0 else 0.48), b_d, dur_s, 0.22, 0.94, 0.72, shadow_col)
				count += 2
				if i > 0:
					count += _spawn_projectile_hit_ping(b_dest, b_dest - bo, b_col, bright_core, shadow_col, b_d + float(lp_travel) * 0.00068, s_eff, "ember", reduced)
			# Crackling star_spark.webp electric flares + giant expanding thunder shockwave!
			var lp_spark_cnt: int = 5 if reduced else (10 if tier <= 1 else (14 if tier == 2 else 18))
			count += _spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "thunder_spark", lp_spark_cnt, target_pt, Vector2(0.0, -0.5), tint, bright_core, lp_arr, _scale_beat_ms(440), s_eff, 0.42, 22.0, 38.0, 95.0, 245.0, 40.0)
			var th_ms: int = _scale_beat_ms(360)
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 178.0 * s_eff, 2.0 if tier < 3 else 3.0, 0.062, lp_arr, th_ms, 0.88)
			_spawn_mist_particles(target_pt, sc_p.call(14), 0.52, lp_arr, tint, shadow_col, Vector2(0.0, -0.5), 165.0, 48.0, 134.0, Vector2(0.0, -24.0), 0.28, 0.62, 22.0, 0.84)
			_spawn_gpu_particles(target_pt, sc_p.call(28), 0.46, lp_arr, bright_core, tint, Vector2(0.0, -0.6).normalized(), 145.0, 125.0, 330.0, Vector2(0.0, 260.0), 0.34, 0.86, 18.0, 0.92)
			count += 1
			min_ms = mini(min_ms, mini(lp_travel, mini(dur_s, th_ms)))

		"chain_lightning_fork":
			var cl_travel: int = _scale_flight_ms(320)
			var cl_arr: float = d_sec + float(cl_travel) * 0.00078
			arrival_ms = int(round(float(cl_travel) * 0.78))
			# 2-4 simultaneous bank-shot ricochet lightning forks bouncing off upper ceiling, lower floor, and behind defender's outer flank!
			var cl_bounces: Array[Vector2] = [
				Vector2(lerpf(origin_pt.x, anchor_center.x, 0.52), top_y),
				Vector2(lerpf(origin_pt.x, anchor_center.x, 0.46), bot_y),
			]
			if tier >= 2:
				cl_bounces.append(Vector2(behind_x, lerpf(top_y, anchor_center.y, 0.44)))
			if tier >= 3:
				cl_bounces.append(Vector2(behind_x, lerpf(anchor_center.y, bot_y, 0.62)))
			for i in cl_bounces.size():
				var b_pt: Vector2 = cl_bounces[i]
				var fork_dest: Vector2 = target_pt if i == 0 else hit_pt_fn.call()
				var cl_d: float = d_sec + float(i) * 0.024
				var b_frac: float = 0.52 if i >= 2 else 0.46
				var cl_col: Color = tint if i % 2 == 0 else tint.lerp(bright_core, 0.24)
				_spawn_energy_bolt_ricochet(2, origin_pt, b_pt, fork_dest, b_frac, Vector2(162.0, 64.0) * s_eff, shadow_col, cl_col, bright_core, cl_d, cl_travel, 0.98, 1, energy_boost, tier)
				var jb1: PackedVector2Array = _jagged_bolt(origin_pt, b_pt, 8, 18.0 * clampf(s_eff, 0.85, 1.35), _next_seed())
				var jb2: PackedVector2Array = _jagged_bolt(b_pt, fork_dest, 8, 20.0 * clampf(s_eff, 0.85, 1.35), _next_seed())
				var jb_full := PackedVector2Array()
				for pt in jb1:
					jb_full.append(pt)
				for k in range(1, jb2.size()):
					jb_full.append(jb2[k])
				_spawn_ink_ribbon(jb_full, tint if i == 0 else tint.lerp(bright_core, 0.22), bright_core, base_w * (0.72 if i == 0 else 0.46), cl_d, dur_s, 0.24, 0.92, 0.68, shadow_col)
				count += 3
				if i > 0:
					count += _spawn_projectile_hit_ping(fork_dest, fork_dest - b_pt, cl_col, bright_core, shadow_col, cl_d + float(cl_travel) * 0.00078, s_eff, "ember", reduced)
			var cl_spark_cnt: int = 5 if reduced else (10 if tier <= 1 else (13 if tier == 2 else 16))
			count += _spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "fork_spark", cl_spark_cnt, target_pt, Vector2(dir_sign * 0.4, -0.4), tint, bright_core, cl_arr, _scale_beat_ms(440), s_eff, 0.42, 22.0, 36.0, 95.0, 240.0, 40.0)
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 142.0 * s_eff, 2.0, 0.060, cl_arr, _scale_beat_ms(280), 0.84)
			_spawn_gpu_particles(target_pt, sc_p.call(24), 0.42, cl_arr, bright_core, tint, Vector2(dir_sign * 0.5, -0.4).normalized(), 125.0, 115.0, 310.0, Vector2(0.0, 220.0), 0.34, 0.84, 16.0, 0.90)
			count += 1
			min_ms = mini(min_ms, mini(cl_travel, dur_s))

		"starlight_constellation_drop":
			# True 360-degree Off-Axis & Sky Constellation Bombardment: 6 (T1) / 8 (T2) / 10 (T3) celestial beacons
			# placed overhead, behind defender's outer flank, below, and front diagonals converging dead-center!
			var star_cnt: int = 6 if tier <= 1 else (8 if tier == 2 else 10)
			var stars: Array[Vector2] = []
			var star_rad: float = clampf(162.0 + float(tier) * 22.0, 160.0, 224.0)
			for i in star_cnt:
				var ang: float = -PI * 0.5 + (float(i) / float(star_cnt)) * TAU
				var sx: float = clampf(anchor_center.x + cos(ang) * star_rad, 20.0, maxf(24.0, stage_sz.x - 20.0))
				var sy: float = clampf(anchor_center.y + sin(ang) * star_rad * 0.88, 18.0, maxf(24.0, stage_sz.y - 18.0))
				stars.append(Vector2(sx, sy))
			var const_pts := PackedVector2Array()
			for sp in stars:
				const_pts.append(sp)
			if not stars.is_empty():
				const_pts.append(stars[0])
			var link_ms: int = _scale_beat_ms(360)
			_spawn_ink_ribbon(const_pts, tint.lerp(_COLOR_BRASS, 0.25), bright_core, 3.8 * clampf(s_eff, 0.85, 1.45), d_sec, link_ms, 0.20, 0.86, 0.88, shadow_col)
			for i in stars.size():
				var st_sz: float = (30.0 if i % 2 == 0 else 24.0) * clampf(s_eff, 0.85, 1.40)
				_spawn_painted_prop({
					"tag": "constellation_star_%d" % i,
					"tex_path": PROP_TEX_STAR_SPARK,
					"mode": "glint_beacon",
					"pos": stars[i],
					"rot0": float(i) * 0.35,
					"spin": 1.6 if i % 2 == 0 else -1.6,
					"size": Vector2(st_sz, st_sz),
					"tint": tint,
					"tint_strength": 0.34,
					"rim_color": bright_core,
					"rim_strength": 1.25,
					"burn_color": bright_core,
					"burn_dir": 0.0,
					"delay": d_sec + float(i) * 0.012,
					"dur_ms": link_ms,
					"opacity": 0.98,
					"z_index": 1,
				})
			count += 1 + stars.size()
			min_ms = mini(min_ms, link_ms)
			var drop_stag: int = _scale_delay_ms(26 if tier >= 3 else 36)
			var drop_travel: int = _scale_flight_ms(290)
			arrival_ms = int(round(float(drop_travel) * 0.72)) + _scale_delay_ms(65)
			for i in stars.size():
				var star_hit: Vector2 = target_pt if i == 0 else hit_pt_fn.call()
				var star_d: float = d_sec + float(_scale_delay_ms(65)) / 1000.0 + float(i * drop_stag) / 1000.0
				var star_col: Color = tint if i % 2 == 0 else tint.lerp(bright_core, 0.22)
				_spawn_energy_bolt(2, stars[i], stars[i].lerp(star_hit, 0.5), star_hit, Vector2(142.0, 52.0) * s_eff, shadow_col, star_col, bright_core, star_d, drop_travel, 0.96, 1, energy_boost, tier if i < 4 else mini(tier, 2))
				count += 1
				if i > 0:
					count += _spawn_projectile_hit_ping(star_hit, star_hit - stars[i], star_col, bright_core, shadow_col, star_d + float(drop_travel) * 0.00072, s_eff, "star", reduced)
				min_ms = mini(min_ms, drop_travel)
			var st_imp: float = d_sec + float(arrival_ms) / 1000.0
			count += _spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "star_burst", 5 if reduced else (10 + tier * 3), target_pt, Vector2(0.0, -0.5), tint, bright_core, st_imp, _scale_beat_ms(480), s_eff, 0.36, 20.0, 34.0, 85.0, 215.0, 35.0)
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.54, st_imp, tint.lerp(bright_core, 0.35), shadow_col, Vector2(0.0, -0.4), 165.0, 36.0, 108.0, Vector2(0.0, -24.0), 0.26, 0.58, 22.0, 0.82)
			_spawn_gpu_particles(target_pt, sc_p.call(24), 0.50, st_imp, bright_core, tint, Vector2(0.0, -0.6).normalized(), 135.0, 80.0, 230.0, Vector2(0.0, 90.0), 0.34, 0.86, 20.0, 0.86)

		# ---- ACOUSTIC / ARRAY / TETHER / NATURE FAMILY ----
		"guqin_acoustic_ripples":
			var g_stag: int = _scale_delay_ms(60)
			var g_dur: int = _scale_beat_ms(maxi(340, base_dur_ms))
			# Twin full-stage cubic S-curve resonant silk helices (+ orbital harmonic spiral on T2/T3)!
			var gq_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, -12.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.30), top_y), Vector2(lerpf(origin_pt.x, target_pt.x, 0.74), bot_y), target_pt, Vector2(156.0, 80.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.95, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 12.0), Vector2(lerpf(origin_pt.x, gq_h2.x, 0.30), bot_y), Vector2(lerpf(origin_pt.x, gq_h2.x, 0.74), top_y), gq_h2, Vector2(150.0, 76.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + 0.036, travel_ms, 0.92, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(gq_h2, Vector2(dir_sign, 0.3), tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.036 + float(travel_ms) * 0.00072, s_eff, elem_mote_style, reduced)
			if tier >= 2:
				var gq_s1: Vector2 = hit_pt_fn.call()
				var gq_s1_ms: int = _scale_flight_ms(355)
				_spawn_energy_bolt_spiral(3, anchor_center, gq_s1, 148.0, front_ang, deg_to_rad(250.0) * dir_sign, Vector2(154.0, 82.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.048, gq_s1_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(gq_s1, Vector2(-dir_sign, -0.25), tint, bright_core, shadow_col, d_sec + 0.048 + float(gq_s1_ms) * 0.00078, s_eff, elem_mote_style, reduced)
			min_ms = mini(min_ms, travel_ms)
			var ring_angles: Array[Vector2] = [origin_pt.lerp(target_pt, 0.20), mid_pt + Vector2(0.0, -34.0), mid_pt + Vector2(0.0, 34.0), gq_h2]
			for i in ring_angles.size():
				var r_dest: Vector2 = target_pt if (i % 2 == 0) else gq_h2
				_spawn_ink_ring(ring_angles[i], r_dest, tint, core_col, (104.0 + float(i) * 20.0) * s_eff, 2.0, 0.062, d_sec + float(i * g_stag) / 1000.0, g_dur, 0.80)
				count += 1
				min_ms = mini(min_ms, g_dur)
			# 14-22 glowing rune_mote.webp seals orbiting & shattering on impact!
			var g_rune_cnt: int = 6 if reduced else (14 if tier <= 1 else (18 if tier == 2 else 22))
			count += _spawn_prop_orbit_ring(PROP_TEX_RUNE_MOTE, "guqin_rune_orb", g_rune_cnt / 2, target_pt, 34.0, 118.0 * s_eff, tint, bright_core, arrive_sec, _scale_beat_ms(560), s_eff, dir_sign, 0.42, 20.0, 30.0)
			count += _spawn_prop_radial_burst(PROP_TEX_RUNE_MOTE, "guqin_rune_shat", g_rune_cnt - (g_rune_cnt / 2), target_pt, Vector2(0.0, -0.35), tint, bright_core, arrive_sec + 0.04, _scale_beat_ms(500), s_eff, 0.44, 18.0, 28.0, 80.0, 195.0, 45.0)
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.52, arrive_sec, tint.lerp(bright_core, 0.30), shadow_col, Vector2(0.0, -0.3), 175.0, 30.0, 96.0, Vector2(0.0, -26.0), 0.26, 0.54, 20.0, 0.78)
			_spawn_gpu_particles(target_pt, sc_p.call(16), 0.46, arrive_sec, bright_core, tint, Vector2(0.0, -0.5).normalized(), 125.0, 55.0, 155.0, Vector2(0.0, -40.0), 0.32, 0.80, 18.0, 0.76)

		"bell_shockwave_toll":
			var bell_center: Vector2 = mid_pt.lerp(target_pt, 0.55)
			var b_dur: int = _scale_beat_ms(maxi(420, base_dur_ms))
			var brass_col: Color = tint if (used_icon_palette or _colourblind) else tint.lerp(_COLOR_BRASS, 0.48)
			# Twin full-stage antique-brass acoustic waves + heavy central toll comet on T2/T3!
			var bell_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, -14.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.34), top_y), Vector2(target_pt.x - dir_sign * 64.0, top_y), target_pt, Vector2(154.0, 88.0) * s_eff, shadow_col, brass_col, bright_core, d_sec, travel_ms, 0.95, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 14.0), Vector2(lerpf(origin_pt.x, bell_h2.x, 0.34), bot_y), Vector2(bell_h2.x - dir_sign * 64.0, bot_y), bell_h2, Vector2(150.0, 84.0) * s_eff, shadow_col, brass_col.lerp(bright_core, 0.22), bright_core, d_sec + 0.036, travel_ms, 0.92, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(bell_h2, Vector2(dir_sign, -0.35), brass_col.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.036 + float(travel_ms) * 0.00072, s_eff, "ember", reduced)
			if tier >= 2:
				var bell_h3: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt(0, origin_pt, origin_pt.lerp(bell_h3, 0.5), bell_h3, Vector2(162.0, 98.0) * s_eff, shadow_col, brass_col, bright_core, d_sec + 0.025, travel_ms, 0.96, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(bell_h3, bell_h3 - origin_pt, brass_col, bright_core, shadow_col, d_sec + 0.025 + float(travel_ms) * 0.00072, s_eff, "ember", reduced)
			_spawn_ink_ring(bell_center, target_pt, brass_col, bright_core, 214.0 * s_eff, 3.0, 0.066, arrive_sec, b_dur, 0.88)
			_spawn_ink_ring(bell_h2, bell_h2, brass_col.lerp(bright_core, 0.25), bright_core, 168.0 * s_eff, 2.0, 0.058, arrive_sec + 0.06, b_dur, 0.80)
			count += 2
			# 14-22 glowing rune_mote.webp seals (plus gold_coin accent for ledger/toll arts) orbiting & shattering!
			var bell_rune_cnt: int = 6 if reduced else (14 if tier <= 1 else (18 if tier == 2 else 22))
			var bell_tex: String = PROP_TEX_GOLD_COIN if (is_coin_art and art_id.to_lower().contains("ledger")) else PROP_TEX_RUNE_MOTE
			count += _spawn_prop_orbit_ring(bell_tex, "bell_rune_orb", bell_rune_cnt / 2, target_pt, 38.0, 134.0 * s_eff, brass_col, bright_core, arrive_sec, _scale_beat_ms(560), s_eff, -dir_sign, 0.36, 22.0, 32.0)
			count += _spawn_prop_radial_burst(PROP_TEX_RUNE_MOTE, "bell_rune_shat", bell_rune_cnt - (bell_rune_cnt / 2), target_pt, Vector2(0.0, -0.30), brass_col, bright_core, arrive_sec + 0.04, _scale_beat_ms(500), s_eff, 0.42, 20.0, 30.0, 90.0, 215.0, 50.0)
			_spawn_mist_particles(target_pt, sc_p.call(14), 0.58, arrive_sec, brass_col, shadow_col, Vector2(0.0, -0.2), 180.0, 52.0, 152.0, Vector2(0.0, -18.0), 0.30, 0.66, 24.0, 0.84)
			_spawn_gpu_particles(target_pt, sc_p.call(22), 0.50, arrive_sec, bright_core, brass_col, Vector2(0.0, -0.5).normalized(), 145.0, 85.0, 230.0, Vector2(0.0, 40.0), 0.36, 0.86, 22.0, 0.86)
			min_ms = mini(min_ms, mini(travel_ms, b_dur))

		"bagua_array_lock":
			var def_side: String = "B" if dir_sign > 0.0 else "A"
			var def_rect: Rect2 = _portrait_local_rect(def_side)
			var oct_pts: PackedVector2Array = _octagon_frame(def_rect.get_center(), def_rect.size * 0.5 + Vector2(12.0, 12.0))
			var brass_tint: Color = tint if (used_icon_palette or _colourblind) else tint.lerp(_COLOR_BRASS, 0.40)
			# Lead Qi Comet + True 360-degree Off-Axis & Behind-Target Bagua bombardment (6 T1 / 8 T2 / 10 T3)!
			_spawn_energy_bolt_cubic(0, origin_pt, Vector2(lerpf(origin_pt.x, target_pt.x, 0.34), top_y + 16.0), Vector2(target_pt.x - dir_sign * 68.0, top_y + 16.0), target_pt, Vector2(146.0, 84.0) * s_eff, shadow_col, brass_tint, bright_core, d_sec, travel_ms, 0.94, 1, energy_boost, tier)
			count += 1
			var bg_ring_cnt: int = 6 if tier <= 1 else (8 if tier == 2 else 10)
			var bg_enc: Dictionary = _spawn_radial_encirclement(target_pt, stage_sz, bg_ring_cnt, 2, PROP_TEX_RUNE_MOTE, shadow_col, brass_tint, bright_core, d_sec, travel_ms, s_eff, energy_boost, tier, 80, target_side, ward_intercept)
			count += int(bg_enc["count"])
			arrival_ms = int(bg_enc["arrival_ms"])
			var bg_arr: float = d_sec + float(arrival_ms) / 1000.0
			_spawn_ink_ribbon(oct_pts, brass_tint, bright_core, 6.4 * clampf(s_eff, 0.85, 1.45), bg_arr, dur_s, 0.30, 0.92, 0.88, shadow_col)
			var arr_ms: int = _scale_beat_ms(maxi(360, base_dur_ms))
			_spawn_ink_ring(target_pt, target_pt, brass_tint, bright_core, 146.0 * s_eff, 2.0, 0.058, bg_arr, arr_ms, 0.84)
			# 14-20 orbiting rune_mote.webp Bagua seals!
			var bg_rune_cnt: int = 6 if reduced else (14 if tier <= 1 else (16 if tier == 2 else 20))
			count += _spawn_prop_orbit_ring(PROP_TEX_RUNE_MOTE, "bagua_rune", bg_rune_cnt, target_pt, 42.0, 128.0 * s_eff, brass_tint, bright_core, bg_arr, _scale_beat_ms(560), s_eff, dir_sign, 0.42, 22.0, 32.0)
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.54, bg_arr, brass_tint, shadow_col, Vector2(0.0, -0.4), 175.0, 36.0, 108.0, Vector2(0.0, -28.0), 0.26, 0.56, 22.0, 0.80)
			_spawn_gpu_particles(target_pt, sc_p.call(20), 0.48, bg_arr, bright_core, brass_tint, Vector2(0.0, -0.8).normalized(), 120.0, 62.0, 175.0, Vector2(0.0, -45.0), 0.34, 0.82, 22.0, 0.78)
			count += 2
			min_ms = mini(min_ms, mini(travel_ms, mini(dur_s, mini(arr_ms, int(bg_enc["min_ms"])))))

		"calligraphy_talisman_stamp":
			# Flying Painted Daoist Talisman Slips: 3 (T0/T1), 5 (T2), 7 (T3) fanning out to true 360-degree
			# compass positions (overhead, behind outer flank, underneath, front diagonals) + 6-8 inward-converging seal bolts!
			var t_col: Color = tint if (used_icon_palette or _colourblind) else tint.lerp(_COLOR_SEAL_VERMILION, 0.22)
			var wake_ms: int = _scale_flight_ms(325)
			var tal_dur: int = maxi(_scale_beat_ms(620), int(round(float(wake_ms) * 0.72 / 0.56)))
			var tal_stag: int = _scale_delay_ms(28 if tier >= 3 else (36 if tier == 2 else 46))
			var tal_cnt: int = 3 if tier <= 1 else (5 if tier == 2 else 7)
			var mid_idx: float = float(tal_cnt - 1) * 0.5
			var card_sz: float = 96.0 * clampf(s_eff, 0.82, 1.36)
			var launch_base: Vector2 = origin_pt + Vector2(dir_sign * 20.0, -8.0)
			var lock_base: Vector2 = target_pt
			var mid_ctrl: Vector2 = Vector2(mid_pt.x, top_y + 18.0)
			arrival_ms = int(round(float(tal_dur) * 0.56))

			# Primary spirit-fire energy comet wake (FIRST VfxEnergyBolt MUST stay mode = 0) + lower full-stage counter-curve!
			var tal_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(0, launch_base, Vector2(lerpf(launch_base.x, lock_base.x, 0.32), top_y + 10.0), Vector2(lock_base.x - dir_sign * 62.0, top_y + 10.0), lock_base, Vector2(150.0, 88.0) * s_eff, shadow_col, t_col, bright_core, d_sec + 0.02, wake_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(0, launch_base + Vector2(0.0, 14.0), Vector2(lerpf(launch_base.x, tal_h2.x, 0.32), bot_y - 10.0), Vector2(tal_h2.x - dir_sign * 62.0, bot_y - 10.0), tal_h2, Vector2(142.0, 82.0) * s_eff, shadow_col, t_col.lerp(bright_core, 0.22), bright_core, d_sec + 0.04, wake_ms, 0.90, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(tal_h2, Vector2(dir_sign, -0.35), t_col.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.04 + float(wake_ms) * 0.00072, s_eff, "ember", reduced)
			# Full 360-degree inward-converging seal bolts (6 on T1/T2, 8 on T3) peppering scattered spots across the portrait!
			var t_ring_n: int = 6 if tier <= 2 else 8
			var t_ring_rad: float = clampf(160.0 + float(tier) * 18.0, 160.0, 218.0)
			var seal_travel_ms: int = _scale_flight_ms(290)
			for k in t_ring_n:
				var r_ang: float = -PI * 0.5 + (float(k) / float(t_ring_n)) * TAU
				var r_start := Vector2(
					clampf(anchor_center.x + cos(r_ang) * t_ring_rad, 20.0, maxf(24.0, stage_sz.x - 20.0)),
					clampf(anchor_center.y + sin(r_ang) * t_ring_rad * 0.88, 18.0, maxf(24.0, stage_sz.y - 18.0))
				)
				var seal_hit: Vector2 = hit_pt_fn.call()
				var seal_d: float = d_sec + 0.055 + float(k % 3) * 0.014
				var seal_col: Color = t_col if k % 2 == 0 else t_col.lerp(bright_core, 0.24)
				_spawn_energy_bolt(2, r_start, r_start.lerp(seal_hit, 0.5), seal_hit, Vector2(138.0, 48.0) * s_eff, shadow_col, seal_col, bright_core, seal_d, seal_travel_ms, 0.94, 1, energy_boost, mini(tier, 2))
				count += 1 + _spawn_projectile_hit_ping(seal_hit, seal_hit - r_start, seal_col, bright_core, shadow_col, seal_d + float(seal_travel_ms) * 0.00072, s_eff, "ember", reduced)
			_spawn_mist_particles(launch_base, sc_p.call(12), 0.48, d_sec + 0.02, t_col, shadow_col, Vector2(-dir_sign * 0.4, -0.6).normalized(), 95.0, 22.0, 64.0, Vector2(0.0, -36.0), 0.26, 0.54, 18.0, 0.0, launch_base, mid_ctrl, lock_base, float(wake_ms) * 0.00080)
			# Encircle the defender around the full 360-degree ring (overhead, behind outer flank, underneath, front diagonals)!
			for i in tal_cnt:
				var rel_i: float = float(i) - mid_idx
				var norm_i: float = rel_i / maxf(1.0, mid_idx)
				var fan_rad: float = deg_to_rad(norm_i * 38.0 * dir_sign)
				var s_pos: Vector2 = launch_base + Vector2(-dir_sign * 7.0 * absf(rel_i), norm_i * 28.0)
				var enc_ang: float = -PI * 0.5 + (float(i) / float(tal_cnt)) * TAU
				var enc_r: float = 112.0 + (34.0 if tier >= 3 else (18.0 if tier == 2 else 0.0))
				var l_pos: Vector2 = Vector2(
					clampf(anchor_center.x + cos(enc_ang) * enc_r, 32.0, maxf(36.0, stage_sz.x - 32.0)),
					clampf(anchor_center.y + sin(enc_ang) * enc_r * 0.88, 32.0, maxf(36.0, stage_sz.y - 32.0))
				)
				var lift_y: float = top_y + 10.0 if (i % 2 == 0) else bot_y - 10.0
				var c_pos := Vector2(lerpf(s_pos.x, l_pos.x, 0.52), lift_y)
				var t_d: float = d_sec + float(i * tal_stag) / 1000.0
				_spawn_painted_prop({
					"tag": "talisman_%d" % i,
					"tex_path": PROP_TEX_TALISMAN,
					"mode": "talisman_arc",
					"p0": s_pos,
					"ctrl": c_pos,
					"p1": l_pos,
					"fan_rot": fan_rad,
					"lock_rot": deg_to_rad((norm_i * 24.0) * dir_sign),
					"spin_turns": (1.0 if i % 2 == 0 else -1.0) * dir_sign,
					"size": Vector2(card_sz, card_sz),
					"tint": t_col,
					"tint_strength": 0.34,
					"rim_color": bright_core,
					"rim_strength": 1.18 if tier >= 3 else 0.88,
					"burn_color": bright_core,
					"burn_dir": 1.0,
					"delay": t_d,
					"dur_ms": tal_dur,
					"opacity": 0.98,
					"z_index": 1,
				})
				count += 1
				min_ms = mini(min_ms, tal_dur)
			var lock_delay: float = d_sec + float(tal_dur) * 0.00056
			# Luminous rune_mote.webp seal glints flaring around the locked talisman array!
			var t_rune_cnt: int = 4 if reduced else (4 if tier <= 1 else (6 if tier == 2 else 8))
			count += _spawn_prop_orbit_ring(PROP_TEX_RUNE_MOTE, "talisman_rune", t_rune_cnt, target_pt, 54.0, 124.0 * s_eff, t_col, bright_core, lock_delay, _scale_beat_ms(480), s_eff, dir_sign, 0.40, 22.0, 30.0)
			var tal_ring_ms: int = _scale_beat_ms(320)
			_spawn_ink_ring(lock_base, lock_base, t_col, bright_core, 148.0 * s_eff, 2.0 if tier >= 2 else 1.0, 0.058, lock_delay, tal_ring_ms, 0.86)
			if not reduced:
				var trail_motes: Array[Dictionary] = _build_trail_motes(launch_base, mid_ctrl, lock_base, bright_core, sc_p.call(12))
				_spawn_mote_burst(trail_motes, "ember", t_col, bright_core, d_sec + 0.04, _scale_beat_ms(420), 0.90, "vfx_stage", shadow_col)
				count += 1
			_spawn_mist_particles(lock_base, sc_p.call(14), 0.58, lock_delay + 0.03, t_col, shadow_col, Vector2(0.0, -1.0), 90.0, 36.0, 108.0, Vector2(0.0, -56.0), 0.28, 0.64, 30.0, 0.74)
			_spawn_gpu_particles(lock_base, sc_p.call(26), 0.56, lock_delay + 0.04, bright_core, t_col, Vector2(0.0, -1.0), 68.0, 62.0, 175.0, Vector2(0.0, -96.0), 0.42, 0.98, 34.0, 0.68)
			count += 1
			min_ms = mini(min_ms, mini(wake_ms, tal_ring_ms))

		"chain_bind_pull":
			var c_top := Vector2(mid_pt.x, top_y + 12.0)
			var c_bot := Vector2(mid_pt.x, bot_y - 12.0)
			var cb_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, -14.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.32), top_y), Vector2(target_pt.x - dir_sign * 60.0, top_y), target_pt, Vector2(152.0, 74.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.95, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 14.0), Vector2(lerpf(origin_pt.x, cb_h2.x, 0.32), bot_y), Vector2(cb_h2.x - dir_sign * 60.0, bot_y), cb_h2, Vector2(152.0, 74.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.20), bright_core, d_sec + 0.036, travel_ms, 0.92, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(cb_h2, Vector2(dir_sign, -0.35), tint.lerp(bright_core, 0.20), bright_core, shadow_col, d_sec + 0.036 + float(travel_ms) * 0.00072, s_eff, "shard", reduced)
			if tier >= 2:
				var cb_s1: Vector2 = hit_pt_fn.call()
				var cb_s1_ms: int = _scale_flight_ms(350)
				_spawn_energy_bolt_spiral(3, anchor_center, cb_s1, 148.0, behind_ang, deg_to_rad(250.0) * dir_sign, Vector2(148.0, 74.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.04, cb_s1_ms, 0.94, 1, energy_boost, tier)
				_spawn_energy_bolt(2, target_pt, c_top.lerp(c_bot, 0.5), origin_pt, Vector2(148.0, 54.0) * s_eff, shadow_col, tint, bright_core, arrive_sec + 0.02, _scale_flight_ms(295), 0.92, 1, energy_boost, tier)
				count += 2 + _spawn_projectile_hit_ping(cb_s1, Vector2(-dir_sign, -0.25), tint, bright_core, shadow_col, d_sec + 0.04 + float(cb_s1_ms) * 0.00078, s_eff, "shard", reduced)
			var cb_rune_cnt: int = 5 if reduced else (10 if tier <= 1 else (14 if tier == 2 else 18))
			count += _spawn_prop_orbit_ring(PROP_TEX_RUNE_MOTE, "chain_seal", cb_rune_cnt, target_pt, 108.0 * s_eff, 36.0, tint, bright_core, arrive_sec, _scale_beat_ms(500), s_eff, -dir_sign, 0.44, 20.0, 28.0)
			var cb_ring_ms: int = _scale_beat_ms(300)
			_spawn_ink_ring(target_pt, target_pt, tint, core_col, 134.0 * s_eff, 2.0, 0.068, arrive_sec, cb_ring_ms, 0.82)
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.48, arrive_sec, tint, shadow_col, Vector2(-dir_sign * 0.4, -0.3), 135.0, 36.0, 102.0, Vector2.ZERO, 0.24, 0.54, 18.0, 0.82)
			_spawn_gpu_particles(target_pt, sc_p.call(18), 0.44, arrive_sec, bright_core, tint, Vector2(-dir_sign * 0.5, -0.4).normalized(), 95.0, 78.0, 205.0, Vector2(0.0, 160.0), 0.34, 0.82, 16.0, 0.84)
			count += 1
			min_ms = mini(min_ms, mini(travel_ms, cb_ring_ms))

		"soul_lantern_drain":
			# Dramatic full-stage cubic S-curves + counter-rotating orbital soul-drain spirals + cubic S-curve siphon back to caster!
			var sl_h2: Vector2 = hit_pt_fn.call()
			var sl_s1: Vector2 = hit_pt_fn.call()
			var sl_s2: Vector2 = hit_pt_fn.call()
			var sl_s1_ms: int = _scale_flight_ms(355)
			var sl_s2_ms: int = _scale_flight_ms(365)
			_spawn_energy_bolt_cubic(0, origin_pt + Vector2(0.0, -12.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.30), top_y), Vector2(lerpf(origin_pt.x, target_pt.x, 0.74), bot_y), target_pt, Vector2(146.0, 84.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 12.0), Vector2(lerpf(origin_pt.x, sl_h2.x, 0.30), bot_y), Vector2(lerpf(origin_pt.x, sl_h2.x, 0.74), top_y), sl_h2, Vector2(142.0, 78.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + 0.032, travel_ms, 0.92, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, sl_s1, 148.0, front_ang, deg_to_rad(265.0) * dir_sign, Vector2(140.0, 78.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.025, sl_s1_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, sl_s2, 148.0, behind_ang, -deg_to_rad(265.0) * dir_sign, Vector2(140.0, 78.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.26), bright_core, d_sec + 0.048, sl_s2_ms, 0.92, 1, energy_boost, tier)
			var ret_ms: int = _scale_flight_ms(340)
			_spawn_energy_bolt_cubic(3, target_pt, Vector2(lerpf(target_pt.x, origin_pt.x, 0.32), top_y + 16.0), Vector2(lerpf(target_pt.x, origin_pt.x, 0.72), bot_y - 16.0), origin_pt, Vector2(148.0, 78.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.26), bright_core, arrive_sec, ret_ms, 0.92, 1, energy_boost, tier)
			count += 5
			count += _spawn_projectile_hit_ping(sl_h2, Vector2(dir_sign, 0.3), tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.032 + float(travel_ms) * 0.00072, s_eff, "ember", reduced)
			count += _spawn_projectile_hit_ping(sl_s1, Vector2(dir_sign, -0.35), tint, bright_core, shadow_col, d_sec + 0.025 + float(sl_s1_ms) * 0.00078, s_eff, "ember", reduced)
			count += _spawn_projectile_hit_ping(sl_s2, Vector2(-dir_sign, -0.35), tint.lerp(bright_core, 0.26), bright_core, shadow_col, d_sec + 0.048 + float(sl_s2_ms) * 0.00078, s_eff, "ember", reduced)
			# 16-24 glowing soul_wisp.webp wisps spiraling from shadow flanks & draining back to caster!
			var sw_cnt: int = 6 if reduced else (16 if tier <= 1 else (20 if tier == 2 else 24))
			count += _spawn_prop_orbit_ring(PROP_TEX_SOUL_WISP, "soul_flank", sw_cnt / 2, target_pt, 32.0, 114.0 * s_eff, tint, bright_core, arrive_sec, _scale_beat_ms(520), s_eff, dir_sign, 0.54, 22.0, 34.0)
			count += _spawn_prop_stream(PROP_TEX_SOUL_WISP, "soul_return", sw_cnt - (sw_cnt / 2), target_pt, Vector2(mid_pt.x, bot_y - 24.0), origin_pt, tint, bright_core, arrive_sec + 0.04, ret_ms + _scale_beat_ms(120), s_eff, 0.56, 22.0, 32.0)
			var soul_motes: Array[Dictionary] = []
			var s_sl: int = _next_seed()
			var soul_cnt: int = sc_p.call(12)
			for i in soul_cnt:
				var ctrl_m: Vector2 = mid_pt + Vector2(0.0, (_hash01(s_sl + i * 7) - 0.5) * 96.0)
				soul_motes.append({
					"p0": target_pt + Vector2(0.0, (_hash01(s_sl + i * 3) - 0.5) * 44.0),
					"ctrl": ctrl_m,
					"p1": origin_pt + Vector2(0.0, (_hash01(s_sl + i * 11) - 0.5) * 28.0),
					"wave": 10.0,
					"phase": float(i) * 0.8,
					"delay_f": float(i % 6) * 0.04,
					"size": 3.0 + 1.6 * _hash01(s_sl + i * 13),
					"alpha": 0.90,
					"col": tint.lerp(bright_core, 0.38),
				})
			var sm_ms: int = _scale_beat_ms(maxi(420, base_dur_ms))
			_spawn_mote_burst(soul_motes, "ember", tint, bright_core, arrive_sec, sm_ms, 0.90, "vfx_stage", shadow_col)
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.56, arrive_sec, tint, shadow_col, Vector2(-dir_sign * 0.5, -0.6).normalized(), 120.0, 36.0, 102.0, Vector2(0.0, -42.0), 0.28, 0.58, 22.0, 0.74)
			_spawn_gpu_particles(target_pt, sc_p.call(18), 0.52, arrive_sec, bright_core, tint, Vector2(-dir_sign * 0.6, -0.5).normalized(), 88.0, 52.0, 145.0, Vector2(0.0, -52.0), 0.34, 0.82, 20.0, 0.70)
			count += 1
			min_ms = mini(min_ms, mini(travel_ms, mini(ret_ms, sm_ms)))

		"vine_snare_bloom":
			# Beloved apricot-second-spring / pine arts: Twin full-stage cubic S-curve ribbons (FIRST bolt stays mode = 3)
			# + counter-rotating orbital spiral vine coils wrapping around portrait + Ground-Up Eruption pillar + 20-30 swirling petals!
			var vn_hi := Vector2(mid_pt.x, top_y + 14.0)
			var vn_lo := Vector2(mid_pt.x, bot_y - 14.0)
			var vn_h2: Vector2 = hit_pt_fn.call()
			var vn_s1: Vector2 = hit_pt_fn.call()
			var vn_s2: Vector2 = hit_pt_fn.call()
			var vn_hup: Vector2 = hit_pt_fn.call()
			var vn_s1_ms: int = _scale_flight_ms(350)
			var vn_s2_ms: int = _scale_flight_ms(360)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, -12.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.30), top_y), Vector2(lerpf(origin_pt.x, target_pt.x, 0.74), bot_y), target_pt, Vector2(154.0, 82.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.95, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 12.0), Vector2(lerpf(origin_pt.x, vn_h2.x, 0.30), bot_y), Vector2(lerpf(origin_pt.x, vn_h2.x, 0.74), top_y), vn_h2, Vector2(146.0, 78.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + 0.032, travel_ms, 0.92, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, vn_s1, 148.0, front_ang, deg_to_rad(260.0) * dir_sign, Vector2(144.0, 80.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.025, vn_s1_ms, 0.94, 1, energy_boost, tier)
			_spawn_energy_bolt_spiral(3, anchor_center, vn_s2, 148.0, behind_ang, -deg_to_rad(260.0) * dir_sign, Vector2(144.0, 80.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.24), bright_core, d_sec + 0.045, vn_s2_ms, 0.92, 1, energy_boost, tier)
			var vn_up_p0 := Vector2(vn_hup.x, floor_y)
			var vn_up_p1 := vn_hup + Vector2(0.0, -70.0)
			_spawn_energy_bolt(3, vn_up_p0, vn_up_p0.lerp(vn_up_p1, 0.5), vn_up_p1, Vector2(148.0, 84.0) * s_eff, shadow_col, tint, bright_core, arrive_sec - 0.04, _scale_flight_ms(290), 0.92, 1, energy_boost, tier)
			count += 5
			count += _spawn_projectile_hit_ping(vn_h2, Vector2(dir_sign, 0.3), tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.032 + float(travel_ms) * 0.00072, s_eff, "petal", reduced)
			count += _spawn_projectile_hit_ping(vn_s1, Vector2(dir_sign, -0.35), tint, bright_core, shadow_col, d_sec + 0.025 + float(vn_s1_ms) * 0.00078, s_eff, "petal", reduced)
			count += _spawn_projectile_hit_ping(vn_s2, Vector2(-dir_sign, -0.35), tint.lerp(bright_core, 0.24), bright_core, shadow_col, d_sec + 0.045 + float(vn_s2_ms) * 0.00078, s_eff, "petal", reduced)
			var use_bamboo_mix: bool = is_pine_art or (element.to_lower() in ["phong", "wind"])
			var stream_tex_a: String = PROP_TEX_BAMBOO_LEAF if use_bamboo_mix else PROP_TEX_LOTUS_PETAL
			var fly_cnt: int = 4 if reduced else (6 if tier <= 1 else (8 if tier == 2 else 10))
			count += _spawn_prop_stream(stream_tex_a, "lotus_stream_hi", fly_cnt / 2, origin_pt + Vector2(0.0, -10.0), vn_hi, target_pt, tint, bright_core, d_sec, travel_ms, s_eff, 0.56, 20.0, 30.0)
			count += _spawn_prop_stream(PROP_TEX_LOTUS_PETAL, "lotus_stream_lo", fly_cnt - (fly_cnt / 2), origin_pt + Vector2(0.0, 12.0), vn_lo, target_pt, tint, bright_core, d_sec + 0.03, travel_ms, s_eff, 0.56, 20.0, 30.0)
			if not reduced:
				var stream_motes: Array[Dictionary] = _build_trail_motes(origin_pt, vn_hi, target_pt, bright_core, sc_p.call(8))
				_spawn_mote_burst(stream_motes, "ember", tint, bright_core, d_sec + 0.02, travel_ms, 0.84, "vfx_stage", shadow_col)
				count += 1
			var bloom_ring_ms: int = _scale_beat_ms(maxi(380, base_dur_ms + 40))
			_spawn_ink_ring(target_pt, target_pt, tint, bright_core, 166.0 * s_eff, 2.0, 0.062, arrive_sec, bloom_ring_ms, 0.86)
			var petal_cnt: int = 10 if reduced else (20 if tier <= 1 else (24 if tier == 2 else 30))
			var petal_dur: int = _scale_beat_ms(maxi(600, base_dur_ms + 160))
			var s_vn: int = _next_seed()
			for i in petal_cnt:
				var base_ang: float = (float(i) / float(petal_cnt)) * TAU + _hash01(s_vn + i * 7) * 0.40
				var p_sz: float = (22.0 + 16.0 * _hash01(s_vn + i * 13)) * clampf(s_eff, 0.82, 1.45)
				var p_tex: String = PROP_TEX_BAMBOO_LEAF if (use_bamboo_mix and i % 2 == 1) else PROP_TEX_LOTUS_PETAL
				_spawn_painted_prop({
					"tag": "lotus_bloom_%d" % i,
					"tex_path": p_tex,
					"mode": "petal_vortex",
					"center": Vector2(target_pt.x - dir_sign * 6.0, minf(floor_y - 14.0, target_pt.y + 42.0)),
					"base_ang": base_ang,
					"r0": 16.0 + 18.0 * _hash01(s_vn + i * 5),
					"r1": (68.0 + 54.0 * _hash01(s_vn + i * 11)) * clampf(s_eff, 0.85, 1.42),
					"orbit_speed": (2.4 + 1.5 * _hash01(s_vn + i * 17)) * dir_sign,
					"rise_px": 98.0 + 76.0 * _hash01(s_vn + i * 19),
					"flutter_freq": 1.7 + 1.2 * _hash01(s_vn + i * 23),
					"flutter_amp": 10.0 + 8.0 * _hash01(s_vn + i * 29),
					"phase": float(i) * 0.78,
					"size": Vector2(p_sz, p_sz),
					"tint": tint,
					"tint_strength": 0.56,
					"rim_color": bright_core,
					"rim_strength": 0.92,
					"burn_color": bright_core,
					"burn_dir": 0.0,
					"delay": arrive_sec + float(i % 5) * 0.022,
					"dur_ms": petal_dur,
					"opacity": 0.95,
					"z_index": 5,
				})
			_spawn_mist_particles(target_pt + Vector2(0.0, 22.0), sc_p.call(12), 0.58, arrive_sec, tint.lerp(bright_core, 0.30), shadow_col, Vector2(0.0, -0.8), 120.0, 28.0, 88.0, Vector2(0.0, -48.0), 0.28, 0.58, 30.0, 0.68)
			_spawn_gpu_particles(target_pt + Vector2(0.0, 24.0), sc_p.call(24), 0.64, arrive_sec, bright_core, tint, Vector2(0.0, -1.0), 66.0, 44.0, 128.0, Vector2(0.0, -76.0), 0.38, 0.88, 42.0, 0.44)
			count += 1 + petal_cnt
			min_ms = mini(min_ms, mini(travel_ms, mini(bloom_ring_ms, petal_dur)))

		# ---- COMPANION FAMILY (from SidekickAnchorA/B) ----
		"spirit_beast_swoop":
			var swoop_hi := Vector2(mid_pt.x, top_y + 10.0)
			var sb_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(0, origin_pt, Vector2(lerpf(origin_pt.x, target_pt.x, 0.34), top_y), Vector2(target_pt.x - dir_sign * 64.0, top_y), target_pt, Vector2(148.0, 88.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.95, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(1, origin_pt + Vector2(0.0, 10.0), Vector2(lerpf(origin_pt.x, sb_h2.x, 0.34), bot_y), Vector2(sb_h2.x - dir_sign * 64.0, bot_y), sb_h2, Vector2(128.0, 118.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.20), bright_core, d_sec + 0.032, travel_ms, 0.92, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(sb_h2, Vector2(dir_sign, -0.35), tint.lerp(bright_core, 0.20), bright_core, shadow_col, d_sec + 0.032 + float(travel_ms) * 0.00072, s_eff, "shard", reduced)
			if tier >= 2:
				var sb_s1: Vector2 = hit_pt_fn.call()
				var sb_s1_ms: int = _scale_flight_ms(345)
				_spawn_energy_bolt_spiral(1, anchor_center + Vector2(dir_sign * 16.0, 0.0), sb_s1, 148.0, front_ang - 0.35 * dir_sign, deg_to_rad(240.0) * dir_sign, Vector2(134.0, 122.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.05, sb_s1_ms, 0.94, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(sb_s1, Vector2(-dir_sign, -0.25), tint, bright_core, shadow_col, d_sec + 0.05 + float(sb_s1_ms) * 0.00078, s_eff, "shard", reduced)
			_spawn_blade_arc(target_pt, shadow_col, tint, bright_core, 184.0 * s_eff, (0.0 if dir_sign > 0.0 else PI) - deg_to_rad(22.0 * dir_sign), dir_sign, 0.29, arrive_sec, _scale_beat_ms(280), 0.94, energy_boost)
			count += 1
			var sb_feath_cnt: int = 5 if reduced else (10 if tier <= 1 else (14 if tier == 2 else 18))
			count += _spawn_prop_stream(PROP_TEX_PHOENIX_FEATHER, "beast_wake", sb_feath_cnt / 2, origin_pt, swoop_hi, target_pt, tint, bright_core, d_sec, travel_ms, s_eff, 0.48, 22.0, 34.0)
			count += _spawn_prop_radial_burst(PROP_TEX_PHOENIX_FEATHER, "beast_burst", sb_feath_cnt - (sb_feath_cnt / 2), target_pt, Vector2(dir_sign * 0.65, -0.55), tint, bright_core, arrive_sec, _scale_beat_ms(500), s_eff, 0.48, 22.0, 34.0, 88.0, 210.0, 60.0)
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.48, arrive_sec, tint, shadow_col, Vector2(dir_sign * 0.5, -0.5), 115.0, 44.0, 124.0, Vector2(0.0, -20.0), 0.24, 0.54, 18.0, 0.82)
			_spawn_gpu_particles(target_pt, sc_p.call(20), 0.42, arrive_sec, bright_core, tint, Vector2(dir_sign * 0.7, -0.3).normalized(), 78.0, 100.0, 260.0, Vector2(0.0, 220.0), 0.34, 0.84, 16.0, 0.88)
			min_ms = mini(min_ms, travel_ms)

		"insect_swarm_cloud":
			var sw_hi := Vector2(mid_pt.x, top_y + 12.0)
			var ins_h2: Vector2 = hit_pt_fn.call()
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, -10.0), Vector2(lerpf(origin_pt.x, target_pt.x, 0.30), top_y), Vector2(lerpf(origin_pt.x, target_pt.x, 0.74), bot_y), target_pt, Vector2(150.0, 82.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.90, 1, energy_boost, tier)
			_spawn_energy_bolt_cubic(3, origin_pt + Vector2(0.0, 10.0), Vector2(lerpf(origin_pt.x, ins_h2.x, 0.30), bot_y), Vector2(lerpf(origin_pt.x, ins_h2.x, 0.74), top_y), ins_h2, Vector2(146.0, 78.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.22), bright_core, d_sec + 0.036, travel_ms, 0.88, 1, energy_boost, tier)
			count += 2 + _spawn_projectile_hit_ping(ins_h2, Vector2(dir_sign, 0.3), tint.lerp(bright_core, 0.22), bright_core, shadow_col, d_sec + 0.036 + float(travel_ms) * 0.00072, s_eff, "ink_drop", reduced)
			if tier >= 2:
				var ins_s1: Vector2 = hit_pt_fn.call()
				var ins_s1_ms: int = _scale_flight_ms(350)
				_spawn_energy_bolt_spiral(3, anchor_center, ins_s1, 146.0, behind_ang, deg_to_rad(250.0) * dir_sign, Vector2(150.0, 82.0) * s_eff, shadow_col, tint, bright_core, d_sec + 0.05, ins_s1_ms, 0.92, 1, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(ins_s1, Vector2(-dir_sign, -0.25), tint, bright_core, shadow_col, d_sec + 0.05 + float(ins_s1_ms) * 0.00078, s_eff, "ink_drop", reduced)
			var swarm_motes: Array[Dictionary] = []
			var s_ins: int = _next_seed()
			var swarm_cnt: int = maxi(24, sc_p.call(24))
			for i in swarm_cnt:
				var off_y: float = (_hash01(s_ins + i * 5) - 0.5) * 86.0
				var ctrl_i: Vector2 = origin_pt.lerp(target_pt, 0.5) + Vector2((_hash01(s_ins + i * 7) - 0.5) * 56.0, off_y * 1.25)
				swarm_motes.append({
					"p0": origin_pt + Vector2((_hash01(s_ins + i * 3) - 0.5) * 24.0, off_y * 0.55),
					"ctrl": ctrl_i,
					"p1": target_pt + Vector2((_hash01(s_ins + i * 11) - 0.5) * 28.0, off_y * 0.82),
					"wave": 14.0 + 9.0 * _hash01(s_ins + i * 13),
					"phase": float(i) * 0.65,
					"delay_f": float(i % 5) * 0.042,
					"size": 2.6 + 1.5 * _hash01(s_ins + i * 17),
					"rot": 0.0 if dir_sign > 0.0 else PI,
					"alpha": 0.94,
					"col": tint.lerp(_COLOR_BRASS, 0.30),
				})
			var sw_ms: int = _scale_flight_ms(360)
			_spawn_mote_burst(swarm_motes, "moth", tint, core_col, d_sec, sw_ms, 0.94, "vfx_stage", shadow_col)
			var ins_wisp_cnt: int = 5 if reduced else (10 if tier <= 1 else (14 if tier == 2 else 18))
			count += _spawn_prop_stream(PROP_TEX_SOUL_WISP, "swarm_spark", ins_wisp_cnt, origin_pt, sw_hi, target_pt, tint.lerp(_COLOR_BRASS, 0.25), bright_core, d_sec, travel_ms + _scale_beat_ms(80), s_eff, 0.54, 16.0, 24.0)
			_spawn_mist_particles(target_pt, sc_p.call(12), 0.52, arrive_sec, tint, shadow_col, Vector2(0.0, -0.3), 165.0, 34.0, 108.0, Vector2(0.0, -24.0), 0.26, 0.56, 24.0, 0.78)
			_spawn_gpu_particles(target_pt, sc_p.call(18), 0.46, arrive_sec, bright_core, tint, Vector2(0.0, -0.4).normalized(), 145.0, 56.0, 165.0, Vector2(0.0, -20.0), 0.30, 0.76, 24.0, 0.76)
			count += 1
			min_ms = mini(min_ms, mini(travel_ms, sw_ms))

		_:
			var fb_hi: Vector2 = mid_pt + Vector2(0.0, -44.0)
			var fb_lo: Vector2 = mid_pt + Vector2(0.0, 44.0)
			_spawn_energy_bolt(0, origin_pt, fb_hi, target_pt, Vector2(142.0, 86.0) * s_eff, shadow_col, tint, bright_core, d_sec, travel_ms, 0.94, 6, energy_boost, tier)
			if tier >= 1:
				var fb_h2: Vector2 = hit_pt_fn.call()
				_spawn_energy_bolt(0, origin_pt, fb_lo, fb_h2, Vector2(134.0, 80.0) * s_eff, shadow_col, tint.lerp(bright_core, 0.20), bright_core, d_sec + 0.036, travel_ms, 0.90, 6, energy_boost, tier)
				count += 1 + _spawn_projectile_hit_ping(fb_h2, fb_h2 - origin_pt, tint.lerp(bright_core, 0.20), bright_core, shadow_col, d_sec + 0.036 + float(travel_ms) * 0.00072, s_eff, elem_mote_style, reduced)
			_spawn_mist_particles(target_pt, sc_p.call(10), 0.48, arrive_sec, tint, shadow_col, Vector2(0.0, -0.3), 150.0, 36.0, 102.0, Vector2(0.0, -18.0), 0.26, 0.52, 18.0, 0.80)
			_spawn_gpu_particles(target_pt, sc_p.call(16), 0.42, arrive_sec, bright_core, tint, Vector2(dir_sign * 0.6, -0.3).normalized(), 85.0, 75.0, 195.0, Vector2(0.0, 140.0), 0.34, 0.82, 16.0, 0.84)
			count += 1
			min_ms = mini(min_ms, travel_ms)

	# Tier-2 crisp secondary shockwave ring (230 px) and Tier-3 wide cataclysmic shockwave ring (350 px) on exact arrival!
	if tier >= 2:
		var exact_imp_sec: float = d_sec + float(arrival_ms) / 1000.0
		var shock_ring_ms: int = _scale_beat_ms(340 if tier == 2 else 440)
		var shock_diam: float = 230.0 if tier == 2 else 350.0
		_spawn_ink_ring(
			target_pt,
			target_pt,
			tint,
			bright_core,
			shock_diam,
			2.0 if tier == 2 else 3.0,
			0.056 if tier == 2 else 0.064,
			exact_imp_sec,
			shock_ring_ms,
			0.55 if reduced else (0.84 if tier == 2 else 0.94)
		)
		count += 1
		min_ms = mini(min_ms, shock_ring_ms)

	var arch_out := {"count": count, "min_ms": min_ms if count > 0 else dur_s, "arrival_ms": arrival_ms}
	if basic_choreo_style != "":
		arch_out["basic_choreography"] = basic_choreo_style
	return arch_out


static func _art_is_coin(art_id: String) -> bool:
	var low: String = art_id.strip_edges().to_lower()
	return (
		low.contains("coin")
		or low.contains("gold")
		or low.contains("ledger")
		or low.contains("toll")
		or low.contains("vault")
	)


static func _art_is_pine_bamboo(art_id: String) -> bool:
	var low: String = art_id.strip_edges().to_lower()
	return (
		low.contains("pine")
		or low.contains("bamboo")
		or low.contains("leaf")
		or low.contains("willow")
		or low.contains("reed")
	)


static func _art_is_feather(art_id: String, element: String) -> bool:
	var low: String = art_id.strip_edges().to_lower()
	var el: String = element.strip_edges().to_lower()
	return (
		low.contains("phoenix")
		or low.contains("crane")
		or low.contains("bird")
		or low.contains("wing")
		or low.contains("feather")
		or el in ["hoa", "fire", "phong", "wind"]
	)


func _spawn_radial_encirclement(
	target_pt: Vector2,
	stage_sz: Vector2,
	ring_cnt: int,
	bolt_mode: int,
	glint_tex: String,
	shadow_col: Color,
	tint: Color,
	bright_core: Color,
	d_sec: float,
	travel_ms: int,
	s_eff: float,
	energy_boost: float,
	tier: int,
	pause_ms: int = 80,
	target_side: String = "B",
	ward_intercept: bool = false
) -> Dictionary:
	var reduced: bool = _effective_reduced_motion()
	var eff_cnt: int = maxi(4, ring_cnt)
	var scaled_pause_ms: int = _scale_delay_ms(pause_ms)
	var launch_sec: float = d_sec + float(scaled_pause_ms) / 1000.0
	var glint_ms: int = _scale_beat_ms(maxi(150, pause_ms + 90))
	var radius: float = clampf(155.0 + float(tier) * 24.0, 155.0, 225.0)
	var ring_center: Vector2 = _ward_barrier_local_center(target_side) if ward_intercept else _portrait_hit_center(target_side)
	var spawned: int = 0
	var min_dur: int = mini(travel_ms, glint_ms)
	var b_sz: Vector2 = (Vector2(146.0, 52.0) if bolt_mode == 2 else Vector2(124.0, 76.0)) * clampf(s_eff, 0.80, 1.48)
	var g_sz: float = (26.0 + float(tier) * 4.0) * clampf(s_eff, 0.85, 1.38)
	var ping_style: String = "star" if glint_tex == PROP_TEX_STAR_SPARK else "shard"
	var bolt_arrive_sec: float = launch_sec + float(travel_ms) * 0.00072

	for i in eff_cnt:
		var ang: float = -PI * 0.5 + (float(i) / float(eff_cnt)) * TAU
		var r_off := Vector2(cos(ang) * radius, sin(ang) * radius * 0.88)
		var r_pos := Vector2(
			clampf(ring_center.x + r_off.x, 18.0, maxf(24.0, stage_sz.x - 18.0)),
			clampf(ring_center.y + r_off.y, 18.0, maxf(24.0, stage_sz.y - 18.0))
		)
		var hit_i: Vector2 = target_pt if i == 0 else _portrait_random_hit_point(target_side, ward_intercept, 1.0)
		var col_i: Color = tint if i % 2 == 0 else tint.lerp(bright_core, 0.24)
		_spawn_painted_prop({
			"tag": "radial_glint_%d" % i,
			"tex_path": glint_tex,
			"mode": "glint_beacon",
			"pos": r_pos,
			"rot0": ang,
			"spin": 2.0 if i % 2 == 0 else -2.0,
			"size": Vector2(g_sz, g_sz),
			"tint": tint,
			"tint_strength": 0.36,
			"rim_color": bright_core,
			"rim_strength": 1.25,
			"burn_color": bright_core,
			"burn_dir": 0.0,
			"delay": d_sec + (0.0 if reduced else float(i % 4) * 0.008),
			"dur_ms": glint_ms,
			"opacity": 0.96,
			"z_index": 1,
		})
		_spawn_energy_bolt(
			bolt_mode,
			r_pos,
			r_pos.lerp(hit_i, 0.5),
			hit_i,
			b_sz,
			shadow_col,
			col_i,
			bright_core,
			launch_sec,
			travel_ms,
			0.96,
			1,
			energy_boost,
			tier if i < 4 else mini(tier, 2)
		)
		spawned += 2
		if i > 0:
			spawned += _spawn_projectile_hit_ping(hit_i, hit_i - r_pos, col_i, bright_core, shadow_col, bolt_arrive_sec, s_eff, ping_style, reduced)

	return {
		"count": spawned,
		"min_ms": min_dur,
		"arrival_ms": scaled_pause_ms + int(round(float(travel_ms) * 0.72)),
	}


func _spawn_prop_stream(
	tex_path: String,
	tag_prefix: String,
	cnt: int,
	p0: Vector2,
	ctrl: Vector2,
	p1: Vector2,
	tint: Color,
	bright_core: Color,
	d_sec: float,
	dur_ms: int,
	s_eff: float,
	tint_strength: float = 0.52,
	sz_min: float = 20.0,
	sz_max: float = 32.0,
	z_idx: int = 6
) -> int:
	var n: int = maxi(0, cnt)
	var s_id: int = _next_seed()
	var eff_dur: int = maxi(MIN_BEAT_MS, dur_ms)
	for j in n:
		var psz: float = lerpf(sz_min, sz_max, _hash01(s_id + j * 11)) * clampf(s_eff, 0.80, 1.46)
		_spawn_painted_prop({
			"tag": "%s_%d" % [tag_prefix, j],
			"tex_path": tex_path,
			"mode": "petal_stream",
			"p0": p0 + Vector2(0.0, (_hash01(s_id + j * 3) - 0.5) * 22.0),
			"ctrl": ctrl + Vector2(0.0, (_hash01(s_id + j * 7) - 0.5) * 38.0),
			"p1": p1 + Vector2(0.0, (_hash01(s_id + j * 5) - 0.5) * 28.0),
			"spiral_amp": 18.0 + 18.0 * _hash01(s_id + j * 13),
			"spiral_turns": 1.6 + 0.9 * _hash01(s_id + j * 17),
			"flutter_freq": 2.0 + 1.1 * _hash01(s_id + j * 19),
			"phase": float(j) * 1.05,
			"size": Vector2(psz, psz),
			"tint": tint,
			"tint_strength": tint_strength,
			"rim_color": bright_core,
			"rim_strength": 0.94,
			"burn_color": bright_core,
			"burn_dir": 0.0,
			"delay": d_sec + float(j) * 0.016,
			"dur_ms": eff_dur,
			"opacity": 0.95,
			"z_index": z_idx,
		})
	return n


func _spawn_prop_radial_burst(
	tex_path: String,
	tag_prefix: String,
	cnt: int,
	center_pt: Vector2,
	dir_bias: Vector2,
	tint: Color,
	bright_core: Color,
	d_sec: float,
	dur_ms: int,
	s_eff: float,
	tint_strength: float = 0.50,
	sz_min: float = 20.0,
	sz_max: float = 34.0,
	spd_min: float = 85.0,
	spd_max: float = 225.0,
	grav: float = 160.0
) -> int:
	var n: int = maxi(0, cnt)
	var s_id: int = _next_seed()
	var eff_dur: int = maxi(MIN_BEAT_MS, dur_ms)
	for i in n:
		var ang: float = (float(i) / maxf(1.0, float(n))) * TAU + (_hash01(s_id + i * 7) - 0.5) * 0.55
		var spd: float = lerpf(spd_min, spd_max, _hash01(s_id + i * 13)) * clampf(s_eff, 0.85, 1.35)
		var vel: Vector2 = (Vector2(cos(ang), sin(ang)) + dir_bias * 0.55).normalized() * spd
		var psz: float = lerpf(sz_min, sz_max, _hash01(s_id + i * 19)) * clampf(s_eff, 0.82, 1.44)
		_spawn_painted_prop({
			"tag": "%s_%d" % [tag_prefix, i],
			"tex_path": tex_path,
			"mode": "radial_burst",
			"center": center_pt + Vector2((_hash01(s_id + i * 3) - 0.5) * 22.0, (_hash01(s_id + i * 5) - 0.5) * 22.0),
			"vel": vel,
			"grav": grav,
			"rot0": ang,
			"spin": (3.2 + 2.8 * _hash01(s_id + i * 23)) * (1.0 if i % 2 == 0 else -1.0),
			"flip_freq": 1.6 + 1.2 * _hash01(s_id + i * 29),
			"phase": float(i) * 0.82,
			"size": Vector2(psz, psz),
			"tint": tint,
			"tint_strength": tint_strength,
			"rim_color": bright_core,
			"rim_strength": 0.94,
			"burn_color": bright_core,
			"burn_dir": 0.0,
			"delay": d_sec + float(i % 4) * 0.014,
			"dur_ms": eff_dur,
			"opacity": 0.95,
			"z_index": 6,
		})
	return n


func _spawn_prop_sky_rain(
	tex_path: String,
	tag_prefix: String,
	cnt: int,
	target_pt: Vector2,
	sky_y: float,
	dir_sign: float,
	tint: Color,
	bright_core: Color,
	d_sec: float,
	travel_ms: int,
	stag_ms: int,
	s_eff: float,
	tint_strength: float = 0.24,
	sz_min: float = 24.0,
	sz_max: float = 36.0
) -> int:
	var n: int = maxi(0, cnt)
	var s_id: int = _next_seed()
	var eff_dur: int = maxi(MIN_BEAT_MS, travel_ms)
	for i in n:
		var frac: float = float(i) / maxf(1.0, float(n - 1))
		var spread_x: float = lerpf(-135.0, 125.0, frac) + (_hash01(s_id + i * 7) - 0.5) * 24.0
		var p_top := Vector2(target_pt.x - dir_sign * 78.0 + spread_x, sky_y + _hash01(s_id + i * 3) * 22.0)
		var p_bot := Vector2(target_pt.x + spread_x * 0.58, target_pt.y + 52.0 + (_hash01(s_id + i * 11) - 0.5) * 46.0)
		var psz: float = lerpf(sz_min, sz_max, _hash01(s_id + i * 13)) * clampf(s_eff, 0.82, 1.42)
		_spawn_painted_prop({
			"tag": "%s_%d" % [tag_prefix, i],
			"tex_path": tex_path,
			"mode": "sky_rain_prop",
			"p0": p_top,
			"p1": p_bot,
			"sway": 8.0 + 10.0 * _hash01(s_id + i * 17),
			"flip_freq": 2.4 + 1.6 * _hash01(s_id + i * 19),
			"spin": (3.8 + 3.0 * _hash01(s_id + i * 23)) * (1.0 if i % 2 == 0 else -1.0),
			"phase": float(i) * 0.91,
			"size": Vector2(psz, psz),
			"tint": tint,
			"tint_strength": tint_strength,
			"rim_color": bright_core,
			"rim_strength": 0.98,
			"burn_color": bright_core,
			"burn_dir": 0.0,
			"delay": d_sec + float(i % 10) * float(stag_ms) / 1000.0,
			"dur_ms": eff_dur,
			"opacity": 0.96,
			"z_index": 6,
		})
	return n


func _spawn_prop_orbit_ring(
	tex_path: String,
	tag_prefix: String,
	cnt: int,
	center_pt: Vector2,
	r0: float,
	r1: float,
	tint: Color,
	bright_core: Color,
	d_sec: float,
	dur_ms: int,
	s_eff: float,
	dir_sign: float = 1.0,
	tint_strength: float = 0.44,
	sz_min: float = 20.0,
	sz_max: float = 30.0
) -> int:
	var n: int = maxi(0, cnt)
	var s_id: int = _next_seed()
	var eff_dur: int = maxi(MIN_BEAT_MS, dur_ms)
	for i in n:
		var psz: float = lerpf(sz_min, sz_max, _hash01(s_id + i * 11)) * clampf(s_eff, 0.82, 1.42)
		_spawn_painted_prop({
			"tag": "%s_%d" % [tag_prefix, i],
			"tex_path": tex_path,
			"mode": "orbit_ring",
			"center": center_pt,
			"base_ang": (float(i) / maxf(1.0, float(n))) * TAU + _hash01(s_id + i * 5) * 0.30,
			"r0": r0 + (_hash01(s_id + i * 3) - 0.5) * 14.0,
			"r1": r1 + (_hash01(s_id + i * 7) - 0.5) * 26.0,
			"orbit_speed": (2.8 + 1.4 * _hash01(s_id + i * 13)) * dir_sign,
			"y_scale": 0.72,
			"phase": float(i) * 0.84,
			"size": Vector2(psz, psz),
			"tint": tint,
			"tint_strength": tint_strength,
			"rim_color": bright_core,
			"rim_strength": 0.96,
			"burn_color": bright_core,
			"burn_dir": 0.0,
			"delay": d_sec + float(i % 4) * 0.016,
			"dur_ms": eff_dur,
			"opacity": 0.95,
			"z_index": 6,
		})
	return n


# ---------------------------------------------------------------------------
# Internal: Procedural Ink Primitives (Line2D Ribbon, Ink Ring, Batched Motes)
# ---------------------------------------------------------------------------

func _spawn_ink_ribbon(
	points: PackedVector2Array,
	mid_col: Color,
	core_col: Color,
	width_px: float,
	delay_sec: float,
	dur_ms: int,
	dry_brush: float,
	opacity: float,
	window_len: float = 0.60,
	shadow_col: Color = Color(-1.0, -1.0, -1.0, 1.0)
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var line: Line2D = null
	var mat: ShaderMaterial = null
	var seed_f: float = float(_next_seed() % 97) + 1.0
	var reduced: bool = _effective_reduced_motion()
	var eff_shadow: Color = _COLOR_INK_BG.lerp(mid_col, 0.28) if shadow_col.r < 0.0 else shadow_col

	if stage != null:
		line = Line2D.new()
		line.name = "VfxInkRibbon"
		line.points = points
		line.width = clampf(width_px, 2.0, 56.0)
		line.default_color = Color.WHITE
		line.texture = _get_white_texture()
		line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.antialiased = true
		line.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_INK_RIBBON
		mat.set_shader_parameter("head_t", 1.05 if reduced else 0.02)
		mat.set_shader_parameter("tail_t", -0.05 if reduced else -window_len)
		mat.set_shader_parameter("ink_color", eff_shadow)
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("bristle_seed", seed_f)
		mat.set_shader_parameter("dry_brush", clampf(dry_brush, 0.0, 1.0))
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		line.material = mat
		stage.add_child(line)

	var entry: Dictionary = {
		"type": "ribbon",
		"node": line,
		"mat": mat,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
		"opacity": clampf(opacity, 0.0, 1.0),
		"window_len": clampf(window_len, 0.35, 0.95),
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_ink_ring(
	from_pt: Vector2,
	to_pt: Vector2,
	ring_col: Color,
	core_col: Color,
	diameter_px: float,
	ring_count: float,
	ring_thickness: float,
	delay_sec: float,
	dur_ms: int,
	opacity: float,
	initial_elapsed: float = 0.0,
	skip_first_step: bool = false,
	reverse: bool = false,
	scale_xy: Vector2 = Vector2.ONE,
	rot_rad: float = 0.0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var sz: float = clampf(diameter_px, 48.0, 960.0)
	var seed_f: float = float(_next_seed() % 89) + 1.0
	var reduced: bool = _effective_reduced_motion()
	var dur_sec: float = float(clamped_ms) / 1000.0
	var init_p: float = clampf(initial_elapsed / dur_sec, 0.0, 1.0)

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxInkRing"
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = Vector2(sz, sz)
		rect.pivot_offset = Vector2(sz * 0.5, sz * 0.5)
		rect.position = from_pt - Vector2(sz * 0.5, sz * 0.5)
		rect.scale = scale_xy
		rect.rotation = rot_rad
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_INK_RING
		mat.set_shader_parameter("progress", init_p)
		mat.set_shader_parameter("ring_color", ring_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("ring_count", clampf(ring_count, 1.0, 3.0))
		mat.set_shader_parameter("ring_thickness", clampf(ring_thickness, 0.02, 0.22))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "ring",
		"node": rect,
		"mat": mat,
		"from": from_pt,
		"to": to_pt,
		"size": Vector2(sz, sz),
		"delay": maxf(0.0, delay_sec),
		"elapsed": maxf(0.0, initial_elapsed),
		"duration": dur_sec,
		"reverse": reverse,
	}
	if skip_first_step:
		entry["skip_first_step"] = true
	_apply_beat_visual(entry, init_p)
	_active_beats.append(entry)


func _spawn_mote_burst(
	motes: Array[Dictionary],
	style: String,
	primary_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float,
	host_key: String = "vfx_stage",
	shadow_col: Color = Color(0.07, 0.045, 0.038)
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control(host_key)
	var canvas: _InkMoteCanvas = null

	if host != null:
		canvas = _InkMoteCanvas.new()
		canvas.name = "VfxInkMotes_" + style
		canvas.motes = motes
		canvas.style = style
		canvas.primary_color = primary_col
		canvas.core_color = core_col
		canvas.shadow_color = shadow_col
		canvas.opacity = clampf(opacity, 0.0, 1.0)
		canvas.reduced_motion = _effective_reduced_motion()
		canvas.visible = delay_sec <= 0.0
		host.add_child(canvas)

	var entry: Dictionary = {
		"type": "motes",
		"node": canvas,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_earth_fissure(
	center_pt: Vector2,
	mid_col: Color,
	core_col: Color,
	scorch_col: Color,
	diameter_px: float,
	delay_sec: float,
	dur_ms: int,
	opacity: float,
	energy_boost: float = 1.0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var sz: float = clampf(diameter_px, 120.0, 400.0)
	var seed_f: float = float(_next_seed() % 89) + 1.0
	var reduced: bool = _effective_reduced_motion()

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxEarthFissure"
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = Vector2(sz, sz)
		rect.pivot_offset = Vector2(sz * 0.5, sz * 0.5)
		rect.position = center_pt - Vector2(sz * 0.5, sz * 0.5)
		rect.z_index = 0
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_EARTH_FISSURE
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("scorch_color", _COLOR_INK_BG.lerp(scorch_col, 0.45))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("energy_boost", clampf(energy_boost, 0.75, 2.2))
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "fissure",
		"node": rect,
		"mat": mat,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_blade_arc(
	center_pt: Vector2,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	diameter_px: float,
	rot_rad: float,
	flip_dir: float,
	arc_width: float,
	delay_sec: float,
	dur_ms: int,
	opacity: float,
	energy_boost: float = 1.0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var sz: float = clampf(diameter_px, 92.0, 390.0)
	var seed_f: float = float(_next_seed() % 89) + 1.0
	var reduced: bool = _effective_reduced_motion()

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxBladeArc"
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = Vector2(sz, sz)
		rect.pivot_offset = Vector2(sz * 0.5, sz * 0.5)
		rect.position = center_pt - Vector2(sz * 0.5, sz * 0.5)
		rect.rotation = rot_rad
		rect.z_index = 1
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_BLADE_ARC
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("flip_dir", flip_dir)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		mat.set_shader_parameter("ink_color", ink_col)
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("arc_width", clampf(arc_width, 0.14, 0.45))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("energy_boost", clampf(energy_boost, 0.75, 2.2))
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "blade_arc",
		"node": rect,
		"mat": mat,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_launch_flare(
	launch_pt: Vector2,
	target_pt: Vector2,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	delay_sec: float,
	tier: int
) -> int:
	var reduced: bool = _effective_reduced_motion()
	var flare_ms: int = _scale_beat_ms(180 + tier * 20)
	var flare_sz: float = 64.0 + float(tier) * 12.0
	_spawn_ink_ring(
		launch_pt,
		launch_pt,
		tint,
		core_col,
		flare_sz,
		1.0,
		0.075,
		delay_sec,
		flare_ms,
		0.48 if reduced else 0.72
	)
	if not reduced:
		var dir_v: Vector2 = (target_pt - launch_pt).normalized()
		if dir_v.length_squared() < 0.001:
			dir_v = Vector2.RIGHT
		var sparks: Array[Dictionary] = _build_directional_motes(launch_pt, dir_v, core_col, 5)
		_spawn_mote_burst(sparks, "ember", tint, core_col, delay_sec, _scale_beat_ms(220), 0.84, "vfx_stage", shadow_col)
	return flare_ms


## Spawns a localized crisp ink-ring ping + directional micro-spark burst right at an individual
## projectile's scattered landing spot [param hit_pt] on [param arrive_sec].
func _spawn_projectile_hit_ping(
	hit_pt: Vector2,
	dir_v: Vector2,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	arrive_sec: float,
	s_eff: float,
	mote_style: String = "shard",
	reduced: bool = false
) -> int:
	var ping_ms: int = _scale_beat_ms(185)
	var ping_diam: float = clampf(68.0 * s_eff, 52.0, 118.0)
	_spawn_ink_ring(
		hit_pt,
		hit_pt,
		tint,
		core_col,
		ping_diam,
		1.0,
		0.078,
		arrive_sec,
		ping_ms,
		0.46 if reduced else 0.78
	)
	var spawned: int = 1
	if not reduced:
		var n_dir: Vector2 = dir_v.normalized() if dir_v.length_squared() > 0.001 else Vector2.RIGHT
		var sparks: Array[Dictionary] = _build_directional_motes(hit_pt, n_dir, core_col, 4)
		_spawn_mote_burst(sparks, mote_style, tint, core_col, arrive_sec, _scale_beat_ms(190), 0.84, "vfx_stage", shadow_col)
		spawned += 1
	return spawned


func _spawn_impact_bloom(
	center_pt: Vector2,
	mid_col: Color,
	core_col: Color,
	diameter_px: float,
	delay_sec: float,
	dur_ms: int,
	opacity: float,
	mode_f: float = 0.0,
	size_override: Vector2 = Vector2.ZERO,
	z_idx: int = 7,
	travel_cfg: Dictionary = {},
	initial_elapsed: float = 0.0,
	skip_first_step: bool = false
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var sz: Vector2 = (
		Vector2(clampf(size_override.x, 56.0, 480.0), clampf(size_override.y, 44.0, 460.0))
		if size_override.x > 1.0 and size_override.y > 1.0
		else Vector2(clampf(diameter_px, 56.0, 460.0), clampf(diameter_px, 56.0, 460.0))
	)
	var seed_f: float = float(_next_seed() % 97) + 1.0
	var reduced: bool = _effective_reduced_motion()
	var dur_sec: float = float(clamped_ms) / 1000.0

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxImpactBloom" if mode_f < 0.5 else ("VfxChargeBloom" if mode_f < 1.5 else "VfxProjectileHalo")
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = sz
		rect.pivot_offset = sz * 0.5
		rect.position = center_pt - sz * 0.5
		rect.z_index = 0 if mode_f >= 1.5 else 1
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_IMPACT_BLOOM
		mat.set_shader_parameter("progress", clampf(initial_elapsed / dur_sec, 0.0, 1.0))
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("mode", clampf(mode_f, 0.0, 2.0))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "impact_bloom",
		"mode": clampf(mode_f, 0.0, 2.0),
		"node": rect,
		"mat": mat,
		"center": center_pt,
		"size": sz,
		"delay": maxf(0.0, delay_sec),
		"elapsed": maxf(0.0, initial_elapsed),
		"duration": dur_sec,
	}
	if not travel_cfg.is_empty():
		for k in travel_cfg.keys():
			entry[k] = travel_cfg[k]
	if skip_first_step:
		entry["skip_first_step"] = true
	_apply_beat_visual(entry, clampf(initial_elapsed / dur_sec, 0.0, 1.0))
	_active_beats.append(entry)


## Spawns a blazing sustained procedural Qi-Beam (`vfx_qi_beam.gdshader`) stretching cleanly
## from [param start_pt] to [param end_pt], paired with a glowing muzzle flare at [param start_pt]
## and a continuous surging impact flare + expanding concentric rings + directional spark spray
## at [param end_pt]. Tracked in `_active_beats` so `clear_transient()` frees 100% of nodes.
func _spawn_qi_beam(
	start_pt: Vector2,
	end_pt: Vector2,
	width_px: float,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	beam_style: float,
	delay_sec: float,
	dur_ms: int,
	opacity: float = 0.96,
	energy_boost: float = 1.25
) -> int:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var delta_v: Vector2 = end_pt - start_pt
	var dist: float = maxf(24.0, delta_v.length())
	var beam_dir: Vector2 = (delta_v / dist) if delta_v.length_squared() > 0.001 else Vector2.RIGHT
	var clamped_w: float = clampf(width_px, 24.0, 260.0)
	var pad_x: float = clampf(clamped_w * 0.36, 16.0, 46.0)
	var beam_ward_hit: bool = bool(_active_proj_ctx.get("ward_intercept", false))
	var vis_end: Vector2 = (end_pt - beam_dir * minf(pad_x * 0.65, dist * 0.18)) if beam_ward_hit else end_pt
	var vis_dist: float = maxf(20.0, start_pt.distance_to(vis_end))
	var quad_sz := Vector2(vis_dist + pad_x * 2.0, clampf(clamped_w * 2.35, 68.0, 520.0))
	var center_pt: Vector2 = start_pt.lerp(vis_end, 0.5)
	var seed_f: float = float(_next_seed() % 97) + 1.0
	var reduced: bool = _effective_reduced_motion()
	var dur_sec: float = float(clamped_ms) / 1000.0
	var eff_delay: float = maxf(0.0, delay_sec)

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxQiBeam"
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = quad_sz
		rect.pivot_offset = quad_sz * 0.5
		rect.position = center_pt - quad_sz * 0.5
		rect.rotation = beam_dir.angle()
		rect.z_index = 1
		rect.visible = eff_delay <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_QI_BEAM
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("ink_color", ink_col)
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("energy_boost", clampf(energy_boost, 0.75, 2.2))
		mat.set_shader_parameter("beam_style", clampf(beam_style, 0.0, 2.0))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"type": "qi_beam",
		"node": rect,
		"mat": mat,
		"beam_style": clampf(beam_style, 0.0, 2.0),
		"delay": eff_delay,
		"elapsed": 0.0,
		"duration": dur_sec,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)
	var spawned: int = 1

	# 1. Glowing muzzle flare at start_pt right as the beam fires.
	var muzzle_ms: int = _scale_beat_ms(mini(clamped_ms, 300))
	var muzzle_diam: float = clampf(clamped_w * 1.90, 72.0, 210.0)
	_spawn_impact_bloom(
		start_pt,
		mid_col,
		core_col,
		muzzle_diam,
		eff_delay,
		muzzle_ms,
		0.36 if reduced else 0.86,
		1.0 if clamped_w >= 60.0 else 0.0,
		Vector2.ZERO,
		1
	)
	spawned += 1

	# 2. Continuous surging impact flare + expanding concentric rings + directional spark spray at end_pt.
	var hit_delay: float = eff_delay + dur_sec * 0.13
	var sustain_ms: int = maxi(MIN_BEAT_MS, int(round(float(clamped_ms) * 0.72)))
	var imp_diam: float = clampf(clamped_w * 2.55, 110.0, 320.0)
	_spawn_impact_bloom(
		end_pt,
		mid_col,
		core_col,
		imp_diam,
		hit_delay,
		sustain_ms,
		0.38 if reduced else 0.94,
		0.0,
		Vector2.ZERO,
		1
	)
	_spawn_ink_ring(
		end_pt,
		end_pt,
		mid_col,
		core_col,
		clampf(clamped_w * 2.10, 96.0, 245.0),
		2.0 if clamped_w < 84.0 else 3.0,
		0.062,
		hit_delay,
		_scale_beat_ms(320),
		0.48 if reduced else 0.88
	)
	spawned += 2

	# Secondary mid-sustain surging flare + concentric ring pulse for wide sustained beams.
	if clamped_w >= 54.0 and not reduced:
		var mid_sustain_delay: float = eff_delay + dur_sec * 0.42
		var pulse_ms: int = maxi(MIN_BEAT_MS, int(round(float(clamped_ms) * 0.42)))
		_spawn_impact_bloom(
			end_pt,
			mid_col.lerp(core_col, 0.25),
			core_col,
			imp_diam * 0.88,
			mid_sustain_delay,
			pulse_ms,
			0.82,
			0.0,
			Vector2.ZERO,
			1
		)
		_spawn_ink_ring(
			end_pt,
			end_pt,
			mid_col.lerp(core_col, 0.20),
			core_col,
			clampf(clamped_w * 2.35, 112.0, 275.0),
			2.0,
			0.056,
			mid_sustain_delay,
			_scale_beat_ms(290),
			0.82
		)
		spawned += 2

	if not reduced:
		var spray_dir: Vector2 = (-beam_dir + Vector2(0.0, -0.35)).normalized()
		var spray_cnt: int = clampi(int(round(clamped_w * 0.26)), 10, 28)
		_spawn_gpu_particles(
			end_pt,
			spray_cnt,
			maxf(0.32, dur_sec * 0.65),
			hit_delay,
			core_col,
			mid_col,
			spray_dir,
			76.0,
			110.0,
			290.0,
			Vector2(0.0, 210.0),
			0.34,
			0.86,
			14.0,
			0.88
		)
		var spray_motes: Array[Dictionary] = _build_directional_motes(end_pt, spray_dir, core_col, clampi(int(round(clamped_w * 0.14)), 6, 14))
		_spawn_mote_burst(
			spray_motes,
			"star" if beam_style >= 1.5 else ("ember" if beam_style < 0.5 else "shard"),
			mid_col,
			core_col,
			hit_delay,
			maxi(MIN_BEAT_MS, int(round(float(clamped_ms) * 0.62))),
			0.92,
			"vfx_stage",
			ink_col
		)
		spawned += 1

	return spawned


func _spawn_energy_bolt_with_path(
	mode: int,
	path_cfg: Dictionary,
	size_px: Vector2,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float = 0.96,
	z_idx: int = 1,
	energy_boost: float = 1.0,
	halo_tier: int = 0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: ColorRect = null
	var mat: ShaderMaterial = null
	var clamped_sz := Vector2(clampf(size_px.x, 56.0, 390.0), clampf(size_px.y, 34.0, 310.0))
	var seed_f: float = float(_next_seed() % 97) + 1.0
	var reduced: bool = _effective_reduced_motion()
	var init_sample: Dictionary = _eval_bolt_path(path_cfg, 0.0, reduced)
	var start_pos: Vector2 = init_sample["pos"] as Vector2

	# Tier-2 & Tier-3 traveling additive light halo (mode = 2) riding right behind the projectile
	# so signature arts & ultimates visibly illuminate the dark Duel Scroll & Domain backdrop!
	if halo_tier >= 2:
		var halo_sz := Vector2(
			clampf(clamped_sz.x * 1.42, 110.0, 470.0),
			clampf(clamped_sz.y * 1.56, 86.0, 390.0)
		)
		var halo_op: float = 0.34 if reduced else (0.58 if halo_tier == 2 else 0.84)
		_spawn_impact_bloom(
			start_pos,
			mid_col,
			core_col,
			halo_sz.x,
			delay_sec,
			clamped_ms,
			halo_op,
			2.0,
			halo_sz,
			0,
			path_cfg
		)

	var sprite_rect: ColorRect = null
	var sprite_mat: ShaderMaterial = null
	var sprite_sz := Vector2(114.0, 57.0)
	var eff_tier: int = clampi(int(_active_proj_ctx.get("tier", halo_tier)), 0, 3)
	var volley_cnt: int = maxi(1, int(_active_proj_ctx.get("volley_count", 1)))
	var c_side: String = _norm_side(str(_active_proj_ctx.get("caster_side", "")), "A" if (init_sample["tan"] as Vector2).x >= 0.0 else "B")
	var is_ward_hit: bool = bool(_active_proj_ctx.get("ward_intercept", false))

	if stage != null:
		rect = ColorRect.new()
		rect.name = "VfxEnergyBolt"
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = clamped_sz
		rect.pivot_offset = clamped_sz * 0.5
		rect.position = start_pos - clamped_sz * 0.5
		rect.z_index = clampi(z_idx, 0, 1)
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_ENERGY_BOLT
		mat.set_shader_parameter("mode", clampi(mode, 0, 3))
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("opacity", clampf(opacity, 0.0, 1.0))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		mat.set_shader_parameter("energy_boost", clampf(energy_boost, 0.75, 2.2))
		mat.set_shader_parameter("ink_color", ink_col)
		mat.set_shader_parameter("mid_color", mid_col)
		mat.set_shader_parameter("core_color", core_col)
		rect.material = mat
		stage.add_child(rect)

		# Directional luminous Xianxia projectile sprite layered cleanly ON TOP OF the bolt/ribbon wake.
		var proj_shader: Shader = _get_projectile_sprite_shader()
		var proj_path: String = _resolve_projectile_sprite_path(
			str(_active_proj_ctx.get("sprite_key", "")),
			str(_active_proj_ctx.get("element", "")),
			str(_active_proj_ctx.get("archetype", "")),
			str(_active_proj_ctx.get("art_id", ""))
		)
		var proj_tex: Texture2D = _load_projectile_texture(proj_path)
		if proj_shader != null and proj_tex != null:
			match eff_tier:
				0:
					sprite_sz = Vector2(92.0, 46.0)
				1:
					sprite_sz = Vector2(114.0, 57.0)
				2:
					sprite_sz = Vector2(138.0, 69.0)
				_:
					sprite_sz = Vector2(168.0, 84.0)
			if volley_cnt >= 4:
				sprite_sz *= 0.78
			sprite_sz *= clampf(_portrait_scale_ratio(c_side), 0.75, 1.15)
			sprite_rect = ColorRect.new()
			sprite_rect.name = "VfxProjectileSprite"
			sprite_rect.color = Color.WHITE
			sprite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sprite_rect.size = sprite_sz
			sprite_rect.pivot_offset = sprite_sz * 0.5
			sprite_rect.position = start_pos - sprite_sz * 0.5
			sprite_rect.z_index = 1
			sprite_rect.visible = delay_sec <= 0.0
			sprite_mat = ShaderMaterial.new()
			sprite_mat.shader = proj_shader
			sprite_mat.set_shader_parameter("sprite_tex", proj_tex)
			sprite_mat.set_shader_parameter("primary_color", mid_col)
			sprite_mat.set_shader_parameter("core_color", core_col)
			sprite_mat.set_shader_parameter("accent_color", mid_col.lerp(ink_col, 0.22).lightened(0.12))
			sprite_mat.set_shader_parameter("intensity", clampf((0.94 + float(eff_tier) * 0.14) * clampf(energy_boost, 0.85, 1.35), 0.85, 1.55))
			sprite_mat.set_shader_parameter("time_s", 0.0)
			sprite_mat.set_shader_parameter("shimmer", 0.0 if reduced else 0.24)
			sprite_mat.set_shader_parameter("alpha_scale", clampf(opacity, 0.0, 1.0))
			sprite_rect.material = sprite_mat
			stage.add_child(sprite_rect)

	var entry: Dictionary = {
		"type": "energy_bolt",
		"mode": clampi(mode, 0, 3),
		"node": rect,
		"mat": mat,
		"sprite_node": sprite_rect,
		"sprite_mat": sprite_mat,
		"sprite_size": sprite_sz,
		"base_opacity": clampf(opacity, 0.0, 1.0),
		"prev_pos": start_pos,
		"caster_side": c_side,
		"tier": eff_tier,
		"mid_col": mid_col,
		"crossed_mid": false,
		"ward_intercept": is_ward_hit,
		"size": clamped_sz,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	for k in path_cfg.keys():
		entry[k] = path_cfg[k]
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_energy_bolt(
	mode: int,
	p0: Vector2,
	ctrl: Vector2,
	p1: Vector2,
	size_px: Vector2,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float = 0.96,
	z_idx: int = 1,
	energy_boost: float = 1.0,
	halo_tier: int = 0
) -> void:
	_spawn_energy_bolt_with_path(
		mode,
		{"path_kind": "quad", "p0": p0, "ctrl": ctrl, "p1": p1},
		size_px,
		ink_col,
		mid_col,
		core_col,
		delay_sec,
		dur_ms,
		opacity,
		z_idx,
		energy_boost,
		halo_tier
	)


## Spawns a traveling elemental projectile along a cubic S-curve Bézier path (`p0 -> c1 -> c2 -> p3`)
## with analytic tangent rotation for dramatic full-stage sweeps and S-weave choreography.
func _spawn_energy_bolt_cubic(
	mode: int,
	p0: Vector2,
	c1: Vector2,
	c2: Vector2,
	p3: Vector2,
	size_px: Vector2,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float = 0.96,
	z_idx: int = 1,
	energy_boost: float = 1.0,
	halo_tier: int = 0
) -> void:
	_spawn_energy_bolt_with_path(
		mode,
		{"path_kind": "cubic", "p0": p0, "c1": c1, "c2": c2, "p3": p3},
		size_px,
		ink_col,
		mid_col,
		core_col,
		delay_sec,
		dur_ms,
		opacity,
		z_idx,
		energy_boost,
		halo_tier
	)


## Spawns a traveling elemental projectile spiraling inward around [param orbit_center]
## by [param sweep_rad] radians while tightening radius smoothly from [param radius_start] down
## to 0 right at [param target_pt]. Under `reduced_motion`, falls back to a calm non-spinning approach.
func _spawn_energy_bolt_spiral(
	mode: int,
	orbit_center: Vector2,
	target_pt: Vector2,
	radius_start: float,
	start_angle: float,
	sweep_rad: float,
	size_px: Vector2,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float = 0.96,
	z_idx: int = 1,
	energy_boost: float = 1.0,
	halo_tier: int = 0,
	y_scale: float = 0.78
) -> void:
	_spawn_energy_bolt_with_path(
		mode,
		{
			"path_kind": "spiral",
			"orbit_center": orbit_center,
			"target_pt": target_pt,
			"radius_start": maxf(24.0, radius_start),
			"start_angle": start_angle,
			"sweep_rad": sweep_rad,
			"y_scale": clampf(y_scale, 0.45, 1.15),
		},
		size_px,
		ink_col,
		mid_col,
		core_col,
		delay_sec,
		dur_ms,
		opacity,
		z_idx,
		energy_boost,
		halo_tier
	)


## Spawns a 2-segment bank-shot / ricochet projectile (`p0 -> bounce_pt -> p1`) that flashes a crisp
## ring & rebound spark burst right at [param bounce_pt] at `t = bounce_frac` before snapping cleanly
## at a sharp ricochet angle straight into [param p1].
func _spawn_energy_bolt_ricochet(
	mode: int,
	p0: Vector2,
	bounce_pt: Vector2,
	p1: Vector2,
	bounce_frac: float,
	size_px: Vector2,
	ink_col: Color,
	mid_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float = 0.96,
	z_idx: int = 1,
	energy_boost: float = 1.0,
	halo_tier: int = 0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var bf: float = clampf(bounce_frac, 0.22, 0.78)
	_spawn_energy_bolt_with_path(
		mode,
		{"path_kind": "ricochet", "p0": p0, "bounce_pt": bounce_pt, "p1": p1, "bounce_frac": bf},
		size_px,
		ink_col,
		mid_col,
		core_col,
		delay_sec,
		clamped_ms,
		opacity,
		z_idx,
		energy_boost,
		halo_tier
	)
	var reduced: bool = _effective_reduced_motion()
	var bounce_delay_sec: float = maxf(0.0, delay_sec) + (float(clamped_ms) / 1000.0) * (bf * 0.90)
	_spawn_ink_ring(
		bounce_pt,
		bounce_pt,
		mid_col.lerp(core_col, 0.30),
		core_col,
		92.0,
		1.0,
		0.072,
		bounce_delay_sec,
		_scale_beat_ms(200),
		0.52 if reduced else 0.90
	)
	if not reduced:
		var rebound_dir: Vector2 = (p1 - bounce_pt).normalized()
		if rebound_dir.length_squared() < 0.001:
			rebound_dir = Vector2.RIGHT
		var r_motes: Array[Dictionary] = _build_directional_motes(bounce_pt, rebound_dir, core_col, 6)
		_spawn_mote_burst(r_motes, "shard", mid_col, core_col, bounce_delay_sec, _scale_beat_ms(220), 0.90, "vfx_stage", ink_col)


func _spawn_painted_prop(cfg: Dictionary) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, int(cfg.get("dur_ms", 420)))
	var delay_sec: float = maxf(0.0, float(cfg.get("delay", 0.0)))
	var host: Control = cfg.get("host", null) as Control
	if not is_instance_valid(host):
		host = _anchor_control("vfx_stage")
	var tex_path: String = str(cfg.get("tex_path", ""))
	var tex: Texture2D = _load_prop_texture(tex_path)
	var sz: Vector2 = cfg.get("size", Vector2(64.0, 64.0)) as Vector2
	var piv_frac: Vector2 = cfg.get("pivot_frac", Vector2(0.5, 0.5)) as Vector2
	var tint: Color = cfg.get("tint", Color.WHITE) as Color
	var rim_col: Color = cfg.get("rim_color", _COLOR_IVORY) as Color
	var burn_col: Color = cfg.get("burn_color", rim_col) as Color
	var rim_base: float = clampf(float(cfg.get("rim_strength", 0.70)), 0.0, 2.0)
	var base_op: float = clampf(float(cfg.get("opacity", 0.96)), 0.0, 1.0)
	var rect: TextureRect = null
	var mat: ShaderMaterial = null
	var seed_f: float = float(_next_seed() % 97) + 1.0

	if host != null and tex != null:
		rect = TextureRect.new()
		var custom_name: String = str(cfg.get("node_name", "")).strip_edges()
		rect.name = custom_name if custom_name != "" else ("VfxPaintedProp_" + str(cfg.get("tag", "prop")))
		rect.texture = tex
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = sz
		rect.pivot_offset = Vector2(sz.x * piv_frac.x, sz.y * piv_frac.y)
		rect.z_index = clampi(int(cfg.get("z_index", 1)), 0, 1)
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_PROP_BURN
		mat.set_shader_parameter("dissolve", 0.0)
		mat.set_shader_parameter("opacity", base_op)
		mat.set_shader_parameter("burn_dir", clampf(float(cfg.get("burn_dir", 0.0)), 0.0, 1.0))
		mat.set_shader_parameter("seed", seed_f)
		mat.set_shader_parameter("tint_color", tint)
		mat.set_shader_parameter("tint_strength", clampf(float(cfg.get("tint_strength", 0.30)), 0.0, 0.85))
		mat.set_shader_parameter("rim_color", rim_col)
		mat.set_shader_parameter("rim_strength", rim_base)
		mat.set_shader_parameter("burn_color", burn_col)
		rect.material = mat
		host.add_child(rect)

	var entry: Dictionary = cfg.duplicate()
	entry["node"] = rect
	entry["mat"] = mat
	entry["size"] = sz
	entry["delay"] = delay_sec
	entry["elapsed"] = 0.0
	entry["duration"] = float(clamped_ms) / 1000.0
	entry["rim_base"] = rim_base
	entry["opacity"] = base_op
	entry["cur_pos"] = cfg.get("pos", cfg.get("p0", cfg.get("center", Vector2.ZERO)))
	entry["cur_vel"] = cfg.get("vel", Vector2.ZERO)
	entry["cur_rot"] = float(cfg.get("rot", cfg.get("fan_rot", 0.0)))
	_apply_prop_visual(entry, 0.0, 0.0)
	_active_props.append(entry)


func _spawn_gpu_particles(
	pos: Vector2,
	amount: int,
	lifetime_sec: float,
	delay_sec: float,
	color_a: Color,
	color_b: Color,
	direction: Vector2,
	spread_deg: float,
	speed_min: float,
	speed_max: float,
	gravity: Vector2,
	scale_min: float,
	scale_max: float,
	emission_radius: float = 12.0,
	explosiveness: float = 0.82
) -> void:
	# Respect reduced_motion strictly: skip high-velocity GPU particle bursts.
	if _effective_reduced_motion():
		return
	var stage: Control = _anchor_control("vfx_stage")
	var eff_life: float = maxf(0.18, lifetime_sec * _speed_scale())
	var clamped_delay: float = maxf(0.0, delay_sec)
	var gp: GPUParticles2D = null

	if stage != null:
		gp = GPUParticles2D.new()
		gp.name = "VfxGpuParticles"
		gp.position = pos
		gp.texture = _get_spark_texture()
		gp.amount = maxi(4, amount)
		gp.lifetime = eff_life
		gp.one_shot = true
		gp.explosiveness = clampf(explosiveness, 0.0, 1.0)
		gp.local_coords = false
		gp.z_index = 1

		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = maxf(2.0, emission_radius)
		var norm_dir: Vector2 = direction.normalized() if direction.length_squared() > 0.0001 else Vector2(0.0, -1.0)
		pm.direction = Vector3(norm_dir.x, norm_dir.y, 0.0)
		pm.spread = clampf(spread_deg, 5.0, 180.0)
		pm.initial_velocity_min = maxf(10.0, speed_min)
		pm.initial_velocity_max = maxf(pm.initial_velocity_min + 10.0, speed_max)
		pm.gravity = Vector3(gravity.x, gravity.y, 0.0)
		pm.damping_min = 18.0
		pm.damping_max = 42.0
		pm.scale_min = maxf(0.15, scale_min)
		pm.scale_max = maxf(pm.scale_min, scale_max)

		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		grad.colors = PackedColorArray([
			Color(color_a.r, color_a.g, color_a.b, 0.96),
			Color(color_b.r, color_b.g, color_b.b, 0.84),
			Color(color_b.r, color_b.g, color_b.b, 0.0),
		])
		var gtex := GradientTexture1D.new()
		gtex.gradient = grad
		pm.color_ramp = gtex
		gp.process_material = pm

		if clamped_delay <= 0.0:
			gp.visible = true
			gp.emitting = true
		else:
			gp.visible = false
			gp.emitting = false
		stage.add_child(gp)

	_active_gpu_emitters.append({
		"node": gp,
		"delay": clamped_delay,
		"elapsed": 0.0,
		"duration": eff_life + 0.16,
	})


func _spawn_mist_particles(
	pos: Vector2,
	amount: int,
	lifetime_sec: float,
	delay_sec: float,
	color_a: Color,
	color_b: Color,
	direction: Vector2,
	spread_deg: float,
	speed_min: float,
	speed_max: float,
	gravity: Vector2,
	scale_min: float,
	scale_max: float,
	emission_radius: float = 18.0,
	explosiveness: float = 0.80,
	trail_p0: Vector2 = Vector2.ZERO,
	trail_ctrl: Vector2 = Vector2.ZERO,
	trail_p1: Vector2 = Vector2.ZERO,
	trail_sec: float = 0.0
) -> void:
	# Respect reduced_motion strictly: skip GPU mist bursts.
	if _effective_reduced_motion():
		return
	var stage: Control = _anchor_control("vfx_stage")
	var eff_life: float = maxf(0.22, lifetime_sec * _speed_scale())
	var clamped_delay: float = maxf(0.0, delay_sec)
	var gp: GPUParticles2D = null

	if stage != null:
		gp = GPUParticles2D.new()
		gp.name = "VfxGpuMist"
		gp.position = pos
		var mist_tex: Texture2D = _load_prop_texture(PROP_TEX_MIST_PUFF)
		gp.texture = mist_tex if mist_tex != null else _get_spark_texture()
		gp.amount = maxi(4, amount)
		gp.lifetime = eff_life
		gp.one_shot = true
		gp.explosiveness = clampf(explosiveness, 0.0, 1.0)
		gp.local_coords = false
		gp.z_index = 0

		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = maxf(4.0, emission_radius)
		var norm_dir: Vector2 = direction.normalized() if direction.length_squared() > 0.0001 else Vector2(0.0, -1.0)
		pm.direction = Vector3(norm_dir.x, norm_dir.y, 0.0)
		pm.spread = clampf(spread_deg, 5.0, 180.0)
		pm.initial_velocity_min = maxf(8.0, speed_min)
		pm.initial_velocity_max = maxf(pm.initial_velocity_min + 8.0, speed_max)
		pm.gravity = Vector3(gravity.x, gravity.y, 0.0)
		pm.damping_min = 34.0
		pm.damping_max = 68.0
		pm.angular_velocity_min = -45.0
		pm.angular_velocity_max = 45.0
		pm.scale_min = maxf(0.16, scale_min)
		pm.scale_max = maxf(pm.scale_min, scale_max)

		var sc_curve := Curve.new()
		sc_curve.add_point(Vector2(0.0, 0.56))
		sc_curve.add_point(Vector2(0.45, 1.0))
		sc_curve.add_point(Vector2(1.0, 1.28))
		var sc_tex := CurveTexture.new()
		sc_tex.curve = sc_curve
		pm.scale_curve = sc_tex

		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.18, 0.62, 1.0])
		grad.colors = PackedColorArray([
			Color(color_a.r, color_a.g, color_a.b, 0.0),
			Color(color_a.r, color_a.g, color_a.b, 0.54),
			Color(color_b.r, color_b.g, color_b.b, 0.34),
			Color(color_b.r, color_b.g, color_b.b, 0.0),
		])
		var gtex := GradientTexture1D.new()
		gtex.gradient = grad
		pm.color_ramp = gtex
		gp.process_material = pm

		if clamped_delay <= 0.0:
			gp.visible = true
			gp.emitting = true
		else:
			gp.visible = false
			gp.emitting = false
		stage.add_child(gp)

	_active_gpu_emitters.append({
		"node": gp,
		"delay": clamped_delay,
		"elapsed": 0.0,
		"duration": eff_life + maxf(0.18, trail_sec),
		"trail_p0": trail_p0,
		"trail_ctrl": trail_ctrl,
		"trail_p1": trail_p1,
		"trail_sec": maxf(0.0, trail_sec),
	})


# ---------------------------------------------------------------------------
# Internal: Tier-3 HD Domain Wash, Classical Scroll Typography, Qi Thread
# ---------------------------------------------------------------------------

func _spawn_domain_wash(
	mask_name: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	element: String,
	delay_ms: int,
	dur_ms: int
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("domain_backdrop")
	var rect: TextureRect = null
	var mat: ShaderMaterial = null
	if host != null:
		rect = TextureRect.new()
		rect.name = "DomainTakeoverWash"
		var dom_tex: Texture2D = _resolve_domain_texture(mask_name)
		rect.texture = dom_tex
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.visible = delay_ms <= 0
		var tex_sz: Vector2 = dom_tex.get_size() if dom_tex != null else Vector2(1376.0, 512.0)
		var tex_aspect: float = tex_sz.x / maxf(1.0, tex_sz.y)
		var hsz: Vector2 = host.size if (host.size.x > 1.0 and host.size.y > 1.0) else _stage_size()
		var rect_aspect: float = hsz.x / maxf(1.0, hsz.y)
		mat = ShaderMaterial.new()
		mat.shader = SHADER_DOMAIN_WASH
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("dim_strength", 0.68)
		mat.set_shader_parameter("tint_color", tint)
		mat.set_shader_parameter("secondary_color", _COLOR_BRASS.lerp(core_col, 0.25))
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
		mat.set_shader_parameter("rect_aspect", rect_aspect)
		mat.set_shader_parameter("tex_aspect", tex_aspect)
		rect.material = mat
		host.add_child(rect)

		# Subtle drifting elemental atmosphere motes across the Duel Scroll during the Domain wash.
		if not _effective_reduced_motion():
			_spawn_domain_atmosphere(hsz, element, tint, core_col, shadow_col, float(maxi(0, delay_ms)) / 1000.0, clamped_ms)

	_active_domains.append({
		"node": rect,
		"mat": mat,
		"host": host,
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


func _spawn_domain_atmosphere(
	stage_sz: Vector2,
	element: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	delay_sec: float,
	dur_ms: int
) -> void:
	var k: String = element.strip_edges().to_lower()
	var motes: Array[Dictionary] = []
	var s_at: int = _next_seed()
	var is_rising: bool = k in ["hoa", "fire", "soul", "quang", "light", "hon_don", "chaos"]
	var style: String = _mote_style_for_element(k)
	if style == "shard":
		style = "atmosphere"
	for i in 18:
		var px: float = stage_sz.x * (0.08 + 0.84 * _hash01(s_at + i * 7))
		var py: float = stage_sz.y * (0.14 + 0.74 * _hash01(s_at + i * 13))
		var vx: float = (_hash01(s_at + i * 19) - 0.5) * 42.0
		var vy: float = (-32.0 - 26.0 * _hash01(s_at + i * 23)) if is_rising else (24.0 + 28.0 * _hash01(s_at + i * 23))
		motes.append({
			"pos": Vector2(px, py),
			"vel": Vector2(vx, vy),
			"grav": 0.0,
			"sway": 16.0,
			"phase": float(i) * 0.75,
			"delay_f": float(i % 6) * 0.03,
			"size": 2.0 + 2.0 * _hash01(s_at + i * 29),
			"rot": _hash01(s_at + i * 31) * TAU,
			"spin": 1.4 if i % 2 == 0 else -1.4,
			"alpha": 0.62,
			"col": tint.lerp(core_col, 0.36),
		})
	_spawn_mote_burst(motes, style, tint, core_col, delay_sec, dur_ms, 0.74, "domain_backdrop", shadow_col)


func _spawn_calligraphy_ribbon(
	art_name: String,
	tint: Color,
	shadow_col: Color,
	caster_side: String,
	dur_ms: int,
	art_icon: Texture2D = null
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("ribbon_layer")
	var panel: PanelContainer = null
	if host != null:
		panel = PanelContainer.new()
		panel.name = "CalligraphyArtRibbon"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Refined dark-ink wash strip gliding softly beside attacker's inner shoulder.
		var bg_wash: Color = _COLOR_INK_BG.lerp(shadow_col, 0.38)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(bg_wash.r, bg_wash.g, bg_wash.b, 0.82)
		sb.border_color = Color(tint.r, tint.g, tint.b, 0.72)
		sb.border_width_top = 0
		sb.border_width_bottom = 1
		sb.border_width_left = 0
		sb.border_width_right = 0
		sb.corner_radius_top_left = 2
		sb.corner_radius_top_right = 2
		sb.corner_radius_bottom_left = 2
		sb.corner_radius_bottom_right = 2
		sb.content_margin_left = 10 if art_icon != null else 16
		sb.content_margin_right = 12 if art_icon != null else 16
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		panel.add_theme_stylebox_override(&"panel", sb)

		var hbox := HBoxContainer.new()
		hbox.name = "CalloutRow"
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override(&"separation", 9)
		panel.add_child(hbox)

		var icon_frame: PanelContainer = null
		if art_icon != null:
			icon_frame = PanelContainer.new()
			icon_frame.name = "ArtCalloutIconFrame"
			icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var fsb := StyleBoxFlat.new()
			fsb.bg_color = _COLOR_CALLOUT_MAT
			fsb.border_color = _COLOR_BRASS
			fsb.set_border_width_all(1)
			fsb.content_margin_left = 2
			fsb.content_margin_right = 2
			fsb.content_margin_top = 2
			fsb.content_margin_bottom = 2
			icon_frame.add_theme_stylebox_override(&"panel", fsb)

			var icon_rect := TextureRect.new()
			icon_rect.name = "ArtCalloutIcon"
			icon_rect.texture = art_icon
			icon_rect.custom_minimum_size = Vector2(36, 36)
			icon_rect.size = Vector2(36, 36)
			icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_frame.add_child(icon_rect)

		var lbl := Label.new()
		lbl.name = "RibbonText"
		lbl.text = art_name if art_name != "" else "Art"
		lbl.horizontal_alignment = (
			HORIZONTAL_ALIGNMENT_LEFT if (caster_side == "A" and icon_frame != null)
			else (HORIZONTAL_ALIGNMENT_RIGHT if (caster_side == "B" and icon_frame != null) else HORIZONTAL_ALIGNMENT_CENTER)
		)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override(&"font_size", 14)
		lbl.add_theme_color_override(&"font_color", _COLOR_CALLOUT_IVORY)
		lbl.add_theme_color_override(&"font_outline_color", Color(0.05, 0.03, 0.02, 0.88))
		lbl.add_theme_constant_override(&"outline_size", 2)

		# Mirror cleanly by side: Side A = [36x36 Icon] Art Name; Side B = Art Name [36x36 Icon].
		if caster_side == "B":
			hbox.add_child(lbl)
			if icon_frame != null:
				hbox.add_child(icon_frame)
		else:
			if icon_frame != null:
				hbox.add_child(icon_frame)
			hbox.add_child(lbl)

		panel.custom_minimum_size = Vector2(180, 52 if icon_frame != null else 32)
		host.add_child(panel)
		panel.reset_size()

	_active_ribbons.append({
		"node": panel,
		"side": caster_side,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


func _spawn_cutin_banner(
	art_name: String,
	caster_name: String,
	tint: Color,
	core_col: Color,
	caster_side: String,
	delay_ms: int,
	dur_ms: int,
	art_icon: Texture2D = null
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("cutin_layer")
	var panel: PanelContainer = null
	var seal_stamp: PanelContainer = null
	if host != null:
		panel = PanelContainer.new()
		panel.name = "Tier3CutInBanner"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = delay_ms <= 0
		# Donghua Xianxia Tier-3 Cut-In Strip: wide dramatic sumi-ink lacquer slash band (0.90 alpha),
		# double antique-gold top/bottom border rules, 64x64 double-brass Hero Medallion on the left,
		# bold gold-embossed calligraphy title, and slamming cinnabar-vermilion Daoist seal stamp on the right.
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.042, 0.025, 0.018, 0.90)
		sb.border_color = Color(_COLOR_BRASS.r, _COLOR_BRASS.g, _COLOR_BRASS.b, 0.94)
		sb.border_width_top = 2
		sb.border_width_bottom = 2
		sb.border_width_left = 0
		sb.border_width_right = 0
		sb.content_margin_left = 0
		sb.content_margin_right = 0
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		panel.add_theme_stylebox_override(&"panel", sb)

		# Inner double antique-gold hairline rule frame.
		var inner_band := PanelContainer.new()
		inner_band.name = "CutInInnerGoldBand"
		inner_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var inner_sb := StyleBoxFlat.new()
		inner_sb.bg_color = Color(0.055, 0.032, 0.022, 0.38)
		inner_sb.border_color = Color(_COLOR_BRASS_INNER.r, _COLOR_BRASS_INNER.g, _COLOR_BRASS_INNER.b, 0.76)
		inner_sb.border_width_top = 1
		inner_sb.border_width_bottom = 1
		inner_sb.border_width_left = 0
		inner_sb.border_width_right = 0
		inner_sb.content_margin_left = 26
		inner_sb.content_margin_right = 26
		inner_sb.content_margin_top = 10
		inner_sb.content_margin_bottom = 10
		inner_band.add_theme_stylebox_override(&"panel", inner_sb)
		panel.add_child(inner_band)

		var hbox := HBoxContainer.new()
		hbox.name = "CutInRow"
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override(&"separation", 16)
		inner_band.add_child(hbox)

		# Flanking left antique-gold horizontal slash rule.
		var rule_l := ColorRect.new()
		rule_l.name = "BrassRuleLeft"
		rule_l.custom_minimum_size = Vector2(36, 2)
		rule_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rule_l.color = Color(_COLOR_BRASS_INNER.r, _COLOR_BRASS_INNER.g, _COLOR_BRASS_INNER.b, 0.88)
		rule_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(rule_l)

		# Double antique-brass Hero Medallion (64x64) — omitted cleanly when art_icon == null (e.g. tribulation_strike).
		if art_icon != null:
			var outer_frame := PanelContainer.new()
			outer_frame.name = "HeroMedallionOuterFrame"
			outer_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			outer_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var osb := StyleBoxFlat.new()
			osb.bg_color = _COLOR_ROSEWOOD_MAT
			osb.border_color = _COLOR_BRASS
			osb.set_border_width_all(2)
			osb.content_margin_left = 2
			osb.content_margin_right = 2
			osb.content_margin_top = 2
			osb.content_margin_bottom = 2
			outer_frame.add_theme_stylebox_override(&"panel", osb)

			var inner_frame := PanelContainer.new()
			inner_frame.name = "HeroMedallionInnerFrame"
			inner_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var isb := StyleBoxFlat.new()
			isb.bg_color = _COLOR_INK_BG
			isb.border_color = _COLOR_BRASS_INNER
			isb.set_border_width_all(1)
			isb.content_margin_left = 0
			isb.content_margin_right = 0
			isb.content_margin_top = 0
			isb.content_margin_bottom = 0
			inner_frame.add_theme_stylebox_override(&"panel", isb)

			var med_icon := TextureRect.new()
			med_icon.name = "HeroMedallionIcon"
			med_icon.texture = art_icon
			med_icon.custom_minimum_size = Vector2(64, 64)
			med_icon.size = Vector2(64, 64)
			med_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			med_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			med_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			med_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inner_frame.add_child(med_icon)
			outer_frame.add_child(inner_frame)
			hbox.add_child(outer_frame)

		var vbox := VBoxContainer.new()
		vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override(&"separation", 3)
		hbox.add_child(vbox)

		var title := Label.new()
		title.name = "CutInTitle"
		title.text = _wide_track_title(art_name if art_name != "" else "Ultimate")
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_font_size_override(&"font_size", 23)
		title.add_theme_color_override(&"font_color", _COLOR_IVORY.lerp(_COLOR_BRASS_INNER, 0.32))
		title.add_theme_color_override(&"font_outline_color", Color(0.05, 0.025, 0.015, 0.95))
		title.add_theme_constant_override(&"outline_size", 4)
		title.add_theme_color_override(&"font_shadow_color", Color(0.04, 0.02, 0.01, 0.88))
		title.add_theme_constant_override(&"shadow_offset_x", 0)
		title.add_theme_constant_override(&"shadow_offset_y", 2)
		title.add_theme_constant_override(&"shadow_outline_size", 2)
		vbox.add_child(title)

		if caster_name != "":
			var sub := Label.new()
			sub.name = "CutInSubtitle"
			sub.text = caster_name
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub.add_theme_font_size_override(&"font_size", 13)
			sub.add_theme_color_override(&"font_color", _COLOR_BONE.lerp(core_col.lerp(tint, 0.4), 0.28))
			vbox.add_child(sub)

		# Crisp cinnabar-vermilion Daoist seal stamp badge (#B83227 + gold border) slamming onto the right!
		seal_stamp = PanelContainer.new()
		seal_stamp.name = "DaoistSealStamp"
		seal_stamp.custom_minimum_size = Vector2(36, 36)
		seal_stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal_stamp.pivot_offset = Vector2(18, 18)
		var seal_sb := StyleBoxFlat.new()
		seal_sb.bg_color = _COLOR_CINNABAR_SEAL
		seal_sb.border_color = _COLOR_BRASS_INNER
		seal_sb.set_border_width_all(2)
		seal_sb.set_corner_radius_all(2)
		seal_sb.content_margin_left = 3
		seal_sb.content_margin_right = 3
		seal_sb.content_margin_top = 1
		seal_sb.content_margin_bottom = 1
		seal_stamp.add_theme_stylebox_override(&"panel", seal_sb)

		var seal_lbl := Label.new()
		seal_lbl.name = "DaoistSealGlyph"
		seal_lbl.text = "印"
		seal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		seal_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		seal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal_lbl.add_theme_font_size_override(&"font_size", 18)
		seal_lbl.add_theme_color_override(&"font_color", _COLOR_IVORY)
		seal_lbl.add_theme_color_override(&"font_outline_color", Color(0.24, 0.04, 0.03, 0.92))
		seal_lbl.add_theme_constant_override(&"outline_size", 2)
		seal_stamp.add_child(seal_lbl)
		hbox.add_child(seal_stamp)

		# Flanking right antique-gold horizontal slash rule.
		var rule_r := ColorRect.new()
		rule_r.name = "BrassRuleRight"
		rule_r.custom_minimum_size = Vector2(36, 2)
		rule_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rule_r.color = Color(_COLOR_BRASS_INNER.r, _COLOR_BRASS_INNER.g, _COLOR_BRASS_INNER.b, 0.88)
		rule_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(rule_r)

		panel.custom_minimum_size = Vector2(460 if art_icon != null else 420, 96 if art_icon != null else 64)
		host.add_child(panel)
		panel.reset_size()

	_active_cutins.append({
		"node": panel,
		"seal_node": seal_stamp,
		"side": caster_side,
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


func _spawn_qi_spark(
	slot_global_center: Vector2,
	caster_side: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	dur_ms: int,
	delay_ms: int = 0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("link_overlay")
	var line: Line2D = null
	var mat: ShaderMaterial = null
	var start_local: Vector2 = slot_global_center
	var end_local: Vector2 = _portrait_global_center(caster_side)
	var reduced: bool = _effective_reduced_motion()
	if host != null:
		if host.is_inside_tree():
			var inv := host.get_global_transform().affine_inverse()
			start_local = inv * slot_global_center
			end_local = inv * _portrait_global_center(caster_side)
		var ctrl: Vector2 = start_local.lerp(end_local, 0.5) + Vector2(24.0 if caster_side == "A" else -24.0, -18.0)
		line = Line2D.new()
		line.name = "QiChargeThread"
		line.points = _quad_bezier(start_local, ctrl, end_local, 18)
		line.width = 5.5
		line.default_color = Color.WHITE
		line.texture = _get_white_texture()
		line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
		line.antialiased = true
		line.visible = delay_ms <= 0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_INK_RIBBON
		mat.set_shader_parameter("head_t", 1.05 if reduced else 0.02)
		mat.set_shader_parameter("tail_t", -0.05 if reduced else -0.50)
		mat.set_shader_parameter("ink_color", shadow_col)
		mat.set_shader_parameter("mid_color", tint)
		mat.set_shader_parameter("core_color", core_col)
		mat.set_shader_parameter("opacity", 0.84)
		mat.set_shader_parameter("bristle_seed", float(_next_seed() % 73) + 1.0)
		mat.set_shader_parameter("dry_brush", 0.38)
		mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)
		line.material = mat
		host.add_child(line)

	_active_sparks.append({
		"node": line,
		"mat": mat,
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


# ---------------------------------------------------------------------------
# Internal: Persistent Option B Ward Barrier Frames & Portrait Juice Overlays
# ---------------------------------------------------------------------------

func _setup_persistent_ward_rings() -> void:
	var shell_tex: Texture2D = _get_ward_shell_texture()
	for side in ["A", "B"]:
		var key: String = "ward_ring_a" if side == "A" else "ward_ring_b"
		var host: Control = _anchor_control(key)
		if host == null:
			continue
		var layers: Array[Dictionary] = []
		var base_col: Color = _COLOR_WARD_CB if _colourblind else _COLOR_WARD_DEFAULT
		var core_col: Color = base_col.lerp(_COLOR_IVORY, 0.74)
		var facing_f: float = 1.0 if side == "A" else -1.0
		var stack: Array = _ensure_ward_stack_slots(side)
		for wi in MAX_STACKED_WARDS:
			var rect := TextureRect.new()
			rect.name = ("WardMandalaRing_" + side) if wi == 0 else ("WardMandalaRing_%s_%d" % [side, wi])
			rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_SCALE
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.z_index = wi
			rect.visible = false
			rect.texture = _get_white_texture()
			var ls: Dictionary = stack[wi] as Dictionary
			var mat := ShaderMaterial.new()
			mat.shader = SHADER_WARD_MANDALA
			mat.set_shader_parameter("angle_rad", float(ls.get("angle_rad", float(wi) * 0.72)))
			mat.set_shader_parameter("tint_color", base_col)
			mat.set_shader_parameter("core_color", core_col)
			mat.set_shader_parameter("opacity", 0.92 if wi == 0 else 0.84)
			mat.set_shader_parameter("absorb_pulse", 0.0)
			mat.set_shader_parameter("crack_amount", 0.0)
			mat.set_shader_parameter("crack_level", 0.0)
			mat.set_shader_parameter("crack_seed", float(ls.get("crack_seed", 1.7 + float(wi) * 2.1)))
			mat.set_shader_parameter("shatter_progress", 0.0)
			mat.set_shader_parameter("colourblind_dashed", 1.0 if _colourblind else 0.0)
			mat.set_shader_parameter("frame_size", Vector2(240.0, 320.0))
			mat.set_shader_parameter("border_grow_px", 14.0)
			mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
			mat.set_shader_parameter("facing", facing_f)
			mat.set_shader_parameter("hit_uv", Vector2(0.66 if side == "A" else 0.34, 0.50))
			mat.set_shader_parameter("ripple_progress", 1.0)
			mat.set_shader_parameter("ripple_strength", 0.0)
			if shell_tex != null:
				mat.set_shader_parameter("shell_tex", shell_tex)
				mat.set_shader_parameter("use_shell_tex", 1.0)
			else:
				mat.set_shader_parameter("use_shell_tex", 0.0)
			rect.material = mat
			host.add_child(rect)
			layers.append({"node": rect, "mat": mat})

		host.visible = false
		_ward_nodes[side] = {
			"node": layers[0]["node"],
			"mat": layers[0]["mat"],
			"host": host,
			"layers": layers,
		}
		_layout_ward_ring(side)
		if not host.resized.is_connected(_layout_ward_ring.bind(side)):
			host.resized.connect(_layout_ward_ring.bind(side))


func _setup_portrait_juice_overlays() -> void:
	for side in ["A", "B"]:
		var key: String = "portrait_a" if side == "A" else "portrait_b"
		var host: Control = _anchor_control(key)
		if host == null:
			continue
		var rect := ColorRect.new()
		rect.name = "PortraitJuiceRim_" + side
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.color = Color.WHITE
		rect.z_index = 4
		rect.visible = false
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_PORTRAIT_JUICE
		mat.set_shader_parameter("rim_color", _COLOR_BRASS)
		mat.set_shader_parameter("rim_strength", 0.0)
		mat.set_shader_parameter("flash_color", _COLOR_IVORY)
		mat.set_shader_parameter("flash_amount", 0.0)
		mat.set_shader_parameter("impact_side", 0.0)
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
		rect.material = mat
		host.add_child(rect)
		_portrait_juice[side] = {
			"node": rect,
			"mat": mat,
			"rim_strength": 0.0,
			"rim_remaining": 0.0,
			"rim_duration": 0.0,
			"flash_amount": 0.0,
			"flash_remaining": 0.0,
			"flash_duration": 0.0,
		}


func _setup_status_aura_overlays() -> void:
	for side in ["A", "B"]:
		var key: String = "portrait_a" if side == "A" else "portrait_b"
		var host: Control = _anchor_control(key)
		if host == null:
			continue
		var slots: Array = []
		for i in MAX_STATUS_AURAS:
			var tr := TextureRect.new()
			tr.name = "StatusAura_%s_%d" % [side, i]
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			tr.offset_left = -10.0
			tr.offset_top = -10.0
			tr.offset_right = 10.0
			tr.offset_bottom = 10.0
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.z_index = 2
			tr.visible = false
			var cmat := CanvasItemMaterial.new()
			cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			tr.material = cmat
			host.add_child(tr)
			slots.append(tr)
		_status_aura_nodes[side] = slots


static func _normalize_status_aura_key(raw_key: String) -> String:
	var k: String = raw_key.strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	if k == "":
		return ""
	if STATUS_AURA_TEXTURES.has(k):
		return k
	if k.contains("burn") or k.contains("ignite") or k.contains("scorch") or k.contains("fire") or k.contains("hoa") or k.contains("flame"):
		return "burn"
	if k.contains("bleed") or k.contains("hemorrhage") or k.contains("rend") or k.contains("blood"):
		return "bleed"
	if k.contains("frost") or k.contains("chill") or k.contains("freeze") or k.contains("rime") or k.contains("slow") or k.contains("cold") or k.contains("ice") or k.contains("bang"):
		return "frost"
	if k.contains("poison") or k.contains("canker") or k.contains("blight") or k.contains("toxic") or k.contains("venom") or k.contains("rot"):
		return "poison"
	if k.contains("shadow") or k.contains("afraid") or k.contains("heart_demon") or k.contains("curse") or k.contains("soul_shaken") or k.contains("slackened") or k.contains("dark") or k.contains("tam_ma") or k.contains("fear") or k.contains("wither"):
		return "shadow_curse"
	if k.contains("silence") or k.contains("seal") or k.contains("bound") or k.contains("bind") or k.contains("stun") or k.contains("root") or k.contains("lock") or k.contains("stagnat") or k.contains("sunder"):
		return "sealed_bound"
	if k.contains("empower") or k.contains("bank") or k.contains("pressing") or k.contains("surge") or k.contains("buff"):
		return "empowered"
	if k.contains("regen") or k.contains("heal") or k.contains("cleanse") or k.contains("composed") or k.contains("vital") or k.contains("hot"):
		return "regen_vitality"
	return ""


func _load_status_aura_texture(canon_key: String) -> Texture2D:
	if _status_aura_tex_cache.has(canon_key):
		return _status_aura_tex_cache[canon_key] as Texture2D
	var path: String = str(STATUS_AURA_TEXTURES.get(canon_key, ""))
	if path == "":
		return null
	var tex: Texture2D = _load_prop_texture(path)
	if tex != null:
		_status_aura_tex_cache[canon_key] = tex
	return tex


func _status_aura_tint(canon_key: String) -> Color:
	if not _colourblind:
		return Color.WHITE
	match canon_key:
		"burn":
			return Color("#F2A629")
		"bleed":
			return Color("#E66100")
		"frost":
			return Color("#B8EEFF")
		"poison":
			return Color("#00B4D8")
		"shadow_curse":
			return Color("#CC79A7")
		"sealed_bound":
			return Color("#F0E442")
		"empowered":
			return Color("#FFF4B8")
		"regen_vitality":
			return Color("#56B4E9")
		_:
			return Color.WHITE


func _refresh_status_auras_visual(side: String) -> void:
	var s: String = _norm_side(side)
	var slots_v: Variant = _status_aura_nodes.get(s, [])
	if not (slots_v is Array):
		return
	var slots: Array = slots_v as Array
	var keys: Array = _status_aura_keys.get(s, []) as Array
	var hide_all: bool = _suppressed or bool(_side_ko.get(s, false))
	var reduced: bool = _effective_reduced_motion()
	var phase_side: float = 0.0 if s == "A" else 1.15
	for i in slots.size():
		var nd: Variant = slots[i]
		if not is_instance_valid(nd) or not (nd is TextureRect):
			continue
		var tr: TextureRect = nd as TextureRect
		if hide_all or i >= keys.size():
			tr.visible = false
			continue
		var k: String = str(keys[i])
		var tex: Texture2D = _load_status_aura_texture(k)
		if tex == null:
			tr.visible = false
			continue
		if tr.texture != tex:
			tr.texture = tex
		var base_c: Color = _status_aura_tint(k)
		var alpha: float = 0.78 if reduced else lerpf(0.68, 0.92, 0.5 + 0.5 * sin(_visual_clock_sec * 2.4 + float(i) * 2.094 + phase_side))
		tr.modulate = Color(base_c.r, base_c.g, base_c.b, alpha)
		tr.visible = true


func _step_status_auras(_delta: float) -> void:
	for side in ["A", "B"]:
		var keys: Array = _status_aura_keys.get(side, []) as Array
		if keys.is_empty():
			continue
		_refresh_status_auras_visual(side)


static func _resolve_companion_sprite_key(comp_id: String, comp_info: Dictionary = {}) -> String:
	var is_swarm: bool = bool(comp_info.get("is_swarm", false))
	var tokens_parts: Array[String] = [
		comp_id,
		str(comp_info.get("family", "")),
		str(comp_info.get("species", "")),
		str(comp_info.get("name", "")),
		str(comp_info.get("kind", "")),
		str(comp_info.get("archetype", "")),
	]
	var tags_v: Variant = comp_info.get("tags", [])
	if tags_v is Array:
		for tg in tags_v as Array:
			tokens_parts.append(str(tg))
	var meta_v: Variant = comp_info.get("meta", {})
	if meta_v is Dictionary:
		var md: Dictionary = meta_v as Dictionary
		tokens_parts.append(str(md.get("art_name", "")))
		tokens_parts.append(str(md.get("archetype", "")))
	var hay: String = " ".join(tokens_parts).to_lower()
	var elem: String = str(comp_info.get("element", "")).strip_edges().to_lower()
	if elem == "" and meta_v is Dictionary:
		elem = str((meta_v as Dictionary).get("element", "")).strip_edges().to_lower()

	if is_swarm:
		return "insect"
	for kw in [
		"insect", "swarm", "colony", "cicada", "scorpion", "bee", "wasp", "hornet",
		"centipede", "silkworm", "worm", "spider", "beetle", "scarab", "locust",
		"moth", "linh nga", "gnat", "leech", "bich_doc", "han_tam", "loi_cham", "thiet_khai",
		"huyet_sat", "xich_diem", "thon_linh", "u_anh",
	]:
		if hay.contains(kw):
			return "insect"
	for kw in [
		"dragon", "wyrm", "serpent", "flood_dragon", "loong", "jiao", "water_dragon",
		"carp", "linh ngư", "linh lý", "linh giao", "giao",
	]:
		if hay.contains(kw):
			return "dragon"
	for kw in ["phoenix", "luan", "loan", "fire_bird", "vermilion", "roc", "tieu_loan", "xich_quan", "tieu_vi", "wutong"]:
		if hay.contains(kw):
			return "phoenix"
	for kw in ["tiger", "lynx", "lion", "leopard", "white_tiger", "tiem_anh", "jade_tiger", "linh hổ", "linh miêu"]:
		if hay.contains(kw):
			return "tiger"
	for kw in ["wolf", "hound", "frost_wolf", "han_tich", "bat_phe", "tuyết lang", "linh lang"]:
		if hay.contains(kw):
			return "wolf"
	for kw in [
		"tortoise", "turtle", "cattle", "cow", "steed", "horse", "mare",
		"stone_warden", "bear", "ox", "dap_van", "hong_tong", "lao_hoang",
		"linh quy", "linh mã", "linh kỳ",
	]:
		if hay.contains(kw):
			return "tortoise"
	for kw in [
		"crane", "eagle", "hawk", "spirit_bird", "raptor", "wind", "stormcloud",
		"sparrow", "drongo", "magpie", "kingfisher", "swallow", "petrel", "jay", "bird",
		"han_vu", "bat_phi", "thanh_dien", "thuong_muc", "que_tuoc", "mac_vu", "quy_thuoc", "ngu_cau",
		"linh điểu", "linh tước", "yến đàn", "hạc",
	]:
		if hay.contains(kw):
			return "crane"
	for kw in [
		"fox", "marten", "sable", "seal_aquatic", "seal", "ngoc_dieu", "ngan_ti", "lang_nhi", "tiem_nhi",
		"linh điêu", "thanh điêu",
	]:
		if hay.contains(kw):
			return "fox"
	if elem in ["ice", "bang", "cold"]:
		return "wolf"
	if elem in ["fire", "hoa"]:
		return "phoenix"
	if elem in ["metal", "kim"]:
		return "tiger"
	if elem in ["earth", "tho"]:
		return "tortoise"
	if elem in ["water", "thuy"]:
		return "dragon"
	if elem in ["wind", "phong"]:
		return "crane"
	return "fox"


static func _default_element_for_companion_key(sprite_key: String) -> String:
	match sprite_key:
		"dragon":
			return "water"
		"phoenix":
			return "fire"
		"tiger":
			return "metal"
		"wolf":
			return "ice"
		"tortoise":
			return "earth"
		"insect":
			return "wood"
		"crane":
			return "wind"
		_:
			return "soul"


func _spawn_pb_channel_seal(side: String, tint: Color, core_col: Color) -> bool:
	var s: String = _norm_side(side)
	_clear_pb_channel_seal(s)
	var stage: Control = _anchor_control("vfx_stage")
	var tex: Texture2D = _load_prop_texture(PROP_TEX_PHUBAO_CHANNEL_SEAL)
	if stage == null or tex == null:
		return false
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var dir_s: float = 1.0 if s == "A" else -1.0
	var base_pt: Vector2 = _portrait_facing_edge(s) + Vector2(dir_s * 34.0 * scale_r, -18.0 * scale_r)
	var sz := Vector2(88.0, 132.0) * scale_r
	var tr := TextureRect.new()
	tr.name = "VfxPhuBaoChannelSeal_" + s
	tr.texture = tex
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.z_index = 1
	tr.size = sz
	tr.pivot_offset = sz * 0.5
	tr.position = base_pt - sz * 0.5
	var cmat := CanvasItemMaterial.new()
	cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	tr.material = cmat
	var seal_col: Color = tint.lerp(core_col, 0.45) if _colourblind else Color(1.0, 0.94, 0.84, 0.92)
	tr.modulate = seal_col
	stage.add_child(tr)
	_pb_channel_seals[s] = {
		"node": tr,
		"base_pos": base_pt,
		"size": sz,
		"elapsed": 0.0,
		"max_dur": 4.5,
		"mote_accum": 0.0,
		"tint": seal_col,
		"core_col": core_col,
	}
	return true


func _clear_pb_channel_seal(side: String) -> void:
	var s: String = _norm_side(side)
	if _pb_channel_seals.has(s):
		var rec: Dictionary = _pb_channel_seals[s] as Dictionary
		_detach_and_free(rec.get("node") as Node)
		_pb_channel_seals.erase(s)


func _clear_pb_channel_seals() -> void:
	for s in _pb_channel_seals.keys():
		var rec: Dictionary = _pb_channel_seals[s] as Dictionary
		_detach_and_free(rec.get("node") as Node)
	_pb_channel_seals.clear()


func _step_pb_channel_seals(delta: float) -> void:
	if _pb_channel_seals.is_empty():
		return
	var reduced: bool = _effective_reduced_motion()
	var expired: Array[String] = []
	for side_k in _pb_channel_seals.keys():
		var s: String = str(side_k)
		var rec: Dictionary = _pb_channel_seals[s] as Dictionary
		var tr: TextureRect = rec.get("node") as TextureRect
		if not is_instance_valid(tr):
			expired.append(s)
			continue
		var el: float = float(rec.get("elapsed", 0.0)) + delta
		rec["elapsed"] = el
		var max_d: float = float(rec.get("max_dur", 4.5))
		if el >= max_d or _suppressed:
			expired.append(s)
			continue
		var base_pt: Vector2 = rec.get("base_pos", Vector2.ZERO) as Vector2
		var sz: Vector2 = rec.get("size", Vector2(88.0, 132.0)) as Vector2
		var bob_y: float = 0.0 if reduced else sin(el * 3.8) * 6.5
		var pulse_a: float = 0.86 if reduced else lerpf(0.76, 0.98, 0.5 + 0.5 * sin(el * 5.2))
		var pulse_s: float = 1.0 if reduced else lerpf(0.97, 1.04, 0.5 + 0.5 * sin(el * 4.1))
		var fade_out: float = 1.0 - smoothstep_f(max_d - 0.35, max_d, el)
		tr.position = base_pt + Vector2(0.0, bob_y) - sz * 0.5
		tr.scale = Vector2(pulse_s, pulse_s)
		var col: Color = rec.get("tint", Color.WHITE) as Color
		tr.modulate = Color(col.r, col.g, col.b, pulse_a * fade_out)
		if not reduced:
			var ma: float = float(rec.get("mote_accum", 0.0)) + delta
			if ma >= 0.32:
				ma = 0.0
				var spark_motes: Array[Dictionary] = _build_inward_charge_motes(base_pt + Vector2(0.0, bob_y), _COLOR_BRASS_INNER, 4)
				_spawn_mote_burst(spark_motes, "star", Color("#E85D38"), _COLOR_BRASS_INNER, 0.0, _scale_beat_ms(260), 0.75, "vfx_stage")
			rec["mote_accum"] = ma
	for ex in expired:
		_clear_pb_channel_seal(ex)


func _snap_pb_channel_seal_in_two(side: String, crimson: Color, amber: Color, core_col: Color, scale_r: float) -> int:
	var s: String = _norm_side(side)
	var dir_s: float = 1.0 if s == "A" else -1.0
	var snap_center: Vector2 = _portrait_facing_edge(s) + Vector2(dir_s * 34.0 * scale_r, -18.0 * scale_r)
	var snap_sz := Vector2(88.0, 132.0) * scale_r
	if _pb_channel_seals.has(s):
		var rec: Dictionary = _pb_channel_seals[s] as Dictionary
		var old_nd: Variant = rec.get("node")
		if is_instance_valid(old_nd) and old_nd is Control:
			snap_center = (old_nd as Control).position + (old_nd as Control).size * 0.5
			snap_sz = (old_nd as Control).size
		_clear_pb_channel_seal(s)

	var stage: Control = _anchor_control("vfx_stage")
	var tex: Texture2D = _load_prop_texture(PROP_TEX_PHUBAO_CHANNEL_SEAL)
	if stage == null or tex == null:
		return 0
	var tex_sz: Vector2 = tex.get_size()
	if tex_sz.x <= 1.0 or tex_sz.y <= 1.0:
		return 0
	var half_h: float = snap_sz.y * 0.5
	var dur_ms: int = _scale_beat_ms(480)
	var spawned: int = 0
	for half_idx in 2:
		var is_top: bool = (half_idx == 0)
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(0.0, 0.0 if is_top else tex_sz.y * 0.5, tex_sz.x, tex_sz.y * 0.5)
		var tr := TextureRect.new()
		tr.name = "VfxPhuBaoSealHalfTop" if is_top else "VfxPhuBaoSealHalfBot"
		tr.texture = atlas
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.z_index = 1
		var h_sz := Vector2(snap_sz.x, half_h)
		var start_center: Vector2 = snap_center + Vector2(0.0, -half_h * 0.5 if is_top else half_h * 0.5)
		tr.size = h_sz
		tr.pivot_offset = h_sz * 0.5
		tr.position = start_center - h_sz * 0.5
		var cmat := CanvasItemMaterial.new()
		cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		tr.material = cmat
		stage.add_child(tr)
		var vel_v := Vector2(-dir_s * (36.0 if is_top else 28.0), -64.0 if is_top else 58.0) * scale_r
		var entry: Dictionary = {
			"type": "pb_seal_half",
			"node": tr,
			"start_center": start_center,
			"vel": vel_v,
			"size": h_sz,
			"spin_deg": (-42.0 if is_top else 48.0) * dir_s,
			"tint": amber.lerp(core_col, 0.35),
			"delay": 0.0,
			"elapsed": 0.0,
			"duration": float(maxi(MIN_BEAT_MS, dur_ms)) / 1000.0,
		}
		_apply_beat_visual(entry, 0.0)
		_active_beats.append(entry)
		spawned += 1

	# Crisp golden-cinnabar snap spark burst right along the fracture seam.
	if not _effective_reduced_motion():
		var snap_motes: Array[Dictionary] = _build_element_motes(snap_center, "fire", amber, 12, -dir_s, false)
		_spawn_mote_burst(snap_motes, "star", crimson, core_col, 0.0, _scale_beat_ms(340), 0.94, "vfx_stage")
		spawned += 1
	return spawned


func _setup_arena_weather() -> void:
	var host: Control = _anchor_control("domain_backdrop")
	if host == null:
		return
	var canvas := _ArenaWeatherCanvas.new()
	canvas.name = "ArenaWeatherCanvas"
	canvas.z_index = 0
	canvas.stage_size = _stage_size()
	canvas.weather_kind = _arena_weather_kind
	canvas.custom_tint = _arena_weather_tint
	canvas.reduced_motion = _effective_reduced_motion()
	canvas.init_pool()
	host.add_child(canvas)
	_arena_weather_canvas = canvas
	_sync_arena_weather_visibility()


func _sync_arena_weather_visibility() -> void:
	if not is_instance_valid(_arena_weather_canvas):
		return
	var eff_rm: bool = _effective_reduced_motion()
	_arena_weather_canvas.reduced_motion = eff_rm
	var should_show: bool = (not _suppressed) and (not eff_rm) and (_arena_weather_kind != "none") and (_arena_weather_kind != "")
	_arena_weather_canvas.visible = should_show
	if should_show:
		_arena_weather_canvas.queue_redraw()


func _update_arena_weather(delta: float) -> void:
	if not is_instance_valid(_arena_weather_canvas):
		return
	_sync_arena_weather_visibility()
	if not _arena_weather_canvas.visible:
		return
	_arena_weather_canvas.stage_size = _stage_size()
	_arena_weather_canvas.step_pool(delta)


func _find_portrait_texture(side: String) -> Texture2D:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode == null:
		return null
	var stack: Array[Node] = [pnode]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is TextureRect and not str(cur.name).begins_with("StatusAura_"):
			var tex: Texture2D = (cur as TextureRect).texture
			if tex != null:
				return tex
		for ch in cur.get_children():
			stack.append(ch)
	return null


func _spawn_portrait_afterimage(side: String, lunge_vec: Vector2, tint: Color) -> void:
	if _suppressed or _effective_reduced_motion() or _speed >= 3.5:
		return
	var s: String = _norm_side(side)
	var bp: Dictionary = _back_rig_parent(s)
	var parent_ctl: Control = bp.get("parent") as Control
	if parent_ctl == null or not is_instance_valid(parent_ctl):
		return
	var local_to_portrait: bool = bool(bp.get("local_to_portrait", false))
	var rig_rect: Rect2 = _rig_rect_in_parent(s, local_to_portrait)
	var tex: Texture2D = _find_portrait_texture(s)
	var use_tex: Texture2D = tex if tex != null else _get_white_texture()
	var ghost_col: Color = tint.lerp(_COLOR_IVORY, 0.25)
	var dir_trail: Vector2 = -lunge_vec
	if dir_trail.length_squared() < 4.0:
		dir_trail = Vector2(-18.0 if s == "A" else 18.0, 0.0)
	for gi in 2:
		var tr := TextureRect.new()
		tr.name = "VfxPortraitAfterimage_%s_%d" % [s, gi]
		tr.texture = use_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if tex != null else TextureRect.STRETCH_SCALE
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.z_index = 0
		tr.size = rig_rect.size
		tr.pivot_offset = rig_rect.size * 0.5
		var frac: float = 0.45 if gi == 0 else 0.90
		var start_pos: Vector2 = rig_rect.position + dir_trail * frac
		tr.position = start_pos
		var cmat := CanvasItemMaterial.new()
		cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		tr.material = cmat
		parent_ctl.add_child(tr)
		var entry: Dictionary = {
			"type": "afterimage",
			"node": tr,
			"start_pos": start_pos,
			"drift": dir_trail * (0.28 if gi == 0 else 0.48),
			"tint": ghost_col,
			"start_alpha": 0.42 if gi == 0 else 0.28,
			"delay": float(gi) * 0.035,
			"elapsed": 0.0,
			"duration": 0.22,
		}
		_apply_beat_visual(entry, 0.0)
		_active_beats.append(entry)


func _trigger_portrait_fade_pulse(side: String, min_alpha: float, dur_sec: float) -> void:
	var s: String = _norm_side(side)
	_portrait_fade_pulses[s] = {
		"elapsed": 0.0,
		"duration": maxf(0.14, dur_sec),
		"min_alpha": clampf(min_alpha, 0.20, 0.95),
	}


func _step_portrait_fade_pulses(delta: float) -> void:
	if _portrait_fade_pulses.is_empty():
		return
	var done: Array[String] = []
	for s_k in _portrait_fade_pulses.keys():
		var s: String = str(s_k)
		var rec: Dictionary = _portrait_fade_pulses[s] as Dictionary
		var el: float = float(rec.get("elapsed", 0.0)) + delta
		var dur: float = maxf(0.12, float(rec.get("duration", 0.42)))
		rec["elapsed"] = el
		var pnode: Control = _anchor_control("portrait_a" if s == "A" else "portrait_b")
		if el >= dur:
			if pnode != null:
				pnode.modulate.a = 1.0
			done.append(s)
		elif pnode != null:
			var p: float = clampf(el / dur, 0.0, 1.0)
			var dip: float = sin(p * PI)
			pnode.modulate.a = lerpf(1.0, float(rec.get("min_alpha", 0.36)), dip)
	for ds in done:
		_portrait_fade_pulses.erase(ds)


func _clear_portrait_fade_pulses() -> void:
	for s_k in _portrait_fade_pulses.keys():
		var pnode: Control = _anchor_control("portrait_a" if str(s_k) == "A" else "portrait_b")
		if pnode != null:
			pnode.modulate.a = 1.0
	_portrait_fade_pulses.clear()


func _setup_back_rig_hosts() -> void:
	for side in ["A", "B"]:
		var key: String = "portrait_stage_a" if side == "A" else "portrait_stage_b"
		var stage_ctl: Control = _anchor_control(key)
		if stage_ctl == null:
			continue
		var host := Control.new()
		host.name = "BackRigHost_" + side
		host.set_anchors_preset(Control.PRESET_FULL_RECT)
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.clip_contents = false
		host.z_as_relative = true
		host.z_index = 1
		stage_ctl.add_child(host)
		stage_ctl.move_child(host, 0)
		_back_rig_hosts[side] = {"node": host, "on_portrait_stage": true}


func _back_rig_parent(side: String) -> Dictionary:
	var s: String = _norm_side(side)
	if _back_rig_hosts.has(s):
		var h: Control = (_back_rig_hosts[s] as Dictionary).get("node") as Control
		if is_instance_valid(h):
			return {"parent": h, "local_to_portrait": true, "z_index": 0}
	return {"parent": _anchor_control("vfx_stage"), "local_to_portrait": false, "z_index": 0}


func _rig_rect_in_parent(side: String, local_to_portrait: bool) -> Rect2:
	if local_to_portrait:
		var s: String = _norm_side(side)
		var p_ctrl: Control = _anchor_control("portrait_a" if s == "A" else "portrait_b")
		var ps_ctrl: Control = _anchor_control("portrait_stage_a" if s == "A" else "portrait_stage_b")
		var sz := Vector2(200.0, 250.0)
		if p_ctrl != null and p_ctrl.size.x > 1.0 and p_ctrl.size.y > 1.0:
			sz = p_ctrl.size
		elif ps_ctrl != null and ps_ctrl.size.x > 1.0 and ps_ctrl.size.y > 1.0:
			sz = ps_ctrl.size
		return Rect2(Vector2.ZERO, sz)
	return _portrait_local_rect(side)


func _make_xianxia_rig_rect(
	node_name: String,
	tex: Texture2D,
	tint: Color,
	tint_strength: float,
	rim_col: Color,
	rim_strength: float,
	burn_col: Color,
	z_idx: int = 0
) -> Dictionary:
	var tr := TextureRect.new()
	tr.name = node_name
	tr.texture = tex
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.z_index = z_idx
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_PROP_BURN
	mat.set_shader_parameter("dissolve", 0.0)
	mat.set_shader_parameter("opacity", 0.94)
	mat.set_shader_parameter("burn_dir", 0.0)
	mat.set_shader_parameter("seed", float(_next_seed() % 97) + 1.0)
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("tint_strength", clampf(tint_strength, 0.0, 0.85))
	mat.set_shader_parameter("rim_color", rim_col)
	mat.set_shader_parameter("rim_strength", clampf(rim_strength, 0.0, 2.0))
	mat.set_shader_parameter("burn_color", burn_col)
	tr.material = mat
	return {"node": tr, "mat": mat}


func _free_persistent_helpers() -> void:
	for side in _ward_nodes.keys():
		var wn: Dictionary = _ward_nodes[side] as Dictionary
		var layers_raw: Variant = wn.get("layers", [])
		if layers_raw is Array and not (layers_raw as Array).is_empty():
			for raw_l in layers_raw as Array:
				if raw_l is Dictionary:
					var raw_ln: Variant = (raw_l as Dictionary).get("node")
					if is_instance_valid(raw_ln):
						_detach_and_free(raw_ln as Node)
		else:
			var raw_wn: Variant = wn.get("node")
			if is_instance_valid(raw_wn):
				_detach_and_free(raw_wn as Node)
	_ward_nodes.clear()
	_clear_buff_qi_mists()
	if is_instance_valid(_ambient_canvas):
		_detach_and_free(_ambient_canvas)
	_ambient_canvas = null
	if is_instance_valid(_arena_weather_canvas):
		_detach_and_free(_arena_weather_canvas)
	_arena_weather_canvas = null
	_clear_pb_channel_seals()
	_clear_portrait_fade_pulses()
	for side_sa in _status_aura_nodes.keys():
		var arr_sa: Variant = _status_aura_nodes[side_sa]
		if arr_sa is Array:
			for raw_sa in arr_sa as Array:
				if is_instance_valid(raw_sa):
					_detach_and_free(raw_sa as Node)
	_status_aura_nodes.clear()
	_status_aura_keys = {"A": [], "B": []}
	_clear_defeat_vignettes()
	for side in _portrait_juice.keys():
		_detach_and_free(_portrait_juice[side].get("node"))
	_portrait_juice.clear()
	_clear_stance_nodes()
	_clear_persistent_effects()
	_clear_trib_vortex_halos()
	for side in _back_rig_hosts.keys():
		_detach_and_free((_back_rig_hosts[side] as Dictionary).get("node") as Node)
	_back_rig_hosts.clear()
	_clear_spotlight_dim()
	_clear_impact_flash()


static func _parse_theme_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	var s: String = str(raw).strip_edges()
	if s == "":
		return fallback
	return Color.from_string(s, fallback)


func _active_trib_boss_theme(side: String) -> Dictionary:
	var s: String = _norm_side(side, "")
	if s == "" or not _trib_boss_themes.has(s):
		return {}
	var d_v: Variant = _trib_boss_themes[s]
	if d_v is Dictionary and str((d_v as Dictionary).get("boss_id", "")).strip_edges() != "":
		return d_v as Dictionary
	return {}


func _clear_trib_vortex_halo(side: String) -> void:
	var s: String = _norm_side(side)
	if _trib_vortex_halos.has(s):
		var rec: Dictionary = _trib_vortex_halos[s] as Dictionary
		_detach_and_free(rec.get("node"))
		_trib_vortex_halos.erase(s)


func _clear_trib_vortex_halos() -> void:
	for side in _trib_vortex_halos.keys():
		var rec: Dictionary = _trib_vortex_halos[side] as Dictionary
		_detach_and_free(rec.get("node"))
	_trib_vortex_halos.clear()


func _mount_or_update_trib_vortex_halo(side: String, theme: Dictionary) -> void:
	var s: String = _norm_side(side)
	var bp: Dictionary = _back_rig_parent(s)
	var parent_ctl: Control = bp.get("parent") as Control
	if parent_ctl == null or not is_instance_valid(parent_ctl):
		return
	var local_to_portrait: bool = bool(bp.get("local_to_portrait", false))
	var rig_rect: Rect2 = _rig_rect_in_parent(s, local_to_portrait)
	var halo_side_px: float = clampf(maxf(rig_rect.size.x, 120.0) * 1.55, 160.0, 520.0)
	var halo_sz := Vector2(halo_side_px, halo_side_px)
	var center_pt: Vector2 = rig_rect.get_center()
	var phase: int = clampi(int(theme.get("phase", 1)), 1, 2)
	var pri_col: Color = theme.get("primary", Color("#8F5CE0")) as Color
	var core_col: Color = theme.get("core", Color("#EFE4FF")) as Color

	var tr: TextureRect = null
	var cur_angle: float = 0.0
	if _trib_vortex_halos.has(s):
		var existing: Dictionary = _trib_vortex_halos[s] as Dictionary
		cur_angle = float(existing.get("angle", 0.0))
		var nd: Variant = existing.get("node")
		if nd is TextureRect and is_instance_valid(nd as TextureRect):
			tr = nd as TextureRect
		else:
			_detach_and_free(nd)
			_trib_vortex_halos.erase(s)

	if tr == null:
		tr = TextureRect.new()
		tr.name = "TribSkyVortexHalo_" + s
		tr.texture = _load_prop_texture(TRIB_VORTEX_HALO_PATH)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.z_index = int(bp.get("z_index", 0))
		var cmat := CanvasItemMaterial.new()
		cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		tr.material = cmat
		parent_ctl.add_child(tr)

	var eff_scale: float = 1.14 if phase >= 2 else 1.0
	var eff_alpha: float = 0.86 if phase >= 2 else 0.48
	var tint: Color = pri_col.lerp(core_col, 0.45 if phase >= 2 else 0.25)
	tr.size = halo_sz
	tr.pivot_offset = halo_sz * 0.5
	tr.position = center_pt - halo_sz * 0.5
	tr.scale = Vector2(eff_scale, eff_scale)
	tr.rotation = cur_angle
	tr.modulate = Color(tint.r, tint.g, tint.b, eff_alpha)
	tr.visible = true

	_trib_vortex_halos[s] = {
		"node": tr,
		"local_to_portrait": local_to_portrait,
		"base_size": halo_sz,
		"angle": cur_angle,
		"phase": phase,
		"primary": pri_col,
		"core": core_col,
	}


func _step_trib_vortex_halos(delta: float) -> void:
	if _trib_vortex_halos.is_empty():
		return
	var reduced: bool = _effective_reduced_motion()
	for side in _trib_vortex_halos.keys():
		var rec: Dictionary = _trib_vortex_halos[side] as Dictionary
		var tr: TextureRect = rec.get("node") as TextureRect
		if not is_instance_valid(tr):
			continue
		var phase: int = int(rec.get("phase", 1))
		var local_to_portrait: bool = bool(rec.get("local_to_portrait", false))
		var rig_rect: Rect2 = _rig_rect_in_parent(str(side), local_to_portrait)
		var halo_side_px: float = clampf(maxf(rig_rect.size.x, 120.0) * 1.55, 160.0, 520.0)
		var halo_sz := Vector2(halo_side_px, halo_side_px)
		var center_pt: Vector2 = rig_rect.get_center()
		tr.size = halo_sz
		tr.pivot_offset = halo_sz * 0.5
		tr.position = center_pt - halo_sz * 0.5
		if not reduced:
			var rot_spd: float = (0.58 if phase >= 2 else 0.28) * (1.0 if str(side) == "B" else -1.0)
			var ang: float = fposmod(float(rec.get("angle", 0.0)) + delta * rot_spd, TAU)
			rec["angle"] = ang
			tr.rotation = ang
			var pulse_s: float = (1.14 + 0.035 * sin(_visual_clock_sec * 3.1)) if phase >= 2 else 1.0
			tr.scale = Vector2(pulse_s, pulse_s)
		else:
			var steady_s: float = 1.14 if phase >= 2 else 1.0
			tr.scale = Vector2(steady_s, steady_s)


func _spawn_trib_bolt_pillar(
	target_pt: Vector2,
	pri_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	opacity: float = 0.94,
	width_mult: float = 1.0
) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var rect: TextureRect = null
	var pillar_w: float = clampf(150.0 * width_mult, 96.0, 260.0)
	var pillar_h: float = maxf(240.0, target_pt.y + 88.0)
	var tint: Color = pri_col.lerp(core_col, 0.42)
	if stage != null:
		var tex: Texture2D = _load_prop_texture(TRIB_BOLT_PILLAR_PATH)
		if tex != null:
			rect = TextureRect.new()
			rect.name = "VfxTribBoltPillar"
			rect.texture = tex
			rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_SCALE
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.size = Vector2(pillar_w, pillar_h)
			rect.pivot_offset = Vector2(pillar_w * 0.5, 0.0)
			rect.position = Vector2(target_pt.x - pillar_w * 0.5, -24.0)
			rect.z_index = 4
			rect.visible = delay_sec <= 0.0001
			var cmat := CanvasItemMaterial.new()
			cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			rect.material = cmat
			rect.modulate = Color(tint.r, tint.g, tint.b, opacity)
			stage.add_child(rect)
	var entry: Dictionary = {
		"type": "trib_bolt_pillar",
		"node": rect,
		"tint": tint,
		"opacity": clampf(opacity, 0.0, 1.0),
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_trib_seal_burst(
	center_pt: Vector2,
	pri_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	size_px: float = 260.0
) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var sz_f: float = clampf(size_px, 140.0, 420.0)
	var rect: TextureRect = null
	var tint: Color = pri_col.lerp(core_col, 0.35)
	if stage != null:
		var tex: Texture2D = _load_prop_texture(TRIB_PHASE2_SEAL_PATH)
		if tex != null:
			rect = TextureRect.new()
			rect.name = "VfxTribPhase2SealBurst"
			rect.texture = tex
			rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.size = Vector2(sz_f, sz_f)
			rect.pivot_offset = Vector2(sz_f * 0.5, sz_f * 0.5)
			rect.position = center_pt - Vector2(sz_f * 0.5, sz_f * 0.5)
			rect.z_index = 4
			rect.visible = delay_sec <= 0.0001
			var cmat := CanvasItemMaterial.new()
			cmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			rect.material = cmat
			rect.modulate = Color(tint.r, tint.g, tint.b, 0.0)
			stage.add_child(rect)
	var entry: Dictionary = {
		"type": "trib_seal_burst",
		"node": rect,
		"tint": tint,
		"opacity": 0.96,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


func _spawn_trib_boss_flipbook(
	fb_path: String,
	anchor_side: String,
	center_pt: Vector2,
	pri_col: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	size_px: float
) -> Dictionary:
	var fb_cfg: Dictionary = {
		"path": fb_path,
		"cols": 4,
		"rows": 4,
		"duration_ms": dur_ms,
		"size_px": size_px,
		"max_size_px": 460.0,
		"additive": true,
		"keep_natural_color": false,
		"opacity": 0.96,
		"anchor_pos": center_pt,
		"node_name": "VfxTribBossFlipbook",
	}
	return _spawn_flipbook_beat(fb_cfg, anchor_side, 3, pri_col.lerp(core_col, 0.30).lerp(Color.WHITE, 0.35), delay_sec)


func _clear_buff_qi_mists() -> void:
	for side in _buff_mist_nodes.keys():
		var rec: Dictionary = _buff_mist_nodes[side] as Dictionary
		_detach_and_free(rec.get("node"))
	_buff_mist_nodes.clear()


func _ensure_buff_qi_mist(side: String) -> Dictionary:
	if _buff_mist_nodes.has(side):
		var existing: Dictionary = _buff_mist_nodes[side] as Dictionary
		if is_instance_valid(existing.get("node")) and is_instance_valid(existing.get("mat")):
			return existing
		_detach_and_free(existing.get("node"))
		_buff_mist_nodes.erase(side)
	var bp: Dictionary = _back_rig_parent(side)
	var parent_ctl: Control = bp.get("parent") as Control
	if parent_ctl == null or not is_instance_valid(parent_ctl):
		return {}
	var rect := ColorRect.new()
	rect.name = "BuffQiMist" + side
	rect.color = Color.WHITE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.z_index = 0
	rect.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_AURA_COLUMN
	mat.set_shader_parameter("mode", 5.0)
	mat.set_shader_parameter("progress", 1.0)
	mat.set_shader_parameter("intensity", 0.0)
	mat.set_shader_parameter("opacity", 0.0)
	mat.set_shader_parameter("time_s", 0.0)
	mat.set_shader_parameter("seed", 3.7 if side == "A" else 7.1)
	mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
	mat.set_shader_parameter("ink_color", _COLOR_INK_BG.lerp(_COLOR_BRASS, 0.28))
	mat.set_shader_parameter("mid_color", _COLOR_BRASS)
	mat.set_shader_parameter("core_color", _COLOR_IVORY)
	rect.material = mat
	parent_ctl.add_child(rect)
	parent_ctl.move_child(rect, 0)
	var rec := {
		"node": rect,
		"mat": mat,
		"local_to_portrait": bool(bp.get("local_to_portrait", true)),
	}
	_buff_mist_nodes[side] = rec
	_layout_buff_qi_mist(side)
	return rec


func _layout_buff_qi_mist(side: String) -> void:
	if not _buff_mist_nodes.has(side):
		return
	var rec: Dictionary = _buff_mist_nodes[side] as Dictionary
	var raw_node: Variant = rec.get("node")
	if not is_instance_valid(raw_node) or not (raw_node is ColorRect):
		return
	var rect: ColorRect = raw_node as ColorRect
	var base_r: Rect2 = _rig_rect_in_parent(side, bool(rec.get("local_to_portrait", true)))
	var mw: float = base_r.size.x * 1.75
	var mh: float = base_r.size.y * 1.65
	var c: Vector2 = base_r.get_center()
	var shift_up: float = base_r.size.y * 0.14
	rect.position = Vector2(c.x - mw * 0.5, c.y - mh * 0.5 - shift_up)
	rect.size = Vector2(mw, mh)
	rect.pivot_offset = Vector2(mw, mh) * 0.5


func _apply_buff_qi_mist_uniforms(side: String) -> void:
	if not _buff_mist_states.has(side):
		return
	var st: Dictionary = _buff_mist_states[side] as Dictionary
	var cur_op: float = float(st.get("cur_opacity", 0.0))
	var boost: float = float(st.get("ignite_boost", 0.0))
	var eff_op: float = clampf(cur_op + boost * 0.70, 0.0, 1.0)
	var show_mist: bool = (eff_op > 0.008 or bool(st.get("active", false))) and not _suppressed
	if not show_mist:
		if _buff_mist_nodes.has(side):
			var rec_hide: Dictionary = _buff_mist_nodes[side] as Dictionary
			var raw_h: Variant = rec_hide.get("node")
			if is_instance_valid(raw_h) and raw_h is CanvasItem:
				(raw_h as CanvasItem).visible = false
		return
	var rec: Dictionary = _ensure_buff_qi_mist(side)
	if rec.is_empty():
		return
	var raw_node: Variant = rec.get("node")
	var raw_mat: Variant = rec.get("mat")
	if not is_instance_valid(raw_node) or not is_instance_valid(raw_mat):
		return
	var rect: ColorRect = raw_node as ColorRect
	var mat: ShaderMaterial = raw_mat as ShaderMaterial
	rect.visible = true
	_layout_buff_qi_mist(side)
	var tint: Color = st.get("tint", _COLOR_BRASS) as Color
	var core_c: Color = st.get("core_col", _COLOR_IVORY) as Color
	var ink_c: Color = _COLOR_INK_BG.lerp(tint, 0.28)
	var eff_int: float = clampf(float(st.get("cur_intensity", 0.0)) + boost, 0.0, 1.5)
	mat.set_shader_parameter("mode", 5.0)
	mat.set_shader_parameter("progress", 1.0)
	mat.set_shader_parameter("intensity", eff_int)
	mat.set_shader_parameter("opacity", eff_op)
	mat.set_shader_parameter("time_s", float(st.get("time_s", 0.0)))
	mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
	mat.set_shader_parameter("ink_color", ink_c)
	mat.set_shader_parameter("mid_color", tint)
	mat.set_shader_parameter("core_color", core_c)


func _step_buff_qi_mists(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	for side in ["A", "B"]:
		if not _buff_mist_states.has(side):
			continue
		var st: Dictionary = _buff_mist_states[side] as Dictionary
		var target_op: float = float(st.get("target_opacity", 0.0))
		var target_int: float = float(st.get("target_intensity", 0.0))
		var cur_op: float = float(st.get("cur_opacity", 0.0))
		var cur_int: float = float(st.get("cur_intensity", 0.0))
		var boost: float = float(st.get("ignite_boost", 0.0))
		var dirty: bool = false

		var lerp_rate: float = clampf(delta * 5.2, 0.0, 1.0)
		if absf(cur_op - target_op) > 0.002:
			cur_op = lerpf(cur_op, target_op, lerp_rate)
			if absf(cur_op - target_op) <= 0.004:
				cur_op = target_op
			st["cur_opacity"] = cur_op
			dirty = true
		if absf(cur_int - target_int) > 0.002:
			cur_int = lerpf(cur_int, target_int, lerp_rate)
			if absf(cur_int - target_int) <= 0.004:
				cur_int = target_int
			st["cur_intensity"] = cur_int
			dirty = true
		if boost > 0.0:
			boost = maxf(0.0, boost - delta * 1.1)
			st["ignite_boost"] = boost
			dirty = true

		var visible_now: bool = (cur_op > 0.008 or boost > 0.008 or bool(st.get("active", false))) and not _suppressed
		if visible_now:
			if not reduced:
				st["time_s"] = float(st.get("time_s", 0.0)) + delta
				dirty = true
				# Tier 3 (6+ stacks or empowered): periodic gentle rising qi-sparks around portrait perimeter.
				var is_t3: bool = int(st.get("stack_count", 0)) >= 6 or bool(st.get("empowered", false))
				if is_t3 and bool(st.get("active", false)):
					var acc: float = float(st.get("spark_accum", 0.0)) + delta
					if acc >= 0.34:
						acc = 0.0
						_spawn_buff_mist_spark(side, st.get("tint", _COLOR_BRASS) as Color, st.get("core_col", _COLOR_IVORY) as Color)
					st["spark_accum"] = acc
		if dirty:
			_apply_buff_qi_mist_uniforms(side)


func _spawn_buff_mist_spark(side: String, tint: Color, core_col: Color) -> void:
	if _suppressed or _persistent_motes.size() >= 28:
		return
	var stage: Control = _anchor_control("vfx_stage")
	var tex: Texture2D = _load_prop_texture(PROP_TEX_STAR_SPARK)
	if stage == null or tex == null:
		return
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var seed_v: int = _next_seed()
	var on_right: bool = (_hash01(seed_v + 3) > 0.5)
	var sx: float = p_rect.end.x + 8.0 * _hash01(seed_v + 5) if on_right else p_rect.position.x - 8.0 * _hash01(seed_v + 5)
	var sy: float = p_rect.position.y + p_rect.size.y * (0.22 + 0.66 * _hash01(seed_v + 11))
	var px: float = (14.0 + 9.0 * _hash01(seed_v + 17)) * scale_r
	var sz := Vector2(px, px)
	var rig: Dictionary = _make_xianxia_rig_rect("BuffMistSpark_" + side, tex, tint, 0.32, core_col, 1.35, core_col, 0)
	var tr: TextureRect = rig["node"] as TextureRect
	tr.size = sz
	tr.pivot_offset = sz * 0.5
	tr.position = Vector2(sx, sy) - sz * 0.5
	stage.add_child(tr)
	_persistent_motes.append({
		"side": side,
		"kind": "buff_mist_spark",
		"node": tr,
		"mat": rig["mat"],
		"pos": Vector2(sx, sy),
		"vel": Vector2((_hash01(seed_v + 23) - 0.5) * 18.0, -(54.0 + 38.0 * _hash01(seed_v + 29))),
		"size": sz,
		"sway": 8.0,
		"phase": _hash01(seed_v + 31) * TAU,
		"spin": 1.6 if on_right else -1.6,
		"opacity": 0.90,
		"elapsed": 0.0,
		"duration": 0.85,
	})


func _setup_ambient_motes() -> void:
	var host: Control = _anchor_control("domain_backdrop")
	if host == null:
		return
	var canvas := _AmbientStageCanvas.new()
	canvas.name = "AmbientQiMotes"
	canvas.z_index = 0
	canvas.stage_size = _stage_size()
	canvas.reduced_motion = _effective_reduced_motion()
	canvas.init_pool()
	host.add_child(canvas)
	_ambient_canvas = canvas


func _update_ambient_motes(delta: float) -> void:
	if not is_instance_valid(_ambient_canvas):
		return
	_ambient_canvas.visible = not _suppressed
	if _suppressed:
		return
	_ambient_canvas.stage_size = _stage_size()
	_ambient_canvas.reduced_motion = _effective_reduced_motion()
	_ambient_canvas.step_pool(delta)


func _step_charge_anticipation(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	if reduced or _suppressed:
		return
	for side in ["A", "B"]:
		var ca: Dictionary = _charge_anticipation.get(side, {}) as Dictionary
		if not bool(ca.get("active", false)):
			continue
		var tier: int = int(ca.get("tier", 0))
		var ratio: float = float(ca.get("ratio", 0.0))
		var interval: float = 0.12 if tier >= 2 else 0.22
		var acc: float = float(ca.get("wisp_accum", 0.0)) + delta
		if acc >= interval:
			acc = 0.0
			var tint: Color = ca.get("tint", _COLOR_BRASS) as Color
			_spawn_charge_anticipation_wisp(side, tint, tier, clampf((ratio - 0.75) / 0.25, 0.0, 1.0))
		ca["wisp_accum"] = acc


func _spawn_charge_anticipation_wisp(side: String, tint: Color, tier: int, norm_r: float) -> void:
	if _persistent_motes.size() >= 28:
		return
	var stage: Control = _anchor_control("vfx_stage")
	var tex: Texture2D = _load_prop_texture(PROP_TEX_STAR_SPARK if tier >= 2 else PROP_TEX_RUNE_MOTE)
	if stage == null or tex == null:
		return
	var p_rect: Rect2 = _portrait_local_rect(side)
	var center: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var seed_v: int = _next_seed()
	var ang: float = _hash01(seed_v + 5) * TAU
	var rad: float = (96.0 + float(tier) * 18.0 + 26.0 * _hash01(seed_v + 11)) * scale_r
	var start_p: Vector2 = center + Vector2(cos(ang) * rad, sin(ang) * rad * 0.85)
	var px: float = (12.0 + float(tier) * 3.5 + 4.0 * norm_r) * scale_r
	var sz := Vector2(px, px)
	var core_c: Color = tint.lerp(_COLOR_IVORY, 0.72)
	var rig: Dictionary = _make_xianxia_rig_rect("ChargeWisp_" + side, tex, tint, 0.35, core_c, 1.25, core_c, 0)
	var tr: TextureRect = rig["node"] as TextureRect
	tr.size = sz
	tr.pivot_offset = sz * 0.5
	tr.position = start_p - sz * 0.5
	stage.add_child(tr)
	_persistent_motes.append({
		"side": side,
		"kind": "charge_wisp",
		"node": tr,
		"mat": rig["mat"],
		"pos": start_p,
		"vel": center - start_p,
		"spiral_center": center,
		"spiral_ang": ang,
		"spiral_rad": rad,
		"spiral_sweep": 1.65 if (seed_v % 2 == 0) else -1.65,
		"size": sz,
		"sway": 0.0,
		"phase": ang,
		"spin": 3.2,
		"opacity": clampf(0.56 + 0.36 * norm_r, 0.50, 0.94),
		"elapsed": 0.0,
		"duration": 0.44 if tier >= 2 else 0.52,
	})


func _mount_defeat_vignette(side: String) -> void:
	var s: String = _norm_side(side)
	if _defeat_vignettes.has(s):
		_detach_and_free(_defeat_vignettes[s])
		_defeat_vignettes.erase(s)
	var host: Control = _anchor_control("portrait_a" if s == "A" else "portrait_b")
	if host == null:
		return
	var vig := ColorRect.new()
	vig.name = "DefeatVignette_" + s
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vig.color = Color(0.06, 0.03, 0.025, 0.52)
	vig.z_index = 3
	host.add_child(vig)
	_defeat_vignettes[s] = vig


func _clear_defeat_vignettes() -> void:
	for s in _defeat_vignettes.keys():
		_detach_and_free(_defeat_vignettes[s])
	_defeat_vignettes.clear()


func _play_mid_stage_clash(pos: Vector2, col_a: Color, col_b: Color, is_tier3: bool = false) -> void:
	if _suppressed:
		return
	var reduced: bool = _effective_reduced_motion()
	var white_gold := Color("#FFF6D8")
	var shadow_c: Color = _COLOR_INK_BG
	# FP-67 / SJ-12: no additive clash flipbook or bloom flash under reduced motion (calm ink rings only).
	if not reduced:
		_spawn_flipbook_beat({
			"path": FLIPBOOK_IMP_CLASH,
			"cols": 4,
			"rows": 4,
			"duration_ms": 620 if is_tier3 else 500,
			"size_px": 370.0 if is_tier3 else 270.0,
			"max_size_px": maxf(320.0, _stage_size().y * 0.90),
			"behind_portrait": false,
			"keep_natural_color": not _colourblind,
			"anchor_pos": pos,
			"node_name": "VfxClashFlipbook",
			"opacity": 0.96 if is_tier3 else 0.88,
			"additive": true,
		}, "A", 3 if is_tier3 else 2, white_gold, 0.0, 0.0)
		_spawn_impact_bloom(pos, white_gold, _COLOR_IVORY, 220.0 if is_tier3 else 184.0, 0.0, _scale_beat_ms(280 if is_tier3 else 260), 0.94, 0.0, Vector2.ZERO, 6)
	_spawn_ink_ring(pos, pos, col_a, white_gold, 224.0 if is_tier3 else 168.0, 2.0, 0.068, 0.0, _scale_beat_ms(340 if is_tier3 else 320), 0.48 if reduced else 0.90)
	_spawn_ink_ring(pos, pos, col_b, white_gold, 260.0 if is_tier3 else 198.0, 1.0, 0.056, 0.03, _scale_beat_ms(380 if is_tier3 else 360), 0.42 if reduced else 0.82)
	if is_tier3:
		trigger_camera_focus(pos, 1.045, 0.28, 0.42)
	if not reduced:
		var sparks: Array[Dictionary] = []
		var seed_v: int = _next_seed()
		var sp_cnt: int = 18 if is_tier3 else 12
		for i in sp_cnt:
			var ang: float = (float(i) / float(sp_cnt)) * TAU + (_hash01(seed_v + i * 7) - 0.5) * 0.24
			var spd: float = (102.0 if is_tier3 else 82.0) + 78.0 * _hash01(seed_v + i * 11)
			var c_sp: Color = white_gold if i % 3 == 0 else (col_a if i % 2 == 0 else col_b)
			sparks.append({
				"pos": pos,
				"vel": Vector2(cos(ang), sin(ang)) * spd,
				"grav": 64.0,
				"size": (3.4 if is_tier3 else 3.0) + 2.2 * _hash01(seed_v + i * 17),
				"rot": ang,
				"spin": 4.2 if i % 2 == 0 else -4.2,
				"alpha": 0.96,
				"col": c_sp,
			})
		_spawn_mote_burst(sparks, "star", white_gold, _COLOR_IVORY, 0.0, _scale_beat_ms(340 if is_tier3 else 320), 0.95, "vfx_stage", shadow_c)
		if _speed < 3.5:
			_trigger_shake(4.2 if is_tier3 else 2.2, 0.24 if is_tier3 else 0.14)
	mid_stage_clash_triggered.emit(is_tier3)


func _get_ward_shell_texture() -> Texture2D:
	if _ward_shell_loaded:
		return _ward_shell_tex
	_ward_shell_loaded = true
	_ward_shell_tex = _load_prop_texture(WARD_SPIRIT_BARRIER_PATH)
	if _ward_shell_tex == null:
		_ward_shell_tex = _load_prop_texture(WARD_HEX_CLOUD_SHELL_PATH)
	return _ward_shell_tex


func _get_projectile_sprite_shader() -> Shader:
	if _projectile_shader_loaded:
		return _projectile_sprite_shader
	_projectile_shader_loaded = true
	if ResourceLoader.exists(PROJECTILE_SHADER_PATH):
		var loaded: Resource = ResourceLoader.load(PROJECTILE_SHADER_PATH)
		if loaded is Shader:
			_projectile_sprite_shader = loaded as Shader
	return _projectile_sprite_shader


func _resolve_projectile_sprite_path(
	sprite_key: String, element: String, archetype: String = "", art_id: String = ""
) -> String:
	var clean_k: String = sprite_key.strip_edges()
	if clean_k != "":
		if clean_k.begins_with("res://"):
			return clean_k
		if clean_k.ends_with(".webp"):
			return "res://assets/vfx/projectiles/" + clean_k
		return "res://assets/vfx/projectiles/%s.webp" % clean_k
	var arch_l: String = archetype.strip_edges().to_lower()
	var aid_l: String = art_id.strip_edges().to_lower()
	var raw_el: String = element.strip_edges().to_lower()
	if arch_l == "sword_rain_barrage":
		return "res://assets/vfx/projectiles/proj_sword_rain_volley.webp"
	if arch_l == "bell_shockwave_toll" or aid_l.contains("bell") or aid_l.contains("toll"):
		return "res://assets/vfx/projectiles/proj_jade_bell_wave.webp"
	if arch_l == "soul_lantern_drain" or aid_l.contains("lantern") or aid_l.contains("ghost"):
		return "res://assets/vfx/projectiles/proj_ghost_lantern_orb.webp"
	if arch_l == "eclipse_shadow_tear" or aid_l.contains("void") or aid_l.contains("rift"):
		return "res://assets/vfx/projectiles/proj_void_rift_crescent.webp"
	if arch_l == "calligraphy_talisman_stamp" or aid_l.begins_with("tal:") or aid_l.contains("talisman"):
		return "res://assets/vfx/projectiles/proj_golden_talisman_fan.webp"
	if raw_el in ["thunder", "lightning", "loi"] and (arch_l == "lightning_pillar" or aid_l.contains("hammer")):
		return "res://assets/vfx/projectiles/proj_thunder_hammer.webp"
	if aid_l.contains("lotus") or aid_l.contains("petal") or aid_l.contains("blossom"):
		return "res://assets/vfx/projectiles/proj_lotus_petal_barrage.webp"
	if raw_el == "blood" or aid_l.contains("blood") or aid_l.contains("fang"):
		return "res://assets/vfx/projectiles/proj_blood_dragon_fang.webp"
	if _ELEMENT_PROJECTILE_SPRITES.has(raw_el):
		return "res://assets/vfx/projectiles/%s.webp" % str(_ELEMENT_PROJECTILE_SPRITES[raw_el])
	var norm_el: String = _normalize_element_slug(raw_el)
	if _ELEMENT_PROJECTILE_SPRITES.has(norm_el):
		return "res://assets/vfx/projectiles/%s.webp" % str(_ELEMENT_PROJECTILE_SPRITES[norm_el])
	return "res://assets/vfx/projectiles/proj_golden_palm.webp"


func _resolve_impact_flipbook_fallback(
	art_id: String, element: String, archetype: String, authored_path: String
) -> String:
	var clean_auth: String = authored_path.strip_edges()
	if clean_auth != "":
		return clean_auth
	var aid_l: String = art_id.strip_edges().to_lower()
	var el_l: String = element.strip_edges().to_lower()
	var arch_l: String = archetype.strip_edges().to_lower()
	if aid_l.begins_with("tal:") or aid_l.contains("talisman") or aid_l.contains("phu_bao") or arch_l == "calligraphy_talisman_stamp":
		return FLIPBOOK_IMP_TALISMAN
	if (
		arch_l == "insect_swarm_cloud"
		or aid_l.contains("poison")
		or aid_l.contains("blight")
		or aid_l.contains("venom")
		or aid_l.contains("canker")
		or aid_l.contains("toxic")
		or aid_l.contains("doc_sat")
	):
		return FLIPBOOK_IMP_POISON
	if (
		el_l in ["phys", "physical"]
		and (
			arch_l in ["palm_imprint_slam", "triple_flurry"]
			or aid_l.contains("body")
			or aid_l.contains("fist")
			or aid_l.contains("palm")
			or aid_l.contains("martial")
			or aid_l.contains("kick")
		)
	):
		return FLIPBOOK_IMP_MARTIAL
	return ""


func _load_projectile_texture(path: String) -> Texture2D:
	var clean: String = path.strip_edges()
	if clean == "":
		return null
	if _projectile_tex_cache.has(clean):
		return _projectile_tex_cache[clean] as Texture2D
	var tex: Texture2D = _load_prop_texture(clean)
	if tex != null:
		_projectile_tex_cache[clean] = tex
	return tex


func _free_stance_entry(rec: Dictionary) -> void:
	_detach_and_free(rec.get("bed_node") as Node)
	_detach_and_free(rec.get("corner_l") as Node)
	_detach_and_free(rec.get("corner_r") as Node)


func _clear_stance_nodes() -> void:
	for side in _stance_nodes.keys():
		_free_stance_entry(_stance_nodes[side] as Dictionary)
	_stance_nodes.clear()


func _stance_bed_tint(element: String, base_tint: Color) -> Color:
	if _colourblind:
		return base_tint
	var el: String = element.strip_edges().to_lower()
	if el in ["fire", "hoa"]:
		return base_tint.lerp(Color("#D87A3A"), 0.32)
	if el in ["wood", "moc"]:
		return base_tint.lerp(Color("#7CB47E"), 0.30)
	if el in ["ice", "cold", "bang"]:
		return base_tint.lerp(Color("#C2DCE6"), 0.38)
	if el in ["water", "thuy"]:
		return base_tint.lerp(Color("#699CD4"), 0.32)
	if el in ["earth", "tho", "metal", "kim"]:
		return base_tint.lerp(_COLOR_BRASS, 0.42)
	return base_tint.lerp(_COLOR_BRASS, 0.28)


func _apply_stance_bed_colors(rec: Dictionary, tint: Color, core_col: Color) -> void:
	var ink_c: Color = _COLOR_INK_BG.lerp(tint, 0.26)
	var bmat: ShaderMaterial = rec.get("bed_mat") as ShaderMaterial
	if is_instance_valid(bmat):
		bmat.set_shader_parameter("ink_color", ink_c)
		bmat.set_shader_parameter("mid_color", tint)
		bmat.set_shader_parameter("core_color", core_col)
	var burn_c: Color = core_col.lerp(_COLOR_BRASS_INNER, 0.40)
	for mk in ["corner_l_mat", "corner_r_mat"]:
		var cmat: ShaderMaterial = rec.get(mk) as ShaderMaterial
		if is_instance_valid(cmat):
			cmat.set_shader_parameter("tint_color", tint)
			cmat.set_shader_parameter("rim_color", core_col)
			cmat.set_shader_parameter("burn_color", burn_c)


func _layout_stance_rig(side: String, rec: Dictionary) -> void:
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var reduced: bool = _effective_reduced_motion()
	var el: float = clampf(float(rec.get("fade_elapsed", 0.0)), 0.0, 0.34)
	var intro_u: float = 1.0 if reduced else _ease_out_cubic(clampf(el / 0.32, 0.0, 1.0))
	var phase: float = float(rec.get("pulse_phase", 0.0))
	var breath: float = 0.94 if reduced else (0.92 + 0.08 * sin(phase * 2.1))

	# Dedicated bottom-edge Elemental Stance Ground Bed anchored along the portrait bottom sill (upper ~75% & face 100% clear!).
	var bed_nd: TextureRect = rec.get("bed_node") as TextureRect
	var bed_mat: ShaderMaterial = rec.get("bed_mat") as ShaderMaterial
	var bed_cy: float = p_rect.end.y - 26.0 * scale_r
	if is_instance_valid(bed_nd):
		var bed_sz := Vector2(p_rect.size.x + 44.0 * scale_r, 82.0 * scale_r)
		bed_nd.size = bed_sz
		bed_nd.pivot_offset = bed_sz * 0.5
		bed_nd.position = Vector2(p_rect.get_center().x, bed_cy) - bed_sz * 0.5
		bed_nd.rotation = 0.0
		bed_nd.scale = Vector2(lerpf(0.84, 1.0, intro_u), 1.0)
	if is_instance_valid(bed_mat):
		bed_mat.set_shader_parameter("progress", lerpf(0.32, 1.0, intro_u))
		bed_mat.set_shader_parameter("opacity", lerpf(0.50, 0.96, intro_u) * breath)
		bed_mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)

	# Crisp bottom-left & bottom-right frame-corner school emblems (36x36 px with luminous rim) hugging outer corners.
	var c_sz := Vector2(36.0, 36.0) * scale_r
	var c_scl: float = lerpf(0.60, 1.0, intro_u) * (1.0 if reduced else (0.95 + 0.07 * sin(phase * 2.4)))
	var c_diss: float = 0.0 if reduced else lerpf(0.45, 0.0, intro_u)
	var c_rim: float = 1.18 if reduced else (1.16 + 0.28 * sin(phase * 2.6))
	var corner_specs: Array = [
		["corner_l", "corner_l_mat", Vector2(p_rect.position.x + 4.0 * scale_r, p_rect.end.y - 12.0 * scale_r), -0.18],
		["corner_r", "corner_r_mat", Vector2(p_rect.end.x - 4.0 * scale_r, p_rect.end.y - 12.0 * scale_r), 0.18],
	]
	for cs in corner_specs:
		var cnd: TextureRect = rec.get(str(cs[0])) as TextureRect
		var cmat: ShaderMaterial = rec.get(str(cs[1])) as ShaderMaterial
		var cpos: Vector2 = cs[2] as Vector2
		var crot: float = float(cs[3])
		if is_instance_valid(cnd):
			cnd.size = c_sz
			cnd.pivot_offset = c_sz * 0.5
			cnd.position = cpos - c_sz * 0.5
			cnd.rotation = crot if reduced else (crot + sin(phase * 1.8) * 0.08)
			cnd.scale = Vector2(c_scl, c_scl)
		if is_instance_valid(cmat):
			cmat.set_shader_parameter("dissolve", c_diss)
			cmat.set_shader_parameter("opacity", lerpf(0.55, 0.96, intro_u))
			cmat.set_shader_parameter("rim_strength", c_rim)


func _refresh_stance_colors(side: String) -> void:
	if not _stance_nodes.has(side):
		return
	var rec: Dictionary = _stance_nodes[side]
	var elem: String = str(rec.get("element", ""))
	var raw_tint: Color = rec.get("tint", Color.WHITE) as Color
	var raw_core: Color = rec.get("core_col", Color.WHITE) as Color
	var base_tint: Color = palette_color_for(elem) if (_colourblind and elem != "") else raw_tint
	if base_tint == Color.WHITE:
		base_tint = palette_color_for(elem) if elem != "" else _COLOR_BRASS
	var eff_tint: Color = _stance_bed_tint(elem, base_tint)
	var eff_core: Color = base_tint.lerp(_COLOR_IVORY, 0.74) if (_colourblind or raw_core == Color.WHITE) else raw_core
	_apply_stance_bed_colors(rec, eff_tint, eff_core)


func _step_stances(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	var emit_interval: float = 0.48 if reduced else 0.30
	for side_key in _stance_nodes.keys():
		var side: String = str(side_key)
		var rec: Dictionary = _stance_nodes[side]
		if not bool(rec.get("active", false)):
			continue
		rec["fade_elapsed"] = minf(0.34, float(rec.get("fade_elapsed", 0.0)) + delta)
		rec["pulse_phase"] = float(rec.get("pulse_phase", 0.0)) + delta
		_layout_stance_rig(side, rec)
		if _suppressed:
			continue
		if not _persistent_effects.has(side):
			_persistent_effects[side] = _make_empty_persistent_state()
		var st: Dictionary = _persistent_effects[side] as Dictionary
		var cur_a: float = float(rec.get("emit_accum", 0.0)) + delta
		var spawns: int = 0
		while cur_a >= emit_interval and spawns < 2:
			cur_a -= emit_interval
			spawns += 1
			_spawn_persistent_mote(side, "stance", 0.85, st)
		rec["emit_accum"] = fmod(cur_a, emit_interval)


# ---------------------------------------------------------------------------
# Internal: 5 Iconic Painted Xianxia Support/Buff/Heal/Curse/Cleanse Rigs
# ---------------------------------------------------------------------------

func _spawn_sword_intent_fan_burst(
	side: String,
	tint: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int,
	count: int = 5
) -> void:
	var host_info: Dictionary = _back_rig_parent(side)
	var parent_ctl: Control = host_info["parent"] as Control
	var local_to_p: bool = bool(host_info["local_to_portrait"])
	var z_idx: int = int(host_info["z_index"])
	var p_rect: Rect2 = _rig_rect_in_parent(side, local_to_p)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var shoulder_anchor := Vector2(p_rect.get_center().x, p_rect.position.y + p_rect.size.y * 0.14)
	var angles_deg: PackedFloat32Array = PackedFloat32Array([-26.0, 0.0, 26.0])
	if count > 3:
		angles_deg = PackedFloat32Array([-52.0, -26.0, 0.0, 26.0, 52.0])
	var sword_sz := Vector2(110.0, 110.0) * scale_r
	var stagger_sec: float = float(_scale_delay_ms(45)) / 1000.0
	var eff_tint: Color = tint if _colourblind else tint.lerp(_COLOR_BRASS_INNER, 0.30)

	for i in angles_deg.size():
		var ang_rad: float = deg_to_rad(angles_deg[i])
		var dir_v := Vector2(sin(ang_rad), -cos(ang_rad))
		var dist_px: float = (100.0 if absf(angles_deg[i]) < 1.0 else (96.0 if absf(angles_deg[i]) < 35.0 else 112.0)) * scale_r
		var end_pt: Vector2 = shoulder_anchor + dir_v * dist_px
		var start_pt: Vector2 = shoulder_anchor + dir_v * (dist_px * 0.42) + Vector2(0.0, 28.0 * scale_r)
		var ripple_idx: int = absi(i - (angles_deg.size() / 2))
		_spawn_painted_prop({
			"node_name": "SwordIntentFanBurst_%s_%d" % [side, i],
			"tag": "sword_fan_%s_%d" % [side, i],
			"host": parent_ctl,
			"tex_path": RIG_TEX_SWORD_INTENT,
			"mode": "sword_fan_burst",
			"start_pos": start_pt,
			"end_pos": end_pt,
			"fan_angle": ang_rad,
			"phase": float(i) * 0.85,
			"size": sword_sz,
			"tint": eff_tint,
			"tint_strength": 0.30,
			"rim_color": core_col,
			"rim_strength": 1.15,
			"burn_color": _COLOR_BRASS_INNER,
			"burn_dir": 0.0,
			"delay": delay_sec + float(ripple_idx) * stagger_sec,
			"dur_ms": dur_ms,
			"opacity": 0.96,
			"z_index": z_idx,
		})


func _spawn_cleanse_temple_bell_rig(
	side: String,
	tint: Color,
	core_col: Color,
	dur_ms: int,
	tier: int = 0
) -> int:
	var reduced: bool = _effective_reduced_motion()
	var p_rect: Rect2 = _portrait_local_rect(side)
	var c_pt: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var clean_gold: Color = tint if _colourblind else _COLOR_BRASS_INNER
	var clean_jade: Color = tint if _colourblind else Color("#B8E6D4")
	var clean_core: Color = core_col.lerp(_COLOR_IVORY, 0.72)
	var raw_bell_px: float = 96.0 * scale_r
	var max_fit_px: float = maxf(46.0, (p_rect.position.y - 6.0) * 1.35)
	var bell_px: float = minf(raw_bell_px, max_fit_px)
	var bell_sz := Vector2(bell_px, bell_px)
	# Hang cleanly ABOVE the top brass border of the portrait (clamped inside Duel Scroll top margin >= 6 px, 0% face overlap!).
	# Note: pivot_frac.y == 0.14 (top crown loop), so pos.y = bell_top + 0.14 * bell_px puts rect.position.y == bell_top.
	var desired_cy: float = p_rect.position.y - 48.0 * scale_r
	var min_cy: float = 6.0 + bell_px * 0.5
	var bell_cy: float = maxf(min_cy, desired_cy)
	var bell_top: float = bell_cy - bell_px * 0.5
	var crown_pt := Vector2(c_pt.x, bell_top + bell_px * 0.14)
	var rim_wave_pt := Vector2(c_pt.x, bell_cy)

	# 1. Antique Golden Temple Bell (`Kim Chung`) hung at upper rim with top-crown-loop pivot & damped pendulum swing!
	_spawn_painted_prop({
		"node_name": "GoldenTempleBell_" + side,
		"tag": "golden_temple_bell_" + side,
		"tex_path": RIG_TEX_TEMPLE_BELL,
		"mode": "temple_bell_toll",
		"pos": crown_pt,
		"pivot_frac": Vector2(0.5, 0.14),
		"size": bell_sz,
		"tint": clean_gold,
		"tint_strength": 0.30 if not _colourblind else 0.44,
		"rim_color": clean_core,
		"rim_strength": 0.92,
		"burn_color": _COLOR_BRASS_INNER,
		"burn_dir": 0.0,
		"delay": 0.0,
		"dur_ms": dur_ms,
		"opacity": 0.98,
		"z_index": 1,
	})

	# 2. Two crisp expanding antique-gold calligraphic shockwave rings radiating outward from the tolling bell!
	var ring1_ms: int = _scale_beat_ms(560 + tier * 60)
	var ring2_ms: int = _scale_beat_ms(500 + tier * 60)
	_spawn_ink_ring(
		rim_wave_pt,
		c_pt,
		clean_gold,
		clean_core,
		(238.0 + float(tier) * 20.0) * scale_r,
		2.0,
		0.064,
		0.05,
		ring1_ms,
		0.58 if reduced else 0.94
	)
	_spawn_ink_ring(
		rim_wave_pt,
		c_pt,
		clean_jade.lerp(clean_gold, 0.55),
		clean_core,
		(286.0 + float(tier) * 18.0) * scale_r,
		3.0,
		0.054,
		float(_scale_delay_ms(125)) / 1000.0,
		ring2_ms,
		0.50 if reduced else 0.86
	)

	# 3. Visibly shatter any currently latched Black-Iron Spirit Chains & Cinnabar Hex Seal Lock on this portrait!
	var shattered: int = _shatter_latched_chains_if_any(side)

	# 4. Blast dark impurity curse smoke & dark soul wisps violently outward + ascending golden purifying sparks!
	var prop_ms: int = _scale_beat_ms(660 + tier * 70)
	var imp_mist_cnt: int = clampi(8 + tier * 2, 8, 12)
	var imp_wisp_cnt: int = clampi(6 + tier, 6, 8)
	var spk_cnt: int = 10 + tier * 2
	_spawn_prop_radial_burst(PROP_TEX_MIST_PUFF, "cleanse_smoke", imp_mist_cnt, c_pt, Vector2(0.0, -0.18), Color("#241824"), Color("#684E68"), 0.04, prop_ms, 1.24, 0.80, 30.0, 48.0)
	_spawn_prop_radial_burst(PROP_TEX_SOUL_WISP, "cleanse_dark_wisp", imp_wisp_cnt, c_pt, Vector2(0.0, -0.14), Color("#362040"), Color("#865EA0"), 0.06, prop_ms, 1.22, 0.74, 22.0, 34.0)
	_spawn_rising_portrait_props(side, PROP_TEX_STAR_SPARK, "cleanse_light", spk_cnt, clean_gold, clean_core, 0.05, prop_ms, 16.0, 28.0, 0.96)
	_spawn_mist_particles(
		c_pt,
		10 + tier * 2,
		0.56,
		0.04,
		Color("#332332"),
		Color("#1B121B"),
		Vector2(0.0, -0.30),
		180.0,
		56.0,
		124.0,
		Vector2(0.0, -18.0),
		0.28,
		0.58,
		30.0,
		0.84
	)
	return 4 + shattered + imp_mist_cnt + imp_wisp_cnt + spk_cnt


func _spawn_transient_chain_slam(
	side: String,
	tint: Color,
	core_col: Color,
	delay_sec: float,
	dur_ms: int
) -> void:
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var anchor_pt := Vector2(p_rect.get_center().x, p_rect.position.y + p_rect.size.y * 0.74)
	var chain_w: float = p_rect.size.x + 32.0 * scale_r
	var chain_sz := Vector2(chain_w, chain_w * 0.25)
	var seal_sz := Vector2(68.0, 68.0) * scale_r
	var chain_tint: Color = tint if _colourblind else Color("#A8382B")
	var spark_col: Color = _COLOR_BRASS_INNER if not _colourblind else core_col

	for ci in 2:
		var ang: float = deg_to_rad(18.0 if ci == 0 else -18.0)
		_spawn_painted_prop({
			"node_name": "IronChainTransient_%s_%d" % [side, ci],
			"tag": "iron_chain_slam_%d" % ci,
			"tex_path": RIG_TEX_IRON_CHAIN,
			"mode": "chain_slam_transient",
			"pos": anchor_pt,
			"rot0": ang,
			"size": chain_sz,
			"tint": chain_tint,
			"tint_strength": 0.28,
			"rim_color": spark_col,
			"rim_strength": 0.76,
			"burn_color": chain_tint,
			"burn_dir": 0.0,
			"delay": delay_sec,
			"dur_ms": dur_ms,
			"opacity": 0.96,
			"z_index": 1,
		})
	_spawn_painted_prop({
		"node_name": "CurseSealLockTransient_" + side,
		"tag": "curse_seal_slam_" + side,
		"tex_path": RIG_TEX_CURSE_SEAL,
		"mode": "chain_slam_transient",
		"pos": anchor_pt,
		"rot0": 0.0,
		"size": seal_sz,
		"tint": chain_tint,
		"tint_strength": 0.30,
		"rim_color": Color("#FF6B4A") if not _colourblind else core_col,
		"rim_strength": 0.95,
		"burn_color": chain_tint,
		"burn_dir": 0.0,
		"delay": delay_sec + 0.03,
		"dur_ms": dur_ms,
		"opacity": 0.98,
		"z_index": 1,
	})
	# Crisp metallic edge sparks where the iron chains clamp onto the left & right brass edges!
	var edge_l := Vector2(p_rect.position.x - 4.0, anchor_pt.y)
	var edge_r := Vector2(p_rect.end.x + 4.0, anchor_pt.y)
	_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "chain_clamp_l", 3, edge_l, Vector2(-1.0, -0.3), spark_col, _COLOR_IVORY, delay_sec, _scale_beat_ms(260), 0.85, 0.30, 14.0, 22.0)
	_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "chain_clamp_r", 3, edge_r, Vector2(1.0, -0.3), spark_col, _COLOR_IVORY, delay_sec, _scale_beat_ms(260), 0.85, 0.30, 14.0, 22.0)


func _spawn_support_rig_assembly(
	rig_key: String,
	side: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	delay_sec: float,
	dur_ms: int,
	tier: int = 0,
	prop_path: String = ""
) -> int:
	var key: String = rig_key.strip_edges().to_lower()
	var s: String = _norm_side(side)
	var p_rect: Rect2 = _portrait_local_rect(s)
	var c_pt: Vector2 = p_rect.get_center()
	var stage_sz: Vector2 = _stage_size()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var inner_sign: float = 1.0 if s == "A" else -1.0
	var reduced: bool = _effective_reduced_motion()
	var eff_dur: int = maxi(MIN_BEAT_MS, dur_ms)

	# Helper to clamp top-rim crests cleanly ABOVE portrait top brass rim (0% face overlap & inside Duel Scroll >= 6 px).
	var top_crest_pos := func(h_px: float, x_off: float = 0.0) -> Vector2:
		var desired_cy: float = p_rect.position.y - h_px * 0.44
		var min_cy: float = 6.0 + h_px * 0.5
		return Vector2(clampf(c_pt.x + x_off, 16.0, maxf(24.0, stage_sz.x - 16.0)), maxf(min_cy, desired_cy))

	match key:
		"sword_fan", "sword_intent_blade", "":
			_spawn_sword_intent_fan_burst(s, tint, core_col, delay_sec, eff_dur, 5)
			_pulse_sword_fan_flare(s)
			return 5

		"furnace_crest", "bronze_furnace_crest":
			var f_sz: float = minf(88.0 * scale_r, maxf(46.0, (p_rect.position.y - 6.0) * 1.45))
			var f_pos: Vector2 = top_crest_pos.call(f_sz)
			_spawn_painted_prop({
				"node_name": "SupportRig_bronze_furnace_crest_" + s,
				"tag": "rig_bronze_furnace_" + s,
				"tex_path": RIG_TEX_BRONZE_FURNACE,
				"mode": "support_rig_crest",
				"pos": f_pos,
				"size": Vector2(f_sz, f_sz),
				"tint": tint.lerp(_COLOR_BRASS_INNER, 0.25) if not _colourblind else tint,
				"tint_strength": 0.28,
				"rim_color": core_col,
				"rim_strength": 1.05,
				"burn_color": _COLOR_BRASS_INNER,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.96,
				"z_index": 1,
			})
			var emb_p: String = prop_path if prop_path != "" else PROP_TEX_EMBER_SPARK
			var n_emb: int = _spawn_rising_portrait_props(s, emb_p, "rig_furnace_emb", 6 + tier, tint, core_col, delay_sec + 0.04, eff_dur, 14.0, 24.0, 0.92)
			return 1 + n_emb

		"jade_vine", "jade_vine_crest":
			var v_sz := Vector2(74.0, 74.0) * scale_r
			var y_flank: float = p_rect.position.y + p_rect.size.y * 0.62
			var lx: float = maxf(v_sz.x * 0.42, p_rect.position.x - 10.0 * scale_r)
			var rx: float = minf(maxf(v_sz.x, stage_sz.x - v_sz.x * 0.42), p_rect.end.x + 10.0 * scale_r)
			for vi in 2:
				var is_l: bool = vi == 0
				_spawn_painted_prop({
					"node_name": "SupportRig_jade_vine_crest_%s_%s" % [s, "L" if is_l else "R"],
					"tag": "rig_jade_vine_%s_%d" % [s, vi],
					"tex_path": RIG_TEX_JADE_VINE,
					"mode": "support_rig_flank",
					"pos": Vector2(lx if is_l else rx, y_flank),
					"flank_sign": -1.0 if is_l else 1.0,
					"rot0": deg_to_rad(-12.0 if is_l else 12.0),
					"size": v_sz,
					"tint": tint,
					"tint_strength": 0.30,
					"rim_color": core_col,
					"rim_strength": 0.95,
					"burn_color": core_col,
					"burn_dir": 0.0,
					"delay": delay_sec + float(vi) * 0.03,
					"dur_ms": eff_dur,
					"opacity": 0.95,
					"z_index": 1,
				})
			return 2

		"spirit_lantern", "spirit_lantern_rig":
			var l_sz := Vector2(78.0, 78.0) * scale_r
			var sh_x: float = clampf(
				(p_rect.end.x + 28.0 * scale_r) if inner_sign > 0.0 else (p_rect.position.x - 28.0 * scale_r),
				l_sz.x * 0.5 + 4.0,
				maxf(l_sz.x, stage_sz.x - l_sz.x * 0.5 - 4.0)
			)
			var sh_y: float = maxf(6.0 + l_sz.y * 0.18, p_rect.position.y + 12.0 * scale_r)
			_spawn_painted_prop({
				"node_name": "SupportRig_spirit_lantern_rig_" + s,
				"tag": "rig_spirit_lantern_" + s,
				"tex_path": RIG_TEX_SPIRIT_LANTERN,
				"mode": "support_rig_sway",
				"pos": Vector2(sh_x, sh_y),
				"pivot_frac": Vector2(0.5, 0.16),
				"size": l_sz,
				"tint": tint,
				"tint_strength": 0.30,
				"rim_color": core_col,
				"rim_strength": 1.08,
				"burn_color": core_col,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.96,
				"z_index": 1,
			})
			return 1

		"talisman_fan", "talisman_fan_rig":
			var tf_sz: float = minf(88.0 * scale_r, maxf(48.0, (p_rect.position.y - 6.0) * 1.45))
			var tf_pos: Vector2 = top_crest_pos.call(tf_sz, inner_sign * 22.0 * scale_r)
			_spawn_painted_prop({
				"node_name": "SupportRig_talisman_fan_rig_" + s,
				"tag": "rig_talisman_fan_" + s,
				"tex_path": RIG_TEX_TALISMAN_FAN,
				"mode": "support_rig_crest",
				"pos": tf_pos,
				"rot0": deg_to_rad(8.0 * inner_sign),
				"size": Vector2(tf_sz, tf_sz),
				"tint": tint,
				"tint_strength": 0.28,
				"rim_color": core_col,
				"rim_strength": 1.05,
				"burn_color": _COLOR_BRASS_INNER,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.96,
				"z_index": 1,
			})
			return 1

		"frost_crown", "frost_crown_rig":
			var fc_sz: float = minf(92.0 * scale_r, maxf(48.0, (p_rect.position.y - 6.0) * 1.45))
			var fc_pos: Vector2 = top_crest_pos.call(fc_sz)
			_spawn_painted_prop({
				"node_name": "SupportRig_frost_crown_rig_" + s,
				"tag": "rig_frost_crown_" + s,
				"tex_path": RIG_TEX_FROST_CROWN,
				"mode": "support_rig_crest",
				"pos": fc_pos,
				"size": Vector2(fc_sz, fc_sz),
				"tint": tint,
				"tint_strength": 0.30,
				"rim_color": core_col,
				"rim_strength": 1.12,
				"burn_color": core_col,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.97,
				"z_index": 1,
			})
			return 1

		"crane_gale", "crane_gale_ribbon":
			var cg_sz := Vector2(86.0, 86.0) * scale_r
			var cg_x: float = clampf(
				(p_rect.end.x + 26.0 * scale_r) if inner_sign > 0.0 else (p_rect.position.x - 26.0 * scale_r),
				cg_sz.x * 0.5 + 4.0,
				maxf(cg_sz.x, stage_sz.x - cg_sz.x * 0.5 - 4.0)
			)
			_spawn_painted_prop({
				"node_name": "SupportRig_crane_gale_ribbon_" + s,
				"tag": "rig_crane_gale_" + s,
				"tex_path": RIG_TEX_CRANE_GALE,
				"mode": "support_rig_flank",
				"pos": Vector2(cg_x, p_rect.position.y + p_rect.size.y * 0.44),
				"flank_sign": inner_sign,
				"rot0": deg_to_rad(-10.0 * inner_sign),
				"size": cg_sz,
				"tint": tint,
				"tint_strength": 0.28,
				"rim_color": core_col,
				"rim_strength": 1.02,
				"burn_color": core_col,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.95,
				"z_index": 1,
			})
			return 1

		"phoenix_plume", "phoenix_plume_crest":
			var pp_sz: float = minf(92.0 * scale_r, maxf(48.0, (p_rect.position.y - 6.0) * 1.45))
			var pp_pos: Vector2 = top_crest_pos.call(pp_sz)
			_spawn_painted_prop({
				"node_name": "SupportRig_phoenix_plume_crest_" + s,
				"tag": "rig_phoenix_plume_" + s,
				"tex_path": RIG_TEX_PHOENIX_PLUME,
				"mode": "support_rig_crest",
				"pos": pp_pos,
				"size": Vector2(pp_sz, pp_sz),
				"tint": tint,
				"tint_strength": 0.26,
				"rim_color": core_col,
				"rim_strength": 1.15,
				"burn_color": _COLOR_BRASS_INNER,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.97,
				"z_index": 1,
			})
			return 1

		"stone_stele", "stone_stele_pillar":
			var st_sz := Vector2(48.0, 96.0) * scale_r
			var st_y: float = p_rect.end.y - st_sz.y * 0.48
			var st_lx: float = maxf(st_sz.x * 0.5 + 4.0, p_rect.position.x - 18.0 * scale_r)
			var st_rx: float = minf(maxf(st_sz.x, stage_sz.x - st_sz.x * 0.5 - 4.0), p_rect.end.x + 18.0 * scale_r)
			for si in 2:
				var is_l: bool = si == 0
				_spawn_painted_prop({
					"node_name": "SupportRig_stone_stele_pillar_%s_%s" % [s, "L" if is_l else "R"],
					"tag": "rig_stone_stele_%s_%d" % [s, si],
					"tex_path": RIG_TEX_STONE_STELE,
					"mode": "support_rig_pillar",
					"pos": Vector2(st_lx if is_l else st_rx, st_y),
					"rise_px": 26.0 * scale_r,
					"size": st_sz,
					"tint": tint,
					"tint_strength": 0.30,
					"rim_color": core_col,
					"rim_strength": 0.94,
					"burn_color": _COLOR_BRASS_INNER,
					"burn_dir": 0.0,
					"delay": delay_sec + float(si) * 0.03,
					"dur_ms": eff_dur,
					"opacity": 0.96,
					"z_index": 1,
				})
			return 2

		"thunder_drum", "thunder_drum_coil":
			var td_sz: float = minf(92.0 * scale_r, maxf(48.0, (p_rect.position.y - 6.0) * 1.45))
			var td_pos: Vector2 = top_crest_pos.call(td_sz)
			_spawn_painted_prop({
				"node_name": "SupportRig_thunder_drum_coil_" + s,
				"tag": "rig_thunder_drum_" + s,
				"tex_path": RIG_TEX_THUNDER_DRUM,
				"mode": "support_rig_crest",
				"pos": td_pos,
				"size": Vector2(td_sz, td_sz),
				"tint": tint,
				"tint_strength": 0.28,
				"rim_color": core_col,
				"rim_strength": 1.18,
				"burn_color": core_col,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.97,
				"z_index": 1,
			})
			return 1

		"guqin_chord", "guqin_chord_arc":
			var gq_h: float = minf(72.0 * scale_r, maxf(38.0, (p_rect.position.y - 6.0) * 1.25))
			var gq_w: float = gq_h * 2.0
			var gq_pos: Vector2 = top_crest_pos.call(gq_h)
			_spawn_painted_prop({
				"node_name": "SupportRig_guqin_chord_arc_" + s,
				"tag": "rig_guqin_chord_" + s,
				"tex_path": RIG_TEX_GUQIN_CHORD,
				"mode": "support_rig_crest",
				"pos": gq_pos,
				"size": Vector2(gq_w, gq_h),
				"tint": tint,
				"tint_strength": 0.28,
				"rim_color": core_col,
				"rim_strength": 1.12,
				"burn_color": core_col,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.97,
				"z_index": 1,
			})
			_spawn_ink_ring(gq_pos, c_pt, tint, core_col, 196.0 * scale_r, 2.0, 0.056, delay_sec + 0.04, _scale_beat_ms(440), 0.46 if reduced else 0.78)
			return 2

		_:
			_spawn_sword_intent_fan_burst(s, tint, core_col, delay_sec, eff_dur, 5)
			_pulse_sword_fan_flare(s)
			return 5


func _spawn_cleanse_rig_by_key(
	rig_key: String,
	side: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	dur_ms: int,
	tier: int = 0,
	prop_path: String = ""
) -> int:
	var key: String = rig_key.strip_edges().to_lower()
	if key == "" or key == "temple_bell" or key == "golden_temple_bell":
		return _spawn_cleanse_temple_bell_rig(side, tint, core_col, dur_ms, tier)

	var s: String = _norm_side(side)
	var reduced: bool = _effective_reduced_motion()
	var p_rect: Rect2 = _portrait_local_rect(s)
	var c_pt: Vector2 = p_rect.get_center()
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var stage_sz: Vector2 = _stage_size()
	var clean_gold: Color = tint if _colourblind else _COLOR_BRASS_INNER
	var clean_core: Color = core_col.lerp(_COLOR_IVORY, 0.68)
	var eff_dur: int = maxi(MIN_BEAT_MS, dur_ms)
	var spawned: int = 0

	match key:
		"jade_vine", "jade_vine_crest":
			spawned += _spawn_support_rig_assembly("jade_vine", s, tint, clean_core, shadow_col, 0.0, eff_dur, tier, prop_path)
			var j_prop: String = prop_path if prop_path != "" else PROP_TEX_BAMBOO_LEAF
			spawned += _spawn_rising_portrait_props(s, j_prop, "cleanse_vine", 8 + tier * 2, tint, clean_core, 0.04, _scale_beat_ms(640), 16.0, 28.0, 0.94)
		"effigy_burn", "talisman_fan", "talisman_fan_rig":
			spawned += _spawn_support_rig_assembly("talisman_fan", s, clean_gold, clean_core, shadow_col, 0.0, eff_dur, tier, prop_path)
			var e_prop: String = prop_path if prop_path != "" else PROP_TEX_TALISMAN
			spawned += _spawn_prop_radial_burst(e_prop, "cleanse_effigy", 6 + tier * 2, c_pt, Vector2(0.0, -0.45), clean_gold, Color("#E87A40"), 0.04, _scale_beat_ms(560), scale_r, 0.45, 18.0, 30.0)
		"spring_rain", "frost_crown", "frost_crown_rig":
			spawned += _spawn_support_rig_assembly("frost_crown", s, tint, clean_core, shadow_col, 0.0, eff_dur, tier, prop_path)
			var r_prop: String = prop_path if prop_path != "" else PROP_TEX_WATER_SPLASH
			var rain_sky_y: float = maxf(10.0, stage_sz.y * 0.04)
			spawned += _spawn_prop_sky_rain(r_prop, "cleanse_rain", 8 + tier * 2, c_pt, rain_sky_y, 0.0, tint, clean_core, 0.02, _scale_beat_ms(620), _scale_delay_ms(28), scale_r, 0.36, 16.0, 26.0)
		"needle_draw", "acupuncture_needle":
			var nd_sz := Vector2(36.0, 36.0) * scale_r
			var y_mid: float = p_rect.position.y + p_rect.size.y * 0.52
			var lx: float = maxf(24.0, p_rect.position.x - 16.0 * scale_r)
			var rx: float = minf(maxf(40.0, stage_sz.x - 24.0), p_rect.end.x + 16.0 * scale_r)
			for ni in 4:
				var is_l: bool = ni < 2
				var y_off: float = (-26.0 if (ni % 2 == 0) else 26.0) * scale_r
				_spawn_painted_prop({
					"node_name": "CleanseNeedle_%s_%d" % [s, ni],
					"tag": "cleanse_needle_%d" % ni,
					"tex_path": PROP_TEX_ACUPUNCTURE_NEEDLE,
					"mode": "support_rig_flank",
					"pos": Vector2(lx if is_l else rx, y_mid + y_off),
					"flank_sign": -1.0 if is_l else 1.0,
					"rot0": deg_to_rad(-28.0 if is_l else 28.0),
					"size": nd_sz,
					"tint": tint,
					"tint_strength": 0.25,
					"rim_color": clean_core,
					"rim_strength": 1.15,
					"burn_color": clean_gold,
					"burn_dir": 0.0,
					"delay": float(ni) * 0.03,
					"dur_ms": eff_dur,
					"opacity": 0.96,
					"z_index": 1,
				})
			spawned += 4
		_:
			return _spawn_cleanse_temple_bell_rig(s, tint, core_col, dur_ms, tier)

	# Purifying shockwave ring + shatter latched Bind chains + blast away dark curse impurity!
	var ring_ms: int = _scale_beat_ms(520 + tier * 50)
	_spawn_ink_ring(c_pt, c_pt, tint.lerp(clean_gold, 0.35), clean_core, (226.0 + float(tier) * 18.0) * scale_r, 2.0, 0.062, 0.04, ring_ms, 0.54 if reduced else 0.88)
	var shattered: int = _shatter_latched_chains_if_any(s)
	var disp_ms: int = _scale_beat_ms(620 + tier * 60)
	var imp_cnt: int = _spawn_prop_radial_burst(PROP_TEX_MIST_PUFF, "cleanse_smoke", 6 + tier, c_pt, Vector2(0.0, -0.18), Color("#241824"), Color("#684E68"), 0.04, disp_ms, 1.18, 0.78, 28.0, 44.0)
	var spk_cnt: int = _spawn_rising_portrait_props(s, PROP_TEX_STAR_SPARK, "cleanse_light", 8 + tier * 2, clean_gold, clean_core, 0.05, disp_ms, 16.0, 26.0, 0.95)
	return spawned + 1 + shattered + imp_cnt + spk_cnt


func _spawn_curse_rig_by_key(
	rig_key: String,
	side: String,
	tint: Color,
	core_col: Color,
	shadow_col: Color,
	delay_sec: float,
	dur_ms: int,
	tier: int = 0,
	prop_path: String = ""
) -> int:
	var key: String = rig_key.strip_edges().to_lower()
	var s: String = _norm_side(side)
	var p_rect: Rect2 = _portrait_local_rect(s)
	var scale_r: float = clampf(_portrait_scale_ratio(s), 0.72, 1.25)
	var stage_sz: Vector2 = _stage_size()
	var eff_dur: int = maxi(MIN_BEAT_MS, dur_ms)

	match key:
		"iron_chains", "iron_chain_link", "":
			_spawn_transient_chain_slam(s, tint, core_col, delay_sec, eff_dur)
			return 9

		"hex_seal", "curse_seal_lock":
			var anchor_pt := Vector2(p_rect.get_center().x, p_rect.position.y + p_rect.size.y * 0.74)
			var seal_sz := Vector2(82.0, 82.0) * scale_r
			var seal_tint: Color = tint if _colourblind else Color("#B83228")
			_spawn_painted_prop({
				"node_name": "CurseSealLockTransient_" + s,
				"tag": "curse_hex_seal_" + s,
				"tex_path": RIG_TEX_CURSE_SEAL,
				"mode": "chain_slam_transient",
				"pos": anchor_pt,
				"rot0": 0.0,
				"size": seal_sz,
				"tint": seal_tint,
				"tint_strength": 0.30,
				"rim_color": core_col,
				"rim_strength": 1.15,
				"burn_color": seal_tint,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.98,
				"z_index": 1,
			})
			_spawn_ink_ring(anchor_pt, anchor_pt, seal_tint, core_col, 162.0 * scale_r, 3.0, 0.068, delay_sec, _scale_beat_ms(440), 0.88)
			return 2

		"curse_lantern", "spirit_lantern_rig":
			var inner_sign: float = 1.0 if s == "A" else -1.0
			var l_sz := Vector2(80.0, 80.0) * scale_r
			var lx: float = clampf(
				(p_rect.end.x + 26.0 * scale_r) if inner_sign > 0.0 else (p_rect.position.x - 26.0 * scale_r),
				l_sz.x * 0.5 + 4.0,
				maxf(l_sz.x, stage_sz.x - l_sz.x * 0.5 - 4.0)
			)
			var ly: float = maxf(6.0 + l_sz.y * 0.18, p_rect.position.y + 10.0 * scale_r)
			var violet_tint: Color = tint if _colourblind else tint.lerp(Color("#6F3F9E"), 0.45)
			_spawn_painted_prop({
				"node_name": "SupportRig_curse_lantern_" + s,
				"tag": "rig_curse_lantern_" + s,
				"tex_path": RIG_TEX_SPIRIT_LANTERN,
				"mode": "support_rig_sway",
				"pos": Vector2(lx, ly),
				"pivot_frac": Vector2(0.5, 0.16),
				"size": l_sz,
				"tint": violet_tint,
				"tint_strength": 0.42,
				"rim_color": core_col,
				"rim_strength": 1.15,
				"burn_color": violet_tint,
				"burn_dir": 0.0,
				"delay": delay_sec,
				"dur_ms": eff_dur,
				"opacity": 0.96,
				"z_index": 1,
			})
			return 1

		"crimson_thorn_bind", "jade_vine_crest":
			var v_sz := Vector2(76.0, 76.0) * scale_r
			var y_low: float = p_rect.position.y + p_rect.size.y * 0.72
			var lx_t: float = maxf(v_sz.x * 0.42, p_rect.position.x - 10.0 * scale_r)
			var rx_t: float = minf(maxf(v_sz.x, stage_sz.x - v_sz.x * 0.42), p_rect.end.x + 10.0 * scale_r)
			var thorn_col: Color = tint if _colourblind else Color("#9C2832")
			for ti in 2:
				var is_l: bool = ti == 0
				_spawn_painted_prop({
					"node_name": "SupportRig_crimson_thorn_bind_%s_%s" % [s, "L" if is_l else "R"],
					"tag": "rig_crimson_thorn_%s_%d" % [s, ti],
					"tex_path": RIG_TEX_JADE_VINE,
					"mode": "support_rig_flank",
					"pos": Vector2(lx_t if is_l else rx_t, y_low),
					"flank_sign": -1.0 if is_l else 1.0,
					"rot0": deg_to_rad(-16.0 if is_l else 16.0),
					"size": v_sz,
					"tint": thorn_col,
					"tint_strength": 0.48,
					"rim_color": core_col,
					"rim_strength": 1.02,
					"burn_color": thorn_col,
					"burn_dir": 0.0,
					"delay": delay_sec + float(ti) * 0.03,
					"dur_ms": eff_dur,
					"opacity": 0.96,
					"z_index": 1,
				})
			var t_prop: String = prop_path if prop_path != "" else PROP_TEX_CRIMSON_THORN
			var t_cnt: int = _spawn_prop_radial_burst(t_prop, "curse_thorn_mote", 5 + tier, Vector2(p_rect.get_center().x, y_low), Vector2(0.0, -0.25), thorn_col, core_col, delay_sec, _scale_beat_ms(480), scale_r, 0.45, 16.0, 26.0)
			return 2 + t_cnt

		_:
			_spawn_transient_chain_slam(s, tint, core_col, delay_sec, eff_dur)
			return 9


func _spawn_chain_shatter_burst(side: String) -> int:
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var anchor_pt := Vector2(p_rect.get_center().x, p_rect.position.y + p_rect.size.y * 0.74)
	var half_w: float = (p_rect.size.x + 28.0 * scale_r) * 0.58
	var half_sz := Vector2(half_w, half_w * 0.30)
	var seal_sz := Vector2(68.0, 68.0) * scale_r
	var shat_ms: int = _scale_beat_ms(440)
	var gold_flare: Color = _COLOR_BRASS_INNER if not _colourblind else palette_color_for("light")
	var crimson_burn: Color = Color("#D94A32") if not _colourblind else palette_color_for("fire")

	# 2 snapped chain halves kicking outward left & right along opposite diagonals!
	var half_specs: Array = [
		[Vector2(-24.0, -6.0) * scale_r, Vector2(-135.0, -52.0) * scale_r, deg_to_rad(18.0), -2.6],
		[Vector2(24.0, 6.0) * scale_r, Vector2(135.0, 38.0) * scale_r, deg_to_rad(18.0), 2.6],
		[Vector2(-24.0, 6.0) * scale_r, Vector2(-130.0, 44.0) * scale_r, deg_to_rad(-18.0), -2.2],
		[Vector2(24.0, -6.0) * scale_r, Vector2(130.0, -48.0) * scale_r, deg_to_rad(-18.0), 2.4],
	]
	for i in half_specs.size():
		var hs: Array = half_specs[i]
		_spawn_painted_prop({
			"node_name": "IronChainShatter_%s_%d" % [side, i],
			"tag": "chain_shatter_%d" % i,
			"tex_path": RIG_TEX_IRON_CHAIN,
			"mode": "chain_shatter_piece",
			"pos": anchor_pt + (hs[0] as Vector2),
			"vel": hs[1] as Vector2,
			"rot0": float(hs[2]),
			"spin": float(hs[3]),
			"size": half_sz,
			"tint": gold_flare,
			"tint_strength": 0.42,
			"rim_color": _COLOR_IVORY,
			"rim_strength": 1.65,
			"burn_color": crimson_burn,
			"burn_dir": 0.0,
			"delay": 0.0,
			"dur_ms": shat_ms,
			"opacity": 0.96,
			"z_index": 1,
		})

	# Center Cinnabar Seal Lock popping upward and disintegrating into embers!
	_spawn_painted_prop({
		"node_name": "CurseSealShatter_" + side,
		"tag": "curse_seal_shatter_" + side,
		"tex_path": RIG_TEX_CURSE_SEAL,
		"mode": "chain_shatter_piece",
		"pos": anchor_pt,
		"vel": Vector2(0.0, -110.0 * scale_r),
		"rot0": 0.0,
		"spin": 3.4,
		"size": seal_sz,
		"tint": gold_flare,
		"tint_strength": 0.46,
		"rim_color": _COLOR_IVORY,
		"rim_strength": 1.85,
		"burn_color": gold_flare,
		"burn_dir": 0.0,
		"delay": 0.0,
		"dur_ms": shat_ms,
		"opacity": 0.98,
		"z_index": 1,
	})
	_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "chain_break_spark", 8, anchor_pt, Vector2(0.0, -0.25), gold_flare, _COLOR_IVORY, 0.0, _scale_beat_ms(340), 1.0, 0.35, 16.0, 26.0)
	return 13


func _shatter_latched_chains_if_any(side: String) -> int:
	var s: String = _norm_side(side)
	if not _persistent_effects.has(s):
		return 0
	var st: Dictionary = _persistent_effects[s] as Dictionary
	var nodes: Dictionary = st.get("nodes", {}) as Dictionary
	var had_chains: bool = not Array(nodes.get("chains", [])).is_empty() or nodes.get("curse_seal", null) != null
	var had_curse: bool = not Array(nodes.get("curse_miasma", [])).is_empty() or not Array(nodes.get("curse_wisps", [])).is_empty()
	if had_curse:
		_free_persistent_curse_aura(nodes)
		st["curse"] = 0.0
		_prune_persistent_motes(s, "curse")
	if not had_chains:
		return 0
	_free_persistent_chains(nodes)
	st["bind"] = 0.0
	return _spawn_chain_shatter_burst(s)


# ---------------------------------------------------------------------------
# Internal: Persistent Lingering Sword Fan / Burn Flames / Frost Caps / Bind Chains / Curse Aura / Motes
# ---------------------------------------------------------------------------

func _make_empty_persistent_state() -> Dictionary:
	return {
		"buff_strength": 0.0,
		"buff_element": "",
		"regen": 0.0,
		"regen_tint": Color("#5EE37B"),
		"burn": 0.0,
		"frost": 0.0,
		"bind": 0.0,
		"curse": 0.0,
		"elapsed": 0.0,
		"sword_intro": 0.0,
		"sword_flare": 0.0,
		"chain_slam": 0.0,
		"chain_tremble": 0.0,
		"emit_accum": {"buff": 0.0, "regen": 0.0, "burn": 0.0, "frost": 0.0, "curse": 0.0},
		"emit_seq": 0,
		"nodes": {
			"sword_fan": null,
			"chains": [],
			"curse_seal": null,
			"burn_flames": [],
			"frost_caps": [],
			"curse_miasma": [],
			"curse_wisps": [],
		},
	}


func _free_persistent_sword_fan(nodes: Dictionary) -> void:
	var fan: Variant = nodes.get("sword_fan", null)
	if fan is Dictionary:
		_detach_and_free((fan as Dictionary).get("container") as Node)
	nodes["sword_fan"] = null


func _free_persistent_chains(nodes: Dictionary) -> void:
	for raw_c in Array(nodes.get("chains", [])):
		if raw_c is Dictionary:
			_detach_and_free((raw_c as Dictionary).get("node") as Node)
	nodes["chains"] = []
	var seal: Variant = nodes.get("curse_seal", null)
	if seal is Dictionary:
		_detach_and_free((seal as Dictionary).get("node") as Node)
	nodes["curse_seal"] = null


func _free_persistent_burn_flames(nodes: Dictionary) -> void:
	for raw_f in Array(nodes.get("burn_flames", [])):
		if raw_f is Dictionary:
			_detach_and_free((raw_f as Dictionary).get("node") as Node)
	nodes["burn_flames"] = []


func _free_persistent_frost_caps(nodes: Dictionary) -> void:
	for raw_fc in Array(nodes.get("frost_caps", [])):
		if raw_fc is Dictionary:
			_detach_and_free((raw_fc as Dictionary).get("node") as Node)
	nodes["frost_caps"] = []


func _free_persistent_curse_aura(nodes: Dictionary) -> void:
	for raw_m in Array(nodes.get("curse_miasma", [])):
		if raw_m is Dictionary:
			_detach_and_free((raw_m as Dictionary).get("node") as Node)
	nodes["curse_miasma"] = []
	for raw_w in Array(nodes.get("curse_wisps", [])):
		if raw_w is Dictionary:
			_detach_and_free((raw_w as Dictionary).get("node") as Node)
	nodes["curse_wisps"] = []


func _clear_persistent_effects() -> void:
	for side in ["A", "B"]:
		_clear_persistent_side(side)
	for pm in _persistent_motes:
		_detach_and_free(pm.get("node") as Node)
	_persistent_motes.clear()


func _clear_persistent_side(side: String) -> void:
	if _persistent_effects.has(side):
		var st: Dictionary = _persistent_effects[side] as Dictionary
		var nodes: Dictionary = st.get("nodes", {}) as Dictionary
		_free_persistent_sword_fan(nodes)
		_free_persistent_chains(nodes)
		_free_persistent_burn_flames(nodes)
		_free_persistent_frost_caps(nodes)
		_free_persistent_curse_aura(nodes)
	_persistent_effects[side] = _make_empty_persistent_state()
	_prune_persistent_motes(side, "")


func _persistent_palette_for(kind: String, elem_override: String = "") -> Dictionary:
	var elem: String = elem_override.strip_edges().to_lower()
	match kind:
		"buff":
			var pri_b: Color = palette_color_for(elem if elem != "" else "light")
			if not _colourblind:
				pri_b = pri_b.lerp(_COLOR_BRASS_INNER, 0.36)
			return {
				"ink": _COLOR_INK_BG.lerp(pri_b, 0.28),
				"mid": pri_b,
				"core": pri_b.lerp(_COLOR_IVORY, 0.78),
			}
		"regen":
			var pri_r: Color = palette_color_for("heal") if _colourblind else Color("#5EE37B")
			return {
				"ink": _COLOR_INK_BG.lerp(pri_r, 0.28),
				"mid": pri_r,
				"core": Color("#E6FFF0") if not _colourblind else pri_r.lerp(_COLOR_IVORY, 0.78),
			}
		"burn":
			var pri_f: Color = palette_color_for("fire")
			if not _colourblind:
				pri_f = Color("#E06232")
			return {
				"ink": _COLOR_INK_BG.lerp(pri_f, 0.30),
				"mid": pri_f,
				"core": Color("#FFF1C2") if not _colourblind else pri_f.lerp(_COLOR_IVORY, 0.78),
			}
		"frost":
			var pri_i: Color = palette_color_for("ice")
			return {
				"ink": _COLOR_INK_BG.lerp(pri_i, 0.28),
				"mid": pri_i,
				"core": pri_i.lerp(_COLOR_IVORY, 0.80),
			}
		"bind":
			var pri_bd: Color = palette_color_for("earth") if _colourblind else Color("#A8382B")
			return {
				"ink": _COLOR_INK_BG.lerp(pri_bd, 0.32),
				"mid": pri_bd,
				"core": Color("#FF8A5C") if not _colourblind else pri_bd.lerp(_COLOR_IVORY, 0.74),
			}
		_:
			var pri_c: Color = palette_color_for("dark")
			if not _colourblind:
				pri_c = Color("#8754A8")
			return {
				"ink": _COLOR_INK_BG.lerp(pri_c, 0.34),
				"mid": pri_c,
				"core": Color("#C2E6D0") if not _colourblind else pri_c.lerp(_COLOR_IVORY, 0.70),
			}


func _sync_persistent_sword_fan(side: String, st: Dictionary, buff_strength: float, buff_el: String) -> void:
	var nodes: Dictionary = st["nodes"] as Dictionary
	if buff_strength <= 0.001:
		_free_persistent_sword_fan(nodes)
		st["sword_intro"] = 0.0
		st["sword_flare"] = 0.0
		return

	var pal: Dictionary = _persistent_palette_for("buff", buff_el)
	var tint_c: Color = pal["mid"] as Color
	var core_c: Color = pal["core"] as Color
	var desired_cnt: int = 3 if buff_strength <= 0.45 else 5
	var existing: Variant = nodes.get("sword_fan", null)

	if existing is Dictionary:
		var cont_old: Control = (existing as Dictionary).get("container") as Control
		if is_instance_valid(cont_old):
			(existing as Dictionary)["visible_count"] = desired_cnt
			for raw_b in Array((existing as Dictionary).get("blades", [])):
				if raw_b is Dictionary:
					var bmat: ShaderMaterial = (raw_b as Dictionary).get("mat") as ShaderMaterial
					if is_instance_valid(bmat):
						bmat.set_shader_parameter("tint_color", tint_c)
						bmat.set_shader_parameter("rim_color", core_c)
						bmat.set_shader_parameter("burn_color", _COLOR_BRASS_INNER)
			_layout_sword_fan(side, st)
			return
		_free_persistent_sword_fan(nodes)

	var host_info: Dictionary = _back_rig_parent(side)
	var parent_ctl: Control = host_info["parent"] as Control
	var local_to_p: bool = bool(host_info["local_to_portrait"])
	var z_idx: int = int(host_info["z_index"])
	var tex: Texture2D = _load_prop_texture(RIG_TEX_SWORD_INTENT)
	if parent_ctl == null or tex == null:
		return

	var container := Control.new()
	container.name = "SwordIntentFan_" + side
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.clip_contents = false
	container.z_index = z_idx
	if local_to_p:
		container.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent_ctl.add_child(container)

	var blades: Array[Dictionary] = []
	var angles_deg: Array[float] = [-52.0, -26.0, 0.0, 26.0, 52.0]
	for i in 5:
		var built: Dictionary = _make_xianxia_rig_rect(
			"SwordIntentBlade_%s_%d" % [side, i],
			tex,
			tint_c,
			0.30,
			core_c,
			0.92,
			_COLOR_BRASS_INNER,
			0
		)
		var b_node: TextureRect = built["node"] as TextureRect
		var b_mat: ShaderMaterial = built["mat"] as ShaderMaterial
		container.add_child(b_node)
		blades.append({
			"node": b_node,
			"mat": b_mat,
			"idx": i,
			"angle_deg": angles_deg[i],
		})

	st["sword_intro"] = 0.0
	nodes["sword_fan"] = {
		"container": container,
		"blades": blades,
		"local_to_portrait": local_to_p,
		"visible_count": desired_cnt,
	}
	_layout_sword_fan(side, st)


func _layout_sword_fan(side: String, st: Dictionary) -> void:
	var nodes: Dictionary = st.get("nodes", {}) as Dictionary
	var fan: Variant = nodes.get("sword_fan", null)
	if not (fan is Dictionary):
		return
	var fd: Dictionary = fan as Dictionary
	var local_to_p: bool = bool(fd.get("local_to_portrait", false))
	var p_rect: Rect2 = _rig_rect_in_parent(side, local_to_p)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var shoulder_anchor := Vector2(p_rect.get_center().x, p_rect.position.y + p_rect.size.y * 0.14)
	var sword_sz := Vector2(110.0, 110.0) * scale_r
	var reduced: bool = _effective_reduced_motion()
	var phase: float = float(st.get("elapsed", 0.0))
	var intro_t: float = float(st.get("sword_intro", 0.0))
	var flare_t: float = float(st.get("sword_flare", 0.0))
	var vis_cnt: int = int(fd.get("visible_count", 5))

	for raw_b in Array(fd.get("blades", [])):
		if not (raw_b is Dictionary):
			continue
		var bd: Dictionary = raw_b as Dictionary
		var nd: TextureRect = bd.get("node") as TextureRect
		var bmat: ShaderMaterial = bd.get("mat") as ShaderMaterial
		if not is_instance_valid(nd):
			continue
		var idx: int = int(bd.get("idx", 0))
		var shown: bool = (vis_cnt >= 5) or (idx >= 1 and idx <= 3)
		nd.visible = shown
		if not shown:
			continue
		var ang_deg: float = float(bd.get("angle_deg", 0.0))
		var ang_rad: float = deg_to_rad(ang_deg)
		var dir_v := Vector2(sin(ang_rad), -cos(ang_rad))
		var dist_px: float = (100.0 if absf(ang_deg) < 1.0 else (96.0 if absf(ang_deg) < 35.0 else 112.0)) * scale_r
		var ripple_delay: float = float(absi(idx - 2)) * 0.045
		var rise_u: float = 1.0 if reduced else _ease_out_cubic(clampf((intro_t - ripple_delay) / 0.28, 0.0, 1.0))
		var bob_px: float = 0.0 if reduced else (sin(phase * 2.6 + float(idx) * 0.85) * 4.5 * scale_r)
		var lift_off: float = lerpf(28.0 * scale_r, 0.0, rise_u)
		var pos: Vector2 = shoulder_anchor + dir_v * (dist_px + bob_px) + Vector2(0.0, lift_off)
		nd.size = sword_sz
		nd.pivot_offset = sword_sz * 0.5
		nd.position = pos - sword_sz * 0.5
		nd.rotation = ang_rad
		var s_val: float = lerpf(0.76, 1.0, rise_u) * (1.0 + 0.06 * flare_t)
		nd.scale = Vector2(s_val, s_val)
		if is_instance_valid(bmat):
			bmat.set_shader_parameter("dissolve", 0.0 if reduced else lerpf(0.55, 0.0, rise_u))
			bmat.set_shader_parameter("opacity", lerpf(0.30, 0.94, rise_u))
			bmat.set_shader_parameter("rim_strength", 0.86 + 0.80 * flare_t + (0.0 if reduced else 0.14 * sin(phase * 2.8 + float(idx))))


func _pulse_sword_fan_flare(side: String) -> void:
	var s: String = _norm_side(side)
	if _persistent_effects.has(s):
		(_persistent_effects[s] as Dictionary)["sword_flare"] = 1.0


func _sync_persistent_chains(
	side: String,
	st: Dictionary,
	bind_v: float,
	shatter_on_release: bool
) -> void:
	var nodes: Dictionary = st["nodes"] as Dictionary
	if bind_v <= 0.001:
		var had_any: bool = not Array(nodes.get("chains", [])).is_empty() or nodes.get("curse_seal", null) != null
		_free_persistent_chains(nodes)
		st["chain_slam"] = 0.0
		st["chain_tremble"] = 0.0
		if shatter_on_release and had_any:
			_spawn_chain_shatter_burst(side)
		return

	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	var pal: Dictionary = _persistent_palette_for("bind")
	var chain_tint: Color = pal["mid"] as Color if _colourblind else Color("#A8382B")
	var rim_c: Color = pal["core"] as Color if _colourblind else Color("#FF7A4E")
	var chains: Array = Array(nodes.get("chains", []))

	if chains.is_empty():
		var tex_chain: Texture2D = _load_prop_texture(RIG_TEX_IRON_CHAIN)
		var tex_seal: Texture2D = _load_prop_texture(RIG_TEX_CURSE_SEAL)
		var new_chains: Array[Dictionary] = []
		if tex_chain != null:
			for ci in 2:
				var built_c: Dictionary = _make_xianxia_rig_rect(
					"IronChain_%s_%d" % [side, ci],
					tex_chain,
					chain_tint,
					0.28,
					rim_c,
					0.72,
					chain_tint,
					1
				)
				var c_nd: TextureRect = built_c["node"] as TextureRect
				var c_mat: ShaderMaterial = built_c["mat"] as ShaderMaterial
				stage.add_child(c_nd)
				new_chains.append({
					"node": c_nd,
					"mat": c_mat,
					"angle_deg": 18.0 if ci == 0 else -18.0,
				})
		nodes["chains"] = new_chains

		if tex_seal != null:
			var built_s: Dictionary = _make_xianxia_rig_rect(
				"CurseSealLock_" + side,
				tex_seal,
				chain_tint,
				0.28,
				rim_c,
				0.95,
				chain_tint,
				1
			)
			stage.add_child(built_s["node"] as TextureRect)
			nodes["curse_seal"] = built_s

		st["chain_slam"] = 0.0
		# Crisp metallic spark flash at left & right brass edges on fresh chain latch!
		if not _effective_reduced_motion():
			var p_rect: Rect2 = _portrait_local_rect(side)
			var ay: float = p_rect.position.y + p_rect.size.y * 0.74
			var spark_c: Color = _COLOR_BRASS_INNER if not _colourblind else rim_c
			_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "latch_spark_l", 3, Vector2(p_rect.position.x - 4.0, ay), Vector2(-1.0, -0.25), spark_c, _COLOR_IVORY, 0.0, _scale_beat_ms(240), 0.85, 0.28, 12.0, 20.0)
			_spawn_prop_radial_burst(PROP_TEX_STAR_SPARK, "latch_spark_r", 3, Vector2(p_rect.end.x + 4.0, ay), Vector2(1.0, -0.25), spark_c, _COLOR_IVORY, 0.0, _scale_beat_ms(240), 0.85, 0.28, 12.0, 20.0)
	else:
		for raw_c in chains:
			if raw_c is Dictionary:
				var cmat: ShaderMaterial = (raw_c as Dictionary).get("mat") as ShaderMaterial
				if is_instance_valid(cmat):
					cmat.set_shader_parameter("tint_color", chain_tint)
					cmat.set_shader_parameter("rim_color", rim_c)
					cmat.set_shader_parameter("burn_color", chain_tint)
		var seal_rec: Variant = nodes.get("curse_seal", null)
		if seal_rec is Dictionary:
			var smat: ShaderMaterial = (seal_rec as Dictionary).get("mat") as ShaderMaterial
			if is_instance_valid(smat):
				smat.set_shader_parameter("tint_color", chain_tint)
				smat.set_shader_parameter("rim_color", rim_c)
				smat.set_shader_parameter("burn_color", chain_tint)

	_layout_persistent_chains(side, st)


func _layout_persistent_chains(side: String, st: Dictionary) -> void:
	var nodes: Dictionary = st.get("nodes", {}) as Dictionary
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var reduced: bool = _effective_reduced_motion()
	var phase: float = float(st.get("elapsed", 0.0))
	var slam_t: float = clampf(float(st.get("chain_slam", 0.0)), 0.0, 0.14)
	var tremble_rem: float = maxf(0.0, float(st.get("chain_tremble", 0.0)))
	var slam_u: float = 1.0 if reduced else _ease_out_cubic(clampf(slam_t / 0.11, 0.0, 1.0))
	var slam_scale: float = 1.0 if reduced else lerpf(1.18, 1.0, slam_u)
	var jitter := Vector2.ZERO
	if not reduced and tremble_rem > 0.001:
		var j_amp: float = minf(3.2, tremble_rem * 12.0) * scale_r
		jitter = Vector2(sin(phase * 62.0) * j_amp, cos(phase * 54.0) * j_amp * 0.55)

	# Strictly clamped across the lower third chest strip of the portrait (y ~ 76%, never obscuring eyes/face!).
	var anchor_pt := Vector2(p_rect.get_center().x, p_rect.position.y + p_rect.size.y * 0.76) + jitter
	var chain_w: float = p_rect.size.x + 32.0 * scale_r
	var chain_sz := Vector2(chain_w, chain_w * 0.25)

	for raw_c in Array(nodes.get("chains", [])):
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var nd: TextureRect = cd.get("node") as TextureRect
		var cmat: ShaderMaterial = cd.get("mat") as ShaderMaterial
		if not is_instance_valid(nd):
			continue
		var ang_rad: float = deg_to_rad(float(cd.get("angle_deg", 18.0)))
		nd.size = chain_sz
		nd.pivot_offset = chain_sz * 0.5
		nd.position = anchor_pt - chain_sz * 0.5
		nd.rotation = ang_rad
		nd.scale = Vector2(slam_scale, slam_scale)
		if is_instance_valid(cmat):
			cmat.set_shader_parameter("opacity", lerpf(0.60, 0.96, slam_u))
			cmat.set_shader_parameter("rim_strength", (0.65 if reduced else (0.62 + 0.22 * sin(phase * 2.4))) + (0.65 * minf(1.0, tremble_rem * 4.0)))

	var seal_rec: Variant = nodes.get("curse_seal", null)
	if seal_rec is Dictionary:
		var sd: Dictionary = seal_rec as Dictionary
		var s_nd: TextureRect = sd.get("node") as TextureRect
		var smat: ShaderMaterial = sd.get("mat") as ShaderMaterial
		if is_instance_valid(s_nd):
			var seal_sz := Vector2(68.0, 68.0) * scale_r
			var seal_pulse: float = 1.0 if reduced else (0.97 + 0.05 * sin(phase * 2.6))
			var s_scl: float = slam_scale * seal_pulse
			s_nd.size = seal_sz
			s_nd.pivot_offset = seal_sz * 0.5
			s_nd.position = anchor_pt - seal_sz * 0.5
			s_nd.rotation = 0.0 if reduced else (sin(phase * 1.5) * 0.04)
			s_nd.scale = Vector2(s_scl, s_scl)
		if is_instance_valid(smat):
			var rim_pulse: float = 0.82 if reduced else (0.68 + 0.48 * (0.5 + 0.5 * sin(phase * 2.8)))
			smat.set_shader_parameter("opacity", lerpf(0.65, 0.98, slam_u))
			smat.set_shader_parameter("rim_strength", rim_pulse + (0.55 * minf(1.0, tremble_rem * 4.0)))


func _sync_persistent_burn_flames(side: String, st: Dictionary, burn_v: float) -> void:
	var nodes: Dictionary = st["nodes"] as Dictionary
	if burn_v <= 0.001:
		_free_persistent_burn_flames(nodes)
		return

	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	var pal: Dictionary = _persistent_palette_for("burn")
	var flame_tint: Color = pal["mid"] as Color
	var flame_core: Color = pal["core"] as Color
	var existing: Array = Array(nodes.get("burn_flames", []))

	if existing.is_empty():
		var tex: Texture2D = _load_prop_texture(PROP_TEX_MIST_PUFF)
		if tex == null:
			return
		var new_flames: Array[Dictionary] = []
		for fi in 2:
			var built: Dictionary = _make_xianxia_rig_rect(
				"BurnFlame_%s_%d" % [side, fi],
				tex,
				flame_tint,
				0.64,
				flame_core,
				1.24,
				flame_tint,
				1
			)
			var f_nd: TextureRect = built["node"] as TextureRect
			var f_mat: ShaderMaterial = built["mat"] as ShaderMaterial
			stage.add_child(f_nd)
			new_flames.append({
				"node": f_nd,
				"mat": f_mat,
				"flank": -1.0 if fi == 0 else 1.0,
				"phase_off": float(fi) * 1.95,
			})
		nodes["burn_flames"] = new_flames
	else:
		for raw_f in existing:
			if raw_f is Dictionary:
				var fmat: ShaderMaterial = (raw_f as Dictionary).get("mat") as ShaderMaterial
				if is_instance_valid(fmat):
					fmat.set_shader_parameter("tint_color", flame_tint)
					fmat.set_shader_parameter("rim_color", flame_core)
					fmat.set_shader_parameter("burn_color", flame_tint)

	_layout_persistent_burn_flames(side, st)


func _layout_persistent_burn_flames(side: String, st: Dictionary) -> void:
	var nodes: Dictionary = st.get("nodes", {}) as Dictionary
	var flames: Array = Array(nodes.get("burn_flames", []))
	if flames.is_empty():
		return
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var reduced: bool = _effective_reduced_motion()
	var phase: float = float(st.get("elapsed", 0.0))
	var burn_v: float = clampf(float(st.get("burn", 0.0)), 0.0, 1.0)
	var base_sz := Vector2(48.0, 62.0) * scale_r
	var flank_y: float = p_rect.position.y + p_rect.size.y * 0.66

	for raw_f in flames:
		if not (raw_f is Dictionary):
			continue
		var fd: Dictionary = raw_f as Dictionary
		var nd: TextureRect = fd.get("node") as TextureRect
		var fmat: ShaderMaterial = fd.get("mat") as ShaderMaterial
		if not is_instance_valid(nd):
			continue
		var flank: float = float(fd.get("flank", -1.0))
		var p_off: float = float(fd.get("phase_off", 0.0))
		var pos_x: float = (p_rect.position.x - 4.0 * scale_r) if flank < 0.0 else (p_rect.end.x + 4.0 * scale_r)
		var lift_y: float = 0.0 if reduced else (sin(phase * 5.8 + p_off) * 3.5 * scale_r)
		var sx: float = 1.0 if reduced else (0.92 + 0.14 * sin(phase * 7.4 + p_off))
		var sy: float = 1.0 if reduced else (0.94 + 0.18 * cos(phase * 6.2 + p_off * 1.3))
		nd.size = base_sz
		nd.pivot_offset = Vector2(base_sz.x * 0.5, base_sz.y * 0.72)
		nd.position = Vector2(pos_x, flank_y + lift_y) - nd.pivot_offset
		nd.rotation = flank * (0.14 if reduced else (0.14 + 0.10 * sin(phase * 6.8 + p_off)))
		nd.scale = Vector2(sx, sy)
		if is_instance_valid(fmat):
			var flick_rim: float = 1.18 if reduced else (1.10 + 0.42 * (0.5 + 0.5 * sin(phase * 8.2 + p_off)))
			var flick_diss: float = 0.0 if reduced else (0.04 + 0.09 * (0.5 + 0.5 * cos(phase * 7.1 + p_off)))
			fmat.set_shader_parameter("opacity", lerpf(0.76, 0.96, burn_v))
			fmat.set_shader_parameter("rim_strength", flick_rim)
			fmat.set_shader_parameter("dissolve", flick_diss)


func _sync_persistent_frost_caps(side: String, st: Dictionary, frost_v: float) -> void:
	var nodes: Dictionary = st["nodes"] as Dictionary
	if frost_v <= 0.001:
		_free_persistent_frost_caps(nodes)
		return

	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	var pal: Dictionary = _persistent_palette_for("frost")
	var frost_tint: Color = pal["mid"] as Color
	var frost_core: Color = pal["core"] as Color
	var existing: Array = Array(nodes.get("frost_caps", []))

	if existing.is_empty():
		var tex: Texture2D = _load_prop_texture(PROP_TEX_ICE_SHARD)
		if tex == null:
			return
		var specs: Array = [
			[-1.0, Vector2(-4.0, 6.0), 34.0, -38.0],
			[-1.0, Vector2(10.0, -2.0), 26.0, -68.0],
			[1.0, Vector2(4.0, 6.0), 34.0, 38.0],
			[1.0, Vector2(-10.0, -2.0), 26.0, 68.0],
		]
		var new_caps: Array[Dictionary] = []
		for ci in specs.size():
			var sp: Array = specs[ci]
			var built: Dictionary = _make_xianxia_rig_rect(
				"FrostCap_%s_%d" % [side, ci],
				tex,
				frost_tint,
				0.38,
				frost_core,
				1.18,
				frost_core,
				1
			)
			var c_nd: TextureRect = built["node"] as TextureRect
			var c_mat: ShaderMaterial = built["mat"] as ShaderMaterial
			stage.add_child(c_nd)
			new_caps.append({
				"node": c_nd,
				"mat": c_mat,
				"corner": float(sp[0]),
				"offset": sp[1] as Vector2,
				"size_px": float(sp[2]),
				"angle_deg": float(sp[3]),
				"phase_off": float(ci) * 1.15,
			})
		nodes["frost_caps"] = new_caps
	else:
		for raw_fc in existing:
			if raw_fc is Dictionary:
				var fcmat: ShaderMaterial = (raw_fc as Dictionary).get("mat") as ShaderMaterial
				if is_instance_valid(fcmat):
					fcmat.set_shader_parameter("tint_color", frost_tint)
					fcmat.set_shader_parameter("rim_color", frost_core)
					fcmat.set_shader_parameter("burn_color", frost_core)

	_layout_persistent_frost_caps(side, st)


func _layout_persistent_frost_caps(side: String, st: Dictionary) -> void:
	var nodes: Dictionary = st.get("nodes", {}) as Dictionary
	var caps: Array = Array(nodes.get("frost_caps", []))
	if caps.is_empty():
		return
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var reduced: bool = _effective_reduced_motion()
	var phase: float = float(st.get("elapsed", 0.0))
	var frost_v: float = clampf(float(st.get("frost", 0.0)), 0.0, 1.0)
	var top_y: float = p_rect.position.y + 4.0 * scale_r

	for raw_fc in caps:
		if not (raw_fc is Dictionary):
			continue
		var fcd: Dictionary = raw_fc as Dictionary
		var nd: TextureRect = fcd.get("node") as TextureRect
		var fcmat: ShaderMaterial = fcd.get("mat") as ShaderMaterial
		if not is_instance_valid(nd):
			continue
		var corner: float = float(fcd.get("corner", -1.0))
		var off: Vector2 = (fcd.get("offset", Vector2.ZERO) as Vector2) * scale_r
		var sz_f: float = float(fcd.get("size_px", 30.0)) * scale_r
		var ang_rad: float = deg_to_rad(float(fcd.get("angle_deg", -38.0)))
		var p_off: float = float(fcd.get("phase_off", 0.0))
		var base_x: float = (p_rect.position.x + 2.0 * scale_r) if corner < 0.0 else (p_rect.end.x - 2.0 * scale_r)
		var pos := Vector2(base_x, top_y) + off
		var sz := Vector2(sz_f, sz_f)
		var gleam_scl: float = 1.0 if reduced else (0.96 + 0.06 * sin(phase * 2.4 + p_off))
		nd.size = sz
		nd.pivot_offset = sz * 0.5
		nd.position = pos - sz * 0.5
		nd.rotation = ang_rad
		nd.scale = Vector2(gleam_scl, gleam_scl)
		if is_instance_valid(fcmat):
			var rim_p: float = 1.15 if reduced else (1.02 + 0.44 * (0.5 + 0.5 * sin(phase * 2.8 + p_off)))
			fcmat.set_shader_parameter("opacity", lerpf(0.78, 0.96, frost_v))
			fcmat.set_shader_parameter("rim_strength", rim_p)
			fcmat.set_shader_parameter("dissolve", 0.0)


func _sync_persistent_curse_aura(side: String, st: Dictionary, curse_v: float) -> void:
	var nodes: Dictionary = st["nodes"] as Dictionary
	if curse_v <= 0.001:
		_free_persistent_curse_aura(nodes)
		return

	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	var pal: Dictionary = _persistent_palette_for("curse")
	var miasma_tint: Color = pal["mid"] as Color if _colourblind else Color("#5A2E7A")
	var wisp_tint: Color = pal["mid"] as Color if _colourblind else Color("#8754A8")
	var wisp_core: Color = pal["core"] as Color
	var existing_m: Array = Array(nodes.get("curse_miasma", []))
	var existing_w: Array = Array(nodes.get("curse_wisps", []))

	if existing_m.is_empty() and existing_w.is_empty():
		var tex_m: Texture2D = _load_prop_texture(PROP_TEX_MIST_PUFF)
		var tex_w: Texture2D = _load_prop_texture(PROP_TEX_SOUL_WISP)
		var new_miasma: Array[Dictionary] = []
		var new_wisps: Array[Dictionary] = []
		if tex_m != null:
			for mi in 2:
				var built_m: Dictionary = _make_xianxia_rig_rect(
					"CurseMiasma_%s_%d" % [side, mi],
					tex_m,
					miasma_tint,
					0.68,
					wisp_tint,
					0.85,
					miasma_tint,
					1
				)
				var m_nd: TextureRect = built_m["node"] as TextureRect
				var m_mat: ShaderMaterial = built_m["mat"] as ShaderMaterial
				stage.add_child(m_nd)
				new_miasma.append({
					"node": m_nd,
					"mat": m_mat,
					"flank": -1.0 if mi == 0 else 1.0,
					"phase_off": float(mi) * 1.85,
				})
		if tex_w != null:
			for wi in 2:
				var built_w: Dictionary = _make_xianxia_rig_rect(
					"CurseWisp_%s_%d" % [side, wi],
					tex_w,
					wisp_tint,
					0.42,
					wisp_core,
					1.22,
					wisp_tint,
					1
				)
				var w_nd: TextureRect = built_w["node"] as TextureRect
				var w_mat: ShaderMaterial = built_w["mat"] as ShaderMaterial
				stage.add_child(w_nd)
				new_wisps.append({
					"node": w_nd,
					"mat": w_mat,
					"flank": -1.0 if wi == 0 else 1.0,
					"phase_off": float(wi) * 1.75 + 0.65,
				})
		nodes["curse_miasma"] = new_miasma
		nodes["curse_wisps"] = new_wisps
	else:
		for raw_m in existing_m:
			if raw_m is Dictionary:
				var mmat: ShaderMaterial = (raw_m as Dictionary).get("mat") as ShaderMaterial
				if is_instance_valid(mmat):
					mmat.set_shader_parameter("tint_color", miasma_tint)
					mmat.set_shader_parameter("rim_color", wisp_tint)
					mmat.set_shader_parameter("burn_color", miasma_tint)
		for raw_w in existing_w:
			if raw_w is Dictionary:
				var wmat: ShaderMaterial = (raw_w as Dictionary).get("mat") as ShaderMaterial
				if is_instance_valid(wmat):
					wmat.set_shader_parameter("tint_color", wisp_tint)
					wmat.set_shader_parameter("rim_color", wisp_core)
					wmat.set_shader_parameter("burn_color", wisp_tint)

	_layout_persistent_curse_aura(side, st)


func _layout_persistent_curse_aura(side: String, st: Dictionary) -> void:
	var nodes: Dictionary = st.get("nodes", {}) as Dictionary
	var miasma: Array = Array(nodes.get("curse_miasma", []))
	var wisps: Array = Array(nodes.get("curse_wisps", []))
	if miasma.is_empty() and wisps.is_empty():
		return
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.72, 1.25)
	var reduced: bool = _effective_reduced_motion()
	var phase: float = float(st.get("elapsed", 0.0))
	var curse_v: float = clampf(float(st.get("curse", 0.0)), 0.0, 1.0)
	var base_y: float = p_rect.position.y + p_rect.size.y * 0.84
	var miasma_sz := Vector2(56.0, 56.0) * scale_r
	var wisp_sz := Vector2(36.0, 36.0) * scale_r

	for raw_m in miasma:
		if not (raw_m is Dictionary):
			continue
		var md: Dictionary = raw_m as Dictionary
		var nd: TextureRect = md.get("node") as TextureRect
		var mmat: ShaderMaterial = md.get("mat") as ShaderMaterial
		if not is_instance_valid(nd):
			continue
		var flank: float = float(md.get("flank", -1.0))
		var p_off: float = float(md.get("phase_off", 0.0))
		var px: float = (p_rect.position.x - 12.0 * scale_r) if flank < 0.0 else (p_rect.end.x + 12.0 * scale_r)
		var breath_scl: float = 1.0 if reduced else (0.93 + 0.09 * sin(phase * 2.2 + p_off))
		nd.size = miasma_sz
		nd.pivot_offset = miasma_sz * 0.5
		nd.position = Vector2(px, base_y) - miasma_sz * 0.5
		nd.rotation = 0.0 if reduced else (sin(phase * 1.1 + p_off) * 0.16)
		nd.scale = Vector2(breath_scl, breath_scl)
		if is_instance_valid(mmat):
			mmat.set_shader_parameter("opacity", lerpf(0.68, 0.88, curse_v))
			mmat.set_shader_parameter("rim_strength", 0.78 if reduced else (0.72 + 0.28 * (0.5 + 0.5 * sin(phase * 2.5 + p_off))))
			mmat.set_shader_parameter("dissolve", 0.0)

	for raw_w in wisps:
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var nd: TextureRect = wd.get("node") as TextureRect
		var wmat: ShaderMaterial = wd.get("mat") as ShaderMaterial
		if not is_instance_valid(nd):
			continue
		var flank: float = float(wd.get("flank", -1.0))
		var p_off: float = float(wd.get("phase_off", 0.0))
		var px: float = (p_rect.position.x - 12.0 * scale_r) if flank < 0.0 else (p_rect.end.x + 12.0 * scale_r)
		var hover_y: float = 0.0 if reduced else (sin(phase * 2.8 + p_off) * 5.0 * scale_r)
		var sway_x: float = 0.0 if reduced else (cos(phase * 2.1 + p_off) * 2.5 * scale_r)
		var pulse_scl: float = 1.0 if reduced else (0.94 + 0.10 * sin(phase * 3.4 + p_off))
		nd.size = wisp_sz
		nd.pivot_offset = wisp_sz * 0.5
		nd.position = Vector2(px + sway_x, base_y - 6.0 * scale_r + hover_y) - wisp_sz * 0.5
		nd.rotation = flank * (0.10 if reduced else (0.10 + 0.08 * sin(phase * 2.4 + p_off)))
		nd.scale = Vector2(pulse_scl, pulse_scl)
		if is_instance_valid(wmat):
			var rim_w: float = 1.15 if reduced else (1.04 + 0.44 * (0.5 + 0.5 * sin(phase * 3.6 + p_off)))
			wmat.set_shader_parameter("opacity", lerpf(0.78, 0.96, curse_v))
			wmat.set_shader_parameter("rim_strength", rim_w)
			wmat.set_shader_parameter("dissolve", 0.0)


func _trigger_chain_tremble(side: String, dur_sec: float = 0.24) -> void:
	var s: String = _norm_side(side)
	if _persistent_effects.has(s):
		var st: Dictionary = _persistent_effects[s] as Dictionary
		if float(st.get("bind", 0.0)) > 0.001:
			st["chain_tremble"] = maxf(float(st.get("chain_tremble", 0.0)), dur_sec)


func _refresh_persistent_colors(side: String) -> void:
	if not _persistent_effects.has(side):
		return
	var st: Dictionary = _persistent_effects[side] as Dictionary
	sync_persistent_effects(side, {
		"buff_strength": float(st.get("buff_strength", 0.0)),
		"buff_element": str(st.get("buff_element", "")),
		"regen": float(st.get("regen", 0.0)),
		"regen_tint": st.get("regen_tint", Color("#5EE37B")),
		"burn": float(st.get("burn", 0.0)),
		"frost": float(st.get("frost", 0.0)),
		"bind": float(st.get("bind", 0.0)),
		"curse": float(st.get("curse", 0.0)),
		"silent": true,
	})


func _refresh_persistent_reduced_motion(side: String) -> void:
	if not _persistent_effects.has(side):
		return
	var st: Dictionary = _persistent_effects[side] as Dictionary
	_layout_sword_fan(side, st)
	_layout_persistent_chains(side, st)
	_layout_persistent_burn_flames(side, st)
	_layout_persistent_frost_caps(side, st)
	_layout_persistent_curse_aura(side, st)


func _step_persistent_effects(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	for side in ["A", "B"]:
		if not _persistent_effects.has(side):
			continue
		var st: Dictionary = _persistent_effects[side] as Dictionary
		st["elapsed"] = float(st.get("elapsed", 0.0)) + delta
		st["sword_intro"] = minf(1.0, float(st.get("sword_intro", 0.0)) + delta)
		st["sword_flare"] = maxf(0.0, float(st.get("sword_flare", 0.0)) - delta * 2.8)
		st["chain_slam"] = minf(0.20, float(st.get("chain_slam", 0.0)) + delta)
		st["chain_tremble"] = maxf(0.0, float(st.get("chain_tremble", 0.0)) - delta)

		if float(st.get("buff_strength", 0.0)) > 0.001:
			_layout_sword_fan(side, st)
		if float(st.get("burn", 0.0)) > 0.001:
			_layout_persistent_burn_flames(side, st)
		if float(st.get("frost", 0.0)) > 0.001:
			_layout_persistent_frost_caps(side, st)
		if float(st.get("bind", 0.0)) > 0.001:
			_layout_persistent_chains(side, st)
		if float(st.get("curse", 0.0)) > 0.001:
			_layout_persistent_curse_aura(side, st)

		# Calm rhythmic deterministic emission of lightweight lingering particles (zero GPUParticles2D leak risk).
		if _suppressed:
			continue
		var acc: Dictionary = st["emit_accum"] as Dictionary
		var emit_specs: Array = [
			["buff", float(st.get("buff_strength", 0.0)), 0.44 if reduced else 0.28],
			["regen", float(st.get("regen", 0.0)), 0.46 if reduced else 0.28],
			["burn", float(st.get("burn", 0.0)), 0.38 if reduced else 0.18],
			["frost", float(st.get("frost", 0.0)), 0.44 if reduced else 0.24],
			["curse", float(st.get("curse", 0.0)), 0.42 if reduced else 0.22],
		]
		for spec in emit_specs:
			var kind: String = str(spec[0])
			var str_v: float = float(spec[1])
			var interval: float = float(spec[2])
			if str_v <= 0.001:
				acc[kind] = 0.0
				continue
			var cur_a: float = float(acc.get(kind, 0.0)) + delta
			var spawns: int = 0
			while cur_a >= interval and spawns < 3:
				cur_a -= interval
				spawns += 1
				_spawn_persistent_mote(side, kind, str_v, st)
			acc[kind] = fmod(cur_a, interval)

	_step_persistent_motes(delta)


func _spawn_persistent_mote(side: String, kind: String, strength: float, st: Dictionary) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	if stage == null:
		return
	# Cap active lingering motes per side/kind for bounded memory & crisp readability.
	var live_cnt: int = 0
	for pm in _persistent_motes:
		if str(pm.get("side", "")) == side and str(pm.get("kind", "")) == kind:
			live_cnt += 1
	if live_cnt >= 8:
		return

	var seq: int = int(st.get("emit_seq", 0)) + 1
	st["emit_seq"] = seq
	var h1: float = _hash01(seq * 17 + (11 if side == "A" else 37))
	var h2: float = _hash01(seq * 31 + (19 if side == "A" else 53))
	var h3: float = _hash01(seq * 47 + (23 if side == "A" else 71))
	var p_rect: Rect2 = _portrait_local_rect(side)
	var scale_r: float = clampf(_portrait_scale_ratio(side), 0.80, 1.25)
	var left_edge: bool = (seq % 2 == 0)
	var margin_x: float = (
		p_rect.position.x + lerpf(-8.0, 12.0, h1)
		if left_edge
		else p_rect.end.x + lerpf(-12.0, 8.0, h1)
	)

	var tex_path: String = PROP_TEX_STAR_SPARK
	var pal: Dictionary = _persistent_palette_for(kind, str(st.get("buff_element", "")))
	var tint: Color = pal["mid"] as Color
	var core_col: Color = pal["core"] as Color
	var start_pos := Vector2(margin_x, p_rect.position.y + p_rect.size.y * lerpf(0.56, 0.94, h2))
	var vel := Vector2((h3 - 0.5) * 16.0, -76.0)
	var sway_amp: float = lerpf(6.0, 14.0, h3)
	var dur_s: float = lerpf(0.85, 1.25, h2)
	var sz_px: float = lerpf(16.0, 26.0, h1) * scale_r
	var spin_v: float = lerpf(-1.6, 1.6, h3)
	var opacity_v: float = lerpf(0.68, 0.94, strength)

	match kind:
		"buff":
			tex_path = PROP_TEX_STAR_SPARK if (seq % 3 != 0) else PROP_TEX_MIST_PUFF
			sz_px = (lerpf(14.0, 22.0, h1) if tex_path == PROP_TEX_STAR_SPARK else lerpf(24.0, 34.0, h1)) * scale_r
			vel = Vector2((h3 - 0.5) * 14.0, -lerpf(68.0, 110.0, h2))
			opacity_v = lerpf(0.62, 0.90, strength)
		"regen":
			var r_mod: int = seq % 3
			tex_path = (
				PROP_TEX_LOTUS_PETAL if r_mod == 0
				else (PROP_TEX_STAR_SPARK if r_mod == 1 else PROP_TEX_MIST_PUFF)
			)
			if not _colourblind:
				var art_rg: Color = st.get("regen_tint", Color("#5EE37B")) as Color
				tint = Color("#5EE37B").lerp(art_rg, 0.35)
				core_col = tint.lerp(Color("#E6FFF0"), 0.72)
			sz_px = (
				lerpf(16.0, 24.0, h1) if r_mod == 0
				else (lerpf(12.0, 20.0, h1) if r_mod == 1 else lerpf(22.0, 32.0, h1))
			) * scale_r
			# Soft ascending healing petals/sparkles along lower flanks (0% face obstruction, 100% stackable).
			start_pos = Vector2(
				p_rect.position.x + lerpf(-8.0, 14.0, h1) if left_edge else p_rect.end.x + lerpf(-14.0, 8.0, h1),
				p_rect.position.y + p_rect.size.y * lerpf(0.62, 0.96, h2)
			)
			vel = Vector2((h3 - 0.5) * 14.0, -lerpf(42.0, 72.0, h2))
			dur_s = lerpf(0.95, 1.38, h3)
			opacity_v = lerpf(0.60, 0.88, strength)
		"burn":
			var is_flame: bool = (seq % 2 == 0)
			tex_path = PROP_TEX_MIST_PUFF if is_flame else PROP_TEX_STAR_SPARK
			sz_px = (lerpf(22.0, 34.0, h1) if is_flame else lerpf(14.0, 22.0, h1)) * scale_r
			# Strictly lower-left & lower-right outer flanks (keeps bottom-center clear for StanceBed & face 100% clear!).
			start_pos = Vector2(
				p_rect.position.x + lerpf(-10.0, 8.0, h1) if left_edge else p_rect.end.x + lerpf(-8.0, 10.0, h1),
				p_rect.position.y + p_rect.size.y * lerpf(0.50, 0.92, h2)
			)
			vel = Vector2((h3 - 0.5) * 18.0, -lerpf(80.0, 126.0, h2))
			dur_s = lerpf(0.68, 1.04, h3)
			opacity_v = lerpf(0.74, 0.96, strength)
		"frost":
			var is_shard: bool = (seq % 3 != 0)
			tex_path = PROP_TEX_ICE_SHARD if is_shard else PROP_TEX_STAR_SPARK
			sz_px = (lerpf(16.0, 26.0, h1) if is_shard else lerpf(12.0, 18.0, h1)) * scale_r
			# Strictly upper-left & upper-right outer corners (zero overlap with lower flanks or chest chains!).
			start_pos = Vector2(
				p_rect.position.x + lerpf(-10.0, 14.0, h1) if left_edge else p_rect.end.x + lerpf(-14.0, 10.0, h1),
				p_rect.position.y + p_rect.size.y * lerpf(-0.04, 0.34, h2)
			)
			vel = Vector2((h3 - 0.5) * 14.0, lerpf(38.0, 68.0, h2))
			dur_s = lerpf(0.95, 1.40, h3)
			opacity_v = lerpf(0.72, 0.94, strength)
		"stance":
			var srec: Dictionary = _stance_nodes.get(side, {}) as Dictionary
			var st_el: String = str(srec.get("element", ""))
			var st_base: Color = srec.get("tint", Color.WHITE) as Color
			if _colourblind and st_el != "":
				st_base = palette_color_for(st_el)
			elif st_base == Color.WHITE:
				st_base = palette_color_for(st_el) if st_el != "" else _COLOR_BRASS
			tint = _stance_bed_tint(st_el, st_base)
			core_col = tint.lerp(_COLOR_IVORY, 0.74)
			tex_path = _element_prop_for_stance(st_el)
			sz_px = lerpf(15.0, 23.0, h1) * scale_r
			# Rise gently along the bottom rim of the portrait without obscuring the face.
			start_pos = Vector2(
				p_rect.position.x + p_rect.size.x * lerpf(0.10, 0.90, h1),
				p_rect.end.y + lerpf(-16.0, 2.0, h2)
			)
			vel = Vector2((h3 - 0.5) * 16.0, -lerpf(42.0, 74.0, h2))
			dur_s = lerpf(0.92, 1.35, h3)
			opacity_v = lerpf(0.68, 0.92, strength)
		"curse":
			var is_wisp: bool = (seq % 2 == 0)
			tex_path = PROP_TEX_SOUL_WISP if is_wisp else PROP_TEX_MIST_PUFF
			sz_px = (lerpf(20.0, 32.0, h1) if is_wisp else lerpf(28.0, 42.0, h1)) * scale_r
			start_pos = Vector2(
				p_rect.position.x + (lerpf(-6.0, 26.0, h1) if left_edge else p_rect.size.x + lerpf(-26.0, 6.0, h1)),
				p_rect.end.y + lerpf(-24.0, 6.0, h2)
			)
			vel = Vector2((10.0 if left_edge else -10.0) * (0.4 + h3), -lerpf(56.0, 98.0, h2))
			dur_s = lerpf(0.90, 1.35, h3)
			opacity_v = lerpf(0.70, 0.94, strength)

	var tex: Texture2D = _load_prop_texture(tex_path)
	if tex == null:
		return
	var tr := TextureRect.new()
	tr.name = "VfxLingeringMote_%s_%s_%d" % [side, kind, seq]
	tr.texture = tex
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sz := Vector2(sz_px, sz_px)
	tr.size = sz
	tr.pivot_offset = sz * 0.5
	tr.position = start_pos - sz * 0.5
	tr.z_index = 1
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_PROP_BURN
	mat.set_shader_parameter("dissolve", 0.0)
	mat.set_shader_parameter("opacity", 0.0)
	mat.set_shader_parameter("burn_dir", 0.0)
	mat.set_shader_parameter("seed", float(_next_seed() % 97) + 1.0)
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("tint_strength", 0.46 if tex_path == PROP_TEX_MIST_PUFF else 0.36)
	mat.set_shader_parameter("rim_color", core_col)
	mat.set_shader_parameter("rim_strength", 1.08)
	mat.set_shader_parameter("burn_color", core_col)
	tr.material = mat
	stage.add_child(tr)

	_persistent_motes.append({
		"side": side,
		"kind": kind,
		"node": tr,
		"mat": mat,
		"pos": start_pos,
		"vel": vel,
		"size": sz,
		"sway": sway_amp,
		"phase": float(seq) * 0.91,
		"spin": spin_v,
		"opacity": opacity_v,
		"elapsed": 0.0,
		"duration": dur_s,
	})


func _step_persistent_motes(delta: float) -> void:
	if _persistent_motes.is_empty():
		return
	var reduced: bool = _effective_reduced_motion()
	var motion_mult: float = 0.22 if reduced else 1.0
	var kept: Array[Dictionary] = []
	for pm in _persistent_motes:
		var el: float = float(pm.get("elapsed", 0.0)) + delta
		var dur: float = maxf(0.25, float(pm.get("duration", 1.0)))
		pm["elapsed"] = el
		var nd: TextureRect = pm.get("node") as TextureRect
		if el >= dur or not is_instance_valid(nd):
			_detach_and_free(nd)
			continue
		var p: float = clampf(el / dur, 0.0, 1.0)
		var origin: Vector2 = pm["pos"] as Vector2
		var vel: Vector2 = pm["vel"] as Vector2
		var sz: Vector2 = pm["size"] as Vector2
		var sway: float = float(pm.get("sway", 8.0)) * motion_mult
		var phase: float = float(pm.get("phase", 0.0))
		var cur_pos: Vector2
		if pm.has("spiral_center"):
			var sc: Vector2 = pm["spiral_center"] as Vector2
			var sang: float = float(pm.get("spiral_ang", 0.0)) + float(pm.get("spiral_sweep", 1.5)) * p * motion_mult
			var srad: float = float(pm.get("spiral_rad", 100.0)) * (1.0 - _ease_out_cubic(p))
			cur_pos = sc + Vector2(cos(sang) * srad, sin(sang) * srad * 0.85)
		else:
			cur_pos = origin + vel * (p * motion_mult) + Vector2(sin(p * TAU * 1.4 + phase) * sway, 0.0)
		var scl_v: float = lerpf(0.45, 1.0, minf(1.0, p / 0.20)) * lerpf(1.0, 0.65, clampf((p - 0.60) / 0.40, 0.0, 1.0))
		nd.position = cur_pos - sz * 0.5
		nd.rotation = float(pm.get("spin", 0.0)) * p * motion_mult
		nd.scale = Vector2(scl_v, scl_v)
		var mat: ShaderMaterial = pm.get("mat") as ShaderMaterial
		if is_instance_valid(mat):
			var base_op: float = float(pm.get("opacity", 0.85))
			var fade_in: float = clampf(p / 0.16, 0.0, 1.0)
			mat.set_shader_parameter("opacity", base_op * fade_in)
			mat.set_shader_parameter("dissolve", clampf((p - 0.58) / 0.42, 0.0, 1.0))
		kept.append(pm)
	_persistent_motes = kept


func _prune_persistent_motes(side: String, kind: String) -> void:
	if _persistent_motes.is_empty():
		return
	var kept: Array[Dictionary] = []
	for pm in _persistent_motes:
		var match_side: bool = (side == "" or str(pm.get("side", "")) == side)
		var match_kind: bool = (kind == "" or str(pm.get("kind", "")) == kind)
		if match_side and match_kind:
			_detach_and_free(pm.get("node") as Node)
		else:
			kept.append(pm)
	_persistent_motes = kept


func _count_persistent_nodes(side: String) -> int:
	var n: int = 0
	if _stance_nodes.has(side):
		var srec: Dictionary = _stance_nodes[side] as Dictionary
		if is_instance_valid(srec.get("bed_node")):
			n += 1
		if is_instance_valid(srec.get("corner_l")):
			n += 1
		if is_instance_valid(srec.get("corner_r")):
			n += 1
	if _persistent_effects.has(side):
		var st: Dictionary = _persistent_effects[side] as Dictionary
		var nodes: Dictionary = st.get("nodes", {}) as Dictionary
		var fan: Variant = nodes.get("sword_fan", null)
		if fan is Dictionary and is_instance_valid((fan as Dictionary).get("container")):
			n += 1
			for raw_b in Array((fan as Dictionary).get("blades", [])):
				if raw_b is Dictionary:
					var bnd: CanvasItem = (raw_b as Dictionary).get("node") as CanvasItem
					if is_instance_valid(bnd) and bnd.visible:
						n += 1
		for raw_c in Array(nodes.get("chains", [])):
			if raw_c is Dictionary and is_instance_valid((raw_c as Dictionary).get("node")):
				n += 1
		var seal_rec: Variant = nodes.get("curse_seal", null)
		if seal_rec is Dictionary and is_instance_valid((seal_rec as Dictionary).get("node")):
			n += 1
		for raw_f in Array(nodes.get("burn_flames", [])):
			if raw_f is Dictionary and is_instance_valid((raw_f as Dictionary).get("node")):
				n += 1
		for raw_fc in Array(nodes.get("frost_caps", [])):
			if raw_fc is Dictionary and is_instance_valid((raw_fc as Dictionary).get("node")):
				n += 1
		for raw_m in Array(nodes.get("curse_miasma", [])):
			if raw_m is Dictionary and is_instance_valid((raw_m as Dictionary).get("node")):
				n += 1
		for raw_w in Array(nodes.get("curse_wisps", [])):
			if raw_w is Dictionary and is_instance_valid((raw_w as Dictionary).get("node")):
				n += 1
	for pm in _persistent_motes:
		if str(pm.get("side", "")) == side and is_instance_valid(pm.get("node")):
			n += 1
	return n


func _make_ward_layer_state(side: String, idx: int) -> Dictionary:
	return {
		"ward_id": "",
		"ratio": 0.0,
		"active": false,
		"angle_rad": float(idx) * 0.72,
		"rot_deg_per_sec": DEFAULT_WARD_ROT_DEG_PER_SEC,
		"absorb_pulse": 0.0,
		"ripple_progress": 1.0,
		"ripple_strength": 0.0,
		"ripple_elapsed": 0.0,
		"ripple_duration": 0.38,
		"hit_uv": Vector2(0.66 if side == "A" else 0.34, 0.50),
		"squish_elapsed": 0.0,
		"squish_duration": 0.0,
		"crack_seed": (1.7 if side == "A" else 4.3) + float(idx) * 2.13,
		"shatter_active": false,
		"shatter_elapsed": 0.0,
		"shatter_duration": 0.42,
		"color": _COLOR_WARD_CB if _colourblind else _COLOR_WARD_DEFAULT,
		"style": "porcelain",
		"texture_path": WARD_SPIRIT_BARRIER_PATH,
	}


func _ensure_ward_stack_slots(side: String) -> Array:
	var s: String = _norm_side(side)
	if not _ward_stack_states.has(s) or not (_ward_stack_states[s] is Array):
		_ward_stack_states[s] = []
	var arr: Array = _ward_stack_states[s] as Array
	while arr.size() < MAX_STACKED_WARDS:
		arr.append(_make_ward_layer_state(s, arr.size()))
	return arr


func _outermost_active_ward_index(side: String) -> int:
	var arr: Array = _ensure_ward_stack_slots(side)
	for i in range(arr.size() - 1, -1, -1):
		if arr[i] is Dictionary and bool((arr[i] as Dictionary).get("active", false)):
			return i
	return -1


func _find_ward_layer_index(side: String, ward_id: String) -> int:
	var clean_id: String = ward_id.strip_edges()
	if clean_id == "":
		return -1
	var arr: Array = _ensure_ward_stack_slots(side)
	for i in range(arr.size() - 1, -1, -1):
		if arr[i] is Dictionary:
			var d: Dictionary = arr[i] as Dictionary
			if bool(d.get("active", false)) and str(d.get("ward_id", "")).strip_edges() == clean_id:
				return i
	return -1


func _sync_ward_summary_from_stack(side: String) -> void:
	var s: String = _norm_side(side)
	var st: Dictionary = _ward_states[s]
	var arr: Array = _ensure_ward_stack_slots(s)
	var active_summary: Array[Dictionary] = []
	var outer_slot: Dictionary = {}
	var any_shatter: bool = false
	for raw_ls in arr:
		if not (raw_ls is Dictionary):
			continue
		var ls: Dictionary = raw_ls as Dictionary
		if bool(ls.get("shatter_active", false)):
			any_shatter = true
		if bool(ls.get("active", false)):
			outer_slot = ls
			active_summary.append({
				"ward_id": str(ls.get("ward_id", "")),
				"ratio": float(ls.get("ratio", 1.0)),
				"style": str(ls.get("style", "porcelain")),
				"texture_path": str(ls.get("texture_path", WARD_SPIRIT_BARRIER_PATH)),
				"color": ls.get("color", _COLOR_WARD_DEFAULT),
			})
	st["wards"] = active_summary
	st["active_count"] = active_summary.size()
	if not outer_slot.is_empty():
		st["ward_id"] = str(outer_slot.get("ward_id", ""))
		st["ratio"] = float(outer_slot.get("ratio", 1.0))
		st["active"] = true
		st["angle_rad"] = float(outer_slot.get("angle_rad", 0.0))
		st["rot_deg_per_sec"] = float(outer_slot.get("rot_deg_per_sec", DEFAULT_WARD_ROT_DEG_PER_SEC))
		st["color"] = outer_slot.get("color", _COLOR_WARD_DEFAULT)
		st["style"] = str(outer_slot.get("style", "porcelain"))
		st["texture_path"] = str(outer_slot.get("texture_path", WARD_SPIRIT_BARRIER_PATH))
		st["shatter_active"] = any_shatter
	else:
		st["active"] = false
		st["ratio"] = 0.0
		st["shatter_active"] = any_shatter


func _resolve_ward_texture_path(ward_id: String, style: String = "") -> String:
	var clean_id: String = ward_id.strip_edges()
	var wards_tbl: Variant = _recipes.get("wards", {})
	var wrec: Dictionary = (
		wards_tbl.get(clean_id, {})
		if (clean_id != "" and wards_tbl is Dictionary and (wards_tbl as Dictionary).get(clean_id) is Dictionary)
		else {}
	)
	var explicit_p: String = str(wrec.get("texture_path", "")).strip_edges()
	if explicit_p != "":
		return explicit_p
	var low: String = clean_id.to_lower()
	if (
		low.begins_with("tal:")
		or low.contains("tal_ward")
		or low.contains("talisman")
		or low.contains("kim_cuong")
		or low.contains("vajra")
		or low.contains("bulwark-light")
		or low.contains("golden light")
	):
		return WARD_TALISMAN_VAJRA_SEAL_PATH
	if low.contains("bell") or low.contains("toll") or low.contains("peal"):
		return WARD_BRASS_BELL_DOME_PATH
	if low.contains("sword") or low.contains("blade"):
		return WARD_SWORD_ARRAY_RING_PATH
	if low.contains("frost") or low.contains("ice") or low.contains("glacier"):
		return WARD_FROST_GLACIER_WALL_PATH
	if low.contains("flame") or low.contains("fire") or low.contains("phoenix") or low.contains("cinder") or low.contains("smouldering"):
		return WARD_FLAME_PHOENIX_AEGIS_PATH
	if low.contains("mountain") or low.contains("earth") or low.contains("boulder") or low.contains("gate") or low.contains("ironwall") or low.contains("settling-dust"):
		return WARD_EARTH_MOUNTAIN_STELE_PATH
	if low.contains("tortoise") or low.contains("obsidian") or low.contains("soul") or low.contains("chaos") or low.contains("storm") or low.contains("void"):
		return WARD_OBSIDIAN_VOID_MIRROR_PATH
	if low.contains("cloud") or low.contains("wood") or low.contains("water") or low.contains("wind") or low.contains("lotus") or low.contains("jade"):
		return WARD_JADE_LOTUS_VEIL_PATH
	var st_key: String = style.strip_edges().to_lower()
	if st_key == "":
		st_key = str(wrec.get("style", "")).strip_edges().to_lower()
	if _WARD_STYLE_TEXTURES.has(st_key):
		return str(_WARD_STYLE_TEXTURES[st_key])
	return WARD_SPIRIT_BARRIER_PATH


func _get_ward_texture_by_path(tex_path: String) -> Texture2D:
	var clean: String = tex_path.strip_edges()
	if clean == "":
		return _get_ward_shell_texture()
	if _ward_tex_cache.has(clean):
		var cached: Variant = _ward_tex_cache[clean]
		if cached is Texture2D:
			return cached as Texture2D
		return _get_ward_shell_texture()
	var tex: Texture2D = _load_prop_texture(clean)
	if tex != null:
		_ward_tex_cache[clean] = tex
		return tex
	_ward_tex_cache[clean] = null
	return _get_ward_shell_texture()


func _resolve_ward_color(ward_id: String) -> Color:
	var wards: Variant = _recipes.get("wards", {})
	var wrec: Dictionary = wards.get(ward_id, {}) if wards is Dictionary and wards.get(ward_id) is Dictionary else {}
	var col: Color = _COLOR_WARD_CB if _colourblind else _COLOR_WARD_DEFAULT
	if not wrec.is_empty():
		var elem: String = str(wrec.get("element", ""))
		var hex: String = str(wrec.get("color", wrec.get("color_hex", ""))).strip_edges()
		var has_icon: bool = str(wrec.get("icon_path", "")).strip_edges() != ""
		if _colourblind:
			col = palette_color_for(elem) if elem != "" else _COLOR_WARD_CB
		elif hex != "":
			col = Color.from_string(hex, palette_color_for(elem) if elem != "" else col)
			if not has_icon:
				col = _apply_hue_shift(col, float(wrec.get("accent_hue_shift", 0.0)))
		elif elem != "":
			col = _apply_hue_shift(palette_color_for(elem), float(wrec.get("accent_hue_shift", 0.0)))
	else:
		var low: String = ward_id.to_lower()
		if low.contains("kim_cuong") or low.contains("vajra") or low.begins_with("tal:") or low.contains("talisman"):
			col = Color("#F2E6D0") if _colourblind else Color("#E4C36A")
	return col


func _apply_ward_recipe_color(side: String, ward_id: String) -> void:
	var st: Dictionary = _ward_states[side]
	st["color"] = _resolve_ward_color(ward_id)


func _refresh_ward_visual(side: String) -> void:
	if not _ward_nodes.has(side):
		return
	var rec: Dictionary = _ward_nodes[side]
	var layers_raw: Variant = rec.get("layers", [])
	if not (layers_raw is Array) or (layers_raw as Array).is_empty():
		return
	var layers: Array = layers_raw as Array
	var stack: Array = _ensure_ward_stack_slots(side)
	var eff_reduced: bool = _effective_reduced_motion()
	var facing_f: float = 1.0 if side == "A" else -1.0
	var outer_idx: int = _outermost_active_ward_index(side)
	var any_visible: bool = false

	var active_indices: Array[int] = []
	for wi in mini(layers.size(), stack.size()):
		var ls_chk: Dictionary = stack[wi] as Dictionary
		if bool(ls_chk.get("active", false)):
			active_indices.append(wi)
	var total_active: int = active_indices.size()

	for wi in mini(layers.size(), stack.size()):
		var lnode_rec: Dictionary = layers[wi] as Dictionary
		var raw_rect: Variant = lnode_rec.get("node")
		var raw_mat: Variant = lnode_rec.get("mat")
		if not is_instance_valid(raw_rect) or not is_instance_valid(raw_mat):
			continue
		var rect: TextureRect = raw_rect as TextureRect
		var mat: ShaderMaterial = raw_mat as ShaderMaterial
		var ls: Dictionary = stack[wi] as Dictionary
		var active: bool = bool(ls.get("active", false))
		var shatter_active: bool = bool(ls.get("shatter_active", false))
		var show_layer: bool = active or shatter_active
		rect.visible = show_layer
		if not show_layer:
			continue
		any_visible = true

		var ratio: float = clampf(float(ls.get("ratio", 1.0)), 0.0, 1.0)
		var crack: float = 0.0
		if active and ratio <= WARD_LOW_RATIO:
			crack = lerpf(0.55, 1.0, clampf((WARD_LOW_RATIO - ratio) / WARD_LOW_RATIO, 0.0, 1.0))
		var crack_lvl: float = 0.0
		if active and ratio < 0.45:
			crack_lvl = clampf(((0.45 - ratio) / 0.45) * 0.90, 0.0, 0.90)
		var shatter_p: float = 0.0
		if shatter_active:
			var sdur: float = maxf(0.05, float(ls.get("shatter_duration", 0.44)))
			shatter_p = clampf(float(ls.get("shatter_elapsed", 0.0)) / sdur, 0.0, 1.0)

		var tint_c: Color = ls.get("color", _COLOR_WARD_DEFAULT) as Color
		var core_c: Color = tint_c.lerp(_COLOR_IVORY, 0.74)
		var tex_path: String = str(ls.get("texture_path", "")).strip_edges()
		if tex_path == "":
			tex_path = _resolve_ward_texture_path(str(ls.get("ward_id", "")), str(ls.get("style", "")))
		var shell_tex: Texture2D = _get_ward_texture_by_path(tex_path)

		# Balance stacked additive opacity so outermost shield reads crisply (0.92) while inner
		# layers stay distinct (0.76..0.85) without additive white-out blowup.
		var layer_op: float = 0.92
		if total_active > 1 and wi != outer_idx:
			var depth_from_outer: int = maxi(1, outer_idx - wi)
			layer_op = clampf(0.86 - float(depth_from_outer - 1) * 0.05, 0.74, 0.86)
		# FP-67 / SJ-12: taper the additive stack gently from 3 wards up (3 -> x0.92, 4 -> x0.84 on inner layers;
		# the outermost shell keeps most of its edge) so stacked wards stay readable instead of washing out white.
		if total_active >= 3:
			var stack_taper: float = clampf(1.0 - 0.08 * float(total_active - 2), 0.78, 1.0)
			layer_op *= (1.0 - (1.0 - stack_taper) * 0.4) if wi == outer_idx else stack_taper

		mat.set_shader_parameter("angle_rad", 0.0 if eff_reduced else float(ls.get("angle_rad", 0.0)))
		mat.set_shader_parameter("tint_color", tint_c)
		mat.set_shader_parameter("core_color", core_c)
		mat.set_shader_parameter("opacity", layer_op)
		mat.set_shader_parameter("absorb_pulse", clampf(float(ls.get("absorb_pulse", 0.0)), 0.0, 1.0))
		mat.set_shader_parameter("crack_amount", crack)
		mat.set_shader_parameter("crack_level", crack_lvl)
		mat.set_shader_parameter("crack_seed", float(ls.get("crack_seed", 1.7 + float(wi) * 2.13)))
		mat.set_shader_parameter("shatter_progress", shatter_p)
		mat.set_shader_parameter("colourblind_dashed", 1.0 if _colourblind else 0.0)
		mat.set_shader_parameter("reduced_motion", 1.0 if eff_reduced else 0.0)
		mat.set_shader_parameter("facing", facing_f)
		mat.set_shader_parameter("hit_uv", ls.get("hit_uv", Vector2(0.66 if side == "A" else 0.34, 0.50)) as Vector2)
		mat.set_shader_parameter("ripple_progress", clampf(float(ls.get("ripple_progress", 1.0)), 0.0, 1.0))
		mat.set_shader_parameter("ripple_strength", clampf(float(ls.get("ripple_strength", 0.0)), 0.0, 1.5))
		if shell_tex != null:
			mat.set_shader_parameter("shell_tex", shell_tex)
			mat.set_shader_parameter("use_shell_tex", 1.0)
		else:
			mat.set_shader_parameter("use_shell_tex", 0.0)

	# Keep backwards-compatible _ward_nodes[side]["node"] / ["mat"] aliased to outermost active (or slot 0).
	var alias_idx: int = outer_idx if outer_idx >= 0 else 0
	if alias_idx < layers.size():
		rec["node"] = (layers[alias_idx] as Dictionary)["node"]
		rec["mat"] = (layers[alias_idx] as Dictionary)["mat"]

	var raw_host: Variant = rec.get("host")
	if is_instance_valid(raw_host) and raw_host is Control:
		(raw_host as Control).visible = any_visible
	if any_visible:
		_layout_ward_ring(side)


func _layout_ward_ring(side: String) -> void:
	if not _ward_nodes.has(side):
		return
	var rec: Dictionary = _ward_nodes[side]
	var raw_host: Variant = rec.get("host")
	var layers_raw: Variant = rec.get("layers", [])
	if not is_instance_valid(raw_host) or not (layers_raw is Array):
		return
	var host: Control = raw_host as Control
	var layers: Array = layers_raw as Array
	var stack: Array = _ensure_ward_stack_slots(side)
	var hsz: Vector2 = host.size
	if hsz.x <= 1.0 or hsz.y <= 1.0:
		hsz = Vector2(228.0, 278.0)
	var scale_r: float = clampf(hsz.x / 228.0, 0.72, 1.20)
	var out_sign: float = 1.0 if side == "A" else -1.0
	# Painted 3:4 Song-Ming Spirit-Barrier standing boldly in front of the portrait's facing edge.
	var base_shield_h: float = hsz.y + roundf(42.0 * scale_r)
	var base_y: float = -roundf(21.0 * scale_r)

	var grow_px: float = 10.0 if hsz.x < 190.0 else 14.0
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode != null and pnode.size.x > 1.0 and pnode.size.y > 1.0:
		var gx: float = (hsz.x - pnode.size.x) * 0.5
		var gy: float = (hsz.y - pnode.size.y) * 0.5
		if gx >= 4.0 and gy >= 4.0:
			grow_px = minf(gx, gy)

	var eff_reduced: bool = _effective_reduced_motion()
	for wi in mini(layers.size(), stack.size()):
		var lrec: Dictionary = layers[wi] as Dictionary
		var raw_lrect: Variant = lrec.get("node")
		var raw_lmat: Variant = lrec.get("mat")
		if not is_instance_valid(raw_lrect):
			continue
		var rect: TextureRect = raw_lrect as TextureRect
		var mat: ShaderMaterial = raw_lmat as ShaderMaterial if is_instance_valid(raw_lmat) else null
		var fi: float = float(wi)
		var layer_h: float = roundf(base_shield_h * (1.0 + fi * 0.065))
		var layer_w: float = roundf(layer_h * 0.75)
		var extra_h: float = layer_h - base_shield_h
		var shield_sz := Vector2(layer_w, layer_h)
		var base_x: float = (hsz.x - roundf(layer_w * 0.44)) if side == "A" else (roundf(layer_w * 0.44) - layer_w)
		var x_offset: float = out_sign * fi * roundf(14.0 * scale_r)
		var shield_pos := Vector2(base_x + x_offset, base_y - roundf(extra_h * 0.5))
		rect.position = shield_pos
		rect.size = shield_sz
		rect.pivot_offset = shield_sz * 0.5

		# Snappy 140 ms shield spring squish/recoil on ward absorb!
		var ls: Dictionary = stack[wi] as Dictionary
		var sq_dur: float = float(ls.get("squish_duration", 0.0))
		if sq_dur > 0.001 and not eff_reduced:
			var sp: float = clampf(float(ls.get("squish_elapsed", 0.0)) / sq_dur, 0.0, 1.0)
			var env: float = sin(minf(1.0, sp * 3.0) * PI * 0.5) * exp(-sp * 4.2) * cos(sp * PI * 1.5)
			rect.scale = Vector2(1.0 - 0.10 * env, 1.0 + 0.06 * env)
		else:
			rect.scale = Vector2.ONE

		if is_instance_valid(mat):
			mat.set_shader_parameter("frame_size", shield_sz)
			mat.set_shader_parameter("border_grow_px", grow_px)


func _ward_crescent_arc_points(side: String, steps: int = 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var s: String = _norm_side(side)
	var shield_rect: Rect2 = _ward_shield_stage_rect(s)
	var n: int = maxi(4, steps)
	for i in range(n + 1):
		var yn: float = lerpf(-0.76, 0.76, float(i) / float(n))
		# Matches the measured luminous outer crescent arc of ward_spirit_barrier.webp (peak x=0.74 at y=0.5).
		var u_x: float = clampf(0.74 - 0.44 * yn * yn, 0.46, 0.76)
		var uv_x: float = u_x if s == "A" else (1.0 - u_x)
		var uv_y: float = 0.5 + yn * 0.5
		pts.append(Vector2(
			shield_rect.position.x + uv_x * shield_rect.size.x,
			shield_rect.position.y + uv_y * shield_rect.size.y
		))
	return pts


# ---------------------------------------------------------------------------
# Internal: Frame Stepping
# ---------------------------------------------------------------------------

func _step_wards(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	for side in ["A", "B"]:
		var stack: Array = _ensure_ward_stack_slots(side)
		var dirty: bool = false
		for raw_ls in stack:
			if not (raw_ls is Dictionary):
				continue
			var ls: Dictionary = raw_ls as Dictionary
			if bool(ls.get("active", false)):
				if not reduced:
					var rot_rad: float = deg_to_rad(float(ls.get("rot_deg_per_sec", DEFAULT_WARD_ROT_DEG_PER_SEC)))
					ls["angle_rad"] = fmod(float(ls.get("angle_rad", 0.0)) + rot_rad * delta, TAU)
					dirty = true
				var pulse: float = float(ls.get("absorb_pulse", 0.0))
				if pulse > 0.0:
					ls["absorb_pulse"] = maxf(0.0, pulse - delta * 3.6)
					dirty = true
				var r_str: float = float(ls.get("ripple_strength", 0.0))
				if r_str > 0.0:
					var r_el: float = float(ls.get("ripple_elapsed", 0.0)) + delta
					var r_dur: float = maxf(0.08, float(ls.get("ripple_duration", 0.38)))
					ls["ripple_elapsed"] = r_el
					var rp: float = clampf(r_el / r_dur, 0.0, 1.0)
					ls["ripple_progress"] = rp
					ls["ripple_strength"] = maxf(0.0, (0.45 if reduced else 1.0) * (1.0 - rp))
					if rp >= 1.0:
						ls["ripple_strength"] = 0.0
					dirty = true
				var sq_dur: float = float(ls.get("squish_duration", 0.0))
				if sq_dur > 0.0:
					var sq_el: float = float(ls.get("squish_elapsed", 0.0)) + delta
					ls["squish_elapsed"] = sq_el
					if sq_el >= sq_dur:
						ls["squish_duration"] = 0.0
						ls["squish_elapsed"] = 0.0
					dirty = true
			if bool(ls.get("shatter_active", false)):
				var el: float = float(ls.get("shatter_elapsed", 0.0)) + delta
				var sdur: float = maxf(0.05, float(ls.get("shatter_duration", 0.42)))
				ls["shatter_elapsed"] = el
				if el >= sdur:
					ls["shatter_active"] = false
					ls["shatter_elapsed"] = 0.0
				dirty = true
		if dirty:
			_sync_ward_summary_from_stack(side)
			_refresh_ward_visual(side)


func _step_pending_impacts(delta: float) -> Dictionary:
	if _pending_impacts.is_empty():
		return {"triggered": false, "post_dt": 0.0}
	var kept: Array[Dictionary] = []
	var triggered: bool = false
	var max_post_dt: float = 0.0
	var reduced: bool = _effective_reduced_motion()
	var allow_juice: bool = not reduced and _speed < 3.5

	for imp in _pending_impacts:
		var prev_delay: float = float(imp.get("delay_sec", 0.0))
		var rem: float = prev_delay - delta
		if rem > 0.0:
			imp["delay_sec"] = rem
			kept.append(imp)
			continue

		var post_dt: float = maxf(0.0, -rem)
		triggered = true
		max_post_dt = maxf(max_post_dt, post_dt)

		var t_side: String = str(imp.get("target_side", "B"))
		var dir_sign: float = float(imp.get("dir_sign", 1.0))
		var struck_dir: float = float(imp.get("struck_side_dir", -1.0))
		var tint: Color = imp.get("tint", _COLOR_BRASS) as Color
		var core_col: Color = imp.get("core_col", _COLOR_IVORY) as Color
		var target_pt: Vector2 = imp.get("target_pt", _portrait_hit_center(t_side)) as Vector2
		var is_ward_intercept: bool = bool(imp.get("ward_intercept", false))
		var t_ws: Dictionary = _ward_states.get(t_side, {}) as Dictionary
		var ward_still_active: bool = bool(t_ws.get("active", false))

		# 0. Exact-arrival Ward barrier ripple & deflected sparks when intercepted by an active Spirit-Barrier.
		if is_ward_intercept and ward_still_active:
			var srect_w: Rect2 = _ward_shield_stage_rect(t_side)
			var hit_y_norm: float = clampf((target_pt.y - srect_w.position.y) / maxf(1.0, srect_w.size.y), 0.18, 0.82)
			trigger_ward_absorb_at_y(t_side, hit_y_norm, target_pt, true)

		# 1. Impact-synced hit-stop (zero under reduced_motion or 4x).
		var hs_sec: float = float(imp.get("hit_stop_sec", 0.0))
		if allow_juice and hs_sec > 0.0:
			_hit_stop_remaining = maxf(_hit_stop_remaining, hs_sec)

		# 2. Impact-synced Duel Scroll shake (zero under reduced_motion or 4x; softened when blocked by Ward).
		var sh_px: float = float(imp.get("shake_px", 0.0)) * (0.45 if is_ward_intercept else 1.0)
		var sh_dur: float = float(imp.get("shake_dur", 0.22))
		if allow_juice and sh_px > 0.0:
			_trigger_shake(sh_px, sh_dur)

		# 3. Impact-synced defender knockback + damped recoil tilt (skipped when protected by Ward barrier).
		if not reduced and not is_ward_intercept:
			var rec_px: float = float(imp.get("recoil_px", 8.5))
			var tilt_d: float = float(imp.get("tilt_deg", 1.8))
			var rec_ms: int = int(imp.get("recoil_dur_ms", 260))
			if absf(rec_px) > 0.01 or absf(tilt_d) > 0.01:
				_trigger_portrait_recoil(t_side, dir_sign * rec_px, dir_sign * tilt_d, 0, rec_ms, post_dt, true)

		# 4. Impact-synced directional portrait hit-flash (skipped when protected by Ward barrier).
		if bool(imp.get("should_flash", false)) and not is_ward_intercept:
			var f_ok: bool = bool(imp.get("flash_allowed", false)) and not reduced
			_trigger_portrait_hit_flash(t_side, tint, f_ok, struck_dir)
		var hg_str: float = float(imp.get("hero_glow_strength", 0.0))
		if hg_str > 0.01:
			_trigger_portrait_hero_glow(t_side, tint, maxf(0.18, float(imp.get("hero_glow_dur", 0.36))), hg_str)

		# 5. Tier-C Impact Climax Flipbook (Tier-2 imp_*.webp -> 340*scale_r / Tier-3 t3_<art_id>.webp ->
		#    colossal min(490*scale_r, stage_h*0.94) in BLEND_MODE_ADD) replaces generic bloom cleanly when present.
		var imp_tier: int = int(imp.get("tier", 0))
		var imp_scale_r: float = clampf(_portrait_scale_ratio(t_side), 0.72, 1.25)
		var stage_h_imp: float = maxf(240.0, _stage_size().y)
		var imp_fb_path: String = str(imp.get("impact_flipbook", "")).strip_edges()
		var spawned_imp_fb: bool = false
		if imp_fb_path != "" and _load_flipbook_texture(imp_fb_path) != null:
			var fb_sz_base: float = 490.0 if imp_tier >= 3 else (340.0 if imp_tier == 2 else 185.0)
			var fb_max_sz: float = (stage_h_imp * 0.94) if imp_tier >= 3 else maxf(340.0 * imp_scale_r, stage_h_imp * 0.90)
			var fb_dur_ms: int = 820 if imp_tier >= 3 else 640
			var imp_fb_cfg := {
				"path": imp_fb_path,
				"cols": 4,
				"rows": 4,
				"duration_ms": fb_dur_ms,
				"size_px": fb_sz_base,
				"max_size_px": fb_max_sz,
				"behind_portrait": false,
				"keep_natural_color": not _colourblind,
				"anchor_pos": target_pt,
				"node_name": "VfxImpactFlipbook",
				"opacity": 0.96,
				"additive": true,
				"initial_elapsed": post_dt,
				"skip_first_step": true,
			}
			var fb_imp_res: Dictionary = _spawn_flipbook_beat(imp_fb_cfg, t_side, imp_tier, tint, 0.0, 0.0)
			spawned_imp_fb = bool(fb_imp_res.get("ok", false))

		if not spawned_imp_fb:
			var b_sz: float = float(imp.get("bloom_size", 135.0))
			var b_op: float = float(imp.get("bloom_opacity", 0.58))
			var b_ms: int = int(imp.get("bloom_ms", 280))
			if b_sz > 1.0 and b_op > 0.005:
				_spawn_impact_bloom(target_pt, tint, core_col, b_sz, 0.0, b_ms, b_op, 0.0, Vector2.ZERO, 7, {}, post_dt, true)

		# 5b. Layer exact signature.impact_style secondary finisher (x_cleave, earth_fissure, ink_ring_ripple,
		#     shatter_burst, vortex_implosion, seal_stamp, radial_bloom) on arrival!
		var imp_style: String = str(imp.get("impact_style", "")).strip_edges()
		if imp_style != "":
			var imp_shadow: Color = imp.get("shadow_col", _COLOR_INK_BG.lerp(tint, 0.30)) as Color
			_spawn_impact_style_finisher(
				imp_style,
				target_pt,
				t_side,
				dir_sign,
				tint,
				core_col,
				imp_shadow,
				imp_tier,
				float(imp.get("s_eff", 1.0)),
				float(imp.get("energy_boost", 1.0)),
				str(imp.get("prop_id", "")),
				post_dt
			)

		# 6. Stage Twilight Spotlight Dim (Tier-2 impact: 0.20 alpha for 280 ms) +
		#    Colossal Full-Stage Shockwave Ring (Tier-3: 780*scale_r golden/elemental ripple across Clash Stage!) +
		#    Anime/Donghua Sumi-Gold Impact-Frame Flash (55 ms warm ivory-gold 0.34 alpha, disabled under reduced_motion).
		if imp_tier == 2:
			_trigger_spotlight_dim(0.20, _scale_beat_ms(280), 0.45)
		elif imp_tier >= 3:
			_trigger_impact_flash(55, 0.34)
			trigger_camera_focus(target_pt, 1.045, 0.28, 0.42)

		if imp_tier >= 2 and not bool(imp.get("no_shock_veil", false)):
			var veil_diam: float = (340.0 * imp_scale_r) if imp_tier == 2 else (780.0 * imp_scale_r)
			var veil_rings: float = 2.0 if imp_tier == 2 else 3.0
			var veil_thick: float = 0.052 if imp_tier == 2 else 0.056
			var veil_op: float = 0.34 if reduced else (0.76 if imp_tier == 2 else 0.92)
			var veil_ms: int = int(imp.get("shock_veil_ms", 420 if imp_tier == 2 else 540))
			_spawn_ink_ring(
				target_pt,
				target_pt,
				tint.lerp(core_col, 0.30),
				core_col,
				veil_diam,
				veil_rings,
				veil_thick,
				0.0,
				veil_ms,
				veil_op,
				post_dt,
				true
			)

	_pending_impacts = kept
	return {"triggered": triggered, "post_dt": max_post_dt}


func _step_beats(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for beat in _active_beats:
		if bool(beat.get("skip_first_step", false)):
			beat.erase("skip_first_step")
			kept.append(beat)
			continue
		var step_dt: float = delta
		var delay_rem: float = float(beat.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				beat["delay"] = delay_rem - step_dt
				kept.append(beat)
				continue
			step_dt -= delay_rem
			beat["delay"] = 0.0
			var nd_d: CanvasItem = beat.get("node") as CanvasItem
			if is_instance_valid(nd_d):
				nd_d.visible = true
			var sp_d: CanvasItem = beat.get("sprite_node") as CanvasItem
			if is_instance_valid(sp_d):
				sp_d.visible = true
		var el: float = float(beat.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(beat.get("duration", 0.28)))
		beat["elapsed"] = el
		if el >= dur:
			_detach_and_free(beat.get("node") as Node)
			_detach_and_free(beat.get("sprite_node") as Node)
			continue
		_apply_beat_visual(beat, clampf(el / dur, 0.0, 1.0))
		kept.append(beat)
	_active_beats = kept
	if not _pending_clashes.is_empty():
		var clashes: Array[Dictionary] = _pending_clashes.duplicate()
		_pending_clashes.clear()
		for cl in clashes:
			_play_mid_stage_clash(
				cl["pos"] as Vector2,
				cl["col_a"] as Color,
				cl["col_b"] as Color,
				bool(cl.get("is_tier3", false))
			)


func _apply_beat_visual(beat: Dictionary, p: float) -> void:
	var btype: String = str(beat.get("type", "ribbon"))
	var reduced: bool = _effective_reduced_motion()
	if btype == "ribbon":
		var mat: ShaderMaterial = beat.get("mat") as ShaderMaterial
		if is_instance_valid(mat):
			var base_op: float = float(beat.get("opacity", 0.92))
			if reduced:
				mat.set_shader_parameter("head_t", 1.05)
				mat.set_shader_parameter("tail_t", -0.05)
				mat.set_shader_parameter("opacity", base_op * _fade_envelope(p, 0.20, 0.72))
			else:
				var win: float = float(beat.get("window_len", 0.60))
				# Lead tip accelerates swiftly across [0..0.62], tail sweeps cleanly through to 1.04.
				var head_t: float = lerpf(0.02, 1.32, _ease_out_cubic(minf(1.0, p / 0.68)))
				var tail_t: float = lerpf(-win, 1.04, _ease_in_out_quad(clampf((p - 0.14) / 0.86, 0.0, 1.0)))
				var fade_tail: float = 1.0 - smoothstep_f(0.84, 1.0, p)
				mat.set_shader_parameter("head_t", head_t)
				mat.set_shader_parameter("tail_t", tail_t)
				mat.set_shader_parameter("opacity", base_op * fade_tail)
	elif btype == "ring":
		var rmat: ShaderMaterial = beat.get("mat") as ShaderMaterial
		if is_instance_valid(rmat):
			var rp: float = clampf(1.0 - p, 0.01, 0.99) if bool(beat.get("reverse", false)) else p
			rmat.set_shader_parameter("progress", rp)
		var rect: Control = beat.get("node") as Control
		if is_instance_valid(rect):
			var p0: Vector2 = beat["from"] as Vector2
			var p1: Vector2 = beat["to"] as Vector2
			var pos: Vector2 = p0.lerp(p1, _ease_out_cubic(p))
			var sz: Vector2 = beat["size"] as Vector2
			rect.position = pos - sz * 0.5
	elif btype == "motes":
		var canvas: _InkMoteCanvas = beat.get("node") as _InkMoteCanvas
		if is_instance_valid(canvas):
			canvas.progress = p
			canvas.queue_redraw()
	elif btype == "flipbook":
		var fmat: ShaderMaterial = beat.get("mat") as ShaderMaterial
		if is_instance_valid(fmat):
			var f_base_op: float = float(beat.get("base_opacity", 0.96))
			if reduced:
				fmat.set_shader_parameter("progress", lerpf(0.42, 0.56, p))
				fmat.set_shader_parameter("opacity", f_base_op * _fade_envelope(p, 0.22, 0.72))
			else:
				fmat.set_shader_parameter("progress", p)
				fmat.set_shader_parameter("opacity", f_base_op)
	elif btype == "fissure" or btype == "blade_arc" or btype == "qi_beam" or btype == "aura_column" or btype == "dao_array":
		var smat: ShaderMaterial = beat.get("mat") as ShaderMaterial
		if is_instance_valid(smat):
			smat.set_shader_parameter("progress", p)
	elif btype == "ko_static_flash":
		var kf_nd: Control = beat.get("node") as Control
		if is_instance_valid(kf_nd):
			var kf_peak: float = float(beat.get("peak_alpha", 0.36))
			var kf_a: float = kf_peak * _fade_envelope(p, 0.14, 0.58)
			kf_nd.modulate = Color(1.0, 1.0, 1.0, kf_a)
	elif btype == "dao_focal_emblem":
		var emb: Control = beat.get("node") as Control
		if is_instance_valid(emb):
			var peak_a: float = float(beat.get("peak_alpha", 0.55))
			var emb_col: Color = beat.get("tint", Color.WHITE) as Color
			var env_a: float = _fade_envelope(p, 0.22, 0.62) * peak_a
			var lock_s: float = 1.0 if reduced else lerpf(0.68, 1.04, _ease_out_cubic(minf(1.0, p / 0.28)))
			emb.scale = Vector2(lock_s, lock_s)
			emb.modulate = Color(emb_col.r, emb_col.g, emb_col.b, env_a)
	elif btype == "impact_bloom":
		var imat: ShaderMaterial = beat.get("mat") as ShaderMaterial
		if is_instance_valid(imat):
			imat.set_shader_parameter("progress", p)
		var irect: Control = beat.get("node") as Control
		if is_instance_valid(irect):
			var isz: Vector2 = beat["size"] as Vector2
			if beat.has("path_kind") or (beat.has("p0") and beat.has("ctrl") and beat.has("p1")):
				# Mode 2: Traveling Projectile Light Halo riding right behind the bolt (quad/cubic/spiral/ricochet)!
				var hsample: Dictionary = _eval_bolt_path(beat, p, reduced)
				var hpos: Vector2 = hsample["pos"] as Vector2
				var htan: Vector2 = hsample["tan"] as Vector2
				irect.pivot_offset = isz * 0.5
				irect.position = hpos - isz * 0.5
				irect.rotation = htan.angle()
			else:
				var ic: Vector2 = beat.get("center", Vector2.ZERO) as Vector2
				irect.pivot_offset = isz * 0.5
				irect.position = ic - isz * 0.5
				if float(beat.get("mode", 0.0)) < 0.5 and not reduced:
					var pop_s: float = lerpf(0.76, 1.08, _ease_out_cubic(minf(1.0, p / 0.20)))
					irect.scale = Vector2(pop_s, pop_s)
				else:
					irect.scale = Vector2.ONE
	elif btype == "art_pip":
		var pip: Control = beat.get("node") as Control
		if is_instance_valid(pip):
			var bp: Vector2 = beat.get("base_pos", Vector2.ZERO) as Vector2
			var lift_y: float = 0.0 if reduced else (-10.0 * _ease_out_cubic(p))
			var alpha_p: float = _fade_envelope(p, 0.16, 0.72)
			pip.position = bp + Vector2(0.0, lift_y)
			pip.modulate = Color(1.0, 1.0, 1.0, alpha_p)
	elif btype == "trib_bolt_pillar":
		var bolt_nd: Control = beat.get("node") as Control
		if is_instance_valid(bolt_nd):
			var btint: Color = beat.get("tint", Color.WHITE) as Color
			var bop: float = float(beat.get("opacity", 0.94))
			if reduced:
				bolt_nd.scale = Vector2.ONE
				bolt_nd.modulate = Color(btint.r, btint.g, btint.b, bop * 0.72 * _fade_envelope(p, 0.18, 0.66))
			else:
				var slam_y: float = _ease_out_cubic(minf(1.0, p / 0.22))
				var sx: float = lerpf(1.22, 0.48, clampf((p - 0.24) / 0.76, 0.0, 1.0)) if p > 0.24 else lerpf(0.65, 1.22, slam_y)
				var alpha_b: float = bop * (1.0 - smoothstep_f(0.55, 1.0, p)) * smoothstep_f(0.0, 0.06, p)
				bolt_nd.scale = Vector2(sx, maxf(0.08, slam_y))
				bolt_nd.modulate = Color(btint.r, btint.g, btint.b, alpha_b)
	elif btype == "trib_seal_burst":
		var seal_nd: Control = beat.get("node") as Control
		if is_instance_valid(seal_nd):
			var stint: Color = beat.get("tint", Color.WHITE) as Color
			var sop: float = float(beat.get("opacity", 0.96))
			var scl_f: float = 1.0 if reduced else lerpf(0.45, 1.45, _ease_out_cubic(p))
			var rot_f: float = 0.0 if reduced else (0.85 * _ease_out_cubic(p))
			var alpha_s: float = sop * _fade_envelope(p, 0.12, 0.58)
			seal_nd.scale = Vector2(scl_f, scl_f)
			seal_nd.rotation = rot_f
			seal_nd.modulate = Color(stint.r, stint.g, stint.b, alpha_s)
	elif btype == "companion_strike":
		var cs_nd: Control = beat.get("node") as Control
		if is_instance_valid(cs_nd):
			var csz: Vector2 = beat.get("size", Vector2(224.0, 112.0)) as Vector2
			var ctint: Color = beat.get("tint", Color.WHITE) as Color
			var p0_c: Vector2 = beat.get("p0", Vector2.ZERO) as Vector2
			var ctrl_c: Vector2 = beat.get("ctrl", Vector2.ZERO) as Vector2
			var p1_c: Vector2 = beat.get("p1", Vector2.ZERO) as Vector2
			if reduced:
				cs_nd.position = p1_c - csz * 0.5
				cs_nd.scale = Vector2.ONE
				cs_nd.rotation = 0.0
				cs_nd.modulate = Color(ctint.r, ctint.g, ctint.b, _fade_envelope(p, 0.18, 0.64) * 0.85)
			else:
				var tp: float = _ease_out_cubic(minf(1.0, p / 0.84))
				var q0: Vector2 = p0_c.lerp(ctrl_c, tp)
				var q1: Vector2 = ctrl_c.lerp(p1_c, tp)
				var cur_p: Vector2 = q0.lerp(q1, tp)
				var tan_c: Vector2 = (q1 - q0)
				cs_nd.pivot_offset = csz * 0.5
				cs_nd.position = cur_p - csz * 0.5
				if tan_c.length_squared() > 1.0:
					var dir_s_c: float = float(beat.get("dir_sign", 1.0))
					var base_ang: float = tan_c.angle() if dir_s_c >= 0.0 else (tan_c.angle() - PI)
					cs_nd.rotation = clampf(wrapf(base_ang, -PI, PI), -0.45, 0.45)
				var sx_c: float = lerpf(0.86, 1.14, sin(minf(1.0, p / 0.84) * PI))
				var sy_c: float = lerpf(1.04, 0.92, sin(minf(1.0, p / 0.84) * PI))
				cs_nd.scale = Vector2(sx_c, sy_c)
				var ca: float = _fade_envelope(p, 0.10, 0.74) * 0.96
				cs_nd.modulate = Color(ctint.r, ctint.g, ctint.b, ca)
	elif btype == "afterimage":
		var ai_nd: Control = beat.get("node") as Control
		if is_instance_valid(ai_nd):
			var sp0: Vector2 = beat.get("start_pos", Vector2.ZERO) as Vector2
			var dr: Vector2 = beat.get("drift", Vector2.ZERO) as Vector2
			var atint: Color = beat.get("tint", Color.WHITE) as Color
			var a0: float = float(beat.get("start_alpha", 0.38))
			ai_nd.position = sp0 + dr * _ease_out_cubic(p)
			ai_nd.modulate = Color(atint.r, atint.g, atint.b, a0 * (1.0 - p))
	elif btype == "pb_seal_half":
		var sh_nd: Control = beat.get("node") as Control
		if is_instance_valid(sh_nd):
			var sc0: Vector2 = beat.get("start_center", Vector2.ZERO) as Vector2
			var svel: Vector2 = beat.get("vel", Vector2.ZERO) as Vector2
			var ssz: Vector2 = beat.get("size", Vector2(88.0, 66.0)) as Vector2
			var st_c: Color = beat.get("tint", _COLOR_BRASS_INNER) as Color
			var travel_m: float = 0.25 if reduced else 1.0
			var pos_h: Vector2 = sc0 + svel * _ease_out_cubic(p) * travel_m + Vector2(0.0, 42.0 * p * p * travel_m)
			sh_nd.pivot_offset = ssz * 0.5
			sh_nd.position = pos_h - ssz * 0.5
			sh_nd.rotation_degrees = 0.0 if reduced else (float(beat.get("spin_deg", 0.0)) * p)
			sh_nd.modulate = Color(st_c.r, st_c.g, st_c.b, (1.0 - smoothstep_f(0.30, 1.0, p)) * 0.96)
	elif btype == "energy_bolt":
		var bmat: ShaderMaterial = beat.get("mat") as ShaderMaterial
		if is_instance_valid(bmat):
			bmat.set_shader_parameter("progress", p)
		var bsample: Dictionary = _eval_bolt_path(beat, p, reduced)
		var bpos: Vector2 = bsample["pos"] as Vector2
		var tan_v: Vector2 = bsample["tan"] as Vector2
		var old_pos: Vector2 = beat.get("prev_pos", bpos) as Vector2
		var vel: Vector2 = bpos - old_pos
		var rot_angle: float = vel.angle() if (not reduced and vel.length_squared() >= 0.04) else tan_v.angle()
		beat["prev_pos"] = bpos
		var is_ward_hit: bool = bool(beat.get("ward_intercept", false))
		var flight_dir := Vector2(cos(rot_angle), sin(rot_angle))
		var scl_s: float = lerpf(0.74, 1.04, _ease_out_cubic(minf(1.0, p / 0.14)))
		if p > 0.80:
			scl_s = (
				lerpf(1.04, 0.90, clampf((p - 0.80) / 0.20, 0.0, 1.0))
				if is_ward_hit
				else lerpf(1.04, 1.14, clampf((p - 0.80) / 0.20, 0.0, 1.0))
			)
		var brect: Control = beat.get("node") as Control
		if is_instance_valid(brect):
			var bsz: Vector2 = beat["size"] as Vector2
			var bolt_pullback: Vector2 = (flight_dir * (bsz.x * 0.22 * scl_s)) if is_ward_hit else Vector2.ZERO
			brect.pivot_offset = bsz * 0.5
			brect.position = (bpos - bolt_pullback) - bsz * 0.5
			brect.rotation = rot_angle
			brect.scale = Vector2(scl_s, scl_s)
		var srect: Control = beat.get("sprite_node") as Control
		var smat_p: ShaderMaterial = beat.get("sprite_mat") as ShaderMaterial
		if is_instance_valid(srect):
			var ssz: Vector2 = beat.get("sprite_size", Vector2(114.0, 57.0)) as Vector2
			var stretch_x: float = 1.0 if reduced else clampf(1.0 + vel.length() * 0.0045, 1.0, 1.18)
			# Projectile bright tip sits at x=85% of sprite; pull center back by 28% width on ward hit
			# so the tip collides DEAD on the painted Spirit-Barrier wall without poking into the portrait.
			var tip_pullback: Vector2 = (flight_dir * (ssz.x * 0.28 * scl_s * stretch_x)) if is_ward_hit else Vector2.ZERO
			srect.pivot_offset = ssz * 0.5
			srect.position = (bpos - tip_pullback) - ssz * 0.5
			srect.rotation = rot_angle
			srect.scale = Vector2(scl_s * stretch_x, scl_s / sqrt(stretch_x))
		if is_instance_valid(smat_p):
			var env_sp: float = _fade_envelope(p, 0.08, 0.76 if is_ward_hit else 0.82) * float(beat.get("base_opacity", 0.96))
			smat_p.set_shader_parameter("time_s", float(beat.get("elapsed", 0.0)))
			smat_p.set_shader_parameter("shimmer", 0.0 if reduced else 0.24)
			smat_p.set_shader_parameter("alpha_scale", env_sp)
		# Mid-Stage Qi Clash detection: opposing projectiles crossing mid-stage within 0.26 s (0.45 s cooldown).
		if not reduced and p >= 0.15 and p <= 0.82 and not bool(beat.get("crossed_mid", false)):
			var mid_x: float = _stage_size().x * 0.5
			if absf(bpos.x - mid_x) <= 62.0:
				beat["crossed_mid"] = true
				var c_s: String = _norm_side(str(beat.get("caster_side", "A")))
				var opp_s: String = "B" if c_s == "A" else "A"
				var my_col: Color = beat.get("mid_col", _COLOR_BRASS) as Color
				var my_tier: int = int(beat.get("tier", 0))
				_mid_stage_crossings[c_s] = {"t_sec": _visual_clock_sec, "pos": bpos, "color": my_col, "tier": my_tier}
				var opp_rec: Dictionary = _mid_stage_crossings.get(opp_s, {}) as Dictionary
				if not opp_rec.is_empty():
					var dt_cross: float = absf(_visual_clock_sec - float(opp_rec.get("t_sec", -99.0)))
					if dt_cross <= 0.26 and (_visual_clock_sec - _last_clash_sec) >= 0.45:
						_last_clash_sec = _visual_clock_sec
						var clash_pos: Vector2 = bpos.lerp(opp_rec.get("pos", bpos) as Vector2, 0.5)
						var col_a: Color = my_col if c_s == "A" else (opp_rec.get("color", _COLOR_BRASS) as Color)
						var col_b: Color = my_col if c_s == "B" else (opp_rec.get("color", _COLOR_BRASS) as Color)
						var opp_tier: int = int(opp_rec.get("tier", 0))
						var clash_t3: bool = my_tier >= 3 or opp_tier >= 3
						_mid_stage_crossings["A"] = {}
						_mid_stage_crossings["B"] = {}
						_pending_clashes.append({"pos": clash_pos, "col_a": col_a, "col_b": col_b, "is_tier3": clash_t3})


static func _sample_spiral_pos(
	orbit_center: Vector2,
	target_pt: Vector2,
	radius_start: float,
	start_angle: float,
	sweep_rad: float,
	y_scale: float,
	u: float
) -> Vector2:
	var ang: float = start_angle + sweep_rad * u
	var rad: float = radius_start * pow(maxf(0.0, 1.0 - u), 0.82)
	var c_now: Vector2 = orbit_center.lerp(target_pt, clampf(u * 1.15, 0.0, 1.0))
	return c_now + Vector2(cos(ang) * rad, sin(ang) * rad * y_scale)


static func _eval_bolt_path(beat: Dictionary, p: float, reduced: bool) -> Dictionary:
	var kind: String = str(beat.get("path_kind", "quad"))
	if kind == "cubic":
		var bp0: Vector2 = beat["p0"] as Vector2
		var bc1: Vector2 = beat["c1"] as Vector2
		var bc2: Vector2 = beat["c2"] as Vector2
		var bp3: Vector2 = beat["p3"] as Vector2
		var uc: float = 0.62 if reduced else (1.0 - pow(1.0 - clampf(p / 0.88, 0.0, 1.0), 1.55))
		var inv: float = 1.0 - uc
		var pos_c: Vector2 = (
			(inv * inv * inv) * bp0
			+ (3.0 * inv * inv * uc) * bc1
			+ (3.0 * inv * uc * uc) * bc2
			+ (uc * uc * uc) * bp3
		)
		var tan_c: Vector2 = (
			(3.0 * inv * inv) * (bc1 - bp0)
			+ (6.0 * inv * uc) * (bc2 - bc1)
			+ (3.0 * uc * uc) * (bp3 - bc2)
		)
		if tan_c.length_squared() < 0.001:
			tan_c = bp3 - bp0
		if tan_c.length_squared() < 0.001:
			tan_c = Vector2.RIGHT
		return {"pos": pos_c, "tan": tan_c}
	if kind == "spiral":
		var oc: Vector2 = beat["orbit_center"] as Vector2
		var tp: Vector2 = beat["target_pt"] as Vector2
		var r0: float = float(beat.get("radius_start", 140.0))
		var ang0: float = float(beat.get("start_angle", 0.0))
		var sweep: float = float(beat.get("sweep_rad", TAU * 0.72))
		var y_sc: float = float(beat.get("y_scale", 0.78))
		if reduced:
			var start_calm: Vector2 = oc + Vector2(cos(ang0) * r0 * 0.45, sin(ang0) * r0 * 0.45 * y_sc)
			var pos_sr: Vector2 = start_calm.lerp(tp, 0.65)
			var tan_sr: Vector2 = tp - start_calm
			if tan_sr.length_squared() < 0.001:
				tan_sr = Vector2.RIGHT
			return {"pos": pos_sr, "tan": tan_sr}
		var us: float = 1.0 - pow(1.0 - clampf(p / 0.90, 0.0, 1.0), 1.35)
		var pos_s: Vector2 = _sample_spiral_pos(oc, tp, r0, ang0, sweep, y_sc, us)
		var u_lo: float = maxf(0.0, us - 0.005)
		var u_hi: float = minf(1.0, us + 0.005)
		var tan_s: Vector2 = (
			_sample_spiral_pos(oc, tp, r0, ang0, sweep, y_sc, u_hi)
			- _sample_spiral_pos(oc, tp, r0, ang0, sweep, y_sc, u_lo)
		)
		if tan_s.length_squared() < 0.0001:
			tan_s = tp - pos_s
		if tan_s.length_squared() < 0.0001:
			tan_s = Vector2(cos(ang0 + sweep), sin(ang0 + sweep))
		return {"pos": pos_s, "tan": tan_s}
	if kind == "ricochet":
		var rp0: Vector2 = beat["p0"] as Vector2
		var rb: Vector2 = beat["bounce_pt"] as Vector2
		var rp1: Vector2 = beat["p1"] as Vector2
		var bf: float = clampf(float(beat.get("bounce_frac", 0.48)), 0.22, 0.78)
		if reduced:
			var pos_rr: Vector2 = rb.lerp(rp1, 0.62)
			var tan_rr: Vector2 = rp1 - rb
			if tan_rr.length_squared() < 0.001:
				tan_rr = rp1 - rp0
			if tan_rr.length_squared() < 0.001:
				tan_rr = Vector2.RIGHT
			return {"pos": pos_rr, "tan": tan_rr}
		var ur: float = clampf(p / 0.90, 0.0, 1.0)
		if ur <= bf:
			var s1: float = clampf(ur / bf, 0.0, 1.0)
			var pos1: Vector2 = rp0.lerp(rb, s1)
			var tan1: Vector2 = rb - rp0
			if tan1.length_squared() < 0.001:
				tan1 = rp1 - rp0
			if tan1.length_squared() < 0.001:
				tan1 = Vector2.RIGHT
			return {"pos": pos1, "tan": tan1}
		var s2: float = clampf((ur - bf) / maxf(0.05, 1.0 - bf), 0.0, 1.0)
		var pos2: Vector2 = rb.lerp(rp1, s2)
		var tan2: Vector2 = rp1 - rb
		if tan2.length_squared() < 0.001:
			tan2 = rp1 - rp0
		if tan2.length_squared() < 0.001:
			tan2 = Vector2.RIGHT
		return {"pos": pos2, "tan": tan2}

	# Default: quadratic Bézier ("quad").
	var qp0: Vector2 = beat["p0"] as Vector2
	var qctrl: Vector2 = beat["ctrl"] as Vector2
	var qp1: Vector2 = beat["p1"] as Vector2
	var uq: float = 0.62 if reduced else (1.0 - pow(1.0 - clampf(p / 0.88, 0.0, 1.0), 1.65))
	var qq0: Vector2 = qp0.lerp(qctrl, uq)
	var qq1: Vector2 = qctrl.lerp(qp1, uq)
	var pos_q: Vector2 = qq0.lerp(qq1, uq)
	var tan_q: Vector2 = 2.0 * (1.0 - uq) * (qctrl - qp0) + 2.0 * uq * (qp1 - qctrl)
	if tan_q.length_squared() < 0.001:
		tan_q = qp1 - qp0
	if tan_q.length_squared() < 0.001:
		tan_q = Vector2.RIGHT
	return {"pos": pos_q, "tan": tan_q}


func _step_props(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for prop in _active_props:
		var step_dt: float = delta
		var delay_rem: float = float(prop.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				prop["delay"] = delay_rem - step_dt
				kept.append(prop)
				continue
			step_dt -= delay_rem
			prop["delay"] = 0.0
			var nd_p: CanvasItem = prop.get("node") as CanvasItem
			if is_instance_valid(nd_p):
				nd_p.visible = true
		var el: float = float(prop.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(prop.get("duration", 0.45)))
		prop["elapsed"] = el
		if el >= dur:
			_detach_and_free(prop.get("node") as Node)
			continue
		_apply_prop_visual(prop, clampf(el / dur, 0.0, 1.0), step_dt)
		kept.append(prop)
	_active_props = kept


func _apply_prop_visual(prop: Dictionary, p: float, _dt: float) -> void:
	var rect: TextureRect = prop.get("node") as TextureRect
	var mat: ShaderMaterial = prop.get("mat") as ShaderMaterial
	if not is_instance_valid(rect):
		return
	var sz: Vector2 = prop.get("size", Vector2(64.0, 64.0)) as Vector2
	var mode: String = str(prop.get("mode", "petal_vortex"))
	var reduced: bool = _effective_reduced_motion()
	var base_op: float = float(prop.get("opacity", 0.96))
	var rim_base: float = float(prop.get("rim_base", 0.75))

	var pos: Vector2 = prop.get("cur_pos", Vector2.ZERO) as Vector2
	var rot: float = float(prop.get("cur_rot", 0.0))
	var scl := Vector2.ONE
	var dissolve: float = 0.0
	var rim_s: float = rim_base
	var alpha_op: float = base_op

	match mode:
		"talisman_arc":
			var p0: Vector2 = prop["p0"] as Vector2
			var ctrl: Vector2 = prop["ctrl"] as Vector2
			var p1: Vector2 = prop["p1"] as Vector2
			var fan_rot: float = float(prop.get("fan_rot", 0.0))
			var lock_rot: float = float(prop.get("lock_rot", 0.0))
			var spin_turns: float = float(prop.get("spin_turns", 1.0))
			if reduced:
				pos = p1
				rot = lock_rot
				alpha_op = base_op * smoothstep_f(0.0, 0.16, p)
				dissolve = clampf((p - 0.56) / 0.44, 0.0, 1.0)
				rim_s = rim_base * (1.0 + 0.35 * sin(p * PI))
			elif p < 0.16:
				var u0: float = _ease_out_cubic(p / 0.16)
				pos = p0
				rot = fan_rot
				scl = Vector2.ONE * lerpf(0.45, 1.02, u0)
				alpha_op = base_op * clampf(p / 0.08, 0.0, 1.0)
			elif p < 0.56:
				var u1: float = _ease_in_out_quad((p - 0.16) / 0.40)
				var q0: Vector2 = p0.lerp(ctrl, u1)
				var q1: Vector2 = ctrl.lerp(p1, u1)
				pos = q0.lerp(q1, u1)
				rot = lerpf(fan_rot, lock_rot + spin_turns * TAU, u1)
				scl = Vector2.ONE * (1.0 + 0.08 * sin(u1 * PI))
			elif p < 0.68:
				var u2: float = (p - 0.56) / 0.12
				pos = p1
				rot = lock_rot
				scl = Vector2.ONE * (1.0 + 0.14 * sin(u2 * PI))
				rim_s = rim_base + 0.78 * sin(u2 * PI)
			else:
				var u3: float = clampf((p - 0.68) / 0.32, 0.0, 1.0)
				pos = p1 + Vector2(0.0, -14.0 * u3)
				rot = lock_rot
				dissolve = u3
				rim_s = rim_base + 0.55 * (1.0 - u3)

		"petal_stream":
			var sp0: Vector2 = prop["p0"] as Vector2
			var sctrl: Vector2 = prop["ctrl"] as Vector2
			var sp1: Vector2 = prop["p1"] as Vector2
			var sp_amp: float = float(prop.get("spiral_amp", 22.0)) * (0.20 if reduced else 1.0)
			var sp_turns: float = float(prop.get("spiral_turns", 1.8))
			var fl_freq_s: float = float(prop.get("flutter_freq", 2.0))
			var ph_s: float = float(prop.get("phase", 0.0))
			var u_s: float = 0.55 if reduced else clampf(p, 0.0, 1.0)
			var sq0: Vector2 = sp0.lerp(sctrl, u_s)
			var sq1: Vector2 = sctrl.lerp(sp1, u_s)
			var base_p: Vector2 = sq0.lerp(sq1, u_s)
			var tang: Vector2 = 2.0 * (1.0 - u_s) * (sctrl - sp0) + 2.0 * u_s * (sp1 - sctrl)
			if tang.length_squared() < 0.001:
				tang = sp1 - sp0
			var perp: Vector2 = Vector2(-tang.y, tang.x).normalized()
			var spiral_off: float = sin(u_s * TAU * sp_turns + ph_s) * sp_amp * sin(u_s * PI)
			pos = base_p + perp * spiral_off
			rot = tang.angle() + sin(u_s * TAU * fl_freq_s + ph_s) * 0.72
			var pop_s: float = lerpf(0.45, 1.0, _ease_out_cubic(minf(1.0, p / 0.16)))
			var flip_s: float = 1.0 if reduced else (0.52 + 0.48 * absf(cos(p * TAU * fl_freq_s + ph_s)))
			scl = Vector2(pop_s * flip_s, pop_s)
			alpha_op = base_op * smoothstep_f(0.0, 0.12, p)
			dissolve = clampf((p - 0.78) / 0.22, 0.0, 1.0)
			rim_s = rim_base * (0.90 + 0.45 * sin(p * PI))

		"petal_vortex":
			var center: Vector2 = prop["center"] as Vector2
			var base_ang: float = float(prop.get("base_ang", 0.0))
			var r0: float = float(prop.get("r0", 16.0))
			var r1: float = float(prop.get("r1", 72.0))
			var orbit_spd: float = float(prop.get("orbit_speed", 2.4)) * (0.20 if reduced else 1.0)
			var rise_px: float = float(prop.get("rise_px", 96.0)) * (0.28 if reduced else 1.0)
			var fl_freq: float = float(prop.get("flutter_freq", 1.8))
			var fl_amp: float = float(prop.get("flutter_amp", 10.0)) * (0.15 if reduced else 1.0)
			var phase: float = float(prop.get("phase", 0.0))
			var rad: float = lerpf(r0, r1, _ease_out_cubic(p))
			var cur_ang: float = base_ang + orbit_spd * p
			var sway: float = sin(p * TAU * fl_freq + phase) * fl_amp
			pos = center + Vector2(cos(cur_ang) * rad + sway, sin(cur_ang) * rad * 0.56 - rise_px * pow(p, 0.85))
			rot = cur_ang + sin(p * TAU * fl_freq + phase) * 0.65
			var bloom_s: float = lerpf(0.35, 1.0, _ease_out_cubic(minf(1.0, p / 0.18)))
			var flip_x: float = 1.0 if reduced else (0.50 + 0.50 * absf(cos(p * TAU * fl_freq + phase)))
			scl = Vector2(bloom_s * flip_x, bloom_s)
			alpha_op = base_op * smoothstep_f(0.0, 0.12, p)
			dissolve = clampf((p - 0.68) / 0.32, 0.0, 1.0)
			rim_s = rim_base * (0.85 + 0.45 * sin(p * PI))

		"radial_burst":
			var b_center: Vector2 = prop["center"] as Vector2
			var b_vel: Vector2 = (prop.get("vel", Vector2(80.0, -40.0)) as Vector2) * (0.22 if reduced else 1.0)
			var b_grav: float = float(prop.get("grav", 180.0)) * (0.15 if reduced else 1.0)
			var b_rot0: float = float(prop.get("rot0", 0.0))
			var b_spin: float = float(prop.get("spin", 3.5)) * (0.18 if reduced else 1.0)
			var b_flip: float = float(prop.get("flip_freq", 1.8))
			var b_phase: float = float(prop.get("phase", 0.0))
			var ease_u: float = 1.0 - pow(1.0 - p, 1.9)
			pos = b_center + b_vel * ease_u + Vector2(0.0, 0.5 * b_grav * p * p)
			rot = b_rot0 + b_spin * p
			var pop_b: float = lerpf(0.42, 1.04, _ease_out_cubic(minf(1.0, p / 0.14))) * lerpf(1.0, 0.72, clampf((p - 0.55) / 0.45, 0.0, 1.0))
			var flip_b: float = 1.0 if (reduced or b_flip <= 0.01) else (0.48 + 0.52 * absf(cos(p * TAU * b_flip + b_phase)))
			scl = Vector2(pop_b * flip_b, pop_b)
			alpha_op = base_op * smoothstep_f(0.0, 0.08, p)
			dissolve = clampf((p - 0.62) / 0.38, 0.0, 1.0)
			rim_s = rim_base * (0.95 + 0.50 * sin(p * PI))

		"sky_rain_prop":
			var rp0: Vector2 = prop["p0"] as Vector2
			var rp1: Vector2 = prop["p1"] as Vector2
			var r_sway: float = float(prop.get("sway", 12.0)) * (0.18 if reduced else 1.0)
			var r_flip: float = float(prop.get("flip_freq", 2.6))
			var r_phase: float = float(prop.get("phase", 0.0))
			var r_spin: float = float(prop.get("spin", 4.5)) * (0.15 if reduced else 1.0)
			var ru: float = 0.52 if reduced else pow(clampf(p, 0.0, 1.0), 0.92)
			pos = rp0.lerp(rp1, ru) + Vector2(sin(ru * TAU * 1.5 + r_phase) * r_sway, 0.0)
			rot = (rp1 - rp0).angle() + r_spin * p
			var r_pop: float = lerpf(0.55, 1.0, _ease_out_cubic(minf(1.0, p / 0.12)))
			var r_tumble: float = 1.0 if reduced else (0.36 + 0.64 * absf(cos(p * TAU * r_flip + r_phase)))
			scl = Vector2(r_pop * r_tumble, r_pop)
			alpha_op = base_op * smoothstep_f(0.0, 0.10, p)
			dissolve = clampf((p - 0.76) / 0.24, 0.0, 1.0)
			rim_s = rim_base * (1.0 + 0.55 * sin(p * PI))

		"glint_beacon":
			var g_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var g_rot0: float = float(prop.get("rot0", 0.0))
			var g_spin: float = float(prop.get("spin", 1.8)) * (0.15 if reduced else 1.0)
			pos = g_pos
			rot = g_rot0 + g_spin * p
			var peak_s: float = lerpf(0.28, 1.18, _ease_out_cubic(minf(1.0, p / 0.34))) if p < 0.55 else lerpf(1.18, 0.62, clampf((p - 0.55) / 0.45, 0.0, 1.0))
			scl = Vector2(peak_s, peak_s)
			alpha_op = base_op * smoothstep_f(0.0, 0.16, p)
			dissolve = clampf((p - 0.62) / 0.38, 0.0, 1.0)
			rim_s = rim_base + 0.85 * sin(p * PI)

		"orbit_ring":
			var o_center: Vector2 = prop["center"] as Vector2
			var o_ang0: float = float(prop.get("base_ang", 0.0))
			var o_r0: float = float(prop.get("r0", 48.0))
			var o_r1: float = float(prop.get("r1", 118.0))
			var o_spd: float = float(prop.get("orbit_speed", 3.2)) * (0.18 if reduced else 1.0)
			var o_y_scale: float = float(prop.get("y_scale", 0.72))
			var o_phase: float = float(prop.get("phase", 0.0))
			var o_rad: float = lerpf(o_r0, o_r1, _ease_out_cubic(p))
			var o_ang: float = o_ang0 + o_spd * p
			pos = o_center + Vector2(cos(o_ang) * o_rad, sin(o_ang) * o_rad * o_y_scale + sin(p * TAU * 1.4 + o_phase) * (3.0 if reduced else 10.0))
			rot = o_ang + 0.5 * PI
			var o_scl: float = lerpf(0.38, 1.02, _ease_out_cubic(minf(1.0, p / 0.18)))
			scl = Vector2(o_scl, o_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.14, p)
			dissolve = clampf((p - 0.68) / 0.32, 0.0, 1.0)
			rim_s = rim_base * (0.90 + 0.55 * sin(p * PI))

		"rising_aura":
			var ra_origin: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var ra_rise: float = float(prop.get("rise_px", 150.0)) * (0.24 if reduced else 1.0)
			var ra_sway: float = float(prop.get("sway", 12.0)) * (0.16 if reduced else 1.0)
			var ra_freq: float = float(prop.get("sway_freq", 1.6))
			var ra_phase: float = float(prop.get("phase", 0.0))
			var ra_spin: float = float(prop.get("spin", 0.8)) * (0.15 if reduced else 1.0)
			var ra_u: float = _ease_out_cubic(p)
			pos = ra_origin + Vector2(sin(p * TAU * ra_freq + ra_phase) * ra_sway, -ra_rise * ra_u)
			rot = ra_spin * p
			var ra_scl: float = lerpf(0.45, 1.04, _ease_out_cubic(minf(1.0, p / 0.20))) * lerpf(1.0, 0.72, clampf((p - 0.65) / 0.35, 0.0, 1.0))
			scl = Vector2(ra_scl, ra_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.14, p)
			dissolve = clampf((p - 0.66) / 0.34, 0.0, 1.0)
			rim_s = rim_base * (0.92 + 0.48 * sin(p * PI))

		"sword_fan_burst":
			var sf_start: Vector2 = prop.get("start_pos", Vector2.ZERO) as Vector2
			var sf_end: Vector2 = prop.get("end_pos", Vector2.ZERO) as Vector2
			var sf_ang: float = float(prop.get("fan_angle", 0.0))
			var sf_phase: float = float(prop.get("phase", 0.0))
			var rise_u: float = 1.0 if reduced else _ease_out_cubic(clampf(p / 0.24, 0.0, 1.0))
			var bob_y: float = 0.0 if reduced else (sin(p * TAU * 2.0 + sf_phase) * 4.5)
			pos = sf_start.lerp(sf_end, rise_u) + Vector2(0.0, bob_y)
			rot = sf_ang
			var sf_scl: float = lerpf(0.72, 1.06, rise_u) * lerpf(1.0, 0.94, clampf((p - 0.72) / 0.28, 0.0, 1.0))
			scl = Vector2(sf_scl, sf_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.10, p)
			var burn_in: float = 0.0 if reduced else lerpf(0.65, 0.0, rise_u)
			var burn_out: float = clampf((p - 0.74) / 0.26, 0.0, 1.0)
			dissolve = maxf(burn_in, burn_out)
			rim_s = rim_base + 0.75 * sin(minf(1.0, p / 0.32) * PI)

		"temple_bell_toll":
			var tb_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var tb_in: float = _ease_out_cubic(clampf(p / 0.16, 0.0, 1.0))
			var tb_headroom: float = maxf(0.0, tb_pos.y - sz.y * 0.14 - 6.0)
			var tb_drop: float = minf(10.0, tb_headroom)
			pos = tb_pos + Vector2(0.0, 0.0 if reduced else lerpf(-tb_drop, 0.0, tb_in))
			if reduced:
				rot = 0.0
			else:
				# Damped pendulum physics oscillation: +14 deg -> -9.3 deg -> +6.1 deg -> -4.0 deg -> 0 deg!
				var u_sw: float = clampf((p - 0.06) / 0.82, 0.0, 1.0)
				var ang_deg: float = 17.2 * exp(-1.65 * u_sw * 4.0) * sin(u_sw * TAU * 2.0)
				rot = deg_to_rad(ang_deg)
			var tb_scl: float = 1.0 if reduced else lerpf(0.78, 1.0, tb_in)
			scl = Vector2(tb_scl, tb_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.12, p)
			var tb_burn_in: float = 0.0 if reduced else lerpf(0.60, 0.0, tb_in)
			var tb_burn_out: float = clampf((p - 0.76) / 0.24, 0.0, 1.0)
			dissolve = maxf(tb_burn_in, tb_burn_out)
			rim_s = rim_base + 0.78 * absf(sin(p * TAU * 2.0)) * (1.0 - p)

		"chain_slam_transient":
			var cs_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var cs_rot: float = float(prop.get("rot0", 0.0))
			var cs_slam: float = 1.0 if reduced else _ease_out_cubic(clampf(p / 0.16, 0.0, 1.0))
			var cs_scl: float = 1.0 if reduced else lerpf(1.18, 1.0, cs_slam)
			var cs_jit := Vector2.ZERO
			if not reduced and p > 0.16 and p < 0.72:
				cs_jit = Vector2(sin(p * TAU * 12.0) * 1.4, cos(p * TAU * 10.0) * 0.8)
			pos = cs_pos + cs_jit
			rot = cs_rot
			scl = Vector2(cs_scl, cs_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.08, p)
			dissolve = clampf((p - 0.74) / 0.26, 0.0, 1.0)
			rim_s = rim_base + (0.85 * (1.0 - cs_slam))

		"chain_shatter_piece":
			var sp_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var sp_vel: Vector2 = (prop.get("vel", Vector2.ZERO) as Vector2) * (0.20 if reduced else 1.0)
			var sp_rot0: float = float(prop.get("rot0", 0.0))
			var sp_spin: float = float(prop.get("spin", 0.0)) * (0.15 if reduced else 1.0)
			var sp_u: float = 1.0 - pow(1.0 - p, 2.0)
			pos = sp_pos + sp_vel * sp_u + Vector2(0.0, 0.5 * (180.0 if not reduced else 20.0) * p * p)
			rot = sp_rot0 + sp_spin * p
			var sp_scl: float = lerpf(1.08, 0.78, p)
			scl = Vector2(sp_scl, sp_scl)
			alpha_op = base_op * (1.0 - smoothstep_f(0.75, 1.0, p))
			dissolve = clampf(p * 1.08, 0.0, 1.0)
			rim_s = rim_base * (1.0 - p * 0.35)

		"support_rig_crest":
			var rc_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var rc_rot0: float = float(prop.get("rot0", 0.0))
			var rc_in: float = 1.0 if reduced else _ease_out_cubic(clampf(p / 0.20, 0.0, 1.0))
			var rc_bob: float = 0.0 if reduced else (sin(p * TAU * 1.5) * 3.5)
			pos = rc_pos + Vector2(0.0, (0.0 if reduced else lerpf(10.0, 0.0, rc_in)) + rc_bob)
			rot = rc_rot0
			var rc_scl: float = 1.0 if reduced else lerpf(0.68, 1.04, rc_in) * lerpf(1.0, 0.94, clampf((p - 0.74) / 0.26, 0.0, 1.0))
			scl = Vector2(rc_scl, rc_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.12, p)
			dissolve = maxf(0.0 if reduced else lerpf(0.55, 0.0, rc_in), clampf((p - 0.76) / 0.24, 0.0, 1.0))
			rim_s = rim_base + 0.65 * sin(p * PI)

		"support_rig_sway":
			var rs_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var rs_in: float = 1.0 if reduced else _ease_out_cubic(clampf(p / 0.18, 0.0, 1.0))
			pos = rs_pos + Vector2(0.0, 0.0 if reduced else sin(p * TAU * 1.2) * 3.0)
			rot = 0.0 if reduced else deg_to_rad(9.5 * exp(-1.2 * p * 2.5) * sin(p * TAU * 1.8))
			var rs_scl: float = 1.0 if reduced else lerpf(0.72, 1.02, rs_in)
			scl = Vector2(rs_scl, rs_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.12, p)
			dissolve = maxf(0.0 if reduced else lerpf(0.50, 0.0, rs_in), clampf((p - 0.76) / 0.24, 0.0, 1.0))
			rim_s = rim_base + 0.58 * sin(p * PI)

		"support_rig_pillar":
			var rp_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var rp_rise: float = float(prop.get("rise_px", 24.0))
			var rp_in: float = 1.0 if reduced else _ease_out_cubic(clampf(p / 0.22, 0.0, 1.0))
			pos = rp_pos + Vector2(0.0, 0.0 if reduced else lerpf(rp_rise, 0.0, rp_in))
			rot = 0.0
			var rp_sy: float = 1.0 if reduced else lerpf(0.55, 1.0, rp_in)
			scl = Vector2(1.0, rp_sy)
			alpha_op = base_op * smoothstep_f(0.0, 0.10, p)
			dissolve = clampf((p - 0.76) / 0.24, 0.0, 1.0)
			rim_s = rim_base + 0.62 * (1.0 - rp_in)

		"support_rig_flank":
			var rf_pos: Vector2 = prop.get("pos", Vector2.ZERO) as Vector2
			var rf_sgn: float = float(prop.get("flank_sign", 1.0))
			var rf_rot0: float = float(prop.get("rot0", 0.0))
			var rf_in: float = 1.0 if reduced else _ease_out_cubic(clampf(p / 0.22, 0.0, 1.0))
			pos = rf_pos + Vector2(0.0 if reduced else lerpf(-rf_sgn * 14.0, 0.0, rf_in), 0.0 if reduced else sin(p * TAU * 1.4) * 3.0)
			rot = rf_rot0 + (0.0 if reduced else sin(p * TAU * 1.2) * 0.06 * rf_sgn)
			var rf_scl: float = 1.0 if reduced else lerpf(0.70, 1.04, rf_in)
			scl = Vector2(rf_scl, rf_scl)
			alpha_op = base_op * smoothstep_f(0.0, 0.12, p)
			dissolve = maxf(0.0 if reduced else lerpf(0.52, 0.0, rf_in), clampf((p - 0.76) / 0.24, 0.0, 1.0))
			rim_s = rim_base + 0.55 * sin(p * PI)

	var piv_frac: Vector2 = prop.get("pivot_frac", Vector2(0.5, 0.5)) as Vector2
	var piv := Vector2(sz.x * piv_frac.x, sz.y * piv_frac.y)
	rect.position = pos - piv
	rect.pivot_offset = piv
	rect.rotation = rot
	rect.scale = scl
	if is_instance_valid(mat):
		mat.set_shader_parameter("dissolve", clampf(dissolve, 0.0, 1.0))
		mat.set_shader_parameter("opacity", clampf(alpha_op, 0.0, 1.0))
		mat.set_shader_parameter("rim_strength", clampf(rim_s, 0.0, 2.0))


func _step_gpu_emitters(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for em in _active_gpu_emitters:
		var step_dt: float = delta
		var delay_rem: float = float(em.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				em["delay"] = delay_rem - step_dt
				kept.append(em)
				continue
			step_dt -= delay_rem
			em["delay"] = 0.0
			var gp: GPUParticles2D = em.get("node") as GPUParticles2D
			if is_instance_valid(gp):
				gp.visible = true
				gp.emitting = true
		var el: float = float(em.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(0.20, float(em.get("duration", 0.55)))
		em["elapsed"] = el
		if el >= dur:
			_detach_and_free(em.get("node") as Node)
			continue
		var trail_sec: float = float(em.get("trail_sec", 0.0))
		if trail_sec > 0.0:
			var gp_t: GPUParticles2D = em.get("node") as GPUParticles2D
			if is_instance_valid(gp_t):
				var u_tr: float = clampf(el / trail_sec, 0.0, 1.0)
				var tp0: Vector2 = em.get("trail_p0", Vector2.ZERO) as Vector2
				var tctrl: Vector2 = em.get("trail_ctrl", Vector2.ZERO) as Vector2
				var tp1: Vector2 = em.get("trail_p1", Vector2.ZERO) as Vector2
				var tq0: Vector2 = tp0.lerp(tctrl, u_tr)
				var tq1: Vector2 = tctrl.lerp(tp1, u_tr)
				gp_t.position = tq0.lerp(tq1, u_tr)
		kept.append(em)
	_active_gpu_emitters = kept


func _step_domains(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for dom in _active_domains:
		var step_dt: float = delta
		var delay_rem: float = float(dom.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				dom["delay"] = delay_rem - step_dt
				kept.append(dom)
				continue
			step_dt -= delay_rem
			dom["delay"] = 0.0
			var dn: Control = dom.get("node") as Control
			if is_instance_valid(dn):
				dn.visible = true
		var el: float = float(dom.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(dom.get("duration", 1.5)))
		dom["elapsed"] = el
		if el >= dur:
			_detach_and_free(dom.get("node") as Node)
			continue
		var mat: ShaderMaterial = dom.get("mat") as ShaderMaterial
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", clampf(el / dur, 0.0, 1.0))
			var dhost: Control = dom.get("host") as Control
			if is_instance_valid(dhost) and dhost.size.x > 1.0 and dhost.size.y > 1.0:
				mat.set_shader_parameter("rect_aspect", dhost.size.x / dhost.size.y)
		kept.append(dom)
	_active_domains = kept


func _step_ribbons(delta: float) -> void:
	var host: Control = _anchor_control("ribbon_layer")
	var host_w: float = host.size.x if (host != null and host.size.x > 1.0) else 1200.0
	var host_h: float = host.size.y if (host != null and host.size.y > 1.0) else 72.0
	var reduced: bool = _effective_reduced_motion()

	var kept: Array[Dictionary] = []
	for rib in _active_ribbons:
		var el: float = float(rib.get("elapsed", 0.0)) + delta
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(rib.get("duration", 0.55)))
		rib["elapsed"] = el
		if el >= dur:
			_detach_and_free(rib.get("node") as Node)
			continue
		var panel: Control = rib.get("node") as Control
		if is_instance_valid(panel):
			var p: float = clampf(el / dur, 0.0, 1.0)
			var alpha: float = _fade_envelope(p, 0.16, 0.76)
			var pw: float = maxf(panel.size.x, 180.0)
			var ph: float = maxf(panel.size.y, 30.0)
			var is_a: bool = str(rib.get("side", "A")) == "A"
			# Anchor cleanly beside the attacker's inner shoulder edge:
			# Side A = left-anchored beside Portrait A's right edge; Side B = right-anchored beside Portrait B's left edge.
			var target_x: float = host_w * 0.21 if is_a else (host_w * 0.79 - pw)
			var pnode: Control = _anchor_control("portrait_a" if is_a else "portrait_b")
			if host != null and pnode != null and host.is_inside_tree() and pnode.is_inside_tree():
				var pgr: Rect2 = pnode.get_global_rect()
				if pgr.size.x > 1.0:
					var inv := host.get_global_transform().affine_inverse()
					if is_a:
						var right_edge: float = (inv * Vector2(pgr.position.x + pgr.size.x, pgr.position.y)).x
						target_x = clampf(right_edge + 14.0, host_w * 0.12, maxf(host_w * 0.12, host_w * 0.56 - pw))
					else:
						var left_edge: float = (inv * Vector2(pgr.position.x, pgr.position.y)).x
						target_x = clampf(left_edge - 14.0 - pw, host_w * 0.44, maxf(host_w * 0.44, host_w * 0.88 - pw))
			else:
				target_x = clampf(target_x, host_w * 0.14, maxf(host_w * 0.14, host_w * 0.86 - pw))
			var slide: float = 0.0
			if not reduced:
				var sign_x: float = 1.0 if is_a else -1.0
				slide = (1.0 - _ease_out_cubic(minf(1.0, p * 3.6))) * (-22.0 * sign_x)
			panel.position = Vector2(target_x + slide, maxf(6.0, (host_h - ph) * 0.45))
			panel.modulate = Color(1.0, 1.0, 1.0, alpha)
		kept.append(rib)
	_active_ribbons = kept


func _step_cutins(delta: float) -> void:
	var host: Control = _anchor_control("cutin_layer")
	var host_w: float = host.size.x if (host != null and host.size.x > 1.0) else 1200.0
	var host_h: float = host.size.y if (host != null and host.size.y > 1.0) else 360.0
	var reduced: bool = _effective_reduced_motion()

	var kept: Array[Dictionary] = []
	for cut in _active_cutins:
		var step_dt: float = delta
		var delay_rem: float = float(cut.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				cut["delay"] = delay_rem - step_dt
				kept.append(cut)
				continue
			step_dt -= delay_rem
			cut["delay"] = 0.0
			var cn: Control = cut.get("node") as Control
			if is_instance_valid(cn):
				cn.visible = true
		var el: float = float(cut.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(cut.get("duration", 0.95)))
		cut["elapsed"] = el
		if el >= dur:
			_detach_and_free(cut.get("node") as Node)
			continue
		var panel: Control = cut.get("node") as Control
		if is_instance_valid(panel):
			var p: float = clampf(el / dur, 0.0, 1.0)
			var alpha: float = _fade_envelope(p, 0.16, 0.78)
			var pw: float = maxf(panel.size.x, 300.0)
			var center_x: float = (host_w - pw) * 0.5
			var center_y: float = maxf(16.0, host_h * 0.14)
			var drift_y: float = 0.0
			if not reduced:
				drift_y = (1.0 - _ease_out_cubic(minf(1.0, p * 3.8))) * -10.0
			panel.position = Vector2(center_x, center_y + drift_y)
			panel.modulate = Color(1.0, 1.0, 1.0, alpha)
			# Juicy cinnabar Daoist seal stamp slam (1.55 -> 1.0 scale pop; static under reduced_motion).
			var seal_nd: Control = cut.get("seal_node") as Control
			if is_instance_valid(seal_nd):
				seal_nd.pivot_offset = seal_nd.size * 0.5
				if reduced:
					seal_nd.scale = Vector2.ONE
					seal_nd.modulate = Color.WHITE
				else:
					var slam_t: float = clampf((p - 0.06) / 0.16, 0.0, 1.0)
					var slam_sc: float = lerpf(1.55, 1.0, _ease_out_cubic(slam_t))
					var slam_a: float = clampf(slam_t * 2.2, 0.0, 1.0)
					seal_nd.scale = Vector2(slam_sc, slam_sc)
					seal_nd.modulate = Color(1.0, 1.0, 1.0, slam_a)
		kept.append(cut)
	_active_cutins = kept


func _step_sparks(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	var kept: Array[Dictionary] = []
	for sp in _active_sparks:
		var step_dt: float = delta
		var delay_rem: float = float(sp.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				sp["delay"] = delay_rem - step_dt
				kept.append(sp)
				continue
			step_dt -= delay_rem
			sp["delay"] = 0.0
			var sn: CanvasItem = sp.get("node") as CanvasItem
			if is_instance_valid(sn):
				sn.visible = true
		var el: float = float(sp.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(sp.get("duration", 0.26)))
		sp["elapsed"] = el
		if el >= dur:
			_detach_and_free(sp.get("node") as Node)
			continue
		var p: float = clampf(el / dur, 0.0, 1.0)
		var mat: ShaderMaterial = sp.get("mat") as ShaderMaterial
		if is_instance_valid(mat):
			if reduced:
				mat.set_shader_parameter("head_t", 1.05)
				mat.set_shader_parameter("tail_t", -0.05)
				mat.set_shader_parameter("opacity", 0.72 * _fade_envelope(p, 0.2, 0.72))
			else:
				mat.set_shader_parameter("head_t", lerpf(0.02, 1.28, _ease_out_cubic(minf(1.0, p / 0.65))))
				mat.set_shader_parameter("tail_t", lerpf(-0.50, 1.02, _ease_in_out_quad(clampf((p - 0.16) / 0.84, 0.0, 1.0))))
				mat.set_shader_parameter("opacity", 0.84 * (1.0 - smoothstep_f(0.84, 1.0, p)))
		kept.append(sp)
	_active_sparks = kept


# ---------------------------------------------------------------------------
# Internal: Tactile Portrait Lunge (Anticipation + Snap), Recoil + Tilt, Rim & Shake
# ---------------------------------------------------------------------------

func _trigger_portrait_lunge(side: String, offset_x: float, pullback_x: float, dur_ms: int, charge_ms: int = 0, surge_scale: float = 1.0) -> void:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode == null:
		return
	if not _portrait_motions.has(side):
		_portrait_base_pos[side] = pnode.position - Vector2(0.0, float(_idle_breath_offset.get(side, 0.0)))
	pnode.pivot_offset = pnode.size * 0.5
	var total_dur_sec: float = float(maxi(MIN_BEAT_MS, dur_ms)) / 1000.0
	var pb_frac: float = clampf((float(maxi(0, charge_ms)) / 1000.0) / maxf(0.10, total_dur_sec), 0.18, 0.52) if charge_ms > 0 else 0.18
	_portrait_motions[side] = {
		"mode": "lunge",
		"delay": 0.0,
		"elapsed": 0.0,
		"duration": total_dur_sec,
		"pullback_frac": pb_frac,
		"offset": Vector2(offset_x, 0.0),
		"pullback": Vector2(pullback_x, 0.0),
		"tilt_deg": 0.0,
		"surge_scale": clampf(surge_scale, 1.0, 1.15),
	}


func _trigger_portrait_recoil(
	side: String,
	offset_x: float,
	tilt_deg: float,
	delay_ms: int,
	dur_ms: int,
	initial_elapsed: float = 0.0,
	skip_first_step: bool = false
) -> void:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode == null:
		return
	if not _portrait_motions.has(side):
		_portrait_base_pos[side] = pnode.position - Vector2(0.0, float(_idle_breath_offset.get(side, 0.0)))
	pnode.pivot_offset = pnode.size * 0.5
	var m: Dictionary = {
		"mode": "recoil",
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": maxf(0.0, initial_elapsed),
		"duration": float(maxi(MIN_BEAT_MS, dur_ms)) / 1000.0,
		"offset": Vector2(offset_x, 0.0),
		"pullback": Vector2.ZERO,
		"tilt_deg": clampf(tilt_deg, -4.5, 4.5),
	}
	if skip_first_step:
		m["skip_first_step"] = true
	_portrait_motions[side] = m


func _trigger_portrait_lift(side: String, lift_px: float, dur_ms: int, surge_scale: float = 1.0) -> void:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode == null:
		return
	if not _portrait_motions.has(side):
		_portrait_base_pos[side] = pnode.position - Vector2(0.0, float(_idle_breath_offset.get(side, 0.0)))
	pnode.pivot_offset = pnode.size * 0.5
	_portrait_motions[side] = {
		"mode": "lift",
		"delay": 0.0,
		"elapsed": 0.0,
		"duration": float(maxi(MIN_BEAT_MS, dur_ms)) / 1000.0,
		"offset": Vector2(0.0, -clampf(absf(lift_px), 4.0, 12.0)),
		"pullback": Vector2.ZERO,
		"tilt_deg": 0.0,
		"surge_scale": clampf(surge_scale, 1.0, 1.15),
	}


func _clear_idle_breath_on_side(side: String) -> void:
	var old_b: float = float(_idle_breath_offset.get(side, 0.0))
	var old_s: float = float(_idle_breath_scale.get(side, 1.0))
	if absf(old_b) > 0.0001 or absf(old_s - 1.0) > 0.0001:
		var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
		if pnode != null and not _portrait_motions.has(side):
			pnode.position.y -= old_b
			pnode.scale = Vector2.ONE
	_idle_breath_offset[side] = 0.0
	_idle_breath_scale[side] = 1.0


func _step_portrait_motions(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	var active_breath: bool = _combat_live and not reduced and not _suppressed
	if active_breath:
		_idle_breath_time += delta
	# Opposite-phase living qi-breath: +/-2.2 px vertical Y float + +/-0.6% subtle scale breathe.
	var wave_a: float = 0.0 if (not active_breath or bool(_side_ko.get("A", false))) else sin(_idle_breath_time * 2.1)
	var wave_b: float = 0.0 if (not active_breath or bool(_side_ko.get("B", false))) else sin(_idle_breath_time * 2.1 + PI)
	var target_breath := {
		"A": wave_a * 2.2,
		"B": wave_b * 2.2,
	}
	var target_bscale := {
		"A": 1.0 + wave_a * 0.006,
		"B": 1.0 + wave_b * 0.006,
	}

	var done_sides: Array[String] = []
	for side_key in _portrait_motions.keys():
		var side: String = str(side_key)
		var m: Dictionary = _portrait_motions[side]
		var step_dt: float = delta
		if bool(m.get("skip_first_step", false)):
			m.erase("skip_first_step")
			step_dt = 0.0
		var delay_rem: float = float(m.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				m["delay"] = delay_rem - step_dt
				continue
			step_dt -= delay_rem
			m["delay"] = 0.0
		var el: float = float(m.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(0.05, float(m.get("duration", 0.24)))
		m["elapsed"] = el
		var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
		var base_pos: Vector2 = _portrait_base_pos.get(side, pnode.position if pnode != null else Vector2.ZERO) as Vector2
		var b_off := Vector2(0.0, float(target_breath.get(side, 0.0)))
		var b_sc: float = float(target_bscale.get(side, 1.0))
		if el >= dur:
			if pnode != null:
				pnode.position = base_pos + b_off
				pnode.rotation_degrees = 0.0
				pnode.scale = Vector2(b_sc, b_sc)
			_idle_breath_offset[side] = b_off.y
			_idle_breath_scale[side] = b_sc
			done_sides.append(side)
		elif pnode != null:
			var p: float = clampf(el / dur, 0.0, 1.0)
			var surge_max: float = float(m.get("surge_scale", 1.0))
			pnode.pivot_offset = pnode.size * 0.5
			if str(m.get("mode", "lunge")) == "lunge":
				var pb: Vector2 = m.get("pullback", Vector2.ZERO) as Vector2
				var fwd: Vector2 = m["offset"] as Vector2
				var pb_end: float = clampf(float(m.get("pullback_frac", 0.18)), 0.14, 0.55)
				var fw_end: float = minf(0.80, pb_end + 0.26)
				if p < pb_end:
					var t_pb: float = sin((p / pb_end) * PI * 0.5)
					pnode.position = base_pos + pb * t_pb + b_off
					var sc_pb: float = lerpf(1.0, surge_max, t_pb)
					pnode.scale = Vector2(sc_pb, sc_pb)
				elif p < fw_end:
					var t_fw: float = _ease_out_cubic((p - pb_end) / maxf(0.05, fw_end - pb_end))
					pnode.position = base_pos + pb.lerp(fwd, t_fw) + b_off
					var sc_fw: float = lerpf(surge_max, lerpf(1.0, surge_max, 0.65), t_fw)
					pnode.scale = Vector2(sc_fw, sc_fw)
				else:
					var t_ret: float = (p - fw_end) / maxf(0.05, 1.0 - fw_end)
					var spring: float = exp(-t_ret * 4.2) * cos(t_ret * PI * 1.15)
					pnode.position = base_pos + fwd * maxf(-0.08, spring) + b_off
					var sc_ret: float = lerpf(lerpf(1.0, surge_max, 0.65), 1.0, _ease_in_out_quad(clampf(t_ret, 0.0, 1.0)))
					pnode.scale = Vector2(sc_ret, sc_ret)
				pnode.rotation_degrees = 0.0
			elif str(m.get("mode", "lunge")) == "lift":
				var lift_off: Vector2 = m["offset"] as Vector2
				var lift_env: float = (
					_ease_out_cubic(p / 0.40)
					if p < 0.40
					else (1.0 - _ease_in_out_quad(clampf((p - 0.40) / 0.60, 0.0, 1.0)))
				)
				pnode.position = base_pos + lift_off * lift_env + b_off
				var sc_lift: float = lerpf(1.0, surge_max, lift_env)
				pnode.scale = Vector2(sc_lift, sc_lift)
				pnode.rotation_degrees = 0.0
			else:
				var knock: Vector2 = m["offset"] as Vector2
				var tilt: float = float(m.get("tilt_deg", 0.0))
				var env: float = sin(minf(1.0, p * 4.5) * PI * 0.5) * exp(-maxf(0.0, p - 0.18) * 4.6) * cos(maxf(0.0, p - 0.18) * PI * 1.4)
				pnode.position = base_pos + knock * env + b_off
				pnode.rotation_degrees = tilt * env
				pnode.scale = Vector2.ONE
			_idle_breath_offset[side] = b_off.y
			_idle_breath_scale[side] = 1.0
	for side in done_sides:
		_portrait_motions.erase(side)
		_portrait_base_pos.erase(side)

	# Additive organic idle breathing sway (+/-2.2 px Y + +/-0.6% scale) on resting portraits.
	for side in ["A", "B"]:
		if _portrait_motions.has(side):
			continue
		var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
		if pnode == null:
			continue
		var old_b: float = float(_idle_breath_offset.get(side, 0.0))
		var new_b: float = float(target_breath.get(side, 0.0))
		var old_s: float = float(_idle_breath_scale.get(side, 1.0))
		var new_s: float = float(target_bscale.get(side, 1.0))
		if absf(new_b - old_b) > 0.0001:
			pnode.position.y += (new_b - old_b)
			_idle_breath_offset[side] = new_b
		if absf(new_s - old_s) > 0.00001:
			pnode.pivot_offset = pnode.size * 0.5
			pnode.scale = Vector2(new_s, new_s)
			_idle_breath_scale[side] = new_s


func _reset_portrait_positions() -> void:
	for side_key in _portrait_base_pos.keys():
		var side: String = str(side_key)
		var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
		if pnode != null:
			pnode.position = _portrait_base_pos[side] as Vector2
			pnode.rotation_degrees = 0.0
			pnode.scale = Vector2.ONE
			pnode.modulate.a = 1.0
		_idle_breath_offset[side] = 0.0
		_idle_breath_scale[side] = 1.0
	for s in ["A", "B"]:
		var old_b: float = float(_idle_breath_offset.get(s, 0.0))
		var pn: Control = _anchor_control("portrait_a" if s == "A" else "portrait_b")
		if pn != null:
			if absf(old_b) > 0.0001 and not _portrait_base_pos.has(s):
				pn.position.y -= old_b
			pn.rotation_degrees = 0.0
			pn.scale = Vector2.ONE
			pn.modulate.a = 1.0
		_idle_breath_offset[s] = 0.0
		_idle_breath_scale[s] = 1.0
	_portrait_base_pos.clear()


func _trigger_portrait_hero_glow(side: String, col: Color, dur_sec: float, strength: float = 1.15) -> void:
	if not _portrait_juice.has(side):
		return
	var pj: Dictionary = _portrait_juice[side]
	pj["rim_strength"] = maxf(float(pj.get("rim_strength", 0.0)), strength)
	pj["rim_duration"] = maxf(0.12, dur_sec)
	pj["rim_remaining"] = maxf(float(pj.get("rim_remaining", 0.0)), pj["rim_duration"])
	var mat: ShaderMaterial = pj.get("mat") as ShaderMaterial
	var node: Control = pj.get("node") as Control
	if is_instance_valid(mat):
		mat.set_shader_parameter("rim_color", col)
		mat.set_shader_parameter("rim_strength", pj["rim_strength"])
		if float(pj.get("flash_remaining", 0.0)) <= 0.001:
			mat.set_shader_parameter("impact_side", 0.0)
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
	if is_instance_valid(node):
		node.visible = true


func _trigger_portrait_hit_flash(side: String, col: Color, flash_allowed: bool, impact_side: float = 0.0) -> void:
	if not _portrait_juice.has(side):
		return
	var pj: Dictionary = _portrait_juice[side]
	var had_active_rim: bool = float(pj.get("rim_remaining", 0.0)) > 0.001
	if flash_allowed:
		pj["flash_amount"] = 0.92
		pj["flash_duration"] = 0.22
		pj["flash_remaining"] = 0.22
	else:
		# Downgraded to calm steady rim highlight (reduced_motion or >3 flashes/s cap).
		pj["rim_strength"] = maxf(float(pj.get("rim_strength", 0.0)), 0.58)
		pj["rim_duration"] = 0.48
		pj["rim_remaining"] = maxf(float(pj.get("rim_remaining", 0.0)), 0.48)
	var mat: ShaderMaterial = pj.get("mat") as ShaderMaterial
	var node: Control = pj.get("node") as Control
	if is_instance_valid(mat):
		mat.set_shader_parameter("flash_color", col)
		if not flash_allowed and not had_active_rim:
			mat.set_shader_parameter("rim_color", col)
		mat.set_shader_parameter("rim_strength", float(pj.get("rim_strength", 0.0)))
		mat.set_shader_parameter("flash_amount", float(pj.get("flash_amount", 0.0)))
		mat.set_shader_parameter("impact_side", clampf(impact_side, -1.0, 1.0))
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
	if is_instance_valid(node):
		node.visible = true


func _portrait_baseline_rim(side: String) -> Dictionary:
	if _suppressed or bool(_side_ko.get(side, false)):
		return {"strength": 0.0, "color": _COLOR_BRASS}
	var reduced: bool = _effective_reduced_motion()
	var best_s: float = 0.0
	var best_c: Color = _COLOR_BRASS
	# 1. Pre-cast Charge Anticipation halo (75% -> 100%).
	var ca: Dictionary = _charge_anticipation.get(side, {}) as Dictionary
	if bool(ca.get("active", false)):
		var norm_r: float = clampf((float(ca.get("ratio", 0.0)) - 0.75) / 0.25, 0.0, 1.0)
		var tier_v: int = int(ca.get("tier", 0))
		var ca_s: float = (
			lerpf(0.22, 0.48, norm_r)
			if reduced
			else (lerpf(0.45, 1.10, norm_r) if tier_v >= 2 else lerpf(0.25, 0.62, norm_r))
		)
		if ca_s > best_s:
			best_s = ca_s
			best_c = ca.get("tint", _COLOR_BRASS) as Color
	# 2. Low-HP (<= 25% urgent crimson pulse; 25..30% warm desperation pulse; static low rim under reduced_motion).
	var hp_r: float = float(_hp_ratios.get(side, _momentum_hp_a if side == "A" else _momentum_hp_b))
	if hp_r > 0.0 and hp_r <= 0.25:
		var urg_c: Color = Color("#D55E00") if _colourblind else Color("#DC322F")
		var pulse_u: float = 0.38 if reduced else (0.40 + 0.44 * (0.5 + 0.5 * sin(_visual_clock_sec * 6.8)))
		if pulse_u > best_s:
			best_s = pulse_u
			best_c = urg_c
	elif hp_r > 0.25 and hp_r < 0.30:
		var desp_c: Color = Color("#E69F00") if _colourblind else Color("#D94A2B")
		var pulse_s: float = 0.34 if reduced else (0.30 + 0.36 * (0.5 + 0.5 * sin(_visual_clock_sec * 5.8)))
		if pulse_s > best_s:
			best_s = pulse_s
			best_c = desp_c
	return {"strength": best_s, "color": best_c}


func _refresh_portrait_rim_baseline(side: String) -> void:
	if not _portrait_juice.has(side):
		return
	var pj: Dictionary = _portrait_juice[side] as Dictionary
	var raw_mat: Variant = pj.get("mat")
	var raw_node: Variant = pj.get("node")
	var rim_rem: float = float(pj.get("rim_remaining", 0.0))
	var flash_rem: float = float(pj.get("flash_remaining", 0.0))
	var base_info: Dictionary = _portrait_baseline_rim(side)
	var base_s: float = float(base_info["strength"])
	if rim_rem > 0.001 or flash_rem > 0.001:
		return
	if is_instance_valid(raw_mat) and raw_mat is ShaderMaterial:
		var mat: ShaderMaterial = raw_mat as ShaderMaterial
		mat.set_shader_parameter("rim_strength", base_s)
		if base_s > 0.001:
			mat.set_shader_parameter("rim_color", base_info["color"] as Color)
			mat.set_shader_parameter("impact_side", 0.0)
			mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
	if is_instance_valid(raw_node) and raw_node is Control:
		(raw_node as Control).visible = base_s > 0.001


func _step_portrait_juice(delta: float) -> void:
	for side_key in _portrait_juice.keys():
		var side: String = str(side_key)
		var pj: Dictionary = _portrait_juice[side]
		var raw_mat: Variant = pj.get("mat")
		var raw_node: Variant = pj.get("node")
		var mat: ShaderMaterial = raw_mat as ShaderMaterial if (is_instance_valid(raw_mat) and raw_mat is ShaderMaterial) else null
		var node: Control = raw_node as Control if (is_instance_valid(raw_node) and raw_node is Control) else null
		var rim_rem: float = float(pj.get("rim_remaining", 0.0))
		var flash_rem: float = float(pj.get("flash_remaining", 0.0))
		var base_info: Dictionary = _portrait_baseline_rim(side)
		var base_s: float = float(base_info["strength"])
		if rim_rem <= 0.0 and flash_rem <= 0.0:
			if is_instance_valid(mat):
				mat.set_shader_parameter("rim_strength", base_s)
				if base_s > 0.001:
					mat.set_shader_parameter("rim_color", base_info["color"] as Color)
					mat.set_shader_parameter("impact_side", 0.0)
			if is_instance_valid(node):
				node.visible = base_s > 0.001
			continue
		if rim_rem > 0.0:
			rim_rem = maxf(0.0, rim_rem - delta)
			pj["rim_remaining"] = rim_rem
		if flash_rem > 0.0:
			flash_rem = maxf(0.0, flash_rem - delta)
			pj["flash_remaining"] = flash_rem
		var rim_cur: float = (
			float(pj.get("rim_strength", 0.0)) * clampf(rim_rem / maxf(0.05, float(pj.get("rim_duration", 0.3))), 0.0, 1.0)
			if rim_rem > 0.0
			else 0.0
		)
		var flash_cur: float = (
			float(pj.get("flash_amount", 0.0)) * clampf(flash_rem / maxf(0.05, float(pj.get("flash_duration", 0.22))), 0.0, 1.0)
			if flash_rem > 0.0
			else 0.0
		)
		if rim_rem <= 0.0:
			pj["rim_strength"] = 0.0
		if flash_rem <= 0.0:
			pj["flash_amount"] = 0.0
		var eff_rim: float = maxf(rim_cur, base_s)
		if is_instance_valid(mat):
			if base_s > rim_cur and base_s > 0.001:
				mat.set_shader_parameter("rim_color", base_info["color"] as Color)
			mat.set_shader_parameter("rim_strength", eff_rim)
			mat.set_shader_parameter("flash_amount", flash_cur)
		if is_instance_valid(node):
			node.visible = eff_rim > 0.001 or flash_cur > 0.001


func _reset_portrait_juice() -> void:
	for side_key in _portrait_juice.keys():
		var pj: Dictionary = _portrait_juice[side_key]
		pj["rim_strength"] = 0.0
		pj["rim_remaining"] = 0.0
		pj["flash_amount"] = 0.0
		pj["flash_remaining"] = 0.0
		var raw_mat: Variant = pj.get("mat")
		var raw_node: Variant = pj.get("node")
		if is_instance_valid(raw_mat) and raw_mat is ShaderMaterial:
			var mat: ShaderMaterial = raw_mat as ShaderMaterial
			mat.set_shader_parameter("rim_strength", 0.0)
			mat.set_shader_parameter("flash_amount", 0.0)
			mat.set_shader_parameter("impact_side", 0.0)
		if is_instance_valid(raw_node) and raw_node is Control:
			(raw_node as Control).visible = false


func _trigger_shake(amplitude_px: float, duration_sec: float) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	if stage != null and not _stage_base_captured:
		_stage_base_pos = stage.position
		_stage_base_captured = true
	_shake_amplitude = maxf(_shake_amplitude, clampf(amplitude_px, 0.0, 9.5))
	_shake_duration = maxf(0.10, duration_sec)
	_shake_remaining = maxf(_shake_remaining, _shake_duration)
	_shake_phase = 0.0
	_apply_shake_sample()


func _step_shake(delta: float) -> void:
	if _shake_remaining <= 0.0 or delta <= 0.0:
		return
	_shake_remaining = maxf(0.0, _shake_remaining - delta)
	_shake_phase += delta * 56.0
	if _shake_remaining <= 0.0:
		_reset_shake()
		return
	_apply_shake_sample()


func _apply_shake_sample() -> void:
	var norm_t: float = clampf(1.0 - _shake_remaining / maxf(0.05, _shake_duration), 0.0, 1.0)
	var amp: float = _shake_amplitude * exp(-norm_t * 3.2)
	_shake_offset = Vector2(cos(_shake_phase) * amp, sin(_shake_phase * 1.37) * amp * 0.68)
	if _effective_reduced_motion():
		_shake_offset = Vector2.ZERO
	_apply_shake_offset(_shake_offset)


## FP-06 / SJ-04: moves every registered camera target (place backdrop, Domain layer, duel margins with the
## portraits, ward barriers, VFX stage) by [param off] through the container-safe `offset_transform_position`, so
## the whole Duel Scroll shakes as one and nothing drifts (the layout position is never touched). Falls back to the
## captured `vfx_stage` base position when no camera targets are registered or the stage is not among them.
func _apply_shake_offset(off: Vector2) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	var stage_in_targets: bool = false
	for tgt in _camera_targets:
		if not is_instance_valid(tgt):
			continue
		tgt.offset_transform_enabled = off != Vector2.ZERO
		tgt.offset_transform_position = off
		if tgt == stage:
			stage_in_targets = true
	if stage != null and _stage_base_captured and not stage_in_targets:
		stage.position = _stage_base_pos + off


func _reset_shake() -> void:
	_shake_remaining = 0.0
	_shake_duration = 0.0
	_shake_amplitude = 0.0
	_shake_phase = 0.0
	_shake_offset = Vector2.ZERO
	_apply_shake_offset(Vector2.ZERO)
	_stage_base_captured = false


func _step_camera_focus(delta: float) -> void:
	if not _cam_active or delta <= 0.0:
		return
	if _effective_reduced_motion() or _speed >= 3.5:
		reset_camera_focus()
		return
	_cam_elapsed += delta
	var total_sec: float = _cam_in_sec + _cam_hold_sec + _cam_return_sec
	if _cam_elapsed >= total_sec:
		reset_camera_focus()
		return
	_apply_camera_zoom_sample()


func _apply_camera_zoom_sample() -> void:
	var z: float = 1.0
	if _cam_elapsed < _cam_in_sec:
		var u_in: float = clampf(_cam_elapsed / maxf(0.01, _cam_in_sec), 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - u_in, 2.2)
		z = lerpf(1.0, _cam_target_zoom, ease_out)
	elif _cam_elapsed < _cam_in_sec + _cam_hold_sec:
		z = _cam_target_zoom
	else:
		var u_ret: float = clampf((_cam_elapsed - _cam_in_sec - _cam_hold_sec) / maxf(0.01, _cam_return_sec), 0.0, 1.0)
		var ease_io: float = u_ret * u_ret * (3.0 - 2.0 * u_ret)
		z = lerpf(_cam_target_zoom, 1.0, ease_io)
	_cam_current_zoom = z
	_apply_camera_targets_scale(Vector2(z, z), _cam_focus_pt)


func _apply_camera_targets_scale(sc: Vector2, pivot_pt: Vector2) -> void:
	var applied: bool = false
	for tgt in _camera_targets:
		if is_instance_valid(tgt):
			if sc != Vector2.ONE:
				tgt.pivot_offset = pivot_pt
			tgt.scale = sc
			applied = true
	if not applied:
		var stage: Control = _anchor_control("vfx_stage")
		if stage != null:
			if sc != Vector2.ONE:
				stage.pivot_offset = pivot_pt
			stage.scale = sc


# ---------------------------------------------------------------------------
# Internal: Flash Budget, Natural Living Speed Scaling, Coordinates & Domain Loader
# ---------------------------------------------------------------------------

func _effective_reduced_motion() -> bool:
	return _reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1


func _speed_scale() -> float:
	if _speed < 0.75:
		return 2.60
	if _speed <= 1.25:
		return 1.38
	if _speed <= 2.75:
		return 0.78
	return 0.42


func _scale_beat_ms(raw_ms: int) -> int:
	return maxi(MIN_BEAT_MS, int(round(float(maxi(0, raw_ms)) * _speed_scale())))


## Dedicated flight-time scaler for traveling projectiles (`_spawn_energy_bolt*` and moving
## flight props/trails): adds an extra 1.30x travel-time boost on top of `_speed_scale()` so
## 1x bolts glide readably (~500-760 ms) and 0.5x bolts sail majestically (~1.0-1.55 s) while
## keeping impacts, hit-stop, and rings snappy.
func _scale_flight_ms(base_ms: int) -> int:
	var scaled: int = int(round(float(maxi(0, base_ms)) * _speed_scale() * 1.30))
	if _speed < 0.75:
		return clampi(scaled, 1000, 1550)
	if _speed <= 1.25:
		return clampi(scaled, 500, 760)
	if _speed <= 2.75:
		return clampi(scaled, 260, 440)
	return maxi(MIN_BEAT_MS, mini(scaled, 260))


func _scale_delay_ms(raw_delay_ms: int) -> int:
	return maxi(0, int(round(float(maxi(0, raw_delay_ms)) * _speed_scale())))


func _prune_flash_window(now_ms: int) -> void:
	var kept: Array[int] = []
	for ts in _flash_timestamps_ms:
		if now_ms >= ts and (now_ms - ts) < FLASH_WINDOW_MS:
			kept.append(ts)
	_flash_timestamps_ms = kept


func _try_consume_flash_slot() -> bool:
	if _effective_reduced_motion():
		_last_flash_downgraded = true
		return false
	_prune_flash_window(_flash_clock_ms)
	if _flash_timestamps_ms.size() >= MAX_FLASHES_PER_SEC:
		_last_flash_downgraded = true
		return false
	_flash_timestamps_ms.append(_flash_clock_ms)
	_last_flash_downgraded = false
	return true


func _anchor_control(key: String) -> Control:
	if not _anchors.has(key):
		return null
	var v: Variant = _anchors[key]
	if is_instance_valid(v) and v is Control:
		return v as Control
	return null


func _stage_size() -> Vector2:
	var stage: Control = _anchor_control("vfx_stage")
	if stage != null and stage.size.x > 1.0 and stage.size.y > 1.0:
		return stage.size
	return Vector2(1200.0, 360.0)


func _portrait_local_rect(side: String) -> Rect2:
	var stage: Control = _anchor_control("vfx_stage")
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	var sz: Vector2 = _stage_size()
	if stage != null and pnode != null and stage.is_inside_tree() and pnode.is_inside_tree():
		var gr: Rect2 = pnode.get_global_rect()
		if gr.size.x > 1.0 and gr.size.y > 1.0:
			var inv := stage.get_global_transform().affine_inverse()
			var tl: Vector2 = inv * gr.position
			var br: Vector2 = inv * (gr.position + gr.size)
			return Rect2(tl, br - tl)
	var fallback_sz := Vector2(180.0, 230.0)
	var c := Vector2(sz.x * 0.14, sz.y * 0.5) if side == "A" else Vector2(sz.x * 0.86, sz.y * 0.5)
	return Rect2(c - fallback_sz * 0.5, fallback_sz)


func _portrait_local_center(side: String) -> Vector2:
	return _portrait_local_rect(side).get_center()


## Inner facing border of [param side]'s portrait (facing Clash Stage) used as the
## attacker's weapon launch edge.
func _portrait_facing_edge(side: String) -> Vector2:
	var r: Rect2 = _portrait_local_rect(side)
	var inward: float = 1.0 if side == "A" else -1.0
	return r.get_center() + Vector2(inward * (r.size.x * 0.46), 0.0)


## Inner chest impact center of [param side]'s portrait: nudged slightly toward the facing
## edge from exact geometric center so unblocked strikes connect solidly into the fighter
## instead of stopping outside the portrait bezel.
func _portrait_hit_center(side: String) -> Vector2:
	var center: Vector2 = _portrait_local_center(side)
	var facing_edge: Vector2 = _portrait_facing_edge(side)
	return center.lerp(facing_edge, 0.14) + Vector2(0.0, 6.0)


## Samples a randomized hit impact coordinate inside [param side]'s portrait interior (when
## [param ward_intercept] is false) or vertically along the rectangular Ward barrier's facing edge
## (when [param ward_intercept] is true), using anti-clumping so consecutive hits spread naturally.
func _portrait_random_hit_point(side: String, ward_intercept: bool = false, spread_mult: float = 1.0) -> Vector2:
	var s: String = _norm_side(side)
	var r: Rect2 = _portrait_local_rect(s)
	var eff_mult: float = clampf(spread_mult, 0.25, 1.15)
	if _effective_reduced_motion():
		eff_mult = minf(eff_mult, 0.55)
	var prev_key: String = "%s_%s" % [s, "ward" if ward_intercept else "body"]
	var prev: Variant = _last_hit_offset.get(prev_key, null)

	if ward_intercept:
		var barrier_center: Vector2 = _ward_barrier_local_center(s)
		var max_dy: float = r.size.y * 0.32 * eff_mult
		var dy: float = _hit_rng.randf_range(-max_dy, max_dy)
		var min_sep_y: float = minf(24.0, max_dy * 0.85)
		if prev is Vector2 and absf(dy - (prev as Vector2).y) < min_sep_y:
			var cand_dy: float = _hit_rng.randf_range(-max_dy, max_dy)
			if absf(cand_dy - (prev as Vector2).y) >= min_sep_y:
				dy = cand_dy
			else:
				var opp_sign: float = -1.0 if (prev as Vector2).y >= 0.0 else 1.0
				dy = opp_sign * _hit_rng.randf_range(max_dy * 0.38, max_dy)
		var w_off := Vector2(0.0, dy)
		_last_hit_offset[prev_key] = w_off
		return barrier_center + w_off

	var center: Vector2 = r.get_center()
	var max_dx: float = r.size.x * 0.30 * eff_mult
	var max_dy_up: float = r.size.y * 0.32 * eff_mult
	var max_dy_dn: float = r.size.y * 0.34 * eff_mult
	var offset := Vector2(
		_hit_rng.randf_range(-max_dx, max_dx),
		_hit_rng.randf_range(-max_dy_up, max_dy_dn)
	)
	var min_sep: float = minf(24.0, minf(max_dx, max_dy_up) * 0.90)
	if prev is Vector2 and offset.distance_to(prev as Vector2) < min_sep:
		var cand := Vector2(
			_hit_rng.randf_range(-max_dx, max_dx),
			_hit_rng.randf_range(-max_dy_up, max_dy_dn)
		)
		if cand.distance_to(prev as Vector2) >= min_sep:
			offset = cand
		else:
			var sx: float = -1.0 if (prev as Vector2).x >= 0.0 else 1.0
			var sy: float = -1.0 if (prev as Vector2).y >= 0.0 else 1.0
			offset = Vector2(
				sx * _hit_rng.randf_range(max_dx * 0.35, max_dx),
				sy * _hit_rng.randf_range(max_dy_up * 0.35, max_dy_dn if sy > 0.0 else max_dy_up)
			)
	_last_hit_offset[prev_key] = offset
	return center + offset


func _portrait_scale_ratio(side: String) -> float:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode != null and pnode.size.x > 1.0:
		return clampf(pnode.size.x / 200.0, 0.65, 1.25)
	return 1.0


func _ward_shield_stage_rect(side: String) -> Rect2:
	var s: String = _norm_side(side)
	var r: Rect2 = _portrait_local_rect(s)
	var grow_px: float = 10.0 if r.size.x < 175.0 else 14.0
	var host_rect: Rect2 = r.grow(grow_px)
	var host: Control = _anchor_control("ward_ring_a" if s == "A" else "ward_ring_b")
	var stage: Control = _anchor_control("vfx_stage")
	if host != null and stage != null and host.size.x > 1.0 and host.size.y > 1.0:
		if host.is_inside_tree() and stage.is_inside_tree():
			var gr: Rect2 = host.get_global_rect()
			if gr.size.x > 1.0 and gr.size.y > 1.0:
				var inv: Transform2D = stage.get_global_transform().affine_inverse()
				host_rect = Rect2(inv * gr.position, gr.size)
		else:
			host_rect = Rect2(host.position, host.size)
	var hsz: Vector2 = host_rect.size
	var scale_r: float = clampf(hsz.x / 228.0, 0.72, 1.20)
	var outer_idx: int = maxi(0, _outermost_active_ward_index(s))
	var fi: float = float(outer_idx)
	var out_sign: float = 1.0 if s == "A" else -1.0
	var base_shield_h: float = hsz.y + roundf(42.0 * scale_r)
	var shield_h: float = roundf(base_shield_h * (1.0 + fi * 0.065))
	var shield_w: float = roundf(shield_h * 0.75)
	var extra_h: float = shield_h - base_shield_h
	var base_x: float = (hsz.x - roundf(shield_w * 0.44)) if s == "A" else (roundf(shield_w * 0.44) - shield_w)
	var shield_x: float = base_x + out_sign * fi * roundf(14.0 * scale_r)
	var shield_y: float = -roundf(21.0 * scale_r) - roundf(extra_h * 0.5)
	return Rect2(host_rect.position + Vector2(shield_x, shield_y), Vector2(shield_w, shield_h))


func _ward_barrier_local_center(side: String) -> Vector2:
	var s: String = _norm_side(side)
	var shield_rect: Rect2 = _ward_shield_stage_rect(s)
	# Aligns exactly with the luminous outer lotus/rim arc (u_x = 0.70 / 0.30 mirrored) of ward_spirit_barrier.webp.
	var rim_u: float = 0.70 if s == "A" else 0.30
	return Vector2(shield_rect.position.x + shield_rect.size.x * rim_u, shield_rect.get_center().y)


func _portrait_global_center(side: String) -> Vector2:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode != null and pnode.is_inside_tree():
		var gr: Rect2 = pnode.get_global_rect()
		if gr.size.x > 1.0 and gr.size.y > 1.0:
			return gr.get_center()
	return _portrait_local_center(side)


## Inner facing upper-shoulder edge of [param side]'s portrait aligned with the Tier-1/2
## framed painted icon callout so the player's eye traces Framed Icon -> Brush Stroke -> Impact.
func _portrait_callout_launch_edge(side: String) -> Vector2:
	var r: Rect2 = _portrait_local_rect(side)
	var inward: float = 1.0 if side == "A" else -1.0
	var launch_y: float = r.position.y + r.size.y * 0.28
	return Vector2(r.get_center().x + inward * (r.size.x * 0.48), launch_y)


func _origin_point_for_archetype(archetype: String, caster_side: String, tier: int = 0) -> Vector2:
	if archetype == "spirit_beast_swoop" or archetype == "insect_swarm_cloud":
		var stage: Control = _anchor_control("vfx_stage")
		var sk: Control = _anchor_control("sidekick_a" if caster_side == "A" else "sidekick_b")
		if stage != null and sk != null and sk.visible and stage.is_inside_tree() and sk.is_inside_tree():
			var gr: Rect2 = sk.get_global_rect()
			if gr.size.x > 1.0 and gr.size.y > 1.0:
				return stage.get_global_transform().affine_inverse() * gr.get_center()
		var fallback_pt: Vector2 = _portrait_facing_edge(caster_side)
		return fallback_pt + Vector2(28.0 if caster_side == "A" else -28.0, 44.0)
	if tier == 1 or tier == 2:
		return _portrait_callout_launch_edge(caster_side)
	return _portrait_facing_edge(caster_side)


## Resolves the painted art icon texture: prefers already-cached [param meta]["art_icon"] from
## [FightScreen], then falls back to cached disk/resource loading of [param recipe]["icon_path"].
func _resolve_art_icon_texture(recipe: Dictionary, meta: Dictionary) -> Texture2D:
	if meta.has("art_icon") and meta["art_icon"] is Texture2D:
		return meta["art_icon"] as Texture2D
	var path: String = str(recipe.get("icon_path", meta.get("icon_path", ""))).strip_edges()
	if path == "":
		return null
	return _load_icon_texture(path)


func _load_icon_texture(path: String) -> Texture2D:
	var clean: String = path.strip_edges()
	if clean == "":
		return null
	if _icon_cache.has(clean):
		return _icon_cache[clean] as Texture2D
	if ResourceLoader.exists(clean):
		var loaded: Resource = ResourceLoader.load(clean)
		if loaded is Texture2D:
			_icon_cache[clean] = loaded
			return loaded as Texture2D
	if FileAccess.file_exists(clean):
		var abs_p: String = ProjectSettings.globalize_path(clean)
		if abs_p != "":
			var img := Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				if not img.has_mipmaps():
					img.generate_mipmaps()
				var tex := ImageTexture.create_from_image(img)
				_icon_cache[clean] = tex
				return tex
	return null


## Loads ONLY Tier-3 HD panoramic domain backgrounds (`res://assets/vfx/masks/domains/*.webp`).
## Zero art/ward/base sprite stamp loading exists anywhere in FightVfxLayer.
func _resolve_domain_texture(mask_key: String) -> Texture2D:
	var clean: String = mask_key.strip_edges()
	var cache_key: String = clean if clean != "" else "__proc_domain"
	if _domain_cache.has(cache_key):
		return _domain_cache[cache_key] as Texture2D

	var candidates: Array[String] = []
	if clean.begins_with("res://assets/vfx/masks/domains/"):
		candidates.append(clean)
	elif clean != "" and not clean.begins_with("res://"):
		var fname: String = clean if clean.ends_with(".webp") else (clean + ".webp")
		candidates.append("res://assets/vfx/masks/domains/" + fname)

	for path in candidates:
		if ResourceLoader.exists(path):
			var loaded: Resource = ResourceLoader.load(path)
			if loaded is Texture2D:
				_domain_cache[cache_key] = loaded
				return loaded as Texture2D
		elif FileAccess.file_exists(path):
			var abs_p: String = ProjectSettings.globalize_path(path)
			if abs_p != "":
				var img := Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					if not img.has_mipmaps():
						img.generate_mipmaps()
					var disk_tex := ImageTexture.create_from_image(img)
					_domain_cache[cache_key] = disk_tex
					return disk_tex

	var fallback: ImageTexture = _build_procedural_domain_fallback()
	_domain_cache[cache_key] = fallback
	return fallback


func _build_procedural_domain_fallback() -> ImageTexture:
	var w: int = 128
	var h: int = 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v: float = (float(y) + 0.5) / float(h)
		for x in w:
			var u: float = (float(x) + 0.5) / float(w)
			var wave1: float = 0.5 + 0.5 * sin(u * TAU * 2.0 + sin(v * PI * 3.0) * 1.1)
			var wave2: float = 0.5 + 0.5 * cos(u * TAU * 3.5 - v * PI * 2.0)
			var edge_fade: float = sin(u * PI) * sin(v * PI)
			var lum: float = clampf((wave1 * 0.6 + wave2 * 0.4) * pow(edge_fade, 0.55), 0.0, 1.0)
			img.set_pixel(x, y, Color(lum, lum, lum, 1.0))
	return ImageTexture.create_from_image(img)


func _get_white_texture() -> ImageTexture:
	if _white_tex != null:
		return _white_tex
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


func _get_spark_texture() -> ImageTexture:
	if _spark_tex != null:
		return _spark_tex
	var sz: int = 16
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = pow(clampf(1.0 - r, 0.0, 1.0), 1.8)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_spark_tex = ImageTexture.create_from_image(img)
	return _spark_tex


func _load_prop_texture(path: String) -> Texture2D:
	var clean: String = path.strip_edges()
	if clean == "":
		return null
	if _prop_cache.has(clean):
		return _prop_cache[clean] as Texture2D
	if ResourceLoader.exists(clean):
		var loaded: Resource = ResourceLoader.load(clean)
		if loaded is Texture2D:
			_prop_cache[clean] = loaded
			return loaded as Texture2D
	if FileAccess.file_exists(clean):
		var abs_p: String = ProjectSettings.globalize_path(clean)
		if abs_p != "":
			var img := Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				if not img.has_mipmaps():
					img.generate_mipmaps()
				var tex := ImageTexture.create_from_image(img)
				_prop_cache[clean] = tex
				return tex
	return null


func _load_external_texture(raw_path: String) -> Texture2D:
	var clean: String = raw_path.strip_edges()
	if clean == "":
		return null
	var candidates: Array[String] = [clean]
	if not clean.begins_with("res://") and not clean.begins_with("user://") and not clean.is_absolute_path():
		candidates.append("res://" + clean.trim_prefix("./"))
	for cand in candidates:
		if cand.begins_with("res://") and ResourceLoader.exists(cand):
			var loaded: Resource = ResourceLoader.load(cand)
			if loaded is Texture2D:
				return loaded as Texture2D
		var disk_p: String = ProjectSettings.globalize_path(cand) if (cand.begins_with("res://") or cand.begins_with("user://")) else cand
		if FileAccess.file_exists(cand) or FileAccess.file_exists(disk_p):
			var img := Image.load_from_file(disk_p)
			if img != null and not img.is_empty():
				if not img.has_mipmaps():
					img.generate_mipmaps()
				return ImageTexture.create_from_image(img)
	return null


# ---------------------------------------------------------------------------
# Internal: Geometry, Curve Builders & Deterministic Mote Helpers
# ---------------------------------------------------------------------------

func _next_seed() -> int:
	_seed_counter = (_seed_counter + 1) % 100000
	return _seed_counter


static func _hash01(n: int) -> float:
	var x: float = sin(float(n) * 12.9898 + 78.233) * 43758.5453
	return x - floor(x)


static func _straight_line(p0: Vector2, p1: Vector2, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = maxi(2, steps)
	for i in n + 1:
		pts.append(p0.lerp(p1, float(i) / float(n)))
	return pts


static func _quad_bezier(p0: Vector2, ctrl: Vector2, p1: Vector2, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = maxi(4, steps)
	for i in n + 1:
		var t: float = float(i) / float(n)
		var q0: Vector2 = p0.lerp(ctrl, t)
		var q1: Vector2 = ctrl.lerp(p1, t)
		pts.append(q0.lerp(q1, t))
	return pts


static func _cubic_bezier(p0: Vector2, c1: Vector2, c2: Vector2, p1: Vector2, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = maxi(6, steps)
	for i in n + 1:
		var t: float = float(i) / float(n)
		var u: float = 1.0 - t
		var pt: Vector2 = (u * u * u) * p0 + (3.0 * u * u * t) * c1 + (3.0 * u * t * t) * c2 + (t * t * t) * p1
		pts.append(pt)
	return pts


static func _wave_curve(p0: Vector2, p1: Vector2, amp: float, cycles: float, phase: float, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = maxi(8, steps)
	var dir: Vector2 = (p1 - p0).normalized()
	var perp := Vector2(-dir.y, dir.x)
	for i in n + 1:
		var t: float = float(i) / float(n)
		var env: float = sin(t * PI)
		var offset: float = sin(t * TAU * cycles + phase) * amp * env
		pts.append(p0.lerp(p1, t) + perp * offset)
	return pts


static func _jagged_bolt(p0: Vector2, p1: Vector2, segs: int, jitter_px: float, seed_v: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = maxi(4, segs)
	var dir: Vector2 = (p1 - p0).normalized()
	var perp := Vector2(-dir.y, dir.x)
	for i in n + 1:
		var t: float = float(i) / float(n)
		var base: Vector2 = p0.lerp(p1, t)
		if i == 0 or i == n:
			pts.append(base)
		else:
			var side_sign: float = 1.0 if (i % 2 == 0) else -1.0
			var mag: float = (0.35 + 0.65 * _hash01(seed_v + i * 17)) * jitter_px * sin(t * PI)
			pts.append(base + perp * side_sign * mag)
	return pts


func _portrait_border_loop(side: String, grow_px: float) -> PackedVector2Array:
	var r: Rect2 = _portrait_local_rect(side).grow(grow_px)
	var tl := r.position
	var tr := Vector2(r.position.x + r.size.x, r.position.y)
	var br := r.position + r.size
	var bl := Vector2(r.position.x, r.position.y + r.size.y)
	var pts := PackedVector2Array()
	var corners: Array[Vector2] = [tl, tr, br, bl, tl]
	for seg in 4:
		var a: Vector2 = corners[seg]
		var b: Vector2 = corners[seg + 1]
		for k in 6:
			pts.append(a.lerp(b, float(k) / 6.0))
	pts.append(tl)
	return pts


static func _octagon_frame(center: Vector2, half_ext: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cx: float = half_ext.x * 0.42
	var cy: float = half_ext.y * 0.42
	var verts: Array[Vector2] = [
		center + Vector2(-cx, -half_ext.y),
		center + Vector2(cx, -half_ext.y),
		center + Vector2(half_ext.x, -cy),
		center + Vector2(half_ext.x, cy),
		center + Vector2(cx, half_ext.y),
		center + Vector2(-cx, half_ext.y),
		center + Vector2(-half_ext.x, cy),
		center + Vector2(-half_ext.x, -cy),
		center + Vector2(-cx, -half_ext.y),
	]
	for i in verts.size() - 1:
		for k in 3:
			pts.append(verts[i].lerp(verts[i + 1], float(k) / 3.0))
	pts.append(verts[0])
	return pts


static func _sample_rect_perimeter(r: Rect2, u: float) -> Vector2:
	var w: float = r.size.x
	var h: float = r.size.y
	var total: float = 2.0 * (w + h)
	var s: float = fposmod(u, 1.0) * total
	if s < w:
		return Vector2(r.position.x + s, r.position.y)
	s -= w
	if s < h:
		return Vector2(r.position.x + w, r.position.y + s)
	s -= h
	if s < w:
		return Vector2(r.position.x + w - s, r.position.y + h)
	s -= w
	return Vector2(r.position.x, r.position.y + h - s)


static func _mote_style_for_element(element: String) -> String:
	match element.strip_edges().to_lower():
		"bang", "ice", "cold", "kim", "metal", "tho", "earth", "phys", "physical":
			return "shard"
		"moc", "wood", "blood", "heal":
			return "petal"
		"quang", "light":
			return "star"
		"hoa", "fire", "soul", "loi", "lightning", "thunder":
			return "ember"
		_:
			return "ink_drop"


func _build_inward_charge_motes(center: Vector2, tint: Color, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s: int = _next_seed()
	for k in count:
		var ang: float = (float(k) / maxf(1.0, float(count))) * TAU + _hash01(s + k * 7) * 0.45
		var rad: float = 68.0 + 44.0 * _hash01(s + k * 11)
		var p0: Vector2 = center + Vector2(cos(ang) * rad, sin(ang) * rad)
		var tang_ang: float = ang + 0.55
		var ctrl: Vector2 = center + Vector2(cos(tang_ang) * rad * 0.48, sin(tang_ang) * rad * 0.48)
		out.append({
			"p0": p0,
			"ctrl": ctrl,
			"p1": center,
			"wave": 5.0 + 4.0 * _hash01(s + k * 13),
			"phase": float(k) * 0.65,
			"delay_f": float(k % 4) * 0.035,
			"size": 2.4 + 1.8 * _hash01(s + k * 17),
			"alpha": 0.92,
			"col": tint,
		})
	return out


func _build_trail_motes(p0: Vector2, ctrl: Vector2, p1: Vector2, tint: Color, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s: int = _next_seed()
	for k in count:
		out.append({
			"p0": p0 + Vector2(0.0, (_hash01(s + k * 3) - 0.5) * 26.0),
			"ctrl": ctrl + Vector2(0.0, (_hash01(s + k * 7) - 0.5) * 52.0),
			"p1": p1 + Vector2(0.0, (_hash01(s + k * 11) - 0.5) * 44.0),
			"wave": 7.5 + 4.5 * _hash01(s + k * 17),
			"phase": float(k) * 0.78,
			"delay_f": float(k % 4) * 0.045,
			"size": 2.2 + 1.5 * _hash01(s + k * 13),
			"alpha": 0.88,
			"col": tint,
		})
	return out


func _build_directional_motes(origin: Vector2, dir: Vector2, tint: Color, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s: int = _next_seed()
	var base_ang: float = dir.angle()
	for i in count:
		var spread: float = (_hash01(s + i * 7) - 0.5) * 0.95
		var spd: float = 34.0 + 48.0 * _hash01(s + i * 13)
		var ang: float = base_ang + spread
		out.append({
			"pos": origin + Vector2((_hash01(s + i * 3) - 0.5) * 14.0, (_hash01(s + i * 5) - 0.5) * 14.0),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd),
			"grav": 52.0,
			"size": 2.2 + 1.8 * _hash01(s + i * 19),
			"rot": ang,
			"spin": 2.2 if i % 2 == 0 else -2.2,
			"alpha": 0.88,
			"col": tint,
		})
	return out


func _build_element_motes(origin: Vector2, element: String, tint: Color, count: int, dir_sign: float, gentle: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s: int = _next_seed()
	var k: String = element.strip_edges().to_lower()
	var rising: bool = k in ["hoa", "fire", "soul", "quang", "light", "heal"]
	for i in count:
		var ang: float = (float(i) / maxf(1.0, float(count))) * TAU + _hash01(s + i * 7) * 0.4
		var spd: float = (18.0 if gentle else 44.0) + (24.0 if gentle else 46.0) * _hash01(s + i * 11)
		var vel: Vector2 = Vector2(cos(ang) * spd + dir_sign * (8.0 if gentle else 18.0), sin(ang) * spd * 0.72 + (-24.0 if rising else 8.0))
		out.append({
			"pos": origin + Vector2((_hash01(s + i * 3) - 0.5) * 26.0, (_hash01(s + i * 5) - 0.5) * 32.0),
			"vel": vel,
			"grav": -18.0 if rising else (40.0 if gentle else 92.0),
			"sway": 12.0,
			"phase": float(i) * 0.8,
			"delay_f": float(i % 4) * 0.035,
			"size": 2.4 + 1.8 * _hash01(s + i * 17),
			"rot": ang,
			"spin": 2.6 if i % 2 == 0 else -2.6,
			"alpha": 0.86,
			"col": tint.lerp(_COLOR_IVORY, 0.22 * _hash01(s + i * 23)),
		})
	return out


static func _wide_track_title(raw: String) -> String:
	var clean: String = raw.strip_edges()
	if clean.length() > 26:
		return clean
	var chars: PackedStringArray = PackedStringArray()
	for i in clean.length():
		chars.append(clean.substr(i, 1))
	return " ".join(chars)


func _apply_hue_shift(col: Color, shift_deg: float) -> Color:
	if is_zero_approx(shift_deg):
		return col
	var scale: float = 0.35 if _colourblind else 1.0
	var h: float = fposmod(col.h + (shift_deg * scale) / 360.0, 1.0)
	return Color.from_hsv(h, col.s, col.v, col.a)


static func _norm_side(side: String, fallback: String = "A") -> String:
	var s: String = side.strip_edges().to_upper()
	if s == "A" or s == "B":
		return s
	return fallback


static func _ease_out_cubic(t: float) -> float:
	var inv: float = 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - inv * inv * inv


static func _ease_in_out_quad(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return 2.0 * c * c if c < 0.5 else 1.0 - pow(-2.0 * c + 2.0, 2.0) * 0.5


## Hermite interpolation between [param edge0] and [param edge1] for scalar [param x] in [0, 1].
static func smoothstep_f(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _fade_envelope(p: float, fade_in_end: float, fade_out_start: float) -> float:
	if p < fade_in_end:
		return clampf(p / maxf(0.001, fade_in_end), 0.0, 1.0)
	if p > fade_out_start:
		return clampf(1.0 - (p - fade_out_start) / maxf(0.001, 1.0 - fade_out_start), 0.0, 1.0)
	return 1.0


static func _free_entry_nodes(entries: Array[Dictionary]) -> void:
	for item in entries:
		_detach_and_free(item.get("node"))
		_detach_and_free(item.get("sprite_node"))


static func _detach_and_free(node_v: Variant) -> void:
	if not is_instance_valid(node_v) or not (node_v is Node):
		return
	var node: Node = node_v as Node
	var parent: Node = node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.queue_free()
