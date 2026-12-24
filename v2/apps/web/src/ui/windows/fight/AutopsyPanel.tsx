/**
 * Post-fight / live Autopsy panel rendering `BreakdownTable` combat totals,
 * missed/refused casts, and resolved VFX/SFX keys strictly via Rosewood CSS tokens.
 */

import type { CSSProperties } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";

export interface AutopsyPanelProps {
  readonly playback: FightPlaybackView | null;
  readonly onClose: () => void;
}

const PANEL_STYLE: CSSProperties = {
  position: "absolute",
  top: 56,
  right: 12,
  bottom: 62,
  width: 340,
  maxWidth: "calc(100vw - 24px)",
  backgroundColor: "var(--ttd-recess-translucent)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  boxShadow: "0 8px 24px var(--ttd-shadow)",
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
  zIndex: 28,
  pointerEvents: "auto",
};

const HEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  padding: "6px 10px",
  borderBottom: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-rosewood-elevated)",
};

const CHIP_STYLE: CSSProperties = {
  display: "inline-block",
  padding: "1px 6px",
  fontSize: "var(--ttd-text-xs)",
  borderRadius: 2,
  border: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-rosewood)",
  color: "var(--ttd-parchment)",
};

/** Displays combat autopsy breakdowns, missed casts, and resolved VFX/SFX recipe keys. */
export function AutopsyPanel({ playback, onClose }: AutopsyPanelProps) {
  return (
    <aside style={PANEL_STYLE} data-testid="fight-autopsy-panel" aria-label="Fight Autopsy">
      <div style={HEAD_STYLE}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)", fontSize: "var(--ttd-text-large)" }}>
          Combat Autopsy
        </strong>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose}>
          ✕
        </button>
      </div>

      <div style={{ flex: 1, overflowY: "auto", padding: 10, display: "flex", flexDirection: "column", gap: 10 }}>
        {playback === null && (
          <div style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-small)" }}>
            Run a practice fight to inspect breakdowns.
          </div>
        )}

        {playback !== null && (
          <>
            <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-parchment)" }}>
              <span>Result: <strong style={{ color: "var(--ttd-amber-wood)" }}>{playback.win_code.toUpperCase()}</strong></span>
              <span>Rows: {playback.log_rows.length}</span>
              <span>Seed: {playback.seed}</span>
            </div>

            {playback.autopsy.map((bd, i) => (
              <BreakdownTable key={`${bd.label_key}-${i}`} breakdown={bd} />
            ))}

            <section>
              <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-brass)", textTransform: "uppercase", marginBottom: 4 }}>
                Missed Casts ({playback.missed_casts.length})
              </div>
              {playback.missed_casts.length === 0 ? (
                <div style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-compact)" }}>
                  None — all scheduled arts fired cleanly.
                </div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {playback.missed_casts.map((mc, idx) => (
                    <div
                      key={`${mc.side}-${mc.art_id}-${idx}`}
                      style={{
                        padding: "4px 6px",
                        border: "1px solid var(--ttd-tile-edge)",
                        borderRadius: 3,
                        backgroundColor: "var(--ttd-rosewood)",
                        fontSize: "var(--ttd-text-compact)",
                        display: "flex",
                        justifyContent: "space-between",
                        gap: 6,
                      }}
                    >
                      <span>[{mc.side}] {mc.art_id}</span>
                      <span style={{ color: "var(--ttd-cinnabar-light)" }}>
                        {mc.first_reason} ×{mc.count}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </section>

            <section>
              <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-brass)", textTransform: "uppercase", marginBottom: 4 }}>
                VFX Recipes ({playback.vfx_recipe_keys.length})
              </div>
              <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                {playback.vfx_recipe_keys.length === 0 ? (
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>Fallback basic_attack</span>
                ) : (
                  playback.vfx_recipe_keys.map((k) => (
                    <span key={k} style={CHIP_STYLE}>{k}</span>
                  ))
                )}
              </div>
            </section>

            <section>
              <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-brass)", textTransform: "uppercase", marginBottom: 4 }}>
                SFX Cues ({playback.sfx_cue_keys.length})
              </div>
              <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                {playback.sfx_cue_keys.map((k) => (
                  <span key={k} style={CHIP_STYLE}>{k}</span>
                ))}
              </div>
            </section>
          </>
        )}
      </div>
    </aside>
  );
}
