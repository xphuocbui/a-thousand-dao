/**
 * Real `fetch` + `decodeAudioData` SFX buffer loader (LRU-cached <= 48 MiB) and
 * real Web Audio `AudioBufferSourceNode` playback routed through `AudioBusEngine`.
 *
 * Gracefully no-ops in headless Node or environments lacking `AudioContext` /
 * `fetch` / `decodeAudioData` — zero thrown errors and zero console noise.
 */

import {
  DEFAULT_AUDIO_ASSET_PREFIX,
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
}

/** Tracks active `AudioBufferSourceNode` voices for instant scrub-safe `stopAll()`. */
export class ActiveBufferTracker {
  private readonly active = new Set<BufferSourceNodeLike>();

  play(
    engine: AudioBusEngine,
    bus: "SFX" | "UI",
    buffer: SfxBufferLike | null,
    opts: BufferPlayOptions = {},
  ): boolean {
    if (buffer === null) {
      return false;
    }
    const ctx = asPlaybackContext(engine.context());
    const busInput = engine.getBusInput(bus);
    if (ctx === null || busInput === null || ctx.state !== "running") {
      return false;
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

      this.active.add(src);
      src.onended = () => {
        this.active.delete(src);
        try {
          src.disconnect();
          filterNode?.disconnect();
          gainNode.disconnect();
        } catch {
          // Ignore already-disconnected nodes on rapid teardown.
        }
      };
      src.start(0);
      return true;
    } catch {
      return false;
    }
  }

  stopAll(): void {
    for (const src of this.active) {
      try {
        src.stop(0);
        src.disconnect();
      } catch {
        // Ignore already-stopped nodes.
      }
    }
    this.active.clear();
  }

  count(): number {
    return this.active.size;
  }
}

export interface AsyncSfxLoaderOptions {
  readonly engine: AudioBusEngine;
  readonly cache: AudioBufferLruCache;
  readonly assetPrefix?: string;
  readonly fetchFn?: (url: string) => Promise<{ ok: boolean; arrayBuffer(): Promise<ArrayBuffer> }>;
}

/**
 * Deduplicated async `fetch` + `decodeAudioData` loader backing the `<= 48 MiB`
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
  private static readonly FAILURE_RETRY_TTL_MS = 15_000;

  constructor(options: AsyncSfxLoaderOptions) {
    this.engine = options.engine;
    this.cache = options.cache;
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
      const list = this.readyCallbacks.get(clean) ?? [];
      list.push(onReady);
      this.readyCallbacks.set(clean, list);
    }
    void this.loadAsync(clean);
    return null;
  }

  /** Fetches and decodes one stem into the shared LRU cache (deduplicated). */
  loadAsync(stem: string): Promise<SfxBufferLike | null> {
    const clean = stem.trim();
    if (clean.length === 0 || this.isFailed(clean)) {
      return Promise.resolve(null);
    }
    const cached = this.cache.get(clean);
    if (cached !== null) {
      return Promise.resolve(cached);
    }
    const existing = this.inFlight.get(clean);
    if (existing !== undefined) {
      return existing;
    }
    const ctx = asPlaybackContext(this.engine.ensureContext());
    if (ctx === null || this.fetchFn === undefined) {
      return Promise.resolve(null);
    }
    const url = this.resolveUrl(clean);
    if (url.length === 0) {
      this.markFailed(clean);
      return Promise.resolve(null);
    }

    const promise = this.fetchFn(url)
      .then(async (res) => {
        if (!res.ok) {
          this.markFailed(clean);
          this.readyCallbacks.delete(clean);
          return null;
        }
        const bytes = await res.arrayBuffer();
        const decoded = await ctx.decodeAudioData(bytes);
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
        this.readyCallbacks.delete(clean);
        return null;
      })
      .finally(() => {
        this.inFlight.delete(clean);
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
