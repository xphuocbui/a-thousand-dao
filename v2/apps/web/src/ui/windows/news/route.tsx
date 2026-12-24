/**
 * Auto-registered `news` panel backed by live `ViewReq::NewsFeed`.
 *
 * Renders Tier-2 localized chronicle entries with category filters and safe
 * clickable `[[key|shown]]` links via `parseMarkup` + `EntityLink` (zero
 * `dangerouslySetInnerHTML`).
 */

import { useState } from "react";
import type { NewsRowDto, NewsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  RichMarkupText,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  WindowTooltipPortal,
  formatSeason,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "news",
  surface: "panel",
  hotkey: "n",
  titleKey: "ui.news.title",
};

const CATEGORIES = [
  { id: "all", en: "All", vi: "Tất cả" },
  { id: "world", en: "World", vi: "Thế giới" },
  { id: "war", en: "War", vi: "Chiến sự" },
  { id: "breakthrough", en: "Breakthrough", vi: "Đột phá" },
  { id: "auction", en: "Auction", vi: "Đấu giá" },
] as const;

function NewsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [category, setCategory] = useState<string>("all");

  const query = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `news_feed:${category}`,
    {
      kind: "news_feed",
      category: category === "all" ? null : category,
      offset: 0,
      limit: 200,
    },
  );

  const data = query.data;

  const renderNewsRow = (row: NewsRowDto) => (
    <article
      data-testid={`news-row-${row.id}`}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 4,
        padding: "7px 9px",
        borderBottom: "1px solid var(--ttd-tile-edge)",
        fontSize: "var(--ttd-text-compact)",
        lineHeight: 1.45,
      }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <span style={{ color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
          Y{row.year} · {formatSeason(row.season, lang)}
        </span>
        <span style={PILL_BADGE_STYLE}>{humanizeSlug(row.category)}</span>
      </div>
      <div style={{ color: "var(--ttd-bone)" }}>
        <RichMarkupText markup={row.text_markup} />
      </div>
      {row.entity_ids.length > 0 && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
          {row.entity_ids.slice(0, 4).map((eid) => (
            <EntityLink key={`${row.id}-${eid}`} entityKey={eid} label={eid} />
          ))}
        </div>
      )}
    </article>
  );

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-news">
      <WindowTooltipPortal />

      <section style={SECTION_STYLE}>
        <div style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "World Chronicle", "Biên Niên Sử")}</span>
          {data !== null && (
            <span style={SUBTLE_LABEL_STYLE} data-testid="news-total">
              {data.total}
            </span>
          )}
        </div>
        <div style={FILTER_ROW_STYLE}>
          {CATEGORIES.map((cat) => (
            <button
              key={cat.id}
              type="button"
              className={`ttd-btn ttd-btn-compact ${category === cat.id ? "ttd-btn-active" : ""}`}
              data-testid={`news-cat-${cat.id}`}
              onClick={() => setCategory(cat.id)}
            >
              {uiText(lang, cat.en, cat.vi)}
            </button>
          ))}
        </div>
      </section>

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading world chronicle...", "Đang tải tin tức thế giới...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <VirtualList
          items={data.rows}
          estimateSize={72}
          height={450}
          getItemKey={(row) => row.id}
          renderItem={(row) => renderNewsRow(row)}
          testId="news-virtual-list"
          ariaLabel={uiText(lang, "Chronicle news feed", "Dòng tin tức")}
          emptyState={uiText(lang, "No events match this filter.", "Không có sự kiện phù hợp.")}
        />
      )}
    </div>
  );
}

export default NewsPanel;
