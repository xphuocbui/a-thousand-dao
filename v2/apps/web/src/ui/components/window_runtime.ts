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
import {
  commandRevisionScope, isStaticTooltipKey, makeViewCacheKey, viewRevisionDeps, type RevisionBump,
} from "../../client/use_view_revisions.js";
import { patchPersistedSettings } from "../settings/settings_helpers.js";
import {
  clearAllWindowRuntimeCaches, clearInFlightTooltip, clearWindowRevisionCaches, deleteCachedWindowView,
  getCachedTooltipEntry, getCachedWindowView, getInFlightTooltip, peekCachedWindowView,
  setBoundedWindowView, setCachedTooltipEntry, setInFlightTooltip,
} from "./window_cache.js";
import {
  bumpWindowRevisions, getWindowRuntimeEpoch, localeChannel, navigationChannel, revisionChannel, windowRevisionKey,
} from "./window_channels.js";
import {
  getActiveRawLocale, getActiveWindowLang, getWindowLocaleVersion, installLocaleObserver,
} from "./window_locale.js";
import { installLauncherClickReset } from "./window_navigation.js";
import {
  closeActiveWindowPanel, formatUserCommandError, inferWindowKindForEntity, jumpToProvinceTile,
  makeWindowEnvelope, parseWindowWireReply, toWindowWireLocale, wireReplyToCommandResult,
  type WindowCommandResult,
} from "./window_runtime_helpers.js";
import { joinWindowFlight } from "./window_view_flights.js";

export {
  bindFullScreenControls, bindRefiningEscHandler, clearPostDeathSuccession,
  closeActiveFullScreen, isActiveFullScreenLocked, syncFullScreenBackVisible,
  tryUnwindRefiningEsc, type FullScreenControlsBinding, type RefiningEscHandler,
} from "./full_screen_bridge.js";
export {
  closeActiveWindowPanel, formatUserCommandError, inferWindowKindForEntity,
  jumpToProvinceTile, type WindowCommandResult,
};
export { getWindowRuntimeEpoch, useWindowRuntimeEpoch, type WindowRuntimeEpoch } from "./window_channels.js";
export { getWindowL10n, syncWindowLocaleFromDom, tLabel, useWindowLocale } from "./window_locale.js";
export {
  bindWindowNavigation, clearAllWindowSubjects, clearWindowSubject, hasWindowNavigationHandler,
  navigateToWindow, useResolvedSection, useResolvedSubject,
} from "./window_navigation.js";

/** Options controlling client acquisition in `window_runtime.ts`. */
export interface WindowClientOptions {
  readonly autoImportWorld?: boolean;
}

/** Binding supplied by `useWorldSession` connecting panels to the sole `PortGameClient`. */
export interface SharedSessionBinding {
  readonly ensureClient: (options?: WindowClientOptions) => Promise<PortGameClient>;
  readonly bumpRevision: (scope?: RevisionBump) => void;
  readonly postCommand?: (command: Command) => Promise<WireReply>;
}

export interface WindowQueryState<T> {
  readonly data: T | null;
  /** Localized failure of the latest fetch; `data` keeps the last good payload of the same view. */
  readonly error: string | null;
  readonly loading: boolean;
  /** Retry handle for error notices. Never call it after a command: a successful command bumps the revision. */
  readonly refetch: () => void;
}

let sharedBinding: SharedSessionBinding | null = null;
const bindingWaiters = new Set<(b: SharedSessionBinding) => void>();
let clientInstance: PortGameClient | null = null;
let bootstrapPromise: Promise<PortGameClient> | null = null;

/** Binds the single app-wide `PortGameClient` owner (`useWorldSession`) into `window_runtime`. */
export function bindSharedSession(binding: SharedSessionBinding): void {
  sharedBinding = binding;
  clientInstance = null;
  bootstrapPromise = null;
  clearAllWindowRuntimeCaches();
  for (const resolve of bindingWaiters) resolve(binding);
  bindingWaiters.clear();
  bumpWindowRevisions("all", true);
  navigationChannel.emit();
}

function waitForBinding(): Promise<SharedSessionBinding> {
  if (sharedBinding !== null) {
    return Promise.resolve(sharedBinding);
  }
  return new Promise<SharedSessionBinding>((resolve) => {
    bindingWaiters.add(resolve);
  });
}

/** Clears all window caches and pending navigation subjects on world replace / reset. */
export function resetWindowRuntimeState(): void {
  clearAllWindowRuntimeCaches();
  bumpWindowRevisions("all", true);
  navigationChannel.emit();
}

/** Invalidates the panel views and tooltips that read `scope` and wakes only the panels using them. */
export function notifyWindowRuntimeRevision(scope: RevisionBump = "all"): void {
  clearWindowRevisionCaches(scope);
  bumpWindowRevisions(scope);
}

/** Awaits the single shared `SimHost` client bound by `useWorldSession` (never auto-imports Y200 unless opted in). */
export async function ensureWindowClient(
  options?: WindowClientOptions,
): Promise<PortGameClient> {
  installLauncherClickReset();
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
      bumpWindowRevisions("all");
      return client;
    } finally {
      if (bootstrapPromise === promise) {
        bootstrapPromise = null;
      }
    }
  })();
  bootstrapPromise = promise;
  return promise;
}

function makeCodedViewError(message: string, errorCode: string): Error & { readonly errorCode: string } {
  const err = new Error(message) as Error & { errorCode: string };
  err.errorCode = errorCode;
  return err;
}

/** Turns a transport or host failure into an `Error` carrying `errorCode`. */
async function requestWindowView(
  view: ViewReq,
  rawLocale: string,
  options: WindowClientOptions | undefined,
  signal: AbortSignal,
): Promise<WireReply> {
  const client = await ensureWindowClient(options);
  const req: WireRequest = { kind: "view", view, locale: toWindowWireLocale(rawLocale) };
  const reply = await client.post(makeWindowEnvelope(req, rawLocale), { timeoutMs: 30_000, signal });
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
  return parsed;
}

/** Cache key shared by the panel view cache and the in-flight registry. */
function makeWindowViewKey(kind: ViewReq["kind"], viewKey: string, rawLocale: string): string {
  return makeViewCacheKey(windowRevisionKey(viewRevisionDeps(kind)), rawLocale, viewKey);
}

/**
 * Queries a live `ViewReq` from the shared `SimHost` worker. Identical concurrent requests share one
 * round trip; `signal` releases this caller and aborts the request once nobody is left waiting.
 */
export async function fetchWindowView<T extends WireReply>(
  view: ViewReq,
  options?: WindowClientOptions,
  signal?: AbortSignal,
): Promise<T> {
  installLocaleObserver();
  const rawLocale = getActiveRawLocale();
  const importSuffix = options?.autoImportWorld === true ? "::import" : "";
  const reply = await joinWindowFlight(
    `${makeWindowViewKey(view.kind, JSON.stringify(view), rawLocale)}${importSuffix}`,
    (flightSignal) => requestWindowView(view, rawLocale, options, flightSignal),
    signal,
  );
  return reply as T;
}

/** Static tooltips depend only on the world and locale; live ones also on the simulation revision. */
function makeTooltipKey(key: string): string {
  const clean = key.trim();
  const deps = isStaticTooltipKey(clean) ? [] : viewRevisionDeps("tooltip_detail");
  return makeViewCacheKey(windowRevisionKey(deps), getActiveRawLocale(), clean);
}

/** Fetches and caches a live `TooltipView` with bounded LRU capacity and in-flight dedup. */
export async function fetchWindowTooltip(key: string): Promise<TooltipView | null> {
  const cleanKey = key.trim();
  if (cleanKey.length === 0) {
    return null;
  }
  const cacheKey = makeTooltipKey(cleanKey);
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
  return getCachedTooltipEntry(makeTooltipKey(key)) ?? null;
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
    const rawLocale = getActiveRawLocale();
    const req: WireRequest = {
      kind: "command",
      command,
      locale: toWindowWireLocale(rawLocale),
    };
    const reply = await client.post(makeWindowEnvelope(req, rawLocale), { timeoutMs: 30_000 });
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
      const scope = commandRevisionScope(command.kind);
      if (sharedBinding !== null) {
        sharedBinding.bumpRevision(scope);
      } else {
        notifyWindowRuntimeRevision(scope);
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

interface WindowQuerySettled<T> {
  readonly slot: string;
  readonly token: string;
  readonly data: T | null;
  readonly error: string | null;
}

/**
 * React hook loading a live `SimHost` view. It refetches only when a revision the view reads, the world,
 * the locale or the request itself changes, and keeps the last good payload while loading and on error.
 */
export function useWindowQuery<T extends WireReply>(
  requestKey: string,
  view: ViewReq,
  enabled = true,
): WindowQueryState<T> {
  useSyncExternalStore(localeChannel.subscribe, getWindowLocaleVersion, getWindowLocaleVersion);
  const viewKey = JSON.stringify(view);
  const getKey = (): string => makeWindowViewKey(view.kind, viewKey, getActiveRawLocale());
  const cacheKey = useSyncExternalStore(revisionChannel.subscribe, getKey, getKey);
  const slot = `${getWindowRuntimeEpoch().worldResetEpoch}::${requestKey}::${viewKey}`;
  const [attempt, setAttempt] = useState(0);
  const token = `${attempt}::${cacheKey}`;
  const [settled, setSettled] = useState<WindowQuerySettled<T> | null>(null);
  useEffect(() => {
    if (!enabled) return undefined;
    installLocaleObserver();
    const cached = getCachedWindowView<T>(cacheKey);
    if (cached !== undefined) {
      setSettled({ slot, token, data: cached, error: null });
      return undefined;
    }
    const controller = new AbortController();
    void fetchWindowView<T>(JSON.parse(viewKey) as ViewReq, undefined, controller.signal).then(
      (data) => {
        if (controller.signal.aborted) return;
        setBoundedWindowView(cacheKey, data);
        setSettled({ slot, token, data, error: null });
      },
      (err: unknown) => {
        if (controller.signal.aborted) return;
        const code = typeof err === "object" && err !== null && "errorCode" in err ? String((err as { errorCode?: unknown }).errorCode ?? "") : null;
        const rawMsg = err instanceof Error ? err.message : String(err);
        const error = formatUserCommandError({ ok: false, message: rawMsg, errorCode: code }, getActiveWindowLang());
        setSettled((prev) => ({ slot, token, data: prev?.slot === slot ? prev.data : null, error }));
      },
    );
    return () => controller.abort();
  }, [cacheKey, enabled, slot, token, viewKey]);
  const refetch = useCallback(() => {
    deleteCachedWindowView(cacheKey);
    setAttempt((n) => n + 1);
  }, [cacheKey]);
  if (!enabled) return { data: null, error: null, loading: false, refetch };
  const cached = peekCachedWindowView<T>(cacheKey);
  const isSettled = settled?.token === token;
  return {
    data: cached ?? (settled?.slot === slot ? settled.data : null),
    error: isSettled && cached === undefined ? settled.error : null,
    loading: cached === undefined && !isSettled,
    refetch,
  };
}
