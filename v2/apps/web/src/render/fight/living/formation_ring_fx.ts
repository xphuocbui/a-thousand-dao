/**
 * D1 Floor-Projected Combat Formation Ring (`Trận Đồ`) mounted at the fighter's `ground` socket.
 *
 * Renders the foreshortened (`SQUASH = 0.25`) `living_bagua` plate (`z = -0.30`, order `2`)
 * plus a pooled `512x384` `ResourceScope`-owned additive canvas overlay (`z = -0.26`, order `3`).
 */

import * as THREE from "three";
import type { ResourceScope } from "../../resource_scope.js";
import type { Vec2 } from "../fighter_visual.js";
import {
  FORMATION_CANVAS_H,
  FORMATION_CANVAS_RADIUS,
  FORMATION_CANVAS_W,
  FORMATION_ELLIPSE_CY_RATIO,
  drawFormationRingOverlay,
} from "./formation_ring_draw.js";
import { clamp01, createLivingQuadGeometry, setUniformNum, setUniformVec3 } from "./living_gpu_helpers.js";
import {
  getLivingElementColor,
  getLivingElementRamp,
  normalizeLivingElement,
  type CanonicalElement,
} from "./living_palette.js";
import { perspectiveScale } from "./living_stage_helpers.js";
import { LIVING_PREMUL_BLEND, LIVING_QUAD_VERT } from "./shaders/living_fighter_shaders.js";
import { LIVING_BAGUA_FRAG } from "./shaders/living_fx_shaders.js";
import type { FighterSocketProvider } from "./socket_provider.js";

export const FORMATION_RING_SQUASH = 0.25;
export const DEFAULT_FORMATION_RING_RADIUS = 135;

export interface FormationNodeDef {
  readonly n?: number;
  readonly pos: readonly [number, number];
  readonly polarity?: string;
  readonly open?: boolean;
  readonly slot?: number;
  readonly slotIndex?: number;
  readonly artId?: string;
}

export type FormationDiagramNode = FormationNodeDef;

export interface FormationLinkDef {
  readonly a?: number;
  readonly b?: number;
  readonly from?: number;
  readonly to?: number;
  readonly bend?: number;
  readonly seconds?: number;
  readonly open?: boolean;
}

export interface FormationFigureDef {
  readonly shape: string;
  readonly c?: readonly [number, number];
  readonly r?: number;
  readonly r0?: number;
  readonly r1?: number;
  readonly a0?: number;
  readonly a1?: number;
  readonly n?: number;
  readonly step?: number;
  readonly turns?: number;
  readonly amp?: number;
  readonly waves?: number;
  readonly from?: readonly [number, number];
  readonly to?: readonly [number, number];
  readonly points?: readonly (readonly [number, number])[];
  readonly closed?: boolean;
}

export interface FormationDiagramData {
  readonly nodes?: readonly FormationNodeDef[] | undefined;
  readonly links?: readonly FormationLinkDef[] | undefined;
  readonly figure?: readonly FormationFigureDef[] | undefined;
}

export interface FormationFireEvent {
  readonly time: number;
  readonly node: number;
}

/** Pure deterministic firing pulse intensity (`smoothstep(0, 0.10, dt) * exp(-max(dt - 0.10, 0) * 1.5)`). */
export function computeFormationPulseStrength(dt: number): number {
  if (dt < 0) return 0;
  const u = clamp01(dt / 0.10);
  const rise = u * u * (3 - 2 * u);
  return clamp01(rise * Math.exp(-Math.max(dt - 0.10, 0) * 1.5));
}

/** Floor formation plate & diagram overlay owned by `ResourceScope`. */
export class FormationRingFx {
  readonly group = new THREE.Group();
  private provider: FighterSocketProvider | null = null;
  private diagram: FormationDiagramData = {};
  private baseRadiusPx = DEFAULT_FORMATION_RING_RADIUS;
  private radiusPx = DEFAULT_FORMATION_RING_RADIUS;
  private element: CanonicalElement = "hoa";
  private colorblind = false;
  private reducedMotion = false;
  private combatT = 0;
  private realT = 0;
  private power = 0.35;
  private opacity = 1;
  private cameraDist: number | undefined;
  private fired: FormationFireEvent[] = [];

  private normCenter: Vec2 = { x: 0, y: 0 };
  private normScale = 1;

  private readonly baguaMesh: THREE.Mesh;
  private readonly baguaMat: THREE.ShaderMaterial;
  private readonly overlayMesh: THREE.Mesh;
  private readonly overlayMat: THREE.MeshBasicMaterial;
  private readonly overlayTex: THREE.Texture | null;
  private readonly ctx: CanvasRenderingContext2D | null;
  private lastDrawKey = "";
  private overlayDrawCount = 0;

  constructor(
    scope: ResourceScope,
    diagram: FormationDiagramData = {},
    radiusPx = DEFAULT_FORMATION_RING_RADIUS,
    element = "hoa",
    colorblind = false,
  ) {
    this.baseRadiusPx = Math.max(radiusPx, 24);
    this.radiusPx = this.baseRadiusPx;
    this.element = normalizeLivingElement(element);
    this.colorblind = colorblind;

    const quad = createLivingQuadGeometry(scope, 1, 1);
    this.baguaMat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_QUAD_VERT,
      fragmentShader: LIVING_BAGUA_FRAG,
      uniforms: {
        uTime: { value: 0 },
        uPower: { value: 0.35 },
        uSpinScale: { value: 1 },
        uTint: { value: new THREE.Vector3(0.87, 0.34, 0.18) },
        uAccent: { value: new THREE.Vector3(1.0, 0.88, 0.55) },
        uOpacity: { value: 1 },
      },
    });
    this.baguaMesh = new THREE.Mesh(quad, this.baguaMat);
    this.baguaMesh.position.z = -0.30;
    this.baguaMesh.renderOrder = 2;

    if (typeof document !== "undefined") {
      const c = document.createElement("canvas");
      c.width = FORMATION_CANVAS_W;
      c.height = FORMATION_CANVAS_H;
      this.ctx = c.getContext("2d");
      const tex = scope.createTexture();
      tex.image = c;
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.generateMipmaps = false;
      tex.minFilter = THREE.LinearFilter;
      tex.magFilter = THREE.LinearFilter;
      tex.needsUpdate = true;
      this.overlayTex = tex;
    } else {
      this.ctx = null;
      this.overlayTex = null;
    }

    this.overlayMat = scope.createMeshBasicMaterial({
      map: this.overlayTex,
      transparent: true,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
      opacity: 1,
    });
    this.overlayMesh = new THREE.Mesh(quad, this.overlayMat);
    this.overlayMesh.position.z = -0.26;
    this.overlayMesh.renderOrder = 3;
    this.overlayMesh.visible = this.ctx !== null;

    this.group.add(this.baguaMesh, this.overlayMesh);
    this.setDiagram(diagram);
    this.applyElementUniforms();
    this.syncLayout();
  }

  bindSocket(provider: FighterSocketProvider | null, baseRadiusPx = DEFAULT_FORMATION_RING_RADIUS): void {
    this.provider = provider;
    this.baseRadiusPx = Math.max(baseRadiusPx, 24);
    this.syncLayout();
  }

  setCameraDist(cameraDist: number | undefined): void {
    this.cameraDist = cameraDist;
    this.syncLayout();
  }

  setDiagram(diagram: FormationDiagramData): void {
    this.diagram = diagram;
    this.recomputeNormalization();
    this.lastDrawKey = "";
    this.redrawOverlay();
  }

  setElement(element: string, colorblind = this.colorblind): void {
    this.element = normalizeLivingElement(element);
    this.colorblind = colorblind;
    this.applyElementUniforms();
    this.lastDrawKey = "";
    this.redrawOverlay();
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.applyElementUniforms();
    this.lastDrawKey = "";
    this.redrawOverlay();
  }

  setReducedMotion(flag: boolean): void {
    if (this.reducedMotion === flag) return;
    this.reducedMotion = flag;
    setUniformNum(this.baguaMat, "uSpinScale", flag ? 0 : 1);
    this.lastDrawKey = "";
    this.redrawOverlay();
  }

  setOpacity(opacity: number): void {
    this.opacity = clamp01(opacity);
    setUniformNum(this.baguaMat, "uOpacity", this.opacity);
    this.overlayMat.opacity = this.opacity;
  }

  setFireEvents(events: readonly FormationFireEvent[]): void {
    if (events.length === this.fired.length) {
      let same = true;
      for (let i = 0; i < events.length; i += 1) {
        const prev = this.fired[i]!;
        const next = events[i]!;
        if (prev.time !== next.time || prev.node !== Math.max(1, Math.trunc(next.node))) {
          same = false;
          break;
        }
      }
      if (same) return;
    }
    this.fired = events.map((e) => ({ time: e.time, node: Math.max(1, Math.trunc(e.node)) }));
    this.lastDrawKey = "";
  }

  pulseNode(nodeIndex1Based: number, atTime: number): void {
    this.fired.push({ time: atTime, node: Math.max(1, Math.trunc(nodeIndex1Based)) });
    this.lastDrawKey = "";
  }

  clearPulses(): void {
    this.fired = [];
    this.lastDrawKey = "";
  }

  setTime(combatT: number, power = 0.35, realT = -1): void {
    this.combatT = combatT;
    this.realT = realT < 0 ? combatT : realT;
    this.power = Math.min(1.5, Math.max(0, power));
    this.syncLayout();
    setUniformNum(this.baguaMat, "uTime", this.reducedMotion ? 0 : this.realT);
    setUniformNum(this.baguaMat, "uPower", this.power);
    this.redrawOverlay();
  }

  getNodeLitStrength(nodeIndex1Based: number): number {
    let best = 0;
    for (const ev of this.fired) {
      if (ev.node === nodeIndex1Based && this.combatT >= ev.time) {
        best = Math.max(best, computeFormationPulseStrength(this.combatT - ev.time));
      }
    }
    return best;
  }

  getNodeCount(): number { return this.diagram.nodes?.length ?? 0; }
  getDiagramNodes(): readonly FormationNodeDef[] { return this.diagram.nodes ?? []; }
  getEffectiveRadius(): number { return this.radiusPx; }
  getSpinAngle(): number { return this.reducedMotion ? 0 : this.realT * 0.10; }
  getOverlayDrawCount(): number { return this.overlayDrawCount; }
  getOverlayTextureColorSpace(): string | null { return this.overlayTex?.colorSpace ?? null; }
  dispose(): void { this.group.clear(); }

  private applyElementUniforms(): void {
    const ramp = getLivingElementRamp(this.element, this.colorblind);
    setUniformVec3(this.baguaMat, "uTint", ramp.mid);
    setUniformVec3(this.baguaMat, "uAccent", ramp.bright);
  }

  private syncLayout(): void {
    const scaleMult = this.provider?.effectScale() ?? 1;
    this.radiusPx = this.baseRadiusPx * scaleMult;
    const wpp = this.provider?.worldPerPx() ?? 1 / 60;
    const g = this.provider?.at("ground") ?? { x: 0, y: 0 };
    const dist = this.cameraDist ?? this.provider?.cameraDist();

    const outerR = this.radiusPx * 1.48;
    const plateW = outerR * 2 * wpp;
    const plateH = outerR * 2 * FORMATION_RING_SQUASH * wpp;
    const kBagua = perspectiveScale(dist, -0.30);
    this.baguaMesh.position.set(g.x * kBagua, g.y * kBagua, -0.30);
    this.baguaMesh.scale.set(plateW * kBagua, plateH * kBagua, 1);

    const pxScale = this.radiusPx / FORMATION_CANVAS_RADIUS;
    const ovW = FORMATION_CANVAS_W * pxScale * wpp;
    const ovH = FORMATION_CANVAS_H * pxScale * wpp;
    const centerShiftY = (FORMATION_ELLIPSE_CY_RATIO - 0.5) * ovH;
    const kOv = perspectiveScale(dist, -0.26);
    this.overlayMesh.position.set(g.x * kOv, (g.y + centerShiftY) * kOv, -0.26);
    this.overlayMesh.scale.set(ovW * kOv, ovH * kOv, 1);
  }

  private recomputeNormalization(): void {
    const pts: Vec2[] = [];
    for (const nd of this.diagram.nodes ?? []) pts.push({ x: nd.pos[0], y: nd.pos[1] });
    for (const f of this.diagram.figure ?? []) {
      if (f.c !== undefined) {
        const r = f.r ?? f.r1 ?? 0;
        pts.push(
          { x: f.c[0] + r, y: f.c[1] }, { x: f.c[0] - r, y: f.c[1] },
          { x: f.c[0], y: f.c[1] + r }, { x: f.c[0], y: f.c[1] - r },
        );
      }
      if (f.from !== undefined) pts.push({ x: f.from[0], y: f.from[1] });
      if (f.to !== undefined) pts.push({ x: f.to[0], y: f.to[1] });
      if (f.points !== undefined) for (const p of f.points) pts.push({ x: p[0], y: p[1] });
    }
    if (pts.length === 0) {
      this.normCenter = { x: 0, y: 0 };
      this.normScale = 1;
      return;
    }
    let minX = pts[0]!.x; let maxX = pts[0]!.x; let minY = pts[0]!.y; let maxY = pts[0]!.y;
    for (const p of pts) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    const cx = (minX + maxX) * 0.5;
    const cy = (minY + maxY) * 0.5;
    let maxDist = 0;
    for (const p of pts) maxDist = Math.max(maxDist, Math.hypot(p.x - cx, p.y - cy));
    this.normCenter = { x: cx, y: cy };
    this.normScale = 1 / Math.max(maxDist, 1);
  }

  private readonly projectCanvas = (rawX: number, rawY: number, spin: number): Vec2 => {
    const nx = (rawX - this.normCenter.x) * this.normScale;
    const ny = (rawY - this.normCenter.y) * this.normScale;
    return this.projectUnitCanvas(nx, ny, spin);
  };

  private readonly projectUnitCanvas = (ux: number, uy: number, spin: number): Vec2 => {
    const cs = Math.cos(spin);
    const sn = Math.sin(spin);
    const rx = (ux * cs - uy * sn) * FORMATION_CANVAS_RADIUS;
    const ry = (ux * sn + uy * cs) * FORMATION_CANVAS_RADIUS * FORMATION_RING_SQUASH;
    return { x: FORMATION_CANVAS_W * 0.5 + rx, y: FORMATION_CANVAS_H * FORMATION_ELLIPSE_CY_RATIO + ry };
  };

  private hasActivePulseOrOrb(): boolean {
    if (this.fired.length === 0) return false;
    for (const ev of this.fired) {
      if (this.combatT >= ev.time && computeFormationPulseStrength(this.combatT - ev.time) > 0.005) {
        return true;
      }
    }
    for (const l of this.diagram.links ?? []) {
      if (l.open === false) continue;
      const ia = l.a ?? l.from ?? 0;
      const linkSecs = Math.max(l.seconds ?? 0.6, 0.25);
      for (const ev of this.fired) {
        if (ev.node !== ia) continue;
        const u = (this.combatT - ev.time) / linkSecs;
        if (u > 0 && u < 1) return true;
      }
    }
    return false;
  }

  private redrawOverlay(): void {
    if (this.ctx === null || this.overlayTex === null) return;
    const spin = this.getSpinAngle();
    const spinBucket = this.reducedMotion ? 0 : Math.round(spin * 200);
    const animBucket = this.hasActivePulseOrOrb() ? String(Math.round(this.combatT * 60)) : "idle";
    const key = `${spinBucket}|${animBucket}|${Math.round(this.power * 50)}|${this.element}|${this.colorblind ? 1 : 0}`;
    if (key === this.lastDrawKey) return;
    this.lastDrawKey = key;
    this.overlayDrawCount += 1;
    drawFormationRingOverlay({
      ctx: this.ctx,
      diagram: this.diagram,
      fired: this.fired,
      combatT: this.combatT,
      power: this.power,
      spin,
      tint: getLivingElementColor(this.element, this.colorblind),
      defaultRadiusPx: DEFAULT_FORMATION_RING_RADIUS,
      projectCanvas: this.projectCanvas,
      projectUnitCanvas: this.projectUnitCanvas,
      getNodeLit: (idx) => this.getNodeLitStrength(idx),
    });
    this.overlayTex.needsUpdate = true;
  }
}
