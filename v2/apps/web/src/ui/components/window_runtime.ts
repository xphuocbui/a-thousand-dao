/**
 * Shared live runtime bridge for Wave 3a auto-registered `WindowHost` side panels.
 *
 * Keeps a single lazy `PortGameClient` (WASM Web Worker) seeded with the real
 * Y200 world fixture and core `assets/data/*.json` stems (zero mocks!), syncs
 * locale from `[data-locale]` with `L10nStore`, routes `WindowHost` navigation
 * through `ShellWindowHosts` launcher buttons, and tracks per-kind subjects so
 * Back/Forward history works cleanly without editing `App.tsx` or `ShellWindowHosts.tsx`.
 */

import { useCallback, useEffect, useState, useSyncExternalStore } from "react";
import type {
  Command,
  CommandEnvelope,
  Locale,
  TooltipView,
  ViewReq,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import { createGameClient } from "../../client/create_client.js";
import type { PortGameClient } from "../../client/port_protocol.js";
import { L10nStore } from "../../l10n/index.js";
import type { UiLang } from "./panel_styles.js";

const Y200_FIXTURE_URL = "/fixtures/y200_prestate.json";

const CORE_DATA_FILES = [
  "glossary.json",
  "cultivation_realms.json",
  "traits.json",
  "character_attributes.json",
  "character_elements.json",
  "character_stat_labels.json",
  "character_edges.json",
  "items_sets.json",
  "crafting_diagrams.json",
  "combat_library.json",
  "combat_effects.json",
] as const;

export interface WindowCommandResult {
  readonly ok: boolean;
  readonly message: string;
  readonly errorCode: string | null;
}

export interface WindowQueryState<T> {
  readonly data: T | null;
  readonly error: string | null;
  readonly loading: boolean;
  readonly refetch: () => void;
}

const RAW_TOKEN_RE = /\{[A-Za-z_][A-Za-z0-9_]*\}/;

const l10nStore = new L10nStore({
  enabledLocales: ["vi", "en", "zh_CN"],
  defaultFallbackLocale: "en",
  catalogBaseUrl: "/assets/l10n/ui",
});

let clientInstance: PortGameClient | null = null;
let bootstrapPromise: Promise<PortGameClient> | null = null;
let bootstrapError: string | null = null;
let revisionCounter = 0;
let runtimeVersion = 0;
let activeLocaleCode: UiLang = "en";
let observerInstalled = false;

const listeners = new Set<() => void>();
const subjectByKind = new Map<string, string>();
const sectionByKind = new Map<string, string>();
const tooltipCache = new Map<string, TooltipView>();
const viewCache = new Map<string, unknown>();

function emit(): void {
  runtimeVersion += 1;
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
  return runtimeVersion;
}

function toWireLocale(locale: string): Locale {
  if (locale === "vi" || locale === "zh_CN") {
    return locale;
  }
  return "en";
}

function readDomLocale(): UiLang {
  if (typeof document === "undefined") {
    return "en";
  }
  const attr = document.querySelector("[data-locale]")?.getAttribute("data-locale") ?? "en";
  if (attr === "vi" || attr === "zh_CN") {
    return attr;
  }
  return "en";
}

function syncLocaleFromDom(): void {
  const next = readDomLocale();
  if (next === activeLocaleCode && l10nStore.activeLocale() === next) {
    return;
  }
  activeLocaleCode = next;
  void l10nStore
    .loadLocale(next)
    .catch(() => undefined)
    .finally(() => {
      l10nStore.setLocale(activeLocaleCode);
      emit();
    });
}

function installLocaleObserver(): void {
  if (observerInstalled || typeof document === "undefined" || typeof MutationObserver === "undefined") {
    return;
  }
  observerInstalled = true;
  activeLocaleCode = readDomLocale();
  void l10nStore.loadLocale("en").catch(() => undefined);
  if (activeLocaleCode !== "en") {
    void l10nStore.loadLocale(activeLocaleCode).catch(() => undefined);
  }
  const observer = new MutationObserver(() => {
    syncLocaleFromDom();
  });
  observer.observe(document.documentElement, {
    attributes: true,
    subtree: true,
    attributeFilter: ["data-locale"],
  });
}

function makeEnvelope(req: WireRequest): CommandEnvelope {
  return {
    kind: req.kind,
    locale: toWireLocale(activeLocaleCode),
    payloadJson: JSON.stringify(req),
  };
}

function parseWireReply(payloadJson: string): WireReply {
  return JSON.parse(payloadJson) as WireReply;
}

async function fetchCoreDataFiles(): Promise<Record<string, string>> {
  const files: Record<string, string> = {};
  const results = await Promise.all(
    CORE_DATA_FILES.map(async (name) => {
      const res = await fetch(`/assets/data/${name}`);
      if (!res.ok) {
        return null;
      }
      return [name, await res.text()] as const;
    }),
  );
  for (const entry of results) {
    if (entry !== null) {
      files[entry[0]] = entry[1];
    }
  }
  return files;
}

/** Lazily creates and boots the shared live Y200 + `GameData` `SimHost` worker. */
export async function ensureWindowClient(): Promise<PortGameClient> {
  installLocaleObserver();
  if (clientInstance !== null) {
    return clientInstance;
  }
  if (bootstrapPromise !== null) {
    return bootstrapPromise;
  }
  bootstrapError = null;
  bootstrapPromise = (async () => {
    const client = await createGameClient();
    try {
      const [y200Res, dataFiles] = await Promise.all([
        fetch(Y200_FIXTURE_URL),
        fetchCoreDataFiles(),
      ]);
      if (!y200Res.ok) {
        throw new Error(`Failed loading Y200 world fixture: HTTP ${y200Res.status}`);
      }
      const y200Json = await y200Res.text();

      if (Object.keys(dataFiles).length > 0) {
        const loadReq: WireRequest = {
          kind: "command",
          command: { kind: "load_game_data_files", files: dataFiles },
          locale: toWireLocale(activeLocaleCode),
        };
        const loadReply = await client.post(makeEnvelope(loadReq), { timeoutMs: 60_000 });
        if (!loadReply.ok) {
          throw new Error(loadReply.error.message);
        }
      }

      const importReq: WireRequest = {
        kind: "command",
        command: { kind: "import_godot_json", json: y200Json },
        locale: toWireLocale(activeLocaleCode),
      };
      const importReply = await client.post(makeEnvelope(importReq), { timeoutMs: 60_000 });
      if (!importReply.ok) {
        throw new Error(importReply.error.message);
      }

      clientInstance = client;
      revisionCounter += 1;
      emit();
      return client;
    } catch (err: unknown) {
      bootstrapError = err instanceof Error ? err.message : String(err);
      bootstrapPromise = null;
      void client.dispose();
      emit();
      throw err;
    }
  })();
  return bootstrapPromise;
}

/** Resolves a Tier-1 catalog label with safe fallback (zero `[MISSING:` or raw `{token}`). */
export function tLabel(key: string, enFallback: string, viFallback: string): string {
  const out = l10nStore.t(key);
  if (
    out.length > 0 &&
    !out.startsWith("[MISSING:") &&
    !RAW_TOKEN_RE.test(out)
  ) {
    return out;
  }
  return activeLocaleCode === "vi" ? viFallback : enFallback;
}

/** Hook returning the live synced UI language (`en`, `vi`, `zh_CN`). */
export function useWindowLocale(): UiLang {
  useSyncExternalStore(subscribe, getVersion, getVersion);
  useEffect(() => {
    installLocaleObserver();
    syncLocaleFromDom();
  }, []);
  return activeLocaleCode;
}

/** Returns the live `L10nStore` shared by Wave 3a window panels. */
export function getWindowL10n(): L10nStore {
  return l10nStore;
}

/** Queries a live `ViewReq` from the shared `SimHost` worker and caches by `(revision, locale, key)`. */
export async function fetchWindowView<T extends WireReply>(view: ViewReq): Promise<T> {
  const client = await ensureWindowClient();
  const req: WireRequest = {
    kind: "view",
    view,
    locale: toWireLocale(activeLocaleCode),
  };
  const reply = await client.post(makeEnvelope(req), { timeoutMs: 30_000 });
  if (!reply.ok) {
    throw new Error(reply.error.message);
  }
  const parsed = parseWireReply(reply.payloadJson);
  if (parsed.kind === "error") {
    throw new Error(parsed.error.message);
  }
  if (parsed.kind === "sim_fault") {
    throw new Error(parsed.reason);
  }
  return parsed as T;
}

/** Fetches and caches a live `TooltipView` from `SimHost` for `TooltipChain`. */
export async function fetchWindowTooltip(key: string): Promise<TooltipView | null> {
  const cleanKey = key.trim();
  if (cleanKey.length === 0) {
    return null;
  }
  const cacheKey = `${revisionCounter}::${activeLocaleCode}::${cleanKey}`;
  const cached = tooltipCache.get(cacheKey);
  if (cached !== undefined) {
    return cached;
  }
  try {
    const reply = await fetchWindowView<Extract<WireReply, { kind: "tooltip_detail" }>>({
      kind: "tooltip_detail",
      key: cleanKey,
    });
    tooltipCache.set(cacheKey, reply);
    return reply;
  } catch {
    return null;
  }
}

/** Reads a cached tooltip synchronously if already loaded for the current revision/locale. */
export function getCachedWindowTooltip(key: string): TooltipView | null {
  return tooltipCache.get(`${revisionCounter}::${activeLocaleCode}::${key.trim()}`) ?? null;
}

/** Dispatches a live `Command` to `SimHost`, returning an honest ack or error result. */
export async function dispatchWindowCommand(command: Command): Promise<WindowCommandResult> {
  try {
    const client = await ensureWindowClient();
    const req: WireRequest = {
      kind: "command",
      command,
      locale: toWireLocale(activeLocaleCode),
    };
    const reply = await client.post(makeEnvelope(req), { timeoutMs: 30_000 });
    if (!reply.ok) {
      return {
        ok: false,
        message: reply.error.message,
        errorCode: reply.error.code,
      };
    }
    const parsed = parseWireReply(reply.payloadJson);
    if (parsed.kind === "error") {
      return {
        ok: false,
        message: parsed.error.message,
        errorCode: parsed.error.code,
      };
    }
    if (parsed.kind === "sim_fault") {
      return {
        ok: false,
        message: parsed.reason,
        errorCode: "sim_fault",
      };
    }
    tooltipCache.clear();
    viewCache.clear();
    revisionCounter += 1;
    emit();
    const message = parsed.kind === "action_ack" ? parsed.message : "Updated";
    return { ok: true, message, errorCode: null };
  } catch (err: unknown) {
    return {
      ok: false,
      message: err instanceof Error ? err.message : String(err),
      errorCode: "sim_fault",
    };
  }
}

/** React hook loading a live `SimHost` view keyed by `requestKey` with zero mock data. */
export function useWindowQuery<T extends WireReply>(
  requestKey: string,
  view: ViewReq,
  enabled = true,
): WindowQueryState<T> {
  const ver = useSyncExternalStore(subscribe, getVersion, getVersion);
  const [nonce, setNonce] = useState(0);
  const cacheKey = `${revisionCounter}::${activeLocaleCode}::${requestKey}::${nonce}`;
  const [state, setState] = useState<{
    readonly key: string;
    readonly data: T | null;
    readonly error: string | null;
    readonly loading: boolean;
  }>(() => ({
    key: cacheKey,
    data: (viewCache.get(cacheKey) as T | undefined) ?? null,
    error: bootstrapError,
    loading: enabled && !viewCache.has(cacheKey),
  }));

  useEffect(() => {
    installLocaleObserver();
    if (!enabled) {
      setState({ key: cacheKey, data: null, error: null, loading: false });
      return undefined;
    }
    const cached = viewCache.get(cacheKey) as T | undefined;
    if (cached !== undefined) {
      setState({ key: cacheKey, data: cached, error: null, loading: false });
      return undefined;
    }
    let cancelled = false;
    setState((prev) => ({
      key: cacheKey,
      data: prev.data,
      error: null,
      loading: true,
    }));
    void fetchWindowView<T>(view).then(
      (data) => {
        if (cancelled) return;
        viewCache.set(cacheKey, data);
        setState({ key: cacheKey, data, error: null, loading: false });
      },
      (err: unknown) => {
        if (cancelled) return;
        setState({
          key: cacheKey,
          data: null,
          error: err instanceof Error ? err.message : String(err),
          loading: false,
        });
      },
    );
    return () => {
      cancelled = true;
    };
  }, [cacheKey, enabled, ver]);

  const refetch = useCallback(() => {
    viewCache.delete(cacheKey);
    setNonce((n) => n + 1);
  }, [cacheKey]);

  const cached = viewCache.get(cacheKey) as T | undefined;
  return {
    data: cached ?? (state.key === cacheKey ? state.data : null),
    error: state.key === cacheKey ? state.error : null,
    loading: enabled && cached === undefined && (state.key !== cacheKey || state.loading),
    refetch,
  };
}

/** Resolves a route's active subject, honoring `WindowHost` props first then pending nav state. */
export function useResolvedSubject(kind: string, propSubject: string): string {
  useSyncExternalStore(subscribe, getVersion, getVersion);
  if (propSubject.trim().length > 0) {
    return propSubject.trim();
  }
  return subjectByKind.get(kind) ?? "";
}

/** Resolves a route's active section, honoring `WindowHost` props first then pending nav state. */
export function useResolvedSection(kind: string, propSection: string): string {
  useSyncExternalStore(subscribe, getVersion, getVersion);
  if (propSection.trim().length > 0) {
    return propSection.trim();
  }
  return sectionByKind.get(kind) ?? "";
}

/** Maps a raw entity ID or slug to the canonical target window `kind`. */
export function inferWindowKindForEntity(rawKey: string): string {
  const key = rawKey.trim().toLowerCase();
  if (/^p\d+$/.test(key) || key.startsWith("person:")) return "character";
  if (/^s\d+$/.test(key) || key.startsWith("sect:")) return "sect";
  if (/^v\d+$/.test(key) || key.startsWith("prov:")) return "provinces";
  if (key.startsWith("mk:")) return "market";
  return "wiki";
}

/** Pushes a window (or full screen) through the real `ShellWindowHosts` launcher buttons. */
export function navigateToWindow(
  kind: string,
  subject = "",
  section = "",
): void {
  const cleanKind = kind.trim();
  const cleanSubject = subject.trim();
  const cleanSection = section.trim();
  if (cleanSubject.length > 0) {
    subjectByKind.set(cleanKind, cleanSubject);
  } else {
    subjectByKind.delete(cleanKind);
  }
  if (cleanSection.length > 0) {
    sectionByKind.set(cleanKind, cleanSection);
  } else {
    sectionByKind.delete(cleanKind);
  }
  emit();

  if (typeof document === "undefined") {
    return;
  }
  const btn = document.querySelector<HTMLButtonElement>(
    `[data-testid="btn-open-window-${cleanKind}"]`,
  );
  if (btn !== null) {
    btn.click();
  }
}

/** Jumps the live 3D/WebGL map camera to the given continent tile coordinate. */
export function jumpToProvinceTile(tile: readonly [number, number], zoomPx = 8): boolean {
  if (typeof window === "undefined" || window.__ttdMapControls === undefined) {
    return false;
  }
  window.__ttdMapControls.focusTile(tile, zoomPx);
  return true;
}

/** Closes the active `WindowHost` panel using the shell close button (resumes suspended full screens). */
export function closeActiveWindowPanel(): void {
  if (typeof document === "undefined") {
    return;
  }
  const btn = document.querySelector<HTMLButtonElement>('[data-testid="btn-window-close"]');
  btn?.click();
}
