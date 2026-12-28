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
  readonly mask?: string | undefined;
}

/** Optional mandala stage variant entry (used by multi-stage tribulation strikes). */
export interface VfxMandalaStageVariant {
  readonly symmetry_n?: number | undefined;
  readonly inner_motif?: number | undefined;
  readonly outer_band_style?: number | undefined;
  readonly ring_count?: number | undefined;
  readonly sub_circles?: number | undefined;
  readonly complexity?: number | undefined;
  readonly color_mode?: string | undefined;
  readonly primary_hex?: string | undefined;
  readonly accent_hex?: string | undefined;
  readonly core_hex?: string | undefined;
}

/** Optional mandala geometry/palette metadata on an art recipe. */
export interface VfxMandalaSpec {
  readonly symmetry_n?: number | undefined;
  readonly inner_motif?: number | undefined;
  readonly outer_band_style?: number | undefined;
  readonly ring_count?: number | undefined;
  readonly spin_speed?: number | undefined;
  readonly stages?: number | undefined;
  readonly complexity?: number | undefined;
  readonly sub_circles?: number | undefined;
  readonly primary_hex?: string | undefined;
  readonly accent_hex?: string | undefined;
  readonly core_hex?: string | undefined;
  readonly stage_variants?: readonly VfxMandalaStageVariant[] | undefined;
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
  readonly cast_role?: string | undefined;
  readonly linger_kind?: string | undefined;
  readonly linger_duration_s?: number | undefined;
  readonly icon_primary_hex?: string | undefined;
  readonly icon_highlight_hex?: string | undefined;
  readonly icon_shadow_hex?: string | undefined;
  readonly vortex_tex?: string | undefined;
  readonly seal_tex?: string | undefined;
  readonly pillar_tex?: string | undefined;
  readonly beats: readonly VfxRecipeBeat[];
  readonly signature?: (Partial<SignatureParams> & {
    readonly impact_style?: string | undefined;
    readonly support_rig?: string | undefined;
    readonly impact_flipbook?: string | undefined;
    readonly heal_flipbook?: string | undefined;
    readonly flipbook_cols?: number | undefined;
    readonly flipbook_rows?: number | undefined;
    readonly projectile_sprite?: string | undefined;
    readonly mandala?: VfxMandalaSpec | undefined;
  }) | undefined;
}

/** Parsed ward recipe entry (`57` wards). */
export interface VfxWardRecipe {
  readonly element: string;
  readonly color?: string | undefined;
  readonly rotation_deg_per_sec?: number | undefined;
  readonly style: string;
  readonly shatter_archetype?: string | undefined;
  readonly accent_hue_shift?: number | undefined;
  readonly icon_path?: string | undefined;
  readonly texture_path?: string | undefined;
}

/** Parsed tribulation boss recipe entry (`23` bosses). */
export interface VfxTribulationRecipe {
  readonly primary?: string | undefined;
  readonly core?: string | undefined;
  readonly shadow?: string | undefined;
  readonly backdrop_primary?: string | undefined;
  readonly backdrop_shadow?: string | undefined;
  readonly element?: string | undefined;
  readonly flipbook?: string | undefined;
  readonly vortex_tex?: string | undefined;
  readonly seal_tex?: string | undefined;
  readonly pillar_tex?: string | undefined;
  readonly secondary_projectile?: string | undefined;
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
const MAX_VFX_IMAGE_CACHE = 48;
/** Refcount of live `FightScene` mounts sharing `imageCache` (`RC16-7B-P3-02`). */
let activeVfxImageCacheUsers = 0;
/** Failed image URL -> timestamp after which a new request is allowed. */
const imageRetryAtMs = new Map<string, number>();
/** Wait before a failed image is requested again (a missing file must not refetch every frame). */
export const IMAGE_RETRY_DELAY_MS = 15_000;

function normalizeLookupSlug(raw: string): string {
  return raw
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/đ/g, "d")
    .replace(/Đ/g, "D")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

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
  const direct =
    bundle.arts[clean] ??
    bundle.special[clean] ??
    bundle.talismans[clean];
  if (direct !== undefined) {
    return direct;
  }
  const lower = clean.toLowerCase();
  const hyphen = lower.replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
  return (
    bundle.arts[lower] ??
    bundle.arts[hyphen] ??
    bundle.special[lower] ??
    bundle.talismans[lower] ??
    bundle.special["basic_attack"] ??
    null
  );
}

/** Exact ward recipe lookup (key / case-insensitive / slug only — no substring or style fallback; RC507-P2-13). */
export function lookupWardRecipeExact(
  bundle: VfxRecipesBundle | null,
  wardId: string | null | undefined,
): VfxWardRecipe | null {
  if (bundle === null || wardId === null || wardId === undefined) return null;
  const clean = wardId.trim();
  if (clean.length === 0) return null;
  const direct = bundle.wards[clean];
  if (direct !== undefined) return direct;
  const lower = clean.toLowerCase();
  const slug = normalizeLookupSlug(clean);
  for (const [key, entry] of Object.entries(bundle.wards)) {
    if (key.toLowerCase() === lower || normalizeLookupSlug(key) === slug) {
      return entry;
    }
  }
  return null;
}

/** Looks up a ward recipe by exact key, case-insensitive name, slug match, or `style`. */
export function lookupWardRecipe(
  bundle: VfxRecipesBundle | null,
  wardIdOrStyle: string | null | undefined,
): VfxWardRecipe | null {
  const exact = lookupWardRecipeExact(bundle, wardIdOrStyle);
  if (exact !== null) return exact;
  if (bundle === null || wardIdOrStyle === null || wardIdOrStyle === undefined) {
    return null;
  }
  const clean = wardIdOrStyle.trim();
  if (clean.length === 0) return null;
  const lower = clean.toLowerCase();
  for (const [key, entry] of Object.entries(bundle.wards)) {
    if (key.toLowerCase().includes(lower) || entry.style.toLowerCase() === lower) {
      return entry;
    }
  }
  return null;
}

/** Looks up a tribulation boss recipe by boss ID, display slug, or element fallback. */
export function lookupTribulationRecipe(
  bundle: VfxRecipesBundle | null,
  bossIdOrHint: string | null | undefined,
  elementFallback?: string,
): { readonly id: string; readonly recipe: VfxTribulationRecipe } | null {
  if (bundle === null) {
    return null;
  }
  const bosses = bundle.tribulation_bosses;
  const entries = Object.entries(bosses);
  if (entries.length === 0) {
    return null;
  }
  const clean = (bossIdOrHint ?? "").trim();
  if (clean.length > 0) {
    const direct = bosses[clean];
    if (direct !== undefined) {
      return { id: clean, recipe: direct };
    }
    const slug = normalizeLookupSlug(clean);
    for (const [id, recipe] of entries) {
      const idSlug = normalizeLookupSlug(id);
      if (idSlug === slug || (slug.length >= 4 && (slug.includes(idSlug) || idSlug.includes(slug)))) {
        return { id, recipe };
      }
    }
  }
  if (elementFallback !== undefined && elementFallback.trim().length > 0) {
    const elLow = elementFallback.trim().toLowerCase();
    for (const [id, recipe] of entries) {
      if ((recipe.element ?? "").toLowerCase() === elLow) {
        return { id, recipe };
      }
    }
  }
  const first = entries[0];
  return first !== undefined ? { id: first[0], recipe: first[1] } : null;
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

/** True while a failed image URL is still inside its retry delay. */
export function isImageInRetryDelay(url: string, nowMs = performance.now()): boolean {
  const retryAt = imageRetryAtMs.get(url);
  if (retryAt === undefined) return false;
  if (nowMs < retryAt) return true;
  imageRetryAtMs.delete(url);
  return false;
}

/** Loads and caches a CPU-side `HTMLImageElement` with bounded LRU eviction (never a GPU `THREE.Texture`; RC507-P2-15). */
export function loadImageCached(url: string): Promise<HTMLImageElement | null> {
  if (isImageInRetryDelay(url)) return Promise.resolve(null);
  const existing = imageCache.get(url);
  if (existing !== undefined) {
    imageCache.delete(url);
    imageCache.set(url, existing);
    return existing;
  }
  while (imageCache.size >= MAX_VFX_IMAGE_CACHE) {
    const oldest = imageCache.keys().next().value;
    if (oldest === undefined) break;
    imageCache.delete(oldest);
  }
  const promise = new Promise<HTMLImageElement | null>((resolve) => {
    const img = new Image();
    img.decoding = "async";
    img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => {
      imageCache.delete(url);
      imageRetryAtMs.set(url, performance.now() + IMAGE_RETRY_DELAY_MS);
      resolve(null);
    };
    img.src = url;
  });
  imageCache.set(url, promise);
  return promise;
}

/** Releases one cached CPU `HTMLImageElement` after GPU texture upload completes (RC507-P2-15). */
export function releaseVfxImage(url: string): void {
  imageCache.delete(url);
}

/** Increments the active `FightScene` refcount without wiping sibling mounts (`RC16-7B-P3-02`). */
export function retainVfxImageCache(): void {
  activeVfxImageCacheUsers += 1;
}

/** Decrements the active `FightScene` refcount and clears `imageCache` only when count drops to `0`. */
export function releaseVfxImageCache(): void {
  activeVfxImageCacheUsers = Math.max(0, activeVfxImageCacheUsers - 1);
  if (activeVfxImageCacheUsers === 0) clearVfxImageCache();
}

/** Returns current active `FightScene` image-cache refcount (for tests). */
export function getVfxImageCacheRefCount(): number {
  return activeVfxImageCacheUsers;
}

/** Releases cached decoded VFX `HTMLImageElement` objects when FightScreen unmounts (keeps static recipe JSON caches; RC07-P2-12). */
export function clearVfxImageCache(): void {
  imageCache.clear();
  imageRetryAtMs.clear();
}

/** Clears cached parsed VFX/SFX recipe JSON bundles (for tests and hot-reload). */
export function clearVfxRecipeCaches(): void {
  vfxRecipesPromise = null;
  sfxRecipesPromise = null;
}
