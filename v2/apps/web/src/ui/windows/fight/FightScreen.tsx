/**
 * Full-screen Fight Arena & Formation Board mirroring v1 `04_combat.png`.
 *
 * Mounts `FightScene` onto the single persistent `WebGLHost` singleton (`useWebGLHost()`),
 * drives live deterministic `RunPracticeFight` against Y200 `SimHost`, displays:
 * - Duel strip + 3-column Side A / `VS` / Side B Vitals Header (red Health, blue Spiritual Power)
 * - Painted Song-Ming arena backdrop + real painted portraits + 17 GLSL VFX shaders
 * - Bold floating damage numbers & crimson `DEFEATED` stamps on KO
 * - Centered Autopsy Verdict Card on `Ended` / `Skip to result` / `Autopsy`
 * - Dual bottom Formation Boards + `WARDS` / `ITEMS` / `BUFFS` / `DEBUFFS` trays + stats
 * - Single-row exact v1 Playback Bar + `Fight Log (L)` drawer
 */

import { useCallback, useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import type { FightPlaybackView, FormationBoardView } from "@ttd/bridge-types";
import { dispatchCombatRowAudio, resetCombatAudioState } from "../../../audio/combat_cues.js";
import { createLiveCombatSfxMixer, getAudioRuntime, updateAudioShellContext } from "../../../audio/audio_runtime.js";
import type { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { FightScene, attachFightControls } from "../../../render/fight/fight_scene.js";
import { collectBeatTimestamps, evalFightFrame, type FightFrameState } from "../../../render/fight/vfx_timeline.js";
import { shouldSuppressHotkey } from "../../input/index.js";
import { useWebGLHost } from "../../shell/ShellWindowHosts.js";
import type { WindowRouteProps } from "../../shell/window_registry.js";
import { AutopsyPanel } from "./AutopsyPanel.js";
import { FightBottomTrays } from "./FightBottomTrays.js";
import { FightLogDrawer } from "./FightLogDrawer.js";
import {
  COMBAT_JIAN_ICON,
  SYM_ATK_ICON,
  SYM_DEF_ICON,
  buildMiniFormationPreview,
  buildVerdictSummary,
  computeFighterTraySummary,
  elementIconUrl,
  realmIconUrl,
  realmLabel,
  type FighterTraySummary,
} from "./fight_dashboard_data.js";
import { FormationBoard } from "./FormationBoard.js";
import {
  bootstrapFightSession,
  fetchFormationBoardLive,
  runPracticeFightLive,
  type FightSessionHandle,
} from "./game_data_loader.js";
import { PlaybackBar, type PlaybackSpeed } from "./PlaybackBar.js";

const ROOT_STYLE: CSSProperties = {
  position: "absolute", inset: 0, zIndex: 1, display: "flex", flexDirection: "column",
  backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-bone)", fontFamily: "var(--ttd-font-body)",
};

const DUEL_STRIP_STYLE: CSSProperties = {
  height: 30, flexShrink: 0, display: "flex", alignItems: "center", gap: 8, padding: "0 10px",
  backgroundColor: "var(--ttd-lacquer-bg)", borderBottom: "1px solid var(--ttd-brass-line)", zIndex: 20,
};

const VITALS_ROW_STYLE: CSSProperties = {
  height: 66, flexShrink: 0, display: "grid", gridTemplateColumns: "1fr 44px 1fr", alignItems: "center",
  gap: 8, padding: "4px 12px", backgroundColor: "var(--ttd-recess)", borderBottom: "1.5px solid var(--ttd-brass-bright)", zIndex: 19,
};

const VS_BADGE_STYLE: CSSProperties = {
  width: 38, height: 32, display: "inline-flex", alignItems: "center", justifyContent: "center", margin: "0 auto",
  borderRadius: 3, border: "1.5px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)", fontFamily: "var(--ttd-font-heading)", fontWeight: 700, fontSize: "var(--ttd-text-small)", letterSpacing: "0.06em",
};

const STAGE_WRAP_STYLE: CSSProperties = { flex: 1, minHeight: 220, position: "relative", overflow: "hidden" };

const DEFEATED_STAMP_STYLE: CSSProperties = {
  position: "absolute", bottom: "20%", transform: "translateX(-50%)", padding: "4px 12px", borderRadius: 2,
  backgroundColor: "var(--ttd-crimson-lacquer)", border: "1.5px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, letterSpacing: "0.14em",
  boxShadow: "0 4px 14px var(--ttd-shadow)", zIndex: 13, pointerEvents: "none",
};

function VitalBar({
  label, cur, max, alignRight, fill,
}: { readonly label: string; readonly cur: number; readonly max: number; readonly alignRight?: boolean; readonly fill: string }) {
  const pct = Math.round(Math.min(1, Math.max(0, cur / Math.max(1, max))) * 100);
  return (
    <div style={{ position: "relative", height: 15, borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)", overflow: "hidden" }}>
      <div style={{ position: "absolute", top: 0, bottom: 0, left: alignRight ? undefined : 0, right: alignRight ? 0 : undefined, width: `${pct}%`, background: fill }} />
      <div style={{ position: "relative", height: "100%", display: "flex", alignItems: "center", justifyContent: alignRight ? "flex-end" : "flex-start", padding: "0 6px", fontSize: "var(--ttd-text-xs)", fontWeight: 600, color: "var(--ttd-gold-text)", fontVariantNumeric: "tabular-nums", textShadow: "0 1px 3px var(--ttd-lacquer-deep), 0 0 2px var(--ttd-lacquer-deep)" }}>
        {label} {cur.toLocaleString()} / {max.toLocaleString()}
      </div>
    </div>
  );
}

function FighterHeader({
  side, name, realmIndex, element, stance, tray, isPlayer,
}: {
  readonly side: "A" | "B"; readonly name: string; readonly realmIndex: number; readonly element: string;
  readonly stance: string; readonly tray: FighterTraySummary; readonly isPlayer?: boolean;
}) {
  const right = side === "B";
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 2, minWidth: 0 }} data-testid={`fight-hud-${side.toLowerCase()}`}>
      <div style={{ display: "flex", alignItems: "center", flexDirection: right ? "row-reverse" : "row", gap: 6, minWidth: 0 }}>
        <img src={elementIconUrl(element)} alt={element} width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
        <img src={realmIconUrl(realmIndex)} alt={realmLabel(realmIndex)} title={realmLabel(realmIndex)} width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
        <strong style={{ color: "var(--ttd-parchment)", fontSize: "var(--ttd-text-small)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
          {name}{isPlayer ? " (You)" : ""}
        </strong>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums", flexShrink: 0 }}>
          <img src={SYM_ATK_ICON} alt="" width={11} height={11} style={{ objectFit: "contain" }} />{tray.atkScore}
          <img src={SYM_DEF_ICON} alt="" width={11} height={11} style={{ objectFit: "contain", marginLeft: 3 }} />{tray.defScore}
        </span>
        <span
          style={{
            marginLeft: right ? 0 : "auto", marginRight: right ? "auto" : 0,
            fontSize: "var(--ttd-text-xs)", padding: "0 5px", border: "1px solid var(--ttd-brass-line)",
            borderRadius: 2, backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-amber-wood)", textTransform: "uppercase", flexShrink: 0,
          }}
          data-testid={`fight-stance-${side.toLowerCase()}`}
        >
          {stance}
        </span>
      </div>
      <VitalBar label="Health" cur={tray.hpCur} max={tray.hpMax} alignRight={right}
        fill={right ? "linear-gradient(270deg, var(--ttd-cinnabar), var(--ttd-crimson-hover))" : "linear-gradient(90deg, var(--ttd-cinnabar), var(--ttd-crimson-hover))"} />
      <VitalBar label="Spiritual Power" cur={tray.qiCur} max={tray.qiMax} alignRight={right}
        fill={right ? "linear-gradient(270deg, var(--ttd-player-paper), var(--ttd-rarity-2))" : "linear-gradient(90deg, var(--ttd-player-paper), var(--ttd-rarity-2))"} />
    </div>
  );
}

/** Fight Arena + dual Formation/Tray dashboard + centered Verdict Card. */
export function FightScreen(props: WindowRouteProps) {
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
  const autoPaceRef = useRef(false);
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
  const [loadingMsg, setLoadingMsg] = useState<string | null>("Bootstrapping live SimHost...");
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [playback, setPlayback] = useState<FightPlaybackView | null>(null);
  const [formationView, setFormationView] = useState<FormationBoardView | null>(null);
  const [tMs, setTMs] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [speed, setSpeed] = useState<PlaybackSpeed>(1);
  const [autoPace, setAutoPace] = useState(false);
  const [reducedMotion, setReducedMotion] = useState(false);
  const [muted, setMuted] = useState(false);
  const [seedSeq, setSeedSeq] = useState(1);

  const beats = useMemo(() => collectBeatTimestamps(playback), [playback]);
  const verdict = useMemo(() => buildVerdictSummary(playback), [playback]);
  const isEnded = playback !== null && tMs >= Math.max(0, playback.duration_ms - 15);
  const showVerdict = autopsyOpen || (isEnded && !autopsyDismissedAtEnd);

  useEffect(() => { playingRef.current = playing; }, [playing]);
  useEffect(() => { speedRef.current = speed; }, [speed]);
  useEffect(() => { autoPaceRef.current = autoPace; }, [autoPace]);
  useEffect(() => { mutedRef.current = muted; }, [muted]);
  useEffect(() => { playbackRef.current = playback; }, [playback]);

  // Mount `FightScene` onto the single shared persistent `WebGLHost` (zero extra WebGL contexts).
  useEffect(() => {
    const slot = canvasSlotRef.current;
    if (webglHost === null || slot === null) return undefined;
    const scene = new FightScene();
    fightSceneRef.current = scene;
    webglHost.attach(slot);
    webglHost.mountScene(scene);
    webglHost.startLoop();
    const detachControls = attachFightControls(webglHost, scene);
    return () => {
      detachControls();
      fightSceneRef.current = null;
      webglHost.unmountScene();
      const mapStage = document.querySelector<HTMLElement>('[data-testid="webgl-stage"]');
      if (mapStage !== null) webglHost.attach(mapStage);
      const win = window as { __ttdMapControls?: { mountMap: () => unknown } };
      win.__ttdMapControls?.mountMap();
    };
  }, [webglHost]);

  useEffect(() => {
    if (webglHost !== null && canvasSlotRef.current !== null && tab === "fight") {
      webglHost.attach(canvasSlotRef.current);
    }
  }, [tab, webglHost]);

  // Bootstrap real live Y200 `SimHost` WASM worker + `vfx_recipes.json` + `sfx_recipes.json` + live formation.
  useEffect(() => {
    let cancelled = false;
    void bootstrapFightSession((msg) => { if (!cancelled) setLoadingMsg(msg); })
      .then(async (handle) => {
        if (cancelled) { await handle.dispose(); return; }
        sessionRef.current = handle;
        const mixer = createLiveCombatSfxMixer(handle.sfxRecipes);
        mixer.setMuted(mutedRef.current);
        mixer.setSpeed(speedRef.current);
        sfxRef.current = mixer;
        updateAudioShellContext({ inFight: true });
        setLoadingMsg("Running live practice duel...");
        const [liveFight, liveBoard] = await Promise.all([
          runPracticeFightLive(handle.client, "20261223"),
          fetchFormationBoardLive(handle.client, "default").catch(() => null),
        ]);
        if (cancelled) return;
        // Lazy-stream combat art stems on play instead of eagerly decoding 100+ Float32 PCM
        // buffers into Chromium's native renderer heap on FightScreen mount.
        getAudioRuntime().loader.preloadMany([
          "sfx/combat_start",
          "sfx/combat_hit",
          "sfx/combat_crit",
          "sfx/combat_win",
          "sfx/combat_loss",
        ]);
        resetCombatAudioState(mixer, liveFight);
        lastAudioRowRef.current = -1;
        endSfxPlayedRef.current = false;
        setPlayback(liveFight);
        setFormationView(liveBoard);
        fightSceneRef.current?.setPlayback(liveFight, handle.vfxRecipes);
        tMsRef.current = 0;
        setTMs(0);
        fightSceneRef.current?.setTimeMs(0);
        playSfxIfUnmuted("combat_start");
        setLoadingMsg(null);
      })
      .catch((err: unknown) => {
        if (!cancelled) { setErrorMsg(err instanceof Error ? err.message : String(err)); setLoadingMsg(null); }
      });
    return () => {
      cancelled = true;
      updateAudioShellContext({ inFight: false });
      sfxRef.current?.stopAll();
      sfxRef.current = null;
      getAudioRuntime().clearCombatSfxCache();
      const h = sessionRef.current;
      sessionRef.current = null;
      if (h !== null) void h.dispose();
    };
  }, []);

  const stopAudioImmediate = useCallback((scrubbing: boolean): void => {
    const mixer = sfxRef.current;
    if (mixer === null) return;
    mixer.setScrubbing(scrubbing);
    mixer.stopAll();
    if (scrubbing) mixer.setScrubbing(false);
  }, []);

  const handleBackToMap = useCallback((): void => {
    const hostBack = document.querySelector<HTMLButtonElement>('[data-testid="btn-fullscreen-back"]');
    if (hostBack !== null) hostBack.click();
    else window.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", bubbles: true }));
  }, []);

  const handleTogglePlay = useCallback((): void => {
    setPlaying((prev) => {
      const next = !prev;
      if (!next) {
        stopAudioImmediate(false);
      } else if (tMsRef.current >= (playbackRef.current?.duration_ms ?? 1)) {
        tMsRef.current = 0;
        lastAudioRowRef.current = -1;
        endSfxPlayedRef.current = false;
        setTMs(0);
        setAutopsyOpen(false);
        setAutopsyDismissedAtEnd(false);
      }
      return next;
    });
  }, [stopAudioImmediate]);

  const handleSelectSpeed = useCallback((next: PlaybackSpeed): void => {
    setSpeed(next);
    sfxRef.current?.setSpeed(next);
  }, []);

  const handleScrub = useCallback((nextMs: number): void => {
    const maxMs = Math.max(playbackRef.current?.duration_ms ?? 1, 1);
    const clamped = Math.min(maxMs, Math.max(0, nextMs));
    stopAudioImmediate(true);
    if (sfxRef.current !== null && playbackRef.current !== null) {
      resetCombatAudioState(sfxRef.current, playbackRef.current);
    }
    lastAudioRowRef.current = -1;
    tMsRef.current = clamped;
    setTMs(clamped);
    if (clamped < maxMs - 15) setAutopsyDismissedAtEnd(false);
    fightSceneRef.current?.setTimeMs(clamped);
  }, [stopAudioImmediate]);

  const handleStepBeat = useCallback((delta: -1 | 1): void => {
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
    setPlaying(false);
    handleScrub(playbackRef.current?.duration_ms ?? 0);
    setAutopsyDismissedAtEnd(false);
    setAutopsyOpen(true);
  }, [handleScrub]);

  const handleRunNewDuel = useCallback(async (): Promise<void> => {
    const h = sessionRef.current;
    if (h === null) return;
    setTab("fight");
    setErrorMsg(null);
    setLoadingMsg("Running live practice duel...");
    try {
      const nextSeed = String(20261223 + seedSeq * 7919);
      setSeedSeq((s) => s + 1);
      const [liveFight, liveBoard] = await Promise.all([
        runPracticeFightLive(h.client, nextSeed),
        fetchFormationBoardLive(h.client, "default").catch(() => null),
      ]);
      stopAudioImmediate(true);
      if (sfxRef.current !== null) resetCombatAudioState(sfxRef.current, liveFight);
      lastAudioRowRef.current = -1;
      endSfxPlayedRef.current = false;
      getAudioRuntime().loader.preloadMany([
        "sfx/combat_start",
        "sfx/combat_hit",
        "sfx/combat_crit",
        "sfx/combat_win",
        "sfx/combat_loss",
      ]);
      setPlayback(liveFight);
      if (liveBoard !== null) setFormationView(liveBoard);
      fightSceneRef.current?.setPlayback(liveFight, h.vfxRecipes);
      tMsRef.current = 0;
      setTMs(0);
      setAutopsyOpen(false);
      setAutopsyDismissedAtEnd(false);
      setPlaying(true);
      playSfxIfUnmuted("combat_start");
      setLoadingMsg(null);
    } catch (err: unknown) {
      setErrorMsg(err instanceof Error ? err.message : String(err));
      setLoadingMsg(null);
    }
  }, [seedSeq, stopAudioImmediate]);

  useEffect(() => { fightSceneRef.current?.setReducedMotion(reducedMotion); }, [reducedMotion]);
  useEffect(() => { sfxRef.current?.setMuted(muted); }, [muted]);

  useEffect(() => {
    let last = performance.now();
    const timer = window.setInterval(() => {
      const now = performance.now();
      const dtSec = Math.min(0.1, Math.max(0.005, (now - last) / 1000));
      last = now;
      const pb = playbackRef.current;
      sfxRef.current?.step(dtSec);
      if (!playingRef.current || pb === null || tab !== "fight") return;
      const curMs = tMsRef.current;
      let paceMult = 1.0;
      if (autoPaceRef.current) {
        const hasPeak = pb.log_rows.some((r) => Math.abs(r.t_ms - curMs) <= 350 && (r.kind === "cull" || r.kind === "down" || (r.kind === "hit" && (r.values[6] ?? 0) >= 0.5)));
        const hasAction = pb.log_rows.some((r) => Math.abs(r.t_ms - curMs) <= 450 && (r.kind === "art" || r.kind === "hit" || r.kind === "soul"));
        paceMult = hasPeak ? 0.55 : hasAction ? 0.9 : 1.45;
      }
      const nextMs = Math.min(pb.duration_ms, curMs + dtSec * 1000 * speedRef.current * paceMult);
      if (nextMs !== curMs) {
        const mixer = sfxRef.current;
        const includeZero = curMs === 0 && lastAudioRowRef.current < 0;
        for (const row of pb.log_rows) {
          const inWindow = includeZero ? (row.t_ms >= 0 && row.t_ms <= nextMs) : (row.t_ms > curMs && row.t_ms <= nextMs);
          if (inWindow && row.index > lastAudioRowRef.current) {
            lastAudioRowRef.current = row.index;
            if (mixer !== null) dispatchCombatRowAudio(mixer, row, pb, playSfxIfUnmuted);
          }
        }
        tMsRef.current = nextMs;
        fightSceneRef.current?.setTimeMs(nextMs);
        setTMs(nextMs);
        if (nextMs >= pb.duration_ms) {
          setPlaying(false);
          if (!endSfxPlayedRef.current) {
            endSfxPlayedRef.current = true;
            playSfxIfUnmuted(pb.win_code === "A" ? "combat_win" : "combat_loss");
          }
        }
      }
    }, 33);
    return () => window.clearInterval(timer);
  }, [tab]);

  // Scoped playback keyboard shortcuts (`Space`, `1/2/3/4`, `L`) when mounted & not typing.
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      const activeEl = document.activeElement;
      const isRangeSlider = activeEl instanceof HTMLInputElement && activeEl.type === "range";
      if (tab !== "fight" || (!isRangeSlider && shouldSuppressHotkey(ev))) return;
      if (ev.key === " ") { ev.preventDefault(); handleTogglePlay(); }
      else if (ev.key === "1") handleSelectSpeed(0.5);
      else if (ev.key === "2") handleSelectSpeed(1);
      else if (ev.key === "3") handleSelectSpeed(2);
      else if (ev.key === "4") handleSelectSpeed(4);
      else if (ev.key === "l" || ev.key === "L") { ev.preventDefault(); setLogOpen((v) => !v); }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [handleSelectSpeed, handleTogglePlay, tab]);

  const frame: FightFrameState = useMemo(() => {
    const layout = fightSceneRef.current?.getLayoutParams();
    return evalFightFrame(playback, sessionRef.current?.vfxRecipes ?? null, tMs, { reducedMotion, ...layout });
  }, [playback, reducedMotion, tMs]);
  const trayA = useMemo(() => computeFighterTraySummary(playback, "A", tMs, frame.sideAHp, frame.sideAQi), [playback, tMs, frame.sideAHp, frame.sideAQi]);
  const trayB = useMemo(() => computeFighterTraySummary(playback, "B", tMs, frame.sideBHp, frame.sideBQi), [playback, tMs, frame.sideBHp, frame.sideBQi]);
  const formationA = useMemo(() => buildMiniFormationPreview(formationView, playback, "A"), [formationView, playback]);
  const formationB = useMemo(() => buildMiniFormationPreview(null, playback, "B"), [playback]);

  return (
    <section style={ROOT_STYLE} data-testid="fight-screen" aria-label="Fight Arena">
      <header style={DUEL_STRIP_STYLE}>
        <img src={COMBAT_JIAN_ICON} alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
        <span style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-text)", whiteSpace: "nowrap" }}>
          Practice fight (a preview: nothing changes)
        </span>
        <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums" }}>
          {((playback?.duration_ms ?? 0) / 1000).toFixed(1)} s
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", padding: "1px 6px", borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-recess)", color: "var(--ttd-parchment)" }}>
          {isEnded ? "Ended" : playing ? "Playing" : "Paused"}
        </span>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${tab === "formation" ? "ttd-btn-active" : ""}`}
          style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => { playUiCue("tab_switch"); setTab((cur) => (cur === "fight" ? "formation" : "fight")); }}
          data-testid="btn-tab-formation"
        >
          {tab === "formation" ? "Diagram: Editor" : "Diagram: On"}
        </button>
        {tab === "formation" && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
            onClick={() => { playUiCue("tab_switch"); setTab("fight"); }}
            data-testid="btn-tab-fight"
          >
            Back to Fight Replay
          </button>
        )}
        <span style={{ marginLeft: "auto", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: isEnded ? "var(--ttd-brass-bright)" : "var(--ttd-bone-muted)", whiteSpace: "nowrap" }}>
          {isEnded ? verdict.headline : `${playback?.side_a.name ?? "Fighter A"} vs ${playback?.side_b.name ?? "Fighter B"}`}
        </span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          disabled={sessionRef.current === null || loadingMsg !== null}
          onClick={() => void handleRunNewDuel()}
          data-testid="btn-run-practice-fight"
        >
          New Practice Duel
        </button>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${showVerdict ? "ttd-btn-active" : ""}`}
          style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => {
            if (showVerdict) { setAutopsyOpen(false); setAutopsyDismissedAtEnd(true); }
            else { setAutopsyOpen(true); setAutopsyDismissedAtEnd(false); }
          }}
          data-testid="btn-toggle-autopsy"
        >
          Autopsy
        </button>
      </header>

      {tab === "fight" && (
        <div style={VITALS_ROW_STYLE}>
          <FighterHeader side="A" name={playback?.side_a.name ?? "Fighter A"} realmIndex={playback?.side_a.realm_index ?? 0} element={playback?.side_a.element ?? "earth"} stance={frame.sideAStance} tray={trayA} isPlayer />
          <div style={VS_BADGE_STYLE}>VS</div>
          <FighterHeader side="B" name={playback?.side_b.name ?? "Fighter B"} realmIndex={playback?.side_b.realm_index ?? 0} element={playback?.side_b.element ?? "metal"} stance={frame.sideBStance} tray={trayB} />
        </div>
      )}

      <div style={STAGE_WRAP_STYLE}>
        <div ref={canvasSlotRef} style={{ position: "absolute", inset: 0 }} data-testid="fight-webgl-slot" />

        {tab === "fight" && (
          <>
            {frame.poseA.kind === "ko" && <div style={{ ...DEFEATED_STAMP_STYLE, left: `${(Math.min(0.88, Math.max(0.12, frame.sideAScreenX01)) * 100).toFixed(1)}%` }}>DEFEATED</div>}
            {frame.poseB.kind === "ko" && <div style={{ ...DEFEATED_STAMP_STYLE, left: `${(Math.min(0.88, Math.max(0.12, frame.sideBScreenX01)) * 100).toFixed(1)}%` }}>DEFEATED</div>}

            <div style={{ position: "absolute", inset: 0, pointerEvents: "none", zIndex: 14 }} aria-hidden="true">
              {frame.floatingNumbers.map((fn) => (
                <span
                  key={fn.id}
                  style={{
                    position: "absolute",
                    left: `${(Math.min(0.86, Math.max(0.14, fn.screenX01)) * 100).toFixed(1)}%`,
                    top: `${Math.min(72, Math.max(12, fn.screenY01 * 88))}%`,
                    transform: `translate(-50%, -50%) scale(${fn.scale * 1.15})`,
                    opacity: fn.opacity,
                    fontFamily: "var(--ttd-font-heading)",
                    fontWeight: 700,
                    fontSize: fn.kind === "ko" ? "var(--ttd-text-title)" : "var(--ttd-text-heading)",
                    color: fn.kind === "heal" ? "var(--ttd-jade)" : fn.kind === "evade" ? "var(--ttd-player-wood)" : fn.kind === "ward" || fn.kind === "status" ? "var(--ttd-amber-wood)" : "var(--ttd-cinnabar-light)",
                    textShadow: "0 2px 6px var(--ttd-recess), 0 0 2px var(--ttd-recess)",
                  }}
                >
                  {fn.kind === "damage" || fn.kind === "crit" ? `-${fn.text}` : fn.text}
                </span>
              ))}
            </div>

            {showVerdict && (
              <AutopsyPanel
                playback={playback}
                onClose={() => { setAutopsyOpen(false); setAutopsyDismissedAtEnd(true); }}
                onOpenFightLog={() => setLogOpen((v) => !v)}
                onBackToMap={handleBackToMap}
                onNewDuel={() => void handleRunNewDuel()}
              />
            )}

            {logOpen && (
              <FightLogDrawer playback={playback} tMs={tMs} onSeekMs={handleScrub} onClose={() => setLogOpen(false)} />
            )}
          </>
        )}

        {tab === "formation" && (
          <FormationBoard client={sessionRef.current?.client ?? null} onRunPractice={() => void handleRunNewDuel()} />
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

      {tab === "fight" && (
        <>
          <FightBottomTrays
            sideAName={playback?.side_a.name ?? "Fighter A"}
            sideBName={playback?.side_b.name ?? "Fighter B"}
            trayA={trayA}
            trayB={trayB}
            formationA={formationA}
            formationB={formationB}
            qiLowA={trayA.qiCur <= Math.max(1, Math.round(trayA.qiMax * 0.1))}
            qiLowB={trayB.qiCur <= Math.max(1, Math.round(trayB.qiMax * 0.1))}
            onOpenFormationEditor={() => setTab("formation")}
          />
          <PlaybackBar
            playing={playing} speed={speed} autoPace={autoPace} tMs={tMs}
            durationMs={playback?.duration_ms ?? 1000} reducedMotion={reducedMotion}
            muted={muted} logOpen={logOpen} flashesInWindow={frame.flashesInWindow}
            activeArchetype={frame.activeArchetype} onTogglePlay={handleTogglePlay}
            onSelectSpeed={handleSelectSpeed} onToggleAutoPace={() => setAutoPace((v) => !v)}
            onStepBeat={handleStepBeat} onScrub={handleScrub} onSkipToEnd={handleSkipToEnd}
            onToggleLog={() => setLogOpen((v) => !v)} onBackToMap={handleBackToMap}
            onToggleReducedMotion={() => setReducedMotion((v) => !v)} onToggleMute={() => setMuted((v) => !v)}
          />
        </>
      )}
    </section>
  );
}
