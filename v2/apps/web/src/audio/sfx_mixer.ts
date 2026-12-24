/**
 * Cooldown-gated `AudioCueRouter` (`8` SFX / `4` UI voices) and 4-layer
 * `CombatSfxMixer` (`6` voices, `cast`/`elem`/`impact`/`resonance`).
 *
 * Re-exports `AudioBufferLruCache` (`<= 48 MiB`), `VoicePool`, and buffer helpers.
 * Graceful virtual voices when audio files are missing on disk (zero errors).
 */

import {
  COMBAT_VOICE_CAP,
  MIN_DB,
  MIN_DUCK_DB,
  SFX_CACHE_MAX_BYTES,
  SFX_VOICE_CAP,
  UI_VOICE_CAP,
  clampNum,
  createPrivateRng,
  type ArtSfxLayer,
  type ArtSfxRecipe,
  type AudioConfig,
  type SfxCueDef,
  type SfxRecipes,
} from "./audio_types.js";
import type { AudioBusEngine } from "./audio_engine.js";
import {
  AudioBufferLruCache,
  VoicePool,
  audioBufferBytes,
  type SfxBufferLike,
  type VoiceSlot,
} from "./sfx_cache.js";

export {
  AudioBufferLruCache,
  VoicePool,
  audioBufferBytes,
  type SfxBufferLike,
  type VoiceSlot,
};

export type SfxBufferLoader = (stem: string) => SfxBufferLike | null;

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
const MIN_COOLDOWN_MS = 40;
const MAX_COOLDOWN_MS = 60;
const PITCH_JITTER_FRAC = 0.03;
const TIER3_DUCK_DB_NORMAL = -9.0;
const TIER3_DUCK_DB_FAST = -2.0;
const DEFAULT_TIER3_DUCK_MS = 1350;

/** Per-key cooldown-gated SFX (`8` voices) and UI (`4` voices) cue router. */
export class AudioCueRouter {
  private readonly cfg: AudioConfig;
  private readonly cache: AudioBufferLruCache;
  private readonly loader: SfxBufferLoader | undefined;
  private readonly rng: () => number;
  readonly sfxVoices: VoicePool;
  readonly uiVoices: VoicePool;
  private readonly cooldownUntilSec = new Map<string, number>();
  private clockSec = 0;

  constructor(
    cfg: AudioConfig,
    options: {
      readonly cache?: AudioBufferLruCache;
      readonly loader?: SfxBufferLoader;
      readonly rng?: () => number;
    } = {},
  ) {
    this.cfg = cfg;
    this.cache = options.cache ?? new AudioBufferLruCache(SFX_CACHE_MAX_BYTES);
    this.loader = options.loader;
    this.rng = options.rng ?? createPrivateRng(0x51a9c3d1);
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
  }

  private play(
    bus: "SFX" | "UI",
    cueId: string,
    cue: SfxCueDef | undefined,
    cooldownMs: number,
    pitchMult: number,
    volumeOffsetDb: number,
  ): CuePlayTelemetry {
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

interface PendingCombatLayer {
  remainingSec: number;
  artId: string;
  role: string;
  stem: string;
  pitchScale: number;
  gainDb: number;
  lowpassHz: number;
  priority: number;
}

export interface CombatPlayTelemetry {
  readonly played: boolean;
  readonly tier: number;
  readonly layersScheduled: number;
  readonly activeVoices: number;
  readonly duckDb: number;
  readonly reason: "ok" | "scrubbing" | "muted" | "empty_id" | "cooldown";
  readonly virtualVoice: boolean;
  readonly pitchScales: readonly number[];
  readonly scheduledDelaysMs: readonly number[];
}

function layerPriority(tier: number, role: string): number {
  const bonuses: Readonly<Record<string, number>> = {
    hero: 9, shatter: 8, impact: 6, companion: 6,
    resonance: 4, elem: 3, raise: 3, absorb: 3, cast: 1,
  };
  return Math.floor(clampNum(tier, 0, 3)) * 10 + (bonuses[role] ?? 2);
}

function buildFallbackRecipe(artId: string, tier: number, element: string): ArtSfxRecipe {
  const el = element.trim().toLowerCase() || "phys";
  return {
    tier: Math.floor(clampNum(tier, 0, 3)),
    group: "fallback",
    element: el,
    heroClip: "",
    heroGainDb: 0,
    musicDuckDb: tier >= 3 ? TIER3_DUCK_DB_NORMAL : 0,
    musicDuckMs: tier >= 3 ? DEFAULT_TIER3_DUCK_MS : 0,
    layers: [
      { role: "cast", stem: "combat/cast/qi_channel", delayMs: 0, pitchScale: 1, gainDb: -2, lowpassHz: 15000 },
      { role: "elem", stem: `combat/elem/${el}_generic`, delayMs: 60, pitchScale: 1, gainDb: -2, lowpassHz: 16000 },
      { role: "impact", stem: `combat/impact/${el}_hit`, delayMs: 160, pitchScale: 1, gainDb: 0, lowpassHz: 16500 },
      { role: "resonance", stem: `combat/resonance/${artId || "jade_chime"}`, delayMs: 210, pitchScale: 1, gainDb: -3, lowpassHz: 12000 },
    ],
  };
}

export interface CombatSfxMixerOptions {
  readonly recipes: SfxRecipes;
  readonly engine?: AudioBusEngine;
  readonly cache?: AudioBufferLruCache;
  readonly loader?: SfxBufferLoader;
  readonly rng?: () => number;
  readonly cooldownMs?: number;
}

/**
 * 4-layer combat SFX mixer (`cast`, `elem`, `impact`, `resonance`) with
 * `40–60 ms` cooldown, `±3%` pitch jitter, `6`-voice cap, `1×`/`2×`/`4×`
 * offset compression, scrub-safe silence, Tier-3 `-9 dB` / `-2 dB @ 4×`
 * music ducking, and graceful virtual voices on missing files.
 */
export class CombatSfxMixer {
  private readonly recipes: SfxRecipes;
  private readonly engine: AudioBusEngine | undefined;
  private readonly cache: AudioBufferLruCache;
  private readonly loader: SfxBufferLoader | undefined;
  private readonly rng: () => number;
  readonly voices = new VoicePool(COMBAT_VOICE_CAP);

  private pendingLayers: PendingCombatLayer[] = [];
  private readonly cooldownUntilSec = new Map<string, number>();
  private cooldownMs: number;
  private speedMult = 1.0;
  private scrubbing = false;
  private muted = false;
  private clockSec = 0;
  private lastDuckDb = 0;
  private localDuckRemainingSec = 0;

  constructor(options: CombatSfxMixerOptions) {
    this.recipes = options.recipes;
    this.engine = options.engine;
    this.cache = options.cache ?? new AudioBufferLruCache(SFX_CACHE_MAX_BYTES);
    this.loader = options.loader;
    this.rng = options.rng ?? createPrivateRng(0x2c1b3c6d);
    this.cooldownMs = Math.floor(
      clampNum(options.cooldownMs ?? DEFAULT_COOLDOWN_MS, MIN_COOLDOWN_MS, MAX_COOLDOWN_MS),
    );
  }

  setCooldownMs(ms: number): void { this.cooldownMs = Math.floor(clampNum(ms, MIN_COOLDOWN_MS, MAX_COOLDOWN_MS)); }
  getCooldownMs(): number { return this.cooldownMs; }
  setSpeed(speedMult: number): void { this.speedMult = Number.isFinite(speedMult) && speedMult > 0 ? clampNum(speedMult, 0.25, 8.0) : 1.0; }
  getSpeed(): number { return this.speedMult; }
  setScrubbing(scrubbing: boolean): void { this.scrubbing = scrubbing; if (scrubbing) { this.stopAll(); } }
  isScrubbing(): boolean { return this.scrubbing; }
  setMuted(muted: boolean): void { this.muted = muted; if (muted) { this.stopAll(); } }
  isMuted(): boolean { return this.muted; }
  getLastDuckDb(): number { return this.lastDuckDb; }
  pendingLayerCount(): number { return this.pendingLayers.length; }

  recipeFor(artId: string): ArtSfxRecipe | null {
    const clean = artId.trim();
    if (clean.length === 0) {
      return null;
    }
    return (
      this.recipes.arts[clean] ??
      this.recipes.talismans[clean] ??
      this.recipes.special[clean] ??
      null
    );
  }

  /** Schedules all 4 layers (`cast`, `elem`, `impact`, `resonance`) of an art or fallback. */
  playArt(
    artId: string,
    meta: { readonly tier?: number; readonly element?: string } = {},
  ): CombatPlayTelemetry {
    if (this.scrubbing) {
      return this.emptyTelemetry("scrubbing", meta.tier ?? 0);
    }
    if (this.muted) {
      return this.emptyTelemetry("muted", meta.tier ?? 0);
    }
    const clean = artId.trim();
    if (clean.length === 0) {
      return this.emptyTelemetry("empty_id", 0);
    }
    const triggerKey = `art:${clean}`;
    const recipe =
      this.recipeFor(clean) ??
      buildFallbackRecipe(clean, meta.tier ?? 0, meta.element ?? "phys");
    const tier = Math.floor(clampNum(recipe.tier, 0, 3));
    const until = this.cooldownUntilSec.get(triggerKey);
    if (until !== undefined && this.clockSec < until) {
      return this.emptyTelemetry("cooldown", tier);
    }
    this.cooldownUntilSec.set(triggerKey, this.clockSec + this.cooldownMs / 1000.0);

    const layers: readonly ArtSfxLayer[] =
      recipe.layers.length > 0
        ? recipe.layers
        : buildFallbackRecipe(clean, tier, recipe.element).layers;

    const duckDb = this.computeDuckDb(tier, recipe);
    const duckSec = this.computeDuckSec(tier, recipe);
    if (duckDb < 0 && duckSec > 0) {
      this.applyMusicDuck(duckDb, duckSec);
    }

    const pitchScales: number[] = [];
    const scheduledDelaysMs: number[] = [];
    let anyVirtual = false;

    for (const layer of layers) {
      if (layer.stem.length === 0) {
        continue;
      }
      const delaySec = layer.delayMs / 1000.0 / this.speedMult;
      const pitchScale = this.applyPitchJitter(clampNum(layer.pitchScale, 0.25, 4.0));
      const gainDb = clampNum(layer.gainDb, MIN_DB, 6.0);
      pitchScales.push(pitchScale);
      scheduledDelaysMs.push(Math.round(delaySec * 1000));
      const entry: PendingCombatLayer = {
        remainingSec: delaySec,
        artId: clean,
        role: layer.role,
        stem: layer.stem,
        pitchScale,
        gainDb,
        lowpassHz: layer.lowpassHz,
        priority: layerPriority(tier, layer.role),
      };
      if (delaySec <= 0) {
        if (this.fireLayer(entry)) {
          anyVirtual = true;
        }
      } else {
        this.pendingLayers.push(entry);
        anyVirtual = true;
      }
    }

    return {
      played: true,
      tier,
      layersScheduled: pitchScales.length,
      activeVoices: this.voices.activeCount(),
      duckDb,
      reason: "ok",
      virtualVoice: anyVirtual,
      pitchScales,
      scheduledDelaysMs,
    };
  }

  /** Deterministically advances delayed layers, voices, cooldowns, and music ducking. */
  step(deltaSec: number): void {
    if (!Number.isFinite(deltaSec) || deltaSec <= 0) {
      return;
    }
    this.clockSec += deltaSec;
    this.voices.step(deltaSec);

    if (this.pendingLayers.length > 0) {
      const due: PendingCombatLayer[] = [];
      const kept: PendingCombatLayer[] = [];
      for (const item of this.pendingLayers) {
        item.remainingSec -= deltaSec;
        if (item.remainingSec <= 1e-6) {
          due.push(item);
        } else {
          kept.push(item);
        }
      }
      this.pendingLayers = kept;
      for (const item of due) {
        this.fireLayer(item);
      }
    }

    for (const [k, until] of this.cooldownUntilSec) {
      if (this.clockSec >= until) {
        this.cooldownUntilSec.delete(k);
      }
    }

    if (this.engine !== undefined) {
      this.engine.stepDuck(deltaSec);
      const cur = this.engine.currentMusicDuckDb();
      this.lastDuckDb = cur < -0.0001 ? cur : 0;
    } else if (this.localDuckRemainingSec > 0) {
      this.localDuckRemainingSec = Math.max(0, this.localDuckRemainingSec - deltaSec);
      if (this.localDuckRemainingSec <= 0) {
        this.lastDuckDb = 0;
      }
    }
  }

  /** Scrub-safety contract: stops voices, clears queues/cooldowns, restores music duck (`<= 30 ms`). */
  stopAll(): void {
    this.voices.stopAll();
    this.pendingLayers = [];
    this.cooldownUntilSec.clear();
    this.lastDuckDb = 0;
    this.localDuckRemainingSec = 0;
    this.engine?.restoreMusicDuck(0.015);
  }

  private fireLayer(entry: PendingCombatLayer): boolean {
    let buf = this.cache.get(entry.stem);
    if (buf === null && this.loader !== undefined) {
      const loaded = this.loader(entry.stem);
      if (loaded !== null) {
        this.cache.set(entry.stem, loaded);
        buf = loaded;
      }
    }
    const durationSec =
      buf !== null && buf.duration > 0
        ? Math.max(0.05, buf.duration / entry.pitchScale)
        : DEFAULT_VIRTUAL_VOICE_SEC;
    this.voices.acquire(entry.priority, {
      remainingSec: durationSec,
      key: `art:${entry.artId}`,
      role: entry.role,
      stem: entry.stem,
      pitchScale: entry.pitchScale,
      gainDb: entry.gainDb,
      lowpassHz: entry.lowpassHz,
    });
    return buf === null;
  }

  private computeDuckDb(tier: number, recipe: ArtSfxRecipe): number {
    let raw =
      tier >= 3
        ? recipe.musicDuckDb < 0
          ? Math.min(recipe.musicDuckDb, TIER3_DUCK_DB_NORMAL)
          : TIER3_DUCK_DB_NORMAL
        : recipe.musicDuckDb;
    if (raw >= 0) {
      return 0;
    }
    raw = clampNum(raw, MIN_DUCK_DB, 0);
    return this.speedMult >= 3.5 ? Math.max(raw, TIER3_DUCK_DB_FAST) : raw;
  }

  private computeDuckSec(tier: number, recipe: ArtSfxRecipe): number {
    let rawMs = recipe.musicDuckMs > 0 ? recipe.musicDuckMs : DEFAULT_TIER3_DUCK_MS;
    if (tier >= 3) {
      rawMs = Math.max(rawMs, DEFAULT_TIER3_DUCK_MS);
    }
    return Math.max(0.12, rawMs / 1000.0 / this.speedMult);
  }

  private applyMusicDuck(duckDb: number, duckSec: number): void {
    this.lastDuckDb = duckDb;
    this.localDuckRemainingSec = Math.max(this.localDuckRemainingSec, duckSec);
    if (this.engine !== undefined) {
      this.engine.duckMusic(duckDb, duckSec);
      this.lastDuckDb = this.engine.currentMusicDuckDb();
    }
  }

  private applyPitchJitter(basePitch: number): number {
    const jitter = (this.rng() * 2 - 1) * PITCH_JITTER_FRAC;
    return clampNum(basePitch * (1 + jitter), 0.25, 4.0);
  }

  private emptyTelemetry(
    reason: CombatPlayTelemetry["reason"],
    tier: number,
  ): CombatPlayTelemetry {
    return {
      played: false,
      tier,
      layersScheduled: 0,
      activeVoices: this.voices.activeCount(),
      duckDb: 0,
      reason,
      virtualVoice: true,
      pitchScales: [],
      scheduledDelaysMs: [],
    };
  }
}
