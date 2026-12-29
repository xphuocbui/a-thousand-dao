/**
 * Lightweight module bridge connecting the `~` Debug Console to `FightScreen`.
 *
 * Allows any console command (`fight`, `vfx`, `vfx_flipbook`, `ward`) to either open a fresh
 * `FightPlaybackView` on `FightScreen` OR hot-swap playback live when `FightScreen` is already mounted.
 *
 * Dependency runs one way: this store plugs into `fight_injection.ts`, and the fight
 * window never imports from `ui/debug/`.
 */

import type { FightPlaybackView } from "@ttd/bridge-types";
import type { VfxArtRecipe, VfxRecipesBundle } from "../../render/fight/vfx_recipes_loader.js";
import {
  emitFightInjection,
  registerFightInjectionProvider,
  type FightInjection,
} from "../windows/fight/fight_injection.js";

export interface CustomFlipbookVfxSpec {
  readonly key: string;
  readonly flipbookPath: string;
  readonly cols: number;
  readonly rows: number;
  readonly durationMs: number;
  readonly side: "A" | "B";
}

export interface DebugFightPayload {
  readonly playback: FightPlaybackView;
  readonly customVfxRecipe?: CustomFlipbookVfxSpec | null;
}

let pendingDebugFight: DebugFightPayload | null = null;
let lastDispatchedDebugFight: DebugFightPayload | null = null;

/** Queues a debug `FightPlaybackView` for the next `FightScreen` mount (`section === "debug"`). */
export function setPendingDebugFight(
  playback: FightPlaybackView,
  customVfxRecipe: CustomFlipbookVfxSpec | null = null,
): void {
  const payload: DebugFightPayload = { playback, customVfxRecipe };
  pendingDebugFight = payload;
  lastDispatchedDebugFight = payload;
}

/** Returns the currently queued debug fight without clearing it. */
export function peekPendingDebugFight(): DebugFightPayload | null {
  return pendingDebugFight;
}

/**
 * Consumes the queued debug fight.
 * Falls back to `lastDispatchedDebugFight` when `expectedFightId` matches (React StrictMode
 * double-effect safety so the second mount retains the exact showcase fight).
 */
export function consumeDebugFight(expectedFightId?: string): DebugFightPayload | null {
  if (pendingDebugFight !== null) {
    const out = pendingDebugFight;
    pendingDebugFight = null;
    return out;
  }
  if (
    lastDispatchedDebugFight !== null &&
    (expectedFightId === undefined ||
      expectedFightId.length === 0 ||
      lastDispatchedDebugFight.playback.fight_id === expectedFightId)
  ) {
    return lastDispatchedDebugFight;
  }
  return null;
}

/** Clears both pending and cached debug fights (for unit tests). */
export function clearDebugFightStore(): void {
  pendingDebugFight = null;
  lastDispatchedDebugFight = null;
}

/** Queues the debug fight AND notifies any already-mounted `FightScreen` to hot-swap live. */
export function dispatchDebugFight(
  playback: FightPlaybackView,
  customVfxRecipe: CustomFlipbookVfxSpec | null = null,
): void {
  const payload: DebugFightPayload = { playback, customVfxRecipe };
  pendingDebugFight = payload;
  lastDispatchedDebugFight = payload;
  emitFightInjection(toFightInjection(payload));
}

function toFightInjection(payload: DebugFightPayload): FightInjection {
  return {
    playback: payload.playback,
    extendVfxRecipes: (base) => withCustomFlipbookRecipe(base, payload.customVfxRecipe),
  };
}

registerFightInjectionProvider((expectedFightId) => {
  const payload = consumeDebugFight(expectedFightId);
  return payload === null ? null : toFightInjection(payload);
});

/** Merges a custom flipbook audition recipe into a cloned `VfxRecipesBundle` without mutating the cache. */
export function withCustomFlipbookRecipe(
  base: VfxRecipesBundle,
  spec: CustomFlipbookVfxSpec | null | undefined,
): VfxRecipesBundle {
  if (spec === null || spec === undefined) return base;
  const dur = Math.max(250, Math.round(spec.durationMs));
  const synthetic: VfxArtRecipe = {
    tier: 3,
    group: "debug-flipbook",
    element: "fire",
    archetype: "crimson_lotus_bloom",
    duration_ms: dur,
    accent_hue_shift: 0,
    scale: 1.2,
    ribbon: false,
    domain_mask: "",
    hit_stop_ms: 0,
    shake_px: 0,
    cast_role: "attack",
    beats: [
      {
        delay_ms: 0,
        duration_ms: dur,
        kind: "impact",
        stroke_style: "burst",
        scale: 1.2,
        rotation_deg: 0,
        intensity: 1,
      },
    ],
    signature: {
      impact_flipbook: spec.flipbookPath,
      impact_style: "bloom",
      flipbook_cols: Number.isFinite(spec.cols) && spec.cols >= 1 ? Math.round(spec.cols) : undefined,
      flipbook_rows: Number.isFinite(spec.rows) && spec.rows >= 1 ? Math.round(spec.rows) : undefined,
    },
  };
  return {
    ...base,
    arts: {
      ...base.arts,
      [spec.key]: synthetic,
    },
  };
}
