/**
 * Deterministic character portrait URL resolver backed by `/assets/portraits/portraits.json`.
 *
 * Strictly checks the live manifest before returning any `/assets/portraits/` URL so
 * unmapped NPCs never trigger HTTP 404 console errors in WebGL/Playwright checks.
 */

export interface PortraitManifest {
  readonly castSet: ReadonlySet<string>;
  readonly typeList: readonly string[];
}

export interface CharacterPortraitInput {
  readonly person_id: string;
  readonly name: string;
  readonly age: number;
  readonly realm_index: number;
  readonly sect_id: string | null;
  readonly sect_name: string | null;
  readonly portrait_path?: string | null;
}

const MANIFEST_URL = "/assets/portraits/portraits.json";

let cachedPromise: Promise<PortraitManifest | null> | null = null;
let cachedManifest: PortraitManifest | null = null;

function foldSlug(raw: string): string {
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase()
    .trim()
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

function normalizeExplicitPortrait(raw: string | null | undefined): string | null {
  if (raw === null || raw === undefined) return null;
  const trimmed = raw.trim();
  if (trimmed.length === 0) return null;
  if (trimmed.startsWith("res://assets/")) return `/assets/${trimmed.slice("res://assets/".length)}`;
  if (trimmed.startsWith("/assets/") || trimmed.startsWith("http")) return trimmed;
  if (trimmed.startsWith("portraits/")) return `/assets/${trimmed}`;
  return null;
}

function inferAttireSlug(sectId: string | null, sectName: string | null): string {
  const folded = foldSlug(sectName ?? "");
  if (folded.includes("thien_xu")) return "thien_xu";
  if (folded.includes("tung_dao")) return "tung_dao";
  if (folded.includes("lac_ha")) return "lac_ha";
  if (folded.includes("thinh_vu")) return "thinh_vu";
  if (folded.includes("bang_tam")) return "bang_tam";
  if (folded.includes("thuy_vi")) return "thuy_vi";
  if (folded.includes("phuong_minh")) return "phuong_minh";
  if (sectId !== null && /^s\d+$/i.test(sectId)) return "minor_trung";
  return "loose";
}

/** Loads and caches `/assets/portraits/portraits.json` once per browser session. */
export function loadPortraitManifest(): Promise<PortraitManifest | null> {
  if (cachedManifest !== null) return Promise.resolve(cachedManifest);
  if (cachedPromise !== null) return cachedPromise;
  cachedPromise = fetch(MANIFEST_URL)
    .then(async (res) => {
      if (!res.ok) return null;
      const json = (await res.json()) as { type?: unknown; cast?: unknown };
      const typeList = Array.isArray(json.type)
        ? json.type.filter((item): item is string => typeof item === "string" && item.length > 0)
        : [];
      const castList = Array.isArray(json.cast)
        ? json.cast.filter((item): item is string => typeof item === "string" && item.length > 0)
        : [];
      const manifest: PortraitManifest = { castSet: new Set(castList), typeList };
      cachedManifest = manifest;
      return manifest;
    })
    .catch(() => null);
  return cachedPromise;
}

/** Synchronously returns cached manifest if already resolved. */
export function getCachedPortraitManifest(): PortraitManifest | null {
  return cachedManifest;
}

/** Resolves a guaranteed-existing portrait URL (or `null` before manifest resolves). */
export function resolveCharacterPortraitUrl(
  person: CharacterPortraitInput,
  manifest: PortraitManifest | null,
): string | null {
  const explicit = normalizeExplicitPortrait(person.portrait_path);
  if (explicit !== null) return explicit;
  if (manifest === null) return null;

  const nameSlug = foldSlug(person.name);
  if (nameSlug.length > 0 && manifest.castSet.has(nameSlug)) {
    return `/assets/portraits/cast/${nameSlug}.webp`;
  }

  if (manifest.typeList.length === 0) return null;
  const h = stableHash(`${person.person_id}:${person.name}`);
  const sex = h % 2 === 0 ? "m" : "f";
  const ageBand = person.age < 26 ? "youth" : person.age < 90 ? "prime" : "elder";
  const attire = inferAttireSlug(person.sect_id, person.sect_name);
  const tier = person.realm_index >= 2 ? "high" : "low";

  const exactPrefix = `${sex}_${ageBand}_${attire}_${tier}_`;
  const loosePrefix = `${sex}_${ageBand}_loose_${tier}_`;
  const exactMatches = manifest.typeList.filter((k) => k.startsWith(exactPrefix));
  const pool =
    exactMatches.length > 0
      ? exactMatches
      : manifest.typeList.filter((k) => k.startsWith(loosePrefix));
  const finalPool = pool.length > 0 ? pool : manifest.typeList;
  const chosen = finalPool[h % finalPool.length];
  return chosen !== undefined ? `/assets/portraits/type/${chosen}.webp` : null;
}

/** Returns the real Rosewood realm frame ornament PNG for realm index `0..=4`. */
export function realmFrameOrnamentUrl(realmIndex: number): string {
  const clamped = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return `/assets/ui/ornaments/frame_portrait_realm_${clamped}.png`;
}

/** Formats stat labels neatly without stripping Vietnamese diacritics. */
export function formatStatLabel(raw: string): string {
  return raw
    .replace(/_/g, " ")
    .trim()
    .replace(/(^|\s)([a-z])/g, (_m, sp: string, ch: string) => `${sp}${ch.toUpperCase()}`);
}
