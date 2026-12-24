/**
 * WebGL GLSL port of `src/ui/map/map_essence_weave.gdshader` plus auxiliary living-layer
 * shaders (`mist`, `elemental atlas`, `cranes`) for `MapAliveLayer`.
 */

export const ESSENCE_WEAVE_VERT = /* glsl */ `
  attribute vec4 aMod;
  varying vec2 vUv;
  varying vec4 vMod;
  void main() {
    vUv = uv;
    vMod = aMod;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

export const ESSENCE_WEAVE_FRAG = /* glsl */ `
  uniform sampler2D uFilamentTex;
  uniform sampler2D uElementLut;
  uniform float uWaveTime;
  uniform float uFlowSpeed;
  uniform float uWarpAmp;
  uniform float uGlobalOpacity;

  varying vec2 vUv;
  varying vec4 vMod;

  vec3 srgbToLin(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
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

    float w1 = texture2D(uFilamentTex, vec2(fract(vUv.x * 0.38 - uWaveTime * uFlowSpeed * 0.58), fract(vTex * 0.78 + uWaveTime * 0.028))).b;
    float w2 = texture2D(uFilamentTex, vec2(fract(vUv.x * 0.82 - uWaveTime * uFlowSpeed * 1.12 + 0.37), fract(vTex * 0.94 - uWaveTime * 0.024 + 0.29))).b;
    float warpClass = wHeavy * 1.28 + wMed * 1.00 + wFine * 0.68;
    float warpV = ((w1 * 0.62 + w2 * 0.38) - 0.5) * 2.0 * uWarpAmp * warpClass;
    float warpU = (w2 - 0.5) * 0.17 * warpClass;

    float smokeA = texture2D(uFilamentTex, vec2(fract(vUv.x * 0.48 + warpU * 1.25 - uWaveTime * uFlowSpeed * 0.68), fract(vTex + warpV * 1.32 + 0.31))).r;
    float smokeB = texture2D(uFilamentTex, vec2(fract(vUv.x * 0.96 - warpU * 0.90 - uWaveTime * uFlowSpeed * 1.18 + 0.53), fract(1.0 - vTex - warpV * 1.12 + 0.17))).r;
    float rawSmoke = clamp((smokeA * 0.62 + smokeB * 0.38) * (0.86 + 0.56 * max(smokeA, smokeB)), 0.0, 1.0);

    float vA = fract(vTex + warpV);
    float vB = fract(vTex - warpV * 1.25 + (wHeavy * 0.29 + wMed * 0.22 + wFine * 0.11));
    float strandA = texture2D(uFilamentTex, vec2(fract(vUv.x * 0.76 + warpU - uWaveTime * uFlowSpeed * 0.96), vA)).g;
    float strandB = texture2D(uFilamentTex, vec2(fract(vUv.x * 1.34 - warpU * 0.85 - uWaveTime * uFlowSpeed * 1.56 + 0.47), vB)).g;

    float gateA = smoothstep(0.05, 0.62, w1 * 0.72 + w2 * 0.28);
    float gateB = smoothstep(0.06, 0.64, (1.0 - w1) * 0.58 + w2 * 0.42);
    float sa = strandA * mix(0.60, 1.0, gateA);
    float sb = strandB * mix(0.54, 1.0, gateB);
    float rawStrands = max(sa, sb * 0.94) + (sa * sb) * 0.74;

    float env = clamp(vMod.w, 0.0, 1.0);
    float smokeEdge = smoothstep(1.0, mix(0.18, 0.08, wHeavy), vDist);
    float strandEdge = smoothstep(1.0, 0.14, vDist);

    float smokeFloor = mix(0.24, 0.03, pow(env, 0.50));
    float smokeVeil = pow(clamp((rawSmoke * smokeEdge - smokeFloor) / max(1.0 - smokeFloor, 0.08), 0.0, 1.0), 0.94);

    float haloFloor = mix(0.24, 0.04, pow(env, 0.52));
    float strandHalo = pow(clamp((rawStrands * strandEdge - haloFloor) / max(1.0 - haloFloor, 0.10), 0.0, 1.0), 1.02);
    float erodeBase = mix(0.42, 0.12, pow(env, 0.54));
    float strandCore = smoothstep(erodeBase, min(erodeBase + 0.34, 0.95), rawStrands * strandEdge);

    float smokeW = wHeavy * 1.00 + wMed * 0.62 + wFine * 0.20;
    float haloW = wHeavy * 0.52 + wMed * 0.60 + wFine * 0.64;
    float coreW = wHeavy * 0.88 + wMed * 0.96 + wFine * 1.00;

    float softAura = clamp(smokeVeil * smokeW + strandHalo * haloW * (1.0 - smokeVeil * 0.42), 0.0, 1.0);
    float threadBright = strandCore * coreW;
    float silkMask = clamp(max(softAura * 0.88, threadBright) + softAura * threadBright * 0.32, 0.0, 1.0);
    float outA = silkMask * (0.76 + 0.24 * env) * uGlobalOpacity;
    if (outA <= 0.01) discard;

    float elIdx = clamp(floor(vMod.x * 10.0), 0.0, 9.0);
    float rowPrim = (elIdx * 2.0 + 0.5) / 20.0;
    float rowHarm = (elIdx * 2.0 + 1.5) / 20.0;
    float brilliance = clamp(vMod.z, 0.0, 1.0);
    float crossHot = clamp(sa * sb * 1.85, 0.0, 1.0);
    float corePeak = smoothstep(0.42, 0.90, rawStrands * strandEdge) * (0.34 + 0.66 * crossHot);
    float lumA = clamp(0.06 + smokeVeil * 0.16 + strandCore * mix(0.36, 0.56, brilliance) + corePeak * 0.28, 0.02, 0.99);
    float lumB = clamp(0.08 + smokeVeil * 0.16 + strandCore * mix(0.38, 0.58, brilliance) + corePeak * 0.28, 0.04, 0.99);

    vec3 colPrim = texture2D(uElementLut, vec2(lumA, rowPrim)).rgb;
    vec3 colHarm = texture2D(uElementLut, vec2(lumB, rowHarm)).rgb;
    float harmMix = clamp(vMod.y * 0.68 + (sb - sa) * 0.56 + w1 * 0.24 - 0.12, 0.0, 1.0);
    vec3 baseCol = mix(colPrim, colHarm, harmMix);
    vec3 coreCol = mix(
      texture2D(uElementLut, vec2(0.96, rowPrim)).rgb,
      texture2D(uElementLut, vec2(0.96, rowHarm)).rgb,
      harmMix
    );
    vec3 finalRgb = clamp(srgbToLin(baseCol) * 1.08 + srgbToLin(coreCol) * threadBright * 0.34, 0.0, 1.0);

    gl_FragColor = vec4(finalRgb, clamp(outA, 0.0, 0.88));
    #include <colorspace_fragment>
  }
`;

export const MIST_VERT = /* glsl */ `
  varying vec2 vUv;
  void main() {
    vUv = uv;
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

export const MIST_FRAG = /* glsl */ `
  uniform sampler2D uTex;
  uniform float uOpacity;
  uniform vec3 uTint;
  varying vec2 vUv;
  void main() {
    vec4 tex = texture2D(uTex, vUv);
    float lum = max(max(tex.r, tex.g), tex.b);
    float a = smoothstep(0.08, 0.72, lum) * uOpacity;
    if (a <= 0.004) discard;
    gl_FragColor = vec4(uTint * (0.85 + 0.25 * tex.rgb), a);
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
  void main() {
    if (uHasTex < 0.5 || vAlpha <= 0.005 || uIntensity <= 0.005) discard;
    vec4 tex = texture2D(uAtlasTex, vAtlasUv);
    float lum = dot(tex.rgb, vec3(0.3, 0.5, 0.2));
    float a = smoothstep(0.06, 0.65, lum) * vAlpha * uIntensity;
    if (a <= 0.005) discard;
    gl_FragColor = vec4(tex.rgb * 1.15, clamp(a, 0.0, 0.72));
    #include <colorspace_fragment>
  }
`;

export const CRANE_VERT = /* glsl */ `
  attribute float aPhase;
  uniform float uTime;
  uniform float uReducedMotion;
  varying vec2 vUv;
  varying float vFlap;
  void main() {
    vUv = uv;
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    vFlap = sin(t * 4.2 + aPhase * 12.0);
    gl_Position = projectionMatrix * viewMatrix * modelMatrix * instanceMatrix * vec4(position, 1.0);
  }
`;

export const CRANE_FRAG = /* glsl */ `
  uniform float uOpacity;
  varying vec2 vUv;
  varying float vFlap;
  void main() {
    vec2 p = vUv - vec2(0.5, 0.5);
    float wingY = abs(p.x) * (0.28 + 0.34 * vFlap) - abs(p.x) * abs(p.x) * 0.9;
    float mask = smoothstep(0.095, 0.025, abs(p.y - wingY)) * smoothstep(0.48, 0.12, abs(p.x));
    if (mask <= 0.02) discard;
    gl_FragColor = vec4(vec3(0.08, 0.06, 0.05), mask * uOpacity);
    #include <colorspace_fragment>
  }
`;
