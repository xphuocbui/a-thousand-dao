/**
 * Cluster Mastery popover allowing inspection and live `DaoApplyMastery` /
 * `DaoUnallocateMastery` commands across all 19 mastery groups.
 */

import { useState } from "react";
import type { DaoMasterySlotDto } from "@ttd/bridge-types";
import type { DaoUiCatalogs, MasteryGroupMeta } from "./dao_data_client.js";

export interface MasteryPopoverProps {
  readonly clusterId: number;
  readonly catalogs: DaoUiCatalogs;
  readonly slot: DaoMasterySlotDto | null;
  readonly allMasteries: readonly DaoMasterySlotDto[];
  readonly busy: boolean;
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
  onApply,
  onUnallocate,
  onClose,
}: MasteryPopoverProps) {
  const defaultGroupId =
    slot?.group_id && catalogs.masteryGroupById.has(slot.group_id)
      ? slot.group_id
      : (catalogs.masteryGroups[0]?.id ?? "fire_offense");
  const [selectedGroupId, setSelectedGroupId] = useState(defaultGroupId);

  const activeGroup: MasteryGroupMeta | undefined =
    catalogs.masteryGroupById.get(selectedGroupId) ?? catalogs.masteryGroups[0];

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
            Cluster Mastery #{clusterId}
          </strong>
          <div className="dao-muted">
            {slot !== null
              ? `Open nodes: ${slot.open_nodes_in_cluster} · Active: ${slot.active_mastery_id ?? "none"}`
              : "Browse all 19 Mastery groups"}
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
            Group ({catalogs.masteryGroups.length}):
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
                {g.id.replace(/_/g, " ")} ({g.options.length})
              </option>
            ))}
          </select>
        </div>

        {slot?.active_mastery_id !== null && slot?.active_mastery_id !== undefined && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid="btn-unallocate-mastery"
            onClick={() => onUnallocate(clusterId)}
          >
            Clear active mastery ({slot.active_mastery_id})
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
                  disabled={busy || isCurrent || isTakenOther}
                  data-testid={`btn-apply-mastery-${opt.id}`}
                  onClick={() => onApply(clusterId, opt.id)}
                >
                  {isCurrent ? "Active" : isTakenOther ? "Taken" : "Apply"}
                </button>
              </div>
              <div className="dao-muted" style={{ marginTop: 4 }}>
                {opt.desc}
              </div>
              {opt.effect.length > 0 && (
                <div style={{ marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)" }}>
                  Effect: {opt.effect}
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
}
