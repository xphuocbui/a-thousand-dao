/**
 * Complete 36-verb `assets/data/npc_interactions.json` catalog & pure command builders
 * for `CharacterInteractTab`, `CharacterCongPhapEditor`, and `CharacterTabs`
 * (`RC15-8B-P1-08`, `RC15-8B-P2-01`).
 *
 * Strictly zero JSX, zero raw `#hex` literals, zero `three` imports.
 */

import type { Command } from "@ttd/bridge-types";

export type InteractVerbCategoryId = "social" | "trade" | "martial" | "bonds" | "sect";

export interface InteractCategoryMeta {
  readonly id: InteractVerbCategoryId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

/** Five canonical v1 NPC interaction verb groups covering all 36 authored verbs. */
export const INTERACT_VERB_CATEGORIES: readonly InteractCategoryMeta[] = [
  { id: "social", en: "Social", vi: "Giao tiếp", zh: "社交" },
  { id: "trade", en: "Craft & Trade", vi: "Giao dịch & Cầu giáo", zh: "交易与请益" },
  { id: "martial", en: "Martial & Hostile", vi: "Đấu pháp & Thù địch", zh: "斗法与敌对" },
  { id: "bonds", en: "Bonds & Lineage", vi: "Nhân duyên & Sư đồ", zh: "羁绊与师承" },
  { id: "sect", en: "Sect & Duties", vi: "Tông môn & Thế gia", zh: "宗门与世家" },
];

export type NpcInteractParamKind =
  | "person"
  | "gift"
  | "lesson"
  | "help"
  | "trade"
  | "obligation"
  | "curio"
  | "wager";

export interface NpcInteractVerbEntry {
  readonly id: string;
  readonly category: InteractVerbCategoryId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly confirm: boolean;
  readonly danger?: boolean;
  readonly defaultNote?: string;
  readonly paramKind?: NpcInteractParamKind;
  readonly icon: string;
}

const I_PEOPLE = "/assets/icons/ui/bubble_people.png";
const I_BIO = "/assets/icons/ui/badge_biography_scroll.png";
const I_SEARCH = "/assets/icons/ui/badge_search_lens.png";
const I_LT = "/assets/icons/hud/res_linh_thach.png";
const I_QUEST = "/assets/icons/ui/win_quests.png";
const I_COMBAT = "/assets/icons/ui/badge_combat_jian.png";
const I_CLASH = "/assets/icons/ui/medallion_battle_clash.png";
const I_COMPANION = "/assets/icons/ties/companion.png";
const I_DISCIPLE = "/assets/icons/ties/disciple.png";
const I_SWORN = "/assets/icons/ties/ket_nghia.png";
const I_DAOLU = "/assets/icons/ties/dao_lu.png";
const I_SECT = "/assets/icons/hud/res_sect.png";
const I_TREASURE = "/assets/icons/items/treasure_dao_an.png";

/** All 36 canonical `assets/data/npc_interactions.json` verbs plus `call_favour` (37 total) accepted by `sim-story/src/interaction/verbs.rs`. */
export const NPC_INTERACTION_CATALOG: readonly NpcInteractVerbEntry[] = [
  // Social (13)
  { id: "greet", category: "social", en: "Greet", vi: "Hàn huyên", zh: "拜会", confirm: false, icon: I_PEOPLE },
  { id: "news", category: "social", en: "Ask for news", vi: "Hỏi tin", zh: "打听消息", confirm: false, icon: I_SEARCH },
  { id: "about", category: "social", en: "Ask about someone", vi: "Hỏi về người", zh: "打听某人", confirm: false, paramKind: "person", icon: I_SEARCH },
  { id: "gift", category: "social", en: "Give a gift", vi: "Tặng lễ", zh: "赠礼", confirm: true, defaultNote: "10", paramKind: "gift", icon: I_LT },
  { id: "work", category: "social", en: "Ask for work", vi: "Xin việc", zh: "询问差事", confirm: false, icon: I_QUEST },
  { id: "charm", category: "social", en: "Charm", vi: "Mê hoặc", zh: "魅惑交好", confirm: false, icon: I_PEOPLE },
  { id: "exhort", category: "social", en: "Exhort on the Dharma", vi: "Khuyên răn Phật pháp", zh: "佛法劝善", confirm: false, icon: I_BIO },
  { id: "ask_history", category: "social", en: "Ask about history", vi: "Hỏi sử cũ", zh: "打听旧史", confirm: false, icon: I_BIO },
  { id: "share_tea", category: "social", en: "Share spirit tea", vi: "Đối ẩm trà đạo", zh: "品茗论茶", confirm: false, icon: I_PEOPLE },
  { id: "exchange_poems", category: "social", en: "Exchange poems", vi: "Xướng họa thi từ", zh: "吟诗唱和", confirm: false, icon: I_BIO },
  { id: "play_for", category: "social", en: "Play guqin together", vi: "Gảy cầm thưởng âm", zh: "抚琴共赏", confirm: false, icon: I_PEOPLE },
  { id: "play_go", category: "social", en: "Play a game of Go", vi: "Đánh cờ vây", zh: "手谈对弈", confirm: true, icon: I_PEOPLE },
  { id: "drink_with", category: "social", en: "Drink spirit wine", vi: "Đối ẩm linh tửu", zh: "共饮灵酒", confirm: false, icon: I_PEOPLE },
  // Craft & Trade / Favour (8 incl. `call_favour`)
  { id: "trade", category: "trade", en: "Trade", vi: "Giao dịch", zh: "交易", confirm: false, paramKind: "trade", icon: I_LT },
  { id: "haggle", category: "trade", en: "Haggle", vi: "Mặc cả", zh: "讨价还价", confirm: false, icon: I_LT },
  { id: "trade_curio", category: "trade", en: "Trade curio for favour", vi: "Đổi kỳ vật lấy ân tình", zh: "以奇物换人情", confirm: true, paramKind: "curio", icon: I_TREASURE },
  { id: "call_favour", category: "trade", en: "Call in favour", vi: "Đòi ân tình", zh: "索偿人情", confirm: true, icon: I_TREASURE },
  { id: "teach", category: "trade", en: "Ask for teaching", vi: "Thỉnh giáo", zh: "请教功法", confirm: true, paramKind: "lesson", icon: I_BIO },
  { id: "counsel", category: "trade", en: "Seek spiritual counsel", vi: "Cầu khai thị", zh: "论道请益", confirm: true, icon: I_BIO },
  { id: "counsel_deviation", category: "trade", en: "Ask about qi deviation", vi: "Thỉnh giáo phòng tẩu hỏa", zh: "请教防走火", confirm: true, icon: I_BIO },
  { id: "help", category: "trade", en: "Ask for help", vi: "Nhờ giúp", zh: "请求相助", confirm: true, paramKind: "help", icon: I_COMPANION },
  // Martial & Hostile (7)
  { id: "spar", category: "martial", en: "Spar", vi: "Luận bàn", zh: "切磋", confirm: true, icon: I_COMBAT },
  { id: "challenge", category: "martial", en: "Issue duel challenge", vi: "Hạ chiến thư", zh: "下战书", confirm: true, danger: true, icon: I_CLASH },
  { id: "wager", category: "martial", en: "Wager spirit stones", vi: "Đánh cược linh thạch", zh: "灵石对赌", confirm: true, danger: true, defaultNote: "50", paramKind: "wager", icon: I_LT },
  { id: "provoke", category: "martial", en: "Provoke", vi: "Khiêu khích", zh: "挑衅", confirm: true, danger: true, icon: I_CLASH },
  { id: "threaten", category: "martial", en: "Threaten", vi: "Uy hiếp", zh: "威胁", confirm: true, danger: true, icon: I_CLASH },
  { id: "declare_enmity", category: "martial", en: "Declare enmity", vi: "Tuyệt giao", zh: "宣仇绝交", confirm: true, danger: true, icon: I_CLASH },
  { id: "tempt", category: "martial", en: "Tempt with demonic promise", vi: "Dụ dỗ ma đạo", zh: "魔道诱惑", confirm: true, danger: true, icon: I_CLASH },
  // Bonds & Lineage (7)
  { id: "companion", category: "bonds", en: "Recruit companion", vi: "Chiêu mộ đồng hành", zh: "招募同伴", confirm: true, icon: I_COMPANION },
  { id: "disciple", category: "bonds", en: "Take a disciple", vi: "Thu nhận đệ tử", zh: "收为弟子", confirm: true, icon: I_DISCIPLE },
  { id: "take_disciple", category: "bonds", en: "Mentor as disciple", vi: "Chiêu đồ thụ nghiệp", zh: "招徒授业", confirm: true, icon: I_DISCIPLE },
  { id: "brotherhood", category: "bonds", en: "Swear brotherhood", vi: "Kết nghĩa", zh: "义结金兰", confirm: true, icon: I_SWORN },
  { id: "dao_lu", category: "bonds", en: "Seek Dao companionship", vi: "Cầu đạo lữ", zh: "求结道侣", confirm: true, icon: I_DAOLU },
  { id: "propose_dual_cultivation", category: "bonds", en: "Propose dual cultivation", vi: "Đề nghị song tu", zh: "提议双修", confirm: true, icon: I_DAOLU },
  { id: "repay", category: "bonds", en: "Repay obligation", vi: "Trả nợ / Hoàn ân", zh: "还债报恩", confirm: true, paramKind: "obligation", icon: I_TREASURE },
  // Sect & Duties (2)
  { id: "invoke_clan", category: "sect", en: "Invoke clan name", vi: "Xưng danh thế gia", zh: "报出世家名号", confirm: false, icon: I_SECT },
  { id: "command_mortals", category: "sect", en: "Command mortal retainers", vi: "Sai khiến phàm tục", zh: "差遣凡俗", confirm: false, icon: I_SECT },
];

/** Builds canonical `interact_npc` command (`RC15-8B-P2-01`). */
export function buildInteractNpcCommand(
  targetId: string,
  verb: string,
  note: string | null = null,
): Extract<Command, { readonly kind: "interact_npc" }> {
  return {
    kind: "interact_npc",
    target_id: targetId,
    verb,
    note,
  };
}

/** Builds canonical `world_misc_op("reorder_plain_art")` command (`RC15-8B-P1-08`). */
export function buildReorderPlainArtCommand(
  artId: string,
  desiredIndex: number,
): Extract<Command, { readonly kind: "world_misc_op" }> {
  return {
    kind: "world_misc_op",
    op: "reorder_plain_art",
    target_id: artId.trim(),
    aux_id: String(Math.max(0, Math.trunc(desiredIndex))),
    flag: null,
  };
}

/** Builds lethal-lifespan confirmation retry command for `set_cong_phap_slot` (`RC15-8B-P2-01`). */
export function buildConfirmCongPhapSlotCommand(
  slotKey: string,
  techId: string | null,
): Extract<Command, { readonly kind: "set_cong_phap_slot" }> {
  const clean = slotKey.startsWith("confirm:") ? slotKey : `confirm:${slotKey}`;
  return {
    kind: "set_cong_phap_slot",
    slot: clean,
    tech_id: techId,
  };
}
