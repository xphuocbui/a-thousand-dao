/**
 * Geometry builders for the 705-province map, allocating strictly via `ResourceScope`.
 */

import * as THREE from "three";
import type { MapProvinceCell } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import type { BorderPolyline } from "./map_assets.js";
import {
  MAP_WORLD_HEIGHT,
  MAP_WORLD_SCALE,
  MAP_WORLD_WIDTH,
  tileToWorld,
} from "./map_camera.js";

/**
 * Builds the oversized edge-to-edge terrain + ocean quad covering `[-1.5W..+2.5W]`
 * so the pale Song ink-wash sea fills every viewport aspect ratio and pan margin cleanly
 * while UV `[0..1]` remains locked to the `540x360` continent grid.
 */
export function createTerrainQuadGeometry(scope: ResourceScope): THREE.BufferGeometry {
  const geom = scope.createBufferGeometry();
  const hw = MAP_WORLD_WIDTH * 0.5;
  const hh = MAP_WORLD_HEIGHT * 0.5;
  const padX = MAP_WORLD_WIDTH * 1.5;
  const padY = MAP_WORLD_HEIGHT * 1.5;
  const positions = new Float32Array([
    -hw - padX, -hh - padY, 0,
     hw + padX, -hh - padY, 0,
     hw + padX,  hh + padY, 0,
    -hw - padX,  hh + padY, 0,
  ]);
  const uvs = new Float32Array([
    -1.5, -1.5,
     2.5, -1.5,
     2.5,  2.5,
    -1.5,  2.5,
  ]);
  const indices = new Uint16Array([0, 1, 2, 0, 2, 3]);
  geom.setAttribute("position", new THREE.BufferAttribute(positions, 3));
  geom.setAttribute("uv", new THREE.BufferAttribute(uvs, 2));
  geom.setIndex(new THREE.BufferAttribute(indices, 1));
  return geom;
}

/** Builds the reusable unit quad for instanced province, place, traveler, and beacon markers. */
export function createMarkerQuadGeometry(
  scope: ResourceScope,
  halfSize: number,
  maxInstances: number,
): {
  readonly geometry: THREE.BufferGeometry;
  readonly colors: Float32Array;
  readonly phases: Float32Array;
  readonly scales: Float32Array;
} {
  const geometry = scope.createBufferGeometry();
  const positions = new Float32Array([
    -halfSize, -halfSize, 0,
     halfSize, -halfSize, 0,
     halfSize,  halfSize, 0,
    -halfSize,  halfSize, 0,
  ]);
  const uvs = new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]);
  const indices = new Uint16Array([0, 1, 2, 0, 2, 3]);
  geometry.setAttribute("position", new THREE.BufferAttribute(positions, 3));
  geometry.setAttribute("uv", new THREE.BufferAttribute(uvs, 2));
  geometry.setIndex(new THREE.BufferAttribute(indices, 1));

  const colors = new Float32Array(maxInstances * 3);
  const phases = new Float32Array(maxInstances);
  const scales = new Float32Array(maxInstances);
  for (let i = 0; i < maxInstances; i += 1) {
    phases[i] = (i * 0.61803398875) % 1;
    scales[i] = 1.0;
  }
  geometry.setAttribute("aColor", new THREE.InstancedBufferAttribute(colors, 3));
  geometry.setAttribute("aPhase", new THREE.InstancedBufferAttribute(phases, 1));
  geometry.setAttribute("aScale", new THREE.InstancedBufferAttribute(scales, 1));
  return { geometry, colors, phases, scales };
}

/**
 * Extrudes the 1,770 continent border polylines into a single static `BufferGeometry`.
 * Kind classification: `0` = region dashed, `1` = province dash-dot, `2` = holder bold solid.
 */
export function createBorderLinesGeometry(
  scope: ResourceScope,
  lines: readonly BorderPolyline[],
  regionByProvId: ReadonlyMap<number, number>,
  ownerByProvId: ReadonlyMap<number, string | null>,
): THREE.BufferGeometry {
  let segmentCount = 0;
  for (let i = 0; i < lines.length; i += 1) {
    const pts = lines[i]?.points;
    if (pts !== undefined && pts.length >= 4) {
      segmentCount += Math.floor(pts.length / 2) - 1;
    }
  }

  const vertCount = segmentCount * 4;
  const idxCount = segmentCount * 6;
  const positions = new Float32Array(vertCount * 3);
  const normals = new Float32Array(vertCount * 2);
  const arcSides = new Float32Array(vertCount * 2);
  const kinds = new Float32Array(vertCount);
  const indices = new Uint32Array(idxCount);

  let vCursor = 0;
  let iCursor = 0;

  for (let l = 0; l < lines.length; l += 1) {
    const line = lines[l];
    if (line === undefined || line.points.length < 4) {
      continue;
    }
    const pts = line.points;
    const regA = regionByProvId.get(line.a) ?? 0;
    const regB = regionByProvId.get(line.b) ?? 0;
    const ownA = ownerByProvId.get(line.a) ?? null;
    const ownB = ownerByProvId.get(line.b) ?? null;

    let kind = 1.0; // province dash-dot
    if (ownA !== ownB && (ownA !== null || ownB !== null)) {
      kind = 2.0; // holder solid bold border
    } else if (regA !== regB && regA > 0 && regB > 0) {
      kind = 0.0; // region dashed border
    }

    let arc = 0;
    const countPts = Math.floor(pts.length / 2);
    for (let p = 0; p < countPts - 1; p += 1) {
      const axTile = pts[p * 2] ?? 0;
      const ayTile = pts[p * 2 + 1] ?? 0;
      const bxTile = pts[(p + 1) * 2] ?? 0;
      const byTile = pts[(p + 1) * 2 + 1] ?? 0;
      const dxTile = bxTile - axTile;
      const dyTile = byTile - ayTile;
      const segLen = Math.hypot(dxTile, dyTile);
      if (segLen <= 1e-6) {
        continue;
      }

      const [ax, ay] = tileToWorld(axTile, ayTile);
      const [bx, by] = tileToWorld(bxTile, byTile);
      const wdx = bx - ax;
      const wdy = by - ay;
      const wlen = Math.hypot(wdx, wdy) || MAP_WORLD_SCALE;
      const nx = -wdy / wlen;
      const ny = wdx / wlen;

      const base = vCursor;
      const writeVert = (x: number, y: number, a: number, side: number): void => {
        positions[vCursor * 3] = x;
        positions[vCursor * 3 + 1] = y;
        positions[vCursor * 3 + 2] = 0.025;
        normals[vCursor * 2] = nx;
        normals[vCursor * 2 + 1] = ny;
        arcSides[vCursor * 2] = a;
        arcSides[vCursor * 2 + 1] = side;
        kinds[vCursor] = kind;
        vCursor += 1;
      };

      writeVert(ax, ay, arc, -1);
      writeVert(ax, ay, arc, 1);
      writeVert(bx, by, arc + segLen, 1);
      writeVert(bx, by, arc + segLen, -1);

      indices[iCursor] = base;
      indices[iCursor + 1] = base + 2;
      indices[iCursor + 2] = base + 1;
      indices[iCursor + 3] = base;
      indices[iCursor + 4] = base + 3;
      indices[iCursor + 5] = base + 2;
      iCursor += 6;
      arc += segLen;
    }
  }

  const geom = scope.createBufferGeometry();
  geom.setAttribute("position", new THREE.BufferAttribute(positions.subarray(0, vCursor * 3), 3));
  geom.setAttribute("aNormal", new THREE.BufferAttribute(normals.subarray(0, vCursor * 2), 2));
  geom.setAttribute("aArcSide", new THREE.BufferAttribute(arcSides.subarray(0, vCursor * 2), 2));
  geom.setAttribute("aKind", new THREE.BufferAttribute(kinds.subarray(0, vCursor), 1));
  geom.setIndex(new THREE.BufferAttribute(indices.subarray(0, iCursor), 1));
  return geom;
}

/** Updates only the `aKind` attribute on an existing border geometry when sect ownership changes. */
export function updateBorderKinds(
  geometry: THREE.BufferGeometry | null,
  lines: readonly BorderPolyline[],
  regionByProvId: ReadonlyMap<number, number>,
  provinces: readonly MapProvinceCell[],
): void {
  if (geometry === null) {
    return;
  }
  const attr = geometry.getAttribute("aKind");
  if (!(attr instanceof THREE.BufferAttribute)) {
    return;
  }
  const ownerByProv = new Map<number, string | null>();
  for (let i = 0; i < provinces.length; i += 1) {
    const p = provinces[i];
    if (p !== undefined) {
      ownerByProv.set(p.id, p.owner_sect_id);
    }
  }

  const kinds = attr.array as Float32Array;
  let vCursor = 0;
  for (let l = 0; l < lines.length; l += 1) {
    const line = lines[l];
    if (line === undefined || line.points.length < 4) {
      continue;
    }
    const pts = line.points;
    const regA = regionByProvId.get(line.a) ?? 0;
    const regB = regionByProvId.get(line.b) ?? 0;
    const ownA = ownerByProv.get(line.a) ?? null;
    const ownB = ownerByProv.get(line.b) ?? null;
    let kind = 1.0;
    if (ownA !== ownB && (ownA !== null || ownB !== null)) {
      kind = 2.0;
    } else if (regA !== regB && regA > 0 && regB > 0) {
      kind = 0.0;
    }
    const countPts = Math.floor(pts.length / 2);
    for (let p = 0; p < countPts - 1; p += 1) {
      const segLen = Math.hypot(
        (pts[(p + 1) * 2] ?? 0) - (pts[p * 2] ?? 0),
        (pts[(p + 1) * 2 + 1] ?? 0) - (pts[p * 2 + 1] ?? 0),
      );
      if (segLen <= 1e-6) {
        continue;
      }
      if (vCursor + 3 < kinds.length) {
        kinds[vCursor] = kind;
        kinds[vCursor + 1] = kind;
        kinds[vCursor + 2] = kind;
        kinds[vCursor + 3] = kind;
      }
      vCursor += 4;
    }
  }
  attr.needsUpdate = true;
}
