/**
 * Ported GLSL shaders (5-10 of 17):
 * `vfx_blade_arc`, `vfx_energy_bolt`, `vfx_ink_ribbon`, `vfx_ink_ring`,
 * `vfx_projectile_sprite`, `vfx_prop_burn`.
 */

import { FIGHT_QUAD_VERT, type FightShaderDef } from "./common.js";

/** #5 `vfx_blade_arc` — 163-degree crescent steel-qi blade slash. */
export const VFX_BLADE_ARC_FRAG = /* glsl */ `
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uFlipDir;
  uniform float uReducedMotion;
  uniform vec3 uInkColor;
  uniform vec3 uMidColor;
  uniform vec3 uCoreColor;
  uniform float uArcWidth;
  uniform float uSeed;
  uniform float uEnergyBoost;
  uniform float uModAlpha;
  varying vec2 vUv;

  const float HALF_ARC_RAD = 1.42;
  const float OUTER_RADIUS = 0.86;
  const vec3 SUMI_STEEL = vec3(0.06, 0.075, 0.095);

  float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
  }

  float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
  }

  float fbm2(vec2 p) {
    return 0.62 * valueNoise(p) + 0.38 * valueNoise(p * 2.15 + vec2(3.1, 6.4));
  }

  void main() {
    vec2 p = (vUv - vec2(0.5)) * 2.0;
    float r = length(p);
    float dirS = mix(-1.0, 1.0, step(0.0, uFlipDir));
    float ang = atan(p.y, p.x) * dirS;
    float reduced = step(0.5, uReducedMotion);

    float arcU = (ang + HALF_ARC_RAD) / (2.0 * HALF_ARC_RAD);
    float inArcSpan = smoothstep(-0.02, 0.05, arcU) * (1.0 - smoothstep(0.95, 1.02, arcU));
    float headE = 1.0 - pow(max(1.0 - clamp(uProgress / 0.52, 0.0, 1.0), 0.0), 3.0);
    float tailE = clamp((uProgress - 0.16) / 0.84, 0.0, 1.0);
    tailE = tailE * tailE;
    float headU = mix(mix(0.08, 1.18, headE), 1.08, reduced);
    float tailU = mix(mix(-0.42, 1.04, tailE), -0.04, reduced);

    float localU = (arcU - tailU) / max(headU - tailU, 0.01);
    float sweepEnv = inArcSpan * (1.0 - smoothstep(0.90, 1.02, localU)) * smoothstep(-0.05, 0.28, localU);
    float tipProfile = pow(max(sin(clamp(arcU, 0.0, 1.0) * 3.14159265), 0.0), 0.72);
    float sweepTaper = pow(max(clamp(localU / 0.45, 0.0, 1.0), 0.0), 0.55);
    float localW = uArcWidth * tipProfile * mix(1.0, sweepTaper, 0.55 * (1.0 - reduced));

    float rOuter = OUTER_RADIUS - (1.0 - tipProfile) * 0.06;
    float rInner = max(0.08, rOuter - localW);
    float streaks = 0.62 * fbm2(vec2(arcU * 4.2 - uProgress * 2.4 + uSeed * 1.1, r * 18.0 + uSeed * 0.6))
      + 0.38 * valueNoise(vec2(arcU * 9.5 - uProgress * 4.0 + uSeed * 2.3, r * 30.0));

    float outerEdge = 1.0 - smoothstep(rOuter - 0.018, rOuter + 0.016, r);
    float innerWobble = (streaks - 0.5) * localW * 0.42;
    float innerEdge = smoothstep(rInner - 0.03 + innerWobble, rInner + localW * 0.38 + innerWobble, r);
    float bodyMask = outerEdge * innerEdge;
    float radT = clamp((r - rInner) / max(rOuter - rInner, 0.01), 0.0, 1.0);

    float dryThresh = clamp((1.0 - smoothstep(0.08, 0.64, localU)) * 0.78 + (1.0 - smoothstep(0.0, 0.55, radT)) * 0.45, 0.0, 0.88);
    float dryKeep = smoothstep(dryThresh - 0.16, dryThresh + 0.14, streaks);

    float edgeRazor = smoothstep(0.68, 0.92, radT) * outerEdge * smoothstep(0.12, 0.58, localU);
    float innerShimmer = smoothstep(0.32, 0.84, radT) * (0.55 + 0.45 * sin(arcU * 14.0 - uProgress * 8.0 + uSeed)) * (0.65 + 0.35 * streaks);
    float midBand = smoothstep(0.16, 0.72, radT) * (0.74 + 0.26 * streaks);
    float eb = uEnergyBoost;
    float boostHi = max(0.0, eb - 1.0);
    float outerAura = (1.0 - smoothstep(rOuter - 0.015, rOuter + 0.068 + boostHi * 0.032, r))
      * smoothstep(rInner - 0.04, rOuter, r) * tipProfile * sweepEnv * (0.46 * (0.80 + 0.22 * eb));

    vec3 darkWake = mix(SUMI_STEEL, uInkColor, 0.74);
    vec3 whiteGoldEdge = mix(uCoreColor, vec3(1.0, 0.98, 0.90), clamp(0.38 + boostHi * 0.36, 0.30, 0.78));
    vec3 rgb = mix(darkWake, uMidColor * ((1.06 + 0.28 * streaks) * (0.84 + 0.16 * eb)), clamp(midBand, 0.0, 1.0));
    rgb += uMidColor * (innerShimmer * 0.28 * eb);
    rgb = mix(rgb, whiteGoldEdge * (1.00 + 0.24 * eb), clamp(edgeRazor * (0.90 + 0.12 * eb), 0.0, 1.0));
    rgb += whiteGoldEdge * (edgeRazor * boostHi * 0.30);

    float env = smoothstep(0.0, 0.06, uProgress) * (1.0 - smoothstep(0.76, 1.0, uProgress));
    float quadClip = 1.0 - smoothstep(0.89, 0.99, r);
    float alpha = clamp(max(bodyMask * dryKeep * sweepEnv, outerAura) * env * quadClip * uOpacity, 0.0, 1.0);
    gl_FragColor = vec4(rgb, alpha * uModAlpha);
  }
`;

/** #6 `vfx_energy_bolt` — 4-mode procedural projectile (comet, crescent, lance, swirl ribbon). */
export const VFX_ENERGY_BOLT_FRAG = /* glsl */ `
  uniform float uTime;
  uniform float uMode;
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uSeed;
  uniform float uReducedMotion;
  uniform float uEnergyBoost;
  uniform vec3 uInkColor;
  uniform vec3 uMidColor;
  uniform vec3 uCoreColor;
  uniform float uModAlpha;
  varying vec2 vUv;

  const float PI_VAL = 3.14159265;

  float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
  }

  float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
  }

  float fbm2(vec2 p) { return 0.62 * valueNoise(p) + 0.38 * valueNoise(p * 2.13 + vec2(4.3, 1.9)); }
  float fbm3(vec2 p) { return 0.54 * valueNoise(p) + 0.30 * valueNoise(p * 2.07 + vec2(3.7, 5.1)) + 0.16 * valueNoise(p * 4.21 + vec2(8.2, 2.4)); }

  vec4 evalComet(vec2 uv, float flowT, float s) {
    float dh = length(vec2((uv.x - 0.72) * 1.48, (uv.y - 0.50) * 2.12));
    float n1 = fbm3(vec2(uv.x * 5.2 - flowT * 1.55 + s * 1.31, (uv.y - 0.50) * 6.4 + s * 0.73));
    float n2 = fbm2(vec2(uv.x * 10.6 - flowT * 2.35 + s * 2.17, (uv.y - 0.50) * 10.8));
    float orbCore = 1.0 - smoothstep(0.06, 0.24, dh + (n1 - 0.5) * 0.06);
    float orbBody = 1.0 - smoothstep(0.16, 0.44, dh + (n1 - 0.5) * 0.14);
    float orbHalo = 1.0 - smoothstep(0.24, 0.68, dh + (n1 - 0.5) * 0.16);
    float tailU = clamp((uv.x - 0.04) / 0.70, 0.0, 1.0);
    float tailEnv = smoothstep(0.0, 0.22, tailU) * (1.0 - smoothstep(0.70, 0.80, uv.x));
    float spineY = 0.50 + sin(uv.x * 10.5 - flowT * 2.5 + s) * 0.062 * (1.0 - tailU);
    float halfW = mix(0.045, 0.255, pow(max(tailU, 0.0), 0.62));
    float dyTail = abs(uv.y - spineY);
    float tailBody = (1.0 - smoothstep(halfW * 0.20, halfW * (0.95 + 0.48 * n1), dyTail)) * tailEnv * smoothstep(0.18, 0.76, n1 * 0.64 + n2 * 0.36 + tailU * 0.34);
    float tailCore = (1.0 - smoothstep(0.0, halfW * 0.34, dyTail)) * tailEnv * pow(max(tailU, 0.0), 1.15) * (0.60 + 0.40 * n2);
    return vec4(clamp(max(orbBody, tailBody * 0.92) + orbHalo * 0.38, 0.0, 1.0), clamp(max(orbBody * 0.96, tailBody * 0.86) + orbHalo * 0.24, 0.0, 1.0), clamp(max(orbCore, tailCore * 0.82), 0.0, 1.0), clamp(orbHalo * 0.54 + tailBody * 0.26, 0.0, 1.0));
  }

  vec4 evalCrescent(vec2 uv, float flowT, float s) {
    float yC = (uv.y - 0.50) * 2.0;
    float y2 = yC * yC;
    float tipEnv = pow(max(clamp(1.0 - y2 / 0.82, 0.0, 1.0), 0.0), 0.62);
    float thick = mix(0.032, 0.245, tipEnv);
    float dx = (0.82 - 0.56 * y2) - uv.x;
    float windN = fbm3(vec2(uv.x * 7.2 - flowT * 2.75 + s * 1.13, yC * 6.2 + s * 0.89));
    float fineN = valueNoise(vec2(uv.x * 16.0 - flowT * 4.1 + s * 2.71, yC * 14.0));
    float leadFront = smoothstep(-0.024, 0.012, dx);
    float leadRazor = leadFront * (1.0 - smoothstep(0.010, 0.068 * max(0.32, tipEnv), dx)) * tipEnv;
    float body = leadFront * (1.0 - smoothstep(thick * 0.42, thick * (1.04 + 0.36 * windN), dx)) * smoothstep(0.02, 0.16, tipEnv);
    float wakeLen = mix(0.10, 0.58, pow(max(tipEnv, 0.0), 0.72));
    float wake = smoothstep(0.01, 0.09, dx) * (1.0 - smoothstep(wakeLen * 0.32, wakeLen, dx)) * smoothstep(0.24, 0.78, windN * 0.62 + fineN * 0.38) * smoothstep(0.03, 0.20, tipEnv);
    float frontAura = (1.0 - smoothstep(0.0, 0.088, abs(dx))) * tipEnv * 0.44;
    float innerGlow = body * smoothstep(0.56, 1.0, 1.0 - dx / max(thick, 0.02)) * 0.58;
    return vec4(clamp(max(body, wake * 0.82) + frontAura * 0.58, 0.0, 1.0), clamp(body * (0.72 + 0.28 * windN) + wake * 0.68, 0.0, 1.0), clamp(leadRazor * 1.15 + innerGlow, 0.0, 1.0), clamp(frontAura + wake * 0.34, 0.0, 1.0));
  }

  vec4 evalLance(vec2 uv, float flowT, float s) {
    float yAbs = abs(uv.y - 0.50);
    float headW = 0.148 * pow(max(clamp((0.90 - uv.x) / 0.20, 0.0, 1.0), 0.0), 0.80) * (1.0 - smoothstep(0.89, 0.92, uv.x));
    float shaftW = mix(0.018, 0.090, pow(max(clamp((uv.x - 0.04) / 0.68, 0.0, 1.0), 0.0), 0.66));
    float lanceW = mix(shaftW, headW, smoothstep(0.64, 0.72, uv.x)) * (1.0 - smoothstep(0.89, 0.925, uv.x)) * smoothstep(0.03, 0.12, uv.x);
    float streakN = fbm3(vec2(uv.x * 9.0 - flowT * 3.3 + s * 1.71, (uv.y - 0.50) * 14.0 + s * 0.63));
    float core = 1.0 - smoothstep(0.0, max(0.006, lanceW * 0.44), yAbs);
    float body = 1.0 - smoothstep(max(0.008, lanceW * 0.34), max(0.016, lanceW * (1.06 + 0.38 * streakN)), yAbs);
    float halo = (1.0 - smoothstep(max(0.014, lanceW * 0.68), max(0.042, lanceW * 2.25), yAbs)) * smoothstep(0.06, 0.34, uv.x) * (1.0 - smoothstep(0.88, 0.95, uv.x));
    float glint = (1.0 - smoothstep(0.04, 0.32, length(vec2((uv.x - 0.76) * 2.15, (uv.y - 0.50) * 3.10)))) * 0.72;
    return vec4(clamp(body * (0.76 + 0.24 * streakN) + halo * 0.46 + glint * 0.48, 0.0, 1.0), clamp(body * 0.92 + halo * 0.32, 0.0, 1.0), clamp(core * 1.12 + glint * 0.82, 0.0, 1.0), clamp(halo * 0.62 + glint * 0.52, 0.0, 1.0));
  }

  vec4 evalRibbon(vec2 uv, float flowT, float s) {
    float xEnv = smoothstep(0.03, 0.24, uv.x) * (1.0 - smoothstep(0.76, 0.94, uv.x));
    float phase = uv.x * 13.2 - flowT * 3.0 + s * 1.91;
    float amp = mix(0.055, 0.165, sin(clamp(uv.x, 0.0, 1.0) * PI_VAL));
    float y1 = 0.50 + sin(phase) * amp;
    float y2 = 0.50 + sin(phase + PI_VAL) * amp * 0.88;
    float mistN = fbm3(vec2(uv.x * 5.0 - flowT * 1.6 + s * 0.83, (uv.y - 0.50) * 6.0 + s * 1.41));
    float sparkN = valueNoise(vec2(uv.x * 22.0 - flowT * 3.4 + s * 3.13, (uv.y - 0.50) * 20.0 + s * 2.27));
    float w1 = mix(0.024, 0.068, 0.5 + 0.5 * cos(phase)) * (0.76 + 0.34 * mistN);
    float w2 = mix(0.020, 0.058, 0.5 + 0.5 * cos(phase + PI_VAL)) * (0.76 + 0.34 * mistN);
    float s1 = (1.0 - smoothstep(w1 * 0.22, w1, abs(uv.y - y1))) * xEnv;
    float s2 = (1.0 - smoothstep(w2 * 0.22, w2, abs(uv.y - y2))) * xEnv * 0.88;
    float c1 = (1.0 - smoothstep(0.0, w1 * 0.36, abs(uv.y - y1))) * xEnv;
    float c2 = (1.0 - smoothstep(0.0, w2 * 0.32, abs(uv.y - y2))) * xEnv * 0.78;
    float mistEnv = (1.0 - smoothstep(0.06, 0.34, abs(uv.y - 0.50))) * xEnv * (0.36 + 0.64 * mistN);
    float sparkVal = max(smoothstep(0.74, 0.96, sparkN), 0.0);
    float sparkles = (sparkVal * sparkVal) * mistEnv * 1.28;
    return vec4(clamp(max(max(s1, s2), mistEnv * 0.64) + sparkles * 0.65, 0.0, 1.0), clamp(max(s1, s2) * 0.94 + mistEnv * 0.50, 0.0, 1.0), clamp(max(c1, c2) + sparkles, 0.0, 1.0), clamp(mistEnv * 0.60 + sparkles * 0.45, 0.0, 1.0));
  }

  void main() {
    float reduced = step(0.5, uReducedMotion);
    float flowT = mix(uTime * 2.6 + uProgress * 2.8, uProgress * 0.45, reduced);
    int mode = int(floor(uMode + 0.5));
    vec4 res = vec4(0.0);
    if (mode == 0) {
      res = evalComet(vUv, flowT, uSeed);
    } else if (mode == 1) {
      res = evalCrescent(vUv, flowT, uSeed);
    } else if (mode == 2) {
      res = evalLance(vUv, flowT, uSeed);
    } else if (mode == 3) {
      res = evalRibbon(vUv, flowT, uSeed);
    }
    float quadGuard = smoothstep(0.02, 0.12, vUv.x) * (1.0 - smoothstep(0.91, 0.985, vUv.x))
      * smoothstep(0.02, 0.13, vUv.y) * (1.0 - smoothstep(0.87, 0.98, vUv.y));
    float eb = uEnergyBoost;
    float boostHi = max(0.0, eb - 1.0);
    vec3 outerTint = mix(uInkColor, uMidColor * (0.72 * mix(0.92, 1.24, clamp(eb - 0.75, 0.0, 1.0))), 0.58);
    vec3 rgb = mix(outerTint, uMidColor * (1.18 * (0.84 + 0.16 * eb)), clamp(res.y * (1.00 + 0.14 * eb), 0.0, 1.0));
    vec3 hotCore = mix(uCoreColor, vec3(1.0, 0.98, 0.92), clamp(boostHi * 0.42, 0.0, 0.48));
    rgb = mix(rgb, hotCore * (1.02 + 0.22 * eb), clamp(res.z * (0.86 + 0.14 * eb), 0.0, 1.0));
    rgb += uMidColor * (res.w * 0.24 * eb) + hotCore * (res.z * boostHi * 0.30);
    float env = smoothstep(0.0, 0.09, uProgress) * (1.0 - smoothstep(0.82, 1.0, uProgress));
    float finalA = clamp(clamp(res.x + res.w * boostHi * 0.34, 0.0, 1.0) * quadGuard * env * uOpacity, 0.0, 1.0);
    gl_FragColor = vec4(rgb, finalA * uModAlpha);
  }
`;

/** #7 `vfx_ink_ribbon` — sumi-ink & mineral pigment calligraphic brush ribbon. */
export const VFX_INK_RIBBON_FRAG = /* glsl */ `
  uniform float uHeadT;
  uniform float uTailT;
  uniform float uOpacity;
  uniform float uReducedMotion;
  uniform vec3 uInkColor;
  uniform vec3 uMidColor;
  uniform vec3 uCoreColor;
  uniform float uBristleSeed;
  uniform float uDryBrush;
  uniform float uModAlpha;
  varying vec2 vUv;

  const vec3 SUMI_DEEP = vec3(0.067, 0.047, 0.039);

  float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
  }

  float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
  }

  void main() {
    float uX = vUv.x;
    float uY = vUv.y;
    float distCenter = abs(uY - 0.5) * 2.0;
    float localT = (uX - uTailT) / max(uHeadT - uTailT, 0.004);
    float travelEnv = (1.0 - smoothstep(0.92, 1.02, localT)) * smoothstep(-0.04, 0.24, localT)
      * smoothstep(0.0, 0.04, uX) * (1.0 - smoothstep(0.95, 1.0, uX));
    float widthProfile = max(0.06,
      pow(max(clamp(1.0 - max(localT - 0.72, 0.0) / 0.28, 0.0, 1.0), 0.0), 0.58)
      * pow(max(clamp(localT / 0.42, 0.0, 1.0), 0.0), 0.52));
    float seedOff = uBristleSeed * 13.73;
    float streakBroad = valueNoise(vec2(uX * 2.4 - seedOff * 0.3, uY * 11.0 + seedOff));
    float bristles = valueNoise(vec2(uX * 4.5 + seedOff, uY * 26.0 + seedOff * 0.5)) * 0.62 + streakBroad * 0.38;
    float effHalfW = clamp(widthProfile + (streakBroad - 0.5) * 0.14 * mix(1.0, 0.35, step(0.5, uReducedMotion)), 0.04, 1.0);
    float bodyMask = 1.0 - smoothstep(effHalfW * 0.58, effHalfW, distCenter);
    float dryThresh = clamp((1.0 - smoothstep(0.08, 0.62, localT)) * (0.45 + 0.55 * uDryBrush) * 0.72
      + smoothstep(effHalfW * 0.42, effHalfW * 0.96, distCenter) * (0.35 + 0.65 * uDryBrush) * 0.52, 0.0, 0.88);
    float dryKeep = smoothstep(dryThresh - 0.16, dryThresh + 0.14, bristles);
    float pigmentBand = 1.0 - smoothstep(effHalfW * 0.16, effHalfW * 0.78, distCenter);
    float coreFil = (1.0 - smoothstep(0.0, effHalfW * 0.34, distCenter)) * smoothstep(0.18, 0.78, localT) * (1.0 - smoothstep(0.92, 1.01, localT));
    vec3 rgb = mix(mix(SUMI_DEEP, uInkColor, 0.74), mix(uMidColor * 0.94, uCoreColor, 0.12), clamp(pigmentBand * (0.74 + 0.26 * bristles), 0.0, 1.0));
    rgb = mix(rgb, uCoreColor, clamp(coreFil * 0.88, 0.0, 0.92));
    gl_FragColor = vec4(rgb, clamp(bodyMask * dryKeep * travelEnv * uOpacity, 0.0, 1.0) * uModAlpha);
  }
`;

/** #8 `vfx_ink_ring` — 1 to 3 concentric wet sumi-ink ripple rings. */
export const VFX_INK_RING_FRAG = /* glsl */ `
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uReducedMotion;
  uniform vec3 uRingColor;
  uniform vec3 uCoreColor;
  uniform float uRingCount;
  uniform float uRingThickness;
  uniform float uSeed;
  uniform float uModAlpha;
  varying vec2 vUv;

  const vec3 SUMI_OUTER = vec3(0.075, 0.052, 0.042);

  float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
  }

  float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
  }

  float fbm2(vec2 p) { return 0.60 * valueNoise(p) + 0.40 * valueNoise(p * 2.17 + vec2(5.2, 1.3)); }

  vec2 evalRing(float r, float ang, float pRing, float baseThick, float s, float grain, float reduced) {
    float alive = step(0.001, pRing) * (1.0 - step(1.0, pRing));
    float eased = 1.0 - pow(max(1.0 - clamp(pRing, 0.0, 1.0), 0.0), 3.0);
    float targetR = mix(mix(0.14, 0.86, eased), mix(0.36, 0.72, eased), reduced);
    float wobble = sin(ang * 3.0 + s * 1.7) * 0.45 + cos(ang * 5.0 - s * 2.3) * 0.32 + sin(ang * 8.0 + s * 3.9) * 0.23;
    float thick = max(baseThick * mix(1.20, 0.42, eased) * (0.82 + 0.32 * cos(ang * 2.0 + s * 1.1)), 0.008);
    float dist = abs(r - (targetR + wobble * 0.032));
    float body = 1.0 - smoothstep(thick * 0.32, thick + (grain - 0.5) * thick * 0.95, dist);
    float core = 1.0 - smoothstep(0.0, thick * 0.36, dist);
    float fadeIn = smoothstep(0.0, 0.14, pRing);
    float erodeT = smoothstep(0.42, 0.98, pRing);
    float erosion = smoothstep(erodeT * 0.86 - 0.12, erodeT * 0.86 + 0.18, grain);
    return vec2(body * fadeIn * (1.0 - smoothstep(0.76, 1.0, pRing)) * mix(1.0, erosion, 0.78) * alive, core * fadeIn * (1.0 - smoothstep(0.55, 0.92, pRing)) * alive);
  }

  void main() {
    vec2 p = (vUv - vec2(0.5)) * 2.0;
    float r = length(p);
    float ang = atan(p.y, p.x);
    float reduced = step(0.5, uReducedMotion);
    float grain = fbm2(p * 5.2 + vec2(uSeed * 2.31, uSeed * 1.47));
    vec2 r1 = evalRing(r, ang, uProgress, uRingThickness, uSeed, grain, reduced);
    vec2 r2 = evalRing(r, ang, clamp((uProgress - 0.16) / 0.84, 0.0, 1.0), uRingThickness * 0.78, uSeed + 7.4, grain, reduced) * smoothstep(1.35, 1.65, uRingCount);
    vec2 r3 = evalRing(r, ang, clamp((uProgress - 0.32) / 0.68, 0.0, 1.0), uRingThickness * 0.62, uSeed + 14.8, grain, reduced) * smoothstep(2.35, 2.65, uRingCount);
    float totalA = clamp(r1.x + r2.x * 0.86 + r3.x * 0.74, 0.0, 1.0);
    float totalC = clamp(r1.y + r2.y * 0.80 + r3.y * 0.65, 0.0, 1.0);
    float quadClip = 1.0 - smoothstep(0.88, 0.99, r);
    vec3 rgb = mix(mix(SUMI_OUTER, uRingColor * 0.48, 0.45), uRingColor, clamp(totalA * 0.85 + grain * 0.25, 0.0, 1.0));
    rgb = mix(rgb, uCoreColor, clamp(totalC * 0.82, 0.0, 0.88));
    gl_FragColor = vec4(rgb, clamp(totalA * quadClip * uOpacity, 0.0, 1.0) * uModAlpha);
  }
`;

/** #9 `vfx_projectile_sprite` — additive black-keyed directional projectile sprite. */
export const VFX_PROJECTILE_SPRITE_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform vec3 uPrimaryColor;
  uniform vec3 uCoreColor;
  uniform vec3 uAccentColor;
  uniform float uIntensity;
  uniform float uTime;
  uniform float uShimmer;
  uniform float uReducedMotion;
  uniform float uFlashAllowed;
  uniform float uAlphaScale;
  uniform float uModAlpha;
  varying vec2 vUv;

  void main() {
    vec4 tex = texture2D(uTexture, vec2(vUv.x, 1.0 - vUv.y));
    float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
    float mask = smoothstep(0.035, 0.16, luma) * tex.a;
    vec3 energyCol = mix(uAccentColor, uPrimaryColor, smoothstep(0.12, 0.58, luma));
    energyCol = mix(energyCol, uCoreColor, smoothstep(0.55, 0.94, luma));
    float pulseOn = (1.0 - step(0.5, uReducedMotion)) * step(0.5, uFlashAllowed);
    float pulse = 1.0 + uShimmer * pulseOn * (0.5 + 0.5 * sin(vUv.x * 16.0 - uTime * 12.5));
    float edgeFeather = smoothstep(0.0, 0.05, vUv.x) * smoothstep(0.0, 0.05, 1.0 - vUv.x)
      * smoothstep(0.0, 0.06, vUv.y) * smoothstep(0.0, 0.06, 1.0 - vUv.y);
    float energyAlpha = edgeFeather * mask * max(uIntensity, 0.0) * max(uAlphaScale, 0.0);
    float finalA = clamp(energyAlpha * uModAlpha, 0.0, 1.0);
    vec3 finalRgb = energyCol * mix(0.58, 1.24, luma) * pulse * max(1.0, energyAlpha) * smoothstep(0.0, 0.01, edgeFeather);
    gl_FragColor = vec4(finalRgb, finalA);
  }
`;

/** #10 `vfx_prop_burn` — painted micro-prop tint, rim highlight & bottom-to-top spirit-fire dissolve. */
export const VFX_PROP_BURN_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform vec2 uTexelSize;
  uniform float uDissolve;
  uniform float uOpacity;
  uniform float uBurnDir;
  uniform float uSeed;
  uniform vec3 uTintColor;
  uniform float uTintStrength;
  uniform vec3 uRimColor;
  uniform float uRimStrength;
  uniform vec3 uBurnColor;
  uniform float uBlackKey;
  uniform float uModAlpha;
  varying vec2 vUv;

  const float EMBER_BAND_WIDTH = 0.14;
  const vec3 HOT_CORE_IVORY = vec3(1.0, 0.97, 0.90);

  float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
  }

  float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
  }

  float fbm2(vec2 p) { return 0.62 * valueNoise(p) + 0.38 * valueNoise(p * 2.23 + vec2(4.7, 2.1)); }

  float samplePropAlpha(vec2 uv) {
    vec4 s = texture2D(uTexture, uv);
    float a = s.a;
    if (uBlackKey > 0.5) {
      float peak = max(s.r, max(s.g, s.b));
      float keyA = smoothstep(0.05, 0.30, max(peak * 0.80, dot(s.rgb, vec3(0.299, 0.587, 0.114))));
      a *= keyA;
    }
    return a;
  }

  void main() {
    vec2 imgUv = vec2(vUv.x, 1.0 - vUv.y);
    vec4 base = texture2D(uTexture, imgUv);
    float baseA = samplePropAlpha(imgUv);
    vec2 px = uTexelSize * 2.0;
    float minNa = min(
      min(samplePropAlpha(clamp(imgUv - vec2(px.x, 0.0), 0.0, 1.0)), samplePropAlpha(clamp(imgUv + vec2(px.x, 0.0), 0.0, 1.0))),
      min(samplePropAlpha(clamp(imgUv - vec2(0.0, px.y), 0.0, 1.0)), samplePropAlpha(clamp(imgUv + vec2(0.0, px.y), 0.0, 1.0)))
    );
    float rimMask = clamp((baseA - minNa) * 1.65, 0.0, 1.0) * smoothstep(0.15, 0.65, baseA);
    float luma = dot(base.rgb, vec3(0.299, 0.587, 0.114));
    vec3 shaded = mix(base.rgb, base.rgb * mix(vec3(1.0), uTintColor * 1.28, 0.72) + uTintColor * (0.14 * luma), uTintStrength);
    shaded = mix(shaded, uRimColor, clamp(rimMask * uRimStrength * 0.62, 0.0, 0.85)) + uRimColor * (rimMask * uRimStrength * 0.24);

    float noiseVal = fbm2(vec2(vUv.x * 6.5 + uSeed * 1.37, vUv.y * 5.0 + uDissolve * 2.2 + uSeed * 0.71));
    float dirField = mix(noiseVal, (1.0 - vUv.y) * 0.68 + noiseVal * 0.32, uBurnDir);
    float thresh = mix(-EMBER_BAND_WIDTH, 1.0 + EMBER_BAND_WIDTH, uDissolve);
    float keepMask = smoothstep(thresh - 0.035, thresh + 0.035, dirField);
    float burnActive = smoothstep(0.01, 0.08, uDissolve) * (1.0 - smoothstep(0.92, 1.0, uDissolve));
    float dFront = dirField - thresh;
    float emberW = clamp(smoothstep(-0.02, 0.04, dFront) * (1.0 - smoothstep(0.04, EMBER_BAND_WIDTH, dFront)) * burnActive, 0.0, 1.0);
    float coreW = clamp(smoothstep(-0.01, 0.025, dFront) * (1.0 - smoothstep(0.025, EMBER_BAND_WIDTH * 0.45, dFront)) * burnActive, 0.0, 1.0);
    vec3 finalRgb = mix(shaded, mix(uBurnColor * 1.25, HOT_CORE_IVORY, coreW * 0.72), clamp(emberW * 0.94, 0.0, 1.0));
    float charBand = smoothstep(EMBER_BAND_WIDTH * 0.55, EMBER_BAND_WIDTH * 1.15, dFront) * (1.0 - smoothstep(EMBER_BAND_WIDTH * 1.15, EMBER_BAND_WIDTH * 2.1, dFront)) * burnActive;
    finalRgb *= (1.0 - charBand * 0.36);
    gl_FragColor = vec4(finalRgb, clamp(baseA * keepMask * uOpacity * uModAlpha, 0.0, 1.0));
  }
`;

export const STROKE_AND_PROJ_SHADERS: readonly FightShaderDef[] = [
  { name: "vfx_blade_arc", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_BLADE_ARC_FRAG, additive: false, transparent: true },
  { name: "vfx_energy_bolt", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_ENERGY_BOLT_FRAG, additive: false, transparent: true },
  { name: "vfx_ink_ribbon", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_INK_RIBBON_FRAG, additive: false, transparent: true },
  { name: "vfx_ink_ring", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_INK_RING_FRAG, additive: false, transparent: true },
  { name: "vfx_projectile_sprite", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_PROJECTILE_SPRITE_FRAG, additive: true, transparent: true },
  { name: "vfx_prop_burn", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_PROP_BURN_FRAG, additive: false, transparent: true },
];
