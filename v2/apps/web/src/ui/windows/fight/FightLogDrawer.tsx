/**
 * Timestamped Fight Log drawer toggled by `Fight Log (L)` or hotkey `L`.
 * Displays readable combat log rows synced to playback timestamp `tMs`.
 */

import type { CSSProperties } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { prettySlug } from "./fight_dashboard_data.js";

export interface FightLogDrawerProps {
  readonly playback: FightPlaybackView | null;
  readonly tMs: number;
  readonly onSeekMs: (ms: number) => void;
  readonly onClose: () => void;
}

const DRAWER_STYLE: CSSProperties = {
  position: "absolute",
  top: 8,
  left: 12,
  bottom: 8,
  width: 340,
  maxWidth: "calc(100% - 24px)",
  display: "flex",
  flexDirection: "column",
  borderRadius: 4,
  border: "1.5px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  boxShadow: "0 10px 28px var(--ttd-shadow)",
  zIndex: 29,
  overflow: "hidden",
  pointerEvents: "auto",
};

const HEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  padding: "6px 10px",
  backgroundColor: "var(--ttd-lacquer-header)",
  color: "var(--ttd-gold-text)",
  borderBottom: "1px solid var(--ttd-brass-bright)",
};

export function FightLogDrawer({ playback, tMs, onSeekMs, onClose }: FightLogDrawerProps) {
  const rows = (playback?.log_rows ?? []).filter((r) => r.kind !== "pulse");
  return (
    <aside style={DRAWER_STYLE} data-testid="fight-log-drawer" aria-label="Fight Log">
      <div style={HEAD_STYLE}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}>
          Fight Log ({rows.length})
        </strong>
        <button type="button" className="ttd-chrome-btn" onClick={onClose} aria-label="Close fight log">
          ×
        </button>
      </div>
      <div style={{ flex: 1, overflowY: "auto", padding: 6, display: "flex", flexDirection: "column", gap: 3 }}>
        {rows.length === 0 ? (
          <div style={{ padding: 10, color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-compact)" }}>
            No combat events recorded.
          </div>
        ) : (
          rows.map((r) => {
            const isPast = r.t_ms <= tMs;
            const val = r.values[0] !== undefined && r.values[0] > 0 ? Math.round(r.values[0]) : null;
            return (
              <button
                key={r.index}
                type="button"
                onClick={() => onSeekMs(r.t_ms)}
                style={{
                  display: "grid",
                  gridTemplateColumns: "42px 24px 1fr auto",
                  alignItems: "center",
                  gap: 6,
                  textAlign: "left",
                  padding: "3px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: isPast ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-card)",
                  color: "var(--ttd-ink-dark)",
                  fontSize: "var(--ttd-text-xs)",
                  fontFamily: "var(--ttd-font-body)",
                  opacity: isPast ? 1 : 0.65,
                  cursor: "pointer",
                }}
              >
                <span style={{ color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                  {(r.t_ms / 1000).toFixed(1)}s
                </span>
                <strong style={{ color: r.side === "A" ? "var(--ttd-player-paper)" : "var(--ttd-foe-paper)" }}>
                  [{r.side}]
                </strong>
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {prettySlug(r.kind)} · {prettySlug(r.name || r.hit_kind || "action")}
                </span>
                {val !== null && (
                  <strong style={{ color: "var(--ttd-delta-neg)", fontVariantNumeric: "tabular-nums" }}>
                    {val}
                  </strong>
                )}
              </button>
            );
          })
        )}
      </div>
    </aside>
  );
}
