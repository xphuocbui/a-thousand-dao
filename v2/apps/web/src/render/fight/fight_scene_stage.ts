/**
 * Stage, ward-mandala, and foreground shader uniform bindings extracted from `fight_scene.ts`
 * so `fight_scene.ts` stays well under the 600 LOC ceiling.
 */

import * as THREE from "three";
import { SUBDUED_WARD_RIPPLE_MAX } from "./fight_constants.js";
import { setF, setV3, type FightMeshBank } from "./fight_mesh_bank.js";
import { PORTRAIT_CARD_W, type Vec2 } from "./fighter_visual.js";
import { resolveArenaBackdropSpec } from "./portrait_resolver.js";
import { isImageInRetryDelay } from "./vfx_recipes_loader.js";
import { SIDE_A_BASE, SIDE_B_BASE, type FightFrameState } from "./vfx_timeline.js";

export interface BackdropDomainInputs {
  readonly bank: FightMeshBank;
  readonly f: FightFrameState;
  readonly seed: string;
  readonly placeContinentId: number | null;
  readonly stageAspect: number;
  readonly elapsedSeconds: number;
  readonly rm: number;
  readonly ensureTex: (url: string | null) => THREE.Texture | null;
  readonly textureAspectMap: ReadonlyMap<string, number>;
}

/** Applies arena backdrop & Tier-3 domain wash uniforms (`fight_scene.ts` extraction). */
export function applyBackdropAndDomain(s: BackdropDomainInputs): void {
  const { bank, f, seed, placeContinentId, stageAspect, elapsedSeconds, rm, ensureTex, textureAspectMap } = s;
  const bdMat = bank.mats.get("backdrop");
  const bdSpec = resolveArenaBackdropSpec(f.isTribulation, seed, placeContinentId);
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
    const aspect = textureAspectMap.get(activeBdUrl);
    if (aspect !== undefined) setF(bdMat, "uTexAspect", aspect);
  }
  const useTexMode = bdTex === null ? 0 : activeBdMode === "arena" ? 2 : 1;
  setF(bdMat, "uUseTexture", useTexMode);
  setF(bdMat, "uRectAspect", stageAspect);
  setF(bdMat, "uExposure", 0.46);
  setF(bdMat, "uDesaturate", 0.26);
  setF(bdMat, "uVignetteStrength", activeBdMode === "arena" ? 0.92 : 0.84);
  setF(bdMat, "uTime", elapsedSeconds);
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
}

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
  readonly suppressWardA?: boolean | undefined;
  readonly suppressWardB?: boolean | undefined;
  readonly suppressAuraA?: boolean | undefined;
  readonly suppressAuraB?: boolean | undefined;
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
    // Offset active cast mandala inward into open stage space clear of opaque portrait frames (RC18-7B-01).
    let daoX = f.daoArray.x;
    let daoY = f.daoArray.y;
    if (f.daoArray.x !== 0) {
      const isSideA = f.daoArray.x === SIDE_A_BASE.x || (f.daoArray.x !== SIDE_B_BASE.x && f.daoArray.x < 0);
      const sidePos = isSideA ? sideAPos : sideBPos;
      const facing = isSideA ? 1 : -1;
      daoX = Math.max(-3.2, Math.min(3.2, sidePos.x + facing * PORTRAIT_CARD_W * 0.78 * cardScale));
      daoY = sidePos.y;
    }
    daoMesh.position.set(daoX, daoY, -0.45);
    daoMesh.scale.setScalar(Math.min(f.daoArray.scale, 3.4 * cardScale));
  }
  setF(daoMat, "uOpacity", koActive ? 0.38 : 0.88);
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
    const suppressAura = key === "A" ? s.suppressAuraA === true : s.suppressAuraB === true;
    const suppressWard = key === "A" ? s.suppressWardA === true : s.suppressWardB === true;
    const aMesh = bank.meshes.get(`aura${key}`);
    const aMat = bank.mats.get(`aura${key}`);
    if (aMesh !== undefined) {
      aMesh.visible = aura.active && !suppressAura;
      aMesh.position.set(base.x, base.y, -0.25);
      aMesh.scale.set(2.85 * cardScale, 4.35 * cardScale, 1);
    }
    setF(aMat, "uOpacity", aura.mode === 4 ? 0.24 : 0.62);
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
      wMesh.visible = ward.active && !suppressWard;
      const facing = key === "A" ? 1 : -1;
      // v1 painter's order: Portrait (z=0.25..0.30, order 6..8) < Ward (z=0.32, order 9) < VfxStage (order 11+).
      // Offset inward toward center stage (±0.64 * PORTRAIT_CARD_W) & size taller than frame (4.55 > 4.12)
      // matching oracle `fight_vfx_layer.gd:16608-16615` and tracking live chest anchor (RC18-7B-01).
      wMesh.position.set(base.x + facing * PORTRAIT_CARD_W * 0.64 * cardScale, base.y, 0.32);
      wMesh.scale.set(3.4 * cardScale, 4.55 * cardScale, 1);
      wMesh.renderOrder = 9;
    }
    const wt = ensureTex(ward.textureUrl);
    if (wt !== null && wMat?.uniforms["uShellTex"] !== undefined) wMat.uniforms["uShellTex"].value = wt;
    const suppressWardShatter = !flashAllowed && ward.shatterProgress > 0;
    setF(wMat, "uOpacity", ward.shatterProgress > 0 ? (flashAllowed ? 0.48 : 0.24) : 0.88);
    setF(wMat, "uUseShellTex", wt !== null ? 1 : 0);
    setF(wMat, "uTime", elapsedSeconds);
    setF(wMat, "uAngleRad", reducedMotion ? 0 : elapsedSeconds * ward.rotationRadPerSec);
    setF(wMat, "uCrackLevel", ward.crackLevel);
    setF(wMat, "uAbsorbPulse", flashAllowed ? ward.absorbPulse : 0);
    setF(wMat, "uShatterProgress", ward.shatterProgress);
    setF(wMat, "uRippleProgress", ward.rippleProgress);
    setF(wMat, "uRippleStrength", flashAllowed ? ward.rippleStrength : reducedMotion ? 0 : Math.min(ward.rippleStrength, SUBDUED_WARD_RIPPLE_MAX));
    if (wMat?.uniforms["uFrameSize"] !== undefined) {
      (wMat.uniforms["uFrameSize"].value as THREE.Vector2).copy(cardFramePx);
    }
    if (wMat?.uniforms["uHitUv"] !== undefined) {
      (wMat.uniforms["uHitUv"].value as THREE.Vector2).set(ward.hitUv[0], ward.hitUv[1]);
    }
    setF(wMat, "uColourblindDashed", colorblind ? 1 : 0);
    setF(wMat, "uReducedMotion", reducedMotion || suppressWardShatter ? 1 : 0);
    setF(wMat, "uCalmMode", rm);
    setF(wMat, "uFlashAllowed", flashF);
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
  setF(blMat, "uOpacity", flashAllowed ? 0.98 : 0.50);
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
  setF(rbMat, "uOpacity", flashAllowed ? 0.94 : 0.48);
  setV3(rbMat, "uInkColor", f.inkRibbon.palette.ink); setV3(rbMat, "uMidColor", f.inkRibbon.palette.mid); setV3(rbMat, "uCoreColor", f.inkRibbon.palette.core);

  const bmMesh = bank.meshes.get("qiBeam");
  const bmMat = bank.mats.get("qiBeam");
  if (bmMesh !== undefined) {
    bmMesh.visible = f.qiBeam.active;
    // Anchor horizontal cast beams cleanly between inner portrait borders so beams never slice across fighter faces (`W21b`).
    const isHorizontalBeam = Math.abs(Math.cos(f.qiBeam.angle)) > 0.5;
    if (f.qiBeam.active && isHorizontalBeam) {
      const innerA = sideAPos.x + PORTRAIT_CARD_W * 0.56 * cardScale;
      const innerB = sideBPos.x - PORTRAIT_CARD_W * 0.56 * cardScale;
      const spanX = Math.max(0.4, innerB - innerA);
      const startX = f.activeSide === "A" ? innerA : innerB;
      const endX = f.activeSide === "A" ? innerB : innerA;
      const startY = f.activeSide === "A" ? sideAPos.y : sideBPos.y;
      const endY = f.activeSide === "A" ? sideBPos.y : sideAPos.y;
      bmMesh.position.set((startX + endX) * 0.5, (startY + endY) * 0.5, 0.52);
      bmMesh.rotation.z = Math.atan2(endY - startY, endX - startX);
      bmMesh.scale.set(Math.hypot(spanX, endY - startY), Math.min(f.qiBeam.height, 1.42 * cardScale), 1);
    } else {
      bmMesh.position.set(f.qiBeam.x, f.qiBeam.y, 1.75);
      bmMesh.rotation.z = f.qiBeam.angle;
      bmMesh.scale.set(f.qiBeam.width, f.qiBeam.height, 1);
    }
  }
  setF(bmMat, "uTime", elapsedSeconds); setF(bmMat, "uProgress", f.qiBeam.progress); setF(bmMat, "uBeamStyle", f.qiBeam.style); setF(bmMat, "uReducedMotion", calmOrDenied);
  setF(bmMat, "uFlashAllowed", flashF);
  setF(bmMat, "uOpacity", flashAllowed ? 0.76 : 0.24);
  setV3(bmMat, "uInkColor", f.qiBeam.palette.ink); setV3(bmMat, "uMidColor", f.qiBeam.palette.mid); setV3(bmMat, "uCoreColor", f.qiBeam.palette.core);

  const blmMesh = bank.meshes.get("bloom");
  const blmMat = bank.mats.get("bloom");
  if (blmMesh !== undefined) { blmMesh.visible = f.bloom.active && flashAllowed; blmMesh.position.set(f.bloom.x, f.bloom.y, koActive ? -0.04 : 2.02); blmMesh.renderOrder = koActive ? 5 : 21; blmMesh.scale.setScalar(f.bloom.scale); }
  setF(blmMat, "uProgress", f.bloom.progress); setF(blmMat, "uMode", f.bloom.mode); setF(blmMat, "uReducedMotion", calmOrDenied);
  setF(blmMat, "uOpacity", !flashAllowed ? 0 : koActive ? 0.26 : f.flashIntensity > 0 ? Math.min(0.95, 0.46 + f.flashIntensity * 0.48) : 0.42);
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
  const pbAdditive = isBlackKeyProp && flashAllowed && !reducedMotion;
  if (pbMat !== undefined) {
    // Blending is pure GL state (`setBlending`); never trigger mid-fight `needsUpdate` shader recompiles (T-155).
    const targetBlend = pbAdditive ? THREE.AdditiveBlending : THREE.NormalBlending;
    if (pbMat.blending !== targetBlend) {
      pbMat.blending = targetBlend;
    }
  }
  setF(pbMat, "uBlackKey", isBlackKeyProp ? 1 : 0);
  setF(pbMat, "uOpacity", isBlackKeyProp && (!flashAllowed || reducedMotion) ? 0.35 : 0.9);
  setF(pbMat, "uDissolve", f.propBurn.dissolve);
  setV3(pbMat, "uBurnColor", f.propBurn.palette.mid);
}
