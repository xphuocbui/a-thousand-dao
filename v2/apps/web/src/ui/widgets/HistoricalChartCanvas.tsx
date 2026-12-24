/**
 * Interactive multi-series historical chart widget ported from v1
 * `src/ui/widgets/historical_chart_canvas.gd` (for `WorldLegends` & `Economy`).
 *
 * Features:
 * - High-DPI HTML5 `<canvas>` rendering with zero raw `#hex` literals (reads active
 *   CSS custom properties dynamically from `rosewood.css` via `getComputedStyle`).
 * - Dynamic Era background bands & 5-year downsampled bucket shading.
 * - Distinct stroke patterns (`solid`, `dashed`, `dotted`) + point markers (`circle`, `square`, `diamond`, `triangle`).
 * - Clickable legend toggles, linear/log scale toggle, mouse hover crosshair tooltip, and
 *   keyboard Left/Right scrub (`aria-label` + accessible readout).
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";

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

function readCssColor(el: HTMLElement | null, varExpr: string, fallback: string): string {
  if (el === null || typeof window === "undefined") return fallback;
  const match = /var\((--[a-zA-Z0-9-]+)\)/.exec(varExpr);
  const name = match !== null ? match[1]! : varExpr;
  const resolved = window.getComputedStyle(el).getPropertyValue(name).trim();
  return resolved.length > 0 ? resolved : fallback;
}

function transformVal(v: number, useLog: boolean): number {
  if (!Number.isFinite(v)) return 0;
  return useLog ? Math.log10(Math.max(0, v) + 1) : v;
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
  const [containerW, setContainerW] = useState(640);

  const visibleSeries = useMemo(
    () => series.filter((s) => !hiddenIds.has(s.id)),
    [hiddenIds, series],
  );

  useEffect(() => {
    const el = wrapRef.current;
    if (el === null || typeof ResizeObserver === "undefined") return undefined;
    const ro = new ResizeObserver((entries) => {
      const w = entries[0]?.contentRect.width ?? 640;
      setContainerW(Math.max(280, Math.floor(w - 20)));
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  const padL = 52;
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
        const tv = transformVal(s.values[i] ?? 0, useLogScale);
        if (!seeded) {
          minV = Math.min(0, tv);
          maxV = Math.max(1, tv);
          seeded = true;
        } else {
          if (tv < minV) minV = tv;
          if (tv > maxV) maxV = tv;
        }
      }
    }
    const span = Math.max(1e-4, maxV - minV);
    return { minV, maxV: maxV + span * 0.08, span: span * 1.08 };
  }, [useLogScale, visibleSeries, years.length]);

  useEffect(() => {
    const canvas = canvasRef.current;
    const wrap = wrapRef.current;
    if (canvas === null || wrap === null) return;
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    canvas.width = Math.round(containerW * dpr);
    canvas.height = Math.round(height * dpr);
    const ctx = canvas.getContext("2d");
    if (ctx === null) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const bgColor = readCssColor(wrap, "--ttd-parchment-light", "ivory");
    const axisInk = readCssColor(wrap, "--ttd-ink-dark", "black");
    const mutedInk = readCssColor(wrap, "--ttd-ink-muted", "gray");
    const bandFill = readCssColor(wrap, "--ttd-parchment-recess", "tan");
    const borderInk = readCssColor(wrap, "--ttd-parchment-border", "saddlebrown");
    const accentInk = readCssColor(wrap, "--ttd-ink-gilt", "darkgoldenrod");

    ctx.clearRect(0, 0, containerW, height);
    ctx.fillStyle = bgColor;
    ctx.fillRect(padL, padT, plotW, plotH);

    if (years.length === 0) {
      ctx.fillStyle = mutedInk;
      ctx.font = "12px Georgia, serif";
      ctx.textAlign = "center";
      ctx.fillText(locale === "vi" ? "Chưa có dữ liệu lịch sử" : "No historical data recorded", padL + plotW * 0.5, padT + plotH * 0.5);
      return;
    }

    const xForIdx = (i: number): number =>
      years.length <= 1 ? padL + plotW * 0.5 : padL + (i / (years.length - 1)) * plotW;
    const yForVal = (v: number): number =>
      padT + plotH - ((transformVal(v, useLogScale) - scale.minV) / scale.span) * plotH;

    // 1. Era background bands
    const minY = years[0] ?? 0;
    const maxY = years[years.length - 1] ?? minY;
    const yearSpan = Math.max(1, maxY - minY);
    ctx.save();
    for (let eIdx = 0; eIdx < eras.length; eIdx += 1) {
      const era = eras[eIdx]!;
      const x0 = padL + Math.max(0, Math.min(1, (era.startYear - minY) / yearSpan)) * plotW;
      const x1 = padL + Math.max(0, Math.min(1, (era.endYear - minY) / yearSpan)) * plotW;
      if (x1 <= x0 + 1) continue;
      ctx.globalAlpha = 0.22;
      ctx.fillStyle = era.colorVar ? readCssColor(wrap, era.colorVar, bandFill) : (eIdx % 2 === 0 ? bandFill : bgColor);
      ctx.fillRect(x0, padT, x1 - x0, plotH);
      ctx.globalAlpha = 0.85;
      ctx.fillStyle = accentInk;
      ctx.font = "10px Georgia, serif";
      ctx.textAlign = "left";
      ctx.fillText(era.label, x0 + 4, padT + 12);
    }
    ctx.restore();

    // 2. 5-year downsampled bucket shading
    if (resolutions.length > 0) {
      ctx.save();
      ctx.globalAlpha = 0.28;
      ctx.fillStyle = bandFill;
      for (let i = 0; i < years.length; i += 1) {
        if ((resolutions[i] ?? 1) >= 5) {
          const x = xForIdx(i);
          const stepW = plotW / Math.max(1, years.length - 1);
          ctx.fillRect(x - stepW * 0.5, padT, stepW, plotH);
        }
      }
      ctx.restore();
    }

    // 3. Grid lines & axis ticks
    ctx.strokeStyle = borderInk;
    ctx.lineWidth = 0.8;
    ctx.fillStyle = mutedInk;
    ctx.font = "10px Georgia, serif";
    ctx.textAlign = "right";
    for (let g = 0; g <= 4; g += 1) {
      const frac = g / 4;
      const y = padT + plotH - frac * plotH;
      const rawTv = scale.minV + frac * scale.span;
      const labelNum = useLogScale ? Math.pow(10, rawTv) - 1 : rawTv;
      ctx.beginPath();
      ctx.moveTo(padL, y);
      ctx.lineTo(padL + plotW, y);
      ctx.stroke();
      ctx.fillText(Math.round(labelNum).toLocaleString("en-US"), padL - 6, y + 3);
    }

    ctx.textAlign = "center";
    const xTicks = Math.min(6, years.length);
    for (let t = 0; t < xTicks; t += 1) {
      const idx = xTicks <= 1 ? 0 : Math.round((t / (xTicks - 1)) * (years.length - 1));
      ctx.fillText(`Y${years[idx]}`, xForIdx(idx), padT + plotH + 16);
    }

    // 4. Series lines & markers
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
      for (let i = 0; i < years.length; i += 1) {
        const px = xForIdx(i);
        const py = yForVal(s.values[i] ?? 0);
        if (i === 0) ctx.moveTo(px, py);
        else ctx.lineTo(px, py);
      }
      ctx.stroke();
      ctx.setLineDash([]);

      const markerStep = Math.max(1, Math.floor(years.length / 24));
      for (let i = 0; i < years.length; i += markerStep) {
        const px = xForIdx(i);
        const py = yForVal(s.values[i] ?? 0);
        const r = i === hoverIdx ? 4.5 : 2.6;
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
      }
      ctx.restore();
    }

    // 5. Plot border + interactive crosshair
    ctx.strokeStyle = axisInk;
    ctx.lineWidth = 1;
    ctx.strokeRect(padL, padT, plotW, plotH);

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
  }, [containerW, eras, height, hoverIdx, locale, plotH, plotW, resolutions, scale, useLogScale, visibleSeries, years]);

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
    const relX = clientX - rect.left - padL;
    const frac = Math.max(0, Math.min(1, relX / Math.max(1, plotW)));
    const idx = Math.round(frac * (years.length - 1));
    if (idx !== hoverIdx) {
      setHoverIdx(idx);
      onYearHover?.(years[idx] ?? null);
    }
  };

  const activeYear = hoverIdx !== null ? (years[hoverIdx] ?? null) : null;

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
            style={!useLogScale ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE}
            onClick={() => setUseLogScale(false)}
            data-testid="chart-scale-linear"
          >
            {locale === "vi" ? "Tuyến tính" : "Linear"}
          </button>
          <button
            type="button"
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
          aria-label={title ?? "Historical Chart"}
          style={{ width: containerW, height, display: "block", cursor: "crosshair", outline: "none" }}
          onMouseMove={(ev) => handlePointerMove(ev.clientX)}
          onMouseLeave={() => {
            setHoverIdx(null);
            onYearHover?.(null);
          }}
          onKeyDown={(ev) => {
            if (years.length === 0) return;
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
              right: 22,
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
              {locale === "vi" ? `Năm ${activeYear}` : `Year ${activeYear}`}
            </div>
            {visibleSeries.map((s) => (
              <div key={s.id} style={{ display: "flex", alignItems: "center", gap: 5 }}>
                <span style={{ width: 8, height: 8, borderRadius: 2, backgroundColor: s.colorVar, display: "inline-block" }} />
                <span>{s.label}:</span>
                <strong style={{ marginLeft: "auto" }}>
                  {(s.values[hoverIdx] ?? 0).toLocaleString("en-US")}{s.unit ? ` ${s.unit}` : ""}
                </strong>
              </div>
            ))}
          </div>
        )}
      </div>

      <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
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
              <span style={{ width: 10, height: 3, backgroundColor: s.colorVar, display: "inline-block" }} />
              <span>{s.label}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
