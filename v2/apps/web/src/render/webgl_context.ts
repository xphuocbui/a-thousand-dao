/**
 * Pure zero-React singleton holder for the single persistent `WebGLHost`.
 *
 * Allows `MapScene`, `FightScene`, and `DaoDoScene` to share and swap on one
 * `<canvas>` + `THREE.WebGLRenderer` instance without creating extra WebGL contexts
 * or violating ESLint's zero-React rule inside `src/render/`.
 */

import type { WebGLHost } from "./webgl_host.js";

export type WebGLHostListener = (host: WebGLHost | null) => void;

let sharedHost: WebGLHost | null = null;
const listeners = new Set<WebGLHostListener>();

function notify(): void {
  for (const listener of listeners) {
    listener(sharedHost);
  }
}

/** Returns the active persistent `WebGLHost`, or `null` if not yet mounted. */
export function getSharedWebGLHost(): WebGLHost | null {
  return sharedHost;
}

/** Registers the persistent `WebGLHost` created by the shell. */
export function registerSharedWebGLHost(host: WebGLHost): void {
  if (sharedHost === host) {
    return;
  }
  sharedHost = host;
  notify();
}

/** Unregisters `host` if it is currently the active shared singleton. */
export function unregisterSharedWebGLHost(host: WebGLHost): void {
  if (sharedHost !== host) {
    return;
  }
  sharedHost = null;
  notify();
}

/** Subscribes to changes in the shared `WebGLHost` instance. */
export function subscribeSharedWebGLHost(listener: WebGLHostListener): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}
