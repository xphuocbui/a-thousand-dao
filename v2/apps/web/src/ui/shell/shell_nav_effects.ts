/**
 * Shell navigation, audio-context sync, rail `O`/`P` hotkey capture, and mouse
 * Back/Forward (`XBUTTON1`/`XBUTTON2`) effects extracted from `ShellWindowHosts.tsx`
 * to keep both modules cleanly under 600 LOC.
 */

import { useEffect, useRef, type Dispatch, type MutableRefObject, type RefObject } from "react";
import { playGameSfx, playUiCue, updateAudioShellContext } from "../../audio/index.js";
import type { L10nStore } from "../../l10n/index.js";
import type { UiLang } from "../components/panel_styles.js";
import {
  bindFullScreenControls,
  bindWindowNavigation,
  clearAllWindowSubjects,
  navigateToWindow,
} from "../components/window_runtime.js";
import { closeAllWindowTooltips } from "../components/WindowTooltipPortal.js";
import { setRegisteredOverlayIds, shouldSuppressHotkey } from "../input/index.js";
import type { ActiveOverlayEntry, SimSessionContextValue } from "../hud/use_world_session.js";
import { hasOpenModalEscLayer } from "../overlays/modal_focus.js";
import {
  canPushWikiForState,
  canRouteNavWindowForState,
  isFullScreenLocked,
  isHostedFullScreenKind,
  type FullScreenHostAction,
  type FullScreenHostState,
} from "./full_screen_host.js";
import { filterBlockingOverlayIds, overlayRegistry } from "./overlay_registry.js";
import { resolveFullScreenTitle } from "./shell_host_helpers.js";
import { windowRegistry } from "./window_registry.js";
import {
  canWindowGoBack,
  canWindowGoForward,
  currentWindowEntry,
  resolveWindowNavShortcut,
  type WindowHistoryEntry,
  type WindowHostAction,
  type WindowHostState,
} from "./window_host.js";

/** Custom event emitted whenever shell navigation switches drawers, full screens, or opens an overlay (`W22-WEB-P1-05`). */
export const SHELL_NAV_EVENT = "ttd:shell-nav";

/** Dismisses active window tooltips and notifies cross-chain tooltip listeners of shell navigation (`W22-WEB-P1-05`). */
export function emitShellNavDismiss(): void {
  closeAllWindowTooltips();
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent(SHELL_NAV_EVENT));
  }
}

/** Shared post-await validator gating `F1` / Wiki navigation across all 3 shell entry points (`RC15-8A-P2-04`, `W22-WEB-P1-01`). */
export function canPushWikiNow(
  fs: FullScreenHostState,
  settingsOpen: boolean,
  lensMenuOpen: boolean,
  activeOverlays: readonly ActiveOverlayEntry[],
): boolean {
  const blockingIds = filterBlockingOverlayIds(activeOverlays.map((o) => o.id));
  const hasBlockingOverlay =
    overlayRegistry.hasOpenLayer(blockingIds, "modal") ||
    overlayRegistry.hasOpenLayer(blockingIds, "z7");
  return canPushWikiForState(fs, settingsOpen, lensMenuOpen, hasBlockingOverlay);
}

/** Maps every Places alias (`places`, `places_panel`, `place:l12`, `l12`) onto the `places` window; `null` for other kinds. */
export function resolvePlacesRoute(cleanKind: string, cleanSubject: string): { readonly kind: "places"; readonly subject: string } | null {
  if (cleanKind === "places" || cleanKind === "places_panel") return { kind: "places", subject: cleanSubject };
  const place = cleanKind.replace(/^place:/i, "");
  return place !== cleanKind || /^l\d+$/i.test(place) ? { kind: "places", subject: place } : null;
}

/** Validates whether `routeNav` may push a window given active full-screen, settings, and blocking overlays (`RC16-8A-P2-07`, `W22-WEB-P1-01`). */
export function canRouteNavWindow(
  cleanKind: string,
  fs: FullScreenHostState,
  settingsOpen: boolean,
  lensMenuOpen: boolean,
  activeOverlays: readonly ActiveOverlayEntry[],
): boolean {
  const overlayIds = activeOverlays.map((o) => o.id);
  const blockingIds = filterBlockingOverlayIds(overlayIds);
  const hasZ7 = overlayRegistry.hasOpenLayer(blockingIds, "z7");
  const hasBlocking = overlayRegistry.hasOpenLayer(blockingIds, "modal") || hasZ7;
  return canRouteNavWindowForState(cleanKind, fs, settingsOpen, lensMenuOpen, hasBlocking, hasZ7, overlayIds);
}

export interface UseShellWindowEffectsArgs {
  readonly sessionContext: SimSessionContextValue;
  readonly windowState: WindowHostState;
  readonly fullScreenState: FullScreenHostState;
  readonly activePanel: WindowHistoryEntry | null;
  readonly activeFullKind: string | null;
  readonly activeLocale: UiLang;
  readonly l10n: L10nStore;
  readonly settingsOpen: boolean;
  readonly observerMode?: boolean;
  readonly lensMenuOpen?: boolean;
  readonly letterHotkeys?: boolean;
  readonly selectedProvId: number;
  readonly drawerScrollRef: RefObject<HTMLDivElement | null>;
  readonly wikiNavGenRef: MutableRefObject<number>;
  readonly dispatchWindow: Dispatch<WindowHostAction>;
  readonly dispatchFullScreen: Dispatch<FullScreenHostAction>;
  readonly onToggleOutliner: (() => void) | undefined;
}

export function useShellWindowEffects({
  sessionContext,
  windowState,
  fullScreenState,
  activePanel,
  activeFullKind,
  activeLocale,
  l10n,
  settingsOpen,
  observerMode = false,
  lensMenuOpen = false,
  letterHotkeys = true,
  selectedProvId,
  drawerScrollRef,
  wikiNavGenRef,
  dispatchWindow,
  dispatchFullScreen,
  onToggleOutliner,
}: UseShellWindowEffectsArgs): void {
  const prevAudioNavRef = useRef<{ panel: string | null; full: string | null; overlays: string[] }>({
    panel: null,
    full: null,
    overlays: [],
  });
  const fsRef = useRef(fullScreenState);
  fsRef.current = fullScreenState;
  const winRef = useRef(windowState);
  winRef.current = windowState;
  const localeRef = useRef(activeLocale);
  localeRef.current = activeLocale;
  const navGuardsRef = useRef({ settingsOpen, lensMenuOpen, overlays: sessionContext.activeOverlays });
  navGuardsRef.current = { settingsOpen, lensMenuOpen, overlays: sessionContext.activeOverlays };

  useEffect(() => {
    const ids = sessionContext.activeOverlays.map((o) => o.id);
    const panelKind = activePanel?.kind ?? null;
    updateAudioShellContext({
      activePanelKind: panelKind,
      activeFullKind,
      inPauseMenu: ids.includes("game_menu"),
      onTitleScreen: ids.includes("title_new_game"),
      inFight: activeFullKind === "fight",
      ...(activeFullKind !== "fight" ? { inTribulation: activeFullKind === "tribulation" } : {}),
      inSuccession: activeFullKind === "succession",
      inAbode: activeFullKind === "abode" || activeFullKind === "refining" || activeFullKind === "talismans",
      inWorkshop: activeFullKind === "refining" || activeFullKind === "talismans",
      inAuction: activeFullKind === "auction",
      inMarket: panelKind === "market",
      inBarter: panelKind === "barter",
    });
    const prev = prevAudioNavRef.current;
    if (prev.panel !== panelKind) {
      if (panelKind !== null && prev.panel === null) playUiCue("window_open");
      else if (panelKind === null && prev.panel !== null) playUiCue("window_close");
      else if (panelKind !== null && prev.panel !== null) playUiCue("tab_switch");
    }
    if (prev.full !== activeFullKind) {
      if (activeFullKind !== null) playUiCue("window_open");
      else if (prev.full !== null) playUiCue("window_close");
    }
    const openedOverlay = ids.find((id) => !prev.overlays.includes(id));
    if (openedOverlay !== undefined) {
      emitShellNavDismiss();
      if (openedOverlay === "event_modal") playGameSfx("event_open");
      else playUiCue("window_open");
    } else if (prev.overlays.some((id) => !ids.includes(id))) {
      playUiCue("window_close");
    }
    prevAudioNavRef.current = { panel: panelKind, full: activeFullKind, overlays: ids };
  }, [activePanel?.kind, activeFullKind, sessionContext.activeOverlays]);

  useEffect(() => {
    if (typeof document === "undefined") return undefined;
    const onTabClick = (ev: MouseEvent): void => {
      const target = ev.target;
      if (target instanceof Element && target.closest('[role="tab"]') !== null) {
        playUiCue("tab_switch");
      }
    };
    document.addEventListener("click", onTabClick, { passive: true });
    return () => document.removeEventListener("click", onTabClick);
  }, []);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onRailHotkey = (ev: KeyboardEvent): void => {
      if (typeof document !== "undefined" && document.querySelector('[data-testid="debug-console-drawer"]') !== null) return;
      if (!letterHotkeys || shouldSuppressHotkey(ev) || ev.ctrlKey || ev.metaKey || ev.altKey || ev.repeat) return;
      if (ev.key.length !== 1) return;
      const lower = ev.key.toLowerCase();
      if (lower !== "o" && lower !== "p") return;
      if (observerMode && lower === "o") return;
      const overlayIds = sessionContext.activeOverlays.map((o) => o.id);
      if (overlayIds.includes("observer_journal") && lower === "o") return;
      const blockingIds = filterBlockingOverlayIds(overlayIds);
      const blockedByModal =
        settingsOpen ||
        fullScreenState.visible ||
        hasOpenModalEscLayer() ||
        overlayRegistry.hasOpenLayer(blockingIds, "modal") ||
        overlayRegistry.hasOpenLayer(blockingIds, "z7") ||
        document.querySelector('[data-testid="settings-modal"]') !== null ||
        document.querySelector('[data-testid="map-lens-popover"]') !== null;
      if (blockedByModal) {
        // Never close `places_panel` behind covering modals or locked full screens (`RC508-P1-09`).
        return;
      }
      ev.preventDefault();
      ev.stopImmediatePropagation();
      if (lower === "p") {
        if (overlayIds.includes("places_panel")) {
          sessionContext.closeOverlay("places_panel");
        } else if (currentWindowEntry(winRef.current)?.kind === "places") {
          // Toggle on the window itself: its subject may be a place, not the selected province.
          emitShellNavDismiss();
          dispatchWindow({ type: "close" });
        } else {
          navigateToWindow("places", selectedProvId > 0 ? `v${selectedProvId}` : "");
        }
      } else {
        onToggleOutliner?.();
      }
    };
    window.addEventListener("keydown", onRailHotkey, { capture: true });
    return () => window.removeEventListener("keydown", onRailHotkey, { capture: true });
  }, [
    dispatchWindow,
    fullScreenState.visible,
    letterHotkeys,
    observerMode,
    onToggleOutliner,
    selectedProvId,
    sessionContext.activeOverlays,
    sessionContext.closeOverlay,
    settingsOpen,
  ]);

  const prevNavGenRef = useRef(windowState.navigationGen);
  const prevWinVisibleRef = useRef(windowState.visible);
  useEffect(() => {
    if (
      prevNavGenRef.current !== windowState.navigationGen ||
      (prevWinVisibleRef.current && !windowState.visible)
    ) {
      clearAllWindowSubjects();
    }
    prevNavGenRef.current = windowState.navigationGen;
    prevWinVisibleRef.current = windowState.visible;
  }, [windowState.navigationGen, windowState.visible]);

  // Auto-dismiss `places_panel` (z:66) whenever any WindowHost drawer or FullScreenHost opens/switches (`LP-03` P1).
  const prevWindowSurfaceSigRef = useRef<string>("");
  useEffect(() => {
    const winSig =
      windowState.visible && activePanel !== null
        ? `win:${activePanel.kind}:${activePanel.subject}:${activePanel.section}:${windowState.navigationGen}`
        : "win:closed";
    const fullSig =
      fullScreenState.visible && activeFullKind !== null
        ? `full:${activeFullKind}`
        : "full:closed";
    const nextSig = `${winSig}|${fullSig}`;
    const prevSig = prevWindowSurfaceSigRef.current;
    prevWindowSurfaceSigRef.current = nextSig;
    if (prevSig.length === 0 || prevSig === nextSig) return;
    const openedOrChangedWin = winSig !== "win:closed" && !prevSig.startsWith(`${winSig}|`);
    const openedOrChangedFull = fullSig !== "full:closed" && !prevSig.endsWith(`|${fullSig}`);
    if (
      (openedOrChangedWin || openedOrChangedFull) &&
      navGuardsRef.current.overlays.some((o) => o.id === "places_panel")
    ) {
      sessionContext.closeOverlay("places_panel");
    }
  }, [
    activeFullKind,
    activePanel,
    fullScreenState.visible,
    sessionContext.closeOverlay,
    windowState.navigationGen,
    windowState.visible,
  ]);

  // Clear `wikiSuspendedFull` whenever WindowHost steps Back/Forward away from `"wiki"` (`RC508-P2-03`).
  useEffect(() => {
    if (
      windowState.visible &&
      activePanel !== null &&
      activePanel.kind !== "wiki" &&
      fullScreenState.wikiSuspendedFull &&
      !isFullScreenLocked(fullScreenState)
    ) {
      dispatchFullScreen({ type: "clear_wiki_suspension" });
    }
  }, [activePanel, dispatchFullScreen, fullScreenState, windowState.visible]);

  useEffect(() => {
    setRegisteredOverlayIds(overlayRegistry.list().map((entry) => entry.id));
  }, []);

  useEffect(() => {
    bindFullScreenControls({
      close: () => {
        emitShellNavDismiss();
        dispatchFullScreen({ type: "close" });
      },
      syncBackVisible: (visible, kind) => {
        // Forward caller-supplied `kind` verbatim — NEVER read `fsRef.current.active?.kind` (`RC8A-P1-04`, `IC-W14-M4-INT-03`).
        dispatchFullScreen(
          kind !== undefined
            ? { type: "set_back_visible", visible, kind }
            : { type: "set_back_visible", visible },
        );
      },
      clearPostDeath: () => dispatchFullScreen({ type: "clear_post_death" }),
      isLocked: () => isFullScreenLocked(fsRef.current),
    });
    return () => bindFullScreenControls(null);
  }, [dispatchFullScreen]);

  useEffect(() => {
    const routeNav = (kind: string, subject = "", section = ""): void => {
      const rawSub = subject.trim();
      const plainSubject = /^place:/i.test(rawSub) ? rawSub.slice("place:".length) : rawSub;
      const places = resolvePlacesRoute(kind.trim(), plainSubject);
      const cleanKind = places?.kind ?? kind.trim();
      const cleanSubject = places?.subject ?? plainSubject;
      const cleanSection = section.trim();
      const fs = fsRef.current;
      // Block cross-kind escapes while any full screen is locked (`RC08-P0-05`), or while Auction is live (`RC608-P2-03`).
      if (isFullScreenLocked(fs) && cleanKind !== fs.active?.kind) {
        return;
      }
      if (fs.visible && fs.active?.kind === "auction" && cleanKind !== "auction") {
        return;
      }
      if (isHostedFullScreenKind(cleanKind)) {
        const postDeath =
          cleanKind === "succession"
            ? cleanSection === "post_death" ||
              (fs.visible && fs.active?.kind === "succession" && fs.active.postDeathSuccession)
              ? true
              : cleanSection !== "preview"
            : false;
        wikiNavGenRef.current += 1;
        // Close side drawer, places panel, and stale window tooltips before opening full screen (`RC608-P1-06`).
        emitShellNavDismiss();
        dispatchWindow({ type: "close" });
        sessionContext.closeOverlay("places_panel");
        dispatchFullScreen({
          type: "open",
          kind: cleanKind,
          subject: cleanSubject,
          section: cleanSection,
          postDeathSuccession: postDeath,
        });
        return;
      }
      if (cleanKind === "wiki") {
        const g0 = navGuardsRef.current;
        if (!canRouteNavWindow(cleanKind, fs, g0.settingsOpen, g0.lensMenuOpen, g0.overlays)) {
          return;
        }
        const myGen = ++wikiNavGenRef.current;
        void windowRegistry.loadByKind("wiki").then((loaded) => {
          if (loaded === null || wikiNavGenRef.current !== myGen) return;
          const latestFs = fsRef.current;
          const g = navGuardsRef.current;
          if (!canRouteNavWindow(cleanKind, latestFs, g.settingsOpen, g.lensMenuOpen, g.overlays)) {
            return;
          }
          emitShellNavDismiss();
          if (latestFs.visible) {
            dispatchFullScreen({ type: "suspend_for_wiki", wikiOpened: true });
          }
          sessionContext.closeOverlay("places_panel");
          dispatchWindow({
            type: "push",
            kind: cleanKind,
            subject: cleanSubject,
            section: cleanSection,
            title: resolveFullScreenTitle(cleanKind, localeRef.current, l10n),
            fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
          });
        });
        return;
      }
      const gDrawer = navGuardsRef.current;
      if (!canRouteNavWindow(cleanKind, fs, gDrawer.settingsOpen, gDrawer.lensMenuOpen, gDrawer.overlays)) {
        return;
      }
      wikiNavGenRef.current += 1;
      emitShellNavDismiss();
      if (cleanKind !== "wiki" && fs.visible) {
        if (isFullScreenLocked(fs)) return;
        dispatchFullScreen({ type: "close" });
      } else if (cleanKind !== "wiki" && fs.wikiSuspendedFull) {
        if (isFullScreenLocked(fs)) return;
        dispatchFullScreen({ type: "dismiss_suspended_for_window", windowKind: cleanKind });
      }
      sessionContext.closeOverlay("places_panel");
      dispatchWindow({
        type: "push",
        kind: cleanKind,
        subject: cleanSubject,
        section: cleanSection,
        title: resolveFullScreenTitle(cleanKind, localeRef.current, l10n),
        fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
      });
    };
    bindWindowNavigation(routeNav);
    const onNavigateEvent = (ev: Event): void => {
      const detail = (ev as CustomEvent<{ kind?: string; subject?: string; section?: string }>).detail;
      if (detail?.kind) {
        ev.preventDefault();
        routeNav(detail.kind, detail.subject ?? "", detail.section ?? "");
      }
    };
    window.addEventListener("ttd:navigate-window", onNavigateEvent);
    return () => {
      bindWindowNavigation(null);
      window.removeEventListener("ttd:navigate-window", onNavigateEvent);
    };
  }, [dispatchFullScreen, dispatchWindow, drawerScrollRef, l10n, sessionContext.closeOverlay, wikiNavGenRef]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onMouseDown = (ev: MouseEvent): void => {
      if (!winRef.current.visible || settingsOpen || fsRef.current.visible || hasOpenModalEscLayer()) return;
      if (document.querySelector('[data-testid="map-lens-popover"]') !== null) return;
      const blockingIds = filterBlockingOverlayIds(sessionContext.activeOverlays.map((o) => o.id));
      if (
        overlayRegistry.hasOpenLayer(blockingIds, "modal") ||
        overlayRegistry.hasOpenLayer(blockingIds, "z7")
      ) {
        return;
      }
      const dir = resolveWindowNavShortcut(ev);
      if (dir === null) return;
      const canStep =
        dir === "back" ? canWindowGoBack(winRef.current) : canWindowGoForward(winRef.current);
      if (!canStep) return;
      ev.preventDefault();
      playUiCue("tab_switch");
      emitShellNavDismiss();
      dispatchWindow({ type: dir, fromScrollY: drawerScrollRef.current?.scrollTop ?? 0 });
    };
    window.addEventListener("mousedown", onMouseDown);
    return () => window.removeEventListener("mousedown", onMouseDown);
  }, [dispatchWindow, drawerScrollRef, sessionContext.activeOverlays, settingsOpen]);
}
