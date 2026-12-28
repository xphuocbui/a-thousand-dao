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
import { repulseTravelerClusters, type RepulseTravelerClustersResult, type TravelerClusterAvoidanceInput } from "./map_label_avoidance.js";
import { estimateBox, rectFromCenter, smoothstep, type PlacedRect } from "./map_label_layout.js";
import {
  ABODE_MEDALLION_PX,
  ABODE_MEDALLION_SAME_TILE_OFFSET_PX,
  ABODE_MEDALLION_SOLO_OFFSET_PX,
  PLAYER_MEDALLION_OFFSET_PX,
  PLAYER_MEDALLION_PX,
} from "./map_markers.js";
import { normalizeLensId } from "./map_palettes.js";
import { projectIconSlot, type MapPlace } from "./map_place_marks.js";
import type { TileRect } from "./map_qi_streams.js";
import { buildMapContextMenuEvent, dispatchMapContextMenuEvent, type MapContextMenuEvent } from "./map_scene_helpers.js";
import { projectTradeHubBadges } from "./map_trade_ribbon_mesh.js";
import type { TradeHubNode } from "./map_trade_routes.js";
import { pickMapEntity, type MapPickResult } from "./province_picker.js";

/** Smooth ease-out duration (seconds) for province palette & sepia-veil lens cross-fades (`W21-04-08`). */
export const LENS_TRANSITION_DURATION_S = 0.14;

/** Interpolates two 4 KB RGBA palette buffers into `out` with cubic ease-out `t` (`0..1`). */
export function blendPaletteBytes(out: Uint8Array, from: Uint8Array, to: Uint8Array, rawT: number): void {
  const c = Math.min(1, Math.max(0, rawT));
  const ease = 1 - (1 - c) * (1 - c) * (1 - c);
  if (ease >= 0.999) {
    out.set(to);
    return;
  }
  const inv = 1 - ease;
  const len = Math.min(out.length, from.length, to.length);
  for (let i = 0; i < len; i += 1) {
    out[i] = Math.round((from[i] ?? 0) * inv + (to[i] ?? 0) * ease);
  }
}

/** Manages smooth `140ms` lens palette + sepia-veil cross-fades (instant under `reducedMotion`, `W21-04-08`). */
export class MapLensTransition {
  private lastLens: string | null = null;
  private elapsedS = LENS_TRANSITION_DURATION_S;
  private prevDesat = 0;
  private targetDesat = 0;
  private readonly prevBytes: Uint8Array;
  readonly targetBytes: Uint8Array;

  constructor(byteLength: number) {
    this.prevBytes = new Uint8Array(byteLength);
    this.targetBytes = new Uint8Array(byteLength);
  }

  isActive(): boolean {
    return this.elapsedS < LENS_TRANSITION_DURATION_S;
  }

  snapNow(liveBytes: Uint8Array): number | null {
    if (!this.isActive()) return null;
    this.elapsedS = LENS_TRANSITION_DURATION_S;
    liveBytes.set(this.targetBytes);
    return this.targetDesat;
  }

  /** Begins a cross-fade or snaps immediately; returns initial `uLandDesatAlpha` to apply. */
  commit(
    lens: string,
    liveBytes: Uint8Array,
    curDesat: number,
    nextDesat: number,
    canAnimate: boolean,
  ): number {
    const animate = canAnimate && this.lastLens !== null && this.lastLens !== lens;
    this.lastLens = lens;
    this.targetDesat = nextDesat;
    if (animate) {
      this.prevBytes.set(liveBytes);
      this.prevDesat = curDesat;
      this.elapsedS = 0;
      return this.prevDesat;
    }
    this.elapsedS = LENS_TRANSITION_DURATION_S;
    liveBytes.set(this.targetBytes);
    return nextDesat;
  }

  /** Advances cross-fade by `dtSeconds`; returns interpolated `uLandDesatAlpha` when active, else `null`. */
  step(dtSeconds: number, liveBytes: Uint8Array): number | null {
    if (!this.isActive()) return null;
    this.elapsedS = Math.min(LENS_TRANSITION_DURATION_S, this.elapsedS + Math.max(0, dtSeconds));
    const rawT = this.elapsedS / LENS_TRANSITION_DURATION_S;
    blendPaletteBytes(liveBytes, this.prevBytes, this.targetBytes, rawT);
    const ease = 1 - (1 - rawT) * (1 - rawT) * (1 - rawT);
    return this.prevDesat + (this.targetDesat - this.prevDesat) * ease;
  }
}

/**
 * Collects screen-space obstacle rects for visible Great Project icons (`project_stage >= 1`
 * or `project_completed === true`) matching `map_place_marks.ts` icon sizing & `0.9` anchor.
 */
export function collectGreatProjectObstacleRects(
  places: readonly MapPlacePin[],
  cameraCtrl: MapCameraController,
  emphasizeMonuments = false,
): PlacedRect[] {
  const pxPerTile = cameraCtrl.snapshot().pxPerTile;
  const nearW = smoothstep(6.6, 9.6, pxPerTile);
  const boost = emphasizeMonuments ? 1.28 : 1;
  const out: PlacedRect[] = [];
  for (let i = 0; i < places.length; i += 1) {
    const raw = places[i];
    if (raw === undefined) continue;
    const p = raw as MapPlace;
    if (projectIconSlot(p) === null) continue;
    const done = p.project_completed === true;
    if (!done && pxPerTile < 6.6) continue;
    const side = (done ? 40 + (69 - 40) * nearW : 56) * boost;
    const [gx, gy] = cameraCtrl.tileToScreen(p.tile[0] + 0.5, p.tile[1] + 0.5);
    out.push({
      x0: gx - side * 0.5 - 4,
      y0: gy - side * 0.9 - 4,
      x1: gx + side * 0.5 + 4,
      y1: gy + side * 0.1 + 6,
    });
  }
  return out;
}

/** Projects raw (un-repulsed) traveler cluster screen rects so sect labels avoid them on pass 1. */
function collectRawTravelerRects(
  travelers: readonly MapTravelerCluster[],
  cameraCtrl: MapCameraController,
): PlacedRect[] {
  const out: PlacedRect[] = [];
  for (let i = 0; i < travelers.length; i += 1) {
    const tr = travelers[i];
    if (tr === undefined) continue;
    const discR = (tr.count > 1 ? 14 : 13) + (tr.has_watched ? 2 : 0);
    const [tx, ty] = cameraCtrl.tileToScreen(tr.tile[0] + 0.5, tr.tile[1] + 0.5);
    out.push(rectFromCenter(tx, ty, discR * 2, discR * 2, 2, 2));
  }
  return out;
}

/**
 * Projects screen-space obstacle boxes for player and abode medallions matching `map_markers.ts`
 * `uOffsetPx` (`+x` right, `+y` north/up => screen `y - offsetY`).
 */
function pushBeaconObstacles(
  obs: PlacedRect[],
  playerTile: readonly [number, number] | null | undefined,
  abodeTile: readonly [number, number] | null | undefined,
  cameraCtrl: MapCameraController,
): void {
  if (playerTile != null) {
    const [px, py] = cameraCtrl.tileToScreen(playerTile[0] + 0.5, playerTile[1] + 0.5);
    obs.push(
      rectFromCenter(
        px + PLAYER_MEDALLION_OFFSET_PX[0],
        py - PLAYER_MEDALLION_OFFSET_PX[1],
        PLAYER_MEDALLION_PX + 8,
        PLAYER_MEDALLION_PX + 8,
        4,
        4,
      ),
    );
  }
  if (abodeTile != null) {
    const [ax, ay] = cameraCtrl.tileToScreen(abodeTile[0] + 0.5, abodeTile[1] + 0.5);
    const sameTile = playerTile != null && playerTile[0] === abodeTile[0] && playerTile[1] === abodeTile[1];
    const off = sameTile ? ABODE_MEDALLION_SAME_TILE_OFFSET_PX : ABODE_MEDALLION_SOLO_OFFSET_PX;
    obs.push(
      rectFromCenter(
        ax + off[0],
        ay - off[1],
        ABODE_MEDALLION_PX + 4,
        ABODE_MEDALLION_PX + 4,
        4,
        4,
      ),
    );
  }
}

/**
 * Builds screen-space obstacle boxes for player portrait medallion, abode beacon, active
 * `trade_routes` regional brass medallions + `"xx.xk LT"` pill badges, visible Great Project
 * icons, and active traveler cluster badges so Great Sect labels never collide with them (`W21-04-03`).
 */
export function buildMapLabelExtraObstacles(
  playerTile: readonly [number, number] | null,
  abodeTile: readonly [number, number] | null,
  tradeHubs: readonly TradeHubNode[],
  tradeBadges: readonly MapFloatingLabel[],
  cameraCtrl: MapCameraController,
  places?: readonly MapPlacePin[],
  travelerRects?: readonly PlacedRect[],
  emphasizeMonuments = false,
): PlacedRect[] {
  const obs: PlacedRect[] = [];
  pushBeaconObstacles(obs, playerTile, abodeTile, cameraCtrl);
  for (let i = 0; i < tradeHubs.length; i += 1) {
    const h = tradeHubs[i];
    if (h === undefined) continue;
    const [hx, hy] = cameraCtrl.tileToScreen(h.tile[0] + 0.5, h.tile[1] + 0.5);
    const side = h.isGreatSeat || h.hasTeleportArray ? 48 : 42;
    obs.push(rectFromCenter(hx, hy, side, side, 4, 4));
  }
  for (let i = 0; i < tradeBadges.length; i += 1) {
    const b = tradeBadges[i];
    if (b === undefined) continue;
    obs.push(rectFromCenter(b.screenX, b.screenY, 68, 22, 4, 3));
  }
  if (places !== undefined && places.length > 0) {
    const gpRects = collectGreatProjectObstacleRects(places, cameraCtrl, emphasizeMonuments);
    for (let i = 0; i < gpRects.length; i += 1) {
      const r = gpRects[i];
      if (r !== undefined) obs.push(r);
    }
  }
  if (travelerRects !== undefined && travelerRects.length > 0) {
    for (let i = 0; i < travelerRects.length; i += 1) {
      const r = travelerRects[i];
      if (r !== undefined) obs.push(r);
    }
  }
  return obs;
}

export interface RepulsedTravelerLayout {
  /** Index-aligned repulsed tile-center coordinates `[tileX, tileY]` for rendering and picking. */
  readonly tiles: readonly (readonly [number, number])[];
  /** Placed screen-space medallion rects for downstream label avoidance. */
  readonly placedRects: readonly PlacedRect[];
  /** Full per-cluster avoidance result including screen and tile offsets. */
  readonly result: RepulseTravelerClustersResult;
}

/**
 * Repulses traveler cluster pins clear of projected sect/region/seat labels, visible Great Project
 * icons, player/abode medallions, and any extra occluders (`#5`).
 */
export function computeRepulsedTravelerPositions(
  travelers: readonly MapTravelerCluster[],
  labels: readonly MapFloatingLabel[],
  cameraCtrl: MapCameraController,
  options: {
    readonly places?: readonly MapPlacePin[];
    readonly playerTile?: readonly [number, number] | null;
    readonly abodeTile?: readonly [number, number] | null;
    readonly extraOccluders?: readonly PlacedRect[];
    readonly emphasizeMonuments?: boolean;
  } = {},
): RepulsedTravelerLayout {
  if (travelers.length === 0) {
    return { tiles: [], placedRects: [], result: { clusters: [], placedRects: [] } };
  }
  const snap = cameraCtrl.snapshot();
  const occluders: PlacedRect[] = [];
  for (let i = 0; i < labels.length; i += 1) {
    const lbl = labels[i];
    if (lbl === undefined) continue;
    const [w, h] = estimateBox(lbl.lines, lbl.kind, lbl.fontSize);
    occluders.push(rectFromCenter(lbl.screenX, lbl.screenY, w, h, 4, 3));
  }
  if (options.places !== undefined && options.places.length > 0) {
    occluders.push(...collectGreatProjectObstacleRects(options.places, cameraCtrl, options.emphasizeMonuments === true));
  }
  pushBeaconObstacles(occluders, options.playerTile, options.abodeTile, cameraCtrl);
  if (options.extraOccluders !== undefined && options.extraOccluders.length > 0) {
    occluders.push(...options.extraOccluders);
  }
  const inputs: TravelerClusterAvoidanceInput[] = travelers.map((tr, i) => {
    const [sx, sy] = cameraCtrl.tileToScreen(tr.tile[0] + 0.5, tr.tile[1] + 0.5);
    return {
      id: tr.sample_person_id ?? tr.place_id ?? i,
      basePos: { x: sx, y: sy },
      count: tr.count,
      hasWatched: tr.has_watched,
    };
  });
  const result = repulseTravelerClusters(
    inputs,
    occluders,
    { x: snap.viewportWidth, y: snap.viewportHeight },
    { pxPerTile: snap.pxPerTile },
  );
  const tiles = result.clusters.map((cl) => cameraCtrl.screenToTile(cl.pos.x, cl.pos.y));
  return { tiles, placedRects: result.placedRects, result };
}

export interface MapHoverEvent {
  readonly provinceId: number;
  readonly name: string;
  readonly screenX: number;
  readonly screenY: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
  readonly medallionKind?: "player" | "abode" | null;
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
  readonly medallionKind?: "player" | "abode" | null;
}

export interface MapPickContextState {
  readonly cameraCtrl: MapCameraController;
  readonly staticData: MapStaticData | null;
  readonly snapshot: MapSnapshotView | null;
  readonly allNames: boolean;
  readonly travelersVisible: boolean;
  readonly repulsedTravelerTiles?: readonly (readonly [number, number])[] | null;
}

/** Reads the active UI locale from the document shell when no explicit locale was pushed. */
export function readDocumentLocale(): string {
  if (typeof document === "undefined") return "en";
  const shellEl =
    typeof document.querySelector === "function"
      ? document.querySelector<HTMLElement>("[data-locale]")
      : null;
  const attr = shellEl?.getAttribute("data-locale") ?? document.documentElement?.dataset?.["locale"];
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
    abodeTile: state.snapshot?.abode_tile ?? null,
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
    state.repulsedTravelerTiles ?? null,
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
  readonly extraObstacles?: readonly PlacedRect[];
  readonly obstacleSig?: string;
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
  const key = `${Math.round(snap.centerTileX * snap.pxPerTile)}:${Math.round(snap.centerTileY * snap.pxPerTile)}:${Math.round(snap.pxPerTile * 100)}:${Math.round(snap.viewportWidth)}x${Math.round(snap.viewportHeight)}:${Math.round(bottomSafe)}:${input.anchors.length}:${input.seatTiles.length}:${input.obstacleSig ?? ""}:${input.allNames ? 1 : 0}:${lens}:${input.locale}`;
  if (key === input.prevKey) return null;
  const labels = projectMapLabels(input.anchors, input.cameraCtrl, {
    allNames: input.allNames,
    seatTiles: input.seatTiles,
    ...(input.extraObstacles !== undefined ? { extraObstacles: input.extraObstacles } : {}),
    analyticalLens: lens !== "sect_realms" && lens !== "geography",
    bottomSafePx: bottomSafe,
  });
  return { key, labels };
}

/** Projects trade badges, builds obstacle rects (including Great Projects & travelers), and returns labels + repulsed traveler tiles when changed. */
export function computeSceneLabelsWithObstacles(input: {
  readonly anchors: readonly LabelAnchor[];
  readonly cameraCtrl: MapCameraController;
  readonly seatTiles: readonly (readonly [number, number])[];
  readonly snapshot: MapSnapshotView | null;
  readonly tradeHubs: readonly TradeHubNode[];
  readonly allNames: boolean;
  readonly locale: string;
  readonly prevKey: string;
  readonly travelersVisible?: boolean;
}): {
  readonly key: string;
  readonly labels: readonly MapFloatingLabel[];
  readonly repulsedTravelerTiles: readonly (readonly [number, number])[];
} | null {
  const rawLens = input.snapshot?.lens ?? "sect_realms";
  const normLens = normalizeLensId(rawLens);
  const emphasizeMonuments = normLens === "great_projects";
  const activeHubs = normLens === "trade_routes" ? input.tradeHubs : [];
  const tradeBadges =
    activeHubs.length > 0 ? projectTradeHubBadges(activeHubs, input.snapshot?.provinces ?? [], input.cameraCtrl) : [];
  const pTile = input.snapshot?.player_tile ?? null;
  const aTile = input.snapshot?.abode_tile ?? null;
  const places = input.snapshot?.places ?? [];
  const showTravelers = input.travelersVisible ?? true;
  const activeTravelers = showTravelers ? (input.snapshot?.travelers ?? []) : [];
  const rawTravelerRects =
    activeTravelers.length > 0 ? collectRawTravelerRects(activeTravelers, input.cameraCtrl) : undefined;
  const extraObstacles = buildMapLabelExtraObstacles(
    pTile, aTile, activeHubs, tradeBadges, input.cameraCtrl, places, rawTravelerRects, emphasizeMonuments,
  );
  const gpParts: string[] = [];
  for (let i = 0; i < places.length; i += 1) {
    const raw = places[i];
    if (raw === undefined) continue;
    const p = raw as MapPlace;
    const slot = projectIconSlot(p);
    if (slot === null && p.project_stage == null && !p.project_completed) continue;
    gpParts.push(`${raw.id}:${p.project_stage ?? 0}:${p.project_completed ? 1 : 0}:${slot ?? ""}`);
  }
  const trSig = activeTravelers.map((t) => `${t.tile[0]},${t.tile[1]},${t.count},${t.has_watched ? 1 : 0}`).join(";");
  const obstacleSig = `${pTile?.[0] ?? ""},${pTile?.[1] ?? ""}|${aTile?.[0] ?? ""},${aTile?.[1] ?? ""}|${activeHubs.length}|${places.length}:${gpParts.join(",")}|${showTravelers ? trSig : "off"}`;
  const projected = computeProjectedLabelsIfChanged({
    anchors: input.anchors,
    cameraCtrl: input.cameraCtrl,
    seatTiles: input.seatTiles,
    extraObstacles,
    obstacleSig,
    allNames: input.allNames,
    lens: rawLens,
    locale: input.locale,
    prevKey: input.prevKey,
  });
  if (projected === null) return null;
  const labels = tradeBadges.length > 0 ? [...projected.labels, ...tradeBadges] : projected.labels;
  const tradeOccluders = activeHubs.length > 0 ? buildMapLabelExtraObstacles(null, null, activeHubs, tradeBadges, input.cameraCtrl) : undefined;
  const repulsed = computeRepulsedTravelerPositions(activeTravelers, labels, input.cameraCtrl, {
    places,
    playerTile: pTile,
    abodeTile: aTile,
    emphasizeMonuments,
    ...(tradeOccluders !== undefined ? { extraOccluders: tradeOccluders } : {}),
  });
  return {
    key: projected.key,
    labels,
    repulsedTravelerTiles: repulsed.tiles,
  };
}
