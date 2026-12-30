/**
 * Runs player craft actions for the Refining and Talisman workbenches (`T-048`).
 *
 * Owns the busy flag, the notice line and the result card, all driven by the server's
 * `CraftOutcomeDto`. A refused command consumed nothing, so it is an error notice only and
 * never a "failed craft" card.
 */

import { useState } from "react";
import type { UiLang, WindowCommandResult } from "../../components/index.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import {
  buildRefiningOutcomePayload,
  describeCraftOutcome,
  isInterimStep,
  runCraftCommands,
  type CraftRunRequest,
  type PostCraftCommand,
  type RefiningOutcomePayload,
} from "./craft_outcome.js";

/** Result card state: every outcome of one action plus the request that can repeat it. */
export interface CraftResultState<Fx extends string, Sfx extends string> {
  readonly payloads: readonly [RefiningOutcomePayload, ...RefiningOutcomePayload[]];
  readonly request: CraftRunRequest<Fx, Sfx>;
}

export interface CraftRunner<Fx extends string, Sfx extends string> {
  readonly busy: boolean;
  readonly status: WindowCommandResult | null;
  readonly clearStatus: () => void;
  readonly result: CraftResultState<Fx, Sfx> | null;
  readonly closeResult: () => void;
  readonly run: (request: CraftRunRequest<Fx, Sfx>) => Promise<void>;
}

/** Shared craft action runner. `onSuccessFx` plays the screen's own non-combat effect. */
export function useCraftRunner<Fx extends string, Sfx extends string>(params: {
  readonly post: PostCraftCommand;
  readonly lang: UiLang;
  readonly failSfx: string;
  readonly onSuccessFx: (cue: Fx) => void;
}): CraftRunner<Fx, Sfx> {
  const { post, lang, failSfx, onSuccessFx } = params;
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [result, setResult] = useState<CraftResultState<Fx, Sfx> | null>(null);

  const run = async (request: CraftRunRequest<Fx, Sfx>): Promise<void> => {
    setBusy(true);
    setStatus(null);
    const { status: res, outcomes } = await runCraftCommands(post, request.commands);
    setBusy(false);
    const payloads = outcomes.map(({ outcome, message }) =>
      buildRefiningOutcomePayload({ outcome, message, lang, targetName: outcomes.length === 1 ? request.targetName : undefined }));
    const [first, ...rest] = payloads;
    setStatus(res.ok && first !== undefined
      ? { ...res, message: payloads.map((p) => describeCraftOutcome(p, lang)).join(" ") }
      : res);
    if (!res.ok) playUiCue("refusal");
    if (first === undefined) {
      if (!res.ok) return;
      if (request.sfxCue !== undefined) playGameSfx(request.sfxCue);
      else playUiCue("button_click");
      if (request.fxCue !== undefined) onSuccessFx(request.fxCue);
      return;
    }
    if (outcomes.some(({ outcome }) => outcome.succeeded)) {
      if (request.sfxCue !== undefined) playGameSfx(request.sfxCue);
      if (request.fxCue !== undefined) onSuccessFx(request.fxCue);
    } else {
      playGameSfx(failSfx);
    }
    if (!outcomes.every(({ outcome }) => isInterimStep(outcome))) setResult({ payloads: [first, ...rest], request });
  };

  return { busy, status, clearStatus: () => setStatus(null), result, closeResult: () => setResult(null), run };
}
