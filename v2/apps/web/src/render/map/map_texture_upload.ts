/**
 * Uploads decoded pictures to the GPU without keeping a CPU copy.
 *
 * Every painted map layer is large (a 4096-wide overview is 45 MB), so each bitmap is closed as soon
 * as the GPU owns it. After a WebGL context loss the scene is mounted again, which loads them afresh.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";

/** Sets linear filtering without mipmaps, the filter v1 imports its map art with. */
export function configureArtTexture(tex: THREE.Texture): void {
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.generateMipmaps = false;
  tex.minFilter = THREE.LinearFilter;
  tex.magFilter = THREE.LinearFilter;
}

/**
 * Uploads `image` into `tex`. A bitmap must already be decoded bottom-up, since `flipY` has no effect on
 * one. With a live renderer the CPU pixels are freed at once; without one they go when `scope` closes.
 */
export function uploadPicture(
  tex: THREE.Texture,
  image: ImageBitmap | HTMLImageElement | HTMLCanvasElement,
  renderer: THREE.WebGLRenderer | null,
  scope: ResourceScope,
): void {
  const isBitmap = typeof ImageBitmap !== "undefined" && image instanceof ImageBitmap;
  tex.image = image;
  tex.flipY = !isBitmap;
  tex.needsUpdate = true;
  const ctxLost = renderer !== null && (renderer.getContext?.()?.isContextLost?.() ?? false);
  if (renderer !== null && !ctxLost) {
    renderer.initTexture(tex);
    tex.image = null;
    if (isBitmap) image.close();
  } else if (isBitmap) {
    scope.onDispose(() => { image.close(); });
  }
}

/** Frees a decoded picture that arrived too late to be used. */
export function releasePicture(image: ImageBitmap | HTMLImageElement | HTMLCanvasElement | null): void {
  if (image !== null && typeof ImageBitmap !== "undefined" && image instanceof ImageBitmap) image.close();
}
