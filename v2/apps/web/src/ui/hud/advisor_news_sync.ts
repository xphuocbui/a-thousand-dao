/**
 * Authoritative, zero-extra-RPC News unread badge state & event bridge (`T-109`).
 *
 * Computes live unread counts directly from `WorldSummaryView.event_count` deltas or
 * authoritative `NewsView.unread_ids` pushes, syncing across HUD chrome via a typed
 * `NEWS_UNREAD_SYNC_EVENT` (`ttd:news-unread-sync`) without firing duplicate RPCs.
 */

export const NEWS_UNREAD_SYNC_EVENT = "ttd:news-unread-sync" as const;

export interface NewsUnreadSyncDetail {
  readonly unreadCount: number;
  readonly eventCount: number;
  readonly source: "summary" | "authoritative" | "read" | "reset";
}

export type NewsUnreadListener = (detail: NewsUnreadSyncDetail) => void;

interface NewsUnreadState {
  seenEventCount: number | null;
  lastEventCount: number;
  lastResetNonce: number;
  authoritativeCount: number | null;
  unreadCount: number;
}

const state: NewsUnreadState = {
  seenEventCount: null,
  lastEventCount: 0,
  lastResetNonce: 0,
  authoritativeCount: null,
  unreadCount: 0,
};

const listeners = new Set<NewsUnreadListener>();
let windowBridgeAttached = false;
const bridgedEvents = new WeakSet<Event>();

function clampCount(raw: number): number {
  if (!Number.isFinite(raw) || raw <= 0) return 0;
  return Math.trunc(raw);
}

function notify(source: NewsUnreadSyncDetail["source"], dispatchBrowser = true): NewsUnreadSyncDetail {
  const detail: NewsUnreadSyncDetail = {
    unreadCount: state.unreadCount,
    eventCount: state.lastEventCount,
    source,
  };
  for (const fn of Array.from(listeners)) fn(detail);
  if (dispatchBrowser && typeof window !== "undefined" && typeof CustomEvent !== "undefined") {
    const ev = new CustomEvent<NewsUnreadSyncDetail>(NEWS_UNREAD_SYNC_EVENT, { detail });
    bridgedEvents.add(ev);
    window.dispatchEvent(ev);
  }
  return detail;
}

function ensureWindowBridge(): void {
  if (windowBridgeAttached || typeof window === "undefined") return;
  windowBridgeAttached = true;
  window.addEventListener(NEWS_UNREAD_SYNC_EVENT, (ev: Event) => {
    if (bridgedEvents.has(ev)) return;
    const raw = "detail" in ev ? (ev as CustomEvent<unknown>).detail : null;
    if (typeof raw !== "object" || raw === null) return;
    const rec = raw as Partial<NewsUnreadSyncDetail>;
    if (typeof rec.unreadCount !== "number") return;
    const nextUnread = clampCount(rec.unreadCount);
    const nextEvent = typeof rec.eventCount === "number" ? clampCount(rec.eventCount) : state.lastEventCount;
    if (nextUnread === state.unreadCount && nextEvent === state.lastEventCount) return;
    state.unreadCount = nextUnread;
    state.lastEventCount = nextEvent;
    state.authoritativeCount = nextUnread;
    notify(rec.source ?? "authoritative", false);
  });
}

/** Returns the current synchronized News unread count (`>= 0`). */
export function getNewsUnreadCount(): number {
  return state.unreadCount;
}

/** Subscribes to live News unread count updates (compatible with `useSyncExternalStore`). */
export function subscribeNewsUnread(listener: NewsUnreadListener): () => void {
  ensureWindowBridge();
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

/**
 * Syncs unread News count directly from `WorldSummaryView.event_count` with ZERO extra RPCs.
 * Captures the first loaded `event_count` as baseline so fresh loads start at `0`, and resets cleanly on world switch.
 */
export function syncNewsUnreadFromSummary(
  eventCount: number,
  worldLoaded: boolean,
  worldResetNonce = 0,
): number {
  const safeEvents = clampCount(eventCount);
  if (!worldLoaded) {
    if (state.unreadCount !== 0 || state.seenEventCount !== null) {
      state.seenEventCount = null;
      state.lastEventCount = 0;
      state.authoritativeCount = null;
      state.unreadCount = 0;
      notify("reset");
    }
    return 0;
  }
  if (worldResetNonce !== state.lastResetNonce) {
    state.lastResetNonce = worldResetNonce;
    state.seenEventCount = safeEvents;
    state.lastEventCount = safeEvents;
    state.authoritativeCount = null;
    state.unreadCount = 0;
    notify("reset");
    return 0;
  }
  if (state.seenEventCount === null || safeEvents < state.seenEventCount) {
    state.seenEventCount = safeEvents;
    state.lastEventCount = safeEvents;
    if (state.authoritativeCount === null && state.unreadCount !== 0) {
      state.unreadCount = 0;
      notify("summary");
    }
    return state.unreadCount;
  }
  if (safeEvents > state.lastEventCount) {
    // New simulation events arrived since the last summary tick: clear stale read override and advance delta.
    const delta = safeEvents - state.lastEventCount;
    state.lastEventCount = safeEvents;
    const nextUnread =
      state.authoritativeCount !== null
        ? state.authoritativeCount + delta
        : Math.max(0, safeEvents - state.seenEventCount);
    state.authoritativeCount = null;
    if (nextUnread !== state.unreadCount) {
      state.unreadCount = nextUnread;
      notify("summary");
    }
    return state.unreadCount;
  }
  state.lastEventCount = safeEvents;
  return state.unreadCount;
}

/** Publishes an authoritative unread count (for example from `NewsView.unread_ids.length`). */
export function publishAuthoritativeNewsUnread(unreadCount: number, eventCount?: number): number {
  const nextUnread = clampCount(unreadCount);
  if (eventCount !== undefined) {
    state.lastEventCount = clampCount(eventCount);
    state.seenEventCount = Math.max(0, state.lastEventCount - nextUnread);
  }
  state.authoritativeCount = nextUnread;
  if (state.unreadCount !== nextUnread) {
    state.unreadCount = nextUnread;
    notify("authoritative");
  }
  return state.unreadCount;
}

/** Marks all currently delivered News entries as read, clearing the badge immediately. */
export function markNewsUnreadRead(currentEventCount?: number): void {
  if (currentEventCount !== undefined) {
    state.lastEventCount = clampCount(currentEventCount);
  }
  state.seenEventCount = state.lastEventCount;
  state.authoritativeCount = 0;
  if (state.unreadCount !== 0) {
    state.unreadCount = 0;
    notify("read");
  }
}

/** Formats an unread count pill cleanly (`""` for 0, `"N"`, or `"99+"` / `"9+"`). */
export function formatNewsUnreadBadge(count: number, cap = 99): string {
  const n = clampCount(count);
  if (n <= 0) return "";
  return n > cap ? `${cap}+` : String(n);
}

/** Resets module state for deterministic unit tests. */
export function resetNewsUnreadState(): void {
  state.seenEventCount = null;
  state.lastEventCount = 0;
  state.lastResetNonce = 0;
  state.authoritativeCount = null;
  state.unreadCount = 0;
  listeners.clear();
}
