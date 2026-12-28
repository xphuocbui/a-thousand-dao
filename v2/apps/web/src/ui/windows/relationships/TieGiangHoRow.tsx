/**
 * Giang Hồ status badges & rich tooltips for relationship tie cards
 * (`relationships_window.gd:1221-1522`).
 */

import type { CSSProperties } from "react";
import { formatLt, uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { ExtendedTieRowDto } from "./tie_logic.js";

export interface TieGiangHoBadgesProps {
  readonly tie: ExtendedTieRowDto;
  readonly isDaoLu: boolean;
  readonly isFeud: boolean;
  readonly isDisciple: boolean;
  readonly lang: UiLang;
}

function pillStyle(bgVar: string, rimVar: string, fgVar: string): CSSProperties {
  return {
    display: "inline-flex", alignItems: "center", gap: 4, padding: "1px 6px", borderRadius: 2,
    border: `1px solid ${rimVar}`, backgroundColor: bgVar, color: fgVar,
    fontSize: "var(--ttd-text-xs)", fontWeight: 600,
  };
}

/** Renders rich Giang Hồ status badges with hover tooltips (`Co-Residing`, `Hộ Pháp`, `Travel Guard`, `Vendetta Heat`, `Alarm Array`). */
export function TieGiangHoBadges({ tie, isDaoLu, isFeud, isDisciple, lang }: TieGiangHoBadgesProps) {
  const showCoReside = isDaoLu && tie.co_residing;
  const showProtector = tie.protector_active === true || (isDisciple && tie.can_protect === true);
  const showTravelGuard = tie.travel_guard_active === true;
  const showFeudHeat = isFeud && (tie.in_player_region !== undefined || (tie.ambush_chance ?? 0) > 0 || (tie.vendetta_cooldown_left ?? 0) > 0);
  const showAlarm = isFeud && tie.alarm_protected === true;

  if (!showCoReside && !showProtector && !showTravelGuard && !showFeudHeat && !showAlarm) return null;

  const cultPct = Math.round(tie.daolu_cult_pct ?? 8);
  const protBonus = Math.round(tie.protector_bonus_pct ?? 0);
  const guardRedPct = Math.max(0, Math.round((1 - (tie.travel_guard_hazard_mult ?? 0.8)) * 100));
  const ambushPct = Math.round((tie.ambush_chance ?? 0) * 100);
  const cdLeft = tie.vendetta_cooldown_left ?? 0;

  return (
    <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid={`tie-giangho-badges-${tie.tie_id}`}>
      {showCoReside && (
        <span
          tabIndex={0}
          style={pillStyle("var(--ttd-codex-known-bg)", "var(--ttd-brass-bright)", "var(--ttd-gold-tab)")}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:rel:coreside:${tie.tie_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:rel:coreside:${tie.tie_id}`,
              uiText(lang, "Co-Reside (Đồng Cư Động Phủ)", "Đồng Cư Động Phủ", "同居洞府"),
              uiText(
                lang,
                `${tie.target_name} resides at your cave abode, granting +${cultPct}% cultivation speed when meditating together.`,
                `${tie.target_name} đang đồng cư tại động phủ của bạn, tăng +${cultPct}% tốc độ tu luyện khi cùng bế quan.`,
                `${tie.target_name} 与你同居洞府，共修时修炼速度 +${cultPct}%。`,
              ),
            ),
          })}
        >
          <img src="/assets/icons/ui/tie_dao_lu.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
          {uiText(lang, `Co-Residing (+${cultPct}% Cult.)`, `Đồng Cư (+${cultPct}% Tu Luyện)`, `同居 (+${cultPct}% 修炼)`)}
        </span>
      )}

      {showProtector && (
        <span
          tabIndex={0}
          style={pillStyle("var(--ttd-codex-known-bg)", "var(--ttd-brass-bright)", "var(--ttd-gold-tab)")}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:rel:hophap:${tie.tie_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:rel:hophap:${tie.tie_id}`,
              uiText(lang, "Breakthrough Protector (Hộ Pháp)", "Hộ Pháp Đột Phá", "突破护法"),
              uiText(
                lang,
                `${tie.target_name} stands guard as Hộ Pháp during your breakthroughs.`,
                `${tie.target_name} đứng ra Hộ Pháp khi bạn đột phá cảnh giới.`,
                `${tie.target_name} 可在你突破时担任护法。`,
              ),
            ),
          })}
        >
          <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
          {protBonus > 0
            ? uiText(lang, `Hộ Pháp (+${protBonus}%)`, `Hộ Pháp (+${protBonus}%)`, `护法 (+${protBonus}%)`)
            : uiText(lang, "Hộ Pháp", "Hộ Pháp", "护法")}
        </span>
      )}

      {showTravelGuard && (
        <span
          tabIndex={0}
          style={pillStyle("var(--ttd-lacquer-bg)", "var(--ttd-brass-bright)", "var(--ttd-gold-tab)")}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:rel:guard:${tie.tie_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:rel:guard:${tie.tie_id}`,
              uiText(lang, "Travel Guard", "Hộ Hành", "同行护卫"),
              uiText(
                lang,
                `${tie.target_name} travels alongside you, reducing road ambush hazard by ${guardRedPct}%.`,
                `${tie.target_name} đồng hành cùng bạn, giảm ${guardRedPct}% nguy cơ phục kích.`,
                `${tie.target_name} 与你同行，伏击风险降低 ${guardRedPct}%。`,
              ),
            ),
          })}
        >
          <img src="/assets/icons/ui/tie_companion.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
          {guardRedPct > 0
            ? uiText(lang, `Travel Guard (-${guardRedPct}% Ambush)`, `Hộ Hành (-${guardRedPct}% Phục Kích)`, `护卫 (-${guardRedPct}% 伏击)`)
            : uiText(lang, "Travel Guard", "Đang Hộ Hành", "护卫中")}
        </span>
      )}

      {showFeudHeat && (
        <span
          tabIndex={0}
          style={pillStyle(tie.in_player_region ? "var(--ttd-cinnabar)" : "var(--ttd-lacquer-bg)", "var(--ttd-brass-bright)", "var(--ttd-gold-tab)")}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:rel:vendetta:${tie.tie_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:rel:vendetta:${tie.tie_id}`,
              uiText(lang, "Vendetta Heat", "Độ Nguy Hiểm Thù Oán", "血仇威胁"),
              uiText(
                lang,
                `Feud rivals in your region can ambush you (${ambushPct}% seasonal hazard).`,
                `Kẻ thù cùng khu vực có thể phục kích bạn (${ambushPct}% nguy cơ mỗi mùa).`,
                `同域宿敌每季有 ${ambushPct}% 概率伏击你。`,
              ),
            ),
          })}
        >
          <img src="/assets/icons/ui/tie_feud.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
          {tie.in_player_region
            ? cdLeft > 0
              ? uiText(lang, `Vendetta Heat (CD ${cdLeft}s)`, `Thù Oán (Hồi ${cdLeft} mùa)`, `血仇 (冷却 ${cdLeft} 季)`)
              : uiText(lang, `Vendetta Heat · ${ambushPct}% Ambush`, `Thù Oán · ${ambushPct}% Phục Kích`, `血仇 · ${ambushPct}% 伏击`)
            : uiText(lang, "Distant Vendetta", "Thù Địch Ngoại Vực", "域外宿敌")}
        </span>
      )}

      {showAlarm && (
        <span
          tabIndex={0}
          style={pillStyle("var(--ttd-codex-known-bg)", "var(--ttd-brass-bright)", "var(--ttd-gold-tab)")}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:rel:alarm:${tie.tie_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:rel:alarm:${tie.tie_id}`,
              uiText(lang, "Alarm Array Protection", "Cảnh Giới Trận Bảo Hộ", "警戒阵法护持"),
              uiText(
                lang,
                "Your abode's Alarm Array halves vendetta ambush risk at this location.",
                "Cảnh Giới Trận tại động phủ giảm một nửa nguy cơ bị kẻ thù phục kích.",
                "洞府警戒阵法将此地伏击风险减半。",
              ),
            ),
          })}
        >
          {uiText(lang, "Alarm Array (-50%)", "Cảnh Giới Trận (-50%)", "警戒阵 (-50%)")}
        </span>
      )}
    </div>
  );
}

/** Builds rich Dispatch Errand tooltip summarizing cost, budget, and cooldown/shortfall reason. */
export function buildErrandTooltip(tie: ExtendedTieRowDto, lang: UiLang) {
  const cost = tie.errand_cost_lt ?? 0;
  const budget = tie.errand_budget_lt ?? 0;
  const cd = tie.errand_cooldown_left ?? 0;
  let body = uiText(
    lang,
    `Send ${tie.target_name} on a regional errand (cost: ${formatLt(cost)}, budget: ${formatLt(budget)}).`,
    `Phái ${tie.target_name} đi làm nhiệm vụ (chi phí: ${formatLt(cost)}, ngân sách: ${formatLt(budget)}).`,
    `派遣 ${tie.target_name} 执行任务（费用：${formatLt(cost)}，预算：${formatLt(budget)}）。`,
  );
  if (tie.errand_reason === "errand_cooldown" && cd > 0) {
    body = uiText(lang, `Errand on cooldown (${cd} season(s) left).`, `Đệ tử đang hồi sức (còn ${cd} mùa).`, `差遣冷却中（剩余 ${cd} 季）。`);
  } else if (tie.errand_reason === "insufficient_stones") {
    body = uiText(lang, `Need ${formatLt(cost)} to fund this errand.`, `Cần ${formatLt(cost)} để cấp lộ phí.`, `需要 ${formatLt(cost)} 灵石作为盘缠。`);
  }
  return buildInlineTooltip(
    `ui:rel:errand:${tie.tie_id}`,
    uiText(lang, "Dispatch Disciple Errand", "Phái Đệ Tử Xuất Hành", "派遣弟子"),
    body,
  );
}

/** Builds rich Call for Help tooltip summarizing %, favour-owed, and cooldown. */
export function buildSwornHelpTooltip(tie: ExtendedTieRowDto, lang: UiLang) {
  const pPct = Math.round(Math.max(0, Math.min(1, tie.p_help ?? 0.65)) * 100);
  const cd = tie.help_cooldown_left ?? 0;
  let body = uiText(
    lang,
    `Summon sworn sibling ${tie.target_name} for emergency aid (${pPct}% chance; creates a favour owed).`,
    `Nhờ nghĩa huynh/đệ ${tie.target_name} tương trợ (${pPct}% xác suất; nợ một ân tình).`,
    `呼唤结义 ${tie.target_name} 紧急驰援（成功率 ${pPct}%，欠下人情）。`,
  );
  if (tie.favour_owed === true) {
    body = uiText(
      lang,
      `You already owe ${tie.target_name} a favour — repay it before calling for aid again.`,
      `Bạn đang nợ ân tình ${tie.target_name} — hãy trả trước khi cầu viện tiếp.`,
      `你尚欠 ${tie.target_name} 人情，须偿还后再呼援。`,
    );
  } else if (cd > 0) {
    body = uiText(
      lang,
      `Sworn sibling aid on cooldown (${cd} season(s) remaining).`,
      `Cầu viện kết nghĩa đang hồi (${cd} mùa còn lại).`,
      `结义呼援冷却中（剩余 ${cd} 季）。`,
    );
  }
  return buildInlineTooltip(
    `ui:rel:help:${tie.tie_id}`,
    uiText(lang, "Call Sworn Sibling for Help", "Cầu Viện Kết Nghĩa", "结义呼援"),
    body,
  );
}
