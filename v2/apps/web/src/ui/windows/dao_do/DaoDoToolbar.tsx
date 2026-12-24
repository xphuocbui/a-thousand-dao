/**
 * Exact 3-row Rosewood Dao Do toolbar matching v1 `03_dao_do.png`:
 * - Row 1: `Đạo Đồ` | `Side-Trees (N)` | `The Way (Đạo)` | budget pill | `Mastery: M/N` | Search `<` `>` | `Apply (0)` | `Reset` | `Respec`
 * - Row 2: `Filter: All | Notable | Keystone | Mastery | Cap` | element select | `Tẩy Mạch Đan` | `Mastery Mode`
 * - Row 3 (before first mark): `Start (until your first mark): Earth start | Metal start | Water start`
 *
 * Strictly uses Rosewood CSS custom properties (`var(--ttd-...)`), zero `three`, zero `#hex`.
 */

import type { RefObject } from "react";
import type { DaoDoView } from "@ttd/bridge-types";
import { PRIMARY_START_OPTIONS } from "../../../render/dao_do/types.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { DAO_ELEMENT_FILTERS, type DaoKindFilter } from "./dao_filters.js";

export type DaoTabId = "dao_do" | "side_trees" | "the_way";

const KIND_CHIPS: ReadonlyArray<{ readonly id: DaoKindFilter; readonly label: string }> = [
  { id: "all", label: "All" },
  { id: "notable", label: "Notable" },
  { id: "keystone", label: "Keystone" },
  { id: "mastery", label: "Mastery" },
  { id: "capability", label: "Cap" },
];

export interface DaoDoToolbarProps {
  readonly activeTab: DaoTabId;
  readonly daoState: DaoDoView | null;
  readonly errorMsg: string | null;
  readonly busy: boolean;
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

export function DaoDoToolbar({
  activeTab,
  daoState,
  errorMsg,
  busy,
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
  const sideTreeCount = Math.max(daoState?.side_trees.length ?? 0, 1);
  const canChooseStart =
    activeTab === "dao_do" && (daoState === null || daoState.open_nodes.length <= 1);
  const activeStartId = daoState?.start_id ?? 69;

  return (
    <div className="dao-chrome">
      <header className="dao-topbar">
        <div className="dao-tabs">
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "dao_do" ? "ttd-btn-active" : ""}`}
            data-testid="tab-dao-do"
            onClick={() => onSwitchTab("dao_do")}
          >
            Đạo Đồ
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "side_trees" ? "ttd-btn-active" : ""}`}
            data-testid="tab-side-trees"
            onClick={() => onSwitchTab("side_trees")}
          >
            Side-Trees ({sideTreeCount})
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "the_way" ? "ttd-btn-active" : ""}`}
            data-testid="tab-the-way"
            onClick={() => onSwitchTab("the_way")}
          >
            The Way (Đạo)
          </button>
        </div>

        <div className="dao-budget-pill" data-testid="dao-budget-pill">
          <span className="dao-budget-accent">
            <span data-testid="dao-unspent">{daoState?.budget.unspent ?? 0}</span> points unspent
          </span>
          <span className="dao-budget-sep">·</span>
          <span>Đạo Đồ {daoState?.budget.open ?? 0}</span>
          <span className="dao-budget-sep">·</span>
          <span>Side {daoState?.budget.side ?? 0}</span>
          <span className="dao-budget-sep">·</span>
          <span>Way {daoState?.budget.way ?? 0}</span>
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
          Mastery: {masteryActiveCount}/{masteryCount}
        </button>

        {activeTab === "dao_do" && (
          <div className="dao-topbar-right">
            <div className="dao-search-wrap">
              <UncontrolledTextInput
                type="search"
                inputRef={searchInputRef}
                className="ttd-input dao-search-input"
                placeholder="Search (Ctrl+F)"
                ariaLabel="Search Dao Do nodes"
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
                aria-label="Previous search match"
                disabled={!hasActiveFilter || matchCount === 0}
                onClick={() => onStepMatch(-1)}
              >
                &lt;
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact dao-step-btn"
                aria-label="Next search match"
                disabled={!hasActiveFilter || matchCount === 0}
                onClick={() => onStepMatch(1)}
              >
                &gt;
              </button>
            </div>

            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${plannedCount > 0 ? "ttd-btn-commit" : ""}`}
              disabled={busy || plannedCount === 0}
              data-testid="btn-dao-allocate"
              onClick={onAllocatePlan}
            >
              {plannedCount > 0 ? `Allocate (${plannedCount})` : "Apply (0)"}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={plannedCount === 0 && !canRespecSelected}
              data-testid="btn-dao-clear-plan"
              onClick={onClearPlan}
            >
              Reset
            </button>
            {canRespecSelected && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid="btn-dao-respec"
                onClick={onRespecSelected}
              >
                Respec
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
            <span className="dao-filter-label">Filter:</span>
            {KIND_CHIPS.map((chip) => (
              <button
                key={chip.id}
                type="button"
                className={`ttd-btn ttd-btn-compact dao-chip-btn ${kindFilter === chip.id ? "ttd-btn-active" : ""}`}
                data-testid={`dao-filter-${chip.id}`}
                onClick={() => onSetKindFilter(chip.id)}
              >
                {chip.label}
              </button>
            ))}
            <select
              className="dao-select"
              aria-label="Filter element"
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
              Chaos Gate: {daoState?.chaos_gate_open ? "OPEN" : "SEALED"}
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
              disabled={benchmarkBusy}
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
          <span className="dao-start-label">Start (until your first mark):</span>
          {PRIMARY_START_OPTIONS.map((opt) => {
            const isActive = activeStartId === opt.id;
            return (
              <button
                key={opt.key}
                type="button"
                className={`ttd-btn ttd-btn-compact dao-start-btn ${isActive ? "ttd-btn-active" : ""}`}
                disabled={busy}
                data-testid={`btn-dao-start-${opt.key}`}
                aria-pressed={isActive}
                onClick={() => {
                  if (!isActive) onSelectStart(opt.id);
                }}
              >
                {opt.label}
                {isActive ? " ✓" : ""}
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
