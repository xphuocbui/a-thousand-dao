/**
 * Interactive SVG minimap for the 8,066-node Dao Do constellation (and any 301-Way graph).
 *
 * Matches v1's dark celestial corner plate with full constellation silhouette,
 * golden allocated/start marks, and crisp brass viewport rectangle.
 * Uses zero WebGL contexts and Rosewood CSS variables ONLY (zero `#hex` literals).
 */

import { useMemo, type MouseEvent } from "react";
import type {
  GraphScenePayload,
  WorldRect,
} from "../../../render/dao_do/types.js";

export interface DaoDoMinimapProps {
  readonly payload: GraphScenePayload | null;
  readonly viewportRect: WorldRect;
  readonly openIds: ReadonlySet<number>;
  readonly onJumpWorld: (wx: number, wy: number) => void;
}

const MAP_W = 186;
const MAP_H = 140;
const PAD = 8;

export function DaoDoMinimap({
  payload,
  viewportRect,
  openIds,
  onJumpWorld,
}: DaoDoMinimapProps) {
  const layout = useMemo(() => {
    if (payload === null || payload.nodeCount === 0) {
      return null;
    }
    const { minX, maxX, minY, maxY } = payload.bounds;
    const spanX = Math.max(maxX - minX, 1);
    const spanY = Math.max(maxY - minY, 1);
    const scale = Math.min((MAP_W - PAD * 2) / spanX, (MAP_H - PAD * 2) / spanY);
    const offX = (MAP_W - spanX * scale) * 0.5;
    const offY = (MAP_H - spanY * scale) * 0.5;
    const toX = (wx: number) => offX + (wx - minX) * scale;
    const toY = (wy: number) => offY + (wy - minY) * scale;

    // Sample up to 1,400 evenly distributed nodes for a faithful ornate silhouette.
    const stride = Math.max(1, Math.floor(payload.nodeCount / 1400));
    const dots: Array<{ readonly x: number; readonly y: number; readonly key: number }> = [];
    for (let i = 0; i < payload.nodeCount; i += stride) {
      dots.push({
        key: i,
        x: toX(payload.posX[i] ?? 0),
        y: toY(payload.posY[i] ?? 0),
      });
    }
    return { minX, minY, scale, offX, offY, toX, toY, dots };
  }, [payload]);

  if (payload === null || layout === null) {
    return null;
  }

  const rawVx = layout.toX(viewportRect.minX);
  const rawVy = layout.toY(viewportRect.minY);
  const rawVw = (viewportRect.maxX - viewportRect.minX) * layout.scale;
  const rawVh = (viewportRect.maxY - viewportRect.minY) * layout.scale;
  const vx = Math.max(1, Math.min(MAP_W - 10, rawVx));
  const vy = Math.max(1, Math.min(MAP_H - 8, rawVy));
  const vw = Math.max(9, Math.min(MAP_W - vx - 1, rawVw));
  const vh = Math.max(7, Math.min(MAP_H - vy - 1, rawVh));

  const handleClick = (ev: MouseEvent<HTMLDivElement>): void => {
    const rect = ev.currentTarget.getBoundingClientRect();
    const lx = ev.clientX - rect.left;
    const ly = ev.clientY - rect.top;
    const wx = layout.minX + (lx - layout.offX) / layout.scale;
    const wy = layout.minY + (ly - layout.offY) / layout.scale;
    onJumpWorld(wx, wy);
  };

  const openDots: Array<{ readonly x: number; readonly y: number; readonly id: number }> = [];
  for (const rawId of openIds) {
    const dense = payload.denseByRaw.get(rawId);
    if (dense !== undefined) {
      openDots.push({
        id: rawId,
        x: layout.toX(payload.posX[dense] ?? 0),
        y: layout.toY(payload.posY[dense] ?? 0),
      });
    }
  }

  return (
    <div
      className="dao-minimap"
      data-testid="dao-minimap"
      onClick={handleClick}
      role="button"
      tabIndex={0}
      aria-label="Dao Do Minimap"
      onKeyDown={(ev) => {
        if (ev.key === "Enter" || ev.key === " ") {
          onJumpWorld(
            (payload.bounds.minX + payload.bounds.maxX) * 0.5,
            (payload.bounds.minY + payload.bounds.maxY) * 0.5,
          );
        }
      }}
    >
      <svg width={MAP_W} height={MAP_H} viewBox={`0 0 ${MAP_W} ${MAP_H}`} aria-hidden="true">
        {layout.dots.map((d) => (
          <rect
            key={d.key}
            x={d.x}
            y={d.y}
            width={1.35}
            height={1.35}
            fill="var(--ttd-parchment-border)"
            opacity={0.72}
          />
        ))}
        {openDots.map((d) => (
          <circle
            key={d.id}
            cx={d.x}
            cy={d.y}
            r={2.4}
            fill="var(--ttd-amber-wood)"
          />
        ))}
        <rect
          x={vx}
          y={vy}
          width={vw}
          height={vh}
          fill="none"
          stroke="var(--ttd-brass-bright)"
          strokeWidth={1.5}
        />
      </svg>
    </div>
  );
}
