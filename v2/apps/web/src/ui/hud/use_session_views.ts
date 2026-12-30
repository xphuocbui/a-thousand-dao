/** The five shell views of `useWorldSession`, each refetched only when a store it reads changes. */

import { useCallback, useEffect, useMemo, useRef } from "react";
import type {
  CharacterView, CommandEnvelope, Locale, MapSnapshotView, PlayerHudSummaryView, ProvinceListView,
  SettingsView, TravelerScope, ViewReq, WireReply, WorldSummaryView,
} from "@ttd/bridge-types";
import type { PortGameClient, SimErrorWithDomain } from "../../client/port_protocol.js";
import { useView, type ViewSnapshot } from "../../client/use_view.js";
import { viewRevisionDeps } from "../../client/use_view_revisions.js";
import type { QueryErrorSource } from "../components/QueryErrorNotice.js";
import type { UiLang } from "../components/panel_styles.js";
import { formatUserCommandError } from "../components/window_runtime_helpers.js";
import { DEFAULT_SETTINGS, makeWireEnvelope, parseWireReply, toWireLocale } from "../shell/shared_session.js";
import { SPEED_INTERVAL_MS, type ObserverSpeed } from "../shell/shell_host_helpers.js";
import { PROVINCE_PAGE_SIZE } from "./ProvinceLedgerPanel.js";
import {
  decodePlayerHudReply,
  isUnsupportedHudSummaryError,
  withFormationIssuePreflight,
  type DecodedPlayerHud,
} from "./player_hud_adapter.js";
import { selectActiveTravelerScope } from "./world_session_types.js";

export interface SessionViewsOptions {
  readonly client: PortGameClient | null;
  readonly busy: boolean;
  readonly observerModeActive: boolean;
  readonly provinceOffset: number;
  /** The province ledger is the only reader of `province_list`, so it is fetched only while open. */
  readonly ledgerOpen: boolean;
  /** Opt-in override for callers that genuinely need full `character_detail` instead of lightweight `player_hud_summary`. */
  readonly includeFullCharacterDetail?: boolean;
}

export interface SessionViews {
  readonly settings: SettingsView;
  readonly activeLocale: string;
  readonly wireLocale: Locale;
  readonly summaryView: ViewSnapshot<WorldSummaryView>;
  readonly activeLens: string;
  readonly activeSpeed: ObserverSpeed;
  readonly hasPlayer: boolean;
  readonly travelerScope: TravelerScope;
  readonly mapSnapshot: MapSnapshotView | null;
  readonly provinces: ProvinceListView | null;
  readonly playerView: CharacterView | null;
  /** Raw lightweight `PlayerHudSummaryView` when served by `player_hud_summary` (`T-147`). */
  readonly playerHudSummary: PlayerHudSummaryView | null;
  /** False while `playerView` or the summary still lags the current season, so HUD deltas wait for both. */
  readonly playerViewSettled: boolean;
  /** First failed shell view with a Retry for all failed ones, or null while everything is healthy. */
  readonly viewError: QueryErrorSource | null;
}

function useWireView(view: ViewReq, locale: Locale): CommandEnvelope {
  const viewKey = JSON.stringify(view);
  return useMemo(
    () => makeWireEnvelope({ kind: "view", view: JSON.parse(viewKey) as ViewReq, locale }, locale),
    [locale, viewKey],
  );
}

function decodeKind<K extends WireReply["kind"]>(kind: K): (json: string) => Extract<WireReply, { readonly kind: K }> {
  return (json) => {
    const reply = parseWireReply(json);
    if (reply.kind === "error") throw new Error(reply.error.message);
    if (reply.kind !== kind) throw new Error(`Unexpected reply kind: ${reply.kind}`);
    return reply as Extract<WireReply, { readonly kind: K }>;
  };
}

function decodeSettings(json: string): SettingsView {
  const reply = parseWireReply(json);
  return reply.kind === "settings" ? reply : DEFAULT_SETTINGS;
}
const decodeSummary = decodeKind("world_summary");
const decodeMap = decodeKind("map_snapshot");
const decodeProvinces = decodeKind("province_list");
const decodeCharacter = decodeKind("character_detail");

/** Loads settings, world summary, map, province ledger page and lightweight player HUD vitals for the shell. */
export function useSessionViews(options: SessionViewsOptions): SessionViews {
  const { client, busy, observerModeActive, provinceOffset, ledgerOpen, includeFullCharacterDetail = false } = options;

  const settingsView = useView<SettingsView>({
    client, isBusy: busy, locale: "en", requestKey: "settings", dependsOn: viewRevisionDeps("settings"),
    request: useWireView({ kind: "settings" }, "en"), decode: decodeSettings,
  });
  const settings = settingsView.data ?? DEFAULT_SETTINGS;
  const activeLocale = settings.locale;
  const wireLocale = toWireLocale(activeLocale);
  const shared = { client, isBusy: busy, locale: wireLocale };

  const summaryView = useView<WorldSummaryView>({
    ...shared, requestKey: "world_summary", dependsOn: viewRevisionDeps("world_summary"),
    request: useWireView({ kind: "world_summary" }, wireLocale), decode: decodeSummary,
  });
  const summary = summaryView.data;
  const activeLens = summary?.frontend.observer_map_lens ?? "sect_realms";
  const rawSpeed = summary?.frontend.observer_last_run_speed ?? "1x";
  const activeSpeed: ObserverSpeed = rawSpeed in SPEED_INTERVAL_MS ? (rawSpeed as ObserverSpeed) : "1x";
  const playerId = summary?.player_id ?? "";
  const hasPlayer = playerId.length > 0;

  const mapView = useView<MapSnapshotView>({
    ...shared, requestKey: `map_snapshot:${activeLens}`, dependsOn: viewRevisionDeps("map_snapshot"),
    request: useWireView({ kind: "map_snapshot", lens: activeLens }, wireLocale), decode: decodeMap,
  });
  const provincesView = useView<ProvinceListView>({
    ...shared, enabled: ledgerOpen, requestKey: `province_list:${provinceOffset}`, dependsOn: viewRevisionDeps("province_list"),
    request: useWireView({ kind: "province_list", offset: provinceOffset, limit: PROVINCE_PAGE_SIZE }, wireLocale), decode: decodeProvinces,
  });
  const unsupportedClientsRef = useRef(new WeakSet<PortGameClient>());
  const latchedUnsupported = client !== null && unsupportedClientsRef.current.has(client);
  const playerHudState = useView<DecodedPlayerHud>({
    ...shared,
    enabled: hasPlayer && !includeFullCharacterDetail && !latchedUnsupported,
    requestKey: `hud_player_summary:${playerId}`,
    dependsOn: viewRevisionDeps("player_hud_summary"),
    request: useWireView({ kind: "player_hud_summary", person_id: playerId }, wireLocale),
    decode: decodePlayerHudReply,
  });
  const detectedUnsupported = isUnsupportedHudSummaryError(playerHudState.error);
  useEffect(() => {
    if (client !== null && detectedUnsupported) {
      unsupportedClientsRef.current.add(client);
    }
  }, [client, detectedUnsupported]);
  const useFullCharacterDetail =
    includeFullCharacterDetail || latchedUnsupported || detectedUnsupported;
  const fullPlayerState = useView<CharacterView>({
    ...shared,
    enabled: hasPlayer && useFullCharacterDetail,
    requestKey: `hud_player:${playerId}`,
    dependsOn: viewRevisionDeps("character_detail"),
    request: useWireView({ kind: "character_detail", person_id: playerId }, wireLocale),
    decode: decodeCharacter,
  });
  const activePlayerState: ViewSnapshot<unknown> = useFullCharacterDetail ? fullPlayerState : playerHudState;
  const formationIssue = summary?.advisor?.formation_issue === true;
  const rawProjectedPlayer = playerHudState.data?.character ?? null;
  const projectedPlayerView = useMemo<CharacterView | null>(
    () =>
      rawProjectedPlayer === null
        ? null
        : withFormationIssuePreflight(rawProjectedPlayer, formationIssue),
    [formationIssue, rawProjectedPlayer],
  );
  const playerView = !hasPlayer
    ? null
    : useFullCharacterDetail
      ? fullPlayerState.data
      : projectedPlayerView;
  const playerHudSummary =
    !hasPlayer || useFullCharacterDetail ? null : (playerHudState.data?.hudSummary ?? null);

  const all: readonly ViewSnapshot<unknown>[] = [summaryView, mapView, activePlayerState, provincesView, settingsView];
  const allRef = useRef(all);
  allRef.current = all;
  const retryFailed = useCallback(() => { for (const v of allRef.current) if (v.error !== null) v.refetch(); }, []);
  const failed = all.find((v) => v.error !== null);
  const failure = failed?.error ?? null;
  const failedData = failed?.data ?? null;
  const viewError = useMemo<QueryErrorSource | null>(() => (failure === null ? null : {
    data: failedData,
    error: formatUserCommandError({
      ok: false, message: failure.message, errorCode: (failure as SimErrorWithDomain).domainCode ?? failure.code,
    }, wireLocale as UiLang),
    refetch: retryFailed,
  }), [failedData, failure, retryFailed, wireLocale]);

  return {
    settings, activeLocale, wireLocale, summaryView, activeLens, activeSpeed, hasPlayer, viewError,
    travelerScope: selectActiveTravelerScope(summary, observerModeActive),
    mapSnapshot: mapView.data, provinces: provincesView.data, playerView, playerHudSummary,
    playerViewSettled: !summaryView.isStale && (!hasPlayer || (playerView !== null && !activePlayerState.isStale)),
  };
}
