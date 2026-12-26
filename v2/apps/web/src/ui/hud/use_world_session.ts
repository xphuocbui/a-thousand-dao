/**
 * Single authoritative `PortGameClient` React hook owning the live `SimHost` session,
 * cached `useView` snapshots, command dispatch, and overlay stack controls.
 */

import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import type {
  CharacterView,
  Command,
  FrontendBlock,
  Locale,
  MapSnapshotView,
  ProvinceListView,
  SettingsPatch,
  SettingsView,
  TooltipView,
  TravelerScope,
  WireReply,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { createGameClient, detectClientTransport } from "../../client/create_client.js";
import { ElectronGameClient } from "../../client/electron_client.js";
import type { PortGameClient, SimErrorWithDomain } from "../../client/port_protocol.js";
import { clearViewCache, invalidateViewCache, useView } from "../../client/use_view.js";
import { PSEUDO_LOCALE, trUiText, type SupportedUiLocale } from "../../l10n/index.js";
import {
  bindSharedSession,
  notifyWindowRuntimeRevision,
  resetWindowRuntimeState,
} from "../components/window_runtime.js";
import { saveNamedSlotFromHost } from "../overlays/game_menu_storage.js";
import { patchPersistedSettings } from "../settings/settings_helpers.js";
import {
  DEFAULT_SETTINGS,
  SHARED_CORE_DATA_FILES,
  borrowSharedClient,
  clearSharedRevisionBump,
  ensureSharedGameDataLoaded,
  ensureSharedWorldLoaded,
  getCachedSharedDataText,
  makePlaceholderTip,
  makeWireEnvelope,
  markSharedWorldLoaded,
  notifySharedRevision,
  numericProvId,
  parseWireReply,
  publishSharedClient,
  resetSharedSessionCachesIfOwner,
  setSharedRevisionBump,
  toWireLocale,
  waitForSharedClient,
} from "../shell/shared_session.js";
import {
  assertWireReplyOk,
  buildAdvanceSeasonCommand,
  executeImportY200,
  executeSessionCommand,
  setBoundedTooltip,
} from "../shell/session_ops.js";
import { SPEED_INTERVAL_MS } from "../shell/shell_host_helpers.js";
import type { ObserverSpeed } from "../turn/TurnControls.js";
import { parseRealmCurves, type RealmCurveSpec } from "./hud_format.js";
import { PROVINCE_PAGE_SIZE } from "./ProvinceLedgerPanel.js";
import {
  SessionMutationQueue,
  attachElectronClientHandlers,
  coalescePendingFrontend,
  coalescePendingSettings,
  fetchTooltipWithDedup,
  formatPendingRewardBlockerMessage,
  isTransientReconnectError,
  makeTransportError,
  replayPersistedSettingsToClient,
  resolveDrainedFrontendBlock,
  type PendingFrontendEntry,
} from "./session_mutation_queue.js";
import {
  SimSessionContext,
  selectActiveTravelerScope,
  useSimSession,
  type ActiveOverlayEntry,
  type AdvanceSeasonOptions,
  type AdvanceSeasonResult,
  type SimSessionContextValue,
} from "./world_session_types.js";

export {
  DEFAULT_SETTINGS, SHARED_CORE_DATA_FILES, SimSessionContext, borrowSharedClient,
  ensureSharedGameDataLoaded, ensureSharedWorldLoaded, getCachedSharedDataText,
  makePlaceholderTip, notifySharedRevision, numericProvId, useSimSession, waitForSharedClient,
  type ActiveOverlayEntry, type AdvanceSeasonOptions, type AdvanceSeasonResult, type SimSessionContextValue,
};

/** Owns the single app-wide `PortGameClient`, cached `useView` snapshots, commands, and overlays. */
export function useWorldSession() {
  const clientRef = useRef<PortGameClient | null>(null);
  const busyRef = useRef(false);
  const reconnectingRef = useRef(false);
  const reconnectGenRef = useRef(0);
  const hasPlayerRef = useRef(false);
  const observerModeRef = useRef(false);
  const tooltipCacheRef = useRef<Map<string, TooltipView>>(new Map());
  const inFlightTooltipsRef = useRef<Map<string, Promise<TooltipView | null>>>(new Map());
  const pendingFrontendRef = useRef<PendingFrontendEntry | null>(null);
  const pendingSettingsRef = useRef<SettingsPatch | null>(null);
  const mutationQueueRef = useRef<SessionMutationQueue>(new SessionMutationQueue());
  const activeLocaleRef = useRef<string>("en");
  const committedFrontendRef = useRef<FrontendBlock | null>(null);
  const committedFrontendRevRef = useRef(-1);
  const revisionRef = useRef(0);
  const webAutosaveTickRef = useRef(0);
  const webDirtyRef = useRef(false);

  const [client, setClient] = useState<PortGameClient | null>(null);
  const [transport, setTransport] = useState(() => detectClientTransport());
  const [revision, setRevision] = useState(0);
  const [worldResetNonce, setWorldResetNonce] = useState(0);
  const [provinceOffset, setProvinceOffset] = useState(0);
  const [busy, setBusy] = useState(false);
  const [statusMessage, setStatusMessage] = useState(() =>
    trUiText("en", "Connecting simulation host...", "Đang kết nối máy chủ mô phỏng...", "正在连接模拟宿主..."),
  );
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [activeOverlays, setActiveOverlays] = useState<ActiveOverlayEntry[]>([]);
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
      .catch(() => undefined);
    return () => { cancelled = true; };
  }, []);

  // Stale-while-revalidate bump: keeps last-good HUD/settings/map alive during re-fetch.
  const bumpRevision = useCallback(() => {
    tooltipCacheRef.current.clear();
    inFlightTooltipsRef.current.clear();
    invalidateViewCache();
    notifyWindowRuntimeRevision();
    setRevision((r) => r + 1);
  }, []);

  // Full reset clear strictly for New Game / Load / Import / crash world-loss (`RC508-P2-04`).
  const resetWorldCaches = useCallback(() => {
    pendingFrontendRef.current = null;
    committedFrontendRef.current = null;
    committedFrontendRevRef.current = -1;
    webAutosaveTickRef.current = 0;
    webDirtyRef.current = false;
    tooltipCacheRef.current.clear();
    inFlightTooltipsRef.current.clear();
    clearViewCache();
    resetWindowRuntimeState();
    setWorldResetNonce((n) => n + 1);
    setRevision((r) => r + 1);
  }, []);

  const [observerModeActive, setObserverModeState] = useState(false);
  const setObserverModeActive = useCallback((active: boolean) => {
    observerModeRef.current = active;
    setObserverModeState(active);
  }, []);

  const openOverlay = useCallback((id: string, subject = "", payload: unknown = null) => {
    setActiveOverlays((prev) => [...prev.filter((item) => item.id !== id), { id, subject, payload }]);
  }, []);
  const closeOverlay = useCallback((id?: string) => {
    setActiveOverlays((prev) => (id === undefined ? prev.slice(0, -1) : prev.filter((item) => item.id !== id)));
  }, []);
  const postCommandRef = useRef<(command: Command, locale?: Locale) => Promise<WireReply>>(
    () => Promise.reject(new Error("SimSession not ready")),
  );
  useEffect(() => {
    setSharedRevisionBump(bumpRevision);
    bindSharedSession({
      ensureClient: async (opts) => {
        const c = await waitForSharedClient();
        if (opts?.autoImportWorld !== false) { await ensureSharedGameDataLoaded(); await ensureSharedWorldLoaded(); }
        return borrowSharedClient(c);
      },
      bumpRevision,
      postCommand: (command) => postCommandRef.current(command),
    });
    return () => { clearSharedRevisionBump(bumpRevision); };
  }, [bumpRevision]);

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
        if (c instanceof ElectronGameClient) {
          attachElectronClientHandlers(c, {
            isCancelled: () => cancelled,
            mutationQueue: mutationQueueRef.current,
            getReconnectGen: () => reconnectGenRef.current,
            bumpReconnectGen: () => ++reconnectGenRef.current,
            setReconnecting: (v) => { reconnectingRef.current = v; },
            resetWorldCaches,
            bumpRevision,
            setStatusMessage,
            setErrorMessage,
            drainQueuedMutations: () => drainQueuedMutationsRef.current(),
            getLocale: () => activeLocaleRef.current,
            replayPersistedSettings: () => replayPersistedSettingsToClient(c, () => cancelled),
          });
        }
        publishSharedClient(c);
        setClient(c);
        setTransport(c.transport);
        setStatusMessage(`${txStatus("Connected", "Đã kết nối", "已连接")} (${c.transport})`);
        setRevision((r) => r + 1);
        mutationQueueRef.current.pause();
        void ensureSharedGameDataLoaded((msg) => {
          if (!cancelled) setStatusMessage(msg);
        })
          .then(async () => {
            if (cancelled || reconnectingRef.current) return;
            await replayPersistedSettingsToClient(c, () => cancelled).catch(() => undefined);
            if (!cancelled && !reconnectingRef.current) {
              setStatusMessage(`${txStatus("Connected", "Đã kết nối", "已连接")} (${c.transport})`);
              bumpRevision();
            }
          })
          .catch((err: unknown) => {
            if (cancelled || reconnectingRef.current) return;
            if (isTransientReconnectError(err)) return;
            const msg = err instanceof Error ? err.message : String(err);
            setErrorMessage(msg);
            setStatusMessage(txStatus("Data load failed", "Tải dữ liệu thất bại", "数据加载失败"));
          })
          .finally(() => {
            if (!reconnectingRef.current) {
              mutationQueueRef.current.resume();
              if (!cancelled && !mutationQueueRef.current.isRunning) {
                drainQueuedMutationsRef.current();
              }
            }
          });
      })
      .catch((err: unknown) => {
        if (!cancelled && !(err instanceof DOMException && err.name === "AbortError")) {
          setErrorMessage(err instanceof Error ? err.message : String(err));
          setStatusMessage(txStatus("Connection failed", "Kết nối thất bại", "连接失败"));
        }
      });
    return () => {
      cancelled = true;
      handshakeAbort.abort();
      clientRef.current = null;
      resetSharedSessionCachesIfOwner(activeClient);
      if (activeClient !== null) void activeClient.dispose();
    };
  }, [bumpRevision, resetWorldCaches, txStatus]);

  const settingsReq = useMemo(() => makeWireEnvelope({ kind: "view", view: { kind: "settings" }, locale: "en" }, "en"), []);
  const settingsView = useView<SettingsView>({
    client, revision, locale: "en", requestKey: "settings", request: settingsReq, isBusy: busy,
    decode: (json) => { const r = parseWireReply(json); return r.kind === "settings" ? r : DEFAULT_SETTINGS; },
  });
  const settings = settingsView.data ?? DEFAULT_SETTINGS;
  const activeLocale = settings.locale;
  activeLocaleRef.current = activeLocale;
  const wireLocale = toWireLocale(activeLocale);
  const reqOpts = { client, revision, locale: wireLocale, isBusy: busy };

  const summaryReq = useMemo(() => makeWireEnvelope({ kind: "view", view: { kind: "world_summary" }, locale: wireLocale }, wireLocale), [wireLocale]);
  const summaryView = useView<WorldSummaryView>({
    ...reqOpts, requestKey: "world_summary", request: summaryReq,
    decode: (json) => { const r = parseWireReply(json); if (r.kind !== "world_summary") throw new Error(`Unexpected reply kind: ${r.kind}`); return r; },
  });
  const summary = summaryView.data;
  const activeLens = summary?.frontend.observer_map_lens ?? "sect_realms";
  const rawSpeed = summary?.frontend.observer_last_run_speed ?? "1x";
  const activeSpeed: ObserverSpeed = rawSpeed in SPEED_INTERVAL_MS ? (rawSpeed as ObserverSpeed) : "1x";
  const hasPlayer = summary?.player_id !== null && summary?.player_id !== undefined && summary.player_id.length > 0;
  hasPlayerRef.current = hasPlayer;
  const travelerScope: TravelerScope = selectActiveTravelerScope(summary, observerModeActive);

  const mapReq = useMemo(() => makeWireEnvelope({ kind: "view", view: { kind: "map_snapshot", lens: activeLens }, locale: wireLocale }, wireLocale), [activeLens, wireLocale]);
  const mapView = useView<MapSnapshotView>({
    ...reqOpts, requestKey: `map_snapshot:${activeLens}`, request: mapReq,
    decode: (json) => { const r = parseWireReply(json); if (r.kind !== "map_snapshot") throw new Error(`Unexpected reply kind: ${r.kind}`); return r; },
  });

  const provReq = useMemo(() => makeWireEnvelope({ kind: "view", view: { kind: "province_list", offset: provinceOffset, limit: PROVINCE_PAGE_SIZE }, locale: wireLocale }, wireLocale), [provinceOffset, wireLocale]);
  const provincesView = useView<ProvinceListView>({
    ...reqOpts, requestKey: `province_list:${provinceOffset}`, request: provReq,
    decode: (json) => { const r = parseWireReply(json); if (r.kind !== "province_list") throw new Error(`Unexpected reply kind: ${r.kind}`); return r; },
  });

  const playerId = summary?.player_id ?? null;
  const playerReq = useMemo(
    () => playerId !== null && playerId.length > 0 ? makeWireEnvelope({ kind: "view", view: { kind: "character_detail", person_id: playerId }, locale: wireLocale }, wireLocale) : null,
    [playerId, wireLocale],
  );
  const playerViewState = useView<CharacterView>({
    client: playerReq !== null ? client : null, enabled: playerReq !== null, revision, locale: wireLocale, requestKey: `hud_player:${playerId ?? "none"}`, request: playerReq ?? summaryReq, isBusy: busy,
    decode: (json) => { const r = parseWireReply(json); if (r.kind !== "character_detail") throw new Error(`Unexpected reply kind: ${r.kind}`); return r; },
  });

  const postCommand = useCallback(
    (command: Command, localeOverride?: Locale): Promise<WireReply> =>
      mutationQueueRef.current.enqueue(async (): Promise<WireReply> => {
        busyRef.current = true;
        setBusy(true);
        try {
          const { reply, replacedWorld } = await executeSessionCommand(
            command,
            localeOverride ?? wireLocale,
            setStatusMessage,
          );
          if (reply.kind === "error" || reply.kind === "sim_fault") return reply;
          if (replacedWorld) {
            markSharedWorldLoaded(true);
            setProvinceOffset(0);
            resetWorldCaches();
          } else {
            bumpRevision();
          }
          return reply;
        } finally {
          busyRef.current = false;
          setBusy(false);
        }
      }),
    [bumpRevision, resetWorldCaches, wireLocale],
  );
  postCommandRef.current = postCommand;

  const fetchTooltipDetail = useCallback(
    (key: string, onResolved?: () => void): Promise<TooltipView | null> =>
      fetchTooltipWithDedup(
        clientRef.current, tooltipCacheRef.current, inFlightTooltipsRef.current,
        `${revision}::${activeLocale}::${key}`, key, wireLocale, setBoundedTooltip, onResolved,
      ),
    [activeLocale, revision, wireLocale],
  );

  const getCachedTooltip = useCallback(
    (key: string): TooltipView | null => tooltipCacheRef.current.get(`${revision}::${activeLocale}::${key}`) ?? null,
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
  revisionRef.current = revision;
  if (
    summary?.frontend !== undefined &&
    (committedFrontendRef.current === null || revision > committedFrontendRevRef.current)
  ) {
    committedFrontendRef.current = summary.frontend;
  }

  const triggerWebAutosave = useCallback(async (slotNum: number): Promise<void> => {
    const c = clientRef.current;
    if (c === null || c.transport === "electron" || !webDirtyRef.current) return;
    webDirtyRef.current = false;
    const slotId = `autosave_${((Math.max(1, slotNum) - 1) % 3) + 1}`;
    await saveNamedSlotFromHost(
      async (sid, lbl) => {
        const res = await c.post(makeWireEnvelope({ kind: "command", command: { kind: "save_to_slot", slot_id: sid, label: lbl }, locale: "en" }, "en"));
        return res.ok ? (parseWireReply(res.payloadJson) as { kind: string; ttd2_base64?: string }) : { kind: "error" };
      },
      slotId, `Autosave Y${summary?.year ?? 0}`, summary?.year ?? 0, summary?.season ?? 0,
    ).catch(() => undefined);
  }, [summary?.season, summary?.year]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onPageHide = (): void => { void triggerWebAutosave(webAutosaveTickRef.current + 1); };
    window.addEventListener("pagehide", onPageHide);
    return () => window.removeEventListener("pagehide", onPageHide);
  }, [triggerWebAutosave]);

  const updateFrontend = useCallback(
    async (next: FrontendBlock, message?: string): Promise<void> => {
      const c = clientRef.current;
      if (c === null) return;
      const latestBase = committedFrontendRef.current ?? summaryFrontendRef.current;
      if (busyRef.current || reconnectingRef.current || mutationQueueRef.current.isRunning) {
        pendingFrontendRef.current = coalescePendingFrontend(
          pendingFrontendRef.current,
          next,
          latestBase,
          message,
        );
        return;
      }
      let effectiveNext = next;
      let effectiveMsg = message;
      if (pendingFrontendRef.current !== null) {
        const merged = coalescePendingFrontend(pendingFrontendRef.current, next, latestBase, message);
        pendingFrontendRef.current = null;
        effectiveNext = resolveDrainedFrontendBlock(merged, latestBase);
        effectiveMsg = merged.message;
      }
      await mutationQueueRef.current.enqueue(async () => {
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
          committedFrontendRevRef.current = revisionRef.current + 1;
          bumpRevision();
          if (effectiveMsg !== undefined) setStatusMessage(effectiveMsg);
        } catch (err: unknown) {
          if (!isTransientReconnectError(err) && !reconnectingRef.current) {
            setErrorMessage(err instanceof Error ? err.message : String(err));
          }
        } finally {
          busyRef.current = false;
          setBusy(false);
        }
      });
    },
    [bumpRevision, wireLocale],
  );

  const patchSettings = useCallback(
    async (patch: SettingsPatch): Promise<void> => {
      const c = clientRef.current;
      if (c === null) return;
      if (busyRef.current || reconnectingRef.current || mutationQueueRef.current.isRunning) {
        pendingSettingsRef.current = coalescePendingSettings(pendingSettingsRef.current, patch);
        return;
      }
      let effectivePatch = patch;
      if (pendingSettingsRef.current !== null) {
        effectivePatch = coalescePendingSettings(pendingSettingsRef.current, patch);
        pendingSettingsRef.current = null;
      }
      await mutationQueueRef.current.enqueue(async () => {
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
          bumpRevision();
          if (effectivePatch.locale !== null && effectivePatch.locale !== undefined && effectivePatch.locale.length > 0) {
            setStatusMessage(`${txStatus("Locale", "Ngôn ngữ", "语言")}: ${effectivePatch.locale}`);
          }
        } catch (err: unknown) {
          if (!isTransientReconnectError(err) && !reconnectingRef.current) {
            setErrorMessage(err instanceof Error ? err.message : String(err));
          }
        } finally {
          busyRef.current = false;
          setBusy(false);
        }
      });
    },
    [activeLocale, bumpRevision, txStatus],
  );

  drainQueuedMutationsRef.current = () => {
    if (busyRef.current || reconnectingRef.current || mutationQueueRef.current.isRunning) return;
    if (pendingSettingsRef.current !== null) {
      const nextPatch = pendingSettingsRef.current;
      pendingSettingsRef.current = null;
      void patchSettings(nextPatch);
      return;
    }
    if (pendingFrontendRef.current !== null) {
      const queued = pendingFrontendRef.current;
      pendingFrontendRef.current = null;
      const remerged = resolveDrainedFrontendBlock(queued, committedFrontendRef.current ?? summaryFrontendRef.current);
      void updateFrontend(remerged, queued.message);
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
        setProvinceOffset(0); resetWorldCaches();
        setStatusMessage(txStatus("Y200 world imported", "Đã nhập thế giới Y200", "已导入 Y200 世界"));
      } catch (err: unknown) {
        if (!isTransientReconnectError(err) && !reconnectingRef.current) {
          setErrorMessage(err instanceof Error ? err.message : String(err));
          setStatusMessage(txStatus("Import failed", "Nhập thế giới thất bại", "导入失败"));
        }
      } finally { busyRef.current = false; setBusy(false); }
    });
  }, [activeLocale, resetWorldCaches, txStatus]);

  const advanceSeason = useCallback(
    async (options?: AdvanceSeasonOptions): Promise<AdvanceSeasonResult> => {
      if (clientRef.current === null) return "stopped";
      if (busyRef.current || reconnectingRef.current) return "busy";
      return mutationQueueRef.current.enqueue(async (): Promise<AdvanceSeasonResult> => {
        const c = clientRef.current;
        if (c === null) return "stopped";
        busyRef.current = true; setBusy(true); setErrorMessage(null);
        try {
          const command = buildAdvanceSeasonCommand(
            options?.observerOnly ?? (observerModeRef.current || !hasPlayerRef.current),
            options?.focusVerb ?? "cultivate",
            options?.targetId ?? null,
          );
          const res = await c.post(makeWireEnvelope({ kind: "command", command, locale: wireLocale }, wireLocale));
          if (!res.ok) {
            const errWithDomain = res.error as SimErrorWithDomain;
            const blockerMsg = formatPendingRewardBlockerMessage(errWithDomain.domainCode, activeLocaleRef.current);
            if (blockerMsg !== null) { setErrorMessage(blockerMsg); setStatusMessage(blockerMsg); bumpRevision(); return "stopped"; }
            throw makeTransportError(errWithDomain);
          }
          const reply = parseWireReply(res.payloadJson);
          const replyBlockerMsg = reply.kind === "error" ? formatPendingRewardBlockerMessage(reply.error.code, activeLocaleRef.current) : null;
          if (replyBlockerMsg !== null) { setErrorMessage(replyBlockerMsg); setStatusMessage(replyBlockerMsg); bumpRevision(); return "stopped"; }
          assertWireReplyOk(reply);
          webDirtyRef.current = true;
          webAutosaveTickRef.current += 1;
          bumpRevision();
          if (c.transport !== "electron" && webAutosaveTickRef.current % 4 === 0) {
            void triggerWebAutosave(Math.floor(webAutosaveTickRef.current / 4));
          }
          if (reply.kind === "season_report" && reply.blocker !== null) {
            setStatusMessage(`${txStatus("Paused", "Tạm dừng", "已暂停")}: ${reply.blocker.title}`);
            return "stopped";
          }
          return "ok";
        } catch (err: unknown) {
          if (!isTransientReconnectError(err) && !reconnectingRef.current) setErrorMessage(err instanceof Error ? err.message : String(err));
          return "stopped";
        } finally { busyRef.current = false; setBusy(false); }
      });
    },
    [bumpRevision, txStatus, wireLocale],
  );

  const clearErrorMessage = useCallback(() => { setErrorMessage(null); }, []);
  const contextValue = useMemo<SimSessionContextValue>(
    () => ({ client, revision, bumpRevision, observerModeActive, setObserverModeActive, postCommand, openOverlay, closeOverlay, activeOverlays }),
    [activeOverlays, bumpRevision, client, closeOverlay, observerModeActive, openOverlay, postCommand, revision, setObserverModeActive],
  );

  return {
    client, contextValue, canImport: client !== null, transport, revision, worldResetNonce,
    setObserverModeActive, bumpRevision, postCommand, openOverlay, closeOverlay, activeOverlays,
    provinceOffset, setProvinceOffset, busy, statusMessage, setStatusMessage, errorMessage, clearErrorMessage,
    settings, activeLocale, summary, activeLens, activeSpeed, travelerScope,
    mapSnapshot: mapView.data, provinces: provincesView.data, playerView: hasPlayer ? playerViewState.data : null,
    realmSpecs, fetchTooltipDetail, getCachedTooltip, updateFrontend, patchSettings, importY200, advanceSeason,
  };
}
