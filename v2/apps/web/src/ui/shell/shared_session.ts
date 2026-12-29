/**
 * Singleton `PortGameClient` bridge shared by Map, Fight, Dao Do, panels, and overlays.
 *
 * `useWorldSession` owns the single live `PortGameClient` instance and registers it here
 * via `publishSharedClient` / `setSharedRevisionBump`; sub-screens borrow a non-disposing
 * wrapper so unmounting Fight or Dao Do never destroys the app-wide `SimHost`.
 */

import type {
  CommandEnvelope,
  Locale,
  SettingsPatch,
  SettingsView,
  TooltipView,
  TurnVerb,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import {
  HEAVY_COMMAND_RPC_TIMEOUT_MS,
  type PortGameClient,
} from "../../client/port_protocol.js";
import { clearViewCache, invalidateViewCache } from "../../client/use_view.js";
import type { RevisionBump } from "../../client/use_view_revisions.js";
import { PSEUDO_LOCALE, getDefaultUiL10nStore, trUiText } from "../../l10n/index.js";
import { fetchTier2L10nOverlaysIntoMap } from "./shared_l10n_overlays.js";

export const DEFAULT_SETTINGS: SettingsView = {
  locale: "en",
  audio_mute: false,
  audio_master: 80,
  audio_music: 80,
  audio_ambience: 80,
  audio_sfx: 80,
  audio_ui: 80,
  tooltip_delay: 0.3,
  tooltip_lock_delay: 1.0,
  tooltip_close_grace: 0.3,
  tooltip_warm_window: 0.5,
  tooltip_depth_max: 5,
  tooltip_lock: ["timer", "middle", "click"],
  reduced_motion: false,
  colorblind: false,
  fighter_style: "style_c",
  letter_hotkeys: true,
  vsync: true,
  fight_speed: 1.0,
  fight_auto_pace: true,
  spirit_stone_format: "plain",
  new_player_hints: true,
  quiet_season_mode: "toast",
  borders: true,
  fight_formation_diagram: true,
  outliner_open: true,
};

function makeCodedError(message: string, code: string): Error & { readonly code: string } {
  const err = new Error(message) as Error & { code: string };
  err.code = code;
  return err;
}

export function numericProvId(rawId: string): number {
  const m = /^v?(\d+)$/.exec(rawId.trim());
  return m !== null ? Number.parseInt(m[1] ?? "0", 10) : 0;
}

export function makePlaceholderTip(key: string): TooltipView & { readonly loading: true } {
  const store = getDefaultUiL10nStore();
  const rawLoc = store?.activeLocale() ?? "en";
  const lang =
    rawLoc === "vi" || rawLoc === "zh_CN" || rawLoc === PSEUDO_LOCALE ? rawLoc : "en";
  return {
    key,
    title: key.replace(/[_:-]/g, " "),
    subtitle: trUiText(lang, "Loading...", "Đang tải...", "加载中...", store ?? undefined),
    body_markup: "",
    breakdown: null,
    wiki_slug: null,
    loading: true,
  };
}

/** Merges two partial `SettingsPatch` objects so rapid slider drags keep every updated field. */
export function mergeSettingsPatch(base: SettingsPatch | null, incoming: SettingsPatch): SettingsPatch {
  if (base === null) return { ...incoming };
  return {
    locale: incoming.locale ?? base.locale ?? null,
    audio_mute: incoming.audio_mute ?? base.audio_mute ?? null,
    audio_master: incoming.audio_master ?? base.audio_master ?? null,
    audio_music: incoming.audio_music ?? base.audio_music ?? null,
    audio_ambience: incoming.audio_ambience ?? base.audio_ambience ?? null,
    audio_sfx: incoming.audio_sfx ?? base.audio_sfx ?? null,
    audio_ui: incoming.audio_ui ?? base.audio_ui ?? null,
    tooltip_delay: incoming.tooltip_delay ?? base.tooltip_delay ?? null,
    tooltip_lock_delay: incoming.tooltip_lock_delay ?? base.tooltip_lock_delay ?? null,
    tooltip_close_grace: incoming.tooltip_close_grace ?? base.tooltip_close_grace ?? null,
    tooltip_warm_window: incoming.tooltip_warm_window ?? base.tooltip_warm_window ?? null,
    tooltip_depth_max: incoming.tooltip_depth_max ?? base.tooltip_depth_max ?? null,
    tooltip_lock: incoming.tooltip_lock ?? base.tooltip_lock ?? null,
    reduced_motion: incoming.reduced_motion ?? base.reduced_motion ?? null,
    colorblind: incoming.colorblind ?? base.colorblind ?? null,
    fighter_style: incoming.fighter_style ?? base.fighter_style ?? null,
    letter_hotkeys: incoming.letter_hotkeys ?? base.letter_hotkeys ?? null,
    vsync: incoming.vsync ?? base.vsync ?? null,
    fight_speed: incoming.fight_speed ?? base.fight_speed ?? null,
    fight_auto_pace: incoming.fight_auto_pace ?? base.fight_auto_pace ?? null,
    spirit_stone_format: incoming.spirit_stone_format ?? base.spirit_stone_format ?? null,
    new_player_hints: incoming.new_player_hints ?? base.new_player_hints ?? null,
    quiet_season_mode: incoming.quiet_season_mode ?? base.quiet_season_mode ?? null,
    borders: incoming.borders ?? base.borders ?? null,
    fight_formation_diagram: incoming.fight_formation_diagram ?? base.fight_formation_diagram ?? null,
    outliner_open: incoming.outliner_open ?? base.outliner_open ?? null,
  };
}

const TURN_VERB_SET: ReadonlySet<TurnVerb["kind"]> = new Set([
  "cultivate",
  "closed_door",
  "explore",
  "mission",
  "travel",
  "draw_talisman",
  "retreat_until_ripe",
]);

/** Maps a UI focus selector ID onto the typed wire `TurnVerb` union. */
export function focusVerbToTurnVerb(focusId: string): TurnVerb {
  const clean = focusId.trim() as TurnVerb["kind"];
  if (TURN_VERB_SET.has(clean)) {
    return { kind: clean };
  }
  return { kind: "cultivate" };
}

export const Y200_FIXTURE_URL = "/fixtures/y200_prestate.json";

/**
 * All 85 active gameplay JSON files in `assets/data/*.json` required for full parity.
 * Excludes strictly the 3 non-gameplay stems skipped in `sim-data/src/registry.rs`:
 * `services_llm.json`, `events_prompts.json`, and `combat_rating_workers.json`.
 */
export const SHARED_CORE_DATA_FILES = [
  "audio_config.json", "cast_life_events.json", "cast_ratings.json", "cave_abode.json",
  "character_attributes.json", "character_edges.json", "character_elements.json", "character_stat_labels.json",
  "combat_effects.json", "combat_engine.json", "combat_library.json", "combat_rankings.json",
  "combat_reference_fighters.json", "combat_rules.json", "crafting_diagrams.json", "crafting_formations.json",
  "crafting_refining.json", "crafting_talismans.json", "creatures_linh_thu.json", "creatures_linh_trung.json",
  "cultivation_realms.json", "dao.json", "dao_do_capabilities.json", "dao_do_edge_styles.json",
  "dao_do_halos.json", "dao_do_map.json", "dao_do_masteries.json", "dao_do_side_trees.json",
  "dao_do_tree.json", "dynamic_ages.json", "economy.json", "events_budgets.json",
  "events_cultivation.json", "events_hooks.json", "events_stories.json", "events_templates.json",
  "glossary.json", "great_projects.json", "items_artifacts.json", "items_cong_phap.json",
  "items_herbs.json", "items_materials.json", "items_named.json", "items_rarity.json",
  "items_recipes.json", "items_sets.json", "items_treasures.json", "l10n_config.json",
  "map_resources.json", "map_works.json", "meta_achievements.json", "meta_codex.json",
  "npc_agency.json", "npc_dialogue_lines.json", "npc_emergent_arcs.json", "npc_interactions.json",
  "npc_relationships.json", "observer_mode.json", "province_buildings.json", "provinces.json",
  "quest_rules.json", "quest_templates.json", "sects_members.json", "sects_teaching.json",
  "session_actions.json", "session_advisor.json", "sfx_recipes.json", "tile_biome_art.json",
  "traits.json", "travel_rules.json", "tribulation_bosses.json", "tribulation_rules.json",
  "ui_hud.json", "ui_symbols.json", "ui_terms.json", "ui_windows.json",
  "vfx_recipes.json", "world_continent.json", "world_generation.json", "world_history.json",
  "world_map.json", "world_names.json", "world_place_lore.json", "world_provinces.json",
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
let sharedClientEpoch = 0;
const clientWaiters = new Set<(c: PortGameClient) => void>();
let sharedRevisionBump: ((scope?: RevisionBump) => void) | null = null;
let sharedDataLoadedEpoch = -1;
let sharedDataPromise: { readonly epoch: number; readonly promise: Promise<Record<string, string>> } | null = null;
let sharedWorldPromise: { readonly epoch: number; readonly promise: Promise<void> } | null = null;
let sharedWorldLoadedEpoch = -1;
let cachedFetchedDataFiles: Record<string, string> | null = null;
let sharedDataIndexing = false;
const dataIndexingListeners = new Set<() => void>();

function setSharedDataIndexing(next: boolean): void {
  if (sharedDataIndexing === next) return;
  sharedDataIndexing = next;
  for (const listener of dataIndexingListeners) {
    listener();
  }
}

/** True while static game definitions are being fetched or indexed into SimHost (`#59`). */
export function isSharedGameDataIndexing(): boolean {
  return sharedDataIndexing;
}

/** Subscribes to `isSharedGameDataIndexing()` transitions for HUD controls (`btn-import-y200`). */
export function subscribeSharedDataIndexing(listener: () => void): () => void {
  dataIndexingListeners.add(listener);
  return () => {
    dataIndexingListeners.delete(listener);
  };
}

/** Releases any retained retry cache of fetched static JSON payloads. */
export function clearFetchedGameDataRetryCache(): void {
  if (cachedFetchedDataFiles !== null) {
    for (const key of Object.keys(cachedFetchedDataFiles)) {
      delete cachedFetchedDataFiles[key];
    }
    cachedFetchedDataFiles = null;
  }
}

export function parseWireReply(payloadJson: string): WireReply {
  return JSON.parse(payloadJson) as WireReply;
}

export function toWireLocale(locale: string): Locale {
  if (locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE) {
    return locale as Locale;
  }
  return "en";
}

export function makeWireEnvelope(req: WireRequest, locale: string): CommandEnvelope {
  return { kind: req.kind, locale: toWireLocale(locale), payloadJson: JSON.stringify(req) };
}

/** Publishes or clears the single app-wide `PortGameClient` owned by `useWorldSession`. */
export function publishSharedClient(c: PortGameClient | null): void {
  if (c !== sharedClient) {
    sharedClientEpoch += 1;
    sharedDataLoadedEpoch = -1;
    sharedDataPromise = null;
    sharedWorldLoadedEpoch = -1;
    sharedWorldPromise = null;
    setSharedDataIndexing(false);
    if (c === null) {
      clearFetchedGameDataRetryCache();
    }
  }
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
    clearViewCache();
    clearFetchedGameDataRetryCache();
    sharedDataLoadedEpoch = -1;
    sharedDataPromise = null;
    sharedWorldPromise = null;
    sharedWorldLoadedEpoch = -1;
  }
}

export function setSharedRevisionBump(fn: ((scope?: RevisionBump) => void) | null): void {
  sharedRevisionBump = fn;
}

export function clearSharedRevisionBump(fn: (scope?: RevisionBump) => void): void {
  if (sharedRevisionBump === fn) {
    sharedRevisionBump = null;
  }
}

export function markSharedWorldLoaded(loaded = true): void {
  sharedWorldLoadedEpoch = loaded ? sharedClientEpoch : -1;
}

/** Invalidates cached data/world load flags after a post-crash SimHost restart. */
export function invalidateSharedGameData(): void {
  sharedClientEpoch += 1;
  sharedDataLoadedEpoch = -1;
  sharedDataPromise = null;
  sharedWorldLoadedEpoch = -1;
  sharedWorldPromise = null;
  setSharedDataIndexing(false);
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

/** Awaits the single `PortGameClient` owned by `useWorldSession` with timeout bound (RC508-P3-06). */
export function waitForSharedClient(timeoutMs = 30_000): Promise<PortGameClient> {
  if (sharedClient !== null && !sharedClient.isDisposed) {
    return Promise.resolve(sharedClient);
  }
  return new Promise<PortGameClient>((resolve, reject) => {
    let settled = false;
    const onClient = (c: PortGameClient): void => {
      if (settled) return;
      settled = true;
      if (timer !== null) clearTimeout(timer);
      resolve(c);
    };
    const timer =
      timeoutMs > 0 && Number.isFinite(timeoutMs)
        ? setTimeout(() => {
            if (settled) return;
            settled = true;
            clientWaiters.delete(onClient);
            reject(new Error(`Timed out waiting for simulation client after ${timeoutMs}ms`));
          }, timeoutMs)
        : null;
    clientWaiters.add(onClient);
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

/** Triggers a stale-while-revalidate shell refresh after a sub-screen mutates the shared `SimHost`. */
export function notifySharedRevision(scope: RevisionBump = "all"): void {
  if (sharedRevisionBump !== null) sharedRevisionBump(scope);
  else invalidateViewCache(scope);
}

/** Fetches and loads all 85 active gameplay `assets/data/*.json` files ONCE per client epoch.
 * Epoch-tagged promises prevent StrictMode/reconnect races from marking stale clients loaded. */
export async function ensureSharedGameDataLoaded(
  onStatus?: (msg: string) => void,
): Promise<Record<string, string>> {
  const client = await waitForSharedClient();
  const myEpoch = sharedClientEpoch;
  if (sharedDataLoadedEpoch === myEpoch) {
    return {};
  }
  if (sharedDataPromise !== null && sharedDataPromise.epoch === myEpoch) {
    return sharedDataPromise.promise;
  }
  const promise = (async () => {
    setSharedDataIndexing(true);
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
      clearFetchedGameDataRetryCache();
      if (sharedClientEpoch === myEpoch && sharedClient === client) {
        sharedDataLoadedEpoch = myEpoch;
      }
      return {};
    }

    let files = cachedFetchedDataFiles;
    if (files === null) {
      onStatus?.(`Fetching ${SHARED_CORE_DATA_FILES.length} static game definitions...`);
      const fetched: Record<string, string> = {};
      for (let i = 0; i < SHARED_CORE_DATA_FILES.length; i += FETCH_BATCH_SIZE) {
        if (sharedClientEpoch !== myEpoch || sharedClient !== client) {
          return {};
        }
        const batch = SHARED_CORE_DATA_FILES.slice(i, i + FETCH_BATCH_SIZE);
        await Promise.all(batch.map((name) => fetchStemIntoMap(name, fetched)));
      }
      if (sharedClientEpoch !== myEpoch || sharedClient !== client) {
        return {};
      }
      await fetchTier2L10nOverlaysIntoMap(fetched, FETCH_BATCH_SIZE);
      if (sharedClientEpoch !== myEpoch || sharedClient !== client) {
        return {};
      }
      cachedFetchedDataFiles = fetched;
      files = fetched;
    }
    if (sharedClientEpoch !== myEpoch || sharedClient !== client) {
      return {};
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

    const loadReply = await client.post(envelope, { timeoutMs: HEAVY_COMMAND_RPC_TIMEOUT_MS });
    if (!loadReply.ok) {
      throw makeCodedError(loadReply.error.message, loadReply.error.code);
    }
    const parsed = parseWireReply(loadReply.payloadJson);
    if (parsed.kind === "error") {
      throw new Error(parsed.error.message);
    }
    if (parsed.kind === "sim_fault") {
      throw new Error(parsed.reason);
    }
    // Release fetched JSON memory ONLY after SimHost acknowledges indexing succeeded (`#59`).
    clearFetchedGameDataRetryCache();
    if (sharedClientEpoch === myEpoch && sharedClient === client) {
      sharedDataLoadedEpoch = myEpoch;
      notifySharedRevision();
    }
    return {};
  })();

  sharedDataPromise = { epoch: myEpoch, promise };
  try {
    return await promise;
  } finally {
    if (sharedDataPromise?.epoch === myEpoch && sharedDataPromise.promise === promise) {
      sharedDataPromise = null;
      setSharedDataIndexing(false);
    } else if (sharedDataPromise === null) {
      setSharedDataIndexing(false);
    }
  }
}

/** Ensures the shared `SimHost` has a live world imported (epoch-guarded against reconnect races). */
export async function ensureSharedWorldLoaded(onStatus?: (msg: string) => void): Promise<void> {
  await ensureSharedGameDataLoaded(onStatus);
  const client = await waitForSharedClient();
  const myEpoch = sharedClientEpoch;
  if (sharedWorldLoadedEpoch === myEpoch) {
    return;
  }
  if (sharedWorldPromise !== null && sharedWorldPromise.epoch === myEpoch) {
    return sharedWorldPromise.promise;
  }
  const promise = (async () => {
    const sumRes = await client.post(
      makeWireEnvelope({ kind: "view", view: { kind: "world_summary" }, locale: "en" }, "en"),
    );
    if (sumRes.ok) {
      const parsed = parseWireReply(sumRes.payloadJson);
      if (parsed.kind === "world_summary" && parsed.living_count > 0) {
        if (sharedClientEpoch === myEpoch && sharedClient === client) {
          sharedWorldLoadedEpoch = myEpoch;
        }
        return;
      }
    }
    onStatus?.("Importing Y200 world into shared SimHost...");
    if (
      client.transport === "electron" &&
      typeof window !== "undefined" &&
      typeof window.ttdDesktop?.importY200Fixture === "function"
    ) {
      const directRes = await window.ttdDesktop.importY200Fixture();
      if (!directRes.ok) {
        throw new Error(directRes.error ?? "Direct Y200 fixture import failed");
      }
      if (sharedClientEpoch === myEpoch && sharedClient === client) {
        sharedWorldLoadedEpoch = myEpoch;
        notifySharedRevision();
      }
      return;
    }
    const response = await fetch(Y200_FIXTURE_URL);
    if (!response.ok) {
      throw new Error(`HTTP ${response.status} loading ${Y200_FIXTURE_URL}`);
    }
    const jsonText = await response.text();
    if (sharedClientEpoch !== myEpoch || sharedClient !== client) {
      return;
    }
    const res = await client.post(
      makeWireEnvelope(
        { kind: "command", command: { kind: "import_godot_json", json: jsonText }, locale: "en" },
        "en",
      ),
      { timeoutMs: HEAVY_COMMAND_RPC_TIMEOUT_MS },
    );
    if (!res.ok) {
      throw makeCodedError(res.error.message, res.error.code);
    }
    const reply = parseWireReply(res.payloadJson);
    if (reply.kind === "error") {
      throw new Error(reply.error.message);
    }
    if (reply.kind === "sim_fault") {
      throw new Error(reply.reason);
    }
    if (sharedClientEpoch === myEpoch && sharedClient === client) {
      sharedWorldLoadedEpoch = myEpoch;
      notifySharedRevision();
    }
  })();

  sharedWorldPromise = { epoch: myEpoch, promise };
  try {
    await promise;
  } finally {
    if (sharedWorldPromise?.epoch === myEpoch && sharedWorldPromise.promise === promise) {
      sharedWorldPromise = null;
    }
  }
}

/** Returns cached raw text of one core data file (deprecated: renderer no longer retains raw JSON). */
export function getCachedSharedDataText(_filename: string): string | null {
  return null;
}
