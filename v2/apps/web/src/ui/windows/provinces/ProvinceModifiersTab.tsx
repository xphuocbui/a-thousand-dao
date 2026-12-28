/**
 * Province Modifiers tab with colored state badges (`struck`, `war_touched`,
 * `under_connected`) and hover tooltips above breakdown cards (`province_window.gd` parity).
 */

import type { ProvinceDetailView } from "@ttd/bridge-types";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_TITLE_STYLE,
  getWindowL10n,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { computeProvinceStateBadges, type ProvinceStateBadgeId } from "./province_works_logic.js";

const STATE_BADGE_META: Readonly<Record<ProvinceStateBadgeId, {
  readonly en: string; readonly vi: string; readonly zh: string;
  readonly tipEn: string; readonly tipVi: string; readonly tipZh: string;
  readonly colorVar: string; readonly bgVar: string;
}>> = {
  struck: {
    en: "Struck", vi: "Bị tàn phá", zh: "受损",
    tipEn: "A monument or work in this province is damaged and needs repair.",
    tipVi: "Công trình tại châu này bị hư hại và cần được tu sửa.",
    tipZh: "本州有工程受损，需要尽快修缮。",
    colorVar: "var(--ttd-cinnabar-light)", bgVar: "var(--ttd-delta-bad-bg)",
  },
  war_touched: {
    en: "War-Touched", vi: "Ảnh hưởng chiến sự", zh: "战火波及",
    tipEn: "Recent sect warfare has disrupted production and travel across this province.",
    tipVi: "Chiến sự tông môn gần đây làm gián đoạn sản xuất và giao thương trong châu.",
    tipZh: "近期宗门战事波及此州，影响产出与通行。",
    colorVar: "var(--ttd-delta-neg)", bgVar: "var(--ttd-delta-bad-bg)",
  },
  under_connected: {
    en: "Under-Connected", vi: "Thiếu thông thương", zh: "交通不足",
    tipEn: "Provincial road infrastructure trails usage, limiting market access.",
    tipVi: "Hạ tầng giao thông chưa theo kịp nhu cầu, làm giảm thông thương.",
    tipZh: "道路基建落后于负荷，限制市场通达度。",
    colorVar: "var(--ttd-delta-warn)", bgVar: "var(--ttd-parchment-well)",
  },
};

export function ProvinceModifiersTab({ province, lang }: { readonly province: ProvinceDetailView; readonly lang: UiLang }) {
  const stateBadges = computeProvinceStateBadges(province);
  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-modifiers-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Province States & Modifiers", "Trạng Thái & Hiệu Ứng Châu", "州府状态与修正")}</span>
      </h3>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid="province-state-badges">
        {stateBadges.length === 0 ? (
          <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-jade)" }} data-testid="province-state-peaceful">
            {uiText(lang, "Peaceful & Connected", "An định & Thông thương", "安宁通达")}
          </span>
        ) : (
          stateBadges.map((sb) => {
            const meta = STATE_BADGE_META[sb];
            const label = uiText(lang, meta.en, meta.vi, meta.zh);
            const tip = createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: `ui:prov:state:${province.province_id}:${sb}`,
              inlineFallback: buildInlineTooltip(`ui:prov:state:${province.province_id}:${sb}`, label, uiText(lang, meta.tipEn, meta.tipVi, meta.tipZh)),
            });
            return (
              <span
                key={sb}
                data-testid={`province-state-badge-${sb}`}
                {...tip}
                style={{ ...PILL_BADGE_STYLE, borderColor: meta.colorVar, backgroundColor: meta.bgVar, color: meta.colorVar, fontWeight: 700, cursor: "help" }}
              >
                {label}
              </span>
            );
          })
        )}
      </div>
      {province.breakdowns.length === 0 ? (
        <div style={NOTICE_STYLE}>{uiText(lang, "No modifiers recorded.", "Không có hiệu ứng bổ sung.", "暂无修正项。")}</div>
      ) : (
        province.breakdowns.map((bd, idx) => (
          <div key={`${bd.label_key}-${idx}`} style={{ borderLeft: "3px solid var(--ttd-brass-bright)", paddingLeft: 6 }}>
            <BreakdownTable breakdown={bd} l10n={getWindowL10n()} />
          </div>
        ))
      )}
    </section>
  );
}
