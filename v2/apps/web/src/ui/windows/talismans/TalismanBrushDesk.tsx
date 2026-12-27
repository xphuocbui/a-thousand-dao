/**
 * Ceremonial Cinnabar Brush Desk extracted from `TalismanDrawCanvas.tsx` (`W21-09-05`).
 *
 * Persists normalized `[0..1]` stroke polylines across `ResizeObserver` events, raises
 * `watermark_bagua.png` opacity to `0.28`, labels clearly as an optional ceremonial focus
 * trace (no hidden RNG odds), and stamps a brief cinnabar seal visual on inscription.
 */

import { useCallback, useEffect, useRef, useState } from "react";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  WATERMARK_BAGUA_URL,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { TALISMAN_SEAL_ICON } from "./talisman_helpers.js";

interface NormalizedPoint {
  readonly x: number;
  readonly y: number;
}

export interface TalismanBrushDeskProps {
  /** Resets the paper when the selected pattern changes. */
  readonly patternKey: string;
  /** Increment on inscription to briefly flash the vermilion seal stamp. */
  readonly sealStampTick: number;
  readonly lang: UiLang;
}

function readTokenColor(el: HTMLElement | null, token: string, fallback: string): string {
  if (el === null || typeof window === "undefined") return fallback;
  const val = window.getComputedStyle(el).getPropertyValue(token).trim();
  return val.length > 0 ? val : fallback;
}

/** Interactive DPR-exact brush canvas preserving normalized `[0..1]` strokes across resize. */
export function TalismanBrushDesk({ patternKey, sealStampTick, lang }: TalismanBrushDeskProps) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const drawingRef = useRef(false);
  const strokesRef = useRef<Array<Array<NormalizedPoint>>>([]);
  const [strokeCount, setStrokeCount] = useState(0);
  const [inkLength, setInkLength] = useState(0);
  const [showStamp, setShowStamp] = useState(false);

  const redrawCanvas = useCallback((): void => {
    const canvas = canvasRef.current;
    if (canvas === null) return;
    const dpr = typeof window !== "undefined" ? Math.max(1, Math.min(2, window.devicePixelRatio || 1)) : 1;
    const rect = canvas.getBoundingClientRect();
    const cssW = Math.max(240, Math.round(rect.width || 360));
    const cssH = Math.max(150, Math.round(rect.height || 170));
    const pixelW = Math.round(cssW * dpr);
    const pixelH = Math.round(cssH * dpr);
    if (canvas.width !== pixelW || canvas.height !== pixelH) {
      canvas.width = pixelW;
      canvas.height = pixelH;
    }
    const ctx = canvas.getContext("2d");
    if (ctx === null) return;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, cssW, cssH);

    const guideColor = readTokenColor(canvas, "--ttd-sepia-line", "tan");
    ctx.save();
    ctx.strokeStyle = guideColor;
    ctx.globalAlpha = 0.45;
    ctx.lineWidth = 1;
    ctx.setLineDash([5, 5]);
    ctx.strokeRect(18, 12, cssW - 36, cssH - 24);
    ctx.beginPath();
    ctx.moveTo(cssW * 0.5, 12);
    ctx.lineTo(cssW * 0.5, cssH - 12);
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(cssW * 0.5, cssH * 0.5, Math.min(cssW, cssH) * 0.28, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();

    const inkColor = readTokenColor(canvas, "--ttd-crimson-lacquer", "crimson");
    ctx.save();
    ctx.strokeStyle = inkColor;
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    for (const stroke of strokesRef.current) {
      if (stroke.length === 0) continue;
      if (stroke.length === 1) {
        const p = stroke[0]!;
        ctx.fillStyle = inkColor;
        ctx.beginPath();
        ctx.arc(p.x * cssW, p.y * cssH, 2.4, 0, Math.PI * 2);
        ctx.fill();
        continue;
      }
      for (let i = 1; i < stroke.length; i += 1) {
        const a = stroke[i - 1]!;
        const b = stroke[i]!;
        const ax = a.x * cssW;
        const ay = a.y * cssH;
        const bx = b.x * cssW;
        const by = b.y * cssH;
        const dist = Math.hypot(bx - ax, by - ay);
        ctx.lineWidth = Math.max(2.6, Math.min(6.0, 5.2 - dist * 0.08));
        ctx.beginPath();
        ctx.moveTo(ax, ay);
        ctx.lineTo(bx, by);
        ctx.stroke();
      }
    }
    ctx.restore();
  }, []);

  useEffect(() => {
    strokesRef.current = [];
    setStrokeCount(0);
    setInkLength(0);
    redrawCanvas();
  }, [patternKey, redrawCanvas]);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (canvas === null || typeof ResizeObserver !== "function") return undefined;
    const ro = new ResizeObserver(() => {
      redrawCanvas();
    });
    ro.observe(canvas);
    return () => ro.disconnect();
  }, [redrawCanvas]);

  useEffect(() => {
    if (sealStampTick <= 0) return undefined;
    setShowStamp(true);
    const timer = setTimeout(() => setShowStamp(false), 1100);
    return () => clearTimeout(timer);
  }, [sealStampTick]);

  const clearCanvas = (): void => {
    strokesRef.current = [];
    setStrokeCount(0);
    setInkLength(0);
    redrawCanvas();
  };

  const toNormalizedPoint = (ev: React.PointerEvent<HTMLCanvasElement>): NormalizedPoint => {
    const rect = ev.currentTarget.getBoundingClientRect();
    const w = Math.max(1, rect.width);
    const h = Math.max(1, rect.height);
    return {
      x: Math.max(0, Math.min(1, (ev.clientX - rect.left) / w)),
      y: Math.max(0, Math.min(1, (ev.clientY - rect.top) / h)),
    };
  };

  const handlePointerDown = (ev: React.PointerEvent<HTMLCanvasElement>): void => {
    drawingRef.current = true;
    try { ev.currentTarget.setPointerCapture(ev.pointerId); } catch { /* noop */ }
    const pt = toNormalizedPoint(ev);
    strokesRef.current.push([pt]);
    setStrokeCount(strokesRef.current.length);
    redrawCanvas();
  };

  const handlePointerMove = (ev: React.PointerEvent<HTMLCanvasElement>): void => {
    if (!drawingRef.current) return;
    const active = strokesRef.current[strokesRef.current.length - 1];
    if (active === undefined) return;
    const pt = toNormalizedPoint(ev);
    const prev = active[active.length - 1];
    active.push(pt);
    if (prev !== undefined) {
      const rect = ev.currentTarget.getBoundingClientRect();
      const dist = Math.hypot((pt.x - prev.x) * rect.width, (pt.y - prev.y) * rect.height);
      setInkLength((len) => len + Math.round(dist));
    }
    redrawCanvas();
  };

  const finishStroke = (ev?: React.PointerEvent<HTMLCanvasElement>): void => {
    if (ev !== undefined) {
      try { ev.currentTarget.releasePointerCapture(ev.pointerId); } catch { /* noop */ }
    }
    drawingRef.current = false;
  };

  const flowPct = Math.min(100, Math.round((inkLength / 320) * 100));

  return (
    <section style={PANEL_SECTION_STYLE} data-testid="talisman-brush-desk">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
          <img src={TALISMAN_SEAL_ICON} alt="" aria-hidden="true" width={16} height={16} decoding="sync" />
          {uiText(lang, "Cinnabar Brush Desk", "Bàn Họa Chu Sa", "朱砂画符台")}
        </span>
        <div style={FILTER_ROW_STYLE}>
          <span style={PILL_BADGE_STYLE}>
            {uiText(lang, `Strokes: ${strokeCount}`, `Nét bút: ${strokeCount}`, `笔画：${strokeCount}`)}
          </span>
          <button type="button" className="ttd-wood-btn" onClick={clearCanvas}>
            {uiText(lang, "Clear Paper", "Xóa Giấy Phù", "清空符纸")}
          </button>
        </div>
      </div>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
        {uiText(
          lang,
          "Optional ceremonial focus trace — strokes persist across resize and do not affect inscription odds.",
          "Nét bút nghi thức tùy chọn — nét vẽ được giữ nguyên khi đổi kích thước và không ảnh hưởng tỷ lệ thành công.",
          "可选仪式描符——笔画随窗口缩放保留，不影响绘制成功率。",
        )}
      </div>
      <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

      <div
        style={{
          position: "relative",
          borderRadius: 2,
          border: "1.5px solid var(--ttd-sepia-line)",
          backgroundColor: "var(--ttd-parchment-base)",
          boxShadow: "inset 0 2px 10px var(--ttd-shadow)",
          overflow: "hidden",
        }}
      >
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          style={{
            position: "absolute",
            top: "50%",
            left: "50%",
            transform: "translate(-50%, -50%)",
            width: 158,
            height: 158,
            objectFit: "contain",
            opacity: 0.28,
            pointerEvents: "none",
          }}
        />
        {showStamp && (
          <img
            src={TALISMAN_SEAL_ICON}
            alt=""
            aria-hidden="true"
            data-testid="talisman-seal-stamp"
            style={{
              position: "absolute",
              right: 18,
              bottom: 14,
              width: 58,
              height: 58,
              objectFit: "contain",
              opacity: 0.88,
              pointerEvents: "none",
            }}
          />
        )}
        <canvas
          ref={canvasRef}
          width={360}
          height={170}
          data-testid="talisman-brush-canvas"
          aria-label={uiText(lang, "Talisman drawing canvas", "Bảng vẽ bùa", "画符纸面")}
          style={{
            position: "relative",
            width: "100%",
            height: 170,
            display: "block",
            cursor: "crosshair",
            touchAction: "none",
          }}
          onPointerDown={handlePointerDown}
          onPointerMove={handlePointerMove}
          onPointerUp={(ev) => finishStroke(ev)}
          onPointerCancel={(ev) => finishStroke(ev)}
          onPointerLeave={(ev) => finishStroke(ev)}
        />
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          <span>{uiText(lang, "Ceremonial Focus Trace", "Nhịp Bút Tập Trung", "运笔心流")}</span>
          <span>{flowPct}%</span>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 8, minHeight: 8 }}>
          <div
            style={{
              height: "100%",
              width: `${flowPct}%`,
              backgroundColor: "var(--ttd-crimson-lacquer)",
              borderRadius: 2,
            }}
          />
        </div>
      </div>
    </section>
  );
}
