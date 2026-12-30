/**
 * Draw order of every campaign-map layer.
 *
 * All map meshes lie on the plane `z = 0` so there is zero perspective parallax drift while
 * panning. `terrainChunk` renders BEFORE `terrain` using clip-space Early-Z (`depthWrite: true`
 * on chunks, `depthTest: true` on base terrain) to eliminate 2x `TERRAIN_FRAG` overdraw on
 * chunk-covered pixels; all overlay layers above terrain keep `depthTest` and `depthWrite` off.
 */
export const MAP_RENDER_ORDER = {
  terrainChunk: -1,
  terrain: 0,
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
