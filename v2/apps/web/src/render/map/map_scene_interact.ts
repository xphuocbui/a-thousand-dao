/**
 * Pointer/context hit-testing, viewport synchronization, and floating-label projection
 * bridge extracted from `map_scene.ts` to keep `map_scene.ts` well below `600` LOC.
 *
 * Covers `RC607-P1-05` (`elementFromPoint` canvas hit guard), `RC607-P1-10` (locale-aware
 * label projection), and `RC607-P3-01` / `RC607-P3-05` (`w > 0 && h > 0` unified viewport sync).
 */

import type { MapPlacePin, MapProvinceCell, MapSnapshotView, MapTravelerCluster } from "@ttd/bridge-types";
import type { MapStaticData } from "./map_assets.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, type MapCameraController } from "./map_camera.js";
import { projectMapLabels, type LabelAnchor, type MapFloatingLabel } from "./map_labels.js";
import { normalizeLensId } from "./map_palettes.js";
import type { TileRect } from "./map_qi_streams.js";
import { buildMapContextMenuEvent, dispatchMapContextMenuEvent, type MapContextMenuEvent } from "./map_scene_helpers.js";
import { pickMapEntity, type MapPickResult } from "./province_picker.js";

export interface MapHoverEvent {
  readonly provinceId: number;
  readonly name: string;
  readonly screenX: number;
  readonly screenY: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
}

export interface MapClickEvent {
  readonly provinceId: number;
  readonly name: string;
  readonly screenX: number;
  readonly screenY: number;
  readonly tileX: number;
  readonly tileY: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
}

export interface MapPickContextState {
  readonly cameraCtrl: MapCameraController;
  readonly staticData: MapStaticData | null;
  readonly snapshot: MapSnapshotView | null;
  readonly allNames: boolean;
  readonly travelersVisible: boolean;
}

/** Reads the active UI locale from the document shell when no explicit locale was pushed. */
export function readDocumentLocale(): string {
  if (typeof document === "undefined") return "en";
  const shellEl = document.querySelector<HTMLElement>("[data-locale]");
  const attr = shellEl?.getAttribute("data-locale") ?? document.documentElement.dataset["locale"];
  return attr !== undefined && attr !== null && attr.length > 0 ? attr : "en";
}

/**
 * Unifies camera viewport sizing with a strict `w > 0 && h > 0` guard (`RC607-P3-01`).
 * Returns `true` when `fitZoomPx` changed enough to require rebuilding symbol/label scales.
 */
export function syncCameraViewport(
  cameraCtrl: MapCameraController,
  width: number,
  height: number,
  autoFit: boolean,
): boolean {
  if (!(width > 0) || !(height > 0) || !Number.isFinite(width) || !Number.isFinite(height)) {
    return false;
  }
  const prevFit = cameraCtrl.fitZoomPx();
  cameraCtrl.setViewport(width, height, autoFit);
  return Math.abs(cameraCtrl.fitZoomPx() - prevFit) > 0.005;
}

/** Computes the visible continent tile rectangle for the active camera snapshot. */
export function computeViewTileRect(cameraCtrl: MapCameraController): TileRect {
  const snap = cameraCtrl.snapshot();
  const halfW = snap.viewportWidth / (2 * Math.max(snap.pxPerTile, 0.25));
  const halfH = snap.viewportHeight / (2 * Math.max(snap.pxPerTile, 0.25));
  return {
    minX: snap.viewTileX - halfW,
    minY: snap.viewTileY - halfH,
    maxX: snap.viewTileX + halfW,
    maxY: snap.viewTileY + halfH,
  };
}

/** Resolves a province's display name from live snapshot first, then static metadata. */
export function resolveMapProvinceName(
  provinceId: number,
  snapshot: MapSnapshotView | null,
  staticData: MapStaticData | null,
): string {
  if (provinceId <= 0) return "";
  const live = snapshot?.provinces.find((p) => p.id === provinceId);
  return live?.name ?? staticData?.provinceById.get(provinceId)?.name ?? `Province ${provinceId}`;
}

/** Runs screen-coordinate entity picking against the province grid, places, and travelers. */
export function pickMapAtScreen(
  state: MapPickContextState,
  screenX: number,
  screenY: number,
): MapPickResult {
  const px = state.cameraCtrl.snapshot().pxPerTile;
  const [tileX, tileY] = state.cameraCtrl.screenToTile(screenX, screenY);
  const pickCtx = {
    fitPx: state.cameraCtrl.fitZoomPx(),
    allNames: state.allNames,
    playerTile: state.snapshot?.player_tile ?? null,
    emphasizeMonuments: normalizeLensId(state.snapshot?.lens ?? "sect_realms") === "great_projects",
  };
  return pickMapEntity(
    state.staticData?.idGrid ?? null,
    state.snapshot?.places ?? [],
    state.travelersVisible ? (state.snapshot?.travelers ?? []) : [],
    tileX,
    tileY,
    px,
    pickCtx,
  );
}

/**
 * Verifies that viewport coordinates hit `canvas` directly rather than an obscuring HUD bar,
 * popover, drawer, or modal (`RC607-P1-05`).
 */
export function isClientPointOnCanvas(
  canvas: HTMLCanvasElement,
  clientX: number,
  clientY: number,
): boolean {
  if (typeof document !== "undefined" && typeof document.elementFromPoint === "function") {
    const hit = document.elementFromPoint(clientX, clientY);
    if (hit !== null && hit !== canvas) return false;
  }
  const rect = canvas.getBoundingClientRect();
  if (!(rect.width > 0) || !(rect.height > 0)) return false;
  return (
    clientX >= rect.left &&
    clientX <= rect.right &&
    clientY >= rect.top &&
    clientY <= rect.bottom
  );
}

/** Builds and dispatches a `MapContextMenuEvent` when the pick hits a valid tile or entity. */
export function emitMapContextPick(
  state: MapPickContextState,
  screenX: number,
  screenY: number,
  clientX: number,
  clientY: number,
  onSelectProvince: (provinceId: number) => void,
  onContextMenu?: (ev: MapContextMenuEvent) => void,
): MapContextMenuEvent | null {
  const pick = pickMapAtScreen(state, screenX, screenY);
  if (
    pick.place === null &&
    pick.traveler === null &&
    (pick.tileX < 0 || pick.tileX >= MAP_GRID_WIDTH || pick.tileY < 0 || pick.tileY >= MAP_GRID_HEIGHT)
  ) {
    return null;
  }
  if (pick.provinceId > 0) onSelectProvince(pick.provinceId);
  const provCell: MapProvinceCell | undefined =
    pick.provinceId > 0 ? state.snapshot?.provinces.find((p) => p.id === pick.provinceId) : undefined;
  const provName = resolveMapProvinceName(pick.provinceId, state.snapshot, state.staticData);
  const detail = buildMapContextMenuEvent(
    pick,
    screenX,
    screenY,
    clientX,
    clientY,
    provName,
    provCell,
    state.snapshot?.player_tile ?? null,
    state.snapshot?.abode_tile ?? null,
  );
  onContextMenu?.(detail);
  dispatchMapContextMenuEvent(detail);
  return detail;
}

export interface LabelProjectionInput {
  readonly anchors: readonly LabelAnchor[];
  readonly cameraCtrl: MapCameraController;
  readonly seatTiles: readonly (readonly [number, number])[];
  readonly allNames: boolean;
  readonly lens: string;
  readonly locale: string;
  readonly prevKey: string;
}

/** Projects floating map labels when the camera/lens/locale cache key changed. */
export function computeProjectedLabelsIfChanged(
  input: LabelProjectionInput,
): { readonly key: string; readonly labels: readonly MapFloatingLabel[] } | null {
  if (input.anchors.length === 0) return null;
  const snap = input.cameraCtrl.snapshot();
  const lens = normalizeLensId(input.lens);
  const bottomSafe = input.cameraCtrl.getBottomSafeMarginPx();
  const key = `${Math.round(snap.centerTileX * snap.pxPerTile)}:${Math.round(snap.centerTileY * snap.pxPerTile)}:${Math.round(snap.pxPerTile * 100)}:${Math.round(snap.viewportWidth)}x${Math.round(snap.viewportHeight)}:${Math.round(bottomSafe)}:${input.anchors.length}:${input.seatTiles.length}:${input.allNames ? 1 : 0}:${lens}:${input.locale}`;
  if (key === input.prevKey) return null;
  const labels = projectMapLabels(input.anchors, input.cameraCtrl, {
    allNames: input.allNames,
    seatTiles: input.seatTiles,
    analyticalLens: lens !== "sect_realms" && lens !== "geography",
    bottomSafePx: bottomSafe,
  });
  return { key, labels };
}
