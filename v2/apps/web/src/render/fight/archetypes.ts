/**
 * 28-archetype choreography table, 5 parametric signature keys, and non-recipe asset catalogs
 * ported from `vfx_census.json` and `fight_vfx_layer.gd` (including all 27 props, 14 xianxia rigs,
 * 8 status auras, 8 companions, 10 ward shells, 3 tribulation overlays, and 15 trib_* flipbooks).
 */

import type { Vec2 } from "./fighter_visual.js";

/** Canonical 28 VFX archetypes from `vfx_recipes.json` and `vfx_census.json`. */
export const VFX_ARCHETYPE_NAMES = [
  "single_slash", "cross_x_cleave", "crescent_wave", "triple_flurry",
  "spear_pierce", "sword_rain_barrage", "giant_descending_blade", "palm_imprint_slam",
  "chain_bind_pull", "lightning_pillar", "chain_lightning_fork", "phoenix_sweep",
  "tidal_surge", "ice_lance_shatter", "vine_snare_bloom", "meteor_stone_drop",
  "gale_vortex", "eclipse_shadow_tear", "starlight_constellation_drop", "bagua_array_lock",
  "calligraphy_talisman_stamp", "guqin_acoustic_ripples", "bell_shockwave_toll", "soul_lantern_drain",
  "blood_lotus_burst", "spirit_beast_swoop", "insect_swarm_cloud", "mirror_reflect_prism",
] as const;

export type VfxArchetypeName = (typeof VFX_ARCHETYPE_NAMES)[number];

/** Compact choreography recipe for one of the 28 archetypes. */
export interface ArchetypeSpec {
  readonly style: "slash" | "beam" | "bolt" | "drop" | "ring" | "array" | "swarm" | "mirror";
  readonly boltMode: 0 | 1 | 2 | 3;
  readonly beamStyle: 0 | 1 | 2;
  readonly auraMode: 0 | 1 | 2 | 3 | 4 | 5;
  readonly daoMotif: 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7;
  readonly outerBand: 0 | 1 | 2 | 3 | 4 | 5;
  readonly ringCount: 1 | 2 | 3;
  readonly defaultCount: number;
  readonly defaultPath: PathStyle;
  readonly useFissure: boolean;
  readonly arcSpanDeg: number;
}

export type PathStyle =
  | "behind_encircle" | "ceiling_ricochet" | "floor_skitter" | "ground_up"
  | "high_arc" | "low_sweep" | "orbital_spiral" | "qi_beam"
  | "radial_wave" | "s_curve" | "sky_rain" | "twin_pincer";

export type VolleyPattern =
  | "converging_ring" | "fan_barrage" | "single_heavy" | "staggered_echo"
  | "sustained_beam" | "triple_burst" | "twin_parallel";

export type HeadStyle =
  | "crescent_slash" | "heavy_orb" | "lance_bolt" | "needle_dart"
  | "seismic_spike" | "sonic_ring" | "swarm_wisp" | "whip_ribbon";

/** All 5 parametric signature keys (`vfx_census.json`). */
export interface SignatureParams {
  readonly head_style: HeadStyle;
  readonly path_style: PathStyle;
  readonly projectile_count: number;
  readonly prop_id: string;
  readonly volley_pattern: VolleyPattern;
}

/** Allowed special art IDs outside data-driven `vfx_recipes.json` (`vfx_census.json`). */
export const SPECIAL_ART_IDS = ["basic_attack", "phu_bao", "tribulation_strike"] as const;

export const ARCHETYPE_TABLE: Readonly<Record<VfxArchetypeName, ArchetypeSpec>> = {
  single_slash: { style: "slash", boltMode: 1, beamStyle: 0, auraMode: 0, daoMotif: 4, outerBand: 3, ringCount: 1, defaultCount: 1, defaultPath: "low_sweep", useFissure: false, arcSpanDeg: 35 },
  cross_x_cleave: { style: "slash", boltMode: 1, beamStyle: 0, auraMode: 0, daoMotif: 4, outerBand: 3, ringCount: 2, defaultCount: 2, defaultPath: "twin_pincer", useFissure: false, arcSpanDeg: 62 },
  crescent_wave: { style: "bolt", boltMode: 1, beamStyle: 0, auraMode: 0, daoMotif: 4, outerBand: 3, ringCount: 1, defaultCount: 2, defaultPath: "low_sweep", useFissure: false, arcSpanDeg: 22 },
  triple_flurry: { style: "slash", boltMode: 1, beamStyle: 0, auraMode: 0, daoMotif: 4, outerBand: 3, ringCount: 2, defaultCount: 3, defaultPath: "s_curve", useFissure: false, arcSpanDeg: 48 },
  spear_pierce: { style: "beam", boltMode: 2, beamStyle: 0, auraMode: 0, daoMotif: 4, outerBand: 3, ringCount: 1, defaultCount: 1, defaultPath: "qi_beam", useFissure: false, arcSpanDeg: 0 },
  sword_rain_barrage: { style: "drop", boltMode: 2, beamStyle: 0, auraMode: 5, daoMotif: 4, outerBand: 3, ringCount: 2, defaultCount: 6, defaultPath: "sky_rain", useFissure: false, arcSpanDeg: 14 },
  giant_descending_blade: { style: "drop", boltMode: 2, beamStyle: 0, auraMode: 0, daoMotif: 4, outerBand: 3, ringCount: 2, defaultCount: 1, defaultPath: "sky_rain", useFissure: true, arcSpanDeg: -75 },
  palm_imprint_slam: { style: "drop", boltMode: 0, beamStyle: 0, auraMode: 4, daoMotif: 7, outerBand: 4, ringCount: 3, defaultCount: 1, defaultPath: "high_arc", useFissure: true, arcSpanDeg: 0 },
  chain_bind_pull: { style: "bolt", boltMode: 3, beamStyle: 2, auraMode: 2, daoMotif: 7, outerBand: 4, ringCount: 2, defaultCount: 3, defaultPath: "twin_pincer", useFissure: false, arcSpanDeg: 18 },
  lightning_pillar: { style: "beam", boltMode: 2, beamStyle: 1, auraMode: 0, daoMotif: 0, outerBand: 3, ringCount: 3, defaultCount: 1, defaultPath: "sky_rain", useFissure: true, arcSpanDeg: -90 },
  chain_lightning_fork: { style: "beam", boltMode: 2, beamStyle: 1, auraMode: 0, daoMotif: 0, outerBand: 3, ringCount: 2, defaultCount: 3, defaultPath: "ceiling_ricochet", useFissure: false, arcSpanDeg: 12 },
  phoenix_sweep: { style: "bolt", boltMode: 0, beamStyle: 0, auraMode: 0, daoMotif: 6, outerBand: 5, ringCount: 2, defaultCount: 3, defaultPath: "high_arc", useFissure: false, arcSpanDeg: 28 },
  tidal_surge: { style: "bolt", boltMode: 3, beamStyle: 0, auraMode: 4, daoMotif: 6, outerBand: 5, ringCount: 3, defaultCount: 4, defaultPath: "floor_skitter", useFissure: false, arcSpanDeg: 15 },
  ice_lance_shatter: { style: "bolt", boltMode: 2, beamStyle: 2, auraMode: 3, daoMotif: 5, outerBand: 3, ringCount: 2, defaultCount: 4, defaultPath: "high_arc", useFissure: false, arcSpanDeg: 10 },
  vine_snare_bloom: { style: "bolt", boltMode: 3, beamStyle: 0, auraMode: 1, daoMotif: 1, outerBand: 2, ringCount: 2, defaultCount: 4, defaultPath: "ground_up", useFissure: false, arcSpanDeg: 20 },
  meteor_stone_drop: { style: "drop", boltMode: 0, beamStyle: 0, auraMode: 4, daoMotif: 7, outerBand: 4, ringCount: 3, defaultCount: 3, defaultPath: "sky_rain", useFissure: true, arcSpanDeg: -50 },
  gale_vortex: { style: "bolt", boltMode: 3, beamStyle: 0, auraMode: 5, daoMotif: 6, outerBand: 5, ringCount: 3, defaultCount: 4, defaultPath: "orbital_spiral", useFissure: false, arcSpanDeg: 40 },
  eclipse_shadow_tear: { style: "beam", boltMode: 1, beamStyle: 2, auraMode: 2, daoMotif: 2, outerBand: 1, ringCount: 2, defaultCount: 2, defaultPath: "behind_encircle", useFissure: false, arcSpanDeg: 32 },
  starlight_constellation_drop: { style: "drop", boltMode: 0, beamStyle: 2, auraMode: 5, daoMotif: 2, outerBand: 1, ringCount: 3, defaultCount: 5, defaultPath: "sky_rain", useFissure: false, arcSpanDeg: -35 },
  bagua_array_lock: { style: "array", boltMode: 0, beamStyle: 2, auraMode: 3, daoMotif: 0, outerBand: 0, ringCount: 3, defaultCount: 1, defaultPath: "radial_wave", useFissure: false, arcSpanDeg: 0 },
  calligraphy_talisman_stamp: { style: "array", boltMode: 2, beamStyle: 0, auraMode: 0, daoMotif: 7, outerBand: 4, ringCount: 2, defaultCount: 2, defaultPath: "high_arc", useFissure: true, arcSpanDeg: 0 },
  guqin_acoustic_ripples: { style: "ring", boltMode: 3, beamStyle: 2, auraMode: 3, daoMotif: 3, outerBand: 2, ringCount: 3, defaultCount: 3, defaultPath: "radial_wave", useFissure: false, arcSpanDeg: 0 },
  bell_shockwave_toll: { style: "ring", boltMode: 0, beamStyle: 0, auraMode: 3, daoMotif: 3, outerBand: 0, ringCount: 3, defaultCount: 1, defaultPath: "radial_wave", useFissure: true, arcSpanDeg: 0 },
  soul_lantern_drain: { style: "bolt", boltMode: 3, beamStyle: 2, auraMode: 2, daoMotif: 2, outerBand: 1, ringCount: 2, defaultCount: 3, defaultPath: "s_curve", useFissure: false, arcSpanDeg: 0 },
  blood_lotus_burst: { style: "array", boltMode: 0, beamStyle: 0, auraMode: 2, daoMotif: 1, outerBand: 2, ringCount: 3, defaultCount: 4, defaultPath: "ground_up", useFissure: false, arcSpanDeg: 25 },
  spirit_beast_swoop: { style: "bolt", boltMode: 0, beamStyle: 0, auraMode: 0, daoMotif: 6, outerBand: 5, ringCount: 2, defaultCount: 1, defaultPath: "high_arc", useFissure: true, arcSpanDeg: 18 },
  insect_swarm_cloud: { style: "swarm", boltMode: 3, beamStyle: 0, auraMode: 2, daoMotif: 5, outerBand: 5, ringCount: 2, defaultCount: 7, defaultPath: "orbital_spiral", useFissure: false, arcSpanDeg: 0 },
  mirror_reflect_prism: { style: "mirror", boltMode: 2, beamStyle: 2, auraMode: 3, daoMotif: 5, outerBand: 4, ringCount: 2, defaultCount: 2, defaultPath: "twin_pincer", useFissure: false, arcSpanDeg: 0 },
};

/** 27 real prop textures in `assets/vfx/props/`. */
export const PROP_TEXTURE_PATHS: Readonly<Record<string, string>> = Object.fromEntries(
  [
    "acupuncture_needle", "bamboo_leaf", "blood_lotus", "bronze_cauldron", "cloud_ribbon",
    "crane_feather", "crescent_moon", "crimson_thorn", "ember_spark", "gold_coin",
    "guqin_ripple", "ice_shard", "ink_brush_stroke", "jade_gourd", "lightning_talisman",
    "lotus_petal", "mirror_shard", "phoenix_feather", "prop_phubao_channel_seal", "rune_mote",
    "soft_mist_puff", "soul_wisp", "star_astrolabe", "star_spark", "stone_seal",
    "talisman_slip", "water_splash",
  ].map((id) => [id, `/assets/vfx/props/${id}.webp`]),
);

/** 14 real xianxia support-rig sprites in `assets/vfx/xianxia/`. */
export const XIANXIA_RIG_TEXTURE_PATHS: Readonly<Record<string, string>> = {
  bronze_furnace_crest: "/assets/vfx/xianxia/bronze_furnace_crest.webp",
  crane_gale_ribbon: "/assets/vfx/xianxia/crane_gale_ribbon.webp",
  curse_seal_lock: "/assets/vfx/xianxia/curse_seal_lock.webp",
  frost_crown_rig: "/assets/vfx/xianxia/frost_crown_rig.webp",
  golden_temple_bell: "/assets/vfx/xianxia/golden_temple_bell.webp",
  guqin_chord_arc: "/assets/vfx/xianxia/guqin_chord_arc.webp",
  iron_chain_link: "/assets/vfx/xianxia/iron_chain_link.webp",
  jade_vine_crest: "/assets/vfx/xianxia/jade_vine_crest.webp",
  phoenix_plume_crest: "/assets/vfx/xianxia/phoenix_plume_crest.webp",
  spirit_lantern_rig: "/assets/vfx/xianxia/spirit_lantern_rig.webp",
  stone_stele_pillar: "/assets/vfx/xianxia/stone_stele_pillar.webp",
  sword_intent_blade: "/assets/vfx/xianxia/sword_intent_blade.webp",
  talisman_fan_rig: "/assets/vfx/xianxia/talisman_fan_rig.webp",
  thunder_drum_coil: "/assets/vfx/xianxia/thunder_drum_coil.webp",
};

/** 3 real tribulation boss sky/strike overlay textures in `assets/vfx/tribulation/`. */
export const TRIBULATION_TEXTURE_PATHS = {
  vortexHalo: "/assets/vfx/tribulation/trib_sky_vortex_halo.webp",
  phase2Seal: "/assets/vfx/tribulation/trib_phase2_seal_burst.webp",
  boltPillar: "/assets/vfx/tribulation/trib_heaven_bolt_pillar.webp",
} as const;

/** All 15 real tribulation flipbook sheets in `assets/vfx/flipbooks/trib_*.webp`. */
export const TRIBULATION_FLIPBOOK_PATHS: Readonly<Record<string, string>> = Object.fromEntries(
  [
    "tk_cuu_tieu_hinh", "tk_huyen_bang_loi", "tk_huyen_nhac_loi", "tk_kim_loi_ton",
    "tk_na_am_phong_hon", "tk_na_canh_loi_chuy", "tk_na_cuu_viem_hoa", "tk_na_tam_ma_dao_anh",
    "tk_na_thanh_loi_kiet", "tk_na_xich_phong_tuy", "tk_nghiep_hoa_loi_kiep", "tk_ngu_hanh_loi",
    "tk_tam_ma_loi_anh", "tk_thien_hoa_kiem", "tk_u_minh_than_kiep",
  ].map((id) => [id, `/assets/vfx/flipbooks/trib_${id}.webp`]),
);

/** 8 real companion strike textures in `assets/vfx/companions/`. */
export const COMPANION_TEXTURE_PATHS: Readonly<Record<string, string>> = {
  crane_gale: "/assets/vfx/companions/comp_crane_gale.webp",
  dragon_claw: "/assets/vfx/companions/comp_dragon_claw.webp",
  insect_swarm: "/assets/vfx/companions/comp_insect_swarm.webp",
  phoenix_dive: "/assets/vfx/companions/comp_phoenix_dive.webp",
  spirit_fox_wisp: "/assets/vfx/companions/comp_spirit_fox_wisp.webp",
  tiger_fang: "/assets/vfx/companions/comp_tiger_fang.webp",
  tortoise_stomp: "/assets/vfx/companions/comp_tortoise_stomp.webp",
  wolf_frost_lunge: "/assets/vfx/companions/comp_wolf_frost_lunge.webp",
};

/** 8 real status aura textures in `assets/vfx/status_auras/`. */
export const STATUS_AURA_PATHS: Readonly<Record<string, string>> = {
  bleed: "/assets/vfx/status_auras/aura_bleed.webp",
  burn: "/assets/vfx/status_auras/aura_burn.webp",
  empowered: "/assets/vfx/status_auras/aura_empowered.webp",
  frost: "/assets/vfx/status_auras/aura_frost.webp",
  poison: "/assets/vfx/status_auras/aura_poison.webp",
  regen: "/assets/vfx/status_auras/aura_regen_vitality.webp",
  sealed: "/assets/vfx/status_auras/aura_sealed_bound.webp",
  curse: "/assets/vfx/status_auras/aura_shadow_curse.webp",
};

/** 10 real ward shell textures indexed by `vfx_recipes.json` ward style. */
export const WARD_SHELL_PATHS: Readonly<Record<string, string>> = {
  brass_bell: "/assets/vfx/wards/ward_brass_bell_dome.webp",
  earth: "/assets/vfx/wards/ward_earth_mountain_stele.webp",
  flame: "/assets/vfx/wards/ward_flame_phoenix_aegis.webp",
  frost_aegis: "/assets/vfx/wards/ward_frost_glacier_wall.webp",
  hex_cloud: "/assets/vfx/wards/ward_hex_cloud_shell.webp",
  jade_lotus: "/assets/vfx/wards/ward_jade_lotus_veil.webp",
  obsidian: "/assets/vfx/wards/ward_obsidian_void_mirror.webp",
  porcelain: "/assets/vfx/wards/ward_spirit_barrier.webp",
  sword: "/assets/vfx/wards/ward_sword_array_ring.webp",
  talisman: "/assets/vfx/wards/ward_talisman_vajra_seal.webp",
};

/** Key layer-only flipbooks (`vfx_census.json`). */
export const LAYER_FLIPBOOK_PATHS = {
  clashShockwave: "/assets/vfx/flipbooks/imp_clash_shockwave.webp",
  koHeavenShatter: "/assets/vfx/flipbooks/imp_ko_heaven_shatter.webp",
  wardShatterShards: "/assets/vfx/flipbooks/imp_ward_shatter_shards.webp",
  swordLotus: "/assets/vfx/flipbooks/imp_sword_lotus.webp",
  thunderCloud: "/assets/vfx/flipbooks/imp_thunder_cloud.webp",
  phoenixNova: "/assets/vfx/flipbooks/imp_phoenix_nova.webp",
} as const;

const NON_ADDITIVE_FLIPBOOK_STEMS: ReadonlySet<string> = new Set([
  "imp_cinnabar_seal",
  "imp_earth_rupture",
  "imp_poison_blight_bloom",
  "imp_ink_dragon",
  "imp_blood_moon",
  "imp_void_eclipse",
]);

/** Determines whether a flipbook URL renders additively (`vfx_flipbook_add`) or normal-blended (`vfx_flipbook`). */
export function isAdditiveFlipbookUrl(url: string | null | undefined, isHeal = false): boolean {
  if (isHeal) return false;
  if (url === null || url === undefined || url.length === 0) return true;
  const slash = url.lastIndexOf("/");
  const file = slash >= 0 ? url.slice(slash + 1) : url;
  const stem = file.replace(/\.webp$/i, "").toLowerCase();
  if (stem.startsWith("heal_")) return false;
  if (NON_ADDITIVE_FLIPBOOK_STEMS.has(stem)) return false;
  return true;
}

/** True when a flipbook URL is an impact/KO/Tier-3/tribulation strobe sheet requiring flash-cap & Calm gating. */
export function isStrobeFlipbookUrl(url: string | null | undefined): boolean {
  if (url === null || url === undefined || url.length === 0) return false;
  const slash = url.lastIndexOf("/");
  const base = (slash >= 0 ? url.slice(slash + 1) : url).toLowerCase();
  return (
    base.startsWith("imp_") ||
    base.startsWith("t3_") ||
    base.startsWith("trib_tk_") ||
    base.startsWith("trib_")
  );
}

/**
 * Maps any v1 `support_rig` key (matching `fight_vfx_layer.gd:6864-6903`), or an element/archetype
 * fallback, onto one of the 14 real `assets/vfx/xianxia/*.webp` textures.
 */
export function resolveXianxiaRigTextureUrl(
  rigKey?: string | null,
  element?: string | null,
  archetype?: string | null,
): string | null {
  const key = (rigKey ?? "").trim().toLowerCase();
  if (key.length > 0 && !key.startsWith("heal_")) {
    switch (key) {
      case "sword_fan":
      case "sword_intent_blade":
        return XIANXIA_RIG_TEXTURE_PATHS["sword_intent_blade"] ?? null;
      case "furnace_crest":
      case "bronze_furnace_crest":
        return XIANXIA_RIG_TEXTURE_PATHS["bronze_furnace_crest"] ?? null;
      case "jade_vine":
      case "jade_vine_crest":
      case "crimson_thorn_bind":
        return XIANXIA_RIG_TEXTURE_PATHS["jade_vine_crest"] ?? null;
      case "spirit_lantern":
      case "spirit_lantern_rig":
      case "curse_lantern":
        return XIANXIA_RIG_TEXTURE_PATHS["spirit_lantern_rig"] ?? null;
      case "talisman_fan":
      case "talisman_fan_rig":
      case "effigy_burn":
        return XIANXIA_RIG_TEXTURE_PATHS["talisman_fan_rig"] ?? null;
      case "frost_crown":
      case "frost_crown_rig":
      case "spring_rain":
        return XIANXIA_RIG_TEXTURE_PATHS["frost_crown_rig"] ?? null;
      case "crane_gale":
      case "crane_gale_ribbon":
        return XIANXIA_RIG_TEXTURE_PATHS["crane_gale_ribbon"] ?? null;
      case "phoenix_plume":
      case "phoenix_plume_crest":
        return XIANXIA_RIG_TEXTURE_PATHS["phoenix_plume_crest"] ?? null;
      case "stone_stele":
      case "stone_stele_pillar":
        return XIANXIA_RIG_TEXTURE_PATHS["stone_stele_pillar"] ?? null;
      case "thunder_drum":
      case "thunder_drum_coil":
        return XIANXIA_RIG_TEXTURE_PATHS["thunder_drum_coil"] ?? null;
      case "guqin_chord":
      case "guqin_chord_arc":
        return XIANXIA_RIG_TEXTURE_PATHS["guqin_chord_arc"] ?? null;
      case "temple_bell":
      case "golden_temple_bell":
        return XIANXIA_RIG_TEXTURE_PATHS["golden_temple_bell"] ?? null;
      case "iron_chains":
      case "iron_chain_link":
        return XIANXIA_RIG_TEXTURE_PATHS["iron_chain_link"] ?? null;
      case "hex_seal":
      case "curse_seal_lock":
        return XIANXIA_RIG_TEXTURE_PATHS["curse_seal_lock"] ?? null;
      case "needle_draw":
      case "acupuncture_needle":
        return PROP_TEXTURE_PATHS["acupuncture_needle"] ?? null;
      default:
        break;
    }
  }
  const arch = (archetype ?? "").trim().toLowerCase();
  if (arch.includes("bell")) return XIANXIA_RIG_TEXTURE_PATHS["golden_temple_bell"] ?? null;
  if (arch.includes("guqin")) return XIANXIA_RIG_TEXTURE_PATHS["guqin_chord_arc"] ?? null;
  if (arch.includes("chain")) return XIANXIA_RIG_TEXTURE_PATHS["iron_chain_link"] ?? null;
  if (arch.includes("talisman")) return XIANXIA_RIG_TEXTURE_PATHS["talisman_fan_rig"] ?? null;
  if (arch.includes("sword") || arch.includes("blade")) return XIANXIA_RIG_TEXTURE_PATHS["sword_intent_blade"] ?? null;
  if (arch.includes("lightning") || arch.includes("thunder")) return XIANXIA_RIG_TEXTURE_PATHS["thunder_drum_coil"] ?? null;
  if (arch.includes("vine") || arch.includes("lotus")) return XIANXIA_RIG_TEXTURE_PATHS["jade_vine_crest"] ?? null;
  if (arch.includes("meteor") || arch.includes("palm")) return XIANXIA_RIG_TEXTURE_PATHS["stone_stele_pillar"] ?? null;
  if (arch.includes("phoenix")) return XIANXIA_RIG_TEXTURE_PATHS["phoenix_plume_crest"] ?? null;
  if (arch.includes("lantern") || arch.includes("soul")) return XIANXIA_RIG_TEXTURE_PATHS["spirit_lantern_rig"] ?? null;
  if (arch.includes("gale") || arch.includes("beast")) return XIANXIA_RIG_TEXTURE_PATHS["crane_gale_ribbon"] ?? null;
  if (arch.includes("ice")) return XIANXIA_RIG_TEXTURE_PATHS["frost_crown_rig"] ?? null;
  if (arch.includes("bagua") || arch.includes("eclipse")) return XIANXIA_RIG_TEXTURE_PATHS["curse_seal_lock"] ?? null;
  const el = (element ?? "").trim().toLowerCase();
  switch (el) {
    case "metal": case "kim": return XIANXIA_RIG_TEXTURE_PATHS["sword_intent_blade"] ?? null;
    case "wood": case "moc": return XIANXIA_RIG_TEXTURE_PATHS["jade_vine_crest"] ?? null;
    case "water": case "thuy": case "ice": case "bang": return XIANXIA_RIG_TEXTURE_PATHS["frost_crown_rig"] ?? null;
    case "fire": case "hoa": return XIANXIA_RIG_TEXTURE_PATHS["phoenix_plume_crest"] ?? null;
    case "earth": case "tho": return XIANXIA_RIG_TEXTURE_PATHS["stone_stele_pillar"] ?? null;
    case "thunder": case "loi": return XIANXIA_RIG_TEXTURE_PATHS["thunder_drum_coil"] ?? null;
    case "wind": case "phong": return XIANXIA_RIG_TEXTURE_PATHS["crane_gale_ribbon"] ?? null;
    case "light": case "quang": return XIANXIA_RIG_TEXTURE_PATHS["golden_temple_bell"] ?? null;
    case "dark": case "am": case "curse": return XIANXIA_RIG_TEXTURE_PATHS["curse_seal_lock"] ?? null;
    case "soul": return XIANXIA_RIG_TEXTURE_PATHS["spirit_lantern_rig"] ?? null;
    case "heal": return XIANXIA_RIG_TEXTURE_PATHS["bronze_furnace_crest"] ?? null;
    default: return null;
  }
}

/** Resolves an archetype entry safely with deterministic fallback. */
export function resolveArchetype(name: string | undefined): ArchetypeSpec {
  if (name !== undefined && name in ARCHETYPE_TABLE) {
    return ARCHETYPE_TABLE[name as VfxArchetypeName];
  }
  return ARCHETYPE_TABLE.single_slash;
}

/** Converts a Godot `res://assets/...` path into a served `/assets/...` URL. */
export function normalizeVfxUrl(raw: string | undefined): string | null {
  if (raw === undefined || raw.trim().length === 0) {
    return null;
  }
  const clean = raw.trim();
  if (clean.startsWith("res://assets/")) {
    return `/assets/${clean.slice("res://assets/".length)}`;
  }
  if (clean.startsWith("/assets/") || clean.startsWith("http://") || clean.startsWith("https://")) {
    return clean;
  }
  return null;
}

/** Maps a signature `head_style` onto `vfx_energy_bolt` shader mode (`0..3`). */
export function boltModeForHeadStyle(head: string | undefined, fallback: 0 | 1 | 2 | 3): 0 | 1 | 2 | 3 {
  switch (head) {
    case "heavy_orb": case "sonic_ring": case "seismic_spike": return 0;
    case "crescent_slash": return 1;
    case "lance_bolt": case "needle_dart": return 2;
    case "whip_ribbon": case "swarm_wisp": return 3;
    default: return fallback;
  }
}

/** Computes scrub-exact volley timing window for projectile `index` of `count`. */
export function volleyWindow(pattern: string | undefined, index: number, count: number): readonly [number, number] {
  const n = Math.max(1, count);
  if (pattern === "single_heavy" || pattern === "sustained_beam" || n === 1) {
    return [0, 1];
  }
  const spread = pattern === "staggered_echo" ? 0.42 : pattern === "triple_burst" ? 0.34 : 0.24;
  const start = (index / Math.max(n - 1, 1)) * spread;
  return [start, Math.min(1, start + (1 - spread))];
}

/**
 * Pure parametric path evaluator for all 12 `path_style` trajectories between `from` and `to`.
 * Returns world `(x, y)` position and tangent angle in radians.
 */
export function sampleSignaturePath(
  pathStyle: string | undefined,
  from: Vec2,
  to: Vec2,
  t01: number,
  index: number,
  count: number,
  reducedMotion: boolean,
): { readonly x: number; readonly y: number; readonly angle: number } {
  const t = Math.min(1, Math.max(0, t01));
  const lane = count > 1 ? (index / (count - 1) - 0.5) * 2 : 0;
  const dir = to.x >= from.x ? 1 : -1;
  const ampScale = reducedMotion ? 0.2 : 1;

  const evalAt = (u: number): Vec2 => {
    const lx = from.x + (to.x - from.x) * u;
    const ly = from.y + (to.y - from.y) * u;
    switch (pathStyle) {
      case "high_arc":
        return { x: lx, y: ly + Math.sin(u * Math.PI) * (1.7 + Math.abs(lane) * 0.6) * ampScale + lane * 0.25 };
      case "low_sweep":
        return { x: lx, y: ly - Math.sin(u * Math.PI) * 0.85 * ampScale + lane * 0.22 };
      case "s_curve":
        return { x: lx, y: ly + Math.sin(u * Math.PI * 2 + lane * 1.4) * 0.95 * ampScale };
      case "ground_up":
        return { x: to.x + lane * 0.85 * (1 - u), y: -2.2 + (to.y + 2.2) * u };
      case "sky_rain":
        return { x: to.x + lane * 1.45 - dir * (1 - u) * 0.9, y: 3.6 + (to.y - 3.6) * u };
      case "twin_pincer": {
        const sgn = index % 2 === 0 ? 1 : -1;
        return { x: lx, y: ly + Math.sin(u * Math.PI) * 1.45 * sgn * ampScale };
      }
      case "behind_encircle": {
        const ang = (1 - u) * Math.PI * (index % 2 === 0 ? 1 : -1);
        const cx = to.x + Math.cos(ang) * (1 - u * 0.7) * 2.2 * dir;
        const cy = to.y + Math.sin(ang) * 1.55 * ampScale;
        return { x: u < 0.25 ? from.x + (cx - from.x) * (u / 0.25) : cx, y: u < 0.25 ? from.y + (cy - from.y) * (u / 0.25) : cy };
      }
      case "ceiling_ricochet": {
        const yBounce = u < 0.5 ? from.y + (2.5 - from.y) * (u * 2) : 2.5 + (to.y - 2.5) * ((u - 0.5) * 2);
        return { x: lx, y: reducedMotion ? ly : yBounce + lane * 0.18 };
      }
      case "floor_skitter":
        return { x: lx, y: -1.65 + Math.abs(Math.sin(u * Math.PI * 3)) * 0.35 * ampScale + (u > 0.78 ? (to.y + 1.65) * ((u - 0.78) / 0.22) : 0) };
      case "orbital_spiral": {
        const rad = (1 - u) * 1.85 * ampScale;
        const a = u * Math.PI * 3.0 + lane * 2.2;
        return { x: lx + Math.cos(a) * rad * 0.45, y: ly + Math.sin(a) * rad * 0.65 };
      }
      case "radial_wave":
        return { x: from.x + (to.x - from.x) * u, y: from.y + lane * 0.9 * u };
      default:
        return { x: lx, y: ly + lane * 0.18 };
    }
  };

  const p0 = evalAt(t);
  const p1 = evalAt(Math.min(1, t + 0.02));
  const angle = Math.atan2(p1.y - p0.y, p1.x - p0.x);
  return { x: p0.x, y: p0.y, angle: Number.isFinite(angle) ? angle : dir > 0 ? 0 : Math.PI };
}
