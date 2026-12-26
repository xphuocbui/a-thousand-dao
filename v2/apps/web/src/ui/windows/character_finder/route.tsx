/**
 * Auto-registered `character_finder` panel backed by live `ViewReq::CharacterFinder`.
 *
 * Fixes RC08-P1-41 (Watch no longer wipes loaded pages, `watchedOnly` resolves watched NPCs
 * past row 500, re-enables lazy `slotIndices` for default rating sort, clears `sectOptions`
 * on world reset & hydrates from `world_legends`), RC08-P1-45 (canonical `Deity` label),
 * RC08-P1-47 (removed colliding hotkey `"k"`, honors `locked`), RC08-P2-04 (`zh_CN`),
 * and RC08-P3-09 (removed redundant tooltip portal).
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { CharacterFinderRowDto, CharacterFinderView, CharacterView, ObserverDashboardView, WorldLegendsView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import { fold } from "../../../l10n/text_norm.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  dispatchWindowCommand,
  fetchWindowView,
  formatUserCommandError,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
} from "../../components/index.js";
import { PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { FinderRow } from "./FinderRow.js";
import { findFirstUnloadedPage, matchesFinderQuery, pruneFinderRows } from "./finder_helpers.js";

export const route: WindowRouteMeta = {
  kind: "character_finder",
  surface: "panel",
  titleKey: "ui.character_finder.title",
};

const EMPTY_WATCHED_SET: ReadonlySet<string> = new Set();

/** Pure epoch-only world key for Character Finder (`RC15-8C-P2-01` — immune to async legend-count cache wipes). */
export function buildFinderWorldKey(worldResetEpoch: number): string {
  return `${worldResetEpoch}:world`;
}

const PAGE_SIZE = 500;

type FinderSortMode = "rating" | "realm" | "age" | "name";

const REALM_FILTERS: ReadonlyArray<{ readonly id: number | null; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: null, en: "All", vi: "Tất cả", zh: "全部" },
  { id: 0, en: "Qi", vi: "Luyện Khí", zh: "炼气" },
  { id: 1, en: "Found.", vi: "Trúc Cơ", zh: "筑基" },
  { id: 2, en: "Core", vi: "Kết Đan", zh: "结丹" },
  { id: 3, en: "Soul", vi: "Nguyên Anh", zh: "元婴" },
  { id: 4, en: "Deity", vi: "Hóa Thần", zh: "化神" },
];

function CharacterFinderPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  const resolvedSubject = useResolvedSubject("character_finder", subject);
  const [rawInitialSearch, setRawInitialSearch] = useState(resolvedSubject);
  const [foldedQuery, setFoldedQuery] = useState(() => fold(resolvedSubject));
  useEffect(() => {
    setRawInitialSearch(resolvedSubject);
    setFoldedQuery(fold(resolvedSubject));
  }, [resolvedSubject]);
  const [realmFilter, setRealmFilter] = useState<number | null>(null);
  const [sectFilter, setSectFilter] = useState<string>("all");
  const [aliveOnly, setAliveOnly] = useState(true);
  const [watchedOnly, setWatchedOnly] = useState(false);
  const [sortMode, setSortMode] = useState<FinderSortMode>("rating");
  const [watchedIds, setWatchedIds] = useState<ReadonlySet<string>>(() => new Set());
  const watchEpochRef = useRef(worldResetEpoch);
  const effectiveWatchedIds = watchEpochRef.current === worldResetEpoch ? watchedIds : EMPTY_WATCHED_SET;
  const watchedIdsRef = useRef<ReadonlySet<string>>(effectiveWatchedIds);
  watchedIdsRef.current = effectiveWatchedIds;
  const [extraWatchedRows, setExtraWatchedRows] = useState<readonly CharacterFinderRowDto[]>([]);
  const [watchError, setWatchError] = useState<string | null>(null);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [pageVersion, setPageVersion] = useState(0);
  const [, setManifestReady] = useState(0);

  const legendsQuery = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>(
    "finder_sect_catalog",
    { kind: "world_legends" },
  );
  // Key world identity strictly on monotonic `worldResetEpoch` (no async legend-count cache wipes, `RC15-8C-P2-01`).
  const worldKey = buildFinderWorldKey(worldResetEpoch);

  useEffect(() => {
    if (watchEpochRef.current !== worldResetEpoch) {
      watchEpochRef.current = worldResetEpoch;
      setWatchedIds(new Set());
      setExtraWatchedRows([]);
    }
  }, [worldResetEpoch]);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
  }, []);

  // Re-hydrate watchlist on revision/world reset without clearing loaded directory pages!
  useEffect(() => {
    let cancelled = false;
    const reqEpoch = worldResetEpoch;
    void fetchWindowView<ObserverDashboardView & { readonly kind: "observer_dashboard" }>({
      kind: "observer_dashboard",
    })
      .then((obs) => {
        if (cancelled || watchEpochRef.current !== reqEpoch) return;
        const hydrated = new Set<string>();
        for (const entry of obs.watched) {
          if (entry.target_kind === "person" || entry.target_kind === "npc") {
            hydrated.add(entry.target_id);
          }
        }
        setWatchedIds(hydrated);
      })
      .catch(() => undefined);
    return () => {
      cancelled = true;
    };
  }, [revision, worldResetEpoch]);

  const filterKey = `${worldKey}::${foldedQuery}::${realmFilter ?? "all"}::${sectFilter}::${aliveOnly ? "1" : "0"}`;
  const activeFilterRef = useRef(filterKey);
  const requestEpochRef = useRef(0);
  const lastWorldKeyRef = useRef(worldKey);
  const lastRevisionRef = useRef(revision);
  const rowsRef = useRef<Map<number, CharacterFinderRowDto>>(new Map());
  const loadedPagesRef = useRef<Set<number>>(new Set());
  const inflightPagesRef = useRef<Set<number>>(new Set());
  const sectOptionsRef = useRef<Map<string, string>>(new Map());

  // Seed sect dropdown from live `world_legends.great_powers` and clear on world switch.
  useEffect(() => {
    if (lastWorldKeyRef.current !== worldKey) {
      sectOptionsRef.current.clear();
      lastWorldKeyRef.current = worldKey;
    }
    for (const gp of legendsQuery.data?.great_powers ?? []) {
      sectOptionsRef.current.set(gp.sect_id, gp.name);
    }
    setPageVersion((v) => v + 1);
  }, [legendsQuery.data?.great_powers, worldKey]);

  const fetchPage = useCallback(
    (pageIndex: number, expectedKey: string, expectedEpoch: number): void => {
      if (loadedPagesRef.current.has(pageIndex) || inflightPagesRef.current.has(pageIndex)) {
        return;
      }
      inflightPagesRef.current.add(pageIndex);
      void fetchWindowView<CharacterFinderView & { readonly kind: "character_finder" }>({
        kind: "character_finder",
        query: foldedQuery,
        realm_filter: realmFilter,
        sect_filter: sectFilter === "all" ? null : sectFilter,
        alive_only: aliveOnly,
        offset: pageIndex * PAGE_SIZE,
        limit: PAGE_SIZE,
      }).then(
        (reply) => {
          inflightPagesRef.current.delete(pageIndex);
          if (activeFilterRef.current !== expectedKey || requestEpochRef.current !== expectedEpoch) return;
          loadedPagesRef.current.add(pageIndex);
          const base = pageIndex * PAGE_SIZE;
          for (let i = 0; i < reply.rows.length; i += 1) {
            const row = reply.rows[i];
            if (row !== undefined) {
              rowsRef.current.set(base + i, row);
              if (row.sect_id !== null && row.sect_id.length > 0) {
                sectOptionsRef.current.set(row.sect_id, row.sect_name ?? row.sect_id);
              }
            }
          }
          pruneFinderRows(rowsRef.current, reply.total, base + reply.rows.length, base + PAGE_SIZE);
          setTotal(reply.total);
          setLoading(false);
          setError(null);
          setPageVersion((v) => v + 1);
        },
        (err: unknown) => {
          inflightPagesRef.current.delete(pageIndex);
          if (activeFilterRef.current !== expectedKey || requestEpochRef.current !== expectedEpoch) return;
          setLoading(false);
          setError(err instanceof Error ? err.message : String(err));
        },
      );
    },
    [aliveOnly, foldedQuery, realmFilter, sectFilter],
  );

  useEffect(() => {
    const revChanged = lastRevisionRef.current !== revision;
    lastRevisionRef.current = revision;
    requestEpochRef.current += 1;
    const reqEpoch = requestEpochRef.current;
    if (revChanged && activeFilterRef.current === filterKey && loadedPagesRef.current.size > 0) {
      // Gracefully refresh active loaded pages on turn advance ONLY when filter/worldKey is unchanged.
      const prevPages = Array.from(loadedPagesRef.current);
      loadedPagesRef.current.clear();
      inflightPagesRef.current.clear();
      for (const p of prevPages) fetchPage(p, filterKey, reqEpoch);
      return;
    }
    activeFilterRef.current = filterKey;
    rowsRef.current.clear();
    loadedPagesRef.current.clear();
    inflightPagesRef.current.clear();
    setLoading(true);
    setError(null);
    setWatchError(null);
    fetchPage(0, filterKey, reqEpoch);
  }, [fetchPage, filterKey, revision]);

  // Resolve missing watched NPCs via exact O(1) `character_detail` (avoids substring `"p1"` matching `"p1000+"`).
  useEffect(() => {
    if (!watchedOnly || effectiveWatchedIds.size === 0) {
      setExtraWatchedRows([]);
      return undefined;
    }
    const loadedIds = new Set<string>();
    for (const r of rowsRef.current.values()) loadedIds.add(r.person_id);
    const missing = Array.from(effectiveWatchedIds).filter((id) => !loadedIds.has(id));
    if (missing.length === 0) {
      setExtraWatchedRows([]);
      return undefined;
    }
    let cancelled = false;
    void Promise.all(
      missing.map((pid) =>
        fetchWindowView<CharacterView & { readonly kind: "character_detail" }>({
          kind: "character_detail",
          person_id: pid,
        })
          .then((c): CharacterFinderRowDto | null => {
            if (c.person_id !== pid) return null;
            if (aliveOnly && !c.alive) return null;
            if (realmFilter !== null && c.realm_index !== realmFilter) return null;
            if (sectFilter !== "all" && c.sect_id !== sectFilter) return null;
            if (!matchesFinderQuery(c.name, c.person_id, foldedQuery)) {
              return null;
            }
            return {
              person_id: c.person_id,
              name: c.name,
              realm_index: c.realm_index,
              stage: c.stage,
              age: c.age,
              alive: c.alive,
              sect_id: c.sect_id,
              sect_name: c.sect_name,
              location_id: c.location_id,
              rating: c.combat_rating,
              is_beast: false,
            };
          })
          .catch(() => null),
      ),
    ).then((found) => {
      if (!cancelled) {
        setExtraWatchedRows(found.filter((r): r is CharacterFinderRowDto => r !== null));
      }
    });
    return () => {
      cancelled = true;
    };
  }, [aliveOnly, effectiveWatchedIds, foldedQuery, pageVersion, realmFilter, sectFilter, watchedOnly]);

  const toggleWatch = useCallback((personId: string): void => {
    setWatchError(null);
    const willWatch = !watchedIdsRef.current.has(personId);
    setWatchedIds((prev) => {
      const next = new Set(prev);
      if (willWatch) next.add(personId);
      else next.delete(personId);
      watchedIdsRef.current = next;
      return next;
    });
    void dispatchWindowCommand({
      kind: "observer_watch",
      watch_kind: "person",
      target_id: personId,
      watched: willWatch,
    }).then((res) => {
      if (res.ok) {
        playUiCue("button_click");
        return;
      }
      setWatchedIds((prev) => {
        const reverted = new Set(prev);
        if (willWatch) reverted.delete(personId);
        else reverted.add(personId);
        watchedIdsRef.current = reverted;
        return reverted;
      });
      setWatchError(formatUserCommandError(res, lang));
      playUiCue("refusal");
    });
  }, [lang]);

  const sectOptions = useMemo(() => {
    void pageVersion;
    return Array.from(sectOptionsRef.current.entries()).sort((a, b) => a[1].localeCompare(b[1]));
  }, [pageVersion]);

  // Host sorts globally by rating DESC; use lazy virtual paging for default rating sort.
  const useLoadedSortView = sortMode !== "rating" || watchedOnly;

  const sortedLoadedRows = useMemo(() => {
    void pageVersion;
    const byId = new Map<string, CharacterFinderRowDto>();
    for (const r of rowsRef.current.values()) byId.set(r.person_id, r);
    for (const r of extraWatchedRows) byId.set(r.person_id, r);
    const list = Array.from(byId.values()).filter((r) => !watchedOnly || effectiveWatchedIds.has(r.person_id));
    if (sortMode === "realm") {
      return list.sort((a, b) => b.realm_index - a.realm_index || b.stage - a.stage || (b.rating ?? -1) - (a.rating ?? -1));
    }
    if (sortMode === "age") {
      return list.sort((a, b) => b.age - a.age || b.realm_index - a.realm_index);
    }
    if (sortMode === "name") {
      return list.sort((a, b) => a.name.localeCompare(b.name));
    }
    return list.sort((a, b) => (b.rating ?? -1) - (a.rating ?? -1) || b.realm_index - a.realm_index);
  }, [effectiveWatchedIds, extraWatchedRows, pageVersion, sortMode, watchedOnly]);

  const slotIndices = useMemo(
    () => Array.from({ length: total }, (_, idx) => idx),
    [total],
  );

  const renderSlot = (rowIndex: number) => {
    const row = rowsRef.current.get(rowIndex);
    if (row === undefined) {
      const pageIndex = Math.floor(rowIndex / PAGE_SIZE);
      if (!loadedPagesRef.current.has(pageIndex) && !inflightPagesRef.current.has(pageIndex)) {
        const expectedKey = activeFilterRef.current;
        const expectedEpoch = requestEpochRef.current;
        queueMicrotask(() => fetchPage(pageIndex, expectedKey, expectedEpoch));
      }
      return (
        <div style={{ height: 52, padding: "14px 10px", borderBottom: "1px solid var(--ttd-parchment-border)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Loading row...", "Đang tải...", "正在载入...")}
        </div>
      );
    }
    return (
      <FinderRow
        row={row}
        lang={lang}
        watched={effectiveWatchedIds.has(row.person_id)}
        locked={locked}
        onToggleWatch={toggleWatch}
      />
    );
  };

  const nextUnloadedPage = findFirstUnloadedPage(loadedPagesRef.current, total, PAGE_SIZE);

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-character_finder" aria-busy={loading}>
      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" aria-hidden="true" width={22} height={22} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Cultivator Directory", "Danh Bạ Tu Sĩ", "修士名录")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Search living & fallen cultivators across the realm", "Tra cứu toàn bộ tu sĩ sống và đã mất", "检索天下在世与已故修士")}
          </div>
        </div>
        <span
          style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}
          data-testid="character-finder-total"
          data-loading={loading ? "true" : "false"}
          data-query={foldedQuery}
        >
          {loading ? "…" : total.toLocaleString("en-US")}
        </span>
      </header>

      <section style={PANEL_SECTION_STYLE}>
        <UncontrolledTextInput
          id="character-finder-search"
          className="ttd-input"
          type="search"
          defaultValue={rawInitialSearch}
          ariaLabel={uiText(lang, "Search cultivators", "Tìm kiếm tu sĩ", "搜索修士")}
          placeholder={uiText(lang, "Search name or person ID...", "Tìm tên hoặc mã nhân vật...", "搜索姓名或编号...")}
          debounceMs={90}
          onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)}
        />

        <div style={FILTER_ROW_STYLE}>
          {REALM_FILTERS.map((rf) => (
            <button
              key={rf.id === null ? "all" : `r-${rf.id}`}
              type="button"
              className={`ttd-btn ttd-btn-compact ${realmFilter === rf.id ? "ttd-btn-active" : ""}`}
              data-testid={`finder-realm-${rf.id === null ? "all" : rf.id}`}
              onClick={() => {
                setRealmFilter(rf.id);
                playUiCue("tab_switch");
              }}
            >
              {uiText(lang, rf.en, rf.vi, rf.zh)}
            </button>
          ))}
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <select
            aria-label={uiText(lang, "Filter by sect", "Lọc theo tông môn", "按宗门筛选")}
            value={sectFilter}
            onChange={(ev) => {
              setSectFilter(ev.currentTarget.value);
              playUiCue("tab_switch");
            }}
            className="ttd-input"
            style={{ flex: 1, minWidth: 120 }}
            data-testid="finder-sect-select"
          >
            <option value="all">{uiText(lang, "All Sects", "Mọi Tông Môn", "全部宗门")}</option>
            {sectOptions.map(([sid, sname]) => (
              <option key={sid} value={sid}>
                {sname}
              </option>
            ))}
          </select>

          <select
            aria-label={uiText(lang, "Sort directory", "Sắp xếp danh bạ", "排序方式")}
            value={sortMode}
            onChange={(ev) => {
              setSortMode(ev.currentTarget.value as FinderSortMode);
              playUiCue("tab_switch");
            }}
            className="ttd-input"
            style={{ flex: "none", width: 112 }}
          >
            <option value="rating">{uiText(lang, "Sort: Power", "Xếp: Lực", "排序：战力")}</option>
            <option value="realm">{uiText(lang, "Sort: Realm", "Xếp: Cảnh", "排序：境界")}</option>
            <option value="age">{uiText(lang, "Sort: Age", "Xếp: Tuổi", "排序：年龄")}</option>
            <option value="name">{uiText(lang, "Sort: Name", "Xếp: Tên", "排序：姓名")}</option>
          </select>

          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${aliveOnly ? "ttd-btn-active" : ""}`}
            data-testid="finder-alive-toggle"
            onClick={() => {
              setAliveOnly((prev) => !prev);
              playUiCue("tab_switch");
            }}
          >
            {aliveOnly
              ? uiText(lang, "Alive Only", "Chỉ Sống", "仅在世")
              : uiText(lang, "All Status", "Cả Đã Mất", "全部状态")}
          </button>

          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${watchedOnly ? "ttd-btn-active" : ""}`}
            data-testid="finder-watched-toggle"
            onClick={() => {
              setWatchedOnly((prev) => !prev);
              playUiCue("tab_switch");
            }}
          >
            {uiText(lang, "Watched", "Đang dõi", "已关注")} ({effectiveWatchedIds.size})
          </button>
        </div>

        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(lang, "Virtualized WorldDb roster — click row to inspect", "Danh bạ ảo hóa trực tiếp — nhấp dòng để xem nhân vật", "虚拟化名录——点击条目查看人物")}
        </span>
      </section>

      {watchError !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{watchError}</div>}

      {useLoadedSortView && !watchedOnly && rowsRef.current.size < total && (
        <div style={{ ...NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }} role="status" data-testid="character-finder-partial-note">
          <span>
            {uiText(
              lang,
              `Sorting ${rowsRef.current.size} loaded of ${total} cultivators.`,
              `Đang sắp xếp ${rowsRef.current.size} trên ${total} tu sĩ đã tải.`,
              `正在排序已载入的 ${rowsRef.current.size} / ${total} 名修士。`,
            )}
          </span>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={nextUnloadedPage === null}
            data-testid="btn-finder-load-more"
            onClick={() => {
              if (nextUnloadedPage !== null) {
                fetchPage(nextUnloadedPage, activeFilterRef.current, requestEpochRef.current);
              }
            }}
          >
            {uiText(lang, "Load more (+500)", "Tải thêm (+500)", "加载更多 (+500)")}
          </button>
        </div>
      )}

      {loading && (
        <div style={NOTICE_STYLE} data-testid="character-finder-loading">{uiText(lang, "Scanning living continent roster...", "Đang quét danh bạ tu sĩ...", "正在扫描修士名录...")}</div>
      )}

      {error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: error, errorCode: null }, lang)}
        </div>
      )}

      {!loading && (
        <div style={{ border: "1px solid var(--ttd-parchment-border)", borderRadius: 4, backgroundColor: "var(--ttd-parchment-card)", overflow: "hidden" }}>
          {useLoadedSortView ? (
            <VirtualList
              items={sortedLoadedRows}
              estimateSize={52}
              height={420}
              getItemKey={(r, idx) => `${idx}:${r.person_id}`}
              renderItem={(r) => (
                <FinderRow
                  row={r}
                  lang={lang}
                  watched={effectiveWatchedIds.has(r.person_id)}
                  locked={locked}
                  onToggleWatch={toggleWatch}
                />
              )}
              testId="character-finder-virtual-list"
              ariaLabel={uiText(lang, "Cultivator directory list", "Danh sách tu sĩ", "修士名录列表")}
              emptyState={uiText(lang, "No cultivators match your filter.", "Không có tu sĩ phù hợp.", "无符合条件的修士。")}
            />
          ) : (
            <VirtualList
              items={slotIndices}
              estimateSize={52}
              height={420}
              getItemKey={(idx) => {
                const row = rowsRef.current.get(idx);
                return row !== undefined ? `${idx}:${row.person_id}` : `slot-${idx}`;
              }}
              renderItem={(idx) => renderSlot(idx)}
              testId="character-finder-virtual-list"
              ariaLabel={uiText(lang, "Cultivator directory list", "Danh sách tu sĩ", "修士名录列表")}
              emptyState={uiText(lang, "No cultivators match your filter.", "Không có tu sĩ phù hợp.", "无符合条件的修士。")}
            />
          )}
        </div>
      )}
    </div>
  );
}

export default CharacterFinderPanel;
