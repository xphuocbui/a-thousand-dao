/**
 * One-off bake and pure geometry for `FormationRingFx`.
 *
 * `bakeFormationMask` draws the diagram flat and top-down in ring-radius units; the overlay shader
 * (`FORMATION_OVERLAY_FRAG`) projects, spins, tints and pulses it. Nothing here runs per frame.
 */

import type { Vec2 } from "../fighter_visual.js";
import { FORMATION_CANVAS_RADIUS, drawFormationRingStrokes } from "./formation_ring_draw.js";
import type { FormationDiagramData } from "./formation_ring_fx.js";

/** Logical side of the square top-down mask; the ring radius is `FORMATION_CANVAS_RADIUS` of these units. */
export const FORMATION_MASK_UNITS = 512;
/** Mask pixels per side: the foreshortened plate is about 400 CSS px wide, so this stays crisp at 2x DPR. */
export const FORMATION_MASK_PX = 1024;
/** Half side of the mask in ring radii. */
export const FORMATION_MASK_EXTENT = FORMATION_MASK_UNITS / 2 / FORMATION_CANVAS_RADIUS;
/** Height-to-width ratio of the floor ring before perspective. */
export const FORMATION_RING_SQUASH = 0.25;
const GLYPH_SCALE = 1.35;
/** Share of the camera's true perspective used: the ground line sits low, so the full amount crops the front nodes. */
const PERSPECTIVE_SHARE = 0.6;
const TAU = Math.PI * 2;

export interface RingPerspective {
  /** Height-to-width ratio of the floor at the ring centre. */
  readonly squash: number;
  /** Perspective strength per ring radius (`0` = parallel projection). */
  readonly persp: number;
}

/**
 * Foreshortening of a floor ring of `radiusWorld` seen from `eyeDist`. The front node ring stays where the flat
 * `baseSquash` ellipse had it, inside the stage; perspective shortens the far half behind the fighter.
 */
export function computeRingPerspective(
  radiusWorld: number,
  eyeDist: number | undefined,
  baseSquash: number,
): RingPerspective {
  const flat = Number.isFinite(baseSquash) ? Math.min(0.99, Math.max(0.05, baseSquash)) : FORMATION_RING_SQUASH;
  if (eyeDist === undefined || !Number.isFinite(eyeDist) || eyeDist <= 0 || !(radiusWorld > 0)) {
    return { squash: flat, persp: 0 };
  }
  const persp = Math.min(0.2, PERSPECTIVE_SHARE * (radiusWorld / eyeDist) * Math.sqrt(1 - flat * flat));
  return { squash: flat * (1 - persp), persp };
}

/** Screen offset (ring radii, `y` toward the viewer) of floor point `(gx, gy)`; mirrors `floorToScreen` in GLSL. */
export function projectRingPoint(gx: number, gy: number, p: RingPerspective): Vec2 {
  const w = 1 - p.persp * gy;
  return { x: gx / w, y: (p.squash * gy) / w };
}

/** Half extents of the quad that covers a floor disc of `r` ring radii centred on the ring. */
export function ringQuadHalfExtents(r: number, p: RingPerspective): Vec2 {
  const k = Math.min(p.persp * r, 0.9);
  return { x: r / Math.sqrt(1 - k * k), y: (p.squash * r) / (1 - k) };
}

export interface RingNormalization {
  readonly center: Vec2;
  readonly scale: number;
}

/** Fits every node and figure point of `diagram` into the unit ring. */
export function normalizeDiagram(diagram: FormationDiagramData): RingNormalization {
  const pts: Vec2[] = [];
  for (const nd of diagram.nodes ?? []) pts.push({ x: nd.pos[0], y: nd.pos[1] });
  for (const f of diagram.figure ?? []) {
    if (f.c !== undefined) {
      const r = f.r ?? f.r1 ?? 0;
      pts.push(
        { x: f.c[0] + r, y: f.c[1] }, { x: f.c[0] - r, y: f.c[1] },
        { x: f.c[0], y: f.c[1] + r }, { x: f.c[0], y: f.c[1] - r },
      );
    }
    if (f.from !== undefined) pts.push({ x: f.from[0], y: f.from[1] });
    if (f.to !== undefined) pts.push({ x: f.to[0], y: f.to[1] });
    for (const p of f.points ?? []) pts.push({ x: p[0], y: p[1] });
  }
  if (pts.length === 0) return { center: { x: 0, y: 0 }, scale: 1 };
  let minX = Infinity; let maxX = -Infinity; let minY = Infinity; let maxY = -Infinity;
  for (const p of pts) {
    minX = Math.min(minX, p.x); maxX = Math.max(maxX, p.x);
    minY = Math.min(minY, p.y); maxY = Math.max(maxY, p.y);
  }
  const center = { x: (minX + maxX) * 0.5, y: (minY + maxY) * 0.5 };
  let maxDist = 0;
  for (const p of pts) maxDist = Math.max(maxDist, Math.hypot(p.x - center.x, p.y - center.y));
  return { center, scale: 1 / Math.max(maxDist, 1) };
}

/** Identity of everything the bake draws; equal keys need no new bake (art assignments are not drawn). */
export function diagramBakeKey(diagram: FormationDiagramData): string {
  return JSON.stringify([
    (diagram.nodes ?? []).map((n) => [n.pos, n.polarity ?? "", n.open !== false]),
    (diagram.links ?? []).map((l) => [l.a ?? l.from, l.b ?? l.to, l.bend ?? 0, l.open !== false]),
    diagram.figure ?? [],
  ]);
}

/** Draws `diagram` into `canvas` (`R` = strokes, `G` = node glyphs, black elsewhere). Returns false without a 2D context. */
export function bakeFormationMask(
  canvas: HTMLCanvasElement,
  diagram: FormationDiagramData,
  norm: RingNormalization,
): boolean {
  const ctx = canvas.getContext("2d");
  if (ctx === null) return false;

  const px = FORMATION_MASK_PX / FORMATION_MASK_UNITS;
  const half = FORMATION_MASK_UNITS / 2;
  const unit = (ux: number, uy: number): Vec2 => ({
    x: half + ux * FORMATION_CANVAS_RADIUS,
    y: half + uy * FORMATION_CANVAS_RADIUS,
  });
  const raw = (x: number, y: number): Vec2 =>
    unit((x - norm.center.x) * norm.scale, (y - norm.center.y) * norm.scale);

  ctx.save();
  ctx.globalCompositeOperation = "source-over";
  ctx.fillStyle = "black";
  ctx.fillRect(0, 0, FORMATION_MASK_PX, FORMATION_MASK_PX); // the canvas is reused, so clear all of it
  ctx.scale(px, px);
  drawFormationRingStrokes({ ctx, diagram, projectCanvas: raw, projectUnitCanvas: unit });
  ctx.globalCompositeOperation = "lighter"; // glyphs add their own channel without covering the strokes
  for (const nd of diagram.nodes ?? []) {
    if (nd.open !== false) drawGlyph(ctx, raw(nd.pos[0], nd.pos[1]), nd.polarity ?? "");
  }
  ctx.restore();
  return true;
}

/** Flat node glyph: `+` ringed disc, `-` double ring, `?` diamond, otherwise a plain ringed dot. */
function drawGlyph(ctx: CanvasRenderingContext2D, q: Vec2, polarity: string): void {
  const r = 11.5 * GLYPH_SCALE;
  const circle = (radius: number, fill: boolean): void => {
    ctx.beginPath();
    ctx.arc(q.x, q.y, radius, 0, TAU);
    if (fill) ctx.fill();
    else ctx.stroke();
  };
  ctx.strokeStyle = "lime";
  ctx.fillStyle = "lime";
  ctx.lineWidth = 3.2;
  if (polarity === "-") {
    circle(r, false);
    circle(r * 0.55, false);
    return;
  }
  if (polarity === "?") {
    ctx.beginPath();
    ctx.moveTo(q.x, q.y - r);
    ctx.lineTo(q.x + r, q.y);
    ctx.lineTo(q.x, q.y + r);
    ctx.lineTo(q.x - r, q.y);
    ctx.closePath();
    ctx.stroke();
  } else {
    circle(polarity === "+" ? r : r * 0.85, false);
  }
  circle((polarity === "+" ? 5.2 : 4) * GLYPH_SCALE, true);
}
