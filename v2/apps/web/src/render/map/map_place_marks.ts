/**
 * Pure rules for how a map place is drawn (v1 `map_view.gd` place pass): which atlas picture, how
 * large, from what zoom, and which plinth, shadow, or diamond goes with it.
 * Zero `three`, DOM, and React dependencies.
 */

import type { MapPlacePin } from "@ttd/bridge-types";

/** Great Project fields; absent until the host sends them, so every read must tolerate `undefined`. */
export type MapPlace = MapPlacePin & {
  readonly project_key?: string | null | undefined;
  readonly project_stage?: number | null | undefined;
  readonly project_completed?: boolean | null | undefined;
};

const PLACE_SYMBOL_IDS: readonly string[] = [
  "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16",
  "17", "18", "19", "20", "21", "22", "23", "24", "25", "26", "27", "28", "29", "184",
  "193", "214", "230", "260", "263", "284", "302", "330", "337", "359", "361", "364",
  "367", "372", "376", "406", "423", "427", "441", "449", "519", "527", "537", "558",
  "565", "874", "948", "1013", "1063", "1105", "1110", "1262", "1328",
];

/** Built-place kinds with a painted icon: atlas slot equals the array index, `px` is the v1 screen size. */
const KIND_ICONS = [
  { kind: "great_seat", px: 74 },
  { kind: "minor_seat", px: 58 },
  { kind: "sect_hall", px: 50 },
  { kind: "city", px: 64 },
  { kind: "market", px: 48 },
  { kind: "town", px: 46 },
  { kind: "village", px: 32 },
] as const;
/** Great Projects, in the atlas slots that follow the place kinds and `mine.png`. */
export const PROJECT_KEYS = [
  "dan_lo", "hai_de", "ho_thanh_dai_tran", "linh_dien", "linh_mach_cu", "tang_kinh_cac",
  "thien_the", "thuong_hoi_quan", "tinh_that", "tu_linh_dai_tran",
] as const;
const FIRST_PROJECT_SLOT = KIND_ICONS.length + 1;
const FIRST_BESPOKE_SLOT = FIRST_PROJECT_SLOT + PROJECT_KEYS.length;

/** All 81 pictures in atlas order. */
export const ALL_SYMBOL_URLS: readonly string[] = [
  ...KIND_ICONS.map((k) => `/assets/map/symbols/${k.kind}.png`),
  "/assets/map/symbols/mine.png",
  ...PROJECT_KEYS.map((k) => `/assets/map/symbols/gp_${k}.png`),
  ...PLACE_SYMBOL_IDS.map((id) => `/assets/map/symbols/places/${id}.png`),
];

const BESPOKE_SLOT_BY_ID: ReadonlyMap<string, number> = new Map(PLACE_SYMBOL_IDS.map((id, i) => [id, FIRST_BESPOKE_SLOT + i]));

export const FAR_SEAT_PX = 40;
const LANDMARK_BESPOKE_PX = 48;
const PROJECT_COMPLETED_PX = 69;
const PROJECT_PARTIAL_PX = 56;

/** Atlas slot of a place's picture, or null when it is drawn as a diamond (mines, veins, natural landmarks). */
export function placeIconSlot(place: Pick<MapPlace, "id" | "kind">): number | null {
  if (place.kind === "mine") return null;
  const bespoke = BESPOKE_SLOT_BY_ID.get(String(place.id));
  if (bespoke !== undefined) return bespoke;
  const kind = KIND_ICONS.findIndex((k) => k.kind === place.kind);
  return kind < 0 ? null : kind;
}

/** Atlas slot of the Great Project standing at a place (stage 1 or later), or null. */
export function projectIconSlot(place: MapPlace): number | null {
  const key = place.project_key?.replace(/^gp_/, "");
  if (key === undefined || ((place.project_stage ?? 0) < 1 && place.project_completed !== true)) return null;
  const i = PROJECT_KEYS.findIndex((k) => k === key);
  return i < 0 ? null : FIRST_PROJECT_SLOT + i;
}

/** v1 `_label_rank`: 0 seats and cities, 1 towns and halls, 2 landmarks, 3 villages and mines. */
export function placeRank(kind: string): 0 | 1 | 2 | 3 {
  switch (kind) {
    case "great_seat":
    case "city":
      return 0;
    case "minor_seat":
    case "town":
    case "sect_hall":
    case "market":
      return 1;
    case "village":
    case "mine":
      return 3;
    default:
      return 2;
  }
}

/** v1 `_place_reveal_px`: zoom (px per tile) from which a place shows; 0 = always. */
export function placeRevealPx(place: Pick<MapPlace, "kind">, fitPx: number, isPlayerPlace = false): number {
  if (isPlayerPlace || place.kind === "great_seat") return 0;
  switch (place.kind) {
    case "minor_seat":
    case "sect_hall":
    case "city":
      return fitPx * 1.35;
    case "town":
    case "market":
      return Math.min(6.6, fitPx * 1.65);
    case "village":
    case "mine":
      return 10.5;
    default:
      return 8;
  }
}

const RANK_SCALE = [1.35, 1.1, 0.8, 0.6] as const;
const RANK_ALPHA = [1, 1, 0.8, 0.6] as const;
const DOT_RADIUS_PX = 3;
const UNLABELLED_VILLAGE_ALPHA = 0.62;

export type MarkShape = "seatPlinth" | "iconShadow" | "majorDiamond" | "placeDiamond" | "landmarkDiamond" | "mineDiamond";

export interface GroundMark {
  readonly shape: MarkShape;
  /** Icon side for plinths and shadows, radius for diamonds. */
  readonly farPx: number;
  readonly nearPx: number;
  readonly farAlpha: number;
  readonly nearAlpha: number;
}

export interface PlaceIcon {
  readonly slot: number;
  readonly farPx: number;
  readonly nearPx: number;
  readonly farAlpha: number;
  readonly nearAlpha: number;
  /** Share of the picture above the place's tile. */
  readonly anchor: number;
  readonly tint: readonly [number, number, number];
}

export interface PlaceMarks {
  readonly revealPx: number;
  readonly icons: readonly PlaceIcon[];
  readonly marks: readonly GroundMark[];
}

export interface PlaceMarkContext {
  readonly fitPx: number;
  readonly allNames: boolean;
  readonly isPlayerPlace: boolean;
  /** The Great Projects lens: monuments stand out, everything else steps back. */
  readonly emphasizeMonuments: boolean;
}

const WHITE = [1, 1, 1] as const;

/** Everything drawn for one place. Icons fade in with the painted relief; diamonds stand in before that. */
export function placeMarks(place: MapPlace, ctx: PlaceMarkContext): PlaceMarks {
  const { kind } = place;
  const slot = placeIconSlot(place);
  const project = projectIconSlot(place);
  const rank = placeRank(kind);
  const labelled = (kind !== "village" && kind !== "mine") || ctx.allNames || ctx.isPlayerPlace;
  const monument = kind === "great_seat" || project !== null;
  const boost = ctx.emphasizeMonuments && monument ? 1.28 : 1;
  const dim = ctx.emphasizeMonuments && !monument ? 0.62 : 1;
  const icons: PlaceIcon[] = [];
  const marks: GroundMark[] = [];
  // A project replaces the place's own picture on the relief, and leaves it alone on the far map.
  const ownNear = project === null ? 1 : 0;
  const projectDone = project !== null && place.project_completed === true;

  if (kind === "great_seat") {
    const farPx = FAR_SEAT_PX * boost;
    const nearPx = 74 * boost;
    marks.push({ shape: "seatPlinth", farPx, nearPx, farAlpha: 1, nearAlpha: ownNear });
    icons.push({ slot: slot ?? 0, farPx, nearPx, farAlpha: 1, nearAlpha: ownNear, anchor: 0.9, tint: WHITE });
  } else if (slot !== null) {
    const px = KIND_ICONS.find((k) => k.kind === kind)?.px ?? LANDMARK_BESPOKE_PX;
    const nearAlpha = (kind !== "village" ? 1 : labelled ? 0.86 : UNLABELLED_VILLAGE_ALPHA) * dim * ownNear;
    if (nearAlpha > 0) {
      marks.push({ shape: "iconShadow", farPx: px, nearPx: px, farAlpha: 0, nearAlpha });
      icons.push({ slot, farPx: px, nearPx: px, farAlpha: 0, nearAlpha, anchor: 0.92, tint: labelled ? WHITE : [0.93, 0.89, 0.8] });
    }
    if (!projectDone) {
      marks.push({
        shape: kind === "minor_seat" || kind === "sect_hall" || kind === "city" ? "majorDiamond" : "placeDiamond",
        farPx: DOT_RADIUS_PX * RANK_SCALE[rank], nearPx: DOT_RADIUS_PX, farAlpha: RANK_ALPHA[rank] * dim, nearAlpha: dim,
      });
    }
  } else if (!projectDone) {
    marks.push(labelled
      ? { shape: "landmarkDiamond", farPx: DOT_RADIUS_PX * RANK_SCALE[rank], nearPx: DOT_RADIUS_PX * 0.95, farAlpha: RANK_ALPHA[rank] * dim, nearAlpha: 0.92 * dim * ownNear }
      : { shape: "mineDiamond", farPx: DOT_RADIUS_PX * RANK_SCALE[rank] * 0.78, nearPx: DOT_RADIUS_PX * 0.72, farAlpha: 0.546 * dim, nearAlpha: 0.546 * dim * ownNear });
  }

  if (project !== null) {
    const done = place.project_completed === true;
    const px = (done ? PROJECT_COMPLETED_PX : PROJECT_PARTIAL_PX) * boost;
    // A finished project is a landmark of the whole continent, except where a great seat already stands.
    const farAlpha = done && kind !== "great_seat" ? 1 : 0;
    const farPx = done ? FAR_SEAT_PX * boost : px;
    marks.push({ shape: "iconShadow", farPx, nearPx: px, farAlpha, nearAlpha: 1 });
    icons.push({ slot: project, farPx, nearPx: px, farAlpha, nearAlpha: done ? 1 : 0.95, anchor: 0.9, tint: done ? [1, 0.99, 0.92] : [0.93, 0.9, 0.85] });
  }
  const reveal = placeRevealPx(place, ctx.fitPx, ctx.isPlayerPlace);
  const projectReveal = place.project_completed === true && project !== null ? 0 : 6.6;
  return { revealPx: project === null ? reveal : Math.min(reveal, projectReveal), icons, marks };
}

/** The place the player stands at: a pin on their exact tile. */
export function isAtTile(place: Pick<MapPlacePin, "tile">, tile: readonly [number, number] | null | undefined): boolean {
  return tile !== null && tile !== undefined && place.tile[0] === tile[0] && place.tile[1] === tile[1];
}
