/**
 * Interactive multi-series historical chart widget ported 1:1 from v1
 * `src/ui/widgets/historical_chart_canvas.gd` (shared by `Economy` and `WorldLegends`).
 *
 * Supports all 5 v1 modes (`pop_realms`, `high_realms`, `top_sects`, `economy_wars`, `flows`),
 * dual Y-axes (`y` + `y2` ticks & headers), disjoint sub-bands, era bands, event markers
 * (`era` / `ruin` / `gp_shift`), area fills, 5-year bucket shading, Okabe-Ito palette
 * via dynamic CSS custom properties (0 raw `#hex`), and mouse/keyboard crosshair readout.
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import { isImeComposingEvent } from "../input/input_guards.js";
import {
  EVENT_MARKER_COLOR_VARS,
  VALID_CHART_MODES,
  buildChartForMode,
  chartModeLabel,
  chartText,
  computeAxisScale,
  computeLinearXTicks,
  computeSubBandY,
  computeUniqueYTicks,
  fmtChartCompact,
  formatChartYear,
  readCssColor,
  toCssBgVar,
  transformChartVal,
  type ChartEraBand,
  type ChartEventMarker,
  type ChartMarkerStyle,
  type ChartModeId,
  type ChartSeriesSpec,
  type ChartStrokeStyle,
  type LedgerChartInput,
} from "./historical_chart_helpers.js";

export type { ChartEraBand, ChartEventMarker, ChartMarkerStyle, ChartModeId, ChartSeriesSpec, ChartStrokeStyle, LedgerChartInput };

export interface HistoricalChartCanvasProps {
  readonly title?: string;
  readonly years?: readonly number[];
  readonly series?: readonly ChartSeriesSpec[];
  readonly eras?: readonly ChartEraBand[];
  readonly resolutions?: readonly number[];
  readonly eventMarkers?: readonly ChartEventMarker[];
  readonly yAxisHeader?: string;
  readonly y2AxisHeader?: string;
  readonly mode?: ChartModeId;
  readonly availableModes?: readonly ChartModeId[];
  readonly showModeSwitcher?: boolean;
  readonly onModeChange?: (mode: ChartModeId) => void;
  readonly ledger?: LedgerChartInput;
  readonly height?: number;
  readonly locale?: string;
  readonly onYearHover?: (year: number | null) => void;
}

const WRAP_STYLE: CSSProperties = {
  display: "flex", flexDirection: "column", gap: 6, padding: 10, borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-card)", border: "1px solid var(--ttd-sepia-line)",
  color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-body)",
};

const CTRL_BTN_STYLE: CSSProperties = {
  padding: "2px 8px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)", color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-xs)", fontWeight: 600, cursor: "pointer",
};

const CTRL_BTN_ACTIVE_STYLE: CSSProperties = {
  ...CTRL_BTN_STYLE, backgroundColor: "var(--ttd-tab-active-bg)",
  borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-tab-active-fg)",
};

function applyStrokeDash(ctx: CanvasRenderingContext2D, stroke: ChartStrokeStyle | undefined): void {
  ctx.setLineDash(stroke === "dashed" ? [6, 4] : stroke === "dotted" ? [2, 3] : stroke === "long_dash" ? [11, 4] : []);
}

function drawPointMarker(ctx: CanvasRenderingContext2D, marker: ChartMarkerStyle | undefined, px: number, py: number, r: number): void {
  ctx.beginPath();
  if (marker === "square") ctx.rect(px - r, py - r, r * 2, r * 2);
  else if (marker === "diamond") { ctx.moveTo(px, py - r); ctx.lineTo(px + r, py); ctx.lineTo(px, py + r); ctx.lineTo(px - r, py); ctx.closePath(); }
  else if (marker === "triangle") { ctx.moveTo(px, py - r); ctx.lineTo(px + r, py + r); ctx.lineTo(px - r, py + r); ctx.closePath(); }
  else ctx.arc(px, py, r, 0, Math.PI * 2);
  ctx.fill();
}

/** Interactive multi-series historical chart with 5 v1 modes, dual Y-axes, sub-bands, and event ticks. */
export function HistoricalChartCanvas({
  title,
  years: rawYears,
  series: rawSeries,
  eras: rawEras,
  resolutions: rawResolutions,
  eventMarkers: rawEventMarkers,
  yAxisHeader: rawYHeader,
  y2AxisHeader: rawY2Header,
  mode: controlledMode,
  availableModes = VALID_CHART_MODES,
  showModeSwitcher = false,
  onModeChange,
  ledger,
  height = 296,
  locale = "en",
  onYearHover,
}: HistoricalChartCanvasProps) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [internalMode, setInternalMode] = useState<ChartModeId>(controlledMode ?? availableModes[0] ?? "economy_wars");
  const activeMode = controlledMode ?? internalMode;
  const [hiddenIds, setHiddenIds] = useState<ReadonlySet<string>>(() => new Set());
  const [useLogScale, setUseLogScale] = useState(false);
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const [paletteTick, setPaletteTick] = useState(0);
  const [containerW, setContainerW] = useState(520);
  const [dpr, setDpr] = useState<number>(() => (typeof window !== "undefined" ? Math.min(3, window.devicePixelRatio || 1) : 1));
  const lastSizeRef = useRef<{ w: number; h: number; dpr: number }>({ w: 0, h: 0, dpr: 0 });
  const numTag = locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US";

  const built = useMemo(() => (ledger !== undefined ? buildChartForMode(activeMode, ledger, locale) : null), [activeMode, ledger, locale]);
  const years = rawYears ?? built?.years ?? [];
  const series = rawSeries ?? built?.series ?? [];
  const eras = rawEras ?? built?.eras ?? [];
  const resolutions = rawResolutions ?? built?.resolutions ?? [];
  const eventMarkers = rawEventMarkers ?? built?.eventMarkers ?? [];
  const yAxisHeader = rawYHeader ?? built?.yAxisHeader ?? "";
  const y2AxisHeader = rawY2Header ?? built?.y2AxisHeader ?? "";
  const seriesKey = useMemo(() => `${activeMode}|${series.map((s) => s.id).join("|")}`, [activeMode, series]);

  useEffect(() => { setHiddenIds(new Set()); }, [seriesKey]);
  useEffect(() => {
    if (hoverIdx !== null && (years.length === 0 || hoverIdx >= years.length)) { setHoverIdx(null); onYearHover?.(null); }
  }, [hoverIdx, onYearHover, years.length]);

  const yearBounds = useMemo(() => {
    if (years.length === 0) return { minY: 0, maxY: 0 };
    let lo = years[0] ?? 0, hi = lo;
    for (let i = 1; i < years.length; i += 1) { const y = years[i] ?? lo; if (y < lo) lo = y; if (y > hi) hi = y; }
    return { minY: lo, maxY: hi };
  }, [years]);

  useEffect(() => {
    if (typeof document === "undefined" || typeof MutationObserver === "undefined") return undefined;
    const obs = new MutationObserver(() => setPaletteTick((t) => t + 1));
    obs.observe(document.documentElement, { attributes: true, subtree: true, attributeFilter: ["data-colorblind", "data-theme"] });
    return () => obs.disconnect();
  }, []);

  const visibleSeries = useMemo(() => series.filter((s) => !hiddenIds.has(s.id)), [hiddenIds, series]);
  const hasFiveYearBuckets = useMemo(() => resolutions.some((r) => r >= 5), [resolutions]);
  const hasSubBands = useMemo(() => visibleSeries.some((s) => s.subBand !== undefined), [visibleSeries]);
  const hasRightAxis = useMemo(() => !hasSubBands && visibleSeries.some((s) => s.rightAxis === true), [hasSubBands, visibleSeries]);

  useEffect(() => {
    const el = wrapRef.current;
    if (el === null || typeof ResizeObserver === "undefined") return undefined;
    const ro = new ResizeObserver((entries) => setContainerW(Math.max(220, Math.floor(entries[0]?.contentRect.width ?? 520))));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const updateDpr = (): void => setDpr(Math.min(3, window.devicePixelRatio || 1));
    window.addEventListener("resize", updateDpr);
    return () => window.removeEventListener("resize", updateDpr);
  }, []);

  const padL = hasSubBands ? 76 : 58;
  const padR = hasRightAxis ? 56 : 18;
  const padT = 26;
  const padB = 30;
  const plotW = Math.max(80, containerW - padL - padR);
  const plotH = Math.max(80, height - padT - padB);

  const leftSeries = useMemo(() => visibleSeries.filter((s) => !s.rightAxis), [visibleSeries]);
  const rightSeries = useMemo(() => visibleSeries.filter((s) => s.rightAxis === true), [visibleSeries]);
  const leftScale = useMemo(() => computeAxisScale(leftSeries.length > 0 ? leftSeries : visibleSeries, years.length, useLogScale), [leftSeries, useLogScale, visibleSeries, years.length]);
  const rightScale = useMemo(() => computeAxisScale(rightSeries, years.length, useLogScale), [rightSeries, useLogScale, years.length]);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (canvas === null) return;
    if (lastSizeRef.current.w !== containerW || lastSizeRef.current.h !== height || lastSizeRef.current.dpr !== dpr) {
      canvas.width = Math.round(containerW * dpr);
      canvas.height = Math.round(height * dpr);
      lastSizeRef.current = { w: containerW, h: height, dpr };
    }
  }, [containerW, dpr, height]);

  useEffect(() => {
    const canvas = canvasRef.current;
    const wrap = wrapRef.current;
    if (canvas === null || wrap === null) return;
    const ctx = canvas.getContext("2d");
    if (ctx === null) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const bgColor = readCssColor(wrap, "--ttd-parchment-light", "Canvas");
    const axisInk = readCssColor(wrap, "--ttd-ink-dark", "CanvasText");
    const mutedInk = readCssColor(wrap, "--ttd-ink-muted", "GrayText");
    const bandFill = readCssColor(wrap, "--ttd-parchment-recess", "Canvas");
    const borderInk = readCssColor(wrap, "--ttd-parchment-border", "GrayText");
    const accentInk = readCssColor(wrap, "--ttd-ink-gilt", "CanvasText");
    const fontFamily = readCssColor(wrap, "--ttd-font-body", "Georgia, serif");

    ctx.clearRect(0, 0, containerW, height);
    ctx.fillStyle = bgColor;
    ctx.fillRect(padL, padT, plotW, plotH);
    if (years.length === 0) {
      ctx.fillStyle = mutedInk;
      ctx.font = `12px ${fontFamily}`;
      ctx.textAlign = "center";
      ctx.fillText(chartText(locale, "No historical data recorded", "Chưa có dữ liệu lịch sử", "暂无历史记录"), padL + plotW * 0.5, padT + plotH * 0.5);
      return;
    }

    const { minY, maxY } = yearBounds;
    const yearSpan = Math.max(1, maxY - minY);
    const xForYear = (y: number): number => (years.length <= 1 ? padL + plotW * 0.5 : padL + ((y - minY) / yearSpan) * plotW);
    const xForIdx = (i: number): number => xForYear(years[i] ?? minY);
    const yForAxis = (tv: number, right: boolean): number => {
      const sc = right ? rightScale : leftScale;
      return padT + plotH - ((tv - sc.minV) / sc.span) * plotH;
    };

    ctx.save();
    ctx.beginPath();
    ctx.rect(padL, padT, plotW, plotH);
    ctx.clip();

    for (let eIdx = 0; eIdx < eras.length; eIdx += 1) {
      const era = eras[eIdx]!;
      const x0 = padL + Math.max(0, Math.min(1, (era.startYear - minY) / yearSpan)) * plotW;
      const x1 = padL + Math.max(0, Math.min(1, (era.endYear - minY) / yearSpan)) * plotW;
      if (x1 <= x0 + 1) continue;
      ctx.save();
      ctx.globalAlpha = 0.2;
      ctx.fillStyle = era.colorVar ? readCssColor(wrap, era.colorVar, bandFill) : (eIdx % 2 === 0 ? bandFill : bgColor);
      ctx.fillRect(x0, padT, x1 - x0, plotH);
      ctx.globalAlpha = 0.85;
      ctx.fillStyle = accentInk;
      ctx.font = `11px ${fontFamily}`;
      ctx.textAlign = "left";
      if (x1 - x0 - 6 > 12) ctx.fillText(era.label, x0 + 4, padT + 22, x1 - x0 - 6);
      ctx.restore();
    }

    if (resolutions.length > 0) {
      ctx.save();
      ctx.globalAlpha = 0.28;
      ctx.fillStyle = bandFill;
      for (let i = 0; i < years.length; i += 1) {
        const resYears = resolutions[i] ?? 1;
        if (resYears >= 5) {
          const stepW = years.length <= 1 ? Math.min(24, plotW * 0.2) : (resYears / yearSpan) * plotW;
          ctx.fillRect(xForIdx(i) - stepW * 0.5, padT, stepW, plotH);
        }
      }
      ctx.restore();
    }

    for (const ev of eventMarkers) {
      if (ev.year < minY || ev.year > maxY) continue;
      const ex = xForYear(ev.year);
      const evCol = readCssColor(wrap, EVENT_MARKER_COLOR_VARS[ev.kind], accentInk);
      ctx.save();
      ctx.strokeStyle = evCol; ctx.fillStyle = evCol; ctx.globalAlpha = 0.55; ctx.lineWidth = 1.2; ctx.setLineDash([3, 3]);
      ctx.beginPath(); ctx.moveTo(ex, padT); ctx.lineTo(ex, padT + plotH); ctx.stroke();
      ctx.setLineDash([]); ctx.globalAlpha = 0.9;
      drawPointMarker(ctx, ev.kind === "ruin" ? "triangle" : ev.kind === "gp_shift" ? "diamond" : "square", ex, padT + 6, 3.2);
      ctx.restore();
    }

    const yTicks = computeUniqueYTicks(leftScale.minV, leftScale.span, useLogScale, locale, 4);
    const y2Ticks = hasRightAxis ? computeUniqueYTicks(rightScale.minV, rightScale.span, useLogScale, locale, 4) : [];
    ctx.strokeStyle = borderInk; ctx.lineWidth = 0.8;
    if (hasSubBands) {
      for (const s of visibleSeries) {
        if (s.subBand === undefined) continue;
        const bBot = padT + plotH * (1 - s.subBand[0]);
        ctx.beginPath(); ctx.moveTo(padL, bBot); ctx.lineTo(padL + plotW, bBot); ctx.stroke();
      }
    } else {
      for (const tick of yTicks) {
        const y = padT + plotH - tick.frac * plotH;
        ctx.beginPath(); ctx.moveTo(padL, y); ctx.lineTo(padL + plotW, y); ctx.stroke();
      }
    }

    for (const s of visibleSeries) {
      const strokeCol = readCssColor(wrap, s.colorVar, axisInk);
      let bMin = Infinity, bMax = -Infinity;
      if (s.subBand !== undefined) {
        for (let i = 0; i < years.length; i += 1) {
          const v = s.values[i];
          if (v !== undefined && Number.isFinite(v)) { if (v < bMin) bMin = v; if (v > bMax) bMax = v; }
        }
        if (!Number.isFinite(bMin)) { bMin = 0; bMax = 1; }
      }
      const pts: Array<{ readonly i: number; readonly x: number; readonly y: number }> = [];
      for (let i = 0; i < years.length; i += 1) {
        const raw = s.values[i];
        if (raw === undefined || !Number.isFinite(raw)) continue;
        let py: number;
        if (s.subBand !== undefined) py = computeSubBandY(raw, bMin, bMax, s.subBand, padT, plotH);
        else { const tv = transformChartVal(raw, useLogScale); if (tv === null) continue; py = yForAxis(tv, s.rightAxis === true && hasRightAxis); }
        pts.push({ i, x: xForIdx(i), y: py });
      }
      if (pts.length === 0) continue;

      ctx.save();
      ctx.strokeStyle = strokeCol; ctx.fillStyle = strokeCol;
      if (s.areaFill === true && pts.length >= 2) {
        const baseY = s.subBand !== undefined ? padT + plotH * (1 - s.subBand[0]) : padT + plotH;
        ctx.save(); ctx.globalAlpha = s.subBand !== undefined ? 0.16 : 0.13;
        ctx.beginPath(); ctx.moveTo(pts[0]!.x, baseY);
        for (const p of pts) ctx.lineTo(p.x, p.y);
        ctx.lineTo(pts[pts.length - 1]!.x, baseY); ctx.closePath(); ctx.fill(); ctx.restore();
      }
      ctx.lineWidth = 2;
      applyStrokeDash(ctx, s.stroke);
      ctx.beginPath();
      pts.forEach((p, k) => { if (k === 0) ctx.moveTo(p.x, p.y); else ctx.lineTo(p.x, p.y); });
      ctx.stroke(); ctx.setLineDash([]);

      const markerStep = Math.max(1, Math.floor(years.length / 24));
      for (const p of pts) {
        if (p.i === hoverIdx) drawPointMarker(ctx, s.marker, p.x, p.y, 4.8);
        else if (p.i % markerStep === 0 || pts.length <= 12) drawPointMarker(ctx, s.marker, p.x, p.y, 2.6);
      }
      ctx.restore();
    }

    if (hoverIdx !== null && hoverIdx >= 0 && hoverIdx < years.length) {
      const hx = xForIdx(hoverIdx);
      ctx.save(); ctx.strokeStyle = accentInk; ctx.setLineDash([4, 3]);
      ctx.beginPath(); ctx.moveTo(hx, padT); ctx.lineTo(hx, padT + plotH); ctx.stroke(); ctx.restore();
    }
    ctx.restore();

    ctx.fillStyle = accentInk; ctx.font = `600 10px ${fontFamily}`;
    if (yAxisHeader.length > 0) { ctx.textAlign = "left"; ctx.fillText(yAxisHeader, padL, padT - 8); }
    if (hasRightAxis && y2AxisHeader.length > 0) { ctx.textAlign = "right"; ctx.fillText(y2AxisHeader, padL + plotW, padT - 8); }

    ctx.fillStyle = mutedInk; ctx.font = `10px ${fontFamily}`; ctx.textAlign = "right";
    if (hasSubBands) {
      for (const s of visibleSeries) {
        if (s.subBand === undefined) continue;
        const midY = padT + plotH * (1 - (s.subBand[0] + s.subBand[1]) * 0.5);
        const maxVal = s.values.reduce((acc, v) => (Number.isFinite(v) && v > acc ? v : acc), 0);
        ctx.fillStyle = readCssColor(wrap, s.colorVar, mutedInk);
        ctx.fillText(fmtChartCompact(maxVal, locale), padL - 6, midY + 3);
      }
    } else {
      for (const tick of yTicks) ctx.fillText(tick.label, padL - 6, padT + plotH - tick.frac * plotH + 4);
    }

    if (hasRightAxis) {
      ctx.fillStyle = mutedInk; ctx.textAlign = "left";
      for (const tick of y2Ticks) ctx.fillText(tick.label, padL + plotW + 6, padT + plotH - tick.frac * plotH + 4);
    }

    ctx.fillStyle = mutedInk; ctx.textAlign = "center";
    for (const yearVal of computeLinearXTicks(minY, maxY, 6)) ctx.fillText(formatChartYear(yearVal, locale), xForYear(yearVal), padT + plotH + 17);
    ctx.strokeStyle = axisInk; ctx.lineWidth = 1; ctx.strokeRect(padL, padT, plotW, plotH);
  }, [
    containerW, dpr, eras, eventMarkers, hasRightAxis, hasSubBands, height, hoverIdx, leftScale, locale,
    padL, padR, paletteTick, plotH, plotW, resolutions, rightScale, useLogScale, visibleSeries, y2AxisHeader, yAxisHeader, yearBounds, years,
  ]);

  const toggleSeries = (id: string): void => {
    setHiddenIds((prev) => { const next = new Set(prev); if (next.has(id)) next.delete(id); else next.add(id); return next; });
  };

  const handlePointerMove = (clientX: number): void => {
    const rect = canvasRef.current?.getBoundingClientRect();
    if (!rect || years.length === 0) return;
    const { minY, maxY } = yearBounds;
    const targetYear = minY + Math.max(0, Math.min(1, (clientX - rect.left - padL) / Math.max(1, plotW))) * Math.max(1, maxY - minY);
    let bestIdx = 0, bestDist = Infinity;
    for (let i = 0; i < years.length; i += 1) {
      const d = Math.abs((years[i] ?? minY) - targetYear);
      if (d < bestDist) { bestDist = d; bestIdx = i; }
    }
    if (bestIdx !== hoverIdx) { setHoverIdx(bestIdx); onYearHover?.(years[bestIdx] ?? null); }
  };

  const activeYear = hoverIdx !== null ? (years[hoverIdx] ?? null) : null;
  const activeEvents = useMemo(() => (activeYear === null ? [] : eventMarkers.filter((e) => e.year === activeYear)), [activeYear, eventMarkers]);
  const { minY, maxY } = yearBounds;
  const tooltipOnLeft = activeYear !== null && maxY > minY ? (activeYear - minY) / Math.max(1, maxY - minY) > 0.55 : false;
  const switchMode = (next: ChartModeId): void => { setInternalMode(next); onModeChange?.(next); };

  return (
    <div ref={wrapRef} style={WRAP_STYLE} data-testid="historical-chart-canvas" data-chart-mode={activeMode}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
        {title !== undefined && <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)" }}>{title}</strong>}
        {showModeSwitcher && availableModes.length > 1 && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }} data-testid="chart-mode-switcher">
            {availableModes.map((m) => (
              <button key={m} type="button" aria-pressed={activeMode === m} data-testid={`chart-mode-${m}`} style={activeMode === m ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE} onClick={() => switchMode(m)}>
                {chartModeLabel(m, locale)}
              </button>
            ))}
          </div>
        )}
        <div style={{ display: "flex", gap: 4, marginLeft: "auto" }}>
          <button type="button" aria-pressed={!useLogScale} style={!useLogScale ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE} onClick={() => setUseLogScale(false)} data-testid="chart-scale-linear">
            {chartText(locale, "Linear", "Tuyến tính", "线性")}
          </button>
          <button type="button" aria-pressed={useLogScale} style={useLogScale ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE} onClick={() => setUseLogScale(true)} data-testid="chart-scale-log">
            Log10
          </button>
        </div>
      </div>

      <div style={{ position: "relative" }}>
        <canvas
          ref={canvasRef}
          tabIndex={0}
          role="img"
          aria-label={title ?? chartModeLabel(activeMode, locale)}
          style={{ width: "100%", height, display: "block", cursor: "crosshair", outlineOffset: 2 }}
          onMouseMove={(ev) => handlePointerMove(ev.clientX)}
          onMouseLeave={() => { setHoverIdx(null); onYearHover?.(null); }}
          onKeyDown={(ev) => {
            if (isImeComposingEvent(ev.nativeEvent) || years.length === 0) return;
            if (ev.key === "ArrowLeft" || ev.key === "ArrowRight") {
              ev.preventDefault();
              const next = ev.key === "ArrowLeft" ? Math.max(0, (hoverIdx ?? years.length - 1) - 1) : Math.min(years.length - 1, (hoverIdx ?? -1) + 1);
              setHoverIdx(next); onYearHover?.(years[next] ?? null);
            }
          }}
        />
        {activeYear !== null && hoverIdx !== null && (
          <div data-testid="chart-hover-tooltip" style={{ position: "absolute", top: 6, ...(tooltipOnLeft ? { left: padL + 8 } : { right: padR + 8 }), padding: "5px 8px", borderRadius: 3, backgroundColor: "var(--ttd-parchment-light)", border: "1px solid var(--ttd-ink-gilt)", boxShadow: "0 3px 8px var(--ttd-shadow)", fontSize: "var(--ttd-text-xs)", pointerEvents: "none", maxWidth: 240 }}>
            <div style={{ fontWeight: 700, marginBottom: 2 }}>
              {chartText(locale, `Year ${activeYear}`, `Năm ${activeYear}`, `${activeYear} 年`)}
              {(resolutions[hoverIdx] ?? 1) >= 5 ? ` · ${chartText(locale, "5-yr bucket", "Mốc 5 năm", "五年汇总")}` : ""}
            </div>
            {visibleSeries.map((s) => {
              const val = s.values[hoverIdx];
              const aux = s.auxValues?.[hoverIdx];
              return (
                <div key={s.id} style={{ display: "flex", alignItems: "center", gap: 5 }}>
                  <span style={{ width: 8, height: 8, borderRadius: 2, backgroundColor: toCssBgVar(s.colorVar), display: "inline-block" }} />
                  <span>{s.label}:</span>
                  <strong style={{ marginLeft: "auto" }}>
                    {val !== undefined && Number.isFinite(val) ? val.toLocaleString(numTag) : "—"}
                    {s.isSect && aux !== undefined ? ` · ${Math.round(aux)} reg` : s.unit ? ` ${s.unit}` : ""}
                  </strong>
                </div>
              );
            })}
            {activeEvents.map((ev, idx) => (
              <div key={`${ev.kind}-${idx}`} style={{ marginTop: 3, paddingTop: 2, borderTop: "1px solid var(--ttd-parchment-border)", color: toCssBgVar(EVENT_MARKER_COLOR_VARS[ev.kind]) }}>
                <strong>{ev.kind.toUpperCase()}:</strong> {ev.label}
              </div>
            ))}
          </div>
        )}
      </div>

      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
        {series.map((s) => {
          const hidden = hiddenIds.has(s.id);
          return (
            <button key={s.id} type="button" onClick={() => toggleSeries(s.id)} aria-pressed={!hidden} data-testid={`chart-legend-${s.id}`} style={{ ...CTRL_BTN_STYLE, display: "inline-flex", alignItems: "center", gap: 5, opacity: hidden ? 0.45 : 1 }}>
              <span style={{ width: 10, height: 3, backgroundColor: toCssBgVar(s.colorVar), display: "inline-block" }} />
              <span>{s.label}</span>
            </button>
          );
        })}
        {hasFiveYearBuckets && (
          <span style={{ marginLeft: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {chartText(locale, "Shaded bands: 5-year buckets", "Vùng tô: mốc 5 năm", "阴影区：五年汇总")}
          </span>
        )}
      </div>
    </div>
  );
}
