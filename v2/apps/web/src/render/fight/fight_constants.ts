/**
 * Shared leaf constants for the Fight Duel Scroll renderer.
 *
 * Extracted from `fight_mesh_bank.ts` and `vfx_timeline.ts` to eliminate the
 * runtime circular value import between them (RC07-P3-08).
 */

/** World-space half-width of the Duel Scroll plane (`z = 0`). */
export const DUEL_HALF_X = 6.6;

/** World-space half-height of the Duel Scroll plane (`z = 0`). */
export const DUEL_HALF_Y = 3.7;

/** Number of pooled projectile bolt / sprite meshes allocated per fight scene. */
export const BOLT_POOL_SIZE = 7;

/** Ward HP share at or below which every ward renderer (mandala & living shell) shows cracks. */
export const WARD_CRACK_HP_RATIO = 0.35;

/** Ripple strength cap for a ward hit whose strobe was denied: a faint travelling ring, no pulse or hot-spot (`RC-100`). */
export const SUBDUED_WARD_RIPPLE_MAX = 0.30;

/** Shared crack strength: `0` above `WARD_CRACK_HP_RATIO`, then `0.45` rising to `1` as the ward empties. */
export function wardCrackStrength(hpRatio: number): number {
  if (!(hpRatio <= WARD_CRACK_HP_RATIO)) return 0;
  return 0.45 + 0.55 * (1 - Math.max(0, hpRatio) / WARD_CRACK_HP_RATIO);
}
