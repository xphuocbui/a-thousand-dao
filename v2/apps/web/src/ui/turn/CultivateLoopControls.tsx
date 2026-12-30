/**
 * Season Focus controls for open multi-season cultivation (`T-058`): length presets, wake stops, and
 * the receipt shown when the run ends. Named exports only.
 */

import type { CSSProperties } from "react";
import type { TurnLoopReceiptDto } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { InlineSymbol, navigateToWindow, uiText, type UiLang } from "../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../components/use_tooltip_trigger.js";
import { RETREAT_WAKE_PREF_SPECS, type RetreatWakePrefsMap } from "../overlays/focus_comparison_helpers.js";
import {
  ALWAYS_ON_STOPS,
  CULTIVATE_MAX_SEASONS,
  CULTIVATE_PRESETS,
  cultivatePreset,
  describeReceipt,
  formatSeasonsElapsed,
  type CultivatePresetId,
  type ReceiptTone,
} from "./cultivate_until_wake.js";

const LABEL_STYLE: CSSProperties = { fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 600 };
const CHIP_GRID_STYLE: CSSProperties = { display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 4 };
const CHIP_STYLE: CSSProperties = { fontSize: "var(--ttd-text-xs)", padding: "2px 7px", justifyContent: "flex-start" };

export interface CultivateLoopControlsProps {
  readonly lang: UiLang;
  readonly presetId: CultivatePresetId;
  readonly wakePrefs: RetreatWakePrefsMap;
  readonly disabled: boolean;
  readonly onPreset: (id: CultivatePresetId) => void;
  readonly onToggleWake: (key: keyof RetreatWakePrefsMap) => void;
}

/** Preset chips; anything longer than one season also shows what ends the run early. */
export function CultivateLoopControls({ lang, presetId, wakePrefs, disabled, onPreset, onToggleWake }: CultivateLoopControlsProps) {
  const isLoop = cultivatePreset(presetId).count !== 1;
  const lockedTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:focus:cultivate:always-stops",
    inlineFallback: buildInlineTooltip(
      "ui:focus:cultivate:always-stops",
      uiText(lang, "Always stops for these", "Luôn dừng khi gặp", "遇此必停"),
      uiText(lang, "Open cultivation always wakes you for these, so they have no switch.", "Tu luyện thường luôn đánh thức bạn vì những việc này nên không tắt được.", "常规修炼遇到这些情形必定唤醒你，无法关闭。"),
    ),
  });
  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 6, paddingTop: 5, borderTop: "1px solid var(--ttd-parchment-border)" }}
      data-testid="focus-cultivate-controls"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }} role="group" aria-label={uiText(lang, "Cultivation length", "Thời gian tu luyện", "修炼时长")}>
        <span style={LABEL_STYLE}>{uiText(lang, "Cultivate for:", "Tu luyện:", "修炼：")}</span>
        {CULTIVATE_PRESETS.map((p) => (
          <button
            key={p.id}
            type="button"
            className={`ttd-wood-btn ${p.id === presetId ? "ttd-tab-active" : ""}`}
            aria-pressed={p.id === presetId}
            disabled={disabled}
            data-testid={`focus-cultivate-preset-${p.id}`}
            onClick={() => { playUiCue("tab_switch"); onPreset(p.id); }}
          >
            {p.id === presetId && <InlineSymbol id="check_done" size={14} />}
            <span>{uiText(lang, p.en, p.vi, p.zh)}</span>
          </button>
        ))}
      </div>

      {isLoop && (
        <>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }} data-testid="focus-cultivate-note">
            {uiText(
              lang,
              `Random events stay on. The seasons pass at once, up to ${CULTIVATE_MAX_SEASONS} in one run.`,
              `Sự kiện ngẫu nhiên vẫn diễn ra. Các mùa trôi liền nhau, tối đa ${CULTIVATE_MAX_SEASONS} mùa mỗi lần.`,
              `随机事件照常发生。各季连续流逝，单次至多 ${CULTIVATE_MAX_SEASONS} 季。`,
            )}
          </div>
          <div style={LABEL_STYLE}>{uiText(lang, "Always stops for:", "Luôn dừng khi:", "必定停下：")}</div>
          <div style={CHIP_GRID_STYLE} data-testid="focus-cultivate-always-stops" tabIndex={0} {...lockedTip}>
            {ALWAYS_ON_STOPS.map((s) => (
              <span
                key={s.id}
                data-testid={`focus-cultivate-stop-${s.id}`}
                style={{
                  ...CHIP_STYLE,
                  display: "flex",
                  alignItems: "center",
                  gap: 5,
                  border: "1px solid var(--ttd-parchment-border)",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-parchment-well)",
                  color: "var(--ttd-ink-dark)",
                }}
              >
                <img src="/assets/icons/ui/badge_lock_brass.png" alt="" width={13} height={13} style={{ flexShrink: 0, objectFit: "contain" }} />
                <span>{uiText(lang, s.en, s.vi, s.zh)}</span>
              </span>
            ))}
          </div>
          <div style={LABEL_STYLE}>{uiText(lang, "Also stop for:", "Dừng thêm khi:", "另外停下：")}</div>
          <div style={CHIP_GRID_STYLE} data-testid="focus-cultivate-wake-prefs">
            {RETREAT_WAKE_PREF_SPECS.map((spec) => (
              <button
                key={spec.key}
                type="button"
                className={`ttd-wood-btn ${wakePrefs[spec.key] ? "ttd-tab-active" : ""}`}
                aria-pressed={wakePrefs[spec.key]}
                disabled={disabled}
                style={CHIP_STYLE}
                data-testid={`focus-cultivate-wake-${spec.key}`}
                onClick={() => { playUiCue("tab_switch"); onToggleWake(spec.key); }}
              >
                {wakePrefs[spec.key] && <InlineSymbol id="check_done" size={14} />}
                <span>{uiText(lang, spec.en, spec.vi, spec.zh)}</span>
              </button>
            ))}
          </div>
        </>
      )}
    </div>
  );
}

const TONE_BORDER: Readonly<Record<ReceiptTone, string>> = {
  good: "var(--ttd-jade)",
  attention: "var(--ttd-brass-bright)",
  grave: "var(--ttd-cinnabar)",
};

export interface CultivateReceiptPanelProps {
  readonly receipt: TurnLoopReceiptDto;
  readonly realmIndex: number;
  readonly lang: UiLang;
  /** Closes the modal before a window opens. */
  readonly onLeave: () => void;
}

/** How long the run lasted, why it stopped, and where to deal with it. */
export function CultivateReceiptPanel({ receipt, realmIndex, lang, onLeave }: CultivateReceiptPanelProps) {
  const view = describeReceipt(receipt, realmIndex, lang);
  const { action } = view;
  return (
    <div
      role="status"
      data-testid="cultivate-receipt"
      data-stop-reason={receipt.stop_reason}
      data-seasons={receipt.seasons_elapsed}
      style={{
        display: "flex",
        alignItems: "center",
        gap: 10,
        padding: "8px 10px",
        borderRadius: 3,
        border: `2px solid ${TONE_BORDER[view.tone]}`,
        backgroundColor: "var(--ttd-row-paper-sel)",
        color: "var(--ttd-ink-dark)",
      }}
    >
      <img src="/assets/icons/symbols/sym_time.png" alt="" width={24} height={24} style={{ flexShrink: 0, objectFit: "contain" }} />
      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
        <strong style={{ fontSize: "var(--ttd-text-small)" }} data-testid="cultivate-receipt-elapsed">
          {uiText(lang, "Cultivated for", "Đã tu luyện", "已修炼")} {formatSeasonsElapsed(receipt.seasons_elapsed, lang)}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-compact)" }} data-testid="cultivate-receipt-reason">{view.reason}</span>
      </div>
      {action !== null && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ flexShrink: 0 }}
          data-testid="btn-cultivate-receipt-action"
          onClick={() => { playUiCue("button_click"); onLeave(); navigateToWindow(action.window, "", action.section); }}
        >
          {action.label}
        </button>
      )}
    </div>
  );
}
