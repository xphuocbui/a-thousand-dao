/**
 * Initializes real Lane 2D `L10nStore` (`.po` catalogs) and connects the
 * shared singleton `AudioRuntime` (5-bus `AudioBusEngine`, `MusicDirector` 9 pools,
 * `AmbienceDirector` 5 pools, `AudioCueRouter`, and first-gesture unlock).
 *
 * Uses the singleton runtime so React 19 StrictMode remounts never dispose an
 * active `AudioContext`, and never boots stuck in `director.setPaused(true)`.
 */

import { useEffect, useRef, useState } from "react";
import {
  FALLBACK_AUDIO_CONFIG,
  getAudioRuntime,
  parseAudioConfig,
  type AmbienceDirector,
  type AudioBusEngine,
  type AudioRuntime,
  type BusName,
  type MusicDirector,
} from "../../audio/index.js";
import { L10nStore, PSEUDO_LOCALE } from "../../l10n/index.js";

export interface ShellMediaBundle {
  readonly l10n: L10nStore;
  readonly audioEngine: AudioBusEngine;
  readonly musicDirector: MusicDirector | null;
  readonly ambienceDirector: AmbienceDirector | null;
  readonly audioRuntime: AudioRuntime;
  readonly l10nReady: boolean;
  readonly localeVersion: number;
}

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

/** Loads real `en.po` (and target locales) plus `audio_config.json` into the live `AudioRuntime`. */
export function useShellMedia(activeLocale: string): ShellMediaBundle {
  const l10nRef = useRef<L10nStore | null>(null);
  const runtimeRef = useRef<AudioRuntime | null>(null);
  if (l10nRef.current === null) {
    l10nRef.current = new L10nStore({
      enabledLocales: ["vi", "en", "zh_CN"],
      defaultFallbackLocale: "en",
      catalogBaseUrl: "/assets/l10n/ui",
    });
  }
  if (runtimeRef.current === null) {
    runtimeRef.current = getAudioRuntime();
  }

  const runtime = runtimeRef.current;
  const [musicDirector, setMusicDirector] = useState<MusicDirector | null>(() =>
    runtime.getMusicDirector(),
  );
  const [ambienceDirector, setAmbienceDirector] = useState<AmbienceDirector | null>(() =>
    runtime.getAmbienceDirector(),
  );
  const [l10nReady, setL10nReady] = useState(false);
  const [localeVersion, setLocaleVersion] = useState(0);

  useEffect(() => {
    const l10n = l10nRef.current;
    if (l10n === null) {
      return undefined;
    }
    let cancelled = false;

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

    if (runtime.isConfigured()) {
      setMusicDirector(runtime.getMusicDirector());
      setAmbienceDirector(runtime.getAmbienceDirector());
    } else {
      let retryTimer: ReturnType<typeof setTimeout> | null = null;
      const loadAudioConfig = (attempt: number): void => {
        void fetch("/assets/data/audio_config.json")
          .then(async (res) => {
            if (!res.ok) {
              throw new Error(`HTTP ${res.status}`);
            }
            return res.json() as Promise<unknown>;
          })
          .then((raw) => {
            if (cancelled) return;
            const cfg = parseAudioConfig(raw as Record<string, unknown>);
            runtime.configure(cfg);
            setMusicDirector(runtime.getMusicDirector());
            setAmbienceDirector(runtime.getAmbienceDirector());
          })
          .catch((err: unknown) => {
            if (cancelled) return;
            console.warn(
              `[audio] failed to load audio_config.json (attempt ${attempt + 1}):`,
              err,
            );
            if (!runtime.isConfigured()) {
              runtime.configure(FALLBACK_AUDIO_CONFIG);
              setMusicDirector(runtime.getMusicDirector());
              setAmbienceDirector(runtime.getAmbienceDirector());
            }
            if (attempt < 2) {
              retryTimer = setTimeout(() => loadAudioConfig(attempt + 1), 1500 * (attempt + 1));
            }
          });
      };
      loadAudioConfig(0);
      return () => {
        cancelled = true;
        if (retryTimer !== null) clearTimeout(retryTimer);
      };
    }

    return () => {
      cancelled = true;
    };
  }, [runtime]);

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
    audioEngine: runtime.engine,
    musicDirector,
    ambienceDirector,
    audioRuntime: runtime,
    l10nReady,
    localeVersion,
  };
}
