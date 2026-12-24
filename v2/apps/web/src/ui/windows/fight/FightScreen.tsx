/**
 * Full-screen Fight P4a Arena & Formation Board host.
 *
 * Mounts `FightScene` onto the single persistent `WebGLHost` singleton (`useWebGLHost()`),
 * drives live deterministic `RunPracticeFight` against Y200 `SimHost`, integrates
 * `CombatSfxMixer` (stopping & restoring duck within `<= 30 ms` on pause/seek),
 * and cleanly restores the campaign `MapScene` on unmount.
 */

import { useCallback, useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import { CombatSfxMixer } from "../../../audio/sfx_mixer.js";
import { FightScene, attachFightControls } from "../../../render/fight/fight_scene.js";
import {
  collectBeatTimestamps,
  evalFightFrame,
  type FightFrameState,
} from "../../../render/fight/vfx_timeline.js";
import { shouldSuppressHotkey } from "../../input/index.js";
import { useWebGLHost } from "../../shell/ShellWindowHosts.js";
import type { WindowRouteProps } from "../../shell/window_registry.js";
import { AutopsyPanel } from "./AutopsyPanel.js";
import { FormationBoard } from "./FormationBoard.js";
import {
  bootstrapFightSession,
  runPracticeFightLive,
  type FightSessionHandle,
} from "./game_data_loader.js";
import { PlaybackBar, type PlaybackSpeed } from "./PlaybackBar.js";

const ROOT_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: 55,
  display: "flex",
  flexDirection: "column",
  backgroundColor: "var(--ttd-rosewood)",
  color: "var(--ttd-bone)",
  fontFamily: "var(--ttd-font-body)",
};

const TOPBAR_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 8,
  padding: "6px 12px",
  backgroundColor: "var(--ttd-recess)",
  borderBottom: "1px solid var(--ttd-brass)",
  zIndex: 20,
};

const STAGE_WRAP_STYLE: CSSProperties = {
  flex: 1,
  position: "relative",
  overflow: "hidden",
};

const HUD_CARD_STYLE: CSSProperties = {
  position: "absolute",
  top: 10,
  width: 268,
  padding: "8px 10px",
  backgroundColor: "var(--ttd-recess-translucent)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  zIndex: 12,
  pointerEvents: "none",
};

function Bar({ ratio, fillVar, label }: { readonly ratio: number; readonly fillVar: string; readonly label: string }) {
  return (
    <div style={{ marginTop: 4 }}>
      <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
        <span>{label}</span>
        <span>{Math.round(ratio * 100)}%</span>
      </div>
      <div style={{ height: 7, borderRadius: 2, backgroundColor: "var(--ttd-tile-edge)", overflow: "hidden" }}>
        <div style={{ width: `${Math.round(Math.min(1, Math.max(0, ratio)) * 100)}%`, height: "100%", backgroundColor: fillVar }} />
      </div>
    </div>
  );
}

/** Fight P4a Arena + Formation Board Screen. */
export function FightScreen(_props: WindowRouteProps) {
  const webglHost = useWebGLHost();
  const canvasSlotRef = useRef<HTMLDivElement | null>(null);
  const fightSceneRef = useRef<FightScene | null>(null);
  const sfxRef = useRef<CombatSfxMixer | null>(null);
  const sessionRef = useRef<FightSessionHandle | null>(null);
  const lastAudioRowRef = useRef(-1);
  const tMsRef = useRef(0);
  const playingRef = useRef(true);
  const speedRef = useRef<PlaybackSpeed>(1);
  const playbackRef = useRef<FightPlaybackView | null>(null);

  const [tab, setTab] = useState<"fight" | "formation">("fight");
  const [autopsyOpen, setAutopsyOpen] = useState(false);
  const [loadingMsg, setLoadingMsg] = useState<string | null>("Bootstrapping live SimHost...");
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [playback, setPlayback] = useState<FightPlaybackView | null>(null);
  const [tMs, setTMs] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [speed, setSpeed] = useState<PlaybackSpeed>(1);
  const [reducedMotion, setReducedMotion] = useState(false);
  const [muted, setMuted] = useState(false);
  const [seedSeq, setSeedSeq] = useState(1);

  const beats = useMemo(() => collectBeatTimestamps(playback), [playback]);

  useEffect(() => { playingRef.current = playing; }, [playing]);
  useEffect(() => { speedRef.current = speed; }, [speed]);
  useEffect(() => { playbackRef.current = playback; }, [playback]);

  // Mount `FightScene` onto the single shared persistent `WebGLHost` (zero extra WebGL contexts).
  useEffect(() => {
    const slot = canvasSlotRef.current;
    if (webglHost === null || slot === null) {
      return undefined;
    }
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
      if (mapStage !== null) {
        webglHost.attach(mapStage);
      }
      const win = window as { __ttdMapControls?: { mountMap: () => unknown } };
      win.__ttdMapControls?.mountMap();
    };
  }, [webglHost]);

  // Keep canvas visibility aligned with active tab.
  useEffect(() => {
    if (webglHost === null || canvasSlotRef.current === null || tab !== "fight") {
      return;
    }
    webglHost.attach(canvasSlotRef.current);
  }, [tab, webglHost]);

  // Bootstrap real live Y200 `SimHost` WASM worker + `vfx_recipes.json` + `sfx_recipes.json`.
  useEffect(() => {
    let cancelled = false;
    void bootstrapFightSession((msg) => {
      if (!cancelled) setLoadingMsg(msg);
    })
      .then(async (handle) => {
        if (cancelled) {
          await handle.dispose();
          return;
        }
        sessionRef.current = handle;
        sfxRef.current = new CombatSfxMixer({ recipes: handle.sfxRecipes });
        setLoadingMsg("Running live practice duel...");
        const liveFight = await runPracticeFightLive(handle.client, "20261223");
        if (cancelled) return;
        setPlayback(liveFight);
        fightSceneRef.current?.setPlayback(liveFight, handle.vfxRecipes);
        tMsRef.current = Math.min(liveFight.duration_ms, 850);
        setTMs(tMsRef.current);
        fightSceneRef.current?.setTimeMs(tMsRef.current);
        setLoadingMsg(null);
      })
      .catch((err: unknown) => {
        if (!cancelled) {
          setErrorMsg(err instanceof Error ? err.message : String(err));
          setLoadingMsg(null);
        }
      });

    return () => {
      cancelled = true;
      sfxRef.current?.stopAll();
      sfxRef.current = null;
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

  const handleTogglePlay = useCallback((): void => {
    setPlaying((prev) => {
      const next = !prev;
      if (!next) {
        stopAudioImmediate(false);
      } else if (tMsRef.current >= (playbackRef.current?.duration_ms ?? 1)) {
        tMsRef.current = 0;
        lastAudioRowRef.current = -1;
        setTMs(0);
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
    lastAudioRowRef.current = -1;
    tMsRef.current = clamped;
    setTMs(clamped);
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
      for (const b of beats) {
        if (b < cur - 5) prev = b;
      }
      handleScrub(prev);
    }
  }, [beats, handleScrub, stopAudioImmediate]);

  const handleSkipToEnd = useCallback((): void => {
    setPlaying(false);
    handleScrub(playbackRef.current?.duration_ms ?? 0);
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
      const liveFight = await runPracticeFightLive(h.client, nextSeed);
      stopAudioImmediate(true);
      lastAudioRowRef.current = -1;
      setPlayback(liveFight);
      fightSceneRef.current?.setPlayback(liveFight, h.vfxRecipes);
      tMsRef.current = 0;
      setTMs(0);
      setPlaying(true);
      setLoadingMsg(null);
    } catch (err: unknown) {
      setErrorMsg(err instanceof Error ? err.message : String(err));
      setLoadingMsg(null);
    }
  }, [seedSeq, stopAudioImmediate]);

  useEffect(() => {
    fightSceneRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  useEffect(() => {
    sfxRef.current?.setMuted(muted);
  }, [muted]);

  // Deterministic playback clock advancing `FightScene` + `CombatSfxMixer`.
  useEffect(() => {
    let last = performance.now();
    const timer = window.setInterval(() => {
      const now = performance.now();
      const dtSec = Math.min(0.1, Math.max(0.005, (now - last) / 1000));
      last = now;
      const pb = playbackRef.current;
      sfxRef.current?.step(dtSec);
      if (!playingRef.current || pb === null || tab !== "fight") return;
      const nextMs = Math.min(pb.duration_ms, tMsRef.current + dtSec * 1000 * speedRef.current);
      if (nextMs !== tMsRef.current) {
        for (const row of pb.log_rows) {
          if (row.t_ms > tMsRef.current && row.t_ms <= nextMs && row.index > lastAudioRowRef.current && row.kind === "art") {
            lastAudioRowRef.current = row.index;
            sfxRef.current?.playArt(row.name, { tier: 1 });
          }
        }
        tMsRef.current = nextMs;
        fightSceneRef.current?.setTimeMs(nextMs);
        setTMs(nextMs);
        if (nextMs >= pb.duration_ms) {
          setPlaying(false);
        }
      }
    }, 33);
    return () => window.clearInterval(timer);
  }, [tab]);

  // Scoped playback keyboard shortcuts (`Space`, `1/2/3/4`) when mounted & not typing.
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      const activeEl = document.activeElement;
      const isRangeSlider = activeEl instanceof HTMLInputElement && activeEl.type === "range";
      if (tab !== "fight" || (!isRangeSlider && shouldSuppressHotkey(ev))) return;
      if (ev.key === " ") {
        ev.preventDefault();
        handleTogglePlay();
      } else if (ev.key === "1") handleSelectSpeed(0.5);
      else if (ev.key === "2") handleSelectSpeed(1);
      else if (ev.key === "3") handleSelectSpeed(2);
      else if (ev.key === "4") handleSelectSpeed(4);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [handleSelectSpeed, handleTogglePlay, tab]);

  const frame: FightFrameState = useMemo(
    () =>
      evalFightFrame(playback, sessionRef.current?.vfxRecipes ?? null, tMs, {
        reducedMotion,
      }),
    [playback, reducedMotion, tMs],
  );

  const handleCloseScreen = (): void => {
    stopAudioImmediate(false);
    const closeBtn = document.querySelector<HTMLButtonElement>('[data-testid="btn-window-close"]');
    closeBtn?.click();
  };

  return (
    <section style={ROOT_STYLE} data-testid="fight-screen" aria-label="Fight Arena">
      <header style={TOPBAR_STYLE}>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={handleCloseScreen} data-testid="btn-fight-back">
          ← Back
        </button>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)", fontSize: "var(--ttd-text-heading)" }}>
          Duel Scroll
        </strong>

        <div style={{ display: "flex", gap: 4, marginLeft: 12 }}>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${tab === "fight" ? "ttd-btn-active" : ""}`}
            onClick={() => setTab("fight")}
            data-testid="btn-tab-fight"
          >
            Fight Replay
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${tab === "formation" ? "ttd-btn-active" : ""}`}
            onClick={() => setTab("formation")}
            data-testid="btn-tab-formation"
          >
            Formation Board
          </button>
        </div>

        <div style={{ marginLeft: "auto", display: "flex", gap: 6, alignItems: "center" }}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={sessionRef.current === null || loadingMsg !== null}
            onClick={() => void handleRunNewDuel()}
            data-testid="btn-run-practice-fight"
          >
            New Practice Duel
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${autopsyOpen ? "ttd-btn-active" : ""}`}
            onClick={() => setAutopsyOpen((v) => !v)}
            data-testid="btn-toggle-autopsy"
          >
            Autopsy
          </button>
        </div>
      </header>

      <div style={STAGE_WRAP_STYLE}>
        <div ref={canvasSlotRef} style={{ position: "absolute", inset: 0 }} data-testid="fight-webgl-slot" />

        {tab === "fight" && (
          <>
            {/* Side A HUD Card */}
            <div style={{ ...HUD_CARD_STYLE, left: 12 }} data-testid="fight-hud-a">
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <strong style={{ color: "var(--ttd-parchment)", fontSize: "var(--ttd-text-small)" }}>
                  {playback?.side_a.name ?? "Fighter A"}
                </strong>
                <span style={{ fontSize: "var(--ttd-text-xs)", padding: "1px 5px", border: "1px solid var(--ttd-brass)", borderRadius: 2, color: "var(--ttd-amber-wood)", textTransform: "uppercase" }} data-testid="fight-stance-a">
                  {frame.sideAStance}
                </span>
              </div>
              <Bar ratio={frame.sideAHp} fillVar="var(--ttd-cinnabar-light)" label="HP" />
              <Bar ratio={frame.sideAQi} fillVar="var(--ttd-player-wood)" label="Qi" />
            </div>

            {/* Side B HUD Card */}
            <div style={{ ...HUD_CARD_STYLE, right: 12 }} data-testid="fight-hud-b">
              <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <strong style={{ color: "var(--ttd-parchment)", fontSize: "var(--ttd-text-small)" }}>
                  {playback?.side_b.name ?? "Fighter B"}
                </strong>
                <span style={{ fontSize: "var(--ttd-text-xs)", padding: "1px 5px", border: "1px solid var(--ttd-brass)", borderRadius: 2, color: "var(--ttd-amber-wood)", textTransform: "uppercase" }} data-testid="fight-stance-b">
                  {frame.sideBStance}
                </span>
              </div>
              <Bar ratio={frame.sideBHp} fillVar="var(--ttd-foe-wood)" label="HP" />
              <Bar ratio={frame.sideBQi} fillVar="var(--ttd-jade)" label="Qi" />
            </div>

            {/* Projected floating damage numbers */}
            <div style={{ position: "absolute", inset: 0, pointerEvents: "none", zIndex: 14 }} aria-hidden="true">
              {frame.floatingNumbers.map((fn) => (
                <span
                  key={fn.id}
                  style={{
                    position: "absolute",
                    left: `${fn.screenX01 * 100}%`,
                    top: `${fn.screenY01 * 100}%`,
                    transform: `translate(-50%, -50%) scale(${fn.scale})`,
                    opacity: fn.opacity,
                    fontFamily: "var(--ttd-font-heading)",
                    fontWeight: 700,
                    fontSize: fn.kind === "ko" ? "var(--ttd-text-title)" : "var(--ttd-text-heading)",
                    color: fn.kind === "heal" ? "var(--ttd-jade)" : fn.kind === "evade" ? "var(--ttd-player-wood)" : "var(--ttd-parchment)",
                    textShadow: "0 2px 6px var(--ttd-recess)",
                  }}
                >
                  {fn.text}
                </span>
              ))}
            </div>

            {autopsyOpen && <AutopsyPanel playback={playback} onClose={() => setAutopsyOpen(false)} />}
          </>
        )}

        {tab === "formation" && (
          <FormationBoard
            client={sessionRef.current?.client ?? null}
            onRunPractice={() => void handleRunNewDuel()}
          />
        )}

        {loadingMsg !== null && (
          <div
            style={{
              position: "absolute",
              inset: 0,
              backgroundColor: "var(--ttd-backdrop)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              zIndex: 30,
              color: "var(--ttd-parchment)",
              fontSize: "var(--ttd-text-large)",
            }}
            data-testid="fight-loading"
          >
            {loadingMsg}
          </div>
        )}

        {errorMsg !== null && (
          <div
            role="alert"
            style={{
              position: "absolute",
              top: 12,
              left: "50%",
              transform: "translateX(-50%)",
              padding: "6px 12px",
              backgroundColor: "var(--ttd-cinnabar)",
              border: "1px solid var(--ttd-cinnabar-light)",
              borderRadius: 4,
              zIndex: 32,
            }}
            data-testid="fight-error"
          >
            {errorMsg}
          </div>
        )}
      </div>

      {tab === "fight" && (
        <PlaybackBar
          playing={playing}
          speed={speed}
          tMs={tMs}
          durationMs={playback?.duration_ms ?? 1000}
          reducedMotion={reducedMotion}
          muted={muted}
          flashesInWindow={frame.flashesInWindow}
          activeArchetype={frame.activeArchetype}
          onTogglePlay={handleTogglePlay}
          onSelectSpeed={handleSelectSpeed}
          onStepBeat={handleStepBeat}
          onScrub={handleScrub}
          onSkipToEnd={handleSkipToEnd}
          onToggleReducedMotion={() => setReducedMotion((v) => !v)}
          onToggleMute={() => setMuted((v) => !v)}
        />
      )}
    </section>
  );
}
