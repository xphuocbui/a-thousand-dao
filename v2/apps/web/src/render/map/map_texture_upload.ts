/**
 * Uploads decoded pictures to the GPU without keeping a CPU copy.
 *
 * Every painted map layer is large (a 4096-wide overview is 45 MB), so each bitmap is closed as soon
 * as the GPU owns it. After a WebGL context loss the scene is mounted again, which loads them afresh.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";

/** Maximum anisotropic filtering taps requested for crisp minified map art and ocean ripples. */
export const MAP_MAX_ANISOTROPY = 8;

/** Returns true when the active WebGL renderer advertises anisotropic filtering (> 1 tap). */
export function hasAnisotropySupport(renderer: THREE.WebGLRenderer | null | undefined): boolean {
  const maxAniso = renderer?.capabilities?.getMaxAnisotropy?.() ?? 1;
  return Number.isFinite(maxAniso) && maxAniso > 1;
}

/** Clamps texture anisotropy safely to `[1, MAP_MAX_ANISOTROPY]` with clean `1` fallback. */
export function resolveAnisotropy(renderer: THREE.WebGLRenderer | null | undefined): number {
  const maxAniso = renderer?.capabilities?.getMaxAnisotropy?.() ?? 1;
  return Number.isFinite(maxAniso) ? Math.max(1, Math.min(MAP_MAX_ANISOTROPY, maxAniso)) : 1;
}

/** Sets trilinear mipmapped filtering with anisotropy so 6480 px overview & paper_hi chunks stay razor-sharp. */
export function configureArtTexture(tex: THREE.Texture, renderer?: THREE.WebGLRenderer | null): void {
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.generateMipmaps = true;
  tex.minFilter = THREE.LinearMipmapLinearFilter;
  tex.magFilter = THREE.LinearFilter;
  tex.anisotropy = resolveAnisotropy(renderer);
}

/** Configures the seamless 1024x1024 v1 slice-18 sea ripple texture (sampled in raw sRGB matching Godot canvas_item). */
export function configureSeaRippleTexture(tex: THREE.Texture, renderer?: THREE.WebGLRenderer | null): void {
  tex.colorSpace = THREE.NoColorSpace;
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.generateMipmaps = true;
  tex.minFilter = THREE.LinearMipmapLinearFilter;
  tex.magFilter = THREE.LinearFilter;
  tex.anisotropy = resolveAnisotropy(renderer);
}

/**
 * Uploads `image` into `tex`. A bitmap must already be decoded bottom-up, since `flipY` has no effect on
 * one. With a live renderer the CPU pixels are freed at once; without one they go when `scope` closes.
 * Returns `false` when WebGL context is lost or `renderer.initTexture` throws (`RC16-7A-P1-03`).
 */
export function uploadPicture(
  tex: THREE.Texture,
  image: ImageBitmap | HTMLImageElement | HTMLCanvasElement,
  renderer: THREE.WebGLRenderer | null,
  scope: ResourceScope,
): boolean {
  const isBitmap = typeof ImageBitmap !== "undefined" && image instanceof ImageBitmap;
  tex.image = image;
  tex.flipY = !isBitmap;
  tex.needsUpdate = true;
  const ctxLost = renderer !== null && (renderer.getContext?.()?.isContextLost?.() ?? false);
  if (renderer !== null && !ctxLost) {
    try {
      renderer.initTexture(tex);
      return true;
    } catch {
      return false;
    } finally {
      tex.image = null;
      if (isBitmap) image.close();
    }
  }
  if (ctxLost) {
    tex.image = null;
    if (isBitmap) image.close();
    return false;
  }
  if (isBitmap) {
    scope.onDispose(() => {
      if (tex.image === image) {
        image.close();
        tex.image = null;
      }
    });
  }
  return true;
}

/** Frees a decoded picture that arrived too late or is being released from a cache slot. */
export function releasePicture(image: unknown): void {
  if (image !== null && typeof ImageBitmap !== "undefined" && image instanceof ImageBitmap) image.close();
}
