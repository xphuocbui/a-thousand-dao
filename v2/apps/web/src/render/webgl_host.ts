import * as THREE from "three";
import { ResourceScope } from "./resource_scope.js";

/** Simple scene lifecycle contract hosted by the single persistent `WebGLRenderer`. */
export interface ManagedScene {
  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void;
  update(dtSeconds: number, elapsedSeconds: number): void;
  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void;
  dispose(): void;
}

/** Snapshot returned to telemetry and Spike S3 leak verification. */
export interface RenderStats {
  readonly geometries: number;
  readonly textures: number;
  readonly calls: number;
  readonly triangles: number;
  readonly points: number;
  readonly lines: number;
  readonly contextLostCount: number;
  readonly contextRestoredCount: number;
  readonly mountCycleCount: number;
  readonly mounted: boolean;
}

/**
 * Single persistent `THREE.WebGLRenderer` + `<canvas>` owner for the lifetime of the app.
 * Blueprint §4.1: WebGLRenderer + GLSL only (no WebGPURenderer, no TSL, no fallback shim).
 */
export class WebGLHost {
  readonly canvas: HTMLCanvasElement;
  readonly renderer: THREE.WebGLRenderer;
  readonly scene: THREE.Scene;
  readonly camera: THREE.PerspectiveCamera;

  private activeScene: ManagedScene | null = null;
  private activeScope: ResourceScope | null = null;
  private resizeObserver: ResizeObserver | null = null;
  private rafId: number | null = null;
  private lastFrameMs = 0;
  private elapsedSeconds = 0;
  private contextLostCount = 0;
  private contextRestoredCount = 0;
  private mountCycleCount = 0;
  private disposed = false;

  private readonly onContextLost = (event: Event): void => {
    event.preventDefault();
    this.contextLostCount += 1;
  };

  private readonly onContextRestored = (): void => {
    this.contextRestoredCount += 1;
    this.renderOnce();
  };

  constructor(width = 1280, height = 720) {
    this.canvas = document.createElement("canvas");
    this.canvas.className = "ttd-webgl-canvas";
    this.canvas.dataset["renderer"] = "webgl";

    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    this.renderer = new THREE.WebGLRenderer({
      canvas: this.canvas,
      // On HiDPI (>=1.5x) supersampling already smooths edges while avoiding 4x MSAA
      // backing-store bloat (~60-80 MiB on D3D11); keep MSAA on at 1x displays.
      antialias: dpr < 1.5,
      alpha: false,
      stencil: false,
      powerPreference: "high-performance",
      preserveDrawingBuffer: false,
    });
    // Match HiDPI displays crisply up to 2x (map/DaoDo/fight art stays razor-sharp).
    this.renderer.setPixelRatio(dpr);
    this.renderer.setSize(width, height, false);
    this.renderer.setClearColor(0x2a1a12, 1);

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(45, width / Math.max(height, 1), 0.1, 100);
    this.camera.position.set(0, 0, 14);

    this.canvas.addEventListener("webglcontextlost", this.onContextLost, false);
    this.canvas.addEventListener("webglcontextrestored", this.onContextRestored, false);
  }

  /** Re-parents the single persistent `<canvas>` into a container without recreating context. */
  attach(container: HTMLElement): void {
    this.detachResizeObserver();
    if (this.canvas.parentElement !== container) {
      container.appendChild(this.canvas);
    }
    this.syncSize(container);
    this.resizeObserver = new ResizeObserver(() => {
      this.syncSize(container);
    });
    this.resizeObserver.observe(container);
  }

  /** Mounts a managed scene using a fresh `ResourceScope`, unmounting any prior scene first. */
  mountScene(scene: ManagedScene): void {
    this.assertAlive();
    this.unmountScene();
    const scope = new ResourceScope();
    this.activeScope = scope;
    this.activeScene = scene;
    scene.mount(scope, this.scene, this.camera);
    this.mountCycleCount += 1;
    this.renderOnce();
  }

  /** Unmounts the active scene and deterministically disposes every owned GPU resource. */
  unmountScene(): void {
    const scene = this.activeScene;
    const scope = this.activeScope;
    this.activeScene = null;
    this.activeScope = null;

    if (scene !== null) {
      scene.dispose();
    }
    this.scene.clear();
    if (scope !== null) {
      scope.dispose();
    }
    this.renderer.renderLists.dispose();
  }

  /** Renders one deterministic frame immediately. */
  renderOnce(dtSeconds = 1 / 60): void {
    if (this.disposed) {
      return;
    }
    this.elapsedSeconds += dtSeconds;
    if (this.activeScene !== null) {
      this.activeScene.update(dtSeconds, this.elapsedSeconds);
      this.activeScene.frame(this.renderer, this.scene, this.camera);
      return;
    }
    this.renderer.render(this.scene, this.camera);
  }

  /** Starts the continuous animation loop. */
  startLoop(): void {
    if (this.rafId !== null || this.disposed) {
      return;
    }
    this.lastFrameMs = performance.now();
    const tick = (nowMs: number): void => {
      if (this.disposed) {
        this.rafId = null;
        return;
      }
      const dtSeconds = Math.min(Math.max((nowMs - this.lastFrameMs) / 1000, 0), 0.1);
      this.lastFrameMs = nowMs;
      this.renderOnce(dtSeconds);
      this.rafId = requestAnimationFrame(tick);
    };
    this.rafId = requestAnimationFrame(tick);
  }

  stopLoop(): void {
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
  }

  stats(): RenderStats {
    return {
      geometries: this.renderer.info.memory.geometries,
      textures: this.renderer.info.memory.textures,
      calls: this.renderer.info.render.calls,
      triangles: this.renderer.info.render.triangles,
      points: this.renderer.info.render.points,
      lines: this.renderer.info.render.lines,
      contextLostCount: this.contextLostCount,
      contextRestoredCount: this.contextRestoredCount,
      mountCycleCount: this.mountCycleCount,
      mounted: this.activeScene !== null,
    };
  }

  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.stopLoop();
    this.detachResizeObserver();
    this.unmountScene();
    this.canvas.removeEventListener("webglcontextlost", this.onContextLost, false);
    this.canvas.removeEventListener("webglcontextrestored", this.onContextRestored, false);
    this.renderer.dispose();
    this.canvas.remove();
  }

  private syncSize(container: HTMLElement): void {
    const rect = container.getBoundingClientRect();
    const width = Math.max(Math.floor(rect.width), 320);
    const height = Math.max(Math.floor(rect.height), 240);
    this.renderer.setSize(width, height, false);
    this.camera.aspect = width / height;
    this.camera.updateProjectionMatrix();
    this.renderOnce(0);
  }

  private detachResizeObserver(): void {
    if (this.resizeObserver !== null) {
      this.resizeObserver.disconnect();
      this.resizeObserver = null;
    }
  }

  private assertAlive(): void {
    if (this.disposed) {
      throw new Error("WebGLHost has already been disposed");
    }
  }
}
