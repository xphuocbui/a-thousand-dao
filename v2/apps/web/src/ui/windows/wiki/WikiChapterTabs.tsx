/**
 * Top 8-tab dark rosewood `CategoryTabStrip` + `More ▾` menu exposing all 13 Wiki
 * categories (`v1/20_wiki.png`, `V14` P0-02, `W21-11-06`).
 */

import { useEffect, useRef, useState } from "react";
import { formatNum, type UiLang } from "../../components/index.js";
import { useModalEscLayer } from "../../overlays/modal_focus.js";
import { WIKI_CHAPTER_TABS, WIKI_MORE_CHAPTER_TABS } from "./wiki_art_maps.js";
import { trWiki, WIKI_TABS, type WikiBackendCategory, type WikiTabId } from "./wiki_helpers.js";

export interface WikiChapterTabsProps {
  readonly activeTab: WikiTabId;
  readonly searchAllCategories: boolean;
  readonly counts?: Partial<Record<WikiBackendCategory, number>>;
  readonly onSelectTab: (tabId: WikiTabId) => void;
  readonly lang: UiLang;
}

/** Renders the horizontal 8-chapter tab strip plus a `More ▾` menu for the remaining 5 categories. */
export function WikiChapterTabs({
  activeTab,
  searchAllCategories,
  counts,
  onSelectTab,
  lang,
}: WikiChapterTabsProps) {
  const [moreOpen, setMoreOpen] = useState(false);
  const moreRef = useRef<HTMLDivElement | null>(null);
  const moreBtnRef = useRef<HTMLButtonElement | null>(null);

  useModalEscLayer(() => {
    setMoreOpen(false);
    moreBtnRef.current?.focus({ preventScroll: true });
  }, moreOpen);

  useEffect(() => {
    if (!moreOpen) return undefined;
    const onPointerDown = (ev: MouseEvent): void => {
      if (moreRef.current !== null && !moreRef.current.contains(ev.target as Node)) {
        setMoreOpen(false);
      }
    };
    window.addEventListener("mousedown", onPointerDown);
    return () => window.removeEventListener("mousedown", onPointerDown);
  }, [moreOpen]);

  const activeMore = WIKI_MORE_CHAPTER_TABS.find((c) => c.id === activeTab) ?? null;
  const moreActive = !searchAllCategories && activeMore !== null;

  return (
    <div
      className="ttd-wiki-chapter-strip"
      role="tablist"
      aria-label={trWiki(lang, "Wiki chapters", "Chương đạo điển", "道典章节")}
      data-testid="wiki-chapter-tabs"
    >
      {WIKI_CHAPTER_TABS.map((chapter) => {
        const active = !searchAllCategories && activeTab === chapter.id;
        return (
          <button
            key={chapter.id}
            type="button"
            role="tab"
            aria-selected={active}
            className="ttd-wiki-tab"
            data-active={active ? "true" : "false"}
            data-testid={`wiki-chapter-${chapter.id}`}
            onClick={() => {
              setMoreOpen(false);
              onSelectTab(chapter.id);
            }}
          >
            <img src={chapter.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
            <span>{trWiki(lang, chapter.en, chapter.vi, chapter.zh)}</span>
          </button>
        );
      })}

      <div className="ttd-wiki-more-wrap" ref={moreRef}>
        <button
          ref={moreBtnRef}
          type="button"
          className="ttd-wiki-tab"
          aria-haspopup="menu"
          aria-expanded={moreOpen}
          data-active={moreActive ? "true" : "false"}
          data-testid="wiki-chapter-more"
          onClick={() => setMoreOpen((v) => !v)}
        >
          {activeMore !== null && (
            <img src={activeMore.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
          )}
          <span>
            {activeMore !== null
              ? `${trWiki(lang, activeMore.en, activeMore.vi, activeMore.zh)} ▾`
              : trWiki(lang, "More ▾", "Thêm ▾", "更多 ▾")}
          </span>
        </button>

        {moreOpen && (
          <div className="ttd-wiki-more-menu" role="menu" data-testid="wiki-chapter-more-menu">
            {WIKI_MORE_CHAPTER_TABS.map((chapter) => {
              const selected = !searchAllCategories && activeTab === chapter.id;
              const backendCat = WIKI_TABS.find((t) => t.id === chapter.id)?.backendCategory;
              const count = backendCat !== undefined ? counts?.[backendCat] : undefined;
              const label = trWiki(lang, chapter.en, chapter.vi, chapter.zh);
              return (
                <button
                  key={chapter.id}
                  type="button"
                  role="menuitem"
                  className="ttd-wiki-tab ttd-wiki-tab-side"
                  data-active={selected ? "true" : "false"}
                  data-testid={`wiki-chapter-${chapter.id}`}
                  onClick={() => {
                    setMoreOpen(false);
                    onSelectTab(chapter.id);
                  }}
                >
                  <img src={chapter.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
                  <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {count !== undefined ? `${label} (${formatNum(count, 0)})` : label}
                  </span>
                </button>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
