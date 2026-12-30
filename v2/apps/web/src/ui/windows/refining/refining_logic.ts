/**
 * Pure zero-JSX Refining & Phù Bảo sealing logic
 * (`RC608-P1-24`, `RC608-P2-26`, `RC8B-P1-02`, `RC8B-P1-03`, `RC8B-P3-02`, `IC-W14-M3-04`, `IC-W14-M4-03`).
 */

import type { Command, TalismanItemDto } from "@ttd/bridge-types";

/** Formats 1-based `RefiningRecipeDto.tier` (`1..=5`) into `T1..T5` (`IC-X05`, `RC608-P2-26`). */
export function formatRefiningRecipeTier(oneBasedTier: number): string {
  return `T${Math.max(1, Math.min(5, Math.trunc(oneBasedTier)))}`;
}

/** Returns valid 1-based tiers for a multi-season kiln job (`RC8B-P1-03`, `IC-W14-M3-04`). */
export function getAllowedMultiJobTiers(jobKind: string): readonly number[] {
  const clean = jobKind.trim().toLowerCase();
  if (clean === "seal_phu_bao") return [3, 4, 5];
  return [1, 2, 3, 4, 5];
}

/** Clamps a 1-based multi-job tier into the legal range for `jobKind` (`3..=5` for `seal_phu_bao`). */
export function clampMultiJobTier(jobKind: string, tier: number): number {
  const allowed = getAllowedMultiJobTiers(jobKind);
  const minT = allowed[0] ?? 1;
  const maxT = allowed[allowed.length - 1] ?? 5;
  const n = Number.isFinite(tier) ? Math.trunc(tier) : minT;
  return Math.max(minT, Math.min(maxT, n));
}

/**
 * Returns minimum 1-based forge tier (`T1..T5`) required for a named blueprint grade
 * (`[0, 0, 1, 2]` zero-based -> Grade 2 requires `T2+`, Grade 3 requires `T3+`).
 */
export function blueprintMinDisplayTier(grade: number): number {
  const g = Math.max(0, Math.trunc(grade));
  if (g >= 4) return 4;
  if (g === 3) return 3;
  if (g === 2) return 2;
  return 1;
}

/**
 * Filters owned talismans eligible for Phù Bảo sealing (`RC8B-P1-02`, `RC16-8B-P1-06`).
 * Accepts real combat talisman `use_kind` values (`"combat_art"`, `"evade"`) with `qty > 0`
 * and strictly rejects empty `""`, unmapped `"combat"`, `"prep_offense"`, `"prep_defense"`,
 * `"breakthrough"`, and `"utility"`.
 */
export function filterSealableCombatTalismans(
  talismans: readonly TalismanItemDto[],
): readonly TalismanItemDto[] {
  return talismans.filter((t) => {
    if (
      t.is_phu_bao ||
      t.reserved ||
      t.consigned ||
      t.charges <= 0 ||
      (typeof t.qty === "number" && t.qty <= 0)
    ) {
      return false;
    }
    const useKind = (t.use_kind ?? "").trim().toLowerCase();
    return useKind === "combat_art" || useKind === "evade";
  });
}

/**
 * Builds the command for a kiln multi-step op, clamping `tier` to 1-based `3..=5` for `seal_phu_bao`,
 * forwarding `extra_key` & `material_ids`, and routing `multi_end` on active seal jobs to
 * `talisman_op: cancel_sealing_job` (`RC8B-P1-02`, `RC8B-P1-03`, `IC-W14-M4-03`).
 */
export function buildRefiningMultiCommand(params: {
  readonly op: "multi_begin" | "multi_step" | "multi_continue" | "multi_end";
  readonly activeJob: string | null;
  readonly jobKind: string;
  readonly selectedTalismanId: string;
  readonly selectedTier: number;
  readonly selectedMaterials: readonly string[];
  readonly sealArtKey?: string | null;
}): Command {
  const { op, activeJob, jobKind, selectedTalismanId, selectedTier, selectedMaterials, sealArtKey } = params;
  const isActiveSealJob =
    activeJob !== null &&
    (activeJob.toLowerCase().includes("seal") || activeJob.toLowerCase().includes("phu_bao"));
  if (op === "multi_end" && isActiveSealJob) {
    return {
      kind: "talisman_op",
      op: "cancel_sealing_job",
      pattern_id: activeJob,
      item_id: null,
      slot_index: null,
      flag: null,
    };
  }
  const cleanExtra = (sealArtKey ?? "").trim();
  const effectiveTier = op === "multi_begin" ? clampMultiJobTier(jobKind, selectedTier) : selectedTier;
  return {
    kind: "refining_op",
    op,
    item_id: op === "multi_begin" && selectedTalismanId.length > 0 ? selectedTalismanId : null,
    recipe_id: op === "multi_begin" ? jobKind : null,
    tier: effectiveTier,
    material_ids: [...selectedMaterials],
    extra_key: op === "multi_begin" && cleanExtra.length > 0 ? cleanExtra : null,
  };
}

/** Builds an artifact upgrade/reattune `refining_op` clamping `tier` to `1..=5` and sending `extra_key: null` for `reattune_masterwork_art` (`RC8B-P3-02`, `IC-W14-M4-03`). */
export function buildRefiningItemOpCommand(params: {
  readonly op:
    | "commission_tier_raise"
    | "temper_affixes"
    | "elevate_grade"
    | "reattune_masterwork_art"
    | "attune_natal";
  readonly itemId: string;
  readonly zeroBasedTier: number;
  readonly selectedMaterials: readonly string[];
}): Extract<Command, { readonly kind: "refining_op" }> {
  const displayTier = Math.max(1, Math.min(5, Math.trunc(params.zeroBasedTier) + 1));
  const targetTier =
    params.op === "commission_tier_raise"
      ? Math.min(5, displayTier + 1)
      : displayTier;
  return {
    kind: "refining_op",
    op: params.op,
    item_id: params.itemId,
    recipe_id: null,
    tier: targetTier,
    material_ids: [...params.selectedMaterials],
    extra_key: null,
  };
}
