/**
 * Reverse English-to-target `.po` catalog lookup builder extracted from `l10n.ts`.
 *
 * Excludes ambiguous English homonyms that map to multiple distinct translations
 * across `.po` entries (e.g., `"Close"` -> `"关闭"` vs `"亲密"`), preventing
 * first-win catalog collisions from poisoning inline UI labels (`RC608-P1-08`).
 */

import type { PoCatalog } from "./po_parser.js";

/**
 * Builds an unambiguous lowercase-English -> target-locale lookup map from two `.po` catalogs.
 * Any normalized English phrase whose `.po` entries disagree on the target translation is dropped.
 */
export function buildReverseEnLookup(
  baseCat: PoCatalog,
  targetCat: PoCatalog,
): Map<string, string> {
  const map = new Map<string, string>();
  const ambiguous = new Set<string>();

  for (const [k, enEntry] of baseCat.entries) {
    if (enEntry.msgidPlural !== null) {
      continue;
    }
    const enVal = enEntry.msgstr.trim();
    if (enVal.length === 0 || enVal.includes("{") || enVal.includes("\n")) {
      continue;
    }
    const targetEntry = targetCat.entries.get(k);
    if (targetEntry === undefined || targetEntry.msgidPlural !== null) {
      continue;
    }
    const targetVal = targetEntry.msgstr.trim();
    if (targetVal.length === 0 || targetVal.includes("{") || targetVal.includes("\n")) {
      continue;
    }
    const norm = enVal.toLowerCase();
    if (ambiguous.has(norm)) {
      continue;
    }
    const existing = map.get(norm);
    if (existing === undefined) {
      map.set(norm, targetVal);
    } else if (existing !== targetVal) {
      map.delete(norm);
      ambiguous.add(norm);
    }
  }

  return map;
}
