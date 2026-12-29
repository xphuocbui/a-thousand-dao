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
  readonly lang: UiLang;
}

function pillStyle(bgVar: string, rimVar: string, fgVar: string): CSSProperties {
  return {
    display: "inline-flex", alignItems: "center", gap: 4, padding: "1px 6px", borderRadius: 2,
    border: `1px solid ${rimVar}`, backgroundColor: bgVar, color: fgVar,
    fontSize: "var(--ttd-text-xs)", fontWeight: 600,
  };
}

function vendettaBody(tie: ExtendedTieRowDto, ambushPct: number | null, cooldown: number, lang: UiLang): string {
  if (tie.in_player_region !== true) {
    return uiText(lang, `${tie.target_name} is in another region and cannot ambush you for now.`, `${tie.target_name} đang ở khu vực khác, tạm thời không thể phục kích bạn.`, `${tie.target_name} 身在他域，暂时无法伏击你。`);
  }
  if (cooldown > 0) {
    return uiText(lang, `${tie.target_name} shares your region but will not strike again for ${cooldown} season(s).`, `${tie.target_name} ở cùng khu vực nhưng sẽ chưa ra tay lại trong ${cooldown} mùa.`, `${tie.target_name} 与你同域，但 ${cooldown} 季内不会再出手。`);
  }
  const odds = ambushPct !== null ? ` (${ambushPct}%)` : "";
  return uiText(lang, `${tie.target_name} shares your region and may ambush you this season${odds}.`, `${tie.target_name} ở cùng khu vực và có thể phục kích bạn trong mùa này${odds}.`, `${tie.target_name} 与你同域，本季可能伏击你${odds}。`);
}

/** Renders rich Giang Hồ status badges with hover tooltips (`Co-Residing`, `Hộ Pháp`, `Travel Guard`, `Vendetta Heat`, `Alarm Array`). */
export function TieGiangHoBadges({ tie, isDaoLu, isFeud, lang }: TieGiangHoBadgesProps) {
  if (!tie.alive) return null;
  const showCoReside = isDaoLu && tie.co_residing;
  const protecting = tie.protector_active === true;
  const showProtector = protecting || tie.can_protect === true;
  const showTravelGuard = tie.travel_guard_active === true;
  const showFeudHeat = isFeud && (typeof tie.in_player_region === "boolean" || (tie.ambush_chance ?? 0) > 0 || (tie.vendetta_cooldown_left ?? 0) > 0);
  const showAlarm = isFeud && tie.alarm_protected === true;

  if (!showCoReside && !showProtector && !showTravelGuard && !showFeudHeat && !showAlarm) return null;

  const cultPct = Math.round(tie.daolu_cult_pct ?? 8);
  const protBonus = Math.round(tie.protector_bonus_pct ?? 0);
  const guardRedPct = Math.max(0, Math.round((1 - (tie.travel_guard_hazard_mult ?? 0.8)) * 100));
  const ambushPct = typeof tie.ambush_chance === "number" ? Math.round(tie.ambush_chance * 100) : null;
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
          data-testid={`tie-protector-${tie.tie_id}`}
          data-active={protecting ? "true" : "false"}
          style={pillStyle(protecting ? "var(--ttd-codex-known-bg)" : "var(--ttd-lacquer-bg)", protecting ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)", "var(--ttd-gold-tab)")}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: `ui:rel:hophap:${tie.tie_id}`,
            inlineFallback: buildInlineTooltip(
              `ui:rel:hophap:${tie.tie_id}`,
              uiText(lang, "Breakthrough Protector (Hộ Pháp)", "Hộ Pháp Đột Phá", "突破护法"),
              protecting
                ? uiText(
                    lang,
                    `${tie.target_name} is standing guard as Hộ Pháp for your breakthrough.`,
                    `${tie.target_name} đang đứng ra Hộ Pháp cho lần đột phá của bạn.`,
                    `${tie.target_name} 正为你的突破护法。`,
                  )
                : uiText(
                    lang,
                    `${tie.target_name} is of your realm or higher and bears no grudge, so they can stand guard as Hộ Pháp for a breakthrough.`,
                    `${tie.target_name} có cảnh giới không thấp hơn bạn và không có thù oán, nên có thể Hộ Pháp khi bạn đột phá.`,
                    `${tie.target_name} 境界不低于你且无仇怨，可在你突破时护法。`,
                  ),
            ),
          })}
        >
          <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
          {protBonus > 0
            ? uiText(lang, `Hộ Pháp (+${protBonus}%)`, `Hộ Pháp (+${protBonus}%)`, `护法 (+${protBonus}%)`)
            : protecting
              ? uiText(lang, "Hộ Pháp", "Hộ Pháp", "护法")
              : uiText(lang, "Can be Hộ Pháp", "Có thể Hộ Pháp", "可任护法")}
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
              vendettaBody(tie, ambushPct, cdLeft, lang),
            ),
          })}
        >
          <img src="/assets/icons/ui/tie_feud.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
          {tie.in_player_region
            ? cdLeft > 0
              ? uiText(lang, `Vendetta Heat (CD ${cdLeft}s)`, `Thù Oán (Hồi ${cdLeft} mùa)`, `血仇 (冷却 ${cdLeft} 季)`)
              : ambushPct !== null
                ? uiText(lang, `Vendetta Heat · ${ambushPct}% Ambush`, `Thù Oán · ${ambushPct}% Phục Kích`, `血仇 · ${ambushPct}% 伏击`)
                : uiText(lang, "Vendetta Heat · In your region", "Thù Oán · Cùng khu vực", "血仇 · 同在一域")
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

/** Explains that Visit plans a journey rather than leaving at once. */
export function buildVisitTooltip(key: string, name: string, lang: UiLang) {
  return buildInlineTooltip(
    `ui:rel:visit:${key}`,
    uiText(lang, "Visit", "Tới thăm", "拜访"),
    uiText(lang, `Plan the journey to ${name} in Season Focus. Nothing is spent until you end the season.`, `Lên hành trình tới chỗ ${name} trong Trọng Tâm Mùa. Chưa tốn gì cho tới khi kết thúc mùa.`, `在本季重心中安排前往 ${name} 处的行程，结束本季前不会有任何消耗。`),
  );
}

/** Builds rich Dispatch Errand tooltip summarizing cost, budget, and cooldown/shortfall reason. */
export function buildErrandTooltip(tie: ExtendedTieRowDto, lang: UiLang) {
  const cost = tie.errand_cost_lt ?? 0;
  const cd = tie.errand_cooldown_left ?? 0;
  let body = uiText(
    lang,
    `Send ${tie.target_name} on a regional errand (from ${formatLt(cost)}).`,
    `Phái ${tie.target_name} đi làm nhiệm vụ (từ ${formatLt(cost)}).`,
    `派遣 ${tie.target_name} 执行任务（${formatLt(cost)} 起）。`,
  );
  if (cd > 0) {
    body = uiText(lang, `${tie.target_name} is already on an errand (${cd} season(s) left).`, `${tie.target_name} đang đi làm nhiệm vụ (còn ${cd} mùa).`, `${tie.target_name} 正在外执行差遣（剩余 ${cd} 季）。`);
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
