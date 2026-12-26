/**
 * Click-free Web Audio gain automation helpers.
 *
 * `AudioParam.value` only updates once the audio thread has rendered a block, so right after a node is
 * created (or while the context is suspended) it still reads the default `1`. Code that fades a node it
 * has just scheduled must therefore track the level itself: `gainRampAt`.
 */

import type { AudioParamLike } from "./audio_engine.js";

/** A tracked linear or exponential (`setTargetAtTime`) gain ramp in `AudioContext.currentTime` seconds. */
export interface GainRamp {
  readonly from: number;
  readonly to: number;
  readonly startSec: number;
  readonly endSec: number;
  readonly mode?: "linear" | "target";
}

/** A constant level expressed as a finished ramp. */
export function constantGain(level: number): GainRamp {
  return { from: level, to: level, startSec: 0, endSec: 0, mode: "linear" };
}

/** Level of `ramp` at `nowSec` (matches exponential `setTargetAtTime` curve when `mode === "target"`; RC07-P2-16). */
export function gainRampAt(ramp: GainRamp, nowSec: number): number {
  if (nowSec <= ramp.startSec) return ramp.from;
  if (ramp.mode === "target") {
    const timeConstant = Math.max(0.001, (ramp.endSec - ramp.startSec) / 3.0);
    return ramp.to + (ramp.from - ramp.to) * Math.exp(-(nowSec - ramp.startSec) / timeConstant);
  }
  if (nowSec >= ramp.endSec) return ramp.to;
  return ramp.from + ((ramp.to - ramp.from) * (nowSec - ramp.startSec)) / (ramp.endSec - ramp.startSec);
}

/** Returns true when `ramp` still has an automation segment spanning `nowSec` (RC507-P1-01). */
export function hasActiveRamp(ramp: GainRamp, nowSec: number): boolean {
  return ramp.endSec > nowSec;
}

/**
 * Cancels prior automation and ramps to `targetGain`.
 * When `cancelAndHoldAtTime` is available and a prior ramp is active, trusts the held audio-thread
 * value. On steady-state linear fades (`!priorRampActive`), anchors `(now, anchor)` so Web Audio
 * never jumps from a historical event (W3C §1.9.2; RC507-P1-01).
 */
export function scheduleGainTarget(
  param: AudioParamLike,
  now: number,
  targetGain: number,
  durationSec: number,
  mode: "target" | "linear" = "linear",
  currentGain?: number,
  priorRampActive?: boolean,
): void {
  const safeTarget = Math.max(0, Number.isFinite(targetGain) ? targetGain : 0);
  const safeDur = Math.max(0, Number.isFinite(durationSec) ? durationSec : 0);
  const hold = param.cancelAndHoldAtTime;
  const hasCancelAndHold = typeof hold === "function";
  const anchor =
    currentGain !== undefined && Number.isFinite(currentGain)
      ? currentGain
      : Number.isFinite(param.value)
        ? param.value
        : 0;
  if (hasCancelAndHold) {
    hold.call(param, now);
    if (mode === "linear" && priorRampActive !== true) {
      param.setValueAtTime(anchor, now);
    }
  } else {
    param.cancelScheduledValues(now);
    param.setValueAtTime(anchor, now);
  }
  if (safeDur <= 0.0005) {
    param.setValueAtTime(safeTarget, now);
    return;
  }
  if (mode === "target") {
    const timeConstant = Math.max(0.001, safeDur / 3.0);
    param.setTargetAtTime(safeTarget, now, timeConstant);
  } else {
    param.linearRampToValueAtTime(safeTarget, now + safeDur);
  }
}
