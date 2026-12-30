/**
 * Auto-registered `character_finder` panel backed by live `ViewReq::CharacterFinder` (`V17`).
 * Full-height flex-column table directory with `FinderHeader`, `FinderTableHeader`,
 * ResizeObserver-sized `VirtualList`, and pinned `FinderPaginationBar`.
 */

import { warnBackgroundFailure } from "../../components/mutation_feedback.js";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type {
  CharacterFinderView, CharacterView, ObserverDashboardView, PlaceDetailView, WorldLegendsView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { fold } from "../../../l10n/text_norm.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { usePortraitManifest } from "../character/use_portrait_manifest.js";
import { CapsuleSwitch } from "../../components/CapsuleSwitch.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";
import {
  ERROR_NOTICE_STYLE, NOTICE_STYLE, VirtualList, dispatchWindowCommand, fetchWindowView,
  formatUserCommandError, jumpToProvinceTile, navigateToWindow, resolvePortraitUrl, uiText,
  useResolvedSubject, useWindowLocale, useWindowQuery, useWindowRuntimeEpoch, warmImageUrls,
} from "../../components/index.js";
import { FinderHeader } from "./FinderHeader.js";
import { FinderPaginationBar } from "./FinderPaginationBar.js";
import { FinderRow } from "./FinderRow.js";
import { FinderTableHeader } from "./FinderTableHeader.js";
import {
  FINDER_DISPLAY_PAGE_SIZE, FINDER_ROW_HEIGHT, canWatchInFinder, defaultFinderSortDir,
  findFirstUnloadedPage, hasActiveFinderFilters, matchesFinderQuery, matchesFinderTrait,
  parseFinderSubject, pruneFinderRows, resolveRowDramaInfo, resolveRowMemoryCount,
  type ExtendedFinderRowDto, type FinderPresetId, type FinderSortDir, type FinderSortMode,
} from "./finder_helpers.js";

export const route: WindowRouteMeta = { kind: "character_finder", surface: "panel", titleKey: "ui.character_finder.title" };

const EMPTY_WATCHED_SET: ReadonlySet<string> = new Set();
const PAGE_SIZE = 500;

interface FinderPageError {
  readonly message: string;
  readonly errorCode: string | null;
}

/** Keeps the code beside the message so the notice follows a locale switch without a refetch. */
function toFinderPageError(err: unknown): FinderPageError {
  const code = typeof err === "object" && err !== null && "errorCode" in err ? err.errorCode : null;
  return { message: err instanceof Error ? err.message : String(err), errorCode: typeof code === "string" ? code : null };
}

/** Pure epoch-only world key for Character Finder (`RC15-8C-P2-01`). */
export function buildFinderWorldKey(worldResetEpoch: number): string {
  return `${worldResetEpoch}:world`;
}

function CharacterFinderPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { observerModeActive, openOverlay } = useSimSession();
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  const resolvedSubject = useResolvedSubject("character_finder", subject);
  const initialParsed = useMemo(() => parseFinderSubject(resolvedSubject), [resolvedSubject]);
  const [rawInitialSearch, setRawInitialSearch] = useState(initialParsed.initialSearch);
  const [foldedQuery, setFoldedQuery] = useState(() => fold(initialParsed.initialSearch));
  const [locationFilter, setLocationFilter] = useState<string | null>(initialParsed.locationFilter);
  const [locationLabel, setLocationLabel] = useState<string | null>(null);
  const [searchResetKey, setSearchResetKey] = useState(0);
  useEffect(() => {
    const parsed = parseFinderSubject(resolvedSubject);
    setRawInitialSearch(parsed.initialSearch);
    setFoldedQuery(fold(parsed.initialSearch));
    setLocationFilter(parsed.locationFilter);
    setSearchResetKey((k) => k + 1);
  }, [resolvedSubject]);

  const [realmFilter, setRealmFilter] = useState<number | null>(null);
  const [sectFilter, setSectFilter] = useState<string>("all");
  const [traitFilter, setTraitFilter] = useState<string>("");
  const [dramaOnly, setDramaOnly] = useState(false);
  const [aliveOnly, setAliveOnly] = useState(true);
  const [watchedOnly, setWatchedOnly] = useState(false);
  const [knownOnly, setKnownOnly] = useState(false);
  const [activePreset, setActivePreset] = useState<FinderPresetId | null>(null);
  const [sortMode, setSortMode] = useState<FinderSortMode>("rating");
  const [sortDir, setSortDir] = useState<FinderSortDir>("desc");
  const [displayPage, setDisplayPage] = useState(1);
  const [compact, setCompact] = useState(false);
  const [listHeight, setListHeight] = useState(460);
  const [sandboxOrObserver, setSandboxOrObserver] = useState(false);
  const [watchedIds, setWatchedIds] = useState<ReadonlySet<string>>(() => new Set());
  const watchEpochRef = useRef(worldResetEpoch);
  const effectiveWatchedIds = watchEpochRef.current === worldResetEpoch ? watchedIds : EMPTY_WATCHED_SET;
  const watchedIdsRef = useRef<ReadonlySet<string>>(effectiveWatchedIds);
  watchedIdsRef.current = effectiveWatchedIds;
  const [extraWatchedRows, setExtraWatchedRows] = useState<readonly ExtendedFinderRowDto[]>([]);
  const [watchError, setWatchError] = useState<string | null>(null);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<FinderPageError | null>(null);
  const [pageVersion, setPageVersion] = useState(0);
  const portraitManifest = usePortraitManifest();

  const rootRef = useRef<HTMLDivElement | null>(null);
  const listWrapRef = useRef<HTMLDivElement | null>(null);
  const legendsQuery = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>("finder_sect_catalog", { kind: "world_legends" });
  const worldKey = buildFinderWorldKey(worldResetEpoch);

  useEffect(() => {
    if (watchEpochRef.current !== worldResetEpoch) {
      watchEpochRef.current = worldResetEpoch;
      setWatchedIds(new Set());
      setExtraWatchedRows([]);
    }
  }, [worldResetEpoch]);

  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/symbols/realm_luyen_khi.png",
      "/assets/icons/symbols/realm_truc_co.png",
      "/assets/icons/symbols/realm_ket_dan.png",
      "/assets/icons/symbols/realm_nguyen_anh.png",
      "/assets/icons/symbols/realm_hoa_than.png",
      "/assets/icons/ui/badge_watch_star.png",
      "/assets/icons/ui/badge_watch_star_double.png",
      "/assets/icons/ui/badge_observer_eye.png",
      "/assets/icons/ui/badge_cat_duel.png",
      "/assets/icons/ui/seal_thien_dao.png",
    ]);
  }, []);

  useEffect(() => {
    if (typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(() => {
      const rootW = rootRef.current?.clientWidth ?? 0;
      if (rootW > 0) setCompact(rootW < 920);
      const wrapH = listWrapRef.current?.clientHeight ?? 0;
      if (wrapH >= 120) setListHeight(wrapH);
    });
    if (rootRef.current !== null) obs.observe(rootRef.current);
    if (listWrapRef.current !== null) obs.observe(listWrapRef.current);
    return () => obs.disconnect();
  }, []);

  useEffect(() => {
    let cancelled = false;
    const reqEpoch = worldResetEpoch;
    void fetchWindowView<ObserverDashboardView & { readonly kind: "observer_dashboard" }>({ kind: "observer_dashboard" })
      .then((obs) => {
        if (cancelled || watchEpochRef.current !== reqEpoch) return;
        setSandboxOrObserver(Boolean(obs.observer_mode || obs.sandbox_enabled));
        const hydrated = new Set<string>();
        for (const entry of obs.watched) if (entry.target_kind === "person" || entry.target_kind === "npc") hydrated.add(entry.target_id);
        setWatchedIds(hydrated);
      })
      .catch((err: unknown) => warnBackgroundFailure("finder_watchlist", err));
    return () => { cancelled = true; };
  }, [revision, worldResetEpoch]);

  useEffect(() => {
    setLocationLabel(null);
    if (locationFilter === null || locationFilter.length === 0) return undefined;
    let cancelled = false;
    void fetchWindowView<PlaceDetailView & { readonly kind: "place_detail" }>({ kind: "place_detail", place_id: locationFilter })
      .then((place) => { if (!cancelled && place.name.trim().length > 0) setLocationLabel(place.name); })
      .catch(() => { if (!cancelled) setLocationLabel(locationFilter); });
    return () => { cancelled = true; };
  }, [locationFilter, worldResetEpoch]);

  const wireSectFilter = sectFilter === "all" ? null : sectFilter;
  const effectiveKnownOnly = !observerModeActive && knownOnly;
  const watchedIdsList = useMemo(() => Array.from(effectiveWatchedIds).sort(), [effectiveWatchedIds]);
  const watchedFilterKey = watchedOnly ? `1:${watchedIdsList.join(",")}` : "0";
  const filterKey = `${worldKey}::${foldedQuery}::${realmFilter ?? "all"}::${wireSectFilter ?? "all"}::${aliveOnly ? "1" : "0"}::${dramaOnly ? "1" : "0"}::${traitFilter}::${locationFilter ?? ""}::${effectiveKnownOnly ? "1" : "0"}::${sortMode}::${sortDir}::${watchedFilterKey}`;
  const activeFilterRef = useRef(filterKey);
  const requestEpochRef = useRef(0);
  const lastWorldKeyRef = useRef(worldKey);
  const lastRevisionRef = useRef(revision);
  const rowsRef = useRef<Map<number, ExtendedFinderRowDto>>(new Map());
  const loadedPagesRef = useRef<Set<number>>(new Set());
  const inflightPagesRef = useRef<Set<number>>(new Set());
  /** Pages whose last fetch failed: only Retry or a new filter/revision asks for them again. */
  const failedPagesRef = useRef<Set<number>>(new Set());
  const sectOptionsRef = useRef<Map<string, string>>(new Map());

  useEffect(() => {
    if (lastWorldKeyRef.current !== worldKey) { sectOptionsRef.current.clear(); lastWorldKeyRef.current = worldKey; }
    for (const gp of legendsQuery.data?.great_powers ?? []) sectOptionsRef.current.set(gp.sect_id, gp.name);
    setPageVersion((v) => v + 1);
  }, [legendsQuery.data?.great_powers, worldKey]);

  const fetchPage = useCallback((pageIndex: number, expectedKey: string, expectedEpoch: number): void => {
    if (loadedPagesRef.current.has(pageIndex) || inflightPagesRef.current.has(pageIndex)) return;
    inflightPagesRef.current.add(pageIndex);
    void fetchWindowView<CharacterFinderView & { readonly kind: "character_finder" }>({
      kind: "character_finder", query: foldedQuery, realm_filter: realmFilter,
      sect_filter: wireSectFilter, alive_only: aliveOnly, offset: pageIndex * PAGE_SIZE, limit: PAGE_SIZE,
      person_ids: watchedOnly ? watchedIdsList : null,
      location_filter: locationFilter,
      in_active_drama: dramaOnly ? true : null,
      trait_filter: traitFilter.length > 0 ? traitFilter : null,
      sort_by: sortMode,
      sort_dir: sortDir,
      known_only: effectiveKnownOnly ? true : null,
    }).then(
      (reply) => {
        inflightPagesRef.current.delete(pageIndex);
        if (activeFilterRef.current !== expectedKey || requestEpochRef.current !== expectedEpoch) return;
        loadedPagesRef.current.add(pageIndex);
        failedPagesRef.current.delete(pageIndex);
        if (Array.isArray(reply.sects)) {
          for (const sec of reply.sects) {
            if (sec.sect_id.length > 0) {
              sectOptionsRef.current.set(sec.sect_id, sec.name || sec.sect_id);
            }
          }
        }
        const base = pageIndex * PAGE_SIZE;
        for (let i = 0; i < reply.rows.length; i += 1) {
          const row = reply.rows[i] as ExtendedFinderRowDto | undefined;
          if (row !== undefined) {
            rowsRef.current.set(base + i, row);
            if (row.sect_id !== null && row.sect_id.length > 0) sectOptionsRef.current.set(row.sect_id, row.sect_name ?? row.sect_id);
          }
        }
        pruneFinderRows(rowsRef.current, reply.total, base + reply.rows.length, base + PAGE_SIZE);
        setTotal(reply.total); setLoading(false); setPageVersion((v) => v + 1);
        if (failedPagesRef.current.size === 0) setError(null);
      },
      (err: unknown) => {
        inflightPagesRef.current.delete(pageIndex);
        if (activeFilterRef.current !== expectedKey || requestEpochRef.current !== expectedEpoch) return;
        failedPagesRef.current.add(pageIndex);
        setLoading(false); setError(toFinderPageError(err));
      },
    );
  }, [aliveOnly, dramaOnly, effectiveKnownOnly, foldedQuery, locationFilter, realmFilter, sortDir, sortMode, traitFilter, watchedIdsList, watchedOnly, wireSectFilter]);

  const retryFailedPages = useCallback((): void => {
    const pages = Array.from(failedPagesRef.current);
    failedPagesRef.current.clear();
    setError(null);
    if (rowsRef.current.size === 0) setLoading(true);
    for (const page of pages) fetchPage(page, activeFilterRef.current, requestEpochRef.current);
  }, [fetchPage]);

  useEffect(() => {
    const revChanged = lastRevisionRef.current !== revision;
    lastRevisionRef.current = revision;
    requestEpochRef.current += 1;
    const reqEpoch = requestEpochRef.current;
    failedPagesRef.current.clear();
    if (revChanged && activeFilterRef.current === filterKey && loadedPagesRef.current.size > 0) {
      const prevPages = Array.from(loadedPagesRef.current);
      loadedPagesRef.current.clear(); inflightPagesRef.current.clear();
      for (const p of prevPages) fetchPage(p, filterKey, reqEpoch);
      return;
    }
    activeFilterRef.current = filterKey;
    rowsRef.current.clear(); loadedPagesRef.current.clear(); inflightPagesRef.current.clear();
    setDisplayPage(1); setLoading(true); setError(null); setWatchError(null);
    fetchPage(0, filterKey, reqEpoch);
  }, [fetchPage, filterKey, revision]);

  useEffect(() => {
    // When `dramaOnly` is active, skip detail hydration because `character_detail` lacks `has_drama`.
    // The server query already includes `person_ids`, `in_active_drama`, and `trait_filter`.
    setExtraWatchedRows([]);
    if (!watchedOnly || effectiveWatchedIds.size === 0 || dramaOnly) return undefined;
    if (effectiveKnownOnly) return undefined;
    const loadedIds = new Set<string>();
    for (const r of rowsRef.current.values()) loadedIds.add(r.person_id);
    const missing = Array.from(effectiveWatchedIds).filter((id) => !loadedIds.has(id));
    if (missing.length === 0) return undefined;
    let cancelled = false;
    void Promise.all(
      missing.map((pid) =>
        fetchWindowView<CharacterView & { readonly kind: "character_detail" }>({ kind: "character_detail", person_id: pid })
          .then((c): ExtendedFinderRowDto | null => {
            if (c.person_id !== pid || (aliveOnly && !c.alive) || (realmFilter !== null && c.realm_index !== realmFilter)) return null;
            if (locationFilter !== null && c.location_id !== locationFilter) return null;
            if (wireSectFilter !== null && (wireSectFilter === "__rogue__" ? c.sect_id !== null && c.sect_id.length > 0 : c.sect_id !== wireSectFilter)) return null;
            if (!matchesFinderQuery(c.name, c.person_id, foldedQuery)) return null;
            const row: ExtendedFinderRowDto = {
              person_id: c.person_id, name: c.name, realm_index: c.realm_index, stage: c.stage, age: c.age,
              lifespan: c.lifespan_max, alive: c.alive, sect_id: c.sect_id, sect_name: c.sect_name,
              location_id: c.location_id, place_name: c.location_name, rating: c.combat_rating, is_beast: false,
              traits: c.traits.map((t) => t.name), trait_ids: c.traits.map((t) => t.id),
            };
            if (traitFilter.length > 0 && !matchesFinderTrait(row, traitFilter)) return null;
            return row;
          })
          .catch(() => null),
      ),
    ).then((found) => { if (!cancelled) setExtraWatchedRows(found.filter((r): r is ExtendedFinderRowDto => r !== null)); });
    return () => { cancelled = true; };
  }, [aliveOnly, dramaOnly, effectiveKnownOnly, effectiveWatchedIds, foldedQuery, locationFilter, pageVersion, realmFilter, traitFilter, watchedOnly, wireSectFilter]);

  const canWatch = canWatchInFinder(observerModeActive, sandboxOrObserver);

  const toggleWatch = useCallback((personId: string): void => {
    if (!canWatch) return;
    setWatchError(null);
    const willWatch = !watchedIdsRef.current.has(personId);
    setWatchedIds((prev) => {
      const next = new Set(prev);
      if (willWatch) next.add(personId); else next.delete(personId);
      watchedIdsRef.current = next; return next;
    });
    void dispatchWindowCommand({ kind: "observer_watch", watch_kind: "person", target_id: personId, watched: willWatch }).then((res) => {
      if (res.ok) { playUiCue("button_click"); return; }
      setWatchedIds((prev) => {
        const reverted = new Set(prev);
        if (willWatch) reverted.delete(personId); else reverted.add(personId);
        watchedIdsRef.current = reverted; return reverted;
      });
      setWatchError(formatUserCommandError(res, lang)); playUiCue("refusal");
    });
  }, [canWatch, lang]);

  const handleLocate = useCallback((row: ExtendedFinderRowDto): void => {
    if (row.location_id === null) return;
    playUiCue("button_click");
    void fetchWindowView<PlaceDetailView & { readonly kind: "place_detail" }>({ kind: "place_detail", place_id: row.location_id })
      .then((place) => { if (place.tile !== null) jumpToProvinceTile(place.tile); }).catch((err: unknown) => warnBackgroundFailure("finder_locate_place", err));
    navigateToWindow("places", row.location_id);
  }, []);

  const handleIntervene = useCallback((row: ExtendedFinderRowDto): void => { playUiCue("button_click"); openOverlay("god_mode", row.person_id); }, [openOverlay]);

  const handleSelectPreset = useCallback((preset: FinderPresetId): void => {
    if (activePreset === preset) {
      setActivePreset(null); setRealmFilter(null); setSectFilter("all"); setDramaOnly(false); setSortMode("rating"); setSortDir("desc"); return;
    }
    setActivePreset(preset); setAliveOnly(true);
    setRealmFilter(preset === "top_titans" ? 4 : null);
    setSectFilter(preset === "free_agents" ? "__rogue__" : "all");
    setDramaOnly(preset === "in_active_drama");
    setSortMode(preset === "rising_prodigies" ? "rising" : "rating");
    setSortDir("desc");
  }, [activePreset]);

  const handleSortChange = useCallback((next: FinderSortMode): void => {
    setActivePreset(null);
    setSortMode(next);
    setSortDir(defaultFinderSortDir(next));
  }, []);

  const handleToggleColumnSort = useCallback((key: FinderSortMode): void => {
    setActivePreset(null);
    if (sortMode === key) {
      setSortDir((prev) => (prev === "asc" ? "desc" : "asc"));
    } else {
      setSortMode(key);
      setSortDir(defaultFinderSortDir(key));
    }
    playUiCue("tab_switch");
  }, [sortMode]);

  const handleClearFilters = useCallback((): void => {
    setRawInitialSearch(""); setFoldedQuery(""); setSearchResetKey((k) => k + 1);
    setRealmFilter(null); setSectFilter("all"); setTraitFilter("");
    setDramaOnly(false); setAliveOnly(true); setWatchedOnly(false); setKnownOnly(false);
    setLocationFilter(null); setLocationLabel(null); setActivePreset(null);
    setSortMode("rating"); setSortDir("desc"); setDisplayPage(1);
  }, []);

  const activeFiltersPresent = hasActiveFinderFilters({
    foldedQuery, realmFilter, sectFilter, traitFilter, dramaOnly, aliveOnly,
    watchedOnly, knownOnly: effectiveKnownOnly, locationFilter, activePreset, sortMode, sortDir,
  });

  const sectOptions = useMemo(() => { void pageVersion; return Array.from(sectOptionsRef.current.entries()).sort((a, b) => a[1].localeCompare(b[1])); }, [pageVersion]);
  const isRogueOnly = sectFilter === "__rogue__";
  const useLoadedSortView = watchedOnly && extraWatchedRows.length > 0;

  const sortedLoadedRows = useMemo(() => {
    void pageVersion;
    const byId = new Map<string, ExtendedFinderRowDto>();
    for (const r of rowsRef.current.values()) byId.set(r.person_id, r);
    for (const r of extraWatchedRows) byId.set(r.person_id, r);
    const list = Array.from(byId.values()).filter((r) => {
      if (watchedOnly && !effectiveWatchedIds.has(r.person_id)) return false;
      if (isRogueOnly && r.sect_id !== null) return false;
      if (locationFilter !== null && r.location_id !== locationFilter) return false;
      if (dramaOnly && !resolveRowDramaInfo(r, lang).hasDrama) return false;
      if (traitFilter.length > 0 && !matchesFinderTrait(r, traitFilter)) return false;
      return true;
    });
    const mult = sortDir === "asc" ? 1 : -1;
    if (sortMode === "rising") return list.sort((a, b) => mult * ((a.momentum_score ?? 0) - (b.momentum_score ?? 0)) || b.realm_index - a.realm_index || b.stage - a.stage || a.age - b.age);
    if (sortMode === "memories") return list.sort((a, b) => mult * (resolveRowMemoryCount(a) - resolveRowMemoryCount(b)) || b.realm_index - a.realm_index);
    if (sortMode === "age") return list.sort((a, b) => mult * (a.age - b.age) || b.realm_index - a.realm_index);
    if (sortMode === "name") return list.sort((a, b) => mult * a.name.localeCompare(b.name));
    if (sortMode === "realm") return list.sort((a, b) => mult * (a.realm_index - b.realm_index || a.stage - b.stage) || (b.rating ?? -1) - (a.rating ?? -1));
    return list.sort((a, b) => mult * ((a.rating ?? -1) - (b.rating ?? -1)) || b.realm_index - a.realm_index);
  }, [dramaOnly, effectiveWatchedIds, extraWatchedRows, isRogueOnly, lang, locationFilter, pageVersion, sortDir, sortMode, traitFilter, watchedOnly]);

  const slotIndices = useMemo(() => Array.from({ length: total }, (_, idx) => idx), [total]);
  const visibleTotal = useLoadedSortView ? sortedLoadedRows.length : total;
  const totalPages = Math.max(1, Math.ceil(visibleTotal / FINDER_DISPLAY_PAGE_SIZE));
  const clampedPage = Math.max(1, Math.min(totalPages, displayPage));
  const rangeStart = visibleTotal === 0 ? 0 : (clampedPage - 1) * FINDER_DISPLAY_PAGE_SIZE + 1;
  const rangeEnd = Math.min(visibleTotal, clampedPage * FINDER_DISPLAY_PAGE_SIZE);

  useEffect(() => {
    const startIdx = (clampedPage - 1) * FINDER_DISPLAY_PAGE_SIZE;
    const warmRows: ExtendedFinderRowDto[] = [];
    if (useLoadedSortView) {
      for (const r of sortedLoadedRows.slice(startIdx, startIdx + 20)) warmRows.push(r);
    } else {
      void pageVersion;
      for (let i = startIdx; i < startIdx + 20; i += 1) {
        const r = rowsRef.current.get(i);
        if (r !== undefined) warmRows.push(r);
      }
    }
    const topUrls = warmRows.map((row) =>
      resolvePortraitUrl({
        person_id: row.person_id, name: row.name, age: row.age, realm_index: row.realm_index,
        sect_id: row.sect_id, sect_name: row.sect_name, sex: row.sex ?? null, portrait_path: row.portrait_path ?? null,
      }),
    );
    if (topUrls.length > 0) void warmImageUrls(topUrls);
  }, [clampedPage, portraitManifest, pageVersion, sortedLoadedRows, useLoadedSortView]);

  const jumpToDisplayPage = useCallback((nextPage: number): void => {
    const target = Math.max(1, Math.min(totalPages, nextPage));
    setDisplayPage(target);
    const scroller = listWrapRef.current?.querySelector<HTMLElement>('[data-testid="character-finder-virtual-list"]');
    if (scroller !== null && scroller !== undefined) scroller.scrollTop = (target - 1) * FINDER_DISPLAY_PAGE_SIZE * FINDER_ROW_HEIGHT;
    playUiCue("tab_switch");
  }, [totalPages]);

  const renderSlot = (rowIndex: number) => {
    const row = rowsRef.current.get(rowIndex);
    if (row === undefined) {
      const pageIndex = Math.floor(rowIndex / PAGE_SIZE);
      if (!loadedPagesRef.current.has(pageIndex) && !inflightPagesRef.current.has(pageIndex) && !failedPagesRef.current.has(pageIndex)) {
        const expectedKey = activeFilterRef.current; const expectedEpoch = requestEpochRef.current;
        queueMicrotask(() => fetchPage(pageIndex, expectedKey, expectedEpoch));
      }
      return <div style={{ height: FINDER_ROW_HEIGHT, padding: "12px 10px", borderBottom: "1px solid var(--ttd-parchment-border)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Loading row...", "Đang tải...", "正在载入...")}</div>;
    }
    return <FinderRow row={row} rowIndex={rowIndex} lang={lang} watched={effectiveWatchedIds.has(row.person_id)} locked={locked} compact={compact} canWatch={canWatch} showIntervene={canWatch} sortMode={sortMode} onToggleWatch={toggleWatch} onLocate={handleLocate} onIntervene={handleIntervene} />;
  };

  const nextUnloadedPage = findFirstUnloadedPage(loadedPagesRef.current, total, PAGE_SIZE);
  const loadMoreSlot = useLoadedSortView && !watchedOnly && rowsRef.current.size < total ? (
    <button type="button" className="ttd-wood-btn" disabled={nextUnloadedPage === null} data-testid="btn-finder-load-more" style={{ height: 28, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }} onClick={() => { if (nextUnloadedPage !== null) fetchPage(nextUnloadedPage, activeFilterRef.current, requestEpochRef.current); }}>
      {uiText(lang, "Load more (+500)", "Tải thêm (+500)", "加载更多 (+500)")}
    </button>
  ) : null;

  return (
    <div ref={rootRef} style={{ height: "100%", display: "flex", flexDirection: "column", overflow: "hidden", backgroundColor: "var(--ttd-parchment-base)" }} data-testid="window-character_finder" aria-busy={loading}>
      <FinderHeader
        lang={lang}
        searchSlot={<UncontrolledTextInput key={searchResetKey} id="character-finder-search" className="ttd-input" type="search" defaultValue={rawInitialSearch} ariaLabel={uiText(lang, "Search cultivators", "Tìm kiếm tu sĩ", "搜索修士")} placeholder={uiText(lang, "Search name, sect, or place...", "Tìm tên, tông môn hoặc địa điểm...", "搜索姓名、宗门或地点...")} debounceMs={90} onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)} />}
        aliveToggleSlot={<CapsuleSwitch checked={aliveOnly} onChange={(next) => { setAliveOnly(next); playUiCue("tab_switch"); }} label={uiText(lang, "Living Only", "Chỉ Còn Sống", "仅在世")} ariaLabel={uiText(lang, "Living Only", "Chỉ Còn Sống", "仅在世")} testId="finder-alive-toggle" />}
        watchedToggleSlot={<button type="button" className={watchedOnly ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"} style={{ minHeight: 28, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }} data-testid="finder-watched-toggle" onClick={() => { setWatchedOnly((prev) => !prev); playUiCue("tab_switch"); }}>{uiText(lang, "Watched", "Đang dõi", "已关注")} ({effectiveWatchedIds.size})</button>}
        realmFilter={realmFilter} onRealmChange={(next) => { setActivePreset(null); setRealmFilter(next); }}
        sectFilter={sectFilter} onSectChange={(next) => { setActivePreset(null); setSectFilter(next); }}
        sectOptions={sectOptions}
        traitFilter={traitFilter} onTraitChange={(next) => { setActivePreset(null); setTraitFilter(next); }}
        dramaOnly={dramaOnly} onToggleDramaOnly={() => { setActivePreset(null); setDramaOnly((prev) => !prev); }}
        knownOnly={effectiveKnownOnly} showKnownOnly={!observerModeActive} onToggleKnownOnly={() => { setActivePreset(null); setKnownOnly((prev) => !prev); }}
        locationFilter={locationFilter} locationLabel={locationLabel} onClearLocationFilter={() => { setLocationFilter(null); setLocationLabel(null); }}
        hasActiveFilters={activeFiltersPresent} onClearFilters={handleClearFilters}
        sortMode={sortMode} sortDir={sortDir} onSortChange={handleSortChange} onToggleSortDir={() => { setActivePreset(null); setSortDir((d) => (d === "asc" ? "desc" : "asc")); }}
        activePreset={activePreset} onSelectPreset={handleSelectPreset}
        rangeStart={rangeStart} rangeEnd={rangeEnd} total={visibleTotal} loading={loading} foldedQuery={foldedQuery}
      />

      {watchError !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{watchError}</div>}
      <QueryErrorNotice
        query={{
          data: rowsRef.current.size > 0 ? true : null,
          error: error === null ? null : formatUserCommandError({ ok: false, ...error }, lang),
          refetch: retryFailedPages,
        }}
        lang={lang}
      />

      <FinderTableHeader lang={lang} compact={compact} showIntervene={canWatch} sortMode={sortMode} sortDir={sortDir} onToggleSort={handleToggleColumnSort} />

      <div ref={listWrapRef} style={{ flex: 1, minHeight: 0, overflow: "hidden", position: "relative" }}>
        {loading ? (
          <div style={{ ...NOTICE_STYLE, margin: 8 }} data-testid="character-finder-loading">{uiText(lang, "Scanning living continent roster...", "Đang quét danh bạ tu sĩ...", "正在扫描修士名录...")}</div>
        ) : useLoadedSortView ? (
          <VirtualList
            items={sortedLoadedRows} estimateSize={FINDER_ROW_HEIGHT} height={listHeight}
            getItemKey={(r, idx) => `${idx}:${r.person_id}`}
            renderItem={(r, idx) => <FinderRow row={r} rowIndex={idx} lang={lang} watched={effectiveWatchedIds.has(r.person_id)} locked={locked} compact={compact} canWatch={canWatch} showIntervene={canWatch} sortMode={sortMode} onToggleWatch={toggleWatch} onLocate={handleLocate} onIntervene={handleIntervene} />}
            style={{ border: "none", borderRadius: 0 }} testId="character-finder-virtual-list"
            ariaLabel={uiText(lang, "Cultivator directory list", "Danh sách tu sĩ", "修士名录列表")}
            emptyState={uiText(lang, "No cultivators match your filter.", "Không có tu sĩ phù hợp.", "无符合条件的修士。")}
          />
        ) : (
          <VirtualList
            items={slotIndices} estimateSize={FINDER_ROW_HEIGHT} height={listHeight}
            getItemKey={(idx) => { const row = rowsRef.current.get(idx); return row !== undefined ? `${idx}:${row.person_id}` : `slot-${idx}`; }}
            renderItem={(idx) => renderSlot(idx)}
            style={{ border: "none", borderRadius: 0 }} testId="character-finder-virtual-list"
            ariaLabel={uiText(lang, "Cultivator directory list", "Danh sách tu sĩ", "修士名录列表")}
            emptyState={uiText(lang, "No cultivators match your filter.", "Không có tu sĩ phù hợp.", "无符合条件的修士。")}
          />
        )}
      </div>

      <WindowHostFooter>
        <FinderPaginationBar lang={lang} currentPage={clampedPage} totalPages={totalPages} onPrev={() => jumpToDisplayPage(clampedPage - 1)} onNext={() => jumpToDisplayPage(clampedPage + 1)} loadMoreSlot={loadMoreSlot} />
      </WindowHostFooter>
    </div>
  );
}

export default CharacterFinderPanel;
