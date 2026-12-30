/**
 * WebGL2 GLSL3 (`glslVersion: THREE.GLSL3`) shaders for Living Fighters core bodies & motes:
 * 1. `living_fighter` (`LIVING_FIGHTER_FRAG`)
 * 2. `living_boss` (`LIVING_BOSS_FRAG`)
 * 3. `living_motes` (`LIVING_MOTES_VERT`, `LIVING_MOTES_FRAG`)
 *
 * Uses `FIGHT_QUAD_VERT` top-down `vUv` convention (`y=0` top, `y=1` bottom) with
 * `sampleTopDown` / `sampleTopDownGrad` / `sampleTopDownLod` for exact 1:1 math parity.
 * Contains zero eye animation or facial overlay logic.
 */

import * as THREE from "three";

/** Shared premultiplied-alpha blending matching Godot `blend_premul_alpha`. */
export const LIVING_PREMUL_BLEND: Partial<THREE.ShaderMaterialParameters> = {
  glslVersion: THREE.GLSL3,
  transparent: true,
  depthWrite: false,
  blending: THREE.CustomBlending,
  blendSrc: THREE.OneFactor,
  blendDst: THREE.OneMinusSrcAlphaFactor,
  blendEquation: THREE.AddEquation,
  blendSrcAlpha: THREE.OneFactor,
  blendDstAlpha: THREE.OneMinusSrcAlphaFactor,
  blendEquationAlpha: THREE.AddEquation,
};

/** Shared GLSL3 helper block: hash, value noise, 4-octave FBM, and top-down texture samplers. */
export const LIVING_NOISE_GLSL = /* glsl */ `
float hash12(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
  vec2 i = floor(p); vec2 f = fract(p);
  vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
  float v = 0.0; float a = 0.52;
  for (int i = 0; i < 4; i++) { v += a * vnoise(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 7.3; a *= 0.5; }
  return v;
}
float sq(float x) { return x * x; }
vec4 sampleTopDown(sampler2D tex, vec2 gUv) { return texture(tex, vec2(gUv.x, 1.0 - gUv.y)); }
vec4 sampleTopDownGrad(sampler2D tex, vec2 gUv, vec2 ddx, vec2 ddy) { return textureGrad(tex, vec2(gUv.x, 1.0 - gUv.y), vec2(ddx.x, -ddx.y), vec2(ddy.x, -ddy.y)); }
vec4 sampleTopDownLod(sampler2D tex, vec2 gUv, float lod) { return textureLod(tex, vec2(gUv.x, 1.0 - gUv.y), lod); }
`;

/** Standard GLSL3 quad vertex shader emitting Godot top-down `vUv` (`y=0` top, `y=1` bottom). */
export const LIVING_QUAD_VERT = /* glsl */ `
out vec2 vUv;
void main() { vUv = vec2(uv.x, 1.0 - uv.y); gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }
`;

/** Shader 1: `living_fighter` body, hair/cloth wave sway, SDF qi aura, 5 body statuses, vitals. */
export const LIVING_FIGHTER_FRAG = /* glsl */ `
precision highp float;
in vec2 vUv; out vec4 fragColor;
uniform sampler2D uTexture; uniform sampler2D uLoose; uniform sampler2D uOutside;
uniform float uHasLoose; uniform float uHasOutside;
uniform vec2 uPic; uniform float uMargin; uniform float uPx; uniform float uTime; uniform float uToward; uniform float uFlipX;
uniform float uLean; uniform float uHurt; uniform float uRush; uniform float uFlash; uniform float uPower;
uniform float uOrbitSize; uniform float uOrbit; uniform float uSway; uniform float uSmear; uniform float uBreathAmp;
uniform vec3 uQiDark; uniform vec3 uQiMid; uniform vec3 uQiBright; uniform float uQiRise;
uniform vec4 uFocus; uniform vec2 uBody; uniform vec4 uGlowLight; uniform float uNeck;
uniform float uBurnStrength; uniform float uFrostStrength; uniform float uPoisonStrength; uniform float uBoundStrength; uniform float uSoulSlip;
uniform vec3 uPoisonTint; uniform vec3 uBoundTint; uniform vec3 uSoulTint;
uniform float uHpShare; uniform float uDefeated;
${LIVING_NOISE_GLSL}
vec2 crystal(vec2 p) {
  vec2 g = floor(p); vec2 f = fract(p); float a = 9.0; float b = 9.0; float id = 0.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 o = vec2(float(x), float(y)); vec2 r = o + vec2(hash12(g + o), hash12(g + o + 41.7)) - f;
      float d = dot(r, r);
      if (d < a) { b = a; a = d; id = hash12(g + o + 7.1); } else if (d < b) { b = d; }
    }
  }
  return vec2(sqrt(b) - sqrt(a), id);
}
vec3 qiRamp(float h) { float k = clamp(h, 0.0, 1.0); return mix(mix(uQiDark, uQiMid, smoothstep(0.0, 0.5, k)), uQiBright, smoothstep(0.5, 1.0, k)); }
vec3 burnRamp(float h) { float k = clamp(h, 0.0, 1.0); return mix(mix(vec3(0.42, 0.03, 0.02), vec3(1.0, 0.32, 0.06), smoothstep(0.0, 0.5, k)), vec3(1.0, 0.86, 0.48), smoothstep(0.5, 1.0, k)); }
float comet(vec2 s, float k, float side) {
  float a0 = uTime * (1.5 + 0.35 * k) + k * 2.2;
  vec2 c = vec2(0.0, (k - 1.0) * 74.0 + 9.0 * sin(uTime * 0.8 + k * 2.0));
  float tilt = (k - 1.0) * 0.30 + 0.10;
  vec2 r = vec2(128.0 - 12.0 * k, 30.0);
  s /= max(uOrbitSize, 0.1);
  vec2 d = mat2(vec2(cos(tilt), -sin(tilt)), vec2(sin(tilt), cos(tilt))) * (s - c);
  float an = atan(d.y / r.y, d.x / r.x);
  if (an * side < 0.0) return 0.0;
  float behind = fract((a0 - an) / 6.28318);
  vec2 e = d / r;
  float wob = 1.0 + 0.10 * sin(an * 3.0 + uTime * 2.3 + k) * behind;
  float dist = abs(length(e) - wob) * length(d) / max(length(e), 1e-3) * mix(0.45, 1.0, abs(cos(an)));
  float life = pow(max(1.0 - behind, 0.0), 2.2) * smoothstep(0.0, 0.012, behind);
  float wid = 0.7 + 1.5 * (1.0 - behind);
  return life * (exp(-dist * dist / (wid * wid)) + 0.30 * exp(-dist / 5.0)) * (side > 0.0 ? 1.0 : 0.6);
}

void main() {
  vec2 baseUv = vec2(mix(vUv.x, 1.0 - vUv.x, uFlipX), vUv.y);
  float localToward = mix(uToward, -uToward, uFlipX);
  vec2 uv = baseUv;
  vec2 dx = dFdx(uv);
  vec2 dy = dFdy(uv);
  float picH = max(uPic.y, 1.0);
  float bodySpan = max((picH - 2.0 * uMargin) / picH, 0.01);
  float foot = (picH - uMargin) / picH;
  float up = clamp((foot - uv.y) / bodySpan, 0.0, 1.3);

  float woundSag = (1.0 - clamp(uHpShare, 0.0, 1.0)) * 0.018 + uDefeated * 0.055;
  uv.x -= localToward * (0.10 * uLean - 0.12 * uHurt) * up * up;
  uv.y = foot - (foot - uv.y) / max(1.0 - 0.035 * max(uLean, 0.0) - 0.03 * uHurt - woundSag, 0.75);
  uv.y += 0.0035 * uBreathAmp * sin(uTime * 1.9) * smoothstep(0.25, 0.75, up);
  uv.x -= localToward * 0.004 * uBreathAmp * sin(uTime * 0.95) * up * up;
  vec2 still = uv;

  vec4 m = uHasLoose > 0.5 ? sampleTopDown(uLoose, uv) : vec4(0.0, 0.0, 0.5, 0.5);
  m.r *= mix(0.25, 1.0, smoothstep(0.02, 0.16, up));

  vec2 cloth = (still * uPic - uMargin) * uPx;
  float rag = max(uFrostStrength, max(uBurnStrength, uPoisonStrength)) > 0.001
    ? (fbm(cloth * 0.022) - 0.5) * 0.55 + (vnoise(cloth * 0.11) - 0.5) * 0.06
    : 0.0;
  float neckFade = 1.0 - smoothstep(uNeck - 0.15, uNeck + 0.10, up);
  float iceAt = uFrostStrength * (uNeck + 0.10) - up + (rag + 0.03) * smoothstep(0.0, 0.25, uFrostStrength) * neckFade;
  float iced = smoothstep(0.0, 0.025, iceAt) * step(0.001, uFrostStrength);
  float fireAt = uBurnStrength * (uNeck + 0.06) - up + (rag + 0.03) * smoothstep(0.0, 0.25, uBurnStrength) * neckFade;
  float lit = smoothstep(0.0, 0.05, fireAt) * step(0.001, uBurnStrength);
  float poisAt = uPoisonStrength * (uNeck + 0.08) - up + (rag + 0.04) * smoothstep(0.0, 0.25, uPoisonStrength) * neckFade;
  float poisoned = smoothstep(0.0, 0.04, poisAt) * step(0.001, uPoisonStrength);

  m.r *= (1.0 - 0.88 * iced) * (1.0 - 0.70 * uBoundStrength);
  vec2 run = (m.ba - 0.5) * 2.0;
  vec2 across = vec2(-run.y, run.x);
  float along = m.g * 600.0;
  float gust = 0.75 + 0.5 * vnoise(vec2(uTime * 0.45, 3.0)) + 0.35 * uRush;
  float ph = along * 0.026 - uTime * (3.1 + 2.2 * uRush) + uv.y * 5.0;
  float wave = sin(ph) + 0.30 * sin(ph * 1.83 + uv.y * 11.0 + 1.3);
  float thin = smoothstep(0.35, 1.0, m.r);
  vec2 mv = across * wave * (17.0 * m.r + 6.0 * thin) * gust;
  mv += run * sin(uTime * 1.25 + uv.y * 4.0) * 7.0 * m.r;
  mv += vec2(localToward * 16.0 * uRush, 0.0) * m.r;
  uv += mv * uSway / max(uPic, vec2(1.0));

  vec2 p = uv * uPic - uMargin;
  vec4 c = sampleTopDownGrad(uTexture, uv, dx, dy);

  float sm = clamp(max(uLean, 0.0) * (1.0 - max(uLean, 0.0)) * 4.0, 0.0, 1.0) * 0.40 * uSmear;
  if (sm > 0.01 && c.a < 0.99) {
    for (int i = 1; i <= 5; i++) {
      vec4 g = sampleTopDownGrad(uTexture, uv + vec2(localToward * 0.012 * float(i), 0.0), dx, dy);
      float a = g.a * sm * 0.68 * (1.0 - float(i) / 6.0) * (1.0 - c.a);
      c.rgb = mix(c.rgb, g.rgb, a / max(a + c.a, 1e-4));
      c.a += a;
    }
  }

  c.rgb *= 1.0 + 0.16 * m.r * gust * cos(ph) * uSway;
  vec2 s = (still * uPic - uMargin - uBody) * uPx;
  float pw = max(uPower, 0.0) * (1.0 - 0.75 * uDefeated);

  float soft = sampleTopDownLod(uTexture, uv, 4.0).a;
  vec2 flowVel = vec2((1.0 - abs(uQiRise)) * 0.35, uQiRise * 1.15);
  float rimBase = pow(clamp(1.0 - soft, 0.0, 1.0), 1.2);
  if (c.a > 0.001 && rimBase > 0.001) {
    float flow = fbm(s * 0.026 + flowVel * uTime);
    c.rgb += qiRamp(0.55 + 0.4 * flow) * rimBase * smoothstep(0.30, 0.75, flow) * (0.18 + 0.88 * pw);
  }
  float veinMask = smoothstep(0.05, 0.5, m.r);
  if (c.a > 0.001 && veinMask > 0.001) {
    float vein = 1.0 - abs(fbm(s * 0.021 + vec2(3.0, uTime * 0.45 * uQiRise)) - 0.5) * 2.0;
    c.rgb += qiRamp(0.72) * smoothstep(0.93, 1.0, vein) * veinMask * (0.08 + 0.48 * pw);
  }

  if (uFrostStrength > 0.001) {
    vec2 cr = crystal(cloth * 0.050 + 0.25 * vec2(fbm(cloth * 0.05), fbm(cloth * 0.05 + 8.0)));
    float fern = 1.0 - abs(fbm(cloth * vec2(0.16, 0.09) + 2.0 * fbm(cloth * 0.04)) - 0.5) * 2.0;
    float lum = dot(c.rgb, vec3(0.30, 0.55, 0.15));
    float patchy = smoothstep(0.25, 0.75, fbm(cloth * 0.035 + 4.0) + 0.55 * exp(-iceAt * 5.0));
    vec3 ice = mix(vec3(0.10, 0.24, 0.44), vec3(0.86, 0.96, 1.0), clamp(lum * 1.25 + (cr.y - 0.5) * 0.16, 0.0, 1.0));
    c.rgb = mix(c.rgb, ice, iced * mix(0.48, 0.85, patchy));
    float feather = smoothstep(0.86, 1.0, fern) * (0.25 + 1.1 * exp(-iceAt * 9.0));
    c.rgb += vec3(0.55, 0.80, 1.0) * iced * (feather * 0.70 + (1.0 - smoothstep(0.0, 0.035, cr.x)) * 0.16);
    c.rgb += vec3(0.60, 0.88, 1.0) * exp(-abs(iceAt) * 80.0) * 0.42;
  }
  if (uBurnStrength > 0.001) {
    float em = 1.0 - abs(fbm(cloth * 0.052 + vec2(0.0, uTime * 0.10)) - 0.5) * 2.0;
    float fresh = exp(-fireAt * 7.0);
    float breath = 0.65 + 0.35 * sin(uTime * 3.1 + cloth.y * 0.05 + cloth.x * 0.03);
    float wave2 = smoothstep(0.45, 0.75, vnoise(cloth * 0.03 + vec2(0.0, uTime * 0.7)));
    c.rgb *= mix(vec3(1.0), vec3(0.50, 0.36, 0.32), lit * (0.45 + 0.45 * fresh));
    c.rgb += burnRamp(0.35 + 0.45 * em) * smoothstep(0.93, 1.0, em) * lit * breath * (0.25 + 0.9 * fresh + 0.5 * wave2);
    c.rgb += vec3(1.0, 0.36, 0.08) * lit * (0.10 + 0.16 * fresh) * breath;
    c.rgb += burnRamp(0.75) * exp(-abs(fireAt) * 75.0) * 0.55 * breath;
  }
  if (uPoisonStrength > 0.001) {
    float pv = 1.0 - abs(fbm(cloth * 0.044 + vec2(uTime * 0.12, -uTime * 0.28)) - 0.5) * 2.0;
    float web = smoothstep(0.84, 0.98, pv);
    float pulse = 0.72 + 0.28 * sin(uTime * 2.4 + cloth.y * 0.04);
    c.rgb = mix(c.rgb, c.rgb * vec3(0.72, 0.92, 0.78), poisoned * 0.42);
    c.rgb += uPoisonTint * poisoned * (web * 0.85 + 0.14) * pulse;
  }
  if (uBoundStrength > 0.001) {
    float bandZone = smoothstep(0.10, 0.20, up) * (1.0 - smoothstep(uNeck - 0.10, uNeck + 0.04, up));
    float b1 = sin((cloth.y * 0.16 + cloth.x * 0.06) + 0.4);
    float b2 = sin((cloth.y * 0.16 - cloth.x * 0.06) + 2.1);
    float straps = max(smoothstep(0.78, 0.94, b1), smoothstep(0.80, 0.95, b2)) * bandZone * uBoundStrength;
    float chainTick = 0.75 + 0.25 * step(0.5, fract(cloth.x * 0.08));
    c.rgb = mix(c.rgb, uBoundTint * chainTick, straps * 0.78);
    c.rgb += (uBoundTint * 1.8 + vec3(0.18, 0.14, 0.22)) * straps * 0.22;
  }

  float luma = dot(c.rgb, vec3(0.299, 0.587, 0.114));
  float woundDesat = (1.0 - smoothstep(0.0, 0.35, uHpShare)) * 0.18 + uDefeated * 0.55;
  c.rgb = mix(c.rgb, vec3(luma) * vec3(0.84, 0.86, 0.92), woundDesat);
  c.rgb *= 1.0 - uDefeated * 0.26;
  c.rgb += uGlowLight.rgb * uGlowLight.a * (0.12 + 0.45 * dot(c.rgb, vec3(0.33)));
  c.rgb = mix(c.rgb, vec3(1.0, 0.96, 0.90), clamp(uFlash, 0.0, 0.45));

  float rng = max(uMargin * uPx, 1.0);
  vec2 scr = 1.0 / max(uPic * uPx, vec2(1.0));
  float frame = smoothstep(0.0, 0.10, baseUv.x) * (1.0 - smoothstep(0.90, 1.0, baseUv.x)) * smoothstep(0.0, 0.10, baseUv.y) * (1.0 - smoothstep(0.93, 1.0, baseUv.y));
  vec3 au = vec3(0.0);
  float d0 = uHasOutside > 0.5 ? sampleTopDown(uOutside, still).r * rng : rng;
  if (uHasOutside > 0.5 && frame > 0.001 && c.a < 0.999 && d0 < rng) {
    float n = fbm(s * 0.016 + vec2(0.0, uTime * 0.65 * uQiRise));
    if (uQiRise >= 0.0) {
      float n2 = fbm(vec2(s.x * 0.048, s.y * 0.026) + vec2(n * 1.5, uTime * (1.6 + 0.6 * uQiRise)));
      float lick = 6.0 + (8.0 + 58.0 * pw) * n2;
      float d = sampleTopDownLod(uOutside, still + vec2((n - 0.5) * 34.0, lick) * scr, 0.0).r * rng;
      float f = 1.0 - d / (7.0 + 24.0 * pw) + (n2 - 0.5) * 1.5;
      f = smoothstep(0.10, 1.25, f) * mix(smoothstep(0.30, 0.72, n2), 1.0, smoothstep(0.2, 0.9, pw));
      au = qiRamp(f * (0.42 + 0.58 * pw)) * f * (0.28 + 0.64 * pw);
    } else {
      float n2 = fbm(s * 0.034 + vec2(n * 2.2 + uTime * 0.12, -uTime * 0.42));
      float d = sampleTopDownLod(uOutside, still + vec2((n - 0.5) * 44.0, -(4.0 + 22.0 * n2)) * scr, 0.0).r * rng;
      float wisp = 1.0 - abs(n2 - 0.5) * 2.0;
      float nearD = exp(-d / (13.0 + 26.0 * pw));
      float f = (0.75 * smoothstep(0.35, 1.0, wisp) + 0.45 * smoothstep(0.80, 1.0, wisp)) * nearD;
      au = qiRamp(0.30 + 0.45 * f) * f * (0.26 + 0.76 * pw);
    }
    au += qiRamp(0.35) * exp(-d0 / (15.0 + 18.0 * pw)) * (0.08 + 0.34 * pw);
  }
  for (int i = 0; i < 3; i++) {
    au += qiRamp(0.85) * comet(s, float(i), -1.0) * uOrbit * (0.40 + 0.55 * pw);
  }

  float done = 0.0;
  if (uFrostStrength > 0.001 && uHasOutside > 0.5) {
    vec2 cr = crystal(s * 0.10 + 5.0);
    float spike = (1.0 + 13.0 * cr.y * cr.y * cr.y) * smoothstep(-0.02, 0.10, iceAt);
    float k = 1.0 - smoothstep(-2.0, 1.0, d0 - spike);
    au = mix(au, mix(vec3(0.20, 0.42, 0.66), vec3(0.85, 0.96, 1.0), (1.0 - smoothstep(0.0, 0.35, cr.x)) * 0.7 + cr.y * 0.3), k * 0.75);
    done = k * 0.78;
  }
  if (uBurnStrength > 0.001 && uHasOutside > 0.5) {
    float n3 = fbm(vec2(s.x * 0.055, s.y * 0.028) + vec2(vnoise(s * 0.02 + uTime) * 1.2, uTime * 2.6) + 9.0);
    float d = sampleTopDown(uOutside, still + vec2((n3 - 0.5) * 24.0, 10.0 + 44.0 * n3) * scr).r * rng;
    float high = smoothstep(-0.20, 0.10, fireAt);
    float tongue = smoothstep(0.10, 1.15, 1.0 - d / 26.0 + (n3 - 0.5) * 1.7) * high * smoothstep(0.30, 0.62, n3);
    au += burnRamp(tongue * 0.95) * tongue * (0.45 + 0.70 * uBurnStrength);
  }
  if (uPoisonStrength > 0.001 && uHasOutside > 0.5) {
    float pHaze = smoothstep(0.35, 0.85, fbm(s * 0.030 + vec2(0.0, uTime * 0.8))) * exp(-d0 / 16.0);
    au += uPoisonTint * pHaze * uPoisonStrength * 0.65;
  }
  if (uBoundStrength > 0.001 && uHasOutside > 0.5) {
    float rimBind = exp(-abs(d0 - 6.0) / 3.5) * smoothstep(0.10, 0.25, up) * (1.0 - smoothstep(uNeck - 0.05, uNeck + 0.05, up));
    au += (uBoundTint * 1.6 + vec3(0.22, 0.16, 0.30)) * rimBind * uBoundStrength * 0.75;
  }
  au *= frame * (uHasOutside > 0.5 ? (1.0 - smoothstep(0.55, 1.0, d0 / rng)) : 1.0);

  vec3 soulGhost = vec3(0.0);
  float soulA = 0.0;
  if (uSoulSlip > 0.001) {
    float slipPx = (12.0 + 18.0 * uSoulSlip + 4.0 * sin(uTime * 2.8) * uSway) * localToward;
    vec2 slipUv = uv - vec2(slipPx / max(uPic.x, 1.0), 0.0);
    float ga = sampleTopDown(uTexture, slipUv).a * frame;
    soulA = ga * uSoulSlip * 0.45;
    soulGhost = uSoulTint * soulA;
  }

  vec3 fr = vec3(0.0);
  for (int i = 0; i < 3; i++) {
    float k = comet(s, float(i), 1.0);
    fr += qiRamp(0.55 + 0.45 * k) * k * uOrbit * (0.55 + 0.55 * pw);
  }
  vec2 ba = uFocus.zw - uFocus.xy;
  float bl = length(ba);
  if (bl > 1.0) {
    float h = clamp(dot(p - uFocus.xy, ba) / (bl * bl), 0.0, 1.0);
    float q = length(p - uFocus.xy - ba * h) * uPx;
    float pulse = 0.55 + 0.45 * sq(0.5 + 0.5 * sin(h * 7.0 - uTime * 5.0));
    fr += qiRamp(0.55 + 0.35 * pw) * (exp(-q * q / 7.0) * 0.38 + exp(-q / 7.0) * 0.42) * pulse * (0.18 + 0.88 * pw) * smoothstep(0.0, 0.08, h);
  } else if (length(uFocus.xy) > 1.0) {
    vec2 o = (p - uFocus.xy + vec2(-localToward * 26.0, 2.0)) * uPx;
    float q = length(o);
    float swirl = 0.6 + 0.4 * sin(atan(o.y, o.x) * 3.0 + q * 0.55 - uTime * 5.0);
    fr += qiRamp(0.9 - q * 0.02) * (exp(-q * q / 22.0) + exp(-q / 10.0) * 0.55 * swirl) * (0.28 + 1.35 * pw);
  }
  if (uBurnStrength > 0.001 && uHasOutside > 0.5) {
    float n4 = fbm(vec2(s.x * 0.060, s.y * 0.026 + uTime * 2.4) + vec2(vnoise(s * 0.03 - uTime) * 0.9, 0.0));
    float lick2 = smoothstep(0.44, 0.80, n4) * smoothstep(-0.10, 0.06, fireAt) * (0.35 + 0.65 * exp(-max(fireAt, 0.0) * 4.0)) * exp(-d0 * d0 / 90.0);
    fr += burnRamp(0.25 + lick2 * 0.75) * lick2 * (0.38 + 0.52 * uBurnStrength);
  }
  fr *= frame;

  float ka = max(max(max(au.r, max(au.g, au.b)) * 0.35, done), soulA);
  vec3 o = c.rgb * c.a + (au + soulGhost) * (1.0 - c.a) + fr * (1.0 - 0.45 * c.rgb * c.a);
  float alpha = clamp(c.a + (1.0 - c.a) * ka, 0.0, 1.0) * (1.0 - uDefeated * 0.12);
  fragColor = vec4(o * (1.0 - uDefeated * 0.12), alpha);
}
`;

/** Shader 2: `living_boss` single-painting beast & 2-phase tribulation storm->lord morph + Voronoi fractures. */
export const LIVING_BOSS_FRAG = /* glsl */ `
precision highp float;
in vec2 vUv;
out vec4 fragColor;

uniform sampler2D uTexture;
uniform sampler2D uStorm;
uniform float uHasStorm;
uniform float uTime;
uniform float uToward;
uniform float uLean;
uniform float uHurt;
uniform float uFlash;
uniform float uSway;
uniform float uPower;
uniform float uForm;
uniform float uGone;
uniform float uDamageShare;
uniform vec4 uGlowLight;
uniform vec2 uWound;
uniform vec3 uAccentColor;
uniform vec3 uWoundColor;
uniform vec3 uWoundHot;
${LIVING_NOISE_GLSL}
float splitVoronoi(vec2 p) {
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
  return sqrt(b) - sqrt(a);
}

void main() {
  vec2 uv = vUv;
  float up = clamp(0.75 - uv.y, 0.0, 0.75);
  uv -= vec2(uToward * (0.14 * uLean - 0.14 * uHurt) * up, 0.006 * uSway * sin(uTime * 1.1) * up);
  vec2 a = vec2(uv.x, uv.y * 1.5);

  float hard = 1.0 - smoothstep(0.55, 1.25, length((uv - vec2(0.48, 0.28)) / vec2(0.25, 0.26)));
  float loose = (1.0 - hard) * uSway;
  vec2 fl = (loose > 0.001 || (uHasStorm > 0.5 && uSway > 0.001))
    ? vec2(fbm(a * 4.0 + vec2(uTime * 0.32, -uTime * 0.20)), fbm(a * 4.0 + vec2(-uTime * 0.24, uTime * 0.28) + 7.0)) - 0.5
    : vec2(0.0);
  vec2 w = fl * 0.044 * loose * (1.0 + 1.1 * uPower);
  w += vec2(sin(uv.y * 14.0 - uTime * 1.8), cos(uv.x * 12.0 - uTime * 1.5)) * 0.0045 * loose;
  vec4 lord = sampleTopDown(uTexture, clamp(uv + w, vec2(0.001), vec2(0.999)));
  float l = dot(lord.rgb, vec3(0.25, 0.45, 0.30));

  float energyMask = smoothstep(0.30, 0.78, max(lord.b, max(lord.r, lord.g)) - min(lord.r, min(lord.g, lord.b))) * smoothstep(0.32, 0.55, uv.y);
  float shimmer = (uSway > 0.001 && (energyMask > 0.001 || uHasStorm > 0.5))
    ? smoothstep(0.42, 0.76, fbm(a * 5.2 + vec2(uTime * 1.4, -uTime * 1.9))) * (0.6 + 0.4 * fbm(a * 8.5 - uTime * 2.2))
    : 0.0;
  lord.rgb *= 1.0 + energyMask * (shimmer * (0.55 + 1.20 * uPower) - 0.18) * uSway;
  lord.rgb *= 0.92 + 0.20 * uPower;

  float mistMask = smoothstep(0.34, 0.66, uv.y);
  float mist = mistMask > 0.001 ? smoothstep(0.46, 0.86, fbm(a * 3.0 + vec2(uTime * 0.12 * uSway, uTime * 0.05 * uSway))) * mistMask : 0.0;
  lord.rgb = mix(lord.rgb, mix(vec3(0.26, 0.36, 0.54), uAccentColor, 0.35), mist * 0.26);

  float dmg = clamp(uDamageShare, 0.0, 1.0);
  if (dmg > 0.001) {
    float far = length((uv - uWound) * vec2(1.0, 1.5));
    float reach = 1.0 - smoothstep(dmg * 0.76 - 0.22, dmg * 0.76, far);
    float onBody = smoothstep(0.08, 0.28, l);
    if (reach * onBody > 0.001) {
      vec2 ca = a + (vec2(fbm(a * 9.0), fbm(a * 9.0 + 4.0)) - 0.5) * 0.09;
      float big = splitVoronoi(ca * 6.0 + 2.0);
      float fine = splitVoronoi(ca * 15.0 + 9.0);
      float openW = 0.018 + 0.052 * dmg * exp(-far * 2.5);
      float crack = (1.0 - smoothstep(openW * 0.25, openW, big)) + 0.55 * (1.0 - smoothstep(0.005, 0.040, fine)) * (1.0 - smoothstep(dmg * 0.50 - 0.22, dmg * 0.50, far));
      crack = clamp(crack, 0.0, 1.0) * reach * onBody;
      float heatIn = exp(-big * 11.0) * reach * onBody;
      float pulse = 0.78 + 0.22 * sin(uTime * 3.8 * uSway + far * 16.0);
      lord.rgb = mix(lord.rgb, lord.rgb * vec3(0.64, 0.54, 0.62), reach * onBody * 0.55);
      lord.rgb += uWoundColor * heatIn * 0.48 * pulse;
      lord.rgb = mix(lord.rgb, mix(uWoundColor, uWoundHot, crack * exp(-far * 2.0)), crack * pulse);
    }
  }

  float n = (uHasStorm > 0.5 || uGone > 0.001) ? fbm(a * 5.0 + vec2(0.0, uTime * 0.45 * uSway)) : 0.0;
  vec2 cEye = (vUv - vec2(0.50, 0.27)) * vec2(1.0, 1.5);
  float r = length(cEye);

  vec3 col = lord.rgb;
  float made = 1.0;
  vec3 st = lord.rgb;
  if (uHasStorm > 0.5) {
    float an = uTime * 0.26 * uSway + 0.20 / (r + 0.16) * (0.35 + 0.25 * sin(uTime * 0.4 * uSway)) + (uForm * (1.0 - uForm) * 4.0) * 1.4 * exp(-r * 3.0);
    vec2 sc = mat2(vec2(cos(an), -sin(an)), vec2(sin(an), cos(an))) * cEye / vec2(1.0, 1.5);
    float swirl = 1.0 - smoothstep(0.26, 0.52, r);
    vec2 stormUv = clamp(vec2(0.52, 0.25) + sc, vec2(0.001), vec2(0.999));
    st = mix(sampleTopDown(uStorm, clamp(vUv + fl * 0.04 * uSway, vec2(0.001), vec2(0.999))).rgb, sampleTopDown(uStorm, stormUv).rgb, swirl);
    st *= 0.82 + 0.30 * shimmer * smoothstep(0.35, 0.85, st.b) * uSway + 0.42 * uPower;
    float frontAt = uForm * 1.55 - length((vUv - vec2(0.47, 0.34)) * vec2(1.0, 1.2)) - (n - 0.5) * 0.42;
    made = smoothstep(0.0, 0.12, frontAt) * step(0.001, uForm);
    col = mix(st, lord.rgb, made);
    col += uAccentColor * exp(-abs(frontAt - 0.03) * 24.0) * smoothstep(0.0, 0.08, uForm) * (1.0 - smoothstep(0.92, 1.0, uForm)) * 1.05;
  }

  vec2 q = (vUv - vec2(0.50, 0.36)) / vec2(0.50, 0.40);
  float bodyDist = length(q) + 0.40 * (0.38 - l) * made + (fbm(a * 6.0 - uTime * 0.1 * uSway) - 0.5) * 0.28;
  float al = 1.0 - smoothstep(0.58, 1.04, bodyDist);
  if (uHasStorm > 0.5) {
    float lowSt = (1.0 - smoothstep(0.40, 0.70, dot(st, vec3(0.33)) + 0.35)) * (1.0 - made);
    al *= 1.0 - 0.45 * lowSt * smoothstep(0.25, 0.6, r);
  }
  al *= mix(lord.a, 1.0, uHasStorm * (1.0 - made));
  al *= smoothstep(0.0, 0.07, vUv.x) * (1.0 - smoothstep(0.93, 1.0, vUv.x)) * smoothstep(0.0, 0.06, vUv.y) * (1.0 - smoothstep(0.92, 1.0, vUv.y));
  al *= 1.0 - smoothstep(0.0, 1.0, uGone * 1.5 - 0.5 * n + 0.6 * (r - 0.3) * uGone);

  col += uGlowLight.rgb * uGlowLight.a * (0.05 + 0.5 * l);
  col = mix(col, vec3(0.92, 0.97, 1.0), clamp(uFlash, 0.0, 0.45) * (0.35 + 0.65 * l));
  fragColor = vec4(col * al, al);
}
`;

/** Shader 3 (Vertex): `living_motes` instanced elemental embers/petals/snowflakes/wisps. */
export const LIVING_MOTES_VERT = /* glsl */ `
in vec4 aSeed;
uniform float uTime;
uniform float uPower;
uniform int uMoteMode;
uniform float uTop;
uniform vec2 uArea;
uniform float uWorldPerPx;

flat out vec4 vSeed;
flat out float vKind;
out float vAge;
out float vClearMask;
out vec2 vQ;

float h1(float n) {
  return fract(sin(n * 127.1) * 43758.5453);
}

void main() {
  vSeed = aSeed;
  vQ = vec2(position.x * 2.0, -position.y * 2.0);
  float id = float(gl_InstanceID);
  float life = uMoteMode == 0 ? mix(1.2, 2.6, aSeed.z) : (uMoteMode == 1 ? mix(2.8, 5.2, aSeed.z) : mix(2.0, 4.0, aSeed.z));
  float x = uTime / life + aSeed.w;
  float cyc = floor(x);
  vAge = fract(x);
  float lt = vAge * life;
  float rx = h1(id * 3.7 + cyc * 1.31);
  float ry = h1(id * 5.1 + cyc * 2.17);
  vKind = aSeed.x < (uMoteMode == 0 ? 0.14 : (uMoteMode == 1 ? 0.42 : 0.25)) ? 1.0 : 0.0;

  vec2 pos;
  float sz;
  vec2 dir = vec2(1.0, 0.0);
  float stretch = 1.0;
  if (uMoteMode == 0) {
    float v = mix(42.0, 118.0, aSeed.y) * (vKind > 0.5 ? 0.55 : 1.0) * (0.85 + 0.30 * uPower);
    pos = vec2((rx - 0.5) * uArea.x, -ry * uArea.y * 0.62 - v * lt);
    float w = lt * 2.5 + aSeed.x * 60.0;
    pos.x += sin(w) * 13.0 * (0.4 + vAge) - 10.0 * lt;
    sz = vKind > 0.5 ? mix(3.2, 5.2, aSeed.y) : mix(0.8, 1.9, aSeed.y * aSeed.y);
    dir = normalize(vec2(cos(w) * 30.0 * (0.4 + vAge) - 10.0, -v));
    stretch = vKind > 0.5 ? 1.0 : 1.9;
    if (vKind > 0.5) {
      float an = aSeed.y * 40.0 + lt * 2.1;
      dir = vec2(cos(an), sin(an));
    }
  } else if (uMoteMode == 1) {
    float v = mix(12.0, 32.0, aSeed.y);
    pos = vec2((rx - 0.5) * uArea.x * 1.15, -uArea.y * mix(0.25, 1.10, ry) + v * lt);
    pos.x += sin(lt * 1.3 + aSeed.x * 50.0) * 12.0;
    sz = vKind > 0.5 ? mix(3.0, 6.2, aSeed.y * aSeed.y) : mix(0.8, 1.6, aSeed.y);
    float an = aSeed.y * 30.0 + lt * (aSeed.x - 0.2) * 1.5;
    dir = vec2(cos(an), sin(an));
  } else {
    float orbitAng = aSeed.x * 6.28318 + lt * mix(0.7, 1.6, aSeed.y);
    float rad = mix(0.18, 0.52, rx) * uArea.x;
    pos = vec2(cos(orbitAng) * rad, -mix(0.10, 0.92, ry) * uArea.y - lt * 18.0 + sin(orbitAng * 2.0) * 12.0);
    sz = vKind > 0.5 ? mix(2.2, 4.2, aSeed.y) : mix(0.9, 1.8, aSeed.y);
    dir = vec2(-sin(orbitAng), cos(orbitAng));
    stretch = vKind > 0.5 ? 1.4 : 1.2;
  }

  vClearMask = 1.0 - smoothstep(uTop - 0.06, uTop + 0.06, -pos.y / max(uArea.y, 1.0));
  float halo = 4.0;
  vec2 nrm = vec2(-dir.y, dir.x);
  float squash = (uMoteMode == 0 && vKind > 0.5) ? abs(cos(lt * 3.1 + aSeed.x * 9.0)) * 0.75 + 0.25 : 1.0;
  vec2 p2d = pos + dir * vQ.x * sz * halo * stretch + nrm * vQ.y * sz * halo * squash;
  vec3 worldOff = vec3(p2d.x * uWorldPerPx, -p2d.y * uWorldPerPx, 0.0);
  gl_Position = projectionMatrix * modelViewMatrix * vec4(worldOff, 1.0);
}
`;

/** Shader 3 (Fragment): `living_motes` premultiplied glowing embers, petals, snowflakes, wisps. */
export const LIVING_MOTES_FRAG = /* glsl */ `
precision highp float;
uniform float uTime;
uniform float uPower;
uniform int uMoteMode;
uniform vec3 uColorPrimary;
uniform vec3 uColorBright;
uniform vec3 uColorAccent;
uniform float uOpacity;

flat in vec4 vSeed;
flat in float vKind;
in float vAge;
in float vClearMask;
in vec2 vQ;
out vec4 fragColor;

void main() {
  vec2 p = vQ * 4.0;
  float d = length(p);
  float fade = smoothstep(0.0, 0.12, vAge) * (1.0 - smoothstep(0.62, 1.0, vAge)) * vClearMask * uOpacity;
  float tw = 0.75 + 0.25 * sin(uTime * (6.0 + 8.0 * vSeed.y) + vSeed.x * 80.0);

  if (uMoteMode == 0 && vKind > 0.5) {
    float a = (1.0 - smoothstep(0.88, 1.06, length(vec2(p.x * (1.0 + 0.16 * p.x), p.y * 1.75)))) * fade;
    vec3 c = mix(uColorAccent, uColorBright, smoothstep(-0.9, 0.9, p.x + p.y));
    fragColor = vec4(c * a, a);
  } else if (uMoteMode == 1 && vKind > 0.5) {
    float an = atan(p.y, p.x);
    float sec = abs(mod(an + 0.5236, 1.0472) - 0.5236);
    vec2 w = vec2(cos(sec), sin(sec)) * d;
    float arm = (1.0 - smoothstep(0.04, 0.17, w.y)) * step(w.x, 1.0);
    float twig = (1.0 - smoothstep(0.04, 0.15, abs(w.y - (w.x - 0.50) * 0.9))) * step(0.48, w.x) * step(w.x, 0.82);
    float k = (max(arm, twig) + 0.16 * exp(-d * 1.1)) * fade * tw * (0.6 + 0.5 * uPower);
    fragColor = vec4(mix(uColorPrimary, uColorBright, 0.65) * k, k * 0.35);
  } else {
    float k = (exp(-d * d * 1.4) * 1.3 + 0.20 * exp(-d * 1.0)) * (1.0 - smoothstep(2.8, 4.0, d)) * fade * tw * (0.65 + 0.70 * uPower);
    vec3 c = mix(uColorPrimary, uColorBright, exp(-d * d));
    fragColor = vec4(c * k, 0.0);
  }
}
`;
