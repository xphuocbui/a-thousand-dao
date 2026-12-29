/**
 * D1 Body-Fitting `WardShellFx` supporting up to 3 concentric shells (`[1.00, 1.14, 1.28]`),
 * back (`z = 0.10`, order `4`) + front (`z = 0.34`, order `9`) sandwich, all 10 `style_id`s,
 * ground-up raise (`0.65 s`), 3 hit ripples, `<= 35%` HP Voronoi fracture cracks, CB double-dashed
 * perimeter rim, and instanced ballistic shatter shards (`180`/`110`, `z = 0.42`, order `10`).
 */

import * as THREE from "three";
import type { ResourceScope } from "../../resource_scope.js";
import { SUBDUED_WARD_RIPPLE_MAX, WARD_CRACK_HP_RATIO, wardCrackStrength } from "../fight_constants.js";
import type { Vec2 } from "../fighter_visual.js";
import {
  clamp01,
  createLivingQuadGeometry,
  createSeededRng,
  setUniformNum,
  setUniformVec3,
} from "./living_gpu_helpers.js";
import {
  getLivingElementRamp,
  getSupportedWardLooks,
  getWardProfile,
  lerpRgb,
  type WardLookKey,
} from "./living_palette.js";
import { perspectiveScale } from "./living_stage_helpers.js";
import { LIVING_PREMUL_BLEND, LIVING_QUAD_VERT } from "./shaders/living_fighter_shaders.js";
import {
  LIVING_SHARDS_FRAG,
  LIVING_SHARDS_VERT,
  LIVING_WARD_SHELL_FRAG,
} from "./shaders/living_fx_shaders.js";
import type { FighterSocketProvider } from "./socket_provider.js";
import { matchWardStyleHint, resolveWardStyle } from "./ward_style.js";

export { matchWardStyleHint, resolveWardStyle };

export const MAX_CONCENTRIC_SHELLS = 3;
export const WARD_LOW_HP_THRESHOLD = WARD_CRACK_HP_RATIO;
export const WARD_RAISE_DURATION = 0.65;
export const WARD_SHATTER_LIFETIME = 1.55;
export const WARD_CONCENTRIC_SCALES: readonly number[] = [1.00, 1.14, 1.28];
/** Tallest each shell may stand, as a share of the stage headroom, so nested domes never run off the top. */
const SHELL_HEADROOM_SHARE: readonly number[] = [0.90, 0.94, 0.98];
/** Dome height including the crown ornament, relative to the dome itself. */
const SHELL_CROWN = 1.09;

export interface WardShellConfig {
  readonly look: string;
  readonly hpRatio: number;
  readonly raisedAt?: number;
  readonly struckAt?: number;
  readonly brokenAt?: number;
  readonly impactNorm?: Vec2;
  readonly element?: string;
}

export interface WardShellStateSnapshot {
  readonly active: boolean;
  readonly look: WardLookKey;
  readonly styleId: number;
  readonly hpRatio: number;
  readonly raise: number;
  readonly low: number;
  readonly shatter: number;
  readonly since: number;
  readonly rippleGain: number;
  readonly shellVisible: boolean;
  readonly shardsVisible: boolean;
}

interface ShellSlot {
  readonly index: number;
  readonly shardCount: number;
  active: boolean;
  look: WardLookKey;
  styleId: number;
  hpRatio: number;
  raisedAt: number;
  struckAt: number;
  brokenAt: number;
  impactNorm: Vec2;
  element: string;
  shardsBuilt: boolean;
  lastRaise: number;
  lastLow: number;
  lastShatter: number;
  lastSince: number;
  readonly backMesh: THREE.Mesh;
  readonly frontMesh: THREE.Mesh;
  readonly backMat: THREE.ShaderMaterial;
  readonly frontMat: THREE.ShaderMaterial;
  readonly shardsMesh: THREE.InstancedMesh;
  readonly shardsMat: THREE.ShaderMaterial;
  readonly startVelData: Float32Array;
  readonly randData: Float32Array;
  readonly startVelAttr: THREE.InstancedBufferAttribute;
  readonly randAttr: THREE.InstancedBufferAttribute;
}

function smoothstep01(x: number): number {
  const t = clamp01(x);
  return t * t * (3 - 2 * t);
}

/** Body-fitting concentric ward shell renderer owned by a `ResourceScope`. */
export class WardShellFx {
  readonly group = new THREE.Group();
  private provider: FighterSocketProvider | null = null;
  private colorblind = false;
  private reducedMotion = false;
  private flashAllowed = true;
  private rippleGain = 1;
  private combatT = 0;
  private realT = 0;
  private cameraDist: number | undefined;
  private readonly slots: ShellSlot[] = [];

  static supportedLooks(): readonly WardLookKey[] {
    return getSupportedWardLooks();
  }

  constructor(scope: ResourceScope, provider: FighterSocketProvider | null = null, colorblind = false) {
    this.provider = provider;
    this.colorblind = colorblind;
    const sharedQuad = createLivingQuadGeometry(scope, 1, 1);
    for (let idx = 0; idx < MAX_CONCENTRIC_SHELLS; idx += 1) {
      const slot = this.createSlot(scope, sharedQuad, idx);
      this.slots.push(slot);
    }
    this.syncAll();
  }

  bindProvider(provider: FighterSocketProvider | null): void {
    this.provider = provider;
    this.syncAll();
  }

  setCameraDist(cameraDist: number | undefined): void {
    this.cameraDist = cameraDist;
    this.syncAll();
  }

  /** Assigns up to 3 shells by slot (0 = innermost); a `null` slot stays empty so the others keep their size. */
  setWards(wards: readonly (WardShellConfig | null)[]): void {
    const defImp = this.defaultImpactNorm();
    for (let idx = 0; idx < this.slots.length; idx += 1) {
      const slot = this.slots[idx]!;
      const cfg = wards[idx] ?? null;
      if (cfg !== null) {
        slot.active = true;
        slot.look = resolveWardStyle(cfg.look, cfg.element);
        slot.hpRatio = clamp01(cfg.hpRatio);
        slot.raisedAt = cfg.raisedAt ?? 0;
        slot.struckAt = cfg.struckAt ?? -1;
        slot.brokenAt = cfg.brokenAt ?? -1;
        slot.impactNorm = cfg.impactNorm ?? defImp;
        slot.element = cfg.element ?? "";
        this.applySlotProfile(slot);
        if (slot.brokenAt >= 0) {
          if (!slot.shardsBuilt) this.rebuildSlotShards(slot);
        } else {
          slot.shardsBuilt = false;
        }
      } else {
        slot.active = false;
        slot.shardsBuilt = false;
      }
    }
    this.syncAll();
  }

  setSingleWard(look: string, hpRatio = 1, element = ""): void {
    this.setWards([{ look, hpRatio, raisedAt: 0, struckAt: -1, brokenAt: -1, element }]);
  }

  triggerRaise(atTime: number, shellIndex = 0): void {
    const slot = this.slots[shellIndex];
    if (slot === undefined) return;
    slot.active = true;
    slot.raisedAt = atTime;
    slot.brokenAt = -1;
    slot.shardsBuilt = false;
    this.syncAll();
  }

  triggerHit(atTime: number, impactNorm?: Vec2, shellIndex = 0): void {
    const slot = this.slots[shellIndex];
    if (slot === undefined) return;
    slot.struckAt = atTime;
    slot.impactNorm = impactNorm ?? this.defaultImpactNorm();
    this.syncAll();
  }

  triggerShatter(atTime: number, shellIndex = 0): void {
    const slot = this.slots[shellIndex];
    if (slot === undefined) return;
    slot.brokenAt = atTime;
    slot.hpRatio = 0;
    this.rebuildSlotShards(slot);
    this.syncAll();
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    for (const slot of this.slots) this.applySlotProfile(slot);
    this.syncAll();
  }

  setReducedMotion(flag: boolean): void {
    if (this.reducedMotion === flag) return;
    this.reducedMotion = flag;
    this.syncAll();
  }

  setFlashAllowed(flag: boolean): void {
    if (this.flashAllowed === flag) return;
    this.flashAllowed = flag;
    this.syncAll();
  }

  /** Hit-ripple brightness `0..1`; a flash-denied frame is always held at the subdued ring. */
  setRippleGain(gain: number): void {
    const next = clamp01(gain);
    if (Math.abs(this.rippleGain - next) < 1e-4) return;
    this.rippleGain = next;
    this.syncAll();
  }

  setTime(combatT: number, realT = -1): void {
    this.combatT = combatT;
    this.realT = realT < 0 ? combatT : realT;
    this.syncAll();
  }

  getActiveShellCount(): number {
    let count = 0;
    for (const slot of this.slots) if (slot.active) count += 1;
    return count;
  }

  getShellState(shellIndex: number): WardShellStateSnapshot | null {
    const slot = this.slots[shellIndex];
    if (slot === undefined) return null;
    return {
      active: slot.active,
      look: slot.look,
      styleId: slot.styleId,
      hpRatio: slot.hpRatio,
      raise: slot.lastRaise,
      low: slot.lastLow,
      shatter: slot.lastShatter,
      since: slot.lastSince,
      rippleGain: this.effectiveRippleGain(),
      shellVisible: slot.frontMesh.visible,
      shardsVisible: slot.shardsMesh.visible,
    };
  }

  dispose(): void {
    this.group.clear();
  }

  private createSlot(
    scope: ResourceScope,
    quad: THREE.BufferGeometry,
    idx: number,
  ): ShellSlot {
    const makeShellMat = (sideSign: -1 | 1) =>
      scope.createShaderMaterial({
        ...LIVING_PREMUL_BLEND,
        vertexShader: LIVING_QUAD_VERT,
        fragmentShader: LIVING_WARD_SHELL_FRAG,
        uniforms: {
          uTime: { value: 0 },
          uSide: { value: sideSign },
          uStyleId: { value: 0 },
          uRaise: { value: 0 },
          uSince: { value: -1 },
          uRippleGain: { value: 1 },
          uFace: { value: new THREE.Vector4(0, 0.17, 0.2, 0.1) },
          uStruck: { value: new THREE.Vector2(-0.8, 0.46) },
          uLow: { value: 0 },
          uShatter: { value: 0 },
          uMotionScale: { value: 1 },
          uColourblindPattern: { value: 0 },
          uTint: { value: new THREE.Vector3(0.94, 0.68, 0.26) },
          uAccent: { value: new THREE.Vector3(1.0, 0.91, 0.69) },
          uPx: { value: new THREE.Vector2(160, 340) },
        },
      });

    const backMat = makeShellMat(-1);
    const backMesh = new THREE.Mesh(quad, backMat);
    backMesh.position.z = 0.10 - idx * 0.005;
    backMesh.renderOrder = 4;
    backMesh.visible = false;

    const frontMat = makeShellMat(1);
    const frontMesh = new THREE.Mesh(quad, frontMat);
    frontMesh.position.z = 0.34 + idx * 0.005;
    frontMesh.renderOrder = 9;
    frontMesh.visible = false;

    const shardCount = idx === 0 ? 180 : 110;
    const shardGeom = createLivingQuadGeometry(scope, 1, 1);
    const startVelData = new Float32Array(shardCount * 4);
    const randData = new Float32Array(shardCount * 4);
    const startVelAttr = new THREE.InstancedBufferAttribute(startVelData, 4);
    const randAttr = new THREE.InstancedBufferAttribute(randData, 4);
    shardGeom.setAttribute("aStartVel", startVelAttr);
    shardGeom.setAttribute("aRand", randAttr);

    const shardsMat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_SHARDS_VERT,
      fragmentShader: LIVING_SHARDS_FRAG,
      uniforms: {
        uSinceBreak: { value: -1 },
        uDark: { value: new THREE.Vector3(0.42, 0.20, 0.03) },
        uLight: { value: new THREE.Vector3(1.0, 0.84, 0.46) },
        uGravity: { value: 740 },
        uDrag: { value: 1.6 },
        uMotionScale: { value: 1 },
        uWorldPerPx: { value: 1 / 60 },
      },
    });
    const shardsMesh = scope.own(new THREE.InstancedMesh(shardGeom, shardsMat, shardCount));
    shardsMesh.frustumCulled = false;
    shardsMesh.position.z = 0.42 + idx * 0.005;
    shardsMesh.renderOrder = 10;
    shardsMesh.visible = false;

    this.group.add(backMesh, frontMesh, shardsMesh);

    const slot: ShellSlot = {
      index: idx,
      shardCount,
      active: false,
      look: "brass_bell",
      styleId: 0,
      hpRatio: 1,
      raisedAt: 0,
      struckAt: -1,
      brokenAt: -1,
      impactNorm: this.defaultImpactNorm(),
      element: "",
      shardsBuilt: false,
      lastRaise: 0,
      lastLow: 0,
      lastShatter: 0,
      lastSince: -1,
      backMesh,
      frontMesh,
      backMat,
      frontMat,
      shardsMesh,
      shardsMat,
      startVelData,
      randData,
      startVelAttr,
      randAttr,
    };
    this.applySlotProfile(slot);
    return slot;
  }

  private applySlotProfile(slot: ShellSlot): void {
    const prof = getWardProfile(slot.look, this.colorblind);
    slot.styleId = prof.styleId;
    let tint = prof.tint;
    let accent = prof.accent;
    if (slot.element.length > 0 && (slot.look === "porcelain" || slot.look === "hex_cloud")) {
      const eramp = getLivingElementRamp(slot.element, this.colorblind);
      tint = lerpRgb(tint, eramp.mid, 0.45);
      accent = lerpRgb(accent, eramp.bright, 0.45);
    }
    for (const mat of [slot.backMat, slot.frontMat]) {
      setUniformNum(mat, "uStyleId", slot.styleId);
      setUniformVec3(mat, "uTint", tint);
      setUniformVec3(mat, "uAccent", accent);
      setUniformNum(mat, "uColourblindPattern", this.colorblind ? 1 : 0);
    }
    setUniformVec3(slot.shardsMat, "uDark", prof.shardDark);
    setUniformVec3(slot.shardsMat, "uLight", prof.shardLight);
    setUniformNum(slot.shardsMat, "uGravity", prof.gravity);
  }

  private computeShellMetrics(shellIndex: number): {
    readonly groundWorld: Vec2;
    readonly wpp: number;
    readonly pxW: number;
    readonly pxH: number;
    readonly centerWorldX: number;
    readonly centerWorldY: number;
    readonly rectWorldW: number;
    readonly rectWorldH: number;
    readonly atOffsetPxX: number;
    readonly atOffsetPxY: number;
  } {
    const scaleMult = WARD_CONCENTRIC_SCALES[shellIndex] ?? 1;
    const hPx = this.provider?.tallPx() ?? 290;
    const wpp = this.provider?.worldPerPx() ?? 1 / 60;
    const widthRatio = this.provider?.isChibi() ? 0.64 : 0.54;
    const groundWorld = this.provider?.at("ground") ?? { x: 0, y: 0 };
    const pxW = widthRatio * hPx * scaleMult;
    const footPx = 0.045 * hPx;
    const headroom = this.provider?.headroomPx();
    const maxH = headroom === undefined ? Infinity : (headroom * (SHELL_HEADROOM_SHARE[shellIndex] ?? 1) + footPx) / SHELL_CROWN;
    const pxH = Math.min(1.16 * hPx * scaleMult, maxH);
    // Relative to ground (Godot top-down px: +Y down).
    const atOffsetPxX = -0.02 * hPx;
    const atOffsetPxY = footPx - pxH;
    const rectTopPxY = atOffsetPxY - pxH * 0.14;
    const rectW = pxW * 2.5;
    const rectH = pxH * 1.22;
    const centerPxX = atOffsetPxX;
    const centerPxY = rectTopPxY + rectH * 0.5;
    return {
      groundWorld,
      wpp,
      pxW,
      pxH,
      centerWorldX: groundWorld.x + centerPxX * wpp,
      centerWorldY: groundWorld.y - centerPxY * wpp,
      rectWorldW: rectW * wpp,
      rectWorldH: rectH * wpp,
      atOffsetPxX,
      atOffsetPxY,
    };
  }

  private rebuildSlotShards(slot: ShellSlot): void {
    const m = this.computeShellMetrics(slot.index);
    const away = -(this.provider?.toward() ?? -1);
    const rng = createSeededRng(41 + slot.index * 17);
    for (let i = 0; i < slot.shardCount; i += 1) {
      const y = rng();
      const a = (rng() * 2 - 1) * Math.PI;
      const dome = Math.sqrt(clamp01(1 - Math.pow(clamp01((0.24 - y) / 0.24), 2)));
      const w = 0.72 * dome + 0.07 * y + 0.2 * Math.pow(y, 5);
      const sx = m.atOffsetPxX + Math.sin(a) * w * m.pxW;
      const sy = m.atOffsetPxY + y * m.pxH;
      const vx = Math.sin(a) * (90 + rng() * 390) + away * (rng() * 290);
      const vy = (-400 + rng() * 440) * (1.2 - y);
      const o = i * 4;
      slot.startVelData[o] = sx;
      slot.startVelData[o + 1] = sy;
      slot.startVelData[o + 2] = vx;
      slot.startVelData[o + 3] = vy;
      slot.randData[o] = rng();
      slot.randData[o + 1] = rng();
      slot.randData[o + 2] = rng();
      slot.randData[o + 3] = rng();
    }
    slot.startVelAttr.needsUpdate = true;
    slot.randAttr.needsUpdate = true;
    slot.shardsBuilt = true;
  }

  private syncAll(): void {
    const motionS = this.reducedMotion ? 0 : 1;
    const effRealT = this.reducedMotion ? 0 : this.realT;
    const gain = this.effectiveRippleGain();
    const face = this.faceRadiiPx();
    const dist = this.cameraDist ?? this.provider?.cameraDist();

    for (const slot of this.slots) {
      if (!slot.active) {
        slot.backMesh.visible = false;
        slot.frontMesh.visible = false;
        slot.shardsMesh.visible = false;
        slot.lastRaise = 0;
        slot.lastLow = 0;
        slot.lastShatter = 0;
        slot.lastSince = -1;
        continue;
      }

      const m = this.computeShellMetrics(slot.index);
      const zBack = 0.10 - slot.index * 0.005;
      const zFront = 0.34 + slot.index * 0.005;
      const zShards = 0.42 + slot.index * 0.005;
      const kBack = perspectiveScale(dist, zBack);
      const kFront = perspectiveScale(dist, zFront);
      const kShards = perspectiveScale(dist, zShards);
      slot.backMesh.position.set(m.centerWorldX * kBack, m.centerWorldY * kBack, zBack);
      slot.backMesh.scale.set(m.rectWorldW * kBack, m.rectWorldH * kBack, 1);
      slot.frontMesh.position.set(m.centerWorldX * kFront, m.centerWorldY * kFront, zFront);
      slot.frontMesh.scale.set(m.rectWorldW * kFront, m.rectWorldH * kFront, 1);
      slot.shardsMesh.position.set(m.groundWorld.x * kShards, m.groundWorld.y * kShards, zShards);

      let raiseVal = 1;
      if (this.combatT < slot.raisedAt) raiseVal = 0;
      else if (!this.reducedMotion) raiseVal = smoothstep01((this.combatT - slot.raisedAt) / WARD_RAISE_DURATION);

      const shatterS = slot.brokenAt >= 0 && this.combatT >= slot.brokenAt ? this.combatT - slot.brokenAt : -1;
      let sinceVal = -1;
      if (this.reducedMotion) {
        sinceVal = 9.0;
      } else if (shatterS >= 0) {
        sinceVal = shatterS;
      } else if (slot.struckAt >= 0 && this.combatT >= slot.struckAt) {
        sinceVal = this.combatT - slot.struckAt;
      }

      const lowVal = shatterS >= 0 ? 1 : wardCrackStrength(slot.hpRatio);

      const shellVisible = raiseVal > 0.001 && (shatterS < 0 || shatterS < 0.12);
      slot.backMesh.visible = shellVisible;
      slot.frontMesh.visible = shellVisible;
      for (const mat of [slot.backMat, slot.frontMat]) {
        setUniformNum(mat, "uTime", effRealT);
        setUniformNum(mat, "uRaise", raiseVal);
        setUniformNum(mat, "uSince", sinceVal);
        setUniformNum(mat, "uRippleGain", gain);
        setUniformNum(mat, "uLow", lowVal);
        setUniformNum(mat, "uShatter", Math.max(shatterS, 0));
        setUniformNum(mat, "uMotionScale", motionS);
        setUniformNum(mat, "uColourblindPattern", this.colorblind ? 1 : 0);
        const uPx = mat.uniforms["uPx"];
        if (uPx?.value instanceof THREE.Vector2) uPx.value.set(m.pxW, m.pxH);
        const uFace = mat.uniforms["uFace"];
        if (face !== null && uFace?.value instanceof THREE.Vector4) {
          uFace.value.set(
            (face.x - m.atOffsetPxX) / m.pxW, (face.y - m.atOffsetPxY) / m.pxH, face.r / m.pxW, (face.r * 1.2) / m.pxH,
          );
        }
        const uStruck = mat.uniforms["uStruck"];
        if (uStruck?.value instanceof THREE.Vector2) uStruck.value.set(slot.impactNorm.x, slot.impactNorm.y);
      }

      const showShards = shatterS >= 0 && shatterS < WARD_SHATTER_LIFETIME && slot.shardsBuilt;
      slot.shardsMesh.visible = showShards;
      setUniformNum(slot.shardsMat, "uSinceBreak", showShards ? shatterS : -1);
      setUniformNum(slot.shardsMat, "uMotionScale", motionS);
      setUniformNum(slot.shardsMat, "uWorldPerPx", m.wpp * kShards);

      slot.lastRaise = raiseVal;
      slot.lastLow = lowVal;
      slot.lastShatter = Math.max(shatterS, 0);
      slot.lastSince = sinceVal;
    }
  }

  private effectiveRippleGain(): number {
    if (this.reducedMotion) return 0;
    return this.flashAllowed ? this.rippleGain : Math.min(this.rippleGain, SUBDUED_WARD_RIPPLE_MAX);
  }

  /** Face centre (px from `ground`, +Y down) and radius, tracked from the live `head` socket. */
  private faceRadiiPx(): { readonly x: number; readonly y: number; readonly r: number } | null {
    const prov = this.provider;
    if (prov === null) return null;
    const ground = prov.at("ground");
    const head = prov.at("head");
    const wpp = Math.max(prov.worldPerPx(), 1e-6);
    const share = prov.isChibi() ? 0.17 : prov.isBoss() ? 0.13 : 0.085;
    return { x: (head.x - ground.x) / wpp, y: (ground.y - head.y) / wpp, r: share * prov.tallPx() };
  }

  private defaultImpactNorm(): Vec2 {
    const incomingX = this.provider?.sideIndex() === 1 ? -0.80 : 0.80;
    return { x: incomingX, y: 0.46 };
  }
}
