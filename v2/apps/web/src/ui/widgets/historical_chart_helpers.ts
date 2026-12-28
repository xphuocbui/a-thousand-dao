/**
 * Pure formatting, 5-mode dataset builders, disjoint sub-bands, dual-axis scaling, and
 * tick helpers for `HistoricalChartCanvas.tsx` matching v1 `historical_chart_canvas.gd`.
 * Strictly zero raw `#hex`/`rgb`/`hsl` literals (all colors resolve via CSS custom properties).
 */

import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";

export type ChartModeId = "pop_realms" | "high_realms" | "top_sects" | "economy_wars" | "flows";
export type ChartStrokeStyle = "solid" | "dashed" | "dotted" | "long_dash";
export type ChartMarkerStyle = "circle" | "square" | "diamond" | "triangle";
export type ChartEventKind = "era" | "ruin" | "gp_shift";

export const VALID_CHART_MODES: readonly ChartModeId[] = [
  "pop_realms",
  "high_realms",
  "top_sects",
  "economy_wars",
  "flows",
];

export interface ChartSeriesSpec {
  readonly id: string;
  readonly label: string;
  readonly colorVar: string;
  readonly values: readonly number[];
  readonly stroke?: ChartStrokeStyle;
  readonly marker?: ChartMarkerStyle;
  readonly unit?: string;
  readonly rightAxis?: boolean;
  readonly areaFill?: boolean;
  readonly subBand?: readonly [number, number];
  readonly auxValues?: readonly number[];
  readonly isSect?: boolean;
}

export interface ChartEraBand {
  readonly id: string;
  readonly label: string;
  readonly startYear: number;
  readonly endYear: number;
  readonly colorVar?: string;
}

export interface ChartEventMarker {
  readonly year: number;
  readonly kind: ChartEventKind;
  readonly label: string;
}

export interface TopSectSampleEntry {
  readonly sectId: string;
  readonly sectName?: string | null;
  readonly powerScore: number;
  readonly regions?: number | null;
}

export interface LedgerAnnualSeries {
  readonly years: readonly number[];
  readonly resolutionYears?: readonly number[] | null;
  readonly livingPop?: readonly number[] | null;
  readonly realmCounts?: readonly (readonly number[])[] | null;
  readonly topSects?: readonly (readonly TopSectSampleEntry[])[] | null;
  readonly moneySupply?: readonly number[] | null;
  readonly gdpTurnover?: readonly number[] | null;
  readonly commonsMinCover?: readonly number[] | null;
  readonly activeWars?: readonly number[] | null;
  readonly births?: readonly number[] | null;
  readonly deathsNat?: readonly number[] | null;
  readonly deathsViol?: readonly number[] | null;
}

export interface LedgerChartInput {
  readonly annualSeries: LedgerAnnualSeries;
  readonly eras?: readonly ChartEraBand[];
  readonly eventMarkers?: readonly ChartEventMarker[];
  readonly sectNames?: Readonly<Record<string, string>>;
}

export interface BuiltModeChart {
  readonly years: readonly number[];
  readonly resolutions: readonly number[];
  readonly series: readonly ChartSeriesSpec[];
  readonly eras: readonly ChartEraBand[];
  readonly eventMarkers: readonly ChartEventMarker[];
  readonly yAxisHeader: string;
  readonly y2AxisHeader: string;
}

/** 8-slot Okabe-Ito-backed CSS variable palette (auto-adapts on `data-colorblind="true"`). */
export const OKABE_ITO_COLOR_VARS: readonly string[] = [
  "--ttd-rarity-bar-2",
  "--ttd-bad-bar",
  "--ttd-rarity-bar-1",
  "--ttd-rarity-bar-3",
  "--ttd-rarity-bar-4",
  "--ttd-lens-rich-qi",
  "--ttd-ink-dark",
  "--ttd-sepia-line",
];

/** Strictly disjoint vertical sub-bands (`[lo, hi]` measured upward from plot bottom) for `pop_realms`. */
export const POP_REALM_BANDS: Readonly<Record<string, readonly [number, number]>> = {
  living_pop: [0.85, 0.98],
  realm_0: [0.69, 0.82],
  realm_1: [0.53, 0.66],
  realm_2: [0.37, 0.50],
  realm_3: [0.20, 0.33],
  realm_4: [0.03, 0.16],
};

/** CSS token colors for `pop_realms` series. */
export const POP_REALM_COLOR_VARS: Readonly<Record<string, string>> = {
  living_pop: "--ttd-ink-dark",
  realm_0: "--ttd-rarity-bar-1",
  realm_1: "--ttd-rarity-bar-2",
  realm_2: "--ttd-rarity-bar-4",
  realm_3: "--ttd-rarity-bar-3",
  realm_4: "--ttd-rarity-bar-5",
};

/** CSS token colors for `ChartEventMarker` vertical ticks along the timeline. */
export const EVENT_MARKER_COLOR_VARS: Readonly<Record<ChartEventKind, string>> = {
  era: "--ttd-ink-gilt",
  ruin: "--ttd-delta-neg",
  gp_shift: "--ttd-rarity-bar-2",
};

/** Mode display labels across `en`, `vi`, and `zh_CN`. */
export function chartModeLabel(mode: ChartModeId, locale: string): string {
  if (mode === "pop_realms") return chartText(locale, "Population & Realms", "Dân số & Cảnh giới", "人口与境界");
  if (mode === "high_realms") return chartText(locale, "High Realms", "Cao cảnh giới", "高阶修士");
  if (mode === "top_sects") return chartText(locale, "Top Sects", "Đại tông môn", "顶尖宗门");
  if (mode === "flows") return chartText(locale, "Vital Flows", "Sinh tử lưu chuyển", "生灭流向");
  return chartText(locale, "Economy & Wars", "Kinh tế & Chiến sự", "经济与战事");
}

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
  if (useLog) return v >= 0 ? Math.log10(v + 1) : -Math.log10(-v + 1);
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
  if (subInteger && abs < 10) return v.toLocaleString(tag, { maximumFractionDigits: abs < 1 ? 2 : 1 });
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
    const labelNum = useLog ? (rawTv >= 0 ? Math.pow(10, rawTv) - 1 : -(Math.pow(10, -rawTv) - 1)) : rawTv;
    const label = fmtChartCompact(labelNum, locale, subInteger);
    if (!seen.has(label)) {
      seen.add(label);
      out.push({ frac, label });
    }
  }
  return out;
}

/** Generates evenly spaced linear-year X-axis ticks (not index-based). */
export function computeLinearXTicks(minYear: number, maxYear: number, maxTicks = 6): readonly number[] {
  if (maxYear <= minYear) return [minYear];
  const count = Math.min(maxTicks, Math.max(2, Math.floor(maxYear - minYear) + 1));
  const seen = new Set<number>();
  const out: number[] = [];
  for (let t = 0; t < count; t += 1) {
    const year = Math.round(minYear + (t / (count - 1)) * (maxYear - minYear));
    if (!seen.has(year)) { seen.add(year); out.push(year); }
  }
  return out;
}

/** Computes scaled vertical domain `[minV, maxV, span]` for a subset of series. */
export function computeAxisScale(
  seriesList: readonly ChartSeriesSpec[],
  pointCount: number,
  useLogScale: boolean,
): { readonly minV: number; readonly maxV: number; readonly span: number } {
  let minV = 0, maxV = 1, seeded = false;
  for (const s of seriesList) {
    if (s.subBand !== undefined) continue;
    for (let i = 0; i < pointCount; i += 1) {
      const raw = s.values[i];
      if (raw === undefined) continue;
      const tv = transformChartVal(raw, useLogScale);
      if (tv === null) continue;
      if (!seeded) { minV = Math.min(0, tv); maxV = tv; seeded = true; }
      else { if (tv < minV) minV = tv; if (tv > maxV) maxV = tv; }
    }
  }
  if (maxV <= minV) maxV = minV + 1;
  const span = Math.max(1e-4, maxV - minV);
  return { minV, maxV: maxV + span * 0.08, span: span * 1.08 };
}

/** Computes a canvas Y coordinate inside a disjoint sub-band (`[lo, hi]` from bottom). */
export function computeSubBandY(
  rawVal: number,
  minVal: number,
  maxVal: number,
  band: readonly [number, number],
  plotTop: number,
  plotH: number,
): number {
  const bBot = plotTop + plotH * (1 - band[0]);
  const bTop = plotTop + plotH * (1 - band[1]);
  const bH = Math.max(4, bBot - bTop);
  const span = maxVal - minVal;
  const frac = span <= 1e-6 ? 0.5 : Math.max(0.06, Math.min(0.94, 0.1 + 0.8 * ((rawVal - minVal) / span)));
  return bBot - frac * bH;
}

function padVals(arr: readonly number[] | null | undefined, n: number): readonly number[] {
  return Array.from({ length: n }, (_, i) => {
    const v = arr?.[i];
    return typeof v === "number" && Number.isFinite(v) ? Math.max(0, v) : 0;
  });
}

function extractRealm(rc: readonly (readonly number[])[] | null | undefined, idx: number, n: number): readonly number[] {
  return Array.from({ length: n }, (_, i) => {
    const v = rc?.[i]?.[idx];
    return typeof v === "number" && Number.isFinite(v) ? Math.max(0, v) : 0;
  });
}

/** Builds series, dual Y-axis headers, bands, and event markers for any of the 5 v1 chart modes. */
export function buildChartForMode(mode: ChartModeId, input: LedgerChartInput, locale: string): BuiltModeChart {
  const years = input.annualSeries.years;
  const n = years.length;
  const resolutions = input.annualSeries.resolutionYears ?? [];
  const eras = input.eras ?? [];
  const eventMarkers = input.eventMarkers ?? [];
  const sectNames = input.sectNames ?? {};

  if (mode === "pop_realms") {
    const rightTag = locale === "vi" ? " (P)" : " (R)";
    const realmNames: ReadonlyArray<readonly [string, string, string]> = [
      ["Qi Refining", "Luyện Khí", "炼气"], ["Foundation", "Trúc Cơ", "筑基"],
      ["Core Formation", "Kết Đan", "结丹"], ["Nascent Soul", "Nguyên Anh", "元婴"],
      ["Deity Transf.", "Hóa Thần", "化神"],
    ];
    const strokes: readonly ChartStrokeStyle[] = ["solid", "dashed", "solid", "long_dash", "solid"];
    const markers: readonly ChartMarkerStyle[] = ["square", "circle", "triangle", "diamond", "diamond"];
    const series: ChartSeriesSpec[] = [
      { id: "living_pop", label: chartText(locale, "Living Pop", "Dân số sống", "在世人口"), colorVar: POP_REALM_COLOR_VARS.living_pop ?? "--ttd-ink-dark", values: padVals(input.annualSeries.livingPop, n), stroke: "solid", marker: "circle", areaFill: true, subBand: POP_REALM_BANDS.living_pop! },
      ...realmNames.map(([en, vi, zh], r) => ({
        id: `realm_${r}`,
        label: `${chartText(locale, en, vi, zh)}${r >= 2 ? rightTag : ""}`,
        colorVar: POP_REALM_COLOR_VARS[`realm_${r}`] ?? OKABE_ITO_COLOR_VARS[r]!,
        values: extractRealm(input.annualSeries.realmCounts, r, n),
        stroke: strokes[r]!,
        marker: markers[r]!,
        rightAxis: r >= 2,
        areaFill: true,
        subBand: POP_REALM_BANDS[`realm_${r}`]!,
      })),
    ];
    return {
      years, resolutions, series, eras, eventMarkers,
      yAxisHeader: chartText(locale, "Sub-Bands · Population", "Phân dải · Dân số", "分层 · 人口"),
      y2AxisHeader: chartText(locale, "Upper Realms (R)", "Cao cảnh (P)", "高阶 (右)"),
    };
  }

  if (mode === "high_realms") {
    return {
      years, resolutions, eras, eventMarkers,
      yAxisHeader: chartText(locale, "Core & Nascent", "Kết Đan & Nguyên Anh", "结丹与元婴"),
      y2AxisHeader: chartText(locale, "Deity Transf. (R)", "Hóa Thần (P)", "化神 (右)"),
      series: [
        { id: "realm_2", label: chartText(locale, "Core Formation", "Kết Đan", "结丹"), colorVar: OKABE_ITO_COLOR_VARS[0]!, values: extractRealm(input.annualSeries.realmCounts, 2, n), stroke: "solid", marker: "square", areaFill: true },
        { id: "realm_3", label: chartText(locale, "Nascent Soul", "Nguyên Anh", "元婴"), colorVar: OKABE_ITO_COLOR_VARS[2]!, values: extractRealm(input.annualSeries.realmCounts, 3, n), stroke: "long_dash", marker: "diamond" },
        { id: "realm_4", label: chartText(locale, "Deity Transf. · DT (R)", "Hóa Thần · HT (P)", "化神 (右)"), colorVar: OKABE_ITO_COLOR_VARS[1]!, values: extractRealm(input.annualSeries.realmCounts, 4, n), stroke: "solid", marker: "triangle", rightAxis: true },
      ],
    };
  }

  if (mode === "top_sects") {
    const rawTs = input.annualSeries.topSects ?? [];
    const peakBySect = new Map<string, number>();
    const names = new Map<string, string>(Object.entries(sectNames));
    const latestOrder: string[] = [];
    const seenLatest = new Set<string>();
    const sampleCount = Math.min(n, rawTs.length);
    for (let i = sampleCount - 1; i >= 0; i -= 1) {
      for (const entry of rawTs[i] ?? []) {
        const sid = entry.sectId.trim();
        if (sid.length === 0) continue;
        if (entry.sectName && !names.has(sid)) names.set(sid, entry.sectName);
        peakBySect.set(sid, Math.max(peakBySect.get(sid) ?? 0, entry.powerScore));
        if (i === sampleCount - 1 && !seenLatest.has(sid)) { seenLatest.add(sid); latestOrder.push(sid); }
      }
    }
    const ordered = latestOrder.slice(0, 8);
    if (ordered.length < 8) {
      const rest = [...peakBySect.keys()].filter((sid) => !seenLatest.has(sid)).sort((a, b) => (peakBySect.get(b) ?? 0) - (peakBySect.get(a) ?? 0) || a.localeCompare(b));
      for (const sid of rest) { if (ordered.length >= 8) break; ordered.push(sid); }
    }
    const strokes: readonly ChartStrokeStyle[] = ["solid", "dashed", "dotted", "long_dash"];
    const markers: readonly ChartMarkerStyle[] = ["circle", "square", "diamond", "triangle"];
    const series: ChartSeriesSpec[] = ordered.map((sid, si) => ({
      id: sid,
      label: names.get(sid) ?? sid,
      colorVar: OKABE_ITO_COLOR_VARS[si % OKABE_ITO_COLOR_VARS.length]!,
      values: Array.from({ length: n }, (_, i) => (rawTs[i] ?? []).find((e) => e.sectId === sid)?.powerScore ?? 0),
      auxValues: Array.from({ length: n }, (_, i) => (rawTs[i] ?? []).find((e) => e.sectId === sid)?.regions ?? 0),
      isSect: true,
      stroke: strokes[si % 4]!,
      marker: markers[si % 4]!,
      areaFill: si === 0,
    }));
    return { years, resolutions, series, eras, eventMarkers, yAxisHeader: chartText(locale, "Sect Power", "Thực lực tông môn", "宗门实力"), y2AxisHeader: "" };
  }

  if (mode === "flows") {
    return {
      years, resolutions, eras, eventMarkers,
      yAxisHeader: chartText(locale, "Annual Flows", "Sinh tử hằng năm", "年度生灭"),
      y2AxisHeader: chartText(locale, "Active Wars (R)", "Chiến sự (P)", "战事 (右)"),
      series: [
        { id: "births", label: chartText(locale, "Births", "Sinh mới", "新生"), colorVar: OKABE_ITO_COLOR_VARS[2]!, values: padVals(input.annualSeries.births, n), stroke: "solid", marker: "circle", areaFill: true },
        { id: "deaths_nat", label: chartText(locale, "Natural Deaths", "Thọ chung", "寿终"), colorVar: OKABE_ITO_COLOR_VARS[0]!, values: padVals(input.annualSeries.deathsNat, n), stroke: "long_dash", marker: "square" },
        { id: "deaths_viol", label: chartText(locale, "Violent Deaths", "Tử chiến", "殒命"), colorVar: OKABE_ITO_COLOR_VARS[1]!, values: padVals(input.annualSeries.deathsViol, n), stroke: "dashed", marker: "diamond" },
        { id: "active_wars", label: chartText(locale, "Active Wars", "Chiến sự", "战事"), colorVar: OKABE_ITO_COLOR_VARS[3]!, values: padVals(input.annualSeries.activeWars, n), stroke: "dotted", marker: "triangle", rightAxis: true },
      ],
    };
  }

  return {
    years, resolutions, eras, eventMarkers,
    yAxisHeader: chartText(locale, "Spirit Stones (LT)", "Linh thạch (LT)", "灵石 (LT)"),
    y2AxisHeader: chartText(locale, "Cover · Wars (R)", "Dự trữ · Chiến (P)", "备付 · 战事 (右)"),
    series: [
      { id: "money_supply", label: chartText(locale, "Spirit Stones", "Tổng linh thạch", "灵石总量"), colorVar: OKABE_ITO_COLOR_VARS[0]!, values: padVals(input.annualSeries.moneySupply, n), stroke: "solid", marker: "circle", unit: "LT", areaFill: true },
      { id: "gdp_turnover", label: chartText(locale, "Annual Trade", "Lưu thông năm", "年度交易"), colorVar: OKABE_ITO_COLOR_VARS[2]!, values: padVals(input.annualSeries.gdpTurnover, n), stroke: "long_dash", marker: "square", unit: "LT" },
      { id: "commons_min_cover", label: chartText(locale, "Commons Cover", "Dự trữ công trì", "公池备付"), colorVar: OKABE_ITO_COLOR_VARS[4]!, values: padVals(input.annualSeries.commonsMinCover, n), stroke: "dashed", marker: "diamond", rightAxis: true },
      { id: "active_wars", label: chartText(locale, "Active Wars", "Chiến sự", "战事"), colorVar: OKABE_ITO_COLOR_VARS[1]!, values: padVals(input.annualSeries.activeWars, n), stroke: "dotted", marker: "triangle", rightAxis: true },
    ],
  };
}
