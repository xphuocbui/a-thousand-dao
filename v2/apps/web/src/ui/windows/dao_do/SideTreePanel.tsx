/**
 * Interactive Side-Trees tab mirroring `dao_do/side_tree_view.gd`:
 * - Left switcher listing held technique/artifact side-trees + browsable template catalog
 * - Dormant/inactive banner preserving allocated ranks when a tree is unequipped/inactive
 * - Interactive SVG DAG canvas (`SideTreeCanvas`) with real parent->child edges, polygon kinds,
 *   painted glyphs, rank pips, and Arrow-key spatial navigation
 * - The Side-Tree part of the shared plan (`use_dao_plans.ts`): queue, unqueue, Apply, Reset
 * - Live `build_delta` preview ribbon, decorated `mod_lines_per_rank` & `mod_lines_active`
 * - BFS leaf-connectivity guard before unallocate + 2-step inline refund confirm (LT vs Tẩy Mạch Đan)
 *
 * Strictly zero raw color literals, zero unsafe casts, LF only.
 */

import { useMemo, useState } from "react";
import type { DaoDoView, DaoSideTreeDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { trUiText } from "../../../l10n/ui_text.js";
import {
  WATERMARK_BAGUA_URL,
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
} from "../../components/asset_resolvers.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { formatElementName } from "./dao_card_format.js";
import type { SideTreeCatalogEntry } from "./dao_data_client.js";
import { formatSideTreeKind } from "./dao_filters.js";
import type { SideTreePlan } from "./dao_plan_store.js";
import { describeTabPlan, formatPlanPoints, type DaoTabPlan } from "./dao_plan_summary.js";
import { resolveDaoRespecCosts, resolveTreeRespecCostLt, withRespecCostAndToken } from "./dao_respec_costs.js";
import {
  buildDecoratedSideNodeModLines,
  canPlanSideTreeNode,
  computeEffectiveSideRanks,
  computeSideTreePlanDeltaLines,
  countPlannedRanks,
  evaluateSideTreeUnallocate,
} from "./side_tree_graph.js";
import { SideTreeCanvas } from "./SideTreeCanvas.js";

export interface SideTreePanelProps {
  readonly state: DaoDoView;
  readonly catalog: readonly SideTreeCatalogEntry[];
  /** Pending Side-Tree plan; it may belong to a tree other than the one on screen. */
  readonly sidePlan?: SideTreePlan | null;
  readonly plan?: DaoTabPlan | null;
  readonly payWithPill: boolean;
  readonly respecPills?: number;
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly onApply: (treeId: string, nodeId: string) => void;
  /** Replaces the plan with `nodeIds` of `treeId`; an empty list resets it. */
  readonly onPlanChange?: (treeId: string, nodeIds: readonly string[]) => void;
  /** Opens the shared Apply confirm in the toolbar. */
  readonly onRequestApplyPlan?: () => void;
  readonly onUnallocate: (treeId: string, nodeId: string, usePill?: boolean) => void;
  readonly onTogglePill: (val: boolean) => void;
}

export function SideTreePanel({
  state, catalog, sidePlan = null, plan = null, payWithPill, respecPills, busy, readOnly = false,
  onApply, onPlanChange, onRequestApplyPlan, onUnallocate, onTogglePill,
}: SideTreePanelProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const [foldedQuery, setFoldedQuery] = useState("");
  const [selectedTreeId, setSelectedTreeId] = useState<string | null>(
    sidePlan?.treeId ?? state.side_trees[0]?.tree_id ?? null,
  );
  const [selectedNodeId, setSelectedNodeId] = useState<string | null>(null);
  const [hoveredNodeId, setHoveredNodeId] = useState<string | null>(null);
  const [armedRefundNode, setArmedRefundNode] = useState<string | null>(null);
  const useCb = isDocumentColorblind();

  const kindLine = (kind: string, element: string): string =>
    [formatSideTreeKind(kind, locale), formatElementName(element, locale)].filter((part) => part.length > 0).join(" · ");
  const nodeCountText = (count: number): string =>
    trUiText(locale, `${count} nodes`, `${count} nút`, `${count} 个节点`, l10n);

  const filteredCatalog = useMemo(() => {
    const q = foldedQuery.trim();
    if (q.length === 0) return catalog;
    return catalog.filter((t) =>
      fold(`${t.title} ${t.subtitle} ${t.id} ${t.element} ${formatElementName(t.element, locale)} ${formatSideTreeKind(t.kind, locale)}`).includes(q));
  }, [catalog, foldedQuery, locale]);

  const activeTree: DaoSideTreeDto | null =
    selectedTreeId !== null
      ? (state.side_trees.find((t) => t.tree_id === selectedTreeId) ?? null)
      : (state.side_trees[0] ?? null);

  const activeTemplate: SideTreeCatalogEntry | null =
    activeTree === null
      ? (filteredCatalog.find((t) => t.id === selectedTreeId) ?? filteredCatalog[0] ?? null)
      : null;

  const activeNode =
    activeTree?.nodes.find((n) => n.id === selectedNodeId) ??
    activeTree?.nodes[0] ??
    null;

  const planTree = sidePlan !== null ? (state.side_trees.find((t) => t.tree_id === sidePlan.treeId) ?? null) : null;
  const planCount = sidePlan?.nodeIds.length ?? 0;
  const isPlanElsewhere = sidePlan !== null && planCount > 0 && sidePlan.treeId !== activeTree?.tree_id;
  const selectTree = (treeId: string, nodeId: string | null): void => {
    setSelectedTreeId(treeId);
    setSelectedNodeId(nodeId);
    setArmedRefundNode(null);
  };
  const activePlan = activeTree !== null && sidePlan?.treeId === activeTree.tree_id ? sidePlan.nodeIds : [];

  const handleQueueAdd = (nodeId: string): void => {
    if (!activeTree || readOnly || busy) return;
    if (!canPlanSideTreeNode(activeTree, activePlan, nodeId, state.budget.unspent, locale).ok) return;
    onPlanChange?.(activeTree.tree_id, [...activePlan, nodeId]);
  };

  /** Ranks that needed the removed one leave with it: the shared plan is revalidated on every change. */
  const handleQueueRemove = (nodeId: string): void => {
    const idx = activePlan.lastIndexOf(nodeId);
    if (!activeTree || idx < 0) return;
    onPlanChange?.(activeTree.tree_id, activePlan.filter((_, i) => i !== idx));
  };

  const baseRespecCostLt = resolveTreeRespecCostLt(activeTree, resolveDaoRespecCosts(state));
  const freeRespecTokens = Math.max(0, state.free_respec_tokens ?? 0);
  const blockReason = plan?.blockReason ?? "";
  const effectiveRespecPills = Math.max(0, respecPills ?? state.respec_pills ?? 0);
  const effRanks = activeTree ? computeEffectiveSideRanks(activeTree.nodes, activePlan) : new Map<string, number>();
  const deltaLines = activeTree ? computeSideTreePlanDeltaLines(activeTree, activePlan, hoveredNodeId) : [];

  // Optional dormant detection (reads optional runtime flag safely with typed narrowing).
  const isDormant = activeTree !== null && (
    (activeTree as { readonly active?: boolean }).active === false ||
    (activeTree as { readonly dormant?: boolean }).dormant === true
  );

  const planButtons = sidePlan !== null && planCount > 0 && (
    <>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        disabled={busy || readOnly || blockReason.length > 0}
        title={blockReason || undefined}
        data-testid="btn-sidetree-apply-plan"
        onClick={onRequestApplyPlan}
      >
        {trUiText(locale, `Apply Plan (${planCount})`, `Áp dụng (${planCount})`, `应用规划 (${planCount})`, l10n)}
      </button>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        disabled={busy || readOnly}
        data-testid="btn-sidetree-reset-plan"
        onClick={() => onPlanChange?.(sidePlan.treeId, [])}
      >
        {trUiText(locale, "Reset Plan", "Đặt lại", "重置规划", l10n)}
      </button>
    </>
  );

  return (
    <section
      className="dao-side-overlay"
      data-testid="dao-side-tree-panel"
      style={{ display: "flex", flexDirection: "column", gap: 10 }}
    >
      {/* Top header */}
      <div className="dao-row" style={{ justifyContent: "space-between" }}>
        <div>
          <h2 className="dao-card-title" style={{ marginBottom: 2 }}>
            {trUiText(locale, "Side-Trees (Techniques & Artifacts)", "Nhánh Phụ (Công Pháp & Pháp Bảo)", "支脉（功法与法宝）", l10n)}
          </h2>
          <div className="dao-muted">
            {trUiText(
              locale,
              `Shared budget spent: ${state.budget.side} · Unspent: ${state.budget.unspent}`,
              `Điểm nhánh phụ: ${state.budget.side} · Còn lại: ${state.budget.unspent}`,
              `已用支脉点数：${state.budget.side} · 未分配：${state.budget.unspent}`,
              l10n,
            )}
          </div>
        </div>
        <div className="dao-row">
          {!isPlanElsewhere && planButtons}
          <label className="dao-pill-toggle dao-pill-chip">
            <input
              type="checkbox"
              checked={payWithPill}
              onChange={(ev) => onTogglePill(ev.target.checked)}
            />
            {trUiText(locale, "Respec with Tẩy Mạch Đan", "Tẩy điểm bằng Tẩy Mạch Đan", "使用洗脉丹洗点", l10n)}
          </label>
        </div>
      </div>

      {isPlanElsewhere && (
        <div className="dao-sidetree-delta-ribbon" style={{ justifyContent: "space-between" }} role="status" data-testid="sidetree-plan-elsewhere">
          <span>
            <InlineSymbol id="badge_star_dao" size={13} gapRight={4} />
            {planTree?.title ?? sidePlan.treeId}: {plan !== null ? `${describeTabPlan(plan, locale)} · ${formatPlanPoints(plan.pointCost, locale)}` : planCount}
          </span>
          <div className="dao-row">
            <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-sidetree-show-plan" onClick={() => selectTree(sidePlan.treeId, sidePlan.nodeIds[0] ?? null)}>
              {trUiText(locale, "Show", "Xem", "查看", l10n)}
            </button>
            {planButtons}
          </div>
        </div>
      )}

      {/* 2-column v1 layout: Left switcher rail | Right interactive DAG canvas + inspector */}
      <div
        style={{
          flex: 1,
          minHeight: 0,
          display: "grid",
          gridTemplateColumns: "280px minmax(0, 1fr)",
          gap: 10,
        }}
      >
        {/* Left switcher rail */}
        <aside className="dao-card" style={{ display: "flex", flexDirection: "column", gap: 8, overflowY: "auto" }}>
          <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-brass-bright)", textTransform: "uppercase" }}>
            {trUiText(locale, "Active Held Trees", "Nhánh Đang Sở Hữu", "已持有支脉", l10n)} ({state.side_trees.length})
          </div>

          {state.side_trees.length === 0 ? (
            <div className="dao-muted" style={{ fontStyle: "italic" }}>
              {trUiText(
                locale,
                "Equip a technique or artifact with a side-tree to allocate ranks.",
                "Trang bị công pháp hoặc pháp bảo có nhánh phụ để phân bổ điểm.",
                "装备附带支脉的功法或法宝后即可分配点数。",
                l10n,
              )}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {state.side_trees.map((tree) => {
                const isSelected = activeTree?.tree_id === tree.tree_id;
                const freeLeft = Math.max(0, tree.free_remaining ?? 0);
                return (
                  <button
                    key={tree.tree_id}
                    type="button"
                    className={`dao-list-item ${isSelected ? "dao-list-item-active" : ""}`}
                    data-testid={`btn-sidetree-select-${tree.tree_id}`}
                    onClick={() => selectTree(tree.tree_id, tree.nodes[0]?.id ?? null)}
                  >
                    <div className="dao-row" style={{ gap: 7, flexWrap: "nowrap" }}>
                      <img
                        src={resolveItemIcon(tree.tree_id, tree.kind)}
                        alt=""
                        aria-hidden="true"
                        width={22}
                        height={22}
                        style={{ flexShrink: 0, objectFit: "contain" }}
                      />
                      <div style={{ minWidth: 0, flex: 1 }}>
                        <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", display: "flex", alignItems: "center", gap: 5 }}>
                          <span style={{ overflow: "hidden", textOverflow: "ellipsis" }}>{tree.title}</span>
                          {tree.is_natal === true && (
                            <span className="dao-natal-badge" data-testid={`sidetree-natal-badge-${tree.tree_id}`}>
                              {trUiText(locale, "Natal", "Bản Mệnh", "本命", l10n)}
                            </span>
                          )}
                        </div>
                        <div className="dao-muted">
                          {formatSideTreeKind(tree.kind, locale)} · {trUiText(
                            locale,
                            `${tree.points_spent} pts (${tree.free_spent} free${freeLeft > 0 ? `, ${freeLeft} left` : ""})`,
                            `${tree.points_spent} điểm (${tree.free_spent} miễn phí${freeLeft > 0 ? `, còn ${freeLeft}` : ""})`,
                            `${tree.points_spent} 点（${tree.free_spent} 免费${freeLeft > 0 ? `，剩余 ${freeLeft}` : ""}）`,
                            l10n,
                          )}
                        </div>
                      </div>
                      {planCount > 0 && sidePlan?.treeId === tree.tree_id && (
                        <span className="dao-tab-plan" data-testid={`sidetree-plan-badge-${tree.tree_id}`} title={trUiText(locale, "Plan not applied yet", "Kế hoạch chưa áp dụng", "规划尚未应用", l10n)}>+{planCount}</span>
                      )}
                    </div>
                  </button>
                );
              })}
            </div>
          )}

          <div style={{ paddingTop: 6, borderTop: "1px solid var(--ttd-brass-line)", display: "flex", flexDirection: "column", gap: 6 }}>
            <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-brass-bright)", textTransform: "uppercase" }}>
              {trUiText(locale, "Template Catalog", "Thư Viện Mẫu", "支脉图鉴", l10n)} ({filteredCatalog.length})
            </div>
            <UncontrolledTextInput
              type="search"
              className="ttd-input"
              placeholder={trUiText(locale, "Filter templates...", "Lọc mẫu nhánh phụ...", "筛选支脉模板...", l10n)}
              ariaLabel={trUiText(locale, "Filter side-tree templates", "Lọc mẫu nhánh phụ", "筛选支脉模板", l10n)}
              onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)}
            />
            <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 260, overflowY: "auto" }}>
              {filteredCatalog.slice(0, 60).map((tpl) => {
                const isSelected = activeTree === null && activeTemplate?.id === tpl.id;
                return (
                  <button
                    key={tpl.id}
                    type="button"
                    className={`dao-list-item ${isSelected ? "dao-list-item-active" : ""}`}
                    onClick={() => setSelectedTreeId(tpl.id)}
                  >
                    <div className="dao-row" style={{ gap: 6, flexWrap: "nowrap" }}>
                      <img
                        src={resolveElementIcon(tpl.element, useCb)}
                        alt=""
                        aria-hidden="true"
                        width={18}
                        height={18}
                        style={{ flexShrink: 0, objectFit: "contain" }}
                      />
                      <div style={{ minWidth: 0, flex: 1 }}>
                        <div style={{ fontWeight: 600, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                          {tpl.title}
                        </div>
                        <div className="dao-muted">
                          {kindLine(tpl.kind, tpl.element)} · {nodeCountText(tpl.nodeCount)}
                        </div>
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          </div>
        </aside>

        {/* Right DAG canvas + dormant banner + build delta + node inspector */}
        <div className="dao-card" style={{ position: "relative", overflow: "hidden", display: "flex", flexDirection: "column", gap: 8, padding: 12 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" className="dao-way-header-wm" />

          {activeTree !== null ? (
            <>
              <div className="dao-row" style={{ justifyContent: "space-between", position: "relative" }}>
                <div className="dao-row" style={{ gap: 10 }}>
                  <span className="ttd-kit-crest-socket" style={{ width: 40, height: 40 }}>
                    <img src={resolveItemIcon(activeTree.tree_id, activeTree.kind)} alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
                  </span>
                  <div>
                    <div className="dao-row" style={{ gap: 6 }}>
                      <h3 className="dao-card-title" style={{ margin: 0 }}>{activeTree.title}</h3>
                      {activeTree.is_natal === true && (
                        <span className="dao-natal-badge" data-testid="sidetree-active-natal-badge">
                          {trUiText(locale, `Natal Artifact (+${activeTree.free_available} free)`, `Bản Mệnh Pháp Bảo (+${activeTree.free_available} miễn phí)`, `本命法宝（+${activeTree.free_available} 免费）`, l10n)}
                        </span>
                      )}
                    </div>
                    <div className="dao-muted">
                      {formatSideTreeKind(activeTree.kind, locale)} · {trUiText(
                        locale,
                        `${activeTree.points_spent} pts spent (${activeTree.free_spent} free · ${Math.max(0, activeTree.free_remaining ?? 0)} free left)`,
                        `Đã dùng ${activeTree.points_spent} điểm (${activeTree.free_spent} miễn phí · còn ${Math.max(0, activeTree.free_remaining ?? 0)} miễn phí)`,
                        `已用 ${activeTree.points_spent} 点（${activeTree.free_spent} 免费 · 剩余 ${Math.max(0, activeTree.free_remaining ?? 0)} 免费）`,
                        l10n,
                      )}
                    </div>
                  </div>
                </div>
                <span className="dao-muted">
                  {trUiText(locale, "Arrow keys navigate · Enter queues rank", "Phím mũi tên di chuyển · Enter thêm kế hoạch", "方向键切换 · Enter 加入规划", l10n)}
                </span>
              </div>

              {isDormant && (
                <div className="dao-sidetree-dormant" role="status" data-testid="sidetree-inactive-banner">
                  <InlineSymbol id="status_warn" size={15} gapRight={6} />
                  <span>
                    {trUiText(
                      locale,
                      "Dormant tree — allocated ranks are preserved and reactivate when re-equipped.",
                      "Nhánh tạm nghỉ — các bậc đã phân bổ được giữ nguyên và sẽ kích hoạt lại khi trang bị.",
                      "休眠支脉——已分配等级会保留，重新装备后自动生效。",
                      l10n,
                    )}
                  </span>
                </div>
              )}

              <SideTreeCanvas
                tree={activeTree}
                selectedNodeId={activeNode?.id ?? null}
                planNodeIds={activePlan}
                sharedUnspent={state.budget.unspent}
                readOnly={readOnly}
                onSelectNode={(nid) => {
                  setSelectedNodeId(nid);
                  setArmedRefundNode(null);
                }}
                onHoverNode={setHoveredNodeId}
                onQueuePlanRank={handleQueueAdd}
              />

              {deltaLines.length > 0 && (
                <div className="dao-sidetree-delta-ribbon" data-testid="sidetree-build-delta-ribbon">
                  <InlineSymbol id="badge_star_dao" size={14} gapRight={5} />
                  <strong>{trUiText(locale, "Build Delta:", "Biến động:", "构筑变化：", l10n)}</strong>{" "}
                  <span>{deltaLines.slice(0, 3).join(" · ")}</span>
                </div>
              )}

              {/* Bottom node inspector with mod breakdown, queue actions, BFS guard & 2-step refund */}
              {activeNode !== null && (() => {
                const freeRemaining = Math.max(0, activeTree.free_remaining ?? activeTree.free_available ?? 0);
                const noPoints = state.budget.unspent <= 0 && freeRemaining <= 0;
                const effRank = effRanks.get(activeNode.id) ?? activeNode.rank;
                const plannedHere = countPlannedRanks(activePlan, activeNode.id);
                const planCheck = canPlanSideTreeNode(activeTree, activePlan, activeNode.id, state.budget.unspent, locale);
                const unallocCheck = evaluateSideTreeUnallocate(activeTree, activeNode.id, baseRespecCostLt);
                const modLines = buildDecoratedSideNodeModLines(activeNode.desc, effRank, locale);
                const isArmed = armedRefundNode === activeNode.id;

                return (
                  <div className="dao-sidetree-inspector" data-testid="sidetree-node-inspector">
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <strong style={{ color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-small)" }}>
                        {activeNode.name} · {trUiText(locale, "Rank", "Bậc", "等级", l10n)} {activeNode.rank}
                        {plannedHere > 0 ? ` (+${plannedHere})` : ""}/{activeNode.max_rank}
                      </strong>
                      {modLines.perRank.length > 0 && (
                        <div className="dao-muted" style={{ marginTop: 2 }} data-testid="sidetree-mod-per-rank">
                          {trUiText(locale, "Per rank:", "Mỗi bậc:", "每级：", l10n)} {modLines.perRank.join(" · ")}
                        </div>
                      )}
                      {modLines.active.length > 0 && (
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)", marginTop: 2 }} data-testid="sidetree-mod-active">
                          {trUiText(locale, "Active:", "Đang có:", "当前生效：", l10n)} {modLines.active.join(" · ")}
                        </div>
                      )}
                      {activeNode.rank > 0 && !unallocCheck.ok && unallocCheck.reasonCode === "would_disconnect" && (
                        <div className="dao-hover-warn" style={{ marginTop: 2 }} data-testid="sidetree-disconnect-guard">
                          {trUiText(
                            locale,
                            `Cannot unallocate: would disconnect ${unallocCheck.disconnectedCount} allocated child node(s).`,
                            `Không thể tẩy điểm: sẽ làm đứt ${unallocCheck.disconnectedCount} nút con đã mở.`,
                            `无法洗点：会导致 ${unallocCheck.disconnectedCount} 个已点亮子节点断连。`,
                            l10n,
                          )}
                        </div>
                      )}
                    </div>

                    <div className="dao-row">
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        data-testid="btn-sidetree-plan-add"
                        disabled={busy || readOnly || !planCheck.ok}
                        title={planCheck.ok ? undefined : planCheck.reason}
                        onClick={() => handleQueueAdd(activeNode.id)}
                      >
                        {trUiText(locale, "Queue +1", "Thêm +1", "规划 +1", l10n)}
                      </button>
                      {plannedHere > 0 && (
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          data-testid="btn-sidetree-plan-remove"
                          disabled={busy || readOnly}
                          onClick={() => handleQueueRemove(activeNode.id)}
                        >
                          {trUiText(locale, "Unqueue −1", "Bỏ −1", "取消 −1", l10n)}
                        </button>
                      )}
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        data-testid="btn-sidetree-apply"
                        disabled={busy || readOnly || activeNode.rank >= activeNode.max_rank || noPoints}
                        title={
                          readOnly
                            ? trUiText(locale, "Read-only inspection.", "Chỉ xem (không thể chỉnh sửa).", "只读查看。", l10n)
                            : freeRemaining > 0
                              ? trUiText(locale, `${freeRemaining} free rank(s) available.`, `Còn ${freeRemaining} điểm miễn phí.`, `尚有 ${freeRemaining} 点免费等级。`, l10n)
                              : state.budget.unspent <= 0
                                ? trUiText(locale, "No unspent points in shared pool.", "Không còn điểm chưa phân bổ.", "共享点数池已用尽。", l10n)
                                : undefined
                        }
                        onClick={() => onApply(activeTree.tree_id, activeNode.id)}
                      >
                        {freeRemaining > 0
                          ? trUiText(locale, `+ Allocate (Free: ${freeRemaining})`, `+ Phân bổ (Miễn phí: ${freeRemaining})`, `+ 分配（免费：${freeRemaining}）`, l10n)
                          : trUiText(locale, "+ Allocate Rank", "+ Tăng Bậc", "+ 分配等级", l10n)}
                      </button>

                      {!isArmed ? (
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          data-testid="btn-sidetree-respec"
                          disabled={busy || readOnly || activeNode.rank <= 0 || !unallocCheck.ok}
                          title={!unallocCheck.ok && unallocCheck.reasonCode === "would_disconnect" ? trUiText(locale, "Would disconnect child node(s).", "Sẽ làm đứt nút con.", "会导致子节点断连。", l10n) : undefined}
                          onClick={() => setArmedRefundNode(activeNode.id)}
                        >
                          {trUiText(locale, "− Respec", "− Tẩy điểm", "− 洗点", l10n)}
                        </button>
                      ) : (
                        <div className="dao-row" data-testid="sidetree-refund-confirm">
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact ttd-btn-commit"
                            disabled={busy || readOnly}
                            data-testid="btn-sidetree-refund-stones"
                            onClick={() => {
                              setArmedRefundNode(null);
                              onUnallocate(activeTree.tree_id, activeNode.id, false);
                            }}
                          >
                            {withRespecCostAndToken(trUiText(locale, "Confirm", "Xác nhận", "确认", l10n), unallocCheck.costLt, locale, freeRespecTokens)}
                          </button>
                          {unallocCheck.refundsShared && unallocCheck.costLt !== 0 && effectiveRespecPills > 0 && (
                            <button
                              type="button" className="ttd-btn ttd-btn-compact"
                              disabled={busy || readOnly} data-testid="btn-sidetree-refund-pill"
                              onClick={() => { setArmedRefundNode(null); onUnallocate(activeTree.tree_id, activeNode.id, true); }}
                            >
                              {trUiText(locale, `Use Tẩy Mạch Đan (${effectiveRespecPills})`, `Dùng Tẩy Mạch Đan (${effectiveRespecPills})`, `使用洗脉丹 (${effectiveRespecPills})`, l10n)}
                            </button>
                          )}
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            onClick={() => setArmedRefundNode(null)}
                          >
                            {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
                          </button>
                        </div>
                      )}
                    </div>
                  </div>
                );
              })()}
            </>
          ) : (
            <div style={{ position: "relative", display: "flex", flexDirection: "column", gap: 8 }}>
              <h3 className="dao-card-title">
                {activeTemplate !== null ? activeTemplate.title : trUiText(locale, "Side-Tree Preview", "Xem Trước Nhánh Phụ", "副树预览", l10n)}
              </h3>
              {activeTemplate !== null ? (
                <>
                  <div className="dao-row" style={{ gap: 8 }}>
                    <img src={resolveElementIcon(activeTemplate.element, useCb)} alt="" aria-hidden="true" width={26} height={26} style={{ objectFit: "contain" }} />
                    <span className="dao-muted">
                      {kindLine(activeTemplate.kind, activeTemplate.element)} ·{" "}
                      {trUiText(locale, `${activeTemplate.nodeCount} authored nodes`, `${activeTemplate.nodeCount} nút`, `${activeTemplate.nodeCount} 个节点`, l10n)}
                    </span>
                  </div>
                  {activeTemplate.subtitle && <div>{activeTemplate.subtitle}</div>}
                </>
              ) : (
                <div className="dao-muted">
                  {trUiText(
                    locale,
                    "Select a side-tree or template from the left switcher to inspect its nodes.",
                    "Chọn một nhánh phụ hoặc bản mẫu bên trái để xem các nút.",
                    "请从左侧列表选择一个副树或模板以查看节点。",
                    l10n,
                  )}
                </div>
              )}
            </div>
          )}
        </div>
      </div>
    </section>
  );
}
