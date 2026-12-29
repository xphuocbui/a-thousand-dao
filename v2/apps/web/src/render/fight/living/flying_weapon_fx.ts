/**
 * D1 `FlyingWeaponFx` (*ngự kiếm*) 6-phase deterministic flight controller (`z = 1.35`, order `11`).
 *
 * Phases: `idle` -> `poise` (0.14s) -> `outbound` (0.42s) -> `impact` (0.10s) -> `returning` (0.52s) -> `done`.
 * Automatically detaches `open_tex` on attacker when airborne and re-attaches on `idle`/`done`,
 * renders a cubic Bezier arc with a 16-segment glowing ribbon trail, applies Side-B upright Y-flip,
 * and, when the attacker has no empty-handed picture, sends out a translucent additive qi projection
 * (`uProceduralBlade = 1.0`): the painted weapon stays in hand, so an opaque copy would show two swords.
 */

import * as THREE from "three";
import type { ResourceScope } from "../../resource_scope.js";
import type { Vec2 } from "../fighter_visual.js";
import {
  clamp01,
  createLivingQuadGeometry,
  createSolidDataTex,
  setUniformNum,
  setUniformVec3,
} from "./living_gpu_helpers.js";
import {
  getLivingElementRamp,
  normalizeLivingElement,
  type CanonicalElement,
} from "./living_palette.js";
import { perspectiveScale } from "./living_stage_helpers.js";
import { LIVING_PREMUL_BLEND, LIVING_QUAD_VERT } from "./shaders/living_fighter_shaders.js";
import { LIVING_PIECE_FRAG } from "./shaders/living_fx_shaders.js";
import type { FighterSocketProvider } from "./socket_provider.js";

export type FlyingWeaponPhase = "idle" | "poise" | "outbound" | "impact" | "returning" | "done";

export interface FlyingWeaponConfig {
  readonly element?: string;
  readonly colorblind?: boolean;
  readonly reducedMotion?: boolean;
  readonly playbackSpeed?: number;
  readonly flashAllowed?: boolean;
  readonly poiseDuration?: number;
  readonly flyDuration?: number;
  readonly lingerDuration?: number;
  readonly returnDuration?: number;
  readonly arcHeightPx?: number;
  readonly underArc?: boolean;
  readonly targetOverride?: Vec2 | null;
  readonly cameraDist?: number;
}

const MAX_TRAIL_POINTS = 17;
const TAU = Math.PI * 2;

const TRAIL_VERT = /* glsl */ `
in float aAlpha;
in vec2 aUv;
out float vAlpha;
out vec2 vUv;
void main() {
  vAlpha = aAlpha;
  vUv = aUv;
  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
}
`;

const TRAIL_FRAG = /* glsl */ `
precision highp float;
in float vAlpha;
in vec2 vUv;
out vec4 fragColor;
uniform vec3 uColor;
void main() {
  float edge = 1.0 - smoothstep(0.15, 1.0, abs(vUv.y));
  float core = 1.0 - smoothstep(0.0, 0.42, abs(vUv.y));
  float tail = smoothstep(0.0, 0.35, vUv.x);
  float tip = 1.0 - smoothstep(0.86, 1.0, vUv.x);
  float intensity = edge * tail * tip * vAlpha;
  vec3 col = mix(uColor, vec3(1.0, 0.98, 0.92), core * 0.55);
  fragColor = vec4(col * intensity * 0.72, 0.0);
}
`;

function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = clamp01((x - edge0) / Math.max(edge1 - edge0, 1e-6));
  return t * t * (3 - 2 * t);
}

function wrapAngle(a: number): number {
  let r = (a + Math.PI) % TAU;
  if (r < 0) r += TAU;
  return r - Math.PI;
}

function lerpAngle(a: number, b: number, t: number): number {
  return a + wrapAngle(b - a) * t;
}

function cubicBezier(p0: Vec2, p1: Vec2, p2: Vec2, p3: Vec2, u: number): Vec2 {
  const inv = 1 - u;
  const i2 = inv * inv;
  const u2 = u * u;
  return {
    x: i2 * inv * p0.x + 3 * i2 * u * p1.x + 3 * inv * u2 * p2.x + u2 * u * p3.x,
    y: i2 * inv * p0.y + 3 * i2 * u * p1.y + 3 * inv * u2 * p2.y + u2 * u * p3.y,
  };
}

/** Deterministic *ngự kiếm* flying weapon + 16-segment trail ribbon owned by `ResourceScope`. */
export class FlyingWeaponFx {
  readonly group = new THREE.Group();
  private attacker: FighterSocketProvider | null = null;
  private defender: FighterSocketProvider | null = null;
  private element: CanonicalElement = "hoa";
  private colorblind = false;
  private reducedMotion = false;
  private playbackSpeed = 1;
  private flashAllowed = true;
  private lastFlash = 0;
  private cameraDist: number | undefined;

  private poiseDur = 0.14;
  private flyDur = 0.42;
  private lingerDur = 0.10;
  private returnDur = 0.52;
  private arcHeightPx = 85;
  private underArc = false;
  private customTarget: Vec2 | null = null;

  private procedural = true;
  private texPxW = 118;
  private texPxH = 26;
  private hiltPx: Vec2 = { x: 18, y: 13 };
  private tipPx: Vec2 = { x: 112, y: 13 };

  private localT = -10;
  private phase: FlyingWeaponPhase = "idle";
  private tipPos: Vec2 = { x: 0, y: 0 };
  private airborne = false;
  private flippedY = false;
  private trailPts: Vec2[] = [];

  private readonly blankTex: THREE.DataTexture;
  private readonly pieceMesh: THREE.Mesh;
  private readonly pieceMat: THREE.ShaderMaterial;
  private readonly trailMesh: THREE.Mesh;
  private readonly trailMat: THREE.ShaderMaterial;
  private readonly trailPositions: Float32Array;
  private readonly trailAlphas: Float32Array;
  private readonly trailUvs: Float32Array;
  private readonly trailPosAttr: THREE.BufferAttribute;
  private readonly trailAlphaAttr: THREE.BufferAttribute;
  private readonly trailUvAttr: THREE.BufferAttribute;

  constructor(scope: ResourceScope) {
    this.blankTex = createSolidDataTex(scope, 255, 255, 255, 255);
    const quad = createLivingQuadGeometry(scope, 1, 1);
    this.pieceMat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_QUAD_VERT,
      fragmentShader: LIVING_PIECE_FRAG,
      uniforms: {
        uTexture: { value: this.blankTex },
        uTexelSize: { value: new THREE.Vector2(1 / 118, 1 / 26) },
        uTime: { value: 0 },
        uPower: { value: 0.35 },
        uTint: { value: new THREE.Vector3(0.87, 0.34, 0.18) },
        uBright: { value: new THREE.Vector3(1.0, 0.88, 0.55) },
        uFlash: { value: 0 },
        uProceduralBlade: { value: 1 },
      },
    });
    this.pieceMesh = new THREE.Mesh(quad, this.pieceMat);
    this.pieceMesh.position.z = 1.35;
    this.pieceMesh.renderOrder = 11;
    this.pieceMesh.visible = false;

    const maxVerts = MAX_TRAIL_POINTS * 2;
    this.trailPositions = new Float32Array(maxVerts * 3);
    this.trailAlphas = new Float32Array(maxVerts);
    this.trailUvs = new Float32Array(maxVerts * 2);
    const indices: number[] = [];
    for (let i = 0; i < MAX_TRAIL_POINTS - 1; i += 1) {
      const a = i * 2;
      indices.push(a, a + 1, a + 2, a + 1, a + 3, a + 2);
    }
    const trailGeom = scope.createBufferGeometry();
    this.trailPosAttr = new THREE.BufferAttribute(this.trailPositions, 3);
    this.trailAlphaAttr = new THREE.BufferAttribute(this.trailAlphas, 1);
    this.trailUvAttr = new THREE.BufferAttribute(this.trailUvs, 2);
    trailGeom.setAttribute("position", this.trailPosAttr);
    trailGeom.setAttribute("aAlpha", this.trailAlphaAttr);
    trailGeom.setAttribute("aUv", this.trailUvAttr);
    trailGeom.setIndex(new THREE.BufferAttribute(new Uint16Array(indices), 1));
    trailGeom.setDrawRange(0, 0);

    this.trailMat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: TRAIL_VERT,
      fragmentShader: TRAIL_FRAG,
      side: THREE.DoubleSide,
      uniforms: { uColor: { value: new THREE.Vector3(1.0, 0.88, 0.55) } },
    });
    this.trailMesh = new THREE.Mesh(trailGeom, this.trailMat);
    this.trailMesh.position.z = 1.33;
    this.trailMesh.renderOrder = 11;
    this.trailMesh.visible = false;

    this.group.add(this.trailMesh, this.pieceMesh);
  }

  setup(
    attacker: FighterSocketProvider,
    defender: FighterSocketProvider,
    cfg: FlyingWeaponConfig = {},
  ): void {
    this.setAirborne(false);
    this.attacker = attacker;
    this.defender = defender;
    this.element = normalizeLivingElement(cfg.element ?? "hoa");
    this.colorblind = cfg.colorblind ?? false;
    this.reducedMotion = cfg.reducedMotion ?? false;
    this.playbackSpeed = Number.isFinite(cfg.playbackSpeed) && (cfg.playbackSpeed ?? 1) > 1 ? (cfg.playbackSpeed ?? 1) : 1;
    this.flashAllowed = cfg.flashAllowed ?? true;
    this.poiseDur = Math.max(cfg.poiseDuration ?? 0.14, 0);
    this.flyDur = Math.max(cfg.flyDuration ?? 0.42, 0.08);
    this.lingerDur = Math.max(cfg.lingerDuration ?? 0.10, 0.02);
    this.returnDur = Math.max(cfg.returnDuration ?? 0.52, 0.10);
    this.arcHeightPx = cfg.arcHeightPx ?? 85;
    this.underArc = cfg.underArc ?? false;
    this.customTarget = cfg.targetOverride ?? null;
    if (cfg.cameraDist !== undefined) this.cameraDist = cfg.cameraDist;

    this.refreshWeaponTexture();
    this.applyElementUniforms();
    this.setTime(-10);
  }

  configureFlight(
    flyDuration = 0.42,
    returnDuration = 0.52,
    poiseDuration = 0.14,
    arcHeightPx = 85,
    underArc = false,
  ): void {
    this.flyDur = Math.max(flyDuration, 0.08);
    this.returnDur = Math.max(returnDuration, 0.10);
    this.poiseDur = Math.max(poiseDuration, 0);
    this.arcHeightPx = arcHeightPx;
    this.underArc = underArc;
  }

  refreshWeaponTexture(): void {
    // Only a fighter whose `open_tex` hides the held weapon may throw the real one (`RC24-091`).
    const tex = this.attacker?.hasOpenHandTexture() === true ? this.attacker.weaponTexture() : null;
    const meta = this.attacker?.weaponMeta() ?? null;
    this.procedural = tex === null;
    const uTex = this.pieceMat.uniforms["uTexture"];
    const uTexel = this.pieceMat.uniforms["uTexelSize"];
    if (this.procedural || tex === null) {
      this.texPxW = 118;
      this.texPxH = 26;
      this.hiltPx = { x: 18, y: 13 };
      this.tipPx = { x: 112, y: 13 };
      if (uTex !== undefined) uTex.value = this.blankTex;
      if (uTexel?.value instanceof THREE.Vector2) uTexel.value.set(1 / 118, 1 / 26);
      setUniformNum(this.pieceMat, "uProceduralBlade", 1);
    } else {
      const img = tex.image as { naturalWidth?: number; naturalHeight?: number; width?: number; height?: number } | null;
      this.texPxW = Math.max(img?.naturalWidth ?? img?.width ?? 160, 1);
      this.texPxH = Math.max(img?.naturalHeight ?? img?.height ?? 160, 1);
      if (meta !== null) {
        this.hiltPx = { x: meta.hilt[0] - meta.x, y: meta.hilt[1] - meta.y };
        this.tipPx = { x: meta.tip[0] - meta.x, y: meta.tip[1] - meta.y };
      } else {
        this.hiltPx = { x: this.texPxW * 0.18, y: this.texPxH * 0.5 };
        this.tipPx = { x: this.texPxW * 0.92, y: this.texPxH * 0.5 };
      }
      if (uTex !== undefined) uTex.value = tex;
      if (uTexel?.value instanceof THREE.Vector2) uTexel.value.set(1 / this.texPxW, 1 / this.texPxH);
      setUniformNum(this.pieceMat, "uProceduralBlade", 0);
    }
  }

  setElement(element: string, colorblind = this.colorblind): void {
    const next = normalizeLivingElement(element);
    if (this.element === next && this.colorblind === colorblind) return;
    this.element = next;
    this.colorblind = colorblind;
    this.applyElementUniforms();
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.applyElementUniforms();
  }

  getElement(): CanonicalElement { return this.element; }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    this.setTime(this.localT);
  }

  setPlaybackSpeed(speed: number): void {
    const next = Number.isFinite(speed) && speed > 1 ? speed : 1;
    if (Math.abs(this.playbackSpeed - next) < 1e-4) return;
    this.playbackSpeed = next;
    this.setTime(this.localT);
  }

  setFlashAllowed(allowed: boolean): void {
    if (this.flashAllowed === allowed) return;
    this.flashAllowed = allowed;
    this.setTime(this.localT);
  }

  setCameraDist(cameraDist: number | undefined): void {
    this.cameraDist = cameraDist;
    if (this.attacker !== null && this.defender !== null && this.airborne) this.setTime(this.localT);
  }

  getEffectiveFlash(): number { return this.lastFlash; }

  /** Scrubs flight deterministically to local flight time `t` (`0` = launch, `< 0` = poise). */
  setTime(t: number): void {
    this.localT = t;
    this.trailPts = [];
    if (this.attacker === null || this.defender === null) {
      this.setAirborne(false);
      this.phase = "idle";
      this.pieceMesh.visible = false;
      this.trailMesh.visible = false;
      return;
    }

    const wpp = this.attacker.worldPerPx();
    const tallW = this.attacker.tallWorld();
    const effScale = this.attacker.effectScale();
    const dirSign = this.attacker.toward();

    let basePt = this.attacker.at("weapon_base");
    let tipPt = this.attacker.at("weapon_tip");
    if (Math.hypot(tipPt.x - basePt.x, tipPt.y - basePt.y) < 4 * wpp) {
      basePt = this.attacker.at("hand");
      tipPt = { x: basePt.x + dirSign * 44 * wpp, y: basePt.y + 18 * wpp };
    }
    const targetPt = this.customTarget ?? this.defender.at("chest");
    const handPt = this.attacker.at("hand");
    // Spec §4.6: poise = hand + (toward * 0.42, +0.26) * tall (Three.js +Y up).
    const poisePt: Vec2 = { x: handPt.x + dirSign * 0.42 * tallW, y: handPt.y + 0.26 * tallW };
    const pdx = targetPt.x - poisePt.x;
    const pdy = targetPt.y - poisePt.y;
    const pLen = Math.hypot(pdx, pdy);
    const poiseDir: Vec2 = pLen > 1e-4 ? { x: pdx / pLen, y: pdy / pLen } : { x: dirSign, y: 0 };

    const totalDur = this.getTotalDuration();
    if (t < -this.poiseDur) {
      this.phase = "idle";
      this.setAirborne(false);
      this.pieceMesh.visible = false;
      this.trailMesh.visible = false;
      this.tipPos = tipPt;
      return;
    }
    if (t >= totalDur) {
      this.phase = "done";
      this.setAirborne(false);
      this.pieceMesh.visible = false;
      this.trailMesh.visible = false;
      this.tipPos = tipPt;
      return;
    }

    this.setAirborne(true);
    this.pieceMesh.visible = true;

    const arcWorld = this.arcHeightPx * effScale * wpp * (this.reducedMotion ? 0.25 : 1);
    const arcY = this.underArc ? -arcWorld : arcWorld;
    const gapX = targetPt.x - poisePt.x;
    const c1: Vec2 = { x: poisePt.x + gapX * 0.30, y: lerp(poisePt.y, targetPt.y, 0.25) + arcY };
    const c2: Vec2 = { x: poisePt.x + gapX * 0.74, y: lerp(poisePt.y, targetPt.y, 0.78) + arcY * (this.underArc ? 0.75 : 0.55) };
    const baseScale = this.procedural ? effScale * wpp : this.attacker.pictureScaleWorld() * 1.15;
    const restAng = Math.atan2(tipPt.y - basePt.y, tipPt.x - basePt.x);

    if (t < 0) {
      this.phase = "poise";
      const u = clamp01((t + this.poiseDur) / Math.max(this.poiseDur, 1e-4));
      const su = u * u * (3 - 2 * u);
      const mid: Vec2 = { x: tipPt.x, y: tipPt.y + 0.10 * tallW };
      const a: Vec2 = { x: lerp(tipPt.x, mid.x, su), y: lerp(tipPt.y, mid.y, su) };
      const b: Vec2 = { x: lerp(mid.x, poisePt.x, su), y: lerp(mid.y, poisePt.y, su) };
      const pos: Vec2 = { x: lerp(a.x, b.x, su), y: lerp(a.y, b.y, su) };
      const ang = lerpAngle(restAng, Math.atan2(poiseDir.y, poiseDir.x), su);
      this.placePiece(pos, ang, baseScale * lerp(0.92, 1.08, su), 0.35 + 0.55 * su, 0);
      this.tipPos = pos;
    } else if (t < this.flyDur) {
      this.phase = "outbound";
      const x = clamp01(t / this.flyDur);
      const u = this.reducedMotion ? x : 0.28 * x + 0.72 * x * x * (1.6 - 0.6 * x);
      const pos = cubicBezier(poisePt, c1, c2, targetPt, u);
      const ahead = cubicBezier(poisePt, c1, c2, targetPt, Math.min(u + 0.02, 1));
      const vLen = Math.hypot(ahead.x - pos.x, ahead.y - pos.y);
      const ang = vLen > 1e-4 ? Math.atan2(ahead.y - pos.y, ahead.x - pos.x) : Math.atan2(poiseDir.y, poiseDir.x);
      const flash = 0.45 * Math.exp(-Math.abs(t - this.flyDur) * 24);
      this.placePiece(pos, ang, baseScale * 1.15, 1.10, flash);
      this.tipPos = pos;
      this.sampleTrail(poisePt, c1, c2, targetPt, Math.max(0, u - 0.34), u, 16);
    } else if (t < this.flyDur + this.lingerDur) {
      this.phase = "impact";
      const uImp = clamp01((t - this.flyDur) / this.lingerDur);
      const odLen = Math.hypot(targetPt.x - c2.x, targetPt.y - c2.y);
      const outDir: Vec2 = odLen > 1e-4 ? { x: (targetPt.x - c2.x) / odLen, y: (targetPt.y - c2.y) / odLen } : poiseDir;
      const pos: Vec2 = {
        x: targetPt.x + outDir.x * 26 * effScale * wpp * uImp,
        y: targetPt.y + outDir.y * 26 * effScale * wpp * uImp,
      };
      const flash = 0.45 * Math.exp(-uImp * 6);
      this.placePiece(pos, Math.atan2(outDir.y, outDir.x), baseScale * 1.15, 1.05, flash);
      this.tipPos = pos;
      this.sampleTrail(poisePt, c1, c2, targetPt, lerp(0.66, 0.95, uImp), 1, 10);
    } else {
      this.phase = "returning";
      const uRaw = clamp01((t - this.flyDur - this.lingerDur) / this.returnDur);
      const u = uRaw * uRaw * (3 - 2 * uRaw);
      const odLen = Math.hypot(targetPt.x - c2.x, targetPt.y - c2.y);
      const outDir: Vec2 = odLen > 1e-4 ? { x: (targetPt.x - c2.x) / odLen, y: (targetPt.y - c2.y) / odLen } : poiseDir;
      const startRet: Vec2 = {
        x: targetPt.x + outDir.x * 26 * effScale * wpp,
        y: targetPt.y + outDir.y * 26 * effScale * wpp,
      };
      const retC1: Vec2 = { x: startRet.x - dirSign * 80 * effScale * wpp, y: startRet.y + 95 * effScale * wpp };
      const retC2: Vec2 = { x: lerp(tipPt.x, startRet.x, 0.42), y: Math.max(tipPt.y, startRet.y) + 90 * effScale * wpp };
      const pos: Vec2 = this.reducedMotion
        ? { x: lerp(startRet.x, tipPt.x, u), y: lerp(startRet.y, tipPt.y, u) }
        : cubicBezier(startRet, retC1, retC2, tipPt, u);
      const outAng = Math.atan2(outDir.y, outDir.x);
      let ang: number;
      if (this.reducedMotion) {
        ang = lerpAngle(outAng, restAng, u);
      } else {
        const spinDelta = wrapAngle(restAng - outAng);
        const spinTurn = dirSign >= 0 ? -TAU : TAU;
        ang = outAng + (spinDelta + spinTurn) * smoothstep(0, 0.94, u);
      }
      this.placePiece(pos, ang, baseScale * lerp(1.12, 0.90, u), lerp(0.85, 0.35, u), 0);
      this.tipPos = pos;
      if (!this.reducedMotion) {
        this.sampleTrail(startRet, retC1, retC2, tipPt, Math.max(0, u - 0.24), u, 10);
      }
    }

    this.uploadTrailGeometry(effScale * wpp);
  }

  getPhase(): FlyingWeaponPhase { return this.phase; }
  getTipPosition(): Vec2 { return this.tipPos; }
  getTotalDuration(): number { return this.flyDur + this.lingerDur + this.returnDur; }
  isWeaponAirborne(): boolean { return this.airborne; }
  /** True while the flight is a translucent qi projection rather than the detached painted weapon. */
  isProceduralBlade(): boolean { return this.procedural; }
  isFlippedY(): boolean { return this.flippedY; }
  getTrailPointCount(): number { return this.trailPts.length; }

  dispose(): void {
    this.setAirborne(false);
    this.group.clear();
  }

  private placePiece(tip: Vec2, dirAngle: number, scaleWorldPerPx: number, power: number, flash: number): void {
    const flipY = (this.attacker?.toward() ?? 1) < 0;
    this.flippedY = flipY;
    // Convert top-down pixel vector `(hilt -> tip)` into Three.js local (+Y up) orientation.
    const baseAng = Math.atan2(-(this.tipPx.y - this.hiltPx.y), this.tipPx.x - this.hiltPx.x);
    const rotZ = flipY ? dirAngle + baseAng : dirAngle - baseAng;
    const wWorld = this.texPxW * scaleWorldPerPx;
    const hWorld = this.texPxH * scaleWorldPerPx;

    // Offset quad center relative to pivot at `tipPx`.
    const locTipX = (this.tipPx.x - this.texPxW * 0.5) * scaleWorldPerPx;
    const locTipY = (this.texPxH * 0.5 - this.tipPx.y) * scaleWorldPerPx * (flipY ? -1 : 1);
    const cs = Math.cos(rotZ);
    const sn = Math.sin(rotZ);
    const cx = tip.x - (locTipX * cs - locTipY * sn);
    const cy = tip.y - (locTipX * sn + locTipY * cs);

    const kPiece = perspectiveScale(this.resolvedCameraDist(), 1.35);
    this.pieceMesh.position.set(cx * kPiece, cy * kPiece, 1.35);
    this.pieceMesh.rotation.z = rotZ;
    this.pieceMesh.scale.set(wWorld * kPiece, (flipY ? -hWorld : hWorld) * kPiece, 1);
    const suppressFlash = this.reducedMotion || this.playbackSpeed >= 4 || !this.flashAllowed;
    const effFlash = suppressFlash ? 0 : Math.min(0.45, Math.max(0, flash));
    this.lastFlash = effFlash;
    setUniformNum(this.pieceMat, "uTime", this.reducedMotion ? 0 : this.localT);
    setUniformNum(this.pieceMat, "uPower", power);
    setUniformNum(this.pieceMat, "uFlash", effFlash);
  }

  private sampleTrail(p0: Vec2, p1: Vec2, p2: Vec2, p3: Vec2, u0: number, u1: number, steps: number): void {
    if (u1 <= u0 + 0.005) return;
    const n = Math.min(steps, MAX_TRAIL_POINTS - 1);
    for (let i = 0; i <= n; i += 1) {
      this.trailPts.push(cubicBezier(p0, p1, p2, p3, lerp(u0, u1, i / n)));
    }
  }

  private uploadTrailGeometry(scaleWorldPerPx: number): void {
    const count = this.trailPts.length;
    if (count < 2) {
      this.trailMesh.visible = false;
      this.trailMesh.geometry.setDrawRange(0, 0);
      return;
    }
    this.trailMesh.visible = true;
    const kTrail = perspectiveScale(this.resolvedCameraDist(), 1.33);
    for (let i = 0; i < count; i += 1) {
      const p = this.trailPts[i]!;
      const prev = this.trailPts[Math.max(0, i - 1)]!;
      const next = this.trailPts[Math.min(count - 1, i + 1)]!;
      const dx = next.x - prev.x;
      const dy = next.y - prev.y;
      const len = Math.max(Math.hypot(dx, dy), 1e-5);
      const nx = -dy / len;
      const ny = dx / len;
      const frac = i / Math.max(count - 1, 1);
      const halfW = (2.0 + 9.0 * frac) * scaleWorldPerPx * kTrail;
      const px = p.x * kTrail;
      const py = p.y * kTrail;
      const vIdx = i * 2;
      this.trailPositions[vIdx * 3] = px + nx * halfW;
      this.trailPositions[vIdx * 3 + 1] = py + ny * halfW;
      this.trailPositions[vIdx * 3 + 2] = 0;
      this.trailPositions[(vIdx + 1) * 3] = px - nx * halfW;
      this.trailPositions[(vIdx + 1) * 3 + 1] = py - ny * halfW;
      this.trailPositions[(vIdx + 1) * 3 + 2] = 0;
      const alpha = 0.68 * frac * frac;
      this.trailAlphas[vIdx] = alpha;
      this.trailAlphas[vIdx + 1] = alpha;
      this.trailUvs[vIdx * 2] = frac;
      this.trailUvs[vIdx * 2 + 1] = 1;
      this.trailUvs[(vIdx + 1) * 2] = frac;
      this.trailUvs[(vIdx + 1) * 2 + 1] = -1;
    }
    this.trailPosAttr.needsUpdate = true;
    this.trailAlphaAttr.needsUpdate = true;
    this.trailUvAttr.needsUpdate = true;
    this.trailMesh.geometry.setDrawRange(0, (count - 1) * 6);
  }

  private resolvedCameraDist(): number | undefined {
    return this.cameraDist ?? this.attacker?.cameraDist() ?? this.defender?.cameraDist();
  }

  private setAirborne(on: boolean): void {
    if (this.airborne === on) return;
    this.airborne = on;
    this.attacker?.setWeaponDetached(on);
  }

  private applyElementUniforms(): void {
    const ramp = getLivingElementRamp(this.element, this.colorblind);
    setUniformVec3(this.pieceMat, "uTint", ramp.mid);
    setUniformVec3(this.pieceMat, "uBright", ramp.bright);
    setUniformVec3(this.trailMat, "uColor", ramp.bright);
  }
}
