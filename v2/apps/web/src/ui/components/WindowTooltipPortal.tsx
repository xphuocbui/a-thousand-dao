/**
 * Shared nested `TooltipChain` portal for Wave 3a windows and components.
 *
 * Mounts into `document.body` on demand via `createPortal`, supports nested
 * hover/click/middle-click locking up to depth 5, hands off depth-5 links to
 * the live `wiki` panel, and unwinds one level per `Escape` press.
 */

import { useEffect, useState, useSyncExternalStore, type ReactNode } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import { TooltipLayer, type TooltipAnchor, type TooltipAvoidRect } from "../tooltip/TooltipLayer.js";
import {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  TooltipChain,
  closeAllRegisteredTooltipChains,
  getMostRecentActiveChainId,
  notifyTooltipChainActivated,
  registerTooltipChain,
  type TooltipConfig,
  type TooltipPoint,
} from "../tooltip/tooltip_chain.js";
import { TOOLTIP_CLICKABLE_SELECTOR, collectTriggerAvoidRects, toWireEntityKey } from "../tooltip/tooltip_layout.js";

export { closeAllRegisteredTooltipChains, getMostRecentActiveChainId, notifyTooltipChainActivated, registerTooltipChain };
import { PSEUDO_LOCALE, trUiText } from "../../l10n/index.js";
import {
  fetchWindowTooltip,
  getCachedWindowTooltip,
  getWindowL10n,
  getWindowRuntimeEpoch,
  navigateToWindow,
  useWindowLocale,
} from "./window_runtime.js";

const WINDOW_TOOLTIP_CHAIN_ID = "window";
const chain = new TooltipChain<TooltipView>();
let portalAnchor: TooltipAnchor = { x: 420, y: 140 };
let activeTriggerEl: Element | null = null;
let portalAvoidRects: readonly TooltipAvoidRect[] = [];
let pointerHit: { level: number; word: string; source: string; content: TooltipView | null; inSafeTriangle?: boolean } = {
  level: -1,
  word: "",
  source: "",
  content: null,
  inSafeTriangle: false,
};
/** Where the pointer left the open root card's trigger (`point` unknown when the host passed no event). */
let triggerExit: { readonly source: string; readonly point: TooltipPoint | undefined } | null = null;
let clockTimer: number | null = null;
let lastClockMs = 0;
const listeners = new Set<() => void>();
const ownerListeners = new Set<() => void>();
const mountedOwners = new Set<symbol>();

function getCurrentOwner(): symbol | null {
  const first = mountedOwners.values().next();
  return first.done ? null : first.value;
}

function notifyOwners(): void {
  for (const listener of ownerListeners) {
    listener();
  }
}

/** Syncs live user tooltip timing/depth/lock settings into the shared window tooltip chain. */
export function configureWindowTooltipChain(cfg: TooltipConfig): void {
  chain.configure(cfg);
}

function notify(): void {
  for (const listener of listeners) {
    listener();
  }
}

function resolvePortalLang() {
  const loc = getWindowL10n().activeLocale();
  if (loc === "vi" || loc === "zh_CN" || loc === PSEUDO_LOCALE) {
    return loc;
  }
  return "en";
}

function makeLoadingTooltip(key: string): TooltipView & { readonly loading: true } {
  const loc = getWindowL10n();
  const lang = resolvePortalLang();
  return {
    key,
    title: key.replace(/[_:/-]+/g, " "),
    subtitle: trUiText(lang, "Loading...", "Đang tải...", "加载中...", loc),
    body_markup: "",
    breakdown: null,
    wiki_slug: null,
    loading: true,
  };
}

function makeUnavailableTooltip(key: string): TooltipView & { readonly loading: false } {
  const loc = getWindowL10n();
  const lang = resolvePortalLang();
  return {
    key,
    title: key.replace(/[_:/-]+/g, " "),
    subtitle: trUiText(lang, "Details unavailable", "Chưa có chi tiết", "暂无详情", loc),
    body_markup: "",
    breakdown: null,
    wiki_slug: null,
    loading: false,
  };
}

function resetPointerHit(): void {
  activeTriggerEl = null;
  triggerExit = null;
  portalAvoidRects = [];
  pointerHit = { level: -1, word: "", source: "", content: null, inSafeTriangle: false };
}

/** Exposes current portal avoidRects for Wave 22 unit tests (`W22-WEB-P1-05`). */
export function getWindowTooltipAvoidRects(): readonly TooltipAvoidRect[] {
  return portalAvoidRects;
}

/**
 * Unmount watchdog: immediately clears orphaned `pointerHit.source` and closes
 * unlocked tooltips when their hovered trigger disconnects without `onMouseLeave` (`W22-WEB-P1-05`).
 */
export function checkWindowTooltipTriggerConnected(): boolean {
  if (activeTriggerEl !== null && !activeTriggerEl.isConnected) {
    const prevSource = pointerHit.source || chain.levels[0]?.source || "";
    activeTriggerEl = null;
    if (pointerHit.level < 0) {
      portalAvoidRects = [];
      pointerHit = { level: -1, word: "", source: "", content: null, inSafeTriangle: false };
    }
    if (!chain.isLocked() && prevSource.length > 0) {
      chain.sourceGone(prevSource);
      notify();
    }
    return false;
  }
  return true;
}

/** Exposes current pointerHit snapshot for Wave 15 unit tests (`RC15-8A-P1-10`). */
export function getWindowTooltipPointerHit(): { readonly level: number; readonly word: string; readonly source: string } {
  return { level: pointerHit.level, word: pointerHit.word, source: pointerHit.source };
}

/** Exposes current portal anchor coordinates for unit tests (`RC16-8A-P1-05`). */
export function getWindowTooltipAnchor(): TooltipAnchor {
  return { ...portalAnchor };
}

/**
 * Exit point of the open root card's trigger for the safe corridor: `null` while the pointer is
 * still on that trigger, `undefined` when the exit position is not known.
 */
export function getWindowTooltipTriggerExit(): TooltipPoint | null | undefined {
  const root = chain.levels[0]?.source;
  if (root === undefined || (pointerHit.level < 0 && pointerHit.source === root)) return null;
  return triggerExit?.source === root ? triggerExit.point : undefined;
}

/** Records whether the pointer is inside the safe corridor (called by `TooltipLayer` and unit tests). */
export function setWindowTooltipSafeCorridor(inCorridor: boolean): void {
  pointerHit = { ...pointerHit, inSafeTriangle: inCorridor };
}

function readPointerPoint(ev: object | undefined): TooltipPoint | undefined {
  if (ev === undefined || !("clientX" in ev) || !("clientY" in ev)) return undefined;
  const { clientX, clientY } = ev;
  return typeof clientX === "number" && typeof clientY === "number" ? { x: clientX, y: clientY } : undefined;
}

/** Updates pointerHit level directly (shared with TooltipLayer hover handlers & tests). */
export function setWindowTooltipPointerLevel(level: number, word = ""): void {
  pointerHit = { level, word, source: "", content: null, inSafeTriangle: false };
}

function loadAndUpdate(key: string): void {
  const startEpoch = getWindowRuntimeEpoch().worldResetEpoch;
  void fetchWindowTooltip(toWireEntityKey(key)).then((tip) => {
    if (getWindowRuntimeEpoch().worldResetEpoch !== startEpoch) return;
    const resolved = tip ?? makeUnavailableTooltip(key);
    chain.updateLevelContent(key, resolved);
    if (pointerHit.level < 0 && pointerHit.source === key) {
      pointerHit = { ...pointerHit, content: resolved };
    }
    notify();
  });
}

chain.resolve = (key: string): TooltipView | null => {
  const cached = getCachedWindowTooltip(toWireEntityKey(key));
  if (cached !== null) {
    return cached;
  }
  loadAndUpdate(key);
  return makeLoadingTooltip(key);
};

/** Advances the shared `WindowTooltipPortal` chain by `dt` seconds (for isolated unit tests). */
export function advanceWindowTooltipForTest(dt: number): void {
  checkWindowTooltipTriggerConnected();
  const prevVersion = chain.version;
  chain.advance(dt, pointerHit);
  if (chain.version !== prevVersion) {
    notify();
  }
}

function startClock(): void {
  if (clockTimer !== null || typeof window === "undefined") {
    return;
  }
  lastClockMs = performance.now();
  clockTimer = window.setInterval(() => {
    const nowMs = performance.now();
    const dt = Math.min(0.2, Math.max(0.01, (nowMs - lastClockMs) / 1000));
    lastClockMs = nowMs;
    checkWindowTooltipTriggerConnected();
    const wasOpen = chain.isOpen();
    const prevVersion = chain.version;
    chain.advance(dt, pointerHit);
    if (!wasOpen && chain.isOpen()) {
      notifyTooltipChainActivated(WINDOW_TOOLTIP_CHAIN_ID);
    }
    if (chain.version !== prevVersion) {
      notify();
    }
  }, 60);
}

function stopClockIfIdle(): void {
  if (mountedOwners.size <= 0 && clockTimer !== null && typeof window !== "undefined") {
    window.clearInterval(clockTimer);
    clockTimer = null;
  }
}

/** Signals pointer entering an entity/item tooltip trigger (no-op while chain is locked, `RC16-8A-P1-05`). */
export function hoverWindowTooltip(
  key: string,
  x: number,
  y: number,
  inlineFallback?: TooltipView,
  triggerEl?: Element | null,
): void {
  if (chain.isLocked()) {
    return;
  }
  const cleanKey = key.trim();
  if (cleanKey.length === 0) {
    return;
  }
  portalAnchor = { x, y };
  activeTriggerEl = triggerEl ?? null;
  portalAvoidRects = collectTriggerAvoidRects(activeTriggerEl);
  const initial = inlineFallback ?? getCachedWindowTooltip(toWireEntityKey(cleanKey)) ?? makeLoadingTooltip(cleanKey);
  const rootSource = chain.levels[0]?.source;
  if (rootSource === undefined || rootSource === cleanKey) triggerExit = null;
  // A sibling crossed inside the corridor keeps the flag, so the clock cannot treat it as a fresh hover.
  const inSafeTriangle =
    rootSource !== undefined && rootSource !== cleanKey && pointerHit.inSafeTriangle === true;
  pointerHit = { level: -1, word: "", source: cleanKey, content: initial, inSafeTriangle };
  if (inlineFallback === undefined && getCachedWindowTooltip(toWireEntityKey(cleanKey)) === null) {
    loadAndUpdate(cleanKey);
  }
}

/**
 * Signals pointer (or focus) leaving an entity/item tooltip trigger. Pass the `mouseleave` event so
 * the safe corridor starts at the exact exit point.
 */
export function leaveWindowTooltip(ev?: object): void {
  if (pointerHit.level < 0) {
    if (pointerHit.source.length > 0 && pointerHit.source === chain.levels[0]?.source) {
      triggerExit = { source: pointerHit.source, point: readPointerPoint(ev) };
    }
    activeTriggerEl = null;
    pointerHit = { level: -1, word: "", source: "", content: null, inSafeTriangle: pointerHit.inSafeTriangle === true };
  }
}

/** Opens a keyboard-locked tooltip card immediately (supports nested depth-5 inspection). */
export function openWindowTooltipImmediate(
  key: string,
  x: number,
  y: number,
  inlineFallback?: TooltipView,
  triggerEl?: Element | null,
): void {
  const cleanKey = key.trim();
  if (cleanKey.length === 0) {
    return;
  }
  portalAnchor = { x, y };
  activeTriggerEl = triggerEl ?? null;
  portalAvoidRects = collectTriggerAvoidRects(activeTriggerEl);
  const initial = inlineFallback ?? getCachedWindowTooltip(toWireEntityKey(cleanKey)) ?? makeLoadingTooltip(cleanKey);
  notifyTooltipChainActivated(WINDOW_TOOLTIP_CHAIN_ID);
  chain.openKeyboard(cleanKey, initial);
  notify();
  if (inlineFallback === undefined && getCachedWindowTooltip(toWireEntityKey(cleanKey)) === null) {
    loadAndUpdate(cleanKey);
  }
}

/** Returns whether the shared `WindowTooltipPortal` chain currently has an open tooltip. */
export function isWindowTooltipOpen(): boolean {
  return chain.isOpen();
}

/** Returns whether the shared `WindowTooltipPortal` chain is currently locked. */
export function isWindowTooltipLocked(): boolean {
  return chain.isLocked();
}

/** Unwinds one level from the shared `WindowTooltipPortal` chain (used by `EscRouter`). */
export function closeWindowTooltipTop(): void {
  if (chain.isOpen()) {
    chain.closeTop();
    if (!chain.isOpen() || pointerHit.level >= chain.levels.length) {
      resetPointerHit();
    }
    notify();
  }
}

/** Closes all levels in the shared `WindowTooltipPortal` chain (e.g. when a modal dismisses). */
export function closeAllWindowTooltips(): void {
  resetPointerHit();
  if (chain.isOpen()) {
    chain.closeAll();
    notify();
  }
}

/** Returns the active level-0 tooltip source key when open (`null` when closed), for `aria-describedby`. */
export function useActiveWindowTooltipRootKey(): string | null {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
    () => (chain.levels.length > 0 ? (chain.levels[0]?.source ?? null) : null),
    () => null,
  );
}

/** Renders the shared `TooltipLayer` portal once per app (duplicate mounts hand off ownership cleanly, `RC8A-P2-18`). */
export function WindowTooltipPortal(): ReactNode {
  useWindowLocale();
  const [, setTick] = useState(0);
  const [ownerToken] = useState<symbol>(() => Symbol("window-tooltip-portal"));
  const [isOwner, setIsOwner] = useState<boolean>(() => mountedOwners.size === 0);

  useEffect(() => {
    mountedOwners.add(ownerToken);
    startClock();
    const unregisterChain = registerTooltipChain(
      WINDOW_TOOLTIP_CHAIN_ID,
      closeAllWindowTooltips,
      isWindowTooltipOpen,
    );
    const syncOwner = (): void => {
      setIsOwner(getCurrentOwner() === ownerToken);
    };
    ownerListeners.add(syncOwner);
    notifyOwners();

    const onChange = (): void => setTick((t) => t + 1);
    listeners.add(onChange);

    const onShellNav = (): void => {
      closeAllRegisteredTooltipChains();
      resetPointerHit();
    };
    if (typeof window !== "undefined") {
      window.addEventListener("ttd:shell-nav", onShellNav);
    }

    return () => {
      if (typeof window !== "undefined") {
        window.removeEventListener("ttd:shell-nav", onShellNav);
      }
      listeners.delete(onChange);
      ownerListeners.delete(syncOwner);
      mountedOwners.delete(ownerToken);
      if (mountedOwners.size === 0) {
        unregisterChain();
        resetPointerHit();
      }
      notifyOwners();
      stopClockIfIdle();
    };
  }, [ownerToken]);

  // Attach capture outside-click / middle-click listener ONLY on the single active owner (`RC8A-P1-08`, `RC8A-P2-18`).
  useEffect(() => {
    if (!isOwner || typeof document === "undefined" || typeof window === "undefined") {
      return undefined;
    }
    let swallowCleanup: (() => void) | null = null;
    const clearSwallow = (): void => {
      if (swallowCleanup !== null) {
        swallowCleanup();
        swallowCleanup = null;
      }
    };

    const onOutsideMouseDown = (ev: MouseEvent): void => {
      if (!chain.isOpen()) return;
      const target = ev.target;
      if (target instanceof Element && target.closest(".ttd-tooltip-popover") !== null) {
        return;
      }
      if (ev.button !== 0 && ev.button !== 1) {
        return;
      }
      const btn = ev.button === 1 ? MOUSE_BUTTON_MIDDLE : MOUSE_BUTTON_LEFT;
      const sourceClickable =
        target instanceof Element &&
        target.closest(TOOLTIP_CLICKABLE_SELECTOR) !== null;
      // `chain.click` decides: clickable triggers dismiss and act, other triggers lock their card.
      const consumed = chain.click(btn, pointerHit, sourceClickable);
      if (!chain.isOpen()) {
        resetPointerHit();
      }
      notify();
      if (consumed) {
        ev.preventDefault();
        ev.stopPropagation();
        clearSwallow();
        const swallowEventType = ev.button === 1 ? "auxclick" : "click";
        let postUpTimer: number | null = null;
        const swallow = (clickEv: MouseEvent): void => {
          clickEv.preventDefault();
          clickEv.stopPropagation();
          clearSwallow();
        };
        const onMouseUp = (): void => {
          if (postUpTimer !== null) window.clearTimeout(postUpTimer);
          postUpTimer = window.setTimeout(clearSwallow, 0);
        };
        const safetyTimer = window.setTimeout(clearSwallow, 2000);
        document.addEventListener(swallowEventType, swallow, true);
        window.addEventListener("mouseup", onMouseUp, { capture: true, once: true });
        swallowCleanup = () => {
          window.clearTimeout(safetyTimer);
          if (postUpTimer !== null) window.clearTimeout(postUpTimer);
          document.removeEventListener(swallowEventType, swallow, true);
          window.removeEventListener("mouseup", onMouseUp, true);
        };
      }
    };
    document.addEventListener("mousedown", onOutsideMouseDown, true);
    return () => {
      clearSwallow();
      document.removeEventListener("mousedown", onOutsideMouseDown, true);
    };
  }, [isOwner]);

  if (!isOwner || typeof document === "undefined") {
    return null;
  }

  return (
    <TooltipLayer
      chain={chain}
      version={chain.version}
      anchor={portalAnchor}
      avoidRects={portalAvoidRects}
      l10n={getWindowL10n()}
      idPrefix="ttd-win-tooltip-card"
      onPointerLevelChange={(level, word) => {
        setWindowTooltipPointerLevel(level, word);
      }}
      onSafeTriangleChange={setWindowTooltipSafeCorridor}
      getTriggerExit={getWindowTooltipTriggerExit}
      onPressWord={(level, key, keyboard) => {
        const res = chain.pressWord(level, key, keyboard);
        if (res === "opened") {
          // `chain.pressWord` invokes `chain.resolve(key)` which already triggers `loadAndUpdate(key)`.
          notify();
        } else if (res === "wiki") {
          closeAllWindowTooltips();
          navigateToWindow("wiki", key);
        }
      }}
      onLevelClick={(level, button) => {
        chain.click(button, { level }, false);
        notify();
      }}
      onCloseTop={() => {
        closeWindowTooltipTop();
      }}
      onCloseAll={() => {
        closeAllWindowTooltips();
      }}
      onOpenWiki={(slug) => {
        closeAllWindowTooltips();
        navigateToWindow("wiki", slug);
      }}
    />
  );
}
