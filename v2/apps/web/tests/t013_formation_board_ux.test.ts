/**
 * T-013 (`RC24-097`, `#62`): Formation Board live locks, `formation_power_pct` scaling, `-X.Xs` feed labels,
 * clean art and guard labels, the 50-diagram filter, the Raise Level preview, and the map exit / Escape unwind.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { DiagramSlotDto, DiagramSummaryDto, FormationBoardView } from "@ttd/bridge-types";
import type { DiagramVisualCatalogEntry } from "../src/ui/windows/fight/formation_figures.js";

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
    if (url.startsWith("file:") && url.endsWith(".css")) {
      return { format: "module", source: "export default {};", shortCircuit: true };
    }
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      let raw = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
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
const readData = (name: string): unknown => JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/data", name), "utf8"));

const { FormationCanvasSvg } = await import("../src/ui/windows/fight/FormationCanvasSvg.js");
const { FormationDiagramList } = await import("../src/ui/windows/fight/FormationDiagramList.js");
const { FormationRaisePanel } = await import("../src/ui/windows/fight/FormationRaisePanel.js");
const { FightDuelHeader } = await import("../src/ui/windows/fight/FightDuelHeader.js");
const { buildDiagramGeometry } = await import("../src/ui/windows/fight/formation_figures.js");
const { trFight } = await import("../src/ui/windows/fight/fight_l10n.js");
const { getWindowL10n } = await import("../src/ui/components/window_runtime.js");
const helpers = await import("../src/ui/windows/fight/formation_board_helpers.js");
const progression = await import("../src/ui/windows/fight/formation_progression.js");
const { bindFormationEscStep, unwindFormationEsc } = await import("../src/ui/windows/fight/formation_esc.js");
const tooltips = await import("../src/ui/components/WindowTooltipPortal.js");

const diagramsJson = readData("crafting_diagrams.json") as { readonly diagrams: readonly DiagramVisualCatalogEntry[] };
const CFG = progression.parseFormationProgressionConfig(diagramsJson, readData("events_budgets.json"))!;
const CATALOG = new Map(diagramsJson.diagrams.map((d) => [d.id, d]));
const SUMMARIES: readonly DiagramSummaryDto[] = diagramsJson.diagrams.map((d) => ({
  id: d.id, name: d.name, grade: d.grade, realm_min: 0, skill_min: 0, unlocked: d.id === "truong_xa", slot_count: d.nodes.length,
}));

/** The view the host builds for `diagramId` at effective `level` (`views/fight.rs::build_diagram_slots`). */
function boardAt(diagramId: string, level: number, realm = 0, powerPct = 0, arts: readonly (string | null)[] = []): FormationBoardView {
  const entry = CATALOG.get(diagramId)!;
  const isOpen = (part: { readonly unlock?: number }): boolean => (part.unlock ?? 1) <= level;
  const slots: DiagramSlotDto[] = entry.nodes.map((nd, i) => ({
    slot_index: i,
    polarity: nd.polarity === "+" ? "plus" : nd.polarity === "-" ? "minus" : "cond",
    condition: null, art_id: arts[i] ?? null, art_name: arts[i] ?? null,
    feeds_to: entry.links.filter((l) => l.kind === "feed" && isOpen(l) && l.from === i + 1).map((l) => l.to! - 1),
    open: isOpen(nd), unlock_level: nd.unlock ?? 1,
  }));
  return {
    person_id: "p1", preset_slot: "default", active_diagram_id: diagramId, lay_mode: "auto",
    stone_fuel_cost: progression.computeDiagramFuel(CFG, entry.grade, level, entry.nodes.filter(isOpen).length, realm),
    qi_reserve_share: 0.02, diagrams: [...SUMMARIES], slots, art_pool: [], armed_belt_pills: [],
    si_available_tags: [], prep_choices: [], formation_power_pct: powerPct,
  };
}

function renderCanvas(view: FormationBoardView, strength: number | null, known = true): string {
  const summary = SUMMARIES.find((d) => d.id === view.active_diagram_id)!;
  return renderToStaticMarkup(createElement(FormationCanvasSvg, {
    view, activeDiag: { ...summary, unlocked: known }, catalogEntry: CATALOG.get(summary.id)!, preset: "default",
    safeSlotIndex: 0, locale: "en", strength, onSelectSlot: () => undefined,
  }));
}

const lockedSlots = (html: string): string[] => [...html.matchAll(/formation-node-locked-(\d+)/g)].map((m) => m[1]!);

describe("T-013 live slot locks and scaled values", () => {
  it("locks exactly the slots the host reports closed, with their own unlock level", () => {
    const html = renderCanvas(boardAt("truong_xa", 1, 0, 0, ["a1"]), 1);
    assert.deepEqual(lockedSlots(html), ["2", "3"]);
    assert.match(html, /Opens at level 2/);
    assert.match(html, /Opens at level 3/);
    assert.match(html, /1\/2 slots/, "the badge counts open slots, not all four");
    assert.match(html, /formation-node-warning-1/);
    assert.doesNotMatch(html, /formation-node-warning-2/, "a closed slot is not an empty-slot warning");
    assert.deepEqual(lockedSlots(renderCanvas(boardAt("truong_xa", 3), 1)), []);
  });

  it("locks every slot of a diagram the character has not learned", () => {
    const html = renderCanvas(boardAt("truong_xa", 3), 1, false);
    assert.deepEqual(lockedSlots(html), ["0", "1", "2", "3"]);
    assert.match(html, /Not learned/);
  });

  it("shows formation_power_pct and the real strength in the badge", () => {
    const html = renderCanvas(boardAt("truong_xa", 1, 0, 24), 1.24);
    assert.match(html, /Formation Power \+24% · ×1\.24/);
    assert.match(renderCanvas(boardAt("truong_xa", 1, 0, 24), null), /Formation Power \+24% · 0\/2 slots/);
  });

  it("labels feeds as a negative cooldown cut scaled by strength", () => {
    assert.equal(helpers.formatFeedReduction(0.8, 1), "-0.8s");
    assert.equal(helpers.formatFeedReduction(0.8, 2.5), "-2.0s");
    const html = renderCanvas(boardAt("truong_xa", 1), 1.5);
    assert.match(html, /formation-feed-pill-1-0[\s\S]*?>-1\.2s</);
    assert.doesNotMatch(html, />\+\d+\.\ds</);
  });

  it("scales benefits but never a drawback in a node's rule words", () => {
    const nodes = CATALOG.get("truong_xa")!.nodes;
    assert.equal(helpers.describeNodeRule(nodes[0], 1.5), "+21% damage (heavy arts)");
    assert.equal(helpers.describeNodeRule(nodes[3], 1.5), "+12% art cost");
    for (const d of diagramsJson.diagrams) {
      for (const nd of d.nodes) {
        const words = helpers.describeNodeRule(nd, 1);
        assert.ok(words.length > 0 && !/[{}_]|undefined|NaN/.test(words), `${d.id}: ${words}`);
      }
    }
  });
});

describe("T-013 level, strength and Raise preview", () => {
  it("matches the F1-F3 formulas of the Rust host", () => {
    assert.equal(progression.computeDiagramStrength(CFG, 0, 1, 0), 1);
    assert.equal(progression.computeDiagramStrength(CFG, 2, 3, 20).toFixed(4), (1.3 * 1.25 ** 2 * 1.2).toFixed(4));
    assert.equal(progression.computeDiagramStrength(CFG, 4, 5, 400), 8);
    assert.equal(progression.computeDiagramRaiseCost(CFG, 0, 2), 80);
    assert.equal(progression.computeDiagramRaiseCost(CFG, 2, 4), Math.round(4500 * 1.8 ** 2));
    assert.equal(progression.parseFormationProgressionConfig({}, {}), null);
  });

  it("reads the level back from locks, feeds and fuel, and never excludes the true one", () => {
    let exact = 0;
    let total = 0;
    for (const d of diagramsJson.diagrams) {
      for (let level = 1; level <= (d.max_level ?? 1); level += 1) {
        const got = progression.resolveFormationLevel(boardAt(d.id, level, 4), d, CFG, 4)!;
        assert.ok(got.min <= level && level <= got.max, `${d.id} L${level}`);
        total += 1;
        exact += got.min === got.max ? 1 : 0;
      }
    }
    assert.equal(exact, total, "fuel at the top realm separates every level");
    const vague = progression.resolveFormationLevel(boardAt("ngu_hanh", 2, 2), CATALOG.get("ngu_hanh")!, CFG, null)!;
    assert.deepEqual([vague.min, vague.max], [1, 3], "without the realm only the level-4 links narrow it");
  });

  it("previews strength, new slot, link and cost of the next level", () => {
    const view = boardAt("truong_xa", 1);
    const entry = CATALOG.get("truong_xa")!;
    const preview = progression.buildRaisePreview(view, entry, CFG, 0);
    assert.equal(preview.state, "raise");
    assert.deepEqual([preview.openNow, preview.openNext, preview.newLinks], [2, 3, 1]);
    assert.deepEqual(preview.newSlots, [2]);
    const render = (p: typeof preview): string => renderToStaticMarkup(createElement(FormationRaisePanel, {
      preview: p, entry, locale: "en", disabled: false, onRaise: () => undefined,
    }));
    const html = render(preview);
    assert.match(html, /Raise to level 2 · 80 LT/);
    assert.match(html, /×1\.00 → <strong[^>]*>×1\.25/);
    assert.match(html, /Opens slot 3: \+13% art speed/);
    const maxed = progression.buildRaisePreview(boardAt("truong_xa", 3), entry, CFG, 0);
    assert.equal(maxed.state, "maxed");
    assert.match(render(maxed), /<button[^>]*disabled=""[^>]*>Highest level reached/);
    assert.doesNotMatch(render(maxed), /formation-raise-preview/);
  });
});

describe("T-013 P1 regression: the host's active_diagram_level settles Realm 0 (RC-W3CL04-01)", () => {
  const hostBoard = (id: string, level: number): FormationBoardView => ({ ...boardAt(id, level, 0), active_diagram_level: level });
  const panel = (id: string, preview: ReturnType<typeof progression.buildRaisePreview>): string => renderToStaticMarkup(createElement(FormationRaisePanel, {
    preview, entry: CATALOG.get(id)!, locale: "en", disabled: false, onRaise: () => undefined,
  }));

  it("shows tho_bich L3/3 as maxed at its real strength", () => {
    const view = hostBoard("tho_bich", 3);
    assert.equal(view.stone_fuel_cost, 1);
    const preview = progression.buildRaisePreview(view, CATALOG.get("tho_bich")!, CFG, 0);
    assert.equal(preview.state, "maxed");
    assert.deepEqual(preview.level, { min: 3, max: 3, maxLevel: 3 });
    assert.equal(preview.strengthNow.toFixed(2), "1.56");
    const html = panel("tho_bich", preview);
    assert.match(html, /Level 3 of 3/);
    assert.match(html, /<button[^>]*disabled=""[^>]*>Highest level reached/);
    const canvas = renderCanvas(view, preview.strengthNow);
    assert.match(canvas, /×1\.56/);
    assert.doesNotMatch(canvas, /≥ ×/);
  });

  it("previews tam_tai L2/5 to level 3 with and without a known realm", () => {
    for (const realm of [0, null]) {
      const preview = progression.buildRaisePreview(hostBoard("tam_tai", 2), CATALOG.get("tam_tai")!, CFG, realm);
      assert.equal(preview.state, "raise");
      assert.equal(preview.nextLevel, 3);
      assert.deepEqual([preview.strengthNow.toFixed(2), preview.strengthNext.toFixed(2)], ["1.25", "1.56"]);
      const html = panel("tam_tai", preview);
      assert.match(html, /formation-raise-preview/);
      assert.match(html, /Level 2 of 5/);
      assert.match(html, /Raise to level 3 · 144 LT/);
    }
  });

  it("settles all 204 states, including the 63 inference cannot at Realm 0", () => {
    let total = 0;
    const ambiguous = { realm0: 0, noRealm: 0 };
    for (const d of diagramsJson.diagrams) {
      const maxLevel = d.max_level ?? 1;
      for (let level = 1; level <= maxLevel; level += 1) {
        total += 1;
        for (const realm of [0, null]) {
          const legacy = progression.buildRaisePreview(boardAt(d.id, level, 0), d, CFG, realm);
          if (legacy.state === "unknown") ambiguous[realm === null ? "noRealm" : "realm0"] += 1;
          const preview = progression.buildRaisePreview(hostBoard(d.id, level), d, CFG, realm);
          assert.deepEqual(preview.level, { min: level, max: level, maxLevel }, `${d.id} L${level}`);
          assert.equal(preview.state, level === maxLevel ? "maxed" : "raise", `${d.id} L${level}`);
          assert.equal(preview.strengthNow, progression.computeDiagramStrength(CFG, d.grade, level, 0));
        }
      }
    }
    assert.deepEqual([total, ambiguous.realm0, ambiguous.noRealm], [204, 63, 183]);
  });

  it("falls back to inference without the field and never exceeds the diagram's own maximum", () => {
    const entry = CATALOG.get("tho_bich")!;
    const legacy = boardAt("tho_bich", 3, 0);
    for (const view of [legacy, ...[null, Number.NaN, 0].map((bad) => ({ ...legacy, active_diagram_level: bad }))]) {
      assert.deepEqual(progression.resolveFormationLevel(view, entry, CFG, 0), { min: 1, max: 3, maxLevel: 3 });
    }
    assert.equal(progression.resolveFormationLevel({ ...hostBoard("tho_bich", 3), active_diagram_level: 9 }, entry, CFG, 0)?.max, 3);
  });

  it("keeps strength finite and feed labels negative on bad power values", () => {
    assert.equal(progression.computeDiagramStrength(CFG, 0, 1, Number.NaN), 1);
    assert.equal(progression.computeDiagramStrength(CFG, 0, Number.NaN, 0), 1);
    for (const power of [-150, Number.NaN]) {
      const html = renderCanvas(boardAt("truong_xa", 1, 0, power), null);
      assert.match(html, />-\d+\.\ds</);
      assert.doesNotMatch(html, /--\d|NaN/);
    }
  });
});

describe("T-013 feed pill layout (RC-W3CL04-02)", () => {
  type Pill = { readonly key: string; readonly x: number; readonly y: number };
  const layout = (id: string, isEmpty: (slot: number) => boolean): readonly Pill[] => {
    const entry = CATALOG.get(id)!;
    const { slots } = boardAt(id, entry.max_level ?? 1);
    const empty = new Set(slots.map((s) => s.slot_index).filter(isEmpty));
    return helpers.layoutFeedPills(slots, buildDiagramGeometry(entry, slots).nodeCoords, empty);
  };
  const FILLS: readonly ((slot: number) => boolean)[] = [() => true, () => false, (i) => i % 2 === 0, (i) => i % 2 === 1];

  it("never overlaps two pills or leaves the board on any diagram", () => {
    let pairs = 0;
    for (const d of diagramsJson.diagrams) {
      for (const [mode, fill] of FILLS.entries()) {
        const pills = layout(d.id, fill);
        for (const [i, a] of pills.entries()) {
          assert.ok(a.x >= 17 && a.x <= 503 && a.y >= 9 && a.y <= 363, `${d.id}/${mode} ${a.key} is off the board`);
          for (const b of pills.slice(i + 1)) {
            pairs += 1;
            assert.ok(Math.abs(a.x - b.x) >= 34 || Math.abs(a.y - b.y) >= 16, `${d.id}/${mode}: ${a.key} covers ${b.key}`);
          }
        }
      }
    }
    assert.equal(pairs, 1056);
  });

  it("splits mutual pairs and leaves a one-way chain where it was", () => {
    const [ab, ba] = layout("luong_nghi", () => true);
    assert.ok(Math.hypot(ab!.x - ba!.x, ab!.y - ba!.y) > 50);
    const entry = CATALOG.get("truong_xa")!;
    const { slots } = boardAt("truong_xa", 3);
    const { nodeCoords } = buildDiagramGeometry(entry, slots);
    const pills = layout("truong_xa", () => true);
    assert.deepEqual(pills.map((p) => p.key), ["1-0", "2-1", "3-2"]);
    for (const p of pills) {
      const [from, to] = p.key.split("-").map((n) => nodeCoords.get(Number(n))!);
      assert.ok(Math.abs(p.x - (from!.x + to!.x) / 2) < 1e-9 && Math.abs(p.y - ((from!.y + to!.y) / 2 - 10)) < 1e-9, p.key);
    }
  });

  it("draws the pills where the layout puts them", () => {
    const html = renderCanvas(boardAt("bat_quai", CATALOG.get("bat_quai")!.max_level ?? 1), 1);
    const boxes = [...html.matchAll(/formation-feed-pill-([\d-]+)"><rect x="([-\d.]+)" y="([-\d.]+)"/g)];
    assert.ok(boxes.length > 1);
    const want = new Map(layout("bat_quai", () => true).map((p) => [p.key, p]));
    for (const [, key, x, y] of boxes) {
      assert.ok(Math.abs(Number(x) + 17 - want.get(key!)!.x) < 1e-6 && Math.abs(Number(y) + 9 - want.get(key!)!.y) < 1e-6, key);
    }
  });
});

describe("T-013 rule words follow the board's locale (RC-W3CL04-04)", () => {
  const rules = diagramsJson.diagrams.flatMap((d) => d.nodes);
  const TAGS = [...new Set(rules.flatMap((nd) => [...(nd.rule?.scope ?? []), ...(nd.rule?.tag === undefined ? [] : [nd.rule.tag])]))];

  it("has no English word in any Vietnamese or Chinese rule, with no catalog loaded", () => {
    assert.equal(TAGS.length, 24);
    const vi = rules.map((nd) => helpers.describeNodeRule(nd, 1, "vi"));
    const zh = rules.map((nd) => helpers.describeNodeRule(nd, 1, "zh_CN"));
    for (const words of zh) assert.ok(words.length > 0 && !/[A-Za-z{}_]/.test(words), words);
    const english = new RegExp(`\\b(${TAGS.join("|")}|arts|damage|speed|cost|holds|until|fires|your|foe)\\b`, "i");
    for (const words of vi) assert.ok(words.length > 0 && !english.test(words) && !/[{}_]/.test(words), words);
    assert.equal(helpers.describeNodeRule(CATALOG.get("truong_xa")!.nodes[0], 1.5, "en"), "+21% damage (heavy arts)");
    assert.equal(helpers.describeNodeRule(CATALOG.get("truong_xa")!.nodes[0], 1.5, "vi"), "+21% sát thương (chiêu trọng kích)");
    assert.equal(helpers.describeNodeRule(CATALOG.get("truong_xa")!.nodes[0], 1.5, "zh_CN"), "+21% 伤害（重击法术）");
  });

  it("carries the locale into the Raise panel and the node tooltip", () => {
    const entry = CATALOG.get("truong_xa")!;
    const preview = progression.buildRaisePreview(boardAt("truong_xa", 1), entry, CFG, 0);
    const html = renderToStaticMarkup(createElement(FormationRaisePanel, { preview, entry, locale: "vi", disabled: false, onRaise: () => undefined }));
    assert.match(html, /Mở ô 3: \+13% tốc độ chiêu thức/);
    const src = fs.readFileSync(path.join(HERE, "../src/ui/windows/fight/FormationCanvasSvg.tsx"), "utf8");
    assert.match(src, /describeNodeRule\(rawNd, scale, locale\)/);
  });

  it("uses the catalog template only while the catalog speaks that locale", () => {
    const store = getWindowL10n();
    const before = store.activeLocale();
    const node = CATALOG.get("truong_xa")!.nodes[0];
    try {
      store.registerPoSource("vi", 'msgid "ui.formation.rule.mod_scoped"\nmsgstr "{stat} {val} cho {tags}"\n');
      store.setLocale("vi");
      assert.equal(helpers.describeNodeRule(node, 1, "vi"), "sát thương +14% cho trọng kích");
      assert.equal(helpers.describeNodeRule(node, 1, "en"), "+14% damage (heavy arts)");
      assert.equal(trFight("en", "a", "b", "c"), "a");
    } finally {
      store.registerPoSource("vi", "");
      store.setLocale(before);
    }
  });
});

describe("T-013 clean labels", () => {
  it("omits the empty element instead of printing `(, 3.0s)`", () => {
    assert.equal(helpers.formatArtOptionLabel({ name: "Iron Body", element: "", cooldown_s: 3 }, "en"), "Iron Body (3.0s)");
    assert.equal(helpers.formatArtOptionLabel({ name: "Gate Hammer", element: "earth", cooldown_s: 6 }, "en"), "Gate Hammer (Earth, 6.0s)");
    assert.equal(helpers.formatArtOptionLabel({ name: "Quan Chùy", element: "earth", cooldown_s: 6 }, "vi"), "Quan Chùy (Thổ, 6.0s)");
  });

  it("offers HP 50% once but keeps a saved hp_lt_50 guard selectable", () => {
    const fifty = (current: string): readonly string[] => helpers.guardModeChoices(current).filter((g) => g.endsWith("_50"));
    assert.deepEqual(fifty("auto"), ["hp_le_50"]);
    assert.deepEqual(fifty("hp_lt_50"), ["hp_lt_50"]);
    assert.ok(helpers.guardModeChoices("custom_guard").includes("custom_guard"));
    const labels = helpers.guardModeChoices("auto").map((g) => helpers.formatGuardModeLabel(g, "en"));
    assert.equal(new Set(labels).size, labels.length);
    assert.equal(helpers.CONDITIONS.filter((c) => c.endsWith("_50")).length, 1);
  });
});

describe("T-013 diagram filter", () => {
  const ids = (query: string, known = false): string[] => helpers.filterDiagrams(SUMMARIES, CATALOG, query, known).map((d) => d.id);

  it("matches English, unaccented Vietnamese, idea words, grade, and known-only", () => {
    assert.equal(ids("").length, 50);
    assert.deepEqual(ids("five phases"), ["ngu_hanh"]);
    assert.ok(ids("Ngũ Hành").includes("ngu_hanh") && ids("ngu hanh").includes("ngu_hanh"));
    assert.ok(ids("overcoming").includes("ngu_hanh"));
    assert.deepEqual(ids("g2"), SUMMARIES.filter((d) => d.grade === 2).map((d) => d.id));
    assert.deepEqual(ids("", true), ["truong_xa"]);
    assert.deepEqual(ids("five phases", true), []);
  });

  it("renders all 50 rows with an IME-safe search and slot counts that do not read as seconds", () => {
    const html = renderToStaticMarkup(createElement(FormationDiagramList, {
      diagrams: SUMMARIES, catalog: CATALOG, activeDiagramId: "truong_xa", locale: "en", disabled: false, onSelect: () => undefined,
    }));
    assert.equal([...html.matchAll(/data-testid="btn-diagram-(?!known)/g)].length, 50);
    assert.match(html, /input-diagram-search/);
    assert.match(html, /G0 · 4 slots/);
    const { id, name: long } = SUMMARIES.find((d) => d.name === "Seven Stars of the Northern Dipper")!;
    const row = html.slice(html.indexOf(`data-testid="btn-diagram-${id}"`)).split("</button>")[0]!;
    assert.match(row, /<span style="[^"]*min-width:0;flex:1 1 auto/);
    assert.match(row, new RegExp(`<span title="${long}" style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0">${long}</span>`));
  });
});

describe("T-013 Back to Map and Escape unwind", () => {
  const cleanups: (() => void)[] = [];
  afterEach(() => { for (const fn of cleanups.splice(0)) fn(); tooltips.closeAllWindowTooltips(); });

  const renderHeader = (tab: "fight" | "formation", durationSec: number): string => renderToStaticMarkup(createElement(FightDuelHeader, {
    lang: "en", isReplayView: false, durationSec, isEnded: false, playing: false, tab, centerHeadline: "A vs B",
    canRunNewDuel: true, showDevControls: false, onToggleTab: () => undefined, onBackToFightTab: () => undefined, onRunNewDuel: () => undefined,
  }));

  it("offers Back to Map on the Formation tab, and the replay only when there is one", () => {
    assert.match(renderHeader("formation", 10), /btn-formation-back-map[\s\S]*btn-tab-fight/);
    assert.match(renderHeader("formation", 0), /btn-formation-back-map/);
    assert.doesNotMatch(renderHeader("formation", 0), /btn-tab-fight/);
    assert.doesNotMatch(renderHeader("fight", 10), /btn-formation-back-map/);
  });

  it("disables the Formation tab button when no fight is behind the board (RC-W3CL04-05)", () => {
    const tabButton = (tab: "fight" | "formation", sec: number): string =>
      /<button[^>]*data-testid="btn-tab-formation"[^>]*>/.exec(renderHeader(tab, sec))![0];
    assert.match(tabButton("formation", 0), /disabled=""/);
    assert.doesNotMatch(tabButton("formation", 10), /disabled/);
    assert.doesNotMatch(tabButton("fight", 0), /disabled/);
  });

  it("takes one layer per Escape: tooltip, newest step, then the fight or the map", () => {
    const seen: string[] = [];
    const press = (hasFight: boolean): string => unwindFormationEsc({ hasFight, toFight: () => seen.push("fight"), toMap: () => seen.push("map") });
    const closeTooltip = (): boolean => { const was = tooltips.isWindowTooltipOpen(); tooltips.closeWindowTooltipTop(); return was; };
    let filtered = true;
    cleanups.push(bindFormationEscStep(() => { const was = filtered; filtered = false; return was; }));
    cleanups.push(bindFormationEscStep(closeTooltip));
    tooltips.openWindowTooltipImmediate("ui:t013", 0, 0, { key: "ui:t013", title: "T", summary: "s", lines: [], links: [] } as never);
    assert.equal(tooltips.isWindowTooltipOpen(), true);
    assert.equal(press(true), "step");
    assert.deepEqual([tooltips.isWindowTooltipOpen(), filtered], [false, true]);
    assert.equal(press(true), "step");
    assert.equal(filtered, false);
    assert.deepEqual(seen, []);
    assert.equal(press(true), "fight");
    assert.equal(press(false), "map");
    assert.deepEqual(seen, ["fight", "map"]);
  });
});
