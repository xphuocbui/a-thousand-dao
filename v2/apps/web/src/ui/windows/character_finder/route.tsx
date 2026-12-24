/**
 * Auto-registered `character_finder` panel backed by live `ViewReq::CharacterFinder`.
 *
 * Song-Ming Cultivator Directory virtualizing 6,000+ living/fallen NPCs with lazy
 * 500-row paging, painted portraits (`resolvePortraitUrl`), realm/sect/alive/watched
 * filters, client sort modes, Vietnamese-safe search, and Watch/Interact/Inspect verbs.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { CharacterFinderRowDto, CharacterFinderView, ObserverDashboardView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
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
  WindowTooltipPortal,
  dispatchWindowCommand,
  fetchWindowView,
  uiText,
  useWindowLocale,
} from "../../components/index.js";
import { PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { FinderRow } from "./FinderRow.js";

export const route: WindowRouteMeta = {
  kind: "character_finder",
  surface: "panel",
  hotkey: "k",
  titleKey: "ui.character_finder.title",
};

const PAGE_SIZE = 500;

type FinderSortMode = "rating" | "realm" | "age" | "name";

const REALM_FILTERS: ReadonlyArray<{ readonly id: number | null; readonly en: string; readonly vi: string }> = [
  { id: null, en: "All", vi: "Tất cả" },
  { id: 0, en: "Qi", vi: "Luyện Khí" },
  { id: 1, en: "Found.", vi: "Trúc Cơ" },
  { id: 2, en: "Core", vi: "Kết Đan" },
  { id: 3, en: "Soul", vi: "Nguyên Anh" },
  { id: 4, en: "Sever", vi: "Hóa Thần" },
];

function CharacterFinderPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [foldedQuery, setFoldedQuery] = useState("");
  const [realmFilter, setRealmFilter] = useState<number | null>(null);
  const [sectFilter, setSectFilter] = useState<string>("all");
  const [aliveOnly, setAliveOnly] = useState(true);
  const [watchedOnly, setWatchedOnly] = useState(false);
  const [sortMode, setSortMode] = useState<FinderSortMode>("rating");
  const [watchedIds, setWatchedIds] = useState<ReadonlySet<string>>(() => new Set());
  const [watchError, setWatchError] = useState<string | null>(null);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [pageVersion, setPageVersion] = useState(0);
  const [, setManifestReady] = useState(0);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
    let cancelled = false;
    void fetchWindowView<ObserverDashboardView & { readonly kind: "observer_dashboard" }>({
      kind: "observer_dashboard",
    })
      .then((obs) => {
        if (cancelled) return;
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
  }, []);

  const filterKey = `${foldedQuery}::${realmFilter ?? "all"}::${sectFilter}::${aliveOnly ? "1" : "0"}`;
  const activeFilterRef = useRef(filterKey);
  const rowsRef = useRef<Map<number, CharacterFinderRowDto>>(new Map());
  const loadedPagesRef = useRef<Set<number>>(new Set());
  const inflightPagesRef = useRef<Set<number>>(new Set());
  const sectOptionsRef = useRef<Map<string, string>>(new Map());

  const fetchPage = useCallback(
    (pageIndex: number, expectedKey: string): void => {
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
          if (activeFilterRef.current !== expectedKey) return;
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
          setTotal(reply.total);
          setLoading(false);
          setError(null);
          setPageVersion((v) => v + 1);
        },
        (err: unknown) => {
          inflightPagesRef.current.delete(pageIndex);
          if (activeFilterRef.current !== expectedKey) return;
          setLoading(false);
          setError(err instanceof Error ? err.message : String(err));
        },
      );
    },
    [aliveOnly, foldedQuery, realmFilter, sectFilter],
  );

  useEffect(() => {
    activeFilterRef.current = filterKey;
    rowsRef.current.clear();
    loadedPagesRef.current.clear();
    inflightPagesRef.current.clear();
    setLoading(true);
    setError(null);
    setTotal(0);
    fetchPage(0, filterKey);
  }, [fetchPage, filterKey]);

  const toggleWatch = useCallback((personId: string): void => {
    setWatchError(null);
    const willWatch = !watchedIds.has(personId);
    setWatchedIds((prev) => {
      const next = new Set(prev);
      if (willWatch) next.add(personId);
      else next.delete(personId);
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
        return reverted;
      });
      setWatchError(`${res.errorCode ?? "watch_failed"}: ${res.message}`);
      playUiCue("refusal");
    });
  }, [watchedIds]);

  const sectOptions = useMemo(() => {
    void pageVersion;
    return Array.from(sectOptionsRef.current.entries())
      .sort((a, b) => a[1].localeCompare(b[1]))
      .slice(0, 60);
  }, [pageVersion]);

  const useLoadedSortView = watchedOnly || sortMode !== "rating";

  const sortedLoadedRows = useMemo(() => {
    void pageVersion;
    if (!useLoadedSortView) return [];
    const list = Array.from(rowsRef.current.values()).filter((r) => !watchedOnly || watchedIds.has(r.person_id));
    if (sortMode === "realm") {
      return list.sort((a, b) => b.realm_index - a.realm_index || b.stage - a.stage || (b.rating ?? 0) - (a.rating ?? 0));
    }
    if (sortMode === "age") {
      return list.sort((a, b) => b.age - a.age || b.realm_index - a.realm_index);
    }
    if (sortMode === "name") {
      return list.sort((a, b) => a.name.localeCompare(b.name));
    }
    return list.sort((a, b) => (b.rating ?? -1) - (a.rating ?? -1));
  }, [pageVersion, sortMode, useLoadedSortView, watchedIds, watchedOnly]);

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
        queueMicrotask(() => fetchPage(pageIndex, expectedKey));
      }
      return (
        <div style={{ height: 52, padding: "14px 10px", borderBottom: "1px solid var(--ttd-parchment-border)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Loading row...", "Đang tải...")}
        </div>
      );
    }
    return (
      <FinderRow
        row={row}
        lang={lang}
        watched={watchedIds.has(row.person_id)}
        onToggleWatch={toggleWatch}
      />
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-character_finder">
      <WindowTooltipPortal />

      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" aria-hidden="true" width={22} height={22} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Cultivator Directory", "Danh Bạ Tu Sĩ")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Search living & fallen cultivators across the realm", "Tra cứu toàn bộ tu sĩ sống và đã mất")}
          </div>
        </div>
        <span
          style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}
          data-testid="character-finder-total"
        >
          {total.toLocaleString("en-US")}
        </span>
      </header>

      <section style={PANEL_SECTION_STYLE}>
        <UncontrolledTextInput
          id="character-finder-search"
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search cultivators", "Tìm kiếm tu sĩ")}
          placeholder={uiText(lang, "Search name or person ID...", "Tìm tên hoặc mã nhân vật...")}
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
              {uiText(lang, rf.en, rf.vi)}
            </button>
          ))}
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <select
            aria-label={uiText(lang, "Filter by sect", "Lọc theo tông môn")}
            value={sectFilter}
            onChange={(ev) => {
              setSectFilter(ev.currentTarget.value);
              playUiCue("tab_switch");
            }}
            className="ttd-input"
            style={{ flex: 1, minWidth: 120 }}
            data-testid="finder-sect-select"
          >
            <option value="all">{uiText(lang, "All Sects", "Mọi Tông Môn")}</option>
            {sectOptions.map(([sid, sname]) => (
              <option key={sid} value={sid}>
                {sname}
              </option>
            ))}
          </select>

          <select
            aria-label={uiText(lang, "Sort directory", "Sắp xếp danh bạ")}
            value={sortMode}
            onChange={(ev) => {
              setSortMode(ev.currentTarget.value as FinderSortMode);
              playUiCue("tab_switch");
            }}
            className="ttd-input"
            style={{ flex: "none", width: 112 }}
          >
            <option value="rating">{uiText(lang, "Sort: Power", "Xếp: Lực")}</option>
            <option value="realm">{uiText(lang, "Sort: Realm", "Xếp: Cảnh")}</option>
            <option value="age">{uiText(lang, "Sort: Age", "Xếp: Tuổi")}</option>
            <option value="name">{uiText(lang, "Sort: Name", "Xếp: Tên")}</option>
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
            {aliveOnly ? uiText(lang, "Alive Only", "Chỉ Sống") : uiText(lang, "All Status", "Cả Đã Mất")}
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
            {uiText(lang, "Watched", "Đang dõi")} ({watchedIds.size})
          </button>
        </div>

        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(lang, "Virtualized WorldDb roster — click row to inspect", "Danh bạ ảo hóa trực tiếp — nhấp dòng để xem nhân vật")}
        </span>
      </section>

      {watchError !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{watchError}</div>}

      {useLoadedSortView && rowsRef.current.size < total && (
        <div style={NOTICE_STYLE} role="status" data-testid="character-finder-partial-note">
          {uiText(
            lang,
            `Filtering/sorting ${rowsRef.current.size} loaded of ${total} cultivators. Scroll the default Power view to load more pages.`,
            `Đang lọc/sắp xếp ${rowsRef.current.size} trên ${total} tu sĩ đã tải. Cuộn danh sách mặc định để tải thêm trang.`,
          )}
        </div>
      )}

      {loading && total === 0 && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Scanning living continent roster...", "Đang quét danh bạ tu sĩ...")}</div>
      )}

      {error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{error}</div>}

      {(!loading || total > 0) && (
        <div style={{ border: "1px solid var(--ttd-parchment-border)", borderRadius: 4, backgroundColor: "var(--ttd-parchment-card)", overflow: "hidden" }}>
          {useLoadedSortView ? (
            <VirtualList
              items={sortedLoadedRows}
              estimateSize={52}
              height={420}
              getItemKey={(r) => r.person_id}
              renderItem={(r) => (
                <FinderRow
                  row={r}
                  lang={lang}
                  watched={watchedIds.has(r.person_id)}
                  onToggleWatch={toggleWatch}
                />
              )}
              testId="character-finder-virtual-list"
              ariaLabel={uiText(lang, "Cultivator directory list", "Danh sách tu sĩ")}
              emptyState={uiText(lang, "No cultivators match your filter.", "Không có tu sĩ phù hợp.")}
            />
          ) : (
            <VirtualList
              items={slotIndices}
              estimateSize={52}
              height={420}
              getItemKey={(idx) => rowsRef.current.get(idx)?.person_id ?? `slot-${idx}`}
              renderItem={(idx) => renderSlot(idx)}
              testId="character-finder-virtual-list"
              ariaLabel={uiText(lang, "Cultivator directory list", "Danh sách tu sĩ")}
              emptyState={uiText(lang, "No cultivators match your filter.", "Không có tu sĩ phù hợp.")}
            />
          )}
        </div>
      )}
    </div>
  );
}

export default CharacterFinderPanel;
