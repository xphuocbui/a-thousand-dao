/**
 * D1 `RealmPresenceFx` — tasteful 5-tier braided 1–3 root atmospheric aura behind mortal
 * living cultivators (`z = -0.38`, `renderOrder = 2`; suppressed on bosses).
 *
 * Modulates brightness smoothly by `qiShare`, applies gentle low-Qi guttering below `20%` Qi
 * (frozen cleanly under `reducedMotion`), and caps shader alpha `<= 0.52`.
 */

import * as THREE from "three";
import type { ResourceScope } from "../../resource_scope.js";
import {
  clamp01,
  createLivingQuadGeometry,
  setUniformNum,
  setUniformVec3,
} from "./living_gpu_helpers.js";
import {
  getLivingElementColor,
  getLivingElementRamp,
  lerpRgb,
  parseRootElements,
  resolveRealmTier,
  type CanonicalElement,
  type RealmTier,
} from "./living_palette.js";
import { perspectiveScale } from "./living_stage_helpers.js";
import { LIVING_PREMUL_BLEND, LIVING_QUAD_VERT } from "./shaders/living_fighter_shaders.js";
import { LIVING_REALM_PRESENCE_FRAG } from "./shaders/living_fx_shaders.js";
import type { FighterSocketProvider } from "./socket_provider.js";

const TIER_QUAD_PX: Readonly<Record<RealmTier, readonly [number, number]>> = {
  0: [260, 270],
  1: [300, 330],
  2: [310, 320],
  3: [330, 370],
  4: [410, 420],
};

/** Pure effective brightness multiplier including `< 20%` low-Qi guttering (frozen under `reducedMotion`). */
export function computeRealmBrightness(qiShare: number, realT: number, reducedMotion: boolean): number {
  const qi = clamp01(qiShare);
  const base = 0.16 + 0.84 * qi;
  if (qi < 0.20 && !reducedMotion) {
    const gutter = 0.78 + 0.22 * Math.sin(realT * 11.0) * Math.cos(realT * 6.3);
    return base * gutter;
  }
  return base;
}

/** 5-tier painterly FBM realm presence quad owned by `ResourceScope`. */
export class RealmPresenceFx {
  readonly group = new THREE.Group();
  private provider: FighterSocketProvider | null = null;
  private realmTier: RealmTier = 0;
  private rootElements: CanonicalElement[] = ["hoa"];
  private qiShare = 1;
  private opacity = 1;
  private colorblind = false;
  private reducedMotion = false;
  private realT = 0;
  private cameraDist: number | undefined;

  private readonly mesh: THREE.Mesh;
  private readonly mat: THREE.ShaderMaterial;

  constructor(
    scope: ResourceScope,
    provider: FighterSocketProvider | null = null,
    realm: number | string = 0,
    rootElements: readonly string[] | string | null | undefined = [],
    colorblind = false,
  ) {
    this.provider = provider;
    this.realmTier = resolveRealmTier(realm);
    this.rootElements = parseRootElements(rootElements);
    this.colorblind = colorblind;

    const quad = createLivingQuadGeometry(scope, 1, 1);
    this.mat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_QUAD_VERT,
      fragmentShader: LIVING_REALM_PRESENCE_FRAG,
      uniforms: {
        uTier: { value: this.realmTier },
        uTime: { value: 0 },
        uBrightness: { value: 1 },
        uMotionScale: { value: 1 },
        uPrimary: { value: new THREE.Vector3(0.88, 0.34, 0.18) },
        uSecondary: { value: new THREE.Vector3(0.61, 0.49, 0.77) },
        uTertiary: { value: new THREE.Vector3(0.53, 0.77, 0.68) },
        uHot: { value: new THREE.Vector3(1.0, 0.90, 0.62) },
        uCoreUv: { value: new THREE.Vector2(0.5, 0.62) },
        uAboveUv: { value: new THREE.Vector2(0.5, 0.22) },
        uSeed: { value: 1.7 },
        uOpacity: { value: 1 },
      },
    });
    this.mesh = new THREE.Mesh(quad, this.mat);
    this.mesh.position.z = -0.38;
    this.mesh.renderOrder = 2;
    this.group.add(this.mesh);
    this.syncVisuals();
  }

  bindProvider(provider: FighterSocketProvider | null): void {
    this.provider = provider;
    this.syncVisuals();
  }

  setCameraDist(cameraDist: number | undefined): void {
    this.cameraDist = cameraDist;
    this.syncVisuals();
  }

  setRealm(realm: number | string): void {
    const next = resolveRealmTier(realm);
    if (this.realmTier === next) return;
    this.realmTier = next;
    this.syncVisuals();
  }

  getRealmTier(): RealmTier {
    return this.realmTier;
  }

  setRootElements(roots: readonly string[] | string | null | undefined): void {
    this.rootElements = parseRootElements(roots);
    this.syncVisuals();
  }

  getRootElements(): readonly CanonicalElement[] {
    return [...this.rootElements];
  }

  setQiShare(qiShare: number): void {
    this.qiShare = clamp01(qiShare);
    this.syncVisuals();
  }

  setOpacity(opacity: number): void {
    this.opacity = clamp01(opacity);
    setUniformNum(this.mat, "uOpacity", this.opacity);
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.syncVisuals();
  }

  setReducedMotion(flag: boolean): void {
    if (this.reducedMotion === flag) return;
    this.reducedMotion = flag;
    this.syncVisuals();
  }

  setTime(realT: number): void {
    this.realT = Math.max(0, realT);
    this.syncVisuals();
  }

  getEffectiveBrightness(): number {
    return computeRealmBrightness(this.qiShare, this.realT, this.reducedMotion);
  }

  dispose(): void {
    this.group.clear();
  }

  private syncVisuals(): void {
    if (this.provider === null || this.provider.isBoss()) {
      this.mesh.visible = false;
      return;
    }
    this.mesh.visible = true;
    const sc = Math.max(this.provider.effectScale() * (this.provider.tallPx() / 290), 0.35);
    const wpp = this.provider.worldPerPx();
    const chest = this.provider.at("chest");
    const core = this.provider.at("core");
    const back = this.provider.at("back");
    const above = this.provider.at("above");

    const basePx = TIER_QUAD_PX[this.realmTier];
    const quadW = basePx[0] * sc * wpp;
    const quadH = basePx[1] * sc * wpp;
    let cx: number;
    let cy: number;
    if (this.realmTier === 0) {
      cx = core.x + (chest.x - core.x) * 0.35;
      cy = core.y + (chest.y - core.y) * 0.35;
    } else if (this.realmTier === 1) {
      cx = chest.x;
      cy = chest.y - 8 * sc * wpp;
    } else if (this.realmTier === 2) {
      cx = core.x + (chest.x - core.x) * 0.25;
      cy = core.y + (chest.y - core.y) * 0.25;
    } else if (this.realmTier === 3) {
      cx = chest.x + (above.x - chest.x) * 0.36;
      cy = chest.y + (above.y - chest.y) * 0.36;
    } else {
      cx = chest.x + (back.x - chest.x) * 0.22;
      cy = chest.y + (back.y - chest.y) * 0.22 + 34 * sc * wpp;
    }

    const k = perspectiveScale(this.cameraDist ?? this.provider.cameraDist(), -0.38);
    this.mesh.position.set(cx * k, cy * k, -0.38);
    this.mesh.scale.set(quadW * k, quadH * k, 1);

    const quadLeft = cx - quadW * 0.5;
    const quadTop = cy + quadH * 0.5;
    const coreU = Math.min(0.84, Math.max(0.16, (core.x - quadLeft) / Math.max(quadW, 1e-4)));
    const coreV = Math.min(0.84, Math.max(0.16, (quadTop - core.y) / Math.max(quadH, 1e-4)));
    const aboveU = Math.min(0.84, Math.max(0.16, (above.x - quadLeft) / Math.max(quadW, 1e-4)));
    const aboveV = Math.min(0.65, Math.max(0.12, (quadTop - above.y) / Math.max(quadH, 1e-4)));

    const c1 = getLivingElementColor(this.rootElements[0] ?? "phys", this.colorblind);
    const c2 =
      this.rootElements.length > 1
        ? getLivingElementColor(this.rootElements[1]!, this.colorblind)
        : lerpRgb(c1, [1, 1, 1], 0.28);
    const c3 =
      this.rootElements.length > 2
        ? getLivingElementColor(this.rootElements[2]!, this.colorblind)
        : lerpRgb(c2, [1, 1, 1], 0.22);
    const hot = getLivingElementRamp(this.rootElements[0] ?? "phys", this.colorblind).bright;
    const seed = 1.7 + this.provider.sideIndex() * 13.3 + this.realmTier * 3.1;

    setUniformNum(this.mat, "uTier", this.realmTier);
    setUniformNum(this.mat, "uTime", this.reducedMotion ? 0 : this.realT);
    setUniformNum(this.mat, "uBrightness", this.getEffectiveBrightness());
    setUniformNum(this.mat, "uMotionScale", this.reducedMotion ? 0 : 1);
    setUniformVec3(this.mat, "uPrimary", c1);
    setUniformVec3(this.mat, "uSecondary", c2);
    setUniformVec3(this.mat, "uTertiary", c3);
    setUniformVec3(this.mat, "uHot", hot);
    setUniformNum(this.mat, "uSeed", seed);
    setUniformNum(this.mat, "uOpacity", this.opacity);
    const uCore = this.mat.uniforms["uCoreUv"];
    if (uCore?.value instanceof THREE.Vector2) uCore.value.set(coreU, coreV);
    const uAbove = this.mat.uniforms["uAboveUv"];
    if (uAbove?.value instanceof THREE.Vector2) uAbove.value.set(aboveU, aboveV);
  }
}
