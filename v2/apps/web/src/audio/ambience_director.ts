/**
 * Dual-deck streamed `<audio>` ambience director for the 5 ambience pools
 * (`120 s` rotation + `-6 dB` combat ducking) and contextual word-boundary resolver.
 */

import {
  DEFAULT_AUDIO_ASSET_PREFIX,
  MIN_DB,
  clampNum,
  createPrivateRng,
  dbToGain,
  normalizeAssetUrl,
  type AmbienceConfig,
  type AmbienceContext,
  type AudioConfig,
} from "./audio_types.js";
import type { AudioBusEngine } from "./audio_engine.js";
import { PauseableTimeout } from "./music_timers.js";
import {
  createHtmlAudioStreamDeck,
  type StreamDeckFactory,
  type StreamDeckLike,
} from "./stream_deck.js";

const MAX_AMBIENCE_VOLUME_DB = 6.0;
const DEFAULT_AMBIENCE_FADE_SEC = 2.5;
const DEFAULT_AMBIENCE_ROTATE_SEC = 120.0;
const DEFAULT_FIGHT_DUCK_DB = -6.0;

const WINTER_WORD_TOKENS = new Set([
  "snow", "snowy", "glacier", "tundra", "frost", "frozen",
  "ice", "icy", "alpine", "băng", "tuyết", "hàn",
]);

const WINTER_PHRASE_PAIRS: readonly (readonly [string, string])[] = [
  ["bắc", "cực"],
  ["northern", "peaks"],
  ["frost", "peak"],
];

const TOKEN_SPLIT_RE = /[\s_\-/.,;:()[\]{}'"!?·—–|]+/u;

/**
 * Pure deterministic contextual ambience pool resolver matching
 * `audio_cue_router.gd:resolve_ambience_pool`. Word-boundary checked so
 * `"hàn"` inside `"Thành"` or `"ice"` inside `"Justice"` never false-triggers.
 */
export function resolveAmbiencePool(ctx: AmbienceContext): string {
  if (ctx.onTitleScreen === true || ctx.silentAmbience === true) {
    return "";
  }
  if (ctx.inTribulation === true) {
    return "tribulation_storm";
  }
  if (ctx.inAbode === true || ctx.inWorkshop === true) {
    return "abode_sanctum";
  }
  if (
    ctx.inMarketAuction === true ||
    ctx.inMarket === true ||
    ctx.inBarter === true ||
    ctx.inAuction === true
  ) {
    return "market_auction";
  }
  if (ctx.isWinterPeaks === true || ctx.season === 3) {
    return "winter_peaks";
  }
  if ((ctx.climateBand ?? "").trim().toLowerCase() === "cold") {
    return "winter_peaks";
  }
  if (ctx.tempC !== undefined && ctx.tempC <= 2.0) {
    return "winter_peaks";
  }
  const hay = `${ctx.biome ?? ""} ${ctx.regionName ?? ""} ${ctx.placeName ?? ""}`.toLowerCase();
  const tokens = hay.split(TOKEN_SPLIT_RE).filter((t) => t.length > 0);
  for (let i = 0; i < tokens.length; i += 1) {
    const tok = tokens[i] ?? "";
    if (WINTER_WORD_TOKENS.has(tok)) {
      return "winter_peaks";
    }
    const next = tokens[i + 1];
    if (next !== undefined) {
      for (const [a, b] of WINTER_PHRASE_PAIRS) {
        if (tok === a && next === b) {
          return "winter_peaks";
        }
      }
    }
  }
  return "map_default";
}

export interface AmbienceDirectorOptions {
  readonly config: AudioConfig;
  readonly engine: AudioBusEngine;
  readonly deckFactory?: StreamDeckFactory;
  readonly assetPrefix?: string;
  readonly rng?: () => number;
  readonly poolFiles?: Readonly<Record<string, readonly string[]>>;
  readonly useTimers?: boolean;
}

/** Dual-deck streamed `<audio>` ambience director (5 pools, 120 s rotate, -6 dB fight duck). */
export class AmbienceDirector {
  private readonly cfg: AmbienceConfig;
  private readonly engine: AudioBusEngine;
  private readonly assetPrefix: string;
  private readonly rng: () => number;
  private readonly poolFiles: Readonly<Record<string, readonly string[]>>;
  private readonly useTimers: boolean;
  private readonly decks: readonly [StreamDeckLike, StreamDeckLike];

  private activeSlot: 0 | 1 = 0;
  private activePool = "";
  private activePath = "";
  private rotationElapsedSec = 0;
  private rotationCount = 0;
  private paused = false;
  private pendingCrossfade: { readonly filePath: string; readonly targetDb: number } | null = null;
  private readonly fadeOutTimer: PauseableTimeout;

  constructor(options: AmbienceDirectorOptions) {
    this.cfg = options.config.ambience;
    this.engine = options.engine;
    this.assetPrefix = options.assetPrefix ?? DEFAULT_AUDIO_ASSET_PREFIX;
    this.rng = options.rng ?? createPrivateRng(0x9e3779b9);
    this.poolFiles = options.poolFiles ?? {};
    this.useTimers = options.useTimers ?? typeof setTimeout === "function";
    this.fadeOutTimer = new PauseableTimeout(this.useTimers);
    const factory: StreamDeckFactory =
      options.deckFactory ?? ((bus) => createHtmlAudioStreamDeck(options.engine, bus));
    this.decks = [factory("Ambience", 0), factory("Ambience", 1)];
    this.decks[0].loop = true;
    this.decks[1].loop = true;
    this.decks[0].setGain(0, 0);
    this.decks[1].setGain(0, 0);
  }

  getActivePool(): string {
    return this.activePool;
  }

  getActivePath(): string {
    return this.activePath;
  }

  getRotationCount(): number {
    return this.rotationCount;
  }

  /** Sums `ambience.volume_db`, per-pool `volume_db`, and per-track `track_volumes_db`. */
  targetVolumeDb(poolId: string, filePath: string = ""): number {
    const baseDb = this.cfg.volumeDb;
    const poolDb = this.cfg.pools[poolId]?.volumeDb ?? 0;
    let trackDb = 0;
    const fp = filePath.trim();
    if (fp.length > 0) {
      const fileName = fp.split("/").pop() ?? fp;
      const stem = fileName.replace(/\.[^.]+$/, "");
      trackDb =
        this.cfg.trackVolumesDb[fp] ??
        this.cfg.trackVolumesDb[fileName] ??
        this.cfg.trackVolumesDb[stem] ??
        0;
    }
    return clampNum(baseDb + poolDb + trackDb, MIN_DB, MAX_AMBIENCE_VOLUME_DB);
  }

  /** Switches active ambience pool with A/B streamed crossfade. */
  setAmbience(poolId: string): boolean {
    const target = poolId.trim();
    if (target === this.activePool && target.length > 0) {
      return true;
    }
    const fadeSec = this.cfg.fadeSec || DEFAULT_AMBIENCE_FADE_SEC;
    if (target.length === 0 || this.cfg.pools[target] === undefined) {
      this.fadeOutAll(fadeSec);
      return false;
    }
    const files = this.poolFiles[target] ?? [];
    if (files.length === 0) {
      this.fadeOutAll(fadeSec);
      return false;
    }
    const pick = files[Math.floor(this.rng() * files.length)] ?? files[0] ?? "";
    this.activePool = target;
    this.activePath = pick;
    this.rotationElapsedSec = 0;
    this.crossfadeTo(pick, this.targetVolumeDb(target, pick));
    return true;
  }

  /** Resolves contextual ambience pool and crossfades if changed. */
  evaluateContext(ctx: AmbienceContext): string {
    const pool = resolveAmbiencePool(ctx);
    this.setAmbience(pool);
    return pool;
  }

  /** Advances the `120 s` rotation timer deterministically (no-op while paused; RC607-P2-11). */
  stepRotation(deltaSec: number): boolean {
    if (this.paused || !Number.isFinite(deltaSec) || deltaSec <= 0 || this.activePool.length === 0) {
      return false;
    }
    const period = this.cfg.rotateSec > 0 ? this.cfg.rotateSec : DEFAULT_AMBIENCE_ROTATE_SEC;
    this.rotationElapsedSec += deltaSec;
    if (this.rotationElapsedSec >= period) {
      this.rotationElapsedSec -= period;
      return this.rotateNow();
    }
    return false;
  }

  /** Crossfades to a different track inside the active ambience pool when `>= 2` files exist. */
  rotateNow(): boolean {
    if (this.paused || this.activePool.length === 0) {
      return false;
    }
    const files = this.poolFiles[this.activePool] ?? [];
    if (files.length < 2) {
      return false;
    }
    const candidates = files.filter((f) => f !== this.activePath);
    const next = candidates[Math.floor(this.rng() * candidates.length)] ?? candidates[0] ?? "";
    if (next.length === 0) {
      return false;
    }
    this.activePath = next;
    this.rotationCount += 1;
    this.crossfadeTo(next, this.targetVolumeDb(this.activePool, next));
    return true;
  }

  /** Applies `-6 dB` combat ducking onto the `Ambience` bus (0 dB when leaving fight). */
  setFightDuck(inFight: boolean, fadeSec: number = 0.35): void {
    this.engine.setAmbienceDuckDb(inFight ? DEFAULT_FIGHT_DUCK_DB : 0, fadeSec);
  }

  /** Restarts the active ambience deck after first user gesture if autoplay blocked initial play. */
  unlockPlayback(): void {
    if (this.paused) return;
    const active = this.decks[this.activeSlot];
    if (this.activePool.length > 0 && active.src.length > 0 && active.paused) {
      void active.play();
    }
  }

  /** Pauses or resumes active ambience decks and crossfade teardown timers cleanly (RC507-P3-20 / RC607-P2-11). */
  setPaused(paused: boolean): void {
    this.paused = paused;
    if (paused) {
      this.fadeOutTimer.pause();
      for (const deck of this.decks) deck.pause();
    } else {
      this.fadeOutTimer.resume();
      const pending = this.pendingCrossfade;
      if (pending !== null) {
        this.pendingCrossfade = null;
        this.crossfadeTo(pending.filePath, pending.targetDb);
        return;
      }
      const active = this.decks[this.activeSlot];
      if (this.activePool.length > 0 && active.src.length > 0 && active.paused) {
        void active.play();
      }
    }
  }

  dispose(): void {
    this.pendingCrossfade = null;
    this.clearFadeOutTimer();
    this.decks[0].dispose();
    this.decks[1].dispose();
  }

  private fadeOutAll(fadeSec: number): void {
    this.pendingCrossfade = null;
    this.clearFadeOutTimer();
    this.activePool = "";
    this.activePath = "";
    this.rotationElapsedSec = 0;
    this.decks[0].setGain(0, fadeSec);
    this.decks[1].setGain(0, fadeSec);
    if (fadeSec <= 0.001) {
      this.decks[0].pause();
      this.decks[1].pause();
    } else if (this.useTimers) {
      this.fadeOutTimer.arm(Math.round(fadeSec * 1000) + 50, () => {
        if (this.activePool.length === 0) {
          this.decks[0].pause();
          this.decks[1].pause();
        }
      }, this.paused);
    }
  }

  private clearFadeOutTimer(): void {
    this.fadeOutTimer.clear();
  }

  private crossfadeTo(filePath: string, targetDb: number): void {
    if (this.paused) {
      this.clearFadeOutTimer();
      this.pendingCrossfade = { filePath, targetDb };
      return;
    }
    this.pendingCrossfade = null;
    this.clearFadeOutTimer();
    const fadeSec = Math.max(0, this.cfg.fadeSec || DEFAULT_AMBIENCE_FADE_SEC);
    const oldSlot: 0 | 1 = this.activeSlot;
    const newSlot: 0 | 1 = oldSlot === 0 ? 1 : 0;
    const oldDeck = this.decks[oldSlot];
    const newDeck = this.decks[newSlot];
    this.activeSlot = newSlot;
    newDeck.loop = true;
    newDeck.src = normalizeAssetUrl(filePath, this.assetPrefix);
    newDeck.setGain(0, 0);
    void newDeck.play();
    newDeck.setGain(dbToGain(targetDb), fadeSec);
    oldDeck.setGain(0, fadeSec);
    if (fadeSec <= 0.001) {
      oldDeck.pause();
    } else if (this.useTimers) {
      this.fadeOutTimer.arm(Math.round(fadeSec * 1000) + 50, () => {
        if (this.activeSlot !== oldSlot) {
          oldDeck.pause();
        }
      }, this.paused);
    }
  }
}
