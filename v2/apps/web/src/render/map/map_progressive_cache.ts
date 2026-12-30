/**
 * Fixed-slot LRU GPU cache of the painted `assets/map/paper_hi/` land chunks.
 *
 * Each chunk is a quad running the terrain's own shader with the terrain's own uniforms; it only swaps
 * the land painting for a sharper one. Political tint, rivers, qi, sea, and highlights therefore stay
 * exactly as they are at every zoom. Pictures are freed from the CPU as soon as they are uploaded.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import {
  MAX_PAPER_HI_TILES,
  PAPER_HI_BUDGET_BYTES,
  paperChunkAlpha,
  paperChunkScale,
  selectPaperChunks,
  shouldEvictPaperChunks,
  type PaperChunk,
  type PaperHiManifest,
  type PaperView,
} from "./map_paper_chunks.js";
import { configureArtTexture, releasePicture, uploadPicture } from "./map_texture_upload.js";

const PAPER_HI_MANIFEST_URL = "/assets/map/paper_hi/manifest.json";
/** Decoding a chunk briefly holds 15 MB, so only a few load at once. */
const MAX_PARALLEL_LOADS = 4;
const REVEAL_MS = 180;
export const PAPER_HI_RETRY_MS = 5000;
export const PAPER_HI_FETCH_TIMEOUT_MS = 15_000;
const RETRY_MS = PAPER_HI_RETRY_MS;
const FETCH_TIMEOUT_MS = PAPER_HI_FETCH_TIMEOUT_MS;

interface ChunkSlot {
  key: string | null;
  scale: 1 | 0.5;
  centerX: number;
  centerY: number;
  lastUsedTick: number;
  state: "empty" | "loading" | "ready";
  bytes: number;
  readyAtMs: number;
  /** Monotonic generation incremented on start/release/evict to ignore stale aborted fetches (`RC607-P1-02`). */
  loadGen: number;
  /** Active in-flight fetch controller for off-screen preemption (`RC15-7A-P1-02`). */
  abortCtrl: AbortController | null;
  readonly mesh: THREE.Mesh;
  readonly tex: THREE.Texture;
  readonly landRect: THREE.Vector4;
  readonly landAlpha: { value: number };
}

export interface ProgressiveCacheStats {
  readonly paperActive: number;
  readonly paperCapacity: number;
  readonly paperBytes: number;
  readonly evictions: number;
  readonly loading: number;
}

let cachedManifest: Promise<PaperHiManifest | null> | null = null;

/**
 * Decouples the shared manifest fetch from any single mount's `AbortSignal` (`RC607-P2-06`).
 * Individual mounts guard with `this.disposed` on await instead of aborting the singleton promise.
 */
function loadManifest(): Promise<PaperHiManifest | null> {
  cachedManifest ??= (async (): Promise<PaperHiManifest | null> => {
    const ctrl = typeof AbortController !== "undefined" ? new AbortController() : null;
    const timer = ctrl !== null ? setTimeout(() => ctrl.abort(), FETCH_TIMEOUT_MS) : null;
    try {
      const res = await fetch(
        PAPER_HI_MANIFEST_URL,
        ctrl === null ? undefined : { signal: ctrl.signal },
      );
      if (!res.ok) return null;
      const d = (await res.json()) as Partial<PaperHiManifest>;
      if (typeof d.chunk_tiles !== "number" || typeof d.cols !== "number" || typeof d.rows !== "number") return null;
      return { chunk_tiles: d.chunk_tiles, px_per_tile: d.px_per_tile ?? 48, pad: d.pad ?? 24, cols: d.cols, rows: d.rows };
    } catch {
      return null;
    } finally {
      if (timer !== null) clearTimeout(timer);
    }
  })().then((manifest) => {
    // A failed fetch must not disable the sharp land for the rest of the session.
    if (manifest === null) cachedManifest = null;
    return manifest;
  });
  return cachedManifest;
}

/** Resets cached manifest promise (used only by unit tests verifying manifest isolation). */
export function resetPaperHiManifestCacheForTest(): void {
  cachedManifest = null;
}

function chunkKey(c: PaperChunk, scale: 1 | 0.5): string {
  return `${c.cx}_${c.cy}@${scale}`;
}

/** Streams, positions, and evicts painted land chunks for one `MapScene` mount. */
export class MapProgressiveCache {
  private readonly scope: ResourceScope;
  private readonly scene: THREE.Scene;
  private readonly renderer: THREE.WebGLRenderer | null;
  private readonly terrain: THREE.ShaderMaterial;
  private readonly quad: THREE.BufferGeometry;
  private readonly slots: ChunkSlot[] = [];
  private readonly byKey = new Map<string, ChunkSlot>();
  private readonly retryAtMs = new Map<string, number>();
  private readonly activeFetches = new Set<AbortController>();
  private readonly onChunkReady: (() => void) | undefined;
  private manifest: PaperHiManifest | null = null;
  private manifestPending = false;
  private manifestRetryAtMs = 0;
  private retryTimerId: ReturnType<typeof setTimeout> | null = null;
  private retryWakeTargetMs = 0;
  private wakePending = false;
  private pendingUpdate = false;
  private prevScale: 1 | 0.5 = 0.5;
  private loading = 0;
  private tick = 0;
  private evictions = 0;
  private reducedMotion = false;
  private disposed = false;

  constructor(
    scope: ResourceScope,
    scene: THREE.Scene,
    terrain: THREE.ShaderMaterial,
    renderer: THREE.WebGLRenderer | null,
    onChunkReady?: () => void,
  ) {
    this.scope = scope;
    this.scene = scene;
    this.terrain = terrain;
    this.renderer = renderer;
    this.onChunkReady = onChunkReady;
    this.quad = scope.createBufferGeometry();
    this.quad.setAttribute(
      "position",
      new THREE.BufferAttribute(new Float32Array([-0.5, -0.5, 0, 0.5, -0.5, 0, 0.5, 0.5, 0, -0.5, 0.5, 0]), 3),
    );
    this.quad.setIndex([0, 1, 2, 0, 2, 3]);
    scope.onDispose(() => { this.clear(); });
  }

  /** Snaps chunks to full opacity immediately under reduced motion so static dirty renders never discard them (`RC7A-P1-08`). */
  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    if (flag) {
      for (const slot of this.slots) {
        if (slot.state === "ready" && slot.readyAtMs > 0) {
          slot.readyAtMs = 0;
          this.pendingUpdate = true;
        }
      }
    }
  }

  /** True when an async manifest/chunk completion or active reveal fade still needs `updateCamera()`. */
  hasPendingWork(): boolean {
    if (this.disposed) return false;
    return this.pendingUpdate || this.slots.some((s) => s.state === "ready" && s.lastUsedTick === this.tick && s.readyAtMs > 0);
  }

  /** Shows, loads, and evicts chunks for the current view. Called every frame. */
  updateCamera(view: PaperView): void {
    if (this.disposed) return;
    this.pendingUpdate = false;
    const alpha = paperChunkAlpha(view);
    const now = performance.now();
    if (alpha <= 0.004) {
      if (shouldEvictPaperChunks(view)) this.releaseAll();
      else this.hideAll();
      return;
    }
    if (this.manifest === null) {
      this.requestManifest(now);
      return;
    }
    this.tick += 1;
    const chunks = selectPaperChunks(this.manifest, view);
    const scale = paperChunkScale(chunks.length, view.pxPerTile, this.renderer?.getPixelRatio() ?? 1, this.prevScale);
    this.prevScale = scale;
    for (const chunk of chunks) {
      const wanted = this.byKey.get(chunkKey(chunk, scale));
      if (wanted !== undefined) wanted.lastUsedTick = this.tick;
      const opposite = this.byKey.get(chunkKey(chunk, scale === 1 ? 0.5 : 1));
      if (wanted !== undefined && wanted.state === "ready" && opposite?.state === "ready") {
        // Both opaque quads ready: snap immediately and drop stand-in so only one quad renders.
        wanted.readyAtMs = 0;
      } else {
        const revealing =
          wanted !== undefined && wanted.state === "ready" && wanted.readyAtMs > 0 && now - wanted.readyAtMs < REVEAL_MS;
        if ((wanted === undefined || wanted.state !== "ready" || revealing) && opposite !== undefined) {
          opposite.lastUsedTick = this.tick;
        }
      }
    }
    for (const chunk of chunks) {
      const key = chunkKey(chunk, scale);
      if (this.byKey.has(key) || (this.retryAtMs.get(key) ?? 0) > now) continue;
      if (this.loading >= MAX_PARALLEL_LOADS) {
        this.abortOffscreenLoadingSlots();
        if (this.loading >= MAX_PARALLEL_LOADS) break;
      }
      const standInKey = chunkKey(chunk, scale === 1 ? 0.5 : 1);
      const slot = this.acquireSlot(
        key,
        this.chunkBytes(this.manifest, chunk, scale),
        scale,
        view.centerTileX,
        view.centerTileY,
        standInKey,
      );
      if (slot === null) break;
      void this.loadChunk(slot, key, chunk, scale, this.manifest);
    }
    for (const slot of this.slots) {
      const shown = slot.state === "ready" && slot.lastUsedTick === this.tick;
      const revealT = slot.readyAtMs === 0 ? 1 : Math.max(0, Math.min(1, (now - slot.readyAtMs) / REVEAL_MS));
      if (!shown || revealT >= 1) slot.readyAtMs = 0;
      const nextAlpha = shown ? alpha * revealT : 0;
      slot.mesh.visible = shown && nextAlpha > 0.004;
      slot.landAlpha.value = nextAlpha;
    }
  }

  stats(): ProgressiveCacheStats {
    return { paperActive: this.slots.filter((s) => s.state === "ready").length, paperCapacity: MAX_PAPER_HI_TILES, paperBytes: this.usedBytes(), evictions: this.evictions, loading: this.loading };
  }

  /** Returns the current retry backoff timestamp (`0` when clear; used by tests/diagnostics). */
  getRetryAtMs(key: string): number { return this.retryAtMs.get(key) ?? 0; }
  /** Returns the current slot state for `key` (`"empty"` when uncached). */
  getSlotState(key: string): "empty" | "loading" | "ready" { return this.byKey.get(key)?.state ?? "empty"; }
  /** Returns slot reveal/alpha snapshot for `key` (used by regression tests). */
  getSlotSnapshot(key: string): { readonly state: "empty" | "loading" | "ready"; readonly readyAtMs: number; readonly landAlpha: number; readonly bytes: number } | null {
    const s = this.byKey.get(key);
    return s === undefined ? null : { state: s.state, readyAtMs: s.readyAtMs, landAlpha: s.landAlpha.value, bytes: s.bytes };
  }

  clear(): void {
    this.disposed = true;
    this.pendingUpdate = false;
    this.cancelRetryTimer();
    for (const ctrl of this.activeFetches) ctrl.abort();
    this.activeFetches.clear();
    this.loading = 0;
    for (const slot of this.slots) {
      slot.loadGen += 1;
      slot.abortCtrl = null;
      releasePicture(slot.tex.image); slot.tex.image = null; slot.tex.dispose();
      slot.mesh.visible = false; slot.key = null; slot.state = "empty"; slot.bytes = 0;
    }
    this.byKey.clear();
    this.retryAtMs.clear();
  }

  /** Alias for `clear()` so callers/tests can dispose the cache directly (`RC15-7A-P1-02`). */
  dispose(): void { this.clear(); }

  private cancelRetryTimer(): void {
    if (this.retryTimerId !== null) {
      clearTimeout(this.retryTimerId);
      this.retryTimerId = null;
    }
    this.retryWakeTargetMs = 0;
  }

  private scheduleWake(): void {
    if (this.disposed) return;
    this.pendingUpdate = true;
    if (this.wakePending || this.onChunkReady === undefined) return;
    this.wakePending = true;
    queueMicrotask(() => {
      this.wakePending = false;
      if (!this.disposed) this.onChunkReady?.();
    });
  }

  private scheduleRetryWake(targetMs: number): void {
    if (this.disposed || this.onChunkReady === undefined) return;
    if (this.retryTimerId !== null && this.retryWakeTargetMs <= targetMs) return;
    this.cancelRetryTimer();
    this.retryWakeTargetMs = targetMs;
    const delayMs = Math.max(1, Math.ceil(targetMs - performance.now()));
    this.retryTimerId = setTimeout(() => {
      const firedTarget = this.retryWakeTargetMs;
      this.retryTimerId = null;
      this.retryWakeTargetMs = 0;
      if (this.disposed) return;
      this.pendingUpdate = true;
      this.onChunkReady?.();
      this.armNextRetryTimer(firedTarget);
    }, delayMs);
  }

  private armNextRetryTimer(afterMs: number): void {
    if (this.disposed || this.onChunkReady === undefined) return;
    let nextTarget = Infinity;
    if (this.manifest === null && this.manifestRetryAtMs > afterMs) {
      nextTarget = Math.min(nextTarget, this.manifestRetryAtMs);
    }
    for (const ts of this.retryAtMs.values()) {
      if (ts > afterMs) nextTarget = Math.min(nextTarget, ts);
    }
    if (Number.isFinite(nextTarget)) this.scheduleRetryWake(nextTarget);
  }

  private abortOffscreenLoadingSlots(): void {
    for (const slot of this.slots) {
      if (slot.state === "loading" && slot.lastUsedTick !== this.tick) {
        this.release(slot);
      }
    }
  }

  private requestManifest(now: number): void {
    if (this.manifestPending || now < this.manifestRetryAtMs) return;
    this.manifestPending = true;
    void loadManifest().then((manifest) => {
      if (this.disposed) return;
      this.manifestPending = false;
      this.manifest = manifest;
      if (manifest === null) {
        this.manifestRetryAtMs = performance.now() + RETRY_MS;
        this.scheduleRetryWake(this.manifestRetryAtMs);
      } else {
        this.pendingUpdate = true;
        this.onChunkReady?.();
      }
    });
  }

  private hideAll(): void {
    for (const slot of this.slots) {
      if (slot.state === "loading") this.release(slot);
      else { slot.mesh.visible = false; slot.landAlpha.value = 0; slot.readyAtMs = 0; }
    }
  }

  /** Releases all cached chunk GPU textures and aborts pending chunk fetches when zoomed back out. */
  private releaseAll(): void {
    if (this.manifest === null) return;
    for (const ctrl of this.activeFetches) ctrl.abort();
    this.activeFetches.clear();
    this.loading = 0;
    for (const slot of this.slots) {
      if (slot.state !== "empty") this.release(slot);
    }
    this.byKey.clear();
  }

  private usedBytes(): number {
    return this.slots.reduce((sum, s) => sum + s.bytes, 0);
  }

  private pictureSize(m: PaperHiManifest, c: PaperChunk, scale: number): readonly [number, number] {
    return [
      Math.round((c.tilesW * m.px_per_tile + 2 * m.pad) * scale),
      Math.round((c.tilesH * m.px_per_tile + 2 * m.pad) * scale),
    ];
  }

  private chunkBytes(m: PaperHiManifest, c: PaperChunk, scale: number): number {
    const [w, h] = this.pictureSize(m, c, scale);
    return w * h * 4;
  }

  /**
   * Finds room for a chunk while verifying budget feasibility BEFORE evicting any ready
   * opposite-scale stand-in (`RC607-P1-01`). Ready stand-ins for the same chunk stay intact
   * until the replacement upload completes (atomic swap).
   */
  private acquireSlot(
    key: string,
    bytes: number,
    targetScale: 1 | 0.5,
    centerTileX: number,
    centerTileY: number,
    protectedStandInKey: string,
  ): ChunkSlot | null {
    if (bytes > PAPER_HI_BUDGET_BYTES) return null;
    const offscreenLoading = this.slots
      .filter((s) => s.state === "loading" && s.lastUsedTick !== this.tick)
      .sort((a, b) => a.lastUsedTick - b.lastUsedTick);
    const unusedCandidates = this.slots
      .filter((s) => s.state === "ready" && s.lastUsedTick !== this.tick)
      .sort((a, b) => a.lastUsedTick - b.lastUsedTick);
    const standInCandidates = this.slots
      .filter((s) => s.state === "ready" && s.scale !== targetScale && s.lastUsedTick === this.tick && s.key !== protectedStandInKey)
      .sort((a, b) => {
        const da = (a.centerX - centerTileX) ** 2 + (a.centerY - centerTileY) ** 2;
        const db = (b.centerX - centerTileX) ** 2 + (b.centerY - centerTileY) ** 2;
        return db - da || a.lastUsedTick - b.lastUsedTick;
      });
    const orderedVictims = [...offscreenLoading, ...unusedCandidates, ...standInCandidates];
    const neededEvictions: ChunkSlot[] = [];
    let projectedBytes = this.usedBytes();
    for (const candidate of orderedVictims) {
      if (projectedBytes + bytes <= PAPER_HI_BUDGET_BYTES) break;
      neededEvictions.push(candidate);
      projectedBytes -= candidate.bytes;
    }
    if (projectedBytes + bytes > PAPER_HI_BUDGET_BYTES) {
      // Budget cannot fit this chunk even after eligible evictions: keep existing ready stand-ins intact.
      return null;
    }
    for (const victim of neededEvictions) {
      if (victim.state === "loading") this.release(victim);
      else this.evict(victim);
    }
    let slot = this.slots.find((s) => s.state === "empty");
    if (slot === undefined && this.slots.length < MAX_PAPER_HI_TILES) slot = this.createSlot();
    if (slot === undefined) {
      const slotVictim =
        this.slots
          .filter((s) => s.state === "loading" && s.lastUsedTick !== this.tick)
          .sort((a, b) => a.lastUsedTick - b.lastUsedTick)[0] ??
        this.slots
          .filter((s) => s.state === "ready" && s.lastUsedTick !== this.tick)
          .sort((a, b) => a.lastUsedTick - b.lastUsedTick)[0] ??
        this.slots
          .filter((s) => s.state === "ready" && s.scale !== targetScale && s.key !== protectedStandInKey)
          .sort((a, b) => {
            const da = (a.centerX - centerTileX) ** 2 + (a.centerY - centerTileY) ** 2;
            const db = (b.centerX - centerTileX) ** 2 + (b.centerY - centerTileY) ** 2;
            return db - da || a.lastUsedTick - b.lastUsedTick;
          })[0];
      if (slotVictim === undefined) return null;
      if (slotVictim.state === "loading") this.release(slotVictim);
      else this.evict(slotVictim);
      slot = slotVictim;
    }
    slot.loadGen += 1;
    slot.key = key;
    slot.scale = targetScale;
    slot.state = "loading";
    slot.bytes = bytes;
    slot.lastUsedTick = this.tick;
    this.byKey.set(key, slot);
    return slot;
  }

  private evict(slot: ChunkSlot): void {
    this.release(slot);
    this.evictions += 1;
  }

  private release(slot: ChunkSlot): void {
    slot.loadGen += 1;
    if (slot.abortCtrl !== null) {
      const ctrl = slot.abortCtrl;
      slot.abortCtrl = null;
      if (this.activeFetches.delete(ctrl)) {
        this.loading = Math.max(0, this.loading - 1);
      }
      ctrl.abort();
    }
    if (slot.key !== null) this.byKey.delete(slot.key);
    releasePicture(slot.tex.image); slot.tex.image = null; slot.tex.dispose();
    slot.mesh.visible = false; slot.landAlpha.value = 0; slot.readyAtMs = 0;
    slot.key = null; slot.state = "empty"; slot.bytes = 0;
  }

  private createSlot(): ChunkSlot {
    const tex = this.scope.createTexture();
    configureArtTexture(tex, this.renderer);
    const landRect = new THREE.Vector4();
    const landAlpha = { value: 0 };
    const mat = this.scope.createShaderMaterial({
      vertexShader: this.terrain.vertexShader,
      fragmentShader: this.terrain.fragmentShader,
      depthTest: true,
      depthWrite: true,
      depthFunc: THREE.LessEqualDepth,
      // Sharing the terrain's uniform objects keeps time, lens, zoom, and highlights in step.
      uniforms: { ...this.terrain.uniforms, uIsChunk: { value: 1 }, uLandTex: { value: tex }, uLandRect: { value: landRect }, uLandAlpha: landAlpha },
    });
    const mesh = new THREE.Mesh(this.quad, mat);
    mesh.renderOrder = MAP_RENDER_ORDER.terrainChunk;
    mesh.frustumCulled = false;
    mesh.visible = false;
    mesh.userData["chunk"] = true;
    this.scene.add(mesh);
    const slot: ChunkSlot = { key: null, scale: 0.5, centerX: 0, centerY: 0, lastUsedTick: 0, state: "empty", bytes: 0, readyAtMs: 0, loadGen: 0, abortCtrl: null, mesh, tex, landRect, landAlpha };
    this.slots.push(slot);
    return slot;
  }

  private failChunk(slot: ChunkSlot, key: string, retry: boolean): void {
    if (retry) {
      const nextRetry = performance.now() + RETRY_MS;
      this.retryAtMs.set(key, nextRetry);
      this.scheduleRetryWake(nextRetry);
    }
    this.release(slot);
    this.scheduleWake();
  }

  private async loadChunk(slot: ChunkSlot, key: string, chunk: PaperChunk, scale: 1 | 0.5, m: PaperHiManifest): Promise<void> {
    const myGen = slot.loadGen;
    this.loading += 1;
    const ctrl = new AbortController();
    slot.abortCtrl = ctrl;
    this.activeFetches.add(ctrl);
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      ctrl.abort();
    }, FETCH_TIMEOUT_MS);
    let bitmap: ImageBitmap | null = null;
    let aborted = false;
    try {
      const res = await fetch(`/assets/map/paper_hi/near_${chunk.cx}_${chunk.cy}.jpg`, { signal: ctrl.signal });
      if (ctrl.signal.aborted) {
        aborted = true;
      } else if (res.ok) {
        const [resizeWidth, resizeHeight] = this.pictureSize(m, chunk, scale);
        bitmap = await createImageBitmap(await res.blob(), {
          imageOrientation: "flipY",
          ...(scale === 1 ? {} : { resizeWidth, resizeHeight, resizeQuality: "high" as const }),
        });
      }
    } catch (err: unknown) {
      bitmap = null;
      aborted = ctrl.signal.aborted || (err instanceof Error && err.name === "AbortError");
    } finally {
      clearTimeout(timer);
      if (slot.abortCtrl === ctrl) slot.abortCtrl = null;
      if (this.activeFetches.delete(ctrl)) {
        this.loading = Math.max(0, this.loading - 1);
      }
    }
    // Deliberate cancellation (`releaseAll`/`clear`/`evict`) always bumps `loadGen` or clears `slot.key`;
    // timeout aborts keep `loadGen === myGen` so they must fall through and release the slot (`RC7A-P1-02`).
    if (this.disposed || slot.loadGen !== myGen || slot.key !== key) {
      bitmap?.close();
      if (!this.disposed) this.scheduleWake();
      return;
    }
    if (bitmap === null || timedOut) {
      bitmap?.close();
      this.failChunk(slot, key, !aborted || timedOut);
      return;
    }
    const opposite = this.byKey.get(chunkKey(chunk, scale === 1 ? 0.5 : 1));
    // Never let a stale opposite-scale fetch evict a ready target-scale chunk (`RC7A-P1-03`).
    if (scale !== this.prevScale && opposite !== undefined && opposite !== slot && opposite.state === "ready") {
      bitmap.close();
      this.release(slot);
      this.scheduleWake();
      return;
    }
    const cxTile = chunk.x0 + chunk.tilesW * 0.5;
    const cyTile = chunk.y0 + chunk.tilesH * 0.5;
    slot.centerX = cxTile;
    slot.centerY = cyTile;
    const [wx, wy] = tileToWorld(cxTile, cyTile);
    slot.mesh.position.set(wx, wy, 0);
    slot.mesh.scale.set(chunk.tilesW * MAP_WORLD_SCALE, chunk.tilesH * MAP_WORLD_SCALE, 1);
    slot.mesh.renderOrder = scale === 1 ? MAP_RENDER_ORDER.terrainChunk + 0.01 : MAP_RENDER_ORDER.terrainChunk;
    // The picture carries `pad` extra pixels on every side, so neighbours filter across the seam.
    const padTiles = m.pad / m.px_per_tile;
    slot.landRect.set(chunk.x0 - padTiles, chunk.y0 - padTiles, 1 / (chunk.tilesW + 2 * padTiles), 1 / (chunk.tilesH + 2 * padTiles));
    const ctxLost = this.renderer?.getContext?.()?.isContextLost?.() ?? false;
    if (ctxLost) bitmap.close();
    if (ctxLost || !uploadPicture(slot.tex, bitmap, this.renderer, this.scope)) {
      this.failChunk(slot, key, true);
      return;
    }
    slot.state = "ready";
    this.retryAtMs.delete(key);
    // Atomic swap: snap straight to full opacity and release the replaced same-chunk stand-in only when active scale matches.
    if (scale === this.prevScale && opposite !== undefined && opposite !== slot && opposite.state === "ready") {
      slot.readyAtMs = 0;
      this.release(opposite);
    } else {
      slot.readyAtMs = this.reducedMotion ? 0 : performance.now();
    }
    this.pendingUpdate = true;
    this.onChunkReady?.();
  }
}
