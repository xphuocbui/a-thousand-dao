/**
 * Live Fight P4a `ManagedScene` running all 17 ported GLSL shaders, two `FighterVisual`
 * portrait cards, and pooled `InstancedMesh` motes/props strictly inside `ResourceScope`.
 *
 * Mounts onto the single persistent `WebGLHost` (`webgl_context.ts`) with zero extra WebGL
 * contexts and guarantees `Δgeometries === 0 && Δtextures === 0` across 30+ mount/unmount cycles.
 */

import * as THREE from "three";
import type { FightPlaybackView } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import type { ManagedScene, RenderStats, WebGLHost } from "../webgl_host.js";
import {
  BOLT_POOL_SIZE,
  PARTICLE_POOL_SIZE,
  createFightMeshBank,
  setF,
  setV3,
  type FightMeshBank,
} from "./fight_mesh_bank.js";
import { PortraitCardVisual, type FighterVisual } from "./fighter_visual.js";
import { FIGHT_SHADER_NAMES } from "./shaders/index.js";
import { loadImageCached, type VfxRecipesBundle } from "./vfx_recipes_loader.js";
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

/** Persistent-host `ManagedScene` rendering the full P4a Fight Duel Scroll arena. */
export class FightScene implements ManagedScene {
  private scope: ResourceScope | null = null;
  private cameraRef: THREE.PerspectiveCamera | null = null;
  private bank: FightMeshBank | null = null;
  private textureCache = new Map<string, THREE.Texture>();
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
  private lastFrame: FightFrameState | null = null;
  private disposed = false;
  private mountToken = 0;

  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    this.disposed = false;
    this.scope = scope;
    this.cameraRef = camera;
    this.mountToken += 1;
    this.textureCache.clear();
    this.loadingUrls.clear();

    camera.near = 0.1;
    camera.far = 100;
    camera.position.set(0, 0, 9.0);
    camera.lookAt(0, 0, 0);

    this.bank = createFightMeshBank(scope, scene);

    // Mount two 4-method `FighterVisual` instances (P4a portrait cards above ward/aura layers).
    const cardA = new PortraitCardVisual(SIDE_A_BASE, 0.25);
    const cardB = new PortraitCardVisual(SIDE_B_BASE, 0.25);
    this.sideA = cardA;
    this.sideB = cardB;
    scene.add(cardA.group);
    scene.add(cardB.group);
    void this.loadFighters();
    this.applyFrameState();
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
    const size = new THREE.Vector2();
    renderer.getSize(size);
    if (size.x > 0 && size.y > 0) {
      camera.aspect = size.x / size.y;
      const tanHalfFov = Math.tan(THREE.MathUtils.degToRad(camera.fov * 0.5));
      const dist = Math.max(DUEL_HALF_Y / tanHalfFov, DUEL_HALF_X / camera.aspect / tanHalfFov);
      camera.position.z = dist;
      camera.updateProjectionMatrix();

      // Compute exact frustum coverage at background/domain depth (`z = -2.0` / `-1.2`) for edge-to-edge fill.
      const bd = this.bank?.meshes.get("backdrop");
      if (bd !== undefined) {
        const bgDist = dist - bd.position.z;
        const bgH = 2 * bgDist * tanHalfFov * 1.06;
        bd.scale.set(bgH * camera.aspect * 1.06, bgH, 1);
      }
      const dom = this.bank?.meshes.get("domain");
      if (dom !== undefined) {
        const dmDist = dist - dom.position.z;
        const dmH = 2 * dmDist * tanHalfFov * 1.06;
        dom.scale.set(dmH * camera.aspect * 1.06, dmH, 1);
        const uAspect = this.bank?.mats.get("domain")?.uniforms["uRectAspect"];
        if (uAspect !== undefined) uAspect.value = camera.aspect;
      }
    }
    renderer.render(scene, camera);
  }

  dispose(): void {
    this.disposed = true;
    this.mountToken += 1;
    this.sideA?.dispose();
    this.sideB?.dispose();
    this.sideA = null;
    this.sideB = null;
    this.textureCache.clear();
    this.loadingUrls.clear();
    this.bank = null;
    this.scope = null;
    this.cameraRef = null;
  }

  /** Exposes `sideA`/`sideB` as pure 4-method `FighterVisual` handles for P4b drop-in verification. */
  getFighterVisuals(): readonly [FighterVisual | null, FighterVisual | null] {
    return [this.sideA, this.sideB];
  }

  private async loadFighters(): Promise<void> {
    if (this.scope === null || this.sideA === null || this.sideB === null) {
      return;
    }
    const lookA = {
      side: "A" as const,
      name: this.playback?.side_a.name ?? "Cultivator A",
      realmIndex: this.playback?.side_a.realm_index ?? 0,
      element: this.playback?.side_a.element ?? "metal",
      portraitPath: this.playback?.side_a.portrait_path ?? null,
    };
    const lookB = {
      side: "B" as const,
      name: this.playback?.side_b.name ?? "Cultivator B",
      realmIndex: this.playback?.side_b.realm_index ?? 0,
      element: this.playback?.side_b.element ?? "fire",
      portraitPath: this.playback?.side_b.portrait_path ?? null,
    };
    this.sideA.group.clear();
    this.sideB.group.clear();
    await Promise.all([this.sideA.load(lookA, this.scope), this.sideB.load(lookB, this.scope)]);
  }

  private ensureTexture(url: string | null): THREE.Texture | null {
    if (url === null || url.length === 0 || this.scope === null) {
      return null;
    }
    const cached = this.textureCache.get(url);
    if (cached !== undefined) {
      return cached;
    }
    if (this.loadingUrls.has(url)) {
      return null;
    }
    this.loadingUrls.add(url);
    const token = this.mountToken;
    void loadImageCached(url).then((img) => {
      if (this.disposed || this.mountToken !== token || this.scope === null || img === null) {
        return;
      }
      const tex = this.scope.createTexture();
      tex.image = img;
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.needsUpdate = true;
      this.textureCache.set(url, tex);
    });
    return null;
  }

  private applyFrameState(): void {
    const bank = this.bank;
    if (bank === null) return;
    const f = evalFightFrame(this.playback, this.recipes, this.currentTMs, {
      reducedMotion: this.reducedMotion,
      elapsedSeconds: this.elapsedSeconds,
    });
    this.lastFrame = f;
    const rm = this.reducedMotion ? 1 : 0;

    if (this.cameraRef !== null) {
      this.cameraRef.position.x = f.shakeX;
      this.cameraRef.position.y = f.shakeY;
    }
    this.sideA?.pose(f.poseA, f.poseT01);
    this.sideB?.pose(f.poseB, f.poseT01);

    const bdMat = bank.mats.get("backdrop");
    setF(bdMat, "uTime", this.elapsedSeconds);
    setF(bdMat, "uIsTribulation", f.isTribulation ? 1 : 0);
    setF(bdMat, "uReducedMotion", rm);

    const domMesh = bank.meshes.get("domain");
    const domMat = bank.mats.get("domain");
    if (domMesh !== undefined) domMesh.visible = f.domainWash.active;
    if (f.domainWash.active) {
      const dt = this.ensureTexture(f.domainWash.maskUrl);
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
      daoMesh.position.set(f.daoArray.x, f.daoArray.y, -0.45);
      daoMesh.scale.setScalar(f.daoArray.scale);
    }
    setF(daoMat, "uOpacity", koActive ? 0.34 : 0.72);
    setF(daoMat, "uTime", this.elapsedSeconds); setF(daoMat, "uProgress", f.daoArray.progress);
    setF(daoMat, "uReducedMotion", rm); setF(daoMat, "uSymmetryN", f.daoArray.symmetryN);
    setF(daoMat, "uInnerMotif", f.daoArray.motif); setF(daoMat, "uOuterBandStyle", f.daoArray.outerBand);
    setF(daoMat, "uRingCount", f.daoArray.ringCount);
    setV3(daoMat, "uPrimaryColor", f.daoArray.palette.mid); setV3(daoMat, "uAccentColor", f.daoArray.palette.mid);
    setV3(daoMat, "uCoreColor", f.daoArray.palette.core);

    for (const [key, base, aura, ward] of [["A", SIDE_A_BASE, f.auraA, f.sideAWard], ["B", SIDE_B_BASE, f.auraB, f.sideBWard]] as const) {
      const aMesh = bank.meshes.get(`aura${key}`);
      const aMat = bank.mats.get(`aura${key}`);
      if (aMesh !== undefined) { aMesh.visible = aura.active; aMesh.position.set(base.x, base.y, -0.25); aMesh.scale.set(3.8, 4.9, 1); }
      setF(aMat, "uTime", this.elapsedSeconds); setF(aMat, "uMode", aura.mode); setF(aMat, "uProgress", aura.progress);
      setF(aMat, "uReducedMotion", rm); setV3(aMat, "uInkColor", aura.palette.ink); setV3(aMat, "uMidColor", aura.palette.mid); setV3(aMat, "uCoreColor", aura.palette.core);

      const wMesh = bank.meshes.get(`ward${key}`);
      const wMat = bank.mats.get(`ward${key}`);
      // Keep ward/KO mandalas behind portrait cards (`z = -0.12, renderOrder = 4`) so nameplates stay crisp.
      if (wMesh !== undefined) { wMesh.visible = ward.active; wMesh.position.set(base.x, base.y, -0.12); wMesh.scale.set(3.15, 3.9, 1); wMesh.renderOrder = 4; }
      const wt = this.ensureTexture(ward.textureUrl);
      if (wt !== null && wMat?.uniforms["uShellTex"] !== undefined) wMat.uniforms["uShellTex"].value = wt;
      setF(wMat, "uOpacity", ward.shatterProgress > 0 ? 0.32 : 0.56);
      setF(wMat, "uUseShellTex", wt !== null ? 1 : 0); setF(wMat, "uTime", this.elapsedSeconds);
      setF(wMat, "uCrackLevel", ward.crackLevel); setF(wMat, "uAbsorbPulse", ward.absorbPulse); setF(wMat, "uShatterProgress", ward.shatterProgress);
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
    if (rgMesh !== undefined) {
      rgMesh.visible = f.inkRing.active;
      rgMesh.position.set(f.inkRing.x, f.inkRing.y, koActive ? -0.06 : 1.5);
      rgMesh.renderOrder = koActive ? 4 : 8;
      rgMesh.scale.setScalar(f.inkRing.scale);
    }
    setF(rgMat, "uOpacity", koActive ? 0.36 : 0.82);
    setF(rgMat, "uProgress", f.inkRing.progress); setF(rgMat, "uRingCount", f.inkRing.count); setF(rgMat, "uReducedMotion", rm);
    setV3(rgMat, "uRingColor", f.inkRing.palette.mid); setV3(rgMat, "uCoreColor", f.inkRing.palette.core);

    const rbMesh = bank.meshes.get("inkRibbon"); const rbMat = bank.mats.get("inkRibbon");
    if (rbMesh !== undefined) { rbMesh.visible = f.inkRibbon.active; rbMesh.position.set(f.inkRibbon.x, f.inkRibbon.y, 1.55); rbMesh.rotation.z = f.inkRibbon.angle; rbMesh.scale.set(f.inkRibbon.scale, 1.15, 1); }
    setF(rbMat, "uHeadT", f.inkRibbon.headT); setF(rbMat, "uTailT", f.inkRibbon.tailT); setF(rbMat, "uReducedMotion", rm);
    setV3(rbMat, "uInkColor", f.inkRibbon.palette.ink); setV3(rbMat, "uMidColor", f.inkRibbon.palette.mid); setV3(rbMat, "uCoreColor", f.inkRibbon.palette.core);

    const bmMesh = bank.meshes.get("qiBeam"); const bmMat = bank.mats.get("qiBeam");
    if (bmMesh !== undefined) { bmMesh.visible = f.qiBeam.active; bmMesh.position.set(f.qiBeam.x, f.qiBeam.y, 1.75); bmMesh.rotation.z = f.qiBeam.angle; bmMesh.scale.set(f.qiBeam.width, f.qiBeam.height, 1); }
    setF(bmMat, "uTime", this.elapsedSeconds); setF(bmMat, "uProgress", f.qiBeam.progress); setF(bmMat, "uBeamStyle", f.qiBeam.style); setF(bmMat, "uReducedMotion", rm);
    setV3(bmMat, "uInkColor", f.qiBeam.palette.ink); setV3(bmMat, "uMidColor", f.qiBeam.palette.mid); setV3(bmMat, "uCoreColor", f.qiBeam.palette.core);

    for (let i = 0; i < BOLT_POOL_SIZE; i += 1) {
      const cmd = f.bolts[i]; const bMesh = bank.boltMeshes[i]; const bMat = bank.boltMats[i];
      if (cmd === undefined || bMesh === undefined || bMat === undefined) continue;
      bMesh.visible = cmd.active;
      if (cmd.active) {
        bMesh.position.set(cmd.x, cmd.y, 1.85 + i * 0.01); bMesh.rotation.z = cmd.angle; bMesh.scale.set(cmd.scale * 1.35, cmd.scale * 0.72, 1);
        setF(bMat, "uTime", this.elapsedSeconds); setF(bMat, "uMode", cmd.mode); setF(bMat, "uProgress", cmd.progress); setF(bMat, "uReducedMotion", rm);
        setV3(bMat, "uInkColor", cmd.palette.ink); setV3(bMat, "uMidColor", cmd.palette.mid); setV3(bMat, "uCoreColor", cmd.palette.core);
      }
    }

    const psMesh = bank.meshes.get("projSprite"); const psMat = bank.mats.get("projSprite");
    const leadBolt = f.bolts[0]; const psTex = leadBolt?.active ? this.ensureTexture(leadBolt.spriteUrl) : null;
    if (psMesh !== undefined) {
      psMesh.visible = leadBolt?.active === true && psTex !== null;
      if (leadBolt !== undefined && psTex !== null && psMat?.uniforms["uTexture"] !== undefined) {
        psMat.uniforms["uTexture"].value = psTex;
        psMesh.position.set(leadBolt.x, leadBolt.y, 1.92); psMesh.rotation.z = leadBolt.angle; psMesh.scale.set(leadBolt.scale * 1.3, leadBolt.scale * 0.85, 1);
      }
    }
    setF(psMat, "uTime", this.elapsedSeconds); setV3(psMat, "uPrimaryColor", f.daoArray.palette.mid); setV3(psMat, "uCoreColor", f.daoArray.palette.core);

    const blmMesh = bank.meshes.get("bloom"); const blmMat = bank.mats.get("bloom");
    if (blmMesh !== undefined) {
      blmMesh.visible = f.bloom.active;
      blmMesh.position.set(f.bloom.x, f.bloom.y, koActive ? -0.04 : 2.02);
      blmMesh.renderOrder = koActive ? 5 : 13;
      blmMesh.scale.setScalar(f.bloom.scale);
    }
    setF(blmMat, "uProgress", f.bloom.progress); setF(blmMat, "uMode", f.bloom.mode); setF(blmMat, "uReducedMotion", rm);
    setF(blmMat, "uOpacity", koActive ? 0.28 : f.flashIntensity > 0 ? Math.min(0.95, 0.4 + f.flashIntensity * 0.55) : 0.35);
    setV3(blmMat, "uMidColor", f.bloom.palette.mid); setV3(blmMat, "uCoreColor", f.bloom.palette.core);

    const fbTex = f.flipbook.active ? this.ensureTexture(f.flipbook.url) : null;
    const fbMesh = bank.meshes.get("flipbookAdd"); const fbMat = bank.mats.get("flipbookAdd");
    if (fbMesh !== undefined) {
      fbMesh.visible = fbTex !== null;
      fbMesh.position.set(f.flipbook.x, f.flipbook.y, koActive ? -0.02 : 2.08);
      fbMesh.renderOrder = koActive ? 5 : 15;
      fbMesh.scale.setScalar(f.flipbook.scale);
    }
    if (fbTex !== null && fbMat?.uniforms["uTexture"] !== undefined) fbMat.uniforms["uTexture"].value = fbTex;
    setF(fbMat, "uOpacity", koActive ? 0.48 : 0.92);
    setF(fbMat, "uProgress", f.flipbook.progress);
    const fbNormMesh = bank.meshes.get("flipbook");
    if (fbNormMesh !== undefined) fbNormMesh.visible = false;

    const pbTex = f.propBurn.active ? this.ensureTexture(f.propBurn.url) : null;
    const pbMesh = bank.meshes.get("propBurn"); const pbMat = bank.mats.get("propBurn");
    if (pbMesh !== undefined) { pbMesh.visible = pbTex !== null; pbMesh.position.set(f.propBurn.x, f.propBurn.y, 2.12); pbMesh.scale.setScalar(f.propBurn.scale); }
    if (pbTex !== null && pbMat?.uniforms["uTexture"] !== undefined) pbMat.uniforms["uTexture"].value = pbTex;
    setF(pbMat, "uDissolve", f.propBurn.dissolve); setV3(pbMat, "uBurnColor", f.propBurn.palette.mid);

    const count = Math.min(PARTICLE_POOL_SIZE, f.particles.length);
    bank.particleMesh.count = count;
    for (let i = 0; i < count; i += 1) {
      const p = f.particles[i];
      if (p === undefined) continue;
      this.dummy.position.set(p.x, p.y, p.z); this.dummy.rotation.set(0, 0, p.rotZ); this.dummy.scale.setScalar(p.scale); this.dummy.updateMatrix();
      bank.particleMesh.setMatrixAt(i, this.dummy.matrix);
      bank.particleColors[i * 4] = p.r; bank.particleColors[i * 4 + 1] = p.g; bank.particleColors[i * 4 + 2] = p.b; bank.particleColors[i * 4 + 3] = p.a;
      bank.particlePhases[i] = p.phase;
    }
    bank.particleMesh.instanceMatrix.needsUpdate = true;
    bank.colorAttr.needsUpdate = true;
    bank.phaseAttr.needsUpdate = true;
    setF(bank.particleMat, "uTime", this.elapsedSeconds);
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
