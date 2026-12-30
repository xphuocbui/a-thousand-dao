/**
 * Dedicated v1-faithful PoE-style dark-lacquer floating hover card for Dao Do nodes,
 * Cluster Mastery clusters, and 301-Way constellation nodes.
 *
 * - `pointer-events: none` while hovering (`!pinned`), `pointer-events: auto` when pinned.
 * - Positions beside pointer/node anchor inside `.dao-canvas-stage`, avoiding Minimap & Zoom controls.
 * - Zero `three` imports, zero raw color literals, zero unsafe casts.
 */

import { useCallback, useEffect, useLayoutEffect, useRef, useState, type RefObject } from "react";
import type { DaoDoClusterMasteryView, DaoDoNodeDetailView, DaoWayGraphNodeDto } from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import type { DaoIconsCatalog, WayIconContext } from "../../../render/dao_do/medallion_tables.js";
import { nodeKindCode } from "../../../render/dao_do/types.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import { formatDaoAreaSlug } from "./dao_filters.js";
import {
  computeFloatingCardPosition, formatDaoKindLabel, formatPointsCount,
  formatPurityGrantLine, formatPurityPreviewLine, formatScaledModLine,
  formatStatTextLine, resolveDaoNodeTitle, resolveMedallionSpriteStyle,
  resolveWayMedallionSpriteStyle, type FloatingCardPoint, type FloatingCardRect,
  type MedallionSpriteCssStyle,
} from "./dao_card_format.js";
import { withRespecCostAndToken } from "./dao_respec_costs.js";

export type DaoHoverCardMode = "node" | "mastery" | "way";

export interface DaoNodeHoverCardProps {
  readonly mode: DaoHoverCardMode;
  readonly pinned: boolean;
  readonly anchor: FloatingCardPoint;
  readonly stageRef: RefObject<HTMLDivElement | null>;
  readonly iconsCatalog: DaoIconsCatalog | null;
  readonly locale: SupportedUiLocale;
  readonly readOnly: boolean;
  readonly busy: boolean;
  readonly testId?: string;
  readonly nodeDetail?: DaoDoNodeDetailView | null;
  readonly startNodeId?: number | null;
  readonly plannedRouteCount?: number;
  readonly isNodeInPlan?: boolean;
  readonly masteryDetail?: DaoDoClusterMasteryView | null;
  readonly masteryMode?: boolean;
  readonly wayNode?: DaoWayGraphNodeDto | null;
  readonly wayMeta?: WayIconContext | null;
  readonly wayName?: string;
  /** Plan state of the shown Way node. */
  readonly wayPlanText?: string;
  /** Why the pending plan cannot be applied; disables Allocate. */
  readonly planBlockReason?: string;
  readonly onFocusNode?: (nodeId: number) => void;
  readonly onAllocatePlan?: () => void;
  readonly onRespecNode?: (nodeId: number, payWithPill?: boolean) => void;
  readonly respecPills?: number;
  readonly freeRespecTokens?: number;
  readonly onClose?: () => void;
}

function titleClassForKind(nodeKind: string): string {
  const k = nodeKind.trim().toLowerCase();
  if (k === "start") return "dao-hover-title dao-hover-title-start";
  if (k === "keystone" || k === "capstone") return "dao-hover-title dao-hover-title-keystone";
  if (k === "notable") return "dao-hover-title dao-hover-title-notable";
  return k === "road" ? "dao-hover-title dao-hover-title-road" : "dao-hover-title dao-hover-title-small";
}

function medallionSizeForKind(nodeKind: string): number {
  const k = nodeKind.trim().toLowerCase();
  return k === "start" || k === "keystone" || k === "capstone" ? 84 : 64;
}

function readAvoidRects(stageEl: HTMLDivElement, avoidPinnedCard: boolean): FloatingCardRect[] {
  const stageBox = stageEl.getBoundingClientRect();
  const out: FloatingCardRect[] = [];
  const selectors = ['[data-testid="dao-minimap"]', '[data-testid="dao-zoom-controls"]'];
  if (avoidPinnedCard) selectors.push('[data-testid="dao-node-hover-card"][data-pinned="true"]');
  for (const sel of selectors) {
    const el = stageEl.querySelector(sel);
    if (el === null) continue;
    const r = el.getBoundingClientRect();
    if (r.width > 0 && r.height > 0) {
      out.push({ x: r.left - stageBox.left, y: r.top - stageBox.top, width: r.width, height: r.height });
    }
  }
  return out;
}

function MedallionPreview({ sprite }: { readonly sprite: MedallionSpriteCssStyle | null }) {
  if (sprite === null) return null;
  return (
    <div className="dao-hover-medallion-wrap">
      <div
        className="dao-hover-medallion"
        data-testid="dao-hover-medallion"
        aria-hidden="true"
        style={{
          backgroundImage: sprite.backgroundImage, backgroundSize: sprite.backgroundSize,
          backgroundPosition: sprite.backgroundPosition, backgroundRepeat: sprite.backgroundRepeat,
          width: sprite.width, height: sprite.height,
        }}
      />
    </div>
  );
}

function CardHeader({
  title, titleClass, pinned, locale, leadingIcon, onClose,
}: {
  readonly title: string; readonly titleClass: string; readonly pinned: boolean;
  readonly locale: SupportedUiLocale; readonly leadingIcon?: "badge_star_dao"; readonly onClose?: () => void;
}) {
  return (
    <div className="dao-hover-head">
      <div className={titleClass} data-testid="dao-hover-title">
        {leadingIcon && <InlineSymbol id={leadingIcon} size={16} gapRight={6} />}
        <span>{title}</span>
      </div>
      {pinned && onClose !== undefined && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact dao-hover-close-btn"
          data-testid="btn-hover-card-close"
          aria-label={trUiText(locale, "Close card", "Đóng thẻ", "关闭卡片")}
          onClick={onClose}
        >
          ×
        </button>
      )}
    </div>
  );
}

function NodeCardBody({
  detail, pinned, iconsCatalog, locale, readOnly, busy, startNodeId,
  plannedRouteCount, isNodeInPlan, planBlockReason, respecPills = 0, freeRespecTokens = 0,
  onFocusNode, onAllocatePlan, onRespecNode, onClose,
}: {
  readonly detail: DaoDoNodeDetailView; readonly pinned: boolean; readonly iconsCatalog: DaoIconsCatalog | null;
  readonly locale: SupportedUiLocale; readonly readOnly: boolean; readonly busy: boolean;
  readonly startNodeId: number | null; readonly plannedRouteCount: number; readonly isNodeInPlan: boolean;
  readonly planBlockReason: string;
  readonly respecPills?: number; readonly freeRespecTokens?: number;
  readonly onFocusNode?: (nodeId: number) => void; readonly onAllocatePlan?: () => void;
  readonly onRespecNode?: (nodeId: number, payWithPill?: boolean) => void; readonly onClose?: () => void;
}) {
  const [respecArmed, setRespecArmed] = useState(false);
  useEffect(() => { setRespecArmed(false); }, [detail.node_id, pinned]);
  const title = resolveDaoNodeTitle(detail.name, detail.node_kind, locale);
  const sprite = resolveMedallionSpriteStyle(iconsCatalog, detail.node_id, medallionSizeForKind(detail.node_kind));
  const effectivePlanned = detail.planned || (!detail.open && isNodeInPlan);
  const effectiveCost = detail.route_cost > 0 ? detail.route_cost : plannedRouteCount;
  // The button commits the whole plan, so it counts what the toolbar counts.
  const commitCount = effectivePlanned ? plannedRouteCount : effectiveCost;
  const isEmptyNode = detail.mods.length === 0 && detail.grants.length === 0 && detail.cap_id === null && !detail.effect;
  const showRouteGain = !detail.open && !detail.planned && detail.ok && detail.route_cost > 1
    && (detail.route_net_mods.length > 0 || detail.route_purity_previews.length > 0);
  const canRespec = detail.open && detail.node_id !== startNodeId;
  const showAllocateBtn = pinned && !readOnly && !detail.open && effectiveCost > 0 && (detail.ok || effectivePlanned);

  return (
    <>
      <MedallionPreview sprite={sprite} />
      <CardHeader title={title} titleClass={titleClassForKind(detail.node_kind)} pinned={pinned} locale={locale} {...(onClose ? { onClose } : {})} />
      <div className="dao-hover-sub" data-testid="dao-hover-sub">
        {formatDaoKindLabel(detail.node_kind, locale)} · {formatDaoAreaSlug(detail.area, locale)}
      </div>
      <hr className="dao-hover-sep" />

      <div className="dao-hover-stats" data-testid="dao-hover-stats">
        {detail.mods.map((mod, idx) => (
          <div key={`m-${idx}`} className="dao-hover-stat">{formatScaledModLine(mod, locale)}</div>
        ))}
        {detail.grants.map((g, idx) => (
          <div key={`g-${idx}`} className="dao-hover-affinity">{formatPurityGrantLine(g.element, g.amount, locale)}</div>
        ))}
        {detail.breakthrough_raw_pp !== null && detail.breakthrough_curved_pp !== null && (
          <div className="dao-hover-hint">
            {trUiText(
              locale,
              `Breakthrough soft-knee: +${detail.breakthrough_raw_pp.toFixed(1)}% raw → +${detail.breakthrough_curved_pp.toFixed(1)}% effective`,
              `Đường cong đột phá: +${detail.breakthrough_raw_pp.toFixed(1)}% gốc → +${detail.breakthrough_curved_pp.toFixed(1)}% thực tế`,
              `突破软上限：原始 +${detail.breakthrough_raw_pp.toFixed(1)}% → 实际 +${detail.breakthrough_curved_pp.toFixed(1)}%`,
            )}
          </div>
        )}
        {isEmptyNode && <div className="dao-hover-note">{trUiText(locale, "No stats", "Không có chỉ số", "无属性加成")}</div>}
      </div>

      {Math.abs(detail.scale - 1.0) > 0.005 && (
        <div className="dao-hover-affinity">
          {trUiText(
            locale,
            `×${detail.scale.toFixed(2)} from your root's purity in this land`,
            `×${detail.scale.toFixed(2)} từ độ thuần linh căn tại đạo vực này`,
            `受此域灵根纯度影响：×${detail.scale.toFixed(2)}`,
          )}
        </div>
      )}

      {detail.cap_id !== null && detail.cap_name !== null && (
        <div className="dao-hover-block">
          <div className="dao-hover-affinity">
            {trUiText(locale, `Capability: ${detail.cap_name}`, `Năng lực: ${detail.cap_name}`, `能力：${detail.cap_name}`)}
          </div>
          {detail.cap_desc && <div className="dao-hover-note">{detail.cap_desc}</div>}
          {detail.cap_suppressed && detail.cap_reason && (
            <div className="dao-hover-warn">
              {trUiText(locale, `Suppressed: ${detail.cap_reason}`, `Bị áp chế: ${detail.cap_reason}`, `被压制：${detail.cap_reason}`)}
            </div>
          )}
        </div>
      )}

      {detail.effect && (
        <div className="dao-hover-block">
          <div className="dao-hover-effect">
            {detail.node_kind === "keystone"
              ? trUiText(locale, `Keystone: ${detail.effect}`, `Then chốt: ${detail.effect}`, `核心：${detail.effect}`)
              : trUiText(locale, `Effect: ${detail.effect}`, `Hiệu ứng: ${detail.effect}`, `效果：${detail.effect}`)}
          </div>
          {detail.effect_rule && <div className="dao-hover-note">{detail.effect_rule}</div>}
        </div>
      )}

      {detail.closes && (
        <div className="dao-hover-warn">
          {trUiText(locale, `Price: ${detail.closes}`, `Cái giá: ${detail.closes}`, `代价：${detail.closes}`)}
        </div>
      )}

      {showRouteGain && (
        <>
          <hr className="dao-hover-sep" />
          <div className="dao-hover-block" data-testid="dao-hover-route-gain">
            <div className="dao-hover-hint">
              {trUiText(
                locale,
                `Route gain (${formatPointsCount(detail.route_cost, locale)}):`,
                `Tổng lợi ích tuyến (${formatPointsCount(detail.route_cost, locale)}):`,
                `路线总收益（${formatPointsCount(detail.route_cost, locale)}）：`,
              )}
            </div>
            {detail.route_net_mods.slice(0, 5).map((rm, idx) => (
              <div key={`rm-${idx}`} className="dao-hover-stat dao-hover-indent">{formatScaledModLine(rm, locale)}</div>
            ))}
            {detail.route_purity_previews.map((pp, idx) => (
              <div key={`rp-${idx}`} className="dao-hover-affinity dao-hover-indent">
                {formatPurityPreviewLine(pp.element, pp.now, pp.after, locale)}
              </div>
            ))}
          </div>
        </>
      )}

      <hr className="dao-hover-sep" />
      <div className="dao-hover-status" data-testid="dao-hover-status">
        {detail.open ? (
          <>
            <div className="dao-hover-stat">{trUiText(locale, "Allocated", "Đã mở", "已点亮")}</div>
            {detail.can_unallocate_leaf ? (
              <div className="dao-hover-hint">
                {detail.unallocate_cost_lt === 0
                  ? trUiText(locale, "Leaf mark — free respec (0 LT, 0 pills).", "Nút lá — tẩy miễn phí (0 LT, 0 đan).", "末端节点 — 免费洗点（0 灵石、0 丹药）。")
                  : freeRespecTokens > 0
                    ? trUiText(locale, `Leaf mark — free respec token (${freeRespecTokens}) waives ${detail.unallocate_cost_lt} LT.`, `Nút lá — lệnh miễn phí (${freeRespecTokens}) miễn ${detail.unallocate_cost_lt} LT.`, `末端节点 — 免费令牌（${freeRespecTokens}）抵免 ${detail.unallocate_cost_lt} 灵石。`)
                    : detail.respec_pills > 0
                      ? trUiText(locale, `Leaf mark — unallocate for ${detail.unallocate_cost_lt} LT or 1× Tẩy Mạch Đan.`, `Nút lá — tẩy điểm tốn ${detail.unallocate_cost_lt} LT hoặc 1× Tẩy Mạch Đan.`, `末端节点 — 洗点需 ${detail.unallocate_cost_lt} 灵石或 1× 洗脉丹。`)
                      : trUiText(locale, `Leaf mark — unallocate for ${detail.unallocate_cost_lt} LT.`, `Nút lá — tẩy điểm tốn ${detail.unallocate_cost_lt} LT.`, `末端节点 — 洗点需 ${detail.unallocate_cost_lt} 灵石。`)}
              </div>
            ) : detail.subtree_respec_count > 0 ? (
              <div className="dao-hover-hint">
                {detail.subtree_respec_cost_lt === 0
                  ? trUiText(
                      locale,
                      `Branch respec: ${detail.subtree_respec_count} marks — free respec (0 LT, 0 pills).${detail.subtree_orphaned_masteries > 0 ? ` (${detail.subtree_orphaned_masteries} orphaned mastery)` : ""}`,
                      `Tẩy nhánh: ${detail.subtree_respec_count} nút — miễn phí (0 LT, 0 đan).${detail.subtree_orphaned_masteries > 0 ? ` (${detail.subtree_orphaned_masteries} tinh thông bị gỡ)` : ""}`,
                      `分支洗点：${detail.subtree_respec_count} 节点 — 免费（0 灵石、0 丹药）。${detail.subtree_orphaned_masteries > 0 ? `（并移除 ${detail.subtree_orphaned_masteries} 个精通）` : ""}`,
                    )
                  : trUiText(
                      locale,
                      `Branch respec: ${detail.subtree_respec_count} marks for ${detail.subtree_respec_cost_lt} LT${detail.subtree_respec_pills > 0 ? ` or ${detail.subtree_respec_pills}× Tẩy Mạch Đan` : ""}${freeRespecTokens > 0 ? ` (free token waives LT)` : ""}.${detail.subtree_orphaned_masteries > 0 ? ` (${detail.subtree_orphaned_masteries} orphaned mastery)` : ""}`,
                      `Tẩy nhánh: ${detail.subtree_respec_count} nút tốn ${detail.subtree_respec_cost_lt} LT${detail.subtree_respec_pills > 0 ? ` hoặc ${detail.subtree_respec_pills}× Tẩy Mạch Đan` : ""}${freeRespecTokens > 0 ? ` (lệnh miễn phí)` : ""}.${detail.subtree_orphaned_masteries > 0 ? ` (${detail.subtree_orphaned_masteries} tinh thông bị gỡ)` : ""}`,
                      `分支洗点：${detail.subtree_respec_count} 节点需 ${detail.subtree_respec_cost_lt} 灵石${detail.subtree_respec_pills > 0 ? `或 ${detail.subtree_respec_pills}× 洗脉丹` : ""}${freeRespecTokens > 0 ? `（免费令牌可抵免）` : ""}。${detail.subtree_orphaned_masteries > 0 ? `（并移除 ${detail.subtree_orphaned_masteries} 个精通）` : ""}`,
                    )}
              </div>
            ) : null}
          </>
        ) : effectivePlanned ? (
          <div className="dao-hover-hint">{trUiText(locale, "In the plan", "Đang trong kế hoạch", "已加入规划")}</div>
        ) : !detail.ok ? (
          <div className="dao-hover-warn">
            ✗ {detail.reason ?? trUiText(locale, "Unreachable from open marks", "Chưa thể nối từ các nút đã mở", "无法从已解锁路径连通")}
          </div>
        ) : (
          <>
            <div className="dao-hover-hint">
              {trUiText(
                locale,
                `Click to plan (${formatPointsCount(detail.route_cost, locale)})`,
                `Nhấp để dự kiến (${formatPointsCount(detail.route_cost, locale)})`,
                `点击规划（${formatPointsCount(detail.route_cost, locale)}）`,
              )}
            </div>
            {detail.route_cost <= 1 && detail.route_purity_previews.map((pp, idx) => (
              <div key={`pp1-${idx}`} className="dao-hover-affinity dao-hover-indent">
                {formatPurityPreviewLine(pp.element, pp.now, pp.after, locale)}
              </div>
            ))}
          </>
        )}

        {pinned && (
          <div className="dao-hover-actions">
            {onFocusNode && (
              <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-inspector-focus" onClick={() => onFocusNode(detail.node_id)}>
                {trUiText(locale, "Focus", "Tâm điểm", "居中")}
              </button>
            )}
            {showAllocateBtn && onAllocatePlan && (
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-inspector-allocate" disabled={busy || planBlockReason.length > 0} title={planBlockReason || undefined} onClick={onAllocatePlan}>
                {trUiText(locale, `Allocate (${commitCount}) · Enter`, `Phân bổ (${commitCount}) · Enter`, `分配 (${commitCount}) · Enter`)}
              </button>
            )}
            {!readOnly && canRespec && onRespecNode && (
              respecArmed ? (() => {
                const effCost = detail.can_unallocate_leaf ? detail.unallocate_cost_lt : detail.subtree_respec_cost_lt;
                return (
                  <>
                    <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-inspector-respec-stones" disabled={busy} onClick={() => { setRespecArmed(false); onRespecNode(detail.node_id, false); }}>
                      {withRespecCostAndToken(trUiText(locale, "Confirm", "Xác nhận", "确认"), effCost, locale, freeRespecTokens)}
                    </button>
                    {respecPills > 0 && effCost > 0 && (
                      <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-inspector-respec-pill" disabled={busy} onClick={() => { setRespecArmed(false); onRespecNode(detail.node_id, true); }}>
                        {trUiText(locale, `Use Pill (${respecPills})`, `Dùng Đan (${respecPills})`, `使用丹药（${respecPills}）`)}
                      </button>
                    )}
                    <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-inspector-respec-cancel" onClick={() => setRespecArmed(false)}>
                      {trUiText(locale, "Cancel", "Hủy", "取消")}
                    </button>
                  </>
                );
              })() : (
                <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-inspector-respec" disabled={busy} onClick={() => setRespecArmed(true)}>
                  {trUiText(locale, "Respec", "Tẩy điểm", "洗点")}
                </button>
              )
            )}
          </div>
        )}
      </div>

      {detail.cluster_mastery !== null && (
        <>
          <hr className="dao-hover-sep" />
          <div className="dao-hover-block" data-testid="dao-hover-mastery-footer">
            {detail.cluster_mastery.chosen_mastery_id !== null ? (
              <>
                <div className="dao-hover-stat dao-hover-icon-row">
                  <InlineSymbol id="badge_star_dao" size={15} gapRight={5} />
                  <span>{detail.cluster_mastery.chosen_mastery_name ?? humanizeSlug(detail.cluster_mastery.chosen_mastery_id)}</span>
                </div>
                {detail.cluster_mastery.chosen_mastery_desc && (
                  <div className="dao-hover-note">{formatStatTextLine(detail.cluster_mastery.chosen_mastery_desc, locale)}</div>
                )}
              </>
            ) : detail.cluster_mastery.unlocked && detail.cluster_mastery.remaining_points > 0 ? (
              <div className="dao-hover-hint dao-hover-icon-row">
                <InlineSymbol id="badge_star_dao" size={15} gapRight={5} />
                <span>
                  {trUiText(locale, `Mastery available (${detail.cluster_mastery.remaining_points} remaining)`, `Có thể chọn Tinh Thông (còn ${detail.cluster_mastery.remaining_points})`, `可选精通（剩余 ${detail.cluster_mastery.remaining_points} 点）`)}
                </span>
              </div>
            ) : (
              <div className="dao-hover-note dao-hover-icon-row">
                <InlineSymbol id="badge_star_dao" size={14} gapRight={5} />
                <span>{detail.cluster_mastery.group_name}</span>
              </div>
            )}
          </div>
        </>
      )}
    </>
  );
}

function MasteryCardBody({
  mastery, pinned, masteryMode, locale, onClose,
}: {
  readonly mastery: DaoDoClusterMasteryView; readonly pinned: boolean; readonly masteryMode: boolean;
  readonly locale: SupportedUiLocale; readonly onClose?: () => void;
}) {
  const title = mastery.group_name.trim().length > 0 ? mastery.group_name : humanizeSlug(mastery.group_id);
  return (
    <>
      <CardHeader title={title} titleClass="dao-hover-title dao-hover-title-notable" pinned={pinned} locale={locale} leadingIcon="badge_star_dao" {...(onClose ? { onClose } : {})} />
      <div className="dao-hover-sub" data-testid="dao-hover-sub">{trUiText(locale, "Cluster Mastery", "Tinh Thông Cụm", "星簇精通")}</div>
      <hr className="dao-hover-sep" />
      {mastery.chosen_mastery_id !== null ? (
        <>
          <div className="dao-hover-stat dao-hover-icon-row" data-testid="dao-hover-stats">
            <InlineSymbol id="seal_way_mastered" size={15} gapRight={5} />
            <span>{mastery.chosen_mastery_name ?? humanizeSlug(mastery.chosen_mastery_id)}</span>
          </div>
          {mastery.chosen_mastery_desc && <div className="dao-hover-note">{formatStatTextLine(mastery.chosen_mastery_desc, locale)}</div>}
          <hr className="dao-hover-sep" />
          <div className="dao-hover-hint" data-testid="dao-hover-status">
            {trUiText(locale, "Active Cluster Mastery · click cluster to change.", "Tinh Thông đang kích hoạt · nhấp cụm để đổi.", "精通已激活 · 点击星簇可调整。")}
          </div>
        </>
      ) : mastery.unlocked ? (
        <div className={mastery.remaining_points > 0 ? "dao-hover-hint" : "dao-hover-warn"} data-testid="dao-hover-status">
          {mastery.remaining_points > 0
            ? masteryMode
              ? trUiText(locale, `Click any node in this cluster to choose a Mastery (${mastery.remaining_points} remaining)`, `Nhấp bất kỳ nút nào trong cụm này để chọn Tinh Thông (còn ${mastery.remaining_points})`, `点击此簇任意节点以选择精通（剩余 ${mastery.remaining_points} 点）`)
              : trUiText(locale, `Click cluster ring to choose a Mastery (${mastery.remaining_points} remaining)`, `Nhấp vòng cụm để chọn Tinh Thông (còn ${mastery.remaining_points})`, `点击簇环以选择精通（剩余 ${mastery.remaining_points} 点）`)
            : trUiText(locale, "No Mastery Points remaining.", "Không còn điểm Tinh Thông.", "暂无剩余精通点。")}
        </div>
      ) : (
        <>
          <div className="dao-hover-stats" data-testid="dao-hover-stats">
            {mastery.options.map((opt) => <div key={opt.id} className="dao-hover-note dao-hover-indent">◇ {opt.name}</div>)}
          </div>
          {mastery.options.length > 0 && <hr className="dao-hover-sep" />}
          <div className="dao-hover-hint" data-testid="dao-hover-status">
            {trUiText(locale, `Allocate a notable in ${title} to unlock Mastery.`, `Mở một nút lớn trong ${title} để mở khóa Tinh Thông.`, `点亮 ${title} 中的要穴以解锁精通。`)}
          </div>
        </>
      )}
    </>
  );
}

function WayCardBody({
  wayNode, wayMeta, wayName, planText, pinned, iconsCatalog, locale, onClose,
}: {
  readonly wayNode: DaoWayGraphNodeDto; readonly wayMeta: WayIconContext | null; readonly wayName: string;
  readonly planText: string;
  readonly pinned: boolean; readonly iconsCatalog: DaoIconsCatalog | null;
  readonly locale: SupportedUiLocale; readonly onClose?: () => void;
}) {
  const title = resolveDaoNodeTitle(wayNode.label, wayNode.kind, locale);
  const kindLbl = formatDaoKindLabel(wayNode.kind, locale);
  const facet = (wayNode.facet ?? "").trim();
  const sub = facet.length > 0 ? `${kindLbl} · ${facet}` : wayName.length > 0 ? `${kindLbl} · ${wayName}` : kindLbl;
  const sprite = resolveWayMedallionSpriteStyle(
    iconsCatalog, wayMeta, wayNode.id, nodeKindCode(wayNode.kind), title,
    wayNode.mods?.[0]?.stat ?? null, medallionSizeForKind(wayNode.kind),
  );
  const mods = wayNode.mods ?? [];
  const isEmpty = mods.length === 0 && wayNode.mod_summaries.length === 0 && !wayNode.effect && !wayNode.art_id;

  return (
    <>
      <MedallionPreview sprite={sprite} />
      <CardHeader title={title} titleClass={titleClassForKind(wayNode.kind)} pinned={pinned} locale={locale} {...(onClose ? { onClose } : {})} />
      <div className="dao-hover-sub" data-testid="dao-hover-sub">{sub}</div>
      <hr className="dao-hover-sep" />
      <div className="dao-hover-stats" data-testid="dao-hover-stats">
        {mods.length > 0
          ? mods.map((m, idx) => <div key={`wm-${idx}`} className="dao-hover-stat">{formatScaledModLine(m, locale)}</div>)
          : wayNode.mod_summaries.map((line, idx) => <div key={`ws-${idx}`} className="dao-hover-stat">{formatStatTextLine(line, locale)}</div>)}
        {isEmpty && (
          <div className="dao-hover-note">
            {wayNode.kind === "start" ? trUiText(locale, "Start node — free", "Nút khởi đầu — miễn phí", "起始节点 — 免费") : trUiText(locale, "No stats", "Không có chỉ số", "无属性加成")}
          </div>
        )}
      </div>
      {wayNode.effect && (
        <div className="dao-hover-block">
          <div className="dao-hover-effect">{kindLbl}: {wayNode.effect}</div>
          {wayNode.effect_rule && <div className="dao-hover-note">{wayNode.effect_rule}</div>}
        </div>
      )}
      {wayNode.not_run === true && (
        <div className="dao-hover-badge-warn" data-testid="dao-hover-not-run-badge">
          <InlineSymbol id="status_warn" size={14} gapRight={5} />
          <span>{trUiText(locale, "Out-of-fight rule — not yet active", "Quy tắc ngoài chiến đấu — chưa kích hoạt", "非战斗规则 — 暂未生效")}</span>
        </div>
      )}
      {wayNode.closes && <div className="dao-hover-warn">{trUiText(locale, `Price: ${wayNode.closes}`, `Cái giá: ${wayNode.closes}`, `代价：${wayNode.closes}`)}</div>}
      {wayNode.rivals && wayNode.rivals.length > 0 && <div className="dao-hover-hint">{trUiText(locale, "Rivals:", "Đối nghịch:", "互斥：")} {wayNode.rivals.join(", ")}</div>}
      {wayNode.shared_minor_source_way && (
        <div className="dao-hover-warn">
          {trUiText(locale, `Shared minor already held by ${humanizeSlug(wayNode.shared_minor_source_way)}`, `Tiểu hiệu ứng chung đã có từ ${humanizeSlug(wayNode.shared_minor_source_way)}`, `共享次效已由 ${humanizeSlug(wayNode.shared_minor_source_way)} 提供`)}
        </div>
      )}
      {wayNode.art_id && (
        <div className="dao-hover-affinity">
          {trUiText(locale, `Grants Art: ${humanizeSlug(wayNode.art_id)}`, `Ban Chiêu Thức: ${humanizeSlug(wayNode.art_id)}`, `授予招式：${humanizeSlug(wayNode.art_id)}`)}
        </div>
      )}
      <hr className="dao-hover-sep" />
      <div className="dao-hover-status" data-testid="dao-hover-status">
        {wayNode.open
          ? <div className="dao-hover-stat">{trUiText(locale, "Allocated", "Đã mở", "已点亮")}</div>
          : <div className="dao-hover-hint">{planText || trUiText(locale, "Click to select", "Nhấp để chọn", "点击选中")}</div>}
      </div>
    </>
  );
}

/** Dedicated PoE-style dark-lacquer floating card for Dao Do, Cluster Mastery & 301-Way. */
export function DaoNodeHoverCard({
  mode, pinned, anchor, stageRef, iconsCatalog, locale, readOnly, busy, testId = "dao-node-hover-card",
  nodeDetail = null, startNodeId = null, plannedRouteCount = 0, isNodeInPlan = false,
  masteryDetail = null, masteryMode = false, wayNode = null, wayMeta = null, wayName = "",
  wayPlanText = "", planBlockReason = "",
  respecPills = 0, freeRespecTokens = 0, onFocusNode, onAllocatePlan, onRespecNode, onClose,
}: DaoNodeHoverCardProps) {
  const cardRef = useRef<HTMLDivElement | null>(null);
  const [pos, setPos] = useState({ left: Math.round(anchor.x + 22), top: Math.round(anchor.y + 18) });
  const hasContent =
    (mode === "node" && nodeDetail !== null) ||
    (mode === "mastery" && masteryDetail !== null && masteryDetail.valid) ||
    (mode === "way" && wayNode !== null);

  const anchorRef = useRef(anchor);
  anchorRef.current = anchor;
  const reposition = useCallback((): void => {
    const stage = stageRef.current;
    const card = cardRef.current;
    const next = computeFloatingCardPosition(
      anchorRef.current,
      { width: card?.offsetWidth || 320, height: card?.offsetHeight || 220 },
      { width: stage?.clientWidth ?? 1280, height: stage?.clientHeight ?? 720 },
      stage !== null ? readAvoidRects(stage, !pinned) : [],
    );
    setPos((prev) => (prev.left === next.left && prev.top === next.top ? prev : next));
  }, [pinned, stageRef]);

  useLayoutEffect(() => {
    if (hasContent) reposition();
  }, [anchor, hasContent, masteryDetail, mode, nodeDetail, pinned, reposition, wayNode]);

  // Notify live hover card synchronously after a pinned card commits its new left/top under zoom.
  useLayoutEffect(() => {
    if (hasContent && pinned) stageRef.current?.dispatchEvent(new Event("dao-pinned-card-moved"));
  }, [hasContent, pinned, pos.left, pos.top, stageRef]);

  // Re-evaluate clamping on stage/card/pinned-card resize or pinned-card style move under zoom.
  useEffect(() => {
    if (!hasContent) return undefined;
    const stage = stageRef.current;
    const observer = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(reposition);
    if (stage !== null) observer?.observe(stage);
    if (cardRef.current !== null) observer?.observe(cardRef.current);
    const pinnedEl = !pinned ? stage?.querySelector('[data-testid="dao-node-hover-card"][data-pinned="true"]') ?? null : null;
    if (pinnedEl !== null) observer?.observe(pinnedEl);
    const mutObs = pinnedEl !== null && typeof MutationObserver !== "undefined" ? new MutationObserver(reposition) : null;
    if (pinnedEl !== null) mutObs?.observe(pinnedEl, { attributes: true, attributeFilter: ["style"] });
    if (!pinned && stage !== null) stage.addEventListener("dao-pinned-card-moved", reposition);
    window.addEventListener("resize", reposition);
    return () => {
      observer?.disconnect(); mutObs?.disconnect();
      if (!pinned && stage !== null) stage.removeEventListener("dao-pinned-card-moved", reposition);
      window.removeEventListener("resize", reposition);
    };
  }, [hasContent, pinned, reposition, stageRef]);

  if (!hasContent) return null;

  return (
    <div
      ref={cardRef}
      className={pinned ? "dao-hover-card dao-hover-card-pinned" : "dao-hover-card"}
      data-testid={testId}
      data-card-mode={mode}
      data-pinned={pinned ? "true" : "false"}
      role={pinned ? "region" : "status"}
      aria-live="polite"
      style={{ left: `${pos.left}px`, top: `${pos.top}px`, pointerEvents: pinned ? "auto" : "none" }}
    >
      {mode === "node" && nodeDetail !== null && (
        <NodeCardBody
          detail={nodeDetail} pinned={pinned} iconsCatalog={iconsCatalog} locale={locale}
          readOnly={readOnly} busy={busy} startNodeId={startNodeId}
          plannedRouteCount={plannedRouteCount} isNodeInPlan={isNodeInPlan} planBlockReason={planBlockReason}
          respecPills={respecPills} freeRespecTokens={freeRespecTokens}
          {...(onFocusNode ? { onFocusNode } : {})} {...(onAllocatePlan ? { onAllocatePlan } : {})}
          {...(onRespecNode ? { onRespecNode } : {})} {...(onClose ? { onClose } : {})}
        />
      )}
      {mode === "mastery" && masteryDetail !== null && (
        <MasteryCardBody mastery={masteryDetail} pinned={pinned} masteryMode={masteryMode} locale={locale} {...(onClose ? { onClose } : {})} />
      )}
      {mode === "way" && wayNode !== null && (
        <WayCardBody wayNode={wayNode} wayMeta={wayMeta} wayName={wayName} planText={wayPlanText} pinned={pinned} iconsCatalog={iconsCatalog} locale={locale} {...(onClose ? { onClose } : {})} />
      )}
    </div>
  );
}
