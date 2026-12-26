/**
 * Small pure helpers extracted from `FightScreen.tsx` & `game_data_loader.ts`
 * so `FightScreen.tsx` stays well under the 600 LOC cap.
 */

import type { FightPlaybackView, Locale } from "@ttd/bridge-types";
export { isTribulationPlayback } from "../../../render/fight/vfx_timeline.js";

let practiceSeedSeq = 0;

/** Reads the active UI locale from `[data-locale]` including `en_PSEUDO`. */
export function activeFightLocale(): Locale {
  if (typeof document === "undefined") return "en";
  const raw = document.querySelector("[data-locale]")?.getAttribute("data-locale") ?? "en";
  return raw === "vi" || raw === "zh_CN" || raw === "en_PSEUDO" ? raw : "en";
}

/** Generates a non-constant deterministic-free practice duel seed (never hardcoded `"20261223"`). */
export function nextPracticeSeed(): string {
  practiceSeedSeq += 1;
  const now = typeof Date !== "undefined" ? Date.now() & 0xffff_ffff : 0;
  const mixed = ((now ^ Math.imul(practiceSeedSeq, 2654435761)) >>> 0) || practiceSeedSeq;
  return String(mixed);
}

/** Determines whether Side A in `playback` belongs to the active player character. */
export function isSideAPlayer(
  playback: FightPlaybackView | null,
  playerPersonId: string | null,
  isReplayView: boolean,
): boolean {
  if (playback === null) return !isReplayView;
  if (playerPersonId !== null && playerPersonId.length > 0) {
    if (playback.side_a.person_id !== null && playback.side_a.person_id.length > 0) {
      return playback.side_a.person_id === playerPersonId;
    }
    if (playback.side_b.person_id !== null && playback.side_b.person_id === playerPersonId) {
      return false;
    }
  }
  const idLow = playback.fight_id.toLowerCase();
  if (idLow.startsWith("practice") || idLow.startsWith("preview")) {
    return true;
  }
  return !isReplayView;
}
