/**
 * Per-client view store behind `useView`: keyed subscribers, shared single-flight fetch + decode,
 * and revision-scoped invalidation. Lookups are pure so they are safe during render; entries are only
 * dropped by `invalidateViewStore` / `clearViewStore`, by LRU bounds on write, or by an explicit retry.
 */

import type { CommandEnvelope, Reply, SimError } from "@ttd/bridge-types";
import type { PostOptions, SimErrorWithDomain } from "./port_protocol.js";
import {
  INITIAL_REVISIONS, advanceRevisions, isAffectedByBump, revisionKeyFor,
  type RevisionBump, type RevisionScope, type RevisionVector,
} from "./use_view_revisions.js";

const MAX_CACHE_ENTRIES = 64;

/** Retries of a transient failure before it is reported to the caller. */
export const MAX_VIEW_RETRIES = 3;
const TIMEOUT_RETRY_DELAY_MS = 300;
const BUSY_RETRY_DELAY_MS = 150;

/** Minimal client contract required by `useView` (satisfied by `GameClient` and `PortGameClient`). */
export interface ViewClient {
  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply>;
}

export interface ViewCacheEntry {
  readonly data: unknown;
  readonly revision: number;
  readonly deps: readonly RevisionScope[];
}

interface ErrorCacheEntry {
  readonly error: SimError;
  readonly deps: readonly RevisionScope[];
}

/** Outcome of one shared fetch; `error` is null on success, `stale` when a newer revision superseded it. */
export interface ViewFlightOutcome {
  readonly error: SimError | null;
  readonly stale: boolean;
}

interface InFlightEntry {
  readonly promise: Promise<ViewFlightOutcome>;
  readonly controller: AbortController;
  refs: number;
}

interface ClientCache {
  readonly exact: Map<string, ViewCacheEntry>;
  readonly lastGood: Map<string, ViewCacheEntry>;
  readonly errors: Map<string, ErrorCacheEntry>;
  readonly inFlight: Map<string, InFlightEntry>;
  readonly listeners: Map<string, Map<() => void, readonly RevisionScope[]>>;
}

const clientCaches = new WeakMap<ViewClient, ClientCache>();
/** Caches holding entries or subscribers; lets invalidation reach them without retaining idle clients. */
const activeCaches = new Set<ClientCache>();
let revisions: RevisionVector = INITIAL_REVISIONS;

function ensureCache(client: ViewClient): ClientCache {
  let cache = clientCaches.get(client);
  if (cache === undefined) {
    cache = { exact: new Map(), lastGood: new Map(), errors: new Map(), inFlight: new Map(), listeners: new Map() };
    clientCaches.set(client, cache);
  }
  activeCaches.add(cache);
  return cache;
}

function setBounded<V>(map: Map<string, V>, key: string, value: V): void {
  map.delete(key);
  map.set(key, value);
  while (map.size > MAX_CACHE_ENTRIES) {
    const oldest = map.keys().next();
    if (oldest.done) break;
    map.delete(oldest.value);
  }
}

function notifySlot(cache: ClientCache, slotKey: string): void {
  for (const listener of [...(cache.listeners.get(slotKey)?.keys() ?? [])]) listener();
}

function releaseIfIdle(cache: ClientCache): void {
  if (cache.exact.size + cache.lastGood.size + cache.errors.size + cache.inFlight.size + cache.listeners.size === 0) {
    activeCaches.delete(cache);
  }
}

/** Number of client caches the store still holds on to (diagnostics: idle clients must not add up). */
export function countActiveViewCaches(): number {
  return activeCaches.size;
}

function notifyBump(scope: RevisionBump): void {
  const affected = new Set<() => void>();
  for (const cache of activeCaches) {
    for (const slot of cache.listeners.values()) {
      for (const [listener, deps] of slot) if (isAffectedByBump(deps, scope)) affected.add(listener);
    }
  }
  for (const cache of [...activeCaches]) releaseIfIdle(cache);
  for (const listener of affected) listener();
}

/** Drops entries that read `scope`, keeps last-good snapshots, and wakes only the affected subscribers. */
export function invalidateViewStore(scope: RevisionBump): void {
  revisions = advanceRevisions(revisions, scope);
  for (const cache of activeCaches) {
    for (const map of [cache.exact, cache.errors]) {
      for (const [key, entry] of map) if (isAffectedByBump(entry.deps, scope)) map.delete(key);
    }
  }
  notifyBump(scope);
}

/** Drops every entry including last-good snapshots (the world was replaced). */
export function clearViewStore(): void {
  revisions = advanceRevisions(revisions, "all");
  for (const cache of activeCaches) {
    cache.exact.clear();
    cache.lastGood.clear();
    cache.errors.clear();
  }
  notifyBump("all");
}

/** Cache-key fragment for the revisions a view currently depends on. */
export function currentViewRevisionKey(deps: readonly RevisionScope[]): string {
  return revisionKeyFor(revisions, deps);
}

/** Subscribes to one `(client, slotKey)`; other slots and unrelated revision bumps never call `listener`. */
export function subscribeViewSlot(
  client: ViewClient,
  slotKey: string,
  deps: readonly RevisionScope[],
  listener: () => void,
): () => void {
  const cache = ensureCache(client);
  let slot = cache.listeners.get(slotKey);
  if (slot === undefined) {
    slot = new Map();
    cache.listeners.set(slotKey, slot);
  }
  slot.set(listener, deps);
  return () => {
    const current = cache.listeners.get(slotKey);
    current?.delete(listener);
    if (current?.size === 0) cache.listeners.delete(slotKey);
    releaseIfIdle(cache);
  };
}

export function peekExactView(client: ViewClient, exactKey: string): ViewCacheEntry | undefined {
  return clientCaches.get(client)?.exact.get(exactKey);
}

export function peekLastGoodView(client: ViewClient, lastGoodKey: string): ViewCacheEntry | undefined {
  return clientCaches.get(client)?.lastGood.get(lastGoodKey);
}

export function peekViewError(client: ViewClient, exactKey: string): SimError | null {
  return clientCaches.get(client)?.errors.get(exactKey)?.error ?? null;
}

/** Forgets the exact entry and error of one view so the next render fetches it again. */
export function forgetView(client: ViewClient, exactKey: string, slotKey: string): void {
  const cache = clientCaches.get(client);
  if (cache === undefined) return;
  const hadEntry = cache.exact.delete(exactKey);
  if (cache.errors.delete(exactKey) || hadEntry) notifySlot(cache, slotKey);
}

export function isGonePayload(data: unknown): boolean {
  return typeof data === "object" && data !== null && "gone" in data && data.gone === true;
}

/** True when a failed view reply is transient (`busy` or `domainCode === "timeout"`) and should retry (`W22-WEB-P1-02`). */
export function isTransientViewError(error: SimError): boolean {
  return error.code === "busy" || (error as SimErrorWithDomain).domainCode === "timeout";
}

/** True when a failed view reply may be cached in `errorByKey` for the revision (never poisons on `timeout`, `W22-WEB-P1-02`). */
export function shouldCacheViewError(error: SimError, retryCount: number): boolean {
  if ((error as SimErrorWithDomain).domainCode === "timeout") return false;
  if (error.code === "busy") return retryCount >= MAX_VIEW_RETRIES;
  return true;
}

export interface ViewFlightRequest {
  readonly client: ViewClient;
  readonly exactKey: string;
  readonly slotKey: string;
  /** Key of the last-good snapshot, shared by all locales of one request; defaults to `slotKey`. */
  readonly lastGoodKey?: string;
  readonly deps: readonly RevisionScope[];
  readonly request: CommandEnvelope;
  readonly decode: (payloadJson: string) => unknown;
}

function toFault(err: unknown): SimError {
  return { code: "sim_fault", message: err instanceof Error ? err.message : String(err) };
}

function delay(ms: number, signal: AbortSignal): Promise<void> {
  return new Promise((resolve) => {
    if (signal.aborted) { resolve(); return; }
    const done = (): void => {
      clearTimeout(timer);
      signal.removeEventListener("abort", done);
      resolve();
    };
    const timer = setTimeout(done, ms);
    signal.addEventListener("abort", done, { once: true });
  });
}

async function runFlight(cache: ClientCache, req: ViewFlightRequest, signal: AbortSignal): Promise<ViewFlightOutcome> {
  const startKey = currentViewRevisionKey(req.deps);
  const lastGoodKey = req.lastGoodKey ?? req.slotKey;
  const isStale = (): boolean => signal.aborted || currentViewRevisionKey(req.deps) !== startKey;
  for (let retryCount = 0; ; retryCount += 1) {
    let error: SimError;
    try {
      const reply = await req.client.post(req.request, { signal });
      if (isStale()) return { error: null, stale: true };
      if (reply.ok) {
        const data = req.decode(reply.payloadJson);
        const entry: ViewCacheEntry = { data, revision: reply.revision, deps: req.deps };
        cache.errors.delete(req.exactKey);
        setBounded(cache.exact, req.exactKey, entry);
        if (isGonePayload(data)) cache.lastGood.delete(lastGoodKey);
        else setBounded(cache.lastGood, lastGoodKey, entry);
        notifySlot(cache, req.slotKey);
        return { error: null, stale: false };
      }
      error = reply.error;
    } catch (err: unknown) {
      if (isStale()) return { error: null, stale: true };
      error = toFault(err);
    }
    if (isTransientViewError(error) && retryCount < MAX_VIEW_RETRIES) {
      const isTimeout = (error as SimErrorWithDomain).domainCode === "timeout";
      await delay(isTimeout ? TIMEOUT_RETRY_DELAY_MS : BUSY_RETRY_DELAY_MS, signal);
      if (isStale()) return { error: null, stale: true };
      continue;
    }
    if (shouldCacheViewError(error, retryCount)) {
      setBounded(cache.errors, req.exactKey, { error, deps: req.deps });
      notifySlot(cache, req.slotKey);
    }
    return { error, stale: false };
  }
}

/**
 * Joins (or starts) the single shared fetch for `exactKey`. The request is aborted once every caller has
 * released it; the check is deferred one microtask so a StrictMode remount rejoins instead of refetching.
 */
export function joinViewFlight(req: ViewFlightRequest): { readonly outcome: Promise<ViewFlightOutcome>; readonly release: () => void } {
  const cache = ensureCache(req.client);
  let flight = cache.inFlight.get(req.exactKey);
  if (flight === undefined) {
    const controller = new AbortController();
    const started: InFlightEntry = { promise: runFlight(cache, req, controller.signal), controller, refs: 0 };
    flight = started;
    cache.inFlight.set(req.exactKey, started);
    void started.promise.finally(() => {
      if (cache.inFlight.get(req.exactKey) === started) cache.inFlight.delete(req.exactKey);
      releaseIfIdle(cache);
    });
  }
  const joined = flight;
  joined.refs += 1;
  let released = false;
  return {
    outcome: joined.promise,
    release: () => {
      if (released) return;
      released = true;
      joined.refs -= 1;
      queueMicrotask(() => {
        if (joined.refs > 0 || cache.inFlight.get(req.exactKey) !== joined) return;
        cache.inFlight.delete(req.exactKey);
        joined.controller.abort();
        releaseIfIdle(cache);
      });
    },
  };
}
