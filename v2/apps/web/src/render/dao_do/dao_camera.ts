/**
 * Pure 2D pan/zoom/fit camera math matching clip-space shader projection exactly.
 *
 * Uses screen-down Y coordinates (`+Y` down in world & screen) so CPU picking,
 * projected DOM labels, minimap viewport box, and GLSL shaders agree to sub-pixel precision.
 */

import { DEFAULT_OPEN_SCALE, type DaoCameraState, type WorldBounds, type WorldRect } from "./types.js";

export const DRAG_THRESHOLD_PX = 4;

const DEFAULT_MIN_SCALE = 0.8;
const DEFAULT_MAX_SCALE = 110.0;
const FIT_MARGIN_FACTOR = 0.88;

export class DaoCameraController {
  private centerX = 0;
  private centerY = 0;
  private scale = DEFAULT_OPEN_SCALE;
  private viewportWidth = 1280;
  private viewportHeight = 720;
  private minScale = DEFAULT_MIN_SCALE;
  private maxScale = DEFAULT_MAX_SCALE;
  private bounds: WorldBounds = { minX: -200, maxX: 200, minY: -200, maxY: 200 };

  setViewport(width: number, height: number): void {
    this.viewportWidth = Math.max(Math.floor(width), 320);
    this.viewportHeight = Math.max(Math.floor(height), 240);
  }

  setBounds(bounds: WorldBounds): void {
    this.bounds = bounds;
    const span = Math.max(
      bounds.maxX - bounds.minX,
      bounds.maxY - bounds.minY,
      10,
    );
    this.minScale = Math.max(0.25, Math.min(this.viewportWidth, this.viewportHeight) / (span * 2.2));
    this.maxScale = Math.max(96, this.minScale * 110);
  }

  fitBounds(bounds: WorldBounds = this.bounds): void {
    this.setBounds(bounds);
    const w = Math.max(bounds.maxX - bounds.minX, 1);
    const h = Math.max(bounds.maxY - bounds.minY, 1);
    this.centerX = (bounds.minX + bounds.maxX) * 0.5;
    this.centerY = (bounds.minY + bounds.maxY) * 0.5;
    const sx = (this.viewportWidth * FIT_MARGIN_FACTOR) / w;
    const sy = (this.viewportHeight * FIT_MARGIN_FACTOR) / h;
    this.scale = this.clampScale(Math.min(sx, sy));
  }

  /** Zooms nicely onto the player's marks (or single active start node at `openScale`). */
  focusPoints(xs: readonly number[], ys: readonly number[], openScale = DEFAULT_OPEN_SCALE): void {
    if (xs.length === 0 || xs.length !== ys.length) {
      return;
    }
    let minX = Number.POSITIVE_INFINITY;
    let maxX = Number.NEGATIVE_INFINITY;
    let minY = Number.POSITIVE_INFINITY;
    let maxY = Number.NEGATIVE_INFINITY;
    let sumX = 0;
    let sumY = 0;
    for (let i = 0; i < xs.length; i += 1) {
      const x = xs[i] ?? 0;
      const y = ys[i] ?? 0;
      sumX += x;
      sumY += y;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
    const cx = sumX / xs.length;
    const cy = sumY / xs.length;
    const spanX = Math.max(maxX - minX, 0);
    const spanY = Math.max(maxY - minY, 0);
    if (xs.length === 1 || (spanX < 10 && spanY < 7)) {
      this.focusWorld(cx, cy, openScale);
      return;
    }
    const sx = (this.viewportWidth * 0.72) / Math.max(spanX + 8, 12);
    const sy = (this.viewportHeight * 0.72) / Math.max(spanY + 6, 8);
    this.focusWorld(cx, cy, Math.min(openScale, Math.min(sx, sy)));
  }

  panByScreenDelta(dxPx: number, dyPx: number): void {
    this.centerX -= dxPx / this.scale;
    this.centerY -= dyPx / this.scale;
    this.clampCenter();
  }

  panByWorldDelta(dx: number, dy: number): void {
    this.centerX += dx;
    this.centerY += dy;
    this.clampCenter();
  }

  focusWorld(worldX: number, worldY: number, targetScale?: number): void {
    this.centerX = worldX;
    this.centerY = worldY;
    if (targetScale !== undefined && Number.isFinite(targetScale)) {
      this.scale = this.clampScale(targetScale);
    }
    this.clampCenter();
  }

  zoomAtScreen(screenX: number, screenY: number, factor: number): void {
    const [wx, wy] = this.screenToWorld(screenX, screenY);
    this.scale = this.clampScale(this.scale * factor);
    this.centerX = wx - (screenX - this.viewportWidth * 0.5) / this.scale;
    this.centerY = wy - (screenY - this.viewportHeight * 0.5) / this.scale;
    this.clampCenter();
  }

  zoomCenter(factor: number): void {
    this.zoomAtScreen(this.viewportWidth * 0.5, this.viewportHeight * 0.5, factor);
  }

  screenToWorld(screenX: number, screenY: number): readonly [number, number] {
    return [
      (screenX - this.viewportWidth * 0.5) / this.scale + this.centerX,
      (screenY - this.viewportHeight * 0.5) / this.scale + this.centerY,
    ];
  }

  worldToScreen(worldX: number, worldY: number): readonly [number, number] {
    return [
      (worldX - this.centerX) * this.scale + this.viewportWidth * 0.5,
      (worldY - this.centerY) * this.scale + this.viewportHeight * 0.5,
    ];
  }

  getViewportWorldRect(): WorldRect {
    const halfW = (this.viewportWidth * 0.5) / this.scale;
    const halfH = (this.viewportHeight * 0.5) / this.scale;
    return {
      minX: this.centerX - halfW,
      maxX: this.centerX + halfW,
      minY: this.centerY - halfH,
      maxY: this.centerY + halfH,
    };
  }

  snapshot(): DaoCameraState {
    return {
      centerX: this.centerX,
      centerY: this.centerY,
      scale: this.scale,
      viewportWidth: this.viewportWidth,
      viewportHeight: this.viewportHeight,
      minScale: this.minScale,
      maxScale: this.maxScale,
    };
  }

  private clampScale(s: number): number {
    return Math.min(this.maxScale, Math.max(this.minScale, s));
  }

  private clampCenter(): void {
    const padX = Math.max((this.bounds.maxX - this.bounds.minX) * 0.55, 60);
    const padY = Math.max((this.bounds.maxY - this.bounds.minY) * 0.55, 60);
    const cx = (this.bounds.minX + this.bounds.maxX) * 0.5;
    const cy = (this.bounds.minY + this.bounds.maxY) * 0.5;
    this.centerX = Math.min(cx + padX, Math.max(cx - padX, this.centerX));
    this.centerY = Math.min(cy + padY, Math.max(cy - padY, this.centerY));
  }
}
