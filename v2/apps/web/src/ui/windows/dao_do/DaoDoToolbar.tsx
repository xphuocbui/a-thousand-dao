/**
 * Top bar, build-delta ribbon, and filter/plan toolbar for `DaoDoScreen`.
 *
 * Strictly uses Rosewood CSS custom properties (`var(--ttd-...)`), zero `three`, zero `#hex`.
 */

import type { DaoDoView } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { useWindowLocale } from "../../components/window_runtime.js";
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
  readonly nodeCountLabel: string | number;
  readonly daoState: DaoDoView | null;
  readonly errorMsg: string | null;
  readonly busy: boolean;
  readonly kindFilter: DaoKindFilter;
  readonly elementFilter: string;
  readonly hasActiveFilter: boolean;
  readonly matchCount: number;
  readonly masteryMode: boolean;
  readonly masteryCount: number;
  readonly selectedNodeId: number | null;
  readonly plannedCount: number;
  readonly canRespecSelected: boolean;
  readonly payWithPill: boolean;
  readonly onSwitchTab: (tab: DaoTabId) => void;
  readonly onSearchChange: (folded: string) => void;
  readonly onStepMatch: (delta: number) => void;
  readonly onSetKindFilter: (kind: DaoKindFilter) => void;
  readonly onSetElementFilter: (elem: string) => void;
  readonly onToggleMasteryMode: () => void;
  readonly onOpenMasteryPopover: () => void;
  readonly onFitView: () => void;
  readonly onChooseStart: () => void;
  readonly onClearPlan: () => void;
  readonly onAllocatePlan: () => void;
  readonly onRespecSelected: () => void;
  readonly onTogglePill: (next: boolean) => void;
}

export function DaoDoToolbar({
  activeTab,
  nodeCountLabel,
  daoState,
  errorMsg,
  busy,
  kindFilter,
  elementFilter,
  hasActiveFilter,
  matchCount,
  masteryMode,
  masteryCount,
  selectedNodeId,
  plannedCount,
  canRespecSelected,
  payWithPill,
  onSwitchTab,
  onSearchChange,
  onStepMatch,
  onSetKindFilter,
  onSetElementFilter,
  onToggleMasteryMode,
  onOpenMasteryPopover,
  onFitView,
  onChooseStart,
  onClearPlan,
  onAllocatePlan,
  onRespecSelected,
  onTogglePill,
}: DaoDoToolbarProps) {
  const locale = useWindowLocale();
  const pillLabel = locale === "zh_CN" ? "洗脉丹" : "Tẩy Mạch Đan";
  return (
    <>
      <header className="dao-topbar">
        <div className="dao-tabs">
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "dao_do" ? "ttd-btn-active" : ""}`}
            data-testid="tab-dao-do"
            onClick={() => onSwitchTab("dao_do")}
          >
            Đạo Đồ ({nodeCountLabel})
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "side_trees" ? "ttd-btn-active" : ""}`}
            data-testid="tab-side-trees"
            onClick={() => onSwitchTab("side_trees")}
          >
            Side-Trees
          </button>
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${activeTab === "the_way" ? "ttd-btn-active" : ""}`}
            data-testid="tab-the-way"
            onClick={() => onSwitchTab("the_way")}
          >
            301-Way
          </button>
        </div>

        <div className="dao-budget-pill" data-testid="dao-budget-pill">
          <span>
            Total <span className="dao-budget-accent">{daoState?.budget.total ?? 0}</span>
          </span>
          <span>Open {daoState?.budget.open ?? 0}</span>
          <span>Side {daoState?.budget.side ?? 0}</span>
          <span>Way {daoState?.budget.way ?? 0}</span>
          <span>
            Unspent{" "}
            <span className="dao-budget-accent" data-testid="dao-unspent">
              {daoState?.budget.unspent ?? 0}
            </span>
          </span>
        </div>

        <span
          className={`dao-gate-pill ${daoState?.chaos_gate_open ? "dao-gate-open" : ""}`}
          data-testid="dao-chaos-gate"
        >
          Chaos Gate: {daoState?.chaos_gate_open ? "OPEN" : "SEALED"}
        </span>

        {daoState !== null && (
          <span className="dao-muted" style={{ marginLeft: "auto" }}>
            Open: <strong data-testid="dao-open-count">{daoState.open_nodes.length}</strong>
            {daoState.start_id !== null ? ` · Start #${daoState.start_id}` : ""}
          </span>
        )}
      </header>

      <div className="dao-delta-ribbon" data-testid="dao-delta-ribbon">
        <strong>Build Delta:</strong>
        {(daoState?.build_deltas ?? []).length === 0 ? (
          <span>
            No stat modifiers active yet — plan nodes from Start #{daoState?.start_id ?? "?"}.
          </span>
        ) : (
          daoState?.build_deltas.map((d) => (
            <span key={d.stat} className="dao-delta-chip">
              {d.stat}: {d.delta >= 0 ? "+" : ""}
              {d.delta.toFixed(1)}
            </span>
          ))
        )}
      </div>

      {errorMsg !== null && (
        <div className="dao-error-banner" role="alert" data-testid="dao-error">
          {errorMsg}
        </div>
      )}

      {activeTab === "dao_do" && (
        <div className="dao-toolbar">
          <div className="dao-search-wrap">
            <UncontrolledTextInput
              type="search"
              className="ttd-input"
              placeholder="Search nodes..."
              ariaLabel="Search Dao Do nodes"
              onDebouncedChange={(_raw, folded) => onSearchChange(folded)}
            />
            {hasActiveFilter && (
              <>
                <span className="dao-muted" data-testid="dao-match-count">
                  {matchCount}
                </span>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  onClick={() => onStepMatch(-1)}
                >
                  ‹
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  onClick={() => onStepMatch(1)}
                >
                  ›
                </button>
              </>
            )}
          </div>

          <div className="dao-row">
            {KIND_CHIPS.map((chip) => (
              <button
                key={chip.id}
                type="button"
                className={`ttd-btn ttd-btn-compact ${kindFilter === chip.id ? "ttd-btn-active" : ""}`}
                data-testid={`dao-filter-${chip.id}`}
                onClick={() => onSetKindFilter(chip.id)}
              >
                {chip.label}
              </button>
            ))}
          </div>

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

          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${masteryMode ? "ttd-btn-active" : ""}`}
            data-testid="btn-mastery-mode"
            onClick={onToggleMasteryMode}
          >
            Mastery Mode
          </button>

          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            data-testid="btn-open-mastery-popover"
            onClick={onOpenMasteryPopover}
          >
            Masteries ({masteryCount})
          </button>

          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            data-testid="btn-dao-fit"
            onClick={onFitView}
          >
            Fit (0)
          </button>

          <div className="dao-row" style={{ marginLeft: "auto" }}>
            {selectedNodeId !== null && daoState?.start_id === null && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid="btn-dao-choose-start"
                onClick={onChooseStart}
              >
                Choose Start
              </button>
            )}
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={plannedCount === 0}
              data-testid="btn-dao-clear-plan"
              onClick={onClearPlan}
            >
              Clear ({plannedCount})
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy || plannedCount === 0}
              data-testid="btn-dao-allocate"
              onClick={onAllocatePlan}
            >
              Allocate ({plannedCount})
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy || !canRespecSelected}
              data-testid="btn-dao-respec"
              onClick={onRespecSelected}
            >
              Respec
            </button>
            <label className="dao-pill-toggle">
              <input
                type="checkbox"
                data-testid="toggle-dao-pill"
                checked={payWithPill}
                onChange={(ev) => onTogglePill(ev.target.checked)}
              />
              {pillLabel}
            </label>
          </div>
        </div>
      )}
    </>
  );
}
