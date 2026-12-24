/**
 * Auto-registered `news` panel backed by live `ViewReq::NewsFeed`.
 *
 * Song-Ming Imperial Gazette / World Chronicle with painted banner header,
 * category medallion filter tabs, search input, year/season grouping icons,
 * and safe clickable `[[key|shown]]` links via `RichMarkupText` + `EntityLink`.
 */

import { useMemo, useState } from "react";
import type { NewsRowDto, NewsView } from "@ttd/bridge-types";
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
  WindowTooltipPortal,
  formatSeason,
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
  matchesNewsSubCategory,
  resolveNewsCategoryIcon,
  resolveSeasonIcon,
} from "./news_helpers.js";

export const route: WindowRouteMeta = {
  kind: "news",
  surface: "panel",
  hotkey: "n",
  titleKey: "ui.news.title",
};

function NewsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [category, setCategory] = useState<string>("all");
  const [searchFold, setSearchFold] = useState("");

  const activeCat = NEWS_CATEGORIES.find((c) => c.id === category) ?? NEWS_CATEGORIES[0]!;

  const query = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `news_feed:${activeCat.queryCategory ?? "all"}`,
    {
      kind: "news_feed",
      category: activeCat.queryCategory,
      offset: 0,
      limit: 250,
    },
  );

  const data = query.data;

  const filteredRows = useMemo(() => {
    if (data === null) return [];
    return data.rows.filter((row) => {
      if (!matchesNewsSubCategory(row.category, category)) return false;
      if (searchFold.length === 0) return true;
      return (
        row.text_markup.toLowerCase().includes(searchFold) ||
        row.category.toLowerCase().includes(searchFold) ||
        row.entity_ids.some((e) => e.toLowerCase().includes(searchFold))
      );
    });
  }, [category, data, searchFold]);

  const renderNewsRow = (row: NewsRowDto, index: number) => {
    const prev = index > 0 ? (filteredRows[index - 1] ?? null) : null;
    const isNewSeasonGroup = prev === null || prev.year !== row.year || prev.season !== row.season;
    const catIcon = resolveNewsCategoryIcon(row.category);
    const seasonIcon = resolveSeasonIcon(row.season);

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
            {row.entity_ids.length > 0 && (
              <div style={{ display: "flex", flexWrap: "wrap", gap: 6, marginTop: 3, fontSize: "var(--ttd-text-xs)" }}>
                {row.entity_ids.slice(0, 4).map((eid) => (
                  <EntityLink key={`${row.id}-${eid}`} entityKey={eid} label={eid} />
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
      <WindowTooltipPortal />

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
              {uiText(lang, "Imperial Gazette & Chronicle", "Thiên Hạ Nhật Báo")}
            </div>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
              {uiText(lang, "Wars, breakthroughs, auctions, sects & eras", "Chiến sự, đột phá, đấu giá, tông môn và kỷ nguyên")}
            </div>
          </div>
          {data !== null && (
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }} data-testid="news-total">
              {data.total}
            </span>
          )}
        </div>
      </div>

      <section style={PANEL_SECTION_STYLE}>
        <UncontrolledTextInput
          id="news-search-input"
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search chronicle", "Tìm kiếm tin tức")}
          placeholder={uiText(lang, "Search events, people, sects...", "Tìm sự kiện, nhân vật, tông môn...")}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => setSearchFold(folded)}
        />
        <div style={FILTER_ROW_STYLE}>
          {NEWS_CATEGORIES.map((cat) => (
            <button
              key={cat.id}
              type="button"
              style={category === cat.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid={`news-cat-${cat.id}`}
              onClick={() => {
                setCategory(cat.id);
                playUiCue("tab_switch");
              }}
            >
              <img src={cat.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, cat.en, cat.vi)}
            </button>
          ))}
        </div>
        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(lang, "Showing", "Hiển thị")} {filteredRows.length} · {uiText(lang, "click entity links to inspect", "nhấp liên kết để xem chi tiết")}
        </span>
      </section>

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading world chronicle...", "Đang tải tin tức thế giới...")}</div>
      )}

      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <div style={{ border: "1px solid var(--ttd-parchment-border)", borderRadius: 4, backgroundColor: "var(--ttd-parchment-card)", overflow: "hidden" }}>
          <VirtualList
            items={filteredRows}
            estimateSize={86}
            height={440}
            getItemKey={(row) => row.id}
            renderItem={(row, idx) => renderNewsRow(row, idx)}
            testId="news-virtual-list"
            ariaLabel={uiText(lang, "Chronicle news feed", "Dòng tin tức")}
            emptyState={uiText(lang, "No events match this filter.", "Không có sự kiện phù hợp.")}
          />
        </div>
      )}
    </div>
  );
}

export default NewsPanel;
