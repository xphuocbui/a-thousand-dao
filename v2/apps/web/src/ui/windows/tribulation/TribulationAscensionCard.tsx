/**
 * v1 `AscensionSanctuaryCard` (`src/ui/windows/tribulation_screen.gd:2082-2130`).
 *
 * Displays Ascension Crucible wave count, rest pulses (`total = base + sanctuary bonus`),
 * and Sanctuary prep multiplier & stone fee status when at Peak Realm or sanctuary-eligible.
 */

import {
  PILL_BADGE_STYLE,
  formatLt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { ExtendedTribulationDetailView } from "./tribulation_logic.js";

export interface TribulationAscensionCardProps {
  readonly data: ExtendedTribulationDetailView;
  readonly abodeGrade: number;
  readonly abodeArrayLevel: number;
  readonly playerBalanceLt: number;
  readonly lang: UiLang;
}

/** Ascension Sanctuary Crucible preview panel matching v1 `AscensionSanctuaryCard`. */
export function TribulationAscensionCard({
  data,
  abodeGrade,
  abodeArrayLevel,
  playerBalanceLt,
  lang,
}: TribulationAscensionCardProps) {
  const waveCount = Math.max(4, data.strike_waves || 4);
  const baseRest = typeof data.base_rest_pulses === "number" ? data.base_rest_pulses : 2;
  const bonusRest =
    typeof data.bonus_rest_pulses === "number"
      ? data.bonus_rest_pulses
      : abodeGrade >= 3 || abodeArrayLevel >= 2
        ? 1
        : 0;
  const totalRest = typeof data.rest_pulses === "number" ? data.rest_pulses : baseRest + bonusRest;

  const sancMult =
    typeof data.sanctuary_prep_mult === "number"
      ? data.sanctuary_prep_mult
      : abodeGrade >= 1
        ? Number((1 + abodeGrade * 0.08 + abodeArrayLevel * 0.04).toFixed(2))
        : 1.0;
  const sancFee = typeof data.sanctuary_fee_lt === "number" ? Math.max(0, data.sanctuary_fee_lt) : 0;
  const sancEligible = sancMult > 1.001;
  const sancAffordable =
    typeof data.sanctuary_affordable === "boolean" ? data.sanctuary_affordable : playerBalanceLt >= sancFee;

  const sancTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:tribulation:ascension-sanctuary",
    inlineFallback: buildInlineTooltip(
      "ui:tribulation:ascension-sanctuary",
      uiText(lang, "Ascension Sanctuary Crucible", "Thánh Địa Độ Kiếp Phi Thăng", "飞升圣地试炼"),
      uiText(
        lang,
        `Crucible spans ${waveCount} lightning waves with ${totalRest} Qi rest pulses (${baseRest} base + ${bonusRest} sanctuary bonus) between waves.`,
        `Thiên Kiếp Phi Thăng gồm ${waveCount} đợt lôi kiếp với ${totalRest} nhịp hồi linh lực (${baseRest} gốc + ${bonusRest} Thánh Địa) giữa các đợt.`,
        `飞升雷劫共 ${waveCount} 波，波间提供 ${totalRest} 次灵力休整（基础 ${baseRest} + 圣地加成 ${bonusRest}）。`,
      ),
    ),
  });

  return (
    <section
      className="ttd-v1-inset"
      data-testid="tribulation-ascension-sanctuary-card"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}
      {...sancTip}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          fontSize: "var(--ttd-text-small)",
          fontWeight: 700,
          color: "var(--ttd-ink-gilt)",
          textTransform: "uppercase",
          letterSpacing: "0.04em",
        }}
      >
        <span>{uiText(lang, "ASCENSION SANCTUARY CRUCIBLE", "THÁNH ĐỊA PHI THĂNG", "飞升圣地雷池")}</span>
        <span style={PILL_BADGE_STYLE}>
          {uiText(lang, `${waveCount} Crucible Waves`, `${waveCount} Đợt Phi Thăng`, `${waveCount} 波飞升劫`)}
        </span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />
      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))",
          gap: 8,
          fontSize: "var(--ttd-text-compact)",
          color: "var(--ttd-ink-dark)",
        }}
      >
        <div style={{ display: "flex", justifyContent: "space-between", gap: 6 }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Crucible Rest Pulses", "Nhịp Hồi Linh Giữa Đợt", "波间回灵次数")}
          </span>
          <strong>
            {totalRest} ({baseRest} + {bonusRest})
          </strong>
        </div>
        <div style={{ display: "flex", justifyContent: "space-between", gap: 6 }}>
          <span style={{ color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Sanctuary Prep Multiplier", "Hệ Số Thánh Địa", "圣地筹备倍率")}
          </span>
          <strong
            style={{
              color: !sancEligible
                ? "var(--ttd-ink-muted)"
                : sancAffordable
                  ? "var(--ttd-jade)"
                  : "var(--ttd-cinnabar)",
            }}
          >
            {sancEligible
              ? sancFee > 0
                ? `×${sancMult.toFixed(2)} · ${formatLt(sancFee)} (${sancAffordable ? uiText(lang, "Ready", "Đủ", "充足") : uiText(lang, "Short", "Thiếu", "不足")})`
                : `×${sancMult.toFixed(2)} (${uiText(lang, "Free", "Miễn phí", "免费")})`
              : uiText(lang, "None (×1.00)", "Không (×1.00)", "无（×1.00）")}
          </strong>
        </div>
      </div>
    </section>
  );
}
