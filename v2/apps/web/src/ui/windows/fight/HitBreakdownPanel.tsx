/**
 * Styled Rosewood + Xuan Parchment Hit Breakdown popup (`src/ui/fight/fight_screen.gd:9008-9175`).
 *
 * Opened when clicking a damage row in `FightLogDrawer`, showing:
 * Incoming after offence & crit → Resistance & block reduction → Ward shield soak →
 * Body shield soak → Health lost → Spiritual Power ward drain → Defender HP after hit.
 *
 * Fatigue has no attacker and no mitigation, so it lists only what was lost. `Esc` closes this panel first.
 */

import type { CSSProperties } from "react";
import type { LogRowDto } from "@ttd/bridge-types";
import { isCritRow } from "../../../audio/combat_row_state.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { useModalEscLayer } from "../../overlays/modal_focus.js";
import { COMBAT_JIAN_ICON, prettySlug } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";
import { computeHitBreakdownNumbers } from "./fight_log_rows.js";

export { computeHitBreakdownNumbers, type HitBreakdownNumbers } from "./fight_log_rows.js";

export interface HitBreakdownPanelProps {
  readonly row: LogRowDto;
  /** Fighter who struck; `null` for fatigue, which nobody deals. */
  readonly attackerName: string | null;
  readonly defenderName: string;
  readonly lang: SupportedUiLocale;
  readonly onClose: () => void;
}

const STEP_STYLE: CSSProperties = {
  display: "flex",
  justifyContent: "space-between",
  borderBottom: "1px solid var(--ttd-parchment-border)",
  paddingBottom: 3,
};

/** Rosewood+Parchment Hit Breakdown popup matching v1 `HitBreakdownPanel`. */
export function HitBreakdownPanel({
  row,
  attackerName,
  defenderName,
  lang,
  onClose,
}: HitBreakdownPanelProps) {
  useModalEscLayer(onClose, true);
  const nums = computeHitBreakdownNumbers(row);
  const isFatigue = row.kind === "fatigue";
  const isHit = row.kind === "hit";
  const crit = isCritRow(row);
  const fatigueTotal = isFatigue ? (row.values[2] ?? null) : null;
  const dtypeLabel = isFatigue
    ? trFight(lang, "Overtime fatigue", "Kiệt sức quá giờ", "久战力竭")
    : prettySlug(isHit ? row.hit_kind || row.kind : row.kind);
  const artLabel = isFatigue
    ? trFight(lang, "Fatigue", "Kiệt Sức", "力竭")
    : row.name.trim().length > 0
      ? prettySlug(row.name)
      : dtypeLabel;

  const fmt = (n: number): string => Math.round(n).toLocaleString();
  const cut = (n: number): string => (Math.round(n) > 0 ? `−${fmt(n)}` : "0");

  return (
    <section
      data-testid="hit-breakdown-panel"
      data-row-kind={row.kind}
      aria-label={trFight(lang, "Hit Breakdown", "Chi Tiết Đòn Đánh", "命中伤害明细")}
      style={{
        margin: "6px 10px",
        borderRadius: 3,
        border: "1.5px solid var(--ttd-brass-bright)",
        overflow: "hidden",
        flexShrink: 0,
        boxShadow: "0 6px 18px var(--ttd-backdrop)",
      }}
    >
      {/* Carved Rosewood Header */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          padding: "7px 10px",
          backgroundColor: "var(--ttd-lacquer-header)",
          borderBottom: "2px solid var(--ttd-brass-bright)",
          color: "var(--ttd-gold-tab)",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0 }}>
          <img src={COMBAT_JIAN_ICON} alt="" aria-hidden="true" width={18} height={18} style={{ flexShrink: 0 }} />
          <div style={{ minWidth: 0 }}>
            <strong style={{ display: "block", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)" }}>
              {artLabel} → {defenderName}
              {crit && (
                <span
                  data-testid="hit-breakdown-crit"
                  style={{
                    marginLeft: 8,
                    padding: "1px 6px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-cinnabar-light)",
                    backgroundColor: "var(--ttd-cinnabar)",
                    color: "var(--ttd-gold-tab)",
                    fontSize: "var(--ttd-text-xs)",
                    letterSpacing: "0.06em",
                  }}
                >
                  {trFight(lang, "CRIT", "BẠO KÍCH", "暴击")}
                </span>
              )}
            </strong>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }} data-testid="hit-breakdown-source">
              {(row.t_ms / 1000).toFixed(2)} s · {attackerName !== null ? `${attackerName} · ` : ""}{dtypeLabel}
            </span>
          </div>
        </div>
        <button
          type="button"
          className="ttd-chrome-btn"
          data-testid="btn-hit-breakdown-close"
          onClick={onClose}
          aria-label={trFight(lang, "Close hit breakdown (Esc)", "Đóng chi tiết đòn (Esc)", "关闭伤害明细 (Esc)")}
        >
          ×
        </button>
      </div>

      {/* Xuan Parchment Body */}
      <div
        style={{
          padding: "8px 12px",
          backgroundColor: "var(--ttd-parchment-base)",
          color: "var(--ttd-ink-dark)",
          fontSize: "var(--ttd-text-xs)",
          display: "flex",
          flexDirection: "column",
          gap: 4,
          fontVariantNumeric: "tabular-nums",
        }}
      >
        {!isFatigue && (
          <div style={STEP_STYLE}>
            <span>
              {crit
                ? trFight(lang, "Incoming after offence & critical strike", "Sát thương vào (sau công & đòn bạo kích)", "攻势与暴击后传入伤害")
                : isHit
                  ? trFight(lang, "Incoming after offence & crit", "Sát thương vào (sau công & bạo)", "攻暴后传入伤害")
                  : trFight(lang, "Incoming damage", "Sát thương vào", "传入伤害")}
            </span>
            <strong style={crit ? { color: "var(--ttd-cinnabar)" } : undefined}>{fmt(nums.rawIn)}</strong>
          </div>
        )}
        {!isFatigue && row.kind !== "soul" && (
          <div style={STEP_STYLE}>
            <span>{trFight(lang, "Stopped by wards, resistance & block", "Chặn bởi hộ thuẫn, kháng & đỡ đòn", "护罩、抗性与格挡减免")}</span>
            <span>{cut(nums.stoppedByResBlock)}</span>
          </div>
        )}
        {isHit && (
          <>
            <div style={STEP_STYLE}>
              <span>{trFight(lang, "Soaked by ward shields", "Hấp thụ bởi hộ thuẫn linh", "灵盾吸收")}</span>
              <span>{cut(nums.wardSoak)}</span>
            </div>
            <div style={{ ...STEP_STYLE, borderBottom: "1.5px solid var(--ttd-sepia-line)" }}>
              <span>{trFight(lang, "Soaked by body shield", "Hấp thụ bởi hộ thể thuẫn", "护体盾吸收")}</span>
              <span>{cut(nums.bodySoak)}</span>
            </div>
          </>
        )}
        <div
          data-testid="hit-breakdown-hp-lost"
          style={{ display: "flex", justifyContent: "space-between", padding: "2px 0", fontSize: "var(--ttd-text-compact)" }}
        >
          <strong>
            {isFatigue
              ? trFight(lang, "Health lost to fatigue", "Khí huyết mất vì kiệt sức", "力竭损失气血")
              : trFight(lang, "Health lost", "Khí huyết mất", "损失气血")}
          </strong>
          <strong style={{ color: "var(--ttd-cinnabar)" }}>{fmt(nums.hpLost)}</strong>
        </div>
        {isFatigue && (
          <div style={{ color: "var(--ttd-ink-muted)" }} data-testid="hit-breakdown-fatigue-note">
            {trFight(
              lang,
              `The fight ran long: ${defenderName} takes this directly, and no ward, body shield or resistance reduces it.`,
              `Trận đấu kéo dài: ${defenderName} chịu trực tiếp, hộ thuẫn, hộ thể và kháng tính đều không giảm được.`,
              `久战不决：${defenderName} 直接承受，灵盾、护体与抗性均不能减免。`,
            )}
          </div>
        )}
        {fatigueTotal !== null && (
          <div style={{ display: "flex", justifyContent: "space-between", color: "var(--ttd-ink-muted)" }}>
            <span>{trFight(lang, "Fatigue taken so far", "Tổng kiệt sức đã chịu", "累计力竭伤害")}</span>
            <span>{fmt(fatigueTotal)}</span>
          </div>
        )}
        {isHit && (
          <div style={{ display: "flex", justifyContent: "space-between", color: "var(--ttd-ink-muted)", borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 3 }}>
            <span>{trFight(lang, "Spiritual Power paid to ward drain", "Linh lực tiêu hao hộ thuẫn", "护盾泄灵消耗")}</span>
            <span>{fmt(nums.wardQiDrain)}</span>
          </div>
        )}
        {nums.defenderHpAfter !== null && (
          <div style={{ display: "flex", justifyContent: "space-between", color: "var(--ttd-ink-muted)" }}>
            <span>{trFight(lang, `${defenderName} Health after hit`, `Khí huyết ${defenderName} sau đòn`, `${defenderName} 命中后气血`)}</span>
            <strong>{fmt(nums.defenderHpAfter)}</strong>
          </div>
        )}
      </div>
    </section>
  );
}
