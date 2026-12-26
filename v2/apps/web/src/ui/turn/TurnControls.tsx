/**
 * Stacked bottom-right Song-Ming Rosewood turn control dock matching v1 `01_map.png`.
 *
 * Top row: `Focus: Cultivate ▾` dropdown + compact hourglass speed/auto-pace button.
 * Bottom CTA: bold crimson-lacquer & antique gold `End turn: Cultivate` plaque button.
 */

import type { CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import { TURN_FOCUS_OPTIONS, turnFocusLabel } from "../hud/hud_format.js";

export type ObserverSpeed = "1x" | "4x" | "10x";
export const OBSERVER_SPEEDS: readonly ObserverSpeed[] = ["1x", "4x", "10x"];

export interface TurnControlsProps {
  readonly running: boolean;
  readonly speed: ObserverSpeed;
  readonly focus: string;
  readonly busy: boolean;
  readonly hoverLabel: string;
  readonly locale: string;
  readonly l10n?: L10nStore;
  readonly onChangeFocus: (focusId: string) => void;
  readonly onNextSeason: () => void;
  readonly onToggleRunning: () => void;
  readonly onSelectSpeed: (speed: ObserverSpeed) => void;
}

const TOP_ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 6,
};

const FOCUS_WRAP_STYLE: CSSProperties = {
  flex: 1,
  minWidth: 0,
  display: "flex",
  alignItems: "center",
  gap: 6,
  padding: "4px 8px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-compact)",
};

const FOCUS_SELECT_STYLE: CSSProperties = {
  flex: 1,
  minWidth: 0,
  backgroundColor: "transparent",
  border: "none",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  cursor: "pointer",
  outline: "none",
};

const OPTION_STYLE: CSSProperties = {
  backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-gold-text)",
};

const SPEED_BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  gap: 4,
  height: 30,
  padding: "0 8px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  fontVariantNumeric: "tabular-nums",
  cursor: "pointer",
  whiteSpace: "nowrap",
  flexShrink: 0,
};

const HOVER_STYLE: CSSProperties = {
  position: "absolute",
  bottom: "calc(100% + 4px)",
  right: 0,
  padding: "2px 8px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-caption)",
  maxWidth: 260,
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
  pointerEvents: "none",
};

function label(l10n: L10nStore | undefined, key: string, fallback: string): string {
  if (l10n !== undefined) {
    const exact = l10n.tExact(key);
    if (exact !== null) {
      return exact;
    }
    const loc = l10n.activeLocale();
    if (loc === "en" || loc === PSEUDO_LOCALE) {
      const out = l10n.t(key);
      if (!out.startsWith("[MISSING:")) {
        return out;
      }
    }
  }
  return fallback;
}

/** Authentic stacked Rosewood Focus selector & End-turn CTA box. */
export function TurnControls({
  running,
  speed,
  focus,
  busy,
  hoverLabel,
  locale,
  l10n,
  onChangeFocus,
  onNextSeason,
  onToggleRunning,
  onSelectSpeed,
}: TurnControlsProps) {
  const isPseudo = locale === PSEUDO_LOCALE;
  const uiLang = locale === "vi" ? "vi" : locale === "zh_CN" ? "zh_CN" : "en";
  const txTurn = (en: string, vi: string, zh: string): string =>
    isPseudo ? pseudoTransform(en) : uiLang === "vi" ? vi : uiLang === "zh_CN" ? zh : en;
  const focusText = turnFocusLabel(focus, locale);
  const endTurnPrefix = label(
    l10n,
    "ui.hud.end_turn",
    txTurn("End turn", "Kết thúc mùa", "结束本季"),
  );

  const cycleSpeed = (): void => {
    const idx = OBSERVER_SPEEDS.indexOf(speed);
    onSelectSpeed(OBSERVER_SPEEDS[(idx + 1) % OBSERVER_SPEEDS.length] ?? "1x");
  };

  return (
    <div
      className="ttd-turn-dock"
      role="region"
      aria-label={isPseudo ? pseudoTransform("Turn and Focus Controls") : uiLang === "vi" ? "Điều khiển lượt và trọng tâm" : uiLang === "zh_CN" ? "回合与修行重心控制" : "Turn and Focus Controls"}
      data-testid="turn-controls"
    >
      {hoverLabel.length > 0 && (
        <div style={HOVER_STYLE} data-testid="map-hover-label">
          {hoverLabel}
        </div>
      )}

      <div style={TOP_ROW_STYLE}>
        <label style={FOCUS_WRAP_STYLE}>
          <img
            src="/assets/icons/hud/res_cultivation.png"
            alt=""
            width={15}
            height={15}
            style={{ objectFit: "contain", flexShrink: 0 }}
          />
          <span style={{ color: "var(--ttd-bone-muted)", whiteSpace: "nowrap" }}>
            {txTurn("Focus:", "Trọng tâm:", "重心：")}
          </span>
          <select
            value={focus}
            onChange={(ev) => onChangeFocus(ev.target.value)}
            style={FOCUS_SELECT_STYLE}
            aria-label={txTurn("Turn focus", "Trọng tâm tu luyện", "修行重心")}
            data-testid="select-turn-focus"
          >
            {TURN_FOCUS_OPTIONS.map((opt) => (
              <option key={opt.id} value={opt.id} style={OPTION_STYLE}>
                {txTurn(opt.labelEn, opt.labelVi, opt.labelZh)}
              </option>
            ))}
          </select>
        </label>

        <button
          type="button"
          style={{
            ...SPEED_BTN_STYLE,
            borderColor: running ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)",
            color: running ? "var(--ttd-gold-tab)" : "var(--ttd-gold-text)",
          }}
          onClick={cycleSpeed}
          onContextMenu={(ev) => {
            ev.preventDefault();
            onToggleRunning();
          }}
          title={txTurn(
            `Speed ${speed.replace("x", "×")} (click to cycle, right-click for auto-advance)`,
            `Tốc độ ${speed.replace("x", "×")} (nhấp để đổi, chuột phải để tự động)`,
            `速度 ${speed.replace("x", "×")}（点击切换，右键自动推进）`,
          )}
          data-testid={`btn-speed-${speed}`}
        >
          <svg width={13} height={13} viewBox="0 0 16 16" aria-hidden="true">
            <path d="M4 2h8M4 14h8M5 2v3l3 3 3-3V2M5 14v-3l3-3 3 3v3" fill="none" stroke="currentColor" strokeWidth={1.4} strokeLinejoin="round" />
          </svg>
          <span>{speed.replace("x", "×")}</span>
        </button>

        <button
          type="button"
          style={{
            ...SPEED_BTN_STYLE,
            padding: "0 6px",
            borderColor: running ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)",
            backgroundColor: running ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-deep)",
          }}
          onClick={onToggleRunning}
          aria-pressed={running}
          aria-label={
            running
              ? txTurn("Pause auto-turn", "Tạm dừng tự động", "暂停自动推进")
              : txTurn("Start auto-turn", "Bắt đầu tự động", "开始自动推进")
          }
          title={
            running
              ? txTurn("Pause", "Tạm dừng", "暂停")
              : txTurn("Auto-advance", "Tự động", "自动推进")
          }
          data-testid="btn-observer-play"
        >
          {running ? (
            <svg width={12} height={12} viewBox="0 0 12 12" aria-hidden="true">
              <rect x={2} y={2} width={3} height={8} rx={0.5} fill="currentColor" />
              <rect x={7} y={2} width={3} height={8} rx={0.5} fill="currentColor" />
            </svg>
          ) : (
            <svg width={12} height={12} viewBox="0 0 12 12" aria-hidden="true">
              <polygon points="3,1.8 10.2,6 3,10.2" fill="currentColor" />
            </svg>
          )}
        </button>
      </div>

      <button
        type="button"
        className="ttd-end-turn-btn"
        disabled={busy}
        onClick={onNextSeason}
        data-testid="btn-next-season"
      >
        <img
          src="/assets/icons/hud/res_cultivation.png"
          alt=""
          width={18}
          height={18}
          style={{ objectFit: "contain", flexShrink: 0 }}
        />
        <span>{busy ? "..." : `${endTurnPrefix}: ${focusText}`}</span>
      </button>
    </div>
  );
}
