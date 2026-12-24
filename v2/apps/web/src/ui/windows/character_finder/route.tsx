/**
 * Auto-registered `character_finder` panel backed by live `ViewReq::CharacterFinder`.
 *
 * Virtualizes all 5,000+ living/deceased Y200 NPCs using `@tanstack/react-virtual`
 * (`VirtualList`) with lazy 500-row paging, Vietnamese-safe `<UncontrolledTextInput>`,
 * realm/sect/alive filters, and row click navigation to `character`.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { CharacterFinderRowDto, CharacterFinderView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  WindowTooltipPortal,
  fetchWindowView,
  formatNum,
  formatRealm,
  navigateToWindow,
  uiText,
  useWindowLocale,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "character_finder",
  surface: "panel",
  hotkey: "k",
  titleKey: "ui.character_finder.title",
};

const PAGE_SIZE = 500;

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
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [pageVersion, setPageVersion] = useState(0);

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
          if (activeFilterRef.current !== expectedKey) {
            return;
          }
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
          if (activeFilterRef.current !== expectedKey) {
            return;
          }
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

  const slotIndices = useMemo(
    () => Array.from({ length: total }, (_, idx) => idx),
    [total],
  );

  const sectOptions = useMemo(() => {
    // Re-read collected live sect options whenever new pages arrive.
    void pageVersion;
    return Array.from(sectOptionsRef.current.entries())
      .sort((a, b) => a[1].localeCompare(b[1]))
      .slice(0, 60);
  }, [pageVersion]);

  const renderSlot = (rowIndex: number) => {
    const row = rowsRef.current.get(rowIndex);
    if (row === undefined) {
      const pageIndex = Math.floor(rowIndex / PAGE_SIZE);
      if (!loadedPagesRef.current.has(pageIndex) && !inflightPagesRef.current.has(pageIndex)) {
        const expectedKey = activeFilterRef.current;
        queueMicrotask(() => fetchPage(pageIndex, expectedKey));
      }
      return (
        <div
          style={{
            height: 36,
            padding: "8px 10px",
            borderBottom: "1px solid var(--ttd-tile-edge)",
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-bone-muted)",
          }}
        >
          {uiText(lang, "Loading row...", "Đang tải...")}
        </div>
      );
    }

    return (
      <button
        type="button"
        data-testid={`finder-row-${row.person_id}`}
        onClick={() => navigateToWindow("character", row.person_id)}
        style={{
          width: "100%",
          height: 36,
          display: "flex",
          alignItems: "center",
          gap: 8,
          padding: "4px 8px",
          border: "none",
          borderBottom: "1px solid var(--ttd-tile-edge)",
          backgroundColor: "transparent",
          color: "var(--ttd-bone)",
          fontFamily: "var(--ttd-font-body)",
          fontSize: "var(--ttd-text-compact)",
          fontVariantNumeric: "tabular-nums",
          cursor: "pointer",
          textAlign: "left",
        }}
      >
        <span style={{ width: 52, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass)" }}>
          {row.person_id}
        </span>
        <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          <strong style={{ color: row.alive ? "var(--ttd-parchment)" : "var(--ttd-bone-muted)" }}>
            {row.name}
          </strong>
          {row.sect_name !== null && (
            <span style={{ marginLeft: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
              {row.sect_name}
            </span>
          )}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", whiteSpace: "nowrap" }}>
          {formatRealm(row.realm_index, lang)}
        </span>
        <span style={{ minWidth: 42, textAlign: "right", color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-xs)" }}>
          {row.rating !== null ? formatNum(row.rating, 0) : "—"}
        </span>
      </button>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-character_finder">
      <WindowTooltipPortal />

      <section style={SECTION_STYLE}>
        <div style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Cultivator Directory", "Danh Bạ Tu Sĩ")}</span>
          <span style={PILL_BADGE_STYLE} data-testid="character-finder-total">
            {total.toLocaleString("en-US")}
          </span>
        </div>

        <UncontrolledTextInput
          id="character-finder-search"
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search cultivators", "Tìm kiếm tu sĩ")}
          placeholder={uiText(
            lang,
            "Search name or person ID...",
            "Tìm tên hoặc mã nhân vật...",
          )}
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
              onClick={() => setRealmFilter(rf.id)}
            >
              {uiText(lang, rf.en, rf.vi)}
            </button>
          ))}
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <select
            aria-label={uiText(lang, "Filter by sect", "Lọc theo tông môn")}
            value={sectFilter}
            onChange={(ev) => setSectFilter(ev.currentTarget.value)}
            className="ttd-input"
            style={{ flex: 1, minWidth: 140 }}
            data-testid="finder-sect-select"
          >
            <option value="all">{uiText(lang, "All Sects", "Mọi Tông Môn")}</option>
            {sectOptions.map(([sid, sname]) => (
              <option key={sid} value={sid}>
                {sname}
              </option>
            ))}
          </select>

          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${aliveOnly ? "ttd-btn-active" : ""}`}
            data-testid="finder-alive-toggle"
            onClick={() => setAliveOnly((prev) => !prev)}
          >
            {aliveOnly
              ? uiText(lang, "Alive Only", "Chỉ Còn Sống")
              : uiText(lang, "Include Fallen", "Gồm Đã Mất")}
          </button>
        </div>

        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(
            lang,
            "Virtualized live WorldDb index — click row to inspect",
            "Danh bạ ảo hóa trực tiếp — nhấp dòng để xem nhân vật",
          )}
        </span>
      </section>

      {loading && total === 0 && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Scanning living continent roster...", "Đang quét danh bạ tu sĩ...")}
        </div>
      )}

      {error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {error}
        </div>
      )}

      {(!loading || total > 0) && (
        <VirtualList
          items={slotIndices}
          estimateSize={36}
          height={420}
          getItemKey={(idx) => {
            const row = rowsRef.current.get(idx);
            return row !== undefined ? row.person_id : `slot-${idx}`;
          }}
          renderItem={(idx) => renderSlot(idx)}
          testId="character-finder-virtual-list"
          ariaLabel={uiText(lang, "Cultivator directory list", "Danh sách tu sĩ")}
          emptyState={uiText(lang, "No cultivators match your filter.", "Không có tu sĩ phù hợp.")}
        />
      )}
    </div>
  );
}

export default CharacterFinderPanel;
