/**
 * Pure screen-space projected floating label calculator for the campaign atlas.
 *
 * Ports v1 `map_view.gd:_compute_realm_anchors` (2-pass Manhattan distance-to-boundary
 * transform + horizontal/vertical run spans on a 2x-downsampled grid) so all 7 Great Sect
 * names sit squarely inside their true territory landmass with zero hand-tuned offsets.
 * Strictly zero DOM, zero React, zero Three.js.
 */

import type { MapSnapshotView } from "@ttd/bridge-types";
import type { MapStaticData } from "./map_assets.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, type MapCameraController } from "./map_camera.js";

export type MapLabelKind = "great_sect" | "region" | "seat";

export interface MapFloatingLabel {
  readonly id: string;
  readonly text: string;
  readonly lines: readonly string[];
  readonly kind: MapLabelKind;
  readonly screenX: number;
  readonly screenY: number;
  readonly fontSize: number;
}

/** Canonical slot (1..=7) -> uppercase wrapped display lines matching v1 `01_map.png`. */
const SLOT_SECT_META: Readonly<Record<number, { readonly key: string; readonly lines: readonly string[] }>> = {
  1: { key: "thien_xu", lines: ["THIÊN XU TÔNG"] },
  2: { key: "tung_dao", lines: ["TÙNG ĐÀO CUNG"] },
  3: { key: "lac_ha", lines: ["LẠC HÀ TÔNG"] },
  4: { key: "thinh_vu", lines: ["THÍNH VŨ LÂU"] },
  5: { key: "bang_tam", lines: ["BĂNG TÂM", "CÁC"] },
  6: { key: "thuy_vi", lines: ["THÚY VI TÔNG"] },
  7: { key: "phuong_minh", lines: ["PHƯỢNG MINH", "CUNG"] },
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

export interface LabelAnchor {
  readonly id: string;
  readonly text: string;
  readonly lines: readonly string[];
  readonly kind: MapLabelKind;
  readonly tileX: number;
  readonly tileY: number;
  readonly widthTiles: number;
  readonly priority: number;
}

interface PlacedRect {
  readonly x0: number;
  readonly y0: number;
  readonly x1: number;
  readonly y1: number;
}

/** Ports v1 `_compute_realm_anchors` on a 2x-downsampled ownership grid. */
function computeRealmAnchors(
  staticData: MapStaticData,
  regionSlot: ReadonlyMap<number, number>,
): Map<number, { readonly tileX: number; readonly tileY: number; readonly widthTiles: number }> {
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
      const meta = staticData.provinceById.get(provId);
      if (meta === undefined) continue;
      const slot = regionSlot.get(meta.region) ?? 0;
      if (slot >= 1 && slot <= 7) own[dstRow + gx] = slot;
    }
  }

  const dist = new Int32Array(n);
  const runL = new Int32Array(n);
  const runR = new Int32Array(n);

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
    const score = (dist[idx] ?? 0) * 3.0 + Math.min(rl, rr) * 1.4 + Math.min(rl + rr - 1, 80) * 0.35;
    if (!bestScore.has(oid) || score > (bestScore.get(oid) ?? -1)) {
      bestScore.set(oid, score);
      bestIdx.set(oid, idx);
    }
  }

  const out = new Map<number, { readonly tileX: number; readonly tileY: number; readonly widthTiles: number }>();
  for (const [slot, idx] of bestIdx.entries()) {
    const gx = idx % gw;
    const gy = Math.floor(idx / gw);
    const sminX = (gx - ((runL[idx] ?? 1) - 1)) * step;
    const smaxX = (gx + (runR[idx] ?? 1)) * step;
    out.set(slot, {
      tileX: gx * step + 0.5,
      tileY: gy * step + 0.5,
      widthTiles: Math.max(8, smaxX - sminX),
    });
  }
  return out;
}

/** Precomputes deterministic atlas label anchors matching v1's landmass interior algorithm. */
export function buildMapLabelAnchors(
  staticData: MapStaticData,
  snapshot: MapSnapshotView | null,
): readonly LabelAnchor[] {
  const anchors: LabelAnchor[] = [];
  const regionSlot = new Map<number, number>();
  const regionSums = new Map<number, { x: number; y: number; count: number }>();

  for (const [rid, slot] of Object.entries(DEFAULT_REGION_SLOT)) {
    regionSlot.set(Number(rid), slot);
  }
  if (snapshot !== null) {
    for (const cell of snapshot.provinces) {
      if (cell.region_id > 0 && cell.color_slot >= 1 && cell.color_slot <= 7) {
        regionSlot.set(cell.region_id, cell.color_slot);
      }
    }
  }

  for (const prov of staticData.provinces) {
    const sum = regionSums.get(prov.region) ?? { x: 0, y: 0, count: 0 };
    sum.x += prov.centre[0];
    sum.y += prov.centre[1];
    sum.count += 1;
    regionSums.set(prov.region, sum);
  }

  const realmAnchors = computeRealmAnchors(staticData, regionSlot);
  const liveSeats: Array<{ readonly x: number; readonly y: number }> = [];
  if (snapshot !== null) {
    for (const p of snapshot.places) {
      if (p.kind === "great_seat") {
        liveSeats.push({ x: p.tile[0] + 0.5, y: p.tile[1] + 0.5 });
      }
    }
  }

  for (const [slot, pos] of realmAnchors.entries()) {
    const meta = SLOT_SECT_META[slot];
    if (meta === undefined) continue;
    // Nudge slightly clear of a live seat directly overlapping the landmass anchor (v1 collision polish).
    const tx = pos.tileX;
    let ty = pos.tileY;
    for (const seat of liveSeats) {
      const dx = tx - seat.x;
      const dy = ty - seat.y;
      if (Math.abs(dx) < 30 && Math.abs(dy) < 16) {
        ty += dy >= 0 ? 18 : -18;
      }
    }
    anchors.push({
      id: `sect:${meta.key}`,
      text: meta.lines.join(" "),
      lines: meta.lines,
      kind: "great_sect",
      tileX: tx,
      tileY: ty,
      widthTiles: pos.widthTiles,
      priority: 300,
    });
  }

  for (const [regionId, sum] of regionSums.entries()) {
    const name = REGION_DISPLAY_NAMES[regionId];
    if (name === undefined || sum.count === 0) continue;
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
    for (const p of snapshot.places) {
      if (p.kind !== "minor_seat" && p.kind !== "city") continue;
      anchors.push({
        id: `seat:${p.id}`,
        text: p.name,
        lines: [p.name],
        kind: "seat",
        tileX: p.tile[0] + 0.5,
        tileY: p.tile[1] + 0.5 + 8,
        widthTiles: 30,
        priority: p.kind === "minor_seat" ? 90 : 75,
      });
    }
  }

  anchors.sort((a, b) => b.priority - a.priority || a.id.localeCompare(b.id));
  return anchors;
}

function fitSectFontSize(lines: readonly string[], spanPx: number): number {
  const longest = lines.reduce((acc, ln) => Math.max(acc, ln.length), 1);
  const raw = (spanPx * 0.86) / (longest * 0.72);
  return Math.round(Math.max(11, Math.min(40, raw)));
}

function estimateBox(lines: readonly string[], kind: MapLabelKind, fontSize: number): readonly [number, number] {
  const longest = lines.reduce((acc, ln) => Math.max(acc, ln.length), 0);
  const charW = kind === "great_sect" ? fontSize * 0.68 : fontSize * 0.56;
  const lineH = fontSize * 1.16;
  return [Math.max(48, longest * charW + 8), lines.length * lineH + 4];
}

function overlaps(a: PlacedRect, b: PlacedRect): boolean {
  return a.x0 < b.x1 && a.x1 > b.x0 && a.y0 < b.y1 && a.y1 > b.y0;
}

/** Projects and greedily collision-declutters atlas labels matching v1 zoom thresholds. */
export function projectMapLabels(
  anchors: readonly LabelAnchor[],
  cameraCtrl: MapCameraController,
): readonly MapFloatingLabel[] {
  const cam = cameraCtrl.snapshot();
  const minX = 18;
  const maxX = cam.viewportWidth - 136;
  const minY = 92;
  const maxY = cam.viewportHeight - 78;
  const maxCount = cam.pxPerTile >= 6.6 ? 32 : cam.pxPerTile >= 5.0 ? 20 : 7;

  const placed: PlacedRect[] = [];
  const out: MapFloatingLabel[] = [];

  for (const anchor of anchors) {
    // v1 parity: continent fit shows ONLY the 7 Great Sect names; regions 5.0..9.6; seats >= 6.6.
    if (anchor.kind === "region" && (cam.pxPerTile < 5.0 || cam.pxPerTile >= 9.6)) continue;
    if (anchor.kind === "seat" && cam.pxPerTile < 6.6) continue;
    if (out.length >= maxCount) break;

    const fontSize =
      anchor.kind === "great_sect"
        ? fitSectFontSize(anchor.lines, anchor.widthTiles * cam.pxPerTile)
        : anchor.kind === "region"
          ? 14
          : 11;

    const [sx, sy] = cameraCtrl.tileToScreen(anchor.tileX, anchor.tileY);
    const [w, h] = estimateBox(anchor.lines, anchor.kind, fontSize);
    const rect: PlacedRect = {
      x0: sx - w * 0.5 - 6,
      y0: sy - h * 0.5 - 4,
      x1: sx + w * 0.5 + 6,
      y1: sy + h * 0.5 + 4,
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

    if (placed.some((prev) => overlaps(rect, prev))) continue;

    placed.push(rect);
    out.push({
      id: anchor.id,
      text: anchor.text,
      lines: anchor.lines,
      kind: anchor.kind,
      screenX: Math.round(sx),
      screenY: Math.round(sy),
      fontSize,
    });
  }

  return out;
}
