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

/**
 * All 85 active gameplay JSON files in `assets/data/*.json` required for full parity.
 * Excludes strictly the 3 non-gameplay stems skipped in `sim-data/src/registry.rs`:
 * `services_llm.json`, `events_prompts.json`, and `combat_rating_workers.json`.
 */
export const SHARED_CORE_DATA_FILES = [
  "audio_config.json",
  "cast_life_events.json",
  "cast_ratings.json",
  "cave_abode.json",
  "character_attributes.json",
  "character_edges.json",
  "character_elements.json",
  "character_stat_labels.json",
  "combat_effects.json",
  "combat_engine.json",
  "combat_library.json",
  "combat_rankings.json",
  "combat_reference_fighters.json",
  "combat_rules.json",
  "crafting_diagrams.json",
  "crafting_formations.json",
  "crafting_refining.json",
  "crafting_talismans.json",
  "creatures_linh_thu.json",
  "creatures_linh_trung.json",
  "cultivation_realms.json",
  "dao.json",
  "dao_do_capabilities.json",
  "dao_do_edge_styles.json",
  "dao_do_halos.json",
  "dao_do_map.json",
  "dao_do_masteries.json",
  "dao_do_side_trees.json",
  "dao_do_tree.json",
  "dynamic_ages.json",
  "economy.json",
  "events_budgets.json",
  "events_cultivation.json",
  "events_hooks.json",
  "events_stories.json",
  "events_templates.json",
  "glossary.json",
  "great_projects.json",
  "items_artifacts.json",
  "items_cong_phap.json",
  "items_herbs.json",
  "items_materials.json",
  "items_named.json",
  "items_rarity.json",
  "items_recipes.json",
  "items_sets.json",
  "items_treasures.json",
  "l10n_config.json",
  "map_resources.json",
  "map_works.json",
  "meta_achievements.json",
  "meta_codex.json",
  "npc_agency.json",
  "npc_dialogue_lines.json",
  "npc_emergent_arcs.json",
  "npc_interactions.json",
  "npc_relationships.json",
  "observer_mode.json",
  "province_buildings.json",
  "provinces.json",
  "quest_rules.json",
  "quest_templates.json",
  "sects_members.json",
  "sects_teaching.json",
  "session_actions.json",
  "session_advisor.json",
  "sfx_recipes.json",
  "tile_biome_art.json",
  "traits.json",
  "travel_rules.json",
  "tribulation_bosses.json",
  "tribulation_rules.json",
  "ui_hud.json",
  "ui_symbols.json",
  "ui_terms.json",
  "ui_windows.json",
  "vfx_recipes.json",
  "world_continent.json",
  "world_generation.json",
  "world_history.json",
  "world_map.json",
  "world_names.json",
  "world_place_lore.json",
  "world_provinces.json",
  "world_scripted_events.json",
] as const;

const FETCH_BATCH_SIZE = 8;

interface ShardManifestLike {
  readonly shards?: unknown;
  readonly has_meta?: unknown;
  readonly meta_file?: unknown;
  readonly merge?: unknown;
}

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

/** Invalidates cached data/world load flags after a post-crash SimHost restart. */
export function invalidateSharedGameData(): void {
  sharedDataLoaded = false;
  sharedDataPromise = null;
  sharedWorldLoaded = false;
  sharedWorldPromise = null;
}

function manifestExpectsMeta(manifest: ShardManifestLike): boolean {
  if (manifest.has_meta === true || typeof manifest.meta_file === "string") {
    return true;
  }
  if (typeof manifest.merge === "object" && manifest.merge !== null) {
    for (const rule of Object.values(manifest.merge)) {
      if (rule === "scalar" || rule === "meta") {
        return true;
      }
      if (typeof rule === "object" && rule !== null) {
        const rec = rule as Record<string, unknown>;
        const strat = rec["strategy"] ?? rec["kind"] ?? rec["type"];
        if (strat === "scalar" || strat === "meta") {
          return true;
        }
      }
    }
  }
  return false;
}

async function fetchStemIntoMap(name: string, files: Record<string, string>): Promise<void> {
  const url = `/assets/data/${name}`;
  const res = await fetch(url);
  if (res.ok) {
    files[name] = await res.text();
    return;
  }
  if (res.status !== 404 || !name.endsWith(".json")) {
    throw new Error(`HTTP ${res.status} loading ${url}`);
  }
  // Support sharded stems (`<stem>/_shard_manifest.json`) transparently when monolith is absent.
  const stem = name.slice(0, -".json".length);
  const manifestUrl = `/assets/data/${stem}/_shard_manifest.json`;
  const manifestRes = await fetch(manifestUrl);
  if (!manifestRes.ok) {
    throw new Error(`HTTP ${res.status} loading ${url} (and HTTP ${manifestRes.status} for ${manifestUrl})`);
  }
  const manifestText = await manifestRes.text();
  files[`${stem}/_shard_manifest.json`] = manifestText;
  const manifest = JSON.parse(manifestText) as ShardManifestLike;
  if (!Array.isArray(manifest.shards)) {
    throw new Error(`Invalid shard manifest ${manifestUrl}: missing shards array`);
  }
  if (manifestExpectsMeta(manifest)) {
    const metaFile = typeof manifest.meta_file === "string" ? manifest.meta_file : "_meta.json";
    const metaRes = await fetch(`/assets/data/${stem}/${metaFile}`);
    if (!metaRes.ok) {
      throw new Error(`HTTP ${metaRes.status} loading /assets/data/${stem}/${metaFile}`);
    }
    files[`${stem}/${metaFile}`] = await metaRes.text();
  }
  for (const entry of manifest.shards) {
    if (typeof entry !== "string" || entry.length === 0) {
      throw new Error(`Invalid shard entry in ${manifestUrl}`);
    }
    const shardRes = await fetch(`/assets/data/${stem}/${entry}`);
    if (!shardRes.ok) {
      throw new Error(`HTTP ${shardRes.status} loading /assets/data/${stem}/${entry}`);
    }
    files[`${stem}/${entry}`] = await shardRes.text();
  }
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

/** Fetches and loads all 85 active gameplay `assets/data/*.json` files ONCE into the shared host.
 * Uses bounded fetch batches and drops raw JS strings immediately after serializing the RPC envelope. */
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
        alreadyLoaded =
          sum.kind === "world_summary" &&
          sum.data_loaded &&
          sum.active_json_count >= SHARED_CORE_DATA_FILES.length;
      }
    }
    if (alreadyLoaded) {
      sharedDataLoaded = true;
      return {};
    }

    onStatus?.(`Fetching ${SHARED_CORE_DATA_FILES.length} static game definitions...`);
    const files: Record<string, string> = {};
    for (let i = 0; i < SHARED_CORE_DATA_FILES.length; i += FETCH_BATCH_SIZE) {
      const batch = SHARED_CORE_DATA_FILES.slice(i, i + FETCH_BATCH_SIZE);
      await Promise.all(batch.map((name) => fetchStemIntoMap(name, files)));
    }

    onStatus?.("Indexing shared game definitions in SimHost...");
    const envelope = makeWireEnvelope(
      {
        kind: "command",
        command: { kind: "load_game_data_files", files },
        locale: "en",
      },
      "en",
    );
    // Drop per-file string references immediately so V8 can reclaim ~80 MiB UTF-16
    // while `envelope.payloadJson` is encoded and transferred in `client.post`.
    for (const key of Object.keys(files)) {
      delete files[key];
    }

    const loadReply = await client.post(envelope, { timeoutMs: 90_000 });
    if (!loadReply.ok) {
      throw new Error(loadReply.error.message);
    }
    const parsed = parseWireReply(loadReply.payloadJson);
    if (parsed.kind === "error") {
      throw new Error(parsed.error.message);
    }
    if (parsed.kind === "sim_fault") {
      throw new Error(parsed.reason);
    }
    notifySharedRevision();

    sharedDataLoaded = true;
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
  await ensureSharedGameDataLoaded(onStatus);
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
    if (reply.kind === "sim_fault") {
      throw new Error(reply.reason);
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
