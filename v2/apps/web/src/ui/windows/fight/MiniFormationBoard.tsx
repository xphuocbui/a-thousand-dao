/**
 * Full-height dual-side Formation Board diagram matching v1 `26_combat.png`
 * (`V06` P1-6, `W21-06-02`, `W21-06-09`):
 * - Side A renders its real `FormationBoardView` slot count with visually distinct
 *   filled vs unlocked-empty vs locked sockets and honest `FormationBoardView` header/badge.
 * - Side B renders strictly observed `log_rows` arts under `"Observed Arts"` with zero
 *   fabricated formation name, crown topology, hub, polarities, or `laid 100 %`.
 * - Every formation node exposes hover/focus/`Q`/`F2` Rosewood tooltips via `WindowTooltipPortal`
 *   (zero native `title=` attributes).
 */

import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import {
  hoverWindowTooltip,
  leaveWindowTooltip,
  openWindowTooltipImmediate,
} from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip } from "../../components/use_tooltip_trigger.js";
import { isImeComposingEvent } from "../../input/input_guards.js";
import { getCachedPersistedSettings } from "../../settings/settings_helpers.js";
import {
  SYM_FORMATION_ICON,
  WATERMARK_BAGUA_URL,
  artIconUrl,
} from "./fight_dashboard_data.js";
import {
  buildFormationDisplayNodes,
  type MiniFormationNode,
  type MiniFormationPreview,
} from "./fight_formation_data.js";
import type { LiveArtSlotStats } from "./fight_live_art_stats.js";
import { trFight } from "./fight_l10n.js";
import { formatConditionLabel } from "./formation_board_helpers.js";

export interface MiniFormationBoardProps {
  readonly preview: MiniFormationPreview;
  readonly ownerName: string;
  readonly side: "A" | "B";
  readonly qiLow: boolean;
  readonly lang: SupportedUiLocale;
  readonly liveArtStats?: ReadonlyMap<string, LiveArtSlotStats>;
  readonly activeFilterArtId?: string | null;
  readonly onToggleArtFilter?: ((side: "A" | "B", artId: string, label: string) => void) | undefined;
  readonly onClick?: () => void;
}

interface Pt {
  readonly x: number;
  readonly y: number;
}

function nodePosition(idx: number, total: number, observedOnly: boolean): Pt {
  const n = Math.max(1, total);
  if (observedOnly) {
    if (n === 1) return { x: 200, y: 162 };
    if (n === 2) return idx === 0 ? { x: 132, y: 162 } : { x: 268, y: 162 };
    if (n === 3) {
      const arc: readonly Pt[] = [
        { x: 200, y: 92 },
        { x: 118, y: 208 },
        { x: 282, y: 208 },
      ];
      return arc[idx] ?? { x: 200, y: 162 };
    }
    const ang = -Math.PI * 0.5 + (idx / n) * Math.PI * 2;
    return { x: Math.round(200 + Math.cos(ang) * 102), y: Math.round(164 + Math.sin(ang) * 86) };
  }
  const serpent: readonly Pt[] = [
    { x: 86, y: 182 },
    { x: 164, y: 196 },
    { x: 244, y: 158 },
    { x: 322, y: 186 },
  ];
  if (n <= 4 && serpent[idx] !== undefined) return serpent[idx]!;
  const span = 280;
  const x = 60 + (idx / Math.max(1, n - 1)) * span;
  const y = 166 + (idx % 2 === 0 ? -24 : 26);
  return { x, y };
}

function buildNodeTooltip(
  side: "A" | "B",
  ownerName: string,
  node: MiniFormationNode,
  observedOnly: boolean,
  lang: SupportedUiLocale,
  liveStats?: LiveArtSlotStats,
) {
  const key = `ui:fight:formnode:${side}:${node.id}:${node.artId ?? "empty"}`;
  const artTitle =
    node.artName && node.artName.length > 0
      ? node.artName
      : node.locked === true
        ? trFight(lang, `Locked Slot ${node.id + 1}`, `Ô Khóa ${node.id + 1}`, `锁定阵眼 ${node.id + 1}`)
        : trFight(lang, `Open Slot ${node.id + 1}`, `Ô Trống ${node.id + 1}`, `空闲阵眼 ${node.id + 1}`);
  const subtitle = observedOnly
    ? trFight(lang, `${ownerName} · Observed Art`, `${ownerName} · Pháp Thuật Đã Thấy`, `${ownerName} · 已观测法术`)
    : node.locked === true
      ? trFight(lang, "Locked Formation Socket", "Ô Trận Chưa Mở Khóa", "未解锁阵眼")
      : node.artId !== null
        ? trFight(lang, `Slot ${node.id + 1} · Assigned Art`, `Ô ${node.id + 1} · Đã Gắn Chiêu`, `阵眼 ${node.id + 1} · 已装配`)
        : trFight(lang, `Slot ${node.id + 1} · Unlocked Empty`, `Ô ${node.id + 1} · Đã Mở (Trống)`, `阵眼 ${node.id + 1} · 已解锁（空）`);
  const details: string[] = [];
  if (liveStats !== undefined) {
    const meta: string[] = [];
    if (liveStats.cooldownSec !== null) meta.push(trFight(lang, `CD ${liveStats.cooldownSec.toFixed(1)}s`, `Hồi ${liveStats.cooldownSec.toFixed(1)}s`, `冷却 ${liveStats.cooldownSec.toFixed(1)}秒`));
    if (liveStats.qiCost !== null) meta.push(trFight(lang, `Qi ${liveStats.qiCost}`, `Linh ${liveStats.qiCost}`, `耗灵 ${liveStats.qiCost}`));
    if (liveStats.element) meta.push(liveStats.element);
    if (liveStats.dtype) meta.push(liveStats.dtype);
    if (meta.length > 0) details.push(meta.join(" · "));
    if (liveStats.ruleText) details.push(liveStats.ruleText);
    details.push(
      trFight(
        lang,
        `Fired ${liveStats.firedCount} · Damage ${liveStats.damageSoFar.toLocaleString()} · Charge ${liveStats.chargePct}%`,
        `Đã tung ${liveStats.firedCount} · Sát thương ${liveStats.damageSoFar.toLocaleString()} · Tụ lực ${liveStats.chargePct}%`,
        `已施放 ${liveStats.firedCount} · 伤害 ${liveStats.damageSoFar.toLocaleString()} · 充能 ${liveStats.chargePct}%`,
      ),
    );
    if (liveStats.stepMax > 0) {
      details.push(trFight(lang, `Step ${liveStats.stepCur}/${liveStats.stepMax}`, `Bước ${liveStats.stepCur}/${liveStats.stepMax}`, `阶数 ${liveStats.stepCur}/${liveStats.stepMax}`));
    }
    if (liveStats.empowered) {
      details.push(trFight(lang, "Empowered for next firing", "Đang cường hóa cho lần tung kế", "下次施放蓄势强化"));
    }
    if (liveStats.holdReason) {
      details.push(trFight(lang, `Held: ${liveStats.holdReason}`, `Bị giữ: ${liveStats.holdReason}`, `受阻：${liveStats.holdReason}`));
    }
  }
  if (!observedOnly && node.polarity) {
    const polLabel = node.polarity === "plus"
      ? trFight(lang, "Yang (+)", "Dương (+)", "阳 (+)")
      : trFight(lang, "Yin (−)", "Âm (−)", "阴 (−)");
    details.push(trFight(lang, `Polarity: ${polLabel}`, `Cực tính: ${polLabel}`, `阴阳：${polLabel}`));
  }
  if (!observedOnly && node.condition && node.condition.length > 0) {
    details.push(trFight(lang, `Trigger: ${formatConditionLabel(node.condition, lang)}`, `Điều kiện: ${formatConditionLabel(node.condition, lang)}`, `触发：${formatConditionLabel(node.condition, lang)}`));
  }
  if (node.artId !== null) {
    details.push(trFight(lang, "Click to filter Fight Log.", "Nhấp để lọc Nhật Ký Đấu.", "点击筛选战报。"));
  } else {
    details.push(
      node.locked === true
        ? trFight(lang, "Raise this diagram level to unlock this socket.", "Nâng cấp trận đồ để mở khóa ô này.", "提升阵图等级以解锁该阵眼。")
        : trFight(lang, "Open Formation Editor to assign a combat art.", "Mở Trình Sửa Trận để gắn pháp thuật.", "打开阵法编辑以装配法术。"),
    );
  }
  return { key, tip: buildInlineTooltip(key, artTitle, details.join("\n"), subtitle) };
}

/** Full-height v1-parity Formation Board diagram for Side A or honest Observed Arts for Side B. */
export function MiniFormationBoard({
  preview,
  ownerName,
  side,
  qiLow,
  lang,
  liveArtStats,
  activeFilterArtId = null,
  onToggleArtFilter,
  onClick,
}: MiniFormationBoardProps) {
  const mirror = side === "B";
  const clipPrefix = `ttd-mini-node-${side}`;
  const displayNodes = buildFormationDisplayNodes(preview, side);
  const firstArtNodeId = displayNodes.find((n) => n.artId !== null)?.id ?? -1;

  const headerText = preview.observedOnly
    ? `${preview.name} · ${preview.badgeText}`
    : `${trFight(lang, "FORMATION", "TRẬN ĐỒ", "阵图")} · ${preview.name} · ${trFight(lang, `laid ${preview.fillPct} %`, `đặt ${preview.fillPct} %`, `已布 ${preview.fillPct} %`)}`;

  return (
    <div
      className="ttd-fight-form-board"
      style={{ cursor: onClick ? "pointer" : "default" }}
      onClick={onClick}
      role={onClick ? "button" : undefined}
      tabIndex={onClick ? 0 : undefined}
      onKeyDown={
        onClick
          ? (ev) => {
              if (ev.key === "Enter" || ev.key === " ") {
                ev.preventDefault();
                onClick();
              }
            }
          : undefined
      }
      data-testid={`mini-formation-${side.toLowerCase()}`}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          flexDirection: mirror ? "row-reverse" : "row",
          justifyContent: "space-between",
          gap: 6,
        }}
      >
        <span
          className="ttd-heading-on-wood"
          style={{
            fontSize: "var(--ttd-text-compact)",
            fontWeight: 600,
            color: "var(--ttd-brass-bright)",
            letterSpacing: "0.03em",
            whiteSpace: "nowrap",
            overflow: "hidden",
            textOverflow: "ellipsis",
          }}
        >
          {headerText}
        </span>
        {onClick && (
          <button
            type="button"
            className="ttd-wood-btn"
            style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)", opacity: 0.88 }}
            onClick={(ev) => {
              ev.stopPropagation();
              onClick();
            }}
            data-testid="btn-fight-formation"
          >
            {trFight(lang, "Edit", "Sửa", "编辑")}
          </button>
        )}
      </div>

      <div className="ttd-fight-form-canvas-box">
        <img src={WATERMARK_BAGUA_URL} alt="" className="ttd-fight-bagua-wm" aria-hidden="true" />

        <div
          style={{
            position: "absolute",
            top: 6,
            right: 6,
            padding: "2px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-fight-plate-border)",
            backgroundColor: "var(--ttd-recess)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            zIndex: 2,
            pointerEvents: "none",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          {preview.powerBadgeText}
        </div>

        <svg
          viewBox="0 0 400 310"
          role="img"
          aria-label={`${ownerName} — ${preview.name}`}
          style={{ width: "100%", height: "100%", display: "block", position: "relative", zIndex: 1 }}
        >
          <defs>
            {displayNodes.map((node, idx) => {
              const p = nodePosition(idx, displayNodes.length, preview.observedOnly);
              return (
                <clipPath key={node.id} id={`${clipPrefix}-${node.id}`}>
                  <circle cx={p.x} cy={p.y} r={31} />
                </clipPath>
              );
            })}
          </defs>

          <path
            d="M 8 17 L 8 8 L 17 8 M 383 8 L 392 8 L 392 17 M 8 293 L 8 302 L 17 302 M 383 302 L 392 302 L 392 293"
            fill="none"
            stroke="var(--ttd-brass-bright)"
            strokeWidth={1.4}
            strokeOpacity={0.65}
          />

          <circle cx={200} cy={162} r={126} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={1} strokeOpacity={0.34} />
          <circle cx={200} cy={162} r={84} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={0.9} strokeDasharray="5 5" strokeOpacity={0.32} />
          <circle cx={200} cy={162} r={44} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={0.8} strokeOpacity={0.22} />

          {!preview.observedOnly && displayNodes.map((node, idx) => {
            const p0 = nodePosition(idx, displayNodes.length, false);
            return node.feedsTo.map((tId) => {
              const tIdx = displayNodes.findIndex((n) => n.id === tId);
              if (tIdx < 0) return null;
              const p1 = nodePosition(tIdx, displayNodes.length, false);
              const mx = (p0.x + p1.x) * 0.5;
              const my = (p0.y + p1.y) * 0.5 - 22;
              return (
                <path
                  key={`${node.id}-${tId}`}
                  d={`M ${p0.x} ${p0.y} Q ${mx} ${my} ${p1.x} ${p1.y}`}
                  fill="none"
                  stroke="var(--ttd-player-wood)"
                  strokeWidth={2.4}
                  strokeOpacity={0.72}
                />
              );
            });
          })}

          {displayNodes.length === 0 && (
            <text
              x={200}
              y={168}
              textAnchor="middle"
              fill="var(--ttd-bone-muted)"
              fontSize={13}
              fontFamily="var(--ttd-font-body)"
            >
              {preview.badgeText}
            </text>
          )}

          {displayNodes.map((node, idx) => {
            const pos = nodePosition(idx, displayNodes.length, preview.observedOnly);
            const isLocked = node.locked === true;
            const isUnlockedEmpty = !isLocked && node.artId === null;
            const showNoQi = qiLow && node.id === firstArtNodeId && node.artId !== null;
            const isFiltered = node.artId !== null && activeFilterArtId === node.artId;
            const ringColor = isFiltered
              ? "var(--ttd-gold-tab)"
              : showNoQi
                ? "var(--ttd-fight-no-qi-fg)"
                : isLocked
                  ? "var(--ttd-brass-dim)"
                  : isUnlockedEmpty
                    ? "var(--ttd-brass-bright)"
                    : node.polarity === "plus"
                      ? "var(--ttd-jade)"
                      : "var(--ttd-brass-bright)";
            const radius = displayNodes.length > 4 ? 28 : 34;
            const liveStats = node.artId !== null ? liveArtStats?.get(node.artId) : undefined;
            const { key: tipKey, tip } = buildNodeTooltip(side, ownerName, node, preview.observedOnly, lang, liveStats);
            return (
              <g
                key={node.id}
                tabIndex={0}
                role={node.artId !== null ? "button" : "note"}
                aria-label={tip.title}
                style={{ cursor: node.artId !== null ? "pointer" : "help" }}
                data-testid={`mini-formation-node-${side.toLowerCase()}-${node.id}`}
                data-filtered={isFiltered ? "true" : "false"}
                onClick={(ev) => {
                  ev.stopPropagation();
                  if (node.artId !== null && onToggleArtFilter !== undefined) {
                    onToggleArtFilter(side, node.artId, node.artName || node.artId);
                  }
                }}
                onMouseEnter={(ev) => {
                  const r = ev.currentTarget.getBoundingClientRect();
                  hoverWindowTooltip(tipKey, r.left, r.top, tip);
                }}
                onMouseLeave={() => leaveWindowTooltip()}
                onFocus={(ev) => {
                  const r = ev.currentTarget.getBoundingClientRect();
                  hoverWindowTooltip(tipKey, r.left, r.top, tip);
                }}
                onBlur={() => leaveWindowTooltip()}
                onKeyDown={(ev) => {
                  if (isImeComposingEvent(ev.nativeEvent)) return;
                  const allowQ = getCachedPersistedSettings().letter_hotkeys !== false;
                  if (ev.key === "F2" || ((ev.key === "q" || ev.key === "Q") && allowQ)) {
                    ev.preventDefault();
                    ev.stopPropagation();
                    const r = ev.currentTarget.getBoundingClientRect();
                    openWindowTooltipImmediate(tipKey, r.left, r.top, tip);
                  }
                }}
              >
                <circle
                  cx={pos.x}
                  cy={pos.y}
                  r={radius}
                  fill={isUnlockedEmpty ? "var(--ttd-lacquer-deep)" : "var(--ttd-recess)"}
                  fillOpacity={isLocked ? 0.58 : 0.94}
                  stroke={ringColor}
                  strokeWidth={isLocked ? 1.6 : isUnlockedEmpty ? 1.8 : 2.4}
                  strokeDasharray={isLocked ? "4 5" : isUnlockedEmpty ? "2 3" : undefined}
                />
                {!isLocked && node.artId !== null && (
                  <circle
                    cx={pos.x}
                    cy={pos.y}
                    r={radius - 3}
                    fill="none"
                    stroke="var(--ttd-brass-bright)"
                    strokeWidth={1}
                    strokeOpacity={0.55}
                  />
                )}
                {node.artId ? (
                  <image
                    href={artIconUrl(node.artId)}
                    x={pos.x - (radius - 3)}
                    y={pos.y - (radius - 3)}
                    width={(radius - 3) * 2}
                    height={(radius - 3) * 2}
                    clipPath={`url(#${clipPrefix}-${node.id})`}
                    preserveAspectRatio="xMidYMid slice"
                    onError={(ev) => {
                      ev.currentTarget.setAttribute("href", SYM_FORMATION_ICON);
                    }}
                  />
                ) : (
                  <text
                    x={pos.x}
                    y={pos.y + 5}
                    textAnchor="middle"
                    fill={isLocked ? "var(--ttd-bone-muted)" : "var(--ttd-gold-text)"}
                    fontSize={13}
                    fontWeight={600}
                    fontFamily="var(--ttd-font-body)"
                  >
                    {node.label}
                  </text>
                )}

                {showNoQi && (
                  <g>
                    <rect
                      x={pos.x - 26}
                      y={pos.y + 20}
                      width={52}
                      height={17}
                      rx={3}
                      fill="var(--ttd-fight-no-qi-bg)"
                      stroke="var(--ttd-fight-no-qi-fg)"
                      strokeWidth={1.2}
                    />
                    <text
                      x={pos.x}
                      y={pos.y + 32}
                      textAnchor="middle"
                      fill="var(--ttd-gold-text)"
                      fontSize={11}
                      fontWeight={700}
                    >
                      {trFight(lang, "No Qi", "Cạn Linh", "无灵")}
                    </text>
                  </g>
                )}

                {!preview.observedOnly && node.polarity.length > 0 && (
                  <g>
                    <circle cx={pos.x + 24} cy={pos.y - 24} r={9} fill="var(--ttd-recess)" stroke={ringColor} strokeWidth={1.4} />
                    <text x={pos.x + 24} y={pos.y - 20} textAnchor="middle" fill={ringColor} fontSize={12} fontWeight={700}>
                      {node.polarity === "plus" ? "+" : "−"}
                    </text>
                  </g>
                )}
              </g>
            );
          })}
        </svg>
      </div>
    </div>
  );
}
