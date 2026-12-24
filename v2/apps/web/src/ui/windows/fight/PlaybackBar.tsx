/**
 * Fight P4a playback control strip: Play/Pause, `0.5× / 1× / 2× / 4×`, Step-Beat,
 * timeline scrub slider, Skip-to-Result, Reduced Motion & Mute toggles, and `<= 3 flash/s` readout.
 */

import type { CSSProperties } from "react";

export const PLAYBACK_SPEEDS = [0.5, 1, 2, 4] as const;
export type PlaybackSpeed = (typeof PLAYBACK_SPEEDS)[number];

export interface PlaybackBarProps {
  readonly playing: boolean;
  readonly speed: PlaybackSpeed;
  readonly tMs: number;
  readonly durationMs: number;
  readonly reducedMotion: boolean;
  readonly muted: boolean;
  readonly flashesInWindow: number;
  readonly activeArchetype: string;
  readonly onTogglePlay: () => void;
  readonly onSelectSpeed: (speed: PlaybackSpeed) => void;
  readonly onStepBeat: (delta: -1 | 1) => void;
  readonly onScrub: (tMs: number) => void;
  readonly onSkipToEnd: () => void;
  readonly onToggleReducedMotion: () => void;
  readonly onToggleMute: () => void;
}

const BAR_STYLE: CSSProperties = {
  display: "flex",
  flexWrap: "wrap",
  alignItems: "center",
  gap: 8,
  padding: "8px 12px",
  backgroundColor: "var(--ttd-recess-translucent)",
  borderTop: "1px solid var(--ttd-brass)",
  pointerEvents: "auto",
};

const READOUT_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontVariantNumeric: "tabular-nums",
  color: "var(--ttd-parchment)",
  minWidth: 94,
  textAlign: "center",
};

const BADGE_STYLE: CSSProperties = {
  padding: "2px 6px",
  fontSize: "var(--ttd-text-xs)",
  borderRadius: 3,
  border: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-rosewood-elevated)",
  color: "var(--ttd-bone-muted)",
  whiteSpace: "nowrap",
};

function fmtSec(ms: number): string {
  return `${(ms / 1000).toFixed(2)}s`;
}

function fmtArchetype(raw: string): string {
  if (!raw || raw === "idle") return "Idle";
  return raw
    .split(/[_-]+/)
    .filter((part) => part.length > 0)
    .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
    .join(" ");
}

/** Scrub-exact Fight P4a playback control bar. */
export function PlaybackBar({
  playing,
  speed,
  tMs,
  durationMs,
  reducedMotion,
  muted,
  flashesInWindow,
  activeArchetype,
  onTogglePlay,
  onSelectSpeed,
  onStepBeat,
  onScrub,
  onSkipToEnd,
  onToggleReducedMotion,
  onToggleMute,
}: PlaybackBarProps) {
  return (
    <div style={BAR_STYLE} data-testid="fight-playback-bar">
      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        onClick={onTogglePlay}
        data-testid="btn-fight-play-pause"
      >
        {playing ? "Pause" : "Play"}
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        onClick={() => onStepBeat(-1)}
        title="Previous beat"
        data-testid="btn-fight-step-prev"
      >
        ◀ Beat
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        onClick={() => onStepBeat(1)}
        title="Next beat"
        data-testid="btn-fight-step-next"
      >
        Beat ▶
      </button>

      <div style={{ display: "flex", gap: 4 }} role="group" aria-label="Playback speed">
        {PLAYBACK_SPEEDS.map((spd) => (
          <button
            key={spd}
            type="button"
            className={`ttd-btn ttd-btn-compact ${speed === spd ? "ttd-btn-active" : ""}`}
            onClick={() => onSelectSpeed(spd)}
            data-testid={`btn-fight-speed-${String(spd).replace(".", "_")}`}
          >
            {spd}×
          </button>
        ))}
      </div>

      <input
        type="range"
        min={0}
        max={Math.max(durationMs, 1)}
        step={10}
        value={Math.round(tMs)}
        onChange={(ev) => onScrub(Number(ev.currentTarget.value))}
        aria-label="Fight timeline"
        data-testid="input-fight-scrub"
        style={{ flex: 1, minWidth: 140, accentColor: "var(--ttd-brass)" }}
      />

      <span style={READOUT_STYLE} data-testid="fight-time-readout">
        {fmtSec(tMs)} / {fmtSec(durationMs)}
      </span>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        onClick={onSkipToEnd}
        data-testid="btn-fight-skip-result"
      >
        Result ⏭
      </button>

      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${reducedMotion ? "ttd-btn-active" : ""}`}
        onClick={onToggleReducedMotion}
        data-testid="btn-fight-reduced-motion"
      >
        {reducedMotion ? "Calm ✓" : "Calm"}
      </button>

      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${muted ? "ttd-btn-active" : ""}`}
        onClick={onToggleMute}
        data-testid="btn-fight-mute"
      >
        {muted ? "Muted" : "SFX On"}
      </button>

      <span style={BADGE_STYLE} data-testid="fight-flash-badge">
        Flash: {flashesInWindow}/3s
      </span>

      <span style={BADGE_STYLE} data-testid="fight-archetype-badge">
        {fmtArchetype(activeArchetype)}
      </span>
    </div>
  );
}
