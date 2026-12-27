/**
 * Shared helpers, category rules, paperdoll slots, and comparison metric builders
 * for the Song-Ming warm-parchment Inventory window.
 */

import type { ItemCardDto, TooltipView } from "@ttd/bridge-types";
import type { ComparisonMetricRow, UiLang } from "../../components/index.js";
import { formatLt, humanizeSlug, rarityLabel, uiText } from "../../components/index.js";
import {
  ARTIFACT_KINDS,
  canDiscardBoundArtifact,
  canPawnInventoryItem,
  classifySpecialInventoryItemHint,
  classifyUseTargetKind,
  extractInnateOwnedElements,
  getAttunedWayId,
  isCombatSlottableTalisman,
  isUsableInventoryItem,
  resolveSlotTalismanRecipeId,
} from "./inventory_logic.js";

export {
  ARTIFACT_KINDS,
  canDiscardBoundArtifact,
  canPawnInventoryItem,
  classifySpecialInventoryItemHint,
  classifyUseTargetKind,
  extractInnateOwnedElements,
  getAttunedWayId,
  isCombatSlottableTalisman,
  isUsableInventoryItem,
  resolveSlotTalismanRecipeId,
};

export interface InventoryCategoryTab {
  readonly id: string;
  readonly queryCategory: string | null;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
}

export const INVENTORY_CATEGORIES: readonly InventoryCategoryTab[] = [
  {
    id: "all",
    queryCategory: null,
    en: "All",
    vi: "Tất cả", zh: "全部",
    iconUrl: "/assets/icons/ui/win_inventory.png",
  },
  {
    id: "artifact",
    queryCategory: "artifact",
    en: "Artifacts",
    vi: "Pháp bảo", zh: "法宝",
    iconUrl: "/assets/icons/items/artifact_phi_kiem.png",
  },
  {
    id: "manual",
    queryCategory: "manual",
    en: "Manuals",
    vi: "Bí tịch", zh: "功法",
    iconUrl: "/assets/icons/items/cong_phap_kim.png",
  },
  {
    id: "pill",
    queryCategory: null,
    en: "Pills & Herbs",
    vi: "Đan & Dược", zh: "丹药灵草",
    iconUrl: "/assets/icons/items/pill_truc_co_dan.png",
  },
  {
    id: "material",
    queryCategory: null,
    en: "Materials",
    vi: "Nguyên liệu", zh: "材料",
    iconUrl: "/assets/icons/items/material_tinh_thiet.png",
  },
  {
    id: "talisman",
    queryCategory: "talisman",
    en: "Talismans",
    vi: "Phù lục", zh: "符箓",
    iconUrl: "/assets/icons/items/talisman_phu_bao.png",
  },
  {
    id: "treasure",
    queryCategory: "treasure",
    en: "Treasures",
    vi: "Bảo vật", zh: "奇珍",
    iconUrl: "/assets/icons/items/treasure_dao_an.png",
  },
];

export type InventorySortMode = "default" | "rarity" | "value" | "grade" | "tier" | "name";

/** Maps item rarity tier (`0..=5`) to luminous dark-wood border tokens (`--ttd-rarity-wood-0..5`). */
export function woodRarityBorderVar(rarity: number): string {
  const idx = Math.max(0, Math.min(5, Math.trunc(rarity)));
  return `var(--ttd-rarity-wood-${idx})`;
}

/** Extracts a non-synthetic icon key from an item card (never bare `i123` / `lot_*`). */
export function resolveInventoryIconKey(
  item: Pick<ItemCardDto, "template_id" | "id" | "name">,
): string {
  const tid = (item.template_id ?? "").trim();
  if (tid.length > 0 && !/^(?:i\d+|lot_)/i.test(tid)) return tid;
  const id = item.id.trim();
  return id.length > 0 && !/^(?:i\d+|lot_)/i.test(id) ? id : item.name;
}

export interface InventoryKindGroupSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
  readonly jumpWindow?: "talismans" | "refining" | "abode" | "beasts";
  readonly jumpEn?: string;
  readonly jumpVi?: string;
  readonly jumpZh?: string;
  readonly jumpIconUrl?: string;
  readonly isTalismanTile?: boolean;
}

/** Canonical v1 kind section ordering matching `inventory_window.gd`. */
export const INVENTORY_KIND_GROUP_ORDER: readonly InventoryKindGroupSpec[] = [
  {
    id: "artifact",
    en: "Artifacts",
    vi: "Pháp bảo",
    zh: "法宝",
    iconUrl: "/assets/icons/items/artifact_phi_kiem.png",
  },
  {
    id: "arts",
    en: "Manuals",
    vi: "Bí tịch",
    zh: "功法",
    iconUrl: "/assets/icons/items/cong_phap_kim.png",
  },
  {
    id: "blueprint",
    en: "Blueprints & Recipes",
    vi: "Đồ phổ & Đan phương",
    zh: "图谱与丹方",
    iconUrl: "/assets/icons/buildings/artifact_forge.png",
    jumpWindow: "refining",
    jumpEn: "Open Refining",
    jumpVi: "Mở Luyện Khí",
    jumpZh: "打开炼器",
    jumpIconUrl: "/assets/icons/buildings/artifact_forge.png",
  },
  {
    id: "pill",
    en: "Pills",
    vi: "Đan dược",
    zh: "丹药",
    iconUrl: "/assets/icons/items/pill_truc_co_dan.png",
  },
  {
    id: "treasure",
    en: "Treasures",
    vi: "Bảo vật",
    zh: "宝物",
    iconUrl: "/assets/icons/items/treasure_dao_an.png",
  },
  {
    id: "talisman",
    en: "Talismans",
    vi: "Phù lục",
    zh: "符箓",
    iconUrl: "/assets/icons/items/talisman_phu_bao.png",
    jumpWindow: "talismans",
    jumpEn: "Open Workshop",
    jumpVi: "Mở Phù Đường",
    jumpZh: "打开符堂",
    jumpIconUrl: "/assets/icons/buildings/talisman_hall.png",
    isTalismanTile: true,
  },
  {
    id: "companion",
    en: "Eggs & Broods",
    vi: "Trứng thú & Ổ trùng",
    zh: "灵兽蛋与虫卵",
    iconUrl: "/assets/icons/ui/win_beasts.png",
    jumpWindow: "beasts",
    jumpEn: "Open Beasts",
    jumpVi: "Mở Linh Thú",
    jumpZh: "打开灵兽",
    jumpIconUrl: "/assets/icons/ui/win_beasts.png",
  },
  {
    id: "herb",
    en: "Herbs",
    vi: "Linh thảo",
    zh: "灵草",
    iconUrl: "/assets/icons/buildings/spirit_fields.png",
    jumpWindow: "abode",
    jumpEn: "Open Abode",
    jumpVi: "Mở Động Phủ",
    jumpZh: "打开洞府",
    jumpIconUrl: "/assets/icons/ui/win_abode.png",
  },
  {
    id: "material",
    en: "Materials",
    vi: "Linh tài",
    zh: "灵材",
    iconUrl: "/assets/icons/items/material_tinh_thiet.png",
    jumpWindow: "refining",
    jumpEn: "Open Refining",
    jumpVi: "Mở Luyện Khí",
    jumpZh: "打开炼器",
    jumpIconUrl: "/assets/icons/buildings/artifact_forge.png",
  },
];

const GROUP_RANK_BY_ID: ReadonlyMap<string, number> = new Map(
  INVENTORY_KIND_GROUP_ORDER.map((g, idx) => [g.id, idx]),
);

/** Maps an item card into its v1 grouped tile section ID. */
export function classifyInventoryDisplayGroup(item: ItemCardDto): string {
  const k = lowerToken(item.kind);
  if (ARTIFACT_KINDS.has(k)) return "artifact";
  if (k === "talisman" || k === "phu_bao" || item.is_phu_bao === true) return "talisman";
  if (k === "manual" || k === "cong_phap" || k === "diagram" || k === "diagram_manual") return "arts";
  if (k === "blueprint" || k === "artifact_blueprint" || k === "pattern" || k === "talisman_pattern") {
    return "blueprint";
  }
  if (k === "egg" || k === "brood" || k === "beast_egg" || k === "insect_brood") return "companion";
  if (k === "herb") return "herb";
  if (k === "pill" || k === "consumable") return "pill";
  if (k === "treasure" || k === "bao_vat") return "treasure";
  return "material";
}

/** Returns the target workshop/window jump metadata for a given kind group, or null. */
export function resolveKindGroupActionTarget(groupId: string): InventoryKindGroupSpec | null {
  const spec = INVENTORY_KIND_GROUP_ORDER.find((g) => g.id === groupId);
  return spec?.jumpWindow !== undefined ? spec : null;
}

/** Tests whether an item belongs to a specific `INVENTORY_CATEGORIES` tab ID. */
export function matchesInventoryCategory(item: ItemCardDto, categoryId: string): boolean {
  if (categoryId === "all") return true;
  if (categoryId === "artifact") return isArtifactItem(item);
  if (categoryId === "manual") return isManualItem(item);
  if (categoryId === "pill") return isPillOrHerbItem(item);
  if (categoryId === "material") return isMaterialItem(item);
  if (categoryId === "talisman") return isTalismanItem(item);
  if (categoryId === "treasure") return isTreasureItem(item);
  return true;
}

export interface PaperdollSlotSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly placeholderIcon: string;
  readonly matchKinds: readonly string[];
}

export const PAPERDOLL_SLOTS: readonly PaperdollSlotSpec[] = [
  {
    id: "weapon",
    en: "Weapon",
    vi: "Binh khí", zh: "兵器",
    placeholderIcon: "/assets/icons/items/artifact_phi_kiem.png",
    matchKinds: ["weapon", "sword", "blade", "spear", "bow", "artifact"],
  },
  {
    id: "robe",
    en: "Armor",
    vi: "Đạo bào", zh: "护甲",
    placeholderIcon: "/assets/icons/items/artifact_dao_bao.png",
    matchKinds: ["armor", "robe", "giap", "bao", "shield"],
  },
  {
    id: "accessory",
    en: "Ring / Jade",
    vi: "Ngọc / Nhẫn", zh: "饰佩",
    placeholderIcon: "/assets/icons/items/artifact_nhan.png",
    matchKinds: ["ring", "jade", "accessory", "amulet", "pendant", "belt", "boi"],
  },
  {
    id: "relic",
    en: "Relic",
    vi: "Bản mệnh", zh: "秘宝",
    placeholderIcon: "/assets/icons/items/treasure_dao_an.png",
    matchKinds: ["relic", "treasure", "seal", "bell", "mirror", "furnace"],
  },
  {
    id: "talisman",
    en: "Talisman",
    vi: "Hộ phù", zh: "符箓",
    placeholderIcon: "/assets/icons/items/talisman_phu_bao.png",
    matchKinds: ["talisman", "phu", "charm"],
  },
  {
    id: "manual",
    en: "Manual",
    vi: "Công pháp", zh: "功法",
    placeholderIcon: "/assets/icons/items/cong_phap_kim.png",
    matchKinds: ["manual", "cong_phap", "scripture", "diagram"],
  },
];

function lowerToken(raw: string | null | undefined): string {
  return (raw ?? "").toLowerCase();
}

const MANUAL_KINDS: ReadonlySet<string> = new Set([
  "manual",
  "cong_phap",
  "diagram",
  "diagram_manual",
  "blueprint",
  "artifact_blueprint",
  "pattern",
  "talisman_pattern",
]);
const TALISMAN_KINDS: ReadonlySet<string> = new Set(["talisman", "phu_bao"]);
const PILL_OR_HERB_KINDS: ReadonlySet<string> = new Set(["pill", "herb", "consumable"]);
const MATERIAL_KINDS: ReadonlySet<string> = new Set([
  "material",
  "ore",
  "spirit_ore",
  "mineral",
  "beast_core",
  "beast_material",
  "beast_mat",
  "core",
  "special",
  "ingredient",
  "egg",
  "brood",
  "beast_egg",
  "insect_brood",
]);
const TREASURE_KINDS: ReadonlySet<string> = new Set(["treasure", "bao_vat"]);

export type UseTargetKind = "element" | "way" | "retired_relic" | null;

export function isArtifactItem(item: ItemCardDto): boolean {
  return ARTIFACT_KINDS.has(lowerToken(item.kind));
}

export function isManualItem(item: ItemCardDto): boolean {
  return MANUAL_KINDS.has(lowerToken(item.kind));
}

export function isTalismanItem(item: ItemCardDto): boolean {
  return TALISMAN_KINDS.has(lowerToken(item.kind)) || item.is_phu_bao === true;
}

export function isPillOrHerbItem(item: ItemCardDto): boolean {
  return PILL_OR_HERB_KINDS.has(lowerToken(item.kind));
}

export function isMaterialItem(item: ItemCardDto): boolean {
  return MATERIAL_KINDS.has(lowerToken(item.kind));
}

export function isTreasureItem(item: ItemCardDto): boolean {
  return TREASURE_KINDS.has(lowerToken(item.kind));
}

/** Filters items strictly by exact `item.kind` allowlists (zero `"phu"`/`"dan"` substring collisions). */
export function filterInventoryItems(
  items: readonly ItemCardDto[],
  categoryId: string,
  sortMode: InventorySortMode,
): readonly ItemCardDto[] {
  const filtered = items.filter((item) => matchesInventoryCategory(item, categoryId));

  return [...filtered].sort((a, b) => {
    if (sortMode === "value") return b.value_lt - a.value_lt || b.rarity - a.rarity;
    if (sortMode === "grade") return b.grade - a.grade || b.rarity - a.rarity;
    if (sortMode === "tier") {
      const ta = a.tier ?? a.grade;
      const tb = b.tier ?? b.grade;
      return tb - ta || b.rarity - a.rarity || b.value_lt - a.value_lt;
    }
    if (sortMode === "name") return a.name.localeCompare(b.name);
    if (sortMode === "default") {
      const ga = GROUP_RANK_BY_ID.get(classifyInventoryDisplayGroup(a)) ?? 99;
      const gb = GROUP_RANK_BY_ID.get(classifyInventoryDisplayGroup(b)) ?? 99;
      return (
        ga - gb ||
        Number(b.equipped) - Number(a.equipped) ||
        b.rarity - a.rarity ||
        b.grade - a.grade ||
        a.name.localeCompare(b.name)
      );
    }
    return b.rarity - a.rarity || b.grade - a.grade || b.value_lt - a.value_lt;
  });
}

/** Maps an item onto one of the visual paperdoll slot IDs. */
export function inferPaperdollSlotId(item: ItemCardDto): string {
  const eq = lowerToken(item.equipped_slot);
  if (eq.includes("weapon") || eq.includes("sword") || eq.includes("main")) return "weapon";
  if (eq.includes("armor") || eq.includes("robe") || eq.includes("body")) return "robe";
  if (eq.includes("ring") || eq.includes("jade") || eq.includes("acc") || eq.includes("neck")) return "accessory";
  if (eq.includes("relic") || eq.includes("natal") || eq.includes("treasure")) return "relic";
  if (eq.includes("talisman") || eq.includes("phu")) return "talisman";
  if (eq.includes("manual") || eq.includes("cong")) return "manual";

  const kind = `${lowerToken(item.kind)} ${lowerToken(item.template_id)}`;
  for (const slot of PAPERDOLL_SLOTS) {
    if (slot.matchKinds.some((k) => kind.includes(k))) {
      return slot.id;
    }
  }
  return "weapon";
}

/** Finds the currently equipped item occupying the same slot as `selected` (artifacts only; `RC8B-P2-09`). */
export function findEquippedComparisonTarget(
  items: readonly ItemCardDto[],
  selected: ItemCardDto,
): ItemCardDto | null {
  if (selected.equipped || !isArtifactItem(selected)) return null;
  const targetSlot = inferPaperdollSlotId(selected);
  return (
    items.find((it) => it.equipped && isArtifactItem(it) && inferPaperdollSlotId(it) === targetSlot) ??
    items.find((it) => it.equipped && isArtifactItem(it) && it.kind === selected.kind) ??
    null
  );
}

/** Localized item kind labels (`en`, `vi`, `zh`). */
export const ITEM_KIND_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  cong_phap: ["Manual", "Công pháp", "功法"],
  manual: ["Manual", "Bí tịch", "功法"],
  diagram: ["Diagram", "Đồ phổ", "图谱"],
  diagram_manual: ["Diagram Manual", "Đồ phổ trận", "阵图谱"],
  blueprint: ["Blueprint", "Bản vẽ", "图纸"],
  artifact_blueprint: ["Artifact Blueprint", "Đồ phổ pháp bảo", "法宝图谱"],
  pattern: ["Talisman Pattern", "Phù văn", "符纹"],
  talisman_pattern: ["Talisman Pattern", "Phù văn", "符纹"],
  phu_bao: ["Phu Bao", "Phù bảo", "符宝"],
  talisman: ["Talisman", "Phù lục", "符箓"],
  artifact: ["Artifact", "Pháp khí", "法器"],
  weapon: ["Weapon", "Binh khí", "法兵"],
  armor: ["Armor", "Hộ giáp", "护甲"],
  armour: ["Armor", "Hộ giáp", "护甲"],
  robe: ["Robe", "Đạo bào", "道袍"],
  accessory: ["Accessory", "Phụ kiện", "饰品"],
  relic: ["Relic", "Cổ bảo", "古宝"],
  gear: ["Gear", "Trang bị", "装备"],
  pill: ["Pill", "Đan dược", "丹药"],
  herb: ["Herb", "Linh thảo", "灵草"],
  consumable: ["Consumable", "Tiêu hao", "消耗品"],
  material: ["Material", "Linh tài", "灵材"],
  beast_material: ["Beast Material", "Yêu tài", "妖材"],
  treasure: ["Treasure", "Bảo vật", "天材地宝"],
  bao_vat: ["Treasure", "Bảo vật", "天材地宝"],
  egg: ["Beast Egg", "Trứng linh thú", "灵兽蛋"],
  beast_egg: ["Beast Egg", "Trứng linh thú", "灵兽蛋"],
  brood: ["Insect Brood", "Ổ trùng", "虫卵"],
  insect_brood: ["Insect Brood", "Ổ trùng", "虫卵"],
};

/** Returns a localized display label for an `ItemCardDto.kind` slug. */
export function formatItemKindLabel(kind: string, lang: UiLang): string {
  const entry = ITEM_KIND_LABELS[kind.trim().toLowerCase()];
  return entry !== undefined ? uiText(lang, entry[0], entry[1], entry[2]) : humanizeSlug(kind);
}

/** Returns a localized display label for an `ItemCardDto.equipped_slot` slug (`null` when empty). */
export function localizeEquippedSlot(slot: string | null | undefined, lang: UiLang): string | null {
  const norm = (slot ?? "").trim().toLowerCase();
  if (norm.length === 0) return null;
  if (norm in ITEM_KIND_LABELS) return formatItemKindLabel(norm, lang);
  const pd = PAPERDOLL_SLOTS.find((s) => s.id === norm);
  return pd !== undefined ? uiText(lang, pd.en, pd.vi, pd.zh) : humanizeSlug(norm);
}

/**
 * Derives a concise, human-readable fallback effect summary when an item has empty
 * `stat_labels` (e.g., starter cultivation manuals and breakthrough talismans).
 * Returns `null` when no specialized fallback applies.
 */
export function describeDefaultItemEffect(item: ItemCardDto, lang: UiLang): string | null {
  const tpl = lowerToken(item.template_id ?? item.id);
  const nameLow = lowerToken(item.name);
  const isBreakthroughTalisman =
    tpl.includes("pha_canh") ||
    nameLow.includes("phá cảnh phù") ||
    nameLow.includes("pha canh phu") ||
    (isTalismanItem(item) && (item.is_bt === true || tpl.includes("breakthrough")));
  if (isBreakthroughTalisman) {
    return uiText(
      lang,
      "Breakthrough talisman · Boosts breakthrough success when used",
      "Phù đột phá · Tăng tỷ lệ đột phá thành công khi sử dụng",
      "破境符箓 · 使用时提升突破成功率",
    );
  }
  if (isManualItem(item)) {
    return uiText(
      lang,
      "Cultivation manual · Equip in Công Pháp slot to boost Tu Vi gain",
      "Công pháp tu luyện · Khảm vào ô Công Pháp để tăng tốc độ Tu Vi",
      "修炼功法 · 装备至功法槽位以提升修为增益",
    );
  }
  return null;
}

/** Builds a structured inline `TooltipView` fallback for inventory tiles and gear links (`W21-08-10`). */
export function buildItemTooltip(item: ItemCardDto, lang: UiLang): TooltipView {
  const derivedEffect = item.stat_labels.length === 0 ? describeDefaultItemEffect(item, lang) : null;
  const statLines =
    item.stat_labels.length > 0
      ? item.stat_labels.join(" · ")
      : (derivedEffect ?? uiText(lang, "No bonus lines", "Không có dòng chỉ số", "无附加词条"));
  const setTag =
    item.set_id !== null
      ? ` · ${uiText(lang, "Set", "Bộ", "套装")}: [[${item.set_id}|${humanizeSlug(item.set_id)}]]`
      : "";
  const tplKey = item.template_id?.trim() ?? "";
  return {
    key: `item:${tplKey.length > 0 ? tplKey : item.id}`,
    title: item.name,
    subtitle: `${rarityLabel(item.rarity, lang)} · ${formatItemKindLabel(item.kind, lang)} · ${uiText(lang, `Grade ${item.grade}`, `Bậc ${item.grade}`, `${item.grade}品`)}`,
    body_markup: `${statLines}${setTag}`,
    breakdown: null,
    wiki_slug: `item/${tplKey.length > 0 ? tplKey : item.id}`,
  };
}

/** Builds structured metric rows for `<FocusComparison>` comparing equipped vs selected. */
export function buildItemComparisonRows(
  equipped: ItemCardDto,
  candidate: ItemCardDto,
  lang: UiLang,
): readonly ComparisonMetricRow[] {
  return [
    {
      key: "rarity",
      label: uiText(lang, "Rarity Tier", "Phẩm chất", "品阶"),
      leftValue: equipped.rarity,
      rightValue: candidate.rarity,
      higherIsBetter: true,
    },
    {
      key: "grade",
      label: uiText(lang, "Grade", "Bậc", "等级"),
      leftValue: equipped.grade,
      rightValue: candidate.grade,
      higherIsBetter: true,
    },
    {
      key: "value",
      label: uiText(lang, "Appraised Value", "Giá trị", "估价"),
      leftValue: equipped.value_lt,
      rightValue: candidate.value_lt,
      unit: " LT",
      higherIsBetter: true,
    },
    {
      key: "element",
      label: uiText(lang, "Element", "Ngũ hành", "五行"),
      leftValue: equipped.element !== null ? humanizeSlug(equipped.element) : "—",
      rightValue: candidate.element !== null ? humanizeSlug(candidate.element) : "—",
    },
    {
      key: "stats",
      label: uiText(lang, "Affix Lines", "Dòng chỉ số", "词条数"),
      leftValue: equipped.stat_labels.length,
      rightValue: candidate.stat_labels.length,
      higherIsBetter: true,
    },
    {
      key: "control",
      label: uiText(lang, "Qi Control", "Khống chế", "御使"),
      leftValue: equipped.controlled ? uiText(lang, "Full", "Đầy đủ", "完全") : uiText(lang, "Partial", "Chưa đủ", "不足"),
      rightValue: candidate.controlled ? uiText(lang, "Full", "Đầy đủ", "完全") : uiText(lang, "Partial", "Chưa đủ", "不足"),
    },
  ];
}

export function describeItemQuickValue(item: ItemCardDto): string {
  return `${formatLt(item.value_lt)} · G${item.grade}`;
}
