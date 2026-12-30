/**
 * Single authoritative `L10nStore` registry & unified locale-change dispatch
 * (`T-118` / `RC24-126`).
 *
 * Ensures web UI panels, shell hooks, audio chrome, and host adapters all read
 * from one authoritative `L10nStore` and receive deduplicated, ordered locale
 * updates (both via JS subscriptions and `LOCALE_CHANGE_EVENT`).
 */

import {
  DEFAULT_CATALOG_BASE_URL,
  DEFAULT_FALLBACK_LOCALE,
  L10nStore,
  PSEUDO_LOCALE,
  type LocaleLoader,
} from "./l10n.js";

/** Unified browser/host custom event emitted on authoritative locale switches. */
export const LOCALE_CHANGE_EVENT = "ttd:locale-change";

/** Immutable payload delivered to unified locale listeners and `LOCALE_CHANGE_EVENT`. */
export interface LocaleChangeDetail {
  readonly locale: string;
  readonly previousLocale: string;
  readonly backingLocale: string;
  readonly catalogReady: boolean;
  readonly revision: number;
}

export type UnifiedLocaleListener = (detail: LocaleChangeDetail) => void;

export interface DispatchLocaleOptions {
  readonly fetcher?: LocaleLoader;
  readonly syncDom?: boolean;
  readonly emitBrowserEvent?: boolean;
}

const DEFAULT_ENABLED_LOCALES = ["vi", "en", "zh_CN"] as const;

let sharedStore: L10nStore | null = null;
let detachStoreListener: (() => void) | null = null;
let lastKnownLocale = DEFAULT_FALLBACK_LOCALE;
let lastNotifiedKey = "";
let dispatchRevision = 0;
let dispatchSeq = 0;
let suppressForwardingDepth = 0;
const unifiedListeners = new Set<UnifiedLocaleListener>();

/**
 * Normalizes BCP-47 / raw locale strings (`"vi-VN"`, `"zh-Hans"`, `"en-US"`, `"en_PSEUDO"`)
 * to a canonical enabled locale code, clamping unknown tags to `fallback`.
 */
export function normalizeLocaleCode(
  raw: string | null | undefined,
  enabled: readonly string[] = DEFAULT_ENABLED_LOCALES,
  fallback: string = DEFAULT_FALLBACK_LOCALE,
): string {
  const trimmed = (raw ?? "").trim();
  if (trimmed.length === 0) {
    return fallback;
  }
  if (trimmed === PSEUDO_LOCALE) {
    return PSEUDO_LOCALE;
  }
  if (enabled.includes(trimmed)) {
    return trimmed;
  }
  const low = trimmed.toLowerCase().replace(/-/g, "_");
  if (low === "en_pseudo") {
    return PSEUDO_LOCALE;
  }
  if ((low === "vi" || low.startsWith("vi_")) && enabled.includes("vi")) {
    return "vi";
  }
  if ((low === "zh_tw" || low.startsWith("zh_hant")) && enabled.includes("zh_TW")) {
    return "zh_TW";
  }
  if ((low === "zh" || low.startsWith("zh_")) && enabled.includes("zh_CN")) {
    return "zh_CN";
  }
  if ((low === "en" || low.startsWith("en_")) && enabled.includes("en")) {
    return "en";
  }
  return fallback;
}

function buildDetail(store: L10nStore, previousLocale: string): LocaleChangeDetail {
  const locale = store.activeLocale();
  const backingLocale = store.backingLocale();
  return {
    locale,
    previousLocale,
    backingLocale,
    catalogReady: store.getCatalog(backingLocale) !== null,
    revision: dispatchRevision,
  };
}

function emitBrowserLocaleEvent(detail: LocaleChangeDetail): void {
  if (typeof window === "undefined" || typeof CustomEvent === "undefined") {
    return;
  }
  window.dispatchEvent(new CustomEvent<LocaleChangeDetail>(LOCALE_CHANGE_EVENT, { detail }));
}

function syncDocumentLocale(locale: string): void {
  if (typeof document === "undefined" || document.documentElement === null) {
    return;
  }
  if (document.documentElement.dataset.locale !== locale) {
    document.documentElement.dataset.locale = locale;
  }
}

function notifyUnified(store: L10nStore, emitEvent: boolean): LocaleChangeDetail {
  const nextLocale = store.activeLocale();
  const backingLocale = store.backingLocale();
  const ready = store.getCatalog(backingLocale) !== null;
  const dedupeKey = `${nextLocale}:${store.revision()}:${ready ? 1 : 0}`;
  const prev = lastKnownLocale;
  if (dedupeKey === lastNotifiedKey) {
    return buildDetail(store, prev);
  }
  lastNotifiedKey = dedupeKey;
  lastKnownLocale = nextLocale;
  dispatchRevision += 1;
  const detail = buildDetail(store, prev);
  for (const listener of unifiedListeners) {
    listener(detail);
  }
  if (emitEvent) {
    emitBrowserLocaleEvent(detail);
  }
  return detail;
}

function bindStore(store: L10nStore | null, preserveLastKnown: boolean = false): void {
  detachStoreListener?.();
  detachStoreListener = null;
  sharedStore = store;
  if (store !== null) {
    if (!preserveLastKnown) {
      lastKnownLocale = store.activeLocale();
    }
    detachStoreListener = store.onLocaleChange(() => {
      if (suppressForwardingDepth === 0) {
        dispatchSeq += 1;
        notifyUnified(store, true);
      }
    });
  }
}

/** Side-effect-free peek of the registered authoritative `L10nStore` (or `null` if not yet created). */
export function peekSharedL10nStore(): L10nStore | null {
  return sharedStore;
}

/** Returns (and lazily creates) the single authoritative `L10nStore` shared across web & host. */
export function getSharedL10nStore(): L10nStore {
  if (sharedStore === null) {
    bindStore(
      new L10nStore({
        enabledLocales: [...DEFAULT_ENABLED_LOCALES],
        defaultFallbackLocale: DEFAULT_FALLBACK_LOCALE,
        catalogBaseUrl: DEFAULT_CATALOG_BASE_URL,
      }),
    );
  }
  return sharedStore!;
}

/**
 * Registers the authoritative `L10nStore` instance (re-binding all unified locale listeners).
 * Passing `null` detaches the current store without discarding active subscribers.
 */
export function setSharedL10nStore(store: L10nStore | null): void {
  if (store === sharedStore) {
    return;
  }
  const prevLocale = sharedStore !== null ? sharedStore.activeLocale() : lastKnownLocale;
  dispatchSeq += 1;
  lastNotifiedKey = "";
  if (store === null) {
    bindStore(null);
    lastKnownLocale = prevLocale;
    return;
  }
  const localeChanged = store.activeLocale() !== prevLocale;
  bindStore(store, localeChanged);
  if (localeChanged) {
    lastKnownLocale = prevLocale;
    notifyUnified(store, false);
  }
}

/** Returns the monotonic unified locale dispatch revision (usable with `useSyncExternalStore`). */
export function getLocaleRevision(): number {
  return dispatchRevision;
}

/** Subscribes to unified locale switches on the authoritative `L10nStore`. */
export function subscribeLocaleChange(listener: UnifiedLocaleListener): () => void {
  unifiedListeners.add(listener);
  return () => {
    unifiedListeners.delete(listener);
  };
}

function commitSyncOnStore(
  store: L10nStore,
  target: string,
  options: Omit<DispatchLocaleOptions, "fetcher">,
): LocaleChangeDetail {
  suppressForwardingDepth += 1;
  try {
    store.setLocale(target);
  } finally {
    suppressForwardingDepth -= 1;
  }
  if (options.syncDom === true) {
    syncDocumentLocale(store.activeLocale());
  }
  return notifyUnified(store, options.emitBrowserEvent ?? true);
}

/** Synchronously switches the authoritative `L10nStore` and dispatches unified locale notifications. */
export function dispatchLocaleChangeSync(
  locale: string,
  options: Omit<DispatchLocaleOptions, "fetcher"> = {},
): LocaleChangeDetail {
  const store = getSharedL10nStore();
  dispatchSeq += 1;
  const normalized = normalizeLocaleCode(locale, store.enabledLocales(true), store.fallbackLocale());
  return commitSyncOnStore(store, normalized, options);
}

/**
 * Atomically loads the backing `.po` catalog and switches the single authoritative `L10nStore`,
 * syncing DOM `data-locale` (when `syncDom` is true) and emitting `LOCALE_CHANGE_EVENT`.
 */
export async function dispatchLocaleChange(
  locale: string,
  options: DispatchLocaleOptions = {},
): Promise<LocaleChangeDetail> {
  const store = getSharedL10nStore();
  const seq = ++dispatchSeq;
  const storeGen = store.switchGeneration();
  const fallback = store.fallbackLocale();
  const normalized = normalizeLocaleCode(locale, store.enabledLocales(true), fallback);
  const backing = normalized === PSEUDO_LOCALE ? fallback : normalized;
  let commitTarget = normalized;
  try {
    if (store.getCatalog(backing) === null) {
      await store.loadLocale(backing, options.fetcher);
    }
  } catch {
    commitTarget = normalized === PSEUDO_LOCALE ? PSEUDO_LOCALE : fallback;
  }
  if (seq !== dispatchSeq || store !== sharedStore || store.switchGeneration() !== storeGen) {
    return buildDetail(sharedStore ?? store, lastKnownLocale);
  }
  return commitSyncOnStore(store, commitTarget, options);
}

/** Resets shared locale dispatch state and detaches the singleton store (for tests & teardown). */
export function resetSharedL10nStore(): void {
  detachStoreListener?.();
  detachStoreListener = null;
  sharedStore = null;
  dispatchSeq += 1;
  lastKnownLocale = DEFAULT_FALLBACK_LOCALE;
  lastNotifiedKey = "";
  dispatchRevision = 0;
  suppressForwardingDepth = 0;
  unifiedListeners.clear();
}
