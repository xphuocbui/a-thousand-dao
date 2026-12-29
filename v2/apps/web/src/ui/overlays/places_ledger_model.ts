/**
 * Pure Places ledger model: row shape, category buckets, search filter and v1 sort orders.
 */

export type PlacesCategoryFilter = "all" | "seats" | "towns" | "markets" | "natural";
export type PlacesSortMode = "default" | "distance" | "qi" | "development" | "danger";

export interface PlacesLedgerRow {
  readonly placeId: string;
  readonly provinceId: string;
  readonly provinceName: string;
  readonly regionId: string;
  readonly regionName: string;
  readonly name: string;
  readonly kind: string;
  readonly artUrl: string;
  readonly tile: readonly [number, number] | null;
  readonly qiDensity: number | null;
  readonly danger: number | null;
  readonly hasMarket: boolean;
  readonly isHere: boolean;
  readonly holderName: string | null;
  readonly residentCount: number | null;
  /** Owning province production (`tax_base`), the metric behind the map's Development lens. */
  readonly development: number | null;
  /** Diacritic-folded search text, precomputed when the dataset is built. */
  readonly foldedHaystack: string;
}

/** Classifies a place kind into v1's 4 filter buckets (`seats`, `towns`, `markets`, `natural`). */
export function classifyPlaceCategory(kind: string, hasMarket: boolean): Exclude<PlacesCategoryFilter, "all"> {
  const k = kind.toLowerCase();
  if (k.includes("seat") || k.includes("sect") || k.includes("hall") || k.includes("capital")) {
    return "seats";
  }
  if (hasMarket || k.includes("market")) {
    return "markets";
  }
  if (k.includes("city") || k.includes("town") || k.includes("village") || k.includes("port") || k.includes("fort")) {
    return "towns";
  }
  return "natural";
}

/** Returns true when a row matches the selected category tab. */
export function matchesPlaceCategory(row: PlacesLedgerRow, filter: PlacesCategoryFilter): boolean {
  if (filter === "all") return true;
  if (filter === "markets") return row.hasMarket || row.kind.toLowerCase().includes("market");
  return classifyPlaceCategory(row.kind, row.hasMarket) === filter;
}

/** Filters by category tab and an already-folded query; never folds row text. */
export function filterLedgerRows(
  rows: readonly PlacesLedgerRow[],
  filter: PlacesCategoryFilter,
  foldedQuery: string,
): PlacesLedgerRow[] {
  return rows.filter(
    (row) => matchesPlaceCategory(row, filter) && (foldedQuery.length === 0 || row.foldedHaystack.includes(foldedQuery)),
  );
}

function tileDistanceSq(
  a: readonly [number, number] | null,
  b: readonly [number, number] | null,
): number {
  if (a === null || b === null) return Number.POSITIVE_INFINITY;
  const dx = a[0] - b[0];
  const dy = a[1] - b[1];
  return dx * dx + dy * dy;
}

/** Sorts ledger rows matching v1 `PlacesSortOption` (`default|distance|qi|development|danger`). */
export function sortLedgerRows(
  rows: readonly PlacesLedgerRow[],
  sortMode: PlacesSortMode,
  playerTile: readonly [number, number] | null,
): PlacesLedgerRow[] {
  const copy = [...rows];
  copy.sort((a, b) => {
    if (sortMode === "default") {
      if (a.isHere !== b.isHere) return a.isHere ? -1 : 1;
      const regCmp = a.regionName.localeCompare(b.regionName);
      if (regCmp !== 0) return regCmp;
      return a.name.localeCompare(b.name);
    }
    if (sortMode === "distance") {
      const da = tileDistanceSq(a.tile, playerTile);
      const db = tileDistanceSq(b.tile, playerTile);
      if (da !== db) return da - db;
      return a.name.localeCompare(b.name);
    }
    if (sortMode === "qi") {
      const qa = a.qiDensity ?? -1;
      const qb = b.qiDensity ?? -1;
      if (qa !== qb) return qb - qa;
      return a.name.localeCompare(b.name);
    }
    if (sortMode === "development") {
      const da = a.development ?? -1;
      const db = b.development ?? -1;
      if (da !== db) return db - da;
      // Places of one province tie on development: richer qi first (v1).
      const qa = a.qiDensity ?? -1;
      const qb = b.qiDensity ?? -1;
      if (qa !== qb) return qb - qa;
      return a.name.localeCompare(b.name) || a.placeId.localeCompare(b.placeId);
    }
    // Safest first, richer qi among equals (v1 `places_panel.gd`); unknown danger last.
    const na = a.danger ?? Number.POSITIVE_INFINITY;
    const nb = b.danger ?? Number.POSITIVE_INFINITY;
    if (na !== nb) return na - nb;
    const qa = a.qiDensity ?? -1;
    const qb = b.qiDensity ?? -1;
    if (qa !== qb) return qb - qa;
    return a.name.localeCompare(b.name) || a.placeId.localeCompare(b.placeId);
  });
  return copy;
}

/** Category tabs in display order. */
export const FILTER_TABS: ReadonlyArray<{ readonly id: PlacesCategoryFilter; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "seats", en: "Seats", vi: "Tông môn", zh: "宗治" },
  { id: "towns", en: "Towns", vi: "Thành trấn", zh: "城镇" },
  { id: "markets", en: "Markets", vi: "Phường thị", zh: "坊市" },
  { id: "natural", en: "Natural", vi: "Linh cảnh", zh: "灵境" },
];

/** Sort modes in display order. */
export const SORT_OPTIONS: ReadonlyArray<{ readonly id: PlacesSortMode; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: "default", en: "Default", vi: "Mặc định", zh: "默认" },
  { id: "distance", en: "Distance", vi: "Khoảng cách", zh: "距离" },
  { id: "qi", en: "Qi", vi: "Linh khí", zh: "灵气" },
  { id: "development", en: "Development", vi: "Phát triển", zh: "发展" },
  { id: "danger", en: "Danger", vi: "Nguy hiểm", zh: "危险" },
];
