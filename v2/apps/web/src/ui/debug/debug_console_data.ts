/**
 * Lazy cached JSON loaders for the v2 Debug Console with clean DI override for Node tests.
 *
 * Loads `/assets/data/combat_library.json`, `/assets/data/tribulation_bosses.json`,
 * `/assets/data/vfx_recipes.json`, and `/assets/fighters/fighters.json`.
 */

export interface CombatLibraryArt {
  readonly id: string;
  readonly name: string;
  readonly element: string;
  readonly kind: string;
  readonly group: string;
  readonly tags: readonly string[];
  readonly cooldown: number;
  readonly cost_share: number;
}

export interface CombatLibraryData {
  readonly arts: Readonly<Record<string, CombatLibraryArt>>;
}

export interface TribulationBossArtRef {
  readonly lib?: string;
}

export interface TribulationBossDef {
  readonly id: string;
  readonly name: string;
  readonly lore?: string | undefined;
  readonly tactical_note?: string | undefined;
  readonly main_kind?: string | undefined;
  readonly steps?: readonly string[] | undefined;
  readonly build?: {
    readonly arts?: readonly TribulationBossArtRef[] | undefined;
    readonly purity?: Readonly<Record<string, number>> | undefined;
  } | undefined;
}

export interface TribulationBossesData {
  readonly bosses: readonly TribulationBossDef[];
}

export interface DebugVfxArtEntry {
  readonly tier?: number;
  readonly group?: string;
  readonly element?: string;
  readonly archetype?: string;
  readonly duration_ms?: number;
  readonly cast_role?: string;
  readonly signature?: {
    readonly path_style?: string;
    readonly prop_id?: string;
    readonly support_rig?: string;
    readonly impact_flipbook?: string;
    readonly heal_flipbook?: string;
    readonly impact_style?: string;
  };
}

export interface DebugVfxWardEntry {
  readonly element?: string;
  readonly style?: string;
}

export interface DebugVfxRecipesData {
  readonly arts: Readonly<Record<string, DebugVfxArtEntry>>;
  readonly wards: Readonly<Record<string, DebugVfxWardEntry>>;
  readonly talismans: Readonly<Record<string, DebugVfxArtEntry>>;
  readonly special: Readonly<Record<string, DebugVfxArtEntry>>;
  readonly tribulation_bosses: Readonly<Record<string, Readonly<Record<string, unknown>>>>;
}

export interface DebugFighterManifestEntry {
  readonly facing?: string;
  readonly painted?: Readonly<Record<string, unknown>>;
  readonly chibi?: Readonly<Record<string, unknown>>;
}

export interface DebugBossManifestEntry {
  readonly kind?: string;
  readonly element?: string;
  readonly lord_tex?: string;
  readonly storm_tex?: string;
}

export interface DebugFightersManifestData {
  readonly fighters: Readonly<Record<string, DebugFighterManifestEntry>>;
  readonly bosses: Readonly<Record<string, DebugBossManifestEntry>>;
}

export interface DebugConsoleBundle {
  readonly combatLibrary: CombatLibraryData;
  readonly tribulationBosses: TribulationBossesData;
  readonly vfxRecipes: DebugVfxRecipesData;
  readonly fighters: DebugFightersManifestData;
  readonly artIds: readonly string[];
  readonly wardIds: readonly string[];
  readonly talismanIds: readonly string[];
  readonly fighterKeys: readonly string[];
  readonly beastKeys: readonly string[];
  readonly tribulationBossKeys: readonly string[];
  readonly tribulationDefsById: Readonly<Record<string, TribulationBossDef>>;
}

export type DebugJsonFetcher = (url: string) => Promise<unknown>;

export const COMBAT_LIBRARY_URL = "/assets/data/combat_library.json";
export const TRIBULATION_BOSSES_URL = "/assets/data/tribulation_bosses.json";
export const VFX_RECIPES_URL = "/assets/data/vfx_recipes.json";
export const FIGHTERS_MANIFEST_URL = "/assets/fighters/fighters.json";
export const EVENTS_TEMPLATES_URL = "/assets/data/events_templates.json";
export const EVENTS_STORIES_URL = "/assets/data/events_stories.json";
export const WORLD_PROVINCES_URL = "/assets/data/world_provinces.json";
export const ITEM_CATALOG_URLS: readonly string[] = [
  "/assets/data/items_herbs.json",
  "/assets/data/items_materials.json",
  "/assets/data/items_treasures.json",
  "/assets/data/items_artifacts.json",
  "/assets/data/items_recipes.json",
  "/assets/data/crafting_talismans.json",
];

export interface DebugPlaceCatalogEntry {
  readonly placeId: string;
  readonly provinceId: string;
  readonly name: string;
  readonly provinceName: string;
}

let customFetcher: DebugJsonFetcher | null = null;
let cachedCombatLibrary: Promise<CombatLibraryData> | null = null;
let cachedTribulationBosses: Promise<TribulationBossesData> | null = null;
let cachedVfxRecipes: Promise<DebugVfxRecipesData> | null = null;
let cachedFightersManifest: Promise<DebugFightersManifestData> | null = null;
let cachedEventIds: Promise<readonly string[]> | null = null;
let cachedItemIds: Promise<readonly string[]> | null = null;
let cachedPlaces: Promise<readonly DebugPlaceCatalogEntry[]> | null = null;

/** Overrides the underlying JSON fetcher (for zero-network Node unit tests). */
export function setDebugJsonFetcherForTest(fn: DebugJsonFetcher | null): void {
  customFetcher = fn;
  resetDebugConsoleDataCache();
}

/** Clears all lazy JSON caches (for tests or hot reload). */
export function resetDebugConsoleDataCache(): void {
  cachedCombatLibrary = null;
  cachedTribulationBosses = null;
  cachedVfxRecipes = null;
  cachedFightersManifest = null;
  cachedEventIds = null;
  cachedItemIds = null;
  cachedPlaces = null;
}

async function fetchJson(url: string): Promise<unknown> {
  if (customFetcher !== null) {
    return customFetcher(url);
  }
  const res = await fetch(url);
  if (!res.ok) {
    throw new Error(`HTTP ${res.status} loading ${url}`);
  }
  return res.json();
}

function asRecord(v: unknown): Record<string, unknown> | null {
  return typeof v === "object" && v !== null && !Array.isArray(v)
    ? (v as Record<string, unknown>)
    : null;
}

function asStr(v: unknown, fallback = ""): string {
  return typeof v === "string" ? v : fallback;
}

function asNum(v: unknown, fallback = 0): number {
  return typeof v === "number" && Number.isFinite(v) ? v : fallback;
}

/** Normalizes English combat element slugs into canonical Living Fighters spirit-root slugs. */
export function toLivingElementSlug(raw: string): string {
  switch (raw.trim().toLowerCase()) {
    case "fire":
    case "hoa":
      return "hoa";
    case "wood":
    case "moc":
      return "moc";
    case "water":
    case "thuy":
      return "thuy";
    case "earth":
    case "tho":
      return "tho";
    case "metal":
    case "kim":
      return "kim";
    case "ice":
    case "bang":
      return "bang";
    case "wind":
    case "phong":
      return "phong";
    case "thunder":
    case "lightning":
    case "loi":
      return "loi";
    case "soul":
    case "hon":
      return "hon";
    case "chaos":
    case "dark":
    case "am":
      return "am";
    default:
      return "kim";
  }
}

/** Loads and caches `/assets/data/combat_library.json`. */
export function loadCombatLibrary(): Promise<CombatLibraryData> {
  if (cachedCombatLibrary !== null) return cachedCombatLibrary;
  cachedCombatLibrary = fetchJson(COMBAT_LIBRARY_URL)
    .then((raw): CombatLibraryData => {
      const root = asRecord(raw);
      const artsRaw = asRecord(root?.["arts"]);
      const arts: Record<string, CombatLibraryArt> = {};
      if (artsRaw !== null) {
        for (const [id, entry] of Object.entries(artsRaw)) {
          const rec = asRecord(entry);
          if (rec === null) continue;
          const tagsRaw = Array.isArray(rec["tags"])
            ? rec["tags"].filter((t): t is string => typeof t === "string")
            : [];
          arts[id] = {
            id: asStr(rec["id"], id),
            name: asStr(rec["name"], id),
            element: asStr(rec["element"], "phys"),
            kind: asStr(rec["kind"], "elem"),
            group: asStr(rec["group"], ""),
            tags: tagsRaw,
            cooldown: asNum(rec["cooldown"], 2.5),
            cost_share: asNum(rec["cost_share"], 0.04),
          };
        }
      }
      return { arts };
    })
    .catch(() => ({ arts: {} }));
  return cachedCombatLibrary;
}

/** Loads and caches `/assets/data/tribulation_bosses.json`. */
export function loadTribulationBosses(): Promise<TribulationBossesData> {
  if (cachedTribulationBosses !== null) return cachedTribulationBosses;
  cachedTribulationBosses = fetchJson(TRIBULATION_BOSSES_URL)
    .then((raw): TribulationBossesData => {
      const root = asRecord(raw);
      const rawList = Array.isArray(root?.["bosses"]) ? root["bosses"] : [];
      const bosses: TribulationBossDef[] = [];
      for (const item of rawList) {
        const rec = asRecord(item);
        if (rec === null) continue;
        const id = asStr(rec["id"]);
        if (id.length === 0) continue;
        const buildRec = asRecord(rec["build"]);
        const artsList = Array.isArray(buildRec?.["arts"])
          ? buildRec["arts"]
              .map((a) => asRecord(a))
              .filter((a): a is Record<string, unknown> => a !== null)
              .map((a) => ({ lib: asStr(a["lib"]) }))
              .filter((a) => a.lib.length > 0)
          : undefined;
        const purityRec = asRecord(buildRec?.["purity"]);
        const purity: Record<string, number> = {};
        if (purityRec !== null) {
          for (const [k, v] of Object.entries(purityRec)) {
            if (typeof v === "number" && Number.isFinite(v)) purity[k] = v;
          }
        }
        bosses.push({
          id,
          name: asStr(rec["name"], id),
          lore: asStr(rec["lore"]),
          tactical_note: asStr(rec["tactical_note"]),
          main_kind: asStr(rec["main_kind"], "body"),
          steps: Array.isArray(rec["steps"])
            ? rec["steps"].filter((s): s is string => typeof s === "string")
            : undefined,
          build: { arts: artsList, purity },
        });
      }
      return { bosses };
    })
    .catch(() => ({ bosses: [] }));
  return cachedTribulationBosses;
}

/** Loads and caches `/assets/data/vfx_recipes.json`. */
export function loadVfxRecipesData(): Promise<DebugVfxRecipesData> {
  if (cachedVfxRecipes !== null) return cachedVfxRecipes;
  cachedVfxRecipes = fetchJson(VFX_RECIPES_URL)
    .then((raw): DebugVfxRecipesData => {
      const root = asRecord(raw);
      const arts = (asRecord(root?.["arts"]) ?? {}) as Record<string, DebugVfxArtEntry>;
      const wards = (asRecord(root?.["wards"]) ?? {}) as Record<string, DebugVfxWardEntry>;
      const talismans = (asRecord(root?.["talismans"]) ?? {}) as Record<string, DebugVfxArtEntry>;
      const special = (asRecord(root?.["special"]) ?? {}) as Record<string, DebugVfxArtEntry>;
      const tribulation_bosses = (asRecord(root?.["tribulation_bosses"]) ?? {}) as Record<
        string,
        Record<string, unknown>
      >;
      return { arts, wards, talismans, special, tribulation_bosses };
    })
    .catch(() => ({ arts: {}, wards: {}, talismans: {}, special: {}, tribulation_bosses: {} }));
  return cachedVfxRecipes;
}

/** Loads and caches `/assets/fighters/fighters.json`. */
export function loadFightersManifest(): Promise<DebugFightersManifestData> {
  if (cachedFightersManifest !== null) return cachedFightersManifest;
  cachedFightersManifest = fetchJson(FIGHTERS_MANIFEST_URL)
    .then((raw): DebugFightersManifestData => {
      const root = asRecord(raw);
      const fighters = (asRecord(root?.["fighters"]) ?? {}) as Record<
        string,
        DebugFighterManifestEntry
      >;
      const bosses = (asRecord(root?.["bosses"]) ?? {}) as Record<string, DebugBossManifestEntry>;
      return { fighters, bosses };
    })
    .catch(() => ({ fighters: {}, bosses: {} }));
  return cachedFightersManifest;
}

/** Loads all 4 debug data assets in parallel and builds sorted lookup indexes. */
export async function loadDebugConsoleBundle(): Promise<DebugConsoleBundle> {
  const [combatLibrary, tribulationBosses, vfxRecipes, fighters] = await Promise.all([
    loadCombatLibrary(),
    loadTribulationBosses(),
    loadVfxRecipesData(),
    loadFightersManifest(),
  ]);

  const artIds = Object.keys(vfxRecipes.arts).sort();
  const wardIds = Object.keys(vfxRecipes.wards).sort();
  const talismanIds = Object.keys(vfxRecipes.talismans).sort();
  const fighterKeys = Object.keys(fighters.fighters).sort();
  const beastKeys = Object.entries(fighters.bosses)
    .filter(([, b]) => (b.kind ?? "").toLowerCase() === "beast")
    .map(([k]) => k)
    .sort();
  const tribulationBossKeys = Object.entries(fighters.bosses)
    .filter(([, b]) => (b.kind ?? "").toLowerCase() === "tribulation")
    .map(([k]) => k)
    .sort();

  const tribulationDefsById: Record<string, TribulationBossDef> = {};
  for (const def of tribulationBosses.bosses) {
    tribulationDefsById[def.id.toLowerCase()] = def;
  }

  return {
    combatLibrary,
    tribulationBosses,
    vfxRecipes,
    fighters,
    artIds,
    wardIds,
    talismanIds,
    fighterKeys,
    beastKeys,
    tribulationBossKeys,
    tribulationDefsById,
  };
}

/** Lazily loads event/story IDs from `events_templates.json` and `events_stories.json` for `event list`. */
export function loadEventTemplateIds(): Promise<readonly string[]> {
  if (cachedEventIds !== null) return cachedEventIds;
  cachedEventIds = Promise.all([
    fetchJson(EVENTS_TEMPLATES_URL).catch(() => null),
    fetchJson(EVENTS_STORIES_URL).catch(() => null),
  ]).then(([tplRaw, storiesRaw]) => {
    const ids = new Set<string>();
    const collect = (raw: unknown): void => {
      const root = asRecord(raw);
      if (root === null) return;
      for (const bucket of ["templates", "events", "stories"]) {
        const val = root[bucket];
        if (Array.isArray(val)) {
          for (const item of val) {
            const rec = asRecord(item);
            const id = asStr(rec?.["id"]);
            if (id.length > 0) ids.add(id);
          }
        } else {
          const map = asRecord(val);
          if (map !== null) {
            for (const k of Object.keys(map)) {
              if (k.length > 0) ids.add(k);
            }
          }
        }
      }
    };
    collect(tplRaw);
    collect(storiesRaw);
    return Array.from(ids).sort();
  });
  return cachedEventIds;
}

/** Lazily loads full item template IDs across herbs, materials, treasures, artifacts, recipes, and talismans. */
export function loadItemCatalogIds(): Promise<readonly string[]> {
  if (cachedItemIds !== null) return cachedItemIds;
  cachedItemIds = Promise.all(
    ITEM_CATALOG_URLS.map((u) => fetchJson(u).catch(() => null)),
  ).then((docs) => {
    const ids = new Set<string>();
    const collectFrom = (node: unknown): void => {
      if (Array.isArray(node)) {
        for (const item of node) {
          const rec = asRecord(item);
          const id = asStr(rec?.["id"]);
          if (id.length > 0) ids.add(id);
        }
        return;
      }
      const rec = asRecord(node);
      if (rec === null) return;
      for (const [k, v] of Object.entries(rec)) {
        if (k.startsWith("_") || k === "schema_version" || k === "version") continue;
        if (Array.isArray(v)) {
          collectFrom(v);
        } else {
          const sub = asRecord(v);
          if (sub !== null) {
            const subId = asStr(sub["id"]);
            if (subId.length > 0) ids.add(subId);
            else if (
              k === "herbs" || k === "pills" || k === "materials" || k === "treasures" ||
              k === "artifacts" || k === "patterns" || k === "recipes" || k === "templates" || k === "items"
            ) {
              for (const [entryKey, entryVal] of Object.entries(sub)) {
                const entryRec = asRecord(entryVal);
                const eid = asStr(entryRec?.["id"], entryKey);
                if (eid.length > 0 && !eid.startsWith("_")) ids.add(eid);
              }
            }
          }
        }
      }
    };
    for (const doc of docs) collectFrom(doc);
    return Array.from(ids).sort();
  });
  return cachedItemIds;
}

/** Lazily loads all places from `/assets/data/world_provinces.json` for `tp list [query]` and `tp <place_name>`. */
export function loadPlaceCatalogEntries(): Promise<readonly DebugPlaceCatalogEntry[]> {
  if (cachedPlaces !== null) return cachedPlaces;
  cachedPlaces = fetchJson(WORLD_PROVINCES_URL)
    .then((raw) => {
      const root = asRecord(raw);
      const provs = Array.isArray(root?.["provinces"]) ? root["provinces"] : [];
      const out: DebugPlaceCatalogEntry[] = [];
      for (const pItem of provs) {
        const pRec = asRecord(pItem);
        if (pRec === null) continue;
        const provNum = asNum(pRec["id"], 0);
        if (provNum <= 0) continue;
        const provinceId = `v${Math.trunc(provNum)}`;
        const provinceName = asStr(pRec["name"], provinceId);
        const places = Array.isArray(pRec["places"]) ? pRec["places"] : [];
        for (const lItem of places) {
          const lRec = asRecord(lItem);
          if (lRec === null) continue;
          const lNum = asNum(lRec["id"], 0);
          if (lNum <= 0) continue;
          out.push({
            placeId: `l${Math.trunc(lNum)}`,
            provinceId,
            name: asStr(lRec["name"], `Place ${Math.trunc(lNum)}`),
            provinceName,
          });
        }
      }
      return out;
    })
    .catch(() => []);
  return cachedPlaces;
}
