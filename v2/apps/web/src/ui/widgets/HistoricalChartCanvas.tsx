/**
 * Interactive multi-series historical chart widget ported from v1
 * `src/ui/widgets/historical_chart_canvas.gd` (ready for `WorldLegends` & `Economy`
 * once time-series snapshots are exposed on their view DTOs).
 *
 * Zero raw `#hex` literals; reads active CSS custom properties dynamically and
 * re-resolves palette when `data-colorblind` changes.
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import { isImeComposingEvent } from "../input/input_guards.js";
import {
  chartText,
  computeLinearXTicks,
  computeUniqueYTicks,
  formatChartYear,
  readCssColor,
  toCssBgVar,
  transformChartVal,
} from "./historical_chart_helpers.js";

export type ChartStrokeStyle = "solid" | "dashed" | "dotted";
export type ChartMarkerStyle = "circle" | "square" | "diamond" | "triangle";

export interface ChartSeriesSpec {
  readonly id: string;
  readonly label: string;
  readonly colorVar: string;
  readonly values: readonly number[];
  readonly stroke?: ChartStrokeStyle;
  readonly marker?: ChartMarkerStyle;
  readonly unit?: string;
}

export interface ChartEraBand {
  readonly id: string;
  readonly label: string;
  readonly startYear: number;
  readonly endYear: number;
  readonly colorVar?: string;
}

export interface HistoricalChartCanvasProps {
  readonly title?: string;
  readonly years: readonly number[];
  readonly series: readonly ChartSeriesSpec[];
  readonly eras?: readonly ChartEraBand[];
  readonly resolutions?: readonly number[];
  readonly height?: number;
  readonly locale?: string;
  readonly onYearHover?: (year: number | null) => void;
}

const WRAP_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: 10,
  borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-card)",
  border: "1px solid var(--ttd-sepia-line)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
};

const CTRL_BTN_STYLE: CSSProperties = {
  padding: "2px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
};

const CTRL_BTN_ACTIVE_STYLE: CSSProperties = {
  ...CTRL_BTN_STYLE,
  backgroundColor: "var(--ttd-tab-active-bg)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-tab-active-fg)",
};

/** Interactive multi-series historical chart with hover crosshair, era bands, legend toggles, and log scale. */
export function HistoricalChartCanvas({
  title,
  years,
  series,
  eras = [],
  resolutions = [],
  height = 280,
  locale = "en",
  onYearHover,
}: HistoricalChartCanvasProps) {
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [hiddenIds, setHiddenIds] = useState<ReadonlySet<string>>(() => new Set());
  const [useLogScale, setUseLogScale] = useState(false);
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const [paletteTick, setPaletteTick] = useState(0);
  const [containerW, setContainerW] = useState(480);
  const [dpr, setDpr] = useState<number>(() =>
    typeof window !== "undefined" ? Math.min(3, window.devicePixelRatio || 1) : 1,
  );
  const lastSizeRef = useRef<{ w: number; h: number; dpr: number }>({ w: 0, h: 0, dpr: 0 });
  const numTag = locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US";
  const seriesKey = useMemo(() => series.map((s) => s.id).join("|"), [series]);

  // Reset hidden series when chart mode or series set changes (`RC508-P2-15`).
  useEffect(() => {
    setHiddenIds(new Set());
  }, [seriesKey]);

  // Clamp hover index whenever `years` shrinks (`RC608-P3-07`).
  useEffect(() => {
    if (hoverIdx !== null && (years.length === 0 || hoverIdx >= years.length)) {
      setHoverIdx(null);
      onYearHover?.(null);
    }
  }, [hoverIdx, onYearHover, years.length]);

  const yearBounds = useMemo(() => {
    if (years.length === 0) return { minY: 0, maxY: 0 };
    let lo = years[0] ?? 0;
    let hi = lo;
    for (let i = 1; i < years.length; i += 1) {
      const y = years[i] ?? lo;
      if (y < lo) lo = y;
      if (y > hi) hi = y;
    }
    return { minY: lo, maxY: hi };
  }, [years]);

  // Re-resolve CSS custom property colors when `data-colorblind` changes live (`RC508-P2-15`).
  useEffect(() => {
    if (typeof document === "undefined" || typeof MutationObserver === "undefined") return undefined;
    const obs = new MutationObserver(() => setPaletteTick((t) => t + 1));
    obs.observe(document.documentElement, {
      attributes: true,
      subtree: true,
      attributeFilter: ["data-colorblind", "data-theme"],
    });
    return () => obs.disconnect();
  }, []);

  const visibleSeries = useMemo(
    () => series.filter((s) => !hiddenIds.has(s.id)),
    [hiddenIds, series],
  );
  const hasFiveYearBuckets = useMemo(() => resolutions.some((r) => r >= 5), [resolutions]);

  useEffect(() => {
    const el = wrapRef.current;
    if (el === null || typeof ResizeObserver === "undefined") return undefined;
    const ro = new ResizeObserver((entries) => {
      const w = entries[0]?.contentRect.width ?? 480;
      setContainerW(Math.max(160, Math.floor(w)));
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const updateDpr = (): void => setDpr(Math.min(3, window.devicePixelRatio || 1));
    window.addEventListener("resize", updateDpr);
    return () => window.removeEventListener("resize", updateDpr);
  }, []);

  const padL = 56;
  const padR = 16;
  const padT = 22;
  const padB = 30;
  const plotW = Math.max(80, containerW - padL - padR);
  const plotH = Math.max(80, height - padT - padB);

  const scale = useMemo(() => {
    let minV = 0;
    let maxV = 1;
    let seeded = false;
    for (const s of visibleSeries) {
      for (let i = 0; i < years.length; i += 1) {
        const raw = s.values[i];
        if (raw === undefined) continue;
        const tv = transformChartVal(raw, useLogScale);
        if (tv === null) continue;
        if (!seeded) {
          minV = Math.min(0, tv);
          maxV = tv;
          seeded = true;
        } else {
          if (tv < minV) minV = tv;
          if (tv > maxV) maxV = tv;
        }
      }
    }
    if (maxV <= minV) maxV = minV + 1;
    const span = Math.max(1e-4, maxV - minV);
    return { minV, maxV: maxV + span * 0.08, span: span * 1.08 };
  }, [useLogScale, visibleSeries, years.length]);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (canvas === null) return;
    if (
      lastSizeRef.current.w !== containerW ||
      lastSizeRef.current.h !== height ||
      lastSizeRef.current.dpr !== dpr
    ) {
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

    ctx.clearRect(0, 0, containerW, height);
    ctx.fillStyle = bgColor;
    ctx.fillRect(padL, padT, plotW, plotH);

    const fontFamily = readCssColor(wrap, "--ttd-font-body", "Georgia, serif");
    if (years.length === 0) {
      ctx.fillStyle = mutedInk;
      ctx.font = `12px ${fontFamily}`;
      ctx.textAlign = "center";
      ctx.fillText(
        chartText(locale, "No historical data recorded", "Chưa có dữ liệu lịch sử", "暂无历史记录"),
        padL + plotW * 0.5,
        padT + plotH * 0.5,
      );
      return;
    }

    const { minY, maxY } = yearBounds;
    const yearSpan = Math.max(1, maxY - minY);
    const xForYear = (y: number): number =>
      years.length <= 1 ? padL + plotW * 0.5 : padL + ((y - minY) / yearSpan) * plotW;
    const xForIdx = (i: number): number => xForYear(years[i] ?? minY);
    const yForTransformed = (tv: number): number =>
      padT + plotH - ((tv - scale.minV) / scale.span) * plotH;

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
      ctx.globalAlpha = 0.22;
      ctx.fillStyle = era.colorVar ? readCssColor(wrap, era.colorVar, bandFill) : (eIdx % 2 === 0 ? bandFill : bgColor);
      ctx.fillRect(x0, padT, x1 - x0, plotH);
      ctx.globalAlpha = 0.85;
      ctx.fillStyle = accentInk;
      ctx.font = `11px ${fontFamily}`;
      ctx.textAlign = "left";
      const maxLabelW = Math.max(0, x1 - x0 - 6);
      if (maxLabelW > 12) ctx.fillText(era.label, x0 + 4, padT + 13, maxLabelW);
      ctx.restore();
    }

    if (resolutions.length > 0) {
      ctx.save();
      ctx.globalAlpha = 0.28;
      ctx.fillStyle = bandFill;
      for (let i = 0; i < years.length; i += 1) {
        const resYears = resolutions[i] ?? 1;
        if (resYears >= 5) {
          const x = xForIdx(i);
          const stepW = years.length <= 1 ? Math.min(24, plotW * 0.2) : (resYears / yearSpan) * plotW;
          ctx.fillRect(x - stepW * 0.5, padT, stepW, plotH);
        }
      }
      ctx.restore();
    }

    ctx.strokeStyle = borderInk;
    ctx.lineWidth = 0.8;
    const yTicks = computeUniqueYTicks(scale.minV, scale.span, useLogScale, locale, 4);
    for (const tick of yTicks) {
      const y = padT + plotH - tick.frac * plotH;
      ctx.beginPath();
      ctx.moveTo(padL, y);
      ctx.lineTo(padL + plotW, y);
      ctx.stroke();
    }

    for (const s of visibleSeries) {
      const strokeCol = readCssColor(wrap, s.colorVar, axisInk);
      ctx.save();
      ctx.strokeStyle = strokeCol;
      ctx.fillStyle = strokeCol;
      ctx.lineWidth = 2;
      if (s.stroke === "dashed") ctx.setLineDash([6, 4]);
      else if (s.stroke === "dotted") ctx.setLineDash([2, 3]);
      else ctx.setLineDash([]);
      ctx.beginPath();
      let penDown = false;
      for (let i = 0; i < years.length; i += 1) {
        const raw = s.values[i];
        const tv = raw === undefined ? null : transformChartVal(raw, useLogScale);
        if (tv === null) {
          penDown = false;
          continue;
        }
        const px = xForIdx(i);
        const py = yForTransformed(tv);
        if (!penDown) {
          ctx.moveTo(px, py);
          penDown = true;
        } else {
          ctx.lineTo(px, py);
        }
      }
      ctx.stroke();
      ctx.setLineDash([]);

      const drawMarker = (i: number, r: number): void => {
        const raw = s.values[i];
        const tv = raw === undefined ? null : transformChartVal(raw, useLogScale);
        if (tv === null) return;
        const px = xForIdx(i);
        const py = yForTransformed(tv);
        ctx.beginPath();
        if (s.marker === "square") ctx.rect(px - r, py - r, r * 2, r * 2);
        else if (s.marker === "diamond") {
          ctx.moveTo(px, py - r);
          ctx.lineTo(px + r, py);
          ctx.lineTo(px, py + r);
          ctx.lineTo(px - r, py);
          ctx.closePath();
        } else if (s.marker === "triangle") {
          ctx.moveTo(px, py - r);
          ctx.lineTo(px + r, py + r);
          ctx.lineTo(px - r, py + r);
          ctx.closePath();
        } else {
          ctx.arc(px, py, r, 0, Math.PI * 2);
        }
        ctx.fill();
      };
      const markerStep = Math.max(1, Math.floor(years.length / 24));
      for (let i = 0; i < years.length; i += markerStep) {
        if (i !== hoverIdx) drawMarker(i, 2.6);
      }
      if (hoverIdx !== null && hoverIdx >= 0 && hoverIdx < years.length) {
        drawMarker(hoverIdx, 4.8);
      }
      ctx.restore();
    }

    if (hoverIdx !== null && hoverIdx >= 0 && hoverIdx < years.length) {
      const hx = xForIdx(hoverIdx);
      ctx.save();
      ctx.strokeStyle = accentInk;
      ctx.setLineDash([4, 3]);
      ctx.beginPath();
      ctx.moveTo(hx, padT);
      ctx.lineTo(hx, padT + plotH);
      ctx.stroke();
      ctx.restore();
    }
    ctx.restore();

    ctx.fillStyle = mutedInk;
    ctx.font = `11px ${fontFamily}`;
    ctx.textAlign = "right";
    for (const tick of yTicks) {
      const y = padT + plotH - tick.frac * plotH;
      ctx.fillText(tick.label, padL - 6, y + 4);
    }

    ctx.textAlign = "center";
    for (const yearVal of computeLinearXTicks(minY, maxY, 6)) {
      ctx.fillText(formatChartYear(yearVal, locale), xForYear(yearVal), padT + plotH + 17);
    }

    ctx.strokeStyle = axisInk;
    ctx.lineWidth = 1;
    ctx.strokeRect(padL, padT, plotW, plotH);
  }, [containerW, dpr, eras, height, hoverIdx, locale, paletteTick, plotH, plotW, resolutions, scale, useLogScale, visibleSeries, yearBounds, years]);

  const toggleSeries = (id: string): void => {
    setHiddenIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  const handlePointerMove = (clientX: number): void => {
    const rect = canvasRef.current?.getBoundingClientRect();
    if (!rect || years.length === 0) return;
    const { minY, maxY } = yearBounds;
    const yearSpan = Math.max(1, maxY - minY);
    const relX = clientX - rect.left - padL;
    const frac = Math.max(0, Math.min(1, relX / Math.max(1, plotW)));
    const targetYear = minY + frac * yearSpan;
    let bestIdx = 0;
    let bestDist = Infinity;
    for (let i = 0; i < years.length; i += 1) {
      const d = Math.abs((years[i] ?? minY) - targetYear);
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    if (bestIdx !== hoverIdx) {
      setHoverIdx(bestIdx);
      onYearHover?.(years[bestIdx] ?? null);
    }
  };

  const activeYear = hoverIdx !== null ? (years[hoverIdx] ?? null) : null;
  const { minY, maxY } = yearBounds;
  const yearFrac =
    activeYear !== null && maxY > minY ? (activeYear - minY) / Math.max(1, maxY - minY) : 0;
  const tooltipOnLeft = yearFrac > 0.55;

  return (
    <div ref={wrapRef} style={WRAP_STYLE} data-testid="historical-chart-canvas">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        {title !== undefined && (
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)" }}>
            {title}
          </strong>
        )}
        <div style={{ display: "flex", gap: 4, marginLeft: "auto" }}>
          <button
            type="button"
            aria-pressed={!useLogScale}
            style={!useLogScale ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE}
            onClick={() => setUseLogScale(false)}
            data-testid="chart-scale-linear"
          >
            {chartText(locale, "Linear", "Tuyến tính", "线性")}
          </button>
          <button
            type="button"
            aria-pressed={useLogScale}
            style={useLogScale ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE}
            onClick={() => setUseLogScale(true)}
            data-testid="chart-scale-log"
          >
            Log10
          </button>
        </div>
      </div>

      <div style={{ position: "relative" }}>
        <canvas
          ref={canvasRef}
          tabIndex={0}
          role="img"
          aria-label={title ?? chartText(locale, "Historical Chart", "Biểu đồ lịch sử", "历史趋势图")}
          style={{ width: "100%", height, display: "block", cursor: "crosshair", outlineOffset: 2 }}
          onMouseMove={(ev) => handlePointerMove(ev.clientX)}
          onMouseLeave={() => {
            setHoverIdx(null);
            onYearHover?.(null);
          }}
          onKeyDown={(ev) => {
            if (isImeComposingEvent(ev.nativeEvent) || years.length === 0) return;
            if (ev.key === "ArrowLeft") {
              ev.preventDefault();
              const next = Math.max(0, (hoverIdx ?? years.length - 1) - 1);
              setHoverIdx(next);
              onYearHover?.(years[next] ?? null);
            } else if (ev.key === "ArrowRight") {
              ev.preventDefault();
              const next = Math.min(years.length - 1, (hoverIdx ?? -1) + 1);
              setHoverIdx(next);
              onYearHover?.(years[next] ?? null);
            }
          }}
        />
        {activeYear !== null && hoverIdx !== null && (
          <div
            data-testid="chart-hover-tooltip"
            style={{
              position: "absolute",
              top: 6,
              ...(tooltipOnLeft ? { left: padL + 8 } : { right: 22 }),
              padding: "5px 8px",
              borderRadius: 3,
              backgroundColor: "var(--ttd-parchment-light)",
              border: "1px solid var(--ttd-ink-gilt)",
              boxShadow: "0 3px 8px var(--ttd-shadow)",
              fontSize: "var(--ttd-text-xs)",
              pointerEvents: "none",
            }}
          >
            <div style={{ fontWeight: 700, marginBottom: 2 }}>
              {chartText(locale, `Year ${activeYear}`, `Năm ${activeYear}`, `${activeYear} 年`)}
            </div>
            {visibleSeries.map((s) => (
              <div key={s.id} style={{ display: "flex", alignItems: "center", gap: 5 }}>
                <span style={{ width: 8, height: 8, borderRadius: 2, backgroundColor: toCssBgVar(s.colorVar), display: "inline-block" }} />
                <span>{s.label}:</span>
                <strong style={{ marginLeft: "auto" }}>
                  {s.values[hoverIdx] !== undefined && Number.isFinite(s.values[hoverIdx])
                    ? s.values[hoverIdx]!.toLocaleString(numTag)
                    : "—"}
                  {s.unit ? ` ${s.unit}` : ""}
                </strong>
              </div>
            ))}
          </div>
        )}
      </div>

      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
        {series.map((s) => {
          const hidden = hiddenIds.has(s.id);
          return (
            <button
              key={s.id}
              type="button"
              onClick={() => toggleSeries(s.id)}
              aria-pressed={!hidden}
              data-testid={`chart-legend-${s.id}`}
              style={{
                ...CTRL_BTN_STYLE,
                display: "inline-flex",
                alignItems: "center",
                gap: 5,
                opacity: hidden ? 0.45 : 1,
              }}
            >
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
