/**
 * Pure helper utilities extracted from `map_scene.ts` to keep the scene controller compact
 * (`<= 600` LOC) while sharing v1 parity constants for seasonal snow, cloud shadows, and
 * right-click context menu dispatch (`W10-09` / `R3_N18 P0-1`).
 */

import * as THREE from "three";
import type { MapPlacePin, MapProvinceCell, MapTravelerCluster } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { buildParchmentFallbackCanvas, type MapStaticData } from "./map_assets.js";
import type { TerrainExtraData } from "./map_binary_data.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MAP_WORLD_SCALE, type MapCameraSnapshot } from "./map_camera.js";
import { defaultRegionSlot } from "./map_labels.js";
import { NOISE_TEX_SIZE, buildTerrainNoiseRgba } from "./map_noise.js";
import { PALETTE_TEX_WIDTH, type LensShaderParams } from "./map_palettes.js";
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

/** Builds region-ID, holder color-slot, and sovereign holder-ID lookup maps for border classification (`RC607-P2-03`). */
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
  for (const p of staticProvs) {
    regionByProv.set(p.id, p.region);
    slotByProv.set(p.id, defaultRegionSlot(p.region));
  }
  for (const p of liveProvs) {
    slotByProv.set(p.id, p.color_slot);
    const holder =
      (p.region_holder_id != null && p.region_holder_id.length > 0 ? p.region_holder_id : null) ??
      (p.owner_sect_id != null && p.owner_sect_id.length > 0 ? p.owner_sect_id : null);
    if (holder !== null) holderByProv.set(p.id, holder);
  }
  return { regionByProv, slotByProv, holderByProv };
}

export interface TerrainUniformInit {
  readonly fallbackTex: THREE.Texture;
  readonly noiseTex: THREE.Texture;
  readonly idTex: THREE.Texture;
  readonly coastTex: THREE.Texture;
  readonly paletteTex: THREE.Texture;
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
    uIdTex: { value: init.idTex }, uCoastTex: { value: init.coastTex },
    uCoastFineTex: { value: init.dummyR16f }, uElevSignedTex: { value: init.dummyR16f },
    uPaletteTex: { value: init.paletteTex },
    uQiColorTex: { value: init.dummyRgba }, uQiFlowTex: { value: init.dummyRgba },
    uElevRoadTempTex: { value: init.dummyRgba }, uRiverTex: { value: init.dummyR8 }, uReliefTex: { value: init.dummyRgba },
    uIsChunk: { value: 0 }, uLandAlpha: { value: 0 }, uLandRect: { value: new THREE.Vector4() },
    uHasIdGrid: { value: 0 }, uHasCoastTex: { value: 0 }, uHasCoastFine: { value: 0 },
    uHasElevSigned: { value: 0 }, uHasTerrainExtra: { value: 0 },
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

/** Updates border ribbon material uniforms for the current camera snapshot. */
export function syncBorderMaterialUniforms(
  borderMat: THREE.ShaderMaterial,
  viewportVec: THREE.Vector2,
  snap: MapCameraSnapshot,
): void {
  const bPx = borderMat.uniforms["uPxPerTile"];
  const bProvA = borderMat.uniforms["uProvAlpha"];
  const bRegA = borderMat.uniforms["uRegionAlpha"];
  const bHoldA = borderMat.uniforms["uHolderAlpha"];
  if (bPx !== undefined) bPx.value = snap.pxPerTile;
  viewportVec.set(snap.viewportWidth, snap.viewportHeight);
  const t = Math.min(1, Math.max(0, (snap.pxPerTile - snap.fitZoomPx * 1.15) / Math.max(1e-4, snap.fitZoomPx * 0.55)));
  if (bProvA !== undefined) bProvA.value = 0.80 * (t * t * (3 - 2 * t));
  if (bRegA !== undefined) bRegA.value = 0.80;
  const nw = Math.min(1, Math.max(0, (snap.pxPerTile - 6.6) / 3.0));
  if (bHoldA !== undefined) bHoldA.value = 0.80 * (1 - 0.2 * (nw * nw * (3 - 2 * nw)));
}

/** Creates initial fallback, noise, placeholder, and palette textures owned by `scope`. */
export function createMapMountTextures(
  scope: ResourceScope,
  paletteBytes: Uint8Array,
): {
  readonly fallbackTex: THREE.Texture;
  readonly noiseTex: THREE.DataTexture;
  readonly idTex: THREE.DataTexture;
  readonly coastTex: THREE.DataTexture;
  readonly dummyRgba: THREE.DataTexture;
  readonly dummyR8: THREE.DataTexture;
  readonly dummyR16f: THREE.DataTexture;
  readonly paletteTex: THREE.DataTexture;
} {
  const fallbackTex = scope.createTexture();
  fallbackTex.image = buildParchmentFallbackCanvas();
  fallbackTex.colorSpace = THREE.SRGBColorSpace;
  fallbackTex.minFilter = THREE.LinearFilter;
  fallbackTex.magFilter = THREE.LinearFilter;
  fallbackTex.generateMipmaps = false;
  fallbackTex.needsUpdate = true;

  const noiseTex = makeMapDataTex(scope, buildTerrainNoiseRgba(), NOISE_TEX_SIZE, NOISE_TEX_SIZE, THREE.RGBAFormat, THREE.LinearFilter);
  noiseTex.wrapS = THREE.RepeatWrapping;
  noiseTex.wrapT = THREE.RepeatWrapping;
  noiseTex.colorSpace = THREE.NoColorSpace;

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

  return { fallbackTex, noiseTex, idTex, coastTex, dummyRgba, dummyR8, dummyR16f, paletteTex };
}
