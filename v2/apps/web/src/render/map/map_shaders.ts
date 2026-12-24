/**
 * Pure WebGL/GLSL shaders for the 705-province Song ink-wash campaign atlas.
 *
 * Ports `src/ui/map/canvas_map_terrain.gdshader`, `ui_hud.json` paper sea palette
 * (`shallow_col #cfe0dd`, `mid_col #b4cdd2`, `deep_col #93b2c0`), and
 * `src/ui/map/border_mesh.gd` using standard WebGL `ShaderMaterial` GLSL with exact
 * linear->sRGB output encoding (`#include <colorspace_fragment>`).
 */

/** Terrain + oversized outer sea quad vertex shader passing tile UVs (`y=0` top in `vTileUv`). */
export const TERRAIN_VERT = /* glsl */ `
  varying vec2 vTileUv;

  void main() {
    vTileUv = vec2(uv.x, 1.0 - uv.y);
    gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
  }
`;

/**
 * Luminous Song ink-wash terrain & edge-to-edge sea shader:
 * - Covers 100% of the viewport & pan margin with pale celadon-blue parchment ocean
 * - Properly encodes linear working space back to sRGB via \`#include <colorspace_fragment>\`
 * - Uses dual-sided coastal SDF (\`uCoastTex\`) for crisp ink shorelines & soft shallow halos
 * - Blends muted pastel mineral sect washes over painted parchment while preserving dark ink ridges
 */
export const TERRAIN_FRAG = /* glsl */ `
  uniform sampler2D uFallbackTex;
  uniform sampler2D uFarTex;
  uniform sampler2D uNearTex;
  uniform sampler2D uIdTex;
  uniform sampler2D uCoastTex;
  uniform sampler2D uPaletteTex;
  uniform float uHasFarTex;
  uniform float uHasNearTex;
  uniform float uHasIdGrid;
  uniform float uHasCoastTex;
  uniform float uBordersOn;
  uniform float uPxPerTile;
  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uHoverProvId;
  uniform float uSelectedProvId;
  uniform float uSeasonSnow;
  uniform vec2 uGridSize;
  uniform float uPaletteWidth;

  varying vec2 vTileUv;

  vec3 srgbToLin(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
  }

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

  float fbmSea(vec2 p) {
    float v = 0.0;
    float amp = 0.5;
    mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < 3; i++) {
      v += amp * valueNoise(p);
      p = rot * p * 2.03 + vec2(13.7, 7.1);
      amp *= 0.5;
    }
    return v;
  }

  float decodeId(vec2 uv) {
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
      return 0.0;
    }
    vec4 raw = texture2D(uIdTex, uv);
    float lo = floor(raw.r * 255.0 + 0.5);
    float hi = floor(raw.g * 255.0 + 0.5);
    return lo + hi * 256.0;
  }

  vec3 computePaperSea(vec2 tileUv, float shoreDistTiles, float animClock) {
    vec3 shallowCol = srgbToLin(vec3(0.812, 0.878, 0.867)); // #cfe0dd
    vec3 midCol     = srgbToLin(vec3(0.655, 0.770, 0.816)); // ~#a7c4d0
    vec3 deepCol    = srgbToLin(vec3(0.553, 0.678, 0.741)); // ~#8dadbd

    vec2 tilePos = tileUv * uGridSize;
    float nBroad = fbmSea(tilePos * 0.022 + vec2(animClock * 0.012, -animClock * 0.008));
    float nMottle = valueNoise(tilePos * 0.095 - vec2(animClock * 0.018, animClock * 0.010));
    float nGrain = valueNoise(tilePos * 0.82);
    float nFine = hash21(floor(tilePos * 2.6));

    float shelfT = smoothstep(0.0, 9.5, shoreDistTiles);
    vec3 sea = mix(midCol, deepCol, clamp(shelfT * 0.72 + (1.0 - nBroad) * 0.28, 0.0, 1.0));

    // Delicate Song-atlas parchment tooth & stippled sea ink contour (matching v1/01_map.png).
    float rippleWave = sin(tilePos.x * 0.28 + nBroad * 6.2 + animClock * 0.35)
                     * cos(tilePos.y * 0.36 + nMottle * 4.5 - animClock * 0.25);
    float stipple = smoothstep(0.56, 0.94, nGrain * 0.62 + nFine * 0.38);
    sea *= 1.0 + (nMottle - 0.5) * 0.11 + rippleWave * 0.032;
    sea = mix(sea, srgbToLin(vec3(0.39, 0.52, 0.61)), stipple * 0.22);
    sea = mix(sea, srgbToLin(vec3(0.86, 0.92, 0.92)), smoothstep(0.60, 0.94, nBroad) * 0.20);

    // Subtle soft shallow-water coastal halo hugging the shoreline.
    float halo = 1.0 - smoothstep(0.0, 4.2, shoreDistTiles);
    sea = mix(sea, shallowCol, halo * 0.42);
    float foam = 1.0 - smoothstep(0.0, 0.95, shoreDistTiles);
    sea = mix(sea, srgbToLin(vec3(0.92, 0.94, 0.91)), foam * 0.34);

    float glint = smoothstep(0.86, 0.99, rippleWave) * 0.028 * smoothstep(4.0, 14.0, uPxPerTile);
    return sea + srgbToLin(vec3(0.90, 0.94, 0.95)) * glint;
  }

  void main() {
    float animClock = uReducedMotion > 0.5 ? 0.0 : uTime;
    bool insideGrid = vTileUv.x >= 0.0 && vTileUv.x <= 1.0 && vTileUv.y >= 0.0 && vTileUv.y <= 1.0;
    vec2 clampTileUv = clamp(vTileUv, 0.0, 1.0);
    vec2 sampleUv = vec2(clampTileUv.x, 1.0 - clampTileUv.y);

    float outsideDistTiles = length(max(vec2(0.0) - vTileUv, vec2(0.0)) + max(vTileUv - vec2(1.0), vec2(0.0)))
                           * max(uGridSize.x, uGridSize.y);

    // Sample coastal SDF (127 = land shore, 128 = sea shore, each 8 units = 1 tile).
    float coastVal = (uHasCoastTex > 0.5 && insideGrid) ? texture2D(uCoastTex, clampTileUv).r * 255.0 : 255.0;
    float seaDistTiles = insideGrid ? max(0.0, (coastVal - 127.5) / 8.0) : (outsideDistTiles + 12.0);
    float landDistTiles = insideGrid ? max(0.0, (127.5 - coastVal) / 8.0) : 0.0;

    vec3 outCol = computePaperSea(vTileUv, seaDistTiles, animClock);

    if (insideGrid) {
      float zoomBlend = smoothstep(4.8, 10.5, uPxPerTile);
      vec3 fallbackCol = texture2D(uFallbackTex, sampleUv).rgb;
      vec3 farCol = uHasFarTex > 0.5 ? texture2D(uFarTex, sampleUv).rgb : fallbackCol;
      vec3 nearCol = uHasNearTex > 0.5 ? texture2D(uNearTex, sampleUv).rgb : farCol;
      vec3 paintedCol = mix(farCol, nearCol, zoomBlend);

      if (uHasIdGrid > 0.5) {
        float provId = decodeId(clampTileUv);
        vec2 stepUv = 1.0 / uGridSize;
        float idL = decodeId(clampTileUv + vec2(-stepUv.x, 0.0));
        float idR = decodeId(clampTileUv + vec2(stepUv.x, 0.0));
        float idU = decodeId(clampTileUv + vec2(0.0, -stepUv.y));
        float idD = decodeId(clampTileUv + vec2(0.0, stepUv.y));

        if (provId > 0.5) {
          // Gentle warm parchment lift so painted mountains, trees & valleys shine brightly.
          vec3 land = mix(paintedCol, paintedCol * 1.10 + srgbToLin(vec3(0.08, 0.07, 0.04)), 0.24);
          float luma = dot(land, vec3(0.299, 0.587, 0.114));
          float inkPreserve = smoothstep(0.06, 0.34, luma);

          vec4 tint = texture2D(uPaletteTex, vec2((provId + 0.5) / uPaletteWidth, 0.5));
          float washStrength = tint.a * mix(0.32, 1.0, inkPreserve) * mix(0.95, 0.58, zoomBlend);
          // Value-preserving watercolor wash: keeps pastel brightness & distinct sect hues crisp.
          vec3 watercolor = mix(tint.rgb, tint.rgb * clamp(0.76 + 0.44 * luma, 0.64, 1.16), 0.36);
          land = mix(land, watercolor, washStrength);

          if (uSeasonSnow > 0.001) {
            float snowMask = smoothstep(0.30, 0.72, luma) * uSeasonSnow * 0.26;
            land = mix(land, srgbToLin(vec3(0.94, 0.94, 0.91)), snowMask);
          }

          bool isCoast = (idL < 0.5) || (idR < 0.5) || (idU < 0.5) || (idD < 0.5);
          bool isSeam = (abs(idL - provId) > 0.5) || (abs(idR - provId) > 0.5)
                     || (abs(idU - provId) > 0.5) || (abs(idD - provId) > 0.5);

          // Crisp warm sepia-espresso ink coastline along true land edge.
          float coastInk = (1.0 - smoothstep(0.0, 1.0, landDistTiles)) * 0.48;
          land = mix(land, srgbToLin(vec3(0.20, 0.14, 0.09)), coastInk);
          if (isCoast) {
            land = mix(land, srgbToLin(vec3(0.16, 0.11, 0.07)), 0.58);
          } else if (isSeam && uBordersOn > 0.5) {
            land = mix(land, srgbToLin(vec3(0.18, 0.12, 0.08)), 0.22);
          }

          if (abs(provId - uSelectedProvId) < 0.5 && uSelectedProvId > 0.5) {
            land = mix(land, srgbToLin(vec3(0.96, 0.80, 0.36)), isSeam ? 0.82 : 0.20);
          } else if (abs(provId - uHoverProvId) < 0.5 && uHoverProvId > 0.5) {
            land = mix(land, srgbToLin(vec3(0.95, 0.89, 0.74)), isSeam ? 0.68 : 0.14);
          }

          outCol = land;
        } else {
          // Blend subtle paper texture grain from map_far_paper into the bright blue-grey Song sea.
          float edgeFade = smoothstep(0.0, 0.045, min(min(clampTileUv.x, 1.0 - clampTileUv.x), min(clampTileUv.y, 1.0 - clampTileUv.y)));
          float seaTexLuma = dot(paintedCol, vec3(0.299, 0.587, 0.114));
          vec3 grainedSea = outCol * mix(1.0, clamp(seaTexLuma / 0.44, 0.86, 1.14), 0.38 * edgeFade);
          outCol = mix(outCol, grainedSea, edgeFade);
        }
      } else {
        outCol = mix(outCol, paintedCol, 0.55);
      }
    }

    gl_FragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);
    #include <colorspace_fragment>
  }
`;

/**
 * Screen-constant extruded border mesh vertex shader (\`border_mesh.gd\` port).
 * Attributes:
 * - \`position\`: polyline endpoint in world space \`(x, y, 0.025)\`
 * - \`aNormal\`: segment unit normal in world XY
 * - \`aArcSide\`: \`x = arc length in tiles\`, \`y = side (-1..+1)\`
 * - \`aKind\`: \`0 = region dashed\`, \`1 = province dash-dot\`, \`2 = holder bold solid\`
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
    float widthBoost = aKind > 1.5 ? 2.25 : (aKind < 0.5 ? 1.25 : 0.90);
    float halfW = uHalfWidthPx * widthBoost + 0.85;
    vec4 clipPos = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    vec2 ndcOffset = (aNormal * aArcSide.y * halfW * 2.0) / max(uViewport, vec2(1.0));
    clipPos.xy += ndcOffset * clipPos.w;
    gl_Position = clipPos;
    vArc = aArcSide.x;
    vSide = aArcSide.y;
    vKind = aKind;
  }
`;

/** Fragment shader cutting crisp ink dash-dot province lines, dashed region lines, and bold holder borders. */
export const BORDER_FRAG = /* glsl */ `
  uniform float uPxPerTile;
  uniform float uHalfWidthPx;
  uniform float uProvAlpha;
  uniform float uRegionAlpha;
  uniform float uHolderAlpha;
  uniform float uBordersOn;

  varying float vArc;
  varying float vSide;
  varying float vKind;

  vec3 srgbToLin(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
  }

  void main() {
    if (uBordersOn < 0.5) {
      discard;
    }
    float lenPx = vArc * uPxPerTile;
    float alpha = 0.0;
    vec3 inkCol = srgbToLin(vec3(0.18, 0.12, 0.08));
    float widthBoost = 1.0;

    if (vKind > 1.5) {
      alpha = uHolderAlpha;
      inkCol = srgbToLin(vec3(0.14, 0.09, 0.05));
      widthBoost = 2.25;
    } else if (vKind > 0.5) {
      float period = 9.0 + 4.0 + 1.8 + 4.0;
      float t = mod(lenPx, period);
      bool on = t < 9.0 || (t > 13.0 && t < 14.8);
      if (!on) {
        discard;
      }
      alpha = uProvAlpha;
      widthBoost = 0.90;
    } else {
      float t = mod(lenPx, 9.0 + 5.0);
      if (t >= 9.0) {
        discard;
      }
      alpha = uRegionAlpha;
      inkCol = srgbToLin(vec3(0.20, 0.13, 0.08));
      widthBoost = 1.25;
    }

    if (alpha <= 0.005) {
      discard;
    }
    float halfW = uHalfWidthPx * widthBoost;
    float d = abs(vSide) * (halfW + 0.85);
    float edge = clamp(halfW + 0.55 - d, 0.0, 1.0);
    gl_FragColor = vec4(inkCol, alpha * edge);
    #include <colorspace_fragment>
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

/** Soft ringed disc fragment shader for subtle province dots, travelers, and player/abode beacons. */
export const MARKER_FRAG = /* glsl */ `
  uniform float uOpacity;
  uniform float uRingOnly;

  varying vec2 vUv;
  varying vec3 vColor;
  varying float vPulse;

  vec3 srgbToLin(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
  }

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
    vec3 col = mix(srgbToLin(vColor) * (0.9 + 0.14 * vPulse), srgbToLin(vec3(0.14, 0.09, 0.05)), ink * 0.72);
    if (shape <= 0.02 && ink <= 0.02) {
      discard;
    }
    gl_FragColor = vec4(col, clamp((shape + ink * 0.7) * uOpacity, 0.0, 1.0));
    #include <colorspace_fragment>
  }
`;

/** Instanced real v1 painted landmark sprite vertex shader with zoom-responsive screen pixel sizing. */
export const SYMBOL_VERT = /* glsl */ `
  attribute float aAtlasSlot;
  attribute vec2 aPxRange;
  attribute float aMinZoom;
  attribute float aOpacity;

  uniform float uPxPerTile;
  uniform float uWorldScale;
  uniform float uAtlasGrid;

  varying vec2 vAtlasUv;
  varying float vAlpha;
  varying vec2 vLocalUv;

  void main() {
    vLocalUv = uv;
    float zoomFade = smoothstep(aMinZoom - 0.45, aMinZoom + 0.65, uPxPerTile);
    vAlpha = aOpacity * zoomFade;

    float zoomT = smoothstep(2.0, 10.0, uPxPerTile);
    float pxSide = mix(aPxRange.x, aPxRange.y, zoomT);
    float worldSide = (pxSide / max(uPxPerTile, 0.4)) * uWorldScale;

    float col = mod(aAtlasSlot, uAtlasGrid);
    float row = floor(aAtlasSlot / uAtlasGrid);
    float cell = 1.0 / uAtlasGrid;
    float gutter = cell * 0.015;
    vec2 cellMin = vec2(col * cell + gutter, 1.0 - (row + 1.0) * cell + gutter);
    vec2 cellMax = vec2((col + 1.0) * cell - gutter, 1.0 - row * cell - gutter);
    vAtlasUv = mix(cellMin, cellMax, uv);

    // Anchor painted citadel/palace silhouette at bottom-center slightly above the ground tile.
    vec3 localPos = vec3((uv.x - 0.5) * worldSide, (uv.y - 0.14) * worldSide, 0.0);
    vec4 worldPos = modelMatrix * instanceMatrix * vec4(localPos, 1.0);
    gl_Position = projectionMatrix * viewMatrix * worldPos;
  }
`;

/** Fragment shader rendering crisp hand-painted RGBA monument sprites with grounded ink shadow. */
export const SYMBOL_FRAG = /* glsl */ `
  uniform sampler2D uAtlasTex;
  uniform float uHasAtlas;

  varying vec2 vAtlasUv;
  varying float vAlpha;
  varying vec2 vLocalUv;

  void main() {
    if (uHasAtlas < 0.5 || vAlpha <= 0.01) {
      discard;
    }
    vec4 tex = texture2D(uAtlasTex, vAtlasUv);
    // Subtle dark-ink ground contact oval underneath the monument plinth.
    vec2 sc = (vLocalUv - vec2(0.5, 0.14)) * vec2(2.6, 8.2);
    float shadow = exp(-dot(sc, sc) * 1.9) * 0.34;
    vec3 col = mix(vec3(0.03, 0.018, 0.010), tex.rgb, tex.a);
    float alpha = max(tex.a, shadow) * vAlpha;
    if (alpha <= 0.015) {
      discard;
    }
    gl_FragColor = vec4(col, clamp(alpha, 0.0, 1.0));
    #include <colorspace_fragment>
  }
`;
