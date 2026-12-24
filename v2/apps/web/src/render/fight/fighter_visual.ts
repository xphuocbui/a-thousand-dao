/**
 * 4-method `FighterVisual` abstraction (Blueprint §4.2) and P4a portrait-card implementation.
 *
 * P4a renders ornate Song-Ming portrait cards layered with `vfx_portrait_juice` GLSL rim &
 * directional impact glints, lunge/recoil/hitstop motion, and KO shatter break-apart.
 * Post-cutover P4b painted living fighters implement the exact same 4-method contract
 * so zero VFX or timeline edits are needed when swapping visuals.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { SEMANTIC_RGB, resolveElementPalette, rgbToCss } from "./palette.js";
import { FIGHT_QUAD_VERT } from "./shaders/common.js";
import { VFX_PORTRAIT_JUICE_FRAG } from "./shaders/backdrop_and_ui.js";
import { loadImageCached } from "./vfx_recipes_loader.js";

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

const CARD_W = 2.65;
const CARD_H = 3.55;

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

/** Builds a rich painted Song-Ming fallback portrait card canvas when no WebP portrait is present. */
function buildPortraitCardCanvas(art: FighterLook): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  canvas.width = 384;
  canvas.height = 512;
  const ctx = canvas.getContext("2d");
  if (ctx === null) {
    return canvas;
  }
  const pal = resolveElementPalette(art.element);
  const sideTint = art.side === "A" ? SEMANTIC_RGB.playerPaper : SEMANTIC_RGB.foePaper;

  // Deep lacquered silk ground gradient.
  const bg = ctx.createLinearGradient(0, 0, 0, canvas.height);
  bg.addColorStop(0, rgbToCss(pal.ink, 1));
  bg.addColorStop(0.5, rgbToCss(sideTint, 0.92));
  bg.addColorStop(1, rgbToCss(SEMANTIC_RGB.recess, 1));
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  // Subtle concentric halo aura behind the cultivator silhouette.
  const halo = ctx.createRadialGradient(192, 200, 18, 192, 200, 168);
  halo.addColorStop(0, rgbToCss(pal.core, 0.55));
  halo.addColorStop(0.45, rgbToCss(pal.mid, 0.34));
  halo.addColorStop(1, rgbToCss(pal.ink, 0));
  ctx.fillStyle = halo;
  ctx.beginPath();
  ctx.arc(192, 200, 168, 0, Math.PI * 2);
  ctx.fill();

  // Flowing Daoist ink silhouette (shoulders, robes, hairpin crown, sash).
  ctx.fillStyle = rgbToCss(SEMANTIC_RGB.recess, 0.92);
  ctx.beginPath();
  ctx.moveTo(64, 492);
  ctx.quadraticCurveTo(96, 300, 148, 250);
  ctx.quadraticCurveTo(192, 224, 236, 250);
  ctx.quadraticCurveTo(288, 300, 320, 492);
  ctx.closePath();
  ctx.fill();

  // Inner robe lapel highlight.
  ctx.strokeStyle = rgbToCss(pal.mid, 0.85);
  ctx.lineWidth = 5;
  ctx.beginPath();
  ctx.moveTo(154, 260);
  ctx.lineTo(192, 344);
  ctx.lineTo(230, 260);
  ctx.stroke();

  // Head + Daoist jade crown.
  ctx.fillStyle = rgbToCss(SEMANTIC_RGB.recess, 0.94);
  ctx.beginPath();
  ctx.ellipse(192, 184, 46, 56, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = rgbToCss(pal.core, 0.72);
  ctx.lineWidth = 2.5;
  ctx.stroke();

  ctx.fillStyle = rgbToCss(pal.mid, 0.92);
  ctx.fillRect(166, 120, 52, 12);
  ctx.beginPath();
  ctx.moveTo(148, 126);
  ctx.lineTo(236, 126);
  ctx.lineWidth = 3;
  ctx.strokeStyle = rgbToCss(pal.core, 0.9);
  ctx.stroke();

  // Double antique-brass scroll frame border.
  ctx.strokeStyle = rgbToCss(SEMANTIC_RGB.brass, 0.95);
  ctx.lineWidth = 8;
  ctx.strokeRect(8, 8, canvas.width - 16, canvas.height - 16);
  ctx.strokeStyle = rgbToCss(pal.core, 0.55);
  ctx.lineWidth = 2;
  ctx.strokeRect(18, 18, canvas.width - 36, canvas.height - 36);

  // Corner seal diamonds.
  for (const [cx, cy] of [[18, 18], [366, 18], [18, 494], [366, 494]] as const) {
    ctx.fillStyle = rgbToCss(SEMANTIC_RGB.brass, 0.95);
    ctx.beginPath();
    ctx.moveTo(cx, cy - 8);
    ctx.lineTo(cx + 8, cy);
    ctx.lineTo(cx, cy + 8);
    ctx.lineTo(cx - 8, cy);
    ctx.closePath();
    ctx.fill();
  }

  // Lower nameplate plaque with fighter name + realm index.
  ctx.fillStyle = rgbToCss(SEMANTIC_RGB.recess, 0.88);
  ctx.fillRect(28, 424, canvas.width - 56, 62);
  ctx.strokeStyle = rgbToCss(SEMANTIC_RGB.brass, 0.72);
  ctx.lineWidth = 1.5;
  ctx.strokeRect(28, 424, canvas.width - 56, 62);

  ctx.fillStyle = rgbToCss(SEMANTIC_RGB.parchment, 0.98);
  ctx.font = "600 22px Georgia, serif";
  ctx.textAlign = "center";
  ctx.fillText(art.name.slice(0, 18), 192, 452);

  ctx.fillStyle = rgbToCss(pal.core, 0.85);
  ctx.font = "500 14px Georgia, serif";
  ctx.fillText(`Realm ${art.realmIndex + 1} · ${art.element.toUpperCase()}`, 192, 474);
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
  uniform vec3 uAccent;
  varying vec2 vUv;

  float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
  }

  void main() {
    vec2 cell = floor(vUv * vec2(6.0, 8.0));
    float rnd = hash21(cell);
    vec2 drift = (vec2(rnd - 0.5, hash21(cell + 7.3) - 0.25)) * uShatter * 0.22;
    vec2 uv = vUv - drift;
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) discard;
    vec4 tex = texture2D(uTexture, uv);
    float fade = mix(1.0, 0.62, smoothstep(0.2 + rnd * 0.35, 0.9 + rnd * 0.1, uShatter));
    float desat = uShatter * 0.52;
    float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
    vec3 col = mix(tex.rgb, vec3(lum), desat);
    col = mix(col, uAccent, clamp(uTintFlash * 0.35, 0.0, 0.45));
    float edgeMask = smoothstep(0.0, 0.015, vUv.x) * smoothstep(0.0, 0.015, 1.0 - vUv.x)
      * smoothstep(0.0, 0.012, vUv.y) * smoothstep(0.0, 0.012, 1.0 - vUv.y);
    gl_FragColor = vec4(col, tex.a * fade * uOpacity * edgeMask);
  }
`;

function normalizePortraitUrl(raw: string | null): string | null {
  if (raw === null || raw.trim().length === 0) {
    return null;
  }
  const clean = raw.trim();
  if (clean.startsWith("res://assets/")) {
    return `/assets/${clean.slice("res://assets/".length)}`;
  }
  if (clean.startsWith("/assets/") || clean.startsWith("http")) {
    return clean;
  }
  if (clean.startsWith("portraits/")) {
    return `/assets/${clean}`;
  }
  return null;
}

/**
 * P4a `FighterVisual` rendering portrait cards with `vfx_portrait_juice` GLSL rims,
 * lunge/recoil/hitstop physics, and KO shatter break-apart.
 */
export class PortraitCardVisual implements FighterVisual {
  readonly group = new THREE.Group();
  private readonly basePos: Vec2;
  private cardMat: THREE.ShaderMaterial | null = null;
  private rimMat: THREE.ShaderMaterial | null = null;
  private offsetX = 0;
  private offsetY = 0;
  private scaleCur = 1;
  private facing: 1 | -1 = 1;
  private disposed = false;
  private loadToken = 0;

  constructor(basePos: Vec2, zOrder = 1.0) {
    this.basePos = basePos;
    this.group.position.set(basePos.x, basePos.y, zOrder);
  }

  async load(art: FighterLook, scope: ResourceScope): Promise<void> {
    this.disposed = false;
    this.loadToken += 1;
    const token = this.loadToken;
    this.facing = art.side === "A" ? 1 : -1;

    const pal = resolveElementPalette(art.element);
    const fallbackTex = scope.createTexture();
    fallbackTex.image = buildPortraitCardCanvas(art);
    fallbackTex.colorSpace = THREE.SRGBColorSpace;
    fallbackTex.needsUpdate = true;

    const cardGeom = createUnitQuad(scope, CARD_W, CARD_H);
    const cardMat = scope.createShaderMaterial({
      vertexShader: PORTRAIT_QUAD_VERT,
      fragmentShader: PORTRAIT_CARD_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uTexture: { value: fallbackTex },
        uShatter: { value: 0 },
        uOpacity: { value: 1 },
        uTintFlash: { value: 0 },
        uAccent: { value: new THREE.Vector3(pal.core[0], pal.core[1], pal.core[2]) },
      },
    });
    const cardMesh = new THREE.Mesh(cardGeom, cardMat);
    cardMesh.position.z = 0;
    cardMesh.renderOrder = 6;
    this.cardMat = cardMat;
    this.group.add(cardMesh);

    const rimGeom = createUnitQuad(scope, CARD_W * 1.04, CARD_H * 1.04);
    const rimMat = scope.createShaderMaterial({
      vertexShader: FIGHT_QUAD_VERT,
      fragmentShader: VFX_PORTRAIT_JUICE_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uTime: { value: 0 },
        uRimColor: { value: new THREE.Vector3(pal.mid[0], pal.mid[1], pal.mid[2]) },
        uRimStrength: { value: 0.45 },
        uFlashColor: { value: new THREE.Vector3(pal.core[0], pal.core[1], pal.core[2]) },
        uFlashAmount: { value: 0 },
        uImpactSide: { value: 0 },
        uReducedMotion: { value: 0 },
        uModAlpha: { value: 1 },
      },
    });
    const rimMesh = new THREE.Mesh(rimGeom, rimMat);
    rimMesh.position.z = 0.05;
    rimMesh.renderOrder = 7;
    this.rimMat = rimMat;
    this.group.add(rimMesh);

    const url = normalizePortraitUrl(art.portraitPath);
    if (url !== null) {
      const img = await loadImageCached(url);
      if (this.disposed || this.loadToken !== token || img === null) {
        return;
      }
      const portraitTex = scope.createTexture();
      portraitTex.image = img;
      portraitTex.colorSpace = THREE.SRGBColorSpace;
      portraitTex.needsUpdate = true;
      const uTex = this.cardMat?.uniforms["uTexture"];
      if (uTex !== undefined) {
        uTex.value = portraitTex;
      }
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

    if (p.kind === "idle" || p.kind === "victory") {
      dy = Math.sin(p.elapsedSeconds * 1.9 + (p.facing > 0 ? 0 : 1.7)) * 0.06 * motion;
      if (p.kind === "victory") {
        scale = 1.03;
      }
    } else if (p.kind === "windup") {
      const e = Math.sin(t * Math.PI * 0.5);
      dx = -p.facing * 0.24 * e * motion;
      scale = 1 + 0.025 * e * motion;
    } else if (p.kind === "lunge") {
      const arc = Math.sin(t * Math.PI);
      dx = p.facing * 0.92 * arc * (p.reducedMotion ? 0.25 : 1);
      dy = 0.09 * arc * motion;
      rotZ = -p.facing * 0.045 * arc * motion;
      scale = 1 + 0.05 * arc * motion;
    } else if (p.kind === "cast" || p.kind === "channel") {
      const pulse = Math.sin(t * Math.PI);
      dx = p.facing * 0.16 * pulse * motion;
      dy = 0.06 * pulse * motion;
      scale = 1 + 0.03 * pulse * motion;
    } else if (p.kind === "recoil") {
      const kick = Math.sin(t * Math.PI);
      dx = -p.facing * 0.42 * kick * (p.reducedMotion ? 0.2 : 1);
      rotZ = p.facing * 0.06 * kick * motion;
      scale = 1 - 0.025 * kick * motion;
    } else if (p.kind === "guard") {
      dx = -p.facing * 0.10 * motion;
      scale = 0.985;
    } else if (p.kind === "ko") {
      shatter = Math.min(1, t * 1.25);
      dy = -0.35 * shatter * motion;
      rotZ = -p.facing * 0.18 * shatter * motion;
      scale = 1 - 0.08 * shatter * motion;
    }

    if (p.hitstop && !p.reducedMotion) {
      dx += Math.sin(p.elapsedSeconds * 110) * 0.04;
    }

    this.offsetX = dx;
    this.offsetY = dy;
    this.scaleCur = scale;
    this.group.position.set(this.basePos.x + dx, this.basePos.y + dy, this.group.position.z);
    this.group.rotation.z = rotZ;
    this.group.scale.setScalar(scale);

    const pal = resolveElementPalette(p.element);
    if (this.cardMat !== null) {
      const uShatter = this.cardMat.uniforms["uShatter"];
      const uFlash = this.cardMat.uniforms["uTintFlash"];
      const uAccent = this.cardMat.uniforms["uAccent"];
      if (uShatter !== undefined) uShatter.value = shatter;
      if (uFlash !== undefined) uFlash.value = p.reducedMotion ? 0 : p.flashAmount;
      if (uAccent !== undefined) uAccent.value = new THREE.Vector3(pal.core[0], pal.core[1], pal.core[2]);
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
      if (uRimC !== undefined) uRimC.value = new THREE.Vector3(pal.mid[0], pal.mid[1], pal.mid[2]);
      if (uRimS !== undefined) uRimS.value = p.rimStrength;
      if (uFlashC !== undefined) uFlashC.value = new THREE.Vector3(pal.core[0], pal.core[1], pal.core[2]);
      if (uFlashA !== undefined) uFlashA.value = p.flashAmount;
      if (uImp !== undefined) uImp.value = p.impactSide;
      if (uRm !== undefined) uRm.value = p.reducedMotion ? 1 : 0;
    }
  }

  anchor(a: FighterAnchorName): Vec2 {
    const cx = this.basePos.x + this.offsetX;
    const cy = this.basePos.y + this.offsetY;
    const s = this.scaleCur;
    switch (a) {
      case "head":
        return { x: cx, y: cy + CARD_H * 0.34 * s };
      case "hand":
        return { x: cx + this.facing * CARD_W * 0.44 * s, y: cy + CARD_H * 0.04 * s };
      case "chest":
        return { x: cx, y: cy + CARD_H * 0.05 * s };
      case "feet":
        return { x: cx, y: cy - CARD_H * 0.42 * s };
    }
  }

  dispose(): void {
    this.disposed = true;
    this.loadToken += 1;
    this.group.clear();
    this.cardMat = null;
    this.rimMat = null;
  }
}
