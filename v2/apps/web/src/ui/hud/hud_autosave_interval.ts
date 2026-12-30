/**
 * Pure Web OPFS autosave interval & multi-season calendar-delta tracker (`T-058` / `CL-02`).
 *
 * Ensures multi-season `run_turn_verb` calls (e.g., Cultivate-Until-Wake or Retreat advancing
 * up to 40 seasons in a single RPC) cleanly trigger Web OPFS autosave whenever they cross an
 * autosave interval or calendar year boundary.
 */

import type { LiveWorldSaveMeta } from "./web_autosave_helpers.js";

/** Rotating Web OPFS autosave cadence in seasons (1 in-game year = 4 seasons). */
export const WEB_AUTOSAVE_INTERVAL_SEASONS = 4;

/** Result of advancing the Web OPFS autosave tick counter across a single or multi-season command. */
export interface WebAutosaveStepOutcome {
  readonly elapsedSeasons: number;
  readonly nextTicks: number;
  readonly shouldAutosave: boolean;
}

function hasLiveCalendar(meta: LiveWorldSaveMeta): boolean {
  return (
    Number.isFinite(meta.year) &&
    Number.isFinite(meta.season) &&
    (meta.year > 0 || meta.season > 0)
  );
}

/**
 * Computes how many seasons elapsed during a `season_report` reply, preferring authoritative
 * `turn_receipt.seasons_elapsed`, then positive calendar delta `(year * 4 + season) - prevAbs`.
 */
export function computeElapsedSeasonsForAutosave(
  prevMeta: LiveWorldSaveMeta,
  nextYear: number,
  nextSeason: number,
  turnReceiptSeasons?: number | null,
): number {
  if (typeof turnReceiptSeasons === "number" && Number.isFinite(turnReceiptSeasons)) {
    return Math.max(0, Math.trunc(turnReceiptSeasons));
  }
  if (hasLiveCalendar(prevMeta) && Number.isFinite(nextYear) && Number.isFinite(nextSeason)) {
    const prevAbs = Math.trunc(prevMeta.year) * 4 + Math.trunc(prevMeta.season);
    const nextAbs = Math.trunc(nextYear) * 4 + Math.trunc(nextSeason);
    if (nextAbs >= prevAbs) {
      return nextAbs - prevAbs;
    }
  }
  return 1;
}

/**
 * Advances the Web OPFS autosave season counter across one RPC completion (`T-058`).
 *
 * Triggers autosave when accumulated seasons reach `WEB_AUTOSAVE_INTERVAL_SEASONS` (4)
 * OR when a multi-season run (`elapsedSeasons > 1`) crosses a calendar year boundary.
 */
export function stepWebAutosaveCounter(
  prevTicks: number,
  prevMeta: LiveWorldSaveMeta,
  nextYear: number,
  nextSeason: number,
  turnReceiptSeasons?: number | null,
): WebAutosaveStepOutcome {
  const safePrevTicks = Number.isFinite(prevTicks) && prevTicks > 0 ? Math.trunc(prevTicks) : 0;
  const elapsedSeasons = computeElapsedSeasonsForAutosave(
    prevMeta,
    nextYear,
    nextSeason,
    turnReceiptSeasons,
  );
  if (elapsedSeasons <= 0) {
    return { elapsedSeasons: 0, nextTicks: safePrevTicks, shouldAutosave: false };
  }
  const accum = safePrevTicks + elapsedSeasons;
  const crossedYearInMultiSeason =
    elapsedSeasons > 1 &&
    hasLiveCalendar(prevMeta) &&
    Number.isFinite(nextYear) &&
    Math.trunc(nextYear) > Math.trunc(prevMeta.year);
  const shouldAutosave = accum >= WEB_AUTOSAVE_INTERVAL_SEASONS || crossedYearInMultiSeason;
  return {
    elapsedSeasons,
    nextTicks: shouldAutosave ? 0 : accum,
    shouldAutosave,
  };
}

/** Absolute monotonic season index for calendar comparisons (`year * 4 + season`, `RC-W4BT147-04`). */
export function calendarAbsSeason(year: number, season: number): number {
  return Math.trunc(year) * 4 + Math.trunc(season);
}

/**
 * Returns true ONLY when `WorldSummaryView` is fresh (`!isStale`) and not older than the
 * latest authoritative `season_report` calendar (`minAbsSeason`) in the current world epoch (`RC-W4BT147-04`).
 */
export function shouldAcceptSummaryMeta(
  isStale: boolean,
  summaryYear: number,
  summarySeason: number,
  minAbsSeason: number,
): boolean {
  if (isStale || !Number.isFinite(summaryYear) || !Number.isFinite(summarySeason)) {
    return false;
  }
  return calendarAbsSeason(summaryYear, summarySeason) >= minAbsSeason;
}
