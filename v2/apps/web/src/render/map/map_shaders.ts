/**
 * Pure WebGL/GLSL shaders for the 705-province campaign map.
 *
 * Ports `src/ui/map/canvas_map_terrain.gdshader` crossfade/ink-preservation and
 * `src/ui/map/border_mesh.gd` screen-constant dashed borders using standard WebGL
 * `ShaderMaterial` GLSL (strictly zero WebGPU/TSL).
 */

/** Terrain quad vertex shader passing tile UVs (`y=0` top in `vTileUv`). */
export const TERRAIN_VERT = /* glsl */ `
  varying vec2 vTileUv;

  void main() {
    vTileUv = vec2(uv.x, 1.0 - uv.y);
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

/**
 * Painted parchment/relief terrain shader with:
 * - Far paper <-> near relief zoom crossfade
 * - Packed RG8 province ID lookup (`0..=705`) -> 1024x1 lens palette tint
 * - Ink-line preservation so painted mountains/rivers remain crisp under washes
 * - Coastline ink contour, hover/selection brass glow, and subtle sea shimmer
 */
export const TERRAIN_FRAG = /* glsl */ `
  uniform sampler2D uFallbackTex;
  uniform sampler2D uFarTex;
  uniform sampler2D uNearTex;
  uniform sampler2D uIdTex;
  uniform sampler2D uPaletteTex;
  uniform float uHasFarTex;
  uniform float uHasNearTex;
  uniform float uHasIdGrid;
  uniform float uPxPerTile;
  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uHoverProvId;
  uniform float uSelectedProvId;
  uniform float uSeasonSnow;
  uniform vec2 uGridSize;
  uniform float uPaletteWidth;

  varying vec2 vTileUv;

  float decodeId(vec2 uv) {
    vec4 raw = texture2D(uIdTex, clamp(uv, 0.0, 1.0));
    float lo = floor(raw.r * 255.0 + 0.5);
    float hi = floor(raw.g * 255.0 + 0.5);
    return lo + hi * 256.0;
  }

  void main() {
    float zoomBlend = smoothstep(4.2, 10.5, uPxPerTile);
    vec2 sampleUv = vec2(vTileUv.x, 1.0 - vTileUv.y);
    vec3 fallbackCol = texture2D(uFallbackTex, sampleUv).rgb;
    vec3 farCol = uHasFarTex > 0.5 ? texture2D(uFarTex, sampleUv).rgb : fallbackCol;
    vec3 nearCol = uHasNearTex > 0.5 ? texture2D(uNearTex, sampleUv).rgb : farCol;
    vec3 baseCol = mix(farCol, nearCol, zoomBlend);

    float luma = dot(baseCol, vec3(0.30, 0.50, 0.20));
    float inkPreserve = smoothstep(0.14, 0.44, luma);
    float animClock = uReducedMotion > 0.5 ? 0.0 : uTime;

    if (uHasIdGrid > 0.5) {
      float provId = decodeId(vTileUv);
      vec2 stepUv = 1.0 / uGridSize;
      float idL = decodeId(vTileUv + vec2(-stepUv.x, 0.0));
      float idR = decodeId(vTileUv + vec2(stepUv.x, 0.0));
      float idU = decodeId(vTileUv + vec2(0.0, -stepUv.y));
      float idD = decodeId(vTileUv + vec2(0.0, stepUv.y));

      if (provId > 0.5) {
        vec4 tint = texture2D(uPaletteTex, vec2((provId + 0.5) / uPaletteWidth, 0.5));
        float washStrength = tint.a * mix(0.35, 1.0, inkPreserve) * mix(0.95, 0.52, zoomBlend);
        vec3 tinted = mix(baseCol, tint.rgb * (0.62 + 0.48 * luma), washStrength);

        // Seasonal snow wash in winter (gentle paper-white dusting on high brightness areas).
        if (uSeasonSnow > 0.001) {
          float snowMask = smoothstep(0.42, 0.85, luma) * uSeasonSnow * 0.28;
          tinted = mix(tinted, vec3(0.94, 0.94, 0.91), snowMask);
        }

        // Crisp dark ink coastline where land meets water (id == 0).
        bool isCoast = (idL < 0.5) || (idR < 0.5) || (idU < 0.5) || (idD < 0.5);
        if (isCoast) {
          tinted = mix(tinted, vec3(0.14, 0.10, 0.06), 0.58);
        }

        // Subtle pixel-edge province seam even before polyline mesh zoom-in.
        bool isSeam = (abs(idL - provId) > 0.5) || (abs(idR - provId) > 0.5)
                   || (abs(idU - provId) > 0.5) || (abs(idD - provId) > 0.5);
        if (isSeam && !isCoast) {
          tinted = mix(tinted, vec3(0.18, 0.12, 0.07), 0.24);
        }

        // Selected province amber-gold highlight & hover brass rim.
        if (abs(provId - uSelectedProvId) < 0.5 && uSelectedProvId > 0.5) {
          tinted = mix(tinted, vec3(0.95, 0.78, 0.36), isSeam ? 0.85 : 0.22);
        } else if (abs(provId - uHoverProvId) < 0.5 && uHoverProvId > 0.5) {
          tinted = mix(tinted, vec3(0.91, 0.85, 0.71), isSeam ? 0.72 : 0.16);
        }

        baseCol = tinted;
      } else {
        // Cartographic sea tint letting painted parchment grain read through cleanly.
        float wave = sin(vTileUv.x * 160.0 + animClock * 0.75 + sin(vTileUv.y * 90.0) * 1.4)
                   * cos(vTileUv.y * 120.0 - animClock * 0.55);
        float glint = smoothstep(0.55, 0.98, wave) * 0.055;
        vec3 seaWash = vec3(0.32, 0.46, 0.54);
        baseCol = mix(baseCol, seaWash, 0.24) + vec3(0.76, 0.86, 0.90) * glint;

        bool nearLand = (idL > 0.5) || (idR > 0.5) || (idU > 0.5) || (idD > 0.5);
        if (nearLand) {
          baseCol = mix(baseCol, vec3(0.90, 0.92, 0.88), 0.36);
        }
      }
    } else {
      // Pre-load gentle parchment pulse border.
      float vig = smoothstep(0.92, 0.35, length((vTileUv - 0.5) * vec2(1.4, 1.2)));
      baseCol *= mix(0.68, 1.0, vig);
    }

    gl_FragColor = vec4(baseCol, 1.0);
  }
`;

/**
 * Screen-constant extruded border mesh vertex shader (`border_mesh.gd` port).
 * Attributes:
 * - `position`: polyline endpoint in world space `(x, y, 0.02)`
 * - `aNormal`: segment unit normal in world XY
 * - `aArcSide`: `x = arc length in tiles`, `y = side (-1..+1)`
 * - `aKind`: `0 = region dashed`, `1 = province dash-dot`, `2 = holder bold solid`
 */
export const BORDER_VERT = /* glsl */ `
  attribute vec2 aNormal;
  attribute vec2 aArcSide;
  attribute float aKind;

  uniform float uHalfWidthPx;
  uniform vec2 uViewport;

  varying float vArc;
  varying float vSide;
  varying float vKind;

  void main() {
    float widthBoost = aKind > 1.5 ? 2.1 : (aKind < 0.5 ? 1.35 : 0.95);
    float halfW = uHalfWidthPx * widthBoost + 0.9;
    vec4 clipPos = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    vec2 ndcOffset = (aNormal * aArcSide.y * halfW * 2.0) / max(uViewport, vec2(1.0));
    clipPos.xy += ndcOffset * clipPos.w;
    gl_Position = clipPos;
    vArc = aArcSide.x;
    vSide = aArcSide.y;
    vKind = aKind;
  }
`;

/** Fragment shader cutting dash-dot province lines, dashed region lines, and solid holder lines. */
export const BORDER_FRAG = /* glsl */ `
  uniform float uPxPerTile;
  uniform float uHalfWidthPx;
  uniform float uProvAlpha;
  uniform float uRegionAlpha;
  uniform float uHolderAlpha;

  varying float vArc;
  varying float vSide;
  varying float vKind;

  void main() {
    float lenPx = vArc * uPxPerTile;
    float alpha = 0.0;
    vec3 inkCol = vec3(0.16, 0.11, 0.07);
    float widthBoost = 1.0;

    if (vKind > 1.5) {
      alpha = uHolderAlpha;
      inkCol = vec3(0.10, 0.06, 0.04);
      widthBoost = 2.1;
    } else if (vKind > 0.5) {
      float period = 9.0 + 4.0 + 1.8 + 4.0;
      float t = mod(lenPx, period);
      bool on = t < 9.0 || (t > 13.0 && t < 14.8);
      if (!on) {
        discard;
      }
      alpha = uProvAlpha;
      widthBoost = 0.95;
    } else {
      float t = mod(lenPx, 9.0 + 5.0);
      if (t >= 9.0) {
        discard;
      }
      alpha = uRegionAlpha;
      inkCol = vec3(0.14, 0.09, 0.05);
      widthBoost = 1.35;
    }

    if (alpha <= 0.005) {
      discard;
    }
    float halfW = uHalfWidthPx * widthBoost;
    float d = abs(vSide) * (halfW + 0.9);
    float edge = clamp(halfW + 0.55 - d, 0.0, 1.0);
    gl_FragColor = vec4(inkCol, alpha * edge);
  }
`;

/** Instanced circular medallion/pin vertex shader with single animation clock (`t=0` under reduced motion). */
export const MARKER_VERT = /* glsl */ `
  attribute vec3 aColor;
  attribute float aPhase;
  attribute float aScale;

  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uPulseAmp;

  varying vec2 vUv;
  varying vec3 vColor;
  varying float vPulse;

  void main() {
    vUv = uv;
    vColor = aColor;
    float t = uReducedMotion > 0.5 ? 0.0 : uTime;
    float pulse = 1.0 + uPulseAmp * sin(t * 2.2 + aPhase * 6.2831853);
    vPulse = pulse;
    vec3 localPos = position * aScale * pulse;
    vec4 worldPos = modelMatrix * instanceMatrix * vec4(localPos, 1.0);
    gl_Position = projectionMatrix * viewMatrix * worldPos;
  }
`;

/** Soft ringed disc fragment shader for province markers, place pins, travelers, and player/abode beacons. */
export const MARKER_FRAG = /* glsl */ `
  uniform float uOpacity;
  uniform float uRingOnly;

  varying vec2 vUv;
  varying vec3 vColor;
  varying float vPulse;

  void main() {
    vec2 c = vUv - 0.5;
    float d = length(c);
    if (d > 0.5) {
      discard;
    }
    float rim = smoothstep(0.48, 0.36, d) - smoothstep(0.32, 0.22, d);
    float fill = smoothstep(0.30, 0.0, d);
    float ink = smoothstep(0.50, 0.44, d) - smoothstep(0.44, 0.38, d);
    float shape = uRingOnly > 0.5 ? rim * 1.15 : max(fill * 0.92, rim * 0.95);
    vec3 col = mix(vColor * (0.9 + 0.14 * vPulse), vec3(0.11, 0.07, 0.04), ink * 0.72);
    if (shape <= 0.02 && ink <= 0.02) {
      discard;
    }
    gl_FragColor = vec4(col, clamp((shape + ink * 0.7) * uOpacity, 0.0, 1.0));
  }
`;
