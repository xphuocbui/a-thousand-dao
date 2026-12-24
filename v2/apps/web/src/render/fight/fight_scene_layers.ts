/**
 * Pure GPU layer application helpers for `FightScene`:
 * - `uploadOwnedImageTexture` (uploads `ImageBitmap` via `renderer.initTexture` and calls `bitmap.close()`)
 * - `applyFlipbookMeshes` (activates `fbNormMesh` when `additive === false`, `fbMesh` when `additive === true`)
 * - `applyParticleBuffer` (binds `p.propUrl` and flips `uHasTexture = 1` + per-instance `aUseTex`)
 * - `applyBoltSprites` (all 4 projectile sprite meshes `bolts[0..3]`)
 * - `applyStatusAurasAndCompanion` (`f.statuses` + `f.companion`)
 * - `applyXianxiaAndTribulation` (`f.xianxiaRig` + `f.tribulation` vortex/pillar/seal)
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  BOLT_POOL_SIZE,
  PARTICLE_POOL_SIZE,
  STATUS_AURA_POOL_PER_SIDE,
  setF,
  setV3,
  type FightMeshBank,
} from "./fight_mesh_bank.js";
import type { Vec2 } from "./fighter_visual.js";
import type { FightFrameState } from "./vfx_timeline.js";

export type TextureResolver = (url: string | null) => THREE.Texture | null;

/**
 * Creates a `ResourceScope`-owned `THREE.Texture` from a decoded image, converting via
 * `createImageBitmap` and releasing the CPU bitmap immediately after WebGL upload.
 */
export async function uploadOwnedImageTexture(
  scope: ResourceScope,
  renderer: THREE.WebGLRenderer | null,
  img: HTMLImageElement,
  isStillAlive: () => boolean,
): Promise<{ readonly texture: THREE.Texture; readonly aspect: number } | null> {
  if (!isStillAlive()) return null;
  const aspect =
    img.naturalWidth > 0 && img.naturalHeight > 0 ? img.naturalWidth / img.naturalHeight : 1;

  if (typeof createImageBitmap === "function" && renderer !== null) {
    try {
      const bitmap = await createImageBitmap(img, { imageOrientation: "flipY" });
      if (!isStillAlive()) {
        bitmap.close();
        return null;
      }
      const tex = scope.createTexture();
      tex.flipY = false;
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.image = bitmap;
      tex.needsUpdate = true;
      renderer.initTexture(tex);
      bitmap.close();
      tex.image = null;
      return { texture: tex, aspect };
    } catch {
      // Fall through cleanly if the runtime rejects `imageOrientation: "flipY"`.
    }
  }

  if (!isStillAlive()) return null;
  const tex = scope.createTexture();
  tex.image = img;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.needsUpdate = true;
  return { texture: tex, aspect };
}

/** Activates either `vfx_flipbook_add` (`additive === true`) or `vfx_flipbook` (`additive === false`). */
export function applyFlipbookMeshes(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
  koActive: boolean,
): void {
  const fbTex = f.flipbook.active ? ensureTexture(f.flipbook.url) : null;
  const fbAddMesh = bank.meshes.get("flipbookAdd");
  const fbAddMat = bank.mats.get("flipbookAdd");
  const fbNormMesh = bank.meshes.get("flipbook");
  const fbNormMat = bank.mats.get("flipbook");
  const showAdd = f.flipbook.active && f.flipbook.additive && fbTex !== null;
  const showNorm = f.flipbook.active && !f.flipbook.additive && fbTex !== null;

  if (fbAddMesh !== undefined) {
    fbAddMesh.visible = showAdd;
    if (showAdd) {
      fbAddMesh.position.set(f.flipbook.x, f.flipbook.y, koActive ? -0.02 : 2.08);
      fbAddMesh.renderOrder = koActive ? 5 : 15;
      fbAddMesh.scale.setScalar(f.flipbook.scale);
      if (fbAddMat?.uniforms["uTexture"] !== undefined) fbAddMat.uniforms["uTexture"].value = fbTex;
      setF(fbAddMat, "uOpacity", koActive ? 0.36 : 0.85);
      setF(fbAddMat, "uProgress", f.flipbook.progress);
      setV3(fbAddMat, "uTintColor", f.flipbook.palette.core);
    }
  }

  if (fbNormMesh !== undefined) {
    fbNormMesh.visible = showNorm;
    if (showNorm) {
      fbNormMesh.position.set(f.flipbook.x, f.flipbook.y, koActive ? -0.02 : 2.06);
      fbNormMesh.renderOrder = koActive ? 5 : 14;
      fbNormMesh.scale.setScalar(f.flipbook.scale);
      if (fbNormMat?.uniforms["uTexture"] !== undefined) fbNormMat.uniforms["uTexture"].value = fbTex;
      setF(fbNormMat, "uOpacity", koActive ? 0.42 : 0.90);
      setF(fbNormMat, "uProgress", f.flipbook.progress);
      setF(fbNormMat, "uBlackKey", 1);
      setV3(fbNormMat, "uTintColor", f.flipbook.palette.core);
    }
  }
}

/** Updates all 4 pooled projectile energy bolts and their paired textured projectile sprites. */
export function applyBoltSprites(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
  elapsedSeconds: number,
  rm: number,
): void {
  for (let i = 0; i < BOLT_POOL_SIZE; i += 1) {
    const cmd = f.bolts[i];
    const bMesh = bank.boltMeshes[i];
    const bMat = bank.boltMats[i];
    const psMesh = bank.projSpriteMeshes[i];
    const psMat = bank.projSpriteMats[i];

    if (cmd !== undefined && bMesh !== undefined && bMat !== undefined) {
      bMesh.visible = cmd.active;
      if (cmd.active) {
        bMesh.position.set(cmd.x, cmd.y, 1.85 + i * 0.01);
        bMesh.rotation.z = cmd.angle;
        bMesh.scale.set(cmd.scale * 1.35, cmd.scale * 0.72, 1);
        setF(bMat, "uTime", elapsedSeconds);
        setF(bMat, "uMode", cmd.mode);
        setF(bMat, "uProgress", cmd.progress);
        setF(bMat, "uReducedMotion", rm);
        setV3(bMat, "uInkColor", cmd.palette.ink);
        setV3(bMat, "uMidColor", cmd.palette.mid);
        setV3(bMat, "uCoreColor", cmd.palette.core);
      }
    }

    if (psMesh !== undefined && psMat !== undefined) {
      const psTex = cmd?.active === true ? ensureTexture(cmd.spriteUrl) : null;
      psMesh.visible = cmd?.active === true && psTex !== null;
      if (cmd !== undefined && psTex !== null) {
        if (psMat.uniforms["uTexture"] !== undefined) psMat.uniforms["uTexture"].value = psTex;
        psMesh.position.set(cmd.x, cmd.y, 1.92 + i * 0.01);
        psMesh.rotation.z = cmd.angle;
        psMesh.scale.set(cmd.scale * 1.3, cmd.scale * 0.85, 1);
        setF(psMat, "uTime", elapsedSeconds);
        setV3(psMat, "uPrimaryColor", cmd.palette.mid);
        setV3(psMat, "uCoreColor", cmd.palette.core);
        setV3(psMat, "uAccentColor", cmd.palette.ink);
      }
    }
  }
}

/** Uploads instanced particles and flips `uHasTexture = 1` when any active particle carries a loaded `propUrl`. */
export function applyParticleBuffer(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
  dummy: THREE.Object3D,
  elapsedSeconds: number,
): void {
  let activePropUrl: string | null = null;
  for (const p of f.particles) {
    if (p.propUrl !== null && p.propUrl.length > 0) {
      activePropUrl = p.propUrl;
      break;
    }
  }
  const propTex = activePropUrl !== null ? ensureTexture(activePropUrl) : null;
  if (bank.particleMat.uniforms["uTexture"] !== undefined) {
    bank.particleMat.uniforms["uTexture"].value = propTex ?? bank.blankTex;
  }
  setF(bank.particleMat, "uHasTexture", propTex !== null ? 1 : 0);
  setF(bank.particleMat, "uTime", elapsedSeconds);

  const count = Math.min(PARTICLE_POOL_SIZE, f.particles.length);
  bank.particleMesh.count = count;
  for (let i = 0; i < count; i += 1) {
    const p = f.particles[i];
    if (p === undefined) continue;
    dummy.position.set(p.x, p.y, p.z);
    dummy.rotation.set(0, 0, p.rotZ);
    dummy.scale.setScalar(p.scale);
    dummy.updateMatrix();
    bank.particleMesh.setMatrixAt(i, dummy.matrix);
    bank.particleColors[i * 4] = p.r;
    bank.particleColors[i * 4 + 1] = p.g;
    bank.particleColors[i * 4 + 2] = p.b;
    bank.particleColors[i * 4 + 3] = p.a;
    bank.particlePhases[i] = p.phase;
    bank.particleUseTex[i] = propTex !== null && p.propUrl === activePropUrl ? 1 : 0;
  }
  bank.particleMesh.instanceMatrix.needsUpdate = true;
  bank.colorAttr.needsUpdate = true;
  bank.phaseAttr.needsUpdate = true;
  bank.useTexAttr.needsUpdate = true;
}

/** Renders lingering fighter status auras (`assets/vfx/status_auras/aura_*.webp`) and companion strikes. */
export function applyStatusAurasAndCompanion(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
  sideAPos: Vec2,
  sideBPos: Vec2,
  cardScale: number,
  elapsedSeconds: number,
  reducedMotion: boolean,
): void {
  const bySide = {
    A: f.statuses.filter((s) => s.side === "A").slice(0, STATUS_AURA_POOL_PER_SIDE),
    B: f.statuses.filter((s) => s.side === "B").slice(0, STATUS_AURA_POOL_PER_SIDE),
  };
  for (const side of ["A", "B"] as const) {
    const base = side === "A" ? sideAPos : sideBPos;
    const list = bySide[side];
    for (let i = 0; i < STATUS_AURA_POOL_PER_SIDE; i += 1) {
      const mesh = bank.statusAuraMeshes[side][i];
      const mat = bank.statusAuraMats[side][i];
      const st = list[i];
      if (mesh === undefined || mat === undefined) continue;
      const tex = st !== undefined ? ensureTexture(st.textureUrl) : null;
      mesh.visible = st !== undefined && tex !== null;
      if (st !== undefined && tex !== null) {
        if (mat.map !== tex) {
          mat.map = tex;
          mat.needsUpdate = true;
        }
        const pulse = reducedMotion ? 1 : 1 + 0.05 * Math.sin(elapsedSeconds * 2.4 + i * 1.3);
        mat.opacity = Math.min(0.72, st.intensity * 0.62);
        mesh.position.set(base.x, base.y + (i - 0.5) * 0.16, 0.36 + i * 0.01);
        mesh.rotation.z = reducedMotion ? 0 : (side === "A" ? 1 : -1) * elapsedSeconds * (0.22 + i * 0.08);
        mesh.scale.set(2.9 * cardScale * pulse, 3.6 * cardScale * pulse, 1);
      }
    }
  }

  const comp = f.companion;
  const compTex = comp !== null ? ensureTexture(comp.textureUrl) : null;
  bank.companionMesh.visible = comp !== null && compTex !== null;
  if (comp !== null && compTex !== null) {
    if (bank.companionMat.map !== compTex) {
      bank.companionMat.map = compTex;
      bank.companionMat.needsUpdate = true;
    }
    bank.companionMat.opacity = Math.sin(Math.min(1, Math.max(0, comp.progress)) * Math.PI) * 0.92;
    bank.companionMesh.position.set(comp.x, comp.y, 1.68);
    bank.companionMesh.scale.setScalar(2.25);
    bank.companionMesh.rotation.z = comp.side === "A" ? -0.08 : 0.08;
  }
}

/** Renders active xianxia support-rig sprite (`assets/vfx/xianxia/*.webp`) and tribulation sky/pillar/seal sprites. */
export function applyXianxiaAndTribulation(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
): void {
  const rig = f.xianxiaRig;
  const rigTex = rig.active ? ensureTexture(rig.textureUrl) : null;
  bank.xianxiaRigMesh.visible = rig.active && rigTex !== null;
  if (rig.active && rigTex !== null) {
    if (bank.xianxiaRigMat.map !== rigTex) {
      bank.xianxiaRigMat.map = rigTex;
      bank.xianxiaRigMat.needsUpdate = true;
    }
    bank.xianxiaRigMat.opacity = rig.opacity;
    bank.xianxiaRigMat.color.setRGB(rig.palette.core[0], rig.palette.core[1], rig.palette.core[2]);
    bank.xianxiaRigMesh.position.set(rig.x, rig.y, 1.62);
    bank.xianxiaRigMesh.rotation.z = rig.rotZ;
    bank.xianxiaRigMesh.scale.setScalar(rig.scale);
  }

  const trib = f.tribulation;
  const vortexTex = trib.active ? ensureTexture(trib.vortexUrl) : null;
  bank.tribVortexMesh.visible = trib.active && vortexTex !== null;
  if (trib.active && vortexTex !== null) {
    if (bank.tribVortexMat.map !== vortexTex) {
      bank.tribVortexMat.map = vortexTex;
      bank.tribVortexMat.needsUpdate = true;
    }
    bank.tribVortexMat.opacity = trib.vortexOpacity;
    bank.tribVortexMat.color.setRGB(trib.primary[0], trib.primary[1], trib.primary[2]);
    bank.tribVortexMesh.position.set(trib.vortexX, trib.vortexY, -0.8);
    bank.tribVortexMesh.rotation.z = trib.vortexAngle;
    bank.tribVortexMesh.scale.setScalar(trib.vortexScale);
  }

  const pillarTex = trib.active ? ensureTexture(trib.pillarUrl) : null;
  bank.tribPillarMesh.visible = trib.active && pillarTex !== null && trib.pillarOpacity > 0.01;
  if (bank.tribPillarMesh.visible && pillarTex !== null) {
    if (bank.tribPillarMat.map !== pillarTex) {
      bank.tribPillarMat.map = pillarTex;
      bank.tribPillarMat.needsUpdate = true;
    }
    bank.tribPillarMat.opacity = trib.pillarOpacity;
    bank.tribPillarMat.color.setRGB(trib.core[0], trib.core[1], trib.core[2]);
    bank.tribPillarMesh.position.set(trib.pillarX, trib.pillarY, 1.78);
    bank.tribPillarMesh.scale.set(trib.pillarScaleX, trib.pillarScaleY, 1);
  }

  const sealTex = trib.active ? ensureTexture(trib.sealUrl) : null;
  bank.tribSealMesh.visible = trib.active && sealTex !== null && trib.sealOpacity > 0.01;
  if (bank.tribSealMesh.visible && sealTex !== null) {
    if (bank.tribSealMat.map !== sealTex) {
      bank.tribSealMat.map = sealTex;
      bank.tribSealMat.needsUpdate = true;
    }
    bank.tribSealMat.opacity = trib.sealOpacity;
    bank.tribSealMat.color.setRGB(trib.primary[0], trib.primary[1], trib.primary[2]);
    bank.tribSealMesh.position.set(trib.sealX, trib.sealY, 1.80);
    bank.tribSealMesh.scale.setScalar(trib.sealScale);
  }
}
