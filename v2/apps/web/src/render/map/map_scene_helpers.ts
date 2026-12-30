/**
 * Pure helper utilities extracted from `map_scene.ts` to keep the scene controller compact
 * (`<= 600` LOC) while sharing v1 parity constants for seasonal snow, cloud shadows, and
 * right-click context menu dispatch (`W10-09` / `R3_N18 P0-1`).
 */

import * as THREE from "three";
import type { MapPlacePin, MapProvinceCell, MapTravelerCluster } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { buildParchmentFallbackCanvas, type BorderPolyline, type MapStaticData } from "./map_assets.js";
import type { TerrainExtraData } from "./map_binary_data.js";
import { borderKind, type BorderKind } from "./map_border_lines.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MAP_WORLD_SCALE, type MapCameraSnapshot } from "./map_camera.js";
import { defaultRegionSlot } from "./map_labels.js";
import {
  NOISE_TEX_SIZE,
  createNeutralNoisePlaceholderRgba,
  getCachedTerrainNoiseRgba,
} from "./map_noise.js";
import {
  PALETTE_TEX_WIDTH,
  buildGreatSectSlotMaps,
  resolvePoliticalColorSlot,
  type LensShaderParams,
  type MapLensId,
} from "./map_palettes.js";
import type { MapPickResult } from "./province_picker.js";

/** Default v1 `ui_hud.json` cloud shadow darkening (`greybox.terrain_shader.cloud_shadow`). */
export const CLOUD_SHADOW_DEFAULT = 0.13;

/** Exact v1 `ui_hud.json` `greybox.alive.season_temp_shift` (°C offset for Xuân, Hạ, Thu, Đông). */
export const SEASON_TEMP_SHIFT_C = [-1.0, 7.0, 1.0, -7.0] as const;

/** Custom DOM event emitted on map right-click so `MapContextMenu` opens seamlessly. */
export const MAP_CONTEXT_MENU_EVENT = "ttd:map-context-menu";
export { MAP_CONTEXT_REPICK_EVENT, type MapContextRepickDetail } from "./map_input.js";

/** Returns the seasonal temperature shift (°C) keeping alpine peaks snowy outside winter. */
export function seasonSnowShiftC(season: number): number {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  return SEASON_TEMP_SHIFT_C[idx] ?? -1.0;
}

export interface MapContextMenuEvent {
  /** Viewport client X coordinate (matches `MapContextMenu` fixed positioning). */
  readonly x: number;
  /** Viewport client Y coordinate (matches `MapContextMenu` fixed positioning). */
  readonly y: number;
  readonly screenX: number;
  readonly screenY: number;
  readonly tile: readonly [number, number];
  /** Formatted province ID (`"v<id>"`) or `""` over open water. */
  readonly provinceId: string;
  readonly rawProvinceId: number;
  /** Formatted place ID (`"l<id>"`) or `""` when no place is hit. */
  readonly placeId: string;
  /** Place kind (`"great_seat"`, `"city"`, `"ruin"`, ...) when a place is hit. */
  readonly placeKind: string;
  readonly sectId: string;
  /** Representative living traveler ID (`sample_person_id`) or `""`. */
  readonly travelerId: string;
  /** Representative living traveler display name (`sample_name`) or `""`. */
  readonly travelerName: string;
  readonly label: string;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
  readonly playerTile: readonly [number, number] | null;
  readonly abodeTile: readonly [number, number] | null;
}

/** Builds a normalized right-click context menu payload from a map hit-test result. */
export function buildMapContextMenuEvent(
  pick: MapPickResult,
  screenX: number,
  screenY: number,
  clientX: number,
  clientY: number,
  provinceName: string,
  provinceCell: MapProvinceCell | undefined,
  playerTile: readonly [number, number] | null = null,
  abodeTile: readonly [number, number] | null = null,
): MapContextMenuEvent {
  const tile: readonly [number, number] =
    pick.place !== null
      ? [pick.place.tile[0], pick.place.tile[1]]
      : pick.traveler !== null
        ? [pick.traveler.tile[0], pick.traveler.tile[1]]
        : [Math.floor(pick.tileX), Math.floor(pick.tileY)];
  const provinceId = pick.provinceId > 0 ? `v${pick.provinceId}` : "";
  // Strictly anchor `placeId` to an actually clicked place pin; never hijack it from an in-transit traveler (`RC7A-P1-05`).
  const placeId = pick.place !== null ? `l${pick.place.id}` : "";
  const placeKind = pick.place?.kind ?? "";
  const sectId = pick.place?.owner_sect_id ?? provinceCell?.owner_sect_id ?? "";
  const travelerId = pick.traveler?.sample_person_id ?? "";
  const travelerName = pick.traveler?.sample_name ?? "";
  const label =
    pick.place?.name ??
    (pick.traveler !== null && travelerName.length > 0
      ? travelerName
      : pick.provinceId > 0
        ? provinceName
        : `(${tile[0]}, ${tile[1]})`);
  return {
    x: clientX,
    y: clientY,
    screenX,
    screenY,
    tile,
    provinceId,
    rawProvinceId: pick.provinceId,
    placeId,
    placeKind,
    sectId,
    travelerId,
    travelerName,
    label,
    place: pick.place,
    traveler: pick.traveler,
    playerTile,
    abodeTile,
  };
}

/** Emits the global `ttd:map-context-menu` CustomEvent consumed by the shell overlay mount. */
export function dispatchMapContextMenuEvent(detail: MapContextMenuEvent): void {
  if (typeof window === "undefined" || typeof CustomEvent === "undefined") return;
  window.dispatchEvent(new CustomEvent<MapContextMenuEvent>(MAP_CONTEXT_MENU_EVENT, { detail }));
}

/** Creates an unsigned-byte `THREE.DataTexture` owned by `scope`. */
export function makeMapDataTex(
  scope: ResourceScope,
  bytes: Uint8Array,
  w: number,
  h: number,
  format: THREE.PixelFormat,
  filter: THREE.MagnificationTextureFilter,
): THREE.DataTexture {
  const tex = scope.createDataTexture(bytes, w, h, format, THREE.UnsignedByteType);
  tex.magFilter = filter;
  tex.minFilter = filter;
  tex.flipY = false;
  tex.needsUpdate = true;
  return tex;
}

/** Creates a linear-filtered half-float `R16F` `THREE.DataTexture` owned by `scope`. */
export function makeMapHalfFloatTex(
  scope: ResourceScope,
  data: Uint16Array,
  w: number,
  h: number,
): THREE.DataTexture {
  const tex = scope.createDataTexture(data, w, h, THREE.RedFormat, THREE.HalfFloatType);
  tex.magFilter = THREE.LinearFilter;
  tex.minFilter = THREE.LinearFilter;
  tex.flipY = false;
  tex.needsUpdate = true;
  return tex;
}

/**
 * Resolves a province's sovereign holder ID matching `sim-session/src/host_views.rs`:
 * `owner_sect_id` takes precedence over `region_holder_id` (`RC16-7A-P1-01`).
 */
export function resolveProvinceHolderId(
  cell: Pick<MapProvinceCell, "owner_sect_id" | "region_holder_id">,
): string | null {
  if (cell.owner_sect_id != null && cell.owner_sect_id.length > 0) return cell.owner_sect_id;
  if (cell.region_holder_id != null && cell.region_holder_id.length > 0) return cell.region_holder_id;
  return null;
}

/**
 * Resolves the political border/realm holder ID matching v1 `_bake_politics`:
 * - Great Sect provinces (`color_slot` in `1..=9`) prefer `owner_sect_id` over `region_holder_id`
 *   so contested Great-Sect intra-region conquests keep double sovereign borders (`RC7A-P2-09`).
 * - Minor-sect (`color_slot >= 10`) and unclaimed (`color_slot === 0`) provinces prefer
 *   `region_holder_id` over `owner_sect_id` so minor-sect seats inside a Great Sect's region
 *   merge cleanly into the realm instead of carving sovereign exclaves.
 */
export function resolvePoliticalHolderId(
  cell: Pick<MapProvinceCell, "owner_sect_id" | "region_holder_id" | "color_slot">,
): string | null {
  const owner = cell.owner_sect_id != null && cell.owner_sect_id.length > 0 ? cell.owner_sect_id : null;
  const regHolder = cell.region_holder_id != null && cell.region_holder_id.length > 0 ? cell.region_holder_id : null;
  if (cell.color_slot >= 1 && cell.color_slot <= 9) {
    return owner ?? regHolder;
  }
  return regHolder ?? owner;
}

/** Builds region-ID, holder color-slot, and sovereign holder-ID lookup maps for border classification (`RC607-P2-03`, `V04 F04`). */
export function buildBorderLookupMaps(
  staticProvs: MapStaticData["provinces"],
  liveProvs: readonly MapProvinceCell[],
): {
  readonly regionByProv: Map<number, number>;
  readonly slotByProv: Map<number, number>;
  readonly holderByProv: Map<number, string>;
} {
  const regionByProv = new Map<number, number>();
  const slotByProv = new Map<number, number>();
  const holderByProv = new Map<number, string>();
  const { greatSlotByHolder, regionMajority } = buildGreatSectSlotMaps(liveProvs);
  const majorityHolderByRegion = new Map<number, string>();
  for (const p of staticProvs) {
    regionByProv.set(p.id, p.region);
    slotByProv.set(p.id, defaultRegionSlot(p.region));
  }
  for (const p of liveProvs) {
    slotByProv.set(p.id, resolvePoliticalColorSlot(p, greatSlotByHolder, regionMajority));
    const holder = resolvePoliticalHolderId(p);
    if (holder !== null) {
      holderByProv.set(p.id, holder);
      const majSlot = regionMajority.get(p.region_id);
      if (majSlot !== undefined && p.color_slot === majSlot && !majorityHolderByRegion.has(p.region_id)) {
        majorityHolderByRegion.set(p.region_id, holder);
      }
    }
  }
  // Inherit dominant Great Sect holder on unclaimed sibling wilderness enclaves lacking `region_holder_id` (`V04 F04`).
  for (const p of liveProvs) {
    if (holderByProv.has(p.id)) continue;
    const majHolder = majorityHolderByRegion.get(p.region_id);
    if (majHolder !== undefined) {
      holderByProv.set(p.id, majHolder);
    }
  }
  return { regionByProv, slotByProv, holderByProv };
}

/** Classifies every border polyline using the exact same `borderKind` rule uploaded to `borderGeom`. */
export function classifyBorderKinds(
  lines: readonly BorderPolyline[],
  regionByProv: ReadonlyMap<number, number>,
  slotByProv: ReadonlyMap<number, number>,
  holderByProv: ReadonlyMap<number, string>,
): BorderKind[] {
  return lines.map((line) => borderKind(line, regionByProv, slotByProv, holderByProv));
}

/** Read-only diagnostic snapshot exposed on `window.__ttdMapAuditStats` for live probe verification. */
export interface MapAuditStats {
  readonly lens: MapLensId;
  readonly totalProvinces: number;
  readonly greatSectProvinces: number;
  readonly minorInHeldRegionCount: number;
  readonly untintedInHeldRegionCount: number;
  readonly doubleBorderSegmentCount: number;
  readonly intraRegionDoubleBorderCount: number;
  readonly regionBorderSegmentCount: number;
  readonly provinceBorderSegmentCount: number;
}

declare global {
  interface Window {
    __ttdMapAuditStats?: () => MapAuditStats;
  }
}

/** Computes live map exclave and border-classification audit metrics from actual GPU buffers. */
export function computeMapAuditStats(
  lens: MapLensId,
  provinces: readonly MapProvinceCell[],
  paletteBytes: Uint8Array,
  borderLines: readonly BorderPolyline[],
  borderKinds: readonly BorderKind[],
  regionByProv: ReadonlyMap<number, number>,
): MapAuditStats {
  let greatSectProvinces = 0;
  let minorInHeldRegionCount = 0;
  let untintedInHeldRegionCount = 0;
  for (let i = 0; i < provinces.length; i += 1) {
    const cell = provinces[i];
    if (cell === undefined) continue;
    const hasRegionHolder = cell.region_holder_id != null && cell.region_holder_id.length > 0;
    if (cell.color_slot >= 1 && cell.color_slot <= 9) greatSectProvinces += 1;
    else if (cell.color_slot >= 10 && hasRegionHolder) minorInHeldRegionCount += 1;
    if (
      lens === "sect_realms" &&
      hasRegionHolder &&
      cell.id >= 1 &&
      cell.id < PALETTE_TEX_WIDTH &&
      (paletteBytes[cell.id * 4 + 3] ?? 0) === 0
    ) {
      untintedInHeldRegionCount += 1;
    }
  }
  let doubleBorderSegmentCount = 0;
  let intraRegionDoubleBorderCount = 0;
  let regionBorderSegmentCount = 0;
  let provinceBorderSegmentCount = 0;
  const count = Math.min(borderLines.length, borderKinds.length);
  for (let i = 0; i < count; i += 1) {
    const kind = borderKinds[i];
    if (kind === 2) {
      doubleBorderSegmentCount += 1;
      const line = borderLines[i];
      if (line !== undefined) {
        const regA = regionByProv.get(line.a) ?? 0;
        const regB = regionByProv.get(line.b) ?? 0;
        if (regA > 0 && regA === regB) intraRegionDoubleBorderCount += 1;
      }
    } else if (kind === 0) {
      regionBorderSegmentCount += 1;
    } else if (kind === 1) {
      provinceBorderSegmentCount += 1;
    }
  }
  return {
    lens,
    totalProvinces: provinces.length,
    greatSectProvinces,
    minorInHeldRegionCount,
    untintedInHeldRegionCount,
    doubleBorderSegmentCount,
    intraRegionDoubleBorderCount,
    regionBorderSegmentCount,
    provinceBorderSegmentCount,
  };
}

/** Registers the read-only `window.__ttdMapAuditStats` callback when running in a window context. */
export function registerMapAuditHook(getter: () => MapAuditStats): void {
  if (typeof window !== "undefined") window.__ttdMapAuditStats = getter;
}

/** Removes `window.__ttdMapAuditStats` cleanly on scene disposal without clobbering a newer scene. */
export function unregisterMapAuditHook(getter: () => MapAuditStats): void {
  if (typeof window !== "undefined" && window.__ttdMapAuditStats === getter) {
    delete window.__ttdMapAuditStats;
  }
}

/** Extracts normalized per-province ambient Qi richness (`0..1`) from `terrainExtra.qi.colorRgba` alpha. */
export function computeProvinceQiNorms(
  staticProvs: MapStaticData["provinces"],
  extra: TerrainExtraData,
): Map<number, number> {
  const out = new Map<number, number>();
  const rgba = extra.qi.colorRgba;
  const w = extra.width;
  const h = extra.height;
  for (let i = 0; i < staticProvs.length; i += 1) {
    const p = staticProvs[i];
    if (p === undefined) continue;
    const tx = Math.max(0, Math.min(w - 1, Math.round(p.centre[0])));
    const ty = Math.max(0, Math.min(h - 1, Math.round(p.centre[1])));
    const a = (rgba[(ty * w + tx) * 4 + 3] ?? 0) / 255;
    out.set(p.id, Math.min(1, Math.max(0, a)));
  }
  return out;
}

export interface TerrainUniformInit {
  readonly fallbackTex: THREE.Texture;
  readonly noiseTex: THREE.Texture;
  readonly idTex: THREE.Texture;
  readonly coastTex: THREE.Texture;
  readonly paletteTex: THREE.Texture;
  readonly borderAccentTex: THREE.Texture;
  readonly dummyRgba: THREE.Texture;
  readonly dummyR8: THREE.Texture;
  readonly dummyR16f: THREE.Texture;
  readonly pxPerTile: number;
  readonly time: number;
  readonly reducedMotion: boolean;
  readonly colorblind?: boolean;
  readonly hoverProvId: number;
  readonly selectedProvId: number;
  readonly season: number;
  readonly lp: LensShaderParams;
}

/** Constructs initial `TERRAIN_FRAG` shader uniforms for a fresh `MapScene` mount. */
export function buildTerrainUniforms(init: TerrainUniformInit): Record<string, THREE.IUniform> {
  return {
    uFarTex: { value: init.fallbackTex }, uLandTex: { value: init.fallbackTex }, uNoiseTex: { value: init.noiseTex },
    uSeaRippleTex: { value: init.dummyRgba },
    uIdTex: { value: init.idTex }, uCoastTex: { value: init.coastTex },
    uCoastFineTex: { value: init.dummyR16f }, uElevSignedTex: { value: init.dummyR16f },
    uPaletteTex: { value: init.paletteTex }, uBorderAccentTex: { value: init.borderAccentTex },
    uQiColorTex: { value: init.dummyRgba }, uQiFlowTex: { value: init.dummyRgba },
    uElevRoadTempTex: { value: init.dummyRgba }, uRiverTex: { value: init.dummyR8 }, uReliefTex: { value: init.dummyRgba },
    uIsChunk: { value: 0 }, uLandAlpha: { value: 0 }, uLandRect: { value: new THREE.Vector4() },
    uHasIdGrid: { value: 0 }, uHasCoastTex: { value: 0 }, uHasCoastFine: { value: 0 },
    uHasElevSigned: { value: 0 }, uHasTerrainExtra: { value: 0 },
    uHasSeaRippleTex: { value: 0 }, uHasBorderAccent: { value: 0 },
    uLandDesatAlpha: { value: init.lp.landDesatAlpha },
    uPxPerTile: { value: init.pxPerTile }, uTime: { value: init.reducedMotion ? 0 : init.time },
    uReducedMotion: { value: init.reducedMotion ? 1 : 0 }, uColorblind: { value: init.colorblind ? 1 : 0 },
    uHoverProvId: { value: init.hoverProvId }, uSelectedProvId: { value: init.selectedProvId },
    uSnowShiftC: { value: seasonSnowShiftC(init.season) }, uNearTintFloor: { value: init.lp.nearTintFloor },
    uQiStrength: { value: init.lp.qiEssenceStrength }, uReliefStrength: { value: init.lp.reliefStrength },
    uRiverStrength: { value: init.lp.riverStrength }, uRoadOverlay: { value: init.lp.roadOverlay },
    uDangerOverlay: { value: init.lp.dangerOverlay }, uElevTint: { value: init.lp.elevTint },
    uCloudShadow: { value: CLOUD_SHADOW_DEFAULT },
    uGridSize: { value: new THREE.Vector2(MAP_GRID_WIDTH, MAP_GRID_HEIGHT) },
    uPaletteWidth: { value: PALETTE_TEX_WIDTH }, uWorldScale: { value: MAP_WORLD_SCALE },
  };
}

/** Binds loaded binary terrain/qi/relief/coast textures onto the active terrain `ShaderMaterial`. */
export function bindTerrainExtraTextures(
  scope: ResourceScope,
  mat: THREE.ShaderMaterial,
  extra: TerrainExtraData,
): void {
  const assign = (k: string, v: unknown): void => {
    const u = mat.uniforms[k];
    if (u !== undefined) u.value = v;
  };
  assign("uQiColorTex", makeMapDataTex(scope, extra.qi.colorRgba, extra.width, extra.height, THREE.RGBAFormat, THREE.LinearFilter));
  assign("uQiFlowTex", makeMapDataTex(scope, extra.qi.flowRgba, extra.width, extra.height, THREE.RGBAFormat, THREE.LinearFilter));
  assign("uElevRoadTempTex", makeMapDataTex(scope, extra.elevRoadTempRgba, extra.width, extra.height, THREE.RGBAFormat, THREE.LinearFilter));
  assign("uRiverTex", makeMapDataTex(scope, extra.riverR8, extra.riverW, extra.riverH, THREE.RedFormat, THREE.LinearFilter));
  assign("uReliefTex", makeMapDataTex(scope, extra.reliefRgba, extra.fineW, extra.fineH, THREE.RGBAFormat, THREE.LinearFilter));
  assign("uElevSignedTex", makeMapHalfFloatTex(scope, extra.elevSignedF16, extra.width, extra.height));
  assign("uHasElevSigned", 1);
  if (extra.coastFineF16 !== null) {
    assign("uCoastFineTex", makeMapHalfFloatTex(scope, extra.coastFineF16, extra.coastFineW, extra.coastFineH));
    assign("uHasCoastFine", 1);
  }
  assign("uHasTerrainExtra", 1);
}

/** Syncs lens shader uniforms onto `terrainMat` cleanly in one pass. */
export function syncTerrainLensUniforms(
  mat: THREE.ShaderMaterial | null,
  params: LensShaderParams,
  colorblind: boolean,
): void {
  if (mat === null) return;
  const set = (k: string, v: number): void => {
    const u = mat.uniforms[k];
    if (u !== undefined) u.value = v;
  };
  set("uQiStrength", params.qiEssenceStrength);
  set("uReliefStrength", params.reliefStrength);
  set("uRiverStrength", params.riverStrength);
  set("uRoadOverlay", params.roadOverlay);
  set("uDangerOverlay", params.dangerOverlay);
  set("uElevTint", params.elevTint);
  set("uNearTintFloor", params.nearTintFloor);
  set("uLandDesatAlpha", params.landDesatAlpha);
  set("uColorblind", colorblind ? 1 : 0);
}

/** Updates border ribbon material uniforms for the current camera snapshot. */
export function syncBorderMaterialUniforms(
  borderMat: THREE.ShaderMaterial,
  viewportVec: THREE.Vector2,
  snap: MapCameraSnapshot,
  analyticalLens = false,
): void {
  const bPx = borderMat.uniforms["uPxPerTile"];
  const bProvA = borderMat.uniforms["uProvAlpha"];
  const bRegA = borderMat.uniforms["uRegionAlpha"];
  const bHoldA = borderMat.uniforms["uHolderAlpha"];
  if (bPx !== undefined) bPx.value = snap.pxPerTile;
  viewportVec.set(snap.viewportWidth, snap.viewportHeight);
  const t = Math.min(1, Math.max(0, (snap.pxPerTile - snap.fitZoomPx * 1.15) / Math.max(1e-4, snap.fitZoomPx * 0.55)));
  if (bProvA !== undefined) bProvA.value = (analyticalLens ? 0.52 : 0.80) * (t * t * (3 - 2 * t));
  if (bRegA !== undefined) bRegA.value = analyticalLens ? 0.55 : 0.80;
  const nw = Math.min(1, Math.max(0, (snap.pxPerTile - 6.6) / 3.0));
  if (bHoldA !== undefined) bHoldA.value = 0.80 * (1 - 0.2 * (nw * nw * (3 - 2 * nw)));
}

/** Enables clip-space Early-Z depth writes on lazy `paper_hi` chunk quads so base terrain skips covered pixels. */
export function enableChunkEarlyZ(scene: THREE.Scene): void {
  for (let i = 0; i < scene.children.length; i += 1) {
    const child = scene.children[i];
    if (child === undefined || child.userData["chunk"] !== true || !(child instanceof THREE.Mesh)) continue;
    const mat = child.material;
    if (mat instanceof THREE.ShaderMaterial && !mat.depthTest) {
      mat.depthTest = true;
      mat.depthWrite = true;
      mat.depthFunc = THREE.LessEqualDepth;
    }
  }
}

/** Creates a repeating linear `NoColorSpace` terrain noise `DataTexture` owned by `scope`. */
export function makeTerrainNoiseTex(
  scope: ResourceScope,
  rgba: Uint8Array,
  size: number = NOISE_TEX_SIZE,
): THREE.DataTexture {
  const tex = makeMapDataTex(scope, rgba, size, size, THREE.RGBAFormat, THREE.LinearFilter);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.colorSpace = THREE.NoColorSpace;
  return tex;
}

/** Creates initial fallback, noise, placeholder, palette, and border-accent textures owned by `scope`. */
export function createMapMountTextures(
  scope: ResourceScope,
  paletteBytes: Uint8Array,
  borderAccentBytes: Uint8Array = new Uint8Array(PALETTE_TEX_WIDTH * 4),
): {
  readonly fallbackTex: THREE.Texture;
  readonly noiseTex: THREE.DataTexture;
  readonly noiseLoaded: boolean;
  readonly idTex: THREE.DataTexture;
  readonly coastTex: THREE.DataTexture;
  readonly dummyRgba: THREE.DataTexture;
  readonly dummyR8: THREE.DataTexture;
  readonly dummyR16f: THREE.DataTexture;
  readonly paletteTex: THREE.DataTexture;
  readonly borderAccentTex: THREE.DataTexture;
} {
  const fallbackTex = scope.createTexture();
  fallbackTex.image = buildParchmentFallbackCanvas();
  fallbackTex.colorSpace = THREE.SRGBColorSpace;
  fallbackTex.minFilter = THREE.LinearFilter;
  fallbackTex.magFilter = THREE.LinearFilter;
  fallbackTex.generateMipmaps = false;
  fallbackTex.needsUpdate = true;

  const cachedNoise = getCachedTerrainNoiseRgba();
  const noiseLoaded = cachedNoise !== null;
  const noiseTex =
    cachedNoise !== null
      ? makeTerrainNoiseTex(scope, cachedNoise, NOISE_TEX_SIZE)
      : makeTerrainNoiseTex(scope, createNeutralNoisePlaceholderRgba(), 2);

  const idTex = makeMapDataTex(scope, new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.NearestFilter);
  const coastTex = makeMapDataTex(scope, new Uint8Array([255]), 1, 1, THREE.RedFormat, THREE.LinearFilter);
  const dummyRgba = makeMapDataTex(scope, new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.LinearFilter);
  const dummyR8 = makeMapDataTex(scope, new Uint8Array(1), 1, 1, THREE.RedFormat, THREE.LinearFilter);
  const dummyR16f = makeMapHalfFloatTex(scope, new Uint16Array([0]), 1, 1);

  const paletteTex = scope.createDataTexture(
    paletteBytes, PALETTE_TEX_WIDTH, 1, THREE.RGBAFormat, THREE.UnsignedByteType,
  );
  paletteTex.colorSpace = THREE.SRGBColorSpace;
  paletteTex.magFilter = THREE.NearestFilter;
  paletteTex.minFilter = THREE.NearestFilter;
  paletteTex.flipY = false;

  const borderAccentTex = scope.createDataTexture(
    borderAccentBytes, PALETTE_TEX_WIDTH, 1, THREE.RGBAFormat, THREE.UnsignedByteType,
  );
  borderAccentTex.colorSpace = THREE.NoColorSpace;
  borderAccentTex.magFilter = THREE.NearestFilter;
  borderAccentTex.minFilter = THREE.NearestFilter;
  borderAccentTex.flipY = false;

  return { fallbackTex, noiseTex, noiseLoaded, idTex, coastTex, dummyRgba, dummyR8, dummyR16f, paletteTex, borderAccentTex };
}
