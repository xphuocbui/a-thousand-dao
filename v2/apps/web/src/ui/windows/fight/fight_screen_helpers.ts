/**
 * Pure & DOM helpers extracted from `FightScreen.tsx` so it stays well below
 * the 600 LOC ceiling (`RC508-P1-18`, `RC508-P1-19`, `RC507-P1-17`, `RC507-P3-18`).
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import type { CSSProperties } from "react";
import type { WebGLHost } from "../../../render/webgl_host.js";
import type { FightFrameState } from "../../../render/fight/vfx_timeline.js";

export const FIGHT_ROOT_STYLE: CSSProperties = {
  position: "absolute", inset: 0, zIndex: 1, display: "flex", flexDirection: "column",
  backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-bone)", fontFamily: "var(--ttd-font-body)",
};

export const FIGHT_DUEL_STRIP_STYLE: CSSProperties = {
  height: 30, flexShrink: 0, display: "flex", alignItems: "center", gap: 8, padding: "0 10px",
  backgroundColor: "var(--ttd-lacquer-bg)", borderBottom: "1px solid var(--ttd-brass-line)", zIndex: 20,
};

export const FIGHT_STAGE_WRAP_STYLE: CSSProperties = { flex: 1, minHeight: 220, position: "relative", overflow: "hidden" };

export const FIGHT_DEFEATED_STAMP_STYLE: CSSProperties = {
  position: "absolute", bottom: "20%", transform: "translateX(-50%)", padding: "4px 12px", borderRadius: 2,
  backgroundColor: "var(--ttd-crimson-lacquer)", border: "1.5px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, letterSpacing: "0.14em",
  boxShadow: "0 4px 14px var(--ttd-shadow)", zIndex: 13, pointerEvents: "none",
};

/** Computes floating damage number inline CSS from evaluated frame state. */
export function floatingNumberStyle(fn: FightFrameState["floatingNumbers"][number]): CSSProperties {
  return {
    position: "absolute",
    left: `${(Math.min(0.86, Math.max(0.14, fn.screenX01)) * 100).toFixed(1)}%`,
    top: `${Math.min(72, Math.max(12, fn.screenY01 * 88))}%`,
    transform: `translate(-50%, -50%) scale(${fn.scale * 1.15})`,
    opacity: fn.opacity,
    fontFamily: "var(--ttd-font-heading)",
    fontWeight: 700,
    fontSize: fn.kind === "ko" ? "var(--ttd-text-title)" : "var(--ttd-text-heading)",
    color:
      fn.kind === "heal"
        ? "var(--ttd-jade)"
        : fn.kind === "evade"
          ? "var(--ttd-player-wood)"
          : fn.kind === "ward" || fn.kind === "status"
            ? "var(--ttd-amber-wood)"
            : "var(--ttd-cinnabar-light)",
    textShadow: "0 2px 6px var(--ttd-recess), 0 0 2px var(--ttd-recess)",
  };
}

/** Reads initial colorblind dataset flag from `<html>` when available. */
export function readInitialColorblind(): boolean {
  if (typeof document === "undefined") return false;
  return document.documentElement.dataset["colorblind"] === "true";
}

/** Reads initial reduced-motion preference from dataset or `matchMedia`. */
export function readInitialReducedMotion(): boolean {
  if (typeof document !== "undefined" && document.documentElement.dataset["reducedMotion"] === "true") {
    return true;
  }
  return (
    typeof window !== "undefined" &&
    typeof window.matchMedia === "function" &&
    window.matchMedia("(prefers-reduced-motion: reduce)").matches
  );
}

/** Subscribes to live `data-colorblind` / `data-reduced-motion` dataset edits while FightScreen is open (`RC8B-P2-05`). */
export function observeDocumentA11yFlags(
  onColorblind: (next: boolean) => void,
  onReducedMotion?: (next: boolean) => void,
): () => void {
  if (typeof document === "undefined" || typeof MutationObserver === "undefined") {
    return () => undefined;
  }
  const root = document.documentElement;
  let lastColorblind = root.dataset["colorblind"] === "true";
  let lastReducedMotion = root.dataset["reducedMotion"] === "true";
  const observer = new MutationObserver((records) => {
    for (const rec of records) {
      if (rec.attributeName === "data-colorblind") {
        const next = root.dataset["colorblind"] === "true";
        if (next !== lastColorblind) {
          lastColorblind = next;
          onColorblind(next);
        }
      } else if (rec.attributeName === "data-reduced-motion" && onReducedMotion !== undefined) {
        const next = root.dataset["reducedMotion"] === "true";
        if (next !== lastReducedMotion) {
          lastReducedMotion = next;
          onReducedMotion(next);
        }
      }
    }
  });
  observer.observe(root, {
    attributes: true,
    attributeFilter: onReducedMotion !== undefined ? ["data-colorblind", "data-reduced-motion"] : ["data-colorblind"],
  });
  return () => observer.disconnect();
}

/** Returns true when a modal/dialog sits above `FightScreen` so playback hotkeys stay scoped. */
export function hasBlockingFightOverlay(): boolean {
  if (typeof document === "undefined") return false;
  return (
    document.querySelector(
      '[role="dialog"], [role="alertdialog"], [data-testid="settings-modal"], [data-testid="overlay-game_menu"], [data-testid="overlay-event_modal"]',
    ) !== null
  );
}

/**
 * Defers map remount across direct Fight <-> Dao Do switches so swapping full-screen
 * WebGL scenes does not mount and immediately dispose the campaign map.
 */
export function scheduleFightMapRemount(webglHost: WebGLHost): void {
  queueMicrotask(() => {
    if (webglHost.stats().mounted) return;
    if (document.querySelector('[data-testid="fight-screen"], [data-testid="dao-do-screen"]') !== null) {
      return;
    }
    const mapStage = document.querySelector<HTMLElement>('[data-testid="webgl-stage"]');
    if (mapStage !== null && !webglHost.stats().mounted) webglHost.attach(mapStage);
    if (!webglHost.stats().mounted) {
      (window as { __ttdMapControls?: { mountMap: () => unknown } }).__ttdMapControls?.mountMap();
    }
  });
}
