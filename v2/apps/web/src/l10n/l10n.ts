/**
 * Tier-1 localization store mirroring `src/ui/l10n/loc.gd`.
 *
 * - Lazy `.po` loading & caching for `< 50 ms` locale switching
 * - Strict 0-missing verification helper (`en`, `vi`) + silent Beta fallback (`zh_CN` -> `en`)
 * - Float-safe `tn(key, count, vars)` pluralization (`1.4` -> plural in 2-form locales)
 * - Single-pass non-recursive `{token}` interpolation
 * - Deterministic Formula F3 `en_PSEUDO` (`««...»»`) preserving `{token}`, `[[key|`, `[[key]]`, `]]`, `[i]`, `[/i]`
 */

import {
  parsePo,
  poEntryKey,
  validateCatalogAgainstBase,
  type PoCatalog,
  type PoCoverageDiff,
  type PoEntry,
} from "./po_parser.js";
import {
  PSEUDO_LOCALE,
  pseudoTransform,
  substituteTokens,
  type TranslationParams,
} from "./pseudo_transform.js";
import { buildReverseEnLookup } from "./reverse_lookup.js";

export {
  PSEUDO_LOCALE,
  pseudoTransform,
  substituteTokens,
  type TranslationParams,
};

/** Default fallback locale code. */
export const DEFAULT_FALLBACK_LOCALE = "en";
/** Default relative URL prefix serving `assets/l10n/ui/<locale>.po`. */
export const DEFAULT_CATALOG_BASE_URL = "/assets/l10n/ui";

export type LocaleProfile = {
  readonly nativeName: string;
  readonly nplurals: number;
};

export interface L10nConfig {
  readonly defaultFallbackLocale?: string;
  readonly enabledLocales?: readonly string[];
  readonly pseudoExpansionPct?: number;
  readonly catalogBaseUrl?: string;
  readonly localeProfiles?: Readonly<Record<string, LocaleProfile>>;
}

export type LocaleLoader = (locale: string) => Promise<string>;
export type LocaleListener = (locale: string) => void;

const DEFAULT_PROFILES: Readonly<Record<string, LocaleProfile>> = {
  vi: { nativeName: "Tiếng Việt", nplurals: 1 },
  en: { nativeName: "English", nplurals: 2 },
  zh_CN: { nativeName: "简体中文 (Beta)", nplurals: 1 },
  zh_TW: { nativeName: "繁體中文", nplurals: 1 },
};

function canonicalProfileCode(locale: string, defaultFallback: string): string {
  const trimmed = locale.trim();
  const low = trimmed.toLowerCase().replace(/-/g, "_");
  if (low === "en_pseudo") return defaultFallback;
  if (low === "vi" || low.startsWith("vi_")) return "vi";
  if (low === "zh_tw" || low.startsWith("zh_hant") || low.startsWith("zh_tw_")) return "zh_TW";
  if (low === "zh" || low.startsWith("zh_")) return "zh_CN";
  if (low === "en" || low.startsWith("en_")) return "en";
  return trimmed;
}

/**
 * Dependency-injected Tier-1 localization runtime.
 * Supports lazy `.po` loading, Beta fallback to `defaultFallbackLocale`,
 * float-safe pluralization, and `en_PSEUDO` QA rendering.
 */
export class L10nStore {
  private readonly defaultFallback: string;
  private readonly enabled: string[];
  private readonly pseudoExpansionPct: number;
  private readonly catalogBaseUrl: string;
  private readonly profiles: Record<string, LocaleProfile>;
  private readonly catalogs = new Map<string, PoCatalog>();
  private readonly pendingSources = new Map<string, string>();
  private readonly listeners = new Set<LocaleListener>();
  private reverseEnLookup: { readonly locale: string; readonly map: Map<string, string> } | null = null;
  private readonly inFlightLoads = new Map<string, Promise<PoCatalog>>();
  private readonly catalogGeneration = new Map<string, number>();
  private activeLocaleCode: string;
  private revisionCounter = 0;
  private switchSeq = 0;
  private lastEmittedSig = "";

  constructor(config: L10nConfig = {}) {
    const fb = config.defaultFallbackLocale?.trim() ?? "";
    this.defaultFallback = fb.length > 0 ? fb : DEFAULT_FALLBACK_LOCALE;
    this.pseudoExpansionPct = Math.max(0, config.pseudoExpansionPct ?? 0.4);
    this.catalogBaseUrl = (
      config.catalogBaseUrl ?? DEFAULT_CATALOG_BASE_URL
    ).replace(/\/+$/, "");
    this.profiles = {
      ...DEFAULT_PROFILES,
      ...(config.localeProfiles ?? {}),
    };
    const requested = config.enabledLocales ?? ["vi", "en", "zh_CN"];
    const unique: string[] = [];
    for (const raw of requested) {
      const code = raw.trim();
      if (code.length > 0 && !unique.includes(code)) {
        unique.push(code);
      }
    }
    if (unique.length === 0) {
      unique.push(this.defaultFallback);
    }
    this.enabled = unique;
    this.activeLocaleCode = this.defaultFallback;
  }

  /** Returns the currently active locale code (including `en_PSEUDO`). */
  activeLocale(): string {
    return this.activeLocaleCode;
  }

  /** Monotonic counter incremented when the active locale or its loaded catalog changes. */
  revision(): number {
    return this.revisionCounter;
  }

  /** Returns the configured default fallback locale code. */
  fallbackLocale(): string {
    return this.defaultFallback;
  }

  /** Monotonic counter incremented on every `setLocale` / `switchLocale` call. */
  switchGeneration(): number {
    return this.switchSeq;
  }

  /** Returns the backing catalog locale (`en` when `en_PSEUDO` is active). */
  backingLocale(): string {
    return this.activeLocaleCode === PSEUDO_LOCALE
      ? this.defaultFallback
      : this.activeLocaleCode;
  }

  /** Returns enabled locales, appending `en_PSEUDO` when `includeDev` is true. */
  enabledLocales(includeDev: boolean = false): readonly string[] {
    if (includeDev && !this.enabled.includes(PSEUDO_LOCALE)) {
      return [...this.enabled, PSEUDO_LOCALE];
    }
    return [...this.enabled];
  }

  private bumpGeneration(code: string): number {
    const next = (this.catalogGeneration.get(code) ?? 0) + 1;
    this.catalogGeneration.set(code, next);
    return next;
  }

  /** Registers an already-parsed `PoCatalog` for `locale`. */
  registerCatalog(locale: string, catalog: PoCatalog): void {
    const code = locale.trim();
    this.bumpGeneration(code);
    this.pendingSources.delete(code);
    this.catalogs.set(code, catalog);
    if (code === this.defaultFallback || this.reverseEnLookup?.locale === code) {
      this.reverseEnLookup = null;
    }
  }

  /** Registers raw `.po` text lazily (parsed on first access or switch). */
  registerPoSource(locale: string, source: string): void {
    const code = locale.trim();
    this.bumpGeneration(code);
    this.catalogs.delete(code);
    this.pendingSources.set(code, source);
    if (code === this.defaultFallback || this.reverseEnLookup?.locale === code) {
      this.reverseEnLookup = null;
    }
  }

  /** Returns the cached `PoCatalog` for `locale`, lazily parsing staged source if present. */
  getCatalog(locale: string): PoCatalog | null {
    const cached = this.catalogs.get(locale);
    if (cached !== undefined) {
      return cached;
    }
    const raw = this.pendingSources.get(locale);
    if (raw !== undefined) {
      const parsed = parsePo(raw);
      this.pendingSources.delete(locale);
      this.catalogs.set(locale, parsed);
      return parsed;
    }
    return null;
  }

  /** Asynchronously fetches & caches a locale's `.po` file if not already loaded. */
  async loadLocale(
    locale: string,
    fetcher?: LocaleLoader,
  ): Promise<PoCatalog> {
    const backing = locale === PSEUDO_LOCALE ? this.defaultFallback : locale.trim();
    const existing = this.getCatalog(backing);
    if (existing !== null) {
      return existing;
    }
    const inFlight = this.inFlightLoads.get(backing);
    if (inFlight !== undefined && fetcher === undefined) {
      return inFlight;
    }
    const loader =
      fetcher ??
      (async (code: string): Promise<string> => {
        const res = await fetch(`${this.catalogBaseUrl}/${encodeURIComponent(code)}.po`);
        if (!res.ok) {
          throw new Error(`Failed to fetch locale catalog ${code}: HTTP ${res.status}`);
        }
        return res.text();
      });
    const startGen = this.catalogGeneration.get(backing) ?? 0;
    const loadPromise = loader(backing)
      .then((text) => {
        const parsed = parsePo(text);
        if ((this.catalogGeneration.get(backing) ?? 0) !== startGen) {
          return this.getCatalog(backing) ?? parsed;
        }
        this.catalogs.set(backing, parsed);
        if (backing === this.defaultFallback || this.reverseEnLookup?.locale === backing) {
          this.reverseEnLookup = null;
        }
        return parsed;
      })
      .finally(() => {
        if (this.inFlightLoads.get(backing) === loadPromise) {
          this.inFlightLoads.delete(backing);
        }
      });
    if (fetcher === undefined) {
      this.inFlightLoads.set(backing, loadPromise);
    }
    return loadPromise;
  }

  private resolveAllowedLocale(locale: string): string {
    const req = locale.trim();
    return req === PSEUDO_LOCALE || this.enabled.includes(req)
      ? req
      : this.defaultFallback;
  }

  private catalogSignature(): string {
    const backing = this.backingLocale();
    const fbGen = this.catalogGeneration.get(this.defaultFallback) ?? 0;
    const bkGen = this.catalogGeneration.get(backing) ?? 0;
    const fbLoaded = this.catalogs.has(this.defaultFallback) ? 1 : 0;
    const bkLoaded = this.catalogs.has(backing) ? 1 : 0;
    return `${this.activeLocaleCode}:${fbGen}:${fbLoaded}:${bkGen}:${bkLoaded}`;
  }

  private commitLocale(target: string): string {
    this.activeLocaleCode = target;
    // Materialize backing + fallback catalogs on switch so subsequent t() calls are O(1).
    this.getCatalog(this.defaultFallback);
    this.getCatalog(this.backingLocale());
    const sig = this.catalogSignature();
    if (sig !== this.lastEmittedSig) {
      this.lastEmittedSig = sig;
      this.revisionCounter += 1;
      for (const listener of this.listeners) {
        listener(this.activeLocaleCode);
      }
    }
    return this.activeLocaleCode;
  }

  /** Switches active locale synchronously, clamping unknown codes to `defaultFallback`. */
  setLocale(locale: string): string {
    this.switchSeq += 1;
    return this.commitLocale(this.resolveAllowedLocale(locale));
  }

  /**
   * Atomically loads the target catalog before switching active locale.
   * Out-of-order stale switches are ignored so rapid switching never clobbers the latest choice.
   */
  async switchLocale(locale: string, fetcher?: LocaleLoader): Promise<string> {
    const target = this.resolveAllowedLocale(locale);
    const backing = target === PSEUDO_LOCALE ? this.defaultFallback : target;
    const seq = ++this.switchSeq;
    try {
      if (this.getCatalog(backing) === null) {
        await this.loadLocale(backing, fetcher);
      }
      if (this.switchSeq !== seq) {
        return this.activeLocaleCode;
      }
      return this.commitLocale(target);
    } catch {
      if (this.switchSeq !== seq) {
        return this.activeLocaleCode;
      }
      const fallback = target === PSEUDO_LOCALE ? PSEUDO_LOCALE : this.defaultFallback;
      return this.commitLocale(fallback);
    }
  }

  /** Subscribes to locale changes; returns an unsubscribe callback. */
  onLocaleChange(listener: LocaleListener): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  /**
   * Float-safe Gettext plural index matching `loc.gd:229-233`.
   * Returns `0` for `nplurals <= 1` locales; otherwise `0` only when `|n| ≈ 1.0`
   * so floats like `1.4` select the plural form (`"1.4 seasons away"`).
   */
  pluralIndex(locale: string, n: number): number {
    const code = canonicalProfileCode(locale, this.defaultFallback);
    const cat = this.getCatalog(code);
    const nplurals =
      this.profiles[code]?.nplurals ?? cat?.pluralForms.nplurals ?? 2;
    if (nplurals <= 1) {
      return 0;
    }
    return Number.isFinite(n) && Math.abs(Math.abs(n) - 1.0) <= 1e-6 ? 0 : 1;
  }

  /** Returns true if `(ctx, key)` exists with non-empty text in the active locale's own catalog (no fallback). */
  hasExactKey(key: string, ctx: string = ""): boolean {
    if (key.length === 0) {
      return false;
    }
    const k = poEntryKey(ctx, key);
    const backing = this.backingLocale();
    const entry = this.getCatalog(backing)?.entries.get(k);
    return entry !== undefined && this.entryHasText(entry);
  }

  /** Looks up `(ctx, key)` strictly in the active locale's own catalog without falling back to English. */
  tExact(key: string, ctx: string = "", vars?: TranslationParams): string | null {
    if (key.length === 0) {
      return null;
    }
    const k = poEntryKey(ctx, key);
    const backing = this.backingLocale();
    const entry = this.getCatalog(backing)?.entries.get(k);
    if (entry === undefined || !this.entryHasText(entry)) {
      return null;
    }
    const template =
      entry.msgidPlural !== null && entry.msgstrPlural.length > 0
        ? (entry.msgstrPlural[0] ?? "")
        : entry.msgstr;
    return template.length > 0 ? this.finalizeTemplate(template, vars) : null;
  }

  /** Returns true if `(ctx, key)` resolves to a non-empty singular or plural entry. */
  hasKey(key: string, ctx: string = ""): boolean {
    if (key.length === 0) {
      return false;
    }
    const entry = this.lookupEntry(key, ctx);
    return (
      entry !== null &&
      (entry.msgstr.length > 0 || entry.msgstrPlural.some((s) => s.length > 0))
    );
  }

  /** Resolves a Tier-1 catalog string with Beta fallback to `defaultFallback`. */
  t(key: string, vars?: TranslationParams, ctx: string = ""): string {
    if (key.length === 0) {
      return "";
    }
    const entry = this.lookupEntry(key, ctx);
    if (entry === null) {
      return this.missingMarker(key, ctx);
    }
    const template =
      entry.msgidPlural !== null && entry.msgstrPlural.length > 0
        ? (entry.msgstrPlural[0] ?? "")
        : entry.msgstr;
    if (template.length === 0) {
      return this.missingMarker(key, ctx);
    }
    return this.finalizeTemplate(template, vars);
  }

  /** Resolves a pluralized Tier-1 catalog string with float-safe `pluralIndex`. */
  tn(
    key: string,
    count: number,
    vars?: TranslationParams,
    ctx: string = "",
  ): string {
    if (key.length === 0) {
      return "";
    }
    const resolved = this.resolvePluralTemplate(key, count, ctx);
    if (resolved === null) {
      return this.missingMarker(key, ctx);
    }
    const mergedVars: TranslationParams =
      vars !== undefined && Object.prototype.hasOwnProperty.call(vars, "n")
        ? vars
        : { ...(vars ?? {}), n: count };
    return this.finalizeTemplate(resolved, mergedVars);
  }

  /** Verifies key coverage of `locale` against `baseLocale` (defaults to `en`). */
  verifyCoverage(
    locale: string,
    baseLocale: string = this.defaultFallback,
  ): PoCoverageDiff {
    const target = this.getCatalog(locale);
    const base = this.getCatalog(baseLocale);
    if (target === null) {
      throw new Error(`Locale catalog "${locale}" is not loaded`);
    }
    if (base === null) {
      throw new Error(`Base locale catalog "${baseLocale}" is not loaded`);
    }
    return validateCatalogAgainstBase(target, base);
  }

  /**
   * Translates a literal English UI label through the loaded `.po` catalogs
   * (e.g. `en.po` -> `zh_CN.po`) for inline strings that lack a direct key.
   * Built lazily on first call so warm `setLocale()` switches remain `< 50 ms`.
   */
  translateByEnglish(enText: string, targetLocale?: string): string | null {
    const trimmed = enText.trim();
    if (trimmed.length === 0) {
      return null;
    }
    const target = (targetLocale ?? this.backingLocale()).trim();
    if (target.length === 0 || target === this.defaultFallback) {
      return null;
    }
    const map = this.ensureReverseEnLookup(target);
    if (map === null) {
      return null;
    }
    return map.get(trimmed.toLowerCase()) ?? null;
  }

  private ensureReverseEnLookup(targetLocale: string): Map<string, string> | null {
    if (this.reverseEnLookup !== null && this.reverseEnLookup.locale === targetLocale) {
      return this.reverseEnLookup.map;
    }
    const baseCat = this.getCatalog(this.defaultFallback);
    const targetCat = this.getCatalog(targetLocale);
    if (baseCat === null || targetCat === null) {
      return null;
    }
    const map = buildReverseEnLookup(baseCat, targetCat);
    this.reverseEnLookup = { locale: targetLocale, map };
    return map;
  }

  private lookupEntry(key: string, ctx: string): PoEntry | null {
    const k = poEntryKey(ctx, key);
    const backing = this.backingLocale();
    const primary = this.getCatalog(backing)?.entries.get(k);
    if (primary !== undefined && this.entryHasText(primary)) {
      return primary;
    }
    if (backing !== this.defaultFallback) {
      const fb = this.getCatalog(this.defaultFallback)?.entries.get(k);
      if (fb !== undefined && this.entryHasText(fb)) {
        return fb;
      }
    }
    return null;
  }

  private entryHasText(entry: PoEntry): boolean {
    if (entry.msgidPlural !== null) {
      return entry.msgstrPlural.some((form) => form.length > 0);
    }
    return entry.msgstr.length > 0;
  }

  private resolvePluralTemplate(
    key: string,
    count: number,
    ctx: string,
  ): string | null {
    const k = poEntryKey(ctx, key);
    const backing = this.backingLocale();
    const locales =
      backing === this.defaultFallback
        ? [backing]
        : [backing, this.defaultFallback];
    for (const code of locales) {
      const entry = this.getCatalog(code)?.entries.get(k);
      if (entry === undefined) {
        continue;
      }
      if (entry.msgidPlural !== null && entry.msgstrPlural.length > 0) {
        const idx = this.pluralIndex(code, count);
        const clamped = Math.min(idx, entry.msgstrPlural.length - 1);
        const form = entry.msgstrPlural[clamped] ?? entry.msgstrPlural[0] ?? "";
        if (form.length > 0) {
          return form;
        }
      } else if (entry.msgstr.length > 0) {
        return entry.msgstr;
      }
    }
    return null;
  }

  private finalizeTemplate(template: string, vars?: TranslationParams): string {
    const transformed =
      this.activeLocaleCode === PSEUDO_LOCALE
        ? pseudoTransform(template, this.pseudoExpansionPct)
        : template;
    return substituteTokens(transformed, vars);
  }

  private missingMarker(key: string, ctx: string): string {
    return ctx.length > 0 ? `[MISSING:${ctx}|${key}]` : `[MISSING:${key}]`;
  }
}
