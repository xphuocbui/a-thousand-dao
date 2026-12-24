/**
 * Zero-raycast CPU spatial picker for the 540x360 province ID grid, place pins,
 * and living traveler clusters.
 */

import type { MapPlacePin, MapTravelerCluster } from "@ttd/bridge-types";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } from "./map_camera.js";

export interface MapPickResult {
  readonly tileX: number;
  readonly tileY: number;
  readonly provinceId: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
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

/** Returns the closest place pin within `hitRadiusPx` screen pixels, or `null`. */
export function pickPlacePin(
  places: readonly MapPlacePin[],
  tileX: number,
  tileY: number,
  pxPerTile: number,
  hitRadiusPx = 12,
): MapPlacePin | null {
  const maxTileDist = hitRadiusPx / Math.max(pxPerTile, 0.25);
  const maxSq = maxTileDist * maxTileDist;
  let best: MapPlacePin | null = null;
  let bestSq = maxSq;
  for (let i = 0; i < places.length; i += 1) {
    const p = places[i];
    if (p === undefined) {
      continue;
    }
    const dx = p.tile[0] - tileX;
    const dy = p.tile[1] - tileY;
    const dSq = dx * dx + dy * dy;
    if (dSq <= bestSq) {
      bestSq = dSq;
      best = p;
    }
  }
  return best;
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
    const dx = tr.tile[0] - tileX;
    const dy = tr.tile[1] - tileY;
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
): MapPickResult {
  const provinceId = pickProvinceId(idGrid, tileX, tileY);
  const traveler = pickTravelerCluster(travelers, tileX, tileY, pxPerTile, 14);
  const place = traveler === null ? pickPlacePin(places, tileX, tileY, pxPerTile, 12) : null;
  return {
    tileX,
    tileY,
    provinceId,
    place,
    traveler,
  };
}
