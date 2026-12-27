/**
 * Trade Routes lens overlay: deterministic arched quadratic Bezier corridors between
 * live market / Great Seat hubs, ink-edged glowing Bezier ribbon quads, streaming trade-flow
 * beads, and regional `38-46 px` brass hub medallions (`medallion_prosperity.png`).
 *
 * Strictly owns every GPU resource on `ResourceScope` and emits zero raw hex or CSS color
 * function literals. Pure corridor/hub builders are exported for headless Node unit tests.
 */

import * as THREE from "three";
import type { MapPlacePin } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { loadImageElement } from "./map_assets.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { createUnitQuadGeometry } from "./map_geometry.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import type { MapLensId } from "./map_palettes.js";
import {
  MAX_REGIONAL_HUBS,
  TRADE_RIBBON_FRAG,
  TRADE_RIBBON_VERT,
  allocateTradeRibbonBuffers,
  selectRegionalMajorHubs,
  writeTradeRibbonBuffers,
  type TradeRibbonBuffers,
} from "./map_trade_ribbon_mesh.js";

const MEDALLION_PROSPERITY_URL = "/assets/icons/ui/medallion_prosperity.png";
const MAX_CORRIDORS = 28;
const CORRIDOR_SEGMENTS = 16;
const BEADS_PER_CORRIDOR = 4;
const MAX_BEADS = MAX_CORRIDORS * BEADS_PER_CORRIDOR;
const HUB_CANVAS_PX = 96;

type NormRgb = readonly [number, number, number];
type TradePlaceInput = Pick<
  MapPlacePin,
  "id" | "name" | "kind" | "tile" | "province_id" | "has_market" | "has_teleport_array"
> & { readonly region_id?: number | undefined };

export interface TradeHubNode {
  readonly id: number;
  readonly name: string;
  readonly kind: string;
  readonly regionId: number;
  readonly isGreatSeat: boolean;
  readonly isMarket: boolean;
  readonly hasTeleportArray: boolean;
  readonly tile: readonly [number, number];
  readonly provinceId: number | null;
}

export interface TradeRouteCorridor {
  readonly fromId: number;
  readonly toId: number;
  readonly fromTile: readonly [number, number];
  readonly toTile: readonly [number, number];
  readonly startWorld: readonly [number, number];
  readonly controlWorld: readonly [number, number];
  readonly endWorld: readonly [number, number];
  readonly distanceTiles: number;
  readonly isArray: boolean;
  readonly weight: number;
  /** World-space `LineSegments` vertex pairs `[x0, y0, 0, x1, y1, 0, ...]`. */
  readonly segments: Float32Array;
}

export interface TradeRouteGraph {
  readonly hubs: readonly TradeHubNode[];
  readonly corridors: readonly TradeRouteCorridor[];
}

const TRADE_TONE = {
  caravanCrest: [0.973, 0.871, 0.580] as NormRgb,
  caravanCrestCb: [1.0, 0.90, 0.44] as NormRgb,
  arrayCrest: [0.722, 1.0, 0.957] as NormRgb,
  arrayCrestCb: [0.76, 0.95, 1.0] as NormRgb,
  hubInk: [0.09, 0.06, 0.04] as NormRgb,
  hubBrass: [0.86, 0.69, 0.34] as NormRgb,
  hubJade: [0.18, 0.54, 0.44] as NormRgb,
  hubGold: [0.95, 0.80, 0.28] as NormRgb,
} as const;

function srgbCanvasStyle(tone: NormRgb, alpha?: number): string {
  const r = tone[0].toFixed(4);
  const g = tone[1].toFixed(4);
  const b = tone[2].toFixed(4);
  return alpha === undefined
    ? `color(srgb ${r} ${g} ${b})`
    : `color(srgb ${r} ${g} ${b} / ${alpha.toFixed(3)})`;
}

function hubPriority(p: TradePlaceInput): number {
  if (p.kind === "great_seat") return 0;
  if (p.kind === "market") return 1;
  return 2;
}

/** Selects and deduplicates live market and Great Seat hubs deterministically. */
export function selectTradeHubs(places: readonly TradePlaceInput[]): TradeHubNode[] {
  const candidates = places
    .filter(
      (p) =>
        (p.kind === "market" || p.kind === "great_seat" || p.has_market) &&
        Number.isFinite(p.tile[0]) &&
        Number.isFinite(p.tile[1]),
    )
    .slice()
    .sort((a, b) => hubPriority(a) - hubPriority(b) || a.id - b.id);

  const seenIds = new Set<number>();
  const seenTiles = new Set<string>();
  const hubs: TradeHubNode[] = [];
  for (let i = 0; i < candidates.length; i += 1) {
    const p = candidates[i];
    if (p === undefined || seenIds.has(p.id)) continue;
    const tx = Math.round(p.tile[0]);
    const ty = Math.round(p.tile[1]);
    const tileKey = `${tx},${ty}`;
    if (seenTiles.has(tileKey)) continue;
    seenIds.add(p.id);
    seenTiles.add(tileKey);
    hubs.push({
      id: p.id,
      name: p.name,
      kind: p.kind,
      regionId: p.region_id ?? 0,
      isGreatSeat: p.kind === "great_seat",
      isMarket: p.kind === "market" || p.has_market,
      hasTeleportArray: p.has_teleport_array,
      tile: [p.tile[0], p.tile[1]],
      provinceId: p.province_id,
    });
  }
  return hubs;
}

function makeCorridor(a: TradeHubNode, b: TradeHubNode, maxDist: number): TradeRouteCorridor {
  const [ax, ay] = tileToWorld(a.tile[0] + 0.5, a.tile[1] + 0.5);
  const [bx, by] = tileToWorld(b.tile[0] + 0.5, b.tile[1] + 0.5);
  const wdx = bx - ax;
  const wdy = by - ay;
  const wDist = Math.hypot(wdx, wdy);
  const safeDist = Math.max(wDist, 1e-4);
  const sign = (a.id + b.id) % 2 === 0 ? 1 : -1;
  const bow = Math.min(wDist * 0.16, 1.35) * sign;
  const cx = (ax + bx) * 0.5 - (wdy / safeDist) * bow;
  const cy = (ay + by) * 0.5 + (wdx / safeDist) * bow;
  const distTiles = Math.hypot(b.tile[0] - a.tile[0], b.tile[1] - a.tile[1]);

  const segments = new Float32Array(CORRIDOR_SEGMENTS * 6);
  let px = ax;
  let py = ay;
  for (let s = 1; s <= CORRIDOR_SEGMENTS; s += 1) {
    const t = s / CORRIDOR_SEGMENTS;
    const omt = 1 - t;
    const nx = omt * omt * ax + 2 * omt * t * cx + t * t * bx;
    const ny = omt * omt * ay + 2 * omt * t * cy + t * t * by;
    const off = (s - 1) * 6;
    segments[off] = px;
    segments[off + 1] = py;
    segments[off + 2] = 0;
    segments[off + 3] = nx;
    segments[off + 4] = ny;
    segments[off + 5] = 0;
    px = nx;
    py = ny;
  }

  const normDist = Math.min(1, distTiles / Math.max(maxDist, 1));
  const seatBonus = a.isGreatSeat && b.isGreatSeat ? 0.25 : a.isGreatSeat || b.isGreatSeat ? 0.12 : 0;
  const weight = Math.min(1, Math.max(0.35, 1.0 - normDist * 0.55 + seatBonus));

  return {
    fromId: a.id,
    toId: b.id,
    fromTile: a.tile,
    toTile: b.tile,
    startWorld: [ax, ay],
    controlWorld: [cx, cy],
    endWorld: [bx, by],
    distanceTiles: distTiles,
    isArray: a.hasTeleportArray && b.hasTeleportArray,
    weight,
    segments,
  };
}

/**
 * Builds deterministic arched Bezier trade corridors (`<= maxCorridors`) connecting
 * market / Great Seat hubs via Prim's MST plus nearest-neighbor strategic cross-links.
 */
export function buildTradeRouteCorridors(
  places: readonly TradePlaceInput[],
  maxCorridors = MAX_CORRIDORS,
): TradeRouteGraph {
  const hubs = selectTradeHubs(places);
  const cap = Math.max(0, Math.min(MAX_CORRIDORS, Math.trunc(maxCorridors)));
  if (hubs.length < 2 || cap === 0) return { hubs, corridors: [] };

  const pairKey = (i: number, j: number): string => (i < j ? `${i}:${j}` : `${j}:${i}`);
  const distBetween = (i: number, j: number): number => {
    const hi = hubs[i];
    const hj = hubs[j];
    if (hi === undefined || hj === undefined) return Infinity;
    return Math.hypot(hj.tile[0] - hi.tile[0], hj.tile[1] - hi.tile[1]);
  };

  const chosen: Array<readonly [number, number]> = [];
  const usedPairs = new Set<string>();
  const inTree = new Uint8Array(hubs.length);
  inTree[0] = 1;

  for (let step = 1; step < hubs.length && chosen.length < cap; step += 1) {
    let bestI = -1;
    let bestJ = -1;
    let bestD = Infinity;
    for (let i = 0; i < hubs.length; i += 1) {
      if (inTree[i] !== 1) continue;
      for (let j = 0; j < hubs.length; j += 1) {
        if (inTree[j] === 1 || i === j) continue;
        const d = distBetween(i, j);
        if (d < bestD - 1e-6 || (Math.abs(d - bestD) <= 1e-6 && (bestI < 0 || i < bestI || (i === bestI && j < bestJ)))) {
          bestD = d;
          bestI = i;
          bestJ = j;
        }
      }
    }
    if (bestI < 0 || bestJ < 0) break;
    inTree[bestJ] = 1;
    usedPairs.add(pairKey(bestI, bestJ));
    chosen.push(bestI < bestJ ? [bestI, bestJ] : [bestJ, bestI]);
  }

  if (chosen.length < cap) {
    const extras: Array<{ readonly i: number; readonly j: number; readonly d: number; readonly score: number }> = [];
    for (let i = 0; i < hubs.length; i += 1) {
      const hi = hubs[i];
      if (hi === undefined) continue;
      for (let j = i + 1; j < hubs.length; j += 1) {
        const hj = hubs[j];
        if (hj === undefined || usedPairs.has(pairKey(i, j))) continue;
        const d = distBetween(i, j);
        const bonus = (hi.isGreatSeat && hj.isGreatSeat ? 0.68 : hi.hasTeleportArray && hj.hasTeleportArray ? 0.78 : 1.0);
        extras.push({ i, j, d, score: d * bonus });
      }
    }
    extras.sort((a, b) => a.score - b.score || a.i - b.i || a.j - b.j);
    for (let k = 0; k < extras.length && chosen.length < cap; k += 1) {
      const e = extras[k];
      if (e !== undefined) chosen.push([e.i, e.j]);
    }
  }

  let maxDist = 1;
  for (let i = 0; i < chosen.length; i += 1) {
    const pair = chosen[i];
    if (pair !== undefined) maxDist = Math.max(maxDist, distBetween(pair[0], pair[1]));
  }

  const corridors: TradeRouteCorridor[] = [];
  for (let i = 0; i < chosen.length; i += 1) {
    const pair = chosen[i];
    if (pair === undefined) continue;
    const a = hubs[pair[0]];
    const b = hubs[pair[1]];
    if (a === undefined || b === undefined || a.id === b.id) continue;
    corridors.push(makeCorridor(a, b, maxDist));
  }
  return { hubs, corridors };
}

const TRADE_HUB_VERT = /* glsl */ `
  attribute float aSizePx;
  uniform float uPxPerTile;
  uniform float uWorldScale;
  varying vec2 vUv;
  void main() {
    vUv = uv;
    float s = (aSizePx / max(uPxPerTile, 0.25)) * uWorldScale;
    vec4 worldPos = modelMatrix * instanceMatrix * vec4(position * s, 1.0);
    gl_Position = projectionMatrix * viewMatrix * worldPos;
  }
`;

const TRADE_HUB_FRAG = /* glsl */ `
  uniform sampler2D uTex;
  uniform float uOpacity;
  varying vec2 vUv;
  void main() {
    vec4 tex = texture2D(uTex, vUv);
    if (tex.a <= 0.03) discard;
    gl_FragColor = vec4(tex.rgb, tex.a * uOpacity);
    #include <colorspace_fragment>
  }
`;

const TRADE_BEAD_VERT = /* glsl */ `
  attribute vec2 aControl;
  attribute vec2 aEnd;
  attribute float aPhase;
  attribute vec3 aColor;
  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uPxPerTile;
  varying vec3 vColor;
  void main() {
    vColor = aColor;
    float speed = 0.22;
    float t = uReducedMotion > 0.5 ? (0.20 + 0.60 * aPhase) : fract(uTime * speed + aPhase);
    float omt = 1.0 - t;
    vec2 p = omt * omt * position.xy + 2.0 * omt * t * aControl + t * t * aEnd;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(p, 0.0, 1.0);
    gl_PointSize = clamp(4.8 + uPxPerTile * 0.45, 4.8, 7.5);
  }
`;

const TRADE_BEAD_FRAG = /* glsl */ `
  uniform float uOpacity;
  varying vec3 vColor;
  void main() {
    float d = length(gl_PointCoord - vec2(0.5));
    float mask = 1.0 - smoothstep(0.15, 0.5, d);
    if (mask <= 0.01) discard;
    gl_FragColor = vec4(vColor, mask * uOpacity);
    #include <colorspace_fragment>
  }
`;

function drawFallbackHubCanvas(): HTMLCanvasElement | null {
  if (typeof document === "undefined") return null;
  const c = document.createElement("canvas");
  c.width = HUB_CANVAS_PX;
  c.height = HUB_CANVAS_PX;
  const ctx = c.getContext("2d");
  if (ctx === null) return c;
  const half = HUB_CANVAS_PX * 0.5;
  const discs: readonly (readonly [NormRgb, number, number | undefined])[] = [
    [TRADE_TONE.hubInk, 42, 0.92], [TRADE_TONE.hubBrass, 37, undefined], [TRADE_TONE.hubJade, 29, undefined],
  ];
  for (const [tone, rad, a] of discs) {
    ctx.fillStyle = srgbCanvasStyle(tone, a);
    ctx.beginPath();
    ctx.arc(half, half, rad, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.fillStyle = srgbCanvasStyle(TRADE_TONE.hubGold);
  ctx.fillRect(half - 11, half - 11, 22, 22);
  ctx.fillStyle = srgbCanvasStyle(TRADE_TONE.hubInk);
  ctx.fillRect(half - 4, half - 4, 8, 8);
  return c;
}

/** Owns Trade Routes arched Bezier ribbon quads, flowing beads, and regional brass hub medallions. */
export class MapTradeRoutesLayer {
  private readonly dummy = new THREE.Object3D();
  private readonly viewportVec = new THREE.Vector2(1280, 720);
  private readonly ribbonBuffers: TradeRibbonBuffers;
  private readonly ribbonGeom: THREE.BufferGeometry;
  private readonly ribbonMat: THREE.ShaderMaterial;
  private readonly ribbonMesh: THREE.Mesh;
  private readonly beadStarts = new Float32Array(MAX_BEADS * 3);
  private readonly beadControls = new Float32Array(MAX_BEADS * 2);
  private readonly beadEnds = new Float32Array(MAX_BEADS * 2);
  private readonly beadPhases = new Float32Array(MAX_BEADS);
  private readonly beadColors = new Float32Array(MAX_BEADS * 3);
  private readonly beadGeom: THREE.BufferGeometry;
  private readonly beadMat: THREE.ShaderMaterial;
  private readonly beadPoints: THREE.Points;
  private readonly hubSizes = new Float32Array(MAX_REGIONAL_HUBS);
  private readonly hubMat: THREE.ShaderMaterial;
  private readonly hubTex: THREE.Texture;
  private readonly hubMesh: THREE.InstancedMesh;
  private readonly onAssetReady: (() => void) | undefined;
  private regionalHubs: readonly TradeHubNode[] = [];
  private activeCorridorCount = 0;
  private activeHubCount = 0;
  private lensActive = false;
  private lastSig = "";
  private disposed = false;

  constructor(scope: ResourceScope, scene: THREE.Scene, reducedMotion: boolean, onAssetReady?: () => void) {
    this.onAssetReady = onAssetReady;
    scope.onDispose(() => { this.disposed = true; });

    this.ribbonBuffers = allocateTradeRibbonBuffers(MAX_CORRIDORS, CORRIDOR_SEGMENTS);
    this.ribbonGeom = scope.createBufferGeometry();
    this.ribbonGeom.setAttribute("position", new THREE.BufferAttribute(this.ribbonBuffers.positions, 3));
    this.ribbonGeom.setAttribute("aNormal", new THREE.BufferAttribute(this.ribbonBuffers.normals, 2));
    this.ribbonGeom.setAttribute("aSide", new THREE.BufferAttribute(this.ribbonBuffers.sides, 1));
    this.ribbonGeom.setAttribute("aCoreHalfPx", new THREE.BufferAttribute(this.ribbonBuffers.coreHalves, 1));
    this.ribbonGeom.setAttribute("aColor", new THREE.BufferAttribute(this.ribbonBuffers.colors, 3));
    this.ribbonGeom.setAttribute("aGlowColor", new THREE.BufferAttribute(this.ribbonBuffers.glowColors, 3));
    this.ribbonGeom.setIndex(new THREE.BufferAttribute(this.ribbonBuffers.indices, 1));
    this.ribbonGeom.setDrawRange(0, 0);
    this.ribbonMat = scope.createShaderMaterial({
      vertexShader: TRADE_RIBBON_VERT, fragmentShader: TRADE_RIBBON_FRAG,
      transparent: true, depthTest: false, depthWrite: false, side: THREE.DoubleSide,
      uniforms: { uViewport: { value: this.viewportVec }, uOpacity: { value: 0.94 } },
    });
    this.ribbonMesh = scope.own(new THREE.Mesh(this.ribbonGeom, this.ribbonMat));
    this.ribbonMesh.renderOrder = MAP_RENDER_ORDER.borders + 0.4;
    this.ribbonMesh.frustumCulled = false; this.ribbonMesh.visible = false;
    scene.add(this.ribbonMesh);

    this.beadGeom = scope.createBufferGeometry();
    this.beadGeom.setAttribute("position", new THREE.BufferAttribute(this.beadStarts, 3));
    this.beadGeom.setAttribute("aControl", new THREE.BufferAttribute(this.beadControls, 2));
    this.beadGeom.setAttribute("aEnd", new THREE.BufferAttribute(this.beadEnds, 2));
    this.beadGeom.setAttribute("aPhase", new THREE.BufferAttribute(this.beadPhases, 1));
    this.beadGeom.setAttribute("aColor", new THREE.BufferAttribute(this.beadColors, 3));
    this.beadGeom.setDrawRange(0, 0);
    this.beadMat = scope.createShaderMaterial({
      vertexShader: TRADE_BEAD_VERT, fragmentShader: TRADE_BEAD_FRAG,
      transparent: true, depthTest: false, depthWrite: false,
      uniforms: { uTime: { value: 0 }, uReducedMotion: { value: reducedMotion ? 1 : 0 }, uPxPerTile: { value: 1.55 }, uOpacity: { value: 0.96 } },
    });
    this.beadPoints = scope.own(new THREE.Points(this.beadGeom, this.beadMat));
    this.beadPoints.renderOrder = MAP_RENDER_ORDER.borders + 0.45;
    this.beadPoints.frustumCulled = false; this.beadPoints.visible = false;
    scene.add(this.beadPoints);

    const hubGeom = createUnitQuadGeometry(scope);
    hubGeom.setAttribute("aSizePx", new THREE.InstancedBufferAttribute(this.hubSizes, 1));
    this.hubTex = scope.createTexture();
    const fallback = drawFallbackHubCanvas();
    if (fallback !== null) this.hubTex.image = fallback;
    this.hubTex.colorSpace = THREE.SRGBColorSpace;
    this.hubTex.minFilter = THREE.LinearFilter; this.hubTex.magFilter = THREE.LinearFilter; this.hubTex.needsUpdate = true;
    this.hubMat = scope.createShaderMaterial({
      vertexShader: TRADE_HUB_VERT, fragmentShader: TRADE_HUB_FRAG,
      transparent: true, depthTest: false, depthWrite: false,
      uniforms: { uTex: { value: this.hubTex }, uPxPerTile: { value: 1.55 }, uWorldScale: { value: MAP_WORLD_SCALE }, uOpacity: { value: 0.98 } },
    });
    this.hubMesh = scope.own(new THREE.InstancedMesh(hubGeom, this.hubMat, MAX_REGIONAL_HUBS));
    this.hubMesh.count = 0; this.hubMesh.renderOrder = MAP_RENDER_ORDER.symbols + 0.35;
    this.hubMesh.frustumCulled = false; this.hubMesh.visible = false;
    scene.add(this.hubMesh);

    if (typeof Image !== "undefined") {
      void loadImageElement(MEDALLION_PROSPERITY_URL).then((img) => {
        if (this.disposed || img === null) return;
        this.hubTex.image = img;
        this.hubTex.needsUpdate = true;
        this.onAssetReady?.();
      });
    }
  }

  /** Returns the active regional major trade hubs (`<= 12`) for `"xx.xk LT"` pill projection and gold borders. */
  getRegionalHubs(): readonly TradeHubNode[] {
    return this.regionalHubs;
  }

  setViewport(width: number, height: number): void {
    if (width > 0 && height > 0) this.viewportVec.set(width, height);
  }

  /** Syncs visibility and corridor/hub geometry strictly when `lens === "trade_routes"`. */
  sync(places: readonly TradePlaceInput[], lens: MapLensId, colorblind: boolean): void {
    this.lensActive = lens === "trade_routes";
    if (!this.lensActive) { this.applyVisibility(); return; }
    const sig = `${colorblind ? 1 : 0}|${places.length}|${places
      .filter((p) => p.kind === "market" || p.kind === "great_seat" || p.has_market)
      .map((p) => `${p.id}:${p.tile[0]},${p.tile[1]}:${p.has_teleport_array ? 1 : 0}`)
      .join(";")}`;
    if (sig === this.lastSig) { this.applyVisibility(); return; }
    this.lastSig = sig;
    const allHubs = selectTradeHubs(places);
    const regional = selectRegionalMajorHubs(allHubs, MAX_REGIONAL_HUBS);
    this.regionalHubs = regional;
    const regionalIds = new Set(regional.map((h) => h.id));
    const filteredPlaces = regional.length >= 2 ? places.filter((p) => regionalIds.has(p.id)) : places;
    this.rebuild(buildTradeRouteCorridors(filteredPlaces, MAX_CORRIDORS), regional, colorblind);
    this.applyVisibility();
  }

  setTime(animTime: number): void {
    const ut = this.beadMat.uniforms["uTime"];
    if (ut !== undefined) ut.value = animTime;
  }

  setReducedMotion(flag: boolean): void {
    const rm = this.beadMat.uniforms["uReducedMotion"];
    if (rm !== undefined) rm.value = flag ? 1 : 0;
    if (flag) {
      const ut = this.beadMat.uniforms["uTime"];
      if (ut !== undefined) ut.value = 0;
    }
  }

  setZoomOpacity(pxPerTile: number): void {
    const hPx = this.hubMat.uniforms["uPxPerTile"];
    const bPx = this.beadMat.uniforms["uPxPerTile"];
    const rOp = this.ribbonMat.uniforms["uOpacity"];
    if (hPx !== undefined) hPx.value = pxPerTile;
    if (bPx !== undefined) bPx.value = pxPerTile;
    const zoomFade = Math.min(1, Math.max(0.68, 0.78 + (pxPerTile - 1.5) * 0.08));
    if (rOp !== undefined) rOp.value = 0.94 * zoomFade;
  }

  private applyVisibility(): void {
    this.ribbonMesh.visible = this.lensActive && this.activeCorridorCount > 0;
    this.beadPoints.visible = this.lensActive && this.activeCorridorCount > 0;
    this.hubMesh.visible = this.lensActive && this.activeHubCount > 0;
  }

  private rebuild(graph: TradeRouteGraph, regionalHubs: readonly TradeHubNode[], colorblind: boolean): void {
    const count = Math.min(graph.corridors.length, MAX_CORRIDORS);
    this.activeCorridorCount = count;
    const indexCount = writeTradeRibbonBuffers(
      this.ribbonBuffers, graph.corridors, colorblind, MAX_CORRIDORS, CORRIDOR_SEGMENTS,
    );
    this.ribbonGeom.setDrawRange(0, indexCount);
    for (const name of ["position", "aNormal", "aSide", "aCoreHalfPx", "aColor", "aGlowColor"]) {
      const attr = this.ribbonGeom.getAttribute(name);
      if (attr instanceof THREE.BufferAttribute) attr.needsUpdate = true;
    }
    if (this.ribbonGeom.index !== null) this.ribbonGeom.index.needsUpdate = true;

    let beadIdx = 0;
    for (let i = 0; i < count; i += 1) {
      const c = graph.corridors[i];
      if (c === undefined) continue;
      const crest = c.isArray
        ? (colorblind ? TRADE_TONE.arrayCrestCb : TRADE_TONE.arrayCrest)
        : (colorblind ? TRADE_TONE.caravanCrestCb : TRADE_TONE.caravanCrest);
      for (let b = 0; b < BEADS_PER_CORRIDOR && beadIdx < MAX_BEADS; b += 1) {
        this.beadStarts[beadIdx * 3] = c.startWorld[0];
        this.beadStarts[beadIdx * 3 + 1] = c.startWorld[1];
        this.beadStarts[beadIdx * 3 + 2] = 0;
        this.beadControls[beadIdx * 2] = c.controlWorld[0];
        this.beadControls[beadIdx * 2 + 1] = c.controlWorld[1];
        this.beadEnds[beadIdx * 2] = c.endWorld[0];
        this.beadEnds[beadIdx * 2 + 1] = c.endWorld[1];
        this.beadPhases[beadIdx] = (b / BEADS_PER_CORRIDOR + (i * 0.37) % 1) % 1;
        this.beadColors[beadIdx * 3] = crest[0];
        this.beadColors[beadIdx * 3 + 1] = crest[1];
        this.beadColors[beadIdx * 3 + 2] = crest[2];
        beadIdx += 1;
      }
    }
    this.beadGeom.setDrawRange(0, beadIdx);
    for (const name of ["position", "aControl", "aEnd", "aPhase", "aColor"]) {
      const a = this.beadGeom.getAttribute(name);
      if (a instanceof THREE.BufferAttribute) a.needsUpdate = true;
    }

    const hubCount = Math.min(regionalHubs.length, MAX_REGIONAL_HUBS);
    this.activeHubCount = hubCount;
    for (let i = 0; i < hubCount; i += 1) {
      const h = regionalHubs[i];
      if (h === undefined) continue;
      const [wx, wy] = tileToWorld(h.tile[0] + 0.5, h.tile[1] + 0.5);
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.setScalar(1);
      this.dummy.updateMatrix();
      this.hubMesh.setMatrixAt(i, this.dummy.matrix);
      // v1 regional hub medallions: 38-46 px diameter (`V04 F02`).
      this.hubSizes[i] = h.isGreatSeat || h.hasTeleportArray ? 46 : 38;
    }
    this.hubMesh.count = hubCount;
    this.hubMesh.instanceMatrix.needsUpdate = true;
    const sz = this.hubMesh.geometry.getAttribute("aSizePx");
    if (sz instanceof THREE.BufferAttribute) sz.needsUpdate = true;
  }
}
