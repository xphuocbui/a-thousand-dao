/**
 * Localized string helpers for Fight Arena, Verdict/Autopsy, Log Drawer, Vitals,
 * Bottom Trays, Playback Bar, and Formation Board (`RC608-P1-29`, split from `fight_dashboard_data.ts`).
 */

import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { getWindowL10n } from "../../components/window_runtime.js";

const REALM_NAMES_EN = ["Qi Refining", "Foundation", "Golden Core", "Nascent Soul", "Deity Transformation"] as const;
const REALM_NAMES_VI = ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"] as const;
const REALM_NAMES_ZH = ["练气", "筑基", "结丹", "元婴", "化神"] as const;

/** Shorthand Fight UI localization helper supporting `en`, `vi`, `zh_CN`, and `en_PSEUDO`. */
export function trFight(lang: SupportedUiLocale, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh, getWindowL10n());
}

/** Localized cultivation realm label (`0..4`). */
export function localizedRealmLabel(realmIndex: number, lang: SupportedUiLocale = "en"): string {
  const idx = Math.min(4, Math.max(0, Math.round(realmIndex)));
  const en = REALM_NAMES_EN[idx] ?? "Cultivator";
  const vi = REALM_NAMES_VI[idx] ?? "Tu sĩ";
  const zh = REALM_NAMES_ZH[idx] ?? "修士";
  return trFight(lang, en, vi, zh);
}

/** Localized combat ending verb (`0 = Knockout`, `2 = Flight`, else `Decision`). */
export function localizedEndingVerb(ending: number, lang: SupportedUiLocale = "en"): string {
  if (ending === 0) return trFight(lang, "Knockout", "Hạ gục", "击倒");
  if (ending === 2) return trFight(lang, "Flight", "Độn tẩu", "遁走");
  return trFight(lang, "Decision", "Phân thắng bại", "裁定");
}

/** Localized fight verdict headline and bullet copy (`RC608-P1-29`). */
export function formatVerdictCopy(params: {
  readonly lang: SupportedUiLocale;
  readonly ending: number;
  readonly durSec: number;
  readonly won: boolean;
  readonly draw: boolean;
  readonly playerName: string;
  readonly foeName: string;
  readonly kindShare: number;
  readonly topKindLabel: string;
  readonly topArtLabel: string;
  readonly artShare: number;
  readonly dealtFinal: number;
  readonly takenFinal: number;
  readonly firstQiDryMs: number | null;
  readonly qiEnd: number;
  readonly qiMax: number;
  readonly firstHeavyMs: number | null;
}): {
  readonly headline: string;
  readonly bulletOne: string;
  readonly bulletTwo: string;
  readonly bulletThree: string;
  readonly qiExhaustLabel: string;
  readonly turningPoint: string;
} {
  const {
    lang,
    ending,
    durSec,
    won,
    draw,
    playerName,
    foeName,
    kindShare,
    topKindLabel,
    topArtLabel,
    artShare,
    dealtFinal,
    takenFinal,
    firstQiDryMs,
    qiEnd,
    qiMax,
    firstHeavyMs,
  } = params;
  const endVerb = localizedEndingVerb(ending, lang);
  const outcomeText = draw
    ? trFight(lang, "draw", "hòa", "平局")
    : won
      ? trFight(lang, "you won", "bạn thắng", "你获胜")
      : trFight(lang, `${foeName} won`, `${foeName} thắng`, `${foeName} 获胜`);
  const headline = trFight(
    lang,
    `${endVerb} at ${durSec.toFixed(1)} s: ${outcomeText}`,
    `${endVerb} ở ${durSec.toFixed(1)}s: ${outcomeText}`,
    `${endVerb}于 ${durSec.toFixed(1)} 秒：${outcomeText}`,
  );
  const bulletOne = trFight(
    lang,
    `${kindShare}% of damage ${playerName} took was ${topKindLabel}`,
    `${kindShare}% sát thương ${playerName} chịu là ${topKindLabel}`,
    `${playerName} 所受伤害中 ${kindShare}% 来自 ${topKindLabel}`,
  );
  const bulletTwo = trFight(
    lang,
    `${topArtLabel} dealt ${artShare}% of incoming pressure`,
    `${topArtLabel} gây ${artShare}% áp lực sát thương`,
    `${topArtLabel} 造成了 ${artShare}% 的承伤压力`,
  );
  const bulletThree = trFight(
    lang,
    `${playerName} dealt ${dealtFinal.toLocaleString()} and took ${takenFinal.toLocaleString()}`,
    `${playerName} gây ${dealtFinal.toLocaleString()} và chịu ${takenFinal.toLocaleString()} sát thương`,
    `${playerName} 造成 ${dealtFinal.toLocaleString()} 伤害，承受 ${takenFinal.toLocaleString()} 伤害`,
  );
  const qiExhaustLabel =
    firstQiDryMs !== null
      ? trFight(
          lang,
          `Dry at ${(firstQiDryMs / 1000).toFixed(1)} s`,
          `Cạn ở ${(firstQiDryMs / 1000).toFixed(1)}s`,
          `于 ${(firstQiDryMs / 1000).toFixed(1)} 秒耗尽`,
        )
      : qiEnd <= 1
        ? trFight(lang, "Dry by end", "Cạn khi kết thúc", "结束时耗尽")
        : trFight(
            lang,
            `${Math.round(qiEnd)} / ${Math.round(qiMax)} left`,
            `Còn ${Math.round(qiEnd)} / ${Math.round(qiMax)}`,
            `剩余 ${Math.round(qiEnd)} / ${Math.round(qiMax)}`,
          );
  const turningPoint =
    firstHeavyMs !== null
      ? trFight(
          lang,
          `Heavy break at ${(firstHeavyMs / 1000).toFixed(1)} s`,
          `Đòn nặng ở ${(firstHeavyMs / 1000).toFixed(1)}s`,
          `重创节点：${(firstHeavyMs / 1000).toFixed(1)} 秒`,
        )
      : trFight(lang, "Steady exchange", "Giao đấu cân bằng", "势均力敌");
  return { headline, bulletOne, bulletTwo, bulletThree, qiExhaustLabel, turningPoint };
}

/** Localizes the 5 canonical floating callout tokens (`KO!`, `LAST STAND!`, `REFUSED!`, `EVADE`, `WARD`) (`W21-06-08`). */
export function localizeFloatingNumberText(
  text: string,
  kind: "damage" | "crit" | "heal" | "evade" | "ward" | "status" | "ko",
  lang: SupportedUiLocale,
): string {
  if (kind === "damage" || kind === "crit") return `-${text}`;
  const up = text.trim().toUpperCase();
  if (up === "KO!") return trFight(lang, "KO!", "HẠ GỤC!", "击倒！");
  if (up === "LAST STAND!") return trFight(lang, "LAST STAND!", "HỒI QUANG!", "绝境回光！");
  if (up === "REFUSED!") return trFight(lang, "REFUSED!", "KHÁNG TỬ!", "逆命拒死！");
  if (up === "EVADE") return trFight(lang, "EVADE", "NÉ TRÁNH", "闪避");
  if (up === "WARD") return trFight(lang, "WARD", "HỘ THUẪN", "护盾");
  return text;
}
