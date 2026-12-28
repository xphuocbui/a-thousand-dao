/**
 * 4-method `FighterVisual` abstraction (Blueprint §4.2) and P4a portrait-card implementation.
 *
 * P4a renders REAL painted Song-Ming cultivator portraits (zero black silhouettes!) framed in
 * ornate realm-matched brass/rosewood borders (`frame_portrait_realm_{0..4}.png`) layered with
 * `vfx_portrait_juice` GLSL rim & directional impact glints, lunge/recoil/hitstop motion,
 * and KO shatter break-apart.
 *
 * Colour: every shader here computes on sRGB-encoded values (as v1 did) and writes them unconverted,
 * so all textures are tagged `NoColorSpace`; an sRGB tag would make the GPU darken the art.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  DEFEATED_BORDER_RGB,
  PORTRAIT_CARD_H,
  PORTRAIT_CARD_W,
  SIDE_A_ACCENT_RGB,
  SIDE_B_ACCENT_RGB,
  getRealmFrameAperture,
} from "./fight_stage_layout.js";
import { SEMANTIC_RGB, resolveElementPalette, rgbToCss } from "./palette.js";
import {
  resolveFighterPortraitCandidates,
  resolvePortraitFrameUrl,
} from "./portrait_resolver.js";
import { FIGHT_QUAD_VERT } from "./shaders/common.js";
import { VFX_PORTRAIT_JUICE_FRAG } from "./shaders/backdrop_and_ui.js";
import { loadImageCached } from "./vfx_recipes_loader.js";

import type {
  FormationFigureDef,
  FormationLinkDef,
  FormationNodeDef,
} from "./living/formation_ring_fx.js";

/** Semantic body anchor keys consumed by all VFX beats and projectiles. */
export type FighterAnchorName = "head" | "hand" | "chest" | "feet";

/** 2D world-space coordinate on the Duel Scroll plane (`z = 0`). */
export interface Vec2 {
  readonly x: number;
  readonly y: number;
}

/** Input fighter look contract independent of `WorldDb`. */
export interface FighterLook {
  readonly side: "A" | "B";
  readonly name: string;
  readonly realmIndex: number;
  readonly element: string;
  readonly portraitPath: string | null;
  readonly entityId?: string | null | undefined;
  readonly kind?: "cultivator" | "beast" | "insect" | "tribulation" | undefined;
  readonly family?: string | null | undefined;
  readonly phase?: 1 | 2 | undefined;
  readonly castKey?: string | null | undefined;
  readonly gender?: string | null | undefined;
  readonly isBeast?: boolean | undefined;
  readonly species?: string | null | undefined;
  readonly bossId?: string | null | undefined;
  readonly isTribulation?: boolean | undefined;
  readonly isPlayer?: boolean | undefined;
  readonly fighterPreset?: string | null | undefined;
  readonly weaponType?: string | null | undefined;
  readonly rootElements?: readonly string[] | undefined;
  readonly wardStyleHint?: string | null | undefined;
  readonly formationNodes?: readonly FormationNodeDef[] | undefined;
  readonly formationLinks?: readonly FormationLinkDef[] | undefined;
  readonly formationFigures?: readonly FormationFigureDef[] | undefined;
}

/** Pose state sampled scrub-exactly at normalized progress `t01`. */
export type FighterPoseKind =
  | "idle"
  | "windup"
  | "cast"
  | "lunge"
  | "recoil"
  | "guard"
  | "channel"
  | "ko"
  | "victory";

export interface Pose {
  readonly kind: FighterPoseKind;
  readonly facing: 1 | -1;
  readonly element: string;
  readonly impactSide: -1 | 0 | 1;
  readonly rimStrength: number;
  readonly flashAmount: number;
  readonly hitstop: boolean;
  readonly reducedMotion: boolean;
  readonly elapsedSeconds: number;
}

/**
 * Exact 4-method `FighterVisual` contract (Blueprint §4.2).
 * Post-cutover P4b painted living fighters drop in without touching VFX or timeline code.
 */
export interface FighterVisual {
  load(art: FighterLook, scope: ResourceScope): Promise<void>;
  pose(p: Pose, t01: number): void;
  anchor(a: FighterAnchorName): Vec2;
  dispose(): void;
}

export { PORTRAIT_CARD_H, PORTRAIT_CARD_W };
const CARD_ASPECT = PORTRAIT_CARD_W / PORTRAIT_CARD_H;

function createUnitQuad(scope: ResourceScope, w: number, h: number): THREE.BufferGeometry {
  const geom = scope.createBufferGeometry();
  const hw = w * 0.5;
  const hh = h * 0.5;
  geom.setAttribute(
    "position",
    new THREE.BufferAttribute(new Float32Array([-hw, -hh, 0, hw, -hh, 0, hw, hh, 0, -hw, hh, 0]), 3),
  );
  geom.setAttribute("uv", new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2));
  geom.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));
  return geom;
}

/**
 * Warm painted Song-Ming silk-and-brass backing card shown strictly for the brief moment
 * before the real `.webp` portrait finishes decoding (never a black silhouette!).
 */
function buildWarmBackingCanvas(art: FighterLook): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  canvas.width = 256;
  canvas.height = 340;
  const ctx = canvas.getContext("2d");
  if (ctx === null) {
    return canvas;
  }
  const pal = resolveElementPalette(art.element);
  const bg = ctx.createLinearGradient(0, 0, 0, canvas.height);
  bg.addColorStop(0, rgbToCss(pal.mid, 0.58));
  bg.addColorStop(0.55, rgbToCss(SEMANTIC_RGB.rosewood, 0.94));
  bg.addColorStop(1, rgbToCss(SEMANTIC_RGB.recess, 0.98));
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  const glow = ctx.createRadialGradient(128, 128, 12, 128, 128, 148);
  glow.addColorStop(0, rgbToCss(pal.core, 0.45));
  glow.addColorStop(0.6, rgbToCss(pal.mid, 0.22));
  glow.addColorStop(1, rgbToCss(SEMANTIC_RGB.recess, 0));
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  ctx.strokeStyle = rgbToCss(SEMANTIC_RGB.brass, 0.85);
  ctx.lineWidth = 4;
  ctx.strokeRect(8, 8, canvas.width - 16, canvas.height - 16);

  ctx.fillStyle = rgbToCss(SEMANTIC_RGB.parchment, 0.85);
  ctx.font = "600 18px Georgia, serif";
  ctx.textAlign = "center";
  ctx.fillText(art.name.slice(0, 16), 128, 178);
  return canvas;
}

const PORTRAIT_QUAD_VERT = /* glsl */ `
  varying vec2 vUv;
  void main() {
    vUv = uv;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

const PORTRAIT_CARD_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform float uShatter;
  uniform float uOpacity;
  uniform float uTintFlash;
  uniform float uImgAspect;
  uniform float uCardAspect;
  uniform float uDefeated;
  uniform vec3 uAccent;
  uniform vec4 uAperture;
  varying vec2 vUv;

  float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
  }

  void main() {
    vec2 cell = floor(vUv * vec2(6.0, 8.0));
    float rnd = hash21(cell);
    vec2 drift = (vec2(rnd - 0.5, hash21(cell + 7.3) - 0.25)) * uShatter * 0.20;

    // Cover-crop UV anchored near upper head/eyes (y=0.82 in bottom-up Three.js UV).
    vec2 uv = vUv - drift;
    float ratio = max(uCardAspect, 0.2) / max(uImgAspect, 0.2);
    if (ratio > 1.0) {
      uv.y = (uv.y - 0.82) / ratio + 0.82;
    } else {
      uv.x = (uv.x - 0.5) * ratio + 0.5;
    }
    // Hoist texture sample above non-uniform per-shard discard for GLSL ES 3.00 derivative safety (RC7B-P3-03).
    vec4 tex = texture2D(uTexture, clamp(uv, vec2(0.0), vec2(1.0)));
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) discard;
    float fade = mix(1.0, 0.72, smoothstep(0.25 + rnd * 0.35, 0.95 + rnd * 0.05, uShatter));
    float desat = clamp(uShatter * 0.45 + uDefeated * 0.38, 0.0, 0.72);
    float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
    vec3 col = mix(tex.rgb, vec3(lum), desat);
    // Match v1 defeated tint (0.55, 0.48, 0.46) while preserving painted face detail.
    col = mix(col, col * vec3(0.55, 0.48, 0.46), clamp(uDefeated * 0.85, 0.0, 0.85));
    col = mix(col, uAccent, clamp(uTintFlash * 0.32, 0.0, 0.42));

    // Exact per-realm aperture inset (illustrated.gd:32-38, top-down [l, t, r, b] -> bottom-up vUv.y).
    float apL = uAperture.x;
    float apR = uAperture.z;
    float apBot = 1.0 - uAperture.w;
    float apTop = 1.0 - uAperture.y;
    float feather = 0.012;
    float inset = smoothstep(apL - feather, apL + feather, vUv.x)
      * smoothstep(1.0 - apR - feather, 1.0 - apR + feather, 1.0 - vUv.x)
      * smoothstep(apBot - feather, apBot + feather, vUv.y)
      * smoothstep(1.0 - apTop - feather, 1.0 - apTop + feather, 1.0 - vUv.y);
    gl_FragColor = vec4(col, tex.a * fade * uOpacity * inset);
  }
`;

const FRAME_OVERLAY_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform float uHasFrame;
  uniform float uOpacity;
  uniform float uDefeated;
  uniform vec3 uBrass;
  uniform vec3 uDefeatedRim;
  uniform vec3 uSideAccent;
  varying vec2 vUv;

  void main() {
    float accentMask = (1.0 - smoothstep(0.0, 0.012, vUv.y)) * step(0.04, vUv.x) * step(vUv.x, 0.96);
    if (uHasFrame > 0.5) {
      // Uploaded premultiplied: the PNG border texels are transparent BLACK, so filtering straight
      // alpha would bleed that black into the rail edge. Undo the multiply after filtering.
      vec4 tex = texture2D(uTexture, vUv);
      vec3 art = min(tex.rgb / max(tex.a, 0.0039), vec3(1.0));
      vec3 col = mix(art, mix(art, uDefeatedRim, 0.58), uDefeated);
      vec3 accentCol = mix(uSideAccent, uDefeatedRim, uDefeated);
      col = mix(col, accentCol, accentMask * 0.88);
      float outA = max(tex.a, accentMask * 0.92);
      gl_FragColor = vec4(col, outA * uOpacity);
    } else {
      float dx = min(vUv.x, 1.0 - vUv.x);
      float dy = min(vUv.y, 1.0 - vUv.y);
      float border = 1.0 - smoothstep(0.022, 0.034, min(dx, dy));
      vec3 col = mix(uBrass, uDefeatedRim, uDefeated);
      col = mix(col, mix(uSideAccent, uDefeatedRim, uDefeated), accentMask * 0.88);
      gl_FragColor = vec4(col, max(border, accentMask * 0.92) * uOpacity);
    }
  }
`;

/**
 * P4a `FighterVisual` rendering real painted portrait cards with ornate Song-Ming realm frames,
 * `vfx_portrait_juice` GLSL rims, lunge/recoil/hitstop physics, and KO shatter break-apart.
 */
export class PortraitCardVisual implements FighterVisual {
  readonly group = new THREE.Group();
  private basePos: Vec2;
  private baseScale = 1;
  private cardMat: THREE.ShaderMaterial | null = null;
  private frameMat: THREE.ShaderMaterial | null = null;
  private rimMat: THREE.ShaderMaterial | null = null;
  private rimMesh: THREE.Mesh | null = null;
  private readonly portraits = new Map<string, { readonly tex: THREE.Texture; readonly aspect: number }>();
  private offsetX = 0;
  private offsetY = 0;
  private scaleCur = 1;
  private facing: 1 | -1 = 1;
  private disposed = false;
  private loadToken = 0;
  private portraitToken = 0;

  constructor(basePos: Vec2, zOrder = 1.0) {
    this.basePos = basePos;
    this.group.position.set(basePos.x, basePos.y, zOrder);
  }

  /** Repositions anchor smoothly when viewport aspect changes (e.g. 720p wide strip vs 1080p). */
  setBaseLayout(pos: Vec2, baseScale = 1): void {
    this.basePos = pos;
    this.baseScale = baseScale;
    this.group.position.set(pos.x + this.offsetX, pos.y + this.offsetY, this.group.position.z);
    this.group.scale.setScalar(this.scaleCur * this.baseScale);
  }

  getBaseLayout(): { readonly pos: Vec2; readonly scale: number } {
    return { pos: this.basePos, scale: this.baseScale };
  }

  async load(art: FighterLook, scope: ResourceScope): Promise<void> {
    this.disposed = false;
    this.loadToken += 1;
    const token = this.loadToken;
    this.facing = art.side === "A" ? 1 : -1;
    this.portraits.clear();

    const pal = resolveElementPalette(art.element);
    let backingTex: THREE.Texture;
    if (typeof document !== "undefined") {
      backingTex = scope.createTexture();
      backingTex.image = buildWarmBackingCanvas(art);
    } else {
      backingTex = scope.createDataTexture(
        new Uint8Array([40, 28, 22, 255]),
        1,
        1,
        THREE.RGBAFormat,
        THREE.UnsignedByteType,
      );
    }
    backingTex.colorSpace = THREE.NoColorSpace;
    backingTex.needsUpdate = true;

    const aperture = getRealmFrameAperture(art.realmIndex);
    const sideAccentRgb = art.side === "A" ? SIDE_A_ACCENT_RGB : SIDE_B_ACCENT_RGB;
    const cardGeom = createUnitQuad(scope, PORTRAIT_CARD_W, PORTRAIT_CARD_H);
    const cardMat = scope.createShaderMaterial({
      vertexShader: PORTRAIT_QUAD_VERT,
      fragmentShader: PORTRAIT_CARD_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uTexture: { value: backingTex },
        uShatter: { value: 0 },
        uOpacity: { value: 1 },
        uTintFlash: { value: 0 },
        uImgAspect: { value: 256 / 340 },
        uCardAspect: { value: CARD_ASPECT },
        uDefeated: { value: 0 },
        uAccent: { value: new THREE.Vector3(pal.core[0], pal.core[1], pal.core[2]) },
        uAperture: { value: new THREE.Vector4(aperture[0], aperture[1], aperture[2], aperture[3]) },
      },
    });
    const cardMesh = new THREE.Mesh(cardGeom, cardMat);
    cardMesh.position.z = 0;
    cardMesh.renderOrder = 6;
    this.cardMat = cardMat;
    this.group.add(cardMesh);

    const frameGeom = createUnitQuad(scope, PORTRAIT_CARD_W * 1.03, PORTRAIT_CARD_H * 1.03);
    const frameMat = scope.createShaderMaterial({
      vertexShader: PORTRAIT_QUAD_VERT,
      fragmentShader: FRAME_OVERLAY_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uTexture: { value: backingTex },
        uHasFrame: { value: 0 },
        uOpacity: { value: 1 },
        uDefeated: { value: 0 },
        uBrass: { value: new THREE.Vector3(...SEMANTIC_RGB.brass) },
        uDefeatedRim: { value: new THREE.Vector3(...DEFEATED_BORDER_RGB) },
        uSideAccent: { value: new THREE.Vector3(...sideAccentRgb) },
      },
    });
    const frameMesh = new THREE.Mesh(frameGeom, frameMat);
    frameMesh.position.z = 0.03;
    frameMesh.renderOrder = 7;
    this.frameMat = frameMat;
    this.group.add(frameMesh);

    const rimGeom = createUnitQuad(scope, PORTRAIT_CARD_W, PORTRAIT_CARD_H);
    const rimMat = scope.createShaderMaterial({
      vertexShader: FIGHT_QUAD_VERT,
      fragmentShader: VFX_PORTRAIT_JUICE_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uTime: { value: 0 },
        uRimColor: { value: new THREE.Vector3(pal.mid[0], pal.mid[1], pal.mid[2]) },
        uRimStrength: { value: 0 },
        uFlashColor: { value: new THREE.Vector3(pal.core[0], pal.core[1], pal.core[2]) },
        uFlashAmount: { value: 0 },
        uImpactSide: { value: 0 },
        uReducedMotion: { value: 0 },
        uModAlpha: { value: 1 },
      },
    });
    const rimMesh = new THREE.Mesh(rimGeom, rimMat);
    rimMesh.position.z = 0.05;
    rimMesh.renderOrder = 8;
    rimMesh.visible = false;
    this.rimMat = rimMat;
    this.rimMesh = rimMesh;
    this.group.add(rimMesh);

    // Load ornate realm portrait frame + real painted portrait in parallel.
    if (typeof Image !== "function") return;
    const frameUrl = resolvePortraitFrameUrl(art.realmIndex);
    const frameTask = loadImageCached(frameUrl).then((img) => {
      if (this.disposed || this.loadToken !== token || img === null) {
        return;
      }
      const frameTex = scope.createTexture();
      frameTex.image = img;
      frameTex.colorSpace = THREE.NoColorSpace;
      frameTex.premultiplyAlpha = true;
      frameTex.needsUpdate = true;
      if (this.frameMat !== null) {
        const uTex = this.frameMat.uniforms["uTexture"];
        const uHas = this.frameMat.uniforms["uHasFrame"];
        if (uTex !== undefined) uTex.value = frameTex;
        if (uHas !== undefined) uHas.value = 1;
      }
    });

    await Promise.all([frameTask, this.swapPortrait(art, scope)]);
  }

  /** Shows `art`'s portrait on the existing card (used on load and on tribulation phase change). */
  async swapPortrait(art: FighterLook, scope: ResourceScope): Promise<void> {
    if (typeof Image !== "function") return;
    this.portraitToken += 1;
    const token = this.portraitToken;
    const isCurrent = () => !this.disposed && this.portraitToken === token;
    for (const url of await resolveFighterPortraitCandidates(art)) {
      if (!isCurrent()) return;
      let entry = this.portraits.get(url);
      if (entry === undefined) {
        const img = await loadImageCached(url);
        if (!isCurrent()) return;
        if (img === null || img.naturalWidth <= 0 || img.naturalHeight <= 0) continue;
        const tex = scope.createTexture();
        tex.image = img;
        tex.colorSpace = THREE.NoColorSpace;
        tex.needsUpdate = true;
        entry = { tex, aspect: img.naturalWidth / img.naturalHeight };
        this.portraits.set(url, entry);
      }
      const uTex = this.cardMat?.uniforms["uTexture"];
      const uAsp = this.cardMat?.uniforms["uImgAspect"];
      if (uTex !== undefined) uTex.value = entry.tex;
      if (uAsp !== undefined) uAsp.value = entry.aspect;
      return;
    }
  }

  pose(p: Pose, t01: number): void {
    this.facing = p.facing;
    const t = Math.min(1, Math.max(0, t01));
    const motion = p.reducedMotion ? 0 : 1;
    let dx = 0;
    let dy = 0;
    let scale = 1;
    let rotZ = 0;
    let shatter = 0;
    const defeated = p.kind === "ko" ? 1 : 0;

    if (p.kind === "idle" || p.kind === "victory") {
      dy = Math.sin(p.elapsedSeconds * 1.9 + (p.facing > 0 ? 0 : 1.7)) * 0.05 * motion;
      if (p.kind === "victory") {
        scale = 1.02;
      }
    } else if (p.kind === "windup") {
      const e = Math.sin(t * Math.PI * 0.5);
      dx = -p.facing * 0.22 * e * motion;
      scale = 1 + 0.025 * e * motion;
    } else if (p.kind === "lunge") {
      const arc = Math.sin(t * Math.PI);
      dx = p.facing * 0.85 * arc * (p.reducedMotion ? 0.25 : 1);
      dy = 0.08 * arc * motion;
      rotZ = -p.facing * 0.028 * arc * motion;
      scale = 1 + 0.045 * arc * motion;
    } else if (p.kind === "cast" || p.kind === "channel") {
      const pulse = Math.sin(t * Math.PI);
      dx = p.facing * 0.14 * pulse * motion;
      dy = 0.05 * pulse * motion;
      scale = 1 + 0.03 * pulse * motion;
    } else if (p.kind === "recoil") {
      const kick = Math.sin(t * Math.PI);
      dx = -p.facing * 0.36 * kick * (p.reducedMotion ? 0.2 : 1);
      rotZ = p.facing * 0.025 * kick * motion;
      scale = 1 - 0.02 * kick * motion;
    } else if (p.kind === "guard") {
      dx = -p.facing * 0.08 * motion;
      scale = 0.99;
    } else if (p.kind === "ko") {
      shatter = p.reducedMotion ? 0 : Math.min(0.45, t * 0.55);
      dy = -0.14 * shatter * motion;
      rotZ = -p.facing * 0.03 * shatter * motion;
      scale = 1 - 0.04 * shatter * motion;
    }

    if (p.hitstop && !p.reducedMotion) {
      dx += Math.sin(p.elapsedSeconds * 110) * 0.035;
    }

    this.offsetX = dx;
    this.offsetY = dy;
    this.scaleCur = scale;
    this.group.position.set(this.basePos.x + dx, this.basePos.y + dy, this.group.position.z);
    this.group.rotation.z = rotZ;
    this.group.scale.setScalar(scale * this.baseScale);

    const pal = resolveElementPalette(p.element);
    const effFlash = p.reducedMotion ? 0 : p.flashAmount;
    if (this.cardMat !== null) {
      const uShatter = this.cardMat.uniforms["uShatter"];
      const uFlash = this.cardMat.uniforms["uTintFlash"];
      const uDef = this.cardMat.uniforms["uDefeated"];
      const uAccent = this.cardMat.uniforms["uAccent"];
      if (uShatter !== undefined) uShatter.value = shatter;
      if (uFlash !== undefined) uFlash.value = effFlash;
      if (uDef !== undefined) uDef.value = defeated;
      if (uAccent !== undefined) (uAccent.value as THREE.Vector3).set(pal.core[0], pal.core[1], pal.core[2]);
    }
    if (this.frameMat !== null) {
      const uDef = this.frameMat.uniforms["uDefeated"];
      if (uDef !== undefined) uDef.value = defeated;
    }
    if (this.rimMat !== null) {
      const uTime = this.rimMat.uniforms["uTime"];
      const uRimC = this.rimMat.uniforms["uRimColor"];
      const uRimS = this.rimMat.uniforms["uRimStrength"];
      const uFlashC = this.rimMat.uniforms["uFlashColor"];
      const uFlashA = this.rimMat.uniforms["uFlashAmount"];
      const uImp = this.rimMat.uniforms["uImpactSide"];
      const uRm = this.rimMat.uniforms["uReducedMotion"];
      if (uTime !== undefined) uTime.value = p.reducedMotion ? 0 : p.elapsedSeconds;
      if (uRimC !== undefined) (uRimC.value as THREE.Vector3).set(pal.mid[0], pal.mid[1], pal.mid[2]);
      const rim = defeated > 0.5 ? 0.25 : p.rimStrength;
      if (uRimS !== undefined) uRimS.value = rim;
      if (this.rimMesh !== null) this.rimMesh.visible = rim > 0 || effFlash > 0;
      if (uFlashC !== undefined) (uFlashC.value as THREE.Vector3).set(pal.core[0], pal.core[1], pal.core[2]);
      if (uFlashA !== undefined) uFlashA.value = effFlash;
      if (uImp !== undefined) uImp.value = p.impactSide;
      if (uRm !== undefined) uRm.value = p.reducedMotion ? 1 : 0;
    }
  }

  anchor(a: FighterAnchorName): Vec2 {
    const cx = this.basePos.x + this.offsetX;
    const cy = this.basePos.y + this.offsetY;
    const s = this.scaleCur * this.baseScale;
    switch (a) {
      case "head":
        return { x: cx, y: cy + PORTRAIT_CARD_H * 0.34 * s };
      case "hand":
        return { x: cx + this.facing * PORTRAIT_CARD_W * 0.44 * s, y: cy + PORTRAIT_CARD_H * 0.04 * s };
      case "chest":
        return { x: cx, y: cy + PORTRAIT_CARD_H * 0.05 * s };
      case "feet":
        return { x: cx, y: cy - PORTRAIT_CARD_H * 0.42 * s };
    }
  }

  dispose(): void {
    this.disposed = true;
    this.loadToken += 1;
    this.portraitToken += 1;
    this.portraits.clear();
    this.group.clear();
    this.cardMat = null;
    this.frameMat = null;
    this.rimMat = null;
    this.rimMesh = null;
  }
}
