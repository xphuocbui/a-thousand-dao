/**
 * Single authoritative `PortGameClient` React hook owning the live `SimHost` session,
 * cached `useView` snapshots, command dispatch, and overlay stack controls.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { Command, FrontendBlock, Locale, SettingsPatch, TooltipView, WireReply } from "@ttd/bridge-types";
import { createGameClient, detectClientTransport } from "../../client/create_client.js";
import { ElectronGameClient } from "../../client/electron_client.js";
import { WasmWorkerGameClient } from "../../client/wasm_worker_client.js";
import { attachWasmRespawnHandlers } from "../../client/worker_respawn.js";
import { NON_WORLD_DIRTY_COMMANDS, type PortGameClient, type SimErrorWithDomain } from "../../client/port_protocol.js";
import { invalidateViewCache } from "../../client/use_view.js";
import { commandRevisionScope, isStaticTooltipKey, type RevisionBump } from "../../client/use_view_revisions.js";
import { PSEUDO_LOCALE, trUiText, type SupportedUiLocale } from "../../l10n/index.js";
import { warnBackgroundFailure, reportMutationFailure } from "../components/mutation_feedback.js";
import { bindSharedSession, notifyWindowRuntimeRevision } from "../components/window_runtime.js";
import { patchPersistedSettings } from "../settings/settings_helpers.js";
import {
  DEFAULT_SETTINGS, SHARED_CORE_DATA_FILES, borrowSharedClient, clearSharedRevisionBump,
  ensureSharedGameDataLoaded, ensureSharedWorldLoaded, getCachedSharedDataText, makePlaceholderTip,
  makeWireEnvelope, markSharedWorldLoaded, notifySharedRevision, numericProvId, parseWireReply,
  publishSharedClient, resetSharedSessionCachesIfOwner, setSharedRevisionBump, toWireLocale, waitForSharedClient,
} from "../shell/shared_session.js";
import {
  assertWireReplyOk, buildAdvanceSeasonCommand, executeImportY200, executeSessionCommand, setBoundedTooltip,
} from "../shell/session_ops.js";
import { isDevOrE2eBoot } from "./TopHudBar.js";
import { CoalescedMutation } from "./coalesced_mutation.js";
import { calendarAbsSeason, shouldAcceptSummaryMeta, stepWebAutosaveCounter } from "./hud_autosave_interval.js";
import { parseRealmCurves, type RealmCurveSpec } from "./hud_format.js";
import {
  SessionMutationQueue, attachElectronClientHandlers, coalescePendingFrontend, coalescePendingSettings,
  fetchTooltipWithDedup, formatPendingRewardBlockerMessage, isTransientReconnectError, makeTransportError,
  replayPersistedSettingsToClient, resolveDrainedFrontendBlock, type PendingFrontendEntry,
} from "./session_mutation_queue.js";
import { useSessionViews } from "./use_session_views.js";
import {
  SimSessionContext, makeAutoTitle, reconcileAutoTitle, useSimSession,
  type ActiveOverlayEntry, type AdvanceSeasonOptions, type AdvanceSeasonResult, type SimSessionContextValue,
} from "./world_session_types.js";
import {
  dispatchReplyAudioCues, emitSeclusionTurnReceipt, executeAdvanceSeasonRpc, runWebAutosaveRing,
  shouldAcceptCommittedFrontend, type LiveWorldSaveMeta,
} from "./web_autosave_helpers.js";
import { resetWorldModuleCaches, useWorldSeedRehydration, worldResetScopeFor, type WorldResetScope } from "./world_reset_helpers.js";

export {
  DEFAULT_SETTINGS, SHARED_CORE_DATA_FILES, SimSessionContext, borrowSharedClient,
  ensureSharedGameDataLoaded, ensureSharedWorldLoaded, getCachedSharedDataText,
  makePlaceholderTip, notifySharedRevision, numericProvId, reconcileAutoTitle, useSimSession, waitForSharedClient,
  type ActiveOverlayEntry, type AdvanceSeasonOptions, type AdvanceSeasonResult, type SimSessionContextValue,
};

/** Static tooltips outlive simulation revisions; `resetWorldCaches` drops them with everything else. */
function tooltipCacheKey(key: string, simRevision: number, locale: string): string {
  return `${isStaticTooltipKey(key) ? "static" : `sim${simRevision}`}::${locale}::${key}`;
}

function dropTooltips(map: Map<string, unknown>, scope: RevisionBump): void {
  for (const key of map.keys()) if (scope === "all" || key.startsWith("sim")) map.delete(key);
}

/** Formats the post-switch locale status bar label strictly in the newly committed target locale (`RC19-8A-05`). */
export function formatLocaleSwitchStatus(locale: string): string {
  const lang: SupportedUiLocale =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  return `${trUiText(lang, "Locale", "Ngôn ngữ", "语言")}: ${locale}`;
}

export interface WorldSessionOptions {
  /** `province_list` is only fetched while the ledger that shows it is open. */
  readonly ledgerOpen?: boolean;
  /** Opt-in override when a caller genuinely requires full `character_detail` on every session refresh. */
  readonly includeFullCharacterDetail?: boolean;
}

/** Owns the single app-wide `PortGameClient`, cached `useView` snapshots, commands, and overlays. */
export function useWorldSession({ ledgerOpen = false, includeFullCharacterDetail = false }: WorldSessionOptions = {}) {
  const clientRef = useRef<PortGameClient | null>(null);
  const busyRef = useRef(false);
  const reconnectingRef = useRef(false);
  const reconnectGenRef = useRef(0);
  const hasPlayerRef = useRef(false);
  const observerModeRef = useRef(false);
  const tooltipCacheRef = useRef<Map<string, TooltipView>>(new Map());
  const inFlightTooltipsRef = useRef<Map<string, Promise<TooltipView | null>>>(new Map());
  const pendingFrontendRef = useRef(new CoalescedMutation<PendingFrontendEntry>());
  const pendingSettingsRef = useRef(new CoalescedMutation<SettingsPatch>());
  const mutationQueueRef = useRef<SessionMutationQueue>(new SessionMutationQueue());
  const activeLocaleRef = useRef<string>("en");
  const committedFrontendRef = useRef<FrontendBlock | null>(null);
  const committedFrontendRevRef = useRef(-1);
  const webAutosaveTickRef = useRef(0);
  const webAutosaveSlotSeqRef = useRef(0);
  const webDirtyRef = useRef(false);
  const activeSeedRef = useRef<string>("0");
  const summaryMetaRef = useRef<LiveWorldSaveMeta>({ year: 0, season: 0, seed: "0" });
  const summaryMetaMinAbsRef = useRef(Number.NEGATIVE_INFINITY);

  const [client, setClient] = useState<PortGameClient | null>(null);
  const [transport, setTransport] = useState(() => detectClientTransport());
  // Simulation revision; frontend and settings edits only advance the view stores.
  const [revision, setRevision] = useState(0);
  const [worldResetNonce, setWorldResetNonce] = useState(0);
  const [provinceOffset, setProvinceOffset] = useState(0);
  const [busy, setBusy] = useState(false);
  const [statusMessage, setStatusMessage] = useState(() =>
    trUiText("en", "Connecting simulation host...", "Đang kết nối máy chủ mô phỏng...", "正在连接模拟宿主..."),
  );
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [activeOverlays, setActiveOverlays] = useState<ActiveOverlayEntry[]>(() =>
    // First paint is already the Title Screen, so an empty map never flashes on a cold boot.
    isDevOrE2eBoot() ? [] : [makeAutoTitle(null)],
  );
  const [reconnecting, setReconnectingState] = useState(false);
  const setReconnecting = useCallback((v: boolean) => {
    reconnectingRef.current = v;
    setReconnectingState(v);
  }, []);
  // The host never connected, or its game data never loaded; `bootAttempt` reruns the connect effect.
  const [bootFailed, setBootFailed] = useState(false);
  const [bootAttempt, setBootAttempt] = useState(0);
  const [realmSpecs, setRealmSpecs] = useState<readonly RealmCurveSpec[]>([]);

  const txStatus = useCallback((en: string, vi: string, zh: string): string => {
    const raw = activeLocaleRef.current;
    const lang: SupportedUiLocale =
      raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE ? raw : "en";
    return trUiText(lang, en, vi, zh);
  }, []);

  useEffect(() => {
    let cancelled = false;
    void fetch("/assets/data/cultivation_realms.json")
      .then((res) => (res.ok ? (res.json() as Promise<unknown>) : null))
      .then((raw) => { if (!cancelled && raw !== null) setRealmSpecs(parseRealmCurves(raw)); })
      .catch((err: unknown) => warnBackgroundFailure("load_realm_curves", err));
    return () => { cancelled = true; };
  }, []);

  // Stale-while-revalidate bump: last-good HUD/settings/map stay alive and only views reading `scope` refetch.
  const bumpRevision = useCallback((scope: RevisionBump = "all") => {
    if (scope === "sim" || scope === "all") {
      dropTooltips(tooltipCacheRef.current, scope);
      dropTooltips(inFlightTooltipsRef.current, scope);
      setRevision((r) => r + 1);
    }
    invalidateViewCache(scope);
    notifyWindowRuntimeRevision(scope);
  }, []);

  const [observerModeActive, setObserverModeState] = useState(false);
  const setObserverModeActive = useCallback((active: boolean) => {
    observerModeRef.current = active;
    setObserverModeState(active);
  }, []);

  // Full reset clear strictly for New Game / Load / Import / crash world-loss (`RC508-P2-04`, `RC-069`).
  const resetWorldCaches = useCallback((scope: WorldResetScope = "switch") => {
    pendingFrontendRef.current.drop();
    committedFrontendRef.current = null;
    committedFrontendRevRef.current = -1;
    webAutosaveTickRef.current = 0;
    webAutosaveSlotSeqRef.current = 0;
    webDirtyRef.current = false;
    tooltipCacheRef.current.clear();
    inFlightTooltipsRef.current.clear();
    resetWorldModuleCaches();
    summaryMetaMinAbsRef.current = Number.NEGATIVE_INFINITY;
    if (scope === "switch") {
      activeSeedRef.current = "0";
      summaryMetaRef.current = { year: 0, season: 0, seed: "0" };
      observerModeRef.current = false;
      setObserverModeState(false);
      setActiveOverlays([]);
    } else {
      summaryMetaRef.current = { year: 0, season: 0, seed: activeSeedRef.current };
    }
    setProvinceOffset(0);
    setErrorMessage(null);
    setWorldResetNonce((n) => n + 1);
    setRevision((r) => r + 1);
  }, []);

  useWorldSeedRehydration(client, worldResetNonce, activeSeedRef, summaryMetaRef);

  const openOverlay = useCallback((id: string, subject = "", payload: unknown = null) => {
    setActiveOverlays((prev) => [...prev.filter((item) => item.id !== id), { id, subject, payload }]);
  }, []);
  const closeOverlay = useCallback((id?: string) => {
    setActiveOverlays((prev) => (id === undefined ? prev.slice(0, -1) : prev.filter((item) => item.id !== id)));
  }, []);
  const postCommandRef = useRef<(command: Command, locale?: Locale) => Promise<WireReply>>(() => Promise.reject(new Error("SimSession not ready")));
  useEffect(() => {
    setSharedRevisionBump(bumpRevision);
    bindSharedSession({
      ensureClient: async (opts) => {
        const c = await waitForSharedClient();
        if (opts?.autoImportWorld !== false) { await ensureSharedGameDataLoaded(); await ensureSharedWorldLoaded(); }
        return borrowSharedClient(c);
      },
      bumpRevision, postCommand: (command) => postCommandRef.current(command),
    });
    return () => { clearSharedRevisionBump(bumpRevision); };
  }, [bumpRevision]);

  const loadBootData = useCallback((c: PortGameClient): void => {
    const superseded = (): boolean => clientRef.current !== c || reconnectingRef.current;
    setBootFailed(false);
    mutationQueueRef.current.pause();
    void ensureSharedGameDataLoaded((msg) => { if (!superseded()) setStatusMessage(msg); })
      .then(async () => {
        if (superseded()) return;
        await replayPersistedSettingsToClient(c, () => clientRef.current !== c).catch((err: unknown) => reportMutationFailure("replay_settings", err));
        if (superseded()) return;
        setStatusMessage(`${txStatus("Connected", "Đã kết nối", "已连接")} (${c.transport})`);
        bumpRevision();
      })
      .catch((err: unknown) => {
        if (superseded() || isTransientReconnectError(err)) return;
        setErrorMessage(err instanceof Error ? err.message : String(err));
        setBootFailed(true);
        setStatusMessage(txStatus("Data load failed", "Tải dữ liệu thất bại", "数据加载失败"));
      })
      .finally(() => {
        if (superseded()) return;
        mutationQueueRef.current.resume();
        if (!mutationQueueRef.current.isRunning) drainQueuedMutationsRef.current();
      });
  }, [bumpRevision, txStatus]);

  useEffect(() => {
    let cancelled = false;
    let activeClient: PortGameClient | null = null;
    const handshakeAbort = new AbortController();
    void createGameClient({ electron: { signal: handshakeAbort.signal } })
      .then((c) => {
        if (cancelled) {
          void c.dispose();
          return;
        }
        activeClient = c;
        clientRef.current = c;
        const lifecycleDeps = {
          isCancelled: () => cancelled, mutationQueue: mutationQueueRef.current,
          getReconnectGen: () => reconnectGenRef.current, bumpReconnectGen: () => ++reconnectGenRef.current,
          setReconnecting, resetWorldCaches, bumpRevision, setStatusMessage, setErrorMessage,
          drainQueuedMutations: () => drainQueuedMutationsRef.current(), getLocale: () => activeLocaleRef.current,
          replayPersistedSettings: () => replayPersistedSettingsToClient(c, () => cancelled), setBootFailed, clearClient: () => { if (clientRef.current === c) { clientRef.current = null; setClient(null); resetSharedSessionCachesIfOwner(c); } },
        };
        if (c instanceof ElectronGameClient) {
          attachElectronClientHandlers(c, lifecycleDeps);
          if (c.isDisposed) {
            return;
          }
        } else if (c instanceof WasmWorkerGameClient) {
          attachWasmRespawnHandlers(c, lifecycleDeps);
          if (c.isDisposed) return;
        }
        publishSharedClient(c);
        setClient(c);
        setTransport(c.transport);
        if (!reconnectingRef.current) {
          setStatusMessage(`${txStatus("Connected", "Đã kết nối", "已连接")} (${c.transport})`);
        }
        setRevision((r) => r + 1);
        loadBootData(c);
      })
      .catch((err: unknown) => {
        if (!cancelled && !(err instanceof DOMException && err.name === "AbortError")) {
          setErrorMessage(err instanceof Error ? err.message : String(err));
          setBootFailed(true);
          setStatusMessage(txStatus("Connection failed", "Kết nối thất bại", "连接失败"));
        }
      });
    return () => {
      cancelled = true;
      handshakeAbort.abort();
      clientRef.current = null;
      pendingFrontendRef.current.drop();
      pendingSettingsRef.current.drop();
      resetSharedSessionCachesIfOwner(activeClient);
      if (activeClient !== null) void activeClient.dispose();
    };
  }, [bootAttempt, bumpRevision, loadBootData, resetWorldCaches, setReconnecting, txStatus]);

  const {
    settings, activeLocale, wireLocale, summaryView, activeLens, activeSpeed, hasPlayer, travelerScope,
    mapSnapshot, provinces, playerView, playerHudSummary, playerViewSettled, viewError,
  } = useSessionViews({ client, busy, observerModeActive, provinceOffset, ledgerOpen, includeFullCharacterDetail });
  const summary = summaryView.data;
  const settledLivingCount = summary !== null && !summaryView.isStale && summaryView.error === null ? summary.living_count : null;
  // The title covers the HUD's error surfaces, so a failed world read has to reach its notice as well.
  const bootNotice = errorMessage ?? (summaryView.error !== null ? (viewError?.error ?? summaryView.error.message) : null);
  const bootRetryable = bootFailed || summaryView.error !== null;
  useEffect(() => {
    if (reconnecting || isDevOrE2eBoot()) return;
    setActiveOverlays((prev) => reconcileAutoTitle(prev, bootFailed && (client === null || client.isDisposed) ? 0 : settledLivingCount, bootNotice, bootRetryable));
  }, [activeOverlays, bootFailed, bootNotice, bootRetryable, client, reconnecting, settledLivingCount]);
  const retryBoot = useCallback((): void => {
    const c = clientRef.current;
    setErrorMessage(null);
    if (c === null || c.isDisposed) {
      setBootFailed(false);
      setClient(null);
      setStatusMessage(txStatus("Connecting simulation host...", "Đang kết nối máy chủ mô phỏng...", "正在连接模拟宿主..."));
      setBootAttempt((n) => n + 1);
      return;
    }
    if (bootFailed) loadBootData(c);
    bumpRevision(); // drops the failed views, so the shell and the title read them again
  }, [bootFailed, bumpRevision, loadBootData, txStatus]);
  activeLocaleRef.current = activeLocale;
  hasPlayerRef.current = hasPlayer;

  const triggerWebAutosave = useCallback(
    (serialize = true): Promise<boolean> =>
      runWebAutosaveRing({
        getClient: () => clientRef.current, getMeta: () => summaryMetaRef.current,
        isDirty: () => webDirtyRef.current, setDirty: (d) => { webDirtyRef.current = d; },
        nextSlotSeq: () => ++webAutosaveSlotSeqRef.current, mutationQueue: mutationQueueRef.current, serialize,
      }),
    [],
  );

  const recordSeasonAutosaveProgress = useCallback(
    (prevMeta: LiveWorldSaveMeta, nextYear: number, nextSeason: number, turnReceiptSeasons?: number | null): void => {
      const step = stepWebAutosaveCounter(webAutosaveTickRef.current, prevMeta, nextYear, nextSeason, turnReceiptSeasons);
      if (step.elapsedSeasons <= 0) return;
      webDirtyRef.current = true;
      webAutosaveTickRef.current = step.nextTicks;
      if (clientRef.current !== null && clientRef.current.transport !== "electron" && step.shouldAutosave) {
        void triggerWebAutosave(true);
      }
    },
    [triggerWebAutosave],
  );

  const postCommand = useCallback(
    (command: Command, localeOverride?: Locale): Promise<WireReply> =>
      mutationQueueRef.current.enqueue(async (): Promise<WireReply> => {
        busyRef.current = true; setBusy(true);
        const prevMeta = summaryMetaRef.current;
        try {
          const { reply, replacedWorld } = await executeSessionCommand(command, localeOverride ?? wireLocale, setStatusMessage);
          if (reply.kind === "error" || reply.kind === "sim_fault") return reply;
          setErrorMessage(null);
          if (reply.kind === "action_ack" || reply.kind === "season_report") dispatchReplyAudioCues(reply.audio_cues);
          if (replacedWorld) {
            markSharedWorldLoaded(true);
            resetWorldCaches(worldResetScopeFor(command.kind));
          } else {
            if (reply.kind === "season_report") {
              summaryMetaRef.current = { year: reply.year, season: reply.season, seed: activeSeedRef.current };
              summaryMetaMinAbsRef.current = calendarAbsSeason(reply.year, reply.season);
              recordSeasonAutosaveProgress(prevMeta, reply.year, reply.season, reply.turn_receipt?.seasons_elapsed);
              emitSeclusionTurnReceipt(reply, activeLocaleRef.current);
            } else if (!NON_WORLD_DIRTY_COMMANDS.has(command.kind)) {
              webDirtyRef.current = true;
            }
            bumpRevision(commandRevisionScope(command.kind));
          }
          if (command.kind === "new_game") { activeSeedRef.current = command.seed; summaryMetaRef.current = { ...summaryMetaRef.current, seed: command.seed }; }
          return reply;
        } finally { busyRef.current = false; setBusy(false); }
      }),
    [bumpRevision, recordSeasonAutosaveProgress, resetWorldCaches, wireLocale],
  );
  postCommandRef.current = postCommand;

  const fetchTooltipDetail = useCallback(
    (key: string, onResolved?: () => void): Promise<TooltipView | null> =>
      fetchTooltipWithDedup(
        clientRef.current, tooltipCacheRef.current, inFlightTooltipsRef.current,
        tooltipCacheKey(key, revision, activeLocale), key, wireLocale, setBoundedTooltip, onResolved,
      ),
    [activeLocale, revision, wireLocale],
  );
  const getCachedTooltip = useCallback(
    (key: string): TooltipView | null => tooltipCacheRef.current.get(tooltipCacheKey(key, revision, activeLocale)) ?? null,
    [activeLocale, revision],
  );
  const drainQueuedMutationsRef = useRef<() => void>(() => {});
  useEffect(() => {
    const q = mutationQueueRef.current;
    q.setOnIdle(() => drainQueuedMutationsRef.current());
    return () => { q.setOnIdle(null); };
  }, []);

  const summaryFrontendRef = useRef<FrontendBlock | null>(null);
  summaryFrontendRef.current = summary?.frontend ?? null;
  if (summary !== null && shouldAcceptSummaryMeta(summaryView.isStale, summary.year, summary.season, summaryMetaMinAbsRef.current)) {
    summaryMetaRef.current = { year: summary.year, season: summary.season, seed: activeSeedRef.current };
    summaryMetaMinAbsRef.current = calendarAbsSeason(summary.year, summary.season);
  }
  if (
    summary?.frontend !== undefined &&
    shouldAcceptCommittedFrontend(summaryView.isStale, summaryView.revision, committedFrontendRevRef.current, committedFrontendRef.current !== null)
  ) {
    committedFrontendRef.current = summary.frontend;
    committedFrontendRevRef.current = summaryView.revision ?? -1;
  }

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onPageHide = (): void => { void triggerWebAutosave(false); };
    window.addEventListener("pagehide", onPageHide);
    return () => window.removeEventListener("pagehide", onPageHide);
  }, [triggerWebAutosave]);

  // The queue rejects unsent work when the host restarts; the reconnect status already explains that case.
  const reportDroppedMutation = useCallback((err: unknown): void => {
    if (!isTransientReconnectError(err)) setErrorMessage(err instanceof Error ? err.message : String(err));
  }, []);

  const updateFrontend = useCallback(
    async (next: FrontendBlock, message?: string): Promise<void> => {
      const c = clientRef.current;
      if (c === null) return;
      const latestBase = committedFrontendRef.current ?? summaryFrontendRef.current;
      if (busyRef.current || reconnectingRef.current || mutationQueueRef.current.isRunning || mutationQueueRef.current.isPaused) {
        return pendingFrontendRef.current.merge((current) => coalescePendingFrontend(current, next, latestBase, message));
      }
      let effectiveNext = next;
      let effectiveMsg = message;
      const earlier = pendingFrontendRef.current.take();
      if (earlier !== null) {
        const merged = coalescePendingFrontend(earlier.entry, next, latestBase, message);
        effectiveNext = resolveDrainedFrontendBlock(merged, latestBase);
        effectiveMsg = merged.message;
      }
      const run = mutationQueueRef.current.enqueue(async () => {
        const active = clientRef.current;
        if (active === null) return;
        busyRef.current = true;
        setBusy(true);
        setErrorMessage(null);
        try {
          const res = await active.post(makeWireEnvelope({ kind: "command", command: { kind: "update_frontend", frontend: effectiveNext }, locale: wireLocale }, wireLocale));
          if (!res.ok) throw makeTransportError(res.error as SimErrorWithDomain);
          assertWireReplyOk(parseWireReply(res.payloadJson));
          committedFrontendRef.current = effectiveNext;
          committedFrontendRevRef.current = res.revision;
          bumpRevision("frontend");
          if (effectiveMsg !== undefined) setStatusMessage(effectiveMsg);
        } catch (err: unknown) {
          if (clientRef.current === active && !isTransientReconnectError(err) && !reconnectingRef.current) {
            setErrorMessage(err instanceof Error ? err.message : String(err));
          }
        } finally {
          busyRef.current = false;
          setBusy(false);
        }
      }).catch(reportDroppedMutation);
      earlier?.settleWith(run);
      return run;
    },
    [bumpRevision, reportDroppedMutation, wireLocale],
  );

  const patchSettings = useCallback(
    async (patch: SettingsPatch): Promise<void> => {
      const c = clientRef.current;
      if (c === null) return;
      if (busyRef.current || reconnectingRef.current || mutationQueueRef.current.isRunning || mutationQueueRef.current.isPaused) {
        return pendingSettingsRef.current.merge((current) => coalescePendingSettings(current, patch));
      }
      const earlier = pendingSettingsRef.current.take();
      const effectivePatch = earlier !== null ? coalescePendingSettings(earlier.entry, patch) : patch;
      const run = mutationQueueRef.current.enqueue(async () => {
        const active = clientRef.current;
        if (active === null) return;
        busyRef.current = true;
        setBusy(true);
        setErrorMessage(null);
        try {
          const loc = toWireLocale(effectivePatch.locale ?? activeLocale);
          const res = await active.post(makeWireEnvelope({ kind: "command", command: { kind: "update_settings", settings: effectivePatch }, locale: loc }, loc));
          if (!res.ok) throw makeTransportError(res.error as SimErrorWithDomain);
          const reply = parseWireReply(res.payloadJson);
          assertWireReplyOk(reply);
          void patchPersistedSettings(reply.kind === "settings" ? reply : effectivePatch);
          bumpRevision("settings");
          if (effectivePatch.locale !== null && effectivePatch.locale !== undefined && effectivePatch.locale.length > 0) {
            const nextLocale = effectivePatch.locale;
            activeLocaleRef.current = nextLocale;
            setStatusMessage(formatLocaleSwitchStatus(nextLocale));
          }
        } catch (err: unknown) {
          if (clientRef.current === active && !isTransientReconnectError(err) && !reconnectingRef.current) {
            setErrorMessage(err instanceof Error ? err.message : String(err));
          }
        } finally {
          busyRef.current = false;
          setBusy(false);
        }
      }).catch(reportDroppedMutation);
      earlier?.settleWith(run);
      return run;
    },
    [activeLocale, bumpRevision, reportDroppedMutation],
  );

  drainQueuedMutationsRef.current = () => {
    if (clientRef.current === null || clientRef.current.isDisposed || busyRef.current || reconnectingRef.current || mutationQueueRef.current.isRunning || mutationQueueRef.current.isPaused) return;
    const settingsPatch = pendingSettingsRef.current.take();
    if (settingsPatch !== null) {
      settingsPatch.settleWith(patchSettings(settingsPatch.entry));
      return;
    }
    const queued = pendingFrontendRef.current.take();
    if (queued !== null) {
      const remerged = resolveDrainedFrontendBlock(queued.entry, committedFrontendRef.current ?? summaryFrontendRef.current);
      queued.settleWith(updateFrontend(remerged, queued.entry.message));
    }
  };

  const importY200 = useCallback(async (): Promise<void> => {
    if (clientRef.current === null || busyRef.current || reconnectingRef.current) return;
    await mutationQueueRef.current.enqueue(async () => {
      const c = clientRef.current;
      if (c === null) return;
      busyRef.current = true; setBusy(true); setErrorMessage(null);
      setStatusMessage(txStatus("Ensuring game definitions loaded...", "Đang tải dữ liệu trò chơi...", "正在加载游戏数据..."));
      try {
        await executeImportY200(c, activeLocale, setStatusMessage);
        resetWorldCaches();
        setStatusMessage(txStatus("Y200 world imported", "Đã nhập thế giới Y200", "已导入 Y200 世界"));
      } catch (err: unknown) {
        if (clientRef.current === c && !isTransientReconnectError(err) && !reconnectingRef.current) {
          setErrorMessage(err instanceof Error ? err.message : String(err));
          setStatusMessage(txStatus("Import failed", "Nhập thế giới thất bại", "导入失败"));
        }
      } finally { busyRef.current = false; setBusy(false); }
    });
  }, [activeLocale, resetWorldCaches, txStatus]);

  const advanceSeason = useCallback(
    async (options?: AdvanceSeasonOptions): Promise<AdvanceSeasonResult> => {
      if (clientRef.current === null) return "stopped";
      if (busyRef.current || reconnectingRef.current || mutationQueueRef.current.isPaused) return "busy";
      return mutationQueueRef.current.enqueue(async (): Promise<AdvanceSeasonResult> => {
        const c = clientRef.current;
        if (c === null) return "stopped";
        busyRef.current = true; setBusy(true); setErrorMessage(null);
        const prevMeta = summaryMetaRef.current;
        let nextYear = prevMeta.year;
        let nextSeason = prevMeta.season;
        let sawSeasonMeta = false;
        let receiptSeasons: number | null | undefined;
        try {
          const command = buildAdvanceSeasonCommand(
            options?.observerOnly ?? (observerModeRef.current || !hasPlayerRef.current),
            options?.focusVerb ?? "cultivate", options?.targetId ?? null,
          );
          const out = await executeAdvanceSeasonRpc({
            client: c, command, wireLocale, activeLocale: activeLocaleRef.current, activeSpeed: summaryFrontendRef.current?.observer_last_run_speed ?? "1x",
            spoilerSafeDefault: summaryFrontendRef.current?.observer_auto_pause.spoiler_safe_duels ?? true,
            isReconnecting: () => reconnectingRef.current, formatBlocker: formatPendingRewardBlockerMessage,
            txPaused: () => txStatus("Paused", "Tạm dừng", "已暂停"),
            onMeta: (year, season, seasonsElapsed) => {
              sawSeasonMeta = true; nextYear = year; nextSeason = season; receiptSeasons = seasonsElapsed;
              summaryMetaRef.current = { year, season, seed: activeSeedRef.current };
              summaryMetaMinAbsRef.current = calendarAbsSeason(year, season);
            },
            onDirtyTick: () => recordSeasonAutosaveProgress(prevMeta, nextYear, nextSeason, sawSeasonMeta ? receiptSeasons : 1),
            onBumpRevision: () => bumpRevision("sim"), onError: setErrorMessage, onStatus: setStatusMessage,
          });
          return out;
        } catch (err: unknown) {
          if (clientRef.current === c && !isTransientReconnectError(err) && !reconnectingRef.current) setErrorMessage(err instanceof Error ? err.message : String(err));
          return "stopped";
        } finally { busyRef.current = false; setBusy(false); }
      });
    },
    [bumpRevision, recordSeasonAutosaveProgress, txStatus, wireLocale],
  );

  const clearErrorMessage = useCallback(() => { setErrorMessage(null); }, []);
  const unspentDaoPoints = hasPlayer && playerHudSummary?.alive === true ? Math.max(0, Math.floor(playerHudSummary.unspent_dao_points ?? 0)) : 0;
  const contextValue = useMemo<SimSessionContextValue>(
    () => ({ client, revision, bumpRevision, observerModeActive, setObserverModeActive, postCommand, openOverlay, closeOverlay, activeOverlays, viewError, retryBoot, unspentDaoPoints }),
    [activeOverlays, bumpRevision, client, closeOverlay, observerModeActive, openOverlay, postCommand, retryBoot, revision, setObserverModeActive, unspentDaoPoints, viewError],
  );

  return {
    client, contextValue, canImport: client !== null, transport, revision, worldResetNonce,
    observerModeActive, setObserverModeActive, bumpRevision, postCommand, openOverlay, closeOverlay, activeOverlays,
    provinceOffset, setProvinceOffset, busy, statusMessage, setStatusMessage, errorMessage, clearErrorMessage,
    settings, activeLocale, summary, activeLens, activeSpeed, travelerScope,
    mapSnapshot, provinces, playerView, playerHudSummary, playerViewSettled,
    realmSpecs, fetchTooltipDetail, getCachedTooltip, updateFrontend, patchSettings, importY200, advanceSeason,
  };
}
