/**
 * Minimal `useView` cache hook backed by `useSyncExternalStore` (no React Query).
 *
 * Caches responses by `(revision, locale, requestKey)`, retains the last good
 * payload while `isBusy` is true (prevents `gone: true` flashes during season ticks),
 * and suppresses stale out-of-order responses via `AbortController` + sequence IDs.
 */

import { useEffect, useSyncExternalStore } from "react";
import type { CommandEnvelope, Locale, Reply, SimError } from "@ttd/bridge-types";
import type { PostOptions } from "./port_protocol.js";

const DEFAULT_MAX_CACHE_ENTRIES = 12;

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
}

const exactCache = new Map<string, CacheEntry>();
const lastGoodByRequest = new Map<string, CacheEntry>();
const listeners = new Set<() => void>();
const slotSeq = new Map<string, number>();
let snapshotVersion = 0;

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

const errorByKey = new Map<string, SimError>();

function setBoundedError(key: string, err: SimError): void {
  if (errorByKey.has(key)) {
    errorByKey.delete(key);
  }
  errorByKey.set(key, err);
  while (errorByKey.size > DEFAULT_MAX_CACHE_ENTRIES) {
    const oldest = errorByKey.keys().next();
    if (oldest.done) {
      break;
    }
    errorByKey.delete(oldest.value);
  }
}

/** Clears cached view entries (for New Game / Load / test isolation). */
export function clearViewCache(): void {
  exactCache.clear();
  lastGoodByRequest.clear();
  slotSeq.clear();
  errorByKey.clear();
  emitChange();
}

function isGonePayload(data: unknown): boolean {
  return typeof data === "object" && data !== null && "gone" in data && data.gone === true;
}

function defaultDecode<T>(payloadJson: string): T {
  return JSON.parse(payloadJson) as T;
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

  useSyncExternalStore(subscribe, getVersion, getVersion);

  const exactKey = makeExactKey(revision, locale, requestKey);
  const slotKey = makeSlotKey(locale, requestKey);

  useEffect(() => {
    if (!enabled || client === null || isBusy) {
      return undefined;
    }
    if (exactCache.has(exactKey)) {
      return undefined;
    }

    const seq = (slotSeq.get(slotKey) ?? 0) + 1;
    slotSeq.set(slotKey, seq);
    const controller = new AbortController();

    void client.post(request, { signal: controller.signal }).then((reply) => {
      if (controller.signal.aborted || slotSeq.get(slotKey) !== seq) {
        return;
      }
      if (!reply.ok) {
        if (reply.error.code === "aborted" || reply.error.code === "busy") {
          return;
        }
        setBoundedError(exactKey, reply.error);
        emitChange();
        return;
      }

      try {
        const parsed = decode ? decode(reply.payloadJson) : defaultDecode<T>(reply.payloadJson);
        const entry: CacheEntry = { data: parsed, revision: reply.revision };
        errorByKey.delete(exactKey);
        setBounded(exactCache, exactKey, entry);
        setBounded(exactCache, makeExactKey(reply.revision, locale, requestKey), entry);
        if (!isGonePayload(parsed)) {
          setBounded(lastGoodByRequest, slotKey, entry);
        }
        emitChange();
      } catch (err: unknown) {
        const message = err instanceof Error ? err.message : String(err);
        setBoundedError(exactKey, { code: "sim_fault", message });
        emitChange();
      }
    });

    return () => {
      controller.abort();
    };
  }, [client, decode, enabled, exactKey, isBusy, locale, request, requestKey, slotKey]);

  const exact = exactCache.get(exactKey);
  if (exact !== undefined) {
    const data = exact.data as T;
    return {
      data,
      error: null,
      isLoading: false,
      isStale: false,
      gone: isGonePayload(data),
      revision: exact.revision,
    };
  }

  const lastGood = lastGoodByRequest.get(slotKey);
  const error = errorByKey.get(exactKey) ?? null;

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
