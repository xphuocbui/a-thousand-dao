/** Settings rows for how far music dips under combat and event sounds (saved per machine). */

import { useEffect, useRef, useState } from "react";
import {
  applyAudioDucking,
  audioDuckingResetCount,
  readAudioDuckingPrefs,
  saveAudioDuckingPrefs,
  type AudioDuckingPrefs,
} from "../../audio/audio_ducking.js";
import type { AudioBusEngine } from "../../audio/audio_engine.js";
import { SettingsSliderRow, SettingsSwitchRow } from "./SettingsControls.js";

export interface SettingsAudioDuckingRowsProps {
  readonly engine: AudioBusEngine;
  readonly tx: (en: string, vi: string, zh: string) => string;
  readonly onOff: (value: boolean) => string;
  readonly disabled?: boolean;
  /** Bump after `resetAudioDuckingPrefs` to re-read the rows. Not a `key`: a remount would save the old drag. */
  readonly resetVersion?: number;
}

export function SettingsAudioDuckingRows({
  engine, tx, onOff, disabled = false, resetVersion = 0,
}: SettingsAudioDuckingRowsProps) {
  const [saved, setSaved] = useState<AudioDuckingPrefs>(readAudioDuckingPrefs);
  const [draftPct, setDraftPct] = useState<number | null>(null);
  const label = tx("Lower music under combat and events", "Giảm nhạc khi giao chiến và sự kiện", "战斗与事件时压低音乐");
  const strength = draftPct ?? saved.strengthPct;
  const engineRef = useRef(engine);
  engineRef.current = engine;
  const savedRef = useRef(saved);
  /** The drag not saved yet, with the reset count it started under. */
  const draftRef = useRef<{ readonly pct: number; readonly resetCount: number } | null>(null);
  const commit = (next: AudioDuckingPrefs): void => {
    const prev = savedRef.current;
    const unchanged = draftRef.current === null && next.enabled === prev.enabled && next.strengthPct === prev.strengthPct;
    draftRef.current = null;
    if (unchanged) return; // A plain blur of the slider.
    savedRef.current = next;
    setDraftPct(null);
    saveAudioDuckingPrefs(engine, next);
    setSaved(next);
  };
  const drag = (pct: number): void => {
    draftRef.current = { pct, resetCount: audioDuckingResetCount() };
    setDraftPct(pct);
    applyAudioDucking(engine, { enabled: true, strengthPct: pct });
  };

  const seenResetRef = useRef(resetVersion);
  useEffect(() => {
    if (seenResetRef.current === resetVersion) return;
    seenResetRef.current = resetVersion;
    draftRef.current = null;
    savedRef.current = readAudioDuckingPrefs();
    setDraftPct(null);
    setSaved(savedRef.current);
  }, [resetVersion]);

  // Closing or filtering Settings mid-drag keeps the level being heard, unless a reset replaced it.
  useEffect(() => () => {
    const draft = draftRef.current;
    if (draft === null || !savedRef.current.enabled || draft.resetCount !== audioDuckingResetCount()) return;
    saveAudioDuckingPrefs(engineRef.current, { enabled: true, strengthPct: draft.pct });
  }, []);

  return (
    <>
      <SettingsSwitchRow
        label={label}
        checked={saved.enabled}
        disabled={disabled}
        stateLabel={onOff(saved.enabled)}
        testId="btn-settings-ducking"
        ariaLabel={label}
        onChange={(enabled) => commit({ ...saved, enabled })}
      />
      {saved.enabled && (
        <SettingsSliderRow
          label={tx("Lowering strength", "Mức giảm nhạc", "压低强度")}
          value={strength}
          min={0}
          max={100}
          step={5}
          displayText={`${strength}%`}
          disabled={disabled}
          testId="slider-audio-ducking"
          onChange={drag}
          onCommit={(pct) => commit({ enabled: true, strengthPct: pct })}
        />
      )}
    </>
  );
}
