/**
 * Autopsy Tab 2 tables (`T-014`): Damage Dealt, Incoming Damage, Spiritual Power Spent and
 * Mitigation & Sustain for the player's side, then that side's missed casts by reason.
 *
 * Mirrors v1 `_build_autopsy_breakdown_tab` (`src/ui/fight/fight_screen.gd`).
 */

import { useMemo, type CSSProperties } from "react";
import type { FightPlaybackView } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { groupMissedCasts } from "./AutopsyMetricGrid.js";
import {
  buildAutopsyTables,
  formatMissedCastReason,
  type AutopsyTable,
  type AutopsyTableId,
} from "./fight_autopsy_tables.js";
import { SYM_FORMATION_ICON, artIconUrl, prettySlug } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";
import { filterMissedCastsForSide } from "./fight_verdict_data.js";

/** Rows shown per table before the rest fold into one `+N more` line (v1 shows five). */
const VISIBLE_ROWS = 5;

const BAR_COLOR: Readonly<Record<AutopsyTableId, string>> = {
  dealt: "var(--ttd-brass-bright)",
  incoming: "var(--ttd-cinnabar-light)",
  qi_spent: "var(--ttd-player-wood)",
  sustain: "var(--ttd-jade)",
};

const HEADING_STYLE: CSSProperties = {
  display: "flex",
  justifyContent: "space-between",
  gap: 8,
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  color: "var(--ttd-brass-bright)",
};

const LINE_STYLE: CSSProperties = {
  display: "flex",
  justifyContent: "space-between",
  gap: 8,
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-parchment)",
};

const EMPTY_STYLE: CSSProperties = { fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" };

function tableTitle(id: AutopsyTableId, lang: SupportedUiLocale): string {
  if (id === "dealt") return trFight(lang, "Damage Dealt", "Sát Thương Gây Ra", "造成伤害");
  if (id === "incoming") return trFight(lang, "Incoming Damage", "Sát Thương Nhận", "承受伤害");
  if (id === "qi_spent") return trFight(lang, "Spiritual Power (Qi) Spent", "Linh Lực Tiêu Hao", "灵力消耗");
  return trFight(lang, "Mitigation & Sustain", "Giảm Trừ & Hồi Phục", "减伤与续航");
}

function fmt(n: number): string {
  return Math.round(n).toLocaleString();
}

function BarTable({ table, lang }: { readonly table: AutopsyTable; readonly lang: SupportedUiLocale }) {
  const shown = table.rows.slice(0, VISIBLE_ROWS);
  const rest = table.rows.slice(VISIBLE_ROWS);
  const restSum = rest.reduce((sum, r) => sum + r.amount, 0);
  return (
    <section data-testid={`autopsy-table-${table.id}`} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
      <div style={HEADING_STYLE}>
        <span>{tableTitle(table.id, lang)}</span>
        <span style={{ color: "var(--ttd-gold-text)", fontVariantNumeric: "tabular-nums" }} data-testid={`autopsy-table-${table.id}-total`}>
          {fmt(table.total)}
        </span>
      </div>
      {shown.length === 0 && <span style={EMPTY_STYLE}>{trFight(lang, "None", "Không", "无")}</span>}
      {shown.map((row) => (
        <div key={row.id} data-testid={`autopsy-table-${table.id}-row`}>
          <div style={LINE_STYLE}>
            <span style={{ minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              {row.label}
              {row.count > 1 && <span style={{ color: "var(--ttd-bone-muted)" }}> ×{row.count}</span>}
            </span>
            <span style={{ color: BAR_COLOR[table.id], fontVariantNumeric: "tabular-nums", flexShrink: 0 }}>
              {fmt(row.amount)} ({Math.round(row.share * 100)}%)
            </span>
          </div>
          <div style={{ height: 5, backgroundColor: "var(--ttd-recess)" }} aria-hidden="true">
            <div style={{ height: "100%", width: `${Math.max(2, row.share * 100).toFixed(1)}%`, backgroundColor: BAR_COLOR[table.id] }} />
          </div>
        </div>
      ))}
      {rest.length > 0 && (
        <div style={{ ...LINE_STYLE, color: "var(--ttd-bone-muted)" }}>
          <span>{trFight(lang, `+${rest.length} more`, `+${rest.length} mục khác`, `另有 ${rest.length} 项`)}</span>
          <span style={{ fontVariantNumeric: "tabular-nums" }}>{fmt(restSum)}</span>
        </div>
      )}
    </section>
  );
}

export interface AutopsyTelemetryTablesProps {
  readonly playback: FightPlaybackView;
  readonly playerSide: "A" | "B";
  readonly lang: SupportedUiLocale;
}

/** The player's four fight tables and missed casts for Autopsy Tab 2. */
export function AutopsyTelemetryTables({ playback, playerSide, lang }: AutopsyTelemetryTablesProps) {
  const tables = useMemo(() => buildAutopsyTables(playback, playerSide, lang), [lang, playback, playerSide]);
  const missed = useMemo(
    () => groupMissedCasts(filterMissedCastsForSide(playback.missed_casts, playerSide)),
    [playback, playerSide],
  );
  const missedTotal = missed.reduce((sum, m) => sum + m.totalCount, 0);
  return (
    <>
      {tables.map((t) => <BarTable key={t.id} table={t} lang={lang} />)}
      <section data-testid="autopsy-table-missed" style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={HEADING_STYLE}>
          <span>{trFight(lang, "Missed Casts", "Pháp Thuật Lỡ Nhịp", "未施展法术")}</span>
          <span style={{ color: "var(--ttd-gold-text)" }}>{missedTotal}</span>
        </div>
        {missed.length === 0 ? (
          <span style={EMPTY_STYLE}>
            {trFight(lang, "None — all scheduled arts fired cleanly.", "Không có — mọi pháp thuật đều thi triển trơn tru.", "无——所有排程法术均顺利施展。")}
          </span>
        ) : (
          missed.map((mc) => (
            <div key={mc.art_id} style={LINE_STYLE} data-testid="autopsy-table-missed-row">
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5, minWidth: 0 }}>
                <img
                  src={artIconUrl(mc.art_id)}
                  alt=""
                  aria-hidden="true"
                  width={16}
                  height={16}
                  decoding="sync"
                  style={{ borderRadius: 2, objectFit: "cover", flexShrink: 0 }}
                  onError={(ev) => { ev.currentTarget.src = SYM_FORMATION_ICON; }}
                />
                {prettySlug(mc.art_id)}
              </span>
              <span style={{ color: "var(--ttd-cinnabar-light)", textAlign: "right" }}>
                {mc.reasonsBreakdown.map((r) => `${formatMissedCastReason(r.reason, lang)} ×${r.count}`).join(" · ")}
              </span>
            </div>
          ))
        )}
      </section>
    </>
  );
}
