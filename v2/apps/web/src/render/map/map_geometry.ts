/**
 * Geometry builders for the 705-province map, allocating strictly via `ResourceScope`.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import type { BorderPolyline } from "./map_assets.js";
import { borderKind, buildBorderBuffers } from "./map_border_lines.js";
import {
  MAP_WORLD_HEIGHT,
  MAP_WORLD_WIDTH,
} from "./map_camera.js";

/**
 * Builds the oversized edge-to-edge terrain + ocean quad covering `[-1.5W..+2.5W]`
 * so the pale Song ink-wash sea fills every viewport aspect ratio and pan margin cleanly.
 * `TERRAIN_VERT` derives tile coordinates from the world position, so no UVs are needed.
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
  const indices = new Uint16Array([0, 1, 2, 0, 2, 3]);
  geom.setAttribute("position", new THREE.BufferAttribute(positions, 3));
  geom.setIndex(new THREE.BufferAttribute(indices, 1));
  return geom;
}

/** Builds a unit quad centred on the origin (`-0.5..0.5`, UV `0..1`). */
export function createUnitQuadGeometry(scope: ResourceScope): THREE.BufferGeometry {
  const geom = scope.createBufferGeometry();
  geom.setAttribute(
    "position",
    new THREE.BufferAttribute(new Float32Array([-0.5, -0.5, 0, 0.5, -0.5, 0, 0.5, 0.5, 0, -0.5, 0.5, 0]), 3),
  );
  geom.setAttribute("uv", new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2));
  geom.setIndex([0, 1, 2, 0, 2, 3]);
  return geom;
}

/** Builds the traveler ring quad with per-instance colour, pulse phase, and scale. */
export function createMarkerQuadGeometry(
  scope: ResourceScope,
  halfSize: number,
  maxInstances: number,
): { readonly geometry: THREE.BufferGeometry; readonly colors: Float32Array; readonly scales: Float32Array } {
  const geometry = createUnitQuadGeometry(scope);
  geometry.scale(halfSize * 2, halfSize * 2, 1);
  const colors = new Float32Array(maxInstances * 3);
  const phases = new Float32Array(maxInstances);
  const scales = new Float32Array(maxInstances).fill(1);
  for (let i = 0; i < maxInstances; i += 1) phases[i] = (i * 0.61803398875) % 1;
  geometry.setAttribute("aColor", new THREE.InstancedBufferAttribute(colors, 3));
  geometry.setAttribute("aPhase", new THREE.InstancedBufferAttribute(phases, 1));
  geometry.setAttribute("aScale", new THREE.InstancedBufferAttribute(scales, 1));
  return { geometry, colors, scales };
}

/** Uploads all border lines as one ribbon geometry. */
export function createBorderLinesGeometry(
  scope: ResourceScope,
  lines: readonly BorderPolyline[],
  regionByProvId: ReadonlyMap<number, number>,
  slotByProvId: ReadonlyMap<number, number>,
  holderByProvId?: ReadonlyMap<number, string>,
): THREE.BufferGeometry {
  const b = buildBorderBuffers(lines, lines.map((l) => borderKind(l, regionByProvId, slotByProvId, holderByProvId)));
  const geom = scope.createBufferGeometry();
  geom.setAttribute("position", new THREE.BufferAttribute(b.positions, 3));
  geom.setAttribute("aNormal", new THREE.BufferAttribute(b.normals, 2));
  geom.setAttribute("aArcSide", new THREE.BufferAttribute(b.arcSides, 2));
  geom.setAttribute("aKind", new THREE.BufferAttribute(b.kinds, 1));
  geom.setIndex(new THREE.BufferAttribute(b.indices, 1));
  return geom;
}

/** Reclassifies the lines after land changes hands; avoids allocating full buffers when no line changed kind. */
export function updateBorderKinds(
  geometry: THREE.BufferGeometry,
  lines: readonly BorderPolyline[],
  regionByProvId: ReadonlyMap<number, number>,
  slotByProvId: ReadonlyMap<number, number>,
  holderByProvId?: ReadonlyMap<number, string>,
): void {
  const kind = geometry.getAttribute("aKind");
  const normal = geometry.getAttribute("aNormal");
  if (!(kind instanceof THREE.BufferAttribute) || !(normal instanceof THREE.BufferAttribute)) return;
  const nextKinds = lines.map((l) => borderKind(l, regionByProvId, slotByProvId, holderByProvId));
  let vOff = 0;
  let changed = false;
  for (let l = 0; l < lines.length; l += 1) {
    const line = lines[l];
    if (line === undefined) continue;
    let ptsCount = 0;
    let lastX = Number.NaN;
    let lastY = Number.NaN;
    for (let i = 0; i + 1 < line.points.length; i += 2) {
      const x = line.points[i] ?? 0;
      const y = line.points[i + 1] ?? 0;
      if (Math.hypot(x - lastX, y - lastY) <= 1e-6) continue;
      ptsCount += 1;
      lastX = x;
      lastY = y;
    }
    if (ptsCount < 2) continue;
    const expected = nextKinds[l] ?? 1;
    if (kind.array[vOff] !== expected) {
      changed = true;
      break;
    }
    vOff += ptsCount * 2;
  }
  if (!changed) return;
  const b = buildBorderBuffers(lines, nextKinds);
  kind.copyArray(b.kinds);
  normal.copyArray(b.normals);
  kind.needsUpdate = true;
  normal.needsUpdate = true;
}
