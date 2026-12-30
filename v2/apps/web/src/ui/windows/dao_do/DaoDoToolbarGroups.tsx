/**
 * Recessed mahogany toolbar group plates, painted icon chrome, rich hover/focus tooltips
 * (Points Counter, Mastery Badge, 9-pt Start Preview), and Start-node selector row.
 *
 * Matches v1 `dao_do_screen.gd:1473-2040`. Zero `#hex`/`rgb`/`hsl` literals, zero raw checkmarks, LF only.
 */

import { useState, type ReactNode } from "react";
import type { DaoDoTopologyView, DaoDoView } from "@ttd/bridge-types";
import type { DaoStartOption } from "../../../render/dao_do/types.js";
import type { L10nStore } from "../../../l10n/l10n.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { closeActiveFullScreen } from "../../components/window_runtime.js";
import type { DaoUiCatalogs } from "./dao_data_client.js";
import { describePlanBudget, type DaoPlanOverview } from "./dao_plan_summary.js";
import {
  buildMasteryBadgeTooltipContent,
  buildPointsTooltipContent,
  buildStartPreviewTooltipContent,
  type RichTipContent,
} from "./dao_points_tooltip.js";
import type { DaoTabId } from "./DaoDoToolbar.js";

const ELEMENT_ICON_BY_KEY: Readonly<Record<string, string>> = {
  hoa: "/assets/icons/symbols/elem_hoa.png",
  tho: "/assets/icons/symbols/elem_tho.png",
  kim: "/assets/icons/symbols/elem_kim.png",
  thuy: "/assets/icons/symbols/elem_thuy.png",
  moc: "/assets/icons/symbols/elem_moc.png",
  bang: "/assets/icons/symbols/elem_bang.png",
  phong: "/assets/icons/symbols/elem_phong.png",
  quang: "/assets/icons/symbols/elem_quang.png",
  loi: "/assets/icons/symbols/elem_loi.png",
  am: "/assets/icons/symbols/elem_am.png",
  hon_don: "/assets/icons/symbols/elem_hon_don.png",
};

/** Small crisp painted UI icon aligned inline inside a Dao Do toolbar button. */
export function DaoBtnIcon({ src, compact = false }: { readonly src: string; readonly compact?: boolean }) {
  return (
    <img
      src={src}
      alt=""
      aria-hidden="true"
      className={compact ? "dao-btn-icon dao-btn-icon-sm" : "dao-btn-icon"}
      draggable={false}
    />
  );
}

/** Recessed dark-mahogany toolbar group plate bordered by antique dim brass. */
export function DaoToolbarGroup({ groupId, children }: { readonly groupId: string; readonly children: ReactNode }) {
  return (
    <div className={`dao-group-plate dao-group-${groupId}`} data-group={groupId}>
      {children}
    </div>
  );
}

/** Shared rich dark-lacquer tooltip popover card for toolbar pills & buttons. */
export function DaoRichTooltip({
  tip,
  testId,
  align = "left",
}: {
  readonly tip: RichTipContent;
  readonly testId: string;
  readonly align?: "left" | "right";
}) {
  return (
    <div
      className={`dao-rich-tooltip ${align === "right" ? "dao-rich-tooltip-right" : ""}`}
      role="tooltip"
      data-testid={testId}
    >
      <div className="dao-rich-tooltip-title">{tip.title}</div>
      <div className="dao-rich-tooltip-fact">{tip.fact}</div>
      <div className="dao-rich-tooltip-summary">{tip.summary}</div>
      {tip.lines.length > 0 && (
        <div className="dao-rich-tooltip-lines">
          {tip.lines.map((line, i) => (
            <div key={i} className="dao-rich-tooltip-line">{line}</div>
          ))}
        </div>
      )}
    </div>
  );
}

export interface DaoTabsGroupProps {
  readonly activeTab: DaoTabId;
  readonly sideTreeCount: number;
  /** Marks each tab that still holds a pending plan. */
  readonly plans?: DaoPlanOverview;
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore | undefined;
  readonly onSwitchTab: (tab: DaoTabId) => void;
  readonly onRequestClose?: () => boolean;
}

/** v1 `Group_tabs`: Back-to-Map button + Đạo Đồ, Side-Trees, and The Way tabs. */
export function DaoTabsGroup({
  activeTab,
  sideTreeCount,
  plans,
  locale,
  l10n,
  onSwitchTab,
  onRequestClose,
}: DaoTabsGroupProps) {
  const planMark = (tab: DaoTabId) => {
    const count = plans?.byTab[tab].items ?? 0;
    if (count === 0) return null;
    return <span className="dao-tab-plan" data-testid={`dao-tab-plan-${tab}`} title={trUiText(locale, "Plan not applied yet", "Kế hoạch chưa áp dụng", "规划尚未应用", l10n)}>+{count}</span>;
  };
  return (
    <DaoToolbarGroup groupId="tabs">
      <div className="dao-tabs">
        <button
          type="button"
          className="ttd-btn ttd-btn-compact dao-icon-btn dao-back-btn"
          data-testid="btn-dao-back-map"
          onClick={() => {
            if (onRequestClose && onRequestClose()) return;
            closeActiveFullScreen();
          }}
        >
          <span>{trUiText(locale, "← Back to map", "← Về bản đồ", "← 返回地图", l10n)}</span>
        </button>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact dao-icon-btn ${activeTab === "dao_do" ? "ttd-btn-active" : ""}`}
          data-testid="tab-dao-do"
          title={trUiText(locale, "Main 8,066-node Dao Do constellation", "Tinh bàn Đạo Đồ chính (8.066 nút)", "主道图星盘（8,066节点）", l10n)}
          onClick={() => onSwitchTab("dao_do")}
        >
          <DaoBtnIcon src="/assets/icons/ui/win_dao_do.png" />
          <span>{locale === "zh_CN" ? "道图" : "Đạo Đồ"}</span>
          {planMark("dao_do")}
        </button>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact dao-icon-btn ${activeTab === "side_trees" ? "ttd-btn-active" : ""}`}
          data-testid="tab-side-trees"
          title={trUiText(locale, "Equipped technique and artifact side-trees", "Nhánh phụ công pháp và pháp bảo", "已装备功法与法宝支脉", l10n)}
          onClick={() => onSwitchTab("side_trees")}
        >
          <DaoBtnIcon src="/assets/icons/ui/win_codex.png" />
          <span>{trUiText(locale, "Side-Trees", "Nhánh Phụ", "支脉", l10n)} ({sideTreeCount})</span>
          {planMark("side_trees")}
        </button>
        <button
          type="button"
          className={`ttd-btn ttd-btn-compact dao-icon-btn ${activeTab === "the_way" ? "ttd-btn-active" : ""}`}
          data-testid="tab-the-way"
          title={trUiText(locale, "Glimpse and cultivate the 301 Dao Ways", "Lĩnh ngộ và tu hành 301 Đại Đạo", "参悟并修习三百零一大道", l10n)}
          onClick={() => onSwitchTab("the_way")}
        >
          <DaoBtnIcon src="/assets/icons/ui/seal_way_glimpsed.png" />
          <span>{trUiText(locale, "The Way (Đạo)", "Đại Đạo", "大道", l10n)}</span>
          {planMark("the_way")}
        </button>
      </div>
    </DaoToolbarGroup>
  );
}

/** v1 `Group_points` + `Group_mastery` with rich hover/focus tooltips & Mastery Mode toggle. */
export function DaoPointsAndMasteryGroups({
  daoState,
  catalogs = null,
  plans = null,
  masteryMode = false,
  masteryActiveCount,
  masteryCount,
  masteryStagedCount = 0,
  masteryNewStagedCount = masteryStagedCount,
  locale,
  l10n,
  onToggleMasteryMode,
  onOpenMasteryPopover,
}: {
  readonly daoState: DaoDoView | null;
  readonly catalogs?: DaoUiCatalogs | null;
  readonly plans?: DaoPlanOverview | null;
  readonly masteryMode?: boolean;
  readonly masteryActiveCount: number;
  readonly masteryCount: number;
  readonly masteryStagedCount?: number;
  /** Staged masteries that take a Mastery Point; swaps of an active one do not. */
  readonly masteryNewStagedCount?: number;
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore | undefined;
  readonly onToggleMasteryMode?: () => void;
  readonly onOpenMasteryPopover: () => void;
}) {
  const [ptsTipOpen, setPtsTipOpen] = useState(false);
  const [mastTipOpen, setMastTipOpen] = useState(false);
  const remaining = Math.max(0, masteryCount - masteryActiveCount);
  const remAfter = Math.max(0, remaining - masteryNewStagedCount);

  return (
    <>
      <DaoToolbarGroup groupId="points">
        <div
          className="dao-tip-anchor"
          onMouseEnter={() => setPtsTipOpen(true)}
          onMouseLeave={() => setPtsTipOpen(false)}
          onFocus={() => setPtsTipOpen(true)}
          onBlur={() => setPtsTipOpen(false)}
        >
          <div
            className="dao-budget-pill dao-budget-pill-focusable"
            data-testid="dao-budget-pill"
            tabIndex={0}
            role="status"
            aria-label={daoState !== null ? `${daoState.budget.unspent} points unspent` : trUiText(locale, "Loading points", "Đang tải điểm", "点数加载中", l10n)}
            aria-busy={daoState === null}
          >
            <span className="dao-budget-accent">
              <span data-testid="dao-unspent">{daoState?.budget.unspent ?? "—"}</span>{" "}
              {trUiText(locale, "points unspent", "điểm chưa dùng", "未分配点数", l10n)}
            </span>
            <span className="dao-budget-sep">·</span>
            <span>{locale === "zh_CN" ? "道图" : "Đạo Đồ"} {daoState?.budget.open ?? "—"}</span>
            <span className="dao-budget-sep">·</span>
            <span>{trUiText(locale, "Side", "Phụ", "支", l10n)} {daoState?.budget.side ?? "—"}</span>
            <span className="dao-budget-sep">·</span>
            <span>{trUiText(locale, "Way", "Đạo", "道", l10n)} {daoState?.budget.way ?? "—"}</span>
            <span className="dao-sr-only" data-testid="dao-open-count">
              {daoState?.open_nodes.length ?? 0}
            </span>
          </div>
          {ptsTipOpen && (
            <DaoRichTooltip
              tip={buildPointsTooltipContent(daoState, catalogs, plans !== null ? describePlanBudget(plans, daoState, locale) : [], locale)}
              testId="dao-points-tooltip"
            />
          )}
        </div>
      </DaoToolbarGroup>

      <DaoToolbarGroup groupId="mastery">
        <div
          className="dao-tip-anchor dao-row"
          style={{ gap: 2, flexWrap: "nowrap" }}
          onMouseEnter={() => setMastTipOpen(true)}
          onMouseLeave={() => setMastTipOpen(false)}
          onFocus={() => setMastTipOpen(true)}
          onBlur={() => setMastTipOpen(false)}
        >
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact dao-icon-btn dao-mastery-pill ${masteryMode ? "ttd-btn-active" : ""}`}
            data-testid="btn-mastery-badge"
            aria-pressed={masteryMode}
            onClick={() => (onToggleMasteryMode ? onToggleMasteryMode() : onOpenMasteryPopover())}
          >
            <DaoBtnIcon src="/assets/icons/ui/badge_star_dao.png" />
            <span>
              {trUiText(locale, "Mastery", "Tinh Thông", "精通", l10n)}:{" "}
              {masteryStagedCount > 0
                ? `${remAfter}/${masteryCount} (+${masteryStagedCount})`
                : `${remaining}/${masteryCount}`}
            </span>
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact dao-step-btn"
            data-testid="btn-open-mastery-popover"
            title={trUiText(locale, "Open Mastery Picker", "Mở bảng Tinh Thông", "打开精通面板", l10n)}
            aria-label={trUiText(locale, "Open Mastery Picker", "Mở bảng Tinh Thông", "打开精通面板", l10n)}
            onClick={onOpenMasteryPopover}
          >
            ⋮
          </button>
          {mastTipOpen && (
            <DaoRichTooltip
              tip={buildMasteryBadgeTooltipContent(daoState, catalogs, masteryCount, masteryActiveCount, masteryStagedCount, locale, masteryNewStagedCount)}
              testId="dao-mastery-tooltip"
            />
          )}
        </div>
      </DaoToolbarGroup>
    </>
  );
}

export interface DaoStartRowProps {
  readonly visibleStarts: readonly DaoStartOption[];
  readonly topology?: DaoDoTopologyView | null;
  readonly catalogs?: DaoUiCatalogs | null;
  readonly activeStartId: number;
  readonly armedStartId: number | null;
  readonly busy: boolean;
  readonly readOnly: boolean;
  readonly hasRootFilter: boolean;
  readonly showAllStarts: boolean;
  readonly unlockedCount: number;
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore | undefined;
  readonly onArmStart: (id: number | null) => void;
  readonly onSelectStart: (startId: number) => void;
  readonly onToggleShowAll: () => void;
}

/** v1 Row 3 element-crested Start selector row with 9-pt preview hover tooltips. */
export function DaoStartRow({
  visibleStarts,
  topology = null,
  catalogs = null,
  activeStartId,
  armedStartId,
  busy,
  readOnly,
  hasRootFilter,
  showAllStarts,
  unlockedCount,
  locale,
  l10n,
  onArmStart,
  onSelectStart,
  onToggleShowAll,
}: DaoStartRowProps) {
  const [hoveredStartKey, setHoveredStartKey] = useState<string | null>(null);

  return (
    <div className="dao-start-row" data-testid="dao-start-row">
      <span className="dao-start-label">
        {trUiText(locale, "Start (until your first mark):", "Điểm khởi đầu (trước dấu ấn đầu):", "起点（首次点亮前可选）：", l10n)}
      </span>
      {visibleStarts.map((opt) => {
        const isActive = activeStartId === opt.id;
        const isArmed = armedStartId === opt.id;
        const elemIcon = ELEMENT_ICON_BY_KEY[opt.key];
        const tipOpen = hoveredStartKey === `${opt.key}-${opt.id}`;
        return (
          <div
            key={`${opt.key}-${opt.id}`}
            className="dao-tip-anchor"
            onMouseEnter={() => setHoveredStartKey(`${opt.key}-${opt.id}`)}
            onMouseLeave={() => setHoveredStartKey(null)}
            onFocus={() => setHoveredStartKey(`${opt.key}-${opt.id}`)}
            onBlur={() => setHoveredStartKey(null)}
          >
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact dao-icon-btn dao-start-btn ${isActive ? "ttd-btn-active" : isArmed ? "ttd-btn-commit" : ""}`}
              disabled={busy || readOnly}
              data-testid={`btn-dao-start-${opt.key}`}
              aria-pressed={isActive}
              onClick={() => {
                if (isActive) return;
                if (!isArmed) { onArmStart(opt.id); return; }
                onArmStart(null);
                onSelectStart(opt.id);
              }}
            >
              {elemIcon !== undefined && <DaoBtnIcon src={elemIcon} compact />}
              <span>
                {isArmed
                  ? trUiText(locale, `Confirm ${opt.label}?`, `Xác nhận ${opt.label}?`, `确认 ${opt.label}?`, l10n)
                  : opt.label}
              </span>
              {!isArmed && isActive && <InlineSymbol id="check_done" size={14} />}
            </button>
            {tipOpen && (
              <DaoRichTooltip
                tip={buildStartPreviewTooltipContent(opt.id, opt.label, opt.key, topology, catalogs, locale)}
                testId={`dao-start-preview-${opt.key}`}
              />
            )}
          </div>
        );
      })}
      {armedStartId !== null && (
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => onArmStart(null)}>
          {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
        </button>
      )}
      {hasRootFilter && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          data-testid="btn-dao-toggle-all-starts"
          onClick={onToggleShowAll}
        >
          {showAllStarts
            ? trUiText(locale, "Root matches only", "Chỉ gốc linh căn", "仅显示灵根匹配", l10n)
            : trUiText(locale, `Show all (${unlockedCount})`, `Hiện tất cả (${unlockedCount})`, `显示全部 (${unlockedCount})`, l10n)}
        </button>
      )}
    </div>
  );
}
