/**
 * Auto-registered `wiki` panel implementing v1 `07_wiki.png` warm parchment parity.
 *
 * - Passes the active backend `category` directly to `wiki_index` so ALL 15,779
 *   entries browse cleanly across every tab with zero 500-entry truncation (H09 P0-01).
 * - Uses strict `entry.category` + exact glossary slug sets (zero `body_markup` mis-bucketing).
 * - Shows honest empty state when a bucket has 0 entries (never dumps all entries).
 * - Formats total counts with thousands separators (`15,779`).
 * - Fixes "Back to entries" after deep-link navigation (C05 P1-18).
 */

import { useEffect, useMemo, useState } from "react";
import type { WikiEntryDto, WikiView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { PANEL_CARD_STYLE, PANEL_TAB_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  WindowTooltipPortal,
  closeActiveWindowPanel,
  fetchWindowView,
  formatNum,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";
import {
  WIKI_BACKEND_CATEGORIES,
  WIKI_JADE_PILL_STYLE,
  WIKI_TABS,
  classifyWikiEntry,
  resolveWikiEntryIcon,
  trWiki,
  wikiIconSocketStyle,
  type WikiBackendCategory,
  type WikiTabId,
} from "./wiki_helpers.js";
import { WikiEntryDetail } from "./WikiEntryDetail.js";

export const route: WindowRouteMeta = {
  kind: "wiki",
  surface: "panel",
  hotkey: "F1",
  titleKey: "ui.wiki.title",
};

const PAGE_LIMIT = 40;
const grandTotalCache = new Map<string, number>();

function WikiPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const initialSubject = useResolvedSubject("wiki", subject);
  const [foldedQuery, setFoldedQuery] = useState("");
  const [activeTab, setActiveTab] = useState<WikiTabId>("terms");
  const [searchAllCategories, setSearchAllCategories] = useState(true);
  const [selectedSlug, setSelectedSlug] = useState<string | null>(null);
  const [dismissedSubject, setDismissedSubject] = useState<string>("");
  const [visibleCount, setVisibleCount] = useState(PAGE_LIMIT);
  const [grandTotal, setGrandTotal] = useState<number | null>(() => grandTotalCache.get(lang) ?? null);

  // Reset dismissal when navigated to a new deep-link subject.
  useEffect(() => {
    if (initialSubject.length > 0 && initialSubject !== dismissedSubject) {
      setSelectedSlug(null);
    }
  }, [dismissedSubject, initialSubject]);

  // Pressing F1 while Wiki is open closes Wiki and resumes any suspended FullScreenHost.
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key === "F1" && !ev.isComposing && ev.keyCode !== 229) {
        ev.preventDefault();
        ev.stopPropagation();
        closeActiveWindowPanel();
      }
    };
    window.addEventListener("keydown", onKeyDown, { capture: true });
    return () => window.removeEventListener("keydown", onKeyDown, { capture: true });
  }, []);

  // Load exact grand total across all backend categories once per locale (cached).
  useEffect(() => {
    const cached = grandTotalCache.get(lang);
    if (cached !== undefined) {
      setGrandTotal(cached);
      return undefined;
    }
    let cancelled = false;
    void Promise.all(
      WIKI_BACKEND_CATEGORIES.map((cat: WikiBackendCategory) =>
        fetchWindowView<WikiView & { readonly kind: "wiki_index" }>({
          kind: "wiki_index",
          query: null,
          category: cat,
        })
          .then((res) => res.total)
          .catch(() => 0),
      ),
    ).then((counts) => {
      if (cancelled) return;
      const sum = counts.reduce((acc, n) => acc + n, 0);
      if (sum > 0) {
        grandTotalCache.set(lang, sum);
        setGrandTotal(sum);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [lang]);

  const activeSpec = WIKI_TABS.find((t) => t.id === activeTab) ?? WIKI_TABS[0]!;
  const isSearching = foldedQuery.length > 0;
  const queryCategory: WikiBackendCategory | null =
    isSearching && searchAllCategories ? null : activeSpec.backendCategory;

  const query = useWindowQuery<WikiView & { readonly kind: "wiki_index" }>(
    `wiki_index:${queryCategory ?? "all"}:${foldedQuery}`,
    {
      kind: "wiki_index",
      query: isSearching ? foldedQuery : null,
      category: queryCategory,
    },
  );

  const data = query.data;

  // Also resolve deep-link entry directly when opening from a tooltip/link that may live in another tab.
  const deepLinkQuery = useWindowQuery<WikiView & { readonly kind: "wiki_index" }>(
    `wiki_deep:${initialSubject}`,
    { kind: "wiki_index", query: initialSubject, category: null },
    initialSubject.length > 0 && initialSubject !== dismissedSubject,
  );

  const displayedEntries: readonly WikiEntryDto[] = useMemo(() => {
    const raw = data?.entries ?? [];
    if (isSearching && searchAllCategories) return raw;
    if (activeSpec.backendCategory === "glossary") {
      return raw.filter((entry) => classifyWikiEntry(entry) === activeTab);
    }
    return raw;
  }, [activeSpec.backendCategory, activeTab, data, isSearching, searchAllCategories]);

  const selectedEntry: WikiEntryDto | null = useMemo(() => {
    const all = data?.entries ?? [];
    if (selectedSlug !== null) {
      return all.find((e) => e.slug === selectedSlug) ?? null;
    }
    if (initialSubject.length > 0 && initialSubject !== dismissedSubject) {
      const fromMain = all.find(
        (e) => e.slug === initialSubject || e.slug.endsWith(`/${initialSubject}`),
      );
      if (fromMain !== undefined) return fromMain;
      const fromDeep = (deepLinkQuery.data?.entries ?? []).find(
        (e) => e.slug === initialSubject || e.slug.endsWith(`/${initialSubject}`),
      );
      return fromDeep ?? null;
    }
    return null;
  }, [data, deepLinkQuery.data, dismissedSubject, initialSubject, selectedSlug]);

  const headerTotal = grandTotal ?? (data?.total ?? 0);
  const sectionCount = isSearching && searchAllCategories ? (data?.total ?? 0) : displayedEntries.length;

  const dismissSelection = (): void => {
    setSelectedSlug(null);
    if (initialSubject.length > 0) {
      setDismissedSubject(initialSubject);
    }
  };

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }}
      data-testid="window-wiki"
    >
      <WindowTooltipPortal />

      {/* Header bar: formatted grand total (single clean jade pill, no duplication) */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          fontSize: 12.5,
          color: "var(--ttd-ink-dark)",
        }}
      >
        <span style={{ fontWeight: 600 }}>
          {trWiki(lang, "Wiki · Entries", "Đạo Điển · Mục từ", "道典 · 条目")}
        </span>
        {data !== null && (
          <span style={WIKI_JADE_PILL_STYLE}>
            <img src="/assets/ui/ornaments/seal_jade.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
            <span data-testid="wiki-total" data-total={headerTotal}>
              {formatNum(isSearching ? sectionCount : headerTotal, 0)}
            </span>
          </span>
        )}
      </div>

      {/* Category tabs mapped to canonical backend categories */}
      <div
        role="tablist"
        aria-label={trWiki(lang, "Wiki categories", "Danh mục đạo điển", "道典分类")}
        style={{ display: "flex", flexWrap: "wrap", gap: 3 }}
      >
        {WIKI_TABS.map((tab) => {
          const active = !(isSearching && searchAllCategories) && activeTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              data-testid={`wiki-cat-${tab.id}`}
              onClick={() => {
                dismissSelection();
                setActiveTab(tab.id);
                setSearchAllCategories(false);
                setVisibleCount(PAGE_LIMIT);
              }}
              style={{
                ...PANEL_TAB_STYLE,
                border: active ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                backgroundColor: active ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
                color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                padding: "3px 7px",
                fontSize: 11,
              }}
            >
              <img src={tab.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {trWiki(lang, tab.en, tab.vi, tab.zh)}
            </button>
          );
        })}
      </div>

      {/* Search bar + optional All-Categories scope pill */}
      <div style={{ display: "flex", alignItems: "center", gap: 5 }}>
        <UncontrolledTextInput
          id="wiki-search-input"
          className="ttd-input"
          type="search"
          ariaLabel={trWiki(lang, "Search the wiki", "Tìm kiếm đạo điển", "搜索道典")}
          placeholder={trWiki(lang, "Search the wiki... (Ctrl+F)", "Tìm kiếm đạo điển...", "搜索道典...")}
          debounceMs={30}
          onDebouncedChange={(_raw, folded) => {
            setFoldedQuery(folded);
            if (folded.length > 0) setSearchAllCategories(true);
            dismissSelection();
            setVisibleCount(PAGE_LIMIT);
          }}
        />
        {isSearching && (
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${searchAllCategories ? "ttd-btn-active" : ""}`}
            onClick={() => setSearchAllCategories((v) => !v)}
            data-testid="btn-wiki-search-scope"
          >
            {searchAllCategories
              ? trWiki(lang, "All Categories", "Tất cả mục", "全部分类")
              : trWiki(lang, activeSpec.en, activeSpec.vi, activeSpec.zh)}
          </button>
        )}
      </div>

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {trWiki(lang, "Loading live codex entries...", "Đang tải đạo điển...", "正在载入道典条目...")}
        </div>
      )}
      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>
      )}

      {/* Selected inline detail reader OR 2-column beveled parchment tile grid */}
      {selectedEntry !== null && (
        <WikiEntryDetail
          entry={selectedEntry}
          tabId={classifyWikiEntry(selectedEntry)}
          onBack={dismissSelection}
          lang={lang}
        />
      )}

      {data !== null && selectedEntry === null && (
        <section
          style={{
            ...PANEL_CARD_STYLE,
            padding: "8px 9px",
            gap: 7,
            backgroundColor: "var(--ttd-parchment-base)",
            border: "1px solid var(--ttd-sepia-line)",
          }}
          data-testid="wiki-virtual-list"
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
            <span
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 5,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: 13.5,
                fontWeight: 700,
                letterSpacing: "0.05em",
                textTransform: "uppercase",
                color: "var(--ttd-ink-dark)",
              }}
            >
              <img src={activeSpec.icon} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {isSearching && searchAllCategories
                ? trWiki(lang, "SEARCH RESULTS", "KẾT QUẢ TÌM KIẾM", "搜索结果")
                : trWiki(lang, activeSpec.en.toUpperCase(), activeSpec.vi.toUpperCase(), activeSpec.zh)}
            </span>
            <img
              src="/assets/ui/ornaments/divider_brass_filigree.png"
              alt=""
              aria-hidden="true"
              style={{ flex: 1, height: 6, objectFit: "contain", opacity: 0.65, minWidth: 36 }}
            />
            <span style={WIKI_JADE_PILL_STYLE}>
              <img src="/assets/ui/ornaments/seal_jade.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
              <span data-testid="wiki-section-count">{formatNum(sectionCount, 0)}</span>
            </span>
          </div>

          {displayedEntries.length === 0 ? (
            <div style={{ padding: "16px 8px", textAlign: "center", fontSize: 12, color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="wiki-empty-state">
              {isSearching
                ? trWiki(lang, "No codex entries match your search.", "Không tìm thấy mục phù hợp.", "未找到匹配的道典条目。")
                : trWiki(lang, "No entries in this category.", "Chưa có mục từ trong danh mục này.", "此分类下暂无条目。")}
            </div>
          ) : (
            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 7 }}>
              {displayedEntries.slice(0, visibleCount).map((entry) => {
                const entryTab = classifyWikiEntry(entry);
                const iconUrl = resolveWikiEntryIcon(entry, entryTab);
                return (
                  <button
                    key={entry.slug}
                    type="button"
                    data-testid={`wiki-entry-${entry.slug}`}
                    onClick={() => setSelectedSlug(entry.slug)}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 8,
                      padding: "6px 8px",
                      borderRadius: 4,
                      borderTop: "1px solid var(--ttd-sepia-line)",
                      borderLeft: "1px solid var(--ttd-sepia-line)",
                      borderRight: "1px solid var(--ttd-sepia-line)",
                      borderBottom: "2px solid var(--ttd-sepia-line)",
                      backgroundColor: "var(--ttd-parchment-light)",
                      color: "var(--ttd-ink-link)",
                      fontFamily: "var(--ttd-font-body)",
                      fontSize: 12,
                      fontWeight: 600,
                      textAlign: "left",
                      cursor: "pointer",
                      minWidth: 0,
                      boxShadow: "inset 0 1px 0 var(--ttd-parchment-card)",
                    }}
                  >
                    <span style={wikiIconSocketStyle(36)}>
                      <img src={iconUrl} alt="" width={32} height={32} style={{ objectFit: "contain", display: "block" }} />
                    </span>
                    <span
                      style={{
                        flex: 1,
                        minWidth: 0,
                        lineHeight: 1.25,
                        textDecoration: "underline",
                        textDecorationColor: "var(--ttd-parchment-border)",
                        textUnderlineOffset: 2,
                        overflow: "hidden",
                        textOverflow: "ellipsis",
                        display: "-webkit-box",
                        WebkitLineClamp: 2,
                        WebkitBoxOrient: "vertical",
                      }}
                    >
                      {entry.title}
                    </span>
                  </button>
                );
              })}
            </div>
          )}

          {displayedEntries.length > visibleCount && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={() => setVisibleCount((c) => c + PAGE_LIMIT)}
              style={{ alignSelf: "center", marginTop: 4 }}
            >
              {trWiki(
                lang,
                `Show more (${formatNum(displayedEntries.length - visibleCount, 0)} remaining)`,
                `Xem thêm (${formatNum(displayedEntries.length - visibleCount, 0)} mục)`,
                `显示更多（剩余 ${formatNum(displayedEntries.length - visibleCount, 0)} 条）`,
              )}
            </button>
          )}
        </section>
      )}

      {/* Footer */}
      <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)", paddingTop: 3, borderTop: "1px solid var(--ttd-parchment-border)", flexShrink: 0 }}>
        {trWiki(
          lang,
          "Wiki (F1): terms, traits, realms, elements, ties, artifacts, formations, guides, Dao nodes & sects",
          "Đạo Điển (F1): thuật ngữ, đặc tính, cảnh giới, ngũ hành, nhân duyên, pháp bảo, trận thuật, hiệu ứng, Đạo Đồ & tông môn",
          "道典 (F1)：术语、特质、境界、五行、羁绊、法宝、阵术、效果、道图节点与宗门",
        )}
      </div>
    </div>
  );
}

export default WikiPanel;
