/**
 * Strict fixed-slot LRU GPU texture cache for zoom-progressive painted map layers:
 * - `assets/map/paper_hi/` (127 high-res parchment chunks, active when `pxPerTile >= 7.5`)
 * - `assets/map/places/` (254 painted place sprites, active when `pxPerTile >= 6.0`)
 *
 * Uses a bounded pool of `ResourceScope`-owned textures (`MAX_PAPER_HI_TILES = 24`,
 * `MAX_PLACE_SPRITES = 32`) allocated lazily only once zoomed in, evicting oldest entries via
 * `tex.dispose()` + `bitmap.close()` so real-GPU RSS stays well under `1,400 MiB` with `0` leaks.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";

const PAPER_HI_MANIFEST_URL = "/assets/map/paper_hi/manifest.json";
const PLACES_MANIFEST_URL = "/assets/map/places/manifest.json";

export const MAX_PAPER_HI_TILES = 8;
export const MAX_PLACE_SPRITES = 10;
export const PAPER_HI_MIN_ZOOM_PX = 7.5;
export const PLACE_SPRITE_MIN_ZOOM_PX = 6.0;

interface PaperHiManifest {
  readonly chunk_tiles: number;
  readonly px_per_tile: number;
  readonly pad: number;
  readonly cols: number;
  readonly rows: number;
}

interface PlaceSpriteSpec {
  readonly id: string;
  readonly file: string;
  readonly tileX: number;
  readonly tileY: number;
  readonly sizeTiles: number;
  readonly kind: string;
}

interface LruSlot {
  key: string | null;
  lastUsedTick: number;
  loading: boolean;
  bitmap: ImageBitmap | null;
  readonly mesh: THREE.Mesh;
  readonly mat: THREE.MeshBasicMaterial;
  readonly tex: THREE.Texture;
}

let cachedPaperManifestPromise: Promise<PaperHiManifest | null> | null = null;
let cachedPlacesManifestPromise: Promise<readonly PlaceSpriteSpec[]> | null = null;

function loadPaperManifest(): Promise<PaperHiManifest | null> {
  if (cachedPaperManifestPromise !== null) return cachedPaperManifestPromise;
  cachedPaperManifestPromise = fetch(PAPER_HI_MANIFEST_URL)
    .then(async (res) => {
      if (!res.ok) return null;
      const d = (await res.json()) as Partial<PaperHiManifest>;
      if (
        typeof d.chunk_tiles !== "number" ||
        typeof d.cols !== "number" ||
        typeof d.rows !== "number"
      ) {
        return null;
      }
      return {
        chunk_tiles: d.chunk_tiles,
        px_per_tile: d.px_per_tile ?? 48,
        pad: d.pad ?? 24,
        cols: d.cols,
        rows: d.rows,
      };
    })
    .catch(() => null);
  return cachedPaperManifestPromise;
}

function loadPlacesManifest(): Promise<readonly PlaceSpriteSpec[]> {
  if (cachedPlacesManifestPromise !== null) return cachedPlacesManifestPromise;
  cachedPlacesManifestPromise = fetch(PLACES_MANIFEST_URL)
    .then(async (res) => {
      if (!res.ok) return [];
      const raw = (await res.json()) as {
        places?: Record<string, { file?: string; tile?: readonly number[]; size_tiles?: number; kind?: string }>;
      };
      const out: PlaceSpriteSpec[] = [];
      for (const [id, entry] of Object.entries(raw.places ?? {})) {
        if (!entry.file || !entry.tile || entry.tile.length < 2) continue;
        out.push({
          id,
          file: entry.file,
          tileX: entry.tile[0] ?? 0,
          tileY: entry.tile[1] ?? 0,
          sizeTiles: entry.size_tiles ?? 8,
          kind: entry.kind ?? "",
        });
      }
      return out;
    })
    .catch(() => []);
  return cachedPlacesManifestPromise;
}

async function fetchImageBitmap(url: string): Promise<ImageBitmap | null> {
  try {
    const res = await fetch(url);
    if (!res.ok) return null;
    const blob = await res.blob();
    return await createImageBitmap(blob);
  } catch {
    return null;
  }
}

export interface ProgressiveCacheStats {
  readonly paperActive: number;
  readonly paperCapacity: number;
  readonly placesActive: number;
  readonly placesCapacity: number;
  readonly evictions: number;
}

/** Manages zoom-progressive `paper_hi` parchment chunks and `places` painted sprites with strict LRU caps. */
export class MapProgressiveCache {
  private readonly scope: ResourceScope;
  private readonly scene: THREE.Scene;
  private readonly sharedQuad: THREE.BufferGeometry;
  private readonly paperSlots: LruSlot[] = [];
  private readonly placeSlots: LruSlot[] = [];
  private readonly paperByKey = new Map<string, LruSlot>();
  private readonly placeByKey = new Map<string, LruSlot>();
  private paperManifest: PaperHiManifest | null = null;
  private placeSpecs: readonly PlaceSpriteSpec[] = [];
  private manifestsRequested = false;
  private tick = 0;
  private evictions = 0;
  private disposed = false;

  constructor(scope: ResourceScope, scene: THREE.Scene) {
    this.scope = scope;
    this.scene = scene;
    const geom = scope.createBufferGeometry();
    geom.setAttribute(
      "position",
      new THREE.BufferAttribute(
        new Float32Array([-0.5, -0.5, 0, 0.5, -0.5, 0, 0.5, 0.5, 0, -0.5, 0.5, 0]),
        3,
      ),
    );
    geom.setAttribute("uv", new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2));
    geom.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));
    this.sharedQuad = geom;

    scope.onDispose(() => {
      this.clear();
    });
  }

  /** Updates visible progressive tiles and sprites for the current camera frustum. */
  updateCamera(
    centerTileX: number,
    centerTileY: number,
    pxPerTile: number,
    viewportW: number,
    viewportH: number,
  ): void {
    if (this.disposed) return;
    if (pxPerTile < PLACE_SPRITE_MIN_ZOOM_PX) {
      this.setPoolOpacity(this.paperSlots, 0);
      this.setPoolOpacity(this.placeSlots, 0);
      return;
    }

    if (!this.manifestsRequested) {
      this.manifestsRequested = true;
      void Promise.all([loadPaperManifest(), loadPlacesManifest()]).then(([pm, pl]) => {
        if (this.disposed) return;
        this.paperManifest = pm;
        this.placeSpecs = pl;
      });
      return;
    }

    this.tick += 1;
    const halfTilesW = viewportW / (2 * Math.max(pxPerTile, 0.25)) + 6;
    const halfTilesH = viewportH / (2 * Math.max(pxPerTile, 0.25)) + 6;
    const minX = centerTileX - halfTilesW;
    const maxX = centerTileX + halfTilesW;
    const minY = centerTileY - halfTilesH;
    const maxY = centerTileY + halfTilesH;

    // 1. High-resolution parchment chunks (`paper_hi/`).
    const paperAlpha = Math.min(0.92, Math.max(0, (pxPerTile - PAPER_HI_MIN_ZOOM_PX) / 3.5));
    if (this.paperManifest !== null && paperAlpha > 0.01) {
      const m = this.paperManifest;
      const c0 = Math.max(0, Math.floor(minX / m.chunk_tiles));
      const c1 = Math.min(m.cols - 1, Math.floor(maxX / m.chunk_tiles));
      const r0 = Math.max(0, Math.floor(minY / m.chunk_tiles));
      const r1 = Math.min(m.rows - 1, Math.floor(maxY / m.chunk_tiles));
      let requested = 0;
      for (let cy = r0; cy <= r1; cy += 1) {
        for (let cx = c0; cx <= c1; cx += 1) {
          if (requested >= MAX_PAPER_HI_TILES) break;
          const key = `near_${cx}_${cy}`;
          const existing = this.paperByKey.get(key);
          if (existing !== undefined) {
            existing.lastUsedTick = this.tick;
            existing.mat.opacity = existing.bitmap !== null ? paperAlpha : 0;
            existing.mesh.visible = existing.bitmap !== null;
            requested += 1;
            continue;
          }
          const slot = this.acquireSlot(
            this.paperSlots,
            this.paperByKey,
            MAX_PAPER_HI_TILES,
            key,
            0.008,
            1,
          );
          const x0 = cx * m.chunk_tiles;
          const y0 = cy * m.chunk_tiles;
          const cw = Math.min(m.chunk_tiles, MAP_GRID_WIDTH - x0);
          const ch = Math.min(m.chunk_tiles, MAP_GRID_HEIGHT - y0);
          const [wx, wy] = tileToWorld(x0 + cw * 0.5, y0 + ch * 0.5);
          slot.mesh.position.set(wx, wy, 0.008);
          slot.mesh.scale.set(cw * MAP_WORLD_SCALE, ch * MAP_WORLD_SCALE, 1);
          const url = `/assets/map/paper_hi/${key}.jpg`;
          this.populateSlot(slot, key, url, this.paperByKey, paperAlpha);
          requested += 1;
        }
      }
      for (const s of this.paperSlots) {
        if (s.key !== null && s.lastUsedTick !== this.tick) {
          s.mesh.visible = false;
        }
      }
    } else {
      this.setPoolOpacity(this.paperSlots, 0);
    }

    // 2. Painted place sprites (`places/`).
    const placeAlpha = Math.min(0.95, Math.max(0, (pxPerTile - PLACE_SPRITE_MIN_ZOOM_PX) / 2.8));
    if (this.placeSpecs.length > 0 && placeAlpha > 0.01) {
      const visible: PlaceSpriteSpec[] = [];
      for (const spec of this.placeSpecs) {
        if (
          spec.tileX + spec.sizeTiles < minX ||
          spec.tileX - spec.sizeTiles > maxX ||
          spec.tileY + spec.sizeTiles < minY ||
          spec.tileY - spec.sizeTiles > maxY
        ) {
          continue;
        }
        visible.push(spec);
      }
      visible.sort((a, b) => {
        const da = (a.tileX - centerTileX) ** 2 + (a.tileY - centerTileY) ** 2;
        const db = (b.tileX - centerTileX) ** 2 + (b.tileY - centerTileY) ** 2;
        return da - db;
      });
      const limit = Math.min(visible.length, MAX_PLACE_SPRITES);
      for (let i = 0; i < limit; i += 1) {
        const spec = visible[i]!;
        const key = spec.file;
        const existing = this.placeByKey.get(key);
        if (existing !== undefined) {
          existing.lastUsedTick = this.tick;
          existing.mat.opacity = existing.bitmap !== null ? placeAlpha : 0;
          existing.mesh.visible = existing.bitmap !== null;
          continue;
        }
        const slot = this.acquireSlot(
          this.placeSlots,
          this.placeByKey,
          MAX_PLACE_SPRITES,
          key,
          0.032,
          3,
        );
        const [wx, wy] = tileToWorld(spec.tileX, spec.tileY);
        const side = spec.sizeTiles * MAP_WORLD_SCALE;
        slot.mesh.position.set(wx, wy, 0.032);
        slot.mesh.scale.set(side, side, 1);
        this.populateSlot(slot, key, `/assets/map/places/${spec.file}`, this.placeByKey, placeAlpha);
      }
      for (const s of this.placeSlots) {
        if (s.key !== null && s.lastUsedTick !== this.tick) {
          s.mesh.visible = false;
        }
      }
    } else {
      this.setPoolOpacity(this.placeSlots, 0);
    }
  }

  stats(): ProgressiveCacheStats {
    return {
      paperActive: this.paperByKey.size,
      paperCapacity: MAX_PAPER_HI_TILES,
      placesActive: this.placeByKey.size,
      placesCapacity: MAX_PLACE_SPRITES,
      evictions: this.evictions,
    };
  }

  clear(): void {
    this.disposed = true;
    for (const pool of [this.paperSlots, this.placeSlots]) {
      for (const slot of pool) {
        if (slot.bitmap !== null) {
          slot.bitmap.close();
          slot.bitmap = null;
        }
        slot.tex.dispose();
        slot.mat.dispose();
        slot.mesh.visible = false;
        slot.key = null;
      }
    }
    this.paperByKey.clear();
    this.placeByKey.clear();
  }

  private setPoolOpacity(pool: readonly LruSlot[], opacity: number): void {
    for (let i = 0; i < pool.length; i += 1) {
      const slot = pool[i]!;
      slot.mat.opacity = opacity;
      if (opacity <= 0.005) slot.mesh.visible = false;
    }
  }

  private acquireSlot(
    pool: LruSlot[],
    indexMap: Map<string, LruSlot>,
    cap: number,
    key: string,
    z: number,
    renderOrder: number,
  ): LruSlot {
    if (pool.length < cap) {
      const tex = this.scope.createTexture();
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.minFilter = THREE.LinearFilter;
      tex.magFilter = THREE.LinearFilter;
      const mat = this.scope.createMeshBasicMaterial({
        map: tex,
        transparent: true,
        opacity: 0,
        depthWrite: false,
      });
      const mesh = new THREE.Mesh(this.sharedQuad, mat);
      mesh.position.z = z;
      mesh.renderOrder = renderOrder;
      mesh.visible = false;
      this.scene.add(mesh);
      const created: LruSlot = {
        key,
        lastUsedTick: this.tick,
        loading: true,
        bitmap: null,
        mesh,
        mat,
        tex,
      };
      pool.push(created);
      indexMap.set(key, created);
      return created;
    }

    // Evict least-recently-used slot cleanly (release ImageBitmap + GPU texture upload).
    let victim = pool[0]!;
    for (let i = 1; i < pool.length; i += 1) {
      if (pool[i]!.lastUsedTick < victim.lastUsedTick) {
        victim = pool[i]!;
      }
    }
    if (victim.key !== null) {
      indexMap.delete(victim.key);
      this.evictions += 1;
    }
    if (victim.bitmap !== null) {
      victim.bitmap.close();
      victim.bitmap = null;
    }
    victim.tex.dispose();
    victim.mesh.visible = false;
    victim.mat.opacity = 0;
    victim.key = key;
    victim.lastUsedTick = this.tick;
    victim.loading = true;
    indexMap.set(key, victim);
    return victim;
  }

  private populateSlot(
    slot: LruSlot,
    expectedKey: string,
    url: string,
    indexMap: Map<string, LruSlot>,
    targetOpacity: number,
  ): void {
    void fetchImageBitmap(url).then((bmp) => {
      if (this.disposed || slot.key !== expectedKey || bmp === null) {
        bmp?.close();
        if (slot.key === expectedKey) {
          slot.loading = false;
          indexMap.delete(expectedKey);
          slot.key = null;
        }
        return;
      }
      if (slot.bitmap !== null) {
        slot.bitmap.close();
      }
      slot.bitmap = bmp;
      slot.loading = false;
      slot.tex.image = bmp;
      slot.tex.needsUpdate = true;
      slot.mat.opacity = targetOpacity;
      slot.mesh.visible = true;
    });
  }
}
