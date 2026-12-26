import * as THREE from "three";

/** Minimal contract for any object deterministically released by `ResourceScope`. */
export interface DisposableResource {
  dispose(): void;
}

/**
 * Deterministic LIFO owner for Three.js GPU resources and DOM listeners (Blueprint §4.1).
 * ESLint restricts bare `new THREE.BufferGeometry|ShaderMaterial|MeshBasicMaterial|Texture|WebGLRenderTarget`
 * to this module so every GPU allocation is tracked and released on unmount.
 */
export class ResourceScope {
  private readonly disposers: Array<() => void> = [];
  private disposed = false;

  /** Registers an arbitrary disposable resource and returns it for inline chaining. */
  own<T extends DisposableResource>(resource: T): T {
    this.assertOpen();
    this.disposers.push(() => {
      resource.dispose();
    });
    return resource;
  }

  /** Registers a cleanup callback executed in reverse order during `dispose()`. */
  onDispose(cleanup: () => void): void {
    this.assertOpen();
    this.disposers.push(cleanup);
  }

  /** Attaches an event listener and detaches it automatically on `dispose()`. */
  ownListener<K extends keyof HTMLElementEventMap>(
    target: HTMLElement,
    type: K,
    listener: (ev: HTMLElementEventMap[K]) => void,
    options?: AddEventListenerOptions,
  ): void {
    this.assertOpen();
    target.addEventListener(type, listener, options);
    this.disposers.push(() => {
      target.removeEventListener(type, listener, options);
    });
  }

  createBufferGeometry(): THREE.BufferGeometry {
    return this.own(new THREE.BufferGeometry());
  }

  createShaderMaterial(params: THREE.ShaderMaterialParameters): THREE.ShaderMaterial {
    return this.own(new THREE.ShaderMaterial(params));
  }

  createMeshBasicMaterial(params?: THREE.MeshBasicMaterialParameters): THREE.MeshBasicMaterial {
    return this.own(new THREE.MeshBasicMaterial(params));
  }

  createTexture(): THREE.Texture {
    return this.own(new THREE.Texture());
  }

  createDataTexture(
    data: THREE.TypedArray | null,
    width: number,
    height: number,
    format?: THREE.PixelFormat,
    type?: THREE.TextureDataType,
  ): THREE.DataTexture {
    return this.own(new THREE.DataTexture(data, width, height, format, type));
  }

  createRenderTarget(
    width: number,
    height: number,
    options?: THREE.RenderTargetOptions,
  ): THREE.WebGLRenderTarget {
    return this.own(new THREE.WebGLRenderTarget(width, height, options));
  }

  /** Releases every owned resource in reverse (LIFO) order, continuing even if one throws. */
  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    let hasError = false;
    let firstError: unknown;
    while (this.disposers.length > 0) {
      const cleanup = this.disposers.pop();
      if (cleanup !== undefined) {
        try {
          cleanup();
        } catch (err: unknown) {
          if (!hasError) {
            hasError = true;
            firstError = err;
          }
        }
      }
    }
    if (hasError) {
      throw firstError;
    }
  }

  private assertOpen(): void {
    if (this.disposed) {
      throw new Error("ResourceScope has already been disposed");
    }
  }
}
