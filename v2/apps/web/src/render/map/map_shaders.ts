/**
 * Pure WebGL/GLSL shaders for the 705-province Song ink-wash campaign atlas.
 * `map_essence_weave` and living-layer shaders live in `./map_essence_weave_shader.ts`.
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
 * - Preserves v1's luminous Song pastel parchment continent and soft ink-wash blue-grey ocean
 * - Consumes `continent_11_grid.bin`, `continent_11_qi.bin`, and `assets/map/terrain/*` textures
 *   for connected rivers, subtle baked relief hillshade, drifting cloud shadows, alpine snow
 *   hatching, terrain-integrated Linh Khí veins, trade roads, and danger aura
 */
export const TERRAIN_FRAG = /* glsl */ `
  uniform sampler2D uFallbackTex;
  uniform sampler2D uFarTex;
  uniform sampler2D uNearTex;
  uniform sampler2D uIdTex;
  uniform sampler2D uCoastTex;
  uniform sampler2D uCoastFineTex;
  uniform sampler2D uElevSignedTex;
  uniform sampler2D uPaletteTex;
  uniform sampler2D uQiColorTex;
  uniform sampler2D uQiFlowTex;
  uniform sampler2D uElevRoadTempTex;
  uniform sampler2D uRiverTex;
  uniform sampler2D uReliefTex;
  uniform float uHasFarTex;
  uniform float uHasNearTex;
  uniform float uHasIdGrid;
  uniform float uHasCoastTex;
  uniform float uHasCoastFine;
  uniform float uHasElevSigned;
  uniform float uHasTerrainExtra;
  uniform float uBordersOn;
  uniform float uPxPerTile;
  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uHoverProvId;
  uniform float uSelectedProvId;
  uniform float uSeasonSnow;
  uniform float uQiStrength;
  uniform float uReliefStrength;
  uniform float uRiverStrength;
  uniform float uRoadOverlay;
  uniform float uDangerOverlay;
  uniform float uElevTint;
  uniform float uCloudShadow;
  uniform vec2 uGridSize;
  uniform float uPaletteWidth;

  varying vec2 vTileUv;

  vec3 srgbToLin(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
  }

  vec3 linToSrgb(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2));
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

  vec3 computePaperSea(vec2 tileUv, float seaDistTiles, float elevM, float animClock) {
    // Exact v1 ui_hud.json bathymetry stops: rgb(207,224,221) -> rgb(180,205,210) -> rgb(147,178,192).
    vec3 shallowCol = srgbToLin(vec3(0.812, 0.878, 0.867));
    vec3 midCol     = srgbToLin(vec3(0.706, 0.804, 0.824));
    vec3 deepCol    = srgbToLin(vec3(0.576, 0.698, 0.753));

    vec2 tilePos = tileUv * uGridSize;
    float depth = max(0.0, -elevM);
    float shelfT = smoothstep(80.0, 4000.0, depth);
    vec3 sea = mix(midCol, deepCol, shelfT);

    // Rich mottled Song parchment ocean wash & stipple (matches v1 01_map.png ocean std/grain).
    float nBroad = fbmSea(tilePos * 0.032 + vec2(animClock * 0.008, -animClock * 0.005));
    float nMottle = valueNoise(tilePos * 0.14 - vec2(animClock * 0.010, animClock * 0.006));
    float nGrain = valueNoise(tilePos * 0.88 + vec2(0.53, 0.29));
    float nFine = hash21(floor(gl_FragCoord.xy * 0.85));
    float rippleWave = sin(tilePos.x * 0.34 + nBroad * 5.8 + animClock * 0.28)
                     * cos(tilePos.y * 0.42 + nMottle * 4.2 - animClock * 0.20);
    sea *= 1.0 + (nBroad - 0.5) * 0.11 + (nMottle - 0.5) * 0.10 + rippleWave * 0.038;
    sea *= 1.0 + ((nGrain * 0.55 + nFine * 0.45) - 0.5) * 0.13;
    sea = mix(sea, shallowCol, 0.6 * (1.0 - smoothstep(0.0, 0.35, seaDistTiles)));

    float glint = smoothstep(0.86, 0.99, rippleWave) * 0.06 * smoothstep(12.0, 22.0, uPxPerTile);
    return sea + srgbToLin(vec3(0.92, 0.95, 0.96)) * glint;
  }

  void main() {
    float animClock = uReducedMotion > 0.5 ? 0.0 : uTime;
    bool insideGrid = vTileUv.x >= 0.0 && vTileUv.x <= 1.0 && vTileUv.y >= 0.0 && vTileUv.y <= 1.0;
    vec2 clampTileUv = clamp(vTileUv, 0.0, 1.0);
    vec2 sampleUv = vec2(clampTileUv.x, 1.0 - clampTileUv.y);
    vec2 tilePos = clampTileUv * uGridSize;

    float outsideDistTiles = length(max(vec2(0.0) - vTileUv, vec2(0.0)) + max(vTileUv - vec2(1.0), vec2(0.0)))
                           * max(uGridSize.x, uGridSize.y);

    // Smooth signed coastline from 2160x1440 coast.bin R16F (+ water, - land, tiles).
    float coastD = outsideDistTiles + 12.0;
    if (insideGrid) {
      if (uHasCoastFine > 0.5) {
        coastD = texture2D(uCoastFineTex, clampTileUv).r;
      } else if (uHasCoastTex > 0.5) {
        float coastVal = texture2D(uCoastTex, clampTileUv).r * 255.0;
        coastD = (coastVal - 127.5) / 8.0;
      }
    }
    float waterCov = insideGrid ? smoothstep(-0.025, 0.025, coastD) : 1.0;
    float seaDistTiles = max(0.0, coastD);
    float elevM = -2400.0;
    if (uHasElevSigned > 0.5) {
      float rawE = texture2D(uElevSignedTex, clampTileUv).r;
      elevM = insideGrid ? rawE : mix(min(rawE, -120.0), -4000.0, smoothstep(0.0, 48.0, outsideDistTiles));
    }

    vec3 seaCol = computePaperSea(vTileUv, seaDistTiles, elevM, animClock);
    vec3 outCol = seaCol;

    if (insideGrid) {
      // Single crisp v1 painted overview layer (map_paper_overview.jpg).
      vec3 fallbackCol = texture2D(uFallbackTex, sampleUv).rgb;
      vec3 farCol = uHasFarTex > 0.5 ? texture2D(uFarTex, sampleUv).rgb : fallbackCol;
      float nearWeight = smoothstep(6.6, 9.6, uPxPerTile);
      vec3 paintedCol = uHasNearTex > 0.5 ? mix(farCol, texture2D(uNearTex, sampleUv).rgb, nearWeight) : farCol;

      if (uHasIdGrid > 0.5) {
        float provId = decodeId(clampTileUv);
        vec2 stepUv = 1.0 / uGridSize;
        float idL = decodeId(clampTileUv + vec2(-stepUv.x, 0.0));
        float idR = decodeId(clampTileUv + vec2(stepUv.x, 0.0));
        float idU = decodeId(clampTileUv + vec2(0.0, -stepUv.y));
        float idD = decodeId(clampTileUv + vec2(0.0, stepUv.y));

        // Fill smooth coast fringe where signed SDF land overlaps a tile with id 0.
        if (provId < 0.5 && waterCov < 0.995) {
          if (idL > 0.5) provId = idL;
          else if (idR > 0.5) provId = idR;
          else if (idU > 0.5) provId = idU;
          else if (idD > 0.5) provId = idD;
          else {
            float idLU = decodeId(clampTileUv + vec2(-stepUv.x, -stepUv.y));
            float idRU = decodeId(clampTileUv + vec2( stepUv.x, -stepUv.y));
            float idLD = decodeId(clampTileUv + vec2(-stepUv.x,  stepUv.y));
            float idRD = decodeId(clampTileUv + vec2( stepUv.x,  stepUv.y));
            if (idLU > 0.5) provId = idLU;
            else if (idRU > 0.5) provId = idRU;
            else if (idLD > 0.5) provId = idLD;
            else if (idRD > 0.5) provId = idRD;
          }
        }

        if (waterCov < 0.995) {
          // Pure painted overview with zero artificial parchment lift (v1 parity).
          vec3 land = paintedCol;
          float luma = dot(land, vec3(0.299, 0.587, 0.114));
          float inkPreserve = smoothstep(0.06, 0.34, luma);

          float rv = 0.0;
          vec3 rl = vec3(0.5, 0.0, 0.5);
          vec4 ert = vec4(0.15, 0.0, 0.5, 0.0);
          vec4 qiC = vec4(0.0);
          vec4 qiF = vec4(0.0);
          if (uHasTerrainExtra > 0.5) {
            rv = texture2D(uRiverTex, clampTileUv).r;
            rl = texture2D(uReliefTex, clampTileUv).rgb;
            ert = texture2D(uElevRoadTempTex, clampTileUv);
            qiC = texture2D(uQiColorTex, clampTileUv);
            qiF = texture2D(uQiFlowTex, clampTileUv);

            if (uReliefStrength > 0.005) {
              float shade = clamp(rl.r * 2.0, 0.72, 1.24);
              land *= mix(1.0, shade, uReliefStrength);
            }

            if (uElevTint > 0.005) {
              vec3 lowCol = srgbToLin(vec3(0.52, 0.68, 0.44));
              vec3 midElev = srgbToLin(vec3(0.76, 0.72, 0.54));
              vec3 highCol = srgbToLin(vec3(0.64, 0.58, 0.52));
              vec3 elevCol = ert.r < 0.45
                ? mix(lowCol, midElev, ert.r / 0.45)
                : mix(midElev, highCol, clamp((ert.r - 0.45) / 0.45, 0.0, 1.0));
              land = mix(land, elevCol, uElevTint * inkPreserve);
            }
          }

          // Flat sRGB political tint blend matching v1 (no luma weighting).
          if (provId > 0.5) {
            vec4 tint = texture2D(uPaletteTex, vec2((provId + 0.5) / uPaletteWidth, 0.5));
            if (tint.a > 0.001) {
              float flatA = tint.a * mix(1.0, 0.45, nearWeight);
              land = srgbToLin(mix(linToSrgb(land), linToSrgb(tint.rgb), flatA));
            }
          }

          // Seasonal alpine snow with delicate blue-ink diagonal hatching (temp.bin + uSeasonSnow).
          if (uSeasonSnow > 0.001) {
            float nzSnow = valueNoise(tilePos * 0.14) * 2.0 - 1.0;
            float tempC = uHasTerrainExtra > 0.5 ? (ert.b * 127.5 - 50.0) : (20.0 - luma * 24.0);
            float snowMask = uHasTerrainExtra > 0.5
              ? (1.0 - smoothstep(-6.0, 3.0, tempC - uSeasonSnow * 8.0 + nzSnow * 1.4)) * uSeasonSnow * 0.72
              : smoothstep(0.30, 0.72, luma) * uSeasonSnow * 0.26;
            float hatch = smoothstep(0.78, 0.94, sin((tilePos.x * 0.9 + tilePos.y * 0.5) * 3.8 + nzSnow * 1.8) * 0.5 + 0.5);
            vec3 snowTint = mix(srgbToLin(vec3(0.94, 0.94, 0.91)), srgbToLin(vec3(0.56, 0.66, 0.78)), hatch * 0.34);
            land = mix(land, snowTint, snowMask * inkPreserve);
          }

          if (uHasTerrainExtra > 0.5 && uRiverStrength > 0.005) {
            float riverMask = smoothstep(0.26, 0.46, rv) * uRiverStrength;
            if (riverMask > 0.004) {
              float flow = valueNoise(tilePos * 0.65 + vec2(animClock * 0.08, animClock * 0.05)) - 0.5;
              vec3 riverCol = srgbToLin(vec3(0.28, 0.52, 0.62)) * (1.0 + flow * 0.28);
              land = mix(land, riverCol, riverMask * 0.78);
            }
          }

          if (uHasTerrainExtra > 0.5 && uRoadOverlay > 0.005 && ert.g > 0.12) {
            float roadMask = smoothstep(0.15, 0.40, ert.g) * uRoadOverlay;
            vec3 roadCol = srgbToLin(vec3(0.78, 0.46, 0.16));
            land = mix(land, roadCol, roadMask * 0.65);
          }

          if (uHasTerrainExtra > 0.5 && uDangerOverlay > 0.005 && qiF.a > 0.05) {
            float danMask = smoothstep(0.08, 0.78, qiF.a) * uDangerOverlay * inkPreserve;
            vec3 danCol = srgbToLin(vec3(0.76, 0.18, 0.14));
            land = mix(land, danCol, danMask * 0.48);
          }

          if (uHasTerrainExtra > 0.5 && uQiStrength > 0.005) {
            float qiAmt = qiC.a * uQiStrength * inkPreserve;
            if (qiAmt > 0.01) {
              // Directional multi-speed Linh Khi advection driven by qi_flow.b (v1 canvas_map_terrain.gdshader port).
              vec2 vLow = vec2(0.065, -0.028);
              vec2 vMid = vec2(0.115, -0.068);
              vec2 vHigh = vec2(0.175, -0.105);
              vec2 driftDir = qiF.b < 0.5
                ? mix(vLow, vMid, qiF.b * 2.0)
                : mix(vMid, vHigh, (qiF.b - 0.5) * 2.0);
              vec2 driftSlow = driftDir * (animClock * 0.45);
              vec2 driftMain = driftDir * (animClock * 1.00);
              vec2 driftFine = driftDir * (animClock * 1.55) + vec2(0.37, 0.71);
              float w0 = valueNoise(tilePos * 0.065 + driftSlow);
              vec2 warp = vec2(w0 - 0.5, valueNoise(tilePos * 0.065 - driftSlow + vec2(5.1, 2.3)) - 0.5) * 2.4;
              float n1 = valueNoise(tilePos * 0.085 + warp * 0.35 - driftMain);
              float n2 = valueNoise(tilePos * 0.19 - warp * 0.25 - driftFine + vec2(3.7, 7.1));
              float r1 = clamp(1.0 - abs(n1 * 2.0 - 1.0), 0.0, 1.0);
              float r2 = clamp(1.0 - abs(n2 * 2.0 - 1.0), 0.0, 1.0);
              float ridge = pow(r1, mix(2.2, 3.0, qiF.a)) * 0.78
                          + pow(r2, mix(2.8, 3.8, qiF.a)) * (0.24 + 0.36 * r1);
              vec3 qLin = srgbToLin(qiC.rgb);
              vec3 qCore = mix(qLin, srgbToLin(vec3(0.98, 0.99, 0.96)), 0.44);
              float valleyMist = qiF.r * smoothstep(0.28, 0.76, n1) * 0.12;
              land = mix(land, qLin, clamp(qiAmt * (0.08 + valleyMist), 0.0, 0.28));
              land = mix(land, qCore, clamp(qiAmt * ridge * 0.42, 0.0, 0.42));
            }
          }

          // Hover & selection highlight ONLY (no permanent per-tile brown grid seam).
          bool isSeam = (abs(idL - provId) > 0.5) || (abs(idR - provId) > 0.5)
                     || (abs(idU - provId) > 0.5) || (abs(idD - provId) > 0.5);
          if (abs(provId - uSelectedProvId) < 0.5 && uSelectedProvId > 0.5) {
            land = mix(land, srgbToLin(vec3(0.96, 0.80, 0.36)), isSeam ? 0.82 : 0.20);
          } else if (abs(provId - uHoverProvId) < 0.5 && uHoverProvId > 0.5) {
            land = mix(land, srgbToLin(vec3(0.95, 0.89, 0.74)), isSeam ? 0.68 : 0.14);
          }

          outCol = mix(land, seaCol, waterCov);
        }
      } else {
        outCol = mix(outCol, paintedCol, 0.55);
      }
    }

    // Single smooth anti-aliased v1 coastline ink line (0.85 strength, 0.045 tiles, min ~1 px).
    if (insideGrid) {
      float inkHalfW = max(0.045, 0.65 / max(uPxPerTile, 0.25));
      float coastInk = 0.85 * (1.0 - smoothstep(0.0, inkHalfW, abs(coastD)));
      outCol = mix(outCol, srgbToLin(vec3(0.22, 0.16, 0.10)), coastInk);
    }

    // Subtle drifting cloud shadows across land & sea (0 in default opening lens).
    if (uCloudShadow > 0.001) {
      vec2 cw = tilePos * 0.016 + vec2(0.42, 0.12) * 0.016 * animClock;
      float cl = valueNoise(cw) * 0.65 + valueNoise(cw * 2.3 + vec2(4.1, 7.9)) * 0.35;
      outCol *= 1.0 - smoothstep(0.58, 0.78, cl) * uCloudShadow;
    }

    gl_FragColor = vec4(clamp(outCol, 0.0, 1.0), 1.0);
    #include <colorspace_fragment>
  }
`;

export { ESSENCE_WEAVE_FRAG, ESSENCE_WEAVE_VERT } from "./map_essence_weave_shader.js";

/** Screen-constant extruded border mesh vertex shader (\`border_mesh.gd\` port). */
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
    // Double holder border spans +/-3.5 px (two ~2 px lines with 3 px clear gap); region/province are 1.4 px.
    float halfW = aKind > 1.5 ? 3.5 : (uHalfWidthPx + 0.85);
    vec4 clipPos = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
    vec2 ndcOffset = (aNormal * aArcSide.y * halfW * 2.0) / max(uViewport, vec2(1.0));
    clipPos.xy += ndcOffset * clipPos.w;
    gl_Position = clipPos;
    vArc = aArcSide.x;
    vSide = aArcSide.y;
    vKind = aKind;
  }
`;

/** Fragment shader rendering v1 double-line Great Sect borders, dashed region lines, and dash-dot province lines. */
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
    // Great Sect double borders stay visible even when Borders toggle is off (v1 map_view.gd parity).
    if (vKind > 1.5) {
      float d = abs(vSide) * 3.5;
      if (d < 1.5) {
        discard;
      }
      float inner = smoothstep(1.45, 1.85, d);
      float outer = 1.0 - smoothstep(3.0, 3.5, d);
      float edge = clamp(inner * outer, 0.0, 1.0);
      if (edge <= 0.01 || uHolderAlpha <= 0.005) {
        discard;
      }
      gl_FragColor = vec4(srgbToLin(vec3(0.15, 0.10, 0.07)), uHolderAlpha * edge);
      #include <colorspace_fragment>
      return;
    }

    if (uBordersOn < 0.5) {
      discard;
    }
    float lenPx = vArc * uPxPerTile;
    float alpha = 0.0;
    vec3 inkCol = srgbToLin(vec3(0.15, 0.10, 0.07));

    if (vKind > 0.5) {
      float period = 9.0 + 4.0 + 1.6 + 4.0;
      float t = mod(lenPx, period);
      bool on = t < 9.0 || (t > 13.0 && t < 14.6);
      if (!on) {
        discard;
      }
      alpha = uProvAlpha;
    } else {
      float t = mod(lenPx, 9.0 + 5.0);
      if (t >= 9.0) {
        discard;
      }
      alpha = uRegionAlpha;
    }

    if (alpha <= 0.005) {
      discard;
    }
    float halfW = uHalfWidthPx;
    float d = abs(vSide) * (halfW + 0.85);
    float edge = clamp(halfW + 0.5 - d, 0.0, 1.0);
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
    float zoomFade = aMinZoom <= 0.001 ? 1.0 : smoothstep(aMinZoom, aMinZoom + 0.45, uPxPerTile);
    vAlpha = aOpacity * zoomFade;

    float zoomT = smoothstep(6.6, 9.6, uPxPerTile);
    float pxSide = mix(aPxRange.x, aPxRange.y, zoomT);
    float worldSide = (pxSide / max(uPxPerTile, 0.4)) * uWorldScale;

    float col = mod(aAtlasSlot, uAtlasGrid);
    float row = floor(aAtlasSlot / uAtlasGrid);
    float cell = 1.0 / uAtlasGrid;
    float gutter = cell * 0.015;
    vec2 cellMin = vec2(col * cell + gutter, 1.0 - (row + 1.0) * cell + gutter);
    vec2 cellMax = vec2((col + 1.0) * cell - gutter, 1.0 - row * cell - gutter);
    vAtlasUv = mix(cellMin, cellMax, uv);

    float anchorY = aMinZoom <= 0.001 ? 0.10 : 0.08;
    vec3 localPos = vec3((uv.x - 0.5) * worldSide, (uv.y - anchorY) * worldSide, 0.0);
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
    vec2 sc = (vLocalUv - vec2(0.5, 0.10)) * vec2(2.6, 8.2);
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
