/**
 * Split revision model shared by `useView` (shell) and `useWindowQuery` (panels).
 *
 * The host answers a view from up to three independent stores: the simulation, the `FrontendBlock`
 * (map lens, pins, observer preferences) and the player settings. Each store has its own revision, so
 * dragging a volume slider or toggling a pin never refetches simulation views (`RC24-048`).
 */

import type { Command, ViewReq } from "@ttd/bridge-types";

/** One independently versioned host store. */
export type RevisionScope = "sim" | "frontend" | "settings";

/** What a completed mutation touched; `all` = anything may have changed (reconnect, data load). */
export type RevisionBump = RevisionScope | "all";

/** Current `(simRev, frontendRev, settingsRev)` triple. */
export interface RevisionVector {
  readonly sim: number;
  readonly frontend: number;
  readonly settings: number;
}

export const INITIAL_REVISIONS: RevisionVector = { sim: 0, frontend: 0, settings: 0 };

const SIM_DEPS: readonly RevisionScope[] = ["sim"];
const SETTINGS_DEPS: readonly RevisionScope[] = ["settings"];
// Sim commands may rewrite the frontend block too (rebirth clears focus baselines), hence both.
const FRONTEND_DEPS: readonly RevisionScope[] = ["sim", "frontend"];

/** Every scope: the conservative default when a caller does not know what its view reads. */
export const ALL_REVISION_DEPS: readonly RevisionScope[] = ["sim", "frontend", "settings"];

/** Returns the next vector after a mutation in `scope`. */
export function advanceRevisions(current: RevisionVector, scope: RevisionBump): RevisionVector {
  if (scope === "all") {
    return { sim: current.sim + 1, frontend: current.frontend + 1, settings: current.settings + 1 };
  }
  return { ...current, [scope]: current[scope] + 1 };
}

/** True when a view reading `deps` may answer differently after a mutation in `scope`. */
export function isAffectedByBump(deps: readonly RevisionScope[], scope: RevisionBump): boolean {
  return scope === "all" || deps.includes(scope);
}

/** Stable cache-key fragment covering only the revisions a view depends on (e.g. `sim3.frontend1`). */
export function revisionKeyFor(vector: RevisionVector, deps: readonly RevisionScope[]): string {
  return deps.map((scope) => `${scope}${vector[scope]}`).join(".");
}

/**
 * Host stores read by each view (`v2/crates/sim-session/src/host_dispatch.rs`): only `settings`,
 * `frontend_state`, `world_summary` and `map_snapshot` read anything besides the simulation.
 */
export function viewRevisionDeps(viewKind: ViewReq["kind"]): readonly RevisionScope[] {
  switch (viewKind) {
    case "settings":
      return SETTINGS_DEPS;
    case "frontend_state":
    case "world_summary":
    case "map_snapshot":
      return FRONTEND_DEPS;
    default:
      return SIM_DEPS;
  }
}

/** Store mutated by a successful command. */
export function commandRevisionScope(commandKind: Command["kind"]): RevisionScope {
  switch (commandKind) {
    case "update_settings":
      return "settings";
    case "update_frontend":
    case "set_frontend_block":
      return "frontend";
    default:
      return "sim";
  }
}

/** Single cache-key grammar for shell and panel views: `revisions::locale::view`. */
export function makeViewCacheKey(revisionKey: string, locale: string, viewKey: string): string {
  return `${revisionKey}::${locale}::${viewKey}`;
}

// Prefixes resolved purely from game data (`resolve_static_tooltip`); `item:` is absent because owned items resolve live.
const STATIC_TOOLTIP_PREFIXES = [
  "glossary:", "stat:", "effect:", "art:", "way:", "realm:", "trait:", "formation:", "dao_node:",
] as const;

/** True for tooltips built from static game data, which stay valid until the world is reset. */
export function isStaticTooltipKey(key: string): boolean {
  const clean = key.trim();
  return STATIC_TOOLTIP_PREFIXES.some((prefix) => clean.startsWith(prefix));
}
