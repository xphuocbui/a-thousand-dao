/**
 * Shared Song-Ming mineral-pigment element ramps, Okabe-Ito colorblind remaps,
 * 5 body-status tints, 10 canonical ward visual profiles, and 5 cultivation realm
 * tier resolvers for Living Fighters.
 *
 * Pure stateless helper (zero singletons, zero Three.js allocations).
 */

import type { Rgb } from "../palette.js";

export type CanonicalElement =
  | "kim"
  | "moc"
  | "thuy"
  | "hoa"
  | "tho"
  | "bang"
  | "loi"
  | "phong"
  | "quang"
  | "am"
  | "hon_don"
  | "huyet"
  | "phys";

export type WardLookKey =
  | "brass_bell"
  | "jade_lotus"
  | "obsidian"
  | "earth"
  | "flame"
  | "talisman"
  | "hex_cloud"
  | "sword"
  | "frost_aegis"
  | "porcelain";

export type RealmTier = 0 | 1 | 2 | 3 | 4;

export interface ElementRamp {
  readonly dark: Rgb;
  readonly mid: Rgb;
  readonly bright: Rgb;
  readonly rise: number;
  readonly moteMode: 0 | 1 | 2;
}

export interface StatusColors {
  readonly burn: Rgb;
  readonly frost: Rgb;
  readonly poison: Rgb;
  readonly bound: Rgb;
  readonly soul: Rgb;
}

export interface WardProfile {
  readonly canonicalKey: WardLookKey;
  readonly styleId: number;
  readonly tint: Rgb;
  readonly accent: Rgb;
  readonly shardDark: Rgb;
  readonly shardLight: Rgb;
  readonly gravity: number;
}

function hex(code: string): Rgb {
  const clean = code.replace(/^#/, "");
  const n = Number.parseInt(clean, 16);
  return [((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255];
}

export const ALL_CANONICAL_ELEMENTS: readonly CanonicalElement[] = [
  "kim",
  "moc",
  "thuy",
  "hoa",
  "tho",
  "bang",
  "loi",
  "phong",
  "quang",
  "am",
  "hon_don",
  "huyet",
  "phys",
];

const ELEMENT_ALIASES: Readonly<Record<string, CanonicalElement>> = {
  kim: "kim",
  metal: "kim",
  moc: "moc",
  "mộc": "moc",
  wood: "moc",
  thuy: "thuy",
  "thủy": "thuy",
  water: "thuy",
  hoa: "hoa",
  "hỏa": "hoa",
  fire: "hoa",
  tho: "tho",
  "thổ": "tho",
  earth: "tho",
  bang: "bang",
  "băng": "bang",
  ice: "bang",
  cold: "bang",
  loi: "loi",
  "lôi": "loi",
  lightning: "loi",
  thunder: "loi",
  phong: "phong",
  wind: "phong",
  quang: "quang",
  duong: "quang",
  "dương": "quang",
  light: "quang",
  am: "am",
  "âm": "am",
  dark: "am",
  darkness: "am",
  soul: "am",
  hon_don: "hon_don",
  "hỗn độn": "hon_don",
  chaos: "hon_don",
  huyet: "huyet",
  "huyết": "huyet",
  blood: "huyet",
  phys: "phys",
  physical: "phys",
  force: "phys",
  neutral: "phys",
};

const ELEMENT_RAMPS_NORMAL: Readonly<Record<CanonicalElement, ElementRamp>> = {
  kim: { dark: hex("#5C5444"), mid: hex("#DFD5BE"), bright: hex("#FFF8E8"), rise: 0.4, moteMode: 2 },
  moc: { dark: hex("#1D4735"), mid: hex("#5B9678"), bright: hex("#C2EED6"), rise: 0.3, moteMode: 2 },
  thuy: { dark: hex("#183459"), mid: hex("#4F75A8"), bright: hex("#BEE0FF"), rise: -0.8, moteMode: 1 },
  hoa: { dark: hex("#6B140C"), mid: hex("#DF562E"), bright: hex("#FFE08C"), rise: 1.0, moteMode: 0 },
  tho: { dark: hex("#4F361A"), mid: hex("#B98B52"), bright: hex("#F0D9B0"), rise: -0.3, moteMode: 2 },
  bang: { dark: hex("#15325C"), mid: hex("#6FAED0"), bright: hex("#E8FAFF"), rise: -1.0, moteMode: 1 },
  loi: { dark: hex("#38215E"), mid: hex("#9B7EC4"), bright: hex("#EDE3FF"), rise: 0.9, moteMode: 0 },
  phong: { dark: hex("#214F42"), mid: hex("#88C4AE"), bright: hex("#DEF7EC"), rise: 0.6, moteMode: 2 },
  quang: { dark: hex("#6E541E"), mid: hex("#E4CA86"), bright: hex("#FFFCE6"), rise: 0.8, moteMode: 0 },
  am: { dark: hex("#241536"), mid: hex("#7C5899"), bright: hex("#D5C4F2"), rise: -0.7, moteMode: 1 },
  hon_don: { dark: hex("#40183A"), mid: hex("#A6528C"), bright: hex("#F2C2E4"), rise: 0.0, moteMode: 2 },
  huyet: { dark: hex("#4E0B10"), mid: hex("#B83234"), bright: hex("#F4A49C"), rise: 0.8, moteMode: 0 },
  phys: { dark: hex("#544A3C"), mid: hex("#D2C5AC"), bright: hex("#FAF2E4"), rise: 0.2, moteMode: 2 },
};

const ELEMENT_RAMPS_CB: Readonly<Record<CanonicalElement, ElementRamp>> = {
  kim: { dark: hex("#646464"), mid: hex("#FFFFFF"), bright: hex("#FFFFFF"), rise: 0.4, moteMode: 2 },
  moc: { dark: hex("#004D61"), mid: hex("#00B4D8"), bright: hex("#B8F2FF"), rise: 0.3, moteMode: 2 },
  thuy: { dark: hex("#142D70"), mid: hex("#3B6EF5"), bright: hex("#B8D2FF"), rise: -0.8, moteMode: 1 },
  hoa: { dark: hex("#6E4200"), mid: hex("#E69F00"), bright: hex("#FFF0B0"), rise: 1.0, moteMode: 0 },
  tho: { dark: hex("#5E441A"), mid: hex("#D4A359"), bright: hex("#F7E6C4"), rise: -0.3, moteMode: 2 },
  bang: { dark: hex("#1D5270"), mid: hex("#88CCEE"), bright: hex("#EBF9FF"), rise: -1.0, moteMode: 1 },
  loi: { dark: hex("#6E650C"), mid: hex("#F0E442"), bright: hex("#FFFCD1"), rise: 0.9, moteMode: 0 },
  phong: { dark: hex("#245978"), mid: hex("#56B4E9"), bright: hex("#D8F2FF"), rise: 0.6, moteMode: 2 },
  quang: { dark: hex("#706424"), mid: hex("#FFF0A6"), bright: hex("#FFFFFF"), rise: 0.8, moteMode: 0 },
  am: { dark: hex("#461844"), mid: hex("#AA4499"), bright: hex("#F0B8E8"), rise: -0.7, moteMode: 1 },
  hon_don: { dark: hex("#592230"), mid: hex("#CC6677"), bright: hex("#FFD6DE"), rise: 0.0, moteMode: 2 },
  huyet: { dark: hex("#662900"), mid: hex("#D55E00"), bright: hex("#FFD0A8"), rise: 0.8, moteMode: 0 },
  phys: { dark: hex("#5E5444"), mid: hex("#F2E6D0"), bright: hex("#FFFBF2"), rise: 0.2, moteMode: 2 },
};

export const WARD_CANONICAL_LOOKS: readonly WardLookKey[] = [
  "brass_bell",
  "jade_lotus",
  "obsidian",
  "earth",
  "flame",
  "talisman",
  "hex_cloud",
  "sword",
  "frost_aegis",
  "porcelain",
];

const WARD_LOOK_ALIASES: Readonly<Record<string, WardLookKey>> = {
  brass_bell: "brass_bell",
  bell: "brass_bell",
  jade_lotus: "jade_lotus",
  lotus: "jade_lotus",
  obsidian: "obsidian",
  void: "obsidian",
  earth: "earth",
  mountain: "earth",
  flame: "flame",
  fire: "flame",
  phoenix: "flame",
  talisman: "talisman",
  vajra: "talisman",
  hex_cloud: "hex_cloud",
  sword: "sword",
  blade: "sword",
  frost_aegis: "frost_aegis",
  frost: "frost_aegis",
  ice: "frost_aegis",
  porcelain: "porcelain",
};

interface RawWardProfile {
  readonly styleId: number;
  readonly tint: Rgb;
  readonly accent: Rgb;
  readonly cbTint: Rgb;
  readonly cbAccent: Rgb;
  readonly shardDark: Rgb;
  readonly shardLight: Rgb;
  readonly gravity: number;
}

const WARD_PROFILES: Readonly<Record<WardLookKey, RawWardProfile>> = {
  brass_bell: {
    styleId: 0,
    tint: hex("#F0AD42"),
    accent: hex("#FFE8B0"),
    cbTint: hex("#E69F00"),
    cbAccent: hex("#FFF3C4"),
    shardDark: [0.42, 0.20, 0.03],
    shardLight: [1.0, 0.84, 0.46],
    gravity: 740,
  },
  jade_lotus: {
    styleId: 1,
    tint: hex("#5AA682"),
    accent: hex("#CCF5DF"),
    cbTint: hex("#00B4D8"),
    cbAccent: hex("#CCF6FF"),
    shardDark: [0.14, 0.36, 0.26],
    shardLight: [0.76, 0.96, 0.86],
    gravity: 460,
  },
  obsidian: {
    styleId: 2,
    tint: hex("#6B528C"),
    accent: hex("#D6C4F0"),
    cbTint: hex("#AA4499"),
    cbAccent: hex("#F2C4EC"),
    shardDark: [0.14, 0.10, 0.22],
    shardLight: [0.76, 0.66, 0.92],
    gravity: 780,
  },
  earth: {
    styleId: 3,
    tint: hex("#B98B52"),
    accent: hex("#F0DCB8"),
    cbTint: hex("#D4A359"),
    cbAccent: hex("#FAEBC8"),
    shardDark: [0.32, 0.22, 0.10],
    shardLight: [0.86, 0.72, 0.48],
    gravity: 860,
  },
  flame: {
    styleId: 4,
    tint: hex("#DF562E"),
    accent: hex("#FFE094"),
    cbTint: hex("#D55E00"),
    cbAccent: hex("#FFDA9C"),
    shardDark: [0.46, 0.12, 0.04],
    shardLight: [1.0, 0.82, 0.42],
    gravity: 320,
  },
  talisman: {
    styleId: 5,
    tint: hex("#D6A84E"),
    accent: hex("#FFF2C2"),
    cbTint: hex("#F0E442"),
    cbAccent: hex("#FFFCD4"),
    shardDark: [0.42, 0.30, 0.08],
    shardLight: [0.98, 0.92, 0.66],
    gravity: 360,
  },
  hex_cloud: {
    styleId: 6,
    tint: hex("#70A8C4"),
    accent: hex("#D8F2FF"),
    cbTint: hex("#56B4E9"),
    cbAccent: hex("#DCF4FF"),
    shardDark: [0.16, 0.30, 0.44],
    shardLight: [0.78, 0.92, 1.0],
    gravity: 480,
  },
  sword: {
    styleId: 7,
    tint: hex("#D4CDB8"),
    accent: hex("#FFFBF0"),
    cbTint: hex("#FFFFFF"),
    cbAccent: hex("#FFFFFF"),
    shardDark: [0.38, 0.36, 0.32],
    shardLight: [0.98, 0.96, 0.92],
    gravity: 680,
  },
  frost_aegis: {
    styleId: 8,
    tint: hex("#7EC2DE"),
    accent: hex("#ECFBFF"),
    cbTint: hex("#88CCEE"),
    cbAccent: hex("#F0FBFF"),
    shardDark: [0.10, 0.30, 0.56],
    shardLight: [0.84, 0.96, 1.0],
    gravity: 700,
  },
  porcelain: {
    styleId: 9,
    tint: hex("#9EC2BE"),
    accent: hex("#F0FAF8"),
    cbTint: hex("#56B4E9"),
    cbAccent: hex("#E8F8FF"),
    shardDark: [0.28, 0.40, 0.40],
    shardLight: [0.92, 0.98, 0.98],
    gravity: 640,
  },
};

const REALM_KEYS: Readonly<Record<string, RealmTier>> = {
  luyen_khi: 0,
  "luyện khí": 0,
  "qi condensation": 0,
  truc_co: 1,
  "trúc cơ": 1,
  foundation: 1,
  "foundation establishment": 1,
  ket_dan: 2,
  "kết đan": 2,
  kim_dan: 2,
  "kim đan": 2,
  "core formation": 2,
  "golden core": 2,
  nguyen_anh: 3,
  "nguyên anh": 3,
  "nascent soul": 3,
  hoa_than: 4,
  "hóa thần": 4,
  "deity transformation": 4,
  thien_kiep: 4,
  "thiên kiếp": 4,
};

const STATUS_NORMAL: StatusColors = {
  burn: hex("#E85D2A"),
  frost: hex("#8ED2F0"),
  poison: hex("#249E57"),
  bound: hex("#3D2E57"),
  soul: hex("#B8ADF5"),
};

const STATUS_CB: StatusColors = {
  burn: hex("#E69F00"),
  frost: hex("#88CCEE"),
  poison: hex("#00B4D8"),
  bound: hex("#4E3C70"),
  soul: hex("#CC79A7"),
};

/** Normalizes any element name/alias into one of the 12 canonical elements or `"phys"`. */
export function normalizeLivingElement(raw: string | null | undefined): CanonicalElement {
  const key = (raw ?? "").trim().toLowerCase();
  if (key.length === 0) return "phys";
  const direct = ELEMENT_ALIASES[key];
  if (direct !== undefined) return direct;
  for (const [alias, canon] of Object.entries(ELEMENT_ALIASES)) {
    if (key.startsWith(alias)) return canon;
  }
  return "phys";
}

/** Returns the 3-stop element ramp + motion metadata, applying Okabe-Ito CB remap when `colorblind` is true. */
export function getLivingElementRamp(element: string, colorblind = false): ElementRamp {
  const norm = normalizeLivingElement(element);
  return colorblind ? ELEMENT_RAMPS_CB[norm] : ELEMENT_RAMPS_NORMAL[norm];
}

/** Returns the mid-tone signature RGB for `element`. */
export function getLivingElementColor(element: string, colorblind = false): Rgb {
  return getLivingElementRamp(element, colorblind).mid;
}

/** Returns RGB tints for the 5 on-body status overlays. */
export function getLivingStatusColors(colorblind = false): StatusColors {
  return colorblind ? STATUS_CB : STATUS_NORMAL;
}

/** Returns all 10 canonical ward look keys. */
export function getSupportedWardLooks(): readonly WardLookKey[] {
  return WARD_CANONICAL_LOOKS;
}

/** Normalizes any ward look or alias into one of the 10 canonical ward look keys. */
export function normalizeWardLook(raw: string | null | undefined): WardLookKey {
  const key = (raw ?? "").trim().toLowerCase();
  return WARD_LOOK_ALIASES[key] ?? "porcelain";
}

/** Resolves the shader style ID, tint/accent RGBs, and shatter shard palette for a ward look. */
export function getWardProfile(lookKey: string, colorblind = false): WardProfile {
  const canon = normalizeWardLook(lookKey);
  const raw = WARD_PROFILES[canon];
  return {
    canonicalKey: canon,
    styleId: raw.styleId,
    tint: colorblind ? raw.cbTint : raw.tint,
    accent: colorblind ? raw.cbAccent : raw.accent,
    shardDark: raw.shardDark,
    shardLight: raw.shardLight,
    gravity: raw.gravity,
  };
}

/** Maps a realm index, ID, or Vietnamese/English label into clamped tier `0..4`. */
export function resolveRealmTier(realm: number | string | null | undefined): RealmTier {
  if (typeof realm === "number" && Number.isFinite(realm)) {
    const clamped = Math.min(4, Math.max(0, Math.trunc(realm)));
    return clamped as RealmTier;
  }
  const text = String(realm ?? "").trim().toLowerCase();
  const direct = REALM_KEYS[text];
  if (direct !== undefined) return direct;
  for (const [k, tier] of Object.entries(REALM_KEYS)) {
    if (text.includes(k)) return tier;
  }
  return 0;
}

/** Parses up to 3 unique normalized root elements from an array or delimited string. */
export function parseRootElements(
  roots: readonly string[] | string | null | undefined,
): CanonicalElement[] {
  const parts: string[] = [];
  if (Array.isArray(roots)) {
    for (const item of roots) {
      if (typeof item === "string" && item.trim().length > 0) parts.push(item);
    }
  } else if (typeof roots === "string" && roots.trim().length > 0) {
    const unified = roots.replace(/[·/|+]/g, ",");
    for (const piece of unified.split(",")) {
      const trimmed = piece.trim();
      if (trimmed.length > 0) parts.push(trimmed);
    }
  }
  const out: CanonicalElement[] = [];
  for (const raw of parts) {
    const norm = normalizeLivingElement(raw);
    if (!out.includes(norm)) out.push(norm);
    if (out.length >= 3) break;
  }
  if (out.length === 0) out.push("phys");
  return out;
}

/** Linear RGB mix helper (`0..1`). */
export function lerpRgb(a: Rgb, b: Rgb, t: number): Rgb {
  const k = Math.min(1, Math.max(0, t));
  return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k];
}
