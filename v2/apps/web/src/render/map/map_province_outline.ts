/**
 * Exact v1 `_province_outline` port (`src/ui/map/map_view.gd:1475-1488, 4456-4522, 7735-7775`):
 * lazily extracts and caches Chaikin-smoothed closed-perimeter vector outlines for hovered and
 * selected provinces, extruded in clip space to screen-constant widths with mitred joins.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } from "./map_camera.js";
import {
  EMPTY_RIBBON,
  buildOutlineRibbonBuffers,
  computeProvinceBounds,
  extractProvinceOutlinePolylines,
  type OutlinePolyline,
  type OutlineRibbonBuffers,
  type ProvinceTileBounds,
} from "./map_province_outline_geom.js";

export {
  buildOutlineRibbonBuffers,
  chainEdges,
  computeProvinceBounds,
  extractProvinceOutlinePolylines,
  smoothChaikin,
  smoothMidpoints,
  type OutlinePolyline,
  type OutlineRibbonBuffers,
  type ProvinceTileBounds,
  type TilePoint,
} from "./map_province_outline_geom.js";

/** Renders strictly between `borders: 5` and `diamonds: 6` without modifying `map_layers.ts`. */
export const PROVINCE_OUTLINE_RENDER_ORDER = 5.5;
/** Hover ribbon half-width in CSS px (covers 2.0 px stroke + 1 px AA feather). */
export const PROVINCE_OUTLINE_HOVER_HALF_W_PX = 2.0;
/** Selected ribbon half-width in CSS px (covers 5.5 px dark ink base + 1 px AA feather). */
export const PROVINCE_OUTLINE_SELECTED_HALF_W_PX = 3.75;

/** Screen-constant mitred ribbon vertex shader matching `BORDER_VERT` clip-space extrusion. */
export const PROVINCE_OUTLINE_VERT = /* glsl */ `
  attribute vec2 aNormal;
  attribute float aSide;

  uniform vec2 uViewport;
  uniform float uHalfWidthPx;

  varying float vOffsetPx;

  void main() {
    vec4 clipPos = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    clipPos.xy += aNormal * aSide * uHalfWidthPx * 2.0 / max(uViewport, vec2(1.0)) * clipPos.w;
    gl_Position = clipPos;
    vOffsetPx = aSide * uHalfWidthPx;
  }
`;

/**
 * Single-pass fragment shader matching v1 `_draw_province_outline` exact sRGB passes:
 * - Hover (`uSelected < 0.5`): 2.0 px warm gilt `(0.95, 0.88, 0.65, 0.55)`.
 * - Selected (`uSelected > 0.5`): 5.5 px dark ink `(0.098, 0.059, 0.031, 0.72)`
 *   + 2.8 px gilt `(1.0, 0.847, 0.4, 0.96)` + 1.8 px cream highlight `(1.0, 0.969, 0.82, 0.75)`.
 */
export const PROVINCE_OUTLINE_FRAG = /* glsl */ `
  uniform float uSelected;

  varying float vOffsetPx;

  void over(inout vec4 dst, vec3 col, float a) {
    float outA = a + dst.a * (1.0 - a);
    dst.rgb = outA > 0.0 ? (col * a + dst.rgb * dst.a * (1.0 - a)) / outA : col;
    dst.a = outA;
  }

  float strokeCov(float halfWidthPx, float distPx) {
    return clamp(halfWidthPx + 0.5 - distPx, 0.0, 1.0);
  }

  void main() {
    float d = abs(vOffsetPx);
    vec4 c = vec4(0.0);
    if (uSelected > 0.5) {
      over(c, vec3(0.098, 0.059, 0.031), 0.72 * strokeCov(2.75, d));
      over(c, vec3(1.0, 0.847, 0.4), 0.96 * strokeCov(1.4, d));
      over(c, vec3(1.0, 0.969, 0.82), 0.75 * strokeCov(0.9, d));
    } else {
      over(c, vec3(0.95, 0.88, 0.65), 0.55 * strokeCov(1.0, d));
    }
    if (c.a <= 0.004) discard;
    gl_FragColor = c;
  }
`;

function uploadRibbonBuffers(geom: THREE.BufferGeometry, buffers: OutlineRibbonBuffers): void {
  geom.setAttribute("position", new THREE.BufferAttribute(buffers.positions, 3));
  geom.setAttribute("aNormal", new THREE.BufferAttribute(buffers.normals, 2));
  geom.setAttribute("aSide", new THREE.BufferAttribute(buffers.sides, 1));
  geom.setIndex(new THREE.BufferAttribute(buffers.indices, 1));
}

/**
 * Owns the dedicated hover + selected province outline meshes (`renderOrder = 5.5`),
 * precomputing province tile bounding boxes once and lazily caching smoothed polylines & ribbons.
 */
export class MapProvinceOutlineLayer {
  readonly hoverMesh: THREE.Mesh;
  readonly selectedMesh: THREE.Mesh;

  private readonly scene: THREE.Scene;
  private readonly viewportVec: THREE.Vector2;
  private readonly hoverGeom: THREE.BufferGeometry;
  private readonly selectedGeom: THREE.BufferGeometry;
  private readonly hoverMat: THREE.ShaderMaterial;
  private readonly selectedMat: THREE.ShaderMaterial;

  private idGrid: Uint16Array | null = null;
  private gridWidth = MAP_GRID_WIDTH;
  private gridHeight = MAP_GRID_HEIGHT;
  private bounds = new Map<number, ProvinceTileBounds>();
  private outlineCache = new Map<number, readonly OutlinePolyline[]>();
  private ribbonCache = new Map<number, OutlineRibbonBuffers>();

  private hoverProvId = 0;
  private selectedProvId = 0;
  private uploadedHoverId = -1;
  private uploadedSelectedId = -1;
  private disposed = false;

  constructor(scope: ResourceScope, scene: THREE.Scene, viewport = new THREE.Vector2(1280, 720)) {
    this.scene = scene;
    this.viewportVec = viewport;

    this.hoverGeom = scope.createBufferGeometry();
    this.selectedGeom = scope.createBufferGeometry();
    uploadRibbonBuffers(this.hoverGeom, EMPTY_RIBBON);
    uploadRibbonBuffers(this.selectedGeom, EMPTY_RIBBON);

    this.hoverMat = scope.createShaderMaterial({
      vertexShader: PROVINCE_OUTLINE_VERT,
      fragmentShader: PROVINCE_OUTLINE_FRAG,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      side: THREE.DoubleSide,
      uniforms: {
        uViewport: { value: this.viewportVec },
        uHalfWidthPx: { value: PROVINCE_OUTLINE_HOVER_HALF_W_PX },
        uSelected: { value: 0 },
      },
    });
    this.selectedMat = scope.createShaderMaterial({
      vertexShader: PROVINCE_OUTLINE_VERT,
      fragmentShader: PROVINCE_OUTLINE_FRAG,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      side: THREE.DoubleSide,
      uniforms: {
        uViewport: { value: this.viewportVec },
        uHalfWidthPx: { value: PROVINCE_OUTLINE_SELECTED_HALF_W_PX },
        uSelected: { value: 1 },
      },
    });

    this.hoverMesh = new THREE.Mesh(this.hoverGeom, this.hoverMat);
    this.hoverMesh.frustumCulled = false;
    this.hoverMesh.renderOrder = PROVINCE_OUTLINE_RENDER_ORDER;
    this.hoverMesh.visible = false;

    this.selectedMesh = new THREE.Mesh(this.selectedGeom, this.selectedMat);
    this.selectedMesh.frustumCulled = false;
    this.selectedMesh.renderOrder = PROVINCE_OUTLINE_RENDER_ORDER;
    this.selectedMesh.visible = false;

    scene.add(this.hoverMesh);
    scene.add(this.selectedMesh);
  }

  /** Binds the `540x360` province ID grid and precomputes per-province bounding boxes once. */
  setIdGrid(idGrid: Uint16Array | null, gridWidth = MAP_GRID_WIDTH, gridHeight = MAP_GRID_HEIGHT): void {
    if (this.disposed) return;
    this.idGrid = idGrid;
    this.gridWidth = gridWidth;
    this.gridHeight = gridHeight;
    this.outlineCache.clear();
    this.ribbonCache.clear();
    this.uploadedHoverId = -1;
    this.uploadedSelectedId = -1;
    this.bounds = idGrid !== null ? computeProvinceBounds(idGrid, gridWidth, gridHeight) : new Map();
    this.syncMeshes();
  }

  /** Updates hovered province ID (suppressed automatically when equal to `selectedProvId`). */
  setHoverProvince(provId: number): void {
    if (this.disposed) return;
    const next = provId > 0 ? provId : 0;
    if (this.hoverProvId === next) return;
    this.hoverProvId = next;
    this.syncMeshes();
  }

  /** Updates selected province ID and re-evaluates hover suppression. */
  setSelectedProvince(provId: number): void {
    if (this.disposed) return;
    const next = provId > 0 ? provId : 0;
    if (this.selectedProvId === next) return;
    this.selectedProvId = next;
    this.syncMeshes();
  }

  /** Updates clip-space extrusion viewport in CSS pixels. */
  setViewport(width: number, height: number): void {
    if (this.disposed || !(width > 0) || !(height > 0)) return;
    this.viewportVec.set(width, height);
  }

  /** Lazily extracts and caches the smoothed outline polylines for `provId`. */
  getOutlinePolylines(provId: number): readonly OutlinePolyline[] {
    if (provId <= 0 || this.idGrid === null) return [];
    const cached = this.outlineCache.get(provId);
    if (cached !== undefined) return cached;
    const built = extractProvinceOutlinePolylines(this.idGrid, provId, this.bounds, this.gridWidth, this.gridHeight);
    this.outlineCache.set(provId, built);
    return built;
  }

  /** Number of lazily cached provinces (for verification & telemetry). */
  getCacheSize(): number {
    return this.outlineCache.size;
  }

  /** Clears transient hover/selection outlines while preserving the loaded grid & cache. */
  reset(): void {
    if (this.disposed) return;
    this.hoverProvId = 0;
    this.selectedProvId = 0;
    this.syncMeshes();
  }

  /** Disposes geometries and materials cleanly and detaches both outline meshes from the scene. */
  dispose(): void {
    if (this.disposed) return;
    this.disposed = true;
    this.hoverMesh.visible = false;
    this.selectedMesh.visible = false;
    this.scene.remove(this.hoverMesh);
    this.scene.remove(this.selectedMesh);
    this.hoverGeom.dispose();
    this.selectedGeom.dispose();
    this.hoverMat.dispose();
    this.selectedMat.dispose();
    this.outlineCache.clear();
    this.ribbonCache.clear();
    this.bounds.clear();
    this.idGrid = null;
  }

  private getRibbonBuffers(provId: number): OutlineRibbonBuffers {
    if (provId <= 0 || this.idGrid === null) return EMPTY_RIBBON;
    const cached = this.ribbonCache.get(provId);
    if (cached !== undefined) return cached;
    const built = buildOutlineRibbonBuffers(this.getOutlinePolylines(provId));
    this.ribbonCache.set(provId, built);
    return built;
  }

  private syncMeshes(): void {
    const activeHover =
      this.idGrid !== null && this.hoverProvId > 0 && this.hoverProvId !== this.selectedProvId
        ? this.hoverProvId
        : 0;
    if (activeHover === 0) {
      this.hoverMesh.visible = false;
    } else {
      const buf = this.getRibbonBuffers(activeHover);
      if (this.uploadedHoverId !== activeHover) {
        uploadRibbonBuffers(this.hoverGeom, buf);
        this.uploadedHoverId = activeHover;
      }
      this.hoverMesh.visible = buf.indices.length > 0;
    }

    const activeSelected = this.idGrid !== null && this.selectedProvId > 0 ? this.selectedProvId : 0;
    if (activeSelected === 0) {
      this.selectedMesh.visible = false;
    } else {
      const buf = this.getRibbonBuffers(activeSelected);
      if (this.uploadedSelectedId !== activeSelected) {
        uploadRibbonBuffers(this.selectedGeom, buf);
        this.uploadedSelectedId = activeSelected;
      }
      this.selectedMesh.visible = buf.indices.length > 0;
    }
  }
}
