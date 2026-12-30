/**
 * Global Web Audio runtime singleton owning the 5-bus `AudioBusEngine`,
 * `AudioBufferLruCache`, `AsyncSfxLoader`, `AudioCueRouter`, `MusicDirector` (9 pools),
 * `AmbienceDirector` (5 pools, 12 verified `.ogg` tracks), and first-gesture unlock.
 *
 * Pure zero-React module: safely no-ops in headless Node/Playwright without throwing.
 */

import {
  DEFAULT_AUDIO_ASSET_PREFIX,
  SFX_CACHE_MAX_BYTES,
  SFX_VOICE_CAP,
  UI_VOICE_CAP,
  type AudioConfig,
  type BusName,
  type SfxRecipes,
} from "./audio_types.js";
import {
  FALLBACK_AUDIO_CONFIG,
  deriveAudioContexts,
  sectIdToAudioKey,
  type AudioShellContextPatch,
  type AudioWorldContextPatch,
} from "./audio_context.js";
import { AudioBusEngine, type AudioContextLike } from "./audio_engine.js";
import { AmbienceDirector } from "./ambience_director.js";
import { MusicDirector } from "./music_director.js";
import { AudioBufferLruCache, type SfxBufferLike } from "./sfx_cache.js";
import { AudioCueRouter, CombatSfxMixer } from "./sfx_mixer.js";
import {
  CINEMA_CUE_SPECS,
  CINEMA_OPENING_STEMS,
  MECHANIC_CUE_SPECS,
  TRIBULATION_OPENING_STEMS,
} from "./combat_cues.js";
import { ActiveBufferTracker, AsyncSfxLoader } from "./sfx_loader.js";
import { EVENT_CUE_DUCKS, applyAudioDucking, readAudioDuckingPrefs } from "./audio_ducking.js";
import {
  ALL_UI_CUE_IDS,
  AMBIENCE_POOL_FILES,
  AUDIO_CONTEXT_EVENT,
  AUDIO_SFX_EVENT,
  AUDIO_UI_EVENT,
  registerCueRuntimeHandler,
  resolveGameSfxId,
  resolveUiCueId,
  type AudioCueEventDetail,
  type PlayCueOptions,
} from "./ui_cues.js";
import type { StreamDeckFactory } from "./stream_deck.js";

export {
  FALLBACK_AUDIO_CONFIG,
  deriveAudioContexts,
  sectIdToAudioKey,
  type AudioShellContextPatch,
  type AudioWorldContextPatch,
};

export interface AudioRuntimeOptions {
  readonly context?: AudioContextLike; readonly deckFactory?: StreamDeckFactory;
  readonly assetPrefix?: string; readonly useTimers?: boolean; readonly attachBrowserEvents?: boolean;
  readonly fetchFn?: (url: string) => Promise<{ ok: boolean; arrayBuffer(): Promise<ArrayBuffer> }>;
  readonly initialVolumes?: Partial<Record<BusName, number>>; readonly initialMute?: boolean;
}

/** Coordinates all 5 Web Audio buses, streaming directors, LRU SFX loader, and gesture unlock. */
export class AudioRuntime {
  readonly engine: AudioBusEngine;
  readonly cache: AudioBufferLruCache;
  readonly loader: AsyncSfxLoader;
  readonly tracker: ActiveBufferTracker;
  private readonly assetPrefix: string;
  private readonly deckFactory: StreamDeckFactory | undefined;
  private readonly useTimers: boolean;
  private readonly attachBrowserEvents: boolean;

  private config: AudioConfig | null = null;
  private cueRouter: AudioCueRouter | null = null;
  private musicDirector: MusicDirector | null = null;
  private ambienceDirector: AmbienceDirector | null = null;
  private clockTimer: ReturnType<typeof setInterval> | null = null;
  private lastClockTickMs = 0;
  private shellCtx: AudioShellContextPatch = {};
  // Never default worldCtx.onTitleScreen=true; shell controls title state (RC507-P0-01).
  private worldCtx: AudioWorldContextPatch = {};
  private userPaused = false;
  private hiddenPaused = false;
  private listenersAttached = false;
  private gestureAttached = false;
  private disposed = false;
  private cueEpoch = 0;

  private readonly onGesture = (): void => {
    void this.unlockFromGesture();
  };

  private readonly onUiEvent = (ev: Event): void => {
    const detail = (ev as CustomEvent<AudioCueEventDetail>).detail;
    if (detail !== undefined && typeof detail.cue === "string") {
      this.playUi(detail.cue, detail.opts);
    }
  };

  private readonly onSfxEvent = (ev: Event): void => {
    const detail = (ev as CustomEvent<AudioCueEventDetail>).detail;
    if (detail !== undefined && typeof detail.cue === "string") {
      this.playSfx(detail.cue, detail.opts);
    }
  };

  private readonly onContextEvent = (ev: Event): void => {
    const detail = (ev as CustomEvent<{ shell?: AudioShellContextPatch; world?: AudioWorldContextPatch }>).detail;
    if (detail?.shell !== undefined) this.updateShellContext(detail.shell);
    if (detail?.world !== undefined) this.updateWorldContext(detail.world);
  };

  constructor(options: AudioRuntimeOptions = {}) {
    this.assetPrefix = options.assetPrefix ?? DEFAULT_AUDIO_ASSET_PREFIX;
    this.deckFactory = options.deckFactory;
    this.useTimers = options.useTimers ?? typeof setTimeout === "function";
    this.attachBrowserEvents = options.attachBrowserEvents ?? true;

    this.engine = new AudioBusEngine({
      ...(options.context !== undefined ? { context: options.context } : {}),
      autoAttachBrowserListeners: this.attachBrowserEvents,
      initialVolumes: options.initialVolumes ?? { Master: 100, Music: 80, Ambience: 70, SFX: 90, UI: 85 },
      initialMute: options.initialMute ?? false,
      onVisibilitySuspendChange: (hidden) => this.handleVisibilityChange(hidden),
    });
    this.cache = new AudioBufferLruCache(SFX_CACHE_MAX_BYTES);
    this.tracker = new ActiveBufferTracker();
    this.loader = new AsyncSfxLoader({
      engine: this.engine, cache: this.cache, assetPrefix: this.assetPrefix,
      ...(options.fetchFn !== undefined ? { fetchFn: options.fetchFn } : {}),
    });
    if (this.attachBrowserEvents) this.attachWindowListeners();
    applyAudioDucking(this.engine, readAudioDuckingPrefs());
  }

  getMusicDirector(): MusicDirector | null { return this.musicDirector; }
  getAmbienceDirector(): AmbienceDirector | null { return this.ambienceDirector; }
  getCueRouter(): AudioCueRouter | null { return this.cueRouter; }
  isConfigured(): boolean { return this.config !== null; }
  isUserPaused(): boolean { return this.userPaused; }

  /** Configures (or reconfigures) MusicDirector, AmbienceDirector, and AudioCueRouter from `audio_config.json`. */
  configure(cfg: AudioConfig): void {
    if (this.disposed) return;
    this.cueEpoch += 1;
    this.config = cfg;
    this.musicDirector?.dispose();
    this.ambienceDirector?.dispose();
    this.cueRouter?.stopAll();

    this.musicDirector = new MusicDirector({
      config: cfg,
      engine: this.engine,
      assetPrefix: this.assetPrefix,
      useTimers: this.useTimers,
      ...(this.deckFactory !== undefined ? { deckFactory: this.deckFactory } : {}),
    });
    // Start unpaused by default unless the user explicitly clicked Pause or tab is hidden.
    this.musicDirector.setPaused(this.userPaused || this.hiddenPaused);

    this.ambienceDirector = new AmbienceDirector({
      config: cfg,
      engine: this.engine,
      assetPrefix: this.assetPrefix,
      poolFiles: AMBIENCE_POOL_FILES,
      useTimers: this.useTimers,
      ...(this.deckFactory !== undefined ? { deckFactory: this.deckFactory } : {}),
    });
    this.ambienceDirector.setPaused(this.hiddenPaused);

    this.cueRouter = new AudioCueRouter(cfg, {
      cache: this.cache,
      loader: (stem) => this.loader.getSync(stem),
      onVoicePlay: (voice) => {
        const buf = this.cache.get(voice.stem);
        const cap = voice.bus === "UI" ? UI_VOICE_CAP : SFX_VOICE_CAP;
        if (this.tracker.countForBus(voice.bus) >= cap) {
          this.tracker.stopOldest(voice.bus);
        }
        this.tracker.play(this.engine, voice.bus, buf, {
          pitchScale: voice.pitchScale,
          gainDb: voice.gainDb,
          origin: "cue",
        });
      },
      onStopAll: () => {
        this.cueEpoch += 1;
        this.tracker.stopByOrigin("cue");
      },
    });

    this.startClockPump();
    this.evaluateAll();
  }

  /** Tracks explicit user pause preference so context switches never force music back on or stuck off. */
  setUserPaused(paused: boolean): void {
    this.userPaused = paused;
    if (!this.hiddenPaused) this.musicDirector?.setPaused(paused);
  }

  /** Handles tab visibility suspend/resume without clobbering `userPaused` (RC507-P3-20). */
  handleVisibilityChange(hidden: boolean): void {
    if (this.disposed) return;
    if (hidden) {
      if (!this.hiddenPaused) {
        this.hiddenPaused = true;
        this.musicDirector?.setPaused(true);
        this.ambienceDirector?.setPaused(true);
      }
    } else if (this.hiddenPaused) {
      this.hiddenPaused = false;
      this.ambienceDirector?.setPaused(false);
      if (!this.userPaused) {
        this.musicDirector?.setPaused(false);
      }
    }
  }

  /** Updates shell-driven state (open window, full-screen route, pause menu, combat). */
  updateShellContext(patch: AudioShellContextPatch): void {
    // Preserve post-victory calm latch across overlay toggles while still viewing Tribulation summary (RC7B-P1-04).
    const staysOnSurvivedTribulation =
      this.shellCtx.activeFullKind === "tribulation" &&
      this.shellCtx.tribulationSurvived === true &&
      patch.inFight !== true &&
      (patch.activeFullKind === undefined || patch.activeFullKind === "tribulation");
    const clearSurvived =
      patch.tribulationSurvived === undefined &&
      !staysOnSurvivedTribulation &&
      (patch.inTribulation === true ||
        patch.inFight === true ||
        (patch.activeFullKind !== undefined && patch.activeFullKind !== "tribulation"));
    this.shellCtx = {
      ...this.shellCtx,
      ...patch,
      ...(staysOnSurvivedTribulation && patch.tribulationSurvived === undefined
        ? { inTribulation: false, tribulationSurvived: true }
        : {}),
      ...(clearSurvived ? { tribulationSurvived: false } : {}),
    };
    this.evaluateAll();
  }

  /** Updates world-driven state (title vs loaded, season, player sect, war/calamity, location). */
  updateWorldContext(patch: AudioWorldContextPatch): void {
    this.worldCtx = { ...this.worldCtx, ...patch };
    this.evaluateAll();
  }

  /** Applies live 5-bus volumes and master mute flag onto `AudioBusEngine`. */
  applyVolumes(volumes: Readonly<Record<BusName, number>>, muted: boolean): void {
    this.engine.applyLevels(muted, volumes);
  }

  private playCueWithLateLoad(bus: "UI" | "SFX", stem: string, pitchScale: number, gainDb: number): void {
    const requestedAtMs = typeof performance !== "undefined" ? performance.now() : Date.now();
    const epoch = this.cueEpoch;
    this.loader.getSync(stem, (buf: SfxBufferLike) => {
      const nowMs = typeof performance !== "undefined" ? performance.now() : Date.now();
      if (!this.disposed && this.cueEpoch === epoch && !this.engine.isMasterMuted() && nowMs - requestedAtMs <= 500) {
        const cap = bus === "UI" ? UI_VOICE_CAP : SFX_VOICE_CAP;
        if (this.tracker.countForBus(bus) >= cap) {
          this.tracker.stopOldest(bus);
        }
        this.tracker.play(this.engine, bus, buf, { pitchScale, gainDb, origin: "cue" });
      }
    });
  }

  /** Stops all active UI/non-combat SFX voices and invalidates pending late-load callbacks (`RC607-P2-15`). */
  stopAllCues(): void {
    this.cueEpoch += 1;
    this.cueRouter?.stopAll();
    this.tracker.stopByOrigin("cue");
  }

  /** Plays a verified UI cue (normalizing aliases via `resolveUiCueId`; RC07-P2-15, RC16-7B-P3-01). */
  playUi(cueId: string, opts?: PlayCueOptions): boolean {
    if (this.disposed || this.cueRouter === null || this.engine.isMasterMuted()) return false;
    const canonical = resolveUiCueId(cueId) ?? cueId;
    const stem = `ui/${canonical}`;
    const alreadyCached = this.cache.get(stem) !== null;
    const res = this.cueRouter.playUi(canonical, opts?.cooldownMs, opts?.pitchMult, opts?.volumeOffsetDb);
    if (res.played && !alreadyCached) this.playCueWithLateLoad("UI", stem, res.pitchScale, res.gainDb);
    return res.played;
  }

  /** Triggers the breakthrough / special-event music stinger with optional follow-up calm track. */
  triggerSpecialStinger(preferredTrackId = "", durationSec = 24.0, followUpTrackId = ""): boolean {
    if (this.disposed || this.userPaused || this.engine.isMasterMuted()) return false;
    return this.musicDirector?.triggerSpecialStinger(preferredTrackId, durationSec, followUpTrackId) ?? false;
  }

  private applySfxStateTransition(canonical: string): void {
    if (canonical === "breakthrough_success") {
      this.triggerSpecialStinger("dawn_of_a_new_realm");
    } else if (canonical === "tribulation_pass") {
      this.shellCtx = { ...this.shellCtx, inTribulation: false, tribulationSurvived: true };
      // Exit tribulation_storm ambience immediately without pre-evaluating `after_the_tribulation_rain` over the stinger (`RC607-P1-11`).
      const derived = deriveAudioContexts(this.shellCtx, this.worldCtx);
      this.engine.setPauseDuckDb(derived.pauseDuckDb);
      this.engine.setAmbiencePauseDuckDb(derived.ambiencePauseDuckDb);
      this.ambienceDirector?.setFightDuck(derived.inFight);
      this.ambienceDirector?.evaluateContext(derived.ambience);
      // Sync base MusicContext (inTribulation: false, specialEvent: false) so skip/unpause/post-rain never snap back to storm (RC7B-P1-04).
      const { preferredTrackId: _dropPref, ...baseMusic } = derived.music;
      const postTribMusic = { ...baseMusic, inTribulation: false, specialEvent: false };
      this.musicDirector?.syncBaseContext(postTribMusic);
      if (!this.triggerSpecialStinger("dawn_of_a_new_realm", 24.0, "after_the_tribulation_rain")) {
        this.musicDirector?.evaluateContext(postTribMusic);
      }
    } else if (canonical === "tribulation_start" && this.shellCtx.tribulationSurvived === true) {
      this.shellCtx = { ...this.shellCtx, inTribulation: true, tribulationSurvived: false };
      this.evaluateAll();
    }
  }

  /** Plays a verified non-combat gameplay SFX cue (normalizing aliases; RC07-P2-15, RC16-7B-P3-01). */
  playSfx(cueId: string, opts?: PlayCueOptions): boolean {
    if (this.disposed || this.cueRouter === null) return false;
    const canonical = resolveGameSfxId(cueId) ?? cueId;
    if (this.engine.isMasterMuted()) {
      if (canonical === "tribulation_pass" || canonical === "tribulation_start") {
        this.applySfxStateTransition(canonical);
      }
      return false;
    }
    const stem = `sfx/${canonical}`;
    const alreadyCached = this.cache.get(stem) !== null;
    const res = this.cueRouter.playSfx(canonical, opts?.cooldownMs, opts?.pitchMult, opts?.volumeOffsetDb);
    if (res.played) {
      const duck = EVENT_CUE_DUCKS[canonical];
      if (duck !== undefined) this.engine.duckMusic(duck.db, duck.sec);
      this.applySfxStateTransition(canonical);
      if (!alreadyCached) this.playCueWithLateLoad("SFX", stem, res.pitchScale, res.gainDb);
    }
    return res.played;
  }

  /** Creates a live `CombatSfxMixer` wired to the shared 5-bus engine with bounded preloads (`<= 6 MiB`; RC07-P1-18, RC507-P2-07). */
  createCombatSfxMixer(
    recipes: SfxRecipes,
    options?: { readonly isTribulation?: boolean; readonly preloadStems?: readonly string[] },
  ): CombatSfxMixer {
    if (options?.preloadStems !== undefined) {
      this.loader.preloadMany(options.preloadStems);
    } else {
      const deathRefusalStem = MECHANIC_CUE_SPECS["death_refusal_trigger"]?.stem;
      const isTrib = options?.isTribulation === true;
      const cinemaStems = isTrib ? CINEMA_OPENING_STEMS : Object.values(CINEMA_CUE_SPECS).map((spec) => spec.stem);
      this.loader.preloadMany([
        ...cinemaStems,
        ...(deathRefusalStem !== undefined ? [deathRefusalStem] : []),
        ...(isTrib ? TRIBULATION_OPENING_STEMS : []),
      ]);
    }
    const transientReady = new Map<string, SfxBufferLike>();
    return new CombatSfxMixer({
      recipes,
      engine: this.engine,
      cache: this.cache,
      stepsEngineDuck: false, // `stepClock` owns the duck envelope.
      loader: (stem, onReady) =>
        this.loader.getSync(
          stem,
          onReady === undefined
            ? undefined
            : (readyBuf: SfxBufferLike) => {
                transientReady.set(stem, readyBuf);
                try {
                  onReady(readyBuf);
                } finally {
                  transientReady.delete(stem);
                }
              },
        ),
      onVoicePlay: (voice) => {
        const buf = this.cache.get(voice.stem) ?? transientReady.get(voice.stem) ?? null;
        if (buf === null) return null;
        if (this.tracker.countForBus("SFX") >= SFX_VOICE_CAP) {
          if (!this.tracker.stopOldest("SFX", "cue")) {
            this.tracker.stopOldest("SFX");
          }
        }
        return this.tracker.playTracked(this.engine, "SFX", buf, {
          pitchScale: voice.pitchScale,
          gainDb: voice.gainDb,
          lowpassHz: voice.lowpassHz,
          origin: "combat",
        });
      },
      onVoiceStop: (handle) => { this.tracker.stopVoice(handle); },
      onStopAll: () => this.tracker.stopByOrigin("combat"),
      onStopAllCues: () => this.stopAllCues(),
    });
  }

  /** Evaluates both `MusicDirector` (9 pools) and `AmbienceDirector` (5 pools) plus ducking. */
  evaluateAll(): void {
    if (this.disposed) return;
    const derived = deriveAudioContexts(this.shellCtx, this.worldCtx);
    this.engine.setPauseDuckDb(derived.pauseDuckDb);
    this.engine.setAmbiencePauseDuckDb(derived.ambiencePauseDuckDb);
    this.ambienceDirector?.setFightDuck(derived.inFight);
    this.musicDirector?.evaluateContext(derived.music);
    this.ambienceDirector?.evaluateContext(derived.ambience);
  }

  /** Unlocks Web Audio on user gesture and restarts any autoplay-blocked music/ambience decks. */
  async unlockFromGesture(): Promise<void> {
    if (this.disposed) return;
    await this.engine.unlock();
    this.musicDirector?.unlockPlayback();
    this.ambienceDirector?.unlockPlayback();
    this.loader.preloadMany(ALL_UI_CUE_IDS.map((id) => `ui/${id}`));
    const ctx = this.engine.context();
    if (ctx !== null && ctx.state === "running") {
      this.detachGestureListeners();
    }
  }

  /** Steps cue router cooldowns/voices, ambience 120 s rotation, and music duck envelope. */
  stepClock(deltaSec: number): void {
    if (this.disposed || !Number.isFinite(deltaSec) || deltaSec <= 0) return;
    this.cueRouter?.step(deltaSec);
    this.ambienceDirector?.stepRotation(deltaSec);
    this.engine.stepDuck(deltaSec, deltaSec);
  }

  /** Evicts decoded combat/non-UI SFX buffers and invalidates in-flight combat decodes (`RC16-7B-P3-01`). */
  clearCombatSfxCache(): void {
    this.loader.invalidateCombatLoads();
    this.cache.deleteMatching((key) => !key.startsWith("ui/"));
  }

  dispose(): void {
    if (this.disposed) return;
    this.cueEpoch += 1;
    this.disposed = true;
    this.stopClockPump();
    this.detachWindowListeners();
    this.tracker.stopAll();
    this.cueRouter?.stopAll();
    this.musicDirector?.dispose();
    this.ambienceDirector?.dispose();
    this.engine.dispose();
  }

  private startClockPump(): void {
    this.stopClockPump();
    if (!this.useTimers || typeof setInterval !== "function") return;
    this.lastClockTickMs = typeof performance !== "undefined" ? performance.now() : Date.now();
    this.clockTimer = setInterval(() => {
      if (this.disposed) { this.stopClockPump(); return; }
      const nowMs = typeof performance !== "undefined" ? performance.now() : Date.now();
      const dtSec = Math.min(5, Math.max(0, (nowMs - this.lastClockTickMs) / 1000));
      this.lastClockTickMs = nowMs;
      this.stepClock(dtSec);
    }, 250);
    if (typeof this.clockTimer === "object" && "unref" in this.clockTimer) {
      this.clockTimer.unref();
    }
  }

  private stopClockPump(): void {
    if (this.clockTimer !== null) {
      clearInterval(this.clockTimer);
      this.clockTimer = null;
    }
  }

  private attachWindowListeners(): void {
    if (typeof window === "undefined" || this.listenersAttached) return;
    this.listenersAttached = true;
    window.addEventListener(AUDIO_UI_EVENT, this.onUiEvent);
    window.addEventListener(AUDIO_SFX_EVENT, this.onSfxEvent);
    window.addEventListener(AUDIO_CONTEXT_EVENT, this.onContextEvent);
    if (!this.gestureAttached) {
      this.gestureAttached = true;
      window.addEventListener("pointerdown", this.onGesture, { passive: true });
      window.addEventListener("keydown", this.onGesture, { passive: true });
      window.addEventListener("touchstart", this.onGesture, { passive: true });
    }
  }

  private detachGestureListeners(): void {
    if (typeof window === "undefined" || !this.gestureAttached) return;
    this.gestureAttached = false;
    window.removeEventListener("pointerdown", this.onGesture);
    window.removeEventListener("keydown", this.onGesture);
    window.removeEventListener("touchstart", this.onGesture);
  }

  private detachWindowListeners(): void {
    if (typeof window === "undefined" || !this.listenersAttached) return;
    this.listenersAttached = false;
    this.detachGestureListeners();
    window.removeEventListener(AUDIO_UI_EVENT, this.onUiEvent);
    window.removeEventListener(AUDIO_SFX_EVENT, this.onSfxEvent);
    window.removeEventListener(AUDIO_CONTEXT_EVENT, this.onContextEvent);
  }
}

let singletonRuntime: AudioRuntime | null = null;

/** Side-effect-free peek of the shared `AudioRuntime` singleton (`null` if not yet created; `RC607-P3-15`). */
export function peekAudioRuntime(): AudioRuntime | null {
  return singletonRuntime;
}

/** Returns (and lazily creates) the shared app-wide `AudioRuntime` singleton. */
export function getAudioRuntime(): AudioRuntime {
  if (singletonRuntime === null) {
    singletonRuntime = new AudioRuntime();
    const rt = singletonRuntime;
    registerCueRuntimeHandler({
      playUi: (cue, opts) => rt.playUi(cue, opts),
      playSfx: (cue, opts) => rt.playSfx(cue, opts),
    });
  }
  return singletonRuntime;
}

/** Pushes shell context into the shared `AudioRuntime` singleton. */
export function updateAudioShellContext(patch: AudioShellContextPatch): void {
  getAudioRuntime().updateShellContext(patch);
}

/** Pushes world context into the shared `AudioRuntime` singleton. */
export function updateAudioWorldContext(patch: AudioWorldContextPatch): void {
  getAudioRuntime().updateWorldContext(patch);
}

/** Creates a live `CombatSfxMixer` wired to the shared `AudioRuntime` engine + loader. */
export function createLiveCombatSfxMixer(
  recipes: SfxRecipes,
  options?: { readonly isTribulation?: boolean; readonly preloadStems?: readonly string[] },
): CombatSfxMixer {
  return getAudioRuntime().createCombatSfxMixer(recipes, options);
}

/** Updates explicit user pause state on the shared `AudioRuntime`. */
export function setRuntimeUserPaused(paused: boolean): void {
  getAudioRuntime().setUserPaused(paused);
}

/** Triggers the breakthrough / special-event stinger on the shared `AudioRuntime`. */
export function triggerSpecialStinger(
  preferredTrackId: string = "",
  durationSec: number = 24.0,
  followUpTrackId: string = "",
): boolean {
  return getAudioRuntime().triggerSpecialStinger(preferredTrackId, durationSec, followUpTrackId);
}

/** Disposes and clears the singleton (used in teardown & tests). */
export function resetAudioRuntime(): void {
  if (singletonRuntime !== null) {
    singletonRuntime.dispose();
    singletonRuntime = null;
  }
  registerCueRuntimeHandler(null);
}
