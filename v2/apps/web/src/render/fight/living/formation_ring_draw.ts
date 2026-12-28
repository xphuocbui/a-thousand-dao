/**
 * Canvas 2D drawing routines for `FormationRingFx` (diagram figures, outer graduated ring,
 * quadratic Bezier feed links with 7-bead traveling energy orbs, polarity-distinct node glyphs,
 * and `128px`-scaled luminous firing light pillars).
 */

import type { Vec2 } from "../fighter_visual.js";
import { clamp01 } from "./living_gpu_helpers.js";
import type {
  FormationDiagramData,
  FormationFigureDef,
  FormationFireEvent,
} from "./formation_ring_fx.js";

export const FORMATION_CANVAS_W = 512;
export const FORMATION_CANVAS_H = 384;
export const FORMATION_ELLIPSE_CY_RATIO = 0.74;
export const FORMATION_CANVAS_RADIUS = 160;
const TAU = Math.PI * 2;

export interface FormationOverlayDrawParams {
  readonly ctx: CanvasRenderingContext2D;
  readonly diagram: FormationDiagramData;
  readonly fired: readonly FormationFireEvent[];
  readonly combatT: number;
  readonly power: number;
  readonly spin: number;
  readonly tint: readonly [number, number, number];
  readonly defaultRadiusPx: number;
  readonly projectCanvas: (x: number, y: number, spin: number) => Vec2;
  readonly projectUnitCanvas: (ux: number, uy: number, spin: number) => Vec2;
  readonly getNodeLit: (nodeIdx1Based: number) => number;
}

function rgbaCss(rgb: readonly [number, number, number], a: number): string {
  const r = Math.round(clamp01(rgb[0]) * 255);
  const g = Math.round(clamp01(rgb[1]) * 255);
  const b = Math.round(clamp01(rgb[2]) * 255);
  return `rgba(${r},${g},${b},${clamp01(a).toFixed(3)})`;
}

function mixWhite(rgb: readonly [number, number, number], w: number): readonly [number, number, number] {
  return [rgb[0] + (1 - rgb[0]) * w, rgb[1] + (1 - rgb[1]) * w, rgb[2] + (1 - rgb[2]) * w];
}

/** Draws the entire formation diagram overlay onto its pooled `512x384` canvas. */
export function drawFormationRingOverlay(p: FormationOverlayDrawParams): void {
  const { ctx, diagram, fired, combatT, power, spin, tint, defaultRadiusPx, projectCanvas, projectUnitCanvas, getNodeLit } = p;
  ctx.clearRect(0, 0, FORMATION_CANVAS_W, FORMATION_CANVAS_H);
  const baseA = 0.24 + 0.48 * power;

  const strokeGlow = (pts: readonly Vec2[], alpha: number, width: number) => {
    if (pts.length < 2) return;
    ctx.beginPath();
    ctx.moveTo(pts[0]!.x, pts[0]!.y);
    for (let i = 1; i < pts.length; i += 1) ctx.lineTo(pts[i]!.x, pts[i]!.y);
    ctx.strokeStyle = rgbaCss(tint, alpha * 0.22);
    ctx.lineWidth = width * 4.5;
    ctx.stroke();
    ctx.strokeStyle = rgbaCss(tint, alpha);
    ctx.lineWidth = width;
    ctx.stroke();
  };

  for (const f of diagram.figure ?? []) {
    drawFigure(f, spin, baseA, projectCanvas, strokeGlow);
  }

  const ringPts: Vec2[] = [];
  for (let i = 0; i <= 64; i += 1) {
    const ang = (i / 64) * TAU;
    ringPts.push(projectUnitCanvas(Math.cos(ang) * 1.36, Math.sin(ang) * 1.36, spin));
  }
  strokeGlow(ringPts, baseA * 0.58, 1.2);
  ctx.strokeStyle = rgbaCss(tint, baseA * 0.65);
  ctx.lineWidth = 1.2;
  for (let i = 0; i < 48; i += 1) {
    const ang = (i / 48) * TAU;
    const inR = i % 4 === 0 ? 1.29 : 1.36;
    const p0 = projectUnitCanvas(Math.cos(ang) * inR, Math.sin(ang) * inR, spin);
    const p1 = projectUnitCanvas(Math.cos(ang) * 1.42, Math.sin(ang) * 1.42, spin);
    ctx.beginPath();
    ctx.moveTo(p0.x, p0.y);
    ctx.lineTo(p1.x, p1.y);
    ctx.stroke();
  }

  const nodes = diagram.nodes ?? [];
  for (const l of diagram.links ?? []) {
    if (l.open === false) continue;
    const ia = l.a ?? l.from ?? 0;
    const ib = l.b ?? l.to ?? 0;
    const na = nodes[ia - 1];
    const nb = nodes[ib - 1];
    if (na === undefined || nb === undefined) continue;
    const pts = bezierCanvas(na.pos, nb.pos, l.bend ?? 0, spin, projectCanvas);
    strokeGlow(pts, baseA * 0.80, 1.3);
    const linkSecs = Math.max(l.seconds ?? 0.6, 0.25);
    for (const ev of fired) {
      if (ev.node !== ia) continue;
      const u = (combatT - ev.time) / linkSecs;
      if (u > 0 && u < 1) {
        const orbCol = mixWhite(tint, 0.60);
        for (let j = 0; j < 7; j += 1) {
          const w = clamp01(u - j * 0.035);
          const pt = pts[Math.min(pts.length - 1, Math.floor(w * (pts.length - 1)))]!;
          ctx.fillStyle = rgbaCss(orbCol, 0.55 * (1 - j / 7));
          ctx.beginPath();
          ctx.arc(pt.x, pt.y, Math.max(0.8, 4.4 - j * 0.48), 0, TAU);
          ctx.fill();
        }
      }
    }
  }

  const pillarScale = FORMATION_CANVAS_RADIUS / defaultRadiusPx;
  for (let i = 0; i < nodes.length; i += 1) {
    const nd = nodes[i]!;
    if (nd.open === false) continue;
    const nodeIdx = nd.n ?? i + 1;
    const lit = getNodeLit(nodeIdx);
    const q = projectCanvas(nd.pos[0], nd.pos[1], spin);
    const hot = mixWhite(tint, 0.25 + 0.60 * lit);
    drawNodeGlyph(ctx, q, nd.polarity ?? "", hot, tint, power, lit);
    if (lit > 0.02) {
      const hPillar = 128 * lit * pillarScale;
      const wd = (7.5 + 4.5 * lit) * pillarScale;
      const grad = ctx.createLinearGradient(q.x, q.y, q.x, q.y - hPillar);
      grad.addColorStop(0, rgbaCss(hot, 0.72 * lit));
      grad.addColorStop(1, rgbaCss(tint, 0));
      ctx.fillStyle = grad;
      ctx.fillRect(q.x - wd * 0.6, q.y - hPillar, wd * 1.2, hPillar);
    }
  }
}

function drawNodeGlyph(
  ctx: CanvasRenderingContext2D,
  q: Vec2,
  pol: string,
  hot: readonly [number, number, number],
  tint: readonly [number, number, number],
  power: number,
  lit: number,
): void {
  const outerR = 11.5 + 4.5 * lit;
  const ringCss = rgbaCss(hot, 0.38 + 0.38 * power + 0.50 * lit);
  const fillCss = rgbaCss(hot, 0.30 + 0.38 * power + 0.60 * lit);
  ctx.save();
  ctx.translate(q.x, q.y);
  ctx.scale(1, 0.42);
  ctx.fillStyle = rgbaCss(tint, 0.05 + 0.15 * lit);
  ctx.beginPath();
  ctx.arc(0, 0, 18 + 22 * lit, 0, TAU);
  ctx.fill();
  if (pol === "+") {
    ctx.strokeStyle = ringCss;
    ctx.lineWidth = 2.2;
    ctx.beginPath();
    ctx.arc(0, 0, outerR, 0, TAU);
    ctx.stroke();
    ctx.fillStyle = fillCss;
    ctx.beginPath();
    ctx.arc(0, 0, 5.2 + 2.8 * lit, 0, TAU);
    ctx.fill();
  } else if (pol === "-") {
    ctx.strokeStyle = ringCss;
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.arc(0, 0, outerR, 0, TAU);
    ctx.stroke();
    ctx.strokeStyle = fillCss;
    ctx.beginPath();
    ctx.arc(0, 0, outerR * 0.55, 0, TAU);
    ctx.stroke();
  } else if (pol === "?") {
    ctx.strokeStyle = ringCss;
    ctx.lineWidth = 2.0;
    ctx.beginPath();
    ctx.moveTo(0, -outerR);
    ctx.lineTo(outerR, 0);
    ctx.lineTo(0, outerR);
    ctx.lineTo(-outerR, 0);
    ctx.closePath();
    ctx.stroke();
    ctx.fillStyle = fillCss;
    ctx.beginPath();
    ctx.arc(0, 0, 4.0 + 2.5 * lit, 0, TAU);
    ctx.fill();
  } else {
    ctx.strokeStyle = rgbaCss(hot, (0.38 + 0.38 * power + 0.50 * lit) * 0.75);
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.arc(0, 0, outerR * 0.85, 0, TAU);
    ctx.stroke();
    ctx.fillStyle = fillCss;
    ctx.beginPath();
    ctx.arc(0, 0, 4.0 + 2.0 * lit, 0, TAU);
    ctx.fill();
  }
  ctx.restore();
}

function drawFigure(
  f: FormationFigureDef,
  spin: number,
  baseA: number,
  projectCanvas: (x: number, y: number, spin: number) => Vec2,
  strokeGlow: (pts: readonly Vec2[], alpha: number, width: number) => void,
): void {
  const cx = f.c?.[0] ?? 0;
  const cy = f.c?.[1] ?? 0;
  const arcPts = (r: number, a0Deg: number, a1Deg: number, steps: number) => {
    const out: Vec2[] = [];
    for (let i = 0; i <= steps; i += 1) {
      const ang = ((a0Deg + (a1Deg - a0Deg) * (i / steps)) * Math.PI) / 180;
      out.push(projectCanvas(cx + Math.cos(ang) * r, cy + Math.sin(ang) * r, spin));
    }
    return out;
  };
  if (f.shape === "circle" || f.shape === "taiji") {
    strokeGlow(arcPts(f.r ?? 1, 0, 360, 56), baseA, 1.5);
  } else if (f.shape === "arc") {
    strokeGlow(arcPts(f.r ?? 1, f.a0 ?? 0, f.a1 ?? 180, 40), baseA, 1.4);
  } else if (f.shape === "star") {
    const n = Math.max(f.n ?? 5, 3);
    const step = Math.max(f.step ?? 2, 1);
    const r = f.r ?? 1;
    for (let i = 0; i < n; i += 1) {
      const a0 = ((-90 + (360 * i) / n) * Math.PI) / 180;
      const a1 = a0 + ((360 * step) / n) * (Math.PI / 180);
      strokeGlow(
        [
          projectCanvas(cx + Math.cos(a0) * r, cy + Math.sin(a0) * r, spin),
          projectCanvas(cx + Math.cos(a1) * r, cy + Math.sin(a1) * r, spin),
        ],
        baseA * 0.72,
        1.2,
      );
    }
  } else if ((f.shape === "poly" || f.shape === "chevron") && (f.points?.length ?? 0) >= 2) {
    const pts = (f.points ?? []).map((pt) => projectCanvas(pt[0], pt[1], spin));
    if (f.closed ?? f.shape === "poly") pts.push(pts[0]!);
    strokeGlow(pts, baseA * 0.72, 1.2);
  } else if (f.shape === "wave" && f.from !== undefined && f.to !== undefined) {
    const dx = f.to[0] - f.from[0];
    const dy = f.to[1] - f.from[1];
    const len = Math.max(Math.hypot(dx, dy), 1e-4);
    const nx = -dy / len;
    const ny = dx / len;
    const amp = f.amp ?? 0.2;
    const waves = f.waves ?? 2;
    const pts: Vec2[] = [];
    for (let i = 0; i <= 48; i += 1) {
      const u = i / 48;
      const off = amp * Math.sin(u * waves * TAU);
      pts.push(projectCanvas(f.from[0] + dx * u + nx * off, f.from[1] + dy * u + ny * off, spin));
    }
    strokeGlow(pts, baseA * 0.72, 1.2);
  } else if (f.shape === "spiral") {
    const r0 = f.r0 ?? 0.1;
    const r1 = f.r1 ?? 1;
    const turns = f.turns ?? 2;
    const pts: Vec2[] = [];
    for (let i = 0; i <= 64; i += 1) {
      const u = i / 64;
      const rr = r0 + (r1 - r0) * u;
      const ang = u * turns * TAU;
      pts.push(projectCanvas(cx + Math.cos(ang) * rr, cy + Math.sin(ang) * rr, spin));
    }
    strokeGlow(pts, baseA * 0.72, 1.2);
  } else if (f.shape === "rays") {
    const nRays = Math.max(f.n ?? 6, 1);
    const a0 = f.a0 ?? 0;
    const a1 = f.a1 ?? 360;
    const r0 = f.r0 ?? 0.2;
    const r1 = f.r1 ?? 1;
    const denom = a1 - a0 >= 360 ? nRays : Math.max(nRays - 1, 1);
    for (let i = 0; i < nRays; i += 1) {
      const ang = ((a0 + ((a1 - a0) * i) / denom) * Math.PI) / 180;
      strokeGlow(
        [
          projectCanvas(cx + Math.cos(ang) * r0, cy + Math.sin(ang) * r0, spin),
          projectCanvas(cx + Math.cos(ang) * r1, cy + Math.sin(ang) * r1, spin),
        ],
        baseA * 0.65,
        1.1,
      );
    }
  }
}

function bezierCanvas(
  a: readonly [number, number],
  b: readonly [number, number],
  bend: number,
  spin: number,
  projectCanvas: (x: number, y: number, spin: number) => Vec2,
): Vec2[] {
  const dx = b[0] - a[0];
  const dy = b[1] - a[1];
  const ctlX = (a[0] + b[0]) * 0.5 - dy * bend * 0.5;
  const ctlY = (a[1] + b[1]) * 0.5 + dx * bend * 0.5;
  const out: Vec2[] = [];
  for (let i = 0; i <= 24; i += 1) {
    const u = i / 24;
    const inv = 1 - u;
    const x = a[0] * inv * inv + ctlX * 2 * inv * u + b[0] * u * u;
    const y = a[1] * inv * inv + ctlY * 2 * inv * u + b[1] * u * u;
    out.push(projectCanvas(x, y, spin));
  }
  return out;
}
