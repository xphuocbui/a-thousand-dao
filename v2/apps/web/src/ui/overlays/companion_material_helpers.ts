/**
 * Pure multi-item beast advancement / swarm evolution helpers for `CompanionMaterialPicker.tsx`
 * aligned with Rust `sim-session/src/actions/beasts_colonies_ops.rs` (`collect_companion_materials`).
 */

import type { ItemCardDto } from "@ttd/bridge-types";

export const FORBIDDEN_COMPANION_MATERIAL_ID = "linh_thach_khoang";

export type CompanionMaterialItem = ItemCardDto;

export type CompanionMaterialIneligibleReason =
  | "invalid_kind"
  | "forbidden_material"
  | "planted_herb"
  | "unavailable"
  | "low_rarity"
  | "element_mismatch"
  | "diet_mismatch";

export interface MaterialContribution {
  readonly id: string;
  readonly qty: number;
}

export interface CompanionMaterialConfig {
  readonly mode?: "item" | "material" | "companion" | "advance_beast" | "evolve_swarm";
  readonly title?: string;
  readonly initialCategory?: string;
  readonly targetKind?: "beast" | "colony";
  readonly targetId?: string;
  readonly targetName?: string;
  readonly realmFrom?: string;
  readonly realmTo?: string;
  readonly requiredCredits?: number;
  readonly fuelCostLt?: number;
  readonly minRarity?: number;
  readonly requiresCatalyst?: boolean;
  readonly allowedElements?: readonly string[];
  readonly dietMaterials?: readonly string[];
  readonly dietHerbElements?: readonly string[];
  readonly onSelect?: (selectedId: string, label: string) => void;
  readonly onCommitMulti?: (selection: readonly MaterialContribution[]) => void;
}

function itemTemplateKey(item: Pick<ItemCardDto, "id" | "template_id">): string {
  const tpl = (item.template_id ?? "").trim();
  return tpl.length > 0 ? tpl : item.id.trim();
}

/**
 * Computes Rust-aligned unit credit value (`material.base_value` / `herb_value_gd`,
 * falling back to `item.value_lt`, minimum `1`). Never fabricates rarity bonuses.
 */
export function computeItemUnitCredit(
  item: Pick<CompanionMaterialItem, "value_lt" | "base_value" | "herb_value">,
): number {
  const raw =
    typeof item.base_value === "number" && Number.isFinite(item.base_value)
      ? item.base_value
      : typeof item.herb_value === "number" && Number.isFinite(item.herb_value)
        ? item.herb_value
        : item.value_lt;
  return Math.max(1, Number.isFinite(raw) ? Math.round(raw) : 1);
}

/**
 * Strict Rust `is_beast_catalyst` parity (`beasts_colonies_ops.rs:94-101`):
 * rejects `linh_thach_khoang` and accepts only `resource_kind == "beast"` or
 * template prefixes `yeu_dan` / `yeu_hon` / `yeu_cot`.
 */
export function isBeastCatalystItem(
  item: Pick<CompanionMaterialItem, "id" | "template_id" | "resource_kind">,
): boolean {
  const tpl = itemTemplateKey(item).toLowerCase();
  if (tpl === FORBIDDEN_COMPANION_MATERIAL_ID) return false;
  if (item.resource_kind === "beast") return true;
  return (
    tpl.startsWith("yeu_dan") ||
    tpl.startsWith("yeu_hon") ||
    tpl.startsWith("yeu_cot")
  );
}

/** Evaluates Rust `collect_companion_materials` eligibility for a single inventory item. */
export function checkCompanionMaterialEligibility(
  item: CompanionMaterialItem,
  opts: {
    readonly targetKind: "beast" | "colony";
    readonly minRarity: number;
    readonly allowedElements?: readonly string[];
    readonly dietMaterials?: readonly string[];
    readonly dietHerbElements?: readonly string[];
  },
): { readonly eligible: boolean; readonly reason: CompanionMaterialIneligibleReason | null } {
  if (item.equipped || item.reserved || item.consigned || item.lost || item.qty <= 0) {
    return { eligible: false, reason: "unavailable" };
  }
  const kind = item.kind.trim().toLowerCase();
  const tpl = itemTemplateKey(item).toLowerCase();
  if (kind === "material" || kind === "beast_material") {
    if (tpl === FORBIDDEN_COMPANION_MATERIAL_ID) {
      return { eligible: false, reason: "forbidden_material" };
    }
    if (opts.targetKind === "beast") {
      if (!isBeastCatalystItem(item) && opts.allowedElements !== undefined && opts.allowedElements.length > 0) {
        const el = (item.element ?? "").trim().toLowerCase();
        if (el.length === 0 || !opts.allowedElements.some((a) => a.toLowerCase() === el)) {
          return { eligible: false, reason: "element_mismatch" };
        }
      }
    } else if (opts.dietMaterials !== undefined && opts.dietMaterials.length > 0) {
      if (!opts.dietMaterials.some((m) => m.toLowerCase() === tpl)) {
        return { eligible: false, reason: "diet_mismatch" };
      }
    }
  } else if (kind === "herb") {
    if (item.planted) {
      return { eligible: false, reason: "planted_herb" };
    }
    const el = (item.element ?? "").trim().toLowerCase();
    if (opts.targetKind === "beast") {
      if (opts.allowedElements !== undefined && opts.allowedElements.length > 0) {
        if (el.length === 0 || !opts.allowedElements.some((a) => a.toLowerCase() === el)) {
          return { eligible: false, reason: "element_mismatch" };
        }
      }
    } else if (opts.dietHerbElements !== undefined && opts.dietHerbElements.length > 0) {
      if (el.length === 0 || !opts.dietHerbElements.some((d) => d.toLowerCase() === el)) {
        return { eligible: false, reason: "diet_mismatch" };
      }
    }
  } else {
    return { eligible: false, reason: "invalid_kind" };
  }
  if (opts.minRarity > 0 && item.rarity < opts.minRarity) {
    return { eligible: false, reason: "low_rarity" };
  }
  return { eligible: true, reason: null };
}

/** Aggregates multi-item selection credits, per-item eligibility, min-rarity compliance, and catalyst presence. */
export function evaluateCompanionContribution(params: {
  readonly items: readonly CompanionMaterialItem[];
  readonly selection: Readonly<Record<string, number>>;
  readonly requiredCredits: number;
  readonly minRarity: number;
  readonly requiresCatalyst: boolean;
  readonly targetKind?: "beast" | "colony";
  readonly allowedElements?: readonly string[];
  readonly dietMaterials?: readonly string[];
  readonly dietHerbElements?: readonly string[];
}): {
  readonly totalCredits: number;
  readonly progressPct: number;
  readonly selectedCount: number;
  readonly meetsCredits: boolean;
  readonly meetsMinRarity: boolean;
  readonly meetsCatalyst: boolean;
  readonly allSelectedEligible: boolean;
  readonly ready: boolean;
  readonly payload: readonly MaterialContribution[];
} {
  let totalCredits = 0;
  let selectedCount = 0;
  let allMeetMinRarity = true;
  let allSelectedEligible = true;
  let hasCatalyst = false;
  const payload: MaterialContribution[] = [];
  const targetKind = params.targetKind ?? (params.requiresCatalyst ? "beast" : "colony");

  for (const item of params.items) {
    const qty = Math.max(0, Math.min(item.qty, Math.trunc(params.selection[item.id] ?? 0)));
    if (qty <= 0) continue;
    selectedCount += qty;
    const elig = checkCompanionMaterialEligibility(item, {
      targetKind,
      minRarity: params.minRarity,
      ...(params.allowedElements !== undefined ? { allowedElements: params.allowedElements } : {}),
      ...(params.dietMaterials !== undefined ? { dietMaterials: params.dietMaterials } : {}),
      ...(params.dietHerbElements !== undefined ? { dietHerbElements: params.dietHerbElements } : {}),
    });
    if (!elig.eligible) allSelectedEligible = false;
    if (params.minRarity > 0 && item.rarity < params.minRarity) allMeetMinRarity = false;
    totalCredits += computeItemUnitCredit(item) * qty;
    if (isBeastCatalystItem(item)) hasCatalyst = true;
    payload.push({ id: item.id, qty });
  }

  const req = Math.max(1, params.requiredCredits);
  const progressPct = Math.min(100, Math.round((totalCredits / req) * 100));
  const meetsCredits = totalCredits >= req;
  const meetsMinRarity = selectedCount > 0 && (params.minRarity <= 0 || allMeetMinRarity);
  const meetsCatalyst = !params.requiresCatalyst || hasCatalyst;
  return {
    totalCredits,
    progressPct,
    selectedCount,
    meetsCredits,
    meetsMinRarity,
    meetsCatalyst,
    allSelectedEligible,
    ready: selectedCount > 0 && allSelectedEligible && meetsCredits && meetsMinRarity && meetsCatalyst,
    payload,
  };
}
