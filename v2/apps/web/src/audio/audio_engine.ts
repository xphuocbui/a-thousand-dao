/**
 * 5-bus Web Audio engine (`Master` -> `Music`, `Ambience`, `SFX`, `UI`).
 *
 * Matches `default_bus_layout.tres` and `src/ui/audio/audio_bus_controller.gd`:
 * - `Master` limiter (`DynamicsCompressorNode`: threshold `-1 dB`, ratio `20`,
 *   attack `0.001 s`, release `0.05 s`)
 * - `SFX` glue compressor (threshold `-14 dB`, ratio `2.5`, attack `0.008 s`,
 *   release `0.160 s`)
 * - Separate `busGain -> duckGain -> masterGain` routing so ducking and
 *   crossfades never fight user volume sliders
 * - Click-free `cancelAndHoldAtTime` + `setTargetAtTime` / `linearRampToValueAtTime`
 * - Autoplay gesture unlock + tab-visibility suspend/resume
 */

import {
  BUS_NAMES,
  DUCK_HOLD_RATIO,
  MAX_DUCK_DB,
  MIN_DB,
  MIN_DUCK_DB,
  clampNum,
  dbToGain,
  percentToDb,
  type BusName,
} from "./audio_types.js";
import { constantGain, gainRampAt, hasActiveRamp, scheduleGainTarget, type GainRamp } from "./gain_schedule.js";
import {
  MediaElementSourceTracker,
  buildAudioBusGraph,
  type AudioContextLike,
  type AudioNodeLike,
  type AudioParamLike,
  type CompressorNodeLike,
  type GainNodeLike,
} from "./audio_bus_graph.js";

export { scheduleGainTarget } from "./gain_schedule.js";
export type {
  AudioContextLike,
  AudioNodeLike,
  AudioParamLike,
  CompressorNodeLike,
  GainNodeLike,
};

export interface BusSnapshot {
  readonly volumePct: number;
  readonly effectiveDb: number;
  readonly gain: number;
  readonly mute: boolean;
}

export interface AudioBusEngineOptions {
  readonly context?: AudioContextLike;
  readonly contextFactory?: () => AudioContextLike | null;
  readonly autoAttachBrowserListeners?: boolean;
  readonly initialVolumes?: Partial<Record<BusName, number>>;
  readonly initialMute?: boolean;
  readonly rampSec?: number;
  readonly onVisibilitySuspendChange?: (hidden: boolean) => void;
}

const DEFAULT_RAMP_SEC = 0.02;
const DEFAULT_PAUSE_DUCK_FADE_SEC = 0.25;
const DEFAULT_AMBIENCE_DUCK_FADE_SEC = 0.35;
const MIN_AMBIENCE_DUCK_DB = -24.0;

/**
 * 5-bus Web Audio mixer graph with dynamics processing, click-free automation,
 * additive ducking envelopes, autoplay unlock, and visibility suspend/resume.
 */
export class AudioBusEngine {
  private ctx: AudioContextLike | null = null;
  private readonly contextFactory: (() => AudioContextLike | null) | undefined;
  private readonly rampSec: number;

  private masterGain: GainNodeLike | null = null;
  private masterLimiter: CompressorNodeLike | null = null;
  private sfxGlue: CompressorNodeLike | null = null;
  private busGains: Partial<Record<BusName, GainNodeLike>> = {};
  private duckGains: Partial<Record<"Music" | "Ambience", GainNodeLike>> = {};
  private busRamps: Partial<Record<BusName, GainRamp>> = {};
  private duckRamps: Partial<Record<"Music" | "Ambience", GainRamp>> = {};

  private readonly volumesPct: Record<BusName, number>;
  private masterMuted: boolean;
  private musicDuckDb = 0;
  private musicDuckPeakDb = 0;
  private musicDuckHoldLeft = 0;
  private musicDuckReleaseTotal = 0;
  private musicDuckReleaseLeft = 0;
  private musicPauseDuckDb = 0;
  private ambienceDuckDb = 0;
  private ambiencePauseDuckDb = 0;
  /** Player's ducking strength (`0..1`) on combat/event ducks; the pause-menu dip ignores it. */
  private duckScale = 1;
  private readonly mediaSources = new MediaElementSourceTracker();
  private unlocked = false;
  private suspendedByVisibility = false;
  private listenersAttached = false;
  private disposed = false;
  private visibilityGen = 0;
  private visibilityListener: ((hidden: boolean) => void) | null = null;
  private readonly levelListeners = new Set<() => void>();

  private readonly onGesture = (): void => {
    void this.unlock();
  };

  private readonly onVisibilityChange = (): void => {
    if (typeof document === "undefined" || this.disposed) {
      return;
    }
    this.visibilityGen += 1;
    const gen = this.visibilityGen;
    if (document.hidden) {
      if (this.ctx !== null && this.ctx.state === "running") {
        this.suspendedByVisibility = true;
        void this.ctx.suspend();
      }
      this.visibilityListener?.(true);
    } else {
      if (this.ctx !== null && this.unlocked && (this.suspendedByVisibility || this.ctx.state === "suspended")) {
        this.suspendedByVisibility = false;
        void Promise.resolve(this.ctx.resume())
          .catch(() => { /* ignore autoplay/headless resume errors */ })
          .then(() => {
            if (this.disposed || this.visibilityGen !== gen || this.suspendedByVisibility || document.hidden) {
              return;
            }
            this.visibilityListener?.(false);
          });
        return;
      }
      this.suspendedByVisibility = false;
      this.visibilityListener?.(false);
    }
  };

  constructor(options: AudioBusEngineOptions = {}) {
    this.contextFactory = options.contextFactory;
    this.rampSec = Math.max(0, options.rampSec ?? DEFAULT_RAMP_SEC);
    this.masterMuted = options.initialMute ?? false;
    this.visibilityListener = options.onVisibilitySuspendChange ?? null;
    this.volumesPct = {
      Master: clampNum(options.initialVolumes?.Master ?? 100, 0, 100),
      Music: clampNum(options.initialVolumes?.Music ?? 80, 0, 100),
      Ambience: clampNum(options.initialVolumes?.Ambience ?? 80, 0, 100),
      SFX: clampNum(options.initialVolumes?.SFX ?? 80, 0, 100),
      UI: clampNum(options.initialVolumes?.UI ?? 80, 0, 100),
    };

    if (options.context !== undefined) {
      this.attachContext(options.context);
    } else if (options.autoAttachBrowserListeners !== false) {
      this.attachBrowserListeners();
    }
  }

  /** Lazily initializes and wires the 5-bus Web Audio graph on first use. */
  ensureContext(): AudioContextLike | null {
    if (this.disposed) {
      return null;
    }
    if (this.ctx !== null) {
      return this.ctx;
    }
    let created: AudioContextLike | null = null;
    if (this.contextFactory !== undefined) {
      created = this.contextFactory();
    } else if (typeof window !== "undefined") {
      const Ctor = window.AudioContext;
      if (typeof Ctor === "function") {
        created = new Ctor();
      }
    }
    if (created !== null) {
      this.attachContext(created);
    }
    return this.ctx;
  }

  /** Returns the underlying `AudioContextLike` if already created. */
  context(): AudioContextLike | null {
    return this.ctx;
  }

  /** Returns the input `GainNode` for a given bus (`null` if headless before init). */
  getBusInput(bus: BusName): GainNodeLike | null {
    return this.busGains[bus] ?? null;
  }

  /** Connects an HTML `<audio>` element directly to `Music` or `Ambience` via a tracked `MediaElementAudioSourceNode`. */
  connectMediaElement(
    element: HTMLMediaElement,
    bus: "Music" | "Ambience",
  ): AudioNodeLike | null {
    const ctx = this.ensureContext();
    const target = this.busGains[bus];
    if (ctx === null || target === undefined) {
      return null;
    }
    const source = this.mediaSources.create(ctx, element);
    if (source === null) {
      return null;
    }
    source.connect(target);
    return source;
  }

  /** Creates a tracked `MediaElementAudioSourceNode` on an existing context (never forces pre-gesture creation). */
  createTrackedMediaElementSource(element: HTMLMediaElement): AudioNodeLike | null {
    if (this.ctx === null) return null;
    return this.mediaSources.create(this.ctx, element);
  }

  /** Disconnects and untracks a previously created `MediaElementAudioSourceNode` (`RC607-P3-22`). */
  disconnectMediaElement(node: AudioNodeLike | null): void {
    this.mediaSources.disconnect(node);
  }

  /** Returns the count of currently tracked `MediaElementAudioSourceNode`s. */
  trackedMediaElementCount(): number {
    return this.mediaSources.trackedCount();
  }

  /** Unlocks autoplay on user gesture (`pointerdown` / `keydown` / `touchstart`). */
  async unlock(): Promise<void> {
    if (this.disposed) return;
    const ctx = this.ensureContext();
    if (ctx === null) return;
    this.unlocked = true;
    if (ctx.state === "suspended") {
      try { await ctx.resume(); } catch { /* autoplay/headless may defer until trusted gesture */ }
    }
  }

  /** Registers a listener invoked when document visibility pauses/resumes audio (RC507-P3-20). */
  setVisibilitySuspendListener(listener: ((hidden: boolean) => void) | null): void {
    this.visibilityListener = listener;
  }

  /** Calls `listener` after any volume or mute change, whoever made it; returns an unsubscribe callback. */
  subscribeLevels(listener: () => void): () => void {
    this.levelListeners.add(listener);
    return () => { this.levelListeners.delete(listener); };
  }

  /** Sets a bus volume percentage (`0..100`) with click-free gain ramping. */
  setBusVolumePct(bus: BusName, pct: number, fadeSec: number = this.rampSec): void {
    const clamped = clampNum(pct, 0, 100);
    this.volumesPct[bus] = clamped;
    this.applyBusGain(bus, fadeSec);
    this.emitLevels();
  }

  /** Sets master mute state with click-free gain ramping. */
  setMasterMute(muted: boolean, fadeSec: number = this.rampSec): void {
    this.masterMuted = muted;
    this.applyBusGain("Master", fadeSec);
    this.emitLevels();
  }

  /** Applies mute + all 5 bus percentages together (e.g. from `SettingsDto`). */
  applyLevels(
    muted: boolean,
    volumes: Partial<Record<BusName, number>>,
    fadeSec: number = this.rampSec,
  ): void {
    this.masterMuted = muted;
    for (const bus of BUS_NAMES) {
      const next = volumes[bus];
      if (next !== undefined) {
        this.volumesPct[bus] = clampNum(next, 0, 100);
      }
      this.applyBusGain(bus, fadeSec);
    }
    this.emitLevels();
  }

  /** Returns the current master mute flag. */
  isMasterMuted(): boolean {
    return this.masterMuted;
  }

  /** Sets how much of every combat/event duck is applied (`0` = ducking off, `1` = authored depth), live. */
  setDuckScale(scale: number, fadeSec: number = 0.05): void {
    const next = Number.isFinite(scale) ? clampNum(scale, 0, 1) : 1;
    if (next === this.duckScale) return;
    this.duckScale = next;
    this.applyMusicDuckGain(fadeSec, "linear");
    this.applyAmbienceDuckGain(fadeSec);
  }

  /** Returns the temporary Music duck offset in dB as heard (`<= 0`, after the player's ducking strength). */
  currentMusicDuckDb(): number {
    return this.musicDuckDb * this.duckScale || 0;
  }

  /** Returns the current pause-menu Music duck offset in dB (`<= 0`). */
  currentPauseDuckDb(): number {
    return this.musicPauseDuckDb;
  }

  /** Returns the current total Ambience duck offset in dB (`<= 0`, fight + pause duck combined). */
  currentAmbienceDuckDb(): number {
    return clampNum(this.ambienceDuckDb * this.duckScale + this.ambiencePauseDuckDb, MIN_AMBIENCE_DUCK_DB, 0);
  }

  /** Returns the current pause-menu Ambience duck offset in dB (`<= 0`). */
  currentAmbiencePauseDuckDb(): number {
    return this.ambiencePauseDuckDb;
  }

  /**
   * Temporarily ducks the `Music` bus additively by `duckDb` (`[-12, 0]`) for
   * `durationSec` using hold ratio `0.6` followed by linear release to `0 dB`.
   */
  duckMusic(duckDb: number, durationSec: number): void {
    const safeDb = Number.isFinite(duckDb)
      ? clampNum(duckDb, MIN_DUCK_DB, MAX_DUCK_DB)
      : 0;
    const safeDur = Number.isFinite(durationSec) ? Math.max(0, durationSec) : 0;
    if (safeDb >= 0 || safeDur <= 0) {
      this.restoreMusicDuck();
      return;
    }
    const isDucked = this.musicDuckDb < -0.0001;
    const targetDb = isDucked ? Math.min(this.musicDuckDb, safeDb) : safeDb;
    const prevRem = this.musicDuckHoldLeft + this.musicDuckReleaseLeft;
    const totalDur = Math.max(prevRem, safeDur);
    this.musicDuckDb = targetDb;
    this.musicDuckPeakDb = targetDb;
    this.musicDuckHoldLeft = totalDur * DUCK_HOLD_RATIO;
    this.musicDuckReleaseTotal = Math.max(0.001, totalDur * (1 - DUCK_HOLD_RATIO));
    this.musicDuckReleaseLeft = this.musicDuckReleaseTotal;
    this.applyMusicDuckGain(0.015, "linear");
  }

  /** Immediately cancels temporary Music ducking (`fadeSec <= 0.03 s` for scrub safety). */
  restoreMusicDuck(fadeSec: number = 0.015): void {
    const wasDucked =
      this.musicDuckDb < -0.0001 ||
      this.musicDuckHoldLeft > 0 ||
      this.musicDuckReleaseLeft > 0;
    this.musicDuckDb = 0;
    this.musicDuckPeakDb = 0;
    this.musicDuckHoldLeft = 0;
    this.musicDuckReleaseTotal = 0;
    this.musicDuckReleaseLeft = 0;
    if (wasDucked) {
      this.applyMusicDuckGain(Math.min(0.03, Math.max(0, fadeSec)), "linear");
    }
  }

  /**
   * Steps temporary Music duck hold/release envelope deterministically by `deltaSec`. Call it from one
   * clock only. `fadeSec` should match the caller's step so a coarse clock still releases smoothly.
   */
  stepDuck(deltaSec: number, fadeSec: number = 0.015): void {
    if (!Number.isFinite(deltaSec) || deltaSec <= 0) {
      return;
    }
    if (
      this.musicDuckDb >= -0.0001 &&
      this.musicDuckHoldLeft <= 0 &&
      this.musicDuckReleaseLeft <= 0
    ) {
      return;
    }
    let rem = deltaSec;
    if (this.musicDuckHoldLeft > 0) {
      const used = Math.min(this.musicDuckHoldLeft, rem);
      this.musicDuckHoldLeft -= used;
      rem -= used;
    }
    if (rem > 0 && this.musicDuckReleaseLeft > 0) {
      this.musicDuckReleaseLeft = Math.max(0, this.musicDuckReleaseLeft - rem);
      if (this.musicDuckReleaseLeft <= 0) {
        this.musicDuckDb = 0;
        this.musicDuckPeakDb = 0;
        this.musicDuckReleaseTotal = 0;
      } else {
        const frac = clampNum(
          this.musicDuckReleaseLeft / Math.max(0.001, this.musicDuckReleaseTotal),
          0,
          1,
        );
        this.musicDuckDb = this.musicDuckPeakDb * frac;
      }
    } else if (this.musicDuckHoldLeft <= 0 && this.musicDuckReleaseLeft <= 0) {
      this.musicDuckDb = 0;
      this.musicDuckPeakDb = 0;
      this.musicDuckReleaseTotal = 0;
    }
    this.applyMusicDuckGain(fadeSec, "linear");
  }

  /** Smoothly applies pause-menu Music ducking (e.g. `-4 dB` over `0.25 s`). */
  setPauseDuckDb(
    duckDb: number,
    fadeSec: number = DEFAULT_PAUSE_DUCK_FADE_SEC,
  ): void {
    const safeDb = Number.isFinite(duckDb)
      ? clampNum(duckDb, MIN_DUCK_DB, 0)
      : 0;
    if (Math.abs(this.musicPauseDuckDb - safeDb) < 1e-4) {
      return;
    }
    this.musicPauseDuckDb = safeDb;
    this.applyMusicDuckGain(Math.max(0, fadeSec), "target");
  }

  /** Smoothly applies Ambience ducking (e.g. `-6 dB` during active combat). */
  setAmbienceDuckDb(duckDb: number, fadeSec: number = DEFAULT_AMBIENCE_DUCK_FADE_SEC): void {
    const safeDb = Number.isFinite(duckDb) ? clampNum(duckDb, MIN_AMBIENCE_DUCK_DB, 0) : 0;
    if (Math.abs(this.ambienceDuckDb - safeDb) < 1e-4) return;
    this.ambienceDuckDb = safeDb;
    this.applyAmbienceDuckGain(Math.max(0, fadeSec));
  }

  /** Smoothly applies pause-menu Ambience ducking (`-4 dB` matching v1 FP-46; `RC607-P3-09`). */
  setAmbiencePauseDuckDb(
    duckDb: number,
    fadeSec: number = DEFAULT_PAUSE_DUCK_FADE_SEC,
  ): void {
    const safeDb = Number.isFinite(duckDb) ? clampNum(duckDb, MIN_DUCK_DB, 0) : 0;
    if (Math.abs(this.ambiencePauseDuckDb - safeDb) < 1e-4) return;
    this.ambiencePauseDuckDb = safeDb;
    this.applyAmbienceDuckGain(Math.max(0, fadeSec));
  }

  /** Returns the Master limiter node if initialized. */
  getMasterLimiter(): CompressorNodeLike | null {
    return this.masterLimiter;
  }

  /** Returns the SFX glue compressor node if initialized. */
  getSfxGlueCompressor(): CompressorNodeLike | null {
    return this.sfxGlue;
  }

  /** Returns the Master gain node if initialized. */
  getMasterGain(): GainNodeLike | null {
    return this.masterGain;
  }

  /** Read-only diagnostic snapshot of all 5 buses. */
  snapshot(): Record<BusName, BusSnapshot> {
    const musicDuckTotal = this.currentMusicDuckDb() + this.musicPauseDuckDb;
    const makeEntry = (bus: BusName, extraDuckDb: number): BusSnapshot => {
      const pct = this.volumesPct[bus];
      const baseDb = percentToDb(pct);
      const effectiveDb =
        pct <= 0 || (bus === "Master" && this.masterMuted)
          ? MIN_DB
          : Math.max(MIN_DB, baseDb + extraDuckDb);
      return {
        volumePct: pct,
        effectiveDb,
        gain: dbToGain(effectiveDb),
        mute: pct <= 0 || (bus === "Master" && this.masterMuted),
      };
    };
    return {
      Master: makeEntry("Master", 0),
      Music: makeEntry("Music", musicDuckTotal),
      Ambience: makeEntry("Ambience", this.currentAmbienceDuckDb()),
      SFX: makeEntry("SFX", 0),
      UI: makeEntry("UI", 0),
    };
  }

  /** Removes global browser listeners and closes the `AudioContext`. */
  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.visibilityListener = null;
    this.detachBrowserListeners();
    this.levelListeners.clear();
    this.mediaSources.disconnectAll();
    if (this.ctx !== null && this.ctx.state !== "closed") {
      void this.ctx.close();
    }
    this.ctx = null;
    this.masterGain = null;
    this.masterLimiter = null;
    this.sfxGlue = null;
    this.busGains = {};
    this.duckGains = {};
    this.busRamps = {};
    this.duckRamps = {};
  }

  private attachContext(ctx: AudioContextLike): void {
    this.ctx = ctx;
    const graph = buildAudioBusGraph(
      ctx,
      this.currentMusicDuckDb() + this.musicPauseDuckDb,
      this.currentAmbienceDuckDb(),
    );
    this.masterLimiter = graph.masterLimiter;
    this.masterGain = graph.masterGain;
    this.sfxGlue = graph.sfxGlue;
    this.busGains = graph.busGains;
    this.duckGains = graph.duckGains;
    this.duckRamps = graph.duckRamps;
    for (const bus of BUS_NAMES) {
      this.applyBusGain(bus, 0);
    }
  }

  private applyAmbienceDuckGain(fadeSec: number): void {
    const duckNode = this.duckGains.Ambience;
    if (duckNode === undefined || this.ctx === null) return;
    const now = this.ctx.currentTime;
    const dur = Math.max(0, fadeSec);
    const prevRamp = this.duckRamps.Ambience ?? constantGain(1);
    const from = gainRampAt(prevRamp, now);
    const target = dbToGain(this.currentAmbienceDuckDb());
    scheduleGainTarget(duckNode.gain, now, target, dur, "target", from, hasActiveRamp(prevRamp, now));
    this.duckRamps.Ambience = dur > 0 ? { from, to: target, startSec: now, endSec: now + dur, mode: "target" } : constantGain(target);
  }

  private emitLevels(): void {
    for (const listener of this.levelListeners) listener();
  }

  private applyBusGain(bus: BusName, fadeSec: number): void {
    const node = this.busGains[bus];
    if (node === undefined || this.ctx === null) return;
    const pct = this.volumesPct[bus];
    const muted = pct <= 0 || (bus === "Master" && this.masterMuted);
    const target = muted ? 0 : dbToGain(percentToDb(pct));
    const now = this.ctx.currentTime;
    const dur = Math.max(0, fadeSec);
    const prevRamp = this.busRamps[bus] ?? constantGain(target);
    const from = gainRampAt(prevRamp, now);
    scheduleGainTarget(node.gain, now, target, dur, "linear", from, hasActiveRamp(prevRamp, now));
    this.busRamps[bus] = dur > 0 ? { from, to: target, startSec: now, endSec: now + dur, mode: "linear" } : constantGain(target);
  }

  private applyMusicDuckGain(fadeSec: number, mode: "target" | "linear"): void {
    const duckNode = this.duckGains.Music;
    if (duckNode === undefined || this.ctx === null) return;
    const target = dbToGain(Math.max(MIN_DB, this.currentMusicDuckDb() + this.musicPauseDuckDb));
    const now = this.ctx.currentTime;
    const dur = Math.max(0, fadeSec);
    const prevRamp = this.duckRamps.Music ?? constantGain(1);
    const from = gainRampAt(prevRamp, now);
    scheduleGainTarget(duckNode.gain, now, target, dur, mode, from, hasActiveRamp(prevRamp, now));
    this.duckRamps.Music = dur > 0 ? { from, to: target, startSec: now, endSec: now + dur, mode } : constantGain(target);
  }

  private attachBrowserListeners(): void {
    if (this.listenersAttached || typeof window === "undefined") {
      return;
    }
    this.listenersAttached = true;
    window.addEventListener("pointerdown", this.onGesture, { once: true, passive: true });
    window.addEventListener("keydown", this.onGesture, { once: true, passive: true });
    window.addEventListener("touchstart", this.onGesture, { once: true, passive: true });
    if (typeof document !== "undefined") {
      document.addEventListener("visibilitychange", this.onVisibilityChange);
    }
  }

  private detachBrowserListeners(): void {
    if (!this.listenersAttached || typeof window === "undefined") {
      return;
    }
    this.listenersAttached = false;
    window.removeEventListener("pointerdown", this.onGesture);
    window.removeEventListener("keydown", this.onGesture);
    window.removeEventListener("touchstart", this.onGesture);
    if (typeof document !== "undefined") {
      document.removeEventListener("visibilitychange", this.onVisibilityChange);
    }
  }
}
