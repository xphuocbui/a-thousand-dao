/**
 * Lazy, cached item catalog & L10n overlay enrichment for BG3 `ItemCardView`
 * and `TooltipLayer` item hover cards.
 *
 * Loads shipped JSON catalogs (`/assets/data/items_*.json` and
 * `/assets/data/l10n/{lang}/items_*.json`) on demand in the browser while
 * remaining 100% pure and synchronous-safe in Node/SSR unit tests via
 * `registerItemCatalogDataForTest`.
 */

import { useSyncExternalStore } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import type { UiLang } from "./panel_styles.js";

export interface CatalogModifierRaw {
  readonly key: string;
  readonly value: number;
  readonly scope?: readonly string[];
}

export interface CatalogGrantedRaw {
  readonly id?: string;
  readonly name: string;
  readonly rule?: string;
  readonly meta?: string;
  readonly icon?: string;
  readonly common?: boolean;
}

export interface CatalogEffectRaw {
  readonly name: string;
  readonly rule?: string;
  readonly closes?: string;
  readonly not_run?: boolean;
}

export interface CatalogNamedItemRaw {
  readonly id: string;
  readonly name: string;
  readonly base?: string;
  readonly grade?: number;
  readonly element?: string;
  readonly family?: string;
  readonly unique?: boolean;
  readonly modifiers?: readonly CatalogModifierRaw[];
  readonly effects?: readonly CatalogEffectRaw[];
  readonly arts?: readonly CatalogGrantedRaw[];
  readonly wards?: readonly CatalogGrantedRaw[];
  readonly reserve_arts?: readonly CatalogGrantedRaw[];
}

export interface CatalogSetBonusRaw {
  readonly pieces: number;
  readonly modifiers?: readonly CatalogModifierRaw[];
  readonly effect?: string;
  readonly effect_rule?: string;
}

export interface CatalogSetRaw {
  readonly id: string;
  readonly name: string;
  readonly pieces: readonly string[];
  readonly bonuses: readonly CatalogSetBonusRaw[];
  readonly story?: string;
}

export interface CatalogArtifactBaseRaw {
  readonly id: string;
  readonly name: string;
  readonly roles?: readonly string[];
  readonly damage_type?: string;
  readonly attack?: number;
  readonly defense?: number;
  readonly base_value?: number;
  readonly weight?: number;
}

export interface CatalogArtifactGradeRaw {
  readonly rank: number;
  readonly power_mult: number;
  readonly value_mult?: number;
}

export interface CatalogArtifactTierRaw {
  readonly realm: string;
  readonly name: string;
  readonly power_scale: number;
}

export interface CatalogL10nRecord {
  readonly name?: string;
  readonly lore?: string;
  readonly provenance?: string;
  readonly story?: string;
}

export interface ItemCatalogBundle {
  readonly namedById: ReadonlyMap<string, CatalogNamedItemRaw>;
  readonly setsById: ReadonlyMap<string, CatalogSetRaw>;
  readonly setIdByPieceId: ReadonlyMap<string, string>;
  readonly basesById: ReadonlyMap<string, CatalogArtifactBaseRaw>;
  readonly gradesByRank: ReadonlyMap<number, CatalogArtifactGradeRaw>;
  readonly tierPowerScales: readonly number[];
  readonly l10nByLocale: ReadonlyMap<string, ReadonlyMap<string, ReadonlyMap<string, CatalogL10nRecord>>>;
}

const EMPTY_MAP = new Map<string, never>();

let bundle: ItemCatalogBundle = {
  namedById: new Map(),
  setsById: new Map(),
  setIdByPieceId: new Map(),
  basesById: new Map(),
  gradesByRank: new Map(),
  tierPowerScales: [1, 10, 100, 1000, 10000],
  l10nByLocale: new Map(),
};
let catalogVersion = 0;
let coreFetchStarted = false;
const startedLocales = new Set<string>();
const listeners = new Set<() => void>();

function notifyCatalogListeners(): void {
  catalogVersion += 1;
  for (const fn of listeners) {
    fn();
  }
}

function normKey(raw: string | null | undefined): string {
  return (raw ?? "").trim().toLowerCase();
}

function resolveLocaleFolder(lang: UiLang): string {
  if (lang === "vi") return "vi";
  if (lang === "zh_CN") return "zh_CN";
  return "en";
}

function parseCoreCatalogs(
  namedJson: unknown,
  setsJson: unknown,
  artifactsJson: unknown,
): Partial<ItemCatalogBundle> {
  const namedById = new Map<string, CatalogNamedItemRaw>();
  if (namedJson !== null && typeof namedJson === "object" && Array.isArray((namedJson as { named?: unknown }).named)) {
    for (const raw of (namedJson as { named: unknown[] }).named) {
      if (raw !== null && typeof raw === "object" && typeof (raw as { id?: unknown }).id === "string") {
        const rec = raw as CatalogNamedItemRaw;
        namedById.set(normKey(rec.id), rec);
      }
    }
  }
  const setsById = new Map<string, CatalogSetRaw>();
  const setIdByPieceId = new Map<string, string>();
  if (setsJson !== null && typeof setsJson === "object" && Array.isArray((setsJson as { sets?: unknown }).sets)) {
    for (const raw of (setsJson as { sets: unknown[] }).sets) {
      if (raw !== null && typeof raw === "object" && typeof (raw as { id?: unknown }).id === "string") {
        const rec = raw as CatalogSetRaw;
        const sid = normKey(rec.id);
        setsById.set(sid, rec);
        if (Array.isArray(rec.pieces)) {
          for (const pid of rec.pieces) {
            if (typeof pid === "string") setIdByPieceId.set(normKey(pid), sid);
          }
        }
      }
    }
  }
  const basesById = new Map<string, CatalogArtifactBaseRaw>();
  const gradesByRank = new Map<number, CatalogArtifactGradeRaw>();
  const tierPowerScales: number[] = [];
  if (artifactsJson !== null && typeof artifactsJson === "object") {
    const artObj = artifactsJson as {
      bases?: unknown[];
      grades?: unknown[];
      tiers?: unknown[];
    };
    if (Array.isArray(artObj.bases)) {
      for (const raw of artObj.bases) {
        if (raw !== null && typeof raw === "object" && typeof (raw as { id?: unknown }).id === "string") {
          const rec = raw as CatalogArtifactBaseRaw;
          basesById.set(normKey(rec.id), rec);
        }
      }
    }
    if (Array.isArray(artObj.grades)) {
      for (const raw of artObj.grades) {
        if (raw !== null && typeof raw === "object" && typeof (raw as { rank?: unknown }).rank === "number") {
          const rec = raw as CatalogArtifactGradeRaw;
          gradesByRank.set(rec.rank, rec);
        }
      }
    }
    if (Array.isArray(artObj.tiers)) {
      for (const raw of artObj.tiers) {
        if (raw !== null && typeof raw === "object" && typeof (raw as { power_scale?: unknown }).power_scale === "number") {
          tierPowerScales.push((raw as CatalogArtifactTierRaw).power_scale);
        }
      }
    }
  }
  return {
    namedById: namedById.size > 0 ? namedById : bundle.namedById,
    setsById: setsById.size > 0 ? setsById : bundle.setsById,
    setIdByPieceId: setIdByPieceId.size > 0 ? setIdByPieceId : bundle.setIdByPieceId,
    basesById: basesById.size > 0 ? basesById : bundle.basesById,
    gradesByRank: gradesByRank.size > 0 ? gradesByRank : bundle.gradesByRank,
    tierPowerScales: tierPowerScales.length > 0 ? tierPowerScales : bundle.tierPowerScales,
  };
}

function mergeLocaleOverlay(
  locale: string,
  domain: string,
  rawJson: unknown,
): boolean {
  if (rawJson === null || typeof rawJson !== "object") return false;
  const recs = (rawJson as { records?: unknown }).records;
  if (recs === null || recs === undefined || typeof recs !== "object") return false;
  const domainMap = new Map<string, CatalogL10nRecord>();
  for (const [id, val] of Object.entries(recs as Record<string, unknown>)) {
    if (val !== null && typeof val === "object") {
      domainMap.set(normKey(id), val as CatalogL10nRecord);
    }
  }
  if (domainMap.size === 0) return false;
  const nextLocales = new Map(bundle.l10nByLocale);
  const nextDomains = new Map(nextLocales.get(locale) ?? new Map<string, ReadonlyMap<string, CatalogL10nRecord>>());
  nextDomains.set(domain, domainMap);
  nextLocales.set(locale, nextDomains);
  bundle = { ...bundle, l10nByLocale: nextLocales };
  return true;
}

async function safeFetchJson(url: string): Promise<unknown> {
  try {
    const res = await fetch(url);
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  }
}

/** Triggers lazy browser-side loading of item catalogs & locale overlays (no-op in SSR/Node). */
export function ensureItemCatalogLoaded(lang: UiLang): void {
  if (typeof window === "undefined" || typeof fetch !== "function") return;
  if (!coreFetchStarted) {
    coreFetchStarted = true;
    void Promise.all([
      safeFetchJson("/assets/data/items_named.json"),
      safeFetchJson("/assets/data/items_sets.json"),
      safeFetchJson("/assets/data/items_artifacts.json"),
    ]).then(([named, sets, arts]) => {
      const parsed = parseCoreCatalogs(named, sets, arts);
      bundle = { ...bundle, ...parsed };
      notifyCatalogListeners();
    });
  }
  const folder = resolveLocaleFolder(lang);
  if (!startedLocales.has(folder)) {
    startedLocales.add(folder);
    const domains = [
      "items_named",
      "items_sets",
      "items_herbs",
      "items_materials",
      "items_recipes",
      "items_treasures",
      "items_cong_phap",
    ];
    void Promise.all(
      domains.map(async (dom) => ({
        dom,
        json: await safeFetchJson(`/assets/data/l10n/${folder}/${dom}.json`),
      })),
    ).then((results) => {
      let updated = false;
      for (const { dom, json } of results) {
        if (mergeLocaleOverlay(folder, dom, json)) updated = true;
      }
      if (updated) notifyCatalogListeners();
    });
  }
}

/** Subscribes React components to catalog load updates. */
export function useItemCatalogVersion(lang: UiLang): number {
  ensureItemCatalogLoaded(lang);
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
    () => catalogVersion,
    () => catalogVersion,
  );
}

/** Returns the current cached item catalog bundle (pure, synchronous). */
export function getCachedItemCatalog(): ItemCatalogBundle {
  return bundle;
}

/** Injects catalog JSON fixtures synchronously for isolated Node unit tests. */
export function registerItemCatalogDataForTest(fixtures: {
  readonly namedJson?: unknown;
  readonly setsJson?: unknown;
  readonly artifactsJson?: unknown;
  readonly locale?: string;
  readonly l10nDomains?: Readonly<Record<string, unknown>>;
}): void {
  const parsed = parseCoreCatalogs(
    fixtures.namedJson ?? null,
    fixtures.setsJson ?? null,
    fixtures.artifactsJson ?? null,
  );
  bundle = { ...bundle, ...parsed };
  if (fixtures.l10nDomains !== undefined) {
    const loc = fixtures.locale ?? "en";
    for (const [dom, json] of Object.entries(fixtures.l10nDomains)) {
      mergeLocaleOverlay(loc, dom, json);
    }
  }
  notifyCatalogListeners();
}

/** Resets cached catalog state for isolated Node unit tests. */
export function resetItemCatalogForTest(): void {
  coreFetchStarted = false;
  startedLocales.clear();
  bundle = {
    namedById: new Map(),
    setsById: new Map(),
    setIdByPieceId: new Map(),
    basesById: new Map(),
    gradesByRank: new Map(),
    tierPowerScales: [1, 10, 100, 1000, 10000],
    l10nByLocale: new Map(),
  };
  notifyCatalogListeners();
}

function lookupL10nRecord(
  cat: ItemCatalogBundle,
  lang: UiLang,
  domain: string,
  recordId: string,
): CatalogL10nRecord | null {
  const key = normKey(recordId);
  if (key.length === 0) return null;
  const folder = resolveLocaleFolder(lang);
  const direct = cat.l10nByLocale.get(folder)?.get(domain)?.get(key);
  if (direct !== undefined) return direct;
  if (folder !== "en") {
    const enRec = cat.l10nByLocale.get("en")?.get(domain)?.get(key);
    if (enRec !== undefined) return enRec;
  }
  return null;
}

export interface CatalogItemLookupResult {
  readonly named: CatalogNamedItemRaw | null;
  readonly base: CatalogArtifactBaseRaw | null;
  readonly set: CatalogSetRaw | null;
  readonly setL10n: CatalogL10nRecord | null;
  readonly provenance: string | null;
  readonly lore: string | null;
  readonly pieceNames: ReadonlyMap<string, string>;
}

/** Resolves all catalog & L10n enrichment records matching `item`. */
export function lookupItemCatalogEnrichment(
  item: Pick<ItemCardDto, "id" | "template_id" | "kind" | "set_id">,
  lang: UiLang,
  cat: ItemCatalogBundle = bundle,
): CatalogItemLookupResult {
  const tpl = normKey(item.template_id);
  const idKey = normKey(item.id);
  const lookupKey = tpl.length > 0 ? tpl : idKey;
  const hyphenKey = lookupKey.replace(/_/g, "-");
  const underKey = lookupKey.replace(/-/g, "_");

  const named =
    cat.namedById.get(lookupKey) ??
    cat.namedById.get(hyphenKey) ??
    cat.namedById.get(underKey) ??
    null;

  const baseKey = normKey(named?.base ?? (tpl.length > 0 ? tpl : ""));
  const base = cat.basesById.get(baseKey) ?? cat.basesById.get(baseKey.replace(/-/g, "_")) ?? null;

  const setKey =
    normKey(item.set_id) ||
    cat.setIdByPieceId.get(lookupKey) ||
    cat.setIdByPieceId.get(hyphenKey) ||
    cat.setIdByPieceId.get(underKey) ||
    "";
  const set = setKey.length > 0 ? (cat.setsById.get(setKey) ?? null) : null;
  const setL10n = set !== null ? lookupL10nRecord(cat, lang, "items_sets", set.id) : null;

  const kindLow = normKey(item.kind);
  const domainForKind =
    named !== null || kindLow === "artifact_blueprint" || kindLow === "blueprint"
      ? "items_named"
      : kindLow === "cong_phap" || kindLow === "manual"
        ? "items_cong_phap"
        : kindLow === "herb"
          ? "items_herbs"
          : kindLow === "material"
            ? "items_materials"
            : kindLow === "pill"
              ? "items_recipes"
              : kindLow === "treasure" || kindLow === "bao_vat"
                ? "items_treasures"
                : "items_named";

  const recL10n =
    lookupL10nRecord(cat, lang, domainForKind, named?.id ?? lookupKey) ??
    lookupL10nRecord(cat, lang, domainForKind, hyphenKey) ??
    null;

  const provenance =
    recL10n?.provenance?.trim() ||
    setL10n?.name?.trim() ||
    set?.name?.trim() ||
    null;
  const lore =
    recL10n?.lore?.trim() ||
    setL10n?.story?.trim() ||
    set?.story?.trim() ||
    null;

  const pieceNames = new Map<string, string>();
  if (set !== null) {
    for (const pid of set.pieces) {
      const pNorm = normKey(pid);
      const pL10n = lookupL10nRecord(cat, lang, "items_named", pNorm);
      const pNamed = cat.namedById.get(pNorm);
      pieceNames.set(pNorm, pL10n?.name ?? pNamed?.name ?? pid);
    }
  }

  return {
    named,
    base,
    set,
    setL10n,
    provenance,
    lore,
    pieceNames: pieceNames.size > 0 ? pieceNames : EMPTY_MAP,
  };
}
