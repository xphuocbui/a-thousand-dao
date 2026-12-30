/**
 * Player preference for how far music and ambience dip under combat and event sounds.
 *
 * Stored per machine in `localStorage` (the host `SettingsView` has no field for it) and applied to
 * `AudioBusEngine` as one scale on every combat/event duck. The pause-menu dip is not affected.
 */

import { clampNum } from "./audio_types.js";
import type { AudioBusEngine } from "./audio_engine.js";

export interface AudioDuckingPrefs {
  readonly enabled: boolean;
  /** `100` applies the authored duck depth, `0` none of it. */
  readonly strengthPct: number;
}

export const AUDIO_DUCKING_STORAGE_KEY = "ttd2_audio_ducking_v1";
export const DEFAULT_AUDIO_DUCKING: AudioDuckingPrefs = { enabled: true, strengthPct: 100 };

/** Music ducks for non-combat event cues. Cues that start a music stinger are left out: a duck would hide it. */
export const EVENT_CUE_DUCKS: Readonly<Record<string, { readonly db: number; readonly sec: number }>> = {
  event_open: { db: -4.0, sec: 1.2 },
  breakthrough_fail: { db: -4.0, sec: 1.6 },
  tribulation_fail: { db: -4.0, sec: 1.6 },
  combat_win: { db: -4.0, sec: 1.6 },
  combat_loss: { db: -4.0, sec: 1.6 },
};

function normalize(raw: unknown): AudioDuckingPrefs {
  const rec = typeof raw === "object" && raw !== null ? (raw as Record<string, unknown>) : {};
  const pct = rec["strengthPct"];
  return {
    enabled: rec["enabled"] !== false,
    strengthPct: typeof pct === "number" && Number.isFinite(pct) ? Math.round(clampNum(pct, 0, 100)) : DEFAULT_AUDIO_DUCKING.strengthPct,
  };
}

/** Reads the saved preference, falling back to full ducking. */
export function readAudioDuckingPrefs(): AudioDuckingPrefs {
  try {
    const raw = typeof localStorage !== "undefined" ? localStorage.getItem(AUDIO_DUCKING_STORAGE_KEY) : null;
    return raw === null ? DEFAULT_AUDIO_DUCKING : normalize(JSON.parse(raw));
  } catch {
    return DEFAULT_AUDIO_DUCKING;
  }
}

/** Applies `prefs` to the live engine without saving (slider drags). */
export function applyAudioDucking(engine: AudioBusEngine, prefs: AudioDuckingPrefs): void {
  engine.setDuckScale(prefs.enabled ? prefs.strengthPct / 100 : 0);
}

/** Saves `prefs` and applies them to the live engine. */
export function saveAudioDuckingPrefs(engine: AudioBusEngine, prefs: AudioDuckingPrefs): void {
  const next = normalize(prefs);
  try {
    if (typeof localStorage !== "undefined") localStorage.setItem(AUDIO_DUCKING_STORAGE_KEY, JSON.stringify(next));
  } catch {
    // Storage can be blocked or full; the live level still applies for this session.
  }
  applyAudioDucking(engine, next);
}

let resetCount = 0;

/** Changes on every `resetAudioDuckingPrefs`, so a slider drag begun before a reset can tell it is stale. */
export function audioDuckingResetCount(): number { return resetCount; }

/** Forgets the saved preference and puts the live engine back on the default. */
export function resetAudioDuckingPrefs(engine: AudioBusEngine): void {
  resetCount += 1;
  try {
    if (typeof localStorage !== "undefined") localStorage.removeItem(AUDIO_DUCKING_STORAGE_KEY);
  } catch {
    // Storage can be blocked; the live level still resets for this session.
  }
  applyAudioDucking(engine, DEFAULT_AUDIO_DUCKING);
}
