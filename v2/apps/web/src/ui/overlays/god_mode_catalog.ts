/**
 * Categorized catalog & verified painted icon metadata for `GodModeDrawer.tsx`.
 *
 * Pure data helper (NO default export so `overlay_registry.ts` skips this module).
 * Every `/assets/...` path is verified present on disk under `assets/`.
 */

export type GodTabId = "sculpt" | "fate" | "world" | "forge";

export interface GodOpDef {
  readonly op: string;
  readonly en: string;
  readonly vi: string;
  readonly icon: string;
  readonly needsAmount?: boolean;
  readonly needsSecondary?: boolean;
  readonly needsText?: boolean;
  readonly destructive?: boolean;
  readonly pickerMode?: "companion" | "item" | "material";
  readonly secondaryPickerMode?: "companion" | "item" | "material" | null;
  readonly tokenChoices?: readonly string[];
  readonly hintEn: string;
  readonly hintVi: string;
}

export const GOD_TIE_KINDS: readonly string[] = [
  "dao_lu",
  "ket_nghia",
  "su_do",
  "feud",
  "enmity",
  "rival",
  "friend",
  "clear",
];

export const GOD_WORLD_CYCLE_IDS: readonly string[] = [
  "secret_realm",
  "beast_tide",
  "demonic_incursion",
  "grand_gathering",
  "grand_auction",
  "sect_tournament",
  "prodigy_wave",
];

export const GOD_SECT_POLITICS_ACTIONS: readonly string[] = [
  "set_relation",
  "force_succession",
  "force_rebellion",
  "set_vassal_loyalty",
];

export const GOD_SECT_RELATIONS: readonly string[] = [
  "war",
  "peace",
  "pact",
  "feud",
  "truce",
];

export const GOD_STORYTELLER_PRESETS: readonly string[] = [
  "classic",
  "story",
  "peaceful",
  "turbulent_jianghu",
  "turbulent",
  "chaotic",
  "sandbox",
];

export interface GodTabDef {
  readonly id: GodTabId;
  readonly en: string;
  readonly vi: string;
  readonly icon: string;
  readonly banner: string;
  readonly ops: readonly GodOpDef[];
}

export const GOD_TABS: readonly GodTabDef[] = [
  {
    id: "sculpt",
    en: "Sculpt NPC",
    vi: "Tạc Nhân Vật",
    icon: "/assets/icons/ui/medallion_divine_decree.png",
    banner: "/assets/art/ui_banners/thien_dao_header.png",
    ops: [
      {
        op: "grant_stones",
        en: "Grant Stones",
        vi: "Ban Linh Thạch",
        icon: "/assets/icons/hud/res_linh_thach.png",
        needsAmount: true,
        pickerMode: "companion",
        hintEn: "Add spirit stones to target NPC",
        hintVi: "Ban linh thạch cho tu sĩ mục tiêu",
      },
      {
        op: "drain_stones",
        en: "Drain Stones",
        vi: "Rút Linh Thạch",
        icon: "/assets/icons/ui/badge_warn_brass.png",
        needsAmount: true,
        destructive: true,
        pickerMode: "companion",
        hintEn: "Remove spirit stones from target NPC",
        hintVi: "Thu hồi linh thạch của tu sĩ mục tiêu",
      },
      {
        op: "spawn_item",
        en: "Spawn Item",
        vi: "Tạo Pháp Bảo",
        icon: "/assets/icons/items/artifact_phi_kiem.png",
        needsText: true,
        pickerMode: "item",
        hintEn: "Spawn item template ID onto target",
        hintVi: "Tạo vật phẩm từ mã mẫu cho mục tiêu",
      },
      {
        op: "transfer_artifact",
        en: "Transfer Artifact",
        vi: "Chuyển Bảo Vật",
        icon: "/assets/icons/ui/medallion_relic_spark.png",
        needsSecondary: true,
        pickerMode: "companion",
        secondaryPickerMode: "item",
        hintEn: "Target = receiver NPC (p*), Secondary = item ID (i*)",
        hintVi: "Mục tiêu = người nhận (p*), Phụ = mã vật phẩm (i*)",
      },
      {
        op: "advance_realm",
        en: "Advance Realm",
        vi: "Thăng Cảnh Giới",
        icon: "/assets/icons/ui/medallion_breakthrough.png",
        pickerMode: "companion",
        hintEn: "Elevate cultivation realm immediately",
        hintVi: "Đề thăng cảnh giới tu vi tức thì",
      },
      {
        op: "grant_technique",
        en: "Grant Technique",
        vi: "Truyền Công Pháp",
        icon: "/assets/icons/items/diagram_manual.png",
        needsText: true,
        pickerMode: "companion",
        hintEn: "Bestow technique/art slug onto target",
        hintVi: "Truyền thụ công pháp theo mã cho mục tiêu",
      },
      {
        op: "restore_vitality",
        en: "Restore Vitality",
        vi: "Hồi Phục Khí Huyết",
        icon: "/assets/icons/hud/res_cultivation.png",
        pickerMode: "companion",
        hintEn: "Restore health, qi, and clear injuries",
        hintVi: "Hồi phục toàn bộ khí huyết và thương thế",
      },
      {
        op: "adjust_lifespan",
        en: "Adjust Lifespan",
        vi: "Chỉnh Thọ Nguyên",
        icon: "/assets/icons/hud/res_lifespan.png",
        needsAmount: true,
        pickerMode: "companion",
        hintEn: "Add or subtract lifespan years",
        hintVi: "Tăng hoặc giảm năm thọ nguyên",
      },
      {
        op: "edit_trait",
        en: "Edit Trait",
        vi: "Sửa Đặc Tính",
        icon: "/assets/icons/ui/badge_star_dao.png",
        needsText: true,
        pickerMode: "companion",
        hintEn: "Toggle trait slug on target NPC",
        hintVi: "Thêm hoặc gỡ đặc tính theo mã",
      },
      {
        op: "trigger_tribulation",
        en: "Trigger Tribulation",
        vi: "Giáng Thiên Kiếp",
        icon: "/assets/icons/symbols/sym_tribulation.png",
        destructive: true,
        pickerMode: "companion",
        hintEn: "Force heavenly breakthrough trial now",
        hintVi: "Ép mục tiêu độ thiên kiếp ngay lập tức",
      },
    ],
  },
  {
    id: "fate",
    en: "Weave Fate",
    vi: "Dệt Nhân Duyên",
    icon: "/assets/icons/ui/medallion_battle_clash.png",
    banner: "/assets/art/ui_banners/observer_chronicle_header.png",
    ops: [
      {
        op: "trigger_event",
        en: "Trigger Event",
        vi: "Kích Sự Kiện",
        icon: "/assets/icons/ui/win_news.png",
        needsText: true,
        hintEn: "Fire event template ID immediately",
        hintVi: "Kích hoạt sự kiện theo mã mẫu",
      },
      {
        op: "trigger_arc",
        en: "Trigger Arc",
        vi: "Mở Tuyến Truyện",
        icon: "/assets/icons/ui/medallion_drama_climax.png",
        needsText: true,
        pickerMode: "companion",
        hintEn: "Advance or seed NPC drama arc",
        hintVi: "Khởi tạo hoặc đẩy tiến trình biến cố",
      },
      {
        op: "edit_tie",
        en: "Edit Tie",
        vi: "Sửa Quan Hệ",
        icon: "/assets/icons/ties/ket_nghia.png",
        needsSecondary: true,
        needsAmount: true,
        needsText: true,
        pickerMode: "companion",
        secondaryPickerMode: "companion",
        tokenChoices: GOD_TIE_KINDS,
        hintEn: "Text = tie kind (dao_lu, ket_nghia, su_do, feud, enmity, rival, friend, clear)",
        hintVi: "Chuỗi = loại quan hệ (dao_lu, ket_nghia, su_do, feud, enmity, rival, friend, clear)",
      },
      {
        op: "relocate_npc",
        en: "Relocate NPC",
        vi: "Dịch Chuyển Tu Sĩ",
        icon: "/assets/icons/symbols/sym_travel.png",
        needsSecondary: true,
        pickerMode: "companion",
        secondaryPickerMode: null,
        hintEn: "Target = NPC (p*), Secondary = destination place ID (l*)",
        hintVi: "Mục tiêu = tu sĩ (p*), Phụ = mã địa điểm đích (l*)",
      },
      {
        op: "force_duel",
        en: "Force Duel",
        vi: "Ép Giao Đấu",
        icon: "/assets/icons/ui/badge_combat_jian.png",
        needsSecondary: true,
        destructive: true,
        pickerMode: "companion",
        secondaryPickerMode: "companion",
        hintEn: "Target = fighter A (p*), Secondary = fighter B (p*)",
        hintVi: "Mục tiêu = tu sĩ A (p*), Phụ = tu sĩ B (p*)",
      },
    ],
  },
  {
    id: "world",
    en: "World & Sects",
    vi: "Thế Giới & Tông",
    icon: "/assets/icons/ui/medallion_world_happenings.png",
    banner: "/assets/art/ui_banners/observer_war_header.png",
    ops: [
      {
        op: "trigger_world_cycle",
        en: "Trigger World Cycle",
        vi: "Kích Chu Kỳ Thế Giới",
        icon: "/assets/icons/ui/badge_cat_era.png",
        needsText: true,
        tokenChoices: GOD_WORLD_CYCLE_IDS,
        hintEn: "Text = cycle ID (secret_realm, beast_tide, grand_auction, ...)",
        hintVi: "Chuỗi = mã chu kỳ (secret_realm, beast_tide, grand_auction, ...)",
      },
      {
        op: "shift_land_qi",
        en: "Shift Land Qi",
        vi: "Đổi Linh Khí Đất",
        icon: "/assets/icons/ui/prov_dev.png",
        needsAmount: true,
        hintEn: "Target = place (l*), Amount = multiplier (use Reset toggle for 1.0)",
        hintVi: "Mục tiêu = địa điểm (l*), Số lượng = hệ số nhân (bật Đặt Lại để về 1.0)",
      },
      {
        op: "edit_sect_politics",
        en: "Edit Sect Politics",
        vi: "Đổi Chính Trị Tông",
        icon: "/assets/icons/ui/medallion_sect_politics.png",
        needsSecondary: true,
        needsText: true,
        secondaryPickerMode: null,
        tokenChoices: GOD_SECT_POLITICS_ACTIONS,
        hintEn: "Target = sect (s*), Secondary = sect (s*), Text = action token",
        hintVi: "Mục tiêu = tông (s*), Phụ = tông (s*), Chuỗi = thao tác chính trị",
      },
      {
        op: "edit_sect_treasury",
        en: "Edit Sect Treasury",
        vi: "Sửa Ngân Khố Tông",
        icon: "/assets/icons/ui/medallion_prosperity.png",
        needsAmount: true,
        hintEn: "Adjust sect spirit stone treasury",
        hintVi: "Bổ sung hoặc rút linh thạch tông môn",
      },
    ],
  },
  {
    id: "forge",
    en: "Creative Forge",
    vi: "Sáng Thế Lò",
    icon: "/assets/icons/ui/medallion_realm_power.png",
    banner: "/assets/art/ui_banners/observer_economy_header.png",
    ops: [
      {
        op: "set_storyteller_rules",
        en: "Storyteller Rules",
        vi: "Luật Kể Chuyện",
        icon: "/assets/icons/ui/badge_auto_pause_gear.png",
        needsText: true,
        tokenChoices: GOD_STORYTELLER_PRESETS,
        hintEn: "Text = preset slug (classic, story, peaceful, turbulent_jianghu, ...)",
        hintVi: "Chuỗi = mã thiết lập (classic, story, peaceful, turbulent_jianghu, ...)",
      },
      {
        op: "create_cultivator",
        en: "Create Cultivator",
        vi: "Tạo Tu Sĩ Mới",
        icon: "/assets/icons/ui/win_character.png",
        needsText: true,
        hintEn: "Spawn a new cultivator named in text",
        hintVi: "Giáng sinh tu sĩ mới mang tên đã nhập",
      },
      {
        op: "drop_relic_lure",
        en: "Drop Relic Lure",
        vi: "Rải Mồi Di Bảo",
        icon: "/assets/icons/ui/medallion_relic_spark.png",
        hintEn: "Place relic contention lure at target place",
        hintVi: "Rải di bảo tranh đoạt tại địa điểm",
      },
      {
        op: "found_sect",
        en: "Found Sect",
        vi: "Lập Tông Môn",
        icon: "/assets/icons/ui/sect_founded.png",
        needsText: true,
        hintEn: "Establish a new sect named in text",
        hintVi: "Khai sơn lập phái với tên đã nhập",
      },
      {
        op: "shatter_sect",
        en: "Shatter Sect",
        vi: "Đánh Tan Tông Môn",
        icon: "/assets/icons/ui/badge_war_banner.png",
        destructive: true,
        hintEn: "Dissolve and shatter target sect ID",
        hintVi: "Đánh tan và giải thể tông môn mục tiêu",
      },
      {
        op: "bless_bloodline",
        en: "Bless Bloodline",
        vi: "Chúc Phúc Huyết Mạch",
        icon: "/assets/icons/ui/seal_thien_dao.png",
        pickerMode: "companion",
        hintEn: "Empower clan or target lineage",
        hintVi: "Ban phúc cho huyết mạch gia tộc",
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

/** Optional quick banner hint for Story Seeds based on canonical ID tokens. */
export function resolveStorySeedBanner(seedId: string): string {
  const s = seedId.toLowerCase();
  if (s.includes("vendetta") || s.includes("blood")) return "/assets/art/ui_banners/arc_blood_vendetta.png";
  if (s.includes("revival") || s.includes("fallen")) return "/assets/art/ui_banners/arc_fallen_sect_revival.png";
  if (s.includes("bond") || s.includes("forbidden")) return "/assets/art/ui_banners/arc_forbidden_bond.png";
  if (s.includes("hermit") || s.includes("inherit")) return "/assets/art/ui_banners/arc_hermit_inheritance.png";
  if (s.includes("mentor") || s.includes("betray")) return "/assets/art/ui_banners/arc_mentor_betrayal.png";
  if (s.includes("rivalry") || s.includes("prodigy")) return "/assets/art/ui_banners/arc_prodigy_rivalry.png";
  if (s.includes("relic") || s.includes("scramble")) return "/assets/art/ui_banners/arc_relic_scramble.png";
  if (s.includes("schism") || s.includes("sect")) return "/assets/art/ui_banners/arc_sect_schism.png";
  return "/assets/art/ui_banners/thien_dao_header.png";
}
