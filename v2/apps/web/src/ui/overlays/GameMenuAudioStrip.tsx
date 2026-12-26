/**
 * Quick audio mixer + observer toggle strip extracted from `GameMenuOverlay.tsx`.
 * Named exports only so `overlay_registry.ts` skips this module.
 * Implements optimistic slider state, merged 150ms debounced patches, and unmount flush (`RC08-P1-14`).
 */

import { useEffect, useRef, useState } from "react";
import type { SettingsPatch, SettingsView } from "@ttd/bridge-types";
import { getAudioRuntime, playUiCue } from "../../audio/index.js";
import { mergeSettingsPatch } from "../shell/shared_session.js";
import { partialSettingsPatch } from "../settings/settings_helpers.js";
import { SECTION_STYLE, dispatchWindowCommand, formatUserCommandError, uiText, type UiLang } from "../components/index.js";

export interface GameMenuAudioStripProps {
  readonly lang: UiLang;
  readonly settings: SettingsView | null;
  readonly obsActive: boolean;
  readonly hasWorld?: boolean;
  readonly busy: boolean;
  readonly onToggleObserver: () => void;
}

/** Optimistic merged-debounce 5-bus audio mixer & Observer toggle strip inside `GameMenuOverlay`. */
export function GameMenuAudioStrip({
  lang,
  settings,
  obsActive,
  hasWorld = true,
  busy,
  onToggleObserver,
}: GameMenuAudioStripProps) {
  const [localMute, setLocalMute] = useState<boolean>(settings?.audio_mute ?? false);
  const [localMaster, setLocalMaster] = useState<number>(settings?.audio_master ?? 80);
  const [localMusic, setLocalMusic] = useState<number>(settings?.audio_music ?? 80);
  const [localAmbience, setLocalAmbience] = useState<number>(settings?.audio_ambience ?? 80);
  const [localSfx, setLocalSfx] = useState<number>(settings?.audio_sfx ?? 80);
  const [localUi, setLocalUi] = useState<number>(settings?.audio_ui ?? 80);
  const pendingPatchRef = useRef<SettingsPatch | null>(null);
  const inFlightCountRef = useRef(0);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const lastTickRef = useRef(0);
  const langRef = useRef(lang);
  langRef.current = lang;

  useEffect(() => {
    if (settings === null || pendingPatchRef.current !== null || inFlightCountRef.current > 0) return;
    setLocalMute(settings.audio_mute);
    setLocalMaster(settings.audio_master);
    setLocalMusic(settings.audio_music);
    setLocalAmbience(settings.audio_ambience);
    setLocalSfx(settings.audio_sfx);
    setLocalUi(settings.audio_ui);
  }, [settings]);

  const settingsRef = useRef(settings);
  settingsRef.current = settings;
  const mountedRef = useRef(true);
  useEffect(() => () => { mountedRef.current = false; }, []);

  const flushPending = (): void => {
    if (timerRef.current !== null) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    const patch = pendingPatchRef.current;
    if (patch !== null) {
      pendingPatchRef.current = null;
      inFlightCountRef.current += 1;
      void dispatchWindowCommand({ kind: "update_settings", settings: patch }).then((res) => {
        if (!res.ok) {
          const fallback = settingsRef.current;
          if (fallback !== null) {
            const rt = getAudioRuntime();
            rt.engine.setMasterMute(fallback.audio_mute);
            rt.engine.setBusVolumePct("Master", fallback.audio_master);
            rt.engine.setBusVolumePct("Music", fallback.audio_music);
            rt.engine.setBusVolumePct("Ambience", fallback.audio_ambience);
            rt.engine.setBusVolumePct("SFX", fallback.audio_sfx);
            rt.engine.setBusVolumePct("UI", fallback.audio_ui);
            if (mountedRef.current) {
              setLocalMute(fallback.audio_mute);
              setLocalMaster(fallback.audio_master);
              setLocalMusic(fallback.audio_music);
              setLocalAmbience(fallback.audio_ambience);
              setLocalSfx(fallback.audio_sfx);
              setLocalUi(fallback.audio_ui);
            }
          }
          if (typeof window !== "undefined") {
            window.dispatchEvent(
              new CustomEvent("ttd:toast", {
                detail: { kind: "warning", title: formatUserCommandError(res, langRef.current) },
              }),
            );
          }
        }
      }).finally(() => {
        inFlightCountRef.current = Math.max(0, inFlightCountRef.current - 1);
      });
    }
  };

  useEffect(() => () => flushPending(), []);

  const scheduleAudio = (overrides: Partial<SettingsPatch>, isSlider = false): void => {
    const rt = getAudioRuntime();
    if (overrides.audio_mute !== null && overrides.audio_mute !== undefined) {
      setLocalMute(overrides.audio_mute);
      rt.engine.setMasterMute(overrides.audio_mute);
    }
    if (overrides.audio_master !== null && overrides.audio_master !== undefined) {
      setLocalMaster(overrides.audio_master);
      rt.engine.setBusVolumePct("Master", overrides.audio_master);
    }
    if (overrides.audio_music !== null && overrides.audio_music !== undefined) {
      setLocalMusic(overrides.audio_music);
      rt.engine.setBusVolumePct("Music", overrides.audio_music);
    }
    if (overrides.audio_ambience !== null && overrides.audio_ambience !== undefined) {
      setLocalAmbience(overrides.audio_ambience);
      rt.engine.setBusVolumePct("Ambience", overrides.audio_ambience);
    }
    if (overrides.audio_sfx !== null && overrides.audio_sfx !== undefined) {
      setLocalSfx(overrides.audio_sfx);
      rt.engine.setBusVolumePct("SFX", overrides.audio_sfx);
    }
    if (overrides.audio_ui !== null && overrides.audio_ui !== undefined) {
      setLocalUi(overrides.audio_ui);
      rt.engine.setBusVolumePct("UI", overrides.audio_ui);
    }
    if (isSlider) {
      const now = performance.now();
      if (now - lastTickRef.current >= 90) {
        lastTickRef.current = now;
        playUiCue("slider_tick");
      }
    }
    pendingPatchRef.current = mergeSettingsPatch(pendingPatchRef.current, partialSettingsPatch(overrides));
    if (timerRef.current !== null) clearTimeout(timerRef.current);
    timerRef.current = setTimeout(flushPending, 150);
  };

  return (
    <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${obsActive ? "ttd-btn-active" : ""}`}
          disabled={busy || !hasWorld}
          style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
          onClick={onToggleObserver}
        >
          <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={15} height={15} />
          {obsActive ? uiText(lang, "Observer: ON", "Quan Sát: BẬT", "观想：开") : uiText(lang, "Observer: OFF", "Quan Sát: TẮT", "观想：关")}
        </button>
        <button
          type="button"
          disabled={busy}
          className={`ttd-btn ttd-btn-compact ${localMute ? "ttd-btn-commit" : ""}`}
          onClick={() => scheduleAudio({ audio_mute: !localMute })}
        >
          {localMute ? uiText(lang, "Unmute Audio", "Bật Âm Thanh", "取消静音") : uiText(lang, "Mute Audio", "Tắt Âm Thanh", "静音")}
        </button>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          <img src="/assets/icons/ui/badge_lock_brass.png" alt="" width={14} height={14} />
          {uiText(lang, "Ironman-safe slots", "Ô lưu an toàn", "安全存档槽")}
        </span>
      </div>
      {settings !== null && (
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(150px, 1fr))", gap: 8, fontSize: "var(--ttd-text-xs)" }}>
          {([
            ["master", uiText(lang, "Master", "Tổng", "主音量"), localMaster, (v: number) => scheduleAudio({ audio_master: v }, true)],
            ["music", uiText(lang, "Music", "Nhạc", "音乐"), localMusic, (v: number) => scheduleAudio({ audio_music: v }, true)],
            ["ambience", uiText(lang, "Ambience", "Môi trường", "环境"), localAmbience, (v: number) => scheduleAudio({ audio_ambience: v }, true)],
            ["sfx", uiText(lang, "SFX", "Hiệu ứng", "音效"), localSfx, (v: number) => scheduleAudio({ audio_sfx: v }, true)],
            ["ui", uiText(lang, "UI", "Giao diện", "界面"), localUi, (v: number) => scheduleAudio({ audio_ui: v }, true)],
          ] as const).map(([busId, label, val, onChange]) => (
            <label key={busId} style={{ display: "flex", alignItems: "center", gap: 4 }}>
              <span style={{ minWidth: 50, color: "var(--ttd-ink-dark)", fontWeight: 600 }}>{label}</span>
              <input
                type="range"
                min={0}
                max={100}
                disabled={busy}
                value={val}
                style={{ flex: 1, minWidth: 0 }}
                onChange={(ev) => onChange(Number(ev.currentTarget.value))}
              />
            </label>
          ))}
        </div>
      )}
    </section>
  );
}
