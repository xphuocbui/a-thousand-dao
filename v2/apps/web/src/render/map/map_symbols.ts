/**
 * Complete v1 hand-painted monument, mine, spirit-vein, Great Project, and bespoke place
 * symbol atlas (ALL 81 verified PNGs under `/assets/map/symbols/` packed in a `9x9` CPU atlas
 * uploaded into ONE `ResourceScope`-owned GPU `Texture`).
 *
 * Strictly caches ONLY the CPU offscreen `HTMLCanvasElement` across mounts — never
 * `THREE.Texture` GPU objects (`Δtextures === 0` across 30+ mount/unmount cycles).
 */

import * as THREE from "three";
import type { MapPlacePin } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { loadImageElement, type MapStaticData } from "./map_assets.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { SYMBOL_FRAG, SYMBOL_VERT } from "./map_shaders.js";

const ATLAS_GRID = 9;
const CELL_PX = 80;
const CELL_PAD_PX = 2;
const ATLAS_SIZE_PX = ATLAS_GRID * CELL_PX;
const MAX_SYMBOL_INSTANCES = 520;

/** All 18 top-level `assets/map/symbols/*.png` + all 63 `assets/map/symbols/places/*.png` = 81. */
const PLACE_SYMBOL_IDS: readonly string[] = [
  "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16",
  "17", "18", "19", "20", "21", "22", "23", "24", "25", "26", "27", "28", "29", "184",
  "193", "214", "230", "260", "263", "284", "302", "330", "337", "359", "361", "364",
  "367", "372", "376", "406", "423", "427", "441", "449", "519", "527", "537", "558",
  "565", "874", "948", "1013", "1063", "1105", "1110", "1262", "1328",
];

const TOP_SYMBOL_URLS: readonly string[] = [
  "/assets/map/symbols/great_seat.png", // 0
  "/assets/map/symbols/minor_seat.png", // 1
  "/assets/map/symbols/sect_hall.png", // 2
  "/assets/map/symbols/city.png", // 3
  "/assets/map/symbols/market.png", // 4
  "/assets/map/symbols/town.png", // 5
  "/assets/map/symbols/village.png", // 6
  "/assets/map/symbols/mine.png", // 7
  "/assets/map/symbols/gp_dan_lo.png", // 8
  "/assets/map/symbols/gp_hai_de.png", // 9
  "/assets/map/symbols/gp_ho_thanh_dai_tran.png", // 10
  "/assets/map/symbols/gp_linh_dien.png", // 11
  "/assets/map/symbols/gp_linh_mach_cu.png", // 12
  "/assets/map/symbols/gp_tang_kinh_cac.png", // 13
  "/assets/map/symbols/gp_thien_the.png", // 14
  "/assets/map/symbols/gp_thuong_hoi_quan.png", // 15
  "/assets/map/symbols/gp_tinh_that.png", // 16
  "/assets/map/symbols/gp_tu_linh_dai_tran.png", // 17
];

export const ALL_SYMBOL_URLS: readonly string[] = [
  ...TOP_SYMBOL_URLS,
  ...PLACE_SYMBOL_IDS.map((id) => `/assets/map/symbols/places/${id}.png`),
];

const PLACE_SLOT_OFFSET = TOP_SYMBOL_URLS.length;
const BESPOKE_SLOT_BY_PLACE_ID: Readonly<Record<string, number>> = Object.fromEntries(
  PLACE_SYMBOL_IDS.map((id, idx) => [id, PLACE_SLOT_OFFSET + idx]),
);

const GREAT_SECT_SLOT_BY_KEY: Readonly<Record<string, number>> = {
  prov_thuy_vi: BESPOKE_SLOT_BY_PLACE_ID["1"] ?? 0,
  prov_tung_dao: BESPOKE_SLOT_BY_PLACE_ID["2"] ?? 0,
  prov_bang_tam: BESPOKE_SLOT_BY_PLACE_ID["3"] ?? 0,
  prov_lac_ha: BESPOKE_SLOT_BY_PLACE_ID["4"] ?? 0,
  prov_thien_xu: BESPOKE_SLOT_BY_PLACE_ID["5"] ?? 0,
  prov_phuong_minh: BESPOKE_SLOT_BY_PLACE_ID["6"] ?? 0,
  prov_thinh_vu: BESPOKE_SLOT_BY_PLACE_ID["7"] ?? 0,
};

/** Verified monument coordinates from `assets/map/places/stages/manifest.json` (all 10 Great Projects). */
const GREAT_PROJECT_MONUMENTS: ReadonlyArray<{
  readonly tile: readonly [number, number];
  readonly slot: number;
  readonly farPx: number;
  readonly nearPx: number;
}> = [
  { tile: [256, 72], slot: 8, farPx: 26, nearPx: 46 }, // gp_dan_lo
  { tile: [382, 49], slot: 9, farPx: 28, nearPx: 48 }, // gp_hai_de (north archipelago)
  { tile: [347, 127], slot: 9, farPx: 24, nearPx: 42 }, // gp_hai_de (eastern shore)
  { tile: [281, 182], slot: 10, farPx: 28, nearPx: 48 }, // gp_ho_thanh_dai_tran
  { tile: [198, 205], slot: 11, farPx: 26, nearPx: 44 }, // gp_linh_dien
  { tile: [379, 234], slot: 12, farPx: 28, nearPx: 48 }, // gp_linh_mach_cu
  { tile: [181, 161], slot: 13, farPx: 26, nearPx: 46 }, // gp_tang_kinh_cac
  { tile: [245, 131], slot: 14, farPx: 28, nearPx: 48 }, // gp_thien_the
  { tile: [243, 72], slot: 15, farPx: 24, nearPx: 44 }, // gp_thuong_hoi_quan
  { tile: [370, 140], slot: 16, farPx: 26, nearPx: 44 }, // gp_tinh_that
  { tile: [184, 278], slot: 17, farPx: 28, nearPx: 48 }, // gp_tu_linh_dai_tran
];

/** Verified mine & spirit vein anchor tiles from `assets/map/places/manifest.json`. */
const MINE_TILES: ReadonlyArray<readonly [number, number]> = [
  [148, 100], [137, 124], [218, 150], [429, 121], [228, 221],
  [317, 173], [290, 175], [254, 186], [391, 167], [395, 174],
];

const SPIRIT_VEIN_TILES: ReadonlyArray<readonly [number, number]> = [
  [378, 149], [242, 171], [219, 247], [333, 257], [419, 121], [33, 196], [375, 217],
];

let cachedAtlasPromise: Promise<HTMLCanvasElement | null> | null = null;

/** Loads and packs all 81 real v1 painted symbol PNGs into a single CPU `1152x1152` canvas once. */
export function loadSymbolAtlasCanvas(): Promise<HTMLCanvasElement | null> {
  if (cachedAtlasPromise !== null) {
    return cachedAtlasPromise;
  }
  cachedAtlasPromise = (async (): Promise<HTMLCanvasElement | null> => {
    const images = await Promise.all(ALL_SYMBOL_URLS.map((url) => loadImageElement(url)));
    if (!images.some((img) => img !== null)) {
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
    for (let slot = 0; slot < ALL_SYMBOL_URLS.length; slot += 1) {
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
  readonly isMonument: boolean;
}

function slotForKind(kind: string, hasMarket: boolean, placeId?: string): {
  readonly slot: number;
  readonly farPx: number;
  readonly nearPx: number;
  readonly minZoom: number;
  readonly opacity: number;
  readonly priority: number;
} | null {
  if (placeId !== undefined) {
    const numMatch = /(\d+)$/.exec(placeId);
    const bespoke = numMatch !== null ? BESPOKE_SLOT_BY_PLACE_ID[numMatch[1] ?? ""] : undefined;
    if (bespoke !== undefined) {
      return { slot: bespoke, farPx: 28, nearPx: 50, minZoom: 1.5, opacity: 0.98, priority: 84 };
    }
  }
  switch (kind) {
    case "great_seat":
      return { slot: 0, farPx: 48, nearPx: 78, minZoom: 0.5, opacity: 1.0, priority: 100 };
    case "minor_seat":
      return { slot: 1, farPx: 30, nearPx: 52, minZoom: 0.5, opacity: 0.98, priority: 80 };
    case "sect_hall":
      return { slot: 2, farPx: 26, nearPx: 46, minZoom: 2.3, opacity: 0.96, priority: 68 };
    case "city":
      return { slot: 3, farPx: 28, nearPx: 50, minZoom: 0.5, opacity: 0.98, priority: 74 };
    case "market":
      return { slot: 4, farPx: 26, nearPx: 44, minZoom: 0.5, opacity: 0.96, priority: 64 };
    case "town":
      return { slot: 5, farPx: 18, nearPx: 36, minZoom: 3.1, opacity: 0.92, priority: 44 };
    case "village":
      return { slot: 6, farPx: 14, nearPx: 26, minZoom: 5.2, opacity: 0.85, priority: 20 };
    case "mine":
      return { slot: 7, farPx: 18, nearPx: 32, minZoom: 3.6, opacity: 0.92, priority: 48 };
    case "spirit_vein":
      return { slot: 12, farPx: 22, nearPx: 38, minZoom: 2.8, opacity: 0.94, priority: 58 };
    default:
      if (hasMarket) {
        return { slot: 4, farPx: 20, nearPx: 38, minZoom: 2.2, opacity: 0.92, priority: 55 };
      }
      return null;
  }
}

function tooClose(placed: readonly SymbolRecord[], tx: number, ty: number, minTileDist: number): boolean {
  const minSq = minTileDist * minTileDist;
  for (let i = 0; i < placed.length; i += 1) {
    const p = placed[i]!;
    const dx = p.tileX - tx;
    const dy = p.tileY - ty;
    if (dx * dx + dy * dy < minSq) return true;
  }
  return false;
}

/** Owns the single instanced painted landmark mesh & 81-slot atlas texture inside `MapScene`. */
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
  private emphasizeMonuments = false;

  constructor(scope: ResourceScope, scene: THREE.Scene, pxPerTile: number) {
    const geom = scope.createBufferGeometry();
    geom.setAttribute(
      "position",
      new THREE.BufferAttribute(new Float32Array([-0.5, -0.5, 0, 0.5, -0.5, 0, 0.5, 0.5, 0, -0.5, 0.5, 0]), 3),
    );
    geom.setAttribute("uv", new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2));
    geom.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));

    this.slotAttr = new THREE.InstancedBufferAttribute(this.slots, 1);
    this.pxAttr = new THREE.InstancedBufferAttribute(this.pxRanges, 2);
    this.minZoomAttr = new THREE.InstancedBufferAttribute(this.minZooms, 1);
    this.opacityAttr = new THREE.InstancedBufferAttribute(this.opacities, 1);
    geom.setAttribute("aAtlasSlot", this.slotAttr);
    geom.setAttribute("aPxRange", this.pxAttr);
    geom.setAttribute("aMinZoom", this.minZoomAttr);
    geom.setAttribute("aOpacity", this.opacityAttr);

    const placeholder = scope.createDataTexture(new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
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

  /** Uploads the pre-packed CPU 81-slot atlas canvas into a `ResourceScope`-owned GPU texture. */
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

  setEmphasizeMonuments(flag: boolean): void {
    this.emphasizeMonuments = flag;
  }

  /** Rebuilds instance transforms & sprite slots from great seats, all 10 GPs, mines, veins & live pins. */
  update(staticData: MapStaticData | null, livePlaces: readonly MapPlacePin[]): void {
    const placed: SymbolRecord[] = [];
    const boost = this.emphasizeMonuments ? 1.28 : 1.0;

    if (staticData !== null) {
      for (const prov of staticData.provinces) {
        if (prov.kind !== "great_seat") continue;
        placed.push({
          tileX: prov.centre[0],
          tileY: prov.centre[1],
          slot: GREAT_SECT_SLOT_BY_KEY[prov.key] ?? 0,
          farPx: 50 * boost,
          nearPx: 78 * boost,
          minZoom: 0.5,
          opacity: 1.0,
          priority: 100,
          isMonument: true,
        });
      }
    }

    // All 10 Great Project monument symbols offset slightly if sharing a Great Sect tile.
    for (const gp of GREAT_PROJECT_MONUMENTS) {
      const offset = tooClose(placed, gp.tile[0], gp.tile[1], 4) ? 5 : 0;
      placed.push({
        tileX: gp.tile[0] + offset,
        tileY: gp.tile[1] + (offset > 0 ? 4 : 0),
        slot: gp.slot,
        farPx: gp.farPx * boost,
        nearPx: gp.nearPx * boost,
        minZoom: this.emphasizeMonuments ? 0.5 : 2.2,
        opacity: 0.98,
        priority: 92,
        isMonument: true,
      });
    }

    for (const vein of SPIRIT_VEIN_TILES) {
      if (!tooClose(placed, vein[0], vein[1], 9)) {
        placed.push({
          tileX: vein[0],
          tileY: vein[1],
          slot: 12,
          farPx: 20,
          nearPx: 36,
          minZoom: 2.8,
          opacity: 0.90,
          priority: 62,
          isMonument: true,
        });
      }
    }

    for (const mine of MINE_TILES) {
      if (!tooClose(placed, mine[0], mine[1], 7)) {
        placed.push({
          tileX: mine[0],
          tileY: mine[1],
          slot: 7,
          farPx: 18,
          nearPx: 32,
          minZoom: 3.4,
          opacity: 0.92,
          priority: 52,
          isMonument: false,
        });
      }
    }

    const candidates: SymbolRecord[] = [];
    if (livePlaces.length > 0) {
      for (const p of livePlaces) {
        if (p.kind === "great_seat") continue;
        const spec = slotForKind(p.kind, p.has_market, String(p.id));
        if (spec === null) continue;
        candidates.push({
          tileX: p.tile[0],
          tileY: p.tile[1],
          slot: spec.slot,
          farPx: spec.farPx,
          nearPx: spec.nearPx,
          minZoom: spec.minZoom,
          opacity: this.emphasizeMonuments ? spec.opacity * 0.62 : spec.opacity,
          priority: spec.priority + (p.is_famous ? 12 : 0) + (p.is_seat ? 6 : 0),
          isMonument: false,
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
          isMonument: false,
        });
      }
    }

    candidates.sort((a, b) => b.priority - a.priority);
    for (const c of candidates) {
      if (placed.length >= MAX_SYMBOL_INSTANCES) break;
      const spacing = c.priority >= 70 ? 22 : c.priority >= 55 ? 18 : c.priority >= 40 ? 11 : 7;
      if (tooClose(placed, c.tileX, c.tileY, spacing)) continue;
      placed.push(c);
    }

    placed.sort((a, b) => a.tileY - b.tileY);

    const count = Math.min(placed.length, MAX_SYMBOL_INSTANCES);
    for (let i = 0; i < count; i += 1) {
      const rec = placed[i]!;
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
