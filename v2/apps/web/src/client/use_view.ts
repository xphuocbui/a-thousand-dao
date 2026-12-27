/**
 * Minimal `useView` cache hook backed by `useSyncExternalStore` (no React Query).
 *
 * Caches responses by `(revision, locale, requestKey)`, retains the last good
 * payload while `isBusy` is true (prevents `gone: true` flashes during season ticks),
 * and suppresses stale out-of-order responses via `AbortController` + sequence IDs.
 */

import { useEffect, useRef, useState, useSyncExternalStore } from "react";
import type { CommandEnvelope, Locale, Reply, SimError } from "@ttd/bridge-types";
import type { PostOptions, SimErrorWithDomain } from "./port_protocol.js";

const DEFAULT_MAX_CACHE_ENTRIES = 64;

/** Minimal client contract required by `useView` (satisfied by `GameClient` and `PortGameClient`). */
export interface ViewClient {
  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply>;
}

/** Cached snapshot exposed by `useView`. */
export interface ViewSnapshot<T> {
  readonly data: T | null;
  readonly error: SimError | null;
  readonly isLoading: boolean;
  readonly isStale: boolean;
  readonly gone: boolean;
  readonly revision: number | null;
}

/** Parameters passed to `useView`. */
export interface UseViewOptions<T> {
  readonly client: ViewClient | null;
  readonly revision: number;
  readonly locale: Locale;
  readonly requestKey: string;
  readonly request: CommandEnvelope;
  readonly isBusy?: boolean;
  readonly enabled?: boolean;
  readonly decode?: (payloadJson: string) => T;
}

interface CacheEntry {
  readonly data: unknown;
  readonly revision: number;
  readonly epoch: number;
}

interface ErrorCacheEntry {
  readonly error: SimError;
  readonly epoch: number;
}

interface InFlightEntry {
  readonly promise: Promise<Reply>;
  readonly controller: AbortController;
  refs: number;
}

interface ClientCache {
  readonly exactCache: Map<string, CacheEntry>;
  readonly lastGoodByRequest: Map<string, CacheEntry>;
  readonly errorByKey: Map<string, ErrorCacheEntry>;
  readonly inFlightByExactKey: Map<string, InFlightEntry>;
}

const clientCaches = new WeakMap<ViewClient, ClientCache>();
const listeners = new Set<() => void>();
let snapshotVersion = 0;
let invalidationEpoch = 0;
let clearEpoch = 0;

function getClientCache(client: ViewClient): ClientCache {
  let cache = clientCaches.get(client);
  if (cache === undefined) {
    cache = {
      exactCache: new Map(),
      lastGoodByRequest: new Map(),
      errorByKey: new Map(),
      inFlightByExactKey: new Map(),
    };
    clientCaches.set(client, cache);
  }
  return cache;
}

function makeExactKey(revision: number, locale: Locale, requestKey: string): string {
  return `${revision}::${locale}::${requestKey}`;
}

function makeSlotKey(locale: Locale, requestKey: string): string {
  return `${locale}::${requestKey}`;
}

function emitChange(): void {
  snapshotVersion += 1;
  for (const listener of listeners) {
    listener();
  }
}

function subscribe(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

function getVersion(): number {
  return snapshotVersion;
}

function setBounded(map: Map<string, CacheEntry>, key: string, entry: CacheEntry): void {
  if (map.has(key)) {
    map.delete(key);
  }
  map.set(key, entry);
  while (map.size > DEFAULT_MAX_CACHE_ENTRIES) {
    const oldest = map.keys().next();
    if (oldest.done) {
      break;
    }
    map.delete(oldest.value);
  }
}

function setBoundedError(map: Map<string, ErrorCacheEntry>, key: string, err: SimError, epoch: number): void {
  if (map.has(key)) {
    map.delete(key);
  }
  map.set(key, { error: err, epoch });
  while (map.size > DEFAULT_MAX_CACHE_ENTRIES) {
    const oldest = map.keys().next();
    if (oldest.done) {
      break;
    }
    map.delete(oldest.value);
  }
}

/** Invalidates cached exact entries & errors while retaining `lastGoodByRequest` (stale-while-revalidate). */
export function invalidateViewCache(): void {
  invalidationEpoch += 1;
  emitChange();
}

/** Clears all cached view entries including last-good snapshots (for New Game / Load / Import / test isolation). */
export function clearViewCache(): void {
  invalidationEpoch += 1;
  clearEpoch = invalidationEpoch;
  emitChange();
}

function getFreshExact(cache: ClientCache, exactKey: string): CacheEntry | undefined {
  const entry = cache.exactCache.get(exactKey);
  if (entry === undefined) return undefined;
  if (entry.epoch < invalidationEpoch) {
    cache.exactCache.delete(exactKey);
    return undefined;
  }
  return entry;
}

function getFreshLastGood(cache: ClientCache, slotKey: string): CacheEntry | undefined {
  const entry = cache.lastGoodByRequest.get(slotKey);
  if (entry === undefined) return undefined;
  if (entry.epoch < clearEpoch) {
    cache.lastGoodByRequest.delete(slotKey);
    return undefined;
  }
  return entry;
}

function getFreshError(cache: ClientCache, exactKey: string): SimError | null {
  const entry = cache.errorByKey.get(exactKey);
  if (entry === undefined) return null;
  if (entry.epoch < invalidationEpoch) {
    cache.errorByKey.delete(exactKey);
    return null;
  }
  return entry.error;
}

function isGonePayload(data: unknown): boolean {
  return typeof data === "object" && data !== null && "gone" in data && data.gone === true;
}

function defaultDecode<T>(payloadJson: string): T {
  return JSON.parse(payloadJson) as T;
}

/** True when a failed view reply is transient (`busy` or `domainCode === "timeout"`) and should retry (`W22-WEB-P1-02`). */
export function isTransientViewError(error: SimError): boolean {
  return error.code === "busy" || (error as SimErrorWithDomain).domainCode === "timeout";
}

/** True when a failed view reply may be cached in `errorByKey` for the revision (never poisons on `timeout`, `W22-WEB-P1-02`). */
export function shouldCacheViewError(error: SimError, retryCount: number): boolean {
  if ((error as SimErrorWithDomain).domainCode === "timeout") return false;
  if (error.code === "busy") return retryCount >= 3;
  return true;
}

/** Fetches and caches one simulation view keyed by `(revision, locale, requestKey)`. */
export function useView<T>(options: UseViewOptions<T>): ViewSnapshot<T> {
  const {
    client,
    revision,
    locale,
    requestKey,
    request,
    isBusy = false,
    enabled = true,
    decode,
  } = options;

  const decodeRef = useRef(decode);
  decodeRef.current = decode;
  const requestRef = useRef(request);
  requestRef.current = request;
  const [retryState, setRetryState] = useState<{ readonly key: string; readonly count: number }>({
    key: "",
    count: 0,
  });

  useSyncExternalStore(subscribe, getVersion, getVersion);

  const exactKey = makeExactKey(revision, locale, requestKey);
  const slotKey = makeSlotKey(locale, requestKey);
  const fetchEpoch = invalidationEpoch;
  const retryKey = `${fetchEpoch}::${exactKey}`;
  const retryCount = retryState.key === retryKey ? retryState.count : 0;
  const cache = client !== null ? getClientCache(client) : null;
  const freshExact = cache !== null ? getFreshExact(cache, exactKey) : undefined;
  const freshError = cache !== null ? getFreshError(cache, exactKey) : null;
  const needsFetch =
    enabled &&
    client !== null &&
    !isBusy &&
    freshExact === undefined &&
    freshError === null;

  useEffect(() => {
    if (!needsFetch || client === null || cache === null) {
      return undefined;
    }
    if (getFreshExact(cache, exactKey) !== undefined || getFreshError(cache, exactKey) !== null) {
      return undefined;
    }

    const activeEpoch = fetchEpoch;
    let disposed = false;
    let retryTimer: ReturnType<typeof setTimeout> | null = null;
    const reqKeyWithEpoch = `${activeEpoch}::${exactKey}`;
    let flight = cache.inFlightByExactKey.get(reqKeyWithEpoch);
    if (flight === undefined) {
      const controller = new AbortController();
      const promise = client.post(requestRef.current, { signal: controller.signal });
      flight = { promise, controller, refs: 0 };
      cache.inFlightByExactKey.set(reqKeyWithEpoch, flight);
      const cleanupFlight = (): void => {
        if (cache.inFlightByExactKey.get(reqKeyWithEpoch) === flight) {
          cache.inFlightByExactKey.delete(reqKeyWithEpoch);
        }
      };
      void promise.then(cleanupFlight, cleanupFlight);
    }
    flight.refs += 1;

    void flight.promise
      .then((reply) => {
        if (disposed || activeEpoch !== invalidationEpoch) {
          return;
        }
        if (!reply.ok) {
          if (reply.error.code === "aborted" && flight.controller.signal.aborted) {
            return;
          }
          if (isTransientViewError(reply.error)) {
            if (retryCount < 3) {
              const delayMs = (reply.error as SimErrorWithDomain).domainCode === "timeout" ? 300 : 150;
              retryTimer = setTimeout(() => {
                if (!disposed && activeEpoch === invalidationEpoch) {
                  setRetryState({ key: retryKey, count: retryCount + 1 });
                }
              }, delayMs);
            } else if (shouldCacheViewError(reply.error, retryCount)) {
              setBoundedError(cache.errorByKey, exactKey, reply.error, activeEpoch);
              emitChange();
            }
            return;
          }
          setBoundedError(cache.errorByKey, exactKey, reply.error, activeEpoch);
          emitChange();
          return;
        }

        try {
          const activeDecode = decodeRef.current;
          const parsed = activeDecode
            ? activeDecode(reply.payloadJson)
            : defaultDecode<T>(reply.payloadJson);
          const entry: CacheEntry = { data: parsed, revision: reply.revision, epoch: activeEpoch };
          cache.errorByKey.delete(exactKey);
          setBounded(cache.exactCache, exactKey, entry);
          if (isGonePayload(parsed)) {
            cache.lastGoodByRequest.delete(slotKey);
          } else {
            setBounded(cache.lastGoodByRequest, slotKey, entry);
          }
          emitChange();
        } catch (err: unknown) {
          const message = err instanceof Error ? err.message : String(err);
          setBoundedError(cache.errorByKey, exactKey, { code: "sim_fault", message }, activeEpoch);
          emitChange();
        }
      })
      .catch((err: unknown) => {
        if (disposed || activeEpoch !== invalidationEpoch) {
          return;
        }
        const message = err instanceof Error ? err.message : String(err);
        setBoundedError(cache.errorByKey, exactKey, { code: "sim_fault", message }, activeEpoch);
        emitChange();
      });

    return () => {
      disposed = true;
      if (retryTimer !== null) {
        clearTimeout(retryTimer);
      }
      flight.refs -= 1;
      if (flight.refs <= 0 && cache.inFlightByExactKey.get(reqKeyWithEpoch) === flight) {
        cache.inFlightByExactKey.delete(reqKeyWithEpoch);
        flight.controller.abort();
      }
    };
  }, [cache, client, exactKey, fetchEpoch, locale, needsFetch, requestKey, retryCount, retryKey, revision, slotKey]);

  if (!enabled) {
    return {
      data: null,
      error: null,
      isLoading: false,
      isStale: false,
      gone: false,
      revision: null,
    };
  }

  if (freshExact !== undefined) {
    const data = freshExact.data as T;
    return {
      data,
      error: null,
      isLoading: false,
      isStale: false,
      gone: isGonePayload(data),
      revision: freshExact.revision,
    };
  }

  const lastGood = cache !== null ? getFreshLastGood(cache, slotKey) : undefined;
  const error = freshError;

  if (isBusy && lastGood !== undefined) {
    return {
      data: lastGood.data as T,
      error: null,
      isLoading: true,
      isStale: true,
      gone: false,
      revision: lastGood.revision,
    };
  }

  if (error !== null) {
    return {
      data: lastGood !== undefined ? (lastGood.data as T) : null,
      error,
      isLoading: false,
      isStale: lastGood !== undefined,
      gone: false,
      revision: lastGood !== undefined ? lastGood.revision : null,
    };
  }

  return {
    data: lastGood !== undefined ? (lastGood.data as T) : null,
    error: null,
    isLoading: enabled && client !== null,
    isStale: lastGood !== undefined,
    gone: false,
    revision: lastGood !== undefined ? lastGood.revision : null,
  };
}
