/**
 * Marker layer group for the 705-province map:
 * - Renders living traveler clusters as carved brass/rosewood medallions with realm-tier
 *   jewel (`lead_realm_tier`), cluster count badge (`> 1`), and smooth quadratic Bezier
 *   travel arcs (`route_tiles`) (`IC-X01` / `RC607-P2-05`).
 * - Renders v1 `map_bubble.gd` screen-constant 38 px circular-cropped player portrait
 *   medallion and 32 px `bubble_abode.png` medallion ON TOP of seat art.
 *
 * Every GPU buffer/material/texture/mesh is strictly registered on `ResourceScope`.
 */

import * as THREE from "three";
import type { MapTravelerCluster } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { loadImageElement } from "./map_assets.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { createUnitQuadGeometry } from "./map_geometry.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import {
  BUBBLE_FRAG,
  BUBBLE_VERT,
  TRAVELER_ATLAS_COLS,
  TRAVELER_ATLAS_ROWS,
  TRAVELER_MEDALLION_FRAG,
  TRAVELER_MEDALLION_VERT,
  drawMedallionCanvas,
  drawTravelerAtlasCanvas,
  resolveTravelerRealmRgb,
  sampleTravelerRouteArc,
} from "./map_marker_art.js";

export {
  TRAVELER_REALM_JEWEL_RGB,
  formatTravelerCountBadge,
  resolveTravelerRealmRgb,
  sampleTravelerRouteArc,
} from "./map_marker_art.js";

const CAST_P1_PORTRAIT_RE = /^(\/assets\/portraits\/cast\/[^?#]+)__p1\.webp([?#].*)?$/;

function normalizeCastPortraitUrl(url: string): string {
  const match = CAST_P1_PORTRAIT_RE.exec(url);
  return match === null ? url : `${match[1]}.webp${match[2] ?? ""}`;
}

function stripAnyP1Suffix(url: string): string | null {
  const match = /^([^?#]+)__p1\.webp([?#].*)?$/.exec(url);
  return match === null ? null : `${match[1]}.webp${match[2] ?? ""}`;
}
const MAX_TRAVELER_INSTANCES = 512;
const MAX_ARC_VERTICES = 4096;
const ABODE_ICON_URL = "/assets/icons/ui/bubble_abode.png";
export const PLAYER_MEDALLION_PX = 38;
export const ABODE_MEDALLION_PX = 32;
/** Minimum `pxPerTile` zoom at which v1 on-map local action bubbles appear (`map_view.gd:564-595`). */
export const ACTION_BUBBLE_MIN_ZOOM_PX = 8.0;
/** World-space pixel offsets (`+x` right, `+y` north/up) passed to `BUBBLE_VERT` `uOffsetPx`. */
export const PLAYER_MEDALLION_OFFSET_PX: readonly [number, number] = [-22, 22];
export const ABODE_MEDALLION_SAME_TILE_OFFSET_PX: readonly [number, number] = [22, 18];
export const ABODE_MEDALLION_SOLO_OFFSET_PX: readonly [number, number] = [0, 20];
const TRAVELER_MEDALLION_BASE_PX = 24;

export type LocalActionBubbleKind = "market" | "people" | "sect" | "work" | "explore" | "abode";

export interface LocalActionBubbleSpec {
  readonly kind: LocalActionBubbleKind;
  readonly placeId: string;
  readonly iconUrl: string;
  readonly count: number;
  readonly offsetPx: readonly [number, number];
}

const ACTION_BUBBLE_ICONS: Readonly<Record<LocalActionBubbleKind, string>> = {
  market: "/assets/icons/ui/bubble_market.png",
  people: "/assets/icons/ui/bubble_people.png",
  sect: "/assets/icons/ui/win_sect.png",
  work: "/assets/icons/ui/win_quests.png",
  explore: "/assets/icons/ui/bubble_explore.png",
  abode: "/assets/icons/ui/bubble_abode.png",
};

const ACTION_BUBBLE_RING_OFFSETS: readonly (readonly [number, number])[] = [
  [-56, -24],
  [56, -24],
  [-64, 14],
  [64, 14],
  [-38, 44],
  [38, 44],
];

/** Builds v1 local floating action bubbles around the player's current place when zoomed in. */
export function buildLocalActionBubbles(params: {
  readonly pxPerTile: number;
  readonly placeId: string;
  readonly hasMarket: boolean;
  readonly residentCount: number;
  readonly hasSect: boolean;
  readonly hasAbodeHere: boolean;
  readonly observerMode: boolean;
}): readonly LocalActionBubbleSpec[] {
  if (params.observerMode || params.pxPerTile < ACTION_BUBBLE_MIN_ZOOM_PX || params.placeId.length === 0) {
    return [];
  }
  const raw: Array<{ readonly kind: LocalActionBubbleKind; readonly count: number }> = [];
  if (params.hasMarket) raw.push({ kind: "market", count: 0 });
  if (params.residentCount > 0) raw.push({ kind: "people", count: params.residentCount });
  if (params.hasSect) raw.push({ kind: "sect", count: 0 });
  raw.push({ kind: "work", count: 0 });
  raw.push({ kind: "explore", count: 0 });
  if (params.hasAbodeHere) raw.push({ kind: "abode", count: 0 });
  return raw.map((item, idx) => ({
    kind: item.kind,
    placeId: params.placeId,
    iconUrl: ACTION_BUBBLE_ICONS[item.kind],
    count: item.count,
    offsetPx: ACTION_BUBBLE_RING_OFFSETS[idx] ?? [0, 48],
  }));
}

interface BubbleQuad {
  readonly mesh: THREE.Mesh;
  readonly mat: THREE.ShaderMaterial;
  readonly tex: THREE.Texture;
}

function makeBubbleQuad(
  scope: ResourceScope,
  scene: THREE.Scene,
  geom: THREE.BufferGeometry,
  sizePx: number,
  offsetPx: readonly [number, number],
  renderOrder: number,
  canvas: HTMLCanvasElement,
): BubbleQuad {
  const tex = scope.createTexture();
  tex.image = canvas;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.minFilter = THREE.LinearFilter;
  tex.magFilter = THREE.LinearFilter;
  tex.needsUpdate = true;

  const mat = scope.createShaderMaterial({
    vertexShader: BUBBLE_VERT,
    fragmentShader: BUBBLE_FRAG,
    transparent: true,
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uTex: { value: tex },
      uPxPerTile: { value: 1.55 },
      uWorldScale: { value: MAP_WORLD_SCALE },
      uSizePx: { value: sizePx },
      uOffsetPx: { value: new THREE.Vector2(offsetPx[0], offsetPx[1]) },
    },
  });
  const mesh = new THREE.Mesh(geom, mat);
  mesh.renderOrder = renderOrder;
  mesh.frustumCulled = false;
  mesh.visible = false;
  scene.add(mesh);
  return { mesh, mat, tex };
}

/** Owns traveler cluster medallions, travel arcs, and screen-constant player/abode medallions inside `MapScene`. */
export class MapMarkerLayers {
  private readonly dummy = new THREE.Object3D();
  private readonly travelerMesh: THREE.InstancedMesh;
  private readonly travelerMat: THREE.ShaderMaterial;
  private readonly travelerColors: Float32Array;
  private readonly travelerScales: Float32Array;
  private readonly travelerCells: Float32Array;
  private readonly routeArcGeom: THREE.BufferGeometry;
  private readonly routeArcPositions: Float32Array;
  private readonly routeArcLines: THREE.LineSegments;
  private readonly playerBubble: BubbleQuad;
  private readonly abodeBubble: BubbleQuad;
  private readonly onAssetReady: (() => void) | undefined;
  private loadedPortraitUrl: string | null = null;
  private pendingPortraitUrl: string | null = null;
  private portraitSeq = 0;
  private travelersVisible = true;
  private disposed = false;

  constructor(
    scope: ResourceScope,
    scene: THREE.Scene,
    reducedMotion: boolean,
    onAssetReady?: () => void,
  ) {
    this.onAssetReady = onAssetReady;
    scope.onDispose(() => { this.disposed = true; });

    const travelerGeom = createUnitQuadGeometry(scope);
    const colors = new Float32Array(MAX_TRAVELER_INSTANCES * 3);
    const phases = new Float32Array(MAX_TRAVELER_INSTANCES);
    const scales = new Float32Array(MAX_TRAVELER_INSTANCES).fill(1);
    const cells = new Float32Array(MAX_TRAVELER_INSTANCES * 2);
    for (let i = 0; i < MAX_TRAVELER_INSTANCES; i += 1) phases[i] = (i * 0.61803398875) % 1;
    travelerGeom.setAttribute("aColor", new THREE.InstancedBufferAttribute(colors, 3));
    travelerGeom.setAttribute("aPhase", new THREE.InstancedBufferAttribute(phases, 1));
    travelerGeom.setAttribute("aScale", new THREE.InstancedBufferAttribute(scales, 1));
    travelerGeom.setAttribute("aCell", new THREE.InstancedBufferAttribute(cells, 2));

    const atlasTex = scope.createTexture();
    const atlasCanvas = drawTravelerAtlasCanvas();
    if (atlasCanvas !== null) atlasTex.image = atlasCanvas;
    atlasTex.colorSpace = THREE.SRGBColorSpace;
    atlasTex.minFilter = THREE.LinearFilter;
    atlasTex.magFilter = THREE.LinearFilter;
    atlasTex.needsUpdate = true;

    this.travelerMat = scope.createShaderMaterial({
      vertexShader: TRAVELER_MEDALLION_VERT,
      fragmentShader: TRAVELER_MEDALLION_FRAG,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      uniforms: {
        uAtlasTex: { value: atlasTex },
        uAtlasGrid: { value: new THREE.Vector2(TRAVELER_ATLAS_COLS, TRAVELER_ATLAS_ROWS) },
        uTime: { value: 0 },
        uReducedMotion: { value: reducedMotion ? 1 : 0 },
        uPulseAmp: { value: 0.08 },
        uOpacity: { value: 0.94 },
        uPxPerTile: { value: 1.55 },
        uWorldScale: { value: MAP_WORLD_SCALE },
        uDiameterPx: { value: TRAVELER_MEDALLION_BASE_PX },
      },
    });
    this.travelerMesh = scope.own(new THREE.InstancedMesh(travelerGeom, this.travelerMat, MAX_TRAVELER_INSTANCES));
    this.travelerMesh.count = 0;
    this.travelerMesh.renderOrder = MAP_RENDER_ORDER.travelers;
    this.travelerMesh.frustumCulled = false;
    scene.add(this.travelerMesh);
    this.travelerColors = colors;
    this.travelerScales = scales;
    this.travelerCells = cells;

    this.routeArcGeom = scope.createBufferGeometry();
    this.routeArcPositions = new Float32Array(MAX_ARC_VERTICES * 3);
    const arcAttr = new THREE.BufferAttribute(this.routeArcPositions, 3);
    arcAttr.setUsage(THREE.DynamicDrawUsage);
    this.routeArcGeom.setAttribute("position", arcAttr);
    this.routeArcGeom.setDrawRange(0, 0);
    const arcMat = scope.own(new THREE.LineBasicMaterial({
      color: new THREE.Color().setRGB(200 / 255, 162 / 255, 88 / 255, THREE.SRGBColorSpace),
      transparent: true,
      opacity: 0.72,
      depthTest: false,
      depthWrite: false,
    }));
    this.routeArcLines = scope.own(new THREE.LineSegments(this.routeArcGeom, arcMat));
    this.routeArcLines.renderOrder = MAP_RENDER_ORDER.travelers - 0.1;
    this.routeArcLines.frustumCulled = false;
    this.routeArcLines.visible = false;
    scene.add(this.routeArcLines);

    const unitQuad = createUnitQuadGeometry(scope);
    this.playerBubble = makeBubbleQuad(
      scope, scene, unitQuad, PLAYER_MEDALLION_PX, PLAYER_MEDALLION_OFFSET_PX, MAP_RENDER_ORDER.player, drawMedallionCanvas("player", null),
    );
    this.abodeBubble = makeBubbleQuad(
      scope, scene, unitQuad, ABODE_MEDALLION_PX, ABODE_MEDALLION_SAME_TILE_OFFSET_PX, MAP_RENDER_ORDER.abode, drawMedallionCanvas("abode", null),
    );

    void loadImageElement(ABODE_ICON_URL).then((img) => {
      if (this.disposed || img === null) return;
      this.abodeBubble.tex.image = drawMedallionCanvas("abode", img);
      this.abodeBubble.tex.needsUpdate = true;
      this.onAssetReady?.();
    });
  }

  setTravelersVisible(visible: boolean): void {
    this.travelersVisible = visible;
    this.travelerMesh.visible = visible;
    this.routeArcLines.visible = visible && this.routeArcGeom.drawRange.count > 0;
  }

  /** Keeps player/abode medallions (38 px / 32 px) and traveler medallions (20-32 px) constant screen size. */
  setZoomOpacity(pxPerTile: number): void {
    const pPx = this.playerBubble.mat.uniforms["uPxPerTile"];
    const aPx = this.abodeBubble.mat.uniforms["uPxPerTile"];
    const tPx = this.travelerMat.uniforms["uPxPerTile"];
    if (pPx !== undefined) pPx.value = pxPerTile;
    if (aPx !== undefined) aPx.value = pxPerTile;
    if (tPx !== undefined) tPx.value = pxPerTile;
  }

  setTime(animTime: number): void {
    const ut = this.travelerMat.uniforms["uTime"];
    if (ut !== undefined) ut.value = animTime;
  }

  setReducedMotion(flag: boolean): void {
    const rm = this.travelerMat.uniforms["uReducedMotion"];
    if (rm !== undefined) rm.value = flag ? 1 : 0;
    if (flag) {
      const ut = this.travelerMat.uniforms["uTime"];
      if (ut !== undefined) ut.value = 0;
    }
  }

  updateTravelers(
    travelers: readonly MapTravelerCluster[],
    repulsedTiles?: readonly (readonly [number, number])[] | null,
  ): void {
    const count = Math.min(travelers.length, MAX_TRAVELER_INSTANCES);
    const useRepulsed =
      repulsedTiles !== null &&
      repulsedTiles !== undefined &&
      repulsedTiles.length === travelers.length;
    let arcFloatOffset = 0;
    for (let i = 0; i < count; i += 1) {
      const tr = travelers[i];
      if (tr === undefined) continue;
      const rep = useRepulsed ? repulsedTiles[i] : undefined;
      const tx = rep !== undefined ? rep[0] : tr.tile[0] + 0.5;
      const ty = rep !== undefined ? rep[1] : tr.tile[1] + 0.5;
      const [wx, wy] = tileToWorld(tx, ty);
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.setScalar(1);
      this.dummy.updateMatrix();
      this.travelerMesh.setMatrixAt(i, this.dummy.matrix);

      const jewel = resolveTravelerRealmRgb(tr.lead_realm_tier);
      this.travelerColors[i * 3] = jewel[0];
      this.travelerColors[i * 3 + 1] = jewel[1];
      this.travelerColors[i * 3 + 2] = jewel[2];

      const badgeCol = tr.count <= 1 ? 0 : Math.min(9, Math.trunc(tr.count) - 1);
      const badgeRow = tr.has_watched ? 1 : 0;
      this.travelerCells[i * 2] = badgeCol;
      this.travelerCells[i * 2 + 1] = badgeRow;
      this.travelerScales[i] = tr.has_watched
        ? 1.24
        : 0.92 + Math.min(0.32, Math.log2(tr.count + 1) * 0.12);

      if (Array.isArray(tr.route_tiles) && tr.route_tiles.length >= 2) {
        const sampled = sampleTravelerRouteArc(tr.route_tiles, 8);
        const remaining = this.routeArcPositions.length - arcFloatOffset;
        if (sampled.length > 0 && remaining >= 6) {
          const copyLen = Math.min(sampled.length, Math.floor(remaining / 6) * 6);
          this.routeArcPositions.set(sampled.subarray(0, copyLen), arcFloatOffset);
          arcFloatOffset += copyLen;
        }
      }
    }
    this.travelerMesh.count = count;
    this.travelerMesh.instanceMatrix.needsUpdate = true;
    const cAttr = this.travelerMesh.geometry.getAttribute("aColor");
    const sAttr = this.travelerMesh.geometry.getAttribute("aScale");
    const cellAttr = this.travelerMesh.geometry.getAttribute("aCell");
    if (cAttr instanceof THREE.BufferAttribute) cAttr.needsUpdate = true;
    if (sAttr instanceof THREE.BufferAttribute) sAttr.needsUpdate = true;
    if (cellAttr instanceof THREE.BufferAttribute) cellAttr.needsUpdate = true;

    const arcVertexCount = Math.floor(arcFloatOffset / 3);
    this.routeArcGeom.setDrawRange(0, arcVertexCount);
    const posAttr = this.routeArcGeom.getAttribute("position");
    if (posAttr instanceof THREE.BufferAttribute) posAttr.needsUpdate = true;
    this.routeArcLines.visible = this.travelersVisible && arcVertexCount > 0;
  }

  /** Explicitly updates the player portrait medallion texture whenever `url` changes (`RC607-P3-07`, `RC16-7A-P1-06`, `RC16-7A-P3-01`). */
  setPlayerPortraitUrl(url: string | null): void {
    const rawUrl = url !== null && url.length > 0 ? url : null;
    const nextUrl = rawUrl === null ? null : normalizeCastPortraitUrl(rawUrl);
    if (nextUrl === this.loadedPortraitUrl && this.pendingPortraitUrl === null) return;
    if (nextUrl === null) {
      this.portraitSeq += 1;
      this.pendingPortraitUrl = null;
      this.loadedPortraitUrl = null;
      this.playerBubble.tex.image = drawMedallionCanvas("player", null);
      this.playerBubble.tex.needsUpdate = true;
      return;
    }
    if (nextUrl === this.pendingPortraitUrl) return;
    const seq = (this.portraitSeq += 1);
    this.pendingPortraitUrl = nextUrl;
    const applyLoaded = (resolvedUrl: string | null, img: HTMLImageElement | null): void => {
      if (this.disposed || this.portraitSeq !== seq) return;
      this.pendingPortraitUrl = null;
      this.loadedPortraitUrl = img === null ? null : resolvedUrl;
      this.playerBubble.tex.image = drawMedallionCanvas("player", img);
      this.playerBubble.tex.needsUpdate = true;
      this.onAssetReady?.();
    };
    void loadImageElement(nextUrl).then((img) => {
      if (this.disposed || this.portraitSeq !== seq) return;
      if (img !== null) {
        applyLoaded(nextUrl, img);
        return;
      }
      const fallbackUrl = stripAnyP1Suffix(nextUrl);
      if (fallbackUrl !== null && fallbackUrl !== nextUrl) {
        void loadImageElement(fallbackUrl).then((fbImg) => {
          applyLoaded(fallbackUrl, fbImg);
        });
        return;
      }
      applyLoaded(null, null);
    });
  }

  updateBeacons(
    playerTile: readonly [number, number] | null,
    abodeTile: readonly [number, number] | null,
    playerPortraitUrl?: string | null,
  ): void {
    if (playerPortraitUrl !== undefined) {
      this.setPlayerPortraitUrl(playerPortraitUrl);
    }
    if (playerTile !== null) {
      const [wx, wy] = tileToWorld(playerTile[0] + 0.5, playerTile[1] + 0.5);
      this.playerBubble.mesh.position.set(wx, wy, 0);
      this.playerBubble.mesh.visible = true;
    } else {
      this.playerBubble.mesh.visible = false;
    }

    if (abodeTile !== null) {
      const [wx, wy] = tileToWorld(abodeTile[0] + 0.5, abodeTile[1] + 0.5);
      const sameTile = playerTile !== null && playerTile[0] === abodeTile[0] && playerTile[1] === abodeTile[1];
      const off = this.abodeBubble.mat.uniforms["uOffsetPx"];
      const offsetPx = sameTile ? ABODE_MEDALLION_SAME_TILE_OFFSET_PX : ABODE_MEDALLION_SOLO_OFFSET_PX;
      if (off !== undefined && off.value instanceof THREE.Vector2) {
        off.value.set(offsetPx[0], offsetPx[1]);
      }
      this.abodeBubble.mesh.position.set(wx, wy, 0);
      this.abodeBubble.mesh.visible = true;
    } else {
      this.abodeBubble.mesh.visible = false;
    }
  }
}
