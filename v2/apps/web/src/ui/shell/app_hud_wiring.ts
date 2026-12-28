/**
 * Shell HUD wiring helpers extracted from `App.tsx` so `App.tsx` stays strictly <= 595 LOC.
 */

import type { CharacterView, MapPlacePin, MapSnapshotView, MapTravelerCluster, TooltipView } from "@ttd/bridge-types";
import {
  MAP_BOTTOM_SAFE_MARGIN_PX,
  computeMapRightRailClearancePx,
} from "../../render/map/map_camera.js";
import type { MapHostHandle } from "../../render/map/map_host.js";
import type { LocalActionBubbleKind } from "../../render/map/map_markers.js";
import type { MapHoverEvent } from "../../render/map/map_scene_interact.js";
import type { RetreatWakePrefsMap } from "../overlays/focus_comparison_helpers.js";
import {
  buildSyntheticMapHoverTooltip,
  resolveMapHoverLabel,
  resolveMapHoverTooltipKey,
} from "./map_click_router.js";

export interface ClusterPopoverState {
  readonly cluster: MapTravelerCluster;
  readonly x: number;
  readonly y: number;
}

export interface StagedFocusState {
  readonly focusId: string;
  readonly targetId: string | null;
  readonly targetName: string | null;
  readonly seasons: number;
  readonly routePosture?: "fastest" | "safest";
  readonly travelTalismans?: { readonly suc_dia: boolean; readonly an_than: boolean };
  readonly wakePrefs?: RetreatWakePrefsMap;
}

export const INITIAL_STAGED_FOCUS: StagedFocusState = {
  focusId: "cultivate",
  targetId: null,
  targetName: null,
  seasons: 1,
};

/** Normalizes a `ttd:stage-turn-focus` event detail while preserving posture, talismans, wakePrefs & seasons. */
export function normalizeStagedFocusDetail(detail: StagedFocusState | undefined): StagedFocusState | null {
  if (detail === undefined || typeof detail.focusId !== "string" || detail.focusId.length === 0) return null;
  const rawSeasons = typeof detail.seasons === "number" && Number.isFinite(detail.seasons) ? detail.seasons : 1;
  return {
    focusId: detail.focusId,
    targetId: detail.targetId ?? null,
    targetName: detail.targetName ?? null,
    seasons: Math.max(1, Math.trunc(rawSeasons)),
    ...(detail.routePosture !== undefined ? { routePosture: detail.routePosture } : {}),
    ...(detail.travelTalismans !== undefined ? { travelTalismans: detail.travelTalismans } : {}),
    ...(detail.wakePrefs !== undefined ? { wakePrefs: detail.wakePrefs } : {}),
  };
}

/** Resolves hover label + tooltip content with far-zoom Region summary, GP emblem & per-lens readouts. */
export function resolveShellMapHover(params: {
  readonly ev: MapHoverEvent;
  readonly lens: string;
  readonly pxPerTile: number | undefined;
  readonly snapshot: MapSnapshotView | null;
  readonly locale: string;
  readonly getCachedTooltip: (key: string) => TooltipView | null;
}): {
  readonly label: string;
  readonly key: string | null;
  readonly tip: TooltipView | null;
  readonly synthetic: boolean;
} {
  const opts = { lens: params.lens, pxPerTile: params.pxPerTile, snapshot: params.snapshot };
  const label = resolveMapHoverLabel(params.ev, opts, params.locale);
  const key = resolveMapHoverTooltipKey(params.ev, opts);
  const synthetic = buildSyntheticMapHoverTooltip(params.ev, opts, params.locale);
  if (synthetic !== null) {
    return { label, key: synthetic.key, tip: synthetic, synthetic: true };
  }
  return {
    label,
    key,
    tip: key !== null ? params.getCachedTooltip(key) : null,
    synthetic: false,
  };
}

/** Projects a world tile `[x, y]` to viewport screen CSS pixels using the exact `MapCameraController` HUD-safe frame. */
export function projectMapTileToScreen(
  info: { readonly centerTileX: number; readonly centerTileY: number; readonly pxPerTile: number },
  tile: readonly [number, number],
  viewportWidth: number,
  viewportHeight: number,
  bottomSafeMarginPx: number,
): readonly [number, number] {
  const l = 16;
  const t = 90;
  const r = computeMapRightRailClearancePx(viewportWidth);
  const b = Math.max(MAP_BOTTOM_SAFE_MARGIN_PX, Math.round(bottomSafeMarginPx || MAP_BOTTOM_SAFE_MARGIN_PX));
  const safeW = Math.max(64, viewportWidth - l - r);
  const safeH = Math.max(64, viewportHeight - t - b);
  const cx = l + safeW * 0.5;
  const cy = t + safeH * 0.5;
  return [
    (tile[0] - info.centerTileX) * info.pxPerTile + cx,
    (tile[1] - info.centerTileY) * info.pxPerTile + cy,
  ];
}

/** Projects the player's current map tile onto screen coordinates and gathers real local place flags for `MapActionBubbles`. */
export function computePlayerActionBubbleContext(params: {
  readonly mapHost: MapHostHandle | null;
  readonly snapshot: MapSnapshotView | null;
  readonly player: CharacterView | null;
  readonly bottomSafeMarginPx?: number;
  readonly residentCount?: number;
}): {
  readonly screenPos: readonly [number, number] | null;
  readonly pxPerTile: number;
  readonly placeId: string;
  readonly sectId: string | null;
  readonly hasMarket: boolean;
  readonly residentCount: number;
  readonly hasSect: boolean;
  readonly hasAbodeHere: boolean;
} {
  const info = params.mapHost?.mapScene.info();
  const pxPerTile = info?.pxPerTile ?? 1.55;
  const tile = params.snapshot?.player_tile ?? null;
  const placeId = params.player?.location_id ?? "";
  if (tile === null || placeId.length === 0 || params.mapHost === null || info === undefined) {
    return { screenPos: null, pxPerTile, placeId: "", sectId: null, hasMarket: false, residentCount: 0, hasSect: false, hasAbodeHere: false };
  }
  const numId = Number.parseInt(placeId.replace(/^l/i, ""), 10);
  const placePin: MapPlacePin | undefined = Number.isFinite(numId)
    ? params.snapshot?.places.find((p) => p.id === numId)
    : undefined;
  const abode = params.snapshot?.abode_tile ?? null;
  const hasAbodeHere = abode !== null && abode[0] === tile[0] && abode[1] === tile[1];
  const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
  const vh = typeof window !== "undefined" ? window.innerHeight : 720;
  const screenPos = projectMapTileToScreen(
    info,
    [tile[0] + 0.5, tile[1] + 0.5],
    vw,
    vh,
    params.bottomSafeMarginPx ?? MAP_BOTTOM_SAFE_MARGIN_PX,
  );
  const localSectId = placePin?.owner_sect_id && placePin.owner_sect_id.length > 0 ? placePin.owner_sect_id : null;
  return {
    screenPos,
    pxPerTile,
    placeId,
    sectId: localSectId,
    hasMarket: placePin?.has_market === true,
    residentCount: params.residentCount ?? 0,
    hasSect: localSectId !== null,
    hasAbodeHere,
  };
}

/** Routes clicks on floating on-map action bubbles (`market`, `people`, `sect`, `work`, `explore`, `abode`). */
export function routeMapActionBubbleClick(
  kind: LocalActionBubbleKind,
  placeId: string,
  openWindow: (win: string, subject?: string, section?: string) => void,
  openOverlay: (id: string, subject?: string, payload?: unknown) => void,
  sectId?: string | null,
): void {
  if (kind === "market") openWindow("market", placeId);
  else if (kind === "people") openWindow("character_finder", placeId);
  else if (kind === "sect") openWindow("sect", sectId ?? "");
  else if (kind === "abode") openWindow("abode");
  else if (kind === "work") openOverlay("focus_comparison", placeId, { preselectId: "mission" });
  else if (kind === "explore") openOverlay("focus_comparison", placeId, { preselectId: "explore" });
}
