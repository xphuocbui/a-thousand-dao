/**
 * Real `fetch` + `decodeAudioData` SFX buffer loader (LRU-cached <= 6 MiB) and
 * real Web Audio `AudioBufferSourceNode` playback routed through `AudioBusEngine`.
 *
 * Gracefully no-ops in headless Node or environments lacking `AudioContext` /
 * `fetch` / `decodeAudioData` — zero thrown errors and zero console noise.
 */

import {
  DEFAULT_AUDIO_ASSET_PREFIX,
  SFX_VOICE_CAP,
  UI_VOICE_CAP,
  dbToGain,
  clampNum,
} from "./audio_types.js";
import type {
  AudioBusEngine,
  AudioContextLike,
  AudioNodeLike,
  GainNodeLike,
} from "./audio_engine.js";
import { AudioBufferLruCache, type SfxBufferLike } from "./sfx_cache.js";
import { resolveSfxStemUrl } from "./ui_cues.js";

/** Structural subset of browser `AudioBufferSourceNode`. */
export interface BufferSourceNodeLike extends AudioNodeLike {
  buffer: unknown;
  readonly playbackRate: { value: number };
  onended: (() => void) | null;
  start(when?: number): void;
  stop(when?: number): void;
}

/** Structural subset of browser `BiquadFilterNode`. */
export interface BiquadFilterNodeLike extends AudioNodeLike {
  type: string;
  readonly frequency: { value: number };
}

/** Runtime-capable Web Audio context with buffer decoding & playback. */
export interface PlaybackAudioContextLike extends AudioContextLike {
  decodeAudioData(audioData: ArrayBuffer): Promise<SfxBufferLike>;
  createBufferSource(): BufferSourceNodeLike;
  createBiquadFilter?(): BiquadFilterNodeLike;
}

function asPlaybackContext(ctx: AudioContextLike | null): PlaybackAudioContextLike | null {
  if (ctx === null) {
    return null;
  }
  const candidate = ctx as Partial<PlaybackAudioContextLike>;
  if (
    typeof candidate.decodeAudioData === "function" &&
    typeof candidate.createBufferSource === "function"
  ) {
    return candidate as PlaybackAudioContextLike;
  }
  return null;
}

export interface BufferPlayOptions {
  readonly pitchScale?: number;
  readonly gainDb?: number;
  readonly lowpassHz?: number;
  readonly origin?: string;
}

interface TrackedVoiceEntry {
  readonly bus: "SFX" | "UI";
  readonly origin: string;
  readonly src: BufferSourceNodeLike;
  readonly disconnectAll: () => void;
}

/** Tracks active `AudioBufferSourceNode` voices with per-bus hard caps (`8` SFX / `4` UI; `RC607-P2-15`, `RC7B-P2-09`). */
export class ActiveBufferTracker {
  private readonly activeByBus: Record<"SFX" | "UI", Set<BufferSourceNodeLike>> = {
    SFX: new Set(),
    UI: new Set(),
  };
  private readonly byHandle = new Map<number, TrackedVoiceEntry>();
  private nextHandle = 1;

  play(
    engine: AudioBusEngine,
    bus: "SFX" | "UI",
    buffer: SfxBufferLike | null,
    opts: BufferPlayOptions = {},
  ): boolean {
    return this.playTracked(engine, bus, buffer, opts) !== null;
  }

  /** Starts a voice and returns an opaque handle for priority voice stealing (`stopVoice`), or `null` if rejected. */
  playTracked(
    engine: AudioBusEngine,
    bus: "SFX" | "UI",
    buffer: SfxBufferLike | null,
    opts: BufferPlayOptions = {},
  ): number | null {
    if (buffer === null) {
      return null;
    }
    const busSet = this.activeByBus[bus];
    const cap = bus === "UI" ? UI_VOICE_CAP : SFX_VOICE_CAP;
    if (busSet.size >= cap) {
      return null;
    }
    const ctx = asPlaybackContext(engine.context());
    const busInput = engine.getBusInput(bus);
    if (ctx === null || busInput === null || ctx.state !== "running") {
      return null;
    }
    try {
      const src = ctx.createBufferSource();
      src.buffer = buffer;
      const pitch = clampNum(opts.pitchScale ?? 1.0, 0.25, 4.0);
      src.playbackRate.value = pitch;

      const gainNode: GainNodeLike = ctx.createGain();
      gainNode.gain.value = dbToGain(opts.gainDb ?? 0);

      let filterNode: BiquadFilterNodeLike | null = null;
      const lp = opts.lowpassHz ?? 0;
      if (lp > 20 && lp < 19500 && typeof ctx.createBiquadFilter === "function") {
        filterNode = ctx.createBiquadFilter();
        filterNode.type = "lowpass";
        filterNode.frequency.value = lp;
        src.connect(filterNode);
        filterNode.connect(gainNode);
      } else {
        src.connect(gainNode);
      }
      gainNode.connect(busInput);

      const handle = this.nextHandle;
      this.nextHandle += 1;
      const disconnectAll = (): void => {
        try {
          src.disconnect();
          filterNode?.disconnect();
          gainNode.disconnect();
        } catch {
          // Ignore already-disconnected nodes on rapid teardown.
        }
      };

      const origin = opts.origin ?? "default";
      busSet.add(src);
      this.byHandle.set(handle, { bus, origin, src, disconnectAll });
      src.onended = () => {
        busSet.delete(src);
        this.byHandle.delete(handle);
        disconnectAll();
      };
      src.start(0);
      return handle;
    } catch {
      return null;
    }
  }

  /** Stops and disconnects a specific tracked voice immediately so a higher-priority cue can take its slot. */
  stopVoice(handle: number | null): boolean {
    if (handle === null) return false;
    const entry = this.byHandle.get(handle);
    if (entry === undefined) return false;
    this.byHandle.delete(handle);
    this.activeByBus[entry.bus].delete(entry.src);
    entry.src.onended = null;
    try {
      entry.src.stop(0);
    } catch {
      // Ignore already-stopped nodes.
    }
    entry.disconnectAll();
    return true;
  }

  /** Stops the oldest active voice on `bus` (optionally restricted to `origin`). */
  stopOldest(bus: "SFX" | "UI", origin?: string): boolean {
    for (const [handle, entry] of this.byHandle) {
      if (entry.bus === bus && (origin === undefined || entry.origin === origin)) {
        return this.stopVoice(handle);
      }
    }
    return false;
  }

  /** Stops all active voices matching `origin` without affecting other subsystems sharing the same bus. */
  stopByOrigin(origin: string): void {
    for (const [handle, entry] of [...this.byHandle.entries()]) {
      if (entry.origin === origin) {
        this.stopVoice(handle);
      }
    }
  }

  stopAll(): void {
    for (const entry of this.byHandle.values()) {
      entry.src.onended = null;
      try {
        entry.src.stop(0);
      } catch {
        // Ignore already-stopped nodes.
      }
      entry.disconnectAll();
    }
    this.byHandle.clear();
    this.activeByBus.SFX.clear();
    this.activeByBus.UI.clear();
  }

  count(): number {
    return this.activeByBus.SFX.size + this.activeByBus.UI.size;
  }

  countForBus(bus: "SFX" | "UI"): number {
    return this.activeByBus[bus].size;
  }
}

export interface AsyncSfxLoaderOptions {
  readonly engine: AudioBusEngine;
  readonly cache: AudioBufferLruCache;
  readonly assetPrefix?: string;
  readonly fetchFn?: (url: string) => Promise<{ ok: boolean; arrayBuffer(): Promise<ArrayBuffer> }>;
}

/**
 * Deduplicated async `fetch` + `decodeAudioData` loader backing the `<= 6 MiB`
 * `AudioBufferLruCache`. Returns cached buffers synchronously for deterministic
 * `CombatSfxMixer`/`AudioCueRouter` ticks and fetches misses in the background.
 */
export class AsyncSfxLoader {
  private readonly engine: AudioBusEngine;
  private readonly cache: AudioBufferLruCache;
  private readonly assetPrefix: string;
  private readonly fetchFn:
    | ((url: string) => Promise<{ ok: boolean; arrayBuffer(): Promise<ArrayBuffer> }>)
    | undefined;
  private readonly inFlight = new Map<string, Promise<SfxBufferLike | null>>();
  private readonly failedUntilMs = new Map<string, number>();
  private readonly readyCallbacks = new Map<string, Array<(buf: SfxBufferLike) => void>>();
  private combatLoadEpoch = 0;
  private static readonly FAILURE_RETRY_TTL_MS = 15_000;

  constructor(options: AsyncSfxLoaderOptions) {
    this.engine = options.engine;
    this.cache = options.cache;
    // Exempt pinned `ui/*` cues from LRU eviction during combat SFX preloads (`RC607-P1-18`).
    this.cache.pinPrefix("ui/");
    this.assetPrefix = options.assetPrefix ?? DEFAULT_AUDIO_ASSET_PREFIX;
    this.fetchFn =
      options.fetchFn ??
      (typeof globalThis.fetch === "function"
        ? (url: string) => globalThis.fetch(url)
        : undefined);
  }

  /** Resolves a stem to its web-served `.ogg` URL. */
  resolveUrl(stem: string): string {
    return resolveSfxStemUrl(stem, this.assetPrefix);
  }

  /** Synchronous cache probe used by `CombatSfxMixer` / `AudioCueRouter`. */
  getSync(stem: string, onReady?: (buf: SfxBufferLike) => void): SfxBufferLike | null {
    const clean = stem.trim();
    if (clean.length === 0) {
      return null;
    }
    const cached = this.cache.get(clean);
    if (cached !== null) {
      return cached;
    }
    if (onReady !== undefined && !this.isFailed(clean)) {
      const ctx = asPlaybackContext(this.engine.context());
      if (ctx !== null && this.fetchFn !== undefined) {
        const list = this.readyCallbacks.get(clean) ?? [];
        list.push(onReady);
        this.readyCallbacks.set(clean, list);
      }
    }
    void this.loadAsync(clean);
    return null;
  }

  /** Fetches and decodes one stem into the shared LRU cache (deduplicated). */
  loadAsync(stem: string): Promise<SfxBufferLike | null> {
    const clean = stem.trim();
    if (clean.length === 0 || this.isFailed(clean)) {
      if (clean.length > 0) this.readyCallbacks.delete(clean);
      return Promise.resolve(null);
    }
    const cached = this.cache.get(clean);
    if (cached !== null) {
      const cbs = this.readyCallbacks.get(clean);
      this.readyCallbacks.delete(clean);
      if (cbs !== undefined) {
        for (const cb of cbs) cb(cached);
      }
      return Promise.resolve(cached);
    }
    const existing = this.inFlight.get(clean);
    if (existing !== undefined) {
      return existing;
    }
    const ctx = asPlaybackContext(this.engine.context());
    if (ctx === null || this.fetchFn === undefined) {
      this.readyCallbacks.delete(clean);
      return Promise.resolve(null);
    }
    const url = this.resolveUrl(clean);
    if (url.length === 0) {
      this.markFailed(clean);
      this.readyCallbacks.delete(clean);
      return Promise.resolve(null);
    }

    const isUiStem = clean.startsWith("ui/");
    const loadEpoch = this.combatLoadEpoch;
    const promise = this.fetchFn(url)
      .then(async (res) => {
        if (!res.ok) {
          if (isUiStem || this.combatLoadEpoch === loadEpoch) {
            this.markFailed(clean);
            this.readyCallbacks.delete(clean);
          }
          return null;
        }
        const bytes = await res.arrayBuffer();
        const decoded = await ctx.decodeAudioData(bytes);
        if (!isUiStem && this.combatLoadEpoch !== loadEpoch) {
          return null;
        }
        this.failedUntilMs.delete(clean);
        this.cache.set(clean, decoded);
        const cbs = this.readyCallbacks.get(clean);
        this.readyCallbacks.delete(clean);
        if (cbs !== undefined) {
          for (const cb of cbs) {
            cb(decoded);
          }
        }
        return decoded;
      })
      .catch(() => {
        if (isUiStem || this.combatLoadEpoch === loadEpoch) {
          this.markFailed(clean);
          this.readyCallbacks.delete(clean);
        }
        return null;
      })
      .finally(() => {
        if (this.inFlight.get(clean) === promise) {
          this.inFlight.delete(clean);
        }
      });

    this.inFlight.set(clean, promise);
    return promise;
  }

  /** Pre-warms a list of stems in the background (ignores failures gracefully). */
  preloadMany(stems: readonly string[]): void {
    const seen = new Set<string>();
    for (const stem of stems) {
      const clean = stem.trim();
      if (clean.length === 0 || seen.has(clean)) {
        continue;
      }
      seen.add(clean);
      void this.loadAsync(clean);
    }
  }

  /** Invalidates all in-flight non-`ui/` decodes so late resolutions never repopulate a cleared combat cache (`RC16-7B-P3-01`). */
  invalidateCombatLoads(): void {
    this.combatLoadEpoch += 1;
    for (const key of [...this.inFlight.keys()]) {
      if (!key.startsWith("ui/")) this.inFlight.delete(key);
    }
    for (const key of [...this.readyCallbacks.keys()]) {
      if (!key.startsWith("ui/")) this.readyCallbacks.delete(key);
    }
  }

  /** Clears failed-stem memoization (e.g., on manual rescan or tests). */
  clearFailures(): void {
    this.failedUntilMs.clear();
  }

  private isFailed(stem: string): boolean {
    const until = this.failedUntilMs.get(stem);
    if (until === undefined) return false;
    if (Date.now() >= until) {
      this.failedUntilMs.delete(stem);
      return false;
    }
    return true;
  }

  private markFailed(stem: string): void {
    this.failedUntilMs.set(stem, Date.now() + AsyncSfxLoader.FAILURE_RETRY_TTL_MS);
  }
}
