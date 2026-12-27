/**
 * Cluster Mastery popover allowing inspection and live `DaoApplyMastery` /
 * `DaoUnallocateMastery` commands across all 19 mastery groups.
 */

import { useEffect, useState } from "react";
import type { DaoMasterySlotDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";
import type { DaoUiCatalogs, MasteryGroupMeta } from "./dao_data_client.js";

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
  readonly busy: boolean;
  readonly readOnly?: boolean;
  readonly onApply: (clusterId: number, masteryId: string) => void;
  readonly onUnallocate: (clusterId: number) => void;
  readonly onClose: () => void;
}

export function MasteryPopover({
  clusterId,
  catalogs,
  slot,
  allMasteries,
  busy,
  readOnly = false,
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

  useEffect(() => {
    setSelectedGroupId(defaultGroupId);
  }, [clusterId, defaultGroupId]);

  useFullScreenEscUnwind(() => {
    onClose();
    return true;
  });

  const activeGroup: MasteryGroupMeta | undefined =
    catalogs.masteryGroupById.get(selectedGroupId) ?? catalogs.masteryGroups[0];
  const clusterLocked =
    readOnly ||
    slot === null ||
    slot.open_nodes_in_cluster <= 0 ||
    activeGroup?.id !== slot.group_id;

  const takenGlobally = new Set<string>();
  for (const m of allMasteries) {
    if (m.cluster_id !== clusterId && m.active_mastery_id !== null) {
      takenGlobally.add(m.active_mastery_id);
    }
  }

  return (
    <div
      className="dao-popover"
      role="dialog"
      aria-label={`Cluster Mastery #${clusterId}`}
      data-testid="dao-mastery-popover"
    >
      <div className="dao-popover-head">
        <div>
          <strong style={{ color: "var(--ttd-brass)", fontFamily: "var(--ttd-font-heading)" }}>
            {trUiText(locale, "Cluster Mastery", "Tinh Thông Cụm", "星簇精通", l10n)} #{clusterId}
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
                    `Open nodes: ${slot.open_nodes_in_cluster} · Active: ${activeLabel ?? "none"}`,
                    `Nút đã mở: ${slot.open_nodes_in_cluster} · Đang chọn: ${activeLabel ?? "không"}`,
                    `已解锁节点：${slot.open_nodes_in_cluster} · 当前：${activeLabel ?? "无"}`,
                    l10n,
                  );
                })()
              : trUiText(locale, "Browse all 19 Mastery groups", "Duyệt 19 nhóm Tinh Thông", "浏览全部 19 组精通", l10n)}
          </div>
        </div>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          data-testid="btn-close-mastery-popover"
          onClick={onClose}
        >
          ✕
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
            style={{ flex: 1 }}
          >
            {catalogs.masteryGroups.map((g) => (
              <option key={g.id} value={g.id}>
                {humanizeSlug(g.id)} ({g.options.length})
              </option>
            ))}
          </select>
        </div>

        {slot?.active_mastery_id !== null && slot?.active_mastery_id !== undefined && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy || readOnly}
            data-testid="btn-unallocate-mastery"
            onClick={() => onUnallocate(clusterId)}
          >
            {(() => {
              const activeLabel = formatMasteryOptionLabel(catalogs, slot.group_id, slot.active_mastery_id);
              return trUiText(
                locale,
                `Clear active mastery (${activeLabel})`,
                `Gỡ tinh thông hiện tại (${activeLabel})`,
                `清除当前精通（${activeLabel}）`,
                l10n,
              );
            })()}
          </button>
        )}

        {activeGroup?.options.map((opt) => {
          const isCurrent = slot?.active_mastery_id === opt.id;
          const isTakenOther = takenGlobally.has(opt.id);
          return (
            <div
              key={opt.id}
              className="dao-card"
              style={{
                borderColor: isCurrent ? "var(--ttd-amber-wood)" : "var(--ttd-gilt)",
              }}
            >
              <div className="dao-row" style={{ justifyContent: "space-between" }}>
                <strong style={{ color: "var(--ttd-parchment)" }}>{opt.name}</strong>
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${isCurrent ? "ttd-btn-active" : ""}`}
                  disabled={busy || isCurrent || isTakenOther || clusterLocked}
                  title={
                    readOnly
                      ? trUiText(locale, "Read-only inspection.", "Chỉ xem (không thể chỉnh sửa).", "只读查看。", l10n)
                      : slot === null || slot.open_nodes_in_cluster <= 0
                        ? trUiText(locale, "Allocate a node in this cluster first.", "Hãy phân bổ một nút trong cụm này trước.", "请先在此星簇中分配至少一个节点。", l10n)
                        : activeGroup?.id !== slot.group_id
                          ? trUiText(locale, `This cluster accepts group "${humanizeSlug(slot.group_id ?? "")}" only.`, `Cụm này chỉ nhận nhóm "${humanizeSlug(slot.group_id ?? "")}".`, `此星簇仅接受分组「${humanizeSlug(slot.group_id ?? "")}」。`, l10n)
                          : undefined
                  }
                  data-testid={`btn-apply-mastery-${opt.id}`}
                  onClick={() => onApply(clusterId, opt.id)}
                >
                  {isCurrent
                    ? trUiText(locale, "Active", "Đang dùng", "已启用", l10n)
                    : isTakenOther
                      ? trUiText(locale, "Taken", "Đã chọn", "已占用", l10n)
                      : clusterLocked
                        ? trUiText(locale, "Locked", "Khóa", "未解锁", l10n)
                        : trUiText(locale, "Apply", "Áp dụng", "应用", l10n)}
                </button>
              </div>
              <div className="dao-muted" style={{ marginTop: 4 }}>
                {opt.desc}
              </div>
              {opt.effect.length > 0 && (
                <div style={{ marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)" }}>
                  {trUiText(locale, "Effect:", "Hiệu ứng:", "效果：", l10n)} {opt.effect}
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
}
