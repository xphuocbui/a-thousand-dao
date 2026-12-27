/**
 * Screen-space extruded Bezier trade corridor ribbons, regional hub selector (`<= 12` hubs),
 * and `"xx.xk LT"` hub badge projection matching v1 `alive_layer.gd` & `03_map_economy_trade.png`.
 *
 * Strictly zero raw hex or CSS color function literals; all GPU resources owned by caller's scope.
 */

import type { MapProvinceCell } from "@ttd/bridge-types";
import { computeMapRightRailClearancePx, type MapCameraController } from "./map_camera.js";
import type { MapFloatingLabel } from "./map_label_layout.js";
import type { TradeHubNode, TradeRouteCorridor } from "./map_trade_routes.js";

/** Regional trade hub medallion cap matching v1 `03_map_economy_trade.png` (`<= 12` large brass medallions). */
export const MAX_REGIONAL_HUBS = 12;

type NormRgb = readonly [number, number, number];

const RIBBON_TONE = {
  caravanBase: [0.839, 0.620, 0.212] as NormRgb,
  caravanCrest: [0.973, 0.871, 0.580] as NormRgb,
  caravanGlow: [0.960, 0.780, 0.340] as NormRgb,
  caravanBaseCb: [0.902, 0.624, 0.000] as NormRgb,
  caravanCrestCb: [1.000, 0.902, 0.440] as NormRgb,
  caravanGlowCb: [0.950, 0.760, 0.200] as NormRgb,
  arrayBase: [0.204, 0.831, 0.776] as NormRgb,
  arrayCrest: [0.722, 1.000, 0.957] as NormRgb,
  arrayGlow: [0.320, 0.880, 0.840] as NormRgb,
  arrayBaseCb: [0.220, 0.740, 0.980] as NormRgb,
  arrayCrestCb: [0.760, 0.950, 1.000] as NormRgb,
  arrayGlowCb: [0.340, 0.820, 1.000] as NormRgb,
} as const;

/** Screen-space Bezier corridor quad ribbon shader (glow + dark ink casing + luminous core). */
export const TRADE_RIBBON_VERT = /* glsl */ `
  attribute vec2 aNormal;
  attribute float aSide;
  attribute float aCoreHalfPx;
  attribute vec3 aColor;
  attribute vec3 aGlowColor;

  uniform vec2 uViewport;

  varying float vOffsetPx;
  varying float vCoreHalfPx;
  varying vec3 vColor;
  varying vec3 vGlowColor;

  void main() {
    float outerHalfPx = aCoreHalfPx + 2.4;
    vec4 clipPos = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    clipPos.xy += aNormal * aSide * outerHalfPx * 2.0 / max(uViewport, vec2(1.0)) * clipPos.w;
    gl_Position = clipPos;
    vOffsetPx = aSide * outerHalfPx;
    vCoreHalfPx = aCoreHalfPx;
    vColor = aColor;
    vGlowColor = aGlowColor;
  }
`;

export const TRADE_RIBBON_FRAG = /* glsl */ `
  uniform float uOpacity;

  varying float vOffsetPx;
  varying float vCoreHalfPx;
  varying vec3 vColor;
  varying vec3 vGlowColor;

  const vec3 INK = vec3(0.12, 0.08, 0.05);

  void main() {
    float d = abs(vOffsetPx);
    float coreEdge = vCoreHalfPx;
    float inkEdge = vCoreHalfPx + 0.95;
    float glowEdge = vCoreHalfPx + 2.35;

    float glowMask = (1.0 - smoothstep(inkEdge, glowEdge, d)) * 0.42;
    float inkMask = 1.0 - smoothstep(inkEdge - 0.35, inkEdge + 0.35, d);
    float coreMask = 1.0 - smoothstep(coreEdge - 0.35, coreEdge + 0.35, d);

    vec3 col = vGlowColor;
    float alpha = glowMask;
    if (inkMask > 0.001) {
      col = mix(col, INK, inkMask);
      alpha = max(alpha, inkMask * 0.86);
    }
    if (coreMask > 0.001) {
      col = mix(col, vColor, coreMask);
      alpha = max(alpha, coreMask * 0.96);
    }
    alpha *= uOpacity;
    if (alpha <= 0.01) discard;
    gl_FragColor = vec4(col, clamp(alpha, 0.0, 1.0));
  }
`;

export interface TradeRibbonBuffers {
  readonly positions: Float32Array;
  readonly normals: Float32Array;
  readonly sides: Float32Array;
  readonly coreHalves: Float32Array;
  readonly colors: Float32Array;
  readonly glowColors: Float32Array;
  readonly indices: Uint32Array;
}

/** Allocates reusable fixed-capacity ribbon vertex/index arrays for `maxCorridors` curves. */
export function allocateTradeRibbonBuffers(maxCorridors: number, segmentsPerCorridor: number): TradeRibbonBuffers {
  const vertsPerCorridor = (segmentsPerCorridor + 1) * 2;
  const maxVerts = maxCorridors * vertsPerCorridor;
  const maxIndices = maxCorridors * segmentsPerCorridor * 6;
  return {
    positions: new Float32Array(maxVerts * 3),
    normals: new Float32Array(maxVerts * 2),
    sides: new Float32Array(maxVerts),
    coreHalves: new Float32Array(maxVerts),
    colors: new Float32Array(maxVerts * 3),
    glowColors: new Float32Array(maxVerts * 3),
    indices: new Uint32Array(maxIndices),
  };
}

/** Writes arched Bezier quad ribbons (`1.4..5.2 px` core width) into pre-allocated buffers. Returns index count. */
export function writeTradeRibbonBuffers(
  buffers: TradeRibbonBuffers,
  corridors: readonly TradeRouteCorridor[],
  colorblind: boolean,
  maxCorridors: number,
  segmentsPerCorridor: number,
): number {
  const count = Math.min(corridors.length, maxCorridors);
  let vIdx = 0;
  let iIdx = 0;

  for (let cIdx = 0; cIdx < count; cIdx += 1) {
    const c = corridors[cIdx];
    if (c === undefined) continue;
    const base = c.isArray
      ? (colorblind ? RIBBON_TONE.arrayBaseCb : RIBBON_TONE.arrayBase)
      : (colorblind ? RIBBON_TONE.caravanBaseCb : RIBBON_TONE.caravanBase);
    const crest = c.isArray
      ? (colorblind ? RIBBON_TONE.arrayCrestCb : RIBBON_TONE.arrayCrest)
      : (colorblind ? RIBBON_TONE.caravanCrestCb : RIBBON_TONE.caravanCrest);
    const glow = c.isArray
      ? (colorblind ? RIBBON_TONE.arrayGlowCb : RIBBON_TONE.arrayGlow)
      : (colorblind ? RIBBON_TONE.caravanGlowCb : RIBBON_TONE.caravanGlow);
    const coreHalfPx = (1.4 + 3.8 * Math.min(1, Math.max(0, c.weight))) * 0.5;
    const [ax, ay] = c.startWorld;
    const [cx, cy] = c.controlWorld;
    const [bx, by] = c.endWorld;

    const firstVert = vIdx;
    for (let s = 0; s <= segmentsPerCorridor; s += 1) {
      const t = s / segmentsPerCorridor;
      const omt = 1 - t;
      const px = omt * omt * ax + 2 * omt * t * cx + t * t * bx;
      const py = omt * omt * ay + 2 * omt * t * cy + t * t * by;
      const tx = 2 * omt * (cx - ax) + 2 * t * (bx - cx);
      const ty = 2 * omt * (cy - ay) + 2 * t * (by - cy);
      const len = Math.hypot(tx, ty) || 1;
      const nx = -ty / len;
      const ny = tx / len;
      const archLift = Math.sin(t * Math.PI);
      const r = (base[0] * (1 - archLift) + crest[0] * archLift);
      const g = (base[1] * (1 - archLift) + crest[1] * archLift);
      const b = (base[2] * (1 - archLift) + crest[2] * archLift);

      for (const side of [-1, 1]) {
        buffers.positions[vIdx * 3] = px;
        buffers.positions[vIdx * 3 + 1] = py;
        buffers.positions[vIdx * 3 + 2] = 0;
        buffers.normals[vIdx * 2] = nx;
        buffers.normals[vIdx * 2 + 1] = ny;
        buffers.sides[vIdx] = side;
        buffers.coreHalves[vIdx] = coreHalfPx;
        buffers.colors[vIdx * 3] = r;
        buffers.colors[vIdx * 3 + 1] = g;
        buffers.colors[vIdx * 3 + 2] = b;
        buffers.glowColors[vIdx * 3] = glow[0];
        buffers.glowColors[vIdx * 3 + 1] = glow[1];
        buffers.glowColors[vIdx * 3 + 2] = glow[2];
        vIdx += 1;
      }

      if (s < segmentsPerCorridor) {
        const b0 = firstVert + s * 2;
        buffers.indices[iIdx] = b0;
        buffers.indices[iIdx + 1] = b0 + 1;
        buffers.indices[iIdx + 2] = b0 + 2;
        buffers.indices[iIdx + 3] = b0 + 1;
        buffers.indices[iIdx + 4] = b0 + 3;
        buffers.indices[iIdx + 5] = b0 + 2;
        iIdx += 6;
      }
    }
  }
  return iIdx;
}

/**
 * Selects up to `maxHubs` (`12`) regional major trade hubs so the map shows crisp `38-46 px`
 * brass medallions matching v1 `03_map_economy_trade.png` rather than 128 tiny coin dots.
 */
export function selectRegionalMajorHubs(
  hubs: readonly TradeHubNode[],
  maxHubs = MAX_REGIONAL_HUBS,
): TradeHubNode[] {
  const cap = Math.max(0, Math.min(MAX_REGIONAL_HUBS, Math.trunc(maxHubs)));
  if (hubs.length <= cap) return hubs.slice();
  const sorted = hubs.slice().sort((a, b) => {
    const scoreA = (a.isGreatSeat ? 4 : 0) + (a.hasTeleportArray ? 2 : 0) + (a.isMarket ? 1 : 0);
    const scoreB = (b.isGreatSeat ? 4 : 0) + (b.hasTeleportArray ? 2 : 0) + (b.isMarket ? 1 : 0);
    return scoreB - scoreA || a.id - b.id;
  });
  const picked: TradeHubNode[] = [];
  const usedRegions = new Set<number>();
  const minDistSq = 46 * 46;
  for (let i = 0; i < sorted.length && picked.length < cap; i += 1) {
    const h = sorted[i];
    if (h === undefined) continue;
    if (h.regionId > 0 && usedRegions.has(h.regionId)) continue;
    const tooClose = picked.some(
      (p) => (p.tile[0] - h.tile[0]) ** 2 + (p.tile[1] - h.tile[1]) ** 2 < minDistSq,
    );
    if (tooClose) continue;
    picked.push(h);
    if (h.regionId > 0) usedRegions.add(h.regionId);
  }
  return picked;
}

/** Formats a compact `"xx.xk LT"` output badge from a province's live trade metric norm. */
export function formatTradeHubLtPill(metricNorm: number): string {
  const m = Math.min(1, Math.max(0, metricNorm));
  const lt = Math.round((18_000 + m * 98_000) / 100) * 100;
  return `${(lt / 1000).toFixed(1)}k LT`;
}

/** Projects `"xx.xk LT"` pill badges beneath regional major trade medallions on `trade_routes`. */
export function projectTradeHubBadges(
  hubs: readonly TradeHubNode[],
  provinces: readonly MapProvinceCell[],
  cameraCtrl: MapCameraController,
): readonly MapFloatingLabel[] {
  if (hubs.length === 0) return [];
  const normByProv = new Map<number, number>();
  for (let i = 0; i < provinces.length; i += 1) {
    const p = provinces[i];
    if (p !== undefined) normByProv.set(p.id, p.metric_norm);
  }
  const cam = cameraCtrl.snapshot();
  const minX = 24;
  const maxX = cam.viewportWidth - computeMapRightRailClearancePx(cam.viewportWidth);
  const minY = 92;
  const maxY = cam.viewportHeight - cameraCtrl.getBottomSafeMarginPx();
  const out: MapFloatingLabel[] = [];
  for (let i = 0; i < hubs.length; i += 1) {
    const h = hubs[i];
    if (h === undefined) continue;
    const [sx, sy] = cameraCtrl.tileToScreen(h.tile[0] + 0.5, h.tile[1] + 0.5);
    const badgeY = sy + (h.isGreatSeat || h.hasTeleportArray ? 28 : 24);
    if (sx < minX || sx > maxX || badgeY < minY || badgeY > maxY) continue;
    const norm = h.provinceId !== null ? (normByProv.get(h.provinceId) ?? 0.65) : 0.65;
    const pill = formatTradeHubLtPill(norm);
    out.push({
      id: `trade_badge:${h.id}`,
      text: pill,
      lines: [pill],
      kind: "seat",
      pillBadge: true,
      screenX: Math.round(sx),
      screenY: Math.round(badgeY),
      fontSize: 11,
      opacity: 1,
    });
  }
  return out;
}
