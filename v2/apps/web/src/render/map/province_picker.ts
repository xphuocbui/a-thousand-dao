/**
 * Zero-raycast CPU spatial picker for the 540x360 province ID grid, place pins,
 * and living traveler clusters.
 */

import type { MapPlacePin, MapTravelerCluster } from "@ttd/bridge-types";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } from "./map_camera.js";
import { isAtTile, placeMarks, type MapPlace } from "./map_place_marks.js";

export interface MapPickResult {
  readonly tileX: number;
  readonly tileY: number;
  readonly provinceId: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
}

export interface PlacePickContext {
  readonly fitPx?: number;
  readonly allNames?: boolean;
  readonly playerTile?: readonly [number, number] | null;
  readonly emphasizeMonuments?: boolean;
}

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

/** Returns the closest traveler cluster within `hitRadiusPx` screen pixels, or `null`. */
export function pickTravelerCluster(
  travelers: readonly MapTravelerCluster[],
  tileX: number,
  tileY: number,
  pxPerTile: number,
  hitRadiusPx = 14,
): MapTravelerCluster | null {
  const maxTileDist = hitRadiusPx / Math.max(pxPerTile, 0.25);
  const maxSq = maxTileDist * maxTileDist;
  let best: MapTravelerCluster | null = null;
  let bestSq = maxSq;
  for (let i = 0; i < travelers.length; i += 1) {
    const tr = travelers[i];
    if (tr === undefined) {
      continue;
    }
    const dx = tr.tile[0] + 0.5 - tileX;
    const dy = tr.tile[1] + 0.5 - tileY;
    const dSq = dx * dx + dy * dy;
    if (dSq <= bestSq) {
      bestSq = dSq;
      best = tr;
    }
  }
  return best;
}

/** Performs combined O(1) province + place + traveler picking at a tile coordinate. */
export function pickMapEntity(
  idGrid: Uint16Array | null,
  places: readonly MapPlacePin[],
  travelers: readonly MapTravelerCluster[],
  tileX: number,
  tileY: number,
  pxPerTile: number,
  ctx?: PlacePickContext,
): MapPickResult {
  const rawProvinceId = pickProvinceId(idGrid, tileX, tileY);
  const traveler = pickTravelerCluster(travelers, tileX, tileY, pxPerTile, 14);
  const rawPlace = pickPlacePin(places, tileX, tileY, pxPerTile, 12, ctx);
  // Prevent an overhanging upright seat spire from hijacking an unrelated traveler north of its base tile.
  let place = rawPlace;
  if (traveler !== null && rawPlace !== null && traveler.place_id !== rawPlace.id) {
    const baseRadius = 12 / Math.max(pxPerTile, 0.25);
    const tDistSq = (tileX - (traveler.tile[0] + 0.5)) ** 2 + (tileY - (traveler.tile[1] + 0.5)) ** 2;
    const pDistSq = (tileX - (rawPlace.tile[0] + 0.5)) ** 2 + (tileY - (rawPlace.tile[1] + 0.5)) ** 2;
    if (pDistSq > baseRadius * baseRadius || tDistSq < pDistSq) {
      place = null;
    }
  }
  // Upright Great Seat silhouettes overhang north; resolve province from the hit place's or coastal traveler's own tile.
  const provinceId =
    place !== null
      ? (place.province_id !== null && place.province_id > 0
          ? place.province_id
          : pickProvinceId(idGrid, place.tile[0] + 0.5, place.tile[1] + 0.5))
      : traveler !== null && rawProvinceId === 0
        ? pickProvinceId(idGrid, traveler.tile[0] + 0.5, traveler.tile[1] + 0.5)
        : rawProvinceId;
  return {
    tileX,
    tileY,
    provinceId,
    place,
    traveler,
  };
}
