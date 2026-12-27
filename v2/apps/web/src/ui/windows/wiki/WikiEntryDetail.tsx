/**
 * Rich v1 Godot Wiki entry reader (`wiki_window.gd:634-890`, `V14` P0-06, P1-05).
 *
 * Features sticky `EntryBreadcrumbBar`, dark lacquered `EntryHeaderPlaque` with
 * `108×108` outer / `96×96` inner corner-flourished hero socket, `0.05` Bagua
 * watermark, emerald-jade category seal, separate `Article` inset,
 * recessed parsed fact tiles with jade/vermilion seals, and unknown-entry view.
 *
 * Strictly zero raw `#hex` literals — consumes CSS variables from `wiki.css`.
 */

import { stripMarkup as sharedStripMarkup } from "../../../l10n/markup.js";
import { RichMarkupText, type UiLang } from "../../components/index.js";
import type { WikiEntryDto } from "@ttd/bridge-types";
import { WIKI_TABS, resolveWikiEntryIcon, trWiki, type WikiTabId } from "./wiki_helpers.js";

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

const FACT_LINE_RE = /^[A-Za-zÀ-ỹ\u4e00-\u9fff ]{2,24}:\s+.+/;
const NEGATIVE_FACT_RE = /\b(cost|opposed|drawback|penalty|risk|downside|hại|phạt|tiêu hao)\b/i;

/** Strips `[[key|shown]]`, `[[key]]`, `[i]...[/i]`, `{sym:...}`, and `[img]...[/img]` safely (`W21-11-05`). */
export function stripMarkup(raw: string): string {
  return sharedStripMarkup(raw).replace(/\s+/g, " ").trim();
}

/**
 * Truncates raw wiki markup strictly after stripping tokens so tooltips never bisect `[[key|shown]]`.
 */
export function buildSafeTooltipPreview(bodyMarkup: string, maxChars = 180): string {
  const plain = stripMarkup(bodyMarkup);
  if (plain.length <= maxChars) return plain;
  const slice = plain.slice(0, maxChars);
  const lastSpace = slice.lastIndexOf(" ");
  const boundary = lastSpace > Math.floor(maxChars * 0.6) ? lastSpace : maxChars;
  return `${slice.slice(0, boundary).trimEnd()}…`;
}

function extractSummarySubtitle(bodyMarkup: string): string {
  const plain = stripMarkup(bodyMarkup);
  if (plain.length === 0) return "";
  const firstSentence = plain.split(/(?<=[.!?。])\s+/)[0] ?? plain;
  return firstSentence.length > 140 ? `${firstSentence.slice(0, 137)}…` : firstSentence;
}

interface PartitionedBody {
  readonly proseMarkup: string;
  readonly factLines: readonly { readonly raw: string; readonly negative: boolean }[];
}

/**
 * Splits `body_markup` into prose lines and `Key: Value` fact rows so no fact line
 * is ever duplicated inside both `<RichMarkupText>` and `.ttd-wiki-fact-row` (`W21-11-05`).
 */
export function partitionWikiBody(bodyMarkup: string): PartitionedBody {
  const prose: string[] = [];
  const facts: { raw: string; negative: boolean }[] = [];
  for (const rawLine of bodyMarkup.split(/\r?\n/)) {
    const clean = stripMarkup(rawLine);
    if (clean.length > 0 && clean.length <= 120 && facts.length < 6 && FACT_LINE_RE.test(clean)) {
      facts.push({ raw: rawLine.trim(), negative: NEGATIVE_FACT_RE.test(clean) });
    } else {
      prose.push(rawLine);
    }
  }
  return {
    proseMarkup: prose.join("\n").trim(),
    factLines: facts,
  };
}

/** Renders the dedicated unknown-entry fallback matching `wiki_window.gd:202-209`. */
export function WikiUnknownEntryDetail({
  subject,
  onBack,
  lang,
}: {
  readonly subject: string;
  readonly onBack: () => void;
  readonly lang: UiLang;
}) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="wiki-entry-unknown">
      <div className="ttd-wiki-breadcrumb">
        <span>
          {trWiki(lang, "Wiki", "Đạo Điển", "道典")} › {subject}
        </span>
        <button type="button" className="ttd-wiki-tab" onClick={onBack} data-testid="btn-wiki-back-grid">
          <img src="/assets/icons/ui/win_wiki.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {trWiki(lang, "Index", "Mục lục", "索引")}
        </button>
      </div>
      <div className="ttd-wiki-inset">
        <span style={{ fontStyle: "italic", color: "var(--ttd-wiki-gilt)", fontSize: "var(--ttd-text-small)" }}>
          {trWiki(lang, "No entry for this word yet.", "Chưa có mục từ cho khái niệm này.", "暂无此词条记录。")}
        </span>
      </div>
    </div>
  );
}

/** Renders a selected Wiki entry with dark lacquered plaque and corner-flourished `96×96` hero art. */
export function WikiEntryDetail({ entry, tabId, onBack, lang }: WikiEntryDetailProps) {
  const tabSpec = WIKI_TABS.find((t) => t.id === tabId) ?? FALLBACK_TAB_SPEC;
  const catLabel = trWiki(lang, tabSpec.en, tabSpec.vi, tabSpec.zh);
  const iconUrl = resolveWikiEntryIcon(entry, tabId);
  const subtitle = extractSummarySubtitle(entry.body_markup);
  const { proseMarkup, factLines } = partitionWikiBody(entry.body_markup);

  return (
    <article
      data-testid={`wiki-entry-${entry.slug}`}
      style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}
    >
      <div className="ttd-wiki-breadcrumb">
        <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {trWiki(lang, "Wiki", "Đạo Điển", "道典")} › {catLabel} › <strong>{entry.title}</strong>
        </span>
        <button
          type="button"
          className="ttd-wiki-tab"
          onClick={onBack}
          data-testid="btn-wiki-back-grid"
        >
          <img src="/assets/icons/ui/win_wiki.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {trWiki(lang, "Index", "Mục lục", "索引")}
        </button>
      </div>

      <header className="ttd-wiki-plaque">
        <img
          src="/assets/ui/ornaments/watermark_bagua.png"
          alt=""
          aria-hidden="true"
          className="ttd-wiki-watermark"
        />

        <div className="ttd-wiki-hero-socket">
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--tl" />
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--tr" />
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--bl" />
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--br" />
          <img
            src={iconUrl}
            alt={entry.title}
            width={96}
            height={96}
            style={{ width: 96, height: 96, objectFit: "contain", display: "block" }}
          />
        </div>

        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 6, zIndex: 1 }}>
          <span className="ttd-wiki-cat-seal">
            <img src="/assets/ui/ornaments/seal_jade.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
            {catLabel}
          </span>
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-heading)",
              fontWeight: 700,
              color: "var(--ttd-wiki-bone)",
              lineHeight: 1.15,
            }}
          >
            {entry.title}
          </h2>
          {subtitle.length > 0 && (
            <p
              style={{
                margin: 0,
                fontSize: "var(--ttd-text-compact)",
                color: "var(--ttd-wiki-subtitle)",
                lineHeight: 1.4,
              }}
            >
              {subtitle}
            </p>
          )}
        </div>
      </header>

      <section className="ttd-wiki-inset">
        <div className="ttd-wiki-section-hdr">
          <img src={tabSpec.icon} alt="" aria-hidden="true" width={20} height={20} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span className="ttd-wiki-section-title">{catLabel}</span>
          <span aria-hidden="true" className="ttd-wiki-filigree" />
        </div>

        {proseMarkup.length > 0 ? (
          <div style={{ fontSize: "var(--ttd-text-body)", lineHeight: 1.55, color: "var(--ttd-wiki-ink)" }}>
            <RichMarkupText markup={proseMarkup} />
          </div>
        ) : factLines.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-body)", lineHeight: 1.55, color: "var(--ttd-wiki-ink)" }}>
            <span style={{ fontStyle: "italic", color: "var(--ttd-wiki-gilt)" }}>
              {trWiki(
                lang,
                "Summary entry recorded in the Tian Yuan Dao Codex.",
                "Mục từ được ghi chép trong Đạo Điển Thiên Nguyên.",
                "天元道典收录条目。",
              )}
            </span>
          </div>
        ) : null}

        {factLines.length > 0 && (
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {factLines.map((fact, idx) => (
              <div key={`${entry.slug}-fact-${idx}`} className="ttd-wiki-fact-row">
                <img
                  src={fact.negative ? "/assets/ui/ornaments/seal_vermilion.png" : "/assets/ui/ornaments/seal_jade.png"}
                  alt=""
                  aria-hidden="true"
                  width={15}
                  height={15}
                  decoding="sync"
                  style={{ objectFit: "contain", flexShrink: 0 }}
                />
                <span><RichMarkupText markup={fact.raw} /></span>
              </div>
            ))}
          </div>
        )}

        <div className="ttd-wiki-filigree" aria-hidden="true" />

        <div style={{ display: "flex", justifyContent: "flex-start" }}>
          <button type="button" className="ttd-wiki-tab" onClick={onBack}>
            <img src="/assets/icons/ui/win_wiki.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
            {trWiki(lang, "Index", "Mục lục", "索引")}
          </button>
        </div>
      </section>
    </article>
  );
}
