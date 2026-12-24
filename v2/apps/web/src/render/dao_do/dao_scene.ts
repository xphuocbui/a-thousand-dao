/**
 * Pure Three.js `ManagedScene` rendering the 8,066-node Dao Do constellation map
 * AND any of the 301 Dao Ways on the single persistent `WebGLHost`.
 *
 * Key guarantees:
 * - On-demand rendering ONLY (0 idle frames; `requestRender()` calls `host.renderOnce()`).
 * - All GPU resources owned by `ResourceScope` + swappable nested `graphScope` (`Δgeom=Δtex=0`).
 * - Zero React imports, zero DOM creation, zero `#hex` literals, zero bare `new THREE.*` GPU allocs.
 * - Emits `<= 60` screen-space projected notable label descriptors to React's fixed DOM pool.
 */

import * as THREE from "three";
import { ResourceScope } from "../resource_scope.js";
import type { ManagedScene, WebGLHost } from "../webgl_host.js";
import { DaoCameraController } from "./dao_camera.js";
import { bindDaoCanvasEvents } from "./dao_events.js";
import { createEdgeMesh, type EdgeMeshHandle } from "./edge_mesh.js";
import { SpatialGridPicker, computeFrontierMask } from "./grid_picker.js";
import { createHaloMesh, type HaloMeshHandle } from "./halo_mesh.js";
import { createNodeMesh, type NodeMeshHandle } from "./node_mesh.js";
import { createSkyLayer, type SkyLayerHandle } from "./sky_shader.js";
import {
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_START,
  type DaoSceneCallbacks,
  type DaoSceneStats,
  type GraphScenePayload,
  type GraphStateOverlay,
  type ProjectedNodeLabel,
} from "./types.js";

export const MAX_PROJECTED_LABELS = 60;

const DEFAULT_OVERLAY: GraphStateOverlay = {
  openIds: new Set(),
  startId: null,
  plannedIds: new Set(),
  routeIds: [],
  matchIds: null,
  filterActive: false,
  hoverRawId: null,
  selectedRawId: null,
  chaosGateOpen: false,
  activeMasteryClusters: new Set(),
  unlockedMasteryClusters: new Set(),
  hoveredClusterId: null,
  reducedMotion: false,
  colorblind: false,
  masteryMode: false,
};

export class DaoDoScene implements ManagedScene {
  private readonly cameraCtrl = new DaoCameraController();
  private readonly picker = new SpatialGridPicker();
  private readonly callbacks: DaoSceneCallbacks;

  private host: WebGLHost | null = null;
  private outerScope: ResourceScope | null = null;
  private graphScope: ResourceScope | null = null;
  private graphGroup: THREE.Group | null = null;

  private sky: SkyLayerHandle | null = null;
  private halos: HaloMeshHandle | null = null;
  private edges: EdgeMeshHandle | null = null;
  private nodes: NodeMeshHandle | null = null;

  private payload: GraphScenePayload | null = null;
  private overlay: GraphStateOverlay = DEFAULT_OVERLAY;
  private lastStateUploadMs = 0;
  private renderCount = 0;
  private lastLabelCount = 0;
  private viewEmitQueued = false;
  private viewportWidth = 1280;
  private viewportHeight = 720;

  constructor(callbacks: DaoSceneCallbacks = {}) {
    this.callbacks = callbacks;
  }

  /** Associates the persistent `WebGLHost` so mutations trigger on-demand single frames. */
  attachHost(host: WebGLHost): void {
    this.host = host;
  }

  mount(scope: ResourceScope, scene: THREE.Scene, _camera: THREE.PerspectiveCamera): void {
    this.outerScope = scope;

    const canvas = this.host?.canvas;
    if (canvas !== undefined) {
      const rect = canvas.getBoundingClientRect();
      this.viewportWidth = Math.max(Math.floor(rect.width), 320);
      this.viewportHeight = Math.max(Math.floor(rect.height), 240);
      this.cameraCtrl.setViewport(this.viewportWidth, this.viewportHeight);
    }

    this.sky = createSkyLayer(scope);
    scene.add(this.sky.mesh);

    this.graphGroup = new THREE.Group();
    scene.add(this.graphGroup);

    if (this.payload !== null) {
      this.rebuildGraphMeshes(this.payload, false);
    }
    this.syncCameraUniforms();
    this.scheduleViewEmit();
  }

  /** Attaches capture-phase pointer & wheel listeners so `MapScene` never receives Dao Do events. */
  bindCanvasEvents(canvas: HTMLCanvasElement, scope: ResourceScope): void {
    bindDaoCanvasEvents(canvas, scope, {
      cameraCtrl: this.cameraCtrl,
      picker: this.picker,
      callbacks: this.callbacks,
      onViewport: (w, h) => this.updateViewport(w, h),
      onCameraMoved: () => {
        this.syncCameraUniforms();
        this.requestRender();
        this.scheduleViewEmit();
      },
      onFitView: () => this.fitView(),
      onZoomStep: (factor) => this.zoomStep(factor),
      onPanScreen: (dx, dy) => this.panByScreen(dx, dy),
    });
  }

  /** Swaps the active graph payload (Dao Do 8,066 or any of the 301 Ways) with zero GPU leak. */
  setGraphPayload(payload: GraphScenePayload, fitCamera = true): void {
    this.payload = payload;
    this.picker.rebuild(payload);
    if (fitCamera) {
      this.cameraCtrl.fitBounds(payload.bounds);
    }
    if (this.graphGroup !== null) {
      this.rebuildGraphMeshes(payload, fitCamera);
      this.requestRender();
      this.scheduleViewEmit();
    }
  }

  /** Uploads dynamic node/edge/halo state buffer (`< 0.5 ms` GPU upload) and renders 1 frame. */
  setStateOverlay(overlay: GraphStateOverlay): void {
    this.overlay = overlay;
    this.uploadAllStates();
    this.syncCameraUniforms();
    this.requestRender();
    this.scheduleViewEmit();
  }

  fitView(): void {
    if (this.payload !== null) {
      this.cameraCtrl.fitBounds(this.payload.bounds);
      this.syncCameraUniforms();
      this.requestRender();
      this.scheduleViewEmit();
    }
  }

  zoomStep(factor: number): void {
    this.cameraCtrl.zoomCenter(factor);
    this.syncCameraUniforms();
    this.requestRender();
    this.scheduleViewEmit();
  }

  panByScreen(dxPx: number, dyPx: number): void {
    this.cameraCtrl.panByScreenDelta(dxPx, dyPx);
    this.syncCameraUniforms();
    this.requestRender();
    this.scheduleViewEmit();
  }

  focusWorld(worldX: number, worldY: number, scale?: number): void {
    this.cameraCtrl.focusWorld(worldX, worldY, scale);
    this.syncCameraUniforms();
    this.requestRender();
    this.scheduleViewEmit();
  }

  focusNode(rawId: number, scale?: number): boolean {
    const p = this.payload;
    if (p === null) return false;
    const dense = p.denseByRaw.get(rawId);
    if (dense === undefined) return false;
    this.focusWorld(p.posX[dense] ?? 0, p.posY[dense] ?? 0, scale);
    return true;
  }

  getNodeScreenPoint(rawId: number): readonly [number, number] | null {
    const p = this.payload;
    if (p === null) return null;
    const dense = p.denseByRaw.get(rawId);
    if (dense === undefined) return null;
    return this.cameraCtrl.worldToScreen(p.posX[dense] ?? 0, p.posY[dense] ?? 0);
  }

  /** Computes `<= 60` prioritized screen-space notable labels inside the viewport. */
  getProjectedLabels(): ProjectedNodeLabel[] {
    const p = this.payload;
    if (p === null || p.nodeCount === 0) {
      this.lastLabelCount = 0;
      return [];
    }
    const cam = this.cameraCtrl.snapshot();
    // Show labels on Way mode immediately, or when zoomed in enough on the 8,066-node map.
    if (p.mode === "main" && cam.scale < 5.5 && this.overlay.matchIds === null) {
      this.lastLabelCount = 0;
      return [];
    }
    const rect = this.cameraCtrl.getViewportWorldRect();
    const candidates: Array<{ label: ProjectedNodeLabel; priority: number; dist2: number }> = [];

    for (let i = 0; i < p.nodeCount; i += 1) {
      const kc = p.kindCodes[i] ?? 0;
      const rawId = p.rawIds[i] ?? -1;
      const isMatch = this.overlay.matchIds !== null && this.overlay.matchIds.has(rawId);
      const isSelected = this.overlay.selectedRawId === rawId || this.overlay.hoverRawId === rawId;
      const isImportant =
        kc === NODE_KIND_START ||
        kc === NODE_KIND_KEYSTONE ||
        kc === NODE_KIND_NOTABLE ||
        isMatch ||
        isSelected;
      if (!isImportant) continue;

      const wx = p.posX[i] ?? 0;
      const wy = p.posY[i] ?? 0;
      if (wx < rect.minX || wx > rect.maxX || wy < rect.minY || wy > rect.maxY) continue;

      const [sx, sy] = this.cameraCtrl.worldToScreen(wx, wy);
      const dx = wx - cam.centerX;
      const dy = wy - cam.centerY;
      const priority = isSelected
        ? 0
        : isMatch
          ? 1
          : kc === NODE_KIND_START
            ? 2
            : kc === NODE_KIND_KEYSTONE
              ? 3
              : 4;
      candidates.push({
        priority,
        dist2: dx * dx + dy * dy,
        label: {
          rawId,
          text: p.names[i] ?? `#${rawId}`,
          kindCode: kc,
          screenX: Math.round(sx),
          screenY: Math.round(sy),
          isOpen: this.overlay.openIds.has(rawId),
          isMatch,
          isSelected,
        },
      });
    }

    candidates.sort((a, b) => a.priority - b.priority || a.dist2 - b.dist2);
    // Screen-space AABB declutter so pooled notable labels never stack on top of each other.
    const placed: Array<{ x0: number; y0: number; x1: number; y1: number }> = [];
    const sliced: ProjectedNodeLabel[] = [];
    for (let i = 0; i < candidates.length && sliced.length < MAX_PROJECTED_LABELS; i += 1) {
      const c = candidates[i];
      if (c === undefined) continue;
      const w = Math.min(200, Math.max(52, c.label.text.length * 6.2 + 14));
      const h = 18;
      const x0 = c.label.screenX + 8;
      const y0 = c.label.screenY - 9;
      const x1 = x0 + w;
      const y1 = y0 + h;
      let overlaps = false;
      if (c.priority > 0) {
        for (let j = 0; j < placed.length; j += 1) {
          const r = placed[j];
          if (r !== undefined && x0 < r.x1 + 4 && x1 + 4 > r.x0 && y0 < r.y1 + 3 && y1 + 3 > r.y0) {
            overlaps = true;
            break;
          }
        }
      }
      if (overlaps) continue;
      placed.push({ x0, y0, x1, y1 });
      sliced.push(c.label);
    }
    this.lastLabelCount = sliced.length;
    return sliced;
  }

  getStats(): DaoSceneStats {
    const fallbackRender = {
      geometries: 0,
      textures: 0,
      calls: 0,
      triangles: 0,
      points: 0,
      lines: 0,
      contextLostCount: 0,
      contextRestoredCount: 0,
      mountCycleCount: 0,
      mounted: false,
    };
    return {
      mode: this.payload?.mode ?? "main",
      graphId: this.payload?.id ?? "none",
      nodeCount: this.payload?.nodeCount ?? 0,
      edgeCount: this.payload?.edgeCount ?? 0,
      clusterCount: this.payload?.clusters.length ?? 0,
      nonKeystoneClusterCount: this.payload?.nonKeystoneClusterCount ?? 0,
      keystoneClusterCount: this.payload?.keystoneClusterCount ?? 0,
      lastStateUploadMs: Number(this.lastStateUploadMs.toFixed(3)),
      renderCount: this.renderCount,
      labelCount: this.lastLabelCount,
      camera: this.cameraCtrl.snapshot(),
      render: this.host?.stats() ?? fallbackRender,
    };
  }

  update(_dtSeconds: number, _elapsedSeconds: number): void {
    // Strictly on-demand rendering: idle frames are never scheduled.
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    const size = new THREE.Vector2();
    renderer.getSize(size);
    if (size.x > 0 && size.y > 0) {
      this.updateViewport(size.x, size.y);
      this.syncCameraUniforms();
    }
    renderer.render(scene, camera);
    this.renderCount += 1;
  }

  dispose(): void {
    this.disposeGraphScope();
    this.sky = null;
    this.graphGroup = null;
    this.outerScope = null;
  }

  private requestRender(): void {
    this.host?.renderOnce(0);
  }

  private updateViewport(width: number, height: number): void {
    const w = Math.max(Math.floor(width), 320);
    const h = Math.max(Math.floor(height), 240);
    if (w !== this.viewportWidth || h !== this.viewportHeight) {
      this.viewportWidth = w;
      this.viewportHeight = h;
      this.cameraCtrl.setViewport(w, h);
    }
  }

  private disposeGraphScope(): void {
    if (this.graphGroup !== null) {
      this.graphGroup.clear();
    }
    if (this.graphScope !== null) {
      this.graphScope.dispose();
      this.graphScope = null;
    }
    this.host?.renderer.renderLists.dispose();
    this.halos = null;
    this.edges = null;
    this.nodes = null;
  }

  private rebuildGraphMeshes(payload: GraphScenePayload, fitCamera: boolean): void {
    const group = this.graphGroup;
    if (group === null) return;
    this.disposeGraphScope();

    const gScope = new ResourceScope();
    this.graphScope = gScope;
    if (fitCamera) {
      this.cameraCtrl.fitBounds(payload.bounds);
    } else {
      this.cameraCtrl.setBounds(payload.bounds);
    }

    this.halos = createHaloMesh(gScope, payload);
    if (this.halos !== null) {
      group.add(this.halos.mesh);
    }
    this.nodes = createNodeMesh(gScope, payload);
    this.edges = createEdgeMesh(
      gScope,
      payload,
      this.nodes.stateTex,
      this.nodes.texWidth,
      this.nodes.texHeight,
    );
    group.add(this.edges.mesh);
    group.add(this.nodes.mesh);

    this.uploadAllStates();
    this.syncCameraUniforms();
  }

  private uploadAllStates(): void {
    const payload = this.payload;
    if (payload === null) return;

    const frontierMask = computeFrontierMask(
      payload,
      this.overlay.openIds,
      this.overlay.plannedIds,
      this.overlay.chaosGateOpen,
    );
    const routeDenseSet = new Set<number>();
    for (const rawId of this.overlay.routeIds) {
      const dense = payload.denseByRaw.get(rawId);
      if (dense !== undefined) {
        routeDenseSet.add(dense);
      }
    }

    if (this.nodes !== null) {
      this.lastStateUploadMs = this.nodes.uploadState(
        payload,
        this.overlay,
        frontierMask,
        routeDenseSet,
      );
    }
    this.edges?.uploadRouteEdges(payload, this.overlay.routeIds);
    this.halos?.uploadClusters(payload, this.overlay);
  }

  private syncCameraUniforms(): void {
    const cam = this.cameraCtrl.snapshot();
    const isWay = this.payload?.mode === "way" ? 1 : 0;
    const cb = this.overlay.colorblind ? 1 : 0;
    const rm = this.overlay.reducedMotion ? 1 : 0;
    const gate = this.overlay.chaosGateOpen ? 1 : 0;

    const applyCommon = (mat: THREE.ShaderMaterial): void => {
      const uc = mat.uniforms["uCenter"];
      const us = mat.uniforms["uScale"];
      const uv = mat.uniforms["uViewSize"];
      if (uc !== undefined) (uc.value as THREE.Vector2).set(cam.centerX, cam.centerY);
      if (us !== undefined) us.value = cam.scale;
      if (uv !== undefined) (uv.value as THREE.Vector2).set(cam.viewportWidth, cam.viewportHeight);
    };

    if (this.sky !== null) {
      const su = this.sky.material.uniforms;
      applyCommon(this.sky.material);
      if (su["uReducedMotion"] !== undefined) su["uReducedMotion"].value = rm;
      if (su["uColorblind"] !== undefined) su["uColorblind"].value = cb;
      if (su["uGateOpen"] !== undefined) su["uGateOpen"].value = gate;
      if (su["uIsWayMode"] !== undefined) su["uIsWayMode"].value = isWay;
    }
    if (this.halos !== null) {
      const hu = this.halos.material.uniforms;
      applyCommon(this.halos.material);
      if (hu["uMasteryMode"] !== undefined) hu["uMasteryMode"].value = this.overlay.masteryMode ? 1 : 0;
    }
    if (this.edges !== null) {
      const eu = this.edges.material.uniforms;
      applyCommon(this.edges.material);
      if (eu["uGateOpen"] !== undefined) eu["uGateOpen"].value = gate;
    }
    if (this.nodes !== null) {
      const nu = this.nodes.material.uniforms;
      applyCommon(this.nodes.material);
      if (nu["uReducedMotion"] !== undefined) nu["uReducedMotion"].value = rm;
      if (nu["uColorblind"] !== undefined) nu["uColorblind"].value = cb;
    }
  }

  private scheduleViewEmit(): void {
    if (this.viewEmitQueued || this.callbacks.onViewUpdate === undefined) {
      return;
    }
    this.viewEmitQueued = true;
    queueMicrotask(() => {
      this.viewEmitQueued = false;
      if (this.outerScope === null) return;
      this.callbacks.onViewUpdate?.(
        this.cameraCtrl.snapshot(),
        this.cameraCtrl.getViewportWorldRect(),
        this.getProjectedLabels(),
      );
    });
  }
}
