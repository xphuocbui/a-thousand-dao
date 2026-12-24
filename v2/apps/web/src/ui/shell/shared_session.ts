/**
 * Singleton `PortGameClient` bridge shared by Map, Fight, Dao Do, panels, and overlays.
 *
 * `useWorldSession` owns the single live `PortGameClient` instance and registers it here
 * via `publishSharedClient` / `setSharedRevisionBump`; sub-screens borrow a non-disposing
 * wrapper so unmounting Fight or Dao Do never destroys the app-wide `SimHost`.
 */

import type { CommandEnvelope, Locale, WireReply, WireRequest } from "@ttd/bridge-types";
import type { PortGameClient } from "../../client/port_protocol.js";
import { clearViewCache } from "../../client/use_view.js";

export const Y200_FIXTURE_URL = "/fixtures/y200_prestate.json";

/** Union of all static JSON files required by Map, Dao Do, Fight, and Wave 3/4 panels. */
export const SHARED_CORE_DATA_FILES = [
  "glossary.json",
  "cultivation_realms.json",
  "traits.json",
  "character_attributes.json",
  "character_elements.json",
  "character_stat_labels.json",
  "character_edges.json",
  "items_sets.json",
  "crafting_diagrams.json",
  "crafting_formations.json",
  "crafting_talismans.json",
  "combat_engine.json",
  "combat_library.json",
  "combat_effects.json",
  "tribulation_rules.json",
  "tribulation_bosses.json",
  "vfx_recipes.json",
  "dao_do_map.json",
  "dao_do_tree.json",
  "dao_do_masteries.json",
  "dao_do_side_trees.json",
  "dao.json",
] as const;

let sharedClient: PortGameClient | null = null;
const clientWaiters = new Set<(c: PortGameClient) => void>();
let sharedRevisionBump: (() => void) | null = null;
let sharedDataLoaded = false;
let sharedDataPromise: Promise<Record<string, string>> | null = null;
let sharedWorldPromise: Promise<void> | null = null;
let sharedWorldLoaded = false;

export function parseWireReply(payloadJson: string): WireReply {
  return JSON.parse(payloadJson) as WireReply;
}

export function toWireLocale(locale: string): Locale {
  if (locale === "vi" || locale === "zh_CN") {
    return locale;
  }
  return "en";
}

export function makeWireEnvelope(req: WireRequest, locale: string): CommandEnvelope {
  return { kind: req.kind, locale: toWireLocale(locale), payloadJson: JSON.stringify(req) };
}

/** Publishes or clears the single app-wide `PortGameClient` owned by `useWorldSession`. */
export function publishSharedClient(c: PortGameClient | null): void {
  sharedClient = c;
  if (c !== null) {
    for (const resolve of clientWaiters) {
      resolve(c);
    }
    clientWaiters.clear();
  }
}

/** Resets cached data/world promises when the owning client disposes. */
export function resetSharedSessionCachesIfOwner(owner: PortGameClient | null): void {
  if (sharedClient === owner) {
    publishSharedClient(null);
    sharedDataLoaded = false;
    sharedDataPromise = null;
    sharedWorldPromise = null;
    sharedWorldLoaded = false;
  }
}

export function setSharedRevisionBump(fn: (() => void) | null): void {
  sharedRevisionBump = fn;
}

export function clearSharedRevisionBump(fn: () => void): void {
  if (sharedRevisionBump === fn) {
    sharedRevisionBump = null;
  }
}

export function markSharedWorldLoaded(loaded = true): void {
  sharedWorldLoaded = loaded;
}

/** Awaits the single `PortGameClient` owned by `useWorldSession` (never spawns a duplicate). */
export function waitForSharedClient(): Promise<PortGameClient> {
  if (sharedClient !== null && !sharedClient.isDisposed) {
    return Promise.resolve(sharedClient);
  }
  return new Promise<PortGameClient>((resolve) => {
    clientWaiters.add(resolve);
  });
}

/** Wraps the shared `PortGameClient` so sub-screen unmounts cannot dispose the app-wide host. */
export function borrowSharedClient(client: PortGameClient): PortGameClient {
  return {
    get transport() {
      return client.transport;
    },
    get isDisposed() {
      return client.isDisposed;
    },
    post: (cmd, options) => client.post(cmd, options),
    step: (options) => client.step(options),
    cancel: (targetReqId) => client.cancel(targetReqId),
    dispose: () => Promise.resolve(),
  };
}

/** Triggers a shell-wide revision refresh after a sub-screen mutates the shared `SimHost`. */
export function notifySharedRevision(): void {
  clearViewCache();
  sharedRevisionBump?.();
}

/** Fetches and loads the unified 22-file `assets/data/*.json` bundle ONCE into the shared host.
 * Does NOT retain raw JSON text in renderer RAM after uploading to `SimHost`. */
export async function ensureSharedGameDataLoaded(
  onStatus?: (msg: string) => void,
): Promise<Record<string, string>> {
  if (sharedDataLoaded) {
    return {};
  }
  if (sharedDataPromise !== null) {
    return sharedDataPromise;
  }
  sharedDataPromise = (async () => {
    const client = await waitForSharedClient();
    const isDesktop = client.transport === "electron";
    let alreadyLoaded = false;
    if (isDesktop) {
      const sumRes = await client.post(
        makeWireEnvelope({ kind: "view", view: { kind: "world_summary" }, locale: "en" }, "en"),
      );
      if (sumRes.ok) {
        const sum = parseWireReply(sumRes.payloadJson);
        alreadyLoaded = sum.kind === "world_summary" && sum.data_loaded;
      }
    }
    if (alreadyLoaded) {
      sharedDataLoaded = true;
      return {};
    }

    onStatus?.("Fetching static game definitions...");
    const entries = await Promise.all(
      SHARED_CORE_DATA_FILES.map(async (name) => {
        const res = await fetch(`/assets/data/${name}`);
        if (!res.ok) {
          return null;
        }
        return [name, await res.text()] as const;
      }),
    );
    const files: Record<string, string> = {};
    for (const entry of entries) {
      if (entry !== null) {
        files[entry[0]] = entry[1];
      }
    }

    if (Object.keys(files).length > 0) {
      onStatus?.("Indexing shared game definitions in SimHost...");
      const loadReply = await client.post(
        makeWireEnvelope(
          {
            kind: "command",
            command: { kind: "load_game_data_files", files },
            locale: "en",
          },
          "en",
        ),
        { timeoutMs: 60_000 },
      );
      if (!loadReply.ok) {
        throw new Error(loadReply.error.message);
      }
      const parsed = parseWireReply(loadReply.payloadJson);
      if (parsed.kind === "error") {
        throw new Error(parsed.error.message);
      }
      notifySharedRevision();
    }

    sharedDataLoaded = true;
    // Allow V8 to reclaim the ~20 MiB UTF-8 / ~40 MiB UTF-16 JSON strings immediately.
    return {};
  })();

  try {
    return await sharedDataPromise;
  } catch (err) {
    sharedDataPromise = null;
    throw err;
  }
}

/** Ensures the shared `SimHost` has a live world imported (loads Y200 once if still empty). */
export async function ensureSharedWorldLoaded(onStatus?: (msg: string) => void): Promise<void> {
  const client = await waitForSharedClient();
  if (sharedWorldLoaded) {
    return;
  }
  if (sharedWorldPromise !== null) {
    return sharedWorldPromise;
  }
  sharedWorldPromise = (async () => {
    const sumRes = await client.post(
      makeWireEnvelope({ kind: "view", view: { kind: "world_summary" }, locale: "en" }, "en"),
    );
    if (sumRes.ok) {
      const parsed = parseWireReply(sumRes.payloadJson);
      if (parsed.kind === "world_summary" && parsed.living_count > 0) {
        sharedWorldLoaded = true;
        return;
      }
    }
    onStatus?.("Importing Y200 world into shared SimHost...");
    const response = await fetch(Y200_FIXTURE_URL);
    if (!response.ok) {
      throw new Error(`HTTP ${response.status} loading ${Y200_FIXTURE_URL}`);
    }
    const jsonText = await response.text();
    const res = await client.post(
      makeWireEnvelope(
        { kind: "command", command: { kind: "import_godot_json", json: jsonText }, locale: "en" },
        "en",
      ),
      { timeoutMs: 60_000 },
    );
    if (!res.ok) {
      throw new Error(res.error.message);
    }
    const reply = parseWireReply(res.payloadJson);
    if (reply.kind === "error") {
      throw new Error(reply.error.message);
    }
    sharedWorldLoaded = true;
    notifySharedRevision();
  })();

  try {
    await sharedWorldPromise;
  } finally {
    sharedWorldPromise = null;
  }
}

/** Returns cached raw text of one core data file (deprecated: renderer no longer retains raw JSON). */
export function getCachedSharedDataText(_filename: string): string | null {
  return null;
}
