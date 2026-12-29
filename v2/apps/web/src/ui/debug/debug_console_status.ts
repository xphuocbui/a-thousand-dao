/** Live world/session status shown in the Debug Console header pill (`RC24-075`). */

import type { GodModeStateView, ViewReq, WorldSummaryView } from "@ttd/bridge-types";
import { fetchWindowView } from "../components/window_runtime.js";

export interface ConsoleWorldStatus {
  readonly worldLoaded: boolean;
  readonly observer: boolean;
  readonly sandbox: boolean;
}

export const NO_WORLD_STATUS: ConsoleWorldStatus = { worldLoaded: false, observer: false, sandbox: false };

/** True when a world is running with no embodied player, or while peeking as an observer. */
export function isObserverSummary(summary: Pick<WorldSummaryView, "observer_mode" | "player_id">): boolean {
  return summary.observer_mode || isDetachedSummary(summary);
}

/** True when the world has no embodied player at all, so seasons advance in observer mode. */
export function isDetachedSummary(summary: Pick<WorldSummaryView, "player_id">): boolean {
  return (summary.player_id ?? "").trim().length === 0;
}

/** Reads the live world status from the host; an unreachable or empty host reads as no world. */
export async function fetchConsoleWorldStatus(
  fetchView?: <T>(req: ViewReq) => Promise<T>,
): Promise<ConsoleWorldStatus> {
  const query = fetchView ?? fetchWindowView;
  try {
    const summary = await query<WorldSummaryView & { readonly kind: "world_summary" }>({ kind: "world_summary" });
    if (summary.living_count <= 0) return NO_WORLD_STATUS;
    const god = await query<GodModeStateView & { readonly kind: "god_mode_state" }>({ kind: "god_mode_state" });
    return { worldLoaded: true, observer: isObserverSummary(summary), sandbox: god.sandbox_enabled };
  } catch {
    return NO_WORLD_STATUS;
  }
}

/** Formats the header pill, e.g. `NO WORLD`, `READY`, or `OBSERVER · SANDBOX · FIGHT OPEN`. */
export function formatConsoleStatus(world: ConsoleWorldStatus, fightOpen: boolean): string {
  const parts: string[] = [];
  if (!world.worldLoaded) parts.push("NO WORLD");
  if (world.observer) parts.push("OBSERVER");
  if (world.sandbox) parts.push("SANDBOX");
  if (fightOpen) parts.push("FIGHT OPEN");
  return parts.length > 0 ? parts.join(" · ") : "READY";
}
