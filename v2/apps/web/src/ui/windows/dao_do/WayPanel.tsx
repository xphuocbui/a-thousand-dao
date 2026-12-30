/**
 * 301-Way sidebar panel mirroring `dao_do/way_graph_view.gd`:
 * - Rich unlocked Way switcher cards (icon, accent stripe, state seal, progress bar, avatar badge, hover tooltip)
 * - Rich `WayHeaderPlaque` (56px badge, category pill, gloss, italic `dao_quote`, `theme_stats`, capstones tip button)
 * - `WayAdvisorStrip` contextual next-step banner
 * - The Way's part of the shared plan (`use_dao_plans.ts`) + inline LT-vs-pill unallocate confirm
 * - Live 301-Way catalog browser, Focus Category select, and pending Glimpse recovery banner
 *
 * Strictly zero raw color literals, zero unsafe casts, LF only.
 */

import { useMemo, useState } from "react";
import type { DaoDoView, DaoWayGraphNodeDto, DaoWayGraphView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { WATERMARK_BAGUA_URL } from "../../components/asset_resolvers.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { formatDaoKindLabel, formatScaledModLine, formatStatTextLine, resolveDaoNodeTitle } from "./dao_card_format.js";
import { DEFAULT_WAY_NODE_COST, type WayExtraMeta } from "./dao_catalog_extras.js";
import type { WayCatalogEntry } from "./dao_data_client.js";
import { resolvePendingGlimpseOffers } from "./dao_logic.js";
import type { WayPlan } from "./dao_plan_store.js";
import { describeTabPlan, formatPlanPoints, type DaoTabPlan } from "./dao_plan_summary.js";
import { resolveDaoRespecCosts, withRespecCostAndToken } from "./dao_respec_costs.js";
import { resolveWayEmblem, WayAdvisorStrip, WayHeaderPlaque } from "./WayHeaderPlaque.js";

export { resolvePendingGlimpseOffers };

export interface WayPanelProps {
  readonly state: DaoDoView;
  readonly waysCatalog: readonly WayCatalogEntry[];
  readonly wayExtrasById?: ReadonlyMap<string, WayExtraMeta>;
  /** Shared points per node. */
  readonly nodeCost?: number;
  /** Pending Way plan; it may belong to a Way other than the one on screen. */
  readonly wayPlan?: WayPlan | null;
  readonly plan?: DaoTabPlan | null;
  readonly activeWay: DaoWayGraphView | null;
  readonly selectedWayNode: DaoWayGraphNodeDto | null;
  readonly payWithPill: boolean;
  readonly respecPills?: number;
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly hasPendingGlimpse?: boolean;
  readonly onSelectWay: (wayId: string) => void;
  readonly onGlimpse: (slotIndex: number, focusCategory?: string) => void;
  readonly onSetFocusCategory?: (category: string) => void;
  readonly onConfirmUnlock: (wayId: string, startNodeId: number) => void;
  readonly onDeclineGlimpse: () => void;
  readonly onOpenGlimpseModal: (slotIndex?: number) => void;
  readonly onApplyNode: (wayId: string, nodeId: number) => void;
  /** Plans the route to a node of the Way on screen, or takes it back out of the plan. */
  readonly onTogglePlanNode?: (nodeId: number) => void;
  readonly onResetPlan?: () => void;
  /** Opens the shared Apply confirm in the toolbar. */
  readonly onRequestApplyPlan?: () => void;
  readonly onUnallocateNode: (wayId: string, nodeId: number, usePill?: boolean) => void;
  readonly onTogglePill: (val: boolean) => void;
}

const BASE_WAY_CATEGORIES = [
  "all", "arms", "arts", "companion", "craft", "defense", "element", "heaven", "life", "rules", "soul",
] as const;

export function WayPanel({
  state,
  waysCatalog,
  wayExtrasById,
  nodeCost = DEFAULT_WAY_NODE_COST,
  wayPlan = null,
  plan = null,
  activeWay,
  selectedWayNode,
  payWithPill,
  respecPills,
  busy,
  readOnly = false,
  hasPendingGlimpse = false,
  onSelectWay,
  onGlimpse,
  onSetFocusCategory,
  onConfirmUnlock,
  onDeclineGlimpse,
  onOpenGlimpseModal,
  onApplyNode,
  onTogglePlanNode,
  onResetPlan,
  onRequestApplyPlan,
  onUnallocateNode,
  onTogglePill,
}: WayPanelProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const [foldedQuery, setFoldedQuery] = useState("");
  const [category, setCategory] = useState<string>("all");
  const [showAllWays, setShowAllWays] = useState(false);
  const [armedConfirm, setArmedConfirm] = useState<string | null>(null);
  const [armedUnallocNode, setArmedUnallocNode] = useState<number | null>(null);
  const [hoveredSwitcherId, setHoveredSwitcherId] = useState<string | null>(null);

  const pendingUnlockOffers = useMemo(
    () => (hasPendingGlimpse ? resolvePendingGlimpseOffers(state, waysCatalog) : []),
    [hasPendingGlimpse, state, waysCatalog],
  );

  const wayCategories = useMemo(() => {
    const set = new Set<string>(BASE_WAY_CATEGORIES);
    for (const w of waysCatalog) {
      if (w.category && w.category.trim().length > 0) set.add(w.category);
    }
    const rest = [...set].filter((c) => c !== "all").sort((a, b) => a.localeCompare(b));
    return ["all", ...rest];
  }, [waysCatalog]);

  const filteredWays = useMemo(() => {
    const q = foldedQuery.trim();
    return waysCatalog.filter((w) => {
      if (category !== "all" && w.category !== category) return false;
      if (q.length === 0) return true;
      return fold(`${w.name} ${w.title} ${w.id} ${w.category} ${w.summary}`).includes(q);
    });
  }, [category, foldedQuery, waysCatalog]);

  const unlockedSet = useMemo(
    () => new Set(state.unlocked_ways.map((w) => w.way_id)),
    [state.unlocked_ways],
  );

  const activePlan = activeWay !== null && wayPlan?.wayId === activeWay.way_id ? wayPlan.nodeIds : [];
  const planCount = wayPlan?.nodeIds.length ?? 0;
  const planWayName = wayPlan === null ? null : (state.unlocked_ways.find((w) => w.way_id === wayPlan.wayId)?.name ?? wayPlan.wayId);
  const blockReason = plan?.blockReason ?? "";
  const activeWaySummary = activeWay !== null ? (state.unlocked_ways.find((w) => w.way_id === activeWay.way_id) ?? null) : null;
  const activeWayFreeAvail = Math.max(0, activeWaySummary?.free_available ?? 0);
  const activeWayFreeSpent = Math.max(0, activeWaySummary?.free_spent ?? 0);
  const activeWayFreeRem = Math.max(0, activeWaySummary?.free_remaining ?? 0);
  const canAffordNode = state.budget.unspent + activeWayFreeRem >= nodeCost;
  const activeExtra = activeWay ? wayExtrasById?.get(activeWay.way_id) : undefined;
  const activeCatMeta = activeWay ? waysCatalog.find((w) => w.id === activeWay.way_id) : undefined;
  const activeIsUnlocked = activeWay !== null && unlockedSet.has(activeWay.way_id);
  const activeWayNonStartOpen = activeWay !== null ? activeWay.open_nodes.filter((id) => id !== activeWay.start_id).length : 0;
  const unallocIsSubsidized = activeWayFreeSpent > 0 && activeWayNonStartOpen * nodeCost <= activeWayFreeSpent;
  const baseWayUnallocCostLt = resolveDaoRespecCosts(state).way;
  const unallocCostLt = unallocIsSubsidized ? 0 : baseWayUnallocCostLt;
  const freeRespecTokens = Math.max(0, state.free_respec_tokens ?? 0);
  const effectiveRespecPills = Math.max(0, respecPills ?? state.respec_pills ?? 0);
  const selectedMods = selectedWayNode?.mods ?? [];
  const selectedModLines = selectedMods.length > 0
    ? selectedMods.map((m) => formatScaledModLine(m, locale))
    : (selectedWayNode?.mod_summaries ?? []).map((line) => formatStatTextLine(line, locale));
  const waySlotCap = state.has_fifth_dao_slot ? 5 : 4;
  const isAvatarWay = (wayId: string, idx: number): boolean =>
    state.avatar_way_id ? wayId === state.avatar_way_id : idx >= 4;

  return (
    <aside className="dao-sidebar" data-testid="dao-way-panel">
      {hasPendingGlimpse && (
        <div
          className="dao-card"
          role="alert"
          data-testid="dao-pending-glimpse-banner"
          style={{
            borderColor: "var(--ttd-cinnabar-light)",
            backgroundColor: "var(--ttd-lacquer-elevated)",
            display: "flex",
            flexDirection: "column",
            gap: 6,
          }}
        >
          <strong style={{ color: "var(--ttd-amber-wood)" }}>
            {trUiText(locale, "Pending Way Glimpse — Resolve to continue", "Cơ Duyên Đại Đạo Đang Chờ — Giải quyết để tiếp tục", "待决大道灵光——请先抉择以继续", l10n)}
          </strong>
          <div className="dao-muted">
            {trUiText(locale, "Confirm unlocking an offered Way below, or decline this glimpse slot so other actions resume.", "Xác nhận mở khóa một Đại Đạo bên dưới, hoặc từ chối cơ duyên này để tiếp tục hành động khác.", "确认开启下方大道，或放弃此次感悟以恢复其他操作。", l10n)}
          </div>
          <div className="dao-row">
            {hasPendingGlimpse &&
              (state.pending_glimpse_rerolls_used ?? 0) < 1 &&
              (state.pending_glimpse_way_id === null || state.pending_glimpse_way_id === undefined || state.pending_glimpse_way_id.trim().length === 0) && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy || readOnly}
                  data-testid="btn-way-reroll-glimpse"
                  onClick={() => onGlimpse(0, state.dao_focus_category ?? "")}
                >
                  {trUiText(locale, "Reroll Glimpse (1/1)", "Đổi Cơ Duyên (1/1)", "重随灵光 (1/1)", l10n)}
                </button>
              )}
            {pendingUnlockOffers.map((offer) => {
              const startId = activeWay?.way_id === offer.way_id ? activeWay.start_id : 0;
              const armKey = `unlock:${offer.way_id}`;
              const isArmed = armedConfirm === armKey;
              return (
                <button
                  key={`confirm-${offer.slot_index}-${offer.way_id}`}
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy || readOnly}
                  data-testid={`btn-way-confirm-unlock-${offer.way_id}`}
                  onClick={() => {
                    if (!isArmed) { setArmedConfirm(armKey); return; }
                    setArmedConfirm(null);
                    onConfirmUnlock(offer.way_id, startId);
                  }}
                >
                  {isArmed
                    ? trUiText(locale, `Confirm Unlock ${offer.name}?`, `Xác nhận mở ${offer.name}?`, `确认开启 ${offer.name}？`, l10n)
                    : trUiText(locale, `Unlock: ${offer.name}`, `Mở: ${offer.name}`, `开启：${offer.name}`, l10n)}
                </button>
              );
            })}
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${armedConfirm === "decline" ? "ttd-btn-commit" : ""}`}
              disabled={busy || readOnly}
              data-testid="btn-way-decline-glimpse"
              onClick={() => {
                if (armedConfirm !== "decline") { setArmedConfirm("decline"); return; }
                setArmedConfirm(null);
                onDeclineGlimpse();
              }}
            >
              {armedConfirm === "decline"
                ? trUiText(locale, "Confirm Decline?", "Xác nhận từ chối?", "确认放弃？", l10n)
                : trUiText(locale, "Decline Glimpse", "Từ Chối Cơ Duyên", "放弃感悟", l10n)}
            </button>
            {armedConfirm !== null && (
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setArmedConfirm(null)}>
                {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
              </button>
            )}
          </div>
        </div>
      )}

      {/* Unlocked Way Switcher Cards (icons, accent stripe, state seal, progress bar, hover tooltip) */}
      {state.unlocked_ways.length > 0 && (
        <div className="dao-card" data-testid="dao-way-switcher" style={{ display: "flex", flexDirection: "column", gap: 5 }}>
          <div className="dao-row" style={{ justifyContent: "space-between" }}>
            <strong style={{ color: "var(--ttd-brass-bright)", fontSize: "var(--ttd-text-caption)" }}>
              {trUiText(locale, "Your Ways", "Đại Đạo Đã Mở", "已开启大道", l10n)} ({state.unlocked_ways.length}/{waySlotCap})
            </strong>
          </div>
          {state.unlocked_ways.map((w, idx) => {
            const isSel = activeWay?.way_id === w.way_id;
            const totalN = Math.max(1, w.node_count);
            const pct = Math.min(100, Math.round((w.open_nodes.length / totalN) * 100));
            const extra = wayExtrasById?.get(w.way_id);
            const isAvatar = isAvatarWay(w.way_id, idx);
            return (
              <div
                key={w.way_id}
                style={{ position: "relative" }}
                onMouseEnter={() => setHoveredSwitcherId(w.way_id)}
                onMouseLeave={() => setHoveredSwitcherId(null)}
              >
                <button
                  type="button"
                  disabled={busy}
                  className={`dao-way-switcher-card ${isSel ? "dao-way-switcher-card-active" : ""}`}
                  data-testid={`btn-way-switcher-${w.way_id}`}
                  onClick={() => {
                    setArmedUnallocNode(null);
                    onSelectWay(w.way_id);
                  }}
                >
                  <span className="dao-way-accent-stripe" aria-hidden="true" />
                  <img src={resolveWayEmblem(w.category)} alt="" width={28} height={28} style={{ objectFit: "contain", flexShrink: 0 }} />
                  <div style={{ flex: 1, minWidth: 0, textAlign: "left" }}>
                    <div className="dao-row" style={{ justifyContent: "space-between", flexWrap: "nowrap" }}>
                      <strong style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {w.name}{isAvatar ? " (5th)" : ""}
                      </strong>
                      <img src="/assets/icons/ui/seal_way_mastered.png" alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
                    </div>
                    <div className="ttd-kit-bar-trough" style={{ height: 5, width: "100%", marginTop: 3 }}>
                      <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)", borderRadius: 2 }} />
                    </div>
                    <div className="dao-muted" style={{ fontVariantNumeric: "tabular-nums" }}>
                      {w.open_nodes.length}/{totalN} ({pct}%)
                      {(w.free_available ?? 0) > 0 && (
                        <span className="dao-subsidy-pill" data-testid={`way-subsidy-badge-${w.way_id}`}>
                          {" · "}{trUiText(
                            locale,
                            `Insight ${w.free_remaining ?? 0}/${w.free_available ?? 0} free`,
                            `Ngộ ${w.free_remaining ?? 0}/${w.free_available ?? 0} miễn phí`,
                            `悟道免费 ${w.free_remaining ?? 0}/${w.free_available ?? 0}`,
                            l10n,
                          )}
                        </span>
                      )}
                    </div>
                  </div>
                </button>
                {hoveredSwitcherId === w.way_id && extra && (
                  <div className="dao-way-switcher-tip" role="tooltip">
                    <strong>{w.name}</strong>
                    {extra.daoQuote && <div style={{ fontStyle: "italic", fontSize: "var(--ttd-text-xs)" }}>{extra.daoQuote}</div>}
                    {extra.facets.length > 0 && (
                      <div className="dao-muted">{extra.facets.map((f) => f.name).join(" · ")}</div>
                    )}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      )}

      {/* Rich WayHeader Plaque + Advisor Strip + Node Route Plan & Inline Refund */}
      {activeWay !== null && (
        <div className="dao-card" data-testid="dao-active-way-card" style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          <WayHeaderPlaque
            activeWay={activeWay}
            catalogMeta={activeCatMeta}
            extra={activeExtra}
            unlocked={activeIsUnlocked}
            isAvatar={isAvatarWay(activeWay.way_id, state.unlocked_ways.findIndex((w) => w.way_id === activeWay.way_id))}
            plannedCount={activePlan.length}
            locale={locale}
            l10n={l10n}
          />
          <WayAdvisorStrip
            hasPendingGlimpse={hasPendingGlimpse}
            unlocked={activeIsUnlocked}
            unspentPoints={state.budget.unspent}
            openCount={activeWay.open_nodes.length}
            plannedCount={activePlan.length}
            locale={locale}
            l10n={l10n}
          />

          {planCount > 0 && planWayName !== null && (
            <div className="dao-sidetree-delta-ribbon dao-way-plan-ribbon" data-testid="way-plan-delta-preview">
              <div className="dao-row" style={{ justifyContent: "space-between" }}>
                <span>
                  <InlineSymbol id="badge_star_dao" size={13} gapRight={4} />
                  {planWayName}: {plan !== null ? `${describeTabPlan(plan, locale)} · ${formatPlanPoints(plan.pointCost, locale)}` : planCount}
                </span>
                <div className="dao-row">
                  {wayPlan !== null && wayPlan.wayId !== activeWay.way_id && (
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-way-show-plan" onClick={() => onSelectWay(wayPlan.wayId)}>
                      {trUiText(locale, "Show", "Xem", "查看", l10n)}
                    </button>
                  )}
                  <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || readOnly || blockReason.length > 0} title={blockReason || undefined} data-testid="btn-way-apply-plan" onClick={onRequestApplyPlan}>
                    {trUiText(locale, "Apply", "Áp dụng", "应用", l10n)}
                  </button>
                  <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || readOnly} data-testid="btn-way-reset-plan" onClick={onResetPlan}>
                    {trUiText(locale, "Reset", "Đặt lại", "重置", l10n)}
                  </button>
                </div>
              </div>
              {plan !== null && plan.deltaLines.length > 0 && <div>{plan.deltaLines.slice(0, 4).join(" · ")}</div>}
            </div>
          )}

          {activeWayFreeAvail > 0 && (
            <div className="dao-subsidy-banner" data-testid="way-active-subsidy-banner">
              <InlineSymbol id="badge_star_dao" size={13} gapRight={4} />
              <span>
                {trUiText(
                  locale,
                  `Way Insight subsidy: ${activeWayFreeRem} free pt remaining (${activeWayFreeSpent}/${activeWayFreeAvail} used)`,
                  `Trợ cấp Lĩnh Ngộ Đại Đạo: còn ${activeWayFreeRem} điểm miễn phí (${activeWayFreeSpent}/${activeWayFreeAvail} đã dùng)`,
                  `大道悟道补贴：剩余 ${activeWayFreeRem} 免费点（已用 ${activeWayFreeSpent}/${activeWayFreeAvail}）`,
                  l10n,
                )}
              </span>
            </div>
          )}

          {selectedWayNode !== null && (
            <div style={{ paddingTop: 6, borderTop: "1px solid var(--ttd-gilt)" }}>
              <strong style={{ color: "var(--ttd-amber-wood)" }}>
                {resolveDaoNodeTitle(selectedWayNode.label, selectedWayNode.kind, locale)}
              </strong>
              <div className="dao-muted">
                #{selectedWayNode.id} · {formatDaoKindLabel(selectedWayNode.kind, locale)} ·{" "}
                {selectedWayNode.open ? trUiText(locale, "Open", "Đã mở", "已解锁", l10n) : trUiText(locale, "Unallocated", "Chưa phân bổ", "未分配", l10n)}
              </div>
              {selectedModLines.length > 0 && (
                <div style={{ marginTop: 3, fontSize: "var(--ttd-text-xs)" }} data-testid="way-node-mods">
                  {selectedModLines.join(" · ")}
                </div>
              )}
              <div className="dao-row" style={{ marginTop: 6 }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy || readOnly || selectedWayNode.open || !unlockedSet.has(activeWay.way_id) || !canAffordNode}
                  title={!unlockedSet.has(activeWay.way_id) ? trUiText(locale, "Unlock this Way via Glimpse before allocating nodes.", "Hãy mở khóa Đại Đạo này qua Cảm Ngộ trước khi phân bổ nút.", "请先通过感悟开启此大道再分配节点。", l10n) : !canAffordNode ? trUiText(locale, `Costs ${nodeCost} points; you have ${state.budget.unspent + activeWayFreeRem}.`, `Tốn ${nodeCost} điểm; bạn có ${state.budget.unspent + activeWayFreeRem}.`, `需 ${nodeCost} 点，你有 ${state.budget.unspent + activeWayFreeRem} 点。`, l10n) : undefined}
                  data-testid="btn-way-apply-node"
                  onClick={() => onApplyNode(activeWay.way_id, selectedWayNode.id)}
                >
                  {activeWayFreeRem >= nodeCost
                    ? trUiText(locale, "Allocate Node (Free)", "Phân Bổ Nút (Miễn phí)", "分配节点（免费）", l10n)
                    : trUiText(locale, "Allocate Node", "Phân Bổ Nút", "分配节点", l10n)}
                </button>
                {!selectedWayNode.open && unlockedSet.has(activeWay.way_id) && (
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${activePlan.includes(selectedWayNode.id) ? "ttd-btn-active" : ""}`}
                    disabled={busy || readOnly}
                    data-testid="btn-way-plan-toggle"
                    onClick={() => onTogglePlanNode?.(selectedWayNode.id)}
                  >
                    {activePlan.includes(selectedWayNode.id)
                      ? trUiText(locale, "Remove from Plan", "Bỏ khỏi lộ trình", "移出规划", l10n)
                      : trUiText(locale, "Plan Node", "Thêm vào lộ trình", "加入规划", l10n)}
                  </button>
                )}
                {armedUnallocNode !== selectedWayNode.id ? (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy || readOnly || !selectedWayNode.open || selectedWayNode.id === activeWay.start_id}
                    data-testid="btn-way-unallocate-node"
                    onClick={() => setArmedUnallocNode(selectedWayNode.id)}
                  >
                    {trUiText(locale, "Respec", "Tẩy điểm", "洗点", l10n)}
                  </button>
                ) : (
                  <div className="dao-row" data-testid="way-unalloc-confirm">
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy || readOnly}
                      data-testid="btn-way-unalloc-stones"
                      onClick={() => {
                        setArmedUnallocNode(null);
                        onUnallocateNode(activeWay.way_id, selectedWayNode.id, false);
                      }}
                    >
                      {withRespecCostAndToken(trUiText(locale, "Confirm", "Xác nhận", "确认", l10n), unallocCostLt, locale, freeRespecTokens)}
                    </button>
                    {effectiveRespecPills > 0 && unallocCostLt !== 0 && (
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || readOnly}
                        data-testid="btn-way-unalloc-pill"
                        onClick={() => { setArmedUnallocNode(null); onUnallocateNode(activeWay.way_id, selectedWayNode.id, true); }}
                      >
                        {trUiText(locale, `Tẩy Mạch Đan (${effectiveRespecPills})`, `Tẩy Mạch Đan (${effectiveRespecPills})`, `洗脉丹 (${effectiveRespecPills})`, l10n)}
                      </button>
                    )}
                    <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setArmedUnallocNode(null)}>
                      {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
                    </button>
                  </div>
                )}
              </div>
              <label className="dao-pill-toggle" style={{ marginTop: 4 }}>
                <input type="checkbox" checked={payWithPill} onChange={(ev) => onTogglePill(ev.target.checked)} />
                {trUiText(locale, "Default respec with Tẩy Mạch Đan", "Mặc định tẩy bằng Tẩy Mạch Đan", "默认使用洗脉丹洗点", l10n)}
              </label>
            </div>
          )}
        </div>
      )}

      {/* Glimpse Offers */}
      <div className="dao-card" style={{ position: "relative", overflow: "hidden" }}>
        <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -18, bottom: -18, width: 88, height: 88, objectFit: "contain", opacity: 0.08, pointerEvents: "none" }} />
        <div className="dao-row" style={{ justifyContent: "space-between", position: "relative" }}>
          <h3 className="dao-card-title" style={{ margin: 0 }}>{trUiText(locale, "Glimpse Offers", "Cơ Duyên Đại Đạo", "大道感悟", l10n)}</h3>
          {state.glimpse_offers.length > 0 && (
            <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-open-way-glimpse-modal" onClick={() => onOpenGlimpseModal()}>
              {trUiText(locale, "Preview Modal", "Xem Trước", "预览弹窗", l10n)}
            </button>
          )}
        </div>
        {onSetFocusCategory !== undefined && (
          <label className="dao-row" style={{ justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)", marginTop: 4 }}>
            <span className="dao-muted">{trUiText(locale, "Focus Category", "Tập Trung Hạng Mục", "聚焦类别", l10n)}</span>
            <select
              className="ttd-input"
              value={state.dao_focus_category ?? ""}
              disabled={busy || readOnly}
              data-testid="select-dao-focus-category"
              onChange={(ev) => onSetFocusCategory(ev.currentTarget.value)}
            >
              <option value="">{trUiText(locale, "Balanced (All)", "Cân bằng (Tất cả)", "均衡（全部）", l10n)}</option>
              {BASE_WAY_CATEGORIES.filter((c) => c !== "all").map((c) => <option key={c} value={c}>{c}</option>)}
            </select>
          </label>
        )}
        {state.glimpse_offers.length === 0 ? (
          <div className="dao-muted">{trUiText(locale, "No glimpse offers currently available.", "Hiện chưa có cơ duyên Đại Đạo nào.", "当前暂无大道感悟机会。", l10n)}</div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 6, marginTop: 4 }}>
            {state.glimpse_offers.map((offer) => (
              <div key={`${offer.slot_index}-${offer.way_id}`} style={{ padding: "6px 8px", borderRadius: 3, border: "1px solid var(--ttd-gilt)", backgroundColor: "var(--ttd-recess)" }}>
                <div className="dao-row" style={{ justifyContent: "space-between" }}>
                  <strong style={{ color: "var(--ttd-parchment)" }}>{offer.name}</strong>
                  <span className="dao-muted">{offer.category}</span>
                </div>
                <div className="dao-muted" style={{ margin: "2px 0 4px 0" }}>{offer.summary}</div>
                <div className="dao-row">
                  <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-way-preview-offer-${offer.slot_index}`} onClick={() => onOpenGlimpseModal(offer.slot_index)}>
                    {trUiText(locale, "Preview", "Xem trước", "预览", l10n)}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy || readOnly || hasPendingGlimpse}
                    title={hasPendingGlimpse ? trUiText(locale, "Resolve the pending glimpse above first.", "Hãy giải quyết cơ duyên đang chờ ở trên trước.", "请先处理上方的待决感悟。", l10n) : undefined}
                    data-testid={`btn-way-glimpse-${offer.slot_index}`}
                    onClick={() => onGlimpse(offer.slot_index)}
                  >
                    {trUiText(locale, "Glimpse", "Cảm Ngộ", "感悟", l10n)}
                  </button>
                  <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-way-inspect-offer-${offer.way_id}`} onClick={() => onSelectWay(offer.way_id)}>
                    {trUiText(locale, "Inspect Graph", "Xem Tinh Đồ", "查看星图", l10n)}
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* All 301 Ways Browser */}
      <div className="dao-card" style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        <div className="dao-row" style={{ justifyContent: "space-between" }}>
          <strong style={{ color: "var(--ttd-brass)" }}>{trUiText(locale, "All Ways", "Tất Cả Đại Đạo", "全部大道", l10n)} ({filteredWays.length}/{waysCatalog.length})</strong>
          <select className="dao-select" aria-label={trUiText(locale, "Way category", "Nhóm Đại Đạo", "大道分类", l10n)} value={category} onChange={(ev) => setCategory(ev.target.value)}>
            {wayCategories.map((c) => <option key={c} value={c}>{c}</option>)}
          </select>
        </div>
        <UncontrolledTextInput
          type="search"
          className="ttd-input"
          placeholder={trUiText(locale, "Search 301 Ways...", "Tìm 301 Đại Đạo...", "搜索三百零一大道...", l10n)}
          ariaLabel={trUiText(locale, "Search Dao Ways", "Tìm Đại Đạo", "搜索大道", l10n)}
          onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)}
        />
        <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 260, overflowY: "auto" }}>
          {(showAllWays ? filteredWays : filteredWays.slice(0, 80)).map((way) => {
            const isActive = activeWay?.way_id === way.id;
            const isUnlocked = unlockedSet.has(way.id);
            return (
              <button
                key={way.id}
                type="button"
                disabled={busy}
                className={`dao-list-item ${isActive ? "dao-list-item-active" : ""}`}
                data-testid={`btn-select-way-${way.id}`}
                onClick={() => onSelectWay(way.id)}
              >
                <div className="dao-row" style={{ justifyContent: "space-between" }}>
                  <span>{way.name}</span>
                  <span className="dao-muted">{isUnlocked ? "✦ " : ""}{way.nodeCount}n</span>
                </div>
                <span className="dao-muted">{way.title} · {way.category}</span>
              </button>
            );
          })}
          {!showAllWays && filteredWays.length > 80 && (
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setShowAllWays(true)}>
              {trUiText(locale, `Show all ${filteredWays.length} Ways`, `Hiện tất cả ${filteredWays.length} Đại Đạo`, `显示全部 ${filteredWays.length} 条大道`, l10n)}
            </button>
          )}
        </div>
      </div>
    </aside>
  );
}
