/**
 * Auto-registered `news` panel backed by live `ViewReq::NewsFeed`.
 *
 * Fixes RC08-P1-43 (resets offset on search, avoids raw `p####` duplicate entity chips
 * when `text_markup` already embeds `[[id|Name]]`, shows honest filtered-page count),
 * RC08-P2-04 (`zh_CN`), and RC08-P3-09 (ARIA `tablist`/`tab` + removed redundant tooltip portal).
 */

import { useEffect, useMemo, useState } from "react";
import type { NewsRowDto, NewsView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  RichMarkupText,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  formatSeason,
  formatUserCommandError,
  humanizeSlug,
  resolveBannerArt,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";
import {
  PANEL_SECTION_STYLE,
  PANEL_TAB_ACTIVE_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import {
  NEWS_CATEGORIES,
  formatNewsEntityFallbackLabel,
  resolveNewsCategoryIcon,
  resolveSeasonIcon,
} from "./news_helpers.js";

export const route: WindowRouteMeta = {
  kind: "news",
  surface: "panel",
  hotkey: "n",
  titleKey: "ui.news.title",
};

type ExtendedNewsRowDto = NewsRowDto & {
  readonly entity_labels?: Readonly<Record<string, string>>;
};

function NewsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [category, setCategory] = useState<string>("all");
  const [searchFold, setSearchFold] = useState("");
  const [offset, setOffset] = useState(0);
  const PAGE_LIMIT = 250;

  const activeCat = NEWS_CATEGORIES.find((c) => c.id === category) ?? NEWS_CATEGORIES[0] ?? {
    id: "all",
    queryCategory: null,
    en: "All",
    vi: "Tất cả",
    zh: "全部",
    iconUrl: "/assets/icons/ui/win_news.png",
  };

  const query = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `news_feed:${activeCat.queryCategory ?? "all"}:${offset}`,
    {
      kind: "news_feed",
      category: activeCat.queryCategory,
      offset,
      limit: PAGE_LIMIT,
    },
  );

  const data = query.data;
  useEffect(() => {
    if (data !== null && offset > 0 && offset >= data.total) {
      const clamped = data.total <= 0 ? 0 : Math.floor((data.total - 1) / PAGE_LIMIT) * PAGE_LIMIT;
      setOffset(clamped);
    }
  }, [data, offset]);

  const isClientFiltered =
    searchFold.length > 0 || (activeCat.queryCategory === null && category !== "all");

  const filteredRows = useMemo(() => {
    if (data === null) return [] as readonly ExtendedNewsRowDto[];
    return (data.rows as readonly ExtendedNewsRowDto[]).filter((row) => {
      if (searchFold.length === 0) return true;
      const labelHay = row.entity_labels
        ? Object.values(row.entity_labels).join(" ")
        : "";
      return (
        fold(row.text_markup).includes(searchFold) ||
        fold(row.category).includes(searchFold) ||
        fold(labelHay).includes(searchFold) ||
        row.entity_ids.some((e) => fold(e).includes(searchFold))
      );
    });
  }, [data, searchFold]);

  const renderNewsRow = (row: ExtendedNewsRowDto, index: number) => {
    const prev = index > 0 ? (filteredRows[index - 1] ?? null) : null;
    const isNewSeasonGroup = prev === null || prev.year !== row.year || prev.season !== row.season;
    const catIcon = resolveNewsCategoryIcon(row.category);
    const seasonIcon = resolveSeasonIcon(row.season);
    const unlinkedEntities = row.entity_ids.filter(
      (eid) => !row.text_markup.includes(`[[${eid}|`) && !row.text_markup.includes(`[[${eid}]]`),
    );

    return (
      <article
        data-testid={`news-row-${row.id}`}
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 4,
          padding: "7px 9px",
          borderBottom: "1px solid var(--ttd-parchment-border)",
          backgroundColor: isNewSeasonGroup ? "var(--ttd-parchment-light)" : "transparent",
          fontSize: "var(--ttd-text-compact)",
          lineHeight: 1.45,
          color: "var(--ttd-ink-dark)",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
          <span
            style={{
              display: "inline-flex",
              alignItems: "center",
              gap: 4,
              color: "var(--ttd-ink-gilt)",
              fontWeight: 700,
              fontSize: "var(--ttd-text-xs)",
              fontVariantNumeric: "tabular-nums",
            }}
          >
            <img src={seasonIcon} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            Y{row.year} · {formatSeason(row.season, lang)}
          </span>
          <span style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
            <img src={catIcon} alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
            {humanizeSlug(row.category)}
          </span>
        </div>

        <div style={{ display: "flex", alignItems: "flex-start", gap: 8 }}>
          <span
            style={{
              width: 30,
              height: 30,
              borderRadius: "50%",
              flexShrink: 0,
              border: "1px solid var(--ttd-brass-line)",
              backgroundColor: "var(--ttd-lacquer-deep)",
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
              marginTop: 2,
            }}
          >
            <img src={catIcon} alt="" aria-hidden="true" width={20} height={20} style={{ objectFit: "contain" }} />
          </span>
          <div style={{ flex: 1, minWidth: 0 }}>
            <RichMarkupText markup={row.text_markup} />
            {unlinkedEntities.length > 0 && (
              <div style={{ display: "flex", flexWrap: "wrap", gap: 6, marginTop: 3, fontSize: "var(--ttd-text-xs)" }}>
                {unlinkedEntities.slice(0, 4).map((eid) => (
                  <EntityLink
                    key={`${row.id}-${eid}`}
                    entityKey={eid}
                    label={formatNewsEntityFallbackLabel(eid, row.entity_labels?.[eid], lang)}
                  />
                ))}
              </div>
            )}
          </div>
        </div>
      </article>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-news">
      <div
        style={{
          position: "relative",
          borderRadius: 4,
          overflow: "hidden",
          border: "1.5px solid var(--ttd-brass-line)",
          backgroundColor: "var(--ttd-lacquer-deep)",
          height: 66,
        }}
      >
        <img
          src={resolveBannerArt("observer_chronicle_header")}
          alt=""
          aria-hidden="true"
          style={{ width: "100%", height: "100%", objectFit: "cover", opacity: 0.72, display: "block" }}
        />
        <div
          style={{
            position: "absolute",
            inset: 0,
            display: "flex",
            alignItems: "center",
            gap: 10,
            padding: "0 12px",
            backgroundColor: "var(--ttd-backdrop)",
          }}
        >
          <img src="/assets/icons/ui/win_news.png" alt="" aria-hidden="true" width={28} height={28} style={{ objectFit: "contain" }} />
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
              {uiText(lang, "Imperial Gazette & Chronicle", "Thiên Hạ Nhật Báo", "天下邸报与纪事")}
            </div>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
              {uiText(lang, "Wars, breakthroughs, auctions, sects & eras", "Chiến sự, đột phá, đấu giá, tông môn và kỷ nguyên", "战事、突破、拍卖、宗门与纪元")}
            </div>
          </div>
          {data !== null && (
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }} data-testid="news-total">
              {isClientFiltered ? `${filteredRows.length} / ${data.rows.length}` : data.total}
            </span>
          )}
        </div>
      </div>

      <section style={PANEL_SECTION_STYLE}>
        <UncontrolledTextInput
          id="news-search-input"
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search chronicle", "Tìm kiếm tin tức", "搜索纪事")}
          placeholder={uiText(lang, "Search events, people, sects...", "Tìm sự kiện, nhân vật, tông môn...", "搜索事件、人物、宗门...")}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => {
            setSearchFold(folded);
            setOffset(0);
          }}
        />
        <div role="tablist" aria-label={uiText(lang, "News categories", "Danh mục tin", "邸报分类")} style={FILTER_ROW_STYLE}>
          {NEWS_CATEGORIES.map((cat) => (
            <button
              key={cat.id}
              type="button"
              role="tab"
              aria-selected={category === cat.id}
              style={category === cat.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid={`news-cat-${cat.id}`}
              onClick={() => {
                setCategory(cat.id);
                setOffset(0);
                playUiCue("tab_switch");
              }}
            >
              <img src={cat.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, cat.en, cat.vi, cat.zh)}
            </button>
          ))}
        </div>
        <span style={SUBTLE_LABEL_STYLE}>
          {isClientFiltered
            ? uiText(lang, `Filtered ${filteredRows.length} on this page (${data?.total ?? 0} total)`, `Lọc ${filteredRows.length} trên trang này (${data?.total ?? 0} tổng)`, `本页筛选 ${filteredRows.length} 条（共 ${data?.total ?? 0} 条）`)
            : `${uiText(lang, "Showing", "Hiển thị", "显示")} ${filteredRows.length} · ${uiText(lang, "click entity links to inspect", "nhấp liên kết để xem chi tiết", "点击词条查看详情")}`}
        </span>
      </section>

      {data !== null && (offset > 0 || offset + PAGE_LIMIT < data.total) && (
        <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={offset === 0}
            data-testid="btn-news-prev-page"
            onClick={() => setOffset((o) => Math.max(0, o - PAGE_LIMIT))}
          >
            {uiText(lang, "‹ Newer", "‹ Mới hơn", "‹ 较新")}
          </button>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
            {offset + 1}–{Math.min(offset + data.rows.length, data.total)} / {data.total}
          </span>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={offset + PAGE_LIMIT >= data.total}
            data-testid="btn-news-next-page"
            onClick={() => setOffset((o) => o + PAGE_LIMIT)}
          >
            {uiText(lang, "Older ›", "Cũ hơn ›", "较旧 ›")}
          </button>
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading world chronicle...", "Đang tải tin tức thế giới...", "正在载入天下纪事...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <div style={{ border: "1px solid var(--ttd-parchment-border)", borderRadius: 4, backgroundColor: "var(--ttd-parchment-card)", overflow: "hidden" }}>
          <VirtualList
            items={filteredRows}
            estimateSize={86}
            height={440}
            getItemKey={(row) => row.id}
            renderItem={(row, idx) => renderNewsRow(row, idx)}
            testId="news-virtual-list"
            ariaLabel={uiText(lang, "Chronicle news feed", "Dòng tin tức", "天下纪事列表")}
            emptyState={uiText(lang, "No events match this filter.", "Không có sự kiện phù hợp.", "暂无匹配事件。")}
          />
        </div>
      )}
    </div>
  );
}

export default NewsPanel;
