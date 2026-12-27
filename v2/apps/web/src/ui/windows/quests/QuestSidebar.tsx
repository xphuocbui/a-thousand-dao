/**
 * Pinned 256px left navigation rail for the v1 Quests Journal clone (`W21-12-06`).
 *
 * Renders an honest `Active Cap` progressbar with valid `aria-valuenow` / `%` label
 * alongside a concise note that permanent rewards are tracked per life.
 */

import type { ReactNode } from "react";
import { uiText, type UiLang } from "../../components/panel_styles.js";

export interface QuestSidebarProps {
  readonly lang: UiLang;
  readonly tabButtons: ReactNode;
  readonly storyCount: number;
  readonly activeCount?: number;
  readonly activeCap?: number;
}

export function QuestSidebar({
  lang,
  tabButtons,
  storyCount,
  activeCount = 0,
  activeCap = 3,
}: QuestSidebarProps) {
  const safeCap = Math.max(1, activeCap);
  const clampedActive = Math.max(0, Math.min(safeCap, activeCount));
  const activePct = Math.round((clampedActive / safeCap) * 100);

  return (
    <aside className="ttd-quests-sidebar" data-testid="quests-sidebar">
      <div className="ttd-v1-inset ttd-quests-inset">
        <div className="ttd-quests-sec-hdr">
          <img
            src="/assets/icons/ui/win_quests.png"
            alt=""
            aria-hidden="true"
            width={16}
            height={16}
            decoding="sync"
            style={{ objectFit: "contain", flexShrink: 0 }}
          />
          <span className="ttd-quests-sec-title">
            {uiText(lang, "Sections", "Danh Mục", "栏目")}
          </span>
          <span className="ttd-quests-sec-filigree" aria-hidden="true" />
        </div>
        <div
          role="tablist"
          aria-orientation="vertical"
          aria-label={uiText(lang, "Quest sections", "Mục nhiệm vụ", "任务栏目")}
          className="ttd-quests-nav-list"
        >
          {tabButtons}
        </div>
      </div>

      <div className="ttd-v1-inset ttd-quests-inset" data-testid="quests-perm-cap-panel">
        <div className="ttd-quests-sec-hdr">
          <img
            src="/assets/icons/ui/achievement_earned.png"
            alt=""
            aria-hidden="true"
            width={16}
            height={16}
            decoding="sync"
            style={{ objectFit: "contain", flexShrink: 0 }}
          />
          <span className="ttd-quests-sec-title">
            {uiText(lang, "Active Cap", "Giới Hạn Đang Làm", "活跃上限")}
          </span>
          <span className="ttd-quests-sec-filigree" aria-hidden="true" />
        </div>
        <div className="ttd-quests-cap-row" style={{ justifyContent: "space-between", fontVariantNumeric: "tabular-nums" }}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/ui/win_quests.png"
              alt=""
              aria-hidden="true"
              width={14}
              height={14}
              decoding="sync"
              style={{ objectFit: "contain", flexShrink: 0 }}
            />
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
          aria-label={uiText(
            lang,
            `Active quest slots ${clampedActive} of ${safeCap} (${activePct}%)`,
            `Ô nhiệm vụ đang làm ${clampedActive}/${safeCap} (${activePct}%)`,
            `进行中任务槽位 ${clampedActive}/${safeCap} (${activePct}%)`,
          )}
        >
          <div className="ttd-quests-cap-fill" style={{ width: `${activePct}%` }} />
        </div>
        <div style={{ marginTop: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(
            lang,
            "Permanent rewards are tracked per life.",
            "Phần thưởng vĩnh viễn được tính theo từng kiếp.",
            "永久奖励按本世分别记录。",
          )}
        </div>
      </div>

      {storyCount > 0 && (
        <div className="ttd-v1-inset ttd-quests-inset" data-testid="quests-sidebar-stories">
          <div className="ttd-quests-sec-hdr">
            <img
              src="/assets/icons/ui/win_news.png"
              alt=""
              aria-hidden="true"
              width={16}
              height={16}
              decoding="sync"
              style={{ objectFit: "contain", flexShrink: 0 }}
            />
            <span className="ttd-quests-sec-title">
              {uiText(lang, "Story Chains", "Chuỗi Cốt Truyện", "剧情线")}
            </span>
            <span className="ttd-quests-sec-filigree" aria-hidden="true" />
          </div>
          <div className="ttd-quests-empty">
            {uiText(
              lang,
              `${storyCount} active chain(s)`,
              `${storyCount} chuỗi đang diễn ra`,
              `${storyCount} 条进行中剧情线`,
            )}
          </div>
        </div>
      )}
    </aside>
  );
}
