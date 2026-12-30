/** Localized wording for the wave-by-wave Heavenly Tribulation result hall (`T-024`). */

import type { TribulationWaveResultDto } from "@ttd/bridge-types";
import { formatRealm, humanizeSlug, uiText, type UiLang } from "../../components/panel_styles.js";
import type { TribulationResultPayload } from "./tribulation_logic.js";

/** What the wave strikes at: `body`, `qi`, `soul`, `thunder` or the closing Heavenly Gate. */
export function waveKindLabel(kind: string | null | undefined, lang: UiLang): string {
  switch (kind ?? "") {
    case "body": return uiText(lang, "Body", "Thân thể", "肉身");
    case "qi": return uiText(lang, "Qi", "Linh lực", "灵力");
    case "soul": return uiText(lang, "Soul", "Thần hồn", "神魂");
    case "heavenly_gate": return uiText(lang, "Heavenly Gate", "Thiên Môn", "天门");
    case "": case "thunder": return uiText(lang, "Thunder", "Thiên Lôi", "天雷");
    default: return humanizeSlug(kind ?? "");
  }
}

/** How a wave ended, as sent by the server. */
export function waveEndingLabel(wave: Pick<TribulationWaveResultDto, "cleared" | "ending">, lang: UiLang): string {
  if (wave.cleared) return uiText(lang, "Cleared", "Vượt qua", "渡过");
  switch (wave.ending) {
    case "ko": return uiText(lang, "Struck down", "Gục ngã", "被击倒");
    case "time": return uiText(lang, "Out of time", "Hết thời gian", "时限已到");
    case "flight": return uiText(lang, "Fled", "Bỏ chạy", "遁逃");
    default: return uiText(lang, "Failed", "Thất bại", "败北");
  }
}

export interface TribulationOutcomeText {
  readonly title: string;
  readonly line: string;
  readonly closing: string;
}

/** Ceremonial banner for the finished attempt. */
export function tribulationOutcomeText(result: TribulationResultPayload, targetRealmIndex: number, lang: UiLang): TribulationOutcomeText {
  const { waves_cleared: cleared, wave_count: total } = result;
  const tally = total === 0 ? "" : uiText(lang, ` (${cleared}/${total} waves)`, ` (${cleared}/${total} đợt)`, `（${cleared}/${total} 波）`);
  const realm = formatRealm(targetRealmIndex, lang);
  if (result.survived && result.is_ascension) {
    return {
      title: uiText(lang, "The Heavenly Gate opens", "Thiên Môn mở lối", "天门洞开") + tally,
      line: uiText(lang, "You ascended beyond the mortal world.", "Ngươi đã phi thăng, rời khỏi phàm giới.", "你已飞升，超脱凡尘。"),
      closing: uiText(lang, "Your mortal life is complete. Go to Succession.", "Kiếp phàm đã viên mãn. Tiến tới Truyền Thừa.", "凡世圆满。前往传承。"),
    };
  }
  if (result.survived) {
    return {
      title: uiText(lang, "The storm breaks: you live", "Kiếp vân tan: ngươi đã sống sót", "劫云散尽，渡劫成功") + tally,
      line: uiText(lang, `You entered ${realm}.`, `Đã bước vào ${realm}.`, `已踏入${realm}。`),
      closing: uiText(lang, "Tribulation cleared: claim your reward below.", "Độ kiếp thành công: nhận thưởng bên dưới.", "渡劫成功：请在下方领取赐福。"),
    };
  }
  if (result.fatal) {
    return {
      title: total === 0
        ? uiText(lang, "Qi deviation: the path ends here", "Tẩu hỏa nhập ma: đạo đồ dừng bước", "走火入魔，道途至此")
        : uiText(lang, "Heaven's judgement: the path ends here", "Thiên Kiếp đoạt mệnh: đạo đồ dừng bước", "天劫夺命，道途至此") + tally,
      line: total === 0
        ? uiText(lang, "The breakthrough failed and your own qi destroyed you.", "Đột phá thất bại, linh lực phản phệ đoạt mệnh.", "突破失败，灵力反噬夺命。")
        : uiText(lang, `Wave ${total === cleared ? total : cleared + 1} was the last you faced.`, `Đợt ${total === cleared ? total : cleared + 1} là đợt cuối ngươi đối mặt.`, `第 ${total === cleared ? total : cleared + 1} 波成为你最后一战。`),
      closing: uiText(lang, "Your legacy passes on. Go to Succession.", "Đạo thống truyền lại đời sau. Tiến tới Truyền Thừa.", "道统待传。前往传承。"),
    };
  }
  return {
    title: uiText(lang, "The breakthrough failed", "Đột phá bất thành", "突破未成"),
    line: uiText(lang, "The barrier held, so no tribulation descended.", "Bình cảnh chưa vỡ nên Thiên Kiếp không giáng.", "瓶颈未破，天劫未降。"),
    closing: uiText(lang, "Recover and prepare again.", "Hãy điều tức và chuẩn bị lại.", "调息恢复，再作准备。"),
  };
}
