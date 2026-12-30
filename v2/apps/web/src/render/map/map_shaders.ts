/**
 * Pure WebGL/GLSL shaders for the 705-province Song ink-wash campaign atlas.
 * `map_essence_weave` and living-layer shaders live in `./map_essence_weave_shader.ts`.
 */

export { TERRAIN_FRAG, TERRAIN_VERT } from "./map_terrain_shader.js";
export { ESSENCE_WEAVE_FRAG, ESSENCE_WEAVE_VERT } from "./map_essence_weave_shader.js";

/**
 * Screen-constant border ribbon (`border_mesh.gd` port). `aNormal` is the unit normal at a line point, or
 * the mitre at a bend (scaled so both edges keep their width), so neighbouring segments share vertices.
 */
export const BORDER_VERT = /* glsl */ `
  attribute vec2 aNormal;
  attribute vec2 aArcSide;
  attribute float aKind;

  uniform vec2 uViewport;

  varying float vArc;
  varying float vOffsetPx;
  varying float vKind;

  void main() {
    // Holder borders carry twin 1.5 px strokes at +/-1.5 px (halfW 3.0); region/province lines match v1 1.4 px (halfW 1.3).
    float halfW = aKind > 1.5 ? 3.0 : 1.3;
    vec4 clipPos = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    clipPos.xy += aNormal * aArcSide.y * halfW * 2.0 / max(uViewport, vec2(1.0)) * clipPos.w;
    gl_Position = clipPos;
    vArc = aArcSide.x;
    vOffsetPx = aArcSide.y * halfW;
    vKind = aKind;
  }
`;

/** Fragment shader rendering v1 double-line Great Sect borders, dashed region lines, and dash-dot province lines. */
export const BORDER_FRAG = /* glsl */ `
  uniform float uPxPerTile;
  uniform float uProvAlpha;
  uniform float uRegionAlpha;
  uniform float uHolderAlpha;
  uniform float uBordersOn;

  varying float vArc;
  varying float vOffsetPx;
  varying float vKind;

  const vec3 INK = vec3(0.15, 0.10, 0.07);

  void main() {
    float d = abs(vOffsetPx);
    if (vKind > 1.5) {
      // Great Sect double borders stay visible even when the Borders toggle is off (v1 map_view.gd parity).
      // Twin crisp 1.5 px strokes centred 1.5 px either side of the true border.
      float line = 1.0 - smoothstep(0.45, 1.15, abs(d - 1.5));
      if (line * uHolderAlpha <= 0.005) discard;
      gl_FragColor = vec4(INK, uHolderAlpha * line);
      return;
    }

    if (uBordersOn < 0.5) discard;
    float lenPx = vArc * uPxPerTile;
    float alpha = uRegionAlpha;
    if (vKind > 0.5) {
      float t = mod(lenPx, 18.6);
      if (!(t < 9.0 || (t > 13.0 && t < 14.6))) discard;
      alpha = uProvAlpha;
    } else if (mod(lenPx, 14.0) >= 9.0) {
      discard;
    }
    alpha *= clamp(0.7 + 0.5 - d, 0.0, 1.0);
    if (alpha <= 0.005) discard;
    gl_FragColor = vec4(INK, alpha);
  }
`;

/** Instanced circular medallion/pin vertex shader with single animation clock (\`t=0\` under reduced motion). */
export const MARKER_VERT = /* glsl */ `
  attribute vec3 aColor;
  attribute float aPhase;
  attribute float aScale;

  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uPulseAmp;
  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform float uDiameterPx;

  varying vec2 vUv;
  varying vec3 vColor;
  varying float vPulse;

  void main() {
    vUv = uv;
    vColor = aColor;
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    float pulse = 1.0 + uPulseAmp * sin(t * 2.2 + aPhase * 6.2831853);
    vPulse = pulse;
    // Clamp traveler rings to screen-constant 18-26 px diameter instead of world-scaling to 240-383 px.
    float diamPx = clamp(uDiameterPx * aScale, 18.0, 26.0);
    vec3 localPos = uDiameterPx > 0.0
      ? position * ((diamPx / max(uPxPerTile, 0.25)) * uWorldScale) * pulse
      : position * aScale * pulse;
    vec4 worldPos = modelMatrix * instanceMatrix * vec4(localPos, 1.0);
    gl_Position = projectionMatrix * viewMatrix * worldPos;
  }
`;

/** Soft ringed disc fragment shader for subtle province dots, travelers, and player/abode beacons. */
export const MARKER_FRAG = /* glsl */ `
  uniform float uOpacity;
  uniform float uRingOnly;

  varying vec2 vUv;
  varying vec3 vColor;
  varying float vPulse;

  vec3 srgbToLin(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x / 12.92, pow((x + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), x));
  }

  void main() {
    vec2 c = vUv - 0.5;
    float d = length(c);
    if (d > 0.5) {
      discard;
    }
    float rim = smoothstep(0.22, 0.32, d) - smoothstep(0.36, 0.48, d);
    float fill = 1.0 - smoothstep(0.0, 0.30, d);
    float ink = smoothstep(0.38, 0.44, d) - smoothstep(0.44, 0.50, d);
    float shape = uRingOnly > 0.5 ? rim * 1.15 : max(fill * 0.92, rim * 0.95);
    vec3 col = mix(srgbToLin(vColor) * (0.9 + 0.14 * vPulse), srgbToLin(vec3(0.14, 0.09, 0.05)), ink * 0.72);
    if (shape <= 0.02 && ink <= 0.02) {
      discard;
    }
    gl_FragColor = vec4(col, clamp((shape + ink * 0.7) * uOpacity, 0.0, 1.0));
    #include <colorspace_fragment>
  }
`;

/**
 * Near-relief weight shared by icons, plinths, and diamonds (v1 `near_weight`): 0 on the far paper
 * map, 1 on the painted relief, half way at 8.1 px per tile.
 */
const NEAR_WEIGHT = /* glsl */ `
  float nearWeight() {
    return smoothstep(6.6, 9.6, uPxPerTile);
  }
  float reveal(float minZoom) {
    return minZoom <= 0.001 ? 1.0 : smoothstep(minZoom, minZoom + 0.45, uPxPerTile);
  }
`;

/** Instanced landmark icon: constant screen size, standing on its tile. */
export const SYMBOL_VERT = /* glsl */ `
  attribute vec4 aIcon;
  attribute vec3 aFade;
  attribute vec3 aTint;

  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform float uAtlasGrid;
  uniform float uCellInset;

  varying vec2 vAtlasUv;
  varying float vAlpha;
  varying vec3 vTint;
  ${NEAR_WEIGHT}
  void main() {
    // aIcon: atlas slot, far px, near px, reveal zoom. aFade: far alpha, near alpha, share of the icon above its tile.
    float w = nearWeight();
    vAlpha = mix(aFade.x, aFade.y, w) * reveal(aIcon.w);
    vTint = aTint;
    float side = mix(aIcon.y, aIcon.z, w) / max(uPxPerTile, 0.4) * uWorldScale;

    float cell = 1.0 / uAtlasGrid;
    float row = floor((aIcon.x + 0.5) / uAtlasGrid);
    float col = floor(aIcon.x - row * uAtlasGrid + 0.5);
    vec2 cellMin = vec2(col * cell, 1.0 - (row + 1.0) * cell);
    vAtlasUv = cellMin + mix(vec2(uCellInset), vec2(cell - uCellInset), uv);

    vec3 localPos = vec3((uv.x - 0.5) * side, (uv.y - (1.0 - aFade.z)) * side, 0.0);
    gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(localPos, 1.0);
  }
`;

/**
 * Landmark icon fragment. The atlas is premultiplied display (sRGB) colour, so filtered edges divide
 * back to the painted colour with no dark fringe. Uses a single hardware-filtered `textureGrad` tap
 * with mipmaps + anisotropic filtering (falling back cleanly to `texture2D` on GLSL ES 1.00) and
 * clamped gradients so adjacent atlas cells never bleed across the 4 px cell gutter.
 */
export const SYMBOL_FRAG = /* glsl */ `
  uniform sampler2D uAtlasTex;
  uniform float uHasAtlas;
  uniform float uGradScale;
  uniform float uMaxGrad;

  varying vec2 vAtlasUv;
  varying float vAlpha;
  varying vec3 vTint;

  void main() {
    // Hoist screen-space derivatives before conditional discard (GLSL ES 3.00 §8.8).
    vec2 gradCap = vec2(max(uMaxGrad, 0.0001));
    vec2 dx = clamp(dFdx(vAtlasUv) * uGradScale, -gradCap, gradCap);
    vec2 dy = clamp(dFdy(vAtlasUv) * uGradScale, -gradCap, gradCap);
    if (uHasAtlas < 0.5 || vAlpha <= 0.01) discard;
    #if __VERSION__ >= 300
      vec4 texel = textureGrad(uAtlasTex, vAtlasUv, dx, dy);
    #else
      vec4 texel = texture2D(uAtlasTex, vAtlasUv);
    #endif
    if (texel.a <= 0.004) discard;
    gl_FragColor = vec4(clamp(texel.rgb / texel.a * vTint, 0.0, 1.0), texel.a * vAlpha);
  }
`;

/** Shapes drawn under or instead of icons, in the order the shader tests them. */
export const GROUND_MARK = { seatPlinth: 0, iconShadow: 1, majorDiamond: 2, placeDiamond: 3, landmarkDiamond: 4, mineDiamond: 5 } as const;

export const GROUND_MARK_VERT = /* glsl */ `
  attribute vec4 aMark;
  attribute vec2 aFade;

  uniform float uPxPerTile;
  uniform float uWorldScale;

  varying vec2 vPx;
  varying float vKind;
  varying float vSize;
  varying float vAlpha;
  varying float vNear;
  ${NEAR_WEIGHT}
  void main() {
    // aMark: shape, far size px, near size px, reveal zoom. aFade: far alpha, near alpha.
    float w = nearWeight();
    vKind = aMark.x;
    vSize = mix(aMark.y, aMark.z, w) * (aMark.x > 1.5 ? mix(1.0, 1.5, w) : 1.0);
    vNear = w;
    // A diamond stands in for an icon and is gone by the half-way zoom; places without an icon keep theirs.
    float swap = aMark.x > 1.5 && aMark.x < 3.5 ? max(0.0, 1.0 - 2.0 * w) : 1.0;
    vAlpha = mix(aFade.x, aFade.y, w) * swap * reveal(aMark.w);
    float halfPx = aMark.x > 1.5 ? vSize + 4.0 : vSize * 0.5 + 4.0;
    vPx = position.xy * 2.0 * halfPx * vec2(1.0, -1.0);
    vec3 localPos = vec3(position.xy * 2.0 * halfPx / max(uPxPerTile, 0.4) * uWorldScale, 0.0);
    gl_Position = projectionMatrix * modelViewMatrix * instanceMatrix * vec4(localPos, 1.0);
  }
`;

/** v1 `_draw_ellipse` / `_diamond` stacks in display (sRGB) colour; `vPx` is the offset in screen px, y down. */
export const GROUND_MARK_FRAG = /* glsl */ `
  varying vec2 vPx;
  varying float vKind;
  varying float vSize;
  varying float vAlpha;
  varying float vNear;

  const vec3 INK = vec3(0.17, 0.11, 0.06);
  const vec3 SHADOW = vec3(0.11, 0.07, 0.04);
  const vec3 BRASS = vec3(0.79, 0.64, 0.35);
  const vec3 CREAM = vec3(0.90, 0.81, 0.63);

  void over(inout vec4 dst, vec3 col, float a) {
    float outA = a + dst.a * (1.0 - a);
    dst.rgb = outA > 0.0 ? (col * a + dst.rgb * dst.a * (1.0 - a)) / outA : col;
    dst.a = outA;
  }

  float coverage(float d, float aa) {
    return clamp(0.5 - d / aa, 0.0, 1.0);
  }

  float ellipse(vec2 centre, vec2 r, float aa) {
    return coverage((length((vPx - centre) / r) - 1.0) * min(r.x, r.y), aa);
  }

  float diamond(float r, float aa) {
    return coverage((abs(vPx.x) + abs(vPx.y) - r) * 0.7071, aa);
  }

  void main() {
    // Uniform-control-flow derivatives hoisted before early exit & vKind branches (GLSL ES 3.00 §8.8, RC7A-P1-01).
    vec2 pxStep = fwidth(vPx);
    float pxAa = max(max(pxStep.x, pxStep.y), 1e-3);
    if (vAlpha <= 0.01) discard;
    vec4 c = vec4(0.0);
    if (vKind < 0.5) {
      float plinth = mix(0.88, 0.36, vNear);
      over(c, SHADOW, 0.48 * ellipse(vec2(0.0, 2.0), vSize * vec2(0.42, 0.16), pxAa));
      over(c, INK, plinth * ellipse(vec2(0.0, 1.0), vSize * vec2(0.34, 0.13), pxAa));
      over(c, BRASS, plinth * ellipse(vec2(0.0, 0.5), vSize * vec2(0.28, 0.10), pxAa));
    } else if (vKind < 1.5) {
      over(c, SHADOW, 0.28 * ellipse(vec2(0.0, 1.5), vSize * vec2(0.36, 0.13), pxAa));
    } else if (vKind < 2.5) {
      over(c, INK, diamond(vSize + 2.2, pxAa));
      over(c, BRASS, diamond(vSize + 1.0, pxAa));
      over(c, CREAM, diamond(max(1.5, vSize - 0.6), pxAa));
      over(c, INK, coverage(length(vPx) - 1.4, pxAa));
    } else if (vKind < 3.5) {
      over(c, INK, diamond(vSize + 1.5, pxAa));
      over(c, vec3(0.88, 0.79, 0.59), diamond(vSize, pxAa));
    } else if (vKind < 4.5) {
      over(c, INK, diamond(vSize + 1.4, pxAa));
      over(c, vec3(0.85, 0.80, 0.66), diamond(vSize, pxAa));
    } else {
      over(c, INK, diamond(vSize + 1.1, pxAa));
      over(c, vec3(0.76, 0.70, 0.58), diamond(vSize, pxAa));
    }
    if (c.a <= 0.004) discard;
    gl_FragColor = vec4(c.rgb, c.a * vAlpha);
  }
`;
