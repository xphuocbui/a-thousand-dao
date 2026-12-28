/**
 * Wave 25d Lane 2 parity regression suite covering Relationships (#9, #31, #32, #42),
 * Beasts & Insects (#33–#37), and Character Finder (#29, #30, #43, #44).
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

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
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");

const {
  computeSearchDimOpacity,
  deriveAdoptableCandidates,
  deriveMetAcquaintances,
  formatDirectionLabel,
  resolveNextEvict,
} = await import("../src/ui/windows/relationships/tie_logic.js");

const {
  BEAST_RENAME_MAX_CHARS,
  canRenameBeast,
  computeAdvanceModalPreview,
  computeBeastsSummary,
  computeCullPresets,
  computeDeployPresets,
  computeMultiBeastShareRanks,
  computeSwarmBudgetSummary,
  formatShareLadder,
  normalizeBeastRename,
} = await import("../src/ui/windows/beasts/beasts_logic.js");

const {
  FINDER_TRAIT_FILTERS,
  canWatchInFinder,
  formatAgeWithLifespan,
  matchesFinderTrait,
  resolveRowDramaInfo,
  resolveRowMemoryCount,
  resolveRowMomentumReason,
} = await import("../src/ui/windows/character_finder/finder_helpers.js");

describe("Wave 25d — Relationships parity (#9, #31, #32, #42)", () => {
  it("un-hardcodes met acquaintances via view.met or character_finder cross-reference", () => {
    const routeSrc = readWin("relationships", "route.tsx");
    assert.equal(routeSrc.includes("met: [] as"), false, "route.tsx must not hardcode met: []");
    assert.equal(routeSrc.includes("counts.met: 0"), false, "route.tsx must not hardcode counts.met: 0");
    assert.ok(routeSrc.includes("deriveMetAcquaintances"));
    assert.ok(routeSrc.includes("AdoptableCandidatesStrip"));
    assert.ok(routeSrc.includes("MetCard"));
    assert.ok(routeSrc.includes("handleTogglePin"));
    assert.ok(routeSrc.includes("handleVisit"));

    const finderRows = [
      { person_id: "p_self", name: "Self", realm_index: 1, stage: 0, age: 25, alive: true, sect_id: null, sect_name: null, location_id: "l1", rating: 100, is_beast: false },
      { person_id: "p_tied", name: "Tied", realm_index: 1, stage: 0, age: 30, alive: true, sect_id: null, sect_name: null, location_id: "l1", rating: 120, is_beast: false },
      { person_id: "p_met1", name: "Han Li", realm_index: 2, stage: 1, age: 40, alive: true, sect_id: "s1", sect_name: "Blue Cloud", location_id: "l2", rating: 300, is_beast: false },
      { person_id: "p_beast", name: "Wolf", realm_index: 1, stage: 0, age: 5, alive: true, sect_id: null, sect_name: null, location_id: "l1", rating: 50, is_beast: true },
    ];
    const derived = deriveMetAcquaintances(undefined, finderRows, "p_self", "p_self", [{ target_id: "p_tied" }]);
    assert.deepEqual(derived.map((m) => m.id), ["p_met1"]);

    const explicitMet = deriveMetAcquaintances(
      [{ id: "p_real", name: "Explicit Met", realm_index: 3, alive: true }],
      finderRows, "p_self", "p_self", [{ target_id: "p_tied" }],
    );
    assert.deepEqual(explicitMet.map((m) => m.id), ["p_real"]);

    const emptyAuthoritativeMet = deriveMetAcquaintances(
      [],
      finderRows, "p_self", "p_self", [{ target_id: "p_tied" }],
    );
    assert.deepEqual(emptyAuthoritativeMet, [], "empty authoritative view.met must not fall back to strangers");
  });

  it("supports Adoptable Candidates, next_evict, direction, dimming (0.45), and Giang Ho badges", () => {
    const tieDisciple = {
      tie_id: "t1", target_id: "p9", target_name: "Ling", target_realm_index: 0,
      category: "disciple", pinned: false, label: "disciple", affinity: 55, feud_score: 0,
      debt_lt: 0, debt_strength: 0, alive: true, co_residing: false, colocated: true, is_disciple: true,
    };
    const softTie = {
      ...tieDisciple, tie_id: "t2", target_id: "p10", target_name: "Weak Soft",
      category: "soft", label: "friend", affinity: 12, is_disciple: false,
    };
    assert.equal(deriveAdoptableCandidates({}, [tieDisciple], true).length, 1);
    assert.equal(resolveNextEvict({}, [tieDisciple, softTie], 16, 16)?.partner, "Weak Soft");
    assert.equal(computeSearchDimOpacity(false, true), 0.45);
    assert.equal(computeSearchDimOpacity(true, true), 1);
    assert.equal(computeSearchDimOpacity(false, false), 1);
    assert.equal(formatDirectionLabel("mutual", "en"), "Mutual");

    const ghSrc = readWin("relationships", "TieGiangHoRow.tsx");
    for (const label of ["Co-Residing", "Hộ Pháp", "Travel Guard", "Vendetta Heat", "Alarm Array (-50%)", "Dispatch Disciple Errand", "Call Sworn Sibling for Help"]) {
      assert.ok(ghSrc.includes(label), `Missing Giang Ho label: ${label}`);
    }
    const cardSrc = readWin("relationships", "TieCard.tsx");
    assert.ok(cardSrc.includes("data-dao-lu"));
    assert.ok(cardSrc.includes("btn-tie-pin-"));
    assert.ok(cardSrc.includes("btn-tie-visit-"));
    assert.ok(cardSrc.includes("Inherited"));
  });
});

describe("Wave 25d — Beasts & Insects parity (#33–#37)", () => {
  it("enforces 24-char nickname cap and blocks renaming authored/unique beasts", () => {
    assert.equal(BEAST_RENAME_MAX_CHARS, 24);
    assert.equal(Array.from(normalizeBeastRename("A".repeat(40))).length, 24);
    assert.equal(canRenameBeast({ is_authored: false, is_unique: false }), true);
    assert.equal(canRenameBeast({ is_authored: true }), false);
    assert.equal(canRenameBeast({ is_unique: true }), false);
    assert.ok(readWin("beasts", "BeastDetailPane.tsx").includes("beast-rename-locked-"));
  });

  it("computes multi-beast Combat Share ladder, Swarm Budget, deploy/cull presets, and advance modal preview", () => {
    const b1 = { entity_id: "b1", name: "Tiger", species: "tiger", realm_index: 2, hatched: true, active_in_combat: true, is_natal: false, loyalty: 80 };
    const b2 = { entity_id: "b2", name: "Phoenix", species: "phoenix", realm_index: 1, hatched: true, active_in_combat: true, is_natal: true, loyalty: 90 };
    const ranks = computeMultiBeastShareRanks([b1, b2]);
    assert.equal(ranks.get("b2")?.rank, 1);
    assert.equal(ranks.get("b2")?.pct, 100);
    assert.equal(ranks.get("b1")?.rank, 2);
    assert.equal(ranks.get("b1")?.pct, 75);
    assert.equal(formatShareLadder(), "#1 · 100%, #2 · 75%, #3 · 55%");

    const budget = computeSwarmBudgetSummary(
      [{ colony_id: "c1", name: "Swarm", species: "thiet_khai", population: 400, mode: "combat", deployed: true, stone_substitute: false }],
      { swarm_budget: 250 },
    );
    assert.equal(budget.overloaded, true);
    assert.equal(budget.load, 400);

    const deployPresets = computeDeployPresets(200, 5, 120);
    assert.equal(deployPresets.length, 5);
    assert.deepEqual(deployPresets.map((p) => p.value), [0, 5, 100, 120, 200]);

    const cullPresets = computeCullPresets(50);
    assert.ok(cullPresets.some((p) => p.keep === 1));
    assert.ok(cullPresets.some((p) => p.keep === 25));

    const preview = computeAdvanceModalPreview(
      "colony",
      { m1: 2 },
      [{ id: "m1", name: "Core", kind: "material", template_id: "core", element: "fire", grade: 2, rarity: 3, qty: 2, value_lt: 70, equipped: false, equipped_slot: null, bound: false, controlled: false, overflow: false, set_id: null, stat_labels: [], reserved: false, consigned: false, is_natal: false, is_phu_bao: false, is_non_fungible: false, fence_eligible: false, consign_eligible: false, charges: null, max_charges: null, appraised_lt: 70, lost: false, planted: false, is_bt: false, is_combat_pill: false, tier: 2, attuned_way_id: null }],
      120, 30, 0.25,
    );
    assert.equal(preview.creditLt, 140);
    assert.equal(preview.pSovereignPct, 25);
    assert.equal(preview.ineligibleReasons.length, 0);

    const summary = computeBeastsSummary([b1, { ...b2, injured_seasons: 1 }], [{ deployed: true }], 6, 1, 2);
    assert.equal(summary.healthyBeastCount, 1);

    const routeSrc = readWin("beasts", "route.tsx");
    assert.ok(routeSrc.includes("Ngự Thú"));
    assert.ok(routeSrc.includes("beasts-pen-status"));
    assert.ok(routeSrc.includes("beasts-mount-summary"));
    assert.ok(routeSrc.includes("beasts-mode-banner"));
    const kpiSrc = readWin("beasts", "BeastsSummaryStrip.tsx");
    assert.ok(kpiSrc.includes("Swarm Load"));
    assert.ok(kpiSrc.includes("Vitality"));
    const colDetSrc = readWin("beasts", "ColonyDetailPane.tsx");
    for (const marker of ["Heirloom Locked", "Sovereign", "Dormant grace", "Diet Credit", "rare_aged_skipped_count", "payload-suppressed-warning", "Swarm Share", "Pin to Outliner"]) {
      assert.ok(colDetSrc.includes(marker), `ColonyDetailPane missing: ${marker}`);
    }
    const tabInsectsSrc = readWin("beasts", "InsectsTab.tsx");
    assert.ok(tabInsectsSrc.includes("swarm-overload-banner"));
    assert.ok(tabInsectsSrc.includes("colonies-search-input"));
    assert.ok(tabInsectsSrc.includes("colony-deploy-slider-"));
  });
});

describe("Wave 25d — Character Finder parity (#29, #30, #43, #44)", () => {
  it("gates Watch on observer/sandbox, supports drama/trait/memories/lifespan/momentum", () => {
    assert.equal(canWatchInFinder(false, false), false);
    assert.equal(canWatchInFinder(true, false), true);
    assert.equal(canWatchInFinder(false, true), true);
    assert.equal(FINDER_TRAIT_FILTERS.length, 9);
    assert.equal(formatAgeWithLifespan(520.2, 1000), "520/1,000");
    assert.equal(formatAgeWithLifespan(520.2, null), "520y");

    const row = {
      person_id: "p1", name: "Lin", realm_index: 2, stage: 1, age: 40, lifespan: 500,
      alive: true, sect_id: "s1", sect_name: "Jade Peak", location_id: "l1", place_name: "Cloud City",
      rating: 450, is_beast: false, active_arc_label: "Blood Feud", memory_count: 7,
      momentum_reason: "Won tournament", traits: ["ambitious"],
    };
    assert.equal(resolveRowDramaInfo(row, "en").hasDrama, true);
    assert.equal(resolveRowDramaInfo(row, "en").label, "Blood Feud");
    assert.equal(resolveRowMemoryCount(row), 7);
    assert.equal(resolveRowMomentumReason(row, "rising", "en"), "Won tournament");
    assert.equal(matchesFinderTrait(row, "ambitious"), true);
    assert.equal(matchesFinderTrait(row, "greedy"), false);

    const hdrSrc = readWin("character_finder", "FinderHeader.tsx");
    assert.ok(hdrSrc.includes("in_active_drama"));
    assert.ok(hdrSrc.includes("finder-trait-select"));
    assert.ok(hdrSrc.includes("finder-drama-toggle"));
    const thSrc = readWin("character_finder", "FinderTableHeader.tsx");
    assert.ok(thSrc.includes("Active Arc"));
    assert.ok(thSrc.includes("Memories"));
    const rowSrc = readWin("character_finder", "FinderRow.tsx");
    assert.ok(rowSrc.includes("const watchDisabled = locked || !canWatch;"));
    assert.ok(rowSrc.includes("finder-momentum-"));
    assert.ok(rowSrc.includes("finder-age-"));
    assert.ok(rowSrc.includes("placeLabel"));
  });
});

describe("Wave 25d — Static hygiene across all modified/created files", () => {
  it("keeps every file <= 550 LOC, strict LF, 0 unsafe casts, 0 raw hex/rgb/hsl", () => {
    const dirs = ["relationships", "beasts", "character_finder"];
    const colorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\s*\(|\bhsla?\s*\(/;
    const unsafeRe = /\bas\s+any\b/;
    const files: string[] = [];
    for (const d of dirs) {
      const fullDir = path.join(WIN, d);
      for (const f of fs.readdirSync(fullDir)) {
        if (f.endsWith(".ts") || f.endsWith(".tsx")) files.push(path.join(fullDir, f));
      }
    }
    files.push(fileURLToPath(import.meta.url));
    for (const f of files) {
      const raw = fs.readFileSync(f, "utf8");
      const rel = path.relative(WIN, f);
      const lines = raw.split("\n").length;
      assert.ok(lines <= 550, `${rel} exceeds 550 LOC (${lines})`);
      assert.equal(raw.includes("\r"), false, `${rel} contains CR`);
      assert.equal(unsafeRe.test(raw), false, `${rel} contains unsafe cast`);
      assert.equal(colorRe.test(raw), false, `${rel} contains raw color literal`);
    }
  });
});
