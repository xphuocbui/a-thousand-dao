/**
 * 2x2 Turning-Point Metric Grid (`Qi Exhaustion`, `Ward Qi Spent`, `Fatigue`, `Evades`)
 * and clickable `Missed-Cast Jump` rows extracted from `AutopsyPanel.tsx` (`V06` P1-9, Wave 25c parity):
 * - Clickable `Qi Exhaustion` and `Fatigue` metric cards seek playback directly to turning-point timestamp.
 * - Shows ALL missed casts (no `.slice(0, 3)` cap) with multi-reason `+N` badge & breakdown tooltip.
 */

import type { CSSProperties } from "react";
import type { MissedCastDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { useActiveWindowTooltipRootKey } from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../components/use_tooltip_trigger.js";
import { SYM_FORMATION_ICON, artIconUrl, prettySlug, type VerdictSummary } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";

const METRIC_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "1fr 1fr",
  gap: 8,
};

const STAT_PLATE_STYLE: CSSProperties = {
  borderRadius: 4,
  border: "1px solid var(--ttd-fight-plate-border)",
  backgroundColor: "var(--ttd-fight-plate-bg)",
  padding: "6px 9px",
  display: "flex",
  flexDirection: "column",
  gap: 3,
  minWidth: 0,
  textAlign: "left",
  fontFamily: "var(--ttd-font-body)",
};

export function formatMissedCastReason(reason: string, lang: SupportedUiLocale): string {
  const norm = reason.trim().toLowerCase();
  if (norm === "no_qi" || norm === "low_qi" || norm === "insufficient_qi") {
    return trFight(lang, "No Qi", "Thiếu linh lực", "灵力不足");
  }
  if (norm === "cooldown" || norm === "on_cooldown") {
    return trFight(lang, "Cooldown", "Đang hồi chiêu", "冷却中");
  }
  if (norm === "stunned" || norm === "cc" || norm === "incapacitated") {
    return trFight(lang, "Stunned", "Bị choáng", "受控无法施法");
  }
  if (norm === "silenced" || norm === "sealed") {
    return trFight(lang, "Sealed", "Bị phong ấn", "被封印");
  }
  if (norm === "no_charges" || norm === "out_of_charges") {
    return trFight(lang, "No Charges", "Hết lượt dùng", "次数耗尽");
  }
  return prettySlug(reason);
}

export type ExtendedMissedCastDto = MissedCastDto & {
  readonly reasons?: Readonly<Record<string, number>> | null;
};

export interface GroupedMissedCast {
  readonly side: string;
  readonly art_id: string;
  readonly first_t_ms: number;
  readonly dominantReason: string;
  readonly totalCount: number;
  readonly reasonsBreakdown: readonly { readonly reason: string; readonly count: number }[];
}

/** Groups duplicate `(side, art_id)` missed-cast records and extracts multi-reason breakdowns. */
export function groupMissedCasts(missedCasts: readonly ExtendedMissedCastDto[]): readonly GroupedMissedCast[] {
  const map = new Map<
    string,
    {
      side: string;
      art_id: string;
      first_t_ms: number;
      reasons: Map<string, number>;
    }
  >();

  for (const mc of missedCasts) {
    const key = `${mc.side}:${mc.art_id}`;
    let entry = map.get(key);
    if (entry === undefined) {
      entry = { side: mc.side, art_id: mc.art_id, first_t_ms: mc.first_t_ms, reasons: new Map() };
      map.set(key, entry);
    } else if (mc.first_t_ms < entry.first_t_ms) {
      entry.first_t_ms = mc.first_t_ms;
    }

    const reasonMap = mc.by_reason && Object.keys(mc.by_reason).length > 0
      ? mc.by_reason
      : mc.reasons && Object.keys(mc.reasons).length > 0
        ? mc.reasons
        : null;
    if (reasonMap !== null) {
      for (const [rk, cnt] of Object.entries(reasonMap)) {
        entry.reasons.set(rk, (entry.reasons.get(rk) ?? 0) + Math.max(1, Math.round(cnt)));
      }
    } else {
      entry.reasons.set(mc.first_reason, (entry.reasons.get(mc.first_reason) ?? 0) + Math.max(1, Math.round(mc.count)));
    }
  }

  return Array.from(map.values()).map((entry) => {
    const sorted = Array.from(entry.reasons.entries())
      .map(([reason, count]) => ({ reason, count }))
      .sort((a, b) => b.count - a.count);
    const totalCount = sorted.reduce((sum, r) => sum + r.count, 0);
    return {
      side: entry.side,
      art_id: entry.art_id,
      first_t_ms: entry.first_t_ms,
      dominantReason: sorted[0]?.reason ?? "no_qi",
      totalCount,
      reasonsBreakdown: sorted,
    };
  });
}

export interface AutopsyMetricGridProps {
  readonly verdict: VerdictSummary;
  readonly missedCasts: readonly ExtendedMissedCastDto[];
  readonly lang: SupportedUiLocale;
  readonly onSeekMs?: ((tMs: number) => void) | undefined;
  readonly onOpenFormationEditor?: (() => void) | undefined;
}

/** 2x2 clickable turning-point metric plates + complete Missed-Cast Jump rows matching v1 `26_combat.png`. */
export function AutopsyMetricGrid({
  verdict,
  missedCasts,
  lang,
  onSeekMs,
  onOpenFormationEditor,
}: AutopsyMetricGridProps) {
  const activeTipKey = useActiveWindowTooltipRootKey();
  const grouped = groupMissedCasts(missedCasts);
  const canSeekQi = verdict.firstQiDryMs !== null && onSeekMs !== undefined;
  const canSeekFatigue = verdict.firstFatigueMs !== null && onSeekMs !== undefined;

  return (
    <>
      <div style={METRIC_GRID_STYLE} data-testid="autopsy-metric-grid">
        <button
          type="button"
          data-testid="btn-autopsy-metric-qi"
          disabled={!canSeekQi}
          onClick={() => {
            if (verdict.firstQiDryMs !== null) onSeekMs?.(verdict.firstQiDryMs);
          }}
          style={{
            ...STAT_PLATE_STYLE,
            borderColor: "var(--ttd-player-wood)",
            cursor: canSeekQi ? "pointer" : "default",
          }}
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(lang, "Qi Exhaustion", "Hao Kiệt Linh Lực", "灵力耗竭")}
            {canSeekQi ? " ↗" : ""}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-player-wood)" }}>
            {verdict.qiExhaustLabel}
          </strong>
        </button>

        <div style={STAT_PLATE_STYLE}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(lang, "Ward Qi Spent", "Linh Lực Hộ Thuẫn", "护盾耗灵")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-amber-wood)" }}>
            {verdict.wardQiSpent.toLocaleString()}
          </strong>
        </div>

        <button
          type="button"
          data-testid="btn-autopsy-metric-fatigue"
          disabled={!canSeekFatigue}
          onClick={() => {
            if (verdict.firstFatigueMs !== null) onSeekMs?.(verdict.firstFatigueMs);
          }}
          style={{
            ...STAT_PLATE_STYLE,
            cursor: canSeekFatigue ? "pointer" : "default",
          }}
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(lang, "Fatigue", "Kiệt Sức", "力竭")}
            {canSeekFatigue ? " ↗" : ""}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}>
            {verdict.fatigueLabel}
          </strong>
        </button>

        <div style={STAT_PLATE_STYLE}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(lang, "Evades", "Né Tránh", "闪避")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}>
            {trFight(
              lang,
              `You ${verdict.evadesPlayer} / Foe ${verdict.evadesFoe}`,
              `Bạn ${verdict.evadesPlayer} / Địch ${verdict.evadesFoe}`,
              `己方 ${verdict.evadesPlayer} / 敌方 ${verdict.evadesFoe}`,
            )}
          </strong>
        </div>
      </div>

      {grouped.length > 0 && (
        <section style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="autopsy-missed-cast-jumps">
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", fontWeight: 600 }}>
            {trFight(lang, `Missed-Cast Jump (${grouped.length})`, `Nhảy tới nhịp lỡ chiêu (${grouped.length})`, `未施展法术跳转（${grouped.length}）`)}
          </div>
          {grouped.map((mc, idx) => {
            const extraReasons = Math.max(0, mc.reasonsBreakdown.length - 1);
            const reasonTip = createTooltipTriggerProps<HTMLSpanElement>(
              {
                entityKey: `ui:fight:missed:${mc.side}:${mc.art_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:fight:missed:${mc.side}:${mc.art_id}`,
                  prettySlug(mc.art_id),
                  mc.reasonsBreakdown
                    .map((r) => `${formatMissedCastReason(r.reason, lang)}: ×${r.count}`)
                    .join("\n"),
                  trFight(lang, `${mc.totalCount} missed cast(s)`, `${mc.totalCount} lần lỡ chiêu`, `共 ${mc.totalCount} 次未施展`),
                ),
              },
              activeTipKey,
            );
            return (
              <div
                key={`${mc.side}-${mc.art_id}-${idx}`}
                data-testid={`autopsy-missed-row-${idx}`}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "4px 8px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-fight-plate-border)",
                  backgroundColor: "var(--ttd-recess)",
                  fontSize: "var(--ttd-text-xs)",
                }}
              >
                <span style={{ color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums", flexShrink: 0 }}>
                  {(mc.first_t_ms / 1000).toFixed(1)} s
                </span>
                <img
                  src={artIconUrl(mc.art_id)}
                  alt=""
                  aria-hidden="true"
                  width={16}
                  height={16}
                  decoding="sync"
                  style={{ width: 16, height: 16, borderRadius: 2, objectFit: "cover", flexShrink: 0 }}
                  data-testid={`autopsy-missed-icon-${idx}`}
                  onError={(ev) => {
                    ev.currentTarget.src = SYM_FORMATION_ICON;
                  }}
                />
                <strong style={{ color: "var(--ttd-gold-text)", flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {prettySlug(mc.art_id)}
                </strong>
                <span
                  tabIndex={0}
                  style={{
                    padding: "1px 6px",
                    borderRadius: 2,
                    backgroundColor: "var(--ttd-fight-no-qi-bg)",
                    border: "1px solid var(--ttd-fight-no-qi-fg)",
                    color: "var(--ttd-gold-text)",
                    fontWeight: 600,
                    whiteSpace: "nowrap",
                    flexShrink: 0,
                    cursor: "help",
                  }}
                  {...reasonTip}
                >
                  {formatMissedCastReason(mc.dominantReason, lang)} ×{mc.totalCount}
                  {extraReasons > 0 && (
                    <span
                      data-testid={`autopsy-missed-multi-${idx}`}
                      style={{ marginLeft: 4, color: "var(--ttd-brass-bright)" }}
                    >
                      +{extraReasons}
                    </span>
                  )}
                </span>
                {onSeekMs !== undefined && (
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    style={{ padding: "1px 7px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => onSeekMs(mc.first_t_ms)}
                    data-testid={`btn-autopsy-seek-${idx}`}
                  >
                    {trFight(lang, "Seek", "Tới", "跳转")}
                  </button>
                )}
                {onOpenFormationEditor !== undefined && (
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    style={{ padding: "1px 7px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={onOpenFormationEditor}
                    data-testid={`btn-autopsy-reorder-${idx}`}
                  >
                    {trFight(lang, "Set guard / reorder", "Đổi thứ tự trận", "调整阵序")}
                  </button>
                )}
              </div>
            );
          })}
        </section>
      )}
    </>
  );
}
