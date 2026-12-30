/**
 * Place icons, plinths, and diamonds of the campaign map: one `9x9` atlas of all 81 pictures under
 * `/assets/map/symbols/`, drawn as two instanced meshes. `map_place_marks.ts` decides what each place gets.
 *
 * The packed atlas is 21 MB, so the CPU canvas is only held weakly once the GPU has it.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { loadImageElement } from "./map_assets.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { createUnitQuadGeometry } from "./map_geometry.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import { ALL_SYMBOL_URLS, isAtTile, placeMarks, type MapPlace } from "./map_place_marks.js";
import { GROUND_MARK, GROUND_MARK_FRAG, GROUND_MARK_VERT, SYMBOL_FRAG, SYMBOL_VERT } from "./map_shaders.js";
import { configureArtTexture, hasAnisotropySupport, uploadPicture } from "./map_texture_upload.js";

const ATLAS_GRID = 9;
export const CELL_PX = 256;
export const CELL_PAD_PX = 4;
const ATLAS_SIZE_PX = ATLAS_GRID * CELL_PX;
/** Maximum UV gradient kept inside the 4 px cell gutter (caps mip selection cleanly at level 2). */
export const SYMBOL_MAX_GRAD = CELL_PAD_PX / ATLAS_SIZE_PX;
/** Crisp -0.5 LOD bias (`2^-0.5`) when anisotropic filtering is present; tighter fallback when absent. */
export const SYMBOL_GRAD_SCALE_ANISO = 0.7071;
export const SYMBOL_GRAD_SCALE_FALLBACK = 0.60;
const MAX_ICONS = 1800;
const MAX_MARKS = 3600;

let pendingAtlas: Promise<HTMLCanvasElement | null> | null = null;
let recentAtlas: WeakRef<HTMLCanvasElement> | null = null;

async function packAtlas(): Promise<HTMLCanvasElement | null> {
  const images = await Promise.all(ALL_SYMBOL_URLS.map((url) => loadImageElement(url)));
  if (!images.some((img) => img !== null)) return null;
  const canvas = document.createElement("canvas");
  canvas.width = ATLAS_SIZE_PX;
  canvas.height = ATLAS_SIZE_PX;
  const ctx = canvas.getContext("2d");
  if (ctx === null) return null;
  ctx.imageSmoothingQuality = "high";
  const side = CELL_PX - CELL_PAD_PX * 2;
  images.forEach((img, slot) => {
    if (img === null) return;
    const x = (slot % ATLAS_GRID) * CELL_PX + CELL_PAD_PX;
    const y = Math.floor(slot / ATLAS_GRID) * CELL_PX + CELL_PAD_PX;
    ctx.drawImage(img, x, y, side, side);
  });
  return canvas;
}

/** Packs all 81 place pictures into one canvas; a failed load is tried again on the next mount. */
export function loadSymbolAtlasCanvas(): Promise<HTMLCanvasElement | null> {
  const recent = recentAtlas?.deref();
  if (recent !== undefined) return Promise.resolve(recent);
  pendingAtlas ??= packAtlas()
    .catch(() => null)
    .then((canvas) => {
      pendingAtlas = null;
      recentAtlas = canvas === null ? null : new WeakRef(canvas);
      return canvas;
    });
  return pendingAtlas;
}

/** Instanced attribute buffers of one mesh, written row by row. */
class InstanceTable {
  readonly mesh: THREE.InstancedMesh;
  private readonly attributes: readonly THREE.InstancedBufferAttribute[];
  private readonly matrix = new THREE.Matrix4();
  private rows = 0;

  constructor(scope: ResourceScope, scene: THREE.Scene, material: THREE.ShaderMaterial, capacity: number, renderOrder: number, layout: Readonly<Record<string, number>>) {
    const geom = createUnitQuadGeometry(scope);
    this.attributes = Object.entries(layout).map(([name, size]) => {
      const attribute = new THREE.InstancedBufferAttribute(new Float32Array(capacity * size), size);
      geom.setAttribute(name, attribute);
      return attribute;
    });
    this.mesh = scope.own(new THREE.InstancedMesh(geom, material, capacity));
    this.mesh.count = 0;
    this.mesh.frustumCulled = false;
    this.mesh.renderOrder = renderOrder;
    scene.add(this.mesh);
  }

  begin(): void {
    this.rows = 0;
  }

  /** Adds an instance at a tile; `values` follow the layout's attribute order. */
  add(tileX: number, tileY: number, values: readonly (readonly number[])[]): void {
    if (this.rows >= this.mesh.instanceMatrix.count) return;
    const [x, y] = tileToWorld(tileX, tileY);
    this.mesh.setMatrixAt(this.rows, this.matrix.makeTranslation(x, y, 0));
    this.attributes.forEach((attribute, i) => {
      (attribute.array as Float32Array).set(values[i] ?? [], this.rows * attribute.itemSize);
    });
    this.rows += 1;
  }

  end(): void {
    this.mesh.count = this.rows;
    this.mesh.instanceMatrix.needsUpdate = true;
    for (const attribute of this.attributes) attribute.needsUpdate = true;
  }
}

export interface SymbolUpdate {
  readonly places: readonly MapPlace[];
  readonly fitPx: number;
  readonly allNames: boolean;
  readonly playerTile: readonly [number, number] | null;
}

/** Owns the icon and ground-mark meshes of one `MapScene` mount. */
export class MapSymbolLayers {
  private readonly icons: InstanceTable;
  private readonly marks: InstanceTable;
  private readonly iconMaterial: THREE.ShaderMaterial;
  private readonly pxPerTile = { value: 1 };
  private emphasizeMonuments = false;

  constructor(scope: ResourceScope, scene: THREE.Scene, pxPerTile: number) {
    this.pxPerTile.value = pxPerTile;
    const placeholder = scope.createDataTexture(new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
    placeholder.needsUpdate = true;
    const flat = { transparent: true, depthTest: false, depthWrite: false } as const;
    this.iconMaterial = scope.createShaderMaterial({
      ...flat, vertexShader: SYMBOL_VERT, fragmentShader: SYMBOL_FRAG,
      uniforms: {
        uAtlasTex: { value: placeholder }, uHasAtlas: { value: 0 }, uPxPerTile: this.pxPerTile,
        uWorldScale: { value: MAP_WORLD_SCALE }, uAtlasGrid: { value: ATLAS_GRID }, uCellInset: { value: CELL_PAD_PX / ATLAS_SIZE_PX },
        uGradScale: { value: SYMBOL_GRAD_SCALE_ANISO }, uMaxGrad: { value: SYMBOL_MAX_GRAD },
      },
    });
    const markMaterial = scope.createShaderMaterial({
      ...flat, vertexShader: GROUND_MARK_VERT, fragmentShader: GROUND_MARK_FRAG,
      uniforms: { uPxPerTile: this.pxPerTile, uWorldScale: { value: MAP_WORLD_SCALE } },
    });
    this.marks = new InstanceTable(scope, scene, markMaterial, MAX_MARKS, MAP_RENDER_ORDER.diamonds, { aMark: 4, aFade: 2 });
    this.icons = new InstanceTable(scope, scene, this.iconMaterial, MAX_ICONS, MAP_RENDER_ORDER.symbols, { aIcon: 4, aFade: 3, aTint: 3 });
  }

  /** Uploads the packed atlas as premultiplied display colour with mipmaps + anisotropy (fallback when ext absent). */
  attachAtlasCanvas(scope: ResourceScope, canvas: HTMLCanvasElement, renderer: THREE.WebGLRenderer | null): void {
    const tex = scope.createTexture();
    configureArtTexture(tex, renderer);
    tex.colorSpace = THREE.NoColorSpace;
    tex.premultiplyAlpha = true;
    uploadPicture(tex, canvas, renderer, scope);
    const uTex = this.iconMaterial.uniforms["uAtlasTex"];
    const uHas = this.iconMaterial.uniforms["uHasAtlas"];
    const uGradScale = this.iconMaterial.uniforms["uGradScale"];
    if (uTex !== undefined) uTex.value = tex;
    if (uHas !== undefined) uHas.value = 1;
    if (uGradScale !== undefined) {
      uGradScale.value = hasAnisotropySupport(renderer) ? SYMBOL_GRAD_SCALE_ANISO : SYMBOL_GRAD_SCALE_FALLBACK;
    }
  }

  setPxPerTile(pxPerTile: number): void {
    this.pxPerTile.value = pxPerTile;
  }

  setEmphasizeMonuments(flag: boolean): void {
    this.emphasizeMonuments = flag;
  }

  /** Rebuilds every place from the live pins, north to south so nearer icons overlap those behind. */
  update({ places, fitPx, allNames, playerTile }: SymbolUpdate): void {
    const seat = (p: MapPlace): number => (p.kind === "great_seat" ? 1 : 0);
    const sorted = [...places].sort((a, b) => a.tile[1] - b.tile[1] || seat(a) - seat(b) || a.id - b.id);
    this.icons.begin();
    this.marks.begin();
    for (const place of sorted) {
      const look = placeMarks(place, { fitPx, allNames, isPlayerPlace: isAtTile(place, playerTile), emphasizeMonuments: this.emphasizeMonuments });
      const x = place.tile[0] + 0.5;
      const y = place.tile[1] + 0.5;
      for (const m of look.marks) this.marks.add(x, y, [[GROUND_MARK[m.shape], m.farPx, m.nearPx, look.revealPx], [m.farAlpha, m.nearAlpha]]);
      for (const i of look.icons) this.icons.add(x, y, [[i.slot, i.farPx, i.nearPx, look.revealPx], [i.farAlpha, i.nearAlpha, i.anchor], i.tint]);
    }
    this.icons.end();
    this.marks.end();
  }
}
