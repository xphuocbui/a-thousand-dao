/**
 * Rosewood Settings modal wired to live `AudioBusEngine`, `L10nStore`, `TooltipChain`,
 * accessibility toggles, Retreat Wake Preferences, Reset Defaults, and Rust `UpdateSettings`.
 *
 * Uses local slider draft state while dragging to avoid IPC floods and thumb snap-back
 * while `busy`, disables controls when `busy`, emits throttled `slider_tick` cues,
 * and preserves `en_PSEUDO` across all labels.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import type { SettingsPatch, SettingsView, WorldSummaryView } from "@ttd/bridge-types";
import { BUS_NAMES, playUiCue, type AudioBusEngine, type BusName } from "../../audio/index.js";
import { PSEUDO_LOCALE, fold, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import { dispatchWindowCommand, formatUserCommandError } from "../components/window_runtime.js";
import { UncontrolledTextInput } from "../input/index.js";
import { useModalFocusTrap } from "../overlays/modal_focus.js";
import {
  BUS_LABELS,
  DEFAULT_DISPLAY_PREFS,
  DEFAULT_RETREAT_WAKE_PREFS,
  LOCK_LABELS,
  LOCK_MODES,
  WINDOW_MODE_OPTIONS,
  applyDisplayPrefsToDocument,
  busPatch,
  busValue,
  clampUiScale,
  extractRetreatWakePrefs,
  getCachedPersistedSettings,
  loadPersistedSettings,
  mergePersistedSettings,
  normalizeWindowMode,
  partialSettingsPatch,
  patchPersistedSettings,
  resetDefaultsPatch,
  savePersistedSettings,
  settingsLabel,
  type DisplayWindowMode,
} from "./settings_helpers.js";

export interface SettingsModalProps {
  readonly open: boolean;
  readonly settings: SettingsView;
  readonly summary?: WorldSummaryView | null;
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
  zIndex: "var(--ttd-z-settings-modal)",
};

const MODAL_STYLE: CSSProperties = {
  width: 560,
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

const SHOW_QA_LOCALE =
  Boolean(import.meta.env?.DEV) ||
  (typeof window !== "undefined" && new URLSearchParams(window.location.search).get("qa") === "1");

const LOCALE_OPTIONS: ReadonlyArray<{ readonly code: string; readonly label: string; readonly beta?: boolean }> = [
  { code: "en", label: "English" },
  { code: "vi", label: "Tiếng Việt" },
  { code: "zh_CN", label: "简体中文", beta: true },
  ...(SHOW_QA_LOCALE ? [{ code: PSEUDO_LOCALE, label: "en_PSEUDO (QA)" }] : []),
];

/** Accessible settings dialog syncing Audio, Locale, Tooltips, Display, Retreat Wake Prefs, and Accessibility live. */
export function SettingsModal({
  open,
  settings,
  summary = null,
  audioEngine,
  l10n,
  busy,
  onPatchSettings,
  onClose,
}: SettingsModalProps) {
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef, open);
  const openRef = useRef(open);
  openRef.current = open;
  const wakeReqSeqRef = useRef(0);
  const prevSettingsRef = useRef(settings);
  const [filterFolded, setFilterFolded] = useState("");
  const [draftValues, setDraftValues] = useState<Readonly<Record<string, number>>>({});
  const committedSlidersRef = useRef<Record<string, number>>({});
  const lastTickRef = useRef(0);
  const retreatPrefs = extractRetreatWakePrefs(summary);
  const [wakeOnEvent, setWakeOnEvent] = useState(retreatPrefs.wake_on_event);
  const [wakeOnSeasonCap, setWakeOnSeasonCap] = useState(retreatPrefs.wake_on_season_cap);
  const [maxRetreatSeasonsDraft, setMaxRetreatSeasonsDraft] = useState(String(retreatPrefs.max_seasons));
  const [wakeStatus, setWakeStatus] = useState<string | null>(null);
  const [uiScale, setUiScale] = useState<number>(() => clampUiScale(getCachedPersistedSettings().ui_scale));
  const [windowMode, setWindowMode] = useState<DisplayWindowMode>(() => normalizeWindowMode(getCachedPersistedSettings().window_mode));

  // Hydrate per-save Retreat Wake prefs strictly from `WorldSummaryView` (`IC-W14-M1-01`).
  useEffect(() => {
    const next = extractRetreatWakePrefs(summary);
    setWakeOnEvent(next.wake_on_event);
    setWakeOnSeasonCap(next.wake_on_season_cap);
    setMaxRetreatSeasonsDraft(String(next.max_seasons));
  }, [open, summary?.retreat_wake_on_event, summary?.retreat_wake_on_season_cap, summary?.retreat_max_seasons]);

  // Reconcile slider drafts ONLY once fresh `settings` arrive (never snapping back on `busy: true -> false`, `RC15-8A-P1-02`).
  useEffect(() => {
    const settingsUpdated = settings !== prevSettingsRef.current;
    prevSettingsRef.current = settings;
    if (busy || !settingsUpdated) return;
    setDraftValues((prev) => {
      let changed = false;
      const next = { ...prev };
      for (const [k, v] of Object.entries(prev)) {
        const stored =
          k === "audio_master" ? settings.audio_master
          : k === "audio_music" ? settings.audio_music
          : k === "audio_ambience" ? settings.audio_ambience
          : k === "audio_sfx" ? settings.audio_sfx
          : k === "audio_ui" ? settings.audio_ui
          : k === "tooltip_delay" ? settings.tooltip_delay
          : k === "tooltip_lock_delay" ? settings.tooltip_lock_delay
          : k === "tooltip_warm_window" ? settings.tooltip_warm_window
          : k === "tooltip_close_grace" ? Math.max(0.3, settings.tooltip_close_grace)
          : k === "tooltip_depth_max" ? Math.min(5, Math.max(1, settings.tooltip_depth_max))
          : undefined;
        if (stored !== undefined && Math.abs(stored - v) <= 1e-4) {
          delete next[k];
          delete committedSlidersRef.current[k];
          changed = true;
        }
      }
      return changed ? next : prev;
    });
  }, [busy, settings]);

  useEffect(() => {
    setWakeStatus(null);
    if (!open) {
      setFilterFolded("");
      setDraftValues({});
      committedSlidersRef.current = {};
      wakeReqSeqRef.current += 1;
      return undefined;
    }
    let cancelled = false;
    void loadPersistedSettings().then(({ data }) => {
      if (cancelled) return;
      setUiScale(clampUiScale(data.ui_scale));
      setWindowMode(normalizeWindowMode(data.window_mode));
    });
    return () => { cancelled = true; };
  }, [open]);

  if (!open) {
    return null;
  }

  const parseClampedRetreatSeasons = (raw: string): number => {
    const parsed = Number.parseInt(raw.trim(), 10);
    if (!Number.isFinite(parsed)) {
      return retreatPrefs.max_seasons;
    }
    return Math.max(1, Math.min(200, parsed));
  };

  const lang: SupportedUiLocale =
    settings.locale === "vi" || settings.locale === "zh_CN" || settings.locale === PSEUDO_LOCALE
      ? settings.locale
      : "en";
  const tx = (en: string, vi: string, zh: string): string => trUiText(lang, en, vi, zh, l10n);
  const matches = (keywords: string): boolean =>
    filterFolded.length === 0 || fold(keywords).includes(filterFolded);

  const playSliderTick = (): void => {
    const now = performance.now();
    if (now - lastTickRef.current >= 90) {
      lastTickRef.current = now;
      playUiCue("slider_tick");
    }
  };

  const getDraft = (key: string, fallback: number): number => draftValues[key] ?? fallback;
  const setDraft = (key: string, value: number): void => {
    delete committedSlidersRef.current[key];
    setDraftValues((prev) => ({ ...prev, [key]: value }));
  };

  const toggleLockMode = (mode: string): void => {
    const has = settings.tooltip_lock.includes(mode);
    const next = has
      ? settings.tooltip_lock.filter((m) => m !== mode)
      : [...settings.tooltip_lock, mode];
    onPatchSettings(partialSettingsPatch({ tooltip_lock: next }));
  };

  const showLanguage = matches("language locale english vietnamese chinese pseudo ngon ngu tieng viet 语言 中文");
  const showAudio = matches("audio sound volume mute master music ambience sfx ui am thanh nhac nen hieu ung 音频 音效 音乐 音量 静音");
  const showTooltips = matches("tooltip delay lock warm grace depth timer middle click chu giai tre khoa 提示 延迟 锁定 深度");
  const showAccess = matches("accessibility reduced motion colorblind fighter style chibi scale display window fullscreen borderless tro nang giam chuyen dong mu mau ti le man hinh 无障碍 减少动态 色盲 角色风格 缩放 窗口 全屏");
  const showRetreat = matches("retreat wake closed door event cap season be quan thuc tinh 闭关 苏醒 提醒");
  const hasAnySection = showLanguage || showAudio || showTooltips || showAccess || showRetreat;

  const titleText = settingsLabel(l10n, "ui.settings.title", tx("Settings", "Cài đặt", "设置"));

  const modalNode = (
    <div style={BACKDROP_STYLE} role="presentation" onClick={busy ? undefined : onClose} data-testid="settings-backdrop">
      <div
        ref={dialogRef}
        className="ttd-panel"
        style={MODAL_STYLE}
        role="dialog"
        aria-modal="true"
        aria-label={titleText}
        data-testid="settings-modal"
        onClick={(ev) => ev.stopPropagation()}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-brass)" }}>
            {titleText}
          </h2>
          <UncontrolledTextInput
            type="search"
            className="ttd-input"
            placeholder={settingsLabel(l10n, "ui.common.filter", tx("Filter settings...", "Lọc cài đặt...", "筛选设置..."))}
            ariaLabel={tx("Filter settings", "Lọc cài đặt", "筛选设置")}
            onDebouncedChange={(_raw, folded) => setFilterFolded(folded)}
          />
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={onClose} data-testid="btn-close-settings">
            {settingsLabel(l10n, "ui.common.close", tx("Close", "Đóng", "关闭"))}
          </button>
        </div>

        {!hasAnySection && (
          <div style={{ ...SECTION_STYLE, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }} data-testid="settings-filter-empty">
            {tx("No settings match your filter.", "Không có cài đặt nào khớp bộ lọc.", "没有匹配当前筛选条件的设置。")}
          </div>
        )}

        {showLanguage && (
          <section style={SECTION_STYLE} aria-label={tx("Language Settings", "Cài đặt ngôn ngữ", "语言设置")}>
            <h3 style={SECTION_TITLE_STYLE}>{settingsLabel(l10n, "ui.settings.locale", tx("Language", "Ngôn ngữ", "语言"))}</h3>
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
                    onClick={() => onPatchSettings(partialSettingsPatch({ locale: opt.code }))}
                  >
                    {opt.label}
                    {opt.beta === true && (
                      <span style={{ marginLeft: 4, color: "var(--ttd-cinnabar-light)", fontSize: "var(--ttd-text-xs)" }}>
                        {tx("Beta", "Thử nghiệm", "测试")}
                      </span>
                    )}
                  </button>
                );
              })}
            </div>
          </section>
        )}

        {showAudio && (
          <section style={SECTION_STYLE} aria-label={tx("Audio Settings", "Cài đặt âm thanh", "音频设置")}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 6 }}>
              <h3 style={{ ...SECTION_TITLE_STYLE, margin: 0 }}>{tx("Audio (5-Bus Mixer)", "Âm thanh (5 kênh)", "音频（5 轨混音）")}</h3>
              <button
                type="button"
                disabled={busy}
                className={`ttd-btn ttd-btn-compact ${settings.audio_mute ? "ttd-btn-commit" : ""}`}
                data-testid="btn-settings-mute"
                onClick={() => {
                  const nextMute = !settings.audio_mute;
                  audioEngine.setMasterMute(nextMute);
                  onPatchSettings(partialSettingsPatch({ audio_mute: nextMute }));
                }}
              >
                {settings.audio_mute ? tx("Muted", "Đã tắt tiếng", "已静音") : tx("Mute All", "Tắt toàn bộ", "全部静音")}
              </button>
            </div>
            {BUS_NAMES.map((bus: BusName) => {
              const draftKey = `audio_${bus.toLowerCase()}`;
              const storedPct = busValue(settings, bus);
              const val = getDraft(draftKey, storedPct);
              const bl = BUS_LABELS[bus];
              const commitBus = (pct: number): void => {
                if (committedSlidersRef.current[draftKey] === pct) return;
                if (!(draftKey in draftValues) && pct === storedPct) return;
                committedSlidersRef.current[draftKey] = pct;
                audioEngine.setBusVolumePct(bus, pct);
                onPatchSettings(busPatch(bus, pct));
              };
              return (
                <label key={bus} style={ROW_STYLE}>
                  <span style={{ width: 96 }}>{tx(bl[0], bl[1], bl[2])}</span>
                  <input
                    type="range"
                    min={0}
                    max={100}
                    step={1}
                    disabled={busy}
                    value={val}
                    style={{ flex: 1 }}
                    data-testid={`slider-audio-${bus.toLowerCase()}`}
                    onChange={(ev) => {
                      const pct = Number(ev.target.value);
                      setDraft(draftKey, pct);
                      audioEngine.setBusVolumePct(bus, pct);
                      playSliderTick();
                    }}
                    onPointerUp={(ev) => commitBus(Number(ev.currentTarget.value))}
                    onKeyUp={(ev) => commitBus(Number(ev.currentTarget.value))}
                    onBlur={(ev) => commitBus(Number(ev.currentTarget.value))}
                  />
                  <span style={{ width: 38, textAlign: "right", fontVariantNumeric: "tabular-nums", color: "var(--ttd-amber-wood)" }}>
                    {val}%
                  </span>
                </label>
              );
            })}
          </section>
        )}

        {showTooltips && (
          <section style={SECTION_STYLE} aria-label={tx("Tooltip Settings", "Cài đặt chú giải", "提示框设置")}>
            <h3 style={SECTION_TITLE_STYLE}>{tx("Nested Tooltips", "Chú giải lồng ghép", "嵌套提示框")}</h3>
            {([
              ["tooltip_delay", tx("Hover Delay", "Độ trễ hiện", "悬停延迟"), 0, 2, 0.1, settings.tooltip_delay, "slider-tooltip-delay", "s"],
              ["tooltip_lock_delay", tx("Lock Delay", "Độ trễ khóa", "锁定延迟"), 0.5, 3, 0.1, settings.tooltip_lock_delay, "slider-tooltip-lock-delay", "s"],
              ["tooltip_warm_window", tx("Warm Window", "Cửa sổ giữ ấm", "连读窗口"), 0, 2, 0.1, settings.tooltip_warm_window, "slider-tooltip-warm", "s"],
              ["tooltip_close_grace", tx("Close Grace", "Độ trễ ẩn", "关闭宽限"), 0.3, 2, 0.1, Math.max(0.3, settings.tooltip_close_grace), "slider-tooltip-close-grace", "s"],
              ["tooltip_depth_max", tx("Max Nesting Depth", "Số tầng lồng tối đa", "最大嵌套层数"), 1, 5, 1, Math.min(5, Math.max(1, settings.tooltip_depth_max)), "slider-tooltip-depth-max", ""],
            ] as const).map(([key, labelText, min, max, step, stored, testId, suffix]) => {
              const val = getDraft(key, stored);
              const commitField = (next: number): void => {
                if (committedSlidersRef.current[key] === next) return;
                if (!(key in draftValues) && next === stored) return;
                committedSlidersRef.current[key] = next;
                onPatchSettings(partialSettingsPatch({ [key]: next }));
              };
              return (
                <label key={key} style={ROW_STYLE}>
                  <span style={{ width: 132 }}>{labelText}</span>
                  <input
                    type="range"
                    min={min}
                    max={max}
                    step={step}
                    disabled={busy}
                    value={val}
                    style={{ flex: 1 }}
                    data-testid={testId}
                    onChange={(ev) => {
                      setDraft(key, Number(ev.target.value));
                      playSliderTick();
                    }}
                    onPointerUp={(ev) => commitField(Number(ev.currentTarget.value))}
                    onKeyUp={(ev) => commitField(Number(ev.currentTarget.value))}
                    onBlur={(ev) => commitField(Number(ev.currentTarget.value))}
                  />
                  <span style={{ width: 42, textAlign: "right", fontVariantNumeric: "tabular-nums" }}>
                    {suffix === "s" ? `${val.toFixed(1)}s` : val}
                  </span>
                </label>
              );
            })}
            <div style={{ ...ROW_STYLE, marginTop: 6 }}>
              <span>{tx("Lock Gestures", "Thao tác khóa", "锁定方式")}</span>
              <div style={{ display: "flex", gap: 6 }}>
                {LOCK_MODES.map((mode) => {
                  const ml = LOCK_LABELS[mode] ?? [mode, mode, mode];
                  const active = settings.tooltip_lock.includes(mode);
                  return (
                    <button
                      key={mode}
                      type="button"
                      disabled={busy}
                      aria-pressed={active}
                      data-testid={`btn-tooltip-lock-${mode}`}
                      className={`ttd-btn ttd-btn-compact ${active ? "ttd-btn-active" : ""}`}
                      onClick={() => toggleLockMode(mode)}
                    >
                      {tx(ml[0], ml[1], ml[2])}
                    </button>
                  );
                })}
              </div>
            </div>
          </section>
        )}

        {showAccess && (
          <section style={SECTION_STYLE} aria-label={tx("Accessibility and Display", "Trợ năng & Hiển thị", "无障碍与显示")}>
            <h3 style={SECTION_TITLE_STYLE}>{tx("Accessibility & Display", "Trợ năng & Hiển thị", "无障碍与显示")}</h3>
            <div style={ROW_STYLE}>
              <span>{tx("Reduced Motion", "Giảm chuyển động", "减少动态效果")}</span>
              <button type="button" disabled={busy} aria-pressed={settings.reduced_motion} className={`ttd-btn ttd-btn-compact ${settings.reduced_motion ? "ttd-btn-active" : ""}`} data-testid="toggle-reduced-motion" onClick={() => onPatchSettings(partialSettingsPatch({ reduced_motion: !settings.reduced_motion }))}>
                {settings.reduced_motion ? tx("On", "Bật", "开") : tx("Off", "Tắt", "关")}
              </button>
            </div>
            <div style={ROW_STYLE}>
              <span>{tx("Color-Blind Palette", "Bảng màu mù màu", "色盲友好配色")}</span>
              <button type="button" disabled={busy} aria-pressed={settings.colorblind} className={`ttd-btn ttd-btn-compact ${settings.colorblind ? "ttd-btn-active" : ""}`} data-testid="toggle-colorblind" onClick={() => onPatchSettings(partialSettingsPatch({ colorblind: !settings.colorblind }))}>
                {settings.colorblind ? tx("On", "Bật", "开") : tx("Off", "Tắt", "关")}
              </button>
            </div>
            <div style={ROW_STYLE}>
              <span>{tx("Fighter Style", "Phong cách đấu pháp", "斗法形象风格")}</span>
              <div style={{ display: "flex", gap: 6 }}>
                {(["style_c", "chibi"] as const).map((styleId) => (
                  <button key={styleId} type="button" disabled={busy} aria-pressed={settings.fighter_style === styleId} className={`ttd-btn ttd-btn-compact ${settings.fighter_style === styleId ? "ttd-btn-active" : ""}`} data-testid={`btn-fighter-${styleId}`} onClick={() => onPatchSettings(partialSettingsPatch({ fighter_style: styleId }))}>
                    {styleId === "style_c" ? tx("Style C", "Phong cách C", "写实风 C") : tx("Chibi", "Chibi", "Q版")}
                  </button>
                ))}
              </div>
            </div>
            <div style={ROW_STYLE}>
              <span>{tx("Single-Letter Hotkeys", "Phím tắt chữ cái", "单键快捷键")}</span>
              <button type="button" disabled={busy} aria-pressed={settings.letter_hotkeys} className={`ttd-btn ttd-btn-compact ${settings.letter_hotkeys ? "ttd-btn-active" : ""}`} data-testid="toggle-letter-hotkeys" onClick={() => onPatchSettings(partialSettingsPatch({ letter_hotkeys: !settings.letter_hotkeys }))}>
                {settings.letter_hotkeys ? tx("On", "Bật", "开") : tx("Off", "Tắt", "关")}
              </button>
            </div>
            <label style={ROW_STYLE}>
              <span style={{ width: 132 }}>{tx("UI Text Scale", "Tỉ lệ chữ giao diện", "界面文字缩放")}</span>
              <input
                type="range" min={75} max={150} step={5} disabled={busy} value={uiScale} style={{ flex: 1 }} data-testid="slider-ui-scale"
                onChange={(ev) => {
                  const nextScale = clampUiScale(Number(ev.target.value));
                  setUiScale(nextScale);
                  applyDisplayPrefsToDocument({ ui_scale: nextScale });
                  playSliderTick();
                }}
                onPointerUp={(ev) => void patchPersistedSettings({ ui_scale: clampUiScale(Number(ev.currentTarget.value)) })}
                onKeyUp={(ev) => void patchPersistedSettings({ ui_scale: clampUiScale(Number(ev.currentTarget.value)) })}
                onBlur={(ev) => void patchPersistedSettings({ ui_scale: clampUiScale(Number(ev.currentTarget.value)) })}
              />
              <span style={{ width: 42, textAlign: "right", fontVariantNumeric: "tabular-nums" }}>{uiScale}%</span>
            </label>
            <div style={ROW_STYLE}>
              <span>{tx("Window Mode", "Chế độ cửa sổ", "窗口模式")}</span>
              <div style={{ display: "flex", gap: 6 }}>
                {WINDOW_MODE_OPTIONS.map((opt) => (
                  <button
                    key={opt.id} type="button" disabled={busy} aria-pressed={windowMode === opt.id}
                    className={`ttd-btn ttd-btn-compact ${windowMode === opt.id ? "ttd-btn-active" : ""}`}
                    data-testid={`btn-window-mode-${opt.id}`}
                    onClick={() => {
                      setWindowMode(opt.id);
                      applyDisplayPrefsToDocument({ window_mode: opt.id });
                      void patchPersistedSettings({ window_mode: opt.id });
                    }}
                  >
                    {tx(opt.en, opt.vi, opt.zh)}
                  </button>
                ))}
              </div>
            </div>
          </section>
        )}

        {showRetreat && (
          <section style={SECTION_STYLE} aria-label={tx("Retreat Wake Preferences", "Tùy chọn thức tỉnh bế quan", "闭关苏醒偏好")}>
            <h3 style={SECTION_TITLE_STYLE}>{tx("Retreat Wake Preferences", "Thức tỉnh bế quan", "闭关苏醒偏好")}</h3>
            <label style={ROW_STYLE}>
              <span>{tx("Wake on blocking event", "Thức tỉnh khi có biến cố", "遇重大事件苏醒")}</span>
              <input type="checkbox" disabled={busy} checked={wakeOnEvent} onChange={(ev) => setWakeOnEvent(ev.target.checked)} data-testid="toggle-retreat-wake-event" />
            </label>
            <label style={ROW_STYLE}>
              <span>{tx("Wake on season cap", "Thức tỉnh khi hết hạn mùa", "达上限季数苏醒")}</span>
              <input type="checkbox" disabled={busy} checked={wakeOnSeasonCap} onChange={(ev) => setWakeOnSeasonCap(ev.target.checked)} data-testid="toggle-retreat-wake-cap" />
            </label>
            <label style={ROW_STYLE}>
              <span>{tx("Max retreat seasons", "Số mùa bế quan tối đa", "最长闭关季数")}</span>
              <input
                type="number" className="ttd-input" style={{ width: 76, flex: "none" }} min={1} max={200} disabled={busy}
                value={maxRetreatSeasonsDraft} data-testid="input-retreat-max-seasons"
                onChange={(ev) => setMaxRetreatSeasonsDraft(ev.target.value)}
                onBlur={() => setMaxRetreatSeasonsDraft(String(parseClampedRetreatSeasons(maxRetreatSeasonsDraft)))}
              />
            </label>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }} data-testid="settings-wake-status">{wakeStatus ?? ""}</span>
              <button
                type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-apply-retreat-wake"
                onClick={() => {
                  const clampedSeasons = parseClampedRetreatSeasons(maxRetreatSeasonsDraft);
                  setMaxRetreatSeasonsDraft(String(clampedSeasons));
                  const reqSeq = ++wakeReqSeqRef.current;
                  void dispatchWindowCommand({ kind: "set_retreat_wake_prefs", wake_on_event: wakeOnEvent, wake_on_season_cap: wakeOnSeasonCap, max_seasons: clampedSeasons }).then((res) => {
                    if (!openRef.current || wakeReqSeqRef.current !== reqSeq) return;
                    setWakeStatus(res.ok ? tx("Retreat wake preferences saved.", "Đã lưu tùy chọn thức tỉnh bế quan.", "已保存闭关苏醒设置。") : formatUserCommandError(res, lang));
                  });
                }}
              >
                {tx("Apply Retreat Prefs", "Lưu tùy chọn bế quan", "保存闭关设置")}
              </button>
            </div>
          </section>
        )}

        <div style={{ ...SECTION_STYLE, display: "flex", justifyContent: "flex-end", gap: 8 }}>
          <button
            type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-settings-reset-defaults"
            onClick={() => {
              setDraftValues({});
              committedSlidersRef.current = {};
              setWakeStatus(null);
              const defaults = resetDefaultsPatch();
              setUiScale(DEFAULT_DISPLAY_PREFS.ui_scale);
              setWindowMode(DEFAULT_DISPLAY_PREFS.window_mode);
              applyDisplayPrefsToDocument(DEFAULT_DISPLAY_PREFS);
              void savePersistedSettings(mergePersistedSettings({}, { ...defaults, ...DEFAULT_DISPLAY_PREFS }));
              setWakeOnEvent(DEFAULT_RETREAT_WAKE_PREFS.wake_on_event);
              setWakeOnSeasonCap(DEFAULT_RETREAT_WAKE_PREFS.wake_on_season_cap);
              setMaxRetreatSeasonsDraft(String(DEFAULT_RETREAT_WAKE_PREFS.max_seasons));
              audioEngine.setMasterMute(Boolean(defaults.audio_mute));
              for (const bus of BUS_NAMES) {
                const v = bus === "Master" ? defaults.audio_master : bus === "Music" ? defaults.audio_music : bus === "Ambience" ? defaults.audio_ambience : bus === "SFX" ? defaults.audio_sfx : defaults.audio_ui;
                if (typeof v === "number") audioEngine.setBusVolumePct(bus, v);
              }
              onPatchSettings(defaults);
              const reqSeq = ++wakeReqSeqRef.current;
              void dispatchWindowCommand({
                kind: "set_retreat_wake_prefs",
                wake_on_event: DEFAULT_RETREAT_WAKE_PREFS.wake_on_event,
                wake_on_season_cap: DEFAULT_RETREAT_WAKE_PREFS.wake_on_season_cap,
                max_seasons: DEFAULT_RETREAT_WAKE_PREFS.max_seasons,
              }).then((res) => {
                if (!openRef.current || wakeReqSeqRef.current !== reqSeq) return;
                if (!res.ok) setWakeStatus(formatUserCommandError(res, lang));
              });
            }}
          >
            {tx("Reset to Defaults", "Đặt lại mặc định", "恢复默认设置")}
          </button>
        </div>
      </div>
    </div>
  );

  return typeof document !== "undefined" ? createPortal(modalNode, document.body) : modalNode;
}
