/**
 * T-154 (RC24-087): Dao Do visual hierarchy, mastery halos and hitboxes, minimap framing, and wheel / keyboard
 * ergonomics. Shader-facing numbers are asserted through the constants and buffers the shaders are built from.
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
import type { DaoDoTopologyView } from "@ttd/bridge-types";

/** Modules that need Vite (`import.meta.glob`) or a live worker; the tested code only touches these exports. */
const STUBS: Readonly<Record<string, string>> = {
  "/window_runtime.js": "export const getWindowL10n = () => undefined; export const useWindowLocale = () => 'en';",
  "/use_world_session.js":
    "export const borrowSharedClient = (c) => c; export const ensureSharedGameDataLoaded = async () => undefined; export const ensureSharedWorldLoaded = async () => undefined; export const notifySharedRevision = () => undefined; export const waitForSharedClient = async () => null;",
};

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    const stub = Object.keys(STUBS).find((suffix) => specifier.endsWith(suffix));
    if (stub !== undefined) return { url: `ttd-t154-stub:${stub}`, shortCircuit: true };
    if (specifier.startsWith(".") && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.resolve(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("ttd-t154-stub:")) {
      return { format: "module", shortCircuit: true, source: STUBS[url.slice("ttd-t154-stub:".length)] ?? "" };
    }
    if (!url.startsWith("file:") || !url.endsWith(".tsx")) return nextLoad(url, context);
    const out = ts.transpileModule(fs.readFileSync(fileURLToPath(url), "utf8"), {
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", shortCircuit: true, source: out.outputText };
  },
});

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../..");
const readData = <T>(name: string): T => JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data", name), "utf8")) as T;
const readWeb = (rel: string): string => fs.readFileSync(path.join(repoRoot, "v2/apps/web/src", rel), "utf8");

const { RGBAFormat, UnsignedByteType } = await import("three");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { FRONTIER_TONE, TRUNK_TONE, edgeToneBrightness, motifTone } = await import("../src/render/dao_do/edge_tones.js");
const { calibrateMotifPigment, createEdgeMesh } = await import("../src/render/dao_do/edge_mesh.js");
const { CLUSTER_RING_AT, createHaloMesh } = await import("../src/render/dao_do/halo_mesh.js");
const { clusterVisualRadiusWorld } = await import("../src/render/dao_do/halo_anim_helpers.js");
const {
  GROUP_INDEX_BY_STAT, MASTERY_GROUP_IDS, NEUTRAL_GROUP_INDEX, classifyClusterNodes, collectUnlockedClusterIds,
  parseClusterModEntry,
} = await import("../src/render/dao_do/cluster_domains.js");
const { CB_MASTERY_ACCENTS, EDGE_FLAG_MOTIF, EDGE_FLAG_TRUNK, MASTERY_GROUP_RGB, VISUAL_SPREAD } = await import("../src/render/dao_do/types.js");
const { SpatialGridPicker } = await import("../src/render/dao_do/grid_picker.js");
const { buildMainGraphPayload, parseEdgeStyles } = await import("../src/render/dao_do/way_graph.js");
const { DaoCameraController } = await import("../src/render/dao_do/dao_camera.js");
const { bindDaoCanvasEvents, consumesArrowKeys, normalizeWheelDelta, resolveWheelAction } = await import(
  "../src/render/dao_do/dao_events.js"
);
const { DaoDoMinimap, computeMinimapViewportFrame } = await import("../src/ui/windows/dao_do/DaoDoMinimap.js");
const { useDaoHoverCard } = await import("../src/ui/windows/dao_do/use_dao_hover_card.js");

type Overlay = Parameters<ReturnType<typeof createHaloMesh>["uploadClusters"]>[1];

function makeOverlay(patch: Partial<Overlay> = {}): Overlay {
  return {
    openIds: new Set([10]), startId: 10, plannedIds: new Set(), routeIds: [], matchIds: null, filterActive: false,
    hoverRawId: null, selectedRawId: null, chaosGateOpen: false, activeMasteryClusters: new Set(),
    unlockedMasteryClusters: new Set(), hoveredClusterId: null, reducedMotion: false, colorblind: false,
    masteryMode: false, ...patch,
  };
}

/** Start 10; cluster 5 = marks 20..22 around (20, 0), radius 3; cluster 9 = one keystone; radii as Rust exports them (+24). */
function makeTopology(): DaoDoTopologyView {
  return {
    baseline: "t154", map_sha256: "t154", node_count: 5, edge_count: 4,
    node_ids: [10, 20, 21, 22, 30], node_x: [0, 17, 23, 20, 40], node_y: [0, 0, 0, 2, 0],
    node_kinds: ["start", "small", "notable", "small", "keystone"],
    node_areas: ["el:hoa", "el:hoa", "el:hoa", "el:hoa", "el:hoa"],
    node_clusters: [0, 5, 5, 5, 9], node_flags: [0, 0, 0, 0, 0], node_names: ["S", "a", "b", "c", "K"],
    edge_from: [10, 20, 22, 21], edge_to: [20, 22, 21, 30],
    cluster_ids: [5, 9], cluster_cx: [20, 40], cluster_cy: [0, 0], cluster_radii: [27, 24],
    cluster_is_keystone: [false, true], non_keystone_cluster_count: 1, keystone_cluster_count: 1,
  };
}

interface RawMod { readonly stat: string; readonly w?: number; readonly scope?: readonly string[] }
interface RawNode {
  readonly id: number; readonly x: number; readonly y: number; readonly kind: string; readonly name?: string;
  readonly area: string; readonly cluster?: number; readonly gate?: string; readonly mods?: readonly RawMod[];
}
interface MasteriesDoc {
  readonly groups: Readonly<Record<string, unknown>>;
  readonly classification: {
    readonly stat_groups: Readonly<Record<string, string>>;
    readonly attack_scope_groups: Readonly<Record<string, string>>;
  };
}

/** The shipped map in the columnar layout of Rust `build_dao_do_topology`, which skips cluster 0 (the Chaos centre). */
function shippedTopology(map: { readonly nodes: readonly RawNode[]; readonly edges: readonly (readonly [number, number])[] }): DaoDoTopologyView {
  const { nodes, edges } = map;
  const ids = [...new Set(nodes.map((nd) => nd.cluster ?? 0))].filter((cid) => cid > 0).sort((a, b) => a - b);
  const members = new Map(ids.map((cid) => [cid, [] as RawNode[]]));
  for (const nd of nodes) members.get(nd.cluster ?? 0)?.push(nd);
  const hulls = ids.map((cid) => {
    const list = members.get(cid)!;
    const cx = list.reduce((s, nd) => s + nd.x, 0) / list.length, cy = list.reduce((s, nd) => s + nd.y, 0) / list.length;
    const radius = Math.max(...list.map((nd) => Math.hypot(nd.x - cx, nd.y - cy))) + 24;
    return { cx, cy, radius, keystone: list.every((nd) => nd.kind === "keystone") };
  });
  return {
    baseline: "v5", map_sha256: "shipped", node_count: nodes.length, edge_count: edges.length,
    node_ids: nodes.map((nd) => nd.id), node_x: nodes.map((nd) => nd.x), node_y: nodes.map((nd) => nd.y),
    node_kinds: nodes.map((nd) => nd.kind), node_areas: nodes.map((nd) => nd.area),
    node_clusters: nodes.map((nd) => nd.cluster ?? 0), node_flags: nodes.map((nd) => (nd.gate === undefined ? 0 : 1)),
    node_names: nodes.map((nd) => nd.name ?? ""),
    edge_from: edges.map(([a]) => a), edge_to: edges.map(([, b]) => b),
    cluster_ids: ids, cluster_cx: hulls.map((h) => h.cx), cluster_cy: hulls.map((h) => h.cy),
    cluster_radii: hulls.map((h) => h.radius), cluster_is_keystone: hulls.map((h) => h.keystone),
    non_keystone_cluster_count: hulls.filter((h) => !h.keystone).length,
    keystone_cluster_count: hulls.filter((h) => h.keystone).length,
  };
}

/**
 * Reference port of Rust `classify_cluster_nodes` (`sim-rules/src/dao/mastery.rs`) over the raw JSON, written
 * from the Rust source with its insertion-ordered lists; shares no code with `cluster_domains.ts`.
 */
function rustClusterGroup(members: readonly RawNode[], cls: MasteriesDoc["classification"]): string {
  const bump = (list: [string, number][], key: string, by: number): void => {
    const hit = list.find((entry) => entry[0] === key);
    if (hit !== undefined) hit[1] += by; else list.push([key, by]);
  };
  const top = (list: readonly [string, number][]): string => {
    let best = "", bestW = -1;
    for (const [key, w] of list) if (w > bestW + 1e-9) { bestW = w; best = key; }
    return best;
  };
  const priorities = [
    ["over_time", "poison", "burn"], ["companion"], ["formation", "talisman"], ["hoa", "fire", "physical>fire"],
    ["thuy", "bang", "cold"], ["moc", "phong"], ["tho", "slow"], ["kim", "sword", "physical"],
    ["loi", "lightning", "light", "chaos"],
  ];
  const fromScope = (scope: readonly string[]): string => {
    for (const priority of priorities) for (const s of scope) {
      const group = priority.includes(s) ? cls.attack_scope_groups[s] : undefined;
      if (group !== undefined) return group;
    }
    return "";
  };
  const stats: [string, number][] = [], areas: [string, number][] = [], offense: [string, number][] = [];
  for (const nd of [...members].sort((a, b) => a.id - b.id)) {
    bump(areas, nd.area, 1);
    for (const m of nd.mods ?? []) {
      bump(stats, m.stat, m.w ?? 1);
      if ((m.stat === "attack_pct" || m.stat === "convert_pct") && (m.scope ?? []).length > 0) {
        const group = fromScope(m.scope ?? []);
        if (group !== "") bump(offense, group, m.w ?? 1);
      }
    }
  }
  const stat = top(stats), area = top(areas);
  const attack = stat === "attack_pct" || stat === "convert_pct";
  if (attack && offense.length > 0) return top(offense);
  if (!attack && cls.stat_groups[stat] !== undefined) return cls.stat_groups[stat];
  switch (area) {
    case "el:hoa": case "border:moc:hoa": return "fire_offense";
    case "el:thuy": case "border:kim:thuy": return "water_ice";
    case "el:moc": case "border:thuy:moc": case "var:phong": return "wood_wind";
    case "el:tho": case "border:hoa:tho": return "earth_weight";
    case "el:kim": case "border:tho:kim": return "metal_blade";
    default: return "variant_chaos";
  }
}

const STATS = new Map([[20, "crit_chance_pct"], [21, "crit_chance_pct"], [22, "evade_pct"]]);

describe("T-154 edge hierarchy", () => {
  const shippedVeins = (): ReadonlyMap<string, readonly [number, number, number]> => {
    const styles = parseEdgeStyles(readData("dao_do_edge_styles.json"));
    const payload = buildMainGraphPayload(shippedTopology(readData("dao_do_map.json")), styles);
    const out = new Map<string, readonly [number, number, number]>();
    for (let i = 0; i < payload.edgeCount; i += 1) {
      const fl = payload.edgeFlags[i]!;
      if ((fl & EDGE_FLAG_MOTIF) === 0 || (fl & EDGE_FLAG_TRUNK) !== 0) continue;
      const [r, g, b] = [...payload.edgeMotifRgb!.subarray(i * 3, i * 3 + 3)] as [number, number, number];
      const [cr, cg, cb] = calibrateMotifPigment(r, g, b, false);
      out.set(`${r},${g},${b}`, [cr / 255, cg / 255, cb / 255]);
    }
    return out;
  };

  it("keeps every shipped motif vein dimmer than a white trunk, right up to the trunk luminance threshold", () => {
    const veins = shippedVeins();
    assert.ok(veins.size >= 5, `${veins.size} vein pigments`);
    for (const mastery of [false, true]) {
      const trunk = edgeToneBrightness(TRUNK_TONE, mastery);
      for (const [name, rgb] of [...veins, ["just below lum 195", [194 / 255, 194 / 255, 194 / 255]] as const]) {
        const vein = edgeToneBrightness(motifTone(rgb), mastery);
        assert.ok(vein < trunk, `vein ${name} ${vein.toFixed(3)} vs trunk ${trunk.toFixed(3)} (mastery=${mastery})`);
      }
    }
  });

  it("stays below the frontier even where two trunk glows overlap at a joint", () => {
    for (const mastery of [false, true]) {
      assert.ok(edgeToneBrightness(FRONTIER_TONE, mastery) > 1.2 * edgeToneBrightness(TRUNK_TONE, mastery, 2));
    }
  });

  it("linearizes every additive glow opacity and feeds the vein alphas from the shared tones", () => {
    const glow = readWeb("render/dao_do/edge_glow_mesh.ts");
    assert.match(glow, /float srgbToLin1\(float s\)/);
    assert.match(glow, /toLin\(vColor\) \* srgbToLin1\(vAlpha \* env\)/);
    assert.match(glow, /\* srgbToLin1\(0\.52 \* vLodAlpha \* hotEnv\)/);
    assert.match(glow, /alpha = mix\(MOTIF_GLOW_ALPHA\.x, MOTIF_GLOW_ALPHA\.y, isM\)/);
    const core = readWeb("render/dao_do/edge_mesh.ts");
    assert.match(core, /alpha = mix\(MOTIF_ALPHA\.x, MOTIF_ALPHA\.y, isM\)/);
    for (const src of [core, glow]) assert.match(src, /alpha \*= mix\(DIM_FACTOR\.x, DIM_FACTOR\.y, isM\)/);
    const vein = motifTone([1, 1, 1]);
    assert.ok(vein.coreAlpha <= 0.6 && vein.glowAlpha <= 0.16);
  });

  it("makes reachable frontier edges clearly brighter than unwalked trunks, in and out of Mastery Mode", () => {
    for (const mastery of [false, true]) {
      const ratio = edgeToneBrightness(FRONTIER_TONE, mastery) / edgeToneBrightness(TRUNK_TONE, mastery);
      assert.ok(ratio >= 1.4, `frontier / trunk brightness ${ratio.toFixed(2)} (mastery=${mastery})`);
    }
  });

  it("compiles those tones into both edge shaders", () => {
    const scope = new ResourceScope();
    try {
      const tex = scope.createDataTexture(new Uint8Array(64), 4, 4, RGBAFormat, UnsignedByteType);
      const mesh = createEdgeMesh(scope, buildMainGraphPayload(makeTopology()), tex, 4, 4);
      assert.ok(mesh.material.vertexShader.includes(`const vec2 FRONTIER_ALPHA = vec2(${FRONTIER_TONE.coreAlpha},`));
      assert.match(mesh.material.vertexShader, /col = FRONTIER_CORE;/);
      assert.match(mesh.material.vertexShader, /alpha = mix\(TRUNK_ALPHA\.x, TRUNK_ALPHA\.y, isM\)/);
      assert.ok(mesh.glowMaterial.vertexShader.includes(`const vec2 TRUNK_GLOW_ALPHA = vec2(${TRUNK_TONE.glowAlpha},`));
      assert.match(mesh.glowMaterial.vertexShader, /col = FRONTIER_GLOW;/);
    } finally {
      scope.dispose();
    }
  });

  it("separates frontier medallions from locked ones by at least 0.3 brightness", () => {
    const m = /isFrontier > 0\.5 \? ([\d.]+) : ([\d.]+)\)/.exec(readWeb("render/dao_do/node_mesh.ts"));
    assert.ok(m !== null && Number(m[1]) - Number(m[2]) >= 0.3);
  });
});

describe("T-154 mastery halos and cluster hitboxes", () => {
  it("measures clusters from their marks instead of the +24 padded export", () => {
    const hull = buildMainGraphPayload(makeTopology()).clusters[0]!;
    assert.ok(Math.abs(hull.radius - 3 * VISUAL_SPREAD) < 1e-4, `radius ${hull.radius}`);
  });

  it("draws the ring exactly where the hitbox ends", () => {
    const payload = buildMainGraphPayload(makeTopology());
    const hull = payload.clusters[0]!;
    const r = clusterVisualRadiusWorld(hull.radius);
    const scope = new ResourceScope();
    try {
      const fb = scope.createDataTexture(new Uint8Array(4), 1, 1, RGBAFormat, UnsignedByteType);
      const halo = createHaloMesh(scope, payload, fb);
      const quad = halo.mesh!.geometry.getAttribute("aClusterRadius").array[0]!;
      assert.ok(Math.abs(quad * CLUSTER_RING_AT - r) < 1e-4);
    } finally {
      scope.dispose();
    }
    const picker = new SpatialGridPicker();
    picker.rebuild(payload);
    // Straight down from the centre there are no marks in the way.
    assert.equal(picker.pick(hull.cx, hull.cy - (r - 0.05), 60).clusterId, 5);
    assert.equal(picker.pick(hull.cx, hull.cy - (r + 0.05), 60).clusterId, null);
  });

  it("only offers empty-space cluster hits where a halo is on screen", () => {
    const payload = buildMainGraphPayload(makeTopology());
    const hull = payload.clusters[0]!;
    const picker = new SpatialGridPicker();
    picker.rebuild(payload);
    picker.setPickableClusters(new Set());
    assert.equal(picker.pick(hull.cx, hull.cy - 1.5, 60).clusterId, null);
    picker.setPickableClusters(new Set([5]));
    assert.equal(picker.pick(hull.cx, hull.cy - 1.5, 60).clusterId, 5);
    picker.setPickableClusters(null);
    assert.equal(picker.pick(hull.cx, hull.cy - 1.5, 60).clusterId, 5);
  });

  it("colours halos by the live Rust group id, then the derived domain, and keeps unlocked ones visible", () => {
    const payload = buildMainGraphPayload(makeTopology(), null, STATS);
    const scope = new ResourceScope();
    try {
      const fb = scope.createDataTexture(new Uint8Array(4), 1, 1, RGBAFormat, UnsignedByteType);
      const halo = createHaloMesh(scope, payload, fb);
      const bytes = halo.clusterTex!.image.data as Uint8Array;
      halo.uploadClusters(payload, makeOverlay({ unlockedMasteryClusters: new Set([5]) }));
      assert.deepEqual([bytes[0], bytes[2]], [2, MASTERY_GROUP_IDS.indexOf("crit_precision")]);
      halo.uploadClusters(payload, makeOverlay({ masteryGroupsByCluster: new Map([[5, "evasion_shadow"]]) }));
      assert.deepEqual([bytes[0], bytes[2]], [0, MASTERY_GROUP_IDS.indexOf("evasion_shadow")]);
      assert.match(halo.material!.fragmentShader, /uMasteryMode < 0\.5 && stateCode < 1\.5\) discard/);
    } finally {
      scope.dispose();
    }
  });

  it("treats a cluster as unlocked only once one of its notables is open", () => {
    const payload = buildMainGraphPayload(makeTopology());
    assert.deepEqual([...collectUnlockedClusterIds(payload, [10, 20, 22, 30])], []);
    assert.deepEqual([...collectUnlockedClusterIds(payload, [10, 20, 21])], [5]);
  });

  it("stays in step with the authored mastery classification", () => {
    const doc = readData<MasteriesDoc>("dao_do_masteries.json");
    assert.deepEqual([...MASTERY_GROUP_IDS], Object.keys(doc.groups));
    assert.equal(MASTERY_GROUP_IDS.length, MASTERY_GROUP_RGB.length);
    const derived = Object.fromEntries([...GROUP_INDEX_BY_STAT].map(([stat, i]) => [stat, MASTERY_GROUP_IDS[i]]));
    assert.deepEqual(derived, { ...doc.classification.stat_groups });
    const landGroup = (area: string): string | undefined =>
      MASTERY_GROUP_IDS[classifyClusterNodes([{ area, mods: [{ stat: "attack_pct" }] }])];
    assert.equal(landGroup("border:kim:thuy"), "water_ice");
    assert.equal(landGroup("chaos"), "variant_chaos");
    // Rust overrides these three; the JSON `area_fallback_groups` still says otherwise.
    assert.equal(landGroup("border:hoa:tho"), "earth_weight");
    assert.equal(landGroup("border:tho:kim"), "metal_blade");
    assert.equal(landGroup("var:phong"), "wood_wind");
    assert.equal(classifyClusterNodes([{ area: "el:hoa", mods: [] }]), NEUTRAL_GROUP_INDEX);
  });

  it("derives the same domain as Rust for all 862 clusters of the shipped map", () => {
    const map = readData<{ readonly nodes: readonly RawNode[]; readonly edges: readonly (readonly [number, number])[] }>("dao_do_map.json");
    const { classification } = readData<MasteriesDoc>("dao_do_masteries.json");
    const primary = new Map(map.nodes.flatMap((nd) => (nd.mods?.[0] === undefined ? [] : [[nd.id, nd.mods[0].stat] as const])));
    const nodeMods = new Map(map.nodes.map((nd) => [
      nd.id, { mods: (nd.mods ?? []).map(parseClusterModEntry).filter((m) => m !== null) },
    ]));
    const payload = buildMainGraphPayload(shippedTopology(map), null, primary, nodeMods);
    const members = new Map<number, RawNode[]>();
    for (const nd of map.nodes) if (nd.cluster !== undefined) members.set(nd.cluster, [...(members.get(nd.cluster) ?? []), nd]);

    const keystones = payload.clusters.filter((h) => h.isKeystone);
    const others = payload.clusters.filter((h) => !h.isKeystone);
    assert.deepEqual([others.length, keystones.length], [862, 58]);

    const derived = new Map(others.map((h) => [h.clusterId, MASTERY_GROUP_IDS[h.groupIndex]]));
    const mismatches = others.flatMap(({ clusterId }) => {
      const expected = rustClusterGroup(members.get(clusterId)!, classification);
      return derived.get(clusterId) === expected ? [] : [`${clusterId}: ${derived.get(clusterId)} != ${expected}`];
    });
    assert.equal(mismatches.length, 0, `${862 - mismatches.length} / 862 match; ${mismatches.join(", ")}`);
    assert.ok(keystones.every((h) => h.groupIndex === NEUTRAL_GROUP_INDEX));

    // Fixed answers, so a mistake shared with the reference above still fails.
    const known: Readonly<Record<string, readonly number[]>> = {
      earth_weight: [9838, 9811, 18], // 9811: tier order, not tag order
      cult_breakthrough: [9163, 9079, 9174], // weights and tie order
      ailment_curse: [9103, 9104, 9105, 9605],
      formation_alchemy: [9179, 9173], // 9173: needs every mod, not just the first
      soul_mind: [9781], vitality_regen: [9823], wood_wind: [16], metal_blade: [19],
      fire_offense: [9128, 9102, 17],
    };
    for (const [group, ids] of Object.entries(known)) {
      for (const cid of ids) assert.equal(derived.get(cid), group, `cluster ${cid}`);
    }
  });

  it("hands every authored mod, with its weight, from the data client to the graph builder", () => {
    assert.deepEqual(parseClusterModEntry({ stat: "attack_pct", value: 6, w: 4, scope: ["hoa", ""] }), { stat: "attack_pct", scope: ["hoa"], w: 4 });
    assert.deepEqual(parseClusterModEntry({ stat: "evade_pct", w: "4" }), { stat: "evade_pct" });
    assert.equal(parseClusterModEntry({ value: 1 }), null);
    assert.match(readWeb("ui/windows/dao_do/dao_data_client.ts"), /const mod = parseClusterModEntry\(m\);[\s\S]*?modEntries\.push\(\{ \.\.\.mod, value \}\);/);
    assert.match(readWeb("ui/windows/dao_do/use_dao_session.ts"), /buildMainGraphPayload\(\s*loaded\.topology,\s*loaded\.catalogs\.edgeStyles,\s*statHints,\s*loaded\.catalogs\.nodeMetaById,\s*\)/);
  });

  it("swaps the confusable accents for colorblind players and swaps them back", () => {
    const payload = buildMainGraphPayload(makeTopology());
    const scope = new ResourceScope();
    try {
      const fb = scope.createDataTexture(new Uint8Array(4), 1, 1, RGBAFormat, UnsignedByteType);
      const halo = createHaloMesh(scope, payload, fb);
      const palette = (): number[][] =>
        (halo.material!.uniforms["uGroupPalette"]!.value as { toArray(): number[] }[]).map((v) => v.toArray());
      halo.uploadClusters(payload, makeOverlay({ colorblind: true }));
      assert.deepEqual([...CB_MASTERY_ACCENTS.keys()].map((i) => MASTERY_GROUP_IDS[i]),
        ["fire_offense", "wood_wind", "penetration", "vitality_regen", "companion"]);
      assert.deepEqual(palette(), MASTERY_GROUP_RGB.map((rgb, i) => [...(CB_MASTERY_ACCENTS.get(i) ?? rgb)]));
      halo.uploadClusters(payload, makeOverlay());
      assert.deepEqual(palette(), MASTERY_GROUP_RGB.map((rgb) => [...rgb]));
    } finally {
      scope.dispose();
    }
  });
});

describe("T-154 wheel and keyboard", () => {
  const zoom = (ev: Parameters<typeof resolveWheelAction>[0]): number => {
    const a = resolveWheelAction(ev, 800);
    assert.equal(a?.kind, "zoom");
    return a?.kind === "zoom" ? a.factor : 1;
  };

  it("zooms in proportion to deltaY and gives every device the same distance", () => {
    assert.ok(Math.abs(zoom({ deltaY: -100 }) - Math.pow(1.0015, 100)) < 1e-12);
    assert.ok(Math.abs(zoom({ deltaY: -3, deltaMode: 1 }) - zoom({ deltaY: -100 })) < 1e-12, "3 lines = one notch");
    const ticks = Array.from({ length: 50 }, () => zoom({ deltaY: -2 }));
    assert.ok(ticks[0]! < 1.004, "one trackpad tick is a nudge");
    assert.ok(Math.abs(ticks.reduce((a, b) => a * b, 1) - zoom({ deltaY: -100 })) < 1e-9);
    assert.ok(Math.abs(zoom({ deltaY: -100 }) * zoom({ deltaY: 100 }) - 1) < 1e-12);
  });

  it("clamps flicks and page deltas, ignores empty or broken events, and amplifies pinches", () => {
    assert.equal(normalizeWheelDelta(9000, 0, 800), 240);
    assert.equal(normalizeWheelDelta(-1, 2, 800), -240);
    assert.equal(normalizeWheelDelta(Number.NaN, 0, 800), 0);
    assert.equal(resolveWheelAction({ deltaY: 0 }, 800), null);
    assert.ok(zoom({ deltaY: -4, ctrlKey: true }) > zoom({ deltaY: -4 }));
    assert.equal(zoom({ deltaY: -100, ctrlKey: true }), zoom({ deltaY: -100 }), "ctrl + mouse notch is not a pinch");
  });

  it("grows pinch zoom without a cliff and survives a page height that is not a number", () => {
    let prev = 1;
    for (let px = 1; px <= 240; px += 1) {
      const factor = zoom({ deltaY: -px, ctrlKey: true });
      assert.ok(factor >= prev, `pinch ${px}px zooms less than ${px - 1}px`);
      assert.ok(factor / prev < 1.02, `jump at ${px}px`);
      assert.ok(Math.abs(factor * zoom({ deltaY: px, ctrlKey: true }) - 1) < 1e-12);
      prev = factor;
    }
    assert.ok(Math.abs(zoom({ deltaY: -4, ctrlKey: true }) - zoom({ deltaY: -24 })) < 1e-12);
    for (const page of [Number.NaN, Number.POSITIVE_INFINITY]) assert.equal(normalizeWheelDelta(1, 2, page), 1);
  });

  it("pans sideways for Shift+wheel and horizontal swipes instead of zooming", () => {
    assert.deepEqual(resolveWheelAction({ deltaX: 100, deltaY: 0, shiftKey: true }, 800), { kind: "pan", dx: 100 });
    assert.deepEqual(resolveWheelAction({ deltaX: 0, deltaY: 100, shiftKey: true }, 800), { kind: "pan", dx: 100 });
    assert.deepEqual(resolveWheelAction({ deltaX: -30, deltaY: 4 }, 800), { kind: "pan", dx: -30 });
  });

  it("claims arrow keys from scrolling panels but leaves them to controls that use them", () => {
    const listeners = new Map<string, (ev: unknown) => void>();
    const g = globalThis as { window?: unknown; document?: unknown };
    const prev = { window: g.window, document: g.document };
    const doc: { activeElement: unknown } = { activeElement: null };
    g.window = { addEventListener: (t: string, cb: (ev: unknown) => void) => listeners.set(t, cb), removeEventListener() {} };
    g.document = doc;
    const scope = new ResourceScope();
    try {
      const canvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        addEventListener() {}, removeEventListener() {},
      });
      const pans: string[] = [], steps: string[] = [];
      bindDaoCanvasEvents(canvas, scope, {
        cameraCtrl: new DaoCameraController(), picker: new SpatialGridPicker(), callbacks: {},
        onViewport() {}, onCameraMoved() {}, onFitView() {}, onZoomStep() {},
        onPanScreen: (dx, dy) => { pans.push(`${dx},${dy}`); },
        onStepSelection: (dx, dy) => { steps.push(`${dx},${dy}`); },
      });
      const press = (key: string, shiftKey: boolean): boolean => {
        let prevented = false;
        listeners.get("keydown")!({
          key, shiftKey, target: null, defaultPrevented: false, ctrlKey: false, metaKey: false, altKey: false,
          stopImmediatePropagation() {}, preventDefault() { prevented = true; },
        });
        return prevented;
      };
      assert.equal(press("ArrowDown", false), true);
      assert.equal(press("ArrowRight", true), true);
      doc.activeElement = { tagName: "SELECT" };
      assert.equal(press("ArrowDown", false), false);
      assert.equal(press("ArrowDown", true), false);
      doc.activeElement = { tagName: "SPAN", parentElement: { tagName: "LI", role: "option" } };
      assert.equal(press("ArrowDown", false), false);
      assert.deepEqual([pans, steps], [["0,-90"], ["1,0"]]);
      delete g.document;
      assert.equal(press("ArrowDown", false), true, "no document: no throw, arrows still pan");
      assert.equal(pans.length, 2);
    } finally {
      scope.dispose();
      if (prev.window === undefined) delete g.window; else g.window = prev.window;
      if (prev.document === undefined) delete g.document; else g.document = prev.document;
    }
    assert.equal(consumesArrowKeys({ tagName: "INPUT", getAttribute: () => "checkbox" }), false);
    assert.equal(consumesArrowKeys({ tagName: "DIV", role: "slider" }), true);
    assert.equal(consumesArrowKeys({ tagName: "BUTTON" }), false);
    const inside = (parent: object): boolean => consumesArrowKeys({ tagName: "SPAN", parentElement: { tagName: "DIV", parentElement: parent } });
    assert.equal(inside({ tagName: "DIV", role: "listbox" }), true);
    assert.equal(inside({ tagName: "BUTTON", role: "button" }), false);
    assert.equal(inside({ tagName: "BODY", role: "listbox" }), false);
    assert.equal(consumesArrowKeys({ tagName: "SPAN", closest: (sel) => (sel.includes('[role="option"]') ? {} : null) }), true);
    assert.equal(consumesArrowKeys({ tagName: "SPAN", closest: () => { throw new Error("bad selector"); } }), false);
  });

  it("previews Shift+Arrow steps without touching the planned route; Enter plans the previewed mark", () => {
    const screen = readWeb("ui/windows/dao_do/DaoDoScreen.tsx").split("handlersRef.current = {")[1] ?? "";
    const step = /onStepSelection: \(dx, dy\) => \{([\s\S]*?)\n    \},/.exec(screen)?.[1] ?? "";
    assert.match(step, /hoverCard\.handleStepNode\(nextId/);
    assert.doesNotMatch(step, /handleSelectNode|setPlannedRoute/);
    assert.match(screen, /readOnly \|\| hoverCard\.planSteppedNode\(selectedNodeId\)\) return;/);
    const hook = readWeb("ui/windows/dao_do/use_dao_hover_card.ts");
    for (const name of ["handleHoverNode", "handleStepNode"]) {
      const body = new RegExp(`const ${name} = useCallback\\(([\\s\\S]*?)\\n  \\);`).exec(hook)?.[1] ?? "";
      assert.ok(body.length > 0, name);
      assert.doesNotMatch(body, /setPlannedRoute/, name);
    }
  });
});

describe("T-154 Shift+Arrow preview", () => {
  type HoverArgs = Parameters<typeof useDaoHoverCard>[0];
  type Controller = ReturnType<typeof useDaoHoverCard>;

  /** Runs the hook once; its refs stay live in the returned callbacks, which is all the stepped mark uses. */
  function mountHook(): { readonly card: Controller; readonly plans: unknown[] } {
    const plans: unknown[] = [];
    const args: HoverArgs = {
      activeTab: "dao_do", activeWay: null, daoState: null, openSet: new Set([10]), plannedRoute: [],
      selectedWayNodeId: null, subjectPersonId: null, locale: "en", bundleRef: { current: null },
      mainPayloadRef: { current: buildMainGraphPayload(makeTopology()) }, wayPayloadRef: { current: null },
      setSelectedNodeId() {}, setSelectedWayNodeId() {}, setPlannedRoute: (plan) => { plans.push(plan); }, setStatusMsg() {},
    };
    let card: Controller | undefined;
    const Probe = (): null => { card = useDaoHoverCard(args); return null; };
    renderToStaticMarkup(React.createElement(Probe));
    return { card: card!, plans };
  }

  it("plans the previewed mark on Enter, but not once the mouse, a click or a clear has moved on", () => {
    const pick = (nodeRawId: number | null, clusterId: number | null = null): Parameters<Controller["handleHoverPick"]>[0] =>
      ({ nodeRawId, clusterId }) as Parameters<Controller["handleHoverPick"]>[0];
    const planned = (between: (card: Controller) => void): boolean => {
      const { card } = mountHook();
      card.handleStepNode(20, 5, 5);
      between(card);
      return card.planSteppedNode(20);
    };
    const { card, plans } = mountHook();
    card.handleStepNode(20, 5, 5);
    assert.deepEqual(plans, []);
    assert.equal(card.planSteppedNode(20), true);
    assert.deepEqual(plans, [[20]]);
    assert.equal(planned((c) => c.handleHoverPick(pick(20), 1, 1)), true, "resting on the stepped mark keeps it");
    assert.equal(planned((c) => c.handleHoverPick(pick(21), 1, 1)), false);
    assert.equal(planned((c) => c.handleHoverPick(pick(null, 5), 1, 1)), false);
    assert.equal(planned((c) => c.handleHoverPick(pick(null), 1, 1)), false);
    assert.equal(planned((c) => c.handleHoverNode(21, 1, 1)), false);
    assert.equal(planned((c) => c.handleSelectNode(20, 1, 1)), false);
    assert.equal(planned((c) => c.clearHoverCard()), false);
  });
});

describe("T-154 minimap", () => {
  it("releases the pointer when a drag ends outside the window", () => {
    const jumps: number[] = [], released: number[] = [];
    let root: React.ReactElement<React.HTMLAttributes<HTMLDivElement>> | null = null;
    const Probe = (): null => {
      root = DaoDoMinimap({
        payload: buildMainGraphPayload(makeTopology()), openIds: new Set([10]), matchIds: null,
        viewportRect: { minX: 0, minY: 0, maxX: 1, maxY: 1 }, onJumpWorld: (x) => { jumps.push(x); },
      }) as typeof root;
      return null;
    };
    renderToStaticMarkup(React.createElement(Probe));
    const props = root!.props;
    const ev = (buttons: number): React.PointerEvent<HTMLDivElement> => Object.assign(Object.create(null) as React.PointerEvent<HTMLDivElement>, {
      button: 0, buttons, pointerId: 7, clientX: 10, clientY: 10,
      currentTarget: {
        getBoundingClientRect: () => ({ left: 0, top: 0, width: 220, height: 220 }),
        setPointerCapture() {}, releasePointerCapture: (id: number) => { released.push(id); },
      },
    });
    props.onPointerDown!(ev(1));
    props.onPointerMove!(ev(1));
    assert.deepEqual([jumps.length, released], [2, []]);
    props.onPointerMove!(ev(0));
    props.onPointerMove!(ev(1));
    assert.deepEqual([jumps.length, released], [2, [7]]);
  });

  const layout = { minX: 0, minY: 0, scale: 1, offX: 0, offY: 0 };
  const frame = (minX: number, minY: number, maxX: number, maxY: number): number[] =>
    [...computeMinimapViewportFrame({ minX, minY, maxX, maxY }, layout, 220)];

  it("frames only the visible part of the camera view", () => {
    assert.deepEqual(frame(50, 60, 90, 100), [50, 60, 40, 40]);
    assert.deepEqual(frame(-40, 60, 30, 100), [1, 60, 29, 40], "cropped on the left, not shifted right");
    assert.deepEqual(frame(200, 60, 260, 100), [200, 60, 19, 40]);
    assert.deepEqual(frame(-500, -500, 500, 500), [1, 1, 218, 218]);
  });

  it("never collapses or leaves the box", () => {
    assert.deepEqual(frame(100, 100, 101, 101), [96, 96, 9, 9]);
    assert.deepEqual(frame(400, -400, 420, -380), [210, 1, 9, 9]);
  });

  it("highlights search matches and tracks drags without a camera glide", () => {
    const hud = readWeb("ui/windows/dao_do/DaoDoOverlays.tsx");
    assert.match(hud, /matchIds=\{matchIds\}/);
    assert.match(hud, /focusWorld\(wx, wy, undefined, false\)/);
    assert.match(readWeb("ui/windows/dao_do/DaoDoScreen.tsx"), /matchIds=\{filterResult\.matchIds\}/);
    assert.match(readWeb("ui/windows/dao_do/DaoDoMinimap.tsx"), /drawMarks\(matchIds, colors\.match/);
  });
});
