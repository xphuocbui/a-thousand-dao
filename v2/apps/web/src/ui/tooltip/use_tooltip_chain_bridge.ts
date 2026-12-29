/**
 * Reusable coordination & outside-click dismiss bridge for standalone `TooltipChain`
 * hosts (such as the campaign map chain in `App.tsx`, `W21-02-01`).
 *
 * Pure TypeScript (zero JSX) so Node unit tests and React hosts can import it directly.
 */

import { useEffect, useRef, type MutableRefObject } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  isPointInSafeTriangle,
  registerTooltipChain,
  type TooltipChain,
  type TooltipLevel,
  type TooltipPoint,
} from "./tooltip_chain.js";
import { TOOLTIP_CLICKABLE_SELECTOR, type TooltipAnchor } from "./tooltip_layout.js";

export interface TooltipPointerState {
  level: number;
  word: string;
  source: string;
  content: TooltipView | null;
  inSafeTriangle?: boolean;
}

export interface SafeCorridorState {
  readonly apex: TooltipPoint;
  readonly targetIdx: number;
}

/** Milliseconds a motionless pointer may hold a card open from inside the corridor. */
export const SAFE_CORRIDOR_REST_MS = 400;

/**
 * Picks the corridor apex for the root card. `exit` is what the host reports: a point (where the
 * pointer left the trigger), `null` (still on the trigger, so no corridor) or `undefined` (host
 * does not track exits, so the last pointer position outside the corridor is used).
 */
export function resolveRootCorridorApex(
  exit: TooltipPoint | null | undefined,
  lastOutside: TooltipPoint,
): TooltipPoint | null {
  return exit === undefined ? lastOutside : exit;
}

/**
 * Tracks diagonal safe-triangle pointer transit from a trigger into the root card, and from a
 * word or parent card into its child card, reporting to `onSafeTriangleChange` (`W21-02-05`).
 *
 * `true` is reported on every move, because hosts rebuild their pointer state on hover and leave
 * and would otherwise lose the flag mid-corridor.
 */
export function useTooltipSafeTriangle(
  isOpen: boolean,
  anchor: TooltipAnchor,
  levels: readonly TooltipLevel<TooltipView>[],
  cardRefs: MutableRefObject<Map<number, HTMLElement>>,
  safeCorridorRef: MutableRefObject<SafeCorridorState | null>,
  onSafeTriangleChange?: (inCorridor: boolean) => void,
  getTriggerExit?: () => TooltipPoint | null | undefined,
): void {
  const inSafeRef = useRef(false);
  const onChangeRef = useRef(onSafeTriangleChange);
  onChangeRef.current = onSafeTriangleChange;
  const getExitRef = useRef(getTriggerExit);
  getExitRef.current = getTriggerExit;

  useEffect(() => {
    const setSafe = (next: boolean): void => {
      if (next || inSafeRef.current) {
        inSafeRef.current = next;
        onChangeRef.current?.(next);
      }
    };
    if (!isOpen || typeof window === "undefined") {
      safeCorridorRef.current = null;
      setSafe(false);
      return undefined;
    }
    let lastOutside: TooltipPoint = anchor;
    let restTimer: number | null = null;
    const clearRest = (): void => {
      if (restTimer !== null) window.clearTimeout(restTimer);
      restTimer = null;
    };
    const onMouseMove = (ev: globalThis.MouseEvent): void => {
      clearRest();
      const pt: TooltipPoint = { x: ev.clientX, y: ev.clientY };
      let corridor = safeCorridorRef.current;
      if (corridor === null && levels.length === 1 && !(levels[0]?.locked ?? false)) {
        const apex = resolveRootCorridorApex(getExitRef.current?.(), lastOutside);
        corridor = apex === null ? null : { apex, targetIdx: 0 };
      }
      const rect = corridor === null ? undefined : cardRefs.current.get(corridor.targetIdx)?.getBoundingClientRect();
      const inside = corridor !== null && rect !== undefined && isPointInSafeTriangle(pt, corridor.apex, rect);
      if (!inside) {
        safeCorridorRef.current = null;
        lastOutside = pt;
      } else {
        restTimer = window.setTimeout(() => setSafe(false), SAFE_CORRIDOR_REST_MS);
      }
      setSafe(inside);
    };
    const onPointerGone = (): void => {
      clearRest();
      setSafe(false);
    };
    window.addEventListener("mousemove", onMouseMove, { passive: true });
    window.addEventListener("blur", onPointerGone);
    document.documentElement.addEventListener("mouseleave", onPointerGone);
    return () => {
      window.removeEventListener("mousemove", onMouseMove);
      window.removeEventListener("blur", onPointerGone);
      document.documentElement.removeEventListener("mouseleave", onPointerGone);
      onPointerGone();
    };
  }, [anchor, cardRefs, isOpen, levels, safeCorridorRef]);
}

/**
 * Registers a `TooltipChain` under `chainId` in the cross-chain coordinator and
 * attaches a capture-phase `document` `mousedown` listener dismissing locked tooltips
 * on outside clicks (including HUD buttons) while swallowing the dismissing click.
 */
export function useTooltipChainBridge(
  chainId: string,
  chainRef: MutableRefObject<TooltipChain<TooltipView>>,
  pointerHitRef: MutableRefObject<TooltipPointerState>,
  bumpTooltip: () => void,
): void {
  useEffect(() => {
    return registerTooltipChain(
      chainId,
      () => {
        pointerHitRef.current = { level: -1, word: "", source: "", content: null, inSafeTriangle: false };
        if (chainRef.current.isOpen()) {
          chainRef.current.closeAll();
          bumpTooltip();
        }
      },
      () => chainRef.current.isOpen(),
    );
  }, [bumpTooltip, chainId, chainRef, pointerHitRef]);

  useEffect(() => {
    if (typeof document === "undefined" || typeof window === "undefined") {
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
      const chain = chainRef.current;
      if (!chain.isOpen()) return;
      const target = ev.target;
      if (target instanceof Element && target.closest(".ttd-tooltip-popover") !== null) {
        return;
      }
      if (ev.button !== 0 && ev.button !== 1) {
        return;
      }
      // Let unlocked canvas province clicks flow to `onProvinceClick` to inspect the clicked province.
      if (target instanceof Element && target.tagName.toUpperCase() === "CANVAS" && !chain.isLocked()) {
        return;
      }
      const btn = ev.button === 1 ? MOUSE_BUTTON_MIDDLE : MOUSE_BUTTON_LEFT;
      const sourceClickable =
        target instanceof Element && target.closest(`${TOOLTIP_CLICKABLE_SELECTOR}, canvas`) !== null;
      const consumed = chain.click(btn, pointerHitRef.current, sourceClickable);
      if (!chain.isOpen()) {
        pointerHitRef.current = { level: -1, word: "", source: "", content: null, inSafeTriangle: false };
      }
      bumpTooltip();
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
  }, [bumpTooltip, chainRef, pointerHitRef]);
}
