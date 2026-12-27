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
  readonly sex?: string | null;
  readonly lifespan_max?: number | null;
}

/**
 * Pixel-measured inner transparent apertures `(left, top, right, bottom)` for
 * `frame_portrait_realm_0..4.png` (`320x426`) matching `illustrated.gd`.
 */
export const REALM_FRAME_APERTURES: readonly (readonly [number, number, number, number])[] = [
  [0.05, 0.04, 0.95, 0.96],
  [0.069, 0.053, 0.928, 0.935],
  [0.088, 0.095, 0.91, 0.925],
  [0.088, 0.11, 0.91, 0.908],
  [0.08, 0.15, 0.92, 0.92],
];

/** Returns normalized `[left, top, right, bottom]` aperture coordinates for realm index `0..=4`. */
export function realmFrameAperture(realmIndex: number): readonly [number, number, number, number] {
  const clamped = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return REALM_FRAME_APERTURES[clamped] ?? REALM_FRAME_APERTURES[0]!;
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
  let url: string | null = null;
  if (trimmed.startsWith("res://assets/")) url = `/assets/${trimmed.slice("res://assets/".length)}`;
  else if (trimmed.startsWith("/assets/") || trimmed.startsWith("http")) url = trimmed;
  else if (trimmed.startsWith("portraits/")) url = `/assets/${trimmed}`;
  if (url === null) return null;
  // IC-W16-M4-03: packaged desktop builds exclude superseded *__p1.webp cast portraits;
  // always normalize saved/legacy __p1.webp paths to guaranteed-shipped base .webp.
  return url.replace(/\/portraits\/cast\/([^/?#]+)__p1\.webp(?=($|[?#]))/i, "/portraits/cast/$1.webp");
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
      if (!res.ok) {
        cachedPromise = null;
        return null;
      }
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
    .catch(() => {
      cachedPromise = null;
      return null;
    });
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
  const lifeMax = person.lifespan_max !== null && person.lifespan_max !== undefined && person.lifespan_max > 0
    ? person.lifespan_max
    : null;
  const ageRatio = lifeMax !== null ? person.age / lifeMax : null;
  if (nameSlug.length > 0) {
    if (ageRatio !== null && ageRatio >= 0.92 && manifest.castSet.has(`${nameSlug}__p2`)) {
      return `/assets/portraits/cast/${nameSlug}__p2.webp`;
    }
    if (manifest.castSet.has(nameSlug)) {
      return `/assets/portraits/cast/${nameSlug}.webp`;
    }
  }

  if (manifest.typeList.length === 0) return null;
  const h = stableHash(`${person.person_id}:${person.name}`);
  const rawSex = (person.sex ?? "").trim().toLowerCase();
  const sex =
    rawSex === "m" || rawSex === "male" || rawSex === "nam"
      ? "m"
      : rawSex === "f" || rawSex === "female" || rawSex === "nu" || rawSex === "nữ"
        ? "f"
        : (h % 2 === 0 ? "m" : "f");
  const ageBand =
    person.age < 26 && (ageRatio === null || ageRatio < 0.35)
      ? "youth"
      : ageRatio !== null
        ? ageRatio >= 0.72
          ? "elder"
          : "prime"
        : person.age < 90
          ? "prime"
          : "elder";
  const attire = inferAttireSlug(person.sect_id, person.sect_name);
  const tier = person.realm_index >= 2 ? "high" : "low";

  const tiers = [
    `${sex}_${ageBand}_${attire}_${tier}_`,
    `${sex}_${ageBand}_loose_${tier}_`,
    `${sex}_${ageBand}_`,
    `${sex}_`,
  ];
  let finalPool: readonly string[] = manifest.typeList;
  for (const prefix of tiers) {
    const matches = manifest.typeList.filter((k) => k.startsWith(prefix));
    if (matches.length > 0) {
      finalPool = matches;
      break;
    }
  }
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
