/**
 * Shared nested `TooltipChain` portal for Wave 3a windows and components.
 *
 * Mounts into `document.body` on demand via `createPortal`, supports nested
 * hover/click/middle-click locking up to depth 5, hands off depth-5 links to
 * the live `wiki` panel, and unwinds one level per `Escape` press.
 */

import { useEffect, useState, type ReactNode } from "react";
import { createPortal } from "react-dom";
import type { TooltipView } from "@ttd/bridge-types";
import { TooltipLayer, type TooltipAnchor } from "../tooltip/TooltipLayer.js";
import { TooltipChain } from "../tooltip/tooltip_chain.js";
import {
  fetchWindowTooltip,
  getCachedWindowTooltip,
  getWindowL10n,
  navigateToWindow,
} from "./window_runtime.js";

const chain = new TooltipChain<TooltipView>();
let portalAnchor: TooltipAnchor = { x: 420, y: 140 };
let pointerHit: { level: number; word: string; source: string; content: TooltipView | null } = {
  level: -1,
  word: "",
  source: "",
  content: null,
};
let clockTimer: number | null = null;
let lastClockMs = 0;
const listeners = new Set<() => void>();
let mountRefCount = 0;

function notify(): void {
  for (const listener of listeners) {
    listener();
  }
}

function makeLoadingTooltip(key: string): TooltipView {
  return {
    key,
    title: key.replace(/[_:/-]+/g, " "),
    subtitle: "Loading...",
    body_markup: "",
    breakdown: null,
    wiki_slug: key,
  };
}

function makeUnavailableTooltip(key: string): TooltipView {
  return {
    key,
    title: key.replace(/[_:/-]+/g, " "),
    subtitle: "Details unavailable",
    body_markup: "",
    breakdown: null,
    wiki_slug: key,
  };
}

function loadAndUpdate(key: string): void {
  void fetchWindowTooltip(key).then((tip) => {
    const resolved = tip ?? makeUnavailableTooltip(key);
    chain.updateLevelContent(key, resolved);
    if (pointerHit.level < 0 && pointerHit.source === key) {
      pointerHit = { ...pointerHit, content: resolved };
    }
    notify();
  });
}

chain.resolve = (key: string): TooltipView | null => {
  const cached = getCachedWindowTooltip(key);
  if (cached !== null) {
    return cached;
  }
  loadAndUpdate(key);
  return makeLoadingTooltip(key);
};

function startClock(): void {
  if (clockTimer !== null || typeof window === "undefined") {
    return;
  }
  lastClockMs = performance.now();
  clockTimer = window.setInterval(() => {
    const nowMs = performance.now();
    const dt = Math.min(0.2, Math.max(0.01, (nowMs - lastClockMs) / 1000));
    lastClockMs = nowMs;
    const prevVersion = chain.version;
    chain.advance(dt, pointerHit);
    if (chain.version !== prevVersion) {
      notify();
    }
  }, 60);
}

function stopClockIfIdle(): void {
  if (mountRefCount <= 0 && clockTimer !== null && typeof window !== "undefined") {
    window.clearInterval(clockTimer);
    clockTimer = null;
  }
}

/** Signals pointer entering an entity/item tooltip trigger. */
export function hoverWindowTooltip(
  key: string,
  x: number,
  y: number,
  inlineFallback?: TooltipView,
): void {
  const cleanKey = key.trim();
  if (cleanKey.length === 0) {
    return;
  }
  portalAnchor = { x, y };
  const initial = inlineFallback ?? getCachedWindowTooltip(cleanKey) ?? makeLoadingTooltip(cleanKey);
  pointerHit = { level: -1, word: "", source: cleanKey, content: initial };
  if (inlineFallback === undefined && getCachedWindowTooltip(cleanKey) === null) {
    loadAndUpdate(cleanKey);
  }
}

/** Signals pointer leaving an entity/item tooltip trigger. */
export function leaveWindowTooltip(): void {
  if (pointerHit.level < 0) {
    pointerHit = { level: -1, word: "", source: "", content: null };
  }
}

/** Opens a keyboard-locked tooltip card immediately (supports nested depth-5 inspection). */
export function openWindowTooltipImmediate(
  key: string,
  x: number,
  y: number,
  inlineFallback?: TooltipView,
): void {
  const cleanKey = key.trim();
  if (cleanKey.length === 0) {
    return;
  }
  portalAnchor = { x, y };
  const initial = inlineFallback ?? getCachedWindowTooltip(cleanKey) ?? makeLoadingTooltip(cleanKey);
  chain.openKeyboard(cleanKey, initial);
  notify();
  if (inlineFallback === undefined && getCachedWindowTooltip(cleanKey) === null) {
    loadAndUpdate(cleanKey);
  }
}

/** Renders the shared `TooltipLayer` portal once per mounted window panel tree. */
export function WindowTooltipPortal(): ReactNode {
  const [, setTick] = useState(0);

  useEffect(() => {
    mountRefCount += 1;
    startClock();
    const onChange = (): void => setTick((t) => t + 1);
    listeners.add(onChange);

    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key === "Escape" && chain.isOpen()) {
        ev.preventDefault();
        ev.stopPropagation();
        chain.closeTop();
        notify();
      }
    };
    window.addEventListener("keydown", onKeyDown, { capture: true });

    return () => {
      listeners.delete(onChange);
      window.removeEventListener("keydown", onKeyDown, { capture: true });
      mountRefCount = Math.max(0, mountRefCount - 1);
      stopClockIfIdle();
    };
  }, []);

  if (typeof document === "undefined") {
    return null;
  }

  return createPortal(
    <TooltipLayer
      chain={chain}
      version={chain.version}
      anchor={portalAnchor}
      l10n={getWindowL10n()}
      onPointerLevelChange={(level, word) => {
        pointerHit = { level, word, source: "", content: null };
      }}
      onPressWord={(level, key, keyboard) => {
        const res = chain.pressWord(level, key, keyboard);
        if (res === "opened") {
          loadAndUpdate(key);
          notify();
        } else if (res === "wiki") {
          chain.closeAll();
          notify();
          navigateToWindow("wiki", key);
        }
      }}
      onLevelClick={(level, button) => {
        chain.click(button, { level }, false);
        notify();
      }}
      onCloseTop={() => {
        chain.closeTop();
        notify();
      }}
      onOpenWiki={(slug) => {
        chain.closeAll();
        notify();
        navigateToWindow("wiki", slug);
      }}
    />,
    document.body,
  );
}
