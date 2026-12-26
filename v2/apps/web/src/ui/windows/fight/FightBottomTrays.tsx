/**
 * Exact v1 mirrored bottom dual combat dashboard (`04_combat.png`):
 * - Outer Left & Outer Right: compact live Formation Boards (`FORMATION · <Name>`)
 *   with SVG circular art nodes, feed links, polarity markers, and `Formation Power +N`.
 * - Inner Left & Inner Right: 2×2 dark-Rosewood trays (`WARDS`, `ITEMS`, `BUFFS`, `DEBUFFS`)
 *   with real icon chips + bottom `Ward | Block | Evade | Crit` stat strip.
 */

import type { CSSProperties } from "react";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import {
  KEYFRET_STRIP_URL,
  SYM_FORMATION_ICON,
  artIconUrl,
  type FighterTraySummary,
  type MiniFormationPreview,
  type TrayChip,
} from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";

export interface FightBottomTraysProps {
  readonly sideAName: string;
  readonly sideBName: string;
  readonly trayA: FighterTraySummary;
  readonly trayB: FighterTraySummary;
  readonly formationA: MiniFormationPreview;
  readonly formationB: MiniFormationPreview;
  readonly qiLowA: boolean;
  readonly qiLowB: boolean;
  readonly onOpenFormationEditor: () => void;
}

const DASHBOARD_STYLE: CSSProperties = {
  position: "relative",
  height: 170,
  flexShrink: 0,
  display: "grid",
  gridTemplateColumns: "1fr 1fr",
  gap: 8,
  padding: "10px 10px 6px 10px",
  backgroundColor: "var(--ttd-lacquer-deep)",
  borderTop: "2px solid var(--ttd-brass-bright)",
  boxShadow: "inset 0 2px 10px var(--ttd-shadow)",
  zIndex: 18,
  overflow: "hidden",
};

const KEYFRET_BAR_STYLE: CSSProperties = {
  position: "absolute",
  top: 0,
  left: 0,
  right: 0,
  height: 6,
  backgroundImage: `url("${KEYFRET_STRIP_URL}")`,
  backgroundRepeat: "repeat-x",
  backgroundSize: "auto 16px",
  backgroundPosition: "0 -4px",
  opacity: 0.9,
  pointerEvents: "none",
};

const HALF_GRID_LEFT: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "0.92fr 1.08fr",
  gap: 6,
  minWidth: 0,
  minHeight: 0,
};

const HALF_GRID_RIGHT: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "1.08fr 0.92fr",
  gap: 6,
  minWidth: 0,
  minHeight: 0,
};

const BOARD_CARD_STYLE: CSSProperties = {
  position: "relative",
  display: "flex",
  flexDirection: "column",
  minWidth: 0,
  minHeight: 0,
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  padding: "4px 6px",
  overflow: "hidden",
};

const TRAY_STACK_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 4,
  minWidth: 0,
  minHeight: 0,
};

const TRAY_GRID_STYLE: CSSProperties = {
  flex: 1,
  display: "grid",
  gridTemplateColumns: "1fr 1fr",
  gridTemplateRows: "1fr 1fr",
  gap: 4,
  minHeight: 0,
};

const TRAY_BOX_STYLE: CSSProperties = {
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-recess)",
  padding: "2px 5px 3px 5px",
  display: "flex",
  flexDirection: "column",
  minWidth: 0,
  overflow: "hidden",
};

const TRAY_LABEL_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  letterSpacing: "0.06em",
  color: "var(--ttd-brass)",
  textTransform: "uppercase",
  lineHeight: 1.2,
  marginBottom: 2,
  display: "flex",
  justifyContent: "space-between",
  alignItems: "center",
};

const STAT_STRIP_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(4, 1fr)",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-elevated)",
  padding: "2px 4px",
  gap: 4,
  fontVariantNumeric: "tabular-nums",
};

function chipBorderColor(tone: TrayChip["tone"]): string {
  if (tone === "debuff") return "var(--ttd-cinnabar-light)";
  if (tone === "buff") return "var(--ttd-jade)";
  if (tone === "ward") return "var(--ttd-player-wood)";
  return "var(--ttd-brass-bright)";
}

function TrayCell({
  title,
  chips,
  emptySlots,
  alignRight,
}: {
  readonly title: string;
  readonly chips: readonly TrayChip[];
  readonly emptySlots: number;
  readonly alignRight?: boolean;
}) {
  const blanks = Math.max(0, emptySlots - chips.length);
  return (
    <div style={TRAY_BOX_STYLE}>
      <div style={{ ...TRAY_LABEL_STYLE, justifyContent: alignRight ? "flex-end" : "space-between" }}>
        <span>{title}</span>
      </div>
      <div
        style={{
          flex: 1,
          display: "flex",
          flexWrap: "nowrap",
          alignItems: "center",
          justifyContent: alignRight ? "flex-end" : "flex-start",
          gap: 4,
          overflow: "hidden",
        }}
      >
        {chips.map((c) => (
          <div
            key={c.id}
            title={c.label}
            style={{
              position: "relative",
              width: 30,
              height: 30,
              flexShrink: 0,
              borderRadius: 3,
              border: `1px solid ${chipBorderColor(c.tone)}`,
              backgroundColor: "var(--ttd-lacquer-deep)",
              overflow: "hidden",
            }}
          >
            <img
              src={c.iconUrl}
              alt={c.label}
              width={28}
              height={28}
              style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
              onError={(ev) => {
                if (!ev.currentTarget.src.endsWith(c.fallbackUrl)) {
                  ev.currentTarget.src = c.fallbackUrl;
                }
              }}
            />
            {c.count > 1 && (
              <span
                style={{
                  position: "absolute",
                  right: 1,
                  bottom: 0,
                  padding: "0 2px",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-recess)",
                  color: "var(--ttd-gold-text)",
                  fontSize: "var(--ttd-text-xs)",
                  lineHeight: 1.1,
                  fontWeight: 700,
                  fontVariantNumeric: "tabular-nums",
                }}
              >
                {c.count}
              </span>
            )}
          </div>
        ))}
        {Array.from({ length: blanks }, (_, idx) => (
          <div
            key={`empty-${idx}`}
            aria-hidden="true"
            style={{
              width: 30,
              height: 30,
              flexShrink: 0,
              borderRadius: 3,
              border: "1px dashed var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-lacquer-deep)",
              opacity: 0.65,
            }}
          />
        ))}
      </div>
    </div>
  );
}

function miniNodePos(idx: number, total: number, mirror: boolean): { readonly x: number; readonly y: number } {
  if (mirror && total === 3) {
    // Three-flower crown triangle matching right side of 04_combat.png (clear of Formation Power pill).
    const pts = [
      { x: 102, y: 34 },
      { x: 76, y: 74 },
      { x: 132, y: 74 },
    ] as const;
    return pts[idx] ?? { x: 108, y: 54 };
  }
  const n = Math.max(1, total);
  const span = Math.min(184, n * 58);
  const startX = 114 - span * 0.5 + span / (n * 2);
  const x = startX + (idx / Math.max(1, n)) * span;
  const wave = idx % 2 === 0 ? -9 : 13;
  return { x, y: 56 + wave };
}

function MiniFormationCard({
  preview,
  ownerName,
  side,
  qiLow,
  lang,
  onClick,
}: {
  readonly preview: MiniFormationPreview;
  readonly ownerName: string;
  readonly side: "A" | "B";
  readonly qiLow: boolean;
  readonly lang: SupportedUiLocale;
  readonly onClick?: () => void;
}) {
  const mirror = side === "B";
  const clipPrefix = `ttd-mini-node-${side}`;
  return (
    <div
      style={{
        ...BOARD_CARD_STYLE,
        cursor: onClick ? "pointer" : "default",
      }}
      onClick={onClick}
      role={onClick ? "button" : undefined}
      tabIndex={onClick ? 0 : undefined}
      onKeyDown={onClick ? (ev) => { if (ev.key === "Enter" || ev.key === " ") { ev.preventDefault(); onClick(); } } : undefined}
      title={`${ownerName} — ${preview.name}`}
      data-testid={`mini-formation-${side.toLowerCase()}`}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 4 }}>
        <span
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-brass)",
            letterSpacing: "0.04em",
            whiteSpace: "nowrap",
            overflow: "hidden",
            textOverflow: "ellipsis",
            textTransform: "uppercase",
          }}
        >
          {trFight(lang, "FORMATION", "TRẬN ĐỒ", "阵图")} · {preview.name} · {preview.fillPct}%
        </span>
        {onClick && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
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

      <div style={{ flex: 1, position: "relative", minHeight: 0, marginTop: 2 }}>
        <div
          style={{
            position: "absolute",
            top: 2,
            right: 2,
            padding: "1px 5px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-recess)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            zIndex: 2,
            pointerEvents: "none",
          }}
        >
          {preview.badgeText}
        </div>

        <svg viewBox="0 0 240 100" style={{ width: "100%", height: "100%", display: "block" }} aria-hidden="true">
          <defs>
            {preview.nodes.map((node) => (
              <clipPath key={node.id} id={`${clipPrefix}-${node.id}`}>
                <circle cx={miniNodePos(node.id, preview.nodes.length, mirror).x} cy={miniNodePos(node.id, preview.nodes.length, mirror).y} r={16} />
              </clipPath>
            ))}
          </defs>

          <ellipse cx={120} cy={52} rx={78} ry={38} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={1} />
          <ellipse cx={120} cy={52} rx={48} ry={24} fill="none" stroke="var(--ttd-brass-dim)" strokeWidth={0.8} strokeDasharray="3 3" />

          {preview.nodes.map((node) => {
            const p0 = miniNodePos(node.id, preview.nodes.length, mirror);
            return node.feedsTo.map((tId) => {
              const target = preview.nodes.find((n) => n.id === tId);
              if (!target) return null;
              const p1 = miniNodePos(target.id, preview.nodes.length, mirror);
              const mx = (p0.x + p1.x) * 0.5;
              const my = (p0.y + p1.y) * 0.5 - 10;
              return (
                <path
                  key={`${node.id}-${tId}`}
                  d={`M ${p0.x} ${p0.y} Q ${mx} ${my} ${p1.x} ${p1.y}`}
                  fill="none"
                  stroke={side === "A" ? "var(--ttd-player-wood)" : "var(--ttd-jade)"}
                  strokeWidth={1.6}
                  strokeOpacity={0.78}
                />
              );
            });
          })}

          {preview.nodes.map((node, idx) => {
            const pos = miniNodePos(node.id, preview.nodes.length, mirror);
            const ringColor = qiLow && idx === 0 && node.artId !== null ? "var(--ttd-cinnabar-light)" : node.polarity === "plus" ? "var(--ttd-jade)" : node.polarity === "minus" ? "var(--ttd-brass-bright)" : "var(--ttd-player-wood)";
            return (
              <g key={node.id}>
                <circle cx={pos.x} cy={pos.y} r={18} fill="var(--ttd-recess)" stroke={ringColor} strokeWidth={2} />
                {node.artId ? (
                  <image
                    href={artIconUrl(node.artId)}
                    x={pos.x - 16}
                    y={pos.y - 16}
                    width={32}
                    height={32}
                    clipPath={`url(#${clipPrefix}-${node.id})`}
                    preserveAspectRatio="xMidYMid slice"
                    onError={(ev) => {
                      ev.currentTarget.setAttribute("href", SYM_FORMATION_ICON);
                    }}
                  />
                ) : (
                  <text x={pos.x} y={pos.y + 4} textAnchor="middle" fill="var(--ttd-bone)" fontSize={10} fontFamily="var(--ttd-font-body)">
                    {node.label}
                  </text>
                )}
                {qiLow && idx === 0 && node.artId !== null && (
                  <g>
                    <rect x={pos.x - 22} y={pos.y + 9} width={44} height={14} rx={2} fill="var(--ttd-cinnabar)" stroke="var(--ttd-cinnabar-light)" strokeWidth={0.8} />
                    <text x={pos.x} y={pos.y + 19.5} textAnchor="middle" fill="var(--ttd-gold-text)" fontSize={10} fontWeight={700}>
                      {trFight(lang, "No Qi", "Cạn Linh", "无灵")}
                    </text>
                  </g>
                )}
                {!preview.observedOnly && (
                  <>
                    <circle cx={pos.x + 13} cy={pos.y - 13} r={7.5} fill="var(--ttd-recess)" stroke={ringColor} strokeWidth={1.2} />
                    <text x={pos.x + 13} y={pos.y - 9.5} textAnchor="middle" fill={ringColor} fontSize={10} fontWeight={700}>
                      {node.polarity === "plus" ? "+" : node.polarity === "minus" ? "−" : "?"}
                    </text>
                  </>
                )}
              </g>
            );
          })}
        </svg>
      </div>
    </div>
  );
}

function StatStrip({ tray, lang }: { readonly tray: FighterTraySummary; readonly lang: SupportedUiLocale }) {
  const cells = [
    [trFight(lang, "Ward", "Hộ thuẫn", "护盾"), String(tray.wardStat)],
    [trFight(lang, "Block", "Chặn", "格挡"), tray.blockStat.toFixed(2)],
    [trFight(lang, "Evade", "Né", "闪避"), `${tray.evadePct}%`],
    [trFight(lang, "Crit", "Bạo", "暴击"), `${tray.critPct}%`],
  ] as const;
  return (
    <div style={STAT_STRIP_STYLE}>
      {cells.map(([label, val]) => (
        <div key={label} style={{ display: "flex", flexDirection: "column", alignItems: "center", lineHeight: 1.15 }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{label}</span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}>{val}</strong>
        </div>
      ))}
    </div>
  );
}

/** Dual bottom combat dashboard mirroring v1 `04_combat.png`. */
export function FightBottomTrays({
  sideAName,
  sideBName,
  trayA,
  trayB,
  formationA,
  formationB,
  qiLowA,
  qiLowB,
  onOpenFormationEditor,
}: FightBottomTraysProps) {
  const lang = useWindowLocale();
  const lblWards = trFight(lang, "WARDS", "HỘ THUẪN", "护盾");
  const lblItems = trFight(lang, "ITEMS", "VẬT PHẨM", "道具");
  const lblBuffs = trFight(lang, "BUFFS", "TĂNG ÍCH", "增益");
  const lblDebuffs = trFight(lang, "DEBUFFS", "BẤT LỢI", "减益");
  return (
    <section style={DASHBOARD_STYLE} aria-label={trFight(lang, "Combat formations and trays", "Trận đồ và khay chiến đấu", "阵图与斗法栏")} data-testid="fight-bottom-trays">
      <div style={KEYFRET_BAR_STYLE} aria-hidden="true" />

      {/* Left Side (Player / Side A): Outer Formation Board + Inner 2x2 Trays */}
      <div style={HALF_GRID_LEFT}>
        <MiniFormationCard
          preview={formationA}
          ownerName={sideAName}
          side="A"
          qiLow={qiLowA}
          lang={lang}
          onClick={onOpenFormationEditor}
        />
        <div style={TRAY_STACK_STYLE}>
          <div style={TRAY_GRID_STYLE}>
            <TrayCell title={lblWards} chips={trayA.wards} emptySlots={2} />
            <TrayCell title={lblItems} chips={trayA.items} emptySlots={2} />
            <TrayCell title={lblBuffs} chips={trayA.buffs} emptySlots={3} />
            <TrayCell title={lblDebuffs} chips={trayA.debuffs} emptySlots={3} />
          </div>
          <StatStrip tray={trayA} lang={lang} />
        </div>
      </div>

      {/* Right Side (Foe / Side B, mirrored): Inner 2x2 Trays + Outer Formation Board */}
      <div style={HALF_GRID_RIGHT}>
        <div style={TRAY_STACK_STYLE}>
          <div style={TRAY_GRID_STYLE}>
            <TrayCell title={lblItems} chips={trayB.items} emptySlots={2} alignRight />
            <TrayCell title={lblWards} chips={trayB.wards} emptySlots={2} alignRight />
            <TrayCell title={lblDebuffs} chips={trayB.debuffs} emptySlots={3} alignRight />
            <TrayCell title={lblBuffs} chips={trayB.buffs} emptySlots={3} alignRight />
          </div>
          <StatStrip tray={trayB} lang={lang} />
        </div>
        <MiniFormationCard
          preview={formationB}
          ownerName={sideBName}
          side="B"
          qiLow={qiLowB}
          lang={lang}
        />
      </div>
    </section>
  );
}
