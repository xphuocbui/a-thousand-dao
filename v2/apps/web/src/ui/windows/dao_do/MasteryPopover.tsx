/**
 * Cluster Mastery popover mirroring v1 `dao_do_screen.gd:2964-3233`:
 * - Staging (`Select` / `Staged` / `Clear` / `Apply`) before committing mastery choices
 * - Displays `cluster_amp_pct` amplification line & formatted option modifiers
 * - Shows `disable_reason` on unavailable / globally-taken options
 * - 2-step inline `Unallocate Mastery` confirm with Spirit Stones (`cost LT`) vs `Tẩy Mạch Đan`
 *
 * Strictly zero raw color literals, zero unsafe casts, LF only.
 */

import { useEffect, useState } from "react";
import type { DaoMasterySlotDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";
import { formatScaledModLine } from "./dao_card_format.js";
import type { DaoUiCatalogs, MasteryGroupMeta } from "./dao_data_client.js";
import { withRespecCostAndToken } from "./dao_respec_costs.js";

function formatMasteryOptionLabel(
  catalogs: DaoUiCatalogs,
  groupId: string | null | undefined,
  masteryId: string,
): string {
  const group = groupId ? catalogs.masteryGroupById.get(groupId) : undefined;
  const opt = group?.options.find((o) => o.id === masteryId);
  if (opt !== undefined && opt.name.trim().length > 0) return opt.name;
  for (const g of catalogs.masteryGroups) {
    const hit = g.options.find((o) => o.id === masteryId);
    if (hit !== undefined && hit.name.trim().length > 0) return hit.name;
  }
  return humanizeSlug(masteryId);
}

export interface MasteryPopoverProps {
  readonly clusterId: number;
  readonly catalogs: DaoUiCatalogs;
  readonly slot: DaoMasterySlotDto | null;
  readonly allMasteries: readonly DaoMasterySlotDto[];
  /** The planned route opens this cluster's notable, so a mastery can be staged and goes in with Allocate. */
  readonly unlockedByPlan?: boolean;
  /** Masteries staged on any cluster; each mastery can be held once. */
  readonly stagedMasteries?: Readonly<Record<number, string>>;
  readonly masteryPointsLeft?: number | null;
  /** Host price to unallocate; `null` when it sent none. */
  readonly reallocateCostLt?: number | null;
  readonly stagedMasteryId?: string | null;
  readonly respecPills?: number;
  readonly freeRespecTokens?: number;
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly onStageMastery?: (clusterId: number, masteryId: string | null) => void;
  readonly onApply: (clusterId: number, masteryId: string) => void;
  readonly onUnallocate: (clusterId: number, payWithPill?: boolean) => void;
  readonly onClose: () => void;
}

export function MasteryPopover({
  clusterId,
  catalogs,
  slot,
  allMasteries,
  unlockedByPlan = false,
  stagedMasteries = {},
  masteryPointsLeft = null,
  reallocateCostLt = null,
  stagedMasteryId = null,
  respecPills = 0,
  freeRespecTokens = 0,
  busy,
  readOnly = false,
  onStageMastery,
  onApply,
  onUnallocate,
  onClose,
}: MasteryPopoverProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const defaultGroupId =
    slot?.group_id && catalogs.masteryGroupById.has(slot.group_id)
      ? slot.group_id
      : (catalogs.masteryGroups[0]?.id ?? "fire_offense");
  const [selectedGroupId, setSelectedGroupId] = useState(defaultGroupId);
  const [localStagedId, setLocalStagedId] = useState<string | null>(stagedMasteryId);
  const [armedUnalloc, setArmedUnalloc] = useState(false);

  useEffect(() => {
    setSelectedGroupId(defaultGroupId);
    setLocalStagedId(stagedMasteryId);
    setArmedUnalloc(false);
  }, [clusterId, defaultGroupId, stagedMasteryId]);

  useFullScreenEscUnwind(() => {
    if (armedUnalloc) {
      setArmedUnalloc(false);
      return true;
    }
    onClose();
    return true;
  });

  const activeGroup: MasteryGroupMeta | undefined =
    catalogs.masteryGroupById.get(selectedGroupId) ?? catalogs.masteryGroups[0];
  const groupTitle =
    activeGroup?.name ??
    (activeGroup ? catalogs.extras?.masteryMeta.groupNameById.get(activeGroup.id) : undefined) ??
    humanizeSlug(activeGroup?.id ?? "");
  const allowReallocate = catalogs.extras?.masteryMeta.allowReallocate ?? true;
  // Open marks alone are not enough: the host unlocks a cluster by its notable.
  const isUnlocked = slot?.unlocked === true || unlockedByPlan;
  const clusterLocked =
    readOnly ||
    slot === null ||
    !isUnlocked ||
    activeGroup?.id !== slot.group_id;
  const noPointLeft = masteryPointsLeft !== null && masteryPointsLeft <= 0 && (slot?.active_mastery_id ?? null) === null;

  const takenGlobally = new Set<string>();
  for (const m of allMasteries) {
    if (m.cluster_id !== clusterId && m.active_mastery_id !== null) {
      takenGlobally.add(m.active_mastery_id);
    }
  }
  for (const [cid, mid] of Object.entries(stagedMasteries)) if (Number(cid) !== clusterId) takenGlobally.add(mid);

  const setStaged = (mid: string | null): void => {
    setLocalStagedId(mid);
    onStageMastery?.(clusterId, mid);
  };

  return (
    <div
      className="dao-popover"
      role="dialog"
      aria-label={`Cluster Mastery #${clusterId}`}
      data-testid="dao-mastery-popover"
    >
      <div className="dao-popover-head">
        <div className="dao-row" style={{ gap: 7, flexWrap: "nowrap" }}>
          <InlineSymbol id="badge_star_dao" size={18} />
          <div>
            <strong style={{ color: "var(--ttd-brass-bright)", fontFamily: "var(--ttd-font-heading)" }}>
              {groupTitle || `${trUiText(locale, "Cluster Mastery", "Tinh Thông Cụm", "星簇精通", l10n)} #${clusterId}`}
            </strong>
            <div className="dao-muted">
              {slot !== null
                ? (() => {
                    const activeLabel =
                      slot.active_mastery_id !== null
                        ? formatMasteryOptionLabel(catalogs, slot.group_id, slot.active_mastery_id)
                        : null;
                    return trUiText(
                      locale,
                      `Cluster #${clusterId} · Open: ${slot.open_nodes_in_cluster} · Active: ${activeLabel ?? "none"}`,
                      `Cụm #${clusterId} · Mở: ${slot.open_nodes_in_cluster} · Đang dùng: ${activeLabel ?? "không"}`,
                      `星簇 #${clusterId} · 已解锁：${slot.open_nodes_in_cluster} · 当前：${activeLabel ?? "无"}`,
                      l10n,
                    );
                  })()
                : trUiText(locale, "Browse all 19 Mastery groups", "Duyệt 19 nhóm Tinh Thông", "浏览全部 19 组精通", l10n)}
            </div>
          </div>
        </div>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          data-testid="btn-close-mastery-popover"
          onClick={onClose}
        >
          ×
        </button>
      </div>

      <div className="dao-popover-body">
        <div className="dao-row">
          <label htmlFor="dao-mastery-group-select" className="dao-muted">
            {trUiText(locale, "Group", "Nhóm", "分组", l10n)} ({catalogs.masteryGroups.length}):
          </label>
          <select
            id="dao-mastery-group-select"
            className="dao-select"
            data-testid="dao-mastery-group-select"
            value={activeGroup?.id ?? ""}
            onChange={(ev) => setSelectedGroupId(ev.target.value)}
            style={{ flex: "1 1 100%", minWidth: 0, maxWidth: "100%" }}
          >
            {catalogs.masteryGroups.map((g) => (
              <option key={g.id} value={g.id}>
                {g.name ?? humanizeSlug(g.id)} ({g.options.length})
              </option>
            ))}
          </select>
        </div>

        {/* Staged action bar */}
        {localStagedId !== null && (
          <div
            className="dao-card"
            data-testid="mastery-staged-bar"
            style={{ borderColor: "var(--ttd-jade)", display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}
          >
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
              {trUiText(locale, "Staged:", "Đang chờ:", "待定：", l10n)}{" "}
              <strong>{formatMasteryOptionLabel(catalogs, activeGroup?.id, localStagedId)}</strong>
            </span>
            <div className="dao-row">
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy || clusterLocked || slot?.unlocked !== true || noPointLeft}
                title={
                  slot?.unlocked !== true
                    ? trUiText(locale, "Goes in with your planned marks: use Allocate.", "Áp dụng cùng các dấu ấn dự kiến: dùng Phân bổ.", "随规划的道纹一并生效：请使用“分配”。", l10n)
                    : noPointLeft
                      ? trUiText(locale, "No Mastery Points remaining.", "Không còn điểm Tinh Thông.", "暂无剩余精通点。", l10n)
                      : undefined
                }
                data-testid="btn-confirm-staged-mastery"
                onClick={() => onApply(clusterId, localStagedId)}
              >
                {trUiText(locale, "Apply", "Áp dụng", "应用", l10n)}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || readOnly}
                data-testid="btn-clear-staged-mastery"
                onClick={() => setStaged(null)}
              >
                {trUiText(locale, "Clear", "Xóa", "清除", l10n)}
              </button>
            </div>
          </div>
        )}

        {activeGroup?.options.map((opt) => {
          const isCurrent = slot?.active_mastery_id === opt.id;
          const isStaged = localStagedId === opt.id;
          const isTakenOther = takenGlobally.has(opt.id);
          const disableReason = readOnly
            ? trUiText(locale, "Read-only inspection.", "Chỉ xem (không thể chỉnh sửa).", "只读查看。", l10n)
            : isTakenOther
              ? trUiText(locale, "Already active or staged in another cluster.", "Đã chọn hoặc đang chờ ở cụm khác.", "已在其他星簇启用或待定。", l10n)
              : slot === null || !isUnlocked
                ? trUiText(locale, "Allocate a notable in this cluster first.", "Hãy mở một nút lớn trong cụm này trước.", "请先点亮此星簇中的一个要穴。", l10n)
                : activeGroup?.id !== slot.group_id
                  ? trUiText(locale, `This cluster accepts group "${humanizeSlug(slot.group_id ?? "")}" only.`, `Cụm này chỉ nhận nhóm "${humanizeSlug(slot.group_id ?? "")}".`, `此星簇仅接受分组「${humanizeSlug(slot.group_id ?? "")}」。`, l10n)
                  : "";
          const isDim = !isCurrent && !isStaged && (isTakenOther || clusterLocked);
          return (
            <div
              key={opt.id}
              className="dao-card"
              data-testid={`mastery-opt-${opt.id}`}
              style={{
                borderColor: isCurrent
                  ? "var(--ttd-amber-wood)"
                  : isStaged
                    ? "var(--ttd-jade)"
                    : "var(--ttd-gilt)",
                opacity: isDim ? 0.72 : 1,
              }}
            >
              <div className="dao-row" style={{ justifyContent: "space-between" }}>
                <strong style={{ color: isCurrent ? "var(--ttd-amber-wood)" : "var(--ttd-parchment)" }}>
                  {opt.name}
                </strong>
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${isCurrent ? "ttd-btn-active" : isStaged ? "ttd-btn-commit" : ""}`}
                  disabled={busy || isCurrent || isTakenOther || clusterLocked}
                  title={disableReason || undefined}
                  data-testid={`btn-apply-mastery-${opt.id}`}
                  onClick={() => (isStaged ? setStaged(null) : setStaged(opt.id))}
                >
                  {isCurrent
                    ? trUiText(locale, "Active", "Đang dùng", "已启用", l10n)
                    : isStaged
                      ? trUiText(locale, "Staged", "Đã chọn chờ", "已暂选", l10n)
                      : isTakenOther
                        ? trUiText(locale, "Taken", "Đã chọn", "已占用", l10n)
                        : clusterLocked
                          ? trUiText(locale, "Locked", "Khóa", "未解锁", l10n)
                          : trUiText(locale, "Select", "Chọn", "选择", l10n)}
                </button>
              </div>
              <div className="dao-muted" style={{ marginTop: 4 }}>
                {opt.desc}
              </div>
              {(opt.clusterAmpPct ?? 0) > 0 && (
                <div style={{ marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-wood)" }} data-testid={`mastery-amp-${opt.id}`}>
                  {trUiText(
                    locale,
                    `+${Math.round(opt.clusterAmpPct ?? 0)}% effect of all allocated marks in this cluster`,
                    `+${Math.round(opt.clusterAmpPct ?? 0)}% hiệu lực các dấu ấn trong cụm này`,
                    `此星簇内所有已点亮道纹效果 +${Math.round(opt.clusterAmpPct ?? 0)}%`,
                    l10n,
                  )}
                </div>
              )}
              {opt.mods && opt.mods.length > 0 && (
                <div style={{ marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
                  {opt.mods.map((m) => formatScaledModLine(m, locale)).join(" · ")}
                </div>
              )}
              {opt.effect.length > 0 && (
                <div style={{ marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)" }}>
                  {trUiText(locale, "Effect:", "Hiệu ứng:", "效果：", l10n)} {opt.effect}
                </div>
              )}
              {!isCurrent && !isStaged && disableReason && (
                <div className="dao-hover-warn" style={{ marginTop: 2 }} data-testid={`mastery-reason-${opt.id}`}>
                  ✗ {disableReason}
                </div>
              )}
            </div>
          );
        })}

        {/* 2-step inline Unallocate Mastery confirmation */}
        {slot?.active_mastery_id !== null && slot?.active_mastery_id !== undefined && allowReallocate && (
          <div style={{ paddingTop: 6, borderTop: "1px solid var(--ttd-brass-line)", display: "flex", flexDirection: "column", gap: 5 }}>
            {!armedUnalloc ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || readOnly}
                data-testid="btn-unallocate-mastery"
                onClick={() => setArmedUnalloc(true)}
              >
                {(() => {
                  const activeLabel = formatMasteryOptionLabel(catalogs, slot.group_id, slot.active_mastery_id);
                  return trUiText(
                    locale,
                    `Unallocate Mastery (${activeLabel})`,
                    `Gỡ Tinh Thông (${activeLabel})`,
                    `卸下精通（${activeLabel}）`,
                    l10n,
                  );
                })()}
              </button>
            ) : (
              <div className="dao-card" data-testid="mastery-unalloc-confirm" style={{ borderColor: "var(--ttd-cinnabar-light)" }}>
                <div style={{ fontSize: "var(--ttd-text-xs)", marginBottom: 5 }}>
                  {trUiText(locale, "Unallocate this Cluster Mastery (+1 Mastery pt)?", "Gỡ Tinh Thông cụm này (+1 điểm Tinh Thông)?", "卸下此星簇精通（返还 +1 精通点）？", l10n)}
                </div>
                <div className="dao-row">
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy || readOnly}
                    data-testid="btn-unallocate-mastery-stones"
                    onClick={() => {
                      setArmedUnalloc(false);
                      onUnallocate(clusterId, false);
                    }}
                  >
                    {withRespecCostAndToken(trUiText(locale, "Unallocate", "Gỡ", "卸下", l10n), reallocateCostLt, locale, freeRespecTokens)}
                  </button>
                  {respecPills > 0 && reallocateCostLt !== 0 && (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busy || readOnly}
                      data-testid="btn-unallocate-mastery-pill"
                      onClick={() => {
                        setArmedUnalloc(false);
                        onUnallocate(clusterId, true);
                      }}
                    >
                      {trUiText(locale, `Use Tẩy Mạch Đan (${respecPills})`, `Dùng Tẩy Mạch Đan (${respecPills})`, `使用洗脉丹（${respecPills}）`, l10n)}
                    </button>
                  )}
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    onClick={() => setArmedUnalloc(false)}
                  >
                    {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
                  </button>
                </div>
              </div>
            )}
          </div>
        )}
      </div>
    </div>
  );
}
