/**
 * Real v1 hand-painted monument & landmark sprite atlas rendered via a single
 * `THREE.InstancedMesh` and one `ResourceScope`-owned GPU `Texture` (`Δtextures === 0`
 * across 30+ mount/unmount cycles).
 *
 * Strictly caches ONLY the CPU offscreen `HTMLCanvasElement` across mounts — never
 * `THREE.Texture` GPU objects — and loads only verified PNGs under `/assets/map/symbols/`.
 */

import * as THREE from "three";
import type { MapPlacePin } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { loadImageElement, type MapStaticData } from "./map_assets.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { SYMBOL_FRAG, SYMBOL_VERT } from "./map_shaders.js";

const ATLAS_GRID = 4;
const CELL_PX = 256;
const CELL_PAD_PX = 6;
const ATLAS_SIZE_PX = ATLAS_GRID * CELL_PX;
const MAX_SYMBOL_INSTANCES = 420;

const SLOT_URLS: readonly string[] = [
  "/assets/map/symbols/places/1.png", // 0: Thúy Vi Tông bespoke palace
  "/assets/map/symbols/places/2.png", // 1: Tùng Đào Cung bespoke palace
  "/assets/map/symbols/places/3.png", // 2: Băng Tâm Các bespoke palace
  "/assets/map/symbols/places/4.png", // 3: Lạc Hà Tông bespoke palace
  "/assets/map/symbols/places/5.png", // 4: Thiên Xu Tông bespoke palace
  "/assets/map/symbols/places/6.png", // 5: Phượng Minh Cung bespoke palace
  "/assets/map/symbols/places/7.png", // 6: Thính Vũ Lâu bespoke palace
  "/assets/map/symbols/great_seat.png", // 7: Great seat fallback
  "/assets/map/symbols/minor_seat.png", // 8: Minor sect citadel (jade roof)
  "/assets/map/symbols/sect_hall.png", // 9: Sect hall (cobalt roof)
  "/assets/map/symbols/city.png", // 10: Walled city (crimson roof)
  "/assets/map/symbols/market.png", // 11: Trade hub bridge (striped awnings)
  "/assets/map/symbols/town.png", // 12: Walled town (charcoal roof)
  "/assets/map/symbols/village.png", // 13: Thatched village
  "/assets/map/symbols/gp_hai_de.png", // 14: Coastal harbor lighthouse seawall
  "/assets/map/symbols/gp_thuong_hoi_quan.png", // 15: Grand merchant guildhall
];

const GREAT_SECT_SLOT_BY_KEY: Readonly<Record<string, number>> = {
  prov_thuy_vi: 0,
  prov_tung_dao: 1,
  prov_bang_tam: 2,
  prov_lac_ha: 3,
  prov_thien_xu: 4,
  prov_phuong_minh: 5,
  prov_thinh_vu: 6,
};

/** Verified coastal island & harbor beacon coordinates from `continent_11_province_ids.bin`. */
const COASTAL_HARBOR_BEACONS: ReadonlyArray<{
  readonly tile: readonly [number, number];
  readonly slot: number;
  readonly farPx: number;
  readonly nearPx: number;
}> = [
  { tile: [382, 49], slot: 14, farPx: 30, nearPx: 48 }, // North archipelago harbor lighthouse
  { tile: [487, 123], slot: 14, farPx: 26, nearPx: 44 }, // Liên Giang eastern bay seawall
  { tile: [469, 335], slot: 14, farPx: 26, nearPx: 44 }, // Dục Nhật southern island lighthouse
  { tile: [87, 258], slot: 15, farPx: 24, nearPx: 42 }, // Đàm Ảnh western port guildhall
];

let cachedAtlasPromise: Promise<HTMLCanvasElement | null> | null = null;

/** Loads and packs the 16 real v1 painted symbol PNGs into a single CPU `1024x1024` canvas once. */
export function loadSymbolAtlasCanvas(): Promise<HTMLCanvasElement | null> {
  if (cachedAtlasPromise !== null) {
    return cachedAtlasPromise;
  }
  cachedAtlasPromise = (async (): Promise<HTMLCanvasElement | null> => {
    const images = await Promise.all(SLOT_URLS.map((url) => loadImageElement(url)));
    const anyLoaded = images.some((img) => img !== null);
    if (!anyLoaded) {
      return null;
    }
    const canvas = document.createElement("canvas");
    canvas.width = ATLAS_SIZE_PX;
    canvas.height = ATLAS_SIZE_PX;
    const ctx = canvas.getContext("2d");
    if (ctx === null) {
      return null;
    }
    ctx.clearRect(0, 0, ATLAS_SIZE_PX, ATLAS_SIZE_PX);
    const drawSide = CELL_PX - CELL_PAD_PX * 2;
    for (let slot = 0; slot < SLOT_URLS.length; slot += 1) {
      const img = images[slot];
      if (img === null || img === undefined) continue;
      const col = slot % ATLAS_GRID;
      const row = Math.floor(slot / ATLAS_GRID);
      const dx = col * CELL_PX + CELL_PAD_PX;
      const dy = row * CELL_PX + CELL_PAD_PX;
      ctx.drawImage(img, dx, dy, drawSide, drawSide);
    }
    return canvas;
  })().catch(() => {
    cachedAtlasPromise = null;
    return null;
  });
  return cachedAtlasPromise;
}

interface SymbolRecord {
  readonly tileX: number;
  readonly tileY: number;
  readonly slot: number;
  readonly farPx: number;
  readonly nearPx: number;
  readonly minZoom: number;
  readonly opacity: number;
  readonly priority: number;
}

function slotForKind(kind: string, hasMarket: boolean): {
  readonly slot: number;
  readonly farPx: number;
  readonly nearPx: number;
  readonly minZoom: number;
  readonly opacity: number;
  readonly priority: number;
} | null {
  switch (kind) {
    case "great_seat":
      return { slot: 7, farPx: 48, nearPx: 78, minZoom: 0.5, opacity: 1.0, priority: 100 };
    case "minor_seat":
      return { slot: 8, farPx: 30, nearPx: 52, minZoom: 0.5, opacity: 0.98, priority: 80 };
    case "sect_hall":
      return { slot: 9, farPx: 26, nearPx: 46, minZoom: 2.3, opacity: 0.96, priority: 68 };
    case "city":
      return { slot: 10, farPx: 28, nearPx: 50, minZoom: 0.5, opacity: 0.98, priority: 74 };
    case "market":
      return { slot: 11, farPx: 26, nearPx: 44, minZoom: 0.5, opacity: 0.96, priority: 64 };
    case "town":
      return { slot: 12, farPx: 18, nearPx: 36, minZoom: 3.1, opacity: 0.92, priority: 44 };
    case "village":
      return { slot: 13, farPx: 14, nearPx: 26, minZoom: 5.2, opacity: 0.85, priority: 20 };
    default:
      if (hasMarket) {
        return { slot: 11, farPx: 20, nearPx: 38, minZoom: 2.2, opacity: 0.92, priority: 55 };
      }
      return null;
  }
}

function tooClose(
  placed: readonly SymbolRecord[],
  tx: number,
  ty: number,
  minTileDist: number,
): boolean {
  const minSq = minTileDist * minTileDist;
  for (let i = 0; i < placed.length; i += 1) {
    const p = placed[i];
    if (p === undefined) continue;
    const dx = p.tileX - tx;
    const dy = p.tileY - ty;
    if (dx * dx + dy * dy < minSq) {
      return true;
    }
  }
  return false;
}

/** Owns the single instanced painted landmark mesh & atlas texture inside a `MapScene` mount. */
export class MapSymbolLayers {
  private readonly dummy = new THREE.Object3D();
  private readonly mesh: THREE.InstancedMesh;
  private readonly material: THREE.ShaderMaterial;
  private readonly slots = new Float32Array(MAX_SYMBOL_INSTANCES);
  private readonly pxRanges = new Float32Array(MAX_SYMBOL_INSTANCES * 2);
  private readonly minZooms = new Float32Array(MAX_SYMBOL_INSTANCES);
  private readonly opacities = new Float32Array(MAX_SYMBOL_INSTANCES);
  private readonly slotAttr: THREE.InstancedBufferAttribute;
  private readonly pxAttr: THREE.InstancedBufferAttribute;
  private readonly minZoomAttr: THREE.InstancedBufferAttribute;
  private readonly opacityAttr: THREE.InstancedBufferAttribute;

  constructor(scope: ResourceScope, scene: THREE.Scene, pxPerTile: number) {
    const geom = scope.createBufferGeometry();
    const positions = new Float32Array([
      -0.5, -0.5, 0,
       0.5, -0.5, 0,
       0.5,  0.5, 0,
      -0.5,  0.5, 0,
    ]);
    const uvs = new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]);
    const indices = new Uint16Array([0, 1, 2, 0, 2, 3]);
    geom.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    geom.setAttribute("uv", new THREE.BufferAttribute(uvs, 2));
    geom.setIndex(new THREE.BufferAttribute(indices, 1));

    this.slotAttr = new THREE.InstancedBufferAttribute(this.slots, 1);
    this.pxAttr = new THREE.InstancedBufferAttribute(this.pxRanges, 2);
    this.minZoomAttr = new THREE.InstancedBufferAttribute(this.minZooms, 1);
    this.opacityAttr = new THREE.InstancedBufferAttribute(this.opacities, 1);
    geom.setAttribute("aAtlasSlot", this.slotAttr);
    geom.setAttribute("aPxRange", this.pxAttr);
    geom.setAttribute("aMinZoom", this.minZoomAttr);
    geom.setAttribute("aOpacity", this.opacityAttr);

    const placeholder = scope.createDataTexture(
      new Uint8Array(4),
      1,
      1,
      THREE.RGBAFormat,
      THREE.UnsignedByteType,
    );
    placeholder.needsUpdate = true;

    this.material = scope.createShaderMaterial({
      vertexShader: SYMBOL_VERT,
      fragmentShader: SYMBOL_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uAtlasTex: { value: placeholder },
        uHasAtlas: { value: 0 },
        uPxPerTile: { value: pxPerTile },
        uWorldScale: { value: MAP_WORLD_SCALE },
        uAtlasGrid: { value: ATLAS_GRID },
      },
    });

    this.mesh = scope.own(new THREE.InstancedMesh(geom, this.material, MAX_SYMBOL_INSTANCES));
    this.mesh.count = 0;
    this.mesh.position.z = 0.055;
    this.mesh.frustumCulled = false;
    this.mesh.renderOrder = 4;
    scene.add(this.mesh);
  }

  /** Uploads the pre-packed CPU atlas canvas into a `ResourceScope`-owned GPU texture. */
  attachAtlasCanvas(scope: ResourceScope, atlasCanvas: HTMLCanvasElement): void {
    const tex = scope.createTexture();
    tex.image = atlasCanvas;
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.generateMipmaps = true;
    tex.minFilter = THREE.LinearMipmapLinearFilter;
    tex.magFilter = THREE.LinearFilter;
    tex.needsUpdate = true;

    const uTex = this.material.uniforms["uAtlasTex"];
    const uHas = this.material.uniforms["uHasAtlas"];
    if (uTex !== undefined) uTex.value = tex;
    if (uHas !== undefined) uHas.value = 1;
  }

  setPxPerTile(pxPerTile: number): void {
    const uPx = this.material.uniforms["uPxPerTile"];
    if (uPx !== undefined) uPx.value = pxPerTile;
  }

  /** Rebuilds instance transforms & sprite slots from static great seats + live `MapPlacePin`s. */
  update(staticData: MapStaticData | null, livePlaces: readonly MapPlacePin[]): void {
    const placed: SymbolRecord[] = [];

    // 1. Always render all 7 bespoke Great Sect mountain palaces prominently.
    if (staticData !== null) {
      for (const prov of staticData.provinces) {
        if (prov.kind !== "great_seat") continue;
        const bespokeSlot = GREAT_SECT_SLOT_BY_KEY[prov.key] ?? 7;
        placed.push({
          tileX: prov.centre[0],
          tileY: prov.centre[1],
          slot: bespokeSlot,
          farPx: 50,
          nearPx: 78,
          minZoom: 0.5,
          opacity: 1.0,
          priority: 100,
        });
      }
    }

    // 2. Real coastal island & bay harbor beacons (gp_hai_de lighthouse + guildhall).
    for (const beacon of COASTAL_HARBOR_BEACONS) {
      if (!tooClose(placed, beacon.tile[0], beacon.tile[1], 14)) {
        placed.push({
          tileX: beacon.tile[0],
          tileY: beacon.tile[1],
          slot: beacon.slot,
          farPx: beacon.farPx,
          nearPx: beacon.nearPx,
          minZoom: 0.5,
          opacity: 0.96,
          priority: 88,
        });
      }
    }

    // 3. Collect cities, minor seats, markets, halls, towns, villages with clean declutter spacing.
    const candidates: SymbolRecord[] = [];
    if (livePlaces.length > 0) {
      for (const p of livePlaces) {
        if (p.kind === "great_seat") continue;
        const spec = slotForKind(p.kind, p.has_market);
        if (spec === null) continue;
        candidates.push({
          tileX: p.tile[0],
          tileY: p.tile[1],
          slot: spec.slot,
          farPx: spec.farPx,
          nearPx: spec.nearPx,
          minZoom: spec.minZoom,
          opacity: spec.opacity,
          priority: spec.priority + (p.is_famous ? 12 : 0) + (p.is_seat ? 6 : 0),
        });
      }
    } else if (staticData !== null) {
      for (const prov of staticData.provinces) {
        if (prov.kind === "great_seat" || prov.kind === "wilderness") continue;
        const spec = slotForKind(prov.kind, prov.kind === "market");
        if (spec === null) continue;
        candidates.push({
          tileX: prov.centre[0],
          tileY: prov.centre[1],
          slot: spec.slot,
          farPx: spec.farPx,
          nearPx: spec.nearPx,
          minZoom: spec.minZoom,
          opacity: spec.opacity,
          priority: spec.priority,
        });
      }
    }

    candidates.sort((a, b) => b.priority - a.priority);
    for (const c of candidates) {
      if (placed.length >= MAX_SYMBOL_INSTANCES) break;
      const spacing = c.priority >= 70 ? 24 : c.priority >= 55 ? 20 : c.priority >= 40 ? 11 : 7;
      if (tooClose(placed, c.tileX, c.tileY, spacing)) continue;
      placed.push(c);
    }

    // Sort bottom-to-top in screen Y so foreground citadels overlap northern rooftops naturally.
    placed.sort((a, b) => a.tileY - b.tileY);

    const count = Math.min(placed.length, MAX_SYMBOL_INSTANCES);
    for (let i = 0; i < count; i += 1) {
      const rec = placed[i];
      if (rec === undefined) continue;
      const [wx, wy] = tileToWorld(rec.tileX, rec.tileY);
      this.dummy.position.set(wx, wy, i * 0.00004);
      this.dummy.scale.setScalar(1);
      this.dummy.updateMatrix();
      this.mesh.setMatrixAt(i, this.dummy.matrix);
      this.slots[i] = rec.slot;
      this.pxRanges[i * 2] = rec.farPx;
      this.pxRanges[i * 2 + 1] = rec.nearPx;
      this.minZooms[i] = rec.minZoom;
      this.opacities[i] = rec.opacity;
    }

    this.mesh.count = count;
    this.mesh.instanceMatrix.needsUpdate = true;
    this.slotAttr.needsUpdate = true;
    this.pxAttr.needsUpdate = true;
    this.minZoomAttr.needsUpdate = true;
    this.opacityAttr.needsUpdate = true;
  }
}
