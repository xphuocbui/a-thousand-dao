/**
 * Pure formatting & season-over-season delta helpers for `TopHudBar.tsx`
 * (`map_screen.gd:383-388,2962-3118`, `resource_box.gd:197-212`).
 */

import { formatStoneCount } from "./hud_format.js";

export interface TopHudNumericSnapshot {
  readonly stones: number;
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

/** Computes season-over-season resource deltas between two turn snapshots. */
export function computeTopHudDeltas(
  prev: TopHudNumericSnapshot | null,
  curr: TopHudNumericSnapshot,
): TopHudDeltas {
  if (prev === null) {
    return { stones: 0, lifespanLeft: 0, combatRating: 0, sectContribution: 0 };
  }
  return {
    stones: Math.round(curr.stones - prev.stones),
    lifespanLeft: Math.round(curr.lifespanLeft - prev.lifespanLeft),
    combatRating: Math.round(curr.combatRating - prev.combatRating),
    sectContribution: Math.round(curr.sectContribution - prev.sectContribution),
  };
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
