/**
 * 270px dark-chocolate `CONTENTS` sidebar matching `v1/20_wiki.png` &
 * `wiki_window.gd:496-545` (`V14` P0-01, P0-03, P2-02).
 *
 * Displays all 13 canonical backend `WIKI_TABS` with live `(N)` counts, burnished
 * active rosewood highlighting + 2px gilt rails, and independent vertical scrolling.
 */

import { formatNum, type UiLang } from "../../components/index.js";
import { WIKI_TABS, trWiki, type WikiBackendCategory, type WikiTabId } from "./wiki_helpers.js";

export interface WikiSidebarProps {
  readonly activeTab: WikiTabId;
  readonly searchAllCategories: boolean;
  readonly counts: Partial<Record<WikiBackendCategory, number>>;
  readonly loading?: boolean;
  readonly onSelectTab: (tabId: WikiTabId) => void;
  readonly lang: UiLang;
}

/** Renders the 270px left `CONTENTS` navigation rail with live category entry counts. */
export function WikiSidebar({
  activeTab,
  searchAllCategories,
  counts,
  loading = false,
  onSelectTab,
  lang,
}: WikiSidebarProps) {
  return (
    <nav
      aria-label={trWiki(lang, "Contents", "Mục lục", "目录")}
      data-testid="wiki-contents-sidebar"
      className="ttd-wiki-side-ground"
    >
      <div className="ttd-wiki-section-hdr">
        <img src="/assets/icons/ui/win_wiki.png" alt="" aria-hidden="true" width={20} height={20} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
        <span className="ttd-wiki-section-title">
          {trWiki(lang, "CONTENTS", "MỤC LỤC", "目录")}
        </span>
        <span aria-hidden="true" className="ttd-wiki-filigree" />
      </div>

      <div
        role="tablist"
        aria-orientation="vertical"
        aria-label={trWiki(lang, "Wiki categories", "Danh mục đạo điển", "道典分类")}
        style={{ display: "flex", flexDirection: "column", gap: 3 }}
      >
        {WIKI_TABS.map((tab) => {
          const active = !searchAllCategories && activeTab === tab.id;
          const count = counts[tab.backendCategory];
          const label = trWiki(lang, tab.en, tab.vi, tab.zh);
          const displayLabel =
            count !== undefined
              ? `${label} (${formatNum(count, 0)})`
              : loading
                ? `${label} (…)`
                : label;

          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              data-active={active ? "true" : "false"}
              data-testid={`wiki-cat-${tab.id}`}
              className="ttd-wiki-tab ttd-wiki-tab-side"
              onClick={() => onSelectTab(tab.id)}
            >
              <img src={tab.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
              <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {displayLabel}
              </span>
            </button>
          );
        })}
      </div>
    </nav>
  );
}
