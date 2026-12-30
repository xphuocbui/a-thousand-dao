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
  /**
   * Optional opt-in idle-throttling hook: return `false` when calm to allow 10 Hz ambient throttling,
   * or `true` during active camera glide/input/transitions. Scenes omitting this hook stay at 60fps.
   */
  isInteractive?(): boolean;
  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void;
  update(dtSeconds: number, elapsedSeconds: number): void;
  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void;
  dispose(): void;
}

/** Maximum WebGL backing-store pixel ratio (`IC-W20-08`: raised 1.5 -> 2.0 for crisp HiDPI art). */
export const MAX_PIXEL_RATIO = 2.0;
/** Default framebuffer pixel budget (`IC-W20-08`: 1920x1080 @ 1.5x = 4,665,600 px, < 20 MiB swapchain). */
export const MAX_FRAMEBUFFER_PIXELS = 4_665_600;
/** Optional low-VRAM fallback framebuffer pixel budget (`2.6M px`). */
export const LOW_VRAM_FRAMEBUFFER_PIXELS = 2_600_000;
/** Default inactivity window (ms) before continuous ambient loops throttle down from 60fps. */
export const DEFAULT_IDLE_TIMEOUT_MS = 3_000;
/** Default idle ambient frame interval (ms, 10 Hz) saving ~83% GPU while idle. */
export const DEFAULT_IDLE_FRAME_INTERVAL_MS = 100;

/** Computes crisp pixel ratio up to 2.0x within the safe `4.67M px` framebuffer pixel budget. */
export function pickPixelRatio(
  width: number,
  height: number,
  rawDpr = typeof window !== "undefined" ? window.devicePixelRatio || 1 : 1,
  lowVram = false,
): number {
  const safeDpr = Number.isFinite(rawDpr) && rawDpr > 0 ? rawDpr : 1;
  const area = Math.max(1, width * height);
  const pixelBudget = lowVram ? LOW_VRAM_FRAMEBUFFER_PIXELS : MAX_FRAMEBUFFER_PIXELS;
  const budgetCap = Math.sqrt(pixelBudget / area);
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

/** Read-only visibility/idle throttling telemetry exposed for diagnostics & unit tests. */
export interface WebGLHostThrottleState {
  readonly hiddenPaused: boolean;
  readonly idleThrottled: boolean;
  readonly idleTimeoutMs: number;
  readonly idleFrameIntervalMs: number;
  readonly skippedIdleFrames: number;
}

/** Optional dependency injection overrides for deterministic unit testing (`RC15-7A-P1-01`). */
export interface WebGLHostDeps {
  readonly canvas?: HTMLCanvasElement;
  readonly renderer?: THREE.WebGLRenderer;
  readonly doc?: Document;
  readonly idleTimeoutMs?: number;
  readonly idleFrameIntervalMs?: number;
}

const SW_HIGH_RES_PIXEL_BUDGET = 1_500_000;
const SW_SLOW_FRAME_MS = 40;
const SW_YIELD_MS = 24;

function detectSoftwareWebGL(renderer: THREE.WebGLRenderer): boolean {
  try {
    const gl = renderer.getContext?.();
    if (gl === undefined || gl === null || typeof gl.getParameter !== "function") return false;
    const ext = gl.getExtension?.("WEBGL_debug_renderer_info") as {
      readonly UNMASKED_RENDERER_WEBGL?: number;
    } | null;
    const unmasked =
      ext?.UNMASKED_RENDERER_WEBGL !== undefined
        ? String(gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) ?? "")
        : "";
    const basic = String(gl.getParameter(gl.RENDERER) ?? "");
    return /swiftshader|llvmpipe|software|microsoft basic render/i.test(`${unmasked} ${basic}`);
  } catch {
    return false;
  }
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
  private swYieldTimerId: ReturnType<typeof setTimeout> | null = null;
  private readonly softwareRenderer: boolean;
  private readonly doc: Document | null;
  private readonly idleTimeoutMs: number;
  private readonly idleFrameIntervalMs: number;
  private lastFrameMs = 0;
  private lastRenderedMs = 0;
  private lastInteractionMs = 0;
  private elapsedSeconds = 0;
  private contextLostCount = 0;
  private contextRestoredCount = 0;
  private mountCycleCount = 0;
  private contextLost = false;
  private loopRunning = false;
  private wasLoopRunning = false;
  private pausedByVisibility = false;
  private idleThrottled = false;
  private skippedIdleFrames = 0;
  private sceneGen = 0;
  private loopControlGen = 0;
  private mediaQuery: MediaQueryList | null = null;
  private viewportW = 1280;
  private viewportH = 720;
  private lastDpr = 0;
  private disposed = false;

  private readonly onUserActivity = (): void => {
    if (this.disposed) return;
    this.markInteractive();
  };

  private readonly onVisibilityChange = (): void => {
    if (this.disposed) return;
    if (this.isDocumentHidden()) {
      if (this.loopRunning) {
        this.pausedByVisibility = true;
        this.cancelScheduledLoop();
        this.loopRunning = false;
      }
      return;
    }
    if (this.pausedByVisibility && !this.contextLost && this.activeScene !== null) {
      this.pausedByVisibility = false;
      if (this.activeScene.shouldResumeLoopOnRestore?.() ?? true) {
        this.markInteractive();
        this.startLoop();
      }
    }
  };

  private readonly onDprChange = (): void => {
    if (this.disposed) return;
    this.watchDevicePixelRatio();
    this.applyPixelRatio(this.viewportW, this.viewportH);
    this.renderer.setSize(this.viewportW, this.viewportH, false);
    this.markInteractive();
    this.renderOnce(0);
  };

  private readonly onContextLost = (event: Event): void => {
    event.preventDefault();
    this.contextLostCount += 1;
    this.contextLost = true;
    const wasRunning = this.loopRunning || this.wasLoopRunning || this.pausedByVisibility;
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
    this.doc = deps?.doc ?? (typeof document !== "undefined" ? document : null);
    this.idleTimeoutMs = Math.max(0, deps?.idleTimeoutMs ?? DEFAULT_IDLE_TIMEOUT_MS);
    this.idleFrameIntervalMs = Math.max(16, deps?.idleFrameIntervalMs ?? DEFAULT_IDLE_FRAME_INTERVAL_MS);
    this.lastInteractionMs = performance.now();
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
    this.softwareRenderer = detectSoftwareWebGL(this.renderer);
    this.applyPixelRatio(width, height);
    this.renderer.setSize(width, height, false);
    this.renderer.setClearColor(new THREE.Color().setRGB(42 / 255, 26 / 255, 18 / 255, THREE.SRGBColorSpace), 1);

    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(45, width / Math.max(height, 1), 0.1, 100);
    this.camera.position.set(0, 0, 14);

    this.watchDevicePixelRatio();
    this.canvas.addEventListener("webglcontextlost", this.onContextLost, false);
    this.canvas.addEventListener("webglcontextrestored", this.onContextRestored, false);
    this.canvas.addEventListener("pointerdown", this.onUserActivity, { passive: true });
    this.canvas.addEventListener("pointermove", this.onUserActivity, { passive: true });
    this.canvas.addEventListener("wheel", this.onUserActivity, { passive: true });
    if (this.doc !== null && typeof this.doc.addEventListener === "function") {
      this.doc.addEventListener("visibilitychange", this.onVisibilityChange);
      this.doc.addEventListener("keydown", this.onUserActivity, { passive: true });
      this.doc.addEventListener("pointerdown", this.onUserActivity, { capture: true, passive: true });
    }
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
    try {
      scene.mount(scope, this.scene, this.camera);
    } catch (err) {
      this.unmountScene();
      throw err;
    }
    this.mountCycleCount += 1;
    this.markInteractive();
    this.renderOnce();
  }

  /** Unmounts the active scene and deterministically disposes every owned GPU resource. */
  unmountScene(): void {
    this.stopLoop();
    this.sceneGen += 1;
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

  /** Marks user/camera activity so interactive frames stay at full 60fps. */
  markInteractive(nowMs = performance.now()): void {
    this.lastInteractionMs = nowMs;
    this.idleThrottled = false;
  }

  /** Returns centralized visibility & idle-throttling diagnostics. */
  getThrottleState(): WebGLHostThrottleState {
    return {
      hiddenPaused: this.pausedByVisibility,
      idleThrottled: this.idleThrottled,
      idleTimeoutMs: this.idleTimeoutMs,
      idleFrameIntervalMs: this.idleFrameIntervalMs,
      skippedIdleFrames: this.skippedIdleFrames,
    };
  }

  /** Starts the continuous animation loop (centralized visibility & idle throttling). */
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
    if (this.isDocumentHidden()) {
      this.pausedByVisibility = true;
      return;
    }
    this.pausedByVisibility = false;
    this.loopRunning = true;
    const nowInit = performance.now();
    this.lastFrameMs = nowInit;
    this.lastRenderedMs = nowInit;
    this.lastInteractionMs = Math.max(this.lastInteractionMs, nowInit);
    this.idleThrottled = false;
    const tick = (nowMs: number): void => {
      if (!this.loopRunning || this.disposed || this.contextLost) {
        this.rafId = null;
        return;
      }
      if (this.isDocumentHidden()) {
        this.pausedByVisibility = true;
        this.loopRunning = false;
        this.rafId = null;
        return;
      }
      const interactive =
        nowMs - this.lastInteractionMs < this.idleTimeoutMs ||
        (this.activeScene?.isInteractive?.() ?? true);
      this.idleThrottled = !interactive;
      if (!interactive && nowMs - this.lastRenderedMs < this.idleFrameIntervalMs) {
        this.skippedIdleFrames += 1;
        this.rafId = requestAnimationFrame(tick);
        return;
      }
      const dtCap = interactive ? 0.1 : Math.max(0.15, (this.idleFrameIntervalMs / 1000) * 1.5);
      const dtSeconds = Math.min(Math.max((nowMs - this.lastFrameMs) / 1000, 0), dtCap);
      this.lastFrameMs = nowMs;
      this.lastRenderedMs = nowMs;
      const frameStartMs = this.softwareRenderer ? performance.now() : 0;
      this.renderOnce(dtSeconds);
      if (!this.loopRunning || this.disposed || this.contextLost) {
        this.rafId = null;
        return;
      }
      if (this.softwareRenderer && performance.now() - frameStartMs > SW_SLOW_FRAME_MS) {
        this.rafId = null;
        this.swYieldTimerId = setTimeout(() => {
          this.swYieldTimerId = null;
          if (!this.loopRunning || this.disposed || this.contextLost) return;
          this.rafId = requestAnimationFrame(tick);
        }, SW_YIELD_MS);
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
    this.pausedByVisibility = false;
    this.idleThrottled = false;
    this.cancelScheduledLoop();
  }

  /** True while the continuous `requestAnimationFrame` loop is active (`RC607-P2-10`). */
  isLoopRunning(): boolean {
    return this.loopRunning;
  }

  /** Draws one frame immediately when the animation loop is stopped (e.g., after async restore uploads). */
  requestRender(): void {
    this.markInteractive();
    if (!this.loopRunning && !this.isDocumentHidden()) {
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
    this.canvas.removeEventListener("pointerdown", this.onUserActivity);
    this.canvas.removeEventListener("pointermove", this.onUserActivity);
    this.canvas.removeEventListener("wheel", this.onUserActivity);
    if (this.doc !== null && typeof this.doc.removeEventListener === "function") {
      this.doc.removeEventListener("visibilitychange", this.onVisibilityChange);
      this.doc.removeEventListener("keydown", this.onUserActivity);
      this.doc.removeEventListener("pointerdown", this.onUserActivity, { capture: true });
    }
    this.renderer.dispose();
    this.canvas.remove();
  }

  private isDocumentHidden(): boolean {
    return this.doc !== null && this.doc.hidden === true;
  }

  private cancelScheduledLoop(): void {
    if (this.swYieldTimerId !== null) {
      clearTimeout(this.swYieldTimerId);
      this.swYieldTimerId = null;
    }
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
  }

  private applyPixelRatio(width: number, height: number): void {
    this.viewportW = width;
    this.viewportH = height;
    let dpr: number;
    if (this.softwareRenderer) {
      const area = Math.max(1, width * height);
      dpr = area > 2_073_600 ? Math.max(0.5, Math.min(1, Math.sqrt(SW_HIGH_RES_PIXEL_BUDGET / area))) : 1;
    } else {
      dpr = pickPixelRatio(width, height);
    }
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
