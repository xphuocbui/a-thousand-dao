/**
 * Shared live runtime bridge for auto-registered `WindowHost` side panels.
 *
 * Routes every `ViewReq` and `Command` through the single shared `PortGameClient`
 * / `useWorldSession.postCommand` queue (ZERO duplicate WASM Worker spawns!),
 * preserves `domainCode` + `en_PSEUDO`, bounds tooltip caching with in-flight dedup,
 * and tracks `worldResetEpoch` so stale previous-world query data is never returned.
 */

import { useCallback, useEffect, useState, useSyncExternalStore } from "react";
import type {
  Command,
  TooltipView,
  ViewReq,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import type { PortGameClient, SimErrorWithDomain } from "../../client/port_protocol.js";
import { L10nStore, PSEUDO_LOCALE, setDefaultUiL10nStore, trUiText } from "../../l10n/index.js";
import { patchPersistedSettings } from "../settings/settings_helpers.js";
import type { UiLang } from "./panel_styles.js";
import {
  clearAllPendingWindowNav, clearAllWindowRuntimeCaches, clearInFlightTooltip,
  clearWindowRevisionCaches, deleteCachedWindowView, deletePendingWindowNav,
  getCachedTooltipEntry, getCachedWindowView, getInFlightTooltip,
  getPendingWindowSection, getPendingWindowSubject, hasCachedWindowView,
  setBoundedWindowView, setCachedTooltipEntry, setInFlightTooltip, setPendingWindowNav,
} from "./window_cache.js";
import {
  closeActiveWindowPanel, formatUserCommandError, inferWindowKindForEntity,
  isUsableCatalogLabel, jumpToProvinceTile, makeQueryCacheKey, makeTooltipCacheKey,
  makeWindowEnvelope, normalizeWindowSubject, parseWindowWireReply, readDomLocaleRaw,
  readDomUiLang, toWindowWireLocale, wireReplyToCommandResult, type WindowCommandResult,
} from "./window_runtime_helpers.js";

export {
  bindFullScreenControls, bindRefiningEscHandler, clearPostDeathSuccession,
  closeActiveFullScreen, isActiveFullScreenLocked, syncFullScreenBackVisible,
  tryUnwindRefiningEsc, type FullScreenControlsBinding, type RefiningEscHandler,
} from "./full_screen_bridge.js";
export {
  closeActiveWindowPanel, formatUserCommandError, inferWindowKindForEntity,
  jumpToProvinceTile, type WindowCommandResult,
};

/** Options controlling client acquisition in `window_runtime.ts`. */
export interface WindowClientOptions {
  readonly autoImportWorld?: boolean;
}

/** Binding supplied by `useWorldSession` connecting panels to the sole `PortGameClient`. */
export interface SharedSessionBinding {
  readonly ensureClient: (options?: WindowClientOptions) => Promise<PortGameClient>;
  readonly bumpRevision: () => void;
  readonly postCommand?: (command: Command) => Promise<WireReply>;
}

export interface WindowQueryState<T> {
  readonly data: T | null;
  readonly error: string | null;
  readonly loading: boolean;
  readonly refetch: () => void;
}

const l10nStore = new L10nStore({
  enabledLocales: ["vi", "en", "zh_CN"],
  defaultFallbackLocale: "en",
  catalogBaseUrl: "/assets/l10n/ui",
});
setDefaultUiL10nStore(l10nStore);

let sharedBinding: SharedSessionBinding | null = null;
let sharedNavHandler: ((kind: string, subject: string, section: string) => void) | null = null;
const bindingWaiters = new Set<(b: SharedSessionBinding) => void>();
let clientInstance: PortGameClient | null = null;
let bootstrapPromise: Promise<PortGameClient> | null = null;
let revisionCounter = 0;
let worldResetEpoch = 0;
let runtimeVersion = 0;
let cachedEpochSnapshot: { readonly revision: number; readonly worldResetEpoch: number } = {
  revision: 0,
  worldResetEpoch: 0,
};
let activeLocaleCode: UiLang = "en";
let activeRawLocale: string = "en";
let observerInstalled = false;
let clickResetInstalled = false;
let inNavigateCall = false;

const listeners = new Set<() => void>();

/** Registers the shell's direct navigation router (preserves per-frame `subject`/`section` in history). */
export function bindWindowNavigation(
  handler: ((kind: string, subject: string, section: string) => void) | null,
): void {
  sharedNavHandler = handler;
}

/** Returns true while a shell router is bound; it may still refuse a navigation behind a blocking surface. */
export function hasWindowNavigationHandler(): boolean { return sharedNavHandler !== null; }

/** Binds the single app-wide `PortGameClient` owner (`useWorldSession`) into `window_runtime`. */
export function bindSharedSession(binding: SharedSessionBinding): void {
  sharedBinding = binding;
  clientInstance = null;
  bootstrapPromise = null;
  clearAllWindowRuntimeCaches();
  worldResetEpoch += 1;
  revisionCounter += 1;
  for (const resolve of bindingWaiters) resolve(binding);
  bindingWaiters.clear();
  emit();
}

function waitForBinding(): Promise<SharedSessionBinding> {
  if (sharedBinding !== null) {
    return Promise.resolve(sharedBinding);
  }
  return new Promise<SharedSessionBinding>((resolve) => {
    bindingWaiters.add(resolve);
  });
}

function emit(): void {
  runtimeVersion += 1;
  if (
    cachedEpochSnapshot.revision !== revisionCounter ||
    cachedEpochSnapshot.worldResetEpoch !== worldResetEpoch
  ) {
    cachedEpochSnapshot = { revision: revisionCounter, worldResetEpoch };
  }
  for (const listener of listeners) {
    listener();
  }
}

function getEpochSnapshot(): { readonly revision: number; readonly worldResetEpoch: number } {
  return cachedEpochSnapshot;
}

/** Returns the live `(revision, worldResetEpoch)` snapshot outside React (`IC-W14-M4-INT-05`). */
export function getWindowRuntimeEpoch(): { readonly revision: number; readonly worldResetEpoch: number } {
  return cachedEpochSnapshot;
}

/**
 * External-store hook exposing `(revision, worldResetEpoch)` inside both `<SimSessionProvider>`
 * and standalone E2E roots so paginated panels reliably invalidate across world resets (`IC-W14-M4-INT-05`).
 */
export function useWindowRuntimeEpoch(): { readonly revision: number; readonly worldResetEpoch: number } {
  return useSyncExternalStore(subscribe, getEpochSnapshot, getEpochSnapshot);
}

function subscribe(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

function getVersion(): number {
  return runtimeVersion;
}

function syncLocaleFromDom(): void {
  const raw = readDomLocaleRaw();
  const next = readDomUiLang();
  const storeLocale = raw === PSEUDO_LOCALE ? PSEUDO_LOCALE : next;
  if (raw === activeRawLocale && next === activeLocaleCode && l10nStore.activeLocale() === storeLocale) {
    return;
  }
  activeRawLocale = raw;
  activeLocaleCode = next;
  void l10nStore
    .loadLocale(storeLocale)
    .catch(() => undefined)
    .finally(() => {
      l10nStore.setLocale(activeRawLocale === PSEUDO_LOCALE ? PSEUDO_LOCALE : activeLocaleCode);
      emit();
    });
}

function installLauncherClickReset(): void {
  if (clickResetInstalled || typeof document === "undefined") {
    return;
  }
  clickResetInstalled = true;
  document.addEventListener(
    "click",
    (ev: MouseEvent) => {
      if (inNavigateCall || !(ev.target instanceof Element)) {
        return;
      }
      const portraitBtn = ev.target.closest('[data-testid="player-portrait-dock"]');
      if (portraitBtn !== null) {
        if (deletePendingWindowNav("character")) {
          emit();
        }
        return;
      }
      const launcherBtn = ev.target.closest<HTMLElement>('[data-testid^="btn-open-window-"]');
      const testId = launcherBtn?.getAttribute("data-testid") ?? "";
      if (testId.startsWith("btn-open-window-")) {
        const kind = testId.slice("btn-open-window-".length).trim();
        if (kind.length > 0 && deletePendingWindowNav(kind)) {
          emit();
        }
      }
    },
    { capture: true },
  );
}

function installLocaleObserver(): void {
  installLauncherClickReset();
  if (observerInstalled || typeof document === "undefined" || typeof MutationObserver === "undefined") {
    return;
  }
  observerInstalled = true;
  activeRawLocale = readDomLocaleRaw();
  activeLocaleCode = readDomUiLang();
  const targetStoreLocale = activeRawLocale === PSEUDO_LOCALE ? PSEUDO_LOCALE : activeLocaleCode;
  void l10nStore.loadLocale("en").catch(() => undefined).finally(() => emit());
  if (targetStoreLocale !== "en") {
    void l10nStore.loadLocale(targetStoreLocale).catch(() => undefined).finally(() => emit());
  }
  l10nStore.setLocale(targetStoreLocale);
  const observer = new MutationObserver(() => {
    syncLocaleFromDom();
  });
  observer.observe(document.documentElement, {
    attributes: true,
    subtree: true,
    attributeFilter: ["data-locale"],
  });
}

/** Clears all window caches and pending navigation subjects on world replace / reset. */
export function resetWindowRuntimeState(): void {
  clearAllWindowRuntimeCaches();
  worldResetEpoch += 1;
  revisionCounter += 1;
  emit();
}

/** Invalidates cached window views/tooltips and advances `revisionCounter` for all open panels. */
export function notifyWindowRuntimeRevision(): void {
  clearWindowRevisionCaches();
  revisionCounter += 1;
  emit();
}

/** Awaits the single shared `SimHost` client bound by `useWorldSession` (never auto-imports Y200 unless opted in). */
export async function ensureWindowClient(
  options?: WindowClientOptions,
): Promise<PortGameClient> {
  installLocaleObserver();
  if (clientInstance !== null && clientInstance.isDisposed) {
    clientInstance = null;
  }
  if (clientInstance !== null) {
    return clientInstance;
  }
  if (options?.autoImportWorld !== true) {
    const binding = await waitForBinding();
    return binding.ensureClient({ autoImportWorld: false });
  }
  if (bootstrapPromise !== null) {
    return bootstrapPromise;
  }
  let promise: Promise<PortGameClient> | null = null;
  promise = (async () => {
    try {
      const binding = await waitForBinding();
      const client = await binding.ensureClient({ autoImportWorld: true });
      clientInstance = client.isDisposed ? null : client;
      revisionCounter += 1;
      emit();
      return client;
    } catch (err: unknown) {
      emit();
      throw err;
    } finally {
      if (bootstrapPromise === promise) {
        bootstrapPromise = null;
      }
    }
  })();
  bootstrapPromise = promise;
  return promise;
}

/** Resolves a Tier-1 catalog label checking the active locale strictly before inline fallbacks. */
export function tLabel(key: string, enFallback: string, viFallback: string, zhFallback?: string): string {
  const exact = l10nStore.tExact(key);
  if (isUsableCatalogLabel(exact)) {
    return exact;
  }
  if (activeLocaleCode === "en" || activeLocaleCode === PSEUDO_LOCALE) {
    const out = l10nStore.t(key);
    if (isUsableCatalogLabel(out)) {
      return out;
    }
  }
  return trUiText(activeLocaleCode, enFallback, viFallback, zhFallback, l10nStore);
}

/** Hook returning the live synced UI language (`en`, `vi`, `zh_CN`, or `en_PSEUDO`). */
export function useWindowLocale(): UiLang {
  useSyncExternalStore(subscribe, getVersion, getVersion);
  useEffect(() => {
    installLocaleObserver();
    syncLocaleFromDom();
  }, []);
  return activeLocaleCode;
}

/** Returns the live `L10nStore` shared by window panels. */
export function getWindowL10n(): L10nStore {
  return l10nStore;
}

function makeCodedViewError(message: string, errorCode: string): Error & { readonly errorCode: string } {
  const err = new Error(message) as Error & { errorCode: string };
  err.errorCode = errorCode;
  return err;
}

/** Queries a live `ViewReq` from the shared `SimHost` worker. */
export async function fetchWindowView<T extends WireReply>(
  view: ViewReq,
  options?: WindowClientOptions,
): Promise<T> {
  const client = await ensureWindowClient(options);
  const req: WireRequest = {
    kind: "view",
    view,
    locale: toWindowWireLocale(activeRawLocale),
  };
  const reply = await client.post(makeWindowEnvelope(req, activeRawLocale), { timeoutMs: 30_000 });
  if (!reply.ok) {
    const errWithDomain = reply.error as SimErrorWithDomain;
    throw makeCodedViewError(errWithDomain.message, errWithDomain.domainCode ?? errWithDomain.code);
  }
  const parsed = parseWindowWireReply(reply.payloadJson);
  if (parsed.kind === "error") {
    throw makeCodedViewError(parsed.error.message, parsed.error.code);
  }
  if (parsed.kind === "sim_fault") {
    throw makeCodedViewError(parsed.reason, "sim_fault");
  }
  return parsed as T;
}

/** Fetches and caches a live `TooltipView` with bounded LRU capacity and in-flight dedup. */
export async function fetchWindowTooltip(key: string): Promise<TooltipView | null> {
  const cleanKey = key.trim();
  if (cleanKey.length === 0) {
    return null;
  }
  const cacheKey = makeTooltipCacheKey(worldResetEpoch, revisionCounter, activeRawLocale, cleanKey);
  const cached = getCachedTooltipEntry(cacheKey);
  if (cached !== undefined) {
    return cached;
  }
  const existingFlight = getInFlightTooltip(cacheKey);
  if (existingFlight !== undefined) {
    return existingFlight;
  }
  let flight: Promise<TooltipView | null> | null = null;
  flight = (async (): Promise<TooltipView | null> => {
    try {
      const reply = await fetchWindowView<Extract<WireReply, { kind: "tooltip_detail" }>>({
        kind: "tooltip_detail",
        key: cleanKey,
      });
      setCachedTooltipEntry(cacheKey, reply);
      return reply;
    } catch {
      return null;
    } finally {
      if (flight !== null) {
        clearInFlightTooltip(cacheKey, flight);
      }
    }
  })();
  setInFlightTooltip(cacheKey, flight);
  return flight;
}

/** Reads a cached tooltip synchronously if already loaded for the current world/revision/locale. */
export function getCachedWindowTooltip(key: string): TooltipView | null {
  return getCachedTooltipEntry(makeTooltipCacheKey(worldResetEpoch, revisionCounter, activeRawLocale, key)) ?? null;
}

/**
 * Dispatches a live `Command` through `useWorldSession`'s serialized queue when bound
 * (preserving `WORLD_REPLACE_COMMANDS` resets and `domainCode` error codes).
 */
export async function dispatchWindowCommand(command: Command): Promise<WindowCommandResult> {
  try {
    if (sharedBinding?.postCommand !== undefined) {
      const parsed = await sharedBinding.postCommand(command);
      const result = wireReplyToCommandResult(parsed);
      if (result.ok && command.kind === "update_settings") {
        void patchPersistedSettings(parsed.kind === "settings" ? parsed : command.settings);
      }
      return result;
    }
    const client = await ensureWindowClient();
    const req: WireRequest = {
      kind: "command",
      command,
      locale: toWindowWireLocale(activeRawLocale),
    };
    const reply = await client.post(makeWindowEnvelope(req, activeRawLocale), { timeoutMs: 30_000 });
    if (!reply.ok) {
      const errWithDomain = reply.error as SimErrorWithDomain;
      return {
        ok: false,
        message: errWithDomain.message,
        errorCode: errWithDomain.domainCode ?? errWithDomain.code,
      };
    }
    const parsed = parseWindowWireReply(reply.payloadJson);
    const result = wireReplyToCommandResult(parsed);
    if (result.ok) {
      if (command.kind === "update_settings") {
        void patchPersistedSettings(parsed.kind === "settings" ? parsed : command.settings);
      }
      if (sharedBinding !== null) {
        sharedBinding.bumpRevision();
      } else {
        notifyWindowRuntimeRevision();
      }
    }
    return result;
  } catch (err: unknown) {
    return {
      ok: false,
      message: err instanceof Error ? err.message : String(err),
      errorCode: "sim_fault",
    };
  }
}

/** React hook loading a live `SimHost` view keyed by `(worldResetEpoch, requestKey, viewKey)`. */
export function useWindowQuery<T extends WireReply>(
  requestKey: string,
  view: ViewReq,
  enabled = true,
): WindowQueryState<T> {
  useSyncExternalStore(subscribe, getVersion, getVersion);
  const [nonce, setNonce] = useState(0);
  const viewKey = JSON.stringify(view);
  const epoch = worldResetEpoch;
  const cacheKey = makeQueryCacheKey(epoch, revisionCounter, activeRawLocale, requestKey, viewKey, nonce);
  const [state, setState] = useState<{
    readonly epoch: number;
    readonly key: string;
    readonly reqKey: string;
    readonly viewKey: string;
    readonly data: T | null;
    readonly error: string | null;
    readonly loading: boolean;
  }>(() => ({
    epoch,
    key: cacheKey,
    reqKey: requestKey,
    viewKey,
    data: getCachedWindowView<T>(cacheKey) ?? null,
    error: null,
    loading: enabled && !hasCachedWindowView(cacheKey),
  }));
  useEffect(() => {
    installLocaleObserver();
    if (!enabled) {
      setState({ epoch, key: cacheKey, reqKey: requestKey, viewKey, data: null, error: null, loading: false });
      return undefined;
    }
    const cached = getCachedWindowView<T>(cacheKey);
    if (cached !== undefined) {
      setState({ epoch, key: cacheKey, reqKey: requestKey, viewKey, data: cached, error: null, loading: false });
      return undefined;
    }
    let cancelled = false;
    setState((prev) => ({
      epoch,
      key: cacheKey,
      reqKey: requestKey,
      viewKey,
      data: prev.epoch === epoch && prev.reqKey === requestKey && prev.viewKey === viewKey ? prev.data : null,
      error: null,
      loading: true,
    }));
    void fetchWindowView<T>(view).then(
      (data) => {
        if (!cancelled && worldResetEpoch === epoch) {
          setBoundedWindowView(cacheKey, data);
          setState({ epoch, key: cacheKey, reqKey: requestKey, viewKey, data, error: null, loading: false });
        }
      },
      (err: unknown) => {
        if (!cancelled && worldResetEpoch === epoch) {
          const code = typeof err === "object" && err !== null && "errorCode" in err ? String((err as { errorCode?: unknown }).errorCode ?? "") : null;
          const rawMsg = err instanceof Error ? err.message : String(err);
          const localized = formatUserCommandError({ ok: false, message: rawMsg, errorCode: code }, activeLocaleCode);
          setState({ epoch, key: cacheKey, reqKey: requestKey, viewKey, data: null, error: localized, loading: false });
        }
      },
    );
    return () => { cancelled = true; };
  }, [cacheKey, enabled, epoch, requestKey, viewKey]);
  const refetch = useCallback(() => {
    deleteCachedWindowView(cacheKey);
    setNonce((n) => n + 1);
  }, [cacheKey]);
  const cached = getCachedWindowView<T>(cacheKey);
  const sameScope = state.epoch === epoch && state.reqKey === requestKey && state.viewKey === viewKey;
  return {
    data: cached ?? (enabled && sameScope ? state.data : null),
    error: state.key === cacheKey ? state.error : null,
    loading: enabled && cached === undefined && (state.key !== cacheKey || state.loading),
    refetch,
  };
}

/** Resolves a route's active subject, honoring `WindowHost` props first then pending nav state. */
export function useResolvedSubject(kind: string, propSubject: string): string {
  useSyncExternalStore(subscribe, getVersion, getVersion);
  const raw = propSubject.trim();
  return normalizeWindowSubject(raw.length > 0 ? raw : getPendingWindowSubject(kind));
}

/** Resolves a route's active section, honoring `WindowHost` props first then pending nav state. */
export function useResolvedSection(kind: string, propSection: string): string {
  useSyncExternalStore(subscribe, getVersion, getVersion);
  const raw = propSection.trim();
  return raw.length > 0 ? raw : getPendingWindowSection(kind);
}

/** Clears any pending subject/section stored for `kind` so future opens reset to default. */
export function clearWindowSubject(kind: string): void { if (deletePendingWindowNav(kind.trim())) emit(); }

/** Clears all pending subjects/sections (e.g. on Back/Forward/Close so stale subjects never leak). */
export function clearAllWindowSubjects(): void { if (clearAllPendingWindowNav()) emit(); }

/** Pushes a window/full-screen/overlay directly via shell router (keeping per-entry history subjects). */
export function navigateToWindow(kind: string, subject = "", section = ""): void {
  const cleanKind = kind.trim();
  const cleanSubject = normalizeWindowSubject(subject);
  const cleanSection = section.trim();
  if (sharedNavHandler !== null) {
    deletePendingWindowNav(cleanKind);
    emit();
    sharedNavHandler(cleanKind, cleanSubject, cleanSection);
    return;
  }
  setPendingWindowNav(cleanKind, cleanSubject, cleanSection);
  emit();
  if (typeof document === "undefined") return;
  if (typeof window !== "undefined") {
    const evt = new CustomEvent("ttd:navigate-window", {
      detail: { kind: cleanKind, subject: cleanSubject, section: cleanSection },
      cancelable: true,
    });
    if (!window.dispatchEvent(evt)) return;
  }
  const btn = document.querySelector<HTMLButtonElement>(`[data-testid="btn-open-window-${cleanKind}"]`);
  if (btn !== null) {
    inNavigateCall = true;
    try { btn.click(); } finally { inNavigateCall = false; }
  }
}
