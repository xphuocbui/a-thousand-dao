/**
 * Pure GPU layer application helpers for `FightScene`:
 * - `uploadOwnedImageTexture` (uploads `ImageBitmap` via `renderer.initTexture` and calls `bitmap.close()`)
 * - `resetBankTextures` (rebinds the blank texel everywhere before a WebGL context-restore reload)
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
import { isStrobeFlipbookUrl } from "./archetypes.js";
import { SUBDUED_INK_IMPACT_MAX_OPACITY, isSubduableInkImpact } from "./vfx_flipbook_eval.js";
import type { Vec2 } from "./fighter_visual.js";
import { resolveElementPalette, resolveStatusAuraColorblindTint, type Rgb } from "./palette.js";
import { classifyBodyStatus, resolveCompanionElement } from "./persistent_layer.js";
import type { FightFrameState } from "./vfx_timeline.js";

export type TextureResolver = (url: string | null) => THREE.Texture | null;

/**
 * How a fight texture is sampled:
 * - `raw`: consumed by the ported Godot `ShaderMaterial`s. Like v1 they work directly on sRGB-encoded
 *   values (art, palette uniforms and output alike), so the GPU must NOT decode the texture to linear.
 * - `srgb`: consumed by `MeshBasicMaterial`, which decodes on sample and re-encodes in
 *   `<colorspace_fragment>`; art and tint must both be tagged sRGB for that round trip to be neutral.
 */
export type FightTextureMode = "raw" | "srgb";

/** Three.js colour-space tag for a fight texture of the given sampling mode. */
export function fightTextureColorSpace(mode: FightTextureMode): THREE.ColorSpace {
  return mode === "raw" ? THREE.NoColorSpace : THREE.SRGBColorSpace;
}

/** Tints a sprite so that on-screen `rgb = art.rgb * tint.rgb` in sRGB space, exactly like v1 `modulate`. */
export function setSpriteTint(mat: THREE.MeshBasicMaterial, tint: Rgb): void {
  mat.color.setRGB(tint[0], tint[1], tint[2], THREE.SRGBColorSpace);
}

/** Palette blend used by v1 tribulation sprites (`primary.lerp(core, weight)`). */
function mixRgb(a: Rgb, b: Rgb, w: number): Rgb {
  return [a[0] + (b[0] - a[0]) * w, a[1] + (b[1] - a[1]) * w, a[2] + (b[2] - a[2]) * w];
}

/** Rebinds the blank texel to every textured slot and hides sprites until their art is uploaded again. */
export function resetBankTextures(bank: FightMeshBank): void {
  for (const mat of [...bank.mats.values(), ...bank.projSpriteMats, bank.particleMat, bank.xianxiaRigMat]) {
    for (const name of ["uTexture", "uShellTex"]) {
      const u = mat.uniforms[name];
      if (u !== undefined) u.value = bank.blankTex;
    }
  }
  for (const mat of [
    ...bank.statusAuraMats.A, ...bank.statusAuraMats.B,
    bank.companionMat, bank.tribVortexMat, bank.tribPillarMat, bank.tribSealMat,
  ]) {
    mat.map = bank.blankTex;
  }
}

/**
 * Creates a `ResourceScope`-owned `THREE.Texture` from a decoded image, converting via
 * `createImageBitmap` and releasing the CPU bitmap immediately after WebGL upload.
 * When `premultiply` is true, pixels are premultiplied during decode (so `NormalBlending`
 * shaders/materials with `premultipliedAlpha: true` avoid straight-alpha dark fringes).
 */
export async function uploadOwnedImageTexture(
  scope: ResourceScope,
  renderer: THREE.WebGLRenderer | null,
  img: HTMLImageElement,
  isStillAlive: () => boolean,
  mode: FightTextureMode,
  premultiply = false,
): Promise<{
  readonly texture: THREE.Texture;
  readonly aspect: number;
  readonly width: number;
  readonly height: number;
  readonly usedBitmapUpload: boolean;
} | null> {
  if (!isStillAlive()) return null;
  const width = img.naturalWidth > 0 ? img.naturalWidth : 1;
  const height = img.naturalHeight > 0 ? img.naturalHeight : 1;
  const aspect = width / height;

  if (typeof createImageBitmap === "function" && renderer !== null) {
    let bitmap: ImageBitmap | null = null;
    try {
      bitmap = await createImageBitmap(img, {
        imageOrientation: "flipY",
        premultiplyAlpha: premultiply ? "premultiply" : "none",
      });
    } catch {
      bitmap = null;
    }
    if (bitmap !== null) {
      if (!isStillAlive()) {
        bitmap.close();
        return null;
      }
      const tex = scope.createTexture();
      tex.flipY = false;
      // ImageBitmap already encodes premultiplied state; keep WebGL unpack flag off to avoid double-multiply.
      tex.premultiplyAlpha = false;
      tex.colorSpace = fightTextureColorSpace(mode);
      tex.image = bitmap;
      tex.needsUpdate = true;
      const ctxLost = renderer.getContext?.()?.isContextLost?.() ?? false;
      let usedBitmapUpload = false;
      if (!ctxLost) {
        try {
          renderer.initTexture(tex);
          bitmap.close();
          tex.image = null;
          usedBitmapUpload = true;
        } catch {
          bitmap.close();
          // Reuse registered `tex` backed by `img` so neither `bitmap` nor a second texture leaks (RC7B-P2-06).
          tex.flipY = true;
          tex.premultiplyAlpha = premultiply;
          tex.image = img;
          tex.needsUpdate = true;
        }
      } else {
        scope.onDispose(() => { bitmap.close(); });
      }
      return { texture: tex, aspect, width, height, usedBitmapUpload };
    }
  }

  if (!isStillAlive()) return null;
  const tex = scope.createTexture();
  tex.image = img;
  tex.premultiplyAlpha = premultiply;
  tex.colorSpace = fightTextureColorSpace(mode);
  tex.needsUpdate = true;
  return { texture: tex, aspect, width, height, usedBitmapUpload: false };
}

/** Activates either `vfx_flipbook_add` (`additive === true`) or `vfx_flipbook` (`additive === false`). */
export function applyFlipbookMeshes(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
  koActive: boolean,
  reducedMotion: boolean = f.poseA.reducedMotion || f.poseB.reducedMotion,
): void {
  const fbTex = f.flipbook.active ? ensureTexture(f.flipbook.url) : null;
  const fbAddMesh = bank.meshes.get("flipbookAdd");
  const fbAddMat = bank.mats.get("flipbookAdd");
  const fbNormMesh = bank.meshes.get("flipbook");
  const fbNormMat = bank.mats.get("flipbook");
  // Defensive photosensitive guard: strobe sheets are suppressed under Calm or flash cap denial (`RC16-7B-P0-01`);
  // only a painted ink impact stays, dimmed below the general-flash threshold (`RC-100`).
  const strobeFlip = isStrobeFlipbookUrl(f.flipbook.url);
  const flashGate = !reducedMotion && f.flashAdmitted !== false;
  const showAdd = flashGate && f.flipbook.active && f.flipbook.additive && fbTex !== null;
  const subdued = !reducedMotion && !flashGate && isSubduableInkImpact(f.flipbook.url, f.flipbook.additive, koActive);
  const showNorm = f.flipbook.active && !f.flipbook.additive && fbTex !== null && (!strobeFlip || flashGate || subdued);
  const normOpacity = subdued ? Math.min(f.flipbook.opacity, SUBDUED_INK_IMPACT_MAX_OPACITY) : f.flipbook.opacity;

  if (fbAddMesh !== undefined) {
    fbAddMesh.visible = showAdd;
    if (showAdd) {
      fbAddMesh.position.set(f.flipbook.x, f.flipbook.y, koActive ? -0.02 : 2.08);
      fbAddMesh.renderOrder = koActive ? 5 : 23;
      fbAddMesh.scale.setScalar(f.flipbook.scale);
      if (fbAddMat?.uniforms["uTexture"] !== undefined) fbAddMat.uniforms["uTexture"].value = fbTex;
      setF(fbAddMat, "uCols", f.flipbook.cols ?? 4);
      setF(fbAddMat, "uRows", f.flipbook.rows ?? 4);
      setF(fbAddMat, "uOpacity", f.flipbook.opacity);
      setF(fbAddMat, "uProgress", f.flipbook.progress);
      setV3(fbAddMat, "uTintColor", [1, 1, 1]);
    }
  }

  if (fbNormMesh !== undefined) {
    fbNormMesh.visible = showNorm;
    if (showNorm) {
      fbNormMesh.position.set(f.flipbook.x, f.flipbook.y, koActive ? -0.02 : 2.06);
      fbNormMesh.renderOrder = koActive ? 5 : 22;
      fbNormMesh.scale.setScalar(f.flipbook.scale);
      if (fbNormMat?.uniforms["uTexture"] !== undefined) fbNormMat.uniforms["uTexture"].value = fbTex;
      setF(fbNormMat, "uCols", f.flipbook.cols ?? 4);
      setF(fbNormMat, "uRows", f.flipbook.rows ?? 4);
      setF(fbNormMat, "uOpacity", reducedMotion ? Math.min(normOpacity, 0.35) : normOpacity);
      setF(fbNormMat, "uProgress", reducedMotion ? 0.48 : f.flipbook.progress);
      setF(fbNormMat, "uBlackKey", 1);
      setV3(fbNormMat, "uTintColor", [1, 1, 1]);
    }
  }
}

/** Updates all pooled projectile energy bolts and their paired textured projectile sprites. */
export function applyBoltSprites(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
  elapsedSeconds: number,
  rm: number,
  aspectOf?: (url: string | null) => number,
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
        // Preserve native 2:1 `proj_*.webp` aspect ratio instead of squashing 24% (RC507-P2-14).
        const rawAsp = aspectOf !== undefined ? aspectOf(cmd.spriteUrl) : 2.0;
        const asp = Number.isFinite(rawAsp) && rawAsp > 0 ? rawAsp : 2.0;
        const h = cmd.scale * 0.80;
        psMesh.scale.set(h * asp, h, 1);
        setF(psMat, "uTime", elapsedSeconds);
        const flashAllowedF = rm < 0.5 && f.flashAdmitted !== false ? 1 : 0;
        setF(psMat, "uReducedMotion", rm);
        setF(psMat, "uFlashAllowed", flashAllowedF);
        setF(psMat, "uAlphaScale", flashAllowedF > 0.5 ? 0.95 : 0.45);
        setF(psMat, "uIntensity", flashAllowedF > 0.5 ? 1.1 : 0.65);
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
  colorblind = false,
  livingSides?: Readonly<{ A?: boolean; B?: boolean }>,
): void {
  // Living bodies paint burn / frost / poison / bound / soul-slip in their own shader; every other status
  // (bleed, regen, empowered) still needs its aura sprite. Filter BEFORE slicing so none is crowded out (`RC-099`).
  const aurasFor = (side: "A" | "B") =>
    f.statuses
      .filter((s) => s.side === side && !(livingSides?.[side] === true && classifyBodyStatus(s) !== null))
      .slice(0, STATUS_AURA_POOL_PER_SIDE);
  const bySide = { A: aurasFor("A"), B: aurasFor("B") };
  for (const side of ["A", "B"] as const) {
    const base = side === "A" ? sideAPos : sideBPos;
    const list = bySide[side];
    const sideKo = side === "A" ? f.poseA.kind === "ko" : f.poseB.kind === "ko";
    for (let i = 0; i < STATUS_AURA_POOL_PER_SIDE; i += 1) {
      const mesh = bank.statusAuraMeshes[side][i];
      const mat = bank.statusAuraMats[side][i];
      const st = list[i];
      if (mesh === undefined || mat === undefined) continue;
      const tex = !sideKo && st !== undefined ? ensureTexture(st.textureUrl) : null;
      mesh.visible = !sideKo && st !== undefined && tex !== null;
      if (!sideKo && st !== undefined && tex !== null) {
        if (mat.map !== tex) {
          mat.map = tex;
          mat.needsUpdate = true;
        }
        const pulse = reducedMotion ? 1 : 1 + 0.05 * Math.sin(elapsedSeconds * 2.4 + i * 1.3);
        mat.opacity = Math.min(0.72, st.intensity * 0.62);
        setSpriteTint(mat, colorblind ? resolveStatusAuraColorblindTint(st.textureUrl || st.key) : [1, 1, 1]);
        mesh.position.set(base.x, base.y + (i - 0.5) * 0.16, 0.36 + i * 0.01);
        // Keep `512x682` portrait status aura frames upright so the empty center oval stays over the face.
        mesh.rotation.z = 0;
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
    const compPal = resolveElementPalette(resolveCompanionElement(comp.companionKey));
    setSpriteTint(bank.companionMat, mixRgb(compPal.mid, compPal.core, 0.55));
    bank.companionMesh.position.set(comp.x, comp.y, 1.68);
    // Shipped `comp_*.webp` sprites are 2:1 (`512x256`); flip side B horizontally matching v1.
    bank.companionMesh.scale.set(3.2 * (comp.side === "B" ? -1 : 1), 1.6, 1);
    bank.companionMesh.rotation.z = comp.side === "A" ? -0.08 : 0.08;
  }
}

/** Renders active xianxia support-rig sprite (`assets/vfx/xianxia/*.webp`) and tribulation sky/pillar/seal sprites. */
export function applyXianxiaAndTribulation(
  bank: FightMeshBank,
  f: FightFrameState,
  ensureTexture: TextureResolver,
  ensureRigTexture: TextureResolver = ensureTexture,
  aspectOf?: (url: string | null) => number,
): void {
  const rig = f.xianxiaRig;
  const rigTex = rig.active ? ensureRigTexture(rig.textureUrl) : null;
  bank.xianxiaRigMesh.visible = rig.active && rigTex !== null;
  if (rig.active && rigTex !== null) {
    if (bank.xianxiaRigMat.uniforms["uTexture"] !== undefined) {
      bank.xianxiaRigMat.uniforms["uTexture"].value = rigTex;
    }
    setF(bank.xianxiaRigMat, "uOpacity", rig.opacity);
    setV3(bank.xianxiaRigMat, "uTint", rig.palette.core);
    bank.xianxiaRigMesh.position.set(rig.x, rig.y, 1.62);
    bank.xianxiaRigMesh.rotation.z = rig.rotZ;
    const rawAspect = aspectOf !== undefined ? aspectOf(rig.textureUrl) : 1;
    const aspect = Number.isFinite(rawAspect) && rawAspect > 0 ? rawAspect : 1;
    const scaleX = aspect >= 1 ? rig.scale : rig.scale * aspect;
    const scaleY = aspect >= 1 ? rig.scale / aspect : rig.scale;
    bank.xianxiaRigMesh.scale.set(scaleX, scaleY, 1);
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
    setSpriteTint(bank.tribVortexMat, mixRgb(trib.primary, trib.core, trib.phase === 2 ? 0.45 : 0.25));
    bank.tribVortexMesh.position.set(trib.vortexX, trib.vortexY, -0.8);
    bank.tribVortexMesh.rotation.z = trib.vortexAngle;
    bank.tribVortexMesh.scale.setScalar(trib.vortexScale);
  }

  const pillarTex = trib.active ? ensureTexture(trib.pillarUrl) : null;
  const reducedMotion = f.poseA.reducedMotion || f.poseB.reducedMotion;
  const pillarOpacity = !reducedMotion && f.flashAdmitted !== false ? trib.pillarOpacity : 0;
  bank.tribPillarMesh.visible = trib.active && pillarTex !== null && pillarOpacity > 0.01;
  bank.tribPillarMat.opacity = pillarOpacity;
  if (bank.tribPillarMesh.visible && pillarTex !== null) {
    if (bank.tribPillarMat.map !== pillarTex) {
      bank.tribPillarMat.map = pillarTex;
      bank.tribPillarMat.needsUpdate = true;
    }
    setSpriteTint(bank.tribPillarMat, mixRgb(trib.primary, trib.core, 0.42));
    bank.tribPillarMesh.position.set(trib.pillarX, trib.pillarY, 1.78);
    bank.tribPillarMesh.scale.set(trib.pillarScaleX, trib.pillarScaleY, 1);
  }

  const sealTex = trib.active ? ensureTexture(trib.sealUrl) : null;
  const sealAllowed = !reducedMotion && f.flashAdmitted !== false;
  const sealOpacity = sealAllowed ? trib.sealOpacity : 0;
  bank.tribSealMesh.visible = trib.active && sealTex !== null && sealOpacity > 0.01;
  bank.tribSealMat.opacity = sealOpacity;
  if (bank.tribSealMesh.visible && sealTex !== null) {
    if (bank.tribSealMat.map !== sealTex) {
      bank.tribSealMat.map = sealTex;
      bank.tribSealMat.needsUpdate = true;
    }
    setSpriteTint(bank.tribSealMat, mixRgb(trib.primary, trib.core, 0.35));
    bank.tribSealMesh.position.set(trib.sealX, trib.sealY, 1.80);
    bank.tribSealMesh.scale.setScalar(trib.sealScale);
  }
}
