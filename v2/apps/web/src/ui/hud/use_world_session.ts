/**
 * Single authoritative `PortGameClient` React hook owning the live `SimHost` session,
 * cached `useView` snapshots, command dispatch, and overlay stack controls.
 */

import {
  createContext,
  useCallback,
  useContext,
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
  WireRequest,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { createGameClient, detectClientTransport } from "../../client/create_client.js";
import type { PortGameClient } from "../../client/port_protocol.js";
import { clearViewCache, useView } from "../../client/use_view.js";
import { bindSharedSession } from "../components/window_runtime.js";
import {
  SHARED_CORE_DATA_FILES,
  Y200_FIXTURE_URL,
  borrowSharedClient,
  clearSharedRevisionBump,
  ensureSharedGameDataLoaded,
  ensureSharedWorldLoaded,
  getCachedSharedDataText,
  makeWireEnvelope,
  markSharedWorldLoaded,
  notifySharedRevision,
  parseWireReply,
  publishSharedClient,
  resetSharedSessionCachesIfOwner,
  setSharedRevisionBump,
  toWireLocale,
  waitForSharedClient,
} from "../shell/shared_session.js";
import type { ObserverSpeed } from "../turn/TurnControls.js";
import { parseRealmCurves, type RealmCurveSpec } from "./hud_format.js";
import { PROVINCE_PAGE_SIZE } from "./ProvinceLedgerPanel.js";

export {
  SHARED_CORE_DATA_FILES,
  borrowSharedClient,
  ensureSharedGameDataLoaded,
  ensureSharedWorldLoaded,
  getCachedSharedDataText,
  notifySharedRevision,
  waitForSharedClient,
};

export const DEFAULT_SETTINGS: SettingsView = {
  locale: "en",
  audio_mute: false,
  audio_master: 100,
  audio_music: 80,
  audio_ambience: 70,
  audio_sfx: 90,
  audio_ui: 85,
  tooltip_delay: 0.3,
  tooltip_lock_delay: 1.0,
  tooltip_close_grace: 0.3,
  tooltip_warm_window: 0.5,
  tooltip_depth_max: 5,
  tooltip_lock: ["timer", "middle", "click"],
  reduced_motion: false,
  colorblind: false,
  fighter_style: "style_c",
};

/** Active overlay entry managed by `useWorldSession` and rendered by `ShellWindowHosts`. */
export interface ActiveOverlayEntry {
  readonly id: string;
  readonly subject: string;
  readonly payload: unknown;
}

/** React context surface exposing the single shared `PortGameClient` and overlay controls. */
export interface SimSessionContextValue {
  readonly client: PortGameClient | null;
  readonly revision: number;
  readonly bumpRevision: () => void;
  readonly postCommand: (command: Command, locale?: Locale) => Promise<WireReply>;
  readonly openOverlay: (id: string, subject?: string, payload?: unknown) => void;
  readonly closeOverlay: (id?: string) => void;
  readonly activeOverlays: readonly ActiveOverlayEntry[];
}

const DEFAULT_CONTEXT_VALUE: SimSessionContextValue = {
  client: null,
  revision: 0,
  bumpRevision: () => {},
  postCommand: () => Promise.reject(new Error("SimSessionContext not mounted")),
  openOverlay: () => {},
  closeOverlay: () => {},
  activeOverlays: [],
};

/** React context providing the single app-wide `SimHost` client and overlay APIs. */
export const SimSessionContext = createContext<SimSessionContextValue>(DEFAULT_CONTEXT_VALUE);

/** Reads the single shared `SimHost` session context. */
export function useSimSession(): SimSessionContextValue {
  return useContext(SimSessionContext);
}

export function numericProvId(rawId: string): number {
  const m = /^v?(\d+)$/.exec(rawId.trim());
  return m !== null ? Number.parseInt(m[1] ?? "0", 10) : 0;
}

export function makePlaceholderTip(key: string): TooltipView {
  return {
    key,
    title: key.replace(/[_:-]/g, " "),
    subtitle: "Loading...",
    body_markup: "",
    breakdown: null,
    wiki_slug: null,
  };
}

/** Owns the single app-wide `PortGameClient`, cached `useView` snapshots, commands, and overlays. */
export function useWorldSession() {
  const clientRef = useRef<PortGameClient | null>(null);
  const tooltipCacheRef = useRef<Map<string, TooltipView>>(new Map());

  const [client, setClient] = useState<PortGameClient | null>(null);
  const [transport, setTransport] = useState(() => detectClientTransport());
  const [revision, setRevision] = useState(0);
  const [provinceOffset, setProvinceOffset] = useState(0);
  const [busy, setBusy] = useState(false);
  const [statusMessage, setStatusMessage] = useState("Connecting simulation host...");
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [activeOverlays, setActiveOverlays] = useState<ActiveOverlayEntry[]>([]);
  const [realmSpecs, setRealmSpecs] = useState<readonly RealmCurveSpec[]>([]);

  useEffect(() => {
    let cancelled = false;
    void fetch("/assets/data/cultivation_realms.json")
      .then((res) => (res.ok ? (res.json() as Promise<unknown>) : null))
      .then((raw) => {
        if (!cancelled && raw !== null) {
          setRealmSpecs(parseRealmCurves(raw));
        }
      })
      .catch(() => undefined);
    return () => {
      cancelled = true;
    };
  }, []);

  const bumpRevision = useCallback(() => {
    tooltipCacheRef.current.clear();
    setRevision((r) => r + 1);
  }, []);

  const openOverlay = useCallback((id: string, subject = "", payload: unknown = null) => {
    setActiveOverlays((prev) => [...prev.filter((item) => item.id !== id), { id, subject, payload }]);
  }, []);

  const closeOverlay = useCallback((id?: string) => {
    setActiveOverlays((prev) =>
      id === undefined ? prev.slice(0, -1) : prev.filter((item) => item.id !== id),
    );
  }, []);

  useEffect(() => {
    setSharedRevisionBump(bumpRevision);
    bindSharedSession({
      ensureClient: async () => {
        const c = await waitForSharedClient();
        await ensureSharedGameDataLoaded();
        await ensureSharedWorldLoaded();
        return borrowSharedClient(c);
      },
      bumpRevision,
    });
    return () => {
      clearSharedRevisionBump(bumpRevision);
    };
  }, [bumpRevision]);

  useEffect(() => {
    let cancelled = false;
    let activeClient: PortGameClient | null = null;
    void createGameClient()
      .then((c) => {
        if (cancelled) {
          void c.dispose();
          return;
        }
        activeClient = c;
        clientRef.current = c;
        publishSharedClient(c);
        setClient(c);
        setTransport(c.transport);
        setStatusMessage(`Connected (${c.transport})`);
        setRevision((r) => r + 1);
        void ensureSharedGameDataLoaded().catch(() => undefined);
      })
      .catch((err: unknown) => {
        if (!cancelled) {
          setErrorMessage(err instanceof Error ? err.message : String(err));
          setStatusMessage("Connection failed");
        }
      });
    return () => {
      cancelled = true;
      clientRef.current = null;
      resetSharedSessionCachesIfOwner(activeClient);
      if (activeClient !== null) void activeClient.dispose();
    };
  }, []);

  const settingsReq = useMemo(
    () => makeWireEnvelope({ kind: "view", view: { kind: "settings" }, locale: "en" }, "en"),
    [],
  );
  const settingsView = useView<SettingsView>({
    client,
    revision,
    locale: "en",
    requestKey: "settings",
    request: settingsReq,
    isBusy: busy,
    decode: (json) => {
      const r = parseWireReply(json);
      return r.kind === "settings" ? r : DEFAULT_SETTINGS;
    },
  });
  const settings = settingsView.data ?? DEFAULT_SETTINGS;
  const activeLocale = settings.locale;
  const wireLocale = toWireLocale(activeLocale);

  const summaryReq = useMemo(
    () => makeWireEnvelope({ kind: "view", view: { kind: "world_summary" }, locale: wireLocale }, wireLocale),
    [wireLocale],
  );
  const summaryView = useView<WorldSummaryView>({
    client,
    revision,
    locale: wireLocale,
    requestKey: "world_summary",
    request: summaryReq,
    isBusy: busy,
    decode: (json) => {
      const r = parseWireReply(json);
      if (r.kind !== "world_summary") throw new Error(`Unexpected reply kind: ${r.kind}`);
      return r;
    },
  });
  const summary = summaryView.data;
  const activeLens = summary?.frontend.observer_map_lens ?? "sect_realms";
  const activeSpeed = (summary?.frontend.observer_last_run_speed ?? "1x") as ObserverSpeed;
  const travelerScope: TravelerScope = summary?.frontend.map_traveler_filter.observer ?? "watched";

  const mapReq = useMemo(
    () => makeWireEnvelope({ kind: "view", view: { kind: "map_snapshot", lens: activeLens }, locale: wireLocale }, wireLocale),
    [activeLens, wireLocale],
  );
  const mapView = useView<MapSnapshotView>({
    client,
    revision,
    locale: wireLocale,
    requestKey: `map_snapshot:${activeLens}`,
    request: mapReq,
    isBusy: busy,
    decode: (json) => {
      const r = parseWireReply(json);
      if (r.kind !== "map_snapshot") throw new Error(`Unexpected reply kind: ${r.kind}`);
      return r;
    },
  });

  const provReq = useMemo(
    () => makeWireEnvelope({ kind: "view", view: { kind: "province_list", offset: provinceOffset, limit: PROVINCE_PAGE_SIZE }, locale: wireLocale }, wireLocale),
    [provinceOffset, wireLocale],
  );
  const provincesView = useView<ProvinceListView>({
    client,
    revision,
    locale: wireLocale,
    requestKey: `province_list:${provinceOffset}`,
    request: provReq,
    isBusy: busy,
    decode: (json) => {
      const r = parseWireReply(json);
      if (r.kind !== "province_list") throw new Error(`Unexpected reply kind: ${r.kind}`);
      return r;
    },
  });

  const playerId = summary?.player_id ?? null;
  const playerReq = useMemo(
    () =>
      playerId !== null && playerId.length > 0
        ? makeWireEnvelope(
            { kind: "view", view: { kind: "character_detail", person_id: playerId }, locale: wireLocale },
            wireLocale,
          )
        : null,
    [playerId, wireLocale],
  );
  const playerViewState = useView<CharacterView>({
    client: playerReq !== null ? client : null,
    revision,
    locale: wireLocale,
    requestKey: `hud_player:${playerId ?? "none"}`,
    request: playerReq ?? summaryReq,
    isBusy: busy,
    decode: (json) => {
      const r = parseWireReply(json);
      if (r.kind !== "character_detail") throw new Error(`Unexpected reply kind: ${r.kind}`);
      return r;
    },
  });

  const postCommand = useCallback(
    async (command: Command, localeOverride?: Locale): Promise<WireReply> => {
      const c = await waitForSharedClient();
      const loc = localeOverride ?? wireLocale;
      const req: WireRequest = { kind: "command", command, locale: loc };
      const res = await c.post(makeWireEnvelope(req, loc));
      if (!res.ok) throw new Error(res.error.message);
      const reply = parseWireReply(res.payloadJson);
      bumpRevision();
      return reply;
    },
    [bumpRevision, wireLocale],
  );

  const fetchTooltipDetail = useCallback(
    async (key: string, onResolved?: () => void): Promise<TooltipView | null> => {
      const cacheKey = `${revision}::${activeLocale}::${key}`;
      const cached = tooltipCacheRef.current.get(cacheKey);
      if (cached !== undefined) return cached;
      const c = clientRef.current;
      if (c === null) return null;
      const req: WireRequest = { kind: "view", view: { kind: "tooltip_detail", key }, locale: activeLocale };
      const res = await c.post(makeWireEnvelope(req, activeLocale));
      if (!res.ok) return null;
      const reply = parseWireReply(res.payloadJson);
      if (reply.kind !== "tooltip_detail") return null;
      tooltipCacheRef.current.set(cacheKey, reply);
      onResolved?.();
      return reply;
    },
    [activeLocale, revision],
  );

  const getCachedTooltip = useCallback(
    (key: string): TooltipView | null => tooltipCacheRef.current.get(`${revision}::${activeLocale}::${key}`) ?? null,
    [activeLocale, revision],
  );

  const updateFrontend = useCallback(
    async (next: FrontendBlock, message?: string): Promise<void> => {
      const c = clientRef.current;
      if (c === null) return;
      setBusy(true);
      setErrorMessage(null);
      try {
        const res = await c.post(makeWireEnvelope({ kind: "command", command: { kind: "update_frontend", frontend: next }, locale: activeLocale }, activeLocale));
        if (!res.ok) throw new Error(res.error.message);
        setRevision((r) => r + 1);
        if (message !== undefined) setStatusMessage(message);
      } catch (err: unknown) {
        setErrorMessage(err instanceof Error ? err.message : String(err));
      } finally {
        setBusy(false);
      }
    },
    [activeLocale],
  );

  const patchSettings = useCallback(
    async (patch: SettingsPatch): Promise<void> => {
      const c = clientRef.current;
      if (c === null) return;
      setBusy(true);
      setErrorMessage(null);
      try {
        const loc = patch.locale ?? activeLocale;
        const res = await c.post(makeWireEnvelope({ kind: "command", command: { kind: "update_settings", settings: patch }, locale: loc }, loc));
        if (!res.ok) throw new Error(res.error.message);
        setRevision((r) => r + 1);
        if (patch.locale !== null) setStatusMessage(`Locale: ${patch.locale}`);
      } catch (err: unknown) {
        setErrorMessage(err instanceof Error ? err.message : String(err));
      } finally {
        setBusy(false);
      }
    },
    [activeLocale],
  );

  const importY200 = useCallback(async (): Promise<void> => {
    const c = clientRef.current;
    if (c === null || busy) return;
    setBusy(true);
    setErrorMessage(null);
    setStatusMessage("Fetching Y200 fixture...");
    try {
      const response = await fetch(Y200_FIXTURE_URL);
      if (!response.ok) throw new Error(`HTTP ${response.status} loading ${Y200_FIXTURE_URL}`);
      const jsonText = await response.text();
      setStatusMessage("Importing Y200 world...");
      const res = await c.post(makeWireEnvelope({ kind: "command", command: { kind: "import_godot_json", json: jsonText }, locale: activeLocale }, activeLocale), { timeoutMs: 60_000 });
      if (!res.ok) throw new Error(res.error.message);
      markSharedWorldLoaded(true);
      clearViewCache();
      tooltipCacheRef.current.clear();
      setProvinceOffset(0);
      setRevision((r) => r + 1);
      setStatusMessage("Y200 world imported");
    } catch (err: unknown) {
      setErrorMessage(err instanceof Error ? err.message : String(err));
      setStatusMessage("Import failed");
    } finally {
      setBusy(false);
    }
  }, [activeLocale, busy]);

  const advanceSeason = useCallback(async (): Promise<boolean> => {
    const c = clientRef.current;
    if (c === null) return false;
    setBusy(true);
    try {
      const res = await c.post(makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: true }, locale: activeLocale }, activeLocale));
      if (!res.ok) throw new Error(res.error.message);
      setRevision((r) => r + 1);
      return true;
    } catch (err: unknown) {
      setErrorMessage(err instanceof Error ? err.message : String(err));
      return false;
    } finally {
      setBusy(false);
    }
  }, [activeLocale]);

  const contextValue = useMemo<SimSessionContextValue>(
    () => ({ client, revision, bumpRevision, postCommand, openOverlay, closeOverlay, activeOverlays }),
    [activeOverlays, bumpRevision, client, closeOverlay, openOverlay, postCommand, revision],
  );

  return {
    client,
    contextValue,
    canImport: client !== null,
    transport,
    revision,
    bumpRevision,
    postCommand,
    openOverlay,
    closeOverlay,
    activeOverlays,
    provinceOffset,
    setProvinceOffset,
    busy,
    statusMessage,
    setStatusMessage,
    errorMessage,
    settings,
    activeLocale,
    summary,
    activeLens,
    activeSpeed,
    travelerScope,
    mapSnapshot: mapView.data,
    provinces: provincesView.data,
    playerView: playerId !== null && playerId.length > 0 ? playerViewState.data : null,
    realmSpecs,
    fetchTooltipDetail,
    getCachedTooltip,
    updateFrontend,
    patchSettings,
    importY200,
    advanceSeason,
  };
}
