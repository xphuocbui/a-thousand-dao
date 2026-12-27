/**
 * Shared warm-parchment Song-Ming controls & Tooltip settings sub-section for
 * `SettingsModal.tsx` (`V20` M-ST-01..03). Provides dark-mahogany `<WoodSelect>`,
 * gold-accented `<SettingsSliderRow>`, `<SettingsSwitchRow>` (backed by `<CapsuleSwitch>`),
 * `<SettingsSectionHeading>`, and `<SettingsTooltipSubSection>`.
 * Strictly zero raw `#hex` literals and zero native `<input type="checkbox">`.
 */

import type { CSSProperties, ReactNode } from "react";
import type { SettingsView } from "@ttd/bridge-types";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
import { LOCK_LABELS, LOCK_MODES } from "./settings_helpers.js";

export interface WoodSelectOption {
  readonly value: string;
  readonly label: string;
  readonly testId?: string;
  readonly title?: string;
}

export interface WoodSelectProps {
  readonly value: string;
  readonly options: readonly WoodSelectOption[];
  readonly disabled?: boolean;
  readonly ariaLabel: string;
  readonly testId?: string;
  readonly width?: number | string;
  readonly onChange: (next: string) => void;
}

export const SETTINGS_SECTION_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 4,
};

export const SETTINGS_ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  minHeight: 24,
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-ink-dark)",
};

export const SETTINGS_TITLE_STYLE: CSSProperties = {
  margin: "0 0 2px 0",
  paddingBottom: 3,
  borderBottom: "1px solid var(--ttd-parchment-border)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  letterSpacing: "0.08em",
  textTransform: "uppercase",
  color: "var(--ttd-ink-gilt)",
};

const WOOD_SELECT_STYLE: CSSProperties = {
  height: 25,
  padding: "1px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  cursor: "pointer",
  minWidth: 112,
};

const SLIDER_VALUE_STYLE: CSSProperties = {
  width: 44,
  textAlign: "right",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  color: "var(--ttd-ink-gilt)",
  fontVariantNumeric: "tabular-nums",
  flexShrink: 0,
};

/** Small-caps antique-gilt section heading matching v1 `28_menu_settings.png`. */
export function SettingsSectionHeading({ children }: { readonly children: ReactNode }) {
  return <h3 style={SETTINGS_TITLE_STYLE}>{children}</h3>;
}

/** Carved dark-mahogany dropdown selector matching v1 `OptionButton`. */
export function WoodSelect({
  value,
  options,
  disabled = false,
  ariaLabel,
  testId,
  width,
  onChange,
}: WoodSelectProps) {
  return (
    <select
      aria-label={ariaLabel}
      data-testid={testId}
      disabled={disabled}
      value={value}
      style={{
        ...WOOD_SELECT_STYLE,
        ...(width !== undefined ? { width } : {}),
        opacity: disabled ? 0.65 : 1,
        cursor: disabled ? "not-allowed" : "pointer",
      }}
      onChange={(ev) => onChange(ev.target.value)}
    >
      {options.map((opt) => (
        <option
          key={opt.value}
          value={opt.value}
          {...(opt.title !== undefined ? { title: opt.title } : {})}
          {...(opt.testId !== undefined ? { "data-testid": opt.testId } : {})}
        >
          {opt.label}
        </option>
      ))}
    </select>
  );
}

export interface SettingsSwitchRowProps {
  readonly label: ReactNode;
  readonly checked: boolean;
  readonly disabled?: boolean;
  readonly testId?: string;
  readonly ariaLabel?: string;
  readonly stateLabel?: string;
  readonly prefix?: ReactNode;
  readonly onChange: (next: boolean) => void;
}

/** Warm-parchment row with right-aligned `<CapsuleSwitch>` (`38x20` pill track). */
export function SettingsSwitchRow({
  label,
  checked,
  disabled = false,
  testId,
  ariaLabel,
  stateLabel,
  prefix,
  onChange,
}: SettingsSwitchRowProps) {
  return (
    <div style={SETTINGS_ROW_STYLE}>
      <span style={{ flex: 1, minWidth: 0, lineHeight: 1.25 }}>{label}</span>
      <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexShrink: 0 }}>
        {prefix}
        {stateLabel !== undefined && (
          <span
            style={{
              fontSize: "var(--ttd-text-xs)",
              color: checked ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-muted)",
              minWidth: 20,
              textAlign: "right",
            }}
          >
            {stateLabel}
          </span>
        )}
        <CapsuleSwitch
          checked={checked}
          disabled={disabled}
          {...(testId !== undefined ? { testId } : {})}
          {...(ariaLabel !== undefined ? { ariaLabel } : {})}
          onChange={onChange}
        />
      </div>
    </div>
  );
}

export interface SettingsSliderRowProps {
  readonly label: string;
  readonly value: number;
  readonly min: number;
  readonly max: number;
  readonly step: number;
  readonly displayText: string;
  readonly disabled?: boolean;
  readonly testId: string;
  readonly labelWidth?: number;
  readonly onChange: (next: number) => void;
  readonly onCommit: (next: number) => void;
}

/** Compact brass-accented range slider row with tabular right-aligned readout. */
export function SettingsSliderRow({
  label,
  value,
  min,
  max,
  step,
  displayText,
  disabled = false,
  testId,
  labelWidth = 128,
  onChange,
  onCommit,
}: SettingsSliderRowProps) {
  const pct = max > min ? Math.max(0, Math.min(100, ((value - min) / (max - min)) * 100)) : 0;
  const rangeStyle = {
    flex: 1,
    minWidth: 80,
    accentColor: "var(--ttd-brass-bright)",
    cursor: disabled ? "not-allowed" : "pointer",
    "--range-pct": `${pct.toFixed(1)}%`,
  } as CSSProperties;
  return (
    <label style={{ ...SETTINGS_ROW_STYLE, minHeight: 22 }}>
      <span style={{ width: labelWidth, flexShrink: 0 }}>{label}</span>
      <input
        type="range"
        min={min}
        max={max}
        step={step}
        disabled={disabled}
        value={value}
        style={rangeStyle}
        data-testid={testId}
        onChange={(ev) => onChange(Number(ev.target.value))}
        onPointerUp={(ev) => onCommit(Number(ev.currentTarget.value))}
        onKeyUp={(ev) => onCommit(Number(ev.currentTarget.value))}
        onBlur={(ev) => onCommit(Number(ev.currentTarget.value))}
      />
      <span style={SLIDER_VALUE_STYLE}>{displayText}</span>
    </label>
  );
}

export interface SettingsTooltipSubSectionProps {
  readonly settings: SettingsView;
  readonly busy: boolean;
  readonly tx: (en: string, vi: string, zh: string) => string;
  readonly onOff: (v: boolean) => string;
  readonly getDraft: (key: string, fallback: number) => number;
  readonly onDraftChange: (key: string, next: number) => void;
  readonly onCommitField: (key: string, stored: number, next: number) => void;
  readonly onToggleLockMode: (mode: string) => void;
}

/** Tooltip timing sliders and capsule lock-gesture toggles for Left Column. */
export function SettingsTooltipSubSection({
  settings,
  busy,
  tx,
  onOff,
  getDraft,
  onDraftChange,
  onCommitField,
  onToggleLockMode,
}: SettingsTooltipSubSectionProps) {
  const rows = [
    ["tooltip_delay", tx("Tooltip delay", "Độ trễ hiện", "悬停延迟"), 0, 2, 0.1, settings.tooltip_delay, "slider-tooltip-delay", "s"],
    ["tooltip_lock_delay", tx("Tooltip lock delay", "Độ trễ khóa", "锁定延迟"), 0.5, 3, 0.1, settings.tooltip_lock_delay, "slider-tooltip-lock-delay", "s"],
    ["tooltip_close_grace", tx("Tooltip close grace", "Độ trễ ẩn", "关闭宽限"), 0.3, 2, 0.1, Math.max(0.3, settings.tooltip_close_grace), "slider-tooltip-close-grace", "s"],
    ["tooltip_warm_window", tx("Warm window", "Cửa sổ giữ ấm", "连读窗口"), 0, 2, 0.1, settings.tooltip_warm_window, "slider-tooltip-warm", "s"],
    ["tooltip_depth_max", tx("Max nesting depth", "Số tầng lồng tối đa", "最大嵌套层数"), 1, 5, 1, Math.min(5, Math.max(1, settings.tooltip_depth_max)), "slider-tooltip-depth-max", ""],
  ] as const;

  return (
    <div style={{ ...SETTINGS_SECTION_STYLE, marginTop: 2 }}>
      {rows.map(([key, labelText, min, max, step, stored, testId, suffix]) => {
        const val = getDraft(key, stored);
        return (
          <SettingsSliderRow
            key={key}
            label={labelText}
            value={val}
            min={min}
            max={max}
            step={step}
            displayText={suffix === "s" ? `${val.toFixed(2)} s` : String(val)}
            disabled={busy}
            testId={testId}
            onChange={(v) => onDraftChange(key, v)}
            onCommit={(next) => onCommitField(key, stored, next)}
          />
        );
      })}
      {LOCK_MODES.map((mode) => {
        const ml = LOCK_LABELS[mode] ?? [mode, mode, mode];
        const active = settings.tooltip_lock.includes(mode);
        const rowLabel =
          mode === "timer"
            ? tx("Tooltips lock after the delay", "Khóa chú giải sau độ trễ", "悬停延迟后锁定提示")
            : mode === "middle"
              ? tx("Tooltips lock on middle click", "Khóa chú giải bằng nút giữa", "中键点击锁定提示")
              : tx("Tooltips lock on a click", "Khóa chú giải khi nhấp chuột", "点击锁定提示");
        return (
          <SettingsSwitchRow
            key={mode}
            label={rowLabel}
            checked={active}
            disabled={busy}
            stateLabel={onOff(active)}
            testId={`btn-tooltip-lock-${mode}`}
            ariaLabel={tx(ml[0], ml[1], ml[2])}
            onChange={() => onToggleLockMode(mode)}
          />
        );
      })}
    </div>
  );
}
