/**
 * Pure mapping of the server `BreakthroughQuoteDto` onto the lines the Breakthrough panel and the
 * Heavenly Tribulation hall show (`T-024`). The simulation computes every number; nothing here
 * re-derives a chance, a cost or a threshold, so the panel can only show what the attempt will use.
 */

import type { BreakthroughQuoteDto } from "@ttd/bridge-types";
import type { BreakthroughSoftKneeData } from "../../components/BuildPreflightStrip.js";
import { formatNum, uiText, type UiLang } from "../../components/panel_styles.js";

/** Player choices that pick which quoted figure applies. */
export interface BreakthroughChoice {
  readonly useTalisman: boolean;
  readonly burnLife: boolean;
}

export interface BreakthroughQuoteView {
  readonly chancePct: number;
  /** The talisman is armed and the server counts it on this attempt. */
  readonly talismanApplied: boolean;
  /** Success-chance points the talisman adds after realm gating. */
  readonly talismanPp: number;
  readonly burnLifeArmed: boolean;
  readonly retryPct: number;
  /** Chance over both tries. Null with the talisman armed: the server quotes it without one. */
  readonly combinedPct: number | null;
  readonly failTamMaGain: number;
  readonly projectedFailTamMa: number;
  readonly backlashPct: number;
  readonly lethal: boolean;
  readonly lethalChancePct: number;
  readonly lethalThreshold: number;
}

/** Picks the quoted figures for the current talisman and burn-life choices. */
export function readBreakthroughQuote(quote: BreakthroughQuoteDto, choice: BreakthroughChoice): BreakthroughQuoteView {
  const talismanApplied = choice.useTalisman && quote.is_pill;
  return {
    chancePct: talismanApplied ? quote.chance_with_talisman_pct : quote.chance_pct,
    talismanApplied,
    talismanPp: quote.talisman_effective_pp,
    burnLifeArmed: choice.burnLife && quote.burn_life_available,
    retryPct: quote.retry_chance_pct,
    combinedPct: talismanApplied ? null : quote.combined_chance_pct,
    failTamMaGain: quote.fail_tam_ma_gain,
    projectedFailTamMa: quote.projected_fail_tam_ma,
    backlashPct: quote.backlash_after_fail_pct,
    lethal: quote.failure_is_lethal,
    lethalChancePct: quote.lethal_chance_pct,
    lethalThreshold: quote.lethal_threshold,
  };
}

/** Soft-knee badge data exactly as quoted (6 pp knee, 10 pp ceiling, overflow into backlash relief). */
export function quoteSoftKnee(quote: BreakthroughQuoteDto): BreakthroughSoftKneeData {
  return {
    rawExtrasPp: quote.extras_pp,
    effectiveExtrasPp: quote.effective_extras_pp,
    softKneePp: quote.soft_knee_pp,
    ceilingPp: quote.ceiling_pp,
    overflowPp: quote.overflow_pp,
    backlashMitigationFrac: quote.backlash_mitigation_frac,
  };
}

/** A penalty multiplier as the share it removes: 0.7 -> 30. */
export function multToCutPct(mult: number): number {
  return Math.max(0, Math.round((1 - mult) * 100));
}

/** Realm entry condition in the active language; empty when the realm has none. */
export function formatBreakthroughCondition(quote: BreakthroughQuoteDto, lang: UiLang): string {
  const [have = "", need = ""] = (quote.condition_text.match(/\d+(?:\.\d+)?/g) ?? []).map((n) => formatNum(Number(n), 2, lang));
  switch (quote.condition_kind) {
    case "density_min":
      return uiText(lang, `Spiritual qi here ${have} (needs ${need})`, `Linh khí nơi đây ${have} (cần ${need})`, `此地灵气 ${have}（需 ${need}）`);
    case "tam_ma_max":
      return uiText(lang, `Heart Demon ${have} (at most ${need})`, `Tâm ma ${have} (tối đa ${need})`, `心魔 ${have}（上限 ${need}）`);
    case "insight":
      return quote.condition_met
        ? uiText(lang, "Breakthrough insight gained", "Đã có cảm ngộ đột phá", "已得破境感悟")
        : uiText(lang, "Breakthrough insight not gained yet", "Chưa có cảm ngộ đột phá", "尚未获得破境感悟");
    default:
      return quote.condition_text;
  }
}

/** Says that Last Radiance is already in the quoted chance; empty when it is not at work. */
export function formatLastRadianceLine(quote: BreakthroughQuoteDto, lang: UiLang): string {
  if (!quote.cap22_active) return "";
  return uiText(
    lang,
    "Last Radiance (Hồi Quang Phản Chiếu) is active and counted in this chance.",
    "Hồi Quang Phản Chiếu đang kích hoạt, đã tính vào tỷ lệ này.",
    "回光返照已触发，已计入此几率。",
  );
}

/** The odds line: this attempt, then the burn-life retry when it is armed. */
export function formatQuoteOddsLine(view: BreakthroughQuoteView, lang: UiLang): string {
  const chance = formatNum(view.chancePct, 1, lang);
  const head = uiText(lang, `This attempt: ${chance}% success`, `Lần đột phá này: ${chance}% thành công`, `本次突破：${chance}% 成功`);
  if (!view.burnLifeArmed) return head;
  const retry = formatNum(view.retryPct, 1, lang);
  if (view.combinedPct === null) {
    return `${head} · ${uiText(lang, `burn-life retry ${retry}%`, `thử lại Thiêu Thọ ${retry}%`, `燃寿重试 ${retry}%`)}`;
  }
  const both = formatNum(view.combinedPct, 1, lang);
  return `${head} (→ ${both}% ${uiText(lang, "w/ burn-life retry", "kèm Thiêu Thọ", "含燃寿重试")})`;
}

/** Heart Demon after a failure and the qi-deviation chance that follows. */
export function formatQuoteFailLine(view: BreakthroughQuoteView, lang: UiLang): string {
  const pct = formatNum(view.backlashPct, 1, lang);
  const gain = formatNum(view.failTamMaGain, 1, lang);
  const total = formatNum(view.projectedFailTamMa, 1, lang);
  return uiText(
    lang,
    `Qi deviation: ${pct}% after failure (Heart Demon +${gain} → ${total})`,
    `Tẩu hỏa: ${pct}% nếu thất bại (Tâm ma +${gain} → ${total})`,
    `走火入魔：失败后 ${pct}%（心魔 +${gain} → ${total}）`,
  );
}

/** Death warning; the quoted death chance leaves the talisman out, so it is an upper bound once armed. */
export function formatQuoteLethalLine(view: BreakthroughQuoteView, lang: UiLang): string {
  const total = formatNum(view.projectedFailTamMa, 1, lang);
  const cap = formatNum(view.lethalThreshold, 0, lang);
  const pct = formatNum(view.lethalChancePct, 1, lang);
  const risk = view.talismanApplied
    ? uiText(lang, `at most ${pct}%`, `tối đa ${pct}%`, `至多 ${pct}%`)
    : `${pct}%`;
  return uiText(
    lang,
    `LETHAL THRESHOLD: failure takes Heart Demon to ${total} (limit ${cap}). Chance of death on this attempt: ${risk}.`,
    `NGƯỠNG TỬ VONG: thất bại đẩy Tâm ma lên ${total} (ngưỡng ${cap}). Nguy cơ bỏ mạng lần này: ${risk}.`,
    `致命阈值：失败将使心魔升至 ${total}（界限 ${cap}）。本次陨落几率：${risk}。`,
  );
}

/** Years burned on failure and the lifespan before and after. */
export function formatBurnLifeLine(quote: BreakthroughQuoteDto, view: BreakthroughQuoteView, yearsLeft: number, lang: UiLang): string {
  const cost = formatNum(quote.burn_age_cost, 1, lang);
  const before = formatNum(Math.max(0, yearsLeft), 0, lang);
  const after = formatNum(Math.max(0, yearsLeft - quote.burn_age_cost), 0, lang);
  const retry = formatNum(view.retryPct, 1, lang);
  const both = view.combinedPct === null ? "" : formatNum(view.combinedPct, 1, lang);
  const line = uiText(
    lang,
    `Age cost: −${cost}y · Lifespan left: ${before}y → ${after}y · Retry: ${retry}%`,
    `Tổn thọ: −${cost} năm · Thọ còn: ${before} → ${after} năm · Thử lại: ${retry}%`,
    `耗寿：−${cost}年 · 余寿：${before}→${after}年 · 重试：${retry}%`,
  );
  return both.length === 0 ? line : `${line} · ${uiText(lang, "Combined", "Tổng", "综合")}: ${both}%`;
}

/** Server outcome sentence in the active language; unknown sentences pass through unchanged. */
export function formatBreakthroughOutcome(message: string, lang: UiLang): string {
  const lower = message.toLowerCase();
  if (lower.includes("fatal qi deviation")) {
    return uiText(lang, "Qi deviation: the breakthrough failed and claimed your life.", "Tẩu hỏa nhập ma: đột phá thất bại, thân tử đạo tiêu.", "走火入魔：突破失败，身死道消。");
  }
  if (lower.includes("claimed your life")) {
    return uiText(lang, "The Heavenly Tribulation claimed your life.", "Thiên Kiếp đã đoạt mệnh ngươi.", "天劫夺命，道途至此而终。");
  }
  if (lower.includes("breakthrough unsuccessful")) {
    return lower.includes("qi backlash")
      ? uiText(lang, "The breakthrough failed, and your qi turned on you.", "Đột phá thất bại, linh lực phản phệ.", "突破失败，灵力反噬。")
      : uiText(lang, "The breakthrough failed.", "Đột phá thất bại.", "突破失败。");
  }
  if (lower.includes("breakthrough complete")) {
    const points = /\(\+(\d+)/.exec(message)?.[1];
    const done = uiText(lang, "Breakthrough complete.", "Đột phá thành công.", "突破成功。");
    return points === undefined ? done : `${done} ${uiText(lang, `+${points} Đạo Đồ points.`, `+${points} điểm Đạo Đồ.`, `道图点数 +${points}。`)}`;
  }
  if (lower.includes("ascen")) {
    return uiText(lang, "You passed the last tribulation and ascended.", "Đã vượt kiếp cuối cùng, phi thăng thành công.", "渡过末劫，飞升成功。");
  }
  return message;
}
