/**
 * Bounded LRU tooltip cache, DOM locale parsing, and entity-kind routing helpers
 * extracted from `window_runtime.ts` to keep `window_runtime.ts` comfortably under 600 LOC.
 */

import type {
  CommandEnvelope,
  Locale,
  TooltipView,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import { PSEUDO_LOCALE, getDefaultUiL10nStore, pseudoTransform, trUiText } from "../../l10n/index.js";
import { humanizeSlug, type UiLang } from "./panel_styles.js";

/** Maximum cached tooltips kept in `window_runtime.ts` (RC508-P2-18). */
export const MAX_WINDOW_TOOLTIP_CACHE_ENTRIES = 256;

const RAW_TOKEN_RE = /\{[A-Za-z_][A-Za-z0-9_]*\}/;

/** Normalized command result returned to WindowHost panels and overlays. */
export interface WindowCommandResult {
  readonly ok: boolean;
  readonly message: string;
  readonly errorCode: string | null;
}

/** Rejects missing-key placeholders or raw `{token}` templates from catalog lookups. */
export function isUsableCatalogLabel(value: string | null): value is string {
  return value !== null && value.length > 0 && !value.startsWith("[MISSING:") && !RAW_TOKEN_RE.test(value);
}

/** Builds a serialized `CommandEnvelope` tagged with the active raw locale. */
export function makeWindowEnvelope(req: WireRequest, rawLocale: string): CommandEnvelope {
  return {
    kind: req.kind,
    locale: toWindowWireLocale(rawLocale),
    payloadJson: JSON.stringify(req),
  };
}

/** Parses a raw `WireReply` JSON payload emitted by `SimHost`. */
export function parseWindowWireReply(payloadJson: string): WireReply {
  return JSON.parse(payloadJson) as WireReply;
}

/** Converts a `WireReply` into the normalized `WindowCommandResult` shape. */
export function wireReplyToCommandResult(parsed: WireReply): WindowCommandResult {
  if (parsed.kind === "error") {
    return {
      ok: false,
      message: parsed.error.message,
      errorCode: parsed.error.code,
    };
  }
  if (parsed.kind === "sim_fault") {
    return {
      ok: false,
      message: parsed.reason,
      errorCode: "sim_fault",
    };
  }
  const message = parsed.kind === "action_ack" ? parsed.message : "Updated";
  return { ok: true, message, errorCode: null };
}

/** Strips any leading `place:` prefix from a navigation subject string. */
export function normalizeWindowSubject(raw: string): string {
  const clean = raw.trim();
  return /^place:/i.test(clean) ? clean.slice("place:".length) : clean;
}

/** Builds a world-epoch-scoped cache key for `tooltip_detail` lookups. */
export function makeTooltipCacheKey(
  epoch: number,
  revision: number,
  rawLocale: string,
  key: string,
): string {
  return `${epoch}::${revision}::${rawLocale}::${key.trim()}`;
}

/** Builds a world-epoch-scoped cache key for `useWindowQuery`. */
export function makeQueryCacheKey(
  epoch: number,
  revision: number,
  rawLocale: string,
  requestKey: string,
  viewKey: string,
  nonce: number,
): string {
  return `${epoch}::${revision}::${rawLocale}::${requestKey}::${viewKey}::${nonce}`;
}

/** Inserts a tooltip into an insertion-order LRU map capped at `MAX_WINDOW_TOOLTIP_CACHE_ENTRIES`. */
export function setBoundedWindowTooltip(
  map: Map<string, TooltipView>,
  key: string,
  value: TooltipView,
): void {
  if (map.has(key)) {
    map.delete(key);
  }
  map.set(key, value);
  while (map.size > MAX_WINDOW_TOOLTIP_CACHE_ENTRIES) {
    const oldest = map.keys().next();
    if (oldest.done) break;
    map.delete(oldest.value);
  }
}

/** Converts raw locale strings into canonical wire `Locale` preserving `en_PSEUDO`. */
export function toWindowWireLocale(locale: string): Locale {
  if (locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE) {
    return locale as Locale;
  }
  return "en";
}

/** Reads raw `data-locale` attribute from the DOM. */
export function readDomLocaleRaw(): string {
  if (typeof document === "undefined") {
    return "en";
  }
  return document.querySelector("[data-locale]")?.getAttribute("data-locale") ?? "en";
}

/** Maps a raw DOM locale onto `UiLang`, preserving `en_PSEUDO` (RC508-P2-23). */
export function readDomUiLang(): UiLang {
  const attr = readDomLocaleRaw();
  if (attr === "vi" || attr === "zh_CN" || attr === PSEUDO_LOCALE) {
    return attr;
  }
  return "en";
}

/** Maps a raw entity ID or slug to the canonical target window `kind`. */
export function inferWindowKindForEntity(rawKey: string): string {
  const key = rawKey.trim().toLowerCase();
  if (/^p\d+$/.test(key) || key.startsWith("person:")) return "character";
  if (/^s\d+$/.test(key) || key.startsWith("sect:")) return "sect";
  if (/^v\d+$/.test(key) || key.startsWith("prov:")) return "provinces";
  if (/^l\d+$/.test(key) || key.startsWith("place:")) return "places";
  if (key.startsWith("mk:") || key.startsWith("market:")) return "market";
  if (key.startsWith("arc_") || key.startsWith("arc:")) return "observer_journal";
  return "wiki";
}

/** Jumps the live 3D/WebGL map camera to the given continent tile coordinate. */
export function jumpToProvinceTile(tile: readonly [number, number], zoomPx = 8): boolean {
  if (typeof window === "undefined" || window.__ttdMapControls === undefined) {
    return false;
  }
  window.__ttdMapControls.focusTile(tile, zoomPx);
  return true;
}

const USER_ERROR_FALLBACKS: Readonly<Record<string, readonly [string, string, string]>> = {
  verb_on_cooldown: ["That action is on cooldown.", "Hành động này đang hồi chiêu.", "该行动正在冷却中。"],
  not_same_place: ["You must be at the same location.", "Cần ở cùng địa điểm.", "需处于同一地点。"],
  not_colocated: ["You must be at that location first.", "Cần đến địa điểm đó trước.", "需先前往该地点。"],
  pin_cap: ["Outliner pin limit reached.", "Đã đạt giới hạn ghim sổ ghi nhớ.", "速览固定数量已达上限。"],
  insufficient_funds: ["Insufficient Spirit Stones.", "Không đủ Linh Thạch.", "灵石不足。"],
  insufficient_stones: ["Insufficient Spirit Stones.", "Không đủ Linh Thạch.", "灵石不足。"],
  missing_materials: ["Required materials are missing.", "Thiếu nguyên liệu cần thiết.", "缺少所需材料。"],
  not_cave_abode: ["Only an owned cave abode can be vacated.", "Chỉ có thể rời bỏ động phủ thuộc sở hữu.", "仅可离开自有洞府。"],
  no_phu_bao: ["Requires a charged, slotted Phù Bảo.", "Cần Phù Bảo đã nạp linh và trang bị.", "需要已装配且有充能的符宝。"],
  invalid_tier: ["Selected tier is not valid for this craft.", "Bậc đã chọn không hợp lệ cho công đoạn này.", "所选品阶不适用于此炼制。"],
  glimpse_waiting: ["Resolve your pending Dao Way Glimpse first.", "Hãy chọn Đạo Lộ Đốn Ngộ trước.", "请先抉择待处理的大道顿悟。"],
  tribulation_reward_waiting: ["Claim your pending Tribulation reward first.", "Hãy nhận thưởng Độ Kiếp trước.", "请先领取待处理的渡劫奖励。"],
  pending_event: ["Resolve the active event first.", "Hãy xử lý sự kiện đang chờ trước.", "请先处理当前事件。"],
  busy: ["Simulation is busy — please wait a moment.", "Hệ thống đang xử lý — vui lòng đợi.", "模拟正忙，请稍候。"],
  transport_closed: ["Simulation connection closed.", "Kết nối mô phỏng đã đóng.", "模拟连接已关闭。"],
  sim_fault: ["Simulation encountered an internal error.", "Mô phỏng gặp lỗi nội bộ.", "模拟遇到内部错误。"],
  unknown_region: ["Selected region was not found.", "Không tìm thấy khu vực đã chọn.", "未找到所选区域。"],
  unsupported_npc_event: ["This event template targets the player only.", "Mẫu sự kiện này chỉ áp dụng cho người chơi.", "该事件模板仅支持玩家目标。"],
  quest_already_complete: ["This quest stage is already complete.", "Giai đoạn nhiệm vụ này đã hoàn tất.", "该任务阶段已完成。"],
  stage_not_deliver: ["Current quest stage does not accept item delivery.", "Giai đoạn nhiệm vụ hiện tại không nhận giao nộp vật phẩm.", "当前任务阶段不支持交付物品。"],
  not_elder: ["Requires Elder rank in the sect.", "Cần chức vị Trưởng Lão trong tông môn.", "需要宗门长老职位。"],
  not_at_market: ["You must be at a market town.", "Bạn cần đứng tại phường thị.", "需要身处坊市城镇。"],
  item_not_in_showcase: ["That item is no longer in this town's showcase.", "Vật phẩm không còn trong tủ trưng bày tại đây.", "该物品已不在本城展柜中。"],
  phu_bao_spent: ["A spent Phù Bảo has no remaining charges.", "Phù Bảo đã cạn linh lực không thể giao dịch.", "已耗尽充能的符宝无法交易。"],
  cargo_full: ["Your cargo capacity is full.", "Hành nang đã đầy sức chứa.", "行囊载重已满。"],
  pool_shortfall: ["The local market pool lacks sufficient Spirit Stones.", "Quỹ phường thị địa phương không đủ Linh Thạch.", "当地坊市灵石池余额不足。"],
  pawn_cap_exhausted: ["Seasonal Pavilion Pawn limit reached.", "Đã đạt hạn mức cầm cố trong mùa này.", "本季典当额度已耗尽。"],
  not_black_market: ["Requires access to a Shadow Desk / Black Market.", "Cần ở chợ đen / Ám Các.", "需要在黑市或暗阁处操作。"],
  fence_season_cap: ["Seasonal Shadow Desk limit reached.", "Đã đạt giới hạn giao dịch Ám Các mùa này.", "本季暗阁交易次数已达上限。"],
  npc_boot_exceeds_cap: ["Requested Spirit Stone boot exceeds counterparty cap.", "Linh Thạch yêu cầu vượt quá hạn mức của đối phương.", "索要的灵石补差超出对方上限。"],
  insufficient_offer: ["Your offer is below the counterparty's valuation.", "Đề nghị trao đổi chưa đủ giá trị đối phương mong muốn.", "出价低于对方心理估值。"],
  attitude_too_low: ["Their attitude is too low for this action.", "Hảo cảm của đối phương chưa đủ.", "对方好感度不足。"],
  attitude_too_low_unique: ["Higher trust is required to trade a unique treasure.", "Cần hảo cảm cao hơn để đổi chí bảo độc nhất.", "交易唯一至宝需要更高的好感度。"],
  not_tier2: ["Only unique Tier-2 items are eligible here.", "Chỉ áp dụng cho vật phẩm độc nhất bậc 2.", "仅适用于二阶唯一物品。"],
  not_at_project: ["You must be at the Great Project site.", "Bạn cần đứng tại địa điểm Đại Công Trình.", "需身处奇观工程所在地。"],
  child_too_old: ["Target is too old to be adopted as a disciple.", "Mục tiêu đã quá tuổi nhận làm đệ tử.", "目标年岁已长，无法收为弟子。"],
  not_great_sect: ["Requires a Great Sect.", "Chỉ áp dụng cho Đại Tông Môn.", "仅限大宗门。"],
  insufficient_breach: ["Compact breach is not severe enough to petition.", "Mức vi phạm ước định chưa đủ để thỉnh nguyện.", "违约程度不足以发起请愿。"],
  season_spent: ["No seasonal action budget remaining.", "Không còn đủ thời gian trong mùa này.", "本季行动时间不足。"],
  not_at_sect: ["You must be at your sect's headquarters.", "Bạn cần ở tại sơn môn tổng đàn.", "需身处宗门山门总坛。"],
  insufficient_contribution: ["Insufficient sect contribution.", "Điểm cống hiến tông môn không đủ.", "宗门贡献度不足。"],
  insufficient_standing: ["Insufficient sect standing.", "Danh vọng trong tông môn chưa đủ.", "宗门声望不足。"],
  rank_too_low: ["Your sect rank is too low for this action.", "Chức vị tông môn chưa đủ để thực hiện.", "宗门职位不足以执行此操作。"],
  wrong_place: ["Cannot perform this action at the current location.", "Không thể thực hiện tại địa điểm hiện tại.", "无法在当前地点执行此操作。"],
  quest_cap_full: ["Active quest slots are full.", "Đã đầy giới hạn nhiệm vụ đang nhận.", "当前任务栏已满。"],
  no_work_available: ["No work offers are currently available here.", "Hiện không có ủy thác nào tại đây.", "此处暂无可接委托。"],
  board_full: ["The local mission board is full.", "Bảng ủy thác đã đầy.", "当地委托榜已满。"],
  consign_ineligible: ["This item cannot be consigned to auction.", "Vật phẩm này không thể ký gửi đấu giá.", "该物品不可寄拍。"],
  not_at_auction: ["You must be at the auction venue.", "Bạn cần có mặt tại hội trường đấu giá.", "需身处拍卖会场。"],
  slots_full: ["All slots are currently occupied.", "Tất cả các ô đã kín.", "所有槽位已满。"],
  missing_prereq: ["Prerequisite requirement is not met.", "Chưa đáp ứng điều kiện tiên quyết.", "未满足前置条件。"],
  forbidden: ["This action is forbidden under current rules.", "Hành động này bị cấm theo quy tắc hiện tại.", "当前规则下禁止此操作。"],
  natal_slot_occupied: ["Unbind your current natal companion first.", "Hãy giải trừ bản mệnh hiện tại trước.", "请先解除当前本命契约。"],
  already_attuned: ["This artifact is already attuned as natal.", "Pháp bảo này đã được tế luyện bản mệnh.", "该法宝已祭炼为本命法宝。"],
  art_not_known: ["You have not learned this combat art yet.", "Bạn chưa học thần thông này.", "尚未习得此神通术法。"],
  art_not_sealable: ["This art cannot be sealed into a Phù Bảo.", "Thần thông này không thể phong ấn vào Phù Bảo.", "此术法无法封印至符宝。"],
  not_monster_core: ["Only compatible spirit beast cores can be used.", "Chỉ có thể dùng yêu đan tương thích.", "仅可使用匹配的妖丹。"],
  planted_herb: ["Harvest the planted herb before trading or using it.", "Hãy thu hoạch linh thảo trước khi giao dịch hoặc dùng.", "请先采收已栽种的灵草。"],
  element_mismatch: ["Element affinity does not match.", "Ngũ hành thuộc tính không tương thích.", "五行属性不匹配。"],
  wrong_talisman_context: ["This talisman cannot be used in that slot context.", "Phù lục này không dùng được cho ngữ cảnh đó.", "此符箓不适用于该情境槽位。"],
  invalid_residence_grade: ["Selected residence grade is unavailable here.", "Bậc động phủ đã chọn không khả dụng tại đây.", "此地无法选择该品阶洞府。"],
  no_affixes: ["This item has no affixes to temper.", "Vật phẩm này không có từ tố để tôi luyện.", "该物品没有可淬炼的词条。"],
  grade_too_low: ["Item grade is too low for this operation.", "Phẩm cấp vật phẩm quá thấp cho thao tác này.", "物品品阶过低，无法执行此操作。"],
  bare_cap_reached: ["Bare breakthrough capacity has been reached.", "Đã đạt giới hạn đột phá trần.", "裸破上限已满。"],
  not_at_bottleneck: ["You are not currently at a realm bottleneck.", "Hiện chưa chạm bình cảnh cảnh giới.", "当前未触及境界瓶颈。"],
  claim_box_empty: ["There are no unclaimed auction items here.", "Không có vật phẩm đấu giá chờ nhận tại đây.", "此处没有待领取的拍卖寄存物品。"],
  different_sect: ["Target belongs to a different sect.", "Mục tiêu thuộc tông môn khác.", "目标隶属于其他宗门。"],
  tie_conflict: ["This relationship conflicts with an existing bond.", "Quan hệ này xung đột với nhân duyên hiện có.", "此关系与现有羁绊冲突。"],
  not_owned: ["You do not own the required item.", "Bạn không sở hữu vật phẩm yêu cầu.", "未持有指定物品。"],
  unknown_building: ["Selected building type was not recognized.", "Không nhận diện được công trình đã chọn.", "未识别的建筑类型。"],
  clue_not_found: ["Discovery clue was not found.", "Không tìm thấy manh mối khám phá.", "未找到该探索线索。"],
  unknown_set: ["Selected relic set was not found.", "Không tìm thấy bộ pháp bảo đã chọn.", "未找到所选套装。"],
  contact_hostile: ["That contact is too hostile to cooperate.", "Đối phương quá thù địch nên từ chối hợp tác.", "对方敌意过深，拒绝合作。"],
  contact_unavailable: ["Choose another living cultivator at this location.", "Hãy chọn tu sĩ khác đang có mặt tại đây.", "请选择同地点的其他在世修士。"],
  missing_context: ["Select a clue and contact first.", "Hãy chọn manh mối và người đối chiếu trước.", "请先选择线索与核验联系人。"],
  host_storage_required: ["Save data must be loaded from local storage.", "Dữ liệu lưu cần được tải từ bộ nhớ cục bộ.", "存档数据需从本地存储读取。"],
  invalid_talisman_category: ["This talisman cannot be slotted into combat.", "Phù lục này không thể trang bị cho chiến đấu.", "该符箓不可装配至战斗槽位。"],
  realm_too_low: ["Your cultivation realm is too low for this action.", "Cảnh giới tu vi hiện tại chưa đủ.", "当前修为境界不足。"],
};

const SNAKE_CODE_RE = /^[a-z][a-z0-9_]*$/;

/**
 * Formats a `WindowCommandResult` error into localized, player-friendly copy (`IC-W14-M4-INT-02`, `RC15-8A-P2-06`).
 * Suppresses raw internal `errorCode:` prefixes outside `devMode`, respects caller `lang`, and pseudo-transforms `en_PSEUDO`.
 */
export function formatUserCommandError(
  res: WindowCommandResult,
  lang: UiLang,
  devMode = false,
): string {
  const code = res.errorCode?.trim() ?? "";
  const rawMsg = res.message.trim();
  const store = getDefaultUiL10nStore() ?? undefined;
  const storeMatchesLang = store !== undefined && store.activeLocale() === lang;

  let text = "";
  if (code.length > 0) {
    if (storeMatchesLang) {
      const fromReason = store.tExact(`ui.interact.reason.${code}`);
      const fromErr = fromReason ?? store.tExact(`ui.error.${code}`);
      if (isUsableCatalogLabel(fromErr)) {
        text = fromErr;
      }
    }
    if (text.length === 0) {
      const fb = USER_ERROR_FALLBACKS[code];
      if (fb !== undefined) {
        text = trUiText(lang, fb[0], fb[1], fb[2], storeMatchesLang ? store : undefined);
      }
    }
  }

  if (text.length === 0) {
    const stripped =
      code.length > 0 && rawMsg.toLowerCase().startsWith(`${code.toLowerCase()}:`)
        ? rawMsg.slice(code.length + 1).trim()
        : rawMsg;
    if (stripped.length > 0 && stripped !== code && !SNAKE_CODE_RE.test(stripped)) {
      text = lang === PSEUDO_LOCALE ? pseudoTransform(stripped) : stripped;
    } else if (code.length > 0) {
      const humanized = humanizeSlug(code);
      text = lang === PSEUDO_LOCALE ? pseudoTransform(humanized) : humanized;
    } else {
      text = trUiText(
        lang,
        "Action could not be completed.",
        "Không thể hoàn tất thao tác.",
        "无法完成该操作。",
        storeMatchesLang ? store : undefined,
      );
    }
  }

  return devMode && code.length > 0 ? `${text} [${code}]` : text;
}

/** Closes the active `WindowHost` panel using the shell close button (resumes suspended full screens). */
export function closeActiveWindowPanel(): void {
  if (typeof document === "undefined") {
    return;
  }
  const btn = document.querySelector<HTMLButtonElement>('[data-testid="btn-window-close"]');
  btn?.click();
}
