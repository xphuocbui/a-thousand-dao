/**
 * Interactive Side-Trees tab mirroring `dao_do/side_tree_view.gd`:
 * - Left switcher listing held technique/artifact side-trees + browsable template catalog
 *   with verified painted icons (`resolveItemIcon`, `resolveElementIcon`).
 * - Right interactive node progression plate over `watermark_bagua.png` with rank bars,
 *   click-to-inspect node detail, and live `side_tree_apply` / `side_tree_unallocate` actions.
 *
 * Strictly zero raw `#hex` literals and zero `three` imports.
 */

import { useMemo, useState } from "react";
import type { DaoDoView, DaoSideTreeDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import {
  WATERMARK_BAGUA_URL,
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
} from "../../components/asset_resolvers.js";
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
  const [selectedTreeId, setSelectedTreeId] = useState<string | null>(
    state.side_trees[0]?.tree_id ?? null,
  );
  const [selectedNodeId, setSelectedNodeId] = useState<string | null>(null);
  const useCb = isDocumentColorblind();

  const filteredCatalog = useMemo(() => {
    const q = foldedQuery.trim();
    if (q.length === 0) return catalog;
    return catalog.filter((t) => fold(`${t.title} ${t.subtitle} ${t.id} ${t.element}`).includes(q));
  }, [catalog, foldedQuery]);

  const activeTree: DaoSideTreeDto | null =
    state.side_trees.find((t) => t.tree_id === selectedTreeId) ??
    state.side_trees[0] ??
    null;

  const activeTemplate: SideTreeCatalogEntry | null =
    activeTree === null
      ? (filteredCatalog.find((t) => t.id === selectedTreeId) ?? filteredCatalog[0] ?? null)
      : null;

  const activeNode =
    activeTree?.nodes.find((n) => n.id === selectedNodeId) ??
    activeTree?.nodes[0] ??
    null;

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
            Side-Trees (Techniques &amp; Artifacts)
          </h2>
          <div className="dao-muted">
            Shared budget spent: {state.budget.side} · Unspent: {state.budget.unspent}
          </div>
        </div>
        <label className="dao-pill-toggle dao-pill-chip">
          <input
            type="checkbox"
            checked={payWithPill}
            onChange={(ev) => onTogglePill(ev.target.checked)}
          />
          Respec with tay_mach_dan
        </label>
      </div>

      {/* 2-column v1 layout: Left switcher rail | Right interactive node plate */}
      <div
        style={{
          flex: 1,
          minHeight: 0,
          display: "grid",
          gridTemplateColumns: "290px minmax(0, 1fr)",
          gap: 10,
        }}
      >
        {/* Left switcher rail */}
        <aside
          className="dao-card"
          style={{ display: "flex", flexDirection: "column", gap: 8, overflowY: "auto" }}
        >
          <div style={{ fontSize: 11, fontWeight: 700, color: "var(--ttd-brass-bright)", textTransform: "uppercase" }}>
            Active Held Trees ({state.side_trees.length})
          </div>

          {state.side_trees.length === 0 ? (
            <div className="dao-muted" style={{ fontStyle: "italic" }}>
              Equip a technique or artifact with a side-tree to allocate ranks.
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {state.side_trees.map((tree) => {
                const isSelected = activeTree?.tree_id === tree.tree_id;
                return (
                  <button
                    key={tree.tree_id}
                    type="button"
                    className={`dao-list-item ${isSelected ? "dao-list-item-active" : ""}`}
                    data-testid={`btn-sidetree-select-${tree.tree_id}`}
                    onClick={() => {
                      setSelectedTreeId(tree.tree_id);
                      setSelectedNodeId(tree.nodes[0]?.id ?? null);
                    }}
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
                        <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                          {tree.title}
                        </div>
                        <div className="dao-muted">
                          {tree.kind} · {tree.points_spent} pts ({tree.free_spent} free)
                        </div>
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          )}

          <div
            style={{
              paddingTop: 6,
              borderTop: "1px solid var(--ttd-brass-line)",
              display: "flex",
              flexDirection: "column",
              gap: 6,
            }}
          >
            <div style={{ fontSize: 11, fontWeight: 700, color: "var(--ttd-brass-bright)", textTransform: "uppercase" }}>
              Template Catalog ({filteredCatalog.length})
            </div>
            <UncontrolledTextInput
              type="search"
              className="ttd-input"
              placeholder="Filter templates..."
              ariaLabel="Filter side-tree templates"
              onDebouncedChange={(_raw, folded) => setFoldedQuery(folded)}
            />
            <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 280, overflowY: "auto" }}>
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
                          {tpl.kind} {tpl.element ? `· ${tpl.element}` : ""} · {tpl.nodeCount} nodes
                        </div>
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          </div>
        </aside>

        {/* Right interactive node plate & inspector */}
        <div
          className="dao-card"
          style={{
            position: "relative",
            overflow: "hidden",
            display: "flex",
            flexDirection: "column",
            gap: 10,
            padding: 14,
          }}
        >
          <img
            src={WATERMARK_BAGUA_URL}
            alt=""
            aria-hidden="true"
            style={{
              position: "absolute",
              right: -28,
              bottom: -28,
              width: 220,
              height: 220,
              objectFit: "contain",
              opacity: 0.08,
              pointerEvents: "none",
            }}
          />

          {activeTree !== null ? (
            <>
              <div className="dao-row" style={{ justifyContent: "space-between", position: "relative" }}>
                <div className="dao-row" style={{ gap: 10 }}>
                  <span className="ttd-kit-crest-socket" style={{ width: 44, height: 44 }}>
                    <img
                      src={resolveItemIcon(activeTree.tree_id, activeTree.kind)}
                      alt=""
                      aria-hidden="true"
                      width={26}
                      height={26}
                      style={{ objectFit: "contain" }}
                    />
                  </span>
                  <div>
                    <h3 className="dao-card-title" style={{ margin: 0 }}>{activeTree.title}</h3>
                    <div className="dao-muted">
                      {activeTree.kind} · {activeTree.points_spent} pts spent ({activeTree.free_spent} free)
                    </div>
                  </div>
                </div>
              </div>

              <img
                src="/assets/ui/ornaments/divider_brass_filigree.png"
                alt=""
                aria-hidden="true"
                style={{ width: "100%", height: 8, objectFit: "contain", opacity: 0.72, position: "relative" }}
              />

              {/* Connected ranked node grid */}
              <div
                style={{
                  position: "relative",
                  display: "grid",
                  gridTemplateColumns: "repeat(auto-fill, minmax(190px, 1fr))",
                  gap: 10,
                  overflowY: "auto",
                  padding: 4,
                  flex: 1,
                }}
              >
                {activeTree.nodes.map((nd, idx) => {
                  const isSel = activeNode?.id === nd.id;
                  const pct = nd.max_rank > 0 ? Math.min(100, (nd.rank / nd.max_rank) * 100) : 0;
                  return (
                    <button
                      key={nd.id}
                      type="button"
                      data-testid={`sidetree-node-${activeTree.tree_id}-${nd.id}`}
                      onClick={() => setSelectedNodeId(nd.id)}
                      style={{
                        display: "flex",
                        flexDirection: "column",
                        gap: 5,
                        padding: "8px 10px",
                        borderRadius: 4,
                        border: isSel
                          ? "2px solid var(--ttd-amber-wood)"
                          : nd.rank > 0
                            ? "1.5px solid var(--ttd-brass-bright)"
                            : "1px solid var(--ttd-brass-line)",
                        backgroundColor: isSel ? "var(--ttd-lacquer-hover)" : "var(--ttd-recess)",
                        color: "var(--ttd-gold-text)",
                        textAlign: "left",
                        cursor: "pointer",
                        fontFamily: "inherit",
                      }}
                    >
                      <div className="dao-row" style={{ justifyContent: "space-between", width: "100%" }}>
                        <span className="dao-muted">Tier {Math.floor(idx / 3) + 1}</span>
                        <span style={{ fontSize: 11, fontWeight: 700, color: nd.rank > 0 ? "var(--ttd-amber-wood)" : "var(--ttd-bone-muted)" }}>
                          {nd.rank}/{nd.max_rank}
                        </span>
                      </div>
                      <strong style={{ fontSize: 13 }}>{nd.name}</strong>
                      <div className="ttd-kit-bar-trough" style={{ height: 8, width: "100%" }}>
                        <div
                          style={{
                            width: `${pct}%`,
                            height: "100%",
                            backgroundColor: "var(--ttd-brass-bright)",
                            borderRadius: 2,
                          }}
                        />
                      </div>
                      <span className="dao-muted" style={{ lineHeight: 1.3 }}>{nd.desc}</span>
                    </button>
                  );
                })}
              </div>

              {/* High-contrast bottom node inspector */}
              {activeNode !== null && (
                <div
                  style={{
                    position: "relative",
                    padding: "10px 12px",
                    borderRadius: 4,
                    border: "1.5px solid var(--ttd-brass-bright)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 12,
                    flexWrap: "wrap",
                  }}
                  data-testid="sidetree-node-inspector"
                >
                  <div style={{ minWidth: 0, flex: 1 }}>
                    <strong style={{ color: "var(--ttd-amber-wood)", fontSize: 14 }}>
                      {activeNode.name} · Rank {activeNode.rank}/{activeNode.max_rank}
                    </strong>
                    <div className="dao-muted" style={{ marginTop: 2 }}>{activeNode.desc}</div>
                  </div>
                  <div className="dao-row">
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      data-testid="btn-sidetree-apply"
                      disabled={busy || activeNode.rank >= activeNode.max_rank || state.budget.unspent <= 0}
                      onClick={() => onApply(activeTree.tree_id, activeNode.id)}
                    >
                      + Allocate Rank
                    </button>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      data-testid="btn-sidetree-respec"
                      disabled={busy || activeNode.rank <= 0}
                      onClick={() => onUnallocate(activeTree.tree_id, activeNode.id)}
                    >
                      − Respec
                    </button>
                  </div>
                </div>
              )}
            </>
          ) : (
            <div style={{ position: "relative", display: "flex", flexDirection: "column", gap: 8 }}>
              <h3 className="dao-card-title">
                {activeTemplate !== null ? activeTemplate.title : "Side-Tree Preview"}
              </h3>
              {activeTemplate !== null ? (
                <>
                  <div className="dao-row" style={{ gap: 8 }}>
                    <img
                      src={resolveElementIcon(activeTemplate.element, useCb)}
                      alt=""
                      aria-hidden="true"
                      width={26}
                      height={26}
                      style={{ objectFit: "contain" }}
                    />
                    <span className="dao-muted">
                      {activeTemplate.kind} {activeTemplate.element ? `· ${activeTemplate.element}` : ""} · {activeTemplate.nodeCount} authored nodes
                    </span>
                  </div>
                  {activeTemplate.subtitle && <div>{activeTemplate.subtitle}</div>}
                </>
              ) : (
                <div className="dao-muted">
                  Select a side-tree or template from the left switcher to inspect its nodes.
                </div>
              )}
            </div>
          )}
        </div>
      </div>
    </section>
  );
}
