/**
 * T-107 unit regressions: season-delta race, Qi Refining rank text, docked alert cap, toast and
 * right-rail geometry, portrait vitals, boot placeholders, and HUD icon files.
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
import type { CharacterView, WorldSummaryView } from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (!url.startsWith("file:") || !url.endsWith(".tsx")) return nextLoad(url, context);
    const fileName = fileURLToPath(url);
    const compilerOptions = { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX };
    const { outputText } = ts.transpileModule(fs.readFileSync(fileName, "utf8"), { fileName, compilerOptions });
    return { format: "module", source: outputText, shortCircuit: true };
  },
});

const SRC = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../src");
const REPO_ROOT = path.resolve(SRC, "../../../..");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const top = await import("../src/ui/hud/top_hud_helpers.js");
const layout = await import("../src/ui/hud/hud_layout_math.js");
const { formatCultivationHud } = await import("../src/ui/hud/hud_format.js");
const { computeDockedAlertCap } = await import("../src/ui/hud/AlertRow.js");
const { buildPortraitVitals } = await import("../src/ui/hud/PlayerPortraitDock.js");
const { TopHudBar } = await import("../src/ui/hud/TopHudBar.js");
const { DaoPointsAndMasteryGroups } = await import("../src/ui/windows/dao_do/DaoDoToolbarGroups.js");

const snap = (stones: number, lifespanLeft: number) => ({ stones, lifespanLeft, combatRating: 22, sectContribution: 0 });
const turn = (absSeason: number, stones: number, lifespanLeft: number, playerId = "p1") => ({ playerId, absSeason, snap: snap(stones, lifespanLeft) });
const player = (over: Partial<CharacterView> = {}): CharacterView =>
  ({
    person_id: "p1", name: "Hàn Lập", alive: true, age: 20, lifespan_max: 122, realm_index: 0, realm_name: "Qi Refining", stage: 0, level: 3,
    tu_vi: 90, dan_doc: 35, tam_ma: 60, hp_ratio: 0.8, balance_lt: 30, combat_rating: 22, sect_id: null, sect_name: null,
    stats: [{ key: "tu_vi_req", total: 100 }, { key: "tu_vi_rate_season", total: 13.5 }], ...over,
  }) as Partial<CharacterView> as CharacterView;

describe("T-107 season deltas", () => {
  it("unsettled player view on a new season shows no badge and keeps the old baseline", () => {
    const before = turn(4808, 30, 102);
    const waiting = top.stepTopHudTurn(before, turn(4809, 30, 102), false);
    assert.deepEqual(waiting, { baseline: before, deltas: top.ZERO_TOP_HUD_DELTAS });
    const settled = top.stepTopHudTurn(waiting.baseline, turn(4809, 75, 101.75), true);
    assert.deepEqual(settled.deltas, { stones: 45, lifespanLeft: 0, combatRating: 0, sectContribution: 0 });
    assert.equal(settled.baseline?.absSeason, 4809);
  });

  it("natural ageing across any season count is not a delta but real lifespan changes are", () => {
    assert.equal(top.computeTopHudDeltas(snap(0, 102), snap(0, 101.75), 1).lifespanLeft, 0);
    assert.equal(top.computeTopHudDeltas(snap(0, 102), snap(0, 99.5), 10).lifespanLeft, 0);
    assert.equal(top.computeTopHudDeltas(snap(0, 102), snap(0, 98.75), 1).lifespanLeft, -3);
    assert.equal(top.computeTopHudDeltas(snap(0, 102), snap(0, 151.75), 1).lifespanLeft, 50);
  });

  it("a new player, an earlier season, or no player resets the baseline without a badge", () => {
    for (const next of [turn(4809, 900, 40, "heir"), turn(4700, 900, 40)]) {
      assert.deepEqual(top.stepTopHudTurn(turn(4808, 30, 102), next, true), { baseline: next, deltas: top.ZERO_TOP_HUD_DELTAS });
    }
    assert.equal(top.stepTopHudTurn(turn(4808, 30, 102), null, true).baseline, null);
  });

  it("spending inside a season leaves the season badges and the baseline alone", () => {
    const before = turn(4808, 30, 102);
    assert.deepEqual(top.stepTopHudTurn(before, turn(4808, 5, 102), true), { baseline: before, deltas: null });
  });
});

describe("T-107 cultivation box", () => {
  it("Qi Refining names its level and the rate names its unit in all 3 locales", () => {
    const rows = (["en", "vi", "zh_CN"] as const).map((l) => { const c = formatCultivationHud(player(), [], l); return [c.rankText, c.rateText]; });
    assert.deepEqual(rows, [["Qi Refining L3", "+13.5%/season"], ["Luyện Khí tầng 3", "+13.5%/mùa"], ["炼气3层", "+13.5%/季"]]);
  });

  it("realms above Qi Refining name the stage instead of the level", () => {
    const { rankText } = formatCultivationHud(player({ realm_index: 1, stage: 2, level: 16 }), [], "vi");
    assert.match(rankText, /Trúc Cơ.*Hậu kỳ/);
    assert.doesNotMatch(rankText, /tầng/);
  });
});

describe("T-107 HUD geometry", () => {
  it("docked alerts never exceed the slot and keep a chip for what is hidden", () => {
    assert.equal(computeDockedAlertCap(400, 1, 3), 4);
    assert.equal(computeDockedAlertCap(0, 2, 3), 0);
    for (let width = 40; width <= 400; width += 9) {
      const cap = computeDockedAlertCap(width, 2, 9);
      assert.ok(cap >= 0 && cap <= 11);
      assert.ok(cap <= computeDockedAlertCap(width + 9, 2, 9), `cap shrank when the slot grew past ${width}px`);
    }
  });

  const base = { viewportWidth: 1280, viewportHeight: 720, leftWindowWidthPx: 0, barClearancePx: 128, hintTopPx: null, fullScreenKind: null, compact: true };

  it("toasts sit above a measured hint and between an open window and the rail", () => {
    const place = layout.computeToastPlacement({ ...base, leftWindowWidthPx: 580, hintTopPx: 553 });
    assert.equal(place.bottomPx, 720 - 553 + 8);
    assert.ok(place.centerPx - place.widthPx / 2 >= 598);
    assert.ok(place.centerPx + place.widthPx / 2 <= 1280 - layout.RAIL_PLATE_CLEARANCE_PX);
  });

  it("toasts drop to the bottom edge over a full screen but stay above the fight deck", () => {
    assert.equal(layout.computeToastPlacement({ ...base, fullScreenKind: "abode" }).bottomPx, 24);
    assert.equal(layout.computeToastPlacement({ ...base, fullScreenKind: "fight" }).bottomPx, 162);
  });

  it("First Steps folds only when the outliner would be pushed out", () => {
    assert.equal(layout.shouldFoldFirstSteps(170, 90), true);
    assert.equal(layout.shouldFoldFirstSteps(400, 90), false);
    assert.equal(layout.shouldFoldFirstSteps(400, 900), false);
  });

  it("the full-screen HUD layer sits above full screens and below window sub-modals", () => {
    const css = readSrc("theme/rosewood.css");
    const z = (name: string): number => Number(new RegExp(`${name}:\\s*(\\d+);`).exec(css)?.[1]);
    assert.ok(z("--ttd-z-hud-over-fullscreen") > z("--ttd-z-fullscreen"));
    assert.ok(z("--ttd-z-hud-over-fullscreen") < z("--ttd-z-window-modal"));
  });
});

describe("T-107 portrait vitals", () => {
  it("bars are clamped percentages and a missing hp_ratio drops only the vitality bar", () => {
    const pcts = (over: Partial<CharacterView>) => buildPortraitVitals(player(over), "en").map((v) => `${v.id}:${v.pct}`);
    assert.deepEqual(pcts({}), ["hp:80", "dan_doc:35", "tam_ma:60"]);
    assert.deepEqual(pcts({ hp_ratio: 1.4, dan_doc: -5, tam_ma: Number.NaN }), ["hp:100", "dan_doc:0", "tam_ma:0"]);
    assert.deepEqual(pcts({ hp_ratio: null }), ["dan_doc:35", "tam_ma:60"]);
  });
});

describe("T-107 boot placeholders", () => {
  const noop = (): void => {};
  const bar = (summary: Partial<WorldSummaryView> | null): string =>
    renderToStaticMarkup(createElement(TopHudBar, {
      transport: "wasm-worker" as never, summary: summary as WorldSummaryView | null, player: null, realmSpecs: [], activeLens: "sect_realms", locale: "en",
      statusMessage: "", busy: false, canImport: false, devMode: false, outlinerOpen: true, ledgerOpen: false, onToggleOutliner: noop, onToggleLedger: noop,
      onCycleLens: noop, onImportY200: noop, onOpenSettings: noop, onOpenGameMenu: noop,
    }));

  it("an empty boot world shows a dash instead of year 0", () => {
    assert.doesNotMatch(bar({ player_id: null, year: 0, season: 0, living_count: 0, province_count: 0, sect_count: 0, money_ledger_gap: 0 }), /year 0/i);
    assert.match(bar({ player_id: null, year: 1202, season: 0, living_count: 5112, province_count: 1296, sect_count: 50, money_ledger_gap: 0 }), /year 1202/);
  });

  it("the Đạo Đồ budget shows a dash, never 0 points, until its state loads", () => {
    const html = renderToStaticMarkup(createElement(DaoPointsAndMasteryGroups, { daoState: null, locale: "en" } as never));
    assert.match(html, /data-testid="dao-unspent"[^>]*>—</);
    assert.match(html, /aria-busy="true"/);
    assert.doesNotMatch(html, /0 points unspent/);
  });
});

describe("T-107 HUD icons", () => {
  it("every static icon the HUD references exists on disk", () => {
    const files = [...fs.readdirSync(path.join(SRC, "ui/hud")).filter((f) => /\.tsx?$/.test(f)).map((f) => `ui/hud/${f}`), "ui/turn/TurnControls.tsx"];
    const missing = files.flatMap((f) => Array.from(readSrc(f).matchAll(/"\/(assets\/icons\/[\w./-]+\.png)"/g), (m) => ({ f, icon: m[1]! })))
      .filter(({ icon }) => !fs.existsSync(path.join(REPO_ROOT, icon)));
    assert.deepEqual(missing, []);
  });

  it("the reminder pip and the focus comparison button use different icons", () => {
    const icons = Array.from(readSrc("ui/turn/TurnControls.tsx").matchAll(/src="(\/assets\/icons\/[^"]+)"/g), (m) => m[1]);
    assert.equal(new Set(icons).size, icons.length);
  });
});
