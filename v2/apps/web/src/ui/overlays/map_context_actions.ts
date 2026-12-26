/**
 * Pure subject-resolution, action-eligibility, outliner-pin, positioning, and `.po` label
 * helpers extracted from `MapContextMenu.tsx` (`<= 600` LOC pre-edit split).
 *
 * Covers `RC607-P1-05` (RMB drag + canvas-hit guard), `RC607-P1-06` + `HO601-12` (clicked
 * subject integrity + schema-strict `OutlinerPinDto` with `p* -> "person"`), `RC607-P1-07`
 * (Observer Mode mortal action gating), `RC607-P2-04` (Teleport, Tile Details, self-tile,
 * `can_blink`, `is_player_abode`), `RC607-P2-08` (`.po` `tLabel` routing), and `RC607-P3-08`
 * (oracle `(12, 8)` cursor offset).
 */

import type { FrontendBlock, OutlinerPinDto } from "@ttd/bridge-types";
import { tLabel } from "../components/window_runtime.js";

/** Exact teleport-array place IDs from `assets/data/world_continent.json` (`arrays`). */
export const TELEPORT_ARRAY_PLACE_IDS: ReadonlySet<string> = new Set([
  "l30", "l32", "l35", "l39", "l40", "l41", "l42",
]);

/** Dao Do capability ID (`21`) granting Blink Mark / Thuấn Di Ấn (`IC-W14-M1-02`, `RC7A-P3-05`). */
export const BLINK_MARK_CAPABILITY_ID = 21;

/** Legacy Dao Do node ID fallback when `DaoDoView.capabilities` is absent/empty (`RC7A-P3-05`). */
export const BLINK_MARK_NODE_ID = 5365;

/** Resolves Blink Mark unlock from `DaoDoView.capabilities` (`21`) with legacy `5365` node fallback (`RC7A-P3-05`). */
export function hasBlinkMarkCapability(dao: {
  readonly capabilities?: readonly number[] | undefined;
  readonly open_nodes?: readonly number[] | undefined;
}): boolean {
  if (Array.isArray(dao.capabilities) && dao.capabilities.length > 0) {
    return dao.capabilities.includes(BLINK_MARK_CAPABILITY_ID);
  }
  return Array.isArray(dao.open_nodes) && dao.open_nodes.includes(BLINK_MARK_NODE_ID);
}

/** Settlement place kinds occupied by non-player populations (ineligible for Claim Abode). */
export const SETTLEMENT_PLACE_KINDS: ReadonlySet<string> = new Set([
  "great_seat", "minor_seat", "sect_hall", "city", "town", "market", "village",
]);

/** Oracle `(12, 8)` px cursor offset preventing accidental row-1 hover/click (`RC607-P3-08`). */
export const MAP_CONTEXT_CURSOR_OFFSET_X = 12;
export const MAP_CONTEXT_CURSOR_OFFSET_Y = 8;
/** Right-drag threshold in CSS px matching `DRAG_THRESHOLD_PX` (`RC607-P1-05`). */
export const MAP_CONTEXT_RIGHT_DRAG_PX = 10;

export interface MapContextPayload {
  readonly x?: number;
  readonly y?: number;
  readonly provinceId?: string;
  readonly placeId?: string;
  readonly placeKind?: string;
  readonly sectId?: string;
  readonly travelerId?: string;
  readonly travelerName?: string;
  readonly traveler?: {
    readonly sample_person_id?: string | null;
    readonly sample_name?: string;
    readonly person_id?: string;
    readonly name?: string;
  } | null;
  readonly place?: {
    readonly id?: number;
    readonly kind?: string;
    readonly name?: string;
    readonly has_market?: boolean;
  } | null;
  readonly label?: string;
  readonly tile?: readonly [number, number];
  readonly playerTile?: readonly [number, number] | null;
  readonly abodeTile?: readonly [number, number] | null;
  readonly canBlink?: boolean;
  readonly canTeleport?: boolean;
  readonly isPlayerAbode?: boolean;
  readonly onOpenPlaces?: (placeId: string) => void;
}

export function parseMapContextPayload(payload: unknown): MapContextPayload {
  if (typeof payload !== "object" || payload === null) return {};
  return payload as MapContextPayload;
}

/** Maps an entity ID prefix to its canonical `OutlinerPinDto.kind` (`HO601-12`). */
export function inferOutlinerPinKind(pinId: string): string {
  if (pinId.startsWith("p")) return "person";
  if (pinId.startsWith("l")) return "place";
  if (pinId.startsWith("s")) return "sect";
  return "province";
}

export interface OutlinerPinUpdateResult {
  readonly capped: boolean;
  readonly removing: boolean;
  readonly nextPins: readonly string[];
  readonly nextStructured: readonly OutlinerPinDto[];
}

/**
 * Pure Outliner pin toggle builder producing schema-strict `OutlinerPinDto` entries
 * (strictly `{ id, kind }`, zero undeclared `label`, `p* -> "person"` — `HO601-12`).
 */
export function buildUpdatedOutlinerPins(
  frontend: Pick<FrontendBlock, "outliner_pins" | "outliner_pins_structured">,
  targetPin: string,
  maxPins: number,
): OutlinerPinUpdateResult {
  const existing = frontend.outliner_pins;
  const removing = existing.includes(targetPin);
  if (!removing && existing.length >= maxPins) {
    return {
      capped: true,
      removing: false,
      nextPins: existing,
      nextStructured: frontend.outliner_pins_structured,
    };
  }
  const nextPins = removing
    ? existing.filter((id) => id !== targetPin)
    : [...existing, targetPin];
  const nextStructured: OutlinerPinDto[] = removing
    ? frontend.outliner_pins_structured.filter((p) => p.id !== targetPin)
    : frontend.outliner_pins_structured.some((p) => p.id === targetPin)
      ? [...frontend.outliner_pins_structured]
      : [
          ...frontend.outliner_pins_structured,
          { id: targetPin, kind: inferOutlinerPinKind(targetPin) },
        ];
  return { capped: false, removing, nextPins, nextStructured };
}

export interface MapContextSubjectInput {
  readonly subject: string;
  readonly ctx: MapContextPayload;
  readonly provinceSeatId: string;
  readonly observerModeActive: boolean;
  readonly playerLocationId: string | null;
  readonly playerAbodePlaceId: string | null;
  readonly playerHasBlinkMark: boolean;
}

export interface MapContextActionState {
  readonly provinceId: string;
  /** Strictly the clicked place (`ctx.placeId` or `l*` subject) — NEVER hijacked by `provinceSeatId`. */
  readonly clickedPlaceId: string;
  /** Optional resolved province seat used only for secondary province-seat inspection/market. */
  readonly provinceSeatId: string;
  readonly sectId: string;
  readonly travelerId: string;
  readonly travelerName: string;
  /** Strictly anchored to clicked subject (`clickedPlaceId || travelerId || provinceId`, `RC7A-P1-05`). */
  readonly pinId: string;
  readonly marketTarget: string;
  readonly abodeTileArg: string;
  readonly isSelfTile: boolean;
  readonly isPlayerAbode: boolean;
  readonly isWildOrUnheldTile: boolean;
  readonly showTileDetails: boolean;
  readonly canTravel: boolean;
  readonly canBlink: boolean;
  readonly canTeleport: boolean;
  readonly showTeleportRow: boolean;
  readonly canOpenAbode: boolean;
  readonly canClaimAbode: boolean;
  readonly canActAbode: boolean;
  readonly canWatchTarget: boolean;
  readonly watchTargetKind: "place" | "sect" | null;
  readonly watchTargetId: string;
}

function tilesEqual(
  a: readonly [number, number] | null | undefined,
  b: readonly [number, number] | null | undefined,
): boolean {
  return a != null && b != null && a[0] === b[0] && a[1] === b[1];
}

function nonEmpty(value: string | undefined, fallback: string): string {
  const trimmed = value?.trim() ?? "";
  return trimmed.length > 0 ? trimmed : fallback;
}

/**
 * Computes deterministic action targets and eligibility predicates for `MapContextMenu`.
 * Keeps `pinId`, Travel, Blink, Teleport, and Abode strictly anchored to the clicked subject
 * (`RC607-P1-06`, `RC607-P1-07`, `RC607-P2-04`, `RC7A-P1-05`, `RC7A-P3-03`, `RC7A-P3-06`).
 */
export function computeMapContextActions(input: MapContextSubjectInput): MapContextActionState {
  const { subject, ctx, provinceSeatId, observerModeActive, playerLocationId, playerAbodePlaceId, playerHasBlinkMark } = input;
  const provinceId = nonEmpty(ctx.provinceId, subject.startsWith("v") ? subject : "");
  const clickedPlaceId = nonEmpty(ctx.placeId, subject.startsWith("l") ? subject : "");
  const sectId = nonEmpty(ctx.sectId, subject.startsWith("s") ? subject : "");
  const travelerId = nonEmpty(ctx.travelerId, nonEmpty(ctx.traveler?.sample_person_id ?? undefined, nonEmpty(ctx.traveler?.person_id, "")));
  const travelerName = nonEmpty(ctx.travelerName, nonEmpty(ctx.traveler?.sample_name, nonEmpty(ctx.traveler?.name, travelerId)));
  const placeKind = nonEmpty(ctx.placeKind, nonEmpty(ctx.place?.kind, ""));
  const abodeTileArg = ctx.tile !== undefined ? `${ctx.tile[0]},${ctx.tile[1]}` : "";

  const pinId = clickedPlaceId || travelerId || provinceId;
  const marketTarget = clickedPlaceId.startsWith("l")
    ? clickedPlaceId
    : sectId.startsWith("s")
      ? `mk:${sectId}`
      : provinceSeatId.startsWith("l")
        ? provinceSeatId
        : "";

  const isSelfTile =
    (clickedPlaceId.length > 0 && playerLocationId !== null && playerLocationId === clickedPlaceId) ||
    tilesEqual(ctx.playerTile, ctx.tile);

  const isPlayerAbode =
    ctx.isPlayerAbode === true ||
    (clickedPlaceId.length > 0 && playerAbodePlaceId !== null && playerAbodePlaceId === clickedPlaceId) ||
    tilesEqual(ctx.abodeTile, ctx.tile);

  // Fail closed when a clicked place omits `placeKind` so Claim Abode never enables on unknown settlements (`RC7A-P1-05`).
  const isOccupiedSettlement =
    clickedPlaceId.length > 0 &&
    !isPlayerAbode &&
    (placeKind.length === 0 || SETTLEMENT_PLACE_KINDS.has(placeKind));
  const isWildOrUnheldTile = clickedPlaceId.length === 0;
  // Gate Tile Details strictly on land provinces (`provinceId.length > 0`) so open ocean hides it (`RC7A-P3-03`).
  const showTileDetails = isWildOrUnheldTile && provinceId.length > 0;

  const canActAsMortal = !observerModeActive;
  const hasClickablePlace = clickedPlaceId.startsWith("l");
  const canTravel = canActAsMortal && hasClickablePlace && !isSelfTile;
  const effectiveCanBlink = ctx.canBlink ?? playerHasBlinkMark;
  const canBlink = canActAsMortal && hasClickablePlace && !isSelfTile && effectiveCanBlink;

  const destHasArray = hasClickablePlace && TELEPORT_ARRAY_PLACE_IDS.has(clickedPlaceId);
  const originHasArray = playerLocationId !== null && TELEPORT_ARRAY_PLACE_IDS.has(playerLocationId);
  const effectiveCanTeleport = ctx.canTeleport ?? (destHasArray && originHasArray);
  const showTeleportRow = hasClickablePlace && (destHasArray || ctx.canTeleport !== undefined);
  const canTeleport = canActAsMortal && hasClickablePlace && !isSelfTile && effectiveCanTeleport;

  const canOpenAbode = canActAsMortal && isPlayerAbode;
  const canClaimAbode =
    canActAsMortal &&
    !isPlayerAbode &&
    !isOccupiedSettlement &&
    abodeTileArg.length > 0 &&
    (provinceId.length > 0 || clickedPlaceId.length > 0);
  const canActAbode = canOpenAbode || canClaimAbode;

  const watchTargetKind: "place" | "sect" | null = clickedPlaceId.startsWith("l")
    ? "place"
    : sectId.startsWith("s")
      ? "sect"
      : null;
  const watchTargetId = watchTargetKind === "place" ? clickedPlaceId : watchTargetKind === "sect" ? sectId : "";

  return {
    provinceId,
    clickedPlaceId,
    provinceSeatId,
    sectId,
    travelerId,
    travelerName,
    pinId,
    marketTarget,
    abodeTileArg,
    isSelfTile,
    isPlayerAbode,
    isWildOrUnheldTile,
    showTileDetails,
    canTravel,
    canBlink,
    canTeleport,
    showTeleportRow,
    canOpenAbode,
    canClaimAbode,
    canActAbode,
    canWatchTarget: watchTargetKind !== null,
    watchTargetKind,
    watchTargetId,
  };
}

/**
 * Guards outside-RMB repick against right-drag pans (`> 10 px`) and non-canvas HUD/drawer hits
 * (`RC607-P1-05`).
 */
export function shouldAllowOutsideRepick(params: {
  readonly rightDragged: boolean;
  readonly downPos: { readonly x: number; readonly y: number } | null;
  readonly clientX: number;
  readonly clientY: number;
  readonly hitElement: Element | null;
}): boolean {
  if (params.rightDragged) return false;
  if (
    params.downPos !== null &&
    Math.hypot(params.clientX - params.downPos.x, params.clientY - params.downPos.y) > MAP_CONTEXT_RIGHT_DRAG_PX
  ) {
    return false;
  }
  if (params.hitElement === null) return false;
  return params.hitElement.tagName.toUpperCase() === "CANVAS";
}

/**
 * Computes oracle-aligned `(12, 8)` cursor-offset context menu position clamped inside the viewport
 * (`RC607-P3-08`).
 */
export function computeMapContextPosition(
  rawX: number | undefined,
  rawY: number | undefined,
  menuW: number,
  menuH: number,
  vpW: number,
  vpH: number,
): { readonly left: number; readonly top: number } {
  const anchorX = rawX !== undefined ? rawX + MAP_CONTEXT_CURSOR_OFFSET_X : vpW / 2 - menuW / 2;
  const anchorY = rawY !== undefined ? rawY + MAP_CONTEXT_CURSOR_OFFSET_Y : vpH / 2 - menuH / 2;
  const flippedX =
    rawX !== undefined && anchorX + menuW + 12 > vpW
      ? rawX - menuW - MAP_CONTEXT_CURSOR_OFFSET_X
      : anchorX;
  const flippedY =
    rawY !== undefined && anchorY + menuH + 12 > vpH
      ? rawY - menuH - MAP_CONTEXT_CURSOR_OFFSET_Y
      : anchorY;
  return {
    left: Math.max(12, Math.min(Math.max(12, vpW - menuW - 12), flippedX)),
    top: Math.max(12, Math.min(Math.max(12, vpH - menuH - 12), flippedY)),
  };
}

/** `.po`-backed label resolver for `MapContextMenu` (`RC607-P2-08`). */
export function ctxText(key: string, en: string, vi: string, zh: string): string {
  return tLabel(key, en, vi, zh);
}
