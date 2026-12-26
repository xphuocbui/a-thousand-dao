/**
 * Pure pagination, row-pruning, and diacritic-folded watched-search helpers
 * extracted from `character_finder/route.tsx` (`RC608-P1-39`).
 */

import { fold } from "../../../l10n/text_norm.js";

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
