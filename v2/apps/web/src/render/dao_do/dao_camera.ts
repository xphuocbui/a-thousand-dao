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
const DEFAULT_GLIDE_DURATION_SEC = 0.21;
const INERTIA_DAMPING_RATE = 9.5;
const INERTIA_STOP_SPEED_PX = 12;
const INERTIA_MIN_IMPULSE_PX = 35;
const INERTIA_MAX_SPEED_PX = 2400;

interface CameraGlideState {
  readonly startX: number;
  readonly startY: number;
  readonly startScale: number;
  readonly targetX: number;
  readonly targetY: number;
  readonly targetScale: number;
  elapsed: number;
  readonly duration: number;
}

export class DaoCameraController {
  private centerX = 0;
  private centerY = 0;
  private scale = DEFAULT_OPEN_SCALE;
  private viewportWidth = 1280;
  private viewportHeight = 720;
  private minScale = DEFAULT_MIN_SCALE;
  private maxScale = DEFAULT_MAX_SCALE;
  private bounds: WorldBounds = { minX: -200, maxX: 200, minY: -200, maxY: 200 };
  private reducedMotion = false;
  private glide: CameraGlideState | null = null;
  private velX = 0;
  private velY = 0;

  setReducedMotion(reduced: boolean): void {
    this.reducedMotion = reduced;
    if (reduced) {
      if (this.glide !== null) {
        this.centerX = this.glide.targetX;
        this.centerY = this.glide.targetY;
        this.scale = this.clampScale(this.glide.targetScale);
        this.clampCenter();
        this.glide = null;
      }
      this.velX = 0;
      this.velY = 0;
    }
  }

  cancelMotion(): void {
    this.glide = null;
    this.velX = 0;
    this.velY = 0;
  }

  isAnimating(): boolean {
    if (this.reducedMotion) return false;
    return this.glide !== null || Math.hypot(this.velX, this.velY) > INERTIA_STOP_SPEED_PX;
  }

  /** Applies damped post-drag screen-space pan inertia (`px/s`); no-op when `reducedMotion` is true. */
  applyPanImpulse(vxPxPerSec: number, vyPxPerSec: number): void {
    if (this.reducedMotion || !Number.isFinite(vxPxPerSec) || !Number.isFinite(vyPxPerSec)) {
      this.velX = 0;
      this.velY = 0;
      return;
    }
    const speed = Math.hypot(vxPxPerSec, vyPxPerSec);
    if (speed < INERTIA_MIN_IMPULSE_PX) {
      this.velX = 0;
      this.velY = 0;
      return;
    }
    const cap = speed > INERTIA_MAX_SPEED_PX ? INERTIA_MAX_SPEED_PX / speed : 1;
    this.glide = null;
    this.velX = vxPxPerSec * cap;
    this.velY = vyPxPerSec * cap;
  }

  /** Glides smoothly to `(worldX, worldY, targetScale)` or jumps instantly under `reducedMotion`. */
  startGlideTo(
    worldX: number,
    worldY: number,
    targetScale?: number,
    durationSec = DEFAULT_GLIDE_DURATION_SEC,
  ): void {
    const clampedScale =
      targetScale !== undefined && Number.isFinite(targetScale) ? this.clampScale(targetScale) : this.scale;
    const [tx, ty] = this.clampedPoint(worldX, worldY);
    if (this.reducedMotion || durationSec <= 0) {
      this.cancelMotion();
      this.centerX = tx;
      this.centerY = ty;
      this.scale = clampedScale;
      return;
    }
    if (
      Math.abs(tx - this.centerX) < 1e-4 &&
      Math.abs(ty - this.centerY) < 1e-4 &&
      Math.abs(clampedScale - this.scale) < 1e-4
    ) {
      this.cancelMotion();
      return;
    }
    this.velX = 0;
    this.velY = 0;
    this.glide = {
      startX: this.centerX,
      startY: this.centerY,
      startScale: this.scale,
      targetX: tx,
      targetY: ty,
      targetScale: clampedScale,
      elapsed: 0,
      duration: durationSec,
    };
  }

  glideFitBounds(bounds: WorldBounds = this.bounds, durationSec = 0.22): void {
    this.setBounds(bounds);
    const w = Math.max(bounds.maxX - bounds.minX, 1);
    const h = Math.max(bounds.maxY - bounds.minY, 1);
    const cx = (bounds.minX + bounds.maxX) * 0.5;
    const cy = (bounds.minY + bounds.maxY) * 0.5;
    const sx = (this.viewportWidth * FIT_MARGIN_FACTOR) / w;
    const sy = (this.viewportHeight * FIT_MARGIN_FACTOR) / h;
    this.startGlideTo(cx, cy, Math.min(sx, sy), durationSec);
  }

  glideFocusPoints(
    xs: readonly number[],
    ys: readonly number[],
    openScale = DEFAULT_OPEN_SCALE,
    durationSec = 0.22,
  ): void {
    const target = this.computeFocusTarget(xs, ys, openScale);
    if (target !== null) {
      this.startGlideTo(target[0], target[1], target[2], durationSec);
    }
  }

  glideZoomCenter(factor: number, durationSec = 0.16): void {
    const baseScale = this.glide !== null ? this.glide.targetScale : this.scale;
    const targetX = this.glide !== null ? this.glide.targetX : this.centerX;
    const targetY = this.glide !== null ? this.glide.targetY : this.centerY;
    this.startGlideTo(targetX, targetY, baseScale * factor, durationSec);
  }

  /** Steps active camera glide or pan inertia by `dtSeconds`; returns `true` when camera moved. */
  stepAnimation(dtSeconds: number): boolean {
    if (this.reducedMotion) {
      if (this.glide !== null) {
        this.setReducedMotion(true);
        return true;
      }
      return false;
    }
    if (!Number.isFinite(dtSeconds) || dtSeconds <= 0) return false;
    const dt = Math.min(0.05, dtSeconds);
    if (this.glide !== null) {
      this.glide.elapsed += dt;
      const t = Math.min(1, this.glide.elapsed / Math.max(this.glide.duration, 1e-4));
      const inv = 1 - t;
      const ease = 1 - inv * inv * inv;
      this.centerX = this.glide.startX + (this.glide.targetX - this.glide.startX) * ease;
      this.centerY = this.glide.startY + (this.glide.targetY - this.glide.startY) * ease;
      const ratio = this.glide.targetScale / Math.max(this.glide.startScale, 1e-4);
      this.scale = this.clampScale(this.glide.startScale * Math.pow(ratio, ease));
      this.clampCenter();
      if (t >= 1) this.glide = null;
      return true;
    }
    const speed = Math.hypot(this.velX, this.velY);
    if (speed > INERTIA_STOP_SPEED_PX) {
      this.centerX -= (this.velX * dt) / this.scale;
      this.centerY -= (this.velY * dt) / this.scale;
      this.clampCenter();
      const decay = Math.exp(-dt * INERTIA_DAMPING_RATE);
      this.velX *= decay;
      this.velY *= decay;
      if (Math.hypot(this.velX, this.velY) <= INERTIA_STOP_SPEED_PX) {
        this.velX = 0;
        this.velY = 0;
      }
      return true;
    }
    this.velX = 0;
    this.velY = 0;
    return false;
  }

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
    this.cancelMotion();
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
    const target = this.computeFocusTarget(xs, ys, openScale);
    if (target !== null) {
      this.focusWorld(target[0], target[1], target[2]);
    }
  }

  panByScreenDelta(dxPx: number, dyPx: number): void {
    this.cancelMotion();
    this.centerX -= dxPx / this.scale;
    this.centerY -= dyPx / this.scale;
    this.clampCenter();
  }

  panByWorldDelta(dx: number, dy: number): void {
    this.cancelMotion();
    this.centerX += dx;
    this.centerY += dy;
    this.clampCenter();
  }

  focusWorld(worldX: number, worldY: number, targetScale?: number): void {
    this.cancelMotion();
    this.centerX = worldX;
    this.centerY = worldY;
    if (targetScale !== undefined && Number.isFinite(targetScale)) {
      this.scale = this.clampScale(targetScale);
    }
    this.clampCenter();
  }

  zoomAtScreen(screenX: number, screenY: number, factor: number): void {
    this.cancelMotion();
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

  private computeFocusTarget(
    xs: readonly number[],
    ys: readonly number[],
    openScale: number,
  ): readonly [number, number, number] | null {
    if (xs.length === 0 || xs.length !== ys.length) return null;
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
      return [cx, cy, this.clampScale(openScale)];
    }
    const sx = (this.viewportWidth * 0.72) / Math.max(spanX + 8, 12);
    const sy = (this.viewportHeight * 0.72) / Math.max(spanY + 6, 8);
    return [cx, cy, this.clampScale(Math.min(openScale, Math.min(sx, sy)))];
  }

  private clampedPoint(worldX: number, worldY: number): readonly [number, number] {
    const padX = Math.max((this.bounds.maxX - this.bounds.minX) * 0.55, 60);
    const padY = Math.max((this.bounds.maxY - this.bounds.minY) * 0.55, 60);
    const cx = (this.bounds.minX + this.bounds.maxX) * 0.5;
    const cy = (this.bounds.minY + this.bounds.maxY) * 0.5;
    return [
      Math.min(cx + padX, Math.max(cx - padX, worldX)),
      Math.min(cy + padY, Math.max(cy - padY, worldY)),
    ];
  }

  private clampCenter(): void {
    const [x, y] = this.clampedPoint(this.centerX, this.centerY);
    this.centerX = x;
    this.centerY = y;
  }
}
