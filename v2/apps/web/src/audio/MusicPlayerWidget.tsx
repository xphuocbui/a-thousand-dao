/**
 * Compact Rosewood docked music player pill mirroring `src/ui/audio/music_player_widget.gd`.
 *
 * Strictly uses Rosewood CSS custom properties from `src/theme/rosewood.css` (zero raw hex).
 * Displays localized track title (`title_vi` in `vi`, cleared cleanly during silence gaps),
 * play/pause, next, mute, and Music bus volume slider (`0..100`).
 * Supports `compact` mode for tight top-bar docking matching v1 `01_map.png`.
 */

import { useEffect, useState, type ChangeEvent, type CSSProperties } from "react";
import type { L10nStore } from "../l10n/l10n.js";
import type { AudioBusEngine } from "./audio_engine.js";
import type { MusicDirector, MusicDirectorState } from "./music_director.js";
import { getAudioRuntime, setRuntimeUserPaused } from "./audio_runtime.js";
import { playUiCue } from "./ui_cues.js";

export interface MusicPlayerWidgetProps {
  readonly director: MusicDirector;
  readonly engine: AudioBusEngine;
  readonly l10n?: L10nStore;
  readonly locale?: string;
  readonly initialVolumePct?: number;
  readonly className?: string;
  readonly compact?: boolean;
}

const PILL_STYLE: CSSProperties = {
  position: "relative",
  display: "inline-flex",
  alignItems: "center",
  gap: "5px",
  padding: "3px 7px",
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1px solid var(--ttd-brass-bright)",
  borderRadius: "14px",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-small)",
  lineHeight: 1.2,
  maxWidth: "312px",
  boxShadow: "inset 0 1px 3px rgba(0, 0, 0, 0.5)",
};

const COMPACT_PILL_STYLE: CSSProperties = {
  ...PILL_STYLE,
  gap: "3px",
  padding: "2px 6px",
  height: "30px",
  borderRadius: "15px",
  maxWidth: "none",
};

const ICON_BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  width: "22px",
  height: "22px",
  padding: 0,
  backgroundColor: "var(--ttd-lacquer-bg)",
  border: "1px solid var(--ttd-brass-line)",
  borderRadius: "4px",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "11px",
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

const VOLUME_POPOVER_STYLE: CSSProperties = {
  position: "absolute",
  top: "calc(100% + 6px)",
  right: 0,
  display: "inline-flex",
  alignItems: "center",
  gap: "6px",
  padding: "6px 10px",
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1px solid var(--ttd-brass-bright)",
  borderRadius: "4px",
  boxShadow: "0 8px 20px var(--ttd-shadow)",
  zIndex: 45,
};

const PCT_STYLE: CSSProperties = {
  minWidth: "34px",
  textAlign: "right",
  fontVariantNumeric: "tabular-nums",
  color: "var(--ttd-brass-bright)",
  fontSize: "var(--ttd-text-compact)",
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
  compact = false,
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
    playUiCue("button_click");
    const nextPaused = !state.paused;
    if (getAudioRuntime().getMusicDirector() === director) setRuntimeUserPaused(nextPaused);
    else director.setPaused(nextPaused);
  };

  const handleSkip = (): void => {
    playUiCue("button_click");
    director.skipTrack();
  };

  const handleMute = (): void => {
    playUiCue("button_click");
    const next = !muted;
    setMuted(next);
    engine.setMasterMute(next);
  };

  const handleVolumeChange = (ev: ChangeEvent<HTMLInputElement>): void => {
    const next = Math.round(Math.min(100, Math.max(0, Number(ev.target.value))));
    setVolumePct(next);
    engine.setBusVolumePct("Music", next);
    playUiCue("slider_tick");
  };

  const tooltip =
    state.activePool.length > 0 ? `${statusText} (${state.activePool})` : statusText;

  return (
    <div
      className={className}
      data-testid="music-player-widget"
      data-pool={state.activePool}
      data-track-title={trackTitle}
      data-paused={String(state.paused)}
      style={compact ? COMPACT_PILL_STYLE : PILL_STYLE}
      role="region"
      aria-label={label(l10n, "ui.audio.player_title", "Music Player")}
      title={compact ? tooltip : undefined}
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
          {!compact && (
            <span style={TITLE_STYLE} title={tooltip}>
              {statusText}
            </span>
          )}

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
            <span style={compact ? VOLUME_POPOVER_STYLE : VOLUME_ROW_STYLE}>
              <input
                type="range"
                min={0}
                max={100}
                step={1}
                value={volumePct}
                aria-label={label(l10n, "ui.audio.volume_slider", "Music volume")}
                onChange={handleVolumeChange}
                style={{ width: "86px" }}
              />
              <span style={PCT_STYLE}>{volumePct}%</span>
            </span>
          )}
        </>
      )}
    </div>
  );
}
