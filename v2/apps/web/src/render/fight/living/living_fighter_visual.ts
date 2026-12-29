/**
 * Production WebGL2 `LivingFighterVisual` implementing both `FighterVisual` and `LivingSocketHost`.
 *
 * Animates a padded cutout cultivator painting with cloth/hair wave sway (`-map.png` uploaded
 * non-premultiplied!), SDF outline qi aura (`-out.png`), dual back (`42`) & front (`26`)
 * instanced element motes, Side-B canonical `flip_x` mirroring, 4-iteration inverse-bend
 * socket tracking, 5 on-body status overlays, vitals, KO settle, and `open_tex` weapon detach.
 */

import * as THREE from "three";
import type { ResourceScope } from "../../resource_scope.js";
import type { FighterAnchorName, FighterLook, FighterVisual, Pose, Vec2 } from "../fighter_visual.js";
import type { FighterStyleName, NormalizedFighterEntry, WeaponPieceEntry } from "./fighter_registry.js";
import {
  clamp01,
  createLivingMoteLayer,
  createLivingQuadGeometry,
  createSolidDataTex,
  loadLivingOwnedTexture,
  stageHeadroomPx,
  setUniformNum,
  setUniformVec3,
  type BodyStatusStrengths,
  type LivingStageMetrics,
  type MoteLayerBundle,
} from "./living_gpu_helpers.js";
import {
  getLivingElementRamp,
  getLivingStatusColors,
  normalizeLivingElement,
  type CanonicalElement,
} from "./living_palette.js";
import { perspectiveScale } from "./living_stage_helpers.js";
import {
  LIVING_FIGHTER_FRAG,
  LIVING_PREMUL_BLEND,
  LIVING_QUAD_VERT,
} from "./shaders/living_fighter_shaders.js";
import {
  resolveSocketFallbackKey,
  solveLivingFighterPictureUv,
  type LivingSocketHost,
  type WorldRect,
} from "./socket_provider.js";

const DEFAULT_DESIGN_H: Readonly<Record<FighterStyleName, number>> = {
  painted: 290,
  chibi: 235,
};

export interface LivingFighterOptions {
  readonly entry: NormalizedFighterEntry;
  readonly side: "A" | "B";
  readonly style: FighterStyleName;
  readonly designHeight?: number;
  readonly colorblind?: boolean;
  readonly reducedMotion?: boolean;
  readonly onTextureReady?: () => void;
}

export class LivingFighterVisual implements FighterVisual, LivingSocketHost {
  readonly group = new THREE.Group();
  private readonly entry: NormalizedFighterEntry;
  private readonly sideIdx: 0 | 1;
  private readonly toward: 1 | -1;
  private readonly flipX: boolean;
  private readonly style: FighterStyleName;
  private readonly designHeight: number;
  private readonly onTextureReady?: (() => void) | undefined;

  private element: CanonicalElement = "hoa";
  private colorblind = false;
  private reducedMotion = false;
  private metrics: LivingStageMetrics = {
    footX: -4.2,
    groundY: -2.8,
    stageScale: 1,
    worldPerPx: 1 / 60,
  };

  private realTime = 0;
  private lean = 0;
  private hurt = 0;
  private rush = 0;
  private flash = 0;
  private power = 0.35;
  private shiftPxX = 0;
  private shiftPxY = 0;
  private hpShare = 1;
  private qiShare = 1;
  private defeated = false;
  private defeatSettle = 0;
  private weaponDetached = false;

  private statuses: BodyStatusStrengths = { burn: 0, frost: 0, poison: 0, bound: 0, soul_slip: 0 };
  private bodyMesh: THREE.Mesh | null = null;
  private bodyMat: THREE.ShaderMaterial | null = null;
  private backMotes: MoteLayerBundle | null = null;
  private frontMotes: MoteLayerBundle | null = null;
  private texMain: THREE.Texture | null = null;
  private texOpen: THREE.Texture | null = null;
  private texLoose: THREE.Texture | null = null;
  private texOutside: THREE.Texture | null = null;
  private texOpenLoose: THREE.Texture | null = null;
  private texOpenOutside: THREE.Texture | null = null;
  private texWeapon: THREE.Texture | null = null;
  private blankTex: THREE.DataTexture | null = null;
  private neutralLooseTex: THREE.DataTexture | null = null;
  private neutralOutTex: THREE.DataTexture | null = null;
  private bodyLoaded = false;
  private bodyLoadFailed = false;
  private quadLeft = 0;
  private quadTop = 0;
  private quadW = 1;
  private quadH = 1;
  private disposed = false;
  private loadToken = 0;

  constructor(opts: LivingFighterOptions) {
    this.entry = opts.entry;
    this.sideIdx = opts.side === "A" ? 0 : 1;
    this.toward = opts.side === "A" ? 1 : -1;
    this.flipX = opts.entry.facing === "left" ? opts.side === "A" : opts.side === "B";
    this.style = opts.style;
    this.designHeight = Math.max(opts.designHeight ?? DEFAULT_DESIGN_H[opts.style], 1);
    this.colorblind = opts.colorblind ?? false;
    this.reducedMotion = opts.reducedMotion ?? false;
    this.onTextureReady = opts.onTextureReady;
  }

  async load(art: FighterLook, scope: ResourceScope): Promise<void> {
    this.disposed = false;
    this.bodyLoaded = false;
    this.bodyLoadFailed = false;
    this.loadToken += 1;
    const token = this.loadToken;
    const isAlive = () => !this.disposed && this.loadToken === token;
    this.element = normalizeLivingElement(art.element);

    const blankTex = createSolidDataTex(scope, 0, 0, 0, 0);
    const neutralLoose = createSolidDataTex(scope, 0, 0, 128, 128);
    const neutralOut = createSolidDataTex(scope, 255, 255, 255, 255);
    this.blankTex = blankTex;
    this.neutralLooseTex = neutralLoose;
    this.neutralOutTex = neutralOut;

    const e = this.entry;
    const neckEntry = e.sockets["neck"];
    const neckShare = neckEntry !== undefined
      ? Math.min(0.92, Math.max(0.35, (e.stand[1] - neckEntry[1]) / Math.max(e.pic_h, 1)))
      : 0.80;

    const geom = createLivingQuadGeometry(scope, 1, 1);
    const mat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_QUAD_VERT,
      fragmentShader: LIVING_FIGHTER_FRAG,
      uniforms: {
        uTexture: { value: blankTex },
        uLoose: { value: neutralLoose },
        uOutside: { value: neutralOut },
        uHasLoose: { value: 0 },
        uHasOutside: { value: 0 },
        uPic: { value: new THREE.Vector2(e.w, e.h) },
        uMargin: { value: e.m },
        uPx: { value: this.designHeight / Math.max(e.pic_h, 1) },
        uTime: { value: 0 },
        uToward: { value: this.toward },
        uFlipX: { value: this.flipX ? 1 : 0 },
        uLean: { value: 0 },
        uHurt: { value: 0 },
        uRush: { value: 0 },
        uFlash: { value: 0 },
        uPower: { value: 0 },
        uOrbitSize: { value: this.designHeight / 388 },
        uOrbit: { value: 0 },
        uSway: { value: this.reducedMotion ? 0 : 1 },
        uSmear: { value: this.reducedMotion ? 0 : 1 },
        uBreathAmp: { value: this.reducedMotion ? 0 : 1 },
        uQiDark: { value: new THREE.Vector3(0.42, 0.06, 0.04) },
        uQiMid: { value: new THREE.Vector3(0.95, 0.34, 0.12) },
        uQiBright: { value: new THREE.Vector3(1.0, 0.86, 0.52) },
        uQiRise: { value: 1.0 },
        uFocus: { value: new THREE.Vector4(e.focus[0], e.focus[1], e.focus[2], e.focus[3]) },
        uBody: { value: new THREE.Vector2(e.body[0], e.body[1]) },
        uGlowLight: { value: new THREE.Vector4(0, 0, 0, 0) },
        uNeck: { value: neckShare },
        uBurnStrength: { value: 0 },
        uFrostStrength: { value: 0 },
        uPoisonStrength: { value: 0 },
        uBoundStrength: { value: 0 },
        uSoulSlip: { value: 0 },
        uPoisonTint: { value: new THREE.Vector3(0.14, 0.62, 0.34) },
        uBoundTint: { value: new THREE.Vector3(0.24, 0.18, 0.34) },
        uSoulTint: { value: new THREE.Vector3(0.72, 0.68, 0.96) },
        uHpShare: { value: 1 },
        uDefeated: { value: 0 },
      },
    });
    const mesh = new THREE.Mesh(geom, mat);
    mesh.position.z = 0.25;
    mesh.renderOrder = 6;
    mesh.visible = false;
    this.bodyMesh = mesh;
    this.bodyMat = mat;
    this.group.add(mesh);

    const frontTop = Math.min(0.75, Math.max(0.30, neckShare - 0.08));
    this.backMotes = createLivingMoteLayer(scope, 42, 11 + this.sideIdx, [290, this.designHeight], 9.0, 0.16, 5);
    this.frontMotes = createLivingMoteLayer(scope, 26, 26 + this.sideIdx, [270, this.designHeight], frontTop, 0.30, 8);
    this.group.add(this.backMotes.mesh, this.frontMotes.mesh);

    this.applyElementUniforms();
    this.applyStatusUniforms();
    this.applyVitalUniforms();
    this.applyMotionUniforms();
    this.applyEffectivePower();
    this.recomputeLayout();

    const openSwayUrl = e.open_sway_map || e.weapon_piece?.open_sway_map || "";
    const openOutUrl = e.open_outline_map || e.weapon_piece?.open_outline_map || "";
    const [tMain, tOpen, tLoose, tOut, tOpenLoose, tOpenOut, tWeapon] = await Promise.all([
      loadLivingOwnedTexture(e.tex, scope, isAlive, false),
      e.open_tex.length > 0 ? loadLivingOwnedTexture(e.open_tex, scope, isAlive, false) : Promise.resolve(null),
      e.sway_map.length > 0 ? loadLivingOwnedTexture(e.sway_map, scope, isAlive, true) : Promise.resolve(null),
      e.outline_map.length > 0 ? loadLivingOwnedTexture(e.outline_map, scope, isAlive, true) : Promise.resolve(null),
      openSwayUrl.length > 0 ? loadLivingOwnedTexture(openSwayUrl, scope, isAlive, true) : Promise.resolve(null),
      openOutUrl.length > 0 ? loadLivingOwnedTexture(openOutUrl, scope, isAlive, true) : Promise.resolve(null),
      e.weapon_tex.length > 0 ? loadLivingOwnedTexture(e.weapon_tex, scope, isAlive, false) : Promise.resolve(null),
    ]);
    if (!isAlive()) return;

    this.texMain = tMain; this.texOpen = tOpen; this.texLoose = tLoose; this.texOutside = tOut;
    this.texOpenLoose = tOpenLoose; this.texOpenOutside = tOpenOut; this.texWeapon = tWeapon;
    this.bodyLoaded = tMain !== null;
    this.bodyLoadFailed = !this.bodyLoaded && typeof Image === "function";
    if (this.bodyMesh !== null) this.bodyMesh.visible = this.bodyLoaded;

    this.syncBodyTexture();
    this.applyMotionUniforms();
    this.applyEffectivePower();
    if (this.bodyLoaded) this.onTextureReady?.();
  }

  /** Standard 4-method `FighterVisual.pose()` bridge mapping v2 `Pose` onto living parameters. */
  pose(p: Pose, t01: number): void {
    this.setReducedMotion(p.reducedMotion);
    const t = clamp01(t01);
    const s = Math.sin(t * Math.PI);
    let lean = 0;
    let hurt = 0;
    let rush = 0;
    let shiftX = 0;
    let power = 0.35;

    if (p.kind === "windup") {
      lean = -0.25 * Math.sin(t * Math.PI * 0.5);
      power = 0.65;
    } else if (p.kind === "lunge") {
      lean = 0.85 * s;
      rush = 0.85 * s;
      shiftX = this.toward * 26 * s;
      power = 0.95;
    } else if (p.kind === "cast" || p.kind === "channel") {
      lean = 0.35 * s;
      shiftX = this.toward * 10 * s;
      power = 0.85;
    } else if (p.kind === "recoil") {
      hurt = 0.85 * s;
      shiftX = -this.toward * 18 * s;
      power = 0.30;
    } else if (p.kind === "guard") {
      lean = -0.15;
      power = 0.50;
    } else if (p.kind === "ko") {
      this.defeated = true;
      lean = -0.10 * this.defeatSettle;
      power = 0;
    }

    const settleSmooth = this.defeatSettle * this.defeatSettle * (3 - 2 * this.defeatSettle);
    const effLean = lean * (1 - settleSmooth) - 0.10 * settleSmooth;
    const effHurt = hurt * (1 - settleSmooth * 0.7);
    const effShiftX = shiftX * (1 - settleSmooth * 0.75);
    const effShiftY = settleSmooth * 14;
    this.setLivingPose(effLean, effHurt, { x: effShiftX, y: effShiftY }, power * (1 - settleSmooth), p.flashAmount, rush);
  }

  /** Extended pose setter for `LivingStageController` direct control. */
  setLivingPose(
    lean: number,
    hurt: number,
    moveOffsetPx: Vec2,
    power: number,
    flash: number,
    rush = 0,
  ): void {
    const rm = this.reducedMotion;
    this.lean = rm ? Math.min(0.2, Math.max(-0.2, lean * 0.25)) : lean;
    this.hurt = rm ? Math.min(0.25, Math.max(0, hurt * 0.25)) : Math.max(0, hurt);
    this.rush = rm ? 0 : Math.max(0, rush);
    this.shiftPxX = rm ? Math.min(16, Math.max(-16, moveOffsetPx.x * 0.25)) : moveOffsetPx.x;
    this.shiftPxY = rm ? moveOffsetPx.y : moveOffsetPx.y;
    this.power = Math.max(0, power);
    this.flash = Math.min(rm ? 0.15 : 0.45, Math.max(0, flash));

    setUniformNum(this.bodyMat, "uLean", this.lean);
    setUniformNum(this.bodyMat, "uHurt", this.hurt);
    setUniformNum(this.bodyMat, "uRush", this.rush);
    setUniformNum(this.bodyMat, "uFlash", this.flash);
    this.applyEffectivePower();
    this.recomputeLayout();
  }

  setStageMetrics(metrics: LivingStageMetrics): void {
    this.metrics = metrics;
    this.recomputeLayout();
  }

  setRealTime(realT: number): void {
    this.realTime = Math.max(0, realT);
    const effT = this.reducedMotion ? 0 : this.realTime;
    setUniformNum(this.bodyMat, "uTime", effT);
    setUniformNum(this.backMotes?.mat ?? null, "uTime", effT + 20);
    setUniformNum(this.frontMotes?.mat ?? null, "uTime", effT + 20);
  }

  setVitals(hpShare: number, qiShare: number, defeated = false): void {
    this.hpShare = clamp01(hpShare);
    this.qiShare = clamp01(qiShare);
    this.defeated = defeated;
    if (!defeated) this.defeatSettle = 0;
    this.applyVitalUniforms();
    this.applyEffectivePower();
    this.applyMotionUniforms();
  }

  setDefeatSettle(settle01: number): void {
    const next = clamp01(settle01);
    if (Math.abs(this.defeatSettle - next) < 1e-6) return;
    this.defeatSettle = next;
    this.applyVitalUniforms();
    this.applyEffectivePower();
  }

  setBodyStatuses(partial: Partial<BodyStatusStrengths>): void {
    this.statuses = {
      burn: clamp01(partial.burn ?? this.statuses.burn),
      frost: clamp01(partial.frost ?? this.statuses.frost),
      poison: clamp01(partial.poison ?? this.statuses.poison),
      bound: clamp01(partial.bound ?? this.statuses.bound),
      soul_slip: clamp01(partial.soul_slip ?? this.statuses.soul_slip),
    };
    this.applyStatusUniforms();
  }

  setWeaponDetached(detached: boolean): void {
    if (this.weaponDetached === detached) return;
    this.weaponDetached = detached;
    this.syncBodyTexture();
  }

  isWeaponDetached(): boolean {
    return this.weaponDetached;
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.applyElementUniforms();
    this.applyStatusUniforms();
  }

  setReducedMotion(flag: boolean): void {
    if (this.reducedMotion === flag) return;
    this.reducedMotion = flag;
    this.applyMotionUniforms();
    this.setRealTime(this.realTime);
  }

  /** Standard 4-method `FighterVisual.anchor()` mapped onto live inverse-bend sockets. */
  anchor(a: FighterAnchorName): Vec2 {
    if (a === "head") return this.socketWorld("head");
    if (a === "hand") return this.entry.has_weapon ? this.socketWorld("weapon_tip") : this.socketWorld("hand");
    if (a === "chest") return this.socketWorld("chest");
    return this.socketWorld("ground");
  }

  /** Returns the Three.js world-space coordinate of any of the 11 named sockets. */
  socketWorld(name: string): Vec2 {
    const key = name.trim().toLowerCase();
    const tallW = this.getTallWorld();
    const shiftWorldX = this.shiftPxX * this.metrics.stageScale * this.metrics.worldPerPx;
    if (key === "ground") {
      return { x: this.metrics.footX + shiftWorldX, y: this.metrics.groundY };
    }
    if (key === "above") {
      const h = this.socketWorld("head");
      return { x: h.x, y: h.y + 0.22 * tallW };
    }
    if (key === "back") {
      const c = this.socketWorld("chest");
      return { x: c.x - this.toward * 0.28 * tallW, y: c.y + 0.05 * tallW };
    }
    if (key === "outline" || key === "loose") {
      return { x: this.quadLeft + this.quadW * 0.5, y: this.quadTop - this.quadH * 0.5 };
    }
    const resolved = resolveSocketFallbackKey(key, (k) => this.hasSocket(k));
    const rawPt = this.entry.sockets[resolved];
    if (rawPt !== undefined) {
      return this.fromPictureWorld({ x: rawPt[0], y: rawPt[1] });
    }
    const gx = this.metrics.footX + shiftWorldX;
    const gy = this.metrics.groundY;
    if (key === "head") return { x: gx, y: gy + 0.84 * tallW };
    if (key === "neck") return { x: gx, y: gy + 0.74 * tallW };
    if (key === "core" || key === "waist") return { x: gx, y: gy + 0.48 * tallW };
    if (key === "hand" || key === "weapon_base" || key === "weapon_tip") {
      return { x: gx + this.toward * 0.24 * tallW, y: gy + 0.56 * tallW };
    }
    return { x: gx, y: gy + 0.60 * tallW };
  }

  hasSocket(name: string): boolean {
    return name.trim().toLowerCase() in this.entry.sockets;
  }

  fromPictureWorld(picPoint: Vec2): Vec2 {
    const uv = solveLivingFighterPictureUv(picPoint, {
      w: this.entry.w,
      h: this.entry.h,
      m: this.entry.m,
      toward: this.toward,
      flipX: this.flipX,
      lean: this.lean,
      hurt: this.hurt,
      hpShare: this.hpShare,
      defeated: this.defeated,
      defeatSettle: this.defeatSettle,
      reducedMotion: this.reducedMotion,
      realTime: this.realTime,
    });
    return {
      x: this.quadLeft + uv.x * this.quadW,
      y: this.quadTop - uv.y * this.quadH,
    };
  }

  bodyWorldRect(): WorldRect {
    return { left: this.quadLeft, top: this.quadTop, width: this.quadW, height: this.quadH };
  }

  outlineTexture(): THREE.Texture | null { return this.weaponDetached && this.texOpenOutside !== null ? this.texOpenOutside : this.texOutside; }
  looseTexture(): THREE.Texture | null { return this.weaponDetached && this.texOpenLoose !== null ? this.texOpenLoose : this.texLoose; }
  weaponTexture(): THREE.Texture | null { return this.texWeapon; }
  getHeadroomPx(): number | undefined { return stageHeadroomPx(this.metrics); }
  hasOpenHandTexture(): boolean { return this.texOpen !== null; }
  getWeaponMeta(): WeaponPieceEntry | null { return this.entry.weapon_piece; }
  isBodyLoaded(): boolean { return this.bodyLoaded; }
  didLoadFail(): boolean { return this.bodyLoadFailed; }
  isChibi(): boolean { return this.style === "chibi"; }
  isBoss(): boolean { return false; }
  isFlippedX(): boolean { return this.flipX; }
  getSideIndex(): 0 | 1 { return this.sideIdx; }
  getToward(): 1 | -1 { return this.toward; }
  getTallPx(): number { return this.designHeight * this.metrics.stageScale; }
  getTallWorld(): number { return this.getTallPx() * this.metrics.worldPerPx; }
  getWorldPerPx(): number { return this.metrics.worldPerPx; }
  getCameraDist(): number | undefined { return this.metrics.cameraDist; }
  getPictureScaleWorld(): number {
    return (this.getTallPx() / Math.max(this.entry.pic_h, 1)) * this.metrics.worldPerPx;
  }

  dispose(): void {
    this.disposed = true; this.loadToken += 1; this.bodyLoaded = false; this.bodyLoadFailed = false;
    this.group.clear();
    this.bodyMesh = null; this.bodyMat = null; this.backMotes = null; this.frontMotes = null;
    this.texMain = null; this.texOpen = null; this.texLoose = null; this.texOutside = null;
    this.texOpenLoose = null; this.texOpenOutside = null; this.texWeapon = null;
    this.blankTex = null; this.neutralLooseTex = null; this.neutralOutTex = null;
  }

  private syncBodyTexture(): void {
    const mat = this.bodyMat;
    if (mat === null) return;
    const useOpen = this.weaponDetached && this.texOpen !== null;
    const uTex = mat.uniforms["uTexture"];
    if (uTex !== undefined) uTex.value = useOpen ? this.texOpen : (this.texMain ?? this.blankTex);
    const loose = useOpen ? (this.texOpenLoose ?? this.texLoose) : this.texLoose;
    if (mat.uniforms["uLoose"] !== undefined) {
      mat.uniforms["uLoose"].value = loose ?? this.neutralLooseTex;
      setUniformNum(mat, "uHasLoose", loose !== null ? 1 : 0);
    }
    const outside = useOpen ? (this.texOpenOutside ?? this.texOutside) : this.texOutside;
    if (mat.uniforms["uOutside"] !== undefined) {
      mat.uniforms["uOutside"].value = outside ?? this.neutralOutTex;
      setUniformNum(mat, "uHasOutside", outside !== null ? 1 : 0);
    }
  }

  private recomputeLayout(): void {
    const e = this.entry;
    const effKWorld = this.getPictureScaleWorld();
    const effStandPxX = this.flipX ? e.w - (e.m + e.stand[0]) : e.m + e.stand[0];
    const shiftWorldX = this.shiftPxX * this.metrics.stageScale * this.metrics.worldPerPx;
    const shiftWorldY = this.shiftPxY * this.metrics.stageScale * this.metrics.worldPerPx;

    this.quadW = e.w * effKWorld;
    this.quadH = e.h * effKWorld;
    this.quadLeft = this.metrics.footX - effStandPxX * effKWorld + shiftWorldX;
    this.quadTop =
      this.metrics.groundY - 3 * this.metrics.worldPerPx + (e.m + e.stand[1]) * effKWorld - shiftWorldY;

    if (this.bodyMesh !== null) {
      this.bodyMesh.position.set(this.quadLeft + this.quadW * 0.5, this.quadTop - this.quadH * 0.5, 0.25);
      this.bodyMesh.scale.set(this.quadW, this.quadH, 1);
    }

    const moteWorldPerPx = this.metrics.stageScale * this.metrics.worldPerPx;
    for (const bundle of [this.backMotes, this.frontMotes]) {
      if (bundle === null) continue;
      const z = bundle.mesh.position.z;
      const k = perspectiveScale(this.metrics.cameraDist, z);
      bundle.mesh.position.set(this.metrics.footX * k, this.metrics.groundY * k, z);
      setUniformNum(bundle.mat, "uWorldPerPx", moteWorldPerPx * k);
    }
  }

  private applyElementUniforms(): void {
    const ramp = getLivingElementRamp(this.element, this.colorblind);
    setUniformVec3(this.bodyMat, "uQiDark", ramp.dark);
    setUniformVec3(this.bodyMat, "uQiMid", ramp.mid);
    setUniformVec3(this.bodyMat, "uQiBright", ramp.bright);
    setUniformNum(this.bodyMat, "uQiRise", ramp.rise);
    for (const bundle of [this.backMotes, this.frontMotes]) {
      if (bundle === null) continue;
      setUniformNum(bundle.mat, "uMoteMode", ramp.moteMode);
      setUniformVec3(bundle.mat, "uColorPrimary", ramp.mid);
      setUniformVec3(bundle.mat, "uColorBright", ramp.bright);
      setUniformVec3(bundle.mat, "uColorAccent", ramp.dark);
    }
  }

  private applyStatusUniforms(): void {
    const cols = getLivingStatusColors(this.colorblind);
    setUniformNum(this.bodyMat, "uBurnStrength", this.statuses.burn);
    setUniformNum(this.bodyMat, "uFrostStrength", this.statuses.frost);
    setUniformNum(this.bodyMat, "uPoisonStrength", this.statuses.poison);
    setUniformNum(this.bodyMat, "uBoundStrength", this.statuses.bound);
    setUniformNum(this.bodyMat, "uSoulSlip", this.statuses.soul_slip);
    setUniformVec3(this.bodyMat, "uPoisonTint", cols.poison);
    setUniformVec3(this.bodyMat, "uBoundTint", cols.bound);
    setUniformVec3(this.bodyMat, "uSoulTint", cols.soul);
  }

  private applyVitalUniforms(): void {
    const defAmt = this.defeated ? this.defeatSettle : 0;
    const breath = this.reducedMotion ? 0 : (1 + (1 - this.hpShare) * 0.55) * (1 - defAmt);
    setUniformNum(this.bodyMat, "uHpShare", this.hpShare);
    setUniformNum(this.bodyMat, "uDefeated", defAmt);
    setUniformNum(this.bodyMat, "uBreathAmp", breath);
  }

  private applyMotionUniforms(): void {
    const active = this.reducedMotion ? 0 : 1;
    setUniformNum(this.bodyMat, "uSway", active);
    setUniformNum(this.bodyMat, "uSmear", active);
    setUniformNum(this.bodyMat, "uOrbit", this.bodyLoaded ? active : 0);
    this.applyVitalUniforms();
    const showMotes = this.bodyLoaded && !this.reducedMotion && !this.defeated;
    if (this.backMotes !== null) this.backMotes.mesh.visible = showMotes;
    if (this.frontMotes !== null) this.frontMotes.mesh.visible = showMotes;
  }

  private applyEffectivePower(): void {
    const qiMult = 0.25 + 0.75 * this.qiShare;
    const defAmt = this.defeated ? this.defeatSettle : 0;
    const effPower = !this.bodyLoaded ? 0 : this.power * qiMult * (1 - defAmt);
    setUniformNum(this.bodyMat, "uPower", effPower);
    const moteOp = !this.bodyLoaded || this.reducedMotion ? 0 : (0.35 + 0.65 * this.qiShare) * (1 - defAmt);
    for (const bundle of [this.backMotes, this.frontMotes]) {
      if (bundle === null) continue;
      setUniformNum(bundle.mat, "uPower", effPower);
      setUniformNum(bundle.mat, "uOpacity", moteOp);
    }
  }
}
