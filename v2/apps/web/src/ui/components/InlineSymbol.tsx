/**
 * Inline painted symbol renderer, micro-glyph presets & standardized Spirit Stone chip
 * (`W21-03-04`, `W21-03-05`, `W21-03-06`).
 *
 * Ports v1 `UiSymbols` (`src/ui/theme/ui_symbols.gd` + `assets/data/ui_symbols.json`) to
 * React with all 80 verified `assets/icons/symbols/*.png` assets, colourblind variants,
 * entity-link icon lookup, `>= 14px` crisp downscale floor, `decoding="sync"`, and zero
 * raw `#hex` / `rgb()` / Unicode glyph leaks.
 */

import type { CSSProperties } from "react";
import {
  isElementColorblindFallback,
  resolveBeastIcon,
  resolveBuildingIcon,
  resolveElementIcon,
  resolveItemIcon,
  resolveTieIcon,
  useDocumentColorblind,
} from "./asset_resolvers.js";

/** Painted micro-glyph presets replacing raw Unicode (`☆`, `✓`, `○`, `▲`, `▼`, `●`, `✦`). */
export type MicroGlyphPreset =
  | "star_on"
  | "star_off"
  | "check_done"
  | "check_pending"
  | "cross_no"
  | "trend_up"
  | "trend_down"
  | "bullet_seal"
  | "spark_gem"
  | "warning"
  | "lock";

const REALM_IDS: readonly string[] = [
  "realm_luyen_khi",
  "realm_truc_co",
  "realm_ket_dan",
  "realm_nguyen_anh",
  "realm_hoa_than",
];

function buildDirMap(dir: string, stems: readonly string[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (const s of stems) {
    out[s] = `${dir}/${s}.png`;
  }
  return out;
}

const SYM_DIR_STEMS: readonly string[] = [
  "dmg_physical", "dmg_force", "dmg_soul",
  "elem_kim", "elem_moc", "elem_thuy", "elem_hoa", "elem_tho", "elem_bang",
  "elem_loi", "elem_phong", "elem_quang", "elem_am", "elem_hon_don", "elem_huyet", "elem_hu_khong",
  "realm_luyen_khi", "realm_truc_co", "realm_ket_dan", "realm_nguyen_anh", "realm_hoa_than",
  "sym_hp", "sym_qi", "sym_than_thuc", "sym_atk", "sym_def", "sym_speed", "sym_crit",
  "sym_penetration", "sym_dodge", "sym_regen", "sym_ward", "sym_dao_mark", "sym_mastery",
  "sym_bottleneck", "sym_breakthrough", "sym_tribulation", "sym_karma", "sym_dan_doc",
  "sym_heart_demon", "sym_formation", "sym_alchemy", "sym_forge", "sym_talisman",
  "sym_beast", "sym_insect", "sym_quest", "sym_chronicle", "sym_event", "sym_odds",
  "sym_cost", "sym_reward", "sym_time", "sym_travel", "sym_reputation", "sym_sect_rank",
  "sym_scroll", "sym_herb", "sym_pill", "sym_artifact", "sym_rarity_star", "sym_rarity_gem",
  "sym_positive_up", "sym_negative_down", "sym_warning", "sym_check_ok", "sym_cross_no",
];

const UI_DIR_STEMS: readonly string[] = [
  "tp_can_cot", "tp_dao_tam", "tp_khi_van", "tp_mi_luc", "tp_ngo_tinh", "tp_than_hon",
  "tie_kin", "tie_master", "tie_disciple", "tie_ket_nghia", "tie_dao_lu", "tie_companion",
  "tie_friend", "tie_rival", "tie_debt", "tie_enmity", "tie_feud",
  "prov_access", "prov_dev", "prov_pop", "sect_founded", "sect_members",
  "bubble_abode", "bubble_explore", "bubble_market", "bubble_people", "bubble_sect", "bubble_work",
  "win_abode", "win_beasts", "win_character", "win_codex", "win_dao_do", "win_economy",
  "win_inventory", "win_news", "win_places", "win_provinces", "win_quests", "win_rankings",
  "win_relationships", "win_sect", "win_wiki", "achievement_earned",
  "status_shield", "status_warn", "zoom_fit", "badge_lock_brass", "badge_star_dao",
  "badge_combat_jian", "badge_watch_star", "badge_watch_star_double", "badge_biography_scroll",
  "badge_search_lens", "badge_war_banner", "badge_world_legends", "badge_cat_duel",
  "badge_cat_death", "badge_cat_relic", "badge_cat_realm", "badge_cat_bond", "badge_cat_era",
  "badge_cat_travel", "badge_cat_tribulation", "badge_verdict_yes", "badge_verdict_no",
  "seal_thien_dao", "seal_sandbox", "seal_way_glimpsed", "seal_way_keystoned", "seal_way_mastered",
  "medal_rank_1_gold", "medal_rank_2_silver", "medal_rank_3_bronze",
];

const HUD_DIR_STEMS: readonly string[] = [
  "season_spring", "season_summer", "season_autumn", "season_winter",
];

const SYMBOL_ALIASES: Readonly<Record<string, string>> = {
  lt: "/assets/icons/hud/res_linh_thach.png",
  stones: "/assets/icons/hud/res_linh_thach.png",
  linh_thach: "/assets/icons/hud/res_linh_thach.png",
  cult: "/assets/icons/hud/res_cultivation.png",
  tu_vi: "/assets/icons/hud/res_cultivation.png",
  cultivation: "/assets/icons/hud/res_cultivation.png",
  life: "/assets/icons/hud/res_lifespan.png",
  lifespan: "/assets/icons/hud/res_lifespan.png",
  tho_nguyen: "/assets/icons/hud/res_lifespan.png",
  rating: "/assets/icons/hud/res_rating.png",
  power: "/assets/icons/hud/res_rating.png",
  combat_rating: "/assets/icons/hud/res_rating.png",
  renown: "/assets/icons/hud/res_renown.png",
  danh_vong: "/assets/icons/hud/res_renown.png",
  sect: "/assets/icons/hud/res_sect.png",
  sect_contrib: "/assets/icons/hud/res_sect.png",
  cong_hien: "/assets/icons/hud/res_sect.png",
  can_cot: "/assets/icons/ui/tp_can_cot.png",
  dao_tam: "/assets/icons/ui/tp_dao_tam.png",
  khi_van: "/assets/icons/ui/tp_khi_van.png",
  mi_luc: "/assets/icons/ui/tp_mi_luc.png",
  ngo_tinh: "/assets/icons/ui/tp_ngo_tinh.png",
  than_hon: "/assets/icons/ui/tp_than_hon.png",
  status_combat: "/assets/icons/ui/badge_combat_jian.png",
  status_lock: "/assets/icons/ui/badge_lock_brass.png",
  status_star: "/assets/icons/ui/badge_star_dao.png",
  realm_0: "/assets/icons/symbols/realm_luyen_khi.png",
  realm_1: "/assets/icons/symbols/realm_truc_co.png",
  realm_2: "/assets/icons/symbols/realm_ket_dan.png",
  realm_3: "/assets/icons/symbols/realm_nguyen_anh.png",
  realm_4: "/assets/icons/symbols/realm_hoa_than.png",
  // Micro-glyph presets replacing raw Unicode (`☆ ✓ ○ ▲ ▼ ● ✦`)
  star_on: "/assets/icons/ui/badge_watch_star.png",
  star_off: "/assets/icons/ui/badge_watch_star.png",
  check_done: "/assets/icons/symbols/sym_check_ok.png",
  check_pending: "/assets/icons/ui/seal_way_glimpsed.png",
  trend_up: "/assets/icons/symbols/sym_positive_up.png",
  trend_down: "/assets/icons/symbols/sym_negative_down.png",
  bullet_seal: "/assets/icons/symbols/sym_dao_mark.png",
  spark_gem: "/assets/icons/symbols/sym_rarity_gem.png",
  lock: "/assets/icons/ui/badge_lock_brass.png",
};

const SYMBOL_PATHS: Readonly<Record<string, string>> = (() => {
  const merged: Record<string, string> = {
    ...buildDirMap("/assets/icons/symbols", SYM_DIR_STEMS),
    ...buildDirMap("/assets/icons/ui", UI_DIR_STEMS),
    ...buildDirMap("/assets/icons/hud", HUD_DIR_STEMS),
    ...SYMBOL_ALIASES,
  };
  for (const s of SYM_DIR_STEMS) {
    if (s.startsWith("sym_")) merged[s.slice(4)] = `/assets/icons/symbols/${s}.png`;
    else if (s.startsWith("elem_")) merged[s.slice(5)] = `/assets/icons/symbols/${s}.png`;
  }
  return merged;
})();

const CB_ELEMS: readonly string[] = [
  "kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "quang", "am", "hon_don",
];

const SYMBOL_CB_PATHS: Readonly<Record<string, string>> = (() => {
  const out: Record<string, string> = {
    sym_positive_up: "/assets/icons/symbols/sym_positive_up_cb.png",
    positive_up: "/assets/icons/symbols/sym_positive_up_cb.png",
    trend_up: "/assets/icons/symbols/sym_positive_up_cb.png",
    sym_negative_down: "/assets/icons/symbols/sym_negative_down_cb.png",
    negative_down: "/assets/icons/symbols/sym_negative_down_cb.png",
    trend_down: "/assets/icons/symbols/sym_negative_down_cb.png",
  };
  for (const el of CB_ELEMS) {
    const p = `/assets/icons/symbols/elem_${el}_cb.png`;
    out[`elem_${el}`] = p;
    out[el] = p;
  }
  return out;
})();

const VERIFIED_SYMBOL_URL_SET: ReadonlySet<string> = new Set([
  ...Object.values(SYMBOL_PATHS),
  ...Object.values(SYMBOL_CB_PATHS),
]);

const TERM_ICON_MAP: Readonly<Record<string, string>> = {
  linh_thach: "linh_thach", linh_khi: "sym_qi", dong_phu: "win_abode", tu_vi: "tu_vi",
  dot_pha: "sym_breakthrough", binh_canh: "sym_bottleneck", canh_gioi: "realm_truc_co",
  luyen_khi: "realm_luyen_khi", truc_co: "realm_truc_co", ket_dan: "realm_ket_dan",
  nguyen_anh: "realm_nguyen_anh", hoa_than: "realm_hoa_than", tho_nguyen: "tho_nguyen",
  mua: "sym_time", linh_can: "sym_dao_mark", sect: "win_sect", place: "win_places",
  person: "bubble_people", item: "win_inventory", trait: "status_star", quest: "sym_quest",
  abode: "win_abode", dao_do: "win_dao_do", talisman: "sym_talisman", formation: "sym_formation",
  beast: "sym_beast", insect: "sym_insect", herb: "sym_herb", pill: "sym_pill",
  artifact: "sym_artifact", province: "win_provinces", prov: "win_provinces",
  market: "bubble_market", mk: "bubble_market", tie: "win_relationships",
  term: "sym_scroll", art: "sym_formation", effect: "sym_dao_mark",
  status: "sym_dao_mark", realm: "realm_truc_co",
};

const PLACE_KIND_ICON_MAP: Readonly<Record<string, string>> = {
  sect: "win_sect", sect_seat: "win_sect", mountain: "win_sect", peak: "win_sect",
  market: "bubble_market", trade_city: "bubble_market", city: "bubble_market",
  town: "bubble_market", great_seat: "win_provinces", abode: "bubble_abode",
  cave: "bubble_abode", ruin: "bubble_explore", ruins: "bubble_explore",
  wild: "bubble_explore", wilds: "bubble_explore", secret_realm: "bubble_explore",
  dungeon: "bubble_explore", village: "win_places", settlement: "win_places",
};

/** Returns all registered canonical symbol IDs (useful for disk-existence tests). */
export function getAllRegisteredSymbolIds(): readonly string[] {
  return Object.keys(SYMBOL_PATHS);
}

function resolveRealmSymbol(slug: string): string | null {
  const numeric = Number.parseInt(slug, 10);
  if (String(numeric) === slug && numeric >= 0 && numeric < REALM_IDS.length) {
    return SYMBOL_PATHS[REALM_IDS[numeric] ?? "realm_luyen_khi"] ?? null;
  }
  const direct = SYMBOL_PATHS[`realm_${slug}`] ?? SYMBOL_PATHS[slug];
  if (direct !== undefined) return direct;
  if (slug.includes("hoa_than") || slug.includes("deity")) return SYMBOL_PATHS.realm_hoa_than ?? null;
  if (slug.includes("nguyen_anh") || slug.includes("nascent")) return SYMBOL_PATHS.realm_nguyen_anh ?? null;
  if (slug.includes("ket_dan") || slug.includes("kim_dan") || slug.includes("core")) return SYMBOL_PATHS.realm_ket_dan ?? null;
  if (slug.includes("truc_co") || slug.includes("foundation")) return SYMBOL_PATHS.realm_truc_co ?? null;
  return SYMBOL_PATHS.realm_luyen_khi ?? null;
}

/**
 * Resolves a static symbol ID, `MicroGlyphPreset`, dynamic prefixed key
 * (`elem:hoa`, `realm:2`, `item:...`, `building:...`, `tie:...`, `sym:...`, `win:...`),
 * or verified `/assets/icons/...` path to a guaranteed-on-disk URL, or `null` when unknown.
 */
export function resolveSymbolIcon(
  id: string | null | undefined,
  colorblind = false,
): string | null {
  if (id === null || id === undefined) return null;
  const trimmed = id.trim();
  if (trimmed.length === 0) return null;

  if (trimmed.startsWith("res://assets/") || trimmed.startsWith("/assets/")) {
    const normalized = trimmed.startsWith("res://assets/")
      ? `/assets/${trimmed.slice("res://assets/".length)}`
      : trimmed;
    return VERIFIED_SYMBOL_URL_SET.has(normalized) ? normalized : null;
  }

  const key = trimmed.toLowerCase();
  if (colorblind && SYMBOL_CB_PATHS[key] !== undefined) return SYMBOL_CB_PATHS[key]!;
  if (SYMBOL_PATHS[key] !== undefined) return SYMBOL_PATHS[key]!;

  const colonIdx = key.indexOf(":");
  if (colonIdx > 0) {
    const prefix = key.slice(0, colonIdx);
    const rawSlug = key.slice(colonIdx + 1).trim();
    if (rawSlug.length === 0) return null;
    const slug = rawSlug.replace(/-/g, "_");
    switch (prefix) {
      case "elem":
        return resolveElementIcon(slug, colorblind);
      case "realm":
        return resolveRealmSymbol(slug);
      case "item":
      case "good":
      case "trade_good":
        return resolveItemIcon(rawSlug);
      case "building":
      case "gp":
        return resolveBuildingIcon(slug);
      case "tie":
        return resolveTieIcon(slug);
      case "beast":
        return resolveBeastIcon(slug);
      case "place_kind":
        return SYMBOL_PATHS[PLACE_KIND_ICON_MAP[slug] ?? "win_places"] ?? null;
      case "win":
        return SYMBOL_PATHS[`win_${slug}`] ?? SYMBOL_PATHS[slug] ?? null;
      case "sym":
        return resolveSymbolIcon(`sym_${slug}`, colorblind) ?? resolveSymbolIcon(slug, colorblind);
      default:
        return null;
    }
  }

  if (key.startsWith("sym_")) {
    const bare = key.slice(4);
    if (colorblind && SYMBOL_CB_PATHS[bare] !== undefined) return SYMBOL_CB_PATHS[bare]!;
    if (SYMBOL_PATHS[bare] !== undefined) return SYMBOL_PATHS[bare]!;
  }
  return null;
}

/**
 * Resolves a `14px` painted inline icon URL for a tooltip/prose entity key
 * (`sect:*`, `person:*`, `prov:*`, `place:*`, `item:*`, `art:*`, `effect:*`, `realm:*`,
 * bare `p12`/`s4`/`v7`/`l23` IDs, or glossary term keys), or `null` if unmapped.
 */
export function resolveEntityInlineIcon(
  entityKey: string | null | undefined,
  colorblind = false,
): string | null {
  if (entityKey === null || entityKey === undefined) return null;
  const trimmed = entityKey.trim();
  if (trimmed.length === 0) return null;
  const lower = trimmed.toLowerCase();

  const colonIdx = lower.indexOf(":");
  if (colonIdx > 0) {
    const prefix = lower.slice(0, colonIdx);
    const rest = trimmed.slice(colonIdx + 1).trim();
    const restLower = rest.toLowerCase();
    if (prefix === "sect") return SYMBOL_PATHS.win_sect ?? null;
    if (prefix === "person") return SYMBOL_PATHS.bubble_people ?? null;
    if (prefix === "prov" || prefix === "province") return SYMBOL_PATHS.win_provinces ?? null;
    if (prefix === "place") return SYMBOL_PATHS.win_places ?? null;
    if (prefix === "market" || prefix === "mk") return SYMBOL_PATHS.bubble_market ?? null;
    if (prefix === "item") {
      return restLower.length === 0 || /^i\d+$/.test(restLower)
        ? (SYMBOL_PATHS.win_inventory ?? null)
        : resolveItemIcon(rest);
    }
    if (prefix === "art") return SYMBOL_PATHS.sym_formation ?? null;
    if (prefix === "effect" || prefix === "status") return SYMBOL_PATHS.sym_dao_mark ?? null;
    if (prefix === "realm") return resolveRealmSymbol(restLower.replace(/-/g, "_"));
    if (prefix === "elem") return resolveElementIcon(restLower, colorblind);
    if (prefix === "tie") return resolveTieIcon(restLower);
    if (prefix === "term") {
      const mapped = TERM_ICON_MAP[restLower.replace(/-/g, "_")];
      return mapped !== undefined ? resolveSymbolIcon(mapped, colorblind) : (SYMBOL_PATHS.sym_scroll ?? null);
    }
    const mappedPrefix = TERM_ICON_MAP[prefix];
    if (mappedPrefix !== undefined) return resolveSymbolIcon(mappedPrefix, colorblind);
  }

  if (/^p\d+$/.test(lower)) return SYMBOL_PATHS.bubble_people ?? null;
  if (/^s\d+$/.test(lower)) return SYMBOL_PATHS.win_sect ?? null;
  if (/^v\d+$/.test(lower)) return SYMBOL_PATHS.win_provinces ?? null;
  if (/^l\d+$/.test(lower)) return SYMBOL_PATHS.win_places ?? null;
  if (/^i\d+$/.test(lower)) return SYMBOL_PATHS.win_inventory ?? null;

  const termMapped = TERM_ICON_MAP[lower.replace(/-/g, "_")];
  if (termMapped !== undefined) return resolveSymbolIcon(termMapped, colorblind);
  return resolveSymbolIcon(lower, colorblind);
}

function extractElementForCbCheck(id: string): string | null {
  const lower = id.trim().toLowerCase();
  if (lower.startsWith("elem:")) return lower.slice(5);
  if (lower.startsWith("elem_")) return lower.slice(5);
  if (lower === "hu_khong" || lower === "huyet" || lower === "void" || lower === "blood") return lower;
  return null;
}

export interface InlineSymbolProps {
  /** Canonical symbol ID, `MicroGlyphPreset`, or prefixed key (`elem:hoa`, `realm:2`, `sym_hp`). */
  readonly id: string;
  /** Square rendered size in CSS px (clamped `>= 14` so 128px art never muddies). Default: `15`. */
  readonly size?: number;
  /** Override colorblind state; defaults to live `useDocumentColorblind()`. */
  readonly colorblind?: boolean;
  /** Accessible label; when omitted renders decoratively (`alt=""`, `aria-hidden="true"`). */
  readonly label?: string;
  /** Optional inline margin-right spacing in px (default `0`). */
  readonly gapRight?: number;
  readonly className?: string;
  readonly style?: CSSProperties;
  readonly testId?: string;
}

/** Crisp inline painted symbol (`>= 14px`, `decoding="sync"`, vertical baseline optical alignment). */
export function InlineSymbol({
  id,
  size = 15,
  colorblind,
  label,
  gapRight = 0,
  className,
  style,
  testId,
}: InlineSymbolProps) {
  const docCb = useDocumentColorblind();
  const useCb = colorblind ?? docCb;
  const src = resolveSymbolIcon(id, useCb);
  if (src === null) return null;
  const px = Math.max(14, Math.round(size));
  const key = id.trim().toLowerCase();
  const cbElem = extractElementForCbCheck(key);
  const needsCbRing = cbElem !== null && isElementColorblindFallback(cbElem, useCb);

  const presetStyle: CSSProperties =
    key === "star_off"
      ? { opacity: 0.36, filter: "grayscale(0.85)" }
      : key === "check_pending"
        ? { opacity: 0.55 }
        : {};
  const cbRingStyle: CSSProperties = needsCbRing
    ? { outline: "1.5px dashed var(--ttd-focus-outer)", outlineOffset: 1, borderRadius: "50%" }
    : {};

  return (
    <img
      src={src}
      alt={label ?? ""}
      aria-hidden={label === undefined ? true : undefined}
      width={px}
      height={px}
      decoding="sync"
      className={className}
      data-testid={testId}
      data-symbol-id={key}
      data-cb-fallback={needsCbRing ? "true" : undefined}
      style={{
        display: "inline-block",
        width: px,
        height: px,
        verticalAlign: "-0.15em",
        objectFit: "contain",
        flexShrink: 0,
        marginRight: gapRight > 0 ? gapRight : undefined,
        ...presetStyle,
        ...cbRingStyle,
        ...style,
      }}
    />
  );
}

export type SpiritStoneDisplayMode = "icon" | "icon_unit" | "text_only";

export interface SpiritStoneAmountProps {
  /** Numeric Spirit Stone amount or pre-formatted string (e.g. `"+12"`). */
  readonly amount: number | string;
  /** Painted Spirit Stone icon size in px (clamped `>= 14`). Default: `15`. */
  readonly size?: number;
  /**
   * Consistent currency grammar:
   * - `"icon"` (default): `[res_linh_thach.png] 31` (never duplicates icon + `LT`).
   * - `"icon_unit"`: `[res_linh_thach.png] 31 LT` (explicit unit suffix with icon).
   * - `"text_only"`: `31 LT` (plain text without icon).
   */
  readonly mode?: SpiritStoneDisplayMode;
  /** Prefix positive numbers with `+` when true. */
  readonly signed?: boolean;
  /** Optional trailing text (e.g. `"/yr"` or `"/season"`). */
  readonly suffix?: string;
  /** Unit suffix string when `mode !== "icon"` (default `"LT"`). */
  readonly unitLabel?: string;
  readonly className?: string;
  readonly style?: CSSProperties;
  readonly testId?: string;
}

function formatStoneNumber(amount: number | string, signed: boolean): string {
  if (typeof amount === "string") return amount;
  if (!Number.isFinite(amount)) return "0";
  const rounded = Math.abs(amount - Math.round(amount)) < 1e-6
    ? Math.round(amount)
    : Math.round(amount * 10) / 10;
  const formatted = rounded.toLocaleString("en-US");
  return signed && rounded > 0 ? `+${formatted}` : formatted;
}

/** Standardized Spirit Stone currency chip replacing mixed `[icon]`, `[icon] LT`, and bare `LT` text. */
export function SpiritStoneAmount({
  amount,
  size = 15,
  mode = "icon",
  signed = false,
  suffix,
  unitLabel = "LT",
  className,
  style,
  testId,
}: SpiritStoneAmountProps) {
  const numText = formatStoneNumber(amount, signed);
  const showIcon = mode !== "text_only";
  const showUnit = mode !== "icon";

  return (
    <span
      className={className}
      data-testid={testId}
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: 4,
        whiteSpace: "nowrap",
        fontVariantNumeric: "tabular-nums",
        ...style,
      }}
    >
      {showIcon && <InlineSymbol id="linh_thach" size={size} style={{ verticalAlign: "middle" }} />}
      <span>
        {numText}
        {showUnit ? ` ${unitLabel}` : ""}
        {suffix ?? ""}
      </span>
    </span>
  );
}
