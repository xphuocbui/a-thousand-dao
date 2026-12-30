/**
 * Compact Rosewood docked music player pill mirroring `src/ui/audio/music_player_widget.gd` (`V02` F-08, F-09).
 *
 * Renders a sleek `296x28px` (`116x28px` compact) pill with flat borderless inner controls,
 * `--ttd-text-xs` track title, and `−`/`+` 10% step buttons inside the volume popover.
 * Strictly uses Rosewood CSS custom properties (zero hardcoded color literals).
 */

import { useEffect, useLayoutEffect, useRef, useState, type ChangeEvent, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import type { L10nStore } from "../l10n/l10n.js";
import { peekSharedL10nStore, subscribeLocaleChange } from "../l10n/locale_dispatch.js";
import { isCoveredByHigherSurface } from "../ui/input/input_guards.js";
import { buildInlineTooltip, useTooltipTrigger } from "../ui/tooltip/use_tooltip_trigger.js";
import type { AudioBusEngine } from "./audio_engine.js";
import type { MusicDirector, MusicDirectorState } from "./music_director.js";
import { MUSIC_POOL_DISPLAY_NAMES, formatMusicPoolDisplayName } from "./music_pools.js";
import { bindMusicVolumePopoverDismiss } from "./music_popover_dismiss.js";
import { peekAudioRuntime, setRuntimeUserPaused } from "./audio_runtime.js";
import { playUiCue } from "./ui_cues.js";

export { formatMusicPoolDisplayName };

/** Canonical 9-pool display table bound directly to `MUSIC_POOL_DISPLAY_NAMES` SSOT. */
export const POOL_DISPLAY_NAMES = {
  menu: MUSIC_POOL_DISPLAY_NAMES.menu,
  event_special: MUSIC_POOL_DISPLAY_NAMES.event_special,
  tribulation: MUSIC_POOL_DISPLAY_NAMES.tribulation,
  calamity: MUSIC_POOL_DISPLAY_NAMES.calamity,
  war: MUSIC_POOL_DISPLAY_NAMES.war,
  sect_theme: MUSIC_POOL_DISPLAY_NAMES.sect_theme,
  map_peace: MUSIC_POOL_DISPLAY_NAMES.map_peace,
  map_peace_solo: MUSIC_POOL_DISPLAY_NAMES.map_peace_solo,
  map_peace_medieval: MUSIC_POOL_DISPLAY_NAMES.map_peace_medieval,
} as const;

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
  gap: "3px",
  width: "296px",
  maxWidth: "400px",
  height: "28px",
  padding: "0 7px",
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass-line)",
  borderRadius: "14px",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  lineHeight: 1.15,
  boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
};

const COMPACT_PILL_STYLE: CSSProperties = {
  ...PILL_STYLE,
  width: "116px",
  maxWidth: "none",
  gap: "2px",
  padding: "0 5px",
  height: "28px",
  borderRadius: "14px",
};

const ICON_BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  width: "20px",
  height: "20px",
  padding: 0,
  backgroundColor: "transparent",
  border: "none",
  borderRadius: "4px",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  cursor: "pointer",
  flexShrink: 0,
};

const CHEVRON_BTN_STYLE: CSSProperties = {
  ...ICON_BTN_STYLE,
  width: "14px",
};

const MUTE_ACTIVE_STYLE: CSSProperties = {
  ...ICON_BTN_STYLE,
  color: "var(--ttd-cinnabar-light)",
};

const STEP_BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  width: "20px",
  height: "20px",
  padding: 0,
  backgroundColor: "var(--ttd-lacquer-bg)",
  border: "1px solid var(--ttd-brass-line)",
  borderRadius: "3px",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  lineHeight: 1,
  cursor: "pointer",
};

const TITLE_STYLE: CSSProperties = {
  flex: "1 1 auto",
  minWidth: "60px",
  maxWidth: "240px",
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
  zIndex: "var(--ttd-z-music-popover, 43)",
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

/** Compact docked music player pill synchronized with `MusicDirector` and `AudioBusEngine`. */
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
  const [, setLocaleTick] = useState(0);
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

  useEffect(() => {
    if (l10n !== undefined) {
      return l10n.onLocaleChange(() => setLocaleTick((v) => v + 1));
    }
    return subscribeLocaleChange(() => setLocaleTick((v) => v + 1));
  }, [l10n]);

  useEffect(() => {
    const sync = (): void => {
      setMuted(engine.isMasterMuted());
      setVolumePct(Math.round(engine.snapshot().Music.volumePct));
    };
    sync();
    return engine.subscribeLevels(sync);
  }, [engine]);

  // Portal volume popover to `document.body` synchronously before paint so `.ttd-topbar` never clips it (`RC15-7B-P2-03`).
  useLayoutEffect(() => {
    if (!volumeOpen || !expanded) {
      setPopoverPos(null);
      if (!expanded && volumeOpen) setVolumeOpen(false);
      return;
    }
    const updatePos = (): void => {
      if (isCoveredByHigherSurface({ ignoreTooltips: true })) {
        setPopoverPos(null);
        setVolumeOpen(false);
        return;
      }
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

  useEffect(() => {
    if (!expanded || !volumeOpen) return;
    return bindMusicVolumePopoverDismiss({
      onClose: () => setVolumeOpen(false),
      isInsidePopover: (target) =>
        typeof Node !== "undefined" &&
        target instanceof Node &&
        (popoverRef.current?.contains(target) === true || volumeBtnRef.current?.contains(target) === true),
    });
  }, [compact, expanded, volumeOpen]);

  const resolvedL10n = l10n ?? peekSharedL10nStore() ?? undefined;
  const effectiveLocale = locale ?? resolvedL10n?.activeLocale() ?? "en";
  const trackTitle = director.displayTrackTitle(effectiveLocale);
  const statusText = state.paused
    ? label(resolvedL10n, "ui.audio.paused", "Paused")
    : trackTitle.length > 0
      ? trackTitle
      : label(resolvedL10n, "ui.audio.idle", "—");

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

  const applyVolumePct = (nextRaw: number): void => {
    const next = Math.round(Math.min(100, Math.max(0, nextRaw)));
    engine.setBusVolumePct("Music", next);
    schedulePersist({ audio_music: next });
    playUiCue("slider_tick");
  };

  const handleVolumeChange = (ev: ChangeEvent<HTMLInputElement>): void => {
    applyVolumePct(Number(ev.target.value));
  };

  const localizedPool = formatMusicPoolDisplayName(state.activePool, effectiveLocale, state.activeSectKey);
  const tooltip = localizedPool.length > 0 ? `${statusText} · ${localizedPool}` : statusText;
  const playerTitle = label(resolvedL10n, "ui.audio.player_title", "Music Player");
  const trackTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:music:track",
    inlineFallback: buildInlineTooltip("ui:music:track", playerTitle, tooltip),
  });
  const compactPillTip = useTooltipTrigger<HTMLDivElement>({
    entityKey: "ui:music:pill",
    inlineFallback: buildInlineTooltip("ui:music:pill", playerTitle, tooltip),
    disabled: !compact,
  });
  const toggleLabel = expanded
    ? label(resolvedL10n, "ui.audio.collapse", "Collapse music player")
    : label(resolvedL10n, "ui.audio.expand", "Expand music player");
  const toggleTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:music:toggle",
    inlineFallback: buildInlineTooltip("ui:music:toggle", toggleLabel, tooltip),
  });
  const playPauseLabel = state.paused
    ? label(resolvedL10n, "ui.audio.resume", "Resume music")
    : label(resolvedL10n, "ui.audio.pause", "Pause music");
  const playPauseTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:music:play_pause",
    inlineFallback: buildInlineTooltip("ui:music:play_pause", playPauseLabel, tooltip),
  });
  const skipLabel = label(resolvedL10n, "ui.audio.skip", "Next track");
  const skipTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:music:skip",
    inlineFallback: buildInlineTooltip("ui:music:skip", skipLabel, tooltip),
  });
  const muteLabel = muted
    ? label(resolvedL10n, "ui.audio.unmute", "Unmute audio")
    : label(resolvedL10n, "ui.audio.mute", "Mute audio");
  const muteTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:music:mute",
    inlineFallback: buildInlineTooltip("ui:music:mute", muteLabel, `${volumePct}%`),
  });
  const volDrawerLabel = label(resolvedL10n, "ui.audio.volume_toggle", "Music volume");
  const volDrawerTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:music:drawer",
    inlineFallback: buildInlineTooltip("ui:music:drawer", volDrawerLabel, `${volumePct}%`),
  });
  const volDownLabel = label(resolvedL10n, "ui.audio.volume_down", "Decrease music volume");
  const volDownTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:music:vol_down",
    inlineFallback: buildInlineTooltip("ui:music:vol_down", volDownLabel, "−10%"),
  });
  const volUpLabel = label(resolvedL10n, "ui.audio.volume_up", "Increase music volume");
  const volUpTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:music:vol_up",
    inlineFallback: buildInlineTooltip("ui:music:vol_up", volUpLabel, "+10%"),
  });
  const sliderTip = useTooltipTrigger<HTMLInputElement>({
    entityKey: "ui:music:slider",
    inlineFallback: buildInlineTooltip("ui:music:slider", volDrawerLabel, `${volumePct}%`),
  });

  const volumeControls = (
    <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
      {compact && (
        <div
          data-testid="music-popover-track-title"
          style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 600, color: "var(--ttd-gold-tab)", maxWidth: 196, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}
        >
          {tooltip}
        </div>
      )}
      <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
        <button type="button" style={STEP_BTN_STYLE} aria-label={volDownLabel} {...volDownTip} onClick={() => applyVolumePct(volumePct - 10)}>
          −
        </button>
        <input type="range" min={0} max={100} step={1} value={volumePct} aria-label={label(resolvedL10n, "ui.audio.volume_slider", "Music volume")} {...sliderTip} onChange={handleVolumeChange} style={{ width: "86px" }} />
        <button type="button" style={STEP_BTN_STYLE} aria-label={volUpLabel} {...volUpTip} onClick={() => applyVolumePct(volumePct + 10)}>
          +
        </button>
        <span style={PCT_STYLE}>{volumePct}%</span>
      </div>
    </div>
  );

  return (
    <div
      className={className}
      data-testid="music-player-widget"
      data-pool={state.activePool}
      data-track-title={trackTitle}
      data-paused={String(state.paused)}
      style={
        !expanded
          ? { ...COMPACT_PILL_STYLE, width: "auto" }
          : compact
            ? COMPACT_PILL_STYLE
            : PILL_STYLE
      }
      role="region"
      aria-label={playerTitle}
      {...(compact ? compactPillTip : {})}
    >
      <button
        type="button"
        style={ICON_BTN_STYLE}
        aria-label={toggleLabel}
        aria-expanded={expanded}
        {...toggleTip}
        onClick={() => setExpanded((prev) => !prev)}
      >
        <PlayerGlyph kind="note" />
      </button>

      {expanded && (
        <>
          {!compact && (
            <span style={TITLE_STYLE} {...trackTip}>
              {statusText}
            </span>
          )}

          <button
            type="button"
            style={ICON_BTN_STYLE}
            aria-label={playPauseLabel}
            {...playPauseTip}
            onClick={handlePlayPause}
          >
            <PlayerGlyph kind={state.paused ? "play" : "pause"} />
          </button>

          <button
            type="button"
            style={ICON_BTN_STYLE}
            aria-label={skipLabel}
            {...skipTip}
            onClick={handleSkip}
          >
            <PlayerGlyph kind="next" />
          </button>

          <button
            type="button"
            style={muted ? MUTE_ACTIVE_STYLE : ICON_BTN_STYLE}
            aria-label={muteLabel}
            aria-pressed={muted}
            {...muteTip}
            onClick={handleMute}
          >
            <PlayerGlyph kind={muted ? "mute" : "vol"} />
          </button>

          <button
            ref={volumeBtnRef}
            type="button"
            style={CHEVRON_BTN_STYLE}
            aria-label={volDrawerLabel}
            aria-expanded={volumeOpen}
            {...volDrawerTip}
            onClick={() => setVolumeOpen((prev) => !prev)}
          >
            <PlayerGlyph kind={volumeOpen ? "up" : "down"} />
          </button>

          {volumeOpen &&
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
                {volumeControls}
              </span>,
              document.body,
            )}

          {volumeOpen && popoverPos === null && !compact && (
            <span style={VOLUME_ROW_STYLE}>{volumeControls}</span>
          )}
        </>
      )}
    </div>
  );
}
