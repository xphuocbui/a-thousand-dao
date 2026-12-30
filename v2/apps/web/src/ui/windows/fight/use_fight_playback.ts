/**
 * Playback timer, effective speed synchronization (`IC-M4-04`), Escape & scoped
 * hotkey handlers extracted from `FightScreen.tsx` (mandatory pre-edit LOC split).
 */

import { useEffect, useRef, type Dispatch, type MutableRefObject, type SetStateAction } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { crossesTribulationPhase2, dispatchCombatRowAudio, playOnImpact } from "../../../audio/combat_cues.js";
import { isTribulationFight } from "../../../audio/combat_row_state.js";
import type { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import type { FightScene } from "../../../render/fight/fight_scene.js";
import { computeRowFlashOnsets } from "../../../render/fight/vfx_flash_admission.js";
import { loadVfxRecipes, type VfxRecipesBundle } from "../../../render/fight/vfx_recipes_loader.js";
import {
  shouldSuppressHotkey,
  type FocusElementLike,
  type KeyboardEventLike,
} from "../../input/input_guards.js";
import { syncFullScreenBackVisible } from "../../components/window_runtime.js";
import { hasBlockingFightOverlay } from "./fight_screen_helpers.js";
import { unwindFormationEsc } from "./formation_esc.js";
import { isTribulationPlayback } from "./fight_playback_helpers.js";
import type { PlaybackSpeed } from "./PlaybackBar.js";

/** Computes auto-pace speed multiplier for the current fight timestamp. */
export function computeAutoPaceMult(
  pb: FightPlaybackView | null,
  curMs: number,
  autoPace: boolean,
): number {
  if (!autoPace || pb === null) return 1.0;
  const hasPeak = pb.log_rows.some(
    (r) =>
      Math.abs(r.t_ms - curMs) <= 350 &&
      (r.kind === "cull" || r.kind === "down" || (r.kind === "hit" && (r.values[6] ?? 0) >= 0.5)),
  );
  if (hasPeak) return 0.55;
  const hasAction = pb.log_rows.some(
    (r) =>
      Math.abs(r.t_ms - curMs) <= 450 &&
      (r.kind === "art" || r.kind === "hit" || r.kind === "soul"),
  );
  return hasAction ? 0.9 : 1.45;
}

/**
 * Computes effective wall-clock playback speed (`IC-M4-04`, companion to `7B: RC607-P0-01`).
 *
 * When playing, returns `speed * currentPaceMult`; when paused/stopped, returns `1`.
 */
export function computeEffectivePlaybackSpeed(
  playing: boolean,
  speed: number,
  currentPaceMult: number,
): number {
  if (!playing) return 1;
  const prod = speed * currentPaceMult;
  return Number.isFinite(prod) && prod > 0 ? prod : 1;
}

export interface FightAudioWindow {
  readonly mixer: CombatSfxMixer;
  readonly playback: FightPlaybackView;
  /** `null` until loaded: cues then play on their rows. */
  readonly recipes: VfxRecipesBundle | null;
  /** Fight time this tick covers: rows in `(fromMs, toMs]`, plus rows at `0` on the opening tick. */
  readonly fromMs: number;
  readonly toMs: number;
  readonly lastRowIndex: number;
  readonly onGameSfx: (cue: string, opts?: { pitchMult?: number; volumeOffsetDb?: number }) => void;
}

/** Adds the host's `is_tribulation`/`boss_id` look fields, which the VFX check does not read. */
const isTribulationAudio = (pb: FightPlaybackView): boolean => isTribulationPlayback(pb) || isTribulationFight(pb);

/**
 * Plays one playback tick of combat audio and returns the last row index handled.
 *
 * Impact cues wait for the same `impactDelayMs` the VFX uses, counted in fight time, so they fire only as
 * this window advances: a pause holds them and 0.5x-4x or auto-pace moves them with the picture.
 */
export function playFightAudioWindow(win: FightAudioWindow): number {
  const { mixer, playback, recipes, fromMs, toMs, onGameSfx } = win;
  const isTrib = isTribulationAudio(playback);
  const opening = fromMs === 0 && win.lastRowIndex < 0;
  let lastRowIndex = win.lastRowIndex;
  for (const row of playback.log_rows) {
    if (row.t_ms > toMs || (opening ? row.t_ms < 0 : row.t_ms <= fromMs) || row.index <= lastRowIndex) continue;
    lastRowIndex = row.index;
    mixer.advanceDelayedCues(row.t_ms);
    // The clock stops at `duration_ms`, so a last blow is heard there at the latest.
    const delayMs = Math.min(computeRowFlashOnsets(recipes, row, isTrib).impactDelayMs, playback.duration_ms - row.t_ms);
    dispatchCombatRowAudio(mixer, row, playback, onGameSfx, delayMs);
    if (isTrib && crossesTribulationPhase2(mixer, playback)) {
      // The boss wakes on the blow that lands, after its hit cue. An `art` row's impact is on the other side.
      const landsLater = row.kind === "hit" || row.kind === "soul";
      playOnImpact(mixer, row, landsLater ? delayMs : 0, () => mixer.playTribulationTransition("trib_phase2_manifest"));
    }
  }
  mixer.advanceDelayedCues(toMs);
  return lastRowIndex;
}

/** Live ref-backed state snapshot evaluated synchronously on `ttd:fight-esc` (`W22-WEB-P1-04`). */
export interface FightEscSnapshot {
  readonly logOpen: boolean;
  readonly tab: "fight" | "formation";
  readonly autopsyOpen: boolean;
  readonly tMs: number;
  readonly durationMs: number | null;
}

/** Resolves `ttd:fight-esc` synchronously from live refs with zero React effect commit lag (`W22-WEB-P1-04`). */
export function resolveFightEscAction(
  snap: FightEscSnapshot,
): "close_log" | "return_to_fight_tab" | "exit_to_map" | "close_autopsy" | "pass" {
  if (snap.logOpen) return "close_log";
  if (snap.tab === "formation") return "return_to_fight_tab";
  const endedLive = snap.durationMs !== null && snap.tMs >= Math.max(0, snap.durationMs - 15);
  if (endedLive) return "exit_to_map";
  if (snap.autopsyOpen) return "close_autopsy";
  return "pass";
}

/** Custom DOM event dispatched when `M` toggles Fight Log Summary/Full mode while the log drawer is open. */
export const FIGHT_LOG_MODE_TOGGLE_EVENT = "ttd:fight-log-mode-toggle";

const BACK_MAP_BUTTON_TEST_IDS = new Set(["btn-fight-back-map", "btn-verdict-back-map"]);

/** Returns true when the Debug Console drawer is currently mounted in the DOM. */
export function isFightDebugConsoleOpen(): boolean {
  if (typeof document === "undefined") return false;
  return document.querySelector('[data-testid="debug-console-drawer"]') !== null;
}

function isOtherInteractiveButton(
  el: FocusElementLike | null | undefined,
  allowBackButtons: boolean,
): boolean {
  if (el === null || el === undefined) return false;
  const tag = (el.tagName ?? "").toUpperCase();
  const role = (el.getAttribute?.("role") ?? "").trim().toLowerCase();
  if (tag !== "BUTTON" && tag !== "A" && role !== "button") return false;
  if (allowBackButtons) {
    const tid = el.getAttribute?.("data-testid") ?? "";
    if (BACK_MAP_BUTTON_TEST_IDS.has(tid)) return false;
  }
  return true;
}

/** Pure input state evaluated by `resolveFightHotkeyAction`. */
export interface FightHotkeyContext {
  readonly tab: "fight" | "formation";
  readonly isEnded: boolean;
  readonly showVerdict: boolean;
  readonly logOpen: boolean;
  readonly autopsyOpen: boolean;
  readonly prepOpen?: boolean | undefined;
  readonly hasConfirmPrep?: boolean | undefined;
  readonly debugConsoleOpen?: boolean | undefined;
  readonly blockingOverlay?: boolean | undefined;
  readonly activeElement?: FocusElementLike | null | undefined;
}

export type FightHotkeyAction =
  | "none"
  | "toggle_play"
  | "restart"
  | "speed_0_5"
  | "speed_1"
  | "speed_2"
  | "speed_4"
  | "toggle_log"
  | "skip_to_end"
  | "step_prev"
  | "step_next"
  | "toggle_auto_pace"
  | "toggle_mute"
  | "toggle_log_mode"
  | "confirm_prep"
  | "reveal_verdict"
  | "close_autopsy"
  | "back_to_map";

/** Resolves all scoped Fight Arena keyboard shortcuts cleanly with IME, input, select, Debug Console, and Prep guards. */
export function resolveFightHotkeyAction(
  ev: KeyboardEventLike & { readonly repeat?: boolean },
  ctx: FightHotkeyContext,
): FightHotkeyAction {
  if (
    ev.isComposing === true ||
    ev.keyCode === 229 ||
    ev.which === 229 ||
    ev.ctrlKey === true ||
    ev.metaKey === true ||
    ev.altKey === true
  ) {
    return "none";
  }
  const blocking = ctx.blockingOverlay ?? hasBlockingFightOverlay();
  const debugOpen = ctx.debugConsoleOpen ?? isFightDebugConsoleOpen();
  if (blocking || debugOpen || ctx.tab !== "fight") return "none";

  const activeEl: FocusElementLike | null =
    ctx.activeElement !== undefined
      ? ctx.activeElement
      : typeof document !== "undefined"
        ? (document.activeElement as FocusElementLike | null)
        : null;
  const tag = (activeEl?.tagName ?? "").toUpperCase();
  const inputType = (activeEl?.type ?? activeEl?.getAttribute?.("type") ?? "").trim().toLowerCase();
  const isRangeSlider = tag === "INPUT" && inputType === "range";
  if (tag === "SELECT") return "none";
  if (!isRangeSlider && shouldSuppressHotkey(ev, activeEl)) return "none";

  const isRepeat = ev.repeat === true;
  const key = ev.key ?? "";
  if (ctx.prepOpen === true) {
    if (!isRepeat && key === "Enter" && ctx.hasConfirmPrep === true && !isOtherInteractiveButton(activeEl, false)) {
      return "confirm_prep";
    }
    return "none";
  }

  if (key === "," && !ctx.logOpen) return "step_prev";
  if (key === "." && !ctx.logOpen) return "step_next";
  if (isRepeat) return "none";

  if (key === " ") {
    return ctx.isEnded || ctx.logOpen || isOtherInteractiveButton(activeEl, false)
      ? "none"
      : "toggle_play";
  }
  if ((key === "r" || key === "R") && !ctx.logOpen) return "restart";
  if (key === "1" && !ctx.logOpen) return "speed_0_5";
  if (key === "2" && !ctx.logOpen) return "speed_1";
  if (key === "3" && !ctx.logOpen) return "speed_2";
  if (key === "4" && !ctx.logOpen) return "speed_4";
  if (key === "l" || key === "L") return "toggle_log";
  if ((key === "s" || key === "S") && !ctx.logOpen) return "skip_to_end";
  if ((key === "a" || key === "A") && !ctx.logOpen && !ctx.showVerdict && !ctx.autopsyOpen) return "toggle_auto_pace";
  if (key === "m" || key === "M") return ctx.logOpen ? "toggle_log_mode" : "toggle_mute";
  if (key === "Enter") {
    if (ctx.logOpen) return "none";
    if (ctx.isEnded && !ctx.showVerdict) {
      return isOtherInteractiveButton(activeEl, false) ? "none" : "reveal_verdict";
    }
    if (ctx.autopsyOpen && !ctx.isEnded) {
      return isOtherInteractiveButton(activeEl, false) ? "none" : "close_autopsy";
    }
    if (ctx.isEnded) {
      return isOtherInteractiveButton(activeEl, true) ? "none" : "back_to_map";
    }
  }
  return "none";
}

export interface UseFightPlaybackParams {
  readonly tab: "fight" | "formation";
  readonly playing: boolean;
  readonly isEnded: boolean;
  readonly showVerdict: boolean;
  readonly logOpen: boolean;
  readonly autopsyOpen: boolean;
  readonly prepOpen?: boolean;
  readonly isPlayerA: boolean;
  readonly speed: PlaybackSpeed;
  readonly autoPace: boolean;
  readonly playbackRef: MutableRefObject<FightPlaybackView | null>;
  readonly playingRef: MutableRefObject<boolean>;
  readonly speedRef: MutableRefObject<PlaybackSpeed>;
  readonly autoPaceRef: MutableRefObject<boolean>;
  readonly tMsRef: MutableRefObject<number>;
  readonly lastAudioRowRef: MutableRefObject<number>;
  readonly endSfxPlayedRef: MutableRefObject<boolean>;
  readonly sfxRef: MutableRefObject<CombatSfxMixer | null>;
  readonly fightSceneRef: MutableRefObject<FightScene | null>;
  readonly setTMs: Dispatch<SetStateAction<number>>;
  readonly setPlaying: Dispatch<SetStateAction<boolean>>;
  readonly setPaceMult: Dispatch<SetStateAction<number>>;
  readonly setLogOpen: Dispatch<SetStateAction<boolean>>;
  readonly setAutopsyOpen: Dispatch<SetStateAction<boolean>>;
  readonly setAutopsyDismissedAtEnd: Dispatch<SetStateAction<boolean>>;
  readonly setTab: Dispatch<SetStateAction<"fight" | "formation">>;
  readonly playSfxIfUnmuted: (cue: string, opts?: { pitchMult?: number; volumeOffsetDb?: number }) => void;
  readonly handleTogglePlay: () => void;
  readonly handleRestart: () => void;
  readonly handleSelectSpeed: (next: PlaybackSpeed) => void;
  readonly handleBackToMap: () => void;
  readonly handleSkipToEnd: () => void;
  readonly handleStepBeat: (delta: -1 | 1) => void;
  readonly handleToggleAutoPace: () => void;
  readonly handleToggleMute: () => void;
  readonly handleConfirmPrep?: () => void;
  /** Recipes the stage is drawing with (Debug Console fights extend them); the shared bundle is used without it. */
  readonly getVfxRecipes?: () => VfxRecipesBundle | null;
}

/** Runs the 33 ms Fight playback loop, wall-clock flash-speed sync, and scoped hotkeys. */
export function useFightPlayback(params: UseFightPlaybackParams): void {
  const {
    tab,
    playing,
    isEnded,
    showVerdict,
    logOpen,
    autopsyOpen,
    prepOpen = false,
    isPlayerA,
    speed,
    autoPace,
    playbackRef,
    playingRef,
    speedRef,
    autoPaceRef,
    tMsRef,
    lastAudioRowRef,
    endSfxPlayedRef,
    sfxRef,
    fightSceneRef,
    setTMs,
    setPlaying,
    setPaceMult,
    setLogOpen,
    setAutopsyOpen,
    setAutopsyDismissedAtEnd,
    setTab,
    playSfxIfUnmuted,
    handleTogglePlay,
    handleRestart,
    handleSelectSpeed,
    handleBackToMap,
    handleSkipToEnd,
    handleStepBeat,
    handleToggleAutoPace,
    handleToggleMute,
    handleConfirmPrep,
    getVfxRecipes,
  } = params;

  const logOpenRef = useRef(logOpen);
  logOpenRef.current = logOpen;
  const autopsyOpenRef = useRef(autopsyOpen);
  autopsyOpenRef.current = autopsyOpen;
  const tabRef = useRef(tab);
  tabRef.current = tab;
  const handleBackToMapRef = useRef(handleBackToMap);
  handleBackToMapRef.current = handleBackToMap;

  // Sync effective playback speed into `FightScene` & `CombatSfxMixer` whenever playing/speed/autoPace toggles (`IC-M4-04`, `RC16-8B-P1-03`).
  useEffect(() => {
    const curPace = computeAutoPaceMult(playbackRef.current, tMsRef.current, autoPace);
    setPaceMult(curPace);
    const eff = computeEffectivePlaybackSpeed(playing && tab === "fight", speed, curPace);
    fightSceneRef.current?.setPlaybackSpeed(eff);
    sfxRef.current?.setSpeed(eff);
  }, [autoPace, fightSceneRef, playbackRef, playing, setPaceMult, sfxRef, speed, tab, tMsRef]);

  const getVfxRecipesRef = useRef(getVfxRecipes);
  getVfxRecipesRef.current = getVfxRecipes;
  const vfxRecipesRef = useRef<VfxRecipesBundle | null>(null);
  useEffect(() => {
    void loadVfxRecipes().then((r) => { vfxRecipesRef.current = r; }, () => undefined);
  }, []);
  // `useFightSession` clears `sfxRef` before this cleanup runs, so leaving the fight needs its own handle.
  const lastMixerRef = useRef<CombatSfxMixer | null>(null);
  useEffect(() => () => lastMixerRef.current?.stopAllCues(), []);

  // 33 ms playback clock driving time progression, audio row cues, and wall-clock `setPlaybackSpeed`.
  useEffect(() => {
    let last = performance.now();
    let lastReportedPace = 1.0;
    const timer = window.setInterval(() => {
      const now = performance.now();
      const dtSec = Math.min(0.1, Math.max(0.005, (now - last) / 1000));
      last = now;
      const pb = playbackRef.current;
      if (hasBlockingFightOverlay()) return;
      if (sfxRef.current !== null) lastMixerRef.current = sfxRef.current;
      sfxRef.current?.step(dtSec);
      if (!playingRef.current || pb === null || tabRef.current !== "fight") return;
      const curMs = tMsRef.current;
      const paceMult = computeAutoPaceMult(pb, curMs, autoPaceRef.current);
      if (paceMult !== lastReportedPace) {
        lastReportedPace = paceMult;
        setPaceMult(paceMult);
      }
      const effectiveSpeed = computeEffectivePlaybackSpeed(true, speedRef.current, paceMult);
      fightSceneRef.current?.setPlaybackSpeed(effectiveSpeed);
      sfxRef.current?.setSpeed(effectiveSpeed);
      const nextMs = Math.min(pb.duration_ms, curMs + dtSec * 1000 * speedRef.current * paceMult);
      if (nextMs !== curMs) {
        const mixer = sfxRef.current;
        const isTrib = isTribulationAudio(pb);
        if (mixer !== null) {
          lastAudioRowRef.current = playFightAudioWindow({
            mixer, playback: pb, recipes: getVfxRecipesRef.current?.() ?? vfxRecipesRef.current, fromMs: curMs, toMs: nextMs,
            lastRowIndex: lastAudioRowRef.current, onGameSfx: playSfxIfUnmuted,
          });
        }
        tMsRef.current = nextMs;
        fightSceneRef.current?.setTimeMs(nextMs);
        setTMs(nextMs);
        if (nextMs >= pb.duration_ms) {
          playingRef.current = false;
          setPlaying(false);
          syncFullScreenBackVisible(true, "fight");
          fightSceneRef.current?.setPlaybackSpeed(1);
          sfxRef.current?.setSpeed(speedRef.current);
          if (!endSfxPlayedRef.current) {
            endSfxPlayedRef.current = true;
            if (isTrib && mixer !== null) {
              const survived = pb.win_code === "A" ? isPlayerA : pb.win_code === "B" ? !isPlayerA : true;
              mixer.playTribulationTransition(survived ? "trib_survived_ascend" : "trib_death_fall");
            } else {
              const winCue =
                pb.win_code === "A"
                  ? isPlayerA ? "combat_win" : "combat_loss"
                  : pb.win_code === "B"
                    ? isPlayerA ? "combat_loss" : "combat_win"
                    : "turn_settle";
              playSfxIfUnmuted(winCue);
            }
          }
        }
      }
    }, 33);
    return () => window.clearInterval(timer);
  }, [
    autoPaceRef,
    endSfxPlayedRef,
    fightSceneRef,
    isPlayerA,
    lastAudioRowRef,
    playSfxIfUnmuted,
    playbackRef,
    playingRef,
    setPaceMult,
    setPlaying,
    setTMs,
    sfxRef,
    speedRef,
    tMsRef,
    tab,
  ]);

  useEffect(() => {
    const liveCombat = tab === "fight" && !isEnded && playing;
    syncFullScreenBackVisible(!liveCombat, "fight");
  }, [isEnded, playing, tab]);
  useEffect(() => () => syncFullScreenBackVisible(true, "fight"), []);

  useEffect(() => {
    const onFightEsc = (ev: Event): void => {
      if (tabRef.current === "formation") {
        // The board unwinds its own layers first; a log left open under it stays as it was.
        ev.preventDefault();
        unwindFormationEsc({ hasFight: (playbackRef.current?.duration_ms ?? 0) > 0, toFight: () => setTab("fight"), toMap: () => handleBackToMapRef.current() });
        return;
      }
      const action = resolveFightEscAction({
        logOpen: logOpenRef.current,
        tab: tabRef.current,
        autopsyOpen: autopsyOpenRef.current,
        tMs: tMsRef.current,
        durationMs: playbackRef.current?.duration_ms ?? null,
      });
      if (action === "close_log") {
        ev.preventDefault();
        setLogOpen(false);
      } else if (action === "return_to_fight_tab") {
        ev.preventDefault();
        setTab("fight");
      } else if (action === "exit_to_map") {
        // Unified single-Esc post-fight exit whether reached naturally or via Skip to result (`W21-06-05`, `W22-WEB-P1-04`).
        ev.preventDefault();
        setAutopsyOpen(false);
        setAutopsyDismissedAtEnd(true);
        handleBackToMapRef.current();
      } else if (action === "close_autopsy") {
        ev.preventDefault();
        setAutopsyOpen(false);
        setAutopsyDismissedAtEnd(true);
      }
    };
    window.addEventListener("ttd:fight-esc", onFightEsc);
    return () => window.removeEventListener("ttd:fight-esc", onFightEsc);
  }, [playbackRef, setAutopsyDismissedAtEnd, setAutopsyOpen, setLogOpen, setTab, tMsRef]);

  // Scoped playback keyboard shortcuts (`Space`, `R`, `1-4`, `L`, `S`, `,`/`.`, `A`, `M`, `Enter`).
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      const action = resolveFightHotkeyAction(ev, {
        tab,
        isEnded,
        showVerdict,
        logOpen,
        autopsyOpen,
        prepOpen,
        hasConfirmPrep: handleConfirmPrep !== undefined,
        ...(prepOpen ? { blockingOverlay: hasBlockingFightOverlay("fight-prep-overlay") } : {}),
      });
      if (action === "none") {
        if (ev.key === " " && isEnded && !prepOpen && !logOpen && tab === "fight" && !hasBlockingFightOverlay() && !isFightDebugConsoleOpen()) {
          const activeEl = document.activeElement as FocusElementLike | null;
          if ((activeEl?.tagName ?? "").toUpperCase() !== "SELECT" && !shouldSuppressHotkey(ev, activeEl) && !isOtherInteractiveButton(activeEl, false)) {
            ev.preventDefault();
          }
        }
        return;
      }
      switch (action) {
        case "toggle_play": ev.preventDefault(); handleTogglePlay(); break;
        case "restart": ev.preventDefault(); handleRestart(); break;
        case "speed_0_5": handleSelectSpeed(0.5); break;
        case "speed_1": handleSelectSpeed(1); break;
        case "speed_2": handleSelectSpeed(2); break;
        case "speed_4": handleSelectSpeed(4); break;
        case "toggle_log": ev.preventDefault(); setLogOpen((v) => !v); break;
        case "skip_to_end": ev.preventDefault(); handleSkipToEnd(); break;
        case "step_prev": ev.preventDefault(); handleStepBeat(-1); break;
        case "step_next": ev.preventDefault(); handleStepBeat(1); break;
        case "toggle_auto_pace": ev.preventDefault(); handleToggleAutoPace(); break;
        case "toggle_mute": ev.preventDefault(); handleToggleMute(); break;
        case "toggle_log_mode":
          ev.preventDefault();
          window.dispatchEvent(new CustomEvent(FIGHT_LOG_MODE_TOGGLE_EVENT));
          break;
        case "confirm_prep": ev.preventDefault(); handleConfirmPrep?.(); break;
        case "reveal_verdict": ev.preventDefault(); setAutopsyDismissedAtEnd(false); break;
        case "close_autopsy":
          ev.preventDefault();
          setAutopsyOpen(false);
          setAutopsyDismissedAtEnd(true);
          break;
        case "back_to_map":
          ev.preventDefault();
          setAutopsyOpen(false);
          setAutopsyDismissedAtEnd(true);
          handleBackToMap();
          break;
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [
    autopsyOpen,
    handleBackToMap,
    handleConfirmPrep,
    handleRestart,
    handleSelectSpeed,
    handleSkipToEnd,
    handleStepBeat,
    handleToggleAutoPace,
    handleToggleMute,
    handleTogglePlay,
    isEnded,
    logOpen,
    prepOpen,
    setAutopsyDismissedAtEnd,
    setAutopsyOpen,
    setLogOpen,
    showVerdict,
    tab,
  ]);
}
