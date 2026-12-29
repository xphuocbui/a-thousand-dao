/**
 * Interactive 5-generation Blood & Master-Disciple (*Sư Môn*) Lineage Tree widget
 * ported from v1 `src/ui/widgets/lineage_tree_canvas.gd` (for `Character` & `Succession`).
 *
 * Parity features:
 * - Generation row bands + subtle gilt band labels (`Grandparents & Grandmasters` .. `Grandchildren & Granddisciples`).
 * - Painted portrait medallions with realm-tier ring tints, a relation pip (kin, master, disciple,
 *   Dao companion, sworn sibling) and a memorial tablet with a "Deceased" line on the fallen.
 * - `sectName` displayed in hover/focus tooltips.
 * - Filter tabs (`All` / `Blood` / `Master-Disciple`) supporting controlled or uncontrolled mode.
 * - Drag pan (from cards too), Ctrl/Cmd + wheel zoom about the cursor, keyboard pan/zoom, Fit and Centre.
 *   A plain wheel is left alone so the window behind keeps scrolling.
 * - Zero raw `#hex`/`rgb`/`hsl` literals, zero raw `checkmarks`.
 */

import { useCallback, useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import { hoverWindowTooltip, leaveWindowTooltip } from "../components/WindowTooltipPortal.js";
import { isImeComposingEvent } from "../input/input_guards.js";
import {
  CARD_H,
  ROW_STRIDE,
  centerLineageViewOn,
  clampLineageView,
  computeLineageLayout,
  lineageRowCap,
  fallbackIconFor,
  fitLineageView,
  initialLineageView,
  lineageCardWidth,
  lineageEdgePath,
  lineageText,
  relationKindOf,
  relationLabelOf,
  relationPipFor,
  revealLineageCard,
  zoomLineageViewAt,
  type LineageEdge,
  type LineageFilterMode,
  type LineageGeneration,
  type LineageNode,
  type LineageRelationKind,
  type LineageView,
} from "./LineageTreeCanvasModel.js";

export type {
  LineageBranch,
  LineageEdge,
  LineageFilterMode,
  LineageGeneration,
  LineageNode,
} from "./LineageTreeCanvasModel.js";

export interface LineageTreeCanvasProps {
  readonly nodes: readonly LineageNode[];
  readonly edges?: readonly LineageEdge[];
  readonly locale?: string;
  readonly height?: number;
  readonly nodeMinWidth?: number;
  readonly nodeMaxWidth?: number;
  readonly filterMode?: LineageFilterMode;
  readonly onFilterModeChange?: (mode: LineageFilterMode) => void;
  readonly hideFilterBar?: boolean;
  readonly onSelectPerson: (personId: string) => void;
}

const REALM_RING_VARS: readonly string[] = [
  "var(--ttd-sepia-line)",
  "var(--ttd-delta-pos)",
  "var(--ttd-brass-bright)",
  "var(--ttd-rarity-3)",
  "var(--ttd-crimson-lacquer)",
];

const EDGE_STYLES: Readonly<Record<LineageRelationKind, { readonly stroke: string; readonly width: number; readonly dash?: string }>> = {
  subject: { stroke: "var(--ttd-ink-dark)", width: 1.9 },
  kin: { stroke: "var(--ttd-ink-dark)", width: 1.9 },
  spouse: { stroke: "var(--ttd-crimson-lacquer)", width: 2.2 },
  sworn: { stroke: "var(--ttd-jade)", width: 2, dash: "2 4" },
  master: { stroke: "var(--ttd-ink-gilt)", width: 1.6, dash: "5 4" },
  disciple: { stroke: "var(--ttd-ink-gilt)", width: 1.6, dash: "5 4" },
};

const NO_EDGES: readonly LineageEdge[] = [];
const DRAG_THRESHOLD_PX = 4;
const ZOOM_STEP = 0.15;
const KEY_PAN_STEP = 48;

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

const CARD_LINE_STYLE: CSSProperties = { overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" };

interface LineageCardProps {
  readonly node: LineageNode;
  readonly x: number;
  readonly y: number;
  readonly cardW: number;
  readonly minWidth: number | undefined;
  readonly maxWidth: number | undefined;
  readonly locale: string;
  readonly portraitFailed: boolean;
  readonly onPortraitError: (nodeId: string) => void;
  readonly onKeyboardFocus: (nodeId: string) => void;
  readonly onSelect: (personId: string) => void;
}

function LineageCard({ node, x, y, cardW, minWidth, maxWidth, locale, portraitFailed, onPortraitError, onKeyboardFocus, onSelect }: LineageCardProps) {
  const realmRing = REALM_RING_VARS[Math.max(0, Math.min(4, node.realmIndex))] ?? "var(--ttd-sepia-line)";
  const pipUrl = relationPipFor(node);
  const roleText = relationLabelOf(node, locale);
  const deceased = lineageText(locale, "Deceased", "Đã mất", "已故");
  const portraitUrl = node.portraitUrl !== undefined && node.portraitUrl.length > 0 ? node.portraitUrl : fallbackIconFor(node);
  const sect = node.sectName?.trim() ?? "";
  const openTooltip = (el: HTMLElement): void => {
    const rect = el.getBoundingClientRect();
    hoverWindowTooltip(node.id, rect.right, rect.top, {
      key: node.id,
      title: node.name,
      subtitle: `${roleText}${node.realmLabel ? ` · ${node.realmLabel}` : ""}`,
      body_markup: `${node.alive ? lineageText(locale, "Living", "Còn sống", "在世") : deceased}${sect.length > 0 ? ` · ${sect}` : ""}`,
      breakdown: null,
      wiki_slug: null,
    });
  };
  return (
    <button
      type="button"
      data-testid={`lineage-node-${node.id}`}
      data-sect={node.sectName ?? ""}
      data-relation={relationKindOf(node)}
      data-alive={node.alive ? "true" : "false"}
      onClick={() => onSelect(node.id)}
      onMouseEnter={(ev) => openTooltip(ev.currentTarget)}
      onMouseLeave={leaveWindowTooltip}
      onFocus={(ev) => {
        if (ev.currentTarget.matches(":focus-visible")) onKeyboardFocus(node.id);
        openTooltip(ev.currentTarget);
      }}
      onBlur={leaveWindowTooltip}
      aria-label={`${node.name} — ${roleText}${node.realmLabel ? ` (${node.realmLabel})` : ""}${sect.length > 0 ? ` · ${sect}` : ""}${node.alive ? "" : ` · ${deceased}`}`}
      style={{
        position: "absolute",
        left: x,
        top: y,
        width: cardW,
        minWidth,
        maxWidth,
        height: CARD_H,
        display: "flex",
        alignItems: "center",
        gap: 7,
        padding: "5px 7px",
        borderRadius: 4,
        backgroundColor: node.isSubject ? "var(--ttd-parchment-light)" : node.alive ? "var(--ttd-parchment-base)" : "var(--ttd-parchment-recess)",
        border: `${node.isSubject ? 2 : 1.5}px ${node.alive ? "solid" : "dashed"} ${node.alive ? realmRing : "var(--ttd-ink-muted)"}`,
        boxShadow: "0 2px 6px var(--ttd-shadow)",
        color: "var(--ttd-ink-dark)",
        fontFamily: "inherit",
        textAlign: "left",
        cursor: "pointer",
      }}
    >
      <div style={{ position: "relative", flexShrink: 0 }}>
        <img
          src={portraitFailed ? fallbackIconFor(node) : portraitUrl}
          alt=""
          width={34}
          height={34}
          draggable={false}
          onError={() => onPortraitError(node.id)}
          style={{ objectFit: "cover", borderRadius: "50%", border: `2px solid ${realmRing}`, display: "block", filter: node.alive ? "none" : "grayscale(0.85)" }}
        />
        {!node.alive && (
          <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={14} height={14} draggable={false} data-testid={`lineage-deceased-${node.id}`} style={{ position: "absolute", left: -4, top: -3 }} />
        )}
        {pipUrl !== null && (
          <img src={pipUrl} alt="" width={14} height={14} draggable={false} data-testid={`lineage-pip-${node.id}`} style={{ position: "absolute", right: -4, bottom: -3 }} />
        )}
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ ...CARD_LINE_STYLE, fontSize: "var(--ttd-text-caption)", fontWeight: 700, color: node.alive ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>{node.name}</div>
        <div style={{ ...CARD_LINE_STYLE, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{roleText}</div>
        {(node.realmLabel !== undefined || !node.alive) && (
          <div style={{ ...CARD_LINE_STYLE, fontSize: "var(--ttd-text-xs)", color: node.alive ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-muted)" }}>
            {node.alive ? node.realmLabel : `${deceased}${node.realmLabel !== undefined ? ` · ${node.realmLabel}` : ""}`}
          </div>
        )}
      </div>
    </button>
  );
}

/** Interactive Blood & Master-Disciple lineage tree with generation bands, micro-pips, pan/zoom & tooltips. */
export function LineageTreeCanvas({
  nodes,
  edges = NO_EDGES,
  locale = "en",
  height = 320,
  nodeMinWidth,
  nodeMaxWidth,
  filterMode,
  onFilterModeChange,
  hideFilterBar = false,
  onSelectPerson,
}: LineageTreeCanvasProps) {
  const cardW = useMemo(() => lineageCardWidth(nodes, nodeMinWidth, nodeMaxWidth), [nodeMaxWidth, nodeMinWidth, nodes]);
  const viewportRef = useRef<HTMLDivElement | null>(null);
  const [internalFilter, setInternalFilter] = useState<LineageFilterMode>("all");
  const filter = filterMode ?? internalFilter;
  const setFilter = (next: LineageFilterMode): void => {
    if (onFilterModeChange !== undefined) onFilterModeChange(next);
    else setInternalFilter(next);
  };
  const [view, setView] = useState<LineageView>({ zoom: 1, x: 0, y: 0 });
  const [rowCap, setRowCap] = useState<number | null>(null);
  const [gliding, setGliding] = useState(false);
  const [dragging, setDragging] = useState(false);
  const [expandedGens, setExpandedGens] = useState<ReadonlySet<LineageGeneration>>(() => new Set());
  const [failedPortraits, setFailedPortraits] = useState<ReadonlySet<string>>(() => new Set());
  const dragRef = useRef<{ readonly startX: number; readonly startY: number; readonly origX: number; readonly origY: number; moved: boolean } | null>(null);
  const suppressClickRef = useRef(false);
  const suppressResetRef = useRef<number | undefined>(undefined);
  const userMovedRef = useRef(false);
  const subjectId = useMemo(() => nodes.find((n) => n.isSubject)?.id ?? nodes[0]?.id ?? "", [nodes]);

  const layout = useMemo(
    () => computeLineageLayout({ nodes, edges, filter, cardW, expandedGens, locale, ...(rowCap !== null ? { rowCap } : {}) }),
    [cardW, edges, expandedGens, filter, locale, nodes, rowCap],
  );
  const relatedCount = layout.positions.size - (layout.positions.has(subjectId) ? 1 : 0);
  // A lone subject needs one row, not a full-height empty canvas.
  const viewportHeight = nodes.length <= 1 ? Math.min(height, ROW_STRIDE + 14) : height;

  const layoutRef = useRef(layout);
  layoutRef.current = layout;
  const viewportSize = useCallback(
    () => ({ width: viewportRef.current?.clientWidth || 420, height: viewportRef.current?.clientHeight || viewportHeight }),
    [viewportHeight],
  );
  const moveView = useCallback(
    (update: (prev: LineageView) => LineageView, glide: boolean): void => {
      userMovedRef.current = true;
      setGliding(glide);
      setView((prev) => clampLineageView(update(prev), layoutRef.current, viewportSize()));
    },
    [viewportSize],
  );
  const zoomBy = (delta: number): void => {
    const { width, height: vpH } = viewportSize();
    moveView((v) => zoomLineageViewAt(v, v.zoom + delta, width * 0.5, vpH * 0.5), true);
  };

  useEffect(() => () => window.clearTimeout(suppressResetRef.current), []);
  useEffect(() => {
    setExpandedGens(new Set());
    setFailedPortraits(new Set());
  }, [subjectId]);

  // Reframe when the shown people change (new subject, filter, expanded row), not on every data refresh.
  const frameKey = `${subjectId}|${cardW}|${Array.from(layout.positions.keys()).join(",")}`;
  useEffect(() => {
    const current = layoutRef.current;
    userMovedRef.current = false;
    setGliding(false);
    setView(initialLineageView(current.positions.get(subjectId), cardW, current, viewportSize()));
  }, [cardW, frameKey, subjectId, viewportSize]);

  useEffect(() => {
    const vp = viewportRef.current;
    if (vp === null) return undefined;
    const onWheel = (ev: WheelEvent): void => {
      if (!ev.ctrlKey && !ev.metaKey) return;
      ev.preventDefault();
      const rect = vp.getBoundingClientRect();
      const factor = Math.exp(-Math.max(-120, Math.min(120, ev.deltaY)) * 0.0015);
      moveView((v) => zoomLineageViewAt(v, v.zoom * factor, ev.clientX - rect.left, ev.clientY - rect.top), false);
    };
    // Focusing an off-screen card must pan the tree, never scroll the clipped viewport under it.
    const onScroll = (): void => {
      vp.scrollLeft = 0;
      vp.scrollTop = 0;
    };
    vp.addEventListener("wheel", onWheel, { passive: false });
    vp.addEventListener("scroll", onScroll);
    const resize = typeof ResizeObserver === "undefined"
      ? null
      : new ResizeObserver(() => {
          const current = layoutRef.current;
          const size = viewportSize();
          setRowCap(lineageRowCap(size.width, cardW));
          setGliding(false);
          setView((prev) => (userMovedRef.current ? clampLineageView(prev, current, size) : initialLineageView(current.positions.get(subjectId), cardW, current, size)));
        });
    resize?.observe(vp);
    return () => {
      vp.removeEventListener("wheel", onWheel);
      vp.removeEventListener("scroll", onScroll);
      resize?.disconnect();
    };
  }, [cardW, moveView, subjectId, viewportSize]);

  const revealNode = (nodeId: string): void => {
    const pos = layout.positions.get(nodeId);
    if (pos !== undefined) moveView((v) => revealLineageCard(v, pos, cardW, viewportSize()), true);
  };
  const endDrag = (el: HTMLElement, pointerId: number): void => {
    if (el.hasPointerCapture?.(pointerId)) el.releasePointerCapture(pointerId);
    dragRef.current = null;
    setDragging(false);
    // The drag's own click arrives before this timer (not before a microtask); later clicks must count.
    window.clearTimeout(suppressResetRef.current);
    if (suppressClickRef.current) suppressResetRef.current = window.setTimeout(() => { suppressClickRef.current = false; }, 0);
  };
  const hint = lineageText(locale, "Drag to pan · Ctrl + scroll to zoom", "Kéo để di chuyển · Ctrl + cuộn để thu phóng", "拖动平移 · Ctrl + 滚轮缩放");
  const emptyNotice = filter === "su_mon"
    ? lineageText(locale, "No master or disciple recorded.", "Chưa ghi nhận sư phụ hay đệ tử.", "暂无师父或弟子记录。")
    : filter === "blood"
      ? lineageText(locale, "No blood kin or Dao companion recorded.", "Chưa ghi nhận thân nhân hay đạo lữ.", "暂无血亲或道侣记录。")
      : lineageText(locale, "No kin, masters or disciples recorded yet.", "Chưa ghi nhận thân nhân, sư phụ hay đệ tử.", "暂无亲属、师父或弟子记录。");

  return (
    <div style={WRAP_STYLE} data-testid="lineage-tree-canvas">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", flexWrap: "wrap", gap: 6 }}>
        {!hideFilterBar ? (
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
        ) : (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{hint}</span>
        )}

        <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
          <button type="button" style={CTRL_BTN_STYLE} data-testid="lineage-zoom-out" aria-label={lineageText(locale, "Zoom out", "Thu nhỏ", "缩小")} onClick={() => zoomBy(-ZOOM_STEP)}>−</button>
          <span style={{ fontSize: "var(--ttd-text-xs)", minWidth: 38, textAlign: "center" }} data-testid="lineage-zoom-value">{Math.round(view.zoom * 100)}%</span>
          <button type="button" style={CTRL_BTN_STYLE} data-testid="lineage-zoom-in" aria-label={lineageText(locale, "Zoom in", "Phóng to", "放大")} onClick={() => zoomBy(ZOOM_STEP)}>+</button>
          <button type="button" style={CTRL_BTN_STYLE} data-testid="lineage-fit" title={lineageText(locale, "Show the whole tree", "Hiện toàn bộ gia phả", "显示完整谱系")} onClick={() => moveView(() => fitLineageView(layout, viewportSize()), true)}>
            {lineageText(locale, "Fit", "Vừa khung", "适应")}
          </button>
          <button type="button" style={CTRL_BTN_STYLE} data-testid="lineage-center" title={lineageText(locale, "Centre on the subject at 100%", "Đưa bản thân vào giữa, tỉ lệ 100%", "以本人为中心，100% 显示")} onClick={() => moveView(() => centerLineageViewOn(layout.positions.get(subjectId), 1, cardW, layout, viewportSize()), true)}>
            {lineageText(locale, "Centre", "Về giữa", "居中")}
          </button>
        </div>
      </div>

      <div
        ref={viewportRef}
        tabIndex={0}
        role="group"
        data-testid="lineage-viewport"
        title={hideFilterBar ? undefined : hint}
        aria-label={lineageText(locale, "Lineage tree viewport (arrow keys pan, plus and minus zoom, 0 fits the tree)", "Khung gia phả (phím mũi tên để kéo, cộng và trừ để thu phóng, 0 để vừa khung)", "谱系视图（方向键平移，加减键缩放，0 键适应窗口）")}
        style={{
          position: "relative",
          height: viewportHeight,
          overflow: "hidden",
          borderRadius: 4,
          backgroundColor: "var(--ttd-parchment-base)",
          border: "1px solid var(--ttd-parchment-border)",
          cursor: dragging ? "grabbing" : "grab",
          userSelect: "none",
        }}
        onKeyDown={(ev) => {
          if (isImeComposingEvent(ev.nativeEvent) || ev.ctrlKey || ev.metaKey || ev.altKey) return;
          const panBy = (dx: number, dy: number): void => moveView((v) => ({ ...v, x: v.x + dx, y: v.y + dy }), true);
          if (ev.key === "ArrowLeft") panBy(KEY_PAN_STEP, 0);
          else if (ev.key === "ArrowRight") panBy(-KEY_PAN_STEP, 0);
          else if (ev.key === "ArrowUp") panBy(0, KEY_PAN_STEP);
          else if (ev.key === "ArrowDown") panBy(0, -KEY_PAN_STEP);
          else if (ev.key === "+" || ev.key === "=") zoomBy(ZOOM_STEP);
          else if (ev.key === "-") zoomBy(-ZOOM_STEP);
          else if (ev.key === "0") moveView(() => fitLineageView(layout, viewportSize()), true);
          else return;
          ev.preventDefault();
          ev.stopPropagation();
        }}
        onPointerDown={(ev) => {
          window.clearTimeout(suppressResetRef.current);
          suppressClickRef.current = false;
          if (ev.button !== 0) return;
          dragRef.current = { startX: ev.clientX, startY: ev.clientY, origX: view.x, origY: view.y, moved: false };
        }}
        onPointerMove={(ev) => {
          const drag = dragRef.current;
          if (drag === null) return;
          const dx = ev.clientX - drag.startX;
          const dy = ev.clientY - drag.startY;
          if (!drag.moved) {
            if (Math.hypot(dx, dy) < DRAG_THRESHOLD_PX) return;
            drag.moved = true;
            suppressClickRef.current = true;
            ev.currentTarget.setPointerCapture?.(ev.pointerId);
            leaveWindowTooltip();
            setDragging(true);
          }
          moveView((v) => ({ ...v, x: drag.origX + dx, y: drag.origY + dy }), false);
        }}
        onPointerUp={(ev) => endDrag(ev.currentTarget, ev.pointerId)}
        onPointerCancel={(ev) => endDrag(ev.currentTarget, ev.pointerId)}
        // Touch: a card losing its implicit capture to the viewport bubbles here mid-drag; ignore that one.
        onLostPointerCapture={(ev) => { if (ev.target === ev.currentTarget) endDrag(ev.currentTarget, ev.pointerId); }}
        onPointerLeave={() => { if (dragRef.current?.moved === false) dragRef.current = null; }}
        onClickCapture={(ev) => {
          if (!suppressClickRef.current) return;
          suppressClickRef.current = false;
          ev.preventDefault();
          ev.stopPropagation();
        }}
      >
        <div
          data-testid="lineage-stage"
          style={{
            position: "relative",
            width: layout.width,
            height: layout.height,
            transformOrigin: "top left",
            transform: `translate(${view.x}px, ${view.y}px) scale(${view.zoom})`,
            transition: gliding ? "transform 160ms ease-out" : "none",
          }}
        >
          {/* Generation row bands; their labels sit above the connectors, below the cards. */}
          {layout.rowBands.map((band) => (
            <div
              key={band.gen}
              data-testid={`lineage-band-${band.gen}`}
              style={{ position: "absolute", left: 6, top: band.y, width: layout.width - 12, height: ROW_STRIDE - 10, borderRadius: 3, backgroundColor: "var(--ttd-parchment-recess)", opacity: 0.55, pointerEvents: "none" }}
            />
          ))}

          <svg width={layout.width} height={layout.height} style={{ position: "absolute", inset: 0, pointerEvents: "none" }} aria-hidden="true">
            {layout.visibleEdges.map((edge, idx) => {
              const a = layout.positions.get(edge.fromId);
              const b = layout.positions.get(edge.toId);
              if (a === undefined || b === undefined) return null;
              const line = EDGE_STYLES[edge.branch === "su_mon" ? "master" : relationKindOf(a.node.isSubject === true ? b.node : a.node)];
              return (
                <path
                  key={`${edge.fromId}-${edge.toId}-${idx}`}
                  data-edge-from={edge.fromId}
                  data-edge-to={edge.toId}
                  d={lineageEdgePath(a, b, cardW)}
                  fill="none"
                  stroke={line.stroke}
                  strokeWidth={line.width}
                  strokeDasharray={line.dash}
                />
              );
            })}
          </svg>
          {layout.rowBands.map((band) => (
            <span key={band.gen} data-testid={`lineage-band-label-${band.gen}`} style={{ position: "absolute", left: 10, top: band.y + 2, padding: "0 4px", borderRadius: 2, backgroundColor: "var(--ttd-parchment-recess)", pointerEvents: "none", lineHeight: "14px", whiteSpace: "nowrap", fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", letterSpacing: "0.03em" }}>{band.label}</span>
          ))}

          {Array.from(layout.positions.values()).map(({ x, y, node }) => (
            <LineageCard
              key={node.id}
              node={node}
              x={x}
              y={y}
              cardW={cardW}
              minWidth={nodeMinWidth}
              maxWidth={nodeMaxWidth}
              locale={locale}
              portraitFailed={failedPortraits.has(node.id)}
              onPortraitError={(id) => setFailedPortraits((prev) => (prev.has(id) ? prev : new Set([...prev, id])))}
              onKeyboardFocus={revealNode}
              onSelect={onSelectPerson}
            />
          ))}
          {layout.overflowBadges.map((badge) => (
            <button
              key={`overflow-${badge.gen}`}
              type="button"
              data-testid={`lineage-overflow-${badge.gen}`}
              onClick={() => setExpandedGens((prev) => new Set([...prev, badge.gen]))}
              style={{ position: "absolute", left: badge.x, top: badge.y, width: cardW, height: CARD_H, borderRadius: 4, border: "1.5px dashed var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-tab)", color: "var(--ttd-ink-gilt)", fontFamily: "inherit", fontWeight: 700, cursor: "pointer" }}
            >
              +{badge.count} {lineageText(locale, "more", "nữa", "更多")}
            </button>
          ))}
        </div>
      </div>
      {relatedCount === 0 && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textAlign: "center" }} role="status" data-testid="lineage-empty-notice">
          {emptyNotice}
        </div>
      )}
    </div>
  );
}
