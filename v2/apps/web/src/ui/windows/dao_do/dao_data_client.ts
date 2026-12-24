/**
 * Live `SimHost` WASM Web Worker data loader & command dispatcher for Dao Do & 301-Way.
 *
 * Loads the 5 canonical Dao JSON definitions directly from `/assets/data/` into the
 * live Rust `SimHost` via `load_game_data_files` + imports `/fixtures/y200_prestate.json`
 * so all 8,066 nodes, 8,933 edges, cluster masteries, side-trees, and 301 Ways run with ZERO mocks.
 */

import type {
  CommandEnvelope,
  DaoDoTopologyView,
  DaoDoView,
  DaoWayGraphView,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import { createGameClient } from "../../../client/create_client.js";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { parseEdgeStyles, type EdgeStyleMap } from "../../../render/dao_do/way_graph.js";

export interface MasteryOptionMeta {
  readonly id: string;
  readonly name: string;
  readonly desc: string;
  readonly effect: string;
}

export interface MasteryGroupMeta {
  readonly id: string;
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

export interface DaoNodeMetaEntry {
  readonly statKeys: readonly string[];
  readonly desc: string;
  readonly effect: string | null;
  readonly closes: string | null;
  readonly cap: number | null;
}

export interface DaoUiCatalogs {
  readonly edgeStyles: EdgeStyleMap;
  readonly masteryGroups: readonly MasteryGroupMeta[];
  readonly masteryGroupById: Map<string, MasteryGroupMeta>;
  readonly ways: readonly WayCatalogEntry[];
  readonly sideTrees: readonly SideTreeCatalogEntry[];
  readonly nodeMetaById: Map<number, DaoNodeMetaEntry>;
  readonly capabilitiesById: Map<number, { readonly name: string; readonly desc: string }>;
}

export interface DaoBootstrapBundle {
  readonly client: PortGameClient;
  readonly topology: DaoDoTopologyView;
  readonly state: DaoDoView;
  readonly catalogs: DaoUiCatalogs;
}

function makeEnvelope(req: WireRequest): CommandEnvelope {
  return { kind: req.kind, locale: "en", payloadJson: JSON.stringify(req) };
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
        opts.push({
          id: rec["id"],
          name: typeof rec["name"] === "string" ? rec["name"] : rec["id"],
          desc: typeof rec["desc"] === "string" ? rec["desc"] : "",
          effect: typeof rec["effect"] === "string" ? rec["effect"] : "",
        });
      }
    }
    out.push({ id: gid, options: opts });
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
    const descParts: string[] = [];
    for (const m of mods) {
      if (typeof m !== "object" || m === null) continue;
      const mr = m as Record<string, unknown>;
      const stat = typeof mr["stat"] === "string" ? mr["stat"] : "";
      const val = typeof mr["value"] === "number" ? mr["value"] : 0;
      if (stat.length > 0) {
        statKeys.push(stat);
        descParts.push(`${stat}: ${val >= 0 ? "+" : ""}${val}`);
      }
    }
    out.set(id, {
      statKeys,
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

/** Bootstraps a live `SimHost` WASM Worker loaded with real Dao JSONs and Y200 state. */
export async function bootstrapDaoSession(
  onStatus: (msg: string) => void,
): Promise<DaoBootstrapBundle> {
  onStatus("Connecting SimHost WASM Worker...");
  const client = await createGameClient();
  try {
    onStatus("Fetching live Dao Do v5 & 301-Way definitions...");
    const [
      mapText,
      treeText,
      masteriesText,
      sideTreesText,
      daoText,
      edgeStylesText,
      capsText,
      y200Text,
    ] = await Promise.all([
      fetchJsonText("/assets/data/dao_do_map.json"),
      fetchJsonText("/assets/data/dao_do_tree.json"),
      fetchJsonText("/assets/data/dao_do_masteries.json"),
      fetchJsonText("/assets/data/dao_do_side_trees.json"),
      fetchJsonText("/assets/data/dao.json"),
      fetchJsonText("/assets/data/dao_do_edge_styles.json").catch(() => "{}"),
      fetchJsonText("/assets/data/dao_do_capabilities.json").catch(() => "{}"),
      fetchJsonText("/fixtures/y200_prestate.json"),
    ]);

    onStatus("Loading Dao Do graph into Rust SimHost...");
    const loadRes = await client.post(
      makeEnvelope({
        kind: "command",
        command: {
          kind: "load_game_data_files",
          files: {
            "dao_do_map.json": mapText,
            "dao_do_tree.json": treeText,
            "dao_do_masteries.json": masteriesText,
            "dao_do_side_trees.json": sideTreesText,
            "dao.json": daoText,
          },
        },
        locale: "en",
      }),
      { timeoutMs: 60_000 },
    );
    if (!loadRes.ok) {
      throw new Error(loadRes.error.message);
    }

    onStatus("Importing live Y200 character state...");
    const importRes = await client.post(
      makeEnvelope({
        kind: "command",
        command: { kind: "import_godot_json", json: y200Text },
        locale: "en",
      }),
      { timeoutMs: 60_000 },
    );
    if (!importRes.ok) {
      throw new Error(importRes.error.message);
    }

    onStatus("Fetching 8,066-node DaoDoTopology...");
    const [topology, state] = await Promise.all([
      fetchDaoTopology(client),
      fetchDaoState(client),
    ]);

    const masteryGroups = parseMasteryGroups(masteriesText);
    const masteryGroupById = new Map<string, MasteryGroupMeta>();
    for (const g of masteryGroups) masteryGroupById.set(g.id, g);

    const catalogs: DaoUiCatalogs = {
      edgeStyles: parseEdgeStyles(JSON.parse(edgeStylesText) as unknown),
      masteryGroups,
      masteryGroupById,
      ways: parseWayCatalog(daoText),
      sideTrees: parseSideTreeCatalog(sideTreesText),
      nodeMetaById: parseNodeMeta(mapText),
      capabilitiesById: parseCapabilities(capsText),
    };

    return { client, topology, state, catalogs };
  } catch (err) {
    await client.dispose();
    throw err;
  }
}

export async function fetchDaoTopology(client: PortGameClient): Promise<DaoDoTopologyView> {
  const res = await client.post(
    makeEnvelope({ kind: "view", view: { kind: "dao_do_topology" }, locale: "en" }),
    { timeoutMs: 60_000 },
  );
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseReply(res.payloadJson);
  if (reply.kind !== "dao_do_topology") {
    throw new Error(`Expected dao_do_topology, got ${reply.kind}`);
  }
  return reply;
}

export async function fetchDaoState(client: PortGameClient): Promise<DaoDoView> {
  const res = await client.post(
    makeEnvelope({
      kind: "view",
      view: { kind: "dao_do_state", person_id: null },
      locale: "en",
    }),
  );
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseReply(res.payloadJson);
  if (reply.kind !== "dao_do_state") {
    throw new Error(`Expected dao_do_state, got ${reply.kind}`);
  }
  return reply;
}

export async function fetchWayGraph(
  client: PortGameClient,
  wayId: string,
): Promise<DaoWayGraphView> {
  const res = await client.post(
    makeEnvelope({
      kind: "view",
      view: { kind: "dao_way_graph", way_id: wayId },
      locale: "en",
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
    makeEnvelope({ kind: "command", command, locale: "en" }),
  );
  if (!res.ok) {
    throw new Error(res.error.message);
  }
  const reply = parseReply(res.payloadJson);
  if (reply.kind === "action_ack") {
    return reply.message;
  }
  if (reply.kind === "error") {
    throw new Error(reply.error.message);
  }
  return "Done";
}
