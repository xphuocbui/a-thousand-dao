/**
 * Draw order of every campaign-map layer.
 *
 * All map meshes lie on the plane `z = 0`: any height above it would shift under the perspective
 * camera and drift away from the terrain and labels while panning. Stacking is therefore decided
 * only by `renderOrder`, with `depthTest` and `depthWrite` off on every material.
 */
export const MAP_RENDER_ORDER = {
  terrain: 0,
  terrainChunk: 1,
  elementSprites: 2,
  sparkles: 3,
  ribbons: 4,
  borders: 5,
  diamonds: 6,
  symbols: 7,
  mist: 8,
  cranes: 9,
  travelers: 10,
  abode: 11,
  player: 12,
} as const;
