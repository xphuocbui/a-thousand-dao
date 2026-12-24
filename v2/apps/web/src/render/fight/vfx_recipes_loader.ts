/**
 * CPU-only loaders and caches for real `assets/data/vfx_recipes.json`, `sfx_recipes.json`,
 * and `HTMLImageElement` assets.
 *
 * Strictly NEVER caches `THREE.Texture` GPU objects here so each `FightScene` mount
 * owns and deterministically disposes every GPU texture via `ResourceScope`.
 */

import { parseSfxRecipes, type SfxRecipes } from "../../audio/audio_types.js";
import type { SignatureParams } from "./archetypes.js";

/** One timed VFX beat inside a recipe (`vfx_recipes.json`). */
export interface VfxRecipeBeat {
  readonly delay_ms: number;
  readonly duration_ms: number;
  readonly kind: string;
  readonly stroke_style: string;
  readonly scale: number;
  readonly rotation_deg: number;
  readonly intensity: number;
  readonly mask?: string;
}

/** Optional mandala geometry/palette metadata on an art recipe. */
export interface VfxMandalaSpec {
  readonly symmetry_n?: number;
  readonly inner_motif?: number;
  readonly outer_band_style?: number;
  readonly ring_count?: number;
  readonly spin_speed?: number;
  readonly complexity?: number;
  readonly sub_circles?: number;
  readonly primary_hex?: string;
  readonly accent_hex?: string;
  readonly core_hex?: string;
}

/** Complete parsed recipe entry for an art, talisman, or special action. */
export interface VfxArtRecipe {
  readonly tier: number;
  readonly group: string;
  readonly element: string;
  readonly archetype: string;
  readonly duration_ms: number;
  readonly accent_hue_shift: number;
  readonly scale: number;
  readonly ribbon: boolean;
  readonly domain_mask: string;
  readonly hit_stop_ms: number;
  readonly shake_px: number;
  readonly icon_primary_hex?: string;
  readonly icon_highlight_hex?: string;
  readonly icon_shadow_hex?: string;
  readonly beats: readonly VfxRecipeBeat[];
  readonly signature?: Partial<SignatureParams> & {
    readonly impact_style?: string;
    readonly support_rig?: string;
    readonly impact_flipbook?: string;
    readonly heal_flipbook?: string;
    readonly projectile_sprite?: string;
    readonly mandala?: VfxMandalaSpec;
  };
}

/** Parsed ward recipe entry (`57` wards). */
export interface VfxWardRecipe {
  readonly element: string;
  readonly color?: string;
  readonly rotation_deg_per_sec?: number;
  readonly style: string;
  readonly shatter_archetype?: string;
  readonly texture_path?: string;
}

/** Parsed tribulation boss recipe entry (`23` bosses). */
export interface VfxTribulationRecipe {
  readonly primary?: string;
  readonly core?: string;
  readonly shadow?: string;
  readonly backdrop_primary?: string;
  readonly backdrop_shadow?: string;
  readonly element?: string;
  readonly flipbook?: string;
  readonly vortex_tex?: string;
  readonly seal_tex?: string;
}

/** Root parsed `assets/data/vfx_recipes.json` bundle (28 archetypes, 668 arts, 57 wards, 27 talismans, 23 bosses). */
export interface VfxRecipesBundle {
  readonly schema_version: number;
  readonly archetypes: readonly string[];
  readonly arts: Readonly<Record<string, VfxArtRecipe>>;
  readonly wards: Readonly<Record<string, VfxWardRecipe>>;
  readonly special: Readonly<Record<string, VfxArtRecipe>>;
  readonly talismans: Readonly<Record<string, VfxArtRecipe>>;
  readonly tribulation_bosses: Readonly<Record<string, VfxTribulationRecipe>>;
}

const VFX_RECIPES_URL = "/assets/data/vfx_recipes.json";
const SFX_RECIPES_URL = "/assets/data/sfx_recipes.json";

let vfxRecipesPromise: Promise<VfxRecipesBundle> | null = null;
let sfxRecipesPromise: Promise<SfxRecipes> | null = null;
const imageCache = new Map<string, Promise<HTMLImageElement | null>>();

/** Looks up a combat art, special action, or talisman recipe in `VfxRecipesBundle`. */
export function lookupVfxRecipe(
  bundle: VfxRecipesBundle | null,
  artId: string,
): VfxArtRecipe | null {
  if (bundle === null) {
    return null;
  }
  const clean = artId.trim();
  if (clean.length === 0) {
    return bundle.special["basic_attack"] ?? null;
  }
  return (
    bundle.arts[clean] ??
    bundle.special[clean] ??
    bundle.talismans[clean] ??
    bundle.special["basic_attack"] ??
    null
  );
}

/** Loads and caches parsed `assets/data/vfx_recipes.json` once per session. */
export function loadVfxRecipes(): Promise<VfxRecipesBundle> {
  if (vfxRecipesPromise !== null) {
    return vfxRecipesPromise;
  }
  vfxRecipesPromise = fetch(VFX_RECIPES_URL)
    .then(async (res) => {
      if (!res.ok) {
        throw new Error(`HTTP ${res.status} fetching ${VFX_RECIPES_URL}`);
      }
      return (await res.json()) as VfxRecipesBundle;
    })
    .catch((err: unknown) => {
      vfxRecipesPromise = null;
      throw err;
    });
  return vfxRecipesPromise;
}

/** Loads and caches parsed `assets/data/sfx_recipes.json` once per session. */
export function loadSfxRecipes(): Promise<SfxRecipes> {
  if (sfxRecipesPromise !== null) {
    return sfxRecipesPromise;
  }
  sfxRecipesPromise = fetch(SFX_RECIPES_URL)
    .then(async (res) => {
      if (!res.ok) {
        throw new Error(`HTTP ${res.status} fetching ${SFX_RECIPES_URL}`);
      }
      return parseSfxRecipes(await res.json());
    })
    .catch((err: unknown) => {
      sfxRecipesPromise = null;
      throw err;
    });
  return sfxRecipesPromise;
}

/** Loads and caches a CPU-side `HTMLImageElement` (never a GPU `THREE.Texture`). */
export function loadImageCached(url: string): Promise<HTMLImageElement | null> {
  const existing = imageCache.get(url);
  if (existing !== undefined) {
    return existing;
  }
  const promise = new Promise<HTMLImageElement | null>((resolve) => {
    const img = new Image();
    img.decoding = "async";
    img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = url;
  });
  imageCache.set(url, promise);
  return promise;
}
