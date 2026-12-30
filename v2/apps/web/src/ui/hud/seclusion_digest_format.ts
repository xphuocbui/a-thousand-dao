/**
 * Deterministic formatting & anti-spam toast projection for `T-059` Seclusion Digest
 * (`SeclusionDigestDto`) and Per-Season Receipts (`SeclusionSeasonReceiptDto`).
 */

import type { SeclusionDigestDto, SeclusionSeasonReceiptDto, TurnLoopReceiptDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import type { SeasonPausePayload } from "./SeasonPauseBanner.js";
import type { ToastItem, ToastKind } from "./ToastStack.js";

function sdText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

function formatCompactNum(v: number): string {
  if (!Number.isFinite(v)) return "0";
  if (Math.abs(v) >= 100 || Math.abs(v - Math.round(v)) < 0.05) {
    return String(Math.round(v));
  }
  return v.toFixed(1);
}

function formatSignedNum(v: number): string {
  const num = formatCompactNum(Math.abs(v));
  if (v > 0) return `+${num}`;
  if (v < 0) return `-${num}`;
  return "0";
}

function seasonName(season: number, locale: string): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  if (idx === 0) return sdText(locale, "Spring", "Xuân", "春");
  if (idx === 1) return sdText(locale, "Summer", "Hạ", "夏");
  if (idx === 2) return sdText(locale, "Autumn", "Thu", "秋");
  return sdText(locale, "Winter", "Đông", "冬");
}

function formatYearSeason(year: number, season: number, locale: string): string {
  const s = seasonName(season, locale);
  if (locale === "vi") return `N${year} ${s}`;
  if (locale === "zh_CN") return `${year}年${s}`;
  return `Y${year} ${s}`;
}

export interface SeclusionDigestBadge {
  readonly id: string;
  readonly label: string;
  readonly tone: "positive" | "neutral" | "warning";
}

export interface SeclusionReceiptsEventDetail {
  readonly receipts: readonly SeclusionSeasonReceiptDto[];
  readonly locale?: string;
  readonly idPrefix?: string;
}

/** Localizes a seclusion/cultivation turn verb slug (`closed_door`, `cultivate`, `retreat_until_ripe`). */
export function formatSeclusionVerbLabel(verb: string, locale: string): string {
  switch (verb.trim().toLowerCase()) {
    case "closed_door":
      return sdText(locale, "Closed-Door Seclusion", "Bế Quan Tu Luyện", "闭关修炼");
    case "retreat_until_ripe":
      return sdText(locale, "Retreat Until Ripe", "Bế Quan Chờ Linh Thảo", "闭关待草熟");
    case "cultivate":
      return sdText(locale, "Multi-Season Cultivation", "Tu Luyện Dài Kỳ", "持续修炼");
    default:
      return sdText(locale, "Seclusion Digest", "Tổng Kết Bế Quan", "闭关纪要");
  }
}

/** Localizes canonical wake/stop reasons from `SeclusionDigestDto.wake_reason` without raw snake_case leaks. */
export function formatSeclusionWakeReason(wakeReason: string, locale: string): string {
  switch (wakeReason.trim().toLowerCase()) {
    case "breakthrough_bottleneck":
      return sdText(locale, "Breakthrough bottleneck reached", "Chạm bình cảnh đột phá", "触及突破瓶颈");
    case "modal_blocker":
      return sdText(locale, "Pending decision required", "Có biến cố chờ quyết định", "遇事待决");
    case "life_over":
      return sdText(locale, "Life ended", "Sinh mệnh kết thúc", "寿终");
    case "critical_health":
      return sdText(locale, "Critical health or injury", "Trọng thương nguy kịch", "身受重伤");
    case "low_lifespan":
      return sdText(locale, "Low lifespan warning", "Thọ nguyên báo động", "寿元将尽");
    case "ripe_herb":
      return sdText(locale, "Spirit herb ripened", "Linh thảo đã chín", "灵草成熟");
    case "herb_batch_ready":
      return sdText(locale, "Herb batch ready to brew", "Đủ linh thảo luyện đan", "灵草已齐可开炉");
    case "known_death":
      return sdText(locale, "A known cultivator died", "Người quen qua đời", "故人陨落");
    case "quest_deadline":
      return sdText(locale, "Quest deadline approaching", "Nhiệm vụ sắp hết hạn", "任务将到期");
    case "heart_demon":
      return sdText(locale, "Heart demon stirred", "Tâm ma dấy động", "心魔滋生");
    case "watched_auction":
      return sdText(locale, "Watched auction opened", "Đấu giá theo dõi mở", "关注拍卖开启");
    case "upkeep_shortfall":
      return sdText(locale, "Abode upkeep shortfall", "Thiếu phí động phủ", "洞府维护不足");
    case "open_secret_realm":
      return sdText(locale, "Secret realm opened", "Bí cảnh mở cửa", "秘境开启");
    case "completed":
    default:
      return sdText(locale, "Session completed", "Hoàn tất kỳ tu luyện", "修行期满");
  }
}

/** Returns the authoritative 3–5 factual digest lines, falling back deterministically if `digest.lines` is sparse. */
export function buildSeclusionDigestLines(digest: SeclusionDigestDto, locale: string): readonly string[] {
  const authored = (digest.lines ?? [])
    .map((line) => line.trim())
    .filter((line) => line.length > 0);
  if (authored.length >= 3) return authored.slice(0, 5);

  const fallback: string[] = [];
  const tv = formatCompactNum(Math.max(0, digest.tu_vi_gained));
  if (digest.realm_changed) {
    fallback.push(
      sdText(
        locale,
        `Cultivation: +${tv} Tu Vi, realm advanced over ${digest.seasons_elapsed} season(s).`,
        `Tu luyện: +${tv} tu vi, đột phá cảnh giới (${digest.seasons_elapsed} mùa).`,
        `修炼：修为 +${tv}，境界跃迁（历时 ${digest.seasons_elapsed} 季）。`,
      ),
    );
  } else if (digest.levels_gained > 0) {
    fallback.push(
      sdText(
        locale,
        `Cultivation: +${tv} Tu Vi, +${digest.levels_gained} layer(s) over ${digest.seasons_elapsed} season(s).`,
        `Tu luyện: +${tv} tu vi, tăng ${digest.levels_gained} tầng (${digest.seasons_elapsed} mùa).`,
        `修炼：修为 +${tv}，精进 ${digest.levels_gained} 层（历时 ${digest.seasons_elapsed} 季）。`,
      ),
    );
  } else {
    fallback.push(
      sdText(
        locale,
        `Cultivation: +${tv} Tu Vi over ${digest.seasons_elapsed} season(s).`,
        `Tu luyện: +${tv} tu vi qua ${digest.seasons_elapsed} mùa.`,
        `修炼：历时 ${digest.seasons_elapsed} 季，修为 +${tv}。`,
      ),
    );
  }

  fallback.push(
    sdText(
      locale,
      `Ties & rivals: +${digest.new_ties_count} new, -${digest.lost_ties_count} ended, rivals ${formatSignedNum(digest.rivals_delta)}, ${digest.known_deaths_count} known death(s).`,
      `Nhân mạch: +${digest.new_ties_count} kết giao, -${digest.lost_ties_count} đứt gãy, đối thủ ${formatSignedNum(digest.rivals_delta)}, ${digest.known_deaths_count} người quen qua đời.`,
      `因果：新结 ${digest.new_ties_count}，失散 ${digest.lost_ties_count}，宿敌变化 ${formatSignedNum(digest.rivals_delta)}，故人陨落 ${digest.known_deaths_count}。`,
    ),
  );

  fallback.push(
    digest.sect_changed
      ? sdText(
          locale,
          "Sect: your sect affiliation changed during seclusion.",
          "Tông môn: địa vị tông môn đã thay đổi.",
          "宗门：所属宗门已发生变动。",
        )
      : sdText(
          locale,
          `Sect: standing changed by ${formatSignedNum(digest.sect_standing_delta)}.`,
          `Tông môn: cống hiến thay đổi ${formatSignedNum(digest.sect_standing_delta)}.`,
          `宗门：宗门声望变化 ${formatSignedNum(digest.sect_standing_delta)}。`,
        ),
  );

  if (digest.newly_unlocked.length > 0) {
    fallback.push(
      `${sdText(locale, "Unlocked", "Mới mở", "新解锁")}: ${digest.newly_unlocked.join(", ")}.`,
    );
  }
  fallback.push(
    `${sdText(locale, "Wake reason", "Lý do tỉnh", "出关缘由")}: ${formatSeclusionWakeReason(digest.wake_reason, locale)}.`,
  );

  const merged = [...authored];
  for (const line of fallback) {
    if (merged.length >= 5) break;
    if (!merged.includes(line)) merged.push(line);
  }
  return merged.slice(0, 5);
}

/** Projects structured `SeclusionDigestDto` counters into concise visual pills for `SeclusionDigestPanel`. */
export function buildSeclusionDigestBadges(digest: SeclusionDigestDto, locale: string): readonly SeclusionDigestBadge[] {
  const badges: SeclusionDigestBadge[] = [];
  const tv = formatCompactNum(Math.max(0, digest.tu_vi_gained));
  badges.push({
    id: "tu_vi",
    label: sdText(locale, `+${tv} Tu Vi`, `+${tv} Tu vi`, `修为 +${tv}`),
    tone: digest.tu_vi_gained > 0 ? "positive" : "neutral",
  });
  if (digest.realm_changed) {
    badges.push({
      id: "realm",
      label: sdText(locale, "Realm Advanced", "Đột Phá Cảnh Giới", "境界跃迁"),
      tone: "positive",
    });
  } else if (digest.levels_gained > 0) {
    badges.push({
      id: "layers",
      label: sdText(
        locale,
        `+${digest.levels_gained} Layer${digest.levels_gained === 1 ? "" : "s"}`,
        `+${digest.levels_gained} Tầng`,
        `+${digest.levels_gained} 层`,
      ),
      tone: "positive",
    });
  }
  if (digest.new_ties_count > 0 || digest.lost_ties_count > 0) {
    badges.push({
      id: "ties",
      label: sdText(
        locale,
        `Ties +${digest.new_ties_count}/-${digest.lost_ties_count}`,
        `Nhân mạch +${digest.new_ties_count}/-${digest.lost_ties_count}`,
        `因果 +${digest.new_ties_count}/-${digest.lost_ties_count}`,
      ),
      tone: digest.lost_ties_count > digest.new_ties_count ? "warning" : "neutral",
    });
  }
  if (digest.rivals_delta !== 0) {
    badges.push({
      id: "rivals",
      label: sdText(
        locale,
        `Rivals ${formatSignedNum(digest.rivals_delta)}`,
        `Đối thủ ${formatSignedNum(digest.rivals_delta)}`,
        `宿敌 ${formatSignedNum(digest.rivals_delta)}`,
      ),
      tone: digest.rivals_delta > 0 ? "warning" : "positive",
    });
  }
  if (digest.known_deaths_count > 0) {
    badges.push({
      id: "deaths",
      label: sdText(
        locale,
        `${digest.known_deaths_count} Known Death${digest.known_deaths_count === 1 ? "" : "s"}`,
        `${digest.known_deaths_count} Người Quen Mất`,
        `${digest.known_deaths_count} 位故人陨落`,
      ),
      tone: "warning",
    });
  }
  if (digest.sect_changed) {
    badges.push({
      id: "sect",
      label: sdText(locale, "Sect Changed", "Đổi Tông Môn", "宗门变动"),
      tone: "warning",
    });
  } else if (Math.abs(digest.sect_standing_delta) >= 0.05) {
    badges.push({
      id: "standing",
      label: sdText(
        locale,
        `Sect ${formatSignedNum(digest.sect_standing_delta)}`,
        `Tông môn ${formatSignedNum(digest.sect_standing_delta)}`,
        `宗门 ${formatSignedNum(digest.sect_standing_delta)}`,
      ),
      tone: digest.sect_standing_delta >= 0 ? "positive" : "warning",
    });
  }
  return badges;
}

const WARNING_HIGHLIGHT_RE = /death|died|fall|injur|wound|shortfall|demon|lifespan|qua đời|trọng thương|thiếu phí|tâm ma|thọ nguyên|陨落|重伤|不足|心魔|寿元/i;

function classifyReceiptToastKind(r: SeclusionSeasonReceiptDto): ToastKind {
  if (r.levels_gained > 0) return "milestone";
  if (r.highlight && WARNING_HIGHLIGHT_RE.test(r.highlight)) return "warning";
  return "notice";
}

function receiptToToast(
  r: SeclusionSeasonReceiptDto,
  idx: number,
  locale: string,
  idPrefix: string,
): ToastItem {
  const kind = classifyReceiptToastKind(r);
  const title = r.line.trim().length > 0
    ? r.line.trim()
    : `${formatYearSeason(r.year, r.season, locale)}: +${formatCompactNum(r.tu_vi_delta)} ${sdText(locale, "Tu Vi", "tu vi", "修为")}`;
  const detail = r.highlight && r.highlight.trim().length > 0 ? r.highlight.trim() : undefined;
  return {
    id: `${idPrefix}-${r.year}-${r.season}-${idx}`,
    kind,
    title,
    ...(detail !== undefined ? { detail } : {}),
    ...(r.levels_gained > 0 ? { iconUrl: "/assets/icons/ui/medallion_breakthrough.png" } : {}),
    isSeclusionReceipt: true,
  };
}

/**
 * Coalesces per-season `SeclusionSeasonReceiptDto[]` into at most `maxToasts` (default 3)
 * high-signal `ToastItem` cards so long multi-season loops never spam or overlap `ToastStack`.
 */
export function buildSeclusionReceiptToasts(
  receipts: readonly SeclusionSeasonReceiptDto[],
  locale: string,
  options?: { readonly maxToasts?: number; readonly idPrefix?: string },
): readonly ToastItem[] {
  if (receipts.length === 0) return [];
  const cap = Math.max(1, Math.min(3, Math.trunc(options?.maxToasts ?? 3)));
  const idPrefix = options?.idPrefix ?? "seclusion-receipt";

  const notable = receipts
    .map((receipt, index) => ({ receipt, index }))
    .filter(({ receipt }) => receipt.levels_gained > 0 || Boolean(receipt.highlight && receipt.highlight.trim().length > 0));

  if (notable.length === 0) {
    if (receipts.length === 1) {
      return [receiptToToast(receipts[0]!, 0, locale, idPrefix)];
    }
    const first = receipts[0]!;
    const last = receipts[receipts.length - 1]!;
    const totalTuVi = receipts.reduce((sum, r) => sum + Math.max(0, r.tu_vi_delta), 0);
    const span = `${formatYearSeason(first.year, first.season, locale)} – ${formatYearSeason(last.year, last.season, locale)}`;
    return [
      {
        id: `${idPrefix}-summary-${first.year}-${first.season}-${last.year}-${last.season}`,
        kind: "notice",
        title: sdText(
          locale,
          `${receipts.length} quiet seasons of cultivation (+${formatCompactNum(totalTuVi)} Tu Vi)`,
          `${receipts.length} mùa tu luyện bình yên (+${formatCompactNum(totalTuVi)} tu vi)`,
          `潜修 ${receipts.length} 季平安无事（修为 +${formatCompactNum(totalTuVi)}）`,
        ),
        detail: span,
        isSeclusionReceipt: true,
      },
    ];
  }

  // Prioritize layer-ups first, then latest highlights, keeping chronological order in the final slice.
  const ranked = [...notable].sort((a, b) => {
    const aLayer = a.receipt.levels_gained > 0 ? 1 : 0;
    const bLayer = b.receipt.levels_gained > 0 ? 1 : 0;
    if (aLayer !== bLayer) return bLayer - aLayer;
    return b.index - a.index;
  });

  if (notable.length <= cap) {
    return notable.map(({ receipt, index }) => receiptToToast(receipt, index, locale, idPrefix));
  }

  const keepCount = Math.max(1, cap - 1);
  const kept = ranked.slice(0, keepCount).sort((a, b) => a.index - b.index);
  const keptIndices = new Set(kept.map((item) => item.index));
  const omitted = receipts.filter((_, idx) => !keptIndices.has(idx));
  const omittedTuVi = omitted.reduce((sum, r) => sum + Math.max(0, r.tu_vi_delta), 0);
  const omittedLayers = omitted.reduce((sum, r) => sum + Math.max(0, r.levels_gained), 0);
  const omittedHighlights = omitted.filter((r) => Boolean(r.highlight && r.highlight.trim().length > 0)).length;

  const summaryParts = [
    sdText(locale, `+${formatCompactNum(omittedTuVi)} Tu Vi`, `+${formatCompactNum(omittedTuVi)} tu vi`, `修为 +${formatCompactNum(omittedTuVi)}`),
  ];
  if (omittedLayers > 0) {
    summaryParts.push(sdText(locale, `+${omittedLayers} layer(s)`, `+${omittedLayers} tầng`, `+${omittedLayers} 层`));
  }
  if (omittedHighlights > 0) {
    summaryParts.push(sdText(locale, `${omittedHighlights} event note(s)`, `${omittedHighlights} ghi chú`, `${omittedHighlights} 条纪事`));
  }

  const summaryToast: ToastItem = {
    id: `${idPrefix}-coalesced-${omitted.length}-${receipts[receipts.length - 1]!.year}-${receipts[receipts.length - 1]!.season}`,
    kind: omittedLayers > 0 ? "milestone" : "notice",
    title: sdText(
      locale,
      `+${omitted.length} earlier season receipt(s) coalesced`,
      `Gộp thêm ${omitted.length} mùa tu luyện trước đó`,
      `另汇总 ${omitted.length} 季闭关记录`,
    ),
    detail: summaryParts.join(" · "),
    ...(omittedLayers > 0 ? { iconUrl: "/assets/icons/ui/medallion_breakthrough.png" } : {}),
    isSeclusionReceipt: true,
  };

  return [
    summaryToast,
    ...kept.map(({ receipt, index }) => receiptToToast(receipt, index, locale, idPrefix)),
  ];
}

/**
 * Returns true only for real seclusion or multi-season cultivation loops (`T-059`).
 * Excludes ordinary 1-season `End Turn: Cultivate` (`requested_seasons <= 1 && seasons_elapsed <= 1`)
 * and `stop_reason === "life_over"` (handled by the Life Concluded modal).
 */
export function shouldEmitSeclusionDigest(
  receipt: TurnLoopReceiptDto | null | undefined,
): boolean {
  if (receipt === null || receipt === undefined || receipt.digest === null || receipt.digest === undefined) {
    return false;
  }
  if (receipt.stop_reason === "life_over") return false;
  const verb = receipt.verb.trim().toLowerCase();
  if (verb === "closed_door" || verb === "retreat_until_ripe") return true;
  if (verb === "cultivate") {
    return receipt.requested_seasons > 1 || receipt.seasons_elapsed > 1;
  }
  return false;
}

/** Builds a `SeasonPausePayload` for rendering a `SeclusionDigestDto` inside `SeasonPauseBanner`. */
export function buildSeclusionDigestPausePayload(
  digest: SeclusionDigestDto,
  seasonLabel: string,
  locale: string,
  seasonReceipts?: readonly SeclusionSeasonReceiptDto[] | null,
): SeasonPausePayload {
  return {
    seasonLabel,
    title: formatSeclusionVerbLabel(digest.verb, locale),
    events: [],
    seclusionDigest: digest,
    ...(seasonReceipts && seasonReceipts.length > 0 ? { seasonReceipts } : {}),
  };
}
