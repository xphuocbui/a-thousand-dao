/**
 * Full-screen Fight Arena & Formation Board mirroring v1 `26_combat.png` (`V06`).
 *
 * Mounts `FightScene` onto the single persistent `WebGLHost` singleton (`useWebGLHost()`),
 * drives live deterministic `RunPracticeFight` against Y200 `SimHost`, displays:
 * - Carved `50px` `FightDuelHeader` + `UnitInfoScrim` Vitals Header (`Health` / `Qi` / `Shield`)
 * - `1.08:1.0` Duel Scroll Arena (crisp `1536x864` place backdrop + `200x250` top-pinned portraits)
 * - Outlined floating damage numbers, crimson `DEFEATED` stamps, centered `AutopsyPanel`, `FightLogDrawer`
 * - Dual `BoardPanel` bottom bays (`MiniFormationBoard` + 3-row `FightTrayGrid` w/ `STATUS` & vertical stat plates)
 * - Carved `50px` `PlaybackBar` with brass diamond slider thumb, scrub ticks, and `Auto-Pace` default `true`
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { FightPlaybackView, FormationBoardView } from "@ttd/bridge-types";
import {
  resetCombatAudioState,
  syncCombatAudioStateToTime,
} from "../../../audio/combat_cues.js";
import { createLiveCombatSfxMixer, updateAudioShellContext } from "../../../audio/audio_runtime.js";
import type { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import { playGameSfx } from "../../../audio/ui_cues.js";
import { FightScene, attachFightControls } from "../../../render/fight/fight_scene.js";
import type { FighterStyleSetting } from "../../../render/fight/living/fighter_registry.js";
import type { LivingSideModes } from "../../../render/fight/living/living_stage_controller.js";
import { collectBeatTimestamps, evalFightFrame, type FightFrameState } from "../../../render/fight/vfx_timeline.js";
import { closeActiveFullScreen, navigateToWindow, syncFullScreenBackVisible, useWindowLocale } from "../../components/window_runtime.js";
import { getCachedPersistedSettings, patchPersistedSettings } from "../../settings/settings_helpers.js";
import { useWebGLHost } from "../../shell/ShellWindowHosts.js";
import type { WindowRouteProps } from "../../shell/window_registry.js";
import { AutopsyPanel } from "./AutopsyPanel.js";
import { FightBottomTrays } from "./FightBottomTrays.js";
import { FightDuelHeader } from "./FightDuelHeader.js";
import { FightLogDrawer } from "./FightLogDrawer.js";
import {
  FightPostHintCard,
  persistFightPostHintDismissed,
  readFightPostHintDismissed,
} from "./FightPostHintCard.js";
import { FightVitalsRow } from "./FightVitalsHeader.js";
import {
  buildMiniFormationPreview,
  buildVerdictSummary,
  computeFighterTraySummary,
} from "./fight_dashboard_data.js";
import { localizeFloatingNumberText, trFight } from "./fight_l10n.js";
import {
  activeFightLocale,
  isSideAPlayer,
  nextPracticeSeed,
} from "./fight_playback_helpers.js";
import {
  FIGHT_DEFEATED_STAMP_STYLE, attachExtendedFightControls, buildFormationDiagramData,
  collectScrubTurningPoints, floatingNumberStyle, isFightDevMode, isFightInitialLoading,
  normalizeFightStyleSetting, observeDocumentA11yFlags, readInitialColorblind,
  readInitialReducedMotion, resolvePlaybackHeaderPortraits, resolveSideHeaderPortraitUrl,
  scheduleFightMapRemount,
} from "./fight_screen_helpers.js";
import { FormationBoard } from "./FormationBoard.js";
import { buildSingleBudgetCombatMixer } from "./fight_audio_helpers.js";
import { formatFightError } from "./formation_prep_helpers.js";
import {
  fetchFightPlaybackLive,
  fetchFormationBoardLive,
  postFightWire,
  runPracticeFightLive,
  type FightSessionHandle,
} from "./game_data_loader.js";
import { PlaybackBar, type PlaybackSpeed } from "./PlaybackBar.js";
import { combineReducedMotion, readOsReducedMotion, useEffectiveReducedMotion } from "./reduced_motion.js";
import { computeEffectivePlaybackSpeed, useFightPlayback } from "./use_fight_playback.js";
import { useFightSession } from "./use_fight_session.js";
import "./fight.css";
import "./fight_living.css";

export { buildSingleBudgetCombatMixer };

/** Fight Arena + dual `BoardPanel` Formation/Tray dashboard + centered Verdict Card. */
export function FightScreen(props: WindowRouteProps) {
  const lang = useWindowLocale();
  const webglHost = useWebGLHost();
  const canvasSlotRef = useRef<HTMLDivElement | null>(null);
  const fightSceneRef = useRef<FightScene | null>(null);
  const sfxRef = useRef<CombatSfxMixer | null>(null);
  const sessionRef = useRef<FightSessionHandle | null>(null);
  const lastAudioRowRef = useRef(-1);
  const endSfxPlayedRef = useRef(false);
  const tMsRef = useRef(0);
  const playingRef = useRef(true);
  const speedRef = useRef<PlaybackSpeed>(1);
  const autoPaceRef = useRef(true);
  const mutedRef = useRef(false);
  const playbackRef = useRef<FightPlaybackView | null>(null);
  const playSfxIfUnmuted = useCallback((cue: string, opts?: { pitchMult?: number; volumeOffsetDb?: number }): void => {
    if (!mutedRef.current) playGameSfx(cue, opts);
  }, []);

  const [tab, setTab] = useState<"fight" | "formation">(
    props.section === "formation" ? "formation" : "fight",
  );
  const [autopsyOpen, setAutopsyOpen] = useState(false);
  const [autopsyDismissedAtEnd, setAutopsyDismissedAtEnd] = useState(false);
  const [logOpen, setLogOpen] = useState(false);
  const [hintDismissed, setHintDismissed] = useState<boolean>(readFightPostHintDismissed);
  const [loadingMsg, setLoadingMsg] = useState<string | null>(() =>
    trFight(lang, "Bootstrapping live SimHost...", "Đang khởi tạo mô phỏng chiến đấu...", "正在初始化斗法模拟..."),
  );
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [playback, setPlayback] = useState<FightPlaybackView | null>(null);
  const [formationView, setFormationView] = useState<FormationBoardView | null>(null);
  const [tMs, setTMs] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [speed, setSpeed] = useState<PlaybackSpeed>(1);
  const [autoPace, setAutoPace] = useState(true);
  const [paceMult, setPaceMult] = useState(1);
  const [settingsReducedMotion, setSettingsReducedMotion] = useState<boolean>(readInitialReducedMotion);
  const reducedMotion = useEffectiveReducedMotion(settingsReducedMotion);
  const userToggledReducedMotionRef = useRef(false);
  const userToggledSpeedRef = useRef(false);
  const userToggledAutoPaceRef = useRef(false);
  const mountedRef = useRef(true);
  const duelLaunchInFlightRef = useRef(false);
  const [viewportTick, setViewportTick] = useState(0);
  const [colorblind, setColorblind] = useState(readInitialColorblind);
  const [fighterStyle, setFighterStyle] = useState<FighterStyleSetting>(() => normalizeFightStyleSetting(getCachedPersistedSettings().fighter_style) ?? "style_c");
  const [diagramOn, setDiagramOn] = useState<boolean>(() => getCachedPersistedSettings().fight_formation_diagram !== false);
  const [sideModes, setSideModes] = useState<LivingSideModes>({ A: "fallback", B: "fallback" });
  const [sidePortraits, setSidePortraits] = useState<{ readonly A: string | null; readonly B: string | null }>({ A: null, B: null });
  const fighterStyleRef = useRef<FighterStyleSetting>(fighterStyle);
  const userToggledDiagramRef = useRef(false);
  fighterStyleRef.current = fighterStyle;
  const [muted, setMuted] = useState(false);
  const [sessionReady, setSessionReady] = useState(false);
  const [playerPersonId, setPlayerPersonId] = useState<string | null>(null);
  const [placeContinentId, setPlaceContinentId] = useState<number | null>(null);
  const subjectPropRef = useRef(props.subject?.trim() ?? "");
  const sectionPropRef = useRef(props.section?.trim() ?? "");
  const loadedKeyRef = useRef<string | null>(null);
  subjectPropRef.current = props.subject?.trim() ?? "";
  sectionPropRef.current = props.section?.trim() ?? "";
  const [isReplayView, setIsReplayView] = useState(props.section === "playback");

  const ensureMixerForPlayback = useCallback((h: FightSessionHandle, pb: FightPlaybackView): void => {
    sfxRef.current?.stopAll();
    const { mixer, isTribulation } = buildSingleBudgetCombatMixer(
      h.sfxRecipes,
      pb,
      { muted: mutedRef.current, speed: speedRef.current },
      createLiveCombatSfxMixer,
    );
    sfxRef.current = mixer;
    updateAudioShellContext({ inFight: true, inTribulation: isTribulation });
  }, []);

  const applyPlayback = useCallback((liveFight: FightPlaybackView, h: FightSessionHandle): void => {
    ensureMixerForPlayback(h, liveFight);
    if (sfxRef.current !== null) resetCombatAudioState(sfxRef.current, liveFight);
    lastAudioRowRef.current = -1;
    endSfxPlayedRef.current = false;
    setPlayback(liveFight);
    fightSceneRef.current?.setPlayback(liveFight, h.vfxRecipes);
    tMsRef.current = 0; setTMs(0); fightSceneRef.current?.setTimeMs(0);
    playingRef.current = true;
    setAutopsyOpen(false); setAutopsyDismissedAtEnd(false); setPlaying(true);
    playSfxIfUnmuted("combat_start");
  }, [ensureMixerForPlayback, playSfxIfUnmuted]);

  const loadSubjectFight = useCallback(async (h: FightSessionHandle, subj: string, sect: string): Promise<FightPlaybackView> => {
    if (sect === "playback" && subj.length > 0) {
      setIsReplayView(true);
      return fetchFightPlaybackLive(h.client, subj);
    }
    if (/^p\d+$/i.test(subj)) {
      setIsReplayView(false);
      return runPracticeFightLive(h.client, nextPracticeSeed(), subj);
    }
    const latest = await fetchFightPlaybackLive(h.client, null).catch(() => null);
    if (latest !== null) {
      setIsReplayView(!latest.fight_id.startsWith("practice") && !latest.fight_id.startsWith("preview"));
      return latest;
    }
    setIsReplayView(false);
    return runPracticeFightLive(h.client, nextPracticeSeed());
  }, []);

  useEffect(() => {
    if (props.section === "formation") setTab("formation");
    else if (props.section === "fight" || props.section === "playback" || props.section === "debug") { setTab("fight"); if (props.section === "debug") setLogOpen(false); }
    setIsReplayView(props.section === "playback");
  }, [props.section]);

  const beats = useMemo(() => collectBeatTimestamps(playback), [playback]);
  const scrubMarkers = useMemo(() => collectScrubTurningPoints(playback), [playback]);
  const isPlayerA = useMemo(
    () => isSideAPlayer(playback, playerPersonId, isReplayView),
    [isReplayView, playback, playerPersonId],
  );
  const verdict = useMemo(() => buildVerdictSummary(playback, isPlayerA, lang), [isPlayerA, lang, playback]);
  const isEnded = playback !== null && tMs >= Math.max(0, playback.duration_ms - 15);
  const showVerdict = autopsyOpen || (isEnded && !autopsyDismissedAtEnd);
  const escExitsToMap = isEnded && !logOpen && tab === "fight";

  useEffect(() => { playingRef.current = playing; }, [playing]);
  useEffect(() => { speedRef.current = speed; }, [speed]);
  useEffect(() => { autoPaceRef.current = autoPace; }, [autoPace]);
  useEffect(() => { mutedRef.current = muted; }, [muted]);
  useEffect(() => { playbackRef.current = playback; }, [playback]);
  useEffect(() => {
    const slot = canvasSlotRef.current;
    if (webglHost === null || slot === null) return undefined;
    const scene = new FightScene();
    scene.setReducedMotion(reducedMotion);
    scene.setColorblind(colorblind);
    scene.setFighterStyle(fighterStyleRef.current);
    scene.setSideModeChangeListener((modes) => { if (mountedRef.current) setSideModes(modes); });
    fightSceneRef.current = scene;
    webglHost.attach(slot); webglHost.mountScene(scene); webglHost.startLoop();
    const detachControls = attachExtendedFightControls(attachFightControls(webglHost, scene), scene);
    setSideModes(scene.getSideModes());
    return () => {
      scene.setSideModeChangeListener(null);
      detachControls(); fightSceneRef.current = null; webglHost.unmountScene();
      scheduleFightMapRemount(webglHost);
    };
  }, [webglHost]);
  useEffect(() => {
    if (webglHost === null) return;
    if (tab === "fight") {
      if (canvasSlotRef.current !== null) webglHost.attach(canvasSlotRef.current);
      webglHost.startLoop();
    } else {
      webglHost.stopLoop();
    }
  }, [tab, webglHost]);
  useEffect(() => {
    mountedRef.current = true;
    return () => { mountedRef.current = false; };
  }, []);
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setViewportTick((n) => n + 1);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  useEffect(() => observeDocumentA11yFlags(setColorblind, setSettingsReducedMotion), []);

  useFightSession({
    lang, subject: props.subject, section: props.section, sessionReady, sessionRef, sfxRef,
    subjectPropRef, sectionPropRef, loadedKeyRef, userToggledReducedMotionRef,
    setSpeed, setAutoPace, userToggledSpeedRef, userToggledAutoPaceRef,
    loadSubjectFight, applyPlayback, setLoadingMsg, setErrorMsg,
    setSettingsReducedMotion, setColorblind, setPlayerPersonId, setPlaceContinentId, setFormationView, setSessionReady,
    fightSceneRef, setFighterStyle, setDiagramOn, userToggledDiagramRef, setTab, setLogOpen,
  });

  const stopAudioImmediate = useCallback((scrubbing: boolean): void => {
    const mixer = sfxRef.current;
    if (mixer === null) return;
    mixer.setScrubbing(scrubbing);
    mixer.stopAll();
    if (scrubbing) mixer.setScrubbing(false);
  }, []);

  const handleBackToMap = useCallback((): void => {
    syncFullScreenBackVisible(true, "fight");
    closeActiveFullScreen();
  }, []);

  const handleRestart = useCallback((): void => {
    stopAudioImmediate(true);
    if (sfxRef.current !== null && playbackRef.current !== null) {
      resetCombatAudioState(sfxRef.current, playbackRef.current);
    }
    tMsRef.current = 0;
    lastAudioRowRef.current = -1;
    endSfxPlayedRef.current = false;
    setTMs(0);
    fightSceneRef.current?.setTimeMs(0);
    setAutopsyOpen(false);
    setAutopsyDismissedAtEnd(false);
    playingRef.current = true;
    setPlaying(true);
  }, [stopAudioImmediate]);

  const handleTogglePlay = useCallback((): void => {
    const next = !playingRef.current;
    if (!next) {
      stopAudioImmediate(false);
      playingRef.current = false;
      setPlaying(false);
    } else if (tMsRef.current >= (playbackRef.current?.duration_ms ?? 1)) {
      handleRestart();
    } else {
      playingRef.current = true;
      setPlaying(true);
    }
  }, [handleRestart, stopAudioImmediate]);

  const handleSelectSpeed = useCallback((next: PlaybackSpeed): void => {
    userToggledSpeedRef.current = true;
    setSpeed(next);
    sfxRef.current?.setSpeed(next);
    void patchPersistedSettings({ fight_speed: next });
    const h = sessionRef.current;
    if (h !== null) {
      void postFightWire(h.client, { kind: "command", command: { kind: "update_settings", settings: { fight_speed: next } }, locale: activeFightLocale() }).catch(() => undefined);
    }
  }, []);

  const handleToggleAutoPace = useCallback((): void => {
    userToggledAutoPaceRef.current = true;
    setAutoPace((v) => {
      const next = !v;
      void patchPersistedSettings({ fight_auto_pace: next });
      const h = sessionRef.current;
      if (h !== null) {
        void postFightWire(h.client, { kind: "command", command: { kind: "update_settings", settings: { fight_auto_pace: next } }, locale: activeFightLocale() }).catch(() => undefined);
      }
      return next;
    });
  }, []);

  const handleScrub = useCallback((nextMs: number): void => {
    const maxMs = Math.max(playbackRef.current?.duration_ms ?? 1, 1);
    const clamped = Math.min(maxMs, Math.max(0, nextMs));
    stopAudioImmediate(true);
    if (sfxRef.current !== null && playbackRef.current !== null) {
      lastAudioRowRef.current = syncCombatAudioStateToTime(sfxRef.current, playbackRef.current, clamped);
    } else {
      lastAudioRowRef.current = -1;
    }
    tMsRef.current = clamped;
    setTMs(clamped);
    if (clamped < maxMs - 15) {
      endSfxPlayedRef.current = false;
      setAutopsyDismissedAtEnd(false);
    }
    fightSceneRef.current?.setTimeMs(clamped);
  }, [stopAudioImmediate]);

  const handleStepBeat = useCallback((delta: -1 | 1): void => {
    playingRef.current = false;
    setPlaying(false);
    stopAudioImmediate(true);
    const cur = tMsRef.current;
    if (delta > 0) {
      const nxt = beats.find((b) => b > cur + 5) ?? beats[beats.length - 1] ?? cur;
      handleScrub(nxt);
    } else {
      let prev = 0;
      for (const b of beats) if (b < cur - 5) prev = b;
      handleScrub(prev);
    }
  }, [beats, handleScrub, stopAudioImmediate]);

  const handleSkipToEnd = useCallback((): void => {
    playingRef.current = false;
    setPlaying(false);
    handleScrub(playbackRef.current?.duration_ms ?? 0);
    setAutopsyOpen(false);
    setAutopsyDismissedAtEnd(false);
    syncFullScreenBackVisible(true, "fight");
  }, [handleScrub]);

  const handleRunNewDuel = useCallback(async (): Promise<void> => {
    const h = sessionRef.current;
    if (h === null || duelLaunchInFlightRef.current) return;
    duelLaunchInFlightRef.current = true;
    setTab("fight");
    setErrorMsg(null);
    setLoadingMsg(trFight(lang, "Running live practice duel...", "Đang chạy trận tỷ thí thử...", "正在运行演武试战..."));
    try {
      const subj = props.subject?.trim() ?? "";
      const opponentId = /^p\d+$/i.test(subj) ? subj : null;
      const [liveFight, liveBoard] = await Promise.all([
        runPracticeFightLive(h.client, nextPracticeSeed(), opponentId),
        fetchFormationBoardLive(h.client, "default").catch(() => null),
      ]);
      if (!mountedRef.current || sessionRef.current !== h) return;
      setIsReplayView(false);
      stopAudioImmediate(true);
      if (liveBoard !== null) setFormationView(liveBoard);
      applyPlayback(liveFight, h);
      setLoadingMsg(null);
    } catch (err: unknown) {
      if (mountedRef.current && sessionRef.current === h) {
        setErrorMsg(formatFightError(err, lang));
        setLoadingMsg(null);
      }
    } finally {
      duelLaunchInFlightRef.current = false;
    }
  }, [applyPlayback, lang, props.subject, stopAudioImmediate]);

  const handleToggleCalm = useCallback((): void => {
    userToggledReducedMotionRef.current = true;
    const next = !settingsReducedMotion;
    setSettingsReducedMotion(next);
    if (typeof document !== "undefined") {
      document.documentElement.dataset["reducedMotion"] = String(combineReducedMotion(next, readOsReducedMotion()));
    }
    void patchPersistedSettings({ reduced_motion: next });
    const h = sessionRef.current;
    if (h !== null) {
      void postFightWire(h.client, {
        kind: "command",
        command: { kind: "update_settings", settings: { reduced_motion: next } },
        locale: activeFightLocale(),
      }).catch(() => undefined);
    }
  }, [settingsReducedMotion]);

  const handleToggleDiagram = useCallback((): void => {
    userToggledDiagramRef.current = true;
    setDiagramOn((prev) => {
      const next = !prev;
      void patchPersistedSettings({ fight_formation_diagram: next });
      const h = sessionRef.current;
      if (h !== null) {
        void postFightWire(h.client, { kind: "command", command: { kind: "update_settings", settings: { fight_formation_diagram: next } }, locale: activeFightLocale() }).catch(() => undefined);
      }
      return next;
    });
  }, []);

  const handleOpenWiki = useCallback((): void => {
    if (!isEnded) return;
    syncFullScreenBackVisible(true, "fight");
    navigateToWindow("wiki", "combat");
  }, [isEnded]);

  useEffect(() => { fightSceneRef.current?.setReducedMotion(reducedMotion); }, [reducedMotion]);
  useEffect(() => { fightSceneRef.current?.setColorblind(colorblind); }, [colorblind]);
  useEffect(() => { fightSceneRef.current?.setPlaceContinentId(placeContinentId); }, [placeContinentId]);
  useEffect(() => {
    const showPlayerDiagram =
      playback !== null &&
      playback.side_a.is_player !== false &&
      (!playback.side_a.person_id || !playerPersonId || playback.side_a.person_id === playerPersonId);
    fightSceneRef.current?.setFormationDiagram(
      "A",
      buildFormationDiagramData(showPlayerDiagram ? formationView : null),
    );
  }, [formationView, playback, playerPersonId]);
  useEffect(() => { sfxRef.current?.setMuted(muted); }, [muted]);
  useEffect(() => {
    if (playback === null) { setSidePortraits({ A: null, B: null }); return undefined; }
    setSidePortraits({ A: resolveSideHeaderPortraitUrl(playback.side_a), B: resolveSideHeaderPortraitUrl(playback.side_b) });
    let cancelled = false;
    void resolvePlaybackHeaderPortraits(playback).then((resolved) => {
      if (!cancelled) setSidePortraits(resolved);
    });
    return () => { cancelled = true; };
  }, [playback]);

  const handleToggleMute = useCallback((): void => setMuted((v) => !v), []);

  useFightPlayback({
    tab, playing, isEnded, showVerdict, logOpen, autopsyOpen, isPlayerA, speed, autoPace,
    playbackRef, playingRef, speedRef, autoPaceRef, tMsRef, lastAudioRowRef, endSfxPlayedRef,
    sfxRef, fightSceneRef, setTMs, setPlaying, setPaceMult, setLogOpen, setAutopsyOpen,
    setAutopsyDismissedAtEnd, setTab, playSfxIfUnmuted, handleTogglePlay, handleRestart, handleSelectSpeed, handleBackToMap,
    handleSkipToEnd, handleStepBeat, handleToggleAutoPace, handleToggleMute,
  });

  const effectiveSpeed = computeEffectivePlaybackSpeed(playing && tab === "fight", speed, paceMult);
  const frame: FightFrameState = useMemo(() => {
    void viewportTick;
    const layout = fightSceneRef.current?.getLayoutParams();
    return evalFightFrame(playback, sessionRef.current?.vfxRecipes ?? null, tMs, {
      reducedMotion, playbackSpeed: effectiveSpeed, ...layout,
    });
  }, [effectiveSpeed, playback, reducedMotion, tMs, viewportTick]);
  const trayA = useMemo(() => computeFighterTraySummary(playback, "A", tMs, frame.sideAHp, frame.sideAQi, lang), [playback, tMs, frame.sideAHp, frame.sideAQi, lang]);
  const trayB = useMemo(() => computeFighterTraySummary(playback, "B", tMs, frame.sideBHp, frame.sideBQi, lang), [playback, tMs, frame.sideBHp, frame.sideBQi, lang]);
  const formationA = useMemo(() => buildMiniFormationPreview(isPlayerA ? formationView : null, playback, "A", lang), [formationView, isPlayerA, lang, playback]);
  const formationB = useMemo(() => buildMiniFormationPreview(null, playback, "B", lang), [lang, playback]);
  const defaultSideA = trFight(lang, "Fighter A", "Bên A", "甲修");
  const defaultSideB = trFight(lang, "Fighter B", "Bên B", "乙修");
  const centerHeadline = isEnded ? verdict.headline : `${playback?.side_a.name ?? defaultSideA} vs ${playback?.side_b.name ?? defaultSideB}`;

  return (
    <section className={`ttd-fight-root${diagramOn ? "" : " ttd-fight-root--diagram-off"}`} data-testid="fight-screen" aria-label={trFight(lang, "Fight Arena", "Đấu Đài", "斗法演武台")}>
      <FightDuelHeader
        lang={lang} isReplayView={isReplayView} durationSec={(playback?.duration_ms ?? 0) / 1000}
        isEnded={isEnded} playing={playing} tab={tab} centerHeadline={centerHeadline}
        canRunNewDuel={!props.locked && sessionRef.current !== null && loadingMsg === null}
        showDevControls={isFightDevMode()}
        diagramOn={diagramOn}
        onToggleDiagram={handleToggleDiagram}
        onToggleTab={() => setTab((cur) => (cur === "fight" ? "formation" : "fight"))}
        onBackToFightTab={() => setTab("fight")}
        onRunNewDuel={() => void handleRunNewDuel()}
      />

      {tab === "fight" && !isFightInitialLoading(playback, loadingMsg) && (
        <FightVitalsRow
          sideAName={playback?.side_a.name ?? defaultSideA} sideARealm={playback?.side_a.realm_index ?? 0}
          sideAElement={playback?.side_a.element ?? "earth"} sideAStance={frame.sideAStance} trayA={trayA}
          qiReserveShareA={isPlayerA ? (formationView?.qi_reserve_share ?? 0) : 0} isPlayerA={isPlayerA}
          sideAPortraitUrl={sidePortraits.A} sideAIsLiving={sideModes.A !== "fallback"} sideADefeated={frame.poseA.kind === "ko"}
          sideBName={playback?.side_b.name ?? defaultSideB} sideBRealm={playback?.side_b.realm_index ?? 0}
          sideBElement={playback?.side_b.element ?? "metal"} sideBStance={frame.sideBStance} trayB={trayB}
          sideBPortraitUrl={sidePortraits.B} sideBIsLiving={sideModes.B !== "fallback"} sideBDefeated={frame.poseB.kind === "ko"}
          playback={playback} tMs={tMs} colorblind={colorblind}
        />
      )}

      <div className="ttd-fight-stage">
        <div ref={canvasSlotRef} style={{ position: "absolute", inset: 0 }} data-testid="fight-webgl-slot" />

        {tab === "fight" && (
          <>
            {frame.poseA.kind === "ko" && (
              <div style={{ ...FIGHT_DEFEATED_STAMP_STYLE, left: `${(Math.min(0.88, Math.max(0.12, frame.sideAScreenX01)) * 100).toFixed(1)}%` }}>
                {trFight(lang, "DEFEATED", "BẠI TRẬN", "战败")}
              </div>
            )}
            {frame.poseB.kind === "ko" && (
              <div style={{ ...FIGHT_DEFEATED_STAMP_STYLE, left: `${(Math.min(0.88, Math.max(0.12, frame.sideBScreenX01)) * 100).toFixed(1)}%` }}>
                {trFight(lang, "DEFEATED", "BẠI TRẬN", "战败")}
              </div>
            )}

            <div style={{ position: "absolute", inset: 0, pointerEvents: "none", zIndex: 14 }} aria-hidden="true">
              {frame.floatingNumbers.map((fn) => (
                <span key={fn.id} style={floatingNumberStyle(fn)}>
                  {localizeFloatingNumberText(fn.text, fn.kind, lang)}
                </span>
              ))}
            </div>

            {showVerdict && (
              <AutopsyPanel
                playback={playback} isPlayerA={isPlayerA} locked={props.locked} busy={loadingMsg !== null}
                escExitsToMap={escExitsToMap}
                onClose={() => { setAutopsyOpen(false); setAutopsyDismissedAtEnd(true); }}
                onOpenFightLog={() => setLogOpen((v) => !v)} onBackToMap={handleBackToMap}
                onSeekMs={(seekMs) => { setAutopsyOpen(false); setAutopsyDismissedAtEnd(true); handleScrub(seekMs); }}
                onOpenFormationEditor={() => setTab("formation")} onNewDuel={() => void handleRunNewDuel()}
              />
            )}

            {logOpen && <FightLogDrawer playback={playback} tMs={tMs} onSeekMs={handleScrub} onClose={() => setLogOpen(false)} />}
          </>
        )}

        {tab === "formation" && (
          <FormationBoard client={sessionRef.current?.client ?? null} disabled={props.locked} onRunPractice={() => void handleRunNewDuel()} onBoardUpdated={setFormationView} />
        )}

        {loadingMsg !== null && (
          <div style={{ position: "absolute", inset: 0, backgroundColor: "var(--ttd-backdrop)", display: "flex", alignItems: "center", justifyContent: "center", zIndex: 30, color: "var(--ttd-parchment)", fontSize: "var(--ttd-text-large)" }} data-testid="fight-loading">
            {loadingMsg}
          </div>
        )}

        {errorMsg !== null && (
          <div role="alert" style={{ position: "absolute", top: 12, left: "50%", transform: "translateX(-50%)", padding: "6px 12px", backgroundColor: "var(--ttd-cinnabar)", border: "1px solid var(--ttd-cinnabar-light)", borderRadius: 4, zIndex: 32 }} data-testid="fight-error">
            {errorMsg}
          </div>
        )}
      </div>

      {tab === "fight" && isEnded && !hintDismissed && !logOpen && (
        <FightPostHintCard
          lang={lang} onOpenWiki={handleOpenWiki}
          onDismiss={() => { persistFightPostHintDismissed(); setHintDismissed(true); }}
        />
      )}

      {tab === "fight" && (
        <>
          <FightBottomTrays
            sideAName={playback?.side_a.name ?? defaultSideA} sideBName={playback?.side_b.name ?? defaultSideB}
            trayA={trayA} trayB={trayB} formationA={formationA} formationB={formationB}
            qiLowA={trayA.qiCur <= Math.max(1, Math.round(trayA.qiMax * 0.1))}
            qiLowB={trayB.qiCur <= Math.max(1, Math.round(trayB.qiMax * 0.1))}
            showFormationDiagram={diagramOn}
            onOpenFormationEditor={() => setTab("formation")}
          />
          <PlaybackBar
            playing={playing} speed={speed} paceMult={paceMult} autoPace={autoPace}
            tMs={tMs} durationMs={playback?.duration_ms ?? 1000} reducedMotion={reducedMotion} muted={muted}
            logOpen={logOpen} isEnded={isEnded} escExitsToMap={escExitsToMap}
            showAutopsyBtn={isEnded && !showVerdict} scrubMarkers={scrubMarkers}
            flashesInWindow={frame.flashesInWindow} activeArchetype={frame.activeArchetype}
            onTogglePlay={handleTogglePlay} onRestart={handleRestart} onSelectSpeed={handleSelectSpeed} onToggleAutoPace={handleToggleAutoPace}
            onStepBeat={handleStepBeat} onScrub={handleScrub} onSkipToEnd={handleSkipToEnd}
            onToggleLog={() => setLogOpen((v) => !v)} onOpenAutopsy={() => { setAutopsyOpen(true); setAutopsyDismissedAtEnd(false); }}
            onBackToMap={handleBackToMap} onToggleReducedMotion={handleToggleCalm} onToggleMute={handleToggleMute}
          />
        </>
      )}
    </section>
  );
}
