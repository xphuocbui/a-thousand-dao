/**
 * Shared helpers, category rules, paperdoll slots, and comparison metric builders
 * for the Song-Ming warm-parchment Inventory window.
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import type { ComparisonMetricRow, UiLang } from "../../components/index.js";
import { formatLt, humanizeSlug, uiText } from "../../components/index.js";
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
  readonly iconUrl: string;
}

export const INVENTORY_CATEGORIES: readonly InventoryCategoryTab[] = [
  {
    id: "all",
    queryCategory: null,
    en: "All",
    vi: "Tất cả",
    iconUrl: "/assets/icons/ui/win_inventory.png",
  },
  {
    id: "artifact",
    queryCategory: "artifact",
    en: "Artifacts",
    vi: "Pháp bảo",
    iconUrl: "/assets/icons/items/artifact_phi_kiem.png",
  },
  {
    id: "manual",
    queryCategory: "manual",
    en: "Manuals",
    vi: "Bí tịch",
    iconUrl: "/assets/icons/items/cong_phap_kim.png",
  },
  {
    id: "pill",
    queryCategory: null,
    en: "Pills & Herbs",
    vi: "Đan & Dược",
    iconUrl: "/assets/icons/items/pill_truc_co_dan.png",
  },
  {
    id: "material",
    queryCategory: null,
    en: "Materials",
    vi: "Nguyên liệu",
    iconUrl: "/assets/icons/items/material_tinh_thiet.png",
  },
  {
    id: "talisman",
    queryCategory: "talisman",
    en: "Talismans",
    vi: "Phù lục",
    iconUrl: "/assets/icons/items/talisman_phu_bao.png",
  },
  {
    id: "treasure",
    queryCategory: "treasure",
    en: "Treasures",
    vi: "Bảo vật",
    iconUrl: "/assets/icons/items/treasure_dao_an.png",
  },
];

export type InventorySortMode = "rarity" | "value" | "grade" | "name";

export interface PaperdollSlotSpec {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly placeholderIcon: string;
  readonly matchKinds: readonly string[];
}

export const PAPERDOLL_SLOTS: readonly PaperdollSlotSpec[] = [
  {
    id: "weapon",
    en: "Weapon",
    vi: "Binh khí",
    placeholderIcon: "/assets/icons/items/artifact_phi_kiem.png",
    matchKinds: ["weapon", "sword", "blade", "spear", "bow", "artifact"],
  },
  {
    id: "robe",
    en: "Armor",
    vi: "Đạo bào",
    placeholderIcon: "/assets/icons/items/artifact_dao_bao.png",
    matchKinds: ["armor", "robe", "giap", "bao", "shield"],
  },
  {
    id: "accessory",
    en: "Ring / Jade",
    vi: "Ngọc / Nhẫn",
    placeholderIcon: "/assets/icons/items/artifact_nhan.png",
    matchKinds: ["ring", "jade", "accessory", "amulet", "pendant", "belt", "boi"],
  },
  {
    id: "relic",
    en: "Relic",
    vi: "Bản mệnh",
    placeholderIcon: "/assets/icons/items/treasure_dao_an.png",
    matchKinds: ["relic", "treasure", "seal", "bell", "mirror", "furnace"],
  },
  {
    id: "talisman",
    en: "Talisman",
    vi: "Hộ phù",
    placeholderIcon: "/assets/icons/items/talisman_phu_bao.png",
    matchKinds: ["talisman", "phu", "charm"],
  },
  {
    id: "manual",
    en: "Manual",
    vi: "Công pháp",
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
  "beast_core",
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
  const filtered = items.filter((item) => {
    if (categoryId === "all") return true;
    if (categoryId === "artifact") return isArtifactItem(item);
    if (categoryId === "manual") return isManualItem(item);
    if (categoryId === "pill") return isPillOrHerbItem(item);
    if (categoryId === "material") return isMaterialItem(item);
    if (categoryId === "talisman") return isTalismanItem(item);
    if (categoryId === "treasure") return isTreasureItem(item);
    return true;
  });

  return [...filtered].sort((a, b) => {
    if (sortMode === "value") return b.value_lt - a.value_lt || b.rarity - a.rarity;
    if (sortMode === "grade") return b.grade - a.grade || b.rarity - a.rarity;
    if (sortMode === "name") return a.name.localeCompare(b.name);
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

/** Builds structured metric rows for `<FocusComparison>` comparing equipped vs selected. */
export function buildItemComparisonRows(
  equipped: ItemCardDto,
  candidate: ItemCardDto,
  lang: UiLang,
): readonly ComparisonMetricRow[] {
  return [
    {
      key: "rarity",
      label: uiText(lang, "Rarity Tier", "Phẩm chất"),
      leftValue: equipped.rarity,
      rightValue: candidate.rarity,
      higherIsBetter: true,
    },
    {
      key: "grade",
      label: uiText(lang, "Grade", "Bậc"),
      leftValue: equipped.grade,
      rightValue: candidate.grade,
      higherIsBetter: true,
    },
    {
      key: "value",
      label: uiText(lang, "Appraised Value", "Giá trị"),
      leftValue: equipped.value_lt,
      rightValue: candidate.value_lt,
      unit: " LT",
      higherIsBetter: true,
    },
    {
      key: "element",
      label: uiText(lang, "Element", "Ngũ hành"),
      leftValue: equipped.element !== null ? humanizeSlug(equipped.element) : "—",
      rightValue: candidate.element !== null ? humanizeSlug(candidate.element) : "—",
    },
    {
      key: "stats",
      label: uiText(lang, "Affix Lines", "Dòng chỉ số"),
      leftValue: equipped.stat_labels.length,
      rightValue: candidate.stat_labels.length,
      higherIsBetter: true,
    },
    {
      key: "control",
      label: uiText(lang, "Qi Control", "Khống chế"),
      leftValue: equipped.controlled ? uiText(lang, "Full", "Đầy đủ") : uiText(lang, "Partial", "Chưa đủ"),
      rightValue: candidate.controlled ? uiText(lang, "Full", "Đầy đủ") : uiText(lang, "Partial", "Chưa đủ"),
    },
  ];
}

export function describeItemQuickValue(item: ItemCardDto): string {
  return `${formatLt(item.value_lt)} · G${item.grade}`;
}
