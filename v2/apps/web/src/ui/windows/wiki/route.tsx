/**
 * Auto-registered `wiki` panel implementing 1:1 v1 Godot `20_wiki.png` parity (`V14`, `W21-11`).
 *
 * - Static `worldResetEpoch:lang` count cache (no per-turn 14-RPC invalidation) + shimmer skeletons
 * - `data-wiki-ready="true"` readiness marker once entries + counts paint
 * - All 13 categories reachable from `WikiChapterTabs` (`More ▾`) and `WikiSidebar`
 * - `Artifacts` & `Traits` sub-category filter chips
 * - Intra-wiki card/tab/index navigation pushed through `WindowHost` Back/Forward history
 * - Safe plain-text tooltip previews via `useTooltipTrigger` / `createTooltipTriggerProps`
 */

import { useEffect, useMemo, useState } from "react";
import type { WikiEntryDto, WikiView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ERROR_NOTICE_STYLE,
  closeActiveWindowPanel,
  formatNum,
  formatUserCommandError,
  navigateToWindow,
  useResolvedSection,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
} from "../../components/index.js";
import {
  ARTIFACT_SUB_FILTERS,
  TRAIT_SUB_FILTERS,
  WIKI_TABS,
  classifyArtifactSubFilter,
  classifyTraitSubFilter,
  classifyWikiEntry,
  isWikiTabId,
  normalizeWikiSubject,
  resolveDeepLinkCategory,
  resolveWikiEntryIcon,
  sortTermsByV1Priority,
  trWiki,
  wikiIconSocketStyle,
  wikiSlugLeaf,
  type ArtifactSubFilterId,
  type TraitSubFilterId,
  type WikiBackendCategory,
  type WikiTabId,
} from "./wiki_helpers.js";
import { WikiChapterTabs } from "./WikiChapterTabs.js";
import { WikiSidebar } from "./WikiSidebar.js";
import {
  WikiEntryDetail,
  WikiUnknownEntryDetail,
  buildSafeTooltipPreview,
} from "./WikiEntryDetail.js";
import { useWikiCounts } from "./use_wiki_counts.js";
import "./wiki.css";

export const route: WindowRouteMeta = {
  kind: "wiki",
  surface: "panel",
  hotkey: "F1",
  titleKey: "ui.wiki.title",
};

const STANDARD_LIMIT = 200;
const PAGED_LIMIT = 40;
const PAGED_CATEGORIES: ReadonlySet<WikiBackendCategory> = new Set(["dao_node", "item"]);
const SKELETON_COUNT = 12;

const DEFAULT_WIKI_TAB = WIKI_TABS[0] ?? {
  id: "terms" as const,
  backendCategory: "glossary" as const,
  en: "Terms",
  vi: "Thuật ngữ",
  zh: "术语",
  icon: "/assets/icons/ui/win_wiki.png",
};

const WIKI_INDEX_SUBJECTS: ReadonlySet<string> = new Set(["getting_started", "index"]);

/** CSS selector for modal overlays that block Wiki's `F1` close shortcut (excludes non-modal drawers like `GodModeDrawer`). */
export const WIKI_MODAL_BLOCKER_SELECTOR =
  '[role="dialog"]:not([aria-modal="false"]), [role="alertdialog"], [data-testid="settings-modal"], [data-testid="overlay-event_modal"], [data-testid="overlay-perk_picker"], [data-testid="overlay-game_menu"], [data-testid="overlay-title_new_game"]';

/** Returns true when a blocking modal overlay sits above Wiki so `F1` does not dismiss behind it. */
export function hasBlockingWikiOverlay(): boolean {
  if (typeof document === "undefined") return false;
  return document.querySelector(WIKI_MODAL_BLOCKER_SELECTOR) !== null;
}

/** Returns true when a Wiki route subject targets the index landing grid rather than an entry slug. */
export function isWikiIndexSubject(subject: string): boolean {
  return WIKI_INDEX_SUBJECTS.has(subject.trim().toLowerCase());
}

/**
 * Builds a world-epoch + locale cache key for static Wiki totals and per-category counts.
 * Intentionally omits turn `revision` so static `GameData` counts do not refetch every turn (`W21-11-03`).
 */
export function buildWikiGrandTotalCacheKey(worldResetEpoch: number, lang: string): string {
  return `${worldResetEpoch}:${lang}`;
}

/** Formats short parenthetical suffixes (`<= 12` chars) inside a `white-space: nowrap` span so long EN/VI titles wrap cleanly in `<= 2` lines (`W21-11-10`, `LP-03` P2). */
function renderWikiCardTitle(title: string) {
  const match = /^(.*?)(\s*\([^()]{1,12}\))$/.exec(title);
  if (match === null || match[1] === undefined || match[2] === undefined || match[1].trim().length === 0) {
    return title;
  }
  return (
    <>
      <span>{match[1]}</span>
      <span className="ttd-wiki-paren">{match[2]}</span>
    </>
  );
}

function WikiPanel({ subject, section }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  const rawSubject = useResolvedSubject("wiki", subject);
  const rawSection = useResolvedSection("wiki", section);
  const initialSubject = normalizeWikiSubject(rawSubject);
  const totalCacheKey = buildWikiGrandTotalCacheKey(worldResetEpoch, lang);
  const [foldedQuery, setFoldedQuery] = useState("");
  const [activeTab, setActiveTab] = useState<WikiTabId>(() => (isWikiTabId(rawSection) ? rawSection : "terms"));
  const [searchAllCategories, setSearchAllCategories] = useState(false);
  const [artifactSubFilter, setArtifactSubFilter] = useState<ArtifactSubFilterId>("all");
  const [traitSubFilter, setTraitSubFilter] = useState<TraitSubFilterId>("all");
  const [pageOffset, setPageOffset] = useState(0);

  const { counts, grandTotal, loading: countsLoading } = useWikiCounts(totalCacheKey, worldResetEpoch);

  // Sync local tab & pagination cleanly with WindowHost Back/Forward `section` changes (`W21-11-07`).
  useEffect(() => {
    if (isWikiTabId(rawSection)) {
      setActiveTab((prev) => {
        if (prev !== rawSection) {
          setPageOffset(0);
          setArtifactSubFilter("all");
          setTraitSubFilter("all");
        }
        return rawSection;
      });
    }
  }, [rawSection]);

  // Pressing F1 closes Wiki when no modal/overlay is open; Ctrl+F focuses #wiki-search-input.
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
        if (hasBlockingWikiOverlay()) return;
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

  const activeSpec = WIKI_TABS.find((t) => t.id === activeTab) ?? DEFAULT_WIKI_TAB;
  const isSearching = foldedQuery.length > 0;
  const queryCategory: WikiBackendCategory | null =
    isSearching && searchAllCategories ? null : activeSpec.backendCategory;
  const usesPagination = queryCategory === null || PAGED_CATEGORIES.has(queryCategory);
  const requestLimit = usesPagination ? PAGED_LIMIT : STANDARD_LIMIT;

  const query = useWindowQuery<WikiView & { readonly kind: "wiki_index" }>(
    `wiki_index:${queryCategory ?? "all"}:${foldedQuery}:${pageOffset}:${requestLimit}`,
    {
      kind: "wiki_index",
      query: isSearching ? foldedQuery : null,
      category: queryCategory,
      offset: pageOffset,
      limit: requestLimit,
    },
  );

  const data = query.data;

  const deepLinkCat = resolveDeepLinkCategory(initialSubject);
  const deepLinkLeaf = wikiSlugLeaf(initialSubject);
  const deepLinkFallbackText = deepLinkLeaf.replace(/[_-]+/g, " ").trim();
  const hasDeepLink = rawSubject.length > 0 && !isWikiIndexSubject(rawSubject);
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

  const displayedEntries: readonly WikiEntryDto[] = useMemo(() => {
    const raw = data?.entries ?? [];
    let list = !isSearching && activeTab === "terms" ? sortTermsByV1Priority(raw) : raw;
    if (!isSearching && activeTab === "artifacts" && artifactSubFilter !== "all") {
      list = list.filter((e) => classifyArtifactSubFilter(e) === artifactSubFilter);
    } else if (!isSearching && activeTab === "traits" && traitSubFilter !== "all") {
      list = list.filter((e) => classifyTraitSubFilter(e) === traitSubFilter);
    }
    return list;
  }, [activeTab, artifactSubFilter, data, isSearching, traitSubFilter]);

  const selectedEntry: WikiEntryDto | null = useMemo(() => {
    if (!hasDeepLink) return null;
    const all = data?.entries ?? [];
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
  }, [data?.entries, deepLinkExactQuery.data, deepLinkFallbackQuery.data, deepLinkLeaf, hasDeepLink, initialSubject]);

  const unknownDeepLink =
    hasDeepLink &&
    selectedEntry === null &&
    !deepLinkExactQuery.loading &&
    !deepLinkFallbackQuery.loading &&
    !query.loading;

  const isTotalPending = grandTotal === null && (countsLoading || query.loading);
  const headerTotal = grandTotal ?? (data?.total ?? 0);
  const headerTotalLabel = isTotalPending ? "…" : formatNum(headerTotal, 0);
  const sectionCount = data?.total ?? displayedEntries.length;
  const pillLabel = isSearching
    ? query.loading && data === null
      ? "…"
      : formatNum(sectionCount, 0)
    : headerTotalLabel;
  const hasPrevPage = pageOffset > 0;
  const hasNextPage = usesPagination && pageOffset + requestLimit < sectionCount;
  const wikiReady = data !== null && !query.loading && (!countsLoading || grandTotal !== null);

  const navigateIndex = (tabId: WikiTabId): void => {
    navigateToWindow("wiki", "", tabId);
  };

  const handleSelectTab = (tabId: WikiTabId): void => {
    setActiveTab(tabId);
    setSearchAllCategories(false);
    setPageOffset(0);
    setArtifactSubFilter("all");
    setTraitSubFilter("all");
    navigateIndex(tabId);
  };

  const handleSelectCard = (entry: WikiEntryDto): void => {
    navigateToWindow("wiki", entry.slug, activeTab);
  };

  const handleBackToIndex = (): void => {
    navigateIndex(activeTab);
  };

  return (
    <div
      className="ttd-wiki-root"
      data-testid="window-wiki"
      data-wiki-ready={wikiReady ? "true" : "false"}
    >
      <div className="ttd-wiki-header-block">
        <div className="ttd-wiki-meta-row">
          <span style={{ fontWeight: 600 }}>
            {trWiki(
              lang,
              `Wiki · Entries (${headerTotalLabel})`,
              `Đạo Điển · Mục từ (${headerTotalLabel})`,
              `道典 · 条目 (${headerTotalLabel})`,
            )}
          </span>
          <span className="ttd-wiki-jade-pill">
            <img src="/assets/ui/ornaments/seal_jade.png" alt="" aria-hidden="true" width={13} height={13} decoding="sync" style={{ objectFit: "contain" }} />
            <span data-testid="wiki-total" data-total={isTotalPending ? "" : headerTotal}>
              {pillLabel}
            </span>
          </span>
        </div>

        <WikiChapterTabs
          activeTab={activeTab}
          searchAllCategories={isSearching && searchAllCategories}
          counts={counts}
          onSelectTab={handleSelectTab}
          lang={lang}
        />

        <div className="ttd-wiki-search-row">
          <UncontrolledTextInput
            id="wiki-search-input"
            className="ttd-wiki-search-input"
            type="search"
            ariaLabel={trWiki(lang, "Search the wiki", "Tìm kiếm đạo điển", "搜索道典")}
            placeholder={trWiki(lang, "Search the wiki... (Ctrl+F)", "Tìm kiếm đạo điển... (Ctrl+F)", "搜索道典... (Ctrl+F)")}
            debounceMs={30}
            onDebouncedChange={(_raw, folded) => {
              setFoldedQuery(folded);
              if (folded.length > 0) setSearchAllCategories(true);
              if (hasDeepLink) navigateIndex(activeTab);
              setPageOffset(0);
            }}
          />
          {isSearching && (
            <>
              <span className="ttd-wiki-match-count" aria-live="polite" data-testid="wiki-match-count">
                {trWiki(
                  lang,
                  `${formatNum(sectionCount, 0)} matches`,
                  `${formatNum(sectionCount, 0)} kết quả`,
                  `${formatNum(sectionCount, 0)} 条匹配`,
                )}
              </span>
              <button
                type="button"
                className="ttd-wiki-tab"
                data-active={searchAllCategories ? "true" : "false"}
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
            </>
          )}
        </div>
      </div>

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      <div className="ttd-wiki-split" data-testid="wiki-split-layout">
        <WikiSidebar
          activeTab={activeTab}
          searchAllCategories={isSearching && searchAllCategories}
          counts={counts}
          loading={countsLoading}
          onSelectTab={handleSelectTab}
          lang={lang}
        />

        <div className="ttd-wiki-main-ground">
          {selectedEntry !== null && (
            <WikiEntryDetail
              entry={selectedEntry}
              tabId={classifyWikiEntry(selectedEntry)}
              onBack={handleBackToIndex}
              lang={lang}
            />
          )}

          {unknownDeepLink && (
            <WikiUnknownEntryDetail
              subject={rawSubject}
              onBack={handleBackToIndex}
              lang={lang}
            />
          )}

          {query.loading && data === null && selectedEntry === null && !unknownDeepLink && (
            <section className="ttd-wiki-inset" data-testid="wiki-loading-skeletons" aria-busy="true">
              <div className="ttd-wiki-section-hdr">
                <img src={activeSpec.icon} alt="" aria-hidden="true" width={20} height={20} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
                <span className="ttd-wiki-section-title">
                  {trWiki(lang, activeSpec.en.toUpperCase(), activeSpec.vi.toUpperCase(), activeSpec.zh)}
                </span>
                <span aria-hidden="true" className="ttd-wiki-filigree" />
                <span className="ttd-wiki-jade-pill">…</span>
              </div>
              <div className="ttd-wiki-tile-grid">
                {Array.from({ length: SKELETON_COUNT }, (_, idx) => (
                  <div key={`sk-${idx}`} className="ttd-wiki-skeleton" aria-hidden="true">
                    <div className="ttd-wiki-skeleton-icon" />
                    <div className="ttd-wiki-skeleton-lines">
                      <div className="ttd-wiki-skeleton-bar" style={{ width: "78%" }} />
                      <div className="ttd-wiki-skeleton-bar" style={{ width: "50%" }} />
                    </div>
                  </div>
                ))}
              </div>
            </section>
          )}

          {data !== null && selectedEntry === null && !unknownDeepLink && (
            <section className="ttd-wiki-inset" data-testid="wiki-virtual-list">
              <div className="ttd-wiki-section-hdr">
                <img src={activeSpec.icon} alt="" aria-hidden="true" width={20} height={20} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
                <span className="ttd-wiki-section-title">
                  {isSearching && searchAllCategories
                    ? trWiki(lang, "SEARCH RESULTS", "KẾT QUẢ TÌM KIẾM", "搜索结果")
                    : trWiki(lang, activeSpec.en.toUpperCase(), activeSpec.vi.toUpperCase(), activeSpec.zh)}
                </span>
                <span aria-hidden="true" className="ttd-wiki-filigree" />
                <span className="ttd-wiki-jade-pill">
                  <img src="/assets/ui/ornaments/seal_jade.png" alt="" aria-hidden="true" width={12} height={12} decoding="sync" style={{ objectFit: "contain" }} />
                  <span data-testid="wiki-section-count">{formatNum(sectionCount, 0)}</span>
                </span>
              </div>

              {!isSearching && activeTab === "artifacts" && (
                <div className="ttd-wiki-subfilter-row" data-testid="wiki-subfilter-chips">
                  {ARTIFACT_SUB_FILTERS.map((opt) => (
                    <button
                      key={opt.id}
                      type="button"
                      className="ttd-wiki-subfilter-chip"
                      aria-pressed={artifactSubFilter === opt.id}
                      data-testid={`wiki-subfilter-${opt.id}`}
                      onClick={() => setArtifactSubFilter(opt.id)}
                    >
                      {trWiki(lang, opt.en, opt.vi, opt.zh)}
                    </button>
                  ))}
                </div>
              )}

              {!isSearching && activeTab === "traits" && (
                <div className="ttd-wiki-subfilter-row" data-testid="wiki-subfilter-chips">
                  {TRAIT_SUB_FILTERS.map((opt) => (
                    <button
                      key={opt.id}
                      type="button"
                      className="ttd-wiki-subfilter-chip"
                      aria-pressed={traitSubFilter === opt.id}
                      data-testid={`wiki-subfilter-${opt.id}`}
                      onClick={() => setTraitSubFilter(opt.id)}
                    >
                      {trWiki(lang, opt.en, opt.vi, opt.zh)}
                    </button>
                  ))}
                </div>
              )}

              {displayedEntries.length === 0 ? (
                <div style={{ padding: "18px 8px", textAlign: "center", fontSize: "var(--ttd-text-small)", color: "var(--ttd-wiki-gilt)", fontStyle: "italic" }} data-testid="wiki-empty-state">
                  {isSearching
                    ? trWiki(lang, "No codex entries match your search.", "Không tìm thấy mục phù hợp.", "未找到匹配的道典条目。")
                    : trWiki(lang, "No entries in this category.", "Chưa có mục từ trong danh mục này.", "此分类下暂无条目。")}
                </div>
              ) : (
                <div data-testid="wiki-entry-pill-grid" className="ttd-wiki-tile-grid">
                  {displayedEntries.map((entry) => {
                    const entryTab = classifyWikiEntry(entry);
                    const iconUrl = resolveWikiEntryIcon(entry, entryTab);
                    const catSpec = WIKI_TABS.find((t) => t.id === entryTab) ?? activeSpec;
                    const tipProps = createTooltipTriggerProps<HTMLButtonElement>({
                      entityKey: entry.slug,
                      placement: "right",
                      inlineFallback: buildInlineTooltip(
                        entry.slug,
                        entry.title,
                        buildSafeTooltipPreview(entry.body_markup, 180),
                        trWiki(lang, catSpec.en, catSpec.vi, catSpec.zh),
                        entry.slug,
                      ),
                    });
                    return (
                      <button
                        key={entry.slug}
                        type="button"
                        data-testid={`wiki-entry-${entry.slug}`}
                        className="ttd-wiki-tile"
                        onClick={() => handleSelectCard(entry)}
                        {...tipProps}
                      >
                        <span style={wikiIconSocketStyle(44)}>
                          <img src={iconUrl} alt="" aria-hidden="true" width={38} height={38} decoding="sync" style={{ width: 38, height: 38, objectFit: "contain", display: "block" }} />
                        </span>
                        <span className="ttd-wiki-tile-title">
                          {renderWikiCardTitle(entry.title)}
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
                    className="ttd-wiki-tab"
                    disabled={!hasPrevPage}
                    data-testid="btn-wiki-prev-page"
                    onClick={() => setPageOffset((o) => Math.max(0, o - requestLimit))}
                  >
                    {trWiki(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}
                  </button>
                  <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-wiki-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {formatNum(pageOffset + 1, 0)}–{formatNum(Math.min(pageOffset + displayedEntries.length, sectionCount), 0)} / {formatNum(sectionCount, 0)}
                  </span>
                  <button
                    type="button"
                    className="ttd-wiki-tab"
                    disabled={!hasNextPage}
                    data-testid="btn-wiki-next-page"
                    onClick={() => setPageOffset((o) => o + requestLimit)}
                  >
                    {trWiki(lang, "Next ›", "Tiếp ›", "下一页 ›")}
                  </button>
                </div>
              )}
            </section>
          )}
        </div>
      </div>

      <WindowHostFooter>
        <span className="ttd-wiki-footer-text">
          {trWiki(
            lang,
            "Wiki (F1): terms, traits, realms, elements, ties, artifacts, arts, formations, effects, guides, Dao nodes, Dao ways & sects",
            "Đạo Điển (F1): thuật ngữ, đặc tính, cảnh giới, ngũ hành, nhân duyên, pháp bảo, pháp thuật, trận thuật, hiệu ứng, hướng dẫn, Đạo Đồ, Đạo Lộ & tông môn",
            "道典 (F1)：术语、特质、境界、五行、羁绊、法宝、法术、阵术、效果、指南、道图节点、道途与宗门",
          )}
        </span>
      </WindowHostFooter>
    </div>
  );
}

export default WikiPanel;
