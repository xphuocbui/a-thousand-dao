/**
 * Interactive 220x220 obsidian canvas minimap for the 8,066-node Dao Do constellation
 * (and any 301-Way graph), matching v1 `dao_do_minimap.gd` 1:1.
 *
 * Bakes ALL 8,066 nodes onto an offscreen canvas once per payload (zero stride omission,
 * zero 8k DOM nodes), then overlays sky-blue planned marks, gold open marks, and the
 * antique-brass viewport rectangle. Uses zero WebGL contexts and zero `#hex` literals.
 */

import { useEffect, useMemo, useRef, useState, type PointerEvent } from "react";
import type { GraphScenePayload, WorldRect } from "../../../render/dao_do/types.js";

export interface DaoDoMinimapProps {
  readonly payload: GraphScenePayload | null;
  readonly viewportRect: WorldRect;
  readonly openIds: ReadonlySet<number>;
  readonly plannedIds?: readonly number[];
  readonly onJumpWorld: (wx: number, wy: number) => void;
}

export const MINIMAP_SIZE_DESKTOP = 220;
export const MINIMAP_SIZE_COMPACT = 160;
export const MINIMAP_DOT_ALPHA = 0.68;
const VIEW_STROKE_ALPHA = 0.95;
const PAD = 8;

function resolveMinimapColors(el: Element | null): {
  readonly dot: string;
  readonly open: string;
  readonly plan: string;
  readonly view: string;
} {
  if (typeof window === "undefined" || el === null) {
    return { dot: "currentColor", open: "currentColor", plan: "currentColor", view: "currentColor" };
  }
  const cs = getComputedStyle(el);
  const pick = (token: string, fallback: string): string => {
    const val = cs.getPropertyValue(token).trim();
    return val.length > 0 ? val : fallback;
  };
  const gold = pick("--ttd-gold-text", "currentColor");
  const brass = pick("--ttd-brass-bright", gold);
  return {
    dot: gold,
    open: pick("--ttd-amber-wood", brass),
    plan: pick("--ttd-dao-plan-dot", gold),
    view: brass,
  };
}

function resolveMinimapSize(): number {
  if (typeof window === "undefined") return MINIMAP_SIZE_DESKTOP;
  return window.innerWidth < 1500 ? MINIMAP_SIZE_COMPACT : MINIMAP_SIZE_DESKTOP;
}

export function DaoDoMinimap({
  payload,
  viewportRect,
  openIds,
  plannedIds = [],
  onJumpWorld,
}: DaoDoMinimapProps) {
  const draggingRef = useRef(false);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const bakedCanvasRef = useRef<HTMLCanvasElement | null>(null);
  const [mapSize, setMapSize] = useState<number>(resolveMinimapSize);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setMapSize(resolveMinimapSize());
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  const layout = useMemo(() => {
    if (payload === null || payload.nodeCount === 0) return null;
    const { minX, maxX, minY, maxY } = payload.bounds;
    const spanX = Math.max(maxX - minX, 1);
    const spanY = Math.max(maxY - minY, 1);
    const scale = Math.min((mapSize - PAD * 2) / spanX, (mapSize - PAD * 2) / spanY);
    const offX = (mapSize - spanX * scale) * 0.5;
    const offY = (mapSize - spanY * scale) * 0.5;
    const toX = (wx: number) => offX + (wx - minX) * scale;
    const toY = (wy: number) => offY + (wy - minY) * scale;
    return { minX, minY, scale, offX, offY, toX, toY };
  }, [mapSize, payload]);

  // Bake ALL 8,066 node dots once per (payload, mapSize) matching v1 `dao_do_minimap.gd::_bake()`.
  useEffect(() => {
    if (payload === null || layout === null || typeof document === "undefined") {
      bakedCanvasRef.current = null;
      return;
    }
    const off = document.createElement("canvas");
    off.width = mapSize;
    off.height = mapSize;
    const ctx = off.getContext("2d");
    if (ctx === null) {
      bakedCanvasRef.current = null;
      return;
    }
    const colors = resolveMinimapColors(canvasRef.current ?? document.documentElement);
    ctx.clearRect(0, 0, mapSize, mapSize);
    ctx.globalAlpha = MINIMAP_DOT_ALPHA;
    ctx.fillStyle = colors.dot;
    for (let i = 0; i < payload.nodeCount; i += 1) {
      const x = Math.max(0, Math.min(mapSize - 1, Math.floor(layout.toX(payload.posX[i] ?? 0))));
      const y = Math.max(0, Math.min(mapSize - 1, Math.floor(layout.toY(payload.posY[i] ?? 0))));
      ctx.fillRect(x, y, 1, 1);
    }
    ctx.globalAlpha = 1;
    bakedCanvasRef.current = off;
  }, [layout, mapSize, payload]);

  // Composite baked silhouette + planned marks + open marks + antique-brass viewport frame.
  useEffect(() => {
    const canvas = canvasRef.current;
    if (canvas === null || payload === null || layout === null) return;
    const ctx = canvas.getContext("2d");
    if (ctx === null) return;
    const dpr = typeof window !== "undefined" ? Math.min(window.devicePixelRatio || 1, 2) : 1;
    const targetW = Math.round(mapSize * dpr);
    const targetH = Math.round(mapSize * dpr);
    if (canvas.width !== targetW || canvas.height !== targetH) {
      canvas.width = targetW;
      canvas.height = targetH;
    }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.imageSmoothingEnabled = false;
    ctx.clearRect(0, 0, mapSize, mapSize);
    if (bakedCanvasRef.current !== null) {
      ctx.drawImage(bakedCanvasRef.current, 0, 0, mapSize, mapSize);
    }

    const colors = resolveMinimapColors(canvas);
    ctx.globalAlpha = 1;
    ctx.fillStyle = colors.plan;
    for (const rawId of plannedIds) {
      const dense = payload.denseByRaw.get(rawId);
      if (dense === undefined) continue;
      const x = layout.toX(payload.posX[dense] ?? 0);
      const y = layout.toY(payload.posY[dense] ?? 0);
      ctx.fillRect(x - 1.5, y - 1.5, 3, 3);
    }

    ctx.fillStyle = colors.open;
    for (const rawId of openIds) {
      const dense = payload.denseByRaw.get(rawId);
      if (dense === undefined) continue;
      const x = layout.toX(payload.posX[dense] ?? 0);
      const y = layout.toY(payload.posY[dense] ?? 0);
      ctx.fillRect(x - 1.5, y - 1.5, 3, 3);
    }

    const rawVx = layout.toX(viewportRect.minX);
    const rawVy = layout.toY(viewportRect.minY);
    const rawVw = (viewportRect.maxX - viewportRect.minX) * layout.scale;
    const rawVh = (viewportRect.maxY - viewportRect.minY) * layout.scale;
    const vx = Math.max(1, Math.min(mapSize - 10, rawVx));
    const vy = Math.max(1, Math.min(mapSize - 10, rawVy));
    const vw = Math.max(9, Math.min(mapSize - vx - 1, rawVw));
    const vh = Math.max(9, Math.min(mapSize - vy - 1, rawVh));

    ctx.globalAlpha = VIEW_STROKE_ALPHA;
    ctx.strokeStyle = colors.view;
    ctx.lineWidth = 1.5;
    ctx.strokeRect(vx, vy, vw, vh);
    ctx.globalAlpha = 1;
  }, [layout, mapSize, openIds, payload, plannedIds, viewportRect]);

  if (payload === null || layout === null) return null;

  const jumpFromPointer = (ev: PointerEvent<HTMLDivElement>): void => {
    const rect = ev.currentTarget.getBoundingClientRect();
    const scaleX = rect.width > 0 ? mapSize / rect.width : 1;
    const scaleY = rect.height > 0 ? mapSize / rect.height : 1;
    const lx = (ev.clientX - rect.left) * scaleX;
    const ly = (ev.clientY - rect.top) * scaleY;
    const wx = layout.minX + (lx - layout.offX) / layout.scale;
    const wy = layout.minY + (ly - layout.offY) / layout.scale;
    onJumpWorld(wx, wy);
  };

  return (
    <div
      className="dao-minimap"
      data-testid="dao-minimap"
      data-node-count={payload.nodeCount}
      onPointerDown={(ev) => {
        draggingRef.current = true;
        try { ev.currentTarget.setPointerCapture(ev.pointerId); } catch { /* synthetic event */ }
        jumpFromPointer(ev);
      }}
      onPointerMove={(ev) => {
        if (!draggingRef.current) return;
        jumpFromPointer(ev);
      }}
      onPointerUp={(ev) => {
        draggingRef.current = false;
        try { ev.currentTarget.releasePointerCapture(ev.pointerId); } catch { /* not captured */ }
      }}
      onPointerCancel={() => { draggingRef.current = false; }}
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
      <canvas
        ref={canvasRef}
        className="dao-minimap-canvas"
        width={mapSize}
        height={mapSize}
        aria-hidden="true"
      />
    </div>
  );
}
