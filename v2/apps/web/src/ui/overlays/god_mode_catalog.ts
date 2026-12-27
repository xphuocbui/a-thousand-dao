/**
 * Categorized catalog & verified painted icon metadata for `GodModeDrawer.tsx`.
 *
 * Pure data helper (NO default export so `overlay_registry.ts` skips this module).
 * Every `/assets/...` path is verified present on disk under `assets/`.
 */

import { STORYTELLER_PRESET_IDS } from "./storyteller_presets.js";

export type GodTabId = "sculpt" | "fate" | "world" | "forge";

export type GodDrawerTabId = "sculpt" | "fate" | "world" | "incarnate" | "ripples" | "forge";

export const GOD_DRAWER_TABS: readonly {
  readonly id: GodDrawerTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}[] = [
  { id: "sculpt", en: "Sculpt", vi: "Tạc", zh: "塑形", icon: "/assets/icons/ui/medallion_divine_decree.png" },
  { id: "fate", en: "Weave", vi: "Dệt", zh: "因果", icon: "/assets/icons/ui/medallion_battle_clash.png" },
  { id: "world", en: "World", vi: "Thế", zh: "天下", icon: "/assets/icons/ui/medallion_world_happenings.png" },
  { id: "incarnate", en: "Incarnate", vi: "Nhập", zh: "降世", icon: "/assets/icons/ui/win_character.png" },
  { id: "ripples", en: "Ripples", vi: "Sóng", zh: "涟漪", icon: "/assets/icons/ui/medallion_drama_climax.png" },
  { id: "forge", en: "Rules & Forge", vi: "Lò & Luật", zh: "法则", icon: "/assets/icons/ui/medallion_realm_power.png" },
];

export interface GodOpDef {
  readonly op: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
  readonly needsAmount?: boolean;
  readonly needsSecondary?: boolean;
  readonly needsText?: boolean;
  readonly destructive?: boolean;
  readonly flagLabelEn?: string;
  readonly flagLabelVi?: string;
  readonly flagLabelZh?: string;
  readonly flagDefault?: boolean;
  readonly pickerMode?: "companion" | "item" | "material";
  readonly secondaryPickerMode?: "companion" | "item" | "material" | null;
  readonly tokenChoices?: readonly string[];
  readonly hintEn: string;
  readonly hintVi: string;
  readonly hintZh: string;
}

export const GOD_ARC_FAMILIES: readonly string[] = [
  "blood_vendetta", "forbidden_bond", "relic_scramble", "mentor_betrayal",
  "prodigy_rivalry", "sect_schism", "fallen_sect_revival", "hermit_inheritance",
];

export const GOD_TIE_KINDS: readonly string[] = [
  "dao_lu", "ket_nghia", "su_do", "feud", "enmity", "rival", "friend", "clear",
];

export const GOD_WORLD_CYCLE_IDS: readonly string[] = [
  "secret_realm", "beast_tide", "demonic_incursion", "grand_gathering",
  "grand_auction", "sect_tournament", "prodigy_wave",
];

export const GOD_SECT_POLITICS_ACTIONS: readonly string[] = [
  "force_succession", "force_rebellion", "set_vassal_loyalty",
];

export const GOD_SECT_RELATIONS: readonly string[] = [
  "war", "peace", "pact", "feud", "truce",
];

export const GOD_STORYTELLER_PRESETS: readonly string[] = STORYTELLER_PRESET_IDS;

export interface GodTabDef {
  readonly id: GodTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
  readonly banner: string;
  readonly ops: readonly GodOpDef[];
}

export const GOD_TABS: readonly GodTabDef[] = [
  {
    id: "sculpt",
    en: "Sculpt NPC",
    vi: "Tạc Nhân Vật",
    zh: "塑形修士",
    icon: "/assets/icons/ui/medallion_divine_decree.png",
    banner: "/assets/art/ui_banners/thien_dao_header.png",
    ops: [
      {
        op: "grant_stones",
        en: "Grant Stones",
        vi: "Ban Linh Thạch",
        zh: "赐予灵石",
        icon: "/assets/icons/hud/res_linh_thach.png",
        needsAmount: true,
        pickerMode: "companion",
        hintEn: "Add spirit stones to target NPC",
        hintVi: "Ban linh thạch cho tu sĩ mục tiêu",
        hintZh: "向目标修士赐予灵石",
      },
      {
        op: "drain_stones",
        en: "Drain Stones",
        vi: "Rút Linh Thạch",
        zh: "收取灵石",
        icon: "/assets/icons/ui/badge_warn_brass.png",
        needsAmount: true,
        destructive: true,
        pickerMode: "companion",
        hintEn: "Remove spirit stones from target NPC",
        hintVi: "Thu hồi linh thạch của tu sĩ mục tiêu",
        hintZh: "扣除目标修士灵石",
      },
      {
        op: "spawn_item",
        en: "Spawn Item",
        vi: "Tạo Pháp Bảo",
        zh: "化生宝物",
        icon: "/assets/icons/items/artifact_phi_kiem.png",
        needsAmount: true,
        needsText: true,
        pickerMode: "companion",
        hintEn: "Spawn item template ID onto target (amount = qty)",
        hintVi: "Tạo vật phẩm từ mã mẫu cho mục tiêu (số lượng = qty)",
        hintZh: "按模板编号向目标生成物品（数量 = qty）",
      },
      {
        op: "transfer_artifact",
        en: "Transfer Artifact",
        vi: "Chuyển Bảo Vật",
        zh: "移转法宝",
        icon: "/assets/icons/ui/medallion_relic_spark.png",
        needsSecondary: true,
        pickerMode: "companion",
        secondaryPickerMode: "item",
        hintEn: "Target = receiver NPC (p*), Secondary = item ID (i*)",
        hintVi: "Mục tiêu = người nhận (p*), Phụ = mã vật phẩm (i*)",
        hintZh: "目标 = 接收修士 (p*)，次要 = 物品编号 (i*)",
      },
      {
        op: "advance_realm",
        en: "Advance Realm",
        vi: "Thăng Cảnh Giới",
        zh: "提升境界",
        icon: "/assets/icons/ui/medallion_breakthrough.png",
        needsAmount: true,
        flagLabelEn: "Allow realm downgrade",
        flagLabelVi: "Cho phép hạ cảnh giới",
        flagLabelZh: "允许降境",
        flagDefault: false,
        pickerMode: "companion",
        hintEn: "Target realm 0-4; blank = +1 (check flag to allow downgrade)",
        hintVi: "Cảnh giới mục tiêu 0-4; để trống = +1 (bật cờ để hạ cảnh giới)",
        hintZh: "目标境界 0-4；留空为 +1（勾选允许降境）",
      },
      {
        op: "grant_technique",
        en: "Grant Technique",
        vi: "Truyền Công Pháp",
        zh: "传授功法",
        icon: "/assets/icons/items/diagram_manual.png",
        needsText: true,
        pickerMode: "companion",
        hintEn: "Bestow technique/art slug onto target",
        hintVi: "Truyền thụ công pháp theo mã cho mục tiêu",
        hintZh: "按标识向目标传授功法或法术",
      },
      {
        op: "restore_vitality",
        en: "Restore Vitality",
        vi: "Hồi Phục Khí Huyết",
        zh: "恢复元气",
        icon: "/assets/icons/hud/res_cultivation.png",
        pickerMode: "companion",
        hintEn: "Restore health, qi, and clear injuries",
        hintVi: "Hồi phục toàn bộ khí huyết và thương thế",
        hintZh: "恢复全部气血灵力并祛除伤势",
      },
      {
        op: "adjust_lifespan",
        en: "Adjust Lifespan",
        vi: "Chỉnh Thọ Nguyên",
        zh: "增减寿元",
        icon: "/assets/icons/hud/res_lifespan.png",
        needsAmount: true,
        pickerMode: "companion",
        hintEn: "Add or subtract lifespan years",
        hintVi: "Tăng hoặc giảm năm thọ nguyên",
        hintZh: "增加或减少寿元年数",
      },
      {
        op: "edit_trait",
        en: "Edit Trait",
        vi: "Sửa Đặc Tính",
        zh: "修改特质",
        icon: "/assets/icons/ui/badge_star_dao.png",
        needsText: true,
        flagLabelEn: "Trait Mode: Add (unchecked = Remove)",
        flagLabelVi: "Đặc tính: Thêm (bỏ chọn = Gỡ)",
        flagLabelZh: "特质模式：添加（取消勾选 = 移除）",
        flagDefault: true,
        pickerMode: "companion",
        hintEn: "Toggle trait slug on target NPC",
        hintVi: "Thêm hoặc gỡ đặc tính theo mã",
        hintZh: "为目标修士添加或移除特质",
      },
      {
        op: "trigger_tribulation",
        en: "Trigger Tribulation",
        vi: "Giáng Thiên Kiếp",
        zh: "降下天劫",
        icon: "/assets/icons/symbols/sym_tribulation.png",
        destructive: true,
        pickerMode: "companion",
        hintEn: "Force heavenly trial on a living non-player NPC (detach to Observer Mode first)",
        hintVi: "Giáng thiên kiếp lên NPC còn sống (tách khỏi nhân vật người chơi trước)",
        hintZh: "对在世非玩家修士降下天劫（请先转入观想模式）",
      },
    ],
  },
  {
    id: "fate",
    en: "Weave Fate",
    vi: "Dệt Nhân Duyên",
    zh: "编织因果",
    icon: "/assets/icons/ui/medallion_battle_clash.png",
    banner: "/assets/art/ui_banners/observer_chronicle_header.png",
    ops: [
      {
        op: "trigger_event",
        en: "Trigger Event",
        vi: "Kích Sự Kiện",
        zh: "触发事件",
        icon: "/assets/icons/ui/win_news.png",
        needsText: true,
        hintEn: "Fire event template ID immediately (player target only)",
        hintVi: "Kích hoạt sự kiện theo mã mẫu (chỉ áp dụng cho người chơi)",
        hintZh: "按模板编号立即触发事件（仅支持玩家目标）",
      },
      {
        op: "trigger_arc",
        en: "Trigger Arc",
        vi: "Mở Tuyến Truyện",
        zh: "开启剧情线",
        icon: "/assets/icons/ui/medallion_drama_climax.png",
        needsSecondary: true,
        needsText: true,
        pickerMode: "companion",
        secondaryPickerMode: "companion",
        tokenChoices: GOD_ARC_FAMILIES,
        hintEn: "Advance or seed NPC drama arc (optional Secondary = counterpart NPC, Text = arc family)",
        hintVi: "Khởi tạo hoặc đẩy tiến trình biến cố (Phụ tùy chọn = NPC đối ứng, Chuỗi = dòng biến cố)",
        hintZh: "播种或推进修士动态剧情线（次要可选 = 对手修士，文本 = 剧情线族）",
      },
      {
        op: "edit_tie",
        en: "Edit Tie",
        vi: "Sửa Quan Hệ",
        zh: "修改羁绊",
        icon: "/assets/icons/ties/ket_nghia.png",
        needsSecondary: true,
        needsAmount: true,
        needsText: true,
        pickerMode: "companion",
        secondaryPickerMode: "companion",
        tokenChoices: GOD_TIE_KINDS,
        hintEn: "Token = tie kind (Dao Companion, Sworn Kin, Master & Disciple, Feud, Enmity, Rival, Friend, Clear)",
        hintVi: "Mã = loại quan hệ (Đạo Lữ, Kết Nghĩa, Sư Đồ, Huyết Thù, Cừu Hận, Đối Thủ, Bằng Hữu, Xóa)",
        hintZh: "词条 = 羁绊类型（道侣、结义、师徒、血仇、仇怨、宿敌、好友、清除）",
      },
      {
        op: "relocate_npc",
        en: "Relocate NPC",
        vi: "Dịch Chuyển Tu Sĩ",
        zh: "挪移修士",
        icon: "/assets/icons/symbols/sym_travel.png",
        needsSecondary: true,
        pickerMode: "companion",
        secondaryPickerMode: null,
        hintEn: "Target = NPC (p*), Secondary = destination place ID (l*)",
        hintVi: "Mục tiêu = tu sĩ (p*), Phụ = mã địa điểm đích (l*)",
        hintZh: "目标 = 修士 (p*)，次要 = 目的地编号 (l*)",
      },
      {
        op: "force_duel",
        en: "Force Duel",
        vi: "Ép Giao Đấu",
        zh: "强制斗法",
        icon: "/assets/icons/ui/badge_combat_jian.png",
        needsSecondary: true,
        destructive: true,
        flagLabelEn: "Lethal duel",
        flagLabelVi: "Đấu pháp sinh tử",
        flagLabelZh: "生死斗法",
        flagDefault: false,
        pickerMode: "companion",
        secondaryPickerMode: "companion",
        hintEn: "Target = fighter A (p*), Secondary = fighter B (p*) — check flag for lethal duel",
        hintVi: "Mục tiêu = tu sĩ A (p*), Phụ = tu sĩ B (p*) — bật cờ để đấu sinh tử",
        hintZh: "目标 = 甲方修士 (p*)，次要 = 乙方修士 (p*) — 勾选可触发死斗",
      },
    ],
  },
  {
    id: "world",
    en: "World & Sects",
    vi: "Thế Giới & Tông",
    zh: "天下与宗门",
    icon: "/assets/icons/ui/medallion_world_happenings.png",
    banner: "/assets/art/ui_banners/observer_war_header.png",
    ops: [
      {
        op: "trigger_world_cycle",
        en: "Trigger World Cycle",
        vi: "Kích Chu Kỳ Thế Giới",
        zh: "触发天地周期",
        icon: "/assets/icons/ui/badge_cat_era.png",
        needsText: true,
        tokenChoices: GOD_WORLD_CYCLE_IDS,
        hintEn: "Optional Target = region (r*), Token = cycle (Secret Realm, Beast Tide, Grand Auction, ...)",
        hintVi: "Mục tiêu tùy chọn = vùng (r*), Mã = chu kỳ (Bí Cảnh, Thú Triều, Đại Đấu Giá, ...)",
        hintZh: "可选目标 = 区域 (r*)，词条 = 周期（秘境现世、兽潮来袭、盛大拍卖等）",
      },
      {
        op: "shift_land_qi",
        en: "Shift Land Qi",
        vi: "Đổi Linh Khí Đất",
        zh: "改易地脉灵气",
        icon: "/assets/icons/ui/prov_dev.png",
        needsAmount: true,
        flagLabelEn: "Shift Land Qi: Reset to 1.0",
        flagLabelVi: "Đổi Linh Khí: Đặt lại về 1.0",
        flagLabelZh: "调整地气：重置为 1.0",
        flagDefault: false,
        hintEn: "Target = place (l*), Amount = multiplier (use Reset toggle for 1.0)",
        hintVi: "Mục tiêu = địa điểm (l*), Số lượng = hệ số nhân (bật Đặt Lại để về 1.0)",
        hintZh: "目标 = 地点 (l*)，数值 = 倍率（勾选重置恢复 1.0）",
      },
      {
        op: "edit_sect_politics",
        en: "Edit Sect Politics",
        vi: "Đổi Chính Trị Tông",
        zh: "干预宗门政局",
        icon: "/assets/icons/ui/medallion_sect_politics.png",
        needsSecondary: true,
        needsAmount: true,
        needsText: true,
        secondaryPickerMode: null,
        tokenChoices: GOD_SECT_POLITICS_ACTIONS,
        hintEn: "Target = sect (s*), Secondary = sect (s*), Token = Force Succession, Force Rebellion, Set Vassal Loyalty, or Set Relation (War, Peace, Pact, Feud, Truce)",
        hintVi: "Mục tiêu = tông (s*), Phụ = tông (s*), Mã = Ép Kế Vị, Ép Phản Loạn, Đặt Trung Thành Phiên Thuộc hoặc Đặt Quan Hệ (Chiến, Hòa, Minh Ước, Thù, Đình Chiến)",
        hintZh: "目标 = 宗门 (s*)，次要 = 宗门 (s*)，词条 = 强制更迭、挑起叛乱、调整附庸忠诚或设置关系（开战、媾和、盟约、世仇、休战）",
      },
      {
        op: "edit_sect_treasury",
        en: "Edit Sect Treasury",
        vi: "Sửa Ngân Khố Tông",
        zh: "调整宗门府库",
        icon: "/assets/icons/ui/medallion_prosperity.png",
        needsAmount: true,
        hintEn: "Adjust sect spirit stone treasury",
        hintVi: "Bổ sung hoặc rút linh thạch tông môn",
        hintZh: "增减宗门府库灵石储备",
      },
    ],
  },
  {
    id: "forge",
    en: "Creative Forge",
    vi: "Sáng Thế Lò",
    zh: "造化神炉",
    icon: "/assets/icons/ui/medallion_realm_power.png",
    banner: "/assets/art/ui_banners/observer_economy_header.png",
    ops: [
      {
        op: "set_storyteller_rules",
        en: "Storyteller Rules",
        vi: "Luật Kể Chuyện",
        zh: "说书人法则",
        icon: "/assets/icons/ui/badge_auto_pause_gear.png",
        needsText: true,
        tokenChoices: GOD_STORYTELLER_PRESETS,
        hintEn: "Token = preset (Standard, Peaceful Dao, Turbulent Jianghu, Cataclysmic Chaos)",
        hintVi: "Mã = thiết lập (Tiêu Chuẩn, Thái Bình Đạo, Giang Hồ Loạn Thế, Đại Kiếp Hỗn Mang)",
        hintZh: "词条 = 预设（标准、太平大道、动荡江湖、大劫混沌）",
      },
      {
        op: "create_cultivator",
        en: "Create Cultivator",
        vi: "Tạo Tu Sĩ Mới",
        zh: "化生新修",
        icon: "/assets/icons/ui/win_character.png",
        needsAmount: true,
        needsText: true,
        hintEn: "Target = destination place (l*), Text = name, Amount = realm (0-4)",
        hintVi: "Mục tiêu = địa điểm (l*), Chuỗi = tên tu sĩ, Số lượng = cảnh giới (0-4)",
        hintZh: "目标 = 落地地点 (l*)，文本 = 名号，数值 = 境界 (0-4)",
      },
      {
        op: "drop_relic_lure",
        en: "Drop Relic Lure",
        vi: "Rải Mồi Di Bảo",
        zh: "投放古宝诱饵",
        icon: "/assets/icons/ui/medallion_relic_spark.png",
        needsAmount: true,
        needsText: true,
        hintEn: "Target = place (l*), Text = relic name, Amount = tier (1-5)",
        hintVi: "Mục tiêu = địa điểm (l*), Chuỗi = tên di bảo, Số lượng = phẩm cấp (1-5)",
        hintZh: "目标 = 地点 (l*)，文本 = 古宝名，数值 = 品阶 (1-5)",
      },
      {
        op: "found_sect",
        en: "Found Sect",
        vi: "Lập Tông Môn",
        zh: "开宗立派",
        icon: "/assets/icons/ui/sect_founded.png",
        needsAmount: true,
        needsText: true,
        needsSecondary: true,
        pickerMode: "companion",
        hintEn: "Target = leader (p*), Secondary = HQ place (l*), Text = name, Amount = treasury LT",
        hintVi: "Mục tiêu = tông chủ (p*), Phụ = tổng đàn (l*), Chuỗi = tên tông môn, Số lượng = ngân khố",
        hintZh: "目标 = 宗主 (p*)，次要 = 总坛 (l*)，文本 = 宗名，数值 = 初始灵石",
      },
      {
        op: "shatter_sect",
        en: "Shatter Sect",
        vi: "Đánh Tan Tông Môn",
        zh: "覆灭宗门",
        icon: "/assets/icons/ui/badge_war_banner.png",
        destructive: true,
        hintEn: "Dissolve and shatter target sect ID",
        hintVi: "Đánh tan và giải thể tông môn mục tiêu",
        hintZh: "瓦解并覆灭目标宗门",
      },
      {
        op: "bless_bloodline",
        en: "Bless Bloodline",
        vi: "Chúc Phúc Huyết Mạch",
        zh: "赐福血脉",
        icon: "/assets/icons/ui/seal_thien_dao.png",
        needsText: true,
        pickerMode: "companion",
        hintEn: "Blesses clan lineage (text = lineage name)",
        hintVi: "Ban phúc cho huyết mạch gia tộc (chuỗi = tên huyết mạch)",
        hintZh: "祝福家族血脉（文本 = 血脉名称）",
      },
    ],
  },
];

const SEED_ICON_POOL: readonly string[] = [
  "/assets/icons/ui/medallion_battle_clash.png",
  "/assets/icons/ui/medallion_relic_spark.png",
  "/assets/icons/ui/medallion_sect_politics.png",
  "/assets/icons/ui/medallion_drama_climax.png",
  "/assets/icons/ui/medallion_breakthrough.png",
  "/assets/icons/ui/medallion_legend_death.png",
  "/assets/icons/ui/medallion_prosperity.png",
  "/assets/icons/ui/medallion_divine_decree.png",
  "/assets/icons/ui/medallion_realm_power.png",
  "/assets/icons/ui/medallion_world_happenings.png",
];

/** Returns a verified medallion icon matching a Story Seed slug. */
export function resolveStorySeedIcon(seedId: string, index: number): string {
  const s = seedId.toLowerCase();
  if (s.includes("war") || s.includes("vendetta") || s.includes("duel") || s.includes("feud")) {
    return "/assets/icons/ui/medallion_battle_clash.png";
  }
  if (s.includes("relic") || s.includes("treasure") || s.includes("artifact")) {
    return "/assets/icons/ui/medallion_relic_spark.png";
  }
  if (s.includes("sect") || s.includes("schism") || s.includes("rebel")) {
    return "/assets/icons/ui/medallion_sect_politics.png";
  }
  if (s.includes("death") || s.includes("fall")) {
    return "/assets/icons/ui/medallion_legend_death.png";
  }
  if (s.includes("ascend") || s.includes("breakthrough") || s.includes("prodigy")) {
    return "/assets/icons/ui/medallion_breakthrough.png";
  }
  if (s.includes("bond") || s.includes("betray") || s.includes("mentor")) {
    return "/assets/icons/ui/medallion_drama_climax.png";
  }
  return SEED_ICON_POOL[index % SEED_ICON_POOL.length] ?? "/assets/icons/ui/seal_thien_dao.png";
}

/** Painted arc/era banner matching all 10 canonical `seeds.rs` Story Seed IDs (`RC608-P1-14`). */
export function resolveStorySeedBanner(seedId: string): string {
  switch (seedId.trim().toLowerCase()) {
    case "anoint_underdog":
      return "/assets/art/ui_banners/arc_hermit_inheritance.png";
    case "spark_great_war":
      return "/assets/art/ui_banners/observer_war_header.png";
    case "awaken_rival_prodigies":
      return "/assets/art/ui_banners/arc_prodigy_rivalry.png";
    case "ancient_relic_awakening":
      return "/assets/art/ui_banners/arc_relic_scramble.png";
    case "heavenly_tribulation_storm":
      return "/assets/art/ui_banners/tribulation_storm.png";
    case "spark_coalition":
      return "/assets/art/ui_banners/arc_forbidden_bond.png";
    case "rise_of_new_dynasty":
      return "/assets/art/ui_banners/arc_fallen_sect_revival.png";
    case "shatter_the_hegemon":
      return "/assets/art/ui_banners/arc_sect_schism.png";
    case "relic_bloodbath":
      return "/assets/art/ui_banners/arc_blood_vendetta.png";
    case "age_of_cataclysm":
      return "/assets/art/ui_banners/arc_mentor_betrayal.png";
    default:
      return "/assets/art/ui_banners/thien_dao_header.png";
  }
}

/** Exact localized catalog for all 10 canonical Rust `sim-session/src/god_mode/seeds.rs` IDs (`RC608-P1-14`). */
export const STORY_SEED_LOCALIZED: Readonly<Record<string, readonly [string, string, string, string, string, string]>> = {
  anoint_underdog: ["Anoint Underdog", "Sắc Phong Hàn Sĩ", "敕封寒士", "Empower a struggling cultivator into a rising protagonist.", "Nâng đỡ một tán tu khốn khó thành thiên kiêu quật khởi.", "扶持一位困顿修士崛起为天骄。"],
  spark_great_war: ["Spark Great War", "Khơi Mào Đại Chiến", "点燃大战", "Ignite conflict between two major sects.", "Châm ngòi chiến hỏa giữa hai đại tông môn.", "挑起两大宗门间的烽火。"],
  awaken_rival_prodigies: ["Awaken Rival Prodigies", "Thiên Kiêu Tranh Phong", "天骄争锋", "Spawn competing geniuses across the continent.", "Giáng sinh các thiên tài cạnh tranh khắp đại lục.", "令竞争天骄现世于大陆。"],
  ancient_relic_awakening: ["Ancient Relic Awakening", "Cổ Bảo Xuất Thế", "古宝出世", "Reveal a legendary relic tempting local powers.", "Hé lộ dị bảo thượng cổ khiến quần hùng tranh đoạt.", "显现上古遗宝，引动各方争夺。"],
  heavenly_tribulation_storm: ["Tribulation Storm", "Thiên Kiếp Bão Táp", "天劫风暴", "Accelerate breakthrough crises across top realms.", "Đẩy nhanh kiếp nạn đột phá nơi các cao thủ cảnh giới cao.", "在高境修士间引发连续天劫危机。"],
  spark_coalition: ["Spark Coalition", "Liên Minh Phòng Thủ", "缔结同盟", "Form a defensive pact among pressured sects.", "Lập minh ước phòng vệ giữa các tông môn chịu áp lực.", "促成受压宗门结成守望同盟。"],
  rise_of_new_dynasty: ["Rise of New Dynasty", "Tân Triều Quật Khởi", "新朝崛起", "Catalyze a minor sect into an ascending power.", "Thúc đẩy tiểu tông môn trỗi dậy thành thế lực mới.", "催化小宗门跃升为新兴势力。"],
  shatter_the_hegemon: ["Shatter the Hegemon", "Phá Vỡ Bá Chủ", "瓦解霸主", "Fracture the leading sect with internal strife.", "Làm tan rã đại tông đứng đầu bởi biến cố nội bộ.", "以内乱与天威动摇顶尖宗门。"],
  relic_bloodbath: ["Relic Bloodbath", "Huyết Chiến Đoạt Bảo", "血战夺宝", "Trigger high-stakes contention around a treasure site.", "Khơi dậy tranh đoạt đẫm máu quanh dị bảo xuất thế.", "围绕宝地触发生死角逐。"],
  age_of_cataclysm: ["Age of Cataclysm", "Thời Đại Đại Kiếp", "大劫时代", "Shift the continent into a turbulent era.", "Đẩy toàn đại lục bước vào kỷ nguyên loạn thế.", "将整片大陆推入动荡纪元。"],
};

export interface DivineRollbackConfirmInfo {
  readonly yearsLost: number | null;
  readonly checkpointYear: number | null;
  readonly decreeLabel: string | null;
  readonly summaryEn: string;
  readonly summaryVi: string;
  readonly summaryZh: string;
}

/** Builds localized 2-step confirmation copy for Divine Rollback showing years lost (`god_mode_v2_ui_contract_test.gd:839`). */
export function formatDivineRollbackConfirm(
  currentYear: number | null,
  checkpointYear: number | null,
  decreeLabel: string | null,
): DivineRollbackConfirmInfo {
  const cleanDecree = decreeLabel !== null && decreeLabel.trim().length > 0 ? decreeLabel.trim() : null;
  if (currentYear !== null && checkpointYear !== null && Number.isFinite(currentYear) && Number.isFinite(checkpointYear)) {
    const yearsLost = Math.max(0, Math.round(currentYear - checkpointYear));
    const cpYr = Math.round(checkpointYear);
    return {
      yearsLost,
      checkpointYear: cpYr,
      decreeLabel: cleanDecree,
      summaryEn: `Rollback to Y${cpYr} (${yearsLost} yr lost${cleanDecree !== null ? `, before ${cleanDecree}` : ""})?`,
      summaryVi: `Hồi quy về Năm ${cpYr} (mất ${yearsLost} năm${cleanDecree !== null ? `, trước ${cleanDecree}` : ""})?`,
      summaryZh: `回溯至第 ${cpYr} 年（损失 ${yearsLost} 年${cleanDecree !== null ? `，撤销 ${cleanDecree}` : ""}）？`,
    };
  }
  return {
    yearsLost: null,
    checkpointYear: null,
    decreeLabel: cleanDecree,
    summaryEn: `Rollback to pre-decree checkpoint${cleanDecree !== null ? ` (${cleanDecree})` : ""}? Years elapsed since that decree will be lost.`,
    summaryVi: `Hồi quy về điểm lưu trước sắc lệnh${cleanDecree !== null ? ` (${cleanDecree})` : ""}? Số năm trôi qua từ lúc đó sẽ bị mất.`,
    summaryZh: `回溯至敕令前检查点${cleanDecree !== null ? `（${cleanDecree}）` : ""}？此后流逝的年数将被清除。`,
  };
}

/** Returns true when `liveTarget` belongs to an incompatible entity prefix for `nextTab` (`RC16-8A-P1-06`). */
export function shouldClearGodTargetOnTabSwitch(nextTab: GodTabId, liveTarget: string): boolean {
  const clean = liveTarget.trim();
  if (clean.length === 0) return false;
  if (nextTab === "world" || nextTab === "forge") return /^p\d+$/i.test(clean);
  if (nextTab === "sculpt" || nextTab === "fate") return /^[svlr]\d+$/i.test(clean);
  return false;
}

/** Resolves a localized Story Seed decree label from `STORY_SEED_LOCALIZED` (`RC16-8A-P1-06`). */
export function localizeStorySeedDecree(
  rawDecree: string | null | undefined,
  lang: "en" | "vi" | "zh_CN" | "en_PSEUDO",
): string | null {
  if (rawDecree === null || rawDecree === undefined) return null;
  const trimmed = rawDecree.trim();
  if (trimmed.length === 0) return null;
  const entry = STORY_SEED_LOCALIZED[trimmed.toLowerCase()];
  if (entry === undefined) return trimmed;
  if (lang === "vi") return entry[1];
  if (lang === "zh_CN") return entry[2];
  return entry[0];
}
