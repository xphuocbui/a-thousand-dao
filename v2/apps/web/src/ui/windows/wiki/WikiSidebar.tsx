/**
 * 270px dark-chocolate `CONTENTS` sidebar matching `v1/20_wiki.png` (`MINOR #22`):
 * Expands the active category's sibling entries inline while viewing entry details.
 */

import type { WikiEntryDto } from "@ttd/bridge-types";
import { formatNum, type UiLang } from "../../components/index.js";
import { WIKI_TABS, trWiki, type WikiBackendCategory, type WikiTabId } from "./wiki_helpers.js";

export interface WikiSidebarProps {
  readonly activeTab: WikiTabId;
  readonly searchAllCategories: boolean;
  readonly counts: Partial<Record<WikiBackendCategory, number>>;
  readonly loading?: boolean;
  readonly activeEntrySlug?: string | null;
  readonly siblingEntries?: readonly WikiEntryDto[];
  readonly onSelectEntry?: (entry: WikiEntryDto) => void;
  readonly onSelectTab: (tabId: WikiTabId) => void;
  readonly lang: UiLang;
}

/** Renders the 270px left `CONTENTS` navigation rail with live counts & expanded siblings. */
export function WikiSidebar({
  activeTab,
  searchAllCategories,
  counts,
  loading = false,
  activeEntrySlug = null,
  siblingEntries = [],
  onSelectEntry,
  onSelectTab,
  lang,
}: WikiSidebarProps) {
  return (
    <nav aria-label={trWiki(lang, "Contents", "Mục lục", "目录")} data-testid="wiki-contents-sidebar" className="ttd-wiki-side-ground">
      <div className="ttd-wiki-section-hdr">
        <img src="/assets/icons/ui/win_wiki.png" alt="" aria-hidden="true" width={20} height={20} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
        <span className="ttd-wiki-section-title">{trWiki(lang, "CONTENTS", "MỤC LỤC", "目录")}</span>
        <span aria-hidden="true" className="ttd-wiki-filigree" />
      </div>

      <div role="tablist" aria-orientation="vertical" aria-label={trWiki(lang, "Wiki categories", "Danh mục đạo điển", "道典分类")} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        {WIKI_TABS.map((tab) => {
          const active = !searchAllCategories && activeTab === tab.id;
          const count = counts[tab.backendCategory];
          const label = trWiki(lang, tab.en, tab.vi, tab.zh);
          const displayLabel = count !== undefined ? `${label} (${formatNum(count, 0)})` : loading ? `${label} (…)` : label;
          const showSiblings = active && activeEntrySlug !== null && siblingEntries.length > 0 && onSelectEntry !== undefined;

          return (
            <div key={tab.id} style={{ display: "flex", flexDirection: "column", gap: 2 }}>
              <button
                type="button" role="tab" aria-selected={active} data-active={active ? "true" : "false"}
                data-testid={`wiki-cat-${tab.id}`} className="ttd-wiki-tab ttd-wiki-tab-side"
                onClick={() => onSelectTab(tab.id)}
              >
                <img src={tab.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{displayLabel}</span>
              </button>
              {showSiblings && (
                <div data-testid="wiki-sidebar-siblings" style={{ display: "flex", flexDirection: "column", gap: 2, paddingLeft: 14, maxHeight: 220, overflowY: "auto" }}>
                  {siblingEntries.slice(0, 40).map((sib) => {
                    const isCur = sib.slug === activeEntrySlug;
                    return (
                      <button
                        key={sib.slug} type="button" onClick={() => onSelectEntry(sib)}
                        data-testid={`wiki-sibling-${sib.slug}`}
                        style={{
                          textAlign: "left", padding: "2px 6px", borderRadius: 2, fontSize: "var(--ttd-text-xs)",
                          background: "transparent", border: "none", cursor: "pointer",
                          color: isCur ? "var(--ttd-wiki-link)" : "var(--ttd-wiki-ink)",
                          fontWeight: isCur ? 700 : 400, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap",
                        }}
                      >
                        {isCur ? "▸ " : "· "}{sib.title}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          );
        })}
      </div>
    </nav>
  );
}
