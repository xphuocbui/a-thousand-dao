/**
 * Ported GLSL shaders (1-4 of 17):
 * `duel_scroll_backdrop`, `vfx_portrait_juice`, `vfx_domain_wash`, `vfx_ward_mandala`.
 */

import { FIGHT_QUAD_VERT, type FightShaderDef } from "./common.js";

/** #1 `duel_scroll_backdrop` — atmospheric scroll backdrop (place, tribulation storm, mountain-ink wash). */
export const DUEL_SCROLL_BACKDROP_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform float uTime;
  uniform float uUseTexture;
  uniform float uIsTribulation;
  uniform float uReducedMotion;
  uniform vec3 uRegionTint;
  uniform float uDesaturate;
  uniform float uExposure;
  uniform float uVignetteStrength;
  uniform vec3 uVignetteColor;
  uniform vec3 uTribPrimary;
  uniform vec3 uTribShadow;
  uniform float uRectAspect;
  uniform float uTexAspect;
  varying vec2 vUv;

  float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
  }

  float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
  }

  float fbm(vec2 p) {
    float v = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; i++) {
      v += amp * valueNoise(p);
      p = p * 2.03 + vec2(17.1, 31.7);
      amp *= 0.5;
    }
    return v;
  }

  void main() {
    vec2 uv = vUv;
    vec3 col;

    if (uIsTribulation > 0.5) {
      vec3 pri = uTribPrimary;
      vec3 shd = uTribShadow;
      vec3 skyTop = mix(vec3(0.032, 0.038, 0.064), shd * 0.65, 0.72);
      vec3 skyMid = mix(vec3(0.051, 0.063, 0.094), shd, 0.80);
      vec3 rimGlow = mix(shd * 1.35, pri * 0.44, 0.68);
      col = mix(skyTop, skyMid, smoothstep(0.0, 0.65, uv.y));
      float horizon = smoothstep(0.56, 0.96, uv.y) * (1.0 - smoothstep(0.92, 1.0, uv.y) * 0.35);
      col = mix(col, rimGlow, horizon * 0.64);

      float drift = (uReducedMotion > 0.5) ? 0.0 : uTime * 0.028;
      float n1 = fbm(vec2(uv.x * 4.5 + drift, uv.y * 2.6 - drift * 0.25));
      float n2 = fbm(vec2(uv.x * 8.0 - drift * 0.65 + 3.7, uv.y * 4.2 + 1.9));
      float clouds = smoothstep(0.32, 0.78, n1 * 0.68 + n2 * 0.32);
      vec3 cloudLow = mix(vec3(0.098, 0.114, 0.165), mix(shd * 1.45, pri * 0.28, 0.38), 0.78);
      vec3 cloudHi = mix(vec3(0.220, 0.173, 0.302), mix(shd * 1.25, pri * 0.56, 0.68), 0.82);
      col = mix(col, mix(cloudLow, cloudHi, horizon), clouds * 0.48);

      float veinN = fbm(vec2(uv.x * 10.5 + drift * 1.35, uv.y * 5.6 - drift * 0.45));
      float veinRidge = 1.0 - abs(veinN * 2.0 - 1.0);
      float veins = pow(clamp(veinRidge, 0.0, 1.0), 6.0) * smoothstep(0.08, 0.88, 1.0 - uv.y) * clouds;
      float pulse = (uReducedMotion > 0.5) ? 0.52 : (0.46 + 0.54 * abs(sin(uTime * 1.15 + uv.x * 3.2) * cos(uTime * 1.75 + 0.9)));
      col += pri * veins * (0.24 + 0.22 * pulse);
    } else if (uUseTexture > 1.5) {
      // Mode 1: Fallback arena painting (arena_sect_courtyard / arena_pine_ridge, lum ~50).
      // Matches v1 _arena_backdrop self_modulate=(0.58, 0.54, 0.52) with zero desaturation
      // and a gentle radial vignette (no harsh top/bottom black wipe).
      vec2 imgUv = vec2(uv.x, 1.0 - uv.y);
      float rRatio = max(uRectAspect, 0.2) / max(uTexAspect, 0.2);
      if (rRatio > 1.0) {
        // Slight upper-horizon focal bias so wide Duel Scroll stages preserve temple eaves & skyline.
        imgUv.y = (imgUv.y - 0.5) / rRatio + 0.56;
      } else {
        imgUv.x = (imgUv.x - 0.5) * rRatio + 0.5;
      }
      vec4 tex = texture2D(uTexture, clamp(imgUv, vec2(0.0), vec2(1.0)));
      col = tex.rgb * vec3(0.58, 0.54, 0.52);
      float radial = length((uv - vec2(0.5)) * vec2(1.18, 1.32));
      float innerVig = smoothstep(0.0, 0.52, radial) * 0.16;
      float outerVig = smoothstep(0.52, 1.08, radial) * 0.62;
      float arenaVig = clamp((innerVig + outerVig) * uVignetteStrength, 0.0, 0.78);
      col = mix(col, uVignetteColor, arenaVig);
      gl_FragColor = vec4(col, 1.0);
      return;
    } else if (uUseTexture > 0.5) {
      // Mode 0: Crisp 1536x864 place painting (assets/art/places/*.webp, lum ~110).
      // Three.js textures have flipY=true while FIGHT_QUAD_VERT flips vUv.y to Godot top-down;
      // flip back here and apply aspect-preserving cover framing so landscapes stay sharp.
      vec2 imgUv = vec2(uv.x, 1.0 - uv.y);
      float rRatio = max(uRectAspect, 0.2) / max(uTexAspect, 0.2);
      if (rRatio > 1.0) {
        // Slight upper-horizon focal bias so wide Duel Scroll stages preserve temple eaves & skyline.
        imgUv.y = (imgUv.y - 0.5) / rRatio + 0.56;
      } else {
        imgUv.x = (imgUv.x - 0.5) * rRatio + 0.5;
      }
      vec4 tex = texture2D(uTexture, clamp(imgUv, vec2(0.0), vec2(1.0)));
      float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
      col = mix(tex.rgb, vec3(lum), uDesaturate) * uExposure;
    } else {
      vec3 washTop = vec3(0.102, 0.078, 0.063);
      vec3 washBot = vec3(0.149, 0.106, 0.078);
      col = mix(washTop, washBot, smoothstep(0.0, 1.0, uv.y));
      col = mix(col, uRegionTint, 0.26);

      float ridgeFar = 0.52 + 0.08 * sin(uv.x * 5.2 + 0.7) + 0.04 * sin(uv.x * 13.0 + 2.1);
      float ridgeNear = 0.68 + 0.07 * sin(uv.x * 3.8 + 2.4) + 0.03 * cos(uv.x * 9.5);
      float farMask = smoothstep(ridgeFar - 0.03, ridgeFar + 0.03, uv.y);
      float nearMask = smoothstep(ridgeNear - 0.025, ridgeNear + 0.025, uv.y);
      col = mix(col, col * 0.76, farMask * 0.55);
      col = mix(col, col * 0.62, nearMask * 0.70);
    }

    vec2 centered = (uv - vec2(0.5)) * vec2(1.35, 1.45);
    float radVig = smoothstep(0.32, 1.08, length(centered));
    float tbVig = smoothstep(0.26, 0.50, abs(uv.y - 0.5));
    float vig = clamp(max(radVig, tbVig * 0.88) * uVignetteStrength, 0.0, 0.94);
    col = mix(col, uVignetteColor, vig);
    gl_FragColor = vec4(col, 1.0);
  }
`;

/** #2 `vfx_portrait_juice` — hero-glow rim & directional outer-edge hit glint overlay. */
export const VFX_PORTRAIT_JUICE_FRAG = /* glsl */ `
  uniform float uTime;
  uniform vec3 uRimColor;
  uniform float uRimStrength;
  uniform vec3 uFlashColor;
  uniform float uFlashAmount;
  uniform float uImpactSide;
  uniform float uReducedMotion;
  uniform float uModAlpha;
  varying vec2 vUv;

  const vec3 PARCHMENT_GOLD = vec3(0.957, 0.902, 0.768);
  const vec3 HOT_IVORY = vec3(0.992, 0.969, 0.918);

  void main() {
    vec2 uv = vUv;
    float dx = min(uv.x, 1.0 - uv.x);
    float dy = min(uv.y, 1.0 - uv.y);
    float edgeDist = min(dx, dy);

    float outerLine = 1.0 - smoothstep(0.0, 0.032, edgeDist);
    float innerHalo = 1.0 - smoothstep(0.018, 0.125, edgeDist);
    float cornerAccent = (1.0 - smoothstep(0.0, 0.16, dx)) * (1.0 - smoothstep(0.0, 0.16, dy));

    float reduced = step(0.5, uReducedMotion);
    float shimmer = 1.0 + 0.10 * sin(uTime * 4.8 + uv.y * 4.5) * (1.0 - reduced);
    float heroRim = clamp((outerLine * 0.90 + innerHalo * 0.36 + cornerAccent * 0.32), 0.0, 1.0)
      * uRimStrength * shimmer;

    float leftW = 1.0 - smoothstep(0.0, 0.58, uv.x);
    float rightW = 1.0 - smoothstep(0.0, 0.58, 1.0 - uv.x);
    float dirWeight = mix(1.0, mix(leftW, rightW, step(0.0, uImpactSide)), abs(uImpactSide));
    float struckEdge = mix(edgeDist, mix(uv.x, 1.0 - uv.x, step(0.0, uImpactSide)), abs(uImpactSide));
    float struckGlint = (1.0 - smoothstep(0.0, 0.055, struckEdge))
      * (1.0 - smoothstep(0.0, 0.45, abs(uv.y - 0.5) * 1.15));

    float effFlash = uFlashAmount * (1.0 - reduced);
    float flashRim = ((outerLine * 0.92 + innerHalo * 0.42) * mix(0.28, 1.0, dirWeight)
      + struckGlint * 0.65 * abs(uImpactSide)) * effFlash;

    float heroW = heroRim * 0.56;
    float flashW = flashRim * 0.68;
    vec3 heroRgb = mix(uRimColor * 1.04, PARCHMENT_GOLD, clamp(outerLine * 0.24, 0.0, 0.40));
    vec3 flashRgb = mix(uFlashColor * 1.08, HOT_IVORY, clamp(flashRim * 0.62 + outerLine * 0.28, 0.0, 0.86));
    float totalW = max(heroW + flashW, 0.0001);
    vec3 rgb = (heroRgb * heroW + flashRgb * flashW) / totalW;
    float alpha = clamp(heroW + flashW, 0.0, 0.84);
    gl_FragColor = vec4(rgb, alpha * uModAlpha);
  }
`;

/** #3 `vfx_domain_wash` — Tier-3 panoramic ink-bleed Domain Takeover wash. */
export const VFX_DOMAIN_WASH_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform float uHasTexture;
  uniform float uProgress;
  uniform float uDimStrength;
  uniform float uReducedMotion;
  uniform vec3 uTintColor;
  uniform vec3 uSecondaryColor;
  uniform float uRectAspect;
  uniform float uTexAspect;
  uniform float uModAlpha;
  varying vec2 vUv;

  const vec3 ROSEWOOD_INK = vec3(0.051, 0.031, 0.024);
  const vec3 PARCHMENT_CREST = vec3(0.929, 0.886, 0.800);

  float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
  }

  float valueNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
  }

  float fbm2(vec2 p) {
    return 0.62 * valueNoise(p) + 0.38 * valueNoise(p * 2.13 + vec2(4.7, 2.9));
  }

  void main() {
    vec2 uv = vUv;
    float reduced = step(0.5, uReducedMotion);
    float motionOn = 1.0 - reduced;

    float ratio = max(uRectAspect, 0.5) / max(uTexAspect, 0.5);
    float cropY = clamp(1.0 / min(ratio, 1.18), 0.84, 1.0);
    float spanX = clamp((1.0 / max(ratio, 0.5)) / cropY * 1.12, 0.78, 1.0);

    vec2 flowUv;
    flowUv.x = (uv.x - 0.5) / spanX + 0.5 + (uProgress - 0.5) * 0.022 * motionOn;
    flowUv.y = (uv.y - 0.5) * cropY + 0.5 + sin(uv.x * 6.2831853 + uProgress * 3.1) * 0.005 * motionOn;

    float inX = smoothstep(0.0, 0.035, flowUv.x) * (1.0 - smoothstep(0.965, 1.0, flowUv.x));
    float inY = smoothstep(0.0, 0.025, flowUv.y) * (1.0 - smoothstep(0.975, 1.0, flowUv.y));
    float bounds = inX * inY;

    float washNoise = fbm2(vec2(uv.x * uRectAspect * 1.85, uv.y * 3.6));
    vec2 clampedFlowUv = clamp(flowUv, vec2(0.0), vec2(1.0));
    vec4 tex = texture2D(uTexture, vec2(clampedFlowUv.x, 1.0 - clampedFlowUv.y));
    float texMask = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * bounds;
    float procMask = clamp(washNoise * 1.15 * bounds, 0.0, 1.0);
    float mask = smoothstep(0.03, 0.95, mix(procMask, texMask, uHasTexture));

    float radialBias = length((uv - vec2(0.5)) * vec2(1.0, 1.25)) * 0.34;
    float bleedField = clamp(washNoise * 0.68 + radialBias, 0.0, 1.0);
    float enterT = clamp(uProgress / 0.22, 0.0, 1.0);
    float exitT = clamp((1.0 - uProgress) / 0.24, 0.0, 1.0);
    float enterBleed = smoothstep(bleedField - 0.18, bleedField + 0.12, enterT * 1.18);
    float exitBleed = smoothstep(bleedField - 0.18, bleedField + 0.12, exitT * 1.18);
    float calmEnv = smoothstep(0.0, 0.22, uProgress) * (1.0 - smoothstep(0.76, 1.0, uProgress));
    float env = mix(enterBleed * exitBleed, calmEnv, reduced);

    float frontRing = ((1.0 - smoothstep(0.18, 0.94, enterBleed)) * smoothstep(0.02, 0.22, enterBleed) * (1.0 - step(0.24, uProgress))
      + (1.0 - smoothstep(0.18, 0.94, exitBleed)) * smoothstep(0.02, 0.22, exitBleed) * step(0.74, uProgress)) * motionOn;

    float centerGlow = 1.0 - smoothstep(0.16, 0.96, length((uv - vec2(0.5)) * vec2(1.08, 1.26)));
    float edgeY = min(uv.y, 1.0 - uv.y);
    float edgeX = min(uv.x, 1.0 - uv.x);
    float brassRule = (1.0 - smoothstep(0.0, 0.012, edgeY)) * 0.82;
    float edgeVig = clamp((1.0 - smoothstep(0.0, 0.048, edgeY)) * 0.55 + (1.0 - smoothstep(0.0, 0.026, edgeX)) * 0.34, 0.0, 1.0);

    float tintLuma = dot(uTintColor, vec3(0.299, 0.587, 0.114));
    vec3 mineralTint = mix(vec3(tintLuma), uTintColor, 0.80);
    vec3 domainCol = mix(mineralTint, uSecondaryColor, smoothstep(0.46, 0.88, mask) * 0.65);
    domainCol = mix(domainCol, PARCHMENT_CREST, smoothstep(0.76, 0.98, mask) * 0.36);

    vec3 washCol = mix(ROSEWOOD_INK, domainCol * (0.76 + 0.28 * centerGlow), clamp(mask * 0.84, 0.0, 0.88));
    washCol = mix(washCol, uSecondaryColor * 0.96, clamp(edgeVig * 0.30 + brassRule * 0.55, 0.0, 0.72));
    washCol = mix(washCol, ROSEWOOD_INK * 0.7 + uSecondaryColor * 0.28, clamp(frontRing * 0.38, 0.0, 0.38));

    float alpha = clamp((uDimStrength + mask * 0.24 + brassRule * 0.14) * env, 0.0, 0.92);
    gl_FragColor = vec4(washCol, alpha * uModAlpha);
  }
`;

/** #4 `vfx_ward_mandala` — additive spirit-barrier shield with ripples, Voronoi cracks & shatter. */
export const VFX_WARD_MANDALA_FRAG = /* glsl */ `
  uniform float uTime;
  uniform float uAngleRad;
  uniform vec3 uTintColor;
  uniform vec3 uCoreColor;
  uniform float uOpacity;
  uniform float uAbsorbPulse;
  uniform float uCrackAmount;
  uniform float uShatterProgress;
  uniform float uColourblindDashed;
  uniform vec2 uFrameSize;
  uniform float uReducedMotion;
  uniform float uCalmMode;
  uniform float uFlashAllowed;
  uniform float uFacing;
  uniform sampler2D uShellTex;
  uniform float uUseShellTex;
  uniform vec2 uHitUv;
  uniform float uRippleProgress;
  uniform float uRippleStrength;
  uniform float uCrackLevel;
  uniform float uCrackSeed;
  uniform float uModAlpha;
  varying vec2 vUv;

  float sq(float x) { return x * x; }

  float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
  }

  vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
  }

  float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
  }

  float fbm2(vec2 p) {
    return vnoise(p) * 0.65 + vnoise(p * 2.07 + vec2(17.3, 9.1)) * 0.35;
  }

  float voronoiEdge(vec2 x, float s) {
    vec2 n = floor(x);
    vec2 f = fract(x);
    vec2 mg = vec2(0.0);
    vec2 mr = vec2(0.0);
    float md = 8.0;
    for (int j = -1; j <= 1; j++) {
      for (int i = -1; i <= 1; i++) {
        vec2 g = vec2(float(i), float(j));
        vec2 o = 0.14 + 0.72 * hash22(n + g + vec2(s * 13.37, s * 7.19));
        vec2 r = g + o - f;
        float d = dot(r, r);
        if (d < md) { md = d; mr = r; mg = g; }
      }
    }
    float edgeD = 8.0;
    for (int j = -1; j <= 1; j++) {
      for (int i = -1; i <= 1; i++) {
        vec2 g = mg + vec2(float(i), float(j));
        vec2 o = 0.14 + 0.72 * hash22(n + g + vec2(s * 13.37, s * 7.19));
        vec2 r = g + o - f;
        if (dot(mr - r, mr - r) > 0.00001) {
          edgeD = min(edgeD, dot(0.5 * (mr + r), normalize(r - mr)));
        }
      }
    }
    return max(edgeD, 0.0);
  }

  void main() {
    float edgeGuard = smoothstep(0.0, 0.05, vUv.x) * smoothstep(0.0, 0.05, 1.0 - vUv.x)
      * smoothstep(0.0, 0.05, vUv.y) * smoothstep(0.0, 0.05, 1.0 - vUv.y);
    float motionOn = 1.0 - step(0.5, max(uReducedMotion, uCalmMode));
    float flashGate = clamp(uFlashAllowed, 0.0, 1.0) * motionOn;
    float flowT = (uTime * 0.55 + uAngleRad * 0.45) * motionOn;
    vec2 fsz = max(uFrameSize, vec2(48.0));
    vec2 texUv = (uFacing >= 0.0) ? vUv : vec2(1.0 - vUv.x, vUv.y);

    float shatterFlash = 0.0;
    float shatterMask = 1.0;
    if (uShatterProgress > 0.001) {
      float sp = clamp(uShatterProgress, 0.0, 1.0);
      texUv.x -= sp * 0.06 * motionOn;
      texUv.y = (texUv.y - 0.5) / (1.0 + sp * 0.14 * motionOn) + 0.5;
      shatterFlash = ((sp < 0.24) ? (sin(clamp(sp / 0.24, 0.0, 1.0) * 3.14159265) * 1.15) : 0.0) * clamp(uFlashAllowed, 0.0, 1.0) * motionOn;
      float nDissolve = fbm2(texUv * vec2(7.0, 9.0) + vec2(uCrackSeed * 3.7, 1.9));
      float dCut = smoothstep(sp * 1.18 - 0.22, sp * 1.18 + 0.06, nDissolve);
      shatterMask = mix(1.0, dCut, smoothstep(0.10, 0.20, sp)) * (1.0 - smoothstep(0.65, 1.0, sp));
    }

    float inBounds = step(0.0, texUv.x) * step(texUv.x, 1.0) * step(0.0, texUv.y) * step(texUv.y, 1.0);
    float luma = 0.0;
    if (uUseShellTex > 0.5) {
      vec2 shellUv = clamp(texUv, vec2(0.0), vec2(1.0));
      vec4 tex = texture2D(uShellTex, vec2(shellUv.x, 1.0 - shellUv.y));
      luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114)) * tex.a * inBounds;
    } else {
      vec2 pFb = (texUv - vec2(0.5)) * 2.0;
      float xArc = 0.44 - 0.54 * pFb.y * pFb.y;
      float dx = pFb.x - xArc;
      float tipEnv = 1.0 - smoothstep(0.66, 0.90, abs(pFb.y));
      float rim = exp(-sq(dx / 0.052)) * tipEnv;
      float body = (1.0 - smoothstep(-0.02, 0.04, dx)) * smoothstep(-0.56, -0.02, dx) * tipEnv;
      luma = clamp(rim * 0.92 + body * 0.34, 0.0, 1.0) * inBounds;
    }
    float mask = smoothstep(0.03, 0.15, luma);

    float hot = smoothstep(0.54, 0.94, luma);
    float shimmer = mix(1.0, 0.90 + 0.10 * sin(texUv.y * 9.0 - flowT * 3.4), motionOn);
    float breath = mix(1.0, 0.94 + 0.06 * sin(flowT * 2.3), motionOn);
    vec3 rgb = mix(uTintColor, uCoreColor, hot * 0.72) * (luma * mask * 1.18 * shimmer * breath);

    // A flash-denied hit keeps only a faint travelling ring: no hot-spot, and ringGain holds the added light
    // to 0.04, under the WCAG 2.3.1 luminance step (0.1) even over a white robe.
    if (uRippleStrength > 0.001 && uRippleProgress < 0.999 && motionOn > 0.001) {
      float progC = clamp(uRippleProgress, 0.0, 1.0);
      vec2 aspect = vec2(fsz.x / max(fsz.y, 1.0), 1.0);
      float hitD = length((vUv - uHitUv) * aspect);
      float waveR1 = mix(0.015, 0.58, pow(max(progC, 0.0), 0.72));
      float ring1 = exp(-sq((hitD - waveR1) / 0.032));
      float ring2 = exp(-sq((hitD - max(0.0, waveR1 - 0.10)) / 0.024)) * 0.52 * smoothstep(0.08, 0.22, progC);
      float hitBloom = exp(-sq(hitD / 0.070)) * (1.0 - smoothstep(0.0, 0.44, progC)) * 1.15 * flashGate;
      float ringGain = mix(0.06, 1.0, flashGate);
      float ripEnv = (1.0 - smoothstep(0.62, 1.0, progC)) * clamp(uRippleStrength, 0.0, 1.5) * motionOn;
      rgb += mix(uTintColor, uCoreColor, 0.72) * (((ring1 * 1.10 + ring2 * 0.55) * ringGain + hitBloom) * ripEnv * (0.35 + 1.25 * luma) * mask);
    }

    if (uAbsorbPulse > 0.001 && flashGate > 0.001) {
      rgb += mix(uTintColor, uCoreColor, 0.65) * (clamp(uAbsorbPulse, 0.0, 1.0) * 0.48 * flashGate * mask * (0.4 + luma));
    }

    float effCrack = max(clamp(uCrackLevel, 0.0, 1.0), clamp(uCrackAmount, 0.0, 1.0));
    if (effCrack > 0.03) {
      float cLevel = effCrack * smoothstep(0.03, 0.08, effCrack);
      vec2 pOri = (texUv - vec2(0.5)) * 2.0;
      vec2 crackP = vec2(pOri.x * fsz.x, pOri.y * fsz.y) / 48.0;
      crackP += vec2(0.14 * sin(crackP.y * 2.4 + uCrackSeed), 0.12 * cos(crackP.x * 2.6 - uCrackSeed));
      float v1 = voronoiEdge(crackP, uCrackSeed + 1.0);
      float v2 = voronoiEdge(crackP * 1.85 + vec2(3.7, -2.1), uCrackSeed + 7.3);
      float bodyMask = mask * smoothstep(0.18, 0.55, luma);
      float primaryCrack = (1.0 - smoothstep(0.006, mix(0.022, 0.056, cLevel), v1)) * bodyMask;
      float branchCrack = (1.0 - smoothstep(0.005, 0.028, v2)) * bodyMask * smoothstep(0.28, 0.82, cLevel) * 0.72;
      float edgeStress = (1.0 - smoothstep(0.014, 0.130, v1)) * bodyMask * cLevel * 0.46;
      float stressPulse = 0.90 + 0.10 * sin(flowT * 4.8 + pOri.y * 4.0) * motionOn;
      vec3 stressAmber = vec3(0.96, 0.56, 0.18);
      vec3 crackCol = mix(stressAmber, uCoreColor, smoothstep(0.25, 0.92, effCrack));
      rgb += stressAmber * clamp(edgeStress * stressPulse, 0.0, 0.90) * 0.65
        + crackCol * clamp((primaryCrack * 1.25 + branchCrack) * (0.48 + 0.72 * cLevel) * stressPulse, 0.0, 1.35) * mix(0.82, 1.25, effCrack);
    }

    if (uColourblindDashed > 0.5) {
      float arcCoord = (texUv.y - 0.5) * 2.0 * (fsz.y / 28.0);
      float dashA = smoothstep(-0.12, 0.12, sin(arcCoord * 3.4));
      float cbBody = mask * smoothstep(0.35, 0.80, luma);
      rgb *= mix(1.0, mix(0.52, 1.15, dashA), cbBody);
      rgb += uCoreColor * (dashA * cbBody * 0.42);
    }

    if (shatterFlash > 0.001) {
      rgb += uCoreColor * shatterFlash * mask * (0.5 + luma);
    }

    float finalMask = shatterMask * edgeGuard;
    float energyScale = clamp(finalMask * uOpacity * uModAlpha, 0.0, 1.0);
    gl_FragColor = vec4(rgb * smoothstep(0.0, 0.01, finalMask), energyScale);
  }
`;

export const BACKDROP_AND_UI_SHADERS: readonly FightShaderDef[] = [
  { name: "duel_scroll_backdrop", vertexShader: FIGHT_QUAD_VERT, fragmentShader: DUEL_SCROLL_BACKDROP_FRAG, additive: false, transparent: false },
  { name: "vfx_portrait_juice", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_PORTRAIT_JUICE_FRAG, additive: false, transparent: true },
  { name: "vfx_domain_wash", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_DOMAIN_WASH_FRAG, additive: false, transparent: true },
  { name: "vfx_ward_mandala", vertexShader: FIGHT_QUAD_VERT, fragmentShader: VFX_WARD_MANDALA_FRAG, additive: true, transparent: true },
];
