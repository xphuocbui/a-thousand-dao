/**
 * 6 rig preset builders (`support`, `curse`, `cleanse`, `temple_bell`, `ward_shatter`, `tribulation_boss`)
 * mapping all 27 `support_rig` keys from `vfx_recipes.json` onto pooled props and all 14 real
 * `assets/vfx/xianxia/*.webp` support-rig sprite overlays.
 */

import type { Vec2 } from "./fighter_visual.js";
import type { ElementPalette } from "./palette.js";
import { resolveElementPalette } from "./palette.js";
import {
  LAYER_FLIPBOOK_PATHS,
  PROP_TEXTURE_PATHS,
  resolveXianxiaRigTextureUrl,
} from "./archetypes.js";

/** Canonical 6 non-recipe rig preset buckets (`vfx_census.json`). */
export type RigPresetKind =
  | "support"
  | "curse"
  | "cleanse"
  | "temple_bell"
  | "ward_shatter"
  | "tribulation_boss";

export interface RigSpec {
  readonly preset: RigPresetKind;
  readonly auraMode: 0 | 1 | 2 | 3 | 4 | 5;
  readonly daoMotif: 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7;
  readonly ringCount: 1 | 2 | 3;
  readonly propId: string;
  readonly propCount: number;
  readonly targetSelf: boolean;
  readonly paletteOverride: ElementPalette;
  readonly flipbookUrl?: string;
  readonly xianxiaTextureUrl: string | null;
}

/** Descriptor for one pooled instanced prop/mote emitted by a rig preset. */
export interface RigParticleSample {
  readonly x: number;
  readonly y: number;
  readonly z: number;
  readonly scale: number;
  readonly rotZ: number;
  readonly r: number;
  readonly g: number;
  readonly b: number;
  readonly a: number;
  readonly phase: number;
  readonly propUrl: string | null;
}

/** Texture-backed xianxia support-rig overlay state rendered by `FightScene`. */
export interface XianxiaRigOverlayState {
  readonly active: boolean;
  readonly rigKey: string;
  readonly textureUrl: string | null;
  readonly x: number;
  readonly y: number;
  readonly scale: number;
  readonly rotZ: number;
  readonly opacity: number;
  readonly palette: ElementPalette;
}

const RIG_MAP: Readonly<Record<string, RigPresetKind>> = {
  heal_crimson_rebirth: "support",
  heal_golden_furnace: "support",
  heal_jade_rain: "cleanse",
  heal_lotus_bloom: "support",
  heal_needle_meridian: "support",
  heal_soul_lantern: "support",
  heal_spirit_spring: "cleanse",
  heal_starlight_dew: "cleanse",
  jade_vine: "support",
  needle_draw: "support",
  phoenix_plume: "support",
  spring_rain: "cleanse",
  furnace_crest: "support",
  stone_stele: "support",
  sword_fan: "support",
  talisman_fan: "support",
  crane_gale: "cleanse",
  guqin_chord: "cleanse",
  thunder_drum: "support",
  spirit_lantern: "support",
  frost_crown: "support",
  temple_bell: "temple_bell",
  curse_lantern: "curse",
  effigy_burn: "curse",
  hex_seal: "curse",
  iron_chains: "curse",
  crimson_thorn_bind: "curse",
  ward_shatter: "ward_shatter",
  tribulation_boss: "tribulation_boss",
};

const RIG_PRESET_SPECS: Readonly<Record<RigPresetKind, RigSpec>> = {
  support: {
    preset: "support",
    auraMode: 0,
    daoMotif: 1,
    ringCount: 2,
    propId: "lotus_petal",
    propCount: 10,
    targetSelf: true,
    paletteOverride: resolveElementPalette("heal"),
    xianxiaTextureUrl: resolveXianxiaRigTextureUrl("furnace_crest"),
  },
  curse: {
    preset: "curse",
    auraMode: 2,
    daoMotif: 7,
    ringCount: 2,
    propId: "soul_wisp",
    propCount: 10,
    targetSelf: false,
    paletteOverride: resolveElementPalette("curse"),
    xianxiaTextureUrl: resolveXianxiaRigTextureUrl("hex_seal"),
  },
  cleanse: {
    preset: "cleanse",
    auraMode: 1,
    daoMotif: 1,
    ringCount: 3,
    propId: "bamboo_leaf",
    propCount: 12,
    targetSelf: true,
    paletteOverride: resolveElementPalette("water"),
    xianxiaTextureUrl: resolveXianxiaRigTextureUrl("crane_gale"),
  },
  temple_bell: {
    preset: "temple_bell",
    auraMode: 3,
    daoMotif: 3,
    ringCount: 3,
    propId: "guqin_ripple",
    propCount: 12,
    targetSelf: true,
    paletteOverride: resolveElementPalette("light"),
    xianxiaTextureUrl: resolveXianxiaRigTextureUrl("temple_bell"),
  },
  ward_shatter: {
    preset: "ward_shatter",
    auraMode: 4,
    daoMotif: 5,
    ringCount: 2,
    propId: "mirror_shard",
    propCount: 14,
    targetSelf: false,
    paletteOverride: resolveElementPalette("ice"),
    flipbookUrl: LAYER_FLIPBOOK_PATHS.wardShatterShards,
    xianxiaTextureUrl: resolveXianxiaRigTextureUrl("frost_crown"),
  },
  tribulation_boss: {
    preset: "tribulation_boss",
    auraMode: 5,
    daoMotif: 0,
    ringCount: 3,
    propId: "lightning_talisman",
    propCount: 16,
    targetSelf: false,
    paletteOverride: resolveElementPalette("thunder"),
    flipbookUrl: LAYER_FLIPBOOK_PATHS.thunderCloud,
    xianxiaTextureUrl: resolveXianxiaRigTextureUrl("thunder_drum"),
  },
};

/** Resolves any `support_rig` key (or direct preset name) to one of the 6 canonical rig presets. */
export function resolveRigSpec(rigKey: string | undefined): RigSpec | null {
  if (rigKey === undefined || rigKey.trim().length === 0) {
    return null;
  }
  const clean = rigKey.trim().toLowerCase();
  const preset =
    RIG_MAP[clean] ??
    (clean.startsWith("heal_") ? "support" : clean.includes("curse") ? "curse" : null);
  if (preset === null) {
    return null;
  }
  const base = RIG_PRESET_SPECS[preset];
  const specificTex = resolveXianxiaRigTextureUrl(clean);
  return specificTex !== null && specificTex !== base.xianxiaTextureUrl
    ? { ...base, xianxiaTextureUrl: specificTex }
    : base;
}

/**
 * Generates deterministic instanced particle transforms for one active rig preset at `t01`.
 * Optional `propIdOverride` lets `vfx_recipes.json` `signature.prop_id` drive all 27 prop textures.
 */
export function sampleRigParticles(
  spec: RigSpec,
  anchor: Vec2,
  t01: number,
  seed: number,
  _palette: ElementPalette,
  reducedMotion: boolean,
  propIdOverride?: string,
): RigParticleSample[] {
  const t = Math.min(1, Math.max(0, t01));
  const env = Math.sin(t * Math.PI);
  const pal = spec.paletteOverride;
  const effectivePropId =
    propIdOverride !== undefined && propIdOverride in PROP_TEXTURE_PATHS
      ? propIdOverride
      : spec.propId;
  const propUrl = PROP_TEXTURE_PATHS[effectivePropId] ?? null;
  const out: RigParticleSample[] = [];
  const motion = reducedMotion ? 0.25 : 1.0;

  for (let i = 0; i < spec.propCount; i += 1) {
    const f = i / Math.max(spec.propCount, 1);
    const ang = f * Math.PI * 2 + seed * 0.71;
    let x = anchor.x;
    let y = anchor.y;
    let scale: number;
    let rotZ = ang;

    if (spec.preset === "support" || spec.preset === "cleanse") {
      const rise = t * 2.4 * motion;
      x += Math.cos(ang + t * 2.2 * motion) * (0.95 + 0.35 * Math.sin(f * 13.7));
      y += -1.3 + rise + Math.sin(f * 7.1) * 0.4;
      scale = 0.20 + 0.08 * Math.sin(f * 19.3);
      rotZ = ang + t * 1.6 * motion;
    } else if (spec.preset === "curse") {
      const sink = t * 2.1 * motion;
      x += Math.cos(ang - t * 2.0 * motion) * (1.15 - t * 0.45 * motion);
      y += 1.4 - sink;
      scale = 0.24;
    } else if (spec.preset === "temple_bell") {
      const rad = 0.5 + t * 2.8 * motion;
      x += Math.cos(ang) * rad;
      y += Math.sin(ang) * rad * 0.65;
      scale = 0.26 * (1 - t * 0.4);
    } else if (spec.preset === "ward_shatter") {
      const shatterMotion = reducedMotion ? 0 : motion;
      const burst = t * 2.6 * shatterMotion;
      x += Math.cos(ang) * burst;
      y += Math.sin(ang) * burst - t * t * 0.9 * shatterMotion;
      scale = reducedMotion ? 0 : 0.22 * (1 - t * 0.35 * shatterMotion);
      rotZ = ang + t * 5.2 * shatterMotion;
    } else {
      const spiral = ang + t * 4.5 * motion;
      const rad = (1.6 - t * 0.9 * motion) * (0.7 + 0.3 * Math.sin(f * 11));
      x += Math.cos(spiral) * rad;
      y += 2.8 - t * 3.8 * motion + Math.sin(f * 9) * 0.25;
      scale = 0.28;
      rotZ = spiral;
    }

    const suppressCalmShatter = spec.preset === "ward_shatter" && reducedMotion;
    const mixT = i % 2 === 0 ? 0.2 : 0.75;
    out.push({
      x,
      y,
      z: 2.2 + f * 0.05,
      scale,
      rotZ,
      r: pal.mid[0] * (1 - mixT) + pal.core[0] * mixT,
      g: pal.mid[1] * (1 - mixT) + pal.core[1] * mixT,
      b: pal.mid[2] * (1 - mixT) + pal.core[2] * mixT,
      a: suppressCalmShatter ? 0 : env * (reducedMotion ? 0.42 : 0.85),
      phase: f,
      propUrl,
    });
  }
  return out;
}

/** Builds a texture-backed xianxia support-rig overlay driven by recipe rig/element/archetype. */
export function resolveXianxiaOverlay(
  active: boolean,
  rigKey: string | undefined,
  element: string | undefined,
  archetype: string | undefined,
  anchor: Vec2,
  localT: number,
  palette: ElementPalette,
  reducedMotion: boolean,
): XianxiaRigOverlayState {
  const textureUrl = resolveXianxiaRigTextureUrl(rigKey, element, archetype);
  if (!active || textureUrl === null) {
    return {
      active: false,
      rigKey: rigKey ?? "",
      textureUrl: null,
      x: anchor.x,
      y: anchor.y,
      scale: 1,
      rotZ: 0,
      opacity: 0,
      palette,
    };
  }
  const t = Math.min(1, Math.max(0, localT));
  const env = Math.sin(t * Math.PI);
  const motion = reducedMotion ? 0 : 1;
  return {
    active: true,
    rigKey: rigKey ?? archetype ?? element ?? "",
    textureUrl,
    x: anchor.x,
    y: anchor.y + 0.15 + Math.sin(t * Math.PI) * 0.24 * motion,
    scale: 2.15 + 0.45 * env * (reducedMotion ? 0.2 : 1),
    rotZ: (t - 0.5) * 0.36 * motion,
    opacity: Math.min(0.88, env * (reducedMotion ? 0.48 : 0.85)),
    palette,
  };
}
