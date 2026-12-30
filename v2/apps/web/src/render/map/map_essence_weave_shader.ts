/**
 * WebGL GLSL port of `src/ui/map/map_essence_weave.gdshader` plus auxiliary living-layer
 * shaders (`mist`, `sparkle`, `elemental atlas`, `cranes`) for `MapAliveLayer`.
 */

/**
 * Travelling qi ribbon. `position.x` runs 0..1 from tail to head and `position.y` is the side (-1/+1).
 * Each instance owns a stationary Bezier path; every frame shows only its `[tail..head]` slice, which
 * enters at the path start, flows along it, and leaves at the end (v1 `draw_essence_weaves_on`).
 */
export const ESSENCE_WEAVE_VERT = /* glsl */ `
  attribute vec4 aPath01;
  attribute vec4 aPath23;
  attribute vec4 aLife;
  attribute vec4 aWave;
  attribute vec4 aShape;
  attribute vec4 aPinch;
  attribute vec4 aHue;
  attribute vec3 aTint;

  uniform float uWaveTime;
  uniform float uReducedMotion;
  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform vec2 uGridSize;

  varying vec2 vUv;
  varying vec2 vTileUv;
  varying vec4 vMod;

  const float TAU = 6.283185307;

  vec2 pathAt(float s) {
    float o = 1.0 - s;
    vec2 p0 = aPath01.xy;
    vec2 p1 = aPath01.zw;
    vec2 p2 = aPath23.xy;
    vec2 p3 = aPath23.zw;
    vec2 base = p0 * (o * o * o) + p1 * (3.0 * o * o * s) + p2 * (3.0 * o * s * s) + p3 * (s * s * s);
    vec2 d = (p1 - p0) * (3.0 * o * o) + (p2 - p1) * (6.0 * o * s) + (p3 - p2) * (3.0 * s * s);
    vec2 dir = d / max(length(d), 1e-4);
    float wave = (0.68 * sin(s * TAU * aWave.y + aWave.z) + 0.32 * sin(s * TAU * aWave.y * 1.85 + aWave.z * 2.1))
               * sin(s * 3.14159265);
    return base + vec2(-dir.y, dir.x) * (aWave.x * wave);
  }

  void main() {
    float aPhase = aLife.x;
    float span = aLife.z;
    float life = uReducedMotion > 0.5
      ? fract(mix(0.16, 0.86, aPhase) + aLife.w)
      : fract(uWaveTime / aLife.y + aPhase + aLife.w);
    float progress = life * (1.0 + span);
    float head = clamp(progress, 0.0, 1.0);
    float tail = clamp(progress - span, 0.0, 1.0);
    float shown = step(0.02, head - tail);

    float f = position.x;
    float s = mix(tail, head, f);
    vec2 centre = pathAt(s);
    vec2 along = pathAt(min(s + 0.03, 1.0)) - pathAt(max(s - 0.03, 0.0));
    along /= max(length(along), 1e-4);

    float cls = aShape.w;
    float billow = 0.66 * sin(s * TAU * aPinch.x + aPinch.y) + 0.34 * cos(s * TAU * aPinch.x * 1.71 + aPinch.y * 1.9);
    float pinch = cls < 0.5 ? clamp(1.0 + 0.48 * billow, 0.52, 1.48)
                : cls < 1.5 ? clamp(0.94 + 0.34 * billow, 0.60, 1.28)
                : clamp(0.94 + 0.24 * billow, 0.70, 1.18);
    float taper = 0.5 * mix(0.42, 1.0, smoothstep(0.0, 0.60, f)) * mix(1.0, 0.32, smoothstep(0.62, 1.0, f));
    float widthTiles = clamp(aShape.x * uPxPerTile, aShape.y, aShape.z) / max(uPxPerTile, 0.25);
    vec2 tile = centre + vec2(-along.y, along.x) * (position.y * widthTiles * taper * pinch);

    float pathFade = smoothstep(0.0, 0.15, s) * (1.0 - smoothstep(0.85, 1.0, s)) * (0.80 + 0.28 * smoothstep(0.0, 0.82, s));
    float sliceFade = pow(max(smoothstep(0.0, 0.44, f), 1e-6), 1.10) * (1.0 - smoothstep(0.82, 1.0, f));
    float tone = smoothstep(0.08, 0.92, s * 0.65 + f * 0.35);
    // The texture is pinned to the path (never to the slice), so the mist slides along the curve.
    float drift = uReducedMotion > 0.5 ? 0.0 : uWaveTime * aPinch.w;
    vUv = vec2(aPinch.z - drift + s * aWave.w * aTint.z, cls * 2.0 + (position.y * 0.5 + 0.5));
    vTileUv = tile / uGridSize;
    vMod = vec4(aTint.x, mix(aHue.x, aHue.y, tone), mix(aHue.z, aHue.w, tone), clamp(aTint.y * pathFade * sliceFade, 0.0, 0.98) * shown);

    vec2 world = vec2(tile.x - uGridSize.x * 0.5, uGridSize.y * 0.5 - tile.y) * uWorldScale;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(world, 0.0, 1.0);
  }
`;

export const ESSENCE_WEAVE_FRAG = /* glsl */ `
  uniform sampler2D uFilamentTex;
  uniform sampler2D uElementLut;
  uniform sampler2D uFarTex;
  uniform float uHasFarTex;
  uniform float uWaveTime;
  uniform float uFlowSpeed;
  uniform float uWarpAmp;
  uniform float uGlobalOpacity;

  varying vec2 vUv;
  varying vec2 vTileUv;
  varying vec4 vMod;

  const vec3 LUMA = vec3(0.3, 0.5, 0.2);

  vec3 linToSrgb(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x * 12.92, 1.055 * pow(max(x, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), x));
  }

  void main() {
    if (vMod.w <= 0.005 || uGlobalOpacity <= 0.005) discard;

    float cls = floor(vUv.y * 0.5 + 0.001);
    float wHeavy = 1.0 - step(0.5, cls);
    float wFine = step(1.5, cls);
    float wMed = 1.0 - wHeavy - wFine;
    float vLocal = clamp(vUv.y - cls * 2.0, 0.0, 1.0);
    float vDist = abs(vLocal - 0.5) * 2.0;

    float vTex = wHeavy * (0.03 + vLocal * 0.94)
               + wMed * (0.10 + vLocal * 0.80)
               + wFine * (0.30 + vLocal * 0.40);

    float w1 = texture2D(uFilamentTex, vec2(vUv.x * 0.38 - uWaveTime * uFlowSpeed * 0.58, vTex * 0.78 + uWaveTime * 0.028)).b;
    float w2 = texture2D(uFilamentTex, vec2(vUv.x * 0.82 - uWaveTime * uFlowSpeed * 1.12 + 0.37, vTex * 0.94 - uWaveTime * 0.024 + 0.29)).b;
    float warpClass = wHeavy * 1.28 + wMed * 1.00 + wFine * 0.68;
    float warpV = ((w1 * 0.62 + w2 * 0.38) - 0.5) * 2.0 * uWarpAmp * warpClass;
    float warpU = (w2 - 0.5) * 0.17 * warpClass;

    float smokeA = texture2D(uFilamentTex, vec2(vUv.x * 0.48 + warpU * 1.25 - uWaveTime * uFlowSpeed * 0.68, vTex + warpV * 1.32 + 0.31)).r;
    float smokeB = texture2D(uFilamentTex, vec2(vUv.x * 0.96 - warpU * 0.90 - uWaveTime * uFlowSpeed * 1.18 + 0.53, 1.0 - vTex - warpV * 1.12 + 0.17)).r;
    float rawSmoke = clamp((smokeA * 0.62 + smokeB * 0.38) * (0.86 + 0.56 * max(smokeA, smokeB)), 0.0, 1.0);

    float vA = vTex + warpV;
    float vB = vTex - warpV * 1.25 + (wHeavy * 0.29 + wMed * 0.22 + wFine * 0.11);
    float strandA = texture2D(uFilamentTex, vec2(vUv.x * 0.76 + warpU - uWaveTime * uFlowSpeed * 0.96, vA)).g;
    float strandB = texture2D(uFilamentTex, vec2(vUv.x * 1.34 - warpU * 0.85 - uWaveTime * uFlowSpeed * 1.56 + 0.47, vB)).g;

    float gateA = smoothstep(0.05, 0.62, w1 * 0.72 + w2 * 0.28);
    float gateB = smoothstep(0.06, 0.64, (1.0 - w1) * 0.58 + w2 * 0.42);
    float sa = strandA * mix(0.60, 1.0, gateA);
    float sb = strandB * mix(0.54, 1.0, gateB);
    float rawStrands = max(sa, sb * 0.94) + (sa * sb) * 0.74;

    float env = clamp(vMod.w, 0.0, 1.0);
    float smokeEdge = 1.0 - smoothstep(mix(0.18, 0.08, wHeavy), 1.0, vDist);
    float strandEdge = 1.0 - smoothstep(0.14, 1.0, vDist);

    float envSafe = max(env, 1e-6);
    float smokeFloor = mix(0.24, 0.03, pow(envSafe, 0.50));
    float smokeVeil = pow(max(clamp((rawSmoke * smokeEdge - smokeFloor) / max(1.0 - smokeFloor, 0.08), 0.0, 1.0), 1e-6), 0.94);

    float haloFloor = mix(0.24, 0.04, pow(envSafe, 0.52));
    float strandHalo = pow(max(clamp((rawStrands * strandEdge - haloFloor) / max(1.0 - haloFloor, 0.10), 0.0, 1.0), 1e-6), 1.02);
    float erodeBase = mix(0.42, 0.12, pow(envSafe, 0.54));
    float strandCore = smoothstep(erodeBase, min(erodeBase + 0.34, 0.95), rawStrands * strandEdge);

    float smokeW = wHeavy * 1.00 + wMed * 0.62 + wFine * 0.20;
    float haloW = wHeavy * 0.52 + wMed * 0.60 + wFine * 0.64;
    float coreW = wHeavy * 0.88 + wMed * 0.96 + wFine * 1.00;

    float softAura = clamp(smokeVeil * smokeW + strandHalo * haloW * (1.0 - smokeVeil * 0.42), 0.0, 1.0);
    float threadBright = strandCore * coreW;
    float silkMask = clamp(max(softAura * 0.88, threadBright) + softAura * threadBright * 0.32, 0.0, 1.0);
    float opacityEnv = (0.76 + 0.24 * env) * (wHeavy * 0.94 + wMed * 0.96 + wFine);
    float alphaShape = mix(softAura * 0.78, 0.95, clamp(threadBright * 1.15, 0.0, 1.0));
    float outA = clamp(max(silkMask * opacityEnv * 0.88, alphaShape * opacityEnv), 0.0, 0.94) * uGlobalOpacity;
    if (outA <= 0.008) discard;

    vec2 farUv = vec2(clamp(vTileUv.x, 0.0, 1.0), 1.0 - clamp(vTileUv.y, 0.0, 1.0));
    vec3 bg = uHasFarTex > 0.5 ? linToSrgb(texture2D(uFarTex, farUv).rgb) : vec3(0.72, 0.68, 0.56);
    float bgLuma = dot(bg, vec3(0.299, 0.587, 0.114));
    float inkPreserve = uHasFarTex > 0.5 ? smoothstep(0.08, 0.22, bgLuma) : 1.0;
    outA *= inkPreserve;
    if (outA <= 0.008) discard;

    float elIdx = clamp(floor(vMod.x * 10.0), 0.0, 9.0);
    float rowPrim = (elIdx * 2.0 + 0.5) / 20.0;
    float rowHarm = (elIdx * 2.0 + 1.5) / 20.0;
    float brilliance = clamp(vMod.z, 0.0, 1.0);
    float crossHot = clamp(sa * sb * 1.85, 0.0, 1.0);
    float bodyA = clamp(sa * strandEdge * 0.62 + strandCore * 0.38, 0.0, 1.0);
    float bodyB = clamp(sb * strandEdge * 0.62 + strandCore * 0.38, 0.0, 1.0);
    float corePeak = smoothstep(0.42, 0.90, rawStrands * strandEdge) * (0.34 + 0.66 * crossHot);
    float veilLum = smokeVeil * 0.16 * (0.4 + 0.6 * brilliance) + corePeak * mix(0.26, 0.44, brilliance);
    float lumA = clamp(0.04 + veilLum + bodyA * mix(0.36, 0.58, brilliance) + wFine * threadBright * 0.18, 0.02, 0.99);
    float lumB = clamp(0.06 + veilLum + bodyB * mix(0.38, 0.60, brilliance) + wFine * threadBright * 0.20, 0.04, 0.99);

    // The LUT holds display (sRGB) values and v1 mixes them as such: no colour-space conversion here.
    float harmMix = clamp(vMod.y * 0.68 + (sb - sa) * 0.56 + w1 * 0.24 - 0.12, 0.0, 1.0);
    vec3 baseCol = mix(texture2D(uElementLut, vec2(lumA, rowPrim)).rgb, texture2D(uElementLut, vec2(lumB, rowHarm)).rgb, harmMix);
    vec3 vivid = clamp(mix(vec3(dot(baseCol, LUMA)), baseCol, 1.24), 0.0, 1.0);
    vec3 coreCol = mix(texture2D(uElementLut, vec2(0.96, rowPrim)).rgb, texture2D(uElementLut, vec2(0.96, rowHarm)).rgb, harmMix);

    // Screen against the loaded overview map (matching v1 map_essence_weave.gdshader) so dark ink ridges stay crisp.
    float brightBg = smoothstep(0.32, 0.78, bgLuma);
    float screenWeight = mix(0.58, 0.18, brightBg);
    vec3 screened = vec3(1.0) - (vec3(1.0) - bg) * (vec3(1.0) - vivid * 0.92);
    vec3 body = mix(vivid, screened, screenWeight);
    float coreFlare = clamp(threadBright * (0.42 + 0.58 * corePeak) * (0.74 + 0.26 * brilliance) + wFine * threadBright * 0.24, 0.0, 1.0);
    float auraGlow = clamp(softAura * (0.16 + 0.14 * (1.0 - brightBg)), 0.0, 0.30);
    vec3 glow = clamp(body + vivid * auraGlow + coreCol * coreFlare * 0.48, 0.0, 1.0);
    gl_FragColor = vec4(glow, outA);
  }
`;

export const MIST_VERT = /* glsl */ `
  attribute vec4 aDrift; // x=baseX, y=baseY, z=speed, w=phase
  attribute vec2 aSize;  // x=scaleX, y=scaleY
  uniform float uTime;
  uniform float uReducedMotion;
  uniform vec2 uGridSize;
  uniform float uWorldScale;
  varying vec2 vUv;
  void main() {
    vUv = uv;
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    float tx = mod(aDrift.x + t * aDrift.z, uGridSize.x + 120.0) - 60.0;
    float ty = aDrift.y + sin(t * 0.18 + aDrift.w * 6.2831853) * 6.0;
    vec2 center = vec2(tx - uGridSize.x * 0.5, uGridSize.y * 0.5 - ty) * uWorldScale;
    vec2 local = position.xy * aSize * uWorldScale;
    gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(center + local, 0.0, 1.0);
  }
`;

export const MIST_FRAG = /* glsl */ `
  uniform sampler2D uTex;
  uniform float uOpacity;
  uniform vec3 uTint;
  varying vec2 vUv;

  vec3 srgbToLin(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x / 12.92, pow((x + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), x));
  }

  vec3 linToSrgb(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x * 12.92, 1.055 * pow(max(x, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), x));
  }

  void main() {
    vec4 tex = texture2D(uTex, vUv);
    vec3 texSrgb = linToSrgb(tex.rgb);
    float lum = max(max(texSrgb.r, texSrgb.g), texSrgb.b);
    float a = smoothstep(0.08, 0.72, lum) * uOpacity;
    if (a <= 0.004) discard;
    gl_FragColor = vec4(srgbToLin(uTint) * (0.85 + 0.25 * tex.rgb), a);
    #include <colorspace_fragment>
  }
`;

/** GPU-instanced sparkle quad: computes drift, rise, fade, pulse, and rotation in vertex shader (zero CPU uploads). */
export const SPARKLE_VERT = /* glsl */ `
  attribute vec4 aDrift; // x=baseX, y=baseY, z=speed, w=phase
  attribute vec2 aSize;  // x=scaleX, y=scaleY
  uniform float uTime;
  uniform float uReducedMotion;
  uniform vec2 uGridSize;
  uniform float uWorldScale;
  varying vec2 vUv;
  varying float vFade;
  void main() {
    vUv = uv;
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    float u = fract((t * aDrift.z) / 4.0 + aDrift.w);
    float rise = (u - 0.5) * 4.0;
    vFade = smoothstep(0.0, 0.2, u) * smoothstep(0.0, 0.2, 1.0 - u);
    float pulse = 0.65 + 0.35 * sin(t * 1.9 + aDrift.w * 12.0);
    float ang = t * 0.12 + aDrift.w * 6.2831853;
    float ca = cos(ang);
    float sa = sin(ang);
    vec2 scaled = position.xy * aSize * pulse;
    vec2 rot = vec2(scaled.x * ca - scaled.y * sa, scaled.x * sa + scaled.y * ca);
    float tx = aDrift.x + sin(t * 0.5 + aDrift.w * 6.2831853) * 1.8;
    float ty = aDrift.y - rise;
    vec2 center = vec2(tx - uGridSize.x * 0.5, uGridSize.y * 0.5 - ty) * uWorldScale;
    gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(center + rot, 0.0, 1.0);
  }
`;

export const SPARKLE_FRAG = /* glsl */ `
  uniform sampler2D uTex;
  uniform float uOpacity;
  uniform vec3 uTint;
  varying vec2 vUv;
  varying float vFade;

  vec3 srgbToLin(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x / 12.92, pow((x + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), x));
  }

  vec3 linToSrgb(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x * 12.92, 1.055 * pow(max(x, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), x));
  }

  void main() {
    vec4 tex = texture2D(uTex, vUv);
    vec3 texSrgb = linToSrgb(tex.rgb);
    float a = smoothstep(0.08, 0.72, max(max(texSrgb.r, texSrgb.g), texSrgb.b)) * uOpacity * vFade;
    if (a <= 0.004) discard;
    gl_FragColor = vec4(srgbToLin(uTint) * (0.85 + 0.25 * tex.rgb), a);
    #include <colorspace_fragment>
  }
`;

export const ELEM_ATLAS_VERT = /* glsl */ `
  attribute float aSlot;
  attribute float aAlpha;
  attribute float aPhase;
  uniform float uTime;
  uniform float uReducedMotion;
  varying vec2 vAtlasUv;
  varying float vAlpha;
  void main() {
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    vAlpha = aAlpha * (0.72 + 0.28 * sin(t * 1.1 + aPhase * 6.2831853));
    float col = mod(aSlot, 4.0);
    float row = floor(aSlot / 4.0);
    vec2 cMin = vec2(col * 0.25 + 0.008, 1.0 - (row + 1.0) / 3.0 + 0.008);
    vec2 cMax = vec2((col + 1.0) * 0.25 - 0.008, 1.0 - row / 3.0 - 0.008);
    vAtlasUv = mix(cMin, cMax, uv);
    float rot = sin(t * 0.16 + aPhase * 5.0) * 0.18;
    float c = cos(rot);
    float s = sin(rot);
    vec3 p = position;
    gl_Position = projectionMatrix * viewMatrix * modelMatrix * instanceMatrix * vec4(p.x * c - p.y * s, p.x * s + p.y * c, 0.0, 1.0);
  }
`;

export const ELEM_ATLAS_FRAG = /* glsl */ `
  uniform sampler2D uAtlasTex;
  uniform float uHasTex;
  uniform float uIntensity;
  varying vec2 vAtlasUv;
  varying float vAlpha;

  vec3 linToSrgb(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x * 12.92, 1.055 * pow(max(x, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), x));
  }

  void main() {
    if (uHasTex < 0.5 || vAlpha <= 0.005 || uIntensity <= 0.005) discard;
    vec4 tex = texture2D(uAtlasTex, vAtlasUv);
    // Apply sRGB luma key matching ESSENCE_WEAVE_FRAG so soft linear filaments are not clipped.
    float lum = dot(linToSrgb(tex.rgb), vec3(0.3, 0.5, 0.2));
    float a = smoothstep(0.06, 0.65, lum) * vAlpha * uIntensity;
    if (a <= 0.005) discard;
    gl_FragColor = vec4(tex.rgb * 1.15, clamp(a, 0.0, 0.72));
    #include <colorspace_fragment>
  }
`;

export const CRANE_VERT = /* glsl */ `
  attribute float aPhase;
  attribute vec4 aDrift; // x=baseX, y=baseY, z=speed, w=phase
  attribute vec2 aSize;  // x=scaleX, y=scaleY
  uniform float uTime;
  uniform float uReducedMotion;
  uniform vec2 uGridSize;
  uniform float uWorldScale;
  uniform float uBirdScale;
  varying vec2 vUv;
  varying float vFlap;
  void main() {
    vUv = uv;
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    vFlap = sin(t * 4.2 + aPhase * 12.0);
    float sway = t * 0.35 + aDrift.w * 6.2831853;
    float ang = -0.08 * cos(sway);
    float ca = cos(ang);
    float sa = sin(ang);
    vec2 scaled = position.xy * aSize * uBirdScale;
    vec2 rot = vec2(scaled.x * ca - scaled.y * sa, scaled.x * sa + scaled.y * ca);
    float tx = mod(aDrift.x + t * aDrift.z, uGridSize.x + 60.0) - 30.0;
    float ty = aDrift.y + sin(sway) * 4.5;
    vec2 center = vec2(tx - uGridSize.x * 0.5, uGridSize.y * 0.5 - ty) * uWorldScale;
    gl_Position = projectionMatrix * viewMatrix * modelMatrix * instanceMatrix * vec4(center + rot, 0.0, 1.0);
  }
`;

export const CRANE_FRAG = /* glsl */ `
  uniform float uOpacity;
  varying vec2 vUv;
  varying float vFlap;
  void main() {
    vec2 p = vUv - vec2(0.5, 0.5);
    float wingY = abs(p.x) * (0.28 + 0.34 * vFlap) - abs(p.x) * abs(p.x) * 0.9;
    float mask = (1.0 - smoothstep(0.025, 0.095, abs(p.y - wingY))) * (1.0 - smoothstep(0.12, 0.48, abs(p.x)));
    if (mask <= 0.02) discard;
    // Output sumi-e ink directly in display sRGB matching BORDER_FRAG / ESSENCE_WEAVE_FRAG.
    gl_FragColor = vec4(vec3(0.08, 0.06, 0.05), mask * uOpacity);
  }
`;
