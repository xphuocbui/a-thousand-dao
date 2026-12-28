/**
 * Styled Rosewood + Xuan Parchment Hit Breakdown popup (`src/ui/fight/fight_screen.gd:9008-9175`).
 *
 * Opened when clicking any combat log row in `FightLogDrawer`, showing:
 * Incoming after offence & crit → Resistance & block reduction → Ward shield soak →
 * Body shield soak → Health lost → Spiritual Power ward drain → Defender HP after hit.
 */

import type { LogRowDto } from "@ttd/bridge-types";
import { postMitigationDamage } from "../../../audio/combat_row_state.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { COMBAT_JIAN_ICON, prettySlug } from "./fight_dashboard_data.js";
import { trFight } from "./fight_l10n.js";

export interface HitBreakdownNumbers {
  readonly rawIn: number;
  readonly stoppedByResBlock: number;
  readonly wardSoak: number;
  readonly bodySoak: number;
  readonly hpLost: number;
  readonly wardQiDrain: number;
  readonly defenderHpAfter: number | null;
}

/** Pure derivation of step-by-step hit mitigation values from a `LogRowDto`. */
export function computeHitBreakdownNumbers(row: LogRowDto): HitBreakdownNumbers {
  const v = row.values;
  const rawIn = Math.max(0, v[0] ?? 0);
  const hpLost = Math.max(0, postMitigationDamage(row));
  const wardSoak = Math.max(0, v[7] ?? 0);
  const bodySoak = Math.max(0, v[8] ?? 0);
  const wardQiDrain = Math.max(0, v[9] ?? 0);
  const stoppedByResBlock = Math.max(0, rawIn - wardSoak - bodySoak - hpLost);
  const defenderHpAfter =
    v[2] !== undefined && Number.isFinite(v[2])
      ? Math.max(0, v[2])
      : null;
  return {
    rawIn,
    stoppedByResBlock,
    wardSoak,
    bodySoak,
    hpLost,
    wardQiDrain,
    defenderHpAfter,
  };
}

export interface HitBreakdownPanelProps {
  readonly row: LogRowDto;
  readonly attackerName: string;
  readonly defenderName: string;
  readonly lang: SupportedUiLocale;
  readonly onClose: () => void;
}

/** Rosewood+Parchment Hit Breakdown popup matching v1 `HitBreakdownPanel`. */
export function HitBreakdownPanel({
  row,
  attackerName,
  defenderName,
  lang,
  onClose,
}: HitBreakdownPanelProps) {
  const nums = computeHitBreakdownNumbers(row);
  const artLabel = row.name.trim().length > 0 ? prettySlug(row.name) : prettySlug(row.hit_kind || row.kind);
  const dtypeLabel = prettySlug(row.hit_kind || row.kind);

  const fmt = (n: number): string => Math.round(n).toLocaleString();

  return (
    <section
      data-testid="hit-breakdown-panel"
      aria-label={trFight(lang, "Hit Breakdown", "Chi Tiết Đòn Đánh", "命中伤害明细")}
      style={{
        margin: "6px 10px",
        borderRadius: 3,
        border: "1.5px solid var(--ttd-brass-bright)",
        overflow: "hidden",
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
            </strong>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)" }}>
              {(row.t_ms / 1000).toFixed(2)} s · {attackerName} · {dtypeLabel}
            </span>
          </div>
        </div>
        <button
          type="button"
          className="ttd-chrome-btn"
          data-testid="btn-hit-breakdown-close"
          onClick={onClose}
          aria-label={trFight(lang, "Close hit breakdown", "Đóng chi tiết đòn", "关闭伤害明细")}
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
        <div style={{ display: "flex", justifyContent: "space-between", borderBottom: "1px solid var(--ttd-parchment-border)", paddingBottom: 3 }}>
          <span>{trFight(lang, "Incoming after offence & crit", "Sát thương vào (sau công & bạo)", "攻暴后传入伤害")}</span>
          <strong>{fmt(nums.rawIn)}</strong>
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", borderBottom: "1px solid var(--ttd-parchment-border)", paddingBottom: 3 }}>
          <span>{trFight(lang, "Stopped by resistance & block", "Giảm bởi kháng & đỡ đòn", "抗性与格挡减免")}</span>
          <span>−{fmt(nums.stoppedByResBlock)}</span>
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", borderBottom: "1px solid var(--ttd-parchment-border)", paddingBottom: 3 }}>
          <span>{trFight(lang, "Soaked by ward shields", "Hấp thụ bởi hộ thuẫn linh", "灵盾吸收")}</span>
          <span>−{fmt(nums.wardSoak)}</span>
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", borderBottom: "1.5px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          <span>{trFight(lang, "Soaked by body shield", "Hấp thụ bởi hộ thể thuẫn", "护体盾吸收")}</span>
          <span>−{fmt(nums.bodySoak)}</span>
        </div>
        <div
          data-testid="hit-breakdown-hp-lost"
          style={{ display: "flex", justifyContent: "space-between", padding: "2px 0", fontSize: "var(--ttd-text-compact)" }}
        >
          <strong>{trFight(lang, "Health lost", "Khí huyết mất", "损失气血")}</strong>
          <strong style={{ color: "var(--ttd-cinnabar)" }}>{fmt(nums.hpLost)}</strong>
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", color: "var(--ttd-ink-muted)", borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 3 }}>
          <span>{trFight(lang, "Spiritual Power paid to ward drain", "Linh lực tiêu hao hộ thuẫn", "护盾泄灵消耗")}</span>
          <span>{fmt(nums.wardQiDrain)}</span>
        </div>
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
