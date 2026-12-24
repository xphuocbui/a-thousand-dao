/**
 * Auto-registered `wiki` panel backed by live `ViewReq::WikiIndex`.
 *
 * Provides Unikey/EVKey-safe `<UncontrolledTextInput>` search across live
 * glossary, realms, traits, combat arts, and combat effects, supports `F1`
 * toggle-close (triggering `ShellWindowHosts`'s `resume_from_wiki`), and
 * integrates cleanly with `TooltipChain` depth-5 overflow handoffs.
 */

import { useEffect, useState } from "react";
import type { WikiEntryDto, WikiView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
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
  closeActiveWindowPanel,
  humanizeSlug,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "wiki",
  surface: "panel",
  hotkey: "F1",
  titleKey: "ui.wiki.title",
};

const CATEGORIES = [
  { id: "all", en: "All", vi: "Tất cả" },
  { id: "glossary", en: "Glossary", vi: "Thuật ngữ" },
  { id: "realm", en: "Realms", vi: "Cảnh giới" },
  { id: "trait", en: "Traits", vi: "Đặc tính" },
  { id: "art", en: "Arts", vi: "Pháp thuật" },
  { id: "effect", en: "Effects", vi: "Hiệu ứng" },
] as const;

function WikiPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const initialSubject = useResolvedSubject("wiki", subject);
  const [foldedQuery, setFoldedQuery] = useState("");
  const [category, setCategory] = useState<string>("all");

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

  const query = useWindowQuery<WikiView & { readonly kind: "wiki_index" }>(
    `wiki_index:${category}:${foldedQuery}`,
    {
      kind: "wiki_index",
      query: foldedQuery.length > 0 ? foldedQuery : null,
      category: category === "all" ? null : category,
    },
  );

  const data = query.data;

  const renderEntry = (entry: WikiEntryDto) => {
    const highlighted =
      initialSubject.length > 0 &&
      (entry.slug === initialSubject || entry.slug.endsWith(`/${initialSubject}`));
    return (
      <article
        data-testid={`wiki-entry-${entry.slug}`}
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 3,
          padding: "7px 9px",
          borderBottom: "1px solid var(--ttd-tile-edge)",
          backgroundColor: highlighted ? "var(--ttd-parchment-dim)" : "transparent",
          fontSize: "var(--ttd-text-compact)",
          lineHeight: 1.4,
        }}
      >
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 6 }}>
          <strong style={{ color: "var(--ttd-brass)" }}>{entry.title}</strong>
          <span style={PILL_BADGE_STYLE}>{humanizeSlug(entry.category)}</span>
        </div>
        {entry.body_markup.length > 0 && (
          <div style={{ color: "var(--ttd-bone)" }}>
            <RichMarkupText markup={entry.body_markup} />
          </div>
        )}
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
          {entry.slug}
        </div>
      </article>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-wiki">
      <WindowTooltipPortal />

      <section style={SECTION_STYLE}>
        <div style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Dao Codex & Wiki", "Đạo Điển & Tra Cứu")}</span>
          {data !== null && (
            <span style={SUBTLE_LABEL_STYLE} data-testid="wiki-total">
              {data.total}
            </span>
          )}
        </div>

        <UncontrolledTextInput
          id="wiki-search-input"
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search wiki codex", "Tìm kiếm đạo điển")}
          placeholder={uiText(
            lang,
            "Search glossary, realms, traits, arts...",
            "Tìm thuật ngữ, cảnh giới, đặc tính...",
          )}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)}
        />

        <div style={FILTER_ROW_STYLE}>
          {CATEGORIES.map((cat) => (
            <button
              key={cat.id}
              type="button"
              className={`ttd-btn ttd-btn-compact ${category === cat.id ? "ttd-btn-active" : ""}`}
              data-testid={`wiki-cat-${cat.id}`}
              onClick={() => setCategory(cat.id)}
            >
              {uiText(lang, cat.en, cat.vi)}
            </button>
          ))}
        </div>

        {initialSubject.length > 0 && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-wood)" }}>
            {uiText(lang, "Opened from", "Mở từ")}: {initialSubject}
          </div>
        )}
      </section>

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading live codex entries...", "Đang tải đạo điển...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <VirtualList
          items={data.entries}
          estimateSize={66}
          height={430}
          getItemKey={(entry) => entry.slug}
          renderItem={(entry) => renderEntry(entry)}
          testId="wiki-virtual-list"
          ariaLabel={uiText(lang, "Wiki codex entries", "Danh mục đạo điển")}
          emptyState={uiText(lang, "No codex entries match your search.", "Không tìm thấy mục phù hợp.")}
        />
      )}
    </div>
  );
}

export default WikiPanel;
