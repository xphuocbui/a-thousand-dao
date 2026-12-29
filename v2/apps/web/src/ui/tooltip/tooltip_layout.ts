/**
 * Positioning, pending-loading detection, and label helpers extracted from `TooltipLayer.tsx`.
 * Keeps `TooltipLayer.tsx` comfortably under 600 LOC (`RC608-P1-11`, `RC608-P2-12`, `RC608-P3-10`).
 */

import type { TooltipView } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, trUiText, type L10nStore, type MarkupNode, type SupportedUiLocale } from "../../l10n/index.js";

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

const RAW_ENTITY_ID_RE = /^(?:[psvli]\d+|mk[:\s][A-Za-z0-9_]+|item[:\s][A-Za-z0-9_\s-]+)$/i;

/** Returns true when `key` identifies a campaign-map province tooltip (`v12` or `prov:*`). */
export function isProvinceTooltipKey(key: string): boolean {
  return /^(?:v\d+|prov(?:ince)?:.+)$/i.test(key.trim());
}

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

/** Replaces raw entity IDs (`p12`, `v4`, `mk:s1`, `item:i1`) with friendly localized record titles while loading (`RC16-8A-P3-01`, `W21-02-04`). */
export function formatTooltipTitle(view: TooltipView, pending: boolean, l10n?: L10nStore): string {
  const trimmedTitle = view.title.trim();
  const keyLower = view.key.trim().toLowerCase();
  if (pending && (RAW_ENTITY_ID_RE.test(trimmedTitle) || keyLower.startsWith("item:"))) {
    const rawLoc = l10n?.activeLocale() ?? "en";
    const lang: SupportedUiLocale =
      rawLoc === "vi" || rawLoc === "zh_CN" || rawLoc === PSEUDO_LOCALE ? rawLoc : "en";
    const id = trimmedTitle.toLowerCase();
    if (
      keyLower.startsWith("item:") ||
      id.startsWith("item:") ||
      id.startsWith("item ") ||
      /^i\d+$/.test(id)
    ) {
      return tooltipLabel(l10n, "ui.tooltip.item_record", trUiText(lang, "Item details", "Chi tiết vật phẩm", "物品详情", l10n));
    }
    if (id.startsWith("p")) {
      return tooltipLabel(l10n, "ui.tooltip.character_record", trUiText(lang, "Character details", "Chi tiết nhân vật", "人物详情", l10n));
    }
    if (id.startsWith("s")) {
      return tooltipLabel(l10n, "ui.tooltip.sect_record", trUiText(lang, "Sect details", "Chi tiết tông môn", "宗门详情", l10n));
    }
    if (id.startsWith("v")) {
      return tooltipLabel(l10n, "ui.tooltip.province_record", trUiText(lang, "Province details", "Chi tiết châu quận", "州郡详情", l10n));
    }
    if (id.startsWith("l")) {
      return tooltipLabel(l10n, "ui.tooltip.place_record", trUiText(lang, "Place details", "Chi tiết địa điểm", "地点详情", l10n));
    }
    if (id.startsWith("mk:") || id.startsWith("mk ")) {
      return tooltipLabel(l10n, "ui.tooltip.market_record", trUiText(lang, "Market details", "Chi tiết phường thị", "坊市详情", l10n));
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

function overlapsAnyRect(
  left: number,
  top: number,
  width: number,
  height: number,
  rects: readonly TooltipAvoidRect[],
): boolean {
  for (const rect of rects) {
    if (overlapsRect(left, top, width, height, rect)) return true;
  }
  return false;
}

function hasExternalMarkupLink(nodes: readonly MarkupNode[], currentKey: string): boolean {
  const curNorm = currentKey.trim().toLowerCase();
  for (const node of nodes) {
    if (node.kind === "link") {
      if (node.key !== currentKey && (curNorm.length === 0 || node.key.trim().toLowerCase() !== curNorm)) {
        return true;
      }
    } else if (node.kind === "italic" && hasExternalMarkupLink(node.children, currentKey)) {
      return true;
    }
  }
  return false;
}

/**
 * Rewrites entity-key aliases to the form the backend resolves: `province:v12` and
 * `province:12` both become `prov:v12`. Other keys are returned trimmed.
 */
export function toWireEntityKey(rawKey: string): string {
  const key = rawKey.trim();
  const match = /^prov(?:ince)?:\s*(.+)$/i.exec(key);
  if (match === null) return key;
  const id = (match[1] ?? "").trim();
  return `prov:${/^\d+$/.test(id) ? `v${id}` : id}`;
}

/**
 * Elements whose left-click does something, so clicking one dismisses an unlocked card instead of
 * locking it. Disabled controls do nothing, so clicking one locks its card.
 */
export const TOOLTIP_CLICKABLE_SELECTOR =
  "button:not(:disabled), a, [role='button']:not([aria-disabled='true']), [role='tab'], [role='menuitem'], [role='option']";

/** Card features beyond its text that need the pointer to reach the card. */
export interface TooltipCardAffordances {
  /** Card content overflows its max height and must accept wheel scrolling. */
  readonly scrollable?: boolean;
}

/**
 * Returns `true` when a tooltip card needs pointer events (`pointerEvents: "auto"`): it is locked,
 * has a breakdown, a wiki button, a nested `[[link]]`, or scrollable overflow. Only these cards can be
 * locked by resting on them. Any other card returns `false` (`pointerEvents: "none"`) so clicks pass
 * through to what lies beneath; it still locks from its trigger (`Q` / `F2`, middle-click, left-click).
 */
export function hasTooltipInteractiveContent(
  locked: boolean,
  view: TooltipView,
  nodes: readonly MarkupNode[],
  affordances: TooltipCardAffordances = {},
): boolean {
  return (
    locked ||
    affordances.scrollable === true ||
    view.breakdown !== null ||
    view.wiki_slug !== null ||
    hasExternalMarkupLink(nodes, view.key)
  );
}

/**
 * Collects bounding rects for the hovered trigger and any nearby `[role="tablist"]`
 * inside its host container so unlocked tooltips clear tab strips (`W22-WEB-P1-05`).
 */
export function collectTriggerAvoidRects(triggerEl: Element | null): readonly TooltipAvoidRect[] {
  if (triggerEl === null || !triggerEl.isConnected || typeof triggerEl.getBoundingClientRect !== "function") {
    return [];
  }
  const rects: TooltipAvoidRect[] = [];
  const pushValid = (raw: { readonly left: number; readonly top: number; readonly right: number; readonly bottom: number }): void => {
    if (raw.right > raw.left && raw.bottom > raw.top) {
      rects.push({ left: raw.left, top: raw.top, right: raw.right, bottom: raw.bottom });
    }
  };
  const triggerRect = triggerEl.getBoundingClientRect();
  pushValid(triggerRect);

  const seen = new Set<Element>();
  const addTablist = (el: Element | null): void => {
    if (el === null || seen.has(el) || !el.isConnected || typeof el.getBoundingClientRect !== "function") return;
    seen.add(el);
    pushValid(el.getBoundingClientRect());
  };
  if (typeof triggerEl.closest === "function") {
    addTablist(triggerEl.closest('[role="tablist"]'));
    const scope =
      triggerEl.closest('[data-testid="window-host-drawer"], [data-testid="full-screen-host"], [role="dialog"], aside, section') ??
      (typeof document !== "undefined" ? document : null);
    if (scope !== null && typeof scope.querySelectorAll === "function") {
      const lists = scope.querySelectorAll('[role="tablist"]');
      for (const list of lists) {
        if (seen.has(list) || typeof list.getBoundingClientRect !== "function") continue;
        const r = list.getBoundingClientRect();
        if (r.right <= r.left || r.bottom <= r.top) continue;
        const verticalDist = Math.min(Math.abs(r.top - triggerRect.bottom), Math.abs(triggerRect.top - r.bottom));
        if (verticalDist <= 220) {
          addTablist(list);
        }
      }
    }
  }
  return rects;
}

/** Laid-out size of one tooltip card. */
export interface MeasuredCard {
  readonly height: number;
  readonly overflows: boolean;
}

/** Reads laid-out card sizes. `offsetHeight` ignores the pop-in scale animation, unlike `getBoundingClientRect`. */
export function measureCards(cards: ReadonlyMap<number, HTMLElement>, count: number): Readonly<Record<number, MeasuredCard>> {
  const out: Record<number, MeasuredCard> = {};
  for (let i = 0; i < count; i += 1) {
    const el = cards.get(i);
    if (el !== undefined && el.offsetHeight > 0) {
      out[i] = { height: el.offsetHeight, overflows: el.scrollHeight > el.clientHeight + 1 };
    }
  }
  return out;
}

/** True when both measurement sets would place the cards identically. */
export function sameMeasurements(a: Readonly<Record<number, MeasuredCard>>, b: Readonly<Record<number, MeasuredCard>>): boolean {
  const keys = Object.keys(b);
  return keys.length === Object.keys(a).length && keys.every((key) => {
    const i = Number(key);
    return a[i]?.height === b[i]?.height && a[i]?.overflows === b[i]?.overflows;
  });
}

/** Computes clamped viewport coordinates for tooltip card `index`, honoring `avoidRects`, `placedRects`, and optional explicit `cardWidth` (`RC15-8A-P1-10`). */
export function computeCardPosition(
  anchor: TooltipAnchor,
  index: number,
  measuredHeight: number,
  parentPos: { readonly left: number; readonly top: number } | null,
  avoidRects?: readonly TooltipAvoidRect[],
  placedRects?: ReadonlyArray<{ readonly left: number; readonly top: number; readonly height: number; readonly width?: number }>,
  explicitCardWidth?: number,
): { readonly left: number; readonly top: number } {
  const cardW = explicitCardWidth !== undefined && explicitCardWidth > 0 ? explicitCardWidth : CARD_WIDTH;
  const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
  const vh = typeof window !== "undefined" ? window.innerHeight : 720;
  const minTop = Math.min(TOP_BAR_SAFE_Y, Math.max(EDGE_MARGIN, vh - 120));
  const cardH = Math.min(Math.max(80, vh - minTop - EDGE_MARGIN), Math.max(80, measuredHeight));
  const clampTop = (rawTop: number): number =>
    Math.max(minTop, Math.min(vh - cardH - EDGE_MARGIN, rawTop));
  const clampLeft = (rawLeft: number): number =>
    Math.max(EDGE_MARGIN, Math.min(vw - cardW - EDGE_MARGIN, rawLeft));

  if (index === 0 || parentPos === null) {
    let left = anchor.x + CARD_GAP_X;
    if (left + cardW + EDGE_MARGIN > vw) {
      const flipped = anchor.x - cardW - CARD_GAP_X;
      left = flipped >= EDGE_MARGIN ? flipped : vw - cardW - EDGE_MARGIN;
    }
    let top = anchor.y + CARD_GAP_Y;
    if (top + cardH + EDGE_MARGIN > vh) {
      const flippedTop = anchor.y - cardH - CARD_GAP_Y;
      top = flippedTop >= minTop ? flippedTop : vh - cardH - EDGE_MARGIN;
    }
    let clampedLeft = clampLeft(left);
    let clampedTop = clampTop(top);
    if (avoidRects !== undefined && avoidRects.length > 0 && overlapsAnyRect(clampedLeft, clampedTop, cardW, cardH, avoidRects)) {
      let minRTop = Number.POSITIVE_INFINITY;
      let maxRBottom = Number.NEGATIVE_INFINITY;
      let minRLeft = Number.POSITIVE_INFINITY;
      let maxRRight = Number.NEGATIVE_INFINITY;
      for (const rect of avoidRects) {
        if (rect.top < minRTop) minRTop = rect.top;
        if (rect.bottom > maxRBottom) maxRBottom = rect.bottom;
        if (rect.left < minRLeft) minRLeft = rect.left;
        if (rect.right > maxRRight) maxRRight = rect.right;
      }
      const candidates: Array<{ readonly left: number; readonly top: number }> = [
        { left: clampedLeft, top: clampTop(maxRBottom + CARD_GAP_Y) },
        { left: clampedLeft, top: clampTop(minRTop - cardH - CARD_GAP_Y) },
        { left: clampLeft(maxRRight + CARD_GAP_X), top: clampedTop },
        { left: clampLeft(minRLeft - cardW - CARD_GAP_X), top: clampedTop },
      ];
      let resolved = false;
      for (const cand of candidates) {
        if (!overlapsAnyRect(cand.left, cand.top, cardW, cardH, avoidRects)) {
          clampedLeft = cand.left;
          clampedTop = cand.top;
          resolved = true;
          break;
        }
      }
      if (!resolved) {
        for (const rect of avoidRects) {
          if (overlapsRect(clampedLeft, clampedTop, cardW, cardH, rect)) {
            const above = rect.top - cardH - CARD_GAP_Y;
            const below = rect.bottom + CARD_GAP_Y;
            if (above >= minTop) {
              clampedTop = clampTop(above);
            } else if (below + cardH + EDGE_MARGIN <= vh) {
              clampedTop = clampTop(below);
            } else {
              const toLeft = rect.left - cardW - CARD_GAP_X;
              const toRight = rect.right + CARD_GAP_X;
              if (toRight + cardW + EDGE_MARGIN <= vw) clampedLeft = clampLeft(toRight);
              else if (toLeft >= EDGE_MARGIN) clampedLeft = clampLeft(toLeft);
            }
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
        const ancW = anc?.width ?? CARD_WIDTH;
        if (anc !== undefined && candX < anc.left + ancW && candX + cardW > anc.left) {
          top = Math.max(top, anc.top + CASCADE_STEP_Y);
        }
      }
      return top;
    }
    if (index >= 2 && Math.abs(candX - anchor.x) < cardW) {
      return Math.max(top, parentPos.top + CASCADE_STEP_Y);
    }
    return top;
  };
  const parentW = placedRects?.[index - 1]?.width ?? CARD_WIDTH;
  if (vw >= NARROW_CASCADE_WIDTH) {
    const rightX = parentPos.left + parentW + SIDE_BY_SIDE_GAP;
    if (rightX + cardW + EDGE_MARGIN <= vw) {
      return { left: rightX, top: clampTop(ancestorOverlapTop(rightX, parentPos.top)) };
    }
    const leftX = parentPos.left - SIDE_BY_SIDE_GAP - cardW;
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

/** True while keyboard focus is inside a locked tooltip card. */
export function isFocusInLockedTooltip(): boolean {
  const active = typeof document !== "undefined" ? document.activeElement : null;
  return active !== null && active.closest('.ttd-tooltip-popover [role="dialog"]') !== null;
}

/**
 * Moves focus for every ADR-0005 Tab / Shift+Tab press inside an active locked tooltip card, wrapping at
 * both ends (`RC16-8A-P1-05`). The card is portaled outside any modal under it, so no step may be left
 * to the browser: that modal's focus trap would see focus outside itself and pull it back.
 */
export function wrapTooltipCardTabKey(
  ev: { readonly key: string; readonly shiftKey: boolean; preventDefault: () => void; stopPropagation: () => void },
  cardEl: HTMLElement | undefined,
): void {
  if (ev.key !== "Tab" || cardEl === undefined || typeof document === "undefined") return;
  ev.preventDefault();
  ev.stopPropagation();
  const focusables = Array.from(
    cardEl.querySelectorAll<HTMLElement>(
      'button:not([disabled]), a[href], input:not([disabled]), select:not([disabled]), [tabindex]:not([tabindex="-1"])',
    ),
  );
  // -1 while the card itself holds focus: Tab then enters at the first control, Shift+Tab at the last.
  const at = focusables.findIndex((el) => el === document.activeElement);
  const next = ev.shiftKey ? (at <= 0 ? focusables.length - 1 : at - 1) : (at + 1) % focusables.length;
  (focusables[next] ?? cardEl).focus();
}
