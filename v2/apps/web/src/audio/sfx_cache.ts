/**
 * Byte-counted decoded-PCM LRU cache (`<= 48 MiB`) and hard-capped voice pools
 * (`8` SFX, `4` UI, `6` combat) shared by `AudioCueRouter` and `CombatSfxMixer`.
 */

import { SFX_CACHE_MAX_BYTES } from "./audio_types.js";

/** Decoded short-SFX buffer metadata (satisfied structurally by Web Audio `AudioBuffer`). */
export interface SfxBufferLike {
  readonly length: number;
  readonly numberOfChannels: number;
  readonly duration: number;
}

/** Exact decoded PCM byte cost (`length * channels * 4 bytes` float32). */
export function audioBufferBytes(buf: SfxBufferLike): number {
  return Math.max(0, buf.length * buf.numberOfChannels * 4);
}

/** Byte-counted LRU cache strictly enforcing `maxBytes` (`<= 48 MiB` default). */
export class AudioBufferLruCache<T extends SfxBufferLike = SfxBufferLike> {
  private readonly maxBytes: number;
  private readonly entries = new Map<string, { value: T; bytes: number }>();
  private bytesUsed = 0;
  private hitCount = 0;
  private missCount = 0;
  private evictionCount = 0;

  constructor(maxBytes: number = SFX_CACHE_MAX_BYTES) {
    this.maxBytes = Math.max(0, Math.min(maxBytes, SFX_CACHE_MAX_BYTES));
  }

  get(key: string): T | null {
    const entry = this.entries.get(key);
    if (entry === undefined) {
      this.missCount += 1;
      return null;
    }
    this.entries.delete(key);
    this.entries.set(key, entry);
    this.hitCount += 1;
    return entry.value;
  }

  set(key: string, value: T): boolean {
    const bytes = audioBufferBytes(value);
    if (bytes > this.maxBytes) {
      return false;
    }
    const existing = this.entries.get(key);
    if (existing !== undefined) {
      this.bytesUsed -= existing.bytes;
      this.entries.delete(key);
    }
    while (this.bytesUsed + bytes > this.maxBytes) {
      const oldestKey = this.entries.keys().next().value;
      if (oldestKey === undefined) {
        break;
      }
      const oldest = this.entries.get(oldestKey);
      this.entries.delete(oldestKey);
      if (oldest !== undefined) {
        this.bytesUsed -= oldest.bytes;
      }
      this.evictionCount += 1;
    }
    this.entries.set(key, { value, bytes });
    this.bytesUsed += bytes;
    return true;
  }

  delete(key: string): boolean {
    const existing = this.entries.get(key);
    if (existing === undefined) {
      return false;
    }
    this.entries.delete(key);
    this.bytesUsed -= existing.bytes;
    return true;
  }

  clear(): void {
    this.entries.clear();
    this.bytesUsed = 0;
  }

  /** Evicts cached entries matching `predicate` and returns the number removed. */
  deleteMatching(predicate: (key: string) => boolean): number {
    let removed = 0;
    for (const [key, entry] of [...this.entries.entries()]) {
      if (predicate(key)) {
        this.entries.delete(key);
        this.bytesUsed -= entry.bytes;
        removed += 1;
      }
    }
    return removed;
  }

  getCapacityBytes(): number {
    return this.maxBytes;
  }

  getBytesUsed(): number {
    return this.bytesUsed;
  }

  getSize(): number {
    return this.entries.size;
  }

  keysOldestFirst(): readonly string[] {
    return [...this.entries.keys()];
  }

  stats(): {
    readonly bytesUsed: number;
    readonly maxBytes: number;
    readonly entries: number;
    readonly hits: number;
    readonly misses: number;
    readonly evictions: number;
  } {
    return {
      bytesUsed: this.bytesUsed,
      maxBytes: this.maxBytes,
      entries: this.entries.size,
      hits: this.hitCount,
      misses: this.missCount,
      evictions: this.evictionCount,
    };
  }
}

export interface VoiceSlot {
  active: boolean;
  remainingSec: number;
  priority: number;
  startedSeq: number;
  key: string;
  role: string;
  stem: string;
  pitchScale: number;
  gainDb: number;
  lowpassHz: number;
}

/** Fixed-size hard-capped polyphony pool with priority + oldest-sequence voice stealing. */
export class VoicePool {
  readonly capacity: number;
  private readonly slots: VoiceSlot[];
  private seq = 0;

  constructor(capacity: number) {
    this.capacity = Math.max(1, Math.floor(capacity));
    this.slots = Array.from({ length: this.capacity }, () => ({
      active: false,
      remainingSec: 0,
      priority: 0,
      startedSeq: 0,
      key: "",
      role: "",
      stem: "",
      pitchScale: 1,
      gainDb: 0,
      lowpassHz: 0,
    }));
  }

  acquire(
    priority: number,
    meta: Omit<VoiceSlot, "active" | "priority" | "startedSeq">,
  ): number {
    let slotIdx = -1;
    for (let i = 0; i < this.slots.length; i += 1) {
      if (this.slots[i]?.active === false) {
        slotIdx = i;
        break;
      }
    }
    if (slotIdx < 0) {
      let lowestPrio = Infinity;
      let oldestSeq = Infinity;
      for (let i = 0; i < this.slots.length; i += 1) {
        const s = this.slots[i];
        if (s === undefined) {
          continue;
        }
        if (
          s.priority < lowestPrio ||
          (s.priority === lowestPrio && s.startedSeq < oldestSeq)
        ) {
          lowestPrio = s.priority;
          oldestSeq = s.startedSeq;
          slotIdx = i;
        }
      }
      if (slotIdx < 0 || priority < lowestPrio) {
        return -1;
      }
    }
    const target = this.slots[slotIdx];
    if (target === undefined) {
      return -1;
    }
    this.seq += 1;
    target.active = true;
    target.remainingSec = Math.max(0.01, meta.remainingSec);
    target.priority = priority;
    target.startedSeq = this.seq;
    target.key = meta.key;
    target.role = meta.role;
    target.stem = meta.stem;
    target.pitchScale = meta.pitchScale;
    target.gainDb = meta.gainDb;
    target.lowpassHz = meta.lowpassHz;
    return slotIdx;
  }

  step(deltaSec: number): void {
    if (!Number.isFinite(deltaSec) || deltaSec <= 0) {
      return;
    }
    for (const s of this.slots) {
      if (!s.active) {
        continue;
      }
      s.remainingSec -= deltaSec;
      if (s.remainingSec <= 0) {
        s.active = false;
        s.remainingSec = 0;
      }
    }
  }

  stopAll(): void {
    for (const s of this.slots) {
      s.active = false;
      s.remainingSec = 0;
    }
  }

  activeCount(): number {
    let count = 0;
    for (const s of this.slots) {
      if (s.active) {
        count += 1;
      }
    }
    return count;
  }

  activeSlots(): readonly VoiceSlot[] {
    return this.slots.filter((s) => s.active);
  }
}
