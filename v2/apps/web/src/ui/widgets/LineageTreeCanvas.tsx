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

import { useCallback, useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { hoverWindowTooltip, leaveWindowTooltip } from "../components/WindowTooltipPortal.js";
import { isImeComposingEvent } from "../input/input_guards.js";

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
  readonly nodeMinWidth?: number;
  readonly nodeMaxWidth?: number;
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
const MAX_VISIBLE_PER_ROW = 8;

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

function lineageText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return locale === PSEUDO_LOCALE ? pseudoTransform(en) : en;
}

function fallbackIconFor(node: LineageNode): string {
  if (!node.alive) return "/assets/icons/ui/badge_memorial_tablet.png";
  if (node.branch === "su_mon") {
    return node.generation === "parent" || node.generation === "grand"
      ? "/assets/icons/ui/tie_master.png"
      : "/assets/icons/ui/tie_disciple.png";
  }
  return "/assets/icons/ui/tie_kin.png";
}

function defaultPortraitFor(node: LineageNode): string {
  if (node.portraitUrl !== undefined && node.portraitUrl.length > 0) return node.portraitUrl;
  return fallbackIconFor(node);
}

/** Interactive Blood & Master-Disciple lineage tree with pan/zoom, wheel zoom, keyboard pan, and tooltips. */
export function LineageTreeCanvas({
  nodes,
  edges = [],
  locale = "en",
  height = 320,
  nodeMinWidth,
  nodeMaxWidth,
  onSelectPerson,
}: LineageTreeCanvasProps) {
  const cardW = useMemo(() => {
    const minW = Math.max(CARD_W, nodeMinWidth ?? CARD_W);
    const maxW = nodeMaxWidth !== undefined ? Math.max(minW, nodeMaxWidth) : Math.max(minW, 220);
    const longestNameLen = nodes.reduce((acc, n) => Math.max(acc, n.name.length), 0);
    const needed = longestNameLen > 0 ? Math.ceil(64 + longestNameLen * 8.2) : CARD_W;
    return Math.max(minW, Math.min(maxW, needed));
  }, [nodeMaxWidth, nodeMinWidth, nodes]);
  const viewportRef = useRef<HTMLDivElement | null>(null);
  const [filter, setFilter] = useState<LineageFilterMode>("all");
  const [zoom, setZoom] = useState(1);
  const [pan, setPan] = useState<{ x: number; y: number }>({ x: 0, y: 0 });
  const [expandedGens, setExpandedGens] = useState<ReadonlySet<LineageGeneration>>(() => new Set());
  const [failedPortraits, setFailedPortraits] = useState<ReadonlySet<string>>(() => new Set());
  const dragRef = useRef<{ startX: number; startY: number; origX: number; origY: number } | null>(null);
  const subjectId = useMemo(
    () => nodes.find((n) => n.isSubject)?.id ?? nodes[0]?.id ?? "",
    [nodes],
  );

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
    const overflowBadges: Array<{ readonly gen: LineageGeneration; readonly x: number; readonly y: number; readonly count: number }> = [];
    const rowSlices = new Map<LineageGeneration, LineageNode[]>();
    let maxRowWidth = 360;
    for (const gen of activeGens) {
      const all = byGen.get(gen) ?? [];
      const expanded = expandedGens.has(gen);
      let shown = all;
      if (!expanded && all.length > MAX_VISIBLE_PER_ROW) {
        const subjectIdx = all.findIndex((n) => n.isSubject);
        shown = all.slice(0, MAX_VISIBLE_PER_ROW);
        if (subjectIdx >= MAX_VISIBLE_PER_ROW) {
          shown[MAX_VISIBLE_PER_ROW - 1] = all[subjectIdx]!;
        }
      }
      rowSlices.set(gen, shown);
      const extraSlots = !expanded && all.length > shown.length ? 1 : 0;
      const rw = (shown.length + extraSlots) * cardW + Math.max(0, shown.length + extraSlots - 1) * COL_GAP + 48;
      if (rw > maxRowWidth) maxRowWidth = rw;
    }

    const positions = new Map<string, { x: number; y: number; node: LineageNode }>();
    const totalH = Math.max(200, activeGens.length * ROW_STRIDE + 32);

    activeGens.forEach((gen, rowIdx) => {
      const all = byGen.get(gen) ?? [];
      const rowNodes = rowSlices.get(gen) ?? [];
      const hiddenCount = Math.max(0, all.length - rowNodes.length);
      const slotCount = rowNodes.length + (hiddenCount > 0 ? 1 : 0);
      const rw = slotCount * cardW + Math.max(0, slotCount - 1) * COL_GAP;
      const xStart = (maxRowWidth - rw) * 0.5;
      const yTop = 20 + rowIdx * ROW_STRIDE;
      rowNodes.forEach((node, colIdx) => {
        positions.set(node.id, {
          x: xStart + colIdx * (cardW + COL_GAP),
          y: yTop,
          node,
        });
      });
      if (hiddenCount > 0) {
        overflowBadges.push({
          gen,
          x: xStart + rowNodes.length * (cardW + COL_GAP),
          y: yTop,
          count: hiddenCount,
        });
      }
    });

    const visibleEdges = edges.filter((e) => {
      if (filter !== "all" && e.branch !== filter) return false;
      return positions.has(e.fromId) && positions.has(e.toId);
    });

    return { width: maxRowWidth, height: totalH, positions, visibleEdges, overflowBadges };
  }, [cardW, edges, expandedGens, filter, filteredNodes]);

  // Keep latest layout readable by the reset effect without re-centering on filter/expand toggles.
  const layoutRef = useRef(layout);
  useEffect(() => {
    layoutRef.current = layout;
  }, [layout]);

  const centerOnSubject = useCallback((): void => {
    const currentLayout = layoutRef.current;
    setZoom(1);
    const vpW = viewportRef.current?.clientWidth || 420;
    const vpH = viewportRef.current?.clientHeight || height;
    const subjPos = currentLayout.positions.get(subjectId);
    if (subjPos !== undefined) {
      const cx = vpW * 0.5 - (subjPos.x + cardW * 0.5);
      const cy = vpH * 0.5 - (subjPos.y + CARD_H * 0.5);
      const maxPanX = currentLayout.width * 0.75;
      const maxPanY = currentLayout.height * 0.75;
      setPan({
        x: Math.max(-maxPanX, Math.min(maxPanX, cx)),
        y: Math.max(-maxPanY, Math.min(maxPanY, cy)),
      });
    } else {
      setPan({ x: 0, y: 0 });
    }
  }, [cardW, height, subjectId]);

  // Center initial pan on subject node and reset pan/zoom on character switch (`RC508-P2-17`).
  useEffect(() => {
    setExpandedGens(new Set());
    setFailedPortraits(new Set());
    centerOnSubject();
  }, [centerOnSubject]);

  // Native non-passive wheel listener so `preventDefault()` stops outer scroll without console errors (`RC608-P2-09`).
  useEffect(() => {
    const vp = viewportRef.current;
    if (vp === null) return undefined;
    const onWheel = (ev: WheelEvent): void => {
      ev.preventDefault();
      const delta = ev.deltaY < 0 ? 0.12 : -0.12;
      setZoom((z) => Math.max(0.55, Math.min(1.6, Number((z + delta).toFixed(2)))));
    };
    vp.addEventListener("wheel", onWheel, { passive: false });
    return () => vp.removeEventListener("wheel", onWheel);
  }, []);

  return (
    <div style={WRAP_STYLE} data-testid="lineage-tree-canvas">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", flexWrap: "wrap", gap: 6 }}>
        <div style={{ display: "flex", gap: 4 }}>
          {(
            [
              ["all", lineageText(locale, "All", "Tất cả", "全部")],
              ["blood", lineageText(locale, "Blood", "Huyết mạch", "血脉")],
              ["su_mon", lineageText(locale, "Master-Disciple", "Sư môn", "师门")],
            ] as const
          ).map(([id, label]) => (
            <button
              key={id}
              type="button"
              aria-pressed={filter === id}
              style={filter === id ? CTRL_BTN_ACTIVE_STYLE : CTRL_BTN_STYLE}
              onClick={() => setFilter(id)}
              data-testid={`lineage-filter-${id}`}
            >
              {label}
            </button>
          ))}
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
          <button
            type="button"
            style={CTRL_BTN_STYLE}
            aria-label={lineageText(locale, "Zoom out", "Thu nhỏ", "缩小")}
            onClick={() => setZoom((z) => Math.max(0.55, Number((z - 0.15).toFixed(2))))}
          >
            −
          </button>
          <span style={{ fontSize: "var(--ttd-text-xs)", minWidth: 38, textAlign: "center" }}>
            {Math.round(zoom * 100)}%
          </span>
          <button
            type="button"
            style={CTRL_BTN_STYLE}
            aria-label={lineageText(locale, "Zoom in", "Phóng to", "放大")}
            onClick={() => setZoom((z) => Math.min(1.6, Number((z + 0.15).toFixed(2))))}
          >
            +
          </button>
          <button
            type="button"
            style={CTRL_BTN_STYLE}
            onClick={centerOnSubject}
          >
            {lineageText(locale, "Reset", "Đặt lại", "重置")}
          </button>
        </div>
      </div>

      <div
        ref={viewportRef}
        tabIndex={0}
        aria-label={lineageText(locale, "Lineage tree viewport (use arrow keys to pan, wheel to zoom)", "Khung gia phả (phím mũi tên để kéo, cuộn để thu phóng)", "谱系视图（方向键平移，滚轮缩放）")}
        style={{
          position: "relative",
          height,
          overflow: "hidden",
          borderRadius: 4,
          backgroundColor: "var(--ttd-parchment-base)",
          border: "1px solid var(--ttd-parchment-border)",
          cursor: "grab",
        }}
        onKeyDown={(ev) => {
          if (isImeComposingEvent(ev.nativeEvent)) return;
          const step = 48;
          const clampScale = Math.max(1, zoom);
          const maxPanX = layout.width * 0.75 * clampScale;
          const maxPanY = layout.height * 0.75 * clampScale;
          if (ev.key === "ArrowLeft") {
            ev.preventDefault();
            setPan((p) => ({ ...p, x: Math.min(maxPanX, p.x + step) }));
          } else if (ev.key === "ArrowRight") {
            ev.preventDefault();
            setPan((p) => ({ ...p, x: Math.max(-maxPanX, p.x - step) }));
          } else if (ev.key === "ArrowUp") {
            ev.preventDefault();
            setPan((p) => ({ ...p, y: Math.min(maxPanY, p.y + step) }));
          } else if (ev.key === "ArrowDown") {
            ev.preventDefault();
            setPan((p) => ({ ...p, y: Math.max(-maxPanY, p.y - step) }));
          } else if (ev.key === "+" || ev.key === "=") {
            ev.preventDefault();
            setZoom((z) => Math.min(1.6, Number((z + 0.15).toFixed(2))));
          } else if (ev.key === "-") {
            ev.preventDefault();
            setZoom((z) => Math.max(0.55, Number((z - 0.15).toFixed(2))));
          }
        }}
        onPointerDown={(ev) => {
          if ((ev.target as HTMLElement).closest("button")) return;
          ev.currentTarget.setPointerCapture?.(ev.pointerId);
          dragRef.current = { startX: ev.clientX, startY: ev.clientY, origX: pan.x, origY: pan.y };
        }}
        onPointerMove={(ev) => {
          if (dragRef.current === null) return;
          const clampScale = Math.max(1, zoom);
          const maxPanX = layout.width * 0.75 * clampScale;
          const maxPanY = layout.height * 0.75 * clampScale;
          const nextX = Math.max(-maxPanX, Math.min(maxPanX, dragRef.current.origX + (ev.clientX - dragRef.current.startX)));
          const nextY = Math.max(-maxPanY, Math.min(maxPanY, dragRef.current.origY + (ev.clientY - dragRef.current.startY)));
          setPan({ x: nextX, y: nextY });
        }}
        onPointerUp={(ev) => {
          ev.currentTarget.releasePointerCapture?.(ev.pointerId);
          dragRef.current = null;
        }}
        onPointerCancel={(ev) => {
          ev.currentTarget.releasePointerCapture?.(ev.pointerId);
          dragRef.current = null;
        }}
      >
        {filteredNodes.length === 0 ? (
          <div style={{ padding: 20, textAlign: "center", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {lineageText(locale, "No lineage entries recorded.", "Chưa có dữ liệu gia phả.", "暂无谱系记录。")}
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
                const x1 = a.x + cardW * 0.5;
                const y1 = a.y + CARD_H;
                const x2 = b.x + cardW * 0.5;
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
              const openNodeTooltip = (el: HTMLElement): void => {
                const rect = el.getBoundingClientRect();
                hoverWindowTooltip(node.id, rect.right, rect.top, {
                  key: node.id,
                  title: node.name,
                  subtitle: `${node.roleLabel}${node.realmLabel ? ` · ${node.realmLabel}` : ""}`,
                  body_markup: node.alive
                    ? lineageText(locale, "Living", "Còn sống", "在世")
                    : lineageText(locale, "Deceased", "Đã mất", "已故"),
                  breakdown: null,
                  wiki_slug: null,
                });
              };
              return (
                <button
                  key={node.id}
                  type="button"
                  data-testid={`lineage-node-${node.id}`}
                  onClick={() => onSelectPerson(node.id)}
                  onMouseEnter={(ev) => openNodeTooltip(ev.currentTarget)}
                  onMouseLeave={leaveWindowTooltip}
                  onFocus={(ev) => openNodeTooltip(ev.currentTarget)}
                  onBlur={leaveWindowTooltip}
                  aria-label={`${node.name} — ${node.roleLabel}${node.realmLabel ? ` (${node.realmLabel})` : ""}`}
                  style={{
                    position: "absolute",
                    left: x,
                    top: y,
                    width: cardW,
                    minWidth: nodeMinWidth,
                    maxWidth: nodeMaxWidth,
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
                    {(() => {
                      const resolvedUrl = defaultPortraitFor(node);
                      return (
                        <img
                          src={failedPortraits.has(resolvedUrl) ? fallbackIconFor(node) : resolvedUrl}
                          alt=""
                          width={34}
                          height={34}
                          onError={() => {
                            setFailedPortraits((prev) => {
                              if (prev.has(resolvedUrl)) return prev;
                              const next = new Set(prev);
                              next.add(resolvedUrl);
                              return next;
                            });
                          }}
                          style={{
                            objectFit: "cover",
                            borderRadius: "50%",
                            border: `2px solid ${realmRing}`,
                            display: "block",
                            filter: node.alive ? "none" : "grayscale(0.75)",
                          }}
                        />
                      );
                    })()}
                    {!node.alive && Boolean(node.portraitUrl && node.portraitUrl.length > 0) && (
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
            {layout.overflowBadges.map((badge) => (
              <button
                key={`overflow-${badge.gen}`}
                type="button"
                data-testid={`lineage-overflow-${badge.gen}`}
                onClick={() => {
                  setExpandedGens((prev) => {
                    const next = new Set(prev);
                    next.add(badge.gen);
                    return next;
                  });
                }}
                style={{
                  position: "absolute",
                  left: badge.x,
                  top: badge.y,
                  width: cardW,
                  height: CARD_H,
                  borderRadius: 4,
                  border: "1.5px dashed var(--ttd-sepia-line)",
                  backgroundColor: "var(--ttd-parchment-tab)",
                  color: "var(--ttd-ink-gilt)",
                  fontWeight: 700,
                  cursor: "pointer",
                }}
              >
                +{badge.count} {lineageText(locale, "more", "nữa", "更多")}
              </button>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
