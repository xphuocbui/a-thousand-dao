/**
 * Wave 15 Stage S2c (`U08`) — v1->v2 Migrated UI Contract Suite:
 * Historical Ledger Charts, 3-Generation Lineage Tree, Biography v2 & Cycle 4 Observer Polish.
 *
 * Source v1 suites:
 * - `unit/ui/ledger_charts_and_biography_v2_test.gd`
 * - `unit/ui/test_cycle4_ui_polish.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { CharacterView, FrontendBlock, WorldSummaryView } from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const SRC = path.resolve(HERE, "../src");
const assetPath = (url: string): string => path.join(REPO_ROOT, url.replace(/^\/+/, ""));

const {
  chartText,
  computeLinearXTicks,
  computeUniqueYTicks,
  fmtChartCompact,
  formatChartYear,
  readCssColor,
  toCssBgVar,
  transformChartVal,
} = await import("../src/ui/widgets/historical_chart_helpers.js");
const { HistoricalChartCanvas } = await import("../src/ui/widgets/HistoricalChartCanvas.js");
const { buildLineageGraph, classifyLineageTie } = await import(
  "../src/ui/windows/character/character_lineage.js"
);
const { LineageTreeCanvas } = await import("../src/ui/widgets/LineageTreeCanvas.js");
const { normalizePausePreset, persistObserverAutoPause } = await import(
  "../src/ui/overlays/hud_overlays_helpers.js"
);
const { ObserverSpotlightStrip } = await import("../src/ui/hud/ObserverHudSuite.js");
const { PSEUDO_LOCALE } = await import("../src/l10n/index.js");

function loadRealPortraitManifest() {
  const json = JSON.parse(
    fs.readFileSync(path.join(REPO_ROOT, "assets/portraits/portraits.json"), "utf8"),
  ) as { readonly cast: string[]; readonly type: string[] };
  return { castSet: new Set(json.cast), typeList: json.type };
}

function makeCharacterView(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p_subj",
    name: "Lâm Thanh",
    nickname: null,
    is_player: true,
    alive: true,
    age: 42,
    lifespan_max: 200,
    realm_index: 1,
    stage: 2,
    level: 22,
    tu_vi: 1400,
    dan_doc: 0,
    tam_ma: 0,
    balance_lt: 320,
    sect_id: "s1",
    sect_name: "Thiên Xu Môn",
    sect_rank: "inner",
    location_id: "l1",
    location_name: "Bạch Lộ",
    co_residing: false,
    combat_rating: 980,
    traits: [],
    stats: [],
    gear: [],
    cong_phap: [],
    known_manuals: [],
    formation: { diagram_name: "Basic", slotted_arts: 0 },
    ties: [],
    ...overrides,
  } as CharacterView;
}

describe("U08.1: Historical Chart Scaling, Tick Deduplication & Multi-Locale Formatting", () => {
  it("transforms linear and signed-log10 values safely and rejects non-finite inputs", () => {
    assert.equal(transformChartVal(0, false), 0);
    assert.equal(transformChartVal(-25, false), -25);
    assert.equal(transformChartVal(100, false), 100);

    assert.equal(transformChartVal(0, true), 0);
    assert.ok(Math.abs((transformChartVal(9, true) ?? 0) - 1) < 1e-9);
    assert.ok(Math.abs((transformChartVal(999, true) ?? 0) - 3) < 1e-9);
    assert.ok(Math.abs((transformChartVal(-99, true) ?? 0) + 2) < 1e-9, "negative signed-log10 is symmetric");

    assert.equal(transformChartVal(Number.NaN, false), null);
    assert.equal(transformChartVal(Number.POSITIVE_INFINITY, true), null);
    assert.equal(transformChartVal(Number.NEGATIVE_INFINITY, true), null);

    assert.equal(toCssBgVar("--ttd-jade"), "var(--ttd-jade)");
    assert.equal(toCssBgVar("var(--ttd-jade)"), "var(--ttd-jade)");
    assert.equal(readCssColor(null, "--ttd-jade", "CanvasText"), "CanvasText");
  });

  it("formats compact Y values and year labels across EN, VI, ZH_CN, and en_PSEUDO", () => {
    assert.equal(formatChartYear(200, "en"), "Y200");
    assert.equal(formatChartYear(200, "vi"), "Năm 200");
    assert.equal(formatChartYear(200, "zh_CN"), "200年");
    assert.ok(formatChartYear(200, PSEUDO_LOCALE).length > "Y200".length);
    assert.equal(chartText("vi", "Linear", "Tuyến tính", "线性"), "Tuyến tính");
    assert.equal(chartText("zh_CN", "Linear", "Tuyến tính", "线性"), "线性");

    // EN compact suffixes
    assert.equal(fmtChartCompact(12_500, "en"), "12.5k");
    assert.equal(fmtChartCompact(2_400_000, "en"), "2.4M");
    assert.equal(fmtChartCompact(1_500_000_000, "en"), "1.5B");
    assert.equal(fmtChartCompact(-15_000, "en"), "-15.0k");

    // VI compact suffixes
    assert.equal(fmtChartCompact(12_500, "vi"), "12.5 N");
    assert.equal(fmtChartCompact(2_400_000, "vi"), "2.4 Tr");
    assert.equal(fmtChartCompact(1_500_000_000, "vi"), "1.5 Tỷ");

    // ZH_CN compact suffixes
    assert.equal(fmtChartCompact(12_500, "zh_CN"), "1.3万");
    assert.equal(fmtChartCompact(250_000_000, "zh_CN"), "2.5亿");

    // Sub-integer narrow span precision
    assert.equal(fmtChartCompact(0.25, "en", true), "0.25");
    assert.equal(fmtChartCompact(3.5, "en", true), "3.5");
  });

  it("computes deduplicated Y ticks (linear & signed-log10) and evenly spaced linear-year X ticks", () => {
    const narrowTicks = computeUniqueYTicks(0, 2, false, "en", 4);
    const narrowLabels = narrowTicks.map((t) => t.label);
    assert.equal(new Set(narrowLabels).size, narrowLabels.length, "Y tick labels must be strictly unique");
    assert.ok(narrowLabels.includes("0.5"), "narrow span preserves sub-integer ticks");

    // High-realm / wide dynamic range signed-log10 ticks stay legible across 0..10^4 (10^4 - 1 = 9,999)
    const logTicks = computeUniqueYTicks(0, 4, true, "en", 4);
    assert.equal(logTicks.length, 5);
    assert.equal(logTicks[0]?.label, "0");
    assert.equal(logTicks[4]?.label, "9,999");
    const logTicks100k = computeUniqueYTicks(0, 5, true, "en", 5);
    assert.equal(logTicks100k[5]?.label, "100.0k");

    // Negative-to-positive signed-log10 span
    const signedTicks = computeUniqueYTicks(-2, 4, true, "en", 4);
    assert.equal(new Set(signedTicks.map((t) => t.label)).size, signedTicks.length);
    assert.ok(signedTicks[0]!.label.startsWith("-"));

    // Linear year X ticks (never index-based)
    assert.deepEqual(computeLinearXTicks(200, 200), [200]);
    assert.deepEqual(computeLinearXTicks(200, 202, 6), [200, 201, 202]);
    assert.deepEqual(computeLinearXTicks(200, 300, 6), [200, 220, 240, 260, 280, 300]);
  });

  it("renders HistoricalChartCanvas cleanly via SSR with era bands, log toggle, and zero raw #hex", () => {
    const html = renderToStaticMarkup(
      createElement(HistoricalChartCanvas, {
        title: "High Realms Population",
        years: [200, 210, 220, 230],
        resolutions: [1, 5, 5, 1],
        eras: [{ id: "e1", label: "Golden Era", startYear: 200, endYear: 220 }],
        series: [
          { id: "na", label: "Nascent Soul", colorVar: "--ttd-brass-bright", values: [2, 3, 5, 6], marker: "diamond" },
          { id: "ht", label: "Deity Trans.", colorVar: "--ttd-crimson-lacquer", values: [0, 1, 1, 2], stroke: "dashed" },
        ],
        locale: "en",
      }),
    );
    assert.ok(html.includes("High Realms Population"));
    assert.ok(html.includes("Nascent Soul") && html.includes("Deity Trans."));
    assert.ok(html.includes("5-year buckets"), "resolutions >= 5 displays 5-year bucket hint");

    const canvasSrc = fs.readFileSync(path.join(SRC, "ui/widgets/HistoricalChartCanvas.tsx"), "utf8");
    const helpersSrc = fs.readFileSync(path.join(SRC, "ui/widgets/historical_chart_helpers.ts"), "utf8");
    assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(canvasSrc), false, "HistoricalChartCanvas must have zero raw #hex");
    assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(helpersSrc), false, "historical_chart_helpers must have zero raw #hex");
  });
});

describe("U08.2: 3-Generation Lineage Tree Classification, Portrait Fidelity & Rendering", () => {
  it("classifies blood and Sư Môn ties accurately across EN and Vietnamese diacritics", () => {
    assert.deepEqual(classifyLineageTie("grandmaster"), { branch: "su_mon", generation: "grand", parentToChild: true });
    assert.deepEqual(classifyLineageTie("ancestor"), { branch: "blood", generation: "grand", parentToChild: true });
    assert.deepEqual(classifyLineageTie("master"), { branch: "su_mon", generation: "parent", parentToChild: true });
    assert.deepEqual(classifyLineageTie("mentor"), { branch: "su_mon", generation: "parent", parentToChild: true });
    assert.deepEqual(classifyLineageTie("disciple"), { branch: "su_mon", generation: "child", parentToChild: false });
    assert.deepEqual(classifyLineageTie("su_do"), { branch: "su_mon", generation: "self", parentToChild: false });
    assert.deepEqual(classifyLineageTie("Sư Đồ"), { branch: "su_mon", generation: "self", parentToChild: false });
    assert.deepEqual(classifyLineageTie("father"), { branch: "blood", generation: "parent", parentToChild: true });
    assert.deepEqual(classifyLineageTie("mother"), { branch: "blood", generation: "parent", parentToChild: true });
    assert.deepEqual(classifyLineageTie("daughter"), { branch: "blood", generation: "child", parentToChild: false });
    assert.deepEqual(classifyLineageTie("dao_lu"), { branch: "blood", generation: "self", parentToChild: false });
    assert.deepEqual(classifyLineageTie("ket_nghia"), { branch: "blood", generation: "self", parentToChild: false });

    // Non-lineage social/hostile ties are excluded from lineage tree
    assert.equal(classifyLineageTie("rival"), null);
    assert.equal(classifyLineageTie("enmity"), null);
    assert.equal(classifyLineageTie("friend"), null);
    assert.equal(classifyLineageTie("feud"), null);
  });

  it("builds 3-generation lineage graph with subject parity, dedup, directed edges, and real disk portraits", () => {
    const manifest = loadRealPortraitManifest();
    const mkTie = (targetId: string, targetName: string, relation: string, score: number) => ({
      target_id: targetId,
      target_name: targetName,
      relation,
      score,
      pinned: false,
      age: 40,
      realm_index: 2,
      alive: true,
      sex: "m",
    });
    const charView = makeCharacterView({
      ties: [
        mkTie("p_gm", "Tổ Sư Hàn", "grandmaster", 85),
        mkTie("p_m", "Thẩm sư phụ", "master", 92),
        mkTie("p_f", "Lâm Phụ", "father", 80),
        mkTie("p_d", "Tô Tiểu Đệ", "disciple", 70),
        mkTie("p_d", "Tô Tiểu Đệ", "su_do", 70),
        mkTie("p_subj", "Lâm Thanh", "kin", 100),
        mkTie("p_foe", "Ma Đầu", "enmity", -90),
      ],
    });
    const { nodes, edges } = buildLineageGraph(charView, "en", manifest);
    assert.equal(nodes.length, 5, "subject + 4 unique lineage relatives (duplicate & self & enmity skipped)");
    assert.equal(nodes[0]?.isSubject, true);
    assert.equal(nodes[0]?.branch, "subject");
    assert.equal(nodes[0]?.generation, "self");

    // Directed multi-generation parent -> child edge semantics (grandmaster -> master -> subject)
    const edgePairs = edges.map((e) => `${e.fromId}->${e.toId}:${e.branch}`);
    assert.ok(edgePairs.includes("p_gm->p_m:su_mon"));
    assert.ok(edgePairs.includes("p_m->p_subj:su_mon"));
    assert.ok(edgePairs.includes("p_f->p_subj:blood"));
    assert.ok(edgePairs.includes("p_subj->p_d:su_mon"));

    // Every resolved portrait is a real webp portrait on disk (no silhouette fallback)
    for (const node of nodes) {
      assert.ok(node.portraitUrl !== undefined && node.portraitUrl.endsWith(".webp"), `Expected real portrait webp for ${node.id}: ${node.portraitUrl}`);
      assert.ok(fs.existsSync(assetPath(node.portraitUrl)), `Resolved portrait missing on disk: ${node.portraitUrl}`);
    }
  });

  it("renders LineageTreeCanvas with filter controls, solid blood vs dashed su_mon edges, and >8 row overflow badge", () => {
    const manifest = loadRealPortraitManifest();
    const manyDisciples = Array.from({ length: 10 }, (_, idx) => ({
      target_id: `p_disc_${idx}`,
      target_name: `Đệ Tử ${idx + 1}`,
      relation: "disciple",
      score: 50 + idx,
      pinned: false,
      age: 22,
      realm_index: 0,
      alive: true,
      sex: idx % 2 === 0 ? "m" : "f",
    }));
    const charView = makeCharacterView({
      ties: [
        { target_id: "p_father", target_name: "Lâm Phụ", relation: "father", score: 80, pinned: false, age: 70, realm_index: 2, alive: true, sex: "m" },
        ...manyDisciples,
      ],
    });
    const { nodes, edges } = buildLineageGraph(charView, "vi", manifest);
    const html = renderToStaticMarkup(
      createElement(LineageTreeCanvas, {
        nodes,
        edges,
        locale: "vi",
        onSelectPerson: () => undefined,
      }),
    );
    assert.ok(html.includes("lineage-tree-canvas"));
    assert.ok(html.includes("Huyết mạch") && html.includes("Sư môn"));
    assert.ok(html.includes("100%"));
    assert.ok(html.includes("+2"), "10 disciples in child row shows +2 overflow badge beyond MAX_VISIBLE_PER_ROW=8");

    const treeSrc = fs.readFileSync(path.join(SRC, "ui/widgets/LineageTreeCanvas.tsx"), "utf8");
    assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(treeSrc), false, "LineageTreeCanvas must have zero raw #hex");
    assert.equal(treeSrc.includes("WorldDB"), false, "ADR-0006: zero WorldDB in LineageTreeCanvas");
  });
});

describe("U08.3: Cycle 4 Observer Auto-Pause Preset, Rollback Toast & EN Spotlight Parity", () => {
  it("normalizes pause presets cleanly with story default and rolls back on persist failure", async () => {
    assert.equal(normalizePausePreset("quiet"), "quiet");
    assert.equal(normalizePausePreset("everything"), "everything");
    assert.equal(normalizePausePreset("story"), "story");
    assert.equal(normalizePausePreset("bogus"), "story");
    assert.equal(normalizePausePreset(undefined), "story");

    const prevWin = (globalThis as { window?: unknown }).window;
    const toasts: unknown[] = [];
    (globalThis as { window?: unknown }).window = {
      dispatchEvent(ev: CustomEvent) {
        toasts.push(ev.detail);
        return true;
      },
    };
    try {
      let rolledBack = false;
      const summary = {
        frontend: {
          observer_auto_pause: { preset: "story", spoiler_safe_duels: true },
        },
      } as WorldSummaryView;
      await persistObserverAutoPause(
        summary,
        { ...(summary.frontend.observer_auto_pause as FrontendBlock["observer_auto_pause"]), preset: "quiet" },
        () => {
          rolledBack = true;
        },
        async () => {
          throw new Error("sim_busy");
        },
      );
      assert.equal(rolledBack, true, "failed auto-pause persist must invoke rollback callback");
      assert.equal(toasts.length, 1, "failed auto-pause persist emits warning toast");
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }
  });

  it("renders ObserverSpotlightStrip in EN without leaking Vietnamese realm labels", () => {
    const html = renderToStaticMarkup(
      createElement(ObserverSpotlightStrip, {
        entries: [
          { pid: "p1", name: "Lin Xuan", realmLabel: "Golden Core · Mid", alive: true },
          { pid: "p2", name: "Su Qing", realmLabel: "Nascent Soul · Early", alive: true },
        ],
        locale: "en",
        onFollow: () => undefined,
        onInspect: () => undefined,
      }),
    );
    assert.ok(html.includes("Golden Core") && html.includes("Nascent Soul"));
    for (const viLeak of ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"]) {
      assert.equal(html.includes(viLeak), false, `EN spotlight leaked VI realm token: ${viLeak}`);
    }
  });
});
