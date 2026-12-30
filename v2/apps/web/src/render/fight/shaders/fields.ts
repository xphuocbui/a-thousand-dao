/**
 * Ported GLSL shaders (11-15 of 17):
 * `vfx_aura_column`, `vfx_earth_fissure`, `vfx_flipbook`, `vfx_flipbook_add`, `vfx_impact_bloom`.
 */

import { FIGHT_QUAD_VERT, type FightShaderDef } from "./common.js";

/** #11 `vfx_aura_column` — 6-mode vertical energy aura & portrait veil shader. */
export const VFX_AURA_COLUMN_FRAG = /* glsl */ `
  uniform float uTime;
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uMode;
  uniform float uSeed;
  uniform float uReducedMotion;
  uniform float uIntensity;
  uniform vec3 uInkColor;
  uniform vec3 uMidColor;
  uniform vec3 uCoreColor;
  uniform float uModAlpha;
  varying vec2 vUv;

  float sq(float x) { return x * x; }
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
  float fbm2(vec2 p) { return 0.62 * valueNoise(p) + 0.38 * valueNoise(p * 2.13 + vec2(4.7, 2.1)); }
  float fbm3(vec2 p) { return 0.54 * valueNoise(p) + 0.30 * valueNoise(p * 2.09 + vec2(3.7, 5.3)) + 0.16 * valueNoise(p * 4.17 + vec2(8.1, 2.7)); }
  float sdRoundedBox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + vec2(r); return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r; }

  vec3 evalRisingBuff(vec2 uv, float prog, float s, float tUp) {
    float env = smoothstep(0.0, 0.12, prog) * (1.0 - smoothstep(0.74, 1.0, prog));
    vec2 p = (uv - vec2(0.5)) * 2.0;
    float sA = fbm3(vec2(uv.x * 6.4 + s * 1.13, uv.y * 2.5 + tUp * 1.65));
    float sB = fbm2(vec2(uv.x * 13.8 - s * 1.91, uv.y * 4.4 + tUp * 2.35));
    float ribbons = pow(max(smoothstep(0.26, 0.84, sA * 0.64 + sB * 0.36), 0.0), 1.28);
    float xAbs = abs(p.x);
    float sideFrame = smoothstep(0.14, 0.58, xAbs) * (1.0 - smoothstep(0.68, 0.90, xAbs));
    float vertCol = smoothstep(0.05, 0.28, 1.0 - uv.y) * smoothstep(0.04, 0.22, uv.y);
    float groundHalo = pow(max(clamp(1.0 - length(vec2(p.x * 0.96, (uv.y - 0.82) * 3.4)), 0.0, 1.0), 0.0), 1.85) * (0.76 + 0.24 * sA);
    float surge1 = exp(-sq((uv.y - mix(0.94, 0.10, pow(max(prog, 0.0), 0.78))) * 5.0)) * (0.56 + 0.44 * sideFrame);
    float surge2 = exp(-sq((uv.y - mix(1.02, 0.22, pow(max(prog, 0.0), 1.15))) * 6.4)) * (0.42 + 0.58 * sideFrame) * 0.65;
    float midW = ribbons * (sideFrame * 1.18 + (1.0 - smoothstep(0.0, 0.86, xAbs)) * 0.36) * vertCol + groundHalo * 1.12 + (surge1 + surge2) * 0.72;
    float coreW = pow(max(ribbons, 0.0), 1.9) * sideFrame * vertCol * 0.96 + pow(max(smoothstep(0.46, 0.88, sB), 0.0), 1.6) * sideFrame * vertCol * 0.52 + groundHalo * 0.62 + (surge1 + surge2) * 0.74;
    return (mix(uInkColor, mix(uMidColor, uCoreColor, 0.38), 0.88) * midW * 1.16 + uCoreColor * coreW * 1.08) * env;
  }

  vec3 evalHealingWash(vec2 uv, float prog, float s, float tUp) {
    float env = smoothstep(0.0, 0.14, prog) * (1.0 - smoothstep(0.76, 1.0, prog));
    vec2 p = (uv - vec2(0.5)) * 2.0;
    float waveX = uv.x + sin(uv.y * 5.6 + tUp * 1.75 + s) * 0.060;
    float cA = fbm3(vec2(waveX * 4.2 + s * 0.77, uv.y * 2.1 + tUp * 0.95));
    float cB = fbm2(vec2(waveX * 9.4 - s * 1.43, uv.y * 3.8 + tUp * 1.45));
    float mist = smoothstep(0.20, 0.82, cA * 0.68 + cB * 0.32);
    float dew = pow(max(0.5 + 0.5 * sin(uv.y * 17.5 + tUp * 2.9 + cA * 4.4 + s), 0.0), 5.0) * smoothstep(0.30, 0.78, cB);
    float bokeh = sq(max(smoothstep(0.58, 0.92, fbm2(vec2(uv.x * 8.5 + s, uv.y * 6.5 + tUp * 1.3))), 0.0));
    float sweep = (exp(-sq((uv.y - mix(0.90, 0.12, pow(max(prog, 0.0), 0.86))) * 3.8)) + 0.62 * exp(-sq((uv.y - mix(0.98, 0.28, pow(max(prog, 0.0), 1.18))) * 4.8))) * (0.68 + 0.32 * cA);
    float bodyEnv = pow(max(clamp(1.0 - length(vec2(p.x * 0.92, p.y * 0.86)), 0.0, 1.0), 0.0), 0.68);
    float rimAcc = smoothstep(0.22, 0.74, abs(p.x)) * (1.0 - smoothstep(0.80, 0.97, abs(p.x)));
    float baseSpr = pow(max(clamp(1.0 - length(vec2(p.x * 0.95, (uv.y - 0.84) * 3.6)), 0.0, 1.0), 0.0), 1.9) * (0.72 + 0.28 * cB);
    float bodyW = mist * (bodyEnv * 0.74 + rimAcc * 0.76) + sweep * bodyEnv * 0.58 + baseSpr * 0.72;
    float shimW = dew * (bodyEnv * 0.82 + rimAcc * 0.64) + sweep * 0.48 + bokeh * (bodyEnv + rimAcc) * 0.56;
    return (mix(uInkColor, mix(uMidColor, uCoreColor, 0.32), 0.90) * bodyW * 1.10 + mix(uCoreColor, vec3(0.96, 1.0, 0.96), 0.36) * shimW * 1.02) * env;
  }

  vec3 evalCurseVeil(vec2 uv, float prog, float s, float tDn) {
    float env = smoothstep(0.0, 0.10, prog) * (1.0 - smoothstep(0.75, 1.0, prog));
    vec2 p = (uv - vec2(0.5)) * 2.0;
    float driftX = uv.x + sin(uv.y * 7.8 - tDn * 2.2 + s * 1.3) * 0.056;
    float tA = fbm3(vec2(driftX * 6.4 + s * 1.27, uv.y * 2.9 - tDn * 1.35));
    float tB = fbm2(vec2(driftX * 13.2 - s * 2.11, uv.y * 4.8 - tDn * 1.95));
    float tendrils = pow(max(smoothstep(0.24, 0.82, tA * 0.62 + tB * 0.38), 0.0), 1.22);
    float sinkBand = exp(-sq((uv.y - mix(0.08, 0.90, pow(max(prog, 0.0), 0.84))) * 4.6));
    float octD = max(max(abs(p.x), abs(p.y * 0.92)), (abs(p.x) + abs(p.y * 0.92)) * 0.7071);
    float hex1 = (1.0 - smoothstep(0.010, 0.072, abs(octD - mix(0.90, 0.28, pow(max(prog, 0.0), 0.86))))) * (0.72 + 0.28 * tB);
    float hex2 = (1.0 - smoothstep(0.008, 0.056, abs(octD - mix(0.72, 0.18, pow(max(prog, 0.0), 1.05))))) * (0.64 + 0.36 * tA) * 0.78;
    float topW = smoothstep(0.04, 0.68, 1.0 - uv.y * 0.68);
    float edgeF = smoothstep(0.18, 0.68, abs(p.x)) * (1.0 - smoothstep(0.80, 0.97, abs(p.x)));
    return (mix(uInkColor * 1.8, uMidColor, 0.82) * (tendrils * (edgeF * 1.12 + topW * 0.50) + sinkBand * (0.58 + 0.42 * tA)) * 1.12
      + mix(uMidColor, uCoreColor, 0.64) * ((hex1 + hex2) * 1.04 + sinkBand * pow(max(tendrils, 0.0), 1.8) * 0.58) * 1.06) * env;
  }

  vec3 evalStancePerimeter(vec2 uv, float prog, float s, float tUp, float reduced) {
    float env = smoothstep(0.0, 0.16, prog);
    vec2 p = (uv - vec2(0.5)) * 2.0;
    float d = sdRoundedBox(p, vec2(0.75, 0.79), 0.14);
    float fg = smoothstep(-0.10, -0.02, d);
    float outerBand = fg * (1.0 - smoothstep(0.05, 0.21, d));
    float crispRim = fg * (1.0 - smoothstep(0.005, 0.056, abs(d - 0.014)));
    float pN = fbm3(vec2(uv.x * 5.8 + s * 1.37, uv.y * 3.6 + tUp * 1.05));
    float fN = fbm2(vec2(uv.x * 11.4 - s * 0.83, uv.y * 6.8 + tUp * 1.55));
    float wispMod = 0.56 + 0.68 * pow(max(smoothstep(0.28, 0.86, pN * 0.65 + fN * 0.35), 0.0), 1.30);
    float travelGlint = pow(max(0.5 + 0.5 * cos(atan(p.y, p.x) * 2.0 - mix(tUp * 1.45 + s, s, reduced)), 0.0), 4.0) * crispRim;
    float breath = mix(0.86 + 0.14 * sin(tUp * 2.35 + s), 0.90, reduced);
    float cornerGlint = pow(max(smoothstep(0.46, 0.88, abs(p.x) * abs(p.y)), 0.0), 1.35) * outerBand;
    return (mix(uInkColor, uMidColor, 0.90) * (outerBand * wispMod * 1.02 + cornerGlint * 0.64)
      + mix(uMidColor, uCoreColor, 0.68) * (crispRim * (0.64 + 0.56 * fN) * 0.92 + travelGlint * 0.72 + cornerGlint * 0.48)) * env * breath;
  }

  vec3 evalGroundBed(vec2 uv, float prog, float s, float tUp, float reduced) {
    float env = smoothstep(0.0, 0.16, prog);
    float xN = (uv.x - 0.5) * 2.0;
    float xAbs = abs(xN);
    float arcY = 0.80 - 0.055 * (xN * xN);
    float hTaper = 1.0 - smoothstep(0.22, 0.98, xAbs);
    float poolBand = exp(-sq((uv.y - arcY) / 0.125)) * hTaper;
    float poolCore = exp(-sq((uv.y - arcY) / 0.052)) * (1.0 - smoothstep(0.16, 0.92, xAbs));
    float nA = fbm3(vec2(uv.x * 5.6 + s * 1.19, uv.y * 2.8 + tUp * 1.15));
    float nB = fbm2(vec2(uv.x * 11.2 - s * 1.73, uv.y * 5.0 + tUp * 1.75));
    float wisps = pow(max(smoothstep(0.24, 0.84, nA * 0.64 + nB * 0.36), 0.0), 1.20) * smoothstep(0.08, 0.58, uv.y) * (1.0 - smoothstep(0.84, 0.96, uv.y)) * hTaper * (0.64 + 0.56 * smoothstep(0.16, 0.70, xAbs));
    float shimmer = (0.5 + 0.5 * sin(xN * 5.2 - mix(tUp * 1.85, 0.0, reduced) + nA * 2.4 + s)) * poolCore;
    float breath = mix(0.88 + 0.12 * sin(tUp * 2.25 + s), 0.92, reduced);
    return (mix(uInkColor, uMidColor, 0.92) * (poolBand * (0.86 + 0.34 * nA) * 1.18 + wisps * 1.10)
      + mix(uMidColor, uCoreColor, 0.70) * (poolCore * 0.86 + shimmer * 0.58 + pow(max(wisps, 0.0), 1.55) * 0.74)) * env * breath;
  }

  vec3 evalBuffQiMist(vec2 uv, float prog, float s, float tMist, float intenRaw, float reduced) {
    float env = smoothstep(0.0, 0.14, prog);
    float inten = clamp(intenRaw, 0.0, 1.5);
    float tierB = smoothstep(0.28, 0.72, inten);
    float tierS = smoothstep(0.64, 1.02, inten);
    vec2 c = uv - vec2(0.5, 0.54);
    float r = length(vec2(c.x * 1.08, c.y * 0.94));
    float topRise = 1.0 - smoothstep(0.12, 0.58, uv.y);
    float outerReach = mix(0.41, 0.49, clamp(inten, 0.0, 1.15)) + topRise * mix(0.06, 0.15, clamp(inten, 0.0, 1.15));
    float radEnv = smoothstep(0.17, 0.27, r) * (1.0 - smoothstep(outerReach * 0.62, outerReach, r));
    float swayX = uv.x + sin(uv.y * 6.4 + tMist * 1.35 + s * 0.7) * 0.032;
    float mA = fbm3(vec2(swayX * 4.8 + s * 1.11, uv.y * 2.6 + tMist * 0.78));
    float mB = fbm2(vec2(swayX * 9.8 - s * 1.63, uv.y * 4.4 + tMist * 1.32));
    float pN = fbm3(vec2(swayX * 7.6 + mA * 0.45 - s * 0.89, uv.y * 3.4 + tMist * 1.68));
    float plumes = pow(max(smoothstep(0.32, 0.88, pN * 0.68 + mB * 0.32), 0.0), 1.35) * (0.45 + 0.95 * topRise) * tierB;
    float corona = exp(-sq((r - 0.285) / 0.052)) * (0.65 + 0.55 * mB) * (0.28 + 0.88 * tierS);
    float crown = pow(max(smoothstep(0.42, 0.90, pN), 0.0), 1.65) * (1.0 - smoothstep(0.10, 0.52, uv.y)) * (1.0 - smoothstep(0.08, 0.42, abs(c.x))) * tierS;
    float breath = mix(0.89 + 0.11 * sin(tMist * 2.25 + s), 0.93, reduced);
    vec3 mistCol = mix(uInkColor, uMidColor, 0.88);
    vec3 plumeCol = mix(uMidColor, uCoreColor, 0.44 + 0.28 * tierS);
    return (mistCol * smoothstep(0.22, 0.84, mA * 0.65 + mB * 0.35) * radEnv * mix(0.42, 1.10, clamp(inten, 0.0, 1.15))
      + plumeCol * (plumes * radEnv * 1.18 + corona * 0.82) * mix(0.35, 1.18, clamp(inten, 0.0, 1.15))
      + uCoreColor * (crown * 0.96 + corona * 0.56 * tierS + pow(max(plumes * radEnv, 0.0), 1.75) * 0.72)) * env * breath;
  }

  void main() {
    float reduced = step(0.5, uReducedMotion);
    float quadGuard = smoothstep(0.08, 0.28, vUv.x) * (1.0 - smoothstep(0.72, 0.92, vUv.x))
      * smoothstep(0.035, 0.165, vUv.y) * (1.0 - smoothstep(0.835, 0.965, vUv.y));
    float mistGuard = smoothstep(0.0, 0.08, vUv.x) * smoothstep(0.0, 0.08, 1.0 - vUv.x)
      * smoothstep(0.0, 0.08, vUv.y) * smoothstep(0.0, 0.08, 1.0 - vUv.y);
    float tUp = mix(uTime, uProgress * 0.35, reduced);
    float tMist = mix(uTime + uProgress * 0.5, uProgress * 0.35, reduced);
    int mode = int(floor(uMode + 0.5));
    vec3 rgb = vec3(0.0);
    float guard = quadGuard;
    if (mode == 0) {
      rgb = evalRisingBuff(vUv, uProgress, uSeed, tUp);
    } else if (mode == 1) {
      rgb = evalHealingWash(vUv, uProgress, uSeed, tUp);
    } else if (mode == 2) {
      rgb = evalCurseVeil(vUv, uProgress, uSeed, tUp);
    } else if (mode == 3) {
      rgb = evalStancePerimeter(vUv, uProgress, uSeed, tUp, reduced);
    } else if (mode == 4) {
      rgb = evalGroundBed(vUv, uProgress, uSeed, tUp, reduced);
    } else if (mode == 5) {
      rgb = evalBuffQiMist(vUv, uProgress, uSeed, tMist, uIntensity, reduced);
      guard = mistGuard;
    }
    float finalA = clamp(uOpacity * guard, 0.0, 1.0);
    gl_FragColor = vec4(rgb * mix(1.0, 0.58, reduced), finalA * uModAlpha);
  }
`;

/** #12 `vfx_earth_fissure` — analytic 3x3 Voronoi fracture crater + shockwave dust ring. */
export const VFX_EARTH_FISSURE_FRAG = /* glsl */ `
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uReducedMotion;
  uniform vec3 uMidColor;
  uniform vec3 uCoreColor;
  uniform vec3 uScorchColor;
  uniform float uSeed;
  uniform float uEnergyBoost;
  uniform float uModAlpha;
  varying vec2 vUv;

  vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
  }
  float sq(float x) { return x * x; }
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
  float voronoiEdge(vec2 x, float s) {
    vec2 n = floor(x);
    vec2 f = fract(x);
    float f1 = 8.0;
    float f2 = 8.0;
    for (int j = -1; j <= 1; j++) {
      for (int i = -1; i <= 1; i++) {
        vec2 g = vec2(float(i), float(j));
        vec2 r = g + (0.14 + 0.72 * hash22(n + g + vec2(s * 1.73, s * 2.19))) - f;
        float d = dot(r, r);
        float isCloser = step(d, f1);
        f2 = mix(min(f2, d), f1, isCloser);
        f1 = min(f1, d);
      }
    }
    return sqrt(f2) - sqrt(f1);
  }

  void main() {
    vec2 p = (vUv - vec2(0.5)) * 2.0;
    float r = length(p);
    float ang = atan(p.y, p.x);
    float reduced = step(0.5, uReducedMotion);
    float warpN = valueNoise(p * 4.2 + vec2(uSeed * 2.1, uSeed * 1.3)) - 0.5;
    vec2 warpedP = p * 3.4 + (p / max(r, 0.001)) * (0.28 * sin(ang * 5.0 + uSeed)) + vec2(warpN * 0.42);
    float edgeD = voronoiEdge(warpedP, uSeed);
    float edgeFine = voronoiEdge(warpedP * 1.85 + vec2(3.7, -2.1), uSeed + 11.3);
    float splitEase = 1.0 - pow(max(1.0 - clamp(uProgress / 0.38, 0.0, 1.0), 0.0), 3.0);
    float blastR = mix(mix(0.06, 0.90, splitEase), 0.78, reduced);
    float insideBlast = 1.0 - smoothstep(blastR - 0.16, blastR + 0.06, r);
    float radialTaper = 1.0 - smoothstep(0.18, 0.92, r);
    float crackW = 0.078 * mix(1.45, 0.50, clamp(r, 0.0, 1.0));
    float trenchMask = (1.0 - smoothstep(crackW * 0.35, crackW * 2.10, edgeD)) * insideBlast * radialTaper;
    float moltenCore = (1.0 - smoothstep(0.0, crackW * 0.72, edgeD)) * insideBlast * radialTaper;
    float fineCrack = (1.0 - smoothstep(0.0, crackW * 0.56, edgeFine)) * insideBlast * (1.0 - smoothstep(0.08, 0.76, r)) * 0.70;
    float craterCore = (1.0 - smoothstep(0.06, 0.38, r + warpN * 0.09)) * insideBlast;
    float impactBloom = (1.0 - smoothstep(0.02, 0.54, r + warpN * 0.07)) * smoothstep(0.0, 0.06, uProgress) * (1.0 - smoothstep(0.14, 0.32, uProgress)) * mix(1.0, 0.12, reduced);
    float eb = uEnergyBoost;
    float boostHi = max(0.0, eb - 1.0);
    float flareHot = smoothstep(0.0, 0.06, uProgress) * (1.0 - smoothstep(0.24, 0.72, uProgress));
    float glowPow = mix(0.32, 1.15 * (0.80 + 0.22 * eb), flareHot) * mix(1.0, 0.68, reduced);
    float ringP = clamp(uProgress / 0.62, 0.0, 1.0);
    float ringR = mix(0.12, 0.88, 1.0 - pow(max(1.0 - ringP, 0.0), 2.5));
    float ringBand = (1.0 - smoothstep(0.02, 0.13, abs(r - ringR))) * smoothstep(0.0, 0.08, ringP) * (1.0 - smoothstep(0.36, 1.0, ringP)) * (1.0 - reduced * 0.65);
    float crackVis = clamp(trenchMask * 0.90 + fineCrack * 0.78 + craterCore * 0.62, 0.0, 1.0);
    float heatMask = clamp((moltenCore * 1.15 + fineCrack * 0.62 + craterCore * 0.58 + impactBloom * 0.85) * glowPow, 0.0, 1.0);
    vec3 warmUmber = mix(uScorchColor, uMidColor * 0.36, 0.46);
    vec3 hotCore = mix(uCoreColor, vec3(1.0, 0.96, 0.84), clamp(boostHi * 0.42, 0.0, 0.46));
    vec3 crackRgb = mix(warmUmber, uMidColor * (1.04 + 0.20 * eb), clamp(heatMask * (1.06 + 0.14 * eb), 0.0, 1.0));
    crackRgb = mix(crackRgb, hotCore * (1.04 + 0.24 * eb), clamp(pow(max(moltenCore, 0.0), 1.22) * flareHot * (1.06 + 0.18 * eb) + impactBloom * 0.86, 0.0, 1.0));
    float fadeOut = 1.0 - smoothstep(0.64, 1.0, uProgress);
    float quadClip = 1.0 - smoothstep(0.82, 0.98, r);
    float totalA = clamp(max(max(crackVis * fadeOut, impactBloom * 0.92), ringBand * 0.62) * quadClip * uOpacity, 0.0, 1.0);
    gl_FragColor = vec4(mix(warmUmber * 1.35, crackRgb, clamp(crackVis * 1.22 + impactBloom * 0.85, 0.0, 1.0)), totalA * uModAlpha);
  }
`;

/** #13 `vfx_flipbook` — normal-blended temporal crossfaded flipbook sprite sheet. */
export const VFX_FLIPBOOK_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform float uCols;
  uniform float uRows;
  uniform float uProgress;
  uniform float uBlackKey;
  uniform float uEdgeVignette;
  uniform vec3 uTintColor;
  uniform float uOpacity;
  uniform float uModAlpha;
  varying vec2 vUv;

  vec2 frameUv(vec2 localUv, float idx, float fCols, float fRows) {
    float col = mod(idx, fCols);
    float row = floor(idx / fCols);
    vec2 insetUv = mix(vec2(0.004), vec2(0.996), clamp(localUv, vec2(0.0), vec2(1.0)));
    vec2 sheetUv = (vec2(col, row) + insetUv) / vec2(fCols, fRows);
    return vec2(sheetUv.x, 1.0 - sheetUv.y);
  }

  void main() {
    float fCols = max(1.0, uCols);
    float fRows = max(1.0, uRows);
    float total = max(1.0, fCols * fRows);
    float frameF = clamp(uProgress, 0.0, 0.9999) * max(0.0, total - 1.0);
    float idx0 = floor(frameF);
    vec4 tex = mix(texture2D(uTexture, frameUv(vUv, idx0, fCols, fRows)), texture2D(uTexture, frameUv(vUv, min(idx0 + 1.0, total - 1.0), fCols, fRows)), fract(frameF));
    float useKey = step(0.5, uBlackKey);
    float keyAlpha = smoothstep(0.045, 0.32, max(max(tex.r, max(tex.g, tex.b)) * 0.78, dot(tex.rgb, vec3(0.299, 0.587, 0.114))));
    vec3 rgb = mix(tex.rgb, tex.rgb / max(mix(1.0, max(keyAlpha, 0.28), 0.55), 0.001), useKey) * uTintColor;
    float alpha = mix(tex.a, tex.a * keyAlpha, useKey);
    alpha *= mix(1.0, 1.0 - smoothstep(0.70, 0.98, length((vUv - vec2(0.5)) * 2.0)), clamp(uEdgeVignette, 0.0, 1.0));
    float env = smoothstep(0.0, 0.06, uProgress) * (1.0 - smoothstep(0.90, 1.0, uProgress));
    gl_FragColor = vec4(rgb, clamp(alpha * env * uOpacity * uModAlpha, 0.0, 1.0));
  }
`;

/** #14 `vfx_flipbook_add` — additive temporal crossfaded Tier-2/Tier-3 climax flipbook. */
export const VFX_FLIPBOOK_ADD_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform float uCols;
  uniform float uRows;
  uniform float uProgress;
  uniform float uBlackKey;
  uniform float uEdgeVignette;
  uniform vec3 uTintColor;
  uniform float uOpacity;
  uniform float uModAlpha;
  varying vec2 vUv;

  vec2 frameUv(vec2 localUv, float idx, float fCols, float fRows) {
    float col = mod(idx, fCols);
    float row = floor(idx / fCols);
    vec2 insetUv = mix(vec2(0.005), vec2(0.995), clamp(localUv, vec2(0.0), vec2(1.0)));
    vec2 sheetUv = (vec2(col, row) + insetUv) / vec2(fCols, fRows);
    return vec2(sheetUv.x, 1.0 - sheetUv.y);
  }

  void main() {
    float fCols = max(1.0, uCols);
    float fRows = max(1.0, uRows);
    float total = max(1.0, fCols * fRows);
    float frameF = clamp(uProgress, 0.0, 0.9999) * max(0.0, total - 1.0);
    float idx0 = floor(frameF);
    vec4 tex = mix(texture2D(uTexture, frameUv(vUv, idx0, fCols, fRows)), texture2D(uTexture, frameUv(vUv, min(idx0 + 1.0, total - 1.0), fCols, fRows)), fract(frameF));
    float keyAlpha = smoothstep(0.05, 0.30, max(max(tex.r, max(tex.g, tex.b)) * 0.80, dot(tex.rgb, vec3(0.299, 0.587, 0.114))));
    float alpha = mix(tex.a, tex.a * keyAlpha, step(0.5, uBlackKey));
    alpha *= mix(1.0, 1.0 - smoothstep(0.68, 0.97, length((vUv - vec2(0.5)) * 2.0)), clamp(uEdgeVignette, 0.0, 1.0));
    float env = smoothstep(0.0, 0.07, uProgress) * (1.0 - smoothstep(0.86, 1.0, uProgress));
    gl_FragColor = vec4(tex.rgb * uTintColor, clamp(alpha * env * uOpacity * uModAlpha, 0.0, 1.0));
  }
`;

/** #15 `vfx_impact_bloom` — 3-mode additive radiance burst, charge gather & projectile halo. */
export const VFX_IMPACT_BLOOM_FRAG = /* glsl */ `
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uMode;
  uniform float uSeed;
  uniform float uReducedMotion;
  uniform vec3 uMidColor;
  uniform vec3 uCoreColor;
  uniform float uModAlpha;
  varying vec2 vUv;

  const float PI_VAL = 3.14159265;

  float sq(float x) { return x * x; }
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

  vec3 evalBurst(vec2 p, float r, float ang, float prog, float s, vec3 midC, vec3 hotC) {
    float flareUp = smoothstep(0.0, 0.075, prog);
    float flashEnv = flareUp * pow(max(1.0 - clamp((prog - 0.12) / 0.88, 0.0, 1.0), 0.0), 1.85);
    float hotSpike = flareUp * pow(max(1.0 - clamp((prog - 0.05) / 0.45, 0.0, 1.0), 0.0), 1.6);
    float coreRad = mix(0.06, 0.15, smoothstep(0.0, 0.18, prog));
    float coreFlash = ((coreRad * coreRad) / (r * r + coreRad * coreRad * 1.10)) * (1.0 - smoothstep(0.42, 0.82, r)) * (0.65 * flashEnv + 0.72 * hotSpike);
    float outerGlow = pow(max(clamp(1.0 - r * 1.04, 0.0, 1.0), 0.0), 2.15) * (0.84 + 0.16 * valueNoise(vec2(ang * 3.0 + s * 1.37, r * 5.2 - prog * 2.4))) * flashEnv;
    float anam = exp(-abs(p.y) * 16.5) * pow(max(clamp(1.0 - abs(p.x) * 1.04, 0.0, 1.0), 0.0), 1.55) * (0.45 * flashEnv + 0.55 * hotSpike);
    float starRays = pow(max(abs(cos((ang + 0.78539816 + sin(s * 0.73) * 0.14) * 2.0)), 0.0), 14.0) * (1.0 - smoothstep(0.05, 0.84, r)) * smoothstep(0.01, 0.10, r) * (0.55 * flashEnv + 0.58 * hotSpike);
    float ringT = clamp(prog / 0.78, 0.0, 1.0);
    float ringR = mix(0.08, 0.88, 1.0 - pow(max(1.0 - ringT, 0.0), 2.45));
    float shock = (1.0 - smoothstep(0.005, mix(0.052, 0.022, ringT), abs(r - ringR))) * smoothstep(0.0, 0.05, prog) * (1.0 - smoothstep(0.42, 0.84, prog));
    return midC * (outerGlow * 0.92 + shock * 0.72 + starRays * 0.36) + hotC * (coreFlash * 1.15 + anam * 0.78 + starRays * 0.54 + shock * 0.42);
  }

  vec3 evalGather(float r, float ang, float prog, float s, vec3 midC, vec3 hotC) {
    float env = smoothstep(0.0, 0.14, prog) * (1.0 - smoothstep(0.88, 1.0, prog));
    float climax = pow(max(clamp(prog / 0.86, 0.0, 1.0), 0.0), 1.35);
    float twist = r * 1.85 - prog * 2.4;
    float spokes = clamp(pow(max(0.5 + 0.5 * cos(ang * 8.0 + s * 1.7 + twist), 0.0), 7.0) + pow(max(0.5 + 0.5 * cos(ang * 12.0 - s * 2.3 - twist * 0.7), 0.0), 9.0) * 0.55, 0.0, 1.0);
    float gR1 = mix(0.88, 0.08, pow(max(prog, 0.0), 1.25));
    float gR2 = mix(0.92, 0.12, pow(max(fract(prog * 1.4 + 0.38), 0.0), 1.15));
    float rays = spokes * ((1.0 - smoothstep(0.02, 0.34, abs(r - gR1))) + (1.0 - smoothstep(0.02, 0.28, abs(r - gR2))) * 0.58 + 0.22 * (1.0 - smoothstep(0.08, 0.82, r))) * smoothstep(0.04, 0.18, r);
    float ring = (1.0 - smoothstep(0.005, 0.042, abs(r - gR1))) * smoothstep(0.06, 0.22, prog) * (1.0 - smoothstep(0.78, 0.96, prog));
    float cRad = mix(0.055, 0.16, climax);
    float cBloom = ((cRad * cRad) / (r * r + cRad * cRad * 1.2)) * (1.0 - smoothstep(0.36, 0.78, r)) * (0.38 + 0.88 * climax) * (0.88 + 0.12 * sin(prog * PI_VAL * 6.0));
    float aura = pow(max(clamp(1.0 - r * 1.08, 0.0, 1.0), 0.0), 2.3) * (0.34 + 0.58 * climax);
    return (midC * (rays * 0.88 + aura * 0.72 + ring * 0.68) + hotC * (cBloom * 1.05 + rays * 0.42 * climax + ring * 0.44)) * env;
  }

  vec3 evalHalo(vec2 p, float prog, float s, vec3 midC, vec3 hotC) {
    float env = smoothstep(0.0, 0.10, prog) * (1.0 - smoothstep(0.80, 1.0, prog));
    float er = length(vec2((p.x - 0.10) * 0.94, p.y * 1.38));
    float headHalo = pow(max(clamp(1.0 - er * 1.02, 0.0, 1.0), 0.0), 2.05);
    float coreGlow = (0.042 / (er * er + 0.065)) * (1.0 - smoothstep(0.35, 0.82, er));
    float wake = smoothstep(-0.92, 0.22, p.x) * (1.0 - smoothstep(0.24, 0.86, p.x)) * exp(-p.y * p.y * 6.2) * (0.72 + 0.28 * valueNoise(vec2(p.x * 3.8 - prog * 3.2 + s * 1.4, p.y * 4.4 + s * 0.9))) * 0.52;
    return (midC * (headHalo * 0.86 + wake * 0.78) + hotC * (coreGlow * 0.62 + headHalo * 0.24)) * env;
  }

  void main() {
    vec2 p = (vUv - vec2(0.5)) * 2.0;
    float r = length(p);
    float reduced = step(0.5, uReducedMotion);
    float guard = 1.0 - smoothstep(0.66, 0.97, r);
    vec3 hotC = mix(uCoreColor, vec3(1.0, 0.98, 0.94), 0.36);
    vec3 outRgb = vec3(0.0);
    if (reduced > 0.5) {
      float calmRad = pow(max(clamp(1.0 - r * 1.08, 0.0, 1.0), 0.0), 2.2);
      outRgb = mix(uMidColor, hotC, calmRad * 0.45) * calmRad * smoothstep(0.0, 0.22, uProgress) * (1.0 - smoothstep(0.72, 1.0, uProgress)) * 0.35;
    } else {
      int mode = int(floor(uMode + 0.5));
      if (mode == 0) {
        outRgb = evalBurst(p, r, atan(p.y, p.x), uProgress, uSeed, uMidColor, hotC);
      } else if (mode == 1) {
        outRgb = evalGather(r, atan(p.y, p.x), uProgress, uSeed, uMidColor, hotC);
      } else if (mode == 2) {
        outRgb = evalHalo(p, uProgress, uSeed, uMidColor, hotC);
      }
    }
    float finalA = clamp(uOpacity * guard, 0.0, 1.0);
    gl_FragColor = vec4(outRgb, finalA * uModAlpha);
  }
`;

export const FIELD_SHADERS: readonly FightShaderDef[] = [
  { name: "vfx_aura_column", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_AURA_COLUMN_FRAG, additive: true, transparent: true },
  { name: "vfx_earth_fissure", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_EARTH_FISSURE_FRAG, additive: false, transparent: true },
  { name: "vfx_flipbook", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_FLIPBOOK_FRAG, additive: false, transparent: true },
  { name: "vfx_flipbook_add", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_FLIPBOOK_ADD_FRAG, additive: true, transparent: true },
  { name: "vfx_impact_bloom", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_IMPACT_BLOOM_FRAG, additive: true, transparent: true },
];
