/**
 * v1 Places Atlas (`V15` PL-01..09). `PlacesAtlasBody` is mounted by the `places`
 * WindowHost route; the `places_panel` overlay forwards legacy entry points to that
 * window and only docks a panel of its own when no shell router is bound.
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import type { CharacterView, DaoDoView, PlaceDetailView, ProvinceDetailView, ProvinceRow } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { fold } from "../../l10n/text_norm.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { PlaceLandPlate } from "../components/PlaceLandPlate.js";
import { PlacesDiscoverySection, PlacesGreatProjectSection } from "./places_discovery_section.js";
import { TELEPORT_ARRAY_PLACE_IDS, hasBlinkMarkCapability } from "./map_context_actions.js";
import {
  FILTER_TABS,
  PlacesFooterBar,
  PlacesHereCard,
  PlacesLedgerList,
  SORT_OPTIONS,
  filterLedgerRows,
  sortLedgerRows,
  type PlacesCategoryFilter,
  type PlacesSortMode,
} from "./PlacesLedgerList.js";
import { initialPlacesViewState, normalizePlaceSubject, savePlacesViewState, useLedgerScrollMemory } from "./places_view_state.js";
import { PlacesDockHeader, PlacesPagerBar, usePlacesWindowHandoff } from "./places_window_chrome.js";
import "./places_panel.css";
import {
  buildPlacesLedgerRows,
  fetchAllLiveProvinces,
  getCachedLiveProvinces,
  useStaticProvinceAtlas,
} from "./world_static_atlas.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
  getWindowRuntimeEpoch,
  jumpToProvinceTile,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "places_panel",
  zLayer: "places",
};

const PAGE_SIZE = 40;

const ROUTE_CARD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  padding: "5px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-card)",
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-ink-dark)",
};

export interface PlacesAtlasBodyProps {
  readonly subject: string;
  /** Dismisses the surrounding surface before navigating away (no-op inside WindowHost). */
  readonly onClose: () => void;
  readonly onBusyChange?: (busy: boolean) => void;
  readonly onCountChange?: (count: number) => void;
}

/** Searchable, sortable ledger of known places with route, land plate and actions. */
export function PlacesAtlasBody({ subject, onClose, onBusyChange, onCountChange }: PlacesAtlasBodyProps) {
  const lang = useWindowLocale();
  const { revision, observerModeActive, openOverlay } = useSimSession();
  const staticAtlas = useStaticProvinceAtlas(lang);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const initialClean = normalizePlaceSubject(subject);
  const lastSyncedSubjectRef = useRef<string>(initialClean);
  const lastSyncedPlaceRef = useRef<string>("");

  const [initial] = useState(() => initialPlacesViewState(getWindowRuntimeEpoch().worldResetEpoch, initialClean));
  const [selectedProvId, setSelectedProvId] = useState(initial.selectedProvId);
  const [selectedPlaceId, setSelectedPlaceId] = useState(initial.selectedPlaceId);
  const [searchText, setSearchText] = useState(initial.searchText);
  const [catFilter, setCatFilter] = useState<PlacesCategoryFilter>(initial.catFilter);
  const [sortMode, setSortMode] = useState<PlacesSortMode>(initial.sortMode);
  const [collapsedRegions, setCollapsedRegions] = useState(initial.collapsedRegions);
  const [routePosture, setRoutePosture] = useState<"fastest" | "safest">("fastest");
  const [pageIdx, setPageIdx] = useState(initial.pageIdx);
  const [detailsExpanded, setDetailsExpanded] = useState(initial.detailsExpanded);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [allProvinces, setAllProvinces] = useState<readonly ProvinceRow[]>(() => getCachedLiveProvinces(revision, lang) ?? []);
  const [provincesError, setProvincesError] = useState<string | null>(null);
  const [provincesRetryNonce, setProvincesRetryNonce] = useState(0);

  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "places_player_loc",
    { kind: "character_detail", person_id: null },
  );
  const daoQuery = useWindowQuery<DaoDoView & { readonly kind: "dao_do_state" }>(
    "places_player_dao",
    { kind: "dao_do_state", person_id: null },
    !observerModeActive,
  );
  const playerLocId = playerQuery.data?.location_id ?? null;

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        ev.preventDefault();
        searchInputRef.current?.focus();
        searchInputRef.current?.select();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  useEffect(() => {
    const hit = provincesRetryNonce === 0 ? getCachedLiveProvinces(revision, lang) : null;
    if (hit !== null) {
      setAllProvinces(hit);
      return;
    }
    let cancelled = false;
    setProvincesError(null);
    void fetchAllLiveProvinces(revision, lang)
      .then((rows) => {
        if (!cancelled) setAllProvinces(rows);
      })
      .catch((err: unknown) => {
        if (!cancelled) setProvincesError(err instanceof Error ? err.message : String(err));
      });
    return () => {
      cancelled = true;
    };
  }, [lang, provincesRetryNonce, revision]);

  useEffect(() => {
    const clean = normalizePlaceSubject(subject);
    if (clean === lastSyncedSubjectRef.current) return;
    lastSyncedSubjectRef.current = clean;
    if (/^v\d+$/i.test(clean)) {
      setSelectedProvId(clean);
      setSelectedPlaceId("");
      return;
    }
    if (/^l\d+$/i.test(clean)) {
      setSelectedPlaceId(clean);
      setDetailsExpanded(true);
    }
  }, [subject]);

  const activeProvId = selectedProvId || allProvinces[0]?.id || "v1";
  const provDetailQuery = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `places_atlas_prov:${activeProvId}`,
    { kind: "province_detail", province_id: activeProvId },
    activeProvId.length > 0,
  );

  const resolvedPlaceId = useMemo(() => {
    if (/^l\d+$/i.test(selectedPlaceId)) return selectedPlaceId;
    if (playerLocId !== null && /^l\d+$/i.test(playerLocId)) return playerLocId.toLowerCase();
    const firstLive = provDetailQuery.data?.places[0]?.id;
    if (firstLive !== undefined && /^l\d+$/i.test(firstLive)) return firstLive.toLowerCase();
    return staticAtlas?.allPlaces[0]?.placeKey ?? "";
  }, [playerLocId, provDetailQuery.data, selectedPlaceId, staticAtlas]);

  const query = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:${resolvedPlaceId}`,
    { kind: "place_detail", place_id: resolvedPlaceId },
    /^l\d+$/i.test(resolvedPlaceId),
  );

  const playerPlaceQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:here:${playerLocId ?? "none"}`,
    { kind: "place_detail", place_id: playerLocId ?? "" },
    playerLocId !== null && /^l\d+$/i.test(playerLocId) && playerLocId.toLowerCase() !== resolvedPlaceId,
  );

  useEffect(() => {
    const ownerProv = query.data?.province_id;
    if (ownerProv && /^v\d+$/i.test(ownerProv) && resolvedPlaceId.length > 0 && lastSyncedPlaceRef.current !== resolvedPlaceId) {
      lastSyncedPlaceRef.current = resolvedPlaceId;
      setSelectedProvId(ownerProv);
    }
  }, [query.data?.province_id, resolvedPlaceId]);

  const allLedgerRows = useMemo(
    () =>
      buildPlacesLedgerRows({
        staticAtlas,
        allProvinces,
        activeProv: provDetailQuery.data,
        activeProvId,
        detail: query.data,
        playerLocId,
      }),
    [activeProvId, allProvinces, playerLocId, provDetailQuery.data, query.data, staticAtlas],
  );

  const herePlace = playerLocId !== null && playerLocId.toLowerCase() === resolvedPlaceId ? query.data : playerPlaceQuery.data;
  const foldedQuery = useMemo(() => fold(searchText), [searchText]);
  const sortedRows = useMemo(() => sortLedgerRows(allLedgerRows, sortMode, herePlace?.tile ?? null), [allLedgerRows, herePlace?.tile, sortMode]);
  const filteredRows = useMemo(() => filterLedgerRows(sortedRows, catFilter, foldedQuery), [catFilter, foldedQuery, sortedRows]);

  const totalPages = Math.max(1, Math.ceil(filteredRows.length / PAGE_SIZE));
  const safePage = Math.min(pageIdx, totalPages - 1);
  const pageRows = filteredRows.slice(safePage * PAGE_SIZE, (safePage + 1) * PAGE_SIZE);
  const scroll = useLedgerScrollMemory(initial.scrollTop, `${catFilter}|${sortMode}|${pageIdx}|${foldedQuery}`, pageRows.length, detailsExpanded && query.data !== null);

  const viewRef = useRef(initial);
  useEffect(() => {
    viewRef.current = { subject: lastSyncedSubjectRef.current, selectedProvId, selectedPlaceId, detailsExpanded, searchText, catFilter, sortMode, pageIdx, collapsedRegions, scrollTop: 0 };
  });
  const scrollTopRef = scroll.topRef;
  useEffect(() => {
    const worldEpoch = getWindowRuntimeEpoch().worldResetEpoch;
    return () => savePlacesViewState(worldEpoch, { ...viewRef.current, scrollTop: scrollTopRef.current });
  }, [scrollTopRef]);

  useEffect(() => onBusyChange?.(busyCmd), [busyCmd, onBusyChange]);
  const atlasReady = allLedgerRows.length > 0;
  useEffect(() => { if (atlasReady) onCountChange?.(filteredRows.length); }, [atlasReady, filteredRows.length, onCountChange]);

  const runProjectAction = async (action: string, amt: number): Promise<void> => {
    const place = query.data;
    if (place === null) return;
    const isRename = action.startsWith("name:");
    if (!isRename && (!Number.isFinite(amt) || amt <= 0)) {
      playUiCue("refusal");
      setCmdStatus({
        ok: false,
        message: uiText(lang, "Enter a valid positive Linh Thạch amount.", "Hãy nhập số lượng Linh Thạch hợp lệ (> 0).", "请输入有效的正数灵石金额。"),
        errorCode: "invalid_amount",
      });
      return;
    }
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "great_project_action",
      project_id: place.great_project_id ?? place.place_id,
      action,
      amount_lt: isRename ? 0 : amt,
    });
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      playUiCue("save_ok");
      query.refetch();
      provDetailQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const runPlaceVerb = async (verbKind: "travel" | "explore"): Promise<void> => {
    const place = query.data;
    if (place === null) return;
    if (verbKind === "travel") {
      playUiCue("button_click");
      openOverlay("focus_comparison", place.place_id, {
        preselectId: "travel",
        targetPlaceId: place.place_id,
        targetPlaceName: place.name,
        travelSeasons: routeEstimate.seasons,
        routePosture,
      });
      return;
    }
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: verbKind }, count: 1, target_id: place.place_id });
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  const runInstantTransit = async (op: "teleport" | "blink"): Promise<void> => {
    const place = query.data;
    if (place === null) return;
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "world_misc_op", op, target_id: place.place_id, aux_id: null, flag: null });
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "save_ok" : "refusal");
    if (res.ok) {
      query.refetch();
      playerQuery.refetch();
    }
  };

  const data = query.data;
  const playerAtPlace = data !== null && playerLocId !== null && playerLocId === data.place_id;
  const routeEstimate = useMemo(() => {
    if (data === null || playerAtPlace) return { seasons: 0, danger: 0 };
    const from = herePlace?.tile ?? null;
    const to = data.tile;
    const dist = from !== null && to !== null ? Math.hypot(to[0] - from[0], to[1] - from[1]) : 45;
    const fastSeasons = Math.max(1, Math.round(dist / 42));
    const safeSeasons = Math.max(fastSeasons + 1, Math.ceil(fastSeasons * 1.35));
    const fastDanger = Math.max(0, Math.round(data.danger));
    const safeDanger = Math.max(0, fastDanger - 1);
    return routePosture === "safest"
      ? { seasons: safeSeasons, danger: safeDanger }
      : { seasons: fastSeasons, danger: fastDanger };
  }, [data, herePlace?.tile, playerAtPlace, routePosture]);
  const originHasArray = typeof herePlace?.has_teleport_array === "boolean" ? herePlace.has_teleport_array : (playerLocId !== null && TELEPORT_ARRAY_PLACE_IDS.has(playerLocId));
  const destHasArray = data !== null && (typeof data.has_teleport_array === "boolean" ? data.has_teleport_array : TELEPORT_ARRAY_PLACE_IDS.has(data.place_id));
  const canTeleport = data !== null && !playerAtPlace && originHasArray && destHasArray;
  const teleportFeeLt = typeof data?.teleport_fee_lt === "number" ? data.teleport_fee_lt : undefined;
  const canBlink = data !== null && !playerAtPlace && daoQuery.data !== null && hasBlinkMarkCapability(daoQuery.data);
  const matchedProject =
    data?.great_project_id !== null && data?.great_project_id !== undefined
      ? provDetailQuery.data?.great_projects.find((gp) => gp.id === data.great_project_id)
      : undefined;
  const hereName = herePlace?.name ?? allLedgerRows.find((r) => r.isHere)?.name ?? null;

  return (
    <div className="ttd-places-body" data-testid="places-atlas-body">
      <div className="ttd-places-stack" data-details={detailsExpanded && data !== null ? "true" : "false"}>
        <div className="ttd-places-browse">
        {!observerModeActive && hereName !== null && (
          <PlacesHereCard
            hereName={hereName}
            playerLocId={playerLocId}
            lang={lang}
            onOpenMarket={(pid) => { onClose(); navigateToWindow("market", pid); }}
            onOpenPeople={() => { onClose(); navigateToWindow("character_finder"); }}
            onOpenRefining={() => { onClose(); navigateToWindow("refining"); }}
          />
        )}

        {provincesError !== null && (
          <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }} role="alert" data-testid="places-province-list-error">
            <span>{formatUserCommandError({ ok: false, message: provincesError, errorCode: null }, lang)}</span>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setProvincesRetryNonce((n) => n + 1)}>
              {uiText(lang, "Retry", "Thử lại", "重试")}
            </button>
          </div>
        )}

        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <div style={{ flex: 1, minWidth: 0, display: "flex" }}>
            <UncontrolledTextInput
              id="places-atlas-search"
              inputRef={searchInputRef}
              type="search"
              className="ttd-input"
              ariaLabel={uiText(lang, "Search places", "Tìm địa điểm", "搜索地点")}
              placeholder={uiText(lang, "Search places... (Ctrl+F)", "Tìm địa điểm... (Ctrl+F)", "搜索地点... (Ctrl+F)")}
              defaultValue={initial.searchText}
              debounceMs={70}
              onDebouncedChange={(raw) => { if (raw === searchText) return; setSearchText(raw); setPageIdx(0); }}
            />
          </div>
          <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", flexShrink: 0 }}>
            <span>{uiText(lang, "Sort:", "Sắp:", "排序：")}</span>
            <select
              className="ttd-wood-btn"
              aria-label={uiText(lang, "Sort places", "Sắp xếp địa điểm", "地点排序")}
              value={sortMode}
              onChange={(ev) => { setSortMode(ev.currentTarget.value as PlacesSortMode); setPageIdx(0); }}
            >
              {SORT_OPTIONS.map((opt) => (
                <option key={opt.id} value={opt.id}>{uiText(lang, opt.en, opt.vi, opt.zh)}</option>
              ))}
            </select>
          </label>
        </div>

        <div className="ttd-tab-bar" role="tablist" aria-label={uiText(lang, "Place filters", "Lọc loại địa điểm", "地点分类")}>
          {FILTER_TABS.map((t) => {
            const active = catFilter === t.id;
            return (
              <button
                key={t.id}
                type="button"
                role="tab"
                aria-selected={active}
                className={active ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
                data-testid={`places-filter-${t.id}`}
                onClick={() => { playUiCue("tab_switch"); setCatFilter(t.id); setPageIdx(0); }}
              >
                {uiText(lang, t.en, t.vi, t.zh)}
              </button>
            );
          })}
        </div>

        <PlacesLedgerList
          rows={pageRows}
          selectedPlaceId={resolvedPlaceId}
          lang={lang}
          groupByRegion={sortMode === "default"}
          collapsedRegions={collapsedRegions}
          onToggleRegion={(key) => setCollapsedRegions((prev) => ({ ...prev, [key]: prev[key] !== true }))}
          wellRef={scroll.wellRef}
          onScroll={scroll.onScroll}
          onSelect={(row) => {
            playUiCue("button_click");
            setSelectedPlaceId(row.placeId);
            setSelectedProvId(row.provinceId);
            if (row.tile !== null) jumpToProvinceTile(row.tile, 8);
          }}
          onActivateDetails={() => setDetailsExpanded((v) => !v)}
        />

        <PlacesPagerBar lang={lang} page={safePage} totalPages={totalPages} pageSize={PAGE_SIZE} total={filteredRows.length} onPage={setPageIdx} />
        </div>

        {cmdStatus !== null && (
          <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="places-command-status">
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}
        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="places-detail-error">
            {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
          </div>
        )}

        {data !== null && (
          <div className="ttd-places-detail" data-testid="places-detail-pane">
            <div style={{ ...ROUTE_CARD_STYLE, flexWrap: "wrap" }} data-testid="places-route-card">
              <span>
                {playerAtPlace
                  ? uiText(lang, "You are here.", "Bạn đang ở đây.", "你正身处此地。")
                  : uiText(lang, `Route to ${data.name} · ~${routeEstimate.seasons} season${routeEstimate.seasons === 1 ? "" : "s"} · Danger ${routeEstimate.danger}`, `Đường tới ${data.name} · ~${routeEstimate.seasons} mùa · Nguy hiểm ${routeEstimate.danger}`, `前往 ${data.name} · 约 ${routeEstimate.seasons} 季 · 危险 ${routeEstimate.danger}`)}
              </span>
              <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
                {!playerAtPlace && (
                  <>
                    <button type="button" className={`ttd-wood-btn ${routePosture === "fastest" ? "ttd-tab-active" : ""}`} aria-pressed={routePosture === "fastest"} data-testid="btn-route-fastest" onClick={() => { playUiCue("tab_switch"); setRoutePosture("fastest"); }}>
                      {uiText(lang, "Fastest", "Nhanh nhất", "最快")}
                    </button>
                    <button type="button" className={`ttd-wood-btn ${routePosture === "safest" ? "ttd-tab-active" : ""}`} aria-pressed={routePosture === "safest"} data-testid="btn-route-safest" onClick={() => { playUiCue("tab_switch"); setRoutePosture("safest"); }}>
                      {uiText(lang, "Safest Roads", "Đường an toàn", "官道安全")}
                    </button>
                  </>
                )}
                {data.tile !== null && (
                  <button type="button" className="ttd-wood-btn" onClick={() => data.tile !== null && jumpToProvinceTile(data.tile, 8)}>
                    <img src="/assets/icons/ui/prov_access.png" alt="" width={14} height={14} decoding="sync" />
                    {uiText(lang, "Jump on Map", "Bản đồ", "定位")}
                  </button>
                )}
              </div>
            </div>

            {detailsExpanded && (
              <>
                <PlaceLandPlate place={data} lang={lang} onAfterNavigate={onClose} />
                {(data.residents.length > 0 || data.residents_sample.length > 0) && (
                  <section style={SECTION_STYLE}>
                    <h3 style={SECTION_TITLE_STYLE}>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                        <img src="/assets/icons/ui/bubble_people.png" alt="" width={14} height={14} />
                        {uiText(lang, "Resident Cultivators", "Tu Sĩ Hiện Diện", "驻留修士")}
                      </span>
                      <span style={SUBTLE_LABEL_STYLE}>{data.resident_count}</span>
                    </h3>
                    <div style={FILTER_ROW_STYLE}>
                      {data.residents.length > 0
                        ? data.residents.map((resident) => (
                            <EntityLink key={resident.person_id} entityKey={resident.person_id} label={resident.name} targetKind="character" onAfterNavigate={onClose} />
                          ))
                        : data.residents_sample.map((entry, idx) =>
                            /^p\d+$/i.test(entry.trim()) ? (
                              <EntityLink key={`${entry}-${idx}`} entityKey={entry.trim()} label={entry.trim()} targetKind="character" onAfterNavigate={onClose} />
                            ) : (
                              <button key={`${entry}-${idx}`} type="button" className="ttd-tooltip-link" style={{ ...PILL_BADGE_STYLE, cursor: "pointer" }} onClick={() => { onClose(); navigateToWindow("character_finder", entry); }}>
                                {entry}
                              </button>
                            ),
                          )}
                    </div>
                  </section>
                )}

                <PlacesGreatProjectSection place={data} matchedProject={matchedProject} player={playerQuery.data} playerAtPlace={playerAtPlace} observerMode={observerModeActive || playerQuery.data === null} busy={busyCmd} lang={lang} onRunAction={runProjectAction} />

                {!observerModeActive && playerQuery.data !== null && (
                  <PlacesDiscoverySection placeId={data.place_id} placeKind={data.place_kind} playerAtPlace={playerAtPlace} residents={data.residents} clues={data.clues} busy={busyCmd} lang={lang} onResult={(res) => { setCmdStatus(res); if (res.ok) query.refetch(); }} />
                )}
              </>
            )}
          </div>
        )}

        <PlacesFooterBar
          canShowMortalActions={!observerModeActive && playerQuery.data !== null}
          hasPlace={data !== null} playerAtPlace={playerAtPlace}
          hasMarket={data?.has_market === true} hasTile={data?.tile !== null && data?.tile !== undefined}
          canTeleport={canTeleport} {...(teleportFeeLt !== undefined ? { teleportFeeLt } : {})}
          canBlink={canBlink} busy={busyCmd} detailsExpanded={detailsExpanded} lang={lang}
          onTravel={() => void runPlaceVerb("travel")} onTeleport={() => void runInstantTransit("teleport")} onBlink={() => void runInstantTransit("blink")}
          onToggleDetails={() => setDetailsExpanded((v) => !v)}
          onOpenMarket={() => { if (data !== null) { onClose(); navigateToWindow("market", data.place_id); } }}
          onExplore={() => void runPlaceVerb("explore")}
          onOpenAbode={() => { if (data?.tile !== null && data?.tile !== undefined) { onClose(); navigateToWindow("abode", `${data.tile[0]},${data.tile[1]}`); } }}
        />
      </div>
    </div>
  );
}

function PlacesPanelOverlay({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { observerModeActive } = useSimSession();
  const docked = usePlacesWindowHandoff(subject, onClose);
  const [busy, setBusy] = useState(false);
  const [count, setCount] = useState(0);
  if (!docked) return null;
  return (
    <aside className="ttd-window-frame ttd-places-dock" data-testid="overlay-places_panel" data-observer-mode={observerModeActive ? "true" : "false"} role="dialog" aria-modal="false" aria-label={uiText(lang, "Places", "Địa Danh", "地点")}>
      <PlacesDockHeader lang={lang} closeDisabled={busy} onClose={onClose}>
        <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-text)", borderColor: "var(--ttd-brass-line)" }} data-testid="places-total-count">
          {count} {uiText(lang, "places", "địa điểm", "处地点")}
        </span>
      </PlacesDockHeader>
      <div className="ttd-parchment-window ttd-v1-ground" style={{ flex: 1, minHeight: 0, padding: "8px 10px", overflow: "hidden" }}>
        <PlacesAtlasBody subject={subject} onClose={onClose} onBusyChange={setBusy} onCountChange={setCount} />
      </div>
    </aside>
  );
}

export default PlacesPanelOverlay;
