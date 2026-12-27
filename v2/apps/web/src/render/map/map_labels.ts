/**
 * Pure screen-space projected floating label calculator for the campaign atlas.
 *
 * Ports v1 `map_view.gd:_compute_realm_anchors` (2-pass Manhattan distance-to-boundary
 * transform + horizontal/vertical run spans on a 2x-downsampled grid) and delegates
 * layout/collision/fade math to `./map_label_layout.ts`.
 * Strictly zero DOM, zero React, zero Three.js.
 */

import type { MapSnapshotView } from "@ttd/bridge-types";
import type { MapStaticData } from "./map_assets.js";
import {
  MAP_BOTTOM_SAFE_MARGIN_PX,
  MAP_GRID_HEIGHT,
  MAP_GRID_WIDTH,
  computeMapRightRailClearancePx,
  type MapCameraController,
} from "./map_camera.js";
import {
  MAX_SECT_FONT_PX,
  buildSeatObstacles,
  estimateBox,
  labelFadeOpacity,
  overlapArea,
  placeGreatSect,
  placeLabelFontSize,
  placeSeatAvoidingHeaders,
  rectFromCenter,
  smoothstep,
  splitTwoLines,
  type LabelAnchor,
  type MapFloatingLabel,
  type MapLabelKind,
  type PlacedRect,
} from "./map_label_layout.js";
import { buildGreatSectSlotMaps, resolvePoliticalColorSlot } from "./map_palettes.js";
import { isAtTile, placeRevealPx, projectIconSlot, type MapPlace } from "./map_place_marks.js";
import { resolvePoliticalHolderId } from "./map_scene_helpers.js";

export type { LabelAnchor, MapFloatingLabel, MapLabelKind };

/** Canonical slot (1..=7) -> key, Hán-Việt lines (EN/VI per `han-viet-terminology.md`), and Hanzi `name_han` (`zh_CN`, `RC607-P1-10`). */
const SLOT_SECT_META: Readonly<
  Record<
    number,
    {
      readonly key: string;
      readonly lines: readonly string[];
      readonly twoLines: readonly string[];
      readonly han: string;
    }
  >
> = {
  1: { key: "thien_xu", lines: ["THIÊN XU TÔNG"], twoLines: ["THIÊN XU", "TÔNG"], han: "天樞宗" },
  2: { key: "tung_dao", lines: ["TÙNG ĐÀO CUNG"], twoLines: ["TÙNG ĐÀO", "CUNG"], han: "松濤宮" },
  3: { key: "lac_ha", lines: ["LẠC HÀ TÔNG"], twoLines: ["LẠC HÀ", "TÔNG"], han: "落霞宗" },
  4: { key: "thinh_vu", lines: ["THÍNH VŨ LÂU"], twoLines: ["THÍNH VŨ", "LÂU"], han: "聽雨樓" },
  5: { key: "bang_tam", lines: ["BĂNG TÂM CÁC"], twoLines: ["BĂNG TÂM", "CÁC"], han: "冰心閣" },
  6: { key: "thuy_vi", lines: ["THÚY VI TÔNG"], twoLines: ["THÚY VI", "TÔNG"], han: "翠微宗" },
  7: { key: "phuong_minh", lines: ["PHƯỢNG MINH", "CUNG"], twoLines: ["PHƯỢNG MINH", "CUNG"], han: "鳳鳴宮" },
};

/** Default region (1..=20) -> canonical Great Sect slot (1..=7) matching `world_continent.json`. */
const DEFAULT_REGION_SLOT: Readonly<Record<number, number>> = {
  1: 2, 2: 6, 3: 6, 4: 2, 5: 2,
  6: 1, 7: 5, 8: 5, 9: 5, 10: 3,
  11: 3, 12: 3, 13: 3, 14: 1, 15: 1,
  16: 7, 17: 7, 18: 4, 19: 4, 20: 7,
};

/** Returns canonical default Great Sect color slot (1..=7) for region ID before live snapshot arrives. */
export function defaultRegionSlot(regionId: number): number {
  return DEFAULT_REGION_SLOT[regionId] ?? 0;
}

const REGION_DISPLAY_NAMES: Readonly<Record<number, string>> = {
  1: "Lãnh Nguyệt Lâm", 2: "Tuyết Hỏa Giác", 3: "Thanh Loan Lĩnh", 4: "Thâm Tùng Hải",
  5: "Cửu Khúc Xuyên", 6: "Dao Quang Lĩnh", 7: "Ngọc Hồ Sơn", 8: "Cô Yên Mạc",
  9: "Hàn Sương Châu", 10: "Cô Vụ Đảo", 11: "Trường Thiên Nguyên", 12: "Thu Thủy Loan",
  13: "Ngư Ca Xuyên", 14: "Thiên Tuyền Nguyên", 15: "Ngọc Hành Sơn", 16: "Thê Ngô Lĩnh",
  17: "Triêu Dương Nguyên", 18: "Tiêu Vũ Lâm", 19: "Kinh Trập Sơn", 20: "Đan Huyệt Châu",
};

/** Exact `name_han` region labels from `assets/data/world_continent.json` for `zh_CN` (`RC607-P1-10`). */
const REGION_HAN_NAMES: Readonly<Record<number, string>> = {
  1: "冷月林", 2: "雪火角", 3: "青巒嶺", 4: "深松海",
  5: "九曲川", 6: "瑤光嶺", 7: "玉壺山", 8: "孤煙漠",
  9: "寒霜洲", 10: "孤鶩島", 11: "長天原", 12: "秋水灣",
  13: "漁歌川", 14: "天璇原", 15: "玉衡山", 16: "棲梧嶺",
  17: "朝陽原", 18: "蕉雨林", 19: "驚蟄山", 20: "丹穴洲",
};

const CJK_DETECT_RE = /[\u3000-\u9fff\uf900-\ufaff]/;

function isZhLocale(locale: string): boolean {
  const norm = locale.trim().toLowerCase();
  return norm === "zh_cn" || norm === "zh-cn" || norm.startsWith("zh");
}

function formatGreatSectLines(
  rawName: string,
): { readonly text: string; readonly lines: readonly string[]; readonly twoLines: readonly string[] } {
  const trimmed = rawName.trim();
  const display = CJK_DETECT_RE.test(trimmed) ? trimmed : trimmed.toLocaleUpperCase();
  const twoLines = splitTwoLines(display);
  return { text: display, lines: [display], twoLines };
}

export interface MapLabelProjectOptions {
  /** When false (default, v1 parity), hides only permanent `village`/`mine` labels. */
  readonly allNames?: boolean;
  /** World tile centres (`tile + 0.5`) of `great_seat` icons treated as occupied obstacle boxes. */
  readonly seatTiles?: readonly (readonly [number, number])[];
  /** Extra screen-space obstacle boxes (player portrait medallion, abode beacon, trade hubs/pills). */
  readonly extraObstacles?: readonly PlacedRect[];
  /** When true (non-political analytical choropleth), great-sect headers use analytical styling. */
  readonly analyticalLens?: boolean;
  /** Bottom HUD safe margin clearance in CSS px (defaults to `cameraCtrl.getBottomSafeMarginPx()` / `112`, `RC607-P1-09`). */
  readonly bottomSafePx?: number;
  /** Currently hovered place ID (`l<id>` -> numeric id) allowed to display its nameplate even at fit zoom (`V04 F10`). */
  readonly hoverPlaceId?: number | null;
}

/** Minimum zoom (px/tile) before unhovered seat nameplates appear (`V04 F10`, `v1/01_map.png` parity). */
export const FIT_ZOOM_SEAT_LABEL_MIN_PX = 4.5;

/** Ports v1 `_compute_realm_anchors` (`map_view.gd:4406`) on a 2x-downsampled per-province ownership grid. */
function computeRealmAnchors(
  staticData: MapStaticData,
  provinceSlot: ReadonlyMap<number, number>,
): Map<
  number,
  {
    readonly tileX: number;
    readonly tileY: number;
    readonly widthTiles: number;
    readonly spanMinX: number;
    readonly spanMaxX: number;
    readonly spanMinY: number;
    readonly spanMaxY: number;
  }
> {
  const step = 2;
  const gw = Math.floor(MAP_GRID_WIDTH / step);
  const gh = Math.floor(MAP_GRID_HEIGHT / step);
  const n = gw * gh;
  const own = new Uint8Array(n);

  for (let gy = 0; gy < gh; gy += 1) {
    const srcRow = gy * step * MAP_GRID_WIDTH;
    const dstRow = gy * gw;
    for (let gx = 0; gx < gw; gx += 1) {
      const provId = staticData.idGrid[srcRow + gx * step] ?? 0;
      if (provId <= 0) continue;
      const slot = provinceSlot.get(provId) ?? 0;
      if (slot >= 1 && slot <= 7) own[dstRow + gx] = slot;
    }
  }

  const dist = new Int32Array(n);
  const runL = new Int32Array(n);
  const runR = new Int32Array(n);
  const runU = new Int32Array(n);
  const runD = new Int32Array(n);

  for (let gy = 0; gy < gh; gy += 1) {
    const ro = gy * gw;
    for (let gx = 0; gx < gw; gx += 1) {
      const idx = ro + gx;
      const oid = own[idx] ?? 0;
      if (oid === 0) continue;
      const onEdge =
        gx === 0 || gy === 0 || gx === gw - 1 || gy === gh - 1 ||
        own[idx - 1] !== oid || own[idx + 1] !== oid ||
        own[idx - gw] !== oid || own[idx + gw] !== oid;
      dist[idx] = onEdge ? 1 : Math.min(dist[idx - 1] ?? 0, dist[idx - gw] ?? 0) + 1;
      runL[idx] = gx > 0 && own[idx - 1] === oid ? (runL[idx - 1] ?? 0) + 1 : 1;
      runU[idx] = gy > 0 && own[idx - gw] === oid ? (runU[idx - gw] ?? 0) + 1 : 1;
    }
    for (let gx = gw - 1; gx >= 0; gx -= 1) {
      const idx = ro + gx;
      const oid = own[idx] ?? 0;
      if (oid !== 0) {
        runR[idx] = gx + 1 < gw && own[idx + 1] === oid ? (runR[idx + 1] ?? 0) + 1 : 1;
      }
    }
  }

  for (let gy = gh - 1; gy >= 0; gy -= 1) {
    const ro = gy * gw;
    for (let gx = gw - 1; gx >= 0; gx -= 1) {
      const idx = ro + gx;
      const oid = own[idx] ?? 0;
      if (oid === 0) continue;
      runD[idx] = gy + 1 < gh && own[idx + gw] === oid ? (runD[idx + gw] ?? 0) + 1 : 1;
      const d = dist[idx] ?? 0;
      if (gy > 0 && gy < gh - 1 && gx > 0 && gx < gw - 1 && d > 1) {
        dist[idx] = Math.min(d, Math.min(dist[idx + 1] ?? 0, dist[idx + gw] ?? 0) + 1);
      }
    }
  }

  const bestScore = new Map<number, number>();
  const bestIdx = new Map<number, number>();
  for (let idx = 0; idx < n; idx += 1) {
    const oid = own[idx] ?? 0;
    if (oid === 0) continue;
    const rl = runL[idx] ?? 0;
    const rr = runR[idx] ?? 0;
    // Exact oracle `map_view.gd:4406` weights: keeps Thiên Xu centered clear of east border & Lạc Hà clear of player start.
    const score =
      (dist[idx] ?? 0) * 3.0 +
      Math.min(rl, rr) * 1.4 +
      Math.min(rl + rr - 1, 80) * 0.35;
    if (!bestScore.has(oid) || score > (bestScore.get(oid) ?? -1)) {
      bestScore.set(oid, score);
      bestIdx.set(oid, idx);
    }
  }

  const out = new Map<
    number,
    {
      readonly tileX: number;
      readonly tileY: number;
      readonly widthTiles: number;
      readonly spanMinX: number;
      readonly spanMaxX: number;
      readonly spanMinY: number;
      readonly spanMaxY: number;
    }
  >();
  for (const [slot, idx] of bestIdx.entries()) {
    const gx = idx % gw;
    const gy = Math.floor(idx / gw);
    const sminX = (gx - ((runL[idx] ?? 1) - 1)) * step;
    const smaxX = (gx + (runR[idx] ?? 1)) * step;
    const sminY = (gy - ((runU[idx] ?? 1) - 1)) * step;
    const smaxY = (gy + (runD[idx] ?? 1)) * step;
    out.set(slot, {
      tileX: gx * step + 0.5,
      tileY: gy * step + 0.5,
      widthTiles: Math.max(8, smaxX - sminX),
      spanMinX: sminX,
      spanMaxX: smaxX,
      spanMinY: sminY,
      spanMaxY: smaxY,
    });
  }
  return out;
}

function placePriority(kind: string, alwaysShow: boolean, hasProject: boolean): number {
  if (alwaysShow) return 115;
  if (hasProject) return 105;
  switch (kind) {
    case "great_seat": return 100;
    case "minor_seat": return 90;
    case "city": return 80;
    case "sect_hall": return 70;
    case "town": return 60;
    case "market": return 55;
    case "village":
    case "mine": return 30;
    default: return 45;
  }
}

/** Snapshot shape tolerated by `buildMapLabelAnchors` (allows older fixtures omitting `sect_labels`/`region_labels`). */
export type MapLabelSnapshotInput = Omit<MapSnapshotView, "sect_labels" | "region_labels"> & {
  readonly sect_labels?: MapSnapshotView["sect_labels"] | undefined;
  readonly region_labels?: MapSnapshotView["region_labels"] | undefined;
};

/** Precomputes deterministic, locale-aware atlas label anchors (`IC-X01` / `RC607-P1-10`). */
export function buildMapLabelAnchors(
  staticData: MapStaticData,
  snapshot: MapLabelSnapshotInput | null,
  fitPx = 1.55,
  locale = "en",
): readonly LabelAnchor[] {
  const anchors: LabelAnchor[] = [];
  const provinceSlot = new Map<number, number>();
  const slotSectIds = new Map<number, string>();
  const regionSums = new Map<number, { x: number; y: number; count: number }>();

  if (snapshot !== null && snapshot.provinces.length > 0) {
    const { greatSlotByHolder, regionMajority } = buildGreatSectSlotMaps(snapshot.provinces);
    for (const cell of snapshot.provinces) {
      const resolved = resolvePoliticalColorSlot(cell, greatSlotByHolder, regionMajority);
      const slot = resolved >= 1 && resolved <= 7 ? resolved : 0;
      provinceSlot.set(cell.id, slot);
      if (slot >= 1 && !slotSectIds.has(slot)) {
        const sid = resolvePoliticalHolderId(cell);
        if (sid !== null) slotSectIds.set(slot, sid);
      }
    }
  } else {
    for (const prov of staticData.provinces) {
      provinceSlot.set(prov.id, DEFAULT_REGION_SLOT[prov.region] ?? 0);
    }
  }

  for (const prov of staticData.provinces) {
    const sum = regionSums.get(prov.region) ?? { x: 0, y: 0, count: 0 };
    sum.x += prov.centre[0];
    sum.y += prov.centre[1];
    sum.count += 1;
    regionSums.set(prov.region, sum);
  }

  const realmAnchors = computeRealmAnchors(staticData, provinceSlot);

  const zh = isZhLocale(locale);
  const sectLabels = snapshot?.sect_labels;
  const regionLabels = snapshot?.region_labels;

  for (const [slot, pos] of realmAnchors.entries()) {
    const meta = SLOT_SECT_META[slot];
    if (meta === undefined) continue;
    const tx = pos.tileX;
    const ty = pos.tileY;
    const holderId = slotSectIds.get(slot);
    const liveOverride =
      sectLabels?.[meta.key] ??
      (holderId !== undefined ? sectLabels?.[holderId] : undefined) ??
      sectLabels?.[`s${slot}`];
    const trimmedOverride = liveOverride?.trim() ?? "";
    const canonicalSectName = meta.lines.join(" ").toLocaleLowerCase();
    // Reject stale cross-locale default names symmetrically on `en/vi <-> zh_CN` switches (`RC7A-P1-09`, `RC15-7A-P2-03`).
    const useOverride =
      trimmedOverride.length > 0 &&
      (zh
        ? CJK_DETECT_RE.test(trimmedOverride) || trimmedOverride.toLocaleLowerCase() !== canonicalSectName
        : trimmedOverride !== meta.han);
    let text: string;
    let lines: readonly string[];
    let twoLines: readonly string[];
    if (useOverride) {
      const formatted = formatGreatSectLines(trimmedOverride);
      text = formatted.text;
      lines = formatted.lines;
      twoLines = formatted.twoLines;
    } else if (zh) {
      const formatted = formatGreatSectLines(meta.han);
      text = formatted.text;
      lines = formatted.lines;
      twoLines = formatted.twoLines;
    } else {
      text = meta.lines.join(" ");
      lines = meta.lines;
      twoLines = meta.twoLines;
    }
    anchors.push({
      id: `sect:${meta.key}`,
      text,
      lines,
      twoLines,
      kind: "great_sect",
      tileX: tx,
      tileY: ty,
      widthTiles: pos.widthTiles,
      spanMinX: pos.spanMinX,
      spanMaxX: pos.spanMaxX,
      spanMinY: pos.spanMinY,
      spanMaxY: pos.spanMaxY,
      priority: 300,
    });
  }

  for (const [regionId, sum] of regionSums.entries()) {
    if (sum.count === 0) continue;
    const liveRegion =
      regionLabels?.[String(regionId)] ?? regionLabels?.[`r${regionId}`];
    const trimmedRegion = liveRegion?.trim() ?? "";
    const canonicalRegionName = (REGION_DISPLAY_NAMES[regionId] ?? "").toLocaleLowerCase();
    // Reject stale cross-locale default region names symmetrically on `en/vi <-> zh_CN` switches (`RC7A-P1-09`, `RC15-7A-P2-03`).
    const useLiveRegion =
      trimmedRegion.length > 0 &&
      (zh
        ? CJK_DETECT_RE.test(trimmedRegion) || trimmedRegion.toLocaleLowerCase() !== canonicalRegionName
        : trimmedRegion !== REGION_HAN_NAMES[regionId]);
    const name = useLiveRegion
      ? trimmedRegion
      : zh
        ? REGION_HAN_NAMES[regionId]
        : REGION_DISPLAY_NAMES[regionId];
    if (name === undefined) continue;
    anchors.push({
      id: `region:r${regionId}`,
      text: name,
      lines: [name],
      kind: "region",
      tileX: sum.x / sum.count + 0.5,
      tileY: sum.y / sum.count + 0.5,
      widthTiles: 60,
      priority: 120 + Math.min(40, sum.count),
    });
  }

  if (snapshot !== null) {
    const playerTile = snapshot.player_tile;
    for (const rawPlace of snapshot.places) {
      const p = rawPlace as MapPlace;
      const isPlayerPlace = isAtTile(p, playerTile);
      const hasProject = projectIconSlot(p) !== null;
      const isCompletedProject = hasProject && p.project_completed === true;
      const alwaysShow = isPlayerPlace || isCompletedProject;
      const baseReveal = placeRevealPx(p, fitPx, isPlayerPlace);
      const revealPx = isCompletedProject ? 0 : hasProject ? Math.min(baseReveal, 6.6) : baseReveal;
      anchors.push({
        id: `seat:${p.id}`,
        text: p.name,
        lines: [p.name],
        kind: "seat",
        placeKind: p.kind,
        tileX: p.tile[0] + 0.5,
        tileY: p.tile[1] + 0.5,
        widthTiles: 30,
        priority: placePriority(p.kind, alwaysShow, hasProject),
        revealPx,
        alwaysShow,
        hasProject,
        isCompletedProject,
      });
    }
  }

  anchors.sort((a, b) => b.priority - a.priority || a.id.localeCompare(b.id));
  return anchors;
}

/**
 * Projects and declutters atlas labels with separate `headerPlaced` (`great_sect`/`region`) and
 * `seatPlaced` (`seat`) sets so fading headers never occlude zoomed seat nameplates (`RC07-P2-02`).
 */
export function projectMapLabels(
  anchors: readonly LabelAnchor[],
  cameraCtrl: MapCameraController,
  options: MapLabelProjectOptions = {},
): readonly MapFloatingLabel[] {
  const cam = cameraCtrl.snapshot();
  const allNames = options.allNames ?? false;
  const analytical = options.analyticalLens ?? false;
  const seatObsList = buildSeatObstacles(options.seatTiles ?? [], cameraCtrl, cam.pxPerTile);
  const seatRects = seatObsList.map((o) => o.rect);
  const extraObstacles = options.extraObstacles ?? [];
  const nearFit = cam.pxPerTile <= cam.fitZoomPx * 1.35;

  const bottomSafePx = options.bottomSafePx ?? cameraCtrl.getBottomSafeMarginPx?.() ?? MAP_BOTTOM_SAFE_MARGIN_PX;
  const minX = 18;
  const maxX = cam.viewportWidth - computeMapRightRailClearancePx(cam.viewportWidth);
  const minY = 92;
  const maxY = cam.viewportHeight - bottomSafePx;
  const regionCap = cam.pxPerTile >= 8.1 ? 24 : 20;
  const seatCap = cam.pxPerTile >= 8.1 ? 48 : 16;

  const headerPlaced: PlacedRect[] = [];
  const seatPlaced: PlacedRect[] = [];
  const out: MapFloatingLabel[] = [];

  // Phase 1: all 7 great-sect headers below 9.6 px/tile (smooth fade 6.6..9.6).
  if (cam.pxPerTile < 9.6) {
    const sectOpacity = Number((1 - smoothstep(6.6, 9.6, cam.pxPerTile)).toFixed(3));
    for (const anchor of anchors) {
      if (anchor.kind !== "great_sect") continue;
      const [sx, sy] = cameraCtrl.tileToScreen(anchor.tileX, anchor.tileY);
      if (!nearFit) {
        const [ew, eh] = estimateBox(anchor.lines, "great_sect", MAX_SECT_FONT_PX);
        if (sx + ew * 0.5 < 0 || sx - ew * 0.5 > cam.viewportWidth || sy + eh * 0.5 < 0 || sy - eh * 0.5 > maxY) continue;
      }
      const result = placeGreatSect(
        anchor, sx, sy, cam.pxPerTile, cam.viewportWidth, cam.viewportHeight,
        nearFit, sectOpacity, analytical, headerPlaced, seatRects, bottomSafePx, extraObstacles,
      );
      if (!nearFit && result.rect.y1 > maxY) continue;
      headerPlaced.push(result.rect);
      out.push(result.label);
    }
  }

  // Phase 2a: region labels (5.0..9.6) collide only with headerPlaced and seat obstacles.
  if (cam.pxPerTile >= 5.0 && cam.pxPerTile < 9.6) {
    const regionOpacity = labelFadeOpacity("region", cam.pxPerTile, false);
    if (regionOpacity > 0.01) {
      let regionsPlaced = 0;
      for (const anchor of anchors) {
        if (anchor.kind !== "region") continue;
        if (regionsPlaced >= regionCap) break;
        const fontSize = placeLabelFontSize("region");
        const [sx, sy] = cameraCtrl.tileToScreen(anchor.tileX, anchor.tileY);
        const [w, h] = estimateBox(anchor.lines, "region", fontSize);
        const rect = rectFromCenter(sx, sy, w, h, 6, 4);
        if (rect.x0 < minX || rect.x1 > maxX || rect.y0 < minY || rect.y1 > maxY) continue;
        if (headerPlaced.some((prev) => overlapArea(rect, prev) > 0)) continue;
        if (seatObsList.some((obs) => overlapArea(rect, obs.rect) > 0)) continue;
        if (extraObstacles.some((obs) => overlapArea(rect, obs) > 0)) continue;
        headerPlaced.push(rect);
        regionsPlaced += 1;
        out.push({
          id: anchor.id, text: anchor.text, lines: anchor.lines, kind: "region",
          screenX: Math.round(sx), screenY: Math.round(sy), fontSize, opacity: regionOpacity,
        });
      }
    }
  }

  // Phase 2b: seat nameplates collide only with seatPlaced and other seats' icon obstacles.
  // Suppress unhovered fit-zoom seat nameplates (`pxPerTile < 4.5`) matching clean v1 `01_map.png` (`V04 F10`).
  const hoveredSeatId = options.hoverPlaceId != null && options.hoverPlaceId > 0 ? `seat:${options.hoverPlaceId}` : null;
  let seatsPlaced = 0;
  for (const anchor of anchors) {
    if (anchor.kind !== "seat") continue;
    const isHoveredSeat = hoveredSeatId !== null && anchor.id === hoveredSeatId;
    if (cam.pxPerTile < FIT_ZOOM_SEAT_LABEL_MIN_PX && !isHoveredSeat) continue;
    const isMinor = anchor.placeKind === "village" || anchor.placeKind === "mine";
    const hasProject = anchor.hasProject === true;
    const isCompletedProject = anchor.isCompletedProject === true;
    if (seatsPlaced >= seatCap && anchor.alwaysShow !== true && !hasProject && !isHoveredSeat) continue;
    if (isMinor && !allNames && anchor.alwaysShow !== true && !hasProject && !isHoveredSeat) continue;
    if (!isCompletedProject && !hasProject && anchor.alwaysShow !== true && !isHoveredSeat && cam.pxPerTile < 8.1) continue;
    if (cam.pxPerTile < (anchor.revealPx ?? 0) && anchor.alwaysShow !== true && !isHoveredSeat) continue;

    const fontSize = placeLabelFontSize("seat", anchor.placeKind);
    const [sx, sy] = cameraCtrl.tileToScreen(anchor.tileX, anchor.tileY);
    const [w, h] = estimateBox(anchor.lines, "seat", fontSize);
    let cx = sx;
    let cy = sy + h * 0.5 + (anchor.placeKind === "great_seat" ? 12 : 6);
    let rect = rectFromCenter(cx, cy, w, h, 6, 4);
    if (cam.pxPerTile < 6.6 && anchor.alwaysShow === true && headerPlaced.length > 0) {
      const placedSeat = placeSeatAvoidingHeaders(
        anchor, sx, sy, w, h, { minX, maxX, minY, maxY }, headerPlaced, seatPlaced, seatObsList,
      );
      if (placedSeat === null) continue;
      cx = placedSeat.cx;
      cy = placedSeat.cy;
      rect = placedSeat.rect;
    } else {
      if (rect.x0 < minX || rect.x1 > maxX || rect.y0 < minY || rect.y1 > maxY) continue;
      if (seatPlaced.some((prev) => overlapArea(rect, prev) > 0)) continue;
      if (seatObsList.some((obs) => Math.hypot(obs.tileX - anchor.tileX, obs.tileY - anchor.tileY) >= 0.01 && overlapArea(rect, obs.rect) > 0)) continue;
    }

    const isFarLandmark = isCompletedProject || hasProject || anchor.alwaysShow === true;
    seatPlaced.push(rect);
    seatsPlaced += 1;
    out.push({
      id: anchor.id, text: anchor.text, lines: anchor.lines, kind: "seat",
      screenX: Math.round(cx), screenY: Math.round(cy), fontSize,
      opacity: labelFadeOpacity("seat", cam.pxPerTile, isFarLandmark),
    });
  }

  return out;
}
