/**
 * Screen-space notable/match label projection & overlap culling (`<= 60` DOM pool).
 * Pure math module (zero React, zero Three.js, zero `#` hex literals).
 */

import type { DaoCameraController } from "./dao_camera.js";
import {
  NODE_KIND_KEYSTONE,
  NODE_KIND_START,
  VISUAL_SPREAD,
  type DaoCameraState,
  type GraphScenePayload,
  type GraphStateOverlay,
  type ProjectedNodeLabel,
} from "./types.js";

export const MAX_PROJECTED_LABELS = 60;
export const MAX_AMBIENT_LANDMARK_LABELS = 12;
export const AMBIENT_LANDMARK_MIN_SCALE = 22;

/** Canonical v1 bilingual land watermarks rendered when zoomed out (`scale < 14`). */
export interface DaoLandWatermarkSpec {
  readonly key: string;
  readonly han: string;
  readonly en: string;
  readonly vi: string;
  readonly worldX: number;
  readonly worldY: number;
}

export const DAO_LAND_WATERMARKS: readonly DaoLandWatermarkSpec[] = [
  { key: "chaos", han: "混沌", en: "Chaos", vi: "Hỗn Độn", worldX: 0.0 * VISUAL_SPREAD, worldY: 0.0 * VISUAL_SPREAD },
  { key: "hoa", han: "火", en: "Fire", vi: "Hỏa", worldX: 0.0 * VISUAL_SPREAD, worldY: 53.5 * VISUAL_SPREAD },
  { key: "tho", han: "土", en: "Earth", vi: "Thổ", worldX: 57.7 * VISUAL_SPREAD, worldY: 20.5 * VISUAL_SPREAD },
  { key: "kim", han: "金", en: "Metal", vi: "Kim", worldX: 36.8 * VISUAL_SPREAD, worldY: -44.8 * VISUAL_SPREAD },
  { key: "thuy", han: "水", en: "Water", vi: "Thủy", worldX: -35.6 * VISUAL_SPREAD, worldY: -51.6 * VISUAL_SPREAD },
  { key: "moc", han: "木", en: "Wood", vi: "Mộc", worldX: -58.7 * VISUAL_SPREAD, worldY: 14.0 * VISUAL_SPREAD },
  { key: "quang", han: "光", en: "Light", vi: "Quang", worldX: 0.0 * VISUAL_SPREAD, worldY: 124.7 * VISUAL_SPREAD },
  { key: "am", han: "暗", en: "Darkness", vi: "Ám", worldX: 0.0 * VISUAL_SPREAD, worldY: -105.6 * VISUAL_SPREAD },
  { key: "loi", han: "雷", en: "Thunder", vi: "Lôi", worldX: -115.8 * VISUAL_SPREAD, worldY: -39.1 * VISUAL_SPREAD },
];

export interface ProjectedLandWatermark {
  readonly key: string;
  readonly text: string;
  readonly screenX: number;
  readonly screenY: number;
  readonly opacity: number;
  readonly fontSizePx: number;
}

/** Projects the 9 bilingual land watermarks into screen space when `camera.scale < 14`. */
export function projectLandWatermarks(
  camera: DaoCameraState | null,
  locale: string,
): ProjectedLandWatermark[] {
  if (camera === null || camera.scale >= 14) return [];
  const opacity = Math.min(0.72, Math.max(0, (14 - camera.scale) / 8));
  if (opacity <= 0.01) return [];
  const useVi = locale.startsWith("vi");
  const useZh = locale.startsWith("zh");
  const fontSizePx = Math.min(30, Math.max(15, Math.round(Math.max(15, camera.scale * 3.4))));
  const out: ProjectedLandWatermark[] = [];
  for (const wm of DAO_LAND_WATERMARKS) {
    const sx = (wm.worldX - camera.centerX) * camera.scale + camera.viewportWidth * 0.5;
    const sy = (wm.worldY - camera.centerY) * camera.scale + camera.viewportHeight * 0.5;
    if (sx < -160 || sx > camera.viewportWidth + 160 || sy < -40 || sy > camera.viewportHeight + 40) continue;
    const text = useZh ? wm.han : `${wm.han} ${useVi ? wm.vi : wm.en}`;
    out.push({ key: wm.key, text, screenX: Math.round(sx), screenY: Math.round(sy), opacity, fontSizePx });
  }
  return out;
}

/** Computes `<= 60` prioritized screen-space node labels inside the viewport. */
export function projectVisibleLabels(
  payload: GraphScenePayload | null,
  overlay: GraphStateOverlay,
  cameraCtrl: DaoCameraController,
): ProjectedNodeLabel[] {
  if (payload === null || payload.nodeCount === 0) return [];
  const isMain = payload.mode === "main";
  const hasInteractive =
    overlay.matchIds !== null ||
    overlay.selectedRawId !== null ||
    overlay.hoverRawId !== null;
  const cam = cameraCtrl.snapshot();
  const isAmbientMode = isMain && !hasInteractive;
  if (isAmbientMode && cam.scale < AMBIENT_LANDMARK_MIN_SCALE) return [];

  const rect = cameraCtrl.getViewportWorldRect();
  const maxLabels = isAmbientMode ? MAX_AMBIENT_LANDMARK_LABELS : MAX_PROJECTED_LABELS;
  const candidates: Array<{ label: ProjectedNodeLabel; priority: number; dist2: number }> = [];

  for (let i = 0; i < payload.nodeCount; i += 1) {
    const kc = payload.kindCodes[i] ?? 0;
    const rawId = payload.rawIds[i] ?? -1;
    const isMatch = overlay.matchIds !== null && overlay.matchIds.has(rawId);
    const isSelected = overlay.selectedRawId === rawId || overlay.hoverRawId === rawId;
    const isImportant = isAmbientMode
      ? kc === NODE_KIND_START || kc === NODE_KIND_KEYSTONE
      : isMain
        ? isMatch || isSelected
        : kc === NODE_KIND_START || kc === NODE_KIND_KEYSTONE || isMatch || isSelected || (kc === 2 && cam.scale >= 12);
    if (!isImportant) continue;

    const wx = payload.posX[i] ?? 0;
    const wy = payload.posY[i] ?? 0;
    if (wx < rect.minX || wx > rect.maxX || wy < rect.minY || wy > rect.maxY) continue;
    const [sx, sy] = cameraCtrl.worldToScreen(wx, wy);
    const priority = isSelected ? 0 : isMatch ? 1 : kc === NODE_KIND_START ? 2 : kc === NODE_KIND_KEYSTONE ? 3 : 4;
    candidates.push({
      priority,
      dist2: (wx - cam.centerX) ** 2 + (wy - cam.centerY) ** 2,
      label: {
        rawId,
        text: payload.names[i] ?? `#${rawId}`,
        kindCode: kc,
        screenX: Math.round(sx),
        screenY: Math.round(sy),
        isOpen: overlay.openIds.has(rawId),
        isMatch,
        isSelected,
        ...(isAmbientMode ? { isAmbient: true } : {}),
      },
    });
  }

  candidates.sort((a, b) => a.priority - b.priority || a.dist2 - b.dist2);
  const placed: Array<{ x0: number; y0: number; x1: number; y1: number }> = [];
  const sliced: ProjectedNodeLabel[] = [];
  const padX = isAmbientMode ? 18 : 4;
  const padY = isAmbientMode ? 12 : 3;
  for (let i = 0; i < candidates.length && sliced.length < maxLabels; i += 1) {
    const c = candidates[i];
    if (c === undefined) continue;
    const w = Math.min(200, Math.max(52, c.label.text.length * 6.2 + 14));
    const x0 = c.label.screenX + 8;
    const y0 = c.label.screenY - 9;
    let overlaps = false;
    if (c.priority > 0) {
      for (const r of placed) {
        if (x0 < r.x1 + padX && x0 + w + padX > r.x0 && y0 < r.y1 + padY && y0 + 21 + padY > r.y0) {
          overlaps = true;
          break;
        }
      }
    }
    if (overlaps) continue;
    placed.push({ x0, y0, x1: x0 + w, y1: y0 + 18 });
    sliced.push(c.label);
  }
  return sliced;
}
