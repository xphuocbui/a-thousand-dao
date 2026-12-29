/**
 * Pure layout, relation and pan/zoom maths for `LineageTreeCanvas.tsx`.
 */

import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";

export type LineageFilterMode = "all" | "blood" | "su_mon";
export type LineageBranch = "blood" | "su_mon" | "subject";
export type LineageGeneration = "grand" | "parent" | "self" | "child" | "grandchild";

export interface LineageNode {
  readonly id: string;
  readonly name: string;
  readonly roleLabel: string;
  readonly roleKey?: string;
  readonly realmIndex: number;
  readonly realmLabel?: string;
  readonly sectName?: string | null;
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

/** What a person is to the subject. Sworn siblings share the subject's row but are not blood. */
export type LineageRelationKind = "subject" | "master" | "disciple" | "spouse" | "sworn" | "kin";

export const CARD_W = 132;
export const CARD_H = 62;
export const ROW_BAND_LABEL_H = 24;
/** Four rows must still fit a 330px viewport at `MIN_INITIAL_ZOOM`, so this cannot pass 115. */
export const ROW_STRIDE = 112;
export const MIN_ZOOM = 0.3;
export const MAX_ZOOM = 1.6;
const COL_GAP = 16;
const ROW_SIDE_PAD = 24;
const LAYOUT_TOP = 10;
const MAX_VISIBLE_PER_ROW = 8;
const MIN_LAYOUT_W = 360;
/** Below this the initial view would be hard to read, so it centres on the subject instead of fitting everyone. */
const MIN_INITIAL_ZOOM = 0.7;
const EDGE_PAD = 12;

const GENERATION_ORDER: readonly LineageGeneration[] = ["grand", "parent", "self", "child", "grandchild"];

const RELATION_PIPS: Readonly<Record<LineageRelationKind, string | null>> = {
  subject: null,
  master: "/assets/icons/ui/tie_master.png",
  disciple: "/assets/icons/ui/tie_disciple.png",
  spouse: "/assets/icons/ui/tie_dao_lu.png",
  sworn: "/assets/icons/ui/tie_ket_nghia.png",
  kin: "/assets/icons/ui/tie_kin.png",
};

export function lineageText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return locale === PSEUDO_LOCALE ? pseudoTransform(en) : en;
}

function foldRole(raw: string): string {
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase()
    .replace(/[\s-]+/g, "_");
}

/** Classifies a node from its branch, role key and role label. */
export function relationKindOf(node: LineageNode): LineageRelationKind {
  if (node.isSubject === true || node.branch === "subject") return "subject";
  if (node.branch === "su_mon") {
    const key = (node.roleKey ?? "").toLowerCase();
    const isElder = key === "master" || key === "grandmaster" || node.generation === "parent" || node.generation === "grand";
    return isElder ? "master" : "disciple";
  }
  const role = `${foldRole(node.roleKey ?? "")} ${foldRole(node.roleLabel)}`;
  if (role.includes("ket_nghia") || role.includes("sworn")) return "sworn";
  if (role.includes("dao_lu") || role.includes("spouse") || role.includes("partner")) return "spouse";
  return "kin";
}

/** Localized relation line for a card; same-row relations arrive as raw slugs, so they are named here. */
export function relationLabelOf(node: LineageNode, locale: string): string {
  const kind = relationKindOf(node);
  if (kind === "sworn") return lineageText(locale, "Sworn Sibling", "Kết nghĩa", "结义");
  if (kind === "spouse") return lineageText(locale, "Dao Companion", "Đạo lữ", "道侣");
  return node.roleLabel;
}

export function relationPipFor(node: LineageNode): string | null {
  return RELATION_PIPS[relationKindOf(node)];
}

export function fallbackIconFor(node: LineageNode): string {
  return relationPipFor(node) ?? "/assets/icons/ui/tie_kin.png";
}

/** Whether a node stays visible under a filter. Sworn siblings show only under "All". */
export function matchesLineageFilter(node: LineageNode, filter: LineageFilterMode): boolean {
  const kind = relationKindOf(node);
  if (filter === "all" || kind === "subject") return true;
  if (filter === "su_mon") return kind === "master" || kind === "disciple";
  return kind === "kin" || kind === "spouse";
}

function generationBandLabel(gen: LineageGeneration, locale: string): string {
  switch (gen) {
    case "grand":
      return lineageText(locale, "Grandparents & Grandmasters", "Tổ Tiên & Sư Tổ", "祖辈与师祖");
    case "parent":
      return lineageText(locale, "Parents & Masters", "Phụ Mẫu & Sư Phụ", "父母与师父");
    case "self":
      return lineageText(locale, "Subject", "Bản Thân", "本人");
    case "child":
      return lineageText(locale, "Children & Disciples", "Con Cái & Đệ Tử", "子女与弟子");
    case "grandchild":
      return lineageText(locale, "Grandchildren & Granddisciples", "Cháu Chắt & Đồ Tôn", "孙辈与徒孙");
  }
}

/** Card width that fits the longest name within the caller's bounds. */
export function lineageCardWidth(nodes: readonly LineageNode[], nodeMinWidth?: number, nodeMaxWidth?: number): number {
  const minW = Math.max(CARD_W, nodeMinWidth ?? CARD_W);
  const maxW = nodeMaxWidth !== undefined ? Math.max(minW, nodeMaxWidth) : Math.max(minW, 220);
  const longestNameLen = nodes.reduce((acc, n) => Math.max(acc, n.name.length), 0);
  const needed = longestNameLen > 0 ? Math.ceil(64 + longestNameLen * 8.2) : CARD_W;
  return Math.max(minW, Math.min(maxW, needed));
}

export interface LineagePosition {
  readonly x: number;
  readonly y: number;
  readonly node: LineageNode;
}

export interface LineageLayout {
  readonly width: number;
  readonly height: number;
  readonly positions: ReadonlyMap<string, LineagePosition>;
  readonly visibleEdges: readonly LineageEdge[];
  readonly overflowBadges: ReadonlyArray<{ readonly gen: LineageGeneration; readonly x: number; readonly y: number; readonly count: number }>;
  readonly rowBands: ReadonlyArray<{ readonly gen: LineageGeneration; readonly y: number; readonly label: string }>;
}

/** Most cards one row may show so the opening view stays readable without cutting a card off at the edge. */
export function lineageRowCap(viewportW: number, cardW: number): number {
  const slots = Math.floor((viewportW / MIN_INITIAL_ZOOM - ROW_SIDE_PAD * 2 + COL_GAP) / (cardW + COL_GAP));
  return Math.max(2, Math.min(MAX_VISIBLE_PER_ROW, slots - 1));
}

/**
 * Places generation rows top to bottom, each centred, with a "+N more" slot when a row is collapsed.
 * A row one card over the cap stays whole: the "+1 more" slot would be as wide as the card it hides.
 */
export function computeLineageLayout(params: {
  readonly nodes: readonly LineageNode[];
  readonly edges: readonly LineageEdge[];
  readonly filter: LineageFilterMode;
  readonly cardW: number;
  readonly expandedGens: ReadonlySet<LineageGeneration>;
  readonly locale: string;
  /** Cards shown per collapsed row; see `lineageRowCap`. */
  readonly rowCap?: number;
}): LineageLayout {
  const { edges, filter, cardW, expandedGens, locale, rowCap = MAX_VISIBLE_PER_ROW } = params;
  const shownNodes = params.nodes.filter((n) => matchesLineageFilter(n, filter));
  const rows = GENERATION_ORDER.map((gen) => {
    const all = shownNodes.filter((n) => n.generation === gen);
    let shown = all;
    if (!expandedGens.has(gen) && all.length > rowCap + 1) {
      shown = all.slice(0, rowCap);
      const subject = all.findIndex((n) => n.isSubject);
      const subjectNode = subject >= rowCap ? all[subject] : undefined;
      if (subjectNode !== undefined) shown[rowCap - 1] = subjectNode;
    }
    const hidden = all.length - shown.length;
    const slots = shown.length + (hidden > 0 ? 1 : 0);
    return { gen, shown, hidden, rowW: slots * cardW + Math.max(0, slots - 1) * COL_GAP };
  }).filter((row) => row.shown.length > 0);

  const width = rows.reduce((acc, row) => Math.max(acc, row.rowW + ROW_SIDE_PAD * 2), MIN_LAYOUT_W);
  const positions = new Map<string, LineagePosition>();
  const overflowBadges: Array<{ gen: LineageGeneration; x: number; y: number; count: number }> = [];
  const rowBands: Array<{ gen: LineageGeneration; y: number; label: string }> = [];
  rows.forEach((row, rowIdx) => {
    const xStart = (width - row.rowW) * 0.5;
    const bandTop = LAYOUT_TOP + rowIdx * ROW_STRIDE;
    const y = bandTop + ROW_BAND_LABEL_H;
    rowBands.push({ gen: row.gen, y: bandTop, label: generationBandLabel(row.gen, locale) });
    row.shown.forEach((node, col) => positions.set(node.id, { x: xStart + col * (cardW + COL_GAP), y, node }));
    if (row.hidden > 0) overflowBadges.push({ gen: row.gen, x: xStart + row.shown.length * (cardW + COL_GAP), y, count: row.hidden });
  });

  return {
    width,
    height: LAYOUT_TOP + rows.length * ROW_STRIDE,
    positions,
    visibleEdges: edges.filter((e) => (filter === "all" || e.branch === filter) && positions.has(e.fromId) && positions.has(e.toId)),
    overflowBadges,
    rowBands,
  };
}

/** SVG path between two cards: a drop curve across generations, a link or shallow arc within one row. */
export function lineageEdgePath(a: LineagePosition, b: LineagePosition, cardW: number): string {
  if (a.y === b.y) {
    const [left, right] = a.x <= b.x ? [a, b] : [b, a];
    if (right.x - left.x <= cardW + COL_GAP + 1) {
      const midY = left.y + CARD_H * 0.5;
      return `M ${left.x + cardW} ${midY} L ${right.x} ${midY}`;
    }
    const baseY = left.y + CARD_H;
    const dipY = baseY + 18;
    const x1 = left.x + cardW * 0.5;
    const x2 = right.x + cardW * 0.5;
    return `M ${x1} ${baseY} C ${x1} ${dipY}, ${x2} ${dipY}, ${x2} ${baseY}`;
  }
  const [top, bottom] = a.y < b.y ? [a, b] : [b, a];
  const x1 = top.x + cardW * 0.5;
  const y1 = top.y + CARD_H;
  const x2 = bottom.x + cardW * 0.5;
  const y2 = bottom.y;
  // Finish every sideways move between the rows; only a straight stem crosses the lower row's label strip.
  const gapEnd = y2 - ROW_BAND_LABEL_H;
  const bendY = y1 + (gapEnd - y1) * 0.55;
  return `M ${x1} ${y1} C ${x1} ${bendY}, ${x2} ${bendY}, ${x2} ${gapEnd} L ${x2} ${y2}`;
}

export interface LineageView {
  readonly zoom: number;
  readonly x: number;
  readonly y: number;
}

interface Size {
  readonly width: number;
  readonly height: number;
}

function clampAxis(offset: number, content: number, viewport: number): number {
  if (content <= viewport) return Math.max(0, Math.min(viewport - content, offset));
  return Math.max(viewport - content - EDGE_PAD, Math.min(EDGE_PAD, offset));
}

/** Keeps the tree on screen: a tree smaller than the viewport stays whole, a larger one cannot be dragged past its edges. */
export function clampLineageView(view: LineageView, layout: Size, viewport: Size): LineageView {
  const zoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, view.zoom));
  return {
    zoom,
    x: clampAxis(view.x, layout.width * zoom, viewport.width),
    y: clampAxis(view.y, layout.height * zoom, viewport.height),
  };
}

/** Changes zoom while holding the tree point under `(px, py)` still. */
export function zoomLineageViewAt(view: LineageView, nextZoom: number, px: number, py: number): LineageView {
  const zoom = Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, nextZoom));
  const k = zoom / view.zoom;
  return { zoom, x: px - (px - view.x) * k, y: py - (py - view.y) * k };
}

/** Zoom and offset that show the whole tree, never enlarged past 100%. */
export function fitLineageView(layout: Size, viewport: Size): LineageView {
  const zoom = Math.max(MIN_ZOOM, Math.min(1, viewport.width / layout.width, viewport.height / layout.height));
  return clampLineageView(
    { zoom, x: (viewport.width - layout.width * zoom) * 0.5, y: (viewport.height - layout.height * zoom) * 0.5 },
    layout,
    viewport,
  );
}

/** Centres one card at the given zoom. */
export function centerLineageViewOn(pos: LineagePosition | undefined, zoom: number, cardW: number, layout: Size, viewport: Size): LineageView {
  if (pos === undefined) return fitLineageView(layout, viewport);
  return clampLineageView(
    { zoom, x: viewport.width * 0.5 - (pos.x + cardW * 0.5) * zoom, y: viewport.height * 0.5 - (pos.y + CARD_H * 0.5) * zoom },
    layout,
    viewport,
  );
}

/** Opening view: the whole tree when it stays readable, otherwise centred on the subject. */
export function initialLineageView(subject: LineagePosition | undefined, cardW: number, layout: Size, viewport: Size): LineageView {
  const fit = fitLineageView(layout, viewport);
  return fit.zoom >= MIN_INITIAL_ZOOM ? fit : centerLineageViewOn(subject, MIN_INITIAL_ZOOM, cardW, layout, viewport);
}

/** Smallest pan that brings a card fully into the viewport. */
export function revealLineageCard(view: LineageView, pos: LineagePosition, cardW: number, viewport: Size): LineageView {
  const shift = (start: number, size: number, extent: number): number => {
    if (start < EDGE_PAD) return EDGE_PAD - start;
    return start + size > extent - EDGE_PAD ? extent - EDGE_PAD - (start + size) : 0;
  };
  const dx = shift(view.x + pos.x * view.zoom, cardW * view.zoom, viewport.width);
  const dy = shift(view.y + pos.y * view.zoom, CARD_H * view.zoom, viewport.height);
  return dx === 0 && dy === 0 ? view : { ...view, x: view.x + dx, y: view.y + dy };
}
