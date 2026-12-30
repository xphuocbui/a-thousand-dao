/**
 * WebGL2 GLSL3 (`glslVersion: THREE.GLSL3`) shaders for D1 body-attached Living FX:
 * 4. `living_ward_shell` (`LIVING_WARD_SHELL_FRAG`)
 * 5. `living_shards` (`LIVING_SHARDS_VERT`, `LIVING_SHARDS_FRAG`)
 * 6. `living_bagua` (`LIVING_BAGUA_FRAG`)
 * 7. `living_piece` (`LIVING_PIECE_FRAG`)
 * 8. `living_realm_presence` (`LIVING_REALM_PRESENCE_FRAG`, refined alpha cap `<= 0.52`)
 *
 * 4, 5 and 8 keep premultiplied `rgb <= alpha`; 6 and the procedural blade of 7 are additive by design (`alpha = 0`).
 */

import { FORMATION_GROUND_GLSL } from "./formation_ring_shaders.js";
import { LIVING_NOISE_GLSL } from "./living_fighter_shaders.js";

/**
 * Hue-preserving premultiplied clamp (`max(rgb) <= a`). Brightness beyond alpha would add light on top
 * of the scene and white it out, so callers derive alpha from brightness and then cap with this.
 */
const PREMUL_CAP_GLSL = /* glsl */ `
vec3 capPremul(vec3 c, float a) {
  float peak = max(c.r, max(c.g, c.b));
  return max(c, vec3(0.0)) * min(1.0, a / max(peak, 1e-4));
}
`;

/** Shader 4: `living_ward_shell` 10-profile body-fitting barrier with raise, ripples, cracks & CB rim. */
export const LIVING_WARD_SHELL_FRAG = /* glsl */ `
precision highp float;
in vec2 vUv;
out vec4 fragColor;

uniform float uTime;
uniform float uSide;
uniform int uStyleId;
uniform float uRaise;
uniform float uSince;
uniform vec2 uStruck;
uniform float uLow;
uniform float uShatter;
uniform float uMotionScale;
uniform float uColourblindPattern;
uniform vec3 uTint;
uniform vec3 uAccent;
uniform vec2 uPx;
uniform float uRippleGain;
uniform vec4 uFace;
${LIVING_NOISE_GLSL}${PREMUL_CAP_GLSL}
vec2 cell(vec2 p) {
  vec2 g = floor(p);
  vec2 f = fract(p);
  float a = 9.0;
  float b = 9.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 o = vec2(float(x), float(y));
      vec2 r = o + vec2(hash12(g + o + 3.0), hash12(g + o + 61.0)) - f;
      float d = dot(r, r);
      if (d < a) { b = a; a = d; }
      else if (d < b) { b = d; }
    }
  }
  return vec2(sqrt(b) - sqrt(a), sqrt(a));
}
float drawLine(float d, float w) {
  float aa = max(fwidth(d) * 1.2, 0.002);
  return 1.0 - smoothstep(w, w + aa, abs(d));
}
float shellProfile(float y, int sid) {
  float yc = clamp(y, 0.0, 1.0);
  if (sid == 0) {
    float dome = 0.72 * sqrt(clamp(1.0 - sq(clamp((0.24 - yc) / 0.24, 0.0, 1.0)), 0.0, 1.0));
    float s = clamp((yc - 0.24) / 0.76, 0.0, 1.0);
    return dome + 0.07 * s + 0.21 * pow(s, 5.0);
  }
  if (sid == 1) {
    float oval = sqrt(clamp(1.0 - sq((yc - 0.56) / 0.56), 0.0, 1.0));
    return 0.78 * oval + 0.12 * sin(yc * 3.14159) + 0.06 * smoothstep(0.75, 1.0, yc);
  }
  if (sid == 2) {
    float topChamfer = clamp(yc / 0.22, 0.0, 1.0);
    float botChamfer = clamp((1.0 - yc) / 0.14, 0.0, 1.0);
    return mix(0.56, 0.90, min(topChamfer, botChamfer));
  }
  if (sid == 3) {
    return mix(0.68, 0.94, clamp(yc / 0.16, 0.0, 1.0)) + 0.04 * yc;
  }
  if (sid == 4) {
    return 0.88 * pow(max(yc, 0.0), 0.42) + 0.08 * sin(yc * 9.0);
  }
  if (sid == 7) {
    return mix(0.45, 0.86, clamp(yc / 0.14, 0.0, 1.0));
  }
  if (sid == 8) {
    float facet = abs(fract(yc * 4.0) - 0.5) * 0.12;
    float dome = sqrt(clamp(1.0 - sq(clamp((0.28 - yc) / 0.28, 0.0, 1.0)), 0.0, 1.0));
    return 0.82 * dome + facet;
  }
  float dome = sqrt(clamp(1.0 - sq(clamp((0.30 - yc) / 0.30, 0.0, 1.0)), 0.0, 1.0));
  return 0.84 * dome + 0.08 * smoothstep(0.30, 1.0, yc);
}
float hexEdge(vec2 p) {
  p *= vec2(1.0, 0.57735);
  vec2 a = mod(p, vec2(1.0, 1.0)) - 0.5;
  vec2 b = mod(p - 0.5, vec2(1.0, 1.0)) - 0.5;
  vec2 gv = dot(a, a) < dot(b, b) ? a : b;
  float d = max(abs(gv.x), abs(gv.y) * 1.5 + abs(gv.x) * 0.5);
  return smoothstep(0.44, 0.50, d);
}

void main() {
  if (uRaise <= 0.001 || uShatter >= 0.07) {
    fragColor = vec4(0.0);
    return;
  }
  vec2 q = vec2((vUv.x - 0.5) * 2.0 * 1.25, vUv.y * 1.22 - 0.14);
  float shake = (uSince >= 0.0 ? exp(-uSince * 5.0) : 0.0) * uMotionScale * uRippleGain;
  q.x += shake * 0.024 * sin(uSince * 68.0) * (1.0 - q.y);

  float w = max(shellProfile(q.y, uStyleId), 1e-4);
  float nx = clamp(q.x / w, -1.01, 1.01);
  float bulge = sqrt(clamp(1.0 - nx * nx, 0.0, 1.0));
  float v = q.y - uSide * 0.055 * bulge * smoothstep(0.05, 0.35, q.y);
  float spin = uTime * 0.22 * uMotionScale;
  float lon = (uSide > 0.0 ? asin(clamp(nx, -1.0, 1.0)) : 3.14159 - asin(clamp(nx, -1.0, 1.0))) + spin;
  float inside = step(abs(nx), 1.0) * step(0.0, q.y) * (1.0 - smoothstep(0.996, 1.004, v));
  float rim = pow(abs(nx), 5.0);

  float motif = 0.0;
  float topOrnament = 0.0;
  if (uStyleId == 0) {
    motif += drawLine(v - 0.985, 0.010) * 1.5 + drawLine(v - 0.945, 0.004) + drawLine(v - 0.70, 0.004);
    motif += drawLine(v - 0.675, 0.004) + drawLine(v - 0.335, 0.004) + drawLine(v - 0.31, 0.004) + 0.7 * drawLine(v - 0.17, 0.003);
    float part = fract(lon / 6.28318 * 8.0) - 0.5;
    float mid = step(0.335, v) * step(v, 0.945);
    motif += (1.0 - smoothstep(0.008, 0.018, abs(abs(part) - 0.46))) * mid * 0.8;
    vec2 b = vec2(fract(lon / 6.28318 * 32.0) - 0.5, fract((v - 0.36) / 0.10) - 0.5);
    float bossy = step(0.36, v) * step(v, 0.66) * step(abs(part), 0.40);
    motif += ((1.0 - smoothstep(0.18, 0.30, length(b * vec2(1.0, 1.15)))) * 0.75 + (1.0 - smoothstep(0.02, 0.05, abs(length(b * vec2(1.0, 1.15)) - 0.36))) * 0.5) * bossy;
    vec2 g = vec2(lon / 6.28318 * 24.0, (v - 0.73) / 0.185);
    vec2 gi = floor(g);
    vec2 gp = fract(g);
    vec2 st = floor(gp * 5.0);
    vec2 sp = fract(gp * 5.0) - 0.5;
    float h = hash12(st + gi * 7.0 + 2.0);
    float stroke = max(step(0.38, h) * (1.0 - smoothstep(0.12, 0.24, abs(sp.y))), step(0.55, hash12(st + gi * 5.0 + 9.0)) * (1.0 - smoothstep(0.12, 0.24, abs(sp.x))));
    stroke *= step(0.5, st.x) * step(st.x, 3.5) * step(0.0, g.y) * step(g.y, 1.0);
    motif += stroke * 0.65 * (0.6 + 0.4 * sin(uTime * 2.0 * uMotionScale + gi.x * 1.7));
    vec2 k = (q - vec2(0.0, -0.030)) * vec2(uPx.x / max(uPx.y, 1.0), 1.0);
    topOrnament = drawLine(length(k * vec2(0.8, 1.0)) - 0.030, 0.0055) * (uSide > 0.0 ? 1.0 : 0.0);
  } else if (uStyleId == 1) {
    float pet = abs(fract(lon / 6.28318 * 10.0) - 0.5) * 2.0;
    float arch1 = drawLine(v - (0.58 + 0.34 * pet * pet), 0.012);
    float arch2 = drawLine(v - (0.34 + 0.28 * sq(abs(fract(lon / 6.28318 * 10.0 + 0.5) - 0.5) * 2.0)), 0.010);
    motif = (arch1 + arch2 * 0.85 + drawLine(v - 0.96, 0.010)) * 1.1;
  } else if (uStyleId == 2) {
    float d1 = drawLine(fract((lon / 6.28318 * 8.0) + v * 3.0) - 0.5, 0.025);
    float d2 = drawLine(fract((lon / 6.28318 * 8.0) - v * 3.0) - 0.5, 0.025);
    motif = (d1 + d2) * 0.65 + drawLine(v - 0.22, 0.008) + drawLine(v - 0.86, 0.008);
  } else if (uStyleId == 3) {
    float strata = drawLine(fract(v * 6.0) - 0.5, 0.035);
    float pillar = drawLine(fract(lon / 6.28318 * 8.0) - 0.5, 0.035) * step(0.18, v);
    motif = strata * 0.65 + pillar * 0.9 + drawLine(v - 0.97, 0.014) * 1.3;
  } else if (uStyleId == 4) {
    float pl = sin(lon * 6.0 + v * 12.0 - uTime * 2.4 * uMotionScale);
    motif = drawLine(fract(v * 4.0 + 0.14 * pl) - 0.5, 0.030) * 0.95 + drawLine(v - 0.95, 0.012);
  } else if (uStyleId == 5) {
    float slipX = fract(lon / 6.28318 * 8.0) - 0.5;
    float slipBox = step(abs(slipX), 0.18) * step(0.28, v) * step(v, 0.84);
    float slipRim = drawLine(abs(slipX) - 0.18, 0.016) * step(0.28, v) * step(v, 0.84);
    float bars = step(abs(slipX), 0.10) * drawLine(fract(v * 14.0) - 0.5, 0.08) * slipBox;
    motif = slipRim * 1.1 + bars * 0.75 + drawLine(v - 0.95, 0.008);
  } else if (uStyleId == 6) {
    motif = hexEdge(vec2(lon * 2.8, v * 8.5)) * 0.95 + drawLine(v - 0.96, 0.010);
  } else if (uStyleId == 7) {
    float sx = fract(lon / 6.28318 * 12.0) - 0.5;
    float blade = (1.0 - smoothstep(0.015, 0.055, abs(sx))) * step(0.16, v) * step(v, 0.88);
    float guard = (1.0 - smoothstep(0.10, 0.16, abs(sx))) * drawLine(v - 0.78, 0.014);
    motif = blade * 1.15 + guard * 1.1 + drawLine(v - 0.94, 0.008);
  } else if (uStyleId == 8) {
    vec2 cr = cell(vec2(lon * 2.4, v * 6.0));
    motif = drawLine(cr.x, 0.032) * 1.05 + drawLine(v - 0.96, 0.012);
  } else {
    vec2 cr = cell(vec2(lon * 3.0, v * 7.5) + 4.0);
    motif = drawLine(v - 0.97, 0.010) * 1.4 + drawLine(v - 0.92, 0.005) + drawLine(v - 0.24, 0.005) + drawLine(cr.x, 0.018) * 0.45;
  }

  if (uColourblindPattern > 0.5) {
    float dash = step(0.45, fract(v * 16.0));
    motif += drawLine(abs(nx) - 0.92, 0.025) * dash * 1.2;
    motif += drawLine(abs(nx) - 0.84, 0.018) * (1.0 - dash) * 0.9;
  }

  vec2 hd = vec2((lon - spin - asin(clamp(uStruck.x, -1.0, 1.0))) * 0.62, q.y - uStruck.y);
  float d = length(hd);
  float ring = 0.0;
  if (uSince >= 0.0) {
    for (int i = 0; i < 3; i++) {
      float sHit = uSince - float(i) * 0.11;
      if (sHit > 0.0) {
        float e = (d - sHit * 1.5) * 16.0;
        ring += exp(-e * e) * exp(-sHit * 3.2) * (1.0 - 0.28 * float(i));
      }
    }
    // The hit hot-spot is the strobe part: squared gain removes it from the subdued ripple.
    ring += exp(-d * d * 30.0) * exp(-uSince * 9.0) * 1.8 * uRippleGain;
    ring *= uMotionScale;
    ring *= uRippleGain;
  }

  float cr = 0.0;
  if (uLow > 0.01) {
    vec2 wob = vec2(vnoise(hd * 9.0), vnoise(hd * 9.0 + 7.0)) * 0.25;
    float reach = clamp(uLow, 0.0, 1.2) * 0.95;
    cr = drawLine(cell(hd * 5.0 + wob + 11.0).x, 0.030) * (1.0 - smoothstep(reach - 0.20, reach, d));
    cr += drawLine(cell(hd * 11.0 + wob + 2.0).x, 0.030) * (1.0 - smoothstep(reach * 0.5 - 0.12, reach * 0.5, d)) * 0.7;
    // Cracks never cross the fighter's face (uFace = centre.xy, radii.zw in shell space).
    float faceMask = smoothstep(0.75, 1.15, length((q - uFace.xy) / max(uFace.zw, vec2(1e-3))));
    cr *= (uSide > 0.0 ? faceMask : 0.35);
  }

  float topY = 1.04 - uRaise * 1.22;
  float raiseJit = uRaise < 0.999 ? (vnoise(vec2(lon * 5.0, uTime * 4.0 * uMotionScale)) - 0.5) * 0.05 * (1.0 - uRaise) : 0.0;
  float shown = smoothstep(topY, topY + 0.05, q.y + raiseJit);
  float frontLine = exp(-abs(q.y - topY) * 34.0) * (1.0 - smoothstep(0.93, 1.0, uRaise)) * step(0.001, uRaise);

  float idle = 0.64 + 0.10 * sin(uTime * 2.2 * uMotionScale + q.y * 5.0);
  float faceClear = uSide > 0.0 ? mix(0.28, 1.0, smoothstep(0.32, 0.92, abs(nx))) : 0.52;
  faceClear = mix(faceClear, 1.0, smoothstep(0.62, 0.95, q.y) * 0.45);

  vec3 o = uAccent * motif * faceClear * idle * 0.72;
  o += mix(uTint, uAccent, 0.25) * (rim * 0.58 + pow(abs(nx), 22.0) * 0.78) * idle;
  float bodyFbm = inside > 0.001 ? fbm(vec2(lon * 2.0, v * 4.0 - uTime * 0.45 * uMotionScale)) : 0.0;
  o += uTint * (0.06 + 0.09 * bodyFbm) * (uSide > 0.0 ? 0.65 : 1.15);
  o += uAccent * ring * (0.55 + motif * 0.85);
  o *= inside;
  o += vec3(1.0, 0.95, 0.82) * cr * inside * (0.88 + 0.12 * sin(uTime * 5.0 * uMotionScale + d * 20.0));
  o += uAccent * topOrnament * 0.65;
  o += uAccent * frontLine * inside * 1.25;

  float vanish = (1.0 - smoothstep(0.0, 0.07, uShatter)) * smoothstep(0.0, 0.05, uRaise);
  o *= shown * vanish;
  float peak = max(o.r, max(o.g, o.b));
  float a = clamp(1.0 - exp(-peak * 1.05) + inside * shown * vanish * 0.05, 0.0, 0.88) * step(0.001, uRaise);
  fragColor = vec4(capPremul(o, a), a);
}
`;

/** Shader 5 (Vertex): `living_shards` instanced ballistic ward shatter shards. */
export const LIVING_SHARDS_VERT = /* glsl */ `
in vec4 aStartVel;
in vec4 aRand;
uniform float uSinceBreak;
uniform float uGravity;
uniform float uDrag;
uniform float uMotionScale;
uniform float uWorldPerPx;

flat out vec4 vRand;
out vec2 vQ;
out float vAge;
out float vFace;

void main() {
  vRand = aRand;
  vQ = vec2(position.x * 2.0, -position.y * 2.0);
  float life = 0.5 + 1.0 * aRand.z;
  vAge = uSinceBreak / life;
  float effS = max(uSinceBreak, 0.0);
  float go = (1.0 - exp(-uDrag * effS)) / max(uDrag, 0.01);
  vec2 vel = aStartVel.zw * mix(0.25, 1.0, uMotionScale);
  float grav = uGravity * mix(0.15, 1.0, uMotionScale);
  vec2 p = aStartVel.xy + vel * go + vec2(0.0, 0.5 * grav * effS * effS);
  float a = aRand.y * 40.0 + effS * (aRand.y - 0.5) * 24.0 * uMotionScale;
  float tumble = effS * (5.0 + 13.0 * aRand.w) * uMotionScale + aRand.x * 30.0;
  vFace = cos(tumble);
  vec2 e = vec2(vQ.x, vQ.y * (0.25 + 0.75 * abs(vFace)));
  float sz = mix(2.4, 14.0, aRand.x * aRand.x * aRand.x);
  e.x *= 1.0 + 0.9 * aRand.w;
  e.y *= 0.65;
  float alive = step(0.0, uSinceBreak) * step(vAge, 1.0);
  vec2 p2d = p + mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * e * sz * alive;
  vec3 worldOff = vec3(p2d.x * uWorldPerPx, -p2d.y * uWorldPerPx, 0.0);
  gl_Position = projectionMatrix * modelViewMatrix * vec4(worldOff, 1.0);
}
`;

/** Shader 5 (Fragment): `living_shards` triangular shard SDF with tumble glint. */
export const LIVING_SHARDS_FRAG = /* glsl */ `
precision highp float;
uniform vec3 uDark;
uniform vec3 uLight;

flat in vec4 vRand;
in vec2 vQ;
in float vAge;
in float vFace;
out vec4 fragColor;
${PREMUL_CAP_GLSL}
void main() {
  float top = (vRand.y - 0.5) * 1.4;
  float d = max(
    -vQ.y - 0.9,
    max(
      dot(vQ - vec2(1.0, -0.9), normalize(vec2(1.9, 1.0 - top))),
      dot(vQ - vec2(-1.0, -0.9), normalize(vec2(-1.9, 1.0 + top)))
    )
  ) + 1.0;
  float aa = max(fwidth(d), 0.01);
  float body = 1.0 - smoothstep(1.0 - aa * 1.5, 1.0, d);
  float edge = smoothstep(0.80, 0.98, d) * body;
  float glint = pow(abs(vFace), 8.0);
  vec3 c = mix(uDark, uLight, 0.25 + 0.45 * vRand.w + 0.3 * vQ.x) + uLight * (edge * 0.7 + glint * 0.65);
  float f = 1.0 - smoothstep(0.55, 1.0, vAge);
  float a = body * f * 0.92;
  fragColor = vec4(capPremul(c * body * f, a), a);
}
`;

/** Shader 6: `living_bagua` foreshortened floor formation plate with 8 I-Ching trigrams. */
export const LIVING_BAGUA_FRAG = /* glsl */ `
precision highp float;
in vec2 vUv;
out vec4 fragColor;

uniform float uTime;
uniform float uPower;
uniform float uSpinScale;
uniform vec3 uTint;
uniform vec3 uAccent;
uniform float uOpacity;
uniform vec2 uPlateHalf;
${LIVING_NOISE_GLSL}${FORMATION_GROUND_GLSL}
float band(float r, float at, float w) {
  return 1.0 - smoothstep(0.0, max(w, 1e-5), abs(r - at));
}

void main() {
  if (uOpacity <= 0.001) {
    fragColor = vec4(0.0);
    return;
  }
  vec2 p = screenToFloor((vUv * 2.0 - 1.0) * uPlateHalf);
  float r = length(p);
  float aa = max(fwidth(r) * 1.3, 0.004);
  // Angular pixel footprint, so the trigram bars stay crisp but unaliased on the foreshortened plate at any DPR.
  float aaT = clamp(aa / max(r, 0.05), 0.002, 0.25);
  float spin = uTime * (0.20 + 0.22 * uPower) * uSpinScale;
  float an = atan(p.y, p.x) + spin;

  float l = band(r, 0.94, aa + 0.008) + 0.65 * band(r, 0.87, aa) + 0.65 * band(r, 0.52, aa + 0.005);
  float sec = an / 6.28318 * 8.0;
  float id = mod(floor(sec), 8.0);
  float x = fract(sec) - 0.5;
  int bits = int(id);
  for (int i = 0; i < 3; i++) {
    float at = 0.61 + 0.082 * float(i);
    float bar = band(r, at, aa + 0.016) * (1.0 - smoothstep(0.28 - aaT, 0.28 + aaT, abs(x)));
    if (((bits >> i) & 1) == 0) {
      bar *= smoothstep(0.05 - min(aaT, 0.05), 0.05 + aaT, abs(x));
    }
    l += bar * 0.85;
  }
  float a2 = atan(p.y, p.x) - spin * 1.6;
  float dash = abs(fract(a2 / 6.28318 * 12.0) - 0.675);
  l += band(r, 0.975, aa) * (1.0 - smoothstep(0.325 - aaT * 1.9, 0.325, dash));

  float sweep = 0.58 + 0.42 * pow(max(0.5 + 0.5 * cos(an - uTime * 2.2 * uSpinScale), 0.0), 3.0);
  float fogW = 1.0 - smoothstep(0.22, 1.0, r);
  float fog = fogW > 0.001 ? fogW * (0.35 + 0.65 * fbm(p * 3.0 + uTime * 0.28 * uSpinScale)) * 0.30 : 0.0;
  float k = (l * 0.62 * sweep + fog) * (0.20 + 0.72 * uPower) * (1.0 - smoothstep(0.96, 1.02, r)) * uOpacity;
  vec3 col = uTint * k + uAccent * max(l, 0.0) * 0.14 * uPower * uOpacity;
  fragColor = vec4(col, 0.0);
}
`;

/**
 * Shader 7: `living_piece` extracted weapon sprite with qi aura OR, when the fighter still holds the painted
 * weapon, a translucent additive qi projection of a blade (`alpha = 0`: it never hides what is behind it).
 */
export const LIVING_PIECE_FRAG = /* glsl */ `
precision highp float;
in vec2 vUv;
out vec4 fragColor;

uniform sampler2D uTexture;
uniform vec2 uTexelSize;
uniform float uTime;
uniform float uPower;
uniform vec3 uTint;
uniform vec3 uBright;
uniform float uFlash;
uniform float uProceduralBlade;
${LIVING_NOISE_GLSL}

void main() {
  if (uProceduralBlade > 0.5) {
    vec2 p = vUv;
    float y = abs(p.y - 0.5);
    float taper = smoothstep(0.18, 0.30, p.x) * (1.0 - smoothstep(0.76, 0.96, p.x));
    float bladeW = mix(0.015, 0.11, taper);
    float blade = (1.0 - smoothstep(bladeW * 0.4, bladeW + 0.02, y)) * step(0.18, p.x) * step(p.x, 0.97);
    float core = (1.0 - smoothstep(0.0, max(bladeW * 0.45, 1e-5), y)) * step(0.20, p.x) * step(p.x, 0.95);
    float guard = (1.0 - smoothstep(0.01, 0.025, abs(p.x - 0.20))) * (1.0 - smoothstep(0.16, 0.24, y));
    float hilt = (1.0 - smoothstep(0.02, 0.05, y)) * step(0.05, p.x) * step(p.x, 0.20);
    float halo = exp(-y * 12.0) * smoothstep(0.08, 0.30, p.x) * (1.0 - smoothstep(0.85, 1.0, p.x));
    float solid = clamp(max(blade, max(guard, hilt)), 0.0, 1.0);
    float n = (solid + halo) > 0.001 ? fbm(p * vec2(8.0, 12.0) - vec2(uTime * 4.0, 0.0)) : 0.0;
    vec3 col = mix(uTint, uBright, clamp(core * 0.60 + 0.30 * n, 0.0, 1.0)) * solid * (0.34 + 0.26 * n);
    col += uTint * halo * (0.28 + 0.42 * uPower) * (0.7 + 0.3 * n);
    col += vec3(1.0, 0.94, 0.82) * solid * clamp(uFlash, 0.0, 0.5) * 0.5;
    fragColor = vec4(min(col, vec3(0.72)), 0.0);
  } else {
    vec4 c = sampleTopDown(uTexture, vUv);
    float nearA = sampleTopDownLod(uTexture, vUv, 3.0).a;
    float farA = sampleTopDownLod(uTexture, vUv, 5.0).a;
    vec2 p = vUv / max(uTexelSize, vec2(1e-4));
    float n = farA > 0.001 ? fbm(p * 0.045 + vec2(-uTime * 1.6, uTime * 2.2)) : 0.0;
    float run = 0.6 + 0.4 * sin((p.x - p.y) * 0.05 - uTime * 9.0);
    vec3 hot = mix(uTint, uBright, nearA * 0.6);
    vec3 g = hot * (nearA * 0.9 * run + farA * 1.4 * smoothstep(0.25, 0.75, n)) * (0.15 + 0.95 * uPower);
    vec3 o = c.rgb * c.a * (1.0 + 0.45 * uPower) + g * (1.0 - 0.7 * c.a) + vec3(1.0, 0.92, 0.74) * c.a * clamp(uFlash, 0.0, 0.5);
    fragColor = vec4(o, clamp(c.a + max(g.r, max(g.g, g.b)) * 0.25 * (1.0 - c.a), 0.0, 1.0));
  }
}
`;

/** Shader 8: `living_realm_presence` tasteful 5-tier atmospheric aura behind mortal cultivators (alpha <= 0.52). */
export const LIVING_REALM_PRESENCE_FRAG = /* glsl */ `
precision highp float;
in vec2 vUv;
out vec4 fragColor;

uniform int uTier;
uniform float uTime;
uniform float uBrightness;
uniform float uMotionScale;
uniform vec3 uPrimary;
uniform vec3 uSecondary;
uniform vec3 uTertiary;
uniform vec3 uHot;
uniform vec2 uCoreUv;
uniform vec2 uAboveUv;
uniform float uSeed;
uniform float uOpacity;
${LIVING_NOISE_GLSL}${PREMUL_CAP_GLSL}
float starMotes(vec2 uv, float tm, float s, float scaleX, float scaleY, float density) {
  vec2 gp = vec2(uv.x * scaleX + sin(uv.y * 5.0 + tm * 0.9 + s) * 0.32, uv.y * scaleY + tm * 0.48);
  vec2 c = floor(gp);
  vec2 f = fract(gp) - 0.5;
  float rnd = hash12(c + vec2(s * 3.7, s * 2.1));
  float on = step(1.0 - density, rnd);
  vec2 jit = vec2(hash12(c + 13.1) - 0.5, hash12(c + 29.7) - 0.5) * 0.58;
  float d = length(f - jit);
  float glow = exp(-d * d * 42.0) * on;
  float tw = 0.55 + 0.45 * sin(tm * 3.6 + rnd * 25.0);
  return glow * tw;
}

void main() {
  if (uOpacity <= 0.001 || uBrightness <= 0.001) {
    fragColor = vec4(0.0);
    return;
  }
  float tm = uTime * uMotionScale;
  float gx = smoothstep(0.01, 0.19, vUv.x) * smoothstep(0.01, 0.19, 1.0 - vUv.x);
  float gy = smoothstep(0.01, 0.18, vUv.y) * smoothstep(0.01, 0.18, 1.0 - vUv.y);
  float edgeGuard = gx * gy;
  if (edgeGuard <= 0.001) {
    fragColor = vec4(0.0);
    return;
  }

  vec2 cCore = vUv - uCoreUv;
  vec2 cAbove = vUv - uAboveUv;
  vec2 cMid = vUv - vec2(0.50, 0.52);

  float n1 = fbm(vec2(vUv.x * 3.8 + uSeed * 1.1, vUv.y * 3.2 + tm * 0.34));
  float n2 = fbm(vec2(vUv.x * 6.8 - uSeed * 1.7 + n1 * 0.65, vUv.y * 5.4 + tm * 0.62));

  float braidT = clamp(0.5 + 0.5 * sin(vUv.x * 5.5 + n1 * 3.8 - tm * 0.45), 0.0, 1.0);
  float braidT2 = clamp(0.5 + 0.5 * cos(vUv.y * 4.8 - n2 * 3.2 + tm * 0.38), 0.0, 1.0);
  vec3 elemMix = mix(uPrimary, uSecondary, braidT * 0.58);
  elemMix = mix(elemMix, uTertiary, braidT2 * 0.28);

  float breath = 0.90 + 0.10 * sin(tm * 1.85 + uSeed);
  vec3 rgb = vec3(0.0);
  float alpha = 0.0;

  if (uTier <= 0) {
    float r = length(vec2(cCore.x * 2.2, cCore.y * 1.7));
    float env = exp(-r * r * 2.4) * (1.0 - smoothstep(0.18, 0.85, r));
    float wisp = smoothstep(0.32, 0.82, n1 * 0.62 + n2 * 0.38);
    float motes = starMotes(vUv, tm, uSeed, 10.0, 12.0, 0.16) * env;
    rgb = elemMix * (env * wisp * 0.44) + uHot * (motes * 0.52);
    alpha = env * wisp * 0.10;
  } else if (uTier == 1) {
    float swayX = cMid.x + sin(vUv.y * 5.5 + tm * 1.15 + uSeed) * 0.035;
    float r = length(vec2(swayX * 2.1, cMid.y * 1.45));
    float env = exp(-r * r * 1.85) * (1.0 - smoothstep(0.20, 0.92, r));
    float riseFade = smoothstep(0.08, 0.45, vUv.y) * (1.0 - smoothstep(0.68, 0.96, vUv.y));
    float ribbons = 0.0;
    if (env * riseFade > 0.001) {
      float silkA = fbm(vec2(swayX * 6.0 + uSeed, vUv.y * 2.6 + tm * 0.55));
      float silkB = fbm(vec2(swayX * 11.0 - uSeed, vUv.y * 4.2 + tm * 0.82));
      ribbons = pow(smoothstep(0.28, 0.84, silkA * 0.64 + silkB * 0.36), 1.25);
    }
    float motes = starMotes(vUv, tm, uSeed + 3.0, 12.0, 14.0, 0.22) * env;
    rgb = elemMix * (env * ribbons * riseFade * 0.68 + env * 0.14);
    rgb += uHot * (sq(ribbons) * env * riseFade * 0.28 + motes * 0.62);
    alpha = env * ribbons * riseFade * 0.15;
  } else if (uTier == 2) {
    vec3 goldC = mix(vec3(1.0, 0.84, 0.42), uHot, 0.38);
    float r = length(vec2(cCore.x * 2.35, cCore.y * 2.15));
    float pulse = 0.92 + 0.08 * sin(tm * 2.4 + uSeed);
    float coreSun = exp(-r * r * 16.0) * 0.95 * pulse;
    float innerCorona = exp(-r * r * 4.2) * (0.58 + 0.52 * n2);
    float outerVeil = exp(-r * r * 1.65) * (1.0 - smoothstep(0.18, 0.95, r)) * (0.42 + 0.58 * n1);
    float ang = atan(cCore.y, cCore.x);
    float rays = pow(max(0.5 + 0.5 * cos(ang * 6.0 - tm * 0.65 + n1 * 2.4), 0.0), 3.0) * exp(-r * 2.8) * smoothstep(0.05, 0.22, r);
    float motes = starMotes(vUv, tm, uSeed + 7.0, 13.0, 14.0, 0.24) * exp(-r * r * 1.8);
    rgb = elemMix * (outerVeil * 0.52 + rays * 0.36);
    rgb += goldC * (innerCorona * 0.68 + coreSun * 0.72 + rays * 0.32);
    rgb += vec3(1.0, 0.98, 0.90) * (coreSun * 0.58 + motes * 0.65);
    alpha = (outerVeil * 0.14 + innerCorona * 0.12);
  } else if (uTier == 3) {
    float rCrown = length(vec2(cAbove.x * 2.3, cAbove.y * 2.4));
    float crownMist = exp(-rCrown * rCrown * 2.6) * (0.48 + 0.62 * n2);
    float crownGlow = exp(-rCrown * rCrown * 9.5) * (0.65 + 0.35 * n1);
    float rBody = length(vec2(cMid.x * 1.95, cMid.y * 1.45));
    float veil = exp(-rBody * rBody * 1.75) * smoothstep(0.24, 0.84, n1 * 0.65 + n2 * 0.35);
    float starField = starMotes(vUv, tm * 0.85, uSeed + 11.0, 15.0, 16.0, 0.34) * (exp(-rCrown * rCrown * 1.5) * 1.15 + veil * 0.55);
    float bodyFalloff = exp(-rBody * rBody * 1.8);
    float wispsUp = bodyFalloff > 0.001 ? pow(smoothstep(0.32, 0.86, fbm(vec2(vUv.x * 7.2 + n1 * 0.5, vUv.y * 3.8 + tm * 0.72))), 1.4) * bodyFalloff : 0.0;
    rgb = elemMix * (veil * 0.54 + crownMist * 0.58 + wispsUp * 0.42);
    rgb += mix(uSecondary, uHot, 0.55) * (crownGlow * 0.64 + wispsUp * 0.28);
    rgb += uHot * (starField * 0.95 + crownGlow * 0.35);
    alpha = (veil * 0.15 + crownMist * 0.16);
  } else {
    vec2 pCloud = vUv - vec2(0.50, 0.44);
    float rC = length(vec2(pCloud.x * 1.85, pCloud.y * 1.32));
    float ang = atan(pCloud.y, pCloud.x);
    float topLift = 1.0 - smoothstep(0.14, 0.76, vUv.y);
    float cloudEnv = exp(-rC * rC * 1.42) * (0.55 + 0.55 * topLift) * (1.0 - smoothstep(0.24, 0.98, rC));
    float heartEnv = exp(-rC * rC * 4.4);
    float billow = 0.0;
    float cloudB = 0.0;
    if (cloudEnv > 0.001 || heartEnv > 0.001) {
      vec2 warpUv = vec2(vUv.x * 3.6 + (n1 - 0.5) * 0.55 + uSeed * 0.7, vUv.y * 2.8 + tm * 0.38);
      float cloudA = fbm(warpUv);
      cloudB = fbm(warpUv * 2.15 + vec2(3.4, tm * 0.35));
      billow = smoothstep(0.24, 0.82, cloudA * 0.62 + cloudB * 0.38);
    }
    float rayEnv = exp(-rC * 1.95) * smoothstep(0.06, 0.28, rC) * (0.55 + 0.45 * topLift);
    float rays = 0.0;
    if (rayEnv > 0.001) {
      float rayN = fbm(vec2(ang * 2.5 + uSeed, rC * 2.2 - tm * 0.25));
      float rayA = pow(max(0.5 + 0.5 * cos(ang * 7.0 + rayN * 2.8 - tm * 0.24), 0.0), 3.2);
      float rayB = pow(max(0.5 + 0.5 * cos(ang * 11.0 - rayN * 2.2 + tm * 0.18), 0.0), 4.0);
      rays = (rayA * 0.68 + rayB * 0.42) * rayEnv;
    }
    float heart = heartEnv * (0.62 + 0.38 * cloudB);
    float n3 = cloudEnv > 0.001 ? vnoise(vec2(vUv.x * 12.0 + tm * 0.25 + uSeed, vUv.y * 9.0 + tm * 0.85)) : 0.0;
    float rimLit = pow(billow, 1.85) * cloudEnv * (0.55 + 0.45 * n3);
    float embers = starMotes(vUv, tm * 0.95, uSeed + 19.0, 14.0, 15.0, 0.30) * cloudEnv;
    vec3 cloudDeep = elemMix * 0.42;
    vec3 cloudLit = mix(elemMix, uSecondary, 0.32);
    vec3 rayCol = mix(elemMix, uHot, 0.60);
    rgb = cloudDeep * (cloudEnv * billow * 0.42);
    rgb += cloudLit * (cloudEnv * billow * 0.56 + heart * 0.28);
    rgb += rayCol * (rays * 0.44 + rimLit * 0.38);
    rgb += uHot * (heart * 0.22 + embers * 0.86 + rays * 0.16);
    alpha = cloudEnv * billow * 0.22;
  }

  float calmMult = mix(0.76, 1.0, uMotionScale);
  float vis = clamp(uBrightness, 0.0, 1.2) * breath * calmMult * edgeGuard * uOpacity;
  alpha = max(alpha, 1.0 - exp(-max(rgb.r, max(rgb.g, rgb.b))));
  float a = clamp(alpha * vis, 0.0, 0.52);
  fragColor = vec4(capPremul(rgb * vis, a), a);
}
`;
