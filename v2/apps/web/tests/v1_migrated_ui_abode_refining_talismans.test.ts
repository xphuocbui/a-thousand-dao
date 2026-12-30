/**
 * Wave 15 Stage S2c (`U11`) — v1->v2 Frontend UI Contract Migration:
 * Abode Screen, Refining 4-Tab Workbench & Talismans Screen/Touchpoints.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `unit/ui/ui_abode_screen_test.gd`
 * - `unit/ui/ui_craft_abode_and_refining_test.gd`
 * - `unit/ui/ui_refining_window_test.gd`
 * - `unit/ui/ui_talisman_screen_test.gd`
 * - `unit/ui/ui_talisman_touchpoints_test.gd`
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
      if (specifier.endsWith("/components/index.js")) {
        const resolverPath = path.resolve(parentDir, specifier.slice(0, -8) + "asset_resolvers.ts");
        if (fs.existsSync(resolverPath)) {
          return nextResolve(pathToFileURL(resolverPath).href, context);
        }
      }
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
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
  ABODE_DIVIDER_URL,
  ABODE_EMBLEM_URL,
  ABODE_HUD_LT_URL,
  ABODE_HUD_QI_URL,
  ABODE_HUD_SECT_URL,
  ABODE_SEAL_JADE_URL,
  resolveAbodeHerbIcon,
  resolveAbodePlacePlate,
  resolveAbodeWorkIcon,
} = await import("../src/ui/windows/abode/abode_helpers.js");
const {
  computeAbodeHeaderActions,
  computeAbodeWorkDisplay,
  evaluateAbodeActionFlags,
} = await import("../src/ui/windows/abode/abode_logic.js");
const {
  MULTI_JOB_KINDS,
  REFINING_ALCHEMY_ICON,
  REFINING_DIAGRAM_ICON,
  REFINING_FORGE_ICON,
  REFINING_LT_ICON,
  REFINING_TABS,
  VALID_ARTIFACT_BASES,
  isAlchemyRecipe,
  resolveRecipeIcon,
} = await import("../src/ui/windows/refining/refining_helpers.js");
const {
  buildRefiningItemOpCommand,
  buildRefiningMultiCommand,
  clampMultiJobTier,
  filterSealableCombatTalismans,
  formatRefiningRecipeTier,
  getAllowedMultiJobTiers,
} = await import("../src/ui/windows/refining/refining_logic.js");
const {
  TALISMAN_HALL_ICON,
  TALISMAN_MANUAL_ICON,
  TALISMAN_PHU_BAO_ICON,
  TALISMAN_SEAL_ICON,
  TALISMAN_TABS,
  resolveTalismanIcon,
} = await import("../src/ui/windows/talismans/talisman_helpers.js");
const {
  GUARD_OPTIONS,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanTierLabel,
  hasActiveSlottedPhuBao,
  normalizeTalismanGuardRule,
  sumTalismanTotalCharges,
} = await import("../src/ui/windows/talismans/talisman_logic.js");

describe("U11 Abode Screen UI & logic contracts", () => {
  it("evaluates unclaimed, rented, and owned cave-abode ownership flags cleanly", () => {
    assert.equal(computeAbodeHeaderActions, evaluateAbodeActionFlags);

    const unclaimed = evaluateAbodeActionFlags({
      has_abode: false,
      is_rented: false,
      can_leave_abode: false,
    });
    assert.deepEqual(unclaimed, {
      isRented: false,
      hasCaveAbode: false,
      canRaiseGrade: false,
      showClaimAndRent: true,
      showClaimAbode: true,
      showLeaveAbode: false,
    });

    const rented = evaluateAbodeActionFlags({
      has_abode: true,
      is_rented: true,
      can_leave_abode: true,
    });
    assert.deepEqual(rented, {
      isRented: true,
      hasCaveAbode: false,
      canRaiseGrade: false,
      showClaimAndRent: false,
      showClaimAbode: true,
      showLeaveAbode: false,
    });

    const caveOwned = evaluateAbodeActionFlags({
      has_abode: true,
      is_rented: false,
      can_leave_abode: true,
    });
    assert.deepEqual(caveOwned, {
      isRented: false,
      hasCaveAbode: true,
      canRaiseGrade: true,
      showClaimAndRent: false,
      showClaimAbode: false,
      showLeaveAbode: true,
    });

    const originCave = evaluateAbodeActionFlags({
      has_abode: true,
      is_rented: false,
      can_leave_abode: false,
    });
    assert.equal(originCave.hasCaveAbode, true);
    assert.equal(originCave.showLeaveAbode, false);
  });

  it("displays pre-scaled abode work cost without double-multiplying by price_mult and clamps progress", () => {
    const partial = computeAbodeWorkDisplay({ cost_lt: 450, saved_lt: 150 }, 1.5);
    assert.deepEqual(partial, { costLt: 450, pct: 33, badgePriceMult: 1.5 });

    const overfunded = computeAbodeWorkDisplay({ cost_lt: 200, saved_lt: 350 }, 0.8);
    assert.deepEqual(overfunded, { costLt: 200, pct: 100, badgePriceMult: 0.8 });

    const zeroCost = computeAbodeWorkDisplay({ cost_lt: 0, saved_lt: 0 }, 0);
    assert.deepEqual(zeroCost, { costLt: 0, pct: 100, badgePriceMult: 1 });

    const nonFinite = computeAbodeWorkDisplay({ cost_lt: Number.NaN, saved_lt: Number.POSITIVE_INFINITY }, -2);
    assert.deepEqual(nonFinite, { costLt: 0, pct: 100, badgePriceMult: 1 });
  });

  it("resolves verified on-disk painted art for abode chrome, herbs, works, and place plates", () => {
    for (const url of [
      ABODE_EMBLEM_URL,
      ABODE_HUD_QI_URL,
      ABODE_HUD_LT_URL,
      ABODE_HUD_SECT_URL,
      ABODE_DIVIDER_URL,
      ABODE_SEAL_JADE_URL,
    ]) {
      assertAssetExists(url);
    }
    assertAssetExists(resolveAbodeHerbIcon("ngung_khi_thao"));
    assertAssetExists(resolveAbodeHerbIcon(null));
    assertAssetExists(resolveAbodePlacePlate("pl_start"));
    assertAssetExists(resolveAbodePlacePlate(undefined));

    assert.ok(resolveAbodeWorkIcon("focus_array", "formation").includes("gathering_array"));
    assert.ok(resolveAbodeWorkIcon("tu_linh_tran", "work").includes("gathering_array"));
    assert.ok(resolveAbodeWorkIcon("dan_room", "building").includes("alchemy_hall"));
    assert.ok(resolveAbodeWorkIcon("forge_hall", "building").includes("artifact_forge"));
    assert.ok(resolveAbodeWorkIcon("herb_field", "building").includes("spirit_fields"));
    assert.ok(resolveAbodeWorkIcon("ward_wall", "building").includes("warding_wall"));
    assert.ok(resolveAbodeWorkIcon("tended_abode", "work").includes("meditation_chamber"));
    for (const [wid, cat] of [
      ["focus_array", "formation"],
      ["dan_room", "building"],
      ["forge_hall", "building"],
      ["herb_field", "building"],
      ["ward_wall", "building"],
      ["tended_abode", "work"],
    ] as const) {
      assertAssetExists(resolveAbodeWorkIcon(wid, cat));
    }
  });

  it("preserves Abode arm-confirm, read-only locking, dynamic level caps, plots & ruin actions in JSX", () => {
    const hdr = readWin("abode", "AbodeHeaderActions.tsx");
    assert.ok(hdr.includes("confirmTakeResidence"), "renting over existing abode must arm confirm first");
    assert.ok(hdr.includes("confirmLeave"), "leaving cave abode must arm confirm first");
    assert.ok(hdr.includes("confirmOpenCave"), "opening wilderness cave must arm confirm first");
    assert.ok(hdr.includes("abandoning your cave abode"), "warning copy names cave abode abandonment");
    assert.equal(hdr.includes('op: "abode_sleep"'), false, "RC16-8B-P1-09: blind abode_sleep removed");
    assert.ok(hdr.includes("GREAT_PROJECT_KINDS"), "RC16-8B-P1-09: great project kind picker present");
    assert.ok(hdr.includes('data-testid="select-abode-gp-kind"'));
    assert.ok(hdr.includes('op: "scavenge_ruin"'));
    assert.ok(hdr.includes('op: "commission_own_great_project"'));

    const plots = readWin("abode", "AbodePlotsSection.tsx");
    assert.ok(plots.includes('op: "apply_plant_plan"'));
    assert.ok(plots.includes('kind: "retreat_until_ripe"'));
    assert.ok(plots.includes('op: "harvest_and_replant"'));
    assert.ok(plots.includes("disabled={busyCmd || activeHerb.length === 0 || plot.herb_id !== null}"));
    assert.ok(plots.includes("disabled={busyCmd || plot.herb_id === null || !plot.ripe}"));

    const works = readWin("abode", "AbodeWorksSection.tsx");
    assert.ok(works.includes("const hasExplicitMax = work.max_level > 0;"), "works with max_level 0 have no artificial ceiling");
    assert.ok(works.includes('work.category === "formation"') && works.includes('"formation_build"'));
    assert.ok(works.includes('"fund_building"') && works.includes('"build_work"'));
    assert.ok(works.includes("Math.max(1, Math.min(40, Number(ev.target.value) || 1))"));

    const routeSrc = readWin("abode", "route.tsx");
    assert.ok(routeSrc.includes("const busyOrLocked = busyCmd || props.locked;"));
    assert.ok(routeSrc.includes("unpaid_seasons > 0"));
  });
});

describe("U11 Refining 4-Tab Workbench UI & logic contracts", () => {
  it("exposes exact 4 refining tabs, 32 artifact bases, verified icons, and collision-free alchemy classification", () => {
    assert.deepEqual(
      REFINING_TABS.map((t) => t.id),
      ["recipes", "alchemy", "items", "kiln"],
    );
    assert.equal(VALID_ARTIFACT_BASES.length, 32);
    assert.deepEqual(MULTI_JOB_KINDS, ["seal_phu_bao"]);

    for (const url of [
      REFINING_FORGE_ICON,
      REFINING_ALCHEMY_ICON,
      REFINING_DIAGRAM_ICON,
      REFINING_LT_ICON,
      ...REFINING_TABS.map((t) => t.icon),
    ]) {
      assertAssetExists(url);
    }

    // Exact category check prevents artifact names containing "dan"/"pill" from being misclassified as alchemy.
    assert.equal(isAlchemyRecipe({ category: "alchemy", recipe_id: "tu_khi_dan", name: "Tụ Khí Đan" }), true);
    assert.equal(isAlchemyRecipe({ category: " Alchemy ", recipe_id: "truc_co_dan", name: "Trúc Cơ Đan" }), true);
    assert.equal(isAlchemyRecipe({ category: "forge", recipe_id: "dan_kiem", name: "Đan Kiếm" }), false);
    assert.equal(isAlchemyRecipe({ category: "named_forge", recipe_id: "pill_furnace_bell", name: "Bell" }), false);

    assertAssetExists(resolveRecipeIcon({ recipe_id: "tu_khi_dan", category: "alchemy", tier: 1, name: "Tụ Khí Đan" }));
    assertAssetExists(resolveRecipeIcon({ recipe_id: "phi_kiem", category: "forge", tier: 3, name: "Phi Kiếm" }));
  });

  it("formats recipe tiers, clamps seal_phu_bao multi-job tiers to 3..5, and filters sealable combat talismans", () => {
    assert.equal(formatRefiningRecipeTier(0), "T1");
    assert.equal(formatRefiningRecipeTier(1), "T1");
    assert.equal(formatRefiningRecipeTier(3.9), "T3");
    assert.equal(formatRefiningRecipeTier(9), "T5");

    assert.deepEqual(getAllowedMultiJobTiers("seal_phu_bao"), [3, 4, 5]);
    assert.deepEqual(getAllowedMultiJobTiers("custom_kiln"), [1, 2, 3, 4, 5]);
    assert.equal(clampMultiJobTier("seal_phu_bao", 1), 3);
    assert.equal(clampMultiJobTier("seal_phu_bao", Number.NaN), 3);
    assert.equal(clampMultiJobTier("seal_phu_bao", 5), 5);
    assert.equal(clampMultiJobTier("seal_phu_bao", 8), 5);
    assert.equal(clampMultiJobTier("other", 0), 1);

    const makeTal = (id: string, useKind: string, overrides?: Partial<{
      is_phu_bao: boolean;
      reserved: boolean;
      consigned: boolean;
      charges: number;
    }>) => ({
      item_id: id,
      name: id,
      template_id: id,
      is_phu_bao: overrides?.is_phu_bao ?? false,
      charges: overrides?.charges ?? 2,
      max_charges: 3,
      qty: 1,
      tier: 2,
      use_kind: useKind,
      slotted: false,
      slot_index: null,
      guard_rule: "auto",
      active: false,
      active_contexts: [],
      reserved: overrides?.reserved ?? false,
      consigned: overrides?.consigned ?? false,
    });

    const filtered = filterSealableCombatTalismans([
      makeTal("ok_art", "combat_art"),
      makeTal("ok_evade", "evade"),
      makeTal("ok_combat", "combat"),
      makeTal("no_pb", "combat_art", { is_phu_bao: true }),
      makeTal("no_res", "combat_art", { reserved: true }),
      makeTal("no_con", "combat_art", { consigned: true }),
      makeTal("no_chg", "combat_art", { charges: 0 }),
      makeTal("no_empty", ""),
      makeTal("no_prep_o", "prep_offense"),
      makeTal("no_prep_d", "prep_defense"),
      makeTal("no_bt", "breakthrough"),
      makeTal("no_util", "utility"),
    ]);
    assert.deepEqual(
      filtered.map((t) => t.item_id),
      ["ok_art", "ok_evade"],
    );
  });

  it("routes refining multi-job begin/step/cancel and artifact upgrade/reattune commands cleanly", () => {
    const beginCmd = buildRefiningMultiCommand({
      op: "multi_begin",
      activeJob: null,
      jobKind: "seal_phu_bao",
      selectedTalismanId: "tal_9",
      selectedTier: 2,
      selectedMaterials: ["m1", "m1"],
      sealArtKey: "  kiem_khi  ",
    });
    assert.deepEqual(beginCmd, {
      kind: "refining_op",
      op: "multi_begin",
      item_id: "tal_9",
      recipe_id: "seal_phu_bao",
      tier: 3,
      material_ids: ["m1", "m1"],
      extra_key: "kiem_khi",
    });

    const cancelSeal = buildRefiningMultiCommand({
      op: "multi_end",
      activeJob: "seal_phu_bao",
      jobKind: "seal_phu_bao",
      selectedTalismanId: "",
      selectedTier: 3,
      selectedMaterials: [],
      sealArtKey: null,
    });
    assert.deepEqual(cancelSeal, {
      kind: "talisman_op",
      op: "cancel_sealing_job",
      pattern_id: "seal_phu_bao",
      item_id: null,
      slot_index: null,
      flag: null,
    });

    const endRegular = buildRefiningMultiCommand({
      op: "multi_end",
      activeJob: "forge_vessel",
      jobKind: "forge_vessel",
      selectedTalismanId: "",
      selectedTier: 4,
      selectedMaterials: [],
    });
    assert.equal(endRegular.kind, "refining_op");
    if (endRegular.kind === "refining_op") {
      assert.equal(endRegular.op, "multi_end");
      assert.equal(endRegular.recipe_id, null);
    }

    const commRaise = buildRefiningItemOpCommand({
      op: "commission_tier_raise",
      itemId: "art_1",
      zeroBasedTier: 2,
      selectedMaterials: ["mat_a"],
    });
    assert.equal(commRaise.tier, 4);
    assert.equal(commRaise.extra_key, null);

    const maxRaise = buildRefiningItemOpCommand({
      op: "commission_tier_raise",
      itemId: "art_2",
      zeroBasedTier: 4,
      selectedMaterials: [],
    });
    assert.equal(maxRaise.tier, 5);

    const reattune = buildRefiningItemOpCommand({
      op: "reattune_masterwork_art",
      itemId: "art_3",
      zeroBasedTier: 3,
      selectedMaterials: ["mat_b"],
    });
    assert.equal(reattune.tier, 4);
    assert.equal(reattune.extra_key, null);
    assert.deepEqual(reattune.material_ids, ["mat_b"]);
  });

  it("enforces RefiningItemsTab, Kiln, and RecipesTab structural guards", () => {
    const itemsSrc = readWin("refining", "RefiningItemsTab.tsx");
    assert.ok(
      itemsSrc.includes('const blockedMaxTier = op === "commission_tier_raise" && (atMaxTier || it.is_zero_stat || selectedMaterials.length === 0);'),
    );
    assert.ok(itemsSrc.includes('const alreadyNatal = op === "attune_natal" && it.is_natal;'));
    assert.ok(itemsSrc.includes('const blockedReattune = op === "reattune_masterwork_art" && it.grade < 3;'));
    assert.ok(itemsSrc.includes('const blockedTemper = op === "temper_affixes" && (it.affix_count ?? 1) === 0;'));
    assert.ok(itemsSrc.includes("badge-refining-natal-nurture-"));

    const kilnSrc = readWin("refining", "RefiningKilnAndNamedTab.tsx");
    assert.ok(kilnSrc.includes("rec.unique === true"));
    assert.ok(kilnSrc.includes("rec.grade >= 4"));
    assert.ok(kilnSrc.includes('const needsActiveJob = op !== "multi_begin" && !hasActiveJob;'));
    assert.ok(kilnSrc.includes('const continueNeedsPaused = op === "multi_continue" && !isJobPaused;'));

    const recipesSrc = readWin("refining", "RefiningRecipesTab.tsx");
    const alchemySrc = readWin("refining", "RefiningAlchemyTab.tsx");
    assert.ok(alchemySrc.includes("disabled={busyCmd || blockReason !== null}"));
    assert.ok(recipesSrc.includes("disabled={busyCmd || !canForge}"));
    assert.ok(recipesSrc.includes('op: isNamedBlueprintRow ? "named_forge" : "custom_forge"'));
  });
});

describe("U11 Talismans Screen & Touchpoints UI contracts", () => {
  it("exposes 3 tabs, 13 canonical guards, 5 utility contexts, and verified disk icons", () => {
    assert.deepEqual(
      TALISMAN_TABS.map((t) => t.id),
      ["draw", "arsenal", "guards"],
    );
    assert.equal(GUARD_OPTIONS.length, 13);
    assert.deepEqual(VALID_UTILITY_CONTEXTS, [
      "breakthrough",
      "event",
      "travel",
      "evade",
      "conceal",
    ]);

    for (const url of [
      TALISMAN_HALL_ICON,
      TALISMAN_SEAL_ICON,
      TALISMAN_MANUAL_ICON,
      TALISMAN_PHU_BAO_ICON,
      ...TALISMAN_TABS.map((t) => t.icon),
    ]) {
      assertAssetExists(url);
    }
    assert.equal(resolveTalismanIcon("any_pb", true), TALISMAN_PHU_BAO_ICON);
    assertAssetExists(resolveTalismanIcon("hoa_cau", false, "fire"));
    assertAssetExists(resolveTalismanIcon("pha_canh", false, "metal"));
  });

  it("normalizes legacy guard rules, computes active Phù Bảo, stacked charges, tier labels & commands", () => {
    assert.equal(normalizeTalismanGuardRule(null), "auto");
    assert.equal(normalizeTalismanGuardRule("   "), "auto");
    assert.equal(normalizeTalismanGuardRule("own_health_pct <= 50"), "hp_le_50");
    assert.equal(normalizeTalismanGuardRule("OWN_HEALTH_PCT<=30"), "hp_le_30");
    assert.equal(normalizeTalismanGuardRule("own_health_pct  <  50"), "hp_lt_50");
    assert.equal(normalizeTalismanGuardRule("own_health_pct<25"), "hp_lt_25");
    assert.equal(normalizeTalismanGuardRule("cleanse_any"), "cleanse_any");
    assert.equal(normalizeTalismanGuardRule("nonexistent_rule"), "auto");

    assert.equal(
      hasActiveSlottedPhuBao([
        { is_phu_bao: true, slotted: true, charges: 2, reserved: false, consigned: false },
      ]),
      true,
    );
    assert.equal(
      hasActiveSlottedPhuBao([
        { is_phu_bao: false, slotted: true, charges: 2, reserved: false, consigned: false },
        { is_phu_bao: true, slotted: false, charges: 2, reserved: false, consigned: false },
        { is_phu_bao: true, slotted: true, charges: 0, reserved: false, consigned: false },
        { is_phu_bao: true, slotted: true, charges: 2, reserved: true, consigned: false },
        { is_phu_bao: true, slotted: true, charges: 2, reserved: false, consigned: true },
      ]),
      false,
    );

    assert.equal(
      sumTalismanTotalCharges([
        { charges: 3, qty: 2 },
        { charges: 1, qty: 0 },
        { charges: -5, qty: 4 },
      ]),
      7,
    );

    assert.equal(formatTalismanTierLabel(-1), "T1");
    assert.equal(formatTalismanTierLabel(0), "T1");
    assert.equal(formatTalismanTierLabel(2), "T3");
    assert.equal(formatTalismanTierLabel(4), "T5");
    assert.equal(formatTalismanTierLabel(9), "T5");

    assert.deepEqual(
      buildTalismanGuardCommand({ item_id: "tal_7", slot_index: 1 }, "own_health_pct <= 30"),
      {
        kind: "talisman_op",
        op: "set_talisman_guard",
        pattern_id: "hp_le_30",
        item_id: "tal_7",
        slot_index: 1,
        flag: null,
      },
    );
    assert.deepEqual(buildUnslotTalismanCommand({ item_id: "tal_7", slot_index: 1 }), {
      kind: "talisman_op",
      op: "unslot_talisman",
      pattern_id: null,
      item_id: "tal_7",
      slot_index: 1,
      flag: null,
    });
  });

  it("ensures crafting_talismans.json ships all 12 talismans with zero raw formula token leaks", () => {
    const raw = fs.readFileSync(path.join(REPO_ROOT, "assets/data/crafting_talismans.json"), "utf8");
    const parsed = JSON.parse(raw) as {
      talismans: ReadonlyArray<{ readonly id: string; readonly desc?: string; readonly name?: string }>;
    };
    assert.ok(parsed.talismans.length >= 12, `expected >= 12 talisman templates, got ${parsed.talismans.length}`);
    const forbidden = ["U_r[", "W4_tal", "c=", "0-Qi", "zero-qi", "ward_more", "0-spiritual-power"];
    for (const t of parsed.talismans) {
      const desc = t.desc ?? "";
      for (const tok of forbidden) {
        assert.equal(desc.includes(tok), false, `talisman ${t.id} desc leaks token ${tok}`);
      }
    }
  });

  it("enforces TalismanScreen & ArsenalTab utility-context, latch, and draw verification invariants", () => {
    const arsenalSrc = readWin("talismans", "TalismanArsenalTab.tsx");
    assert.ok(arsenalSrc.includes("if (tal.is_phu_bao) return [];"));
    assert.ok(arsenalSrc.includes('if (ctx === "breakthrough") return tpl === "pha_canh" || uk === "breakthrough";'));
    assert.ok(arsenalSrc.includes('if (ctx === "travel") return uk === "travel" || uk === "conceal";'));
    assert.ok(arsenalSrc.includes('if (ctx === "event") return uk === "evade" || uk === "conceal" || uk === "event";'));
    assert.ok(arsenalSrc.includes("disabled={busyCmd || drawBlock !== null}"));

    const drawSrc = readWin("talismans", "TalismanDrawCanvas.tsx");
    assert.ok(drawSrc.includes("disabled={busyCmd || drawBlock !== null}"));

    const routeSrc = readWin("talismans", "route.tsx");
    assert.ok(routeSrc.includes("disabled={busyOrLocked || !hasSlottedPhuBao}"));
    assert.ok(routeSrc.includes('op: "set_phu_bao_blind_auto_arm"'));
    assert.ok(routeSrc.includes('op: "set_phu_bao_safety_latch"'));
    // T-048: the server's CraftOutcomeDto reports a draw; owned counts are never compared to guess it.
    assert.ok(!routeSrc.includes("prevOwnedCount") && !drawSrc.includes("verifyDrawCount"));
    assert.ok(routeSrc.includes("useCraftRunner"));
  });
});
