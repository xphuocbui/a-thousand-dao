/**
 * Read-only static lore, Han-name, biome-share, and continent-place-art atlas
 * hydrated lazily from `/assets/data/world_provinces.json` + l10n overlay.
 *
 * Strictly visual & encyclopedic metadata ONLY — NEVER overrides live `SimHost`
 * simulation statistics (population, tax, infra, qi, danger, owners, etc.).
 */

import { useEffect, useState } from "react";
import type { PlaceDetailView, ProvinceDetailView, ProvinceListView, ProvinceRow } from "@ttd/bridge-types";
import { fold } from "../../l10n/text_norm.js";
import { PLACE_ART_COUNT, resolvePlaceArt } from "../components/asset_resolvers.js";
import { fetchWindowView } from "../components/window_runtime.js";
import { humanizeSlug, uiText, type UiLang } from "../components/panel_styles.js";
import type { PlacesLedgerRow } from "./places_ledger_model.js";

/** Canonical 20 continent region names matching `assets/data/world_continent.json`. */
export const STATIC_REGION_NAMES: Readonly<Record<number, string>> = {
  1: "Lãnh Nguyệt Lâm",
  2: "Tuyết Hỏa Giác",
  3: "Thanh Loan Lĩnh",
  4: "Thâm Tùng Hải",
  5: "Cửu Khúc Xuyên",
  6: "Dao Quang Lĩnh",
  7: "Ngọc Hồ Sơn",
  8: "Cô Yên Mạc",
  9: "Hàn Sương Châu",
  10: "Cô Vụ Đảo",
  11: "Trường Thiên Nguyên",
  12: "Thu Thủy Loan",
  13: "Ngư Ca Xuyên",
  14: "Thiên Tuyền Nguyên",
  15: "Ngọc Hành Sơn",
  16: "Thê Ngô Lĩnh",
  17: "Triêu Dương Nguyên",
  18: "Tiêu Vũ Lâm",
  19: "Kinh Trập Sơn",
  20: "Đan Huyệt Châu",
};

export interface StaticPlaceMeta {
  readonly id: number;
  readonly placeKey: string;
  readonly provinceId: string;
  readonly provinceNum: number;
  readonly provinceName: string;
  readonly regionId: number;
  readonly regionName: string;
  readonly name: string;
  readonly nameHan: string;
  readonly kind: string;
  readonly tile: readonly [number, number] | null;
  readonly gloss: string;
}

export interface StaticProvinceMeta {
  readonly id: number;
  readonly provinceId: string;
  readonly key: string;
  readonly regionId: number;
  readonly regionName: string;
  readonly seatKind: string;
  readonly seatPlace: number | null;
  readonly name: string;
  readonly nameHan: string;
  readonly gloss: string;
  readonly lore: string;
  readonly land: Readonly<Record<string, number>>;
  readonly places: readonly StaticPlaceMeta[];
}

export interface StaticProvinceAtlas {
  readonly byProvinceNum: ReadonlyMap<number, StaticProvinceMeta>;
  readonly byPlaceNum: ReadonlyMap<number, StaticPlaceMeta>;
  readonly allPlaces: readonly StaticPlaceMeta[];
}

interface RawPlaceEntry {
  readonly id?: number;
  readonly name?: string;
  readonly name_han?: string;
  readonly kind?: string;
  readonly tile?: readonly [number, number];
  readonly gloss?: string;
}

interface RawProvinceEntry {
  readonly id?: number;
  readonly key?: string;
  readonly region?: number;
  readonly seat_kind?: string;
  readonly seat_place?: number;
  readonly name?: string;
  readonly name_han?: string;
  readonly gloss?: string;
  readonly lore?: string;
  readonly land?: Readonly<Record<string, number>>;
  readonly places?: readonly RawPlaceEntry[];
}

interface RawL10nRecord {
  readonly name?: string;
  readonly name_han?: string;
  readonly gloss?: string;
  readonly lore?: string;
}

const EMPTY_ATLAS: StaticProvinceAtlas = {
  byProvinceNum: new Map(),
  byPlaceNum: new Map(),
  allPlaces: [],
};

const atlasCache = new Map<string, StaticProvinceAtlas>();
const atlasPending = new Map<string, Promise<StaticProvinceAtlas>>();

function l10nCodeFor(lang: UiLang): "en" | "vi" | "zh_CN" {
  if (lang === "vi") return "vi";
  if (lang === "zh_CN") return "zh_CN";
  return "en";
}

/** Parses numeric ID from `"v12"` / `"l34"` / `"12"`. */
export function parseNumericEntityId(raw: string | null | undefined): number | null {
  if (raw === null || raw === undefined) return null;
  const m = raw.trim().match(/(\d+)$/);
  if (m === null || m[1] === undefined) return null;
  const n = Number.parseInt(m[1], 10);
  return Number.isFinite(n) && n > 0 ? n : null;
}

/** Loads and caches static visual/lore metadata from `/assets/data/world_provinces.json`. */
export async function loadStaticProvinceAtlas(lang: UiLang = "en"): Promise<StaticProvinceAtlas> {
  const code = l10nCodeFor(lang);
  const hit = atlasCache.get(code);
  if (hit !== undefined) return hit;
  const inflight = atlasPending.get(code);
  if (inflight !== undefined) return inflight;

  const task = (async (): Promise<StaticProvinceAtlas> => {
    if (typeof fetch !== "function") {
      return EMPTY_ATLAS;
    }
    try {
      const [baseResp, l10nResp] = await Promise.all([
        fetch("/assets/data/world_provinces.json"),
        fetch(`/assets/data/l10n/${code}/world_provinces.json`).catch(() => null),
      ]);
      if (!baseResp.ok) return EMPTY_ATLAS;
      const baseJson = (await baseResp.json()) as { readonly provinces?: readonly RawProvinceEntry[] };
      const l10nRecords: Readonly<Record<string, RawL10nRecord>> =
        l10nResp !== null && l10nResp.ok
          ? (((await l10nResp.json()) as { readonly records?: Readonly<Record<string, RawL10nRecord>> }).records ?? {})
          : {};

      const byProvinceNum = new Map<number, StaticProvinceMeta>();
      const byPlaceNum = new Map<number, StaticPlaceMeta>();
      const allPlaces: StaticPlaceMeta[] = [];

      for (const raw of baseJson.provinces ?? []) {
        const provNum = typeof raw.id === "number" && raw.id > 0 ? Math.trunc(raw.id) : 0;
        if (provNum <= 0) continue;
        const provKey = typeof raw.key === "string" ? raw.key : `prov_${provNum}`;
        const l10n = l10nRecords[provKey];
        const regionId = typeof raw.region === "number" ? Math.trunc(raw.region) : 0;
        const regionName = STATIC_REGION_NAMES[regionId] ?? `Region ${regionId}`;
        const provName = (l10n?.name ?? raw.name ?? `Province ${provNum}`).trim();
        const provinceId = `v${provNum}`;
        const seatPlace = typeof raw.seat_place === "number" && raw.seat_place > 0 ? Math.trunc(raw.seat_place) : null;

        const places: StaticPlaceMeta[] = [];
        for (const rp of raw.places ?? []) {
          const pid = typeof rp.id === "number" && rp.id > 0 ? Math.trunc(rp.id) : 0;
          if (pid <= 0) continue;
          const tile: readonly [number, number] | null =
            Array.isArray(rp.tile) && rp.tile.length >= 2 && typeof rp.tile[0] === "number" && typeof rp.tile[1] === "number"
              ? [rp.tile[0], rp.tile[1]]
              : null;
          const pm: StaticPlaceMeta = {
            id: pid,
            placeKey: `l${pid}`,
            provinceId,
            provinceNum: provNum,
            provinceName: provName,
            regionId,
            regionName,
            name: (rp.name ?? `Place ${pid}`).trim(),
            nameHan: (rp.name_han ?? "").trim(),
            kind: (rp.kind ?? "village").trim(),
            tile,
            gloss: (rp.gloss ?? "").trim(),
          };
          places.push(pm);
          byPlaceNum.set(pid, pm);
          allPlaces.push(pm);
        }

        byProvinceNum.set(provNum, {
          id: provNum,
          provinceId,
          key: provKey,
          regionId,
          regionName,
          seatKind: (raw.seat_kind ?? "").trim(),
          seatPlace,
          name: provName,
          nameHan: (l10n?.name_han ?? raw.name_han ?? "").trim(),
          gloss: (l10n?.gloss ?? raw.gloss ?? "").trim(),
          lore: (l10n?.lore ?? raw.lore ?? "").trim(),
          land: raw.land ?? {},
          places,
        });
      }

      const built: StaticProvinceAtlas = { byProvinceNum, byPlaceNum, allPlaces };
      atlasCache.set(code, built);
      return built;
    } catch {
      return EMPTY_ATLAS;
    } finally {
      atlasPending.delete(code);
    }
  })();

  atlasPending.set(code, task);
  return task;
}

/** Reads the cached static atlas synchronously if already loaded. */
export function getCachedStaticProvinceAtlas(lang: UiLang = "en"): StaticProvinceAtlas | null {
  return atlasCache.get(l10nCodeFor(lang)) ?? null;
}

/** React hook hydrating the read-only static province atlas once per locale. */
export function useStaticProvinceAtlas(lang: UiLang): StaticProvinceAtlas | null {
  const [atlas, setAtlas] = useState<StaticProvinceAtlas | null>(() => getCachedStaticProvinceAtlas(lang));

  useEffect(() => {
    const cached = getCachedStaticProvinceAtlas(lang);
    if (cached !== null) {
      setAtlas(cached);
      return;
    }
    let cancelled = false;
    void loadStaticProvinceAtlas(lang).then((loaded) => {
      if (!cancelled && loaded.byProvinceNum.size > 0) {
        setAtlas(loaded);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [lang]);

  return atlas;
}

/** Looks up static province lore/Han/land metadata by `"v1"` or numeric ID. */
export function getStaticProvinceMeta(
  atlas: StaticProvinceAtlas | null,
  provId: string | number | null | undefined,
): StaticProvinceMeta | null {
  if (atlas === null || provId === null || provId === undefined) return null;
  const num = typeof provId === "number" ? Math.trunc(provId) : parseNumericEntityId(provId);
  if (num === null) return null;
  return atlas.byProvinceNum.get(num) ?? null;
}

/**
 * Resolves exact v1 continent place painting `/assets/art/places/<cid>.webp`
 * using static province seat / place name matching before falling back to `resolvePlaceArt`.
 */
export function getStaticPlaceArtUrl(
  atlas: StaticProvinceAtlas | null,
  provId: string | number | null | undefined,
  placeId: string | null | undefined,
  placeName: string | null | undefined,
  placeKind: string | null | undefined,
): string {
  const provMeta = getStaticProvinceMeta(atlas, provId);
  if (provMeta !== null) {
    if (placeName !== null && placeName !== undefined && placeName.trim().length > 0) {
      const needle = fold(placeName);
      const byName = provMeta.places.find((p) => fold(p.name) === needle);
      if (byName !== undefined && byName.id >= 1 && byName.id <= PLACE_ART_COUNT) {
        return `/assets/art/places/${byName.id}.webp`;
      }
    }
    if (provMeta.seatPlace !== null && provMeta.seatPlace >= 1 && provMeta.seatPlace <= PLACE_ART_COUNT) {
      if (placeId === null || placeId === undefined || placeId.trim().length === 0 || provMeta.places.length <= 1) {
        return `/assets/art/places/${provMeta.seatPlace}.webp`;
      }
    }
  }
  return resolvePlaceArt(placeId ?? "l1", placeKind ?? null, null);
}

/** Localizes a terrain biome key from `world_provinces.json` `land` shares. */
export function formatBiomeLabel(biomeSlug: string, lang: UiLang): string {
  const k = biomeSlug.trim().toLowerCase();
  const table: Readonly<Record<string, readonly [string, string, string]>> = {
    badlands: ["Badlands", "Đất cằn", "恶地"],
    steppe: ["Steppe", "Thảo nguyên khô", "干草原"],
    high_mountain: ["High Mountain", "Cao sơn", "高山"],
    temperate_forest: ["Temperate Forest", "Rừng ôn đới", "温带森林"],
    bamboo_forest: ["Bamboo Forest", "Rừng trúc", "竹林"],
    grassland: ["Grassland", "Đồng cỏ", "草原"],
    desert: ["Desert", "Sa mạc", "沙漠"],
    salt_flats: ["Salt Flats", "Đầm muối", "盐碱滩"],
    swamp: ["Swamp", "Đầm lầy", "沼泽"],
    mangrove: ["Mangrove", "Rừng ngập mặn", "红树林"],
    jungle: ["Jungle", "Rừng rậm", "丛林"],
    highland: ["Highland", "Cao nguyên", "高原"],
    karst: ["Karst", "Núi đá vôi", "喀斯特"],
    volcano: ["Volcano", "Núi lửa", "火山"],
    tundra: ["Tundra", "Đài nguyên", "冻原"],
    glacier: ["Glacier", "Băng hà", "冰川"],
    miasma: ["Miasma", "Chướng khí", "瘴气林"],
    lake: ["Lake", "Hồ nước", "湖泊"],
    sea: ["Sea", "Biển", "海域"],
  };
  const entry = table[k];
  if (entry !== undefined) {
    return uiText(lang, entry[0], entry[1], entry[2]);
  }
  return humanizeSlug(biomeSlug);
}

let cachedProvRev = -1;
let cachedProvLang = "";
let cachedProvinces: readonly ProvinceRow[] = [];

/** Returns cached live `ProvinceRow[]` if revision and locale match. */
export function getCachedLiveProvinces(revision: number, lang: string): readonly ProvinceRow[] | null {
  if (cachedProvRev === revision && cachedProvLang === lang && cachedProvinces.length > 0) {
    return cachedProvinces;
  }
  return null;
}

/** Fetches all live `ProvinceRow` pages in bounded parallel batches (4 at a time), cached per `(revision, lang)`. */
export async function fetchAllLiveProvinces(revision: number, lang: string): Promise<readonly ProvinceRow[]> {
  const limit = 200;
  const first = await fetchWindowView<ProvinceListView & { readonly kind: "province_list" }>({
    kind: "province_list",
    offset: 0,
    limit,
  });
  const collected: ProvinceRow[] = [...first.rows];
  const total = Math.min(first.total, 2000);
  const offsets: number[] = [];
  for (let off = first.rows.length; off < total; off += limit) offsets.push(off);
  for (let i = 0; i < offsets.length; i += 4) {
    const batch = offsets.slice(i, i + 4);
    const pages = await Promise.all(
      batch.map((offset) =>
        fetchWindowView<ProvinceListView & { readonly kind: "province_list" }>({
          kind: "province_list",
          offset,
          limit,
        }),
      ),
    );
    for (const p of pages) collected.push(...p.rows);
  }
  cachedProvRev = revision;
  cachedProvLang = lang;
  cachedProvinces = collected;
  return collected;
}

type PlacesLedgerDraft = Omit<PlacesLedgerRow, "foldedHaystack">;

const haystackCache = new Map<string, { readonly raw: string; readonly folded: string }>();

/** Folds a row's searchable text once, reusing the result until that text changes. */
function foldedHaystackFor(row: PlacesLedgerDraft): string {
  const raw = `${row.name} ${row.kind} ${row.regionName} ${row.provinceName} ${row.holderName ?? ""} ${row.placeId}`;
  const hit = haystackCache.get(row.placeId);
  if (hit !== undefined && hit.raw === raw) return hit.folded;
  const folded = fold(raw);
  haystackCache.set(row.placeId, { raw, folded });
  return folded;
}

/** Merges static `world_provinces.json` places with live `SimHost` province/place views (live always wins). */
export function buildPlacesLedgerRows(params: {
  readonly staticAtlas: StaticProvinceAtlas | null;
  readonly allProvinces: readonly ProvinceRow[];
  readonly activeProv: ProvinceDetailView | null;
  readonly activeProvId: string;
  readonly detail: PlaceDetailView | null;
  readonly playerLocId: string | null;
}): readonly PlacesLedgerRow[] {
  const { staticAtlas, allProvinces, activeProv, activeProvId, detail, playerLocId } = params;
  const liveProvMap = new Map<string, ProvinceRow>();
  for (const pr of allProvinces) liveProvMap.set(pr.id.toLowerCase(), pr);

  const rowMap = new Map<string, PlacesLedgerDraft>();
  if (staticAtlas !== null) {
    for (const sp of staticAtlas.allPlaces) {
      const lp = liveProvMap.get(sp.provinceId);
      rowMap.set(sp.placeKey, {
        placeId: sp.placeKey,
        provinceId: sp.provinceId,
        provinceName: lp?.name ?? sp.provinceName,
        regionId: lp?.region_id ?? `r${sp.regionId}`,
        regionName: sp.regionName,
        name: sp.name,
        kind: sp.kind,
        artUrl: `/assets/art/places/${sp.id}.webp`,
        tile: sp.tile,
        qiDensity: lp !== undefined && lp.qi > 0 ? lp.qi : null,
        danger: null,
        hasMarket: sp.kind.toLowerCase().includes("market") || sp.kind.toLowerCase().includes("city"),
        isHere: playerLocId !== null && playerLocId.toLowerCase() === sp.placeKey,
        holderName: lp?.owner_sect_name ?? null,
        residentCount: null,
        development: lp !== undefined ? lp.tax_base : null,
      });
    }
  }

  if (activeProv !== null) {
    const provNum = parseNumericEntityId(activeProv.province_id);
    for (const pl of activeProv.places) {
      const key = pl.id.toLowerCase();
      const prev = rowMap.get(key);
      rowMap.set(key, {
        placeId: key,
        provinceId: activeProv.province_id,
        provinceName: activeProv.name,
        regionId: activeProv.region_id,
        regionName: activeProv.region_name || prev?.regionName || activeProv.region_id,
        name: pl.name,
        kind: pl.kind,
        artUrl: getStaticPlaceArtUrl(staticAtlas, provNum, pl.id, pl.name, pl.kind),
        tile: pl.tile,
        qiDensity: pl.density > 0 ? pl.density : null,
        danger: pl.danger,
        hasMarket: pl.has_market,
        isHere: playerLocId !== null && playerLocId.toLowerCase() === key,
        holderName: activeProv.owner_sect_name,
        residentCount: prev?.residentCount ?? null,
        // Same metric as `ProvinceRow`, or the open province sorts on a different scale.
        development: activeProv.tax_base,
      });
    }
  }

  if (detail !== null) {
    const key = detail.place_id.toLowerCase();
    const prev = rowMap.get(key);
    const provinceId = detail.province_id ?? prev?.provinceId ?? activeProvId;
    rowMap.set(key, {
      placeId: key,
      provinceId,
      provinceName: prev?.provinceName ?? activeProv?.name ?? "",
      regionId: detail.region_id ?? prev?.regionId ?? "",
      regionName: prev?.regionName ?? activeProv?.region_name ?? detail.region_id ?? "",
      name: detail.name,
      kind: detail.place_kind,
      artUrl: prev?.artUrl ?? resolvePlaceArt(detail.place_id, detail.place_kind, null),
      tile: detail.tile,
      qiDensity: detail.qi_density > 0 ? detail.qi_density : null,
      danger: detail.danger,
      hasMarket: detail.has_market,
      isHere: playerLocId !== null && playerLocId.toLowerCase() === key,
      holderName: detail.owner_sect_name ?? prev?.holderName ?? null,
      residentCount: detail.resident_count,
      development: prev?.development ?? liveProvMap.get(provinceId.toLowerCase())?.tax_base ?? null,
    });
  }

  return Array.from(rowMap.values(), (row) => ({ ...row, foldedHaystack: foldedHaystackFor(row) }));
}
