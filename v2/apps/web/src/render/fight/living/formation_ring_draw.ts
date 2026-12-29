/**
 * Canvas 2D strokes of the formation diagram (figures, outer graduated ring, quadratic Bezier links) for the
 * mask baked by `bakeFormationMask`. Node glyphs are baked there; pulses, pillars and orbs live in the shader.
 */

import type { Vec2 } from "../fighter_visual.js";
import type { FormationDiagramData, FormationFigureDef } from "./formation_ring_fx.js";

export const FORMATION_CANVAS_W = 512;
export const FORMATION_CANVAS_H = 384;
export const FORMATION_ELLIPSE_CY_RATIO = 0.74;
export const FORMATION_CANVAS_RADIUS = 160;
/** Widens every stroke evenly, since the floor squeezes the mask about 4:1 and the ring spins through that squeeze. */
const STROKE_WIDTH_SCALE = 1.35;
const TAU = Math.PI * 2;

export interface FormationStrokeParams {
  readonly ctx: CanvasRenderingContext2D;
  readonly diagram: FormationDiagramData;
  /** Diagram coordinates to canvas. */
  readonly projectCanvas: (x: number, y: number) => Vec2;
  /** Ring-radius units to canvas. */
  readonly projectUnitCanvas: (ux: number, uy: number) => Vec2;
}

/** Strokes `diagram` in red, once per line, so each layer keeps its own strength. The caller owns clearing. */
export function drawFormationRingStrokes(p: FormationStrokeParams): void {
  const { ctx, diagram, projectCanvas, projectUnitCanvas } = p;

  const stroke = (pts: readonly Vec2[], alpha: number, width: number): void => {
    if (pts.length < 2) return;
    ctx.beginPath();
    ctx.moveTo(pts[0]!.x, pts[0]!.y);
    for (let i = 1; i < pts.length; i += 1) ctx.lineTo(pts[i]!.x, pts[i]!.y);
    ctx.strokeStyle = `rgba(255,0,0,${alpha.toFixed(3)})`;
    ctx.lineWidth = width * STROKE_WIDTH_SCALE;
    ctx.stroke();
  };
  const strokeGlow = (pts: readonly Vec2[], alpha: number, width: number): void => {
    stroke(pts, alpha * 0.22, width * 4.5);
    stroke(pts, alpha, width);
  };

  for (const f of diagram.figure ?? []) drawFigure(f, projectCanvas, strokeGlow);

  const ringPts: Vec2[] = [];
  for (let i = 0; i <= 64; i += 1) {
    const ang = (i / 64) * TAU;
    ringPts.push(projectUnitCanvas(Math.cos(ang) * 1.36, Math.sin(ang) * 1.36));
  }
  strokeGlow(ringPts, 0.58, 1.2);
  for (let i = 0; i < 48; i += 1) {
    const ang = (i / 48) * TAU;
    const inR = i % 4 === 0 ? 1.29 : 1.36;
    stroke([
      projectUnitCanvas(Math.cos(ang) * inR, Math.sin(ang) * inR),
      projectUnitCanvas(Math.cos(ang) * 1.42, Math.sin(ang) * 1.42),
    ], 0.65, 1.2);
  }

  const nodes = diagram.nodes ?? [];
  for (const l of diagram.links ?? []) {
    if (l.open === false) continue;
    const na = nodes[(l.a ?? l.from ?? 0) - 1];
    const nb = nodes[(l.b ?? l.to ?? 0) - 1];
    if (na === undefined || nb === undefined) continue;
    strokeGlow(bezierCanvas(na.pos, nb.pos, l.bend ?? 0, projectCanvas), 0.80, 1.3);
  }
}

function drawFigure(
  f: FormationFigureDef,
  projectCanvas: (x: number, y: number) => Vec2,
  strokeGlow: (pts: readonly Vec2[], alpha: number, width: number) => void,
): void {
  const cx = f.c?.[0] ?? 0;
  const cy = f.c?.[1] ?? 0;
  const arcPts = (r: number, a0Deg: number, a1Deg: number, steps: number) => {
    const out: Vec2[] = [];
    for (let i = 0; i <= steps; i += 1) {
      const ang = ((a0Deg + (a1Deg - a0Deg) * (i / steps)) * Math.PI) / 180;
      out.push(projectCanvas(cx + Math.cos(ang) * r, cy + Math.sin(ang) * r));
    }
    return out;
  };
  if (f.shape === "circle" || f.shape === "taiji") {
    strokeGlow(arcPts(f.r ?? 1, 0, 360, 56), 1, 1.5);
  } else if (f.shape === "arc") {
    strokeGlow(arcPts(f.r ?? 1, f.a0 ?? 0, f.a1 ?? 180, 40), 1, 1.4);
  } else if (f.shape === "star") {
    const n = Math.max(f.n ?? 5, 3);
    const step = Math.max(f.step ?? 2, 1);
    const r = f.r ?? 1;
    for (let i = 0; i < n; i += 1) {
      const a0 = ((-90 + (360 * i) / n) * Math.PI) / 180;
      const a1 = a0 + ((360 * step) / n) * (Math.PI / 180);
      strokeGlow(
        [
          projectCanvas(cx + Math.cos(a0) * r, cy + Math.sin(a0) * r),
          projectCanvas(cx + Math.cos(a1) * r, cy + Math.sin(a1) * r),
        ],
        0.72,
        1.2,
      );
    }
  } else if ((f.shape === "poly" || f.shape === "chevron") && (f.points?.length ?? 0) >= 2) {
    const pts = (f.points ?? []).map((pt) => projectCanvas(pt[0], pt[1]));
    if (f.closed ?? f.shape === "poly") pts.push(pts[0]!);
    strokeGlow(pts, 0.72, 1.2);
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
      pts.push(projectCanvas(f.from[0] + dx * u + nx * off, f.from[1] + dy * u + ny * off));
    }
    strokeGlow(pts, 0.72, 1.2);
  } else if (f.shape === "spiral") {
    const r0 = f.r0 ?? 0.1;
    const r1 = f.r1 ?? 1;
    const turns = f.turns ?? 2;
    const pts: Vec2[] = [];
    for (let i = 0; i <= 64; i += 1) {
      const u = i / 64;
      const rr = r0 + (r1 - r0) * u;
      const ang = u * turns * TAU;
      pts.push(projectCanvas(cx + Math.cos(ang) * rr, cy + Math.sin(ang) * rr));
    }
    strokeGlow(pts, 0.72, 1.2);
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
          projectCanvas(cx + Math.cos(ang) * r0, cy + Math.sin(ang) * r0),
          projectCanvas(cx + Math.cos(ang) * r1, cy + Math.sin(ang) * r1),
        ],
        0.65,
        1.1,
      );
    }
  }
}

function bezierCanvas(
  a: readonly [number, number],
  b: readonly [number, number],
  bend: number,
  projectCanvas: (x: number, y: number) => Vec2,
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
    out.push(projectCanvas(x, y));
  }
  return out;
}
