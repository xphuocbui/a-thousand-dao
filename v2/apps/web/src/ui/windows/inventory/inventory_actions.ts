/**
 * Command dispatcher for all Inventory item verbs split from `route.tsx` (`<= 550` LOC).
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  dispatchWindowCommand,
  navigateToWindow,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { resolveSlotTalismanRecipeId } from "./inventory_helpers.js";
import { resolveInventoryEquippedAction } from "./inventory_logic.js";
import type { InventoryActionKind } from "./InventoryDetailPane.js";

/** Dispatches an Inventory item verb or performs a cross-window navigation. Returns `null` when navigation handled the verb. */
export async function executeInventoryItemAction(
  item: ItemCardDto,
  action: InventoryActionKind,
  targetId: string | null | undefined,
  localMarketId: string | null,
  lang: UiLang,
): Promise<WindowCommandResult | null> {
  if (action === "upgrade_temper") {
    navigateToWindow("refining", item.id, "upgrade");
    playUiCue("tab_switch");
    return null;
  }
  if (action === "open_workshop") {
    navigateToWindow(targetId === "refining" ? "refining" : "talismans", item.id);
    playUiCue("tab_switch");
    return null;
  }
  if (action === "equip") {
    return dispatchWindowCommand({ kind: "equip_item", item_id: item.id, slot: targetId ?? item.equipped_slot });
  }
  if (action === "equip_extra") {
    return dispatchWindowCommand({ kind: "equip_item", item_id: item.id, slot: "extra" });
  }
  if (action === "unequip") {
    const eqMode = resolveInventoryEquippedAction(item);
    if (eqMode === "manage_manual") {
      navigateToWindow("character", "", "equipment");
      playUiCue("tab_switch");
      return null;
    }
    return eqMode === "unslot_talisman"
      ? dispatchWindowCommand({ kind: "talisman_op", op: "unslot_talisman", pattern_id: null, item_id: item.id, slot_index: null, flag: null })
      : dispatchWindowCommand({ kind: "unequip_item", slot: item.id });
  }
  if (action === "learn_manual") {
    return dispatchWindowCommand({ kind: "learn_manual", item_id: item.id });
  }
  if (action === "slot_talisman") {
    return dispatchWindowCommand({ kind: "craft_action", action: "slot_talisman", recipe_id: resolveSlotTalismanRecipeId(item), qty: 1, target_item_id: item.id });
  }
  if (action === "unslot_talisman") {
    return dispatchWindowCommand({ kind: "talisman_op", op: "unslot_talisman", pattern_id: null, item_id: item.id, slot_index: null, flag: null });
  }
  if (action === "attune_natal") {
    return dispatchWindowCommand({ kind: "refining_op", op: "attune_natal", item_id: item.id, recipe_id: null, tier: null, material_ids: [], extra_key: null });
  }
  if (action === "learn_blueprint") {
    return dispatchWindowCommand({ kind: "refining_op", op: "learn_blueprint", item_id: item.id, recipe_id: item.template_id, tier: null, material_ids: [], extra_key: null });
  }
  if (action === "learn_talisman_pattern") {
    return dispatchWindowCommand({ kind: "talisman_op", op: "learn_talisman_pattern", pattern_id: item.template_id, item_id: item.id, slot_index: null, flag: null });
  }
  if (action === "hatch_beast") {
    return dispatchWindowCommand({ kind: "beast_colony_op", op: "hatch_beast", entity_id: item.id, target_id: null, value_i32: null, value_bool: null, material_ids: [] });
  }
  if (action === "hatch_insect") {
    return dispatchWindowCommand({ kind: "beast_colony_op", op: "hatch_insect", entity_id: item.id, target_id: null, value_i32: null, value_bool: null, material_ids: [] });
  }
  if (action === "pawn") {
    if (localMarketId === null) {
      return {
        ok: false,
        message: uiText(lang, "Travel to a settlement with a market to pawn items.", "Hãy tới địa điểm có phường thị để cầm đồ.", "请前往有坊市之地典当物品。"),
        errorCode: "no_market",
      };
    }
    return dispatchWindowCommand({ kind: "pawn_item", market_id: localMarketId, item_id: item.id });
  }
  if (action === "discard_bound") {
    return dispatchWindowCommand({ kind: "discard_bound_artifact", item_id: item.id });
  }
  return dispatchWindowCommand({ kind: "use_item", item_id: item.id, target_id: targetId ?? null });
}
