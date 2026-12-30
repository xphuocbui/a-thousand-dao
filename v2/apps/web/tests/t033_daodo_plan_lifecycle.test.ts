/**
 * T-033 Web UI: one Dao Do plan for the main map, the Side-Trees and the Way.
 *
 * Mounts the real `DaoDoScreen` over a host double that keeps its own state, so Allocate, Reset, the leave
 * guard and the `D` hotkey run the shipped code. Pure rules (routes, prices, revalidation) are tested below it.
 *
 * Run: `node --test v2/apps/web/tests/t033_daodo_plan_lifecycle.test.ts`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type {
  Command, CommandEnvelope, DaoDoNodeDetailView, DaoDoTopologyView, DaoDoView, DaoSideTreeDto, DaoWayGraphNodeDto,
  DaoWayGraphView, Reply, ViewReq, WireRequest,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../src/client/port_protocol.js";
import type { DaoPlan } from "../src/ui/windows/dao_do/dao_plan_store.js";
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
    if (url.endsWith(".css")) return { format: "module", shortCircuit: true, source: "" };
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
const daoDir = path.join(repoRoot, "v2/apps/web/src/ui/windows/dao_do");
const readDao = (name: string): string => fs.readFileSync(path.join(daoDir, name), "utf8");

const { installFakeDom, mountTree } = await import("./helpers/fake_dom.js");
installFakeDom();
// The minimap draws on a canvas; without a 2D context it skips drawing.
Reflect.set(HTMLElement.prototype, "getContext", () => null);
const MAP_URL = "/assets/data/dao_do_map.json";
globalThis.fetch = async (input) => {
  const file = path.join(repoRoot, String(input));
  if (!fs.existsSync(file)) return new Response(null, { status: 404 });
  if (String(input) !== MAP_URL) return new Response(fs.readFileSync(file));
  // The shipped map plus the fixture's marks, whose Fire Attack mods put cluster 5 in the Fire Mastery group.
  const map = JSON.parse(fs.readFileSync(file, "utf8")) as { readonly nodes: readonly object[] };
  const marks = CHAIN.map((id) => ({ id, mods: [{ stat: "attack_pct", scope: ["hoa"], value: 3, w: 1 }] }));
  return new Response(JSON.stringify({ ...map, nodes: [...map.nodes, ...marks] }));
};

const { act, createElement, StrictMode } = await import("react");
Reflect.set(globalThis, "IS_REACT_ACT_ENVIRONMENT", true);
const { publishSharedClient } = await import("../src/ui/shell/shared_session.js");
const { resetWorldModuleCaches } = await import("../src/ui/hud/world_reset_helpers.js");
const { bindSharedSession, getWindowL10n, syncWindowLocaleFromDom } = await import("../src/ui/components/window_runtime.js");
const { bindFullScreenControls } = await import("../src/ui/components/full_screen_bridge.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const { DaoDoScreen } = await import("../src/ui/windows/dao_do/DaoDoScreen.js");
const { DaoNodeHoverCard } = await import("../src/ui/windows/dao_do/DaoNodeHoverCard.js");
const { DaoApplyConfirmRow } = await import("../src/ui/windows/dao_do/DaoPlanConfirmRows.js");
const { FULLSCREEN_ESC_UNWIND_EVENT } = await import("../src/ui/windows/fight/escape_guard.js");
const { EMPTY_DAO_PLAN, clearDaoPlan, getDaoPlan, updateDaoPlan, writeDaoPlan } = await import("../src/ui/windows/dao_do/dao_plan_store.js");
const { computeWayRoute, revalidateDaoPlan, serverUnlockedClusterIds, toggleWayPlanNode } = await import(
  "../src/ui/windows/dao_do/dao_plan_logic.js"
);
const { describePlanBudget, summarizeDaoPlan } = await import("../src/ui/windows/dao_do/dao_plan_summary.js");
const { describeMainRespecCost, resolveDaoRespecCosts, resolveTreeRespecCostLt, withRespecCost } = await import(
  "../src/ui/windows/dao_do/dao_respec_costs.js"
);
const { commitDaoPlanTab } = await import("../src/ui/windows/dao_do/use_dao_plans.js");

const START = 36;
/** Chain start -> 900001 -> 900002 (notable of cluster 5) -> 900003 ... -> 900009. */
const CHAIN = Array.from({ length: 9 }, (_, i) => 900_001 + i);
const [FIRST, NOTABLE, THIRD] = [CHAIN[0]!, CHAIN[1]!, CHAIN[2]!];
const TOPOLOGY: DaoDoTopologyView = {
  baseline: "t033", map_sha256: "t033", node_count: CHAIN.length + 1, edge_count: CHAIN.length,
  node_ids: [START, ...CHAIN], node_x: [0, ...CHAIN.map((_, i) => i + 1)], node_y: [0, ...CHAIN.map(() => 0)],
  node_kinds: ["start", ...CHAIN.map((id) => (id === NOTABLE ? "notable" : "small"))],
  node_areas: ["el:hoa", ...CHAIN.map(() => "el:hoa")], node_clusters: [0, ...CHAIN.map(() => 5)],
  node_flags: [0, ...CHAIN.map(() => 0)], node_names: ["Fire start", ...CHAIN.map((id) => `mark ${id}`)],
  edge_from: [START, ...CHAIN.slice(0, -1)], edge_to: CHAIN,
  cluster_ids: [5], cluster_cx: [4], cluster_cy: [0], cluster_radii: [30], cluster_is_keystone: [false],
  non_keystone_cluster_count: 1, keystone_cluster_count: 0,
};
const SIDE_TREE: DaoSideTreeDto = {
  tree_id: "tech:x", kind: "technique", template_id: "tech_kim", title: "Metal Edge Meridian",
  points_spent: 1, free_spent: 1, free_remaining: 0, free_available: 1,
  nodes: [
    { id: "root", name: "Root", kind: "root", x: 0.5, y: 0.9, rank: 1, max_rank: 1, parents: [], desc: "" },
    { id: "n1", name: "Edge", kind: "minor", x: 0.5, y: 0.4, rank: 0, max_rank: 3, parents: ["root"], desc: "+4% Attack" },
  ],
  active: true, dormant: false, element: "kim", respec_cost_lt: 120,
};
const wayNode = (id: number, over: Partial<DaoWayGraphNodeDto> = {}): DaoWayGraphNodeDto => ({
  id, x: id * 10, y: 0, kind: id === 0 ? "start" : "minor", label: `way ${id}`, effect: null, mod_summaries: [], open: id === 0,
  mods: [{ stat: "attack_pct", value: 2, scope: [] }], ...over,
});
/** 0 - 1 - 2 - 3 in a row, plus 4 hanging off 1. */
const WAY: DaoWayGraphView = {
  way_id: "bang", name: "Băng Đạo", title: "Băng Tâm", category: "element", summary: "", accent: "", start_id: 0,
  nodes: [0, 1, 2, 3, 4].map((id) => wayNode(id)),
  edges: [[0, 1], [1, 2], [2, 3], [1, 4]].map(([from, to]) => ({ from: from!, to: to! })), open_nodes: [0],
};
const STATE: DaoDoView = {
  person_id: "p1", budget: { total: 9, open: 1, side: 0, way: 0, unspent: 6 }, start_id: START, open_nodes: [START],
  masteries: [], side_trees: [SIDE_TREE],
  unlocked_ways: [{ way_id: "bang", name: "Băng Đạo", category: "element", accent: "", open_nodes: [0], node_count: 5 }],
  glimpse_offers: [], chaos_gate_open: false, build_deltas: [{ stat: "max_hp_pct", delta: 77 }], topology_loaded: true,
  has_pending_glimpse: false, pending_glimpse_way_id: null, is_player: true, capabilities: [], pending_glimpse_rerolls_used: 0,
  dao_focus_category: null, respec_pills: 0, realm_index: 1, realm_label: "Trúc Cơ", mastery_budget: 1, mastery_remaining: 1,
  has_fifth_dao_slot: false, avatar_way_id: null, is_avatar_glimpse: false, max_rerolls: 0, resumed: false,
  respec_unit_cost_lt: 120, side_tree_respec_cost_lt: 120, way_respec_mult: 2, way_respec_cost_lt: 240, mastery_reallocate_cost_lt: 500,
};

/** Host double: owns the character's state, applies the plan commands to it and records them. */
class FakeHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  readonly commands: Command[] = [];
  state: DaoDoView = STATE;
  /** Commands from this one on are refused (index into `commands`). */
  refuseFrom = Number.POSITIVE_INFINITY;
  /** Holds command replies back until it resolves. */
  gate: Promise<void> = Promise.resolve();
  /** Reply to the `settings` view; `null` leaves it unanswered. */
  settings: object | null = null;
  settingsReads = 0;
  readonly detailQueries: Array<{ readonly node: number; readonly pending: readonly number[] }> = [];
  async post(envelope: CommandEnvelope): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as WireRequest;
    const reply = (body: object): Reply => ({ revision: 1, ok: true, payloadJson: JSON.stringify(body), simHash: "0", rngState: "0" });
    if (req.kind === "command") {
      const isRefused = this.commands.length >= this.refuseFrom;
      this.commands.push(req.command);
      await this.gate;
      if (isRefused) return reply({ kind: "error", error: { code: "refused", message: "refused by host" } });
      this.apply(req.command);
      return reply({ kind: "action_ack", message: "ok" });
    }
    if (req.kind !== "view") throw new Error("unused");
    const body = this.answer(req.view);
    return body === null ? { ok: false, error: { code: "sim_fault", message: "unused view" } } : reply({ kind: req.view.kind, ...body });
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}
  private spend(points: number, over: Partial<DaoDoView>): void {
    const budget = { ...this.state.budget, unspent: this.state.budget.unspent - points };
    this.state = { ...this.state, ...over, budget };
  }
  private apply(cmd: Command): void {
    const s = this.state;
    if (cmd.kind === "dao_allocate_plan") {
      const open_nodes = [...s.open_nodes, ...cmd.node_ids];
      const pick = cmd.mastery_picks?.[0]?.mastery_id ?? null;
      this.spend(cmd.node_ids.length, {
        open_nodes,
        masteries: [{ cluster_id: 5, group_id: "fire_offense", active_mastery_id: pick, open_nodes_in_cluster: open_nodes.length - 1, unlocked: open_nodes.includes(NOTABLE) }],
      });
    } else if (cmd.kind === "side_tree_apply") {
      const nodes = SIDE_TREE.nodes.map((n) => {
        const live = s.side_trees[0]?.nodes.find((x) => x.id === n.id) ?? n;
        return n.id === cmd.node_id ? { ...live, rank: live.rank + 1 } : live;
      });
      this.spend(1, { side_trees: [{ ...SIDE_TREE, nodes }] });
    } else if (cmd.kind === "way_apply") {
      this.spend(2, { unlocked_ways: s.unlocked_ways.map((w) => ({ ...w, open_nodes: [...w.open_nodes, cmd.node_id] })) });
    }
  }
  private answer(view: ViewReq): object | null {
    switch (view.kind) {
      case "world_summary": return { living_count: 5000, data_loaded: true, active_json_count: 10_000 };
      case "dao_do_topology": return TOPOLOGY;
      case "dao_do_state": return this.state;
      case "dao_way_graph": {
        const open = this.state.unlocked_ways[0]?.open_nodes ?? [];
        return { ...WAY, open_nodes: open, nodes: WAY.nodes.map((n) => ({ ...n, open: open.includes(n.id) })) };
      }
      case "dao_do_node_detail":
        this.detailQueries.push({ node: view.node_id, pending: view.pending_nodes ?? [] });
        return nodeDetail(view.node_id);
      case "settings": this.settingsReads += 1; return this.settings;
      default: return null;
    }
  }
}

function nodeDetail(nodeId: number): DaoDoNodeDetailView {
  return {
    node_id: nodeId, name: `mark ${nodeId}`, node_kind: "small", area: "el:hoa", gated: false, gate_open: false, scale: 1,
    mods: [], grants: [], effect: null, effect_rule: null, closes: null, cap_id: null, cap_name: null, cap_desc: null,
    cap_suppressed: false, cap_reason: null, open: false, planned: false, ok: true, reason: null, route: [nodeId], route_cost: 1,
    route_net_mods: [], route_purity_previews: [], breakthrough_raw_pp: null, breakthrough_curved_pp: null, cluster_mastery: null,
    can_unallocate_leaf: false, unallocate_cost_lt: 0, respec_pills: 0, subtree_respec_count: 0, subtree_respec_cost_lt: 0,
    subtree_respec_pills: 0, subtree_orphaned_masteries: 0,
  };
}

const MAIN_PAYLOAD = buildMainGraphPayload(TOPOLOGY, { colors: new Map(), arcs: new Map() }, new Map(), new Map());
const planOf = (over: Partial<DaoPlan>): DaoPlan => ({ ...EMPTY_DAO_PLAN, ownerId: "p1", ...over });
const summarize = (plan: DaoPlan, state: DaoDoView = STATE, activeWay: DaoWayGraphView | null = WAY) =>
  summarizeDaoPlan({ plan, state, mainPayload: MAIN_PAYLOAD, activeWay, catalogs: null, areaScales: new Map(), locale: "en" });

let host: FakeHost;
let tree: MountedTree | null = null;
let closed = 0;

beforeEach(async () => {
  document.documentElement.setAttribute("data-locale", "en");
  syncWindowLocaleFromDom();
  await until(() => getWindowL10n().activeLocale() === "en", "English strings");
  clearDaoPlan();
  host = new FakeHost();
  publishSharedClient(host);
  // Panel queries (settings) go through this binding; binding again also drops what the last test cached.
  bindSharedSession({ ensureClient: async () => host, bumpRevision: () => undefined });
  closed = 0;
  bindFullScreenControls({
    close: () => { closed += 1; }, syncBackVisible: () => undefined, clearPostDeath: () => undefined, isLocked: () => false,
  });
});
afterEach(async () => { await flush(() => tree?.unmount()); tree = null; });

const ui = (): MountedTree => { assert.ok(tree !== null); return tree; };
const has = (testId: string): boolean => ui().find(testId) !== null;
/** Like `has`, but also finds what is portalled to the body. */
const isOnPage = (testId: string): boolean =>
  Reflect.apply(Reflect.get(document.body, "findByAttribute"), document.body, ["data-testid", testId]) !== null;
const textOf = (testId: string): string => ui().find(testId)?.textContent ?? "";
const isDisabled = (testId: string): boolean => ui().find(testId)?.hasAttribute("disabled") ?? true;
const controls = () => { const c = window.__ttdDaoDoControls; assert.ok(c !== undefined, "screen test controls"); return c; };

/** Runs `change` and everything React does because of it, effects included. */
async function flush(change: () => void): Promise<void> {
  await act(async () => { change(); });
}
/** Lets host replies arrive until `ready()` holds. */
async function until(ready: () => boolean, what: string): Promise<void> {
  const deadline = Date.now() + 10_000;
  while (!ready()) {
    if (Date.now() > deadline) throw new Error(`timed out waiting for ${what}`);
    await act(async () => { await new Promise((resolve) => setTimeout(resolve, 5)); });
  }
}
async function openScreen(): Promise<void> {
  await act(async () => { tree = await mountTree(createElement(StrictMode, null, createElement(DaoDoScreen))); });
  await until(() => textOf("dao-unspent") === String(host.state.budget.unspent), "live state on screen");
}
async function openWayTab(): Promise<void> {
  await click("tab-the-way");
  if (has("btn-confirm-keep-plan")) await click("btn-confirm-keep-plan");
  await until(() => has("dao-active-way-card"), "Way graph");
}
async function click(testId: string): Promise<void> {
  assert.equal(isDisabled(testId), false, `${testId} is disabled`);
  await flush(() => ui().click(testId));
}
const pickNode = (rawId: number): Promise<void> => flush(() => controls().selectNodeById(rawId));
const openMastery = (clusterId: number): Promise<void> => flush(() => controls().openMastery(clusterId));
/** Dispatches a key the way the browser does: `document` first, then `window`; returns whether it was handled. */
async function press(key: string, over: Record<string, unknown> = {}): Promise<boolean> {
  const ev = {
    type: "keydown", key, code: key, defaultPrevented: false, repeat: false, ctrlKey: false, metaKey: false, altKey: false,
    shiftKey: false, isComposing: false, keyCode: 0, target: null,
    preventDefault(): void { this.defaultPrevented = true; }, stopPropagation: () => undefined, ...over,
  };
  await flush(() => { document.dispatchEvent(ev as never); window.dispatchEvent(ev as never); });
  return ev.defaultPrevented;
}
/** Sends the shell's own Esc request to the full screen; `false` means the shell would close it. */
async function dispatchEscUnwind(): Promise<boolean> {
  const ev = new Event(FULLSCREEN_ESC_UNWIND_EVENT, { cancelable: true });
  await flush(() => { window.dispatchEvent(ev); });
  return ev.defaultPrevented;
}
const confirmKind = (): string | null => ui().find("dao-tab-confirm-row")?.getAttribute("data-confirm-kind") ?? null;
/** Holds every later command reply back until the returned function runs. */
function gateHost(): () => void {
  let release = (): void => undefined;
  host.gate = new Promise((resolve) => { release = resolve; });
  return () => release();
}
/** `press` while `tagName` has the focus. */
async function pressIn(tagName: string, key: string): Promise<boolean> {
  Reflect.set(document, "activeElement", { tagName, type: "text" });
  try { return await press(key); } finally { Reflect.set(document, "activeElement", null); }
}
const sent = (): string[] => host.commands.map((c) =>
  c.kind === "dao_allocate_plan" ? `main:${c.node_ids.join("+")}${(c.mastery_picks ?? []).map((m) => `*${m.mastery_id}`).join("")}`
    : c.kind === "side_tree_apply" ? `side:${c.node_id}` : c.kind === "way_apply" ? `way:${c.way_id}:${c.node_id}` : c.kind);

/** How a player plans something on each tab, what Allocate then sends, and what it costs. */
const TABS = [
  { tab: "dao_do", open: async () => undefined, plan: () => pickNode(NOTABLE), count: 2, cost: 2, sends: [`main:${FIRST}+${NOTABLE}`] },
  {
    tab: "side_trees", open: () => click("tab-side-trees"), count: 2, cost: 2, sends: ["side:n1", "side:n1"],
    plan: async () => { await click("sidetree-node-tech:x-n1"); await click("btn-sidetree-plan-add"); await click("btn-sidetree-plan-add"); },
  },
  {
    tab: "the_way", plan: () => pickNode(2), count: 2, cost: 4, sends: ["way:bang:1", "way:bang:2"],
    open: openWayTab,
  },
] as const;

describe("T-033 plan lifecycle on the live screen", () => {
  for (const t of TABS) {
    it(`${t.tab}: Allocate asks, then commits the whole plan; Reset drops it`, async () => {
      await openScreen();
      await t.open();
      assert.equal(isDisabled("btn-dao-allocate"), true, "nothing planned yet");
      await t.plan();
      assert.equal(textOf("btn-dao-allocate"), `Allocate (${t.count})`);
      assert.match(textOf("dao-plan-delta-badge"), new RegExp(`^Plan: ${t.cost} points`));

      await click("btn-dao-clear-plan");
      assert.equal(getDaoPlan(), EMPTY_DAO_PLAN);
      assert.equal(textOf("btn-dao-allocate"), "Apply (0)");

      await t.plan();
      await click("btn-dao-allocate");
      assert.match(textOf("dao-apply-confirm-row"), new RegExp(`for ${t.cost} points\\?`));
      assert.deepEqual(sent(), [], "the first click only asks");
      await click("btn-dao-allocate-confirm");
      await until(() => getDaoPlan() === EMPTY_DAO_PLAN && !has("dao-apply-confirm-row"), "plan committed");
      await until(() => textOf("dao-unspent") === String(6 - t.cost), "new point total");
      assert.deepEqual(sent(), t.sends);
    });

    it(`${t.tab}: D, Esc and Back ask first; Keep closes and the plan is back on the next open`, async () => {
      await openScreen();
      await t.open();
      await t.plan();
      for (const ask of [() => press("d"), async () => { await click("btn-dao-back-map"); return true; }]) {
        assert.equal(await ask(), true, "the shell must not see the key press");
        assert.equal(ui().find("dao-tab-confirm-row")?.getAttribute("data-confirm-kind"), "leave");
        assert.equal(closed, 0);
        await click("btn-confirm-cancel-leave");
        assert.equal(has("dao-tab-confirm-row"), false);
      }
      // Esc first unpins the card of the clicked node, then asks.
      for (let i = 0; i < 3 && !has("dao-tab-confirm-row"); i += 1) assert.equal(await press("Escape"), true);
      assert.equal(ui().find("dao-tab-confirm-row")?.getAttribute("data-confirm-kind"), "leave");
      const kept = getDaoPlan();
      await click("btn-confirm-keep-plan");
      assert.deepEqual([closed, getDaoPlan() === kept, sent()], [1, true, []]);

      await flush(() => ui().unmount());
      await openScreen();
      await t.open();
      assert.equal(textOf("btn-dao-allocate"), `Allocate (${t.count})`);
      await press("D");
      await click("btn-confirm-discard-plan");
      assert.deepEqual([closed, getDaoPlan(), sent()], [2, EMPTY_DAO_PLAN, []]);
    });
  }

  it("a tab switch asks about this tab only; Keep holds all three plans at once with their total", async () => {
    await openScreen();
    await pickNode(FIRST);
    await click("tab-side-trees");
    assert.equal(ui().find("dao-tab-confirm-row")?.getAttribute("data-confirm-kind"), "tab");
    assert.equal(has("dao-side-tree-panel"), false, "still on the main map");
    await click("btn-confirm-keep-plan");
    await click("sidetree-node-tech:x-n1");
    await click("btn-sidetree-plan-add");
    await openWayTab();
    await pickNode(1);

    const plan = getDaoPlan();
    assert.deepEqual([plan.mainRoute, plan.side?.nodeIds, plan.way?.nodeIds], [[FIRST], ["n1"], [1]]);
    assert.deepEqual(["dao_do", "side_trees", "the_way"].map((id) => textOf(`dao-tab-plan-${id}`)), ["+1", "+1", "+1"]);
    await press("d");
    assert.match(textOf("dao-tab-confirm-row"), /1 mark, 1 Side-Tree rank, 1 Way node · 4 points/);
    await click("btn-confirm-cancel-leave");

    await click("tab-dao-do");
    await click("btn-confirm-discard-plan");
    assert.deepEqual([getDaoPlan().mainRoute, getDaoPlan().side?.nodeIds, getDaoPlan().way], [[FIRST], ["n1"], null]);
  });

  it("D is left to the shell without a plan, with a modifier, and while typing", async () => {
    await openScreen();
    assert.equal(await press("d"), false);
    await pickNode(FIRST);
    assert.equal(await press("d", { ctrlKey: true }), false);
    assert.equal(await pressIn("INPUT", "d"), false);
    assert.equal(has("dao-tab-confirm-row"), false);
    assert.equal(await press("d", { repeat: true }), true, "a held key must not reach the shell either");
    assert.equal(has("dao-tab-confirm-row"), false);
  });

  it("a plan that costs more than the pool can be made and kept, but never applied", async () => {
    host.state = { ...STATE, budget: { ...STATE.budget, unspent: 1 } };
    await openScreen();
    await pickNode(NOTABLE);
    assert.equal(isDisabled("btn-dao-allocate"), true);
    assert.match(textOf("dao-plan-shortfall"), /costs 2 points; you have 1/);
    await press("Enter");
    if (has("btn-dao-allocate-confirm")) assert.equal(isDisabled("btn-dao-allocate-confirm"), true);

    await openWayTab();
    assert.equal(isDisabled("btn-way-apply-node"), true, "one Way node costs 2");
    await pickNode(1);
    assert.equal(isDisabled("btn-way-apply-plan"), true);
    assert.match(textOf("dao-plan-shortfall"), /costs 2 points; you have 1/);
    assert.deepEqual(sent(), []);
  });

  it("an armed confirm belongs to the plan it announced", async () => {
    await openScreen();
    await pickNode(FIRST);
    await click("btn-dao-allocate");
    assert.equal(has("dao-apply-confirm-row"), true);
    await pickNode(THIRD);
    assert.equal(has("dao-apply-confirm-row"), false, "the plan grew, so the player is asked again");
    assert.deepEqual(sent(), []);
  });

  it("a refusal halfway puts the rest of a Way plan back", async () => {
    await openScreen();
    await openWayTab();
    await pickNode(3);
    host.refuseFrom = 1;
    await click("btn-dao-allocate");
    await click("btn-dao-allocate-confirm");
    await until(() => has("dao-error") && getDaoPlan().way !== null, "refusal shown");
    assert.deepEqual(sent(), ["way:bang:1", "way:bang:2"], "stops at the first refusal");
    assert.deepEqual(getDaoPlan().way?.nodeIds, [2, 3]);
  });

  it("D asks while a Way plan is still being committed, and leaving then keeps only what the host has not taken", async () => {
    await openScreen();
    await openWayTab();
    await pickNode(2);
    let release = (): void => undefined;
    host.gate = new Promise((resolve) => { release = resolve; });
    await click("btn-dao-allocate");
    await click("btn-dao-allocate-confirm");
    await pickNode(3);
    assert.deepEqual(getDaoPlan().way?.nodeIds, [1, 2], "no edits while the commit runs");
    assert.equal(await press("d"), true);
    await click("btn-confirm-keep-plan");
    assert.equal(closed, 1);
    await flush(() => ui().unmount());
    release();
    await until(() => getDaoPlan().way?.nodeIds.length === 1, "first node taken");
    assert.deepEqual([sent(), getDaoPlan().way?.nodeIds], [["way:bang:1"], [2]]);
  });

  it("opening the Way tab while a command runs loads the Way once it is done", async () => {
    await openScreen();
    await pickNode(FIRST);
    let release = (): void => undefined;
    host.gate = new Promise((resolve) => { release = resolve; });
    await click("btn-dao-allocate");
    await click("btn-dao-allocate-confirm");
    await click("tab-the-way");
    await click("btn-confirm-keep-plan");
    assert.equal(has("dao-active-way-card"), false);
    release();
    await until(() => has("dao-active-way-card"), "Way graph");
  });

  it("a respec drops the main plan, whose route may have started from the refunded marks", async () => {
    host.state = { ...STATE, open_nodes: [START, FIRST] };
    await openScreen();
    await pickNode(THIRD);
    await pickNode(FIRST);
    assert.deepEqual(getDaoPlan().mainRoute, [NOTABLE, THIRD]);
    await click("btn-dao-respec");
    await until(() => sent().length === 1 && getDaoPlan() === EMPTY_DAO_PLAN, "plan dropped");
    assert.deepEqual(sent(), ["dao_respec_subtree"]);
  });

  it("a planned notable unlocks its cluster for a staged mastery, and both go in with one command", async () => {
    await openScreen();
    await openMastery(5);
    assert.match(textOf("dao-mastery-popover"), /Locked/, "no notable open or planned");
    await click("btn-close-mastery-popover");
    await pickNode(NOTABLE);
    await openMastery(5);
    await click("btn-apply-mastery-fire_cluster_amp");
    assert.equal(isDisabled("btn-confirm-staged-mastery"), true, "the host would refuse it before the notable is open");
    await click("btn-close-mastery-popover");
    assert.equal(textOf("btn-dao-allocate"), "Allocate (3)");
    await click("btn-dao-allocate");
    await click("btn-dao-allocate-confirm");
    await until(() => getDaoPlan() === EMPTY_DAO_PLAN, "plan committed");
    assert.deepEqual(sent(), [`main:${FIRST}+${NOTABLE}*fire_cluster_amp`]);
  });

  it("world reset drops the route, the staged mastery and the other tabs while the screen stays open", async () => {
    await openScreen();
    await pickNode(NOTABLE);
    await flush(() => updateDaoPlan("p1", (p) => ({
      ...p, stagedMasteries: { 5: "fire_cluster_amp" }, side: { treeId: "tech:x", nodeIds: ["n1"] }, way: { wayId: "bang", nodeIds: [1] },
    })));
    assert.equal(textOf("btn-dao-allocate"), "Allocate (3)");
    await flush(() => { resetWorldModuleCaches(); publishSharedClient(host); });
    await until(() => textOf("btn-dao-allocate") === "Apply (0)", "plan gone");
    assert.equal(getDaoPlan(), EMPTY_DAO_PLAN);
    assert.equal(await press("d"), false, "nothing left to guard");
  });
});

describe("T-033 Esc, busy and layout guards on the live screen (RC-W4BCL01-01..03)", () => {
  it("Esc unwinds Apply confirm, Leave Guard, Tab-Switch confirm, Tools popover, and covering modals in strict priority order", async () => {
    await openScreen();
    await pickNode(FIRST);
    assert.equal(await dispatchEscUnwind(), true);
    assert.deepEqual([has("dao-node-hover-card"), confirmKind()], [false, null], "first Esc only unpins the card");

    await click("btn-dao-allocate");
    assert.equal(has("dao-apply-confirm-row"), true);
    assert.equal(await dispatchEscUnwind(), true);
    assert.deepEqual([has("dao-apply-confirm-row"), confirmKind(), closed, getDaoPlan().mainRoute], [false, null, 0, [FIRST]], "Apply confirm");

    assert.equal(await dispatchEscUnwind(), true);
    assert.equal(confirmKind(), "leave");
    assert.equal(await dispatchEscUnwind(), true);
    assert.deepEqual([confirmKind(), closed, getDaoPlan().mainRoute], [null, 0, [FIRST]], "Leave guard");

    await click("tab-side-trees");
    assert.equal(confirmKind(), "tab");
    assert.equal(await press("Escape"), true);
    assert.deepEqual([confirmKind(), has("dao-side-tree-panel"), closed], [null, false, 0], "Tab-switch confirm");

    await click("btn-dao-tools-menu");
    assert.equal(has("dao-tools-popover"), true);
    assert.equal(await dispatchEscUnwind(), true);
    assert.deepEqual([has("dao-tools-popover"), confirmKind()], [false, null], "Tools popover");

    // A popover that covers the toolbar confirm closes before it.
    await click("btn-dao-allocate");
    await openMastery(5);
    assert.deepEqual([has("dao-mastery-popover"), has("dao-apply-confirm-row")], [true, true]);
    assert.equal(await dispatchEscUnwind(), true);
    assert.deepEqual([has("dao-mastery-popover"), has("dao-apply-confirm-row")], [false, true]);
    assert.equal(await dispatchEscUnwind(), true);
    assert.deepEqual([has("dao-apply-confirm-row"), confirmKind()], [false, null]);
  });

  it("Esc closes the Way glimpse modal without opening the leave guard behind it", async () => {
    host.state = { ...STATE, glimpse_offers: [{ slot_index: 0, way_id: "bang", name: "Băng Đạo", category: "element", source: "story_event", summary: "" }] };
    await openScreen();
    await openWayTab();
    await pickNode(1);
    assert.equal(await dispatchEscUnwind(), true, "unpins the card");
    await click("btn-open-way-glimpse-modal");
    assert.equal(isOnPage("way-glimpse-modal"), true);
    assert.equal(await dispatchEscUnwind(), true);
    assert.deepEqual([isOnPage("way-glimpse-modal"), confirmKind(), closed], [false, null, 0]);
    assert.equal(await dispatchEscUnwind(), true);
    assert.equal(confirmKind(), "leave");
  });

  it("a confirm whose plan is emptied closes instead of announcing 0 points", async () => {
    await openScreen();
    await pickNode(FIRST);
    for (const ask of [() => press("d"), () => click("tab-side-trees")]) {
      await flush(() => updateDaoPlan("p1", (p) => ({ ...p, mainRoute: [FIRST] })));
      await ask();
      assert.equal(has("dao-tab-confirm-row"), true);
      await click("btn-dao-clear-plan");
      assert.equal(has("dao-tab-confirm-row"), false);
    }
    assert.equal(closed, 0);
  });

  it("D stands down under the debug console", async () => {
    const query = document.querySelector;
    await openScreen();
    await pickNode(FIRST);
    Reflect.set(document, "querySelector", (sel: string) =>
      (sel.includes("debug-console-drawer") ? document.body : Reflect.apply(query, document, [sel])));
    try { assert.equal(await press("d"), false, "the console owns the keyboard"); } finally { Reflect.deleteProperty(document, "querySelector"); }
    assert.equal(await press("d"), true);
  });

  it("D follows the live `letter_hotkeys` setting, not only the persisted one", async () => {
    host.settings = { letter_hotkeys: false };
    await openScreen();
    await pickNode(FIRST);
    await until(() => host.settingsReads > 0, "settings read");
    await flush(() => undefined);
    assert.equal(await press("d"), false, "letter hotkeys are off");
    assert.equal(has("dao-tab-confirm-row"), false);
  });

  it("Discard and Reset are locked while a commit is in flight so leaving cannot silently fail to discard pending plans", async () => {
    await openScreen();
    await pickNode(FIRST);
    await click("tab-side-trees");
    await click("btn-confirm-keep-plan");
    await click("sidetree-node-tech:x-n1");
    await click("btn-sidetree-plan-add");
    await openWayTab();
    await pickNode(2);
    const planned = getDaoPlan();
    assert.deepEqual([planned.mainRoute, planned.side?.nodeIds, planned.way?.nodeIds], [[FIRST], ["n1"], [1, 2]]);

    const release = gateHost();
    await click("btn-dao-allocate");
    await click("btn-dao-allocate-confirm");
    assert.deepEqual([isDisabled("btn-dao-clear-plan"), isDisabled("btn-way-reset-plan")], [true, true], "Reset waits for the commit");
    assert.equal(await press("d"), true);
    assert.equal(confirmKind(), "leave");
    const locks = (): boolean[] => ["btn-confirm-discard-plan", "btn-confirm-keep-plan", "btn-confirm-cancel-leave"].map(isDisabled);
    assert.deepEqual(locks(), [true, false, false], "leave: only Discard waits");
    // Even a click that slips past the disabled button must not close the screen on plans it could not drop.
    await flush(() => ui().click("btn-confirm-discard-plan"));
    assert.deepEqual([closed, getDaoPlan()], [0, planned]);
    if (has("btn-confirm-cancel-leave")) await click("btn-confirm-cancel-leave");
    await click("tab-dao-do");
    assert.equal(confirmKind(), "tab");
    assert.deepEqual(locks(), [true, false, false], "tab switch: only Discard waits");
    await click("btn-confirm-cancel-leave");

    release();
    await until(() => getDaoPlan().way === null && textOf("dao-unspent") === "2", "commit finished");
    assert.deepEqual([getDaoPlan().mainRoute, getDaoPlan().side?.nodeIds], [[FIRST], ["n1"]]);
    await press("d");
    assert.deepEqual(locks(), [false, false, false]);
    await click("btn-confirm-discard-plan");
    assert.deepEqual([closed, getDaoPlan()], [1, EMPTY_DAO_PLAN]);
  });

  it("a click on the map while a command runs shows the mark but claims no plan change", async () => {
    await openScreen();
    await pickNode(FIRST);
    const release = gateHost();
    await click("btn-dao-allocate");
    await click("btn-dao-allocate-confirm");
    await pickNode(THIRD);
    assert.deepEqual(getDaoPlan().mainRoute, [FIRST]);
    assert.doesNotMatch(textOf("dao-status-bar"), /Planned|Trimmed/);
    assert.deepEqual(host.detailQueries.at(-1), { node: THIRD, pending: [FIRST] }, "the card describes the plan that really stands");
    release();
    await until(() => getDaoPlan() === EMPTY_DAO_PLAN, "commit finished");
  });

  it("DaoNodeHoverCard re-clamps inside the stage via ResizeObserver when a confirm row shrinks stage height", async () => {
    const observed: unknown[] = [];
    const callbacks = new Set<() => void>();
    const original = globalThis.ResizeObserver;
    class SpyObserver {
      private readonly cb: () => void;
      constructor(cb: () => void) { this.cb = cb; callbacks.add(cb); }
      observe(el: unknown): void { observed.push(el); }
      unobserve(): void {}
      disconnect(): void { callbacks.delete(this.cb); }
    }
    const setBox = (el: HTMLElement, box: Readonly<Record<string, number>>): void => {
      for (const [name, value] of Object.entries(box)) Object.defineProperty(el, name, { value, configurable: true });
    };
    const resize = (): Promise<void> => flush(() => { for (const cb of [...callbacks]) cb(); });
    Reflect.set(globalThis, "ResizeObserver", SpyObserver);
    try {
      const stage = document.createElement("div");
      setBox(stage, { clientWidth: 1280, clientHeight: 520 });
      await act(async () => {
        tree = await mountTree(createElement(DaoNodeHoverCard, {
          mode: "node", pinned: true, anchor: { x: 640, y: 140 }, stageRef: { current: stage }, iconsCatalog: null, locale: "en",
          readOnly: false, busy: false, nodeDetail: nodeDetail(FIRST),
        }));
      });
      const cardEl = ui().find("dao-node-hover-card") as HTMLElement | null;
      assert.ok(cardEl !== null);
      assert.deepEqual([observed.includes(stage), observed.includes(cardEl)], [true, true], "stage and card are both observed");
      const top = (): number => Number.parseFloat(cardEl.style.top);

      setBox(cardEl, { offsetWidth: 320, offsetHeight: 340 });
      await resize();
      assert.equal(top(), 158, "fits below the anchor in the full stage");
      setBox(stage, { clientHeight: 420 });
      await resize();
      assert.ok(top() >= 12 && top() + 340 <= 420 - 12, `card 340px high at ${top()} in a 420px stage`);
      setBox(cardEl, { offsetHeight: 380 });
      await resize();
      assert.ok(top() >= 12 && top() + 380 <= 420 - 12, `card grew to 380px at ${top()}`);

      await flush(() => ui().unmount());
      assert.equal(callbacks.size, 0, "observer released");
    } finally {
      Reflect.set(globalThis, "ResizeObserver", original);
    }
  });
});

describe("T-033 plan rules", () => {
  const ctx = { state: STATE, mainPayload: MAIN_PAYLOAD, activeWay: WAY };

  it("a commit that outlives its world writes nothing into the next one", async () => {
    writeDaoPlan(planOf({ way: { wayId: "bang", nodeIds: [1, 2] } }));
    const ok = await commitDaoPlanTab("the_way", getDaoPlan(), async (_cmds, _way, onAccepted) => { clearDaoPlan(); onAccepted(1); return 1; }, "bang");
    assert.deepEqual([ok, getDaoPlan()], [false, EMPTY_DAO_PLAN]);
  });

  it("only `unlocked === true` unlocks a mastery cluster; open marks do not", () => {
    const slot = { cluster_id: 5, group_id: "fire_offense", active_mastery_id: null, open_nodes_in_cluster: 6 };
    const ids = (unlocked?: boolean) =>
      [...serverUnlockedClusterIds({ ...STATE, masteries: [{ ...slot, ...(unlocked !== undefined ? { unlocked } : {}) }] })];
    assert.deepEqual([ids(true), ids(false), ids()], [[5], [], []]);

    const staged = planOf({ stagedMasteries: { 5: "fire_cluster_amp" } });
    const at = (unlocked: boolean) => revalidateDaoPlan(staged, { ...ctx, state: { ...STATE, masteries: [{ ...slot, unlocked }] } });
    assert.equal(at(true), staged);
    assert.deepEqual(at(false).stagedMasteries, {});
  });

  it("revalidation drops bought and cut-off steps, keeps the rest, and never keeps another character's plan", () => {
    const plan = planOf({ mainRoute: [FIRST, NOTABLE, THIRD], side: { treeId: "tech:x", nodeIds: ["n1", "n1", "n1", "n1"] }, way: { wayId: "bang", nodeIds: [1, 2] } });
    const next = revalidateDaoPlan(plan, { ...ctx, state: { ...STATE, open_nodes: [START, FIRST] } });
    assert.deepEqual([next.mainRoute, next.side?.nodeIds, next.way], [[NOTABLE, THIRD], ["n1", "n1", "n1"], plan.way]);
    assert.deepEqual(revalidateDaoPlan(planOf({ mainRoute: [NOTABLE] }), ctx).mainRoute, [], "no neighbour open");
    assert.equal(revalidateDaoPlan({ ...plan, ownerId: "p2" }, ctx), EMPTY_DAO_PLAN);
    assert.equal(revalidateDaoPlan(plan, { ...ctx, state: { ...STATE, unlocked_ways: [], side_trees: [] } }).way, null);
  });

  it("clicking a Way node plans its route; clicking it again removes it and what follows (v1 `click_node`)", () => {
    const full = toggleWayPlanNode(null, WAY, 3, STATE).plan;
    assert.deepEqual(full, { wayId: "bang", nodeIds: [1, 2, 3] });
    assert.deepEqual(toggleWayPlanNode(full, WAY, 4, STATE).plan?.nodeIds, [1, 2, 3, 4]);
    assert.deepEqual(toggleWayPlanNode(full, WAY, 2, STATE).plan?.nodeIds, [1]);
    assert.equal(toggleWayPlanNode(full, WAY, 1, STATE).plan, null);
    const locked = toggleWayPlanNode(null, WAY, 1, { ...STATE, unlocked_ways: [] });
    assert.deepEqual([locked.plan, /glimpse/.test(locked.reason)], [null, true]);
  });

  it("a Way route walks around rivals and refuses a rival of a held capstone", () => {
    const way: DaoWayGraphView = {
      ...WAY, open_nodes: [0, 1],
      nodes: [
        wayNode(0), wayNode(1, { open: true, kind: "keystone", rivals: ["bang:2"] }), wayNode(2, { kind: "keystone" }), wayNode(3), wayNode(4),
      ],
      edges: [...WAY.edges, { from: 4, to: 3 }],
    };
    assert.match(computeWayRoute(way, [], 2, STATE).reason, /Rival of way 1/);
    assert.deepEqual(computeWayRoute(way, [], 3, STATE).route, [4, 3]);
  });

  it("deltas come from the planned steps, not from what the character owns; the total spans every tab", () => {
    const overview = summarize(planOf({ mainRoute: [FIRST], side: { treeId: "tech:x", nodeIds: ["n1", "n1"] }, way: { wayId: "bang", nodeIds: [1, 2] } }));
    assert.deepEqual([overview.items, overview.pointCost], [5, 7]);
    assert.match(overview.byTab.the_way.deltaLines.join(), /\+4/);
    assert.match(overview.byTab.side_trees.deltaLines.join(), /\+8% Attack/);
    assert.doesNotMatch(JSON.stringify(overview), /77/, "`build_deltas` lists committed marks");
    assert.equal(overview.byTab.the_way.blockReason, "", "each tab alone fits into 6 points");
    assert.match(describePlanBudget(overview, STATE, "en").at(-1) ?? "", /1 short/);
  });

  it("free ranks lower a Side-Tree plan's cost, and staging more masteries than points blocks", () => {
    const state = { ...STATE, side_trees: [{ ...SIDE_TREE, free_remaining: 1 }], mastery_remaining: 0 };
    assert.equal(summarize(planOf({ side: { treeId: "tech:x", nodeIds: ["n1", "n1"] } }), state).byTab.side_trees.pointCost, 1);
    assert.match(summarize(planOf({ stagedMasteries: { 5: "x" } }), state).byTab.dao_do.blockReason, /exceed your 0/);
  });
});

describe("T-033 plan disclosure (RC-W4BCL01-04..06)", () => {
  const slot = { cluster_id: 5, group_id: "fire_offense", active_mastery_id: "fire_ignite", open_nodes_in_cluster: 6, unlocked: true };

  it("swapping an active mastery takes no Mastery Point but names its Spirit Stone fee", async () => {
    const state: DaoDoView = { ...STATE, open_nodes: [START, FIRST, NOTABLE], masteries: [slot], mastery_budget: 2 };
    const plan = planOf({ mainRoute: [THIRD], stagedMasteries: { 5: "fire_cluster_amp" } });
    const swap = summarize(plan, state).byTab.dao_do;
    assert.deepEqual([swap.masteries, swap.newMasteries, swap.reallocateFeeLt, swap.pointCost], [1, 0, 500, 1]);
    const { mastery_reallocate_cost_lt: _price, ...unpriced } = state;
    assert.equal(summarize(plan, unpriced).byTab.dao_do.reallocateFeeLt, null, "an unknown price is not guessed");
    const fresh = summarize(plan, { ...state, masteries: [{ ...slot, active_mastery_id: null }] }).byTab.dao_do;
    assert.deepEqual([fresh.newMasteries, fresh.reallocateFeeLt], [1, 0]);

    const rowText = async (locale: "en" | "vi" | "zh_CN"): Promise<string> => {
      const props = { plan: swap, disabled: false, locale, l10n: undefined, onConfirm: () => undefined, onCancel: () => undefined };
      await act(async () => { tree = await mountTree(createElement(DaoApplyConfirmRow, props)); });
      const text = textOf("dao-apply-confirm-row");
      await flush(() => ui().unmount());
      return text;
    };
    assert.match(await rowText("en"), /for 1 point \+ 500 LT\?/);
    assert.match(await rowText("vi"), /1 điểm \+ 500 LT/);
    assert.match(await rowText("zh_CN"), /1 点 \+ 500 灵石/);

    host.state = state;
    await openScreen();
    await flush(() => updateDaoPlan("p1", () => plan));
    assert.match(textOf("btn-mastery-badge"), /1\/2 \(\+1\)$/, "the swap leaves the free point alone");
  });

  it("a Side-Tree plan stays visible from another tree, and its confirm names the tree", async () => {
    host.state = { ...STATE, side_trees: [SIDE_TREE, { ...SIDE_TREE, tree_id: "tech:y", title: "Second Tree" }] };
    await openScreen();
    await click("tab-side-trees");
    await click("sidetree-node-tech:x-n1");
    await click("btn-sidetree-plan-add");
    assert.equal(has("sidetree-plan-elsewhere"), false);
    await click("btn-sidetree-select-tech:y");
    assert.equal(textOf("sidetree-plan-badge-tech:x"), "+1");
    assert.equal(has("sidetree-plan-badge-tech:y"), false);
    assert.match(textOf("sidetree-plan-elsewhere"), /Metal Edge Meridian.*: 1 Side-Tree rank · 1 point/);
    await click("btn-sidetree-apply-plan");
    assert.match(textOf("dao-apply-confirm-row"), /Commit 1 Side-Tree rank \(Metal Edge Meridian.*\) for 1 point\?/);

    await click("btn-sidetree-show-plan");
    assert.equal(has("sidetree-plan-elsewhere"), false);
    assert.match(textOf("sidetree-node-inspector"), /Edge/);
    await click("btn-sidetree-select-tech:y");
    await click("btn-sidetree-reset-plan");
    assert.equal(getDaoPlan(), EMPTY_DAO_PLAN);
  });

  it("the Way panel shows no raw slugs, and its advisor points at the planned route", async () => {
    await openScreen();
    await openWayTab();
    assert.match(textOf("way-advisor-strip"), /queue your first Way route/);
    await pickNode(1);
    assert.match(textOf("way-advisor-strip"), /Review your planned route/);
    assert.match(textOf("dao-active-way-card"), /#1 · Minor · Unallocated/);
    assert.match(textOf("way-node-mods"), /Attack/);
    assert.doesNotMatch(textOf("dao-active-way-card"), /attack_pct/);
  });

  it("a Way step refunded since its graph was loaded no longer carries the steps behind it", () => {
    const stale: DaoWayGraphView = { ...WAY, open_nodes: [0, 1] };
    const plan = planOf({ way: { wayId: "bang", nodeIds: [2] } });
    assert.equal(revalidateDaoPlan(plan, { state: STATE, mainPayload: MAIN_PAYLOAD, activeWay: stale }).way, null);
  });
});

describe("T-033 respec prices come from the host", () => {
  it("reads each tab's price; Way = unit x way_respec_mult; a tree's own price wins", () => {
    assert.deepEqual(resolveDaoRespecCosts(STATE), { main: 120, side: 120, way: 240, mastery: 500 });
    const { way_respec_cost_lt: _way, ...noWayPrice } = STATE;
    assert.equal(resolveDaoRespecCosts(noWayPrice).way, 240);
    assert.equal(resolveTreeRespecCostLt({ respec_cost_lt: 800 }, resolveDaoRespecCosts(STATE)), 800);
    assert.match(describeMainRespecCost(STATE, "en"), /120 LT per mark · Trúc Cơ/);
  });

  it("shows no number when the host sent none, instead of guessing from the point total", () => {
    const { respec_unit_cost_lt: _u, side_tree_respec_cost_lt: _s, way_respec_cost_lt: _w, way_respec_mult: _m, mastery_reallocate_cost_lt: _r, ...rest } = STATE;
    const bare: DaoDoView = rest;
    assert.deepEqual(resolveDaoRespecCosts(bare), { main: null, side: null, way: null, mastery: null });
    assert.equal(withRespecCost("Confirm", null, "en"), "Confirm");
    assert.deepEqual([withRespecCost("Confirm", 240, "vi"), withRespecCost("确认", 0, "zh_CN")], ["Confirm (240 LT)", "确认 (0 灵石)"]);
  });

  it("no realm or price estimate is left in the Dao Do sources", () => {
    for (const file of fs.readdirSync(daoDir).filter((f) => /\.tsx?$/.test(f))) {
      assert.doesNotMatch(readDao(file), /estimateRealmIndexFromPoints|reallocateCostLtByRealm|respecCostLtByRealm|respecCostsByRealm/, file);
    }
  });

  it("the Way panel's unallocate confirm names the Way price", async () => {
    host.state = { ...STATE, unlocked_ways: STATE.unlocked_ways.map((w) => ({ ...w, open_nodes: [0, 1] })) };
    await openScreen();
    await openWayTab();
    await pickNode(1);
    await click("btn-way-unallocate-node");
    assert.equal(textOf("btn-way-unalloc-stones"), "Confirm (240 LT)");
  });
});
