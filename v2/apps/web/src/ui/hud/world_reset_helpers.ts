/**
 * World/save-switch cleanup helpers for `use_world_session.ts` (`RC-069`): decides which commands
 * install a different world and drops every module-level cache holding previous-world data.
 */

import { useEffect, type MutableRefObject } from "react";
import type { Command } from "@ttd/bridge-types";
import type { PortGameClient } from "../../client/port_protocol.js";
import { clearViewCache } from "../../client/use_view.js";
import { resetWindowRuntimeState } from "../components/window_runtime.js";
import { makeWireEnvelope, parseWireReply } from "../shell/shared_session.js";
import { clearTooltipItemCardRegistry } from "../tooltip/tooltip_item_card.js";
import type { LiveWorldSaveMeta } from "./web_autosave_helpers.js";
import { clearRegisteredWorldCaches } from "./world_cache_registry.js";

export { registerWorldModuleCacheClearer } from "./world_cache_registry.js";

/**
 * `switch` = a different world was installed (New Game / Load / Import / crash restart).
 * `lifecycle` = same world, different player state (observer toggle, possession, succession, rollback),
 * whose commands are issued from overlays that must stay open to show their result.
 */
export type WorldResetScope = "switch" | "lifecycle";

const WORLD_SWITCH_COMMANDS: ReadonlySet<Command["kind"]> = new Set(["new_game", "import_godot_json", "load_ttd2"]);

/** Classifies a completed `WORLD_REPLACE_COMMANDS` command into its reset scope. */
export function worldResetScopeFor(kind: Command["kind"]): WorldResetScope {
  return WORLD_SWITCH_COMMANDS.has(kind) ? "switch" : "lifecycle";
}

/** Clears view, window-runtime, item hover-card and registered screen caches of the previous world. */
export function resetWorldModuleCaches(): void {
  // First, so a screen reloading on the new world epoch does not lose what it just started to load.
  clearRegisteredWorldCaches();
  clearViewCache();
  resetWindowRuntimeState();
  clearTooltipItemCardRegistry();
}

/** Reads the seed of the world now active in the host, or `null` when it cannot be read. */
export async function fetchActiveWorldSeed(client: Pick<PortGameClient, "post">): Promise<string | null> {
  try {
    const res = await client.post(makeWireEnvelope({ kind: "view", view: { kind: "save_slots" }, locale: "en" }, "en"));
    if (!res.ok) return null;
    const reply = parseWireReply(res.payloadJson);
    return reply.kind === "save_slots" ? reply.active_seed : null;
  } catch {
    return null;
  }
}

/** Rehydrates the autosave seed from the world the host actually loaded (saves carry their own seed, `RC-069`). */
export function useWorldSeedRehydration(
  client: PortGameClient | null,
  worldResetNonce: number,
  activeSeedRef: MutableRefObject<string>,
  summaryMetaRef: MutableRefObject<LiveWorldSaveMeta>,
): void {
  useEffect(() => {
    if (client === null || worldResetNonce <= 0) return undefined;
    let cancelled = false;
    void fetchActiveWorldSeed(client).then((seed) => {
      if (cancelled || seed === null) return;
      activeSeedRef.current = seed;
      summaryMetaRef.current = { ...summaryMetaRef.current, seed };
    });
    return () => { cancelled = true; };
  }, [activeSeedRef, client, summaryMetaRef, worldResetNonce]);
}
