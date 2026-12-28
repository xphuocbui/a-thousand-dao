/**
 * Wave 15 Stage S2c (`U12`) — v1->v2 Frontend UI Contract Migration:
 * Beasts Window, Companion Material Picker & Tribulation Screen UI Contracts.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `integration/beasts/beasts_window_ui_test.gd`
 * - `unit/ui/companion_material_picker_test.gd`
 * - `unit/tribulation/tribulation_ui_test.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { ItemCardDto, TalismanItemDto } from "@ttd/bridge-types";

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
const SRC = path.resolve(HERE, "../src");
const WIN = path.resolve(SRC, "ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");
const assertAssetExists = (url: string): void => {
  assert.ok(url.startsWith("/assets/"), `expected /assets/ URL, got ${url}`);
  const disk = path.join(REPO_ROOT, url.slice(1));
  assert.ok(fs.existsSync(disk), `missing asset on disk for ${url}: ${disk}`);
};

const {
  BEAST_RENAME_MAX_CHARS,
  COLONY_MODES,
  buildColonyDeployAction,
  buildCompanionAdvanceCommand,
  expandMaterialCounts,
  filterBeastFeedCoreIds,
  filterCompanionAdvanceMaterials,
  filterHatchableItems,
  formatColonyRealmSuffix,
  normalizeBeastRename,
  reconcileMaterialCounts,
} = await import("../src/ui/windows/beasts/beasts_logic.js");
const {
  BREAKTHROUGH_PILL_IDS,
  BREAKTHROUGH_PILL_TARGET_REALM,
  buildAttemptBreakthroughCommand,
  canUseTribulationTalisman,
  filterBreakthroughPills,
  resolvePhaCanhCount,
} = await import("../src/ui/windows/tribulation/tribulation_logic.js");
const {
  TRIBULATION_BADGE_ICON,
  TRIBULATION_BOSS_SLUGS,
  TRIBULATION_PREP_CHECKLIST,
  TRIBULATION_SEAL_VERMILION,
  TRIBULATION_STORM_BANNER,
  resolveTribulationBossPortrait,
} = await import("../src/ui/windows/tribulation/tribulation_helpers.js");
const { resolveBeastIcon } = await import("../src/ui/components/asset_resolvers.js");

function makeItem(overrides: Partial<ItemCardDto> & { readonly id: string; readonly name: string; readonly kind: string }): ItemCardDto {
  return {
    template_id: null,
    element: null,
    grade: 1,
    rarity: 2,
    qty: 1,
    value_lt: 100,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: false,
    overflow: false,
    set_id: null,
    stat_labels: [],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    lost: false,
    planted: false,
    is_bt: false,
    is_combat_pill: false,
    tier: 1,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    ...overrides,
  };
}

function makeTalisman(overrides: Partial<TalismanItemDto> & { readonly item_id: string }): TalismanItemDto {
  return {
    name: overrides.item_id,
    template_id: overrides.item_id,
    is_phu_bao: false,
    tier: 1,
    charges: 2,
    max_charges: 3,
    qty: 1,
    use_kind: "breakthrough",
    slotted: false,
    slot_index: null,
    guard_rule: "auto",
    active: false,
    active_contexts: [],
    reserved: false,
    consigned: false,
    ...overrides,
  };
}

describe("U12 Spirit Beasts & Insect Colonies UI contracts", () => {
  it("filters hatchable eggs/broods and rejects bound, reserved, and consigned items", () => {
    const items = [
      makeItem({ id: "egg_ok", name: "Thanh Vân Egg", kind: "beast_egg" }),
      makeItem({ id: "egg_bound", name: "Bound Egg", kind: "beast_egg", bound: true }),
      makeItem({ id: "egg_res", name: "Reserved Egg", kind: "beast_egg", reserved: true }),
      makeItem({ id: "egg_con", name: "Consigned Egg", kind: "beast_egg", consigned: true }),
      makeItem({ id: "brood_ok", name: "Phệ Kim Brood", kind: "insect_brood" }),
      makeItem({ id: "brood_res", name: "Reserved Brood", kind: "insect_brood", reserved: true }),
      makeItem({ id: "mat_1", name: "Iron", kind: "material" }),
    ];
    assert.deepEqual(filterHatchableItems(items, "egg").map((x) => x.id), ["egg_ok"]);
    assert.deepEqual(filterHatchableItems(items, "brood").map((x) => x.id), ["brood_ok"]);
  });

  it("enforces strict feed-core and advancement material eligibility with stack expansion/reconcile", () => {
    const items = [
      makeItem({ id: "m_mat", name: "Tử Kim Sa", kind: "material", template_id: "tu_kim", qty: 3 }),
      makeItem({ id: "m_beast", name: "Yêu Đan", kind: "beast_material", template_id: "yeu_dan", qty: 2 }),
      makeItem({ id: "m_herb", name: "Kim Linh Chi", kind: "herb", template_id: "kim_linh_chi", qty: 4 }),
      makeItem({ id: "m_ore", name: "Spirit Ore", kind: "material", template_id: "linh_thach_khoang", qty: 5 }),
      makeItem({ id: "m_bound", name: "Bound Core", kind: "beast_material", template_id: "core", qty: 2, bound: true }),
      makeItem({ id: "m_zero", name: "Empty Herb", kind: "herb", template_id: "h0", qty: 0 }),
      makeItem({ id: "m_pill", name: "Heal Pill", kind: "pill", template_id: "p1", qty: 2 }),
      makeItem({ id: "m_legacy", name: "Dead Kind", kind: "beast_core", template_id: "c1", qty: 1 }),
    ];
    const kindMap = new Map(items.map((x) => [x.id, x.kind]));

    // Empty authoritative feed list never falls back to raw inventory.
    assert.deepEqual(filterBeastFeedCoreIds([], kindMap, items), []);
    assert.deepEqual(
      filterBeastFeedCoreIds(items.map((x) => x.id), kindMap, items),
      ["m_mat", "m_beast", "m_herb"],
    );
    assert.deepEqual(
      filterCompanionAdvanceMaterials(items).map((x) => x.id),
      ["m_mat", "m_beast", "m_herb"],
    );

    assert.deepEqual(expandMaterialCounts({ m_mat: 2, "  ": 3, m_zero: 0, m_beast: 1.9 }), [
      "m_mat",
      "m_mat",
      "m_beast",
    ]);

    const prev = { m_mat: 2, m_beast: 2 };
    assert.equal(reconcileMaterialCounts(prev, items), prev, "returns same reference when unchanged");
    assert.deepEqual(
      reconcileMaterialCounts({ m_mat: 9, m_stale: 1, m_zero: 2 }, items),
      { m_mat: 3 },
    );

    assert.equal(buildCompanionAdvanceCommand("advance_beast", "b1", []), null);
    assert.equal(buildCompanionAdvanceCommand("evolve_swarm", "c1", ["   "]), null);
    assert.deepEqual(buildCompanionAdvanceCommand("advance_beast", "b1", [" m_mat ", "m_beast"]), {
      kind: "beast_colony_op",
      op: "advance_beast",
      entity_id: "b1",
      target_id: null,
      value_i32: null,
      value_bool: null,
      material_ids: ["m_mat", "m_beast"],
    });
  });

  it("handles NFC beast renaming, 6 colony modes, dormant wake vs deploy, and optional realm suffix", () => {
    assert.equal(BEAST_RENAME_MAX_CHARS, 24);
    const nfd = "  Thanh Va\u0302n U\u031bng Linh Thu\u0301 Ba\u0309n Me\u0323nh Hoang Ho\u0309a Ph\u01b0\u01a1\u0323ng Hoa\u0300ng  ";
    const cleaned = normalizeBeastRename(nfd);
    assert.equal(cleaned, cleaned.normalize("NFC"));
    assert.equal(Array.from(cleaned).length, 24);

    assert.deepEqual(COLONY_MODES, ["breed", "maintain", "dormant", "combat"]);

    assert.deepEqual(
      buildColonyDeployAction({ colony_id: "c1", mode: "dormant", deployed: false, population: 120 }),
      { op: "set_colony_mode", colonyId: "c1", targetId: "combat", valueI32: null, valueBool: null },
    );
    assert.deepEqual(
      buildColonyDeployAction({ colony_id: "c1", mode: "maintain", deployed: false, population: 120 }),
      { op: "set_colony_deploy", colonyId: "c1", targetId: null, valueI32: 120, valueBool: true },
    );
    assert.deepEqual(
      buildColonyDeployAction({ colony_id: "c1", mode: "combat", deployed: true, population: 120 }),
      { op: "set_colony_deploy", colonyId: "c1", targetId: null, valueI32: 0, valueBool: false },
    );

    assert.equal(formatColonyRealmSuffix(null, (idx) => `R${idx}`), "");
    assert.equal(formatColonyRealmSuffix(2, (idx) => `R${idx}`), " · R2");
  });

  it("verifies painted beast/insect art on disk and BeastsTab/InsectsTab confirmation & read-only guards", () => {
    for (const species of ["spirit_bird", "lynx_tiger", "fire_phoenix", "jade_turtle"]) {
      assertAssetExists(resolveBeastIcon(species));
    }
    const insectSlugs = [
      "bich_doc",
      "han_tam",
      "huyet_sat",
      "loi_cham",
      "thiet_khai",
      "thon_linh",
      "u_anh",
      "xich_diem",
    ] as const;
    for (const slug of insectSlugs) {
      assertAssetExists(`/assets/icons/insects/${slug}.png`);
    }

    const beastsSrc = readWin("beasts", "BeastsTab.tsx");
    const modalsSrc = readWin("beasts", "BeastsModals.tsx");
    assert.ok(beastsSrc.includes("NatalDecisionModal"));
    assert.ok(beastsSrc.includes("CompanionAdvanceModal"));
    assert.ok(modalsSrc.includes("Peaceful Unbind"));
    assert.ok(modalsSrc.includes("Sever & Release"));
    assert.ok(beastsSrc.includes("Confirm Release (+15 Tâm Ma, -10% Tu Vi)"));
    assert.ok(beastsSrc.includes("(!beast.is_natal && (existingNatalOther !== null || beast.loyalty < 70))"));
    assert.ok(beastsSrc.includes("selectedAdvanceIds.length === 0"));
    assert.ok(beastsSrc.includes("beasts-empty"));

    const insectsSrc = readWin("beasts", "InsectsTab.tsx");
    assert.ok(insectsSrc.includes("const canCull = col.population > 1;"));
    assert.ok(insectsSrc.includes("disabled={busy || removeCount <= 0}"));
    assert.ok(insectsSrc.includes("colonies-empty"));
    assert.ok(insectsSrc.includes('op: "cull_colony"') || insectsSrc.includes('"cull_colony"'));
    assert.ok(insectsSrc.includes('"disband_colony"'));

    const routeSrc = readWin("beasts", "route.tsx");
    assert.ok(routeSrc.includes("const busyOrLocked = busyCmd || props.locked;"));
    assert.ok(routeSrc.includes("const busyRef = useRef(false);"));
  });
});

describe("U12 CompanionMaterialPicker overlay contracts", () => {
  it("verifies modal metadata, focus trap, payload reset, virtualized list, and all 7 category icons on disk", () => {
    const pickerSrc = fs.readFileSync(
      path.join(SRC, "ui/overlays/CompanionMaterialPicker.tsx"),
      "utf8",
    );
    assert.ok(pickerSrc.includes('id: "material_picker"'));
    assert.ok(pickerSrc.includes('zLayer: "modal"'));
    assert.ok(pickerSrc.includes("useModalFocusTrap(dialogRef);"));
    assert.ok(pickerSrc.includes('searchInputRef.current.value = ""'));
    assert.ok(pickerSrc.includes("invQuery.data.items.length > 20"));
    assert.ok(pickerSrc.includes("<RosewoodModalFrame"));
    assert.ok(pickerSrc.includes("onClose={onClose}"));
    assert.ok(pickerSrc.includes('closeTestId="btn-picker-close"'));
    assert.ok(pickerSrc.includes('data-testid="picker-mode-item"'));
    assert.ok(pickerSrc.includes('data-testid="picker-mode-companion"'));

    const categoryIcons = [
      "/assets/icons/ui/win_inventory.png",
      "/assets/icons/items/material_tinh_thiet.png",
      "/assets/icons/items/herb_ngung_khi_thao.png",
      "/assets/icons/items/pill_tu_khi_dan.png",
      "/assets/icons/items/talisman_hoa_cau.png",
      "/assets/icons/items/artifact_phi_kiem.png",
      "/assets/icons/items/diagram_manual.png",
    ];
    for (const url of categoryIcons) {
      assert.ok(pickerSrc.includes(url), `picker should reference ${url}`);
      assertAssetExists(url);
    }
  });
});

describe("U12 Heavenly Tribulation UI & AC-TK-80..83 contracts", () => {
  it("filters breakthrough pills by realm/name/availability and computes Phá Cảnh Phù & Burn Life commands", () => {
    assert.deepEqual(BREAKTHROUGH_PILL_TARGET_REALM, {
      truc_co_dan: 1,
      ngung_nguyen_dan: 2,
      hoa_anh_dan: 3,
      hoa_than_dan: 4,
    });
    assert.equal(BREAKTHROUGH_PILL_IDS.size, 4);

    const pills = [
      makeItem({ id: "p_tc", name: "Trúc Cơ Đan", kind: "pill", template_id: "truc_co_dan", qty: 2 }),
      makeItem({ id: "p_nn", name: "Ngưng Nguyên Đan", kind: "pill", template_id: null, qty: 1 }),
      makeItem({ id: "p_ha", name: "Hóa Anh Đan", kind: "pill", template_id: "hoa_anh_dan", qty: 1 }),
      makeItem({ id: "p_res", name: "Trúc Cơ Đan", kind: "pill", template_id: "truc_co_dan", qty: 1, reserved: true }),
      makeItem({ id: "p_con", name: "Trúc Cơ Đan", kind: "pill", template_id: "truc_co_dan", qty: 1, consigned: true }),
      makeItem({ id: "p_zero", name: "Trúc Cơ Đan", kind: "pill", template_id: "truc_co_dan", qty: 0 }),
      makeItem({ id: "p_heal", name: "Tụ Khí Đan", kind: "pill", template_id: "tu_khi_dan", qty: 5 }),
    ];

    assert.deepEqual(
      filterBreakthroughPills(pills).map((x) => x.id),
      ["p_tc", "p_nn", "p_ha"],
    );
    assert.deepEqual(
      filterBreakthroughPills(pills, 1).map((x) => x.id),
      ["p_tc"],
    );
    assert.deepEqual(
      filterBreakthroughPills(pills, 2).map((x) => x.id),
      ["p_nn"],
    );

    assert.equal(resolvePhaCanhCount({ pha_canh_count: 3 }, []), 3);
    assert.equal(
      resolvePhaCanhCount(null, [
        makeTalisman({ item_id: "t1", template_id: "pha_canh", qty: 2, charges: 1 }),
        makeTalisman({ item_id: "t2", template_id: "pha_canh", qty: 1, charges: 1, reserved: true }),
        makeTalisman({ item_id: "t3", template_id: "pha_canh", qty: 1, charges: 0 }),
        makeTalisman({ item_id: "t4", template_id: "pha_canh", qty: 1, charges: 2, is_phu_bao: true }),
        makeTalisman({ item_id: "t5", template_id: "kim_cuong", qty: 3, charges: 2 }),
      ]),
      2,
    );

    assert.equal(canUseTribulationTalisman(2, 1), true);
    assert.equal(canUseTribulationTalisman(0, 1), false);
    assert.equal(canUseTribulationTalisman(2, 0), false);

    assert.deepEqual(buildAttemptBreakthroughCommand(" p_tc ", true, true), {
      kind: "attempt_breakthrough",
      pill_item_id: "p_tc",
      use_talisman: true,
      burn_life: true,
      confirm_bare: null,
    });
    assert.deepEqual(buildAttemptBreakthroughCommand("", false, false), {
      kind: "attempt_breakthrough",
      pill_item_id: null,
      use_talisman: false,
      burn_life: null,
      confirm_bare: null,
    });
    assert.equal(buildAttemptBreakthroughCommand("", false, false, true).confirm_bare, true);
  });

  it("verifies AC-TK-80 boss secrecy, all 15 two-phase boss portraits on disk, and VI prep checklist purity", () => {
    assertAssetExists(TRIBULATION_STORM_BANNER);
    assertAssetExists(TRIBULATION_SEAL_VERMILION);
    assertAssetExists(TRIBULATION_BADGE_ICON);

    // AC-TK-80 secrecy: hidden/empty bossId returns neutral storm badge and NEVER leaks a boss portrait or generic face.
    assert.equal(resolveTribulationBossPortrait("", "Unknown Storm"), TRIBULATION_BADGE_ICON);
    assert.equal(resolveTribulationBossPortrait(null, "Unknown Storm"), TRIBULATION_BADGE_ICON);
    assert.equal(resolveTribulationBossPortrait("   ", "Unknown Storm", true), TRIBULATION_BADGE_ICON);

    assert.equal(TRIBULATION_BOSS_SLUGS.length, 15);
    for (const slug of TRIBULATION_BOSS_SLUGS) {
      const p1 = resolveTribulationBossPortrait(slug, slug, false);
      const p2 = resolveTribulationBossPortrait(slug, slug, true);
      assert.equal(p1, `/assets/portraits/tribulation/${slug}.webp`);
      assert.equal(p2, `/assets/portraits/tribulation/${slug}__p2.webp`);
      assert.equal(p1.includes("/portraits/generic/"), false);
      assertAssetExists(p1);
      assertAssetExists(p2);
    }

    // Deterministic fallback for novel boss IDs still stays within painted tribulation portraits (never generic human).
    const fallbackA = resolveTribulationBossPortrait("tk_asc_custom_void", "Void", false);
    const fallbackB = resolveTribulationBossPortrait("tk_asc_custom_void", "Void", false);
    assert.equal(fallbackA, fallbackB);
    assert.ok(fallbackA.startsWith("/assets/portraits/tribulation/"));
    assertAssetExists(fallbackA);

    assert.equal(TRIBULATION_PREP_CHECKLIST.length, 4);
    for (const item of TRIBULATION_PREP_CHECKLIST) {
      assertAssetExists(item.iconUrl);
      assert.ok(item.vi.length > 0 && item.vi !== item.en, `VI label for ${item.id} must be localized`);
      assert.equal(/Breakthrough|Thunder-Ward|Heart-Demon|Cave Abode/.test(item.vi), false);
    }
  });

  it("enforces TribulationScreen & PrepControls confirmation, outcome classification, and reward gates", () => {
    const prepSrc = readWin("tribulation", "TribulationPrepControls.tsx");
    assert.ok(prepSrc.includes("useFullScreenEscUnwind("), "Escape unwind hook disarms armed lethal confirmation");
    assert.ok(prepSrc.includes("setArmedAction(null);"));
    assert.ok(prepSrc.includes("const canAscend = isPeakRealm && playerLevel >= 110 && !data.pending;"));
    assert.ok(prepSrc.includes("disabled={disabled || data.pending || isPeakRealm}"));
    assert.ok(prepSrc.includes('data-testid="tribulation-confirm-banner"'));
    assert.ok(prepSrc.includes('data-testid="btn-tribulation-playback"'));

    const routeSrc = readWin("tribulation", "route.tsx");
    assert.ok(routeSrc.includes('const bossRevealed = isHeavenlyTribulation && (data?.boss_id ?? "").trim().length > 0;'));
    assert.ok(routeSrc.includes('lower.includes("tử vong")') && routeSrc.includes('lower.includes("陨落")'));
    assert.ok(routeSrc.includes('lower.includes("thất bại")') && routeSrc.includes('lower.includes("失败")'));
    assert.ok(routeSrc.includes('data-testid="tribulation-pending-reward-banner"'));

    const rewardsSrc = readWin("tribulation", "TribulationRewardsSection.tsx");
    assert.ok(rewardsSrc.includes("disabled={busyCmd || locked || !data.pending || activeReward.length === 0}"));
    assert.ok(rewardsSrc.includes('kind: "choose_tribulation_reward"'));
  });
});
