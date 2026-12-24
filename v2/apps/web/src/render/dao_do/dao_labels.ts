/**
 * Screen-space notable/match label projection & overlap culling (`<= 60` DOM pool).
 * Pure math module (zero React, zero Three.js, zero `#` hex literals).
 */

import type { DaoCameraController } from "./dao_camera.js";
import {
  NODE_KIND_KEYSTONE,
  NODE_KIND_START,
  type GraphScenePayload,
  type GraphStateOverlay,
  type ProjectedNodeLabel,
} from "./types.js";

export const MAX_PROJECTED_LABELS = 60;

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
  if (isMain && !hasInteractive) return [];

  const cam = cameraCtrl.snapshot();
  const rect = cameraCtrl.getViewportWorldRect();
  const candidates: Array<{ label: ProjectedNodeLabel; priority: number; dist2: number }> = [];

  for (let i = 0; i < payload.nodeCount; i += 1) {
    const kc = payload.kindCodes[i] ?? 0;
    const rawId = payload.rawIds[i] ?? -1;
    const isMatch = overlay.matchIds !== null && overlay.matchIds.has(rawId);
    const isSelected = overlay.selectedRawId === rawId || overlay.hoverRawId === rawId;
    const isImportant = isMain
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
      },
    });
  }

  candidates.sort((a, b) => a.priority - b.priority || a.dist2 - b.dist2);
  const placed: Array<{ x0: number; y0: number; x1: number; y1: number }> = [];
  const sliced: ProjectedNodeLabel[] = [];
  for (let i = 0; i < candidates.length && sliced.length < MAX_PROJECTED_LABELS; i += 1) {
    const c = candidates[i];
    if (c === undefined) continue;
    const w = Math.min(200, Math.max(52, c.label.text.length * 6.2 + 14));
    const x0 = c.label.screenX + 8;
    const y0 = c.label.screenY - 9;
    let overlaps = false;
    if (c.priority > 0) {
      for (const r of placed) {
        if (x0 < r.x1 + 4 && x0 + w + 4 > r.x0 && y0 < r.y1 + 3 && y0 + 21 > r.y0) {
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
