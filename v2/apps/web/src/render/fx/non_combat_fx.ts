/**
 * Pure zero-React, WebGLRenderer-safe non-combat VFX controller mirroring v1 `non_combat_vfx_fx.gd`.
 *
 * Drives all 7 real painted 4x4 flipbooks (`heal_lotus_bloom`, `heal_jade_rain`,
 * `heal_golden_furnace`, `imp_talisman_detonate`, `imp_cinnabar_seal`,
 * `imp_ko_heaven_shatter`, `imp_thunder_cloud`) plus rising spark motes, aura columns,
 * ink rings, and persistent storm-sky / spirit-array / samsara backdrops with:
 * - hard photosensitive cap: `<= 3` flash-class pulses per rolling 1000 ms window,
 * - strict `reduced_motion` mode (calm static glow, zero flipbook strobe),
 * - deterministic `advance(dtSeconds)` stepping (zero unmanaged timers),
 * - full cleanup on `dispose()` leaving zero orphan DOM nodes.
 */

import {
  NON_COMBAT_FLIPBOOKS,
  NON_COMBAT_FLIPBOOK_URLS,
  NON_COMBAT_FX_SPECS,
  computeFlipbookFrame,
  resolveNonCombatFxSpec,
  rgbTupleToCss,
  sampleSparkMotes,
  type FlipbookFrameSample,
  type LegacyNonCombatFxKind,
  type NonCombatFlipbookKey,
  type NonCombatFxKind,
  type NonCombatFxSpec,
  type NonCombatScreenCue,
  type RgbTuple,
  type SparkMoteSample,
} from "./non_combat_catalog.js";

export {
  NON_COMBAT_FLIPBOOKS,
  NON_COMBAT_FLIPBOOK_URLS,
  NON_COMBAT_FX_SPECS,
  computeFlipbookFrame,
  resolveNonCombatFxSpec,
  sampleSparkMotes,
};
export type {
  FlipbookFrameSample,
  LegacyNonCombatFxKind,
  NonCombatFlipbookKey,
  NonCombatFxKind,
  NonCombatFxSpec,
  NonCombatScreenCue,
  RgbTuple,
  SparkMoteSample,
};

export interface NonCombatFxOptions {
  readonly durationSec?: number | undefined;
  readonly intensity?: number | undefined;
  readonly reducedMotion?: boolean | undefined;
  readonly centerXNorm?: number | undefined;
  readonly centerYNorm?: number | undefined;
  readonly flipbookUrl?: string | null | undefined;
  readonly accentRgb?: RgbTuple | undefined;
  readonly auraColumn?: boolean | undefined;
}

export interface ActiveFxInstance {
  readonly id: number;
  readonly kind: NonCombatFxKind;
  readonly elapsedSec: number;
  readonly durationSec: number;
  readonly intensity: number;
  readonly reducedMotion: boolean;
  readonly centerXNorm: number;
  readonly centerYNorm: number;
  readonly flipbookUrl: string | null;
  readonly cols: number;
  readonly rows: number;
  readonly additive: boolean;
  readonly auraColumn: boolean;
  readonly sparkCount: number;
  readonly sizePx: number;
  readonly accentRgb: RgbTuple;
  readonly coreRgb: RgbTuple;
}

export interface FxTriggerResult {
  readonly triggered: boolean;
  readonly id: number | null;
  readonly reason: "ok" | "flash_rate_limit" | "disposed";
}

export interface FxEnvelopeSample {
  readonly alpha: number;
  readonly scale: number;
  readonly strobeAmplitude: number;
}

export const MAX_FLASHES_PER_SECOND = 3;
export const FLASH_WINDOW_MS = 1000;
export const MIN_FLASH_GAP_MS = 340;

type BackdropMode = "storm_sky" | "spirit_array" | "samsara";

interface PooledFxDom {
  readonly root: HTMLElement;
  readonly bloom: HTMLElement;
  readonly ring: HTMLElement;
  readonly aura: HTMLElement | null;
  readonly flipbook: HTMLElement | null;
  readonly sparks: readonly HTMLElement[];
}

function clamp01(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return value <= 0 ? 0 : value >= 1 ? 1 : value;
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = clamp01((x - edge0) / Math.max(1e-6, edge1 - edge0));
  return t * t * (3 - 2 * t);
}

/** Computes a calm, photosensitive-safe alpha/scale envelope for an active FX instance. */
export function sampleFxEnvelope(fx: ActiveFxInstance): FxEnvelopeSample {
  const t = clamp01(fx.elapsedSec / Math.max(0.05, fx.durationSec));
  if (fx.reducedMotion) {
    return {
      alpha: (1 - t) * 0.38 * fx.intensity,
      scale: 1.0,
      strobeAmplitude: 0,
    };
  }
  const spec = resolveNonCombatFxSpec(fx.kind);
  const fadeIn = smoothstep(0.0, 0.16, t);
  const fadeOut = 1 - smoothstep(0.55, 1.0, t);
  const alpha = fadeIn * fadeOut * fx.intensity;
  const scale =
    fx.kind === "divine_ripple" || fx.kind === "breakthrough_aura" || fx.kind === "breakthrough"
      ? 0.85 + 0.35 * t
      : 0.96 + 0.08 * Math.sin(t * Math.PI);
  return {
    alpha,
    scale,
    strobeAmplitude: spec.flashClass ? Math.min(0.45, alpha * 0.65) : 0,
  };
}

/** Zero-React controller coordinating all 7 painted flipbooks and non-combat FX cues. */
export class NonCombatFxController {
  private nextId = 1;
  private disposed = false;
  private reducedMotionDefault: boolean;
  private clockMs = 0;
  private readonly flashTimestampsMs: number[] = [];
  private readonly active: ActiveFxInstance[] = [];
  private overlayRoot: HTMLElement | null = null;
  private backdropNode: HTMLElement | null = null;
  private backdropMode: BackdropMode | null = null;
  private readonly domById = new Map<number, PooledFxDom>();
  private readonly autoAnimate: boolean;
  private rafId: number | null = null;
  private lastRafMs: number | null = null;

  constructor(reducedMotion = false, options: { readonly autoAnimate?: boolean } = {}) {
    this.reducedMotionDefault = reducedMotion;
    this.autoAnimate =
      options.autoAnimate ?? (typeof requestAnimationFrame === "function" && typeof cancelAnimationFrame === "function");
  }

  setReducedMotion(enabled: boolean): void {
    this.reducedMotionDefault = enabled;
  }

  getReducedMotion(): boolean {
    return this.reducedMotionDefault;
  }

  /** Attaches a non-interactive (`pointer-events: none`) container for visual FX layers. */
  attachOverlay(parent: HTMLElement): void {
    if (this.disposed) return;
    this.detachOverlay();
    const el = parent.ownerDocument.createElement("div");
    el.setAttribute("data-non-combat-fx", "true");
    el.style.position = "absolute";
    el.style.inset = "0";
    el.style.overflow = "hidden";
    el.style.pointerEvents = "none";
    el.style.zIndex = "5";
    parent.appendChild(el);
    this.overlayRoot = el;
  }

  detachOverlay(): void {
    for (const dom of this.domById.values()) {
      dom.root.remove();
    }
    this.domById.clear();
    if (this.backdropNode !== null) {
      this.backdropNode.remove();
      this.backdropNode = null;
      this.backdropMode = null;
    }
    if (this.overlayRoot !== null) {
      this.overlayRoot.remove();
      this.overlayRoot = null;
    }
  }

  /** Triggers any legacy FX kind or screen cue while enforcing `<= 3 flash/s`. */
  trigger(
    kind: NonCombatFxKind,
    options: NonCombatFxOptions = {},
    nowMs?: number,
  ): FxTriggerResult {
    if (this.disposed) {
      return { triggered: false, id: null, reason: "disposed" };
    }
    const spec = resolveNonCombatFxSpec(kind);
    const ts = nowMs ?? this.clockMs;
    if (spec.flashClass) {
      this.pruneFlashWindow(ts);
      const lastTs = this.flashTimestampsMs[this.flashTimestampsMs.length - 1];
      if (
        this.flashTimestampsMs.length >= MAX_FLASHES_PER_SECOND ||
        (lastTs !== undefined && ts - lastTs < MIN_FLASH_GAP_MS)
      ) {
        return { triggered: false, id: null, reason: "flash_rate_limit" };
      }
      this.flashTimestampsMs.push(ts);
    }

    const id = this.nextId;
    this.nextId += 1;
    const reducedMotion = options.reducedMotion ?? this.reducedMotionDefault;
    const durationSec = Math.max(
      0.1,
      options.durationSec ?? (reducedMotion ? Math.min(0.45, spec.durationSec) : spec.durationSec),
    );
    const instance: ActiveFxInstance = {
      id,
      kind,
      elapsedSec: 0,
      durationSec,
      intensity: clamp01(options.intensity ?? 1),
      reducedMotion,
      centerXNorm: clamp01(options.centerXNorm ?? spec.centerXNorm),
      centerYNorm: clamp01(options.centerYNorm ?? spec.centerYNorm),
      flipbookUrl: options.flipbookUrl !== undefined ? options.flipbookUrl : spec.flipbookUrl,
      cols: spec.cols,
      rows: spec.rows,
      additive: spec.additive,
      auraColumn: options.auraColumn ?? spec.auraColumn,
      sparkCount: spec.sparkCount,
      sizePx: spec.sizePx,
      accentRgb: options.accentRgb ?? spec.accentRgb,
      coreRgb: spec.coreRgb,
    };
    this.active.push(instance);
    if (spec.persistentBackdrop !== "none") {
      this.mountBackdrop(spec.persistentBackdrop, instance.accentRgb, reducedMotion);
    }
    this.syncDom(instance);
    this.ensureRafRunning();
    return { triggered: true, id, reason: "ok" };
  }

  /** Convenience alias matching v1 screen-cue terminology (`breakthrough`, `alchemy`, etc.). */
  triggerCue(
    cue: NonCombatScreenCue,
    options: NonCombatFxOptions = {},
    nowMs?: number,
  ): FxTriggerResult {
    return this.trigger(cue, options, nowMs);
  }

  /** Mounts or updates the storm-sky backdrop for Heavenly Tribulation screens. */
  attachStormSkyBackdrop(reducedMotion?: boolean): void {
    const spec = resolveNonCombatFxSpec("tribulation");
    this.mountBackdrop("storm_sky", spec.accentRgb, reducedMotion ?? this.reducedMotionDefault);
  }

  /** Mounts or updates the rotating Cave Abode spirit-array layer (`tierLevel: 1..5`). */
  attachSpiritArrayLayer(tierLevel = 1, reducedMotion?: boolean): void {
    const spec = resolveNonCombatFxSpec("spirit_array");
    const clampedTier = Math.min(5, Math.max(1, Math.floor(tierLevel)));
    this.mountBackdrop(
      "spirit_array",
      spec.accentRgb,
      reducedMotion ?? this.reducedMotionDefault,
      0.18 + 0.038 * (clampedTier - 1),
    );
  }

  /** Mounts or updates the slow Samsara succession backdrop. */
  attachSamsaraBackdrop(reducedMotion?: boolean): void {
    const spec = resolveNonCombatFxSpec("samsara_backdrop");
    this.mountBackdrop("samsara", spec.accentRgb, reducedMotion ?? this.reducedMotionDefault, 0.22);
  }

  /** Fires a single rate-limited tribulation lightning flash using `imp_thunder_cloud.webp`. */
  triggerLightningFlash(options: NonCombatFxOptions = {}, nowMs?: number): FxTriggerResult {
    return this.trigger("tribulation_flash", options, nowMs);
  }

  /** Fires a rate-limited gold-seal rim ripple matching v1 `play_divine_ripple`. */
  playDivineRipple(options: NonCombatFxOptions = {}, nowMs?: number): FxTriggerResult {
    return this.trigger("divine_ripple", options, nowMs);
  }

  /** Returns the current 4x4 sprite-sheet frame metadata for an active FX instance. */
  getFlipbookFrame(fxId: number): FlipbookFrameSample | null {
    const found = this.active.find((item) => item.id === fxId);
    if (found === undefined || found.flipbookUrl === null || found.reducedMotion) return null;
    const progress = clamp01(found.elapsedSec / Math.max(0.05, found.durationSec));
    return computeFlipbookFrame(progress, found.cols, found.rows);
  }

  /** Deterministically advances active FX envelopes and drops completed ones. */
  advance(dtSeconds: number): void {
    if (this.disposed) return;
    const dt = Math.max(0, Number.isFinite(dtSeconds) ? dtSeconds : 0);
    this.clockMs += dt * 1000;
    this.pruneFlashWindow(this.clockMs);

    for (let i = this.active.length - 1; i >= 0; i -= 1) {
      const current = this.active[i];
      if (current === undefined) continue;
      const nextElapsed = current.elapsedSec + dt;
      if (nextElapsed >= current.durationSec) {
        this.active.splice(i, 1);
        const dom = this.domById.get(current.id);
        if (dom !== undefined) {
          dom.root.remove();
          this.domById.delete(current.id);
        }
      } else {
        const updated: ActiveFxInstance = { ...current, elapsedSec: nextElapsed };
        this.active[i] = updated;
        this.syncDom(updated);
      }
    }
    if (this.active.length === 0) {
      this.stopRaf();
    }
  }

  private ensureRafRunning(): void {
    if (!this.autoAnimate || this.disposed || this.rafId !== null || this.active.length === 0) {
      return;
    }
    this.lastRafMs = null;
    const tick = (tsMs: number): void => {
      this.rafId = null;
      if (this.disposed || this.active.length === 0) {
        this.lastRafMs = null;
        return;
      }
      const prev = this.lastRafMs;
      this.lastRafMs = tsMs;
      if (prev !== null) {
        const dtSec = Math.min(0.1, Math.max(0, (tsMs - prev) / 1000));
        this.advance(dtSec);
      }
      if (!this.disposed && this.active.length > 0) {
        this.rafId = requestAnimationFrame(tick);
      }
    };
    this.rafId = requestAnimationFrame(tick);
  }

  private stopRaf(): void {
    if (this.rafId !== null && typeof cancelAnimationFrame === "function") {
      cancelAnimationFrame(this.rafId);
    }
    this.rafId = null;
    this.lastRafMs = null;
  }

  getActive(): readonly ActiveFxInstance[] {
    return this.active;
  }

  getActiveBackdrop(): BackdropMode | null {
    return this.backdropMode;
  }

  getRecentFlashCount(nowMs?: number): number {
    this.pruneFlashWindow(nowMs ?? this.clockMs);
    return this.flashTimestampsMs.length;
  }

  /** Releases all active instances and removes all overlay/backdrop DOM nodes cleanly. */
  dispose(): void {
    this.disposed = true;
    this.stopRaf();
    this.active.length = 0;
    this.flashTimestampsMs.length = 0;
    this.detachOverlay();
  }

  private pruneFlashWindow(nowMs: number): void {
    while (
      this.flashTimestampsMs.length > 0 &&
      nowMs - (this.flashTimestampsMs[0] ?? 0) >= FLASH_WINDOW_MS
    ) {
      this.flashTimestampsMs.shift();
    }
  }

  private mountBackdrop(
    mode: BackdropMode,
    accentRgb: RgbTuple,
    reducedMotion: boolean,
    opacity = 0.28,
  ): void {
    this.backdropMode = mode;
    if (this.overlayRoot === null) return;
    const doc = this.overlayRoot.ownerDocument;
    if (this.backdropNode === null) {
      const node = doc.createElement("div");
      node.setAttribute("data-fx-backdrop", mode);
      node.style.position = "absolute";
      node.style.inset = "0";
      node.style.pointerEvents = "none";
      node.style.zIndex = "0";
      this.overlayRoot.insertBefore(node, this.overlayRoot.firstChild);
      this.backdropNode = node;
    }
    this.backdropNode.setAttribute("data-fx-backdrop", mode);
    this.backdropNode.setAttribute("data-reduced-motion", reducedMotion ? "true" : "false");
    const c1 = rgbTupleToCss(accentRgb, mode === "storm_sky" ? 0.30 : opacity);
    const c0 = rgbTupleToCss([0.06, 0.05, 0.09], mode === "storm_sky" ? 0.72 : 0.08);
    this.backdropNode.style.background = `radial-gradient(circle at 50% 45%, ${c1} 0%, ${c0} 72%)`;
  }

  private syncDom(fx: ActiveFxInstance): void {
    if (this.overlayRoot === null) return;
    const doc = this.overlayRoot.ownerDocument;
    let dom = this.domById.get(fx.id);
    if (dom === undefined) {
      const root = doc.createElement("div");
      root.setAttribute("data-fx-kind", fx.kind);
      root.setAttribute("data-reduced-motion", fx.reducedMotion ? "true" : "false");
      if (fx.flipbookUrl !== null) root.setAttribute("data-fx-flipbook", fx.flipbookUrl);
      root.style.position = "absolute";
      root.style.left = `${(fx.centerXNorm * 100).toFixed(1)}%`;
      root.style.top = `${(fx.centerYNorm * 100).toFixed(1)}%`;
      root.style.width = `${fx.sizePx}px`;
      root.style.height = `${fx.sizePx}px`;
      root.style.pointerEvents = "none";
      root.style.transformOrigin = "center center";

      let aura: HTMLElement | null = null;
      if (fx.auraColumn) {
        aura = doc.createElement("div");
        aura.style.position = "absolute";
        aura.style.inset = "-24% 18%";
        aura.style.background = `linear-gradient(0deg, ${rgbTupleToCss(fx.accentRgb, 0)} 0%, ${rgbTupleToCss(fx.accentRgb, 0.34)} 50%, ${rgbTupleToCss(fx.coreRgb, 0)} 100%)`;
        aura.style.mixBlendMode = "screen";
        root.appendChild(aura);
      }

      const bloom = doc.createElement("div");
      bloom.style.position = "absolute";
      bloom.style.inset = "0";
      bloom.style.borderRadius = "50%";
      bloom.style.background = `radial-gradient(circle, ${rgbTupleToCss(fx.coreRgb, 0.52)} 0%, ${rgbTupleToCss(fx.accentRgb, 0.28)} 42%, ${rgbTupleToCss(fx.accentRgb, 0)} 74%)`;
      bloom.style.mixBlendMode = "screen";
      root.appendChild(bloom);

      const ring = doc.createElement("div");
      ring.style.position = "absolute";
      ring.style.inset = "8%";
      ring.style.borderRadius = "50%";
      ring.style.border = `2px solid ${rgbTupleToCss(fx.accentRgb, 0.85)}`;
      root.appendChild(ring);

      let flipbook: HTMLElement | null = null;
      if (!fx.reducedMotion && fx.flipbookUrl !== null) {
        flipbook = doc.createElement("div");
        flipbook.style.position = "absolute";
        flipbook.style.inset = "0";
        flipbook.style.backgroundImage = `url("${fx.flipbookUrl}")`;
        flipbook.style.backgroundRepeat = "no-repeat";
        flipbook.style.backgroundSize = `${fx.cols * 100}% ${fx.rows * 100}%`;
        flipbook.style.mixBlendMode = fx.additive ? "screen" : "normal";
        root.appendChild(flipbook);
      }

      const sparks: HTMLElement[] = [];
      for (let i = 0; i < fx.sparkCount; i += 1) {
        const dot = doc.createElement("div");
        dot.style.position = "absolute";
        dot.style.left = "50%";
        dot.style.top = "50%";
        dot.style.borderRadius = "50%";
        dot.style.backgroundColor = rgbTupleToCss(fx.coreRgb, 0.9);
        dot.style.boxShadow = `0 0 8px ${rgbTupleToCss(fx.accentRgb, 0.65)}`;
        root.appendChild(dot);
        sparks.push(dot);
      }

      this.overlayRoot.appendChild(root);
      dom = { root, bloom, ring, aura, flipbook, sparks };
      this.domById.set(fx.id, dom);
    }

    const env = sampleFxEnvelope(fx);
    const t = clamp01(fx.elapsedSec / Math.max(0.05, fx.durationSec));
    dom.root.style.opacity = env.alpha.toFixed(3);
    dom.root.style.transform = `translate(-50%, -50%) scale(${env.scale.toFixed(3)})`;
    dom.ring.style.transform = `scale(${(0.75 + 0.5 * t).toFixed(3)})`;
    if (dom.flipbook !== null) {
      const frame = computeFlipbookFrame(t, fx.cols, fx.rows);
      dom.flipbook.style.backgroundPosition = `${frame.bgPosXPercent.toFixed(2)}% ${frame.bgPosYPercent.toFixed(2)}%`;
      dom.flipbook.style.opacity = frame.opacity.toFixed(3);
    }
    const motes = sampleSparkMotes(fx.id * 1.73, dom.sparks.length, t, fx.reducedMotion);
    for (let i = 0; i < dom.sparks.length; i += 1) {
      const dot = dom.sparks[i];
      const m = motes[i];
      if (dot === undefined || m === undefined) continue;
      const d = m.radiusPx * 2;
      dot.style.width = `${d.toFixed(1)}px`;
      dot.style.height = `${d.toFixed(1)}px`;
      dot.style.opacity = m.alpha.toFixed(3);
      const pxX = (m.xOffsetPct / 100) * fx.sizePx;
      const pxY = (m.yOffsetPct / 100) * fx.sizePx;
      dot.style.transform = `translate(${pxX.toFixed(1)}px, ${pxY.toFixed(1)}px)`;
    }
  }
}
