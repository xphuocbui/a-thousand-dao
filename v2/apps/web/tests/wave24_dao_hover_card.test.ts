/**
 * Wave 24 — Dedicated v1-faithful PoE-style dark-lacquer Dao Do / Cluster Mastery / 301-Way
 * floating hover card verification suite.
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
    "export const getWindowL10n = () => undefined; export const useWindowLocale = () => 'en';",
  "/use_world_session.js":
    "export const borrowSharedClient = (c) => c; export const ensureSharedGameDataLoaded = async () => undefined; export const ensureSharedWorldLoaded = async () => undefined; export const notifySharedRevision = () => undefined; export const waitForSharedClient = async () => null;",
  "/InlineSymbol.js":
    "export const InlineSymbol = () => null;",
};

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    for (const suffix of Object.keys(STUB_EXPORTS)) {
      if (specifier.endsWith(suffix)) {
        return { url: `ttd-w24-stub:${suffix}`, shortCircuit: true };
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
    if (url.startsWith("ttd-w24-stub:")) {
      const key = url.slice("ttd-w24-stub:".length);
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

import type {
  DaoDoClusterMasteryView,
  DaoDoNodeDetailView,
  DaoWayGraphNodeDto,
} from "@ttd/bridge-types";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const DAO_DIR = path.resolve(HERE, "../src/ui/windows/dao_do");
const readDao = (name: string): string => fs.readFileSync(path.join(DAO_DIR, name), "utf8");

const {
  computeFloatingCardPosition,
  formatDaoKindLabel,
  formatPurityGrantLine,
  formatPurityPreviewLine,
  formatScaledModLine,
  formatStatTextLine,
  resolveDaoNodeTitle,
  resolveMedallionSpriteStyle,
  resolveWayMedallionSpriteStyle,
} = await import("../src/ui/windows/dao_do/dao_card_format.js");
const { DaoNodeHoverCard } = await import("../src/ui/windows/dao_do/DaoNodeHoverCard.js");
const { buildInstantNodeDetailPreview } = await import("../src/ui/windows/dao_do/use_dao_hover_card.js");
const { parseIconsCatalog } = await import("../src/render/dao_do/medallion_atlas.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const {
  NODE_FLAG_GATED,
  NODE_KIND_KEYSTONE,
} = await import("../src/render/dao_do/types.js");

const REAL_ICONS_CATALOG = parseIconsCatalog(
  JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/icons/dao_do/game/icons.json"), "utf8")) as unknown,
);

describe("W24: Dao Do Hover Card Title, Stat, Scope & Medallion Formatting", () => {
  it("never returns blank titles on unnamed road/small marks across EN/VI/ZH", () => {
    for (const locale of ["en", "vi", "zh_CN"] as const) {
      for (const rawName of ["", "   ", "Đạo văn", "đạo văn", null, undefined]) {
        for (const kind of ["small", "road", "notable", "keystone", "start", "capstone"]) {
          const resolved = resolveDaoNodeTitle(rawName, kind, locale);
          assert.ok(resolved.trim().length > 0, `blank title for ${String(rawName)} / ${kind} / ${locale}`);
          assert.notEqual(resolved.trim().toLowerCase(), "đạo văn");
        }
      }
      assert.equal(resolveDaoNodeTitle("Fire Start (Hỏa Khởi)", "notable", locale), "Fire Start (Hỏa Khởi)");
      assert.ok(formatDaoKindLabel("keystone", locale).length > 0);
      assert.ok(formatDaoKindLabel("road", locale).length > 0);
    }
    assert.equal(resolveDaoNodeTitle("", "small", "en"), "Small Mark (Đạo Văn)");
    assert.equal(resolveDaoNodeTitle("", "road", "en"), "Road");
    assert.equal(resolveDaoNodeTitle("", "road", "vi"), "Đạo Lộ");
    assert.equal(resolveDaoNodeTitle("", "road", "zh_CN"), "道脉");
  });

  it("computes pixel-accurate medallion CSS sprite crops from real icons.json for main & 301-Way nodes", () => {
    const startSprite = resolveMedallionSpriteStyle(REAL_ICONS_CATALOG, 0, 84);
    assert.ok(startSprite !== null);
    assert.equal(startSprite.width, "84px");
    assert.equal(startSprite.height, "84px");
    assert.match(startSprite.backgroundImage, /url\("\/assets\/icons\/dao_do\/game\/di-sheet-0\.webp"\)/);
    // Sheet 0 is 2048x4032 and start rect is [0, 0, 0, 224] -> ratio 84/224 = 0.375 -> 768px 1512px at 0px 0px
    assert.equal(startSprite.backgroundSize, "768px 1512px");
    assert.equal(startSprite.backgroundPosition, "0px 0px");

    const hoaStart = resolveMedallionSpriteStyle(REAL_ICONS_CATALOG, 36, 84);
    assert.ok(hoaStart !== null);
    // Rect [0, 224, 0, 224] -> -224 * 0.375 = -84px
    assert.equal(hoaStart.backgroundPosition, "-84px 0px");

    const notableSprite = resolveMedallionSpriteStyle(REAL_ICONS_CATALOG, 693, 64);
    assert.ok(notableSprite !== null);
    assert.equal(notableSprite.width, "64px");
    assert.match(notableSprite.backgroundImage, /di-sheet-\d\.webp/);

    const waySprite = resolveWayMedallionSpriteStyle(
      REAL_ICONS_CATALOG,
      { wayId: "hoa", category: "element", element: "hoa" },
      103,
      NODE_KIND_KEYSTONE,
      "Solar Zenith",
      "attack_pct",
      84,
    );
    assert.ok(waySprite !== null);
    assert.equal(waySprite.width, "84px");
    assert.match(waySprite.backgroundImage, /di-sheet-\d\.webp/);
  });

  it("formats scaled mods with localized scopes, flat/pct/flag stats, road grants & purity previews across all dao_do_map stats", () => {
    assert.equal(formatScaledModLine({ stat: "attack_pct", value: 4, scope: ["hoa"] }, "en"), "+4% Attack (Fire)");
    assert.equal(formatScaledModLine({ stat: "attack_pct", value: 4, scope: ["hoa", "debuff"] }, "vi"), "+4% Công Kích (Hỏa, Suy Yếu)");
    assert.equal(formatScaledModLine({ stat: "convert_pct", value: 15, scope: ["physical>fire"] }, "en"), "+15% Damage Conversion (Physical → Fire)");
    assert.equal(formatScaledModLine({ stat: "can_cot", value: 0.46, scope: [] }, "en"), "+0.46 Căn cốt");
    assert.equal(formatScaledModLine({ stat: "block_rating", value: 10, scope: [] }, "en"), "+10 Block Rating");
    assert.equal(formatScaledModLine({ stat: "dan_doc_no_penalty", value: 1, scope: [] }, "en"), "Pill toxicity no longer weakens pills");
    assert.equal(formatScaledModLine({ stat: "safe_failure", value: 1, scope: [] }, "zh_CN"), "突破失败不损修为，心魔减半");

    assert.equal(formatPurityGrantLine("hoa", 2, "en"), "+2 Fire purity");
    assert.equal(formatPurityGrantLine("hoa", 2, "vi"), "+2 độ thuần Hỏa");
    assert.equal(formatPurityPreviewLine("hoa", 34, 36, "en"), "Fire 34 → 36");
    assert.equal(formatStatTextLine("+6% Attack [hoa,debuff] [physical>fire]", "en"), "+6% Attack (Fire, Debuff) (Physical → Fire)");

    // Verify all 74 unique stat keys in real assets/data/dao_do_map.json format without raw snake_case leaks.
    const mapDoc = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao_do_map.json"), "utf8"),
    ) as { nodes: Array<{ mods?: Array<{ stat: string; value: number; scope?: string[] }> }> };
    const seen = new Set<string>();
    for (const nd of mapDoc.nodes) {
      for (const m of nd.mods ?? []) {
        if (!seen.has(m.stat)) {
          seen.add(m.stat);
          const line = formatScaledModLine({ stat: m.stat, value: m.value, scope: m.scope ?? [] }, "en");
          assert.equal(line.includes("_"), false, `raw snake_case leaked for stat ${m.stat}: ${line}`);
        }
      }
    }
    assert.ok(seen.size >= 70, `expected >= 70 unique stats in dao_do_map.json, got ${seen.size}`);
  });
});

describe("W24: Floating Placement Avoidance & Dedicated PoE Card Rendering", () => {
  it("flips cleanly within stage bounds and avoids Minimap & Zoom control rects", () => {
    const stage = { width: 1280, height: 720 };
    const card = { width: 320, height: 240 };
    const minimap = { x: 1044, y: 484, width: 220, height: 220 };
    const zoom = { x: 16, y: 668, width: 260, height: 36 };
    const avoids = [minimap, zoom];

    const overlaps = (pos: { left: number; top: number }, r: typeof minimap): boolean =>
      pos.left < r.x + r.width && pos.left + card.width > r.x && pos.top < r.y + r.height && pos.top + card.height > r.y;

    // Anchor right next to bottom-right Minimap -> must avoid overlapping Minimap.
    const nearMinimap = computeFloatingCardPosition({ x: 1010, y: 540 }, card, stage, avoids);
    assert.equal(overlaps(nearMinimap, minimap), false, `card at ${JSON.stringify(nearMinimap)} overlaps minimap`);
    assert.ok(nearMinimap.left >= 12 && nearMinimap.left + card.width <= stage.width - 12);
    assert.ok(nearMinimap.top >= 12 && nearMinimap.top + card.height <= stage.height - 12);

    // Anchor right above bottom-left Zoom controls -> must avoid overlapping Zoom controls.
    const nearZoom = computeFloatingCardPosition({ x: 60, y: 650 }, card, stage, avoids);
    assert.equal(overlaps(nearZoom, zoom), false, `card at ${JSON.stringify(nearZoom)} overlaps zoom controls`);
  });

  it("renders Main Node, Cluster Mastery & 301-Way cards with v1 parity details and hides Chaos warning when gate_open", () => {
    const stageRef = { current: null };
    const detail: DaoDoNodeDetailView = {
      node_id: 693,
      name: "Fire Start (Hỏa Khởi)",
      node_kind: "notable",
      area: "el:hoa",
      gated: true,
      gate_open: true,
      scale: 1.16,
      mods: [{ stat: "attack_pct", value: 6.96, scope: ["hoa"] }],
      grants: [{ element: "hoa", amount: 2 }],
      effect: "Wildfire",
      effect_rule: "Burning enemies spread embers to adjacent foes each pulse.",
      closes: "Water resistance reduced by 10%",
      cap_id: 1,
      cap_name: "Concealed Breath",
      cap_desc: "Mask your cultivation aura from scouts.",
      cap_suppressed: true,
      cap_reason: "Suppressed by Sun That Never Sets.",
      open: false,
      planned: false,
      ok: true,
      reason: null,
      route: [37, 693],
      route_cost: 2,
      route_net_mods: [{ stat: "attack_pct", value: 6.96, scope: ["hoa"] }],
      route_purity_previews: [{ element: "hoa", now: 34, after: 36 }],
      breakthrough_raw_pp: 18.0,
      breakthrough_curved_pp: 14.5,
      cluster_mastery: {
        cluster_id: 1,
        group_id: "fire_mastery",
        group_name: "Flame Mastery",
        unlocked: true,
        remaining_points: 2,
        chosen_mastery_id: null,
        chosen_mastery_name: null,
        chosen_mastery_desc: null,
        option_names: ["Cinder Surge"],
      },
      can_unallocate_leaf: false,
      unallocate_cost_lt: 100,
      respec_pills: 2,
      subtree_respec_count: 0,
      subtree_respec_cost_lt: 0,
      subtree_respec_pills: 0,
      subtree_orphaned_masteries: 0,
    };

    const html = renderToStaticMarkup(
      React.createElement(DaoNodeHoverCard, {
        mode: "node",
        pinned: true,
        anchor: { x: 200, y: 200 },
        stageRef,
        iconsCatalog: REAL_ICONS_CATALOG,
        locale: "en",
        readOnly: false,
        busy: false,
        nodeDetail: detail,
        startNodeId: 36,
        plannedRouteCount: 2,
        onFocusNode: () => {},
        onAllocatePlan: () => {},
        onClose: () => {},
      }),
    );

    assert.match(html, /data-testid="dao-node-hover-card"/);
    assert.match(html, /data-card-mode="node"/);
    assert.match(html, /data-pinned="true"/);
    assert.match(html, /data-testid="dao-hover-medallion"/);
    assert.match(html, /\+7% Attack \(Fire\)/);
    assert.match(html, /\+2 Fire purity/);
    assert.match(html, /×1\.16 from your root&#x27;s purity in this land/);
    assert.match(html, /Suppressed: Suppressed by Sun That Never Sets\./);
    assert.match(html, /Burning enemies spread embers to adjacent foes each pulse\./);
    assert.match(html, /Price: Water resistance reduced by 10%/);
    assert.match(html, /Route gain \(2 points\):/);
    assert.match(html, /Fire 34 → 36/);
    assert.match(html, /Breakthrough soft-knee: \+18\.0% raw → \+14\.5% effective/);
    assert.match(html, /Mastery available \(2 remaining\)/);
    assert.match(html, /data-testid="btn-inspector-allocate"/);
    assert.equal(html.includes("Chaos land opens only"), false, "must NOT show Chaos gate warning when gate_open === true");

    // Frame-0 instant preview also respects chaosGateOpen === true.
    const samplePayload = buildMainGraphPayload({
      baseline: "v5_test",
      map_sha256: "test",
      node_count: 1,
      edge_count: 0,
      node_ids: [50],
      node_x: [0],
      node_y: [0],
      node_kinds: ["small"],
      node_areas: ["chaos"],
      node_clusters: [0],
      node_flags: [NODE_FLAG_GATED],
      node_names: [""],
      edge_from: [],
      edge_to: [],
      cluster_ids: [],
      cluster_cx: [],
      cluster_cy: [],
      cluster_radii: [],
      cluster_is_keystone: [],
      non_keystone_cluster_count: 0,
      keystone_cluster_count: 0,
    });
    const instantOpen = buildInstantNodeDetailPreview(
      samplePayload,
      { nodeMetaById: new Map(), capabilitiesById: new Map() } as never,
      50,
      new Set([0]),
      new Set(),
      [50],
      true,
    );
    assert.equal(instantOpen?.ok, true);
    assert.equal(instantOpen?.reason, null);
    const instantClosed = buildInstantNodeDetailPreview(
      samplePayload,
      { nodeMetaById: new Map(), capabilitiesById: new Map() } as never,
      50,
      new Set([0]),
      new Set(),
      [50],
      false,
    );
    assert.equal(instantClosed?.ok, false);
    assert.match(instantClosed?.reason ?? "", /Chaos/i);

    // Cluster Mastery card mode.
    const masteryDto: DaoDoClusterMasteryView = {
      cluster_id: 7,
      valid: true,
      group_id: "blade_mastery",
      group_name: "Blade Mastery",
      accent: "",
      unlocked: true,
      notable_ids: [30],
      chosen_mastery_id: null,
      chosen_mastery_name: null,
      chosen_mastery_desc: null,
      allow_reallocate: true,
      budget: 2,
      spent: 0,
      remaining_points: 2,
      options: [],
    };
    const masteryHtml = renderToStaticMarkup(
      React.createElement(DaoNodeHoverCard, {
        mode: "mastery",
        pinned: false,
        anchor: { x: 200, y: 200 },
        stageRef,
        iconsCatalog: REAL_ICONS_CATALOG,
        locale: "en",
        readOnly: false,
        busy: false,
        masteryDetail: masteryDto,
        masteryMode: true,
      }),
    );
    assert.match(masteryHtml, /data-card-mode="mastery"/);
    assert.match(masteryHtml, /pointer-events:none/);
    assert.match(masteryHtml, /Blade Mastery/);
    assert.match(masteryHtml, /Click any node in this cluster to choose a Mastery \(2 remaining\)/);

    // 301-Way node card mode.
    const wayNode: DaoWayGraphNodeDto = {
      id: 103,
      x: 0,
      y: 0,
      kind: "capstone",
      label: "Heavenly Edge",
      effect: "Sword Intent",
      effect_rule: "Each third strike ignores 30% block rating.",
      facet: "Cutting Edge",
      mods: [{ stat: "crit_damage_pct", value: 30, scope: ["sword"] }],
      mod_summaries: [],
      closes: "Disables shields",
      rivals: ["shield_way:99"],
      art_id: "heaven_cleave",
      not_run: true,
      shared_minor_source_way: "blade_path",
      open: false,
    };
    const wayHtml = renderToStaticMarkup(
      React.createElement(DaoNodeHoverCard, {
        mode: "way",
        pinned: false,
        anchor: { x: 240, y: 240 },
        stageRef,
        iconsCatalog: REAL_ICONS_CATALOG,
        locale: "en",
        readOnly: false,
        busy: false,
        wayNode,
        wayMeta: { wayId: "kiem_dao", category: "arms", element: "kim" },
        wayName: "Kiếm Đạo",
      }),
    );
    assert.match(wayHtml, /data-card-mode="way"/);
    assert.match(wayHtml, /Capstone · Cutting Edge/);
    assert.match(wayHtml, /\+30% Crit Damage \(Sword\)/);
    assert.match(wayHtml, /Each third strike ignores 30% block rating\./);
    assert.match(wayHtml, /data-testid="dao-hover-not-run-badge"/);
    assert.match(wayHtml, /Price: Disables shields/);
    assert.match(wayHtml, /Rivals: shield_way:99/);
    assert.match(wayHtml, /Shared minor already held by Blade Path/);
    assert.match(wayHtml, /Grants Art: Heaven Cleave/);
    assert.match(wayHtml, /Click to select/);
  });

  it("enforces single-surface architecture and strict static hygiene across all Dao Do files", () => {
    const screenSrc = readDao("DaoDoScreen.tsx");
    const overlaysSrc = readDao("DaoDoOverlays.tsx");
    const sceneHookSrc = readDao("use_dao_scene.ts");
    assert.doesNotMatch(screenSrc, /<TooltipLayer\b/);
    assert.doesNotMatch(screenSrc, /<DaoNodeInspector\b/);
    assert.doesNotMatch(overlaysSrc, /<DaoNodeInspector\b/);
    assert.match(screenSrc, /<DaoNodeHoverCard\b/);
    assert.match(sceneHookSrc, /hoverRoute\.length > 0 \? hoverRoute/);

    for (const file of fs.readdirSync(DAO_DIR)) {
      const raw = readDao(file);
      assert.equal(raw.includes("\r"), false, `${file} contains CR byte`);
      const loc = raw.split("\n").length;
      assert.ok(loc <= 600, `${file} LOC=${loc} exceeds 600`);
      assert.doesNotMatch(raw, /\bas any\b/, `${file} contains 'as any'`);
      assert.doesNotMatch(raw, /\b(?:rgb|rgba|hsl|hsla)\s*\(/, `${file} contains raw rgb/hsl literal`);
      assert.doesNotMatch(raw, /#[0-9a-fA-F]{3,8}\b/, `${file} contains raw hex literal`);
    }
  });
});
