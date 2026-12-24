/**
 * Rosewood Settings modal wired to live `AudioBusEngine`, `L10nStore`, `TooltipChain`,
 * `MapScene` accessibility toggles, and Rust `Command::UpdateSettings`.
 *
 * Uses `<UncontrolledTextInput>` for the Vietnamese-IME-safe section filter box.
 */

import { useState, type CSSProperties } from "react";
import type { SettingsPatch, SettingsView } from "@ttd/bridge-types";
import { BUS_NAMES, type AudioBusEngine, type BusName } from "../../audio/index.js";
import { PSEUDO_LOCALE, type L10nStore } from "../../l10n/index.js";
import { UncontrolledTextInput } from "../input/index.js";

export interface SettingsModalProps {
  readonly open: boolean;
  readonly settings: SettingsView;
  readonly audioEngine: AudioBusEngine;
  readonly l10n: L10nStore;
  readonly busy: boolean;
  readonly onPatchSettings: (patch: SettingsPatch) => void;
  readonly onClose: () => void;
}

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  zIndex: 80,
};

const MODAL_STYLE: CSSProperties = {
  width: 540,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 48px)",
  display: "flex",
  flexDirection: "column",
  padding: "14px 16px",
  overflowY: "auto",
};

const SECTION_STYLE: CSSProperties = {
  marginTop: 12,
  paddingTop: 10,
  borderTop: "1px solid var(--ttd-gilt)",
};

const SECTION_TITLE_STYLE: CSSProperties = {
  margin: "0 0 8px 0",
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-large)",
  color: "var(--ttd-brass)",
};

const ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 10,
  marginBottom: 6,
  fontSize: "var(--ttd-text-compact)",
};

const LOCALE_OPTIONS: ReadonlyArray<{ readonly code: string; readonly label: string; readonly beta?: boolean }> = [
  { code: "en", label: "English" },
  { code: "vi", label: "Tiếng Việt" },
  { code: "zh_CN", label: "简体中文", beta: true },
  { code: PSEUDO_LOCALE, label: "en_PSEUDO (QA)" },
];

const LOCK_MODES: readonly string[] = ["timer", "middle", "click"];

function busValue(settings: SettingsView, bus: BusName): number {
  switch (bus) {
    case "Master":
      return settings.audio_master;
    case "Music":
      return settings.audio_music;
    case "Ambience":
      return settings.audio_ambience;
    case "SFX":
      return settings.audio_sfx;
    case "UI":
      return settings.audio_ui;
  }
}

function busPatch(bus: BusName, pct: number): SettingsPatch {
  const clamped = Math.round(Math.min(100, Math.max(0, pct)));
  const empty: SettingsPatch = {
    locale: null,
    audio_mute: null,
    audio_master: null,
    audio_music: null,
    audio_ambience: null,
    audio_sfx: null,
    audio_ui: null,
    tooltip_delay: null,
    tooltip_lock_delay: null,
    tooltip_close_grace: null,
    tooltip_warm_window: null,
    tooltip_depth_max: null,
    tooltip_lock: null,
    reduced_motion: null,
    colorblind: null,
    fighter_style: null,
  };
  switch (bus) {
    case "Master":
      return { ...empty, audio_master: clamped };
    case "Music":
      return { ...empty, audio_music: clamped };
    case "Ambience":
      return { ...empty, audio_ambience: clamped };
    case "SFX":
      return { ...empty, audio_sfx: clamped };
    case "UI":
      return { ...empty, audio_ui: clamped };
  }
}

function partialPatch(overrides: Partial<SettingsPatch>): SettingsPatch {
  return {
    locale: null,
    audio_mute: null,
    audio_master: null,
    audio_music: null,
    audio_ambience: null,
    audio_sfx: null,
    audio_ui: null,
    tooltip_delay: null,
    tooltip_lock_delay: null,
    tooltip_close_grace: null,
    tooltip_warm_window: null,
    tooltip_depth_max: null,
    tooltip_lock: null,
    reduced_motion: null,
    colorblind: null,
    fighter_style: null,
    ...overrides,
  };
}

function label(l10n: L10nStore, key: string, fallback: string): string {
  const out = l10n.t(key);
  return out.startsWith("[MISSING:") ? fallback : out;
}

/** Accessible settings dialog syncing Audio, Locale, Tooltips, and Accessibility live. */
export function SettingsModal({
  open,
  settings,
  audioEngine,
  l10n,
  busy,
  onPatchSettings,
  onClose,
}: SettingsModalProps) {
  const [filterFolded, setFilterFolded] = useState("");

  if (!open) {
    return null;
  }

  const matches = (keywords: string): boolean =>
    filterFolded.length === 0 || keywords.includes(filterFolded);

  const toggleLockMode = (mode: string): void => {
    const has = settings.tooltip_lock.includes(mode);
    const next = has
      ? settings.tooltip_lock.filter((m) => m !== mode)
      : [...settings.tooltip_lock, mode];
    onPatchSettings(partialPatch({ tooltip_lock: next }));
  };

  return (
    <div
      style={BACKDROP_STYLE}
      role="presentation"
      onClick={onClose}
      data-testid="settings-backdrop"
    >
      <div
        className="ttd-panel"
        style={MODAL_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={label(l10n, "ui.settings.locale", "Settings")}
        data-testid="settings-modal"
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-heading)",
              color: "var(--ttd-brass)",
            }}
          >
            Settings
          </h2>
          <UncontrolledTextInput
            type="search"
            placeholder={label(l10n, "ui.common.filter", "Filter settings...")}
            ariaLabel="Filter settings"
            onDebouncedChange={(_raw, folded) => setFilterFolded(folded)}
          />
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={onClose}
            data-testid="btn-close-settings"
          >
            {label(l10n, "ui.common.close", "Close")}
          </button>
        </div>

        {matches("language locale english vietnamese chinese pseudo") && (
          <section style={SECTION_STYLE} aria-label="Language Settings">
            <h3 style={SECTION_TITLE_STYLE}>{label(l10n, "ui.settings.locale", "Language")}</h3>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
              {LOCALE_OPTIONS.map((opt) => {
                const active = settings.locale === opt.code;
                return (
                  <button
                    key={opt.code}
                    type="button"
                    disabled={busy}
                    className={`ttd-btn ttd-btn-compact ${active ? "ttd-btn-active" : ""}`}
                    data-testid={`btn-locale-${opt.code}`}
                    onClick={() => onPatchSettings(partialPatch({ locale: opt.code }))}
                  >
                    {opt.label}
                    {opt.beta === true && (
                      <span style={{ marginLeft: 4, color: "var(--ttd-cinnabar-light)", fontSize: "var(--ttd-text-xs)" }}>
                        Beta
                      </span>
                    )}
                  </button>
                );
              })}
            </div>
          </section>
        )}

        {matches("audio sound volume mute master music ambience sfx ui") && (
          <section style={SECTION_STYLE} aria-label="Audio Settings">
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 6 }}>
              <h3 style={{ ...SECTION_TITLE_STYLE, margin: 0 }}>Audio (5-Bus Mixer)</h3>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${settings.audio_mute ? "ttd-btn-commit" : ""}`}
                data-testid="btn-settings-mute"
                onClick={() => {
                  const nextMute = !settings.audio_mute;
                  audioEngine.setMasterMute(nextMute);
                  onPatchSettings(partialPatch({ audio_mute: nextMute }));
                }}
              >
                {settings.audio_mute ? "Muted" : "Mute All"}
              </button>
            </div>
            {BUS_NAMES.map((bus) => {
              const val = busValue(settings, bus);
              return (
                <label key={bus} style={ROW_STYLE}>
                  <span style={{ width: 92 }}>{bus}</span>
                  <input
                    type="range"
                    min={0}
                    max={100}
                    step={1}
                    value={val}
                    style={{ flex: 1 }}
                    data-testid={`slider-audio-${bus.toLowerCase()}`}
                    onChange={(ev) => {
                      const pct = Number(ev.target.value);
                      audioEngine.setBusVolumePct(bus, pct);
                      onPatchSettings(busPatch(bus, pct));
                    }}
                  />
                  <span style={{ width: 38, textAlign: "right", fontVariantNumeric: "tabular-nums", color: "var(--ttd-amber-wood)" }}>
                    {val}%
                  </span>
                </label>
              );
            })}
          </section>
        )}

        {matches("tooltip delay lock warm grace depth timer middle click") && (
          <section style={SECTION_STYLE} aria-label="Tooltip Settings">
            <h3 style={SECTION_TITLE_STYLE}>Tooltips (ADR-0005)</h3>
            <label style={ROW_STYLE}>
              <span style={{ width: 132 }}>Hover Delay</span>
              <input
                type="range"
                min={0}
                max={2}
                step={0.1}
                value={settings.tooltip_delay}
                style={{ flex: 1 }}
                data-testid="slider-tooltip-delay"
                onChange={(ev) =>
                  onPatchSettings(partialPatch({ tooltip_delay: Number(ev.target.value) }))
                }
              />
              <span style={{ width: 42, textAlign: "right", fontVariantNumeric: "tabular-nums" }}>
                {settings.tooltip_delay.toFixed(1)}s
              </span>
            </label>
            <label style={ROW_STYLE}>
              <span style={{ width: 132 }}>Lock Delay</span>
              <input
                type="range"
                min={0.5}
                max={3}
                step={0.1}
                value={settings.tooltip_lock_delay}
                style={{ flex: 1 }}
                data-testid="slider-tooltip-lock-delay"
                onChange={(ev) =>
                  onPatchSettings(partialPatch({ tooltip_lock_delay: Number(ev.target.value) }))
                }
              />
              <span style={{ width: 42, textAlign: "right", fontVariantNumeric: "tabular-nums" }}>
                {settings.tooltip_lock_delay.toFixed(1)}s
              </span>
            </label>
            <label style={ROW_STYLE}>
              <span style={{ width: 132 }}>Warm Window</span>
              <input
                type="range"
                min={0}
                max={2}
                step={0.1}
                value={settings.tooltip_warm_window}
                style={{ flex: 1 }}
                data-testid="slider-tooltip-warm"
                onChange={(ev) =>
                  onPatchSettings(partialPatch({ tooltip_warm_window: Number(ev.target.value) }))
                }
              />
              <span style={{ width: 42, textAlign: "right", fontVariantNumeric: "tabular-nums" }}>
                {settings.tooltip_warm_window.toFixed(1)}s
              </span>
            </label>
            <div style={{ ...ROW_STYLE, marginTop: 6 }}>
              <span>Lock Gestures</span>
              <div style={{ display: "flex", gap: 6 }}>
                {LOCK_MODES.map((mode) => (
                  <button
                    key={mode}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${settings.tooltip_lock.includes(mode) ? "ttd-btn-active" : ""}`}
                    onClick={() => toggleLockMode(mode)}
                  >
                    {mode}
                  </button>
                ))}
              </div>
            </div>
          </section>
        )}

        {matches("accessibility reduced motion colorblind fighter style chibi") && (
          <section style={SECTION_STYLE} aria-label="Accessibility and Display">
            <h3 style={SECTION_TITLE_STYLE}>Accessibility & Display</h3>
            <div style={ROW_STYLE}>
              <span>Reduced Motion</span>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${settings.reduced_motion ? "ttd-btn-active" : ""}`}
                data-testid="toggle-reduced-motion"
                onClick={() =>
                  onPatchSettings(partialPatch({ reduced_motion: !settings.reduced_motion }))
                }
              >
                {settings.reduced_motion ? "On" : "Off"}
              </button>
            </div>
            <div style={ROW_STYLE}>
              <span>Color-Blind Palette</span>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${settings.colorblind ? "ttd-btn-active" : ""}`}
                data-testid="toggle-colorblind"
                onClick={() => onPatchSettings(partialPatch({ colorblind: !settings.colorblind }))}
              >
                {settings.colorblind ? "On" : "Off"}
              </button>
            </div>
            <div style={ROW_STYLE}>
              <span>Fighter Style</span>
              <div style={{ display: "flex", gap: 6 }}>
                {(["style_c", "chibi"] as const).map((styleId) => (
                  <button
                    key={styleId}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${settings.fighter_style === styleId ? "ttd-btn-active" : ""}`}
                    data-testid={`btn-fighter-${styleId}`}
                    onClick={() => onPatchSettings(partialPatch({ fighter_style: styleId }))}
                  >
                    {styleId === "style_c" ? "Style C" : "Chibi"}
                  </button>
                ))}
              </div>
            </div>
          </section>
        )}
      </div>
    </div>
  );
}
