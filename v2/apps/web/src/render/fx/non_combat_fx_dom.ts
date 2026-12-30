/**
 * DOM element builder & per-frame sync helpers for `NonCombatFxController`.
 *
 * All shipped flipbooks under `assets/vfx/flipbooks/` are alpha-less RGB black-backed sheets.
 * Rather than CSS `mix-blend-mode: screen` (which traps black backgrounds inside isolated
 * stacking contexts created by `opacity < 1` / `transform`), flipbooks blit onto a pooled
 * `<canvas>` pre-keyed using v1 `vfx_flipbook_add.gdshader` luminance extraction & vignette.
 */

import {
  rgbTupleToCss,
  sampleSparkMotes,
  type RgbTuple,
} from "./non_combat_catalog.js";
import type { ActiveFxInstance, FxEnvelopeSample } from "./non_combat_fx.js";
import { createFlipbookCanvas, drawFlipbookCanvasFrame } from "./non_combat_fx_canvas.js";

/** Fixed base DOM diameter (px) for pooled spark motes; per-frame sizing uses GPU `transform: scale()`. */
export const SPARK_BASE_DIAMETER_PX = 10;

export type BackdropMode = "storm_sky" | "spirit_array" | "samsara";

export interface BackdropLook {
  readonly mode: BackdropMode;
  readonly accentRgb: RgbTuple;
  readonly reducedMotion: boolean;
  readonly opacity: number;
}

export interface PooledFxDom {
  readonly root: HTMLElement;
  readonly bloom: HTMLElement;
  readonly ring: HTMLElement;
  readonly aura: HTMLElement | null;
  readonly flipbook: HTMLCanvasElement | null;
  readonly sparks: readonly HTMLElement[];
}

function clamp01(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return value <= 0 ? 0 : value >= 1 ? 1 : value;
}

function ensureBackdropKeyframes(doc: Document): void {
  const head = doc.head;
  if (head === null || head === undefined || head.querySelector('style[data-ttd-fx-keyframes="true"]') !== null) {
    return;
  }
  const style = doc.createElement("style");
  style.setAttribute("data-ttd-fx-keyframes", "true");
  style.textContent = [
    "@keyframes ttdFxSpinSlow{from{transform:translate(-50%,-50%) rotate(0deg)}to{transform:translate(-50%,-50%) rotate(360deg)}}",
    "@keyframes ttdFxStormPulse{0%,100%{opacity:0.42}50%{opacity:0.78}}",
    "@keyframes ttdFxMoteDrift{0%,100%{transform:translate3d(0,0,0);opacity:0.28}50%{transform:translate3d(0,-22px,0);opacity:0.76}}",
  ].join("\n");
  head.appendChild(style);
}

/** Creates or updates the persistent animated backdrop element inside `backdropRoot` (RC507-P3-19). */
export function mountFxBackdrop(
  backdropRoot: HTMLElement,
  existing: HTMLElement | null,
  { mode, accentRgb, reducedMotion, opacity }: BackdropLook,
): HTMLElement {
  const doc = backdropRoot.ownerDocument;
  ensureBackdropKeyframes(doc);
  let node = existing;
  if (node === null) {
    node = doc.createElement("div");
    node.style.position = "absolute";
    node.style.inset = "0";
    node.style.pointerEvents = "none";
    node.style.overflow = "hidden";
    node.style.zIndex = "0";
    backdropRoot.insertBefore(node, backdropRoot.firstChild);
  }
  node.setAttribute("data-fx-backdrop", mode);
  node.setAttribute("data-reduced-motion", reducedMotion ? "true" : "false");
  const c1 = rgbTupleToCss(accentRgb, mode === "storm_sky" ? 0.30 : opacity);
  const c0 = rgbTupleToCss([0.06, 0.05, 0.09], mode === "storm_sky" ? 0.72 : 0.08);
  node.style.background = `radial-gradient(circle at 50% 45%, ${c1} 0%, ${c0} 72%)`;

  const layerKey = `${mode}:${reducedMotion ? "rm" : "live"}:${accentRgb.join(",")}`;
  if (node.getAttribute("data-fx-layer-key") === layerKey) return node;
  node.setAttribute("data-fx-layer-key", layerKey);
  while (node.firstChild !== null) node.removeChild(node.firstChild);

  if (mode === "storm_sky") {
    const clouds = doc.createElement("div");
    clouds.setAttribute("data-fx-layer", "storm-clouds");
    clouds.style.position = "absolute";
    clouds.style.inset = "0";
    clouds.style.background = `radial-gradient(ellipse at 32% 18%, ${rgbTupleToCss(accentRgb, 0.28)} 0%, ${rgbTupleToCss(accentRgb, 0)} 56%), radial-gradient(ellipse at 70% 28%, ${rgbTupleToCss([0.85, 0.88, 1.0], 0.16)} 0%, ${rgbTupleToCss([0.06, 0.05, 0.09], 0)} 52%)`;
    clouds.style.animation = reducedMotion ? "none" : "ttdFxStormPulse 6.5s ease-in-out infinite";
    node.appendChild(clouds);
  } else if (mode === "spirit_array") {
    for (const [sizePct, dash, dur] of [["64%", "solid", "48s"], ["48%", "dashed", "72s"]] as const) {
      const ring = doc.createElement("div");
      ring.setAttribute("data-fx-layer", "spirit-ring");
      ring.style.position = "absolute";
      ring.style.left = "50%";
      ring.style.top = "50%";
      ring.style.width = sizePct;
      ring.style.aspectRatio = "1 / 1";
      ring.style.borderRadius = "50%";
      ring.style.border = `1px ${dash} ${rgbTupleToCss(accentRgb, 0.34)}`;
      ring.style.transform = "translate(-50%, -50%)";
      ring.style.animation = reducedMotion ? "none" : `ttdFxSpinSlow ${dur} linear infinite`;
      node.appendChild(ring);
    }
  }
  if (mode === "spirit_array" || mode === "samsara") {
    const moteCount = mode === "samsara" ? 10 : 8;
    for (let i = 0; i < moteCount; i += 1) {
      const mote = doc.createElement("div");
      mote.setAttribute("data-fx-layer", "mote");
      mote.style.position = "absolute";
      mote.style.left = `${(10 + ((i * 83) % 80)).toFixed(0)}%`;
      mote.style.top = `${(18 + ((i * 47) % 68)).toFixed(0)}%`;
      mote.style.width = `${3 + (i % 3)}px`;
      mote.style.height = `${3 + (i % 3)}px`;
      mote.style.borderRadius = "50%";
      mote.style.backgroundColor = rgbTupleToCss(accentRgb, 0.62);
      mote.style.boxShadow = `0 0 6px ${rgbTupleToCss(accentRgb, 0.45)}`;
      mote.style.animation = reducedMotion
        ? "none"
        : `ttdFxMoteDrift ${(10 + (i % 5) * 2.2).toFixed(1)}s ease-in-out ${(i * -1.3).toFixed(1)}s infinite`;
      node.appendChild(mote);
    }
  }
  return node;
}

/** Allocates pooled DOM layers for a single active non-combat FX instance inside `fxLayerRoot`. */
export function createFxDom(fxLayerRoot: HTMLElement, fx: ActiveFxInstance): PooledFxDom {
  const doc = fxLayerRoot.ownerDocument;
  const root = doc.createElement("div");
  root.setAttribute("data-fx-kind", fx.kind);
  root.setAttribute("data-reduced-motion", fx.reducedMotion ? "true" : "false");
  if (!fx.reducedMotion && fx.flipbookUrl !== null) root.setAttribute("data-fx-flipbook", fx.flipbookUrl);
  root.style.position = "absolute";
  root.style.left = `${(fx.centerXNorm * 100).toFixed(1)}%`;
  root.style.top = `${(fx.centerYNorm * 100).toFixed(1)}%`;
  root.style.width = `${fx.sizePx}px`;
  root.style.height = `${fx.sizePx}px`;
  root.style.pointerEvents = "none";
  root.style.transformOrigin = "center center";
  if (!fx.reducedMotion) root.style.willChange = "transform, opacity";

  let aura: HTMLElement | null = null;
  if (fx.auraColumn) {
    aura = doc.createElement("div");
    aura.style.position = "absolute";
    aura.style.inset = "-24% 18%";
    aura.style.background = `linear-gradient(0deg, ${rgbTupleToCss(fx.accentRgb, 0)} 0%, ${rgbTupleToCss(fx.accentRgb, 0.34)} 50%, ${rgbTupleToCss(fx.coreRgb, 0)} 100%)`;
    root.appendChild(aura);
  }

  const bloom = doc.createElement("div");
  bloom.style.position = "absolute";
  bloom.style.inset = "0";
  bloom.style.borderRadius = "50%";
  bloom.style.background = `radial-gradient(circle closest-side, ${rgbTupleToCss(fx.coreRgb, 0.52)} 0%, ${rgbTupleToCss(fx.accentRgb, 0.28)} 48%, ${rgbTupleToCss(fx.accentRgb, 0)} 96%)`;
  root.appendChild(bloom);

  const ring = doc.createElement("div");
  ring.style.position = "absolute";
  ring.style.inset = "8%";
  ring.style.borderRadius = "50%";
  ring.style.border = `2px solid ${rgbTupleToCss(fx.accentRgb, 0.85)}`;
  root.appendChild(ring);

  let flipbook: HTMLCanvasElement | null = null;
  if (!fx.reducedMotion && fx.flipbookUrl !== null) {
    // Per-cell radial vignette is already baked into the offscreen sheet canvas (no double vignette; RC507-P3-10).
    flipbook = createFlipbookCanvas(doc, fx.sizePx);
    root.appendChild(flipbook);
  }

  const sparks: HTMLElement[] = [];
  const halfBase = SPARK_BASE_DIAMETER_PX * 0.5;
  for (let i = 0; i < fx.sparkCount; i += 1) {
    const dot = doc.createElement("div");
    dot.style.position = "absolute";
    dot.style.left = "50%";
    dot.style.top = "50%";
    dot.style.width = `${SPARK_BASE_DIAMETER_PX}px`;
    dot.style.height = `${SPARK_BASE_DIAMETER_PX}px`;
    dot.style.marginLeft = `${-halfBase}px`;
    dot.style.marginTop = `${-halfBase}px`;
    dot.style.borderRadius = "50%";
    dot.style.backgroundColor = rgbTupleToCss(fx.coreRgb, 0.9);
    dot.style.boxShadow = `0 0 8px ${rgbTupleToCss(fx.accentRgb, 0.65)}`;
    if (!fx.reducedMotion) dot.style.willChange = "transform, opacity";
    root.appendChild(dot);
    sparks.push(dot);
  }

  fxLayerRoot.appendChild(root);
  return { root, bloom, ring, aura, flipbook, sparks };
}

/** Updates transform, opacity, canvas flipbook cell, and GPU-composited `transform: scale()` spark motes. */
export function syncFxDomNode(dom: PooledFxDom, fx: ActiveFxInstance, env: FxEnvelopeSample): void {
  const t = clamp01(fx.elapsedSec / Math.max(0.05, fx.durationSec));
  dom.root.style.opacity = env.alpha.toFixed(3);
  dom.root.style.transform = `translate(-50%, -50%) scale(${env.scale.toFixed(3)})`;
  dom.ring.style.transform = fx.reducedMotion ? "scale(1.000)" : `scale(${(0.75 + 0.5 * t).toFixed(3)})`;
  if (dom.flipbook !== null && fx.flipbookUrl !== null) {
    // Draw at full local alpha; `dom.root` carries the fade envelope (avoid double-fade).
    drawFlipbookCanvasFrame(dom.flipbook, fx.flipbookUrl, t, fx.cols, fx.rows, 1, {
      accentRgb: fx.accentRgb,
      additive: fx.additive,
    });
  }
  const motes = sampleSparkMotes(fx.id * 1.73, dom.sparks.length, t, fx.reducedMotion);
  for (let i = 0; i < dom.sparks.length; i += 1) {
    const dot = dom.sparks[i];
    const m = motes[i];
    if (dot === undefined || m === undefined) continue;
    const scale = (m.radiusPx * 2) / SPARK_BASE_DIAMETER_PX;
    dot.style.opacity = m.alpha.toFixed(3);
    const pxX = (m.xOffsetPct / 100) * fx.sizePx;
    const pxY = (m.yOffsetPct / 100) * fx.sizePx;
    dot.style.transform = `translate3d(${pxX.toFixed(1)}px, ${pxY.toFixed(1)}px, 0) scale(${scale.toFixed(3)})`;
  }
}
