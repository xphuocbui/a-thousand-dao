/**
 * Pure zero-JSX Inventory treasure/action logic (`RC608-P1-27`, `RC608-P2-28`, `IC-X05`).
 */

import type { ItemCardDto } from "@ttd/bridge-types";

export const BASE_ELEMENTS = [
  { id: "kim", en: "Metal (Kim)", vi: "Kim", zh: "金" },
  { id: "moc", en: "Wood (Mộc)", vi: "Mộc", zh: "木" },
  { id: "thuy", en: "Water (Thủy)", vi: "Thủy", zh: "水" },
  { id: "hoa", en: "Fire (Hỏa)", vi: "Hỏa", zh: "火" },
  { id: "tho", en: "Earth (Thổ)", vi: "Thổ", zh: "土" },
] as const;

const ELEMENT_ALIAS_TO_CANONICAL: Readonly<Record<string, string>> = {
  kim: "kim",
  metal: "kim",
  moc: "moc",
  wood: "moc",
  thuy: "thuy",
  water: "thuy",
  hoa: "hoa",
  fire: "hoa",
  tho: "tho",
  earth: "tho",
};

/** Unified artifact/equipment kind set shared by Inventory helpers & comparison (`RC15-8B-P1-06`). */
export const ARTIFACT_KINDS: ReadonlySet<string> = new Set([
  "artifact",
  "weapon",
  "armour",
  "armor",
  "accessory",
  "relic",
  "gear",
]);

/** Breakthrough pill template IDs handled exclusively in the Tribulation altar (`RC15-8B-P1-06`). */
export const INVENTORY_BREAKTHROUGH_PILL_IDS: ReadonlySet<string> = new Set([
  "truc_co_dan",
  "ngung_nguyen_dan",
  "hoa_anh_dan",
  "hoa_than_dan",
]);

/** Respec pill template IDs handled exclusively in Đạo Đồ (`RC15-8B-P1-06`). */
export const INVENTORY_RESPEC_PILL_IDS: ReadonlySet<string> = new Set(["tay_mach_dan"]);

/** Non-combat utility/prep talisman templates rejected by combat `slot_talisman` (`RC15-8B-P1-06`, `RC16-8B-P1-08`).
 * Note: `than_hanh` is `dual_use_combat: true` in `crafting_talismans.json` and IS slottable. */
export const NON_COMBAT_TALISMAN_TEMPLATES: ReadonlySet<string> = new Set([
  "pha_canh",
  "an_than",
  "suc_dia",
  "liet_hoa_phu",
  "canh_kim_phu",
  "doc_sat_phu",
  "thiet_cot_phu",
  "huyen_thuan_phu",
]);

function lowerToken(raw: string | null | undefined): string {
  return (raw ?? "").trim().toLowerCase();
}

function normalizeElementToken(raw: string): string {
  const clean = lowerToken(raw);
  return ELEMENT_ALIAS_TO_CANONICAL[clean] ?? clean;
}

/**
 * Classifies special non-direct-use inventory items so list cards show contextual hints
 * instead of broken `Use` / `Choose Target` buttons (`RC15-8B-P1-06`).
 */
export function classifySpecialInventoryItemHint(
  item: Pick<ItemCardDto, "template_id" | "id">,
): "breakthrough" | "respec" | "keepsake" | null {
  const tpl = lowerToken(item.template_id ?? item.id);
  if (INVENTORY_BREAKTHROUGH_PILL_IDS.has(tpl)) return "breakthrough";
  if (INVENTORY_RESPEC_PILL_IDS.has(tpl)) return "respec";
  if (tpl === "dao_an") return "keepsake";
  return null;
}

/**
 * Derives innate-only owned spiritual root elements from `CharacterView.stats` (`RC15-8B-P1-06`).
 * Ignores `dao_do_road`-only purity when breakdown steps are present, falling back to `row.total > 0`
 * only when breakdown steps are absent.
 */
export function extractInnateOwnedElements(
  stats: ReadonlyArray<{
    readonly key: string;
    readonly total: number;
    readonly breakdown?: {
      readonly steps?: ReadonlyArray<{
        readonly label_key?: string;
        readonly label?: string;
        readonly value: number;
      }>;
    } | null;
  }>,
): readonly string[] {
  const owned: string[] = [];
  const seen = new Set<string>();
  for (const row of stats) {
    const keyLow = lowerToken(row.key);
    if (!keyLow.startsWith("linh_can_")) continue;
    const el = normalizeElementToken(keyLow.slice("linh_can_".length));
    if (!BASE_ELEMENTS.some((b) => b.id === el) || seen.has(el)) continue;
    const steps = row.breakdown?.steps;
    const hasInnate =
      Array.isArray(steps) && steps.length > 0
        ? (steps.find((s) => lowerToken(s.label_key ?? s.label) === "innate")?.value ?? 0) > 0
        : row.total > 0;
    if (hasInnate) {
      seen.add(el);
      owned.push(el);
    }
  }
  return owned;
}

/** True when a talisman item is a combat talisman or Phù Bảo eligible for `slot_talisman` (`RC15-8B-P1-06`). */
export function isCombatSlottableTalisman(
  item: Pick<ItemCardDto, "kind" | "template_id" | "id" | "is_phu_bao">,
): boolean {
  const k = lowerToken(item.kind);
  const isTal = k === "talisman" || k === "phu_bao" || item.is_phu_bao === true;
  if (!isTal) return false;
  if (item.is_phu_bao === true) return true;
  const tpl = lowerToken(item.template_id ?? item.id);
  return !NON_COMBAT_TALISMAN_TEMPLATES.has(tpl);
}

/** Resolves `recipe_id` for `slot_talisman`, handling legacy Phù Bảo with `template_id: null` (`RC15-8B-P1-06`). */
export function resolveSlotTalismanRecipeId(
  item: Pick<ItemCardDto, "id" | "template_id" | "is_phu_bao">,
): string {
  const tpl = (item.template_id ?? "").trim();
  if (tpl.length > 0) return tpl;
  return item.is_phu_bao ? "phu_bao" : item.id;
}

export type InventoryEquippedActionKind = "unequip_artifact" | "unslot_talisman" | "manage_manual" | "none";

/**
 * Classifies the safe equipped-item action for Inventory buttons (`RC18-8B-01`, `IC-W18-M3-02`):
 * - Slotted talismans / Phù Bảo route to `talisman_op { op: "unslot_talisman" }`.
 * - Equipped Công Pháp manuals route to `"Manage"` (`Character -> Equipment` lifespan-safe editor).
 * - Real worn artifacts route to `unequip_item { slot: item.id }`.
 */
export function resolveInventoryEquippedAction(
  item: Pick<ItemCardDto, "equipped" | "equipped_slot" | "kind" | "is_phu_bao">,
): InventoryEquippedActionKind {
  if (!item.equipped) return "none";
  const slot = lowerToken(item.equipped_slot);
  const k = lowerToken(item.kind);
  if (
    slot === "manual" ||
    slot.includes("manual") ||
    slot.includes("cong_phap") ||
    k === "cong_phap" ||
    k === "manual"
  ) {
    return "manage_manual";
  }
  if (
    slot === "talisman" ||
    slot.includes("talisman") ||
    slot.includes("phu") ||
    k.includes("talisman") ||
    k === "phu_bao" ||
    item.is_phu_bao === true
  ) {
    return "unslot_talisman";
  }
  return "unequip_artifact";
}

/** Classifies whether `use_item` on a treasure expects an element target, a Dao Way target, or is a retired relic (`RC608-P1-27`). */
export function classifyUseTargetKind(
  item: Pick<ItemCardDto, "template_id" | "id">,
): "element" | "way" | "retired_relic" | null {
  const tpl = lowerToken(item.template_id ?? item.id);
  if (
    tpl === "ngu_sac_linh_lo" ||
    tpl === "thai_at_tinh_can_lien" ||
    tpl === "dia_mach_linh_tam" ||
    tpl === "linh_can_qua"
  ) {
    return "element";
  }
  if (tpl === "dao_slip" || tpl === "dao_glimpse_slip") return "way";
  if (tpl === "dao_an") return "retired_relic";
  return null;
}

/** Returns trimmed bound Way ID on an attuned `dao_slip` / `dao_glimpse_slip`, or null if unattuned (`IC-X05`). */
export function getAttunedWayId(item: Pick<ItemCardDto, "attuned_way_id">): string | null {
  const raw = typeof item.attuned_way_id === "string" ? item.attuned_way_id.trim() : "";
  return raw.length > 0 ? raw : null;
}

/** True when `item` is eligible for `discard_bound_artifact` (`RC608-P2-28`, `RC16-8B-P1-08`). */
export function canDiscardBoundArtifact(
  item: Pick<ItemCardDto, "bound" | "kind"> & {
    readonly is_natal?: boolean;
    readonly reserved?: boolean;
    readonly consigned?: boolean;
    readonly lost?: boolean;
  },
): boolean {
  return (
    (item.bound || item.is_natal === true) &&
    lowerToken(item.kind) === "artifact" &&
    item.reserved !== true &&
    item.consigned !== true &&
    item.lost !== true
  );
}

/** True when `item` can be pawned at a local market (`RC608-P2-28`, `RC16-8B-P1-08`). */
export function canPawnInventoryItem(
  item: Pick<ItemCardDto, "equipped" | "bound" | "reserved" | "consigned"> & {
    readonly lost?: boolean;
    readonly planted?: boolean;
  },
): boolean {
  return (
    !item.equipped &&
    !item.bound &&
    !item.reserved &&
    !item.consigned &&
    item.lost !== true &&
    item.planted !== true
  );
}

/**
 * Resolves effective `use_item` target ID & disabled state for treasures (`RC608-P1-27`, `RC8B-P2-03`, `RC15-8B-P1-06`).
 * - `linh_can_qua` (`add_element`) targets MISSING base spiritual roots; when all 5 base roots are owned,
 *   remains enabled with `effectiveTarget: null` (`deepensWeakestRoot: true`, Rust `+8` purity deepen path).
 * - `dia_mach_linh_tam` (`abode_vein_core`) accepts all 5 base elements regardless of owned roots.
 * - `ngu_sac_linh_lo` / `thai_at_tinh_can_lien` target ALREADY-owned roots (`ownedSet.has(el.id)`).
 * - Unattuned `dao_slip` / `dao_glimpse_slip` requires NO target picker (`useTargetKind: null`, `useDisabled: false`).
 */
export function resolveTreasureUseSpec(
  item: Pick<ItemCardDto, "template_id" | "id" | "attuned_way_id">,
  selectedTargetId: string,
  ownedElements?: readonly string[],
): {
  readonly useTargetKind: ReturnType<typeof classifyUseTargetKind>;
  readonly attunedWayId: string | null;
  readonly allowedElements: ReadonlyArray<(typeof BASE_ELEMENTS)[number]>;
  readonly effectiveTarget: string | null;
  readonly useDisabled: boolean;
  readonly deepensWeakestRoot: boolean;
} {
  const tpl = lowerToken(item.template_id ?? item.id);
  const rawUseTargetKind = classifyUseTargetKind(item);
  const attunedWayId = rawUseTargetKind === "way" ? getAttunedWayId(item) : null;
  const ownedSet =
    ownedElements !== undefined && ownedElements.length > 0
      ? new Set(ownedElements.map(normalizeElementToken))
      : null;
  let allowedElements: ReadonlyArray<(typeof BASE_ELEMENTS)[number]> = BASE_ELEMENTS;
  if (tpl === "dia_mach_linh_tam") {
    allowedElements = BASE_ELEMENTS;
  } else if (tpl === "linh_can_qua") {
    allowedElements =
      ownedSet !== null ? BASE_ELEMENTS.filter((el) => !ownedSet.has(el.id)) : BASE_ELEMENTS;
  } else if (ownedSet !== null) {
    allowedElements = BASE_ELEMENTS.filter((el) => ownedSet.has(el.id));
  }
  if (rawUseTargetKind === "retired_relic") {
    return {
      useTargetKind: "retired_relic",
      attunedWayId,
      allowedElements,
      effectiveTarget: null,
      useDisabled: true,
      deepensWeakestRoot: false,
    };
  }
  if (rawUseTargetKind === "way") {
    if (attunedWayId !== null) {
      return {
        useTargetKind: "way",
        attunedWayId,
        allowedElements,
        effectiveTarget: null,
        useDisabled: false,
        deepensWeakestRoot: false,
      };
    }
    return {
      useTargetKind: null,
      attunedWayId: null,
      allowedElements,
      effectiveTarget: null,
      useDisabled: false,
      deepensWeakestRoot: false,
    };
  }
  if (rawUseTargetKind === "element") {
    if (tpl === "linh_can_qua" && allowedElements.length === 0) {
      return {
        useTargetKind: "element",
        attunedWayId: null,
        allowedElements,
        effectiveTarget: null,
        useDisabled: false,
        deepensWeakestRoot: true,
      };
    }
    const normalizedTarget = normalizeElementToken(selectedTargetId);
    const valid = allowedElements.some((el) => el.id === normalizedTarget)
      ? normalizedTarget
      : (allowedElements[0]?.id ?? null);
    return {
      useTargetKind: "element",
      attunedWayId: null,
      allowedElements,
      effectiveTarget: valid,
      useDisabled: valid === null,
      deepensWeakestRoot: false,
    };
  }
  return {
    useTargetKind: null,
    attunedWayId: null,
    allowedElements,
    effectiveTarget: null,
    useDisabled: false,
    deepensWeakestRoot: false,
  };
}

/**
 * True when the item has a direct backend `use_item` handler from Inventory (`RC508-P2-31`, `RC15-8B-P1-06`, `W21-08-16`).
 * Excludes breakthrough pills (Tribulation), respec pills (Đạo Đồ), and retired `dao_an` keepsakes.
 */
export function isUsableInventoryItem(item: Pick<ItemCardDto, "kind" | "template_id" | "id">): boolean {
  const k = lowerToken(item.kind);
  if (k !== "pill" && k !== "treasure" && k !== "consumable") return false;
  return classifySpecialInventoryItemHint(item) === null;
}

/** True when `item` is an equipment/artifact kind eligible for equip & focus comparison (`RC8B-P2-09`, `RC15-8B-P1-06`). */
export function isArtifactComparisonKind(item: Pick<ItemCardDto, "kind">): boolean {
  return ARTIFACT_KINDS.has(lowerToken(item.kind));
}

/** Pure zero-JSX equipped comparison finder — returns `null` immediately for non-artifacts (`RC8B-P2-09`). */
export function findEquippedArtifactComparison<
  T extends Pick<ItemCardDto, "equipped" | "kind" | "equipped_slot" | "template_id">,
>(items: readonly T[], selected: T, inferSlot: (it: T) => string): T | null {
  if (selected.equipped || !isArtifactComparisonKind(selected)) return null;
  const targetSlot = inferSlot(selected);
  return (
    items.find((it) => it.equipped && isArtifactComparisonKind(it) && inferSlot(it) === targetSlot) ??
    items.find((it) => it.equipped && isArtifactComparisonKind(it) && it.kind === selected.kind) ??
    null
  );
}

/** Pure page-offset calculator for paginated inventory fetching (`RC608-P2-28`). */
export function computeInventoryExtraOffsets(total: number, pageSize: number): readonly number[] {
  const safeSize = Math.max(1, Math.trunc(pageSize));
  if (total <= safeSize) return [];
  const offsets: number[] = [];
  for (let off = safeSize; off < total; off += safeSize) {
    offsets.push(off);
  }
  return offsets;
}

const STACKABLE_FUNGIBLE_KINDS: ReadonlySet<string> = new Set([
  "herb",
  "material",
  "ore",
  "spirit_ore",
  "mineral",
  "beast_core",
  "beast_material",
  "beast_mat",
  "core",
  "ingredient",
]);

export interface StackedInventoryEntry {
  readonly item: ItemCardDto;
  readonly stackCount: number;
  readonly totalQty: number;
}

/** Counts owned pills and herbs together for the Inventory `Pills & Herbs` KPI (`RC17-8B-04`). */
export function countPillsAndHerbs(
  items: readonly Pick<ItemCardDto, "kind" | "qty" | "lost">[],
  serverPillCount: number,
): number {
  let pills = 0;
  let herbs = 0;
  for (const it of items) {
    if (it.lost === true) continue;
    const k = lowerToken(it.kind);
    const q = Math.max(1, Math.round(it.qty || 1));
    if (k === "pill") pills += q;
    else if (k === "herb") herbs += q;
  }
  return Math.max(serverPillCount, pills) + herbs;
}

/** Collapses identical unequipped fungible herbs/materials into single stacked rows (`RC17-8B-04`). */
export function stackFungibleInventoryItems(items: readonly ItemCardDto[]): readonly StackedInventoryEntry[] {
  const out: StackedInventoryEntry[] = [];
  const indexByKey = new Map<string, number>();
  for (const item of items) {
    const k = lowerToken(item.kind);
    const canStack =
      STACKABLE_FUNGIBLE_KINDS.has(k) &&
      !item.equipped &&
      !item.reserved &&
      !item.consigned &&
      item.lost !== true &&
      item.planted !== true &&
      item.is_non_fungible !== true;
    if (!canStack) {
      out.push({ item, stackCount: 1, totalQty: Math.max(1, Math.round(item.qty || 1)) });
      continue;
    }
    const sig = [
      (item.template_id ?? item.name).trim().toLowerCase(),
      k,
      lowerToken(item.element),
      item.rarity,
      item.grade,
      item.bound ? "1" : "0",
    ].join("|");
    const existingIdx = indexByKey.get(sig);
    const itemQty = Math.max(1, Math.round(item.qty || 1));
    if (existingIdx === undefined) {
      indexByKey.set(sig, out.length);
      out.push({ item, stackCount: 1, totalQty: itemQty });
    } else {
      const prev = out[existingIdx]!;
      out[existingIdx] = {
        item: prev.item,
        stackCount: prev.stackCount + 1,
        totalQty: prev.totalQty + itemQty,
      };
    }
  }
  return out;
}
