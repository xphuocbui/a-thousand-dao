/**
 * Pure canvas medallion drawers, shaders, realm jewel colors, count badge formatting, and
 * quadratic Bezier travel-arc sampling extracted from `map_markers.ts` (`<= 600` LOC cap,
 * `IC-X01` / `RC607-P2-05`).
 */

import { tileToWorld } from "./map_camera.js";

export const TRAVELER_ATLAS_COLS = 10;
export const TRAVELER_ATLAS_ROWS = 2;
const TRAVELER_CELL_PX = 64;
const MEDALLION_CANVAS_PX = 128;

type NormRgb = readonly [number, number, number];

const DEFAULT_TRAVELER_JEWEL_RGB: NormRgb = [0.62, 0.78, 0.72];

/** Normalized sRGB palette tokens for 2D medallion canvases (zero raw `#hex`/`rgb` literals, `RC7A-P3-02`). */
const MEDALLION_TONE = {
  shadow: [13 / 255, 8 / 255, 5 / 255] as NormRgb,
  ink: [22 / 255, 13 / 255, 8 / 255] as NormRgb,
  inkText: [26 / 255, 16 / 255, 11 / 255] as NormRgb,
  watchedRim: [208 / 255, 72 / 255, 62 / 255] as NormRgb,
  brass: [201 / 255, 162 / 255, 90 / 255] as NormRgb,
  brassBright: [226 / 255, 194 / 255, 117 / 255] as NormRgb,
  rosewood: [42 / 255, 26 / 255, 18 / 255] as NormRgb,
  cinnabar: [132 / 255, 25 / 255, 27 / 255] as NormRgb,
  ivory: [240 / 255, 232 / 255, 212 / 255] as NormRgb,
  parchment: [243 / 255, 230 / 255, 200 / 255] as NormRgb,
  silhouette: [232 / 255, 217 / 255, 181 / 255] as NormRgb,
} as const;

function srgbCanvasStyle(tone: NormRgb, alpha?: number): string {
  const r = tone[0].toFixed(4);
  const g = tone[1].toFixed(4);
  const b = tone[2].toFixed(4);
  return alpha === undefined
    ? `color(srgb ${r} ${g} ${b})`
    : `color(srgb ${r} ${g} ${b} / ${alpha.toFixed(3)})`;
}

/** Realm tier (`0..=4`) center jewel colors (sRGB 0..1) for traveler medallions (`RC607-P2-05`). */
export const TRAVELER_REALM_JEWEL_RGB: readonly NormRgb[] = [
  DEFAULT_TRAVELER_JEWEL_RGB, // 0: Luyen Khi (pale jade)
  [0.32, 0.64, 0.88], // 1: Truc Co (celestial azure)
  [0.92, 0.74, 0.28], // 2: Kim Dan (gilded core)
  [0.72, 0.44, 0.86], // 3: Nguyen Anh (orchid violet)
  [0.92, 0.30, 0.28], // 4: Hoa Than (cinnabar sovereign)
];

/** Resolves the center realm jewel color in `0..1` from `lead_realm_tier` (`0..=4`). */
export function resolveTravelerRealmRgb(
  tier: number | null | undefined,
): NormRgb {
  if (typeof tier !== "number" || !Number.isFinite(tier)) {
    return DEFAULT_TRAVELER_JEWEL_RGB;
  }
  const idx = Math.max(0, Math.min(TRAVELER_REALM_JEWEL_RGB.length - 1, Math.trunc(tier)));
  return TRAVELER_REALM_JEWEL_RGB[idx] ?? DEFAULT_TRAVELER_JEWEL_RGB;
}

/** Formats the cluster count badge text (`""` for single traveler, `"2"`..`"9"`, `"9+"`). */
export function formatTravelerCountBadge(count: number): string {
  if (count <= 1) return "";
  if (count >= 10) return "9+";
  return String(Math.trunc(count));
}

/**
 * Samples smooth quadratic Bezier travel arc line-segment vertices in world coordinates
 * for a traveler cluster's `route_tiles` (`RC607-P2-05`).
 */
export function sampleTravelerRouteArc(
  routeTiles: readonly (readonly [number, number])[],
  segmentsPerLeg = 8,
): Float32Array {
  if (routeTiles.length < 2) return new Float32Array(0);
  const segs = Math.max(2, Math.trunc(segmentsPerLeg));
  const legs = routeTiles.length - 1;
  const out = new Float32Array(legs * segs * 6);
  let cursor = 0;
  for (let i = 0; i < legs; i += 1) {
    const a = routeTiles[i];
    const b = routeTiles[i + 1];
    if (a === undefined || b === undefined) continue;
    const [ax, ay] = tileToWorld(a[0] + 0.5, a[1] + 0.5);
    const [bx, by] = tileToWorld(b[0] + 0.5, b[1] + 0.5);
    const dx = bx - ax;
    const dy = by - ay;
    const dist = Math.hypot(dx, dy);
    if (dist < 1e-5) continue;
    const bow = Math.min(dist * 0.18, 0.9);
    const cx = (ax + bx) * 0.5 - (dy / dist) * bow;
    const cy = (ay + by) * 0.5 + (dx / dist) * bow;
    let px = ax;
    let py = ay;
    for (let s = 1; s <= segs; s += 1) {
      const t = s / segs;
      const omt = 1 - t;
      const nx = omt * omt * ax + 2 * omt * t * cx + t * t * bx;
      const ny = omt * omt * ay + 2 * omt * t * cy + t * t * by;
      out[cursor] = px;
      out[cursor + 1] = py;
      out[cursor + 2] = 0;
      out[cursor + 3] = nx;
      out[cursor + 4] = ny;
      out[cursor + 5] = 0;
      cursor += 6;
      px = nx;
      py = ny;
    }
  }
  return cursor === out.length ? out : out.subarray(0, cursor);
}

export const TRAVELER_MEDALLION_VERT = /* glsl */ `
  attribute vec3 aColor;
  attribute float aPhase;
  attribute float aScale;
  attribute vec2 aCell;

  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uPulseAmp;
  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform float uDiameterPx;
  uniform vec2 uAtlasGrid;

  varying vec2 vUv;
  varying vec2 vAtlasUv;
  varying vec3 vJewelColor;
  varying float vPulse;

  void main() {
    vUv = uv;
    vJewelColor = aColor;
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    float pulse = 1.0 + uPulseAmp * sin(t * 2.2 + aPhase * 6.2831853);
    vPulse = pulse;
    float diamPx = clamp(uDiameterPx * aScale, 20.0, 32.0);
    vec3 localPos = position * ((diamPx / max(uPxPerTile, 0.25)) * uWorldScale) * pulse;
    vec2 cellSize = 1.0 / uAtlasGrid;
    vec2 cellMin = vec2(aCell.x * cellSize.x, 1.0 - (aCell.y + 1.0) * cellSize.y);
    vAtlasUv = cellMin + uv * cellSize;
    vec4 worldPos = modelMatrix * instanceMatrix * vec4(localPos, 1.0);
    gl_Position = projectionMatrix * viewMatrix * worldPos;
  }
`;

export const TRAVELER_MEDALLION_FRAG = /* glsl */ `
  uniform sampler2D uAtlasTex;
  uniform float uOpacity;

  varying vec2 vUv;
  varying vec2 vAtlasUv;
  varying vec3 vJewelColor;
  varying float vPulse;

  vec3 srgbToLin(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x / 12.92, pow((x + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), x));
  }

  void main() {
    vec4 tex = texture2D(uAtlasTex, vAtlasUv);
    if (tex.a <= 0.02) discard;
    float dCenter = length(vUv - vec2(0.5, 0.5));
    float jewelMask = 1.0 - smoothstep(0.11, 0.21, dCenter);
    float jewelSpec = 1.0 - smoothstep(0.0, 0.09, length(vUv - vec2(0.46, 0.55)));
    vec3 jewelCol = srgbToLin(vJewelColor) * (0.88 + 0.16 * vPulse) + vec3(0.28) * jewelSpec;
    vec3 outCol = mix(tex.rgb, jewelCol, jewelMask * 0.92);
    gl_FragColor = vec4(outCol, tex.a * uOpacity);
    #include <colorspace_fragment>
  }
`;

export const BUBBLE_VERT = /* glsl */ `
  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform float uSizePx;
  uniform vec2 uOffsetPx;
  varying vec2 vUv;
  void main() {
    vUv = uv;
    float s = (uSizePx / max(uPxPerTile, 0.25)) * uWorldScale;
    vec2 o = (uOffsetPx / max(uPxPerTile, 0.25)) * uWorldScale;
    vec3 p = vec3(position.x * s + o.x, position.y * s + o.y, 0.0);
    gl_Position = projectionMatrix * modelViewMatrix * vec4(p, 1.0);
  }
`;

export const BUBBLE_FRAG = /* glsl */ `
  uniform sampler2D uTex;
  varying vec2 vUv;
  void main() {
    vec4 tex = texture2D(uTex, vUv);
    if (tex.a <= 0.02) discard;
    gl_FragColor = tex;
    #include <colorspace_fragment>
  }
`;

/** Builds the 10x2 carved traveler medallion + count-badge (`2`..`9+`) canvas atlas. */
export function drawTravelerAtlasCanvas(): HTMLCanvasElement | null {
  if (typeof document === "undefined") return null;
  const c = document.createElement("canvas");
  c.width = TRAVELER_ATLAS_COLS * TRAVELER_CELL_PX;
  c.height = TRAVELER_ATLAS_ROWS * TRAVELER_CELL_PX;
  const ctx = c.getContext("2d");
  if (ctx === null) return c;

  for (let row = 0; row < TRAVELER_ATLAS_ROWS; row += 1) {
    const watched = row === 1;
    for (let col = 0; col < TRAVELER_ATLAS_COLS; col += 1) {
      const ox = col * TRAVELER_CELL_PX;
      const oy = row * TRAVELER_CELL_PX;
      const cx = ox + TRAVELER_CELL_PX * 0.5;
      const cy = oy + TRAVELER_CELL_PX * 0.5;
      const r = 21;

      ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.shadow, 0.45);
      ctx.beginPath();
      ctx.arc(cx, cy + 2, r + 2, 0, Math.PI * 2);
      ctx.fill();

      ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.ink);
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = srgbCanvasStyle(watched ? MEDALLION_TONE.watchedRim : MEDALLION_TONE.brass);
      ctx.beginPath();
      ctx.arc(cx, cy, r - 2.5, 0, Math.PI * 2);
      ctx.fill();

      ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.rosewood);
      ctx.beginPath();
      ctx.arc(cx, cy, r - 6, 0, Math.PI * 2);
      ctx.fill();

      ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.brassBright);
      ctx.beginPath();
      ctx.arc(cx, cy, 10.5, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.ivory);
      ctx.beginPath();
      ctx.arc(cx, cy, 8.2, 0, Math.PI * 2);
      ctx.fill();

      if (col > 0) {
        const badgeText = col >= 9 ? "9+" : String(col + 1);
        const bx = ox + TRAVELER_CELL_PX - 13;
        const by = oy + TRAVELER_CELL_PX - 13;
        ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.ink);
        ctx.beginPath();
        ctx.arc(bx, by, 11, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = srgbCanvasStyle(watched ? MEDALLION_TONE.cinnabar : MEDALLION_TONE.brass);
        ctx.beginPath();
        ctx.arc(bx, by, 9.2, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillStyle = srgbCanvasStyle(watched ? MEDALLION_TONE.parchment : MEDALLION_TONE.inkText);
        ctx.font = "bold 11px sans-serif";
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillText(badgeText, bx, by + 0.5);
      }
    }
  }
  return c;
}

/** Draws the circular-cropped player portrait or abode medallion matching v1 `map_bubble.gd`. */
export function drawMedallionCanvas(
  kind: "player" | "abode",
  img: HTMLImageElement | null,
): HTMLCanvasElement {
  const c = document.createElement("canvas");
  c.width = MEDALLION_CANVAS_PX;
  c.height = MEDALLION_CANVAS_PX;
  const ctx = c.getContext("2d");
  if (ctx === null) return c;
  const half = MEDALLION_CANVAS_PX * 0.5;
  const r = half - 14;

  ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.shadow, 0.55);
  ctx.beginPath();
  ctx.arc(half, half + 4, r + 3, 0, Math.PI * 2);
  ctx.fill();

  ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.ink);
  ctx.beginPath();
  ctx.moveTo(half, half + r + 11);
  ctx.lineTo(half - 13, half + r - 5);
  ctx.lineTo(half + 13, half + r - 5);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.brass);
  ctx.beginPath();
  ctx.moveTo(half, half + r + 7);
  ctx.lineTo(half - 9, half + r - 6);
  ctx.lineTo(half + 9, half + r - 6);
  ctx.closePath();
  ctx.fill();

  ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.ink);
  ctx.beginPath();
  ctx.arc(half, half, r, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.brass);
  ctx.beginPath();
  ctx.arc(half, half, r - 3.5, 0, Math.PI * 2);
  ctx.fill();

  if (kind === "player") {
    ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.cinnabar);
    ctx.beginPath();
    ctx.arc(half, half, r - 8.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.brassBright);
    ctx.beginPath();
    ctx.arc(half, half, r - 13.5, 0, Math.PI * 2);
    ctx.fill();
    const innerR = r - 17;
    ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.rosewood);
    ctx.beginPath();
    ctx.arc(half, half, innerR, 0, Math.PI * 2);
    ctx.fill();

    ctx.save();
    ctx.beginPath();
    ctx.arc(half, half, innerR - 0.5, 0, Math.PI * 2);
    ctx.clip();
    if (img !== null && img.naturalWidth > 0 && img.naturalHeight > 0) {
      const side = Math.min(img.naturalWidth, img.naturalHeight);
      const sx = (img.naturalWidth - side) * 0.5;
      const sy = (img.naturalHeight - side) * 0.22;
      ctx.drawImage(img, sx, sy, side, side, half - innerR, half - innerR, innerR * 2, innerR * 2);
    } else {
      ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.silhouette);
      ctx.beginPath();
      ctx.arc(half, half - 10, 14, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillRect(half - 20, half + 7, 40, 22);
    }
    ctx.restore();
    return c;
  }

  const innerR = r - 8;
  ctx.fillStyle = srgbCanvasStyle(MEDALLION_TONE.rosewood);
  ctx.beginPath();
  ctx.arc(half, half, innerR, 0, Math.PI * 2);
  ctx.fill();
  ctx.save();
  ctx.beginPath();
  ctx.arc(half, half, innerR, 0, Math.PI * 2);
  ctx.clip();
  if (img !== null && img.naturalWidth > 0) {
    ctx.drawImage(img, half - innerR, half - innerR, innerR * 2, innerR * 2);
  }
  ctx.restore();
  return c;
}
