/**
 * Recessed mahogany toolbar group plates, painted icon chrome, and Start-node selector row
 * extracted from `DaoDoToolbar.tsx` so `DaoDoToolbar.tsx` stays well under 530 LOC.
 *
 * Matches v1 `dao_do_screen.gd:1615-2040` (`Group_tabs`, `Group_points`, `Group_mastery`,
 * `Group_search`, `Group_plan`, and element-crested StartRow). Zero `#hex` literals.
 */

import type { ReactNode } from "react";
import type { DaoDoView } from "@ttd/bridge-types";
import type { DaoStartOption } from "../../../render/dao_do/types.js";
import type { L10nStore } from "../../../l10n/l10n.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { closeActiveFullScreen } from "../../components/window_runtime.js";
import type { DaoTabId } from "./DaoDoToolbar.js";

/** Canonical painted element symbol paths (all verified on disk under `assets/icons/symbols/`). */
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
export function DaoToolbarGroup({
  groupId,
  children,
}: {
  readonly groupId: string;
  readonly children: ReactNode;
}) {
  return (
    <div className={`dao-group-plate dao-group-${groupId}`} data-group={groupId}>
      {children}
    </div>
  );
}

export interface DaoTabsGroupProps {
  readonly activeTab: DaoTabId;
  readonly sideTreeCount: number;
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore | undefined;
  readonly onSwitchTab: (tab: DaoTabId) => void;
}

/** v1 `Group_tabs`: Back-to-Map button + Đạo Đồ, Side-Trees, and The Way tabs with painted 16px icons. */
export function DaoTabsGroup({ activeTab, sideTreeCount, locale, l10n, onSwitchTab }: DaoTabsGroupProps) {
  return (
    <DaoToolbarGroup groupId="tabs">
      <div className="dao-tabs">
        <button
          type="button"
          className="ttd-btn ttd-btn-compact dao-icon-btn dao-back-btn"
          data-testid="btn-dao-back-map"
          onClick={() => closeActiveFullScreen()}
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
        </button>
      </div>
    </DaoToolbarGroup>
  );
}

/** v1 `Group_points` + `Group_mastery`: unspent point breakdown and star-crested Mastery badge. */
export function DaoPointsAndMasteryGroups({
  daoState,
  masteryActiveCount,
  masteryCount,
  locale,
  l10n,
  onOpenMasteryPopover,
}: {
  readonly daoState: DaoDoView | null;
  readonly masteryActiveCount: number;
  readonly masteryCount: number;
  readonly locale: SupportedUiLocale;
  readonly l10n: L10nStore | undefined;
  readonly onOpenMasteryPopover: () => void;
}) {
  return (
    <>
      <DaoToolbarGroup groupId="points">
        <div className="dao-budget-pill" data-testid="dao-budget-pill">
          <span className="dao-budget-accent">
            <span data-testid="dao-unspent">{daoState?.budget.unspent ?? 0}</span>{" "}
            {trUiText(locale, "points unspent", "điểm chưa dùng", "未分配点数", l10n)}
          </span>
          <span className="dao-budget-sep">·</span>
          <span>{locale === "zh_CN" ? "道图" : "Đạo Đồ"} {daoState?.budget.open ?? 0}</span>
          <span className="dao-budget-sep">·</span>
          <span>{trUiText(locale, "Side", "Phụ", "支", l10n)} {daoState?.budget.side ?? 0}</span>
          <span className="dao-budget-sep">·</span>
          <span>{trUiText(locale, "Way", "Đạo", "道", l10n)} {daoState?.budget.way ?? 0}</span>
          <span className="dao-sr-only" data-testid="dao-open-count">
            {daoState?.open_nodes.length ?? 0}
          </span>
        </div>
      </DaoToolbarGroup>

      <DaoToolbarGroup groupId="mastery">
        <button
          type="button"
          className="ttd-btn ttd-btn-compact dao-icon-btn dao-mastery-pill"
          data-testid="btn-open-mastery-popover"
          onClick={onOpenMasteryPopover}
        >
          <DaoBtnIcon src="/assets/icons/ui/badge_star_dao.png" />
          <span>{trUiText(locale, "Mastery", "Tinh Thông", "精通", l10n)}: {masteryActiveCount}/{masteryCount}</span>
        </button>
      </DaoToolbarGroup>
    </>
  );
}

export interface DaoStartRowProps {
  readonly visibleStarts: readonly DaoStartOption[];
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

/** v1 Row 3 element-crested Start selector row shown before first allocated mark. */
export function DaoStartRow({
  visibleStarts,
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
  return (
    <div className="dao-start-row" data-testid="dao-start-row">
      <span className="dao-start-label">
        {trUiText(locale, "Start (until your first mark):", "Điểm khởi đầu (trước dấu ấn đầu):", "起点（首次点亮前可选）：", l10n)}
      </span>
      {visibleStarts.map((opt) => {
        const isActive = activeStartId === opt.id;
        const isArmed = armedStartId === opt.id;
        const elemIcon = ELEMENT_ICON_BY_KEY[opt.key];
        return (
          <button
            key={`${opt.key}-${opt.id}`}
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
