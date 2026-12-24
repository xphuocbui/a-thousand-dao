/**
 * 301-Way sidebar panel supporting Glimpse offers, category/folded search across
 * all 301 Ways, live `DaoWayGraphView` loading onto the shared instanced WebGL renderer,
 * and `WayGlimpse` / `WayApply` / `WayUnallocate` commands.
 */

import { useMemo, useState } from "react";
import type { DaoDoView, DaoWayGraphNodeDto, DaoWayGraphView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { WATERMARK_BAGUA_URL } from "../../components/asset_resolvers.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import type { WayCatalogEntry } from "./dao_data_client.js";

export interface WayPanelProps {
  readonly state: DaoDoView;
  readonly waysCatalog: readonly WayCatalogEntry[];
  readonly activeWay: DaoWayGraphView | null;
  readonly selectedWayNode: DaoWayGraphNodeDto | null;
  readonly payWithPill: boolean;
  readonly busy: boolean;
  readonly onSelectWay: (wayId: string) => void;
  readonly onGlimpse: (slotIndex: number) => void;
  readonly onOpenGlimpseModal: (slotIndex?: number) => void;
  readonly onApplyNode: (wayId: string, nodeId: number) => void;
  readonly onUnallocateNode: (wayId: string, nodeId: number) => void;
  readonly onTogglePill: (val: boolean) => void;
}

const WAY_CATEGORIES = ["all", "arms", "arts", "element", "heaven", "rules", "life"] as const;

export function WayPanel({
  state,
  waysCatalog,
  activeWay,
  selectedWayNode,
  payWithPill,
  busy,
  onSelectWay,
  onGlimpse,
  onOpenGlimpseModal,
  onApplyNode,
  onUnallocateNode,
  onTogglePill,
}: WayPanelProps) {
  const [foldedQuery, setFoldedQuery] = useState("");
  const [category, setCategory] = useState<string>("all");
  const [showAllWays, setShowAllWays] = useState(false);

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
          <h3 className="dao-card-title" style={{ margin: 0 }}>Glimpse Offers</h3>
          {state.glimpse_offers.length > 0 && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid="btn-open-way-glimpse-modal"
              onClick={() => onOpenGlimpseModal()}
            >
              Preview Modal
            </button>
          )}
        </div>
        {state.glimpse_offers.length === 0 ? (
          <div className="dao-muted">No glimpse offers currently available.</div>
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
                    Preview
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    data-testid={`btn-way-glimpse-${offer.slot_index}`}
                    onClick={() => onGlimpse(offer.slot_index)}
                  >
                    Glimpse
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    data-testid={`btn-way-inspect-offer-${offer.way_id}`}
                    onClick={() => onSelectWay(offer.way_id)}
                  >
                    Inspect Graph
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
            {activeWay.title} · {activeWay.edges.length} edges ·{" "}
            {unlockedSet.has(activeWay.way_id) ? "Unlocked" : "Preview"}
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
                {selectedWayNode.label || `Node #${selectedWayNode.id}`}
              </strong>
              <div className="dao-muted">
                #{selectedWayNode.id} · kind {selectedWayNode.kind} ·{" "}
                {selectedWayNode.open ? "Open" : "Unallocated"}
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
                  disabled={busy || selectedWayNode.open}
                  data-testid="btn-way-apply-node"
                  onClick={() => onApplyNode(activeWay.way_id, selectedWayNode.id)}
                >
                  Allocate Node
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy || !selectedWayNode.open || selectedWayNode.id === activeWay.start_id}
                  data-testid="btn-way-unallocate-node"
                  onClick={() => onUnallocateNode(activeWay.way_id, selectedWayNode.id)}
                >
                  Respec
                </button>
                <label className="dao-pill-toggle">
                  <input
                    type="checkbox"
                    checked={payWithPill}
                    onChange={(ev) => onTogglePill(ev.target.checked)}
                  />
                  tay_mach_dan
                </label>
              </div>
            </div>
          )}
        </div>
      )}

      <div className="dao-card" style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        <div className="dao-row" style={{ justifyContent: "space-between" }}>
          <strong style={{ color: "var(--ttd-brass)" }}>
            All Ways ({filteredWays.length}/{waysCatalog.length})
          </strong>
          <select
            className="dao-select"
            aria-label="Way category"
            value={category}
            onChange={(ev) => setCategory(ev.target.value)}
          >
            {WAY_CATEGORIES.map((c) => (
              <option key={c} value={c}>
                {c}
              </option>
            ))}
          </select>
        </div>
        <UncontrolledTextInput
          type="search"
          className="ttd-input"
          placeholder="Search 301 Ways (fold)..."
          ariaLabel="Search Dao Ways"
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
                className={`dao-list-item ${isActive ? "dao-list-item-active" : ""}`}
                data-testid={`btn-select-way-${way.id}`}
                onClick={() => onSelectWay(way.id)}
              >
                <div className="dao-row" style={{ justifyContent: "space-between" }}>
                  <span>{way.name}</span>
                  <span className="dao-muted">
                    {isUnlocked ? "★ " : ""}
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
              Show all {filteredWays.length} Ways
            </button>
          )}
        </div>
      </div>
    </aside>
  );
}
