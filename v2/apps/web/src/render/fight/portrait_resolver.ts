/**
 * Real v1 portrait, ornate realm-frame, beast/insect/tribulation portrait, and painted
 * arena-backdrop resolver.
 *
 * Loads `/assets/portraits/portraits.json` once and verifies beast (`16`), insect (`8`),
 * and tribulation (`30`) catalogs so every resolved URL exists on disk with zero HTTP 404s.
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

export type FighterPortraitKind = "cultivator" | "beast" | "insect" | "tribulation";

export interface FighterPortraitQuery {
  readonly side: "A" | "B";
  readonly name: string;
  readonly realmIndex: number;
  readonly portraitPath: string | null;
  readonly entityId?: string | null | undefined;
  readonly kind?: FighterPortraitKind | undefined;
  readonly family?: string | null | undefined;
  readonly phase?: 1 | 2 | undefined;
}

const PORTRAITS_MANIFEST_URL = "/assets/portraits/portraits.json";
const ARENA_SECT_URL = "/assets/art/ui_banners/arena_sect_courtyard.png";
const ARENA_PINE_URL = "/assets/art/ui_banners/arena_pine_ridge.png";
const ARENA_TRIBULATION_URL = "/assets/art/ui_banners/arena_tribulation_sky.png";

/** Curated disk-verified `1536x864` place paintings matching v1 `_place_backdrop` (`assets/art/places/*.webp`). */
export const CURATED_PLACE_BACKDROP_URLS: readonly string[] = [
  "/assets/art/places/1.webp",
  "/assets/art/places/10.webp",
  "/assets/art/places/100.webp",
  "/assets/art/places/1000.webp",
  "/assets/art/places/1001.webp",
  "/assets/art/places/1002.webp",
  "/assets/art/places/1003.webp",
  "/assets/art/places/1004.webp",
  "/assets/art/places/1005.webp",
  "/assets/art/places/1006.webp",
  "/assets/art/places/1007.webp",
  "/assets/art/places/1008.webp",
];

export type ArenaBackdropMode = "tribulation" | "place" | "arena";

export interface ArenaBackdropSpec {
  readonly url: string;
  readonly mode: ArenaBackdropMode;
  readonly fallbackUrl: string;
}

/** Static safe fallbacks verified to exist on disk. */
const HARD_FALLBACK_TYPE_A = "/assets/portraits/type/m_youth_loose_low_0.webp";
const HARD_FALLBACK_TYPE_B = "/assets/portraits/type/m_prime_phuong_minh_high_0.webp";
const HARD_FALLBACK_BEAST = "/assets/portraits/beasts/family_lynx_tiger.webp";
const HARD_FALLBACK_INSECT = "/assets/icons/insects/thiet_khai.png";

/** All 16 verified spirit-beast portrait slugs in `assets/portraits/beasts/*.webp`. */
export const BEAST_PORTRAIT_SLUGS: readonly string[] = [
  "bach_ho_vuong",
  "bich_lam_dieu",
  "family_cattle_turtle",
  "family_crane_raptor",
  "family_lynx_tiger",
  "family_sable_marten",
  "family_seal_aquatic",
  "family_spirit_bird",
  "family_spirit_steed",
  "family_wolf_hound",
  "han_suong_lang",
  "huyen_bang_quy",
  "loi_van_ky",
  "thanh_phong_bang",
  "thuong_hai_giao",
  "xich_diem_loan",
];

/** All 8 verified insect-swarm icon slugs in `assets/icons/insects/*.png`. */
export const INSECT_ICON_SLUGS: readonly string[] = [
  "bich_doc",
  "han_tam",
  "huyet_sat",
  "loi_cham",
  "thiet_khai",
  "thon_linh",
  "u_anh",
  "xich_diem",
];

/** All 30 verified tribulation boss portraits in `assets/portraits/tribulation/*.webp` (15 base + 15 p2). */
export const TRIBULATION_BOSS_PORTRAIT_SLUGS: readonly string[] = [
  "tk_cuu_tieu_hinh", "tk_cuu_tieu_hinh__p2",
  "tk_huyen_bang_loi", "tk_huyen_bang_loi__p2",
  "tk_huyen_nhac_loi", "tk_huyen_nhac_loi__p2",
  "tk_kim_loi_ton", "tk_kim_loi_ton__p2",
  "tk_na_am_phong_hon", "tk_na_am_phong_hon__p2",
  "tk_na_canh_loi_chuy", "tk_na_canh_loi_chuy__p2",
  "tk_na_cuu_viem_hoa", "tk_na_cuu_viem_hoa__p2",
  "tk_na_tam_ma_dao_anh", "tk_na_tam_ma_dao_anh__p2",
  "tk_na_thanh_loi_kiet", "tk_na_thanh_loi_kiet__p2",
  "tk_na_xich_phong_tuy", "tk_na_xich_phong_tuy__p2",
  "tk_nghiep_hoa_loi_kiep", "tk_nghiep_hoa_loi_kiep__p2",
  "tk_ngu_hanh_loi", "tk_ngu_hanh_loi__p2",
  "tk_tam_ma_loi_anh", "tk_tam_ma_loi_anh__p2",
  "tk_thien_hoa_kiem", "tk_thien_hoa_kiem__p2",
  "tk_u_minh_than_kiep", "tk_u_minh_than_kiep__p2",
];

const BEAST_SLUG_SET: ReadonlySet<string> = new Set(BEAST_PORTRAIT_SLUGS);
const INSECT_SLUG_SET: ReadonlySet<string> = new Set(INSECT_ICON_SLUGS);
const TRIBULATION_SLUG_SET: ReadonlySet<string> = new Set(TRIBULATION_BOSS_PORTRAIT_SLUGS);

/** Ascension tribulation boss IDs mapped onto their base painted portrait stems (matching `vfx_recipes.json`). */
const TRIBULATION_ASC_ALIAS: Readonly<Record<string, string>> = {
  tk_asc_kim_cuong_thien_hinh: "tk_kim_loi_ton",
  tk_asc_thai_son_ap_dinh: "tk_huyen_nhac_loi",
  tk_asc_cuu_tieu_loi_bao: "tk_na_thanh_loi_kiet",
  tk_asc_thai_duong_chan_hoa: "tk_thien_hoa_kiem",
  tk_asc_van_dao_tam_ma: "tk_tam_ma_loi_anh",
  tk_asc_thai_hu_hon_kiep: "tk_u_minh_than_kiep",
  tk_asc_khong_gian_liet_kiep: "tk_ngu_hanh_loi",
  tk_asc_cuu_thien_pha_gioi: "tk_cuu_tieu_hinh",
};

const BEAST_FAMILY_KEYWORDS: readonly (readonly [readonly string[], string])[] = [
  [["bao", "ho", "lynx", "tiger"], "family_lynx_tiger"],
  [["hac", "ung", "crane", "raptor"], "family_crane_raptor"],
  [["dieu", "chim", "bird", "loan"], "family_spirit_bird"],
  [["lang", "khuyen", "wolf", "hound"], "family_wolf_hound"],
  [["ma", "ngua", "steed", "horse"], "family_spirit_steed"],
  [["thu", "sable", "marten"], "family_sable_marten"],
  [["nguu", "quy", "cattle", "turtle", "ox"], "family_cattle_turtle"],
  [["thuy", "giao", "seal", "aquatic"], "family_seal_aquatic"],
];

let manifestPromise: Promise<LoadedManifest | null> | null = null;
let manifestRetryAtMs = 0;
const MANIFEST_RETRY_DELAY_MS = 15_000;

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

/** Resolves a verified beast portrait URL under `/assets/portraits/beasts/*.webp`. */
export function resolveBeastPortraitUrl(slugOrName: string, family?: string | null): string {
  const candidates = [
    slugifyName(slugOrName.replace(/^beast:/i, "")),
    family ? slugifyName(family) : "",
    family ? `family_${slugifyName(family)}` : "",
  ];
  for (const c of candidates) {
    if (c.length > 0 && BEAST_SLUG_SET.has(c)) {
      return `/assets/portraits/beasts/${c}.webp`;
    }
  }
  const slug = slugifyName(slugOrName);
  for (const [keywords, famSlug] of BEAST_FAMILY_KEYWORDS) {
    if (keywords.some((kw) => slug.includes(kw))) {
      return `/assets/portraits/beasts/${famSlug}.webp`;
    }
  }
  return HARD_FALLBACK_BEAST;
}

/** Resolves a verified insect-swarm icon URL under `/assets/icons/insects/*.png`. */
export function resolveInsectIconUrl(slugOrName: string): string {
  const clean = slugifyName(slugOrName.replace(/^colony:/i, ""));
  if (INSECT_SLUG_SET.has(clean)) {
    return `/assets/icons/insects/${clean}.png`;
  }
  for (const slug of INSECT_ICON_SLUGS) {
    if (clean.includes(slug)) {
      return `/assets/icons/insects/${slug}.png`;
    }
  }
  return HARD_FALLBACK_INSECT;
}

/** Resolves a verified tribulation boss portrait URL under `/assets/portraits/tribulation/*.webp`. */
export function resolveTribulationPortraitUrl(bossIdOrName: string, phase: 1 | 2 = 1): string {
  const rawSlug = slugifyName(bossIdOrName.replace(/^tribulation:/i, ""));
  const mapped = TRIBULATION_ASC_ALIAS[rawSlug] ?? rawSlug;
  const p2Slug = `${mapped}__p2`;
  if (phase === 2 && TRIBULATION_SLUG_SET.has(p2Slug)) {
    return `/assets/portraits/tribulation/${p2Slug}.webp`;
  }
  if (TRIBULATION_SLUG_SET.has(mapped)) {
    return `/assets/portraits/tribulation/${mapped}.webp`;
  }
  for (const slug of TRIBULATION_BOSS_PORTRAIT_SLUGS) {
    if (!slug.endsWith("__p2") && rawSlug.length >= 4 && (rawSlug.includes(slug) || slug.includes(rawSlug))) {
      return `/assets/portraits/tribulation/${phase === 2 && TRIBULATION_SLUG_SET.has(`${slug}__p2`) ? `${slug}__p2` : slug}.webp`;
    }
  }
  return "/assets/portraits/tribulation/tk_kim_loi_ton.webp";
}

function inferFighterKind(input: FighterPortraitQuery): FighterPortraitKind {
  if (input.kind !== undefined) return input.kind;
  const eid = (input.entityId ?? "").toLowerCase();
  const nm = slugifyName(input.name);
  const path = (input.portraitPath ?? "").toLowerCase();
  if (eid.startsWith("colony:") || eid.includes("insect") || eid.includes("swarm") || path.includes("insects/")) {
    return "insect";
  }
  if (eid.startsWith("tk_") || eid.startsWith("tribulation:") || nm.startsWith("tk_") || path.includes("tribulation/")) {
    return "tribulation";
  }
  if (eid.startsWith("beast:") || path.includes("beasts/") || BEAST_SLUG_SET.has(nm)) {
    return "beast";
  }
  if (INSECT_SLUG_SET.has(nm)) {
    return "insect";
  }
  if (TRIBULATION_SLUG_SET.has(nm) || nm in TRIBULATION_ASC_ALIAS) {
    return "tribulation";
  }
  return "cultivator";
}

/** Normalizes a raw `portrait_path` from Rust/Godot into a Vite `/assets/...` URL. */
export function normalizeAssetPortraitUrl(raw: string | null | undefined): string | null {
  if (raw === null || raw === undefined) return null;
  const clean = raw.trim();
  if (clean.length === 0) return null;
  if (clean.startsWith("res://assets/")) return `/assets/${clean.slice("res://assets/".length)}`;
  if (clean.startsWith("/assets/") || clean.startsWith("http://") || clean.startsWith("https://")) return clean;
  if (clean.startsWith("assets/")) return `/${clean}`;
  if (clean.startsWith("portraits/") || clean.startsWith("icons/")) return `/assets/${clean}`;
  return null;
}

/** Loads and caches `assets/portraits/portraits.json` once per session, clearing transient failures (RC507-P3-13). */
export function loadPortraitsManifest(): Promise<LoadedManifest | null> {
  if (manifestPromise !== null) return manifestPromise;
  const now = typeof performance !== "undefined" ? performance.now() : Date.now();
  if (now < manifestRetryAtMs) return Promise.resolve(null);
  manifestPromise = fetch(PORTRAITS_MANIFEST_URL)
    .then(async (res) => {
      if (!res.ok) {
        manifestPromise = null;
        manifestRetryAtMs = (typeof performance !== "undefined" ? performance.now() : Date.now()) + MANIFEST_RETRY_DELAY_MS;
        return null;
      }
      const raw = (await res.json()) as PortraitsManifest;
      const typeList = Array.isArray(raw.type) ? raw.type : [];
      manifestRetryAtMs = 0;
      return {
        castSet: new Set(Array.isArray(raw.cast) ? raw.cast : []),
        typeList,
        typeHigh: typeList.filter((k) => k.includes("_high_")),
        typeLow: typeList.filter((k) => k.includes("_low_")),
        tribulationSet: new Set(Array.isArray(raw.tribulation) ? raw.tribulation : []),
      };
    })
    .catch(() => {
      manifestPromise = null;
      manifestRetryAtMs = (typeof performance !== "undefined" ? performance.now() : Date.now()) + MANIFEST_RETRY_DELAY_MS;
      return null;
    });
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
  if (manifest === null || manifest.typeList.length === 0) return staticFallback;
  const slug = slugifyName(fighterName);
  if (slug.length > 0 && manifest.castSet.has(slug)) {
    return `/assets/portraits/cast/${slug}.webp`;
  }
  const tierPool =
    realmIndex >= 2
      ? manifest.typeHigh.length > 0 ? manifest.typeHigh : manifest.typeList
      : manifest.typeLow.length > 0 ? manifest.typeLow : manifest.typeList;
  const h = stableHash(`${side}:${fighterName}:${realmIndex}`);
  const picked = tierPool[h % tierPool.length];
  return picked !== undefined ? `/assets/portraits/type/${picked}.webp` : staticFallback;
}

/**
 * Resolves ordered candidate portrait URLs for any fighter (explicit path -> beast / insect /
 * tribulation catalog -> cast slug -> verified type fallback) with zero HTTP 404s.
 */
export async function resolveFighterPortraitCandidates(
  input: FighterPortraitQuery,
): Promise<readonly string[]> {
  const out: string[] = [];
  const pushUnique = (u: string | null): void => {
    if (u !== null && u.length > 0 && !out.includes(u)) out.push(u);
  };
  pushUnique(normalizeAssetPortraitUrl(input.portraitPath));
  const kind = inferFighterKind(input);
  const idOrName = input.entityId ?? input.name;
  if (kind === "insect") {
    pushUnique(resolveInsectIconUrl(idOrName));
    pushUnique(resolveInsectIconUrl(input.name));
    pushUnique(HARD_FALLBACK_INSECT);
    return out;
  }
  if (kind === "beast") {
    pushUnique(resolveBeastPortraitUrl(idOrName, input.family));
    pushUnique(resolveBeastPortraitUrl(input.name, input.family));
    pushUnique(HARD_FALLBACK_BEAST);
    return out;
  }
  if (kind === "tribulation") {
    const phase = input.phase ?? 1;
    pushUnique(resolveTribulationPortraitUrl(idOrName, phase));
    pushUnique(resolveTribulationPortraitUrl(input.name, phase));
    return out;
  }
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

/** Selects the fallback painted arena PNG (`arena_sect_courtyard` / `arena_pine_ridge`). */
export function resolveArenaFallbackUrl(fightSeed: string): string {
  return stableHash(fightSeed || "default") % 3 === 0 ? ARENA_PINE_URL : ARENA_SECT_URL;
}

/**
 * Resolves the primary Duel Scroll backdrop URL and shader mode:
 * - Tribulation -> procedural storm sky (`mode: "tribulation"`)
 * - Active place `continentId` or seeded curated `1536x864` place painting (`mode: "place"`)
 * - Fallback -> `arena_sect_courtyard.png` / `arena_pine_ridge.png` (`mode: "arena"`)
 */
export function resolveArenaBackdropSpec(
  isTribulation: boolean,
  fightSeed: string,
  placeContinentId?: number | null,
): ArenaBackdropSpec {
  const fallbackUrl = resolveArenaFallbackUrl(fightSeed);
  if (isTribulation) {
    return { url: ARENA_TRIBULATION_URL, mode: "tribulation", fallbackUrl };
  }
  if (
    typeof placeContinentId === "number" &&
    Number.isInteger(placeContinentId) &&
    placeContinentId > 0
  ) {
    return {
      url: `/assets/art/places/${placeContinentId}.webp`,
      mode: "place",
      fallbackUrl,
    };
  }
  const idx = stableHash(fightSeed || "default") % CURATED_PLACE_BACKDROP_URLS.length;
  const placeUrl = CURATED_PLACE_BACKDROP_URLS[idx] ?? CURATED_PLACE_BACKDROP_URLS[0]!;
  return { url: placeUrl, mode: "place", fallbackUrl };
}

/** Selects the painted Song-Ming arena backdrop URL matching fight type and seed. */
export function resolveArenaBackdropUrl(isTribulation: boolean, fightSeed: string): string {
  return resolveArenaBackdropSpec(isTribulation, fightSeed).url;
}
