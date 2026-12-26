/**
 * Structural Web Audio interfaces, 5-bus graph builder (`Master` limiter + `SFX` glue
 * compressor + independent `busGain -> duckGain -> masterGain` paths), and tracked
 * `MediaElementAudioSourceNode` registry extracted from `audio_engine.ts` (`RC607-P3-22`).
 */

import { dbToGain, type BusName } from "./audio_types.js";
import { constantGain, type GainRamp } from "./gain_schedule.js";

/** Minimal structural `AudioParam` interface (satisfied by browser `AudioParam`). */
export interface AudioParamLike {
  value: number;
  setValueAtTime(value: number, startTime: number): unknown;
  linearRampToValueAtTime(value: number, endTime: number): unknown;
  setTargetAtTime(target: number, startTime: number, timeConstant: number): unknown;
  cancelScheduledValues(cancelTime: number): unknown;
  cancelAndHoldAtTime?: (cancelTime: number) => unknown;
}

/** Minimal structural `AudioNode` interface. */
export interface AudioNodeLike {
  connect(destination: AudioNodeLike): unknown;
  disconnect(): void;
}

/** Minimal structural `GainNode` interface. */
export interface GainNodeLike extends AudioNodeLike {
  readonly gain: AudioParamLike;
}

/** Minimal structural `DynamicsCompressorNode` interface. */
export interface CompressorNodeLike extends AudioNodeLike {
  readonly threshold: AudioParamLike;
  readonly ratio: AudioParamLike;
  readonly attack: AudioParamLike;
  readonly release: AudioParamLike;
  readonly knee: AudioParamLike;
}

/** Minimal structural `AudioContext` interface (Node-testable without global mocks). */
export interface AudioContextLike {
  readonly currentTime: number;
  readonly state: "suspended" | "running" | "closed" | string;
  readonly destination: AudioNodeLike;
  createGain(): GainNodeLike;
  createDynamicsCompressor(): CompressorNodeLike;
  createMediaElementSource?(element: HTMLMediaElement): AudioNodeLike;
  resume(): Promise<void>;
  suspend(): Promise<void>;
  close(): Promise<void>;
}

export interface AudioBusGraphNodes {
  readonly masterGain: GainNodeLike;
  readonly masterLimiter: CompressorNodeLike;
  readonly sfxGlue: CompressorNodeLike;
  readonly busGains: Partial<Record<BusName, GainNodeLike>>;
  readonly duckGains: Partial<Record<"Music" | "Ambience", GainNodeLike>>;
  readonly duckRamps: Partial<Record<"Music" | "Ambience", GainRamp>>;
}

/** Wires Master limiter, SFX glue compressor, and all 5 bus input/duck gain nodes. */
export function buildAudioBusGraph(
  ctx: AudioContextLike,
  initMusicDuckDb: number,
  initAmbienceDuckDb: number,
): AudioBusGraphNodes {
  // Master limiter matching default_bus_layout.tres (ceiling -1 dB, ratio 20).
  const limiter = ctx.createDynamicsCompressor();
  limiter.threshold.setValueAtTime(-1.0, ctx.currentTime);
  limiter.knee.setValueAtTime(0.0, ctx.currentTime);
  limiter.ratio.setValueAtTime(20.0, ctx.currentTime);
  limiter.attack.setValueAtTime(0.001, ctx.currentTime);
  limiter.release.setValueAtTime(0.05, ctx.currentTime);
  limiter.connect(ctx.destination);

  const masterGain = ctx.createGain();
  masterGain.connect(limiter);

  const busGains: Partial<Record<BusName, GainNodeLike>> = { Master: masterGain };
  const duckGains: Partial<Record<"Music" | "Ambience", GainNodeLike>> = {};
  const duckRamps: Partial<Record<"Music" | "Ambience", GainRamp>> = {};

  // Music: busGain -> duckGain -> masterGain
  const musicDuck = ctx.createGain();
  const musicDuckInit = dbToGain(initMusicDuckDb);
  musicDuck.gain.setValueAtTime(musicDuckInit, ctx.currentTime);
  duckRamps.Music = constantGain(musicDuckInit);
  musicDuck.connect(masterGain);
  duckGains.Music = musicDuck;
  const musicGain = ctx.createGain();
  musicGain.connect(musicDuck);
  busGains.Music = musicGain;

  // Ambience: busGain -> duckGain -> masterGain
  const ambDuck = ctx.createGain();
  const ambDuckInit = dbToGain(initAmbienceDuckDb);
  ambDuck.gain.setValueAtTime(ambDuckInit, ctx.currentTime);
  duckRamps.Ambience = constantGain(ambDuckInit);
  ambDuck.connect(masterGain);
  duckGains.Ambience = ambDuck;
  const ambGain = ctx.createGain();
  ambGain.connect(ambDuck);
  busGains.Ambience = ambGain;

  // SFX: busGain -> SfxGlue compressor (-14 dB, ratio 2.5, 8 ms / 160 ms) -> masterGain
  const sfxGlue = ctx.createDynamicsCompressor();
  sfxGlue.threshold.setValueAtTime(-14.0, ctx.currentTime);
  sfxGlue.knee.setValueAtTime(6.0, ctx.currentTime);
  sfxGlue.ratio.setValueAtTime(2.5, ctx.currentTime);
  sfxGlue.attack.setValueAtTime(0.008, ctx.currentTime);
  sfxGlue.release.setValueAtTime(0.16, ctx.currentTime);
  sfxGlue.connect(masterGain);
  const sfxGain = ctx.createGain();
  sfxGain.connect(sfxGlue);
  busGains.SFX = sfxGain;

  // UI: busGain -> masterGain
  const uiGain = ctx.createGain();
  uiGain.connect(masterGain);
  busGains.UI = uiGain;

  return { masterGain, masterLimiter: limiter, sfxGlue, busGains, duckGains, duckRamps };
}

/** Tracks created `MediaElementAudioSourceNode`s so every node is disconnected on teardown (`RC607-P3-22`). */
export class MediaElementSourceTracker {
  private readonly nodes = new Set<AudioNodeLike>();

  create(ctx: AudioContextLike, element: HTMLMediaElement): AudioNodeLike | null {
    if (typeof ctx.createMediaElementSource !== "function") {
      return null;
    }
    const source = ctx.createMediaElementSource(element);
    this.nodes.add(source);
    return source;
  }

  disconnect(node: AudioNodeLike | null): void {
    if (node === null) return;
    this.nodes.delete(node);
    try {
      node.disconnect();
    } catch {
      // Ignore already-disconnected nodes on teardown.
    }
  }

  disconnectAll(): void {
    for (const node of this.nodes) {
      try {
        node.disconnect();
      } catch {
        // Ignore already-disconnected nodes on teardown.
      }
    }
    this.nodes.clear();
  }

  trackedCount(): number {
    return this.nodes.size;
  }
}
