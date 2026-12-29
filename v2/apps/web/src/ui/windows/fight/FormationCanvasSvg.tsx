/**
 * Interactive SVG Array Canvas for `FormationBoard.tsx` (Lane 2 #5, #28, Wave 25c parity):
 * - Bagua watermark (`watermark_bagua.png`)
 * - Corner Formation Power & Preset badges
 * - 26+ custom geometric array figures (`figure[]` from `crafting_diagrams.json`)
 * - Real `nd.pos` node coordinates, adjacency (`adj`) & directional `feed` links with hover timing pills
 * - Rich Rosewood SVG node hover tooltips, per-node `L<n>` locked labels, `!` warning triangles,
 *   and Okabe-Ito polarity shapes (`+` diamond / `−` square / `?` circle).
 * - Live `slot.open` locks; node rules and feed seconds scaled by diagram strength (`formation_power_pct` included)
 */

import { useState } from "react";
import type { DiagramSlotDto, DiagramSummaryDto, FormationBoardView } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import {
  hoverWindowTooltip,
  leaveWindowTooltip,
  openWindowTooltipImmediate,
} from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip } from "../../components/use_tooltip_trigger.js";
import { SYM_FORMATION_ICON, WATERMARK_BAGUA_URL, artIconUrl } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";
import {
  buildFeedArrowPath,
  describeNodeRule,
  formatConditionLabel,
  formatFeedReduction,
  formatPresetLabel,
  layoutFeedPills,
  polarityColor,
  polarityGlyph,
} from "./formation_board_helpers.js";
import {
  BOARD_SVG_H,
  BOARD_SVG_W,
  buildDiagramGeometry,
  type DiagramVisualCatalogEntry,
} from "./formation_figures.js";
import { isSlotLocked } from "./formation_progression.js";

export interface FormationCanvasSvgProps {
  readonly view: FormationBoardView | null;
  readonly activeDiag: DiagramSummaryDto | null;
  readonly catalogEntry: DiagramVisualCatalogEntry | null;
  readonly preset: string;
  readonly safeSlotIndex: number;
  readonly locale: SupportedUiLocale;
  /** Diagram strength `S` (F1); `null` while its tables load, when only `formation_power_pct` scales the numbers. */
  readonly strength?: number | null;
  /** False when the live board fits several levels, so `strength` is the lowest it can be. */
  readonly strengthExact?: boolean;
  readonly onSelectSlot: (slotIndex: number, condition: string, artId: string | null) => void;
}

function PolarityShapeBadge({
  x,
  y,
  polarity,
}: {
  readonly x: number;
  readonly y: number;
  readonly polarity: string;
}) {
  const color = polarityColor(polarity);
  const glyph = polarityGlyph(polarity);
  // Okabe-Ito distinct shape grammar: `+` diamond, `-` square, `?` circle
  return (
    <g data-polarity-shape={polarity === "plus" ? "diamond" : polarity === "minus" ? "square" : "circle"}>
      {polarity === "plus" ? (
        <polygon
          points={`${x},${y - 12} ${x + 12},${y} ${x},${y + 12} ${x - 12},${y}`}
          fill="var(--ttd-recess)"
          stroke={color}
          strokeWidth={1.8}
        />
      ) : polarity === "minus" ? (
        <rect
          x={x - 10}
          y={y - 10}
          width={20}
          height={20}
          rx={2}
          fill="var(--ttd-recess)"
          stroke={color}
          strokeWidth={1.8}
        />
      ) : (
        <circle cx={x} cy={y} r={11} fill="var(--ttd-recess)" stroke={color} strokeWidth={1.8} />
      )}
      <text x={x} y={y + 4} textAnchor="middle" fill={color} fontSize={12} fontWeight={700}>
        {glyph}
      </text>
    </g>
  );
}

/** Full lacquered Formation Array SVG canvas with 26+ custom figures, hover tooltips, and warnings. */
export function FormationCanvasSvg({
  view,
  activeDiag,
  catalogEntry,
  preset,
  safeSlotIndex,
  locale,
  strength = null,
  strengthExact = true,
  onSelectSlot,
}: FormationCanvasSvgProps) {
  const [hoveredFeedKey, setHoveredFeedKey] = useState<string | null>(null);
  const slots = view?.slots ?? [];
  const { nodeCoords, figurePaths, adjLinks, feedSecondsMap } = buildDiagramGeometry(catalogEntry, slots);
  const diagramKnown = activeDiag?.unlocked ?? true;
  const slotCount = activeDiag?.slot_count ?? slots.length;
  const lockedSlots = new Set(slots.filter((s) => isSlotLocked(s, diagramKnown, slotCount)).map((s) => s.slot_index));
  const openCount = slots.length - lockedSlots.size;
  const isEmptyOpen = (s: DiagramSlotDto): boolean => !s.art_id && !lockedSlots.has(s.slot_index);
  const filledCount = slots.filter((s) => s.art_id && !lockedSlots.has(s.slot_index)).length;
  const rawPowerPct = view?.formation_power_pct ?? 0;
  const powerPct = Number.isFinite(rawPowerPct) ? rawPowerPct : 0;
  const powerText = `${powerPct < 0 ? "-" : "+"}${Math.abs(Math.round(powerPct))}%`;
  const strengthText = strength === null ? "" : ` · ${strengthExact ? "" : "≥ "}×${strength.toFixed(2)}`;
  const scale = strength ?? Math.min(8, Math.max(0.25, 1 + powerPct / 100));
  const feedPills = layoutFeedPills(slots, nodeCoords, new Set(slots.filter(isEmptyOpen).map((s) => s.slot_index)));

  return (
    <div style={{ flex: 1, position: "relative", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", padding: 8, overflow: "hidden" }}>
      <img
        src={WATERMARK_BAGUA_URL}
        alt=""
        aria-hidden="true"
        data-testid="formation-board-bagua-watermark"
        style={{
          position: "absolute",
          left: "50%",
          top: "46%",
          transform: "translate(-50%, -50%)",
          width: 240,
          height: 240,
          objectFit: "contain",
          opacity: 0.08,
          pointerEvents: "none",
        }}
      />

      {/* Corner Preset & Formation Power Badges */}
      <div
        data-testid="formation-preset-badge"
        style={{
          position: "absolute",
          top: 8,
          left: 10,
          padding: "2px 8px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-line)",
          backgroundColor: "var(--ttd-recess)",
          color: "var(--ttd-gold-text)",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
          zIndex: 2,
          pointerEvents: "none",
        }}
      >
        {formatPresetLabel(preset, locale)} · {activeDiag?.name ?? trFight(locale, "Plain Row", "Hàng Ngang", "平排阵")}
      </div>

      <div
        data-testid="formation-power-badge"
        style={{
          position: "absolute",
          top: 8,
          right: 10,
          padding: "2px 8px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-bright)",
          backgroundColor: "var(--ttd-recess)",
          color: "var(--ttd-gold-tab)",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
          zIndex: 2,
          pointerEvents: "none",
          fontVariantNumeric: "tabular-nums",
        }}
      >
        {trFight(locale, "Formation Power", "Uy Lực Trận Pháp", "阵法威能")} {powerText}{strengthText} · {filledCount}/{openCount} {trFight(locale, "slots", "ô", "阵眼")}
      </div>

      <svg
        viewBox={`0 0 ${BOARD_SVG_W} ${BOARD_SVG_H}`}
        style={{ width: "100%", height: "100%", maxHeight: 410, position: "relative", zIndex: 1 }}
        aria-label="Formation array diagram"
      >
        <defs>
          <marker id="ttd-feed-arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--ttd-player-wood)" />
          </marker>
          {slots.map((slot) => {
            const p = nodeCoords.get(slot.slot_index) ?? { x: 260, y: 185 };
            return (
              <clipPath key={`clip-${slot.slot_index}`} id={`ttd-board-clip-${slot.slot_index}`}>
                <circle cx={p.x} cy={p.y} r={34} />
              </clipPath>
            );
          })}
        </defs>

        {/* Custom Array Geometric Figures (`crafting_diagrams.json:figure[]`) or subtle compass fallback */}
        {figurePaths.length > 0 ? (
          <g data-testid="formation-custom-figures">
            {figurePaths.map((d, idx) => (
              <path
                key={`fig-${idx}`}
                d={d}
                fill="none"
                stroke="var(--ttd-gilt)"
                strokeWidth={1.3}
                strokeOpacity={0.48}
              />
            ))}
          </g>
        ) : (
          <>
            <circle cx={260} cy={185} r={155} fill="none" stroke="var(--ttd-gilt)" strokeWidth={1.5} strokeDasharray="6 4" />
            <circle cx={260} cy={185} r={118} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={1} />
          </>
        )}

        {/* Adjacency Links (`kind === "adj"`) */}
        {adjLinks.map((lk, idx) => {
          const p0 = nodeCoords.get(lk.from);
          const p1 = nodeCoords.get(lk.to);
          if (!p0 || !p1) return null;
          return (
            <line
              key={`adj-${idx}`}
              data-testid={`formation-adj-link-${lk.from}-${lk.to}`}
              x1={p0.x}
              y1={p0.y}
              x2={p1.x}
              y2={p1.y}
              stroke="var(--ttd-brass-dim)"
              strokeWidth={1.4}
              strokeDasharray="4 4"
              strokeOpacity={lockedSlots.has(lk.from) || lockedSlots.has(lk.to) ? 0.26 : 0.68}
            />
          );
        })}

        {/* Directional Feed Links (their timing pills are drawn last, above the nodes) */}
        {slots.map((slot) => {
          const p0 = nodeCoords.get(slot.slot_index);
          if (!p0) return null;
          return slot.feeds_to.map((targetIdx) => {
            const targetSlot = slots.find((s) => s.slot_index === targetIdx);
            const p1 = nodeCoords.get(targetIdx);
            if (!targetSlot || !p1) return null;
            const isMutual = targetSlot.feeds_to.includes(slot.slot_index);
            const feedKey = `${slot.slot_index}-${targetIdx}`;
            const isHovered = hoveredFeedKey === feedKey;
            return (
              <g
                key={feedKey}
                onMouseEnter={() => setHoveredFeedKey(feedKey)}
                onMouseLeave={() => setHoveredFeedKey(null)}
              >
                <path
                  d={buildFeedArrowPath(p0, p1, isMutual)}
                  fill="none"
                  stroke="var(--ttd-player-wood)"
                  strokeWidth={isHovered ? 3.0 : 2.1}
                  strokeOpacity={isHovered ? 0.96 : 0.78}
                  markerEnd="url(#ttd-feed-arrow)"
                />
              </g>
            );
          });
        })}

        {/* Formation Nodes with Rich Hover Tooltips, Locked `L<n>`, Warnings `!`, & Okabe-Ito Polarity Shapes */}
        {slots.map((slot) => {
          const pos = nodeCoords.get(slot.slot_index) ?? { x: 260, y: 185 };
          const isSel = slot.slot_index === safeSlotIndex;
          const rawNd = catalogEntry?.nodes[slot.slot_index];
          const unlockLv = slot.unlock_level ?? rawNd?.unlock ?? slot.slot_index + 1;
          const isLocked = lockedSlots.has(slot.slot_index);
          const hasWarning = isEmptyOpen(slot);
          const ruleSummary = describeNodeRule(rawNd, scale, locale);

          const tipKey = `ui:formation:node:${view?.active_diagram_id ?? "plain"}:${slot.slot_index}`;
          const tipLines: string[] = [
            !diagramKnown
              ? trFight(locale, "You have not learned this diagram yet.", "Ngươi chưa học trận đồ này.", "尚未习得此阵图。")
              : isLocked
              ? trFight(locale, `Locked until Diagram Level L${unlockLv}.`, `Mở khóa ở Trận Cấp L${unlockLv}.`, `阵图达到 L${unlockLv} 解锁。`)
              : slot.art_name
                ? trFight(locale, `Assigned Art: ${slot.art_name}`, `Pháp thuật: ${slot.art_name}`, `已装配：${slot.art_name}`)
                : trFight(locale, "Warning: Unlocked socket is currently empty.", "Cảnh báo: Ô đã mở nhưng đang trống.", "警示：已解锁阵眼尚为空位。"),
            `${trFight(locale, "Polarity", "Cực tính", "阴阳")}: ${polarityGlyph(slot.polarity)}`,
            ...(isLocked ? [] : [`${trFight(locale, "Condition", "Điều kiện", "条件")}: ${formatConditionLabel(slot.condition ?? "", locale)}`]),
          ];
          if (ruleSummary) tipLines.push(`${trFight(locale, "Node Rule", "Quy tắc ô", "阵眼规则")}: ${ruleSummary}`);
          if (slot.feeds_to.length > 0) {
            const feeds = slot.feeds_to.map((i) => {
              const sec = feedSecondsMap.get(`${slot.slot_index}-${i}`);
              const ref = trFight(locale, `slot ${i + 1}`, `ô ${i + 1}`, `阵眼 ${i + 1}`);
              return sec === undefined ? ref : `${ref} ${formatFeedReduction(sec, scale)}`;
            });
            tipLines.push(`${trFight(locale, "Cuts cooldown when it fires", "Khi thi triển, giảm hồi chiêu", "发动时缩短冷却")}: ${feeds.join(", ")}`);
          }
          const nodeTip = buildInlineTooltip(
            tipKey,
            slot.art_name ?? trFight(locale, `Formation Slot ${slot.slot_index + 1}`, `Ô Trận ${slot.slot_index + 1}`, `阵眼 ${slot.slot_index + 1}`),
            tipLines.join("\n"),
            isLocked ? `L${unlockLv}` : trFight(locale, `Slot ${slot.slot_index + 1}`, `Ô ${slot.slot_index + 1}`, `第 ${slot.slot_index + 1} 阵眼`),
          );

          const selectNode = (): void => {
            onSelectSlot(slot.slot_index, slot.condition ?? "", slot.art_id);
          };

          return (
            <g
              key={slot.slot_index}
              role="button"
              tabIndex={0}
              aria-label={isLocked ? `${nodeTip.title} (${trFight(locale, "locked", "chưa mở", "未解锁")})` : nodeTip.title}
              data-slot-locked={isLocked}
              style={{ cursor: "pointer" }}
              onClick={selectNode}
              onMouseEnter={(ev) => {
                const r = ev.currentTarget.getBoundingClientRect();
                hoverWindowTooltip(tipKey, r.left, r.bottom, nodeTip);
              }}
              onMouseLeave={() => leaveWindowTooltip()}
              onFocus={(ev) => {
                const r = ev.currentTarget.getBoundingClientRect();
                hoverWindowTooltip(tipKey, r.left, r.bottom, nodeTip);
              }}
              onBlur={() => leaveWindowTooltip()}
              onKeyDown={(ev) => {
                if (ev.key === "Enter" || ev.key === " ") {
                  ev.preventDefault();
                  selectNode();
                } else if (ev.key === "F2" || ev.key === "q" || ev.key === "Q") {
                  ev.preventDefault();
                  const r = ev.currentTarget.getBoundingClientRect();
                  openWindowTooltipImmediate(tipKey, r.left, r.bottom, nodeTip);
                }
              }}
              data-testid={`formation-node-${slot.slot_index}`}
            >
              <circle
                cx={pos.x}
                cy={pos.y}
                r={isSel ? 42 : 36}
                fill="var(--ttd-rosewood-elevated)"
                fillOpacity={isLocked ? 0.55 : 0.95}
                stroke={isSel ? "var(--ttd-parchment)" : isLocked ? "var(--ttd-brass-dim)" : "var(--ttd-brass)"}
                strokeWidth={isSel ? 3 : 2}
                strokeDasharray={isLocked ? "4 4" : undefined}
              />
              {!isLocked && slot.art_id && (
                <image
                  href={artIconUrl(slot.art_id)}
                  x={pos.x - 32}
                  y={pos.y - 32}
                  width={64}
                  height={64}
                  opacity={0.82}
                  clipPath={`url(#ttd-board-clip-${slot.slot_index})`}
                  preserveAspectRatio="xMidYMid slice"
                  onError={(ev) => { ev.currentTarget.setAttribute("href", SYM_FORMATION_ICON); }}
                />
              )}
              {isLocked && (
                <text
                  x={pos.x}
                  y={pos.y + 4}
                  textAnchor="middle"
                  fill="var(--ttd-bone-muted)"
                  fontSize={13}
                  fontWeight={700}
                  data-testid={`formation-node-locked-${slot.slot_index}`}
                >
                  L{unlockLv}
                </text>
              )}
              <rect
                x={pos.x - 56}
                y={pos.y + 8}
                width={112}
                height={isLocked ? 17 : 28}
                rx={3}
                fill="var(--ttd-recess-translucent)"
                stroke="var(--ttd-brass-dim)"
                strokeWidth={0.8}
              />
              <text x={pos.x} y={pos.y + 20} textAnchor="middle" fill="var(--ttd-parchment)" fontSize={10} fontFamily="var(--ttd-font-body)">
                {isLocked
                  ? diagramKnown
                    ? trFight(locale, `Opens at level ${unlockLv}`, `Mở ở cấp ${unlockLv}`, `${unlockLv} 级解锁`)
                    : trFight(locale, "Not learned", "Chưa học", "未习得")
                  : slot.art_name
                    ? slot.art_name.split(" (")[0]?.slice(0, 16)
                    : trFight(locale, `Slot ${slot.slot_index + 1}`, `Ô ${slot.slot_index + 1}`, `阵眼 ${slot.slot_index + 1}`)}
              </text>
              {!isLocked && (
                <text x={pos.x} y={pos.y + 32} textAnchor="middle" fill="var(--ttd-amber-wood)" fontSize={9.5}>
                  {slot.condition ? formatConditionLabel(slot.condition, locale) : trFight(locale, "always", "luôn", "常开")}
                </text>
              )}

              {/* Okabe-Ito Polarity Shape Badge */}
              <PolarityShapeBadge x={pos.x + 28} y={pos.y - 28} polarity={slot.polarity} />

              {/* Node Warning Triangle (`!`) for empty unlocked nodes */}
              {hasWarning && (
                <g data-testid={`formation-node-warning-${slot.slot_index}`}>
                  <polygon
                    points={`${pos.x - 28},${pos.y - 38} ${pos.x - 18},${pos.y - 20} ${pos.x - 38},${pos.y - 20}`}
                    fill="var(--ttd-cinnabar)"
                    stroke="var(--ttd-gold-tab)"
                    strokeWidth={1.2}
                  />
                  <text x={pos.x - 28} y={pos.y - 23} textAnchor="middle" fill="var(--ttd-gold-tab)" fontSize={11} fontWeight={800}>
                    !
                  </text>
                </g>
              )}
            </g>
          );
        })}
        {/* Feed Timing Pills: above the nodes, whose plates and warnings would hide them; never take the pointer */}
        <g style={{ pointerEvents: "none" }}>
          {feedPills.map(({ key: feedKey, x: mx, y: my }) => {
            const sec = feedSecondsMap.get(feedKey);
            return (
              <g key={feedKey} data-testid={`formation-feed-pill-${feedKey}`}>
                <rect
                  x={mx - 17}
                  y={my - 9}
                  width={34}
                  height={16}
                  rx={3}
                  fill="var(--ttd-recess)"
                  stroke={hoveredFeedKey === feedKey ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}
                  strokeWidth={1}
                />
                <text x={mx} y={my + 3} textAnchor="middle" fill="var(--ttd-gold-text)" fontSize={10} fontWeight={700}>
                  {sec === undefined ? "−" : formatFeedReduction(sec, scale)}
                </text>
              </g>
            );
          })}
        </g>
      </svg>

      <div style={{ display: "flex", gap: 16, padding: "6px 12px", borderTop: "1px solid var(--ttd-tile-edge)", width: "100%", justifyContent: "space-between", fontSize: "var(--ttd-text-compact)" }}>
        <span data-testid="formation-fuel-preview">
          {trFight(locale, "Stone Fuel:", "Linh Thạch:", "阵石消耗：")} <strong style={{ color: "var(--ttd-amber-wood)" }}>{(view?.stone_fuel_cost ?? 0).toFixed(0)} LT</strong>
        </span>
        <span data-testid="formation-reserve-preview">
          {trFight(locale, "Qi Reserve:", "Dự Trữ Linh Lực:", "灵力预留：")} <strong style={{ color: "var(--ttd-jade)" }}>{Math.round((view?.qi_reserve_share ?? 0) * 100)}%</strong>
        </span>
        <span style={{ color: "var(--ttd-bone-muted)" }} data-testid="formation-active-diagram">
          {activeDiag?.name ?? "—"}
        </span>
      </div>
    </div>
  );
}
