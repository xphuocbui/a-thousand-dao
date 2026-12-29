/**
 * Extracted TooltipChain lifecycle, RAF `advance(dt)` clock, Settings sync, cross-chain
 * coordination, and async wiki-tooltip resolution helper for `DaoDoScreen.tsx` (`W21-05-03`).
 * Keeps `DaoDoScreen.tsx` comfortably under the 600 LOC ceiling.
 */

import { useEffect, type MutableRefObject } from "react";
import type { SettingsView, TooltipView } from "@ttd/bridge-types";
import { closeAllWindowTooltips } from "../../components/WindowTooltipPortal.js";
import { fetchWindowTooltip, getCachedWindowTooltip } from "../../components/window_runtime.js";
import {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  notifyTooltipChainActivated,
  registerTooltipChain,
  type TooltipChain,
  type TooltipConfig,
  type TooltipHit,
} from "../../tooltip/tooltip_chain.js";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";

export const DAO_TOOLTIP_CHAIN_ID = "dao_do";
export const DAO_TOOLTIP_ACTIVATED_EVENT = "ttd:tooltip-chain-activated";

export interface DaoTooltipPointerHit {
  level: number;
  word: string;
  source: string;
  content: TooltipView | null;
}

export function createEmptyDaoPointerHit(): DaoTooltipPointerHit {
  return { level: -1, word: "", source: "", content: null };
}

/** Extracts `TooltipConfig` fields from a live `SettingsView` (`W21-05-03`). */
export function settingsToTooltipConfig(settings: SettingsView | null | undefined): TooltipConfig {
  if (settings === null || settings === undefined) return {};
  return {
    tooltip_delay: settings.tooltip_delay,
    tooltip_lock_delay: settings.tooltip_lock_delay,
    tooltip_close_grace: settings.tooltip_close_grace,
    tooltip_warm_window: settings.tooltip_warm_window,
    tooltip_depth_max: settings.tooltip_depth_max,
    tooltip_lock: settings.tooltip_lock,
  };
}

/**
 * Pure single-step clock helper for `DaoDoScreen`'s `TooltipChain`.
 * Advances `chain` by clamped `dtSec` and returns `true` when React should re-render.
 */
export function stepDaoTooltipTick(
  chain: TooltipChain<TooltipView>,
  hit: TooltipHit<TooltipView>,
  dtSec: number,
): boolean {
  const prevVer = chain.version;
  const prevProg = chain.progressVersion;
  const clampedDt = Math.min(0.05, Math.max(0, dtSec));
  chain.advance(clampedDt, hit);
  return chain.version !== prevVer || chain.progressVersion !== prevProg;
}

/**
 * Opens an unlocked hover root tooltip on `chain` cleanly so the cursor can leave
 * the canvas node and enter the tooltip card within `grace` without instant `closeAll()`.
 */
export function openDaoHoverTooltipRoot(
  chain: TooltipChain<TooltipView>,
  hit: DaoTooltipPointerHit,
  tip: TooltipView,
  lockCard: boolean,
): boolean {
  if (!lockCard && chain.isLocked()) return false;
  hit.source = tip.key;
  hit.content = tip;
  if (lockCard) {
    hit.level = -1;
    hit.word = "";
    chain.openKeyboard(tip.key, tip);
    return true;
  }
  const existingRoot = chain.levels[0];
  if (existingRoot !== undefined && existingRoot.source === tip.key && !existingRoot.locked) {
    existingRoot.content = tip;
    existingRoot.off = 0;
    return false;
  }
  chain.openKeyboard(tip.key, tip);
  const lvl0 = chain.levels[0];
  if (lvl0 !== undefined) {
    lvl0.locked = false;
    lvl0.keyboard = false;
    lvl0.rest = 0;
    lvl0.off = 0;
  }
  return true;
}

/** Signals competing tooltip chains (`WindowTooltipPortal`, map tooltips) to close via shared coordinator. */
export function notifyDaoTooltipActivated(): void {
  notifyTooltipChainActivated(DAO_TOOLTIP_CHAIN_ID);
  closeAllWindowTooltips();
  if (typeof window !== "undefined" && typeof CustomEvent !== "undefined") {
    window.dispatchEvent(
      new CustomEvent(DAO_TOOLTIP_ACTIVATED_EVENT, { detail: { id: DAO_TOOLTIP_CHAIN_ID } }),
    );
  }
}

/** Creates pointer/word/click handlers wired to a live `TooltipChain<TooltipView>` and shared `pointerHitRef`. */
export function createDaoTooltipHandlers(
  chainRef: MutableRefObject<TooltipChain<TooltipView>>,
  pointerHitRef: MutableRefObject<DaoTooltipPointerHit>,
  onVersion: (nextVersion: number) => void,
  onOpenWiki: (slug: string) => void,
): {
  readonly onPointerLevelChange: (level: number, word: string) => void;
  readonly onPressWord: (level: number, key: string, keyboard: boolean) => void;
  readonly onLevelClick: (level: number, button: number) => void;
} {
  const resolveOrFetch = (key: string): TooltipView | null => {
    const cached = getCachedWindowTooltip(key);
    if (cached !== null) return cached;
    void fetchWindowTooltip(key).then((loaded) => {
      if (loaded === null) return;
      if (chainRef.current.updateLevelContent(key, loaded)) {
        onVersion(chainRef.current.version);
      }
    });
    return {
      key,
      title: key,
      subtitle: "Loading...",
      body_markup: "",
      breakdown: null,
      wiki_slug: null,
    };
  };

  return {
    onPointerLevelChange: (level: number, word: string) => {
      const chain = chainRef.current;
      chain.resolve = resolveOrFetch;
      pointerHitRef.current.level = level;
      pointerHitRef.current.word = word;
      if (level >= 0) {
        pointerHitRef.current.source = "";
        pointerHitRef.current.content = null;
      }
      if (stepDaoTooltipTick(chain, pointerHitRef.current, 0)) {
        onVersion(chain.version + chain.progressVersion * 1e-4);
      }
    },
    onPressWord: (level: number, key: string, keyboard: boolean) => {
      const chain = chainRef.current;
      chain.resolve = resolveOrFetch;
      const outcome = chain.pressWord(level, key, keyboard);
      if (outcome === "wiki") {
        onOpenWiki(key);
      }
      onVersion(chain.version);
    },
    onLevelClick: (level: number, button: number) => {
      const chain = chainRef.current;
      chain.click(button, { level }, false);
      onVersion(chain.version);
    },
  };
}

/**
 * Syncs `SettingsView` into `DaoDoScreen`'s `TooltipChain`, ticks `advance(dt)` in RAF
 * while active, unwinds on Escape, dismisses on outside toolbar click, and closes when
 * another chain activates.
 */
export function useDaoTooltipLifecycle(
  chainRef: MutableRefObject<TooltipChain<TooltipView>>,
  pointerHitRef: MutableRefObject<DaoTooltipPointerHit>,
  settings: SettingsView | null | undefined,
  onSyncVersion: () => void,
): void {
  // Sync live user tooltip settings (`delay`, `lockDelay`, `grace`, `warmWindow`, `depthMax`, `lock`).
  useEffect(() => {
    if (settings === null || settings === undefined) return;
    chainRef.current.configure(settingsToTooltipConfig(settings));
  }, [chainRef, settings]);

  // Tick `chain.advance(dt)` inside RAF while open or hovering a source (idle-safe).
  useEffect(() => {
    if (typeof window === "undefined" || typeof requestAnimationFrame !== "function") return undefined;
    let rafId = 0;
    let lastMs = performance.now();
    const tick = (nowMs: number): void => {
      const dt = Math.min(0.05, Math.max(0.001, (nowMs - lastMs) / 1000));
      lastMs = nowMs;
      const chain = chainRef.current;
      const hit = pointerHitRef.current;
      if (chain.isOpen() || hit.source.length > 0 || hit.level >= 0) {
        if (stepDaoTooltipTick(chain, hit, dt)) {
          onSyncVersion();
        }
      }
      rafId = requestAnimationFrame(tick);
    };
    rafId = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(rafId);
  }, [chainRef, onSyncVersion, pointerHitRef]);

  // Cross-chain coordination + outside-click dismiss (excluding `.ttd-tooltip-popover` and canvas).
  useEffect(() => {
    const unregister = registerTooltipChain(
      DAO_TOOLTIP_CHAIN_ID,
      () => {
        if (chainRef.current.isOpen()) {
          pointerHitRef.current = createEmptyDaoPointerHit();
          chainRef.current.closeAll();
          onSyncVersion();
        }
      },
      () => chainRef.current.isOpen(),
    );
    if (typeof window === "undefined" || typeof document === "undefined") {
      return unregister;
    }
    const onOtherChain = (ev: Event): void => {
      const detail = (ev as CustomEvent<{ readonly id?: string }>).detail;
      if (detail?.id === DAO_TOOLTIP_CHAIN_ID) return;
      if (chainRef.current.isOpen()) {
        pointerHitRef.current = createEmptyDaoPointerHit();
        chainRef.current.closeAll();
        onSyncVersion();
      }
    };
    const onOutsideMouseDown = (ev: MouseEvent): void => {
      const chain = chainRef.current;
      if (!chain.isOpen()) return;
      const target = ev.target;
      if (
        target instanceof Element &&
        (target.closest(".ttd-tooltip-popover") !== null || target.tagName === "CANVAS")
      ) {
        return;
      }
      if (ev.button !== 0 && ev.button !== 1) return;
      const btn = ev.button === 1 ? MOUSE_BUTTON_MIDDLE : MOUSE_BUTTON_LEFT;
      chain.click(btn, pointerHitRef.current, true);
      if (!chain.isOpen()) pointerHitRef.current = createEmptyDaoPointerHit();
      onSyncVersion();
    };
    window.addEventListener(DAO_TOOLTIP_ACTIVATED_EVENT, onOtherChain);
    document.addEventListener("mousedown", onOutsideMouseDown, true);
    return () => {
      unregister();
      window.removeEventListener(DAO_TOOLTIP_ACTIVATED_EVENT, onOtherChain);
      document.removeEventListener("mousedown", onOutsideMouseDown, true);
    };
  }, [chainRef, onSyncVersion, pointerHitRef]);

  // Unwind one tooltip level per Escape press before closing sub-modals or Dao Do.
  useFullScreenEscUnwind(() => {
    const chain = chainRef.current;
    if (!chain.isOpen()) return false;
    chain.closeTop();
    if (!chain.isOpen() || pointerHitRef.current.level >= chain.levels.length) {
      pointerHitRef.current = createEmptyDaoPointerHit();
    }
    onSyncVersion();
    return true;
  });
}
