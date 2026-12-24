/**
 * 4-layer `CombatSfxMixer` (`6` voices, `cast`/`elem`/`impact`/`resonance`) with
 * ward, cinema, companion, mechanic, tribulation, and Phù Bảo cue dispatch.
 *
 * Re-exports `AudioCueRouter`, `AudioBufferLruCache` (`<= 48 MiB`), `VoicePool`,
 * and buffer helpers. Graceful virtual voices when audio files are absent.
 */

import {
  COMBAT_VOICE_CAP,
  MIN_DB,
  MIN_DUCK_DB,
  SFX_CACHE_MAX_BYTES,
  clampNum,
  createPrivateRng,
  type ArtSfxLayer,
  type ArtSfxRecipe,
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
import {
  AudioCueRouter,
  type CuePlayTelemetry,
  type SfxBufferLoader,
  type VoicePlayEvent,
} from "./cue_router.js";
import {
  CINEMA_CUE_SPECS,
  resolveCompanionKey,
  resolveMechanicCueSpec,
  resolveTribulationBossSpec,
  resolveTribulationTransitionSpec,
  resolveWardEventSpec,
  type CinemaCueName,
  type StemCueSpec,
  type WardEventKind,
} from "./combat_cues.js";

export {
  AudioBufferLruCache,
  AudioCueRouter,
  VoicePool,
  audioBufferBytes,
  type CuePlayTelemetry,
  type SfxBufferLike,
  type SfxBufferLoader,
  type VoicePlayEvent,
  type VoiceSlot,
};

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

const DEFAULT_VIRTUAL_VOICE_SEC = 0.25;
const DEFAULT_COOLDOWN_MS = 50;
const MIN_COOLDOWN_MS = 40;
const MAX_COOLDOWN_MS = 60;
const PITCH_JITTER_FRAC = 0.03;
const TIER3_DUCK_DB_NORMAL = -9.0;
const TIER3_DUCK_DB_FAST = -2.0;
const DEFAULT_TIER3_DUCK_MS = 1350;

function layerPriority(tier: number, role: string): number {
  const bonuses: Readonly<Record<string, number>> = {
    hero: 9, shatter: 8, impact: 6, companion: 6,
    resonance: 4, elem: 3, raise: 3, absorb: 3, cast: 1,
  };
  return Math.floor(clampNum(tier, 0, 3)) * 10 + (bonuses[role] ?? 2);
}

const ELEM_STEM_MAP: Readonly<Record<string, string>> = {
  fire: "fire_whoosh",
  hoa: "fire_whoosh",
  water: "water_surge",
  thuy: "water_surge",
  ice: "ice_chime",
  bang: "ice_chime",
  earth: "earth_rumble",
  tho: "earth_rumble",
  metal: "metal_ring",
  kim: "metal_ring",
  wood: "wood_bloom",
  moc: "wood_bloom",
  wind: "wind_gust",
  phong: "wind_gust",
  lightning: "lightning_crackle",
  thunder: "lightning_crackle",
  loi: "lightning_crackle",
  chaos: "chaos_warp",
  soul: "soul_wail",
  phys: "phys_whoosh",
};

const IMPACT_STEM_MAP: Readonly<Record<string, string>> = {
  fire: "fire_burst",
  hoa: "fire_burst",
  water: "water_splash",
  thuy: "water_splash",
  ice: "ice_shatter",
  bang: "ice_shatter",
  earth: "stone_crush",
  tho: "stone_crush",
  metal: "heavy_cleave",
  kim: "heavy_cleave",
  wood: "palm_thud",
  moc: "palm_thud",
  wind: "slash_cut",
  phong: "slash_cut",
  lightning: "lightning_crack",
  thunder: "lightning_crack",
  loi: "lightning_crack",
  soul: "soul_rend",
  phys: "palm_thud",
};

const RESONANCE_STEM_MAP: Readonly<Record<string, string>> = {
  fire: "phoenix_cry",
  hoa: "phoenix_cry",
  water: "frost_echo",
  thuy: "frost_echo",
  ice: "frost_echo",
  bang: "frost_echo",
  earth: "earth_tremor",
  tho: "earth_tremor",
  metal: "sword_hum",
  kim: "sword_hum",
  wind: "wind_howl",
  phong: "wind_howl",
  lightning: "thunder_roll",
  thunder: "thunder_roll",
  loi: "thunder_roll",
  chaos: "void_drone",
  void: "void_drone",
};

function buildFallbackRecipe(_artId: string, tier: number, element: string): ArtSfxRecipe {
  const el = element.trim().toLowerCase() || "phys";
  const elemStem = ELEM_STEM_MAP[el] ?? "phys_whoosh";
  const impactStem = IMPACT_STEM_MAP[el] ?? "palm_thud";
  const resStem = RESONANCE_STEM_MAP[el] ?? "jade_chime";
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
      { role: "elem", stem: `combat/elem/${elemStem}`, delayMs: 60, pitchScale: 1, gainDb: -2, lowpassHz: 16000 },
      { role: "impact", stem: `combat/impact/${impactStem}`, delayMs: 160, pitchScale: 1, gainDb: 0, lowpassHz: 16500 },
      { role: "resonance", stem: `combat/resonance/${resStem}`, delayMs: 210, pitchScale: 1, gainDb: -3, lowpassHz: 12000 },
    ],
  };
}

export interface CombatSfxMixerOptions {
  readonly recipes: SfxRecipes;
  readonly engine?: AudioBusEngine;
  readonly cache?: AudioBufferLruCache;
  readonly loader?: SfxBufferLoader;
  readonly onVoicePlay?: (ev: VoicePlayEvent) => void;
  readonly onStopAll?: () => void;
  readonly rng?: () => number;
  readonly cooldownMs?: number;
}

/**
 * 4-layer combat SFX mixer (`cast`, `elem`, `impact`, `resonance`) with
 * `40–60 ms` cooldown, `±3%` pitch jitter, `6`-voice cap, `1×`/`2×`/`4×`
 * offset compression, scrub-safe silence, Tier-3 `-9 dB` / `-2 dB @ 4×`
 * music ducking, hero-clip switching, and graceful virtual voices.
 */
export class CombatSfxMixer {
  private readonly recipes: SfxRecipes;
  private readonly engine: AudioBusEngine | undefined;
  private readonly cache: AudioBufferLruCache;
  private readonly loader: SfxBufferLoader | undefined;
  private readonly onVoicePlay: ((ev: VoicePlayEvent) => void) | undefined;
  private readonly onStopAll: (() => void) | undefined;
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
    this.onVoicePlay = options.onVoicePlay;
    this.onStopAll = options.onStopAll;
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
    if (clean.length === 0) return null;
    return this.recipes.arts[clean] ?? this.recipes.talismans[clean] ?? this.recipes.special[clean] ?? null;
  }

  /** Schedules all layers (`cast`, `elem`, `impact`, `resonance`) or cached Tier-2/3 hero clip. */
  playArt(
    artId: string,
    meta: { readonly tier?: number; readonly element?: string } = {},
  ): CombatPlayTelemetry {
    if (this.scrubbing) return this.emptyTelemetry("scrubbing", meta.tier ?? 0);
    if (this.muted) return this.emptyTelemetry("muted", meta.tier ?? 0);
    const clean = artId.trim();
    if (clean.length === 0) return this.emptyTelemetry("empty_id", 0);

    const triggerKey = `art:${clean}`;
    const recipe =
      this.recipeFor(clean) ?? buildFallbackRecipe(clean, meta.tier ?? 0, meta.element ?? "phys");
    const tier = Math.floor(clampNum(recipe.tier, 0, 3));
    const until = this.cooldownUntilSec.get(triggerKey);
    if (until !== undefined && this.clockSec < until) return this.emptyTelemetry("cooldown", tier);
    this.cooldownUntilSec.set(triggerKey, this.clockSec + this.cooldownMs / 1000.0);

    const useHero =
      tier >= 2 &&
      recipe.heroClip.length > 0 &&
      this.loader !== undefined &&
      this.cache.get(recipe.heroClip) !== null;
    const baseLayers: readonly ArtSfxLayer[] = useHero
      ? [{ role: "hero", stem: recipe.heroClip, delayMs: 0, pitchScale: 1, gainDb: recipe.heroGainDb, lowpassHz: 0 }]
      : recipe.layers.length > 0
        ? recipe.layers
        : buildFallbackRecipe(clean, tier, recipe.element).layers;
    const layers: readonly ArtSfxLayer[] =
      tier >= 3 && this.loader !== undefined && this.cache.get("combat/cast/bell_charge") !== null
        ? [...baseLayers, { role: "resonance", stem: "combat/cast/bell_charge", delayMs: 0, pitchScale: 0.72, gainDb: -6.5, lowpassHz: 0 }]
        : baseLayers;

    const duckDb = this.computeDuckDb(tier, recipe);
    const duckSec = this.computeDuckSec(tier, recipe);
    if (duckDb < 0 && duckSec > 0) this.applyMusicDuck(duckDb, duckSec);

    const pitchScales: number[] = [];
    const scheduledDelaysMs: number[] = [];
    let anyVirtual = false;

    for (const layer of layers) {
      if (layer.stem.length === 0) continue;
      const delaySec = layer.delayMs / 1000.0 / this.speedMult;
      const pitchScale = this.applyPitchJitter(clampNum(layer.pitchScale, 0.25, 4.0));
      const gainDb = clampNum(layer.gainDb, MIN_DB, 6.0);
      pitchScales.push(pitchScale);
      scheduledDelaysMs.push(Math.round(delaySec * 1000));
      const entry: PendingCombatLayer = {
        remainingSec: delaySec, artId: clean, role: layer.role, stem: layer.stem,
        pitchScale, gainDb, lowpassHz: layer.lowpassHz, priority: layerPriority(tier, layer.role),
      };
      if (delaySec <= 0) {
        if (this.fireLayer(entry)) anyVirtual = true;
      } else {
        this.pendingLayers.push(entry);
        anyVirtual = true;
      }
    }

    return {
      played: true, tier, layersScheduled: pitchScales.length,
      activeVoices: this.voices.activeCount(), duckDb, reason: "ok",
      virtualVoice: anyVirtual, pitchScales, scheduledDelaysMs,
    };
  }

  playWardEvent(wardId: string, eventKind: WardEventKind): CombatPlayTelemetry {
    return this.playSpec(resolveWardEventSpec(wardId, eventKind, this.recipes));
  }

  playCinemaCue(cueName: CinemaCueName): CombatPlayTelemetry {
    return this.playSpec(CINEMA_CUE_SPECS[cueName], false);
  }

  playCompanionStrike(companionId: string, isSwarm: boolean = false): CombatPlayTelemetry {
    const key = resolveCompanionKey(companionId, isSwarm, this.recipes);
    const def = this.recipes.companions[key];
    return this.playSpec({
      canonicalKey: `companion:${companionId || key}`,
      stem: def?.stem || `combat/companions/${key}`,
      role: "companion", pitchScale: def?.pitchScale ?? 1.0, gainDb: def?.gainDb ?? -1.5,
      tier: 1, duckDb: 0, duckSec: 0,
    });
  }

  playMechanicCue(kind: string): CombatPlayTelemetry {
    const spec = resolveMechanicCueSpec(kind);
    return spec === null ? this.emptyTelemetry("empty_id", 0) : this.playSpec(spec);
  }

  playTribulationBossCue(bossId: string): CombatPlayTelemetry {
    return this.playSpec(resolveTribulationBossSpec(bossId, this.recipes));
  }

  playTribulationTransition(cueId: string): CombatPlayTelemetry {
    return this.playSpec(resolveTribulationTransitionSpec(cueId), false);
  }

  playTribulationStrike(bossId: string = ""): CombatPlayTelemetry {
    const res = this.playArt("tribulation_strike", { tier: 3, element: "thunder" });
    if (bossId.trim().length > 0) this.playTribulationBossCue(bossId);
    return res;
  }

  playPbStart(artId: string = ""): CombatPlayTelemetry {
    return this.playArt(this.recipeFor("pb_start") !== null ? "pb_start" : (artId || "pb_start"), { tier: 2, element: "chaos" });
  }

  playPbInterrupt(artId: string = ""): CombatPlayTelemetry {
    return this.playArt(this.recipeFor("pb_interrupt") !== null ? "pb_interrupt" : (artId || "pb_interrupt"), { tier: 2, element: "metal" });
  }

  /** Deterministically advances delayed layers, voices, cooldowns, and music ducking. */
  step(deltaSec: number): void {
    if (!Number.isFinite(deltaSec) || deltaSec <= 0) return;
    this.clockSec += deltaSec;
    this.voices.step(deltaSec);
    if (this.pendingLayers.length > 0) {
      const due: PendingCombatLayer[] = [];
      const kept: PendingCombatLayer[] = [];
      for (const item of this.pendingLayers) {
        item.remainingSec -= deltaSec;
        if (item.remainingSec <= 1e-6) due.push(item);
        else kept.push(item);
      }
      this.pendingLayers = kept;
      for (const item of due) this.fireLayer(item);
    }
    for (const [k, until] of this.cooldownUntilSec) {
      if (this.clockSec >= until) this.cooldownUntilSec.delete(k);
    }
    if (this.engine !== undefined) {
      this.engine.stepDuck(deltaSec);
      const cur = this.engine.currentMusicDuckDb();
      this.lastDuckDb = cur < -0.0001 ? cur : 0;
    } else if (this.localDuckRemainingSec > 0) {
      this.localDuckRemainingSec = Math.max(0, this.localDuckRemainingSec - deltaSec);
      if (this.localDuckRemainingSec <= 0) this.lastDuckDb = 0;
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
    this.onStopAll?.();
  }

  private playSpec(spec: StemCueSpec, jitter: boolean = true): CombatPlayTelemetry {
    if (this.scrubbing) return this.emptyTelemetry("scrubbing", spec.tier);
    if (this.muted) return this.emptyTelemetry("muted", spec.tier);
    const until = this.cooldownUntilSec.get(spec.canonicalKey);
    if (until !== undefined && this.clockSec < until) return this.emptyTelemetry("cooldown", spec.tier);
    this.cooldownUntilSec.set(spec.canonicalKey, this.clockSec + this.cooldownMs / 1000.0);
    const duckDb =
      spec.duckDb < 0
        ? this.speedMult >= 3.5 ? Math.max(spec.duckDb, TIER3_DUCK_DB_FAST) : spec.duckDb
        : 0;
    if (duckDb < 0 && spec.duckSec > 0) {
      this.applyMusicDuck(duckDb, Math.max(0.12, spec.duckSec / this.speedMult));
    }
    const pitchScale = jitter
      ? this.applyPitchJitter(clampNum(spec.pitchScale, 0.25, 4.0))
      : clampNum(spec.pitchScale, 0.25, 4.0);
    const isVirtual = this.fireLayer({
      remainingSec: 0, artId: spec.canonicalKey, role: spec.role, stem: spec.stem,
      pitchScale, gainDb: clampNum(spec.gainDb, MIN_DB, 6.0), lowpassHz: 0,
      priority: layerPriority(spec.tier, spec.role),
    });
    return {
      played: true, tier: spec.tier, layersScheduled: 1, activeVoices: this.voices.activeCount(),
      duckDb, reason: "ok", virtualVoice: isVirtual, pitchScales: [pitchScale], scheduledDelaysMs: [0],
    };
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
      remainingSec: durationSec, key: `art:${entry.artId}`, role: entry.role,
      stem: entry.stem, pitchScale: entry.pitchScale, gainDb: entry.gainDb, lowpassHz: entry.lowpassHz,
    });
    if (buf !== null) {
      this.onVoicePlay?.({
        bus: "SFX", stem: entry.stem, pitchScale: entry.pitchScale,
        gainDb: entry.gainDb, lowpassHz: entry.lowpassHz, role: entry.role,
      });
    }
    return buf === null;
  }

  private computeDuckDb(tier: number, recipe: ArtSfxRecipe): number {
    let raw = tier >= 3
      ? recipe.musicDuckDb < 0 ? Math.min(recipe.musicDuckDb, TIER3_DUCK_DB_NORMAL) : TIER3_DUCK_DB_NORMAL
      : recipe.musicDuckDb;
    if (raw >= 0) return 0;
    raw = clampNum(raw, MIN_DUCK_DB, 0);
    return this.speedMult >= 3.5 ? Math.max(raw, TIER3_DUCK_DB_FAST) : raw;
  }

  private computeDuckSec(tier: number, recipe: ArtSfxRecipe): number {
    let rawMs = recipe.musicDuckMs > 0 ? recipe.musicDuckMs : DEFAULT_TIER3_DUCK_MS;
    if (tier >= 3) rawMs = Math.max(rawMs, DEFAULT_TIER3_DUCK_MS);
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
    return clampNum(basePitch * (1 + (this.rng() * 2 - 1) * PITCH_JITTER_FRAC), 0.25, 4.0);
  }

  private emptyTelemetry(reason: CombatPlayTelemetry["reason"], tier: number): CombatPlayTelemetry {
    return {
      played: false, tier, layersScheduled: 0, activeVoices: this.voices.activeCount(),
      duckDb: 0, reason, virtualVoice: true, pitchScales: [], scheduledDelaysMs: [],
    };
  }
}
