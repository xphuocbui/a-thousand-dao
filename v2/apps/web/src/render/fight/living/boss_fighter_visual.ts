/**
 * Production WebGL2 `BossFighterVisual` implementing both `FighterVisual` and `LivingSocketHost`.
 *
 * Supports all 15 two-phase Heavenly Tribulation bosses (`storm_tex` -> `lord_tex` morph at
 * `<= 50%` HP) and all 16 single-phase spirit beasts, with Voronoi fracture wounds
 * (`uDamageShare`), defeat dissolve (`uGone`), `60` instanced element motes, and 4-iteration
 * inverse-bend socket tracking.
 */

import * as THREE from "three";
import type { ResourceScope } from "../../resource_scope.js";
import type { FighterAnchorName, FighterLook, FighterVisual, Pose, Vec2 } from "../fighter_visual.js";
import type { NormalizedBossEntry, WeaponPieceEntry } from "./fighter_registry.js";
import {
  clamp01,
  createLivingMoteLayer,
  createLivingQuadGeometry,
  createSolidDataTex,
  loadLivingOwnedTexture,
  stageHeadroomPx,
  setUniformNum,
  setUniformVec3,
  type LivingStageMetrics,
  type MoteLayerBundle,
} from "./living_gpu_helpers.js";
import {
  getLivingElementRamp,
  normalizeLivingElement,
  type CanonicalElement,
} from "./living_palette.js";
import { perspectiveScale } from "./living_stage_helpers.js";
import {
  LIVING_BOSS_FRAG,
  LIVING_PREMUL_BLEND,
  LIVING_QUAD_VERT,
} from "./shaders/living_fighter_shaders.js";
import {
  resolveSocketFallbackKey,
  solveBossPictureUv,
  type LivingSocketHost,
  type WorldRect,
} from "./socket_provider.js";

/** Picture row planted on the ground line: `LIVING_BOSS_FRAG` fades the feet / lower mantle out just around it. */
const BOSS_GROUND_ROW = 0.72;
/** Share of the ground-to-top headroom a boss may fill. */
const BOSS_MAX_HEADROOM_FILL = 0.96;

const DEFAULT_BOSS_SOCKETS: Readonly<Record<string, readonly [number, number]>> = {
  head: [512, 520],
  neck: [500, 680],
  chest: [460, 790],
  core: [460, 860],
  hand: [260, 680],
};

export interface BossFighterOptions {
  readonly entry: NormalizedBossEntry;
  readonly side: "A" | "B";
  readonly colorblind?: boolean;
  readonly reducedMotion?: boolean;
  readonly onTextureReady?: () => void;
}

export class BossFighterVisual implements FighterVisual, LivingSocketHost {
  readonly group = new THREE.Group();
  private readonly entry: NormalizedBossEntry;
  private readonly sideIdx: 0 | 1;
  private readonly toward: 1 | -1;
  private readonly onTextureReady?: (() => void) | undefined;

  private element: CanonicalElement;
  private colorblind = false;
  private reducedMotion = false;
  private metrics: LivingStageMetrics = {
    footX: 4.2,
    groundY: -2.8,
    stageScale: 1,
    worldPerPx: 1 / 60,
  };

  private realTime = 0;
  private lean = 0;
  private hurt = 0;
  private flash = 0;
  private power = 0.35;
  private form = 1;
  private gone = 0;
  private damageShare = 0;
  private qiShare = 1;
  private defeated = false;
  private defeatSettle = 0;
  private shiftPxX = 0;
  private shiftPxY = 0;

  private bodyMesh: THREE.Mesh | null = null;
  private bodyMat: THREE.ShaderMaterial | null = null;
  private motes: MoteLayerBundle | null = null;

  private quadLeft = 0;
  private quadTop = 0;
  private quadW = 1;
  private quadH = 1;
  private bodyLoaded = false;
  private bodyLoadFailed = false;
  private disposed = false;
  private loadToken = 0;

  constructor(opts: BossFighterOptions) {
    this.entry = opts.entry;
    this.sideIdx = opts.side === "A" ? 0 : 1;
    this.toward = opts.side === "A" ? 1 : -1;
    this.element = normalizeLivingElement(opts.entry.element || "bang");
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
    if (art.element.trim().length > 0 && this.entry.element.trim().length === 0) {
      this.element = normalizeLivingElement(art.element);
    }

    const blankTex = createSolidDataTex(scope, 0, 0, 0, 0);
    const e = this.entry;
    const chestPt = e.sockets["chest"] ?? DEFAULT_BOSS_SOCKETS["chest"]!;
    const woundUv = new THREE.Vector2(chestPt[0] / Math.max(e.w, 1), chestPt[1] / Math.max(e.h, 1));

    const geom = createLivingQuadGeometry(scope, 1, 1);
    const mat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_QUAD_VERT,
      fragmentShader: LIVING_BOSS_FRAG,
      uniforms: {
        uTexture: { value: blankTex },
        uStorm: { value: blankTex },
        uHasStorm: { value: 0 },
        uTime: { value: 0 },
        uToward: { value: this.toward },
        uLean: { value: 0 },
        uHurt: { value: 0 },
        uFlash: { value: 0 },
        uSway: { value: this.reducedMotion ? 0 : 1 },
        uPower: { value: this.power },
        uForm: { value: this.isTwoPhase() ? 0 : 1 },
        uGone: { value: 0 },
        uDamageShare: { value: 0 },
        uGlowLight: { value: new THREE.Vector4(0, 0, 0, 0) },
        uWound: { value: woundUv },
        uAccentColor: { value: new THREE.Vector3(0.32, 0.74, 1.0) },
        uWoundColor: { value: new THREE.Vector3(1.0, 0.36, 0.08) },
        uWoundHot: { value: new THREE.Vector3(1.0, 0.88, 0.56) },
      },
    });
    const mesh = new THREE.Mesh(geom, mat);
    mesh.position.z = 0.25;
    mesh.renderOrder = 6;
    mesh.visible = false;
    this.bodyMesh = mesh;
    this.bodyMat = mat;
    this.group.add(mesh);

    this.motes = createLivingMoteLayer(scope, 60, 31 + this.sideIdx, [720, 430], 9.0, 0.30, 8);
    this.group.add(this.motes.mesh);

    this.applyElementUniforms();
    this.applyMotionUniforms();
    this.applyEffectivePower();
    this.recomputeLayout();

    const [lordTex, stormTex] = await Promise.all([
      loadLivingOwnedTexture(e.lord_tex, scope, isAlive, false),
      e.storm_tex !== null ? loadLivingOwnedTexture(e.storm_tex, scope, isAlive, false) : Promise.resolve(null),
    ]);
    if (!isAlive()) return;

    this.bodyLoaded = lordTex !== null;
    this.bodyLoadFailed = !this.bodyLoaded && typeof Image === "function";
    if (this.bodyMesh !== null) this.bodyMesh.visible = this.bodyLoaded;
    if (this.bodyMat !== null) {
      if (lordTex !== null && this.bodyMat.uniforms["uTexture"] !== undefined) {
        this.bodyMat.uniforms["uTexture"].value = lordTex;
      }
      if (stormTex !== null && this.bodyMat.uniforms["uStorm"] !== undefined) {
        this.bodyMat.uniforms["uStorm"].value = stormTex;
        setUniformNum(this.bodyMat, "uHasStorm", 1);
      }
    }
    this.applyMotionUniforms();
    this.applyEffectivePower();
    if (this.bodyLoaded) this.onTextureReady?.();
  }

  /** Standard 4-method `FighterVisual.pose()` bridge. */
  pose(p: Pose, t01: number): void {
    this.setReducedMotion(p.reducedMotion);
    const t = clamp01(t01);
    const s = Math.sin(t * Math.PI);
    let lean = 0;
    let hurt = 0;
    let shiftX = 0;
    let power = 0.35;

    if (p.kind === "lunge" || p.kind === "cast") {
      lean = (p.kind === "lunge" ? 0.80 : 0.35) * s;
      shiftX = this.toward * (p.kind === "lunge" ? 22 : 10) * s;
      power = 0.90;
    } else if (p.kind === "recoil") {
      hurt = 0.80 * s;
      shiftX = -this.toward * 16 * s;
    } else if (p.kind === "ko") {
      this.defeated = true;
      power = 0;
    }

    const settleSmooth = this.defeatSettle * this.defeatSettle * (3 - 2 * this.defeatSettle);
    this.setLivingPose(
      lean * (1 - settleSmooth) - 0.10 * settleSmooth,
      hurt * (1 - settleSmooth * 0.7),
      { x: shiftX * (1 - settleSmooth * 0.75), y: settleSmooth * 11.2 },
      power * (1 - settleSmooth),
      p.flashAmount,
    );
  }

  setLivingPose(lean: number, hurt: number, moveOffsetPx: Vec2, power: number, flash: number): void {
    const rm = this.reducedMotion;
    this.lean = rm ? Math.min(0.2, Math.max(-0.2, lean * 0.25)) : lean;
    this.hurt = rm ? Math.min(0.25, Math.max(0, hurt * 0.25)) : Math.max(0, hurt);
    this.shiftPxX = rm ? Math.min(18, Math.max(-18, moveOffsetPx.x * 0.25)) : moveOffsetPx.x;
    this.shiftPxY = moveOffsetPx.y;
    this.power = Math.max(0, power);
    this.flash = Math.min(rm ? 0.15 : 0.45, Math.max(0, flash));

    setUniformNum(this.bodyMat, "uLean", this.lean);
    setUniformNum(this.bodyMat, "uHurt", this.hurt);
    setUniformNum(this.bodyMat, "uFlash", this.flash);
    this.applyEffectivePower();
    this.recomputeLayout();
  }

  setPhaseForm(form: number, gone = 0): void {
    this.form = clamp01(form);
    this.gone = clamp01(gone);
    setUniformNum(this.bodyMat, "uForm", this.form);
    setUniformNum(this.bodyMat, "uGone", this.gone);
  }

  setVitals(hpShare: number, qiShare: number, defeated = false): void {
    const hp = clamp01(hpShare);
    this.qiShare = clamp01(qiShare);
    this.defeated = defeated;
    this.damageShare = 1 - hp;
    setUniformNum(this.bodyMat, "uDamageShare", this.damageShare);
    const settleSmooth = this.defeatSettle * this.defeatSettle * (3 - 2 * this.defeatSettle);
    if (this.isTwoPhase()) {
      const formVal = hp <= 0.50 ? 1 : clamp01((0.68 - hp) / 0.18);
      this.setPhaseForm(formVal, defeated ? 0.55 * settleSmooth : 0);
    } else {
      this.setPhaseForm(1, defeated ? 0.45 * settleSmooth : 0);
    }
    this.applyEffectivePower();
    this.applyMotionUniforms();
  }

  setDefeatSettle(settle01: number): void {
    this.defeatSettle = clamp01(settle01);
  }

  setStageMetrics(metrics: LivingStageMetrics): void {
    this.metrics = metrics;
    this.recomputeLayout();
  }

  setRealTime(realT: number): void {
    this.realTime = Math.max(0, realT);
    const effT = this.reducedMotion ? 0 : this.realTime;
    setUniformNum(this.bodyMat, "uTime", effT);
    setUniformNum(this.motes?.mat ?? null, "uTime", effT + 20);
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.applyElementUniforms();
  }

  setReducedMotion(flag: boolean): void {
    if (this.reducedMotion === flag) return;
    this.reducedMotion = flag;
    this.applyMotionUniforms();
    this.setRealTime(this.realTime);
  }

  isTwoPhase(): boolean {
    return this.entry.storm_tex !== null;
  }

  getPhaseForm(): number { return this.form; }
  getDamageShare(): number { return this.damageShare; }
  getGone(): number { return this.gone; }

  anchor(a: FighterAnchorName): Vec2 {
    switch (a) {
      case "head": return this.socketWorld("head");
      case "hand": return this.socketWorld("hand");
      case "chest": return this.socketWorld("chest");
      case "feet": return this.socketWorld("ground");
    }
  }

  socketWorld(name: string): Vec2 {
    const key = name.trim().toLowerCase();
    const tallW = this.getTallWorld();
    const shiftWorldX = this.shiftPxX * this.metrics.stageScale * this.metrics.worldPerPx;
    if (key === "ground") return { x: this.metrics.footX + shiftWorldX, y: this.metrics.groundY };
    if (key === "above") {
      const h = this.socketWorld("head");
      return { x: h.x, y: h.y + 0.20 * tallW };
    }
    if (key === "back") {
      const c = this.socketWorld("chest");
      return { x: c.x - this.toward * 0.26 * tallW, y: c.y + 0.05 * tallW };
    }
    if (key === "outline" || key === "loose") {
      return { x: this.quadLeft + this.quadW * 0.5, y: this.quadTop - this.quadH * 0.5 };
    }
    const resolved = resolveSocketFallbackKey(key, (k) => this.hasSocket(k));
    const pt = this.entry.sockets[resolved] ?? DEFAULT_BOSS_SOCKETS[resolved] ?? DEFAULT_BOSS_SOCKETS["chest"]!;
    return this.fromPictureWorld({ x: pt[0], y: pt[1] });
  }

  hasSocket(name: string): boolean {
    return name.trim().toLowerCase() in this.entry.sockets;
  }

  fromPictureWorld(picPoint: Vec2): Vec2 {
    const uv = solveBossPictureUv(picPoint, {
      w: this.entry.w,
      h: this.entry.h,
      toward: this.toward,
      lean: this.lean,
      hurt: this.hurt,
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

  outlineTexture(): THREE.Texture | null { return null; }
  looseTexture(): THREE.Texture | null { return null; }
  weaponTexture(): THREE.Texture | null { return null; }
  getWeaponMeta(): WeaponPieceEntry | null { return null; }
  isBodyLoaded(): boolean { return this.bodyLoaded; }
  didLoadFail(): boolean { return this.bodyLoadFailed; }
  isChibi(): boolean { return false; }
  isBoss(): boolean { return true; }
  getSideIndex(): 0 | 1 { return this.sideIdx; }
  getToward(): 1 | -1 { return this.toward; }
  /** Standing height above ground in stage px: `design_height`, capped to what fits under the stage top. */
  getTallPx(): number {
    const designPx = this.entry.design_height * this.metrics.stageScale;
    const { topY, groundY, worldPerPx } = this.metrics;
    if (topY === undefined || topY <= groundY) return designPx;
    return Math.min(designPx, ((topY - groundY) * BOSS_MAX_HEADROOM_FILL) / worldPerPx);
  }
  getHeadroomPx(): number | undefined { return stageHeadroomPx(this.metrics); }
  getTallWorld(): number { return this.getTallPx() * this.metrics.worldPerPx; }
  getWorldPerPx(): number { return this.metrics.worldPerPx; }
  getCameraDist(): number | undefined { return this.metrics.cameraDist; }
  getPictureScaleWorld(): number {
    return (this.getTallPx() / Math.max(this.entry.pic_h, 1)) * this.metrics.worldPerPx;
  }

  dispose(): void {
    this.disposed = true;
    this.bodyLoaded = false;
    this.bodyLoadFailed = false;
    this.loadToken += 1;
    this.group.clear();
    this.bodyMesh = null;
    this.bodyMat = null;
    this.motes = null;
  }

  private recomputeLayout(): void {
    const e = this.entry;
    // Scale by HEIGHT: these are 2:3 portraits, so a width-derived scale overshot the stage top by ~120 px (RC24-032).
    const kWorld = (this.getTallPx() / Math.max(e.h * BOSS_GROUND_ROW, 1)) * this.metrics.worldPerPx;
    const shiftWorldX = this.shiftPxX * this.metrics.stageScale * this.metrics.worldPerPx;
    const shiftWorldY = this.shiftPxY * this.metrics.stageScale * this.metrics.worldPerPx;

    this.quadW = e.w * kWorld;
    this.quadH = e.h * kWorld;
    this.quadLeft = this.metrics.footX - this.quadW * 0.5 + shiftWorldX;
    this.quadTop = this.metrics.groundY + this.quadH * BOSS_GROUND_ROW - shiftWorldY;

    if (this.bodyMesh !== null) {
      this.bodyMesh.position.set(this.quadLeft + this.quadW * 0.5, this.quadTop - this.quadH * 0.5, 0.25);
      this.bodyMesh.scale.set(this.quadW, this.quadH, 1);
    }
    if (this.motes !== null) {
      const z = this.motes.mesh.position.z;
      const k = perspectiveScale(this.metrics.cameraDist, z);
      this.motes.mesh.position.set(this.metrics.footX * k, this.metrics.groundY * k, z);
      setUniformNum(this.motes.mat, "uWorldPerPx", this.metrics.stageScale * this.metrics.worldPerPx * k);
    }
  }

  private applyElementUniforms(): void {
    const ramp = getLivingElementRamp(this.element, this.colorblind);
    setUniformVec3(this.bodyMat, "uAccentColor", ramp.mid);
    if (this.motes !== null) {
      setUniformNum(this.motes.mat, "uMoteMode", ramp.moteMode);
      setUniformVec3(this.motes.mat, "uColorPrimary", ramp.mid);
      setUniformVec3(this.motes.mat, "uColorBright", ramp.bright);
      setUniformVec3(this.motes.mat, "uColorAccent", ramp.dark);
    }
  }

  private applyMotionUniforms(): void {
    setUniformNum(this.bodyMat, "uSway", this.reducedMotion ? 0 : 1);
    if (this.motes !== null) {
      this.motes.mesh.visible = this.bodyLoaded && !this.reducedMotion && !this.defeated;
    }
  }

  private applyEffectivePower(): void {
    const effPower = !this.bodyLoaded || this.defeated ? 0 : this.power * (0.35 + 0.65 * this.qiShare);
    setUniformNum(this.bodyMat, "uPower", effPower);
    if (this.motes !== null) {
      setUniformNum(this.motes.mat, "uPower", effPower);
      setUniformNum(this.motes.mat, "uOpacity", !this.bodyLoaded || this.reducedMotion || this.defeated ? 0 : 0.45 + 0.55 * this.qiShare);
    }
  }
}
