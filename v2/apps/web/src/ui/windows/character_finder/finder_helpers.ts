/**
 * Pure pagination, row-pruning, diacritic-folded search, realm stage, and column helpers
 * for the v1-cloned Character Finder (`RC608-P1-39`, `V17`).
 */

import { fold } from "../../../l10n/text_norm.js";
import type { UiLang } from "../../components/panel_styles.js";

export type FinderSortMode = "rating" | "rising" | "age" | "name";
export type FinderPresetId = "top_titans" | "rising_prodigies" | "free_agents";

export const FINDER_DISPLAY_PAGE_SIZE = 50;
export const FINDER_ROW_HEIGHT = 44;

export const FINDER_COL_WIDTHS = {
  portrait: 32,
  realm: 210,
  sect: 196,
  power: 84,
  age: 74,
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
