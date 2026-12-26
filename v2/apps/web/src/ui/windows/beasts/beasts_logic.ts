/**
 * Pure zero-JSX Spirit Beasts & Insect Colonies logic
 * (`RC608-P1-21`, `P1-22`, `P1-31`, `P2-24`, `RC8B-P1-01`, `RC8B-P1-05`).
 */

import type { Command, InsectColonyDto, ItemCardDto } from "@ttd/bridge-types";
import { nfc } from "../../../l10n/text_norm.js";

/** Maximum character length for a renamed beast (`RC15-8B-P1-02`). */
export const BEAST_RENAME_MAX_CHARS = 40;

/** Canonical 6 insect colony modes matching Rust `VALID_COLONY_MODES` (`IC-X05`, `RC608-P2-24`). */
export const COLONY_MODES = ["breed", "maintain", "dormant", "harvest", "guard", "combat"] as const;

const FEEDABLE_ITEM_KINDS: ReadonlySet<string> = new Set([
  "material",
  "beast_material",
  "herb",
]);

const FORBIDDEN_FEED_TEMPLATE = "linh_thach_khoang";

/** Pure filter helper for hatchable beast eggs / insect broods (`RC608-P1-31`). */
export function filterHatchableItems(
  items: readonly ItemCardDto[],
  kindToken: "egg" | "brood",
): readonly ItemCardDto[] {
  return items.filter(
    (it) =>
      !it.bound &&
      !it.reserved &&
      !it.consigned &&
      it.kind.toLowerCase().includes(kindToken),
  );
}

/**
 * Pure filter helper for beast feed items matching Rust `beasts_colonies_ops.rs:204-229`
 * (`RC8B-P1-01`, `RC15-8B-P1-02`, `IC-W15-M4-06`).
 * Trusts authoritative `feedItemIds` from Rust (never falls back to unfiltered inventory
 * when empty), accepts only `"material"`, `"beast_material"`, and `"herb"`, and rejects
 * bound/reserved/consigned/zero-qty items and raw spirit stone ore.
 */
export function filterBeastFeedCoreIds(
  feedItemIds: readonly string[],
  itemKindById: ReadonlyMap<string, string>,
  items?: readonly (Pick<ItemCardDto, "id" | "kind" | "template_id" | "qty" | "reserved" | "consigned"> & {
    readonly bound?: boolean;
  })[],
): readonly string[] {
  if (feedItemIds.length === 0) return [];
  const itemById =
    items !== undefined
      ? new Map(items.map((it) => [it.id, it]))
      : null;

  const isEligible = (fid: string): boolean => {
    const rawKind = itemKindById.get(fid) ?? itemById?.get(fid)?.kind;
    if (rawKind === undefined) return false;
    const kind = rawKind.trim().toLowerCase();
    if (!FEEDABLE_ITEM_KINDS.has(kind)) return false;
    const card = itemById?.get(fid);
    if (card !== undefined) {
      if (card.qty <= 0 || Boolean(card.bound) || card.reserved || card.consigned) return false;
      if ((card.template_id ?? "").trim().toLowerCase() === FORBIDDEN_FEED_TEMPLATE) return false;
    }
    return true;
  };

  return feedItemIds.filter(isEligible);
}

/** Filters inventory items eligible as real advancement/evolution materials (`RC8B-P1-05`, `RC15-8B-P1-02`). */
export function filterCompanionAdvanceMaterials<
  T extends Pick<ItemCardDto, "id" | "name" | "kind" | "template_id" | "qty" | "reserved" | "consigned"> & {
    readonly bound?: boolean;
  },
>(items: readonly T[]): readonly T[] {
  return items.filter((it) => {
    if (it.qty <= 0 || Boolean(it.bound) || it.reserved || it.consigned) return false;
    const kind = it.kind.trim().toLowerCase();
    if (kind !== "material" && kind !== "beast_material" && kind !== "herb") return false;
    if ((it.template_id ?? "").trim().toLowerCase() === FORBIDDEN_FEED_TEMPLATE) return false;
    return true;
  });
}

/** Expands per-item stack counts (`Record<id, qty>`) into repeated `material_ids` entries (`RC15-8B-P1-02`). */
export function expandMaterialCounts(counts: Readonly<Record<string, number>>): readonly string[] {
  const out: string[] = [];
  for (const [id, rawCount] of Object.entries(counts)) {
    const cleanId = id.trim();
    const qty = Math.max(0, Math.floor(rawCount));
    if (cleanId.length === 0 || qty <= 0) continue;
    for (let i = 0; i < qty; i += 1) {
      out.push(cleanId);
    }
  }
  return out;
}

/** Prunes stale IDs and clamps stack selection counts against current inventory quantities (`RC15-8B-P1-02`). */
export function reconcileMaterialCounts(
  prev: Readonly<Record<string, number>>,
  available: readonly Pick<ItemCardDto, "id" | "qty">[],
): Readonly<Record<string, number>> {
  const maxById = new Map<string, number>();
  for (const it of available) {
    maxById.set(it.id, Math.max(0, Math.floor(it.qty)));
  }
  let changed = false;
  const next: Record<string, number> = {};
  for (const [id, count] of Object.entries(prev)) {
    const maxQty = maxById.get(id) ?? 0;
    const clamped = Math.max(0, Math.min(maxQty, Math.floor(count)));
    if (clamped > 0) {
      next[id] = clamped;
    }
    if (clamped !== count) {
      changed = true;
    }
  }
  return changed ? next : prev;
}

/** Normalizes a beast rename input with NFC and 40-code-point cap (`RC15-8B-P1-02`). */
export function normalizeBeastRename(raw: string): string {
  const normalized = nfc(raw).trim();
  const chars = Array.from(normalized);
  return chars.length > BEAST_RENAME_MAX_CHARS
    ? chars.slice(0, BEAST_RENAME_MAX_CHARS).join("")
    : normalized;
}

/** Builds a validated `advance_beast` or `evolve_swarm` command carrying selected `material_ids` (`RC8B-P1-05`). */
export function buildCompanionAdvanceCommand(
  op: "advance_beast" | "evolve_swarm",
  entityId: string,
  materialIds: readonly string[],
): Extract<Command, { readonly kind: "beast_colony_op" }> | null {
  const cleanIds = materialIds.map((id) => id.trim()).filter((id) => id.length > 0);
  if (cleanIds.length === 0) return null;
  return {
    kind: "beast_colony_op",
    op,
    entity_id: entityId,
    target_id: null,
    value_i32: null,
    value_bool: null,
    material_ids: cleanIds,
  };
}

/** Resolves the deploy/wake action payload for a colony (`RC608-P1-21`). */
export function buildColonyDeployAction(col: Pick<InsectColonyDto, "colony_id" | "mode" | "deployed" | "population">): {
  readonly op: string;
  readonly colonyId: string;
  readonly targetId: string | null;
  readonly valueI32: number | null;
  readonly valueBool: boolean | null;
} {
  const isDormant = col.mode.toLowerCase() === "dormant";
  if (isDormant && !col.deployed) {
    return {
      op: "set_colony_mode",
      colonyId: col.colony_id,
      targetId: "combat",
      valueI32: null,
      valueBool: null,
    };
  }
  return {
    op: "set_colony_deploy",
    colonyId: col.colony_id,
    targetId: null,
    valueI32: col.deployed ? 0 : Math.max(1, col.population),
    valueBool: !col.deployed,
  };
}

/** Formats optional colony realm suffix — strictly omits realm when `realm_index === null` (`RC608-P1-22`). */
export function formatColonyRealmSuffix(
  realmIndex: number | null,
  formatRealmFn: (idx: number) => string,
): string {
  return realmIndex !== null ? ` · ${formatRealmFn(realmIndex)}` : "";
}
