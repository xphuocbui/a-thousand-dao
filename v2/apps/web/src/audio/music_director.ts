/**
 * Paradox-style dynamic soundtrack director over dual streamed `<audio>` A/B decks.
 *
 * Strictly streams via `<audio preload="none" crossorigin="anonymous">` piped to
 * `MediaElementAudioSourceNode` — NEVER decodes music or ambience into `AudioBuffer`.
 * Re-exports `AmbienceDirector`, `resolveAmbiencePool`, and stream-deck helpers
 * for cohesive imports.
 */

import {
  DEFAULT_AUDIO_ASSET_PREFIX,
  normalizeAssetUrl,
  type AudioConfig,
  type MusicConfig,
  type MusicContext,
  type MusicTrackDef,
} from "./audio_types.js";
import type { AudioBusEngine } from "./audio_engine.js";
import {
  createHtmlAudioStreamDeck,
  weightedPick,
  type StreamDeckFactory,
  type StreamDeckLike,
} from "./stream_deck.js";
import {
  highestPriorityMusicPools,
  pickTrackFromMusicPool,
  shouldPoolInterrupt,
  tracksForMusicPool,
} from "./music_selector.js";

export {
  AmbienceDirector,
  resolveAmbiencePool,
  type AmbienceDirectorOptions,
} from "./ambience_director.js";
export {
  createHtmlAudioStreamDeck,
  type StreamDeckFactory,
  type StreamDeckLike,
} from "./stream_deck.js";

export interface MusicDirectorState {
  readonly activePool: string; readonly activeSectKey: string; readonly pendingPool: string;
  readonly currentTrack: MusicTrackDef | null; readonly paused: boolean;
  readonly activeSlot: 0 | 1; readonly crossfading: boolean;
  readonly stingerActive: boolean; readonly inSilenceGap: boolean;
}

export interface EvaluateResult {
  readonly pool: string;
  readonly action:
    | "idle"
    | "keep"
    | "start"
    | "switch_immediate"
    | "interrupt_fade"
    | "long_fade"
    | "defer_until_end";
}

export type MusicStateListener = (state: MusicDirectorState) => void;

export interface MusicDirectorOptions {
  readonly config: AudioConfig;
  readonly engine: AudioBusEngine;
  readonly deckFactory?: StreamDeckFactory;
  readonly assetPrefix?: string;
  readonly rng?: () => number;
  readonly useTimers?: boolean;
}

const DEFAULT_CROSSFADE_SEC = 2.2;
const DEFAULT_INTERRUPT_FADE_SEC = 0.9;

/** Dual-deck streaming music director reading `AudioConfig.music` (9 pools). */
export class MusicDirector {
  private readonly musicCfg: MusicConfig;
  private readonly assetPrefix: string;
  private readonly rng: () => number;
  private readonly useTimers: boolean;
  private readonly decks: readonly [StreamDeckLike, StreamDeckLike];
  private readonly listeners = new Set<MusicStateListener>();
  private readonly poolHistory = new Map<string, string[]>();
  private readonly disabledPools = new Set<string>();

  private activeSlot: 0 | 1 = 0;
  private activePool = "";
  private activeSectKey = "";
  private pendingPool = "";
  private pendingSectKey = "";
  private currentTrack: MusicTrackDef | null = null;
  private lastFinishedTrackId = "";
  private excludedAfterSwitchId = "";
  private preferredNextTrackId = "";
  private lastCtx: MusicContext | null = null;
  private paused = false;
  private crossfading = false;
  private wasInFight = false;
  private stingerActive = false;
  private inSilenceGap = false;
  private simulatedRemainingSec = -1;

  private gapTimer: ReturnType<typeof setTimeout> | null = null;
  private stingerTimer: ReturnType<typeof setTimeout> | null = null;
  private fadeTimer: ReturnType<typeof setTimeout> | null = null;

  constructor(options: MusicDirectorOptions) {
    this.musicCfg = options.config.music;
    this.assetPrefix = options.assetPrefix ?? DEFAULT_AUDIO_ASSET_PREFIX;
    this.rng = options.rng ?? Math.random;
    this.useTimers = options.useTimers ?? typeof setTimeout === "function";
    const factory: StreamDeckFactory =
      options.deckFactory ?? ((bus) => createHtmlAudioStreamDeck(options.engine, bus));
    this.decks = [factory("Music", 0), factory("Music", 1)];
    this.decks[0].onEnded = () => this.onTrackEnded(0);
    this.decks[1].onEnded = () => this.onTrackEnded(1);
    this.decks[0].setGain(1, 0);
    this.decks[1].setGain(0, 0);
  }

  /** Returns the current immutable state snapshot. */
  state(): MusicDirectorState {
    return {
      activePool: this.activePool,
      activeSectKey: this.activeSectKey,
      pendingPool: this.pendingPool,
      currentTrack: this.currentTrack,
      paused: this.paused,
      activeSlot: this.activeSlot,
      crossfading: this.crossfading,
      stingerActive: this.stingerActive,
      inSilenceGap: this.inSilenceGap,
    };
  }

  /** Returns localized track title (`title_vi` for `vi`, else `title`), or `""` when idle/gap. */
  displayTrackTitle(locale: string): string {
    if (this.currentTrack === null) {
      return "";
    }
    if (locale.trim().toLowerCase().startsWith("vi") && this.currentTrack.titleVi.length > 0) {
      return this.currentTrack.titleVi;
    }
    return this.currentTrack.title;
  }

  /** Subscribes to track/pool/pause state changes; returns an unsubscribe callback. */
  subscribe(listener: MusicStateListener): () => void {
    this.listeners.add(listener);
    listener(this.state());
    return () => {
      this.listeners.delete(listener);
    };
  }

  /** Overrides remaining seconds for deterministic headless transition tests (`< 0` clears). */
  setSimulatedRemainingSec(seconds: number): void {
    this.simulatedRemainingSec = seconds;
  }

  setPoolEnabled(poolId: string, enabled: boolean): void {
    if (enabled) {
      this.disabledPools.delete(poolId);
    } else {
      this.disabledPools.add(poolId);
    }
    if (this.lastCtx !== null) {
      this.evaluateContext(this.lastCtx);
    }
  }

  isPoolEnabled(poolId: string): boolean {
    return !this.disabledPools.has(poolId);
  }

  tracksForPool(poolId: string, sectKey: string = ""): readonly MusicTrackDef[] {
    return tracksForMusicPool(this.musicCfg, poolId, sectKey);
  }

  selectActivePool(ctx: MusicContext): string {
    const tied = highestPriorityMusicPools(this.musicCfg, ctx, this.disabledPools, this.stingerActive);
    return tied.length === 0 ? "" : tied.length === 1 ? (tied[0]?.id ?? "") : weightedPick(tied, this.rng).id;
  }

  pickNextTrack(poolId: string, sectKey: string = ""): MusicTrackDef | null {
    const chosen = pickTrackFromMusicPool(
      this.musicCfg, poolId, sectKey, this.poolHistory,
      this.excludedAfterSwitchId, this.preferredNextTrackId, this.rng,
    );
    this.preferredNextTrackId = "";
    this.excludedAfterSwitchId = "";
    return chosen;
  }

  /** Evaluates presentation context and executes the appropriate A/B pool transition. */
  evaluateContext(ctx: MusicContext): EvaluateResult {
    return this.evaluateContextInternal(ctx, false);
  }

  private evaluateContextInternal(ctx: MusicContext, fromStinger: boolean): EvaluateResult {
    const inFight = ctx.inFight === true;
    const prevInFight = this.wasInFight;
    this.wasInFight = inFight;
    if (!fromStinger && (ctx.inMenu === true || ctx.inTribulation === true || inFight)) {
      this.clearStinger();
    }
    this.lastCtx = { ...ctx };
    const sectKey = (ctx.sectKey ?? "").trim();
    const tied = highestPriorityMusicPools(
      this.musicCfg,
      ctx,
      this.disabledPools,
      this.stingerActive,
    );
    let targetPool = "";
    if (tied.length > 0) {
      if (
        this.activePool.length > 0 &&
        (this.activePool !== "sect_theme" || sectKey === this.activeSectKey) &&
        tied.some((c) => c.id === this.activePool)
      ) {
        targetPool = this.activePool;
      } else {
        targetPool = tied.length === 1 ? (tied[0]?.id ?? "") : weightedPick(tied, this.rng).id;
      }
    }
    if (targetPool.length === 0) {
      if (this.isPlaying()) {
        this.stop();
      }
      this.activePool = "";
      this.activeSectKey = "";
      this.emit();
      return { pool: "", action: "idle" };
    }

    const samePool =
      targetPool === this.activePool &&
      (targetPool !== "sect_theme" || sectKey === this.activeSectKey);
    if (ctx.preferredTrackId !== undefined && ctx.preferredTrackId.length > 0 && targetPool === "event_special") {
      this.preferredNextTrackId = ctx.preferredTrackId.trim();
    }
    if (samePool) {
      this.pendingPool = "";
      this.pendingSectKey = "";
      if (
        this.preferredNextTrackId.length > 0 &&
        targetPool === "event_special" &&
        this.currentTrack?.id !== this.preferredNextTrackId
      ) {
        this.pendingPool = targetPool;
        this.pendingSectKey = sectKey;
        this.beginCrossfade(true);
        return { pool: this.activePool, action: "interrupt_fade" };
      }
      if (!this.isPlaying() && !this.paused && !this.inSilenceGap) {
        this.startNextTrack(this.activePool, this.activeSectKey);
        return { pool: this.activePool, action: "start" };
      }
      return { pool: this.activePool, action: "keep" };
    }

    const interrupts = shouldPoolInterrupt(targetPool, this.musicCfg.pools[targetPool], ctx);
    const leavingFight = prevInFight && !inFight && this.activePool === "war" && targetPool !== "war";
    if (!this.isPlaying()) {
      this.pendingPool = "";
      this.pendingSectKey = "";
      this.switchPoolState(targetPool, sectKey);
      if (!this.paused) {
        this.startNextTrack(this.activePool, this.activeSectKey);
      } else {
        this.emit();
      }
      return { pool: this.activePool, action: "switch_immediate" };
    }

    this.pendingPool = targetPool;
    this.pendingSectKey = sectKey;
    if (interrupts || leavingFight || this.remainingSec() > this.musicCfg.longRemainingSec) {
      this.beginCrossfade(interrupts);
      return { pool: targetPool, action: interrupts ? "interrupt_fade" : "long_fade" };
    }
    this.emit();
    return { pool: targetPool, action: "defer_until_end" };
  }

  /** Triggers a temporary breakthrough / special-event stinger and returns afterward. */
  triggerSpecialStinger(preferredTrackId: string = "", durationSec: number = 24.0): boolean {
    if (!this.isPoolEnabled("event_special") || this.tracksForPool("event_special").length === 0) {
      return false;
    }
    this.stingerActive = true;
    this.preferredNextTrackId = preferredTrackId.trim();
    this.evaluateContextInternal({ ...(this.lastCtx ?? {}), specialEvent: true, inMenu: false }, true);
    this.clearTimer("stinger");
    if (this.useTimers && durationSec > 0) {
      this.stingerTimer = setTimeout(() => {
        this.stingerTimer = null;
        this.onStingerTimeout();
      }, Math.round(durationSec * 1000));
    }
    return true;
  }

  setPaused(paused: boolean): void {
    this.paused = paused;
    for (const deck of this.decks) {
      if (paused) deck.pause();
      else if (deck.src.length > 0) void deck.play();
    }
    if (!paused) {
      if (this.lastCtx !== null) {
        const res = this.evaluateContext(this.lastCtx);
        if (res.pool.length > 0 && !this.isPlaying() && !this.inSilenceGap) this.startNextTrack(this.activePool, this.activeSectKey);
      } else if (this.activePool.length > 0 && !this.isPlaying() && !this.inSilenceGap) {
        this.startNextTrack(this.activePool, this.activeSectKey);
      }
      return;
    }
    this.emit();
  }

  skipTrack(): void {
    this.cancelFade();
    this.clearStinger();
    this.clearTimer("gap");
    this.inSilenceGap = false;
    for (const deck of this.decks) {
      deck.stop();
      deck.setGain(0, 0);
    }
    if (this.pendingPool.length > 0) {
      this.switchPoolState(this.pendingPool, this.pendingSectKey);
      this.pendingPool = "";
      this.pendingSectKey = "";
    } else if (this.lastCtx !== null) {
      const next = this.selectActivePool(this.lastCtx);
      if (next.length > 0) {
        this.switchPoolState(next, (this.lastCtx.sectKey ?? "").trim());
      }
    }
    if (this.activePool.length > 0 && !this.paused) {
      this.startNextTrack(this.activePool, this.activeSectKey);
    } else {
      this.currentTrack = null;
      this.emit();
    }
  }

  stop(): void {
    this.cancelFade();
    this.clearStinger();
    this.clearTimer("gap");
    this.inSilenceGap = false;
    for (const deck of this.decks) {
      deck.stop();
      deck.setGain(0, 0);
    }
    if (this.currentTrack !== null) {
      this.lastFinishedTrackId = this.currentTrack.id;
    }
    this.currentTrack = null;
    this.pendingPool = "";
    this.pendingSectKey = "";
    this.emit();
  }

  notifyTrackEnded(slot: 0 | 1 = this.activeSlot): void {
    this.onTrackEnded(slot);
  }

  /** Restarts the active music deck after first user gesture if autoplay blocked initial play. */
  unlockPlayback(): void {
    if (this.paused) return;
    const active = this.decks[this.activeSlot];
    if (active.src.length > 0 && active.paused) void active.play();
    else if (this.activePool.length > 0 && !this.isPlaying() && !this.inSilenceGap) this.startNextTrack(this.activePool, this.activeSectKey);
  }

  dispose(): void {
    this.clearTimer("gap");
    this.clearTimer("stinger");
    this.clearTimer("fade");
    this.listeners.clear();
    this.decks[0].dispose();
    this.decks[1].dispose();
  }

  private switchPoolState(newPool: string, newSectKey: string): void {
    const prevId = this.currentTrack?.id ?? this.lastFinishedTrackId;
    if (prevId.length > 0) {
      this.excludedAfterSwitchId = prevId;
    }
    this.activePool = newPool;
    this.activeSectKey = newPool === "sect_theme" ? newSectKey : "";
  }

  private startNextTrack(poolId: string, sectKey: string): void {
    const track = this.pickNextTrack(poolId, sectKey);
    if (track === null) {
      this.currentTrack = null;
      this.emit();
      return;
    }
    this.cancelFade();
    this.clearTimer("gap");
    this.inSilenceGap = false;
    const inactive: 0 | 1 = this.activeSlot === 0 ? 1 : 0;
    this.decks[inactive].stop();
    this.decks[inactive].setGain(0, 0);
    const active = this.decks[this.activeSlot];
    active.loop = false;
    active.src = normalizeAssetUrl(track.file, this.assetPrefix);
    active.setGain(1, 0);
    this.currentTrack = track;
    if (!this.paused) {
      void active.play();
    }
    this.emit();
  }

  private beginCrossfade(isInterrupt: boolean): void {
    this.cancelFade();
    this.clearTimer("gap");
    this.inSilenceGap = false;
    const nextPool = this.pendingPool.length > 0 ? this.pendingPool : this.activePool;
    const nextSect = this.pendingPool.length > 0 ? this.pendingSectKey : this.activeSectKey;
    this.pendingPool = "";
    this.pendingSectKey = "";
    if (nextPool.length === 0) {
      return;
    }
    this.switchPoolState(nextPool, nextSect);
    const baseFade = this.musicCfg.fadeSec ?? DEFAULT_CROSSFADE_SEC;
    const intFade = this.musicCfg.interruptFadeSec ?? DEFAULT_INTERRUPT_FADE_SEC;
    const fadeSec = isInterrupt ? Math.min(baseFade, intFade) : baseFade;
    const oldSlot: 0 | 1 = this.activeSlot;
    const newSlot: 0 | 1 = oldSlot === 0 ? 1 : 0;
    const oldDeck = this.decks[oldSlot];
    const newDeck = this.decks[newSlot];
    const nextTrack = this.paused ? null : this.pickNextTrack(this.activePool, this.activeSectKey);
    this.activeSlot = newSlot;
    this.currentTrack = nextTrack;
    if (nextTrack !== null) {
      newDeck.loop = false;
      newDeck.src = normalizeAssetUrl(nextTrack.file, this.assetPrefix);
      newDeck.setGain(0, 0);
      void newDeck.play();
      newDeck.setGain(1, fadeSec);
    }
    oldDeck.setGain(0, fadeSec);
    this.crossfading = fadeSec > 0 && this.useTimers;
    if (this.crossfading) {
      this.fadeTimer = setTimeout(() => {
        this.fadeTimer = null;
        this.crossfading = false;
        oldDeck.stop();
        this.emit();
      }, Math.round(fadeSec * 1000));
    } else {
      oldDeck.stop();
      this.crossfading = false;
    }
    this.emit();
  }

  private onTrackEnded(slot: 0 | 1): void {
    if (slot !== this.activeSlot) {
      return;
    }
    if (this.currentTrack !== null) {
      this.lastFinishedTrackId = this.currentTrack.id;
    }
    this.currentTrack = null;
    if (this.stingerActive) {
      this.clearStinger();
      if (this.lastCtx !== null) {
        this.lastCtx = { ...this.lastCtx, specialEvent: false };
      }
    }
    if (this.pendingPool.length > 0) {
      const nextPool = this.pendingPool;
      const nextSect = this.pendingSectKey;
      this.pendingPool = "";
      this.pendingSectKey = "";
      this.switchPoolState(nextPool, nextSect);
    }
    this.inSilenceGap = this.activePool.length > 0;
    this.emit();
    if (!this.inSilenceGap || !this.useTimers) {
      return;
    }
    const gMin = this.musicCfg.gapMinSec;
    const gMax = Math.max(gMin, this.musicCfg.gapMaxSec);
    const waitSec = gMax > gMin ? gMin + this.rng() * (gMax - gMin) : gMin;
    if (waitSec <= 0) {
      this.onGapTimeout();
      return;
    }
    this.gapTimer = setTimeout(() => {
      this.gapTimer = null;
      this.onGapTimeout();
    }, Math.round(waitSec * 1000));
  }

  private onGapTimeout(): void {
    if (this.paused) {
      return;
    }
    this.inSilenceGap = false;
    if (this.lastCtx !== null) {
      const freshPool = this.selectActivePool(this.lastCtx);
      const freshSect = (this.lastCtx.sectKey ?? "").trim();
      if (freshPool.length === 0) {
        this.activePool = "";
        this.activeSectKey = "";
        this.emit();
        return;
      }
      if (
        freshPool !== this.activePool ||
        (freshPool === "sect_theme" && freshSect !== this.activeSectKey)
      ) {
        this.switchPoolState(freshPool, freshSect);
      }
    }
    if (this.activePool.length > 0) {
      this.startNextTrack(this.activePool, this.activeSectKey);
    }
  }

  private onStingerTimeout(): void {
    if (!this.stingerActive) {
      return;
    }
    this.clearStinger();
    if (this.lastCtx === null) {
      return;
    }
    const cleanCtx: MusicContext = { ...this.lastCtx, specialEvent: false };
    this.lastCtx = cleanCtx;
    const targetAfter = this.selectActivePool(cleanCtx);
    const sectAfter = (cleanCtx.sectKey ?? "").trim();
    if (
      targetAfter.length > 0 &&
      (targetAfter !== this.activePool ||
        (targetAfter === "sect_theme" && sectAfter !== this.activeSectKey))
    ) {
      this.pendingPool = targetAfter;
      this.pendingSectKey = sectAfter;
      this.beginCrossfade(false);
    }
  }

  private cancelFade(): void {
    this.crossfading = false;
    this.clearTimer("fade");
    const inactive: 0 | 1 = this.activeSlot === 0 ? 1 : 0;
    this.decks[inactive].stop();
    this.decks[inactive].setGain(0, 0);
  }

  private clearStinger(): void {
    this.stingerActive = false;
    this.preferredNextTrackId = "";
    this.clearTimer("stinger");
  }

  private clearTimer(which: "gap" | "stinger" | "fade"): void {
    if (which === "gap" && this.gapTimer !== null) {
      clearTimeout(this.gapTimer); this.gapTimer = null;
    } else if (which === "stinger" && this.stingerTimer !== null) {
      clearTimeout(this.stingerTimer); this.stingerTimer = null;
    } else if (which === "fade" && this.fadeTimer !== null) {
      clearTimeout(this.fadeTimer); this.fadeTimer = null;
    }
  }

  private isPlaying(): boolean {
    if (this.simulatedRemainingSec >= 0) {
      return true;
    }
    const active = this.decks[this.activeSlot];
    return !active.paused && active.src.length > 0;
  }

  private remainingSec(): number {
    if (this.simulatedRemainingSec >= 0) {
      return this.simulatedRemainingSec;
    }
    const active = this.decks[this.activeSlot];
    return active.duration > 0 ? Math.max(0, active.duration - active.currentTime) : 0;
  }

  private emit(): void {
    const snap = this.state();
    for (const listener of this.listeners) {
      listener(snap);
    }
  }
}
