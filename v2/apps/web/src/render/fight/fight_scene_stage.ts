/**
 * Stage, ward-mandala, and foreground shader uniform bindings extracted from `fight_scene.ts`
 * so `fight_scene.ts` stays well under the 600 LOC ceiling.
 */

import * as THREE from "three";
import { setF, setV3, type FightMeshBank } from "./fight_mesh_bank.js";
import type { Vec2 } from "./fighter_visual.js";
import { SIDE_A_BASE, SIDE_B_BASE, type FightFrameState } from "./vfx_timeline.js";

export interface StageShaderInputs {
  readonly bank: FightMeshBank;
  readonly f: FightFrameState;
  readonly sideAPos: Vec2;
  readonly sideBPos: Vec2;
  readonly cardScale: number;
  readonly cardFramePx: THREE.Vector2;
  readonly elapsedSeconds: number;
  readonly reducedMotion: boolean;
  readonly colorblind: boolean;
  readonly koActive: boolean;
  readonly ensureTex: (url: string | null) => THREE.Texture | null;
  readonly aspectOf: (url: string | null) => number;
  readonly sizeOf: (url: string | null) => readonly [number, number] | undefined;
}

function ensureF(mat: THREE.ShaderMaterial | undefined, name: string, v: number): void {
  if (mat === undefined) return;
  const u = mat.uniforms[name];
  if (u !== undefined) u.value = v;
  else mat.uniforms[name] = { value: v };
}

/** Applies dao array, fighter auras, ward mandalas (in front of portrait cards; RC507-P1-06 & RC507-P2-12), and foreground shader FX. */
export function applyStageAndForegroundShaders(s: StageShaderInputs): void {
  const { bank, f, sideAPos, sideBPos, cardScale, cardFramePx, elapsedSeconds, reducedMotion, colorblind, koActive, ensureTex, aspectOf, sizeOf } = s;
  const rm = reducedMotion ? 1 : 0;
  const flashAllowed = f.flashAdmitted !== false && !reducedMotion;
  const flashF = flashAllowed ? 1 : 0;
  const calmOrDenied = reducedMotion || !flashAllowed ? 1 : 0;

  const daoMesh = bank.meshes.get("dao");
  const daoMat = bank.mats.get("dao");
  if (daoMesh !== undefined) {
    daoMesh.visible = f.daoArray.active;
    const daoX = f.daoArray.x === SIDE_A_BASE.x ? sideAPos.x : f.daoArray.x === SIDE_B_BASE.x ? sideBPos.x : f.daoArray.x;
    daoMesh.position.set(daoX, f.daoArray.y, -0.45);
    daoMesh.scale.setScalar(f.daoArray.scale);
  }
  setF(daoMat, "uOpacity", koActive ? 0.36 : 0.78);
  setF(daoMat, "uTime", elapsedSeconds);
  setF(daoMat, "uProgress", f.daoArray.progress);
  setF(daoMat, "uReducedMotion", rm);
  setF(daoMat, "uSymmetryN", f.daoArray.symmetryN);
  setF(daoMat, "uInnerMotif", f.daoArray.motif);
  setF(daoMat, "uOuterBandStyle", f.daoArray.outerBand);
  setF(daoMat, "uRingCount", f.daoArray.ringCount);
  setV3(daoMat, "uPrimaryColor", f.daoArray.palette.mid);
  setV3(daoMat, "uAccentColor", f.daoArray.accentRgb);
  setV3(daoMat, "uCoreColor", f.daoArray.palette.core);

  for (const [key, base, aura, ward] of [["A", sideAPos, f.auraA, f.sideAWard], ["B", sideBPos, f.auraB, f.sideBWard]] as const) {
    const aMesh = bank.meshes.get(`aura${key}`);
    const aMat = bank.mats.get(`aura${key}`);
    if (aMesh !== undefined) {
      aMesh.visible = aura.active;
      aMesh.position.set(base.x, base.y, -0.25);
      aMesh.scale.set(3.8 * cardScale, 4.9 * cardScale, 1);
    }
    setF(aMat, "uTime", elapsedSeconds);
    setF(aMat, "uMode", aura.mode);
    setF(aMat, "uProgress", aura.progress);
    setF(aMat, "uReducedMotion", rm);
    setV3(aMat, "uInkColor", aura.palette.ink);
    setV3(aMat, "uMidColor", aura.palette.mid);
    setV3(aMat, "uCoreColor", aura.palette.core);

    const wMesh = bank.meshes.get(`ward${key}`);
    const wMat = bank.mats.get(`ward${key}`);
    if (wMesh !== undefined) {
      wMesh.visible = ward.active;
      // v1 painter's order: Portrait (z=0.25..0.30, order 6..8) < Ward (z=0.32, order 9) < VfxStage (order 11+).
      wMesh.position.set(base.x, base.y, 0.32);
      wMesh.scale.set(3.2 * cardScale, 4.1 * cardScale, 1);
      wMesh.renderOrder = 9;
    }
    const wt = ensureTex(ward.textureUrl);
    if (wt !== null && wMat?.uniforms["uShellTex"] !== undefined) wMat.uniforms["uShellTex"].value = wt;
    const suppressWardShatter = !flashAllowed && ward.shatterProgress > 0;
    setF(wMat, "uOpacity", ward.shatterProgress > 0 ? (flashAllowed ? 0.42 : 0.24) : 0.80);
    setF(wMat, "uUseShellTex", wt !== null ? 1 : 0);
    setF(wMat, "uTime", elapsedSeconds);
    setF(wMat, "uAngleRad", reducedMotion ? 0 : elapsedSeconds * ward.rotationRadPerSec);
    setF(wMat, "uCrackLevel", ward.crackLevel);
    setF(wMat, "uAbsorbPulse", flashAllowed ? ward.absorbPulse : Math.min(ward.absorbPulse, 0.2));
    setF(wMat, "uShatterProgress", ward.shatterProgress);
    setF(wMat, "uRippleProgress", ward.rippleProgress);
    setF(wMat, "uRippleStrength", ward.rippleStrength);
    if (wMat?.uniforms["uFrameSize"] !== undefined) {
      (wMat.uniforms["uFrameSize"].value as THREE.Vector2).copy(cardFramePx);
    }
    if (wMat?.uniforms["uHitUv"] !== undefined) {
      (wMat.uniforms["uHitUv"].value as THREE.Vector2).set(ward.hitUv[0], ward.hitUv[1]);
    }
    setF(wMat, "uColourblindDashed", colorblind ? 1 : 0);
    setF(wMat, "uReducedMotion", reducedMotion || suppressWardShatter ? 1 : 0);
    ensureF(wMat, "uFlashAllowed", flashF);
    setV3(wMat, "uTintColor", ward.tintRgb);
    setV3(wMat, "uCoreColor", ward.coreRgb);
  }

  const fisMesh = bank.meshes.get("fissure");
  const fisMat = bank.mats.get("fissure");
  if (fisMesh !== undefined) { fisMesh.visible = f.fissure.active; fisMesh.position.set(f.fissure.x, f.fissure.y, 1.2); fisMesh.scale.setScalar(f.fissure.scale); }
  setF(fisMat, "uProgress", f.fissure.progress); setF(fisMat, "uReducedMotion", calmOrDenied);
  setF(fisMat, "uOpacity", flashAllowed ? 0.88 : 0.42);
  setV3(fisMat, "uMidColor", f.fissure.palette.mid); setV3(fisMat, "uCoreColor", f.fissure.palette.core);

  const blMesh = bank.meshes.get("blade");
  const blMat = bank.mats.get("blade");
  if (blMesh !== undefined) { blMesh.visible = f.bladeArc.active; blMesh.position.set(f.bladeArc.x, f.bladeArc.y, 1.45); blMesh.rotation.z = f.bladeArc.rotZ; blMesh.scale.setScalar(f.bladeArc.scale); }
  setF(blMat, "uProgress", f.bladeArc.progress); setF(blMat, "uFlipDir", f.bladeArc.flipDir); setF(blMat, "uReducedMotion", calmOrDenied);
  setF(blMat, "uOpacity", flashAllowed ? 0.94 : 0.48);
  setV3(blMat, "uInkColor", f.bladeArc.palette.ink); setV3(blMat, "uMidColor", f.bladeArc.palette.mid); setV3(blMat, "uCoreColor", f.bladeArc.palette.core);

  const rgMesh = bank.meshes.get("inkRing");
  const rgMat = bank.mats.get("inkRing");
  if (rgMesh !== undefined) { rgMesh.visible = f.inkRing.active; rgMesh.position.set(f.inkRing.x, f.inkRing.y, koActive ? -0.06 : 1.5); rgMesh.renderOrder = koActive ? 4 : 13; rgMesh.scale.setScalar(f.inkRing.scale); }
  setF(rgMat, "uOpacity", !flashAllowed ? 0.34 : koActive ? 0.34 : 0.78); setF(rgMat, "uProgress", f.inkRing.progress);
  setF(rgMat, "uRingCount", f.inkRing.count); setF(rgMat, "uReducedMotion", calmOrDenied);
  setV3(rgMat, "uRingColor", f.inkRing.palette.mid); setV3(rgMat, "uCoreColor", f.inkRing.palette.core);

  const rbMesh = bank.meshes.get("inkRibbon");
  const rbMat = bank.mats.get("inkRibbon");
  if (rbMesh !== undefined) { rbMesh.visible = f.inkRibbon.active; rbMesh.position.set(f.inkRibbon.x, f.inkRibbon.y, 1.55); rbMesh.rotation.z = f.inkRibbon.angle; rbMesh.scale.set(f.inkRibbon.scale, 1.15, 1); }
  setF(rbMat, "uHeadT", f.inkRibbon.headT); setF(rbMat, "uTailT", f.inkRibbon.tailT); setF(rbMat, "uReducedMotion", calmOrDenied);
  setF(rbMat, "uOpacity", flashAllowed ? 0.90 : 0.48);
  setV3(rbMat, "uInkColor", f.inkRibbon.palette.ink); setV3(rbMat, "uMidColor", f.inkRibbon.palette.mid); setV3(rbMat, "uCoreColor", f.inkRibbon.palette.core);

  const bmMesh = bank.meshes.get("qiBeam");
  const bmMat = bank.mats.get("qiBeam");
  if (bmMesh !== undefined) { bmMesh.visible = f.qiBeam.active; bmMesh.position.set(f.qiBeam.x, f.qiBeam.y, 1.75); bmMesh.rotation.z = f.qiBeam.angle; bmMesh.scale.set(f.qiBeam.width, f.qiBeam.height, 1); }
  setF(bmMat, "uTime", elapsedSeconds); setF(bmMat, "uProgress", f.qiBeam.progress); setF(bmMat, "uBeamStyle", f.qiBeam.style); setF(bmMat, "uReducedMotion", calmOrDenied);
  ensureF(bmMat, "uFlashAllowed", flashF);
  setF(bmMat, "uOpacity", flashAllowed ? 0.95 : 0.42);
  setV3(bmMat, "uInkColor", f.qiBeam.palette.ink); setV3(bmMat, "uMidColor", f.qiBeam.palette.mid); setV3(bmMat, "uCoreColor", f.qiBeam.palette.core);

  const blmMesh = bank.meshes.get("bloom");
  const blmMat = bank.mats.get("bloom");
  if (blmMesh !== undefined) { blmMesh.visible = f.bloom.active; blmMesh.position.set(f.bloom.x, f.bloom.y, koActive ? -0.04 : 2.02); blmMesh.renderOrder = koActive ? 5 : 21; blmMesh.scale.setScalar(f.bloom.scale); }
  setF(blmMat, "uProgress", f.bloom.progress); setF(blmMat, "uMode", f.bloom.mode); setF(blmMat, "uReducedMotion", calmOrDenied);
  setF(blmMat, "uOpacity", !flashAllowed ? 0.18 : koActive ? 0.24 : f.flashIntensity > 0 ? Math.min(0.92, 0.36 + f.flashIntensity * 0.5) : 0.32);
  setV3(blmMat, "uMidColor", f.bloom.palette.mid); setV3(blmMat, "uCoreColor", f.bloom.palette.core);

  const pbTex = f.propBurn.active ? ensureTex(f.propBurn.url) : null;
  const pbMesh = bank.meshes.get("propBurn");
  const pbMat = bank.mats.get("propBurn");
  if (pbMesh !== undefined) {
    pbMesh.visible = pbTex !== null;
    pbMesh.position.set(f.propBurn.x, f.propBurn.y, 2.12);
    // Preserve native prop aspect ratio (e.g. 2:3 `prop_phubao_channel_seal.webp`; RC507-P2-14).
    const rawPbAsp = aspectOf(f.propBurn.url);
    const pbAsp = Number.isFinite(rawPbAsp) && rawPbAsp > 0 ? rawPbAsp : 1;
    if (pbAsp >= 1) pbMesh.scale.set(f.propBurn.scale, f.propBurn.scale / pbAsp, 1);
    else pbMesh.scale.set(f.propBurn.scale * pbAsp, f.propBurn.scale, 1);
  }
  if (pbTex !== null && pbMat?.uniforms["uTexture"] !== undefined) pbMat.uniforms["uTexture"].value = pbTex;
  const pbSize = sizeOf(f.propBurn.url);
  if (pbSize !== undefined && pbMat?.uniforms["uTexelSize"] !== undefined) {
    (pbMat.uniforms["uTexelSize"].value as THREE.Vector2).set(1 / pbSize[0], 1 / pbSize[1]);
  }
  const isBlackKeyProp = (f.propBurn.url ?? "").includes("prop_phubao_channel_seal");
  if (pbMat !== undefined) {
    const targetBlend = isBlackKeyProp ? THREE.AdditiveBlending : THREE.NormalBlending;
    if (pbMat.blending !== targetBlend) {
      pbMat.blending = targetBlend;
      pbMat.needsUpdate = true;
    }
  }
  setF(pbMat, "uBlackKey", isBlackKeyProp ? 1 : 0);
  setF(pbMat, "uDissolve", f.propBurn.dissolve);
  setV3(pbMat, "uBurnColor", f.propBurn.palette.mid);
}
