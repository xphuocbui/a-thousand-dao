/**
 * Live simulation client hook connecting React shells to `SimHost` via `useView`,
 * handling `ImportGodotJson`, `UpdateFrontend`, `UpdateSettings`, `PassSeason`,
 * and cached `TooltipDetail` queries.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type {
  ClientTransport,
  CommandEnvelope,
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
import { PROVINCE_PAGE_SIZE } from "./ProvinceLedgerPanel.js";
import type { ObserverSpeed } from "../turn/TurnControls.js";

const Y200_FIXTURE_URL = "/fixtures/y200_prestate.json";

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

function parseWireReply(payloadJson: string): WireReply {
  return JSON.parse(payloadJson) as WireReply;
}

function toWireLocale(locale: string): Locale {
  if (locale === "vi" || locale === "zh_CN") {
    return locale;
  }
  return "en";
}

function makeWireEnvelope(req: WireRequest, locale: string): CommandEnvelope {
  return { kind: req.kind, locale: toWireLocale(locale), payloadJson: JSON.stringify(req) };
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

/** Owns the live `PortGameClient`, cached `useView` snapshots, and command dispatchers. */
export function useWorldSession() {
  const clientRef = useRef<PortGameClient | null>(null);
  const tooltipCacheRef = useRef<Map<string, TooltipView>>(new Map());

  const [client, setClient] = useState<PortGameClient | null>(null);
  const [transport, setTransport] = useState<ClientTransport>(() => detectClientTransport());
  const [revision, setRevision] = useState(0);
  const [provinceOffset, setProvinceOffset] = useState(0);
  const [busy, setBusy] = useState(false);
  const [statusMessage, setStatusMessage] = useState("Connecting simulation host...");
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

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
        setClient(c);
        setTransport(c.transport);
        setStatusMessage(`Connected (${c.transport})`);
        setRevision((r) => r + 1);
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
    () =>
      makeWireEnvelope(
        { kind: "view", view: { kind: "world_summary" }, locale: wireLocale },
        wireLocale,
      ),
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
    () =>
      makeWireEnvelope(
        { kind: "view", view: { kind: "map_snapshot", lens: activeLens }, locale: wireLocale },
        wireLocale,
      ),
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
    () =>
      makeWireEnvelope(
        {
          kind: "view",
          view: { kind: "province_list", offset: provinceOffset, limit: PROVINCE_PAGE_SIZE },
          locale: wireLocale,
        },
        wireLocale,
      ),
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

  const fetchTooltipDetail = useCallback(
    async (key: string, onResolved?: () => void): Promise<TooltipView | null> => {
      const cacheKey = `${revision}::${activeLocale}::${key}`;
      const cached = tooltipCacheRef.current.get(cacheKey);
      if (cached !== undefined) return cached;
      const c = clientRef.current;
      if (c === null) return null;
      const req: WireRequest = {
        kind: "view",
        view: { kind: "tooltip_detail", key },
        locale: activeLocale,
      };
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
    (key: string): TooltipView | null =>
      tooltipCacheRef.current.get(`${revision}::${activeLocale}::${key}`) ?? null,
    [activeLocale, revision],
  );

  const updateFrontend = useCallback(
    async (next: FrontendBlock, message?: string): Promise<void> => {
      const c = clientRef.current;
      if (c === null) return;
      setBusy(true);
      setErrorMessage(null);
      try {
        const req: WireRequest = {
          kind: "command",
          command: { kind: "update_frontend", frontend: next },
          locale: activeLocale,
        };
        const res = await c.post(makeWireEnvelope(req, activeLocale));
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
        const req: WireRequest = {
          kind: "command",
          command: { kind: "update_settings", settings: patch },
          locale: patch.locale ?? activeLocale,
        };
        const res = await c.post(makeWireEnvelope(req, patch.locale ?? activeLocale));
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
      const req: WireRequest = {
        kind: "command",
        command: { kind: "import_godot_json", json: jsonText },
        locale: activeLocale,
      };
      const res = await c.post(makeWireEnvelope(req, activeLocale), { timeoutMs: 60_000 });
      if (!res.ok) throw new Error(res.error.message);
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
      const req: WireRequest = {
        kind: "command",
        command: { kind: "pass_season", observer_only: true },
        locale: activeLocale,
      };
      const res = await c.post(makeWireEnvelope(req, activeLocale));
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

  return {
    canImport: client !== null,
    transport,
    revision,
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
    fetchTooltipDetail,
    getCachedTooltip,
    updateFrontend,
    patchSettings,
    importY200,
    advanceSeason,
  };
}
