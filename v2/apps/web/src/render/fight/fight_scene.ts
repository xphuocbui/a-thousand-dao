/**
 * Live Fight `ManagedScene` running all 17 ported GLSL shaders, real painted Song-Ming
 * arena backdrop, two `FighterVisual` portrait cards (with beast/insect/tribulation support),
 * multi-beat choreography, textured prop particles (`uHasTexture`), normal & additive flipbooks,
 * all 4 projectile sprites, status auras, companion strikes, 14 xianxia support rigs,
 * and full Heavenly Tribulation overlays strictly inside `ResourceScope` (`Δgeometries === 0 && Δtextures === 0`).
 */

import * as THREE from "three";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { ResourceScope } from "../resource_scope.js";
import type { ManagedScene, RenderStats, WebGLHost } from "../webgl_host.js";
import { SUBDUED_WARD_RIPPLE_MAX } from "./fight_constants.js";
import { createFightMeshBank, setF, setV3, type FightMeshBank } from "./fight_mesh_bank.js";
import {
  applyBoltSprites,
  applyFlipbookMeshes,
  applyParticleBuffer,
  applyStatusAurasAndCompanion,
  applyXianxiaAndTribulation,
  resetBankTextures,
  uploadOwnedImageTexture,
  type FightTextureMode,
} from "./fight_scene_layers.js";
import {
  PORTRAIT_CARD_H,
  type FighterVisual,
} from "./fighter_visual.js";
import type { FighterRegistry, FighterStyleSetting } from "./living/fighter_registry.js";
import type { FormationDiagramData } from "./living/formation_ring_fx.js";
import { LivingStageController, type LivingSideModes } from "./living/living_stage_controller.js";
import { perspectiveScale } from "./living/living_stage_helpers.js";
import { applyStageAndForegroundShaders } from "./fight_scene_stage.js";
import { PORTRAIT_CARD_Z, computeFightStageLayout } from "./fight_stage_layout.js";
import { WallBeatFlashGate } from "./flash_safety.js";
import type { WardVisualState } from "./persistent_layer.js";
import { resolveArenaBackdropSpec } from "./portrait_resolver.js";
import { FIGHT_SHADER_NAMES } from "./shaders/index.js";
import { subdueDeniedFlipbook } from "./vfx_flipbook_eval.js";
import {
  isImageInRetryDelay,
  loadImageCached,
  releaseVfxImage,
  releaseVfxImageCache,
  retainVfxImageCache,
  type VfxRecipesBundle,
} from "./vfx_recipes_loader.js";
import {
  DUEL_HALF_X,
  DUEL_HALF_Y,
  evalFightFrame,
  type FightFrameState,
} from "./vfx_timeline.js";

export interface FightSceneInfo {
  readonly shaderCount: number;
  readonly tMs: number;
  readonly durationMs: number;
  readonly activeArchetype: string;
  readonly activeArtName: string;
  readonly flashesInWindow: number;
  readonly suppressedFlashes: number;
  readonly reducedMotion: boolean;
}

export interface FightCycleReport {
  readonly cyclesCompleted: number;
  readonly peakGeometries: number;
  readonly peakTextures: number;
  readonly afterUnmount: RenderStats;
}

export interface FightWindowControls {
  getStats: () => { readonly info: FightSceneInfo; readonly render: RenderStats };
  runCycles: (cycles: number) => FightCycleReport;
  setTimeMs: (tMs: number) => void;
  setReducedMotion: (flag: boolean) => void;
}

declare global {
  interface Window {
    __ttdFightStats?: () => { readonly info: FightSceneInfo; readonly render: RenderStats };
    __ttdFightControls?: FightWindowControls;
  }
}

/** Persistent-host `ManagedScene` rendering the full Fight Duel Scroll arena. */
export class FightScene implements ManagedScene {
  private assetScope: ResourceScope | null = null;
  private hostRef: WebGLHost | null = null;
  private readonly livingStage = new LivingStageController();
  private cameraRef: THREE.PerspectiveCamera | null = null;
  private lastRenderer: THREE.WebGLRenderer | null = null;
  private bank: FightMeshBank | null = null;
  private textureCache = new Map<string, THREE.Texture>();
  private textureAspectMap = new Map<string, number>();
  private textureSizeMap = new Map<string, readonly [number, number]>();
  private loadingUrls = new Set<string>();
  private sideA: FighterVisual | null = null;
  private sideB: FighterVisual | null = null;
  private dummy = new THREE.Object3D();
  private readonly viewportSize = new THREE.Vector2();

  private playback: FightPlaybackView | null = null;
  private recipes: VfxRecipesBundle | null = null;
  private placeContinentId: number | null = null;
  private currentTMs = 0;
  private playbackSpeed = 1;
  private reducedMotion = false;
  private colorblind = false;
  private readonly wallFlashGate = new WallBeatFlashGate();
  private elapsedSeconds = 0;
  private stageAspect = 3.1;
  private flankOffsetX = 4.65;
  private sideBaseY = 0.02;
  private visibleHalfX = DUEL_HALF_X;
  private visibleHalfY = DUEL_HALF_Y;
  private cameraDist = 9.0;
  private cardFramePx = new THREE.Vector2(200, 250);
  private cardScale = 1.0;
  private lastFrame: FightFrameState | null = null;
  /** Side modes the shader state was last built for. */
  private appliedModes: LivingSideModes | null = null;
  private disposed = false;
  private imageCacheRetained = false;
  private mountToken = 0;
  private restoreCanvas: HTMLCanvasElement | null = null;
  /** GPU-only textures (their bitmaps are closed) cannot come back by themselves after a context reset. */
  private readonly onContextRestored = (): void => {
    if (this.disposed || this.bank === null) return;
    this.mountToken += 1;
    // Recreate replaceable child assetScope so dead disposers never accumulate on `this.scope` (RC507-P2-15).
    this.assetScope?.dispose();
    this.assetScope = new ResourceScope();
    this.textureCache.clear();
    this.textureAspectMap.clear();
    this.textureSizeMap.clear();
    this.loadingUrls.clear();
    resetBankTextures(this.bank);
    void this.livingStage.rebuild().then(() => {
      this.syncSideVisualRefs();
      this.applyFrameState();
      this.hostRef?.renderOnce(0);
    });
    this.applyFrameState();
    this.hostRef?.renderOnce(0);
  };

  /** Captures `WebGLRenderer` before `mount()` so frame-0 textures use GPU bitmap upload + close (RC507-P2-15). */
  setRenderer(renderer: THREE.WebGLRenderer | null): void {
    if (this.lastRenderer === renderer) return;
    this.restoreCanvas?.removeEventListener("webglcontextrestored", this.onContextRestored);
    this.restoreCanvas = null;
    this.lastRenderer = renderer;
    if (renderer !== null && !this.disposed) {
      this.restoreCanvas = renderer.domElement;
      this.restoreCanvas.addEventListener("webglcontextrestored", this.onContextRestored);
    }
  }

  /** Attaches the owning `WebGLHost` so context-restore reloads trigger an immediate redraw. */
  attachHost(host: WebGLHost | null): void {
    this.hostRef = host;
    this.setRenderer(host?.renderer ?? null);
  }

  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    this.disposed = false;
    this.setRenderer(this.hostRef?.renderer ?? null);
    this.assetScope?.dispose();
    this.assetScope = new ResourceScope();
    this.cameraRef = camera;
    this.mountToken += 1;
    this.textureCache.clear();
    this.textureAspectMap.clear();
    this.textureSizeMap.clear();
    this.loadingUrls.clear();
    this.wallFlashGate.beginNewPlayback();
    if (!this.imageCacheRetained) { this.imageCacheRetained = true; retainVfxImageCache(); }

    camera.near = 0.1;
    camera.far = 100;
    camera.position.set(0, 0, 9.0);
    camera.lookAt(0, 0, 0);
    this.cameraDist = 9.0;

    this.bank = createFightMeshBank(scope, scene);
    this.livingStage.setRenderCallback(() => {
      if (!this.disposed) {
        this.syncSideVisualRefs();
        // A side may have swapped look while the fight is paused: card wards, auras and anchors follow it.
        const modes = this.livingStage.getSideModes();
        if (modes.A !== this.appliedModes?.A || modes.B !== this.appliedModes.B) this.applyFrameState();
        this.hostRef?.requestRender();
      }
    });
    this.livingStage.setReducedMotion(this.reducedMotion);
    this.livingStage.setColorblind(this.colorblind);
    this.livingStage.setPlaybackSpeed(this.playbackSpeed);
    this.livingStage.mount(scene);
    this.syncSideVisualRefs();
    this.applyFrameState();
  }

  getLayoutParams(): {
    readonly sideAX: number;
    readonly sideBX: number;
    readonly sideAY: number;
    readonly sideBY: number;
    readonly visibleHalfX: number;
    readonly visibleHalfY: number;
  } {
    const modes = this.livingStage.getSideModes();
    const kToZ0 = perspectiveScale(this.cameraDist, 0, PORTRAIT_CARD_Z);
    const posA = modes.A !== "fallback"
      ? this.livingStage.getSocketWorld("A", "chest")
      : { x: -this.flankOffsetX, y: this.sideBaseY };
    const posB = modes.B !== "fallback"
      ? this.livingStage.getSocketWorld("B", "chest")
      : { x: this.flankOffsetX, y: this.sideBaseY };
    const sA = modes.A !== "fallback" ? kToZ0 : 1;
    const sB = modes.B !== "fallback" ? kToZ0 : 1;
    return {
      sideAX: Number.isFinite(posA.x) ? posA.x * sA : -this.flankOffsetX,
      sideBX: Number.isFinite(posB.x) ? posB.x * sB : this.flankOffsetX,
      sideAY: Number.isFinite(posA.y) ? posA.y * sA : this.sideBaseY,
      sideBY: Number.isFinite(posB.y) ? posB.y * sB : this.sideBaseY,
      visibleHalfX: this.visibleHalfX,
      visibleHalfY: this.visibleHalfY,
    };
  }

  setPlayback(playback: FightPlaybackView | null, recipes: VfxRecipesBundle | null): void {
    this.playback = playback;
    this.recipes = recipes;
    this.wallFlashGate.beginNewPlayback();
    this.livingStage.setPlayback(playback, recipes);
    this.syncSideVisualRefs();
    this.applyFrameState();
  }

  /** Live-swaps `"style_c"` <-> `"chibi"` without resetting `tMs` or leaking GPU resources. */
  setFighterStyle(style: FighterStyleSetting | string): void {
    this.livingStage.setStyle(style);
    this.syncSideVisualRefs();
    this.applyFrameState();
    this.hostRef?.requestRender();
  }

  getFighterStyle(): FighterStyleSetting { return this.livingStage.getStyle(); }
  setFormationDiagram(side: "A" | "B", diagram: FormationDiagramData): void { this.livingStage.setFormationDiagram(side, diagram); }
  getSideModes(): LivingSideModes { return this.livingStage.getSideModes(); }
  setSideModeChangeListener(cb: ((modes: LivingSideModes) => void) | null): void { this.livingStage.setSideModeChangeListener(cb); }
  onSideModesChanged(cb: ((modes: LivingSideModes) => void) | null): void { this.livingStage.setSideModeChangeListener(cb); }
  setFighterRegistry(registry: FighterRegistry | null): void {
    this.livingStage.setRegistry(registry);
    this.syncSideVisualRefs();
    this.applyFrameState();
  }

  /** Sets effective real-time playback speed (`speed * paceMult`, clamped `>= 1`) for wall-clock flash safety. */
  setPlaybackSpeed(effectiveSpeed: number): void {
    const next = Number.isFinite(effectiveSpeed) && effectiveSpeed > 1 ? effectiveSpeed : 1;
    if (Math.abs(this.playbackSpeed - next) < 1e-4) return;
    this.playbackSpeed = next;
    this.livingStage.setPlaybackSpeed(next);
    this.applyFrameState();
  }

  setTimeMs(tMs: number): void { this.currentTMs = tMs; this.applyFrameState(); }
  setReducedMotion(flag: boolean): void { this.reducedMotion = flag; this.livingStage.setReducedMotion(flag); this.applyFrameState(); }
  setColorblind(flag: boolean): void { this.colorblind = flag; this.livingStage.setColorblind(flag); this.applyFrameState(); }
  /** Sets the active world place/continent painting ID for Duel Scroll backdrop selection (`W21-06-07`). */
  setPlaceContinentId(id: number | null): void {
    const next = typeof id === "number" && Number.isInteger(id) && id > 0 ? id : null;
    if (this.placeContinentId === next) return;
    this.placeContinentId = next;
    this.applyFrameState();
    this.hostRef?.requestRender();
  }
  latestFrame(): FightFrameState | null { return this.lastFrame; }

  info(): FightSceneInfo {
    return {
      shaderCount: FIGHT_SHADER_NAMES.length,
      tMs: this.lastFrame?.tMs ?? this.currentTMs,
      durationMs: this.lastFrame?.durationMs ?? 0,
      activeArchetype: this.lastFrame?.activeArchetype ?? "idle",
      activeArtName: this.lastFrame?.activeArtName ?? "",
      flashesInWindow: this.lastFrame?.flashesInWindow ?? 0,
      suppressedFlashes: this.lastFrame?.suppressedFlashes ?? 0,
      reducedMotion: this.reducedMotion,
    };
  }

  update(dtSeconds: number, _elapsedSeconds: number): void {
    if (!this.reducedMotion) {
      this.elapsedSeconds += dtSeconds;
    }
    this.livingStage.advanceWallClock(dtSeconds);
    this.applyFrameState();
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    this.lastRenderer = renderer;
    if (this.restoreCanvas === null) {
      this.restoreCanvas = renderer.domElement;
      this.restoreCanvas.addEventListener("webglcontextrestored", this.onContextRestored);
    }
    const layoutBefore = [this.flankOffsetX, this.sideBaseY, this.cardScale, this.visibleHalfX, this.visibleHalfY];
    renderer.getSize(this.viewportSize);
    const size = this.viewportSize;
    if (size.x > 0 && size.y > 0) {
      camera.aspect = size.x / size.y;
      this.stageAspect = camera.aspect;
      const tanHalfFov = Math.tan(THREE.MathUtils.degToRad(camera.fov * 0.5));
      const dist = Math.max(DUEL_HALF_Y / tanHalfFov, DUEL_HALF_X / camera.aspect / tanHalfFov);
      camera.position.z = dist;
      camera.updateProjectionMatrix();
      this.cameraDist = dist;

      const visibleHalfY = dist * tanHalfFov;
      const visibleHalfX = visibleHalfY * camera.aspect;
      this.visibleHalfX = visibleHalfX;
      this.visibleHalfY = visibleHalfY;
      const targetCardH = visibleHalfY * 2 * 0.50;
      const baseCardScale = Math.min(1.08, Math.max(0.76, targetCardH / PORTRAIT_CARD_H));
      const stageLayout = computeFightStageLayout(size.x, size.y, visibleHalfX, visibleHalfY, baseCardScale, dist);
      this.cardScale = stageLayout.cardScale;
      this.flankOffsetX = stageLayout.flankOffsetX;
      this.sideBaseY = stageLayout.baseY;
      this.cardFramePx.set(stageLayout.cardFramePxW, stageLayout.cardFramePxH);
      this.livingStage.updateViewport({
        stageW: size.x,
        stageH: size.y,
        visibleHalfX,
        visibleHalfY,
        cameraDist: dist,
        flankOffsetX: this.flankOffsetX,
        sideBaseY: this.sideBaseY,
        cardScale: this.cardScale,
      });

      const bd = this.bank?.meshes.get("backdrop");
      const bdMat = this.bank?.mats.get("backdrop");
      if (bd !== undefined) {
        const bgDist = dist - bd.position.z;
        const bgH = 2 * bgDist * tanHalfFov * 1.03;
        bd.scale.set(bgH * camera.aspect * 1.03, bgH, 1);
        setF(bdMat, "uRectAspect", camera.aspect);
      }
      const dom = this.bank?.meshes.get("domain");
      if (dom !== undefined) {
        const dmDist = dist - dom.position.z;
        const dmH = 2 * dmDist * tanHalfFov * 1.04;
        dom.scale.set(dmH * camera.aspect * 1.04, dmH, 1);
        setF(this.bank?.mats.get("domain"), "uRectAspect", camera.aspect);
      }
      const layoutNow = [this.flankOffsetX, this.sideBaseY, this.cardScale, this.visibleHalfX, this.visibleHalfY];
      if (layoutNow.some((v, i) => v !== layoutBefore[i])) this.applyFrameState();
    }
    renderer.render(scene, camera);
  }

  dispose(): void {
    this.disposed = true;
    this.mountToken += 1;
    this.restoreCanvas?.removeEventListener("webglcontextrestored", this.onContextRestored);
    this.restoreCanvas = null;
    this.livingStage.dispose();
    this.sideA = null;
    this.sideB = null;
    this.assetScope?.dispose();
    this.assetScope = null;
    this.textureCache.clear(); this.textureAspectMap.clear(); this.textureSizeMap.clear(); this.loadingUrls.clear();
    this.wallFlashGate.beginNewPlayback();
    this.lastFrame = null;
    if (this.imageCacheRetained) { this.imageCacheRetained = false; releaseVfxImageCache(); }
    this.lastRenderer = null; this.bank = null; this.cameraRef = null;
  }

  /** Exposes `sideA`/`sideB` as pure 4-method `FighterVisual` handles for P4b drop-in verification. */
  getFighterVisuals(): readonly [FighterVisual | null, FighterVisual | null] {
    this.syncSideVisualRefs();
    return [this.sideA, this.sideB];
  }

  private syncSideVisualRefs(): void {
    this.sideA = this.livingStage.getVisual("A");
    this.sideB = this.livingStage.getVisual("B");
  }

  private ensureTexture(url: string | null, mode: FightTextureMode, premultiply = false): THREE.Texture | null {
    const assetScope = this.assetScope;
    if (url === null || url.length === 0 || assetScope === null) return null;
    const key = `${mode}|${premultiply ? "pm" : "st"}|${url}`;
    const cached = this.textureCache.get(key);
    if (cached !== undefined) return cached;
    if (this.loadingUrls.has(key) || isImageInRetryDelay(url)) return null;
    this.loadingUrls.add(key);
    const token = this.mountToken;
    const isStillAlive = () => !this.disposed && this.mountToken === token && this.assetScope === assetScope;
    const rendererAtStart = this.lastRenderer;
    void loadImageCached(url)
      .then(async (img) => {
        if (!isStillAlive() || img === null) return;
        const renderer = this.lastRenderer ?? rendererAtStart;
        const uploaded = await uploadOwnedImageTexture(assetScope, renderer, img, isStillAlive, mode, premultiply);
        if (uploaded === null || !isStillAlive()) return;
        this.textureCache.set(key, uploaded.texture);
        this.textureAspectMap.set(url, uploaded.aspect);
        this.textureSizeMap.set(url, [uploaded.width, uploaded.height]);
        // Release CPU HTMLImageElement only when GPU bitmap upload succeeded (RC15-7B-P3-01).
        if (uploaded.usedBitmapUpload) releaseVfxImage(url);
        this.applyFrameState();
        this.hostRef?.requestRender();
      })
      .catch(() => { /* retry after failure backoff */ })
      .finally(() => {
        if (this.mountToken === token) this.loadingUrls.delete(key);
      });
    return null;
  }

  private applyFrameState(): void {
    const bank = this.bank;
    if (bank === null) return;
    this.syncSideVisualRefs();
    const modes = this.livingStage.getSideModes();
    this.appliedModes = modes;
    const sideAPos = modes.A !== "fallback" && this.sideA !== null
      ? this.sideA.anchor("chest")
      : { x: -this.flankOffsetX, y: this.sideBaseY };
    const sideBPos = modes.B !== "fallback" && this.sideB !== null
      ? this.sideB.anchor("chest")
      : { x: this.flankOffsetX, y: this.sideBaseY };
    const rawFrame = evalFightFrame(this.playback, this.recipes, this.currentTMs, {
      reducedMotion: this.reducedMotion,
      playbackSpeed: this.playbackSpeed,
      elapsedSeconds: this.elapsedSeconds,
      sideAX: sideAPos.x,
      sideBX: sideBPos.x,
      sideAY: sideAPos.y,
      sideBY: sideBPos.y,
      visibleHalfX: this.visibleHalfX,
      visibleHalfY: this.visibleHalfY,
    });
    const nowWallMs = typeof performance !== "undefined" ? performance.now() : Date.now();
    const gate = this.wallFlashGate.evaluate({
      reducedMotion: this.reducedMotion,
      tMs: rawFrame.tMs,
      nowWallMs,
      simFlashAdmitted: rawFrame.flashAdmitted,
      activeBeatKeys: rawFrame.activeFlashBeatKeys ?? [],
    });
    const totalSuppressed = rawFrame.suppressedFlashes + gate.wallSuppressed;
    const effFlashesInWindow = this.reducedMotion ? 0 : Math.max(rawFrame.flashesInWindow, gate.wallFlashesInWindow);
    const rawKo = rawFrame.poseA.kind === "ko" || rawFrame.poseB.kind === "ko";
    const subdueWard = (w: WardVisualState): WardVisualState =>
      ({ ...w, absorbPulse: 0, rippleStrength: Math.min(w.rippleStrength, SUBDUED_WARD_RIPPLE_MAX) });
    const deniedSealOpacity = rawFrame.tribulation.phase === 2 ? Math.min(rawFrame.tribulation.sealOpacity, 0.12) : 0;
    const f: FightFrameState = gate.flashAdmitted
      ? (gate.wallSuppressed > 0 || effFlashesInWindow !== rawFrame.flashesInWindow
          ? { ...rawFrame, flashesInWindow: effFlashesInWindow, suppressedFlashes: totalSuppressed, flashAdmitted: true }
          : rawFrame)
      : {
          ...rawFrame,
          flashIntensity: 0,
          flashAdmitted: false,
          flashesInWindow: effFlashesInWindow,
          suppressedFlashes: totalSuppressed,
          poseA: { ...rawFrame.poseA, flashAmount: 0 },
          poseB: { ...rawFrame.poseB, flashAmount: 0 },
          sideAWard: subdueWard(rawFrame.sideAWard),
          sideBWard: subdueWard(rawFrame.sideBWard),
          flipbook: subdueDeniedFlipbook(rawFrame.flipbook, rawKo),
          tribulation: { ...rawFrame.tribulation, pillarOpacity: 0, sealOpacity: deniedSealOpacity },
        };
    this.lastFrame = f;
    const rm = this.reducedMotion ? 1 : 0;
    const ensureTex = (url: string | null) => this.ensureTexture(url, "raw");
    const ensureSrgbTex = (url: string | null) => this.ensureTexture(url, "srgb");
    const ensureRigTex = (url: string | null) => this.ensureTexture(url, "raw", true);
    const aspectOf = (url: string | null) => (url !== null ? (this.textureAspectMap.get(url) ?? 1) : 1);

    if (this.cameraRef !== null) {
      this.cameraRef.position.x = f.shakeX;
      this.cameraRef.position.y = f.shakeY;
    }
    this.livingStage.syncFrame(f);

    const bdMat = bank.mats.get("backdrop");
    const bdSpec = resolveArenaBackdropSpec(f.isTribulation, this.playback?.seed ?? "default", this.placeContinentId);
    // Tribulation mode renders procedural storm sky and never samples `uTexture`, so skip the unused fetch.
    let activeBdUrl = bdSpec.url;
    let activeBdMode = bdSpec.mode;
    let bdTex = f.isTribulation ? null : ensureTex(bdSpec.url);
    if (!f.isTribulation && bdTex === null && isImageInRetryDelay(bdSpec.url)) {
      activeBdUrl = bdSpec.fallbackUrl;
      activeBdMode = "arena";
      bdTex = ensureTex(bdSpec.fallbackUrl);
    }
    if (bdTex !== null && bdMat?.uniforms["uTexture"] !== undefined) {
      bdMat.uniforms["uTexture"].value = bdTex;
      const aspect = this.textureAspectMap.get(activeBdUrl);
      if (aspect !== undefined) setF(bdMat, "uTexAspect", aspect);
    }
    const useTexMode = bdTex === null ? 0 : activeBdMode === "arena" ? 2 : 1;
    setF(bdMat, "uUseTexture", useTexMode);
    setF(bdMat, "uRectAspect", this.stageAspect);
    setF(bdMat, "uExposure", 0.46);
    setF(bdMat, "uDesaturate", 0.26);
    setF(bdMat, "uVignetteStrength", activeBdMode === "arena" ? 0.92 : 0.84);
    setF(bdMat, "uTime", this.elapsedSeconds);
    setF(bdMat, "uIsTribulation", f.isTribulation ? 1 : 0);
    setF(bdMat, "uReducedMotion", rm);
    if (f.tribulation.active) {
      setV3(bdMat, "uTribPrimary", f.tribulation.backdropPrimary);
      setV3(bdMat, "uTribShadow", f.tribulation.backdropShadow);
    }

    const domMesh = bank.meshes.get("domain");
    const domMat = bank.mats.get("domain");
    if (domMesh !== undefined) domMesh.visible = f.domainWash.active;
    if (f.domainWash.active) {
      const dt = ensureTex(f.domainWash.maskUrl);
      setF(domMat, "uHasTexture", dt !== null ? 1 : 0);
      if (dt !== null && domMat?.uniforms["uTexture"] !== undefined) domMat.uniforms["uTexture"].value = dt;
      setF(domMat, "uProgress", f.domainWash.progress);
      setF(domMat, "uReducedMotion", rm);
      setV3(domMat, "uTintColor", f.domainWash.palette.mid);
      setV3(domMat, "uSecondaryColor", f.domainWash.palette.core);
    }

    const koActive = f.poseA.kind === "ko" || f.poseB.kind === "ko";
    const sizeOf = (url: string | null) => (url !== null ? this.textureSizeMap.get(url) : undefined);
    applyStageAndForegroundShaders({
      bank, f,
      sideAPos: this.sideA?.anchor("chest") ?? sideAPos,
      sideBPos: this.sideB?.anchor("chest") ?? sideBPos,
      cardScale: this.cardScale, cardFramePx: this.cardFramePx,
      elapsedSeconds: this.elapsedSeconds, reducedMotion: this.reducedMotion,
      colorblind: this.colorblind, koActive, ensureTex, aspectOf, sizeOf,
      suppressWardA: modes.A !== "fallback",
      suppressWardB: modes.B !== "fallback",
      suppressAuraA: modes.A !== "fallback",
      suppressAuraB: modes.B !== "fallback",
    });
    applyBoltSprites(bank, f, ensureTex, this.elapsedSeconds, rm, aspectOf);
    applyStatusAurasAndCompanion(bank, f, ensureSrgbTex, sideAPos, sideBPos, this.cardScale, this.elapsedSeconds, this.reducedMotion, this.colorblind, {
      A: modes.A === "living",
      B: modes.B === "living",
    });
    applyXianxiaAndTribulation(bank, f, ensureSrgbTex, ensureRigTex, aspectOf);
    applyFlipbookMeshes(bank, f, ensureTex, koActive, this.reducedMotion);
    applyParticleBuffer(bank, f, ensureTex, this.dummy, this.elapsedSeconds);
  }
}

/** Installs `window.__ttdFightStats` / `window.__ttdFightControls` for Playwright & 30-cycle leak verification. */
export function attachFightControls(host: WebGLHost, scene: FightScene): () => void {
  scene.attachHost(host);
  const controls: FightWindowControls = {
    getStats: () => ({ info: scene.info(), render: host.stats() }),
    setTimeMs: (tMs: number) => { scene.setTimeMs(tMs); host.renderOnce(0); },
    setReducedMotion: (flag: boolean) => { scene.setReducedMotion(flag); host.renderOnce(0); },
    runCycles: (cycles: number) => {
      host.stopLoop();
      let peakGeometries = 0;
      let peakTextures = 0;
      let afterUnmount = host.stats();
      for (let i = 0; i < cycles; i += 1) {
        host.mountScene(scene);
        host.renderOnce(1 / 60);
        const cur = host.stats();
        peakGeometries = Math.max(peakGeometries, cur.geometries);
        peakTextures = Math.max(peakTextures, cur.textures);
        host.unmountScene();
        afterUnmount = host.stats();
      }
      return { cyclesCompleted: cycles, peakGeometries, peakTextures, afterUnmount };
    },
  };
  window.__ttdFightStats = controls.getStats;
  window.__ttdFightControls = controls;
  return () => {
    delete window.__ttdFightStats;
    delete window.__ttdFightControls;
  };
}
