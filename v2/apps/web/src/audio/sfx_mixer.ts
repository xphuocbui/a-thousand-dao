/**
 * 4-layer `CombatSfxMixer` (`6` voices, `cast`/`elem`/`impact`/`resonance`) with
 * ward, cinema, companion, mechanic, tribulation, and Phù Bảo cue dispatch.
 *
 * Re-exports `AudioCueRouter`, `AudioBufferLruCache` (`<= 6 MiB`), `VoicePool`,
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
  normalizeAudioElement,
  resolveCompanionKey,
  resolveMechanicCueSpec,
  resolveTribulationBossSpec,
  resolveTribulationTransitionSpec,
  resolveWardEventSpec,
  type CinemaCueName,
  type CombatArtAudioMeta,
  type StemCueSpec,
  type WardEventKind,
} from "./combat_cues.js";
import { DelayedCueQueue } from "./delayed_cues.js";
import { buildTribulationBossStrikeRecipe } from "./sfx_tribulation.js";
import {
  DEFAULT_TIER3_DUCK_MS,
  TIER3_DUCK_DB_NORMAL,
  buildFallbackCombatRecipe,
} from "./sfx_fallback.js";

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
const TIER3_DUCK_DB_FAST = -2.0;
/** A sound still loading may start this late (fight time); after that it would no longer match the picture. */
const MAX_LATE_START_SEC = 0.5;
const BELL_SWELL_ELEMENTS = new Set(["metal", "earth", "thunder", "light", "phys"]);

function layerPriority(tier: number, role: string): number {
  const bonuses: Readonly<Record<string, number>> = {
    hero: 9, shatter: 8, impact: 6, companion: 6,
    resonance: 4, elem: 3, raise: 3, absorb: 3, cast: 1,
  };
  return Math.floor(clampNum(tier, 0, 3)) * 10 + (bonuses[role] ?? 2);
}

export interface CombatSfxMixerOptions {
  readonly recipes: SfxRecipes;
  readonly engine?: AudioBusEngine;
  readonly cache?: AudioBufferLruCache;
  readonly loader?: SfxBufferLoader;
  readonly onVoicePlay?: (ev: VoicePlayEvent) => number | null | void;
  readonly onVoiceStop?: (handle: number) => void;
  readonly onStopAll?: () => void;
  /** Stops hit/crit cues, which play through the shared cue router rather than this mixer's voices. */
  readonly onStopAllCues?: () => void;
  readonly rng?: () => number;
  readonly cooldownMs?: number;
  /** Set to `false` when another clock already steps the shared engine's music duck. */
  readonly stepsEngineDuck?: boolean;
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
  private readonly onVoicePlay: ((ev: VoicePlayEvent) => number | null | void) | undefined;
  private readonly onVoiceStop: ((handle: number) => void) | undefined;
  private readonly onStopAll: (() => void) | undefined;
  private readonly onStopAllCues: (() => void) | undefined;
  private readonly delayedCues = new DelayedCueQueue();
  private readonly rng: () => number;
  private readonly stepsEngineDuck: boolean;
  readonly voices: VoicePool;

  private pendingLayers: PendingCombatLayer[] = [];
  private readonly cooldownUntilSec = new Map<string, number>();
  private cooldownMs: number;
  private speedMult = 1.0;
  private scrubbing = false;
  private muted = false;
  private clockSec = 0;
  /** Bumped by `stopAll()` so sounds still loading at that moment never start. */
  private playEpoch = 0;
  private lastDuckDb = 0;
  private localDuckRemainingSec = 0;

  constructor(options: CombatSfxMixerOptions) {
    this.recipes = options.recipes;
    this.engine = options.engine;
    this.cache = options.cache ?? new AudioBufferLruCache(SFX_CACHE_MAX_BYTES);
    this.loader = options.loader;
    this.onVoicePlay = options.onVoicePlay;
    this.onVoiceStop = options.onVoiceStop;
    this.onStopAll = options.onStopAll;
    this.onStopAllCues = options.onStopAllCues;
    this.voices = new VoicePool(COMBAT_VOICE_CAP, (handle) => this.onVoiceStop?.(handle));
    this.rng = options.rng ?? createPrivateRng(0x2c1b3c6d);
    this.stepsEngineDuck = options.stepsEngineDuck ?? true;
    this.cooldownMs = Math.floor(
      clampNum(options.cooldownMs ?? DEFAULT_COOLDOWN_MS, MIN_COOLDOWN_MS, MAX_COOLDOWN_MS),
    );
  }

  setCooldownMs(ms: number): void { this.cooldownMs = Math.floor(clampNum(ms, MIN_COOLDOWN_MS, MAX_COOLDOWN_MS)); }
  getCooldownMs(): number { return this.cooldownMs; }
  setSpeed(speedMult: number): void { this.speedMult = Number.isFinite(speedMult) && speedMult > 0 ? clampNum(speedMult, 0.25, 8.0) : 1.0; }
  getSpeed(): number { return this.speedMult; }
  setScrubbing(scrubbing: boolean): void { this.scrubbing = scrubbing; if (scrubbing) { this.stopAllCues(); } }
  isScrubbing(): boolean { return this.scrubbing; }
  setMuted(muted: boolean): void { this.muted = muted; if (muted) { this.stopAll(); } }
  isMuted(): boolean { return this.muted; }
  getLastDuckDb(): number { return this.lastDuckDb; }
  pendingLayerCount(): number { return this.pendingLayers.length; }
  pendingCueCount(): number { return this.delayedCues.count(); }

  /** Holds `fire` until the fight clock reaches `dueMs` (see `advanceDelayedCues`). */
  scheduleCue(dueMs: number, fire: () => void): void { if (!this.scrubbing) this.delayedCues.schedule(dueMs, fire); }

  /** Moves the fight clock to `tMs`. Call only while playback runs: `step()` is wall time and never fires these. */
  advanceDelayedCues(tMs: number): void { this.delayedCues.advanceTo(tMs); }

  /** Resolves an SFX recipe across arts, `tal:`, Phù Bảo metadata chain, talismans, and special (RC507-P1-05). */
  recipeFor(artId: string, meta?: CombatArtAudioMeta): ArtSfxRecipe | null {
    const clean = artId.trim();
    const hitKind = (meta?.hitKind ?? "").trim().toLowerCase();
    const isPb =
      hitKind === "phu_bao" ||
      clean === "phu_bao" ||
      clean.startsWith("phu_bao_") ||
      clean.startsWith("pb:");
    if (clean.length === 0 && !isPb) return null;
    if (clean.length > 0 && this.recipes.arts[clean] !== undefined) {
      return this.recipes.arts[clean] ?? null;
    }
    if (clean.startsWith("tal:")) {
      const tpl = clean.split(":")[1]?.trim() ?? "";
      if (tpl.length > 0 && this.recipes.talismans[tpl] !== undefined) {
        return this.recipes.talismans[tpl] ?? null;
      }
    }
    if (isPb) {
      const sealed = (meta?.sealedArtId ?? "").trim();
      if (sealed.length > 0 && this.recipes.arts[sealed] !== undefined) {
        return this.recipes.arts[sealed] ?? null;
      }
      if (clean.startsWith("phu_bao_") && this.recipes.talismans[clean] !== undefined) {
        return this.recipes.talismans[clean] ?? null;
      }
      const rawElem = (meta?.element ?? "").trim();
      if (rawElem.length > 0) {
        const elKey = `phu_bao_${normalizeAudioElement(rawElem)}`;
        if (this.recipes.talismans[elKey] !== undefined) {
          return this.recipes.talismans[elKey] ?? null;
        }
      }
      const pbTier = meta?.tier ?? 0;
      if (pbTier > 0) {
        const tierKey = `phu_bao_t${Math.floor(pbTier)}`;
        if (this.recipes.talismans[tierKey] !== undefined) {
          return this.recipes.talismans[tierKey] ?? null;
        }
      }
      if (this.recipes.talismans["phu_bao"] !== undefined) {
        return this.recipes.talismans["phu_bao"] ?? null;
      }
    }
    if (clean.length === 0) return null;
    return this.recipes.talismans[clean] ?? this.recipes.special[clean] ?? null;
  }

  /** Schedules all layers (`cast`, `elem`, `impact`, `resonance`) or cached Tier-2/3 hero clip. */
  playArt(artId: string, meta: CombatArtAudioMeta = {}): CombatPlayTelemetry {
    if (this.scrubbing) return this.emptyTelemetry("scrubbing", meta.tier ?? 0);
    if (this.muted) return this.emptyTelemetry("muted", meta.tier ?? 0);
    const clean = artId.trim();
    if (clean.length === 0) return this.emptyTelemetry("empty_id", 0);

    const triggerKey = `art:${clean}`;
    const recipe =
      this.recipeFor(clean, meta) ?? buildFallbackCombatRecipe(clean, meta.tier ?? 0, meta.element ?? "phys");
    const tier = Math.floor(clampNum(recipe.tier, 0, 3));
    const until = this.cooldownUntilSec.get(triggerKey);
    if (until !== undefined && this.clockSec < until) return this.emptyTelemetry("cooldown", tier);
    this.cooldownUntilSec.set(triggerKey, this.clockSec + this.cooldownMs / 1000.0);

    const wantsHero = tier >= 2 && recipe.heroClip.length > 0 && this.loader !== undefined;
    const useHero = wantsHero && this.cache.get(recipe.heroClip) !== null;
    // The layers cover this cast; the hero clip is fetched now so the next cast can use it.
    if (wantsHero && !useHero) this.loader?.(recipe.heroClip);
    const baseLayers: readonly ArtSfxLayer[] = useHero
      ? [{ role: "hero", stem: recipe.heroClip, delayMs: 0, pitchScale: 1, gainDb: recipe.heroGainDb, lowpassHz: 0 }]
      : recipe.layers.length > 0
        ? recipe.layers
        : buildFallbackCombatRecipe(clean, tier, recipe.element).layers;
    let swellStem = "";
    if (tier >= 3 && this.loader !== undefined) {
      const elSlug = normalizeAudioElement(recipe.element || meta.element || "");
      const primary = BELL_SWELL_ELEMENTS.has(elSlug) ? "combat/cast/bell_charge" : "combat/cast/qi_channel";
      const alt = primary === "combat/cast/bell_charge" ? "combat/cast/qi_channel" : "combat/cast/bell_charge";
      if (this.cache.get(primary) !== null) swellStem = primary;
      else if (this.cache.get(alt) !== null) swellStem = alt;
      else this.loader(primary);
    }
    const layers: readonly ArtSfxLayer[] = swellStem.length > 0
      ? [...baseLayers, { role: "resonance", stem: swellStem, delayMs: 0, pitchScale: 0.72, gainDb: -6.5, lowpassHz: 0 }]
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
    const bossRecipe = buildTribulationBossStrikeRecipe(bossId, this.recipes);
    if (bossRecipe !== null) {
      return this.playExplicitRecipe("tribulation_strike", bossRecipe);
    }
    return this.playArt("tribulation_strike", { tier: 3, element: "thunder" });
  }

  private playExplicitRecipe(
    cleanId: string,
    recipe: ArtSfxRecipe,
  ): CombatPlayTelemetry {
    if (this.scrubbing) return this.emptyTelemetry("scrubbing", recipe.tier);
    if (this.muted) return this.emptyTelemetry("muted", recipe.tier);
    const tier = Math.floor(clampNum(recipe.tier, 0, 3));
    const triggerKey = `art:${cleanId}`;
    const until = this.cooldownUntilSec.get(triggerKey);
    if (until !== undefined && this.clockSec < until) return this.emptyTelemetry("cooldown", tier);
    this.cooldownUntilSec.set(triggerKey, this.clockSec + this.cooldownMs / 1000.0);

    const rawDuck = recipe.musicDuckDb < 0 ? clampNum(recipe.musicDuckDb, MIN_DUCK_DB, 0) : 0;
    const duckDb = rawDuck < 0 && this.speedMult >= 3.5 ? Math.max(rawDuck, TIER3_DUCK_DB_FAST) : rawDuck;
    const duckSec = Math.max(0.12, (recipe.musicDuckMs > 0 ? recipe.musicDuckMs : DEFAULT_TIER3_DUCK_MS) / 1000.0 / this.speedMult);
    if (duckDb < 0 && duckSec > 0) this.applyMusicDuck(duckDb, duckSec);

    const layers: readonly ArtSfxLayer[] = recipe.layers;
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
        remainingSec: delaySec, artId: cleanId, role: layer.role, stem: layer.stem,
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
      if (this.stepsEngineDuck) this.engine.stepDuck(deltaSec);
      const cur = this.engine.currentMusicDuckDb();
      this.lastDuckDb = cur < -0.0001 ? cur : 0;
    } else if (this.localDuckRemainingSec > 0) {
      this.localDuckRemainingSec = Math.max(0, this.localDuckRemainingSec - deltaSec);
      if (this.localDuckRemainingSec <= 0) this.lastDuckDb = 0;
    }
  }

  /** Seek/exit: `stopAll()` plus cues still waiting for their impact beat and hit/crit cues already ringing. */
  stopAllCues(): void {
    this.delayedCues.clear();
    this.stopAll();
    this.onStopAllCues?.();
  }

  /**
   * Silences voices, layers, cooldowns and the music duck (`<= 30 ms`). Cues waiting for an impact beat stay
   * queued, because a paused fight still shows that impact when it resumes; use `stopAllCues()` to drop them.
   */
  stopAll(): void {
    this.playEpoch += 1;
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
    const play = (slotIdx: number, expectedSeq: number): void => {
      const handle = this.onVoicePlay?.({
        bus: "SFX", stem: entry.stem, pitchScale: entry.pitchScale,
        gainDb: entry.gainDb, lowpassHz: entry.lowpassHz, role: entry.role,
      });
      if (typeof handle === "number") {
        this.voices.setHandle(slotIdx, expectedSeq, handle);
      }
    };
    const cached = this.cache.get(entry.stem);
    const estDurationSec =
      cached !== null && cached.duration > 0
        ? Math.max(0.05, cached.duration / entry.pitchScale)
        : DEFAULT_VIRTUAL_VOICE_SEC;
    // Respect COMBAT_VOICE_CAP = 6: skip both immediate and async playback when rejected (RC07-P2-17).
    const slot = this.voices.acquire(entry.priority, {
      remainingSec: estDurationSec, key: `art:${entry.artId}`, role: entry.role,
      stem: entry.stem, pitchScale: entry.pitchScale, gainDb: entry.gainDb, lowpassHz: entry.lowpassHz,
    });
    if (slot < 0) return true;
    const heldSeq = this.voices.slotSeq(slot);
    let buf = cached;
    let playedFromCallback = false;
    if (buf === null && this.loader !== undefined) {
      const epoch = this.playEpoch;
      const dueSec = this.clockSec;
      const loaded = this.loader(entry.stem, (readyBuf?: SfxBufferLike) => {
        if (this.playEpoch !== epoch || this.clockSec - dueSec > MAX_LATE_START_SEC) return;
        const resolved = readyBuf ?? this.cache.get(entry.stem);
        if (resolved !== null && this.cache.get(entry.stem) === null) {
          this.cache.set(entry.stem, resolved);
        }
        const durSec =
          resolved !== null && resolved.duration > 0
            ? Math.max(0.05, resolved.duration / entry.pitchScale)
            : DEFAULT_VIRTUAL_VOICE_SEC;
        // Re-verify COMBAT_VOICE_CAP = 6 on late async arrival (RC507-P2-10).
        let activeSlot = slot;
        let activeSeq = heldSeq;
        if (!this.voices.refreshIfOwned(slot, heldSeq, durSec)) {
          const lateSlot = this.voices.acquire(entry.priority, {
            remainingSec: durSec, key: `art:${entry.artId}`, role: entry.role,
            stem: entry.stem, pitchScale: entry.pitchScale, gainDb: entry.gainDb, lowpassHz: entry.lowpassHz,
          });
          if (lateSlot < 0) return;
          activeSlot = lateSlot;
          activeSeq = this.voices.slotSeq(lateSlot);
        }
        playedFromCallback = true;
        play(activeSlot, activeSeq);
      });
      if (loaded !== null) {
        this.cache.set(entry.stem, loaded);
        buf = loaded;
        if (!playedFromCallback && loaded.duration > 0) {
          this.voices.refreshIfOwned(slot, heldSeq, Math.max(0.05, loaded.duration / entry.pitchScale));
        }
      }
    }
    if (buf !== null && !playedFromCallback) play(slot, heldSeq);
    return buf === null && !playedFromCallback;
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
