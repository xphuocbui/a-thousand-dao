/**
 * Succession choice state (`T-022`): one path at a time (an heir or a rebirth), with every per-path
 * spend and pin cleared when the path or the life changes, and the `succeed_life` command built from it.
 */

import type { Command } from "@ttd/bridge-types";
import { HEIRLOOM_CAP } from "./succession_estate.js";
import type { CustomElementId, CustomThienPhuId, RebirthBirthMode } from "./succession_logic.js";

export type RebirthSelectionKind = "none" | "rebirth_origin" | "rebirth_lineage_sect" | "rebirth_lineage_clan";

export interface RebirthConfigState {
  readonly name: string;
  readonly gender: "male" | "female";
  readonly birthMode: RebirthBirthMode;
  readonly selectionKind: RebirthSelectionKind;
  readonly originId: string;
  readonly stats: Readonly<Record<CustomThienPhuId, number>>;
  readonly purities: Readonly<Partial<Record<CustomElementId, number>>>;
  readonly variants: readonly string[];
}

export function createInitialRebirthConfig(): RebirthConfigState {
  return {
    name: "",
    gender: "male",
    birthMode: "thien_dinh",
    selectionKind: "none",
    originId: "tan_tu",
    stats: { ngo_tinh: 50, can_cot: 50, than_hon: 50, khi_van: 50, dao_tam: 50, mi_luc: 50 },
    purities: { kim: 60, moc: 60 },
    variants: [],
  };
}

export type SuccessionArmedAction =
  | "succeed"
  | "default_heir"
  | "retire"
  | "end_playthrough"
  | "detach"
  | "sandbox";

export interface SuccessionSelection {
  /** Life these choices belong to (`person_id` plus living or dead). */
  readonly lifeKey: string | null;
  /** Chosen heir; `null` means the first eligible heir. */
  readonly heirId: string | null;
  readonly rebirth: RebirthConfigState;
  readonly inheritAbode: boolean;
  readonly reattuneAbode: boolean;
  readonly priorityItemIds: readonly string[];
  readonly extraPerks: number;
  readonly armedAction: SuccessionArmedAction | null;
}

export function createInitialSelection(lifeKey: string | null = null): SuccessionSelection {
  return {
    lifeKey,
    heirId: null,
    rebirth: createInitialRebirthConfig(),
    inheritAbode: true,
    reattuneAbode: false,
    priorityItemIds: [],
    extraPerks: 0,
    armedAction: null,
  };
}

export type SuccessionSelectionAction =
  | { readonly type: "sync_life"; readonly lifeKey: string }
  | { readonly type: "reset" }
  | { readonly type: "select_heir"; readonly heirId: string; readonly currentHeirId: string | null }
  | { readonly type: "toggle_rebirth"; readonly kind: RebirthSelectionKind; readonly originId: string }
  | { readonly type: "edit_rebirth"; readonly config: RebirthConfigState }
  | { readonly type: "set_inherit_abode"; readonly on: boolean }
  | { readonly type: "set_reattune_abode"; readonly on: boolean }
  | { readonly type: "toggle_pin"; readonly itemId: string }
  | { readonly type: "clear_pins" }
  | { readonly type: "prune_pins"; readonly eligibleIds: ReadonlySet<string> }
  | { readonly type: "set_extra_perks"; readonly count: number }
  | { readonly type: "arm"; readonly action: SuccessionArmedAction | null };

/** Choices that only make sense for the path they were made on. */
const PATH_DEFAULTS = {
  inheritAbode: true,
  reattuneAbode: false,
  priorityItemIds: [],
  extraPerks: 0,
  armedAction: null,
} as const;

export function successionSelectionReducer(
  state: SuccessionSelection,
  action: SuccessionSelectionAction,
): SuccessionSelection {
  switch (action.type) {
    case "sync_life":
      return state.lifeKey === action.lifeKey ? state : createInitialSelection(action.lifeKey);
    case "reset":
      return createInitialSelection(state.lifeKey);
    case "select_heir": {
      const samePath = state.rebirth.selectionKind === "none" && action.currentHeirId === action.heirId;
      if (samePath) return { ...state, heirId: action.heirId, armedAction: null };
      return {
        ...state,
        ...PATH_DEFAULTS,
        heirId: action.heirId,
        rebirth: { ...state.rebirth, selectionKind: "none" },
      };
    }
    case "toggle_rebirth": {
      const cur = state.rebirth;
      const off = cur.selectionKind === action.kind && cur.originId === action.originId;
      const selectionKind = off ? "none" : action.kind;
      const rebirth = { ...cur, selectionKind, originId: action.originId };
      // Moving between two origins of the same kind stays on the rebirth path and costs the same.
      return selectionKind === cur.selectionKind
        ? { ...state, rebirth, armedAction: null }
        : { ...state, ...PATH_DEFAULTS, rebirth };
    }
    case "edit_rebirth": {
      const modeChanged = action.config.birthMode !== state.rebirth.birthMode;
      const onRebirth = action.config.selectionKind !== "none";
      return {
        ...state,
        rebirth: action.config,
        extraPerks: modeChanged && onRebirth ? 0 : state.extraPerks,
        armedAction: null,
      };
    }
    case "set_inherit_abode":
      return { ...state, inheritAbode: action.on, reattuneAbode: action.on && state.reattuneAbode, armedAction: null };
    case "set_reattune_abode":
      return { ...state, reattuneAbode: state.inheritAbode && action.on, armedAction: null };
    case "toggle_pin": {
      const pins = state.priorityItemIds;
      if (pins.includes(action.itemId)) {
        return { ...state, priorityItemIds: pins.filter((id) => id !== action.itemId), armedAction: null };
      }
      if (pins.length >= HEIRLOOM_CAP) return state;
      return { ...state, priorityItemIds: [...pins, action.itemId], armedAction: null };
    }
    case "clear_pins":
      return { ...state, priorityItemIds: [], armedAction: null };
    case "prune_pins": {
      const kept = state.priorityItemIds.filter((id) => action.eligibleIds.has(id));
      return kept.length === state.priorityItemIds.length ? state : { ...state, priorityItemIds: kept, armedAction: null };
    }
    case "set_extra_perks":
      return { ...state, extraPerks: Math.max(0, Math.trunc(action.count)), armedAction: null };
    case "arm":
      return { ...state, armedAction: action.action };
  }
}

export type SucceedLifeCommand = Extract<Command, { kind: "succeed_life" }>;

/** Heir continuation; `heirId: null` lets the backend take the eldest eligible heir. */
export function buildHeirCommand(
  heirId: string | null,
  sel: Pick<SuccessionSelection, "inheritAbode" | "reattuneAbode" | "priorityItemIds" | "extraPerks">,
): SucceedLifeCommand {
  return {
    kind: "succeed_life",
    heir_id: heirId,
    inherit_abode: sel.inheritAbode,
    reattune_abode: sel.inheritAbode && sel.reattuneAbode,
    priority_item_ids: sel.priorityItemIds.length > 0 ? [...sel.priorityItemIds] : null,
    extra_perks: sel.extraPerks > 0 ? sel.extraPerks : null,
  };
}

/** Rebirth; the backend passes on no estate, so no abode or heirloom field is sent. */
export function buildRebirthCommand(config: RebirthConfigState, extraPerks: number): SucceedLifeCommand {
  const custom = config.birthMode === "tu_dinh";
  const purities: Record<string, number> = {};
  for (const [id, value] of Object.entries(config.purities)) {
    if (typeof value === "number" && Number.isFinite(value)) purities[id] = value;
  }
  return {
    kind: "succeed_life",
    heir_id: null,
    inherit_abode: null,
    reattune_abode: null,
    priority_item_ids: null,
    extra_perks: !custom && extraPerks > 0 ? extraPerks : null,
    rebirth_name: config.name.trim() || null,
    rebirth_gender: config.gender,
    rebirth_birth_mode: config.birthMode,
    rebirth_origin_id: config.originId.trim() || null,
    rebirth_custom_talents: custom ? { ...config.stats } : null,
    rebirth_custom_purities: custom ? purities : null,
    rebirth_custom_variants: custom ? [...config.variants] : null,
  };
}
