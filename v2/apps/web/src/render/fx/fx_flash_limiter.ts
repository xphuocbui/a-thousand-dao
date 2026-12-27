/**
 * Global wall-clock photosensitive flash-rate ledger shared across ALL Fight (`FightScene` /
 * `WallBeatFlashGate`) and Non-Combat (`NonCombatFxController`) routes (`RC16-7B-P0-01`,
 * `RC16-7B-P1-01`).
 *
 * Enforces the hard screen-wide `<= 3 flash/s` cap (and oracle `divine_ripple <= 2/s`, `>= 500 ms`
 * gap) regardless of `reducedMotion` (`Calm` mode) or route/controller teardown.
 * Pure zero-React, zero-Three.js module.
 */

export const GLOBAL_MAX_FLASHES_PER_SECOND = 3;
export const GLOBAL_FLASH_WINDOW_MS = 1000;
export const NON_COMBAT_MIN_FLASH_GAP_MS = 340;
/** v1 `non_combat_vfx_fx.gd`: stricter photosensitive rate cap for `divine_ripple`. */
export const DIVINE_RIPPLE_MAX_PER_SEC = 2;
export const DIVINE_RIPPLE_MIN_GAP_MS = 500;

const globalFlashTimestampsMs: number[] = [];
const divineRippleTimestampsMs: number[] = [];
let globalSuppressedTotal = 0;

/**
 * Retains only timestamps within the rolling half-open `(nowMs - GLOBAL_FLASH_WINDOW_MS, nowMs]`
 * window (matching v1 `non_combat_vfx_fx.gd:1066`: `now_ms >= ts && now_ms - ts < WINDOW_MS`).
 */
function pruneGlobalWindow(list: number[], nowMs: number): void {
  let write = 0;
  for (let i = 0; i < list.length; i += 1) {
    const ts = list[i] ?? 0;
    if (nowMs >= ts && nowMs - ts < GLOBAL_FLASH_WINDOW_MS) {
      list[write] = ts;
      write += 1;
    }
  }
  list.length = write;
}

/** Prunes both rolling windows at `nowMs`. */
export function pruneGlobalFlashLimiter(nowMs: number): void {
  pruneGlobalWindow(globalFlashTimestampsMs, nowMs);
  pruneGlobalWindow(divineRippleTimestampsMs, nowMs);
}

/**
 * Attempts to admit a single screen-wide flash at wall-clock `nowMs`.
 *
 * Enforces `<= 3` admitted flashes in the rolling `1000 ms` window plus an optional
 * `minGapMs` between consecutive flashes (`340 ms` for non-combat `flashClass` cues, `0`
 * for Fight multi-hit bursts and non-flashClass additive cues). Never bypasses in Calm mode.
 */
export function tryAdmitGlobalFlash(nowMs: number, minGapMs = 0): boolean {
  pruneGlobalWindow(globalFlashTimestampsMs, nowMs);
  const lastTs = globalFlashTimestampsMs[globalFlashTimestampsMs.length - 1];
  if (
    globalFlashTimestampsMs.length >= GLOBAL_MAX_FLASHES_PER_SECOND ||
    (minGapMs > 0 && lastTs !== undefined && nowMs - lastTs < minGapMs)
  ) {
    globalSuppressedTotal += 1;
    return false;
  }
  globalFlashTimestampsMs.push(nowMs);
  return true;
}

/**
 * Attempts to admit a `divine_ripple` cue atomically against BOTH the stricter
 * `<= 2/s, >= 500 ms` divine-ripple cap AND the global `<= 3/s, >= 340 ms` flash ledger.
 */
export function tryAdmitGlobalDivineRipple(nowMs: number): boolean {
  pruneGlobalWindow(divineRippleTimestampsMs, nowMs);
  pruneGlobalWindow(globalFlashTimestampsMs, nowMs);
  const lastRippleTs = divineRippleTimestampsMs[divineRippleTimestampsMs.length - 1];
  if (
    divineRippleTimestampsMs.length >= DIVINE_RIPPLE_MAX_PER_SEC ||
    (lastRippleTs !== undefined && nowMs - lastRippleTs < DIVINE_RIPPLE_MIN_GAP_MS)
  ) {
    globalSuppressedTotal += 1;
    return false;
  }
  const lastFlashTs = globalFlashTimestampsMs[globalFlashTimestampsMs.length - 1];
  if (
    globalFlashTimestampsMs.length >= GLOBAL_MAX_FLASHES_PER_SECOND ||
    (lastFlashTs !== undefined && nowMs - lastFlashTs < NON_COMBAT_MIN_FLASH_GAP_MS)
  ) {
    globalSuppressedTotal += 1;
    return false;
  }
  divineRippleTimestampsMs.push(nowMs);
  globalFlashTimestampsMs.push(nowMs);
  return true;
}

/** Returns the count of admitted flashes currently inside `(nowMs - 1000, nowMs]`. */
export function getGlobalFlashesInWindow(nowMs: number): number {
  pruneGlobalWindow(globalFlashTimestampsMs, nowMs);
  return globalFlashTimestampsMs.length;
}

/** Returns the total number of globally suppressed flash requests since last reset. */
export function getGlobalSuppressedFlashCount(): number {
  return globalSuppressedTotal;
}

/**
 * Resets the global flash & divine-ripple rolling limiters cleanly for deterministic unit tests
 * (mirrors v1 oracle `NonCombatVfxFx.reset_divine_ripple_limiter()`).
 */
export function resetGlobalFlashLimiterForTest(): void {
  globalFlashTimestampsMs.length = 0;
  divineRippleTimestampsMs.length = 0;
  globalSuppressedTotal = 0;
}
