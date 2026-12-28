/**
 * Timestamped Fight Log drawer toggled by `Fight Log (L)` or hotkey `L` (`V06` P1-10).
 *
 * Matches v1 `fight_log_view.gd`: click-to-dismiss dark backdrop scrim,
 * centered `clamp(700px, 40vw, 780px)` x `78%` `.ttd-kit-frame-window` parchment frame,
 * `divider_brass_filigree.png`, filter bar + Summary/Full toggle, `2px` side-color stripe,
 * collapsible `Talismans Used` footer, and `Close Log` button.
 */

import { useEffect, useMemo, useState, type CSSProperties } from "react";
import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import { isCompanionHitRow, isCritRow, postMitigationDamage } from "../../../audio/combat_row_state.js";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import {
  SYM_FORMATION_ICON,
  artIconUrl,
  hasArtIcon,
  prettySlug,
  resolveChannelSymbolId,
} from "./fight_dashboard_data.js";
import { HitBreakdownPanel } from "./HitBreakdownPanel.js";
import { trFight } from "./fight_l10n.js";
import { formatFightLogEntryText } from "./fight_screen_helpers.js";
import { FIGHT_LOG_MODE_TOGGLE_EVENT } from "./use_fight_playback.js";

export interface FightLogArtFilter {
  readonly side: "A" | "B";
  readonly artId: string;
  readonly label: string;
}

export interface FightLogDrawerProps {
  readonly playback: FightPlaybackView | null;
  readonly tMs: number;
  readonly artFilter?: FightLogArtFilter | null;
  readonly onClearArtFilter?: () => void;
  readonly onSeekMs: (ms: number) => void;
  readonly onClose: () => void;
}

type LogCategory = "all" | "hits" | "arts" | "wards" | "status";

const HEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  padding: "7px 12px",
  backgroundColor: "var(--ttd-lacquer-header)",
  color: "var(--ttd-gold-text)",
};

const WINDOW_CENTER_STYLE: CSSProperties = {
  left: "50%",
};

function matchesLogCategory(row: LogRowDto, cat: LogCategory): boolean {
  if (cat === "all") return true;
  if (cat === "hits") {
    return (
      row.kind === "hit" ||
      row.kind === "soul" ||
      row.kind === "tick" ||
      row.kind === "reflect" ||
      row.kind === "return" ||
      row.kind === "fatigue" ||
      row.kind === "down"
    );
  }
  if (cat === "arts") return row.kind === "art" || row.kind === "empower" || row.kind === "step";
  if (cat === "wards") {
    return (
      row.kind === "tal_ward" ||
      (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise"))
    );
  }
  return row.kind === "status" || row.kind === "cleanse" || row.kind === "evade" || row.kind === "heal";
}

function isSummaryRow(row: LogRowDto): boolean {
  return (
    row.kind === "hit" ||
    row.kind === "soul" ||
    row.kind === "down" ||
    row.kind === "cull" ||
    row.kind === "tal_ward" ||
    row.kind === "fatigue"
  );
}

function resolveLogRowSymbolId(row: LogRowDto): string {
  if (row.kind === "hit") {
    if (isCritRow(row)) return "sym_crit";
    if (isCompanionHitRow(row)) return "sym_beast";
    const hk = row.hit_kind.trim().toLowerCase();
    if (hk && hk !== "normal" && hk !== "hit") return resolveChannelSymbolId(hk);
    return "dmg_physical";
  }
  if (row.kind === "soul") return "dmg_soul";
  if (row.kind === "tal_ward" || (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise"))) return "sym_ward";
  if (row.kind === "evade") return "sym_dodge";
  if (row.kind === "heal" || row.kind === "cleanse") return "sym_regen";
  if (row.kind === "fatigue" || row.kind === "down" || row.kind === "cull") return "sym_warning";
  if (row.kind === "art") return "sym_formation";
  if (row.kind === "pb_start" || row.kind === "pb_interrupt") return "sym_talisman";
  if (row.kind === "reflect" || row.kind === "return") return "dmg_force";
  return "sym_dao_mark";
}

function LogRowEventIcon({ row }: { readonly row: LogRowDto }) {
  if ((row.kind === "art" || row.kind === "hit") && hasArtIcon(row.name)) {
    return (
      <img
        src={artIconUrl(row.name)}
        alt=""
        aria-hidden="true"
        width={14}
        height={14}
        decoding="sync"
        style={{ width: 14, height: 14, borderRadius: 2, objectFit: "cover", flexShrink: 0 }}
        onError={(ev) => {
          ev.currentTarget.src = SYM_FORMATION_ICON;
        }}
      />
    );
  }
  return <InlineSymbol id={resolveLogRowSymbolId(row)} size={14} style={{ verticalAlign: "middle" }} />;
}

export function FightLogDrawer({
  playback,
  tMs,
  artFilter = null,
  onClearArtFilter,
  onSeekMs,
  onClose,
}: FightLogDrawerProps) {
  const lang = useWindowLocale();
  const [category, setCategory] = useState<LogCategory>("all");
  // v1 parity (`fight_screen.gd:182`): default Fight Log to Summary mode (`true`).
  const [summaryMode, setSummaryMode] = useState(true);
  const [selectedBreakdownRow, setSelectedBreakdownRow] = useState<LogRowDto | null>(null);
  const [talismansExpanded, setTalismansExpanded] = useState(false);

  useEffect(() => {
    const onToggleMode = (): void => setSummaryMode((v) => !v);
    window.addEventListener(FIGHT_LOG_MODE_TOGGLE_EVENT, onToggleMode);
    return () => window.removeEventListener(FIGHT_LOG_MODE_TOGGLE_EVENT, onToggleMode);
  }, []);

  const nonPulseRows = useMemo(
    () => (playback?.log_rows ?? []).filter((r) => r.kind !== "pulse"),
    [playback],
  );
  const rows = useMemo(
    () =>
      nonPulseRows.filter((r) => {
        if (!matchesLogCategory(r, category)) return false;
        if (artFilter !== null) {
          const normArt = artFilter.artId.trim().toLowerCase();
          if (r.side !== artFilter.side) return false;
          return r.name.trim().toLowerCase() === normArt;
        }
        return !summaryMode || isSummaryRow(r);
      }),
    [artFilter, category, nonPulseRows, summaryMode],
  );
  const talismanEntries = useMemo(() => {
    const counts = new Map<string, { readonly label: string; readonly count: number }>();
    for (const r of nonPulseRows) {
      const low = r.name.toLowerCase();
      if (r.kind === "tal_ward" || r.hit_kind === "phu_bao" || low.startsWith("combat_belt:")) {
        const clean = r.name.replace(/^combat_belt:/i, "") || r.kind;
        const prev = counts.get(clean);
        counts.set(clean, { label: prettySlug(clean), count: (prev?.count ?? 0) + 1 });
      }
    }
    return Array.from(counts.values());
  }, [nonPulseRows]);

  const sideAName = playback?.side_a.name?.trim() || trFight(lang, "Fighter A", "Bên A", "甲修");
  const sideBName = playback?.side_b.name?.trim() || trFight(lang, "Fighter B", "Bên B", "乙修");
  const categories: readonly (readonly [LogCategory, string])[] = [
    ["all", trFight(lang, "All", "Tất cả", "全部")],
    ["hits", trFight(lang, "Hits", "Đòn đánh", "伤害")],
    ["arts", trFight(lang, "Arts", "Pháp thuật", "法术")],
    ["wards", trFight(lang, "Wards", "Hộ thuẫn", "护盾")],
    ["status", trFight(lang, "Status", "Trạng thái", "状态")],
  ];

  return (
    <div
      className="ttd-fight-log-scrim"
      onClick={onClose}
      data-testid="fight-log-scrim"
    >
      <aside
        className="ttd-kit-frame-window ttd-parchment-window ttd-fight-log-window"
        style={WINDOW_CENTER_STYLE}
        onClick={(ev) => ev.stopPropagation()}
        data-testid="fight-log-drawer"
        aria-label={trFight(lang, "Fight Log", "Nhật Ký Đấu", "战报")}
      >
        <div className="ttd-kit-frame-window-content">
          <div style={HEAD_STYLE}>
            <strong
              className="ttd-heading-on-wood"
              style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}
            >
              {trFight(lang, "Fight Log", "Nhật Ký Đấu", "战报")} ({rows.length})
            </strong>
            <button
              type="button"
              className="ttd-wood-btn"
              style={{ padding: "3px 10px", fontSize: "var(--ttd-text-xs)" }}
              onClick={onClose}
              data-testid="btn-fight-log-close"
            >
              {trFight(lang, "Close Log", "Đóng Nhật Ký", "关闭战报")}
            </button>
          </div>

          <div className="ttd-filigree-rule" aria-hidden="true" />

          <div
            style={{
              display: "flex",
              alignItems: "center",
              flexWrap: "wrap",
              gap: 5,
              padding: "6px 10px",
              borderBottom: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-base)",
            }}
          >
            {categories.map(([cat, label]) => (
              <button
                key={cat}
                type="button"
                className={`ttd-v1-tab ${category === cat ? "ttd-v1-tab-active" : ""}`}
                style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                onClick={() => setCategory(cat)}
                data-testid={`btn-fight-log-filter-${cat}`}
              >
                {label}
              </button>
            ))}
            <button
              type="button"
              className={`ttd-v1-tab ${summaryMode ? "ttd-v1-tab-active" : ""}`}
              style={{ marginLeft: "auto", minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              onClick={() => setSummaryMode((v) => !v)}
              data-testid="btn-fight-log-mode"
            >
              {summaryMode
                ? trFight(lang, "Summary", "Tóm tắt", "精简")
                : trFight(lang, "Full", "Đầy đủ", "完整")}
            </button>
          </div>

          {artFilter !== null && (
            <div
              data-testid="fight-log-art-filter-banner"
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                padding: "5px 10px",
                borderBottom: "1px solid var(--ttd-brass-line)",
                backgroundColor: "var(--ttd-row-paper-sel)",
                color: "var(--ttd-ink-dark)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <span>
                {trFight(lang, "Filtered to:", "Đang lọc theo:", "已筛选法术：")}{" "}
                <strong>{artFilter.label}</strong> ({artFilter.side === "A" ? sideAName : sideBName})
              </span>
              {onClearArtFilter !== undefined && (
                <button
                  type="button"
                  className="ttd-wood-btn"
                  style={{ padding: "1px 7px", fontSize: "var(--ttd-text-xs)" }}
                  data-testid="btn-fight-log-clear-art-filter"
                  onClick={onClearArtFilter}
                >
                  {trFight(lang, "Clear Filter", "Bỏ Lọc", "清除筛选")}
                </button>
              )}
            </div>
          )}

          {selectedBreakdownRow !== null && (
            <HitBreakdownPanel
              row={selectedBreakdownRow}
              attackerName={selectedBreakdownRow.side === "A" ? sideAName : sideBName}
              defenderName={selectedBreakdownRow.side === "A" ? sideBName : sideAName}
              lang={lang}
              onClose={() => setSelectedBreakdownRow(null)}
            />
          )}

          <div style={{ flex: 1, overflowY: "auto", padding: 8, display: "flex", flexDirection: "column", gap: 4 }}>
            {rows.length === 0 ? (
              <div style={{ padding: 12, color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-compact)" }}>
                {trFight(lang, "No combat events recorded.", "Chưa có diễn biến chiến đấu.", "暂无斗法记录。")}
              </div>
            ) : (
              rows.map((r) => {
                const isPast = r.t_ms <= tMs;
                const isDmg =
                  r.kind === "hit" ||
                  r.kind === "soul" ||
                  r.kind === "tick" ||
                  r.kind === "reflect" ||
                  r.kind === "return" ||
                  r.kind === "fatigue";
                const dmgVal = isDmg ? postMitigationDamage(r) : 0;
                const rawVal = r.values[0] !== undefined && r.values[0] > 0 ? Math.round(r.values[0]) : null;
                const metricText = isDmg
                  ? dmgVal > 0
                    ? String(Math.round(dmgVal))
                    : null
                  : r.kind === "heal" && rawVal !== null
                    ? `+${rawVal}`
                    : r.kind === "status" && rawVal !== null
                      ? `×${rawVal}`
                      : null;
                const metricColor =
                  r.kind === "heal" ? "var(--ttd-jade)" : isDmg ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)";
                const actorName = r.side === "A" ? sideAName : sideBName;
                const sideStripe = r.side === "A" ? "var(--ttd-fight-side-a)" : "var(--ttd-fight-side-b)";
                return (
                  <button
                    key={r.index}
                    type="button"
                    data-testid={`fight-log-row-${r.index}`}
                    onClick={() => {
                      onSeekMs(r.t_ms);
                      if (isDmg || r.kind === "hit" || r.kind === "soul" || r.kind === "tick") {
                        setSelectedBreakdownRow(r);
                      }
                    }}
                    style={{
                      display: "grid",
                      gridTemplateColumns: "46px 16px minmax(84px, 136px) 1fr auto",
                      alignItems: "center",
                      gap: 7,
                      textAlign: "left",
                      padding: "4px 8px",
                      borderRadius: 2,
                      border: "1px solid var(--ttd-parchment-border)",
                      borderLeft: `2px solid ${sideStripe}`,
                      backgroundColor: isPast ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                      color: "var(--ttd-ink-dark)",
                      fontSize: "var(--ttd-text-xs)",
                      fontFamily: "var(--ttd-font-body)",
                      opacity: isPast ? 1 : 0.72,
                      cursor: "pointer",
                    }}
                  >
                    <span style={{ color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                      {(r.t_ms / 1000).toFixed(1)}s
                    </span>
                    <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center" }} data-testid={`fight-log-icon-${r.index}`}>
                      <LogRowEventIcon row={r} />
                    </span>
                    <strong
                      style={{
                        color: r.side === "A" ? "var(--ttd-player-paper)" : "var(--ttd-foe-paper)",
                        overflow: "hidden",
                        textOverflow: "ellipsis",
                        whiteSpace: "nowrap",
                      }}
                    >
                      {actorName}
                    </strong>
                    <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {formatFightLogEntryText(r.kind, r.name, r.hit_kind, prettySlug)}
                    </span>
                    {metricText !== null && (
                      <strong style={{ color: metricColor, fontVariantNumeric: "tabular-nums" }}>
                        {metricText}
                      </strong>
                    )}
                  </button>
                );
              })
            )}
          </div>

          <div
            style={{
              padding: "6px 10px",
              borderTop: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-base)",
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-ink-dark)",
            }}
            data-testid="fight-log-talismans"
          >
            <button
              type="button"
              onClick={() => setTalismansExpanded((v) => !v)}
              style={{
                background: "transparent",
                border: "none",
                padding: 0,
                color: "var(--ttd-ink-gilt)",
                fontFamily: "var(--ttd-font-body)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
                cursor: "pointer",
              }}
            >
              {talismansExpanded ? "▾" : "▸"}{" "}
              {trFight(lang, "Talismans Used", "Phù Lục Đã Dùng", "已使用符箓")} ({talismanEntries.length})
            </button>
            {talismansExpanded && (
              <div style={{ display: "flex", flexWrap: "wrap", gap: 6, marginTop: 4 }}>
                {talismanEntries.length === 0 ? (
                  <span style={{ color: "var(--ttd-ink-muted)" }}>
                    {trFight(lang, "None used in this bout.", "Không có phù lục nào được kích hoạt.", "本场未动用符箓。")}
                  </span>
                ) : (
                  talismanEntries.map((item) => (
                    <span
                      key={item.label}
                      style={{
                        padding: "1px 6px",
                        borderRadius: 2,
                        border: "1px solid var(--ttd-parchment-border)",
                        backgroundColor: "var(--ttd-parchment-card)",
                      }}
                    >
                      {item.label} ×{item.count}
                    </span>
                  ))
                )}
              </div>
            )}
          </div>
        </div>
      </aside>
    </div>
  );
}
