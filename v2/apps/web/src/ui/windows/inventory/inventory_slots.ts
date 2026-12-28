/**
 * Dynamic v1-faithful equipment slot derivation, Slot Chooser options,
 * Natal bond-break guard copy, and Element Chooser preview builders.
 */

import type { EquipSlotDto, ItemCardDto } from "@ttd/bridge-types";
import { formatNum, uiText, type UiLang } from "../../components/panel_styles.js";
import { formatNatalTenure, type ItemNatalInfo } from "../../components/item_card_model.js";
import { BASE_ELEMENTS } from "./inventory_logic.js";

export type DynamicSlotKey = "weapon" | "armour" | "ring" | "necklace" | "extra";

export interface DynamicEquipSlotGroup {
  readonly slot: DynamicSlotKey;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly size: number;
  readonly placeholderIcon: string;
  readonly filterCategory: string;
  readonly items: readonly ItemCardDto[];
}

export interface InventorySlotSummary {
  readonly slots: readonly DynamicEquipSlotGroup[];
  readonly baseUsed: number;
  readonly baseTotal: number;
  readonly extraUsed: number;
  readonly extraLimit: number;
  readonly unslottedCount: number;
  readonly unslottedItems: readonly ItemCardDto[];
  readonly consignedCount: number;
  readonly extraOverflowItems: readonly ItemCardDto[];
}

export interface SlotChooserOption {
  readonly slotKey: DynamicSlotKey;
  readonly commandSlot: string;
  readonly label: string;
  readonly iconUrl: string;
  readonly occupiedBy: ItemCardDto | null;
  readonly displacesNatal: boolean;
}

export interface ElementChooserOption {
  readonly id: string;
  readonly label: string;
  readonly previewLine: string;
}

interface SlotSpecDef {
  readonly slot: DynamicSlotKey;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly baseSize: number;
  readonly placeholderIcon: string;
  readonly filterCategory: string;
}

export const DYNAMIC_SLOT_SPECS: readonly SlotSpecDef[] = [
  {
    slot: "weapon",
    en: "Weapon",
    vi: "Binh khí",
    zh: "兵器",
    baseSize: 1,
    placeholderIcon: "/assets/icons/items/artifact_phi_kiem.png",
    filterCategory: "artifact",
  },
  {
    slot: "armour",
    en: "Armour",
    vi: "Hộ giáp",
    zh: "护甲",
    baseSize: 1,
    placeholderIcon: "/assets/icons/items/artifact_dao_bao.png",
    filterCategory: "artifact",
  },
  {
    slot: "ring",
    en: "Ring",
    vi: "Nhẫn",
    zh: "戒指",
    baseSize: 2,
    placeholderIcon: "/assets/icons/items/artifact_nhan.png",
    filterCategory: "artifact",
  },
  {
    slot: "necklace",
    en: "Necklace",
    vi: "Ngọc bội",
    zh: "玉佩",
    baseSize: 1,
    placeholderIcon: "/assets/icons/items/artifact_ngoc_boi.png",
    filterCategory: "artifact",
  },
  {
    slot: "extra",
    en: "Extra",
    vi: "Ô phụ",
    zh: "副槽",
    baseSize: 1,
    placeholderIcon: "/assets/icons/items/treasure_dao_an.png",
    filterCategory: "artifact",
  },
];

function lowerToken(raw: string | null | undefined): string {
  return (raw ?? "").trim().toLowerCase();
}

/** Classifies an equipped or candidate artifact onto a canonical v1 dynamic slot key. */
export function classifyDynamicSlotKey(item: Pick<ItemCardDto, "equipped_slot" | "kind" | "template_id" | "name">): DynamicSlotKey {
  const eq = lowerToken(item.equipped_slot);
  if (eq === "extra" || eq.startsWith("extra") || eq.startsWith("relic")) return "extra";
  if (eq === "weapon" || eq.includes("weapon") || eq.includes("sword") || eq.includes("main")) return "weapon";
  if (eq === "armour" || eq === "armor" || eq.includes("robe") || eq.includes("body") || eq.includes("giap")) return "armour";
  if (eq.startsWith("ring") || eq.includes("nhan")) return "ring";
  if (eq.includes("neck") || eq.includes("pendant") || eq.includes("jade") || eq.includes("boi") || eq.includes("acc")) return "necklace";

  const hay = `${lowerToken(item.kind)} ${lowerToken(item.template_id)} ${lowerToken(item.name)}`;
  if (hay.includes("armour") || hay.includes("armor") || hay.includes("robe") || hay.includes("dao_bao") || hay.includes("giap") || hay.includes("shield") || hay.includes("coat") || hay.includes("cloak") || hay.includes("mail")) {
    return "armour";
  }
  if (hay.includes("ring") || hay.includes("nhan") || hay.includes("band") || hay.includes("signet")) {
    return "ring";
  }
  if (hay.includes("neck") || hay.includes("pendant") || hay.includes("jade") || hay.includes("ngoc_boi") || hay.includes("locket") || hay.includes("charm") || hay.includes("bead")) {
    return "necklace";
  }
  if (hay.includes("weapon") || hay.includes("sword") || hay.includes("blade") || hay.includes("phi_kiem") || hay.includes("spear") || hay.includes("sabre") || hay.includes("staff") || hay.includes("bow")) {
    return "weapon";
  }
  if (hay.includes("relic") || hay.includes("treasure") || hay.includes("seal") || hay.includes("gourd") || hay.includes("bell") || hay.includes("mirror") || hay.includes("censer")) {
    return "extra";
  }
  return "weapon";
}

function isGearSlotItem(item: ItemCardDto): boolean {
  const k = lowerToken(item.kind);
  return (
    k === "artifact" ||
    k === "weapon" ||
    k === "armor" ||
    k === "armour" ||
    k === "robe" ||
    k === "accessory" ||
    k === "relic" ||
    k === "gear"
  );
}

export interface ServerInventorySlotCounts {
  readonly baseUsed?: number | null;
  readonly baseTotal?: number | null;
  readonly extraUsed?: number | null;
  readonly extraLimit?: number | null;
  readonly unslottedCount?: number | null;
  readonly consignedCount?: number | null;
}

/** Derives v1-faithful dynamic equipment slots, base/extra usage, unslotted & consigned counts. */
export function deriveInventorySlotSummary(
  items: readonly ItemCardDto[],
  charGear?: readonly EquipSlotDto[],
  extraLimitOverride?: number,
  serverCounts?: ServerInventorySlotCounts,
): InventorySlotSummary {
  const bySlot: Record<DynamicSlotKey, ItemCardDto[]> = {
    weapon: [],
    armour: [],
    ring: [],
    necklace: [],
    extra: [],
  };
  const unslottedItems: ItemCardDto[] = [];
  const extraOverflowItems: ItemCardDto[] = [];
  let consignedCount = 0;

  for (const it of items) {
    if (it.consigned) consignedCount += 1;
    if (!it.equipped || !isGearSlotItem(it)) continue;
    const eqRaw = lowerToken(it.equipped_slot);
    if (it.overflow || eqRaw === "unslotted") {
      unslottedItems.push(it);
      extraOverflowItems.push(it);
      continue;
    }
    const slotKey = classifyDynamicSlotKey(it);
    const spec = DYNAMIC_SLOT_SPECS.find((s) => s.slot === slotKey)!;
    if (slotKey !== "extra" && bySlot[slotKey].length >= spec.baseSize) {
      bySlot.extra.push(it);
    } else {
      bySlot[slotKey].push(it);
    }
  }

  let extraFromGear = 0;
  if (Array.isArray(charGear)) {
    for (const g of charGear) {
      const s = lowerToken(g.slot);
      if (s.startsWith("extra") || s.startsWith("relic")) extraFromGear += 1;
    }
  }
  const effectiveExtraLimit =
    extraLimitOverride ??
    (typeof serverCounts?.extraLimit === "number" && serverCounts.extraLimit >= 0 ? serverCounts.extraLimit : undefined);
  const extraLimit = Math.max(
    1,
    effectiveExtraLimit ?? Math.max(extraFromGear, bySlot.extra.length, 1),
  );
  const baseUsed =
    typeof serverCounts?.baseUsed === "number" && serverCounts.baseUsed >= 0
      ? serverCounts.baseUsed
      : Math.min(1, bySlot.weapon.length) +
        Math.min(1, bySlot.armour.length) +
        Math.min(2, bySlot.ring.length) +
        Math.min(1, bySlot.necklace.length);
  const baseTotal =
    typeof serverCounts?.baseTotal === "number" && serverCounts.baseTotal > 0
      ? serverCounts.baseTotal
      : 5;
  const extraUsed =
    typeof serverCounts?.extraUsed === "number" && serverCounts.extraUsed >= 0
      ? serverCounts.extraUsed
      : bySlot.extra.length;
  if (extraUsed > extraLimit) {
    const excess = bySlot.extra.slice(extraLimit);
    for (const ex of excess) {
      if (!unslottedItems.some((u) => u.id === ex.id)) unslottedItems.push(ex);
      if (!extraOverflowItems.some((u) => u.id === ex.id)) extraOverflowItems.push(ex);
    }
  }

  const resolvedUnslottedCount =
    typeof serverCounts?.unslottedCount === "number" && serverCounts.unslottedCount >= 0
      ? Math.max(serverCounts.unslottedCount, unslottedItems.length)
      : unslottedItems.length;
  const resolvedConsignedCount =
    typeof serverCounts?.consignedCount === "number" && serverCounts.consignedCount >= 0
      ? serverCounts.consignedCount
      : consignedCount;

  const slots: DynamicEquipSlotGroup[] = DYNAMIC_SLOT_SPECS.map((spec) => ({
    slot: spec.slot,
    en: spec.en,
    vi: spec.vi,
    zh: spec.zh,
    size: spec.slot === "extra" ? extraLimit : spec.baseSize,
    placeholderIcon: spec.placeholderIcon,
    filterCategory: spec.filterCategory,
    items: bySlot[spec.slot],
  }));

  return {
    slots,
    baseUsed,
    baseTotal,
    extraUsed,
    extraLimit,
    unslottedCount: resolvedUnslottedCount,
    unslottedItems,
    consignedCount: resolvedConsignedCount,
    extraOverflowItems,
  };
}

/** Builds fitting slot options for the inline Slot Chooser with occupancy & Natal displacement checks. */
export function computeFittingSlotsForItem(
  item: ItemCardDto,
  summary: InventorySlotSummary,
  lang: UiLang,
): readonly SlotChooserOption[] {
  const primary = classifyDynamicSlotKey(item);
  const candidateKeys: DynamicSlotKey[] = primary === "extra" ? ["extra"] : [primary, "extra"];
  const options: SlotChooserOption[] = [];

  for (const key of candidateKeys) {
    const group = summary.slots.find((s) => s.slot === key);
    if (group === undefined) continue;
    const hasFree = group.items.length < group.size;
    const displaced = hasFree ? null : (group.items[0] ?? null);
    options.push({
      slotKey: key,
      commandSlot: key,
      label: uiText(lang, group.en, group.vi, group.zh),
      iconUrl: group.placeholderIcon,
      occupiedBy: displaced,
      displacesNatal: displaced?.is_natal === true,
    });
  }
  return options;
}

/** Builds the exact v1 Natal Treasure bond-break warning text for replacing or unequipping. */
export function buildNatalBondBreakWarning(
  displacedName: string,
  newName: string | null,
  natalInfo: ItemNatalInfo | null,
  lang: UiLang,
): string {
  const tenure = formatNatalTenure(natalInfo?.seasons ?? 0, lang);
  const pct = formatNum(natalInfo?.bonusPct ?? 0, 1, lang);
  if (newName !== null) {
    return uiText(
      lang,
      `Warning: Replacing ${displacedName} breaks your Natal Treasure bond (${tenure}, +${pct}% ATK/DEF) and resets nourishment to 0 seasons (+0 heart demon). Equip ${newName}?`,
      `Cảnh báo: Thay thế ${displacedName} sẽ làm gián đoạn liên kết Bản Mệnh Pháp Bảo (${tenure}, +${pct}% Công/Thủ) và đặt lại dưỡng luyện về 0 mùa (+0 tâm ma). Trang bị ${newName}?`,
      `警告：替换 ${displacedName} 将中断本命法宝温养（${tenure}，+${pct}% 攻防）并重置温养季数为0（+0心魔）。仍要装备 ${newName} 吗？`,
    );
  }
  return uiText(
    lang,
    `Warning: Unequipping ${displacedName} pauses your Natal Treasure bond (${tenure}, +${pct}% ATK/DEF) until re-equipped (+0 heart demon). Unequip anyway?`,
    `Cảnh báo: Tháo ${displacedName} sẽ tạm dừng liên kết Bản Mệnh Pháp Bảo (${tenure}, +${pct}% Công/Thủ) cho đến khi đeo lại (+0 tâm ma). Vẫn tháo xuống?`,
    `警告：卸下 ${displacedName} 将暂停本命法宝温养（${tenure}，+${pct}% 攻防）直至重新装备（+0心魔）。仍要卸下吗？`,
  );
}

/** Builds per-element preview rows for the inline Element Chooser (`inventory_window.gd:_element_chooser`). */
export function buildElementPreviewOptions(
  item: Pick<ItemCardDto, "template_id" | "id">,
  allowedElements: ReadonlyArray<(typeof BASE_ELEMENTS)[number]>,
  lang: UiLang,
): readonly ElementChooserOption[] {
  const tpl = lowerToken(item.template_id ?? item.id);
  return allowedElements.map((el) => {
    const label = uiText(lang, el.en, el.vi, el.zh);
    let previewLine: string;
    if (tpl === "linh_can_qua") {
      previewLine = uiText(
        lang,
        `${label} — Awaken missing ${el.en} spirit root`,
        `${label} — Khai mở linh căn ${el.vi} còn thiếu`,
        `${label} — 觉醒缺失的${el.zh}灵根`,
      );
    } else if (tpl === "dia_mach_linh_tam") {
      previewLine = uiText(
        lang,
        `${label} — Attune Cave Abode spirit vein to ${el.en}`,
        `${label} — Chuyển linh mạch Động Phủ sang hành ${el.vi}`,
        `${label} — 将洞府灵脉调和为${el.zh}行`,
      );
    } else {
      previewLine = uiText(
        lang,
        `${label} — Purify innate ${el.en} spirit root purity`,
        `${label} — Tinh luyện độ tinh thuần linh căn ${el.vi}`,
        `${label} — 淬炼先天${el.zh}灵根纯度`,
      );
    }
    return { id: el.id, label, previewLine };
  });
}
