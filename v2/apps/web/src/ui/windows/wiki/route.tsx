/**
 * Auto-registered `wiki` panel implementing v1 `07_wiki.png` warm parchment parity.
 *
 * Structure:
 * - Header: `Wiki · Entries (640)` with jade-framed count badge on right.
 * - 8 v1 category tabs with painted icons: Terms | Traits | Realms | Elements | Ties | Artifacts | Formations | Guides.
 * - Full-width `<UncontrolledTextInput id="wiki-search-input">` search bar (Unikey/EVKey-safe).
 * - 2-column grid of warm beveled parchment tiles with real framed square painted icons and
 *   zero ugly internal `glossary/dao_do` slugs; clicking opens inline detail reader.
 * - Footer strip: `Wiki (F1): terms, traits, realms, elements, ties`.
 */

import { useEffect, useMemo, useState } from "react";
import type { WikiEntryDto, WikiView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  PANEL_CARD_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  WindowTooltipPortal,
  closeActiveWindowPanel,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";
import {
  WIKI_JADE_PILL_STYLE,
  WIKI_TABS,
  classifyWikiEntry,
  resolveWikiEntryIcon,
  wikiIconSocketStyle,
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

function WikiPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const initialSubject = useResolvedSubject("wiki", subject);
  const [foldedQuery, setFoldedQuery] = useState("");
  const [activeTab, setActiveTab] = useState<WikiTabId>("terms");
  const [selectedSlug, setSelectedSlug] = useState<string | null>(null);
  const [visibleCount, setVisibleCount] = useState(PAGE_LIMIT);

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
    `wiki_index:all:${foldedQuery}`,
    {
      kind: "wiki_index",
      query: foldedQuery.length > 0 ? foldedQuery : null,
      category: null,
    },
  );

  const data = query.data;

  const grouped = useMemo(() => {
    const map: Record<WikiTabId, WikiEntryDto[]> = {
      terms: [],
      traits: [],
      realms: [],
      elements: [],
      ties: [],
      artifacts: [],
      formations: [],
      guides: [],
    };
    for (const entry of data?.entries ?? []) {
      map[classifyWikiEntry(entry)].push(entry);
    }
    return map;
  }, [data]);

  const activeSpec = WIKI_TABS.find((t) => t.id === activeTab) ?? WIKI_TABS[0]!;

  // When searching, show all matching entries across all 8 chapters so searches like "đạo" always surface results.
  const displayedEntries: readonly WikiEntryDto[] = useMemo(() => {
    if (foldedQuery.length > 0) return data?.entries ?? [];
    const bucket = grouped[activeTab];
    return bucket.length > 0 ? bucket : (data?.entries ?? []);
  }, [activeTab, data, foldedQuery, grouped]);

  const selectedEntry: WikiEntryDto | null = useMemo(() => {
    const all = data?.entries ?? [];
    if (selectedSlug !== null) {
      return all.find((e) => e.slug === selectedSlug) ?? null;
    }
    if (initialSubject.length > 0) {
      return (
        all.find((e) => e.slug === initialSubject || e.slug.endsWith(`/${initialSubject}`)) ?? null
      );
    }
    return null;
  }, [data, initialSubject, selectedSlug]);

  const headerSectionCount =
    foldedQuery.length > 0 ? displayedEntries.length : grouped[activeTab].length;

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }}
      data-testid="window-wiki"
    >
      <WindowTooltipPortal />

      {/* Header bar: Wiki · Entries (640) + Jade-framed count pill */}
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
          {uiText(lang, "Wiki · Entries", "Đạo Điển · Mục từ")}{" "}
          {data !== null ? `(${data.total})` : ""}
        </span>
        {data !== null && (
          <span style={WIKI_JADE_PILL_STYLE}>
            <img
              src="/assets/ui/ornaments/seal_jade.png"
              alt=""
              width={13}
              height={13}
              style={{ objectFit: "contain" }}
            />
            <span data-testid="wiki-total">{data.total}</span>
          </span>
        )}
      </div>

      {/* 8 v1 category tabs with real painted icons */}
      <div
        role="tablist"
        aria-label={uiText(lang, "Wiki categories", "Danh mục đạo điển")}
        style={{ display: "flex", flexWrap: "wrap", gap: 3 }}
      >
        {WIKI_TABS.map((tab) => {
          const active = foldedQuery.length === 0 && activeTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              data-testid={`wiki-cat-${tab.id}`}
              onClick={() => {
                setSelectedSlug(null);
                setActiveTab(tab.id);
                setVisibleCount(PAGE_LIMIT);
              }}
              style={{
                ...PANEL_TAB_STYLE,
                border: active
                  ? "1px solid var(--ttd-brass-bright)"
                  : "1px solid var(--ttd-sepia-line)",
                backgroundColor: active
                  ? "var(--ttd-tab-active-bg)"
                  : "var(--ttd-parchment-tab)",
                color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                padding: "3px 7px",
                fontSize: 11,
              }}
            >
              <img src={tab.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {uiText(lang, tab.en, tab.vi)}
            </button>
          );
        })}
      </div>

      {/* Search bar (Unikey/EVKey safe) */}
      <UncontrolledTextInput
        id="wiki-search-input"
        className="ttd-input"
        type="search"
        ariaLabel={uiText(lang, "Search the wiki", "Tìm kiếm đạo điển")}
        placeholder={uiText(lang, "Search the wiki... (Ctrl+F)", "Tìm kiếm đạo điển...")}
        debounceMs={30}
        onDebouncedChange={(_raw, folded) => {
          setFoldedQuery(folded);
          setSelectedSlug(null);
          setVisibleCount(PAGE_LIMIT);
        }}
      />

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

      {/* Selected inline detail reader OR 2-column beveled parchment tile grid */}
      {data !== null && selectedEntry !== null && (
        <WikiEntryDetail
          entry={selectedEntry}
          tabId={classifyWikiEntry(selectedEntry)}
          onBack={() => setSelectedSlug(null)}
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
          {/* Category section header with brass filigree divider + jade count badge */}
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 8,
            }}
          >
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
              {foldedQuery.length > 0
                ? uiText(lang, "SEARCH RESULTS", "KẾT QUẢ TÌM KIẾM")
                : uiText(lang, activeSpec.en.toUpperCase(), activeSpec.vi.toUpperCase())}
            </span>
            <img
              src="/assets/ui/ornaments/divider_brass_filigree.png"
              alt=""
              aria-hidden="true"
              style={{ flex: 1, height: 6, objectFit: "contain", opacity: 0.65, minWidth: 36 }}
            />
            <span style={WIKI_JADE_PILL_STYLE}>
              <img
                src="/assets/ui/ornaments/seal_jade.png"
                alt=""
                width={12}
                height={12}
                style={{ objectFit: "contain" }}
              />
              {headerSectionCount}
            </span>
          </div>

          {displayedEntries.length === 0 ? (
            <div style={{ padding: "16px 8px", textAlign: "center", fontSize: 12, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, "No codex entries match your search.", "Không tìm thấy mục phù hợp.")}
            </div>
          ) : (
            <div
              style={{
                display: "grid",
                gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
                gap: 7,
              }}
            >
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
                      <img
                        src={iconUrl}
                        alt=""
                        width={32}
                        height={32}
                        style={{ objectFit: "contain", display: "block" }}
                      />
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
              {uiText(
                lang,
                `Show more (${displayedEntries.length - visibleCount} remaining)`,
                `Xem thêm (${displayedEntries.length - visibleCount} mục)`,
              )}
            </button>
          )}
        </section>
      )}

      {/* Footer matching 07_wiki.png */}
      <div
        style={{
          fontSize: 10.5,
          color: "var(--ttd-ink-muted)",
          paddingTop: 3,
          borderTop: "1px solid var(--ttd-parchment-border)",
        }}
      >
        {uiText(
          lang,
          "Wiki (F1): terms, traits, realms, elements, ties",
          "Đạo Điển (F1): thuật ngữ, đặc tính, cảnh giới, ngũ hành, nhân duyên",
        )}
      </div>
    </div>
  );
}

export default WikiPanel;
