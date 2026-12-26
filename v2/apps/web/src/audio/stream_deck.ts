/**
 * Streaming HTML `<audio>` A/B deck helper routed through `MediaElementAudioSourceNode`.
 * NEVER decodes music or ambience tracks into `AudioBuffer` RAM.
 */

import { clampNum } from "./audio_types.js";
import type { AudioBusEngine, AudioNodeLike, GainNodeLike } from "./audio_engine.js";
import { constantGain, gainRampAt, hasActiveRamp, scheduleGainTarget, type GainRamp } from "./gain_schedule.js";

/** Minimal structural `<audio>` deck contract (browser element or headless test deck). */
export interface StreamDeckLike {
  src: string;
  loop: boolean;
  paused: boolean;
  currentTime: number;
  readonly duration: number;
  volume: number;
  onEnded: (() => void) | null;
  play(): Promise<void>;
  pause(): void;
  stop(): void;
  setGain(gain: number, fadeSec: number): void;
  dispose(): void;
}

export type StreamDeckFactory = (
  bus: "Music" | "Ambience",
  slot: 0 | 1,
) => StreamDeckLike;

/** Weighted random pick using caller's private presentation-only RNG. */
export function weightedPick<T extends { readonly weight: number }>(
  items: readonly T[],
  rng: () => number,
): T {
  const first = items[0];
  if (first === undefined) {
    throw new Error("Cannot pick from empty array");
  }
  if (items.length === 1) {
    return first;
  }
  let total = 0;
  for (const item of items) {
    total += Math.max(0.01, item.weight);
  }
  const roll = rng() * total;
  let acc = 0;
  for (const item of items) {
    acc += Math.max(0.01, item.weight);
    if (roll <= acc) {
      return item;
    }
  }
  return items[items.length - 1] ?? first;
}

/** Creates a streaming HTML `<audio>` deck piped via `MediaElementAudioSourceNode`. */
export function createHtmlAudioStreamDeck(
  engine: AudioBusEngine,
  bus: "Music" | "Ambience",
): StreamDeckLike {
  if (typeof document === "undefined") {
    return {
      src: "",
      loop: bus === "Ambience",
      paused: true,
      currentTime: 0,
      duration: 0,
      volume: 1,
      onEnded: null,
      async play(): Promise<void> {
        this.paused = false;
      },
      pause(): void {
        this.paused = true;
      },
      stop(): void {
        this.paused = true;
        this.currentTime = 0;
        this.src = "";
      },
      setGain(gain: number): void {
        this.volume = clampNum(gain, 0, 1);
      },
      dispose(): void {
        this.onEnded = null;
        this.stop();
      },
    };
  }

  const el = document.createElement("audio");
  el.preload = "none";
  el.crossOrigin = "anonymous";
  el.loop = bus === "Ambience";

  let connected = false;
  let gainNode: GainNodeLike | null = null;
  let sourceNode: AudioNodeLike | null = null;
  // Deck level, tracked here because `gainNode.gain.value` is stale right after scheduling.
  let ramp: GainRamp = constantGain(1);
  const levelNow = (): number => gainRampAt(ramp, engine.context()?.currentTime ?? 0);

  const ensureGraph = (): void => {
    if (connected) {
      return;
    }
    const ctx = engine.context();
    const busInput = engine.getBusInput(bus);
    if (ctx !== null && busInput !== null) {
      const created = engine.createTrackedMediaElementSource(el);
      if (created !== null) {
        gainNode = ctx.createGain();
        gainNode.gain.setValueAtTime(levelNow(), ctx.currentTime);
        gainNode.connect(busInput);
        sourceNode = created;
        sourceNode.connect(gainNode);
        el.volume = 1;
        connected = true;
      }
    }
  };

  let endedHandler: (() => void) | null = null;
  const domEnded = (): void => {
    endedHandler?.();
  };
  el.addEventListener("ended", domEnded);

  return {
    get src(): string {
      return el.src;
    },
    set src(value: string) {
      if (value.length === 0) {
        el.removeAttribute("src");
        el.load();
      } else {
        el.src = value;
      }
    },
    get loop(): boolean {
      return el.loop;
    },
    set loop(value: boolean) {
      el.loop = value;
    },
    get paused(): boolean {
      return el.paused;
    },
    get currentTime(): number {
      return el.currentTime;
    },
    set currentTime(value: number) {
      el.currentTime = Math.max(0, value);
    },
    get duration(): number {
      return Number.isFinite(el.duration) ? el.duration : 0;
    },
    get volume(): number {
      return levelNow();
    },
    set volume(value: number) {
      this.setGain(value, 0);
    },
    get onEnded(): (() => void) | null {
      return endedHandler;
    },
    set onEnded(cb: (() => void) | null) {
      endedHandler = cb;
    },
    async play(): Promise<void> {
      // Defer graph wiring & deck play until user gesture unlocks a running AudioContext (RC607-P2-17).
      const ctx = engine.context();
      if (ctx === null || ctx.state !== "running") {
        return;
      }
      ensureGraph();
      try {
        await el.play();
      } catch {
        // Missing audio files or blocked autoplay fail silently without throwing.
      }
    },
    pause(): void {
      el.pause();
    },
    stop(): void {
      el.pause();
      el.currentTime = 0;
      el.removeAttribute("src");
      el.load();
    },
    setGain(gain: number, fadeSec: number): void {
      // Never force AudioContext creation prior to user gesture / play().
      ensureGraph();
      const target = clampNum(gain, 0, 2);
      const ctx = engine.context();
      if (gainNode !== null && ctx !== null) {
        const now = ctx.currentTime;
        const from = levelNow();
        const dur = fadeSec > 0.001 ? fadeSec : 0;
        const priorActive = hasActiveRamp(ramp, now);
        scheduleGainTarget(gainNode.gain, now, target, dur, "linear", from, priorActive);
        ramp = dur > 0 ? { from, to: target, startSec: now, endSec: now + dur } : constantGain(target);
      } else {
        ramp = constantGain(target);
        // DOM `HTMLMediaElement.volume` throws IndexSizeError outside [0, 1] before AudioContext graph attaches.
        el.volume = Math.min(1, target);
      }
    },
    dispose(): void {
      el.removeEventListener("ended", domEnded);
      el.pause();
      el.removeAttribute("src");
      el.load();
      engine.disconnectMediaElement(sourceNode);
      gainNode?.disconnect();
      sourceNode = null;
      gainNode = null;
      connected = false;
      endedHandler = null;
    },
  };
}
