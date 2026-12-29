/**
 * Pure formatting & season-over-season delta helpers for `TopHudBar.tsx`
 * (`map_screen.gd:383-388,2962-3118`, `resource_box.gd:197-212`).
 */

import { formatStoneCount } from "./hud_format.js";

/** Years a character ages in one season; expected drift, never a HUD delta. */
const YEARS_PER_SEASON = 0.25;

export interface TopHudNumericSnapshot {
  readonly stones: number;
  /** Unfloored years left (`lifespan_max - age`), so ageing can be netted out exactly. */
  readonly lifespanLeft: number;
  readonly combatRating: number;
  readonly sectContribution: number;
}

export interface TopHudDeltas {
  readonly stones: number;
  readonly lifespanLeft: number;
  readonly combatRating: number;
  readonly sectContribution: number;
}

/**
 * Computes season-over-season resource deltas between two turn snapshots. Natural ageing over
 * `elapsedSeasons` is netted out of `lifespanLeft`, so only real lifespan gains or losses show.
 */
export function computeTopHudDeltas(
  prev: TopHudNumericSnapshot | null,
  curr: TopHudNumericSnapshot,
  elapsedSeasons = 0,
): TopHudDeltas {
  if (prev === null) {
    return { stones: 0, lifespanLeft: 0, combatRating: 0, sectContribution: 0 };
  }
  return {
    stones: Math.round(curr.stones - prev.stones),
    lifespanLeft: roundToZero(curr.lifespanLeft - prev.lifespanLeft + Math.max(0, elapsedSeasons) * YEARS_PER_SEASON),
    combatRating: Math.round(curr.combatRating - prev.combatRating),
    sectContribution: Math.round(curr.sectContribution - prev.sectContribution),
  };
}

/** Half-up rounding by magnitude without `-0`. */
function roundToZero(value: number): number {
  return Math.sign(value) * Math.round(Math.abs(value)) || 0;
}

export interface TopHudTurnBaseline {
  readonly playerId: string;
  readonly absSeason: number;
  readonly snap: TopHudNumericSnapshot;
}

export interface TopHudTurnStep {
  readonly baseline: TopHudTurnBaseline | null;
  /** New deltas to show, or `null` to keep the ones on screen. */
  readonly deltas: TopHudDeltas | null;
}

export const ZERO_TOP_HUD_DELTAS: TopHudDeltas = { stones: 0, lifespanLeft: 0, combatRating: 0, sectContribution: 0 };

/**
 * Advances the per-turn HUD baseline. The world summary reaches the new season before the async
 * player view does, so nothing is compared (or baselined) until `settled` says both are current.
 */
export function stepTopHudTurn(
  baseline: TopHudTurnBaseline | null,
  next: TopHudTurnBaseline | null,
  settled: boolean,
): TopHudTurnStep {
  if (next === null) return { baseline: null, deltas: ZERO_TOP_HUD_DELTAS };
  const turned = baseline !== null && baseline.absSeason !== next.absSeason;
  // Last season's badges are already wrong once the date moves, so clear them while waiting.
  if (!settled) return { baseline, deltas: turned ? ZERO_TOP_HUD_DELTAS : null };
  if (baseline === null || baseline.playerId !== next.playerId || next.absSeason < baseline.absSeason) {
    return { baseline: next, deltas: ZERO_TOP_HUD_DELTAS };
  }
  if (!turned) return { baseline, deltas: null };
  return { baseline: next, deltas: computeTopHudDeltas(baseline.snap, next.snap, next.absSeason - baseline.absSeason) };
}

/** Formats a signed `▲ +N` / `▼ −N` delta badge string, or `""` when zero. */
export function formatHudDeltaBadge(delta: number, suffix = ""): string {
  if (!Number.isFinite(delta) || delta === 0) return "";
  if (delta > 0) return `▲ +${delta}${suffix}`;
  return `▼ −${Math.abs(delta)}${suffix}`;
}

/** Builds the full v1 Spirit Stone tooltip containing both plain and graded denominations. */
export function buildFullSpiritStoneTooltip(
  amount: number,
  locale: string,
  deltaStones: number,
): string {
  const plain = formatStoneCount(amount, locale, "plain");
  const graded = formatStoneCount(amount, locale, "graded");
  const deltaStr = formatHudDeltaBadge(deltaStones, " LT");
  const lines = [
    locale === "vi"
      ? `Tổng cộng: ${plain} LT`
      : locale === "zh_CN"
        ? `总计：${plain} 灵石`
        : `Total: ${plain} LT`,
    locale === "vi"
      ? `Quy đổi: ${graded}`
      : locale === "zh_CN"
        ? `品阶折算：${graded}`
        : `Denominations: ${graded}`,
  ];
  if (deltaStr.length > 0) {
    lines.push(
      locale === "vi"
        ? `Biến động mùa trước: ${deltaStr}`
        : locale === "zh_CN"
          ? `上季变化：${deltaStr}`
          : `Last season: ${deltaStr}`,
    );
  }
  lines.push(
    locale === "vi"
      ? "Nhấp để mở Hành trang (I)"
      : locale === "zh_CN"
        ? "点击打开行囊 (I)"
        : "Click to open Inventory (I)",
  );
  return lines.join("\n");
}
