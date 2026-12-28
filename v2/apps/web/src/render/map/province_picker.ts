/**
 * Zero-raycast CPU spatial picker for the 540x360 province ID grid, place pins,
 * and living traveler clusters.
 */

import type { MapPlacePin, MapTravelerCluster } from "@ttd/bridge-types";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } from "./map_camera.js";
import { isAtTile, placeMarks, type MapPlace } from "./map_place_marks.js";

/** Visual diameters and world-up pixel offsets (`+x` right, `+y` north) matching `map_markers.ts`. */
export const PICK_PLAYER_MEDALLION_PX = 38;
export const PICK_ABODE_MEDALLION_PX = 32;
export const PICK_PLAYER_MEDALLION_OFFSET_PX: readonly [number, number] = [-22, 22];
export const PICK_ABODE_MEDALLION_SAME_TILE_OFFSET_PX: readonly [number, number] = [22, 18];
export const PICK_ABODE_MEDALLION_SOLO_OFFSET_PX: readonly [number, number] = [0, 20];

export interface MapPickResult {
  readonly tileX: number;
  readonly tileY: number;
  readonly provinceId: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
  readonly medallionKind?: "player" | "abode" | null;
}

export interface PlacePickContext {
  readonly fitPx?: number;
  readonly allNames?: boolean;
  readonly playerTile?: readonly [number, number] | null;
  readonly abodeTile?: readonly [number, number] | null;
  readonly emphasizeMonuments?: boolean;
}

export type PickContext = PlacePickContext;

function smoothstep(a: number, b: number, v: number): number {
  const t = Math.min(1, Math.max(0, (v - a) / Math.max(1e-4, b - a)));
  return t * t * (3 - 2 * t);
}

/** O(1) lookup against the `540x360` little-endian `Uint16Array` province ID grid. */
export function pickProvinceId(
  idGrid: Uint16Array | null,
  tileX: number,
  tileY: number,
): number {
  if (idGrid === null) {
    return 0;
  }
  const ix = Math.floor(tileX);
  const iy = Math.floor(tileY);
  if (ix < 0 || ix >= MAP_GRID_WIDTH || iy < 0 || iy >= MAP_GRID_HEIGHT) {
    return 0;
  }
  return idGrid[iy * MAP_GRID_WIDTH + ix] ?? 0;
}

/**
 * Hit-tests upright place icon silhouettes (40-74 px tall, anchored ~90-92% above the base tile,
 * matching v1 `map_view.gd:4690-4695`) before falling back to a `hitRadiusPx` base circle.
 */
export function pickPlacePin(
  places: readonly MapPlacePin[],
  tileX: number,
  tileY: number,
  pxPerTile: number,
  hitRadiusPx = 12,
  ctx: PlacePickContext = {},
): MapPlacePin | null {
  const nearW = smoothstep(6.6, 9.6, pxPerTile);
  const fitPx = ctx.fitPx ?? 1.55;
  const allNames = ctx.allNames ?? false;
  const playerTile = ctx.playerTile ?? null;
  const emphasizeMonuments = ctx.emphasizeMonuments ?? false;

  let bestIcon: MapPlacePin | null = null;
  let bestIconY = -Infinity;
  const seatRank = (kind: string): number => (kind === "great_seat" ? 1 : 0);

  const maxTileDist = hitRadiusPx / Math.max(pxPerTile, 0.25);
  const maxSq = maxTileDist * maxTileDist;
  let best: MapPlacePin | null = null;
  let bestSq = maxSq;

  for (let i = 0; i < places.length; i += 1) {
    const raw = places[i];
    if (raw === undefined) {
      continue;
    }
    const p = raw as MapPlace;
    const dx = tileX - (p.tile[0] + 0.5);
    const dy = tileY - (p.tile[1] + 0.5);
    const dSq = dx * dx + dy * dy;

    const look = placeMarks(p, {
      fitPx,
      allNames,
      isPlayerPlace: isAtTile(p, playerTile),
      emphasizeMonuments,
    });
    if (pxPerTile < look.revealPx) continue;
    const revealAlpha = look.revealPx <= 0.001 ? 1.0 : smoothstep(look.revealPx, look.revealPx + 0.45, pxPerTile);
    if (revealAlpha > 0.15) {
      const dxPx = dx * pxPerTile;
      const dyPx = dy * pxPerTile;
      for (const icon of look.icons) {
        const visAlpha = (icon.farAlpha + (icon.nearAlpha - icon.farAlpha) * nearW) * revealAlpha;
        if (visAlpha <= 0.15) continue;
        const side = icon.farPx + (icon.nearPx - icon.farPx) * nearW;
        if (
          dxPx >= -side * 0.46 &&
          dxPx <= side * 0.46 &&
          dyPx >= -side * icon.anchor &&
          dyPx <= side * (1 - icon.anchor + 0.08)
        ) {
          // Match `map_symbols.ts` painter's order: south-most, then `great_seat`, then higher `id` wins.
          if (
            bestIcon === null ||
            p.tile[1] > bestIconY ||
            (p.tile[1] === bestIconY &&
              (seatRank(p.kind) > seatRank(bestIcon.kind) ||
                (seatRank(p.kind) === seatRank(bestIcon.kind) && raw.id > bestIcon.id)))
          ) {
            bestIcon = raw;
            bestIconY = p.tile[1];
          }
          break;
        }
      }
    }

    if (dSq <= bestSq) {
      bestSq = dSq;
      best = raw;
    }
  }
  return bestIcon ?? best;
}

/** Visual disc radius (CSS px) for watched traveler medallions (`14` base + `2` watched). */
export const WATCHED_TRAVELER_HIT_RADIUS_PX = 16;

/** Returns the closest traveler cluster within `hitRadiusPx` screen pixels (at least `16 px` for watched pins), or `null`. */
export function pickTravelerCluster(
  travelers: readonly MapTravelerCluster[],
  tileX: number,
  tileY: number,
  pxPerTile: number,
  hitRadiusPx = 14,
  repulsedTiles?: readonly (readonly [number, number])[] | null,
): MapTravelerCluster | null {
  const safePx = Math.max(pxPerTile, 0.25);
  const useRepulsed =
    repulsedTiles !== null &&
    repulsedTiles !== undefined &&
    repulsedTiles.length === travelers.length;
  let best: MapTravelerCluster | null = null;
  let bestSq = Infinity;
  for (let i = 0; i < travelers.length; i += 1) {
    const tr = travelers[i];
    if (tr === undefined) {
      continue;
    }
    const effRadiusPx = tr.has_watched
      ? Math.max(hitRadiusPx, WATCHED_TRAVELER_HIT_RADIUS_PX)
      : hitRadiusPx;
    const maxTileDist = effRadiusPx / safePx;
    const rep = useRepulsed ? repulsedTiles[i] : undefined;
    const cx = rep !== undefined ? rep[0] : tr.tile[0] + 0.5;
    const cy = rep !== undefined ? rep[1] : tr.tile[1] + 0.5;
    const dx = cx - tileX;
    const dy = cy - tileY;
    const dSq = dx * dx + dy * dy;
    if (dSq <= maxTileDist * maxTileDist && dSq <= bestSq) {
      bestSq = dSq;
      best = tr;
    }
  }
  return best;
}

/**
 * Hit-tests the screen-constant Player (38 px) and Abode (32 px) map medallions
 * matching `map_markers.ts` `uOffsetPx` (`+x` right, `+y` north/up => screen `y - offsetY`).
 */
export function pickMedallionKind(
  tileX: number,
  tileY: number,
  pxPerTile: number,
  playerTile?: readonly [number, number] | null,
  abodeTile?: readonly [number, number] | null,
): "player" | "abode" | null {
  const safePx = Math.max(pxPerTile, 0.25);
  if (playerTile != null) {
    const dxPx = (tileX - (playerTile[0] + 0.5)) * safePx - PICK_PLAYER_MEDALLION_OFFSET_PX[0];
    const dyPx = (tileY - (playerTile[1] + 0.5)) * safePx + PICK_PLAYER_MEDALLION_OFFSET_PX[1];
    const r = PICK_PLAYER_MEDALLION_PX * 0.5;
    if (dxPx * dxPx + dyPx * dyPx <= r * r) {
      return "player";
    }
  }
  if (abodeTile != null) {
    const sameTile =
      playerTile != null && playerTile[0] === abodeTile[0] && playerTile[1] === abodeTile[1];
    const off = sameTile
      ? PICK_ABODE_MEDALLION_SAME_TILE_OFFSET_PX
      : PICK_ABODE_MEDALLION_SOLO_OFFSET_PX;
    const dxPx = (tileX - (abodeTile[0] + 0.5)) * safePx - off[0];
    const dyPx = (tileY - (abodeTile[1] + 0.5)) * safePx + off[1];
    const r = PICK_ABODE_MEDALLION_PX * 0.5;
    if (dxPx * dxPx + dyPx * dyPx <= r * r) {
      return "abode";
    }
  }
  return null;
}

/** Performs combined O(1) province + place + traveler + medallion picking at a tile coordinate. */
export function pickMapEntity(
  idGrid: Uint16Array | null,
  places: readonly MapPlacePin[],
  travelers: readonly MapTravelerCluster[],
  tileX: number,
  tileY: number,
  pxPerTile: number,
  ctx?: PlacePickContext,
  repulsedTiles?: readonly (readonly [number, number])[] | null,
): MapPickResult {
  const medallionKind = pickMedallionKind(
    tileX,
    tileY,
    pxPerTile,
    ctx?.playerTile ?? null,
    ctx?.abodeTile ?? null,
  );
  const rawProvinceId = pickProvinceId(idGrid, tileX, tileY);
  const traveler = pickTravelerCluster(travelers, tileX, tileY, pxPerTile, 14, repulsedTiles);
  const rawPlace = pickPlacePin(places, tileX, tileY, pxPerTile, 12, ctx);
  // Prevent an overhanging upright seat spire from hijacking an unrelated traveler north of its base tile.
  let place = rawPlace;
  if (traveler !== null && rawPlace !== null && traveler.place_id !== rawPlace.id) {
    const baseRadius = 12 / Math.max(pxPerTile, 0.25);
    const useRepulsed =
      repulsedTiles !== null &&
      repulsedTiles !== undefined &&
      repulsedTiles.length === travelers.length;
    const tIdx = travelers.indexOf(traveler);
    const rep = useRepulsed && tIdx >= 0 ? repulsedTiles[tIdx] : undefined;
    const tx = rep !== undefined ? rep[0] : traveler.tile[0] + 0.5;
    const ty = rep !== undefined ? rep[1] : traveler.tile[1] + 0.5;
    const tDistSq = (tileX - tx) ** 2 + (tileY - ty) ** 2;
    const pDistSq = (tileX - (rawPlace.tile[0] + 0.5)) ** 2 + (tileY - (rawPlace.tile[1] + 0.5)) ** 2;
    if (pDistSq > baseRadius * baseRadius || tDistSq < pDistSq) {
      place = null;
    }
  }
  // Upright Great Seat silhouettes overhang north and repulsed traveler pins may sit over a neighbor tile;
  // resolve province from the hit place's or traveler's own tile before falling back to the cursor tile.
  const travelerProvinceId =
    traveler !== null
      ? pickProvinceId(idGrid, traveler.tile[0] + 0.5, traveler.tile[1] + 0.5)
      : 0;
  const provinceId =
    place !== null
      ? (place.province_id !== null && place.province_id > 0
          ? place.province_id
          : pickProvinceId(idGrid, place.tile[0] + 0.5, place.tile[1] + 0.5))
      : traveler !== null
        ? (travelerProvinceId > 0 ? travelerProvinceId : rawProvinceId)
        : rawProvinceId;
  return {
    tileX,
    tileY,
    provinceId,
    place,
    traveler,
    medallionKind,
  };
}
