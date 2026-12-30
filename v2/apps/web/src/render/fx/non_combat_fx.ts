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
import {
  createFxDom,
  mountFxBackdrop,
  syncFxDomNode,
  type BackdropLook,
  type BackdropMode,
  type PooledFxDom,
} from "./non_combat_fx_dom.js";
import {
  DIVINE_RIPPLE_MAX_PER_SEC,
  DIVINE_RIPPLE_MIN_GAP_MS,
  GLOBAL_FLASH_WINDOW_MS,
  GLOBAL_MAX_FLASHES_PER_SECOND,
  NON_COMBAT_MIN_FLASH_GAP_MS,
  getGlobalFlashesInWindow,
  pruneGlobalFlashLimiter,
  resetGlobalFlashLimiterForTest,
  tryAdmitGlobalDivineRipple,
  tryAdmitGlobalFlash,
} from "./fx_flash_limiter.js";
import { releaseFlipbookCanvasCache, retainFlipbookCanvasCache, scheduleIdleFlipbookPrebake } from "./non_combat_fx_canvas.js";

export {
  DIVINE_RIPPLE_MAX_PER_SEC,
  DIVINE_RIPPLE_MIN_GAP_MS,
  NON_COMBAT_FLIPBOOKS,
  NON_COMBAT_FLIPBOOK_URLS,
  NON_COMBAT_FX_SPECS,
  computeFlipbookFrame,
  resetGlobalFlashLimiterForTest,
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

export const MAX_FLASHES_PER_SECOND = GLOBAL_MAX_FLASHES_PER_SECOND;
export const FLASH_WINDOW_MS = GLOBAL_FLASH_WINDOW_MS;
export const MIN_FLASH_GAP_MS = NON_COMBAT_MIN_FLASH_GAP_MS;
const MAX_ACTIVE_FX = 12;
const DEFAULT_BACKDROP_OPACITY = 0.28;

function isStrobeNonCombatFlipbook(url: string | null): boolean {
  if (url === null || url.length === 0) return false;
  const slash = url.lastIndexOf("/");
  const base = (slash >= 0 ? url.slice(slash + 1) : url).toLowerCase();
  return base.startsWith("imp_") || base.startsWith("t3_") || base.startsWith("trib_");
}

function clamp01(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return value <= 0 ? 0 : value >= 1 ? 1 : value;
}

function wallNowMs(): number {
  return typeof performance === "undefined" ? Date.now() : performance.now();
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
  /** Monotonic flash clock. Maps real wall time or explicit test timestamps onto one timeline. */
  private clockMs = 0;
  private wallOffsetMs = 0;
  private hasExplicitClock = false;
  private readonly active: ActiveFxInstance[] = [];
  private backdropRoot: HTMLElement | null = null;
  private fxLayerRoot: HTMLElement | null = null;
  private overlayCleanup: (() => void) | null = null;
  private backdropNode: HTMLElement | null = null;
  private backdropMode: BackdropMode | null = null;
  /** Backdrop owned by the screen itself; cue backdrops borrow the layer and hand it back. */
  private attachedBackdrop: BackdropLook | null = null;
  private readonly domById = new Map<number, PooledFxDom>();
  private readonly autoAnimate: boolean;
  private rafId: number | null = null;
  private lastRafMs: number | null = null;

  constructor(reducedMotion = false, options: { readonly autoAnimate?: boolean } = {}) {
    this.reducedMotionDefault = reducedMotion;
    this.autoAnimate =
      options.autoAnimate ?? (typeof requestAnimationFrame === "function" && typeof cancelAnimationFrame === "function");
    retainFlipbookCanvasCache();
  }

  setReducedMotion(enabled: boolean): void {
    this.reducedMotionDefault = enabled;
    if (this.attachedBackdrop !== null) {
      this.attachedBackdrop = { ...this.attachedBackdrop, reducedMotion: enabled };
    }
    if (enabled) {
      for (let i = 0; i < this.active.length; i += 1) {
        const fx = this.active[i];
        if (fx === undefined || fx.reducedMotion) continue;
        const calmed: ActiveFxInstance = { ...fx, reducedMotion: true, flipbookUrl: null };
        this.active[i] = calmed;
        const dom = this.domById.get(fx.id);
        if (dom !== undefined) {
          dom.root.setAttribute("data-reduced-motion", "true");
          dom.root.removeAttribute("data-fx-flipbook");
          if (dom.flipbook !== null) {
            dom.flipbook.getContext?.("2d")?.clearRect(0, 0, dom.flipbook.width, dom.flipbook.height);
            dom.flipbook.remove();
            this.domById.set(fx.id, { ...dom, flipbook: null });
          }
        }
        this.syncDom(calmed);
      }
    }
    this.refreshBackdrop();
  }

  getReducedMotion(): boolean {
    return this.reducedMotionDefault;
  }

  /**
   * Attaches two non-interactive (`pointer-events: none`) sibling layers so persistent
   * backdrops sit strictly behind `zIndex: 10` route content (`zIndex: 1`, first child)
   * while foreground FX bursts sit strictly above it (`zIndex: 25`, last child; RC07-P0-01).
   */
  attachOverlay(parent: HTMLElement): void {
    if (this.disposed) return;
    this.detachOverlay();
    const doc = parent.ownerDocument;
    const backdropEl = doc.createElement("div");
    backdropEl.setAttribute("data-non-combat-fx-backdrop", "true");
    backdropEl.style.position = "absolute";
    backdropEl.style.inset = "0";
    backdropEl.style.overflow = "hidden";
    backdropEl.style.pointerEvents = "none";
    backdropEl.style.zIndex = "1";
    parent.insertBefore(backdropEl, parent.firstChild);

    const fxEl = doc.createElement("div");
    fxEl.setAttribute("data-non-combat-fx", "true");
    fxEl.style.position = "absolute";
    fxEl.style.inset = "0";
    fxEl.style.overflow = "hidden";
    fxEl.style.pointerEvents = "none";
    fxEl.style.zIndex = "25";
    parent.appendChild(fxEl);

    this.backdropRoot = backdropEl;
    this.fxLayerRoot = fxEl;
    // Pin overlay slices to visible viewport when attached onto a scrollable route (RC507-P1-10).
    const syncViewportSlice = (): void => {
      const scrollable = parent.scrollHeight > parent.clientHeight + 1;
      const topCss = scrollable ? `${parent.scrollTop}px` : "0";
      const heightCss = scrollable ? `${parent.clientHeight}px` : "100%";
      backdropEl.style.top = topCss;
      backdropEl.style.bottom = scrollable ? "auto" : "0";
      backdropEl.style.height = heightCss;
      fxEl.style.top = topCss;
      fxEl.style.bottom = scrollable ? "auto" : "0";
      fxEl.style.height = heightCss;
    };
    syncViewportSlice();
    parent.addEventListener("scroll", syncViewportSlice, { passive: true });
    let ro: ResizeObserver | null = null;
    if (typeof ResizeObserver === "function") { ro = new ResizeObserver(syncViewportSlice); ro.observe(parent); }
    const cancelPrebake = this.reducedMotionDefault ? null : scheduleIdleFlipbookPrebake(doc, NON_COMBAT_FLIPBOOK_URLS);
    this.overlayCleanup = () => { cancelPrebake?.(); parent.removeEventListener("scroll", syncViewportSlice); ro?.disconnect(); };
    this.refreshBackdrop();
    for (const fx of this.active) this.syncDom(fx);
  }

  detachOverlay(): void {
    this.overlayCleanup?.();
    this.overlayCleanup = null;
    for (const dom of this.domById.values()) dom.root.remove();
    this.domById.clear();
    this.backdropNode?.remove();
    this.backdropNode = null;
    this.backdropMode = null;
    this.backdropRoot?.remove();
    this.backdropRoot = null;
    this.fxLayerRoot?.remove();
    this.fxLayerRoot = null;
  }

  /** Triggers any legacy FX kind or screen cue while enforcing `<= 3 flash/s`. */
  trigger(
    kind: NonCombatFxKind,
    options: NonCombatFxOptions = {},
    nowMs?: number,
  ): FxTriggerResult {
    if (this.disposed) return { triggered: false, id: null, reason: "disposed" };
    const spec = resolveNonCombatFxSpec(kind);
    const reducedMotion = options.reducedMotion ?? this.reducedMotionDefault;
    const ts = this.syncClock(nowMs);
    const effectiveFlipUrl = options.flipbookUrl !== undefined ? options.flipbookUrl : spec.flipbookUrl;
    const isRateLimitedCue = spec.flashClass || spec.additive || isStrobeNonCombatFlipbook(effectiveFlipUrl);
    if (kind === "divine_ripple") {
      if (!tryAdmitGlobalDivineRipple(ts)) {
        return { triggered: false, id: null, reason: "flash_rate_limit" };
      }
      // Match v1 oracle `non_combat_vfx_fx.gd:1079-1081`: replace any existing divine_ripple node.
      for (let i = this.active.length - 1; i >= 0; i -= 1) {
        const cur = this.active[i];
        if (cur?.kind === "divine_ripple") {
          this.active.splice(i, 1);
          const oldDom = this.domById.get(cur.id);
          if (oldDom !== undefined) { oldDom.root.remove(); this.domById.delete(cur.id); }
        }
      }
    } else if (isRateLimitedCue) {
      if (!tryAdmitGlobalFlash(ts, spec.flashClass ? MIN_FLASH_GAP_MS : 0)) {
        return { triggered: false, id: null, reason: "flash_rate_limit" };
      }
    }

    let evictedBackdrop = false;
    while (this.active.length >= MAX_ACTIVE_FX) {
      const evicted = this.active.shift();
      if (evicted !== undefined) {
        if (resolveNonCombatFxSpec(evicted.kind).persistentBackdrop !== "none") evictedBackdrop = true;
        const evictedDom = this.domById.get(evicted.id);
        if (evictedDom !== undefined) { evictedDom.root.remove(); this.domById.delete(evicted.id); }
      }
    }

    const id = this.nextId;
    this.nextId += 1;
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
      flipbookUrl: reducedMotion ? null : (options.flipbookUrl !== undefined ? options.flipbookUrl : spec.flipbookUrl),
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
    if (evictedBackdrop || spec.persistentBackdrop !== "none") this.refreshBackdrop();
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
    this.setAttachedBackdrop("storm_sky", spec.accentRgb, reducedMotion);
  }

  /** Mounts or updates the rotating Cave Abode spirit-array layer (`tierLevel: 1..5`). */
  attachSpiritArrayLayer(tierLevel = 1, reducedMotion?: boolean): void {
    const spec = resolveNonCombatFxSpec("spirit_array");
    const clampedTier = Math.min(5, Math.max(1, Math.floor(tierLevel)));
    this.setAttachedBackdrop(
      "spirit_array",
      spec.accentRgb,
      reducedMotion,
      0.18 + 0.038 * (clampedTier - 1),
    );
  }

  /** Mounts or updates the slow Samsara succession backdrop. */
  attachSamsaraBackdrop(reducedMotion?: boolean): void {
    const spec = resolveNonCombatFxSpec("samsara_backdrop");
    this.setAttachedBackdrop("samsara", spec.accentRgb, reducedMotion, 0.22);
  }

  /** Removes the screen-owned backdrop; a running cue keeps its own until it ends. */
  clearBackdrop(): void {
    this.attachedBackdrop = null;
    this.refreshBackdrop();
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
    if (!this.hasExplicitClock) {
      this.clockMs = Math.max(this.clockMs, wallNowMs());
      this.hasExplicitClock = true;
    }
    this.clockMs += dt * 1000;
    // A caller stepping time by hand moves ahead of the wall clock: carry on from there.
    this.wallOffsetMs = Math.max(this.wallOffsetMs, this.clockMs - wallNowMs());
    this.stepActive(dt);
  }

  private stepActive(dt: number): void {
    pruneGlobalFlashLimiter(this.clockMs);
    let expired = false;
    for (let i = this.active.length - 1; i >= 0; i -= 1) {
      const current = this.active[i];
      if (current === undefined) continue;
      const nextElapsed = current.elapsedSec + dt;
      if (nextElapsed >= current.durationSec) {
        this.active.splice(i, 1);
        expired = true;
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
    if (expired) this.refreshBackdrop();
    if (this.active.length === 0) {
      this.stopRaf();
    }
  }

  /**
   * Resolves the wall-clock timestamp for the global flash ledger.
   * Omitted `nowMs` uses real `performance.now()` (or carries forward an explicit test clock
   * anchored on this controller so mixing explicit and omitted calls stays monotonic).
   */
  private syncClock(nowMs?: number): number {
    const rawWall = wallNowMs();
    if (nowMs !== undefined && Number.isFinite(nowMs)) {
      this.hasExplicitClock = true;
      this.clockMs = nowMs;
      this.wallOffsetMs = nowMs - rawWall;
      return this.clockMs;
    }
    if (this.hasExplicitClock) {
      this.clockMs = Math.max(this.clockMs, rawWall + this.wallOffsetMs);
      return this.clockMs;
    }
    this.clockMs = Math.max(this.clockMs, rawWall);
    return this.clockMs;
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
        this.syncClock();
        this.stepActive(dtSec);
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
    return getGlobalFlashesInWindow(this.syncClock(nowMs));
  }

  /** Releases all active instances and removes all overlay/backdrop DOM nodes cleanly. */
  dispose(): void {
    if (this.disposed) return;
    this.disposed = true;
    this.attachedBackdrop = null;
    this.stopRaf();
    this.active.length = 0;
    this.detachOverlay();
    releaseFlipbookCanvasCache();
  }

  private setAttachedBackdrop(
    mode: BackdropMode,
    accentRgb: RgbTuple,
    reducedMotion = this.reducedMotionDefault,
    opacity = DEFAULT_BACKDROP_OPACITY,
  ): void {
    if (this.disposed) return;
    this.attachedBackdrop = { mode, accentRgb, reducedMotion, opacity };
    this.refreshBackdrop();
  }

  /** Shows the newest running cue's backdrop, else the screen's own, else none. */
  private refreshBackdrop(): void {
    let look = this.attachedBackdrop;
    for (const fx of this.active) {
      const mode = resolveNonCombatFxSpec(fx.kind).persistentBackdrop;
      if (mode === "none") continue;
      if (mode === this.attachedBackdrop?.mode) {
        if (fx.reducedMotion && look !== null && !look.reducedMotion) look = { ...look, reducedMotion: true };
        continue;
      }
      const { accentRgb, reducedMotion } = fx;
      look = { mode, accentRgb, reducedMotion, opacity: DEFAULT_BACKDROP_OPACITY };
    }
    if (look !== null) {
      this.mountBackdrop(look);
      return;
    }
    this.backdropNode?.remove();
    this.backdropNode = null;
    this.backdropMode = null;
  }

  private mountBackdrop(look: BackdropLook): void {
    this.backdropMode = look.mode;
    if (this.backdropRoot === null) return;
    this.backdropNode = mountFxBackdrop(this.backdropRoot, this.backdropNode, look);
  }

  private syncDom(fx: ActiveFxInstance): void {
    if (this.fxLayerRoot === null) return;
    let dom = this.domById.get(fx.id);
    if (dom === undefined) {
      dom = createFxDom(this.fxLayerRoot, fx);
      this.domById.set(fx.id, dom);
    }
    syncFxDomNode(dom, fx, sampleFxEnvelope(fx));
  }
}
