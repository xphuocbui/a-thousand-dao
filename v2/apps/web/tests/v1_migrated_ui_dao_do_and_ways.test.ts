/**
 * Wave 15 Stage S2c (`U13`) — v1->v2 Frontend UI Contract Migration:
 * Đạo Đồ Planning, Search/Filters, Cluster Mastery Popover, Side Trees & 301-Way Graph Contracts.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `unit/ui/ui_dao_do_test.gd`
 * - `unit/ui/ui_dao_do_mastery_test.gd`
 * - `unit/ui/side_tree_view_test.gd`
 * - `integration/ui/ui_the_way_test.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type {
  CommandEnvelope,
  DaoDoTopologyView,
  DaoDoView,
  DaoWayGraphView,
  FightPlaybackView,
  Reply,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../src/client/port_protocol.js";
import type { DaoUiCatalogs } from "../src/ui/windows/dao_do/dao_data_client.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      if (specifier.endsWith("/hud/use_world_session.js")) {
        return { url: "ttd-stub:use_world_session", shortCircuit: true };
      }
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url === "ttd-stub:use_world_session") {
      return {
        format: "module",
        shortCircuit: true,
        source: [
          "export const borrowSharedClient = (c) => c;",
          "export const ensureSharedGameDataLoaded = async () => undefined;",
          "export const ensureSharedWorldLoaded = async () => undefined;",
          "export const notifySharedRevision = () => undefined;",
          "export const waitForSharedClient = async () => null;",
        ].join("\n"),
      };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");
const assertAssetExists = (url: string): void => {
  assert.ok(url.startsWith("/assets/"), `expected /assets/ URL, got ${url}`);
  const disk = path.join(REPO_ROOT, url.slice(1));
  assert.ok(fs.existsSync(disk), `missing asset on disk for ${url}: ${disk}`);
};

const {
  SpatialGridPicker,
  buildCsrAdjacency,
  computeFrontierMask,
  computeShortestPath,
} = await import("../src/render/dao_do/grid_picker.js");
const {
  buildMainGraphPayload,
  buildWayGraphPayload,
  parseEdgeStyles,
} = await import("../src/render/dao_do/way_graph.js");
const {
  NODE_FLAG_GATED,
  NODE_FLAG_HAS_CAP,
} = await import("../src/render/dao_do/types.js");
const {
  DAO_ELEMENT_FILTERS,
  buildDaoNodeTooltip,
  buildWayNodeTooltip,
  computeFilteredMatches,
  formatDaoStatKey,
} = await import("../src/ui/windows/dao_do/dao_filters.js");
const {
  classifyBenchmarkWinCode,
  computeDaoReadOnly,
  createAsyncSubmitGate,
  resolvePendingGlimpseOffers,
  runLiveDaoBenchmark,
} = await import("../src/ui/windows/dao_do/dao_logic.js");
const {
  isGlimpseWaitingError,
  readPendingGlimpse,
  readPendingGlimpseWayId,
  resolveGlimpsedWayId,
  resolveInitialWayId,
  resolveWayUnlockStartId,
} = await import("../src/ui/windows/dao_do/dao_screen_helpers.js");

function makeSampleTopology(): DaoDoTopologyView {
  // Graph: 10 (start) - 20 (hoa road) - 30 (hoa notable, cluster 7) - 40 (hoa keystone, cap)
  //        10 (start) - 50 (chaos gated) - 40 (shortcut when chaos gate open)
  //        60 (disconnected island)
  return {
    baseline: "v5_test",
    map_sha256: "test_sha256",
    node_count: 6,
    edge_count: 5,
    node_ids: [10, 20, 30, 40, 50, 60],
    node_x: [0, 5, 10, 15, 7, 40],
    node_y: [0, 0, 0, 0, 5, 40],
    node_kinds: ["start", "road", "notable", "keystone", "small", "small"],
    node_areas: ["hoa", "hoa", "hoa", "hoa", "chaos", "kim"],
    node_clusters: [0, 7, 7, 0, 0, 0],
    node_flags: [0, 0, 0, NODE_FLAG_HAS_CAP, NODE_FLAG_GATED, 0],
    node_names: [
      "Hỏa Nguyên Khởi",
      "Liệt Hỏa Lộ",
      "Phần Thiên Ấn",
      "Chân Hỏa Đạo Quả",
      "Hỗn Độn Môn",
      "Cô Tinh Kim",
    ],
    edge_from: [10, 20, 30, 10, 50],
    edge_to: [20, 30, 40, 50, 40],
    cluster_ids: [7],
    cluster_cx: [8],
    cluster_cy: [0],
    cluster_radii: [12],
    cluster_is_keystone: [false],
    non_keystone_cluster_count: 1,
    keystone_cluster_count: 0,
  };
}

function makeSampleCatalogs(): DaoUiCatalogs {
  return {
    edgeStyles: { colors: new Map(), arcs: new Map() },
    iconsCatalog: {
      sheets: [],
      holeByFrame: {},
      atlas: new Map(),
      nodes: new Map(),
      keystones: [],
      effects: [],
      caps: [],
      notables: [],
      statc: [],
    },
    haloCatalog: {
      awakeningPulseUrl: null,
      byNodeId: new Map(),
      byMasteryGroup: new Map(),
      byBorderArea: new Map(),
      notableByStatFamily: new Map(),
      byAreaFallback: new Map(),
    },
    masteryGroups: [],
    masteryGroupById: new Map(),
    ways: [
      { id: "kiem_dao", name: "Kiếm Đạo", title: "Way of the Sword", category: "arms", summary: "Blade supremacy.", nodeCount: 151, edgeCount: 180 },
      { id: "dan_dao", name: "Đan Đạo", title: "Way of Alchemy", category: "craft", summary: "Elixir mastery.", nodeCount: 90, edgeCount: 100 },
    ],
    sideTrees: [],
    nodeMetaById: new Map([
      [
        30,
        {
          statKeys: ["crit_chance_pct", "attack_pct"],
          mods: [
            { stat: "crit_chance_pct", value: 12 },
            { stat: "attack_pct", value: 8 },
          ],
          desc: "crit_chance_pct: +12 · attack_pct: +8",
          effect: "blazing_edge",
          closes: "Reduces water resist by 5%",
          cap: null,
        },
      ],
      [
        40,
        {
          statKeys: ["khi_huyet_pct"],
          mods: [{ stat: "khi_huyet_pct", value: 20 }],
          desc: "khi_huyet_pct: +20",
          effect: null,
          closes: null,
          cap: 23,
        },
      ],
    ]),
    capabilitiesById: new Map([[23, { name: "Thiêu Thọ Đột Phá", desc: "Burn lifespan on failure." }]]),
  };
}

function okReply(payload: unknown): Reply {
  return {
    ok: true,
    revision: 1,
    simHash: "0",
    rngState: "0",
    payloadJson: JSON.stringify(payload),
  };
}

function makeMockClient(handler: (reqJson: string) => Reply): PortGameClient {
  return {
    transport: "wasm-worker",
    isDisposed: false,
    post: async (env: CommandEnvelope) => handler(env.payloadJson ?? ""),
    step: async () => ({
      ok: true,
      revision: 1,
      season: 1,
      simHash: "0",
      rngState: "0",
      done: false,
      elapsedMs: 1,
    }),
    cancel: async () => ({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0 }),
    dispose: async () => undefined,
  };
}

describe("U13 Đạo Đồ graph, shortest-path planning, frontier & spatial picking", () => {
  it("computes CSR adjacency, shortest-path planning, chaos-gate detours, and frontier masks", () => {
    const topo = makeSampleTopology();
    const edgeStyles = parseEdgeStyles({
      colors: { "10:20": "dcc8a0" },
      arcs: { "20:30": [7.5, 5.0] },
    });
    assert.deepEqual(edgeStyles.colors.get("10:20"), [220, 200, 160]);
    const payload = buildMainGraphPayload(topo, edgeStyles);
    assert.equal(payload.nodeCount, 6);
    assert.equal(payload.edgeCount, 5);

    const csr = buildCsrAdjacency(3, new Int32Array([0, 1]), new Int32Array([1, 2]));
    assert.equal(csr.adjOff[3], 4);

    // Without chaos gate, shortest path 10 -> 40 goes 20 -> 30 -> 40 (3 steps), skipping gated node 50.
    const open = new Set<number>([10]);
    assert.deepEqual(computeShortestPath(payload, open, 40, false), [20, 30, 40]);
    // With chaos gate open, shortest path 10 -> 40 takes 50 -> 40 (2 steps).
    assert.deepEqual(computeShortestPath(payload, open, 40, true), [50, 40]);
    // Already open or unreachable nodes return [].
    assert.deepEqual(computeShortestPath(payload, open, 10, true), []);
    assert.deepEqual(computeShortestPath(payload, open, 60, true), []);
    assert.deepEqual(computeShortestPath(payload, open, 50, false), []);

    const maskClosed = computeFrontierMask(payload, open, new Set<number>(), false);
    assert.equal(maskClosed[payload.denseByRaw.get(20) ?? -1], 1);
    assert.equal(maskClosed[payload.denseByRaw.get(50) ?? -1], 0, "gated neighbor excluded when chaos gate closed");
    const maskOpen = computeFrontierMask(payload, open, new Set<number>(), true);
    assert.equal(maskOpen[payload.denseByRaw.get(50) ?? -1], 1, "gated neighbor included when chaos gate open");

    const picker = new SpatialGridPicker();
    picker.rebuild(payload);
    const startIdx = payload.denseByRaw.get(10) ?? 0;
    const hitStart = picker.pick(payload.posX[startIdx] ?? 0, payload.posY[startIdx] ?? 0, 20);
    assert.equal(hitStart.nodeRawId, 10);
    // Low zoom scale exercises exact linear fallback without clipping.
    const hitLowZoom = picker.pick(payload.posX[startIdx] ?? 0, payload.posY[startIdx] ?? 0, 0.25);
    assert.equal(hitLowZoom.nodeRawId, 10);
    picker.clear();
    assert.equal(picker.pick(0, 0, 20).nodeRawId, null);
  });

  it("builds 301-Way GraphScenePayload preserving startDenseIndex and edges", () => {
    const wayView: DaoWayGraphView = {
      way_id: "kiem_dao",
      name: "Kiếm Đạo",
      title: "Way of the Sword",
      category: "arms",
      element: "metal",
      accent: "rgb(200, 170, 90)",
      summary: "Sword path.",
      start_id: 102,
      open_nodes: [102],
      nodes: [
        { id: 101, x: -5, y: 0, kind: "s", label: "Sword Spark", mod_summaries: ["attack_pct: +5"], effect: null, open: false },
        { id: 102, x: 0, y: 0, kind: "start", label: "Sword Origin", mod_summaries: [], effect: null, open: true },
        { id: 103, x: 5, y: 0, kind: "capstone", label: "Heavenly Edge", mod_summaries: ["crit_damage_pct: +30"], effect: "sword_intent", open: false },
      ],
      edges: [
        { from: 102, to: 101 },
        { from: 102, to: 103 },
      ],
    };
    const wayPayload = buildWayGraphPayload(wayView);
    assert.equal(wayPayload.mode, "way");
    assert.equal(wayPayload.startDenseIndex, 1);
    assert.equal(wayPayload.edgeCount, 2);
    assert.deepEqual(computeShortestPath(wayPayload, new Set([102]), 103, false), [103]);
  });
});

describe("U13 Đạo Đồ search, filters, stat labels & tooltips", () => {
  it("filters by kind, land, chaos-gate, and Vietnamese/EN/ZH diacritic-folded stat aliases", () => {
    assert.equal(DAO_ELEMENT_FILTERS.length, 11);
    assert.ok(DAO_ELEMENT_FILTERS.every((e) => e.label.length > 0 && !e.label.includes("_")));

    const payload = buildMainGraphPayload(makeSampleTopology());
    const catalogs = makeSampleCatalogs();

    // Unfiltered returns null matchIds (no highlight dimming).
    const idle = computeFilteredMatches(payload, catalogs, "", "all", "all");
    assert.equal(idle.matchIds, null);
    assert.deepEqual(idle.orderedMatches, []);

    assert.deepEqual(computeFilteredMatches(payload, catalogs, "", "notable", "all").orderedMatches, [30]);
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "", "keystone", "all").orderedMatches, [40]);
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "", "mastery", "all").orderedMatches, [30]);
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "", "capability", "all").orderedMatches, [40]);
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "", "all", "chaos").orderedMatches, [50]);

    // Vietnamese diacritic-folded search matches node name & stat aliases (`bao kich` -> crit_chance_pct).
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "phan thien", "all", "all").orderedMatches, [30]);
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "bao kich", "all", "all").orderedMatches, [30]);
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "暴击", "all", "all").orderedMatches, [30]);
    assert.deepEqual(computeFilteredMatches(payload, catalogs, "vitality", "all", "all").orderedMatches, [40]);
  });

  it("localizes canonical stat keys and formats Dao & Way node tooltips cleanly without synthetic enum breakdowns", () => {
    assert.equal(formatDaoStatKey("crit_chance_pct", "en"), "Crit Chance %");
    assert.equal(formatDaoStatKey("crit_chance_pct", "vi"), "Bạo Kích %");
    assert.equal(formatDaoStatKey("crit_chance_pct", "zh_CN"), "暴击率%");
    assert.equal(formatDaoStatKey("custom_blade_pct", "en"), "Custom Blade %");

    const payload = buildMainGraphPayload(makeSampleTopology());
    const catalogs = makeSampleCatalogs();

    const tipNotable = buildDaoNodeTooltip(payload, catalogs, 30, false, true, 2, "en");
    assert.ok(tipNotable !== null);
    assert.ok(tipNotable.body_markup.includes("+12% Crit Chance"));
    assert.ok(tipNotable.body_markup.includes("[[blazing_edge|Blazing Edge]]"));
    assert.ok(tipNotable.body_markup.includes("Trade-off:"));
    assert.equal(tipNotable.breakdown, null);

    const tipCap = buildDaoNodeTooltip(payload, catalogs, 40, true, false, 3, "vi");
    assert.ok(tipCap !== null);
    assert.ok(tipCap.body_markup.includes("Thiêu Thọ Đột Phá"));
    assert.equal(tipCap.breakdown, null);

    const tipGateClosed = buildDaoNodeTooltip(payload, catalogs, 50, false, false, 1, "vi", false);
    assert.ok(tipGateClosed !== null && tipGateClosed.body_markup.includes("Khóa Hỗn Độn"));
    const tipGateOpen = buildDaoNodeTooltip(payload, catalogs, 50, false, false, 1, "vi", true);
    assert.ok(tipGateOpen !== null && !tipGateOpen.body_markup.includes("Khóa Hỗn Độn"));

    const wayTip = buildWayNodeTooltip(
      "Kiếm Đạo",
      { id: 103, x: 0, y: 0, kind: "capstone", label: "", mod_summaries: ["Attack +15%"], effect: "sword_intent", open: true },
      "vi",
    );
    assert.equal(wayTip.title, "Đỉnh Cao");
    assert.ok(wayTip.subtitle?.includes("Đỉnh Cao"));
    assert.ok(wayTip.body_markup.includes("Hiệu ứng:"));
    assert.equal(wayTip.breakdown, null);
  });
});

describe("U13 Đạo Đồ read-only guard, async gate, glimpse & benchmark contracts", () => {
  it("enforces fail-closed read-only guard and serializes async submits", async () => {
    assert.equal(computeDaoReadOnly(true, null, { is_player: true }, "p1"), true);
    assert.equal(computeDaoReadOnly(false, null, { is_player: false }, "p1"), true);
    assert.equal(computeDaoReadOnly(false, null, { is_player: true }, "p1"), false);
    assert.equal(computeDaoReadOnly(false, "p2", { is_player: true, person_id: "p1" }, "p1"), true, "stale state locks");
    assert.equal(computeDaoReadOnly(false, "p2", { is_player: false, person_id: "p2" }, "p1"), true);
    assert.equal(computeDaoReadOnly(false, "p1", { is_player: true, person_id: "p1" }, "p1"), false);
    assert.equal(computeDaoReadOnly(false, "p2", null, "p1"), true);
    assert.equal(computeDaoReadOnly(false, "p2", null, null), true);

    const gate = createAsyncSubmitGate();
    assert.equal(gate.isBusy(), false);
    let releaseFirst: () => void = () => undefined;
    const first = gate.run(
      () =>
        new Promise<string>((resolve) => {
          releaseFirst = () => resolve("ok");
        }),
    );
    assert.equal(gate.isBusy(), true);
    const dropped = await gate.run(async () => "second");
    assert.equal(dropped, undefined, "concurrent second submit is dropped");
    releaseFirst();
    assert.equal(await first, "ok");
    assert.equal(gate.isBusy(), false);

    await assert.rejects(() => gate.run(async () => { throw new Error("boom"); }), /boom/);
    assert.equal(gate.isBusy(), false, "gate releases after rejection");
  });

  it("resolves pending glimpse offers, initial/glimpsed way IDs, and unlock start_id", async () => {
    const catalogs = makeSampleCatalogs();
    const synth = resolvePendingGlimpseOffers(
      { glimpse_offers: [], has_pending_glimpse: true, pending_glimpse_way_id: "kiem_dao" },
      catalogs.ways,
    );
    assert.equal(synth.length, 1);
    assert.equal(synth[0]?.way_id, "kiem_dao");
    assert.equal(synth[0]?.name, "Kiếm Đạo");
    assert.equal(synth[0]?.source, "story_event");

    assert.equal(readPendingGlimpse(null), false);
    const baseDaoState: DaoDoView = {
      person_id: "p1",
      is_player: true,
      start_id: 10,
      open_nodes: [10],
      chaos_gate_open: false,
      budget: { open: 1, side: 0, way: 0, total: 5, unspent: 4 },
      masteries: [],
      side_trees: [],
      unlocked_ways: [],
      glimpse_offers: [],
      has_pending_glimpse: false,
      pending_glimpse_way_id: null,
      pending_glimpse_rerolls_used: 0,
      build_deltas: [],
      topology_loaded: true,
      capabilities: [],
    };
    assert.equal(readPendingGlimpse({ ...baseDaoState, has_pending_glimpse: true }), true);
    assert.equal(readPendingGlimpseWayId({ ...baseDaoState, pending_glimpse_way_id: "  dan_dao " }), "dan_dao");
    assert.equal(isGlimpseWaitingError({ errorCode: "glimpse_waiting" }), true);
    assert.equal(isGlimpseWaitingError(new Error("blocked: glimpse_waiting")), true);
    assert.equal(isGlimpseWaitingError(new Error("other")), false);

    assert.equal(resolveInitialWayId(baseDaoState, catalogs), "kiem_dao");
    assert.equal(
      resolveGlimpsedWayId(
        { kind: "way_glimpse", slot_index: 1 },
        {
          ...baseDaoState,
          glimpse_offers: [{ slot_index: 1, way_id: "dan_dao", name: "Đan Đạo", category: "craft", source: "realm", summary: "" }],
        },
        baseDaoState,
      ),
      "dan_dao",
    );

    const mockClient = makeMockClient(() =>
      okReply({
        kind: "dao_way_graph",
        way_id: "kiem_dao",
        name: "Kiếm Đạo",
        title: "",
        category: "arms",
        element: null,
        accent: "",
        summary: "",
        start_id: 777,
        open_nodes: [],
        nodes: [],
        edges: [],
      }),
    );
    assert.equal((await resolveWayUnlockStartId(mockClient, "kiem_dao", 55, null, null)).startId, 55);
    const fetched = await resolveWayUnlockStartId(mockClient, "kiem_dao", 0, null, null);
    assert.equal(fetched.startId, 777);
    assert.equal(fetched.loadedWay?.way_id, "kiem_dao");
  });

  it("classifies benchmark outcomes and aggregates Wilson 95% CI stats with cancel & error guards", async () => {
    assert.equal(classifyBenchmarkWinCode("A"), "win");
    assert.equal(classifyBenchmarkWinCode("flight"), "flight");
    assert.equal(classifyBenchmarkWinCode("escape"), "flight");
    assert.equal(classifyBenchmarkWinCode("draw"), "draw");
    assert.equal(classifyBenchmarkWinCode("B"), "loss");

    const outcomes = ["A", "flight", "B", "draw"] as const;
    let idx = 0;
    const client = makeMockClient(() => {
      const code = outcomes[idx % outcomes.length] ?? "draw";
      idx += 1;
      const pb: FightPlaybackView & { readonly kind: "fight_playback" } = {
        kind: "fight_playback",
        fight_id: `f_${idx}`,
        seed: "1",
        win_code: code,
        ending: code === "flight" ? 2 : 0,
        duration_ms: 10_000 + idx * 1000,
        side_a: { side: "A", person_id: "p1", name: "A", realm_index: 1, portrait_path: null, element: "hoa", hp_max: 100, qi_max: 100, hp_end: 50, qi_end: 20, dealt: 100, healed: 0, ward_paid: 0, down: false, fled: false },
        side_b: { side: "B", person_id: "p2", name: "B", realm_index: 1, portrait_path: null, element: "kim", hp_max: 100, qi_max: 100, hp_end: 0, qi_end: 0, dealt: 50, healed: 0, ward_paid: 0, down: true, fled: false },
        log_rows: [],
        autopsy: [],
        missed_casts: idx === 1 ? [{ side: "A", art_id: "a1", first_reason: "insufficient_qi", count: 2, first_t_ms: 1500 }] : [],
        vfx_recipe_keys: [],
        sfx_cue_keys: [],
      };
      return okReply(pb);
    });

    const progress: number[] = [];
    const res = await runLiveDaoBenchmark(client, 4, (d) => progress.push(d), () => false, ["npc_1", "npc_2"]);
    assert.equal(res.ok, true);
    assert.deepEqual(progress, [1, 2, 3, 4]);
    assert.equal(res.overall?.wins, 1);
    assert.equal(res.overall?.flights, 1);
    assert.equal(res.overall?.losses, 1);
    assert.equal(res.overall?.draws, 1);
    assert.equal(res.overall?.oomPct, 25);
    assert.ok((res.overall?.ciHalfPct ?? 0) > 0);
  });
});

describe("U13 Shipped Dao data & Mastery/SideTree/Way TSX contracts", () => {
  it("confirms 19 mastery groups, 301 Ways, and all WayGlimpseModal emblem icons on disk", () => {
    const masteries = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao_do_masteries.json"), "utf8"),
    ) as { groups: Record<string, { options: unknown[] }> };
    assert.equal(Object.keys(masteries.groups).length, 19);

    const daoData = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao.json"), "utf8"),
    ) as { ways: unknown[] };
    assert.equal(daoData.ways.length, 301);

    const modalSrc = readWin("dao_do", "WayGlimpseModal.tsx");
    for (const m of modalSrc.matchAll(/\/assets\/[a-zA-Z0-9_./-]+\.(?:png|webp)/g)) {
      assertAssetExists(m[0]);
    }
    assert.ok(modalSrc.includes("if (armedAction !== null) setArmedAction(null);"));
    assert.ok(modalSrc.includes("else onClose();"));
  });

  it("enforces Mastery taken-elsewhere exclusion, SideTree empty/free-rank/bounds, and WayPanel arm-confirm", () => {
    const masterySrc = readWin("dao_do", "MasteryPopover.tsx");
    assert.ok(masterySrc.includes("m.cluster_id !== clusterId && m.active_mastery_id !== null"));
    assert.ok(masterySrc.includes("takenGlobally.add(m.active_mastery_id)"));
    assert.ok(masterySrc.includes("disabled={busy || isCurrent || isTakenOther || clusterLocked}"));
    assert.ok(masterySrc.includes("useFullScreenEscUnwind("));

    const sideSrc = readWin("dao_do", "SideTreePanel.tsx");
    assert.ok(sideSrc.includes("Equip a technique or artifact with a side-tree to allocate ranks."));
    assert.ok(sideSrc.includes("activeTree.free_remaining ?? activeTree.free_available ?? 0"));
    assert.ok(sideSrc.includes("disabled={busy || readOnly || activeNode.rank >= activeNode.max_rank || noPoints}"));
    assert.ok(sideSrc.includes("disabled={busy || readOnly || activeNode.rank <= 0 || !unallocCheck.ok}"));

    const waySrc = readWin("dao_do", "WayPanel.tsx");
    assert.ok(waySrc.includes('armedConfirm === "decline"'));
    assert.ok(waySrc.includes("disabled={busy || readOnly || selectedWayNode.open || !unlockedSet.has(activeWay.way_id) || !canAffordNode}"));
    assert.ok(waySrc.includes("disabled={busy || readOnly || !selectedWayNode.open || selectedWayNode.id === activeWay.start_id}"));
  });
});
