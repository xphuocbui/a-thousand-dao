/**
 * Shared helpers, multi-toggle category chips, paperdoll slots, search matching,
 * weight sorting, and combat comparison metric builders for the Inventory window.
 */

import type { ItemCardDto, SetBonusDto, TooltipView } from "@ttd/bridge-types";
import type { ComparisonMetricRow, UiLang } from "../../components/index.js";
import { formatLt, humanizeSlug, uiText } from "../../components/index.js";
import {
  computeItemCombatComparison,
  estimateItemWeight,
  formatCardKindLabel,
  resolveRarityWoodBorder,
  type ItemNatalInfo,
} from "../../components/item_card_model.js";
import { buildItemCardTooltip } from "../../tooltip/tooltip_item_card.js";
import { fold } from "../../../l10n/text_norm.js";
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

/** Legacy 7-category list kept for existing contracts. */
export const INVENTORY_CATEGORIES: readonly InventoryCategoryTab[] = [
  { id: "all", queryCategory: null, en: "All", vi: "Tất cả", zh: "全部", iconUrl: "/assets/icons/ui/win_inventory.png" },
  { id: "artifact", queryCategory: "artifact", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", iconUrl: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "manual", queryCategory: "manual", en: "Manuals", vi: "Bí tịch", zh: "功法", iconUrl: "/assets/icons/items/cong_phap_kim.png" },
  { id: "pill", queryCategory: null, en: "Pills & Herbs", vi: "Đan & Dược", zh: "丹药灵草", iconUrl: "/assets/icons/items/pill_truc_co_dan.png" },
  { id: "material", queryCategory: null, en: "Materials", vi: "Nguyên liệu", zh: "材料", iconUrl: "/assets/icons/items/material_tinh_thiet.png" },
  { id: "talisman", queryCategory: "talisman", en: "Talismans", vi: "Phù lục", zh: "符箓", iconUrl: "/assets/icons/items/talisman_phu_bao.png" },
  { id: "treasure", queryCategory: "treasure", en: "Treasures", vi: "Bảo vật", zh: "奇珍", iconUrl: "/assets/icons/items/treasure_dao_an.png" },
];

/** Canonical v1 multi-toggle kind chips matching `inventory_window.gd` (`_KIND_L10N_KEYS` / `_kind_order`). */
export const V1_INVENTORY_KIND_CHIPS: readonly InventoryCategoryTab[] = [
  { id: "artifact", queryCategory: "artifact", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", iconUrl: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "cong_phap", queryCategory: "manual", en: "Manuals", vi: "Công pháp", zh: "功法", iconUrl: "/assets/icons/items/cong_phap_kim.png" },
  { id: "diagram_manual", queryCategory: null, en: "Diagrams", vi: "Trận đồ", zh: "阵图", iconUrl: "/assets/icons/items/diagram_manual.png" },
  { id: "artifact_blueprint", queryCategory: null, en: "Blueprints", vi: "Đồ phổ", zh: "图谱", iconUrl: "/assets/icons/buildings/artifact_forge.png" },
  { id: "pill", queryCategory: "pill", en: "Pills", vi: "Đan dược", zh: "丹药", iconUrl: "/assets/icons/items/pill_truc_co_dan.png" },
  { id: "treasure", queryCategory: "treasure", en: "Treasures", vi: "Bảo vật", zh: "宝物", iconUrl: "/assets/icons/items/treasure_dao_an.png" },
  { id: "talisman", queryCategory: "talisman", en: "Talismans", vi: "Phù lục", zh: "符箓", iconUrl: "/assets/icons/items/talisman_phu_bao.png" },
  { id: "talisman_pattern", queryCategory: null, en: "Patterns", vi: "Phù văn", zh: "符纹", iconUrl: "/assets/icons/buildings/talisman_hall.png" },
  { id: "beast_egg", queryCategory: null, en: "Beast Eggs", vi: "Trứng Linh Thú", zh: "灵兽蛋", iconUrl: "/assets/icons/ui/win_beasts.png" },
  { id: "insect_brood", queryCategory: null, en: "Insect Broods", vi: "Trùng Noãn", zh: "虫卵", iconUrl: "/assets/icons/insects/bich_doc.png" },
  { id: "herb", queryCategory: null, en: "Herbs", vi: "Linh thảo", zh: "灵草", iconUrl: "/assets/icons/buildings/spirit_fields.png" },
  { id: "material", queryCategory: null, en: "Materials", vi: "Tài liệu", zh: "灵材", iconUrl: "/assets/icons/items/material_tinh_thiet.png" },
];

export type InventorySortMode = "default" | "rarity" | "tier" | "value" | "weight" | "grade" | "name";

/** Maps item rarity tier (`0..=6`) to luminous dark-wood border tokens (covering v1 `1..6`). */
export function woodRarityBorderVar(rarity: number): string {
  return resolveRarityWoodBorder(rarity);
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
  { id: "artifact", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", iconUrl: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "arts", en: "Manuals", vi: "Công pháp", zh: "功法", iconUrl: "/assets/icons/items/cong_phap_kim.png" },
  {
    id: "blueprint", en: "Blueprints & Recipes", vi: "Đồ phổ & Đan phương", zh: "图谱与丹方",
    iconUrl: "/assets/icons/buildings/artifact_forge.png",
    jumpWindow: "refining", jumpEn: "Open Refining", jumpVi: "Mở Luyện Khí", jumpZh: "打开炼器",
    jumpIconUrl: "/assets/icons/buildings/artifact_forge.png",
  },
  { id: "pill", en: "Pills", vi: "Đan dược", zh: "丹药", iconUrl: "/assets/icons/items/pill_truc_co_dan.png" },
  { id: "treasure", en: "Treasures", vi: "Bảo vật", zh: "宝物", iconUrl: "/assets/icons/items/treasure_dao_an.png" },
  {
    id: "talisman", en: "Talismans", vi: "Phù lục", zh: "符箓",
    iconUrl: "/assets/icons/items/talisman_phu_bao.png",
    jumpWindow: "talismans", jumpEn: "Open Workshop", jumpVi: "Mở Phù Đường", jumpZh: "打开符堂",
    jumpIconUrl: "/assets/icons/buildings/talisman_hall.png",
    isTalismanTile: true,
  },
  {
    id: "companion", en: "Eggs & Broods", vi: "Trứng thú & Trùng noãn", zh: "灵兽蛋与虫卵",
    iconUrl: "/assets/icons/ui/win_beasts.png",
    jumpWindow: "beasts", jumpEn: "Open Beasts", jumpVi: "Mở Linh Thú", jumpZh: "打开灵兽",
    jumpIconUrl: "/assets/icons/ui/win_beasts.png",
  },
  {
    id: "herb", en: "Herbs", vi: "Linh thảo", zh: "灵草",
    iconUrl: "/assets/icons/buildings/spirit_fields.png",
    jumpWindow: "abode", jumpEn: "Open Abode", jumpVi: "Mở Động Phủ", jumpZh: "打开洞府",
    jumpIconUrl: "/assets/icons/ui/win_abode.png",
  },
  {
    id: "material", en: "Materials", vi: "Linh tài", zh: "灵材",
    iconUrl: "/assets/icons/items/material_tinh_thiet.png",
    jumpWindow: "refining", jumpEn: "Open Refining", jumpVi: "Mở Luyện Khí", jumpZh: "打开炼器",
    jumpIconUrl: "/assets/icons/buildings/artifact_forge.png",
  },
];

const GROUP_RANK_BY_ID: ReadonlyMap<string, number> = new Map(
  INVENTORY_KIND_GROUP_ORDER.map((g, idx) => [g.id, idx]),
);

function lowerToken(raw: string | null | undefined): string {
  return (raw ?? "").toLowerCase();
}

/** Classifies an item into its exact v1 multi-toggle chip ID (`V1_INVENTORY_KIND_CHIPS`). */
export function classifyV1ChipKind(item: ItemCardDto): string {
  const k = lowerToken(item.kind);
  if (ARTIFACT_KINDS.has(k)) return "artifact";
  if (k === "diagram" || k === "diagram_manual") return "diagram_manual";
  if (k === "blueprint" || k === "artifact_blueprint") return "artifact_blueprint";
  if (k === "cong_phap" || k === "manual") return "cong_phap";
  if (k === "talisman_pattern" || k === "pattern") return "talisman_pattern";
  if (k === "talisman" || k === "phu_bao" || item.is_phu_bao === true) return "talisman";
  if (k === "beast_egg" || k === "egg") return "beast_egg";
  if (k === "insect_brood" || k === "brood") return "insect_brood";
  if (k === "herb") return "herb";
  if (k === "pill" || k === "consumable") return "pill";
  if (k === "treasure" || k === "bao_vat" || k === "storage") return "treasure";
  return "material";
}

/** Maps an item card into its v1 grouped tile section ID. */
export function classifyInventoryDisplayGroup(item: ItemCardDto): string {
  const chip = classifyV1ChipKind(item);
  if (chip === "artifact") return "artifact";
  if (chip === "cong_phap" || chip === "diagram_manual") return "arts";
  if (chip === "artifact_blueprint") return "blueprint";
  if (chip === "talisman" || chip === "talisman_pattern") return "talisman";
  if (chip === "beast_egg" || chip === "insect_brood") return "companion";
  if (chip === "herb") return "herb";
  if (chip === "pill") return "pill";
  if (chip === "treasure") return "treasure";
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
  return classifyV1ChipKind(item) === categoryId;
}

/** Tests whether an item is visible under v1 multi-toggle `_chips_off` hiding semantics. */
export function matchesVisibleKindChips(item: ItemCardDto, hiddenKinds: ReadonlySet<string>): boolean {
  if (hiddenKinds.size === 0) return true;
  return !hiddenKinds.has(classifyV1ChipKind(item));
}

/** Vietnamese diacritic-folded search matcher matching v1 `_on_search` (`TextNorm.fold`). */
export function matchesInventorySearch(item: ItemCardDto, foldedQuery: string, lang: UiLang = "en"): boolean {
  const q = fold(foldedQuery.trim());
  if (q.length === 0) return true;
  const hay = fold(
    `${item.name} ${item.kind} ${formatItemKindLabel(item.kind, lang)} ${item.template_id ?? ""} ${item.element ?? ""}`,
  );
  return hay.includes(q);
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
  { id: "weapon", en: "Weapon", vi: "Binh khí", zh: "兵器", placeholderIcon: "/assets/icons/items/artifact_phi_kiem.png", matchKinds: ["weapon", "sword", "blade", "spear", "bow", "artifact"] },
  { id: "robe", en: "Armor", vi: "Đạo bào", zh: "护甲", placeholderIcon: "/assets/icons/items/artifact_dao_bao.png", matchKinds: ["armor", "robe", "giap", "bao", "shield"] },
  { id: "accessory", en: "Ring / Jade", vi: "Ngọc / Nhẫn", zh: "饰佩", placeholderIcon: "/assets/icons/items/artifact_nhan.png", matchKinds: ["ring", "jade", "accessory", "amulet", "pendant", "belt", "boi"] },
  { id: "relic", en: "Relic", vi: "Bản mệnh", zh: "古宝", placeholderIcon: "/assets/icons/items/treasure_dao_an.png", matchKinds: ["relic", "treasure", "seal", "bell", "mirror", "furnace"] },
  { id: "talisman", en: "Talisman", vi: "Hộ phù", zh: "符箓", placeholderIcon: "/assets/icons/items/talisman_phu_bao.png", matchKinds: ["talisman", "phu", "charm"] },
  { id: "manual", en: "Manual", vi: "Công pháp", zh: "功法", placeholderIcon: "/assets/icons/items/cong_phap_kim.png", matchKinds: ["manual", "cong_phap", "scripture", "diagram"] },
];

const MANUAL_KINDS: ReadonlySet<string> = new Set([
  "manual", "cong_phap", "diagram", "diagram_manual",
  "blueprint", "artifact_blueprint", "pattern", "talisman_pattern",
]);
const TALISMAN_KINDS: ReadonlySet<string> = new Set(["talisman", "phu_bao"]);
const PILL_OR_HERB_KINDS: ReadonlySet<string> = new Set(["pill", "herb", "consumable"]);
const MATERIAL_KINDS: ReadonlySet<string> = new Set([
  "material", "ore", "spirit_ore", "mineral", "beast_core", "beast_material",
  "beast_mat", "core", "special", "ingredient", "egg", "brood", "beast_egg", "insect_brood",
]);
const TREASURE_KINDS: ReadonlySet<string> = new Set(["treasure", "bao_vat"]);

export type UseTargetKind = "element" | "way" | "retired_relic" | null;

export function isArtifactItem(item: ItemCardDto): boolean { return ARTIFACT_KINDS.has(lowerToken(item.kind)); }
export function isManualItem(item: ItemCardDto): boolean { return MANUAL_KINDS.has(lowerToken(item.kind)); }
export function isTalismanItem(item: ItemCardDto): boolean { return TALISMAN_KINDS.has(lowerToken(item.kind)) || item.is_phu_bao === true; }
export function isPillOrHerbItem(item: ItemCardDto): boolean { return PILL_OR_HERB_KINDS.has(lowerToken(item.kind)); }
export function isMaterialItem(item: ItemCardDto): boolean { return MATERIAL_KINDS.has(lowerToken(item.kind)); }
export function isTreasureItem(item: ItemCardDto): boolean { return TREASURE_KINDS.has(lowerToken(item.kind)); }
export function isBlueprintItem(item: ItemCardDto): boolean { const k = lowerToken(item.kind); return k === "blueprint" || k === "artifact_blueprint"; }
export function isTalismanPatternItem(item: ItemCardDto): boolean { const k = lowerToken(item.kind); return k === "pattern" || k === "talisman_pattern"; }
export function isBeastEggItem(item: ItemCardDto): boolean { const k = lowerToken(item.kind); return k === "egg" || k === "beast_egg"; }
export function isInsectBroodItem(item: ItemCardDto): boolean { const k = lowerToken(item.kind); return k === "brood" || k === "insect_brood"; }

/** Sorts inventory items by `default`, `rarity`, `tier`, `value`, `weight`, `grade`, or `name`. */
export function sortInventoryItems(
  items: readonly ItemCardDto[],
  sortMode: InventorySortMode,
): readonly ItemCardDto[] {
  return [...items].sort((a, b) => {
    if (sortMode === "value") return b.value_lt - a.value_lt || b.rarity - a.rarity;
    if (sortMode === "weight") return estimateItemWeight(a) - estimateItemWeight(b) || b.rarity - a.rarity || a.name.localeCompare(b.name);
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

/** Filters items strictly by exact `item.kind` allowlists and sorts via `sortInventoryItems`. */
export function filterInventoryItems(
  items: readonly ItemCardDto[],
  categoryId: string,
  sortMode: InventorySortMode,
): readonly ItemCardDto[] {
  const filtered = items.filter((item) => matchesInventoryCategory(item, categoryId));
  return sortInventoryItems(filtered, sortMode);
}

/** Maps an item onto one of the visual paperdoll slot IDs. */
export function inferPaperdollSlotId(item: ItemCardDto): string {
  const eq = lowerToken(item.equipped_slot);
  if (eq.includes("weapon") || eq.includes("sword") || eq.includes("main")) return "weapon";
  if (eq.includes("armor") || eq.includes("armour") || eq.includes("robe") || eq.includes("body")) return "robe";
  if (eq.includes("ring") || eq.includes("jade") || eq.includes("acc") || eq.includes("neck")) return "accessory";
  if (eq.includes("relic") || eq.includes("natal") || eq.includes("treasure")) return "relic";
  if (eq.includes("talisman") || eq.includes("phu")) return "talisman";
  if (eq.includes("manual") || eq.includes("cong")) return "manual";

  const kind = `${lowerToken(item.kind)} ${lowerToken(item.template_id)}`;
  for (const slot of PAPERDOLL_SLOTS) {
    if (slot.matchKinds.some((k) => kind.includes(k))) return slot.id;
  }
  return "weapon";
}

/** Finds the currently equipped item occupying the same slot as `selected` (artifacts only). */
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

/** Returns a localized display label for an `ItemCardDto.kind` slug. */
export function formatItemKindLabel(kind: string, lang: UiLang): string {
  return formatCardKindLabel(kind, lang);
}

/** Returns a localized display label for an `ItemCardDto.equipped_slot` slug (`null` when empty). */
export function localizeEquippedSlot(slot: string | null | undefined, lang: UiLang): string | null {
  const norm = (slot ?? "").trim().toLowerCase();
  if (norm.length === 0) return null;
  if (norm === "armour" || norm === "armor") return uiText(lang, "Armour", "Hộ giáp", "护甲");
  if (norm === "extra") return uiText(lang, "Extra", "Ô phụ", "副槽");
  if (norm === "unslotted") return uiText(lang, "Unslotted", "Vượt ô", "未入槽");
  const pd = PAPERDOLL_SLOTS.find((s) => s.id === norm);
  return pd !== undefined ? uiText(lang, pd.en, pd.vi, pd.zh) : humanizeSlug(norm);
}

/** Derives a fallback effect summary when an item has empty `stat_labels`. */
export function describeDefaultItemEffect(item: ItemCardDto, lang: UiLang): string | null {
  const tpl = lowerToken(item.template_id ?? item.id);
  const nameLow = lowerToken(item.name);
  const isBreakthroughTalisman =
    tpl.includes("pha_canh") ||
    nameLow.includes("phá cảnh phù") ||
    nameLow.includes("pha canh phu") ||
    (isTalismanItem(item) && (item.is_bt === true || tpl.includes("breakthrough")));
  if (isBreakthroughTalisman) {
    return uiText(lang, "Breakthrough talisman · Boosts breakthrough success when used", "Phù đột phá · Tăng tỷ lệ đột phá thành công khi sử dụng", "破境符箓 · 使用时提升突破成功率");
  }
  if (isManualItem(item) && !isBlueprintItem(item) && !isTalismanPatternItem(item)) {
    return uiText(lang, "Cultivation manual · Equip in Công Pháp slot to boost Tu Vi gain", "Công pháp tu luyện · Khảm vào ô Công Pháp để tăng tốc độ Tu Vi", "修炼功法 · 装备至功法槽位以提升修为增益");
  }
  return null;
}

/** Builds a rich BG3 `TooltipView` (carrying `item_card` + optional comparison) for inventory tiles & sockets. */
export function buildItemTooltip(
  item: ItemCardDto,
  lang: UiLang,
  options?: {
    readonly equippedComparison?: ItemCardDto | null;
    readonly setBonuses?: readonly SetBonusDto[];
    readonly wornItems?: readonly ItemCardDto[];
    readonly natalInfo?: ItemNatalInfo | null;
    readonly isSlottedTalisman?: boolean;
    readonly reservedSealing?: boolean;
  },
): TooltipView {
  return buildItemCardTooltip(item, lang, options);
}

/** Builds REAL combat comparison metric rows (`ATK`, `DEF`, `Δ Power`, `Matched Arts`, `Crit`/`Evade`/`Speed`) for `<FocusComparison>`. */
export function buildItemComparisonRows(
  equipped: ItemCardDto,
  candidate: ItemCardDto,
  lang: UiLang,
): readonly ComparisonMetricRow[] {
  const cmp = computeItemCombatComparison(equipped, candidate, lang);
  const rows: ComparisonMetricRow[] = cmp.rows.map((r) => ({
    key: r.key,
    label: r.label,
    leftValue: r.equipped,
    rightValue: r.mine,
    ...(r.unit.length > 0 ? { unit: r.unit } : {}),
    higherIsBetter: true,
  }));
  rows.push({
    key: "power",
    label: uiText(lang, "Combat Power", "Chiến lực", "战力"),
    leftValue: cmp.beforePower,
    rightValue: cmp.afterPower,
    higherIsBetter: true,
  });
  rows.push({
    key: "matched_arts",
    label: uiText(lang, "Matched Arts", "Pháp thuật khớp", "匹配术法"),
    leftValue: cmp.equippedMatchedArtCount,
    rightValue: cmp.matchedArtCount,
    higherIsBetter: true,
  });
  return rows;
}

export function describeItemQuickValue(item: ItemCardDto): string {
  return `${formatLt(item.value_lt)} · G${item.grade}`;
}
