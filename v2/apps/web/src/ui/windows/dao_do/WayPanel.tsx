/**
 * 301-Way sidebar panel supporting Glimpse offers, category/folded search across
 * all 301 Ways, live `DaoWayGraphView` loading onto the shared instanced WebGL renderer,
 * and `WayGlimpse` / `WayApply` / `WayUnallocate` commands.
 */

import { useMemo, useState } from "react";
import type { DaoDoView, DaoWayGraphNodeDto, DaoWayGraphView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { WATERMARK_BAGUA_URL } from "../../components/asset_resolvers.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import type { WayCatalogEntry } from "./dao_data_client.js";
import { resolvePendingGlimpseOffers } from "./dao_logic.js";

export { resolvePendingGlimpseOffers };

export interface WayPanelProps {
  readonly state: DaoDoView;
  readonly waysCatalog: readonly WayCatalogEntry[];
  readonly activeWay: DaoWayGraphView | null;
  readonly selectedWayNode: DaoWayGraphNodeDto | null;
  readonly payWithPill: boolean;
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly hasPendingGlimpse?: boolean;
  readonly onSelectWay: (wayId: string) => void;
  readonly onGlimpse: (slotIndex: number) => void;
  readonly onSetFocusCategory?: (category: string) => void;
  readonly onConfirmUnlock: (wayId: string, startNodeId: number) => void;
  readonly onDeclineGlimpse: () => void;
  readonly onOpenGlimpseModal: (slotIndex?: number) => void;
  readonly onApplyNode: (wayId: string, nodeId: number) => void;
  readonly onUnallocateNode: (wayId: string, nodeId: number) => void;
  readonly onTogglePill: (val: boolean) => void;
}

const BASE_WAY_CATEGORIES = [
  "all",
  "arms",
  "arts",
  "companion",
  "craft",
  "defense",
  "element",
  "heaven",
  "life",
  "rules",
  "soul",
] as const;

export function WayPanel({
  state,
  waysCatalog,
  activeWay,
  selectedWayNode,
  payWithPill,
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
  onUnallocateNode,
  onTogglePill,
}: WayPanelProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const [foldedQuery, setFoldedQuery] = useState("");
  const [category, setCategory] = useState<string>("all");
  const [showAllWays, setShowAllWays] = useState(false);
  const [armedConfirm, setArmedConfirm] = useState<string | null>(null);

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
      const hay = fold(`${w.name} ${w.title} ${w.id} ${w.category} ${w.summary}`);
      return hay.includes(q);
    });
  }, [category, foldedQuery, waysCatalog]);

  const unlockedSet = useMemo(
    () => new Set(state.unlocked_ways.map((w) => w.way_id)),
    [state.unlocked_ways],
  );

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
            {trUiText(
              locale,
              "Confirm unlocking an offered Way below, or decline this glimpse slot so other actions resume.",
              "Xác nhận mở khóa một Đại Đạo bên dưới, hoặc từ chối cơ duyên này để tiếp tục hành động khác.",
              "确认开启下方大道，或放弃此次感悟以恢复其他操作。",
              l10n,
            )}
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
                  onClick={() => onGlimpse(0)}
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
                    if (!isArmed) {
                      setArmedConfirm(armKey);
                      return;
                    }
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
                if (armedConfirm !== "decline") {
                  setArmedConfirm("decline");
                  return;
                }
                setArmedConfirm(null);
                onDeclineGlimpse();
              }}
            >
              {armedConfirm === "decline"
                ? trUiText(locale, "Confirm Decline?", "Xác nhận từ chối?", "确认放弃？", l10n)
                : trUiText(locale, "Decline Glimpse", "Từ Chối Cơ Duyên", "放弃感悟", l10n)}
            </button>
            {armedConfirm !== null && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                onClick={() => setArmedConfirm(null)}
              >
                {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
              </button>
            )}
          </div>
        </div>
      )}

      <div className="dao-card" style={{ position: "relative", overflow: "hidden" }}>
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          style={{
            position: "absolute",
            right: -18,
            bottom: -18,
            width: 88,
            height: 88,
            objectFit: "contain",
            opacity: 0.08,
            pointerEvents: "none",
          }}
        />
        <div className="dao-row" style={{ justifyContent: "space-between", position: "relative" }}>
          <h3 className="dao-card-title" style={{ margin: 0 }}>
            {trUiText(locale, "Glimpse Offers", "Cơ Duyên Đại Đạo", "大道感悟", l10n)}
          </h3>
          {state.glimpse_offers.length > 0 && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid="btn-open-way-glimpse-modal"
              onClick={() => onOpenGlimpseModal()}
            >
              {trUiText(locale, "Preview Modal", "Xem Trước", "预览弹窗", l10n)}
            </button>
          )}
        </div>
        {onSetFocusCategory !== undefined && (
          <label className="dao-row" style={{ justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
            <span className="dao-muted">{trUiText(locale, "Focus Category", "Tập Trung Hạng Mục", "聚焦类别", l10n)}</span>
            <select
              className="ttd-input"
              value={state.dao_focus_category ?? ""}
              disabled={busy || readOnly}
              data-testid="select-dao-focus-category"
              onChange={(ev) => onSetFocusCategory(ev.currentTarget.value)}
            >
              <option value="">{trUiText(locale, "Balanced (All)", "Cân bằng (Tất cả)", "均衡（全部）", l10n)}</option>
              {BASE_WAY_CATEGORIES.filter((c) => c !== "all").map((c) => (
                <option key={c} value={c}>{c}</option>
              ))}
            </select>
          </label>
        )}
        {state.glimpse_offers.length === 0 ? (
          <div className="dao-muted">
            {trUiText(locale, "No glimpse offers currently available.", "Hiện chưa có cơ duyên Đại Đạo nào.", "当前暂无大道感悟机会。", l10n)}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {state.glimpse_offers.map((offer) => (
              <div
                key={`${offer.slot_index}-${offer.way_id}`}
                style={{
                  padding: "6px 8px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-gilt)",
                  backgroundColor: "var(--ttd-recess)",
                }}
              >
                <div className="dao-row" style={{ justifyContent: "space-between" }}>
                  <strong style={{ color: "var(--ttd-parchment)" }}>{offer.name}</strong>
                  <span className="dao-muted">{offer.category}</span>
                </div>
                <div className="dao-muted" style={{ margin: "2px 0 4px 0" }}>
                  {offer.summary}
                </div>
                <div className="dao-row">
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    data-testid={`btn-way-preview-offer-${offer.slot_index}`}
                    onClick={() => onOpenGlimpseModal(offer.slot_index)}
                  >
                    {trUiText(locale, "Preview", "Xem trước", "预览", l10n)}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy || readOnly || hasPendingGlimpse}
                    title={
                      hasPendingGlimpse
                        ? trUiText(locale, "Resolve the pending glimpse above first.", "Hãy giải quyết cơ duyên đang chờ ở trên trước.", "请先处理上方的待决感悟。", l10n)
                        : undefined
                    }
                    data-testid={`btn-way-glimpse-${offer.slot_index}`}
                    onClick={() => onGlimpse(offer.slot_index)}
                  >
                    {trUiText(locale, "Glimpse", "Cảm Ngộ", "感悟", l10n)}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    data-testid={`btn-way-inspect-offer-${offer.way_id}`}
                    onClick={() => onSelectWay(offer.way_id)}
                  >
                    {trUiText(locale, "Inspect Graph", "Xem Tinh Đồ", "查看星图", l10n)}
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      {activeWay !== null && (
        <div className="dao-card" data-testid="dao-active-way-card" style={{ position: "relative", overflow: "hidden" }}>
          <img
            src={WATERMARK_BAGUA_URL}
            alt=""
            aria-hidden="true"
            style={{
              position: "absolute",
              right: -20,
              top: -12,
              width: 96,
              height: 96,
              objectFit: "contain",
              opacity: 0.08,
              pointerEvents: "none",
            }}
          />
          <h3 className="dao-card-title">
            {activeWay.name} ({activeWay.nodes.length})
          </h3>
          <div className="dao-muted">
            {activeWay.title} · {activeWay.edges.length} {trUiText(locale, "edges", "cạnh", "连线", l10n)} ·{" "}
            {unlockedSet.has(activeWay.way_id)
              ? trUiText(locale, "Unlocked", "Đã mở", "已解锁", l10n)
              : trUiText(locale, "Preview", "Xem trước", "预览", l10n)}
          </div>
          <div style={{ marginTop: 4 }}>{activeWay.summary}</div>

          {selectedWayNode !== null && (
            <div
              style={{
                marginTop: 8,
                paddingTop: 6,
                borderTop: "1px solid var(--ttd-gilt)",
              }}
            >
              <strong style={{ color: "var(--ttd-amber-wood)" }}>
                {selectedWayNode.label || `${trUiText(locale, "Node", "Nút", "节点", l10n)} #${selectedWayNode.id}`}
              </strong>
              <div className="dao-muted">
                #{selectedWayNode.id} · {selectedWayNode.kind} ·{" "}
                {selectedWayNode.open
                  ? trUiText(locale, "Open", "Đã mở", "已解锁", l10n)
                  : trUiText(locale, "Unallocated", "Chưa phân bổ", "未分配", l10n)}
              </div>
              {selectedWayNode.mod_summaries.length > 0 && (
                <div style={{ marginTop: 3, fontSize: "var(--ttd-text-xs)" }}>
                  {selectedWayNode.mod_summaries.join(" · ")}
                </div>
              )}
              <div className="dao-row" style={{ marginTop: 6 }}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy || readOnly || selectedWayNode.open || !unlockedSet.has(activeWay.way_id)}
                  title={
                    !unlockedSet.has(activeWay.way_id)
                      ? trUiText(locale, "Unlock this Way via Glimpse before allocating nodes.", "Hãy mở khóa Đại Đạo này qua Cảm Ngộ trước khi phân bổ nút.", "请先通过感悟开启此大道再分配节点。", l10n)
                      : undefined
                  }
                  data-testid="btn-way-apply-node"
                  onClick={() => onApplyNode(activeWay.way_id, selectedWayNode.id)}
                >
                  {trUiText(locale, "Allocate Node", "Phân Bổ Nút", "分配节点", l10n)}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy || readOnly || !selectedWayNode.open || selectedWayNode.id === activeWay.start_id}
                  data-testid="btn-way-unallocate-node"
                  onClick={() => onUnallocateNode(activeWay.way_id, selectedWayNode.id)}
                >
                  {trUiText(locale, "Respec", "Tẩy điểm", "洗点", l10n)}
                </button>
                <label className="dao-pill-toggle">
                  <input
                    type="checkbox"
                    checked={payWithPill}
                    onChange={(ev) => onTogglePill(ev.target.checked)}
                  />
                  {trUiText(locale, "Tẩy Mạch Đan", "Tẩy Mạch Đan", "洗脉丹", l10n)}
                </label>
              </div>
            </div>
          )}
        </div>
      )}

      <div className="dao-card" style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        <div className="dao-row" style={{ justifyContent: "space-between" }}>
          <strong style={{ color: "var(--ttd-brass)" }}>
            {trUiText(locale, "All Ways", "Tất Cả Đại Đạo", "全部大道", l10n)} ({filteredWays.length}/{waysCatalog.length})
          </strong>
          <select
            className="dao-select"
            aria-label={trUiText(locale, "Way category", "Nhóm Đại Đạo", "大道分类", l10n)}
            value={category}
            onChange={(ev) => setCategory(ev.target.value)}
          >
            {wayCategories.map((c) => (
              <option key={c} value={c}>
                {c}
              </option>
            ))}
          </select>
        </div>
        <UncontrolledTextInput
          type="search"
          className="ttd-input"
          placeholder={trUiText(locale, "Search 301 Ways...", "Tìm 301 Đại Đạo...", "搜索三百零一大道...", l10n)}
          ariaLabel={trUiText(locale, "Search Dao Ways", "Tìm Đại Đạo", "搜索大道", l10n)}
          onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)}
        />
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 4,
            maxHeight: 280,
            overflowY: "auto",
          }}
        >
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
                  <span className="dao-muted">
                    {isUnlocked ? "✦ " : ""}
                    {way.nodeCount}n
                  </span>
                </div>
                <span className="dao-muted">
                  {way.title} · {way.category}
                </span>
              </button>
            );
          })}
          {!showAllWays && filteredWays.length > 80 && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={() => setShowAllWays(true)}
            >
              {trUiText(locale, `Show all ${filteredWays.length} Ways`, `Hiện tất cả ${filteredWays.length} Đại Đạo`, `显示全部 ${filteredWays.length} 条大道`, l10n)}
            </button>
          )}
        </div>
      </div>
    </aside>
  );
}
