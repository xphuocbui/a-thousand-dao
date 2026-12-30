/**
 * Auto-registered `news` panel implementing V16 + `W21-12-02` + Lane 5 `#16`:
 * - Keeps `CHRONICLES_PREVIEW_LIMIT = 3` on `All` page-1 with `"View all N Chronicles ›"`.
 * - Adds sandbox-only `[Divine]` filter tab, `[Last Digest]` recall panel, observer-mode subtitle,
 *   real `unread_ids` → `isUnread` `NEW` pills, broader v1 `world` category classifier, and
 *   expanded 500-row search window.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { NewsRowDto, NewsView, ObserverDashboardView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { markNewsUnreadRead } from "../../hud/advisor_news_sync.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter, useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  NOTICE_STYLE, formatSeason, uiText, useWindowLocale, useWindowQuery, warmImageUrls,
} from "../../components/index.js";
import { PRIMARY_NEWS_TABS, orderNewsTabsForMode, resolveNewsUnreadSet, resolveSeasonIcon, type ExtendedNewsRowDto } from "./news_helpers.js";
import { NewsRowCard } from "./NewsRowCard.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

if (typeof document !== "undefined") {
  void import("./news.css");
}

export const route: WindowRouteMeta = { kind: "news", surface: "panel", hotkey: "n", titleKey: "ui.news.title" };

const PAGE_LIMIT = 20;
const SEARCH_FETCH_LIMIT = 500;
export const CHRONICLES_PREVIEW_LIMIT = 3;

type ExtendedNewsView = NewsView & { readonly unread_ids?: readonly string[] | null };

interface SeasonGroup {
  readonly key: string;
  readonly year: number;
  readonly season: number;
  readonly rows: readonly ExtendedNewsRowDto[];
}

export function filterDisplayableNewsRows<T extends Pick<NewsRowDto, "text_markup">>(rows: readonly T[]): T[] {
  return rows.filter((row) => row.text_markup.trim().length > 0);
}

function filterBySearch(rows: readonly ExtendedNewsRowDto[], searchFold: string): ExtendedNewsRowDto[] {
  const displayable = filterDisplayableNewsRows(rows);
  if (searchFold.length === 0) return displayable;
  return displayable.filter((row) => {
    const labelHay = row.entity_labels ? Object.values(row.entity_labels).join(" ") : "";
    return (
      fold(row.text_markup).includes(searchFold) ||
      fold(row.headline ?? row.title ?? "").includes(searchFold) ||
      fold(row.category).includes(searchFold) ||
      fold(labelHay).includes(searchFold) ||
      row.entity_ids.some((e) => fold(e).includes(searchFold))
    );
  });
}

function mergeNewsRowMeta(
  row: ExtendedNewsRowDto,
  metaMap: NewsView["row_meta"],
): ExtendedNewsRowDto {
  const meta = metaMap?.[row.id];
  if (!meta) return row;
  return {
    ...row,
    ...(row.headline ? {} : meta.headline ? { headline: meta.headline } : {}),
    ...(row.tier ? {} : meta.tier ? { tier: meta.tier } : {}),
    ...(row.status ? {} : meta.status ? { status: meta.status } : {}),
    ...(row.consequence ? {} : meta.consequence ? { consequence: meta.consequence } : {}),
    ...(row.portrait_path ? {} : meta.portrait_path ? { portrait_path: meta.portrait_path } : {}),
  };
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

function NewsSectionHeader({ icon, title, count, actionSlot }: { readonly icon: string; readonly title: string; readonly count: number; readonly actionSlot?: React.ReactNode }) {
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
  const { observerModeActive } = useSimSession();
  const [category, setCategory] = useState<string>(() => (observerModeActive ? "world" : "all"));
  const [majorOnly, setMajorOnly] = useState(false);
  const [watchedOnly, setWatchedOnly] = useState(false);
  const [searchFold, setSearchFold] = useState("");
  const [offset, setOffset] = useState(0);
  const [showDigest, setShowDigest] = useState(false);
  const [seenIds, setSeenIds] = useState<ReadonlySet<string>>(() => new Set());
  const baselineCapturedRef = useRef(false);
  const userPickedTabRef = useRef(false);
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  useWindowDynamicTitle(uiText(lang, "News & Chronicles", "Tin Tức & Biên Niên", "天下邸报与编年"));

  useEffect(() => {
    void warmImageUrls([...PRIMARY_NEWS_TABS.map((t) => t.iconUrl), "/assets/ui/ornaments/seal_jade.png", "/assets/icons/hud/season_spring.png", "/assets/icons/hud/season_summer.png", "/assets/icons/hud/season_autumn.png", "/assets/icons/hud/season_winter.png"]);
  }, []);

  const observerQuery = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>("news_observer_mode", { kind: "observer_dashboard" });
  const observerMode = observerQuery.data?.observer_mode ?? observerModeActive;
  const sandboxEnabled = Boolean(observerQuery.data?.sandbox_enabled);

  // Observer mode defaults to World News first (leftmost active tab, `T-084`).
  useEffect(() => {
    if (observerMode && !userPickedTabRef.current) {
      setCategory("world");
      setOffset(0);
    }
  }, [observerMode]);

  const visibleTabs = useMemo(
    () => orderNewsTabsForMode(PRIMARY_NEWS_TABS, observerMode, sandboxEnabled),
    [observerMode, sandboxEnabled],
  );
  const activeTab = visibleTabs.find((t) => t.id === category) ?? visibleTabs[0]!;
  const isSearching = searchFold.length > 0;
  const showDualSections = category === "all" && offset === 0 && !majorOnly && !watchedOnly;

  // Single authoritative News RPC with server-side category_counts, world, major_only, watched_only & query (`T-084`).
  const query = useWindowQuery<ExtendedNewsView & { readonly kind: "news_feed" }>(
    `news_feed:${activeTab.queryCategory ?? "all"}:${offset}:${PAGE_LIMIT}:${searchFold}:${majorOnly ? "1" : "0"}:${watchedOnly ? "1" : "0"}`,
    {
      kind: "news_feed",
      category: activeTab.queryCategory,
      offset,
      limit: PAGE_LIMIT,
      query: isSearching ? searchFold : null,
      major_only: majorOnly ? true : null,
      watched_only: watchedOnly ? true : null,
    },
  );
  const chroniclesQuery = useWindowQuery<ExtendedNewsView & { readonly kind: "news_feed" }>(
    `news_feed:chronicles:0:${CHRONICLES_PREVIEW_LIMIT}:${searchFold}`,
    {
      kind: "news_feed",
      category: "chronicles",
      offset: 0,
      limit: isSearching ? Math.min(SEARCH_FETCH_LIMIT, 50) : CHRONICLES_PREVIEW_LIMIT,
      query: isSearching ? searchFold : null,
    },
    showDualSections,
  );

  const data = query.data;
  const chronData = chroniclesQuery.data;

  // Synchronize advisor & topbar News unread badges whenever NewsPanel is opened or receives live data (`RC-W5B6-03`).
  useEffect(() => {
    markNewsUnreadRead();
  }, []);

  useEffect(() => {
    if (data !== null) markNewsUnreadRead();
  }, [data]);

  // Capture initial seen IDs so subsequent live arrivals display `NEW` pill (`MAJOR #16`).
  useEffect(() => {
    if (data === null || baselineCapturedRef.current) return;
    baselineCapturedRef.current = true;
    setSeenIds(new Set(data.rows.map((r) => r.id)));
  }, [data]);

  const unreadSet = useMemo(
    () => resolveNewsUnreadSet(data?.unread_ids, seenIds, baselineCapturedRef.current, data?.rows ?? []),
    [data, seenIds],
  );

  useEffect(() => {
    if (data !== null && offset > 0 && offset >= data.total) {
      setOffset(data.total <= 0 ? 0 : Math.floor((data.total - 1) / PAGE_LIMIT) * PAGE_LIMIT);
    }
  }, [data, offset]);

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

  const filteredRows = useMemo(() => {
    if (data === null) return [];
    const hydrated = (data.rows as readonly ExtendedNewsRowDto[]).map((r) => mergeNewsRowMeta(r, data.row_meta));
    return filterBySearch(hydrated, searchFold);
  }, [data, searchFold]);

  const filteredChronicles = useMemo(() => (chronData === null ? [] : filterBySearch((chronData.rows as readonly ExtendedNewsRowDto[]).map((r) => mergeNewsRowMeta(r, chronData.row_meta)), searchFold)), [chronData, searchFold]);
  const digestRows = useMemo(() => {
    const src = filteredRows.slice(0, 6);
    if (src.length === 0) return [];
    const topSeason = `${src[0]!.year}:${src[0]!.season}`;
    return src.filter((r) => `${r.year}:${r.season}` === topSeason);
  }, [filteredRows]);

  const serverCounts = data?.category_counts ?? null;
  const worldTotal = serverCounts?.all ?? (category === "all" && data !== null ? data.total : data?.total ?? 0);
  const chronTotal = serverCounts?.chronicles ?? chronData?.total ?? 0;
  const majorCount = serverCounts?.major;
  const watchedCount = serverCounts?.watched;
  const activeTotal = data?.total ?? 0;
  const totalPages = Math.max(1, Math.ceil(activeTotal / PAGE_LIMIT));
  const currentPage = Math.min(totalPages, Math.floor(offset / PAGE_LIMIT) + 1);
  const previewChronicles = isSearching ? filteredChronicles : filteredChronicles.slice(0, CHRONICLES_PREVIEW_LIMIT);
  const tabCounts: Readonly<Record<string, number | undefined>> = {
    all: serverCounts?.all ?? worldTotal,
    world: serverCounts?.world ?? (category === "world" ? data?.total : undefined),
    sects: serverCounts?.sects ?? (category === "sects" ? data?.total : undefined),
    cast: serverCounts?.cast ?? (category === "cast" ? data?.total : undefined),
    personal: serverCounts?.personal ?? (category === "personal" ? data?.total : undefined),
    chronicles: chronTotal,
    divine: serverCounts?.divine ?? (category === "divine" ? data?.total : undefined),
  };

  const renderGroupedCards = (rows: readonly ExtendedNewsRowDto[], isChronicle: boolean) =>
    groupRowsBySeason(rows).map((group) => (
      <div key={`${isChronicle ? "ch" : "wn"}-${group.key}`} style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        <div className="ttd-news-season-div">
          <img src={resolveSeasonIcon(group.season)} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
          <span className="ttd-news-season-label">{uiText(lang, `YEAR ${group.year}`, `NĂM ${group.year}`, `第${group.year}年`)} · {formatSeason(group.season, lang).toUpperCase()}</span>
          {group.rows.length > 1 && <span className="ttd-news-season-count">{group.rows.length}</span>}
          <span className="ttd-news-filigree" aria-hidden="true" />
        </div>
        {group.rows.map((row) => <NewsRowCard key={`${isChronicle ? "ch" : "wn"}-${row.id}`} row={row} lang={lang} isChronicle={isChronicle} isUnread={unreadSet.has(row.id)} />)}
      </div>
    ));

  return (
    <div className="ttd-news-shell" data-testid="window-news">
      <div className="ttd-news-sticky">
        <div className="ttd-news-summary" style={{ justifyContent: "space-between" }}>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <img src="/assets/icons/ui/win_news.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
            <span>{uiText(lang, "World News", "Tin Thế Giới", "天下要闻")}: <strong data-testid="news-total">{worldTotal}</strong></span>
            <span className="ttd-news-sep" aria-hidden="true">·</span>
            <span>{uiText(lang, "Chronicles uncovered", "Biên niên đã mở", "已揭晓编年")}: <strong>{chronTotal}</strong></span>
            {observerMode && (
              <span data-testid="news-observer-subtitle" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontStyle: "italic" }}>
                · {uiText(lang, "Observer Omniscient Feed", "Góc Nhìn Thiên Đạo", "天道观世")}
              </span>
            )}
          </div>
          <button
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-news-last-digest"
            onClick={() => setShowDigest((v) => !v)}
            style={{ height: 24, padding: "0 8px", fontSize: "var(--ttd-text-xs)" }}
          >
            {uiText(lang, "Last Digest", "Điểm Tin Mới", "最新摘要")}
          </button>
        </div>

        <div role="tablist" aria-label={uiText(lang, "News categories", "Danh mục tin", "邸报分类")} className="ttd-news-tabs" data-observer-order={observerMode ? "world-first" : "default"}>
          {visibleTabs.map((tab) => {
            const label = uiText(lang, tab.en, tab.vi, tab.zh);
            const countVal = tabCounts[tab.id];
            return (
              <button
                key={tab.id} type="button" role="tab" aria-selected={category === tab.id}
                className={`ttd-v1-tab${category === tab.id ? " ttd-v1-tab-active" : ""}`}
                data-testid={`news-cat-${tab.id}`}
                onClick={() => { userPickedTabRef.current = true; setCategory(tab.id); setOffset(0); playUiCue("tab_switch"); }}
              >
                <img src={tab.iconUrl} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                {label}{countVal !== undefined ? ` (${countVal})` : ""}
              </button>
            );
          })}
        </div>

        <div className="ttd-news-search-row">
          <UncontrolledTextInput
            id="news-search-input" inputRef={searchInputRef} className="ttd-news-search-input" type="search"
            ariaLabel={uiText(lang, "Search news or chronicles", "Tìm tin tức hoặc biên niên", "搜索邸报或编年")}
            placeholder={uiText(lang, "Search news or chronicles…  (Ctrl+F)", "Tìm tin tức hoặc biên niên…  (Ctrl+F)", "搜索新闻或编年…  (Ctrl+F)")}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => { setSearchFold(folded); setOffset(0); }}
          />
          <button
            type="button"
            className={`ttd-v1-tab${majorOnly ? " ttd-v1-tab-active" : ""}`}
            style={{ minHeight: 28, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
            aria-pressed={majorOnly}
            data-testid="news-filter-major"
            onClick={() => { setMajorOnly((v) => !v); setOffset(0); playUiCue("tab_switch"); }}
          >
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={13} height={13} decoding="sync" />
            {uiText(lang, "Major", "Trọng đại", "重大")}{majorCount !== undefined ? ` (${majorCount})` : ""}
          </button>
          <button
            type="button"
            className={`ttd-v1-tab${watchedOnly ? " ttd-v1-tab-active" : ""}`}
            style={{ minHeight: 28, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
            aria-pressed={watchedOnly}
            data-testid="news-filter-watched"
            onClick={() => { setWatchedOnly((v) => !v); setOffset(0); playUiCue("tab_switch"); }}
          >
            <img src="/assets/icons/ui/badge_watch_star.png" alt="" aria-hidden="true" width={13} height={13} decoding="sync" />
            {uiText(lang, "Watched", "Đang dõi", "已关注")}{watchedCount !== undefined ? ` (${watchedCount})` : ""}
          </button>
          {isSearching && (
            <span className="ttd-news-match-count" style={{ fontSize: "var(--ttd-text-xs)" }} data-testid="news-search-scope">
              {uiText(lang, `${activeTotal} match(es)`, `${activeTotal} kết quả`, `匹配 ${activeTotal} 条`)}
            </span>
          )}
        </div>
      </div>

      <div className="ttd-news-scroll" data-testid="news-virtual-list" aria-label={uiText(lang, "Chronicle news feed", "Dòng tin tức", "天下纪事列表")}>
        {showDigest && (
          <section className="ttd-v1-inset ttd-news-section" data-testid="news-last-digest-panel">
            <NewsSectionHeader icon="/assets/icons/ui/medallion_world_happenings.png" title={uiText(lang, "Last Season Digest", "Tóm Tắt Mùa Vừa Qua", "上季要闻摘要")} count={digestRows.length} />
            {digestRows.length === 0 ? <div className="ttd-news-empty">{uiText(lang, "No recent digest entries.", "Chưa có điểm tin gần đây.", "暂无近期摘要。")}</div> : renderGroupedCards(digestRows, false)}
          </section>
        )}

        {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading world chronicle...", "Đang tải tin tức thế giới...", "正在载入天下纪事...")}</div>}
        <QueryErrorNotice query={query} lang={lang} />

        {showDualSections && !observerMode && (
          <section className="ttd-v1-inset ttd-news-section" data-testid="news-section-chronicles">
            <NewsSectionHeader
              icon="/assets/ui/ornaments/seal_jade.png"
              title={uiText(lang, `Uncovered Chronicles (${chronTotal})`, `Biên Niên Đã Mở (${chronTotal})`, `已揭晓编年 (${chronTotal})`)}
              count={chronTotal}
              actionSlot={chronTotal > previewChronicles.length ? (
                <button type="button" className="ttd-wood-btn ttd-news-view-all-btn" data-testid="btn-news-view-all-chronicles" onClick={() => { userPickedTabRef.current = true; setCategory("chronicles"); setOffset(0); playUiCue("tab_switch"); }}>
                  {uiText(lang, `View all ${chronTotal} Chronicles ›`, `Xem tất cả ${chronTotal} Biên Niên ›`, `查看全部 ${chronTotal} 条编年 ›`)}
                </button>
              ) : null}
            />
            {previewChronicles.length === 0 ? <div className="ttd-news-empty">{uiText(lang, "No chronicles uncovered yet this life.", "Kiếp này chưa khám phá biên niên nào.", "本世尚未揭晓任何隐秘编年。")}</div> : renderGroupedCards(previewChronicles, true)}
          </section>
        )}

        {data !== null && (
          <section className="ttd-v1-inset ttd-news-section" data-testid="news-section-feed">
            <NewsSectionHeader
              icon={category === "chronicles" ? "/assets/ui/ornaments/seal_jade.png" : "/assets/icons/ui/win_news.png"}
              title={category === "all" ? uiText(lang, `World News (${activeTotal})`, `Tin Thế Giới (${activeTotal})`, `天下要闻 (${activeTotal})`) : `${uiText(lang, activeTab.en, activeTab.vi, activeTab.zh)} (${activeTotal})`}
              count={activeTotal}
            />
            {filteredRows.length === 0 ? <div className="ttd-news-empty">{uiText(lang, "No events match this filter.", "Không có sự kiện phù hợp.", "暂无匹配事件。")}</div> : renderGroupedCards(filteredRows, category === "chronicles")}
          </section>
        )}

        {showDualSections && observerMode && (
          <section className="ttd-v1-inset ttd-news-section" data-testid="news-section-chronicles">
            <NewsSectionHeader
              icon="/assets/ui/ornaments/seal_jade.png"
              title={uiText(lang, `Uncovered Chronicles (${chronTotal})`, `Biên Niên Đã Mở (${chronTotal})`, `已揭晓编年 (${chronTotal})`)}
              count={chronTotal}
              actionSlot={chronTotal > previewChronicles.length ? (
                <button type="button" className="ttd-wood-btn ttd-news-view-all-btn" data-testid="btn-news-view-all-chronicles" onClick={() => { userPickedTabRef.current = true; setCategory("chronicles"); setOffset(0); playUiCue("tab_switch"); }}>
                  {uiText(lang, `View all ${chronTotal} Chronicles ›`, `Xem tất cả ${chronTotal} Biên Niên ›`, `查看全部 ${chronTotal} 条编年 ›`)}
                </button>
              ) : null}
            />
            {previewChronicles.length === 0 ? <div className="ttd-news-empty">{uiText(lang, "No chronicles uncovered yet this life.", "Kiếp này chưa khám phá biên niên nào.", "本世尚未揭晓任何隐秘编年。")}</div> : renderGroupedCards(previewChronicles, true)}
          </section>
        )}
      </div>

      <WindowHostFooter>
        <div className="ttd-news-footer">
          <div className="ttd-news-pager">
            <button type="button" className="ttd-wood-btn" disabled={offset === 0} data-testid="btn-news-prev-page" onClick={() => setOffset((o) => Math.max(0, o - PAGE_LIMIT))}>{uiText(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}</button>
            <span style={{ fontSize: "var(--ttd-text-xs)" }}>
              {uiText(lang, `Page ${currentPage} / ${totalPages} (${activeTotal})`, `Trang ${currentPage} / ${totalPages} (${activeTotal})`, `第 ${currentPage} / ${totalPages} 页 (${activeTotal})`)}
            </span>
            <button type="button" className="ttd-wood-btn" disabled={offset + PAGE_LIMIT >= activeTotal} data-testid="btn-news-next-page" onClick={() => setOffset((o) => o + PAGE_LIMIT)}>{uiText(lang, "Next ›", "Tiếp ›", "下一页 ›")}</button>
          </div>
          <span className="ttd-news-legend">{uiText(lang, "World News (N) · Acquaintance news, major continental events, and uncovered chronicles", "Tin Thế Giới (N) · Tin người quen, đại sự thiên hạ và biên niên đã mở", "天下邸报 (N) · 相识近况、大陆大事与已揭晓编年")}</span>
        </div>
      </WindowHostFooter>
    </div>
  );
}

export default NewsPanel;
