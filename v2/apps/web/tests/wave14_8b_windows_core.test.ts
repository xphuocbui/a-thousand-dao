/**
 * Wave 14 Sub-Lane `8B` mandatory regression suite (`40` RCs: `12` P1, `17` P2, `11` P3).
 *
 * Verifies every P1 runtime/contract invariant and P2/P3 structural fix across all 9
 * core cultivation/combat/craft windows + `wave4_windows_2a.spec.ts` (`W13-E2E-02`).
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
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");

const { computeAbodeHeaderActions, computeAbodeWorkDisplay } = await import(
  "../src/ui/windows/abode/abode_logic.js"
);
const {
  buildCompanionAdvanceCommand,
  filterBeastFeedCoreIds,
  filterCompanionAdvanceMaterials,
} = await import("../src/ui/windows/beasts/beasts_logic.js");
const {
  buildUnlockedCongPhapSlots,
  collectEligibleManualOptions,
  computeBacklashPreviewPct,
} = await import("../src/ui/windows/character/character_logic.js");
const {
  computeDaoReadOnly,
  createAsyncSubmitGate,
  runLiveDaoBenchmark,
} = await import("../src/ui/windows/dao_do/dao_logic.js");
const { buildDaoNodeTooltip, formatDaoStatKey } = await import(
  "../src/ui/windows/dao_do/dao_filters.js"
);
const { buildSetFightPrepCommand } = await import(
  "../src/ui/windows/fight/formation_prep_logic.js"
);
const { findEquippedArtifactComparison, resolveTreasureUseSpec } = await import(
  "../src/ui/windows/inventory/inventory_logic.js"
);
const {
  buildRefiningItemOpCommand,
  buildRefiningMultiCommand,
  clampMultiJobTier,
  filterSealableCombatTalismans,
  getAllowedMultiJobTiers,
} = await import("../src/ui/windows/refining/refining_logic.js");
const {
  hasActiveSlottedPhuBao,
  normalizeTalismanGuardRule,
  sumTalismanTotalCharges,
} = await import("../src/ui/windows/talismans/talisman_logic.js");
const { filterBreakthroughPills } = await import(
  "../src/ui/windows/tribulation/tribulation_logic.js"
);

describe("Wave 14 8B P1 mandatory regression tests (12/12)", () => {
  it("RC8B-P1-01: beasts_feed_core_accepts_material_beast_material_and_herb_items", () => {
    const items = [
      { id: "m1", kind: "material", template_id: "iron_ore", qty: 2, reserved: false, consigned: false },
      { id: "m2", kind: "beast_material", template_id: "tiger_bone", qty: 1, reserved: false, consigned: false },
      { id: "m3", kind: "herb", template_id: "linh_chi", qty: 3, reserved: false, consigned: false },
      { id: "m4", kind: "artifact", template_id: "phi_kiem", qty: 1, reserved: false, consigned: false },
      { id: "m5", kind: "pill", template_id: "tu_khi_dan", qty: 4, reserved: false, consigned: false },
      { id: "m6", kind: "material", template_id: "linh_thach_khoang", qty: 5, reserved: false, consigned: false },
      { id: "m7", kind: "beast_material", template_id: "reserved_core", qty: 1, reserved: true, consigned: false },
    ];
    const kindMap = new Map(items.map((x) => [x.id, x.kind]));
    const ids = filterBeastFeedCoreIds(items.map((x) => x.id), kindMap, items);
    assert.deepEqual(ids, ["m1", "m2", "m3"]);
  });

  it("RC8B-P1-02: refining_sealable_talismans_accepts_combat_art_and_evade_rejects_empty_and_prep", () => {
    const list = [
      { item_id: "t_art", is_phu_bao: false, reserved: false, consigned: false, charges: 2, use_kind: "combat_art" },
      { item_id: "t_evade", is_phu_bao: false, reserved: false, consigned: false, charges: 1, use_kind: "evade" },
      { item_id: "t_prep_off", is_phu_bao: false, reserved: false, consigned: false, charges: 2, use_kind: "prep_offense" },
      { item_id: "t_prep_def", is_phu_bao: false, reserved: false, consigned: false, charges: 2, use_kind: "prep_defense" },
      { item_id: "t_empty", is_phu_bao: false, reserved: false, consigned: false, charges: 2, use_kind: "" },
    ];
    assert.deepEqual(
      filterSealableCombatTalismans(list as never).map((x) => x.item_id),
      ["t_art", "t_evade"],
    );
    assert.equal(
      hasActiveSlottedPhuBao([
        { is_phu_bao: true, slotted: true, charges: 0, reserved: false, consigned: false },
      ]),
      false,
    );
    assert.equal(
      hasActiveSlottedPhuBao([
        { is_phu_bao: true, slotted: true, charges: 3, reserved: true, consigned: false },
      ]),
      false,
    );
    assert.equal(
      hasActiveSlottedPhuBao([
        { is_phu_bao: true, slotted: true, charges: 3, reserved: false, consigned: true },
      ]),
      false,
    );
  });

  it("RC8B-P1-03: refining_multi_begin_clamps_phu_bao_tier_to_3_through_5", () => {
    assert.deepEqual(getAllowedMultiJobTiers("seal_phu_bao"), [3, 4, 5]);
    assert.equal(clampMultiJobTier("seal_phu_bao", 1), 3);
    assert.equal(clampMultiJobTier("seal_phu_bao", 2), 3);
    assert.equal(clampMultiJobTier("seal_phu_bao", 5), 5);
    assert.equal(clampMultiJobTier("seal_phu_bao", 6), 5);

    const cmd = buildRefiningMultiCommand({
      op: "multi_begin",
      activeJob: null,
      jobKind: "seal_phu_bao",
      selectedTalismanId: "tal_1",
      selectedTier: 1,
      selectedMaterials: ["mat_a", "mat_b"],
      sealArtKey: "kiem_khi_tram",
    });
    assert.equal(cmd.kind, "refining_op");
    if (cmd.kind === "refining_op") {
      assert.equal(cmd.tier, 3);
      assert.deepEqual(cmd.material_ids, ["mat_a", "mat_b"]);
      assert.equal(cmd.extra_key, "kiem_khi_tram");
    }
  });

  it("RC8B-P1-04: character_cong_phap_exposes_empty_aux_slots_and_filters_by_tech_kind", () => {
    const slots = buildUnlockedCongPhapSlots([
      { slot: "main", tech_id: "hoa_cong", name: "Blaze", layer: 2, elements: ["hoa"], tech_kind: "main" },
    ]);
    assert.deepEqual(
      slots.map((s) => s.slot),
      ["main", "aux:0", "aux:1"],
    );

    const view = {
      known_manuals: [
        { slot: "known", tech_id: "m_main", name: "Sun Sutra", layer: 1, elements: ["hoa"], tech_kind: "main" },
        { slot: "known", tech_id: "m_aux", name: "Cloud Step", layer: 1, elements: ["hoa"], tech_kind: "aux" },
        { slot: "known", tech_id: "m_move", name: "Wind Stride", layer: 1, elements: [], tech_kind: "movement" },
      ],
      cong_phap: [
        { slot: "main", tech_id: "m_main", name: "Sun Sutra", layer: 1, elements: ["hoa"], tech_kind: "main" },
        { slot: "aux:0", tech_id: null, name: "", layer: 0, elements: [], tech_kind: "aux" },
        { slot: "aux:1", tech_id: null, name: "", layer: 0, elements: [], tech_kind: "aux" },
      ],
      stats: [{ key: "linh_can_hoa", total: 75 }],
    };
    assert.deepEqual(
      collectEligibleManualOptions(view as never, "aux:0", null).map((o) => o.id),
      ["m_aux", "m_move"],
    );
    // Already slotted in `main` is excluded when picking for Cap #6 `"second"` slot.
    assert.deepEqual(
      collectEligibleManualOptions(view as never, "second", null).map((o) => o.id),
      [],
    );
  });

  it("RC8B-P1-05: beasts_advance_and_evolve_require_and_forward_selected_material_ids", () => {
    assert.equal(buildCompanionAdvanceCommand("advance_beast", "b1", []), null);
    assert.equal(buildCompanionAdvanceCommand("evolve_swarm", "c1", []), null);

    const adv = buildCompanionAdvanceCommand("advance_beast", "b1", ["i10", "i11"]);
    assert.ok(adv !== null);
    assert.deepEqual(adv.material_ids, ["i10", "i11"]);

    const evo = buildCompanionAdvanceCommand("evolve_swarm", "c1", ["i12"]);
    assert.ok(evo !== null);
    assert.deepEqual(evo.material_ids, ["i12"]);

    const eligible = filterCompanionAdvanceMaterials([
      { id: "i1", name: "Bone", kind: "beast_material", template_id: "bone", qty: 2, reserved: false, consigned: false },
      { id: "i2", name: "Ore", kind: "material", template_id: "linh_thach_khoang", qty: 2, reserved: false, consigned: false },
      { id: "i3", name: "Sword", kind: "artifact", template_id: "phi_kiem", qty: 1, reserved: false, consigned: false },
    ]);
    assert.deepEqual(eligible.map((x) => x.id), ["i1"]);
  });

  it("RC8B-P1-06: abode_rented_residence_hides_leave_abode_and_allows_claim_abode", () => {
    const rented = computeAbodeHeaderActions({
      has_abode: true,
      is_rented: true,
      can_leave_abode: false,
    });
    assert.equal(rented.showLeaveAbode, false);
    assert.equal(rented.showClaimAbode, true);
    assert.equal(rented.canRaiseGrade, false);

    const rentedFalseFlag = computeAbodeHeaderActions({
      has_abode: false,
      is_rented: true,
      can_leave_abode: false,
    });
    assert.equal(rentedFalseFlag.showLeaveAbode, false);
    assert.equal(rentedFalseFlag.showClaimAbode, true);

    const ownedCave = computeAbodeHeaderActions({
      has_abode: true,
      is_rented: false,
      can_leave_abode: true,
    });
    assert.equal(ownedCave.showLeaveAbode, true);
    assert.equal(ownedCave.showClaimAbode, false);
    assert.equal(ownedCave.canRaiseGrade, true);
  });

  it("RC8B-P1-07: abode_works_displays_prescaled_cost_lt_without_double_multiplying", () => {
    const res = computeAbodeWorkDisplay({ cost_lt: 1500, saved_lt: 750 }, 1.5);
    assert.equal(res.costLt, 1500);
    assert.equal(res.pct, 50);
    assert.equal(res.badgePriceMult, 1.5);
    const worksSrc = readWin("abode", "AbodeWorksSection.tsx");
    assert.ok(!worksSrc.includes("work.cost_lt * priceMult"));
  });

  it("RC8B-P1-08: formation_prep_sends_empty_string_for_single_slot_clear", () => {
    const clearOff = buildSetFightPrepCommand("default", "", "t2");
    assert.equal(clearOff.offense_talisman, "");
    assert.equal(clearOff.defense_talisman, "t2");

    const clearDef = buildSetFightPrepCommand("default", "t1", "");
    assert.equal(clearDef.offense_talisman, "t1");
    assert.equal(clearDef.defense_talisman, "");

    const keepOff = buildSetFightPrepCommand("default", null, "");
    assert.equal(keepOff.offense_talisman, null);
    assert.equal(keepOff.defense_talisman, "");
  });

  it("RC8B-P1-09: formation_board_ignores_stale_preset_refresh_after_preset_switch", () => {
    const boardSrc = readWin("fight", "FormationBoard.tsx");
    assert.ok(boardSrc.includes("activePresetRef"));
    assert.ok(boardSrc.includes("targetPreset !== activePresetRef.current"));
    assert.ok(boardSrc.includes("activePresetRef.current !== cmdPreset"));
    assert.match(boardSrc, /disabled=\{isDisabled\}[\s\S]{0,220}data-testid=\{`btn-preset-\$\{slot\}`\}/);
  });

  it("RC8B-P1-10: dao_do_read_only_fails_closed_when_dao_state_person_mismatches_subject", () => {
    assert.equal(
      computeDaoReadOnly(false, "p2", { person_id: "p1", is_player: true }, "p1"),
      true,
    );
    assert.equal(computeDaoReadOnly(false, "p2", null, "p1"), true);
    assert.equal(
      computeDaoReadOnly(false, "p1", { person_id: "p1", is_player: true }, "p1"),
      false,
    );
    const sessionSrc = readWin("dao_do", "use_dao_session.ts");
    assert.ok(sessionSrc.includes("setDaoState(null)"));
    assert.ok(sessionSrc.includes("setPendingGlimpseLocal(false)"));
  });

  it("RC8B-P1-11: dao_do_busy_ref_blocks_concurrent_way_unlock_double_submit", async () => {
    const gate = createAsyncSubmitGate();
    let dispatches = 0;
    let release!: () => void;
    const p1 = gate.run(async () => {
      dispatches += 1;
      await new Promise<void>((r) => { release = r; });
      return "first";
    });
    const p2 = gate.run(async () => {
      dispatches += 1;
      return "second";
    });
    assert.equal(gate.isBusy(), true);
    release();
    assert.equal(await p1, "first");
    assert.equal(await p2, undefined);
    assert.equal(dispatches, 1);

    const screenSrc = readWin("dao_do", "DaoDoScreen.tsx");
    assert.ok(screenSrc.includes("const busyRef = useRef(false)"));
    assert.ok(screenSrc.includes("if (b === null || readOnly || busyRef.current) return;"));
  });

  it("RC8B-P1-12: wave4_windows_2a_and_talismans_gate_phu_bao_latches_on_charged_unreserved_slotted", () => {
    assert.equal(
      hasActiveSlottedPhuBao([
        { is_phu_bao: true, slotted: true, charges: 2, reserved: false, consigned: false },
      ]),
      true,
    );
    assert.equal(
      hasActiveSlottedPhuBao([
        { is_phu_bao: true, slotted: false, charges: 2, reserved: false, consigned: false },
      ]),
      false,
    );
    const specSrc = fs.readFileSync(path.join(HERE, "wave4_windows_2a.spec.ts"), "utf8");
    assert.ok(specSrc.includes("await expect(safetyLatchBtn).toBeDisabled()"));
    assert.ok(specSrc.includes("await expect(autoArmBtn).toBeDisabled()"));
    assert.ok(!specSrc.includes('getByTestId("btn-phu-bao-safety-latch").click()'));
  });
});

describe("Wave 14 8B P2 & P3 regression invariants", () => {
  it("RC8B-P2-03 & P2-09: linh_can_qua targets missing roots, dia_mach_linh_tam allows all 5, comparison is artifact-only", () => {
    const qua = resolveTreasureUseSpec(
      { id: "i1", template_id: "linh_can_qua", attuned_way_id: null },
      "",
      ["kim", "hoa"],
    );
    assert.deepEqual(qua.allowedElements.map((e) => e.id), ["moc", "thuy", "tho"]);

    const vein = resolveTreasureUseSpec(
      { id: "i2", template_id: "dia_mach_linh_tam", attuned_way_id: null },
      "thuy",
      ["kim"],
    );
    assert.equal(vein.allowedElements.length, 5);
    assert.equal(vein.effectiveTarget, "thuy");

    const eqSword = { id: "s1", kind: "artifact", equipped: true, equipped_slot: "weapon", template_id: "phi_kiem" };
    const pill = { id: "p1", kind: "pill", equipped: false, equipped_slot: null, template_id: "tu_khi_dan" };
    const candSword = { id: "s2", kind: "artifact", equipped: false, equipped_slot: "weapon", template_id: "phi_kiem" };
    assert.equal(findEquippedArtifactComparison([eqSword, pill], pill, () => "weapon"), null);
    assert.equal(findEquippedArtifactComparison([eqSword, candSword], candSword, () => "weapon")?.id, "s1");
  });

  it("RC8B-P2-02, P2-15, P3-02, P3-03, P3-04, P3-08, P3-10: domain formulas & DTO wire locks", async () => {
    // RC8B-P2-02: Dao stat key + tooltip labels localize in vi/zh_CN
    assert.equal(formatDaoStatKey("khi_huyet_pct", "vi"), "Khí Huyết %");
    assert.equal(formatDaoStatKey("khi_huyet_pct", "zh_CN"), "气血上限%");
    const tip = buildDaoNodeTooltip(
      {
        denseByRaw: new Map([[10, 0]]),
        kindCodes: new Uint8Array([1]),
        names: ["Test Node"],
        areas: ["kim"],
        clusterIds: new Int32Array([1]),
        flags: new Uint8Array([0]),
      } as never,
      {
        nodeMetaById: new Map([[10, { statKeys: ["khi_huyet_pct"], mods: [{ stat: "khi_huyet_pct", value: 5 }], desc: "khi_huyet_pct: +5", effect: "sword_intent", closes: null, cap: null }]]),
        capabilitiesById: new Map(),
      } as never,
      10,
      false,
      false,
      1,
      "vi",
    );
    assert.ok(tip !== null && tip.body_markup.includes("Khí Huyết %: +5") && tip.body_markup.includes("Hiệu ứng:"));

    // RC8B-P2-15: backlash preview multiplies by (1 + qi_deviation_pct / 100)
    assert.equal(computeBacklashPreviewPct(60, 40, 25), 50);

    // RC8B-P3-02: reattune sends extra_key: null and tier is clamped to 1..=5
    const reattune = buildRefiningItemOpCommand({
      op: "reattune_masterwork_art",
      itemId: "art_1",
      zeroBasedTier: 4,
      selectedMaterials: [],
    });
    assert.equal(reattune.extra_key, null);
    assert.equal(reattune.tier, 5);
    const comm = buildRefiningItemOpCommand({
      op: "commission_tier_raise",
      itemId: "art_1",
      zeroBasedTier: 4,
      selectedMaterials: [],
    });
    assert.equal(comm.tier, 5);

    // RC8B-P3-03: legacy guard normalizes to hp_le_50
    assert.equal(normalizeTalismanGuardRule("own_health_pct <= 50"), "hp_le_50");
    assert.equal(normalizeTalismanGuardRule("hp_le_50"), "hp_le_50");

    // RC8B-P3-04: breakthrough pills filter by target_realm_index
    const pills = [
      { id: "p1", name: "Trúc Cơ Đan", template_id: "truc_co_dan" },
      { id: "p2", name: "Ngưng Nguyên Đan", template_id: "ngung_nguyen_dan" },
    ];
    assert.deepEqual(filterBreakthroughPills(pills as never, 2).map((p) => p.id), ["p2"]);

    // RC8B-P3-10: stack qty multiplied into total charges
    assert.equal(sumTalismanTotalCharges([{ charges: 3, qty: 4 }, { charges: 2, qty: 1 }]), 14);

    // RC8B-P3-08: benchmark tracks failedBouts explicitly
    let call = 0;
    const fakeClient = {
      async post() {
        call += 1;
        if (call === 1) {
          return { ok: true as const, payloadJson: JSON.stringify({ kind: "fight_playback", win_code: "A", duration_ms: 5000, log_rows: [], missed_casts: [] }) };
        }
        if (call === 2) {
          return { ok: true as const, payloadJson: JSON.stringify({ kind: "action_ack", message: "ok" }) };
        }
        return { ok: false as const, error: { code: "timeout", message: "timeout" } };
      },
    };
    const bench = await runLiveDaoBenchmark(fakeClient as never, 2, () => undefined, () => false);
    assert.equal(bench.ok, true);
    assert.equal(bench.samples, 1);
    assert.equal(bench.failedBouts, 1);
  });

  it("RC8B-P2-01, P2-05, P2-06, P2-07, P2-08, P2-10, P2-11, P2-12, P2-13, P2-14, P2-16, P2-17, P3-01..P3-11: structural wiring", () => {
    assert.ok(readWin("fight", "use_fight_playback.ts").includes('syncFullScreenBackVisible(!liveCombat, "fight")'));
    assert.ok(readWin("fight", "FightScreen.tsx").includes("mountedRef"));
    assert.ok(readWin("fight", "FightScreen.tsx").includes("duelLaunchInFlightRef"));
    assert.ok(!readWin("fight", "use_fight_session.ts").includes("combineReducedMotion("));
    assert.ok(readWin("dao_do", "use_dao_session.ts").includes('syncFullScreenBackVisible(true, "dao_do")'));
    assert.ok(readWin("dao_do", "DaoDoScreen.tsx").includes("wayLoadEpochRef"));
    assert.ok(readWin("dao_do", "DaoDoScreen.tsx").includes("if (b === null || benchBusy || readOnly) return;"));
    assert.ok(readWin("dao_do", "DaoDoToolbar.tsx").includes("disabled={benchmarkBusy || readOnly}"));
    assert.ok(readWin("dao_do", "DaoDoOverlays.tsx").includes("resolvePendingGlimpseOffers("));
    assert.ok(readWin("refining", "route.tsx").includes("active_multi_job_paused === true"));
    assert.ok(readWin("talismans", "route.tsx").includes("active_sealing_job_paused === true"));
    assert.ok(readWin("beasts", "InsectsTab.tsx").includes("disabled={busy}"));
    assert.ok(readWin("character", "CharacterInteractTab.tsx").includes("activePersonIdRef"));
    assert.ok(readWin("inventory", "use_paginated_inventory.ts").includes("retryPage"));
    assert.ok(!readWin("fight", "escape_guard.ts").includes("overlay-companion_picker"));
    assert.ok(readWin("fight", "PlaybackBar.tsx").includes("speed * paceMult"));

    // IC-W14-M4-04 / RC8B-P2-12: formatUserCommandError adopted across 8B routes
    for (const rel of [
      ["abode", "route.tsx"],
      ["beasts", "route.tsx"],
      ["character", "route.tsx"],
      ["inventory", "route.tsx"],
      ["refining", "route.tsx"],
      ["talismans", "route.tsx"],
      ["tribulation", "route.tsx"],
    ]) {
      const src = readWin(...rel);
      assert.ok(src.includes("formatUserCommandError("), `${rel.join("/")} must use formatUserCommandError`);
    }
  });
});
