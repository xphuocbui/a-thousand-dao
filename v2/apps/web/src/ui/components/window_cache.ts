/**
 * Bounded LRU view & tooltip cache store extracted from `window_runtime.ts`.
 *
 * Caps both `viewCache` (`MAX_WINDOW_VIEW_CACHE_ENTRIES = 256`, `RC608-P2-16`)
 * and `tooltipCache` (`MAX_WINDOW_TOOLTIP_CACHE_ENTRIES = 256`) using Map insertion-order
 * LRU eviction, and centralizes per-kind pending subject/section state.
 */

import type { TooltipView } from "@ttd/bridge-types";
import { setBoundedWindowTooltip } from "./window_runtime_helpers.js";

/** Maximum cached `useWindowQuery` view responses retained in memory (`RC608-P2-16`). */
export const MAX_WINDOW_VIEW_CACHE_ENTRIES = 256;

const viewCache = new Map<string, unknown>();
const tooltipCache = new Map<string, TooltipView>();
const inFlightTooltips = new Map<string, Promise<TooltipView | null>>();
const subjectByKind = new Map<string, string>();
const sectionByKind = new Map<string, string>();

/** Reads a cached window query view and refreshes its LRU recency on hit. */
export function getCachedWindowView<T>(cacheKey: string): T | undefined {
  if (!viewCache.has(cacheKey)) {
    return undefined;
  }
  const value = viewCache.get(cacheKey);
  viewCache.delete(cacheKey);
  viewCache.set(cacheKey, value);
  return value as T;
}

/** Checks whether `cacheKey` is currently cached without mutating LRU order. */
export function hasCachedWindowView(cacheKey: string): boolean {
  return viewCache.has(cacheKey);
}

/** Stores a window query view with bounded LRU eviction (`MAX_WINDOW_VIEW_CACHE_ENTRIES`). */
export function setBoundedWindowView(
  cacheKey: string,
  value: unknown,
  maxEntries: number = MAX_WINDOW_VIEW_CACHE_ENTRIES,
): void {
  if (viewCache.has(cacheKey)) {
    viewCache.delete(cacheKey);
  }
  viewCache.set(cacheKey, value);
  const cap = Math.max(1, maxEntries);
  while (viewCache.size > cap) {
    const oldest = viewCache.keys().next();
    if (oldest.done) break;
    viewCache.delete(oldest.value);
  }
}

/** Removes a single key from `viewCache`. */
export function deleteCachedWindowView(cacheKey: string): void {
  viewCache.delete(cacheKey);
}

/** Current count of cached window views (for diagnostics and unit tests). */
export function getWindowViewCacheSize(): number {
  return viewCache.size;
}

/** Reads a cached `TooltipView` and refreshes its LRU recency on hit. */
export function getCachedTooltipEntry(cacheKey: string): TooltipView | undefined {
  const cached = tooltipCache.get(cacheKey);
  if (cached !== undefined) {
    setBoundedWindowTooltip(tooltipCache, cacheKey, cached);
  }
  return cached;
}

/** Stores a `TooltipView` in the bounded tooltip cache. */
export function setCachedTooltipEntry(cacheKey: string, view: TooltipView): void {
  setBoundedWindowTooltip(tooltipCache, cacheKey, view);
}

/** Returns an in-flight tooltip fetch promise, if one is active for `cacheKey`. */
export function getInFlightTooltip(cacheKey: string): Promise<TooltipView | null> | undefined {
  return inFlightTooltips.get(cacheKey);
}

/** Registers an in-flight tooltip fetch promise. */
export function setInFlightTooltip(
  cacheKey: string,
  flight: Promise<TooltipView | null>,
): void {
  inFlightTooltips.set(cacheKey, flight);
}

/** Removes an in-flight tooltip fetch promise if it still matches `flight`. */
export function clearInFlightTooltip(
  cacheKey: string,
  flight: Promise<TooltipView | null>,
): void {
  if (inFlightTooltips.get(cacheKey) === flight) {
    inFlightTooltips.delete(cacheKey);
  }
}

/** Clears cached views and tooltips while preserving pending route subjects/sections. */
export function clearWindowRevisionCaches(): void {
  tooltipCache.clear();
  inFlightTooltips.clear();
  viewCache.clear();
}

/** Clears all cached views, tooltips, and pending navigation subjects/sections. */
export function clearAllWindowRuntimeCaches(): void {
  clearWindowRevisionCaches();
  subjectByKind.clear();
  sectionByKind.clear();
}

export function getPendingWindowSubject(kind: string): string {
  return subjectByKind.get(kind) ?? "";
}

export function getPendingWindowSection(kind: string): string {
  return sectionByKind.get(kind) ?? "";
}

export function setPendingWindowNav(kind: string, subject: string, section: string): void {
  if (subject.length > 0) subjectByKind.set(kind, subject);
  else subjectByKind.delete(kind);
  if (section.length > 0) sectionByKind.set(kind, section);
  else sectionByKind.delete(kind);
}

export function deletePendingWindowNav(kind: string): boolean {
  const d1 = subjectByKind.delete(kind);
  const d2 = sectionByKind.delete(kind);
  return d1 || d2;
}

export function clearAllPendingWindowNav(): boolean {
  if (subjectByKind.size === 0 && sectionByKind.size === 0) {
    return false;
  }
  subjectByKind.clear();
  sectionByKind.clear();
  return true;
}
