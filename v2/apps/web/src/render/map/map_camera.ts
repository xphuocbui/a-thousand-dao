/**
 * Pure 2D pan/zoom camera state mapping the 540x360 continent tile grid into
 * WebGL world units compatible with `WebGLHost`'s single `PerspectiveCamera`.
 */

export const MAP_GRID_WIDTH = 540;
export const MAP_GRID_HEIGHT = 360;
export const MAP_WORLD_SCALE = 0.05;
export const MAP_WORLD_WIDTH = MAP_GRID_WIDTH * MAP_WORLD_SCALE;
export const MAP_WORLD_HEIGHT = MAP_GRID_HEIGHT * MAP_WORLD_SCALE;
export const DRAG_THRESHOLD_PX = 10;

const CAMERA_FOV_DEG = 45;
const TAN_HALF_FOV = Math.tan((CAMERA_FOV_DEG * Math.PI) / 360);
const MIN_ZOOM_PX = 1.2;
const MAX_ZOOM_PX = 36.0;

export interface MapCameraSnapshot {
  readonly centerTileX: number;
  readonly centerTileY: number;
  readonly pxPerTile: number;
  readonly viewportWidth: number;
  readonly viewportHeight: number;
  readonly cameraX: number;
  readonly cameraY: number;
  readonly cameraZ: number;
}

/** Maps a continent tile `[0..540, 0..360]` (`y=0` top) into Three.js world `(x, y, 0)`. */
export function tileToWorld(tileX: number, tileY: number): readonly [number, number] {
  return [
    (tileX - MAP_GRID_WIDTH * 0.5) * MAP_WORLD_SCALE,
    (MAP_GRID_HEIGHT * 0.5 - tileY) * MAP_WORLD_SCALE,
  ];
}

/** Inverse of `tileToWorld`. */
export function worldToTile(worldX: number, worldY: number): readonly [number, number] {
  return [
    worldX / MAP_WORLD_SCALE + MAP_GRID_WIDTH * 0.5,
    MAP_GRID_HEIGHT * 0.5 - worldY / MAP_WORLD_SCALE,
  ];
}

/** Manages clamped pan, cursor-centered wheel zoom, and fit-to-viewport reset. */
export class MapCameraController {
  private centerTileX = MAP_GRID_WIDTH * 0.5;
  private centerTileY = MAP_GRID_HEIGHT * 0.5;
  private pxPerTile = 2.4;
  private viewportWidth = 1280;
  private viewportHeight = 720;

  /** Computes the zoom level where the continent landmass fills the viewport boldly. */
  fitZoomPx(): number {
    // Landmass spans ~490x315 inside the 540x360 grid, leaving clean margin for HUD chrome.
    const zx = (this.viewportWidth * 1.04) / MAP_GRID_WIDTH;
    const zy = (this.viewportHeight * 1.04) / MAP_GRID_HEIGHT;
    return Math.max(MIN_ZOOM_PX, Math.min(zx, zy));
  }

  /** Syncs viewport dimensions and preserves zoom floor when resizing. */
  setViewport(width: number, height: number, autoFit = false): void {
    this.viewportWidth = Math.max(1, width);
    this.viewportHeight = Math.max(1, height);
    if (autoFit) {
      this.reset();
    } else {
      this.clamp();
    }
  }

  /** Resets view to frame the continent boldly between top launchers and bottom turn dock. */
  reset(): void {
    this.pxPerTile = this.fitZoomPx();
    this.centerTileX = MAP_GRID_WIDTH * 0.5;
    // Slight upward shift centers landmass below top HUD/launchers and above bottom turn dock.
    this.centerTileY = MAP_GRID_HEIGHT * 0.455;
    this.clamp();
  }

  /** Pans camera by screen pixel delta (dragging right moves the map right, camera left). */
  panByScreenDelta(dxPx: number, dyPx: number): void {
    const safeZoom = Math.max(this.pxPerTile, 0.01);
    this.centerTileX -= dxPx / safeZoom;
    this.centerTileY -= dyPx / safeZoom;
    this.clamp();
  }

  /** Pans camera by tile units (for keyboard WASD / arrow panning). */
  panByTiles(dxTiles: number, dyTiles: number): void {
    this.centerTileX += dxTiles;
    this.centerTileY += dyTiles;
    this.clamp();
  }

  /** Zooms multiplicatively while holding the tile under `(screenX, screenY)` stationary. */
  zoomAtScreen(screenX: number, screenY: number, factor: number): void {
    const [beforeX, beforeY] = this.screenToTile(screenX, screenY);
    const minZ = Math.min(MIN_ZOOM_PX, this.fitZoomPx() * 0.9);
    const nextZoom = Math.min(MAX_ZOOM_PX, Math.max(minZ, this.pxPerTile * factor));
    this.pxPerTile = nextZoom;

    const offsetX = screenX - this.viewportWidth * 0.5;
    const offsetY = screenY - this.viewportHeight * 0.5;
    this.centerTileX = beforeX - offsetX / nextZoom;
    this.centerTileY = beforeY - offsetY / nextZoom;
    this.clamp();
  }

  /** Smoothly centers the camera on a specific continent tile. */
  focusTile(tileX: number, tileY: number, targetZoomPx?: number): void {
    if (targetZoomPx !== undefined) {
      const minZ = Math.min(MIN_ZOOM_PX, this.fitZoomPx() * 0.9);
      this.pxPerTile = Math.min(MAX_ZOOM_PX, Math.max(minZ, targetZoomPx));
    }
    this.centerTileX = tileX;
    this.centerTileY = tileY;
    this.clamp();
  }

  /** Converts canvas-local screen CSS pixels to tile coordinates. */
  screenToTile(screenX: number, screenY: number): readonly [number, number] {
    const dx = screenX - this.viewportWidth * 0.5;
    const dy = screenY - this.viewportHeight * 0.5;
    return [
      this.centerTileX + dx / Math.max(this.pxPerTile, 0.01),
      this.centerTileY + dy / Math.max(this.pxPerTile, 0.01),
    ];
  }

  /** Converts tile coordinates back to canvas-local screen CSS pixels. */
  tileToScreen(tileX: number, tileY: number): readonly [number, number] {
    return [
      (tileX - this.centerTileX) * this.pxPerTile + this.viewportWidth * 0.5,
      (tileY - this.centerTileY) * this.pxPerTile + this.viewportHeight * 0.5,
    ];
  }

  /** Returns camera transform and metric snapshot for shader uniforms & HUD. */
  snapshot(): MapCameraSnapshot {
    const visibleHeightTiles = this.viewportHeight / Math.max(this.pxPerTile, 0.01);
    const visibleHeightWorld = visibleHeightTiles * MAP_WORLD_SCALE;
    const cameraZ = visibleHeightWorld / (2 * TAN_HALF_FOV);
    const [cameraX, cameraY] = tileToWorld(this.centerTileX, this.centerTileY);
    return {
      centerTileX: this.centerTileX,
      centerTileY: this.centerTileY,
      pxPerTile: this.pxPerTile,
      viewportWidth: this.viewportWidth,
      viewportHeight: this.viewportHeight,
      cameraX,
      cameraY,
      cameraZ,
    };
  }

  private clamp(): void {
    const minZ = Math.min(MIN_ZOOM_PX, this.fitZoomPx() * 0.9);
    this.pxPerTile = Math.min(MAX_ZOOM_PX, Math.max(minZ, this.pxPerTile));
    const marginX = MAP_GRID_WIDTH * 0.12;
    const marginY = MAP_GRID_HEIGHT * 0.12;
    this.centerTileX = Math.min(MAP_GRID_WIDTH - marginX, Math.max(marginX, this.centerTileX));
    this.centerTileY = Math.min(MAP_GRID_HEIGHT - marginY, Math.max(marginY, this.centerTileY));
  }
}
