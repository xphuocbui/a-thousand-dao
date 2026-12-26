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
