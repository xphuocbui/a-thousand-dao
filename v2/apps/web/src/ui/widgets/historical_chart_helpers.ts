/**
 * Pure formatting and axis-tick calculation helpers extracted from `HistoricalChartCanvas.tsx`
 * so the canvas component stays comfortably under 600 LOC (RC508-P2-15).
 */

import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";

/** Wraps bare CSS variable names in `var(...)`. */
export function toCssBgVar(varExpr: string): string {
  const trimmed = varExpr.trim();
  return trimmed.startsWith("--") ? `var(${trimmed})` : trimmed;
}

/** Resolves a CSS custom property dynamically against `el` or `:root` (respects live colorblind toggles). */
export function readCssColor(el: HTMLElement | null, varExpr: string, fallback = "CanvasText"): string {
  if (typeof window === "undefined") return fallback;
  const match = /var\((--[a-zA-Z0-9-]+)\)/.exec(varExpr);
  const name = match !== null ? (match[1] ?? varExpr) : varExpr;
  if (el !== null) {
    const resolved = window.getComputedStyle(el).getPropertyValue(name).trim();
    if (resolved.length > 0) return resolved;
  }
  if (typeof document !== "undefined" && document.documentElement !== null) {
    const rootResolved = window.getComputedStyle(document.documentElement).getPropertyValue(name).trim();
    if (rootResolved.length > 0) return rootResolved;
  }
  return fallback;
}

/** Applies linear or signed-log10 scaling safely. */
export function transformChartVal(v: number, useLog: boolean): number | null {
  if (!Number.isFinite(v)) return null;
  if (useLog) {
    return v >= 0 ? Math.log10(v + 1) : -Math.log10(-v + 1);
  }
  return v;
}

/** Resolves compact localized chart text supporting `en`, `vi`, `zh_CN`, and `en_PSEUDO`. */
export function chartText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return locale === PSEUDO_LOCALE ? pseudoTransform(en) : en;
}

/** Formats localized year tick label (`Y200` / `Năm 200` / `200年`). */
export function formatChartYear(year: number, locale: string): string {
  if (locale === "vi") return `Năm ${year}`;
  if (locale === "zh_CN") return `${year}年`;
  const en = `Y${year}`;
  return locale === PSEUDO_LOCALE ? pseudoTransform(en) : en;
}

/** Formats compact Y-axis values with locale-appropriate suffixes, preserving decimals on narrow spans. */
export function fmtChartCompact(v: number, locale: string, subInteger = false): string {
  const abs = Math.abs(v);
  const tag = locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US";
  if (subInteger && abs < 10) {
    const maxFrac = abs < 1 ? 2 : 1;
    return v.toLocaleString(tag, { maximumFractionDigits: maxFrac });
  }
  if (locale === "zh_CN") {
    if (abs >= 100_000_000) return `${(v / 100_000_000).toFixed(1)}亿`;
    if (abs >= 10_000) return `${(v / 10_000).toFixed(1)}万`;
    return Math.round(v).toLocaleString(tag);
  }
  if (locale === "vi") {
    if (abs >= 1_000_000_000) return `${(v / 1_000_000_000).toFixed(1)} Tỷ`;
    if (abs >= 1_000_000) return `${(v / 1_000_000).toFixed(1)} Tr`;
    if (abs >= 10_000) return `${(v / 1_000).toFixed(1)} N`;
    return Math.round(v).toLocaleString(tag);
  }
  if (abs >= 1_000_000_000) return `${(v / 1_000_000_000).toFixed(1)}B`;
  if (abs >= 1_000_000) return `${(v / 1_000_000).toFixed(1)}M`;
  if (abs >= 10_000) return `${(v / 1_000).toFixed(1)}k`;
  return Math.round(v).toLocaleString(tag);
}

/** Generates deduplicated formatted Y-axis tick entries across `[minV, maxV]`. */
export function computeUniqueYTicks(
  minV: number,
  span: number,
  useLog: boolean,
  locale: string,
  steps = 4,
): ReadonlyArray<{ readonly frac: number; readonly label: string }> {
  const seen = new Set<string>();
  const out: Array<{ readonly frac: number; readonly label: string }> = [];
  const subInteger = !useLog && Math.abs(span) < 10;
  for (let g = 0; g <= steps; g += 1) {
    const frac = g / steps;
    const rawTv = minV + frac * span;
    const labelNum = useLog
      ? (rawTv >= 0 ? Math.pow(10, rawTv) - 1 : -(Math.pow(10, -rawTv) - 1))
      : rawTv;
    const label = fmtChartCompact(labelNum, locale, subInteger);
    if (!seen.has(label)) {
      seen.add(label);
      out.push({ frac, label });
    }
  }
  return out;
}

/** Generates evenly spaced linear-year X-axis ticks (not index-based). */
export function computeLinearXTicks(
  minYear: number,
  maxYear: number,
  maxTicks = 6,
): readonly number[] {
  if (maxYear <= minYear) {
    return [minYear];
  }
  const count = Math.min(maxTicks, Math.max(2, Math.floor(maxYear - minYear) + 1));
  const seen = new Set<number>();
  const out: number[] = [];
  for (let t = 0; t < count; t += 1) {
    const year = Math.round(minYear + (t / (count - 1)) * (maxYear - minYear));
    if (!seen.has(year)) {
      seen.add(year);
      out.push(year);
    }
  }
  return out;
}
