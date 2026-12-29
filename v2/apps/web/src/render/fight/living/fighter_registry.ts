/**
 * CPU-only Living Fighters manifest registry (`assets/fighters/fighters.json`).
 *
 * Strictly stores parsed JSON metadata only — ZERO global `THREE.Texture` instances.
 * Enforces style-strict lookup (`painted` vs `chibi`, one style on screen at a time),
 * `res://` -> `/assets/` path normalization, D5 tribulation/spirit-beast resolution,
 * D7 player birth presets, and zero-I/O DI injection for Node unit tests.
 */

export type FighterStyleName = "painted" | "chibi";
export type FighterStyleSetting = "style_c" | "chibi";

export const DEFAULT_FIGHTERS_MANIFEST_URL = "/assets/fighters/fighters.json";

export const DEFAULT_DESIGN_HEIGHTS: Readonly<Record<FighterStyleName, number>> = {
  painted: 290,
  chibi: 235,
};

export interface WeaponPieceEntry {
  readonly open_tex: string;
  readonly open_sway_map: string;
  readonly open_outline_map: string;
  readonly weapon_tex: string;
  readonly weapon_held_tex: string;
  readonly x: number;
  readonly y: number;
  readonly hilt: readonly [number, number];
  readonly tip: readonly [number, number];
}

export interface NormalizedFighterEntry {
  readonly tex: string;
  readonly sway_map: string;
  readonly outline_map: string;
  readonly open_tex: string;
  readonly open_sway_map: string;
  readonly open_outline_map: string;
  readonly weapon_tex: string;
  readonly weapon_piece: WeaponPieceEntry | null;
  readonly w: number;
  readonly h: number;
  readonly m: number;
  readonly pic_w: number;
  readonly pic_h: number;
  readonly body_h: number;
  readonly has_weapon: boolean;
  readonly facing: "left" | "right";
  readonly stand: readonly [number, number];
  readonly body: readonly [number, number];
  readonly focus: readonly [number, number, number, number];
  readonly sockets: Readonly<Record<string, readonly [number, number]>>;
}

export interface NormalizedBossEntry {
  readonly kind: "tribulation" | "beast";
  readonly element: string;
  readonly lord_tex: string;
  readonly storm_tex: string | null;
  readonly w: number;
  readonly h: number;
  readonly m: number;
  readonly pic_w: number;
  readonly pic_h: number;
  readonly design_height: number;
  readonly stand: readonly [number, number];
  readonly sockets: Readonly<Record<string, readonly [number, number]>>;
}

interface RawManifest {
  readonly canonical_facing?: unknown;
  readonly styles?: Record<string, unknown>;
  readonly fighters?: Record<string, Record<string, unknown>>;
  readonly bosses?: Record<string, Record<string, unknown>>;
  readonly player_presets?: Record<string, unknown>;
  readonly default_player_preset?: unknown;
}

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

/** Normalizes `res://...` or relative asset paths into `/assets/...` URLs (never emits `res://`). */
export function normalizeFighterAssetUrl(raw: string | null | undefined): string {
  if (raw === null || raw === undefined) return "";
  let s = raw.trim();
  if (s.length === 0) return "";
  if (s.startsWith("http://") || s.startsWith("https://")) return s;
  if (s.startsWith("res://")) s = s.slice("res://".length);
  s = s.replace(/^\/+/, "");
  if (s.length === 0) return "";
  return `/${s}`;
}

/** Normalizes a setting token (`"style_c"` | `"painted"` | `"chibi"`) to manifest style key. */
export function normalizeFighterStyleName(raw: string | null | undefined): FighterStyleName {
  const s = (raw ?? "").trim().toLowerCase();
  return s === "chibi" ? "chibi" : "painted";
}

/** Normalizes a setting token to canonical v2 setting (`"style_c"` | `"chibi"`). */
export function normalizeFighterStyleSetting(raw: string | null | undefined): FighterStyleSetting {
  const s = (raw ?? "").trim().toLowerCase();
  return s === "chibi" ? "chibi" : "style_c";
}

function asRecord(v: unknown): Record<string, unknown> | null {
  return typeof v === "object" && v !== null && !Array.isArray(v)
    ? (v as Record<string, unknown>)
    : null;
}

function asNum(v: unknown, fallback: number): number {
  return typeof v === "number" && Number.isFinite(v) ? v : fallback;
}

function asStr(v: unknown, fallback = ""): string {
  return typeof v === "string" ? v : fallback;
}

function asPair(v: unknown, fallback: readonly [number, number]): readonly [number, number] {
  if (Array.isArray(v) && v.length >= 2) {
    return [asNum(v[0], fallback[0]), asNum(v[1], fallback[1])];
  }
  return fallback;
}

function asQuad(
  v: unknown,
  fallback: readonly [number, number, number, number],
): readonly [number, number, number, number] {
  if (Array.isArray(v) && v.length >= 4) {
    return [
      asNum(v[0], fallback[0]),
      asNum(v[1], fallback[1]),
      asNum(v[2], fallback[2]),
      asNum(v[3], fallback[3]),
    ];
  }
  return fallback;
}

function parseSockets(raw: unknown): Record<string, readonly [number, number]> {
  const rec = asRecord(raw);
  const out: Record<string, readonly [number, number]> = {};
  if (rec === null) return out;
  for (const [k, v] of Object.entries(rec)) {
    if (Array.isArray(v) && v.length >= 2) {
      out[k.trim().toLowerCase()] = [asNum(v[0], 0), asNum(v[1], 0)];
    }
  }
  return out;
}

function stripKeyPrefixes(raw: string): string {
  let s = raw.trim().toLowerCase();
  for (const pref of ["res://assets/portraits/", "/assets/portraits/", "assets/portraits/", "cast/", "type/", "tribulation/", "beasts/", "beast/", "tribulation:"]) {
    if (s.startsWith(pref)) {
      s = s.slice(pref.length);
    }
  }
  if (s.endsWith(".webp")) s = s.slice(0, -5);
  else if (s.endsWith(".png")) s = s.slice(0, -4);
  if (s.endsWith("__p1") || s.endsWith("__p2")) s = s.slice(0, -4);
  return s;
}

function tokenizeSlug(raw: string): Set<string> {
  const normalized = raw
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/đ/g, "d")
    .replace(/Đ/g, "D")
    .toLowerCase();
  const out = new Set<string>();
  for (const tok of normalized.split(/[^a-z0-9]+/)) {
    if (tok.length > 0) out.add(tok);
  }
  return out;
}

function normalizeWeaponPiece(raw: unknown): WeaponPieceEntry | null {
  const rec = asRecord(raw);
  if (rec === null) return null;
  return {
    open_tex: normalizeFighterAssetUrl(asStr(rec["open_tex"])),
    open_sway_map: normalizeFighterAssetUrl(asStr(rec["open_sway_map"])),
    open_outline_map: normalizeFighterAssetUrl(asStr(rec["open_outline_map"])),
    weapon_tex: normalizeFighterAssetUrl(asStr(rec["weapon_tex"])),
    weapon_held_tex: normalizeFighterAssetUrl(asStr(rec["weapon_held_tex"])),
    x: asNum(rec["x"], 0),
    y: asNum(rec["y"], 0),
    hilt: asPair(rec["hilt"], [0, 0]),
    tip: asPair(rec["tip"], [0, 0]),
  };
}

/** Normalizes one style-specific living fighter entry without mutating the source object. */
export function normalizeFighterEntry(
  raw: Record<string, unknown>,
  defaultFacing: "left" | "right" = "right",
): NormalizedFighterEntry {
  const w = Math.max(asNum(raw["w"], 1000), 1);
  const h = Math.max(asNum(raw["h"], 1000), 1);
  const m = asNum(raw["m"], 0);
  const picW = Math.max(asNum(raw["pic_w"], w - 2 * m), 1);
  const picH = Math.max(asNum(raw["pic_h"], h - 2 * m), 1);
  const wp = normalizeWeaponPiece(raw["weapon_piece"] ?? raw["weapon"]);
  const rawFacing = asStr(raw["facing"] ?? raw["canonical_facing"], defaultFacing).trim().toLowerCase();
  const facing: "left" | "right" = rawFacing === "left" ? "left" : "right";
  const sockets = parseSockets(raw["sockets"] ?? raw["at"]);
  const swayMap = normalizeFighterAssetUrl(asStr(raw["sway_map"] ?? raw["map"]));
  const outMap = normalizeFighterAssetUrl(asStr(raw["outline_map"] ?? raw["out"]));
  const openTex = normalizeFighterAssetUrl(asStr(raw["open_tex"])) || (wp?.open_tex ?? "");
  const weaponTex = normalizeFighterAssetUrl(asStr(raw["weapon_tex"])) || (wp?.weapon_tex ?? "");

  return {
    tex: normalizeFighterAssetUrl(asStr(raw["tex"])),
    sway_map: swayMap,
    outline_map: outMap,
    open_tex: openTex,
    open_sway_map: wp?.open_sway_map ?? "",
    open_outline_map: wp?.open_outline_map ?? "",
    weapon_tex: weaponTex,
    weapon_piece: wp,
    w,
    h,
    m,
    pic_w: picW,
    pic_h: picH,
    body_h: asNum(raw["body_h"], picH),
    has_weapon: Boolean(raw["has_weapon"]),
    facing,
    stand: asPair(raw["stand"], [picW * 0.5, picH]),
    body: asPair(raw["body"], [picW * 0.5, picH * 0.5]),
    focus: asQuad(raw["focus"], [0, 0, 0, 0]),
    sockets,
  };
}

/** Normalizes one tribulation boss or spirit-beast entry without mutating the source object. */
export function normalizeBossEntry(raw: Record<string, unknown>): NormalizedBossEntry {
  const kindRaw = asStr(raw["kind"], "beast").trim().toLowerCase();
  const kind: "tribulation" | "beast" = kindRaw === "tribulation" ? "tribulation" : "beast";
  const w = Math.max(asNum(raw["w"], 1024), 1);
  const h = Math.max(asNum(raw["h"], 1536), 1);
  const m = asNum(raw["m"], 0);
  const lordTex = normalizeFighterAssetUrl(asStr(raw["lord_tex"] ?? raw["tex"]));
  const stormStr = normalizeFighterAssetUrl(asStr(raw["storm_tex"]));
  return {
    kind,
    element: asStr(raw["element"], kind === "tribulation" ? "loi" : "phys"),
    lord_tex: lordTex,
    storm_tex: stormStr.length > 0 ? stormStr : null,
    w,
    h,
    m,
    pic_w: Math.max(asNum(raw["pic_w"], w), 1),
    pic_h: Math.max(asNum(raw["pic_h"], h), 1),
    design_height: Math.max(asNum(raw["design_height"], kind === "tribulation" ? 430 : 400), 100),
    stand: asPair(raw["stand"], [w * 0.5, h]),
    sockets: parseSockets(raw["sockets"] ?? raw["places"] ?? raw["at"]),
  };
}

export interface ResolveBossKeyOptions {
  readonly isTribulation?: boolean | undefined;
  readonly bossId?: string | null | undefined;
}

/**
 * Pure CPU-side fighter & boss manifest registry.
 * Supports `fetch()` in browser and direct `loadFromObject()` in Node unit tests.
 */
export class FighterRegistry {
  private loaded = false;
  private canonicalFacing: "left" | "right" = "right";
  private readonly designHeights = new Map<FighterStyleName, number>([
    ["painted", DEFAULT_DESIGN_HEIGHTS.painted],
    ["chibi", DEFAULT_DESIGN_HEIGHTS.chibi],
  ]);
  private readonly fighters = new Map<string, Partial<Record<FighterStyleName, NormalizedFighterEntry>>>();
  private readonly bosses = new Map<string, NormalizedBossEntry>();
  private readonly playerPresets = new Map<string, string>();
  private defaultPlayerPreset = "tong_mon_m";

  isLoaded(): boolean {
    return this.loaded;
  }

  getCanonicalFacing(): "left" | "right" {
    return this.canonicalFacing;
  }

  /** Fetches and parses `fighters.json` over HTTP/app://; returns false gracefully on failure. */
  async loadFromUrl(url = DEFAULT_FIGHTERS_MANIFEST_URL): Promise<boolean> {
    if (typeof fetch !== "function") return false;
    try {
      const res = await fetch(url);
      if (!res.ok) return false;
      const json: unknown = await res.json();
      return this.loadFromObject(json);
    } catch {
      return false;
    }
  }

  /** Populates the registry from a parsed `fighters.json` object (zero I/O for unit tests). */
  loadFromObject(data: unknown): boolean {
    this.clear();
    const root = asRecord(data) as RawManifest | null;
    if (root === null) return false;

    const rawFacing = asStr(root.canonical_facing, "right").trim().toLowerCase();
    this.canonicalFacing = rawFacing === "left" ? "left" : "right";

    const styles = asRecord(root.styles);
    if (styles !== null) {
      for (const sName of ["painted", "chibi"] as const) {
        const sRec = asRecord(styles[sName]);
        if (sRec !== null && typeof sRec["design_height"] === "number") {
          this.designHeights.set(sName, Math.max(sRec["design_height"], 1));
        }
      }
    }

    const rawFighters = asRecord(root.fighters);
    if (rawFighters !== null) {
      for (const [key, val] of Object.entries(rawFighters)) {
        const fRec = asRecord(val);
        if (fRec === null) continue;
        const fFaceRaw = asStr(fRec["facing"] ?? fRec["canonical_facing"], this.canonicalFacing).trim().toLowerCase();
        const fFace: "left" | "right" = fFaceRaw === "left" ? "left" : "right";
        const perStyle: Partial<Record<FighterStyleName, NormalizedFighterEntry>> = {};
        for (const sName of ["painted", "chibi"] as const) {
          const entryRec = asRecord(fRec[sName]);
          if (entryRec !== null && Object.keys(entryRec).length > 0) {
            perStyle[sName] = normalizeFighterEntry(entryRec, fFace);
          }
        }
        if (perStyle.painted !== undefined || perStyle.chibi !== undefined) {
          this.fighters.set(key.trim().toLowerCase(), perStyle);
        }
      }
    }

    const rawBosses = asRecord(root.bosses);
    if (rawBosses !== null) {
      for (const [key, val] of Object.entries(rawBosses)) {
        const bRec = asRecord(val);
        if (bRec !== null && Object.keys(bRec).length > 0) {
          this.bosses.set(key.trim().toLowerCase(), normalizeBossEntry(bRec));
        }
      }
    }

    const rawPresets = asRecord(root.player_presets);
    if (rawPresets !== null) {
      for (const [k, v] of Object.entries(rawPresets)) {
        if (typeof v === "string" && v.trim().length > 0) {
          this.playerPresets.set(k.trim().toLowerCase(), v.trim().toLowerCase());
        } else {
          const pRec = asRecord(v);
          const fk = pRec !== null ? asStr(pRec["fighter_key"]).trim().toLowerCase() : "";
          if (fk.length > 0) this.playerPresets.set(k.trim().toLowerCase(), fk);
        }
      }
    }

    const defPreset = asStr(root.default_player_preset, "tong_mon_m").trim().toLowerCase();
    if (defPreset.length > 0) this.defaultPlayerPreset = defPreset;
    this.loaded = true;
    return true;
  }

  /** Style-strict check: returns true ONLY when `key` has art in `style` (never mixes painted & chibi). */
  hasFighter(key: string, style: FighterStyleName = "painted"): boolean {
    const clean = stripKeyPrefixes(key);
    if (clean.length === 0) return false;
    return this.fighters.get(clean)?.[style] !== undefined;
  }

  /** Returns the style-specific normalized fighter entry, or `null` when absent in `style`. */
  getFighterEntry(key: string, style: FighterStyleName = "painted"): NormalizedFighterEntry | null {
    const clean = stripKeyPrefixes(key);
    if (clean.length === 0) return null;
    return this.fighters.get(clean)?.[style] ?? null;
  }

  getDesignHeight(style: FighterStyleName): number {
    return this.designHeights.get(style) ?? DEFAULT_DESIGN_HEIGHTS[style];
  }

  hasBoss(bossKey: string): boolean {
    const clean = stripKeyPrefixes(bossKey);
    return clean.length > 0 && this.bosses.has(clean);
  }

  getBossEntry(bossKey: string): NormalizedBossEntry | null {
    const clean = stripKeyPrefixes(bossKey);
    if (clean.length === 0) return null;
    return this.bosses.get(clean) ?? null;
  }

  /** Resolves an ordered list of raw candidate keys against the 15 tribulation + 16 beast manifest entries. */
  resolveBossKey(
    candidates: readonly (string | null | undefined)[],
    options?: ResolveBossKeyOptions,
  ): string | null {
    const optBossId = stripKeyPrefixes(options?.bossId ?? "");
    const isTribContext =
      options?.isTribulation === true ||
      optBossId.startsWith("tk_") ||
      candidates.some((raw) => raw !== null && raw !== undefined && stripKeyPrefixes(raw).startsWith("tk_"));
    for (const raw of candidates) {
      if (raw === null || raw === undefined) continue;
      const clean = stripKeyPrefixes(raw);
      if (clean.length === 0) continue;
      if (this.bosses.has(clean)) return clean;
      const ascMapped = TRIBULATION_ASC_ALIAS[clean];
      if (ascMapped !== undefined && this.bosses.has(ascMapped)) return ascMapped;
      if (isTribContext) continue;
      const famDirect = `family_${clean}`;
      if (this.bosses.has(famDirect)) return famDirect;
      const tokenSet = tokenizeSlug(clean);
      for (const [keywords, famKey] of BEAST_FAMILY_KEYWORDS) {
        if (keywords.some((kw) => tokenSet.has(kw)) && this.bosses.has(famKey)) {
          return famKey;
        }
      }
    }
    return null;
  }

  /** Resolves a D7 player birth preset key (`tan_tu_m`..`gia_toc_f`) to its manifest fighter key. */
  getPlayerPresetFighterKey(presetKey: string | null | undefined): string | null {
    const raw = (presetKey ?? "").trim().toLowerCase();
    if (raw.length > 0) {
      const mapped = this.playerPresets.get(raw);
      if (mapped !== undefined) return mapped;
      if (this.fighters.has(raw)) return raw;
    }
    return this.playerPresets.get(this.defaultPlayerPreset) ?? null;
  }

  /** Resolves a D7 player preset into a style-strict living fighter entry (or `null` when absent in `style`). */
  resolvePlayerPreset(
    presetKey: string | null | undefined,
    style: FighterStyleName = "painted",
  ): NormalizedFighterEntry | null {
    const raw = (presetKey ?? "").trim().toLowerCase();
    if (raw.length > 0) {
      const mapped = this.playerPresets.get(raw);
      if (mapped !== undefined) {
        return this.getFighterEntry(mapped, style);
      }
      const clean = stripKeyPrefixes(raw);
      if (clean.length > 0 && this.fighters.has(clean)) {
        return this.getFighterEntry(clean, style);
      }
    }
    const defMapped = this.playerPresets.get(this.defaultPlayerPreset);
    if (defMapped !== undefined) {
      const defEntry = this.getFighterEntry(defMapped, style);
      if (defEntry !== null) return defEntry;
    }
    return this.getFighterEntry("player_default", style);
  }

  getPlayerPresets(): Readonly<Record<string, string>> {
    const out: Record<string, string> = {};
    for (const [k, v] of this.playerPresets.entries()) out[k] = v;
    return out;
  }

  getDefaultPlayerPreset(): string {
    return this.defaultPlayerPreset;
  }

  listFighterKeys(style: FighterStyleName): string[] {
    const out: string[] = [];
    for (const [k, rec] of this.fighters.entries()) {
      if (rec[style] !== undefined) out.push(k);
    }
    return out;
  }

  /** Share of the painted roster drawn in `style`; a partly drawn style is a preview and should be labelled so. */
  getStyleCoverage(style: FighterStyleName): { readonly covered: number; readonly total: number; readonly isPreview: boolean } {
    const covered = this.listFighterKeys(style).length;
    const total = this.fighters.size;
    return { covered, total, isPreview: covered < total };
  }

  listBossKeys(kind?: "tribulation" | "beast"): string[] {
    const out: string[] = [];
    for (const [k, rec] of this.bosses.entries()) {
      if (kind === undefined || rec.kind === kind) out.push(k);
    }
    return out;
  }

  private clear(): void {
    this.loaded = false;
    this.canonicalFacing = "right";
    this.designHeights.set("painted", DEFAULT_DESIGN_HEIGHTS.painted);
    this.designHeights.set("chibi", DEFAULT_DESIGN_HEIGHTS.chibi);
    this.fighters.clear();
    this.bosses.clear();
    this.playerPresets.clear();
    this.defaultPlayerPreset = "tong_mon_m";
  }
}

let sharedRegistryPromise: Promise<FighterRegistry> | null = null;

/** Lazily fetches and caches the CPU-only `fighters.json` manifest once per session. */
export function getSharedFighterRegistry(): Promise<FighterRegistry> {
  if (sharedRegistryPromise !== null) return sharedRegistryPromise;
  const reg = new FighterRegistry();
  sharedRegistryPromise = reg.loadFromUrl(DEFAULT_FIGHTERS_MANIFEST_URL).then((ok) => {
    if (!ok) {
      // Allow retry if transient failure before manifest became reachable.
      sharedRegistryPromise = null;
    }
    return reg;
  });
  return sharedRegistryPromise;
}

/** Resets the module-level JSON cache (for unit tests). */
export function clearSharedFighterRegistryCache(): void {
  sharedRegistryPromise = null;
}
