/**
 * Accessibility/Display & Retreat Wake Preferences sections for `SettingsModal.tsx`
 * (`V20` M-ST-02..05, `M-SH-05`).
 * Zero native `<input type="checkbox">` — all booleans use `<CapsuleSwitch>`.
 */

import type { CSSProperties } from "react";
import type { SettingsPatch, SettingsView, WorldSummaryView } from "@ttd/bridge-types";
import { useWindowQuery } from "../components/window_runtime.js";
import { useActiveWindowTooltipRootKey } from "../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../components/use_tooltip_trigger.js";
import {
  UI_SCALE_STEPS,
  WINDOW_MODE_OPTIONS,
  applyDisplayPrefsToDocument,
  applyWebWindowMode,
  clampUiScale,
  normalizeFighterStyleValue,
  partialSettingsPatch,
  patchPersistedSettings,
  type DisplayWindowMode,
} from "./settings_helpers.js";
import {
  SETTINGS_ROW_STYLE,
  SettingsSectionHeading,
  SettingsSwitchRow,
  WoodSelect,
} from "./SettingsControls.js";
import {
  RETREAT_WAKE_PREF_SPECS,
  granularWakeFromSummary,
  readGranularWakePrefs,
  saveGranularWakePrefs,
  withMasterWake,
  type RetreatWakePrefsMap,
} from "../overlays/focus_comparison_helpers.js";
import { getSharedFighterRegistry, type FighterRegistry } from "../../render/fight/living/fighter_registry.js";
import { useEffect, useRef, useState } from "react";

export interface SettingsAccessDisplaySectionProps {
  readonly settings: SettingsView;
  readonly busy: boolean;
  readonly isDesktop: boolean;
  readonly uiScale: number;
  readonly windowMode: DisplayWindowMode;
  readonly sectionStyle: CSSProperties;
  readonly tx: (en: string, vi: string, zh: string) => string;
  readonly onPatchSettings: (patch: SettingsPatch) => void;
  readonly onUiScaleChange: (scale: number, dirty: boolean) => void;
  readonly onWindowModeChange: (mode: DisplayWindowMode) => void;
  readonly onSliderTick: () => void;
}

export type ChibiCoverage = ReturnType<FighterRegistry["getStyleCoverage"]>;

/** Chibi option label: badged as a preview, with its roster count once known, until every fighter has Chibi art. */
export function chibiOptionLabel(
  tx: (en: string, vi: string, zh: string) => string,
  coverage: ChibiCoverage | null,
): string {
  const base = tx("Chibi", "Chibi", "Q版");
  if (coverage !== null && !coverage.isPreview) return base;
  const count = coverage !== null ? ` · ${coverage.covered}/${coverage.total}` : "";
  return `${base} (${tx("Preview", "Thử nghiệm", "预览")}${count})`;
}

/** Chibi roster coverage from the shared fighter manifest, or `null` until it has loaded. */
function useChibiCoverage(): ChibiCoverage | null {
  const [coverage, setCoverage] = useState<ChibiCoverage | null>(null);
  useEffect(() => {
    let mounted = true;
    void getSharedFighterRegistry().then((reg) => {
      if (mounted && reg.isLoaded()) setCoverage(reg.getStyleCoverage("chibi"));
    });
    return () => { mounted = false; };
  }, []);
  return coverage;
}

/** Accessibility, Display Mode, VSync, Fighter Style & UI Scale controls in Left Column. */
export function SettingsAccessDisplaySection({
  settings,
  busy,
  isDesktop,
  uiScale,
  windowMode,
  sectionStyle,
  tx,
  onPatchSettings,
  onUiScaleChange,
  onWindowModeChange,
  onSliderTick,
}: SettingsAccessDisplaySectionProps) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  const chibiCoverage = useChibiCoverage();
  const onOff = (v: boolean): string => (v ? tx("on", "bật", "开") : tx("off", "tắt", "关"));
  const uiScalePct = Math.max(0, Math.min(100, ((uiScale - 75) / (150 - 75)) * 100));
  const fighterStyleValue = normalizeFighterStyleValue(settings.fighter_style) ?? "style_c";
  const fighterStyleLabel = tx("Fighter style", "Kiểu hình chiến đấu", "斗法形象风格");
  const fighterStyleTipProps = createTooltipTriggerProps(
    {
      entityKey: "ui:settings:fighter_style_tip",
      inlineFallback: buildInlineTooltip(
        "ui:settings:fighter_style_tip",
        fighterStyleLabel,
        tx(
          "Painted matches character portraits; Chibi uses compact RPG sprites and is a preview that covers only part of the roster. A duel always uses one style: if either fighter has no Chibi art, both are Painted; if either has no fighter art at all, both use portrait cards.",
          "Hội họa đồng bộ với chân dung nhân vật; Chibi dùng hình RPG thu nhỏ, đang thử nghiệm và mới có cho một phần nhân vật. Mỗi trận chỉ dùng một kiểu hình: nếu một bên chưa có hình Chibi, cả hai hiển thị Hội họa; nếu một bên chưa có hình chiến đấu nào, cả hai dùng khung chân dung.",
          "写实绘像与角色肖像风格一致；Q版采用精致缩小形象，目前为预览，仅覆盖部分角色。每场斗法只用一种风格：任一方没有Q版形象时，双方均显示写实绘像；任一方没有任何战斗形象时，双方均使用肖像画框。",
        ),
      ),
      placement: "top-left",
    },
    activeTipKey,
  );

  return (
    <section
      style={sectionStyle}
      aria-label={tx("Accessibility and Display", "Trợ năng & Hiển thị", "无障碍与显示")}
    >
      <div style={SETTINGS_ROW_STYLE}>
        <span>{tx("UI scale", "Tỉ lệ giao diện", "界面缩放")}</span>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <input
            type="range"
            min={75}
            max={150}
            step={5}
            list="ttd-ui-scale-steps"
            disabled={busy}
            value={uiScale}
            aria-label={tx("UI Text Scale", "Tỉ lệ chữ giao diện", "界面文字缩放")}
            style={{ width: 74, accentColor: "var(--ttd-brass-bright)", "--range-pct": `${uiScalePct.toFixed(1)}%` } as CSSProperties}
            data-testid="slider-ui-scale"
            onChange={(ev) => {
              const nextScale = clampUiScale(Number(ev.target.value));
              onUiScaleChange(nextScale, true);
              applyDisplayPrefsToDocument({ ui_scale: nextScale });
              onSliderTick();
            }}
            onPointerUp={(ev) => {
              const s = clampUiScale(Number(ev.currentTarget.value));
              onUiScaleChange(s, false);
              void patchPersistedSettings({ ui_scale: s });
            }}
            onKeyUp={(ev) => {
              const s = clampUiScale(Number(ev.currentTarget.value));
              onUiScaleChange(s, false);
              void patchPersistedSettings({ ui_scale: s });
            }}
            onBlur={(ev) => {
              const s = clampUiScale(Number(ev.currentTarget.value));
              onUiScaleChange(s, false);
              void patchPersistedSettings({ ui_scale: s });
            }}
          />
          <datalist id="ttd-ui-scale-steps">
            {UI_SCALE_STEPS.map((st) => (
              <option key={st} value={st} />
            ))}
          </datalist>
          <WoodSelect
            value={String(UI_SCALE_STEPS.includes(uiScale) ? uiScale : 100)}
            disabled={busy}
            width={88}
            ariaLabel={tx("UI scale preset", "Mức tỉ lệ giao diện", "界面缩放预设")}
            testId="select-ui-scale"
            options={UI_SCALE_STEPS.map((st) => ({
              value: String(st),
              label: `${st} %`,
              testId: `btn-ui-scale-${st}`,
            }))}
            onChange={(raw) => {
              const st = clampUiScale(Number(raw));
              onUiScaleChange(st, false);
              applyDisplayPrefsToDocument({ ui_scale: st });
              void patchPersistedSettings({ ui_scale: st });
            }}
          />
        </div>
      </div>

      <div style={SETTINGS_ROW_STYLE}>
        <span>{tx("Display mode", "Chế độ hiển thị", "显示模式")}</span>
        <WoodSelect
          value={windowMode}
          disabled={busy}
          width={142}
          ariaLabel={tx("Display mode", "Chế độ cửa sổ", "窗口模式")}
          testId="select-window-mode"
          options={WINDOW_MODE_OPTIONS.map((opt) => ({
            value: opt.id,
            label: tx(opt.en, opt.vi, opt.zh),
            testId: `btn-window-mode-${opt.id}`,
            ...(!isDesktop && opt.id !== "fullscreen"
              ? { title: tx("Desktop app only (exits fullscreen on Web)", "Chỉ bản Desktop", "仅桌面版") }
              : {}),
          }))}
          onChange={(raw) => {
            const nextMode = raw as DisplayWindowMode;
            onWindowModeChange(nextMode);
            if (!isDesktop) applyWebWindowMode(nextMode);
            void patchPersistedSettings({ window_mode: nextMode });
          }}
        />
      </div>

      <SettingsSwitchRow
        label={
          <span>
            {tx("VSync", "Đồng bộ dọc (VSync)", "垂直同步")}
            <span style={{ marginLeft: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {isDesktop
                ? tx("(Restart)", "(Khởi động lại)", "（需重启）")
                : tx("(Desktop)", "(Bản Desktop)", "（仅桌面版）")}
            </span>
          </span>
        }
        checked={settings.vsync}
        disabled={busy || !isDesktop}
        stateLabel={onOff(settings.vsync)}
        testId="toggle-vsync"
        ariaLabel={tx("VSync", "Đồng bộ dọc", "垂直同步")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ vsync: next }))}
      />

      <SettingsSwitchRow
        label={tx("Reduced motion", "Giảm chuyển động", "减少动态效果")}
        checked={settings.reduced_motion}
        disabled={busy}
        stateLabel={onOff(settings.reduced_motion)}
        testId="toggle-reduced-motion"
        ariaLabel={tx("Reduced motion", "Giảm chuyển động", "减少动态效果")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ reduced_motion: next }))}
      />

      <SettingsSwitchRow
        label={tx("Colourblind mode", "Chế độ mù màu", "色盲友好配色")}
        checked={settings.colorblind}
        disabled={busy}
        stateLabel={onOff(settings.colorblind)}
        testId="toggle-colorblind"
        ariaLabel={tx("Color-Blind Palette", "Bảng màu mù màu", "色盲友好配色")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ colorblind: next }))}
      />

      <div style={SETTINGS_ROW_STYLE}>
        <span
          tabIndex={0}
          style={{ display: "inline-flex", alignItems: "center", gap: 4, cursor: "help" }}
          data-testid="label-fighter-style"
          {...fighterStyleTipProps}
        >
          <span>{fighterStyleLabel}</span>
          <span aria-hidden="true" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            (?)
          </span>
        </span>
        <WoodSelect
          value={fighterStyleValue}
          disabled={busy}
          width={208}
          ariaLabel={fighterStyleLabel}
          testId="select-fighter-style"
          options={[
            { value: "style_c", label: tx("Painted", "Hội họa", "写实绘像"), testId: "btn-fighter-style_c" },
            { value: "chibi", label: chibiOptionLabel(tx, chibiCoverage), testId: "btn-fighter-chibi" },
          ]}
          onChange={(raw) => {
            const norm = normalizeFighterStyleValue(raw);
            if (norm !== null) {
              onPatchSettings(partialSettingsPatch({ fighter_style: norm }));
            }
          }}
        />
      </div>
    </section>
  );
}

export interface SettingsRetreatSectionProps {
  readonly busy: boolean;
  readonly hasActiveWorld: boolean;
  readonly wakeOnEvent: boolean;
  readonly wakeOnSeasonCap: boolean;
  readonly maxRetreatSeasonsDraft: string;
  readonly wakeStatus: string | null;
  readonly granularWake?: RetreatWakePrefsMap;
  readonly sectionStyle: CSSProperties;
  readonly tx: (en: string, vi: string, zh: string) => string;
  readonly onChangeWakeOnEvent: (v: boolean) => void;
  readonly onChangeWakeOnSeasonCap: (v: boolean) => void;
  readonly onChangeGranularWake?: (next: RetreatWakePrefsMap) => void;
  readonly onChangeMaxSeasonsDraft: (v: string) => void;
  readonly onBlurMaxSeasons: () => void;
  readonly onApply: () => void;
}

/**
 * Settings dialogs holding unapplied wake edits, with the save's keys they were made against. The settings
 * filter unmounts this section while its dialog stays open, so the edits must outlive the component.
 */
const dirtyModalSavedWake = new WeakMap<Element, string>();

/** Compact per-save Retreat Wake Preferences section using `<CapsuleSwitch>` (zero native checkboxes). */
export function SettingsRetreatSection({
  busy,
  hasActiveWorld,
  wakeOnEvent,
  wakeOnSeasonCap,
  maxRetreatSeasonsDraft,
  wakeStatus,
  granularWake: granularWakeProp,
  sectionStyle,
  tx,
  onChangeWakeOnEvent,
  onChangeWakeOnSeasonCap,
  onChangeGranularWake,
  onChangeMaxSeasonsDraft,
  onBlurMaxSeasons,
  onApply,
}: SettingsRetreatSectionProps) {
  const onOff = (v: boolean): string => (v ? tx("on", "bật", "开") : tx("off", "tắt", "关"));
  const [localGranularWake, setLocalGranularWake] = useState<RetreatWakePrefsMap>(readGranularWakePrefs);
  const granularWake = granularWakeProp ?? localGranularWake;
  const applyGranular = (next: RetreatWakePrefsMap): void => {
    setLocalGranularWake(next);
    onChangeGranularWake?.(next);
  };
  const sectionRef = useRef<HTMLElement | null>(null);
  const ownerModal = (): Element | null => sectionRef.current?.closest('[data-testid="settings-modal"]') ?? null;
  const editGranular = (next: RetreatWakePrefsMap): void => {
    editedRef.current = true;
    const modal = ownerModal();
    if (modal !== null) dirtyModalSavedWake.set(modal, savedWake ?? "");
    applyGranular(next);
    onChangeWakeOnEvent(Object.values(next).some(Boolean));
  };

  // Show the loaded save's six keys, not the last ones used on this device, until the player edits them.
  const summaryQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>(
    "settings_retreat_wake",
    { kind: "world_summary" },
    hasActiveWorld,
  );
  const editedRef = useRef(false);
  const savedWake = summaryQuery.data === null ? null : JSON.stringify(granularWakeFromSummary(summaryQuery.data, readGranularWakePrefs()));
  const applyGranularRef = useRef(applyGranular);
  applyGranularRef.current = applyGranular;
  const onChangeWakeOnEventRef = useRef(onChangeWakeOnEvent);
  onChangeWakeOnEventRef.current = onChangeWakeOnEvent;
  useEffect(() => {
    if (savedWake === null || editedRef.current) return;
    const modal = ownerModal();
    if (modal !== null && dirtyModalSavedWake.get(modal) === savedWake) return;
    if (modal !== null) dirtyModalSavedWake.delete(modal);
    const saved = JSON.parse(savedWake) as RetreatWakePrefsMap;
    applyGranularRef.current(saved);
    onChangeWakeOnEventRef.current(Object.values(saved).some(Boolean));
  }, [savedWake]);

  return (
    <section
      ref={sectionRef}
      style={sectionStyle}
      aria-label={tx("Retreat Wake Preferences", "Tùy chọn thức tỉnh bế quan", "闭关苏醒偏好")}
    >
      <SettingsSectionHeading>{tx("Retreat Wake Preferences", "Thức tỉnh bế quan", "闭关苏醒偏好")}</SettingsSectionHeading>
      {!hasActiveWorld && (
        <div
          style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}
          data-testid="retreat-wake-no-world"
        >
          {tx(
            "Load or start a world to edit per-save retreat prefs.",
            "Tải hoặc mở thế giới để chỉnh tùy chọn bế quan.",
            "请先载入或开始世界以调整闭关设置。",
          )}
        </div>
      )}
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", gap: 8 }}>
        <SettingsSwitchRow
          label={tx("Wake on event", "Tỉnh khi có biến cố", "遇事件苏醒")}
          checked={wakeOnEvent}
          disabled={busy || !hasActiveWorld}
          stateLabel={onOff(wakeOnEvent)}
          testId="toggle-retreat-wake-event"
          ariaLabel={tx("Wake on blocking event", "Thức tỉnh khi có biến cố", "遇重大事件苏醒")}
          onChange={(next) => editGranular(withMasterWake(granularWake, next))}
        />
        <SettingsSwitchRow
          label={tx("Wake on cap", "Tỉnh khi hết hạn", "达上限苏醒")}
          checked={wakeOnSeasonCap}
          disabled={busy || !hasActiveWorld}
          stateLabel={onOff(wakeOnSeasonCap)}
          testId="toggle-retreat-wake-cap"
          ariaLabel={tx("Wake on season cap", "Thức tỉnh khi hết hạn mùa", "达上限季数苏醒")}
          onChange={onChangeWakeOnSeasonCap}
        />
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1fr)", columnGap: 8, rowGap: 2, paddingTop: 2 }} data-testid="settings-retreat-granular-prefs">
        {RETREAT_WAKE_PREF_SPECS.map((spec) => {
          const label = tx(spec.en, spec.vi, spec.zh);
          return (
            <SettingsSwitchRow
              key={spec.key}
              label={label}
              checked={granularWake[spec.key]}
              disabled={busy || !hasActiveWorld}
              testId={`toggle-wake-pref-${spec.key}`}
              ariaLabel={label}
              onChange={(next) => editGranular({ ...granularWake, [spec.key]: next })}
            />
          );
        })}
      </div>
      <div style={{ ...SETTINGS_ROW_STYLE, gap: 6 }}>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <span>{tx("Max seasons", "Tối đa (mùa)", "最长季数")}</span>
          <input
            type="number"
            className="ttd-input"
            style={{ width: 64, height: 24, padding: "1px 6px" }}
            min={1}
            max={200}
            disabled={busy || !hasActiveWorld}
            value={maxRetreatSeasonsDraft}
            data-testid="input-retreat-max-seasons"
            onChange={(ev) => onChangeMaxSeasonsDraft(ev.target.value)}
            onBlur={onBlurMaxSeasons}
          />
        </label>
        <span
          style={{ flex: 1, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}
          data-testid="settings-wake-status"
        >
          {wakeStatus ?? ""}
        </span>
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
          disabled={busy || !hasActiveWorld}
          data-testid="btn-apply-retreat-wake"
          onClick={() => {
            editedRef.current = false;
            const modal = ownerModal();
            if (modal !== null) dirtyModalSavedWake.delete(modal);
            saveGranularWakePrefs(granularWake);
            onApply();
          }}
        >
          {tx("Apply", "Lưu", "保存")}
        </button>
      </div>
    </section>
  );
}
