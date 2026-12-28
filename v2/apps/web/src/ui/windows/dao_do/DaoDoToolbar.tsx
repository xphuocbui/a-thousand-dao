/**
 * Rosewood Dao Do toolbar matching v1 `dao_do_screen.gd:1615-2207`:
 * - Search group visible on `dao_do` AND `the_way`
 * - Plan group (`Apply`/`Reset`/`Respec`) visible on all 3 tabs
 * - `PlanDeltaBadge`, Apply hover tooltip, inline Leave/Switch-tab confirm when unsaved plan exists
 * - Row 2 exposes Filter chips, `PlanDeltaBadge`, direct `Build Seeds` & `Benchmark` buttons + `Tools` menu
 * - Row 3 (before first mark) exposes element-crested Start buttons with 9-pt preview tooltips
 *
 * Strictly zero color literals, zero unsafe casts, LF only.
 */

import { useEffect, useRef, useState, type RefObject } from "react";
import type { DaoDoTopologyView, DaoDoView } from "@ttd/bridge-types";
import { PRIMARY_START_OPTIONS, type DaoStartOption } from "../../../render/dao_do/types.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { closeActiveFullScreen, getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";
import type { DaoUiCatalogs } from "./dao_data_client.js";
import { buildApplyTooltipContent, formatBuildDeltaSummary } from "./dao_points_tooltip.js";
import {
  DaoBtnIcon,
  DaoPointsAndMasteryGroups,
  DaoRichTooltip,
  DaoStartRow,
  DaoTabsGroup,
  DaoToolbarGroup,
} from "./DaoDoToolbarGroups.js";
import { DAO_ELEMENT_FILTERS, type DaoKindFilter } from "./dao_filters.js";

export type DaoTabId = "dao_do" | "side_trees" | "the_way";

const KIND_CHIPS: ReadonlyArray<{ readonly id: DaoKindFilter; readonly en: string; readonly vi: string; readonly zh: string }> = [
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
  readonly catalogs?: DaoUiCatalogs | null;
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
  readonly masteryStagedCount?: number;
  readonly armApplyTick?: number;
  readonly plannedCount: number;
  readonly pendingLines?: readonly string[];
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

const CANONICAL_START_KEY_BY_ID: Readonly<Record<number, string>> = {
  0: "hon_don", 36: "hoa", 69: "tho", 104: "kim", 133: "thuy",
  174: "bang", 187: "moc", 296: "phong", 520: "quang", 551: "loi", 624: "am",
};

function inferStartElementKey(id: number, rawArea: string, rawName: string): string {
  const byId = CANONICAL_START_KEY_BY_ID[id];
  if (byId !== undefined) return byId;
  const cleanArea = rawArea.replace(/^el:/, "").replace(/^var:/, "").trim().toLowerCase();
  if (cleanArea.length > 0 && cleanArea !== "exact") return cleanArea;
  const ln = rawName.toLowerCase();
  if (ln.includes("chaos") || ln.includes("hỗn độn")) return "hon_don";
  if (ln.includes("fire") || ln.includes("hỏa")) return "hoa";
  if (ln.includes("earth") || ln.includes("thổ")) return "tho";
  if (ln.includes("metal") || ln.includes("kim")) return "kim";
  if (ln.includes("water") || ln.includes("thủy")) return "thuy";
  if (ln.includes("ice") || ln.includes("băng")) return "bang";
  if (ln.includes("wood") || ln.includes("mộc")) return "moc";
  if (ln.includes("wind") || ln.includes("phong")) return "phong";
  if (ln.includes("light") || ln.includes("quang")) return "quang";
  if (ln.includes("thunder") || ln.includes("lôi")) return "loi";
  if (ln.includes("dark") || ln.includes("ám")) return "am";
  return `start_${id}`;
}

/** Resolves Dao Do start node options with unique canonical element keys (`RC17-8B-03`). */
export function resolveStartOptions(topology: DaoDoTopologyView | null | undefined): readonly DaoStartOption[] {
  if (topology === null || topology === undefined) return PRIMARY_START_OPTIONS;
  const out: DaoStartOption[] = [];
  for (let i = 0; i < topology.node_count; i += 1) {
    if ((topology.node_kinds[i] ?? "").toLowerCase() !== "start") continue;
    const id = topology.node_ids[i];
    if (id === undefined) continue;
    const key = inferStartElementKey(id, topology.node_areas[i] ?? "", (topology.node_names[i] ?? "").trim());
    const rawName = (topology.node_names[i] ?? "").trim();
    out.push({ id, key, label: rawName.length > 0 ? rawName : `${key} start`, element: key });
  }
  return out.length > 0 ? out : PRIMARY_START_OPTIONS;
}

const PRIMARY_START_KEYS: ReadonlySet<string> = new Set(PRIMARY_START_OPTIONS.map((o) => o.key));

/** Filters start options, always exposing Earth/Metal/Water primary roots while hiding sealed Chaos (`RC17-8B-03`, `W21-05-05`). */
export function filterVisibleStartOptions(
  startOptions: readonly DaoStartOption[],
  rootElements: readonly string[],
  chaosGateOpen: boolean,
  showAllStarts: boolean,
): { readonly visible: readonly DaoStartOption[]; readonly hasRootFilter: boolean; readonly unlockedCount: number } {
  const unlocked = startOptions.filter((opt) => opt.key !== "hon_don" || chaosGateOpen);
  const pool = unlocked.length > 0 ? unlocked : startOptions;
  const normalizedRoots = new Set(rootElements.map((e) => e.trim().toLowerCase()).filter((e) => e.length > 0));
  const matched = pool.filter(
    (opt) =>
      PRIMARY_START_KEYS.has(opt.key.toLowerCase()) ||
      normalizedRoots.has(opt.key.toLowerCase()) ||
      normalizedRoots.has(opt.element.toLowerCase()),
  );
  const hasRootFilter = matched.length > 0 && matched.length < pool.length;
  return { visible: hasRootFilter && !showAllStarts ? matched : pool, hasRootFilter, unlockedCount: pool.length };
}

export function DaoDoToolbar({
  activeTab, daoState, topology = null, catalogs = null, errorMsg, busy, readOnly = false,
  searchInputRef, kindFilter, elementFilter, hasActiveFilter, matchCount,
  masteryMode, masteryCount, masteryActiveCount, masteryStagedCount = 0, armApplyTick = 0,
  plannedCount, pendingLines = [], canRespecSelected, payWithPill, seedsOpen, benchmarkBusy,
  rootElements = [], onToggleSeeds, onRunBenchmark, onSwitchTab, onSearchChange,
  onStepMatch, onSetKindFilter, onSetElementFilter, onToggleMasteryMode,
  onOpenMasteryPopover, onSelectStart, onClearPlan, onAllocatePlan, onRespecSelected, onTogglePill,
}: DaoDoToolbarProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const pillLabel = trUiText(locale, "Tẩy Mạch Đan", "Tẩy Mạch Đan", "洗脉丹", l10n);
  const sideTreeCount = daoState?.side_trees.length ?? 0;
  const startOptions = resolveStartOptions(topology);
  const canChooseStart = activeTab === "dao_do" && daoState !== null && daoState.open_nodes.length <= 1;
  const activeStartId = daoState?.start_id ?? startOptions[0]?.id ?? 0;
  const [armedStartId, setArmedStartId] = useState<number | null>(null);
  const [toolsOpen, setToolsOpen] = useState(false);
  const [showAllStarts, setShowAllStarts] = useState(false);
  const [applyTipOpen, setApplyTipOpen] = useState(false);
  const [applyArmed, setApplyArmed] = useState(false);
  const [pendingNav, setPendingNav] = useState<{ readonly kind: "tab"; readonly tab: DaoTabId } | { readonly kind: "leave" } | null>(null);
  const toolsAnchorRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    setArmedStartId(null);
    setApplyArmed(false);
    setToolsOpen(false);
    setPendingNav(null);
  }, [activeTab, activeStartId]);

  useEffect(() => {
    if (plannedCount === 0) setApplyArmed(false);
  }, [plannedCount]);

  useEffect(() => {
    if (armApplyTick > 0 && plannedCount > 0 && !busy && !readOnly) {
      setApplyArmed(true);
    }
  }, [armApplyTick, plannedCount, busy, readOnly]);

  useEffect(() => {
    if (!toolsOpen || typeof document === "undefined") return undefined;
    const onPointerDown = (ev: PointerEvent): void => {
      if (toolsAnchorRef.current !== null && ev.target instanceof Node && !toolsAnchorRef.current.contains(ev.target)) {
        setToolsOpen(false);
      }
    };
    document.addEventListener("pointerdown", onPointerDown, true);
    return () => document.removeEventListener("pointerdown", onPointerDown, true);
  }, [toolsOpen]);

  useFullScreenEscUnwind(() => {
    if (pendingNav !== null) { setPendingNav(null); return true; }
    if (applyArmed) { setApplyArmed(false); return true; }
    if (toolsOpen) { setToolsOpen(false); return true; }
    if (armedStartId === null) return false;
    setArmedStartId(null);
    return true;
  }, armedStartId !== null || applyArmed || toolsOpen || pendingNav !== null);

  const requestSwitchTab = (tab: DaoTabId): void => {
    if (tab === activeTab) return;
    if (plannedCount > 0) { setPendingNav({ kind: "tab", tab }); return; }
    onSwitchTab(tab);
  };

  const requestClose = (): boolean => {
    if (plannedCount > 0) { setPendingNav({ kind: "leave" }); return true; }
    return false;
  };

  const { visible: visibleStarts, hasRootFilter, unlockedCount } = filterVisibleStartOptions(
    startOptions, rootElements, daoState?.chaos_gate_open === true, showAllStarts,
  );
  const deltaSummary = formatBuildDeltaSummary(daoState, locale);

  return (
    <div className="dao-chrome">
      <header className="dao-topbar">
        <DaoTabsGroup
          activeTab={activeTab}
          sideTreeCount={sideTreeCount}
          locale={locale}
          l10n={l10n}
          onSwitchTab={requestSwitchTab}
          onRequestClose={requestClose}
        />

        <DaoPointsAndMasteryGroups
          daoState={daoState}
          catalogs={catalogs}
          activeTab={activeTab}
          pendingCount={plannedCount}
          pendingLines={pendingLines}
          masteryMode={masteryMode}
          masteryActiveCount={masteryActiveCount}
          masteryCount={masteryCount}
          masteryStagedCount={masteryStagedCount}
          locale={locale}
          l10n={l10n}
          onToggleMasteryMode={onToggleMasteryMode}
          onOpenMasteryPopover={onOpenMasteryPopover}
        />

        <div className="dao-topbar-right">
          {(activeTab === "dao_do" || activeTab === "the_way") && (
            <DaoToolbarGroup groupId="search">
              <div className="dao-search-wrap">
                <UncontrolledTextInput
                  type="search"
                  inputRef={searchInputRef}
                  className="ttd-input dao-search-input"
                  placeholder={trUiText(locale, "Search (Ctrl+F)", "Tìm kiếm (Ctrl+F)", "搜索 (Ctrl+F)", l10n)}
                  ariaLabel={trUiText(locale, "Search Dao Do nodes", "Tìm nút Đạo Đồ", "搜索道图节点", l10n)}
                  onDebouncedChange={(_raw, folded) => onSearchChange(folded)}
                />
                {hasActiveFilter && <span className="dao-match-badge" data-testid="dao-match-count">{matchCount}</span>}
                <button type="button" className="ttd-btn ttd-btn-compact dao-step-btn" aria-label={trUiText(locale, "Previous search match", "Kết quả trước", "上一个匹配", l10n)} disabled={!hasActiveFilter || matchCount === 0} onClick={() => onStepMatch(-1)}>&lt;</button>
                <button type="button" className="ttd-btn ttd-btn-compact dao-step-btn" aria-label={trUiText(locale, "Next search match", "Kết quả tiếp", "下一个匹配", l10n)} disabled={!hasActiveFilter || matchCount === 0} onClick={() => onStepMatch(1)}>&gt;</button>
              </div>
            </DaoToolbarGroup>
          )}

          <DaoToolbarGroup groupId="plan">
            <div
              className="dao-tip-anchor"
              onMouseEnter={() => setApplyTipOpen(true)}
              onMouseLeave={() => setApplyTipOpen(false)}
              onFocus={() => setApplyTipOpen(true)}
              onBlur={() => setApplyTipOpen(false)}
            >
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact dao-icon-btn ${plannedCount > 0 ? "ttd-btn-commit" : ""}`}
                disabled={busy || readOnly || plannedCount === 0}
                data-testid="btn-dao-allocate"
                onClick={() => { if (plannedCount > 0) setApplyArmed((v) => !v); }}
              >
                <DaoBtnIcon src="/assets/icons/ui/seal_way_mastered.png" />
                <span>
                  {plannedCount > 0
                    ? trUiText(locale, `Allocate (${plannedCount})`, `Phân bổ (${plannedCount})`, `分配 (${plannedCount})`, l10n)
                    : trUiText(locale, "Apply (0)", "Áp dụng (0)", "应用 (0)", l10n)}
                </span>
              </button>
              {applyTipOpen && (
                <DaoRichTooltip
                  tip={buildApplyTooltipContent(plannedCount, activeTab, deltaSummary, pendingLines, locale)}
                  testId="dao-apply-tooltip"
                  align="right"
                />
              )}
            </div>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={plannedCount === 0} data-testid="btn-dao-clear-plan" onClick={onClearPlan}>
              {trUiText(locale, "Reset", "Đặt lại", "重置", l10n)}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy || readOnly || !canRespecSelected}
              title={!canRespecSelected ? trUiText(locale, "Select an allocated non-start node to respec its subtree.", "Chọn một nút đã mở (không phải điểm khởi đầu) để tẩy nhánh.", "选中已点亮的非起点节点即可洗点其分支。", l10n) : undefined}
              data-testid="btn-dao-respec"
              onClick={onRespecSelected}
            >
              {trUiText(locale, "Respec", "Tẩy điểm", "洗点", l10n)}
            </button>
          </DaoToolbarGroup>
        </div>
      </header>

      {/* Inline 2-step Apply confirmation */}
      {applyArmed && plannedCount > 0 && (
        <div className="dao-confirm-row" role="alert" data-testid="dao-apply-confirm-row">
          <span>
            {trUiText(locale, `Commit ${plannedCount} planned allocation(s)?`, `Xác nhận phân bổ ${plannedCount} mục đã chọn?`, `确认应用 ${plannedCount} 项规划？`, l10n)}
          </span>
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || readOnly} data-testid="btn-dao-allocate-confirm" onClick={() => { setApplyArmed(false); onAllocatePlan(); }}>
            {trUiText(locale, "Confirm Apply", "Xác nhận", "确认应用", l10n)}
          </button>
          <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-dao-allocate-cancel" onClick={() => setApplyArmed(false)}>
            {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
          </button>
        </div>
      )}

      {/* Inline Leave / Switch-tab confirmation when unsaved plan exists */}
      {pendingNav !== null && (
        <div className="dao-confirm-row" role="alert" data-testid="dao-tab-confirm-row">
          <span>
            {pendingNav.kind === "leave"
              ? trUiText(locale, `You have a pending plan of ${plannedCount} point(s). Keep or discard before leaving?`, `Bạn đang có kế hoạch ${plannedCount} điểm chưa lưu. Giữ lại hay hủy khi rời đi?`, `当前有 ${plannedCount} 点未提交规划。离开前保留还是放弃？`, l10n)
              : trUiText(locale, `You have an uncommitted plan of ${plannedCount} point(s) on this tab.`, `Bạn có kế hoạch ${plannedCount} điểm chưa áp dụng ở thẻ này.`, `当前标签页有 ${plannedCount} 点未提交规划。`, l10n)}
          </span>
          <div className="dao-row">
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid="btn-confirm-keep-plan"
              onClick={() => {
                const nav = pendingNav;
                setPendingNav(null);
                if (nav.kind === "tab") onSwitchTab(nav.tab);
                else closeActiveFullScreen();
              }}
            >
              {trUiText(locale, "Keep", "Giữ lại", "保留", l10n)}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              data-testid="btn-confirm-discard-plan"
              onClick={() => {
                const nav = pendingNav;
                setPendingNav(null);
                onClearPlan();
                if (nav.kind === "tab") onSwitchTab(nav.tab);
                else closeActiveFullScreen();
              }}
            >
              {trUiText(locale, "Discard", "Hủy bỏ", "放弃", l10n)}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setPendingNav(null)}>
              {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
            </button>
          </div>
        </div>
      )}

      {errorMsg !== null && <div className="dao-error-banner" role="alert" data-testid="dao-error">{errorMsg}</div>}

      {/* PlanDeltaBadge on sub-tabs when uncommitted plan exists */}
      {activeTab !== "dao_do" && plannedCount > 0 && (
        <div className="dao-toolbar">
          <span className="dao-plan-delta-badge" data-testid="dao-plan-delta-badge">
            {deltaSummary || trUiText(locale, `Plan pending: ${plannedCount} pt(s)`, `Kế hoạch chờ: ${plannedCount} điểm`, `待定规划：${plannedCount} 点`, l10n)}
          </span>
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
            {plannedCount > 0 && (
              <span className="dao-plan-delta-badge" data-testid="dao-plan-delta-badge">
                {deltaSummary || trUiText(locale, `Plan: ${plannedCount} pt(s)`, `Dự kiến: ${plannedCount} điểm`, `规划：${plannedCount} 点`, l10n)}
              </span>
            )}
          </div>

          <div className="dao-toolbar-right">
            <DaoToolbarGroup groupId="secondary">
              <select
                className="dao-select"
                aria-label={trUiText(locale, "Filter element", "Lọc ngũ hành", "筛选五行", l10n)}
                data-testid="dao-element-filter"
                value={elementFilter}
                onChange={(ev) => onSetElementFilter(ev.target.value)}
              >
                {DAO_ELEMENT_FILTERS.map((opt) => <option key={opt.id} value={opt.id}>{opt.label}</option>)}
              </select>
              <button type="button" className={`ttd-btn ttd-btn-compact ${masteryMode ? "ttd-btn-active" : ""}`} data-testid="btn-mastery-mode" onClick={onToggleMasteryMode}>
                {trUiText(locale, "Mastery Mode", "Chế độ Tinh Thông", "精通模式", l10n)}
              </button>
              <button type="button" className={`ttd-btn ttd-btn-compact dao-icon-btn ${seedsOpen ? "ttd-btn-active" : ""}`} data-testid="btn-dao-build-seeds-row" onClick={onToggleSeeds}>
                <DaoBtnIcon src="/assets/icons/symbols/sym_dao_mark.png" compact />
                <span>{trUiText(locale, "Build Seeds", "Đạo Chủng", "道种", l10n)}</span>
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact dao-icon-btn" disabled={benchmarkBusy || readOnly} data-testid="btn-dao-benchmark-row" onClick={onRunBenchmark}>
                <DaoBtnIcon src="/assets/icons/ui/badge_combat_jian.png" compact />
                <span>{benchmarkBusy ? trUiText(locale, "Running...", "Đang chạy...", "评测中...", l10n) : trUiText(locale, "Benchmark", "Đánh giá", "评测", l10n)}</span>
              </button>
            </DaoToolbarGroup>

            <div className="dao-tools-anchor" ref={toolsAnchorRef}>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact dao-icon-btn ${toolsOpen || seedsOpen || benchmarkBusy || payWithPill ? "ttd-btn-active" : ""}`}
                data-testid="btn-dao-tools-menu"
                aria-expanded={toolsOpen}
                aria-haspopup="true"
                onClick={() => setToolsOpen((v) => !v)}
              >
                <DaoBtnIcon src="/assets/icons/symbols/sym_dao_mark.png" compact />
                <span>{trUiText(locale, "Tools", "Công cụ", "工具", l10n)}</span>
              </button>
              {toolsOpen && (
                <div className="dao-tools-popover" data-testid="dao-tools-popover">
                  <span className={`dao-gate-pill ${daoState?.chaos_gate_open ? "dao-gate-open" : ""}`} data-testid="dao-chaos-gate">
                    {trUiText(locale, "Chaos Gate", "Cổng Hỗn Độn", "混沌之门", l10n)}:{" "}
                    {daoState?.chaos_gate_open ? trUiText(locale, "OPEN", "MỞ", "已开启", l10n) : trUiText(locale, "SEALED", "PHONG", "已封印", l10n)}
                  </span>
                  <label className="dao-pill-toggle dao-pill-chip">
                    <input type="checkbox" data-testid="toggle-dao-pill" checked={payWithPill} onChange={(ev) => onTogglePill(ev.target.checked)} />
                    {pillLabel}
                  </label>
                  <button type="button" className={`ttd-btn ttd-btn-compact dao-icon-btn ${seedsOpen ? "ttd-btn-active" : ""}`} data-testid="btn-dao-build-seeds" onClick={() => { setToolsOpen(false); onToggleSeeds(); }}>
                    <DaoBtnIcon src="/assets/icons/symbols/sym_dao_mark.png" compact />
                    <span>{trUiText(locale, "Build Seeds (Đạo Chủng)", "Đạo Chủng", "道种", l10n)}</span>
                  </button>
                  <button type="button" className="ttd-btn ttd-btn-compact dao-icon-btn" disabled={benchmarkBusy || readOnly} data-testid="btn-dao-benchmark" onClick={() => { setToolsOpen(false); onRunBenchmark(); }}>
                    <DaoBtnIcon src="/assets/icons/ui/badge_combat_jian.png" compact />
                    <span>{benchmarkBusy ? trUiText(locale, "Running...", "Đang chạy...", "评测中...", l10n) : trUiText(locale, "Benchmark (24 Fights)", "Đánh giá (24 trận)", "演武评测 (24场)", l10n)}</span>
                  </button>
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {canChooseStart && (
        <DaoStartRow
          visibleStarts={visibleStarts}
          topology={topology}
          catalogs={catalogs}
          activeStartId={activeStartId}
          armedStartId={armedStartId}
          busy={busy}
          readOnly={readOnly}
          hasRootFilter={hasRootFilter}
          showAllStarts={showAllStarts}
          unlockedCount={unlockedCount}
          locale={locale}
          l10n={l10n}
          onArmStart={setArmedStartId}
          onSelectStart={onSelectStart}
          onToggleShowAll={() => setShowAllStarts((v) => !v)}
        />
      )}
    </div>
  );
}
