/**
 * Cooldown-gated `AudioCueRouter` (`8` SFX / `4` UI voices) with LRU buffer lookup,
 * pitch jitter, and optional Web Audio playback hook (`onVoicePlay` / `onStopAll`).
 */

import {
  MIN_DB,
  SFX_CACHE_MAX_BYTES,
  SFX_VOICE_CAP,
  UI_VOICE_CAP,
  clampNum,
  createPrivateRng,
  type AudioConfig,
  type SfxCueDef,
} from "./audio_types.js";
import { AudioBufferLruCache, VoicePool, type SfxBufferLike } from "./sfx_cache.js";

/** Returns the cached buffer, or `null` after starting a background load that ends in `onReady`. */
export type SfxBufferLoader = (stem: string, onReady?: (buf?: SfxBufferLike) => void) => SfxBufferLike | null;

export interface VoicePlayEvent {
  readonly bus: "SFX" | "UI";
  readonly stem: string;
  readonly pitchScale: number;
  readonly gainDb: number;
  readonly lowpassHz: number;
  readonly role: string;
}

export interface CuePlayTelemetry {
  readonly played: boolean;
  readonly reason: "ok" | "cooldown" | "unknown_cue" | "muted" | "voice_cap";
  readonly bus: "SFX" | "UI";
  readonly cueId: string;
  readonly pitchScale: number;
  readonly gainDb: number;
  readonly activeVoices: number;
  readonly virtualVoice: boolean;
}

const DEFAULT_VIRTUAL_VOICE_SEC = 0.25;
const DEFAULT_COOLDOWN_MS = 50;

/** Per-key cooldown-gated SFX (`8` voices) and UI (`4` voices) cue router. */
export class AudioCueRouter {
  private readonly cfg: AudioConfig;
  private readonly cache: AudioBufferLruCache;
  private readonly loader: SfxBufferLoader | undefined;
  private readonly onVoicePlay: ((ev: VoicePlayEvent) => void) | undefined;
  private readonly onStopAll: (() => void) | undefined;
  private readonly rng: () => number;
  private readonly nowFn: (() => number) | undefined;
  readonly sfxVoices: VoicePool;
  readonly uiVoices: VoicePool;
  private readonly cooldownUntilSec = new Map<string, number>();
  private clockSec = 0;
  private lastNowSec: number | null = null;
  /** Wall time already applied since the last `step()`, so a stepped clock does not count it twice. */
  private wallAdvancedSec = 0;

  constructor(
    cfg: AudioConfig,
    options: {
      readonly cache?: AudioBufferLruCache;
      readonly loader?: SfxBufferLoader;
      readonly onVoicePlay?: (ev: VoicePlayEvent) => void;
      readonly onStopAll?: () => void;
      readonly rng?: () => number;
      /** Monotonic clock in seconds (defaults to `performance.now() / 1000`). */
      readonly now?: () => number;
    } = {},
  ) {
    this.cfg = cfg;
    this.cache = options.cache ?? new AudioBufferLruCache(SFX_CACHE_MAX_BYTES);
    this.loader = options.loader;
    this.onVoicePlay = options.onVoicePlay;
    this.onStopAll = options.onStopAll;
    this.rng = options.rng ?? createPrivateRng(0x51a9c3d1);
    this.nowFn =
      options.now ??
      (typeof performance !== "undefined" && typeof performance.now === "function"
        ? () => performance.now() / 1000
        : () => Date.now() / 1000);
    this.sfxVoices = new VoicePool(Math.min(SFX_VOICE_CAP, cfg.sfx.poolSize));
    this.uiVoices = new VoicePool(Math.min(UI_VOICE_CAP, cfg.ui.poolSize));
  }

  playSfx(
    cueId: string,
    cooldownMs: number = DEFAULT_COOLDOWN_MS,
    pitchMult: number = 1.0,
    volumeOffsetDb: number = 0.0,
  ): CuePlayTelemetry {
    return this.play("SFX", cueId, this.cfg.sfx.cues[cueId], cooldownMs, pitchMult, volumeOffsetDb);
  }

  playUi(
    cueId: string,
    cooldownMs?: number,
    pitchMult: number = 1.0,
    volumeOffsetDb: number = 0.0,
  ): CuePlayTelemetry {
    const defaultCd =
      cueId === "button_click" ? 35 : cueId === "slider_tick" ? 60 : DEFAULT_COOLDOWN_MS;
    return this.play(
      "UI",
      cueId,
      this.cfg.ui.cues[cueId],
      cooldownMs ?? defaultCd,
      pitchMult,
      volumeOffsetDb,
    );
  }

  step(deltaSec: number): void {
    if (!Number.isFinite(deltaSec) || deltaSec <= 0) {
      return;
    }
    this.advanceClock(Math.max(0, deltaSec - this.wallAdvancedSec));
    this.wallAdvancedSec = 0;
    if (this.nowFn !== undefined) {
      this.lastNowSec = this.nowFn();
    }
  }

  private advanceFromWallClock(): void {
    if (this.nowFn === undefined) {
      return;
    }
    const cur = this.nowFn();
    if (this.lastNowSec !== null && cur > this.lastNowSec) {
      this.advanceClock(cur - this.lastNowSec);
      this.wallAdvancedSec += cur - this.lastNowSec;
    }
    this.lastNowSec = cur;
  }

  private advanceClock(deltaSec: number): void {
    this.clockSec += deltaSec;
    this.sfxVoices.step(deltaSec);
    this.uiVoices.step(deltaSec);
    for (const [k, until] of this.cooldownUntilSec) {
      if (this.clockSec >= until) {
        this.cooldownUntilSec.delete(k);
      }
    }
  }

  stopAll(): void {
    this.sfxVoices.stopAll();
    this.uiVoices.stopAll();
    this.cooldownUntilSec.clear();
    this.wallAdvancedSec = 0;
    if (this.nowFn !== undefined) {
      this.lastNowSec = this.nowFn();
    }
    this.onStopAll?.();
  }

  private play(
    bus: "SFX" | "UI",
    cueId: string,
    cue: SfxCueDef | undefined,
    cooldownMs: number,
    pitchMult: number,
    volumeOffsetDb: number,
  ): CuePlayTelemetry {
    this.advanceFromWallClock();
    const pool = bus === "SFX" ? this.sfxVoices : this.uiVoices;
    if (cue === undefined) {
      return {
        played: false,
        reason: "unknown_cue",
        bus,
        cueId,
        pitchScale: 1,
        gainDb: 0,
        activeVoices: pool.activeCount(),
        virtualVoice: true,
      };
    }
    const cdKey = `${bus}:${cueId}`;
    const until = this.cooldownUntilSec.get(cdKey);
    if (cooldownMs > 0 && until !== undefined && this.clockSec < until) {
      return {
        played: false,
        reason: "cooldown",
        bus,
        cueId,
        pitchScale: 1,
        gainDb: cue.volumeDb,
        activeVoices: pool.activeCount(),
        virtualVoice: true,
      };
    }
    if (cooldownMs > 0) {
      this.cooldownUntilSec.set(cdKey, this.clockSec + cooldownMs / 1000.0);
    }
    const jitter = (this.rng() * 2 - 1) * cue.pitchJitter;
    const pitchScale = clampNum(pitchMult * (1 + jitter), 0.25, 4.0);
    const gainDb = clampNum(cue.volumeDb + volumeOffsetDb, MIN_DB, 6.0);
    const buf = this.resolveBuffer(`${bus.toLowerCase()}/${cueId}`);
    const durationSec =
      buf !== null && buf.duration > 0
        ? Math.max(0.05, buf.duration / pitchScale)
        : DEFAULT_VIRTUAL_VOICE_SEC;
    const slot = pool.acquire(10, {
      remainingSec: durationSec,
      key: cdKey,
      role: bus.toLowerCase(),
      stem: cueId,
      pitchScale,
      gainDb,
      lowpassHz: 0,
    });
    if (slot >= 0 && buf !== null) {
      this.onVoicePlay?.({
        bus,
        stem: `${bus.toLowerCase()}/${cueId}`,
        pitchScale,
        gainDb,
        lowpassHz: 0,
        role: bus.toLowerCase(),
      });
    }
    return {
      played: slot >= 0,
      reason: slot >= 0 ? "ok" : "voice_cap",
      bus,
      cueId,
      pitchScale,
      gainDb,
      activeVoices: pool.activeCount(),
      virtualVoice: buf === null,
    };
  }

  private resolveBuffer(stem: string): SfxBufferLike | null {
    const cached = this.cache.get(stem);
    if (cached !== null) {
      return cached;
    }
    if (this.loader === undefined) {
      return null;
    }
    const loaded = this.loader(stem);
    if (loaded !== null) {
      this.cache.set(stem, loaded);
    }
    return loaded;
  }
}
