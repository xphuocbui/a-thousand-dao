/**
 * Auto-registered `news` panel implementing V16 + `W21-12-02` polish:
 * - Caps `All` page-1 Chronicles preview to the latest 3 items with `"View all N Chronicles ›"`
 *   so `WORLD NEWS` always sits immediately above the fold.
 * - Caches lightweight `limit: 1` counts for all 6 category tabs.
 * - Expands search fetch to `limit: 100` with an honest scope badge when filtering.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { NewsRowDto, NewsView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter, useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE, NOTICE_STYLE, formatSeason, formatUserCommandError,
  uiText, useWindowLocale, useWindowQuery, warmImageUrls,
} from "../../components/index.js";
import { PRIMARY_NEWS_TABS, resolveSeasonIcon } from "./news_helpers.js";
import { NewsRowCard, type ExtendedNewsRowDto } from "./NewsRowCard.js";

if (typeof document !== "undefined") {
  void import("./news.css");
}

export const route: WindowRouteMeta = {
  kind: "news",
  surface: "panel",
  hotkey: "n",
  titleKey: "ui.news.title",
};

const PAGE_LIMIT = 20;
const SEARCH_FETCH_LIMIT = 100;
export const CHRONICLES_PREVIEW_LIMIT = 3;

interface SeasonGroup {
  readonly key: string;
  readonly year: number;
  readonly season: number;
  readonly rows: readonly ExtendedNewsRowDto[];
}

/** Defensively skips blank chronicle rows with empty `text_markup` (`IC-W17-M3-06`, `RC17-8C-07`). */
export function filterDisplayableNewsRows<T extends Pick<NewsRowDto, "text_markup">>(
  rows: readonly T[],
): T[] {
  return rows.filter((row) => row.text_markup.trim().length > 0);
}

function filterBySearch(rows: readonly ExtendedNewsRowDto[], searchFold: string): ExtendedNewsRowDto[] {
  const displayable = filterDisplayableNewsRows(rows);
  if (searchFold.length === 0) return displayable;
  return displayable.filter((row) => {
    const labelHay = row.entity_labels ? Object.values(row.entity_labels).join(" ") : "";
    return (
      fold(row.text_markup).includes(searchFold) ||
      fold(row.category).includes(searchFold) ||
      fold(labelHay).includes(searchFold) ||
      row.entity_ids.some((e) => fold(e).includes(searchFold))
    );
  });
}

function groupRowsBySeason(rows: readonly ExtendedNewsRowDto[]): SeasonGroup[] {
  const groups: { key: string; year: number; season: number; rows: ExtendedNewsRowDto[] }[] = [];
  for (const row of rows) {
    const key = `${row.year}:${row.season}`;
    const last = groups[groups.length - 1];
    if (last !== undefined && last.key === key) last.rows.push(row);
    else groups.push({ key, year: row.year, season: row.season, rows: [row] });
  }
  return groups;
}

function NewsSectionHeader({
  icon, title, count, actionSlot,
}: {
  readonly icon: string;
  readonly title: string;
  readonly count: number;
  readonly actionSlot?: React.ReactNode;
}) {
  return (
    <h3 className="ttd-news-section-hdr">
      <img src={icon} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
      <span className="ttd-news-section-title">{title}</span>
      <span className="ttd-news-filigree" aria-hidden="true" />
      {actionSlot}
      <span className="ttd-news-count-pill">{count}</span>
    </h3>
  );
}

function NewsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [category, setCategory] = useState<string>("all");
  const [searchFold, setSearchFold] = useState("");
  const [offset, setOffset] = useState(0);
  const [lastAllTotal, setLastAllTotal] = useState<number | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  useWindowDynamicTitle(uiText(lang, "News & Chronicles", "Tin Tức & Biên Niên", "天下邸报与编年"));

  useEffect(() => {
    void warmImageUrls([
      ...PRIMARY_NEWS_TABS.map((t) => t.iconUrl),
      "/assets/ui/ornaments/seal_jade.png",
      "/assets/icons/hud/season_spring.png",
      "/assets/icons/hud/season_summer.png",
      "/assets/icons/hud/season_autumn.png",
      "/assets/icons/hud/season_winter.png",
    ]);
  }, []);

  const activeTab = PRIMARY_NEWS_TABS.find((t) => t.id === category) ?? PRIMARY_NEWS_TABS[0]!;
  const isSearching = searchFold.length > 0;
  const effectiveLimit = isSearching ? SEARCH_FETCH_LIMIT : PAGE_LIMIT;
  const effectiveOffset = isSearching ? 0 : offset;

  const query = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `news_feed:${activeTab.queryCategory ?? "all"}:${effectiveOffset}:${effectiveLimit}`,
    { kind: "news_feed", category: activeTab.queryCategory, offset: effectiveOffset, limit: effectiveLimit },
  );
  const chroniclesQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `news_feed:chronicles:0:${isSearching ? SEARCH_FETCH_LIMIT : PAGE_LIMIT}`,
    { kind: "news_feed", category: "chronicles", offset: 0, limit: isSearching ? SEARCH_FETCH_LIMIT : PAGE_LIMIT },
  );
  const worldCountQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    "news_count:eras",
    { kind: "news_feed", category: "eras", offset: 0, limit: 1 },
  );
  const sectsCountQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    "news_count:sects",
    { kind: "news_feed", category: "sects", offset: 0, limit: 1 },
  );
  const castCountQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    "news_count:cast",
    { kind: "news_feed", category: "cast", offset: 0, limit: 1 },
  );
  const personalCountQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    "news_count:personal",
    { kind: "news_feed", category: "personal", offset: 0, limit: 1 },
  );

  const data = query.data;
  const chronData = chroniclesQuery.data;

  useEffect(() => {
    if (category === "all" && data !== null) setLastAllTotal(data.total);
  }, [category, data]);

  useEffect(() => {
    if (!isSearching && data !== null && offset > 0 && offset >= data.total) {
      setOffset(data.total <= 0 ? 0 : Math.floor((data.total - 1) / PAGE_LIMIT) * PAGE_LIMIT);
    }
  }, [data, isSearching, offset]);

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

  const filteredRows = useMemo(
    () => (data === null ? [] : filterBySearch(data.rows as readonly ExtendedNewsRowDto[], searchFold)),
    [data, searchFold],
  );
  const filteredChronicles = useMemo(
    () => (chronData === null ? [] : filterBySearch(chronData.rows as readonly ExtendedNewsRowDto[], searchFold)),
    [chronData, searchFold],
  );

  const worldTotal = lastAllTotal ?? (category === "all" && data !== null ? data.total : data?.total ?? 0);
  const chronTotal = chronData?.total ?? 0;
  const activeTotal = data?.total ?? 0;
  const totalPages = Math.max(1, Math.ceil(activeTotal / PAGE_LIMIT));
  const currentPage = Math.min(totalPages, Math.floor(offset / PAGE_LIMIT) + 1);
  const showDualSections = category === "all" && offset === 0;
  const previewChronicles = isSearching ? filteredChronicles : filteredChronicles.slice(0, CHRONICLES_PREVIEW_LIMIT);
  const tabCounts: Readonly<Record<string, number | undefined>> = {
    all: worldTotal,
    world: category === "world" && data !== null ? data.total : worldCountQuery.data?.total,
    sects: category === "sects" && data !== null ? data.total : sectsCountQuery.data?.total,
    cast: category === "cast" && data !== null ? data.total : castCountQuery.data?.total,
    personal: category === "personal" && data !== null ? data.total : personalCountQuery.data?.total,
    chronicles: chronTotal,
  };

  const renderGroupedCards = (rows: readonly ExtendedNewsRowDto[], isChronicle: boolean) =>
    groupRowsBySeason(rows).map((group) => (
      <div key={`${isChronicle ? "ch" : "wn"}-${group.key}`} style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        <div className="ttd-news-season-div">
          <img src={resolveSeasonIcon(group.season)} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
          <span className="ttd-news-season-label">
            {uiText(lang, `YEAR ${group.year}`, `NĂM ${group.year}`, `第${group.year}年`)} · {formatSeason(group.season, lang).toUpperCase()}
          </span>
          {group.rows.length > 1 && <span className="ttd-news-season-count">{group.rows.length}</span>}
          <span className="ttd-news-filigree" aria-hidden="true" />
        </div>
        {group.rows.map((row) => (
          <NewsRowCard key={`${isChronicle ? "ch" : "wn"}-${row.id}`} row={row} lang={lang} isChronicle={isChronicle} />
        ))}
      </div>
    ));

  return (
    <div className="ttd-news-shell" data-testid="window-news">
      <div className="ttd-news-sticky">
        <div className="ttd-news-summary">
          <img src="/assets/icons/ui/win_news.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
          <span>{uiText(lang, "World News", "Tin Thế Giới", "天下要闻")}: <strong data-testid="news-total">{worldTotal}</strong></span>
          <span className="ttd-news-sep" aria-hidden="true">·</span>
          <span>{uiText(lang, "Chronicles uncovered this life", "Biên niên đã mở kiếp này", "本世已揭晓编年")}: <strong>{chronTotal}</strong></span>
        </div>

        <div role="tablist" aria-label={uiText(lang, "News categories", "Danh mục tin", "邸报分类")} className="ttd-news-tabs">
          {PRIMARY_NEWS_TABS.map((tab) => {
            const label = uiText(lang, tab.en, tab.vi, tab.zh);
            const countVal = tabCounts[tab.id];
            const suffix = countVal !== undefined ? ` (${countVal})` : "";
            return (
              <button
                key={tab.id}
                type="button"
                role="tab"
                aria-selected={category === tab.id}
                className={`ttd-v1-tab${category === tab.id ? " ttd-v1-tab-active" : ""}`}
                data-testid={`news-cat-${tab.id}`}
                onClick={() => { setCategory(tab.id); setOffset(0); playUiCue("tab_switch"); }}
              >
                <img src={tab.iconUrl} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {label}{suffix}
              </button>
            );
          })}
        </div>

        <div className="ttd-news-search-row">
          <UncontrolledTextInput
            id="news-search-input"
            inputRef={searchInputRef}
            className="ttd-news-search-input"
            type="search"
            ariaLabel={uiText(lang, "Search news or chronicles", "Tìm tin tức hoặc biên niên", "搜索邸报或编年")}
            placeholder={uiText(lang, "Search news or chronicles…  (Ctrl+F)", "Tìm tin tức hoặc biên niên…  (Ctrl+F)", "搜索新闻或编年…  (Ctrl+F)")}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => { setSearchFold(folded); setOffset(0); }}
          />
          {isSearching && (
            <span className="ttd-news-match-count" style={{ fontSize: "var(--ttd-text-xs)" }} data-testid="news-search-scope">
              {uiText(
                lang,
                `${filteredRows.length} match(es) in latest ${Math.min(activeTotal, SEARCH_FETCH_LIMIT)}`,
                `${filteredRows.length} kết quả trong ${Math.min(activeTotal, SEARCH_FETCH_LIMIT)} tin gần nhất`,
                `最近 ${Math.min(activeTotal, SEARCH_FETCH_LIMIT)} 条中匹配 ${filteredRows.length} 条`,
              )}
            </span>
          )}
        </div>
      </div>

      <div className="ttd-news-scroll" data-testid="news-virtual-list" aria-label={uiText(lang, "Chronicle news feed", "Dòng tin tức", "天下纪事列表")}>
        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>{uiText(lang, "Loading world chronicle...", "Đang tải tin tức thế giới...", "正在载入天下纪事...")}</div>
        )}
        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
          </div>
        )}

        {showDualSections && (
          <section className="ttd-v1-inset ttd-news-section" data-testid="news-section-chronicles">
            <NewsSectionHeader
              icon="/assets/ui/ornaments/seal_jade.png"
              title={uiText(lang, `Uncovered Chronicles (${chronTotal})`, `Biên Niên Đã Mở (${chronTotal})`, `已揭晓编年 (${chronTotal})`)}
              count={chronTotal}
              actionSlot={
                chronTotal > previewChronicles.length ? (
                  <button
                    type="button"
                    className="ttd-wood-btn ttd-news-view-all-btn"
                    data-testid="btn-news-view-all-chronicles"
                    onClick={() => { setCategory("chronicles"); setOffset(0); playUiCue("tab_switch"); }}
                  >
                    {uiText(lang, `View all ${chronTotal} Chronicles ›`, `Xem tất cả ${chronTotal} Biên Niên ›`, `查看全部 ${chronTotal} 条编年 ›`)}
                  </button>
                ) : null
              }
            />
            {previewChronicles.length === 0 ? (
              <div className="ttd-news-empty">{uiText(lang, "No chronicles uncovered yet this life.", "Kiếp này chưa khám phá biên niên nào.", "本世尚未揭晓任何隐秘编年。")}</div>
            ) : renderGroupedCards(previewChronicles, true)}
          </section>
        )}

        {data !== null && (
          <section className="ttd-v1-inset ttd-news-section" data-testid="news-section-feed">
            <NewsSectionHeader
              icon={category === "chronicles" ? "/assets/ui/ornaments/seal_jade.png" : "/assets/icons/ui/win_news.png"}
              title={
                category === "all"
                  ? uiText(lang, `World News (${activeTotal})`, `Tin Thế Giới (${activeTotal})`, `天下要闻 (${activeTotal})`)
                  : `${uiText(lang, activeTab.en, activeTab.vi, activeTab.zh)} (${activeTotal})`
              }
              count={activeTotal}
            />
            {filteredRows.length === 0 ? (
              <div className="ttd-news-empty">{uiText(lang, "No events match this filter.", "Không có sự kiện phù hợp.", "暂无匹配事件。")}</div>
            ) : renderGroupedCards(filteredRows, category === "chronicles")}
          </section>
        )}
      </div>

      <WindowHostFooter>
        <div className="ttd-news-footer">
          <div className="ttd-news-pager">
            <button type="button" className="ttd-wood-btn" disabled={isSearching || offset === 0} data-testid="btn-news-prev-page" onClick={() => setOffset((o) => Math.max(0, o - PAGE_LIMIT))}>
              {uiText(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}
            </button>
            <span style={{ fontSize: "var(--ttd-text-xs)" }}>
              {isSearching
                ? uiText(lang, `Search scope: latest ${Math.min(activeTotal, SEARCH_FETCH_LIMIT)} of ${activeTotal}`, `Phạm vi tìm: ${Math.min(activeTotal, SEARCH_FETCH_LIMIT)} / ${activeTotal}`, `搜索范围：最近 ${Math.min(activeTotal, SEARCH_FETCH_LIMIT)} / ${activeTotal}`)
                : uiText(lang, `Page ${currentPage} / ${totalPages} (${activeTotal})`, `Trang ${currentPage} / ${totalPages} (${activeTotal})`, `第 ${currentPage} / ${totalPages} 页 (${activeTotal})`)}
            </span>
            <button type="button" className="ttd-wood-btn" disabled={isSearching || offset + PAGE_LIMIT >= activeTotal} data-testid="btn-news-next-page" onClick={() => setOffset((o) => o + PAGE_LIMIT)}>
              {uiText(lang, "Next ›", "Tiếp ›", "下一页 ›")}
            </button>
          </div>
          <span className="ttd-news-legend">
            {uiText(
              lang,
              "World News (N) · Shows acquaintance news, major continental events, and uncovered chronicles",
              "Tin Thế Giới (N) · Hiển thị tin người quen, đại sự thiên hạ và biên niên đã mở",
              "天下邸报 (N) · 展示相识近况、大陆大事与已揭晓编年",
            )}
          </span>
        </div>
      </WindowHostFooter>
    </div>
  );
}

export default NewsPanel;
