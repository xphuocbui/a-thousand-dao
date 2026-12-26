/**
 * Exact 3-row Rosewood Dao Do toolbar matching v1 `03_dao_do.png`:
 * - Row 1: `Đạo Đồ` | `Side-Trees (N)` | `The Way (Đạo)` | budget pill | `Mastery: M/N` | Search `<` `>` | `Apply (0)` | `Reset` | `Respec`
 * - Row 2: `Filter: All | Notable | Keystone | Mastery | Cap` | element select | `Tẩy Mạch Đan` | `Mastery Mode`
 * - Row 3 (before first mark): `Start (until your first mark): Earth start | Metal start | Water start`
 *
 * Strictly uses Rosewood CSS custom properties (`var(--ttd-...)`), zero `three`, zero `#hex`.
 */

import { useEffect, useState, type RefObject } from "react";
import type { DaoDoTopologyView, DaoDoView } from "@ttd/bridge-types";
import { PRIMARY_START_OPTIONS, type DaoStartOption } from "../../../render/dao_do/types.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { shouldIgnoreWindowEscape } from "../fight/escape_guard.js";
import { DAO_ELEMENT_FILTERS, type DaoKindFilter } from "./dao_filters.js";

export type DaoTabId = "dao_do" | "side_trees" | "the_way";

const KIND_CHIPS: ReadonlyArray<{
  readonly id: DaoKindFilter;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}> = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "notable", en: "Notable", vi: "Nút Lớn", zh: "要穴" },
  { id: "keystone", en: "Keystone", vi: "Then Chốt", zh: "核心" },
  { id: "mastery", en: "Mastery", vi: "Tinh Thông", zh: "精通" },
  { id: "capability", en: "Cap", vi: "Năng Lực", zh: "神通" },
];

export interface DaoDoToolbarProps {
  readonly activeTab: DaoTabId;
  readonly daoState: DaoDoView | null;
  readonly topology?: DaoDoTopologyView | null;
  readonly errorMsg: string | null;
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly searchInputRef: RefObject<HTMLInputElement | null>;
  readonly kindFilter: DaoKindFilter;
  readonly elementFilter: string;
  readonly hasActiveFilter: boolean;
  readonly matchCount: number;
  readonly masteryMode: boolean;
  readonly masteryCount: number;
  readonly masteryActiveCount: number;
  readonly plannedCount: number;
  readonly canRespecSelected: boolean;
  readonly payWithPill: boolean;
  readonly seedsOpen: boolean;
  readonly benchmarkBusy: boolean;
  readonly rootElements?: readonly string[];
  readonly onToggleSeeds: () => void;
  readonly onRunBenchmark: () => void;
  readonly onSwitchTab: (tab: DaoTabId) => void;
  readonly onSearchChange: (folded: string) => void;
  readonly onStepMatch: (delta: number) => void;
  readonly onSetKindFilter: (kind: DaoKindFilter) => void;
  readonly onSetElementFilter: (elem: string) => void;
  readonly onToggleMasteryMode: () => void;
  readonly onOpenMasteryPopover: () => void;
  readonly onSelectStart: (startId: number) => void;
  readonly onClearPlan: () => void;
  readonly onAllocatePlan: () => void;
  readonly onRespecSelected: () => void;
  readonly onTogglePill: (next: boolean) => void;
}

function resolveStartOptions(topology: DaoDoTopologyView | null | undefined): readonly DaoStartOption[] {
  if (topology === null || topology === undefined) return PRIMARY_START_OPTIONS;
  const out: DaoStartOption[] = [];
  for (let i = 0; i < topology.node_count; i += 1) {
    if ((topology.node_kinds[i] ?? "").toLowerCase() !== "start") continue;
    const id = topology.node_ids[i];
    if (id === undefined) continue;
    const area = topology.node_areas[i] ?? "";
    const key = area.replace(/^el:/, "").replace(/^var:/, "") || `start_${id}`;
    const rawName = (topology.node_names[i] ?? "").trim();
    out.push({ id, key, label: rawName.length > 0 ? rawName : `${key} start`, element: area });
  }
  return out.length > 0 ? out : PRIMARY_START_OPTIONS;
}

export function DaoDoToolbar({
  activeTab,
  daoState,
  topology = null,
  errorMsg,
  busy,
  readOnly = false,
  searchInputRef,
  kindFilter,
  elementFilter,
  hasActiveFilter,
  matchCount,
  masteryMode,
  masteryCount,
  masteryActiveCount,
  plannedCount,
  canRespecSelected,
  payWithPill,
  seedsOpen,
  benchmarkBusy,
  rootElements = [],
  onToggleSeeds,
  onRunBenchmark,
  onSwitchTab,
  onSearchChange,
  onStepMatch,
  onSetKindFilter,
  onSetElementFilter,
  onToggleMasteryMode,
  onOpenMasteryPopover,
  onSelectStart,
  onClearPlan,
  onAllocatePlan,
  onRespecSelected,
  onTogglePill,
}: DaoDoToolbarProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const pillLabel = trUiText(locale, "Tẩy Mạch Đan", "Tẩy Mạch Đan", "洗脉丹", l10n);
  const sideTreeCount = daoState?.side_trees.length ?? 0;
  const startOptions = resolveStartOptions(topology);
  const canChooseStart =
    activeTab === "dao_do" && (daoState === null || daoState.open_nodes.length <= 1);
  const activeStartId = daoState?.start_id ?? startOptions[0]?.id ?? 0;
  const [armedStartId, setArmedStartId] = useState<number | null>(null);
  const [showAllStarts, setShowAllStarts] = useState(false);

  useEffect(() => {
    setArmedStartId(null);
  }, [activeTab, activeStartId]);

  useEffect(() => {
    if (armedStartId === null) return undefined;
    const onEsc = (ev: KeyboardEvent): void => {
      if (shouldIgnoreWindowEscape(ev)) return;
      ev.preventDefault();
      setArmedStartId(null);
    };
    window.addEventListener("keydown", onEsc);
    return () => window.removeEventListener("keydown", onEsc);
  }, [armedStartId]);

  const normalizedRoots = new Set(rootElements.map((e) => e.trim().toLowerCase()));
  const matchedStarts =
    normalizedRoots.size > 0
      ? startOptions.filter((opt) => {
          const el = opt.key.toLowerCase();
          return normalizedRoots.has(el) || opt.element.toLowerCase().startsWith("var:");
        })
      : startOptions;
  const hasRootFilter = normalizedRoots.size > 0 && matchedStarts.length > 0 && matchedStarts.length < startOptions.length;
  const visibleStarts = hasRootFilter && !showAllStarts ? matchedStarts : startOptions;

  return (
    <div className="dao-chrome">
      <header className="dao-topbar">
        <div className="dao-tabs">
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "dao_do" ? "ttd-btn-active" : ""}`}
            data-testid="tab-dao-do"
            title={trUiText(locale, "Main 8,066-node Dao Do constellation", "Tinh bàn Đạo Đồ chính (8.066 nút)", "主道图星盘（8,066节点）", l10n)}
            onClick={() => onSwitchTab("dao_do")}
          >
            {locale === "zh_CN" ? "道图" : "Đạo Đồ"}
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "side_trees" ? "ttd-btn-active" : ""}`}
            data-testid="tab-side-trees"
            title={trUiText(locale, "Equipped technique and artifact side-trees", "Nhánh phụ công pháp và pháp bảo", "已装备功法与法宝支脉", l10n)}
            onClick={() => onSwitchTab("side_trees")}
          >
            {trUiText(locale, "Side-Trees", "Nhánh Phụ", "支脉", l10n)} ({sideTreeCount})
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "the_way" ? "ttd-btn-active" : ""}`}
            data-testid="tab-the-way"
            title={trUiText(locale, "Glimpse and cultivate the 301 Dao Ways", "Lĩnh ngộ và tu hành 301 Đại Đạo", "参悟并修习三百零一大道", l10n)}
            onClick={() => onSwitchTab("the_way")}
          >
            {trUiText(locale, "The Way (Đạo)", "Đại Đạo", "大道", l10n)}
          </button>
        </div>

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

        <button
          type="button"
          className="ttd-btn ttd-btn-compact dao-mastery-pill"
          data-testid="btn-open-mastery-popover"
          onClick={onOpenMasteryPopover}
        >
          {trUiText(locale, "Mastery", "Tinh Thông", "精通", l10n)}: {masteryActiveCount}/{masteryCount}
        </button>

        {activeTab === "dao_do" && (
          <div className="dao-topbar-right">
            <div className="dao-search-wrap">
              <UncontrolledTextInput
                type="search"
                inputRef={searchInputRef}
                className="ttd-input dao-search-input"
                placeholder={trUiText(locale, "Search (Ctrl+F)", "Tìm kiếm (Ctrl+F)", "搜索 (Ctrl+F)", l10n)}
                ariaLabel={trUiText(locale, "Search Dao Do nodes", "Tìm nút Đạo Đồ", "搜索道图节点", l10n)}
                onDebouncedChange={(_raw, folded) => onSearchChange(folded)}
              />
              {hasActiveFilter && (
                <span className="dao-match-badge" data-testid="dao-match-count">
                  {matchCount}
                </span>
              )}
              <button
                type="button"
                className="ttd-btn ttd-btn-compact dao-step-btn"
                aria-label={trUiText(locale, "Previous search match", "Kết quả trước", "上一个匹配", l10n)}
                disabled={!hasActiveFilter || matchCount === 0}
                onClick={() => onStepMatch(-1)}
              >
                &lt;
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact dao-step-btn"
                aria-label={trUiText(locale, "Next search match", "Kết quả tiếp", "下一个匹配", l10n)}
                disabled={!hasActiveFilter || matchCount === 0}
                onClick={() => onStepMatch(1)}
              >
                &gt;
              </button>
            </div>

            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${plannedCount > 0 ? "ttd-btn-commit" : ""}`}
              disabled={busy || readOnly || plannedCount === 0}
              data-testid="btn-dao-allocate"
              onClick={onAllocatePlan}
            >
              {plannedCount > 0
                ? trUiText(locale, `Allocate (${plannedCount})`, `Phân bổ (${plannedCount})`, `分配 (${plannedCount})`, l10n)
                : trUiText(locale, "Apply (0)", "Áp dụng (0)", "应用 (0)", l10n)}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={plannedCount === 0}
              data-testid="btn-dao-clear-plan"
              onClick={onClearPlan}
            >
              {trUiText(locale, "Reset", "Đặt lại", "重置", l10n)}
            </button>
            {canRespecSelected && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || readOnly}
                data-testid="btn-dao-respec"
                onClick={onRespecSelected}
              >
                {trUiText(locale, "Respec", "Tẩy điểm", "洗点", l10n)}
              </button>
            )}
          </div>
        )}
      </header>

      {errorMsg !== null && (
        <div className="dao-error-banner" role="alert" data-testid="dao-error">
          {errorMsg}
        </div>
      )}

      {activeTab === "dao_do" && (
        <div className="dao-toolbar">
          <div className="dao-row">
            <span className="dao-filter-label">{trUiText(locale, "Filter:", "Lọc:", "筛选：", l10n)}</span>
            {KIND_CHIPS.map((chip) => (
              <button
                key={chip.id}
                type="button"
                className={`ttd-btn ttd-btn-compact dao-chip-btn ${kindFilter === chip.id ? "ttd-btn-active" : ""}`}
                data-testid={`dao-filter-${chip.id}`}
                onClick={() => onSetKindFilter(chip.id)}
              >
                {trUiText(locale, chip.en, chip.vi, chip.zh, l10n)}
              </button>
            ))}
            <select
              className="dao-select"
              aria-label={trUiText(locale, "Filter element", "Lọc ngũ hành", "筛选五行", l10n)}
              data-testid="dao-element-filter"
              value={elementFilter}
              onChange={(ev) => onSetElementFilter(ev.target.value)}
            >
              {DAO_ELEMENT_FILTERS.map((opt) => (
                <option key={opt.id} value={opt.id}>
                  {opt.label}
                </option>
              ))}
            </select>
            <span
              className={`dao-gate-pill ${daoState?.chaos_gate_open ? "dao-gate-open" : ""}`}
              data-testid="dao-chaos-gate"
            >
              {trUiText(locale, "Chaos Gate", "Cổng Hỗn Độn", "混沌之门", l10n)}:{" "}
              {daoState?.chaos_gate_open
                ? trUiText(locale, "OPEN", "MỞ", "已开启", l10n)
                : trUiText(locale, "SEALED", "PHONG", "已封印", l10n)}
            </span>
          </div>

          <div className="dao-toolbar-right">
            <label className="dao-pill-toggle dao-pill-chip">
              <input
                type="checkbox"
                data-testid="toggle-dao-pill"
                checked={payWithPill}
                onChange={(ev) => onTogglePill(ev.target.checked)}
              />
              {pillLabel}
            </label>
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${seedsOpen ? "ttd-btn-active" : ""}`}
              data-testid="btn-dao-build-seeds"
              onClick={onToggleSeeds}
            >
              {trUiText(locale, "Build Seeds", "Đạo Chủng", "道种", l10n)}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={benchmarkBusy || readOnly}
              title={readOnly ? trUiText(locale, "Benchmark is disabled while inspecting another cultivator.", "Không thể chạy đánh giá khi đang xem Đạo Đồ của người khác.", "查看他人道图时无法运行演武评测。", l10n) : undefined}
              data-testid="btn-dao-benchmark"
              onClick={onRunBenchmark}
            >
              {benchmarkBusy
                ? trUiText(locale, "Running...", "Đang chạy...", "评测中...", l10n)
                : trUiText(locale, "Benchmark", "Đánh giá", "演武评测", l10n)}
            </button>
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${masteryMode ? "ttd-btn-active" : ""}`}
              data-testid="btn-mastery-mode"
              onClick={onToggleMasteryMode}
            >
              {trUiText(locale, "Mastery Mode", "Chế độ Tinh Thông", "精通模式", l10n)}
            </button>
          </div>
        </div>
      )}

      {canChooseStart && (
        <div className="dao-start-row" data-testid="dao-start-row">
          <span className="dao-start-label">
            {trUiText(locale, "Start (until your first mark):", "Điểm khởi đầu (trước dấu ấn đầu):", "起点（首次点亮前可选）：", l10n)}
          </span>
          {visibleStarts.map((opt) => {
            const isActive = activeStartId === opt.id;
            const isArmed = armedStartId === opt.id;
            return (
              <button
                key={`${opt.key}-${opt.id}`}
                type="button"
                className={`ttd-btn ttd-btn-compact dao-start-btn ${isActive ? "ttd-btn-active" : isArmed ? "ttd-btn-commit" : ""}`}
                disabled={busy || readOnly}
                data-testid={`btn-dao-start-${opt.key}`}
                aria-pressed={isActive}
                onClick={() => {
                  if (isActive) return;
                  if (!isArmed) {
                    setArmedStartId(opt.id);
                    return;
                  }
                  setArmedStartId(null);
                  onSelectStart(opt.id);
                }}
              >
                {isArmed
                  ? trUiText(locale, `Confirm ${opt.label}?`, `Xác nhận ${opt.label}?`, `确认 ${opt.label}?`, l10n)
                  : `${opt.label}${isActive ? " ✓" : ""}`}
              </button>
            );
          })}
          {armedStartId !== null && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={() => setArmedStartId(null)}
            >
              {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
            </button>
          )}
          {hasRootFilter && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid="btn-dao-toggle-all-starts"
              onClick={() => setShowAllStarts((v) => !v)}
            >
              {showAllStarts
                ? trUiText(locale, "Root matches only", "Chỉ gốc linh căn", "仅显示灵根匹配", l10n)
                : trUiText(locale, `Show all (${startOptions.length})`, `Hiện tất cả (${startOptions.length})`, `显示全部 (${startOptions.length})`, l10n)}
            </button>
          )}
        </div>
      )}
    </div>
  );
}
