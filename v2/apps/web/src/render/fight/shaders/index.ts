/**
 * Ported GLSL shaders (16-17 of 17): `vfx_qi_beam` and `vfx_dao_array`,
 * plus unified `FIGHT_SHADERS` registry covering all 17 fight `.gdshader` files.
 */

import { BACKDROP_AND_UI_SHADERS } from "./backdrop_and_ui.js";
import { FIGHT_QUAD_VERT, type FightShaderDef } from "./common.js";
import { FIELD_SHADERS } from "./fields.js";
import { STROKE_AND_PROJ_SHADERS } from "./strokes_and_proj.js";

/** #16 `vfx_qi_beam` — 3-style sustained additive beam (celestial, lightning, eclipse prismatic). */
export const VFX_QI_BEAM_FRAG = /* glsl */ `
  uniform float uTime;
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uEnergyBoost;
  uniform float uBeamStyle;
  uniform float uSeed;
  uniform float uReducedMotion;
  uniform float uFlashAllowed;
  uniform vec3 uInkColor;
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
  float fbm3(vec2 p) { return 0.54 * valueNoise(p) + 0.30 * valueNoise(p * 2.11 + vec2(4.1, 2.7)) + 0.16 * valueNoise(p * 4.37 + vec2(7.9, 5.3)); }
  float jaggedWave(float x, float t, float s) {
    return (valueNoise(vec2(x * 7.5 - t * 3.8 + s * 1.37, s * 0.71)) - 0.5) * 0.55
      + (valueNoise(vec2(x * 18.0 - t * 6.4 + s * 2.91, s * 1.93)) - 0.5) * 0.30
      + (abs(fract(x * 6.0 - t * 2.1 + s * 0.43) * 2.0 - 1.0) - 0.5) * 0.15;
  }

  vec3 evalCelestial(vec2 uv, float yS, float wM, float flowX, float tLive, float s, float eb, vec3 inkC, vec3 midC, vec3 hotC) {
    float dy = abs(yS);
    float nM = fbm3(vec2(uv.x * 5.6 - flowX, yS * 6.8 + s * 0.83));
    float nF = fbm3(vec2(uv.x * 12.4 - flowX * 1.45 + s * 1.9, yS * 13.5 - s * 1.1));
    float w = max(0.012, wM * (1.0 + 0.10 * sin(uv.x * 14.0 - tLive * 11.5 + s) + (nM - 0.5) * 0.24));
    float coreW = 0.036 * w;
    float bodyW = 0.108 * w;
    float sheathW = 0.245 * w;
    float coreFil = exp(-(dy * dy) / max(0.00012, coreW * coreW * 0.52));
    float innerRod = 1.0 - smoothstep(coreW * 0.45, bodyW * (0.86 + 0.36 * nM), dy);
    float sheath = (1.0 - smoothstep(bodyW * 0.40, sheathW * (0.82 + 0.42 * nF), dy)) * (0.48 + 0.52 * nM);
    float waveCrest = smoothstep(0.38, 0.88, nM * 0.65 + nF * 0.35) * (1.0 - smoothstep(coreW * 0.35, sheathW * 0.92, dy));
    float hx = uv.x * 16.5 - flowX * 1.65 + s * 2.13;
    float endT = smoothstep(0.02, 0.16, uv.x) * (1.0 - smoothstep(0.84, 0.98, uv.x));
    float hTh = max(0.012, 0.028 * wM);
    float ribbons = clamp(((1.0 - smoothstep(hTh * 0.25, hTh, abs(yS - sin(hx) * 0.140 * wM * endT))) * (0.55 + 0.45 * cos(hx))
      + (1.0 - smoothstep(hTh * 0.25, hTh, abs(yS - sin(hx + PI_VAL) * 0.140 * wM * endT))) * (0.55 + 0.45 * cos(hx + PI_VAL))), 0.0, 1.1) * endT;
    return inkC * (sheath * 0.28) + midC * (sheath * 0.56 + innerRod * 0.62 + waveCrest * 0.44 + ribbons * 0.52) * (0.84 + 0.12 * eb) + hotC * (coreFil * 0.72 + innerRod * 0.18 + ribbons * 0.32 + waveCrest * 0.14) * (0.86 + 0.12 * eb);
  }

  vec3 evalLightning(vec2 uv, float yS, float wM, float flowX, float tLive, float s, float eb, float flashOn, vec3 inkC, vec3 midC, vec3 hotC) {
    float endT = smoothstep(0.02, 0.14, uv.x) * (1.0 - smoothstep(0.86, 0.98, uv.x));
    float dyMain = abs(yS - jaggedWave(uv.x, tLive * 2.2, s) * 0.130 * wM * endT);
    float pulse = mix(1.0, 0.90 + 0.10 * sin(tLive * 12.5 + uv.x * 18.0 + s * 3.1), flashOn);
    float w = max(0.014, wM * (0.94 + 0.12 * pulse));
    float nE = fbm3(vec2(uv.x * 11.0 - flowX * 1.4, yS * 12.0 + s * 1.7));
    float core = exp(-(dyMain * dyMain) / max(0.00010, (0.034 * w) * (0.034 * w) * 0.46)) * pulse;
    float body = 1.0 - smoothstep(0.018 * w, 0.106 * w * (0.88 + 0.30 * nE), dyMain);
    float aura = (1.0 - smoothstep(0.04 * w, 0.245 * w, abs(yS))) * (0.45 + 0.55 * nE);
    float amp = 0.175 * wM * endT;
    float yA1 = sin(uv.x * 19.0 - flowX * 2.1 + s) * amp * 0.65 + jaggedWave(uv.x * 1.45, tLive * 3.1, s + 17.3) * amp;
    float yA2 = sin(uv.x * 15.0 - flowX * 1.8 + s + PI_VAL) * amp * 0.65 + jaggedWave(uv.x * 1.65, tLive * 2.7, s + 41.7) * amp;
    float aTh = max(0.008, 0.018 * wM);
    float arcsHot = clamp((1.0 - smoothstep(aTh * 0.25, aTh, abs(yS - yA1))) + (1.0 - smoothstep(aTh * 0.25, aTh, abs(yS - yA2))), 0.0, 1.15) * endT;
    float arcsHalo = clamp(exp(-abs(yS - yA1) * 28.0) + exp(-abs(yS - yA2) * 28.0), 0.0, 1.0) * endT * 0.45;
    return inkC * (aura * 0.26) + midC * (aura * 0.56 + body * 0.64 + arcsHalo * 0.60) * (0.84 + 0.12 * eb) + hotC * (core * 0.78 + body * 0.22 + arcsHot * 0.72) * (0.86 + 0.12 * eb);
  }

  vec3 evalEclipse(vec2 uv, float yS, float wM, float flowX, float tLive, float s, float eb, vec3 inkC, vec3 midC, vec3 hotC) {
    float dy = abs(yS);
    float w = max(0.012, wM);
    float nS = fbm3(vec2(uv.x * 8.5 - flowX * 1.15 + s * 1.4, yS * 9.0 + s * 0.6));
    float razorCore = exp(-(dy * dy) / max(0.00006, (0.022 * w) * (0.022 * w)));
    float darkDip = 1.0 - 0.62 * exp(-sq((dy - 0.048 * w) / max(0.008, 0.020 * w)));
    float railPos = 0.084 * w;
    float rails = exp(-sq((dy - railPos) / max(0.008, 0.024 * w))) * (0.85 + 0.25 * nS);
    float disp = 0.020 * w * (0.82 + 0.18 * sin(uv.x * 22.0 - tLive * 9.0 + s));
    float prismHi = exp(-sq((yS - (railPos + disp)) / max(0.010, 0.036 * w)));
    float prismLo = exp(-sq((yS + (railPos + disp)) / max(0.010, 0.036 * w)));
    float sheath = (1.0 - smoothstep(railPos * 0.65, 0.228 * w, dy)) * (0.45 + 0.55 * nS);
    float nodeU = fract(uv.x * 4.5 - flowX * 0.28 + s * 0.31) - 0.5;
    float diamond = pow(max(clamp(1.0 - (abs(nodeU) * 2.2 + dy * 5.2) / max(0.18, 0.72 * w), 0.0, 1.0), 0.0), 3.0) * smoothstep(0.06, 0.20, uv.x) * (1.0 - smoothstep(0.80, 0.94, uv.x));
    return inkC * (sheath * 0.42) + midC * (sheath * 0.54 * darkDip + rails * 0.64) * (0.84 + 0.12 * eb)
      + mix(midC, vec3(0.56, 0.84, 1.0), 0.42) * prismHi * 0.46 * (0.85 + 0.12 * eb)
      + mix(midC, vec3(1.0, 0.72, 0.42), 0.42) * prismLo * 0.46 * (0.85 + 0.12 * eb)
      + hotC * (razorCore * 0.76 + rails * 0.38 + diamond * 0.68) * (0.86 + 0.12 * eb);
  }

  void main() {
    float reduced = step(0.5, uReducedMotion);
    float yS = vUv.y - 0.5;
    float dy = abs(yS);
    float guard = smoothstep(0.02, 0.13, vUv.x) * (1.0 - smoothstep(0.87, 0.98, vUv.x)) * (1.0 - smoothstep(0.28, 0.46, dy));
    float headX = mix(1.0 - pow(max(1.0 - clamp(uProgress / 0.14, 0.0, 1.0), 0.0), 1.75), 1.0, reduced);
    float shootMask = 1.0 - smoothstep(headX - 0.065, headX + 0.015, vUv.x);
    float dissT = clamp((uProgress - 0.72) / 0.28, 0.0, 1.0);
    float widthLive = mix(0.76, 1.02, smoothstep(0.04, 0.18, uProgress)) * mix(1.0, 0.04, smoothstep(0.0, 1.0, pow(max(dissT, 0.0), 0.85)));
    float tLive = mix(uTime, 0.0, reduced);
    float flowX = mix(uTime * 7.5, uProgress * 1.2, reduced);
    float dissNoise = fbm3(vec2(vUv.x * 7.5 - flowX * 0.45 + uSeed * 1.1, yS * 9.5 + uSeed * 0.7));
    float alphaEnv = smoothstep(0.0, 0.045, uProgress) * mix(1.0, (1.0 - smoothstep(0.0, 0.96, dissT)) * smoothstep(dissT * 0.82 - 0.12, dissT * 0.82 + 0.24, dissNoise + 0.22), step(0.001, dissT));
    float endcap = mix(0.55, 1.0, smoothstep(0.02, 0.12, vUv.x) * (1.0 - smoothstep(0.88, 0.98, vUv.x)));
    vec3 hotC = mix(uCoreColor, vec3(1.0, 0.96, 0.88), 0.22);
    float flashOn = (1.0 - reduced) * step(0.5, uFlashAllowed);
    vec3 activeRgb = vec3(0.0);
    if (uBeamStyle < 0.5) {
      activeRgb = evalCelestial(vUv, yS, widthLive * endcap, flowX, tLive, uSeed, uEnergyBoost, uInkColor, uMidColor, hotC);
    } else if (uBeamStyle < 1.5) {
      activeRgb = evalLightning(vUv, yS, widthLive * endcap, flowX, tLive, uSeed, uEnergyBoost, flashOn, uInkColor, uMidColor, hotC);
    } else {
      activeRgb = evalEclipse(vUv, yS, widthLive * endcap, flowX, tLive, uSeed, uEnergyBoost, uInkColor, uMidColor, hotC);
    }
    float tipFlare = exp(-(((vUv.x - headX) * 14.0) * ((vUv.x - headX) * 14.0) + (yS * 7.5) * (yS * 7.5))) * smoothstep(0.0, 0.03, uProgress) * (1.0 - smoothstep(0.11, 0.20, uProgress)) * (1.0 - reduced);
    float sustain = smoothstep(0.04, 0.14, uProgress) * (1.0 - smoothstep(0.74, 0.96, uProgress));
    float muzG = exp(-dot(vec2((vUv.x - 0.075) * 10.5, yS * 5.8), vec2((vUv.x - 0.075) * 10.5, yS * 5.8)) * 1.8) * sustain * 0.45;
    float impG = exp(-dot(vec2((vUv.x - 0.925) * 10.5, yS * 5.2), vec2((vUv.x - 0.925) * 10.5, yS * 5.2)) * 1.5) * smoothstep(0.12, 0.18, uProgress) * (1.0 - smoothstep(0.74, 0.96, uProgress)) * 0.52;
    activeRgb += mix(uMidColor, hotC, 0.52) * (tipFlare * 0.72 * (0.85 + 0.12 * uEnergyBoost)) + (uMidColor * 0.36 + hotC * 0.42) * (muzG + impG);
    vec3 clampedRgb = activeRgb / (vec3(1.0) + activeRgb * 0.72);
    float calmEnv = smoothstep(0.0, 0.16, uProgress) * (1.0 - smoothstep(0.74, 1.0, uProgress));
    float calmW = max(0.018, 0.095 * endcap * mix(1.0, 0.15, dissT));
    vec3 calmRgb = (uMidColor * (1.0 - smoothstep(calmW * 0.4, calmW * 2.1, dy)) * 0.72 + hotC * exp(-(dy * dy) / max(0.00025, calmW * calmW * 0.55)) * 0.68) * calmEnv * 0.42;
    float finalA = clamp(uOpacity * 0.74 * guard * mix(alphaEnv, calmEnv, reduced), 0.0, 0.74);
    gl_FragColor = vec4(mix(clampedRgb * shootMask * alphaEnv, calmRgb, reduced) * guard, finalA * uModAlpha);
  }
`;

/** #17 `vfx_dao_array` — ornate Daoist casting mandala (8 inner motifs, 6 outer bands, seal-script runes). */
export const VFX_DAO_ARRAY_FRAG = /* glsl */ `
  uniform float uTime;
  uniform float uProgress;
  uniform float uOpacity;
  uniform float uSpinSpeed;
  uniform float uCounterSpin;
  uniform float uSeed;
  uniform float uReducedMotion;
  uniform float uSymmetryN;
  uniform float uInnerMotif;
  uniform float uOuterBandStyle;
  uniform float uRingCount;
  uniform float uComplexity;
  uniform float uSubCircles;
  uniform vec3 uPrimaryColor;
  uniform vec3 uAccentColor;
  uniform vec3 uCoreColor;
  uniform float uModAlpha;
  varying vec2 vUv;

  const float HALF_TURN = 3.14159265359;
  const float TWO_PI = 6.28318530718;

  float sq(float x) { return x * x; }
  vec2 rot2d(vec2 v, float a) { float c = cos(a); float s = sin(a); return vec2(v.x * c - v.y * s, v.x * s + v.y * c); }
  float hash11(float p) { return fract(sin(p * 127.1 + 311.7) * 43758.5453123); }

  void main() {
    float reduced = step(0.5, uReducedMotion);
    float cpx = clamp(uComplexity, 0.0, 1.0);
    float subW = clamp(uSubCircles, 0.0, 1.0);
    vec2 pRaw = (vUv - vec2(0.5)) * 2.0;
    float edgeFade = 1.0 - smoothstep(0.84, 0.985, length(pRaw));

    float bloomEase = 1.0 - pow(max(1.0 - smoothstep(0.0, 0.18, uProgress), 0.0), 2.4);
    float env = smoothstep(0.0, 0.10, uProgress) * (1.0 - smoothstep(0.76, 1.0, uProgress));
    float ignite = exp(-sq((uProgress - 0.16) / 0.10)) * 0.42 * (1.0 - reduced);
    float scaleAnim = mix(mix(0.48, 1.0, bloomEase) * mix(1.0, 1.04, smoothstep(0.76, 1.0, uProgress)), 0.98, reduced);
    vec2 p = pRaw / max(scaleAnim, 0.01);
    float r = length(p);
    float ang = atan(p.y, p.x);

    float nSym = clamp(floor(uSymmetryN + 0.5), 3.0, 12.0);
    float seg = TWO_PI / nSym;
    float spin = mix((uProgress * 1.25 + uTime * 0.48) * uSpinSpeed * uCounterSpin, 0.0, reduced);
    float shim = mix(uTime * 2.1 + uProgress * 5.2, 0.0, reduced);
    float angCw = ang + spin + uSeed * 0.37;
    float angCcw = ang - spin * 1.18 + uSeed * 0.71;
    float angMid = ang + spin * 0.62 + uSeed * 0.53;
    float angFast = ang - spin * 1.38 + uSeed * 0.29;
    float brushCw = 0.78 + 0.22 * cos(angCw * nSym * 2.0);
    float brushCcw = 0.78 + 0.22 * sin(angCcw * nSym * 2.0);

    // 1. Concentric beveled architectural rails & astronomical ticks
    float hasR3 = smoothstep(2.4, 2.6, uRingCount);
    float hasR4 = smoothstep(3.4, 3.6, uRingCount);
    float oRail = exp(-sq((r - 0.654) / (0.0082 * (0.88 + 0.12 * brushCw)))) * 0.95 + exp(-sq((r - 0.626) / 0.0076)) * 0.82;
    float iRail = exp(-sq((r - 0.427) / (0.0080 * (0.88 + 0.12 * brushCcw)))) * 0.90 + exp(-sq((r - 0.403) / 0.0072)) * 0.78;
    float mRail = (exp(-sq((r - 0.495) / 0.0070)) + exp(-sq((r - 0.473) / 0.0068))) * 0.56;
    float oTicks = pow(max(0.5 + 0.5 * cos(angCw * nSym * 6.0), 0.0), 22.0) * smoothstep(0.624, 0.631, r) * (1.0 - smoothstep(0.649, 0.656, r));
    float oMaj = pow(max(0.5 + 0.5 * cos(angCw * nSym * 2.0), 0.0), 28.0) * smoothstep(0.618, 0.626, r) * (1.0 - smoothstep(0.654, 0.664, r));
    float r3In = exp(-sq((r - 0.322) / 0.0072)) * (0.55 + 0.45 * cos(angFast * nSym * 2.0)) * hasR3;
    float apRail = (exp(-sq((r - 0.214) / 0.0068)) + exp(-sq((r - 0.196) / 0.0062)) * 0.75) * hasR4;
    float ringBody = oRail + iRail + mRail + exp(-sq((r - 0.386) / 0.0068)) * (0.35 + 0.65 * cos(angCcw * nSym * 2.0)) * 0.48 + exp(-sq((r - 0.806) / 0.0072)) * 0.62 * hasR3;
    float ringAcc = (oTicks * 0.85 + oMaj * 1.15) * mix(0.45, 1.0, cpx) + r3In * 0.88 + apRail * 0.82;
    float ringCore = (exp(-sq((r - 0.654) / 0.0036)) + exp(-sq((r - 0.626) / 0.0034)) * 0.85) * 0.78 + (exp(-sq((r - 0.427) / 0.0035)) + exp(-sq((r - 0.403) / 0.0032)) * 0.80) * 0.72 + oMaj * 0.55;

    // 2. Ancient seal-script rune band (r = 0.50..0.62)
    float rCells = nSym * 3.0;
    float runeId = floor(mod((angMid / TWO_PI) * rCells, rCells));
    float gx = (fract((angMid / TWO_PI) * rCells) - 0.5) * 2.0;
    float gy = (r - 0.560) / 0.056;
    float gMask = (1.0 - smoothstep(0.68, 0.84, abs(gx))) * (1.0 - smoothstep(0.76, 0.94, abs(gy)));
    float h1 = hash11(runeId + uSeed * 13.7 + nSym * 3.1);
    float h2 = hash11(runeId * 1.73 + uSeed * 29.3 + uInnerMotif * 5.3);
    float h3 = hash11(runeId * 2.41 + uSeed * 47.1 + uOuterBandStyle * 7.7);
    float sTop = exp(-sq((gy - 0.52) / 0.145)) * step(abs(gx), 0.60) * step(0.24, h1);
    float sMid = exp(-sq(gy / 0.145)) * step(abs(gx), mix(0.36, 0.62, step(0.5, h2))) * step(0.32, fract(h1 + h2));
    float sBot = exp(-sq((gy + 0.52) / 0.145)) * step(abs(gx), 0.58) * step(0.28, h3);
    float sVert = exp(-sq((gx - mix(0.0, mix(-0.34, 0.34, step(0.5, h2)), step(0.42, h3))) / 0.150)) * step(abs(gy), 0.66) * step(0.18, h2);
    float sBox = exp(-sq((max(abs(gx), abs(gy - 0.14)) - 0.34) / 0.125)) * step(0.58, fract(h2 + h3));
    float runeRaw = clamp(max(max(sTop, sMid), max(sBot, max(sVert, sBox))), 0.0, 1.0);
    float runeAcc = (runeRaw * gMask * 1.08 + exp(-sq((abs(gx) - 0.94) / 0.095)) * exp(-sq(gy / 0.24)) * 0.65) * mix(0.42, 1.0, cpx);

    // 3. Orbiting vertex medallions & tangential chord web
    float aNodeO = mod(angCw + seg * 0.5, seg) - seg * 0.5;
    vec2 pvO = vec2(r * cos(aNodeO) - 0.640, r * sin(aNodeO));
    float dVo = length(pvO);
    float radO = mix(0.026, 0.064, subW);
    float astroAcc = clamp(exp(-sq((dVo - radO) / 0.0075)) * smoothstep(0.12, 0.45, subW) + exp(-sq((r * cos(aNodeO) - 0.640 * cos(seg * 0.5)) / 0.0068)) * smoothstep(0.415, 0.440, r) * (1.0 - smoothstep(0.625, 0.650, r)) * 0.62 * cpx, 0.0, 1.6);
    float astroCore = exp(-sq(dVo / mix(0.016, 0.019, subW))) * 1.10;

    // 4. Outer rim ornament (6 styles)
    float sectD = abs(fract((angCw / TWO_PI) * nSym) - 0.5) * 2.0;
    float sectIdx = floor(mod((angCw / TWO_PI) * nSym, nSym));
    float barMask = 1.0 - smoothstep(0.54, 0.68, sectD);
    float gap = smoothstep(0.08, 0.19, sectD);
    float ob0 = (exp(-sq((r - 0.692) / 0.0092)) * mix(1.0, gap, step(0.0, sin(sectIdx * 1.57 + 0.35))) + exp(-sq((r - 0.736) / 0.0092)) + exp(-sq((r - 0.780) / 0.0092)) * mix(1.0, gap, step(0.0, cos(sectIdx * 2.35 + 0.75)))) * barMask;
    float ob1 = exp(-sq((r - (0.734 + 0.022 * sin(angCw * nSym))) / 0.0072)) * 0.78 + exp(-sq((r - 0.734) / 0.018)) * exp(-sq(sectD / 0.15));
    float ob2 = exp(-sq((r - (0.696 + 0.088 * pow(max(0.5 + 0.5 * cos(angCw * nSym), 0.0), 0.62))) / 0.0105));
    float ob3 = exp(-sq((r - (0.678 + 0.122 * (1.0 - sectD))) / 0.0095)) + exp(-sq((r - 0.798) / 0.018)) * exp(-sq(sectD / 0.10));
    float ob4 = exp(-sq((r - mix(0.696, 0.774, smoothstep(0.35, 0.47, sectD))) / 0.0092)) + exp(-sq((sectD - 0.41) / 0.062)) * smoothstep(0.688, 0.700, r) * (1.0 - smoothstep(0.770, 0.782, r));
    float ob5 = exp(-sq((r - (0.726 + 0.050 * sin(angCw * nSym + spin * 1.1))) / 0.0105)) + exp(-sq((r - (0.738 + 0.044 * cos(angCw * nSym * 2.0 - spin * 1.25))) / 0.0085)) * 0.85;
    float ow0 = exp(-sq((uOuterBandStyle - 0.0) / 0.30));
    float ow1 = exp(-sq((uOuterBandStyle - 1.0) / 0.30));
    float ow2 = exp(-sq((uOuterBandStyle - 2.0) / 0.30));
    float ow3 = exp(-sq((uOuterBandStyle - 3.0) / 0.30));
    float ow4 = exp(-sq((uOuterBandStyle - 4.0) / 0.30));
    float ow5 = exp(-sq((uOuterBandStyle - 5.0) / 0.30));
    float outerBand = (ob0 * ow0 + ob1 * ow1 + ob2 * ow2 + ob3 * ow3 + ob4 * ow4 + ob5 * ow5) / max(ow0 + ow1 + ow2 + ow3 + ow4 + ow5, 0.0001);

    // 5. Inner sacred geometry (8 motifs)
    float inM = 1.0 - smoothstep(0.408, 0.432, r);
    float aF1 = mod(angCcw, seg) - seg * 0.5;
    float aF2 = mod(angCcw + seg * 0.5, seg) - seg * 0.5;
    float apo = 0.376 * cos(HALF_TURN / nSym);
    float m0 = (exp(-sq((r * cos(aF1) - apo) / 0.010)) + exp(-sq((r * cos(aF2) - apo) / 0.010))) * inM;
    float lotusR = 0.212 + 0.166 * pow(max(0.5 + 0.5 * cos(angCcw * nSym), 0.0), 0.70);
    float m1 = (exp(-sq((r - lotusR) / 0.0105)) + exp(-sq((r - 0.135) / 0.010)) * pow(max(0.5 + 0.5 * cos(angCw * nSym * 2.0), 0.0), 8.0)) * inM;
    vec2 pe = rot2d(p, -spin * 1.12 + uSeed * 0.71);
    float m2 = (exp(-sq((r - 0.296) / 0.0105)) + exp(-sq((length(pe - vec2(0.088, 0.0)) - 0.232) / 0.0105))) * inM;
    float m3 = (exp(-sq((r - (0.140 + 0.013 * sin(angCcw * nSym))) / 0.009)) + exp(-sq((r - (0.252 + 0.015 * cos(angCw * nSym))) / 0.0098)) + exp(-sq((r - 0.352) / 0.009))) * inM;
    float bPerp = r * abs(sin(aF1));
    float m4 = (exp(-sq((bPerp - 0.038 * (1.0 - smoothstep(0.14, 0.405, r))) / 0.0072)) + exp(-sq(bPerp / 0.0048)) * 0.9) * smoothstep(0.04, 0.10, r) * inM;
    float m5 = (exp(-sq((r * cos(aF1) - apo * 0.96) / 0.0095)) + exp(-sq((r * cos(aF2) - apo * 0.56) / 0.0088)) + exp(-sq((r * abs(sin(aF2))) / 0.0062))) * inM;
    float m6 = (pow(max(0.5 + 0.5 * cos(angCcw * max(2.0, floor(nSym * 0.5 + 0.5)) + r * 15.2), 0.0), 5.5) * smoothstep(0.06, 0.13, r) + exp(-sq((r - 0.125) / 0.0095))) * inM;
    float ch = max(abs(pe.x), abs(pe.y));
    float m7 = (exp(-sq((ch - 0.292) / 0.010)) + exp(-sq((ch - 0.206) / 0.0095)) + exp(-sq((ch - 0.118) / 0.0088))) * inM;
    float mw0 = exp(-sq((uInnerMotif - 0.0) / 0.30));
    float mw1 = exp(-sq((uInnerMotif - 1.0) / 0.30));
    float mw2 = exp(-sq((uInnerMotif - 2.0) / 0.30));
    float mw3 = exp(-sq((uInnerMotif - 3.0) / 0.30));
    float mw4 = exp(-sq((uInnerMotif - 4.0) / 0.30));
    float mw5 = exp(-sq((uInnerMotif - 5.0) / 0.30));
    float mw6 = exp(-sq((uInnerMotif - 6.0) / 0.30));
    float mw7 = exp(-sq((uInnerMotif - 7.0) / 0.30));
    float motif = (m0 * mw0 + m1 * mw1 + m2 * mw2 + m3 * mw3 + m4 * mw4 + m5 * mw5 + m6 * mw6 + m7 * mw7) / max(mw0 + mw1 + mw2 + mw3 + mw4 + mw5 + mw6 + mw7, 0.0001);

    // 6. Rune sparks, focal crosshair & center jewel
    float pulse = mix(0.82 + 0.18 * sin(uTime * 6.2 + uProgress * 9.0 + uSeed), 0.88, reduced);
    float spkU = fract(((angCw + shim * 0.35) / TWO_PI) * (nSym * 4.0)) - 0.5;
    float sparks = exp(-sq((r - 0.560) / 0.016)) * exp(-sq(spkU / 0.11)) * (0.45 + 0.55 * sin(shim * 2.6 + uSeed)) * cpx;
    vec2 pf = rot2d(p, spin * 1.45 + uSeed * 0.5);
    float focalCross = (exp(-sq(abs(pf.x) / 0.0045)) + exp(-sq(abs(pf.y) / 0.0045))) * (1.0 - smoothstep(0.055, 0.115, r)) * 0.85;
    float centerJewel = exp(-sq(r / 0.078)) * (0.70 + 0.30 * pulse);

    vec3 rgb = uPrimaryColor * (ringBody + outerBand * 0.90 + motif * 0.86 + exp(-sq(r / 0.54)) * 0.15)
      + uAccentColor * (ringAcc * 0.92 + runeAcc * 1.05 + astroAcc * 0.96 + outerBand * 0.52 + motif * 0.55 + sparks * 0.90)
      + uCoreColor * (ringCore + astroCore * 0.85 + motif * 0.45 + focalCross * 0.75 + centerJewel * 0.72 + sparks * 0.55 + ignite * (ringCore + astroCore + centerJewel));
    float finalA = clamp(uOpacity * env * edgeFade, 0.0, 1.0);
    gl_FragColor = vec4(rgb * mix(1.0, 0.62, reduced), finalA * uModAlpha);
  }
`;

/** All 17 ported fight GLSL shaders indexed by canonical Godot shader stem. */
export const FIGHT_SHADERS: Readonly<Record<string, FightShaderDef>> = Object.fromEntries(
  [
    ...BACKDROP_AND_UI_SHADERS,
    ...STROKE_AND_PROJ_SHADERS,
    ...FIELD_SHADERS,
    { name: "vfx_qi_beam", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_QI_BEAM_FRAG, additive: true, transparent: true },
    { name: "vfx_dao_array", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_DAO_ARRAY_FRAG, additive: true, transparent: true },
  ].map((s) => [s.name, s]),
);

/** Canonical ordered list of all 17 fight GLSL shader names (`vfx_census.json`). */
export const FIGHT_SHADER_NAMES: readonly string[] = Object.keys(FIGHT_SHADERS);
