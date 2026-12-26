/**
 * Inline warm-parchment article reader opened when clicking a Wiki tile (`07_wiki.png` parity).
 *
 * Features a dark-wood brass-rimmed 68×68px hero icon frame with subtle `watermark_bagua.png`
 * overlay, clean Cormorant title, rich cross-linked body markup, and zero raw internal slugs.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { WikiEntryDto } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { RichMarkupText, type UiLang } from "../../components/index.js";
import {
  WIKI_TABS,
  resolveWikiEntryIcon,
  trWiki,
  wikiIconSocketStyle,
  type WikiTabId,
} from "./wiki_helpers.js";

export interface WikiEntryDetailProps {
  readonly entry: WikiEntryDto;
  readonly tabId: WikiTabId;
  readonly onBack: () => void;
  readonly lang: UiLang;
}

const FALLBACK_TAB_SPEC = WIKI_TABS[0] ?? {
  id: "terms" as const,
  backendCategory: "glossary" as const,
  en: "Terms",
  vi: "Thuật ngữ",
  zh: "术语",
  icon: "/assets/icons/ui/win_wiki.png",
};

/** Renders a selected Wiki entry inline on warm cream parchment with hero artwork. */
export function WikiEntryDetail({ entry, tabId, onBack, lang }: WikiEntryDetailProps) {
  const tabSpec = WIKI_TABS.find((t) => t.id === tabId) ?? FALLBACK_TAB_SPEC;
  const iconUrl = resolveWikiEntryIcon(entry, tabId);

  return (
    <article
      data-testid={`wiki-entry-${entry.slug}`}
      style={{
        ...PANEL_CARD_STYLE,
        padding: "10px 12px",
        gap: 10,
        position: "relative",
        overflow: "hidden",
        backgroundColor: "var(--ttd-parchment-light)",
        border: "1px solid var(--ttd-sepia-line)",
      }}
    >
      {/* Subtle 5% Bagua watermark behind article header */}
      <img
        src="/assets/ui/ornaments/watermark_bagua.png"
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          top: -12,
          right: -12,
          width: 112,
          height: 112,
          objectFit: "contain",
          opacity: 0.08,
          pointerEvents: "none",
        }}
      />

      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onBack}
          data-testid="btn-wiki-back-grid"
        >
          ← {trWiki(lang, "Back to entries", "Quay lại danh mục", "返回条目")}
        </button>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 4,
            padding: "2px 8px",
            borderRadius: 3,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-card)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            color: "var(--ttd-ink-dark)",
          }}
        >
          <img src={tabSpec.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
          {trWiki(lang, tabSpec.en, tabSpec.vi, tabSpec.zh)}
        </span>
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
        <span style={wikiIconSocketStyle(68)}>
          <img
            src={iconUrl}
            alt=""
            width={58}
            height={58}
            style={{ objectFit: "contain", display: "block" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-heading)",
              fontWeight: 700,
              color: "var(--ttd-ink-dark)",
              lineHeight: 1.15,
            }}
          >
            {entry.title}
          </h2>
          <img
            src="/assets/ui/ornaments/divider_brass_filigree.png"
            alt=""
            aria-hidden="true"
            style={{ width: "100%", maxWidth: 220, height: 6, objectFit: "contain", opacity: 0.72, marginTop: 4 }}
          />
        </div>
      </div>

      <div
        style={{
          fontSize: "var(--ttd-text-small)",
          lineHeight: 1.6,
          color: "var(--ttd-ink-dark)",
          padding: "8px 10px",
          borderRadius: 3,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-base)",
        }}
      >
        {entry.body_markup.length > 0 ? (
          <RichMarkupText markup={entry.body_markup} />
        ) : (
          <span style={{ fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trWiki(lang, "Summary entry recorded in the Tian Yuan Dao Codex.", "Mục từ được ghi chép trong Đạo Điển Thiên Nguyên.", "天元道典收录条目。")}
          </span>
        )}
      </div>
    </article>
  );
}
