/**
 * Interactive 3-generation Blood & Master-Disciple (*Sư Môn*) Lineage Tree widget
 * ported from v1 `src/ui/widgets/lineage_tree_canvas.gd` (for `Character` & `Succession`).
 *
 * Features:
 * - Painted portrait medallions with realm-tier ring tints & memorial tablet pip for deceased.
 * - Filter tabs: `All` / `Blood` / `Master-Disciple`.
 * - Smooth drag pan + zoom (`-` / `+` / reset) controls.
 * - Solid blood edges vs dashed *Sư Môn* edges drawn cleanly in SVG behind clickable node cards.
 * - Zero raw `#hex` literals (uses `rosewood.css` custom properties exclusively).
 */

import { useMemo, useRef, useState, type CSSProperties } from "react";

export type LineageFilterMode = "all" | "blood" | "su_mon";
export type LineageBranch = "blood" | "su_mon" | "subject";
export type LineageGeneration = "grand" | "parent" | "self" | "child" | "grandchild";

export interface LineageNode {
  readonly id: string;
  readonly name: string;
  readonly roleLabel: string;
  readonly realmIndex: number;
  readonly realmLabel?: string;
  readonly alive: boolean;
  readonly branch: LineageBranch;
  readonly generation: LineageGeneration;
  readonly portraitUrl?: string;
  readonly isSubject?: boolean;
}

export interface LineageEdge {
  readonly fromId: string;
  readonly toId: string;
  readonly branch: "blood" | "su_mon";
}

export interface LineageTreeCanvasProps {
  readonly nodes: readonly LineageNode[];
  readonly edges?: readonly LineageEdge[];
  readonly locale?: string;
  readonly height?: number;
  readonly onSelectPerson: (personId: string) => void;
}

const REALM_RING_VARS: readonly string[] = [
  "var(--ttd-sepia-line)",
  "var(--ttd-delta-pos)",
  "var(--ttd-brass-bright)",
  "var(--ttd-rarity-3)",
  "var(--ttd-crimson-lacquer)",
];

const GENERATION_ORDER: readonly LineageGeneration[] = ["grand", "parent", "self", "child", "grandchild"];

const CARD_W = 132;
const CARD_H = 62;
const COL_GAP = 16;
const ROW_STRIDE = 92;

const WRAP_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: 10,
  borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-card)",
  border: "1px solid var(--ttd-sepia-line)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
};

const CTRL_BTN_STYLE: CSSProperties = {
  padding: "3px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
};

const CTRL_BTN_ACTIVE_STYLE: CSSProperties = {
  ...CTRL_BTN_STYLE,
  backgroundColor: "var(--ttd-tab-active-bg)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-tab-active-fg)",
};

function defaultPortraitFor(node: LineageNode): string {
  if (!node.alive) return "/assets/icons/ui/badge_memorial_tablet.png";
  if (node.portraitUrl !== undefined && node.portraitUrl.length > 0) return node.portraitUrl;
  if (node.branch === "su_mon") {
    return node.generation === "parent" || node.generation === "grand"
      ? "/assets/icons/ui/tie_master.png"
      : "/assets/icons/ui/tie_disciple.png";
  }
  return "/assets/icons/ui/tie_kin.png";
}

/** Interactive Blood & Master-Disciple lineage tree with pan/zoom and click-to-inspect. */
export function LineageTreeCanvas({
  nodes,
  edges = [],
  locale = "en",
  height = 320,
  onSelectPerson,
}: LineageTreeCanvasProps) {
  const [filter, setFilter] = useState<LineageFilterMode>("all");
  const [zoom, setZoom] = useState(1);
  const [pan, setPan] = useState<{ x: number; y: number }>({ x: 0, y: 0 });
  const dragRef = useRef<{ startX: number; startY: number; origX: number; origY: number } | null>(null);

  const filteredNodes = useMemo(
    () =>
      nodes.filter((n) => {
        if (filter === "all" || n.isSubject || n.branch === "subject") return true;
        return n.branch === filter;
      }),
    [filter, nodes],
  );

  const layout = useMemo(() => {
    const byGen = new Map<LineageGeneration, LineageNode[]>();
    for (const gen of GENERATION_ORDER) byGen.set(gen, []);
    for (const node of filteredNodes) {
      byGen.get(node.generation)?.push(node);
    }

    const activeGens = GENERATION_ORDER.filter((g) => (byGen.get(g)?.length ?? 0) > 0);
    let maxRowWidth = 360;
    for (const gen of activeGens) {
      const len = byGen.get(gen)?.length ?? 0;
      const rw = len * CARD_W + Math.max(0, len - 1) * COL_GAP + 48;
      if (rw > maxRowWidth) maxRowWidth = rw;
    }

    const positions = new Map<string, { x: number; y: number; node: LineageNode }>();
    const totalH = Math.max(200, activeGens.length * ROW_STRIDE + 32);

    activeGens.forEach((gen, rowIdx) => {
      const rowNodes = byGen.get(gen) ?? [];
      const rw = rowNodes.length * CARD_W + Math.max(0, rowNodes.length - 1) * COL_GAP;
      const xStart = (maxRowWidth - rw) * 0.5;
      const yTop = 20 + rowIdx * ROW_STRIDE;
      rowNodes.forEach((node, colIdx) => {
        positions.set(node.id, {
          x: xStart + colIdx * (CARD_W + COL_GAP),
          y: yTop,
          node,
        });
      });
    });

    const visibleEdges = edges.filter((e) => {
      if (filter !== "all" && e.branch !== filter) return false;
      return positions.has(e.fromId) && positions.has(e.toId);
    });

    return { width: maxRowWidth, height: totalH, positions, visibleEdges };
  }, [edges, filter, filteredNodes]);

  return (
    <div style={WRAP_STYLE} data-testid="lineage-tree-canvas">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", flexWrap: "wrap", gap: 6 }}>
        <div style={{ display: "flex", gap: 4 }}>
          {(
            [
              ["all", locale === "vi" ? "Tất cả" : "All"],
              ["blood", locale === "vi" ? "Huyết mạch" : "Blood"],
              ["su_mon", locale === "vi" ? "Sư môn" : "Master-Disciple"],
            ] as const
          ).map(([id, label]) => (
            <button
              key={id}
              type="button"
              style={filter === id ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE}
              onClick={() => setFilter(id)}
              data-testid={`lineage-filter-${id}`}
            >
              {label}
            </button>
          ))}
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
          <button type="button" style={CTRL_BTN_STYLE} onClick={() => setZoom((z) => Math.max(0.55, Number((z - 0.15).toFixed(2))))}>
            −
          </button>
          <span style={{ fontSize: "var(--ttd-text-xs)", minWidth: 38, textAlign: "center" }}>
            {Math.round(zoom * 100)}%
          </span>
          <button type="button" style={CTRL_BTN_STYLE} onClick={() => setZoom((z) => Math.min(1.6, Number((z + 0.15).toFixed(2))))}>
            +
          </button>
          <button
            type="button"
            style={CTRL_BTN_STYLE}
            onClick={() => {
              setZoom(1);
              setPan({ x: 0, y: 0 });
            }}
          >
            {locale === "vi" ? "Đặt lại" : "Reset"}
          </button>
        </div>
      </div>

      <div
        style={{
          position: "relative",
          height,
          overflow: "hidden",
          borderRadius: 4,
          backgroundColor: "var(--ttd-parchment-base)",
          border: "1px solid var(--ttd-parchment-border)",
          cursor: "grab",
        }}
        onPointerDown={(ev) => {
          if ((ev.target as HTMLElement).closest("button")) return;
          dragRef.current = { startX: ev.clientX, startY: ev.clientY, origX: pan.x, origY: pan.y };
        }}
        onPointerMove={(ev) => {
          if (dragRef.current === null) return;
          setPan({
            x: dragRef.current.origX + (ev.clientX - dragRef.current.startX),
            y: dragRef.current.origY + (ev.clientY - dragRef.current.startY),
          });
        }}
        onPointerUp={() => {
          dragRef.current = null;
        }}
        onPointerLeave={() => {
          dragRef.current = null;
        }}
      >
        {filteredNodes.length === 0 ? (
          <div style={{ padding: 20, textAlign: "center", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {locale === "vi" ? "Chưa có dữ liệu gia phả." : "No lineage entries recorded."}
          </div>
        ) : (
          <div
            style={{
              position: "relative",
              width: layout.width,
              height: layout.height,
              transformOrigin: "top left",
              transform: `translate(${pan.x}px, ${pan.y}px) scale(${zoom})`,
            }}
          >
            <svg
              width={layout.width}
              height={layout.height}
              style={{ position: "absolute", inset: 0, pointerEvents: "none" }}
              aria-hidden="true"
            >
              {layout.visibleEdges.map((edge, idx) => {
                const a = layout.positions.get(edge.fromId);
                const b = layout.positions.get(edge.toId);
                if (!a || !b) return null;
                const x1 = a.x + CARD_W * 0.5;
                const y1 = a.y + CARD_H;
                const x2 = b.x + CARD_W * 0.5;
                const y2 = b.y;
                const midY = (y1 + y2) * 0.5;
                const isSuMon = edge.branch === "su_mon";
                return (
                  <path
                    key={`${edge.fromId}-${edge.toId}-${idx}`}
                    d={`M ${x1} ${y1} C ${x1} ${midY}, ${x2} ${midY}, ${x2} ${y2}`}
                    fill="none"
                    stroke={isSuMon ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)"}
                    strokeWidth={isSuMon ? 1.6 : 1.9}
                    strokeDasharray={isSuMon ? "5 4" : undefined}
                  />
                );
              })}
            </svg>

            {Array.from(layout.positions.values()).map(({ x, y, node }) => {
              const realmRing = REALM_RING_VARS[Math.max(0, Math.min(4, node.realmIndex))] ?? "var(--ttd-sepia-line)";
              const bg = node.isSubject
                ? "var(--ttd-parchment-light)"
                : node.alive
                  ? "var(--ttd-parchment-base)"
                  : "var(--ttd-parchment-recess)";
              return (
                <button
                  key={node.id}
                  type="button"
                  data-testid={`lineage-node-${node.id}`}
                  onClick={() => onSelectPerson(node.id)}
                  title={`${node.name} — ${node.roleLabel}${node.realmLabel ? ` (${node.realmLabel})` : ""}`}
                  style={{
                    position: "absolute",
                    left: x,
                    top: y,
                    width: CARD_W,
                    height: CARD_H,
                    display: "flex",
                    alignItems: "center",
                    gap: 7,
                    padding: "5px 7px",
                    borderRadius: 4,
                    backgroundColor: bg,
                    border: `${node.isSubject ? 2 : 1.5}px solid ${node.alive ? realmRing : "var(--ttd-ink-muted)"}`,
                    boxShadow: "0 2px 6px var(--ttd-shadow)",
                    color: "var(--ttd-ink-dark)",
                    textAlign: "left",
                    cursor: "pointer",
                  }}
                >
                  <div style={{ position: "relative", flexShrink: 0 }}>
                    <img
                      src={defaultPortraitFor(node)}
                      alt=""
                      width={34}
                      height={34}
                      style={{
                        objectFit: "cover",
                        borderRadius: "50%",
                        border: `2px solid ${realmRing}`,
                        display: "block",
                        filter: node.alive ? "none" : "grayscale(0.75)",
                      }}
                    />
                    {!node.alive && (
                      <img
                        src="/assets/icons/ui/badge_memorial_tablet.png"
                        alt=""
                        width={13}
                        height={13}
                        style={{ position: "absolute", right: -2, bottom: -2 }}
                      />
                    )}
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontSize: "var(--ttd-text-caption)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {node.name}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {node.roleLabel}
                    </div>
                    {node.realmLabel !== undefined && (
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {node.realmLabel}
                      </div>
                    )}
                  </div>
                </button>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
