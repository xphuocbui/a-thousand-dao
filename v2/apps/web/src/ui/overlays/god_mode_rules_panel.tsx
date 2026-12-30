/**
 * Storyteller Rules section for `GodModeWorldForgeTab` (CRITICAL #4, `god_mode_drawer.gd:7954-8150`).
 *
 * Renders:
 * - 4 Storyteller preset chips (`standard`, `peaceful_dao`, `turbulent_jianghu`, `cataclysmic_chaos`) with descriptions
 * - All 6 synced slider + numeric spinbox dials (`mortality_mult`, `breakthrough_mult`, `qi_mult`,
 *   `war_mult`, `arc_tempo_mult`, `crisis_freq_mult`) with bounds from `assets/data/observer_mode.json`
 * - `ChkBypassCaps` with Cancel-first confirmation dialog
 * - `Reset 1.0×` and `Apply Rules` dispatching `Command::SetStorytellerRules`
 */

import { useState } from "react";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
import {
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../components/index.js";
import type { GodInterventionLogEntry } from "./god_mode_state_store.js";
import { STORYTELLER_PRESETS, normalizeStorytellerPresetId } from "./storyteller_presets.js";

export type StorytellerDialKey =
  | "mortality_mult"
  | "breakthrough_mult"
  | "qi_mult"
  | "war_mult"
  | "arc_tempo_mult"
  | "crisis_freq_mult";

export interface StorytellerDialSpec {
  readonly key: StorytellerDialKey;
  readonly min: number;
  readonly max: number;
  readonly step: number;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

export const STORYTELLER_DIAL_SPECS: readonly StorytellerDialSpec[] = [
  { key: "mortality_mult", min: 0.5, max: 2.0, step: 0.05, en: "Mortality Rate", vi: "Tỷ lệ tử vong", zh: "死亡率倍率" },
  { key: "breakthrough_mult", min: 0.5, max: 2.0, step: 0.05, en: "Breakthrough Odds", vi: "Tỷ lệ đột phá", zh: "破境机率" },
  { key: "qi_mult", min: 0.5, max: 2.0, step: 0.05, en: "Ambient Spirit Qi", vi: "Linh khí thiên địa", zh: "天地灵气" },
  { key: "war_mult", min: 0.5, max: 2.0, step: 0.05, en: "Sect War Tempo", vi: "Nhịp chiến tranh", zh: "宗战频度" },
  { key: "arc_tempo_mult", min: 0.5, max: 2.5, step: 0.05, en: "Drama Arc Tempo", vi: "Nhịp biến cố", zh: "剧情节奏" },
  { key: "crisis_freq_mult", min: 0.5, max: 2.5, step: 0.05, en: "Crisis Frequency", vi: "Tần suất đại kiếp", zh: "危机频次" },
];

export const STORYTELLER_PRESET_VALUES: Readonly<Record<string, Readonly<Record<StorytellerDialKey, number>>>> = {
  standard: { mortality_mult: 1.0, breakthrough_mult: 1.0, qi_mult: 1.0, war_mult: 1.0, arc_tempo_mult: 1.0, crisis_freq_mult: 1.0 },
  peaceful_dao: { mortality_mult: 0.7, breakthrough_mult: 1.15, qi_mult: 1.15, war_mult: 0.5, arc_tempo_mult: 0.85, crisis_freq_mult: 0.5 },
  turbulent_jianghu: { mortality_mult: 1.25, breakthrough_mult: 1.1, qi_mult: 1.0, war_mult: 1.45, arc_tempo_mult: 1.5, crisis_freq_mult: 1.45 },
  cataclysmic_chaos: { mortality_mult: 1.75, breakthrough_mult: 1.35, qi_mult: 1.3, war_mult: 2.0, arc_tempo_mult: 2.2, crisis_freq_mult: 2.4 },
};

/** The drawer's command runner; `logMeta` adds the command to the Ripples log once it succeeds. */
export type GodRunAction = (
  fn: () => Promise<WindowCommandResult>,
  okSfx?: string,
  logMeta?: Pick<GodInterventionLogEntry, "op" | "category" | "opLabel">,
) => Promise<void>;

export interface GodModeRulesPanelProps {
  readonly lang: UiLang;
  readonly currentPreset: string;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly onRunAction: GodRunAction;
}

export function GodModeRulesPanel({
  lang,
  currentPreset,
  busyCmd,
  sandboxOn,
  onRunAction,
}: GodModeRulesPanelProps) {
  const initialCanon = normalizeStorytellerPresetId(currentPreset) ?? "standard";
  const [preset, setPreset] = useState<string>(initialCanon);
  const [dials, setDials] = useState<Record<StorytellerDialKey, number>>(() => ({
    ...(STORYTELLER_PRESET_VALUES[initialCanon] ?? STORYTELLER_PRESET_VALUES.standard!),
  }));
  const [bypassCaps, setBypassCaps] = useState(false);
  const [confirmBypass, setConfirmBypass] = useState(false);

  const selectedSpec = STORYTELLER_PRESETS.find((p) => p.preset_id === preset) ?? STORYTELLER_PRESETS[0]!;

  const applyPresetValues = (presetId: string): void => {
    setPreset(presetId);
    const vals = STORYTELLER_PRESET_VALUES[presetId] ?? STORYTELLER_PRESET_VALUES.standard!;
    setDials({ ...vals });
  };

  const updateDial = (key: StorytellerDialKey, min: number, max: number, raw: number): void => {
    if (!Number.isFinite(raw)) return;
    const clamped = Math.round(Math.max(min, Math.min(max, raw)) * 100) / 100;
    setDials((prev) => ({ ...prev, [key]: clamped }));
  };

  const handleReset = (): void => {
    setPreset("standard");
    setDials({ ...STORYTELLER_PRESET_VALUES.standard! });
    setBypassCaps(false);
    setConfirmBypass(false);
  };

  const handleApplyRules = (): void => {
    const overrides: Record<string, string> = {};
    for (const spec of STORYTELLER_DIAL_SPECS) {
      overrides[spec.key] = dials[spec.key].toFixed(2);
    }
    overrides["bypass_caps"] = bypassCaps ? "true" : "false";
    void onRunAction(
      () => dispatchWindowCommand({ kind: "set_storyteller_rules", preset, overrides }),
      undefined,
      // The host logs no event for this command, so Ripples only knows about it from here.
      { op: "set_storyteller_rules", category: "forge", opLabel: uiText(lang, "Storyteller Rules", "Luật Kể Chuyện", "说书人法则") },
    );
  };

  return (
    <details open style={{ borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", overflow: "hidden" }} data-testid="god-storyteller-rules-panel">
      <summary style={{ padding: "6px 8px", backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-compact)", fontWeight: 700, cursor: "pointer", listStyle: "none", borderBottom: "1px solid var(--ttd-brass-line)" }}>
        {uiText(lang, "Storyteller Rules & World Dials", "Luật Kể Chuyện & Thông Số Thế Giới", "说书人法则与世界倍率")}
      </summary>
      <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 7 }}>
        {/* 4 Preset Chips */}
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4 }}>
          {STORYTELLER_PRESETS.map((p) => (
            <button
              key={p.preset_id}
              type="button"
              aria-pressed={preset === p.preset_id}
              data-testid={`god-rules-preset-${p.preset_id}`}
              className={`ttd-v1-tab ${preset === p.preset_id ? "ttd-v1-tab-active" : ""}`}
              style={{ minHeight: 24, padding: "2px 6px", fontSize: "var(--ttd-text-xs)", justifyContent: "flex-start" }}
              onClick={() => applyPresetValues(p.preset_id)}
            >
              <img src={p.icon} alt="" width={12} height={12} />
              <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{uiText(lang, p.en, p.vi, p.zh)}</span>
            </button>
          ))}
        </div>
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.3 }}>
          {uiText(lang, selectedSpec.summaryEn, selectedSpec.summaryVi, selectedSpec.summaryZh)}
        </div>

        {/* 6 Synced Slider + Numeric SpinBox Dials */}
        <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
          {STORYTELLER_DIAL_SPECS.map((spec) => {
            const val = dials[spec.key];
            return (
              <div key={spec.key} style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
                  <span style={{ fontWeight: 600 }}>{uiText(lang, spec.en, spec.vi, spec.zh)}</span>
                  <span style={{ color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>{val.toFixed(2)}×</span>
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                  <input
                    type="range"
                    min={spec.min}
                    max={spec.max}
                    step={spec.step}
                    value={val}
                    data-testid={`god-dial-slider-${spec.key}`}
                    onChange={(ev) => updateDial(spec.key, spec.min, spec.max, Number.parseFloat(ev.target.value))}
                    style={{ flex: 1, accentColor: "var(--ttd-brass-bright)" }}
                  />
                  <input
                    type="number"
                    min={spec.min}
                    max={spec.max}
                    step={spec.step}
                    value={val}
                    data-testid={`god-dial-spin-${spec.key}`}
                    onChange={(ev) => updateDial(spec.key, spec.min, spec.max, Number.parseFloat(ev.target.value))}
                    style={{
                      width: "calc(56px * var(--ttd-ui-scale, 1))",
                      height: "var(--ttd-control-h-compact)",
                      padding: "0 4px",
                      borderRadius: 2,
                      border: "1px solid var(--ttd-sepia-line)",
                      backgroundColor: "var(--ttd-parchment-base)",
                      color: "var(--ttd-ink-dark)",
                      fontSize: "var(--ttd-text-xs)",
                      fontVariantNumeric: "tabular-nums",
                    }}
                  />
                </div>
              </div>
            );
          })}
        </div>

        {/* ChkBypassCaps with Cancel-first confirmation */}
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)", fontSize: "var(--ttd-text-xs)" }}>
          <span style={{ fontWeight: 600 }}>{uiText(lang, "Bypass Sandbox Safety Caps", "Bỏ Giới Hạn An Toàn Sandbox", "绕过沙盒安全上限")}</span>
          <CapsuleSwitch
            checked={bypassCaps}
            disabled={busyCmd || !sandboxOn}
            testId="god-chk-bypass-caps"
            ariaLabel={uiText(lang, "Bypass Sandbox Safety Caps", "Bỏ Giới Hạn An Toàn Sandbox", "绕过沙盒安全上限")}
            label={bypassCaps ? uiText(lang, "on", "bật", "开") : uiText(lang, "off", "tắt", "关")}
            onChange={(next) => {
              if (next && !bypassCaps) setConfirmBypass(true);
              else { setBypassCaps(false); setConfirmBypass(false); }
            }}
          />
        </div>

        {confirmBypass && (
          <div role="alert" data-testid="god-bypass-caps-confirm" style={{ padding: 6, borderRadius: 2, border: "1.5px solid var(--ttd-cinnabar)", backgroundColor: "var(--ttd-parchment-base)", display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
            <span>{uiText(lang, "Bypassing caps removes simulation safety guards and latches sandbox mode. Continue?", "Bỏ giới hạn sẽ tắt rào chắn cân bằng mô phỏng và khóa trạng thái sandbox. Tiếp tục?", "绕过上限将关闭推演安全阈值并永久标记沙盒。是否继续？")}</span>
            <div style={{ display: "flex", justifyContent: "flex-end", gap: 5 }}>
              <button type="button" className="ttd-wood-btn" data-testid="btn-bypass-caps-cancel" onClick={() => setConfirmBypass(false)}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-bypass-caps-confirm" onClick={() => { setBypassCaps(true); setConfirmBypass(false); }}>
                {uiText(lang, "Confirm Bypass", "Xác Nhận", "确认开启")}
              </button>
            </div>
          </div>
        )}

        <div style={{ display: "flex", justifyContent: "space-between", gap: 6, paddingTop: 2 }}>
          <button type="button" className="ttd-wood-btn" disabled={busyCmd} data-testid="btn-god-rules-reset" onClick={handleReset}>
            {uiText(lang, "Reset 1.0×", "Đặt lại 1.0×", "重置 1.0×")}
          </button>
          <button type="button" className="ttd-btn-gold" disabled={busyCmd || !sandboxOn} data-testid="btn-god-rules-apply" onClick={handleApplyRules}>
            {uiText(lang, "Apply Rules", "Áp Dụng Luật", "应用法则")}
          </button>
        </div>
      </div>
    </details>
  );
}
