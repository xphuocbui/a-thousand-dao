/**
 * Escape unwind and map exit for the Formation tab of the Fight screen (`#62`).
 *
 * `useShellHotkeys` (the single Escape owner, T-112) already handles IME, focused inputs, sub-modals and shell
 * overlays, then dispatches the cancelable `ttd:fight-esc`. While the Formation tab shows, `useFightPlayback` (its one
 * listener) hands it here to unwind one layer at a time: open tooltip, then a set diagram filter, then the tab
 * itself. The tab returns to the fight, or leaves for the map when there is no fight behind the board.
 */

import { closeActiveFullScreen, syncFullScreenBackVisible } from "../../components/window_runtime.js";

type EscStep = () => boolean;

const escSteps: EscStep[] = [];

/** Registers an inner Escape step (`true` = consumed), newest first; returns its unregister callback. */
export function bindFormationEscStep(step: EscStep): () => void {
  escSteps.push(step);
  return () => {
    const at = escSteps.indexOf(step);
    if (at >= 0) escSteps.splice(at, 1);
  };
}

/** Runs one Escape on the Formation tab and reports which layer took it. */
export function unwindFormationEsc(exits: {
  readonly hasFight: boolean;
  readonly toFight: () => void;
  readonly toMap: () => void;
}): "step" | "fight" | "map" {
  for (let i = escSteps.length - 1; i >= 0; i -= 1) {
    if (escSteps[i]!()) return "step";
  }
  if (exits.hasFight) {
    exits.toFight();
    return "fight";
  }
  exits.toMap();
  return "map";
}

/** Leaves the Fight screen for the campaign map. */
export function exitFightToMap(): void {
  syncFullScreenBackVisible(true, "fight");
  closeActiveFullScreen();
}
