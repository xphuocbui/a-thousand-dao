/**
 * Pinned 256px left navigation rail for the v1 Quests Journal clone (`W21-12-06`).
 *
 * Tracks permanent quest reward cap (`gain_total_w / gain_cap_w W`) alongside
 * `Active Cap` (`activeCount/activeCap`), plus compact `SidebarStories` overview.
 */

import type { ReactNode } from "react";
import { uiText, type UiLang } from "../../components/panel_styles.js";
import type { QuestStoryDto } from "./quest_types_helpers.js";

export interface QuestSidebarProps {
  readonly lang: UiLang;
  readonly tabButtons: ReactNode;
  readonly storyCount: number;
  readonly stories?: readonly QuestStoryDto[];
  readonly activeCount?: number;
  readonly activeCap?: number;
  readonly gainTotalW?: number;
  readonly gainCapW?: number;
  readonly onOpenStories?: () => void;
}

export function QuestSidebar({
  lang,
  tabButtons,
  storyCount,
  stories = [],
  activeCount = 0,
  activeCap = 3,
  gainTotalW = 0,
  gainCapW = 48,
  onOpenStories,
}: QuestSidebarProps) {
  const safeCap = Math.max(1, activeCap);
  const clampedActive = Math.max(0, Math.min(safeCap, activeCount));
  const activePct = Math.round((clampedActive / safeCap) * 100);
  const safeGainCap = Math.max(1, gainCapW);
  const gainPct = Math.min(100, Math.round((Math.max(0, gainTotalW) / safeGainCap) * 100));

  return (
    <aside className="ttd-quests-sidebar" data-testid="quests-sidebar">
      <div className="ttd-v1-inset ttd-quests-inset">
        <div className="ttd-quests-sec-hdr">
          <img src="/assets/icons/ui/win_quests.png" alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
          <span className="ttd-quests-sec-title">{uiText(lang, "Sections", "Danh Mục", "栏目")}</span>
          <span className="ttd-quests-sec-filigree" aria-hidden="true" />
        </div>
        <div role="tablist" aria-orientation="vertical" aria-label={uiText(lang, "Quest sections", "Mục nhiệm vụ", "任务栏目")} className="ttd-quests-nav-list">
          {tabButtons}
        </div>
      </div>

      <div className="ttd-v1-inset ttd-quests-inset" data-testid="quests-perm-cap-panel">
        <div className="ttd-quests-sec-hdr">
          <img src="/assets/icons/ui/achievement_earned.png" alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
          <span className="ttd-quests-sec-title">{uiText(lang, "Caps & Rewards", "Giới Hạn & Thưởng", "上限与永久奖励")}</span>
          <span className="ttd-quests-sec-filigree" aria-hidden="true" />
        </div>

        <div className="ttd-quests-cap-row" style={{ justifyContent: "space-between", fontVariantNumeric: "tabular-nums" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/win_quests.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
            {uiText(lang, "Active slots", "Ô nhiệm vụ", "进行中槽位")}: <strong>{clampedActive}/{safeCap}</strong>
          </span>
          <strong>{activePct}%</strong>
        </div>
        <div
          className="ttd-quests-cap-trough"
          role="progressbar"
          aria-valuenow={activePct}
          aria-valuemin={0}
          aria-valuemax={100}
          aria-label={uiText(lang, `Active quest slots ${clampedActive} of ${safeCap} (${activePct}%)`, `Ô nhiệm vụ đang làm ${clampedActive}/${safeCap} (${activePct}%)`, `进行中任务槽位 ${clampedActive}/${safeCap} (${activePct}%)`)}
        >
          <div className="ttd-quests-cap-fill" style={{ width: `${activePct}%` }} />
        </div>

        <div
          className="ttd-quests-cap-row"
          data-testid="quests-perm-reward-cap"
          style={{ justifyContent: "space-between", marginTop: 8, fontVariantNumeric: "tabular-nums" }}
        >
          <span>{uiText(lang, "Permanent cap", "Trần thưởng vĩnh viễn", "永久奖励上限")}:</span>
          <strong>{gainTotalW.toFixed(gainTotalW % 1 === 0 ? 0 : 1)} / {safeGainCap.toFixed(0)} W</strong>
        </div>
        <div
          className="ttd-quests-cap-trough"
          role="progressbar"
          aria-valuenow={gainPct}
          aria-valuemin={0}
          aria-valuemax={100}
          aria-label={uiText(lang, `Permanent quest reward cap ${gainPct}%`, `Trần thưởng nhiệm vụ vĩnh viễn ${gainPct}%`, `永久任务奖励上限 ${gainPct}%`)}
        >
          <div className="ttd-quests-cap-fill" style={{ width: `${gainPct}%` }} />
        </div>
      </div>

      <div className="ttd-v1-inset ttd-quests-inset" data-testid="quests-sidebar-stories">
        <div className="ttd-quests-sec-hdr">
          <img src="/assets/icons/ui/win_news.png" alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
          <span className="ttd-quests-sec-title">{uiText(lang, "Story Chains", "Chuỗi Cốt Truyện", "剧情线")}</span>
          <span className="ttd-quests-sec-filigree" aria-hidden="true" />
        </div>
        {storyCount === 0 ? (
          <div className="ttd-quests-empty">
            {uiText(lang, "No active chains yet.", "Chưa có chuỗi truyện đang diễn ra.", "暂无进行中剧情线。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, `${storyCount} active chain(s)`, `${storyCount} chuỗi đang diễn ra`, `${storyCount} 条进行中剧情线`)}
            </div>
            {stories.slice(0, 4).map((st) => (
              <button
                key={st.story_id}
                type="button"
                className="ttd-tooltip-link"
                onClick={onOpenStories}
                style={{ textAlign: "left", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-link)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}
              >
                {st.title}{st.stage ? ` (${st.stage})` : ""}
              </button>
            ))}
          </div>
        )}
      </div>
    </aside>
  );
}
