/**
 * Pure zero-DOM reducer mirroring `src/ui/windows/window_host.gd`.
 *
 * Manages HUD Z6 side-panel navigation with:
 * - 20-entry browser-style history (forward branch dropped on push after back)
 * - Per-history-entry scroll position save/restore
 * - `Alt+ArrowLeft` / `XBUTTON1` back and `Alt+ArrowRight` / `XBUTTON2` forward mapping
 * - `isBusy` stale-cache retention (never overwrites cached view with `gone: true` mid-tick)
 * - `navigating_away` monotonic generation counter for non-blocking job invalidation
 */

/** Default maximum history depth matching `ui_windows.json` (`history_max: 20`). */
export const WINDOW_HISTORY_MAX = 20;

/** One entry in the side-panel navigation history stack. */
export interface WindowHistoryEntry {
  readonly kind: string;
  readonly subject: string;
  readonly section: string;
  readonly scrollY: number;
  readonly title: string;
}

/** Cached view snapshot for one window kind. */
export interface WindowCachedView<TView = unknown> {
  readonly subject: string;
  readonly view: TView | null;
  readonly gone: boolean;
}

/** Metadata emitted whenever navigation steps away from an active entry. */
export interface NavigatingAwayEvent {
  readonly fromKind: string;
  readonly fromSubject: string;
  readonly gen: number;
}

/** Recorded unknown window request (forwarded to full-screen host by shell). */
export interface UnknownWindowRequest {
  readonly kind: string;
  readonly subject: string;
  readonly section: string;
}

/** Immutable state snapshot for `WindowHost`. */
export interface WindowHostState<TView = unknown> {
  readonly visible: boolean;
  readonly history: readonly WindowHistoryEntry[];
  readonly at: number;
  readonly historyMax: number;
  readonly isBusy: boolean;
  readonly navigationGen: number;
  readonly lastNavigatingAway: NavigatingAwayEvent | null;
  readonly openerId: string | null;
  readonly cache: Readonly<Record<string, WindowCachedView<TView>>>;
  readonly unknownRequest: UnknownWindowRequest | null;
}

/** Actions handled by `windowHostReducer`. */
export type WindowHostAction<TView = unknown> =
  | {
      readonly type: "push";
      readonly kind: string;
      readonly subject?: string;
      readonly section?: string;
      readonly title?: string;
      readonly scrollY?: number;
      readonly fromScrollY?: number;
      readonly openerId?: string | null;
      readonly view?: TView;
      readonly knownKinds?: ReadonlySet<string>;
    }
  | { readonly type: "back"; readonly fromScrollY?: number }
  | { readonly type: "forward"; readonly fromScrollY?: number }
  | { readonly type: "set_scroll"; readonly scrollY: number }
  | { readonly type: "set_title"; readonly title: string }
  | { readonly type: "set_busy"; readonly isBusy: boolean }
  | {
      readonly type: "apply_view";
      readonly kind: string;
      readonly subject: string;
      readonly view?: TView | null;
      readonly title?: string;
      readonly gone?: boolean;
    }
  | { readonly type: "close" }
  | { readonly type: "reset" };

/** Minimal keyboard/mouse event fields inspected for Back/Forward shortcuts. */
export interface WindowNavInputEvent {
  readonly key?: string;
  readonly altKey?: boolean;
  readonly ctrlKey?: boolean;
  readonly metaKey?: boolean;
  readonly shiftKey?: boolean;
  readonly button?: number;
}

function clampScroll(scrollY: number): number {
  if (!Number.isFinite(scrollY) || scrollY < 0) {
    return 0;
  }
  return scrollY;
}

function withEntryScroll(
  history: readonly WindowHistoryEntry[],
  index: number,
  scrollY: number | undefined,
): readonly WindowHistoryEntry[] {
  if (scrollY === undefined || index < 0 || index >= history.length) {
    return history;
  }
  const existing = history[index];
  if (existing === undefined) {
    return history;
  }
  const clamped = clampScroll(scrollY);
  if (existing.scrollY === clamped) {
    return history;
  }
  const next = history.slice();
  next[index] = { ...existing, scrollY: clamped };
  return next;
}

/** Creates an initial closed `WindowHostState`. */
export function createWindowHostState<TView = unknown>(
  historyMax: number = WINDOW_HISTORY_MAX,
): WindowHostState<TView> {
  return {
    visible: false,
    history: [],
    at: -1,
    historyMax: Math.max(1, Math.trunc(historyMax)),
    isBusy: false,
    navigationGen: 0,
    lastNavigatingAway: null,
    openerId: null,
    cache: {},
    unknownRequest: null,
  };
}

/** Pure state transition reducer for `WindowHost`. */
export function windowHostReducer<TView = unknown>(
  state: WindowHostState<TView>,
  action: WindowHostAction<TView>,
): WindowHostState<TView> {
  switch (action.type) {
    case "push": {
      const subject = action.subject ?? "";
      const section = action.section ?? "";
      if (action.knownKinds !== undefined && !action.knownKinds.has(action.kind)) {
        return {
          ...state,
          unknownRequest: { kind: action.kind, subject, section },
        };
      }

      const historyWithFromScroll = withEntryScroll(state.history, state.at, action.fromScrollY);
      const current = state.at >= 0 ? historyWithFromScroll[state.at] : undefined;
      let nextHistory: WindowHistoryEntry[];
      let nextAt: number;
      let nextGen = state.navigationGen;
      let nextAway = state.lastNavigatingAway;

      if (current !== undefined && current.kind === action.kind && current.subject === subject) {
        nextHistory = historyWithFromScroll.slice();
        nextHistory[state.at] = {
          kind: action.kind,
          subject,
          section,
          scrollY: action.scrollY !== undefined ? clampScroll(action.scrollY) : current.scrollY,
          title: action.title ?? current.title,
        };
        nextAt = state.at;
      } else {
        if (current !== undefined && state.visible) {
          nextGen += 1;
          nextAway = {
            fromKind: current.kind,
            fromSubject: current.subject,
            gen: nextGen,
          };
        }
        nextHistory = historyWithFromScroll.slice(0, state.at + 1);
        nextHistory.push({
          kind: action.kind,
          subject,
          section,
          scrollY: clampScroll(action.scrollY ?? 0),
          title: action.title ?? "",
        });
        while (nextHistory.length > state.historyMax) {
          nextHistory.shift();
        }
        nextAt = nextHistory.length - 1;
      }

      const nextCache =
        action.view !== undefined
          ? {
              ...state.cache,
              [action.kind]: { subject, view: action.view, gone: false },
            }
          : state.cache;

      const nextOpener =
        !state.visible || action.openerId !== undefined
          ? (action.openerId ?? state.openerId)
          : state.openerId;

      return {
        ...state,
        visible: true,
        history: nextHistory,
        at: nextAt,
        navigationGen: nextGen,
        lastNavigatingAway: nextAway,
        openerId: nextOpener,
        cache: nextCache,
        unknownRequest: null,
      };
    }

    case "back": {
      if (state.at <= 0) {
        return state;
      }
      const prev = state.history[state.at];
      if (prev === undefined) {
        return state;
      }
      const nextHistory = withEntryScroll(state.history, state.at, action.fromScrollY);
      const nextGen = state.navigationGen + 1;
      return {
        ...state,
        visible: true,
        history: nextHistory,
        at: state.at - 1,
        navigationGen: nextGen,
        lastNavigatingAway: {
          fromKind: prev.kind,
          fromSubject: prev.subject,
          gen: nextGen,
        },
        unknownRequest: null,
      };
    }

    case "forward": {
      if (state.at < 0 || state.at >= state.history.length - 1) {
        return state;
      }
      const prev = state.history[state.at];
      if (prev === undefined) {
        return state;
      }
      const nextHistory = withEntryScroll(state.history, state.at, action.fromScrollY);
      const nextGen = state.navigationGen + 1;
      return {
        ...state,
        visible: true,
        history: nextHistory,
        at: state.at + 1,
        navigationGen: nextGen,
        lastNavigatingAway: {
          fromKind: prev.kind,
          fromSubject: prev.subject,
          gen: nextGen,
        },
        unknownRequest: null,
      };
    }

    case "set_scroll": {
      const nextHistory = withEntryScroll(state.history, state.at, action.scrollY);
      return nextHistory === state.history ? state : { ...state, history: nextHistory };
    }

    case "set_title": {
      if (state.at < 0 || state.at >= state.history.length) {
        return state;
      }
      const current = state.history[state.at];
      if (current === undefined || current.title === action.title) {
        return state;
      }
      const nextHistory = state.history.slice();
      nextHistory[state.at] = { ...current, title: action.title };
      return { ...state, history: nextHistory };
    }

    case "set_busy": {
      return state.isBusy === action.isBusy ? state : { ...state, isBusy: action.isBusy };
    }

    case "apply_view": {
      const hasValidView = action.view !== undefined && action.view !== null && !action.gone;
      if (hasValidView) {
        const nextCache: Record<string, WindowCachedView<TView>> = {
          ...state.cache,
          [action.kind]: { subject: action.subject, view: action.view, gone: false },
        };
        let nextHistory = state.history;
        const current = state.at >= 0 ? state.history[state.at] : undefined;
        if (
          action.title !== undefined &&
          current !== undefined &&
          current.kind === action.kind &&
          current.subject === action.subject &&
          current.title !== action.title
        ) {
          const copy = state.history.slice();
          copy[state.at] = { ...current, title: action.title };
          nextHistory = copy;
        }
        return { ...state, history: nextHistory, cache: nextCache };
      }

      // Preserve the matching cached view while a season tick or background job runs.
      const existing = state.cache[action.kind];
      if (
        state.isBusy &&
        existing !== undefined &&
        existing.subject === action.subject &&
        existing.view !== null &&
        !existing.gone
      ) {
        return state;
      }

      return {
        ...state,
        cache: {
          ...state.cache,
          [action.kind]: { subject: action.subject, view: null, gone: true },
        },
      };
    }

    case "close": {
      if (!state.visible && state.openerId === null) {
        return state;
      }
      return { ...state, visible: false, openerId: null };
    }

    case "reset": {
      const nextGen = state.visible && state.at >= 0 ? state.navigationGen + 1 : state.navigationGen;
      return {
        ...createWindowHostState<TView>(state.historyMax),
        navigationGen: nextGen,
      };
    }
  }
}

/** Resolves `Alt+ArrowLeft` / `XBUTTON1` (`button === 3`) and `Alt+ArrowRight` / `XBUTTON2` (`button === 4`). */
export function resolveWindowNavShortcut(event: WindowNavInputEvent): "back" | "forward" | null {
  if (event.button === 3) {
    return "back";
  }
  if (event.button === 4) {
    return "forward";
  }
  if (event.altKey && !event.ctrlKey && !event.metaKey && !event.shiftKey) {
    if (event.key === "ArrowLeft") {
      return "back";
    }
    if (event.key === "ArrowRight") {
      return "forward";
    }
  }
  return null;
}

/** Returns the active history entry when visible, or `null` when closed/empty. */
export function currentWindowEntry<TView>(state: WindowHostState<TView>): WindowHistoryEntry | null {
  if (!state.visible || state.at < 0 || state.at >= state.history.length) {
    return null;
  }
  return state.history[state.at] ?? null;
}

/** Returns true when stepping Back is available. */
export function canWindowGoBack<TView>(state: WindowHostState<TView>): boolean {
  return state.at > 0;
}

/** Returns true when stepping Forward is available. */
export function canWindowGoForward<TView>(state: WindowHostState<TView>): boolean {
  return state.at >= 0 && state.at < state.history.length - 1;
}

/** Returns the cached view entry for the active history item, if any. */
export function currentWindowCachedView<TView>(
  state: WindowHostState<TView>,
): WindowCachedView<TView> | null {
  const entry = currentWindowEntry(state);
  if (entry === null) {
    return null;
  }
  return state.cache[entry.kind] ?? null;
}
