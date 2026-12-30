/**
 * Instanced qi weave ribbons for the campaign map (v1 `alive_layer.gd` essence streams).
 *
 * `map_qi_streams.ts` plans the ribbons; this mesh holds one instance per ribbon and lets
 * `ESSENCE_WEAVE_VERT` slide each visible slice along its path. Buffers are rewritten only when the
 * set of anchors in view changes or a ribbon starts a new life cycle.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { buildElementLutCanvas, type TerrainExtraData } from "./map_binary_data.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MAP_WORLD_SCALE } from "./map_camera.js";
import { ESSENCE_WEAVE_FRAG, ESSENCE_WEAVE_VERT } from "./map_essence_weave_shader.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import {
  MAX_RIBBONS,
  RIBBON_ATTRIBUTES,
  RIBBON_FULL_PX_PER_TILE,
  RIBBON_MIN_PX_PER_TILE,
  gatherVisibleAnchors,
  planRibbons,
  ribbonCycle,
  sampleField,
  writeRibbon,
  type QiStreamAnchor,
  type RibbonAttributeName,
  type RibbonBuffers,
  type RibbonPlan,
  type TileRect,
} from "./map_qi_streams.js";

const SEGMENTS = 8;

function smoothstep(a: number, b: number, v: number): number {
  const t = Math.min(1, Math.max(0, (v - a) / (b - a)));
  return t * t * (3 - 2 * t);
}

/** Owns the ribbon mesh inside one `MapScene` mount. */
export class MapStreamRibbons {
  readonly material: THREE.ShaderMaterial;
  private readonly geometry: THREE.InstancedBufferGeometry;
  private readonly mesh: THREE.Mesh;
  private readonly buffers: RibbonBuffers;
  private readonly attributes: THREE.InstancedBufferAttribute[] = [];
  private anchors: readonly QiStreamAnchor[] = [];
  private terrain: TerrainExtraData | null = null;
  private plans: readonly RibbonPlan[] = [];
  private cycles: number[] = [];
  private planKey = "";
  private lastViewMinX = Number.NaN;
  private lastViewMaxX = Number.NaN;
  private lastViewMinY = Number.NaN;
  private lastViewMaxY = Number.NaN;
  private lastPxPerTile = Number.NaN;
  private viewDirty = true;
  private anchorScanCount = 0;
  private reducedMotion = false;
  private intensity = 1;

  constructor(scope: ResourceScope, scene: THREE.Scene, placeholder: THREE.Texture) {
    const lut = scope.createTexture();
    lut.image = buildElementLutCanvas();
    // Display values are mixed as they are, like v1's canvas shader.
    lut.colorSpace = THREE.NoColorSpace;
    lut.minFilter = THREE.LinearFilter;
    lut.magFilter = THREE.LinearFilter;
    lut.generateMipmaps = false;
    lut.flipY = false;
    lut.needsUpdate = true;

    this.geometry = scope.own(new THREE.InstancedBufferGeometry());
    const strip = new Float32Array((SEGMENTS + 1) * 2 * 3);
    const index: number[] = [];
    for (let i = 0; i <= SEGMENTS; i += 1) {
      strip.set([i / SEGMENTS, -1, 0, i / SEGMENTS, 1, 0], i * 6);
      if (i < SEGMENTS) index.push(i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2);
    }
    this.geometry.setAttribute("position", new THREE.BufferAttribute(strip, 3));
    this.geometry.setIndex(index);
    const makeBuffer = (name: RibbonAttributeName): Float32Array => {
      const size = RIBBON_ATTRIBUTES[name];
      const data = new Float32Array(MAX_RIBBONS * size);
      const attribute = new THREE.InstancedBufferAttribute(data, size).setUsage(THREE.DynamicDrawUsage);
      this.geometry.setAttribute(name, attribute);
      this.attributes.push(attribute);
      return data;
    };
    this.buffers = {
      aPath01: makeBuffer("aPath01"), aPath23: makeBuffer("aPath23"), aLife: makeBuffer("aLife"), aWave: makeBuffer("aWave"),
      aShape: makeBuffer("aShape"), aPinch: makeBuffer("aPinch"), aHue: makeBuffer("aHue"), aTint: makeBuffer("aTint"),
    };
    this.geometry.instanceCount = 0;

    this.material = scope.createShaderMaterial({
      vertexShader: ESSENCE_WEAVE_VERT,
      fragmentShader: ESSENCE_WEAVE_FRAG,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      side: THREE.DoubleSide,
      uniforms: {
        uFilamentTex: { value: placeholder },
        uElementLut: { value: lut },
        uFarTex: { value: placeholder },
        uHasFarTex: { value: 0 },
        uWaveTime: { value: 0 },
        uReducedMotion: { value: 0 },
        uFlowSpeed: { value: 0.34 },
        uWarpAmp: { value: 0.11 },
        uGlobalOpacity: { value: 0 },
        uPxPerTile: { value: 1 },
        uWorldScale: { value: MAP_WORLD_SCALE },
        uGridSize: { value: new THREE.Vector2(MAP_GRID_WIDTH, MAP_GRID_HEIGHT) },
      },
    });
    this.mesh = new THREE.Mesh(this.geometry, this.material);
    this.mesh.frustumCulled = false;
    this.mesh.renderOrder = MAP_RENDER_ORDER.ribbons;
    this.mesh.visible = false;
    scene.add(this.mesh);
  }

  get count(): number {
    return this.mesh.visible ? this.plans.length : 0;
  }

  /** Number of visible-anchor spatial scans performed (diagnostics / dirty-gating tests). */
  getAnchorScanCount(): number {
    return this.anchorScanCount;
  }

  /** Binds the already-loaded `uFarTex` overview map for backbuffer `ink_preserve` (zero extra VRAM). */
  setBaseTexture(tex: THREE.Texture): void {
    const uTex = this.material.uniforms["uFarTex"];
    const uHas = this.material.uniforms["uHasFarTex"];
    if (uTex !== undefined) uTex.value = tex;
    if (uHas !== undefined) uHas.value = 1;
  }

  setTerrain(terrain: TerrainExtraData, anchors: readonly QiStreamAnchor[]): void {
    this.terrain = terrain;
    this.anchors = anchors;
    this.planKey = "";
    this.viewDirty = true;
  }

  setIntensity(intensity: number): void {
    this.intensity = intensity;
  }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    this.setUniform("uReducedMotion", flag ? 1 : 0);
    this.planKey = "";
    this.viewDirty = true;
  }

  /** Advances the flow clock and refreshes the ribbons for the current view (dirty-gated on camera). */
  update(time: number, pxPerTile: number, view: TileRect): void {
    const opacity = smoothstep(RIBBON_MIN_PX_PER_TILE, RIBBON_FULL_PX_PER_TILE, pxPerTile) * this.intensity;
    const terrain = this.terrain;
    if (opacity <= 0.004 || terrain === null) {
      this.mesh.visible = false;
      return;
    }
    // Pass the same unwrapped wave clock to both GPU uWaveTime and CPU ribbonCycle to prevent phase desync.
    this.setUniform("uWaveTime", time);
    this.setUniform("uPxPerTile", pxPerTile);
    this.setUniform("uGlobalOpacity", Math.min(1, opacity));

    const viewChanged =
      this.viewDirty ||
      Math.abs(view.minX - this.lastViewMinX) > 1e-4 ||
      Math.abs(view.maxX - this.lastViewMaxX) > 1e-4 ||
      Math.abs(view.minY - this.lastViewMinY) > 1e-4 ||
      Math.abs(view.maxY - this.lastViewMaxY) > 1e-4 ||
      Math.abs(pxPerTile - this.lastPxPerTile) > 1e-4;

    let dirty = false;
    if (viewChanged) {
      this.viewDirty = false;
      this.lastViewMinX = view.minX;
      this.lastViewMaxX = view.maxX;
      this.lastViewMinY = view.minY;
      this.lastViewMaxY = view.maxY;
      this.lastPxPerTile = pxPerTile;
      this.anchorScanCount += 1;
      const visible = gatherVisibleAnchors(this.anchors, view, pxPerTile);
      const zoomStep = Math.min(20, Math.round((pxPerTile - RIBBON_MIN_PX_PER_TILE) * 3));
      const key = `${zoomStep}|${visible.map((a) => a.seed).join(",")}`;
      if (key !== this.planKey) {
        this.planKey = key;
        this.plans = planRibbons(visible, pxPerTile, this.reducedMotion);
        this.cycles = [];
        dirty = true;
      }
    }
    if (!this.reducedMotion || this.cycles.length !== this.plans.length) {
      const field = terrain.qi.smoothDensity;
      const density = (x: number, y: number): number => sampleField(field, terrain.width, terrain.height, x, y);
      for (let i = 0; i < this.plans.length; i += 1) {
        const plan = this.plans[i];
        if (plan === undefined) continue;
        const cycle = this.reducedMotion ? 0 : ribbonCycle(plan, time);
        if (this.cycles[i] === cycle) continue;
        this.cycles[i] = cycle;
        writeRibbon(this.buffers, i, plan, cycle, density);
        dirty = true;
      }
    }
    if (dirty) {
      for (const attribute of this.attributes) attribute.needsUpdate = true;
    }
    this.geometry.instanceCount = this.plans.length;
    this.mesh.visible = this.plans.length > 0;
  }

  private setUniform(name: string, value: number): void {
    const u = this.material.uniforms[name];
    if (u !== undefined) u.value = value;
  }
}
