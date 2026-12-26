/**
 * Byte-counted decoded-PCM LRU cache (`<= 6 MiB`) and hard-capped voice pools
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
  const raw = buf.length * buf.numberOfChannels * 4;
  return Number.isFinite(raw) && raw > 0 ? Math.trunc(raw) : 0;
}

/** Byte-counted LRU cache strictly enforcing `maxBytes` (`<= 6 MiB` default) with eviction-exempt pins. */
export class AudioBufferLruCache<T extends SfxBufferLike = SfxBufferLike> {
  private readonly maxBytes: number;
  private readonly entries = new Map<string, { value: T; bytes: number }>();
  private readonly pinnedKeys = new Set<string>();
  private readonly pinnedPrefixes = new Set<string>();
  private bytesUsed = 0;
  private hitCount = 0;
  private missCount = 0;
  private evictionCount = 0;

  constructor(maxBytes: number = SFX_CACHE_MAX_BYTES) {
    this.maxBytes = Math.max(0, Math.min(maxBytes, SFX_CACHE_MAX_BYTES));
  }

  /** Exempts an exact key from LRU eviction (`RC607-P1-18`). */
  pin(key: string): void {
    if (key.length > 0) this.pinnedKeys.add(key);
  }

  /** Removes an exact key pin. */
  unpin(key: string): void {
    this.pinnedKeys.delete(key);
  }

  /** Exempts all keys starting with `prefix` (e.g. `"ui/"`) from LRU eviction (`RC607-P1-18`). */
  pinPrefix(prefix: string): void {
    if (prefix.length > 0) this.pinnedPrefixes.add(prefix);
  }

  /** Returns true if `key` is exempt from LRU eviction. */
  isPinned(key: string): boolean {
    if (this.pinnedKeys.has(key)) return true;
    for (const prefix of this.pinnedPrefixes) {
      if (key.startsWith(prefix)) return true;
    }
    return false;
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
    // Atomic pinned-byte pre-check: never delete existing `key` or evict unpinned entries if pins leave no room (RC7B-P2-02).
    let pinnedBytes = 0;
    for (const [k, entry] of this.entries) {
      if (k !== key && this.isPinned(k)) {
        pinnedBytes += entry.bytes;
      }
    }
    if (pinnedBytes + bytes > this.maxBytes) {
      return false;
    }
    const existing = this.entries.get(key);
    if (existing !== undefined) {
      this.bytesUsed -= existing.bytes;
      this.entries.delete(key);
    }
    while (this.bytesUsed + bytes > this.maxBytes) {
      let victimKey: string | undefined;
      for (const candidate of this.entries.keys()) {
        if (!this.isPinned(candidate)) {
          victimKey = candidate;
          break;
        }
      }
      if (victimKey === undefined) {
        // Cannot evict pinned entries (e.g. `ui/*`); refuse insert rather than blowing cap or evicting pins.
        return false;
      }
      const oldest = this.entries.get(victimKey);
      this.entries.delete(victimKey);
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
  private readonly handles: Array<number | null>;
  private readonly onSteal: ((handle: number) => void) | undefined;
  private seq = 0;

  constructor(capacity: number, onSteal?: (handle: number) => void) {
    this.capacity = Math.max(1, Math.floor(capacity));
    this.onSteal = onSteal;
    this.handles = Array.from({ length: this.capacity }, () => null);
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
    onStealOverride?: (handle: number) => void,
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
    if (target.active) {
      const stolen = this.handles[slotIdx] ?? null;
      this.handles[slotIdx] = null;
      if (stolen !== null) {
        (onStealOverride ?? this.onSteal)?.(stolen);
      }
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
    this.handles[slotIdx] = null;
    return slotIdx;
  }

  /** Associates a live audio voice handle with `slotIdx` if still owned by `expectedSeq` (RC7B-P2-09). */
  setHandle(slotIdx: number, expectedSeq: number, handle: number | null): void {
    const s = this.slots[slotIdx];
    if (s !== undefined && s.active && expectedSeq > 0 && s.startedSeq === expectedSeq) {
      this.handles[slotIdx] = handle;
    }
  }

  /** Returns the active handle bound to `slotIdx`, or `null`. */
  getHandle(slotIdx: number): number | null {
    return this.handles[slotIdx] ?? null;
  }

  /** Returns the monotonic sequence ID currently occupying `slotIdx` (`0` if inactive). */
  slotSeq(slotIdx: number): number {
    const s = this.slots[slotIdx];
    return s !== undefined && s.active ? s.startedSeq : 0;
  }

  /** Extends `slotIdx` duration if still active and owned by `expectedSeq` (RC507-P2-10). */
  refreshIfOwned(slotIdx: number, expectedSeq: number, remainingSec: number): boolean {
    const s = this.slots[slotIdx];
    if (s === undefined || !s.active || expectedSeq <= 0 || s.startedSeq !== expectedSeq) {
      return false;
    }
    s.remainingSec = Math.max(0.01, remainingSec);
    return true;
  }

  step(deltaSec: number): void {
    if (!Number.isFinite(deltaSec) || deltaSec <= 0) {
      return;
    }
    for (let i = 0; i < this.slots.length; i += 1) {
      const s = this.slots[i];
      if (s === undefined || !s.active) {
        continue;
      }
      s.remainingSec -= deltaSec;
      if (s.remainingSec <= 0) {
        s.active = false;
        s.remainingSec = 0;
        this.handles[i] = null;
      }
    }
  }

  stopAll(): void {
    for (let i = 0; i < this.slots.length; i += 1) {
      const s = this.slots[i];
      if (s !== undefined) {
        s.active = false;
        s.remainingSec = 0;
      }
      this.handles[i] = null;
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
