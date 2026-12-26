/**
 * Initializes real Lane 2D `L10nStore` (`.po` catalogs) and connects the
 * shared singleton `AudioRuntime` (5-bus `AudioBusEngine`, `MusicDirector` 9 pools,
 * `AmbienceDirector` 5 pools, `AudioCueRouter`, and first-gesture unlock).
 *
 * Uses the singleton runtime so React 19 StrictMode remounts never dispose an
 * active `AudioContext`, and never boots stuck in `director.setPaused(true)`.
 */

import { useEffect, useRef, useState } from "react";
import type { CharacterView, WorldSummaryView } from "@ttd/bridge-types";
import {
  FALLBACK_AUDIO_CONFIG,
  getAudioRuntime,
  parseAudioConfig,
  sectIdToAudioKey,
  updateAudioWorldContext,
  type AmbienceDirector,
  type AudioBusEngine,
  type AudioRuntime,
  type BusName,
  type MusicDirector,
} from "../../audio/index.js";
import { PSEUDO_LOCALE, type L10nStore } from "../../l10n/index.js";
import { getWindowL10n } from "../components/window_runtime.js";

export interface ShellMediaBundle {
  readonly l10n: L10nStore;
  readonly audioEngine: AudioBusEngine;
  readonly musicDirector: MusicDirector | null;
  readonly ambienceDirector: AmbienceDirector | null;
  readonly audioRuntime: AudioRuntime;
  readonly l10nReady: boolean;
  readonly localeVersion: number;
  readonly resolvedLocale: string;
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

let realAudioConfigLoaded = false;

/** Loads real `en.po` (and target locales) plus `audio_config.json` into the live `AudioRuntime`. */
export function useShellMedia(
  activeLocale: string,
  worldSummary?: WorldSummaryView | null,
  player?: CharacterView | null,
): ShellMediaBundle {
  const l10nRef = useRef<L10nStore | null>(null);
  const runtimeRef = useRef<AudioRuntime | null>(null);
  const activeLocaleRef = useRef(activeLocale);
  activeLocaleRef.current = activeLocale;
  if (l10nRef.current === null) {
    l10nRef.current = getWindowL10n();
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
  const [resolvedLocale, setResolvedLocale] = useState(activeLocale);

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
          const target = activeLocaleRef.current;
          const backing = target === PSEUDO_LOCALE ? "en" : target;
          if (backing === "en" || l10n.getCatalog(backing) !== null) {
            l10n.setLocale(target);
          } else {
            l10n.setLocale("en");
          }
          setL10nReady(true);
          setLocaleVersion((v) => v + 1);
        }
      })
      .catch(() => {
        // Keep functional fallback labels if static catalog fetch is unavailable.
      });

    if (realAudioConfigLoaded && runtime.isConfigured()) {
      setMusicDirector(runtime.getMusicDirector());
      setAmbienceDirector(runtime.getAmbienceDirector());
    } else {
      const abortCtrl = new AbortController();
      let retryTimer: ReturnType<typeof setTimeout> | null = null;
      const loadAudioConfig = (attempt: number): void => {
        void fetch("/assets/data/audio_config.json", { signal: abortCtrl.signal })
          .then(async (res) => {
            if (!res.ok) {
              throw new Error(`HTTP ${res.status}`);
            }
            return res.json() as Promise<unknown>;
          })
          .then((raw) => {
            if (cancelled) return;
            const cfg = parseAudioConfig(raw as Record<string, unknown>);
            realAudioConfigLoaded = true;
            runtime.configure(cfg);
            setMusicDirector(runtime.getMusicDirector());
            setAmbienceDirector(runtime.getAmbienceDirector());
          })
          .catch((err: unknown) => {
            if (cancelled || (err instanceof DOMException && err.name === "AbortError")) return;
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
        abortCtrl.abort();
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
          const applied = l10n.setLocale(activeLocale);
          setResolvedLocale(applied);
          setLocaleVersion((v) => v + 1);
        }
      })
      .catch(() => {
        if (!cancelled) {
          const fallback = activeLocale === PSEUDO_LOCALE ? PSEUDO_LOCALE : "en";
          const applied = l10n.setLocale(fallback);
          setResolvedLocale(applied);
          setLocaleVersion((v) => v + 1);
        }
      });
    return () => {
      cancelled = true;
    };
  }, [activeLocale]);

  const atWar = Boolean(worldSummary?.player_at_war);
  const inCalamity = Boolean(worldSummary?.in_calamity);
  const worldLoaded = worldSummary !== null && worldSummary !== undefined && worldSummary.living_count > 0;
  const sectKey = sectIdToAudioKey(player?.sect_id, player?.sect_name);
  const placeName = player?.location_name ?? "";
  const season = worldSummary?.season ?? -1;
  const biome = worldSummary?.biome ?? null;
  const regionName = worldSummary?.region_name ?? null;
  const climateBand = worldSummary?.climate_band ?? null;
  const tempC = worldSummary?.temp_c ?? null;

  // Sole emitter of `updateAudioWorldContext` (`IC-M4-02`, `RC608-P2-18`, `RC8A-P2-01`): reset null climate fields explicitly.
  useEffect(() => {
    updateAudioWorldContext({
      onTitleScreen: !worldLoaded,
      season,
      sectKey,
      placeName,
      atWar,
      inCalamity,
      biome: biome ?? "",
      regionName: regionName ?? "",
      climateBand: climateBand ?? "",
      tempC: tempC ?? Number.NaN,
    });
  }, [atWar, biome, climateBand, inCalamity, placeName, regionName, season, sectKey, tempC, worldLoaded]);

  return {
    l10n: l10nRef.current,
    audioEngine: runtime.engine,
    musicDirector,
    ambienceDirector,
    audioRuntime: runtime,
    l10nReady,
    localeVersion,
    resolvedLocale,
  };
}
