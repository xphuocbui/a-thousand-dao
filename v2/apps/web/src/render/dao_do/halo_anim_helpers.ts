/**
 * Pure v1 halo angular velocity, sinusoidal breathing, and radius helpers
 * extracted from `halo_mesh.ts` to keep `halo_mesh.ts` comfortably <= 540 LOC.
 *
 * Matches `dao_do_canvas.gd:4157-4200`:
 * - Start / Keystone: ±0.14 rad/s, base alpha 0.86, ±0.05 breath @ 1.45 rad/s
 * - Committed Mastery cluster: ±0.09 rad/s, base alpha 0.69, ±0.07 breath @ 1.35 rad/s
 * - Border Notable (`area.startsWith("border:")`): ±0.07 rad/s, base alpha 0.82, ±0.05 @ 1.65 rad/s
 * - Regular Notable: 0 rad/s, base alpha 0.82, ±0.05 breath @ 1.65 rad/s
 * - Reduced motion: strictly rot = 0, breath = 0.
 */

import { VISUAL_SPREAD } from "./types.js";

/** Exact v1 Start / Keystone angular speed (rad/s, 1 rev / 44.88 s). */
export const MAJOR_HALO_ROT_SPEED = 0.14;
/** Exact v1 Committed Mastery cluster angular speed (rad/s, 1 rev / 69.81 s). */
export const CLUSTER_HALO_ROT_SPEED = 0.09;
/** Exact v1 Dual-element Border Notable angular speed (rad/s, 1 rev / 89.76 s). */
export const BORDER_NOTABLE_ROT_SPEED = 0.07;

/** Exact v1 spread-world halo radii (`max(icon_d, dot_r * 2 * VISUAL_SPREAD) * mult * 0.5`). */
export const START_HALO_RADIUS_V1 = Math.max(1.79, 0.74 * 2 * VISUAL_SPREAD) * 3.0 * 0.5;
export const KEYSTONE_HALO_RADIUS_V1 = Math.max(1.62, 0.66 * 2 * VISUAL_SPREAD) * 3.0 * 0.5;
export const NOTABLE_HALO_RADIUS_V1 = Math.max(1.02, 0.44 * 2 * VISUAL_SPREAD) * 2.05 * 0.5;

/** Per-slot animation schedule evaluated in O(1) each frame. */
export interface HaloAnimParams {
  readonly baseAlpha: number;
  readonly rotSpeed: number;
  readonly breathFreq: number;
  readonly breathAmp: number;
  readonly breathPhase: number;
}

/** Exact v1 committed mastery cluster halo diameter in spread world units (`[5.46, 14.95]`). */
export function clusterHaloDiameterWorld(hullRadius: number): number {
  return Math.min(14.95, Math.max(5.46, hullRadius * 2.5));
}

/** Drawn sigil radius of a cluster: the ring, the painted halo and the picker hitbox all use this one value. */
export function clusterVisualRadiusWorld(hullRadius: number): number {
  return clusterHaloDiameterWorld(hullRadius) * 0.5;
}

/** Builds v1 animation parameters for a committed Mastery cluster halo. */
export function computeClusterAnimParams(clusterId: number, masteryDim: number): HaloAnimParams {
  const dir = clusterId % 2 === 0 ? 1 : -1;
  return {
    baseAlpha: 0.69 * masteryDim,
    rotSpeed: dir * CLUSTER_HALO_ROT_SPEED,
    breathFreq: 1.35,
    breathAmp: 0.07 * masteryDim,
    breathPhase: clusterId * 0.7,
  };
}

/** Builds v1 animation parameters for an allocated Start, Keystone, or Notable halo. */
export function computeNodeAnimParams(
  denseIdx: number,
  isMajor: boolean,
  area: string,
  masteryDim: number,
): HaloAnimParams {
  const dir = denseIdx % 2 === 0 ? 1 : -1;
  const rotSpeed = isMajor
    ? dir * MAJOR_HALO_ROT_SPEED
    : area.startsWith("border:")
      ? dir * BORDER_NOTABLE_ROT_SPEED
      : 0;
  return {
    baseAlpha: (isMajor ? 0.86 : 0.82) * masteryDim,
    rotSpeed,
    breathFreq: isMajor ? 1.45 : 1.65,
    breathAmp: 0.05 * masteryDim,
    breathPhase: denseIdx * 1.13,
  };
}

/** Builds v1 animation parameters for a 301-Way Start or Capstone halo. */
export function computeWayAnimParams(denseIdx: number, isStart: boolean): HaloAnimParams {
  const dir = denseIdx % 2 === 0 ? 1 : -1;
  return {
    baseAlpha: isStart ? 0.86 : 0.56,
    rotSpeed: dir * MAJOR_HALO_ROT_SPEED,
    breathFreq: 1.45,
    breathAmp: 0.05,
    breathPhase: denseIdx * 1.13,
  };
}

/** Evaluates slot rotation angle (radians); strictly `0` under `reducedMotion`. */
export function evalHaloRotation(
  anim: HaloAnimParams,
  timeSec: number,
  reducedMotion: boolean,
): number {
  if (reducedMotion || anim.rotSpeed === 0) return 0;
  return timeSec * anim.rotSpeed;
}

/** Evaluates slot alpha with sinusoidal breathing; holds static `baseAlpha` under `reducedMotion`. */
export function evalHaloAlpha(
  anim: HaloAnimParams,
  timeSec: number,
  reducedMotion: boolean,
): number {
  if (reducedMotion) return Math.min(0.96, Math.max(0.25, anim.baseAlpha));
  const breath = anim.breathAmp * Math.sin(timeSec * anim.breathFreq + anim.breathPhase);
  return Math.min(0.96, Math.max(0.25, anim.baseAlpha + breath));
}
