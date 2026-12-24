/**
 * Global keyboard router handling `EscRouter` unwind priority, `F1` Wiki
 * suspend/resume, `Q`/`F2` tooltip inspection, and single-letter window hotkeys.
 */

import { useEffect, type Dispatch, type MutableRefObject } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import {
  handleEscapeBlurFirst,
  isImeComposingEvent,
  isTextInputActive,
  shouldSuppressHotkey,
} from "../input/index.js";
import { routeEsc } from "../shell/esc_router.js";
import {
  isHostedFullScreenKind,
  type FullScreenHostAction,
  type FullScreenHostState,
} from "../shell/full_screen_host.js";
import { overlayRegistry } from "../shell/overlay_registry.js";
import { SHELL_WINDOW_HOTKEYS } from "../shell/ShellWindowHosts.js";
import { windowRegistry } from "../shell/window_registry.js";
import type { WindowHostAction, WindowHostState } from "../shell/window_host.js";
import type { TooltipChain } from "../tooltip/tooltip_chain.js";
import type { ActiveOverlayEntry } from "./use_world_session.js";

export interface UseShellHotkeysArgs {
  readonly tooltipChainRef: MutableRefObject<TooltipChain<TooltipView>>;
  readonly activeOverlays: readonly ActiveOverlayEntry[];
  readonly settingsOpen: boolean;
  readonly lensMenuOpen: boolean;
  readonly observerRunning: boolean;
  readonly selectedProvId: number;
  readonly windowState: WindowHostState;
  readonly fullScreenState: FullScreenHostState;
  readonly dispatchWindow: Dispatch<WindowHostAction>;
  readonly dispatchFullScreen: Dispatch<FullScreenHostAction>;
  readonly closeOverlay: (id?: string) => void;
  readonly openOverlay: (id: string) => void;
  readonly setSettingsOpen: (open: boolean) => void;
  readonly setLensMenuOpen: (open: boolean) => void;
  readonly setObserverRunning: (running: boolean) => void;
  readonly loadTooltip: (key: string) => Promise<TooltipView | null>;
  readonly bumpTooltip: () => void;
}

/** Attaches the single global `keydown` handler governing shell navigation & Escape unwind. */
export function useShellHotkeys({
  tooltipChainRef,
  activeOverlays,
  settingsOpen,
  lensMenuOpen,
  observerRunning,
  selectedProvId,
  windowState,
  fullScreenState,
  dispatchWindow,
  dispatchFullScreen,
  closeOverlay,
  openOverlay,
  setSettingsOpen,
  setLensMenuOpen,
  setObserverRunning,
  loadTooltip,
  bumpTooltip,
}: UseShellHotkeysArgs): void {
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      const overlayIds = activeOverlays.map((o) => o.id);
      const hasModalOverlay = overlayRegistry.hasOpenLayer(overlayIds, "modal");
      const hasZ7Overlay = overlayRegistry.hasOpenLayer(overlayIds, "z7");
      if (ev.key === "Escape") {
        const activeEl = document.activeElement;
        const isNonTextInput =
          !isImeComposingEvent(ev) &&
          activeEl instanceof HTMLInputElement &&
          (activeEl.type === "range" ||
            activeEl.type === "checkbox" ||
            activeEl.type === "radio" ||
            activeEl.type === "button");
        const outcome = routeEsc({
          modal_open: settingsOpen || lensMenuOpen || hasModalOverlay,
          text_input_active: isNonTextInput ? false : isTextInputActive(ev),
          tooltip_open: tooltipChainRef.current.isOpen(),
          running: observerRunning,
          panel_open: windowState.visible,
          z7_open: fullScreenState.visible || hasZ7Overlay,
          focus: tooltipChainRef.current.isLocked() ? "tooltip" : "",
        });
        if (outcome === "modal") {
          if (hasModalOverlay) {
            const topModal = [...activeOverlays]
              .reverse()
              .find((o) => overlayRegistry.get(o.id)?.zLayer === "modal");
            if (topModal !== undefined) closeOverlay(topModal.id);
          } else {
            setSettingsOpen(false);
            setLensMenuOpen(false);
          }
        } else if (outcome === "tooltip") {
          tooltipChainRef.current.closeTop();
          bumpTooltip();
        } else if (outcome === "stop") {
          setObserverRunning(false);
        } else if (outcome === "panel") {
          const closingWiki = windowState.history[windowState.at]?.kind === "wiki";
          dispatchWindow({ type: "close" });
          if (closingWiki && fullScreenState.wikiSuspendedFull) {
            dispatchFullScreen({ type: "resume_from_wiki" });
          }
        } else if (outcome === "z7") {
          if (hasZ7Overlay) {
            const topZ7 = [...activeOverlays]
              .reverse()
              .find((o) => overlayRegistry.get(o.id)?.zLayer === "z7");
            if (topZ7 !== undefined) closeOverlay(topZ7.id);
          } else {
            dispatchFullScreen({ type: "escape" });
          }
        } else if (outcome === "text_blur") {
          handleEscapeBlurFirst(ev);
        } else if (outcome === "menu") {
          openOverlay("game_menu");
        }
        return;
      }
      if (ev.key === "F1" && !ev.isComposing && ev.keyCode !== 229) {
        ev.preventDefault();
        if (fullScreenState.visible) {
          dispatchFullScreen({ type: "suspend_for_wiki", wikiOpened: true });
        }
        dispatchWindow({ type: "push", kind: "wiki", title: "Wiki" });
        return;
      }
      if (shouldSuppressHotkey(ev) || ev.ctrlKey || ev.metaKey || ev.altKey || ev.repeat) {
        return;
      }
      if ((ev.key === "q" || ev.key === "Q" || ev.key === "F2") && selectedProvId > 0) {
        ev.preventDefault();
        const key = `v${selectedProvId}`;
        void loadTooltip(key).then((tip) => {
          if (tip !== null) {
            tooltipChainRef.current.openKeyboard(key, tip);
            bumpTooltip();
          }
        });
        return;
      }
      if (ev.key.length === 1) {
        const lowerKey = ev.key.toLowerCase();
        const matchedOverlay = overlayRegistry.findByHotkey(lowerKey);
        if (matchedOverlay !== null) {
          ev.preventDefault();
          if (activeOverlays.some((o) => o.id === matchedOverlay.id)) {
            closeOverlay(matchedOverlay.id);
          } else {
            openOverlay(matchedOverlay.id);
          }
          return;
        }
        const matchedWindow = SHELL_WINDOW_HOTKEYS[lowerKey];
        if (matchedWindow !== undefined) {
          ev.preventDefault();
          void windowRegistry.loadByKind(matchedWindow.kind).then((loaded) => {
            if (loaded === null) return;
            if (loaded.surface === "full_screen" && isHostedFullScreenKind(loaded.kind)) {
              if (fullScreenState.visible && fullScreenState.active?.kind === loaded.kind) {
                dispatchFullScreen({ type: "request_back" });
              } else {
                dispatchFullScreen({ type: "open", kind: loaded.kind });
              }
            } else {
              if (fullScreenState.wikiSuspendedFull) {
                dispatchFullScreen({
                  type: "dismiss_suspended_for_window",
                  windowKind: loaded.kind,
                });
              }
              dispatchWindow({ type: "push", kind: loaded.kind, title: matchedWindow.label });
            }
          });
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [
    activeOverlays,
    bumpTooltip,
    closeOverlay,
    dispatchFullScreen,
    dispatchWindow,
    fullScreenState.active?.kind,
    fullScreenState.visible,
    fullScreenState.wikiSuspendedFull,
    lensMenuOpen,
    loadTooltip,
    observerRunning,
    openOverlay,
    selectedProvId,
    setLensMenuOpen,
    setObserverRunning,
    setSettingsOpen,
    settingsOpen,
    tooltipChainRef,
    windowState.at,
    windowState.history,
    windowState.visible,
  ]);
}
