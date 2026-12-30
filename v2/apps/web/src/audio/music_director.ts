/**
 * Paradox-style dynamic soundtrack director over dual streamed `<audio>` A/B decks.
 *
 * Strictly streams via `<audio preload="none" crossorigin="anonymous">` piped to
 * `MediaElementAudioSourceNode` — NEVER decodes music or ambience into `AudioBuffer`.
 */

import {
  DEFAULT_AUDIO_ASSET_PREFIX,
  createPrivateRng,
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
import { PauseableTimeout } from "./music_timers.js";
import {
  MusicStingerState,
  buildStingerContext,
  formatDisplayTrackTitle,
} from "./music_stinger_state.js";
import { formatMusicPoolDisplayName } from "./music_pools.js";

export { AmbienceDirector, resolveAmbiencePool, type AmbienceDirectorOptions } from "./ambience_director.js";
export { createHtmlAudioStreamDeck, type StreamDeckFactory, type StreamDeckLike } from "./stream_deck.js";

export interface MusicDirectorState {
  readonly activePool: string; readonly activeSectKey: string; readonly pendingPool: string;
  readonly currentTrack: MusicTrackDef | null; readonly paused: boolean;
  readonly activeSlot: 0 | 1; readonly crossfading: boolean;
  readonly stingerActive: boolean; readonly inSilenceGap: boolean;
}

export interface EvaluateResult {
  readonly pool: string;
  readonly action: "idle" | "keep" | "start" | "switch_immediate" | "interrupt_fade" | "long_fade" | "defer_until_end";
}

export type MusicStateListener = (state: MusicDirectorState) => void;

export interface MusicDirectorOptions {
  readonly config: AudioConfig; readonly engine: AudioBusEngine; readonly deckFactory?: StreamDeckFactory;
  readonly assetPrefix?: string; readonly rng?: () => number; readonly useTimers?: boolean;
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
  private prevInMenu = false;
  private prevInTribulation = false;
  private inSilenceGap = false;
  private simulatedRemainingSec = -1;
  private hasPlayed = false;
  private gapExpiredWhilePaused = false;
  private playingFollowUpTrackId: string | null = null;

  private readonly stinger: MusicStingerState;
  private readonly gapTimer: PauseableTimeout;
  private readonly fadeTimer: PauseableTimeout;

  constructor(options: MusicDirectorOptions) {
    this.musicCfg = options.config.music;
    this.assetPrefix = options.assetPrefix ?? DEFAULT_AUDIO_ASSET_PREFIX;
    this.rng = options.rng ?? createPrivateRng(0x51a7c2b3);
    this.useTimers = options.useTimers ?? typeof setTimeout === "function";
    this.stinger = new MusicStingerState(this.useTimers);
    this.gapTimer = new PauseableTimeout(this.useTimers);
    this.fadeTimer = new PauseableTimeout(this.useTimers);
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
      activePool: this.activePool, activeSectKey: this.activeSectKey, pendingPool: this.pendingPool,
      currentTrack: this.currentTrack, paused: this.paused, activeSlot: this.activeSlot,
      crossfading: this.crossfading, stingerActive: this.stinger.isActive(), inSilenceGap: this.inSilenceGap,
    };
  }

  /** Returns localized track title (`title_zh` for `zh`, `title_vi` for `vi`, else `title`), or `""` when idle/gap. */
  displayTrackTitle(locale: string): string {
    return formatDisplayTrackTitle(this.currentTrack, locale);
  }

  /** Returns localized display name for the active pool (including Great Sect suffix for `sect_theme`). */
  displayActivePoolName(locale: string): string {
    return formatMusicPoolDisplayName(this.activePool, locale, this.activeSectKey);
  }

  /** Subscribes to track/pool/pause state changes; returns an unsubscribe callback. */
  subscribe(listener: MusicStateListener): () => void {
    this.listeners.add(listener);
    listener(this.state());
    return () => { this.listeners.delete(listener); };
  }

  /** Overrides remaining seconds for deterministic headless transition tests (`< 0` clears). */
  setSimulatedRemainingSec(seconds: number): void { this.simulatedRemainingSec = seconds; }

  setPoolEnabled(poolId: string, enabled: boolean): void {
    if (enabled) {
      this.disabledPools.delete(poolId);
    } else {
      this.disabledPools.add(poolId);
      if (poolId === "event_special") {
        this.clearStinger(); this.consumePendingFollowUp(); this.playingFollowUpTrackId = null;
      }
    }
    if (this.lastCtx !== null) {
      this.evaluateContext(this.lastCtx);
    } else if (!enabled && this.activePool === poolId) {
      this.activePool = ""; this.activeSectKey = ""; this.stop();
    }
  }

  isPoolEnabled(poolId: string): boolean { return !this.disabledPools.has(poolId); }

  tracksForPool(poolId: string, sectKey: string = ""): readonly MusicTrackDef[] {
    return tracksForMusicPool(this.musicCfg, poolId, sectKey);
  }

  selectActivePool(ctx: MusicContext): string {
    const tied = highestPriorityMusicPools(this.musicCfg, ctx, this.disabledPools, this.stinger.isActive());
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
  evaluateContext(ctx: MusicContext): EvaluateResult { return this.evaluateContextInternal(ctx, false); }

  /** Updates base `lastCtx` and exclusive transition latches without crossfading over an active stinger (RC7B-P1-04). */
  syncBaseContext(ctx: MusicContext): void {
    this.lastCtx = { ...ctx };
    this.prevInMenu = ctx.inMenu === true;
    this.prevInTribulation = ctx.inTribulation === true;
    this.wasInFight = ctx.inFight === true;
  }

  private evaluateContextInternal(ctx: MusicContext, fromStinger: boolean): EvaluateResult {
    const inMenu = ctx.inMenu === true;
    const inTribulation = ctx.inTribulation === true;
    const inFight = ctx.inFight === true;
    const prevInFight = this.wasInFight;
    const enteringExclusive =
      (inMenu && !this.prevInMenu) ||
      (inTribulation && !this.prevInTribulation) ||
      (inFight && !prevInFight);
    this.prevInMenu = inMenu;
    this.prevInTribulation = inTribulation;
    this.wasInFight = inFight;
    // Clear active stinger only on a transition INTO an exclusive mode (RC07-P2-15).
    if (!fromStinger && enteringExclusive) {
      this.clearStinger();
      this.consumePendingFollowUp();
      this.playingFollowUpTrackId = null;
    }
    // Never mutate `this.lastCtx` with stinger's ephemeral `specialEvent: true` (RC607-P2-12).
    if (!fromStinger) this.lastCtx = { ...ctx };
    const sectKey = (ctx.sectKey ?? "").trim().toLowerCase();
    const tied = highestPriorityMusicPools(this.musicCfg, ctx, this.disabledPools, this.stinger.isActive());
    let targetPool = "";
    if (tied.length > 0) {
      const keepActive = this.activePool.length > 0
        && (this.activePool !== "sect_theme" || sectKey === this.activeSectKey)
        && tied.some((c) => c.id === this.activePool);
      targetPool = keepActive ? this.activePool : tied.length === 1 ? (tied[0]?.id ?? "") : weightedPick(tied, this.rng).id;
    }
    if (targetPool.length === 0) {
      if (this.isPlaying()) this.stop();
      this.activePool = ""; this.activeSectKey = ""; this.emit();
      return { pool: "", action: "idle" };
    }

    const samePool = targetPool === this.activePool && (targetPool !== "sect_theme" || sectKey === this.activeSectKey);
    if (ctx.preferredTrackId && targetPool === "event_special" && (fromStinger || !this.stinger.isActive())) {
      this.preferredNextTrackId = ctx.preferredTrackId.trim();
    }
    if (samePool) {
      this.pendingPool = ""; this.pendingSectKey = "";
      if ((fromStinger || this.preferredNextTrackId.length > 0) && this.inSilenceGap) {
        this.clearTimer("gap"); this.inSilenceGap = false; this.gapExpiredWhilePaused = false;
      }
      if (this.preferredNextTrackId.length > 0 && targetPool === "event_special" && this.currentTrack?.id !== this.preferredNextTrackId) {
        this.pendingPool = targetPool; this.pendingSectKey = sectKey;
        this.beginCrossfade(true);
        return { pool: this.activePool, action: "interrupt_fade" };
      }
      if (!this.isPlaying() && !this.hasLoadedTrack() && !this.paused && !this.inSilenceGap) {
        this.startNextTrack(this.activePool, this.activeSectKey);
        return { pool: this.activePool, action: "start" };
      }
      return { pool: this.activePool, action: "keep" };
    }

    const interrupts = shouldPoolInterrupt(targetPool, this.musicCfg.pools[targetPool], ctx);
    const activePoolDisabled = this.activePool.length > 0 && this.disabledPools.has(this.activePool);
    // Keep stinger follow-up (e.g. `after_the_tribulation_rain`) playing across unpause/non-interrupt updates (`RC15-7B-P1-02`).
    if (!fromStinger && !interrupts && !activePoolDisabled && this.playingFollowUpTrackId !== null
      && this.activePool === "event_special" && this.currentTrack?.id === this.playingFollowUpTrackId) {
      this.pendingPool = targetPool; this.pendingSectKey = sectKey; this.emit();
      return { pool: targetPool, action: "defer_until_end" };
    }
    if (interrupts || activePoolDisabled) this.playingFollowUpTrackId = null;
    const leavingFight = prevInFight && !inFight && this.activePool === "war" && targetPool !== "war";
    if (!this.isPlaying()) {
      this.clearTimer("gap"); this.inSilenceGap = false; this.gapExpiredWhilePaused = false;
      if (this.paused) {
        this.lastFinishedTrackId = this.currentTrack?.id ?? this.lastFinishedTrackId;
        this.cancelFade(); this.decks[this.activeSlot].stop(); this.currentTrack = null;
      }
      this.pendingPool = ""; this.pendingSectKey = "";
      this.switchPoolState(targetPool, sectKey);
      if (!this.paused) this.startNextTrack(this.activePool, this.activeSectKey); else this.emit();
      return { pool: this.activePool, action: "switch_immediate" };
    }

    this.pendingPool = targetPool;
    this.pendingSectKey = sectKey;
    if (interrupts || leavingFight || activePoolDisabled || this.remainingSec() > this.musicCfg.longRemainingSec) {
      this.beginCrossfade(interrupts);
      return { pool: targetPool, action: interrupts ? "interrupt_fade" : "long_fade" };
    }
    this.emit();
    return { pool: targetPool, action: "defer_until_end" };
  }

  /** Triggers a temporary breakthrough / special-event stinger and optional follow-up calm track. */
  triggerSpecialStinger(preferredTrackId = "", durationSec = 24.0, followUpTrackId = ""): boolean {
    if (!this.isPoolEnabled("event_special") || this.tracksForPool("event_special").length === 0) return false;
    const { cleanPreferred } = this.stinger.activate(
      preferredTrackId, durationSec, followUpTrackId, this.paused, () => this.onStingerTimeout(),
    );
    this.preferredNextTrackId = cleanPreferred;
    // Place `preferredTrackId` AFTER `...this.lastCtx` so stale follow-up hints cannot shadow stinger (RC607-P1-11).
    this.evaluateContextInternal(buildStingerContext(this.lastCtx, cleanPreferred), true);
    return true;
  }

  setPaused(paused: boolean): void {
    this.paused = paused;
    if (paused) {
      for (const deck of this.decks) deck.pause();
      this.gapTimer.pause(); this.stinger.pauseTimer(); this.fadeTimer.pause();
      this.emit();
      return;
    }
    this.fadeTimer.resume();
    if (this.stinger.isExpiredWhilePaused()) {
      this.stinger.clearExpiredWhilePaused();
      if (this.onStingerTimeout()) return;
    } else {
      this.stinger.resumeTimer();
    }
    if (this.gapExpiredWhilePaused) { this.gapExpiredWhilePaused = false; this.onGapTimeout(); return; }
    // Check silence gap BEFORE resuming any deck so finished decks never replay (RC07-P1-17).
    if (this.inSilenceGap) {
      if (this.gapTimer.isActive()) { this.gapTimer.resume(); this.emit(); } else { this.onGapTimeout(); }
      return;
    }
    if (this.currentTrack !== null) {
      const active = this.decks[this.activeSlot];
      if (active.src.length > 0) void active.play();
      if (this.crossfading) {
        const inactive = this.decks[this.activeSlot === 0 ? 1 : 0];
        if (inactive.src.length > 0) void inactive.play();
      }
    }
    if (this.lastCtx !== null) {
      const res = this.evaluateContext(this.lastCtx);
      if (
        res.pool.length > 0 &&
        res.action !== "start" &&
        res.action !== "switch_immediate" &&
        !this.isPlaying() &&
        !this.hasLoadedTrack() &&
        !this.inSilenceGap
      ) {
        this.startNextTrack(this.activePool, this.activeSectKey);
      }
    } else if (this.activePool.length > 0 && !this.isPlaying() && !this.hasLoadedTrack() && !this.inSilenceGap) {
      this.startNextTrack(this.activePool, this.activeSectKey);
    }
  }

  skipTrack(): void {
    this.cancelFade(); this.clearStinger(); this.consumePendingFollowUp();
    this.playingFollowUpTrackId = null; this.clearTimer("gap"); this.inSilenceGap = false;
    for (const deck of this.decks) { deck.stop(); deck.setGain(0, 0); }
    if (this.pendingPool.length > 0) {
      this.switchPoolState(this.pendingPool, this.pendingSectKey);
      this.pendingPool = ""; this.pendingSectKey = "";
    } else if (this.lastCtx !== null) {
      const next = this.selectActivePool(this.lastCtx);
      if (next.length > 0) this.switchPoolState(next, (this.lastCtx.sectKey ?? "").trim().toLowerCase());
    }
    if (this.activePool.length > 0 && !this.paused) this.startNextTrack(this.activePool, this.activeSectKey);
    else { this.currentTrack = null; this.emit(); }
  }

  stop(): void {
    this.cancelFade(); this.clearStinger(); this.consumePendingFollowUp();
    this.playingFollowUpTrackId = null; this.clearTimer("gap");
    this.inSilenceGap = false; this.gapExpiredWhilePaused = false; this.hasPlayed = false;
    for (const deck of this.decks) { deck.stop(); deck.setGain(0, 0); }
    if (this.currentTrack !== null) this.lastFinishedTrackId = this.currentTrack.id;
    this.currentTrack = null; this.pendingPool = ""; this.pendingSectKey = "";
    this.emit();
  }

  notifyTrackEnded(slot: 0 | 1 = this.activeSlot): void { this.onTrackEnded(slot); }

  /** Restarts the active music deck after first user gesture if autoplay blocked initial play. */
  unlockPlayback(): void {
    if (this.paused) return;
    const active = this.decks[this.activeSlot];
    if (active.src.length > 0 && active.paused) void active.play();
    else if (this.activePool.length > 0 && !this.isPlaying() && !this.inSilenceGap) this.startNextTrack(this.activePool, this.activeSectKey);
  }

  dispose(): void {
    this.clearTimer("gap");
    this.stinger.dispose();
    this.clearTimer("fade");
    this.listeners.clear();
    this.decks[0].dispose();
    this.decks[1].dispose();
  }

  private switchPoolState(newPool: string, newSectKey: string): void {
    const prevId = this.currentTrack?.id ?? this.lastFinishedTrackId;
    if (prevId.length > 0) this.excludedAfterSwitchId = prevId;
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
    this.currentTrack = track;
    // The session's first track fades in from silence; later ones follow a silent gap and start at level.
    const fadeInSec = this.hasPlayed || this.paused ? 0 : this.musicCfg.fadeSec;
    active.setGain(fadeInSec > 0 ? 0 : 1, 0);
    if (!this.paused) {
      this.consumePendingFollowUp();
      this.hasPlayed = true;
      void active.play();
      if (fadeInSec > 0) active.setGain(1, fadeInSec);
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
    if (nextPool.length === 0) return;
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
      this.consumePendingFollowUp();
      newDeck.loop = false;
      newDeck.src = normalizeAssetUrl(nextTrack.file, this.assetPrefix);
      newDeck.setGain(0, 0);
      void newDeck.play();
      newDeck.setGain(1, fadeSec);
    }
    oldDeck.setGain(0, fadeSec);
    this.crossfading = fadeSec > 0 && this.useTimers;
    if (this.crossfading) {
      this.fadeTimer.arm(Math.round(fadeSec * 1000), () => { this.crossfading = false; oldDeck.stop(); this.emit(); }, this.paused);
    } else {
      oldDeck.stop();
      this.crossfading = false;
    }
    this.emit();
  }

  private onTrackEnded(slot: 0 | 1): void {
    if (slot !== this.activeSlot) return;
    // Clear deck src immediately so unpausing inside the silence gap cannot replay the ended track (RC07-P1-17).
    this.decks[slot].stop();
    if (this.currentTrack !== null) this.lastFinishedTrackId = this.currentTrack.id;
    this.currentTrack = null;
    const stingerEnd = this.stinger.consumeActive();
    if (stingerEnd.hadStinger && stingerEnd.followUpTrackId.length > 0 && this.isPoolEnabled("event_special")) {
      const followUp = stingerEnd.followUpTrackId;
      this.stinger.setFollowUpPending(true);
      this.playingFollowUpTrackId = followUp;
      this.pendingPool = "";
      this.pendingSectKey = "";
      this.switchPoolState("event_special", "");
      this.preferredNextTrackId = followUp;
      if (!this.paused) {
        this.startNextTrack("event_special", "");
        return;
      }
    } else {
      this.playingFollowUpTrackId = null;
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
    if (!this.inSilenceGap || !this.useTimers) return;
    const gMin = this.musicCfg.gapMinSec;
    const gMax = Math.max(gMin, this.musicCfg.gapMaxSec);
    const waitSec = gMax > gMin ? gMin + this.rng() * (gMax - gMin) : gMin;
    if (waitSec <= 0) { this.onGapTimeout(); return; }
    this.gapExpiredWhilePaused = false;
    this.gapTimer.arm(Math.round(waitSec * 1000), () => this.onGapTimeout(), this.paused);
  }

  private onGapTimeout(): void {
    if (this.paused) { this.gapExpiredWhilePaused = true; return; }
    this.gapExpiredWhilePaused = false;
    this.inSilenceGap = false;
    if (this.stinger.isFollowUpPending() && this.isPoolEnabled("event_special")) {
      if (this.activePool !== "event_special") this.switchPoolState("event_special", "");
      this.startNextTrack("event_special", "");
      return;
    }
    if (this.lastCtx !== null) {
      const freshPool = this.selectActivePool(this.lastCtx);
      const freshSect = (this.lastCtx.sectKey ?? "").trim().toLowerCase();
      if (freshPool === "event_special" && this.lastCtx.preferredTrackId !== undefined && this.lastCtx.preferredTrackId.length > 0) {
        this.preferredNextTrackId = this.lastCtx.preferredTrackId.trim();
      }
      if (freshPool.length === 0) { this.activePool = ""; this.activeSectKey = ""; this.emit(); return; }
      if (freshPool !== this.activePool || (freshPool === "sect_theme" && freshSect !== this.activeSectKey)) {
        this.switchPoolState(freshPool, freshSect);
      }
    }
    if (this.activePool.length > 0) this.startNextTrack(this.activePool, this.activeSectKey);
  }

  private onStingerTimeout(): boolean {
    if (!this.stinger.isActive()) return false;
    if (this.paused) { this.stinger.markExpiredWhilePaused(); return false; }
    this.stinger.clearExpiredWhilePaused();
    const { followUpTrackId: followUp } = this.stinger.consumeActive();
    if (followUp.length > 0 && this.isPoolEnabled("event_special")) {
      this.stinger.setFollowUpPending(true);
      this.playingFollowUpTrackId = followUp;
      this.pendingPool = "event_special"; this.pendingSectKey = "";
      this.preferredNextTrackId = followUp;
      this.beginCrossfade(false);
      return true;
    }
    this.playingFollowUpTrackId = null;
    if (this.lastCtx === null) return false;
    const { preferredTrackId: _dropPref, ...restCtx } = this.lastCtx;
    const cleanCtx: MusicContext = { ...restCtx, specialEvent: false };
    this.lastCtx = cleanCtx;
    const targetAfter = this.selectActivePool(cleanCtx);
    const sectAfter = (cleanCtx.sectKey ?? "").trim().toLowerCase();
    if (targetAfter.length > 0 && (targetAfter !== this.activePool || (targetAfter === "sect_theme" && sectAfter !== this.activeSectKey))) {
      this.pendingPool = targetAfter; this.pendingSectKey = sectAfter;
      this.beginCrossfade(cleanCtx.inFight === true);
      return true;
    }
    return false;
  }

  private cancelFade(): void {
    this.crossfading = false;
    this.clearTimer("fade");
    const inactive: 0 | 1 = this.activeSlot === 0 ? 1 : 0;
    this.decks[inactive].stop();
    this.decks[inactive].setGain(0, 0);
  }

  private consumePendingFollowUp(): void {
    if (!this.stinger.consumeFollowUp()) return;
    if (this.lastCtx !== null) {
      const { preferredTrackId: _drop, ...rest } = this.lastCtx;
      this.lastCtx = { ...rest, specialEvent: false };
    }
  }

  private clearStinger(): void { this.stinger.clear(); this.preferredNextTrackId = ""; }
  private clearTimer(which: "gap" | "fade"): void { if (which === "gap") this.gapTimer.clear(); else this.fadeTimer.clear(); }

  private hasLoadedTrack(): boolean {
    return this.currentTrack !== null && this.decks[this.activeSlot].src.length > 0;
  }

  private isPlaying(): boolean {
    if (this.simulatedRemainingSec >= 0) return true;
    const active = this.decks[this.activeSlot];
    return !active.paused && active.src.length > 0;
  }

  private remainingSec(): number {
    if (this.simulatedRemainingSec >= 0) return this.simulatedRemainingSec;
    const active = this.decks[this.activeSlot];
    return active.duration > 0 ? Math.max(0, active.duration - active.currentTime) : 0;
  }

  private emit(): void {
    const snap = this.state();
    for (const listener of this.listeners) listener(snap);
  }
}
