/**
 * Pure v1-parity campaign map click & hover-tooltip router (`map_screen.gd`).
 * Zero React, DOM, and `three` dependencies.
 */

import { projectIconSlot, type MapPlace } from "../../render/map/map_place_marks.js";
import type { MapClickEvent, MapHoverEvent } from "../../render/map/map_scene_interact.js";
import { pickMedallionKind } from "../../render/map/province_picker.js";

export type MapClickAction =
  | {
      readonly kind: "window";
      readonly windowKind: string;
      readonly subject: string;
      readonly section: string;
    }
  | {
      readonly kind: "places";
      readonly subject: string;
    }
  | null;

export interface MapClickRouterOptions {
  readonly observerMode: boolean;
  readonly playerTile?: readonly [number, number] | null | undefined;
  readonly abodeTile?: readonly [number, number] | null | undefined;
  readonly pxPerTile?: number | undefined;
}

/**
 * Resolves a left-click on the campaign map into a v1-parity window/overlay action:
 * 1. Player medallion -> `character` (`""`); in observer mode, opens place if present else `null`.
 * 2. Abode medallion -> `abode` (`""`); in observer mode, opens place if present else `null`.
 * 3. Traveler cluster -> `character` (`sample_person_id`).
 * 4. Place pin -> `provinces` (`works` section) when Great Project emblem is active/completed, else `places_panel` (`l<id>`).
 * 5. Open province land -> `provinces` (`v<id>`).
 */
export function resolveMapClickAction(
  ev: MapClickEvent,
  opts: MapClickRouterOptions,
): MapClickAction {
  const medallion =
    ev.medallionKind !== undefined
      ? ev.medallionKind
      : opts.pxPerTile !== undefined
        ? pickMedallionKind(
            ev.tileX,
            ev.tileY,
            opts.pxPerTile,
            opts.playerTile ?? null,
            opts.abodeTile ?? null,
          )
        : null;

  if (medallion === "player") {
    if (opts.observerMode) {
      return ev.place !== null ? { kind: "places", subject: `l${ev.place.id}` } : null;
    }
    return { kind: "window", windowKind: "character", subject: "", section: "" };
  }
  if (medallion === "abode") {
    if (opts.observerMode) {
      return ev.place !== null ? { kind: "places", subject: `l${ev.place.id}` } : null;
    }
    return { kind: "window", windowKind: "abode", subject: "", section: "" };
  }
  const travelerId = ev.traveler?.sample_person_id;
  if (typeof travelerId === "string" && travelerId.length > 0) {
    return {
      kind: "window",
      windowKind: "character",
      subject: travelerId,
      section: "",
    };
  }
  if (ev.place !== null) {
    if (projectIconSlot(ev.place as MapPlace) !== null && ev.provinceId > 0) {
      return {
        kind: "window",
        windowKind: "provinces",
        subject: `v${ev.provinceId}`,
        section: "works",
      };
    }
    return { kind: "places", subject: `l${ev.place.id}` };
  }
  if (ev.provinceId > 0) {
    return {
      kind: "window",
      windowKind: "provinces",
      subject: `v${ev.provinceId}`,
      section: "",
    };
  }
  return null;
}

/**
 * Resolves the hover tooltip lookup key matching v1 entity priority:
 * place (`l<id>`) > traveler (`sample_person_id`) > province (`v<id>`).
 */
export function resolveMapHoverTooltipKey(ev: MapHoverEvent): string | null {
  if (ev.place !== null) {
    return `l${ev.place.id}`;
  }
  const travelerId = ev.traveler?.sample_person_id;
  if (typeof travelerId === "string" && travelerId.length > 0) {
    return travelerId;
  }
  if (ev.provinceId > 0) {
    return `v${ev.provinceId}`;
  }
  return null;
}

/** Formats the bottom-bar hover caption for the entity under the map cursor. */
export function resolveMapHoverLabel(ev: MapHoverEvent): string {
  if (ev.place !== null) {
    return `${ev.place.name} (${ev.name})`;
  }
  const travelerName = ev.traveler?.sample_name;
  if (typeof travelerName === "string" && travelerName.length > 0) {
    return travelerName;
  }
  return ev.name;
}
