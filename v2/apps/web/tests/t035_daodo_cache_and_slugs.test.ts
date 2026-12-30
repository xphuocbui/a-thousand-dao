/**
 * T-035 (web half): the Dao Do screen loads its static data once per locale and world, hovers ask the host
 * at most once per mark and revision, and no raw category / element / kind slug reaches the player.
 *
 * Real modules run against the shipped JSON files, a fake DOM and a fake `PortGameClient`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type {
  CommandEnvelope, DaoDoClusterMasteryView, DaoDoNodeDetailView, DaoDoTopologyView, DaoDoView, DaoSideTreeDto,
  DaoWayGraphView, Reply, ViewReq, WireRequest,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../src/client/port_protocol.js";
import type { DaoUiCatalogs } from "../src/ui/windows/dao_do/dao_data_client.js";
import type { MountedTree } from "./helpers/fake_dom.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const file of [`${base}.ts`, `${base}.tsx`]) {
        if (fs.existsSync(file)) return nextResolve(pathToFileURL(file).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith("/client/create_client.ts")) {
      return {
        format: "module", shortCircuit: true,
        source: "export const detectClientTransport = () => 'electron'; export const createGameClient = async () => { throw new Error('unused'); };",
      };
    }
    const usesGlob = url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts");
    if (!url.startsWith("file:") || !(url.endsWith(".tsx") || usesGlob)) return nextLoad(url, context);
    const raw = fs.readFileSync(fileURLToPath(url), "utf8").replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
    const out = ts.transpileModule(raw, {
      fileName: fileURLToPath(url),
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: out.outputText, shortCircuit: true };
  },
});

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../..");
const readData = <T>(rel: string): T => JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data", rel), "utf8")) as T;

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();

const fetched: string[] = [];
const fetchOverrides = new Map<string, () => Response>();
globalThis.fetch = async (input) => {
  const url = String(input);
  fetched.push(url);
  const override = fetchOverrides.get(url);
  if (override !== undefined) return override();
  const file = path.join(repoRoot, url);
  return fs.existsSync(file) ? new Response(fs.readFileSync(file)) : new Response(null, { status: 404 });
};
const countFetches = (url: string): number => fetched.filter((u) => u === url).length;

const { createElement, useState } = await import("react");
const { renderToStaticMarkup } = await import("react-dom/server");
const { publishSharedClient } = await import("../src/ui/shell/shared_session.js");
const { resetWorldModuleCaches } = await import("../src/ui/hud/world_reset_helpers.js");
const { bumpWindowRevisions } = await import("../src/ui/components/window_channels.js");
const { getWindowL10n, syncWindowLocaleFromDom } = await import("../src/ui/components/window_runtime.js");
const { bootstrapDaoSession, clearDaoStaticDataCache, fetchDaoState, fetchWayGraph, sendDaoCommand } = await import("../src/ui/windows/dao_do/dao_data_client.js");
const { localizeDaoTopology, parseOverlayRecords } = await import("../src/ui/windows/dao_do/dao_locale_overlay.js");
const { HoverDebouncer, KeyedSingleton, LruCache } = await import("../src/ui/windows/dao_do/dao_session_cache.js");
const { DAO_NODE_DETAIL_CACHE_CAPACITY, clearDaoNodeDetailCache, daoNodeDetailCacheSize, useDaoHoverCard } = await import(
  "../src/ui/windows/dao_do/use_dao_hover_card.js"
);
const { DAO_ELEMENT_FILTERS, formatDaoAreaSlug, formatSideTreeKind, formatWayCategory } = await import("../src/ui/windows/dao_do/dao_filters.js");
const { formatDaoStatName, formatElementName, resolveDaoNodeTitle } = await import("../src/ui/windows/dao_do/dao_card_format.js");
const { WayGlimpseCard } = await import("../src/ui/windows/dao_do/WayGlimpseCard.js");
const { SideTreePanel } = await import("../src/ui/windows/dao_do/SideTreePanel.js");
const { WayGlimpseModal } = await import("../src/ui/windows/dao_do/WayGlimpseModal.js");
const { WayHeaderPlaque } = await import("../src/ui/windows/dao_do/WayHeaderPlaque.js");
const { useDaoSession } = await import("../src/ui/windows/dao_do/use_dao_session.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");

type UiLocale = "en" | "vi" | "zh_CN";
type Card = ReturnType<typeof useDaoHoverCard>;
type CardArgs = Parameters<typeof useDaoHoverCard>[0];

/** Fire start 36 leads to a chain of 200 marks in cluster 5; only id 36 exists in the shipped map. */
const CHAIN = Array.from({ length: 200 }, (_, i) => 1_000_000 + i);
const TOPOLOGY: DaoDoTopologyView = {
  baseline: "t035", map_sha256: "t035", node_count: CHAIN.length + 1, edge_count: CHAIN.length,
  node_ids: [36, ...CHAIN], node_x: [0, ...CHAIN.map((_, i) => i + 1)], node_y: [0, ...CHAIN.map(() => 0)],
  node_kinds: ["start", ...CHAIN.map(() => "small")], node_areas: ["el:hoa", ...CHAIN.map(() => "el:hoa")],
  node_clusters: [0, ...CHAIN.map(() => 5)], node_flags: [0, ...CHAIN.map(() => 0)],
  node_names: ["Fire start", ...CHAIN.map((id) => `mark ${id}`)],
  edge_from: [36, ...CHAIN.slice(0, -1)], edge_to: CHAIN,
  cluster_ids: [5], cluster_cx: [1], cluster_cy: [0], cluster_radii: [30], cluster_is_keystone: [false],
  non_keystone_cluster_count: 1, keystone_cluster_count: 0,
};
const SIDE_TREE: DaoSideTreeDto = {
  tree_id: "tech:x", kind: "technique", template_id: "tech_kim", title: "Metal Edge Meridian (Canh Kim Mạch)",
  points_spent: 3, free_spent: 1, free_remaining: 2, free_available: 3,
  nodes: [{ id: "root", name: "Root", kind: "root", x: 0.5, y: 0.9, rank: 1, max_rank: 1, parents: [], desc: "" }],
  active: true, dormant: false, element: "kim", respec_cost_lt: 20,
};
const STATE: DaoDoView = {
  person_id: "p1", budget: { total: 9, open: 1, side: 2, way: 0, unspent: 6 }, start_id: 36, open_nodes: [36],
  masteries: [], side_trees: [SIDE_TREE],
  unlocked_ways: [{ way_id: "bang", name: "Băng Đạo", category: "element", accent: "", open_nodes: [], node_count: 1 }],
  glimpse_offers: [{ slot_index: 0, way_id: "am", name: "Ám Đạo", category: "arts", source: "wildcard", summary: "base summary" }],
  chaos_gate_open: false, build_deltas: [], topology_loaded: true, has_pending_glimpse: false, pending_glimpse_way_id: null,
  is_player: true, capabilities: [], pending_glimpse_rerolls_used: 0, dao_focus_category: null, respec_pills: 0,
  realm_index: 0, realm_label: "", mastery_budget: 0, mastery_remaining: 0, has_fifth_dao_slot: false, avatar_way_id: null,
  is_avatar_glimpse: false, max_rerolls: 0, resumed: false,
};
const WAY_GRAPH: DaoWayGraphView = {
  way_id: "bang", name: "Băng Đạo", title: "Băng Tâm", category: "element", summary: "base summary", accent: "",
  start_id: 0, nodes: [], edges: [], open_nodes: [],
};

function nodeDetail(nodeId: number, serial: number): DaoDoNodeDetailView {
  return {
    node_id: nodeId, name: `host ${serial}`, node_kind: "small", area: "el:hoa", gated: false, gate_open: false, scale: 1,
    mods: [], grants: [], effect: null, effect_rule: null, closes: null, cap_id: null, cap_name: null, cap_desc: null,
    cap_suppressed: false, cap_reason: null, open: false, planned: false, ok: true, reason: null, route: [nodeId], route_cost: 1,
    route_net_mods: [], route_purity_previews: [], breakthrough_raw_pp: null, breakthrough_curved_pp: null, cluster_mastery: null,
    can_unallocate_leaf: false, unallocate_cost_lt: 0, respec_pills: 0, subtree_respec_count: 0, subtree_respec_cost_lt: 0,
    subtree_respec_pills: 0, subtree_orphaned_masteries: 0,
  };
}
const MASTERY: DaoDoClusterMasteryView = {
  cluster_id: 5, valid: true, group_id: "fire_offense", group_name: "base", accent: "", unlocked: false, notable_ids: [],
  chosen_mastery_id: null, chosen_mastery_name: null, chosen_mastery_desc: null, allow_reallocate: true, budget: 0, spent: 0,
  remaining_points: 0, options: [],
};

/** Host double answering the Dao Do views and recording which were asked. */
class FakeHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  readonly views: ViewReq[] = [];
  detailGate: Promise<void> = Promise.resolve();
  masteryGate: Promise<void> = Promise.resolve();
  state: DaoDoView = STATE;
  failDetails = false;
  count(kind: ViewReq["kind"]): number { return this.views.filter((v) => v.kind === kind).length; }
  detailIds(): number[] { return this.views.flatMap((v) => (v.kind === "dao_do_node_detail" ? [v.node_id] : [])); }
  async post(envelope: CommandEnvelope): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as WireRequest;
    if (req.kind === "command") {
      return { revision: 0, ok: true, payloadJson: JSON.stringify({ kind: "action_ack", message: "ok" }), simHash: "0", rngState: "0" };
    }
    if (req.kind !== "view") throw new Error("unused");
    this.views.push(req.view);
    const serial = this.views.length;
    if (req.view.kind === "dao_do_node_detail") {
      await this.detailGate;
      if (this.failDetails) return { ok: false, error: { code: "sim_fault", message: "down" } };
    }
    if (req.view.kind === "dao_do_cluster_mastery") await this.masteryGate;
    const payload = JSON.stringify({ kind: req.view.kind, ...this.answer(req.view, serial) });
    return { revision: serial, ok: true, payloadJson: payload, simHash: "0", rngState: "0" };
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}
  private answer(view: ViewReq, serial: number): object {
    switch (view.kind) {
      case "world_summary": return { living_count: 5000, data_loaded: true, active_json_count: 10_000 };
      case "dao_do_topology": return TOPOLOGY;
      case "dao_do_state": return this.state;
      case "dao_way_graph": return WAY_GRAPH;
      case "dao_do_cluster_mastery": return MASTERY;
      case "dao_do_node_detail": return nodeDetail(view.node_id, serial);
      default: throw new Error(`unexpected view ${view.kind}`);
    }
  }
}

async function setLocale(locale: UiLocale | "en_PSEUDO"): Promise<void> {
  document.documentElement.setAttribute("data-locale", locale);
  syncWindowLocaleFromDom();
  await until(() => getWindowL10n().activeLocale() === locale, `locale ${locale}`);
}

/** A promise the test resolves by hand, to hold a host reply back. */
function gate(): { readonly held: Promise<void>; readonly release: () => void } {
  let release: () => void = () => undefined;
  const held = new Promise<void>((resolve) => { release = resolve; });
  return { held, release };
}

const BIG_CATALOGS = ["dao.json", "dao_do_map.json", "dao_do_masteries.json", "dao_do_side_trees.json"].map((f) => `/assets/data/${f}`);
const loads = (): number[] => BIG_CATALOGS.map(countFetches);
const open = (): ReturnType<typeof bootstrapDaoSession> => bootstrapDaoSession(() => undefined);

let host: FakeHost;
beforeEach(async () => {
  clearDaoStaticDataCache();
  clearDaoNodeDetailCache();
  fetchOverrides.clear();
  await setLocale("en");
  fetched.length = 0;
  host = new FakeHost();
  publishSharedClient(host);
});

describe("T-035 static catalogs and topology", () => {
  it("loads once for repeated and concurrent opens, but reads the live state every time", async () => {
    const [first, twin] = await Promise.all([open(), open()]);
    const again = await open();
    assert.deepEqual(loads(), [1, 1, 1, 1]);
    assert.equal(host.count("dao_do_topology"), 1);
    assert.equal(host.count("dao_do_state"), 3);
    for (const other of [twin, again]) {
      assert.equal(other.catalogs, first.catalogs);
      assert.equal(other.topology, first.topology);
    }
    assert.equal(first.catalogs.ways.length, 301);
  });

  it("survives a season change, which touches none of it", async () => {
    await open();
    bumpWindowRevisions("sim");
    await open();
    assert.deepEqual(loads(), [1, 1, 1, 1]);
    assert.equal(host.count("dao_do_topology"), 1);
  });

  it("reloads after a locale switch, a world switch, a new client and an explicit clear", async () => {
    await open();
    await setLocale("vi");
    await open();
    assert.deepEqual(loads(), [2, 2, 2, 2], "locale");
    resetWorldModuleCaches();
    await open();
    assert.deepEqual(loads(), [3, 3, 3, 3], "world");
    publishSharedClient(new FakeHost());
    await open();
    assert.deepEqual(loads(), [4, 4, 4, 4], "client");
    clearDaoStaticDataCache();
    await open();
    assert.deepEqual(loads(), [5, 5, 5, 5], "clear");
  });

  it("never keeps a failed or incomplete load, but accepts files that do not exist", async () => {
    fetchOverrides.set("/assets/data/dao.json", () => new Response(null, { status: 503 }));
    await assert.rejects(open(), /503/);
    fetchOverrides.set("/assets/data/dao.json", () => new Response(fs.readFileSync(path.join(repoRoot, "assets/data/dao.json"))));
    const overlay = "/assets/data/l10n/en/dao.json";
    fetchOverrides.set(overlay, () => new Response(null, { status: 500 }));
    assert.equal((await open()).catalogs.overlay?.ways.size, 0);
    fetchOverrides.set(overlay, () => new Response(null, { status: 404 }));
    const absent = await open();
    assert.equal(absent.catalogs.ways.find((w) => w.id === "am")?.name, "Ám Đạo", "base text stays");
    assert.equal(await open().then((b) => b.catalogs), absent.catalogs);
  });

  it("does not let a superseded load replace the newer one", async () => {
    const slot = new KeyedSingleton<string>();
    let finishOld: (v: { value: string; cacheable: boolean }) => void = () => undefined;
    const old = slot.load(["en"], () => new Promise((resolve) => { finishOld = resolve; }));
    const current = slot.load(["vi"], async () => ({ value: "vi", cacheable: true }));
    finishOld({ value: "en", cacheable: true });
    assert.deepEqual(await Promise.all([old, current]), ["en", "vi"]);
    assert.equal(slot.peek(), "vi");
  });

  it("RC-W4CL03-03a: never lends an overlay of another locale or an incomplete load", async () => {
    await setLocale("zh_CN");
    const { client } = await open();
    assert.equal((await fetchWayGraph(client, "bang")).name, "冰道");
    await setLocale("en");
    const graph = await fetchWayGraph(client, "bang");
    const state = await fetchDaoState(client);
    assert.deepEqual([graph.name, graph.title, state.unlocked_ways[0]?.name], ["Băng Đạo", "Băng Tâm", "Băng Đạo"]);

    const slot = new KeyedSingleton<string>();
    await slot.load(["en", 1], async () => ({ value: "partial", cacheable: false }));
    assert.deepEqual([slot.peek(["en"]), slot.peek()], [null, null]);
    await slot.load(["en", 1], async () => ({ value: "full", cacheable: true }));
    assert.deepEqual([slot.peek(["en"]), slot.peek(["en", 1]), slot.peek()], ["full", "full", "full"]);
    assert.deepEqual([slot.peek(["vi"]), slot.peek(["en", 2]), slot.peek(["en", 1, 0])], [null, null, null]);
  });

  it("localizes the first state even when an overlay file failed to load", async () => {
    await setLocale("vi");
    fetchOverrides.set("/assets/data/l10n/vi/dao_do_map.json", () => new Response(null, { status: 500 }));
    const trees = readData<Overlay>("l10n/vi/dao_do_side_trees.json").records;
    assert.equal((await open()).state.side_trees[0]?.title, trees["tech_kim"]?.["title"]);
  });
});

describe("T-035 live useDaoSession", () => {
  type Params = Parameters<typeof useDaoSession>[0];
  let tree: MountedTree | null = null;
  let tooltipResets = 0;
  const onResetTooltips = (): void => { tooltipResets += 1; };
  const refs = {
    searchInputRef: { current: null }, bundleRef: { current: null } as Params["bundleRef"],
    mainPayloadRef: { current: null } as Params["mainPayloadRef"], wayPayloadRef: { current: null } as Params["wayPayloadRef"],
    lastFramedWayIdRef: { current: null } as Params["lastFramedWayIdRef"], benchCancelRef: { current: false },
  };
  let ui: ReturnType<typeof useScreenState>;
  /** The slice of `DaoDoScreen` state the session hook writes. */
  function useScreenState() {
    const [bundle, setBundle] = useState<Params["bundle"]>(null);
    const [daoState, setDaoState] = useState<DaoDoView | null>(null);
    const [activeTab, setActiveTab] = useState<Parameters<Params["setActiveTab"]>[0]>("dao_do");
    const [activeWay, setActiveWay] = useState<DaoWayGraphView | null>(null);
    const [plannedRoute, setPlannedRoute] = useState<number[]>([]);
    const [selectedNodeId, setSelectedNodeId] = useState<number | null>(null);
    const [selectedWayNodeId, setSelectedWayNodeId] = useState<number | null>(null);
    const [loadingMsg, setLoadingMsg] = useState("");
    return {
      bundle, setBundle, daoState, setDaoState, activeTab, setActiveTab, activeWay, setActiveWay, plannedRoute, setPlannedRoute,
      selectedNodeId, setSelectedNodeId, selectedWayNodeId, setSelectedWayNodeId, loadingMsg, setLoadingMsg,
    };
  }
  const ignore = (): void => undefined;
  function SessionProbe({ locale }: { readonly locale: UiLocale }): null {
    ui = useScreenState();
    useDaoSession({
      ...refs, ...ui, subjectPersonId: null, locale, masteryPopoverCluster: null, seedsOpen: false, benchOpen: false,
      setPlayerPersonId: ignore, setPendingGlimpseLocal: ignore, setMasteryPopoverCluster: ignore, setSeedsOpen: ignore,
      setBenchOpen: ignore, setGlimpseModalOpen: ignore, setGlimpseModalSlot: ignore, setRootElements: ignore,
      setErrorMsg: ignore, setStatusMsg: ignore, onResetTooltips,
    });
    return null;
  }
  const markName = (): string | undefined => refs.mainPayloadRef.current?.names[0];
  const switchLocale = async (locale: UiLocale): Promise<void> => {
    await setLocale(locale);
    tree?.render(createElement(SessionProbe, { locale }));
  };
  /** Opens Way "bang" the way the screen and its scene do. */
  const viewWay = async (): Promise<void> => {
    ui.setActiveTab("the_way");
    ui.setActiveWay(await fetchWayGraph(host, "bang"));
    ui.setSelectedWayNodeId(7);
    refs.lastFramedWayIdRef.current = "bang";
    await settle(20);
  };
  beforeEach(async () => {
    tree = await mountTree(createElement(SessionProbe, { locale: "en" }));
    await until(() => refs.bundleRef.current !== null && ui.daoState !== null, "first load");
    tooltipResets = 0;
  });
  afterEach(() => { tree?.unmount(); tree = null; });

  it("RC-W4CL03-03b: a live locale switch reloads names, state and the open Way, and keeps tab and plan", async () => {
    await viewWay();
    ui.setPlannedRoute([CHAIN[0] ?? 0]);
    await settle(20);
    assert.deepEqual([markName(), ui.activeWay?.name], ["Fire start", "Băng Đạo"]);

    await switchLocale("zh_CN");
    await until(() => ui.activeWay?.name === "冰道", "Chinese Way");
    assert.deepEqual([markName(), ui.daoState?.unlocked_ways[0]?.name, ui.activeWay?.title], ["火起点", "冰道", "冰心"]);
    assert.deepEqual([ui.activeTab, ui.plannedRoute, ui.selectedWayNodeId, ui.loadingMsg], ["the_way", [CHAIN[0]], 7, ""]);
    assert.notEqual(refs.wayPayloadRef.current, null);
    assert.equal(tooltipResets, 1);

    await switchLocale("en");
    await until(() => ui.activeWay?.name === "Băng Đạo", "Hán-Việt Way again, no Chinese left behind");
    assert.deepEqual([markName(), ui.activeWay?.title], ["Fire start", "Băng Tâm"]);
  });

  it("keeps the old bundle usable while a locale loads, drops an unseen Way and does not reopen a waiting glimpse", async () => {
    await viewWay();
    ui.setActiveTab("dao_do");
    refs.lastFramedWayIdRef.current = null;
    host.state = { ...STATE, has_pending_glimpse: true, pending_glimpse_way_id: "am" };
    await setLocale("vi");
    const before = refs.bundleRef.current;
    tree?.render(createElement(SessionProbe, { locale: "vi" }));
    await until(() => ui.loadingMsg !== "", "reload started");
    assert.equal(refs.bundleRef.current, before);
    await until(() => refs.bundleRef.current !== before, "reload");
    await settle(20);
    assert.deepEqual([ui.activeTab, ui.activeWay, ui.loadingMsg], ["dao_do", null, ""]);
  });

  it("RC-W4CL03-03b: a world switch while open reloads and resets the plan, selection and Way", async () => {
    await viewWay();
    ui.setPlannedRoute([1]);
    ui.setSelectedNodeId(1);
    await settle(20);
    const [before, asked] = [refs.bundleRef.current, host.count("dao_do_state")];
    resetWorldModuleCaches();
    await until(() => refs.bundleRef.current !== null && refs.bundleRef.current !== before, "new world");
    await settle(20);
    assert.equal(host.count("dao_do_state"), asked + 1);
    assert.deepEqual([ui.activeTab, ui.activeWay, ui.plannedRoute, ui.selectedNodeId, ui.selectedWayNodeId], ["dao_do", null, [], null, null]);
    assert.equal(refs.lastFramedWayIdRef.current, null);
  });
});

describe("T-035 hover node details", () => {
  let tree: MountedTree | null = null;
  let card: Card;
  let args: CardArgs;
  afterEach(() => { tree?.unmount(); tree = null; });

  async function mountCard(patch: Partial<CardArgs> = {}): Promise<void> {
    const bundle = await open();
    host.views.length = 0;
    args = {
      activeTab: "dao_do", activeWay: null, daoState: STATE, openSet: new Set([36]), plannedRoute: [], selectedWayNodeId: null,
      subjectPersonId: null, locale: "en", bundleRef: { current: bundle },
      mainPayloadRef: { current: buildMainGraphPayload(bundle.topology) }, wayPayloadRef: { current: null },
      setSelectedNodeId() {}, setSelectedWayNodeId() {}, setPlannedRoute() {}, setStatusMsg() {}, ...patch,
    };
    tree = await mountTree(createElement(Probe, { args }));
    await until(() => card !== undefined, "hook");
    await settle(20);
  }
  function Probe({ args: a }: { readonly args: CardArgs }): string { card = useDaoHoverCard(a); return card.hoverNodeDetail?.name ?? "-"; }
  const pick = (nodeRawId: number | null, clusterId: number | null = null): void =>
    card.handleHoverPick({ nodeRawId, clusterId } as Parameters<Card["handleHoverPick"]>[0], 1, 1);
  const [A, B, C] = CHAIN as [number, number, number];
  const rest = (): Promise<void> => settle(100);

  it("previews at once and asks only for the mark the pointer rests on", async () => {
    await mountCard();
    for (const id of CHAIN.slice(0, 30)) pick(id);
    await settle(10);
    assert.equal(tree?.text(), `mark ${CHAIN[29]}`, "instant preview");
    assert.deepEqual(host.detailIds(), []);
    await rest();
    assert.deepEqual(host.detailIds(), [CHAIN[29]]);
    assert.equal(tree?.text(), "host 1");
  });

  it("drops the pending request on leave, clear, tab change and unmount", async () => {
    await mountCard();
    pick(A); pick(null);
    await rest();
    pick(A); card.clearHoverCard();
    await rest();
    pick(A);
    tree?.render(createElement(Probe, { args: { ...args, activeTab: "the_way" } }));
    await rest();
    tree?.render(createElement(Probe, { args }));
    await settle(20);
    pick(B);
    tree?.unmount();
    tree = null;
    await rest();
    assert.deepEqual(host.views, []);
  });

  it("answers a revisited mark from the cache without a request, also after reopening the screen", async () => {
    await mountCard();
    pick(A); await rest();
    pick(B); await rest();
    pick(A);
    await settle(10);
    assert.equal(tree?.text(), "host 1", "no wait for the debounce");
    assert.deepEqual(card.hoverRoute, [A]);
    card.handleStepNode(B, 1, 1);
    await rest();
    assert.deepEqual(host.detailIds(), [A, B]);
    tree?.unmount();
    await mountCard();
    pick(A);
    await rest();
    assert.deepEqual(host.detailIds(), []);
  });

  it("asks again when the revision, world, locale, planned route or person differs", async () => {
    await mountCard();
    const revisit = async (what: string): Promise<void> => {
      const before = host.detailIds().length;
      pick(null); pick(A);
      await rest();
      assert.equal(host.detailIds().length, before + 1, what);
      pick(null); pick(A);
      await rest();
      assert.equal(host.detailIds().length, before + 1, `${what}, second visit`);
    };
    const rerender = async (patch: Partial<CardArgs>): Promise<void> => {
      tree?.render(createElement(Probe, { args: { ...args, ...patch } }));
      await settle(20);
    };
    await revisit("first");
    bumpWindowRevisions("sim");
    await revisit("revision");
    resetWorldModuleCaches();
    await revisit("world");
    await setLocale("vi");
    await revisit("locale");
    await rerender({ plannedRoute: [B] });
    await revisit("plan");
    await rerender({ plannedRoute: [B], subjectPersonId: "p2" });
    await revisit("person");
  });

  it("RC-W4CL03-03c: a world reset frees both caches at once, and a late reply does not refill them", async () => {
    await setLocale("zh_CN");
    await mountCard();
    pick(A); await rest();
    const client = args.bundleRef.current?.client ?? host;
    assert.deepEqual([daoNodeDetailCacheSize(), (await fetchDaoState(client)).unlocked_ways[0]?.name], [1, "冰道"]);
    const { held, release } = gate();
    host.detailGate = held;
    pick(B); await rest();
    resetWorldModuleCaches();
    assert.equal(daoNodeDetailCacheSize(), 0);
    assert.equal((await fetchDaoState(client)).unlocked_ways[0]?.name, "Băng Đạo", "no overlay of the previous world");
    release();
    await settle(20);
    assert.equal(daoNodeDetailCacheSize(), 0);
  });

  it("RC-W4CL03-04a: a reply on its way is dropped on tab and person change and on unmount", async () => {
    await mountCard();
    const rerender = async (patch: Partial<CardArgs>): Promise<void> => {
      tree?.render(createElement(Probe, { args: { ...args, ...patch } }));
      await settle(20);
    };
    for (const patch of [{ activeTab: "the_way" }, { subjectPersonId: "p2" }] as const) {
      const detail = gate();
      host.detailGate = detail.held;
      const asked = host.detailIds().length;
      pick(A); await rest();
      assert.equal(host.detailIds().length, asked + 1, "request is out");
      assert.deepEqual(card.hoverRoute, [A]);
      await rerender(patch);
      detail.release();
      await settle(20);
      assert.deepEqual([card.hoverNodeDetail, card.hoverRoute], [null, []], `node, ${JSON.stringify(patch)}`);

      await rerender({});
      const mastery = gate();
      host.masteryGate = mastery.held;
      pick(null, 5); await rest();
      await rerender(patch);
      mastery.release();
      await settle(20);
      assert.equal(card.hoverMasteryDetail, null, `mastery, ${JSON.stringify(patch)}`);
      await rerender({});
      clearDaoNodeDetailCache();
    }
    const last = gate();
    host.detailGate = last.held;
    card.handleSelectNode(C, 1, 1);
    const shown = card;
    tree?.unmount();
    tree = null;
    last.release();
    await settle(20);
    assert.equal(card, shown, "no render after unmount");
  });

  it("RC-W4CL03-04b: a cluster reply does not come back over the mark reached meanwhile", async () => {
    await mountCard();
    const moves: readonly (readonly [string, () => void])[] = [
      ["hover pick", () => pick(A)],
      ["hover node", () => card.handleHoverNode(B, 1, 1)],
      ["select", () => card.handleSelectNode(C, 1, 1)],
    ];
    for (const [what, move] of moves) {
      const { held, release } = gate();
      host.masteryGate = held;
      const asked = host.count("dao_do_cluster_mastery");
      pick(null, 5); await rest();
      assert.equal(host.count("dao_do_cluster_mastery"), asked + 1, `${what}: request is out`);
      move();
      release();
      await settle(20);
      assert.equal(card.hoverMasteryDetail, null, what);
      pick(null);
    }
  });

  it("RC-W4CL03-05: asks again after a standalone command and for another client", async () => {
    await mountCard();
    pick(A); await rest();
    await sendDaoCommand(host, { kind: "dao_choose_start", start_id: 36 });
    pick(null); pick(A); await rest();
    assert.deepEqual(host.detailIds(), [A, A], "command");
    tree?.unmount();
    host = new FakeHost();
    publishSharedClient(host);
    await mountCard();
    pick(A); await rest();
    assert.deepEqual(host.detailIds(), [A], "client");
  });

  it("RC-W4CL03-05: files a reply under the revision it was asked at, not the one the hover began at", async () => {
    await mountCard();
    pick(A);
    await settle(10);
    bumpWindowRevisions("sim");
    await rest();
    pick(null); pick(A); await rest();
    assert.deepEqual(host.detailIds(), [A]);
  });

  it("sends a click at once, joins a request in flight and never caches a failure", async () => {
    await mountCard();
    let release: () => void = () => undefined;
    host.detailGate = new Promise((resolve) => { release = resolve; });
    pick(B); await rest();
    pick(null); pick(B); await rest();
    assert.deepEqual(host.detailIds(), [B], "joined");
    release();
    await settle(20);
    card.handleSelectNode(C, 1, 1);
    assert.equal(host.count("dao_do_node_detail"), 2, "click is not debounced");
    await settle(20);
    card.clearHoverCard();
    await settle(20);
    host.failDetails = true;
    pick(A); await rest();
    host.failDetails = false;
    pick(null); pick(A); await rest();
    assert.deepEqual(host.detailIds().slice(2), [A, A]);
  });

  it("debounces cluster cards with the same timer and localizes them", async () => {
    await setLocale("vi");
    await mountCard({ locale: "vi" });
    pick(A); pick(null, 5);
    await rest();
    assert.deepEqual(host.views.map((v) => v.kind), ["dao_do_cluster_mastery"]);
    assert.equal(card.hoverMasteryDetail?.group_name, readData<Overlay>("l10n/vi/dao_do_masteries.json").records["group:fire_offense"]?.["name"]);
  });

  it("keeps the cache bounded", async () => {
    await mountCard();
    for (const id of CHAIN) card.handleSelectNode(id, 1, 1);
    await until(() => daoNodeDetailCacheSize() === DAO_NODE_DETAIL_CACHE_CAPACITY, "full cache");
    await settle(50);
    assert.equal(host.count("dao_do_node_detail"), CHAIN.length);
    assert.equal(daoNodeDetailCacheSize(), DAO_NODE_DETAIL_CACHE_CAPACITY);
  });

  it("evicts the least recently used entry and runs only the last scheduled hover", async () => {
    const lru = new LruCache<number>(2);
    lru.set("a", 1); lru.set("b", 2); lru.get("a"); lru.set("c", 3);
    assert.deepEqual([lru.get("a"), lru.get("b"), lru.get("c"), lru.size], [1, undefined, 3, 2]);
    const ran: string[] = [];
    const timer = new HoverDebouncer(5);
    timer.schedule(() => ran.push("x")); timer.schedule(() => ran.push("y"));
    await settle(30);
    timer.schedule(() => ran.push("z")); timer.cancel();
    await settle(30);
    assert.deepEqual(ran, ["y"]);
  });
});

interface Overlay { readonly records: Readonly<Record<string, Readonly<Record<string, string>>>> }
interface RawWay {
  readonly id: string; readonly category: string; readonly name: string; readonly title: string; readonly summary: string;
  readonly dao_quote: string; readonly theme_stats?: readonly string[];
}
interface RawTemplate { readonly kind: string; readonly element: string }

const WAYS = readData<{ readonly ways: readonly RawWay[] }>("dao.json").ways;
const TEMPLATES = Object.values(readData<{ readonly templates: Readonly<Record<string, RawTemplate>> }>("dao_do_side_trees.json").templates);
const AREAS = [...new Set(readData<{ readonly nodes: readonly { readonly area: string }[] }>("dao_do_map.json").nodes.map((n) => n.area))];
const CATEGORIES = [...new Set(WAYS.map((w) => w.category))];
const KINDS = [...new Set(TEMPLATES.map((t) => t.kind))];
const ELEMENTS = ["kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "quang", "am", "hon_don"];
const LOCALES: readonly UiLocale[] = ["en", "vi", "zh_CN"];
const BASE_WAY = new Map(WAYS.map((w) => [w.id, w]));

describe("T-035 Tier-2 locale overlays", () => {
  it("RC-W4CL03-01: English keeps the Hán-Việt name and title of every Way, and still scrubs its prose", async () => {
    const en = readData<Overlay>("l10n/en/dao.json").records;
    for (const locale of ["en", "en_PSEUDO"] as const) {
      await setLocale(locale);
      const { catalogs, state, client } = await open();
      const way = (id: string) => catalogs.ways.find((w) => w.id === id);
      assert.equal(catalogs.ways.length, 301);
      assert.deepEqual(catalogs.ways.filter((w) => w.name !== BASE_WAY.get(w.id)?.name || w.title !== BASE_WAY.get(w.id)?.title || /^Dao of /i.test(w.name)), []);
      assert.deepEqual(["am", "dieu", "bang"].map((id) => [way(id)?.name, way(id)?.title]), [["Ám Đạo", "Dạ Hành"], ["Điếu Đạo", "Hàn Giang Độc Điếu"], ["Băng Đạo", "Băng Tâm"]]);
      assert.match(way("bich_thuy")?.summary ?? "", /spirit qi/);
      assert.match(way("chi_finger")?.summary ?? "", /seal meridians and/);
      assert.ok(catalogs.ways.every((w) => w.summary === en[w.id]?.["summary"]));
      assert.ok([...(catalogs.extras?.wayExtrasById ?? [])].every(([id, w]) => w.gloss === en[id]?.["gloss"] && w.daoQuote === en[id]?.["dao_quote"]));
      assert.equal(catalogs.capabilitiesById.get(1)?.name, "Twin Arms in Harmony");
      const graph = await fetchWayGraph(client, "bang");
      assert.deepEqual([state.unlocked_ways[0]?.name, state.glimpse_offers[0]?.name, graph.name, graph.title], ["Băng Đạo", "Ám Đạo", "Băng Đạo", "Băng Tâm"]);
      assert.deepEqual([state.glimpse_offers[0]?.summary, graph.summary], [en["am"]?.["summary"], en["bang"]?.["summary"]]);
    }
  });

  it("shows the shipped translation of every Way, mark, mastery, capability and side-tree", async () => {
    for (const locale of LOCALES) {
      await setLocale(locale);
      const { catalogs, topology, state, client } = await open();
      const rec = (file: string): Overlay["records"] => readData<Overlay>(`l10n/${locale}/${file}.json`).records;
      const ways = rec("dao");
      /** Way names and titles are Hán-Việt in English (Tier 1a) and translated in Chinese. */
      const label = (id: string, field: "name" | "title"): string | undefined => (locale === "en" ? BASE_WAY.get(id)?.[field] : ways[id]?.[field]);
      assert.ok(catalogs.ways.every((w) => w.name === label(w.id, "name") && w.title === label(w.id, "title") && w.summary === ways[w.id]?.["summary"]));
      assert.ok([...(catalogs.extras?.wayExtrasById ?? [])].every(([id, w]) => w.gloss === ways[id]?.["gloss"] && w.daoQuote.length > 0 && w.daoQuote === (ways[id]?.["dao_quote"] ?? BASE_WAY.get(id)?.dao_quote)));
      const masteries = rec("dao_do_masteries");
      for (const g of catalogs.masteryGroups) {
        const name = masteries[`group:${g.id}`]?.["name"];
        assert.deepEqual([g.name, catalogs.extras?.masteryMeta.groupNameById.get(g.id), catalogs.masteryGroupById.get(g.id)], [name, name, g]);
        assert.ok(g.options.every((o) => o.name === masteries[o.id]?.["name"] && o.desc === masteries[o.id]?.["desc"]));
      }
      const caps = rec("dao_do_capabilities");
      assert.ok([...catalogs.capabilitiesById].every(([id, c]) => c.name === caps[id]?.["name"] && c.desc === caps[id]?.["desc"]));
      const trees = rec("dao_do_side_trees");
      assert.ok(catalogs.sideTrees.every((t) => t.title === trees[t.id]?.["title"] && t.subtitle === trees[t.id]?.["subtitle"]));
      assert.equal(topology.node_names[0], rec("dao_do_map")["36"]?.["name"]);
      assert.equal(TOPOLOGY.node_names[0], "Fire start", "host reply is not mutated");
      // Host replies carry base-language names, on open and on every later refresh.
      for (const view of [state, await fetchDaoState(client)]) {
        assert.equal(view.side_trees[0]?.title, trees["tech_kim"]?.["title"]);
        assert.equal(view.unlocked_ways[0]?.name, label("bang", "name"));
        assert.deepEqual([view.glimpse_offers[0]?.name, view.glimpse_offers[0]?.summary], [label("am", "name"), ways["am"]?.["summary"]]);
      }
      const graph = await fetchWayGraph(client, "bang");
      assert.deepEqual([graph.name, graph.title, graph.category], [label("bang", "name"), label("bang", "title"), "element"]);
      if (locale === "zh_CN") assert.deepEqual([graph.name, graph.title, state.glimpse_offers[0]?.name], ["冰道", "冰心", "暗道"]);
    }
  });

  it("titles an unnamed road in the active language, not with the host's English placeholder", async () => {
    await setLocale("vi");
    const { overlay } = (await open()).catalogs;
    assert.ok(overlay);
    const { node_names } = localizeDaoTopology({ ...TOPOLOGY, node_names: ["Fire start", "Road", "mark"] }, overlay);
    assert.deepEqual(node_names.slice(1), ["", "mark"]);
    assert.equal(resolveDaoNodeTitle(node_names[1], "road", "vi"), "Đạo Lộ");
    assert.equal(resolveDaoNodeTitle(node_names[1], "road", "zh_CN"), "道脉");
  });

  it("ignores malformed files and blank translations", () => {
    for (const bad of ["", "<!doctype html>", "null", "[]", '{"records":7}', '{"records":{"a":null}}']) assert.equal(parseOverlayRecords(bad).size, 0, bad);
    assert.deepEqual(parseOverlayRecords('{"records":{"a":{"name":" ","desc":"x","n":1}}}').get("a"), { desc: "x" });
  });
});

describe("T-035 leaked slugs", () => {
  /** A label is clean when it is not the slug, carries no slug punctuation and (in Vietnamese and Chinese) no English fallback. */
  const assertLabel = (slug: string, format: (slug: string, locale: UiLocale) => string): void => {
    const [en, vi] = [format(slug, "en"), format(slug, "vi")];
    for (const label of [en, vi]) assert.ok(label.length > 0 && label !== slug && !/[_:]/.test(label), `${slug} -> ${label}`);
    assert.notEqual(vi, en, `${slug} has no Vietnamese label`);
    assert.match(format(slug, "zh_CN"), /^[^A-Za-z_:]*\p{Script=Han}[^A-Za-z_:]*$/u, `${slug} has no Chinese label`);
  };
  const textOf = (html: string): string => html.replace(/<style[\s\S]*?<\/style>/g, "").replace(/<[^>]+>/g, " ").replace(/\s+/g, " ");
  const RAW = [...CATEGORIES, ...KINDS, ...ELEMENTS];
  /** Raw slugs are lower case; EN labels are capitalized and VI labels differ, so a whole-word match is a leak. */
  const assertNoSlug = (text: string, where: string): void => {
    const words = new Set(text.split(/[^\p{L}\p{N}_]+/u));
    assert.deepEqual(RAW.filter((slug) => words.has(slug)), [], `${where}: ${text}`);
    assert.doesNotMatch(text, /[a-z]+_[a-z]+/, where);
  };

  it("labels every shipped category, kind, element and land in every language", () => {
    assert.equal(CATEGORIES.length, 10);
    for (const slug of [...CATEGORIES, "other", "way"]) assertLabel(slug, formatWayCategory);
    for (const slug of KINDS) assertLabel(slug, formatSideTreeKind);
    for (const slug of [...ELEMENTS, ...TEMPLATES.map((t) => t.element)]) assertLabel(slug, formatElementName);
    for (const slug of AREAS) assertLabel(slug, formatDaoAreaSlug);
  });

  it("switches the land filter chips with the UI locale", async () => {
    const labels = (): string[] => DAO_ELEMENT_FILTERS.map((f) => f.label);
    assert.deepEqual(labels().slice(0, 2), ["All lands", "Fire (Hỏa)"]);
    await setLocale("vi");
    assert.deepEqual(labels(), ["Mọi vùng", "Hỏa", "Thổ", "Kim", "Thủy", "Mộc", "Quang", "Ám", "Lôi", "Phong", "Hỗn Độn"]);
    await setLocale("zh_CN");
    assert.deepEqual(labels(), ["全部地域", "火", "土", "金", "水", "木", "光", "暗", "雷", "风", "混沌"]);
  });

  it("renders offer cards of every category without a slug", () => {
    for (const locale of LOCALES) {
      for (const category of CATEGORIES) {
        const html = renderToStaticMarkup(createElement(WayGlimpseCard, {
          offer: { slot_index: 0, way_id: "x", name: "X", category, source: "wildcard", summary: "S" },
          catalogMeta: undefined, wayExtra: undefined, activeWay: null, isSelected: false, busy: false, locale,
          l10n: getWindowL10n(), onSelect() {}, onInspect() {},
        }));
        const text = textOf(html);
        assertNoSlug(text, `${category} ${locale}`);
        assert.ok(text.split(formatWayCategory(category, locale)).length > 2, "subtitle and pill");
      }
    }
  });

  it("RC-W4CL03-06: names every theme stat with its glossary term", () => {
    const stats = [...new Set(WAYS.flatMap((w) => w.theme_stats ?? []))];
    assert.equal(stats.length, 68);
    for (const stat of stats) {
      for (const locale of ["en", "vi"] as const) assert.doesNotMatch(formatDaoStatName(stat, locale), /_|Khi Huyet|Linh Luc|Than Thuc|Tam Ma|Dan Doc|Ngo Tinh|Can Cot/, stat);
      assert.match(formatDaoStatName(stat, "zh_CN"), /\p{Script=Han}/u, stat);
    }
    assert.deepEqual(LOCALES.map((l) => formatDaoStatName("khi_huyet_pct", l)), ["Max Health", "Khí Huyết", "气血上限"]);
  });

  it("RC-W4CL03-06: renders the Way plaque and its capstone list without a slug", async () => {
    const extra = [...((await open()).catalogs.extras?.wayExtrasById.values() ?? [])].find((w) => w.capstones.length > 0);
    const capstone = extra?.capstones[0];
    assert.ok(extra !== undefined && capstone !== undefined);
    const notRun = { en: "Out-of-fight", vi: "Ngoài trận", zh_CN: "非战斗" };
    for (const locale of LOCALES) {
      for (const category of CATEGORIES) {
        const plaque = await mountTree(createElement(WayHeaderPlaque, {
          activeWay: { ...WAY_GRAPH, name: "X", title: "", category }, catalogMeta: undefined,
          extra: { ...extra, gloss: "", daoQuote: "", themeStats: ["khi_huyet_pct", "linh_luc_pct"], capstones: [{ ...capstone, closes: "", rivals: [], name: "Cap", notRun: true }] },
          unlocked: true, isAvatar: false, plannedCount: 0, locale, l10n: getWindowL10n(),
        }));
        await until(() => plaque.find("btn-way-capstones-tip") !== null, "plaque");
        plaque.click("btn-way-capstones-tip");
        await until(() => plaque.find("way-capstone-not-run") !== null, "capstones");
        assertNoSlug(plaque.text(), `plaque ${category} ${locale}`);
        for (const label of [formatWayCategory(category, locale), formatDaoStatName("linh_luc_pct", locale), notRun[locale]]) {
          assert.ok(plaque.text().includes(label), `${label} ${locale}`);
        }
        plaque.unmount();
      }
    }
  });

  it("RC-W4CL03-06: labels the focus categories of the glimpse modal but still submits the slug", async () => {
    for (const locale of LOCALES) {
      await setLocale(locale);
      const modal = await mountTree(createElement(WayGlimpseModal, {
        offers: [], waysCatalog: [], activeWay: null, unspentPoints: 0, busy: false,
        onCommitGlimpse() {}, onConfirmUnlock() {}, onDeclineGlimpse() {}, onInspectWay() {}, onClose() {},
      }));
      // The modal is a portal into the body, outside the mounted container.
      const select = (): ReturnType<MountedTree["find"]> =>
        Reflect.apply(Reflect.get(document.body, "findByAttribute"), document.body, ["data-testid", "select-glimpse-focus-category"]);
      await until(() => select() !== null, "modal");
      const options = (select()?.options ?? []).slice(1);
      assert.deepEqual(options.map((o) => o.getAttribute("value")), [...CATEGORIES].sort());
      assert.deepEqual(options.map((o) => o.textContent), [...CATEGORIES].sort().map((c) => formatWayCategory(c, locale)));
      modal.unmount();
      await settle(10);
    }
  });

  it("renders held side-trees, the template list and the template preview without a slug", async () => {
    for (const locale of LOCALES) {
      await setLocale(locale);
      const catalogs: DaoUiCatalogs = (await open()).catalogs;
      for (const side_trees of [[{ ...SIDE_TREE, title: "T" }, { ...SIDE_TREE, tree_id: "item:y", kind: "item", title: "I" }], []]) {
        // The English empty-state hint uses the word "technique" as prose.
        const text = textOf(renderToStaticMarkup(createElement(SideTreePanel, {
          state: { ...STATE, side_trees }, catalog: catalogs.sideTrees, payWithPill: false, busy: false,
          onApply() {}, onUnallocate() {}, onTogglePill() {},
        }))).replace("Equip a technique or artifact", "");
        assertNoSlug(text, `side-trees ${locale}`);
        for (const kind of KINDS) assert.ok(text.includes(formatSideTreeKind(kind, locale)), `${kind} ${locale}`);
        if (locale !== "en") assert.doesNotMatch(text, /\b(?:pts|free|nodes|left|spent)\b/);
      }
    }
  });
});
