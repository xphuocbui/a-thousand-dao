/**
 * Global keyboard router handling `EscRouter` unwind priority, `F1` Wiki
 * suspend/resume, `Q`/`F2` tooltip inspection, and single-letter window hotkeys.
 */

import { useEffect, useRef, type Dispatch, type MutableRefObject } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import {
  closeAllWindowTooltips,
  closeWindowTooltipTop,
  isWindowTooltipLocked,
  isWindowTooltipOpen,
} from "../components/WindowTooltipPortal.js";
import {
  clearWindowSubject,
  getWindowL10n,
  tryUnwindRefiningEsc,
} from "../components/window_runtime.js";
import {
  handleEscapeBlurFirst,
  isImeComposingEvent,
  isTextInputActive,
  shouldSuppressHotkey,
} from "../input/index.js";
import { PSEUDO_LOCALE } from "../../l10n/index.js";
import { hasOpenModalEscLayer, unwindTopModalEscLayer } from "../overlays/modal_focus.js";
import { isEventModalMinimized, requestRestoreMinimizedEventModal } from "../overlays/event_modal_minimize_store.js";
import { routeEsc } from "../shell/esc_router.js";
import {
  isFullScreenF1Locked,
  isFullScreenLocked,
  isHostedFullScreenKind,
  type FullScreenHostAction,
  type FullScreenHostState,
} from "../shell/full_screen_host.js";
import { filterBlockingOverlayIds, isBlockingOverlayId, overlayRegistry } from "../shell/overlay_registry.js";
import { resolveFullScreenTitle, SHELL_WINDOW_HOTKEYS } from "../shell/shell_host_helpers.js";
import { canPushWikiNow, emitShellNavDismiss } from "../shell/shell_nav_effects.js";
import { OBSERVER_Z2_HIDDEN_KINDS } from "../shell/WindowIconRail.js";
import { windowRegistry } from "../shell/window_registry.js";
import {
  resolveWindowNavShortcut,
  type WindowHostAction,
  type WindowHostState,
} from "../shell/window_host.js";
import {
  getMostRecentActiveChainId,
  notifyTooltipChainActivated,
  type TooltipChain,
} from "../tooltip/tooltip_chain.js";
import type { ObserverClockSpeed } from "./ObserverHudSuite.js";
import {
  dispatchObserverHotkey,
  isInteractiveActionTarget,
  isOnlyObserverWatchlistOpen,
  isTransientHudSurfaceOpen,
  resolveObserverMapHotkey,
  tryUnwindFullScreenSubModal,
} from "./shell_hotkeys_helpers.js";
import type { ActiveOverlayEntry } from "./use_world_session.js";

export interface UseShellHotkeysArgs {
  readonly tooltipChainRef: MutableRefObject<TooltipChain<TooltipView>>;
  readonly tooltipReqSeqRef?: MutableRefObject<number>;
  readonly wikiNavGenRef: MutableRefObject<number>;
  readonly activeOverlays: readonly ActiveOverlayEntry[];
  readonly settingsOpen: boolean;
  readonly lensMenuOpen: boolean;
  readonly observerRunning: boolean;
  readonly observerMode?: boolean;
  readonly observerPeek?: boolean;
  readonly letterHotkeys?: boolean;
  readonly selectedProvId: number;
  readonly windowState: WindowHostState;
  readonly fullScreenState: FullScreenHostState;
  readonly dispatchWindow: Dispatch<WindowHostAction>;
  readonly dispatchFullScreen: Dispatch<FullScreenHostAction>;
  readonly closeOverlay: (id?: string) => void;
  readonly openOverlay: (id: string, subject?: string, payload?: unknown) => void;
  readonly setSettingsOpen: (open: boolean) => void;
  readonly setLensMenuOpen: (open: boolean) => void;
  readonly setObserverRunning: (running: boolean) => void;
  readonly loadTooltip: (key: string) => Promise<TooltipView | null>;
  readonly bumpTooltip: () => void;
  readonly onQuickSave?: () => void;
  readonly onQuickLoad?: () => void;
  readonly onEndTurn?: () => void;
  readonly onObserverSelectSpeed?: (speed: ObserverClockSpeed) => void;
  readonly onObserverStep?: () => void;
  readonly onObserverCycleSpotlight?: () => void;
  readonly onObserverToggleWatchlist?: () => void;
}

/** Attaches the single global `keydown` handler governing shell navigation & Escape unwind. */
export function useShellHotkeys(args: UseShellHotkeysArgs): void {
  const { tooltipChainRef, tooltipReqSeqRef: externalTooltipSeqRef, wikiNavGenRef, dispatchWindow, dispatchFullScreen, closeOverlay, openOverlay, setSettingsOpen, setLensMenuOpen, setObserverRunning } = args;
  const stateRef = useRef(args);
  stateRef.current = args;
  const fallbackTooltipSeqRef = useRef(0);
  const tooltipSeqRef = externalTooltipSeqRef ?? fallbackTooltipSeqRef;
  const hotkeySeqRef = useRef(0);
  const resolveLocaleLabel = (kind: string): string => {
    const l10n = getWindowL10n();
    const raw = l10n.activeLocale();
    const uiLang =
      raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE ? raw : "en";
    return resolveFullScreenTitle(kind, uiLang, l10n);
  };

  useEffect(() => {
    const unwindTopTooltip = (mapChain: TooltipChain<TooltipView>, winOpen: boolean, bump: () => void): boolean => {
      const mapOpen = mapChain.isOpen();
      if (!winOpen && !mapOpen) return false;
      const recent = getMostRecentActiveChainId();
      if (mapOpen && (!winOpen || recent === "map")) { mapChain.closeTop(); bump(); return true; }
      if (winOpen) { closeWindowTooltipTop(); return true; }
      mapChain.closeTop(); bump(); return true;
    };
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (typeof document !== "undefined" && document.querySelector('[data-testid="debug-console-drawer"]') !== null) return;
      // A capture-phase popover, menu, or focused control already consumed this key (`RC-067`).
      if (ev.defaultPrevented) return;
      const s = stateRef.current;
      const overlayIds = s.activeOverlays.map((o) => o.id);
      const eventMinimized = isEventModalMinimized();
      const hasMinimizedEvent = eventMinimized && overlayIds.includes("event_modal");
      const activeZ7Ids = hasMinimizedEvent ? overlayIds.filter((id) => id !== "event_modal") : overlayIds;
      const blockingModalIds = filterBlockingOverlayIds(overlayIds);
      const hasModalOverlay = overlayRegistry.hasOpenLayer(blockingModalIds, "modal");
      const hasGodModeOverlay = overlayIds.includes("god_mode");
      const hasZ7Overlay = overlayRegistry.hasOpenLayer(activeZ7Ids, "z7");
      const subModalOpen = hasOpenModalEscLayer();
      const navBlocked = subModalOpen || s.settingsOpen || s.lensMenuOpen || hasModalOverlay || hasZ7Overlay || s.fullScreenState.visible;
      const navDir = s.windowState.visible && !navBlocked ? resolveWindowNavShortcut(ev) : null;
      if (navDir !== null && !shouldSuppressHotkey(ev)) {
        ev.preventDefault();
        const scrollTop = document.querySelector<HTMLElement>('[data-testid="window-host-drawer"] .ttd-parchment-window')?.scrollTop ?? 0;
        emitShellNavDismiss();
        dispatchWindow({ type: navDir, fromScrollY: scrollTop });
        return;
      }
      if (ev.key === "Escape") {
        if (isImeComposingEvent(ev)) {
          return;
        }
        // Blur any focused raw `<input>`/`<textarea>` (even inside modals) on first Escape before closing (`RC15-8A-P1-08`).
        if (handleEscapeBlurFirst(ev)) {
          return;
        }
        // Unwind sub-modals and the map context menu before the window under them, unless a shell overlay covers both.
        const mapMenuOpen = overlayIds.includes("map_context");
        if ((subModalOpen || mapMenuOpen) && !s.settingsOpen && !hasModalOverlay && !hasZ7Overlay) {
          ev.preventDefault();
          if (unwindTopTooltip(tooltipChainRef.current, isWindowTooltipOpen(), s.bumpTooltip)) return;
          if (!unwindTopModalEscLayer()) closeOverlay("map_context");
          return;
        }
        const activeEl = document.activeElement;
        const modalOpen =
          s.settingsOpen ||
          s.lensMenuOpen ||
          hasModalOverlay ||
          s.fullScreenState.pendingLeaveDecision;
        const inFight =
          s.fullScreenState.visible && s.fullScreenState.active?.kind === "fight" && !modalOpen && !hasZ7Overlay;
        if (inFight && typeof window !== "undefined") {
          const fightEsc = new CustomEvent("ttd:fight-esc", { cancelable: true });
          if (!window.dispatchEvent(fightEsc)) {
            ev.preventDefault();
            return;
          }
        }
        // Guard `tooltipFirst` with `!hasZ7Overlay` so blocking Z7 modals are never dismissed past EscRouter (`RC508-P1-01`).
        const tooltipFirst =
          !hasZ7Overlay &&
          s.fullScreenState.visible &&
          s.fullScreenState.active?.kind === "refining";
        const placesOpen = overlayRegistry.hasOpenLayer(overlayIds, "places");
        const bannerOpen =
          typeof document !== "undefined" &&
          document.querySelector('[data-testid="season-pause-banner"], [data-testid="season-pause-banner-pill"]') !== null;
        const cardBlocking =
          hasZ7Overlay &&
          typeof document !== "undefined" &&
          document.querySelector(
            '[data-testid="event-payload-event"], [data-testid="event-payload-mercy"], [data-testid="event-payload-perk"], [data-testid="event-payload-life-over"], [data-testid="perk-payload-pending"]',
          ) !== null;
        const winTipOpen = isWindowTooltipOpen();
        const winTipLocked = isWindowTooltipLocked();
        const focusEl =
          activeEl instanceof Element
            ? activeEl.closest('[data-testid="window-host-drawer"]') !== null
              ? "panel"
              : activeEl.closest('[data-testid="overlay-places_panel"]') !== null
                ? "places"
                : activeEl.closest('[data-testid="full-screen-host"], [data-testid="overlay-event_modal"], [data-testid="overlay-perk_picker"]') !== null
                  ? "z7"
                  : ""
            : "";
        const outcome = routeEsc({
          in_fight: inFight,
          modal_open: modalOpen,
          tooltip_first: tooltipFirst,
          text_input_active: isTextInputActive(ev),
          tooltip_open: tooltipChainRef.current.isOpen() || winTipOpen,
          confirm_armed: s.fullScreenState.visible && s.fullScreenState.confirmArmed,
          banner: bannerOpen,
          running: s.observerRunning,
          panel_open: s.windowState.visible,
          z7_open: s.fullScreenState.visible || hasZ7Overlay,
          places_open: placesOpen,
          card_blocking: cardBlocking,
          focus: tooltipChainRef.current.isLocked() || winTipLocked ? "tooltip" : focusEl,
        });
        if (outcome === "settings") {
          ev.preventDefault();
          setSettingsOpen(true);
        } else if (outcome === "modal") {
          ev.preventDefault();
          // Unwind ANY open tooltip (most recently activated chain first) before closing the modal (`RC08-P1-13`, `W21-02-01`).
          if (unwindTopTooltip(tooltipChainRef.current, winTipOpen, s.bumpTooltip)) return;
          closeAllWindowTooltips();
          if (s.settingsOpen) {
            setSettingsOpen(false);
          } else if (hasModalOverlay) {
            const topModal = [...s.activeOverlays].reverse().find((o) => isBlockingOverlayId(o.id) && overlayRegistry.get(o.id)?.zLayer === "modal");
            if (topModal !== undefined) {
              const lockedTitle = topModal.id === "title_new_game" && document.querySelector('[data-testid="overlay-title_new_game"][data-dismissible="false"], [data-dismissible="false"] [data-testid="overlay-title_new_game"]') !== null;
              if (!lockedTitle) closeOverlay(topModal.id);
            }
          } else if (s.fullScreenState.pendingLeaveDecision) { dispatchFullScreen({ type: "leave_decided", go: false }); }
          else { setLensMenuOpen(false); }
        } else if (outcome === "banner") {
          ev.preventDefault();
          window.dispatchEvent(new CustomEvent("ttd:season-pause", { detail: null }));
        } else if (outcome === "tooltip") {
          ev.preventDefault();
          unwindTopTooltip(tooltipChainRef.current, winTipOpen, s.bumpTooltip);
        } else if (outcome === "stop") {
          ev.preventDefault();
          setObserverRunning(false);
        } else if (outcome === "panel") {
          ev.preventDefault();
          const hadWiki = s.windowState.history.some((entry) => entry.kind === "wiki");
          emitShellNavDismiss();
          dispatchWindow({ type: "close" });
          if (hadWiki && s.fullScreenState.wikiSuspendedFull) {
            dispatchFullScreen({ type: "resume_from_wiki" });
          }
        } else if (outcome === "places") {
          ev.preventDefault();
          closeOverlay("places_panel");
        } else if (outcome === "card" || outcome === "confirm") {
          ev.preventDefault();
          if (outcome === "confirm") {
            if (!tryUnwindRefiningEsc()) {
              dispatchFullScreen({ type: "escape" });
            }
          }
        } else if (outcome === "z7" || outcome === "exit") {
          ev.preventDefault();
          if (outcome === "exit" && tooltipFirst && tryUnwindRefiningEsc()) {
            return;
          }
          if (hasZ7Overlay) {
            // Never dismiss blocking Z7 modals (`event_modal`, `perk_picker`, etc.) via Escape (`RC508-P1-01`).
            if (cardBlocking) return;
            const topZ7 = [...s.activeOverlays]
              .reverse()
              .find((o) => !(o.id === "event_modal" && eventMinimized) && overlayRegistry.get(o.id)?.zLayer === "z7");
            if (topZ7 !== undefined) closeOverlay(topZ7.id);
          } else {
            if (tryUnwindFullScreenSubModal()) {
              return;
            }
            dispatchFullScreen({ type: "escape" });
          }
        } else if (outcome === "text_blur") {
          handleEscapeBlurFirst(ev);
        } else if (outcome === "menu") {
          ev.preventDefault();
          if (hasGodModeOverlay) closeOverlay("god_mode");
          else if (hasMinimizedEvent && requestRestoreMinimizedEventModal()) return;
          else openOverlay("game_menu");
        }
        return;
      }
      if (subModalOpen) {
        // Shell hotkeys stand down under a sub-modal; also stop the browser's own help/reload keys.
        if (ev.key === "F1" || ev.key === "F5") ev.preventDefault();
        return;
      }
      if (ev.key === "F1" && !ev.repeat && !ev.isComposing && ev.keyCode !== 229) {
        const fsF1Blocked = isFullScreenF1Locked(s.fullScreenState);
        if (
          ev.ctrlKey || ev.metaKey || ev.altKey || shouldSuppressHotkey(ev) ||
          s.settingsOpen || s.lensMenuOpen || hasModalOverlay || hasZ7Overlay || fsF1Blocked
        ) {
          ev.preventDefault();
          return;
        }
        ev.preventDefault();
        // When a side panel is open, do NOT hijack F1 to OnboardingHintBanner's `getting_started` slug (`W21-02-08`).
        const wikiSubject = s.windowState.visible
          ? (document.querySelector('[data-testid="window-host-drawer"]')?.getAttribute("data-wiki-target") ?? "").trim()
          : s.fullScreenState.visible && s.fullScreenState.active?.kind === "fight"
            ? "combat"
            : (document.querySelector('[data-testid="onboarding-hint-banner"]')?.getAttribute("data-wiki-target") ?? "").trim();
        const myGen = ++wikiNavGenRef.current;
        void windowRegistry.loadByKind("wiki").then((loaded) => {
          if (loaded === null || wikiNavGenRef.current !== myGen) return;
          const latest = stateRef.current;
          const latestFs = latest.fullScreenState;
          if (!canPushWikiNow(latestFs, latest.settingsOpen, latest.lensMenuOpen, latest.activeOverlays)) return;
          emitShellNavDismiss();
          if (latestFs.visible) dispatchFullScreen({ type: "suspend_for_wiki", wikiOpened: true });
          clearWindowSubject("wiki");
          dispatchWindow({ type: "push", kind: "wiki", subject: wikiSubject, title: resolveLocaleLabel("wiki") });
        });
        return;
      }
      // Wire v1 Ctrl+S / Ctrl+L (Save/Load menu) and Ctrl+F (Character Finder on campaign map, `RC16-8A-P1-02`, U16 P1-05).
      if ((ev.ctrlKey || ev.metaKey) && !ev.altKey && !ev.repeat && !isImeComposingEvent(ev) && !isTextInputActive(ev)) {
        const lk = ev.key.toLowerCase();
        if ((lk === "s" || lk === "l") && !s.settingsOpen && !hasModalOverlay && !hasZ7Overlay && !s.fullScreenState.visible) {
          ev.preventDefault();
          openOverlay("game_menu", "", { page: lk === "s" ? "save" : "load" });
          return;
        }
        if (lk === "f" && !s.settingsOpen && !s.lensMenuOpen && !hasModalOverlay && !hasZ7Overlay && !s.fullScreenState.visible && !s.windowState.visible) {
          ev.preventDefault();
          emitShellNavDismiss();
          dispatchWindow({ type: "push", kind: "character_finder", subject: "", title: resolveLocaleLabel("character_finder") });
          return;
        }
      }
      if (ev.defaultPrevented || shouldSuppressHotkey(ev) || ev.ctrlKey || ev.metaKey || ev.altKey || ev.repeat) {
        return;
      }
      // Wire v1 F5 (Quicksave), F9 (Quickload), Space (Observer Pause/Resume), Observer keys, and Enter (`RC16-8A-P1-02`).
      const placesOpen = overlayRegistry.hasOpenLayer(overlayIds, "places");
      const mapSurfaceClear =
        !s.settingsOpen &&
        !s.lensMenuOpen &&
        !hasModalOverlay &&
        !hasZ7Overlay &&
        !hasMinimizedEvent &&
        !placesOpen &&
        !s.fullScreenState.visible;
      const mapInteractiveFree = mapSurfaceClear && !isTransientHudSurfaceOpen();
      if (ev.key === "F5" && mapInteractiveFree) {
        ev.preventDefault();
        s.onQuickSave?.();
        return;
      }
      if (ev.key === "F9" && mapInteractiveFree) {
        ev.preventDefault();
        s.onQuickLoad?.();
        return;
      }
      const activeTarget = document.activeElement;
      if (ev.key === " " && mapInteractiveFree && (s.observerMode || s.observerRunning) && !isInteractiveActionTarget(activeTarget)) {
        ev.preventDefault();
        if (s.observerPeek && !s.observerRunning) dispatchObserverHotkey({ type: "toggle_run" });
        else setObserverRunning(!s.observerRunning);
        return;
      }
      if (
        ev.key === "Enter" &&
        mapInteractiveFree &&
        !s.windowState.visible &&
        !tooltipChainRef.current.isOpen() &&
        !isWindowTooltipOpen() &&
        !isInteractiveActionTarget(activeTarget)
      ) {
        ev.preventDefault();
        if (s.observerPeek) dispatchObserverHotkey({ type: "step" });
        else s.onEndTurn?.();
        return;
      }
      const canToggleWatchlist =
        mapSurfaceClear &&
        ev.key.toLowerCase() === "o" &&
        s.letterHotkeys !== false &&
        isOnlyObserverWatchlistOpen();
      if (
        s.observerMode &&
        (mapInteractiveFree || canToggleWatchlist) &&
        !s.windowState.visible
      ) {
        const obsAction = resolveObserverMapHotkey(ev.key, s.letterHotkeys !== false);
        if (obsAction !== null) {
          ev.preventDefault();
          if (obsAction.type === "open_finder") {
            emitShellNavDismiss();
            dispatchWindow({
              type: "push",
              kind: "character_finder",
              subject: "",
              title: resolveLocaleLabel("character_finder"),
            });
          } else if (obsAction.type === "speed" && s.onObserverSelectSpeed !== undefined) {
            s.onObserverSelectSpeed(obsAction.speed);
          } else if (obsAction.type === "step" && s.onObserverStep !== undefined) {
            s.onObserverStep();
          } else if (obsAction.type === "cycle_spotlight" && s.onObserverCycleSpotlight !== undefined) {
            s.onObserverCycleSpotlight();
          } else if (obsAction.type === "toggle_watchlist" && s.onObserverToggleWatchlist !== undefined) {
            s.onObserverToggleWatchlist();
          } else {
            dispatchObserverHotkey(obsAction);
          }
          return;
        }
      }
      if (ev.key.length === 1 && s.letterHotkeys !== false) {
        const lowerKey = ev.key.toLowerCase();
        if (lowerKey === "o" || lowerKey === "p") {
          return;
        }
        const matchedOverlay = overlayRegistry.findByHotkey(lowerKey);
        if (
          matchedOverlay !== null &&
          !s.settingsOpen &&
          !s.lensMenuOpen &&
          !s.fullScreenState.visible
        ) {
          if (matchedOverlay.id === "god_mode" && !s.observerMode) {
            return;
          }
          if (s.activeOverlays.some((o) => o.id === matchedOverlay.id)) {
            const topOverlay = s.activeOverlays[s.activeOverlays.length - 1];
            if (!hasZ7Overlay && topOverlay?.id === matchedOverlay.id) {
              ev.preventDefault();
              closeOverlay(matchedOverlay.id);
            }
            return;
          }
          if (!hasModalOverlay && !hasZ7Overlay) {
            ev.preventDefault();
            openOverlay(matchedOverlay.id);
            return;
          }
        }
        const matchedWindow = SHELL_WINDOW_HOTKEYS[lowerKey];
        if (
          matchedWindow !== undefined &&
          !s.settingsOpen &&
          !s.lensMenuOpen &&
          !hasModalOverlay &&
          !hasZ7Overlay
        ) {
          if (s.observerMode && OBSERVER_Z2_HIDDEN_KINDS.has(matchedWindow.kind)) {
            return;
          }
          if (s.fullScreenState.visible) {
            if (
              !isFullScreenLocked(s.fullScreenState) &&
              s.fullScreenState.active?.kind === matchedWindow.kind
            ) {
              ev.preventDefault();
              dispatchFullScreen({ type: "request_back" });
            }
            return;
          }
          ev.preventDefault();
          const myHotkeySeq = ++hotkeySeqRef.current;
          void windowRegistry.loadByKind(matchedWindow.kind).then((loaded) => {
            if (loaded === null || hotkeySeqRef.current !== myHotkeySeq) return;
            const latest = stateRef.current;
            const latestOverlayIds = latest.activeOverlays.map((o) => o.id);
            const latestActiveZ7Ids = isEventModalMinimized() ? latestOverlayIds.filter((id) => id !== "event_modal") : latestOverlayIds;
            const latestBlockingModalIds = filterBlockingOverlayIds(latestOverlayIds);
            if (latest.settingsOpen || latest.lensMenuOpen || overlayRegistry.hasOpenLayer(latestBlockingModalIds, "modal") || overlayRegistry.hasOpenLayer(latestActiveZ7Ids, "z7") || (latest.observerMode && OBSERVER_Z2_HIDDEN_KINDS.has(loaded.kind))) return;
            const latestFs = latest.fullScreenState;
            const latestWin = latest.windowState;
            if (isFullScreenLocked(latestFs)) return;
            if (loaded.surface === "full_screen" && isHostedFullScreenKind(loaded.kind)) {
              if (latestFs.visible && latestFs.active?.kind === loaded.kind) {
                emitShellNavDismiss();
                dispatchFullScreen({ type: "request_back" });
              } else {
                clearWindowSubject(loaded.kind);
                wikiNavGenRef.current += 1;
                emitShellNavDismiss();
                dispatchWindow({ type: "close" });
                closeOverlay("places_panel");
                dispatchFullScreen({ type: "open", kind: loaded.kind, postDeathSuccession: false });
              }
            } else {
              const currentEntry = latestWin.history[latestWin.at];
              if (
                latestWin.visible &&
                currentEntry?.kind === loaded.kind &&
                (currentEntry.subject ?? "").length === 0
              ) {
                emitShellNavDismiss();
                dispatchWindow({ type: "close" });
                return;
              }
              if (latestFs.wikiSuspendedFull && !isFullScreenLocked(latestFs)) {
                dispatchFullScreen({
                  type: "dismiss_suspended_for_window",
                  windowKind: loaded.kind,
                });
              }
              clearWindowSubject(loaded.kind);
              emitShellNavDismiss();
              dispatchWindow({
                type: "push",
                kind: loaded.kind,
                subject: "",
                title: resolveLocaleLabel(loaded.kind),
              });
            }
          });
          return;
        }
      }
      if (
        s.settingsOpen ||
        s.lensMenuOpen ||
        hasModalOverlay ||
        hasZ7Overlay ||
        s.fullScreenState.visible
      ) {
        return;
      }
      const wantsTooltip =
        ev.key === "F2" || ((ev.key === "q" || ev.key === "Q") && s.letterHotkeys !== false);
      if (wantsTooltip && s.selectedProvId > 0) {
        ev.preventDefault();
        const key = `v${s.selectedProvId}`;
        const seq = ++tooltipSeqRef.current;
        void s.loadTooltip(key).then((tip) => {
          if (tip !== null && seq === tooltipSeqRef.current) {
            notifyTooltipChainActivated("map");
            tooltipChainRef.current.openKeyboard(key, tip);
            s.bumpTooltip();
          }
        });
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [closeOverlay, dispatchFullScreen, dispatchWindow, openOverlay, setLensMenuOpen, setObserverRunning, setSettingsOpen, tooltipChainRef, wikiNavGenRef]);
}
