/**
 * Compact Rosewood docked music player pill mirroring `src/ui/audio/music_player_widget.gd`.
 *
 * Strictly uses Rosewood CSS custom properties from `src/theme/rosewood.css` (zero raw hex).
 * Displays localized track title (`title_vi` in `vi`, cleared cleanly during silence gaps),
 * play/pause, next, mute, and Music bus volume slider (`0..100`).
 * Supports `compact` mode for tight top-bar docking matching v1 `01_map.png`.
 */

import { useEffect, useLayoutEffect, useRef, useState, type ChangeEvent, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import type { L10nStore } from "../l10n/l10n.js";
import { isCoveredByHigherSurface } from "../ui/input/input_guards.js";
import type { AudioBusEngine } from "./audio_engine.js";
import type { MusicDirector, MusicDirectorState } from "./music_director.js";
import { peekAudioRuntime, setRuntimeUserPaused } from "./audio_runtime.js";
import { playUiCue } from "./ui_cues.js";

export interface MusicPlayerWidgetProps {
  readonly director: MusicDirector;
  readonly engine: AudioBusEngine;
  readonly l10n?: L10nStore;
  readonly locale?: string;
  /** @deprecated Ignored: the widget reads the live level from `engine`. */
  readonly initialVolumePct?: number;
  readonly className?: string;
  readonly compact?: boolean;
  /** Optional persistence callback (150 ms debounced + unmount flush; RC507-P1-04). */
  readonly onPersistSettings?: (patch: {
    readonly audio_mute?: boolean;
    readonly audio_music?: number;
  }) => void;
  /** Optional explicit play/pause handler avoiding global `AudioRuntime` lookup (`RC607-P3-15`). */
  readonly onTogglePause?: (nextPaused: boolean) => void;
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
  boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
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
  position: "fixed",
  display: "inline-flex",
  alignItems: "center",
  gap: "6px",
  padding: "6px 10px",
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1px solid var(--ttd-brass-bright)",
  borderRadius: "4px",
  boxShadow: "0 8px 20px var(--ttd-shadow)",
  zIndex: "var(--ttd-z-music-popover, 48)",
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

/** Crisp inline Rosewood monochrome SVG glyphs replacing emoji/Unicode characters (RC07-P3-16). */
function PlayerGlyph({ kind }: { readonly kind: "note" | "play" | "pause" | "next" | "vol" | "mute" | "up" | "down" }) {
  const base = { width: 12, height: 12, viewBox: "0 0 16 16", fill: "none", "aria-hidden": true as const };
  switch (kind) {
    case "note":
      return <svg {...base}><path d="M6 12V4l7-2v8" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" /><circle cx="4.5" cy="12" r="2" fill="currentColor" /><circle cx="11.5" cy="10" r="2" fill="currentColor" /></svg>;
    case "play":
      return <svg {...base}><path d="M5 3.5l8 4.5-8 4.5z" fill="currentColor" /></svg>;
    case "pause":
      return <svg {...base}><rect x="4" y="3.5" width="3" height="9" rx="0.6" fill="currentColor" /><rect x="9" y="3.5" width="3" height="9" rx="0.6" fill="currentColor" /></svg>;
    case "next":
      return <svg {...base}><path d="M3.5 4l6 4-6 4z" fill="currentColor" /><rect x="10.5" y="3.8" width="2" height="8.4" rx="0.5" fill="currentColor" /></svg>;
    case "vol":
      return <svg {...base}><path d="M2.5 6.2H5l3.5-3v9.6L5 9.8H2.5z" fill="currentColor" /><path d="M11 5.5a3.5 3.5 0 0 1 0 5M12.8 3.6a6 6 0 0 1 0 8.8" stroke="currentColor" strokeWidth="1.35" strokeLinecap="round" /></svg>;
    case "mute":
      return <svg {...base}><path d="M2.5 6.2H5l3.5-3v9.6L5 9.8H2.5z" fill="currentColor" /><path d="M11 5.8l3.5 4.4M14.5 5.8L11 10.2" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" /></svg>;
    case "up":
      return <svg {...base}><path d="M4 10l4-4 4 4" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" /></svg>;
    case "down":
      return <svg {...base}><path d="M4 6l4 4 4-4" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" /></svg>;
  }
}

/**
 * Compact docked music player pill synchronized with `MusicDirector` and `AudioBusEngine`.
 */
export function MusicPlayerWidget({
  director,
  engine,
  l10n,
  locale,
  className,
  compact = false,
  onPersistSettings,
  onTogglePause,
}: MusicPlayerWidgetProps) {
  const [state, setState] = useState<MusicDirectorState>(() => director.state());
  const [expanded, setExpanded] = useState(true);
  const [volumeOpen, setVolumeOpen] = useState(false);
  const [popoverPos, setPopoverPos] = useState<{ readonly top: number; readonly right: number } | null>(null);
  const [volumePct, setVolumePct] = useState(() => Math.round(engine.snapshot().Music.volumePct));
  const [muted, setMuted] = useState(() => engine.isMasterMuted());
  const volumeBtnRef = useRef<HTMLButtonElement | null>(null);
  const popoverRef = useRef<HTMLSpanElement | null>(null);
  const pendingPatchRef = useRef<{ audio_mute?: boolean; audio_music?: number } | null>(null);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const onPersistRef = useRef(onPersistSettings);
  onPersistRef.current = onPersistSettings;

  const flushPending = (): void => {
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    const patch = pendingPatchRef.current;
    if (patch !== null) {
      pendingPatchRef.current = null;
      onPersistRef.current?.(patch);
    }
  };

  const schedulePersist = (patch: { audio_mute?: boolean; audio_music?: number }): void => {
    pendingPatchRef.current = { ...(pendingPatchRef.current ?? {}), ...patch };
    if (timerRef.current !== null) clearTimeout(timerRef.current);
    timerRef.current = setTimeout(flushPending, 150);
  };

  useEffect(() => () => flushPending(), []);

  useEffect(() => {
    return director.subscribe(setState);
  }, [director]);

  // Settings, the pause menu and hotkeys change the same engine levels; always show the live ones.
  useEffect(() => {
    const sync = (): void => {
      setMuted(engine.isMasterMuted());
      setVolumePct(Math.round(engine.snapshot().Music.volumePct));
    };
    sync();
    return engine.subscribeLevels(sync);
  }, [engine]);

  // Portal compact volume popover to `document.body` synchronously before paint so `.ttd-topbar` never traps it and collapse cleans up (`RC15-7B-P2-03`).
  useLayoutEffect(() => {
    if (!compact || !volumeOpen || !expanded) {
      setPopoverPos(null);
      if (!expanded && volumeOpen) setVolumeOpen(false);
      return;
    }
    const updatePos = (): void => {
      const rect = volumeBtnRef.current?.getBoundingClientRect();
      if (rect === undefined || (rect.width === 0 && rect.height === 0)) {
        setPopoverPos(null);
        setVolumeOpen(false);
        return;
      }
      const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
      setPopoverPos({
        top: Math.round(rect.bottom + 6),
        right: Math.max(8, Math.round(vw - rect.right)),
      });
    };
    updatePos();
    if (typeof window === "undefined") return;
    window.addEventListener("resize", updatePos);
    window.addEventListener("scroll", updatePos, true);
    return () => {
      window.removeEventListener("resize", updatePos);
      window.removeEventListener("scroll", updatePos, true);
    };
  }, [compact, volumeOpen, expanded]);

  // Dismiss compact volume popover on Escape (unless covered by higher modal) or outside click (`RC15-7B-P2-03`).
  useEffect(() => {
    if (!compact || !expanded || !volumeOpen || typeof window === "undefined" || typeof document === "undefined") return;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || isCoveredByHigherSurface()) return;
      ev.preventDefault();
      ev.stopPropagation();
      setVolumeOpen(false);
    };
    const onPointerDown = (ev: PointerEvent): void => {
      const target = ev.target;
      if (typeof Node !== "undefined" && target instanceof Node) {
        if (popoverRef.current?.contains(target) || volumeBtnRef.current?.contains(target)) return;
      }
      setVolumeOpen(false);
    };
    window.addEventListener("keydown", onKeyDown);
    document.addEventListener("pointerdown", onPointerDown, true);
    return () => {
      window.removeEventListener("keydown", onKeyDown);
      document.removeEventListener("pointerdown", onPointerDown, true);
    };
  }, [compact, expanded, volumeOpen]);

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
    if (onTogglePause !== undefined) onTogglePause(nextPaused);
    else if (peekAudioRuntime()?.getMusicDirector() === director) setRuntimeUserPaused(nextPaused);
    else director.setPaused(nextPaused);
  };

  const handleSkip = (): void => {
    playUiCue("button_click");
    director.skipTrack();
  };

  const handleMute = (): void => {
    playUiCue("button_click");
    const nextMute = !muted;
    engine.setMasterMute(nextMute);
    schedulePersist({ audio_mute: nextMute });
  };

  const handleVolumeChange = (ev: ChangeEvent<HTMLInputElement>): void => {
    const next = Math.round(Math.min(100, Math.max(0, Number(ev.target.value))));
    engine.setBusVolumePct("Music", next);
    schedulePersist({ audio_music: next });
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
        <PlayerGlyph kind="note" />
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
            <PlayerGlyph kind={state.paused ? "play" : "pause"} />
          </button>

          <button
            type="button"
            style={ICON_BTN_STYLE}
            aria-label={label(l10n, "ui.audio.skip", "Next track")}
            onClick={handleSkip}
          >
            <PlayerGlyph kind="next" />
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
            <PlayerGlyph kind={muted ? "mute" : "vol"} />
          </button>

          <button
            ref={volumeBtnRef}
            type="button"
            style={ICON_BTN_STYLE}
            aria-label={label(l10n, "ui.audio.volume_toggle", "Music volume")}
            aria-expanded={volumeOpen}
            onClick={() => setVolumeOpen((prev) => !prev)}
          >
            <PlayerGlyph kind={volumeOpen ? "up" : "down"} />
          </button>

          {volumeOpen && !compact && (
            <span style={VOLUME_ROW_STYLE}>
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

          {volumeOpen &&
            compact &&
            popoverPos !== null &&
            typeof document !== "undefined" &&
            document.body !== null &&
            createPortal(
              <span
                ref={popoverRef}
                data-testid="music-volume-popover"
                style={{
                  ...VOLUME_POPOVER_STYLE,
                  top: `${popoverPos.top}px`,
                  right: `${popoverPos.right}px`,
                }}
              >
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
              </span>,
              document.body,
            )}
        </>
      )}
    </div>
  );
}
