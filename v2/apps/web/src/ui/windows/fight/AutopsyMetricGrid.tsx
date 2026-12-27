/**
 * 2x2 Turning-Point Metric Grid (`Qi Exhaustion`, `Ward Qi Spent`, `Fatigue`, `Evades`)
 * and clickable `Missed-Cast Jump` rows extracted from `AutopsyPanel.tsx` (`V06` P1-9).
 */

import type { CSSProperties } from "react";
import type { MissedCastDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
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

export interface AutopsyMetricGridProps {
  readonly verdict: VerdictSummary;
  readonly missedCasts: readonly MissedCastDto[];
  readonly lang: SupportedUiLocale;
  readonly onSeekMs?: ((tMs: number) => void) | undefined;
  readonly onOpenFormationEditor?: (() => void) | undefined;
}

/** 2x2 turning-point metric plates + clickable Missed-Cast Jump rows matching v1 `26_combat.png`. */
export function AutopsyMetricGrid({
  verdict,
  missedCasts,
  lang,
  onSeekMs,
  onOpenFormationEditor,
}: AutopsyMetricGridProps) {
  return (
    <>
      <div style={METRIC_GRID_STYLE} data-testid="autopsy-metric-grid">
        <div style={{ ...STAT_PLATE_STYLE, borderColor: "var(--ttd-player-wood)" }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(lang, "Qi Exhaustion", "Hao Kiệt Linh Lực", "灵力耗竭")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-player-wood)" }}>
            {verdict.qiExhaustLabel}
          </strong>
        </div>

        <div style={STAT_PLATE_STYLE}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(lang, "Ward Qi Spent", "Linh Lực Hộ Thuẫn", "护盾耗灵")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-amber-wood)" }}>
            {verdict.wardQiSpent.toLocaleString()}
          </strong>
        </div>

        <div style={STAT_PLATE_STYLE}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {trFight(lang, "Fatigue", "Kiệt Sức", "力竭")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}>
            {verdict.fatigueLabel}
          </strong>
        </div>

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

      {missedCasts.length > 0 && (
        <section style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="autopsy-missed-cast-jumps">
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", fontWeight: 600 }}>
            {trFight(lang, "Missed-Cast Jump (select to seek)", "Nhảy tới nhịp lỡ chiêu", "未施展法术跳转（点击定位）")}
          </div>
          {missedCasts.slice(0, 3).map((mc, idx) => (
            <div
              key={`${mc.side}-${mc.art_id}-${idx}`}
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
                style={{
                  padding: "1px 6px",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-fight-no-qi-bg)",
                  border: "1px solid var(--ttd-fight-no-qi-fg)",
                  color: "var(--ttd-gold-text)",
                  fontWeight: 600,
                  whiteSpace: "nowrap",
                  flexShrink: 0,
                }}
              >
                {formatMissedCastReason(mc.first_reason, lang)} ×{mc.count}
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
          ))}
        </section>
      )}
    </>
  );
}
