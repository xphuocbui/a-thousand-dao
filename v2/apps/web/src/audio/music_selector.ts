/**
 * Pure music pool priority, condition matching, interrupt check, and
 * `min_repeat_gap`-aware track selection helpers.
 */

import type {
  MusicConfig,
  MusicContext,
  MusicPoolDef,
  MusicTrackDef,
} from "./audio_types.js";
import { weightedPick } from "./stream_deck.js";

/** Filters tracks matching `poolId` (and case-normalized `sectKey` when `poolId === "sect_theme"`). */
export function tracksForMusicPool(
  musicCfg: MusicConfig,
  poolId: string,
  sectKey: string = "",
): readonly MusicTrackDef[] {
  const cleanSect = sectKey.trim().toLowerCase();
  return musicCfg.tracks.filter((track) => {
    if (!track.pools.includes(poolId)) {
      return false;
    }
    if (poolId === "sect_theme" && cleanSect.length > 0) {
      return track.sectKey.trim().toLowerCase() === cleanSect;
    }
    return true;
  });
}

/** Evaluates a pool's activation condition against the current `MusicContext`. */
export function musicConditionMatches(
  musicCfg: MusicConfig,
  condition: string,
  ctx: MusicContext,
  stingerActive: boolean,
): boolean {
  switch (condition) {
    case "always":
      return true;
    case "sect_has_tracks": {
      const sk = (ctx.sectKey ?? "").trim().toLowerCase();
      return sk.length > 0 && tracksForMusicPool(musicCfg, "sect_theme", sk).length > 0;
    }
    case "at_war":
      return ctx.atWar === true || ctx.inFight === true;
    case "special_event":
      return ctx.specialEvent === true || stingerActive;
    case "in_menu":
      return ctx.inMenu === true;
    case "in_tribulation":
      return ctx.inTribulation === true;
    case "in_calamity":
      return ctx.inCalamity === true;
    default:
      return false;
  }
}

/** Returns all enabled pools tied at the highest matching priority. */
export function highestPriorityMusicPools(
  musicCfg: MusicConfig,
  ctx: MusicContext,
  disabledPools: ReadonlySet<string>,
  stingerActive: boolean,
): MusicPoolDef[] {
  const sectKey = (ctx.sectKey ?? "").trim().toLowerCase();
  const sortedIds = Object.keys(musicCfg.pools).sort();
  let bestPrio = -Infinity;
  const tied: MusicPoolDef[] = [];
  for (const poolId of sortedIds) {
    if (disabledPools.has(poolId)) {
      continue;
    }
    const pdef = musicCfg.pools[poolId];
    if (pdef === undefined || !musicConditionMatches(musicCfg, pdef.condition, ctx, stingerActive)) {
      continue;
    }
    if (tracksForMusicPool(musicCfg, poolId, sectKey).length === 0) {
      continue;
    }
    if (pdef.priority > bestPrio) {
      bestPrio = pdef.priority;
      tied.length = 0;
      tied.push(pdef);
    } else if (pdef.priority === bestPrio) {
      tied.push(pdef);
    }
  }
  return tied;
}

/** Returns true when switching to `poolId` must interrupt the active track immediately. */
export function shouldPoolInterrupt(
  poolId: string,
  poolDef: MusicPoolDef | undefined,
  ctx: MusicContext,
): boolean {
  if (poolDef?.interrupts === true) {
    return true;
  }
  if (poolDef !== undefined) {
    for (const cond of poolDef.interruptConditions) {
      if (cond === "in_fight" && ctx.inFight === true) {
        return true;
      }
      if (cond === "in_tribulation" && ctx.inTribulation === true) {
        return true;
      }
      if (cond === "in_menu" && ctx.inMenu === true) {
        return true;
      }
    }
  }
  return poolId === "war" && ctx.inFight === true;
}

/**
 * Picks the next track from `poolId` obeying `min_repeat_gap`, previous-pool
 * exclusion on switch, preferred track hint, and per-track weight.
 */
export function pickTrackFromMusicPool(
  musicCfg: MusicConfig,
  poolId: string,
  sectKey: string,
  poolHistory: Map<string, string[]>,
  excludedAfterSwitchId: string,
  preferredNextTrackId: string,
  rng: () => number,
): MusicTrackDef | null {
  const cleanSect = sectKey.trim().toLowerCase();
  const tracks = tracksForMusicPool(musicCfg, poolId, cleanSect);
  if (tracks.length === 0) {
    return null;
  }
  const pdef = musicCfg.pools[poolId];
  const repeatGap = Math.max(0, pdef?.minRepeatGap ?? musicCfg.defaultMinRepeatGap);
  const histKey = poolId === "sect_theme" ? `${poolId}:${cleanSect}` : poolId;
  const history = poolHistory.get(histKey) ?? [];
  const effectiveGap = Math.min(repeatGap, Math.max(0, tracks.length - 1));
  const recentSet = new Set<string>();
  if (effectiveGap > 0 && history.length > 0) {
    const start = Math.max(0, history.length - effectiveGap);
    for (let i = start; i < history.length; i += 1) {
      const prev = history[i];
      if (prev !== undefined) {
        recentSet.add(prev);
      }
    }
  }

  let candidates = tracks.filter((t) => {
    if (excludedAfterSwitchId.length > 0 && t.id === excludedAfterSwitchId && tracks.length > 1) {
      return false;
    }
    return !recentSet.has(t.id);
  });
  if (candidates.length === 0) {
    candidates = tracks.filter((t) => !recentSet.has(t.id));
  }
  if (candidates.length === 0) {
    candidates = [...tracks];
  }

  const chosen =
    (preferredNextTrackId.length > 0
      ? tracks.find((t) => t.id === preferredNextTrackId)
      : undefined) ?? weightedPick(candidates, rng);

  const updated = [...history, chosen.id];
  const maxKeep = Math.max(1, repeatGap);
  while (updated.length > maxKeep) {
    updated.shift();
  }
  poolHistory.set(histKey, updated);
  return chosen;
}
