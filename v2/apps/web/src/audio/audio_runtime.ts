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
  type AmbienceContext,
  type AudioConfig,
  type BusName,
  type MusicContext,
  type SfxRecipes,
} from "./audio_types.js";
import { AudioBusEngine, type AudioContextLike } from "./audio_engine.js";
import { AmbienceDirector } from "./ambience_director.js";
import { MusicDirector } from "./music_director.js";
import { AudioBufferLruCache, type SfxBufferLike } from "./sfx_cache.js";
import { AudioCueRouter, CombatSfxMixer } from "./sfx_mixer.js";
import { ActiveBufferTracker, AsyncSfxLoader } from "./sfx_loader.js";
import {
  ALL_UI_CUE_IDS,
  AMBIENCE_POOL_FILES,
  AUDIO_CONTEXT_EVENT,
  AUDIO_SFX_EVENT,
  AUDIO_UI_EVENT,
  registerCueRuntimeHandler,
  type AudioCueEventDetail,
  type PlayCueOptions,
} from "./ui_cues.js";
import type { StreamDeckFactory } from "./stream_deck.js";

/** Shell-driven audio context pushed by `ShellWindowHosts` / `FightScreen`. */
export interface AudioShellContextPatch {
  readonly activePanelKind?: string | null;
  readonly activeFullKind?: string | null;
  readonly inPauseMenu?: boolean;
  readonly inFight?: boolean;
  readonly inTribulation?: boolean;
  readonly inAbode?: boolean;
  readonly inWorkshop?: boolean;
  readonly inMarket?: boolean;
  readonly inBarter?: boolean;
  readonly inAuction?: boolean;
  readonly inSuccession?: boolean;
  readonly onTitleScreen?: boolean;
  readonly specialEvent?: boolean;
  readonly preferredTrackId?: string;
}

/** World-driven audio context pushed by `TopHudBar` / session hooks. */
export interface AudioWorldContextPatch {
  readonly onTitleScreen?: boolean;
  readonly season?: number;
  readonly sectKey?: string;
  readonly atWar?: boolean;
  readonly inCalamity?: boolean;
  readonly placeName?: string;
  readonly regionName?: string;
  readonly biome?: string;
  readonly climateBand?: string;
  readonly tempC?: number;
}

const SECT_AUDIO_KEY_BY_ID: Readonly<Record<string, string>> = {
  s1: "thien_xu", s2: "tung_dao", s3: "lac_ha", s4: "thinh_vu",
  s5: "bang_tam", s6: "thuy_vi", s7: "phuong_minh",
};

const SECT_NAME_HINTS: readonly (readonly [string, string])[] = [
  ["thien xu", "thien_xu"], ["tung dao", "tung_dao"], ["lac ha", "lac_ha"],
  ["thinh vu", "thinh_vu"], ["bang tam", "bang_tam"], ["thuy vi", "thuy_vi"],
  ["phuong minh", "phuong_minh"],
];

/** Maps Y200 sect IDs (`s1..s7`) or localized names to the 7 audio `sect_theme` keys. */
export function sectIdToAudioKey(sectId?: string | null, sectName?: string | null): string {
  const idClean = (sectId ?? "").trim().toLowerCase();
  if (idClean in SECT_AUDIO_KEY_BY_ID) {
    return SECT_AUDIO_KEY_BY_ID[idClean] ?? "";
  }
  for (const key of Object.values(SECT_AUDIO_KEY_BY_ID)) {
    if (idClean === key) return key;
  }
  const folded = (sectName ?? "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase();
  for (const [hint, key] of SECT_NAME_HINTS) {
    if (folded.includes(hint)) return key;
  }
  return "";
}

/** Derives canonical `MusicContext` + `AmbienceContext` + ducking levels from shell & world state. */
export function deriveAudioContexts(
  shell: AudioShellContextPatch,
  world: AudioWorldContextPatch,
): {
  readonly music: MusicContext;
  readonly ambience: AmbienceContext;
  readonly pauseDuckDb: number;
  readonly inFight: boolean;
} {
  const full = (shell.activeFullKind ?? "").trim().toLowerCase();
  const panel = (shell.activePanelKind ?? "").trim().toLowerCase();
  const inFight = shell.inFight === true || full === "fight";
  const inTribulation = shell.inTribulation === true || full === "tribulation";
  const inSuccession = shell.inSuccession === true || full === "succession";
  const inAbode =
    shell.inAbode === true || shell.inWorkshop === true ||
    full === "abode" || full === "refining" || full === "talismans";
  const inAuction = shell.inAuction === true || full === "auction";
  const inMarket = shell.inMarket === true || panel === "market";
  const inBarter = shell.inBarter === true || panel === "barter";
  const inPauseMenu = shell.inPauseMenu === true;
  const onTitleScreen = shell.onTitleScreen === true || world.onTitleScreen === true;
  const specialActive = shell.specialEvent === true || inSuccession;
  const preferredTrackId =
    shell.preferredTrackId ?? (inSuccession ? "elegy_of_passing_seasons" : undefined);

  const music: MusicContext = {
    inMenu: onTitleScreen && !inFight && !inTribulation,
    specialEvent: specialActive,
    inTribulation,
    inCalamity: world.inCalamity === true && !inFight,
    atWar: inFight || world.atWar === true,
    inFight,
    sectKey: world.sectKey ?? "",
    ...(preferredTrackId !== undefined ? { preferredTrackId } : {}),
  };

  const ambience: AmbienceContext = {
    onTitleScreen: onTitleScreen && !inFight && !inTribulation,
    inTribulation,
    inAbode,
    inWorkshop: shell.inWorkshop === true || full === "refining" || full === "talismans",
    inMarketAuction: inAuction || inMarket || inBarter,
    inMarket,
    inBarter,
    inAuction,
    ...(world.season !== undefined ? { season: world.season } : {}),
    ...(world.placeName !== undefined ? { placeName: world.placeName } : {}),
    ...(world.regionName !== undefined ? { regionName: world.regionName } : {}),
    ...(world.biome !== undefined ? { biome: world.biome } : {}),
    ...(world.climateBand !== undefined ? { climateBand: world.climateBand } : {}),
    ...(world.tempC !== undefined ? { tempC: world.tempC } : {}),
  };

  return {
    music,
    ambience,
    pauseDuckDb: inPauseMenu ? -4.0 : 0.0,
    inFight,
  };
}

export const FALLBACK_AUDIO_CONFIG: AudioConfig = {
  schemaVersion: 1,
  buses: ["Master", "Music", "Ambience", "SFX", "UI"],
  supportedExtensions: [".ogg"],
  music: {
    gapMinSec: 4, gapMaxSec: 12, fadeSec: 2.2, interruptFadeSec: 0.9,
    longRemainingSec: 60, defaultMinRepeatGap: 5, pools: {}, tracks: [],
  },
  ambience: {
    fadeSec: 2.5, rotateSec: 120, volumeDb: -8, trackVolumesDb: {}, pools: {},
  },
  sfx: { poolSize: 8, folder: "audio/sfx", cues: {} },
  ui: { poolSize: 4, folder: "audio/ui", cues: {} },
};

export interface AudioRuntimeOptions {
  readonly context?: AudioContextLike;
  readonly deckFactory?: StreamDeckFactory;
  readonly assetPrefix?: string;
  readonly useTimers?: boolean;
  readonly attachBrowserEvents?: boolean;
  readonly fetchFn?: (url: string) => Promise<{ ok: boolean; arrayBuffer(): Promise<ArrayBuffer> }>;
  readonly initialVolumes?: Partial<Record<BusName, number>>;
  readonly initialMute?: boolean;
}

/** Coordinates all 5 Web Audio buses, streaming directors, LRU SFX loader, and gesture unlock. */
export class AudioRuntime {
  readonly engine: AudioBusEngine;
  readonly cache: AudioBufferLruCache;
  readonly loader: AsyncSfxLoader;
  readonly tracker: ActiveBufferTracker;
  private readonly combatTracker = new ActiveBufferTracker();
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
  private worldCtx: AudioWorldContextPatch = { onTitleScreen: true };
  private userPaused = false;
  private listenersAttached = false;
  private gestureAttached = false;
  private disposed = false;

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
      initialVolumes: options.initialVolumes ?? {
        Master: 100, Music: 80, Ambience: 70, SFX: 90, UI: 85,
      },
      initialMute: options.initialMute ?? false,
    });
    this.cache = new AudioBufferLruCache(SFX_CACHE_MAX_BYTES);
    this.tracker = new ActiveBufferTracker();
    this.loader = new AsyncSfxLoader({
      engine: this.engine,
      cache: this.cache,
      assetPrefix: this.assetPrefix,
      ...(options.fetchFn !== undefined ? { fetchFn: options.fetchFn } : {}),
    });

    if (this.attachBrowserEvents) {
      this.attachWindowListeners();
    }
  }

  getMusicDirector(): MusicDirector | null { return this.musicDirector; }
  getAmbienceDirector(): AmbienceDirector | null { return this.ambienceDirector; }
  getCueRouter(): AudioCueRouter | null { return this.cueRouter; }
  isConfigured(): boolean { return this.config !== null; }
  isUserPaused(): boolean { return this.userPaused; }

  /** Configures (or reconfigures) MusicDirector, AmbienceDirector, and AudioCueRouter from `audio_config.json`. */
  configure(cfg: AudioConfig): void {
    if (this.disposed) return;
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
    // Start unpaused by default unless the user explicitly clicked Pause in MusicPlayerWidget.
    this.musicDirector.setPaused(this.userPaused);

    this.ambienceDirector = new AmbienceDirector({
      config: cfg,
      engine: this.engine,
      assetPrefix: this.assetPrefix,
      poolFiles: AMBIENCE_POOL_FILES,
      useTimers: this.useTimers,
      ...(this.deckFactory !== undefined ? { deckFactory: this.deckFactory } : {}),
    });

    this.cueRouter = new AudioCueRouter(cfg, {
      cache: this.cache,
      loader: (stem) => this.loader.getSync(stem),
      onVoicePlay: (voice) => {
        const buf = this.cache.get(voice.stem);
        this.tracker.play(this.engine, voice.bus, buf, {
          pitchScale: voice.pitchScale,
          gainDb: voice.gainDb,
        });
      },
      onStopAll: () => this.tracker.stopAll(),
    });

    this.startClockPump();
    this.evaluateAll();
  }

  /** Tracks explicit user pause preference so context switches never force music back on or stuck off. */
  setUserPaused(paused: boolean): void {
    this.userPaused = paused;
    this.musicDirector?.setPaused(paused);
  }

  /** Updates shell-driven state (open window, full-screen route, pause menu, combat). */
  updateShellContext(patch: AudioShellContextPatch): void {
    this.shellCtx = { ...this.shellCtx, ...patch };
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

  /** Plays a verified UI cue through `AudioCueRouter` + Web Audio (background-loads on first miss). */
  playUi(cueId: string, opts?: PlayCueOptions): boolean {
    if (this.disposed || this.cueRouter === null) return false;
    const stem = `ui/${cueId}`;
    const alreadyCached = this.cache.get(stem) !== null;
    const res = this.cueRouter.playUi(cueId, opts?.cooldownMs, opts?.pitchMult, opts?.volumeOffsetDb);
    if (res.played && !alreadyCached) {
      this.loader.getSync(stem, (buf: SfxBufferLike) => {
        if (!this.disposed && !this.engine.isMasterMuted()) {
          this.tracker.play(this.engine, "UI", buf, {
            pitchScale: res.pitchScale,
            gainDb: res.gainDb,
          });
        }
      });
    }
    return res.played;
  }

  /** Triggers the breakthrough / special-event music stinger when unmuted and configured. */
  triggerSpecialStinger(preferredTrackId: string = "", durationSec: number = 24.0): boolean {
    if (this.disposed || this.userPaused || this.engine.isMasterMuted()) return false;
    return this.musicDirector?.triggerSpecialStinger(preferredTrackId, durationSec) ?? false;
  }

  /** Plays a verified non-combat gameplay SFX cue through `AudioCueRouter` + Web Audio. */
  playSfx(cueId: string, opts?: PlayCueOptions): boolean {
    if (this.disposed || this.cueRouter === null) return false;
    const stem = `sfx/${cueId}`;
    const alreadyCached = this.cache.get(stem) !== null;
    const res = this.cueRouter.playSfx(cueId, opts?.cooldownMs, opts?.pitchMult, opts?.volumeOffsetDb);
    if (res.played && cueId === "breakthrough_success") {
      this.triggerSpecialStinger();
    }
    if (res.played && !alreadyCached) {
      this.loader.getSync(stem, (buf: SfxBufferLike) => {
        if (!this.disposed && !this.engine.isMasterMuted()) {
          this.tracker.play(this.engine, "SFX", buf, {
            pitchScale: res.pitchScale,
            gainDb: res.gainDb,
          });
        }
      });
    }
    return res.played;
  }

  /** Creates a live `CombatSfxMixer` wired to the shared 5-bus engine with isolated voice tracking. */
  createCombatSfxMixer(recipes: SfxRecipes): CombatSfxMixer {
    return new CombatSfxMixer({
      recipes,
      engine: this.engine,
      cache: this.cache,
      loader: (stem) => this.loader.getSync(stem),
      onVoicePlay: (voice) => {
        const buf = this.cache.get(voice.stem);
        this.combatTracker.play(this.engine, "SFX", buf, {
          pitchScale: voice.pitchScale,
          gainDb: voice.gainDb,
          lowpassHz: voice.lowpassHz,
        });
      },
      onStopAll: () => this.combatTracker.stopAll(),
    });
  }

  /** Evaluates both `MusicDirector` (9 pools) and `AmbienceDirector` (5 pools) plus ducking. */
  evaluateAll(): void {
    if (this.disposed) return;
    const derived = deriveAudioContexts(this.shellCtx, this.worldCtx);
    this.engine.setPauseDuckDb(derived.pauseDuckDb);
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
    this.engine.stepDuck(deltaSec);
  }

  /** Evicts decoded combat/non-UI SFX buffers so desktop renderer RAM drops after leaving FightScreen. */
  clearCombatSfxCache(): void {
    this.cache.deleteMatching((key) => !key.startsWith("ui/"));
  }

  dispose(): void {
    if (this.disposed) return;
    this.disposed = true;
    this.stopClockPump();
    this.detachWindowListeners();
    this.combatTracker.stopAll();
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
export function createLiveCombatSfxMixer(recipes: SfxRecipes): CombatSfxMixer {
  return getAudioRuntime().createCombatSfxMixer(recipes);
}

/** Updates explicit user pause state on the shared `AudioRuntime`. */
export function setRuntimeUserPaused(paused: boolean): void {
  getAudioRuntime().setUserPaused(paused);
}

/** Triggers the breakthrough / special-event stinger on the shared `AudioRuntime`. */
export function triggerSpecialStinger(preferredTrackId: string = "", durationSec: number = 24.0): boolean {
  return getAudioRuntime().triggerSpecialStinger(preferredTrackId, durationSec);
}

/** Disposes and clears the singleton (used in teardown & tests). */
export function resetAudioRuntime(): void {
  if (singletonRuntime !== null) {
    singletonRuntime.dispose();
    singletonRuntime = null;
  }
  registerCueRuntimeHandler(null);
}
