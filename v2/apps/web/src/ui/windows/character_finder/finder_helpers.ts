/**
 * Pure pagination, row-pruning, diacritic-folded search, realm stage, trait/drama
 * filtering, and column helpers for the v1-cloned Character Finder (`RC608-P1-39`, `V17`).
 */

import type { CharacterFinderRowDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import type { UiLang } from "../../components/panel_styles.js";

export type FinderSortMode = "rating" | "rising" | "age" | "memories" | "name" | "realm";
export type FinderSortDir = "asc" | "desc";
export type FinderPresetId =
  | "top_titans"
  | "rising_prodigies"
  | "in_active_drama"
  | "free_agents";

/** Returns the server-aligned default sort direction for a Character Finder sort key (`T-082`). */
export function defaultFinderSortDir(sortBy: FinderSortMode): FinderSortDir {
  return sortBy === "name" ? "asc" : "desc";
}

/**
 * Parses an incoming navigation `subject` for Character Finder (`T-082`):
 * canonical place IDs (`"l10"`, `"place:l10"`, `"location:l10"`) populate `location_filter`
 * instead of stuffing a location ID into the free-text search box.
 */
export function parseFinderSubject(rawSubject: string): {
  readonly locationFilter: string | null;
  readonly initialSearch: string;
} {
  const trimmed = rawSubject.trim();
  if (trimmed.length === 0) return { locationFilter: null, initialSearch: "" };
  const locMatch = /^(?:place:|location:|loc:)?(l\d+)$/i.exec(trimmed);
  if (locMatch !== null && locMatch[1] !== undefined) {
    return { locationFilter: locMatch[1].toLowerCase(), initialSearch: "" };
  }
  return { locationFilter: null, initialSearch: trimmed };
}

export interface FinderActiveFilterState {
  readonly foldedQuery: string;
  readonly realmFilter: number | null;
  readonly sectFilter: string;
  readonly traitFilter: string;
  readonly dramaOnly: boolean;
  readonly aliveOnly: boolean;
  readonly watchedOnly: boolean;
  readonly knownOnly: boolean;
  readonly locationFilter: string | null;
  readonly activePreset: FinderPresetId | null;
  readonly sortMode: FinderSortMode;
  readonly sortDir: FinderSortDir;
}

/** True when any Character Finder search, filter, location filter, or non-default sort is active. */
export function hasActiveFinderFilters(s: FinderActiveFilterState): boolean {
  return (
    s.foldedQuery.length > 0 ||
    s.realmFilter !== null ||
    s.sectFilter !== "all" ||
    s.traitFilter.length > 0 ||
    s.dramaOnly ||
    !s.aliveOnly ||
    s.watchedOnly ||
    s.knownOnly ||
    s.locationFilter !== null ||
    s.activePreset !== null ||
    s.sortMode !== "rating" ||
    s.sortDir !== "desc"
  );
}

/**
 * Extended finder row capturing optional v1 fields that Rust may emit in later sync passes
 * without introducing unsafe casts (`v1_vs_v2_full_ui_parity_audit.md` Lane 2 #29, #43, #44).
 */
export type ExtendedFinderRowDto = CharacterFinderRowDto & {
  readonly lifespan?: number | null;
  readonly place_name?: string | null;
  readonly active_arc_label?: string | null;
  readonly active_milestone_label?: string | null;
  readonly drama_label?: string | null;
  readonly has_drama?: boolean;
  readonly memory_count?: number;
  readonly momentum_reason?: string | null;
  readonly momentum_score?: number;
  readonly traits?: readonly string[];
  readonly trait_ids?: readonly string[];
};

export interface FinderTraitFilterSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

/** Canonical trait filter options backed by real IDs in `assets/data/traits.json`. */
export const FINDER_TRAIT_FILTERS: readonly FinderTraitFilterSpec[] = [
  { id: "", en: "Any Trait", vi: "Mọi Tính Cách", zh: "任意性格" },
  { id: "ambitious", en: "Ambitious", vi: "Dã Tâm", zh: "野心" },
  { id: "reclusive", en: "Reclusive", vi: "Ẩn Dật", zh: "隐逸" },
  { id: "vengeful", en: "Vengeful", vi: "Thù Dai", zh: "记仇" },
  { id: "just", en: "Just", vi: "Công Chính", zh: "公正" },
  { id: "greedy", en: "Greedy", vi: "Tham Lam", zh: "贪婪" },
  { id: "strategist", en: "Strategist", vi: "Binh Gia", zh: "兵家" },
  { id: "duelist", en: "Duelist", vi: "Đấu Sĩ", zh: "斗士" },
  { id: "alchemist", en: "Alchemist", vi: "Đan Sư", zh: "丹师" },
];

export const FINDER_DISPLAY_PAGE_SIZE = 50;
export const FINDER_ROW_HEIGHT = 48;

export const FINDER_COL_WIDTHS = {
  portrait: 32,
  realm: 210,
  sect: 136,
  age: 86,
  arc: 184,
  memories: 68,
  power: 72,
  actionsObs: 270,
  actionsMortal: 168,
} as const;

const REALM_CRESTS: readonly string[] = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
];

/** Resolves the verified on-disk realm crest icon URL for realm index `0..=4`. */
export function resolveFinderRealmCrest(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return REALM_CRESTS[idx] ?? REALM_CRESTS[0]!;
}

/** Returns the theme ring CSS variable for realm index `0..=4`. */
export function finderRealmRingVar(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return `var(--ttd-realm-ring-${idx})`;
}

/** Formats realm substage (`0..=3`) cleanly in EN / VI / ZH (`CF-08`). */
export function formatRealmStage(stage: number, lang: UiLang = "en"): string {
  const idx = Math.max(0, Math.min(3, Math.trunc(stage)));
  if (lang === "vi") {
    return (["Sơ Kỳ", "Trung Kỳ", "Hậu Kỳ", "Viên Mãn"] as const)[idx] ?? "Sơ Kỳ";
  }
  if (lang === "zh_CN") {
    return (["初期", "中期", "后期", "圆满"] as const)[idx] ?? "初期";
  }
  return (["Early", "Mid", "Late", "Peak"] as const)[idx] ?? "Early";
}

/** Rounds IEEE-754 float ages cleanly (`575.9373779296875` -> `576y`, `RC17-8C-04`). */
export function formatAgeRounded(age: number): string {
  if (!Number.isFinite(age)) return "0y";
  return `${Math.round(age)}y`;
}

/** Formats `age / lifespan` when lifespan is known, matching v1 `age_span_fmt`. */
export function formatAgeWithLifespan(age: number, lifespan?: number | null): string {
  const ageVal = Number.isFinite(age) ? Math.round(age) : 0;
  if (typeof lifespan === "number" && Number.isFinite(lifespan) && lifespan > 0) {
    return `${ageVal.toLocaleString("en-US")}/${Math.round(lifespan).toLocaleString("en-US")}`;
  }
  return `${ageVal}y`;
}

/** Resolves whether `[Watch]` is permitted (mirrors v1 `_can_watch()`: observer or sandbox). */
export function canWatchInFinder(observerMode: boolean, sandboxMode: boolean): boolean {
  return observerMode || sandboxMode;
}

export interface FinderDramaInfo {
  readonly label: string;
  readonly hasDrama: boolean;
  readonly isSecondary: boolean;
}

/** Extracts active arc / milestone / drama badge copy from a directory row. */
export function resolveRowDramaInfo(row: ExtendedFinderRowDto, lang: UiLang = "en"): FinderDramaInfo {
  const arc = (row.active_arc_label ?? "").trim();
  const milestone = (row.active_milestone_label ?? "").trim();
  const extra = (row.drama_label ?? "").trim();
  const hasFlag = row.has_drama === true;
  if (arc.length > 0) return { label: arc, hasDrama: true, isSecondary: false };
  if (milestone.length > 0) return { label: milestone, hasDrama: true, isSecondary: false };
  if (extra.length > 0) return { label: extra, hasDrama: true, isSecondary: true };
  if (hasFlag) {
    const fallback = lang === "vi" ? "Biến cố đang diễn ra" : lang === "zh_CN" ? "风云际会" : "Active Drama";
    return { label: fallback, hasDrama: true, isSecondary: true };
  }
  return { label: "", hasDrama: false, isSecondary: false };
}

/** Resolves the momentum subtitle matching v1 `_build_row` momentum logic. */
export function resolveRowMomentumReason(
  row: ExtendedFinderRowDto,
  sortMode: FinderSortMode,
  lang: UiLang = "en",
): string {
  const explicit = (row.momentum_reason ?? "").trim();
  if (explicit.length > 0) return explicit;
  if (sortMode !== "rising") return "";
  const drama = resolveRowDramaInfo(row, lang);
  if (drama.label.length > 0) return drama.label;
  if (row.realm_index >= 2 && row.age < 60) {
    return lang === "vi"
      ? `Thiên kiêu trẻ tuổi`
      : lang === "zh_CN"
        ? "年少高境"
        : "Young high-realm prodigy";
  }
  if (typeof row.momentum_score === "number" && Number.isFinite(row.momentum_score) && row.momentum_score > 0) {
    return lang === "vi"
      ? `Đà tiến +${Math.round(row.momentum_score)}`
      : lang === "zh_CN"
        ? `势头 +${Math.round(row.momentum_score)}`
        : `Momentum +${Math.round(row.momentum_score)}`;
  }
  return "";
}

/** Extracts safe non-negative memory count from a finder row. */
export function resolveRowMemoryCount(row: ExtendedFinderRowDto): number {
  const raw = row.memory_count;
  return typeof raw === "number" && Number.isFinite(raw) ? Math.max(0, Math.trunc(raw)) : 0;
}

/** Returns true when a row matches an active canonical trait ID filter (ignoring empty, "all", or "any"). */
export function matchesFinderTrait(row: ExtendedFinderRowDto, traitFilter: string): boolean {
  const clean = traitFilter.trim().toLowerCase();
  if (clean.length === 0 || clean === "all" || clean === "any") return true;
  const list = row.trait_ids ?? row.traits;
  if (!Array.isArray(list) || list.length === 0) return false;
  return list.some((t) => t.trim().toLowerCase() === clean);
}

/** Returns the lowest 0-based page index not yet loaded within `total` rows, or `null` if complete. */
export function findFirstUnloadedPage(
  loadedPages: ReadonlySet<number>,
  total: number,
  pageSize: number,
): number | null {
  if (total <= 0 || pageSize <= 0) return null;
  const pageCount = Math.ceil(total / pageSize);
  for (let p = 0; p < pageCount; p += 1) {
    if (!loadedPages.has(p)) return p;
  }
  return null;
}

/** Removes cached row indices past `total` (and empty page tail slots in `[pageTailStart, pageTailEnd)`). */
export function pruneFinderRows<T>(
  rows: Map<number, T>,
  total: number,
  pageTailStart?: number,
  pageTailEnd?: number,
): void {
  const hasTail = pageTailStart !== undefined && pageTailEnd !== undefined && pageTailStart < pageTailEnd;
  for (const idx of Array.from(rows.keys())) {
    if (idx >= total || (hasTail && idx >= pageTailStart && idx < pageTailEnd)) {
      rows.delete(idx);
    }
  }
}

/** Matches a folded search query against a person's name and ID using NFD diacritic folding. */
export function matchesFinderQuery(name: string, personId: string, foldedQuery: string): boolean {
  if (foldedQuery.length === 0) return true;
  return fold(`${name} ${personId}`).includes(foldedQuery);
}
