/**
 * Codex search state: the query, the hits of every scroll, the current hit and where the list must scroll.
 * Owns the two window-level keys: `Ctrl+F` focuses the field, and `Escape` (once the field is blurred)
 * clears the query before it may close the window.
 */

import { useCallback, useEffect, useMemo, useRef, useState, type RefObject } from "react";
import { isWindowTooltipLocked, isWindowTooltipOpen } from "../../components/WindowTooltipPortal.js";
import { buildHigherSurfaceSelector, isImeComposingEvent, isTextInputActive, isTextInputElement } from "../../input/input_guards.js";
import { hasOpenModalEscLayer } from "../../overlays/modal_focus.js";
import { findCodexMatches, stepMatchIndex, type CodexMatch, type CodexSearchDoc } from "./codex_search.js";
import type { CodexSearchView } from "./codex_match_style.js";

export interface CodexSearch extends CodexSearchView {
  readonly raw: string;
  readonly folded: string;
  readonly total: number;
  /** Zero-based position of the current hit; `-1` without hits. */
  readonly activeIndex: number;
  /** Hits per scroll id; `null` when nothing is being searched. */
  readonly hitsByScroll: ReadonlyMap<string, number> | null;
  readonly setQuery: (raw: string, folded: string) => void;
  readonly step: (direction: 1 | -1) => void;
  readonly clear: () => void;
}

export interface UseCodexSearchArgs {
  readonly activeScroll: string;
  /** Builds the searchable text per scroll; called only once a query exists, so it must be memoized. */
  readonly buildDocs: () => ReadonlyMap<string, readonly CodexSearchDoc[]>;
  readonly rootRef: RefObject<HTMLElement | null>;
  readonly inputRef: RefObject<HTMLInputElement | null>;
}

const NO_MATCHES: readonly CodexMatch[] = [];
const DRAWER_SELECTOR = '[data-testid="window-host-drawer"]';
const DEBUG_CONSOLE_SELECTOR = '[data-testid="debug-console-drawer"]';
const TOOLTIP_LAYER_SELECTOR = '[data-testid="tooltip-layer"]';
const LOCKED_TOOLTIP_SELECTOR = '[data-testid="tooltip-layer"] [data-locked="true"]';

function isFocusInCodexDrawer(root: HTMLElement): boolean {
  const active = document.activeElement;
  if (!(active instanceof Element)) return false;
  const drawer = root.closest(DRAWER_SELECTOR) ?? root;
  return drawer.contains(active);
}

function isAnyTooltipLocked(): boolean {
  return isWindowTooltipLocked() || document.querySelector(LOCKED_TOOLTIP_SELECTOR) !== null;
}

function isAnyTooltipOpen(): boolean {
  return isWindowTooltipOpen() || document.querySelector(TOOLTIP_LAYER_SELECTOR) !== null;
}

/** True when letting `Escape` fall through to `useShellHotkeys` would close the Codex (`outcome === "panel"`). */
function isCodexEscOnTop(root: HTMLElement | null): boolean {
  if (root === null || root.closest("[inert]") !== null) return false;
  if (hasOpenModalEscLayer() || document.querySelector(DEBUG_CONSOLE_SELECTOR) !== null) return false;
  // Locked tooltips (window OR map chain) force `focus = "tooltip"` and always unwind before Codex.
  if (isAnyTooltipLocked()) return false;

  const focusInDrawer = isFocusInCodexDrawer(root);
  // Unlocked tooltips only unwind in `routeEsc` when focus sits outside the drawer (`focus === ""`).
  if (!focusInDrawer && isAnyTooltipOpen()) return false;

  const active = document.activeElement;
  for (const el of document.querySelectorAll(buildHigherSurfaceSelector({ ignoreTooltips: true }))) {
    if (el.contains(root)) continue;
    const tid = el.getAttribute("data-testid");
    if (tid === "overlay-god_mode") continue;
    if (tid === "overlay-places_panel") {
      if (active instanceof Element && el.contains(active)) return false;
      continue;
    }
    if (tid === "season-pause-banner" || tid === "season-pause-banner-pill") {
      if (!focusInDrawer) return false;
      continue;
    }
    return false;
  }
  return true;
}

/** True when `Ctrl+F` belongs to Codex rather than a higher surface, docked overlay, or external text input. */
function isCodexCtrlFAllowed(root: HTMLElement | null, ev: KeyboardEvent): boolean {
  if (root === null || root.closest("[inert]") !== null) return false;
  if (isImeComposingEvent(ev) || hasOpenModalEscLayer()) return false;
  if (document.querySelector(DEBUG_CONSOLE_SELECTOR) !== null || isAnyTooltipLocked()) return false;

  const focusInDrawer = isFocusInCodexDrawer(root);
  const active = document.activeElement;
  // Never steal Ctrl+F from a text input outside the Codex drawer (e.g. Observer Watchlist, God Mode, Places).
  if (active instanceof Element && !focusInDrawer && isTextInputElement(active)) return false;

  for (const el of document.querySelectorAll(buildHigherSurfaceSelector({ ignoreTooltips: true }))) {
    if (el.contains(root)) continue;
    const tid = el.getAttribute("data-testid");
    if (
      tid === "overlay-god_mode" ||
      tid === "overlay-places_panel" ||
      tid === "season-pause-banner" ||
      tid === "season-pause-banner-pill"
    ) {
      if (!focusInDrawer) return false;
      continue;
    }
    return false;
  }
  return true;
}

export function useCodexSearch({ activeScroll, buildDocs, rootRef, inputRef }: UseCodexSearchArgs): CodexSearch {
  const [query, setQueryState] = useState({ raw: "", folded: "" });
  const [cursor, setCursor] = useState<{ readonly scope: string; readonly id: string; readonly visit: number } | null>(null);
  const folded = query.folded.trim();
  const searching = folded.length > 0;

  const docs = useMemo(() => (searching ? buildDocs() : null), [buildDocs, searching]);
  const matchesByScroll = useMemo(() => {
    if (docs === null) return null;
    return new Map([...docs].map(([scroll, list]) => [scroll, findCodexMatches(list, folded) ?? NO_MATCHES]));
  }, [docs, folded]);
  const hitsByScroll = useMemo(
    () => (matchesByScroll === null ? null : new Map([...matchesByScroll].map(([scroll, list]) => [scroll, list.length]))),
    [matchesByScroll],
  );
  const matches = matchesByScroll?.get(activeScroll) ?? NO_MATCHES;
  const matchedIds = useMemo(() => (searching ? new Set(matches.map((m) => m.id)) : null), [matches, searching]);

  // The cursor only counts for the query and scroll it was moved in; otherwise the first hit is current.
  const scope = `${activeScroll}|${folded}`;
  const ownCursor = cursor?.scope === scope ? cursor : null;
  const cursorIndex = ownCursor === null ? 0 : Math.max(0, matches.findIndex((m) => m.id === ownCursor.id));
  const activeIndex = matches.length === 0 ? -1 : cursorIndex;
  const active = matches[activeIndex] ?? null;
  const visit = ownCursor?.visit ?? 0;
  const activeRow = active?.rowKey ?? null;
  const scrollTarget = useMemo(
    () => (activeRow === null ? null : { rowKey: activeRow, token: `${scope}|${visit}` }),
    [activeRow, scope, visit],
  );

  const searchingRef = useRef(searching);
  searchingRef.current = searching;

  const setQuery = useCallback((raw: string, nextFolded: string) => {
    searchingRef.current = nextFolded.trim().length > 0;
    setQueryState((prev) => (prev.raw === raw && prev.folded === nextFolded ? prev : { raw, folded: nextFolded }));
  }, []);
  const clear = useCallback(() => {
    searchingRef.current = false;
    if (inputRef.current !== null && inputRef.current.value !== "") {
      inputRef.current.value = "";
    }
    setQueryState((prev) => (prev.raw === "" && prev.folded === "" ? prev : { raw: "", folded: "" }));
  }, [inputRef]);
  const step = (direction: 1 | -1): void => {
    const next = matches[stepMatchIndex(activeIndex, matches.length, direction)];
    if (next !== undefined) setCursor({ scope, id: next.id, visit: visit + 1 });
  };

  useEffect(() => {
    const onKey = (ev: KeyboardEvent): void => {
      if (ev.defaultPrevented) return;
      if ((ev.ctrlKey || ev.metaKey) && !ev.altKey && !ev.shiftKey && ev.key.toLowerCase() === "f") {
        const el = inputRef.current;
        if (el === null || !isCodexCtrlFAllowed(rootRef.current, ev)) return;
        ev.preventDefault();
        el.focus();
        el.select();
        return;
      }
      if (ev.key !== "Escape" || !searchingRef.current || isTextInputActive(ev) || !isCodexEscOnTop(rootRef.current)) return;
      // Capture phase plus `preventDefault`: the shell's own handler then leaves the window open.
      ev.preventDefault();
      clear();
    };
    window.addEventListener("keydown", onKey, { capture: true });
    return () => window.removeEventListener("keydown", onKey, { capture: true });
  }, [clear, inputRef, rootRef]);

  return { raw: query.raw, folded, total: matches.length, activeIndex, hitsByScroll, matchedIds, active, scrollTarget, setQuery, step, clear };
}
