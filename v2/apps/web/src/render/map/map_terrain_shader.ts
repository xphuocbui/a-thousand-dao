/**
 * Song ink-wash terrain shader for the campaign map: painted land, sea, political tint, rivers, snow,
 * and the flowing Linh Khí veins ported from v1 `src/ui/map/canvas_map_terrain.gdshader`.
 */

/**
 * Terrain vertex shader. Tile UVs (`y=0` top) come from the world position, so the continent quad and
 * every painted chunk quad run the same program and line up exactly.
 * Fixed clip-space Z ordering (`uIsChunk > 0.5 ? 0.2 : 0.6`) gives hardware Early-Z rejection of
 * base-terrain pixels covered by `paper_hi` chunks with zero world-Z perspective parallax.
 */
export const TERRAIN_VERT = /* glsl */ `
  uniform vec2 uGridSize;
  uniform float uWorldScale;
  uniform float uIsChunk;
  varying vec2 vTileUv;

  void main() {
    vec4 world = modelMatrix * vec4(position, 1.0);
    vec2 uvUp = world.xy / (uGridSize * uWorldScale) + 0.5;
    vTileUv = vec2(uvUp.x, 1.0 - uvUp.y);
    vec4 clipPos = projectionMatrix * viewMatrix * world;
    clipPos.z = (uIsChunk > 0.5 ? 0.2 : 0.6) * clipPos.w;
    gl_Position = clipPos;
  }
`;

/**
 * Luminous Song ink-wash terrain & edge-to-edge sea shader:
 * - Preserves v1's luminous Song pastel parchment continent and soft ink-wash blue-grey ocean
 * - Consumes `continent_11_grid.bin`, `continent_11_qi.bin`, and `assets/map/terrain/*` textures
 *   for connected rivers, subtle baked relief hillshade, drifting cloud shadows, alpine snow
 *   hatching, terrain-integrated Linh Khí veins, trade roads, and danger aura
 * - Painted `paper_hi` chunks replace only the land painting (`uLandTex`, `uLandAlpha`); tint, rivers,
 *   qi, sea, and highlights are computed over them, so the living map stays visible at every zoom
 */
export const TERRAIN_FRAG = /* glsl */ `
  uniform sampler2D uFarTex;
  uniform sampler2D uLandTex;
  uniform sampler2D uNoiseTex;
  uniform sampler2D uSeaRippleTex;
  uniform sampler2D uIdTex;
  uniform sampler2D uCoastTex;
  uniform sampler2D uCoastFineTex;
  uniform sampler2D uElevSignedTex;
  uniform sampler2D uPaletteTex;
  uniform sampler2D uBorderAccentTex;
  uniform sampler2D uQiColorTex;
  uniform sampler2D uQiFlowTex;
  uniform sampler2D uElevRoadTempTex;
  uniform sampler2D uRiverTex;
  uniform sampler2D uReliefTex;
  uniform float uIsChunk;
  uniform float uLandAlpha;
  uniform vec4 uLandRect;
  uniform float uHasIdGrid;
  uniform float uHasCoastTex;
  uniform float uHasCoastFine;
  uniform float uHasElevSigned;
  uniform float uHasTerrainExtra;
  uniform float uHasSeaRippleTex;
  uniform float uHasBorderAccent;
  uniform float uLandDesatAlpha;
  uniform float uPxPerTile;
  uniform float uTime;
  uniform float uReducedMotion;
  uniform float uColorblind;
  uniform float uSnowShiftC;
  uniform float uNearTintFloor;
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
    vec3 x = max(c, vec3(0.0));
    return mix(x / 12.92, pow((x + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), x));
  }

  vec3 linToSrgb(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    return mix(x * 12.92, 1.055 * pow(max(x, vec3(1e-6)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), x));
  }

  const vec3 LUMA = vec3(0.3, 0.5, 0.2);

  /**
   * Computes domain-warped organic Linh Khi filament noise once so both land veins and
   * shallow inland lake/estuary shimmer share identical flowing filaments.
   */
  void sampleQiFilaments(vec2 t, vec4 qiFlow, float clock, out float fRibbon, out float fThread, out float mistN, out float filaments) {
    vec2 vLow = vec2(0.055, 0.018);
    vec2 vMid = vec2(0.022, -0.045);
    vec2 vHigh = vec2(0.015, -0.072);
    vec2 driftDir = qiFlow.b < 0.5 ? mix(vLow, vMid, qiFlow.b * 2.0) : mix(vMid, vHigh, (qiFlow.b - 0.5) * 2.0);
    vec2 driftSlow = driftDir * (clock * 0.45);
    vec2 driftMain = driftDir * clock;
    vec2 driftFine = driftDir * (clock * 1.55) + vec2(0.37, 0.71);

    vec2 warp = texture2D(uNoiseTex, t * 0.030 + driftSlow).rg * 2.0 - 1.0;
    float n1 = texture2D(uNoiseTex, t * 0.062 + warp * 0.58 + driftMain).r;
    float n2 = texture2D(uNoiseTex, t * 0.145 - warp * 0.44 + driftFine).g;
    mistN = texture2D(uNoiseTex, t * 0.040 + warp * 0.36 + driftSlow * 0.75).b;

    float r1 = clamp(1.0 - abs(n1 * 2.0 - 1.0), 0.0, 1.0);
    float r2 = clamp(1.0 - abs(n2 * 2.0 - 1.0), 0.0, 1.0);
    float zoomNear = smoothstep(4.8, 10.5, uPxPerTile);

    // A broad luminous stream with a crisp inner thread; qiFlow.a sharpens both per element.
    float r1Safe = max(r1, 1e-6);
    float r2Safe = max(r2, 1e-6);
    fRibbon = clamp(pow(r1Safe, mix(2.2, 3.0, qiFlow.a)) * 0.78 + pow(r2Safe, mix(2.8, 3.8, qiFlow.a)) * (0.20 + 0.30 * zoomNear), 0.0, 1.0);
    fThread = clamp(pow(r1Safe, mix(4.8, 6.8, qiFlow.a)) * 0.85 + pow(r2Safe, mix(5.2, 7.2, qiFlow.a)) * (0.25 + 0.45 * zoomNear), 0.0, 1.0);
    filaments = clamp(fRibbon * 0.55 + fThread * 0.65, 0.0, 1.0);
  }

  /**
   * Terrain-integrated Linh Khi flow: v1 canvas_map_terrain.gdshader lines 183-243, in display (sRGB)
   * colour like v1. t = tile position, e = elevation in metres, rl = relief shade and slope, rv = river line.
   */
  vec3 applyQiFlow(vec3 land, float e, vec2 rl, float rv, vec3 qiCol, float qiStr, vec4 qiFlow, float fRibbon, float fThread, float mistN) {
    // 1. Ink-line preservation: inked ridges, pine outlines, and cliff hatching stay crisp on top.
    float inkPreserve = smoothstep(0.12, 0.42, dot(land, LUMA));

    // 2. Elevation, slope, hillshade, and river occlusion.
    float steepness = rl.g;
    float sunSlope = clamp((rl.r - 0.36) / 0.22, 0.0, 1.0);
    float valleyMask = (1.0 - smoothstep(380.0, 1550.0, e)) * (1.0 - smoothstep(0.22, 0.65, steepness));
    float ridgeMask = clamp(smoothstep(240.0, 1350.0, e) * 0.68 + smoothstep(0.14, 0.56, steepness) * 0.58, 0.0, 1.0);
    float riverAffinity = smoothstep(0.12, 0.52, rv) * qiFlow.r;
    float topoMask = clamp(mix(0.46 + 0.54 * valleyMask, 0.42 + 0.58 * ridgeMask, qiFlow.g) + riverAffinity * 0.42, 0.0, 1.25);

    float zoomNear = smoothstep(4.8, 10.5, uPxPerTile);
    float zoomEnv = mix(0.88, 1.0, zoomNear);

    vec3 qSat = clamp(mix(vec3(dot(qiCol, LUMA)), qiCol, 1.75), 0.0, 1.0);
    vec3 qiPigment = qSat * mix(vec3(0.76), vec3(0.95), qSat);
    vec3 qiCore = mix(qiCol, vec3(1.0), 0.48);

    // Layer A: a restrained ground glow inside sunlit slopes and valleys.
    float groundGlow = qiStr * inkPreserve * (0.03 + 0.05 * sunSlope) * clamp(topoMask, 0.35, 1.0) * zoomEnv;
    land = mix(land, mix(land * 0.50 + qiPigment * 0.60, qiCol, 0.35), clamp(groundGlow, 0.0, 0.075));

    // Layer B: valley mist (mist elements in low valleys only; peaks stand clear above it).
    float valleyMist = qiStr * inkPreserve * qiFlow.r * valleyMask * smoothstep(0.26, 0.76, mistN) * (0.11 + 0.05 * riverAffinity);
    land = mix(land, mix(qiCol, vec3(0.95, 0.98, 0.97), 0.36), clamp(valleyMist, 0.0, 0.13));

    // Layer C: the flowing under-veins.
    float veinTopo = 0.42 + 0.58 * clamp(topoMask, 0.0, 1.15);
    float ribbonA = qiStr * inkPreserve * fRibbon * veinTopo * zoomEnv;
    float threadA = qiStr * inkPreserve * fThread * veinTopo * zoomEnv;
    land = mix(land, mix(qiPigment, qiCol, 0.48), clamp(ribbonA * 0.18, 0.0, 0.18));
    land = mix(land, qiCore, clamp(threadA * 0.24, 0.0, 0.24));
    return land + qiCore * clamp(threadA * 0.07, 0.0, 0.07);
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

  vec3 sampleSeaRipple(vec2 uv) {
    vec3 a = texture2D(uSeaRippleTex, uv).rgb;
    vec2 r = vec2(uv.x * 0.8 - uv.y * 0.6, uv.x * 0.6 + uv.y * 0.8) * 0.37 + 0.31;
    vec3 b = texture2D(uSeaRippleTex, r).rgb;
    return mix(a, b, 0.35);
  }

  vec3 computePaperSeaSrgb(vec2 tileUv, float seaDistTiles, float elevM, float animClock) {
    // Exact v1 ui_hud.json bathymetry stops in display sRGB: shallow/mid/deep.
    vec3 shallowSrgb = vec3(0.812, 0.878, 0.867);
    vec3 midSrgb     = vec3(0.706, 0.804, 0.824);
    vec3 deepSrgb    = vec3(0.576, 0.698, 0.753);

    vec2 tilePos = tileUv * uGridSize;
    float depth = max(0.0, -elevM);
    float shelfT = smoothstep(80.0, 4000.0, depth);
    vec3 water = mix(midSrgb, deepSrgb, shelfT);

    if (uHasSeaRippleTex > 0.5) {
      // Exact v1 canvas_map_terrain.gdshader dual-layer drifting slice-18 ocean ripple + paper grain.
      vec2 uv = tilePos / 6.0;
      vec2 drift = vec2(animClock * 0.004, animClock * 0.0025);
      vec3 rip1 = sampleSeaRipple(uv * 1.7 + drift);
      vec3 rip2 = sampleSeaRipple(uv * 1.3 - drift * 1.3 + vec2(0.37, 0.71));
      vec3 rip = mix(rip1, rip2, 0.5);
      float ripL = dot(rip, vec3(0.33)) / 0.2376;
      water *= 1.0 + (ripL - 1.0) * 0.22;
      if (uPxPerTile > 12.0) {
        float gl = texture2D(uNoiseTex, tilePos * 1.6 + vec2(animClock * 0.05, -animClock * 0.033)).g
                 * texture2D(uNoiseTex, tilePos * 1.1 - vec2(animClock * 0.028, animClock * 0.041) + vec2(0.31, 0.67)).r;
        water += vec3(smoothstep(0.46, 0.56, gl) * 0.06 * smoothstep(0.1, 0.6, seaDistTiles) * smoothstep(12.0, 22.0, uPxPerTile));
      }
      vec2 nz2 = texture2D(uNoiseTex, tilePos * 0.43 + vec2(0.53, 0.29)).rg * 2.0 - 1.0;
      water *= 1.0 + (nz2.x * 0.5) * 0.08;
      water = mix(water, shallowSrgb, (1.0 - smoothstep(0.0, 0.35, seaDistTiles)) * 0.6);
    } else {
      // Synchronous frame-0 procedural fallback until sea_ripple_18.webp finishes loading.
      float nBroad = fbmSea(tilePos * 0.032 + vec2(animClock * 0.008, -animClock * 0.005));
      float nMottle = valueNoise(tilePos * 0.14 - vec2(animClock * 0.010, animClock * 0.006));
      float nGrain = valueNoise(tilePos * 0.88 + vec2(0.53, 0.29));
      float nFine = hash21(floor(tilePos * 0.85));
      float rippleWave = sin(tilePos.x * 0.34 + nBroad * 5.8 + animClock * 0.28)
                       * cos(tilePos.y * 0.42 + nMottle * 4.2 - animClock * 0.20);
      water *= 1.0 + (nBroad - 0.5) * 0.11 + (nMottle - 0.5) * 0.10 + rippleWave * 0.038;
      water *= 1.0 + ((nGrain * 0.55 + nFine * 0.45) - 0.5) * 0.13;
      water = mix(water, shallowSrgb, 0.6 * (1.0 - smoothstep(0.0, 0.35, seaDistTiles)));
    }
    return clamp(water, 0.0, 1.0);
  }

  void main() {
    float animClock = uReducedMotion > 0.5 ? 0.0 : uTime;
    bool insideGrid = vTileUv.x >= 0.0 && vTileUv.x <= 1.0 && vTileUv.y >= 0.0 && vTileUv.y <= 1.0;
    vec2 clampTileUv = clamp(vTileUv, 0.0, 1.0);
    vec2 sampleUv = vec2(clampTileUv.x, 1.0 - clampTileUv.y);
    vec2 tilePos = clampTileUv * uGridSize;

    vec2 outsideUv = max(vec2(0.0) - vTileUv, vec2(0.0)) + max(vTileUv - vec2(1.0), vec2(0.0));
    float outsideDistTiles = length(outsideUv * uGridSize);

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

    // Guard sea synthesis: skip all sea texture/fBm fetches on opaque inland pixels.
    bool needSea = !insideGrid || waterCov > 0.001 || uHasIdGrid <= 0.5;
    vec3 seaSrgb = needSea ? computePaperSeaSrgb(vTileUv, seaDistTiles, elevM, animClock) : vec3(0.0);
    vec3 outSrgb = seaSrgb;

    if (insideGrid) {
      float nearWeight = smoothstep(5.8, 8.8, uPxPerTile);
      vec3 paintedSrgb = vec3(0.0);
      bool needLandPaint = waterCov < 0.995 || uHasIdGrid <= 0.5;
      if (needLandPaint) {
        // Negative mip LOD bias + clamped contrast-adaptive sharpening keeps fit-zoom hills crisp
        // without touching sea, fading smoothly out as paper_hi chunks take over.
        float farLodBias = mix(-0.85, -0.25, nearWeight);
        vec3 paintedCol = texture2D(uFarTex, sampleUv, farLodBias).rgb;
        float sharpMix = (1.0 - nearWeight) * 0.42;
        if (sharpMix > 0.01 && waterCov < 0.995) {
          vec2 pxUv = 0.75 / (uGridSize * max(uPxPerTile, 0.5));
          vec3 pL = texture2D(uFarTex, sampleUv + vec2(-pxUv.x, 0.0), farLodBias).rgb;
          vec3 pR = texture2D(uFarTex, sampleUv + vec2( pxUv.x, 0.0), farLodBias).rgb;
          vec3 pU = texture2D(uFarTex, sampleUv + vec2(0.0, -pxUv.y), farLodBias).rgb;
          vec3 pD = texture2D(uFarTex, sampleUv + vec2(0.0,  pxUv.y), farLodBias).rgb;
          vec3 detail = paintedCol - (pL + pR + pU + pD) * 0.25;
          vec3 loN = min(paintedCol, min(min(pL, pR), min(pU, pD)));
          vec3 hiN = max(paintedCol, max(max(pL, pR), max(pU, pD)));
          paintedCol = clamp(paintedCol + detail * sharpMix, loN * 0.88, min(vec3(1.0), hiN * 1.08));
        }
        if (uIsChunk > 0.5) {
          vec2 landUv = (tilePos - uLandRect.xy) * uLandRect.zw;
          paintedCol = mix(paintedCol, texture2D(uLandTex, vec2(landUv.x, 1.0 - landUv.y)).rgb, uLandAlpha);
        }
        paintedSrgb = linToSrgb(paintedCol);
      }

      vec4 qiC = vec4(0.0);
      vec4 qiF = vec4(0.0);
      float fRibbon = 0.0;
      float fThread = 0.0;
      float mistN = 0.0;
      float qiFilaments = 0.0;
      float qiStr = 0.0;
      if (uHasTerrainExtra > 0.5 && uQiStrength > 0.004) {
        qiC = texture2D(uQiColorTex, clampTileUv);
        qiStr = qiC.a * uQiStrength;
        if (qiStr > 0.004) {
          qiF = texture2D(uQiFlowTex, clampTileUv);
          bool needShallowWaterQi = waterCov > 0.001 && qiF.r > 0.25 && coastD < 3.6;
          if (waterCov < 0.995 || needShallowWaterQi) {
            sampleQiFilaments(tilePos, qiF, animClock, fRibbon, fThread, mistN, qiFilaments);
          }
        }
      }

      if (uHasIdGrid > 0.5) {
        if (waterCov < 0.995) {
          float provId = decodeId(clampTileUv);
          vec2 stepUv = 1.0 / uGridSize;

          // Guarded neighbor decode: only sample cardinal/diagonal neighbors on coast fringe where provId == 0.
          if (provId < 0.5) {
            float nId = decodeId(clampTileUv + vec2(-stepUv.x, 0.0));
            if (nId <= 0.5) nId = decodeId(clampTileUv + vec2( stepUv.x, 0.0));
            if (nId <= 0.5) nId = decodeId(clampTileUv + vec2(0.0, -stepUv.y));
            if (nId <= 0.5) nId = decodeId(clampTileUv + vec2(0.0,  stepUv.y));
            if (nId <= 0.5) nId = decodeId(clampTileUv + vec2(-stepUv.x, -stepUv.y));
            if (nId <= 0.5) nId = decodeId(clampTileUv + vec2( stepUv.x, -stepUv.y));
            if (nId <= 0.5) nId = decodeId(clampTileUv + vec2(-stepUv.x,  stepUv.y));
            if (nId <= 0.5) nId = decodeId(clampTileUv + vec2( stepUv.x,  stepUv.y));
            if (nId > 0.5) provId = nId;
          }

          // Unified display-sRGB land pipeline (single linToSrgb above, single srgbToLin at output).
          vec3 landSrgb = paintedSrgb;
          float luma = dot(landSrgb, vec3(0.299, 0.587, 0.114));
          float inkPreserve = smoothstep(0.06, 0.34, luma);

          float rv = 0.0;
          vec3 rl = vec3(0.5, 0.0, 0.5);
          vec4 ert = vec4(0.15, 0.0, 0.5, 0.0);
          if (uHasTerrainExtra > 0.5) {
            if (uRiverStrength > 0.005 || qiStr > 0.004) {
              rv = texture2D(uRiverTex, clampTileUv).r;
            }
            if (uReliefStrength > 0.005 || qiStr > 0.004) {
              rl = texture2D(uReliefTex, clampTileUv).rgb;
            }
            ert = texture2D(uElevRoadTempTex, clampTileUv);

            if (uReliefStrength > 0.005) {
              float shade = clamp(rl.r * 2.0, 0.72, 1.24);
              landSrgb = clamp(landSrgb * mix(1.0, shade, uReliefStrength), 0.0, 1.0);
            }

            if (uElevTint > 0.005) {
              vec3 lowCol = vec3(0.52, 0.68, 0.44);
              vec3 midElev = vec3(0.76, 0.72, 0.54);
              vec3 highCol = vec3(0.64, 0.58, 0.52);
              vec3 elevCol = ert.r < 0.45
                ? mix(lowCol, midElev, ert.r / 0.45)
                : mix(midElev, highCol, clamp((ert.r - 0.45) / 0.45, 0.0, 1.0));
              landSrgb = mix(landSrgb, elevCol, uElevTint * inkPreserve);
            }
          }

          // Year-round alpine snow line & blue-ink hatching (guarded so warm tiles skip both noise fetches).
          if (uHasTerrainExtra > 0.5) {
            float baseTc = ert.b * 127.5 - 50.0 + uSnowShiftC;
            if (baseTc < 3.0) {
              vec2 nzSnow = texture2D(uNoiseTex, tilePos * 0.07).rg * 2.0 - 1.0;
              vec2 nzSnowFine = texture2D(uNoiseTex, tilePos * 0.43 + vec2(0.53, 0.29)).rg * 2.0 - 1.0;
              float tc = baseTc + (nzSnow.x * 0.8 + nzSnowFine.y * 0.4) * 1.2;
              float sn = (1.0 - smoothstep(-2.5, 1.5, tc)) * 0.78;
              if (sn > 0.001) {
                float hatch = smoothstep(0.82, 0.95, sin((tilePos.x * 0.9 + tilePos.y * 0.5) * 18.0 + nzSnowFine.x * 2.0) * 0.5 + 0.5);
                vec3 snowTint = mix(vec3(0.949, 0.945, 0.925), vec3(0.549, 0.659, 0.769), hatch * 0.35) * (0.96 + 0.08 * nzSnowFine.y);
                landSrgb = mix(landSrgb, snowTint, sn);
              }
            }
          } else if (uSnowShiftC < -2.0) {
            vec2 nzSnowFine = texture2D(uNoiseTex, tilePos * 0.43 + vec2(0.53, 0.29)).rg * 2.0 - 1.0;
            float snowMask = smoothstep(0.30, 0.72, luma) * 0.26;
            float hatch = smoothstep(0.82, 0.95, sin((tilePos.x * 0.9 + tilePos.y * 0.5) * 18.0 + nzSnowFine.x * 2.0) * 0.5 + 0.5);
            vec3 snowTint = mix(vec3(0.949, 0.945, 0.925), vec3(0.549, 0.659, 0.769), hatch * 0.35);
            landSrgb = mix(landSrgb, snowTint, snowMask * inkPreserve);
          }

          // Crisp rivers matching v1 (0.302,0.478,0.596, strength 0.9, flow shimmer 0.6, river_cut 0.38).
          if (uHasTerrainExtra > 0.5 && uRiverStrength > 0.005) {
            float riverMask = smoothstep(0.38, 0.56, rv) * uRiverStrength;
            if (riverMask > 0.001) {
              float flow = texture2D(uNoiseTex, tilePos * 0.55 + vec2(animClock * 0.045, animClock * 0.03)).r - 0.5;
              vec3 riverColSrgb = vec3(0.302, 0.478, 0.596) * (1.0 + flow * 0.5 * 0.6);
              landSrgb = mix(landSrgb, riverColSrgb, clamp(riverMask, 0.0, 1.0));
            }
          }

          if (qiStr > 0.004) {
            landSrgb = applyQiFlow(landSrgb, elevM, rl.rg, rv, qiC.rgb, qiStr, qiF, fRibbon, fThread, mistN);
          }

          // v1 analytical lens land-only sepia-slate veil (single pass without double-darkening pre-multiply).
          if (uLandDesatAlpha > 0.005 && provId > 0.5) {
            landSrgb = mix(landSrgb, vec3(0.2275, 0.2078, 0.1843), clamp(uLandDesatAlpha, 0.0, 0.85));
          }

          // Flat sRGB political/analytical tint blend matching v1 (political fades at near zoom; analytical stays solid).
          if (provId > 0.5) {
            vec4 tint = texture2D(uPaletteTex, vec2((provId + 0.5) / uPaletteWidth, 0.5));
            if (tint.a > 0.001) {
              float flatA = tint.a * mix(1.0, uNearTintFloor, nearWeight);
              landSrgb = mix(landSrgb, linToSrgb(tint.rgb), flatA);
            }
          }

          // Per-province analytical accent outlines (4-neighbor decode guarded strictly behind acc.a > 0.01).
          if (uHasBorderAccent > 0.5 && provId > 0.5) {
            vec4 acc = texture2D(uBorderAccentTex, vec2((provId + 0.5) / uPaletteWidth, 0.5));
            if (acc.a > 0.01) {
              float idL = decodeId(clampTileUv + vec2(-stepUv.x, 0.0));
              float idR = decodeId(clampTileUv + vec2( stepUv.x, 0.0));
              float idU = decodeId(clampTileUv + vec2(0.0, -stepUv.y));
              float idD = decodeId(clampTileUv + vec2(0.0,  stepUv.y));
              vec2 f = fract(tilePos);
              float edgePx = 1e4;
              if (abs(idL - provId) > 0.5) edgePx = min(edgePx, f.x * uPxPerTile);
              if (abs(idR - provId) > 0.5) edgePx = min(edgePx, (1.0 - f.x) * uPxPerTile);
              if (abs(idU - provId) > 0.5) edgePx = min(edgePx, f.y * uPxPerTile);
              if (abs(idD - provId) > 0.5) edgePx = min(edgePx, (1.0 - f.y) * uPxPerTile);
              if (coastD > -2.5) edgePx = min(edgePx, max(0.0, -coastD) * uPxPerTile);
              float inkRing = 1.0 - smoothstep(1.8, 3.2, edgePx);
              float colRing = 1.0 - smoothstep(1.0, 2.2, edgePx);
              landSrgb = mix(landSrgb, vec3(0.12, 0.08, 0.05), inkRing * acc.a * 0.72);
              landSrgb = mix(landSrgb, acc.rgb, colRing * acc.a);
            }
          }

          if (uHasTerrainExtra > 0.5 && uRoadOverlay > 0.005 && ert.g > 0.12) {
            float roadMask = smoothstep(0.15, 0.40, ert.g) * uRoadOverlay;
            vec3 roadColSrgb = uColorblind > 0.5 ? vec3(0.902, 0.624, 0.000) : vec3(0.831, 0.482, 0.165);
            landSrgb = mix(landSrgb, roadColSrgb, roadMask * 0.65);
          }

          if (uHasTerrainExtra > 0.5 && uDangerOverlay > 0.005 && ert.a > 0.18) {
            // Curve keeps safe tier-1 land (0.169) clean while lifting tier-2 legibility and tier 5 vs 6 separation.
            float danMask = pow(max(smoothstep(0.18, 0.98, ert.a), 1e-6), 0.72) * uDangerOverlay * inkPreserve;
            vec3 danColSrgb = uColorblind > 0.5 ? vec3(0.835, 0.369, 0.000) : vec3(0.651, 0.149, 0.149);
            landSrgb = mix(landSrgb, danColSrgb, danMask * 0.52);
          }

          outSrgb = waterCov > 0.001 ? mix(landSrgb, seaSrgb, waterCov) : landSrgb;
        }
        // Maritime trade lanes (ROAD == 3) lie exclusively on MAIN == 18 ocean tiles.
        if (uHasTerrainExtra > 0.5 && uRoadOverlay > 0.005 && waterCov > 0.001) {
          float seaRoad = texture2D(uElevRoadTempTex, clampTileUv).g;
          float laneMask = smoothstep(0.70, 0.92, seaRoad) * waterCov * uRoadOverlay;
          if (laneMask > 0.001) {
            vec3 seaLaneSrgb = uColorblind > 0.5 ? vec3(0.902, 0.624, 0.000) : vec3(0.86, 0.64, 0.24);
            outSrgb = mix(outSrgb, seaLaneSrgb, laneMask * 0.68);
          }
        }
        // Water/Wood shimmer on shallow lakes and estuaries beside rich shores (none on the deep sea).
        if (waterCov > 0.001 && qiStr > 0.004 && qiF.r > 0.25) {
          float lakeMask = (1.0 - smoothstep(0.5, 3.6, coastD)) * (1.0 - smoothstep(15.0, 140.0, max(0.0, -elevM)));
          float shimmer = clamp(qiStr * qiF.r * lakeMask * (0.16 + 0.55 * qiFilaments) * 0.24, 0.0, 0.22);
          outSrgb = mix(outSrgb, mix(qiC.rgb, vec3(1.0), 0.30), shimmer * waterCov);
        }
      } else {
        outSrgb = mix(outSrgb, paintedSrgb, 0.55);
      }
    }

    // Single smooth anti-aliased v1 coastline ink line (0.85 strength, 0.045 tiles, crisp ~1 px hairline).
    if (insideGrid) {
      float inkHalfW = max(0.045, 0.38 / max(uPxPerTile, 0.25));
      float coastInk = 0.85 * (1.0 - smoothstep(0.0, inkHalfW, abs(coastD)));
      if (coastInk > 0.001) {
        outSrgb = mix(outSrgb, vec3(0.22, 0.16, 0.10), coastInk);
      }
    }

    // Drifting cloud shadows across land & sea matching v1 (scale 0.018, wind [0.55, 0.12], cover 0.56).
    // Sample unclamped tile coords so outer ocean margins never stretch border cloud streaks.
    if (uCloudShadow > 0.001) {
      vec2 cw = (vTileUv * uGridSize) * 0.018 + vec2(0.55, 0.12) * 0.018 * animClock;
      float cl = texture2D(uNoiseTex, cw).r * 0.65 + texture2D(uNoiseTex, cw * 2.3 + vec2(0.41, 0.79)).g * 0.35;
      float shade = 1.0 - smoothstep(0.56, 0.74, cl) * uCloudShadow;
      outSrgb *= shade;
    }

    gl_FragColor = vec4(srgbToLin(clamp(outSrgb, 0.0, 1.0)), 1.0);
    #include <colorspace_fragment>
  }
`;
