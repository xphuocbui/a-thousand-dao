/**
 * Pure screen-space projected floating label calculator for the campaign atlas.
 *
 * Computes decluttered great-sect banners, 20 region names, and zoomed-in seat labels
 * from real `continent_11_provinces.json` metadata and live `MapSnapshotView` data.
 * Strictly zero DOM, zero React, zero Three.js GPU allocations.
 */

import type { MapSnapshotView } from "@ttd/bridge-types";
import type { MapStaticData } from "./map_assets.js";
import type { MapCameraController } from "./map_camera.js";

export type MapLabelKind = "great_sect" | "region" | "seat";

export interface MapFloatingLabel {
  readonly id: string;
  readonly text: string;
  readonly kind: MapLabelKind;
  readonly screenX: number;
  readonly screenY: number;
}

const GREAT_SECT_DISPLAY_NAMES: Readonly<Record<string, string>> = {
  prov_bang_tam: "Băng Tâm Các",
  prov_lac_ha: "Lạc Hà Tông",
  prov_phuong_minh: "Phượng Minh Cung",
  prov_thien_xu: "Thiên Xu Tông",
  prov_thinh_vu: "Thính Vũ Lâu",
  prov_thuy_vi: "Thúy Vi Tông",
  prov_tung_dao: "Tùng Đào Cung",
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

    if (prov.kind === "great_seat") {
      anchors.push({
        id: `sect:${prov.key}`,
        text: GREAT_SECT_DISPLAY_NAMES[prov.key] ?? prov.name,
        kind: "great_sect",
        tileX: prov.centre[0],
        tileY: prov.centre[1],
        priority: 300,
      });
    } else if (prov.kind === "minor_seat") {
      anchors.push({
        id: `seat:${prov.key}`,
        text: prov.name,
        kind: "seat",
        tileX: prov.centre[0],
        tileY: prov.centre[1],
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
      kind: "region",
      tileX: sum.x / sum.count,
      tileY: sum.y / sum.count,
      priority: 120 + Math.min(40, sum.count),
    });
  }

  anchors.sort((a, b) => b.priority - a.priority || a.id.localeCompare(b.id));
  return anchors;
}

function estimateBox(text: string, kind: MapLabelKind): readonly [number, number] {
  const charW = kind === "great_sect" ? 7.6 : kind === "region" ? 5.8 : 5.4;
  const h = kind === "great_sect" ? 22 : kind === "region" ? 16 : 15;
  return [Math.max(48, text.length * charW + 14), h];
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
  const maxX = cam.viewportWidth - 18;
  const minY = 98;
  const maxY = cam.viewportHeight - 60;
  const maxCount = cam.pxPerTile >= 3.2 ? 36 : 18;

  const placed: PlacedRect[] = [];
  const out: MapFloatingLabel[] = [];

  for (const anchor of anchors) {
    if (anchor.kind === "seat" && cam.pxPerTile < 3.4) continue;
    if (out.length >= maxCount) break;

    const [sx, sy] = cameraCtrl.tileToScreen(anchor.tileX, anchor.tileY);
    const [w, h] = estimateBox(anchor.text, anchor.kind);
    const padX = anchor.kind === "great_sect" ? 6 : 8;
    const padY = anchor.kind === "great_sect" ? 4 : 6;
    const rect: PlacedRect = {
      x0: sx - w * 0.5 - padX,
      y0: sy - h * 0.5 - padY,
      x1: sx + w * 0.5 + padX,
      y1: sy + h * 0.5 + padY,
    };

    if (rect.x0 < minX || rect.x1 > maxX || rect.y0 < minY || rect.y1 > maxY) {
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
      kind: anchor.kind,
      screenX: Math.round(sx),
      screenY: Math.round(sy),
    });
  }

  return out;
}
