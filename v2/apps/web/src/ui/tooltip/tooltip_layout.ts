/**
 * Positioning, pending-loading detection, and label helpers extracted from `TooltipLayer.tsx`.
 * Keeps `TooltipLayer.tsx` comfortably under 600 LOC (`RC608-P1-11`, `RC608-P2-12`, `RC608-P3-10`).
 */

import type { TooltipView } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";

export interface TooltipAnchor {
  readonly x: number;
  readonly y: number;
}

export interface TooltipAvoidRect {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;
}

export const CARD_WIDTH = 312;
export const CARD_EST_HEIGHT = 220;
export const CARD_GAP_X = 22;
export const CARD_GAP_Y = 14;
export const EDGE_MARGIN = 14;
export const TOP_BAR_SAFE_Y = 74;
export const NARROW_CASCADE_WIDTH = 1450;
export const CASCADE_STEP_X = 24;
export const CASCADE_STEP_Y = 28;
export const SIDE_BY_SIDE_GAP = 8;
export const LOADING_SUBTITLE_FALLBACK_MS = 1400;

const RAW_ENTITY_ID_RE = /^(?:[psvl]\d+|mk[:\s][A-Za-z0-9_]+)$/i;

/** Returns true while a tooltip placeholder is still awaiting its live backend payload. */
export function isPendingLoadingView(view: TooltipView & { readonly loading?: boolean }): boolean {
  if (view.loading === true) {
    return true;
  }
  if (view.loading === false) {
    return false;
  }
  return (
    view.body_markup.length === 0 &&
    view.breakdown === null &&
    (view.subtitle === "Loading..." ||
      view.subtitle === "Loading…" ||
      view.subtitle === "Đang tải..." ||
      view.subtitle === "加载中...")
  );
}

/** Resolves a tooltip catalog label strictly in the active locale before falling back. */
export function tooltipLabel(l10n: L10nStore | undefined, key: string, fallback: string): string {
  if (l10n !== undefined) {
    const exact = l10n.tExact(key);
    if (exact !== null) {
      return exact;
    }
    if (l10n.activeLocale() === "en" || l10n.activeLocale() === "en_PSEUDO") {
      const out = l10n.t(key);
      if (!out.startsWith("[MISSING:")) {
        return out;
      }
    }
  }
  return fallback;
}

/** Replaces raw entity IDs (`p12`, `v4`, `mk:s1`) with friendly record titles while loading. */
export function formatTooltipTitle(view: TooltipView, pending: boolean, l10n?: L10nStore): string {
  if (pending && RAW_ENTITY_ID_RE.test(view.title.trim())) {
    const id = view.title.trim().toLowerCase();
    if (id.startsWith("p")) return tooltipLabel(l10n, "ui.tooltip.character_record", "Character details");
    if (id.startsWith("s")) return tooltipLabel(l10n, "ui.tooltip.sect_record", "Sect details");
    if (id.startsWith("v")) return tooltipLabel(l10n, "ui.tooltip.province_record", "Province details");
    if (id.startsWith("l")) return tooltipLabel(l10n, "ui.tooltip.place_record", "Place details");
    if (id.startsWith("mk:") || id.startsWith("mk ")) {
      return tooltipLabel(l10n, "ui.tooltip.market_record", "Market details");
    }
  }
  return view.title;
}

function overlapsRect(
  left: number,
  top: number,
  width: number,
  height: number,
  rect: TooltipAvoidRect,
): boolean {
  return left < rect.right && left + width > rect.left && top < rect.bottom && top + height > rect.top;
}

/** Computes clamped viewport coordinates for tooltip card `index`, honoring `avoidRects` and prior `placedRects` (`RC15-8A-P1-10`). */
export function computeCardPosition(
  anchor: TooltipAnchor,
  index: number,
  measuredHeight: number,
  parentPos: { readonly left: number; readonly top: number } | null,
  avoidRects?: readonly TooltipAvoidRect[],
  placedRects?: ReadonlyArray<{ readonly left: number; readonly top: number; readonly height: number }>,
): { readonly left: number; readonly top: number } {
  const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
  const vh = typeof window !== "undefined" ? window.innerHeight : 720;
  const minTop = Math.min(TOP_BAR_SAFE_Y, Math.max(EDGE_MARGIN, vh - 120));
  const cardH = Math.min(Math.max(80, vh - minTop - EDGE_MARGIN), Math.max(80, measuredHeight));
  const clampTop = (rawTop: number): number =>
    Math.max(minTop, Math.min(vh - cardH - EDGE_MARGIN, rawTop));
  const clampLeft = (rawLeft: number): number =>
    Math.max(EDGE_MARGIN, Math.min(vw - CARD_WIDTH - EDGE_MARGIN, rawLeft));

  if (index === 0 || parentPos === null) {
    let left = anchor.x + CARD_GAP_X;
    if (left + CARD_WIDTH + EDGE_MARGIN > vw) {
      const flipped = anchor.x - CARD_WIDTH - CARD_GAP_X;
      left = flipped >= EDGE_MARGIN ? flipped : vw - CARD_WIDTH - EDGE_MARGIN;
    }
    let top = anchor.y + CARD_GAP_Y;
    if (top + cardH + EDGE_MARGIN > vh) {
      const flippedTop = anchor.y - cardH - CARD_GAP_Y;
      top = flippedTop >= minTop ? flippedTop : vh - cardH - EDGE_MARGIN;
    }
    let clampedLeft = clampLeft(left);
    let clampedTop = clampTop(top);
    if (avoidRects !== undefined && avoidRects.length > 0) {
      for (const rect of avoidRects) {
        if (overlapsRect(clampedLeft, clampedTop, CARD_WIDTH, cardH, rect)) {
          const above = rect.top - cardH - CARD_GAP_Y;
          const below = rect.bottom + CARD_GAP_Y;
          if (above >= minTop) {
            clampedTop = clampTop(above);
          } else if (below + cardH + EDGE_MARGIN <= vh) {
            clampedTop = clampTop(below);
          } else {
            const toLeft = rect.left - CARD_WIDTH - CARD_GAP_X;
            const toRight = rect.right + CARD_GAP_X;
            if (toRight + CARD_WIDTH + EDGE_MARGIN <= vw) clampedLeft = clampLeft(toRight);
            else if (toLeft >= EDGE_MARGIN) clampedLeft = clampLeft(toLeft);
          }
        }
      }
    }
    return { left: clampedLeft, top: clampedTop };
  }

  // Place nested child adjacent to parent on wide viewports; avoid colliding with any ancestor (`RC8A-P3-17`, `RC15-8A-P1-10`).
  const ancestorOverlapTop = (candX: number, baseTop: number): number => {
    let top = baseTop;
    if (placedRects !== undefined && placedRects.length > 0) {
      for (let i = 0; i < placedRects.length - 1; i += 1) {
        const anc = placedRects[i];
        if (anc !== undefined && candX < anc.left + CARD_WIDTH && candX + CARD_WIDTH > anc.left) {
          top = Math.max(top, anc.top + CASCADE_STEP_Y);
        }
      }
      return top;
    }
    if (index >= 2 && Math.abs(candX - anchor.x) < CARD_WIDTH) {
      return Math.max(top, parentPos.top + CASCADE_STEP_Y);
    }
    return top;
  };
  if (vw >= NARROW_CASCADE_WIDTH) {
    const rightX = parentPos.left + CARD_WIDTH + SIDE_BY_SIDE_GAP;
    if (rightX + CARD_WIDTH + EDGE_MARGIN <= vw) {
      return { left: rightX, top: clampTop(ancestorOverlapTop(rightX, parentPos.top)) };
    }
    const leftX = parentPos.left - SIDE_BY_SIDE_GAP - CARD_WIDTH;
    if (leftX >= EDGE_MARGIN) {
      const baseTop = index >= 2 ? parentPos.top + CASCADE_STEP_Y : parentPos.top;
      return { left: leftX, top: clampTop(ancestorOverlapTop(leftX, baseTop)) };
    }
  }
  return {
    left: clampLeft(parentPos.left + CASCADE_STEP_X),
    top: clampTop(parentPos.top + CASCADE_STEP_Y),
  };
}
