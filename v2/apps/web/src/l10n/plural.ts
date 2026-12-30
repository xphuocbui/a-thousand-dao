/**
 * Locale-aware pluralization utilities (`T-118` / `RC-133` / `RC24-126`).
 *
 * Eliminates hardcoded `"1 seasons"` / `"1 years"` leaks across English while
 * preserving invariant forms for Vietnamese (`vi`) and Simplified/Traditional
 * Chinese (`zh_CN`, `zh_TW`) and Formula F3 wrapping for `en_PSEUDO`.
 */

import {
  PSEUDO_LOCALE,
  pseudoTransform,
  substituteTokens,
  type L10nStore,
  type TranslationParams,
} from "./l10n.js";

/** Localized singular/plural template bundle for inline or fallback pluralization. */
export interface PluralTemplateSet {
  readonly one: string;
  readonly other: string;
  readonly vi: string;
  readonly zh: string;
}

/** Canonical counted gameplay units backed by `.po` plural keys where available. */
export type PluralUnitKey =
  | "season"
  | "seasons_away"
  | "year"
  | "point"
  | "material"
  | "turn"
  | "tie"
  | "item"
  | "slot"
  | "member";

interface UnitSpec {
  readonly poKey?: string;
  readonly forms: PluralTemplateSet;
}

const PLURAL_UNIT_SPECS: Readonly<Record<PluralUnitKey, UnitSpec>> = {
  season: {
    poKey: "ui.abode.season",
    forms: { one: "{n} season", other: "{n} seasons", vi: "{n} mùa", zh: "{n} 季" },
  },
  seasons_away: {
    poKey: "cal.seasons_away",
    forms: { one: "{n} season away", other: "{n} seasons away", vi: "Còn {n} mùa", zh: "还有 {n} 季" },
  },
  year: {
    poKey: "ui.refining.natal_years",
    forms: { one: "{n} year", other: "{n} years", vi: "{n} năm", zh: "{n}年" },
  },
  point: {
    poKey: "ui.dao_do.point",
    forms: { one: "{n} point", other: "{n} points", vi: "{n} điểm", zh: "{n}点" },
  },
  material: {
    poKey: "ui.abode.material",
    forms: { one: "{n} material", other: "{n} materials", vi: "{n} nguyên liệu", zh: "{n} 份材料" },
  },
  turn: {
    forms: { one: "{n} turn", other: "{n} turns", vi: "{n} lượt", zh: "{n} 回合" },
  },
  tie: {
    forms: { one: "{n} tie", other: "{n} ties", vi: "{n} nhân duyên", zh: "{n} 段羁绊" },
  },
  item: {
    forms: { one: "{n} item", other: "{n} items", vi: "{n} vật phẩm", zh: "{n} 件物品" },
  },
  slot: {
    forms: { one: "{n} slot", other: "{n} slots", vi: "{n} ô", zh: "{n} 格" },
  },
  member: {
    forms: { one: "{n} member", other: "{n} members", vi: "{n} đệ tử", zh: "{n} 名弟子" },
  },
};

function classifyLocale(locale: string): "en" | "vi" | "zh" | "pseudo" {
  const trimmed = locale.trim();
  if (trimmed === PSEUDO_LOCALE || trimmed.toLowerCase() === "en_pseudo") {
    return "pseudo";
  }
  const low = trimmed.toLowerCase().replace(/-/g, "_");
  if (low === "vi" || low.startsWith("vi_")) {
    return "vi";
  }
  if (low === "zh" || low.startsWith("zh_")) {
    return "zh";
  }
  return "en";
}

/**
 * Returns the Gettext plural form index for `(locale, count)`.
 *
 * - `vi`, `zh_CN`, `zh_TW` (and `npluralsOverride <= 1`): invariant `0`.
 * - `en`, `en_PSEUDO`: `0` iff `|count| ≈ 1.0` (float-safe so `1.4` -> `1`, `0` -> `1`, `NaN` -> `1`).
 */
export function getPluralFormIndex(
  locale: string,
  count: number,
  npluralsOverride?: number,
): number {
  if (npluralsOverride !== undefined) {
    if (npluralsOverride <= 1) {
      return 0;
    }
    return Number.isFinite(count) && Math.abs(Math.abs(count) - 1.0) <= 1e-6 ? 0 : 1;
  }
  const kind = classifyLocale(locale);
  if (kind === "vi" || kind === "zh") {
    return 0;
  }
  return Number.isFinite(count) && Math.abs(Math.abs(count) - 1.0) <= 1e-6 ? 0 : 1;
}

/** Picks the uninterpolated plural template matching `(locale, count)`. */
export function selectPluralTemplate(
  locale: string,
  count: number,
  forms: PluralTemplateSet,
): string {
  const kind = classifyLocale(locale);
  if (kind === "vi") {
    return forms.vi;
  }
  if (kind === "zh") {
    return forms.zh;
  }
  return getPluralFormIndex(locale, count) === 0 ? forms.one : forms.other;
}

/**
 * Formats a pluralized string for `locale` and `count` with single-pass `{n}` interpolation
 * and Formula F3 `en_PSEUDO` protection (preserving `{n}` and other tokens).
 */
export function formatPlural(
  locale: string,
  count: number,
  forms: PluralTemplateSet,
  params?: TranslationParams,
): string {
  const template = selectPluralTemplate(locale, count, forms);
  const transformed =
    classifyLocale(locale) === "pseudo" ? pseudoTransform(template) : template;
  const merged: TranslationParams =
    params !== undefined && Object.prototype.hasOwnProperty.call(params, "n")
      ? params
      : { ...(params ?? {}), n: count };
  return substituteTokens(transformed, merged);
}

/**
 * Formats a canonical gameplay unit count (`season`, `year`, `point`, etc.),
 * preferring a loaded `.po` plural entry on `store` when its active locale matches `locale`.
 */
export function formatPluralUnit(
  count: number,
  unit: PluralUnitKey,
  locale: string,
  store?: L10nStore,
): string {
  const spec = PLURAL_UNIT_SPECS[unit];
  if (
    store !== undefined &&
    spec.poKey !== undefined &&
    store.activeLocale() === locale &&
    store.hasExactKey(spec.poKey)
  ) {
    const out = store.tn(spec.poKey, count);
    if (!out.startsWith("[MISSING:")) {
      return out;
    }
  }
  return formatPlural(locale, count, spec.forms);
}

/** Formats `{n} season` / `{n} seasons` / `{n} mùa` / `{n} 季` without `"1 seasons"`. */
export function formatSeasonCount(
  count: number,
  locale: string,
  store?: L10nStore,
): string {
  return formatPluralUnit(count, "season", locale, store);
}

/** Formats `{n} season away` / `{n} seasons away` / `Còn {n} mùa` / `还有 {n} 季`. */
export function formatSeasonsAway(
  count: number,
  locale: string,
  store?: L10nStore,
): string {
  return formatPluralUnit(count, "seasons_away", locale, store);
}

/** Formats `{n} year` / `{n} years` / `{n} năm` / `{n}年` without `"1 years"`. */
export function formatYearCount(
  count: number,
  locale: string,
  store?: L10nStore,
): string {
  return formatPluralUnit(count, "year", locale, store);
}

/**
 * Formats a multi-season tenure (4 seasons = 1 year) with proper singular/plural
 * units (`"0 seasons"`, `"1 season"`, `"1 year"`, `"1 year 1 season"`, `"2 years 3 seasons"`).
 */
export function formatTenureDuration(
  seasons: number,
  locale: string,
  store?: L10nStore,
): string {
  const safe = Number.isFinite(seasons) ? Math.max(0, Math.trunc(seasons)) : 0;
  if (safe === 0) {
    return formatSeasonCount(0, locale, store);
  }
  const years = Math.floor(safe / 4);
  const rem = safe % 4;
  if (years > 0 && rem > 0) {
    return `${formatYearCount(years, locale, store)} ${formatSeasonCount(rem, locale, store)}`;
  }
  if (years > 0) {
    return formatYearCount(years, locale, store);
  }
  return formatSeasonCount(rem, locale, store);
}
