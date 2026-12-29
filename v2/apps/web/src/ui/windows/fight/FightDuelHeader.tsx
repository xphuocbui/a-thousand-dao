/**
 * Carved `50px` (`42px` @720p) Duel Utility Header Strip (`V06` P0-4, P1-12).
 *
 * Uses `topbar_strip.png` tiled backdrop + inset dark rosewood scrim, left-side
 * mode/duration/state/diagram controls, and a centered verdict or matchup headline.
 */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { COMBAT_JIAN_ICON } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";
import { exitFightToMap } from "./formation_esc.js";

export interface FightDuelHeaderProps {
  readonly lang: SupportedUiLocale;
  readonly isReplayView: boolean;
  readonly durationSec: number;
  readonly isEnded: boolean;
  readonly playing: boolean;
  readonly tab: "fight" | "formation";
  readonly centerHeadline: string;
  readonly canRunNewDuel: boolean;
  readonly showDevControls: boolean;
  readonly diagramOn?: boolean;
  readonly onToggleDiagram?: () => void;
  readonly onOpenPrepOverlay?: () => void;
  readonly onToggleTab: () => void;
  readonly onBackToFightTab: () => void;
  readonly onRunNewDuel: () => void;
}

/** Carved topbar strip above the Vitals Header matching v1 `26_combat.png`. */
export function FightDuelHeader({
  lang,
  isReplayView,
  durationSec,
  isEnded,
  playing,
  tab,
  centerHeadline,
  canRunNewDuel,
  showDevControls,
  diagramOn = true,
  onToggleDiagram,
  onOpenPrepOverlay,
  onToggleTab,
  onBackToFightTab,
  onRunNewDuel,
}: FightDuelHeaderProps) {
  // Opened straight on the board (Character sheet, build preflight) there is no fight behind the Formation tab.
  const hasFight = durationSec > 0;
  const lockFormationTab = tab === "formation" && !hasFight;

  return (
    <header className="ttd-fight-carved-strip" data-testid="fight-duel-header">
      <div className="ttd-fight-strip-scrim">
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexShrink: 0 }}>
          <img src={COMBAT_JIAN_ICON} alt="" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span
            className="ttd-heading-on-wood"
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-body)",
              fontWeight: 600,
              color: "var(--ttd-gold-text)",
              whiteSpace: "nowrap",
            }}
          >
            {isReplayView
              ? trFight(lang, "Recorded fight playback", "Phát lại trận đấu đã lưu", "战报回放")
              : trFight(lang, "Practice fight (a preview: nothing changes)", "Trận tỷ thí thử (không ảnh hưởng thế giới)", "演武试战（仅供预演，不改变进度）")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums" }}>
            {durationSec.toFixed(1)} s
          </span>
          <span
            style={{
              fontSize: "var(--ttd-text-xs)",
              padding: "2px 8px",
              borderRadius: 3,
              border: "1px solid var(--ttd-brass-line)",
              backgroundColor: "var(--ttd-recess)",
              color: "var(--ttd-parchment)",
            }}
          >
            {isEnded
              ? trFight(lang, "Ended", "Kết thúc", "已结束")
              : playing
                ? trFight(lang, "Playing", "Đang phát", "播放中")
                : trFight(lang, "Paused", "Tạm dừng", "已暂停")}
          </span>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${tab === "formation" ? "ttd-btn-active" : ""}`}
            style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
            disabled={lockFormationTab}
            onClick={() => {
              if (lockFormationTab) return;
              playUiCue("tab_switch");
              onToggleTab();
            }}
            data-testid="btn-tab-formation"
          >
            {tab === "formation"
              ? trFight(lang, "Editing Formation", "Đang Sửa Trận Pháp", "正在编辑阵法")
              : trFight(lang, "Edit Formation", "Sửa Trận Pháp", "编辑阵法")}
          </button>
          {tab === "fight" && onOpenPrepOverlay !== undefined && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              onClick={() => {
                playUiCue("tab_switch");
                onOpenPrepOverlay();
              }}
              data-testid="btn-fight-prep"
            >
              {trFight(lang, "Fight Prep", "Chuẩn Bị Đấu", "战前筹备")}
            </button>
          )}
          {tab === "fight" && onToggleDiagram !== undefined && (
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${diagramOn ? "ttd-btn-active" : ""}`}
              style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              aria-pressed={diagramOn}
              onClick={() => {
                playUiCue("tab_switch");
                onToggleDiagram();
              }}
              data-testid="btn-toggle-diagram"
            >
              {diagramOn
                ? trFight(lang, "Diagram: On", "Sơ đồ: Bật", "阵图：开")
                : trFight(lang, "Diagram: Off", "Sơ đồ: Tắt", "阵图：关")}
            </button>
          )}
          {tab === "formation" && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              onClick={exitFightToMap}
              data-testid="btn-formation-back-map"
            >
              ← {trFight(lang, "Back to Map", "Quay Lại Bản Đồ", "返回地图")}
            </button>
          )}
          {tab === "formation" && hasFight && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              onClick={() => {
                playUiCue("tab_switch");
                onBackToFightTab();
              }}
              data-testid="btn-tab-fight"
            >
              {trFight(lang, "Back to Fight Replay", "Quay Lại Trận Đấu", "返回战报回放")}
            </button>
          )}
        </div>

        <div style={{ flex: 1, minWidth: 16 }} />

        <span
          className="ttd-heading-on-wood"
          title={centerHeadline}
          style={{
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-large)",
            fontWeight: 600,
            color: isEnded ? "var(--ttd-gold-text)" : "var(--ttd-bone-muted)",
            whiteSpace: "nowrap",
            overflow: "hidden",
            textOverflow: "ellipsis",
            textAlign: "center",
          }}
        >
          {centerHeadline}
        </span>

        <div style={{ flex: 1, minWidth: "fit-content", display: "flex", justifyContent: "flex-end", gap: 6 }}>
          {showDevControls && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              disabled={!canRunNewDuel}
              onClick={onRunNewDuel}
              data-testid="btn-run-practice-fight"
            >
              {trFight(lang, "New Practice Duel", "Trận Tỷ Thí Mới", "新开演武")}
            </button>
          )}
        </div>
      </div>
    </header>
  );
}
