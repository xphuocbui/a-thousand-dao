/**
 * T-022 Succession / Rebirth web UI: choices never leak between heirs, rebirths and lives; the heirloom
 * and purse preview follows `sim-story/src/succession/estate.rs`; Karma and carryover show only live data.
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
import type { AbodeDetailView, CodexStateView } from "@ttd/bridge-types";
import type { ExtendedItemCardDto } from "../src/ui/windows/succession/SuccessionHeirGrid.js";
import type { ExtendedHeirCandidate, ExtendedSuccessionView } from "../src/ui/windows/succession/succession_logic.js";
import type { SuccessionSelection, SuccessionSelectionAction } from "../src/ui/windows/succession/succession_selection.js";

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

const DIR = "../src/ui/windows/succession";
const {
  buildHeirCommand,
  buildRebirthCommand,
  createInitialRebirthConfig,
  createInitialSelection,
  successionSelectionReducer,
} = await import(`${DIR}/succession_selection.js`) as typeof import("../src/ui/windows/succession/succession_selection.js");
const {
  abodeReattuneFee,
  effectiveHeirAbodeChoice,
  heirloomBlock,
  planHeirlooms,
  previewEstatePurse,
  resolveInheritableAbode,
} = await import(
  `${DIR}/succession_estate.js`
) as typeof import("../src/ui/windows/succession/succession_estate.js");
const { CUSTOM_VARIANTS, effectiveBirthMode, maxExtraPerks, summarizeKarmaLedger } = await import(
  `${DIR}/succession_logic.js`
) as typeof import("../src/ui/windows/succession/succession_logic.js");
const { SuccessionEstateEscrowPanel } = await import(
  `${DIR}/SuccessionEstateEscrowPanel.js`
) as typeof import("../src/ui/windows/succession/SuccessionEstateEscrowPanel.js");
const { SuccessionKarmaBar } = await import(`${DIR}/SuccessionKarmaBar.js`) as typeof import("../src/ui/windows/succession/SuccessionKarmaBar.js");
const { SuccessionCarryoverPanel } = await import(
  `${DIR}/SuccessionCarryoverPanel.js`
) as typeof import("../src/ui/windows/succession/SuccessionCarryoverPanel.js");
const { SuccessionRebirthPanel, variantRequirementText } = await import(
  `${DIR}/SuccessionRebirthPanel.js`
) as typeof import("../src/ui/windows/succession/SuccessionRebirthPanel.js");
const { formatDeathCause } = await import(
  `${DIR}/SuccessionEpitaphPlaque.js`
) as typeof import("../src/ui/windows/succession/SuccessionEpitaphPlaque.js");

const noop = (): undefined => undefined;

function run(state: SuccessionSelection, ...actions: SuccessionSelectionAction[]): SuccessionSelection {
  return actions.reduce(successionSelectionReducer, state);
}

/** An heir path with everything set: pins, re-attunement, extra choices and an armed confirmation. */
function loadedHeir(): SuccessionSelection {
  return run(
    createInitialSelection("p1|true"),
    { type: "select_heir", heirId: "h1", currentHeirId: "h1" },
    { type: "toggle_pin", itemId: "i1" },
    { type: "set_reattune_abode", on: true },
    { type: "set_extra_perks", count: 2 },
    { type: "arm", action: "succeed" },
  );
}

function assertPathCleared(s: SuccessionSelection, label: string): void {
  assert.deepEqual(
    [s.extraPerks, s.priorityItemIds.length, s.inheritAbode, s.reattuneAbode, s.armedAction],
    [0, 0, true, false, null],
    label,
  );
}

function item(id: string, over: Partial<ExtendedItemCardDto> = {}): ExtendedItemCardDto {
  return {
    id, name: `Item ${id}`, kind: "material", template_id: `tpl_${id}`, element: null, grade: 1, rarity: 1, qty: 1,
    value_lt: 10, equipped: false, equipped_slot: null, bound: false, controlled: false, overflow: false, set_id: null,
    stat_labels: [], is_non_fungible: false, fence_eligible: false, consign_eligible: false, ...over,
  };
}

const HEIR: ExtendedHeirCandidate = {
  person_id: "h1", name: "Han Thieu", relation: "child", realm_index: 1, age: 24, sect_name: null, estate_lt: 1200, karma_cost: 1,
};

function view(over: Partial<ExtendedSuccessionView> = {}): ExtendedSuccessionView {
  return {
    post_death: true, sandbox_active: false, person_id: "p1", person_name: "Lao To", age: 200.4, peak_realm_index: 0,
    death_cause: "old_age", past_lives_count: 1, estate_lt: 2500, heirs: [HEIR], can_detach_observer: true, karma_total: 12,
    can_retire_peacefully: false, playthrough_mode: "continue", fresh_karma_breakdown: null, birth_mode: "thien_dinh", ...over,
  };
}

function renderEstate(over: Partial<Parameters<typeof SuccessionEstateEscrowPanel>[0]> = {}): string {
  return renderToStaticMarkup(createElement(SuccessionEstateEscrowPanel, {
    data: view({ abode_place_name: "Crane Cave", abode_grade: 3, abode_reattune_fee_lt: 200 }),
    abodeData: {
      has_abode: true, abode_grade: 3, abode_slot: null, place_id: "l1", place_name: "Crane Cave", qi_density: 1, array_level: 0,
      unpaid_seasons: 0, player_balance: 5000, works: [], known_herbs: [], price_mult: 1, is_rented: false, can_leave_abode: true,
      plots: [{ plot_index: 0, herb_id: "h", herb_name: "Ngung Khi Thao", progress: 0.5, seasons_left: 2, ripe: false }],
    },
    items: [], totalItems: 0, lockFlagsVerified: true, inheritAbode: true, reattuneAbode: false, priorityItemIds: [],
    extraPerks: 0, karmaRemainingBeforePerks: 5, birthMode: "thien_dinh", disabled: false, lang: "en",
    onToggleInheritAbode: noop, onToggleReattuneAbode: noop, onTogglePriorityItem: noop, onClearPriorityItems: noop,
    onChangeExtraPerks: noop, ...over,
  }));
}

/** `abode_detail` for a rented residence: `has_abode` with the rented grade, and a herb planted in it. */
const RENTED: AbodeDetailView = {
  has_abode: true, abode_grade: 2, abode_slot: null, place_id: "l51", place_name: "Rented Residence (Grade 2)", qi_density: 1.2,
  array_level: 0, unpaid_seasons: 0, player_balance: 5000, works: [], known_herbs: [], price_mult: 1, is_rented: true, can_leave_abode: false,
  plots: [{ plot_index: 0, herb_id: "ngung_khi_thao", herb_name: "Ngung Khi Thao", progress: 0.5, seasons_left: 2, ripe: false }],
};
/** What `succession_detail` sends when the player owns no Cave Abode. */
const NO_ABODE = { abode_place_name: null, abode_grade: null, abode_reattune_fee_lt: null } as const;

/** Text of the element carrying `data-testid="id"` (leaf elements only). */
function textOf(html: string, id: string): string | null {
  return new RegExp(`data-testid="${id}"[^>]*>([^<]*)<`).exec(html)?.[1] ?? null;
}

describe("T-022 selection state", () => {
  it("clears extra choices, pins, abode choices and the armed confirmation on every change of path", () => {
    assertPathCleared(run(loadedHeir(), { type: "select_heir", heirId: "h2", currentHeirId: "h1" }), "another heir");
    const reborn = run(loadedHeir(), { type: "toggle_rebirth", kind: "rebirth_origin", originId: "tan_tu" });
    assertPathCleared(reborn, "rebirth");
    assert.equal(reborn.rebirth.selectionKind, "rebirth_origin");

    const rebirthExtras = run(reborn, { type: "set_extra_perks", count: 3 });
    assertPathCleared(run(rebirthExtras, { type: "toggle_rebirth", kind: "rebirth_origin", originId: "tan_tu" }), "rebirth cancelled");
    assertPathCleared(
      run(rebirthExtras, { type: "edit_rebirth", config: { ...rebirthExtras.rebirth, birthMode: "tu_dinh" } }), "birth mode changed");
    assertPathCleared(run(loadedHeir(), { type: "reset" }), "new life started");
    assertPathCleared(run(loadedHeir(), { type: "sync_life", lifeKey: "h1|false" }), "another life loaded");
  });

  it("selecting an heir cancels a selected rebirth", () => {
    const state = run(
      createInitialSelection("p1|true"),
      { type: "toggle_rebirth", kind: "rebirth_origin", originId: "gia_toc" },
      { type: "set_extra_perks", count: 1 },
      { type: "select_heir", heirId: "h1", currentHeirId: null },
    );
    assert.equal(state.rebirth.selectionKind, "none");
    assertPathCleared(state, "heir after rebirth");
  });

  it("keeps choices while the path stays the same, and drops only the armed confirmation", () => {
    const same = run(loadedHeir(), { type: "select_heir", heirId: "h1", currentHeirId: "h1" });
    assert.deepEqual([same.extraPerks, same.priorityItemIds, same.reattuneAbode, same.armedAction], [2, ["i1"], true, null]);
    assert.equal(run(same, { type: "sync_life", lifeKey: "p1|true" }), same);
    const named = run(
      createInitialSelection(), { type: "toggle_rebirth", kind: "rebirth_origin", originId: "tan_tu" }, { type: "set_extra_perks", count: 2 });
    assert.equal(run(named, { type: "edit_rebirth", config: { ...named.rebirth, name: "Linh" } }).extraPerks, 2);
    assert.equal(run(named, { type: "toggle_rebirth", kind: "rebirth_origin", originId: "tong_mon" }).extraPerks, 2);
  });

  it("caps pins at three, keeps pin order and prunes items that can no longer pass on", () => {
    const pins = run(createInitialSelection(), ...["a", "b", "c", "d"].map((itemId) => ({ type: "toggle_pin", itemId }) as const));
    assert.deepEqual(pins.priorityItemIds, ["a", "b", "c"]);
    assert.deepEqual(run(pins, { type: "toggle_pin", itemId: "a" }, { type: "toggle_pin", itemId: "d" }).priorityItemIds, ["b", "c", "d"]);
    assert.deepEqual(run(pins, { type: "prune_pins", eligibleIds: new Set(["a", "c"]) }).priorityItemIds, ["a", "c"]);
    assert.equal(run(pins, { type: "prune_pins", eligibleIds: new Set(["a", "b", "c"]) }), pins);
  });
});

describe("T-022 succeed_life commands", () => {
  it("sends an heir's estate choices and no rebirth field", () => {
    assert.deepEqual(buildHeirCommand("h1", loadedHeir()), {
      kind: "succeed_life", heir_id: "h1", inherit_abode: true, reattune_abode: true, priority_item_ids: ["i1"], extra_perks: 2,
    });
    const bare = buildHeirCommand(null, { ...loadedHeir(), inheritAbode: false, priorityItemIds: [], extraPerks: 0 });
    assert.deepEqual(bare, {
      kind: "succeed_life", heir_id: null, inherit_abode: false, reattune_abode: false, priority_item_ids: null, extra_perks: null,
    });
  });

  it("sends no estate field for a rebirth and never buys extra choices for a Self-Made life", () => {
    const fated = buildRebirthCommand({ ...createInitialRebirthConfig(), name: "  Linh " }, 2);
    assert.deepEqual(
      [fated.heir_id, fated.inherit_abode, fated.reattune_abode, fated.priority_item_ids, fated.extra_perks, fated.rebirth_name],
      [null, null, null, null, 2, "Linh"]);
    assert.equal(fated.rebirth_custom_talents, null);
    const custom = buildRebirthCommand({ ...createInitialRebirthConfig(), birthMode: "tu_dinh" }, 2);
    assert.equal(custom.extra_perks, null);
    assert.deepEqual(custom.rebirth_custom_purities, { kim: 60, moc: 60 });
  });
});

describe("T-022 extra Destiny choices", () => {
  it("are bounded by Karma left after the path cost, three at most, none for a Self-Made life", () => {
    assert.equal(maxExtraPerks("thien_dinh", 10, 1), 3);
    assert.equal(maxExtraPerks("thien_dinh", 3, 1), 2);
    assert.equal(maxExtraPerks("thien_dinh", 1, 3), 0);
    assert.equal(maxExtraPerks("thien_dinh", null, 0), 0);
    assert.equal(maxExtraPerks("tu_dinh", 10, 0), 0);
    // An heir keeps the predecessor's birth mode whatever the rebirth form says.
    assert.equal(effectiveBirthMode(false, "thien_dinh", "tu_dinh"), "tu_dinh");
    assert.equal(effectiveBirthMode(false, "tu_dinh", "thien_dinh"), "thien_dinh");
    assert.equal(effectiveBirthMode(true, "tu_dinh", "thien_dinh"), "tu_dinh");
  });

  it("offers no purchase to a Self-Made life", () => {
    assert.doesNotMatch(renderEstate({ birthMode: "tu_dinh" }), /btn-extra-perks-/);
    assert.match(renderEstate({ karmaRemainingBeforePerks: 1 }), /disabled="" data-testid="btn-extra-perks-2"/);
  });
});

describe("T-022 heirloom and purse preview", () => {
  it("refuses what the settlement refuses", () => {
    assert.equal(heirloomBlock(item("a", { bound: true }), 1), "bound");
    assert.equal(heirloomBlock(item("a", { consigned: true }), 1), "consigned");
    assert.equal(heirloomBlock(item("a", { lost: true }), 1), "lost");
    assert.equal(heirloomBlock(item("a", { kind: "pill", template_id: "truc_co_dan" }), 1), "breakthrough");
    assert.equal(heirloomBlock(item("a", { kind: "herb", planted: true }), 1), "planted");
    assert.equal(heirloomBlock(item("a", { kind: "cong_phap", tier: 3 }), 1), "tier");
    assert.equal(heirloomBlock(item("a", { kind: "cong_phap", tier: 2 }), 1), null);
    assert.equal(heirloomBlock(item("a", { is_natal: true, reserved: true }), 1), null);
  });

  it("fills three heirloom and five spare places in settlement order, pins first", () => {
    const items = [
      ...Array.from({ length: 7 }, (_, i) => item(`m${i}`, { value_lt: 100 - i })),
      item("sword", { kind: "artifact", tier: 1, equipped: true }),
      item("relic", { kind: "artifact", tier: 0, unique: true }),
      item("seal", { kind: "phu_bao", tier: 2 }),
      item("ring", { kind: "artifact", tier: 4, equipped: true }),
    ];
    const plain = planHeirlooms(items, []);
    assert.deepEqual([...plain.fates].filter(([, f]) => f === "heirloom").map(([id]) => id).sort(), ["relic", "ring", "seal"]);
    assert.equal(plain.fates.get("sword"), "lost");
    assert.deepEqual([plain.heirloomCount, plain.miscCount, plain.lostCount], [3, 5, 3]);

    const pinned = planHeirlooms(items, ["m6", "sword"]);
    assert.deepEqual(["m6", "sword", "relic", "seal", "ring"].map((id) => pinned.fates.get(id)), ["pinned", "pinned", "heirloom", "lost", "lost"]);
    assert.deepEqual([pinned.heirloomCount, pinned.miscCount, pinned.lostCount], [3, 5, 3]);
  });

  it("ranks worn gear as heirlooms, but not a practised manual or a slotted talisman", () => {
    const { fates } = planHeirlooms([
      item("sword", { kind: "artifact", equipped: true, equipped_slot: "weapon" }),
      item("manual", { kind: "cong_phap", tier: 0, equipped: true, equipped_slot: "manual" }),
      item("charm", { kind: "talisman", equipped: true, equipped_slot: "talisman" }),
    ], []);
    assert.deepEqual(["sword", "manual", "charm"].map((id) => fates.get(id)), ["heirloom", "misc", "misc"]);
  });

  it("splits the purse into tax, over-cap excess and the heir's share without losing a stone", () => {
    assert.deepEqual(previewEstatePurse(5000, 1200), { gross: 5000, tax: 2500, overCap: 1300, heirShare: 1200 });
    assert.deepEqual(previewEstatePurse(31, 15), { gross: 31, tax: 16, overCap: 0, heirShare: 15 });
    for (let gross = 0; gross < 3000; gross += 37) {
      const p = previewEstatePurse(gross, Math.min(Math.floor(gross * 0.5), 200));
      assert.equal(p.tax + p.overCap + p.heirShare, gross);
      assert.ok(p.tax >= 0 && p.overCap >= 0);
    }
    assert.deepEqual([1, 2, 3, 4, 5].map(abodeReattuneFee), [50, 100, 200, 400, 800]);
  });

  it("shows the purse split, the fee and each item's fate for the selected heir", () => {
    const html = renderEstate({
      items: [item("a"), item("b")], totalItems: 3, priorityItemIds: ["b"], reattuneAbode: true,
      blockedItems: [{ item: item("c", { bound: true }), block: "bound" }],
    });
    assert.match(textOf(html, "succession-purse-gross") ?? "", /5,000/);
    assert.match(textOf(html, "succession-purse-tax") ?? "", /2,500/);
    assert.match(textOf(html, "succession-purse-overcap") ?? "", /1,300/);
    assert.match(textOf(html, "succession-purse-heir") ?? "", /1,200/);
    assert.match(textOf(html, "succession-purse-fee") ?? "", /200/);
    assert.match(html, /data-testid="heirloom-item-b" data-fate="pinned"/);
    assert.match(html, /data-testid="heirloom-item-a" data-fate="misc"/);
    assert.match(html, /heirloom-blocked-c/);
    assert.match(html, /Planted herbs pass with the abode/);
    assert.doesNotMatch(html, /succession-reattune-warning/);
  });

  it("warns when the estate share cannot cover re-attunement, and hides the option for a grade 1 abode", () => {
    assert.match(renderEstate({ activeHeir: { ...HEIR, estate_lt: 100 }, reattuneAbode: true }), /succession-reattune-warning/);
    const g1 = renderEstate({ data: view({ abode_place_name: "Hut", abode_grade: 1, abode_reattune_fee_lt: 50 }), reattuneAbode: true });
    assert.doesNotMatch(g1, /btn-abode-escrow-reattune|succession-purse-fee/);
    assert.match(renderEstate({ inheritAbode: false }), /Planted herbs are lost without the abode/);
  });

  it("does not promise abode inheritance, re-attunement or herb survival for a rented residence or a grade 0 abode", () => {
    // Stale choices from before the views loaded must not bring the fee back.
    const chosen = { inheritAbode: true, reattuneAbode: true };
    // The second view omits the abode fields, so only `is_rented` can tell the residence is not owned.
    for (const data of [view(NO_ABODE), view()]) {
      const rented = renderEstate({ data, abodeData: RENTED, ...chosen });
      assert.match(rented, /No Cave Abode to pass on\./);
      assert.doesNotMatch(rented, /btn-abode-escrow-toggle|btn-abode-escrow-free|btn-abode-escrow-reattune/);
      assert.doesNotMatch(rented, /succession-purse-fee|succession-reattune-warning|>G2</);
      assert.match(rented, /Planted herbs are lost without the abode \(1\)/);
      assert.doesNotMatch(rented, /Planted herbs pass with the abode/);
      // The purse and the lost herbs are still real.
      assert.match(textOf(rented, "succession-purse-gross") ?? "", /5,000/);
      assert.match(rented, /Ngung Khi Thao/);
    }

    for (const data of [view(NO_ABODE), view()]) {
      const zeroGrade = renderEstate({ data, abodeData: { ...RENTED, is_rented: false, abode_grade: 0, abode_slot: "slot_1", plots: [] }, ...chosen });
      assert.match(zeroGrade, /No Cave Abode to pass on\./);
      assert.doesNotMatch(zeroGrade, /btn-abode-escrow-toggle/);
    }
  });

  it("offers an owned abode whose place has no name while the abode view is still loading", () => {
    const html = renderEstate({ data: view({ abode_place_name: null, abode_grade: 2, abode_reattune_fee_lt: 100 }), abodeData: null });
    assert.match(html, /btn-abode-escrow-toggle/);
    assert.match(html, /btn-abode-escrow-reattune/);
  });

  it("submits only the abode choices the estate can honour", () => {
    const submit = (abode: ReturnType<typeof resolveInheritableAbode>, inherit = true) => {
      const cmd = buildHeirCommand("h1", { ...loadedHeir(), ...effectiveHeirAbodeChoice(abode, inherit, true) });
      return [cmd.inherit_abode, cmd.reattune_abode];
    };
    const rented = resolveInheritableAbode(view(NO_ABODE), RENTED);
    assert.deepEqual([rented.hasAbode, rented.canReattune, rented.reattuneFee, rented.known], [false, false, 0, true]);
    assert.deepEqual(submit(rented), [false, false]);
    assert.deepEqual(submit(resolveInheritableAbode(view(), RENTED)), [false, false]);

    const g1 = resolveInheritableAbode(view({ abode_place_name: "Hut", abode_grade: 1, abode_reattune_fee_lt: 50 }), null);
    assert.deepEqual([g1.hasAbode, g1.canReattune], [true, false]);
    assert.deepEqual(submit(g1), [true, false]);
    const g3 = resolveInheritableAbode(view(), { ...RENTED, is_rented: false, abode_grade: 3, place_name: "Crane Cave" });
    assert.deepEqual([g3.placeName, g3.prevGrade, g3.stepDownGrade, g3.reattuneFee], ["Crane Cave", 3, 2, 200]);
    assert.deepEqual(submit(g3), [true, true]);
    assert.deepEqual(submit(g3, false), [false, false]);

    // `inherit_abode: false` releases the abode, so an unloaded abode never turns into a refusal.
    const unknown = resolveInheritableAbode(view(), null);
    assert.deepEqual([unknown.hasAbode, unknown.known], [false, false]);
    assert.equal(submit(unknown)[0], true);

    // A legacy escrow without a grade never borrows the rented grade or name.
    const partial = resolveInheritableAbode(view({ abode_escrow: { place_id: "l9" } }), RENTED);
    assert.deepEqual([partial.hasAbode, partial.prevGrade, partial.placeName], [true, 1, null]);
  });

  it("promises nothing to a rebirth", () => {
    const html = renderEstate({ rebirthSelected: true, items: [item("a")], totalItems: 1 });
    assert.match(html, /succession-estate-forfeit/);
    assert.match(html, /succession-abode-forfeit/);
    assert.match(html, /data-testid="heirloom-item-a" data-fate="lost"/);
    assert.match(html, /disabled="" aria-pressed="false" data-testid="btn-pin-heirloom-a"/);
    assert.doesNotMatch(html, /succession-estate-purse|btn-abode-escrow/);
  });
});

describe("T-022 Karma ledger and carryover", () => {
  const fresh = { major_quest_clear: 1, legendary_quest_clear: 2 };

  it("separates credited, projected and absent deed Karma without inventing entries", () => {
    const dead = summarizeKarmaLedger(view({ fresh_karma_breakdown: fresh }));
    assert.deepEqual([dead.status, dead.freshBonus, dead.otherKarma], ["credited", 3, 9]);
    const alive = summarizeKarmaLedger(view({ fresh_karma_breakdown: fresh, post_death: false }));
    assert.deepEqual([alive.status, alive.freshBonus, alive.otherKarma], ["projected", 3, 12]);
    assert.deepEqual(summarizeKarmaLedger(view({ peak_realm_index: 4 })).entries, []);
    assert.equal(summarizeKarmaLedger(view()).status, "none");
    assert.equal(summarizeKarmaLedger(view({ past_lives_count: 0 })).status, "first_life");
    assert.equal(summarizeKarmaLedger(view({ birth_mode: "tu_dinh" })).status, "ineligible");
    assert.equal(summarizeKarmaLedger(view({ playthrough_mode: "sandbox" })).status, "ineligible");
  });

  it("renders the balance, the spend and the breakdown in the Karma bar", () => {
    const ledger = summarizeKarmaLedger(view({ fresh_karma_breakdown: fresh }));
    const html = renderToStaticMarkup(createElement(SuccessionKarmaBar, { karmaTotal: 12, spendKarma: 3, ledger, postDeath: true, lang: "en" }));
    assert.equal(textOf(html, "succession-karma-remaining"), "9");
    assert.match(textOf(html, "succession-karma-fresh") ?? "", /\+3 \(included\)/);
    assert.match(html, /Major Quest Clears/);
  });

  it("lists live Codex counts and warns when this life writes nothing", () => {
    const codex: CodexStateView = {
      books: [], discovered_count: 41, total_count: 900, achievements: ["a"], unlocked_origins: [], entries: [], past_lives: [],
      achievements_total: 50, achievement_rows: [{ id: "a", name: "A", unlocked: true }, { id: "b", name: "B", unlocked: false }],
      eligibility_ok: true,
    };
    const render = (c: CodexStateView | null): string => renderToStaticMarkup(
      createElement(SuccessionCarryoverPanel, { codex: c, pastLivesCount: 2, karmaAfter: 7, lang: "en" }));
    const html = render(codex);
    assert.deepEqual(
      ["codex", "achievements", "past-lives", "karma"].map((k) => textOf(html, `succession-carryover-${k}`)), ["41 / 900", "1 / 50", "2", "7"]);
    assert.doesNotMatch(html, /succession-carryover-ineligible/);
    assert.match(render({ ...codex, eligibility_ok: false }), /succession-carryover-ineligible/);
    assert.equal(textOf(render(null), "succession-carryover-codex"), "—");
  });

  it("names causes of death instead of printing slugs", () => {
    assert.equal(formatDeathCause("old_age", "en"), "died of old age");
    assert.deepEqual(
      (["en", "vi", "zh_CN"] as const).map((lang) => formatDeathCause("peaceful_retirement", lang)),
      ["retired peacefully", "quy ẩn thanh nhàn", "安然归隐"]);
    assert.doesNotMatch(formatDeathCause("some_new_cause", "en"), /_/);
  });

  it("states the real root limit of the Void variant", () => {
    const voidRoot = CUSTOM_VARIANTS.find((v) => v.id === "hu_khong")!;
    assert.deepEqual(
      (["en", "vi", "zh_CN"] as const).map((lang) => variantRequirementText(voidRoot, lang)),
      ["Requires at most 2 base elements.", "Yêu cầu tối đa 2 ngũ hành.", "最多选择 2 种基础灵根。"]);
    assert.match(variantRequirementText({ ...voidRoot, maxElements: 1 }, "en"), /Single Root/);
  });

  it("hides paid lineages the backend does not offer", () => {
    const html = renderToStaticMarkup(createElement(SuccessionRebirthPanel, {
      data: view(), config: createInitialRebirthConfig(), karmaTotal: 12, disabled: false, lang: "en", onChange: noop, onSelectRebirth: noop,
    }));
    assert.doesNotMatch(html, /btn-rebirth-lineage-/);
    assert.match(html, /btn-rebirth-origin-tan_tu/);
  });
});

describe("T-022 file hygiene", () => {
  it("keeps every succession file under 550 lines, LF only and free of raw colours", () => {
    const dir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), DIR);
    for (const name of fs.readdirSync(dir)) {
      const raw = fs.readFileSync(path.join(dir, name), "utf8");
      assert.ok(raw.split("\n").length <= 550, `${name}: too long`);
      assert.doesNotMatch(raw, /\r/, `${name}: CR`);
      assert.doesNotMatch(raw, /\bas\s+any\b|#[0-9a-fA-F]{3,8}\b|\b(?:rgb|hsl)a?\s*\(/, `${name}: raw colour or any`);
    }
  });
});
