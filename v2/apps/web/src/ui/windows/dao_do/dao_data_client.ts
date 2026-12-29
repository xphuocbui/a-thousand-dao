/**
 * Live `SimHost` WASM Web Worker data loader & command dispatcher for Dao Do & 301-Way.
 *
 * Loads the 5 canonical Dao JSON definitions directly from `/assets/data/` into the
 * live Rust `SimHost` via `load_game_data_files` + imports `/fixtures/y200_prestate.json`
 * so all 8,066 nodes, 8,933 edges, cluster masteries, side-trees, and 301 Ways run with ZERO mocks.
 */

import type {
  CommandEnvelope,
  DaoDoClusterMasteryView,
  DaoDoNodeDetailView,
  DaoDoTopologyView,
  DaoDoView,
  DaoWayGraphView,
  Locale,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { commandRevisionScope } from "../../../client/use_view_revisions.js";
import {
  HALOS_JSON_URL,
  ICONS_JSON_URL,
  parseHaloCatalog,
  parseIconsCatalog,
  type DaoHaloCatalog,
  type DaoIconsCatalog,
} from "../../../render/dao_do/medallion_atlas.js";
import { parseEdgeStyles, type EdgeStyleMap } from "../../../render/dao_do/way_graph.js";
import {
  parseMasteryExtras,
  parseNotRunEffects,
  parseSideTreeRespecCosts,
  parseWayExtras,
  type DaoCatalogExtras,
} from "./dao_catalog_extras.js";
import {
  borrowSharedClient,
  ensureSharedGameDataLoaded,
  ensureSharedWorldLoaded,
  notifySharedRevision,
  waitForSharedClient,
} from "../../hud/use_world_session.js";

export interface MasteryOptionMeta {
  readonly id: string;
  readonly name: string;
  readonly desc: string;
  readonly effect: string;
  readonly clusterAmpPct?: number;
  readonly mods?: readonly DaoNodeMetaModEntry[];
}

export interface MasteryGroupMeta {
  readonly id: string;
  readonly name?: string;
  readonly accent?: string;
  readonly options: readonly MasteryOptionMeta[];
}

export interface WayCatalogEntry {
  readonly id: string;
  readonly name: string;
  readonly title: string;
  readonly category: string;
  readonly summary: string;
  readonly nodeCount: number;
  readonly edgeCount: number;
}

export interface SideTreeCatalogEntry {
  readonly id: string;
  readonly title: string;
  readonly subtitle: string;
  readonly kind: string;
  readonly element: string;
  readonly nodeCount: number;
}

export interface DaoNodeMetaModEntry {
  readonly stat: string;
  readonly value: number;
  readonly scope?: readonly string[];
}

export interface DaoNodeMetaEntry {
  readonly statKeys: readonly string[];
  readonly mods?: readonly DaoNodeMetaModEntry[];
  readonly grants?: Readonly<Record<string, number>>;
  readonly desc: string;
  readonly effect: string | null;
  readonly closes: string | null;
  readonly cap: number | null;
}

export interface DaoUiCatalogs {
  readonly edgeStyles: EdgeStyleMap;
  readonly iconsCatalog: DaoIconsCatalog;
  readonly haloCatalog: DaoHaloCatalog;
  readonly masteryGroups: readonly MasteryGroupMeta[];
  readonly masteryGroupById: Map<string, MasteryGroupMeta>;
  readonly ways: readonly WayCatalogEntry[];
  readonly sideTrees: readonly SideTreeCatalogEntry[];
  readonly nodeMetaById: Map<number, DaoNodeMetaEntry>;
  readonly capabilitiesById: Map<number, { readonly name: string; readonly desc: string }>;
  readonly extras?: DaoCatalogExtras;
}

export interface DaoBootstrapBundle {
  readonly client: PortGameClient;
  readonly topology: DaoDoTopologyView;
  readonly state: DaoDoView;
  readonly catalogs: DaoUiCatalogs;
}

function activeWireLocale(): Locale {
  if (typeof document === "undefined") return "en";
  const attr = document.querySelector("[data-locale]")?.getAttribute("data-locale") ?? "en";
  return attr === "vi" || attr === "zh_CN" || attr === "en_PSEUDO" ? attr : "en";
}

function makeEnvelope(req: WireRequest): CommandEnvelope {
  return { kind: req.kind, locale: activeWireLocale(), payloadJson: JSON.stringify(req) };
}

function parseReply(json: string): WireReply {
  return JSON.parse(json) as WireReply;
}

async function fetchJsonText(url: string): Promise<string> {
  const res = await fetch(url);
  if (!res.ok) {
    throw new Error(`Failed to fetch ${url} (HTTP ${res.status})`);
  }
  return res.text();
}

function parseMasteryGroups(rawText: string): readonly MasteryGroupMeta[] {
  const parsed: unknown = JSON.parse(rawText);
  if (typeof parsed !== "object" || parsed === null || !("groups" in parsed)) {
    return [];
  }
  const groupsObj = (parsed as { readonly groups?: unknown }).groups;
  if (typeof groupsObj !== "object" || groupsObj === null) {
    return [];
  }
  const out: MasteryGroupMeta[] = [];
  for (const [gid, gVal] of Object.entries(groupsObj)) {
    if (typeof gVal !== "object" || gVal === null) continue;
    const rawOpts = (gVal as { readonly options?: unknown }).options;
    const opts: MasteryOptionMeta[] = [];
    if (Array.isArray(rawOpts)) {
      for (const item of rawOpts) {
        if (typeof item !== "object" || item === null) continue;
        const rec = item as Record<string, unknown>;
        if (typeof rec["id"] !== "string") continue;
        const rawMods = Array.isArray(rec["mods"]) ? rec["mods"] : [];
        const mods: DaoNodeMetaModEntry[] = [];
        for (const m of rawMods) {
          if (typeof m !== "object" || m === null) continue;
          const mr = m as Record<string, unknown>;
          if (typeof mr["stat"] !== "string" || typeof mr["value"] !== "number") continue;
          const sc = Array.isArray(mr["scope"]) ? mr["scope"].filter((s): s is string => typeof s === "string") : [];
          mods.push(sc.length > 0 ? { stat: mr["stat"], value: mr["value"], scope: sc } : { stat: mr["stat"], value: mr["value"] });
        }
        opts.push({
          id: rec["id"],
          name: typeof rec["name"] === "string" ? rec["name"] : rec["id"],
          desc: typeof rec["desc"] === "string" ? rec["desc"] : "",
          effect: typeof rec["effect"] === "string" ? rec["effect"] : "",
          ...(typeof rec["cluster_amp_pct"] === "number" && rec["cluster_amp_pct"] > 0 ? { clusterAmpPct: rec["cluster_amp_pct"] } : {}),
          ...(mods.length > 0 ? { mods } : {}),
        });
      }
    }
    out.push({
      id: gid,
      ...(typeof gVal["name"] === "string" && gVal["name"].trim().length > 0 ? { name: gVal["name"].trim() } : {}),
      ...(typeof gVal["accent"] === "string" && gVal["accent"].trim().length > 0 ? { accent: gVal["accent"].trim() } : {}),
      options: opts,
    });
  }
  out.sort((a, b) => a.id.localeCompare(b.id));
  return out;
}

function parseWayCatalog(rawText: string): readonly WayCatalogEntry[] {
  const parsed: unknown = JSON.parse(rawText);
  if (typeof parsed !== "object" || parsed === null || !("ways" in parsed)) {
    return [];
  }
  const waysArr = (parsed as { readonly ways?: unknown }).ways;
  if (!Array.isArray(waysArr)) return [];
  const out: WayCatalogEntry[] = [];
  for (const item of waysArr) {
    if (typeof item !== "object" || item === null) continue;
    const rec = item as Record<string, unknown>;
    if (typeof rec["id"] !== "string") continue;
    out.push({
      id: rec["id"],
      name: typeof rec["name"] === "string" ? rec["name"] : rec["id"],
      title: typeof rec["title"] === "string" ? rec["title"] : "",
      category: typeof rec["category"] === "string" ? rec["category"] : "other",
      summary: typeof rec["summary"] === "string" ? rec["summary"] : "",
      nodeCount: typeof rec["node_count"] === "number" ? rec["node_count"] : 0,
      edgeCount: typeof rec["edge_count"] === "number" ? rec["edge_count"] : 0,
    });
  }
  return out;
}

function parseSideTreeCatalog(rawText: string): readonly SideTreeCatalogEntry[] {
  const parsed: unknown = JSON.parse(rawText);
  if (typeof parsed !== "object" || parsed === null || !("templates" in parsed)) {
    return [];
  }
  const tpls = (parsed as { readonly templates?: unknown }).templates;
  if (typeof tpls !== "object" || tpls === null) return [];
  const out: SideTreeCatalogEntry[] = [];
  for (const [id, val] of Object.entries(tpls)) {
    if (typeof val !== "object" || val === null) continue;
    const rec = val as Record<string, unknown>;
    const nodes = Array.isArray(rec["nodes"]) ? rec["nodes"] : [];
    out.push({
      id,
      title: typeof rec["title"] === "string" ? rec["title"] : id,
      subtitle: typeof rec["subtitle"] === "string" ? rec["subtitle"] : "",
      kind: typeof rec["kind"] === "string" ? rec["kind"] : "technique",
      element: typeof rec["element"] === "string" ? rec["element"] : "",
      nodeCount: nodes.length,
    });
  }
  out.sort((a, b) => a.title.localeCompare(b.title));
  return out;
}

function parseNodeMeta(rawText: string): Map<number, DaoNodeMetaEntry> {
  const out = new Map<number, DaoNodeMetaEntry>();
  const parsed: unknown = JSON.parse(rawText);
  if (typeof parsed !== "object" || parsed === null || !("nodes" in parsed)) {
    return out;
  }
  const nodes = (parsed as { readonly nodes?: unknown }).nodes;
  if (!Array.isArray(nodes)) return out;
  for (const item of nodes) {
    if (typeof item !== "object" || item === null) continue;
    const rec = item as Record<string, unknown>;
    const id = rec["id"];
    if (typeof id !== "number") continue;
    const mods = Array.isArray(rec["mods"]) ? rec["mods"] : [];
    const statKeys: string[] = [];
    const modEntries: DaoNodeMetaModEntry[] = [];
    const descParts: string[] = [];
    for (const m of mods) {
      if (typeof m !== "object" || m === null) continue;
      const mr = m as Record<string, unknown>;
      const stat = typeof mr["stat"] === "string" ? mr["stat"] : "";
      const val = typeof mr["value"] === "number" ? mr["value"] : 0;
      const rawScope = Array.isArray(mr["scope"])
        ? mr["scope"].filter((s): s is string => typeof s === "string" && s.length > 0)
        : [];
      if (stat.length > 0) {
        statKeys.push(stat);
        modEntries.push(
          rawScope.length > 0 ? { stat, value: val, scope: rawScope } : { stat, value: val },
        );
        descParts.push(`${stat}: ${val >= 0 ? "+" : ""}${val}`);
      }
    }
    const rawGrants = rec["grants"];
    let grants: Record<string, number> | undefined;
    if (typeof rawGrants === "object" && rawGrants !== null && !Array.isArray(rawGrants)) {
      const parsedGrants: Record<string, number> = {};
      for (const [el, amt] of Object.entries(rawGrants as Record<string, unknown>)) {
        if (typeof amt === "number" && Number.isFinite(amt) && amt !== 0) {
          parsedGrants[el] = amt;
        }
      }
      if (Object.keys(parsedGrants).length > 0) grants = parsedGrants;
    }
    out.set(id, {
      statKeys,
      mods: modEntries,
      ...(grants !== undefined ? { grants } : {}),
      desc: descParts.join(" · "),
      effect: typeof rec["effect"] === "string" && rec["effect"].length > 0 ? rec["effect"] : null,
      closes: typeof rec["closes"] === "string" && rec["closes"].length > 0 ? rec["closes"] : null,
      cap: typeof rec["cap"] === "number" ? rec["cap"] : null,
    });
  }
  return out;
}

function parseCapabilities(rawText: string): Map<number, { readonly name: string; readonly desc: string }> {
  const out = new Map<number, { readonly name: string; readonly desc: string }>();
  try {
    const parsed: unknown = JSON.parse(rawText);
    if (typeof parsed !== "object" || parsed === null) return out;
    const list = (parsed as { readonly capabilities?: unknown }).capabilities;
    if (!Array.isArray(list)) return out;
    for (const item of list) {
      if (typeof item !== "object" || item === null) continue;
      const rec = item as Record<string, unknown>;
      if (typeof rec["id"] !== "number") continue;
      out.set(rec["id"], {
        name: typeof rec["name"] === "string" ? rec["name"] : `Cap #${rec["id"]}`,
        desc: typeof rec["desc"] === "string" ? rec["desc"] : "",
      });
    }
  } catch {
    // Optional metadata file.
  }
  return out;
}

/** Connects Dao Do to the single shared `SimHost` session (zero duplicate Worker spawns). */
export async function bootstrapDaoSession(
  onStatus: (msg: string) => void,
  personId: string | null = null,
): Promise<DaoBootstrapBundle> {
  onStatus("Connecting shared SimHost session...");
  const rawClient = await waitForSharedClient();
  const client = borrowSharedClient(rawClient);

  onStatus("Loading Dao Do v5, painted medallions & 301-Way definitions...");
  await ensureSharedGameDataLoaded(onStatus);
  await ensureSharedWorldLoaded(onStatus);

  // Fetch and parse large JSON catalogs sequentially so V8 can reclaim each raw string
  // before allocating the next, keeping desktop peak RSS comfortably under 1,400 MiB.
  const edgeStyles = parseEdgeStyles(
    JSON.parse(await fetchJsonText("/assets/data/dao_do_edge_styles.json").catch(() => "{}")) as unknown,
  );
  const capabilitiesById = parseCapabilities(
    await fetchJsonText("/assets/data/dao_do_capabilities.json").catch(() => "{}"),
  );
  const iconsCatalog = parseIconsCatalog(
    JSON.parse(await fetchJsonText(ICONS_JSON_URL).catch(() => "{}")) as unknown,
  );
  const haloCatalog = parseHaloCatalog(
    JSON.parse(await fetchJsonText(HALOS_JSON_URL).catch(() => "{}")) as unknown,
  );
  const masteryRaw = await fetchJsonText("/assets/data/dao_do_masteries.json");
  const masteryGroups = parseMasteryGroups(masteryRaw);
  const masteryMeta = parseMasteryExtras(masteryRaw);
  const masteryGroupById = new Map<string, MasteryGroupMeta>();
  for (const g of masteryGroups) masteryGroupById.set(g.id, g);
  const sideTreeRaw = await fetchJsonText("/assets/data/dao_do_side_trees.json");
  const sideTrees = parseSideTreeCatalog(sideTreeRaw);
  const sideTreeMeta = parseSideTreeRespecCosts(sideTreeRaw);
  const nodeMetaById = parseNodeMeta(await fetchJsonText("/assets/data/dao_do_map.json"));
  const notRunEffects = parseNotRunEffects(await fetchJsonText("/assets/data/combat_effects.json").catch(() => "{}"));
  const waysRaw = await fetchJsonText("/assets/data/dao.json");
  const ways = parseWayCatalog(waysRaw);
  const wayExtrasById = parseWayExtras(waysRaw, notRunEffects);
  const extras: DaoCatalogExtras = { wayExtrasById, masteryMeta, sideTreeMeta, notRunEffects };

  onStatus("Fetching 8,066-node DaoDoTopology...");
  const topology = await fetchDaoTopology(client);
  const state = await fetchDaoState(client, personId);

  const catalogs: DaoUiCatalogs = {
    edgeStyles, iconsCatalog, haloCatalog, masteryGroups, masteryGroupById,
    ways, sideTrees, nodeMetaById, capabilitiesById, extras,
  };

  return { client, topology, state, catalogs };
}

export async function fetchDaoTopology(client: PortGameClient): Promise<DaoDoTopologyView> {
  const res = await client.post(
    makeEnvelope({ kind: "view", view: { kind: "dao_do_topology" }, locale: activeWireLocale() }),
    { timeoutMs: 60_000 },
  );
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseReply(res.payloadJson);
  if (reply.kind !== "dao_do_topology") {
    throw new Error(`Expected dao_do_topology, got ${reply.kind}`);
  }
  return reply;
}

export async function fetchDaoState(
  client: PortGameClient,
  personId: string | null = null,
): Promise<DaoDoView> {
  const res = await client.post(
    makeEnvelope({
      kind: "view",
      view: { kind: "dao_do_state", person_id: personId },
      locale: activeWireLocale(),
    }),
  );
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseReply(res.payloadJson);
  if (reply.kind !== "dao_do_state") {
    throw new Error(`Expected dao_do_state, got ${reply.kind}`);
  }
  return reply;
}

export async function fetchDaoNodeDetail(
  client: PortGameClient,
  nodeId: number,
  pendingNodes: readonly number[] = [],
  personId: string | null = null,
): Promise<DaoDoNodeDetailView> {
  const viewPayload: {
    readonly kind: "dao_do_node_detail";
    readonly node_id: number;
    readonly pending_nodes: number[];
    readonly person_id?: string | null;
  } =
    personId !== null && personId.length > 0
      ? {
          kind: "dao_do_node_detail",
          node_id: nodeId,
          pending_nodes: Array.from(pendingNodes),
          person_id: personId,
        }
      : {
          kind: "dao_do_node_detail",
          node_id: nodeId,
          pending_nodes: Array.from(pendingNodes),
        };
  const res = await client.post(
    makeEnvelope({
      kind: "view",
      view: viewPayload,
      locale: activeWireLocale(),
    }),
  );
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseReply(res.payloadJson);
  if (reply.kind !== "dao_do_node_detail") {
    throw new Error(`Expected dao_do_node_detail, got ${reply.kind}`);
  }
  return reply;
}

export async function fetchDaoClusterMastery(
  client: PortGameClient,
  clusterId: number,
  pendingNodes: readonly number[] = [],
  personId: string | null = null,
): Promise<DaoDoClusterMasteryView> {
  const viewPayload: {
    readonly kind: "dao_do_cluster_mastery";
    readonly cluster_id: number;
    readonly pending_nodes: number[];
    readonly person_id?: string | null;
  } =
    personId !== null && personId.length > 0
      ? {
          kind: "dao_do_cluster_mastery",
          cluster_id: clusterId,
          pending_nodes: Array.from(pendingNodes),
          person_id: personId,
        }
      : {
          kind: "dao_do_cluster_mastery",
          cluster_id: clusterId,
          pending_nodes: Array.from(pendingNodes),
        };
  const res = await client.post(
    makeEnvelope({
      kind: "view",
      view: viewPayload,
      locale: activeWireLocale(),
    }),
  );
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseReply(res.payloadJson);
  if (reply.kind !== "dao_do_cluster_mastery") {
    throw new Error(`Expected dao_do_cluster_mastery, got ${reply.kind}`);
  }
  return reply;
}

export async function fetchWayGraph(
  client: PortGameClient,
  wayId: string,
  personId: string | null = null,
): Promise<DaoWayGraphView> {
  const viewPayload: {
    readonly kind: "dao_way_graph";
    readonly way_id: string;
    readonly person_id?: string | null;
  } =
    personId !== null && personId.length > 0
      ? { kind: "dao_way_graph", way_id: wayId, person_id: personId }
      : { kind: "dao_way_graph", way_id: wayId };
  const res = await client.post(
    makeEnvelope({
      kind: "view",
      view: viewPayload,
      locale: activeWireLocale(),
    }),
  );
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseReply(res.payloadJson);
  if (reply.kind !== "dao_way_graph") {
    throw new Error(`Expected dao_way_graph, got ${reply.kind}`);
  }
  return reply;
}

export type DaoCommandPayload = Extract<
  WireRequest,
  { readonly kind: "command" }
>["command"];

/** Dispatches one typed command directly to `SimHost` and returns status message or throws. */
export async function sendDaoCommand(
  client: PortGameClient,
  command: DaoCommandPayload,
): Promise<string> {
  const res = await client.post(
    makeEnvelope({ kind: "command", command, locale: activeWireLocale() }),
  );
  if (!res.ok) {
    throw new Error(res.error.message);
  }
  const reply = parseReply(res.payloadJson);
  if (reply.kind === "action_ack") {
    notifySharedRevision(commandRevisionScope(command.kind));
    return reply.message;
  }
  if (reply.kind === "error") {
    const err = new Error(reply.error.message) as Error & { errorCode?: string };
    err.errorCode = reply.error.code;
    throw err;
  }
  if (reply.kind === "sim_fault") {
    throw new Error(reply.reason);
  }
  notifySharedRevision(commandRevisionScope(command.kind));
  return "Done";
}
