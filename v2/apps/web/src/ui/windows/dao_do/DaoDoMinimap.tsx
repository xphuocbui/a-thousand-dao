/**
 * Interactive 220x220 obsidian canvas minimap for the 8,066-node Dao Do constellation
 * (and any 301-Way graph), matching v1 `dao_do_minimap.gd`.
 *
 * Bakes ALL 8,066 nodes onto an offscreen canvas once per payload (zero stride omission,
 * zero 8k DOM nodes) as a faint silhouette, then overlays search matches, sky-blue planned marks,
 * gold open marks, and the antique-brass viewport frame. Uses zero WebGL contexts and zero `#hex` literals.
 */

import { useEffect, useMemo, useRef, useState, type PointerEvent } from "react";
import type { GraphScenePayload, WorldRect } from "../../../render/dao_do/types.js";

export interface DaoDoMinimapProps {
  readonly payload: GraphScenePayload | null;
  readonly viewportRect: WorldRect;
  readonly openIds: ReadonlySet<number>;
  readonly plannedIds?: readonly number[];
  /** Search / filter hits to highlight (`null` when no filter is active). */
  readonly matchIds?: ReadonlySet<number> | null;
  readonly onJumpWorld: (wx: number, wy: number) => void;
}

export const MINIMAP_SIZE_DESKTOP = 220;
export const MINIMAP_SIZE_COMPACT = 160;
/** Unvisited marks are only the backdrop; everything the player looks for is drawn over them at full strength. */
export const MINIMAP_DOT_ALPHA = 0.22;
const VIEW_STROKE_ALPHA = 0.95;
const VIEW_FILL_ALPHA = 0.1;
const VIEW_MIN_PX = 9;
const PAD = 8;
/** Above this many hits a filter covers whole lands, so its dots shrink to keep the shape readable. */
const DENSE_MATCH_COUNT = 300;
const NO_IDS: readonly number[] = [];

/** World-to-minimap mapping. */
export interface MinimapLayout {
  readonly minX: number;
  readonly minY: number;
  readonly scale: number;
  readonly offX: number;
  readonly offY: number;
}

function frameAxis(lo: number, hi: number, size: number): readonly [number, number] {
  const a = Math.max(1, lo), b = Math.min(size - 1, hi);
  if (b - a >= VIEW_MIN_PX) return [a, b - a];
  const half = VIEW_MIN_PX * 0.5;
  const mid = Math.max(1 + half, Math.min(size - 1 - half, (lo + hi) * 0.5));
  return [mid - half, VIEW_MIN_PX];
}

/** Viewport frame `[x, y, w, h]`: the part of the camera view that is on the minimap, never thinner than 9 px. */
export function computeMinimapViewportFrame(
  view: WorldRect, layout: MinimapLayout, size: number,
): readonly [number, number, number, number] {
  const toX = (wx: number): number => layout.offX + (wx - layout.minX) * layout.scale;
  const toY = (wy: number): number => layout.offY + (wy - layout.minY) * layout.scale;
  const [x, w] = frameAxis(toX(view.minX), toX(view.maxX), size);
  const [y, h] = frameAxis(toY(view.minY), toY(view.maxY), size);
  return [x, y, w, h];
}

interface MinimapColors {
  readonly dot: string;
  readonly match: string;
  readonly open: string;
  readonly plan: string;
  readonly view: string;
  readonly shade: string;
}

function resolveMinimapColors(el: Element | null): MinimapColors {
  const plain = "currentColor";
  if (typeof window === "undefined" || el === null) {
    return { dot: plain, match: plain, open: plain, plan: plain, view: plain, shade: plain };
  }
  const cs = getComputedStyle(el);
  const pick = (token: string, fallback: string): string => {
    const val = cs.getPropertyValue(token).trim();
    return val.length > 0 ? val : fallback;
  };
  const gold = pick("--ttd-gold-text", plain);
  const brass = pick("--ttd-brass-bright", gold);
  return {
    dot: gold,
    match: pick("--ttd-lens-rich-qi", gold),
    open: pick("--ttd-amber-wood", brass),
    plan: pick("--ttd-dao-plan-dot", gold),
    view: brass,
    shade: pick("--ttd-dao-minimap-bg", "transparent"),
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
  plannedIds = NO_IDS,
  matchIds = null,
  onJumpWorld,
}: DaoDoMinimapProps) {
  /** Minimap box measured at press, so a drag never re-measures layout per move. */
  const dragRectRef = useRef<DOMRect | null>(null);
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
    const drawMarks = (ids: Iterable<number>, color: string, size: number, outlined: boolean): void => {
      const half = size * 0.5;
      for (const rawId of ids) {
        const dense = payload.denseByRaw.get(rawId);
        if (dense === undefined) continue;
        const x = layout.toX(payload.posX[dense] ?? 0);
        const y = layout.toY(payload.posY[dense] ?? 0);
        if (outlined) {
          ctx.fillStyle = colors.shade;
          ctx.fillRect(x - half - 1, y - half - 1, size + 2, size + 2);
        }
        ctx.fillStyle = color;
        ctx.fillRect(x - half, y - half, size, size);
      }
    };
    ctx.globalAlpha = 1;
    if (matchIds !== null) drawMarks(matchIds, colors.match, matchIds.size > DENSE_MATCH_COUNT ? 1.5 : 3, false);
    drawMarks(plannedIds, colors.plan, 3, true);
    drawMarks(openIds, colors.open, 3, true);

    const [vx, vy, vw, vh] = computeMinimapViewportFrame(viewportRect, layout, mapSize);
    ctx.fillStyle = colors.view;
    ctx.globalAlpha = VIEW_FILL_ALPHA;
    ctx.fillRect(vx, vy, vw, vh);
    ctx.globalAlpha = VIEW_STROKE_ALPHA;
    ctx.strokeStyle = colors.shade;
    ctx.lineWidth = 3.5;
    ctx.strokeRect(vx, vy, vw, vh);
    ctx.strokeStyle = colors.view;
    ctx.lineWidth = 1.5;
    ctx.strokeRect(vx, vy, vw, vh);
    ctx.globalAlpha = 1;
  }, [layout, mapSize, matchIds, openIds, payload, plannedIds, viewportRect]);

  if (payload === null || layout === null) return null;

  const jumpFromPointer = (ev: PointerEvent<HTMLDivElement>): void => {
    const rect = dragRectRef.current ?? ev.currentTarget.getBoundingClientRect();
    const scaleX = rect.width > 0 ? mapSize / rect.width : 1;
    const scaleY = rect.height > 0 ? mapSize / rect.height : 1;
    const lx = (ev.clientX - rect.left) * scaleX;
    const ly = (ev.clientY - rect.top) * scaleY;
    const wx = layout.minX + (lx - layout.offX) / layout.scale;
    const wy = layout.minY + (ly - layout.offY) / layout.scale;
    onJumpWorld(wx, wy);
  };

  const endDrag = (ev: PointerEvent<HTMLDivElement>): void => {
    dragRectRef.current = null;
    try { ev.currentTarget.releasePointerCapture(ev.pointerId); } catch { /* not captured */ }
  };

  return (
    <div
      className="dao-minimap"
      data-testid="dao-minimap"
      data-node-count={payload.nodeCount}
      onPointerDown={(ev) => {
        if (ev.button !== 0) return;
        const canvas = canvasRef.current;
        dragRectRef.current = (canvas ?? ev.currentTarget).getBoundingClientRect();
        try { ev.currentTarget.setPointerCapture(ev.pointerId); } catch { /* synthetic event */ }
        jumpFromPointer(ev);
      }}
      onPointerMove={(ev) => {
        if (dragRectRef.current === null) return;
        if ((ev.buttons & 1) === 0) { endDrag(ev); return; }
        jumpFromPointer(ev);
      }}
      onPointerUp={endDrag}
      onPointerCancel={() => { dragRectRef.current = null; }}
      onLostPointerCapture={() => { dragRectRef.current = null; }}
      role="button"
      tabIndex={0}
      aria-label="Dao Do Minimap"
      onKeyDown={(ev) => {
        if (ev.key === "Enter" || ev.key === " ") {
          ev.preventDefault();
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
