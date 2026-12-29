/**
 * GLSL3 for the ground-plane formation ring (`FormationRingFx`).
 *
 * The diagram is baked once as a flat, top-down mask (`R` = strokes, `G` = node glyphs). This shader lays the
 * mask on the floor in perspective, spins and tints it, and draws every moving part (node pulses, light
 * pillars, link orbs) from uniforms, so playback never touches the texture again.
 * Output is additive by design (`alpha = 0`), like `living_bagua`.
 */

/** Most node pulses / link orbs drawn at once; the largest shipped diagram has 9 nodes and 12 links. */
export const FORMATION_MAX_PULSES = 12;
export const FORMATION_MAX_ORBS = 12;

/**
 * Floor <-> screen mapping in ring radii around the ring centre, `y` growing toward the viewer.
 * A floor point `g` lands on `vec2(g.x, squash * g.y) / (1 - persp * g.y)`: the near half is larger than the far half.
 */
export const FORMATION_GROUND_GLSL = /* glsl */ `
uniform float uSquash;
uniform float uPersp;
vec2 floorToScreen(vec2 g) {
  return vec2(g.x, uSquash * g.y) / max(1.0 - uPersp * g.y, 0.05);
}
vec2 screenToFloor(vec2 s) {
  // Clamped at the horizon: rows above it land far outside the ring and are masked by the caller.
  float d = max(uSquash + uPersp * s.y, 0.004);
  return vec2(s.x * uSquash, s.y) / d;
}
`;

/** Perspective floor overlay: baked diagram + uniform-driven spin, pulses, pillars and orbs. */
export const FORMATION_OVERLAY_FRAG = /* glsl */ `
precision highp float;
in vec2 vUv;
out vec4 fragColor;

uniform sampler2D uMask;
uniform vec4 uQuad;
uniform float uMaskExtent;
uniform float uSpin;
uniform float uPower;
uniform float uOpacity;
uniform vec3 uTint;
uniform int uPulseCount;
uniform vec4 uPulses[${FORMATION_MAX_PULSES}];
uniform int uOrbCount;
uniform vec4 uOrbs[${FORMATION_MAX_ORBS}];
${FORMATION_GROUND_GLSL}
vec2 rot(vec2 v, float a) {
  float c = cos(a);
  float s = sin(a);
  return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

void main() {
  vec2 s = (vUv - uQuad.xy) * uQuad.zw;
  vec2 g = screenToFloor(s);
  vec2 d = rot(g, -uSpin);
  vec2 mask = texture(uMask, d / (2.0 * uMaskExtent) + 0.5).rg;
  mask *= 1.0 - smoothstep(uMaskExtent * 0.94, uMaskExtent, length(g));

  float px = max(fwidth(s.x), 1e-4);
  vec3 col = uTint * mask.r * (0.24 + 0.48 * uPower);
  float glyph = 0.38 + 0.38 * uPower;
  vec3 pale = mix(uTint, vec3(1.0), 0.25);

  for (int i = 0; i < ${FORMATION_MAX_PULSES}; i++) {
    if (i >= uPulseCount) break;
    float lit = uPulses[i].z;
    vec3 hot = mix(uTint, vec3(1.0), 0.25 + 0.60 * lit);
    float gd = length(d - uPulses[i].xy);
    float disc = 1.0 - smoothstep(0.0, 0.11 + 0.14 * lit, gd);
    col += hot * lit * (0.50 * mask.g * step(gd, 0.16) + 0.34 * disc * disc);

    vec2 node = rot(uPulses[i].xy, uSpin);
    float near = 1.0 / max(1.0 - uPersp * node.y, 0.05);
    vec2 q = s - floorToScreen(node);
    float rise = -q.y / max(0.95 * lit * near, 1e-4);
    float halfW = (0.033 + 0.020 * lit) * near;
    float beam = 1.0 - smoothstep(max(halfW - px, 0.0), halfW + px, abs(q.x));
    beam *= smoothstep(0.0, 0.03, rise) * clamp(1.0 - rise, 0.0, 1.0);
    col += mix(uTint, hot, clamp(1.0 - rise, 0.0, 1.0)) * beam * 0.72 * lit;
  }
  col += pale * mask.g * glyph;

  for (int i = 0; i < ${FORMATION_MAX_ORBS}; i++) {
    if (i >= uOrbCount) break;
    vec2 head = floorToScreen(rot(uOrbs[i].xy, uSpin));
    vec2 tail = floorToScreen(rot(uOrbs[i].zw, uSpin));
    vec2 axis = head - tail;
    float t = clamp(dot(s - tail, axis) / max(dot(axis, axis), 1e-6), 0.0, 1.0);
    float rad = mix(0.008, 0.028, t);
    float body = 1.0 - smoothstep(max(rad - px, 0.0), rad + px, length(s - tail - axis * t));
    col += mix(uTint, vec3(1.0), 0.60) * body * 0.60 * t;
  }
  fragColor = vec4(min(col, vec3(1.0)) * uOpacity, 0.0);
}
`;
