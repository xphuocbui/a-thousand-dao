/**
 * Shared sRGB tones for the edge states that compete for attention: the reachable frontier (next purchase), the
 * unallocated white/ivory trunks and the coloured motif veins. Both edge shaders are built from these numbers, so
 * the ordering "frontier outshines trunk outshines vein" is testable without a GPU.
 */

type Rgb = readonly [number, number, number];

export interface EdgeTone {
  readonly core: Rgb;
  readonly coreAlpha: number;
  readonly coreAlphaMastery: number;
  /** Hot centre line drawn over 94% of the core; absent on edges without one. */
  readonly inner?: Rgb;
  readonly glow: Rgb;
  readonly glowAlpha: number;
  readonly glowAlphaMastery: number;
}

/** Bright antique gold: steps reachable right now from an open mark. */
export const FRONTIER_TONE: EdgeTone = {
  core: [0.93, 0.765, 0.45], coreAlpha: 0.98, coreAlphaMastery: 0.46, inner: [1.0, 0.945, 0.78],
  glow: [0.93, 0.73, 0.38], glowAlpha: 0.44, glowAlphaMastery: 0.17,
};

/** White/ivory silk trunks nobody has walked yet: legible structure, never the brightest thing on screen. */
export const TRUNK_TONE: EdgeTone = {
  core: [1.0, 1.0, 1.0], coreAlpha: 0.58, coreAlphaMastery: 0.24, inner: [1.0, 0.985, 0.93],
  glow: [1.0, 0.97, 0.88], glowAlpha: 0.17, glowAlphaMastery: 0.06,
};

/**
 * Opacity of an unwalked motif vein. Veins reach the trunks' own luminance (the trunk flag starts at 195), so
 * they have to stay clearly dimmer than `TRUNK_TONE` or the brightest of them outshine white trunks.
 */
const MOTIF_ALPHAS = { coreAlpha: 0.6, coreAlphaMastery: 0.22, glowAlpha: 0.16, glowAlphaMastery: 0.05 } as const;

/**
 * Opacity kept by an edge between two dimmed marks: filtered out by a search, or locked in Mastery Mode, where the
 * tones are already faint and v1 draws the veins undimmed, so they keep enough to show the shape of the map.
 */
const DIM_FACTOR = { normal: 0.16, mastery: 0.4 } as const;

/** Tone of a non-trunk motif vein drawn in its own pigment. */
export const motifTone = (rgb: Rgb): EdgeTone => ({ core: rgb, glow: rgb, ...MOTIF_ALPHAS });

const toLin = (s: number): number => (s <= 0.04045 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4));
const toSrgb = (l: number): number => (l <= 0.0031308 ? l * 12.92 : 1.055 * Math.pow(l, 1 / 2.4) - 0.055);

/** Near-black lacquer behind the graph. */
const INK: Rgb = [7 / 255, 10 / 255, 18 / 255];
/** Share of the core the hot centre line covers (`hotCov * 0.94` in `EDGE_FRAG`). */
const INNER_COVERAGE = 0.94;

/**
 * Luminance (`0..1`) of the edge's centre line in the sRGB framebuffer, composited the way the GPU does it:
 * `glowPasses` additive glows over ink (more than one where edges overlap at a joint), then the core on top.
 */
export function edgeToneBrightness(tone: EdgeTone, mastery = false, glowPasses = 1): number {
  const coreAlpha = mastery ? tone.coreAlphaMastery : tone.coreAlpha;
  const glowAlpha = toLin(mastery ? tone.glowAlphaMastery : tone.glowAlpha);
  const channel = (i: 0 | 1 | 2): number => {
    const under = Math.min(1, INK[i] + glowPasses * toSrgb(toLin(tone.glow[i]) * glowAlpha));
    const inner = tone.inner;
    const core = toLin(tone.core[i]);
    const lit = toSrgb(inner === undefined ? core : core + (toLin(inner[i]) - core) * INNER_COVERAGE);
    return under + (lit - under) * coreAlpha;
  };
  return 0.2126 * channel(0) + 0.7152 * channel(1) + 0.0722 * channel(2);
}

const glslFloat = (v: number): string => (Number.isInteger(v) ? v.toFixed(1) : String(v));
const glslVec3 = (rgb: Rgb): string => `vec3(${rgb.map(glslFloat).join(", ")})`;

/** GLSL `const` block injected at the top of both edge vertex shaders. */
export const EDGE_TONE_GLSL = ([["FRONTIER", FRONTIER_TONE], ["TRUNK", TRUNK_TONE]] as const)
  .map(([name, t]) => [
    `const vec3 ${name}_CORE = ${glslVec3(t.core)};`,
    `const vec2 ${name}_ALPHA = vec2(${glslFloat(t.coreAlpha)}, ${glslFloat(t.coreAlphaMastery)});`,
    `const vec3 ${name}_GLOW = ${glslVec3(t.glow)};`,
    `const vec2 ${name}_GLOW_ALPHA = vec2(${glslFloat(t.glowAlpha)}, ${glslFloat(t.glowAlphaMastery)});`,
    ...(t.inner !== undefined ? [`const vec3 ${name}_INNER = ${glslVec3(t.inner)};`] : []),
  ].join("\n"))
  .concat([
    `const vec2 DIM_FACTOR = vec2(${glslFloat(DIM_FACTOR.normal)}, ${glslFloat(DIM_FACTOR.mastery)});`,
    `const vec2 MOTIF_ALPHA = vec2(${glslFloat(MOTIF_ALPHAS.coreAlpha)}, ${glslFloat(MOTIF_ALPHAS.coreAlphaMastery)});`,
    `const vec2 MOTIF_GLOW_ALPHA = vec2(${glslFloat(MOTIF_ALPHAS.glowAlpha)}, ${glslFloat(MOTIF_ALPHAS.glowAlphaMastery)});`,
  ])
  .join("\n");
