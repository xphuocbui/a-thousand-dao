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
import { createFightMeshBank, setF, setV3, type FightMeshBank } from "./fight_mesh_bank.js";
import {
  applyBoltSprites,
  applyFlipbookMeshes,
  applyParticleBuffer,
  applyStatusAurasAndCompanion,
  applyXianxiaAndTribulation,
  uploadOwnedImageTexture,
} from "./fight_scene_layers.js";
import {
  PORTRAIT_CARD_H,
  PORTRAIT_CARD_W,
  PortraitCardVisual,
  type FighterVisual,
} from "./fighter_visual.js";
import { resolveArenaBackdropUrl } from "./portrait_resolver.js";
import { FIGHT_SHADER_NAMES } from "./shaders/index.js";
import { clearVfxImageCache, loadImageCached, type VfxRecipesBundle } from "./vfx_recipes_loader.js";
import {
  DUEL_HALF_X,
  DUEL_HALF_Y,
  SIDE_A_BASE,
  SIDE_B_BASE,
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
  private scope: ResourceScope | null = null;
  private fighterScope: ResourceScope | null = null;
  private fighterLoadToken = 0;
  private cameraRef: THREE.PerspectiveCamera | null = null;
  private lastRenderer: THREE.WebGLRenderer | null = null;
  private bank: FightMeshBank | null = null;
  private textureCache = new Map<string, THREE.Texture>();
  private textureAspectMap = new Map<string, number>();
  private loadingUrls = new Set<string>();
  private sideA: PortraitCardVisual | null = null;
  private sideB: PortraitCardVisual | null = null;
  private dummy = new THREE.Object3D();

  private playback: FightPlaybackView | null = null;
  private recipes: VfxRecipesBundle | null = null;
  private currentTMs = 0;
  private reducedMotion = false;
  private colorblind = false;
  private elapsedSeconds = 0;
  private stageAspect = 3.1;
  private flankOffsetX = 4.65;
  private visibleHalfX = DUEL_HALF_X;
  private visibleHalfY = DUEL_HALF_Y;
  private cardFramePx = new THREE.Vector2(240, 320);
  private cardScale = 1.24;
  private lastFrame: FightFrameState | null = null;
  private disposed = false;
  private mountToken = 0;

  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    this.disposed = false;
    this.scope = scope;
    this.cameraRef = camera;
    this.mountToken += 1;
    this.textureCache.clear();
    this.textureAspectMap.clear();
    this.loadingUrls.clear();
    clearVfxImageCache();

    camera.near = 0.1;
    camera.far = 100;
    camera.position.set(0, 0, 9.0);
    camera.lookAt(0, 0, 0);

    this.bank = createFightMeshBank(scope, scene);

    const cardA = new PortraitCardVisual({ x: -this.flankOffsetX, y: SIDE_A_BASE.y }, 0.25);
    const cardB = new PortraitCardVisual({ x: this.flankOffsetX, y: SIDE_B_BASE.y }, 0.25);
    cardA.setBaseLayout({ x: -this.flankOffsetX, y: 0 }, this.cardScale);
    cardB.setBaseLayout({ x: this.flankOffsetX, y: 0 }, this.cardScale);
    this.sideA = cardA;
    this.sideB = cardB;
    scene.add(cardA.group);
    scene.add(cardB.group);
    if (this.playback !== null) {
      void this.loadFighters();
    }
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
    return {
      sideAX: -this.flankOffsetX,
      sideBX: this.flankOffsetX,
      sideAY: 0.02,
      sideBY: 0.02,
      visibleHalfX: this.visibleHalfX,
      visibleHalfY: this.visibleHalfY,
    };
  }

  setPlayback(playback: FightPlaybackView | null, recipes: VfxRecipesBundle | null): void {
    this.playback = playback;
    this.recipes = recipes;
    void this.loadFighters();
    this.applyFrameState();
  }

  setTimeMs(tMs: number): void {
    this.currentTMs = tMs;
    this.applyFrameState();
  }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    this.applyFrameState();
  }

  setColorblind(flag: boolean): void {
    this.colorblind = flag;
    this.applyFrameState();
  }

  latestFrame(): FightFrameState | null {
    return this.lastFrame;
  }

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
    this.applyFrameState();
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    this.lastRenderer = renderer;
    const size = new THREE.Vector2();
    renderer.getSize(size);
    if (size.x > 0 && size.y > 0) {
      camera.aspect = size.x / size.y;
      this.stageAspect = camera.aspect;
      const tanHalfFov = Math.tan(THREE.MathUtils.degToRad(camera.fov * 0.5));
      const dist = Math.max(DUEL_HALF_Y / tanHalfFov, DUEL_HALF_X / camera.aspect / tanHalfFov);
      camera.position.z = dist;
      camera.updateProjectionMatrix();

      const visibleHalfY = dist * tanHalfFov;
      const visibleHalfX = visibleHalfY * camera.aspect;
      this.visibleHalfX = visibleHalfX;
      this.visibleHalfY = visibleHalfY;
      const targetCardH = visibleHalfY * 2 * 0.72;
      this.cardScale = Math.min(1.48, Math.max(0.92, targetCardH / PORTRAIT_CARD_H));
      const cardHalfW = PORTRAIT_CARD_W * 0.5 * this.cardScale;
      const flankIdeal = Math.max(visibleHalfX - cardHalfW - visibleHalfX * 0.055, 3.6);
      this.flankOffsetX = Math.min(visibleHalfX - cardHalfW * 0.85, Math.max(3.6, flankIdeal));
      const pxPerWorldY = size.y / Math.max(visibleHalfY * 2, 0.01);
      this.cardFramePx.set(
        Math.max(48, Math.round(PORTRAIT_CARD_W * this.cardScale * pxPerWorldY)),
        Math.max(64, Math.round(PORTRAIT_CARD_H * this.cardScale * pxPerWorldY)),
      );
      this.sideA?.setBaseLayout({ x: -this.flankOffsetX, y: 0.02 }, this.cardScale);
      this.sideB?.setBaseLayout({ x: this.flankOffsetX, y: 0.02 }, this.cardScale);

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
    }
    renderer.render(scene, camera);
  }

  dispose(): void {
    this.disposed = true;
    this.mountToken += 1;
    this.fighterLoadToken += 1;
    this.sideA?.dispose();
    this.sideB?.dispose();
    this.fighterScope?.dispose();
    this.fighterScope = null;
    this.sideA = null;
    this.sideB = null;
    this.textureCache.clear();
    this.textureAspectMap.clear();
    this.loadingUrls.clear();
    clearVfxImageCache();
    this.lastRenderer = null;
    this.bank = null;
    this.scope = null;
    this.cameraRef = null;
  }

  /** Exposes `sideA`/`sideB` as pure 4-method `FighterVisual` handles for P4b drop-in verification. */
  getFighterVisuals(): readonly [FighterVisual | null, FighterVisual | null] {
    return [this.sideA, this.sideB];
  }

  private async loadFighters(): Promise<void> {
    if (this.scope === null || this.sideA === null || this.sideB === null) return;
    this.fighterLoadToken += 1;
    const token = this.fighterLoadToken;
    this.sideA.group.clear();
    this.sideB.group.clear();
    this.fighterScope?.dispose();
    const localScope = new ResourceScope();
    this.fighterScope = localScope;

    const isTrib =
      this.playback?.side_b.person_id?.startsWith("tk_") === true ||
      this.playback?.side_b.name.startsWith("tk_") === true ||
      this.playback?.log_rows.some(
        (r) => r.name === "tribulation_strike" || r.vfx_recipe_key === "tribulation_strike",
      ) === true;
    const phase: 1 | 2 = (this.lastFrame?.sideBHp ?? 1) <= 0.5 ? 2 : 1;
    const lookA = {
      side: "A" as const,
      name: this.playback?.side_a.name ?? "Cultivator A",
      realmIndex: this.playback?.side_a.realm_index ?? 0,
      element: this.playback?.side_a.element ?? "metal",
      portraitPath: this.playback?.side_a.portrait_path ?? null,
      entityId: this.playback?.side_a.person_id ?? null,
    };
    const lookB = {
      side: "B" as const,
      name: this.playback?.side_b.name ?? "Cultivator B",
      realmIndex: this.playback?.side_b.realm_index ?? 0,
      element: this.playback?.side_b.element ?? "fire",
      portraitPath: this.playback?.side_b.portrait_path ?? null,
      entityId: this.playback?.side_b.person_id ?? null,
      kind: isTrib ? ("tribulation" as const) : undefined,
      phase,
    };
    await Promise.all([this.sideA.load(lookA, localScope), this.sideB.load(lookB, localScope)]);
    if (this.disposed || this.fighterLoadToken !== token) {
      localScope.dispose();
    }
  }

  private ensureTexture(url: string | null): THREE.Texture | null {
    if (url === null || url.length === 0 || this.scope === null) return null;
    const cached = this.textureCache.get(url);
    if (cached !== undefined) return cached;
    if (this.loadingUrls.has(url)) return null;
    this.loadingUrls.add(url);
    const token = this.mountToken;
    const scope = this.scope;
    const isStillAlive = () => !this.disposed && this.mountToken === token && this.scope === scope;
    void loadImageCached(url).then(async (img) => {
      if (!isStillAlive()) return;
      if (img === null) {
        this.loadingUrls.delete(url);
        return;
      }
      const uploaded = await uploadOwnedImageTexture(scope, this.lastRenderer, img, isStillAlive);
      if (uploaded === null || !isStillAlive()) {
        this.loadingUrls.delete(url);
        return;
      }
      this.textureCache.set(url, uploaded.texture);
      this.textureAspectMap.set(url, uploaded.aspect);
      this.applyFrameState();
    });
    return null;
  }

  private applyFrameState(): void {
    const bank = this.bank;
    if (bank === null) return;
    const sideAPos = { x: -this.flankOffsetX, y: 0.02 };
    const sideBPos = { x: this.flankOffsetX, y: 0.02 };
    const f = evalFightFrame(this.playback, this.recipes, this.currentTMs, {
      reducedMotion: this.reducedMotion,
      elapsedSeconds: this.elapsedSeconds,
      sideAX: sideAPos.x,
      sideBX: sideBPos.x,
      sideAY: sideAPos.y,
      sideBY: sideBPos.y,
      visibleHalfX: this.visibleHalfX,
      visibleHalfY: this.visibleHalfY,
    });
    this.lastFrame = f;
    const rm = this.reducedMotion ? 1 : 0;
    const ensureTex = (url: string | null) => this.ensureTexture(url);

    if (this.cameraRef !== null) {
      this.cameraRef.position.x = f.shakeX;
      this.cameraRef.position.y = f.shakeY;
    }
    this.sideA?.pose(f.poseA, f.poseT01);
    this.sideB?.pose(f.poseB, f.poseT01);

    const bdMat = bank.mats.get("backdrop");
    const bdUrl = resolveArenaBackdropUrl(f.isTribulation, this.playback?.seed ?? "default");
    const bdTex = ensureTex(bdUrl);
    if (bdTex !== null && bdMat?.uniforms["uTexture"] !== undefined) {
      bdMat.uniforms["uTexture"].value = bdTex;
      const aspect = this.textureAspectMap.get(bdUrl);
      if (aspect !== undefined) setF(bdMat, "uTexAspect", aspect);
    }
    setF(bdMat, "uUseTexture", bdTex !== null ? 1 : 0);
    setF(bdMat, "uRectAspect", this.stageAspect);
    setF(bdMat, "uExposure", 1.12);
    setF(bdMat, "uDesaturate", 0.10);
    setF(bdMat, "uVignetteStrength", 0.30);
    setF(bdMat, "uTime", this.elapsedSeconds);
    setF(bdMat, "uIsTribulation", f.isTribulation ? 1 : 0);
    setF(bdMat, "uReducedMotion", rm);
    if (f.tribulation.active) {
      setV3(bdMat, "uTribPrimary", f.tribulation.primary);
      setV3(bdMat, "uTribShadow", f.tribulation.shadow);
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
    const daoMesh = bank.meshes.get("dao");
    const daoMat = bank.mats.get("dao");
    if (daoMesh !== undefined) {
      daoMesh.visible = f.daoArray.active;
      const daoX = f.daoArray.x === SIDE_A_BASE.x ? sideAPos.x : f.daoArray.x === SIDE_B_BASE.x ? sideBPos.x : f.daoArray.x;
      daoMesh.position.set(daoX, f.daoArray.y, -0.45);
      daoMesh.scale.setScalar(f.daoArray.scale);
    }
    setF(daoMat, "uOpacity", koActive ? 0.28 : 0.62);
    setF(daoMat, "uTime", this.elapsedSeconds); setF(daoMat, "uProgress", f.daoArray.progress);
    setF(daoMat, "uReducedMotion", rm); setF(daoMat, "uSymmetryN", f.daoArray.symmetryN);
    setF(daoMat, "uInnerMotif", f.daoArray.motif); setF(daoMat, "uOuterBandStyle", f.daoArray.outerBand);
    setF(daoMat, "uRingCount", f.daoArray.ringCount);
    setV3(daoMat, "uPrimaryColor", f.daoArray.palette.mid); setV3(daoMat, "uAccentColor", f.daoArray.palette.mid);
    setV3(daoMat, "uCoreColor", f.daoArray.palette.core);

    for (const [key, base, aura, ward] of [["A", sideAPos, f.auraA, f.sideAWard], ["B", sideBPos, f.auraB, f.sideBWard]] as const) {
      const aMesh = bank.meshes.get(`aura${key}`);
      const aMat = bank.mats.get(`aura${key}`);
      if (aMesh !== undefined) {
        aMesh.visible = aura.active;
        aMesh.position.set(base.x, base.y, -0.25);
        aMesh.scale.set(3.8 * this.cardScale, 4.9 * this.cardScale, 1);
      }
      setF(aMat, "uTime", this.elapsedSeconds); setF(aMat, "uMode", aura.mode); setF(aMat, "uProgress", aura.progress);
      setF(aMat, "uReducedMotion", rm); setV3(aMat, "uInkColor", aura.palette.ink); setV3(aMat, "uMidColor", aura.palette.mid); setV3(aMat, "uCoreColor", aura.palette.core);

      const wMesh = bank.meshes.get(`ward${key}`);
      const wMat = bank.mats.get(`ward${key}`);
      if (wMesh !== undefined) {
        wMesh.visible = ward.active;
        wMesh.position.set(base.x, base.y, -0.12);
        wMesh.scale.set(3.2 * this.cardScale, 4.1 * this.cardScale, 1);
        wMesh.renderOrder = 4;
      }
      const wt = ensureTex(ward.textureUrl);
      if (wt !== null && wMat?.uniforms["uShellTex"] !== undefined) wMat.uniforms["uShellTex"].value = wt;
      setF(wMat, "uOpacity", ward.shatterProgress > 0 ? 0.30 : 0.54);
      setF(wMat, "uUseShellTex", wt !== null ? 1 : 0); setF(wMat, "uTime", this.elapsedSeconds);
      setF(wMat, "uCrackLevel", ward.crackLevel); setF(wMat, "uAbsorbPulse", ward.absorbPulse); setF(wMat, "uShatterProgress", ward.shatterProgress);
      setF(wMat, "uRippleProgress", ward.rippleProgress); setF(wMat, "uRippleStrength", ward.rippleStrength);
      if (wMat?.uniforms["uFrameSize"] !== undefined) {
        (wMat.uniforms["uFrameSize"].value as THREE.Vector2).copy(this.cardFramePx);
      }
      if (wMat?.uniforms["uHitUv"] !== undefined) {
        (wMat.uniforms["uHitUv"].value as THREE.Vector2).set(ward.hitUv[0], ward.hitUv[1]);
      }
      setF(wMat, "uColourblindDashed", this.colorblind ? 1 : 0); setF(wMat, "uReducedMotion", rm);
      setV3(wMat, "uTintColor", aura.palette.mid); setV3(wMat, "uCoreColor", aura.palette.core);
    }

    const fisMesh = bank.meshes.get("fissure"); const fisMat = bank.mats.get("fissure");
    if (fisMesh !== undefined) { fisMesh.visible = f.fissure.active; fisMesh.position.set(f.fissure.x, f.fissure.y, 1.2); fisMesh.scale.setScalar(f.fissure.scale); }
    setF(fisMat, "uProgress", f.fissure.progress); setF(fisMat, "uReducedMotion", rm);
    setV3(fisMat, "uMidColor", f.fissure.palette.mid); setV3(fisMat, "uCoreColor", f.fissure.palette.core);

    const blMesh = bank.meshes.get("blade"); const blMat = bank.mats.get("blade");
    if (blMesh !== undefined) { blMesh.visible = f.bladeArc.active; blMesh.position.set(f.bladeArc.x, f.bladeArc.y, 1.45); blMesh.rotation.z = f.bladeArc.rotZ; blMesh.scale.setScalar(f.bladeArc.scale); }
    setF(blMat, "uProgress", f.bladeArc.progress); setF(blMat, "uFlipDir", f.bladeArc.flipDir); setF(blMat, "uReducedMotion", rm);
    setV3(blMat, "uInkColor", f.bladeArc.palette.ink); setV3(blMat, "uMidColor", f.bladeArc.palette.mid); setV3(blMat, "uCoreColor", f.bladeArc.palette.core);

    const rgMesh = bank.meshes.get("inkRing"); const rgMat = bank.mats.get("inkRing");
    if (rgMesh !== undefined) { rgMesh.visible = f.inkRing.active; rgMesh.position.set(f.inkRing.x, f.inkRing.y, koActive ? -0.06 : 1.5); rgMesh.renderOrder = koActive ? 4 : 8; rgMesh.scale.setScalar(f.inkRing.scale); }
    setF(rgMat, "uOpacity", koActive ? 0.34 : 0.78); setF(rgMat, "uProgress", f.inkRing.progress);
    setF(rgMat, "uRingCount", f.inkRing.count); setF(rgMat, "uReducedMotion", rm);
    setV3(rgMat, "uRingColor", f.inkRing.palette.mid); setV3(rgMat, "uCoreColor", f.inkRing.palette.core);

    const rbMesh = bank.meshes.get("inkRibbon"); const rbMat = bank.mats.get("inkRibbon");
    if (rbMesh !== undefined) { rbMesh.visible = f.inkRibbon.active; rbMesh.position.set(f.inkRibbon.x, f.inkRibbon.y, 1.55); rbMesh.rotation.z = f.inkRibbon.angle; rbMesh.scale.set(f.inkRibbon.scale, 1.15, 1); }
    setF(rbMat, "uHeadT", f.inkRibbon.headT); setF(rbMat, "uTailT", f.inkRibbon.tailT); setF(rbMat, "uReducedMotion", rm);
    setV3(rbMat, "uInkColor", f.inkRibbon.palette.ink); setV3(rbMat, "uMidColor", f.inkRibbon.palette.mid); setV3(rbMat, "uCoreColor", f.inkRibbon.palette.core);

    const bmMesh = bank.meshes.get("qiBeam"); const bmMat = bank.mats.get("qiBeam");
    if (bmMesh !== undefined) { bmMesh.visible = f.qiBeam.active; bmMesh.position.set(f.qiBeam.x, f.qiBeam.y, 1.75); bmMesh.rotation.z = f.qiBeam.angle; bmMesh.scale.set(f.qiBeam.width, f.qiBeam.height, 1); }
    setF(bmMat, "uTime", this.elapsedSeconds); setF(bmMat, "uProgress", f.qiBeam.progress); setF(bmMat, "uBeamStyle", f.qiBeam.style); setF(bmMat, "uReducedMotion", rm);
    setV3(bmMat, "uInkColor", f.qiBeam.palette.ink); setV3(bmMat, "uMidColor", f.qiBeam.palette.mid); setV3(bmMat, "uCoreColor", f.qiBeam.palette.core);

    applyBoltSprites(bank, f, ensureTex, this.elapsedSeconds, rm);
    applyStatusAurasAndCompanion(bank, f, ensureTex, sideAPos, sideBPos, this.cardScale, this.elapsedSeconds, this.reducedMotion);
    applyXianxiaAndTribulation(bank, f, ensureTex);

    const blmMesh = bank.meshes.get("bloom"); const blmMat = bank.mats.get("bloom");
    if (blmMesh !== undefined) { blmMesh.visible = f.bloom.active; blmMesh.position.set(f.bloom.x, f.bloom.y, koActive ? -0.04 : 2.02); blmMesh.renderOrder = koActive ? 5 : 13; blmMesh.scale.setScalar(f.bloom.scale); }
    setF(blmMat, "uProgress", f.bloom.progress); setF(blmMat, "uMode", f.bloom.mode); setF(blmMat, "uReducedMotion", rm);
    setF(blmMat, "uOpacity", koActive ? 0.24 : f.flashIntensity > 0 ? Math.min(0.92, 0.36 + f.flashIntensity * 0.5) : 0.32);
    setV3(blmMat, "uMidColor", f.bloom.palette.mid); setV3(blmMat, "uCoreColor", f.bloom.palette.core);

    applyFlipbookMeshes(bank, f, ensureTex, koActive);

    const pbTex = f.propBurn.active ? ensureTex(f.propBurn.url) : null;
    const pbMesh = bank.meshes.get("propBurn"); const pbMat = bank.mats.get("propBurn");
    if (pbMesh !== undefined) { pbMesh.visible = pbTex !== null; pbMesh.position.set(f.propBurn.x, f.propBurn.y, 2.12); pbMesh.scale.setScalar(f.propBurn.scale); }
    if (pbTex !== null && pbMat?.uniforms["uTexture"] !== undefined) pbMat.uniforms["uTexture"].value = pbTex;
    setF(pbMat, "uDissolve", f.propBurn.dissolve); setV3(pbMat, "uBurnColor", f.propBurn.palette.mid);

    applyParticleBuffer(bank, f, ensureTex, this.dummy, this.elapsedSeconds);
  }
}

/** Installs `window.__ttdFightStats` / `window.__ttdFightControls` for Playwright & 30-cycle leak verification. */
export function attachFightControls(host: WebGLHost, scene: FightScene): () => void {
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
