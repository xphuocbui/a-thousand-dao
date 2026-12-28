/**
 * Pure session-bootstrap and subject-navigation hook extracted from `FightScreen.tsx`
 * to keep `FightScreen.tsx` comfortably under the 600 LOC ceiling.
 */

import { useEffect, type Dispatch, type MutableRefObject, type SetStateAction } from "react";
import type { FightPlaybackView, FormationBoardView } from "@ttd/bridge-types";
import { getAudioRuntime, updateAudioShellContext } from "../../../audio/audio_runtime.js";
import type { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import type { PortGameClient } from "../../../client/port_protocol.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import type { FightScene } from "../../../render/fight/fight_scene.js";
import type { FighterStyleSetting } from "../../../render/fight/living/fighter_registry.js";
import { loadSfxRecipes, loadVfxRecipes } from "../../../render/fight/vfx_recipes_loader.js";
import {
  DEBUG_FIGHT_EVENT,
  consumeDebugFight,
  withCustomFlipbookRecipe,
  type DebugFightPayload,
} from "../../debug/debug_fight_store.js";
import { getCachedPersistedSettings, SETTINGS_UPDATED_EVENT } from "../../settings/settings_helpers.js";
import { borrowSharedClient, waitForSharedClient } from "../../shell/shared_session.js";
import type { PlaybackSpeed } from "./PlaybackBar.js";
import { trFight } from "./fight_l10n.js";
import { activeFightLocale } from "./fight_playback_helpers.js";
import { normalizeFightStyleSetting, parsePlaceLocationId } from "./fight_screen_helpers.js";
import { formatFightError } from "./formation_prep_helpers.js";
import {
  bootstrapFightSession,
  fetchFormationBoardLive,
  postFightWire,
  type FightSessionHandle,
} from "./game_data_loader.js";

export interface UseFightSessionArgs {
  readonly lang: SupportedUiLocale;
  readonly subject: string | undefined;
  readonly section: string | undefined;
  readonly sessionReady: boolean;
  readonly sessionRef: MutableRefObject<FightSessionHandle | null>;
  readonly sfxRef: MutableRefObject<CombatSfxMixer | null>;
  readonly subjectPropRef: MutableRefObject<string>;
  readonly sectionPropRef: MutableRefObject<string>;
  readonly loadedKeyRef: MutableRefObject<string | null>;
  readonly userToggledReducedMotionRef: MutableRefObject<boolean>;
  readonly loadSubjectFight: (h: FightSessionHandle, subj: string, sect: string) => Promise<FightPlaybackView>;
  readonly applyPlayback: (liveFight: FightPlaybackView, h: FightSessionHandle) => void;
  readonly setLoadingMsg: Dispatch<SetStateAction<string | null>>;
  readonly setErrorMsg: Dispatch<SetStateAction<string | null>>;
  readonly setSettingsReducedMotion: Dispatch<SetStateAction<boolean>>;
  readonly setSpeed?: Dispatch<SetStateAction<PlaybackSpeed>>;
  readonly setAutoPace?: Dispatch<SetStateAction<boolean>>;
  readonly userToggledSpeedRef?: MutableRefObject<boolean>;
  readonly userToggledAutoPaceRef?: MutableRefObject<boolean>;
  readonly setColorblind: Dispatch<SetStateAction<boolean>>;
  readonly setPlayerPersonId: Dispatch<SetStateAction<string | null>>;
  readonly setPlaceContinentId?: Dispatch<SetStateAction<number | null>>;
  readonly setFormationView: Dispatch<SetStateAction<FormationBoardView | null>>;
  readonly setSessionReady: Dispatch<SetStateAction<boolean>>;
  readonly fightSceneRef?: MutableRefObject<FightScene | null>;
  readonly setFighterStyle?: Dispatch<SetStateAction<FighterStyleSetting>>;
  readonly setDiagramOn?: Dispatch<SetStateAction<boolean>>;
  readonly userToggledDiagramRef?: MutableRefObject<boolean>;
  readonly setTab?: Dispatch<SetStateAction<"fight" | "formation">>;
  readonly setLogOpen?: Dispatch<SetStateAction<boolean>>;
}

function makeDebugNoopClient(): PortGameClient {
  return {
    transport: "wasm-worker",
    isDisposed: false,
    post: () => Promise.resolve({ ok: false, error: { code: "transport_closed", message: "Standalone debug showcase (no SimHost world loaded)." } }),
    step: () => Promise.resolve({ ok: false, error: { code: "transport_closed", message: "Standalone debug showcase (no SimHost world loaded)." } }),
    cancel: () => Promise.resolve({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0 }),
    dispose: () => Promise.resolve(),
  };
}

async function bootstrapLightweightDebugSession(): Promise<FightSessionHandle> {
  const [vfxRecipes, sfxRecipes, maybeClient] = await Promise.all([
    loadVfxRecipes(),
    loadSfxRecipes(),
    waitForSharedClient(300).then(borrowSharedClient).catch(() => makeDebugNoopClient()),
  ]);
  return {
    client: maybeClient,
    vfxRecipes,
    sfxRecipes,
    dispose: () => Promise.resolve(),
  };
}

/** Bootstraps live Y200 `SimHost` session + handles post-mount subject/section navigation. */
export function useFightSession({
  lang,
  subject,
  section,
  sessionReady,
  sessionRef,
  sfxRef,
  subjectPropRef,
  sectionPropRef,
  loadedKeyRef,
  userToggledReducedMotionRef,
  loadSubjectFight,
  applyPlayback,
  setLoadingMsg,
  setErrorMsg,
  setSettingsReducedMotion,
  setSpeed,
  setAutoPace,
  userToggledSpeedRef,
  userToggledAutoPaceRef,
  setColorblind,
  setPlayerPersonId,
  setPlaceContinentId,
  setFormationView,
  setSessionReady,
  fightSceneRef,
  setFighterStyle,
  setDiagramOn,
  userToggledDiagramRef,
  setTab,
  setLogOpen,
}: UseFightSessionArgs): void {
  useEffect(() => {
    let cancelled = false;
    const initSect = sectionPropRef.current;
    const initSubj = subjectPropRef.current;
    const initialDebug = initSect === "debug" ? consumeDebugFight(initSubj) : null;

    if (initialDebug !== null) {
      void bootstrapLightweightDebugSession()
        .then((baseHandle) => {
          if (cancelled) { void baseHandle.dispose(); return; }
          const vfxRecipes = withCustomFlipbookRecipe(baseHandle.vfxRecipes, initialDebug.customVfxRecipe);
          const handle: FightSessionHandle = { ...baseHandle, vfxRecipes };
          sessionRef.current = handle;
          loadedKeyRef.current = `${initSect}:${initSubj}`;
          const persisted = getCachedPersistedSettings();
          if (!userToggledReducedMotionRef.current && typeof persisted.reduced_motion === "boolean") {
            setSettingsReducedMotion(persisted.reduced_motion);
          }
          const nextStyle = normalizeFightStyleSetting(persisted.fighter_style);
          if (nextStyle !== null) {
            setFighterStyle?.(nextStyle);
            fightSceneRef?.current?.setFighterStyle(nextStyle);
          }
          if (typeof persisted.colorblind === "boolean") setColorblind(persisted.colorblind);
          setTab?.("fight");
          setLogOpen?.(false);
          applyPlayback(initialDebug.playback, handle);
          setSessionReady(true);
          setLoadingMsg(null);
        })
        .catch((err: unknown) => {
          if (!cancelled) { setErrorMsg(formatFightError(err, lang)); setLoadingMsg(null); }
        });
    } else {
      void bootstrapFightSession((msg) => { if (!cancelled) setLoadingMsg(msg); })
        .then(async (handle) => {
          if (cancelled) { await handle.dispose(); return; }
          sessionRef.current = handle;
          setLoadingMsg(trFight(lang, "Loading fight playback...", "Đang tải diễn biến chiến đấu...", "正在加载斗法回放..."));
          const subj = subjectPropRef.current;
          const sect = sectionPropRef.current;
          loadedKeyRef.current = `${sect}:${subj}`;
          const skipInitialDuel = sect === "formation" && subj.length === 0;
          const loc = activeFightLocale();
          const [liveFight, liveBoard, settingsReply, charReply] = await Promise.all([
            skipInitialDuel ? Promise.resolve(null) : loadSubjectFight(handle, subj, sect),
            fetchFormationBoardLive(handle.client, "default").catch(() => null),
            postFightWire(handle.client, { kind: "view", view: { kind: "settings" }, locale: loc }).catch(() => null),
            postFightWire(handle.client, { kind: "view", view: { kind: "character_detail", person_id: null }, locale: loc }).catch(() => null),
          ]);
          if (cancelled) return;
          if (settingsReply !== null && settingsReply.kind === "settings") {
            if (!userToggledReducedMotionRef.current) {
              setSettingsReducedMotion(settingsReply.reduced_motion);
            }
            if (setSpeed !== undefined && !userToggledSpeedRef?.current) {
              const rawSpd = settingsReply.fight_speed;
              const validSpd: PlaybackSpeed = rawSpd === 0.5 || rawSpd === 1 || rawSpd === 2 || rawSpd === 4 ? rawSpd : 1;
              setSpeed(validSpd);
              sfxRef.current?.setSpeed(validSpd);
            }
            if (setAutoPace !== undefined && !userToggledAutoPaceRef?.current) {
              setAutoPace(settingsReply.fight_auto_pace === true);
            }
            const nextStyle = normalizeFightStyleSetting(settingsReply.fighter_style);
            if (nextStyle !== null) {
              setFighterStyle?.(nextStyle);
              fightSceneRef?.current?.setFighterStyle(nextStyle);
            }
            if (
              setDiagramOn !== undefined &&
              !userToggledDiagramRef?.current &&
              typeof settingsReply.fight_formation_diagram === "boolean"
            ) {
              setDiagramOn(settingsReply.fight_formation_diagram);
            }
            setColorblind(settingsReply.colorblind);
          }
          if (charReply !== null && charReply.kind === "character_detail") {
            setPlayerPersonId(charReply.person_id);
            setPlaceContinentId?.(parsePlaceLocationId(charReply.location_id));
          }
          setFormationView(liveBoard);
          if (liveFight !== null) applyPlayback(liveFight, handle);
          setSessionReady(true);
          setLoadingMsg(null);
        })
        .catch((err: unknown) => {
          if (!cancelled) { setErrorMsg(formatFightError(err, lang)); setLoadingMsg(null); }
        });
    }
    return () => {
      cancelled = true;
      updateAudioShellContext({ inFight: false, inTribulation: false });
      sfxRef.current?.stopAll();
      sfxRef.current = null;
      getAudioRuntime().clearCombatSfxCache();
      const h = sessionRef.current;
      sessionRef.current = null;
      if (h !== null) void h.dispose();
    };
  }, [applyPlayback, loadSubjectFight]);

  useEffect(() => {
    const h = sessionRef.current;
    if (!sessionReady || h === null) return;
    const subj = subject?.trim() ?? "";
    const sect = section?.trim() ?? "";
    const key = `${sect}:${subj}`;
    if (loadedKeyRef.current === key) return;
    loadedKeyRef.current = key;
    if (sect === "formation" && subj.length === 0) return;
    if (sect === "debug") {
      const dbg = consumeDebugFight(subj);
      if (dbg !== null) {
        const nextHandle: FightSessionHandle = {
          ...h,
          vfxRecipes: withCustomFlipbookRecipe(h.vfxRecipes, dbg.customVfxRecipe),
        };
        sessionRef.current = nextHandle;
        setErrorMsg(null);
        setLoadingMsg(null);
        setTab?.("fight");
        setLogOpen?.(false);
        applyPlayback(dbg.playback, nextHandle);
        return;
      }
    }
    let cancelled = false;
    setErrorMsg(null);
    setLoadingMsg(trFight(lang, "Loading fight playback...", "Đang tải diễn biến chiến đấu...", "正在加载斗法回放..."));
    void loadSubjectFight(h, subj, sect).then(
      (liveFight) => {
        if (!cancelled) { applyPlayback(liveFight, h); setLoadingMsg(null); }
      },
      (err: unknown) => {
        if (!cancelled) { setErrorMsg(formatFightError(err, lang)); setLoadingMsg(null); }
      },
    );
    return () => { cancelled = true; };
  }, [applyPlayback, lang, loadSubjectFight, section, sessionReady, subject]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onDebugFight = (ev: Event): void => {
      const detail = (ev as CustomEvent<DebugFightPayload>).detail;
      if (detail === undefined || detail === null || detail.playback === undefined) return;
      const h = sessionRef.current;
      if (h === null) return;
      const nextHandle: FightSessionHandle = {
        ...h,
        vfxRecipes: withCustomFlipbookRecipe(h.vfxRecipes, detail.customVfxRecipe),
      };
      sessionRef.current = nextHandle;
      loadedKeyRef.current = `debug:${detail.playback.fight_id}`;
      setErrorMsg(null);
      setLoadingMsg(null);
      setTab?.("fight");
      setLogOpen?.(false);
      applyPlayback(detail.playback, nextHandle);
    };
    window.addEventListener(DEBUG_FIGHT_EVENT, onDebugFight);
    return () => window.removeEventListener(DEBUG_FIGHT_EVENT, onDebugFight);
  }, [applyPlayback, loadedKeyRef, sessionRef, setErrorMsg, setLoadingMsg, setLogOpen, setTab]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onSettingsUpdated = (ev: Event): void => {
      const detail = (ev as CustomEvent<Record<string, unknown>>).detail;
      if (typeof detail !== "object" || detail === null) return;
      const nextStyle = normalizeFightStyleSetting(detail["fighter_style"]);
      if (nextStyle !== null) {
        setFighterStyle?.(nextStyle);
        // Live swap without resetting tMsRef / playback state.
        fightSceneRef?.current?.setFighterStyle(nextStyle);
      }
      if (typeof detail["fight_formation_diagram"] === "boolean") {
        setDiagramOn?.(detail["fight_formation_diagram"]);
      }
      if (typeof detail["reduced_motion"] === "boolean") {
        setSettingsReducedMotion(detail["reduced_motion"]);
      }
      if (typeof detail["colorblind"] === "boolean") {
        setColorblind(detail["colorblind"]);
      }
    };
    window.addEventListener(SETTINGS_UPDATED_EVENT, onSettingsUpdated);
    return () => window.removeEventListener(SETTINGS_UPDATED_EVENT, onSettingsUpdated);
  }, [fightSceneRef, setColorblind, setDiagramOn, setFighterStyle, setSettingsReducedMotion]);
}
