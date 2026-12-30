/**
 * T-014 (Fight overlays, prep, log, breakdown, Autopsy Tab 2) and T-015 (body shield, player-scoped
 * autopsy, fighter dossier, boss defeat settle).
 *
 * `node --test v2/apps/web/tests/t014_t015_fight_overlays.test.ts`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement, type ReactElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { Mesh, Scene, ShaderMaterial } from "three";
import ts from "typescript";
import type { FighterLookDto, FightPlaybackView, LogRowDto } from "@ttd/bridge-types";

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
const FIGHT_DIR = path.resolve(HERE, "../src/ui/windows/fight");
const readFight = (file: string): string => fs.readFileSync(path.join(FIGHT_DIR, file), "utf8");

const rows = await import("../src/ui/windows/fight/fight_log_rows.js");
const { computeFighterTraySummary } = await import("../src/ui/windows/fight/fight_dashboard_data.js");
const { buildVerdictSummary, filterMissedCastsForSide } = await import("../src/ui/windows/fight/fight_verdict_data.js");
const { buildAutopsyTables } = await import("../src/ui/windows/fight/fight_autopsy_tables.js");
const { formatDossierStats, placeDossierCard } = await import("../src/ui/windows/fight/fight_dossier.js");
const prep = await import("../src/ui/windows/fight/fight_prep_launch.js");
const { resolveFightEscAction, resolveFightHotkeyAction } = await import("../src/ui/windows/fight/use_fight_playback.js");
const { hasBlockingFightOverlay } = await import("../src/ui/windows/fight/fight_screen_helpers.js");
const { AutopsyMetricGrid } = await import("../src/ui/windows/fight/AutopsyMetricGrid.js");
const { AutopsyTelemetryTables } = await import("../src/ui/windows/fight/AutopsyTelemetryTables.js");
const { FightLogDrawer } = await import("../src/ui/windows/fight/FightLogDrawer.js");
const { FightPrepOverlay } = await import("../src/ui/windows/fight/FightPrepOverlay.js");
const { FighterCardView } = await import("../src/ui/windows/fight/FighterCardView.js");
const { HitBreakdownPanel } = await import("../src/ui/windows/fight/HitBreakdownPanel.js");
const { FighterRegistry } = await import("../src/render/fight/living/fighter_registry.js");
const { LivingStageController } = await import("../src/render/fight/living/living_stage_controller.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { clearVfxImageCache } = await import("../src/render/fight/vfx_recipes_loader.js");

let nextIndex = 0;
function row(kind: string, side: "A" | "B", values: number[] = [], over: Partial<LogRowDto> = {}): LogRowDto {
  return {
    index: nextIndex++, t_ms: 1000, kind, side, other: side === "A" ? "B" : "A", hit_kind: "", name: "",
    values, vfx_recipe_key: null, sfx_cue_key: null, ...over,
  };
}

/** `[in, dealt, defHP, defQi, attHP, attQi, crit, ward soak, body soak, ward Qi]`. */
const hit = (side: "A" | "B", raw: number, dealt: number, ward: number, body: number, over: Partial<LogRowDto> = {}, crit = 0): LogRowDto =>
  row("hit", side, [raw, dealt, 500, 50, 500, 50, crit, ward, body, 0], { hit_kind: "elem", name: "coin-shot", ...over });

function look(side: "A" | "B", over: Partial<FighterLookDto> = {}): FighterLookDto {
  return {
    side, person_id: `p_${side}`, name: side === "A" ? "Lâm Phong" : "Hắc Sát", realm_index: 2, portrait_path: null, element: "fire",
    hp_max: 1000, qi_max: 500, hp_end: 500, qi_end: 50, dealt: 0, healed: 0, ward_paid: 0, down: false, fled: false, ...over,
  };
}

function playback(log: readonly LogRowDto[], a: Partial<FighterLookDto> = {}, b: Partial<FighterLookDto> = {}, over: Partial<FightPlaybackView> = {}): FightPlaybackView {
  return {
    fight_id: "t014", seed: "7", win_code: "A", ending: 0, duration_ms: 10_000, side_a: look("A", a), side_b: look("B", b),
    log_rows: [...log], autopsy: [], missed_casts: [], vfx_recipe_keys: [], sfx_cue_keys: [], ...over,
  };
}

const html = (node: ReactElement): string => renderToStaticMarkup(node);
const count = (markup: string, testid: string): number => markup.split(`data-testid="${testid}"`).length - 1;

/** Body of the last `selector { ... }` rule in a stylesheet. */
function cssRule(css: string, selector: string): string {
  const at = css.lastIndexOf(`\n${selector} {`);
  assert.notEqual(at, -1, `missing rule ${selector}`);
  return css.slice(at, css.indexOf("}", at));
}
const zIndex = (css: string, selector: string): number => Number(/z-index:\s*(\d+)/.exec(cssRule(css, selector))?.[1]);

describe("T-014 overlay hoisting and stacking", () => {
  const screen = readFight("FightScreen.tsx");
  const css = readFight("fight_overlays.css");

  it("renders all three overlays outside the clipped stage", () => {
    const sf = ts.createSourceFile("FightScreen.tsx", screen, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);
    const ancestors = new Map<string, string[]>();
    const visit = (n: ts.Node, classes: readonly string[]): void => {
      let next = classes;
      if (ts.isJsxElement(n) || ts.isJsxSelfClosingElement(n)) {
        const tag = ts.isJsxElement(n) ? n.openingElement : n;
        ancestors.set(tag.tagName.getText(sf), [...classes]);
        next = [...classes, tag.attributes.getText(sf)];
      }
      n.forEachChild((c) => visit(c, next));
    };
    visit(sf, []);
    for (const name of ["FightPrepOverlay", "FightLogDrawer", "AutopsyPanel"]) {
      const parents = ancestors.get(name);
      assert.ok(parents !== undefined, `${name} is rendered`);
      assert.ok(!parents.some((p) => p.includes('"ttd-fight-stage"')), `${name} must not sit in the overflow: hidden stage`);
    }
    assert.ok(screen.split("\n").length <= 600);
  });

  it("keeps the log scrim below the verdict, and prep above both", () => {
    const scrim = zIndex(css, ".ttd-fight-log-scrim");
    const verdict = zIndex(css, ".ttd-fight-autopsy-card");
    assert.ok(scrim < verdict, `${scrim} < ${verdict}`);
    assert.ok(verdict < zIndex(css, ".ttd-fight-prep-scrim"));
    // The layer must not trap those z-indexes in a stacking context of its own.
    assert.doesNotMatch(cssRule(css, ".ttd-fight-overlay-layer"), /z-index|transform|opacity|isolation/);
  });

  it("pauses before seeking when a log row is clicked", () => {
    const body = /const handleLogSeek = useCallback\(([\s\S]*?)\}, \[/.exec(screen)?.[1] ?? "";
    const pause = body.indexOf("setPlaying(false)");
    assert.ok(body.includes("playingRef.current = false") && pause !== -1 && pause < body.indexOf("handleScrub(ms)"));
    assert.match(screen, /onSeekMs=\{handleLogSeek\}/);
  });
});

describe("T-014 Fight Preparation", () => {
  const base = { tab: "fight", isEnded: false, showVerdict: false, logOpen: false, autopsyOpen: false, debugConsoleOpen: false, activeElement: null } as const;

  it("maps Enter to confirm only while prep is open, ready and unblocked", () => {
    const enter = { key: "Enter" };
    const open = { ...base, prepOpen: true, hasConfirmPrep: true, blockingOverlay: false };
    assert.equal(resolveFightHotkeyAction(enter, open), "confirm_prep");
    assert.equal(resolveFightHotkeyAction({ key: "Enter", repeat: true }, open), "none");
    assert.equal(resolveFightHotkeyAction(enter, { ...open, blockingOverlay: true }), "none");
    assert.equal(resolveFightHotkeyAction(enter, { ...open, hasConfirmPrep: false }), "none");
    assert.equal(resolveFightHotkeyAction({ key: " " }, open), "none", "playback keys stay off under prep");
    assert.match(readFight("FightScreen.tsx"), /handleConfirmPrep = useCallback\(\(\): void => prepConfirmRef\.current\?\.\(\)/);
  });

  it("does not count its own dialog as a blocker, but counts any other", () => {
    const g = globalThis as { document?: unknown };
    const had = "document" in g;
    const prior = g.document;
    const dialog = (id: string) => ({ getAttribute: () => id });
    let open = [dialog("fight-prep-overlay")];
    g.document = { querySelector: () => open[0] ?? null, querySelectorAll: () => open };
    try {
      assert.equal(hasBlockingFightOverlay("fight-prep-overlay"), false);
      assert.equal(hasBlockingFightOverlay(), true);
      open = [dialog("fight-prep-overlay"), dialog("settings-modal")];
      assert.equal(hasBlockingFightOverlay("fight-prep-overlay"), true);
    } finally {
      if (had) g.document = prior; else delete g.document;
    }
  });

  it("closes through the shared Esc stack, never a listener of its own", () => {
    for (const file of ["FightPrepOverlay.tsx", "HitBreakdownPanel.tsx"]) {
      const src = readFight(file);
      assert.match(src, /useModalEscLayer\(/, file);
      assert.doesNotMatch(src, /addEventListener\(\s*"keydown"/, file);
    }
    assert.equal(resolveFightEscAction({ logOpen: true, tab: "fight", durationMs: 10, tMs: 10, autopsyOpen: true }), "close_log");
  });

  it("sends pureArena to the host and saves talisman picks to the chosen preset", () => {
    assert.deepEqual(prep.buildPracticeFightCommand("9", "p_B", { preset: "foreseen", pureArena: true }),
      { kind: "run_practice_fight", opponent_id: "p_B", seed: "9", exclude_consumables: true });
    assert.deepEqual(prep.buildPracticeFightCommand("9", null, { preset: "ambush", pureArena: false }),
      { kind: "run_practice_fight", opponent_id: null, seed: "9", exclude_consumables: false });
    assert.equal("exclude_consumables" in prep.buildPracticeFightCommand("9", null), false);

    const saved = { offense: "", defense: "" };
    const picks = { offense: "fire-talisman", defense: "" };
    const cmd = prep.buildPendingPrepCommand({ preset: "ambush", pureArena: false }, picks, saved);
    assert.equal(cmd?.kind, "set_fight_prep");
    assert.ok(JSON.stringify(cmd).includes('"ambush"') && JSON.stringify(cmd).includes("fire-talisman"));
    assert.equal(prep.buildPendingPrepCommand({ preset: "ambush", pureArena: true }, picks, saved), null);
    assert.equal(prep.buildPendingPrepCommand({ preset: "ambush", pureArena: false }, saved, saved), null);
  });

  it("says so when the picked preset is not the one a practice duel lays", () => {
    assert.deepEqual(["foreseen", "ambush", "default"].map((p) => prep.isPresetOverriddenByPractice(p as "foreseen")), [false, true, true]);
    const markup = html(createElement(FightPrepOverlay, {
      client: null, playback: playback([]), formationView: null, disabled: false, lang: "en", confirmRef: { current: null },
      onClose: () => {}, onOpenFormationEditor: () => {}, onBeginFight: () => {}, onBoardUpdated: () => {},
    }));
    assert.match(markup, /Cancel \(Esc\)/);
    assert.match(markup, /Begin Fight \(Enter\)/);
  });
});

describe("T-014 Fight Log", () => {
  const log = [
    hit("A", 40, 30, 0, 0), row("tick", "A", [5, 5, 1, 1], { name: "burn" }), row("pulse", "A"), row("fatigue", "B", [12, 400, 12]),
    row("art", "A", [5, 1, 1], { name: "coin-shot" }), row("miss", "B", [2], { name: "gate-hammer", hit_kind: "no_qi" }), row("empower", "A"), row("step", "B"),
    row("status", "A", [3], { name: "burn" }), row("stacks", "A", [4], { name: "earth" }), row("rhythm", "B", [1], { name: "composed" }),
    row("evade", "B", [], { name: "basic" }), row("cleanse", "A"), row("effect", "A", [], { name: "seed-sow" }),
    row("effect", "A", [30], { name: "ward_raise:sh:1" }), row("tal_ward", "A", [10]),
  ];
  const kinds = (cat: "all" | "hits" | "arts" | "wards" | "status", summary: boolean): string[] => rows.filterFightLogRows(log, cat, summary).map((r) => r.kind);

  it("never thins Arts, Status or Wards in Summary mode", () => {
    for (const cat of ["arts", "status", "wards"] as const) assert.deepEqual(kinds(cat, true), kinds(cat, false), cat);
    assert.deepEqual(kinds("arts", true), ["art", "miss", "empower", "step"]);
    assert.deepEqual(kinds("status", true), ["status", "stacks", "rhythm", "evade", "cleanse", "effect"]);
    assert.deepEqual(kinds("wards", true), ["effect", "tal_ward"]);
    assert.deepEqual(kinds("all", true), ["hit", "fatigue", "tal_ward"]);
    assert.deepEqual(kinds("hits", true), ["hit", "fatigue"]);
    assert.ok(!kinds("all", false).includes("pulse"));
  });

  it("covers every v1 arts, status and stacks kind", () => {
    const v1 = fs.readFileSync(path.join(REPO_ROOT, "src/ui/fight/fight_log.gd"), "utf8");
    const groups = [...(/const GROUPS := \{([\s\S]*?)\}/.exec(v1)?.[1] ?? "").matchAll(/"(\w+)": "(\w+)"/g)];
    assert.ok(groups.length > 15);
    for (const [, kind, group] of groups) {
      // `tal_ward` has its own Wards tab here, and `down` sits with the hit that caused it.
      if (kind === undefined || kind === "tal_ward" || kind === "down") continue;
      const cat = group === "arts" ? "arts" : group === "status" || group === "stacks" ? "status" : null;
      if (cat !== null) assert.ok(rows.matchesLogCategory(row(kind, "A"), cat), `${kind} -> ${cat}`);
    }
  });

  it("marks crits and blames fatigue on nobody", () => {
    const markup = html(createElement(FightLogDrawer, {
      playback: playback([hit("A", 90, 60, 0, 0, { index: 501 }, 1), hit("A", 40, 30, 0, 0, { index: 502 }), row("fatigue", "B", [12, 400, 12], { index: 503 })]),
      tMs: 5000, docked: true, onSeekMs: () => {}, onClose: () => {},
    }));
    assert.equal(count(markup, "fight-log-crit-501"), 1);
    assert.equal(count(markup, "fight-log-crit-502"), 0);
    assert.match(markup, /Fatigue \(self\)/);
    assert.deepEqual(rows.resolveDamageParties(row("fatigue", "B", [12])), { attacker: null, defender: "B" });
    assert.deepEqual(rows.resolveDamageParties(hit("B", 1, 1, 0, 0)), { attacker: "B", defender: "A" });
  });
});

describe("T-014 Hit Breakdown", () => {
  const panel = (r: LogRowDto, attackerName: string | null): string =>
    html(createElement(HitBreakdownPanel, { row: r, attackerName, defenderName: "Hắc Sát", lang: "en", onClose: () => {} }));

  it("adds up from raw damage to Health lost", () => {
    const n = rows.computeHitBreakdownNumbers(hit("A", 100, 45, 20, 10));
    assert.deepEqual([n.rawIn, n.stoppedByResBlock, n.wardSoak, n.bodySoak, n.hpLost], [100, 25, 20, 10, 45]);
    assert.equal(n.rawIn - n.stoppedByResBlock - n.wardSoak - n.bodySoak, n.hpLost);
  });

  it("badges a crit and only a crit", () => {
    assert.equal(count(panel(hit("A", 100, 45, 20, 10, {}, 1), "Lâm Phong"), "hit-breakdown-crit"), 1);
    const plain = panel(hit("A", 100, 45, 0, 10), "Lâm Phong");
    assert.equal(count(plain, "hit-breakdown-crit"), 0);
    assert.doesNotMatch(plain, /−0</, "an empty step reads 0, not −0");
  });

  it("shows fatigue as self-inflicted, with no attacker and no ward steps", () => {
    const markup = panel(row("fatigue", "B", [12, 400, 30]), null);
    assert.equal(count(markup, "hit-breakdown-fatigue-note"), 1);
    assert.doesNotMatch(markup, /Lâm Phong|Soaked by/);
    assert.match(markup, />30</);
  });
});

describe("T-014 Autopsy Tab 2", () => {
  const log = [
    row("art", "A", [25, 1, 1], { name: "coin-shot" }), hit("A", 100, 60, 0, 0), hit("A", 50, 40, 0, 0, { name: "gate-hammer" }),
    row("tick", "A", [9, 9, 1, 1], { name: "burn" }), hit("B", 80, 30, 20, 10, { name: "ash-palm" }), row("fatigue", "A", [15, 400, 15]),
    row("fatigue", "B", [99, 400, 99]), row("art", "B", [70, 1, 1], { name: "ash-palm" }),
  ];
  const fight = playback(log, { ward_paid: 35, healed: 12 });

  it("fills four tables from the player's side of the log only", () => {
    const [dealt, incoming, qi, sustain] = buildAutopsyTables(fight, "A");
    assert.deepEqual(dealt?.rows.map((r) => [r.id, r.amount]), [["coin-shot", 60], ["gate-hammer", 40], ["tick:burn", 9]]);
    assert.equal(dealt?.total, 109);
    assert.deepEqual(incoming?.rows.map((r) => [r.id, r.amount]), [["ash-palm", 30], ["fatigue", 15]]);
    assert.deepEqual(qi?.rows.map((r) => [r.id, r.amount]), [["ward", 35], ["coin-shot", 25]]);
    assert.deepEqual(sustain?.rows.map((r) => [r.id, r.amount]), [["mitigated", 20], ["ward_absorbed", 20], ["healed", 12], ["body_absorbed", 10]]);
    for (const t of [dealt, incoming, qi, sustain]) assert.ok(Math.abs((t?.rows.reduce((s, r) => s + r.share, 0) ?? 0) - 1) < 1e-9);
  });

  it("prefers the host's totals and swaps cleanly to side B", () => {
    const tel = playback(log, { fatigue_damage: 17, fatigue_ticks: 3, ward_shield_soaked: 21, body_shield_soaked: 11 });
    const [, incoming, , sustain] = buildAutopsyTables(tel, "A");
    assert.deepEqual(incoming?.rows.find((r) => r.id === "fatigue"), { id: "fatigue", label: "Fatigue", amount: 17, count: 3, share: 17 / 47 });
    assert.equal(sustain?.rows.find((r) => r.id === "ward_absorbed")?.amount, 21);
    const [dealtB, incomingB] = buildAutopsyTables(tel, "B");
    assert.equal(dealtB?.total, 30);
    assert.equal(incomingB?.total, 109 + 99);
  });

  it("renders the rows", () => {
    const missed = [
      { side: "A", art_id: "gate-hammer", first_reason: "no_qi", first_t_ms: 900, count: 5, by_reason: { no_qi: 3, cooldown: 2 } },
      { side: "B", art_id: "ash-palm", first_reason: "stunned", first_t_ms: 100, count: 9, by_reason: { stunned: 9 } },
    ];
    const markup = html(createElement(AutopsyTelemetryTables, { playback: { ...fight, missed_casts: missed }, playerSide: "A", lang: "en" }));
    assert.deepEqual(["dealt", "incoming", "qi_spent", "sustain"].map((id) => count(markup, `autopsy-table-${id}-row`)), [3, 2, 2, 4]);
    assert.equal(count(markup, "autopsy-table-missed-row"), 1);
    assert.match(markup, /No Qi ×3/);
    assert.match(markup, /Cooldown ×2/);
    assert.doesNotMatch(markup, /Stunned/);
  });
});

describe("T-015 body shield", () => {
  const tray = (pb: FightPlaybackView, tMs = 5000) => computeFighterTraySummary(pb, "A", tMs, 1, 1);

  it("subtracts only values[8] from the host's body_shield_max", () => {
    const pb = playback([hit("B", 100, 20, 50, 30), hit("B", 100, 40, 40, 20, { t_ms: 6000 })], { body_shield_max: 200 });
    assert.deepEqual([tray(pb).bodyShieldMax, tray(pb).bodyShieldCur], [200, 170], "the 50 ward soak must not count");
    assert.equal(tray(pb, 6000).bodyShieldCur, 150);
    assert.equal(tray(pb, 0).bodyShieldCur, 200);
  });

  it("clamps at zero, ignores the foe's soak, and shows none without a shield", () => {
    assert.equal(tray(playback([hit("B", 100, 0, 0, 90)], { body_shield_max: 60 })).bodyShieldCur, 0);
    assert.equal(tray(playback([hit("A", 100, 0, 0, 90)], { body_shield_max: 60 })).bodyShieldCur, 60);
    assert.deepEqual([tray(playback([hit("B", 9, 9, 0, 0)])).bodyShieldMax, tray(playback([])).bodyShieldCur], [0, 0]);
  });
});

describe("T-015 player-scoped autopsy", () => {
  it("does not read the foe's fatigue or Qi exhaustion as the player's", () => {
    const foeOnly = playback([row("fatigue", "B", [12, 400, 12], { t_ms: 3000 })], {}, { first_fatigue_ms: 3000, first_qi_dry_ms: 2000 });
    assert.equal(buildVerdictSummary(foeOnly, true).firstFatigueMs, null);
    assert.equal(buildVerdictSummary(foeOnly, true).firstQiDryMs, null);
    assert.equal(buildVerdictSummary(foeOnly, false).firstFatigueMs, 3000);
    const own = playback([row("fatigue", "A", [12, 400, 12], { t_ms: 4000 }), row("fatigue", "B", [12, 400, 12], { t_ms: 3000 })]);
    assert.equal(buildVerdictSummary(own, true).firstFatigueMs, 4000, "falls back to the player's own rows");
  });

  it("lists only the player's missed casts, split by reason", () => {
    const missed = [
      { side: "A", art_id: "gate-hammer", first_reason: "no_qi", first_t_ms: 900, count: 5, by_reason: { no_qi: 3, cooldown: 2 } },
      { side: "B", art_id: "ash-palm", first_reason: "stunned", first_t_ms: 100, count: 9, by_reason: { stunned: 9 } },
    ];
    assert.deepEqual(filterMissedCastsForSide(missed, "A").map((m) => m.art_id), ["gate-hammer"]);
    const grid = (playerSide: "A" | "B"): string =>
      html(createElement(AutopsyMetricGrid, { verdict: buildVerdictSummary(playback([])), missedCasts: missed, playerSide, lang: "en" }));
    assert.match(grid("A"), /No Qi ×3/);
    assert.equal(count(grid("A"), "autopsy-missed-multi-0"), 1, "the other reason stays reachable");
    assert.doesNotMatch(grid("A"), /Ash Palm|Stunned/);
    assert.doesNotMatch(grid("B"), /Gate Hammer/);
  });
});

describe("T-015 fighter dossier", () => {
  it("scales ATK as a multiplier and resistances as points", () => {
    const s = formatDossierStats(look("A", { atk_rating: 1.85, resistances: { phys: 12.5, elem: 340 }, soul_res: 8, crit_rate: 0.15, evade_rate: 0, speed_rating: -4 }));
    assert.deepEqual([s.atk, s.crit, s.evade, s.speed, s.soulRes], ["×1.85", "15%", "0%", "-4%", "8"]);
    assert.deepEqual(s.resistances.map((r) => [r.label, r.value]), [["Physical", "12.5"], ["Elemental", "340"]]);
    assert.deepEqual([formatDossierStats(null).atk, formatDossierStats(null).soulRes], ["—", "—"]);
  });

  it("renders the server's numbers, not the running damage score", () => {
    const pb = playback([hit("A", 900, 777, 0, 0)], { atk_rating: 1.85, resistances: { phys: 12 } });
    const markup = html(createElement(FighterCardView, {
      side: "A", look: pb.side_a, name: "Lâm Phong", realmIndex: 2, element: "fire", portraitUrl: null,
      tray: computeFighterTraySummary(pb, "A", 5000, 1, 1), qiReserveShare: 0, formationLabel: "Plain Row", observedArts: [], lang: "en",
    }));
    assert.match(markup, /data-testid="dossier-atk"[^>]*>×1\.85</);
    assert.doesNotMatch(markup, /777|12%/);
  });

  it("keeps the card inside the viewport at 720p and 1080p, on both sides", () => {
    for (const [width, height] of [[1280, 720], [1920, 1080]] as const) {
      for (const side of ["A", "B"] as const) {
        for (const card of [{ width: 404, height: 330 }, { width: 404, height: 560 }]) {
          for (const top of [20, height - 90]) {
            const anchor = side === "A" ? { left: -30, right: 560, top, bottom: top + 80 } : { left: width - 560, right: width + 30, top, bottom: top + 80 };
            const p = placeDossierCard(anchor, card, { width, height }, side);
            assert.ok(p.left >= 0 && p.top >= 0 && p.left + card.width <= width && p.top + card.height <= height, JSON.stringify({ width, side, card, top, p }));
          }
        }
      }
    }
  });

  it("opens from the portrait through a portal on <body>", () => {
    const header = readFight("FightVitalsHeader.tsx");
    assert.match(header, /<FighterDossierPortal[\s\S]*?<FighterCardView/);
    assert.match(header, /onHover=\{setDossierHovered\}|onHover=\{\(\w+\) => setDossierHovered/);
    assert.match(readFight("FighterDossierPortal.tsx"), /createPortal\([\s\S]*document\.body/);
  });
});

describe("T-015 boss defeat settle", () => {
  it("dissolves a beaten boss while playback sits paused on the KO, and restores it on scrub back", async () => {
    const g = globalThis as { Image?: unknown; document?: unknown };
    const prior = { Image: g.Image, document: g.document };
    g.document = { createElement: () => ({ width: 1, height: 1, getContext: () => null }) };
    g.Image = class {
      naturalWidth = 8; naturalHeight = 8; onload: (() => void) | null = null; onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => this.onload?.()); }
    };
    const ctrl = new LivingStageController();
    try {
      clearVfxImageCache();
      const registry = new FighterRegistry();
      registry.loadFromObject(JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/fighters/fighters.json"), "utf8")));
      const bossId = registry.listBossKeys("tribulation")[0];
      assert.ok(bossId !== undefined);
      const pb = playback(
        [hit("A", 50, 50, 0, 0, { t_ms: 500 }), row("down", "B", [], { t_ms: 2000 })],
        { person_id: "lang_hong_tieu", cast_key: "lang_hong_tieu" },
        { person_id: null, boss_id: bossId, is_tribulation: true, down: true, hp_end: 0 },
        { duration_ms: 3000 },
      );
      const scene = new Scene();
      ctrl.setRegistry(registry);
      ctrl.mount(scene);
      ctrl.setPlayback(pb, null);
      await new Promise((r) => setTimeout(r, 20));
      assert.equal(ctrl.getSideModes().B, "boss");
      const gone = (): number => {
        let max = 0;
        scene.traverse((o) => {
          if (o instanceof Mesh && o.material instanceof ShaderMaterial) max = Math.max(max, Number(o.material.uniforms["uGone"]?.value ?? 0));
        });
        return max;
      };
      const frameAt = (tMs: number): void => ctrl.syncFrame(evalFightFrame(pb, null, tMs, { reducedMotion: false }));

      frameAt(1000);
      assert.deepEqual([ctrl.getDefeatSettle("B"), gone()], [0, 0]);
      // The host loop on a paused fight: wall clock advances, combat time stays on the last frame.
      frameAt(3000);
      const seen = [gone()];
      for (let i = 0; i < 60; i += 1) {
        ctrl.advanceWallClock(1 / 60);
        frameAt(3000);
        seen.push(gone());
      }
      assert.ok(seen.every((v, i) => i === 0 || v >= (seen[i - 1] ?? 0)), "never flickers back");
      assert.equal(ctrl.getDefeatSettle("B"), 1);
      assert.ok(Math.abs((seen.at(-1) ?? 0) - 0.55) < 1e-6);
      frameAt(1000);
      assert.deepEqual([ctrl.getDefeatSettle("B"), gone()], [0, 0]);
    } finally {
      ctrl.dispose();
      clearVfxImageCache();
      if (prior.Image === undefined) delete g.Image; else g.Image = prior.Image;
      if (prior.document === undefined) delete g.document; else g.document = prior.document;
    }
  });
});

describe("T-014/T-015 source hygiene", () => {
  it("is LF only, cast-free, and within the size cap", () => {
    for (const file of fs.readdirSync(FIGHT_DIR)) {
      const src = readFight(file);
      assert.ok(!src.includes("\r"), `${file} has CR`);
      if (!/\.tsx?$/.test(file)) continue;
      assert.doesNotMatch(src, /\bas any\b(?!`)|\bas unknown as\b|@ts-(ignore|expect-error|nocheck)/, file);
      assert.ok(src.split("\n").length <= 601, `${file} is over 600 lines`);
    }
  });
});
