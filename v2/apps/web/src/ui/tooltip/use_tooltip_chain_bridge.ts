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
import type { TooltipAnchor } from "./tooltip_layout.js";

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

/**
 * Tracks diagonal safe-triangle pointer transit between parent and child tooltip
 * cards (or from trigger anchor into unlocked card 0), notifying `onSafeTriangleChange`
 * only on boolean transitions (`W21-02-05`).
 */
export function useTooltipSafeTriangle(
  isOpen: boolean,
  anchor: TooltipAnchor,
  levels: readonly TooltipLevel<TooltipView>[],
  cardRefs: MutableRefObject<Map<number, HTMLElement>>,
  safeCorridorRef: MutableRefObject<SafeCorridorState | null>,
  onSafeTriangleChange?: (inCorridor: boolean) => void,
): void {
  const inSafeRef = useRef(false);
  const onChangeRef = useRef(onSafeTriangleChange);
  onChangeRef.current = onSafeTriangleChange;

  useEffect(() => {
    const setSafe = (next: boolean): void => {
      if (inSafeRef.current !== next) {
        inSafeRef.current = next;
        onChangeRef.current?.(next);
      }
    };
    if (!isOpen || typeof window === "undefined") {
      safeCorridorRef.current = null;
      setSafe(false);
      return undefined;
    }
    const onMouseMove = (ev: globalThis.MouseEvent): void => {
      const pt: TooltipPoint = { x: ev.clientX, y: ev.clientY };
      let corridor = safeCorridorRef.current;
      if (corridor === null && levels.length === 1 && !(levels[0]?.locked ?? false)) {
        corridor = { apex: anchor, targetIdx: 0 };
      }
      if (corridor === null) {
        setSafe(false);
        return;
      }
      const targetEl = cardRefs.current.get(corridor.targetIdx);
      if (targetEl === undefined) {
        safeCorridorRef.current = null;
        setSafe(false);
        return;
      }
      const rect = targetEl.getBoundingClientRect();
      const inside = isPointInSafeTriangle(pt, corridor.apex, {
        left: rect.left,
        top: rect.top,
        right: rect.right,
        bottom: rect.bottom,
      });
      if (!inside && safeCorridorRef.current !== null) {
        safeCorridorRef.current = null;
      }
      setSafe(inside);
    };
    window.addEventListener("mousemove", onMouseMove, { passive: true });
    return () => {
      window.removeEventListener("mousemove", onMouseMove);
      setSafe(false);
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
        target instanceof Element && target.closest("button, a, [role='button'], canvas") !== null;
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
