/**
 * Playback timer, effective speed synchronization (`IC-M4-04`), Escape & scoped
 * hotkey handlers extracted from `FightScreen.tsx` (mandatory pre-edit LOC split).
 */

import { useEffect, useRef, type Dispatch, type MutableRefObject, type SetStateAction } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { dispatchCombatRowAudio } from "../../../audio/combat_cues.js";
import type { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import type { FightScene } from "../../../render/fight/fight_scene.js";
import { shouldSuppressHotkey } from "../../input/input_guards.js";
import { syncFullScreenBackVisible } from "../../components/window_runtime.js";
import { hasBlockingFightOverlay } from "./fight_screen_helpers.js";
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

export interface UseFightPlaybackParams {
  readonly tab: "fight" | "formation";
  readonly playing: boolean;
  readonly isEnded: boolean;
  readonly logOpen: boolean;
  readonly autopsyOpen: boolean;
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
}

/** Runs the 33 ms Fight playback loop, wall-clock flash-speed sync, and scoped hotkeys. */
export function useFightPlayback(params: UseFightPlaybackParams): void {
  const {
    tab,
    playing,
    isEnded,
    logOpen,
    autopsyOpen,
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

  // 33 ms playback clock driving time progression, audio row cues, and wall-clock `setPlaybackSpeed`.
  useEffect(() => {
    let last = performance.now();
    let lastReportedPace = 1.0;
    let phase2SfxPlayed = false;
    let lastPbId: string | null = playbackRef.current?.fight_id ?? null;
    const timer = window.setInterval(() => {
      const now = performance.now();
      const dtSec = Math.min(0.1, Math.max(0.005, (now - last) / 1000));
      last = now;
      const pb = playbackRef.current;
      if (pb !== null && pb.fight_id !== lastPbId) {
        lastPbId = pb.fight_id;
        phase2SfxPlayed = false;
      }
      if (hasBlockingFightOverlay()) return;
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
        const isTrib = isTribulationPlayback(pb);
        const includeZero = curMs === 0 && lastAudioRowRef.current < 0;
        for (const row of pb.log_rows) {
          const inWindow = includeZero
            ? row.t_ms >= 0 && row.t_ms <= nextMs
            : row.t_ms > curMs && row.t_ms <= nextMs;
          if (inWindow && row.index > lastAudioRowRef.current) {
            lastAudioRowRef.current = row.index;
            if (mixer !== null) {
              if (
                isTrib &&
                !phase2SfxPlayed &&
                (row.kind === "phase" || row.kind === "phase2" || row.name.toLowerCase().includes("phase 2") || row.name.toLowerCase().includes("giai đoạn 2"))
              ) {
                phase2SfxPlayed = true;
                mixer.playTribulationTransition("trib_phase2_manifest");
              }
              dispatchCombatRowAudio(mixer, row, pb, playSfxIfUnmuted);
            }
          }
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

  // Scoped playback keyboard shortcuts (`Space`, `R`, `1/2/3/4`, `L`) — Space never restarts ended fights (FP-34).
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      const activeEl = document.activeElement;
      const isRangeSlider = activeEl instanceof HTMLInputElement && activeEl.type === "range";
      if (ev.isComposing || ev.ctrlKey || ev.metaKey || ev.altKey || hasBlockingFightOverlay()) return;
      if (tab !== "fight" || (!isRangeSlider && shouldSuppressHotkey(ev))) return;
      if (ev.key === " ") { ev.preventDefault(); if (!isEnded) handleTogglePlay(); }
      else if ((ev.key === "r" || ev.key === "R") && !logOpen) { ev.preventDefault(); handleRestart(); }
      else if (ev.key === "1") handleSelectSpeed(0.5);
      else if (ev.key === "2") handleSelectSpeed(1);
      else if (ev.key === "3") handleSelectSpeed(2);
      else if (ev.key === "4") handleSelectSpeed(4);
      else if (ev.key === "l" || ev.key === "L") { ev.preventDefault(); setLogOpen((v) => !v); }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [handleRestart, handleSelectSpeed, handleTogglePlay, isEnded, logOpen, setLogOpen, tab]);
}
