/**
 * Bottom-right Rosewood turn progression, observer clock, and map zoom controls.
 *
 * Drives `Command::PassSeason { observer_only }` and persists observer speed
 * (`1x` / `2x` / `4x`) via `Command::UpdateFrontend`.
 */

import type { CSSProperties } from "react";
import type { L10nStore } from "../../l10n/index.js";

export type ObserverSpeed = "1x" | "2x" | "4x";
export const OBSERVER_SPEEDS: readonly ObserverSpeed[] = ["1x", "2x", "4x"];

export interface TurnControlsProps {
  readonly running: boolean;
  readonly speed: ObserverSpeed;
  readonly busy: boolean;
  readonly hoverLabel: string;
  readonly l10n?: L10nStore;
  readonly onNextSeason: () => void;
  readonly onToggleRunning: () => void;
  readonly onSelectSpeed: (speed: ObserverSpeed) => void;
  readonly onZoomIn: () => void;
  readonly onZoomOut: () => void;
  readonly onResetView: () => void;
}

const DOCK_STYLE: CSSProperties = {
  position: "absolute",
  bottom: 12,
  right: 10,
  display: "flex",
  alignItems: "center",
  gap: 6,
  padding: "6px 10px",
  zIndex: 25,
};

const HOVER_PILL_STYLE: CSSProperties = {
  padding: "2px 8px",
  borderRight: "1px solid var(--ttd-gilt)",
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-parchment)",
  maxWidth: 190,
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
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

/** Compact dock for advancing seasons, running observer playback, and zooming the map. */
export function TurnControls({
  running,
  speed,
  busy,
  hoverLabel,
  l10n,
  onNextSeason,
  onToggleRunning,
  onSelectSpeed,
  onZoomIn,
  onZoomOut,
  onResetView,
}: TurnControlsProps) {
  return (
    <div
      className="ttd-panel"
      style={DOCK_STYLE}
      role="region"
      aria-label="Turn and Observer Controls"
      data-testid="turn-controls"
    >
      {hoverLabel.length > 0 && (
        <span style={HOVER_PILL_STYLE} data-testid="map-hover-label">
          {hoverLabel}
        </span>
      )}

      <div style={{ display: "flex", gap: 3 }}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onZoomOut}
          aria-label="Zoom out"
          data-testid="btn-zoom-out"
        >
          −
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onResetView}
          aria-label="Reset camera"
          data-testid="btn-zoom-reset"
        >
          0
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onZoomIn}
          aria-label="Zoom in"
          data-testid="btn-zoom-in"
        >
          +
        </button>
      </div>

      <div style={{ display: "flex", gap: 3, borderLeft: "1px solid var(--ttd-gilt)", paddingLeft: 6 }}>
        {OBSERVER_SPEEDS.map((sp) => (
          <button
            key={sp}
            type="button"
            className={`ttd-btn ttd-btn-compact ${speed === sp ? "ttd-btn-active" : ""}`}
            data-testid={`btn-speed-${sp}`}
            onClick={() => onSelectSpeed(sp)}
          >
            {sp.replace("x", "×")}
          </button>
        ))}
      </div>

      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${running ? "ttd-btn-active" : ""}`}
        onClick={onToggleRunning}
        data-testid="btn-observer-play"
      >
        {running
          ? label(l10n, "ui.observer.clock.pause", "Pause")
          : "Play"}
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={busy}
        onClick={onNextSeason}
        data-testid="btn-next-season"
      >
        {label(l10n, "ui.hud.end_turn", "Next Season")}
      </button>
    </div>
  );
}
