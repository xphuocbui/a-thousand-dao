/**
 * Wave 16 Sub-Lane `8B` mandatory regression suite (`16` RCs: `0` P0, `13` P1, `3` P2).
 *
 * Covers every mandatory P1 regression test (`RC16-8B-P1-01..13`) and P2 fix
 * (`RC16-8B-P2-01..03`) across all 9 core cultivation/combat/craft windows:
 * `abode`, `beasts`, `character`, `dao_do`, `fight`, `inventory`, `refining`,
 * `talismans`, `tribulation`.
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
const readJson = <T = unknown>(...segs: string[]): T =>
  JSON.parse(fs.readFileSync(path.join(REPO_ROOT, ...segs), "utf8")) as T;

const {
  COLONY_EVOLVE_MIN_COUNTS,
  filterBeastFeedCoreIds,
  filterCompanionAdvanceMaterials,
  filterHatchableItems,
  getColonyEvolveMinCount,
} = await import("../src/ui/windows/beasts/beasts_logic.js");
const {
  NPC_INTERACTION_CATALOG,
} = await import("../src/ui/windows/character/character_interact_catalog.js");
const {
  resolveCharacterPortraitUrl,
} = await import("../src/ui/windows/character/portrait_resolver.js");
const {
  FULLSCREEN_ESC_UNWIND_EVENT,
  isHigherZOverlayOpen,
} = await import("../src/ui/windows/fight/escape_guard.js");
const {
  filterPrepTalismans,
} = await import("../src/ui/windows/fight/formation_board_helpers.js");
const {
  buildSetPrepChoicePresetCommand,
  buildSetSiChosenTagCommand,
  filterCombatBeltPills,
} = await import("../src/ui/windows/fight/formation_prep_helpers.js");
const {
  MATERIAL_KINDS,
} = await (() => {
  // Read inventory_helpers source directly since it imports JSX/icon helpers.
  const src = readWin("inventory", "inventory_helpers.ts");
  return Promise.resolve({ MATERIAL_KINDS: src });
})();
const {
  NON_COMBAT_TALISMAN_TEMPLATES,
  canDiscardBoundArtifact,
  canPawnInventoryItem,
  isCombatSlottableTalisman,
} = await import("../src/ui/windows/inventory/inventory_logic.js");
const {
  blueprintMinDisplayTier,
  filterSealableCombatTalismans,
} = await import("../src/ui/windows/refining/refining_logic.js");
const {
  buildAttemptBreakthroughCommand,
  filterBreakthroughPills,
} = await import("../src/ui/windows/tribulation/tribulation_logic.js");

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "i1",
    name: "Test Item",
    kind: "pill",
    template_id: null,
    element: null,
    grade: 0,
    rarity: 1,
    qty: 1,
    value_lt: 10,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: [],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    attuned_way_id: null,
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    lost: false,
    planted: false,
    is_bt: false,
    tier: null,
    is_combat_pill: false,
    ...overrides,
  };
}

function makeTalisman(overrides: Record<string, unknown> = {}) {
  return {
    item_id: "t1",
    name: "Test Talisman",
    charges: 3,
    max_charges: 3,
    is_phu_bao: false,
    active: false,
    guard_rule: null,
    use_kind: "combat_art",
    active_contexts: [],
    template_id: "hoa_cau",
    slotted: false,
    slot_index: null,
    reserved: false,
    consigned: false,
    qty: 1,
    tier: 0,
    ...overrides,
  };
}

describe("Wave 16 8B P1 mandatory regression tests (13/13)", () => {
  it("RC16-8B-P1-01: CharacterCombatTab binds PLAIN ART PRIORITY strictly to CharacterView.plain_arts", () => {
    const src = readWin("character", "CharacterCombatTab.tsx");
    assert.match(src, /for \(const row of data\.plain_arts\)/);
    assert.match(src, /row\.art_id\.trim\(\)/);
    assert.doesNotMatch(src, /const raw = data\.known_manuals\.length > 0/);
  });

  it("RC16-8B-P1-02: FormationBoard combat belt pills require is_combat_pill, prep choices/SI tag builders, ambush lock, tier gate", () => {
    const pills = [
      makeItem({ id: "p_combat", is_combat_pill: true }),
      makeItem({ id: "p_cult", is_combat_pill: false }),
      makeItem({ id: "p_lost", is_combat_pill: true, lost: true }),
    ];
    const filtered = filterCombatBeltPills(pills);
    assert.deepEqual(filtered.map((p) => p.id), ["p_combat"]);

    assert.deepEqual(buildSetPrepChoicePresetCommand("eff_x", "opt_a"), {
      kind: "world_misc_op",
      op: "set_prep_choice_preset",
      target_id: "eff_x",
      aux_id: "opt_a",
      flag: null,
    });
    assert.deepEqual(buildSetSiChosenTagCommand("fire"), {
      kind: "world_misc_op",
      op: "set_si_chosen_tag",
      target_id: "fire",
      aux_id: null,
      flag: null,
    });

    const useMap = new Map<string, string>([["liet_hoa_phu", "prep_offense"]]);
    const tals = [
      makeTalisman({ item_id: "ok", template_id: "liet_hoa_phu", use_kind: "prep_offense", tier: 1 }),
      makeTalisman({ item_id: "over", template_id: "liet_hoa_phu", use_kind: "prep_offense", tier: 3 }),
    ];
    assert.deepEqual(
      filterPrepTalismans(tals, useMap, "prep_offense", 2).map((t) => t.item_id),
      ["ok"],
    );

    const boardSrc = readWin("fight", "FormationBoard.tsx");
    assert.match(boardSrc, /preset === "ambush" && m !== "off"/);
    assert.match(boardSrc, /while \(offset < pillReply\.total/);
    assert.match(boardSrc, /next\.armed_belt_pills/);
    assert.match(boardSrc, /FormationPrepChoicesSection/);
  });

  it("RC16-8B-P1-03: FightScreen persists Calm/speed/auto-pace via patchPersistedSettings & syncs SFX speed + tribulation transitions", () => {
    const screenSrc = readWin("fight", "FightScreen.tsx");
    assert.match(screenSrc, /patchPersistedSettings\(\{ reduced_motion: next \}\)/);
    assert.match(screenSrc, /patchPersistedSettings\(\{ fight_speed: next \}\)/);
    assert.match(screenSrc, /patchPersistedSettings\(\{ fight_auto_pace: next \}\)/);

    const sessionSrc = readWin("fight", "use_fight_session.ts");
    assert.match(sessionSrc, /settingsReply\.fight_speed/);
    assert.match(sessionSrc, /settingsReply\.fight_auto_pace/);

    const playbackSrc = readWin("fight", "use_fight_playback.ts");
    assert.match(playbackSrc, /sfxRef\.current\?\.setSpeed\(effectiveSpeed\)/);
    assert.match(playbackSrc, /playTribulationTransition\("trib_phase2_manifest"\)/);
    assert.match(playbackSrc, /playTribulationTransition\(survived \? "trib_survived_ascend" : "trib_death_fall"\)/);
  });

  it("RC16-8B-P1-04: escape_guard matches settings-modal, exposes ttd:fullscreen-esc-unwind, and all 5 sub-modals + masteryMode use it", () => {
    assert.equal(FULLSCREEN_ESC_UNWIND_EVENT, "ttd:fullscreen-esc-unwind");
    assert.equal(
      isHigherZOverlayOpen({
        querySelector: (sel: string) => (sel.includes("settings-modal") ? {} : null),
      }),
      true,
    );
    assert.equal(
      isHigherZOverlayOpen({ querySelector: () => null }),
      false,
    );
    for (const rel of [
      ["dao_do", "WayGlimpseModal.tsx"],
      ["dao_do", "MasteryPopover.tsx"],
      ["dao_do", "DaoDoToolbar.tsx"],
      ["dao_do", "use_dao_session.ts"],
      ["tribulation", "TribulationPrepControls.tsx"],
    ] as const) {
      assert.match(readWin(...rel), /useFullScreenEscUnwind/, `${rel.join("/")} must use useFullScreenEscUnwind`);
    }
    const daoSrc = readWin("dao_do", "DaoDoScreen.tsx");
    assert.match(daoSrc, /if \(masteryMode && activeTab === "dao_do" && pick\.clusterId !== null\) setMasteryPopoverCluster/);
    const daoSessSrc = readWin("dao_do", "use_dao_session.ts");
    assert.match(daoSessSrc, /ev\.key === "m" \|\| ev\.key === "M"/);
    assert.match(daoSessSrc, /if \(masteryMode && setMasteryMode !== undefined\)/);
  });

  it("RC16-8B-P1-05: dao_do 1x Way Glimpse Reroll, Category Focus, DaoDoMinimap drag+plannedIds, and canChooseStart guard", () => {
    const modalSrc = readWin("dao_do", "WayGlimpseModal.tsx");
    assert.match(modalSrc, /rerollsUsed < 1/);
    assert.match(modalSrc, /btn-modal-reroll-glimpse/);

    const panelSrc = readWin("dao_do", "WayPanel.tsx");
    assert.match(panelSrc, /set_dao_focus_category|onSetFocusCategory/);
    assert.match(panelSrc, /btn-way-reroll-glimpse/);
    assert.match(panelSrc, /select-dao-focus-category/);

    const overlaySrc = readWin("dao_do", "DaoDoOverlays.tsx");
    assert.match(overlaySrc, /set_dao_focus_category/);
    assert.match(overlaySrc, /pending_glimpse_rerolls_used/);

    const toolbarSrc = readWin("dao_do", "DaoDoToolbar.tsx");
    assert.match(toolbarSrc, /activeTab === "dao_do" && daoState !== null && daoState\.open_nodes\.length <= 1/);

    const mapSrc = readWin("dao_do", "DaoDoMinimap.tsx");
    assert.match(mapSrc, /onPointerDown/);
    assert.match(mapSrc, /onPointerMove/);
    assert.match(mapSrc, /plannedIds/);
  });

  it("RC16-8B-P1-06: refining variant_elem, blueprint_min_tier, RefiningItemsTab guards + natal confirm, seal filter, exhaustion, grouped chips", () => {
    assert.equal(blueprintMinDisplayTier(0), 1);
    assert.equal(blueprintMinDisplayTier(1), 1);
    assert.equal(blueprintMinDisplayTier(2), 2);
    assert.equal(blueprintMinDisplayTier(3), 3);

    const sealable = filterSealableCombatTalismans([
      makeTalisman({ item_id: "ok_art", use_kind: "combat_art", qty: 1 }),
      makeTalisman({ item_id: "ok_evade", use_kind: "evade", qty: 1 }),
      makeTalisman({ item_id: "bad_generic", use_kind: "combat", qty: 1 }),
      makeTalisman({ item_id: "bad_zero", use_kind: "combat_art", qty: 0 }),
    ]);
    assert.deepEqual(sealable.map((t) => t.item_id), ["ok_art", "ok_evade"]);

    const kilnSrc = readWin("refining", "RefiningKilnAndNamedTab.tsx");
    assert.match(kilnSrc, /variant_elem:/);
    assert.match(kilnSrc, /blueprintMinDisplayTier/);
    assert.match(kilnSrc, /sealingExhaustionSeasons > 0/);

    const itemsSrc = readWin("refining", "RefiningItemsTab.tsx");
    assert.match(itemsSrc, /it\.is_named \|\| it\.is_unique/);
    assert.match(itemsSrc, /it\.is_zero_stat/);
    assert.match(itemsSrc, /!it\.equipped/);
    assert.match(itemsSrc, /armedNatalId/);

    const recipesSrc = readWin("refining", "RefiningRecipesTab.tsx");
    assert.match(recipesSrc, /groupedMaterials/);
    assert.match(recipesSrc, /variant_elem:/);

    const charOvSrc = readWin("character", "CharacterOverviewMidCards.tsx");
    assert.match(charOvSrc, /qualified_variant_elems/);
  });

  it("RC16-8B-P1-07: talismans scaled tier selector, is_combat_slottable + is_phu_bao match, exhaustion gate, non-combat guard hide", () => {
    const drawSrc = readWin("talismans", "TalismanDrawCanvas.tsx");
    assert.match(drawSrc, /talisman-draw-tier-select/);
    assert.match(drawSrc, /\$\{activePattern\.pattern_id\}:\$\{activeZeroTier\}/);

    const arsenalSrc = readWin("talismans", "TalismanArsenalTab.tsx");
    assert.match(arsenalSrc, /pat\.is_combat_slottable/);
    assert.match(arsenalSrc, /t\.is_phu_bao === pat\.is_phu_bao/);
    assert.match(arsenalSrc, /select-talisman-guard-/);

    const sealBarSrc = readWin("talismans", "TalismanSealControlBar.tsx");
    assert.match(sealBarSrc, /exhaustionSeasons: data\.sealing_exhaustion_seasons/);
    assert.match(readWin("talismans", "talisman_preview_logic.ts"), /params\.exhaustionSeasons > 0/);
  });

  it("RC16-8B-P1-08: inventory matches crafting_talismans.json (than_hanh slottable), includes beast_material, guards lost/planted/reserved/consigned", () => {
    const talData = readJson<{
      talismans:
        | Array<{ id: string; category?: string; dual_use_combat?: boolean }>
        | Record<string, { category?: string; dual_use_combat?: boolean }>;
    }>("assets", "data", "crafting_talismans.json");
    const entries: Array<[string, { category?: string; dual_use_combat?: boolean }]> = Array.isArray(talData.talismans)
      ? talData.talismans.map((spec) => [spec.id, spec])
      : Object.entries(talData.talismans);
    assert.equal(entries.length, 12);
    for (const [id, spec] of entries) {
      const expected = spec.category === "slotted_combat" || spec.dual_use_combat === true;
      assert.equal(
        isCombatSlottableTalisman(makeItem({ kind: "talisman", template_id: id })),
        expected,
        `talisman ${id} slottability mismatch`,
      );
    }
    assert.equal(NON_COMBAT_TALISMAN_TEMPLATES.has("than_hanh"), false);
    assert.match(MATERIAL_KINDS, /"beast_material"/);
    assert.match(MATERIAL_KINDS, /"spirit_ore"/);
    assert.match(MATERIAL_KINDS, /"mineral"/);

    assert.equal(canPawnInventoryItem(makeItem({ lost: true })), false);
    assert.equal(canPawnInventoryItem(makeItem({ planted: true })), false);
    assert.equal(canDiscardBoundArtifact(makeItem({ kind: "artifact", bound: true, reserved: true })), false);
    assert.equal(canDiscardBoundArtifact(makeItem({ kind: "artifact", bound: true, consigned: true })), false);
    assert.equal(canDiscardBoundArtifact(makeItem({ kind: "artifact", bound: true, lost: true })), false);
  });

  it("RC16-8B-P1-09: abode per-work sleep swap, 10-kind GP selector, validTile, 4 MainHerb recipes, share-work element picker", () => {
    const hdrSrc = readWin("abode", "AbodeHeaderActions.tsx");
    assert.doesNotMatch(hdrSrc, /btn-abode-rest-sleep/);
    assert.ok(hdrSrc.includes("const validTile = /^-?\\d+,-?\\d+$/.test(openCaveTile);"));
    assert.match(hdrSrc, /data\.abode_grade >= 4 && data\.qi_density >= 1\.5/);
    const gpData = readJson<{ kind_order: string[] }>("assets", "data", "great_projects.json");
    for (const k of gpData.kind_order) {
      assert.ok(hdrSrc.includes(`"${k}"`), `missing GP kind ${k} in AbodeHeaderActions.tsx`);
    }

    const worksSrc = readWin("abode", "AbodeWorksSection.tsx");
    assert.match(worksSrc, /work\.dormant/);
    assert.match(worksSrc, /\$\{work\.work_id\}\|\$\{wakeId\}/);
    assert.match(worksSrc, /private_spring/);
    assert.match(worksSrc, /focus_array/);

    const routeSrc = readWin("abode", "route.tsx");
    for (const r of ["truc_co_dan", "ngung_nguyen_dan", "hoa_anh_dan", "hoa_than_dan"]) {
      assert.ok(routeSrc.includes(`"${r}"`), `missing MainHerb recipe ${r}`);
    }
  });

  it("RC16-8B-P1-10: tribulation confirm_bare flow, burn_life_available gate, and !it.lost pill filter", () => {
    assert.equal(buildAttemptBreakthroughCommand("", false, false, true).confirm_bare, true);
    assert.equal(buildAttemptBreakthroughCommand("i_pill", false, false, false).confirm_bare, null);

    const pills = [
      makeItem({ id: "ok_pill", kind: "pill", template_id: "truc_co_dan", qty: 1, lost: false }),
      makeItem({ id: "lost_pill", kind: "pill", template_id: "truc_co_dan", qty: 1, lost: true }),
    ];
    assert.deepEqual(filterBreakthroughPills(pills, 1).map((p) => p.id), ["ok_pill"]);

    const prepSrc = readWin("tribulation", "TribulationPrepControls.tsx");
    assert.match(prepSrc, /data\.burn_life_available/);
    assert.match(prepSrc, /btn-tribulation-confirm-bare/);

    const routeSrc = readWin("tribulation", "route.tsx");
    assert.match(routeSrc, /res\.errorCode === "needs_confirm"/);
  });

  it("RC16-8B-P1-11: beasts/insects Bind Natal loyalty>=70 + confirm, lost/planted/qty<=0 filters, dormant wake confirm, Evolve guards", () => {
    assert.deepEqual(
      filterHatchableItems(
        [
          makeItem({ id: "ok", kind: "egg", qty: 1, lost: false }),
          makeItem({ id: "lost", kind: "egg", qty: 1, lost: true }),
          makeItem({ id: "zero", kind: "egg", qty: 0, lost: false }),
        ],
        "egg",
      ).map((x) => x.id),
      ["ok"],
    );
    assert.deepEqual(
      filterCompanionAdvanceMaterials([
        makeItem({ id: "ok", kind: "herb", qty: 1, lost: false, planted: false }),
        makeItem({ id: "planted", kind: "herb", qty: 1, lost: false, planted: true }),
        makeItem({ id: "lost", kind: "material", qty: 1, lost: true, planted: false }),
      ]).map((x) => x.id),
      ["ok"],
    );
    // Preserves server-vetted feed IDs while inventory map is still loading.
    assert.deepEqual(filterBeastFeedCoreIds(["i_feed_1"], new Map()), ["i_feed_1"]);
    assert.deepEqual(COLONY_EVOLVE_MIN_COUNTS, [100, 250, 600, 1500]);
    assert.equal(getColonyEvolveMinCount(0), 100);
    assert.equal(getColonyEvolveMinCount(4), null);

    const bSrc = readWin("beasts", "BeastsTab.tsx");
    const bModalSrc = readWin("beasts", "BeastsModals.tsx");
    assert.match(bSrc, /beast\.loyalty < 70/);
    assert.match(bModalSrc, /btn-natal-modal-bind/);
    assert.match(bSrc, /select-beast-feed-/);

    const iSrc = readWin("beasts", "InsectsTab.tsx");
    assert.match(iSrc, /btn-confirm-wake-/);
    assert.match(iSrc, /getColonyEvolveMinCount/);
  });

  it("RC16-8B-P1-12: portrait_resolver never emits packaged-excluded *__p1.webp across all 81 aged cast NPCs", () => {
    const manifestJson = readJson<{ cast: string[]; type: string[] }>("assets", "portraits", "portraits.json");
    const manifest = { castSet: new Set(manifestJson.cast), typeList: manifestJson.type };
    const p1Keys = manifestJson.cast.filter((k) => k.endsWith("__p1"));
    assert.equal(p1Keys.length, 81);
    for (const k of p1Keys) {
      const slug = k.slice(0, -4);
      const url = resolveCharacterPortraitUrl(
        { person_id: "p1", name: slug.replace(/_/g, " "), age: 75, lifespan_max: 100, realm_index: 1, sect_id: null, sect_name: null },
        manifest,
      );
      assert.ok(url !== null && !url.includes("__p1.webp"), `emitted excluded __p1 for ${slug}: ${url}`);
      if (manifest.castSet.has(slug)) {
        assert.equal(url, `/assets/portraits/cast/${slug}.webp`);
      }
    }
    const normalized = resolveCharacterPortraitUrl(
      {
        person_id: "p1",
        name: "Doan Ngoc Hanh",
        age: 75,
        lifespan_max: 100,
        realm_index: 1,
        sect_id: null,
        sect_name: null,
        portrait_path: "assets/portraits/cast/doan_ngoc_hanh__p1.webp",
      },
      manifest,
    );
    assert.equal(normalized, "/assets/portraits/cast/doan_ngoc_hanh.webp");
  });

  it("RC16-8B-P1-13: NPC_INTERACTION_CATALOG has all 36 JSON verbs + call_favour (37 total) and all 8 paramKinds + trade->barter", () => {
    const npcJson = readJson<{ verbs: Array<{ id: string; param_kind?: string }> }>(
      "assets", "data", "npc_interactions.json",
    );
    assert.equal(NPC_INTERACTION_CATALOG.length, 37);
    const byId = new Map(NPC_INTERACTION_CATALOG.map((v) => [v.id, v]));
    assert.ok(byId.has("call_favour"));
    for (const v of npcJson.verbs) {
      const entry = byId.get(v.id);
      assert.ok(entry !== undefined, `missing verb ${v.id}`);
      if (v.param_kind) {
        assert.equal(entry.paramKind, v.param_kind, `paramKind mismatch on ${v.id}`);
      }
    }
    const tabSrc = readWin("character", "CharacterInteractTab.tsx");
    assert.match(tabSrc, /CharacterInteractParamBar/);
    assert.match(tabSrc, /if \(verb\.id === "trade"\) navigateToWindow\("barter", data\.person_id\)/);
    assert.match(tabSrc, /natal_confirm_required/);
  });
});

describe("Wave 16 8B P2 regression tests (3/3)", () => {
  it("RC16-8B-P2-01: DaoDo mastery cues & beast_tame SFX wired", () => {
    assert.match(readWin("dao_do", "DaoDoScreen.tsx"), /sfx_daodo_notable_unlock/);
    assert.match(readWin("dao_do", "DaoDoScreen.tsx"), /sfx_respec_meridian_clear/);
    assert.match(readWin("beasts", "BeastsTab.tsx"), /playGameSfx\("beast_tame"\)/);
    assert.match(readWin("beasts", "InsectsTab.tsx"), /playGameSfx\("beast_tame"\)/);
  });

  it("RC16-8B-P2-02: a successful FormationBoard command bumps the revision once, through postFightWire", () => {
    const board = readWin("fight", "FormationBoard.tsx");
    assert.match(board, /await postFightWire\(client, \{ kind: "command", command, locale \}\)/);
    assert.doesNotMatch(board, /notifyWindowRuntimeRevision/);
    assert.match(readWin("fight", "game_data_loader.ts"), /notifySharedRevision\(commandRevisionScope\(req\.command\.kind\)\)/);
  });

  it("RC16-8B-P2-03: portrait_resolver normalizes Vietnamese sex tokens (nam/nu/nữ)", () => {
    const manifest = {
      castSet: new Set<string>(),
      typeList: ["m_prime_loose_low_01", "f_prime_loose_low_01"],
    };
    const mUrl = resolveCharacterPortraitUrl(
      { person_id: "p_a", name: "Unknown A", age: 40, realm_index: 0, sect_id: null, sect_name: null, sex: "Nam" },
      manifest,
    );
    const fUrl = resolveCharacterPortraitUrl(
      { person_id: "p_b", name: "Unknown B", age: 40, realm_index: 0, sect_id: null, sect_name: null, sex: "Nữ" },
      manifest,
    );
    assert.equal(mUrl, "/assets/portraits/type/m_prime_loose_low_01.webp");
    assert.equal(fUrl, "/assets/portraits/type/f_prime_loose_low_01.webp");
  });
});
