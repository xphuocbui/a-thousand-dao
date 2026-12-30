/**
 * Wave 15 Sub-Lane `8B` mandatory regression suite (`11` RCs: `8` P1, `2` P2, `1` P3).
 *
 * Verifies every P1 runtime/contract invariant (`IC-W15-M1-C02A`, `IC-W15-M4-02`,
 * `IC-W15-M4-06`) and P2/P3 structural fix across all 9 core cultivation, combat,
 * and craft windows (`abode`, `beasts`, `character`, `dao_do`, `fight`, `inventory`,
 * `refining`, `talismans`, `tribulation`).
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

const {
  BEAST_RENAME_MAX_CHARS,
  expandMaterialCounts,
  filterBeastFeedCoreIds,
  filterCompanionAdvanceMaterials,
  normalizeBeastRename,
  reconcileMaterialCounts,
} = await import("../src/ui/windows/beasts/beasts_logic.js");
const {
  INTERACT_VERB_CATEGORIES,
  NPC_INTERACTION_CATALOG,
  buildConfirmCongPhapSlotCommand,
  buildInteractNpcCommand,
  buildReorderPlainArtCommand,
} = await import("../src/ui/windows/character/character_interact_catalog.js");
const { formatDaoStatKey } = await import("../src/ui/windows/dao_do/dao_filters.js");
const {
  buildApplyAdvisorPrepPresetCommand,
  buildSetCombatBeltPillCommand,
  createFightWireError,
  filterCombatBeltPills,
} = await import("../src/ui/windows/fight/formation_prep_helpers.js");
const {
  ARTIFACT_KINDS,
  classifySpecialInventoryItemHint,
  extractInnateOwnedElements,
  isArtifactComparisonKind,
  isCombatSlottableTalisman,
  isUsableInventoryItem,
  resolveSlotTalismanRecipeId,
  resolveTreasureUseSpec,
} = await import("../src/ui/windows/inventory/inventory_logic.js");
const { buildRefiningMultiCommand } = await import("../src/ui/windows/refining/refining_logic.js");
const {
  buildAttemptBreakthroughCommand,
  canUseTribulationTalisman,
  filterBreakthroughPills,
} = await import("../src/ui/windows/tribulation/tribulation_logic.js");

describe("Wave 15 8B P1 mandatory regression tests (8/8)", () => {
  it("RC15-8B-P1-01: beasts_natal_bind_disables_when_occupied_and_release_warns_violent_severance", () => {
    const src = readWin("beasts", "BeastsTab.tsx");
    assert.ok(src.includes("!beast.is_natal && (existingNatalOther !== null || beast.loyalty < 70)"));
    assert.ok(!src.includes("Displaces ${existingNatalOther.name}"));
    assert.ok(!src.includes("Replace ${existingNatalOther.name}"));
    assert.ok(src.includes("Confirm Release (+15 Tâm Ma, -10% Tu Vi)"));
    assert.ok(!src.includes("Confirm Release (+5 Tâm Ma)"));
  });

  it("RC15-8B-P1-02: beasts_feed_core_no_fallback_bound_filter_stack_expansion_and_nfc_rename", () => {
    const ore = { id: "i1", name: "Iron Ore", kind: "material", template_id: "iron_ore", qty: 3, bound: false, reserved: false, consigned: false };
    const wrongHerb = { id: "i2", name: "Herb", kind: "herb", template_id: "linh_chi", qty: 2, bound: false, reserved: false, consigned: false };
    const boundCore = { id: "i3", name: "Bound Bone", kind: "beast_material", template_id: "bone", qty: 5, bound: true, reserved: false, consigned: false };
    const deadCore = { id: "i4", name: "Legacy Core", kind: "beast_core", template_id: "core", qty: 2, bound: false, reserved: false, consigned: false };
    const validMat = { id: "i5", name: "Tiger Bone", kind: "beast_material", template_id: "tiger_bone", qty: 4, bound: false, reserved: false, consigned: false };
    const kindMap = new Map([ore, wrongHerb, boundCore, deadCore, validMat].map((x) => [x.id, x.kind]));

    // Empty authoritative feed_item_ids MUST NOT fall back to unfiltered inventory items.
    assert.deepEqual(filterBeastFeedCoreIds([], kindMap, [ore, wrongHerb, boundCore]), []);
    // Authoritative list still filters out bound items and dead "beast_core"/"core" kinds.
    assert.deepEqual(
      filterBeastFeedCoreIds(["i3", "i4", "i5"], kindMap, [boundCore, deadCore, validMat]),
      ["i5"],
    );

    // Advance/evolve material filter excludes bound items.
    assert.deepEqual(
      filterCompanionAdvanceMaterials([boundCore, validMat]).map((x) => x.id),
      ["i5"],
    );

    // Stack selection expands into repeated IDs (4 * 25 LT = 100 LT >= 80 LT) and clamps on reconcile.
    assert.deepEqual(expandMaterialCounts({ i5: 4 }), ["i5", "i5", "i5", "i5"]);
    assert.deepEqual(reconcileMaterialCounts({ i5: 10, stale: 2 }, [validMat]), { i5: 4 });

    // Decomposed Vietnamese string > 40 chars normalizes to NFC and caps at 40 code points.
    const decomposed = "Linh Thu\u0301 Ba\u0309n Me\u0323nh Hoang Ho\u0309a Ph\u01b0\u01a1\u0323ng Hoa\u0300ng Tu\u0323 Linh C\u01b0\u0323c Pha\u0309m";
    const cleaned = normalizeBeastRename(decomposed);
    assert.equal(cleaned, cleaned.normalize("NFC"));
    assert.ok(Array.from(cleaned).length <= BEAST_RENAME_MAX_CHARS);
    assert.ok(readWin("beasts", "route.tsx").includes("const busyRef = useRef(false)"));
    assert.ok(readWin("beasts", "BeastDetailPane.tsx").includes("maxLengthCommit={BEAST_RENAME_MAX_CHARS}"));
  });

  it("RC15-8B-P1-03: refining_and_talismans_remove_dead_nurture_wire_sealable_arts_stacks_and_gates", () => {
    const itemsSrc = readWin("refining", "RefiningItemsTab.tsx");
    assert.ok(!itemsSrc.includes("btn-refining-nurture-"));
    assert.ok(itemsSrc.includes("badge-refining-natal-nurture-"));
    assert.ok(itemsSrc.includes('op === "reattune_masterwork_art" && it.grade < 3'));
    assert.ok(itemsSrc.includes('op === "temper_affixes" && (it.affix_count ?? 1) === 0'));

    const kilnSrc = readWin("refining", "RefiningKilnAndNamedTab.tsx");
    assert.ok(!kilnSrc.includes("loadSealableArtsList"));
    assert.ok(!kilnSrc.includes("combat_library.json"));
    assert.ok(kilnSrc.includes("data.sealable_arts"));
    assert.ok(kilnSrc.includes('typeof rec.grade === "number" && rec.grade >= 4'));
    assert.ok(kilnSrc.includes("disabled={busyCmd || forgeBlock !== null}"));
    assert.ok(kilnSrc.includes(": !blueprintKnown"));
    assert.ok(kilnSrc.includes('const beginBlocked = op === "multi_begin" && (hasActiveJob || sealExhausted);'));
    assert.ok(kilnSrc.includes('const stepBlockedPaused = op === "multi_step" && isJobPaused;'));

    // Auto-pick & art-only sealing: empty selectedTalismanId and empty selectedMaterials build valid command.
    const autoSealCmd = buildRefiningMultiCommand({
      op: "multi_begin",
      activeJob: null,
      jobKind: "seal_phu_bao",
      selectedTalismanId: "",
      selectedTier: 3,
      selectedMaterials: [],
      sealArtKey: "sword_slash",
    });
    assert.equal(autoSealCmd.kind, "refining_op");
    if (autoSealCmd.kind === "refining_op") {
      assert.equal(autoSealCmd.item_id, null);
      assert.deepEqual(autoSealCmd.material_ids, []);
      assert.equal(autoSealCmd.extra_key, "sword_slash");
    }

    // Stacked materials repeat IDs and talismans prunes consumed stacks & drops English substring sniffing.
    assert.deepEqual(expandMaterialCounts({ mat_1: 3 }), ["mat_1", "mat_1", "mat_1"]);
    const talRouteSrc = readWin("talismans", "route.tsx");
    assert.ok(!talRouteSrc.includes("loadSealableArtsList"));
    assert.ok(talRouteSrc.includes("data?.sealable_arts"));
    assert.ok(talRouteSrc.includes("reconcileMaterialCounts"));
    assert.ok(!talRouteSrc.includes('msgLow.includes("fail")'));
    const refRouteSrc = readWin("refining", "route.tsx");
    assert.ok(!refRouteSrc.includes('msgLow.includes("failed")'));

    const talTabSrc = readWin("talismans", "TalismanArsenalTab.tsx") + readWin("talismans", "TalismanSealControlBar.tsx");
    assert.ok(talTabSrc.includes("disabled={busyOrLocked || isSealingPaused}"));
    assert.ok(talTabSrc.includes("if (tal.is_phu_bao) return [];"));
    assert.ok(talTabSrc.includes("allowedUtilCtxs.length > 0"));
  });

  it("RC15-8B-P1-04: abode_dynamic_formation_max_level_grade5_residence_and_selection_revalidation", () => {
    const worksSrc = readWin("abode", "AbodeWorksSection.tsx");
    assert.ok(worksSrc.includes("const hasExplicitMax = work.max_level > 0;"));
    assert.ok(worksSrc.includes("abode-works-price-mult"));
    assert.ok(!worksSrc.includes("badgePriceMult !== 1"));

    const headerSrc = readWin("abode", "AbodeHeaderActions.tsx");
    assert.ok(headerSrc.includes("[1, 2, 3, 4, 5].map"));
    assert.ok(headerSrc.includes("Math.min(5, residenceGrade)"));

    const routeSrc = readWin("abode", "route.tsx");
    assert.ok(routeSrc.includes("data?.known_herbs.includes(selectedHerb)"));
    assert.ok(routeSrc.includes("recipeIds.includes(selectedRecipe)"));
  });

  it("RC15-8B-P1-05: dao_do_explicit_refresh_way_id_benchmark_ref_guard_and_canonical_stat_labels", () => {
    const screenSrc = readWin("dao_do", "DaoDoScreen.tsx");
    assert.ok(screenSrc.includes('await executeCommandLocked({ kind: "way_apply", way_id: wayId, node_id: startId }, wayId);'));
    assert.ok(screenSrc.includes("wayLoadEpochRef.current += 1;"));
    assert.ok(screenSrc.includes("const benchBusyRef = useRef(false);"));
    assert.ok(screenSrc.includes("if (benchBusyRef.current) return;"));
    assert.ok(readWin("dao_do", "WayPanel.tsx").includes("disabled={busy}"));

    const canonicalKeys = [
      "attack_pct",
      "defense_pct",
      "crit_chance_pct",
      "crit_damage_pct",
      "evade_pct",
      "cultivation_speed_pct",
    ] as const;
    for (const k of canonicalKeys) {
      const vi = formatDaoStatKey(k, "vi");
      const zh = formatDaoStatKey(k, "zh_CN");
      assert.ok(!vi.toLowerCase().includes(k.slice(0, 6)), `VI label for ${k} fell back to slug: ${vi}`);
      assert.ok(/[\u4e00-\u9fff]/.test(zh), `ZH label for ${k} must contain Hanzi: ${zh}`);
    }
  });

  it("RC15-8B-P1-06: inventory_5root_linh_can_qua_unattuned_dao_slip_innate_roots_and_combat_talisman", () => {
    const qua5 = resolveTreasureUseSpec(
      { id: "i1", template_id: "linh_can_qua", attuned_way_id: null },
      "",
      ["metal", "wood", "water", "fire", "earth"],
    );
    assert.equal(qua5.useDisabled, false);
    assert.equal(qua5.effectiveTarget, null);
    assert.equal(qua5.deepensWeakestRoot, true);

    const unattunedSlip = resolveTreasureUseSpec(
      { id: "i2", template_id: "dao_slip", attuned_way_id: null },
      "",
      [],
    );
    assert.equal(unattunedSlip.useTargetKind, null);
    assert.equal(unattunedSlip.useDisabled, false);
    assert.equal(unattunedSlip.effectiveTarget, null);

    // Road-only purity does NOT count as innate owned element.
    assert.deepEqual(
      extractInnateOwnedElements([
        { key: "linh_can_fire", total: 12, breakdown: { steps: [{ label: "dao_do_road", value: 12 }] } },
        { key: "linh_can_kim", total: 45, breakdown: { steps: [{ label_key: "innate", value: 45 }] } },
      ]),
      ["kim"],
    );

    // Combat-only slot_talisman + legacy Phu Bao recipe_id resolution.
    assert.equal(
      isCombatSlottableTalisman({ id: "t1", kind: "talisman", template_id: "pha_canh", is_phu_bao: false }),
      false,
    );
    assert.equal(
      isCombatSlottableTalisman({ id: "t2", kind: "talisman", template_id: "hoa_cau", is_phu_bao: false }),
      true,
    );
    assert.equal(
      isCombatSlottableTalisman({ id: "t3", kind: "phu_bao", template_id: null, is_phu_bao: true }),
      true,
    );
    assert.equal(resolveSlotTalismanRecipeId({ id: "t3", template_id: null, is_phu_bao: true }), "phu_bao");

    // Special items excluded from direct Use / Choose Target; unified ARTIFACT_KINDS.
    assert.equal(classifySpecialInventoryItemHint({ id: "p1", template_id: "truc_co_dan" }), "breakthrough");
    assert.equal(classifySpecialInventoryItemHint({ id: "p2", template_id: "tay_mach_dan" }), "respec");
    assert.equal(classifySpecialInventoryItemHint({ id: "r1", template_id: "dao_an" }), "keepsake");
    assert.equal(isUsableInventoryItem({ id: "p1", kind: "pill", template_id: "truc_co_dan" }), false);
    assert.equal(isUsableInventoryItem({ id: "r1", kind: "treasure", template_id: "dao_an" }), false);
    assert.equal(isArtifactComparisonKind({ kind: "gear" }), true);
    assert.ok(ARTIFACT_KINDS.has("accessory") && ARTIFACT_KINDS.has("armour"));
    assert.ok(readWin("inventory", "inventory_helpers.ts").includes("ARTIFACT_KINDS.has("));
    assert.ok(!readWin("inventory", "InventoryDetailPane.tsx").includes("/assets/data/dao.json"));
  });

  it("RC15-8B-P1-07: tribulation_filters_unavailable_pills_and_wires_cap23_burn_life", () => {
    const reservedPill = { id: "p1", name: "Trúc Cơ Đan", template_id: "truc_co_dan", qty: 2, reserved: true, consigned: false };
    const consignedPill = { id: "p2", name: "Trúc Cơ Đan", template_id: "truc_co_dan", qty: 2, reserved: false, consigned: true };
    const zeroQtyPill = { id: "p3", name: "Trúc Cơ Đan", template_id: "truc_co_dan", qty: 0, reserved: false, consigned: false };
    const usablePill = { id: "p4", name: "Trúc Cơ Đan", template_id: "truc_co_dan", qty: 1, reserved: false, consigned: false };

    const filtered = filterBreakthroughPills([reservedPill, consignedPill, zeroQtyPill, usablePill] as never, 1);
    assert.deepEqual(filtered.map((p) => p.id), ["p4"]);
    assert.equal(
      canUseTribulationTalisman(2, filterBreakthroughPills([reservedPill, consignedPill, zeroQtyPill] as never, 1).length),
      false,
    );

    const burnCmd = buildAttemptBreakthroughCommand("p4", true, true);
    assert.deepEqual(burnCmd, {
      kind: "attempt_breakthrough",
      pill_item_id: "p4",
      use_talisman: true,
      burn_life: true,
      confirm_bare: null,
    });
    assert.equal(buildAttemptBreakthroughCommand("", false, false).burn_life, null);
    assert.ok(readWin("tribulation", "TribulationPrepControls.tsx").includes("checkbox-tribulation-burn-life"));
  });

  it("RC15-8B-P1-08: six_v1_abode_fight_character_actions_emit_exact_wire_payloads", () => {
    const abodeHdr = readWin("abode", "AbodeHeaderActions.tsx");
    const abodeWorks = readWin("abode", "AbodeWorksSection.tsx");
    assert.ok(abodeWorks.includes('op: "abode_sleep"'));
    assert.ok(abodeHdr.includes('op: "scavenge_ruin"'));
    assert.ok(abodeHdr.includes('op: "commission_own_great_project"'));

    assert.deepEqual(buildSetCombatBeltPillCommand("i_pill_9"), {
      kind: "world_misc_op",
      op: "set_combat_belt_pill",
      target_id: "i_pill_9",
      aux_id: null,
      flag: null,
    });
    assert.deepEqual(buildApplyAdvisorPrepPresetCommand("foreseen"), {
      kind: "world_misc_op",
      op: "apply_advisor_prep_preset",
      target_id: "foreseen",
      aux_id: null,
      flag: null,
    });
    assert.deepEqual(buildReorderPlainArtCommand("hoa_cau_thuat", 2), {
      kind: "world_misc_op",
      op: "reorder_plain_art",
      target_id: "hoa_cau_thuat",
      aux_id: "2",
      flag: null,
    });
    assert.ok(filterCombatBeltPills([
      { id: "p1", name: "Heal", kind: "pill", qty: 2, reserved: false, consigned: false, lost: false, is_combat_pill: true },
      { id: "p2", name: "Lost", kind: "pill", qty: 1, reserved: false, consigned: false, lost: true, is_combat_pill: true },
      { id: "m1", name: "Ore", kind: "material", qty: 5, reserved: false, consigned: false, lost: false, is_combat_pill: false },
    ]).map((x) => x.id).join(",") === "p1");
    assert.ok(readWin("fight", "FormationBoard.tsx").includes("btn-set-combat-belt-pill"));
    assert.ok(readWin("fight", "FormationBoard.tsx").includes("btn-apply-advisor-prep-preset"));
    assert.ok(readWin("character", "CharacterCombatTab.tsx").includes("btn-reorder-plain-art-up-"));
  });
});

describe("Wave 15 8B P2 & P3 regression invariants", () => {
  it("RC15-8B-P2-01: character_36_verb_catalog_matches_npc_interactions_json_and_lethal_cong_phap_confirm", () => {
    const jsonPath = path.join(REPO_ROOT, "assets", "data", "npc_interactions.json");
    const parsed = JSON.parse(fs.readFileSync(jsonPath, "utf8")) as { verbs: Array<{ id: string }> };
    const shippedIds = new Set(parsed.verbs.map((v) => v.id));
    const catalogIds = new Set(NPC_INTERACTION_CATALOG.map((v) => v.id));
    assert.equal(shippedIds.size, 36);
    assert.equal(catalogIds.size, 37);
    assert.ok(catalogIds.has("call_favour"));
    catalogIds.delete("call_favour");
    assert.deepEqual([...catalogIds].sort(), [...shippedIds].sort());
    assert.equal(INTERACT_VERB_CATEGORIES.length, 5);

    assert.deepEqual(buildInteractNpcCommand("p42", "declare_enmity"), {
      kind: "interact_npc",
      target_id: "p42",
      verb: "declare_enmity",
      note: null,
    });
    assert.deepEqual(buildConfirmCongPhapSlotCommand("main", null), {
      kind: "set_cong_phap_slot",
      slot: "confirm:main",
      tech_id: null,
    });
    assert.ok(readWin("character", "CharacterCongPhapEditor.tsx").includes('res.errorCode === "needs_confirm"'));
  });

  it("RC15-8B-P2-02 & P3-01: fight_a11y_cleanup_mount_skip_epoch_section_error_format_and_font_tokens", () => {
    const fightSrc = readWin("fight", "FightScreen.tsx");
    assert.ok(fightSrc.includes("useState<boolean>(readInitialReducedMotion)"));
    assert.ok(fightSrc.includes("observeDocumentA11yFlags(setColorblind, setSettingsReducedMotion)"));

    const boardSrc = readWin("fight", "FormationBoard.tsx");
    assert.ok(boardSrc.includes("mountedRef.current = false;"));
    assert.ok(boardSrc.includes("formatFightError("));
    assert.equal(createFightWireError("bad", "invalid_preset").errorCode, "invalid_preset");

    const sessionSrc = readWin("fight", "use_fight_session.ts");
    assert.ok(sessionSrc.includes('const skipInitialDuel = sect === "formation" && subj.length === 0;'));

    // Epoch migration on 5 routes.
    for (const dir of ["beasts", "inventory", "refining", "talismans", "tribulation"]) {
      const src = readWin(dir, "route.tsx");
      assert.ok(src.includes("useWindowRuntimeEpoch()"), `${dir}/route.tsx must use useWindowRuntimeEpoch`);
    }
    // useResolvedSection on 4 routes.
    for (const dir of ["beasts", "character", "refining", "talismans"]) {
      const src = readWin(dir, "route.tsx");
      assert.ok(src.includes(`useResolvedSection("${dir}"`), `${dir}/route.tsx must use useResolvedSection`);
    }
    // Zero raw `{query.error}` in 8B routes.
    for (const dir of ["abode", "beasts", "character", "inventory", "refining", "talismans", "tribulation"]) {
      const src = readWin(dir, "route.tsx");
      assert.ok(!src.includes(">{query.error}<"), `${dir}/route.tsx must not render raw {query.error}`);
    }
    // Zero hardcoded numeric fontSize literals in migrated character/* & dao_do/* files.
    for (const rel of [
      ["character", "CharacterCongPhapEditor.tsx"],
      ["character", "CharacterInteractTab.tsx"],
      ["character", "CharacterOverviewTab.tsx"],
      ["character", "CharacterPortraitFrame.tsx"],
      ["character", "CharacterTabs.tsx"],
      ["character", "character_helpers.ts"],
      ["character", "route.tsx"],
      ["dao_do", "DaoDoSeedsBenchmarkPanel.tsx"],
      ["dao_do", "SideTreePanel.tsx"],
      ["dao_do", "WayGlimpseModal.tsx"],
    ]) {
      const src = readWin(...rel);
      assert.equal(
        /fontSize:\s*\d/.test(src),
        false,
        `${rel.join("/")} must use CSS --ttd-text-* tokens instead of numeric fontSize`,
      );
    }
  });
});
