/**
 * Pure zero-DOM reducer mirroring `src/ui/windows/full_screen_host.gd` and
 * the `F1` Wiki suspension flow in `src/ui/greybox/map_screen.gd` (`FP-18`).
 *
 * Tracks the 7 full screens (`abode`, `dao_do`, `tribulation`, `succession`,
 * `refining`, `talismans`, `auction`), hides Back during post-death Succession,
 * suspends/resumes the active workshop across `F1` Wiki, and unwinds armed
 * inline confirms before leaving.
 */

/** Canonical full-screen kinds matching Godot `kind()` returns (Blueprint §4.4). */
export const FULL_SCREEN_KINDS = [
  "abode",
  "dao_do",
  "tribulation",
  "succession",
  "refining",
  "talismans",
  "auction",
] as const;

export type FullScreenKind = (typeof FULL_SCREEN_KINDS)[number];

/** Full-screen kinds mounted inside `FullScreenHost` (7 Godot kinds + `"fight"` route). */
export const HOSTED_FULL_SCREEN_KINDS = [...FULL_SCREEN_KINDS, "fight"] as const;

export type HostedFullScreenKind = (typeof HOSTED_FULL_SCREEN_KINDS)[number];

const FULL_SCREEN_KIND_SET: ReadonlySet<string> = new Set(FULL_SCREEN_KINDS);
const HOSTED_FULL_SCREEN_KIND_SET: ReadonlySet<string> = new Set(HOSTED_FULL_SCREEN_KINDS);

/** Active or suspended full-screen entry preserving workshop state across `F1` Wiki. */
export interface FullScreenEntry<TState = unknown> {
  readonly kind: HostedFullScreenKind;
  readonly subject: string;
  readonly section: string;
  readonly scrollY: number;
  readonly postDeathSuccession: boolean;
  readonly workshopState: TState | null;
}

/** Immutable state snapshot for `FullScreenHost`. */
export interface FullScreenHostState<TState = unknown> {
  readonly visible: boolean;
  readonly active: FullScreenEntry<TState> | null;
  readonly wikiSuspendedFull: boolean;
  readonly backVisible: boolean;
  readonly confirmArmed: boolean;
  readonly pendingLeaveDecision: boolean;
  readonly hasUncommittedEdits: boolean;
  /** Tribulation hall to go back to when a wave replay opened from it closes (`RC-W4BCL02-03`). */
  readonly returnTo?: FullScreenEntry<TState> | null;
}

/** Full screens that carry the end of a life themselves, so the `life_over` dialogue waits for them (`RC-W4BCL02-01`). */
export const LIFE_OVER_DEFERRED_FULL_SCREEN_KINDS: ReadonlySet<string> = new Set([
  "tribulation",
  "fight",
  "succession",
]);

/** Returns true while the mounted full screen holds back the `life_over` dialogue; it opens once the player is back on the map. */
export function shouldDeferLifeOverModal(activeFullScreenKind: string | null | undefined): boolean {
  return LIFE_OVER_DEFERRED_FULL_SCREEN_KINDS.has(activeFullScreenKind ?? "");
}

/** Full-screen kinds that block `F1` Wiki escapes while mounted. */
export const FULL_SCREEN_F1_LOCKED_KINDS: ReadonlySet<string> = new Set([
  "auction",
  "tribulation",
  "fight",
]);

/** Actions handled by `fullScreenHostReducer`. */
export type FullScreenHostAction<TState = unknown> =
  | {
      readonly type: "open";
      readonly kind: HostedFullScreenKind;
      readonly subject?: string;
      readonly section?: string;
      readonly postDeathSuccession?: boolean;
      readonly workshopState?: TState | null;
      readonly isBusy?: boolean;
    }
  | {
      readonly type: "update_workshop_state";
      readonly workshopState: TState | null;
      readonly scrollY?: number;
      readonly hasUncommittedEdits?: boolean;
    }
  | { readonly type: "suspend_for_wiki"; readonly wikiOpened?: boolean }
  | { readonly type: "resume_from_wiki" }
  | { readonly type: "dismiss_suspended_for_window"; readonly windowKind: string }
  | { readonly type: "clear_wiki_suspension" }
  | { readonly type: "set_back_visible"; readonly visible: boolean; readonly kind?: HostedFullScreenKind }
  | { readonly type: "clear_post_death" }
  | { readonly type: "set_confirm_armed"; readonly armed: boolean }
  | { readonly type: "set_uncommitted_edits"; readonly dirty: boolean }
  | { readonly type: "set_scroll"; readonly scrollY: number }
  | { readonly type: "escape" }
  | { readonly type: "request_back" }
  | { readonly type: "leave_decided"; readonly go: boolean }
  | { readonly type: "close" }
  | { readonly type: "reset" };

/** Type guard checking whether a window kind belongs to the 7 Godot full screens. */
export function isFullScreenKind(kind: string): kind is FullScreenKind {
  return FULL_SCREEN_KIND_SET.has(kind);
}

/** Type guard checking whether a window kind mounts inside `FullScreenHost` (includes `"fight"`). */
export function isHostedFullScreenKind(kind: string): kind is HostedFullScreenKind {
  return HOSTED_FULL_SCREEN_KIND_SET.has(kind);
}

function clampScroll(scrollY: number): number {
  if (!Number.isFinite(scrollY) || scrollY < 0) {
    return 0;
  }
  return scrollY;
}

/** Creates an initial closed `FullScreenHostState`. */
export function createFullScreenHostState<TState = unknown>(): FullScreenHostState<TState> {
  return {
    visible: false,
    active: null,
    wikiSuspendedFull: false,
    backVisible: true,
    confirmArmed: false,
    pendingLeaveDecision: false,
    hasUncommittedEdits: false,
    returnTo: null,
  };
}

function closedState<TState>(): FullScreenHostState<TState> {
  return createFullScreenHostState<TState>();
}

/** Leaves the active full screen: a wave replay goes back to the tribulation hall, anything else to the map. */
function leaveActive<TState>(state: FullScreenHostState<TState>): FullScreenHostState<TState> {
  const back = state.returnTo ?? null;
  if (state.active?.kind !== "fight" || back === null) {
    return closedState<TState>();
  }
  return { ...closedState<TState>(), visible: true, active: back, backVisible: !back.postDeathSuccession };
}

/** Pure state transition reducer for `FullScreenHost`. */
export function fullScreenHostReducer<TState = unknown>(
  state: FullScreenHostState<TState>,
  action: FullScreenHostAction<TState>,
): FullScreenHostState<TState> {
  switch (action.type) {
    case "open": {
      if (action.isBusy) {
        return state;
      }
      // Block cross-kind escapes while locked (preserves same-kind succession preview transition).
      if (isFullScreenLocked(state) && action.kind !== state.active?.kind) {
        return state;
      }
      const isPostDeathSuccession =
        action.kind === "succession" &&
        ((action.postDeathSuccession ?? true) ||
          (state.visible && state.active?.kind === "succession" && state.active.postDeathSuccession));
      const opensWaveReplay =
        state.visible &&
        state.active?.kind === "tribulation" &&
        action.kind === "fight" &&
        action.section === "playback";
      return {
        visible: true,
        active: {
          kind: action.kind,
          subject: action.subject ?? "",
          section: action.section ?? "",
          scrollY: 0,
          postDeathSuccession: isPostDeathSuccession,
          workshopState: action.workshopState ?? null,
        },
        wikiSuspendedFull: false,
        backVisible: !isPostDeathSuccession,
        confirmArmed: false,
        pendingLeaveDecision: false,
        hasUncommittedEdits: false,
        returnTo: opensWaveReplay ? state.active : null,
      };
    }

    case "update_workshop_state": {
      if (state.active === null) {
        return state;
      }
      return {
        ...state,
        active: {
          ...state.active,
          workshopState: action.workshopState,
          scrollY:
            action.scrollY !== undefined ? clampScroll(action.scrollY) : state.active.scrollY,
        },
        hasUncommittedEdits: action.hasUncommittedEdits ?? state.hasUncommittedEdits,
      };
    }

    case "suspend_for_wiki": {
      // Only suspend after Wiki successfully opens, and never allow escaping a locked or F1-locked screen.
      if (
        action.wikiOpened === false ||
        !state.visible ||
        state.active === null ||
        isFullScreenF1Locked(state)
      ) {
        return state;
      }
      return {
        ...state,
        visible: false,
        wikiSuspendedFull: true,
        confirmArmed: false,
      };
    }

    case "resume_from_wiki": {
      if (!state.wikiSuspendedFull) {
        return state;
      }
      if (state.active === null) {
        return { ...state, wikiSuspendedFull: false };
      }
      return {
        ...state,
        visible: true,
        wikiSuspendedFull: false,
      };
    }

    case "dismiss_suspended_for_window": {
      if (
        action.windowKind === "wiki" ||
        !state.wikiSuspendedFull ||
        !state.backVisible ||
        state.active?.postDeathSuccession === true
      ) {
        return state;
      }
      return closedState<TState>();
    }

    case "clear_wiki_suspension": {
      if (!state.wikiSuspendedFull) {
        return state;
      }
      if (state.active?.postDeathSuccession === true || !state.backVisible) {
        return state;
      }
      return closedState<TState>();
    }

    case "set_back_visible": {
      if (state.active === null) {
        return state;
      }
      // Guard by `kind` so unmounting another full screen cannot unlock a locked screen or mutate preview succession (`RC8A-P1-04`, `RC15-8A-P2-04`).
      if (action.kind !== undefined && state.active.kind !== action.kind) {
        return state;
      }
      if (
        action.kind === undefined &&
        (!state.backVisible || state.active.postDeathSuccession || state.active.kind === "succession")
      ) {
        return state;
      }
      const nextPostDeath =
        state.active.kind === "succession"
          ? action.visible
            ? action.kind === "succession"
              ? false
              : state.active.postDeathSuccession
            : true
          : state.active.postDeathSuccession;
      const nextActive =
        nextPostDeath !== state.active.postDeathSuccession
          ? { ...state.active, postDeathSuccession: nextPostDeath }
          : state.active;
      if (state.backVisible === action.visible && nextActive === state.active) {
        return state;
      }
      return { ...state, backVisible: action.visible, active: nextActive };
    }

    case "clear_post_death": {
      if (state.active === null) {
        return state.backVisible ? state : { ...state, backVisible: true };
      }
      // Only unlock when active screen is `"succession"` so locked Fight/Tribulation/Auction cannot be unlocked (`RC15-8A-P2-04`).
      if (state.active.kind !== "succession") {
        return state;
      }
      return {
        ...state,
        backVisible: true,
        active: state.active.postDeathSuccession
          ? { ...state.active, postDeathSuccession: false }
          : state.active,
      };
    }

    case "set_confirm_armed": {
      return state.confirmArmed === action.armed ? state : { ...state, confirmArmed: action.armed };
    }

    case "set_uncommitted_edits": {
      return state.hasUncommittedEdits === action.dirty
        ? state
        : { ...state, hasUncommittedEdits: action.dirty };
    }

    case "set_scroll": {
      if (state.active === null) {
        return state;
      }
      const nextScroll = clampScroll(action.scrollY);
      if (state.active.scrollY === nextScroll) {
        return state;
      }
      return {
        ...state,
        active: { ...state.active, scrollY: nextScroll },
      };
    }

    case "escape": {
      if (!state.visible || state.active === null) {
        return state;
      }
      if (state.pendingLeaveDecision) {
        return { ...state, pendingLeaveDecision: false };
      }
      if (state.confirmArmed) {
        return { ...state, confirmArmed: false };
      }
      if (!state.backVisible || state.active.postDeathSuccession) {
        return state;
      }
      if (state.hasUncommittedEdits) {
        return { ...state, pendingLeaveDecision: true };
      }
      return leaveActive(state);
    }

    case "request_back": {
      if (!state.visible || state.active === null) {
        return state;
      }
      if (!state.backVisible || state.active.postDeathSuccession) {
        return state;
      }
      if (state.hasUncommittedEdits) {
        return { ...state, pendingLeaveDecision: true };
      }
      return leaveActive(state);
    }

    case "leave_decided": {
      if (!state.pendingLeaveDecision) {
        return state;
      }
      return action.go ? leaveActive(state) : { ...state, pendingLeaveDecision: false };
    }

    case "close": {
      return leaveActive(state);
    }

    case "reset": {
      return closedState<TState>();
    }
  }
}

/** Returns true when a full screen is loaded and suspended behind `F1` Wiki. */
export function hasSuspendedFullScreen<TState>(state: FullScreenHostState<TState>): boolean {
  return state.wikiSuspendedFull && state.active !== null && !state.visible;
}

/** Returns true when the top-left `← Back to map` control should be visible. */
export function isFullScreenBackVisible<TState>(state: FullScreenHostState<TState>): boolean {
  return state.visible && state.backVisible && state.active?.postDeathSuccession !== true;
}

/** Returns true when the active full-screen surface is locked and must not be escaped via F1/Wiki/Back. */
export function isFullScreenLocked<TState>(state: FullScreenHostState<TState>): boolean {
  return state.visible && (!state.backVisible || state.active?.postDeathSuccession === true);
}

/** Returns true when `F1` / Wiki navigation is blocked on the active full-screen surface (`W22-WEB-P1-03`). */
export function isFullScreenF1Locked<TState>(state: FullScreenHostState<TState>): boolean {
  return (
    state.visible &&
    (!isFullScreenBackVisible(state) ||
      isFullScreenLocked(state) ||
      (state.active?.kind !== "fight" &&
        FULL_SCREEN_F1_LOCKED_KINDS.has(state.active?.kind ?? "")))
  );
}

/** Pure post-await predicate gating `F1` / Wiki navigation across all 3 shell entry points (`RC15-8A-P2-04`, `W22-WEB-P1-03`). */
export function canPushWikiForState<TState>(
  fs: FullScreenHostState<TState>,
  settingsOpen: boolean,
  lensMenuOpen: boolean,
  hasBlockingOverlay: boolean,
): boolean {
  if (settingsOpen || lensMenuOpen || hasBlockingOverlay) return false;
  if (
    typeof document !== "undefined" &&
    (document.querySelector('[data-testid="settings-modal"]') !== null ||
      document.querySelector('[data-testid="map-lens-popover"]') !== null)
  ) {
    return false;
  }
  if (isFullScreenLocked(fs) || isFullScreenF1Locked(fs)) {
    return false;
  }
  return true;
}

/** Modal overlay IDs that block background drawer window navigation (`RC16-8A-P2-07`). */
export const BLOCKING_DRAWER_NAV_OVERLAYS: ReadonlySet<string> = new Set([
  "game_menu",
  "title_new_game",
  "event_modal",
  "perk_picker",
]);

/** Pure predicate validating whether `routeNav` may push a window given active full-screen, settings, and overlays (`RC16-8A-P2-07`). */
export function canRouteNavWindowForState<TState>(
  cleanKind: string,
  fs: FullScreenHostState<TState>,
  settingsOpen: boolean,
  lensMenuOpen: boolean,
  hasBlockingOverlay: boolean,
  hasZ7Overlay: boolean,
  overlayIds: readonly string[],
): boolean {
  if (cleanKind === "wiki") {
    return canPushWikiForState(fs, settingsOpen, lensMenuOpen, hasBlockingOverlay);
  }
  if (settingsOpen || hasZ7Overlay) return false;
  return !overlayIds.some((id) => BLOCKING_DRAWER_NAV_OVERLAYS.has(id));
}
