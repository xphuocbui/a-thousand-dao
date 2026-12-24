/**
 * Pure zero-React, WebGLRenderer-safe non-combat FX controller mirroring `non_combat_vfx_fx.gd`.
 *
 * Manages breakthrough aura/stamp, mastery chime pulse, seal glow, way unlock,
 * tribulation flash, and divine ripple envelopes with:
 * - hard photosensitive cap: `<= 3` flash-class pulses per rolling 1000 ms window,
 * - strict `reduced_motion` mode (calm static glow, zero strobe oscillation),
 * - deterministic `advance(dtSeconds)` stepping (zero unmanaged timers),
 * - full cleanup on `dispose()` leaving zero orphan DOM nodes.
 */

export type NonCombatFxKind =
  | "breakthrough_aura"
  | "breakthrough_stamp"
  | "mastery_chime"
  | "seal_glow"
  | "tribulation_flash"
  | "divine_ripple"
  | "way_unlock";

export interface NonCombatFxOptions {
  readonly durationSec?: number;
  readonly intensity?: number;
  readonly reducedMotion?: boolean;
  readonly centerXNorm?: number;
  readonly centerYNorm?: number;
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

const FLASH_CLASS_KINDS: ReadonlySet<NonCombatFxKind> = new Set([
  "tribulation_flash",
  "breakthrough_stamp",
  "divine_ripple",
]);

const DEFAULT_DURATION_SEC: Readonly<Record<NonCombatFxKind, number>> = {
  breakthrough_aura: 1.4,
  breakthrough_stamp: 0.9,
  mastery_chime: 0.75,
  seal_glow: 1.1,
  tribulation_flash: 0.45,
  divine_ripple: 0.85,
  way_unlock: 1.25,
};

function clamp01(value: number): number {
  if (!Number.isFinite(value)) return 0;
  if (value <= 0) return 0;
  if (value >= 1) return 1;
  return value;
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
  const fadeIn = smoothstep(0.0, 0.16, t);
  const fadeOut = 1 - smoothstep(0.55, 1.0, t);
  const alpha = fadeIn * fadeOut * fx.intensity;
  const scale = fx.kind === "divine_ripple" || fx.kind === "breakthrough_aura"
    ? 0.85 + 0.35 * t
    : 0.96 + 0.08 * Math.sin(t * Math.PI);
  return {
    alpha,
    scale,
    strobeAmplitude: FLASH_CLASS_KINDS.has(fx.kind) ? Math.min(0.45, alpha * 0.65) : 0,
  };
}

/** Zero-React controller coordinating non-combat aura, chime, stamp, and flash effects. */
export class NonCombatFxController {
  private nextId = 1;
  private disposed = false;
  private reducedMotionDefault: boolean;
  private clockMs = 0;
  private readonly flashTimestampsMs: number[] = [];
  private readonly active: ActiveFxInstance[] = [];
  private overlayRoot: HTMLElement | null = null;
  private readonly nodeById = new Map<number, HTMLElement>();

  constructor(reducedMotion = false) {
    this.reducedMotionDefault = reducedMotion;
  }

  setReducedMotion(enabled: boolean): void {
    this.reducedMotionDefault = enabled;
  }

  getReducedMotion(): boolean {
    return this.reducedMotionDefault;
  }

  /** Attaches a non-interactive (`pointer-events: none`) container for optional visual FX nodes. */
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
    for (const node of this.nodeById.values()) {
      node.remove();
    }
    this.nodeById.clear();
    if (this.overlayRoot !== null) {
      this.overlayRoot.remove();
      this.overlayRoot = null;
    }
  }

  /** Triggers a non-combat FX envelope while enforcing the `<= 3 flash/s` safety cap. */
  trigger(kind: NonCombatFxKind, options: NonCombatFxOptions = {}, nowMs?: number): FxTriggerResult {
    if (this.disposed) {
      return { triggered: false, id: null, reason: "disposed" };
    }
    const ts = nowMs ?? this.clockMs;
    const isFlash = FLASH_CLASS_KINDS.has(kind);
    if (isFlash) {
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
    const instance: ActiveFxInstance = {
      id,
      kind,
      elapsedSec: 0,
      durationSec: Math.max(0.1, options.durationSec ?? DEFAULT_DURATION_SEC[kind]),
      intensity: clamp01(options.intensity ?? 1),
      reducedMotion: options.reducedMotion ?? this.reducedMotionDefault,
      centerXNorm: clamp01(options.centerXNorm ?? 0.5),
      centerYNorm: clamp01(options.centerYNorm ?? 0.45),
    };
    this.active.push(instance);
    this.syncOverlayNode(instance);
    return { triggered: true, id, reason: "ok" };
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
        const node = this.nodeById.get(current.id);
        if (node !== undefined) {
          node.remove();
          this.nodeById.delete(current.id);
        }
      } else {
        const updated: ActiveFxInstance = { ...current, elapsedSec: nextElapsed };
        this.active[i] = updated;
        this.syncOverlayNode(updated);
      }
    }
  }

  getActive(): readonly ActiveFxInstance[] {
    return this.active;
  }

  getRecentFlashCount(nowMs?: number): number {
    this.pruneFlashWindow(nowMs ?? this.clockMs);
    return this.flashTimestampsMs.length;
  }

  /** Releases all active instances and removes any attached overlay nodes cleanly. */
  dispose(): void {
    this.disposed = true;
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

  private syncOverlayNode(fx: ActiveFxInstance): void {
    if (this.overlayRoot === null) return;
    let node = this.nodeById.get(fx.id);
    if (node === undefined) {
      node = this.overlayRoot.ownerDocument.createElement("div");
      node.setAttribute("data-fx-kind", fx.kind);
      node.setAttribute("data-reduced-motion", fx.reducedMotion ? "true" : "false");
      node.style.position = "absolute";
      node.style.left = `${(fx.centerXNorm * 100).toFixed(1)}%`;
      node.style.top = `${(fx.centerYNorm * 100).toFixed(1)}%`;
      node.style.width = "220px";
      node.style.height = "220px";
      node.style.borderRadius = "50%";
      node.style.border = fx.kind === "tribulation_flash"
        ? "2px solid var(--ttd-cinnabar-light)"
        : fx.kind === "seal_glow"
          ? "2px solid var(--ttd-jade)"
          : "2px solid var(--ttd-brass)";
      node.style.pointerEvents = "none";
      node.style.transformOrigin = "center center";
      this.overlayRoot.appendChild(node);
      this.nodeById.set(fx.id, node);
    }
    const env = sampleFxEnvelope(fx);
    node.style.opacity = env.alpha.toFixed(3);
    node.style.transform = `translate(-50%, -50%) scale(${env.scale.toFixed(3)})`;
  }
}
