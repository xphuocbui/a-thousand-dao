/**
 * Stacked bottom-right Song-Ming Rosewood turn control dock matching v1 `01_map.png`.
 *
 * Top row: `Focus: Cultivate ▾` dropdown + compact hourglass speed/auto-pace button.
 * Bottom CTA: bold crimson-lacquer & antique gold `End turn: Cultivate` plaque button.
 */

import type { CSSProperties } from "react";
import type { L10nStore } from "../../l10n/index.js";
import { TURN_FOCUS_OPTIONS, turnFocusLabel } from "../hud/hud_format.js";

export type ObserverSpeed = "1x" | "2x" | "4x";
export const OBSERVER_SPEEDS: readonly ObserverSpeed[] = ["1x", "2x", "4x"];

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
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) {
      return out;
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
  const focusText = turnFocusLabel(focus, locale);
  const endTurnPrefix = label(
    l10n,
    "ui.hud.end_turn",
    locale === "vi" ? "Kết thúc lượt" : "End turn",
  );

  const cycleSpeed = (): void => {
    const idx = OBSERVER_SPEEDS.indexOf(speed);
    onSelectSpeed(OBSERVER_SPEEDS[(idx + 1) % OBSERVER_SPEEDS.length] ?? "1x");
  };

  return (
    <div
      className="ttd-turn-dock"
      role="region"
      aria-label="Turn and Focus Controls"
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
            {locale === "vi" ? "Trọng tâm:" : "Focus:"}
          </span>
          <select
            value={focus}
            onChange={(ev) => onChangeFocus(ev.target.value)}
            style={FOCUS_SELECT_STYLE}
            aria-label={locale === "vi" ? "Trọng tâm tu luyện" : "Turn focus"}
            data-testid="select-turn-focus"
          >
            {TURN_FOCUS_OPTIONS.map((opt) => (
              <option key={opt.id} value={opt.id} style={OPTION_STYLE}>
                {locale === "vi" ? opt.labelVi : opt.labelEn}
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
          title={
            locale === "vi"
              ? `Tốc độ ${speed.replace("x", "×")} (nhấp để đổi, chuột phải để tự động)`
              : `Speed ${speed.replace("x", "×")} (click to cycle)`
          }
          data-testid={`btn-speed-${speed}`}
        >
          <span aria-hidden="true">⌛</span>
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
          aria-label={running ? "Pause auto-turn" : "Start auto-turn"}
          title={running ? "Pause" : "Auto-advance"}
          data-testid="btn-observer-play"
        >
          {running ? "❚❚" : "▶"}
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
