/**
 * Wave 18 Sub-Lane `8B-win-core` mandatory regression suite (`RC18-8B-01..07`).
 *
 * Covers both P1s (`RC18-8B-01` Inventory Unequip routing/dedupe, `RC18-8B-02` Fight
 * floating-number clamp, centered FightLogDrawer with fighter names, AutopsyPanel cleanup
 * & Back to Map wording) and all five P2 visual/UX parity RCs (`RC18-8B-03..07`).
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
import type {
  CharacterView,
  FightPlaybackView,
  ItemCardDto,
  RefiningDetailView,
  TribulationDetailView,
} from "@ttd/bridge-types";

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
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");
const readJson = <T = unknown>(...segs: string[]): T =>
  JSON.parse(fs.readFileSync(path.join(REPO_ROOT, ...segs), "utf8")) as T;

const { resolveInventoryEquippedAction } = await import(
  "../src/ui/windows/inventory/inventory_logic.js"
);
const { InventoryDetailPane } = await import(
  "../src/ui/windows/inventory/InventoryDetailPane.js"
);
const { floatingNumberStyle } = await import(
  "../src/ui/windows/fight/fight_screen_helpers.js"
);
const { FightLogDrawer } = await import("../src/ui/windows/fight/FightLogDrawer.js");
const { AutopsyPanel } = await import("../src/ui/windows/fight/AutopsyPanel.js");
const { fallbackTitle } = await import("../src/ui/windows/character/character_logic.js");
const { CharacterOverviewTab } = await import(
  "../src/ui/windows/character/CharacterOverviewTab.js"
);
const { CharacterInteractTab } = await import(
  "../src/ui/windows/character/CharacterInteractTab.js"
);
const { CharacterBiographyTab, CharacterCombatTab } = await import(
  "../src/ui/windows/character/CharacterTabs.js"
);
const { ABODE_HERB_NAMES, formatAbodeHerbOrRecipeName } = await import(
  "../src/ui/windows/abode/abode_helpers.js"
);
const {
  ARTIFACT_BASE_NAMES,
  VALID_ARTIFACT_BASES,
  formatMultiKilnOpLabel,
  formatRefiningBaseName,
} = await import("../src/ui/windows/refining/refining_helpers.js");
const { RefiningKilnAndNamedTab } = await import(
  "../src/ui/windows/refining/RefiningKilnAndNamedTab.js"
);
const { TribulationPrepControls } = await import(
  "../src/ui/windows/tribulation/TribulationPrepControls.js"
);
const { resolveValidBeastFeedId } = await import(
  "../src/ui/windows/beasts/beasts_logic.js"
);

function makeItem(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "i1",
    name: "Thanh Phong Kiếm",
    kind: "artifact",
    template_id: "phi_kiem",
    element: "kim",
    grade: 1,
    rarity: 2,
    qty: 1,
    value_lt: 120,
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

function makePlayback(): FightPlaybackView {
  return {
    fight_id: "practice_18",
    seed: "123456",
    win_code: "A",
    ending: 0,
    duration_ms: 8200,
    side_a: {
      side: "A",
      person_id: "p1",
      name: "Lâm Thanh",
      realm_index: 1,
      portrait_path: null,
      element: "moc",
      hp_max: 400,
      qi_max: 120,
      hp_end: 260,
      qi_end: 45,
      dealt: 145,
      healed: 0,
      ward_paid: 20,
      down: false,
      fled: false,
    },
    side_b: {
      side: "B",
      person_id: "p2",
      name: "Doãn Ngọc Hành",
      realm_index: 1,
      portrait_path: null,
      element: "kim",
      hp_max: 380,
      qi_max: 110,
      hp_end: 0,
      qi_end: 10,
      dealt: 92,
      healed: 0,
      ward_paid: 0,
      down: true,
      fled: false,
    },
    log_rows: [
      {
        index: 0,
        t_ms: 1200,
        side: "A",
        other: "B",
        kind: "hit",
        name: "Thanh Phong Kiếm",
        hit_kind: "slash",
        values: [145, 0, 145],
        vfx_recipe_key: "slash_jade_wave",
        sfx_cue_key: "combat_hit",
      },
      {
        index: 1,
        t_ms: 2400,
        side: "B",
        other: "A",
        kind: "hit",
        name: "Kim Quang Ấn",
        hit_kind: "strike",
        values: [92, 0, 92],
        vfx_recipe_key: "imp_gold_burst",
        sfx_cue_key: "combat_hit",
      },
    ],
    autopsy: [
      {
        label_key: "fight.side_a.dealt",
        total: 145,
        steps: [
          {
            op: { kind: "set" },
            label_key: "Thanh Phong Kiếm",
            source_key: null,
            value: 145,
            pct: null,
            after: 145,
            bound_kind: null,
            clamped_side: null,
          },
        ],
      },
      {
        label_key: "fight.side_b.dealt",
        total: 92,
        steps: [],
      },
    ],
    missed_casts: [
      {
        side: "B",
        art_id: "canh_kim_kiem_khi",
        first_reason: "no_qi",
        first_t_ms: 1800,
        count: 2,
      },
    ],
    vfx_recipe_keys: ["slash_jade_wave", "imp_gold_burst"],
    sfx_cue_keys: ["combat_hit", "combat_ko"],
  };
}

function makeCharacter(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p100",
    name: "Vô Danh",
    nickname: null,
    is_player: false,
    alive: true,
    age: 22,
    lifespan_max: 120,
    realm_index: 0,
    realm_name: "Qi Refining",
    stage: 0,
    level: 1,
    tu_vi: 12,
    dan_doc: 0,
    tam_ma: 0,
    balance_lt: 50,
    combat_rating: 42,
    sect_id: "s1",
    sect_name: "Thiên Xu Tông",
    sect_rank: "noi_mon",
    location_id: "l1",
    location_name: "Tùng Hạ Thị",
    co_residing: false,
    sex: "male",
    portrait_path: null,
    stats: [
      { key: "ngo_tinh", label: "Comprehension", total: 65, unit: "flat", breakdown: { label_key: "ngo_tinh", total: 65, steps: [] } },
      { key: "can_cot", label: "Physique", total: 55, unit: "flat", breakdown: { label_key: "can_cot", total: 55, steps: [] } },
      { key: "than_hon", label: "Soul", total: 72, unit: "flat", breakdown: { label_key: "than_hon", total: 72, steps: [] } },
      { key: "khi_van", label: "Fortune", total: 48, unit: "flat", breakdown: { label_key: "khi_van", total: 48, steps: [] } },
      { key: "dao_tam", label: "Dao Heart", total: 60, unit: "flat", breakdown: { label_key: "dao_tam", total: 60, steps: [] } },
      { key: "mi_luc", label: "Presence", total: 51, unit: "flat", breakdown: { label_key: "mi_luc", total: 51, steps: [] } },
      { key: "cultivation_speed_pct", label: "Cult Speed", total: 17.5, unit: "pct", breakdown: { label_key: "cult_speed", total: 17.5, steps: [] } },
    ],
    traits: [],
    cong_phap: [
      { slot: "main", tech_id: "huyen_hoang_cong", name: "Huyền Hoàng Công", layer: 2, elements: ["tho"], tech_kind: "main" },
    ],
    known_manuals: [],
    plain_arts: [],
    gear: [],
    ties: [],
    formation: { preset_slot: "default", diagram_id: null, diagram_name: "None", slotted_arts: 0 },
    qualified_variant_elems: ["bang", "loi"],
    ...overrides,
  };
}

describe("Wave 18 8B-win-core regression tests (RC18-8B-01..07)", () => {
  it("RC18-8B-01 (P1): Inventory routes talismans -> unslot_talisman (no twin button), manuals -> Manage, and shortens search placeholder", () => {
    const manual = makeItem({ id: "m1", name: "Huyền Hoàng Công", kind: "cong_phap", equipped: true, equipped_slot: "manual" });
    const talisman = makeItem({ id: "t1", name: "Lôi Đạn Phù", kind: "talisman", template_id: "loi_dan_phu", equipped: true, equipped_slot: "talisman" });
    const phuBao = makeItem({ id: "pb1", name: "Xích Viêm Phù Bảo", kind: "phu_bao", is_phu_bao: true, equipped: true, equipped_slot: "talisman" });
    const sword = makeItem({ id: "a1", name: "Thanh Phong Kiếm", kind: "artifact", equipped: true, equipped_slot: "weapon" });

    assert.equal(resolveInventoryEquippedAction(manual), "manage_manual");
    assert.equal(resolveInventoryEquippedAction(talisman), "unslot_talisman");
    assert.equal(resolveInventoryEquippedAction(phuBao), "unslot_talisman");
    assert.equal(resolveInventoryEquippedAction(sword), "unequip_artifact");
    assert.equal(resolveInventoryEquippedAction({ ...sword, equipped: false }), "none");

    const talHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: talisman,
        isSlottedTalisman: true,
        equippedComparison: null,
        lang: "en",
        busy: false,
        canPawn: false,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    const unslotMatches = talHtml.match(/btn-unslot-talisman-t1/g) ?? [];
    assert.equal(unslotMatches.length, 1, "slotted talisman must render exactly one unslot button");
    assert.doesNotMatch(talHtml, />Unequip</);

    const manualHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: manual,
        isSlottedTalisman: false,
        equippedComparison: null,
        lang: "en",
        busy: false,
        canPawn: false,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.match(manualHtml, /btn-manage-manual-m1/);
    assert.match(manualHtml, />Manage</);
    assert.doesNotMatch(manualHtml, />Unequip</);

    const routeSrc = readWin("inventory", "route.tsx");
    const actionsSrc = readWin("inventory", "inventory_actions.ts");
    const headerSrc = readWin("inventory", "InventoryHeaderBar.tsx");
    assert.match(actionsSrc, /resolveInventoryEquippedAction/);
    assert.match(actionsSrc, /navigateToWindow\("character", "", "equipment"\)/);
    assert.match(headerSrc, /Search items\.\.\./);
    assert.doesNotMatch(routeSrc, /Vietnamese safe/);
  });

  it("RC18-8B-02 (P1): Fight clamps floatingNumberStyle [16%,84%]/[14%,70%], centers FightLogDrawer with names, cleans AutopsyPanel & unifies Back to Map", () => {
    const lowLeft = floatingNumberStyle({
      id: 1,
      side: "A",
      text: "701",
      kind: "damage",
      screenX01: 0.1,
      screenY01: 0.08,
      scale: 1,
      opacity: 1,
    });
    assert.equal(lowLeft.left, "16.0%");
    const topPct = parseFloat(String(lowLeft.top));
    assert.ok(topPct >= 14 && topPct <= 18, `expected top in [14, 18], got ${lowLeft.top}`);

    const highRight = floatingNumberStyle({
      id: 2,
      side: "B",
      text: "KO!",
      kind: "ko",
      screenX01: 0.95,
      screenY01: 0.02,
      scale: 1,
      opacity: 1,
    });
    assert.equal(highRight.left, "84.0%");
    assert.equal(highRight.top, "14.0%");

    const pb = makePlayback();
    const drawerHtml = renderToStaticMarkup(
      createElement(FightLogDrawer, {
        playback: pb,
        tMs: 2500,
        onSeekMs: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.match(drawerHtml, /Lâm Thanh/);
    assert.match(drawerHtml, /Doãn Ngọc Hành/);
    assert.doesNotMatch(drawerHtml, /\[A\]/);
    assert.doesNotMatch(drawerHtml, /\[B\]/);
    assert.match(drawerHtml, /left:50%/);
    assert.doesNotMatch(drawerHtml, /left:12px/);

    const autopsyHtml = renderToStaticMarkup(
      createElement(AutopsyPanel, {
        playback: pb,
        showDevDebug: false,
        onClose: () => undefined,
        onOpenFightLog: () => undefined,
        onBackToMap: () => undefined,
      }),
    );
    assert.match(autopsyHtml, /btn-autopsy-tab-verdict/);
    assert.match(autopsyHtml, /btn-autopsy-tab-details/);
    assert.match(autopsyHtml, /Lâm Thanh dealt 145 and took 92/);
    const autopsySrc = readWin("fight", "AutopsyPanel.tsx");
    assert.match(autopsySrc, /activeTab === "details"/);
    assert.match(autopsySrc, /Damage Dealt/);
    assert.doesNotMatch(autopsyHtml, /SIDE A DAMAGE DEALT/i);
    assert.doesNotMatch(autopsyHtml, /combat_hit/);
    assert.doesNotMatch(autopsyHtml, /combat_ko/);
    assert.doesNotMatch(autopsyHtml, /Seed:/);
    assert.match(autopsyHtml, /Back to Map/);

    assert.match(readWin("fight", "PlaybackBar.tsx"), /Back to Map \(Esc\)/);
    assert.doesNotMatch(readWin("fight", "AutopsyPanel.tsx"), /Back to the map/);
  });

  it("RC18-8B-03 (P2): Character Overview widens THIÊN PHÚ & mounts CÔNG PHÁP card, passes lang to formatSectRank, drops (T-1), fixes Unicode fallbackTitle, deduplicates Ask for Work", () => {
    const ch = makeCharacter();
    const ovHtml = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: ch, lang: "en" }));
    assert.match(ovHtml, /270px minmax\(0,\s*1fr\)/);
    assert.match(ovHtml, /character-overview-cong-phap-card/);
    assert.match(ovHtml, /Huyền Hoàng Công/);
    assert.match(ovHtml, /character-overview-cong-phap-card/);

    const bioHtml = renderToStaticMarkup(createElement(CharacterBiographyTab, { data: ch, lang: "en" }));
    assert.match(bioHtml, /Inner Disciple/);
    assert.doesNotMatch(bioHtml, /Chiến lực T-1/);

    const combatHtml = renderToStaticMarkup(createElement(CharacterCombatTab, { data: ch, lang: "en" }));
    assert.doesNotMatch(combatHtml, /\(T-1\)/);

    const interactHtml = renderToStaticMarkup(
      createElement(CharacterInteractTab, {
        data: ch,
        lang: "en",
        onOpenBiography: () => undefined,
        onRefetch: () => undefined,
      }),
    );
    assert.match(interactHtml, /Inner Disciple/);
    const askWorkCount = (interactHtml.match(/Ask for [Ww]ork/g) ?? []).length;
    assert.equal(askWorkCount, 1, "Ask for work must appear once, not duplicated");

    assert.equal(fallbackTitle("huyền_hoàng_công"), "Huyền Hoàng Công");
    assert.equal(fallbackTitle("thanh_tâm_kiếm"), "Thanh Tâm Kiếm");
    assert.match(readWin("character", "CharacterBiographyTab.tsx"), /nodeMinWidth=\{168\}/);
  });

  it("RC18-8B-04 (P2): Abode maps all 28 herbs from items_herbs.json with diacritics & eliminates tripled place_name header", () => {
    const herbsJson = readJson<{ herbs: Array<{ id: string; name: string }> }>(
      "assets",
      "data",
      "items_herbs.json",
    );
    assert.equal(herbsJson.herbs.length, 28);
    assert.equal(Object.keys(ABODE_HERB_NAMES).length, 28);
    for (const h of herbsJson.herbs) {
      assert.equal(
        formatAbodeHerbOrRecipeName(h.id),
        h.name,
        `Abode herb ${h.id} must map to exact Vietnamese name ${h.name}`,
      );
    }
    assert.equal(formatAbodeHerbOrRecipeName("truc_co_dan"), "Trúc Cơ Đan");
    assert.equal(formatAbodeHerbOrRecipeName("hoa_than_dan"), "Hóa Thần Đan");

    const abodeRouteSrc = readWin("abode", "route.tsx");
    assert.match(abodeRouteSrc, /data-testid="abode-place-name"/);
    assert.match(abodeRouteSrc, /Inspect Place ›/);
    const placeNameRenders = (abodeRouteSrc.match(/data\.place_name/g) ?? []).length;
    assert.ok(placeNameRenders <= 2, `expected place_name at most in img alt + abode-place-name, got ${placeNameRenders}`);
  });

  it("RC18-8B-05 (P2): Refining maps all 32 Forge bases with diacritics, forwards variant_elem on row Craft, aligns preflight warning count & localizes multi-step kiln", () => {
    const artifactsJson = readJson<{ bases: Array<{ id: string; name: string }> }>(
      "assets",
      "data",
      "items_artifacts.json",
    );
    assert.equal(artifactsJson.bases.length, 32);
    assert.equal(VALID_ARTIFACT_BASES.length, 32);
    assert.equal(Object.keys(ARTIFACT_BASE_NAMES).length, 32);
    for (const b of artifactsJson.bases) {
      assert.equal(
        formatRefiningBaseName(b.id),
        b.name,
        `Refining base ${b.id} must map to exact Vietnamese name ${b.name}`,
      );
    }

    assert.equal(formatMultiKilnOpLabel("multi_begin", false, "en"), "Begin Job");
    assert.equal(formatMultiKilnOpLabel("multi_step", false, "en"), "Step Season");
    assert.equal(formatMultiKilnOpLabel("multi_continue", false, "en"), "Resume");
    assert.equal(formatMultiKilnOpLabel("multi_end", false, "en"), "Cancel Job");
    assert.equal(formatMultiKilnOpLabel("multi_end", true, "en"), "Cancel Sealing");

    const recipesSrc = readWin("refining", "RefiningRecipesTab.tsx");
    assert.match(recipesSrc, /variant_elem:\s*!isNamedBlueprintRow && selectedVariantElem\.length > 0/);
    assert.match(recipesSrc, /formatAccentedSlug\(elem\)/);

    const routeSrc = readWin("refining", "route.tsx");
    assert.doesNotMatch(routeSrc, /icon:\s*selectedMaterials\.length > 0 \? "ok" : "warn"/);

    const kilnData: RefiningDetailView = {
      player_id: "p1",
      player_balance: 500,
      known_blueprint_count: 1,
      active_multi_job: null,
      active_multi_job_paused: false,
      multi_step_index: 0,
      recipes: [],
      items: [],
      sealable_arts: [],
      qualified_variant_elems: ["bang"],
    };
    const kilnHtml = renderToStaticMarkup(
      createElement(RefiningKilnAndNamedTab, {
        data: kilnData,
        selectedMaterials: [],
        onRemoveMaterial: () => undefined,
        onPickMaterial: () => undefined,
        customName: "",
        onCustomNameCommit: () => undefined,
        busyCmd: false,
        lang: "en",
        onRunAction: async () => undefined,
      }),
    );
    assert.match(kilnHtml, /refining-multi-kiln-section/);
    assert.match(kilnHtml, /Multi-Season Kiln &amp; Seal Phù Bảo/);
    assert.match(kilnHtml, />Begin Job</);
    assert.match(kilnHtml, />Step Season</);
    assert.match(kilnHtml, />Băng</);
    assert.doesNotMatch(kilnHtml, />Multi Begin</);
  });

  it("RC18-8B-06 (P2): Talismans sums total qty for Owned Talismans KPI, fixes accented Phù Bảo & Golden Core+, and scopes Seal bar inside tab", () => {
    const talRouteSrc = readWin("talismans", "route.tsx");
    assert.match(talRouteSrc, /Talisman Workshop/);
    assert.match(talRouteSrc, /Phù Bảo Sealing Bench/);
    assert.doesNotMatch(talRouteSrc, /Phu Bao/);
    assert.match(talRouteSrc, /reduce\(\(acc, t\) => acc \+ Math\.max\(1, Math\.round\(t\.qty \|\| 1\)\), 0\)/);
    assert.match(talRouteSrc, /data-testid="talisman-seal-bench"/);

    const tabBarIdx = talRouteSrc.indexOf("TALISMAN_TABS.map");
    const sealBarIdx = talRouteSrc.indexOf("<TalismanSealControlBar");
    assert.ok(tabBarIdx > 0 && sealBarIdx > tabBarIdx, "TalismanSealControlBar must render after the tab bar inside its owning tab");

    const sealBarSrc = readWin("talismans", "TalismanSealControlBar.tsx");
    assert.match(sealBarSrc, /Golden Core\+/);
    assert.doesNotMatch(sealBarSrc, /Core Formation\+/);
  });

  it("RC18-8B-07 (P2): Tribulation localizes target realm & fixes Open Đạo Đồ; Beasts validates feedItemIds.includes(...)", () => {
    const tribRouteSrc = readWin("tribulation", "route.tsx");
    const tribHeroSrc = readWin("tribulation", "TribulationHeroBanner.tsx");
    const tribRewardsSrc = readWin("tribulation", "TribulationRewardsSection.tsx");
    assert.match(tribHeroSrc, /formatRealm\(data\.current_realm_index, lang\)[\s\S]*?formatRealm\(data\.target_realm_index, lang\)/);
    assert.doesNotMatch(tribRouteSrc, /data\.target_realm_name/);
    assert.doesNotMatch(tribHeroSrc, /data\.target_realm_name/);
    assert.match(tribRewardsSrc, /data-testid="btn-tribulation-claim-reward"/);
    assert.match(tribRewardsSrc, /disabled=\{busyCmd \|\| locked \|\| !data\.pending \|\| activeReward\.length === 0\}/);

    const tribData: TribulationDetailView = {
      person_id: "p1",
      current_realm_index: 0,
      target_realm_index: 1,
      target_realm_name: "Trúc Cơ",
      strike_waves: 0,
      survival_estimate: 0.75,
      pending: false,
      boss_id: "",
      boss_name: "",
      rewards: [],
      prep_notes: [],
      replay_fight_id: null,
      pha_canh_count: 0,
      burn_life_available: false,
    };
    const prepHtml = renderToStaticMarkup(
      createElement(TribulationPrepControls, {
        data: tribData,
        lang: "en",
        breakthroughPills: [],
        selectedPillId: "",
        onSelectPill: () => undefined,
        useTalisman: false,
        onToggleTalisman: () => undefined,
        phaCanhCount: 0,
        isPeakRealm: false,
        playerLevel: 10,
        busyCmd: false,
        locked: false,
        onRunCommand: async () => undefined,
      }),
    );
    assert.match(prepHtml, /Open Đạo Đồ/);
    assert.doesNotMatch(prepHtml, /Open Dao Do/);

    // Beasts stale feedItemIds regression check
    assert.equal(resolveValidBeastFeedId("core_deleted", "core_2", ["core_2", "core_3"]), "core_2");
    assert.equal(resolveValidBeastFeedId("core_deleted", "also_deleted", ["core_3"]), "core_3");
    assert.equal(resolveValidBeastFeedId("core_3", "core_2", ["core_2", "core_3"]), "core_3");
    assert.equal(resolveValidBeastFeedId("core_deleted", "also_deleted", []), "");
    assert.match(readWin("beasts", "BeastsTab.tsx"), /resolveValidBeastFeedId/);
  });
});
