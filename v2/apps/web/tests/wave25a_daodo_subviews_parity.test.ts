/**
 * Wave 25a — Đạo Đồ Sub-Views Full v1 UI/UX Parity & Escape-Unwind Verification Suite.
 *
 * Covers:
 * 1. `use_dao_session.ts` Escape unwind order (popover/modal -> pinned card -> planned route -> mastery mode -> close)
 *    and `ui_live_probe.mjs` clean dao_do exit (zero stuck `dao-do-screen` or silent inert mask)
 * 2. Side-Trees interactive SVG DAG canvas (`SideTreeCanvas.tsx`, `side_tree_graph.ts`),
 *    BFS leaf-connectivity guard, multi-step plan queue, live `build_delta`, dormant banner, 2-step refund
 * 3. Rich Đạo Đồ Points Counter & Mastery Badge tooltips (`dao_points_tooltip.ts`, `DaoDoToolbarGroups.tsx`)
 * 4. Mastery Popover staging, `cluster_amp_pct`, `disable_reason`, 2-step LT-vs-pill unallocate
 * 5. Way Glimpse Modal & Cards: FocusCategoryBar, resume/avatar banners, slot-source, quote, Five Facets,
 *    req thresholds, not_run badge, capstones on ALL 3 offer cards from `dao.json`
 * 6. Way Panel: `WayHeaderPlaque`, `WayAdvisorStrip`, switcher cards, route plan, inline refund
 * 7. Benchmark Panel: Typical vs Top-End dual buckets + `exclude_consumables` note
 * 8. Static hygiene across every file in `dao_do/`: <= 550 LOC (hard cap 600), LF, 0 `as any`, 0 raw colors
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

const STUB_EXPORTS: Readonly<Record<string, string>> = {
  "/window_runtime.js":
    "export const getWindowL10n = () => undefined; export const useWindowLocale = () => 'en'; export const closeActiveFullScreen = () => {};",
  "/use_world_session.js":
    "export const borrowSharedClient = (c) => c; export const ensureSharedGameDataLoaded = async () => undefined; export const ensureSharedWorldLoaded = async () => undefined; export const notifySharedRevision = () => undefined; export const waitForSharedClient = async () => null;",
  "/InlineSymbol.js": "export const InlineSymbol = () => null;",
  "/escape_guard.js": "export const useFullScreenEscUnwind = () => {};",
  "/UncontrolledTextInput.js": "export const UncontrolledTextInput = () => null;",
  "/modal_focus.js": "export const useModalFocusTrap = () => {};",
};

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    for (const suffix of Object.keys(STUB_EXPORTS)) {
      if (specifier.endsWith(suffix)) {
        return { url: `ttd-w25a-stub:${suffix}`, shortCircuit: true };
      }
    }
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.resolve(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.resolve(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("ttd-w25a-stub:")) {
      const key = url.slice("ttd-w25a-stub:".length);
      return { format: "module", shortCircuit: true, source: STUB_EXPORTS[key] ?? "" };
    }
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const raw = fs.readFileSync(fileURLToPath(url), "utf8");
      const out = ts.transpileModule(raw, {
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", shortCircuit: true, source: out.outputText };
    }
    return nextLoad(url, context);
  },
});

import type { DaoDoView, DaoSideTreeDto, DaoWayGraphView, DaoWayOfferDto } from "@ttd/bridge-types";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const DAO_DIR = path.resolve(HERE, "../src/ui/windows/dao_do");
const readDao = (name: string): string => fs.readFileSync(path.join(DAO_DIR, name), "utf8");

const {
  formatMasteryCurve,
  formatWayReqMet,
  parseMasteryExtras,
  parseNotRunEffects,
  parseSideTreeRespecCosts,
  parseWayExtras,
  resolveSlotSourceBadge,
} = await import("../src/ui/windows/dao_do/dao_catalog_extras.js");
const {
  buildDecoratedSideNodeModLines,
  buildNodePolygonPoints,
  canPlanSideTreeNode,
  computeSideTreeLayout,
  computeSideTreePlanDeltaLines,
  evaluateSideTreeUnallocate,
  findSideTreeNeighbor,
} = await import("../src/ui/windows/dao_do/side_tree_graph.js");
const {
  buildApplyTooltipContent,
  buildMasteryBadgeTooltipContent,
  buildPointsTooltipContent,
  buildStartPreviewTooltipContent,
  computeBtSoftKnee,
} = await import("../src/ui/windows/dao_do/dao_points_tooltip.js");
const { SideTreePanel } = await import("../src/ui/windows/dao_do/SideTreePanel.js");
const { WayGlimpseCard } = await import("../src/ui/windows/dao_do/WayGlimpseCard.js");
const { WayHeaderPlaque, WayAdvisorStrip } = await import("../src/ui/windows/dao_do/WayHeaderPlaque.js");
const { DaoDoBenchmarkPanel } = await import("../src/ui/windows/dao_do/DaoDoSeedsBenchmarkPanel.js");

const sampleSideTree: DaoSideTreeDto = {
  tree_id: "tech:hoa_quyet",
  kind: "technique",
  template_id: "tech_hoa",
  title: "Blaze Meridian",
  points_spent: 2,
  free_spent: 1,
  free_remaining: 0,
  free_available: 1,
  nodes: [
    { id: "root", name: "Ignition Root", kind: "root", x: 0.5, y: 0.85, rank: 1, max_rank: 1, parents: [], desc: "+3% Attack" },
    { id: "n1", name: "Cinder Vein", kind: "minor", x: 0.3, y: 0.5, rank: 1, max_rank: 3, parents: ["root"], desc: "+4% Fire Attack" },
    { id: "n2", name: "Solar Core", kind: "notable", x: 0.7, y: 0.5, rank: 0, max_rank: 2, parents: ["root"], desc: "+6% Crit Chance" },
    { id: "cap", name: "Phoenix Zenith", kind: "keystone", x: 0.5, y: 0.15, rank: 0, max_rank: 1, parents: ["n1", "n2"], desc: "+15% Burn Damage" },
  ],
};

const sampleDaoState: DaoDoView = {
  person_id: "p1",
  is_player: true,
  start_id: 36,
  open_nodes: [36, 37],
  chaos_gate_open: false,
  budget: { total: 20, open: 2, side: 2, way: 1, unspent: 15 },
  masteries: [{ cluster_id: 3, group_id: "fire_offense", active_mastery_id: "fire_cluster_amp", open_nodes_in_cluster: 2 }],
  side_trees: [sampleSideTree],
  unlocked_ways: [{ way_id: "am", name: "Ám Đạo", category: "arts", accent: "", open_nodes: [0, 1], node_count: 149 }],
  glimpse_offers: [],
  has_pending_glimpse: false,
  pending_glimpse_way_id: null,
  pending_glimpse_rerolls_used: 0,
  build_deltas: [{ stat: "attack_pct", delta: 6 }],
  topology_loaded: true,
  capabilities: [1],
};

describe("W25a: Real JSON catalog extras parsing", () => {
  it("parses dao.json quotes, facets, req, capstones, masteries, side-tree costs & combat_effects not_run", () => {
    const combatRaw = fs.readFileSync(path.join(REPO_ROOT, "assets/data/combat_effects.json"), "utf8");
    const notRun = parseNotRunEffects(combatRaw);
    assert.ok(notRun.size > 0, "expected at least one not_run effect in combat_effects.json");

    const daoRaw = fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao.json"), "utf8");
    const wayExtras = parseWayExtras(daoRaw, notRun);
    const am = wayExtras.get("am");
    assert.ok(am !== undefined);
    assert.ok(am.daoQuote.length > 0);
    assert.equal(am.facets.length, 5);
    assert.ok(am.capstones.length >= 2, `expected capstones parsed from am nodes_pack, got ${am.capstones.length}`);
    assert.ok(am.themeStats.length >= 3);

    const bang = wayExtras.get("bang");
    assert.ok(bang !== undefined);
    assert.match(formatWayReqMet(bang.req, "en"), /≥ 30/);

    const masteriesRaw = fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao_do_masteries.json"), "utf8");
    const mMeta = parseMasteryExtras(masteriesRaw);
    assert.equal(formatMasteryCurve(mMeta.budgetByRealm), "0 / 1 / 2 / 4 / 8");
    assert.equal(mMeta.allowReallocate, true);
    assert.ok(mMeta.reallocateCostLtByRealm.length >= 5);
    assert.ok(mMeta.groupNameById.get("fire_offense")?.includes("Fire"));

    const stRaw = fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao_do_side_trees.json"), "utf8");
    const stMeta = parseSideTreeRespecCosts(stRaw);
    assert.ok(stMeta.respecCostLtByRealm.length >= 5);

    assert.equal(resolveSlotSourceBadge("sect_signature", "en").label, "Sect Signature");
    assert.equal(resolveSlotSourceBadge("build_affinity", "en").label, "Live Build Match");
  });
});

describe("W25a: Side-Trees SVG DAG layout, BFS guard, plan queue & render", () => {
  it("computes real parent->child edge statuses, polygons, Arrow navigation & BFS leaf-connectivity guard", () => {
    const layout = computeSideTreeLayout(sampleSideTree.nodes, 860, 420, ["n2"]);
    assert.equal(layout.nodes.length, 4);
    assert.equal(layout.edges.length, 4);
    const rootToN1 = layout.edges.find((e) => e.fromId === "root" && e.toId === "n1");
    const rootToN2 = layout.edges.find((e) => e.fromId === "root" && e.toId === "n2");
    const n2ToCap = layout.edges.find((e) => e.fromId === "n2" && e.toId === "cap");
    assert.equal(rootToN1?.status, "open");
    assert.equal(rootToN2?.status, "planned");
    assert.equal(n2ToCap?.status, "locked");

    assert.equal(buildNodePolygonPoints("root", 100, 100, 20).split(" ").length, 4);
    assert.equal(buildNodePolygonPoints("notable", 100, 100, 20).split(" ").length, 8);
    assert.equal(buildNodePolygonPoints("keystone", 100, 100, 20).split(" ").length, 16);

    assert.equal(findSideTreeNeighbor(layout.nodes, "root", 0, -1), "cap");
    assert.equal(findSideTreeNeighbor(layout.nodes, "n1", 1, 0), "n2");
    assert.equal(canPlanSideTreeNode(sampleSideTree, [], "cap", 5, "en").ok, true); // n1 already allocated
    assert.equal(canPlanSideTreeNode(sampleSideTree, [], "n2", 0, "en").ok, false); // no points left

    // Unallocating root would disconnect allocated child n1!
    const rootCheck = evaluateSideTreeUnallocate(sampleSideTree, "root", 120);
    assert.equal(rootCheck.ok, false);
    assert.equal(rootCheck.reasonCode, "would_disconnect");
    assert.equal(rootCheck.disconnectedCount, 1);

    // Leaf node n1 can be safely unallocated and refunds shared pool.
    const n1Check = evaluateSideTreeUnallocate(sampleSideTree, "n1", 120);
    assert.equal(n1Check.ok, true);
    assert.equal(n1Check.refundsShared, true);
    assert.equal(n1Check.costLt, 120);

    const mods = buildDecoratedSideNodeModLines("+4% Fire Attack", 2, "en");
    assert.match(mods.perRank[0] ?? "", /\+4% Fire Attack \/ rank/);
    assert.match(mods.active[0] ?? "", /\+8% Fire Attack/);
    assert.ok(computeSideTreePlanDeltaLines(sampleSideTree, ["n2"]).length === 1);
  });

  it("renders interactive SVG DAG canvas, disconnect guard, mod breakdown & queue controls", () => {
    const html = renderToStaticMarkup(
      React.createElement(SideTreePanel, {
        state: sampleDaoState,
        catalog: [],
        respecCostsByRealm: [20, 120, 800, 5000, 30000],
        payWithPill: false,
        busy: false,
        onApply: () => {},
        onUnallocate: () => {},
        onTogglePill: () => {},
      }),
    );
    assert.match(html, /data-testid="sidetree-dag-canvas"/);
    assert.match(html, /data-edge-status="open"/);
    assert.match(html, /data-testid="sidetree-disconnect-guard"/);
    assert.match(html, /data-testid="sidetree-mod-per-rank"/);
    assert.match(html, /data-testid="sidetree-mod-active"/);
    assert.match(html, /data-testid="btn-sidetree-plan-add"/);
  });
});

describe("W25a: Points tooltip, Mastery tooltip, Start 9-pt preview, Way cards, WayHeader & Benchmark", () => {
  it("builds rich points, mastery, start 9-pt preview & apply tooltips", () => {
    const catalogs = {
      nodeMetaById: new Map([[36, { statKeys: ["attack_pct"], mods: [{ stat: "breakthrough_chance", value: 4 }], desc: "", effect: null, closes: null, cap: null }]]),
      capabilitiesById: new Map([[1, { name: "Twin Arms", desc: "Paired artifacts gain +15% attack." }]]),
      masteryGroupById: new Map([["fire_offense", { id: "fire_offense", name: "Fire Mastery", options: [{ id: "fire_cluster_amp", name: "Blazing Confluence", desc: "", effect: "" }] }]]),
      extras: {
        wayExtrasById: new Map(),
        masteryMeta: { budgetByRealm: [0, 1, 2, 4, 8], allowReallocate: true, reallocateCostLtByRealm: [0, 500], groupNameById: new Map([["fire_offense", "Fire Mastery"]]) },
        sideTreeMeta: { respecCostLtByRealm: [20, 120] },
        notRunEffects: new Set(),
      },
    } as never;

    assert.ok(computeBtSoftKnee(4) > 3 && computeBtSoftKnee(4) < 4);
    const ptsTip = buildPointsTooltipContent(sampleDaoState, catalogs, "dao_do", 2, ["+5% Attack"], "en");
    assert.match(ptsTip.lines.join("\n"), /Shared pool:/);
    assert.match(ptsTip.lines.join("\n"), /Next sources:/);
    assert.match(ptsTip.lines.join("\n"), /Breakthrough curve:/);
    assert.match(ptsTip.lines.join("\n"), /Twin Arms/);

    const mastTip = buildMasteryBadgeTooltipContent(sampleDaoState, catalogs, 4, 1, 1, "en");
    assert.match(mastTip.fact, /2\/4 left \(1 staged/);
    assert.match(mastTip.lines.join("\n"), /0 \/ 1 \/ 2 \/ 4 \/ 8/);
    assert.match(mastTip.lines.join("\n"), /Blazing Confluence/);

    const startTip = buildStartPreviewTooltipContent(
      36,
      "Fire Start",
      "hoa",
      {
        baseline: "t", map_sha256: "s", node_count: 2, edge_count: 1,
        node_ids: [36, 37], node_x: [0, 1], node_y: [0, 1],
        node_kinds: ["start", "notable"], node_areas: ["el:hoa", "el:hoa"],
        node_clusters: [0, 5], node_flags: [0, 0], node_names: ["Fire Start", "Ember Gate"],
        edge_from: [36], edge_to: [37], cluster_ids: [5], cluster_cx: [1], cluster_cy: [1],
        cluster_radii: [5], cluster_is_keystone: [false], non_keystone_cluster_count: 1, keystone_cluster_count: 0,
      },
      catalogs,
      "en",
    );
    assert.match(startTip.lines.join("\n"), /Within 9 pts: 1 marks across 1 clusters/);
    assert.match(startTip.lines.join("\n"), /Ember Gate/);

    const applyTip = buildApplyTooltipContent(3, "side_trees", "+6% Attack", ["+1 Cinder Vein"], "en");
    assert.equal(applyTip.fact, "3 queued");
  });

  it("renders capstones on ALL offer cards even when activeWay is null, plus WayHeaderPlaque & Dual Benchmark buckets", () => {
    const offer: DaoWayOfferDto = {
      slot_index: 1,
      way_id: "am",
      name: "Ám Đạo",
      category: "arts",
      source: "sect_signature",
      summary: "Night strikes.",
    };
    const cardHtml = renderToStaticMarkup(
      React.createElement(WayGlimpseCard, {
        offer,
        catalogMeta: { id: "am", name: "Ám Đạo", title: "Dạ Hành", category: "arts", summary: "Night strikes.", nodeCount: 149, edgeCount: 180 },
        wayExtra: {
          gloss: "Darkness",
          daoQuote: "Night waits patiently.",
          accent: "",
          themeStats: ["attack_pct", "crit_chance_pct", "evade_pct"],
          facets: [{ id: "f1", name: "Bóng Tối", gloss: "Darkness" }],
          req: { elements: { hoa: 30 } },
          capstones: [{ name: "Eternal Night", effect: "opening_burst", tier: "K", closes: "40% less early", rivals: ["am:145"], notRun: true }],
          hasNotRunCapstone: true,
        },
        activeWay: null, // Intentionally NOT loaded!
        isSelected: false,
        busy: false,
        locale: "en",
        l10n: undefined as never,
        onSelect: () => {},
        onInspect: () => {},
      }),
    );
    assert.match(cardHtml, /data-testid="glimpse-slot-source-1"/);
    assert.match(cardHtml, /Sect Signature/);
    assert.match(cardHtml, /Night waits patiently\./);
    assert.match(cardHtml, /data-testid="glimpse-facets-1"/);
    assert.match(cardHtml, /data-testid="glimpse-req-1"/);
    assert.match(cardHtml, /data-testid="glimpse-capstones-1"/);
    assert.match(cardHtml, /Eternal Night/);
    assert.match(cardHtml, /data-testid="glimpse-not-run-1"/);

    const wayView: DaoWayGraphView = {
      way_id: "am", name: "Ám Đạo", title: "Dạ Hành", category: "arts", summary: "s",
      accent: "", start_id: 0, nodes: [], edges: [], open_nodes: [0, 1],
    };
    const headerHtml = renderToStaticMarkup(
      React.createElement(WayHeaderPlaque, {
        activeWay: wayView, catalogMeta: undefined,
        extra: { gloss: "Night Walker", daoQuote: "Quiet blade.", accent: "", themeStats: ["attack_pct", "evade_pct"], facets: [], req: {}, capstones: [], hasNotRunCapstone: false },
        unlocked: true, isAvatar: true, plannedCount: 2, locale: "en", l10n: undefined as never,
      }),
    );
    assert.match(headerHtml, /data-testid="way-header-plaque"/);
    assert.match(headerHtml, /data-testid="way-avatar-badge"/);
    assert.match(headerHtml, /Quiet blade\./);
    assert.match(headerHtml, /data-testid="btn-way-capstones-tip"/);

    const advisorHtml = renderToStaticMarkup(
      React.createElement(WayAdvisorStrip, {
        hasPendingGlimpse: false, unlocked: true, unspentPoints: 5, openCount: 2, locale: "en", l10n: undefined as never,
      }),
    );
    assert.match(advisorHtml, /data-testid="way-advisor-strip"/);

    const benchHtml = renderToStaticMarkup(
      React.createElement(DaoDoBenchmarkPanel, {
        running: false, progress: 24, total: 24, locale: "en",
        result: {
          ok: true, samples: 24, failedBouts: 0, errorMessage: null,
          overall: { samples: 24, wins: 12, draws: 4, flights: 0, losses: 8, winPct: 50, drawPct: 16.7, flightPct: 0, scorePct: 58.3, ciHalfPct: 18, medianSec: 12, oomPct: 0 },
          typical: { samples: 12, wins: 8, draws: 2, flights: 0, losses: 2, winPct: 66.7, drawPct: 16.7, flightPct: 0, scorePct: 75, ciHalfPct: 20, medianSec: 10, oomPct: 0 },
          topEnd: { samples: 12, wins: 4, draws: 2, flights: 0, losses: 6, winPct: 33.3, drawPct: 16.7, flightPct: 0, scorePct: 41.7, ciHalfPct: 22, medianSec: 14, oomPct: 8.3 },
        },
        onRerun: () => {}, onCancel: () => {}, onClose: () => {},
      }),
    );
    assert.match(benchHtml, /data-testid="dao-benchmark-bucket-typical"/);
    assert.match(benchHtml, /data-testid="dao-benchmark-bucket-top_end"/);
    assert.match(benchHtml, /exclude_consumables/);
  });

  it("unwinds Escape cleanly in use_dao_session & ui_live_probe and satisfies all hygiene caps", () => {
    const sessSrc = readDao("use_dao_session.ts");
    assert.ok(sessSrc.includes("if (masteryPopoverCluster !== null)"));
    assert.ok(sessSrc.includes("if (cardPinned && onUnpinCard !== undefined)"));
    assert.ok(sessSrc.includes("if (plannedRouteCount > 0 && onClearPlan !== undefined)"));

    const probeSrc = fs.readFileSync(path.join(REPO_ROOT, "v2/tools/qa/ui_live_probe.mjs"), "utf8");
    assert.match(probeSrc, /entry\?\.probe\?\.type === "dao_do"/);
    assert.match(probeSrc, /btn-dao-clear-plan/);
    assert.match(probeSrc, /btn-dao-back-map/);
    assert.equal(probeSrc.includes("removeAttribute(\"inert\")"), false, "probe must never silently strip inert");

    for (const file of fs.readdirSync(DAO_DIR)) {
      if (!file.endsWith(".ts") && !file.endsWith(".tsx") && !file.endsWith(".css")) continue;
      const raw = readDao(file);
      assert.equal(raw.includes("\r"), false, `${file} contains CR byte`);
      const loc = raw.split("\n").length;
      assert.ok(loc <= 600, `${file} LOC=${loc} exceeds hard cap 600`);
      assert.doesNotMatch(raw, /\bas any\b/, `${file} contains 'as any'`);
      assert.doesNotMatch(raw, /\b(?:rgb|rgba|hsl|hsla)\s*\(/, `${file} contains raw rgb/hsl literal`);
      assert.doesNotMatch(raw, /#[0-9a-fA-F]{3,8}\b/, `${file} contains raw hex literal`);
    }
  });
});
