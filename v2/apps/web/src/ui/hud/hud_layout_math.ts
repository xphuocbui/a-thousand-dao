/**
 * Pure HUD layout & open-lane geometry helpers matching v1 `map_screen.gd`.
 *
 * Extracted from `HudOverlaysMount.tsx` & `App.tsx` so both stay well under 565 LOC
 * and alert/hint placement math is deterministic and unit-testable.
 */

import { uiText, type UiLang } from "../components/panel_styles.js";
import { FIRST_STEPS_IDS } from "../outliner/FirstStepsCard.js";
import { UI_COMPACT_WIDTH } from "../shell/ui_windows_config.js";
import type { OnboardingHintDescriptor } from "./OnboardingHintBanner.js";

export const TOPBAR_TOP_PX = 16;
export const TOPBAR_HEIGHT_PX = 56;
export const ALERT_ROW_GAP_PX = 6;
export const DEV_STRIP_OFFSET_PX = 30;

export const DESKTOP_RIGHT_SAFE_MARGIN_PX = 244;
export const COMPACT_RIGHT_SAFE_MARGIN_PX = 131;

export const BOTTOM_LANE_PORTRAIT_LEFT_PX = 112;
export const BOTTOM_LANE_TURN_DESKTOP_RIGHT_PX = 348;
export const BOTTOM_LANE_TURN_COMPACT_RIGHT_PX = 296;
export const HINT_MIN_BOTTOM_CLEARANCE_PX = 128;

export interface BottomLaneBounds {
  readonly leftPx: number;
  readonly rightPx: number;
  readonly xEnd: number;
  readonly laneWidthPx: number;
  readonly laneCenterPx: number;
  readonly maxWidthPx: number;
}

/** Computes Z1a AlertRow top anchor (`78px` normal = `16 + 56 + 6`; `108px` in `?dev=1`). */
export function computeAlertTopAnchorPx(devMode: boolean): number {
  const base = TOPBAR_TOP_PX + TOPBAR_HEIGHT_PX + ALERT_ROW_GAP_PX;
  return devMode ? base + DEV_STRIP_OFFSET_PX : base;
}

/** Computes right map safe margin matching v1 (`244px` desktop `>= 1500px`, `131px` compact). */
export function computeRightRailClearancePx(viewportWidth: number): number {
  const safeVw = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  return safeVw >= UI_COMPACT_WIDTH ? DESKTOP_RIGHT_SAFE_MARGIN_PX : COMPACT_RIGHT_SAFE_MARGIN_PX;
}

export interface OpenLaneBounds {
  readonly leftPx: number;
  readonly rightPx: number;
  readonly laneWidthPx: number;
}

/**
 * Computes the unobstructed horizontal map lane between an open left-docked window
 * (`18 + leftWindowWidthPx + 12`) and the right rail column (`244px` desktop / `131px` compact).
 */
export function computeOpenLaneBounds(
  viewportWidth: number,
  leftWindowWidthPx: number,
): OpenLaneBounds {
  const safeVw = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  const rightPx = computeRightRailClearancePx(safeVw);
  const leftPx =
    Number.isFinite(leftWindowWidthPx) && leftWindowWidthPx > 0
      ? Math.min(Math.round(leftWindowWidthPx) + 30, Math.max(12, safeVw - rightPx - 180))
      : 12;
  const laneWidthPx = Math.max(180, safeVw - leftPx - rightPx);
  return { leftPx, rightPx, laneWidthPx };
}

/**
 * Computes the unobstructed bottom horizontal lane between `PlayerPortraitDock` (`112px`)
 * and `TurnControls` (`348px` desktop / `296px` compact) so `OnboardingHintBanner` never
 * collides with either corner dock at `1280x720` or wider (`W21-07-02`).
 */
export function computeBottomLaneBounds(
  viewportWidth: number,
  compactDock = false,
): BottomLaneBounds {
  const safeVw = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  const leftPx = BOTTOM_LANE_PORTRAIT_LEFT_PX;
  const rightPx =
    compactDock || safeVw < 1024
      ? BOTTOM_LANE_TURN_COMPACT_RIGHT_PX
      : BOTTOM_LANE_TURN_DESKTOP_RIGHT_PX;
  const xEnd = Math.max(leftPx + 180, safeVw - rightPx);
  const laneWidthPx = Math.max(180, xEnd - leftPx);
  const laneCenterPx = Math.round(leftPx + laneWidthPx / 2);
  const maxWidthPx = Math.min(640, Math.max(180, laneWidthPx - 16));
  return { leftPx, rightPx, xEnd, laneWidthPx, laneCenterPx, maxWidthPx };
}

/**
 * Computes dynamic bottom clearance for `OnboardingHintBanner`, enforcing a `128px`
 * floor so the banner stays strictly above `TurnControls` (`108px + 16px = 124px`)
 * and `MapBottomBar` at `1280x720` (`W21-07-02`).
 */
export function computeHintBottomPx(mapBottomBarHeightPx: number, _compact: boolean): number {
  if (Number.isFinite(mapBottomBarHeightPx) && mapBottomBarHeightPx > 0) {
    return Math.max(HINT_MIN_BOTTOM_CLEARANCE_PX, Math.ceil(mapBottomBarHeightPx) + 8);
  }
  return HINT_MIN_BOTTOM_CLEARANCE_PX;
}

/** Rail plate column (`228px` plate + `16px` margin) that toasts must stay left of at every width. */
export const RAIL_PLATE_CLEARANCE_PX = 244;

export interface ToastPlacement {
  readonly centerPx: number;
  readonly bottomPx: number;
  readonly widthPx: number;
}

/**
 * Places the toast stack in the open lane between a left-docked window and the right rail plate,
 * above the hint banner (`hintTopPx`) or the bottom bar. Full screens hide those, so toasts drop to
 * the bottom edge there, except in a fight, whose command deck sits at the bottom.
 */
export function computeToastPlacement(args: {
  readonly viewportWidth: number;
  readonly viewportHeight: number;
  readonly leftWindowWidthPx: number;
  readonly barClearancePx: number;
  readonly hintTopPx: number | null;
  readonly fullScreenKind: string | null;
  readonly compact: boolean;
}): ToastPlacement {
  const vw = Number.isFinite(args.viewportWidth) && args.viewportWidth > 0 ? args.viewportWidth : 1280;
  const preferredWidth = args.compact ? 340 : 400;
  if (args.fullScreenKind !== null) {
    return { centerPx: Math.round(vw / 2), bottomPx: args.fullScreenKind === "fight" ? 162 : 24, widthPx: Math.min(preferredWidth, vw - 24) };
  }
  const leftPx = computeOpenLaneBounds(vw, args.leftWindowWidthPx).leftPx;
  const rightEdge = Math.max(leftPx + 240, vw - RAIL_PLATE_CLEARANCE_PX - 8);
  const bottomPx = args.hintTopPx !== null ? Math.max(args.barClearancePx, args.viewportHeight - args.hintTopPx + 8) : args.barClearancePx;
  return {
    centerPx: Math.round((leftPx + rightEdge) / 2),
    bottomPx: Math.ceil(bottomPx),
    widthPx: Math.min(preferredWidth, rightEdge - leftPx),
  };
}

/** Height of the First Steps card with all 4 steps listed. */
const FIRST_STEPS_CARD_PX = 144;
/** Outliner height that must stay visible under the card before the pinned list may scroll. */
const OUTLINER_MIN_VISIBLE_PX = 140;
/** Rail plate padding, border, and the gap between its two sections. */
const RAIL_PLATE_CHROME_PX = 20;

/** True when the full First Steps card would push the Outliner below it out of the rail plate. */
export function shouldFoldFirstSteps(spacePx: number, outlinerPx: number): boolean {
  return spacePx < FIRST_STEPS_CARD_PX + Math.min(outlinerPx, OUTLINER_MIN_VISIBLE_PX) + RAIL_PLATE_CHROME_PX;
}

/** Builds the default map onboarding hint descriptor in the active locale. */
export function buildDefaultOnboardingHint(lang: UiLang): OnboardingHintDescriptor {
  return {
    id: "map-intro-v1",
    text: uiText(
      lang,
      "Click any province to inspect, right-click for quick actions, or press C / D / F1 for Character, Đạo Đồ & Wiki.",
      "Nhấp châu quận để xem chi tiết, nhấp phải để mở thao tác nhanh, hoặc nhấn C / D / F1 để mở Nhân Vật, Đạo Đồ & Bách Khoa.",
      "点击州郡查看详情，右键打开快捷操作，或按 C / D / F1 打开人物、道图与百科。",
    ),
    wikiTarget: "getting_started",
  };
}

/** Counts remaining uncompleted First Steps items for the End Turn reminder pip. */
export function countRemainingFirstSteps(
  worldLoaded: boolean,
  observerMode: boolean,
  dismissed: boolean,
  doneIds: readonly string[],
): number {
  if (!worldLoaded || observerMode || dismissed) {
    return 0;
  }
  return FIRST_STEPS_IDS.filter((id) => !doneIds.includes(id)).length;
}
