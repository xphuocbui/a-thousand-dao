/**
 * Initializes real Lane 2D `L10nStore` (`.po` catalogs) and 5-bus `AudioBusEngine` +
 * `MusicDirector` (from `/assets/data/audio_config.json`) with zero mock payloads.
 */

import { useEffect, useRef, useState } from "react";
import {
  AudioBusEngine,
  MusicDirector,
  parseAudioConfig,
  type AudioConfig,
  type BusName,
} from "../../audio/index.js";
import { L10nStore, PSEUDO_LOCALE } from "../../l10n/index.js";

export interface ShellMediaBundle {
  readonly l10n: L10nStore;
  readonly audioEngine: AudioBusEngine;
  readonly musicDirector: MusicDirector | null;
  readonly l10nReady: boolean;
  readonly localeVersion: number;
}

const DEFAULT_FALLBACK_AUDIO_CONFIG: AudioConfig = {
  schemaVersion: 1,
  buses: ["Master", "Music", "Ambience", "SFX", "UI"],
  supportedExtensions: [".ogg"],
  music: {
    gapMinSec: 4,
    gapMaxSec: 12,
    fadeSec: 2.2,
    interruptFadeSec: 0.9,
    longRemainingSec: 30,
    defaultMinRepeatGap: 5,
    pools: {},
    tracks: [],
  },
  ambience: {
    fadeSec: 2.5,
    rotateSec: 120,
    volumeDb: -8,
    trackVolumesDb: {},
    pools: {},
  },
  sfx: {
    poolSize: 8,
    folder: "audio/sfx",
    cues: {},
  },
  ui: {
    poolSize: 4,
    folder: "audio/ui",
    cues: {},
  },
};

/** Applies live 5-bus volume & mute values onto `AudioBusEngine`. */
export function applyAudioVolumes(
  engine: AudioBusEngine,
  volumes: Readonly<Record<BusName, number>>,
  muted: boolean,
): void {
  engine.setMasterMute(muted);
  engine.setBusVolumePct("Master", volumes.Master);
  engine.setBusVolumePct("Music", volumes.Music);
  engine.setBusVolumePct("Ambience", volumes.Ambience);
  engine.setBusVolumePct("SFX", volumes.SFX);
  engine.setBusVolumePct("UI", volumes.UI);
}

/** Loads real `en.po` (and lazy-loads target locales) plus `audio_config.json`. */
export function useShellMedia(activeLocale: string): ShellMediaBundle {
  const l10nRef = useRef<L10nStore | null>(null);
  const engineRef = useRef<AudioBusEngine | null>(null);
  if (l10nRef.current === null) {
    l10nRef.current = new L10nStore({
      enabledLocales: ["vi", "en", "zh_CN"],
      defaultFallbackLocale: "en",
      catalogBaseUrl: "/assets/l10n/ui",
    });
  }
  if (engineRef.current === null) {
    engineRef.current = new AudioBusEngine({
      initialVolumes: { Master: 100, Music: 80, Ambience: 70, SFX: 90, UI: 85 },
      initialMute: false,
    });
  }

  const [musicDirector, setMusicDirector] = useState<MusicDirector | null>(null);
  const [l10nReady, setL10nReady] = useState(false);
  const [localeVersion, setLocaleVersion] = useState(0);

  useEffect(() => {
    const l10n = l10nRef.current;
    const engine = engineRef.current;
    if (l10n === null || engine === null) {
      return undefined;
    }
    let cancelled = false;
    let director: MusicDirector | null = null;

    void l10n
      .loadLocale("en")
      .then(() => {
        if (!cancelled) {
          l10n.setLocale(activeLocale);
          setL10nReady(true);
          setLocaleVersion((v) => v + 1);
        }
      })
      .catch(() => {
        // Keep functional fallback labels if static catalog fetch is unavailable.
      });

    void fetch("/assets/data/audio_config.json")
      .then(async (res) => {
        if (!res.ok) {
          throw new Error(`HTTP ${res.status}`);
        }
        return res.json() as Promise<unknown>;
      })
      .then((raw) => {
        if (cancelled) {
          return;
        }
        const cfg = parseAudioConfig(raw as Record<string, unknown>);
        director = new MusicDirector({
          config: cfg,
          engine,
          assetPrefix: "/assets/",
          useTimers: true,
        });
        director.setPaused(true); // Start paused silently until user unmutes/plays.
        setMusicDirector(director);
      })
      .catch(() => {
        if (cancelled) {
          return;
        }
        director = new MusicDirector({
          config: DEFAULT_FALLBACK_AUDIO_CONFIG,
          engine,
          assetPrefix: "/assets/",
          useTimers: false,
        });
        director.setPaused(true);
        setMusicDirector(director);
      });

    return () => {
      cancelled = true;
      director?.dispose();
      engine.dispose();
    };
  }, []);

  useEffect(() => {
    const l10n = l10nRef.current;
    if (l10n === null) {
      return;
    }
    let cancelled = false;
    const backing = activeLocale === PSEUDO_LOCALE ? "en" : activeLocale;
    void l10n
      .loadLocale(backing)
      .then(() => {
        if (!cancelled) {
          l10n.setLocale(activeLocale);
          setLocaleVersion((v) => v + 1);
        }
      })
      .catch(() => {
        if (!cancelled) {
          l10n.setLocale(activeLocale === PSEUDO_LOCALE ? PSEUDO_LOCALE : "en");
          setLocaleVersion((v) => v + 1);
        }
      });
    return () => {
      cancelled = true;
    };
  }, [activeLocale]);

  return {
    l10n: l10nRef.current,
    audioEngine: engineRef.current,
    musicDirector,
    l10nReady,
    localeVersion,
  };
}
