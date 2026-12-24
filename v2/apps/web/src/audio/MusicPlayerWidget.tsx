/**
 * Compact Rosewood docked music player pill mirroring `src/ui/audio/music_player_widget.gd`.
 *
 * Strictly uses Rosewood CSS custom properties from `src/theme/rosewood.css` (zero raw hex).
 * Displays localized track title (`title_vi` in `vi`, cleared cleanly during silence gaps),
 * play/pause, next, mute, and Music bus volume slider (`0..100`).
 */

import { useEffect, useState, type ChangeEvent, type CSSProperties } from "react";
import type { L10nStore } from "../l10n/l10n.js";
import type { AudioBusEngine } from "./audio_engine.js";
import type { MusicDirector, MusicDirectorState } from "./music_director.js";

export interface MusicPlayerWidgetProps {
  readonly director: MusicDirector;
  readonly engine: AudioBusEngine;
  readonly l10n?: L10nStore;
  readonly locale?: string;
  readonly initialVolumePct?: number;
  readonly className?: string;
}

const PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: "6px",
  padding: "3px 8px",
  backgroundColor: "var(--ttd-rosewood)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: "14px",
  color: "var(--ttd-bone)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-small)",
  lineHeight: 1.2,
  maxWidth: "312px",
};

const ICON_BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  width: "22px",
  height: "22px",
  padding: 0,
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: "4px",
  color: "var(--ttd-bone)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "12px",
  cursor: "pointer",
};

const MUTE_ACTIVE_STYLE: CSSProperties = {
  ...ICON_BTN_STYLE,
  borderColor: "var(--ttd-cinnabar-light)",
  color: "var(--ttd-cinnabar-light)",
};

const TITLE_STYLE: CSSProperties = {
  flex: "1 1 auto",
  minWidth: "60px",
  maxWidth: "160px",
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
};

const VOLUME_ROW_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: "4px",
  marginLeft: "4px",
};

const PCT_STYLE: CSSProperties = {
  minWidth: "34px",
  textAlign: "right",
  fontVariantNumeric: "tabular-nums",
  color: "var(--ttd-brass)",
};

function label(
  l10n: L10nStore | undefined,
  key: string,
  fallback: string,
): string {
  if (l10n === undefined) {
    return fallback;
  }
  const out = l10n.t(key);
  return out.startsWith("[MISSING:") ? fallback : out;
}

/**
 * Compact docked music player pill synchronized with `MusicDirector` and `AudioBusEngine`.
 */
export function MusicPlayerWidget({
  director,
  engine,
  l10n,
  locale,
  initialVolumePct = 80,
  className,
}: MusicPlayerWidgetProps) {
  const [state, setState] = useState<MusicDirectorState>(() => director.state());
  const [expanded, setExpanded] = useState(true);
  const [volumeOpen, setVolumeOpen] = useState(false);
  const [volumePct, setVolumePct] = useState(
    Math.round(Math.min(100, Math.max(0, initialVolumePct))),
  );
  const [muted, setMuted] = useState(() => engine.isMasterMuted());

  useEffect(() => {
    return director.subscribe(setState);
  }, [director]);

  const effectiveLocale = locale ?? l10n?.activeLocale() ?? "en";
  const trackTitle = director.displayTrackTitle(effectiveLocale);
  const statusText = state.paused
    ? label(l10n, "ui.audio.paused", "Paused")
    : trackTitle.length > 0
      ? trackTitle
      : label(l10n, "ui.audio.idle", "—");

  const handlePlayPause = (): void => {
    director.setPaused(!state.paused);
  };

  const handleSkip = (): void => {
    director.skipTrack();
  };

  const handleMute = (): void => {
    const next = !muted;
    setMuted(next);
    engine.setMasterMute(next);
  };

  const handleVolumeChange = (ev: ChangeEvent<HTMLInputElement>): void => {
    const next = Math.round(Math.min(100, Math.max(0, Number(ev.target.value))));
    setVolumePct(next);
    engine.setBusVolumePct("Music", next);
  };

  return (
    <div
      className={className}
      data-testid="music-player-widget"
      data-pool={state.activePool}
      style={PILL_STYLE}
      role="region"
      aria-label={label(l10n, "ui.audio.player_title", "Music Player")}
    >
      <button
        type="button"
        style={ICON_BTN_STYLE}
        aria-label={
          expanded
            ? label(l10n, "ui.audio.collapse", "Collapse music player")
            : label(l10n, "ui.audio.expand", "Expand music player")
        }
        aria-expanded={expanded}
        onClick={() => setExpanded((prev) => !prev)}
      >
        ♪
      </button>

      {expanded && (
        <>
          <span
            style={TITLE_STYLE}
            title={
              state.activePool.length > 0
                ? `${statusText} (${state.activePool})`
                : statusText
            }
          >
            {statusText}
          </span>

          <button
            type="button"
            style={ICON_BTN_STYLE}
            aria-label={
              state.paused
                ? label(l10n, "ui.audio.resume", "Resume music")
                : label(l10n, "ui.audio.pause", "Pause music")
            }
            onClick={handlePlayPause}
          >
            {state.paused ? "▶" : "❚❚"}
          </button>

          <button
            type="button"
            style={ICON_BTN_STYLE}
            aria-label={label(l10n, "ui.audio.skip", "Next track")}
            onClick={handleSkip}
          >
            ⏭
          </button>

          <button
            type="button"
            style={muted ? MUTE_ACTIVE_STYLE : ICON_BTN_STYLE}
            aria-label={
              muted
                ? label(l10n, "ui.audio.unmute", "Unmute audio")
                : label(l10n, "ui.audio.mute", "Mute audio")
            }
            aria-pressed={muted}
            onClick={handleMute}
          >
            {muted ? "🔇" : "🔊"}
          </button>

          <button
            type="button"
            style={ICON_BTN_STYLE}
            aria-label={label(l10n, "ui.audio.volume_toggle", "Music volume")}
            aria-expanded={volumeOpen}
            onClick={() => setVolumeOpen((prev) => !prev)}
          >
            {volumeOpen ? "▴" : "▾"}
          </button>

          {volumeOpen && (
            <span style={VOLUME_ROW_STYLE}>
              <input
                type="range"
                min={0}
                max={100}
                step={1}
                value={volumePct}
                aria-label={label(l10n, "ui.audio.volume_slider", "Music volume")}
                onChange={handleVolumeChange}
                style={{ width: "76px" }}
              />
              <span style={PCT_STYLE}>{volumePct}%</span>
            </span>
          )}
        </>
      )}
    </div>
  );
}
