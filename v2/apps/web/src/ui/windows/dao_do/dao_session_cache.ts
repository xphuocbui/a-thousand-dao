/**
 * Small cache primitives behind the Dao Do screen (`T-035`): one keyed in-memory slot for the static
 * catalogs and topology, a bounded LRU for hover node details, and the hover RPC debouncer.
 */

/** A loaded value; `cacheable: false` hands it to the waiting callers but reloads on the next request. */
export interface LoadedValue<T> {
  readonly value: T;
  readonly cacheable: boolean;
}

interface Slot<T> {
  /** `null` once the value must not be served to later loads. */
  key: readonly unknown[] | null;
  readonly promise: Promise<T>;
  settled: T | null;
}

function isSameKey(a: readonly unknown[] | null, b: readonly unknown[]): boolean {
  return a !== null && a.length === b.length && startsWithKey(a, b);
}

function startsWithKey(key: readonly unknown[], prefix: readonly unknown[]): boolean {
  return prefix.length <= key.length && prefix.every((part, i) => Object.is(part, key[i]));
}

/** Weak on purpose: a cache key holding the number does not keep a disposed client alive. */
const identityIds = new WeakMap<object, number>();
let lastIdentityId = 0;

/** Stable number of `obj`, for use in cache keys. */
export function objectIdentityId(obj: object): number {
  const known = identityIds.get(obj);
  if (known !== undefined) return known;
  lastIdentityId += 1;
  identityIds.set(obj, lastIdentityId);
  return lastIdentityId;
}

/** Gives `alias` (a per-open wrapper) the identity of `target`, so both reach the same cache entries. */
export function aliasObjectIdentity(alias: object, target: object): void {
  identityIds.set(alias, objectIdentityId(target));
}

/**
 * Holds one promise at a time. Concurrent loads with an equal key share it, a different key replaces it
 * (so two locales or worlds never stay in memory together), and a failed load frees the slot for a retry.
 */
export class KeyedSingleton<T> {
  private slot: Slot<T> | null = null;

  load(key: readonly unknown[], loader: () => Promise<LoadedValue<T>>): Promise<T> {
    const current = this.slot;
    if (current !== null && isSameKey(current.key, key)) return current.promise;
    let cacheable = false;
    const promise = loader().then((loaded) => {
      cacheable = loaded.cacheable;
      return loaded.value;
    });
    const slot: Slot<T> = { key, promise, settled: null };
    this.slot = slot;
    promise.then(
      (value) => {
        slot.settled = value;
        if (!cacheable) slot.key = null;
      },
      () => { if (this.slot === slot) this.slot = null; },
    );
    return promise;
  }

  /**
   * The loaded value, or `null` while loading, after `clear`, for a value that was not cacheable, and when
   * the key it was loaded under does not start with `keyPrefix`.
   */
  peek(keyPrefix: readonly unknown[] = []): T | null {
    const { slot } = this;
    return slot !== null && slot.key !== null && startsWithKey(slot.key, keyPrefix) ? slot.settled : null;
  }

  clear(): void {
    this.slot = null;
  }
}

/** Map bounded to `capacity` entries that evicts the least recently used one. */
export class LruCache<V> {
  private readonly entries = new Map<string, V>();
  readonly capacity: number;

  constructor(capacity: number) {
    this.capacity = Math.max(1, Math.trunc(capacity));
  }

  get size(): number {
    return this.entries.size;
  }

  get(key: string): V | undefined {
    const value = this.entries.get(key);
    if (value === undefined) return undefined;
    this.entries.delete(key);
    this.entries.set(key, value);
    return value;
  }

  set(key: string, value: V): void {
    this.entries.delete(key);
    this.entries.set(key, value);
    while (this.entries.size > this.capacity) {
      const oldest = this.entries.keys().next();
      if (oldest.done) break;
      this.entries.delete(oldest.value);
    }
  }

  clear(): void {
    this.entries.clear();
  }
}

/** Trailing-edge timer: only the last `schedule` within `delayMs` runs, and `cancel` drops it. */
export class HoverDebouncer {
  private timer: ReturnType<typeof setTimeout> | null = null;
  private readonly delayMs: number;

  constructor(delayMs: number) {
    this.delayMs = delayMs;
  }

  schedule(run: () => void): void {
    this.cancel();
    this.timer = setTimeout(() => {
      this.timer = null;
      run();
    }, this.delayMs);
  }

  cancel(): void {
    if (this.timer === null) return;
    clearTimeout(this.timer);
    this.timer = null;
  }
}
