/**
 * Minimal `useView` cache hook backed by `useSyncExternalStore` (no React Query).
 *
 * Caches responses by `(revisions read by the view, locale, requestKey)`, retains the last good payload
 * while `isBusy` is true (prevents `gone: true` flashes during season ticks), and always settles: after
 * the retry budget a timeout becomes an actionable `error` with `refetch`, never an endless spinner.
 */

import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from "react";
import type { CommandEnvelope, Locale, SimError } from "@ttd/bridge-types";
import { ALL_REVISION_DEPS, makeViewCacheKey, type RevisionBump, type RevisionScope } from "./use_view_revisions.js";
import {
  clearViewStore, currentViewRevisionKey, forgetView, invalidateViewStore, isGonePayload, joinViewFlight,
  peekExactView, peekLastGoodView, peekViewError, subscribeViewSlot, type ViewClient,
} from "./use_view_store.js";

export { isTransientViewError, shouldCacheViewError, type ViewClient } from "./use_view_store.js";

/** Cached snapshot exposed by `useView`. */
export interface ViewSnapshot<T> {
  readonly data: T | null;
  readonly error: SimError | null;
  readonly isLoading: boolean;
  readonly isStale: boolean;
  readonly gone: boolean;
  readonly revision: number | null;
  /** Drops the current result or error and fetches the view again. */
  readonly refetch: () => void;
}

/** Parameters passed to `useView`. */
export interface UseViewOptions<T> {
  readonly client: ViewClient | null;
  /** Extra caller-owned key; sessions relying on `invalidateViewCache` scopes can omit it. */
  readonly revision?: number;
  /** Host stores this view reads (`viewRevisionDeps`); defaults to all of them. */
  readonly dependsOn?: readonly RevisionScope[];
  readonly locale: Locale;
  readonly requestKey: string;
  readonly request: CommandEnvelope;
  readonly isBusy?: boolean;
  readonly enabled?: boolean;
  readonly decode?: (payloadJson: string) => T;
}

/** Invalidates entries that read `scope` while retaining last-good snapshots (stale-while-revalidate). */
export function invalidateViewCache(scope: RevisionBump = "all"): void {
  invalidateViewStore(scope);
}

/** Clears all cached view entries including last-good snapshots (for New Game / Load / Import / test isolation). */
export function clearViewCache(): void {
  clearViewStore();
}

/** Fetches and caches one simulation view keyed by `(revisions, locale, requestKey)`. */
export function useView<T>(options: UseViewOptions<T>): ViewSnapshot<T> {
  const {
    client, revision = 0, dependsOn = ALL_REVISION_DEPS, locale, requestKey, request,
    isBusy = false, enabled = true, decode,
  } = options;

  const decodeRef = useRef(decode);
  decodeRef.current = decode;
  const requestRef = useRef(request);
  requestRef.current = request;
  const depsRef = useRef(dependsOn);
  depsRef.current = dependsOn;
  const depsKey = dependsOn.join(",");

  const slotKey = `${locale}::${requestKey}`;
  const makeExactKey = (): string =>
    makeViewCacheKey(`${currentViewRevisionKey(dependsOn)}.r${revision}`, locale, requestKey);

  const subscribe = useCallback(
    (listener: () => void) => (client !== null ? subscribeViewSlot(client, slotKey, depsRef.current, listener) : () => undefined),
    // `depsKey` stands in for `depsRef.current` so an inline array does not resubscribe every render.
    [client, depsKey, slotKey],
  );
  // The snapshot is the cached result itself, or the missing key: it changes exactly when this view must re-render.
  const getSnapshot = (): unknown => {
    const key = makeExactKey();
    if (client === null) return key;
    return peekExactView(client, key) ?? peekViewError(client, key) ?? key;
  };
  useSyncExternalStore(subscribe, getSnapshot, getSnapshot);

  const exactKey = makeExactKey();
  const [attempt, setAttempt] = useState(0);
  // Terminal errors that must not poison the shared cache (timeouts) live here, for this exact request only.
  const [localError, setLocalError] = useState<{ readonly key: string; readonly error: SimError } | null>(null);
  const attemptKey = `${attempt}::${exactKey}`;

  const exact = client !== null ? peekExactView(client, exactKey) : undefined;
  const cachedError = client !== null ? peekViewError(client, exactKey) : null;
  const error = exact !== undefined ? null : cachedError ?? (localError?.key === attemptKey ? localError.error : null);
  const isWanted = enabled && client !== null && exact === undefined && error === null;

  // Going busy delays a new request but never cancels one already running, hence two effects.
  const heldFlightRef = useRef<(() => void) | null>(null);
  useEffect(() => () => {
    heldFlightRef.current?.();
    heldFlightRef.current = null;
  }, [attemptKey, client, isWanted, slotKey]);
  useEffect(() => {
    if (!isWanted || isBusy || client === null || heldFlightRef.current !== null) return;
    const { outcome, release } = joinViewFlight({
      client, exactKey, slotKey, lastGoodKey: requestKey, deps: depsRef.current, request: requestRef.current,
      decode: (json) => (decodeRef.current !== undefined ? decodeRef.current(json) : (JSON.parse(json) as unknown)),
    });
    heldFlightRef.current = release;
    void outcome.then((result) => {
      if (heldFlightRef.current !== release) return;
      // Settled: holding it any longer would block the next fetch if the entry was evicted before this view read it.
      heldFlightRef.current = null;
      if (result.error !== null) setLocalError({ key: attemptKey, error: result.error });
    });
  }, [attemptKey, client, exactKey, isBusy, isWanted, requestKey, slotKey]);

  const refetch = useCallback(() => {
    if (client !== null) forgetView(client, exactKey, slotKey);
    setAttempt((n) => n + 1);
  }, [client, exactKey, slotKey]);

  if (!enabled) {
    return { data: null, error: null, isLoading: false, isStale: false, gone: false, revision: null, refetch };
  }
  if (exact !== undefined) {
    const data = exact.data as T;
    return { data, error: null, isLoading: false, isStale: false, gone: isGonePayload(data), revision: exact.revision, refetch };
  }
  // Not keyed by locale: a language switch keeps showing the old payload instead of dropping to `null`.
  const lastGood = client !== null ? peekLastGoodView(client, requestKey) : undefined;
  const retained = {
    data: lastGood !== undefined ? (lastGood.data as T) : null,
    isStale: lastGood !== undefined,
    gone: false,
    revision: lastGood?.revision ?? null,
    refetch,
  };
  if (error !== null && !(isBusy && lastGood !== undefined)) return { ...retained, error, isLoading: false };
  return { ...retained, error: null, isLoading: client !== null };
}
