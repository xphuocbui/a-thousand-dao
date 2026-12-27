/**
 * Map & Interface / Gameplay settings sub-section for `SettingsModal.tsx` (`V20` M-ST-02..05, `V03-07`).
 * Uses `<CapsuleSwitch>` and dark-mahogany `<WoodSelect>` on warm parchment.
 */

import { useState, type CSSProperties } from "react";
import type { SettingsPatch, SettingsView, WorldSummaryView } from "@ttd/bridge-types";
import { dispatchWindowCommand } from "../components/window_runtime.js";
import { partialSettingsPatch } from "./settings_helpers.js";
import {
  SETTINGS_ROW_STYLE,
  SettingsSectionHeading,
  SettingsSwitchRow,
  WoodSelect,
} from "./SettingsControls.js";

const ONBOARDING_HINT_DISMISSED_KEY = "ttd2_onboarding_hint_dismissed_v1";
const FIGHT_SPEED_CHOICES = [0.5, 1, 2, 4] as const;

export interface SettingsGameplaySectionProps {
  readonly settings: SettingsView;
  readonly summary: WorldSummaryView | null;
  readonly busy: boolean;
  readonly sectionStyle: CSSProperties;
  readonly tx: (en: string, vi: string, zh: string) => string;
  readonly onPatchSettings: (patch: SettingsPatch) => void;
}

/** Renders v1 `MAP & INTERFACE` toggles, dropdowns, and inline `Reset Seen Hints` (`V03-07`). */
export function SettingsGameplaySection({
  settings,
  summary,
  busy,
  sectionStyle,
  tx,
  onPatchSettings,
}: SettingsGameplaySectionProps) {
  const [hintsResetNotice, setHintsResetNotice] = useState(false);
  const bordersOn = settings.borders !== false;
  const diagramOn = settings.fight_formation_diagram !== false;
  const outlinerOn = settings.outliner_open !== false;
  const onOff = (v: boolean): string => (v ? tx("on", "bật", "开") : tx("off", "tắt", "关"));

  const handleResetSeenHints = (): void => {
    try {
      if (typeof localStorage !== "undefined") {
        localStorage.removeItem(ONBOARDING_HINT_DISMISSED_KEY);
      }
    } catch {
      // Ignore restricted storage.
    }
    if (summary !== null) {
      void dispatchWindowCommand({
        kind: "update_frontend",
        frontend: { ...summary.frontend, first_steps_dismissed: false, first_steps_done: [] },
      });
    }
    if (typeof window !== "undefined") {
      window.dispatchEvent(new CustomEvent("ttd:reset-seen-hints"));
    }
    setHintsResetNotice(true);
  };

  return (
    <section
      style={sectionStyle}
      aria-label={tx("Map and Interface", "Bản đồ & Giao diện", "地图与界面")}
      data-testid="settings-section-gameplay"
    >
      <SettingsSectionHeading>{tx("Map & Interface", "Bản đồ & Giao diện", "地图与界面")}</SettingsSectionHeading>

      <SettingsSwitchRow
        label={tx("Single-letter window hotkeys", "Phím tắt chữ cái mở cửa sổ", "单键窗口快捷键")}
        checked={settings.letter_hotkeys}
        disabled={busy}
        stateLabel={onOff(settings.letter_hotkeys)}
        testId="toggle-letter-hotkeys"
        ariaLabel={tx("Single-letter window hotkeys", "Phím tắt chữ cái", "单键快捷键")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ letter_hotkeys: next }))}
      />

      <SettingsSwitchRow
        label={tx("Region and province borders on map", "Biên giới vùng và châu trên bản đồ", "显示地图域州疆界")}
        checked={bordersOn}
        disabled={busy}
        stateLabel={onOff(bordersOn)}
        testId="toggle-map-borders"
        ariaLabel={tx("Map Borders", "Biên giới bản đồ", "地图疆界")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ borders: next }))}
      />

      <SettingsSwitchRow
        label={tx("Show formation diagram in fights", "Hiện sơ đồ trận pháp khi đấu", "斗法显示阵图")}
        checked={diagramOn}
        disabled={busy}
        stateLabel={onOff(diagramOn)}
        testId="toggle-fight-formation-diagram"
        ariaLabel={tx("Formation Diagram Overlay", "Sơ đồ trận pháp", "斗法阵图")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ fight_formation_diagram: next }))}
      />

      <div style={SETTINGS_ROW_STYLE}>
        <span>{tx("Default Fight Speed", "Tốc độ đấu pháp mặc định", "默认斗法速度")}</span>
        <WoodSelect
          value={String(settings.fight_speed)}
          disabled={busy}
          width={142}
          ariaLabel={tx("Default Fight Speed", "Tốc độ đấu pháp", "斗法速度")}
          testId="select-fight-speed"
          options={FIGHT_SPEED_CHOICES.map((sp) => ({
            value: String(sp),
            label: `${sp}×`,
            testId: `btn-fight-speed-${sp}`,
          }))}
          onChange={(raw) => {
            const parsed = Number(raw);
            if (Number.isFinite(parsed)) {
              onPatchSettings(partialSettingsPatch({ fight_speed: parsed }));
            }
          }}
        />
      </div>

      <SettingsSwitchRow
        label={tx("Fight auto-pace", "Tự động điều tiết nhịp đấu", "斗法自动变速")}
        checked={settings.fight_auto_pace}
        disabled={busy}
        stateLabel={onOff(settings.fight_auto_pace)}
        testId="toggle-fight-auto-pace"
        ariaLabel={tx("Fight Auto-Pace", "Tự điều tiết nhịp đấu", "斗法自动变速")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ fight_auto_pace: next }))}
      />

      <SettingsSwitchRow
        label={tx("Outliner shown", "Hiển thị sổ ghi nhớ", "显示速览栏")}
        checked={outlinerOn}
        disabled={busy}
        stateLabel={onOff(outlinerOn)}
        testId="toggle-outliner-open"
        ariaLabel={tx("Outliner Expanded", "Sổ ghi nhớ", "速览栏")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ outliner_open: next }))}
      />

      <div style={SETTINGS_ROW_STYLE}>
        <span>{tx("Spirit stone display", "Hiển thị Linh Thạch", "灵石显示格式")}</span>
        <WoodSelect
          value={settings.spirit_stone_format}
          disabled={busy}
          width={168}
          ariaLabel={tx("Spirit stone display", "Hiển thị Linh Thạch", "灵石显示格式")}
          testId="select-stone-format"
          options={[
            {
              value: "plain",
              label: tx("Plain (integers)", "Thường (số nguyên)", "普通（整数）"),
              testId: "btn-stone-format-plain",
            },
            {
              value: "graded",
              label: tx("Graded (tiers)", "Phân bậc (phẩm cấp)", "品阶换算"),
              testId: "btn-stone-format-graded",
            },
          ]}
          onChange={(raw) => {
            if (raw === "plain" || raw === "graded") {
              onPatchSettings(partialSettingsPatch({ spirit_stone_format: raw }));
            }
          }}
        />
      </div>

      <SettingsSwitchRow
        label={tx("New player hints", "Gợi ý tân thủ", "新手引导提示")}
        checked={settings.new_player_hints}
        disabled={busy}
        stateLabel={onOff(settings.new_player_hints)}
        testId="toggle-new-player-hints"
        ariaLabel={tx("New Player Hints", "Gợi ý tân thủ", "新手引导提示")}
        onChange={(next) => onPatchSettings(partialSettingsPatch({ new_player_hints: next }))}
      />

      <div style={{ ...SETTINGS_ROW_STYLE, justifyContent: "space-between", paddingLeft: 2 }}>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {tx("Restore dismissed tutorial & First Steps banners", "Khôi phục gợi ý hướng dẫn & Khởi Đầu", "恢复已关闭的新手引导与初入仙途")}
        </span>
        <button
          type="button"
          disabled={busy}
          className="ttd-wood-btn"
          style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
          data-testid="btn-reset-seen-hints"
          onClick={handleResetSeenHints}
        >
          {hintsResetNotice
            ? tx("Hints Reset", "Đã đặt lại", "已重置")
            : tx("Reset Seen Hints", "Đặt lại gợi ý", "重置提示")}
        </button>
      </div>

      <div style={SETTINGS_ROW_STYLE}>
        <span>{tx("Quiet season summary", "Tóm tắt mùa yên tĩnh", "静季提示方式")}</span>
        <WoodSelect
          value={settings.quiet_season_mode}
          disabled={busy}
          width={168}
          ariaLabel={tx("Quiet season summary", "Thông báo mùa yên tĩnh", "静季提示方式")}
          testId="select-quiet-mode"
          options={[
            {
              value: "toast",
              label: tx("Toast (non-blocking)", "Thông báo nhỏ", "轻提示（不打断）"),
              testId: "btn-quiet-mode-toast",
            },
            {
              value: "modal",
              label: tx("Modal (dialog)", "Hộp thoại", "弹窗提示"),
              testId: "btn-quiet-mode-modal",
            },
          ]}
          onChange={(raw) => {
            if (raw === "toast" || raw === "modal") {
              onPatchSettings(partialSettingsPatch({ quiet_season_mode: raw }));
            }
          }}
        />
      </div>
    </section>
  );
}
