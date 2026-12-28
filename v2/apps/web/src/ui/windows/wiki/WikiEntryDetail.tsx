/**
 * Rich v1 Godot Wiki entry reader (`wiki_window.gd:634-890`, `MAJOR #20`).
 * - Repeats inline `[[key|shown]]` links as focusable `"→ term"` buttons
 * - Renders `Related` / `Opposed` links section
 * - Colors `+` / `-` / `×` deltas on fact rows via semantic CSS tokens
 * - Removes the 6-row cap in `partitionWikiBody` so all formation/node facts render
 * - Displays optional `name_vi` alongside `entry.title`
 */

import type { ReactNode } from "react";
import { stripMarkup as sharedStripMarkup } from "../../../l10n/markup.js";
import { RichMarkupText, inferWindowKindForEntity, navigateToWindow, type UiLang } from "../../components/index.js";
import type { WikiEntryDto } from "@ttd/bridge-types";
import { WIKI_TABS, resolveWikiEntryIcon, trWiki, type WikiTabId } from "./wiki_helpers.js";

export interface WikiLinkRef {
  readonly key: string;
  readonly title: string;
  readonly kind?: string | null;
}

export interface ExtendedWikiEntryDto extends WikiEntryDto {
  readonly name_vi?: string | null;
}

export interface WikiEntryDetailProps {
  readonly entry: ExtendedWikiEntryDto;
  readonly tabId: WikiTabId;
  readonly onBack: () => void;
  readonly lang: UiLang;
}

const FALLBACK_TAB_SPEC = WIKI_TABS[0] ?? {
  id: "terms" as const, backendCategory: "glossary" as const,
  en: "Terms", vi: "Thuật ngữ", zh: "术语", icon: "/assets/icons/ui/win_wiki.png",
};

const FACT_LINE_RE = /^[A-Za-zÀ-ỹ\u4e00-\u9fff0-9 ]{2,24}:\s+.+/;
const NEGATIVE_FACT_RE = /\b(cost|opposed|drawback|penalty|risk|downside|hại|phạt|tiêu hao)\b/i;
const INLINE_LINK_RE = /\[\[([^\]|]+)(?:\|([^\]]+))?\]\]/g;
const FACT_DELTA_RE = /(?<![A-Za-z0-9])(\+\d+(?:[.,]\d+)?%?|[-−]\d+(?:[.,]\d+)?%?|×\d+(?:[.,]\d+)?)/g;

/** Strips `[[key|shown]]`, `[[key]]`, `[i]...[/i]`, `{sym:...}`, and `[img]...[/img]` safely. */
export function stripMarkup(raw: string): string {
  return sharedStripMarkup(raw).replace(/\s+/g, " ").trim();
}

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

/** Extracts unique inline `[[key|shown]]` cross-links for keyboard-focusable `"→ term"` buttons. */
export function extractInlineWikiLinks(bodyMarkup: string): readonly WikiLinkRef[] {
  const seen = new Set<string>();
  const out: WikiLinkRef[] = [];
  for (const m of bodyMarkup.matchAll(INLINE_LINK_RE)) {
    const key = (m[1] ?? "").trim();
    if (key.length === 0 || seen.has(key)) continue;
    seen.add(key);
    out.push({ key, title: (m[2] ?? key).trim() });
  }
  return out;
}

/** Renders a plain fact string with semantic `+`/`-`/`×` delta coloring (`wiki_window.gd:1244-1275`). */
function renderColoredFactText(raw: string): ReactNode {
  if (raw.includes("[[")) return <RichMarkupText markup={raw} />;
  const nodes: ReactNode[] = [];
  let cursor = 0;
  let idx = 0;
  for (const m of raw.matchAll(FACT_DELTA_RE)) {
    const start = m.index ?? 0;
    const tok = m[1] ?? "";
    if (start > cursor) nodes.push(raw.slice(cursor, start));
    let colorVar: string | undefined;
    if (tok.startsWith("+")) colorVar = "var(--ttd-delta-pos)";
    else if (tok.startsWith("-") || tok.startsWith("−")) colorVar = "var(--ttd-delta-neg)";
    else if (tok.startsWith("×")) {
      const fv = Number.parseFloat(tok.slice(1).replace(",", "."));
      if (Number.isFinite(fv)) colorVar = fv > 1 ? "var(--ttd-delta-pos)" : fv < 1 ? "var(--ttd-delta-neg)" : undefined;
    }
    nodes.push(colorVar ? <strong key={`d-${idx}`} style={{ color: colorVar }}>{tok}</strong> : tok);
    cursor = start + tok.length;
    idx += 1;
  }
  if (cursor < raw.length) nodes.push(raw.slice(cursor));
  return nodes.length === 1 ? nodes[0] : nodes;
}

/**
 * Splits `body_markup` into prose lines and ALL `Key: Value` fact rows (no 6-row cap, `MAJOR #20`).
 */
export function partitionWikiBody(bodyMarkup: string): {
  readonly proseMarkup: string;
  readonly factLines: readonly { readonly raw: string; readonly negative: boolean }[];
} {
  const prose: string[] = [];
  const facts: { raw: string; negative: boolean }[] = [];
  for (const rawLine of bodyMarkup.split(/\r?\n/)) {
    const clean = stripMarkup(rawLine);
    if (clean.length > 0 && clean.length <= 160 && FACT_LINE_RE.test(clean)) {
      facts.push({ raw: rawLine.trim(), negative: NEGATIVE_FACT_RE.test(clean) });
    } else {
      prose.push(rawLine);
    }
  }
  return { proseMarkup: prose.join("\n").trim(), factLines: facts };
}

function jumpToWikiOrEntity(key: string): void {
  if (key.includes("/")) {
    navigateToWindow("wiki", key);
    return;
  }
  const kind = inferWindowKindForEntity(key);
  navigateToWindow(kind === "character" && !/^p\d+$/i.test(key) ? "wiki" : kind, key);
}

export function WikiUnknownEntryDetail({ subject, onBack, lang }: { readonly subject: string; readonly onBack: () => void; readonly lang: UiLang }) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="wiki-entry-unknown">
      <div className="ttd-wiki-breadcrumb">
        <span>{trWiki(lang, "Wiki", "Đạo Điển", "道典")} › {subject}</span>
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

export function WikiEntryDetail({ entry, tabId, onBack, lang }: WikiEntryDetailProps) {
  const tabSpec = WIKI_TABS.find((t) => t.id === tabId) ?? FALLBACK_TAB_SPEC;
  const catLabel = trWiki(lang, tabSpec.en, tabSpec.vi, tabSpec.zh);
  const iconUrl = resolveWikiEntryIcon(entry, tabId);
  const subtitle = extractSummarySubtitle(entry.body_markup);
  const { proseMarkup, factLines } = partitionWikiBody(entry.body_markup);
  const inlineLinks = extractInlineWikiLinks(proseMarkup);
  const relatedLinks = entry.links ?? [];

  return (
    <article data-testid={`wiki-entry-${entry.slug}`} style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
      <div className="ttd-wiki-breadcrumb">
        <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {trWiki(lang, "Wiki", "Đạo Điển", "道典")} › {catLabel} › <strong>{entry.title}</strong>
        </span>
        <button type="button" className="ttd-wiki-tab" onClick={onBack} data-testid="btn-wiki-back-grid">
          <img src="/assets/icons/ui/win_wiki.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          {trWiki(lang, "Index", "Mục lục", "索引")}
        </button>
      </div>

      <header className="ttd-wiki-plaque">
        <img src="/assets/ui/ornaments/watermark_bagua.png" alt="" aria-hidden="true" className="ttd-wiki-watermark" />
        <div className="ttd-wiki-hero-socket">
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--tl" />
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--tr" />
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--bl" />
          <span aria-hidden="true" className="ttd-wiki-hero-corner ttd-wiki-hero-corner--br" />
          <img src={iconUrl} alt={entry.title} width={96} height={96} style={{ width: 96, height: 96, objectFit: "contain", display: "block" }} />
        </div>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 6, zIndex: 1 }}>
          <span className="ttd-wiki-cat-seal">
            <img src="/assets/ui/ornaments/seal_jade.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
            {catLabel}
          </span>
          <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", fontWeight: 700, color: "var(--ttd-wiki-bone)", lineHeight: 1.15 }}>
            {entry.title}
            {entry.name_vi && entry.name_vi !== entry.title ? (
              <span style={{ fontSize: "var(--ttd-text-small)", fontWeight: 400, color: "var(--ttd-wiki-subtitle)", marginLeft: 8 }}>({entry.name_vi})</span>
            ) : null}
          </h2>
          {subtitle.length > 0 && <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-wiki-subtitle)", lineHeight: 1.4 }}>{subtitle}</p>}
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
              {trWiki(lang, "Summary entry recorded in the Tian Yuan Dao Codex.", "Mục từ được ghi chép trong Đạo Điển Thiên Nguyên.", "天元道典收录条目。")}
            </span>
          </div>
        ) : null}

        {inlineLinks.length > 0 && (
          <div data-testid="wiki-inline-arrow-links" style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
            {inlineLinks.map((lnk) => (
              <button key={lnk.key} type="button" className="ttd-wiki-subfilter-chip" onClick={() => jumpToWikiOrEntity(lnk.key)}>
                → {lnk.title}
              </button>
            ))}
          </div>
        )}

        {factLines.length > 0 && (
          <div data-testid="wiki-entry-facts" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {factLines.map((fact, idx) => (
              <div key={`${entry.slug}-fact-${idx}`} className="ttd-wiki-fact-row">
                <img src={fact.negative ? "/assets/ui/ornaments/seal_vermilion.png" : "/assets/ui/ornaments/seal_jade.png"} alt="" aria-hidden="true" width={15} height={15} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
                <span>{renderColoredFactText(fact.raw)}</span>
              </div>
            ))}
          </div>
        )}

        {relatedLinks.length > 0 && (
          <div data-testid="wiki-related-links" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <div className="ttd-wiki-filigree" aria-hidden="true" />
            <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-wiki-gilt)", textTransform: "uppercase" }}>
              {trWiki(lang, "Related & Opposed", "Liên Quan & Đối Lập", "相关与对立")}
            </strong>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
              {relatedLinks.map((lnk) => (
                <button key={lnk.key} type="button" className="ttd-wiki-subfilter-chip" onClick={() => jumpToWikiOrEntity(lnk.key)}>
                  {lnk.kind === "opposed" ? trWiki(lang, "Opposed: ", "Đối lập: ", "对立：") : "→ "}{lnk.title}
                </button>
              ))}
            </div>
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
