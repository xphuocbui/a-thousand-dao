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
/** Unified bottom HUD clearance clearing the ~100-106 px 3-row `MapBottomBar` (`RC607-P1-09`). */
export const MAP_BOTTOM_SAFE_MARGIN_PX = 112;
/** Desktop right-rail clearance matching `hud_layout_math.ts` (`244px` >= 1500px, `131px` compact). */
export const MAP_DESKTOP_BREAKPOINT_PX = 1500;
export const MAP_DESKTOP_RIGHT_SAFE_MARGIN_PX = 244;
export const MAP_COMPACT_RIGHT_SAFE_MARGIN_PX = 131;
/** Unified multiplicative zoom step across wheel, keyboard `+`/`-`, and HUD buttons (`W21-04-08`). */
export const MAP_ZOOM_STEP_FACTOR = 1.20;
/** Smooth ease-out duration (seconds) for `focusTile` / `resetView` glides (`W21-04-08`). */
export const CAMERA_GLIDE_DURATION_S = 0.18;

/** Computes right-rail map safe margin matching `hud_layout_math.ts` without UI/React imports. */
export function computeMapRightRailClearancePx(viewportWidth: number): number {
  const safeVw = Number.isFinite(viewportWidth) && viewportWidth > 0 ? viewportWidth : 1280;
  return safeVw >= MAP_DESKTOP_BREAKPOINT_PX
    ? MAP_DESKTOP_RIGHT_SAFE_MARGIN_PX
    : MAP_COMPACT_RIGHT_SAFE_MARGIN_PX;
}

const CAMERA_FOV_DEG = 45;
const TAN_HALF_FOV = Math.tan((CAMERA_FOV_DEG * Math.PI) / 360);
const MAX_ZOOM_PX = 40.0;

export interface MapCameraSnapshot {
  readonly centerTileX: number;
  readonly centerTileY: number;
  readonly viewTileX: number;
  readonly viewTileY: number;
  readonly safeCenterX: number;
  readonly safeCenterY: number;
  readonly fitZoomPx: number;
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

/** Manages clamped pan, cursor-centered wheel zoom, and HUD-safe fit-to-viewport reset. */
export class MapCameraController {
  private centerTileX = MAP_GRID_WIDTH * 0.5;
  private centerTileY = MAP_GRID_HEIGHT * 0.5;
  private pxPerTile = 1.55;
  private viewportWidth = 1280;
  private viewportHeight = 720;
  private bottomSafeMarginPx = MAP_BOTTOM_SAFE_MARGIN_PX;
  private glide: {
    startX: number;
    startY: number;
    startZoom: number;
    targetX: number;
    targetY: number;
    targetZoom: number;
    elapsedS: number;
    durationS: number;
  } | null = null;

  /** Updates dynamic bottom HUD safe margin (e.g. from `MapBottomBar` `ResizeObserver`, `RC607-P1-09`). */
  setSafeMargins(margins: { readonly bottom?: number }): void {
    if (margins.bottom !== undefined && Number.isFinite(margins.bottom)) {
      this.bottomSafeMarginPx = Math.max(MAP_BOTTOM_SAFE_MARGIN_PX, Math.round(margins.bottom));
      this.clamp();
    }
  }

  /** Returns the active bottom HUD safe margin in CSS px (`>= 112`). */
  getBottomSafeMarginPx(): number {
    return this.bottomSafeMarginPx;
  }

  /** Computes HUD-safe area (`l=16, t=90, r=244 desktop / 131 compact, b=bottomSafeMarginPx`). */
  private safe(): {
    readonly w: number;
    readonly h: number;
    readonly cx: number;
    readonly cy: number;
  } {
    const l = 16;
    const t = 90;
    const b = this.bottomSafeMarginPx;
    const r = computeMapRightRailClearancePx(this.viewportWidth);
    const w = Math.max(64, this.viewportWidth - l - r);
    const h = Math.max(64, this.viewportHeight - t - b);
    return { w, h, cx: l + w * 0.5, cy: t + h * 0.5 };
  }

  /** Computes the zoom level where the full 540x360 continent fits inside HUD safe margins. */
  fitZoomPx(): number {
    const s = this.safe();
    return Math.min(s.w / MAP_GRID_WIDTH, s.h / MAP_GRID_HEIGHT);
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

  /** Resets view to center the continent squarely inside the HUD-safe frame (v1 `01_map.png`). */
  reset(): void {
    this.glide = null;
    this.pxPerTile = this.fitZoomPx();
    this.centerTileX = MAP_GRID_WIDTH * 0.5;
    this.centerTileY = MAP_GRID_HEIGHT * 0.5;
    this.clamp();
  }

  /** Cancels any active eased camera glide immediately (called on direct user drag/wheel/pan). */
  cancelGlide(): void {
    this.glide = null;
  }

  /** Returns true while an eased focus/reset camera glide is in flight. */
  isGliding(): boolean {
    return this.glide !== null;
  }

  /** Starts an eased `180ms` camera glide toward `(tileX, tileY, targetZoomPx)`. */
  glideToTile(tileX: number, tileY: number, targetZoomPx?: number, durationS = CAMERA_GLIDE_DURATION_S): void {
    const safeDur = Number.isFinite(durationS) && durationS > 0.001 ? durationS : 0;
    const desiredZoom = targetZoomPx !== undefined
      ? Math.min(MAX_ZOOM_PX, Math.max(this.fitZoomPx(), targetZoomPx))
      : this.pxPerTile;
    const [clampedX, clampedY] = this.clampCenterForZoom(tileX, tileY, desiredZoom);
    if (safeDur <= 0) {
      this.glide = null;
      this.pxPerTile = desiredZoom;
      this.centerTileX = clampedX;
      this.centerTileY = clampedY;
      this.clamp();
      return;
    }
    this.glide = {
      startX: this.centerTileX,
      startY: this.centerTileY,
      startZoom: this.pxPerTile,
      targetX: clampedX,
      targetY: clampedY,
      targetZoom: desiredZoom,
      elapsedS: 0,
      durationS: safeDur,
    };
  }

  /** Starts an eased `180ms` camera glide back to continent fit view. */
  glideToReset(durationS = CAMERA_GLIDE_DURATION_S): void {
    this.glideToTile(MAP_GRID_WIDTH * 0.5, MAP_GRID_HEIGHT * 0.5, this.fitZoomPx(), durationS);
  }

  /** Advances an active camera glide by `dtSeconds` (cubic ease-out). Returns true when pose changed. */
  stepGlide(dtSeconds: number): boolean {
    if (this.glide === null) return false;
    const dt = Math.max(0, Math.min(0.25, dtSeconds));
    this.glide.elapsedS += dt;
    const rawT = Math.min(1, this.glide.elapsedS / Math.max(1e-4, this.glide.durationS));
    const ease = 1 - (1 - rawT) * (1 - rawT) * (1 - rawT);
    this.centerTileX = this.glide.startX + (this.glide.targetX - this.glide.startX) * ease;
    this.centerTileY = this.glide.startY + (this.glide.targetY - this.glide.startY) * ease;
    this.pxPerTile = this.glide.startZoom + (this.glide.targetZoom - this.glide.startZoom) * ease;
    this.clamp();
    if (rawT >= 1) this.glide = null;
    return true;
  }

  /** Pans camera by screen pixel delta (dragging right moves the map right, camera left). */
  panByScreenDelta(dxPx: number, dyPx: number): void {
    this.glide = null;
    const safeZoom = Math.max(this.pxPerTile, 0.01);
    this.centerTileX -= dxPx / safeZoom;
    this.centerTileY -= dyPx / safeZoom;
    this.clamp();
  }

  /** Pans camera by tile units (for keyboard arrow panning). */
  panByTiles(dxTiles: number, dyTiles: number): void {
    this.glide = null;
    this.centerTileX += dxTiles;
    this.centerTileY += dyTiles;
    this.clamp();
  }

  /** Zooms multiplicatively while holding the tile under `(screenX, screenY)` stationary. */
  zoomAtScreen(screenX: number, screenY: number, factor: number): void {
    this.glide = null;
    const [beforeX, beforeY] = this.screenToTile(screenX, screenY);
    const minZ = this.fitZoomPx();
    const nextZoom = Math.min(MAX_ZOOM_PX, Math.max(minZ, this.pxPerTile * factor));
    this.pxPerTile = nextZoom;

    const s = this.safe();
    this.centerTileX = beforeX - (screenX - s.cx) / nextZoom;
    this.centerTileY = beforeY - (screenY - s.cy) / nextZoom;
    this.clamp();
  }

  /** Centers the safe-area focal point on a specific continent tile immediately. */
  focusTile(tileX: number, tileY: number, targetZoomPx?: number): void {
    this.glide = null;
    if (targetZoomPx !== undefined) {
      this.pxPerTile = Math.min(MAX_ZOOM_PX, Math.max(this.fitZoomPx(), targetZoomPx));
    }
    this.centerTileX = tileX;
    this.centerTileY = tileY;
    this.clamp();
  }

  /** Converts canvas-local screen CSS pixels to tile coordinates relative to safe-area center. */
  screenToTile(screenX: number, screenY: number): readonly [number, number] {
    const s = this.safe();
    return [
      this.centerTileX + (screenX - s.cx) / Math.max(this.pxPerTile, 0.01),
      this.centerTileY + (screenY - s.cy) / Math.max(this.pxPerTile, 0.01),
    ];
  }

  /** Converts tile coordinates back to canvas-local screen CSS pixels relative to safe-area center. */
  tileToScreen(tileX: number, tileY: number): readonly [number, number] {
    const s = this.safe();
    return [
      (tileX - this.centerTileX) * this.pxPerTile + s.cx,
      (tileY - this.centerTileY) * this.pxPerTile + s.cy,
    ];
  }

  /** Returns camera transform and metric snapshot for shader uniforms & HUD. */
  snapshot(): MapCameraSnapshot {
    const s = this.safe();
    const safeZoom = Math.max(this.pxPerTile, 0.01);
    const viewTileX = this.centerTileX + (this.viewportWidth * 0.5 - s.cx) / safeZoom;
    const viewTileY = this.centerTileY + (this.viewportHeight * 0.5 - s.cy) / safeZoom;
    const visibleHeightTiles = this.viewportHeight / safeZoom;
    const visibleHeightWorld = visibleHeightTiles * MAP_WORLD_SCALE;
    const cameraZ = visibleHeightWorld / (2 * TAN_HALF_FOV);
    const [cameraX, cameraY] = tileToWorld(viewTileX, viewTileY);
    return {
      centerTileX: this.centerTileX,
      centerTileY: this.centerTileY,
      viewTileX,
      viewTileY,
      safeCenterX: s.cx,
      safeCenterY: s.cy,
      fitZoomPx: this.fitZoomPx(),
      pxPerTile: this.pxPerTile,
      viewportWidth: this.viewportWidth,
      viewportHeight: this.viewportHeight,
      cameraX,
      cameraY,
      cameraZ,
    };
  }

  private clampCenterForZoom(tx: number, ty: number, zoomPx: number): readonly [number, number] {
    const s = this.safe();
    const halfW = (s.w * 0.5) / zoomPx;
    const halfH = (s.h * 0.5) / zoomPx;
    return [
      MAP_GRID_WIDTH <= halfW * 2
        ? MAP_GRID_WIDTH * 0.5
        : Math.min(MAP_GRID_WIDTH - halfW, Math.max(halfW, tx)),
      MAP_GRID_HEIGHT <= halfH * 2
        ? MAP_GRID_HEIGHT * 0.5
        : Math.min(MAP_GRID_HEIGHT - halfH, Math.max(halfH, ty)),
    ];
  }

  private clamp(): void {
    const minZ = this.fitZoomPx();
    this.pxPerTile = Math.min(MAX_ZOOM_PX, Math.max(minZ, this.pxPerTile));
    // Match v1 map_view.gd:_clamp_center so edge places remain reachable at near zoom
    // while axes that fit inside the HUD-safe rect stay pinned at the continent center.
    const [cx, cy] = this.clampCenterForZoom(this.centerTileX, this.centerTileY, this.pxPerTile);
    this.centerTileX = cx;
    this.centerTileY = cy;
  }
}
