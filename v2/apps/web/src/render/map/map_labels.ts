/**
 * Pure screen-space projected floating label calculator for the campaign atlas.
 *
 * Computes decluttered Great Sect calligraphic banners (with natural 2-line wrapping
 * matching `v1/01_map.png`), 20 region names, and zoomed-in seat labels from real
 * `continent_11_provinces.json` metadata. Strictly zero DOM, zero React, zero Three.js.
 */

import type { MapSnapshotView } from "@ttd/bridge-types";
import type { MapStaticData } from "./map_assets.js";
import type { MapCameraController } from "./map_camera.js";

export type MapLabelKind = "great_sect" | "region" | "seat";

export interface MapFloatingLabel {
  readonly id: string;
  readonly text: string;
  readonly lines: readonly string[];
  readonly kind: MapLabelKind;
  readonly screenX: number;
  readonly screenY: number;
}

const GREAT_SECT_LINES: Readonly<Record<string, readonly string[]>> = {
  prov_bang_tam: ["BĂNG TÂM", "CÁC"],
  prov_lac_ha: ["LẠC HÀ TÔNG"],
  prov_phuong_minh: ["PHƯỢNG MINH", "CUNG"],
  prov_thien_xu: ["THIÊN XU TÔNG"],
  prov_thinh_vu: ["THÍNH VŨ LÂU"],
  prov_thuy_vi: ["THÚY VI TÔNG"],
  prov_tung_dao: ["TÙNG ĐÀO CUNG"],
};

/** Slight cartographic offsets (in tiles) keeping calligraphy clear of bespoke palace rooftops. */
const GREAT_SECT_TILE_OFFSET: Readonly<Record<string, readonly [number, number]>> = {
  prov_thuy_vi: [-24, 18],
  prov_tung_dao: [-6, -20],
  prov_bang_tam: [-18, -2],
  prov_lac_ha: [-32, 16],
  prov_thien_xu: [4, 22],
  prov_phuong_minh: [4, 18],
  prov_thinh_vu: [-12, 22],
};

const REGION_DISPLAY_NAMES: Readonly<Record<number, string>> = {
  1: "Lãnh Nguyệt Lâm",
  2: "Tuyết Hỏa Giác",
  3: "Thanh Loan Lĩnh",
  4: "Thâm Tùng Hải",
  5: "Cửu Khúc Xuyên",
  6: "Dao Quang Lĩnh",
  7: "Ngọc Hồ Sơn",
  8: "Cô Yên Mạc",
  9: "Hàn Sương Châu",
  10: "Cô Vụ Đảo",
  11: "Trường Thiên Nguyên",
  12: "Thu Thủy Loan",
  13: "Ngư Ca Xuyên",
  14: "Thiên Tuyền Nguyên",
  15: "Ngọc Hành Sơn",
  16: "Thê Ngô Lĩnh",
  17: "Triêu Dương Nguyên",
  18: "Tiêu Vũ Lâm",
  19: "Kinh Trập Sơn",
  20: "Đan Huyệt Châu",
};

export interface LabelAnchor {
  readonly id: string;
  readonly text: string;
  readonly lines: readonly string[];
  readonly kind: MapLabelKind;
  readonly tileX: number;
  readonly tileY: number;
  readonly priority: number;
}

interface PlacedRect {
  readonly x0: number;
  readonly y0: number;
  readonly x1: number;
  readonly y1: number;
}

/** Precomputes deterministic atlas label anchors once per loaded `MapStaticData`. */
export function buildMapLabelAnchors(
  staticData: MapStaticData,
  _snapshot: MapSnapshotView | null,
): readonly LabelAnchor[] {
  const anchors: LabelAnchor[] = [];
  const regionSums = new Map<number, { x: number; y: number; count: number }>();

  for (const prov of staticData.provinces) {
    const sum = regionSums.get(prov.region) ?? { x: 0, y: 0, count: 0 };
    sum.x += prov.centre[0];
    sum.y += prov.centre[1];
    sum.count += 1;
    regionSums.set(prov.region, sum);
  }

  for (const prov of staticData.provinces) {
    if (prov.kind === "great_seat") {
      const lines = GREAT_SECT_LINES[prov.key] ?? [prov.name.toUpperCase()];
      const offset = GREAT_SECT_TILE_OFFSET[prov.key] ?? [0, 20];
      const regSum = regionSums.get(prov.region);
      const baseX = regSum !== undefined && regSum.count > 0
        ? prov.centre[0] * 0.55 + (regSum.x / regSum.count) * 0.45
        : prov.centre[0];
      const baseY = regSum !== undefined && regSum.count > 0
        ? prov.centre[1] * 0.55 + (regSum.y / regSum.count) * 0.45
        : prov.centre[1];
      anchors.push({
        id: `sect:${prov.key}`,
        text: lines.join(" "),
        lines,
        kind: "great_sect",
        tileX: baseX + offset[0],
        tileY: baseY + offset[1],
        priority: 300,
      });
    } else if (prov.kind === "minor_seat") {
      anchors.push({
        id: `seat:${prov.key}`,
        text: prov.name,
        lines: [prov.name],
        kind: "seat",
        tileX: prov.centre[0],
        tileY: prov.centre[1] + 9,
        priority: 80,
      });
    }
  }

  for (const [regionId, sum] of regionSums.entries()) {
    const name = REGION_DISPLAY_NAMES[regionId];
    if (name === undefined || sum.count === 0) continue;
    anchors.push({
      id: `region:r${regionId}`,
      text: name,
      lines: [name],
      kind: "region",
      tileX: sum.x / sum.count,
      tileY: sum.y / sum.count,
      priority: 120 + Math.min(40, sum.count),
    });
  }

  anchors.sort((a, b) => b.priority - a.priority || a.id.localeCompare(b.id));
  return anchors;
}

function estimateBox(lines: readonly string[], kind: MapLabelKind): readonly [number, number] {
  const longest = lines.reduce((acc, ln) => Math.max(acc, ln.length), 0);
  const charW = kind === "great_sect" ? 11.2 : kind === "region" ? 6.8 : 5.8;
  const lineH = kind === "great_sect" ? 21 : kind === "region" ? 15 : 14;
  return [Math.max(48, longest * charW + 8), lines.length * lineH + 4];
}

function overlaps(a: PlacedRect, b: PlacedRect): boolean {
  return a.x0 < b.x1 && a.x1 > b.x0 && a.y0 < b.y1 && a.y1 > b.y0;
}

/** Projects and greedily collision-declutters atlas labels into screen space. */
export function projectMapLabels(
  anchors: readonly LabelAnchor[],
  cameraCtrl: MapCameraController,
): readonly MapFloatingLabel[] {
  const cam = cameraCtrl.snapshot();
  const minX = 18;
  const maxX = cam.viewportWidth - 88;
  const minY = 74;
  const maxY = cam.viewportHeight - 96;
  const maxCount = cam.pxPerTile >= 4.2 ? 36 : cam.pxPerTile >= 2.9 ? 20 : 12;

  const placed: PlacedRect[] = [];
  const out: MapFloatingLabel[] = [];

  for (const anchor of anchors) {
    // Match v1's clean continent atlas: show Great Sects boldly, regions from mid zoom, seats close up.
    if (anchor.kind === "region" && cam.pxPerTile < 2.9) continue;
    if (anchor.kind === "seat" && cam.pxPerTile < 4.2) continue;
    if (out.length >= maxCount) break;

    const [sx, sy] = cameraCtrl.tileToScreen(anchor.tileX, anchor.tileY);
    const [w, h] = estimateBox(anchor.lines, anchor.kind);
    const padX = anchor.kind === "great_sect" ? 8 : 6;
    const padY = anchor.kind === "great_sect" ? 4 : 4;
    const rect: PlacedRect = {
      x0: sx - w * 0.5 - padX,
      y0: sy - h * 0.5 - padY,
      x1: sx + w * 0.5 + padX,
      y1: sy + h * 0.5 + padY,
    };

    if (
      anchor.kind !== "great_sect" &&
      (rect.x0 < minX || rect.x1 > maxX || rect.y0 < minY || rect.y1 > maxY)
    ) {
      continue;
    }
    if (rect.x1 < 0 || rect.x0 > cam.viewportWidth || rect.y1 < 50 || rect.y0 > cam.viewportHeight - 10) {
      continue;
    }

    let collides = false;
    for (const prev of placed) {
      if (overlaps(rect, prev)) {
        collides = true;
        break;
      }
    }
    if (collides) continue;

    placed.push(rect);
    out.push({
      id: anchor.id,
      text: anchor.text,
      lines: anchor.lines,
      kind: anchor.kind,
      screenX: Math.round(sx),
      screenY: Math.round(sy),
    });
  }

  return out;
}
