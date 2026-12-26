import * as THREE from "three";
import { ResourceScope } from "./resource_scope.js";

/** Simple scene lifecycle contract hosted by the single persistent `WebGLRenderer`. */
export interface ManagedScene {
  /** When true, `WebGLHost` disposes and re-mounts this scene on `webglcontextrestored` (GPU-only textures). */
  readonly remountOnContextRestore?: boolean;
  /** Called right before `WebGLHost` re-mounts the scene for context restore so it can preserve camera/HUD state. */
  prepareContextRestore?(): void;
  /** Optional hook consulted on `webglcontextrestored` before resuming the RAF loop (`RC15-7A-P1-01`). */
  shouldResumeLoopOnRestore?(): boolean;
  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void;
  update(dtSeconds: number, elapsedSeconds: number): void;
  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void;
  dispose(): void;
}

const MAX_PIXEL_RATIO = 1.5;
/** Caps backing store near `2.6M px` so high-DPR Windows displays (e.g. DPR 2.52) stay sharp without blowing VRAM. */
const MAX_FRAMEBUFFER_PIXELS = 2_600_000;

/** Computes crisp pixel ratio up to 1.5x within the safe `2.6M px` framebuffer pixel budget. */
export function pickPixelRatio(
  width: number,
  height: number,
  rawDpr = typeof window !== "undefined" ? window.devicePixelRatio || 1 : 1,
): number {
  const safeDpr = Number.isFinite(rawDpr) && rawDpr > 0 ? rawDpr : 1;
  const area = Math.max(1, width * height);
  const budgetCap = Math.sqrt(MAX_FRAMEBUFFER_PIXELS / area);
  return Math.max(1, Math.min(safeDpr, MAX_PIXEL_RATIO, budgetCap));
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

/** Optional dependency injection overrides for deterministic unit testing (`RC15-7A-P1-01`). */
export interface WebGLHostDeps {
  readonly canvas?: HTMLCanvasElement;
  readonly renderer?: THREE.WebGLRenderer;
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
  private contextLost = false;
  private loopRunning = false;
  private wasLoopRunning = false;
  private sceneGen = 0;
  private loopControlGen = 0;
  private mediaQuery: MediaQueryList | null = null;
  private viewportW = 1280;
  private viewportH = 720;
  private lastDpr = 0;
  private disposed = false;

  private readonly onDprChange = (): void => {
    if (this.disposed) return;
    this.watchDevicePixelRatio();
    this.applyPixelRatio(this.viewportW, this.viewportH);
    this.renderer.setSize(this.viewportW, this.viewportH, false);
    this.renderOnce(0);
  };

  private readonly onContextLost = (event: Event): void => {
    event.preventDefault();
    this.contextLostCount += 1;
    this.contextLost = true;
    const wasRunning = this.loopRunning;
    this.stopLoop();
    this.wasLoopRunning = wasRunning;
  };

  private readonly onContextRestored = (): void => {
    this.contextRestoredCount += 1;
    this.contextLost = false;
    const resume = this.wasLoopRunning;
    this.wasLoopRunning = false;
    const scene = this.activeScene;
    if (scene === null) return;
    if (scene.remountOnContextRestore === true) {
      scene.prepareContextRestore?.();
      this.mountScene(scene);
      if (resume && (scene.shouldResumeLoopOnRestore?.() ?? true)) {
        this.startLoop();
      }
      return;
    }
    const mySceneGen = this.sceneGen;
    const myLoopGen = this.loopControlGen;
    // Defer render so scenes listening on `canvas` directly (DaoDo/Fight) rebuild GPU-only textures first.
    queueMicrotask(() => {
      if (
        this.disposed ||
        this.contextLost ||
        this.sceneGen !== mySceneGen ||
        this.activeScene !== scene
      ) {
        return;
      }
      this.renderOnce(0);
      if (
        resume &&
        this.loopControlGen === myLoopGen &&
        (scene.shouldResumeLoopOnRestore?.() ?? true)
      ) {
        this.startLoop();
      }
    });
  };

  constructor(width = 1280, height = 720, deps?: WebGLHostDeps) {
    this.canvas = deps?.canvas ?? document.createElement("canvas");
    if (deps?.canvas === undefined) {
      this.canvas.className = "ttd-webgl-canvas";
      this.canvas.dataset["renderer"] = "webgl";
    }
    this.viewportW = width;
    this.viewportH = height;

    this.renderer =
      deps?.renderer ??
      new THREE.WebGLRenderer({
        canvas: this.canvas,
        // Disable immutable 4x MSAA unconditionally so maximizing to 1440p/4K never locks +47.5–265 MiB
        // MSAA framebuffer VRAM; Map, Fight, and Dao Do shaders apply analytical per-fragment AA.
        antialias: false,
        alpha: false,
        stencil: false,
        powerPreference: "high-performance",
        preserveDrawingBuffer: false,
      });
    this.applyPixelRatio(width, height);
    this.renderer.setSize(width, height, false);
    this.renderer.setClearColor(new THREE.Color(42 / 255, 26 / 255, 18 / 255), 1);

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(45, width / Math.max(height, 1), 0.1, 100);
    this.camera.position.set(0, 0, 14);

    this.watchDevicePixelRatio();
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
    this.sceneGen += 1;
    this.loopControlGen += 1;
    const scope = new ResourceScope();
    this.activeScope = scope;
    this.activeScene = scene;
    scene.mount(scope, this.scene, this.camera);
    this.mountCycleCount += 1;
    this.renderOnce();
  }

  /** Unmounts the active scene and deterministically disposes every owned GPU resource. */
  unmountScene(): void {
    this.sceneGen += 1;
    this.loopControlGen += 1;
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
    if (this.disposed || this.contextLost) {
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

  /** True when `scene` is currently mounted on this shared `WebGLHost` (`RC7A-P1-06`). */
  isActiveScene(scene: ManagedScene): boolean {
    return this.activeScene === scene;
  }

  /** Starts the continuous animation loop. */
  startLoop(): void {
    if (this.disposed) {
      return;
    }
    this.loopControlGen += 1;
    if (this.loopRunning) {
      return;
    }
    if (this.contextLost) {
      this.wasLoopRunning = true;
      return;
    }
    this.loopRunning = true;
    this.lastFrameMs = performance.now();
    const tick = (nowMs: number): void => {
      if (!this.loopRunning || this.disposed || this.contextLost) {
        this.rafId = null;
        return;
      }
      const dtSeconds = Math.min(Math.max((nowMs - this.lastFrameMs) / 1000, 0), 0.1);
      this.lastFrameMs = nowMs;
      this.renderOnce(dtSeconds);
      if (!this.loopRunning || this.disposed || this.contextLost) {
        this.rafId = null;
        return;
      }
      this.rafId = requestAnimationFrame(tick);
    };
    this.rafId = requestAnimationFrame(tick);
  }

  stopLoop(): void {
    this.loopControlGen += 1;
    this.loopRunning = false;
    this.wasLoopRunning = false;
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
  }

  /** True while the continuous `requestAnimationFrame` loop is active (`RC607-P2-10`). */
  isLoopRunning(): boolean {
    return this.loopRunning;
  }

  /** Draws one frame immediately when the animation loop is stopped (e.g., after async restore uploads). */
  requestRender(): void {
    if (!this.loopRunning) {
      this.renderOnce(0);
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
    this.sceneGen += 1;
    this.loopControlGen += 1;
    this.wasLoopRunning = false;
    this.contextLost = false;
    this.stopLoop();
    this.detachResizeObserver();
    this.detachMediaQuery();
    this.unmountScene();
    this.canvas.removeEventListener("webglcontextlost", this.onContextLost, false);
    this.canvas.removeEventListener("webglcontextrestored", this.onContextRestored, false);
    this.renderer.dispose();
    this.canvas.remove();
  }

  private applyPixelRatio(width: number, height: number): void {
    this.viewportW = width;
    this.viewportH = height;
    const dpr = pickPixelRatio(width, height);
    if (Math.abs(dpr - this.lastDpr) > 0.001) {
      this.lastDpr = dpr;
      this.renderer.setPixelRatio(dpr);
    }
  }

  private watchDevicePixelRatio(): void {
    this.detachMediaQuery();
    if (typeof window === "undefined" || typeof window.matchMedia !== "function") return;
    const dpr = window.devicePixelRatio || 1;
    const mq = window.matchMedia(`(resolution: ${dpr}dppx)`);
    mq.addEventListener("change", this.onDprChange);
    this.mediaQuery = mq;
  }

  private detachMediaQuery(): void {
    if (this.mediaQuery !== null) {
      this.mediaQuery.removeEventListener("change", this.onDprChange);
      this.mediaQuery = null;
    }
  }

  private syncSize(container: HTMLElement): void {
    const rect = container.getBoundingClientRect();
    const width = Math.max(Math.floor(rect.width), 320);
    const height = Math.max(Math.floor(rect.height), 240);
    this.applyPixelRatio(width, height);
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
