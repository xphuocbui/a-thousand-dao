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

/** Minimal structural `AudioParam` interface (satisfied by browser `AudioParam`). */
export interface AudioParamLike {
  value: number;
  setValueAtTime(value: number, startTime: number): unknown;
  linearRampToValueAtTime(value: number, endTime: number): unknown;
  setTargetAtTime(target: number, startTime: number, timeConstant: number): unknown;
  cancelScheduledValues(cancelTime: number): unknown;
  cancelAndHoldAtTime?: (cancelTime: number) => unknown;
}

/** Minimal structural `AudioNode` interface. */
export interface AudioNodeLike {
  connect(destination: AudioNodeLike): unknown;
  disconnect(): void;
}

/** Minimal structural `GainNode` interface. */
export interface GainNodeLike extends AudioNodeLike {
  readonly gain: AudioParamLike;
}

/** Minimal structural `DynamicsCompressorNode` interface. */
export interface CompressorNodeLike extends AudioNodeLike {
  readonly threshold: AudioParamLike;
  readonly ratio: AudioParamLike;
  readonly attack: AudioParamLike;
  readonly release: AudioParamLike;
  readonly knee: AudioParamLike;
}

/** Minimal structural `AudioContext` interface (Node-testable without global mocks). */
export interface AudioContextLike {
  readonly currentTime: number;
  readonly state: "suspended" | "running" | "closed" | string;
  readonly destination: AudioNodeLike;
  createGain(): GainNodeLike;
  createDynamicsCompressor(): CompressorNodeLike;
  createMediaElementSource?(element: HTMLMediaElement): AudioNodeLike;
  resume(): Promise<void>;
  suspend(): Promise<void>;
  close(): Promise<void>;
}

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
}

const DEFAULT_RAMP_SEC = 0.02;
const DEFAULT_PAUSE_DUCK_FADE_SEC = 0.25;
const DEFAULT_AMBIENCE_DUCK_FADE_SEC = 0.35;
const MIN_AMBIENCE_DUCK_DB = -24.0;

/**
 * Click-free gain scheduling helper: always cancels prior automation cleanly
 * before issuing `setTargetAtTime` or `linearRampToValueAtTime`.
 */
export function scheduleGainTarget(
  param: AudioParamLike,
  now: number,
  targetGain: number,
  durationSec: number,
  mode: "target" | "linear" = "linear",
): void {
  const safeTarget = Math.max(0, Number.isFinite(targetGain) ? targetGain : 0);
  const safeDur = Math.max(0, Number.isFinite(durationSec) ? durationSec : 0);
  const currentVal = Number.isFinite(param.value) ? param.value : 0;
  if (typeof param.cancelAndHoldAtTime === "function") {
    param.cancelAndHoldAtTime(now);
  } else {
    param.cancelScheduledValues(now);
  }
  param.setValueAtTime(currentVal, now);
  if (safeDur <= 0.0005) {
    param.setValueAtTime(safeTarget, now);
    return;
  }
  if (mode === "target") {
    const timeConstant = Math.max(0.001, safeDur / 3.0);
    param.setTargetAtTime(safeTarget, now, timeConstant);
  } else {
    param.linearRampToValueAtTime(safeTarget, now + safeDur);
  }
}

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

  private readonly volumesPct: Record<BusName, number>;
  private masterMuted: boolean;
  private musicDuckDb = 0;
  private musicDuckPeakDb = 0;
  private musicDuckHoldLeft = 0;
  private musicDuckReleaseTotal = 0;
  private musicDuckReleaseLeft = 0;
  private musicPauseDuckDb = 0;
  private ambienceDuckDb = 0;
  private unlocked = false;
  private suspendedByVisibility = false;
  private listenersAttached = false;
  private disposed = false;

  private readonly onGesture = (): void => {
    void this.unlock();
  };

  private readonly onVisibilityChange = (): void => {
    if (typeof document === "undefined" || this.ctx === null || this.disposed) {
      return;
    }
    if (document.hidden) {
      if (this.ctx.state === "running") {
        this.suspendedByVisibility = true;
        void this.ctx.suspend();
      }
    } else if (this.suspendedByVisibility && this.unlocked) {
      this.suspendedByVisibility = false;
      void this.ctx.resume();
    }
  };

  constructor(options: AudioBusEngineOptions = {}) {
    this.contextFactory = options.contextFactory;
    this.rampSec = Math.max(0, options.rampSec ?? DEFAULT_RAMP_SEC);
    this.masterMuted = options.initialMute ?? false;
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

  /** Connects an HTML `<audio>` element directly to `Music` or `Ambience` via `MediaElementAudioSourceNode`. */
  connectMediaElement(
    element: HTMLMediaElement,
    bus: "Music" | "Ambience",
  ): AudioNodeLike | null {
    const ctx = this.ensureContext();
    const target = this.busGains[bus];
    if (
      ctx === null ||
      target === undefined ||
      typeof ctx.createMediaElementSource !== "function"
    ) {
      return null;
    }
    const source = ctx.createMediaElementSource(element);
    source.connect(target);
    return source;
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

  /** Sets a bus volume percentage (`0..100`) with click-free gain ramping. */
  setBusVolumePct(bus: BusName, pct: number, fadeSec: number = this.rampSec): void {
    const clamped = clampNum(pct, 0, 100);
    this.volumesPct[bus] = clamped;
    this.applyBusGain(bus, fadeSec);
  }

  /** Sets master mute state with click-free gain ramping. */
  setMasterMute(muted: boolean, fadeSec: number = this.rampSec): void {
    this.masterMuted = muted;
    this.applyBusGain("Master", fadeSec);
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
  }

  /** Returns the current master mute flag. */
  isMasterMuted(): boolean {
    return this.masterMuted;
  }

  /** Returns the current temporary Music duck offset in dB (`<= 0`). */
  currentMusicDuckDb(): number {
    return this.musicDuckDb;
  }

  /** Returns the current pause-menu Music duck offset in dB (`<= 0`). */
  currentPauseDuckDb(): number {
    return this.musicPauseDuckDb;
  }

  /** Returns the current Ambience duck offset in dB (`<= 0`). */
  currentAmbienceDuckDb(): number {
    return this.ambienceDuckDb;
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

  /** Steps temporary Music duck hold/release envelope deterministically by `deltaSec`. */
  stepDuck(deltaSec: number): void {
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
    this.applyMusicDuckGain(0.015, "linear");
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
  setAmbienceDuckDb(
    duckDb: number,
    fadeSec: number = DEFAULT_AMBIENCE_DUCK_FADE_SEC,
  ): void {
    const safeDb = Number.isFinite(duckDb)
      ? clampNum(duckDb, MIN_AMBIENCE_DUCK_DB, 0)
      : 0;
    if (Math.abs(this.ambienceDuckDb - safeDb) < 1e-4) {
      return;
    }
    this.ambienceDuckDb = safeDb;
    const duckNode = this.duckGains.Ambience;
    if (duckNode !== undefined && this.ctx !== null) {
      scheduleGainTarget(
        duckNode.gain,
        this.ctx.currentTime,
        dbToGain(this.ambienceDuckDb),
        Math.max(0, fadeSec),
        "target",
      );
    }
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
    const musicDuckTotal = this.musicDuckDb + this.musicPauseDuckDb;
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
      Ambience: makeEntry("Ambience", this.ambienceDuckDb),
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
    this.detachBrowserListeners();
    if (this.ctx !== null && this.ctx.state !== "closed") {
      void this.ctx.close();
    }
    this.ctx = null;
    this.masterGain = null;
    this.masterLimiter = null;
    this.sfxGlue = null;
    this.busGains = {};
    this.duckGains = {};
  }

  private attachContext(ctx: AudioContextLike): void {
    this.ctx = ctx;

    // Master limiter matching default_bus_layout.tres (ceiling -1 dB, ratio 20).
    const limiter = ctx.createDynamicsCompressor();
    limiter.threshold.setValueAtTime(-1.0, ctx.currentTime);
    limiter.knee.setValueAtTime(0.0, ctx.currentTime);
    limiter.ratio.setValueAtTime(20.0, ctx.currentTime);
    limiter.attack.setValueAtTime(0.001, ctx.currentTime);
    limiter.release.setValueAtTime(0.05, ctx.currentTime);
    limiter.connect(ctx.destination);
    this.masterLimiter = limiter;

    const masterGain = ctx.createGain();
    masterGain.connect(limiter);
    this.masterGain = masterGain;
    this.busGains.Master = masterGain;

    // Music: busGain -> duckGain -> masterGain
    const musicDuck = ctx.createGain();
    musicDuck.gain.setValueAtTime(
      dbToGain(this.musicDuckDb + this.musicPauseDuckDb),
      ctx.currentTime,
    );
    musicDuck.connect(masterGain);
    this.duckGains.Music = musicDuck;
    const musicGain = ctx.createGain();
    musicGain.connect(musicDuck);
    this.busGains.Music = musicGain;

    // Ambience: busGain -> duckGain -> masterGain
    const ambDuck = ctx.createGain();
    ambDuck.gain.setValueAtTime(dbToGain(this.ambienceDuckDb), ctx.currentTime);
    ambDuck.connect(masterGain);
    this.duckGains.Ambience = ambDuck;
    const ambGain = ctx.createGain();
    ambGain.connect(ambDuck);
    this.busGains.Ambience = ambGain;

    // SFX: busGain -> SfxGlue compressor (-14 dB, ratio 2.5, 8 ms / 160 ms) -> masterGain
    const sfxGlue = ctx.createDynamicsCompressor();
    sfxGlue.threshold.setValueAtTime(-14.0, ctx.currentTime);
    sfxGlue.knee.setValueAtTime(6.0, ctx.currentTime);
    sfxGlue.ratio.setValueAtTime(2.5, ctx.currentTime);
    sfxGlue.attack.setValueAtTime(0.008, ctx.currentTime);
    sfxGlue.release.setValueAtTime(0.16, ctx.currentTime);
    sfxGlue.connect(masterGain);
    this.sfxGlue = sfxGlue;
    const sfxGain = ctx.createGain();
    sfxGain.connect(sfxGlue);
    this.busGains.SFX = sfxGain;

    // UI: busGain -> masterGain
    const uiGain = ctx.createGain();
    uiGain.connect(masterGain);
    this.busGains.UI = uiGain;

    for (const bus of BUS_NAMES) {
      this.applyBusGain(bus, 0);
    }
  }

  private applyBusGain(bus: BusName, fadeSec: number): void {
    const node = this.busGains[bus];
    if (node === undefined || this.ctx === null) {
      return;
    }
    const pct = this.volumesPct[bus];
    const muted = pct <= 0 || (bus === "Master" && this.masterMuted);
    const targetGain = muted ? 0 : dbToGain(percentToDb(pct));
    scheduleGainTarget(node.gain, this.ctx.currentTime, targetGain, fadeSec, "linear");
  }

  private applyMusicDuckGain(fadeSec: number, mode: "target" | "linear"): void {
    const duckNode = this.duckGains.Music;
    if (duckNode === undefined || this.ctx === null) {
      return;
    }
    const combinedDb = Math.max(MIN_DB, this.musicDuckDb + this.musicPauseDuckDb);
    scheduleGainTarget(
      duckNode.gain,
      this.ctx.currentTime,
      dbToGain(combinedDb),
      fadeSec,
      mode,
    );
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
