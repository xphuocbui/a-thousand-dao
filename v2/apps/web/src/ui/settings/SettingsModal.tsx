/**
 * 1:1 Song-Ming warm-parchment 2-column Settings modal (`V20` M-ST-01..06).
 *
 * Wrapped in `<RosewoodModalFrame width={938} variant="parchment">` with zero vertical
 * overflow at 1920x1080, `<CapsuleSwitch>` toggles, dark-mahogany `<WoodSelect>` controls,
 * inline armed `Reset to Defaults`, and pinned `Back` / chronicle info / `Copy Hash` footer.
 */

import { useEffect, useRef, useState } from "react";
import { useTransientFlag } from "../components/use_transient_flag.js";
import { createPortal } from "react-dom";
import type { SaveSlotsView, SettingsPatch, SettingsView, WorldSummaryView } from "@ttd/bridge-types";
import { resetAudioDuckingPrefs } from "../../audio/audio_ducking.js";
import { BUS_NAMES, playUiCue, type AudioBusEngine, type BusName } from "../../audio/index.js";
import { PSEUDO_LOCALE, fold, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { dispatchWindowCommand, formatSeason, formatUserCommandError, useWindowQuery } from "../components/index.js";
import { UncontrolledTextInput } from "../input/index.js";
import { useModalFocusTrap } from "../overlays/modal_focus.js";
import { isDesktopIpcAvailable } from "../overlays/game_menu_storage.js";
import {
  SETTINGS_ROW_STYLE,
  SETTINGS_SECTION_STYLE,
  SettingsSectionHeading,
  SettingsSliderRow,
  SettingsSwitchRow,
  SettingsTooltipSubSection,
} from "./SettingsControls.js";
import { SettingsGameplaySection } from "./SettingsGameplaySection.js";
import { SettingsAccessDisplaySection, SettingsRetreatSection } from "./SettingsRetreatSection.js";
import { SettingsAlertMuteGrid } from "./SettingsAlertMuteGrid.js";
import { SettingsAudioDuckingRows } from "./SettingsAudioDuckingRows.js";
import { SettingsUiScaleCapNote } from "./SettingsDisplaySection.js";
import { DEFAULT_GRANULAR_WAKE_PREFS, readGranularWakePrefs, saveGranularWakePrefs, type RetreatWakePrefsMap } from "../overlays/focus_comparison_helpers.js";
import {
  BUS_LABELS, DEFAULT_DISPLAY_PREFS, DEFAULT_RETREAT_WAKE_PREFS,
  applyDisplayPrefsToDocument, busPatch, busValue, clampUiScale, emitSettingsUpdated, extractRetreatWakePrefs,
  getCachedPersistedSettings, loadPersistedSettings, mergePersistedSettings, normalizeWindowMode,
  partialSettingsPatch, patchPersistedSettings, resetDefaultsPatch, savePersistedSettings,
  settingsLabel, type DisplayWindowMode,
} from "./settings_helpers.js";

export interface SettingsModalProps {
  readonly open: boolean;
  readonly settings: SettingsView;
  readonly summary?: WorldSummaryView | null;
  readonly worldSeed?: string;
  readonly audioEngine: AudioBusEngine;
  readonly l10n: L10nStore;
  readonly busy: boolean;
  readonly onPatchSettings: (patch: SettingsPatch) => void;
  readonly onClose: () => void;
}

const SHOW_QA_LOCALE =
  Boolean(import.meta.env?.DEV) ||
  (typeof window !== "undefined" && new URLSearchParams(window.location.search).get("qa") === "1");

const LOCALE_OPTIONS: ReadonlyArray<{ readonly code: string; readonly label: string }> = [
  { code: "en", label: "English" },
  { code: "vi", label: "Tiếng Việt" },
  { code: "zh_CN", label: "简体中文" },
  ...(SHOW_QA_LOCALE ? [{ code: PSEUDO_LOCALE, label: "QA" }] : []),
];

/** 2-column warm-parchment Settings dialog syncing Audio, Locale, Tooltips, Display, Gameplay & Retreat live. */
export function SettingsModal({
  open,
  settings,
  summary = null,
  worldSeed,
  audioEngine,
  l10n,
  busy,
  onPatchSettings,
  onClose,
}: SettingsModalProps) {
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const filterInputRef = useRef<HTMLInputElement | null>(null);
  useModalFocusTrap(dialogRef, open);
  const openRef = useRef(open);
  openRef.current = open;
  const onCloseRef = useRef(onClose);
  onCloseRef.current = onClose;

  useEffect(() => {
    if (!open || typeof window === "undefined") return undefined;
    const handleCloseSettings = (): void => {
      onCloseRef.current();
    };
    window.addEventListener("ttd:close-settings", handleCloseSettings);
    return () => window.removeEventListener("ttd:close-settings", handleCloseSettings);
  }, [open]);
  const wakeReqSeqRef = useRef(0);
  const prevSettingsRef = useRef(settings);
  const [filterFolded, setFilterFolded] = useState("");
  const [draftValues, setDraftValues] = useState<Readonly<Record<string, number>>>({});
  const draftValuesRef = useRef<Readonly<Record<string, number>>>({});
  draftValuesRef.current = draftValues;
  const committedSlidersRef = useRef<Record<string, number>>({});
  const onPatchSettingsRef = useRef(onPatchSettings);
  onPatchSettingsRef.current = onPatchSettings;
  const patchSettingsLive = (patch: SettingsPatch): void => {
    onPatchSettings(patch);
    emitSettingsUpdated(patch);
  };
  const lastTickRef = useRef(0);
  const retreatPrefs = extractRetreatWakePrefs(summary);
  const hasActiveWorld = summary !== null && summary.living_count > 0;
  const isDesktop = isDesktopIpcAvailable();
  const [wakeOnEvent, setWakeOnEvent] = useState(retreatPrefs.wake_on_event);
  const [wakeOnSeasonCap, setWakeOnSeasonCap] = useState(retreatPrefs.wake_on_season_cap);
  const [granularWake, setGranularWake] = useState<RetreatWakePrefsMap>(readGranularWakePrefs);
  const [maxRetreatSeasonsDraft, setMaxRetreatSeasonsDraft] = useState(String(retreatPrefs.max_seasons));
  const [wakeStatus, setWakeStatus] = useState<string | null>(null);
  const [uiScale, setUiScale] = useState<number>(() => clampUiScale(getCachedPersistedSettings().ui_scale));
  const uiScaleRef = useRef(uiScale);
  uiScaleRef.current = uiScale;
  const uiScaleDirtyRef = useRef(false);
  const [windowMode, setWindowMode] = useState<DisplayWindowMode>(() => normalizeWindowMode(getCachedPersistedSettings().window_mode));
  const [copiedSeed, flashCopiedSeed] = useTransientFlag(1600);
  const [confirmReset, setConfirmReset] = useState(false);
  const [duckResetSeq, setDuckResetSeq] = useState(0);
  const saveSlotsQuery = useWindowQuery<SaveSlotsView & { readonly kind: "save_slots" }>(
    "settings_save_slots",
    { kind: "save_slots" },
    open && worldSeed === undefined,
  );
  const activeSeed = worldSeed ?? saveSlotsQuery.data?.active_seed ?? "7";

  const flushUncommittedDrafts = (): void => {
    const pending: Partial<SettingsPatch> = {};
    let hasPending = false;
    for (const [k, v] of Object.entries(draftValuesRef.current)) {
      if (committedSlidersRef.current[k] !== v) {
        (pending as Record<string, number>)[k] = v;
        committedSlidersRef.current[k] = v;
        hasPending = true;
      }
    }
    if (hasPending) {
      onPatchSettingsRef.current(partialSettingsPatch(pending));
    }
    if (uiScaleDirtyRef.current) {
      uiScaleDirtyRef.current = false;
      void patchPersistedSettings({ ui_scale: uiScaleRef.current });
    }
  };
  const flushDraftsRef = useRef(flushUncommittedDrafts);
  flushDraftsRef.current = flushUncommittedDrafts;

  // Flush any uncommitted slider drags on unmount (`RC16-8A-P1-04`).
  useEffect(() => () => flushDraftsRef.current(), []);

  useEffect(() => {
    const next = extractRetreatWakePrefs(summary);
    setWakeOnEvent(next.wake_on_event);
    setWakeOnSeasonCap(next.wake_on_season_cap);
    setMaxRetreatSeasonsDraft(String(next.max_seasons));
  }, [open, summary?.retreat_wake_on_event, summary?.retreat_wake_on_season_cap, summary?.retreat_max_seasons]);

  // Reconcile slider drafts ONLY once `!busy` and fresh `settings` arrive (`RC16-8A-P1-04`).
  useEffect(() => {
    if (busy || settings === prevSettingsRef.current) return;
    prevSettingsRef.current = settings;
    setDraftValues((prev) => {
      if (Object.keys(prev).length === 0) return prev;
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
        const wasCommitted = k in committedSlidersRef.current;
        if (stored !== undefined && (wasCommitted || Math.abs(stored - v) <= 1e-4)) {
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
    setConfirmReset(false);
    if (!open) {
      flushDraftsRef.current();
      setFilterFolded("");
      setDraftValues({});
      committedSlidersRef.current = {};
      wakeReqSeqRef.current += 1;
      return undefined;
    }
    let cancelled = false;
    filterInputRef.current?.focus({ preventScroll: true });
    void loadPersistedSettings().then(({ data }) => {
      if (cancelled) return;
      setUiScale(clampUiScale(data.ui_scale));
      setWindowMode(normalizeWindowMode(data.window_mode));
    });
    return () => { cancelled = true; };
  }, [open]);

  if (!open) return null;

  const parseClampedRetreatSeasons = (raw: string): number => {
    const parsed = Number.parseInt(raw.trim(), 10);
    return Number.isFinite(parsed) ? Math.max(1, Math.min(200, parsed)) : retreatPrefs.max_seasons;
  };

  const lang: SupportedUiLocale =
    settings.locale === "vi" || settings.locale === "zh_CN" || settings.locale === PSEUDO_LOCALE
      ? settings.locale
      : "en";
  const tx = (en: string, vi: string, zh: string): string => trUiText(lang, en, vi, zh, l10n);
  const matches = (keywords: string): boolean =>
    filterFolded.length === 0 || fold(keywords).includes(filterFolded);
  const onOff = (v: boolean): string => (v ? tx("on", "bật", "开") : tx("off", "tắt", "关"));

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

  const commitSliderField = (key: string, stored: number, next: number): void => {
    if (committedSlidersRef.current[key] === next) return;
    if (!(key in draftValues) && next === stored) return;
    committedSlidersRef.current[key] = next;
    onPatchSettings(partialSettingsPatch({ [key]: next }));
  };

  const toggleLockMode = (mode: string): void => {
    const has = settings.tooltip_lock.includes(mode);
    const next = has ? settings.tooltip_lock.filter((m) => m !== mode) : [...settings.tooltip_lock, mode];
    onPatchSettings(partialSettingsPatch({ tooltip_lock: next }));
  };

  const handleResetDefaults = (): void => {
    if (!confirmReset) {
      setConfirmReset(true);
      return;
    }
    setConfirmReset(false);
    setDraftValues({});
    committedSlidersRef.current = {};
    uiScaleDirtyRef.current = false;
    setWakeStatus(null);
    const defaults = resetDefaultsPatch();
    setUiScale(DEFAULT_DISPLAY_PREFS.ui_scale);
    setWindowMode(DEFAULT_DISPLAY_PREFS.window_mode);
    applyDisplayPrefsToDocument(DEFAULT_DISPLAY_PREFS);
    void savePersistedSettings(mergePersistedSettings({}, { ...defaults, ...DEFAULT_DISPLAY_PREFS }));
    setWakeOnEvent(DEFAULT_RETREAT_WAKE_PREFS.wake_on_event);
    setWakeOnSeasonCap(DEFAULT_RETREAT_WAKE_PREFS.wake_on_season_cap);
    setGranularWake(DEFAULT_GRANULAR_WAKE_PREFS); saveGranularWakePrefs(DEFAULT_GRANULAR_WAKE_PREFS);
    if (typeof window !== "undefined") { try { window.localStorage.removeItem("ttd2_muted_alert_kinds_v1"); } catch { /* ignore */ } window.dispatchEvent(new CustomEvent("ttd:alert-mutes-changed")); }
    setMaxRetreatSeasonsDraft(String(DEFAULT_RETREAT_WAKE_PREFS.max_seasons));
    audioEngine.setMasterMute(Boolean(defaults.audio_mute));
    for (const bus of BUS_NAMES) {
      const v = bus === "Master" ? defaults.audio_master : bus === "Music" ? defaults.audio_music : bus === "Ambience" ? defaults.audio_ambience : bus === "SFX" ? defaults.audio_sfx : defaults.audio_ui;
      if (typeof v === "number") audioEngine.setBusVolumePct(bus, v);
    }
    resetAudioDuckingPrefs(audioEngine);
    setDuckResetSeq((n) => n + 1);
    onPatchSettings(defaults); emitSettingsUpdated(defaults);
    if (hasActiveWorld) {
      const reqSeq = ++wakeReqSeqRef.current;
      void dispatchWindowCommand({
        kind: "set_retreat_wake_prefs", wake_on_event: DEFAULT_RETREAT_WAKE_PREFS.wake_on_event,
        wake_on_season_cap: DEFAULT_RETREAT_WAKE_PREFS.wake_on_season_cap, max_seasons: DEFAULT_RETREAT_WAKE_PREFS.max_seasons,
        wake_quest_deadline: DEFAULT_GRANULAR_WAKE_PREFS.quest_deadline, wake_watched_auction: DEFAULT_GRANULAR_WAKE_PREFS.watched_auction,
        wake_upkeep_shortfall: DEFAULT_GRANULAR_WAKE_PREFS.upkeep_shortfall, wake_heart_demon: DEFAULT_GRANULAR_WAKE_PREFS.heart_demon,
        wake_open_secret_realm: DEFAULT_GRANULAR_WAKE_PREFS.open_secret_realm, wake_ripe_herb: DEFAULT_GRANULAR_WAKE_PREFS.ripe_herb,
      }).then((res) => { if (openRef.current && wakeReqSeqRef.current === reqSeq && !res.ok) setWakeStatus(formatUserCommandError(res, lang)); });
    }
  };

  const showLanguage = matches("language locale english vietnamese chinese pseudo ngon ngu tieng viet 语言 中文 notification mute advisory alert thong bao canh bao 通知 提醒");
  const showAudio = matches("audio sound volume mute master music ambience sfx ui am thanh nhac nen hieu ung 音频 音效 音乐 音量 静音 duck ducking lower music lowering strength giam nhac muc giam nhac 压低音乐 压低强度");
  const showTooltips = matches("tooltip delay lock warm grace depth timer middle click chu giai tre khoa 提示 延迟 锁定 深度");
  const showAccess = matches("accessibility reduced motion colorblind fighter style chibi scale display window fullscreen borderless hotkey hotkeys letter phim tat 快捷键 tro nang giam chuyen dong mu mau ti le man hinh 无障碍 减少动态 色盲 角色风格 缩放 窗口 全屏");
  const showGameplay = matches("gameplay combat fight speed auto pace spirit stone format graded plain hints quiet season toast modal vsync borders formation diagram outliner dau phap toc do linh thach goi y mua yen tinh 战斗 速度 灵石 提示 静季 垂直同步");
  const showRetreat = matches("retreat wake closed door event cap season be quan thuc tinh 闭关 苏醒 提醒");
  const hasAnySection = showLanguage || showAudio || showTooltips || showAccess || showGameplay || showRetreat;

  const titleText = settingsLabel(l10n, "ui.settings.title", tx("Settings", "Cài đặt", "设置"));
  const yearVal = summary?.year ?? 0;
  const seasonLabel = formatSeason(summary?.season ?? 0, lang === "vi" || lang === "zh_CN" ? lang : "en");

  const headerFilter = (
    <span style={{ display: "inline-flex", width: "calc(176px * var(--ttd-ui-scale, 1))", flexShrink: 0 }}>
      <UncontrolledTextInput
        id="settings-filter-input"
        inputRef={filterInputRef}
        type="search"
        className="ttd-input"
        placeholder={settingsLabel(l10n, "ui.common.filter", tx("Filter settings...", "Lọc cài đặt...", "筛选设置..."))}
        ariaLabel={tx("Filter settings", "Lọc cài đặt", "筛选设置")}
        onDebouncedChange={(_raw, folded) => setFilterFolded(folded)}
      />
    </span>
  );

  const handleCopySeed = (): void => {
    if (typeof navigator !== "undefined" && navigator.clipboard !== undefined) {
      void navigator.clipboard.writeText(activeSeed).catch(() => undefined);
    }
    playUiCue("button_click");
    flashCopiedSeed();
  };

  const footerNode = (
    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 10, width: "100%", flexWrap: "wrap" }}>
      <button type="button" className="ttd-v1-footer-btn" disabled={busy} data-testid="btn-settings-back" onClick={onClose}>
        {tx("Back", "Quay lại", "返回")}
      </button>
      <span style={{ flex: 1, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="settings-footer-seed">
        {!hasActiveWorld ? tx("No world loaded · v2.0.0", "Chưa có thế giới nào · v2.0.0", "尚未载入世界 · v2.0.0") : tx(`World seed ${activeSeed} · ${seasonLabel}, year ${yearVal} · v2.0.0`, `Hạt giống ${activeSeed} · ${seasonLabel}, năm ${yearVal} · v2.0.0`, `世界种子 ${activeSeed} · ${seasonLabel}，第 ${yearVal} 年 · v2.0.0`)}
      </span>
      {hasActiveWorld && (
        <button type="button" className="ttd-v1-footer-btn" disabled={busy} data-testid="btn-settings-copy-seed" onClick={handleCopySeed}>
          {copiedSeed ? tx("Copied", "Đã chép", "已复制") : tx("Copy Seed", "Chép Seed", "复制种子")}
        </button>
      )}
    </div>
  );

  const modalNode = (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={938}
        maxWidth="calc(100vw - 24px)"
        maxHeight="min(920px, calc(100vh - 44px))"
        title={titleText}
        emblemUrl="/assets/icons/ui/badge_star_dao.png"
        headerRight={headerFilter}
        footer={footerNode}
        scrimClose={!busy}
        onClose={onClose}
        closeDisabled={busy}
        closeTestId="btn-close-settings"
        testId="settings-modal"
        backdropTestId="settings-backdrop"
        zIndexVar="--ttd-z-settings-modal"
        variant="parchment"
      >
        {!hasAnySection ? (
          <div style={{ padding: 16, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }} data-testid="settings-filter-empty">
            {tx("No settings match your filter.", "Không có cài đặt nào khớp bộ lọc.", "没有匹配当前筛选条件的设置。")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 1px minmax(0, 1fr)", gap: 16, alignItems: "start" }}>
            <div style={{ display: "flex", flexDirection: "column", gap: 9 }}>
              {(showAccess || showTooltips) && (
                <div style={SETTINGS_SECTION_STYLE}>
                  <SettingsSectionHeading>
                    {tx("Accessibility & Tooltips", "Trợ năng & Chú giải", "无障碍与提示框")}
                  </SettingsSectionHeading>
                  {showAccess && <SettingsUiScaleCapNote uiScale={uiScale} tx={tx} />}
                  {showAccess && (
                    <SettingsAccessDisplaySection
                      settings={settings}
                      busy={busy}
                      isDesktop={isDesktop}
                      uiScale={uiScale}
                      windowMode={windowMode}
                      sectionStyle={SETTINGS_SECTION_STYLE}
                      tx={tx}
                      onPatchSettings={patchSettingsLive}
                      onUiScaleChange={(s, dirty) => { setUiScale(s); uiScaleDirtyRef.current = dirty; }}
                      onWindowModeChange={setWindowMode}
                      onSliderTick={playSliderTick}
                    />
                  )}
                  {showTooltips && (
                    <SettingsTooltipSubSection
                      settings={settings}
                      busy={busy}
                      tx={tx}
                      onOff={onOff}
                      getDraft={getDraft}
                      onDraftChange={(k, v) => { setDraft(k, v); playSliderTick(); }}
                      onCommitField={commitSliderField}
                      onToggleLockMode={toggleLockMode}
                    />
                  )}
                </div>
              )}

              {showLanguage && (
                <section style={SETTINGS_SECTION_STYLE} aria-label={tx("Language and Notifications", "Ngôn ngữ & Thông báo", "语言与通知")}>
                  <SettingsSectionHeading>
                    {tx("Language & Notifications", "Ngôn ngữ & Thông báo", "语言与通知")}
                  </SettingsSectionHeading>
                  <div style={SETTINGS_ROW_STYLE}>
                    <span>{settingsLabel(l10n, "ui.settings.locale", tx("Language", "Ngôn ngữ", "语言"))}</span>
                    <div style={{ display: "inline-flex", gap: 4, flexWrap: "wrap", justifyContent: "flex-end" }}>
                      {LOCALE_OPTIONS.map((opt) => (
                        <button
                          key={opt.code}
                          type="button"
                          disabled={busy}
                          className={`ttd-wood-btn ${settings.locale === opt.code ? "ttd-tab-active" : ""}`}
                          style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                          data-testid={`btn-locale-${opt.code}`}
                          onClick={() => onPatchSettings(partialSettingsPatch({ locale: opt.code }))}
                        >
                          {opt.label}
                        </button>
                      ))}
                    </div>
                  </div>
                  <SettingsAlertMuteGrid busy={busy} tx={tx} />
                </section>
              )}

              <div style={{ display: "flex", alignItems: "center", gap: 6, paddingTop: 2 }}>
                <button
                  type="button"
                  className={`ttd-wood-btn ${confirmReset ? "ttd-btn-commit" : ""}`}
                  style={{ padding: "4px 12px", fontSize: "var(--ttd-text-xs)" }}
                  disabled={busy}
                  data-testid="btn-settings-reset-defaults"
                  onClick={handleResetDefaults}
                >
                  {confirmReset ? tx("Confirm Reset?", "Xác nhận đặt lại?", "确认恢复默认？") : tx("Reset to Defaults", "Đặt lại mặc định", "恢复默认设置")}
                </button>
                {confirmReset && (
                  <button type="button" className="ttd-wood-btn" style={{ padding: "4px 10px", fontSize: "var(--ttd-text-xs)" }} disabled={busy} onClick={() => setConfirmReset(false)}>
                    {tx("Cancel", "Hủy", "取消")}
                  </button>
                )}
              </div>
            </div>

            <div aria-hidden="true" style={{ width: 1, alignSelf: "stretch", backgroundColor: "var(--ttd-brass-dim)", opacity: 0.55 }} />

            <div style={{ display: "flex", flexDirection: "column", gap: 9 }}>
              {showGameplay && (
                <SettingsGameplaySection
                  settings={settings}
                  summary={summary}
                  busy={busy}
                  sectionStyle={SETTINGS_SECTION_STYLE}
                  tx={tx}
                  onPatchSettings={patchSettingsLive}
                />
              )}

              {showAudio && (
                <section style={SETTINGS_SECTION_STYLE} aria-label={tx("Audio Settings", "Cài đặt âm thanh", "音频设置")}>
                  <SettingsSectionHeading>{tx("Audio", "Âm thanh", "音频")}</SettingsSectionHeading>
                  <SettingsSwitchRow
                    label={tx("Mute all audio", "Tắt toàn bộ âm thanh", "全部静音")}
                    checked={settings.audio_mute}
                    disabled={busy}
                    stateLabel={onOff(settings.audio_mute)}
                    testId="btn-settings-mute"
                    ariaLabel={tx("Mute all audio", "Tắt toàn bộ âm thanh", "全部静音")}
                    onChange={(nextMute) => {
                      audioEngine.setMasterMute(nextMute);
                      onPatchSettings(partialSettingsPatch({ audio_mute: nextMute }));
                    }}
                  />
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
                      <SettingsSliderRow
                        key={bus}
                        label={`${tx(bl[0], bl[1], bl[2])} ${tx("volume", "âm lượng", "音量")}`}
                        value={val}
                        min={0}
                        max={100}
                        step={1}
                        displayText={`${val}%`}
                        disabled={busy}
                        testId={`slider-audio-${bus.toLowerCase()}`}
                        onChange={(pct) => { setDraft(draftKey, pct); audioEngine.setBusVolumePct(bus, pct); playSliderTick(); }}
                        onCommit={commitBus}
                      />
                    );
                  })}
                  <SettingsAudioDuckingRows engine={audioEngine} disabled={busy} resetVersion={duckResetSeq} tx={tx} onOff={onOff} />
                </section>
              )}

              {showRetreat && (
                <SettingsRetreatSection
                  busy={busy} hasActiveWorld={hasActiveWorld} wakeOnEvent={wakeOnEvent} wakeOnSeasonCap={wakeOnSeasonCap}
                  granularWake={granularWake} maxRetreatSeasonsDraft={maxRetreatSeasonsDraft} wakeStatus={wakeStatus}
                  sectionStyle={SETTINGS_SECTION_STYLE} tx={tx}
                  onChangeWakeOnEvent={setWakeOnEvent} onChangeWakeOnSeasonCap={setWakeOnSeasonCap} onChangeGranularWake={setGranularWake}
                  onChangeMaxSeasonsDraft={setMaxRetreatSeasonsDraft}
                  onBlurMaxSeasons={() => setMaxRetreatSeasonsDraft(String(parseClampedRetreatSeasons(maxRetreatSeasonsDraft)))}
                  onApply={() => {
                    if (!hasActiveWorld) return;
                    const clampedSeasons = parseClampedRetreatSeasons(maxRetreatSeasonsDraft);
                    setMaxRetreatSeasonsDraft(String(clampedSeasons));
                    const reqSeq = ++wakeReqSeqRef.current;
                    void dispatchWindowCommand({
                      kind: "set_retreat_wake_prefs", wake_on_event: wakeOnEvent, wake_on_season_cap: wakeOnSeasonCap, max_seasons: clampedSeasons,
                      wake_quest_deadline: granularWake.quest_deadline, wake_watched_auction: granularWake.watched_auction,
                      wake_upkeep_shortfall: granularWake.upkeep_shortfall, wake_heart_demon: granularWake.heart_demon,
                      wake_open_secret_realm: granularWake.open_secret_realm, wake_ripe_herb: granularWake.ripe_herb,
                    }).then((res) => {
                      if (openRef.current && wakeReqSeqRef.current === reqSeq) setWakeStatus(res.ok ? tx("Saved.", "Đã lưu.", "已保存。") : formatUserCommandError(res, lang));
                    });
                  }}
                />
              )}
            </div>
          </div>
        )}
      </RosewoodModalFrame>
    </div>
  );

  return typeof document !== "undefined" ? createPortal(modalNode, document.body) : modalNode;
}
