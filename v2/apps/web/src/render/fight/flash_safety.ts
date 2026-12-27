/**
 * Photosensitive flash-rate safety limiter (`<= 3 flash/s` wall-clock hard cap).
 *
 * Extracted from `palette.ts` / `fight_scene.ts` so both pure scrub-exact timeline
 * evaluation (`clampFlashEvents` with `playbackSpeed` scaling) and live `FightScene`
 * wall-clock gating (`FlashSafetyLimiter` on `performance.now()`) share one contract.
 */

import {
  getGlobalFlashesInWindow,
  resetGlobalFlashLimiterForTest,
  tryAdmitGlobalFlash,
} from "../fx/fx_flash_limiter.js";

export { resetGlobalFlashLimiterForTest };

/** Hard photosensitive safety cap mandated by Blueprint §4.2 & wave3-spec (`<= 3 flash/s`). */
export const MAX_FLASHES_PER_SECOND = 3;
export const FLASH_WINDOW_MS = 1000;
const FLASH_ENVELOPE_MS = 240;

export interface ClampFlashOptions {
  /** Effective playback speed multiplier (`speed * paceMult`, default `1`, clamped `>= 1`). */
  readonly playbackSpeed?: number | undefined;
}

export interface ClampFlashResult {
  readonly allowedFlashesInWindow: number;
  readonly flashIntensity: number;
  readonly suppressedCount: number;
  /** Latest admitted candidate timestamp `<= tMs` inside the active flash envelope, or `null`. */
  readonly latestFlashMs: number | null;
  /** Ordered list of all admitted candidate timestamps `<= tMs`. */
  readonly acceptedTimestampsMs: readonly number[];
  /** Per-event set of candidate timestamps `<= tMs` admitted by the rolling window cap. */
  readonly admittedSet: ReadonlySet<number>;
  /** Per-event set of candidate timestamps `<= tMs` suppressed by the rolling window cap. */
  readonly suppressedSet: ReadonlySet<number>;
}

/**
 * Pure deterministic flash limiter enforcing `<= 3 flash/s` in real wall-clock time.
 *
 * Uses a unified half-open `(t - effWindowMs, t]` window across admission, window counts,
 * and `FlashSafetyLimiter.prune`. Scales `effWindowMs` by `Math.max(1, playbackSpeed)` so
 * accelerated playback never exceeds `3` flashes per `1000 ms` of wall clock.
 */
export function clampFlashEvents(
  candidateTimestampsMs: readonly number[],
  tMs: number,
  reducedMotion: boolean,
  options?: ClampFlashOptions,
): ClampFlashResult {
  if (reducedMotion) {
    const suppressedSet = new Set<number>();
    for (const ts of candidateTimestampsMs) {
      if (ts <= tMs) suppressedSet.add(ts);
    }
    return {
      allowedFlashesInWindow: 0,
      flashIntensity: 0,
      suppressedCount: candidateTimestampsMs.length,
      latestFlashMs: null,
      acceptedTimestampsMs: [],
      admittedSet: new Set<number>(),
      suppressedSet,
    };
  }
  const rawSpeed = options?.playbackSpeed ?? 1;
  const effSpeed = Number.isFinite(rawSpeed) && rawSpeed > 1 ? rawSpeed : 1;
  const effWindowMs = FLASH_WINDOW_MS * effSpeed;
  const sorted = [...candidateTimestampsMs].sort((a, b) => a - b);
  const winStart = tMs - effWindowMs;
  const accepted: number[] = [];
  const admittedSet = new Set<number>();
  const suppressedSet = new Set<number>();
  let suppressed = 0;

  // Deterministic earliest-first admission within rolling half-open `(ts - effWindowMs, ts]` window.
  for (let i = 0; i < sorted.length; i += 1) {
    const ts = sorted[i] ?? 0;
    if (ts > tMs) {
      break;
    }
    const recent = accepted.filter((prev) => ts - prev < effWindowMs);
    if (recent.length < MAX_FLASHES_PER_SECOND) {
      accepted.push(ts);
      admittedSet.add(ts);
    } else {
      suppressedSet.add(ts);
      if (ts > winStart) {
        suppressed += 1;
      }
    }
  }

  const inWindow = accepted.filter((ts) => ts > winStart && ts <= tMs);
  let peak = 0;
  let latestFlashMs: number | null = null;
  for (const ts of inWindow) {
    const age = tMs - ts;
    if (age >= 0 && age < FLASH_ENVELOPE_MS) {
      const env = Math.max(0, 1 - age / FLASH_ENVELOPE_MS);
      peak = Math.max(peak, env * env);
      latestFlashMs = ts;
    }
  }

  return {
    allowedFlashesInWindow: Math.min(MAX_FLASHES_PER_SECOND, inWindow.length),
    flashIntensity: peak,
    suppressedCount: suppressed,
    latestFlashMs,
    acceptedTimestampsMs: accepted,
    admittedSet,
    suppressedSet,
  };
}

/** Stateful wall-clock (`performance.now()`) flash safety backstop (`<= 3` in `1000 ms`). */
export class FlashSafetyLimiter {
  private readonly acceptedMs: number[] = [];
  private suppressedTotal = 0;

  reset(): void {
    this.acceptedMs.length = 0;
    this.suppressedTotal = 0;
  }

  /** Requests permission for a bright screen/rim flash at wall-clock `nowMs`. Returns allowed gain `[0..1]`. */
  requestFlash(nowMs: number, intensity: number, reducedMotion: boolean): number {
    if (reducedMotion || intensity <= 0) {
      return 0;
    }
    this.prune(nowMs);
    if (this.acceptedMs.length >= MAX_FLASHES_PER_SECOND) {
      this.suppressedTotal += 1;
      return 0;
    }
    this.acceptedMs.push(nowMs);
    return Math.min(1, Math.max(0, intensity));
  }

  /** Boolean helper returning `true` iff a flash at wall-clock `nowMs` is admitted under `<= 3 / 1000 ms`. */
  tryAdmit(nowMs: number, reducedMotion = false): boolean {
    return this.requestFlash(nowMs, 1, reducedMotion) > 0;
  }

  flashesInWindow(nowMs: number): number {
    this.prune(nowMs);
    return this.acceptedMs.length;
  }

  get suppressedCount(): number {
    return this.suppressedTotal;
  }

  private prune(nowMs: number): void {
    while (this.acceptedMs.length > 0) {
      const head = this.acceptedMs[0];
      if (head === undefined || nowMs - head >= FLASH_WINDOW_MS) {
        this.acceptedMs.shift();
      } else {
        break;
      }
    }
  }
}

export interface WallBeatGateInput {
  readonly reducedMotion: boolean;
  readonly tMs: number;
  readonly nowWallMs: number;
  readonly simFlashAdmitted: boolean;
  readonly activeBeatKeys: readonly string[];
}

export interface WallBeatGateOutput {
  readonly flashAdmitted: boolean;
  readonly wallSuppressed: number;
  readonly wallFlashesInWindow: number;
}

/**
 * Per-beat wall-clock flash gate backing `FightScene` (`RC15-7B-P0-01`, `RC16-7B-P0-01`).
 *
 * Pins each active beat's wall-clock admission for its ENTIRE lifetime (preventing `t + 241 ms`
 * mid-animation pop-in) while sharing the single global wall-clock flash ledger across Fight
 * and Non-Combat FX routes so trailing-1000 ms display flashes remain protected across mount,
 * playback swaps, route transitions, and `reducedMotion` toggles.
 */
export class WallBeatFlashGate {
  private readonly activeDecisions = new Map<string, boolean>();
  private suppressedTotal = 0;
  private lastTMs: number | null = null;
  private playbackGen = 0;

  /** Clears active beat pins on mount/playback swap without erasing trailing wall-clock history. */
  beginNewPlayback(): void {
    this.playbackGen += 1;
    this.activeDecisions.clear();
    this.lastTMs = null;
  }

  getPlaybackGen(): number {
    return this.playbackGen;
  }

  evaluate(input: WallBeatGateInput): WallBeatGateOutput {
    if (input.reducedMotion) {
      this.activeDecisions.clear();
      this.lastTMs = input.tMs;
      return { flashAdmitted: false, wallSuppressed: 0, wallFlashesInWindow: 0 };
    }
    if (this.lastTMs !== null && input.tMs < this.lastTMs) {
      this.activeDecisions.clear();
    }
    this.lastTMs = input.tMs;

    const currentKeys = new Set(input.activeBeatKeys.map((k) => `${this.playbackGen}|${k}`));
    for (const key of [...this.activeDecisions.keys()]) {
      if (!currentKeys.has(key)) {
        this.activeDecisions.delete(key);
      }
    }

    let wallAllowed = true;
    for (const scopedKey of currentKeys) {
      const existing = this.activeDecisions.get(scopedKey);
      if (existing !== undefined) {
        if (!existing) wallAllowed = false;
        continue;
      }
      if (!input.simFlashAdmitted) {
        this.activeDecisions.set(scopedKey, false);
        wallAllowed = false;
      } else {
        const admitted = tryAdmitGlobalFlash(input.nowWallMs, 0);
        this.activeDecisions.set(scopedKey, admitted);
        if (!admitted) {
          this.suppressedTotal += 1;
          wallAllowed = false;
        }
      }
    }

    return {
      flashAdmitted: input.simFlashAdmitted && wallAllowed,
      wallSuppressed: this.suppressedTotal,
      wallFlashesInWindow: getGlobalFlashesInWindow(input.nowWallMs),
    };
  }
}
