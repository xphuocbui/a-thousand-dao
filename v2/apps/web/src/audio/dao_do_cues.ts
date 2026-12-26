/**
 * Dao Do allocation & respec sound cues (v1 `audio_cue_router.gd::_resolve_daodo_cue`).
 * Called by `DaoDoScene`; exported for any window that needs the same cue.
 */

import { playGameSfx, type GameSfxId } from "./ui_cues.js";

/** Long enough that a second caller reporting the same command is silent, short enough for the next one. */
const DAO_CUE_COOLDOWN_MS = 600;

export type DaoMarkKind = "mark" | "notable" | "keystone";

/** One command opens a whole path; the rarest mark on it decides the sound. */
export function resolveDaoAllocateCue(kinds: Iterable<DaoMarkKind>): GameSfxId {
  let best: GameSfxId = "sfx_daodo_mark_allocate";
  for (const kind of kinds) {
    if (kind === "keystone") return "sfx_daodo_keystone_awaken";
    if (kind === "notable") best = "sfx_daodo_notable_unlock";
  }
  return best;
}

/** Plays the cue for a successful Dao Do allocation. Returns false when audio is not running. */
export function playDaoAllocateCue(kinds: Iterable<DaoMarkKind>): boolean {
  return playGameSfx(resolveDaoAllocateCue(kinds), { cooldownMs: DAO_CUE_COOLDOWN_MS });
}

/** Plays the cue for a successful Dao Do respec. Returns false when audio is not running. */
export function playDaoRespecCue(): boolean {
  return playGameSfx("sfx_respec_meridian_clear", { cooldownMs: DAO_CUE_COOLDOWN_MS });
}

/** Named Dao Do screen action cues ported from v1 `audio_cue_router.gd:1048-1068` (RC07-P2-19). */
export type DaoActionCue =
  | "choose_start"
  | "side_tree_apply"
  | "side_tree_unallocate"
  | "way_apply"
  | "way_unallocate";

const DAO_ACTION_SFX_MAP: Readonly<Record<DaoActionCue, GameSfxId>> = {
  choose_start: "sfx_daodo_keystone_awaken",
  side_tree_apply: "sfx_daodo_mark_allocate",
  side_tree_unallocate: "sfx_respec_meridian_clear",
  way_apply: "sfx_way_unlock_guqin",
  way_unallocate: "sfx_respec_meridian_clear",
};

/** Plays the cue for a Dao Do start selection, side-tree edit, or Way edit. */
export function playDaoActionCue(action: DaoActionCue): boolean {
  return playGameSfx(DAO_ACTION_SFX_MAP[action], { cooldownMs: DAO_CUE_COOLDOWN_MS });
}
