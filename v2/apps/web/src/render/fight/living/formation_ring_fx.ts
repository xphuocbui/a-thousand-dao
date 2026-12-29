/**
 * D1 Floor-Projected Combat Formation Ring (`Trận Đồ`) mounted at the fighter's `ground` socket.
 *
 * Renders the `living_bagua` plate (`z = -0.30`, order `2`) and the diagram overlay (`z = -0.26`, order `3`),
 * both laid on the floor in perspective. The diagram is baked into a mask texture only when it changes;
 * spin, tint, node pulses, pillars and link orbs are uniforms, so a playing fight uploads no texture.
 */

import * as THREE from "three";
import { ResourceScope } from "../../resource_scope.js";
import type { Vec2 } from "../fighter_visual.js";
import {
  FORMATION_CANVAS_H,
  FORMATION_CANVAS_RADIUS,
  FORMATION_CANVAS_W,
  FORMATION_ELLIPSE_CY_RATIO,
} from "./formation_ring_draw.js";
import {
  FORMATION_MASK_EXTENT,
  FORMATION_MASK_PX,
  FORMATION_RING_SQUASH,
  bakeFormationMask,
  computeRingPerspective,
  diagramBakeKey,
  normalizeDiagram,
  ringQuadHalfExtents,
} from "./formation_ring_fx_bake.js";
import { clamp01, createLivingQuadGeometry, setUniformNum, setUniformVec3 } from "./living_gpu_helpers.js";
import {
  getLivingElementColor,
  getLivingElementRamp,
  normalizeLivingElement,
  type CanonicalElement,
} from "./living_palette.js";
import { perspectiveScale } from "./living_stage_helpers.js";
import { PORTRAIT_CARD_Z } from "../fight_stage_layout.js";
import {
  FORMATION_MAX_ORBS,
  FORMATION_MAX_PULSES,
  FORMATION_OVERLAY_FRAG,
} from "./shaders/formation_ring_shaders.js";
import { LIVING_PREMUL_BLEND, LIVING_QUAD_VERT } from "./shaders/living_fighter_shaders.js";
import { LIVING_BAGUA_FRAG } from "./shaders/living_fx_shaders.js";
import type { FighterSocketProvider } from "./socket_provider.js";

export { FORMATION_RING_SQUASH };
export const DEFAULT_FORMATION_RING_RADIUS = 135;
/** Radius of the bagua plate in ring radii, and the margin its shader fades out over. */
const PLATE_RADIUS = 1.48;
const PLATE_FADE = 1.02;
/** Overlay quad size in ring radii: room below for the near edge, above for the light pillars. */
const QUAD_W = FORMATION_CANVAS_W / FORMATION_CANVAS_RADIUS;
const QUAD_H = FORMATION_CANVAS_H / FORMATION_CANVAS_RADIUS;
/** Share of a link the orb's tail trails behind its head. */
const ORB_TRAIL = 0.21;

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
  /** `"adj"` only joins neighbours; energy orbs travel along every other link. */
  readonly kind?: "feed" | "adj";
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

/** A feed link in ring radii: quadratic Bezier `a -> ctl -> b`, fired by node `source`. */
interface RingLink {
  readonly source: number;
  readonly a: Vec2;
  readonly ctl: Vec2;
  readonly b: Vec2;
  readonly seconds: number;
}

/** Floor formation plate & diagram overlay; its GPU resources are released by `dispose()` or the parent scope. */
export class FormationRingFx {
  readonly group = new THREE.Group();
  private readonly scope: ResourceScope;
  private provider: FighterSocketProvider | null = null;
  private diagram: FormationDiagramData = {};
  private baseRadiusPx = DEFAULT_FORMATION_RING_RADIUS;
  private radiusPx = DEFAULT_FORMATION_RING_RADIUS;
  private element: CanonicalElement = "hoa";
  private colorblind = false;
  private reducedMotion = false;
  private combatT = 0;
  private realT = 0;
  private cameraDist: number | undefined;
  private fired: FormationFireEvent[] = [];

  private nodePos: Vec2[] = [];
  private links: RingLink[] = [];

  private readonly baguaMesh: THREE.Mesh;
  private readonly baguaMat: THREE.ShaderMaterial;
  private readonly overlayMesh: THREE.Mesh;
  private readonly overlayMat: THREE.ShaderMaterial;
  private readonly maskTex: THREE.Texture | null;
  private readonly canvas: HTMLCanvasElement | null;
  private readonly pulses = Array.from({ length: FORMATION_MAX_PULSES }, () => new THREE.Vector4());
  private readonly orbs = Array.from({ length: FORMATION_MAX_ORBS }, () => new THREE.Vector4());
  private bakeKey: string | null = null;
  private bakeCount = 0;
  private disposed = false;

  constructor(
    parentScope: ResourceScope,
    diagram: FormationDiagramData = {},
    radiusPx = DEFAULT_FORMATION_RING_RADIUS,
    element = "hoa",
    colorblind = false,
  ) {
    this.baseRadiusPx = Math.max(radiusPx, 24);
    this.radiusPx = this.baseRadiusPx;
    this.element = normalizeLivingElement(element);
    this.colorblind = colorblind;
    const scope = parentScope.own(new ResourceScope());
    this.scope = scope;

    const quad = createLivingQuadGeometry(scope, 1, 1);
    this.baguaMat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_QUAD_VERT,
      fragmentShader: LIVING_BAGUA_FRAG,
      uniforms: {
        uTime: { value: 0 },
        uPower: { value: 0.35 },
        uSpinScale: { value: 1 },
        uTint: { value: new THREE.Vector3() },
        uAccent: { value: new THREE.Vector3() },
        uOpacity: { value: 1 },
        uSquash: { value: FORMATION_RING_SQUASH },
        uPersp: { value: 0 },
        uPlateHalf: { value: new THREE.Vector2(1, 1) },
      },
    });
    this.baguaMesh = new THREE.Mesh(quad, this.baguaMat);
    this.baguaMesh.position.z = -0.30;
    this.baguaMesh.renderOrder = 2;

    if (typeof document !== "undefined") {
      this.canvas = document.createElement("canvas");
      this.canvas.width = FORMATION_MASK_PX;
      this.canvas.height = FORMATION_MASK_PX;
      const tex = scope.createTexture();
      tex.image = this.canvas;
      tex.colorSpace = THREE.NoColorSpace; // a coverage mask, not a picture
      tex.flipY = false;
      tex.minFilter = THREE.LinearMipmapLinearFilter;
      tex.magFilter = THREE.LinearFilter;
      tex.anisotropy = 8; // the floor squeezes the mask about 4:1
      this.maskTex = tex;
    } else {
      this.canvas = null;
      this.maskTex = null;
    }
    const canvas = this.canvas;
    scope.onDispose(() => {
      this.disposed = true; // also when only the parent scope is disposed
      if (canvas !== null) { canvas.width = 0; canvas.height = 0; }
    });

    this.overlayMat = scope.createShaderMaterial({
      ...LIVING_PREMUL_BLEND,
      vertexShader: LIVING_QUAD_VERT,
      fragmentShader: FORMATION_OVERLAY_FRAG,
      uniforms: {
        uMask: { value: this.maskTex },
        uQuad: { value: new THREE.Vector4(0.5, FORMATION_ELLIPSE_CY_RATIO, QUAD_W, QUAD_H) },
        uMaskExtent: { value: FORMATION_MASK_EXTENT },
        uSquash: { value: FORMATION_RING_SQUASH },
        uPersp: { value: 0 },
        uSpin: { value: 0 },
        uPower: { value: 0.35 },
        uOpacity: { value: 1 },
        uTint: { value: new THREE.Vector3() },
        uPulseCount: { value: 0 },
        uPulses: { value: this.pulses },
        uOrbCount: { value: 0 },
        uOrbs: { value: this.orbs },
      },
    });
    this.overlayMesh = new THREE.Mesh(quad, this.overlayMat);
    this.overlayMesh.position.z = -0.26;
    this.overlayMesh.renderOrder = 3;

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

  /** Swaps the diagram; bakes and uploads the mask once, and only if something drawn has changed. */
  setDiagram(diagram: FormationDiagramData): void {
    if (this.disposed) return;
    this.diagram = diagram;
    const norm = normalizeDiagram(diagram);
    const toUnit = (x: number, y: number): Vec2 =>
      ({ x: (x - norm.center.x) * norm.scale, y: (y - norm.center.y) * norm.scale });
    const nodes = diagram.nodes ?? [];
    this.nodePos = nodes.map((nd) => toUnit(nd.pos[0], nd.pos[1]));
    this.links = [];
    for (const l of diagram.links ?? []) {
      const source = l.a ?? l.from ?? 0;
      const na = nodes[source - 1];
      const nb = nodes[(l.b ?? l.to ?? 0) - 1];
      if (l.kind === "adj" || l.open === false || na === undefined || nb === undefined) continue;
      const bend = (l.bend ?? 0) * 0.5;
      const dx = nb.pos[0] - na.pos[0];
      const dy = nb.pos[1] - na.pos[1];
      this.links.push({
        source,
        a: toUnit(na.pos[0], na.pos[1]),
        ctl: toUnit((na.pos[0] + nb.pos[0]) * 0.5 - dy * bend, (na.pos[1] + nb.pos[1]) * 0.5 + dx * bend),
        b: toUnit(nb.pos[0], nb.pos[1]),
        seconds: Math.max(l.seconds ?? 0.6, 0.25),
      });
    }
    this.syncPulses();

    const key = diagramBakeKey(diagram);
    if (key === this.bakeKey || this.canvas === null || this.maskTex === null) {
      this.overlayMesh.visible = this.bakeCount > 0;
      return;
    }
    if (bakeFormationMask(this.canvas, diagram, norm)) {
      this.bakeKey = key;
      this.bakeCount += 1;
      this.maskTex.needsUpdate = true;
    }
    this.overlayMesh.visible = this.bakeCount > 0;
  }

  setElement(element: string, colorblind = this.colorblind): void {
    this.element = normalizeLivingElement(element);
    this.colorblind = colorblind;
    this.applyElementUniforms();
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.applyElementUniforms();
  }

  setReducedMotion(flag: boolean): void {
    if (this.reducedMotion === flag) return;
    this.reducedMotion = flag;
    setUniformNum(this.baguaMat, "uSpinScale", flag ? 0 : 1);
    setUniformNum(this.overlayMat, "uSpin", this.getSpinAngle());
  }

  setOpacity(opacity: number): void {
    const o = clamp01(opacity);
    setUniformNum(this.baguaMat, "uOpacity", o);
    setUniformNum(this.overlayMat, "uOpacity", o);
  }

  setFireEvents(events: readonly FormationFireEvent[]): void {
    this.fired = events.map((e) => ({ time: e.time, node: Math.max(1, Math.trunc(e.node)) }));
  }

  pulseNode(nodeIndex1Based: number, atTime: number): void {
    this.fired.push({ time: atTime, node: Math.max(1, Math.trunc(nodeIndex1Based)) });
  }

  clearPulses(): void { this.fired = []; }

  setTime(combatT: number, power = 0.35, realT = -1): void {
    this.combatT = combatT;
    this.realT = realT < 0 ? combatT : realT;
    const p = Number.isFinite(power) ? Math.min(1.5, Math.max(0, power)) : 0.35;
    this.syncLayout();
    setUniformNum(this.baguaMat, "uTime", this.reducedMotion ? 0 : this.realT);
    setUniformNum(this.baguaMat, "uPower", p);
    setUniformNum(this.overlayMat, "uSpin", this.getSpinAngle());
    setUniformNum(this.overlayMat, "uPower", p);
    this.syncPulses();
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
  getSpinAngle(): number { return this.reducedMotion ? 0 : (this.realT * 0.10) % (Math.PI * 2); }
  /** How many times the diagram mask was baked (and so uploaded). */
  getOverlayDrawCount(): number { return this.bakeCount; }
  getOverlayTextureColorSpace(): string | null { return this.maskTex?.colorSpace ?? null; }

  dispose(): void {
    this.group.clear();
    this.scope.dispose();
  }

  private applyElementUniforms(): void {
    const ramp = getLivingElementRamp(this.element, this.colorblind);
    setUniformVec3(this.baguaMat, "uTint", ramp.mid);
    setUniformVec3(this.baguaMat, "uAccent", ramp.bright);
    setUniformVec3(this.overlayMat, "uTint", getLivingElementColor(this.element, this.colorblind));
  }

  private syncLayout(): void {
    this.radiusPx = this.baseRadiusPx * (this.provider?.effectScale() ?? 1);
    const wpp = this.provider?.worldPerPx() ?? 1 / 60;
    const g = this.provider?.at("ground") ?? { x: 0, y: 0 };
    const dist = this.cameraDist ?? this.provider?.cameraDist();
    const radius = this.radiusPx * wpp;
    const view = computeRingPerspective(radius, dist === undefined ? undefined : dist - PORTRAIT_CARD_Z, FORMATION_RING_SQUASH);

    // The plate shader works in plate radii, so its perspective strength is per plate radius.
    const plateView = { squash: view.squash, persp: view.persp * PLATE_RADIUS };
    const half = ringQuadHalfExtents(PLATE_FADE, plateView);
    const kBagua = perspectiveScale(dist, -0.30) * radius * PLATE_RADIUS * 2;
    const kPos = perspectiveScale(dist, -0.30);
    this.baguaMesh.position.set(g.x * kPos, g.y * kPos, -0.30);
    this.baguaMesh.scale.set(half.x * kBagua, half.y * kBagua, 1);
    setUniformNum(this.baguaMat, "uSquash", plateView.squash);
    setUniformNum(this.baguaMat, "uPersp", plateView.persp);
    const plateHalf: unknown = this.baguaMat.uniforms["uPlateHalf"]?.value;
    if (plateHalf instanceof THREE.Vector2) plateHalf.set(half.x, half.y);

    const kOv = perspectiveScale(dist, -0.26);
    const ovH = QUAD_H * radius;
    const centerShiftY = (FORMATION_ELLIPSE_CY_RATIO - 0.5) * ovH;
    this.overlayMesh.position.set(g.x * kOv, (g.y + centerShiftY) * kOv, -0.26);
    this.overlayMesh.scale.set(QUAD_W * radius * kOv, ovH * kOv, 1);
    setUniformNum(this.overlayMat, "uSquash", view.squash);
    setUniformNum(this.overlayMat, "uPersp", view.persp);
  }

  /** Writes the lit nodes and travelling link orbs of the current combat time into the uniform arrays. */
  private syncPulses(): void {
    const nodes = this.diagram.nodes ?? [];
    let lit = 0;
    for (let i = 0; i < nodes.length && lit < this.pulses.length; i += 1) {
      if (nodes[i]!.open === false) continue;
      const strength = this.getNodeLitStrength(nodes[i]!.n ?? i + 1);
      if (strength <= 0.02) continue;
      const pos = this.nodePos[i]!;
      this.pulses[lit]!.set(pos.x, pos.y, strength, 0);
      lit += 1;
    }
    setUniformNum(this.overlayMat, "uPulseCount", lit);

    let orbs = 0;
    // Newest first, so a burst beyond the uniform budget drops the orbs closest to arriving.
    for (let e = this.fired.length - 1; e >= 0; e -= 1) {
      const ev = this.fired[e]!;
      for (const l of this.links) {
        if (l.source !== ev.node || orbs >= this.orbs.length) continue;
        const u = (this.combatT - ev.time) / l.seconds;
        if (u <= 0 || u >= 1) continue;
        const v = Math.max(0, u - ORB_TRAIL);
        this.orbs[orbs]!.set(
          bezier(l.a.x, l.ctl.x, l.b.x, u), bezier(l.a.y, l.ctl.y, l.b.y, u),
          bezier(l.a.x, l.ctl.x, l.b.x, v), bezier(l.a.y, l.ctl.y, l.b.y, v),
        );
        orbs += 1;
      }
    }
    setUniformNum(this.overlayMat, "uOrbCount", orbs);
  }
}

function bezier(a: number, ctl: number, b: number, u: number): number {
  const inv = 1 - u;
  return a * inv * inv + ctl * 2 * inv * u + b * u * u;
}
