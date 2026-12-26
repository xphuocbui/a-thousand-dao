/**
 * Auto-registered `wiki` panel implementing v1 `07_wiki.png` warm parchment parity.
 *
 * Fixes RC08-P1-40 (exact slug lookup preserving `_`/`-` before space-normalized fallback,
 * capture `F1` modal/modifier guard, single `category: null, limit: 1` grand-total RPC
 * instead of 13 scans) and RC08-P3-09 (removed redundant `<WindowTooltipPortal />`).
 */

import { useEffect, useMemo, useState } from "react";
import type { WikiEntryDto, WikiView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { PANEL_CARD_STYLE, PANEL_TAB_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  closeActiveWindowPanel,
  fetchWindowView,
  formatNum,
  formatUserCommandError,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
} from "../../components/index.js";
import {
  WIKI_JADE_PILL_STYLE,
  WIKI_TABS,
  classifyWikiEntry,
  normalizeWikiSubject,
  resolveDeepLinkCategory,
  resolveWikiEntryIcon,
  trWiki,
  wikiIconSocketStyle,
  wikiSlugLeaf,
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
let lastGrandTotalWorldEpoch = -1;

const DEFAULT_WIKI_TAB = WIKI_TABS[0] ?? {
  id: "terms" as const,
  backendCategory: "glossary" as const,
  en: "Terms",
  vi: "Thuật ngữ",
  zh: "术语",
  icon: "/assets/icons/ui/win_wiki.png",
};

/** Builds a world-epoch-scoped grand-total cache key for Wiki (`RC8C-P3-03`, `IC-W14-M4-INT-05`). */
export function buildWikiGrandTotalCacheKey(worldResetEpoch: number, revision: number, lang: string): string {
  return `${worldResetEpoch}:${revision}:${lang}`;
}

function WikiPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  const rawSubject = useResolvedSubject("wiki", subject);
  const initialSubject = normalizeWikiSubject(rawSubject);
  const totalCacheKey = buildWikiGrandTotalCacheKey(worldResetEpoch, revision, lang);
  const [foldedQuery, setFoldedQuery] = useState("");
  const [activeTab, setActiveTab] = useState<WikiTabId>("terms");
  const [searchAllCategories, setSearchAllCategories] = useState(true);
  const [selectedSlug, setSelectedSlug] = useState<string | null>(null);
  const [dismissedSubject, setDismissedSubject] = useState<string>("");
  const [pageOffset, setPageOffset] = useState(0);
  const [grandTotal, setGrandTotal] = useState<number | null>(() => grandTotalCache.get(totalCacheKey) ?? null);

  useEffect(() => {
    if (lastGrandTotalWorldEpoch !== worldResetEpoch) {
      lastGrandTotalWorldEpoch = worldResetEpoch;
      grandTotalCache.clear();
      setGrandTotal(null);
    }
  }, [worldResetEpoch]);

  useEffect(() => {
    if (rawSubject.length > 0 && rawSubject !== dismissedSubject) {
      setSelectedSlug(null);
    }
  }, [dismissedSubject, rawSubject]);

  useEffect(() => {
    if (subject !== undefined && subject.trim().length > 0) {
      setDismissedSubject("");
      setSelectedSlug(null);
    }
  }, [subject]);

  // Pressing F1 closes Wiki when no modal/overlay is open; Ctrl+F focuses the Wiki search input.
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (
        ev.key === "F1" &&
        !ev.repeat &&
        !ev.ctrlKey &&
        !ev.metaKey &&
        !ev.altKey &&
        !ev.shiftKey &&
        !ev.isComposing &&
        ev.keyCode !== 229
      ) {
        const modalOpen =
          document.querySelector(
            '[role="dialog"], [role="alertdialog"], [data-testid="settings-modal"], [data-testid="overlay-event_modal"], [data-testid="overlay-perk_picker"], [data-testid="overlay-game_menu"], [data-testid="overlay-title_new_game"]',
          ) !== null;
        if (modalOpen) return;
        ev.preventDefault();
        ev.stopPropagation();
        closeActiveWindowPanel();
      } else if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const el = document.getElementById("wiki-search-input");
        if (el instanceof HTMLInputElement) {
          ev.preventDefault();
          el.focus();
          el.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown, { capture: true });
    return () => window.removeEventListener("keydown", onKeyDown, { capture: true });
  }, []);

  // Load exact grand total with ONE RPC call (`category: null, limit: 1`), scoped to session revision & locale.
  useEffect(() => {
    const cached = grandTotalCache.get(totalCacheKey);
    if (cached !== undefined) {
      setGrandTotal(cached);
      return undefined;
    }
    let cancelled = false;
    void fetchWindowView<WikiView & { readonly kind: "wiki_index" }>({
      kind: "wiki_index",
      query: null,
      category: null,
      offset: 0,
      limit: 1,
    })
      .then((res) => {
        if (cancelled) return;
        if (res.total > 0) {
          if (grandTotalCache.size > 32) grandTotalCache.clear();
          grandTotalCache.set(totalCacheKey, res.total);
          setGrandTotal(res.total);
        }
      })
      .catch(() => undefined);
    return () => {
      cancelled = true;
    };
  }, [totalCacheKey]);

  const activeSpec = WIKI_TABS.find((t) => t.id === activeTab) ?? DEFAULT_WIKI_TAB;
  const isSearching = foldedQuery.length > 0;
  const queryCategory: WikiBackendCategory | null =
    isSearching && searchAllCategories ? null : activeSpec.backendCategory;

  const query = useWindowQuery<WikiView & { readonly kind: "wiki_index" }>(
    `wiki_index:${queryCategory ?? "all"}:${foldedQuery}:${pageOffset}`,
    {
      kind: "wiki_index",
      query: isSearching ? foldedQuery : null,
      category: queryCategory,
      offset: pageOffset,
      limit: PAGE_LIMIT,
    },
  );

  const data = query.data;

  // Query exact slug/leaf first (preserving `_` and `-`), falling back to space-normalized text only if empty.
  const deepLinkCat = resolveDeepLinkCategory(initialSubject);
  const deepLinkLeaf = wikiSlugLeaf(initialSubject);
  const deepLinkFallbackText = deepLinkLeaf.replace(/[_-]+/g, " ").trim();
  const hasDeepLink = rawSubject.length > 0 && rawSubject !== dismissedSubject;
  const deepLinkExactQuery = useWindowQuery<WikiView & { readonly kind: "wiki_index" }>(
    `wiki_deep_exact:${deepLinkCat ?? "all"}:${initialSubject}`,
    {
      kind: "wiki_index",
      query: deepLinkLeaf.length > 0 ? deepLinkLeaf : initialSubject,
      category: deepLinkCat,
      offset: 0,
      limit: 200,
    },
    hasDeepLink,
  );
  const shouldFallbackDeepLink =
    hasDeepLink &&
    !deepLinkExactQuery.loading &&
    (deepLinkExactQuery.data?.entries.length ?? 0) === 0 &&
    deepLinkFallbackText.length > 0 &&
    deepLinkFallbackText !== deepLinkLeaf;
  const deepLinkFallbackQuery = useWindowQuery<WikiView & { readonly kind: "wiki_index" }>(
    `wiki_deep_fb:${deepLinkCat ?? "all"}:${deepLinkFallbackText}`,
    {
      kind: "wiki_index",
      query: deepLinkFallbackText,
      category: deepLinkCat,
      offset: 0,
      limit: 50,
    },
    shouldFallbackDeepLink,
  );

  const displayedEntries: readonly WikiEntryDto[] = useMemo(
    () => data?.entries ?? [],
    [data],
  );

  const selectedEntry: WikiEntryDto | null = useMemo(() => {
    const all = data?.entries ?? [];
    if (selectedSlug !== null) {
      return all.find((e) => e.slug === selectedSlug) ?? null;
    }
    if (hasDeepLink) {
      const fromMain = all.find(
        (e) => e.slug === initialSubject || e.slug.endsWith(`/${deepLinkLeaf}`),
      );
      if (fromMain !== undefined) return fromMain;
      const exactEntries = deepLinkExactQuery.data?.entries ?? [];
      const fromExact = exactEntries.find(
        (e) => e.slug === initialSubject || e.slug.endsWith(`/${deepLinkLeaf}`),
      );
      if (fromExact !== undefined) return fromExact;
      if (exactEntries.length > 0) return exactEntries[0] ?? null;
      const fbEntries = deepLinkFallbackQuery.data?.entries ?? [];
      const fromFb = fbEntries.find(
        (e) => e.slug === initialSubject || e.slug.endsWith(`/${deepLinkLeaf}`),
      );
      return fromFb ?? fbEntries[0] ?? null;
    }
    return null;
  }, [data, deepLinkExactQuery.data, deepLinkFallbackQuery.data, deepLinkLeaf, hasDeepLink, initialSubject, selectedSlug]);

  const pageEntries = displayedEntries;
  const headerTotal = grandTotal ?? (data?.total ?? 0);
  const sectionCount = data?.total ?? displayedEntries.length;
  const totalForPagination = data?.total ?? displayedEntries.length;
  const hasPrevPage = pageOffset > 0;
  const hasNextPage = pageOffset + PAGE_LIMIT < totalForPagination;

  const dismissSelection = (): void => {
    setSelectedSlug(null);
    if (rawSubject.length > 0) {
      setDismissedSubject(rawSubject);
    }
  };

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }}
      data-testid="window-wiki"
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          fontSize: "var(--ttd-text-compact)",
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
                setPageOffset(0);
              }}
              style={{
                ...PANEL_TAB_STYLE,
                border: active ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
                backgroundColor: active ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
                color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                padding: "3px 7px",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <img src={tab.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {trWiki(lang, tab.en, tab.vi, tab.zh)}
            </button>
          );
        })}
      </div>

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
            setPageOffset(0);
          }}
        />
        {isSearching && (
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${searchAllCategories ? "ttd-btn-active" : ""}`}
            onClick={() => {
              setSearchAllCategories((v) => !v);
              setPageOffset(0);
            }}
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
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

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
                fontSize: "var(--ttd-text-small)",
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
            <div style={{ padding: "16px 8px", textAlign: "center", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="wiki-empty-state">
              {isSearching
                ? trWiki(lang, "No codex entries match your search.", "Không tìm thấy mục phù hợp.", "未找到匹配的道典条目。")
                : trWiki(lang, "No entries in this category.", "Chưa có mục từ trong danh mục này.", "此分类下暂无条目。")}
            </div>
          ) : (
            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 7 }}>
              {pageEntries.map((entry) => {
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
                      fontSize: "var(--ttd-text-compact)",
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

          {(hasPrevPage || hasNextPage) && (
            <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 8, marginTop: 4 }}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={!hasPrevPage}
                data-testid="btn-wiki-prev-page"
                onClick={() => setPageOffset((o) => Math.max(0, o - PAGE_LIMIT))}
              >
                {trWiki(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}
              </button>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                {formatNum(pageOffset + 1, 0)}–{formatNum(Math.min(pageOffset + pageEntries.length, totalForPagination), 0)} / {formatNum(totalForPagination, 0)}
              </span>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={!hasNextPage}
                data-testid="btn-wiki-next-page"
                onClick={() => setPageOffset((o) => o + PAGE_LIMIT)}
              >
                {trWiki(lang, "Next ›", "Tiếp ›", "下一页 ›")}
              </button>
            </div>
          )}
        </section>
      )}

      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", paddingTop: 3, borderTop: "1px solid var(--ttd-parchment-border)", flexShrink: 0 }}>
        {trWiki(
          lang,
          "Wiki (F1): terms, traits, realms, elements, ties, artifacts, arts, formations, effects, guides, Dao nodes, Dao ways & sects",
          "Đạo Điển (F1): thuật ngữ, đặc tính, cảnh giới, ngũ hành, nhân duyên, pháp bảo, pháp thuật, trận thuật, hiệu ứng, hướng dẫn, Đạo Đồ, Đạo Lộ & tông môn",
          "道典 (F1)：术语、特质、境界、五行、羁绊、法宝、法术、阵术、效果、指南、道图节点、道途与宗门",
        )}
      </div>
    </div>
  );
}

export default WikiPanel;
