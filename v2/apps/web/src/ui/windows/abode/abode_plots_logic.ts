/**
 * Pure Spirit Field plot replant, Plant Plan, and opt-in Auto-Harvest & Replant Batching
 * helpers imported ONLY by `AbodePlotsSection.tsx` and unit tests (`T-047`).
 *
 * Keeps zero overlap with Opus `T-046` (`AbodeHeroSection`, `AbodeWorksSection`, `abode_helpers.ts`, `route.tsx`).
 */

import type { AbodePlotDto, Command } from "@ttd/bridge-types";

/**
 * Resolves the herb ID to re-sow on a single harvested plot (`T-047`).
 * Always returns the plot's own `herb_id` (never the unrelated seed dropdown value).
 */
export function resolvePlotReplantHerbId(
  plot: Pick<AbodePlotDto, "herb_id">,
): string | null {
  const raw = plot.herb_id?.trim() ?? "";
  return raw.length > 0 ? raw : null;
}

/** Builds the `harvest_and_replant` command targeting the plot's own `herb_id` (`T-047`). */
export function buildPlotReplantCommand(
  placeId: string | null,
  plot: Pick<AbodePlotDto, "plot_index" | "herb_id">,
): Extract<Command, { kind: "abode_op" }> {
  return {
    kind: "abode_op",
    op: "harvest_and_replant",
    place_id: placeId,
    work_id: null,
    herb_id: resolvePlotReplantHerbId(plot),
    plot_index: plot.plot_index,
    seasons: null,
  };
}

/**
 * Resolves the effective Plant Plan target ID (`T-047`, `RC-W5B4A-01`).
 * Before explicit dropdown interaction, prefers the server's persisted `active_plant_plan`
 * so `abode/route.tsx`'s default `recipeIds[0]` fallback never shadows a saved plan.
 * Once the user explicitly picks a recipe (`recipeExplicitlySelected === true`), prefers `activeRecipe`.
 */
export function resolveEffectivePlantPlanId(
  activeRecipe: string,
  savedPlantPlan: string | null | undefined,
  activeHerb: string,
  recipeExplicitlySelected = false,
): string {
  const rec = activeRecipe.trim();
  const saved = (savedPlantPlan ?? "").trim();
  if (recipeExplicitlySelected) {
    if (rec.length > 0) return rec;
    if (saved.length > 0) return saved;
    return activeHerb.trim();
  }
  if (saved.length > 0) return saved;
  if (rec.length > 0) return rec;
  return activeHerb.trim();
}

/**
 * Resolves the plan ID used by `Re-sow Plan` and `Retreat Until Ripe` (`RC-W5B4A-01`).
 * Always respects the persisted server `active_plant_plan` over an unapplied dropdown preview.
 */
export function resolveReSowPlantPlanId(
  savedPlantPlan: string | null | undefined,
  activeRecipe: string,
  activeHerb: string,
): string {
  const saved = (savedPlantPlan ?? "").trim();
  if (saved.length > 0) return saved;
  const rec = activeRecipe.trim();
  if (rec.length > 0) return rec;
  return activeHerb.trim();
}

/**
 * Builds `<select>` options for the Plant Plan picker, prepending `savedPlantPlan` when the
 * persisted server plan is a recipe/herb absent from `recipeIds` (`RC-W5B4A-01`).
 */
export function buildAbodePlanSelectOptions(
  recipeIds: readonly string[],
  savedPlantPlan: string | null | undefined,
): readonly string[] {
  const saved = (savedPlantPlan ?? "").trim();
  if (saved.length > 0 && !recipeIds.includes(saved)) {
    return [saved, ...recipeIds];
  }
  return recipeIds;
}

/** Builds the `apply_plant_plan` command (`T-047`) to sow/re-sow fallow plots from the plan. */
export function buildApplyPlantPlanCommand(
  placeId: string | null,
  planId: string,
): Extract<Command, { kind: "abode_op" }> {
  const trimmed = planId.trim();
  return {
    kind: "abode_op",
    op: "apply_plant_plan",
    place_id: placeId,
    work_id: trimmed.length > 0 ? trimmed : null,
    herb_id: null,
    plot_index: null,
    seasons: null,
  };
}

/** Builds the opt-in `set_auto_harvest_replant` command (`T-047`). */
export function buildToggleAutoHarvestReplantCommand(
  placeId: string | null,
  nextEnabled: boolean,
): Extract<Command, { kind: "abode_op" }> {
  return {
    kind: "abode_op",
    op: "set_auto_harvest_replant",
    place_id: placeId,
    work_id: nextEnabled ? "true" : "false",
    herb_id: null,
    plot_index: null,
    seasons: null,
  };
}

/**
 * Resolves `target_id` for `retreat_until_ripe` (`T-047`): when opt-in Auto-Harvest & Replant
 * batching is enabled and an active plan exists, passes that plan so the server batches ripe harvests
 * and immediately re-sows fallow plots during multi-season retreats.
 */
export function resolveRetreatUntilRipeTargetId(params: {
  readonly nearestUnripeHerbId: string | null;
  readonly effectivePlanId: string;
  readonly autoHarvestReplant: boolean;
  readonly activeHerb: string;
}): string {
  if (params.autoHarvestReplant && params.effectivePlanId.length > 0) {
    return params.effectivePlanId;
  }
  return params.nearestUnripeHerbId ?? (params.effectivePlanId || params.activeHerb);
}
