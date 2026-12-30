/**
 * Wave 5B Lane 1 comprehensive unit & mounted-DOM test suite for:
 * - T-012: BuildPreflightDto mapper (healing_pct, dead_healing_target, phantom labels, clock details, scope_labels),
 *          compact BuildPreflightStrip detail preservation, and live DaoDoPreflightBar inside DaoDoScreen
 * - T-034: Live hover-while-pinned, camera anchor projection, memoized 9-pt Start BFS, portaled WayGlimpseCard
 *          tooltip anti-occlusion, Enter/Shift+Enter match cycling, stat-family chips, Build Seeds focus point,
 *          deduplicated Mastery toggle, and human node titles replacing 'Node #ID'
 * - T-036: Way Insight subsidy, Natal Side-Tree badge, Qi Refining 0-LT/0-pill respec fix, breakthrough free tokens,
 *          and WindowIconRail unspent Dao points badge
 * - T-039: Arena Benchmark tier_mode ("peer" | "plus_one" | "ladder"), 5-realm ladder rendering,
 *          Previous/Pinned Baseline store, and signed Δ Win% & Δ Duration diffs
 *
 * Run: `node --test v2/apps/web/tests/t012_t034_t036_t039_daodo_preflight_benchmark.test.ts`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type {
  BuildPreflightDto,
  CombatBenchmarkView,
  CommandEnvelope,
  DaoDoNodeDetailView,
  DaoDoTopologyView,
  DaoDoView,
  DaoSideTreeDto,
  DaoWayGraphView,
  Reply,
  ViewReq,
  WireRequest,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../src/client/port_protocol.js";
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
        format: "module",
        shortCircuit: true,
        source: "export const detectClientTransport = () => 'electron'; export const createGameClient = async () => { const c = globalThis.__w5b1Client; if (!c) throw new Error('unused'); return c; };",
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
Reflect.set(document.documentElement.style, "getPropertyValue", () => "");
Reflect.set(document, "getElementById", (id: string) => {
  const fn = Reflect.get(document.body, "findByAttribute");
  return typeof fn === "function" ? fn.call(document.body, "id", id) : null;
});
Reflect.set(HTMLElement.prototype, "getContext", () => null);
const MAP_URL = "/assets/data/dao_do_map.json";
const START = 36;
const CHAIN = [910_001, 910_002, 910_003] as const;
globalThis.fetch = async (input) => {
  const file = path.join(repoRoot, String(input));
  if (!fs.existsSync(file)) return new Response(null, { status: 404 });
  if (String(input) !== MAP_URL) return new Response(fs.readFileSync(file));
  const map = JSON.parse(fs.readFileSync(file, "utf8")) as { readonly nodes: readonly object[] };
  const extra = [
    { id: CHAIN[0], mods: [{ stat: "attack_pct", scope: ["hoa"], value: 5, w: 1 }] },
    { id: CHAIN[1], mods: [{ stat: "defense_pct", scope: [], value: 6, w: 1 }] },
    { id: CHAIN[2], mods: [{ stat: "cultivation_speed_pct", scope: [], value: 8, w: 1 }] },
  ];
  return new Response(JSON.stringify({ ...map, nodes: [...map.nodes, ...extra] }));
};

const { act, createElement, useState } = await import("react");
const { renderToStaticMarkup } = await import("react-dom/server");
Reflect.set(globalThis, "IS_REACT_ACT_ENVIRONMENT", true);

const { clearViewCache } = await import("../src/client/use_view.js");
const { publishSharedClient } = await import("../src/ui/shell/shared_session.js");
const {
  bindSharedSession,
  getWindowL10n,
  resetWindowRuntimeState,
  syncWindowLocaleFromDom,
} = await import("../src/ui/components/window_runtime.js");
const { bindFullScreenControls } = await import("../src/ui/components/full_screen_bridge.js");
const { WindowTooltipPortal, closeAllWindowTooltips } = await import("../src/ui/components/WindowTooltipPortal.js");
const { BuildPreflightStrip } = await import("../src/ui/components/BuildPreflightStrip.js");
const { buildPreflightBadgeItems, formatPreflightScopeToken } = await import("../src/ui/windows/character/build_preflight_mapper.js");
const { clearRegisteredWorldCaches } = await import("../src/ui/hud/world_cache_registry.js");
const { SimSessionContext } = await import("../src/ui/hud/world_session_types.js");
const { useWorldSession } = await import("../src/ui/hud/use_world_session.js");
const { WindowIconRail } = await import("../src/ui/shell/WindowIconRail.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const { DaoDoScreen } = await import("../src/ui/windows/dao_do/DaoDoScreen.js");
const { DaoDoToolbar } = await import("../src/ui/windows/dao_do/DaoDoToolbar.js");
const { DaoNodeHoverCard } = await import("../src/ui/windows/dao_do/DaoNodeHoverCard.js");
const { WayPanel } = await import("../src/ui/windows/dao_do/WayPanel.js");
const { SideTreePanel } = await import("../src/ui/windows/dao_do/SideTreePanel.js");
const { computeGlimpseTooltipPosition } = await import("../src/ui/windows/dao_do/WayGlimpseCard.js");
const { DaoDoBenchmarkPanel } = await import("../src/ui/windows/dao_do/DaoDoSeedsBenchmarkPanel.js");
const {
  classifyDaoStatFamily,
  computeFilteredMatches,
  DAO_STAT_FAMILY_FILTERS,
} = await import("../src/ui/windows/dao_do/dao_filters.js");
const {
  buildPointsTooltipContent,
  buildStartPreviewTooltipContent,
  computeStartNeighborhood9Pt,
  getStartBfsComputeCount,
} = await import("../src/ui/windows/dao_do/dao_points_tooltip.js");
const { findElementSeedFocusPoint, projectNodeScreenAnchor } = await import("../src/ui/windows/dao_do/dao_card_format.js");
const { describeMainRespecCost, withRespecCostAndToken } = await import("../src/ui/windows/dao_do/dao_respec_costs.js");
const { clearDaoPlan, EMPTY_DAO_PLAN } = await import("../src/ui/windows/dao_do/dao_plan_store.js");
const { describeWayNodePlan, summarizeDaoPlan } = await import("../src/ui/windows/dao_do/dao_plan_summary.js");
const { mapCombatBenchmarkViewToResult, runLiveDaoBenchmark } = await import("../src/ui/windows/dao_do/dao_logic.js");
const {
  clearAllBenchmarkBaselines,
  clearBenchmarkBaseline,
  computeBucketDelta,
  formatBenchmarkErrorMessage,
  formatSignedPctDelta,
  formatSignedSecDelta,
  getBenchmarkBaseline,
  getLastBenchmarkRun,
  pinBenchmarkBaseline,
  recordBenchmarkRunBaseline,
  resolveLadderStepDelta,
  resolveResultBucketDelta,
} = await import("../src/ui/windows/dao_do/dao_benchmark_diff.js");

const TOPOLOGY: DaoDoTopologyView = {
  baseline: "w5b", map_sha256: "w5b", node_count: 4, edge_count: 3,
  node_ids: [START, CHAIN[0], CHAIN[1], CHAIN[2]],
  node_x: [0, 10, 20, 30], node_y: [0, 0, 5, -5],
  node_kinds: ["start", "small", "notable", "small"],
  node_areas: ["el:hoa", "el:hoa", "el:tho", "el:kim"],
  node_clusters: [0, 0, 5, 0], node_flags: [0, 0, 0, 0],
  node_names: ["Fire Start", "Ember Spark", "Earth Bastion", ""],
  edge_from: [START, CHAIN[0], CHAIN[1]], edge_to: [CHAIN[0], CHAIN[1], CHAIN[2]],
  cluster_ids: [5], cluster_cx: [20], cluster_cy: [5], cluster_radii: [24], cluster_is_keystone: [false],
  non_keystone_cluster_count: 1, keystone_cluster_count: 0,
};

const BASE_PREFLIGHT: BuildPreflightDto = {
  total_art_count: 4, active_art_count: 2, active_art_ratio: "2 / 4", active_art_ids: ["a1", "a2"],
  stripped_arts: [{ art_id: "fire_palm", art_name: "Fire Palm", only_tag: "over_time", source_name: "Silent Vein" }],
  root_locked_arts: [], adapted_art_ids: [], has_zero_offense: false,
  scoped_matches: [
    {
      source_id: "tree:12", source_name: "Ember Meridian", stat: "attack_pct",
      scope: ["hoa", "over_time", "physical>fire"], scope_labels: ["Fire", "Over Time", "Physical -> Fire"],
      matched_art_ids: [], matched_art_count: 0, inactive: true,
    },
  ],
  phantom_companion_sources: ["stat:companion_power_pct"],
  phantom_companion_labels: ["Companion Power"],
  dead_healing: true,
  healing_pct: 28.4,
  dead_healing_target: "dao_do",
  stance_clashes: [], coexisting_stance_labels: [],
  clock_conflict_summaries: ["Pot Finished (7.2s > 5.0s)"],
  clock_conflict_details: ["Pot Finished requires Fire and Water partner arts within 5.0s"],
  stat_override_summaries: [], error_count: 2, warning_count: 2, positive_count: 0, is_clean: false,
};

const NATAL_TREE: DaoSideTreeDto = {
  tree_id: "item:i10", kind: "item", template_id: "phi_kiem", title: "Azure Natal Sword",
  points_spent: 2, free_spent: 1, free_remaining: 1, free_available: 2, is_natal: true,
  nodes: [
    { id: "root", name: "Natal Hilt", kind: "root", x: 0.5, y: 0.85, rank: 1, max_rank: 1, parents: [], desc: "+4% Attack" },
    { id: "n1", name: "Keen Edge", kind: "minor", x: 0.5, y: 0.4, rank: 1, max_rank: 3, parents: ["root"], desc: "+3% Crit Chance" },
  ],
  active: true, dormant: false, element: "kim", respec_cost_lt: 120,
};

const WAY: DaoWayGraphView = {
  way_id: "kim", name: "Kim Đạo", title: "Kiếm Ý", category: "arms", summary: "", accent: "", start_id: 0,
  nodes: [
    { id: 0, x: 0, y: 0, kind: "start", label: "Metal Origin", effect: null, mod_summaries: [], open: true, mods: [] },
    { id: 1, x: 10, y: 0, kind: "minor", label: "", effect: null, mod_summaries: [], open: false, mods: [{ stat: "attack_pct", value: 3, scope: [] }] },
    { id: 2, x: 20, y: 0, kind: "notable", label: "Steel Edge", effect: null, mod_summaries: [], open: false, mods: [{ stat: "crit_chance_pct", value: 4, scope: [] }] },
  ],
  edges: [{ from: 0, to: 1 }, { from: 1, to: 2 }], open_nodes: [0],
};

const DAO_STATE: DaoDoView = {
  person_id: "p1", budget: { total: 10, open: 1, side: 1, way: 0, unspent: 0 }, start_id: START, open_nodes: [START],
  masteries: [], side_trees: [NATAL_TREE],
  unlocked_ways: [{ way_id: "kim", name: "Kim Đạo", category: "arms", accent: "", open_nodes: [0], node_count: 3, free_available: 2, free_spent: 0, free_remaining: 2 }],
  glimpse_offers: [], chaos_gate_open: false, build_deltas: [], topology_loaded: true,
  has_pending_glimpse: false, pending_glimpse_way_id: null, is_player: true, capabilities: [], pending_glimpse_rerolls_used: 0,
  dao_focus_category: null, respec_pills: 2, realm_index: 0, realm_label: "Luyện Khí", mastery_budget: 1, mastery_remaining: 1,
  has_fifth_dao_slot: false, avatar_way_id: null, is_avatar_glimpse: false, max_rerolls: 1, resumed: false,
  respec_unit_cost_lt: 0, side_tree_respec_cost_lt: 0, way_respec_mult: 2, way_respec_cost_lt: 0, mastery_reallocate_cost_lt: 0,
  free_respec_tokens: 2, unspent_dao_points: 0, way_insight_subsidy_remaining: 2,
};

function makeNodeDetail(nodeId: number, overrides: Partial<DaoDoNodeDetailView> = {}): DaoDoNodeDetailView {
  const idx = TOPOLOGY.node_ids.indexOf(nodeId);
  return {
    node_id: nodeId, name: TOPOLOGY.node_names[idx] ?? "", node_kind: TOPOLOGY.node_kinds[idx] ?? "small",
    area: TOPOLOGY.node_areas[idx] ?? "el:hoa", gated: false, gate_open: false, scale: 1,
    mods: [], grants: [], effect: null, effect_rule: null, closes: null,
    cap_id: null, cap_name: null, cap_desc: null, cap_suppressed: false, cap_reason: null,
    open: nodeId === START, planned: false, ok: nodeId !== START, reason: null,
    route: nodeId === START ? [] : [nodeId], route_cost: nodeId === START ? 0 : 1,
    route_net_mods: [], route_purity_previews: [], breakthrough_raw_pp: null, breakthrough_curved_pp: null,
    cluster_mastery: null, can_unallocate_leaf: false, unallocate_cost_lt: 0, respec_pills: 2,
    subtree_respec_count: 0, subtree_respec_cost_lt: 0, subtree_respec_pills: 0, subtree_orphaned_masteries: 0,
    ...overrides,
  };
}

class MockHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  state: DaoDoView = DAO_STATE;
  preflight: BuildPreflightDto | null = BASE_PREFLIGHT;
  benchResponder: ((tierMode: string) => CombatBenchmarkView) | null = null;
  async post(env: CommandEnvelope): Promise<Reply> {
    const req = JSON.parse(env.payloadJson ?? "null") as WireRequest;
    const ok = (body: object): Reply => ({ revision: 1, ok: true, payloadJson: JSON.stringify(body), simHash: "0", rngState: "0" });
    if (req.kind !== "view") return ok({ kind: "action_ack", message: "ok" });
    const v: ViewReq = req.view;
    if (v.kind === "world_summary") return ok({ kind: v.kind, living_count: 100, data_loaded: true, active_json_count: 50 });
    if (v.kind === "dao_do_topology") return ok({ kind: v.kind, ...TOPOLOGY });
    if (v.kind === "dao_do_state") return ok({ kind: v.kind, ...this.state });
    if (v.kind === "dao_do_node_detail") return ok({ kind: v.kind, ...makeNodeDetail(v.node_id) });
    if (v.kind === "dao_way_graph") return ok({ kind: v.kind, ...WAY });
    if (v.kind === "character_detail") {
      return ok({ kind: v.kind, person_id: "p1", name: "Tester", is_player: true, stats: [], preflight: this.preflight });
    }
    if (v.kind === "combat_benchmark" && this.benchResponder !== null) {
      return ok({ kind: v.kind, ...this.benchResponder(v.tier_mode ?? "peer") });
    }
    return { ok: false, error: { code: "sim_fault", message: "unused" } };
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}
}

let tree: MountedTree | null = null;
const flush = async (fn: () => void): Promise<void> => { await act(async () => { fn(); }); };
const until = async (pred: () => boolean, label: string): Promise<void> => {
  const deadline = Date.now() + 8_000;
  while (!pred()) {
    if (Date.now() > deadline) throw new Error(`timed out: ${label}`);
    await act(async () => { await new Promise((r) => setTimeout(r, 5)); });
  }
};

beforeEach(async () => {
  document.documentElement.setAttribute("data-locale", "en");
  syncWindowLocaleFromDom();
  await until(() => getWindowL10n().activeLocale() === "en", "locale");
  clearDaoPlan();
  clearAllBenchmarkBaselines();
  bindFullScreenControls({ close: () => undefined, syncBackVisible: () => undefined, clearPostDeath: () => undefined, isLocked: () => false });
});
afterEach(async () => {
  await flush(() => { closeAllWindowTooltips(); tree?.unmount(); });
  tree = null;
  clearViewCache();
  delete (globalThis as Record<string, unknown>)["__w5b1Client"];
});

describe("T-012: Preflight mapper fixes, compact strip detail retention & live DaoDoPreflightBar", () => {
  it("consumes healing_pct, dead_healing_target, phantom_companion_labels, clock_conflict_details & cleans scope slugs", () => {
    const en = buildPreflightBadgeItems(BASE_PREFLIGHT, "en");
    const byId = new Map(en.map((b) => [b.id, b]));

    // healing_pct consumed directly from DTO + dead_healing_target routed to dao_do
    const heal = byId.get("dead-healing");
    assert.ok(heal);
    assert.match(heal.label, /\+28%/);
    assert.equal(heal.targetKind, "dao_do");
    assert.match(heal.detail ?? "", /Đạo Đồ/);

    // dead_healing_target === "fight" routes to fight/formation
    const fightHeal = buildPreflightBadgeItems({ ...BASE_PREFLIGHT, dead_healing_target: "fight" }, "en").find((b) => b.id === "dead-healing");
    assert.equal(fightHeal?.targetKind, "fight");
    assert.equal(fightHeal?.targetSection, "formation");

    // phantom_companion_labels consumed cleanly without raw stat: prefix
    const phantom = byId.get("phantom-companions");
    assert.ok(phantom);
    assert.match(phantom.detail ?? "", /Companion Power/);
    assert.equal((phantom.detail ?? "").includes("stat:"), false);

    // clock_conflict_details preserved
    const clock = byId.get("clock-conflict-0");
    assert.ok(clock);
    assert.match(clock.detail ?? "", /Fire and Water partner arts/);

    // scope slugs cleaned across EN/VI/ZH (zero raw snake_case or el: leaks)
    const scopedEn = byId.get("scoped-inactive-0");
    assert.ok(scopedEn);
    assert.match(scopedEn.detail ?? "", /Fire, Over Time, Physical → Fire/);
    assert.match(scopedEn.detail ?? "", /Attack %/);
    assert.equal((scopedEn.detail ?? "").includes("over_time"), false);
    assert.equal((scopedEn.detail ?? "").includes("attack_pct"), false);

    const scopedVi = buildPreflightBadgeItems(BASE_PREFLIGHT, "vi").find((b) => b.id === "scoped-inactive-0");
    assert.match(scopedVi?.detail ?? "", /Hỏa, Theo Thời Gian, Vật Lý → Hỏa/);
    const scopedZh = buildPreflightBadgeItems(BASE_PREFLIGHT, "zh_CN").find((b) => b.id === "scoped-inactive-0");
    assert.match(scopedZh?.detail ?? "", /火、持续、物理 → 火/);
    assert.equal(formatPreflightScopeToken("el:kim", "en"), "Metal");

    // Compact BuildPreflightStrip retains detail via data-detail + aria-label + Rosewood tooltip (zero native title= collision)
    const compactHtml = renderToStaticMarkup(
      createElement(BuildPreflightStrip, { items: en, lang: "en", compact: true, maxVisible: 2, testId: "dao-build-preflight" }),
    );
    assert.match(compactHtml, /data-testid="dao-build-preflight"/);
    assert.match(compactHtml, /data-detail=/);
    assert.doesNotMatch(compactHtml, /\btitle=/);
    assert.match(compactHtml, /data-testid="preflight-overflow-toggle"/);
  });

  it("mounts live compact BuildPreflightStrip inside DaoDoScreen", async () => {
    const host = new MockHost();
    publishSharedClient(host);
    bindSharedSession({ ensureClient: async () => host, bumpRevision: () => undefined });
    await act(async () => { tree = await mountTree(createElement(DaoDoScreen)); });
    await until(() => tree!.find("dao-build-preflight") !== null, "live preflight bar in DaoDoScreen");
    const stripText = tree!.find("dao-build-preflight")?.textContent ?? "";
    assert.match(stripText, /Unused healing bonus \(\+28%\)/);
  });
});

describe("T-034: Live hover-while-pinned, camera anchor, memoized 9-pt BFS, portaled glimpse tip, chips & human titles", () => {
  it("projects pinned node anchors across camera pan/zoom and computes Build Seed focus points", () => {
    const payload = buildMainGraphPayload(TOPOLOGY, null);
    const cam = { centerX: 0, centerY: 0, scale: 20, viewportWidth: 1280, viewportHeight: 720, minScale: 1, maxScale: 100 };
    const p1 = projectNodeScreenAnchor(payload, CHAIN[0], cam);
    const p2 = projectNodeScreenAnchor(payload, CHAIN[0], { ...cam, centerX: 5, scale: 40 });
    assert.ok(p1 !== null && p2 !== null);
    assert.notEqual(p1.x, p2.x);
    assert.ok(findElementSeedFocusPoint(payload, "hoa") !== null);
    assert.ok(findElementSeedFocusPoint(payload, "tho") !== null);
  });

  it("memoizes 9-pt Start BFS per (topology, catalogs, startId)", () => {
    const before = getStartBfsComputeCount();
    const s1 = computeStartNeighborhood9Pt(START, TOPOLOGY, null);
    const afterFirst = getStartBfsComputeCount();
    const s2 = computeStartNeighborhood9Pt(START, TOPOLOGY, null);
    const afterSecond = getStartBfsComputeCount();
    assert.ok(s1 !== null && s1 === s2);
    assert.equal(afterFirst, before + 1);
    assert.equal(afterSecond, afterFirst, "second call must hit memo cache");
    const tip = buildStartPreviewTooltipContent(START, "Fire Start", "hoa", TOPOLOGY, null, "en");
    assert.match(tip.lines.join("\n"), /Within 9 pts: 3 marks across 1 clusters/);
    assert.equal(getStartBfsComputeCount(), afterFirst, "tooltip builder reuses memoized BFS");
  });

  it("places portaled WayGlimpseCard tooltips clear of buttons and within viewport", () => {
    const card = { x: 100, y: 120, width: 320, height: 420 };
    const btn = { x: 110, y: 500, width: 300, height: 30 };
    const tip = { width: 320, height: 80 };
    const vp = { width: 1280, height: 720 };
    const pos = computeGlimpseTooltipPosition(card, btn, tip, vp);
    const overlapsBtn =
      pos.left < btn.x + btn.width && pos.left + tip.width > btn.x &&
      pos.top < btn.y + btn.height && pos.top + tip.height > btn.y;
    assert.equal(overlapsBtn, false, "tooltip must stay strictly clear of Inspect Graph button");
    assert.ok(pos.left >= 10 && pos.top >= 10 && pos.top + tip.height <= vp.height - 10);
    assert.match(readDao("WayGlimpseCard.tsx"), /createPortal\(/);
  });

  it("filters by stat family, deduplicates Mastery toggle, and uses human titles (zero 'Node #ID' jargon)", async () => {
    assert.equal(DAO_STAT_FAMILY_FILTERS.length, 5);
    assert.equal(classifyDaoStatFamily("attack_pct"), "offense");
    assert.equal(classifyDaoStatFamily("defense_pct"), "defense");
    assert.equal(classifyDaoStatFamily("healing_pct"), "sustain");
    assert.equal(classifyDaoStatFamily("cultivation_speed_pct"), "cultivation");
    assert.equal(classifyDaoStatFamily("alchemy_success"), "craft");

    const payload = buildMainGraphPayload(TOPOLOGY, null);
    const catalogs = {
      nodeMetaById: new Map([
        [CHAIN[0], { statKeys: ["attack_pct"], desc: "", effect: null, closes: null, cap: null }],
        [CHAIN[1], { statKeys: ["defense_pct"], desc: "", effect: null, closes: null, cap: null }],
        [CHAIN[2], { statKeys: ["cultivation_speed_pct"], desc: "", effect: null, closes: null, cap: null }],
      ]),
    } as never;
    const offRes = computeFilteredMatches(payload, catalogs, "", "all", "all", "offense");
    assert.deepEqual(offRes.orderedMatches, [CHAIN[0]]);
    const defRes = computeFilteredMatches(payload, catalogs, "", "all", "all", "defense");
    assert.deepEqual(defRes.orderedMatches, [CHAIN[1]]);

    // Deduplicated Mastery toggle: btn-mastery-mode is gone, btn-mastery-badge remains
    assert.equal(readDao("DaoDoToolbar.tsx").includes('data-testid="btn-mastery-mode"'), false);

    // Mounted DaoDoScreen: live hover-while-pinned + human status titles + stat-family chip click
    const host = new MockHost();
    publishSharedClient(host);
    bindSharedSession({ ensureClient: async () => host, bumpRevision: () => undefined });
    await act(async () => { tree = await mountTree(createElement(DaoDoScreen)); });
    await until(() => tree!.find("dao-stat-filter-offense") !== null, "stat family chips mounted");

    await flush(() => window.__ttdDaoDoControls?.selectNodeById(CHAIN[0]));
    await until(() => tree!.find("dao-node-hover-card") !== null, "pinned card");
    assert.equal(tree!.find("dao-node-hover-card")?.getAttribute("data-pinned"), "true");
    const statusText = tree!.find("dao-status-bar")?.textContent ?? "";
    assert.match(statusText, /Ember Spark/);
    assert.equal(/Node #|to #\d+/.test(statusText), false, `jargon leaked into status: ${statusText}`);

    // Hover a DIFFERENT node while CHAIN[0] is pinned -> live hover card appears alongside pinned card!
    await flush(() => window.__ttdDaoDoControls?.hoverNodeById(CHAIN[1]));
    await until(() => tree!.find("dao-node-live-hover-card") !== null, "live hover card while pinned");
    assert.equal(tree!.find("dao-node-hover-card")?.getAttribute("data-pinned"), "true");
    assert.equal(tree!.find("dao-node-live-hover-card")?.getAttribute("data-pinned"), "false");
    assert.match(tree!.find("dao-node-live-hover-card")?.textContent ?? "", /Earth Bastion/);
  });
});

describe("T-036: Subsidies, Qi Refining 0-pill respec fix & WindowIconRail unspent Dao badge", () => {
  it("fixes DaoNodeHoverCard 0-pill bug when cost_lt === 0 and shows free breakthrough tokens when cost_lt > 0", () => {
    const stageRef = { current: null };
    const freeSubtreeHtml = renderToStaticMarkup(
      createElement(DaoNodeHoverCard, {
        mode: "node", pinned: true, anchor: { x: 120, y: 120 }, stageRef, iconsCatalog: null,
        locale: "en", readOnly: false, busy: false, startNodeId: START, respecPills: 2, freeRespecTokens: 1,
        nodeDetail: makeNodeDetail(CHAIN[0], {
          open: true, ok: false, can_unallocate_leaf: false,
          subtree_respec_count: 3, subtree_respec_cost_lt: 0, subtree_respec_pills: 0,
        }),
        onRespecNode: () => {},
      }),
    );
    assert.match(freeSubtreeHtml, /0 LT, 0 pills/);
    assert.equal(freeSubtreeHtml.includes("1× Tẩy Mạch Đan"), false, "must NOT clamp 0 pills up to 1 when cost_lt === 0");

    const tokenText = withRespecCostAndToken("Confirm", 240, "en", 2);
    assert.match(tokenText, /Free Token \(2\) · 0 LT/);
    const freeText = withRespecCostAndToken("Confirm", 0, "en", 0);
    assert.match(freeText, /Free · 0 LT/);
    assert.match(describeMainRespecCost(DAO_STATE, "en"), /Free \(0 LT, 0 pills\)/);
    assert.match(describeMainRespecCost({ ...DAO_STATE, respec_unit_cost_lt: 120 }, "en"), /2 free tokens/);
  });

  it("consumes Way Insight subsidy, Natal Side-Tree badge, Points tooltip subsidies, and WindowIconRail badge", () => {
    // Way subsidy allows planning 1 node with 0 shared unspent points
    const wayOverview = summarizeDaoPlan({
      plan: { ...EMPTY_DAO_PLAN, ownerId: "p1", way: { wayId: "kim", nodeIds: [1] } },
      state: DAO_STATE, mainPayload: null, activeWay: WAY, catalogs: null, areaScales: new Map(), locale: "en",
    });
    assert.equal(wayOverview.byTab.the_way.pointCost, 0);
    assert.equal(wayOverview.byTab.the_way.blockReason, "");
    assert.match(describeWayNodePlan(WAY, WAY.nodes[1]!, [], [1], DAO_STATE, 2, "en"), /Free · Way Insight/);

    const wayHtml = renderToStaticMarkup(
      createElement(WayPanel, {
        state: DAO_STATE, waysCatalog: [], activeWay: WAY, selectedWayNode: WAY.nodes[1]!,
        payWithPill: false, busy: false, onSelectWay: () => {}, onGlimpse: () => {},
        onConfirmUnlock: () => {}, onDeclineGlimpse: () => {}, onOpenGlimpseModal: () => {},
        onApplyNode: () => {}, onUnallocateNode: () => {}, onTogglePill: () => {},
      }),
    );
    assert.match(wayHtml, /data-testid="way-subsidy-badge-kim"/);
    assert.match(wayHtml, /data-testid="way-active-subsidy-banner"/);
    assert.equal(/<button[^>]*disabled=""[^>]*data-testid="btn-way-apply-node"/.test(wayHtml), false, "Way subsidy enables allocation at 0 shared points");
    assert.equal(wayHtml.includes("Node #1"), false, "human title replaces Node #1 jargon");

    const sideHtml = renderToStaticMarkup(
      createElement(SideTreePanel, {
        state: DAO_STATE, catalog: [], payWithPill: false, busy: false,
        onApply: () => {}, onUnallocate: () => {}, onTogglePill: () => {},
      }),
    );
    assert.match(sideHtml, /data-testid="sidetree-natal-badge-item:i10"/);
    assert.match(sideHtml, /data-testid="sidetree-active-natal-badge"/);

    const ptsTip = buildPointsTooltipContent(DAO_STATE, null, [], "en");
    assert.match(ptsTip.lines.join("\n"), /Way Insight subsidy: 2 free/);
    assert.match(ptsTip.lines.join("\n"), /Qi Refining respec: Free/);

    // WindowIconRail unspent Dao points badge (desktop, compact, 99+ cap, hidden at 0 / observer)
    const railDesktop = renderToStaticMarkup(
      createElement(WindowIconRail, {
        activePanelKind: null, activeFullKind: null, viewportWidth: 1920, viewportHeight: 1080,
        unspentDaoPoints: 7, onOpen: () => {},
      }),
    );
    assert.match(railDesktop, /data-testid="dao-unspent-rail-badge"[^>]*>7</);

    const railCompactCap = renderToStaticMarkup(
      createElement(WindowIconRail, {
        activePanelKind: null, activeFullKind: null, viewportWidth: 1280, viewportHeight: 720,
        unspentDaoPoints: 140, onOpen: () => {},
      }),
    );
    assert.match(railCompactCap, /data-testid="dao-unspent-rail-badge"[^>]*>99\+</);

    const railObs = renderToStaticMarkup(
      createElement(WindowIconRail, {
        activePanelKind: null, activeFullKind: null, observerMode: true,
        unspentDaoPoints: 10, onOpen: () => {},
      }),
    );
    assert.equal(railObs.includes('data-testid="dao-unspent-rail-badge"'), false);
  });
});

describe("T-039: Arena Benchmark tier_mode, 5-realm ladder & Baseline Δ diff", () => {
  const mkBucket = (winPct: number, medianS: number) => ({
    ok: true, samples: 12, wins: Math.round((winPct / 100) * 12), draws: 0,
    losses: 12 - Math.round((winPct / 100) * 12), flights: 0,
    win_pct: winPct, draw_pct: 0, score_pct: winPct, ci_half: 18, median_s: medianS, oom_pct: 0,
  });

  it("wires tier_mode on combat_benchmark ViewReq, maps ladder_steps, manages baselines & renders signed Δ", async () => {
    let seenTierMode: string | null | undefined;
    const ladderView: CombatBenchmarkView = {
      ok: true, cached: false, exclude_consumables: true, realm_index: 1, season: 12, samples: 12,
      build_hash: "h2", tier_mode: "ladder", target_realm_index: 4,
      typical: mkBucket(75, 10.2), top_end: mkBucket(50, 13.4),
      ladder_steps: [
        { realm_index: 0, realm_name: "Qi Refining", typical: mkBucket(95, 6.0), top_end: mkBucket(85, 7.5) },
        { realm_index: 1, realm_name: "Foundation", typical: mkBucket(75, 10.2), top_end: mkBucket(50, 13.4) },
      ],
    };
    const fakeClient = {
      async post(env: { payloadJson: string }) {
        const req = JSON.parse(env.payloadJson) as { view?: { tier_mode?: string | null } };
        seenTierMode = req.view?.tier_mode;
        return { ok: true as const, payloadJson: JSON.stringify({ kind: "combat_benchmark", ...ladderView }) };
      },
    };
    const nextRes = await runLiveDaoBenchmark(fakeClient as never, 12, () => {}, () => false, [], "en", undefined, "ladder");
    assert.equal(seenTierMode, "ladder");
    assert.equal(nextRes.tierMode, "ladder");
    assert.equal(nextRes.ladderSteps?.length, 2);

    const prevRes = mapCombatBenchmarkViewToResult({
      ...ladderView, build_hash: "h1",
      typical: mkBucket(58.3, 12.0), top_end: mkBucket(41.7, 15.0),
      ladder_steps: [
        { realm_index: 0, realm_name: "Qi Refining", typical: mkBucket(90, 6.5), top_end: mkBucket(80, 8.0) },
        { realm_index: 1, realm_name: "Foundation", typical: mkBucket(58.3, 12.0), top_end: mkBucket(41.7, 15.0) },
      ],
    });
    const autoBase = recordBenchmarkRunBaseline("p1", prevRes, nextRes, "ladder");
    assert.ok(autoBase !== null && !autoBase.pinned);

    const dTyp = resolveResultBucketDelta(nextRes, autoBase, "typical");
    assert.ok(dTyp !== null);
    assert.equal(formatSignedPctDelta(dTyp.winPctDelta), "+16.7%");
    assert.equal(formatSignedSecDelta(dTyp.durationSecDelta), "-1.8s");
    assert.ok(resolveLadderStepDelta(nextRes.ladderSteps![1]!, autoBase) !== null);
    assert.deepEqual(computeBucketDelta(nextRes.typical!, prevRes.typical!).winPctDelta, 16.7);

    // Pinning preserves baseline across new runs; Clear removes it
    const pinned = pinBenchmarkBaseline("p1", prevRes, "ladder");
    assert.equal(recordBenchmarkRunBaseline("p1", nextRes, nextRes, "ladder")?.buildHash, pinned.buildHash);
    clearBenchmarkBaseline("p1", "ladder");
    assert.equal(getBenchmarkBaseline("p1", "ladder"), null);
    assert.match(formatBenchmarkErrorMessage("max_realm_no_plus_one", "en"), /maximum realm/);

    const panelHtml = renderToStaticMarkup(
      createElement(DaoDoBenchmarkPanel, {
        running: false, progress: 12, total: 12, result: nextRes, tierMode: "ladder",
        baseline: pinned, locale: "en",
        onSelectTierMode: () => {}, onPinBaseline: () => {}, onClearBaseline: () => {},
        onRerun: () => {}, onCancel: () => {}, onClose: () => {},
      }),
    );
    assert.match(panelHtml, /data-testid="dao-benchmark-tier-selector"/);
    assert.match(panelHtml, /data-testid="btn-bench-tier-peer"/);
    assert.match(panelHtml, /data-testid="btn-bench-tier-plus_one"/);
    assert.match(panelHtml, /data-testid="btn-bench-tier-ladder"/);
    assert.match(panelHtml, /data-testid="btn-dao-benchmark-pin-baseline"/);
    assert.match(panelHtml, /data-testid="btn-dao-benchmark-clear-baseline"/);
    assert.match(panelHtml, /data-testid="dao-benchmark-overall-delta"/);
    assert.match(panelHtml, /data-testid="dao-benchmark-delta-typical"/);
    assert.match(panelHtml, /\+16\.7%/);
    assert.match(panelHtml, /-1\.8s/);
    assert.match(panelHtml, /data-testid="dao-benchmark-ladder"/);
    assert.match(panelHtml, /data-testid="dao-benchmark-ladder-step-0"/);
    assert.match(panelHtml, /data-testid="dao-benchmark-ladder-step-1"/);
    assert.match(panelHtml, /data-testid="dao-benchmark-ladder-delta-1"/);
  });
});

describe("Wave 5B Step 3 — Mandatory 1:1 Regression Proof (RC-W5B1-01..07)", () => {
  const mkBucket = (winPct: number, medianS: number) => ({
    ok: true, samples: 12, wins: Math.round((winPct / 100) * 12), draws: 0,
    losses: 12 - Math.round((winPct / 100) * 12), flights: 0,
    win_pct: winPct, draw_pct: 0, score_pct: winPct, ci_half: 18, median_s: medianS, oom_pct: 0,
  });

  const reactProp = (node: object, propName: string): ((ev: unknown) => void) | undefined => {
    const key = Object.keys(node).find((k) => k.startsWith("__reactProps$"));
    if (key === undefined) return undefined;
    const props = Reflect.get(node, key) as Record<string, unknown>;
    const fn = props[propName];
    return typeof fn === "function" ? (fn as (ev: unknown) => void) : undefined;
  };

  it("RC-W5B1-01 (P1): BuildPreflightStrip omits native title= while exposing item.detail via Rosewood tooltip & data-detail", async () => {
    const items = buildPreflightBadgeItems(BASE_PREFLIGHT, "en");
    const nonClickableItems = [
      { id: "note-only", tone: "warn" as const, label: "Passive check", detail: "Detailed passive tooltip text" },
      ...items,
    ];
    const compactHtml = renderToStaticMarkup(
      createElement(BuildPreflightStrip, { items: nonClickableItems, lang: "en", compact: true, maxVisible: 4, testId: "dao-build-preflight" }),
    );
    const fullHtml = renderToStaticMarkup(
      createElement(BuildPreflightStrip, { items: nonClickableItems, lang: "en", compact: false, testId: "dao-build-preflight" }),
    );
    assert.doesNotMatch(compactHtml, /\btitle=/, "compact badges must never emit native title=");
    assert.doesNotMatch(fullHtml, /\btitle=/, "full badges must never emit native title=");
    assert.match(compactHtml, /data-detail="Detailed passive tooltip text"/);
    assert.match(compactHtml, /aria-label="Passive check — Detailed passive tooltip text"/);

    // Mount with WindowTooltipPortal: verify title is absent on badge, non-clickable wrapper is keyboard-focusable,
    // and F2 opens the Rosewood tooltip carrying item.detail.
    await act(async () => {
      tree = await mountTree(
        createElement("div", null,
          createElement(BuildPreflightStrip, { items: nonClickableItems, lang: "en", compact: true, maxVisible: 4, testId: "dao-build-preflight" }),
          createElement(WindowTooltipPortal),
        ),
      );
    });
    const passiveBadge = tree!.find("preflight-badge-note-only")!;
    assert.ok(passiveBadge);
    assert.equal(passiveBadge.getAttribute("title"), null);
    assert.equal(passiveBadge.getAttribute("data-detail"), "Detailed passive tooltip text");
    const wrapper = passiveBadge.parentNode!;
    assert.equal(wrapper.getAttribute("tabindex"), "0", "non-clickable compact badge wrapper must be keyboard-focusable");
    const clickableBadge = tree!.find("preflight-badge-dead-healing")!;
    assert.equal(clickableBadge.parentNode!.getAttribute("tabindex"), null, "clickable button must not nest inside a second tabIndex=0");
    await flush(() => {
      reactProp(wrapper, "onKeyDown")?.({
        key: "F2",
        currentTarget: wrapper,
        nativeEvent: { isComposing: false, keyCode: 113 },
        preventDefault: () => undefined,
        stopPropagation: () => undefined,
      });
    });
    const tipCard = document.getElementById("ttd-win-tooltip-card-0");
    assert.ok(tipCard !== null, "Rosewood tooltip portal must open on F2");
    assert.match(tipCard.textContent ?? "", /Detailed passive tooltip text/);
  });

  it("RC-W5B1-02 (P1): WindowIconRail reads unspentDaoPoints from SimSessionContext with 0 duplicate RPCs, 0 cold-boot not_found, and alive guard", async () => {
    const FRONTEND = {
      outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false,
      observer_last_run_speed: "1x", observer_drawer_open: false,
      observer_auto_pause: { preset: "balanced", spoiler_safe_duels: true },
      map_traveler_filter: { mortal: "off", observer: "off" }, observer_map_lens: "sect_realms",
      outliner_pins_structured: [], focus_baselines_structured: [], first_steps_dismissed: false, first_steps_done: [],
    };
    class CountingSessionHost implements PortGameClient {
      readonly transport = "electron" as const;
      readonly isDisposed = false;
      readonly views: ViewReq["kind"][] = [];
      notFoundCount = 0;
      livingCount = 100;
      playerId = "p1";
      alive = true;
      unspent = 5;
      count(kind: ViewReq["kind"]): number { return this.views.filter((k) => k === kind).length; }
      async post(env: CommandEnvelope): Promise<Reply> {
        const req = JSON.parse(env.payloadJson ?? "null") as WireRequest;
        const ok = (body: object): Reply => ({ revision: 1, ok: true, payloadJson: JSON.stringify(body), simHash: "0", rngState: "0" });
        if (req.kind !== "view") return ok({ kind: "action_ack", message: "ok" });
        const v: ViewReq = req.view;
        this.views.push(v.kind);
        if (v.kind === "settings") {
          return ok({
            kind: "settings", locale: "en", audio_mute: false, audio_master: 80, audio_music: 80,
            audio_ambience: 80, audio_sfx: 80, audio_ui: 80, tooltip_delay: 0.3, tooltip_lock_delay: 1,
            tooltip_close_grace: 0.3, tooltip_warm_window: 0.5, tooltip_depth_max: 5,
            tooltip_lock: ["timer"], reduced_motion: false, colorblind: false, fighter_style: "style_c",
            letter_hotkeys: true, vsync: true, fight_speed: 1, fight_auto_pace: true,
            spirit_stone_format: "plain", new_player_hints: true, quiet_season_mode: "toast",
            borders: true, fight_formation_diagram: true, outliner_open: true,
          });
        }
        if (v.kind === "world_summary") {
          return ok({
            kind: "world_summary", year: 200, season: 1, season_name: "Spring", living_count: this.livingCount,
            province_count: 1, sect_count: 1, player_id: this.playerId, player_name: this.playerId ? "Tester" : "",
            player_realm: "Qi Refining", observer_mode: false, data_loaded: true, active_json_count: 10,
            frontend: FRONTEND,
          });
        }
        if (v.kind === "map_snapshot") {
          return ok({ kind: "map_snapshot", year: 200, season: 1, lens: "sect_realms", provinces: [], places: [], overlays: [], travelers: [] });
        }
        if (v.kind === "player_hud_summary") {
          if (!this.playerId) {
            this.notFoundCount += 1;
            return ok({ kind: "error", error: { code: "not_found", message: "no player in empty world" } });
          }
          return ok({
            kind: "player_hud_summary", person_id: this.playerId, name: "Tester", nickname: "",
            alive: this.alive, age: 20, lifespan_max: 100, realm_index: 0, realm_name: "Qi Refining",
            stage: 1, level: 1, tu_vi: 10, tu_vi_req: 100, tu_vi_rate_season: 10, dan_doc: 0, tam_ma: 0,
            hp_ratio: 1, hp_cur: 100, hp_max: 100, balance_lt: 100, combat_rating: 50,
            sect_id: "", sect_name: "", sect_rank: "", sect_contribution: 0,
            location_id: "l1", location_name: "Valley", sex: "m", portrait_path: "",
            can_breakthrough: false, unspent_dao_points: this.unspent, free_respec_tokens: 0,
          });
        }
        return { ok: false, error: { code: "sim_fault", message: `unexpected view ${v.kind}` } };
      }
      step(): Promise<never> { return Promise.reject(new Error("unused")); }
      cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
      async dispose(): Promise<void> {}
    }

    let latestSession: ReturnType<typeof useWorldSession> | null = null;
    const Harness = () => {
      const s = useWorldSession();
      latestSession = s;
      return createElement(
        SimSessionContext.Provider,
        { value: s.contextValue },
        createElement(WindowIconRail, { activePanelKind: null, activeFullKind: null, onOpen: () => {} }),
      );
    };

    // Case A: Live mortal world -> badge renders 5 with EXACTLY 1 player_hud_summary RPC (0 duplicate!)
    const liveHost = new CountingSessionHost();
    (globalThis as Record<string, unknown>)["__w5b1Client"] = liveHost;
    await act(async () => { tree = await mountTree(createElement(Harness)); });
    await until(() => tree!.find("dao-unspent-rail-badge")?.textContent === "5", "live rail badge=5");
    assert.equal(liveHost.count("player_hud_summary"), 1, "must NOT duplicate player_hud_summary RPC on initial boot");

    // Sim tick -> still exactly +1 RPC (total 2, never 4)
    liveHost.unspent = 8;
    await flush(() => { latestSession!.bumpRevision("sim"); });
    await until(() => tree!.find("dao-unspent-rail-badge")?.textContent === "8", "live rail badge=8 after sim tick");
    assert.equal(liveHost.count("player_hud_summary"), 2, "must fire exactly 1 player_hud_summary RPC per sim tick");

    // Case C: Dead player (alive: false, unspent: 8) -> badge MUST hide
    liveHost.alive = false;
    await flush(() => { latestSession!.bumpRevision("sim"); });
    await until(() => tree!.find("dao-unspent-rail-badge") === null, "dead player hides rail badge");
    assert.equal(liveHost.count("player_hud_summary"), 3);

    await flush(() => tree?.unmount());
    tree = null;
    clearViewCache();

    // Case B: Cold-boot empty world (living_count: 0, player_id: "") -> 0 player_hud_summary RPCs, 0 not_found errors
    const emptyHost = new CountingSessionHost();
    emptyHost.livingCount = 0;
    emptyHost.playerId = "";
    (globalThis as Record<string, unknown>)["__w5b1Client"] = emptyHost;
    latestSession = null;
    await act(async () => { tree = await mountTree(createElement(Harness)); });
    await until(() => latestSession !== null && latestSession.summary !== null, "empty world summary settled");
    await act(async () => { await new Promise((r) => setTimeout(r, 40)); });
    assert.equal(emptyHost.count("player_hud_summary"), 0, "empty world must never dispatch player_hud_summary");
    assert.equal(emptyHost.notFoundCount, 0, "empty world must never trigger not_found");
    assert.equal(tree!.find("dao-unspent-rail-badge"), null);
  });

  it("RC-W5B1-03 (P1): DaoDoScreen benchmark last-run store clears on world reset and persists across tier switch & reopen", async () => {
    const host = new MockHost();
    let nextPeerWin = 50;
    let nextPlusOneWin = 25;
    host.benchResponder = (tierMode) => ({
      ok: true, cached: false, exclude_consumables: true, realm_index: 1, season: 1, samples: 24,
      build_hash: `h_${tierMode}_${nextPeerWin}`,
      tier_mode: tierMode as "peer" | "plus_one" | "ladder",
      target_realm_index: tierMode === "plus_one" ? 2 : 1,
      typical: mkBucket(tierMode === "plus_one" ? nextPlusOneWin : nextPeerWin, 10),
      top_end: mkBucket(tierMode === "plus_one" ? nextPlusOneWin : nextPeerWin, 12),
    });
    publishSharedClient(host);
    bindSharedSession({ ensureClient: async () => host, bumpRevision: () => undefined });
    await act(async () => { tree = await mountTree(createElement(DaoDoScreen)); });
    await until(() => tree!.find("btn-dao-benchmark-row") !== null, "benchmark button mounted");

    // World 1, Run #1 (Peer = 50%)
    await flush(() => { tree!.click("btn-dao-benchmark-row"); });
    await until(() => tree!.find("dao-benchmark-stats") !== null, "world 1 peer run 1");
    assert.match(tree!.find("dao-benchmark-baseline-banner")?.textContent ?? "", /Baseline: none/);
    assert.equal(getLastBenchmarkRun("p1", "peer")?.overall?.winPct, 50);

    // Cross-world reset while DaoDoScreen stays MOUNTED!
    nextPeerWin = 75;
    await flush(() => {
      clearRegisteredWorldCaches();
      resetWindowRuntimeState();
    });
    assert.equal(getLastBenchmarkRun("p1", "peer"), null, "world reset must clear lastRunStore");

    // World 2, Run #1 (Peer = 75%) -> MUST NOT leak World 1's 50% as Previous Run!
    await flush(() => { tree!.click("btn-dao-benchmark-row"); });
    await until(() => tree!.find("dao-benchmark-stats") !== null, "world 2 peer run 1");
    assert.match(tree!.find("dao-benchmark-baseline-banner")?.textContent ?? "", /Baseline: none/);
    assert.equal(tree!.find("dao-benchmark-overall-delta"), null, "World 1 result must NEVER leak into World 2 delta");

    // Same world: Peer #1 (50%) -> switch to +1 Realm (25%) -> close/reopen DaoDoScreen -> Peer #2 (75%)
    clearAllBenchmarkBaselines();
    nextPeerWin = 50;
    await flush(() => { tree!.click("btn-dao-benchmark-rerun"); });
    await until(() => (tree!.find("dao-benchmark-stats")?.textContent ?? "").includes("50.0%"), "peer 50%");

    nextPlusOneWin = 25;
    await flush(() => { tree!.click("btn-bench-tier-plus_one"); });
    await until(() => (tree!.find("dao-benchmark-stats")?.textContent ?? "").includes("25.0%"), "plus_one 25%");

    // Unmount and remount DaoDoScreen (same world)
    await flush(() => tree?.unmount());
    tree = null;
    nextPeerWin = 75;
    await act(async () => { tree = await mountTree(createElement(DaoDoScreen)); });
    await until(() => tree!.find("btn-dao-benchmark-row") !== null, "remounted benchmark button");
    await flush(() => { tree!.click("btn-dao-benchmark-row"); });
    await until(() => tree!.find("dao-benchmark-overall-delta") !== null, "peer #2 promotes peer #1 across reopen");
    assert.match(tree!.find("dao-benchmark-baseline-banner")?.textContent ?? "", /Baseline: Previous Run/);
    assert.match(tree!.find("dao-benchmark-overall-delta")?.textContent ?? "", /\+25\.0%/);
  });

  it("RC-W5B1-04 (P2): Search Enter jumps synchronously to match index 0 before 120ms debounce & trailing debounce never resets cursor", async () => {
    const host = new MockHost();
    // CHAIN[0] ("Ember Spark") is open; CHAIN[1] ("Earth Bastion") is unallocated -> respec button enabled iff CHAIN[0] is selected!
    host.state = { ...DAO_STATE, open_nodes: [START, CHAIN[0]] };
    publishSharedClient(host);
    bindSharedSession({ ensureClient: async () => host, bumpRevision: () => undefined });
    await act(async () => { tree = await mountTree(createElement(DaoDoScreen)); });
    await until(() => tree!.find("btn-dao-respec") !== null, "DaoDoScreen mounted");

    const screenRoot = tree!.find("dao-do-screen")!;
    const findTag = (node: { readonly tagName?: string; readonly childNodes?: ReadonlyArray<unknown> }, tag: string): typeof node | null => {
      if (node.tagName === tag) return node;
      for (const child of node.childNodes ?? []) {
        const hit = findTag(child as typeof node, tag);
        if (hit !== null) return hit;
      }
      return null;
    };
    const input = findTag(screenRoot, "INPUT");
    assert.ok(input !== null, "search input must mount");
    const isRespecDisabled = (): boolean => tree!.find("btn-dao-respec")!.hasAttribute("disabled");
    assert.equal(isRespecDisabled(), true, "respec starts disabled before any non-start node is selected");

    // Type "b" (matches Ember Spark [0], Earth Bastion [1]; excludes Fire Start) and press Enter IMMEDIATELY (<120ms debounce!)
    await flush(() => {
      Reflect.set(input, "value", "b");
      reactProp(input, "onInput")?.({ currentTarget: input, target: input });
      reactProp(input, "onKeyDown")?.({
        key: "Enter",
        shiftKey: false,
        currentTarget: input,
        nativeEvent: { isComposing: false, keyCode: 13 },
        defaultPrevented: false,
        preventDefault() { (this as { defaultPrevented: boolean }).defaultPrevented = true; },
      });
    });
    assert.ok(tree!.find("dao-match-count") !== null, "Enter must flush filter immediately before 120ms debounce");
    assert.equal(isRespecDisabled(), false, "first Enter must select match index 0 (Ember Spark, open), not skip to index 1");

    // Wait >160ms so the trailing 120ms debounce fires — cursor MUST stay at 0 so the next Enter advances to index 1!
    await act(async () => { await new Promise((r) => setTimeout(r, 170)); });
    assert.equal(isRespecDisabled(), false, "trailing debounce must not disturb selected match 0");

    await flush(() => {
      reactProp(input, "onKeyDown")?.({
        key: "Enter",
        shiftKey: false,
        currentTarget: input,
        nativeEvent: { isComposing: false, keyCode: 13 },
        defaultPrevented: false,
        preventDefault() { (this as { defaultPrevented: boolean }).defaultPrevented = true; },
      });
    });
    assert.equal(isRespecDisabled(), true, "second Enter must advance from index 0 to index 1 (Earth Bastion, unallocated)");
  });

  it("RC-W5B1-05 (P2): DaoDoPreflightBar renders all-clear & dao_do badges as non-clickable <span> while keeping fight as <button>", async () => {
    const host = new MockHost();
    host.preflight = { ...BASE_PREFLIGHT, has_zero_offense: true, stripped_arts: [], scoped_matches: [], phantom_companion_sources: [], phantom_companion_labels: [] };
    publishSharedClient(host);
    bindSharedSession({ ensureClient: async () => host, bumpRevision: () => undefined });
    await act(async () => { tree = await mountTree(createElement(DaoDoScreen)); });
    await until(() => tree!.find("preflight-badge-dead-healing") !== null, "preflight badges mounted");

    const daoDoBadge = tree!.find("preflight-badge-dead-healing")!;
    const fightBadge = tree!.find("preflight-badge-zero-offense")!;
    assert.equal(daoDoBadge.tagName, "SPAN", "dao_do-targeted badge inside DaoDoPreflightBar must be a non-clickable <span>");
    assert.equal(fightBadge.tagName, "BUTTON", "fight-targeted badge inside DaoDoPreflightBar must stay a clickable <button>");

    // Also verify all-clear renders as non-clickable <span>
    await flush(() => tree?.unmount());
    tree = null;
    host.preflight = {
      ...BASE_PREFLIGHT, has_zero_offense: false, stripped_arts: [], scoped_matches: [], phantom_companion_sources: [],
      phantom_companion_labels: [], dead_healing: false, clock_conflict_summaries: [], clock_conflict_details: [],
      error_count: 0, warning_count: 0, is_clean: true,
    };
    resetWindowRuntimeState();
    await act(async () => { tree = await mountTree(createElement(DaoDoScreen)); });
    await until(() => tree!.find("preflight-badge-all-clear") !== null, "all-clear badge mounted");
    assert.equal(tree!.find("preflight-badge-all-clear")!.tagName, "SPAN", "all-clear badge must be a non-clickable <span>");
  });

  it("RC-W5B1-06 (P2): Live hover card re-runs anti-occlusion after pinned card moves under wheel zoom", async () => {
    let movePinned!: (pt: { x: number; y: number }) => void;
    const stageRef: { current: HTMLDivElement | null } = { current: null };
    const Stage = () => {
      const [pinnedAnchor, setPinnedAnchor] = useState({ x: 80, y: 80 });
      movePinned = setPinnedAnchor;
      return createElement(
        "div",
        { ref: stageRef, "data-testid": "test-stage" },
        createElement(DaoNodeHoverCard, {
          mode: "node", pinned: true, anchor: pinnedAnchor, stageRef, iconsCatalog: null,
          locale: "en", readOnly: false, busy: false, nodeDetail: makeNodeDetail(CHAIN[0]),
        }),
        createElement(DaoNodeHoverCard, {
          testId: "dao-node-live-hover-card", mode: "node", pinned: false,
          anchor: { x: 460, y: 120 }, stageRef, iconsCatalog: null,
          locale: "en", readOnly: false, busy: false, nodeDetail: makeNodeDetail(CHAIN[1]),
        }),
      );
    };
    const origRect = HTMLElement.prototype.getBoundingClientRect;
    const origQuery = HTMLElement.prototype.querySelector;
    const readCardBox = (node: object) => {
      const st = Reflect.get(node, "style") as Record<string, unknown> | undefined;
      const left = Number.parseFloat(String(st?.["left"] ?? "0")) || 0;
      const top = Number.parseFloat(String(st?.["top"] ?? "0")) || 0;
      return { left, top, right: left + 320, bottom: top + 220, width: 320, height: 220, x: left, y: top };
    };
    Reflect.set(HTMLElement.prototype, "getBoundingClientRect", function mockRect(this: HTMLElement) {
      if (this.getAttribute("data-testid") === "test-stage") {
        return { left: 0, top: 0, right: 1280, bottom: 720, width: 1280, height: 720, x: 0, y: 0 };
      }
      return readCardBox(this);
    });
    Reflect.set(HTMLElement.prototype, "querySelector", function mockQuery(this: HTMLElement, sel: string) {
      if (sel.includes('data-testid="dao-node-hover-card"')) {
        const fn = Reflect.get(this, "findByAttribute");
        return typeof fn === "function" ? fn.call(this, "data-testid", "dao-node-hover-card") : null;
      }
      return origQuery.call(this, sel);
    });
    try {
      await act(async () => { tree = await mountTree(createElement(Stage)); });
      const stageNode = tree!.find("test-stage")!;
      Reflect.set(stageNode, "clientWidth", 1280);
      Reflect.set(stageNode, "clientHeight", 720);
      const pinnedEl = tree!.find("dao-node-hover-card")!;
      const liveEl = tree!.find("dao-node-live-hover-card")!;
      for (const el of [pinnedEl, liveEl]) {
        Reflect.set(el, "offsetWidth", 320);
        Reflect.set(el, "offsetHeight", 220);
      }
      // Trigger initial layout against 1280x720 stage and 320x220 cards
      await flush(() => { movePinned({ x: 81, y: 80 }); });
      const liveBefore = readCardBox(liveEl);

      // Zoom shifts pinned card directly onto the live card's original box
      await flush(() => { movePinned({ x: liveBefore.left - 22, y: liveBefore.top - 18 }); });
      const pRect = readCardBox(pinnedEl);
      const lRect = readCardBox(liveEl);
      const overlapW = Math.min(pRect.right, lRect.right) - Math.max(pRect.left, lRect.left);
      const overlapH = Math.min(pRect.bottom, lRect.bottom) - Math.max(pRect.top, lRect.top);
      assert.equal(overlapW > 2 && overlapH > 2, false, `live hover card must move clear of shifted pinned card (pinned=${pRect.left},${pRect.top} live=${lRect.left},${lRect.top})`);
    } finally {
      Reflect.set(HTMLElement.prototype, "getBoundingClientRect", origRect);
      Reflect.set(HTMLElement.prototype, "querySelector", origQuery);
    }
  });

  it("RC-W5B1-07 (P2): Benchmark copy removes exclude_consumables from text, Tools menu uses dynamic bout count, & 1080p minimap clearance CSS", async () => {
    // 1. Clean exclude_consumables visible text while keeping data-rule="exclude_consumables"
    const panelHtml = renderToStaticMarkup(
      createElement(DaoDoBenchmarkPanel, {
        running: false, progress: 12, total: 12, result: null, tierMode: "ladder", locale: "en",
        onRerun: () => {}, onCancel: () => {}, onClose: () => {},
      }),
    );
    assert.match(panelHtml, /class="dao-popover dao-benchmark-popover"/);
    assert.match(panelHtml, /data-rule="exclude_consumables"/);
    await act(async () => {
      tree = await mountTree(
        createElement(DaoDoBenchmarkPanel, {
          running: false, progress: 12, total: 12, result: null, tierMode: "ladder", locale: "en",
          onRerun: () => {}, onCancel: () => {}, onClose: () => {},
        }),
      );
    });
    const noteEl = tree!.find("dao-benchmark-exclude-note")!;
    assert.equal(noteEl.getAttribute("data-rule"), "exclude_consumables");
    assert.equal((noteEl.textContent ?? "").includes("exclude_consumables"), false, "raw identifier must not leak into player-facing text");

    // 2. Dynamic Tools menu bout count (12 Fights for ladder instead of hardcoded 24)
    await flush(() => tree?.unmount());
    tree = null;
    await act(async () => {
      tree = await mountTree(
        createElement(DaoDoToolbar, {
          activeTab: "dao_do", daoState: DAO_STATE, errorMsg: null, busy: false,
          searchInputRef: { current: null }, kindFilter: "all", elementFilter: "all",
          hasActiveFilter: false, matchCount: 0, masteryMode: false, masteryCount: 1, masteryActiveCount: 0,
          plans: summarizeDaoPlan({ plan: EMPTY_DAO_PLAN, state: DAO_STATE, mainPayload: null, activeWay: null, catalogs: null, areaScales: new Map(), locale: "en" }),
          canRespecSelected: false, payWithPill: false, seedsOpen: false, benchmarkBusy: false, benchmarkTotal: 12,
          onToggleSeeds: () => {}, onRunBenchmark: () => {}, onSwitchTab: () => {}, onSearchChange: () => {},
          onStepMatch: () => {}, onSetKindFilter: () => {}, onSetElementFilter: () => {},
          onToggleMasteryMode: () => {}, onOpenMasteryPopover: () => {}, onSelectStart: () => {},
          onClearPlan: () => {}, onDiscardAllPlans: () => {}, onAllocatePlan: () => {},
          onRespecSelected: () => {}, onTogglePill: () => {},
        }),
      );
    });
    await flush(() => { tree!.click("btn-dao-tools-menu"); });
    assert.match(tree!.find("btn-dao-benchmark")?.textContent ?? "", /Benchmark \(12 Fights\)/);

    // 3. 1080p minimap clearance media query in dao_subviews.css
    const css = readDao("dao_subviews.css");
    assert.match(css, /@media \(min-width: 1500px\) and \(min-height: 900px\)\s*\{\s*\.dao-benchmark-popover\s*\{\s*max-height:\s*calc\(100% - 252px\);/);
  });
});
