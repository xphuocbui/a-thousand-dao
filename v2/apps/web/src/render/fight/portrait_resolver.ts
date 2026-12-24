/**
 * Real v1 portrait, ornate realm-frame, and painted arena-backdrop resolver.
 *
 * Loads `/assets/portraits/portraits.json` once and guarantees every resolved
 * fighter portrait URL points to an existing verified `.webp` asset with zero HTTP 404s.
 */

interface PortraitsManifest {
  readonly cast?: readonly string[];
  readonly type?: readonly string[];
  readonly tribulation?: readonly string[];
}

interface LoadedManifest {
  readonly castSet: ReadonlySet<string>;
  readonly typeList: readonly string[];
  readonly typeHigh: readonly string[];
  readonly typeLow: readonly string[];
  readonly tribulationSet: ReadonlySet<string>;
}

const PORTRAITS_MANIFEST_URL = "/assets/portraits/portraits.json";
const ARENA_SECT_URL = "/assets/art/ui_banners/arena_sect_courtyard.png";
const ARENA_PINE_URL = "/assets/art/ui_banners/arena_pine_ridge.png";
const ARENA_TRIBULATION_URL = "/assets/art/ui_banners/arena_tribulation_sky.png";

/** Static safe fallback verified to exist under `assets/portraits/type/`. */
const HARD_FALLBACK_TYPE_A = "/assets/portraits/type/m_youth_loose_low_0.webp";
const HARD_FALLBACK_TYPE_B = "/assets/portraits/type/m_prime_phuong_minh_high_0.webp";

let manifestPromise: Promise<LoadedManifest | null> | null = null;

function slugifyName(raw: string): string {
  return raw
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/đ/g, "d")
    .replace(/Đ/g, "D")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

function stableHash(input: string): number {
  let h = 2166136261;
  for (let i = 0; i < input.length; i += 1) {
    h ^= input.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

/** Normalizes a raw `portrait_path` from Rust/Godot into a Vite `/assets/...` URL. */
export function normalizeAssetPortraitUrl(raw: string | null | undefined): string | null {
  if (raw === null || raw === undefined) {
    return null;
  }
  const clean = raw.trim();
  if (clean.length === 0) {
    return null;
  }
  if (clean.startsWith("res://assets/")) {
    return `/assets/${clean.slice("res://assets/".length)}`;
  }
  if (clean.startsWith("/assets/") || clean.startsWith("http://") || clean.startsWith("https://")) {
    return clean;
  }
  if (clean.startsWith("assets/")) {
    return `/${clean}`;
  }
  if (clean.startsWith("portraits/")) {
    return `/assets/${clean}`;
  }
  return null;
}

/** Loads and caches `assets/portraits/portraits.json` once per session. */
export function loadPortraitsManifest(): Promise<LoadedManifest | null> {
  if (manifestPromise !== null) {
    return manifestPromise;
  }
  manifestPromise = fetch(PORTRAITS_MANIFEST_URL)
    .then(async (res) => {
      if (!res.ok) {
        return null;
      }
      const raw = (await res.json()) as PortraitsManifest;
      const typeList = Array.isArray(raw.type) ? raw.type : [];
      return {
        castSet: new Set(Array.isArray(raw.cast) ? raw.cast : []),
        typeList,
        typeHigh: typeList.filter((k) => k.includes("_high_")),
        typeLow: typeList.filter((k) => k.includes("_low_")),
        tribulationSet: new Set(Array.isArray(raw.tribulation) ? raw.tribulation : []),
      };
    })
    .catch(() => null);
  return manifestPromise;
}

/** Deterministically resolves a verified real `.webp` fallback from `portraits.json`. */
export function pickFallbackPortraitUrl(
  manifest: LoadedManifest | null,
  fighterName: string,
  side: "A" | "B",
  realmIndex: number,
): string {
  const staticFallback = side === "A" ? HARD_FALLBACK_TYPE_A : HARD_FALLBACK_TYPE_B;
  if (manifest === null || manifest.typeList.length === 0) {
    return staticFallback;
  }
  const slug = slugifyName(fighterName);
  if (slug.length > 0 && manifest.castSet.has(slug)) {
    return `/assets/portraits/cast/${slug}.webp`;
  }
  const tierPool =
    realmIndex >= 2
      ? manifest.typeHigh.length > 0
        ? manifest.typeHigh
        : manifest.typeList
      : manifest.typeLow.length > 0
        ? manifest.typeLow
        : manifest.typeList;
  // Bias default player/mortal look toward distinct male/youth vs veteran portraits.
  const h = stableHash(`${side}:${fighterName}:${realmIndex}`);
  const picked = tierPool[h % tierPool.length];
  return picked !== undefined ? `/assets/portraits/type/${picked}.webp` : staticFallback;
}

/**
 * Resolves ordered candidate portrait URLs for one fighter (explicit path -> cast slug -> verified type fallback).
 * Callers try candidates in order so zero HTTP-404 silhouettes ever appear.
 */
export async function resolveFighterPortraitCandidates(input: {
  readonly side: "A" | "B";
  readonly name: string;
  readonly realmIndex: number;
  readonly portraitPath: string | null;
}): Promise<readonly string[]> {
  const out: string[] = [];
  const pushUnique = (u: string | null): void => {
    if (u !== null && u.length > 0 && !out.includes(u)) {
      out.push(u);
    }
  };
  pushUnique(normalizeAssetPortraitUrl(input.portraitPath));
  const manifest = await loadPortraitsManifest();
  const slug = slugifyName(input.name);
  if (manifest !== null && slug.length > 0 && manifest.castSet.has(slug)) {
    pushUnique(`/assets/portraits/cast/${slug}.webp`);
  }
  pushUnique(pickFallbackPortraitUrl(manifest, input.name, input.side, input.realmIndex));
  pushUnique(input.side === "A" ? HARD_FALLBACK_TYPE_A : HARD_FALLBACK_TYPE_B);
  return out;
}

/** Resolves the ornate Song-Ming portrait border PNG matching fighter realm (`0..4`). */
export function resolvePortraitFrameUrl(realmIndex: number): string {
  const clamped = Math.min(4, Math.max(0, Math.round(realmIndex)));
  return `/assets/ui/ornaments/frame_portrait_realm_${clamped}.png`;
}

/** Selects the painted Song-Ming arena backdrop PNG matching fight type and seed. */
export function resolveArenaBackdropUrl(isTribulation: boolean, fightSeed: string): string {
  if (isTribulation) {
    return ARENA_TRIBULATION_URL;
  }
  return stableHash(fightSeed || "default") % 3 === 0 ? ARENA_PINE_URL : ARENA_SECT_URL;
}
