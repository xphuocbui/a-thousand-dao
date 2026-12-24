/**
 * Interactive SVG minimap for the 8,066-node Dao Do constellation (and any 301-Way graph).
 *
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

const MAP_W = 168;
const MAP_H = 126;
const PAD = 6;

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

    // Sample up to 600 evenly distributed points for crisp lightweight minimap dots.
    const stride = Math.max(1, Math.floor(payload.nodeCount / 600));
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

  const vx = layout.toX(viewportRect.minX);
  const vy = layout.toY(viewportRect.minY);
  const vw = Math.max(8, (viewportRect.maxX - viewportRect.minX) * layout.scale);
  const vh = Math.max(8, (viewportRect.maxY - viewportRect.minY) * layout.scale);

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
            width={1.4}
            height={1.4}
            fill="var(--ttd-brass-dim)"
          />
        ))}
        {openDots.map((d) => (
          <circle
            key={d.id}
            cx={d.x}
            cy={d.y}
            r={2.5}
            fill="var(--ttd-amber-wood)"
          />
        ))}
        <rect
          x={vx}
          y={vy}
          width={vw}
          height={vh}
          fill="none"
          stroke="var(--ttd-parchment)"
          strokeWidth={1.2}
        />
      </svg>
    </div>
  );
}
