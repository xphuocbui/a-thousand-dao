/**
 * Interactive brush-stroke talisman drawing mat overlaid on warm parchment + Bagua watermark.
 *
 * Reads stroke ink colors strictly from `rosewood.css` custom properties via
 * `getComputedStyle` (zero raw `#hex` literals). Triggers real `imp_cinnabar_seal`
 * flipbook bursts and `sfx_talisman_brush_seal` cues on inscription.
 */

import { useEffect, useRef, useState } from "react";
import type { TalismanPatternDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  humanizeSlug,
  isDocumentColorblind,
  resolveElementIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  TALISMAN_SEAL_ICON,
  TALISMAN_SOCKET_STYLE,
  resolveTalismanIcon,
} from "./talisman_helpers.js";
import { formatTalismanTierLabel } from "./TalismanArsenalTab.js";

export interface TalismanDrawCanvasProps {
  readonly patterns: readonly TalismanPatternDto[];
  readonly selectedPatternId: string;
  readonly onSelectPattern: (id: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
    opts?: { readonly verifyDrawCount?: boolean },
  ) => Promise<void>;
}

function readTokenColor(el: HTMLElement | null, token: string, fallback: string): string {
  if (el === null || typeof window === "undefined") return fallback;
  const val = window.getComputedStyle(el).getPropertyValue(token).trim();
  return val.length > 0 ? val : fallback;
}

/** Interactive brush-stroke talisman drawing canvas paired with live pattern selection. */
export function TalismanDrawCanvas({
  patterns,
  selectedPatternId,
  onSelectPattern,
  busyCmd,
  lang,
  onRunAction,
}: TalismanDrawCanvasProps) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const drawingRef = useRef(false);
  const [strokeCount, setStrokeCount] = useState(0);
  const [inkLength, setInkLength] = useState(0);
  const lastPtRef = useRef<{ x: number; y: number } | null>(null);

  const activePattern =
    patterns.find((p) => p.pattern_id === selectedPatternId) ?? patterns[0] ?? null;

  const paintPaperGuide = (): void => {
    const canvas = canvasRef.current;
    if (canvas === null) return;
    const ctx = canvas.getContext("2d");
    if (ctx === null) return;
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    const guideColor = readTokenColor(canvas, "--ttd-parchment-border", "tan");
    ctx.save();
    ctx.strokeStyle = guideColor;
    ctx.globalAlpha = 0.42;
    ctx.lineWidth = 1;
    ctx.setLineDash([5, 5]);
    ctx.strokeRect(20, 14, canvas.width - 40, canvas.height - 28);
    ctx.beginPath();
    ctx.moveTo(canvas.width * 0.5, 14);
    ctx.lineTo(canvas.width * 0.5, canvas.height - 14);
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(canvas.width * 0.5, canvas.height * 0.45, 52, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();
  };

  useEffect(() => {
    setStrokeCount(0);
    setInkLength(0);
    lastPtRef.current = null;
    paintPaperGuide();
  }, [activePattern?.pattern_id]);

  const clearCanvas = (): void => {
    setStrokeCount(0);
    setInkLength(0);
    lastPtRef.current = null;
    paintPaperGuide();
  };

  const getCanvasPoint = (ev: React.PointerEvent<HTMLCanvasElement>): { x: number; y: number } => {
    const rect = ev.currentTarget.getBoundingClientRect();
    const scaleX = ev.currentTarget.width / Math.max(1, rect.width);
    const scaleY = ev.currentTarget.height / Math.max(1, rect.height);
    return {
      x: (ev.clientX - rect.left) * scaleX,
      y: (ev.clientY - rect.top) * scaleY,
    };
  };

  const handlePointerDown = (ev: React.PointerEvent<HTMLCanvasElement>): void => {
    drawingRef.current = true;
    try { ev.currentTarget.setPointerCapture(ev.pointerId); } catch { /* noop */ }
    const pt = getCanvasPoint(ev);
    lastPtRef.current = pt;
    setStrokeCount((c) => c + 1);
  };

  const handlePointerMove = (ev: React.PointerEvent<HTMLCanvasElement>): void => {
    if (!drawingRef.current) return;
    const canvas = canvasRef.current;
    const prev = lastPtRef.current;
    if (canvas === null || prev === null) return;
    const ctx = canvas.getContext("2d");
    if (ctx === null) return;
    const pt = getCanvasPoint(ev);
    const dist = Math.hypot(pt.x - prev.x, pt.y - prev.y);
    const inkColor = readTokenColor(canvas, "--ttd-crimson-lacquer", "crimson");
    ctx.save();
    ctx.strokeStyle = inkColor;
    ctx.lineWidth = Math.max(3, Math.min(7, 6.2 - dist * 0.08));
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    ctx.beginPath();
    ctx.moveTo(prev.x, prev.y);
    ctx.lineTo(pt.x, pt.y);
    ctx.stroke();
    ctx.restore();
    lastPtRef.current = pt;
    setInkLength((len) => len + Math.round(dist));
  };

  const finishStroke = (ev?: React.PointerEvent<HTMLCanvasElement>): void => {
    if (ev !== undefined) {
      try { ev.currentTarget.releasePointerCapture(ev.pointerId); } catch { /* noop */ }
    }
    drawingRef.current = false;
    lastPtRef.current = null;
  };

  const flowPct = Math.min(100, Math.round((inkLength / 320) * 100));
  const useCb = isDocumentColorblind();

  return (
    <section style={SECTION_STYLE} data-testid="talisman-draw-stage">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={TALISMAN_SEAL_ICON} alt="" aria-hidden="true" width={18} height={18} />
          {uiText(lang, "Cinnabar Brush Desk", "Bàn Họa Chu Sa")}
        </span>
        <span style={PILL_BADGE_STYLE}>
          {uiText(lang, `Strokes: ${strokeCount}`, `Nét bút: ${strokeCount}`)}
        </span>
      </h3>

      <div
        style={{
          display: "grid",
          gridTemplateColumns: "minmax(240px, 340px) minmax(0, 1fr)",
          gap: 12,
          alignItems: "start",
        }}
      >
        <div
          style={{
            position: "relative",
            borderRadius: 4,
            border: "2px solid var(--ttd-sepia-line)",
            backgroundColor: "var(--ttd-parchment-light)",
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
              inset: "12% auto auto 50%",
              transform: "translateX(-50%)",
              width: 190,
              height: 190,
              objectFit: "contain",
              opacity: 0.08,
              pointerEvents: "none",
            }}
          />
          <canvas
            ref={canvasRef}
            width={320}
            height={220}
            data-testid="talisman-brush-canvas"
            aria-label={uiText(lang, "Talisman drawing canvas", "Bảng vẽ bùa")}
            style={{
              position: "relative",
              width: "100%",
              height: 220,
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

        <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
          {activePattern !== null ? (
            <div
              style={{
                display: "flex",
                alignItems: "center",
                gap: 10,
                padding: 10,
                borderRadius: 4,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-light)",
              }}
            >
              <div style={{ ...TALISMAN_SOCKET_STYLE, width: 56, height: 56 }}>
                <img
                  src={resolveTalismanIcon(
                    activePattern.pattern_id,
                    activePattern.is_phu_bao,
                    activePattern.element,
                  )}
                  alt={activePattern.name}
                  width={48}
                  height={48}
                  style={{ objectFit: "contain" }}
                />
              </div>
              <div style={{ flex: 1, minWidth: 0 }}>
                <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-large)" }}>
                  {activePattern.name}
                </strong>
                <div style={{ display: "flex", alignItems: "center", gap: 6, marginTop: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  <img
                    src={resolveElementIcon(activePattern.element, useCb)}
                    alt=""
                    aria-hidden="true"
                    width={14}
                    height={14}
                  />
                  <span>{humanizeSlug(activePattern.element)} · {formatTalismanTierLabel(activePattern.tier)}</span>
                </div>
              </div>
            </div>
          ) : null}

          <label style={{ display: "flex", flexDirection: "column", gap: 4, fontSize: "var(--ttd-text-compact)" }}>
            <span style={{ color: "var(--ttd-surface-muted)" }}>
              {uiText(lang, "Select Pattern:", "Chọn phù đồ:")}
            </span>
            <select
              className="ttd-input"
              value={activePattern?.pattern_id ?? ""}
              data-testid="talisman-draw-select"
              onChange={(ev) => onSelectPattern(ev.target.value)}
            >
              {patterns.map((pat) => (
                <option key={pat.pattern_id} value={pat.pattern_id}>
                  {pat.name} ({formatTalismanTierLabel(pat.tier)})
                </option>
              ))}
            </select>
          </label>

          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-surface-muted)" }}>
              <span>{uiText(lang, "Brush Flow Harmony", "Linh Lực Nét Bút")}</span>
              <span>{flowPct}%</span>
            </div>
            <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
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

          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {activePattern !== null && activePattern.is_phu_bao
              ? uiText(lang, "Phù Bảo cannot be drawn here — use Seal Phù Bảo (requires Core Formation+).", "Phù Bảo không thể họa ở đây — hãy dùng Phong Ấn Phù Bảo (cần Kết Đan+).")
              : activePattern !== null && !activePattern.known
                ? uiText(lang, "Study this pattern scroll in the Arsenal tab before inscribing.", "Hãy lĩnh ngộ phù đồ này trong tab Phù Khố trước.")
                : uiText(lang, "Inscribing spends 1 season and ink spirit stones.", "Khắc phù tiêu tốn 1 quý và linh thạch mua chu sa.")}
          </div>

          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busyCmd || activePattern === null || !activePattern.known || activePattern.is_phu_bao}
              title={
                activePattern !== null && activePattern.is_phu_bao
                  ? uiText(lang, "Seal Phù Bảo in the workshop instead.", "Dùng nút Phong Ấn Phù Bảo.")
                  : activePattern !== null && !activePattern.known
                    ? uiText(lang, "Pattern is not yet known.", "Chưa lĩnh ngộ phù đồ này.")
                    : uiText(lang, "Costs 1 season.", "Tốn 1 quý.")
              }
              data-testid="btn-talisman-inscribe"
              onClick={() => {
                if (activePattern === null) return;
                void onRunAction(
                  () =>
                    dispatchWindowCommand({
                      kind: "run_turn_verb",
                      verb: { kind: "draw_talisman" },
                      count: 1,
                      target_id: activePattern.pattern_id,
                    }),
                  "seal_glow",
                  "sfx_talisman_brush_seal",
                  { verifyDrawCount: true },
                );
              }}
            >
              {uiText(lang, "Inscribe & Seal (1s)", "Khắc Ấn (1 quý)")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={clearCanvas}
            >
              {uiText(lang, "Clear Paper", "Xóa Giấy Phù")}
            </button>
          </div>
        </div>
      </div>
    </section>
  );
}
