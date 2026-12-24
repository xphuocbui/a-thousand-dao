/**
 * Side-Trees tab panel showing held cultivation/artifact side-trees and catalog templates
 * wired directly to `SideTreeApply` / `SideTreeUnallocate` commands.
 */

import { useMemo, useState } from "react";
import type { DaoDoView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import type { SideTreeCatalogEntry } from "./dao_data_client.js";

export interface SideTreePanelProps {
  readonly state: DaoDoView;
  readonly catalog: readonly SideTreeCatalogEntry[];
  readonly payWithPill: boolean;
  readonly busy: boolean;
  readonly onApply: (treeId: string, nodeId: string) => void;
  readonly onUnallocate: (treeId: string, nodeId: string) => void;
  readonly onTogglePill: (val: boolean) => void;
}

export function SideTreePanel({
  state,
  catalog,
  payWithPill,
  busy,
  onApply,
  onUnallocate,
  onTogglePill,
}: SideTreePanelProps) {
  const [foldedQuery, setFoldedQuery] = useState("");

  const filteredCatalog = useMemo(() => {
    const q = foldedQuery.trim();
    if (q.length === 0) return catalog;
    return catalog.filter((t) => fold(`${t.title} ${t.subtitle} ${t.id} ${t.element}`).includes(q));
  }, [catalog, foldedQuery]);

  return (
    <section className="dao-side-overlay" data-testid="dao-side-tree-panel">
      <div className="dao-row" style={{ justifyContent: "space-between" }}>
        <div>
          <h2 className="dao-card-title" style={{ marginBottom: 2 }}>
            Side-Trees (Techniques &amp; Artifacts)
          </h2>
          <div className="dao-muted">
            Shared budget spent: {state.budget.side} · Unspent: {state.budget.unspent}
          </div>
        </div>
        <label className="dao-pill-toggle">
          <input
            type="checkbox"
            checked={payWithPill}
            onChange={(ev) => onTogglePill(ev.target.checked)}
          />
          Respec with tay_mach_dan
        </label>
      </div>

      {state.side_trees.length > 0 ? (
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fill, minmax(300px, 1fr))",
            gap: 10,
          }}
        >
          {state.side_trees.map((tree) => (
            <div key={tree.tree_id} className="dao-card">
              <h3 className="dao-card-title">{tree.title}</h3>
              <div className="dao-muted">
                {tree.kind} · {tree.points_spent} pts ({tree.free_spent} free)
              </div>
              <div style={{ display: "flex", flexDirection: "column", gap: 6, marginTop: 8 }}>
                {tree.nodes.map((nd) => (
                  <div
                    key={nd.id}
                    style={{
                      padding: "6px 8px",
                      borderRadius: 3,
                      border: "1px solid var(--ttd-gilt)",
                      backgroundColor: "var(--ttd-recess)",
                    }}
                  >
                    <div className="dao-row" style={{ justifyContent: "space-between" }}>
                      <strong>{nd.name}</strong>
                      <span className="dao-muted">
                        Rank {nd.rank}/{nd.max_rank}
                      </span>
                    </div>
                    <div className="dao-muted">{nd.desc}</div>
                    <div className="dao-row" style={{ marginTop: 4 }}>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || nd.rank >= nd.max_rank || state.budget.unspent <= 0}
                        onClick={() => onApply(tree.tree_id, nd.id)}
                      >
                        + Rank
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busy || nd.rank <= 0}
                        onClick={() => onUnallocate(tree.tree_id, nd.id)}
                      >
                        − Respec
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          ))}
        </div>
      ) : (
        <div className="dao-card">
          No cultivation technique or artifact side-trees currently hold ranks on this character.
          Equip a technique or artifact with a side-tree template, or browse the {catalog.length}{" "}
          authored templates below.
        </div>
      )}

      <div className="dao-card">
        <div className="dao-row" style={{ justifyContent: "space-between", marginBottom: 8 }}>
          <strong style={{ color: "var(--ttd-brass)" }}>
            Template Catalog ({filteredCatalog.length})
          </strong>
          <div style={{ width: 220 }}>
            <UncontrolledTextInput
              type="search"
              className="ttd-input"
              placeholder="Filter templates..."
              ariaLabel="Filter side-tree templates"
              onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)}
            />
          </div>
        </div>
        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(auto-fill, minmax(220px, 1fr))",
            gap: 8,
          }}
        >
          {filteredCatalog.map((tpl) => (
            <div
              key={tpl.id}
              style={{
                padding: "6px 8px",
                borderRadius: 3,
                border: "1px solid var(--ttd-tile-edge)",
                backgroundColor: "var(--ttd-recess)",
              }}
            >
              <strong style={{ color: "var(--ttd-parchment)" }}>{tpl.title}</strong>
              <div className="dao-muted">
                {tpl.kind} {tpl.element ? `· ${tpl.element}` : ""} · {tpl.nodeCount} nodes
              </div>
              {tpl.subtitle && <div className="dao-muted">{tpl.subtitle}</div>}
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
