/**
 * Pure session-bootstrap and subject-navigation hook extracted from `FightScreen.tsx`
 * to keep `FightScreen.tsx` comfortably under the 600 LOC ceiling.
 */

import { useEffect, type Dispatch, type MutableRefObject, type SetStateAction } from "react";
import type { FightPlaybackView, FormationBoardView } from "@ttd/bridge-types";
import { getAudioRuntime, updateAudioShellContext } from "../../../audio/audio_runtime.js";
import type { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import type { PlaybackSpeed } from "./PlaybackBar.js";
import { trFight } from "./fight_l10n.js";
import { activeFightLocale } from "./fight_playback_helpers.js";
import { parsePlaceLocationId } from "./fight_screen_helpers.js";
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
}: UseFightSessionArgs): void {
  useEffect(() => {
    let cancelled = false;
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
}
