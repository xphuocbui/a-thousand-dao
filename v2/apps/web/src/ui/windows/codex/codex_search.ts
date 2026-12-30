/**
 * Pure `Ctrl+F` matching for all Eleven Scrolls (`T-087`): what a query hits, in reading order, and which list
 * row shows each hit. Fog-masked entries never match, so a search cannot count or hint at what is hidden.
 */

import type { CodexEntryDto, PastLifeDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { formatRealm, uiText, type UiLang } from "../../components/index.js";
import { formatCodexEntryPreviewMarkup, formatCodexEntryTitle, formatCodexOriginTitle, isUnknownCodexEntry } from "./codex_helpers.js";

export interface CodexSearchDoc {
  /** Unique within its scroll; also the row key unless several documents share a row. */
  readonly id: string;
  readonly rowKey: string;
  /** Folded text, ready for `includes`. */
  readonly text: string;
}

export interface CodexMatch {
  readonly id: string;
  readonly rowKey: string;
}

/** The parts of an achievement row the player can read. */
export interface SearchableAchievement {
  readonly rowKey: string;
  readonly label: string;
  readonly desc?: string | null;
  readonly earned_meta?: string | null;
  readonly reqOneLife?: boolean;
  readonly reqTrib?: boolean;
}

export const ORIGINS_ROW_KEY = "origins";

const doc = (id: string, parts: readonly (string | number | null | undefined)[], rowKey = id): CodexSearchDoc => ({
  id, rowKey, text: fold(parts.filter((p) => p !== null && p !== undefined).join(" ")),
});

export function entrySearchDocs(entries: readonly CodexEntryDto[], lang: UiLang): readonly CodexSearchDoc[] {
  return entries
    .filter((e) => !isUnknownCodexEntry(e))
    .map((e) => doc(e.entry_id, [formatCodexEntryTitle(e, lang), formatCodexEntryPreviewMarkup(e, lang)]));
}

export function lifeRowKey(life: Pick<PastLifeDto, "life_number">): string {
  return `life:${life.life_number}`;
}

export function lifeSearchDocs(
  lives: readonly (PastLifeDto & { readonly chronicle_summary?: string | null })[],
  lang: UiLang,
): readonly CodexSearchDoc[] {
  return lives.map((l) => {
    const modePill = l.mode
      ? ((l.mode.toLowerCase().includes("one"))
        ? uiText(lang, "One Life", "Nhất Sinh", "一生")
        : uiText(lang, "Continue", "Luân Hồi", "续世"))
      : null;
    return doc(lifeRowKey(l), [
      `#${l.life_number}`, l.name, modePill, l.peak_realm,
      typeof l.realm_index === "number" ? formatRealm(l.realm_index, lang) : null,
      formatCodexOriginTitle(l.origin_id, lang), l.cause ?? l.ending, l.epitaph, l.chronicle_summary,
    ]);
  });
}

/** `achievements` must already be in display order (grouped by category). */
export function achievementSearchDocs(
  achievements: readonly SearchableAchievement[],
  unlockedOrigins: readonly string[],
  lang: UiLang,
): readonly CodexSearchDoc[] {
  return [
    ...achievements.map((a) => doc(a.rowKey, [
      a.label,
      a.reqOneLife ? uiText(lang, "One Life", "Nhất Sinh", "一生") : null,
      a.reqTrib ? uiText(lang, "Tribulation", "Thiên Kiếp", "天劫") : null,
      a.desc,
      a.earned_meta,
    ])),
    ...unlockedOrigins.map((o) => doc(`origin:${o}`, [formatCodexOriginTitle(o, lang)], ORIGINS_ROW_KEY)),
  ];
}

/** Hits of an already folded query, or `null` when there is no query. */
export function findCodexMatches(docs: readonly CodexSearchDoc[], foldedQuery: string): readonly CodexMatch[] | null {
  const needle = foldedQuery.trim();
  if (needle.length === 0) return null;
  return docs.filter((d) => d.text.includes(needle)).map(({ id, rowKey }) => ({ id, rowKey }));
}

/** Next (`+1`) or previous (`-1`) match, wrapping at both ends; `-1` when there is nothing to visit. */
export function stepMatchIndex(current: number, total: number, direction: 1 | -1): number {
  if (total <= 0) return -1;
  return (((current + direction) % total) + total) % total;
}
