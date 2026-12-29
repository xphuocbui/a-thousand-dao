/**
 * Places Atlas browse memory: search, category, sort, page, collapsed regions and
 * ledger scroll survive unmounts, so returning to Places (WindowHost Back, or
 * reopening after a detour) lands where the player left off.
 *
 * Scoped to one world: a world reset bumps `worldEpoch` and drops the memory.
 */

import { useCallback, useLayoutEffect, useRef, type RefObject } from "react";
import type { PlacesCategoryFilter, PlacesSortMode } from "./places_ledger_model.js";

export interface PlacesViewState {
  readonly subject: string;
  readonly selectedProvId: string;
  readonly selectedPlaceId: string;
  readonly detailsExpanded: boolean;
  readonly searchText: string;
  readonly catFilter: PlacesCategoryFilter;
  readonly sortMode: PlacesSortMode;
  readonly pageIdx: number;
  readonly collapsedRegions: Readonly<Record<string, boolean>>;
  readonly scrollTop: number;
}

let saved: { readonly worldEpoch: number; readonly state: PlacesViewState } | null = null;

/** Normalizes `place:L12` / ` V5 ` subjects to canonical lowercase `l12` / `v5`. */
export function normalizePlaceSubject(raw: string): string {
  return raw.trim().replace(/^place:/i, "").toLowerCase();
}

/** Remembers the Places browse state of world `worldEpoch`. */
export function savePlacesViewState(worldEpoch: number, state: PlacesViewState): void {
  saved = { worldEpoch, state };
}

/** Forgets any remembered Places browse state. */
export function clearPlacesViewState(): void {
  saved = null;
}

/**
 * Builds the mount state for `subject`. Browse state always carries over within one
 * world; the selection carries over only when returning to the same subject.
 */
export function initialPlacesViewState(worldEpoch: number, subject: string): PlacesViewState {
  const prev = saved !== null && saved.worldEpoch === worldEpoch ? saved.state : null;
  if (prev !== null && prev.subject === subject) return prev;
  const isPlace = /^l\d+$/.test(subject);
  return {
    subject,
    selectedProvId: /^v\d+$/.test(subject) ? subject : "",
    selectedPlaceId: isPlace ? subject : "",
    detailsExpanded: isPlace,
    searchText: prev?.searchText ?? "",
    catFilter: prev?.catFilter ?? "all",
    sortMode: prev?.sortMode ?? "default",
    pageIdx: prev?.pageIdx ?? 0,
    collapsedRegions: prev?.collapsedRegions ?? {},
    scrollTop: prev?.scrollTop ?? 0,
  };
}

/** Applies a remembered offset; `pending` stays set while the list is still too short to reach it. */
export function resolvePendingScroll(
  target: number,
  maxScroll: number,
): { readonly top: number; readonly pending: number | null } {
  const max = Math.max(0, maxScroll);
  return target <= max ? { top: target, pending: null } : { top: max, pending: target };
}

export interface LedgerScrollMemory {
  readonly wellRef: RefObject<HTMLDivElement | null>;
  readonly onScroll: () => void;
  /** Latest offset worth remembering (survives the DOM node). */
  readonly topRef: RefObject<number>;
}

/**
 * Restores `initialTop` once rows are tall enough, and returns to the top whenever `resetKey` changes.
 * `browseHidden` marks the ledger as possibly `display: none` (short panels with Details open): the
 * browser zeroes its offset then, so that is never remembered and the offset is restored on return.
 */
export function useLedgerScrollMemory(
  initialTop: number,
  resetKey: string,
  rowCount: number,
  browseHidden = false,
): LedgerScrollMemory {
  const wellRef = useRef<HTMLDivElement | null>(null);
  const topRef = useRef(initialTop);
  const pendingRef = useRef<number | null>(initialTop > 0 ? initialTop : null);
  const appliedRef = useRef(0);
  const resetKeyRef = useRef(resetKey);
  const wasHiddenRef = useRef(browseHidden);

  useLayoutEffect(() => {
    const el = wellRef.current;
    if (wasHiddenRef.current && !browseHidden) pendingRef.current = topRef.current > 0 ? topRef.current : null;
    wasHiddenRef.current = browseHidden;
    if (resetKeyRef.current !== resetKey) {
      resetKeyRef.current = resetKey;
      pendingRef.current = null;
      topRef.current = 0;
      if (el !== null) el.scrollTop = 0;
      return;
    }
    if (el === null || el.clientHeight === 0 || pendingRef.current === null) return;
    const next = resolvePendingScroll(pendingRef.current, el.scrollHeight - el.clientHeight);
    pendingRef.current = next.pending;
    el.scrollTop = next.top;
    appliedRef.current = el.scrollTop;
  }, [browseHidden, resetKey, rowCount]);

  const onScroll = useCallback(() => {
    const el = wellRef.current;
    if (el === null || el.clientHeight === 0) return;
    // Ignore the echo of our own partial restore; a real user scroll cancels it.
    if (pendingRef.current !== null && el.scrollTop === appliedRef.current) return;
    pendingRef.current = null;
    topRef.current = el.scrollTop;
  }, []);

  return { wellRef, onScroll, topRef };
}
