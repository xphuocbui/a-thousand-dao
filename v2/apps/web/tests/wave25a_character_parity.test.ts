/**
 * Wave 25a — Lane 2 Character Window & BuildPreflightStrip v1-vs-v2 Parity Regression Suite.
 *
 * Covers every requirement (#1..#8) plus strict file-hygiene verification.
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
  Breakdown,
  BuildPreflightDto,
  CharacterView,
  ItemCardDto,
  StatSheetRowDto,
  TalismanItemDto,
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
    if (url.startsWith("file:") && (url.endsWith(".tsx") || url.endsWith(".ts"))) {
      const filePath = fileURLToPath(url);
      if (!filePath.includes(`${path.sep}node_modules${path.sep}`)) {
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
    }
    return nextLoad(url, context);
  },
});

const {
  BuildPreflightStrip,
  BreakthroughSoftKneeBadge,
  PreflightCostGateRow,
  resolveStatTileOverride,
} = await import("../src/ui/components/BuildPreflightStrip.js");
const {
  buildPreflightBadgeItems,
  computeBreakthroughSoftKnee,
  extractStatOverridesFromPreflight,
} = await import("../src/ui/windows/character/build_preflight_mapper.js");
const { CharacterHeaderStrip } = await import("../src/ui/windows/character/CharacterHeaderStrip.js");
const {
  computeLifespanHeaderInfo,
  isProvisionalCombatRating,
  resolveSocialStatusBadge,
} = await import("../src/ui/windows/character/character_header_helpers.js");
const { CharacterOverviewTab } = await import("../src/ui/windows/character/CharacterOverviewTab.js");
const { CharacterCombatTab } = await import("../src/ui/windows/character/CharacterCombatTab.js");
const {
  CharacterGuardInspector,
  GUARD_PRESET_SPECS,
  isTrivialGuardRule,
  serializeGuardPredicates,
} = await import("../src/ui/windows/character/CharacterGuardInspector.js");
const { computeWilsonCi95, computeSustainTelemetry } = await import(
  "../src/ui/windows/character/CharacterCombatSustainSection.js"
);
const { serializeRustGuardExpr } = await import("../src/ui/windows/character/character_guard_helpers.js");
const { CharacterEquipmentTab } = await import("../src/ui/windows/character/CharacterEquipmentTab.js");
const { CharacterFateTab } = await import("../src/ui/windows/character/CharacterFateTab.js");
const { CharacterBiographyTab } = await import("../src/ui/windows/character/CharacterBiographyTab.js");
const { CharacterInteractTab } = await import("../src/ui/windows/character/CharacterInteractTab.js");
const { isItemNatal } = await import("../src/ui/windows/character/CharacterInteractParamBar.js");
const {
  classifyAttitudeBand,
  evaluateInteractVerb,
} = await import("../src/ui/windows/character/character_interact_helpers.js");
const { NPC_INTERACTION_CATALOG } = await import("../src/ui/windows/character/character_interact_catalog.js");
const { buildLineageGraph } = await import("../src/ui/windows/character/character_lineage.js");
const {
  collectCongPhapChooserRows,
  resolveCongPhapMaxLayers,
} = await import("../src/ui/windows/character/character_logic.js");
const {
  formatTraitTierRoman,
  resolveTraitIconUrl,
  resolveTraitTier,
} = await import("../src/ui/windows/character/character_trait_catalog.js");
const { LineageTreeCanvas } = await import("../src/ui/widgets/LineageTreeCanvas.js");

function mkStat(key: string, label: string, total: number, unit = ""): StatSheetRowDto {
  const breakdown: Breakdown = { label_key: key, total, steps: [] };
  return { key, label, total, unit, breakdown };
}

function makePreflight(overrides: Partial<BuildPreflightDto> = {}): BuildPreflightDto {
  return {
    is_clean: false,
    active_art_count: 2,
    total_art_count: 4,
    active_art_ratio: "2/4",
    active_art_ids: ["sword_slash", "jade_cut"],
    adapted_art_ids: [],
    has_zero_offense: false,
    stripped_arts: [
      { art_id: "fire_palm", art_name: "Fire Palm", only_tag: "sword", source_name: "Blade Vow" },
    ],
    root_locked_arts: [],
    phantom_companion_sources: [],
    dead_healing: true,
    scoped_matches: [
      {
        source_id: "tree:sword_mastery",
        source_name: "Sword Mastery",
        scope: ["sword"],
        stat: "dmg_pct",
        matched_art_count: 2,
        matched_art_ids: ["sword_slash", "jade_cut"],
        inactive: false,
      },
      {
        source_id: "i99",
        source_name: "Jade Ring",
        scope: ["ice"],
        stat: "dmg_pct",
        matched_art_count: 0,
        matched_art_ids: [],
        inactive: true,
      },
    ],
    stance_clashes: [],
    coexisting_stance_labels: [],
    clock_conflict_summaries: [],
    stat_override_summaries: ["Block Rating: 24 -> 0 (Glass Cannon)"],
    error_count: 3,
    warning_count: 1,
    positive_count: 1,
    ...overrides,
  };
}

function makeChar(overrides: Record<string, unknown> = {}): CharacterView {
  const base: CharacterView = {
    person_id: "p1",
    name: "Trần Thanh Vân",
    nickname: "Thanh Phong",
    is_player: true,
    alive: true,
    age: 108,
    lifespan_max: 120,
    realm_index: 1,
    realm_name: "Foundation",
    stage: 3,
    level: 9,
    tu_vi: 120,
    dan_doc: 45,
    tam_ma: 76,
    sect_id: "s1",
    sect_name: "Thanh Vân Tông",
    sect_rank: "inner_disciple",
    location_id: "loc_1",
    location_name: "Thanh Vân Phong",
    balance_lt: 450,
    combat_rating: 312,
    stats: [
      mkStat("tu_vi_req", "Tu Vi Req", 100),
      mkStat("linh_can_kim", "Kim", 68),
      mkStat("linh_can_hoa", "Hỏa", 74),
      mkStat("linh_can_loi", "Lôi", 55),
      mkStat("khi_huyet_max", "HP", 800),
      mkStat("hp_cur", "HP Cur", 520),
      mkStat("linh_luc_max", "Qi", 600),
      mkStat("than_thuc_max", "Sense", 220),
      mkStat("block", "Block", 24),
      mkStat("qi_regen_per_s", "Qi Regen", 14, "/s"),
      mkStat("qi_burn_per_s", "Qi Burn", 22, "/s"),
      mkStat("cost_red_pct", "Cost Red", 45, "%"),
      mkStat("khi_dao_level", "Khí Đạo", 3),
      mkStat("dan_dao_level", "Đan Đạo", 2),
      mkStat("phu_dao_level", "Phù Đạo", 4),
      mkStat("dao_marks_open", "Dao Marks", 7),
      mkStat("dao_points_unspent", "Unspent", 2),
      mkStat("burn_life_available", "Burn Life", 1),
      mkStat("pavilion_bt_bonus", "Pavilion", 4),
    ],
    cong_phap: [
      { slot: "main", tech_id: "cp_1", name: "Thanh Vân Kiếm Quyết", elements: ["kim"], layer: 5 },
      { slot: "aux:0", tech_id: null, name: "", elements: [], layer: 0 },
    ],
    gear: [
      { slot: "weapon", item_id: "i1", item_name: "Thanh Phong Kiếm", grade: 3, controlled: true },
    ],
    traits: [
      { id: "sword_heart", name: "Sword Heart II", category: "martial" },
      { id: "clan_heir", name: "Clan Heir", category: "origin" },
    ],
    ties: [
      { target_id: "p2", target_name: "Lý Sư Phụ", relation: "master", score: 82, pinned: true, alive: true },
      { target_id: "p3", target_name: "Tổ Sư", relation: "grandmaster", score: 65, pinned: false, alive: false },
      { target_id: "p4", target_name: "Trần Tiểu Đệ", relation: "disciple", score: 50, pinned: true, alive: true },
      { target_id: "p5", target_name: "Trần Đồ Tôn", relation: "granddisciple", score: 35, pinned: false, alive: true },
    ],
    formation: { preset_slot: "foreseen", diagram_id: "d_5elem", diagram_name: "Ngũ Hành Trận", slotted_arts: 3 },
    co_residing: false,
    known_manuals: [
      { slot: "known", tech_id: "cp_1", name: "Thanh Vân Kiếm Quyết", elements: ["kim"], layer: 5 },
      { slot: "known", tech_id: "cp_2", name: "Bích Thủy Thân Pháp", elements: ["thuy"], layer: 2 },
    ],
    plain_arts: [],
    qualified_variant_elems: ["loi"],
    preflight: makePreflight(),
  };
  return { ...base, ...overrides } as CharacterView;
}

describe("Wave 25a — Lane 2 Character Window & BuildPreflightStrip parity", () => {
  it("1. Character Header: lifespan warning badge, provisional ~ rating, and social status badge", () => {
    const c = makeChar({
      age: 112,
      lifespan_max: 120,
      combat_rating: 180,
      provisional: true,
      social_status: {
        status: "married",
        label: "Dao Companion of Lý Sư Phụ",
        summary: "Bound in Dao companionship.",
        spouse_name: "Lý Sư Phụ",
      },
    });
    const life = computeLifespanHeaderInfo(c);
    assert.equal(life.warn, true);
    assert.equal(isProvisionalCombatRating(c), true);
    const ss = resolveSocialStatusBadge(c, "en");
    assert.equal(ss.status, "married");
    assert.ok(ss.label.includes("Dao Companion"));
    assert.ok(!resolveSocialStatusBadge(makeChar(), "en").label.includes("Thanh Vân Tông"));

    // Wave 27W-2: Rust Option<String> social_status formats
    const ssCelibate = resolveSocialStatusBadge(makeChar({ social_status: "vowed_celibate" }), "en");
    assert.equal(ssCelibate.status, "vowed_celibate");
    assert.ok(ssCelibate.label.includes("Vowed Celibate"));
    const ssVowedWidow = resolveSocialStatusBadge(makeChar({ social_status: "vowed_widow:Lâm Tố" }), "en");
    assert.equal(ssVowedWidow.status, "vowed_widow");
    assert.equal(ssVowedWidow.fact, "Lâm Tố");
    const ssWidowed = resolveSocialStatusBadge(makeChar({ social_status: "widowed:Trần Nguyệt" }), "en");
    assert.equal(ssWidowed.status, "widowed_open");
    assert.equal(ssWidowed.fact, "Trần Nguyệt");
    const ssDaoLu = resolveSocialStatusBadge(makeChar({ social_status: "dao_lu:Tô Thanh" }), "en");
    assert.equal(ssDaoLu.status, "married");
    assert.ok(ssDaoLu.label.includes("Tô Thanh"));
    assert.equal(ssDaoLu.tone, "gilt");

    const html = renderToStaticMarkup(createElement(CharacterHeaderStrip, { data: makeChar({ sect_contribution: 185, ...c }), lang: "en" }));
    assert.match(html, /char-header-lifespan-warn/);
    assert.match(html, /data-testid="char-header-rating"[^>]*data-provisional="true"/);
    assert.match(html, /~180/);
    assert.match(html, /char-header-social-status/);
    assert.match(html, /char-header-sect-contribution/);
  });

  it("2. Character Overview: Bottleneck panel, trait artwork + Roman tier, Quick Heal, Variant Root cards, dynamic Công Pháp layers", () => {
    assert.equal(resolveTraitIconUrl("sword_heart"), "/assets/icons/traits/sword_heart.png");
    assert.equal(resolveTraitTier({ id: "sword_heart", name: "Sword Heart II", category: "martial" }), 2);
    assert.equal(formatTraitTierRoman(2), "II");

    const c = makeChar({
      tu_vi: 9999,
      quick_heal_pills: [{ item_id: "pill_hx", name: "Hồi Xuân Đan", qty: 3 }],
      cong_phap: [
        { slot: "main", tech_id: "cp_nine", name: "Cửu Chuyển Huyền Công", elements: ["kim"], layer: 5, layers: 9, mastery: 40, next_cost: 100, usable: false },
      ],
      breakthrough_quote: {
        at_bottleneck: true, is_pill: true, condition_met: true, condition_kind: "tam_ma_max", condition_text: "heart demon 15.00, at most 60",
        pill_id: "i9", pill_rank: 1, chance_pct: 65, chance_with_talisman_pct: 70, bare_chance_pct: 12, talisman_bonus_pp: 5, talisman_effective_pp: 5,
        extras_pp: 14, effective_extras_pp: 10.4, soft_knee_pp: 6, ceiling_pp: 10, overflow_pp: 4, backlash_mitigation_frac: 0.1667,
        fail_tam_ma_gain: 18, projected_fail_tam_ma: 93, backlash_after_fail_pct: 41, lethal_threshold: 90, failure_is_lethal: true, lethal_chance_pct: 14.4,
        burn_life_available: true, burn_age_cost: 12, retry_chance_pct: 50, combined_chance_pct: 81.2, cap22_active: false,
        pavilion_active: true, pavilion_label: "Tĩnh Thất", pavilion_fee_lt: 80, pavilion_affordable: true, pavilion_backlash_mult: 0.5,
        protector_name: "Lâm Tố", protector_tu_vi_loss_mult: 0.7, protector_tam_ma_gain_mult: 0.7,
      },
    });
    const ovHtml = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: c, lang: "en" }));
    assert.match(ovHtml, /overview-bottleneck-panel/);
    assert.match(ovHtml, /bt-condition-checklist/);
    assert.match(ovHtml, /select-bt-pill/);
    assert.match(ovHtml, /bt-talisman-toggle/);
    assert.match(ovHtml, /preflight-bt-soft-knee/);
    assert.match(ovHtml, /bt-pavilion-row/);
    assert.match(ovHtml, /bt-protector-row/);
    assert.match(ovHtml, /bt-lethal-warning/);
    assert.match(ovHtml, /bt-burn-life-box/);
    assert.match(ovHtml, /bt-bare-attempts/);
    assert.match(ovHtml, /assets\/icons\/traits\/sword_heart\.png/);
    assert.match(ovHtml, /trait-tier-sword_heart/);
    assert.match(ovHtml, /vitals-quick-heal-row/);
    assert.match(ovHtml, /variant-root-card-loi/);
    assert.match(ovHtml, /L5\/9/);
    assert.match(ovHtml, /Unusable/);

    assert.equal(resolveCongPhapMaxLayers({ slot: "main", tech_id: "x", name: "X", elements: [], layer: 1, layers: 12 }), 12);
    const chooserRows = collectCongPhapChooserRows(c, "aux:0");
    assert.ok(chooserRows.some((r) => r.disableReason !== null));
  });

  it("3. Character Combat: inline Formation, Foreseen/Ambush presets, 4 price tiles, Talisman Pouch, Guard Inspector, Sustain/Caps/L1..L5, Benchmark & Spar", () => {
    const combatHtml = renderToStaticMarkup(createElement(CharacterCombatTab, { data: makeChar(), lang: "en" }));
    assert.match(combatHtml, /char-combat-formation-section/);
    assert.match(combatHtml, /char-combat-preset-foreseen/);
    assert.match(combatHtml, /char-combat-preset-ambush/);
    assert.match(combatHtml, /price-tile-lay-fuel/);
    assert.match(combatHtml, /price-tile-qi-reserved/);
    assert.match(combatHtml, /price-tile-strength/);
    assert.match(combatHtml, /btn-lay-when-foreseen/);
    assert.match(combatHtml, /char-talisman-pouch/);
    assert.match(combatHtml, /char-guard-inspector/);
    assert.match(combatHtml, /char-combat-sustain-section/);
    assert.match(combatHtml, /sustain-caps-row/);
    assert.match(combatHtml, /sustain-damage-layers-row/);
    assert.match(combatHtml, /btn-char-benchmark-24/);
    assert.match(combatHtml, /btn-watch-spar-typical/);
    assert.match(combatHtml, /btn-watch-spar-top/);
    assert.match(combatHtml, /checkbox-practice-prep-mode/);

    const pb: TalismanItemDto = {
      item_id: "pb1",
      template_id: "phu_bao_kim_kiem",
      name: "Kim Kiếm Phù Bảo",
      tier: 3,
      qty: 1,
      charges: 2,
      max_charges: 3,
      active: true,
      is_phu_bao: true,
      reserved: false,
      consigned: false,
      use_kind: "combat",
      guard_rule: "always",
      active_contexts: ["combat"],
      slotted: true,
    };
    const guardHtml = renderToStaticMarkup(
      createElement(CharacterGuardInspector, {
        slottedCombat: [],
        slottedPhuBao: pb,
        blindAutoArm: true,
        realmIndex: 1,
        lang: "en",
        locked: false,
        defaultOpen: true,
      }),
    );
    assert.equal(GUARD_PRESET_SPECS.length, 6);
    assert.equal(isTrivialGuardRule("always"), true);
    assert.equal(serializeGuardPredicates([{ read: "own.hp_share", op: "<=", value: 0.35 }], "AND"), "own.hp_share <= 35%");
    assert.match(guardHtml, /phu-bao-charge-pips/);
    assert.match(guardHtml, /phu-bao-realm-gap-warning/);
    assert.match(guardHtml, /phu-bao-trivial-guard-warning/);
    assert.match(guardHtml, /btn-blind-fight-auto-arm/);
    assert.match(guardHtml, /custom-guard-editor/);

    const ci = computeWilsonCi95(18, 2, 24);
    assert.ok(ci.scorePct > 70 && ci.ciHalfPct > 0);

    // Wave 27W-2: L3 damage layer cap (250) tracks bonus above base 150% crit_mult_pct (never permanently [CAP])
    const baseSustain = computeSustainTelemetry(makeChar({ stats: [mkStat("crit_mult_pct", "Crit Multiplier", 150, "pct")] }));
    const l3Base = baseSustain.layers.find((ly) => ly.layer === "L3");
    assert.equal(l3Base?.value, 0);
    assert.equal(l3Base?.cap, 250);
    assert.equal(l3Base?.capped, false);
    const highSustain = computeSustainTelemetry(makeChar({ stats: [mkStat("crit_mult_pct", "Crit Multiplier", 310, "pct")] }));
    const l3High = highSustain.layers.find((ly) => ly.layer === "L3");
    assert.equal(l3High?.value, 160);
    assert.equal(l3High?.capped, false);
    const capSustain = computeSustainTelemetry(makeChar({ stats: [mkStat("crit_mult_pct", "Crit Multiplier", 400, "pct")] }));
    assert.equal(capSustain.layers.find((ly) => ly.layer === "L3")?.capped, true);

    // Wave 27W-2: Custom Guard preserves 2nd predicate, AND/OR combinator, and operator polarity
    assert.equal(
      serializeRustGuardExpr(
        [
          { read: "own.hp_share", op: ">", value: 0.8 },
          { read: "fight.time", op: ">=", value: 12 },
        ],
        "OR",
      ),
      "own.hp_share>0.80 OR fight.time>=12",
    );
    assert.equal(
      serializeRustGuardExpr(
        [
          { read: "own.qi_share", op: "<=", value: 0.2 },
          { read: "foe.hp_share", op: "<", value: 0.35 },
        ],
        "AND",
      ),
      "own.qi_share<=0.20 AND foe.hp_share<0.35",
    );
  });

  it("4. Character Equipment: real Đạo Đồ, real Crafts, Natal badge, GearMatchPill, and empty paperdoll slots", () => {
    const c = makeChar({
      gear: [
        { slot: "weapon", item_id: "i1", item_name: "Thanh Phong Kiếm", grade: 3, controlled: true, is_natal: true, natal_seasons: 14, natal_bonus_pct: 12 },
        { slot: "ring", item_id: "i99", item_name: "Jade Ring", grade: 2, controlled: true },
      ],
    });
    const html = renderToStaticMarkup(createElement(CharacterEquipmentTab, { data: c, lang: "en" }));
    assert.match(html, /equip-daodo-open/);
    assert.match(html, /equip-daodo-unspent/);
    assert.match(html, /equip-craft-row-artifacts/);
    assert.match(html, /equip-craft-row-alchemy/);
    assert.match(html, /equip-craft-row-talismans/);
    assert.match(html, /gear-natal-badge-weapon/);
    assert.match(html, /gear-match-pill-ring/);
    assert.match(html, /empty-gear-slots-grid/);
    assert.match(html, /empty-gear-slot-armour-0/);
  });

  it("5. Character Fate: Origin, Birth Mode, Destiny Perk cards, Protagonist Edge, Tribulation buffs, Renown & meridian gradient", () => {
    const c = makeChar({
      fate: {
        origin: "Mountain Village Orphan",
        background: "Swordsmith Apprentice",
        birth_mode: "thien_dinh",
        perks: [{ id: "sword_heart", name: "Inborn Sword Heart", effects: ["+15% Sword Art damage", "+10 Dao Heart"] }],
        edge_on: true,
        gate_bonus_pp: 8,
        co_duyen_left: 2,
        co_duyen_limit: 3,
        renown: 420,
      },
      tribulation_buffs: [{ label: "Thunder-Tempered Marrow", effect: "+12% Qi Max" }],
    });
    const html = renderToStaticMarkup(createElement(CharacterFateTab, { data: c, lang: "en" }));
    assert.match(html, /Thiên Định/);
    assert.match(html, /Inborn Sword Heart/);
    assert.match(html, /Thunder-Tempered Marrow/);
    assert.match(html, /linear-gradient/);
    assert.doesNotMatch(html, /reserved for the upcoming/i);
  });

  it("6. Character Biography & Lineage Tree: Epitaph, Trajectory, Memories, Dao Lineage, 3-mode filters, 7-chapter chronicle, 5-gen edges & micro-pips", () => {
    const fallen = makeChar({
      alive: false,
      is_player: false,
      epitaph: {
        death_year: 142,
        death_cause: "Slain in Heavenly Tribulation",
        killer_id: "p9",
        killer_name: "Thiên Kiếp Lôi",
        relics_held: [{ item_id: "i1", name: "Thanh Phong Kiếm" }],
      },
      memories: [{ year: 110, season: 0, kind: "sect", text: "Won the Sect Sword Trial." }],
      dao_lineage: { name: "Thanh Vân Kiếm Mạch", renown: 120, cult_bonus_pct: 5, bt_bonus_pct: 2, blessed: true },
      biography_events: [
        { id: "ev1", year: 112, season: 1, chapter: "rise", text: "Forged Natal Blade.", divine: true, cause_ref: "ev0" },
      ],
    });
    const fallenHtml = renderToStaticMarkup(createElement(CharacterBiographyTab, { data: fallen, lang: "en", observerMode: true }));
    assert.match(fallenHtml, /character-epitaph-section/);
    assert.match(fallenHtml, /character-memories-section/);
    assert.match(fallenHtml, /bio-dao-lineage-pill/);
    assert.match(fallenHtml, /bio-lineage-filter-pills/);
    assert.match(fallenHtml, /character-bio-chronicle-section/);
    assert.match(fallenHtml, /Caused by your hand|Why\?/);
    assert.doesNotMatch(fallenHtml, /reserved for the upcoming/i);

    const living = makeChar({
      alive: true,
      is_player: false,
      trajectory: { prominence: "Rising Star", goal_label: "Form Golden Core", milestone_label: "Core Condensation", milestone_progress: 2, milestone_duration: 4 },
    });
    const livingHtml = renderToStaticMarkup(createElement(CharacterBiographyTab, { data: living, lang: "en", observerMode: true }));
    assert.match(livingHtml, /character-life-trajectory-section/);
    assert.match(livingHtml, /bio-prominence-badge/);
    assert.match(livingHtml, /btn-bio-observer-locate/);

    const graph = buildLineageGraph(fallen, "en", null);
    assert.ok(graph.nodes.some((n) => n.generation === "grand"));
    assert.ok(graph.nodes.some((n) => n.generation === "grandchild"));
    assert.ok(graph.edges.some((e) => e.fromId === "p3" && e.toId === "p2"), "Grandmaster must chain to Master");
    assert.ok(graph.edges.some((e) => e.fromId === "p4" && e.toId === "p5"), "Disciple must chain to Granddisciple");

    // Wave 27W-2: No Cartesian all-to-all fallback edges across multiple unrelated parents/children
    const ambiguous = makeChar({
      ties: [
        { target_id: "g1", target_name: "GP 1", relation: "grandfather", score: 50, pinned: false, alive: false },
        { target_id: "p_a", target_name: "Father", relation: "father", score: 70, pinned: false, alive: true },
        { target_id: "p_b", target_name: "Mother", relation: "mother", score: 70, pinned: false, alive: true },
        { target_id: "c_a", target_name: "Child A", relation: "son", score: 60, pinned: false, alive: true },
        { target_id: "c_b", target_name: "Child B", relation: "daughter", score: 60, pinned: false, alive: true },
        { target_id: "gc_1", target_name: "Grandchild 1", relation: "grandchild", score: 40, pinned: false, alive: true },
      ],
    });
    const ambGraph = buildLineageGraph(ambiguous, "en", null);
    assert.equal(ambGraph.edges.some((e) => e.fromId === "g1" && e.toId === "p_a"), false);
    assert.equal(ambGraph.edges.some((e) => e.fromId === "g1" && e.toId === "p_b"), false);
    assert.equal(ambGraph.edges.some((e) => e.fromId === "c_a" && e.toId === "gc_1"), false);
    assert.equal(ambGraph.edges.some((e) => e.fromId === "c_b" && e.toId === "gc_1"), false);

    const treeHtml = renderToStaticMarkup(
      createElement(LineageTreeCanvas, {
        nodes: graph.nodes.map((n) => ({ ...n, sectName: "Thanh Vân Tông" })),
        edges: graph.edges,
        locale: "en",
        onSelectPerson: () => undefined,
      }),
    );
    assert.match(treeHtml, /lineage-band-grand/);
    assert.match(treeHtml, /lineage-pip-p2/);
    assert.match(treeHtml, /data-sect="Thanh Vân Tông"/);
  });

  it("7. Character Interact: NPC banner, loans/flags, seasonal counter, not-here gate, [Trait: X], odds, and Natal gift guard", () => {
    assert.equal(classifyAttitudeBand(35, "en").id, "friendly");
    assert.equal(classifyAttitudeBand(-40, "en").id, "hostile");

    const npc = makeChar({
      person_id: "p20",
      name: "Lâm Đạo Hữu",
      is_player: false,
      interact: {
        met: true,
        attitude: 24,
        here: false,
        home: "Bạch Ngọc Đỉnh",
        interactions_used: 1,
        interactions_max: 2,
        season_time_used: 0.25,
        focus_yield_pct: 75,
        open_loans: [{ amount: 150, seasons_left: 0, status: "overdue" }],
        flags: ["spared_by"],
      },
    });
    const html = renderToStaticMarkup(
      createElement(CharacterInteractTab, { data: npc, lang: "en", onOpenBiography: () => undefined }),
    );
    assert.match(html, /interact-who-banner/);
    assert.match(html, /interact-npc-traits-strip/);
    assert.match(html, /interact-recent-history-card/);
    assert.match(html, /interact-season-counter/);
    assert.match(html, /interact-focus-yield/);
    assert.match(html, /interact-loan-overdue/);
    assert.match(html, /interact-remembered-flags/);
    assert.match(html, /interact-not-here-gate/);
    assert.match(html, /\[Trait: Clan Heir\]/);

    const charmVerb = NPC_INTERACTION_CATALOG.find((v) => v.id === "charm")!;
    const evalRes = evaluateInteractVerb(charmVerb, npc, makeChar(), 24, true, true, 0, 2, false, "en");
    assert.equal(evalRes.sourceTraitName, "Comely");
    assert.equal(evalRes.locked, true);

    const natalItem: ItemCardDto = {
      id: "i_n",
      name: "Bản Mệnh Kiếm",
      kind: "artifact",
      template_id: "sword_natal",
      element: "kim",
      grade: 3,
      rarity: 4,
      qty: 1,
      value_lt: 500,
      equipped: false,
      equipped_slot: null,
      bound: false,
      controlled: true,
      overflow: false,
      set_id: null,
      stat_labels: [],
      reserved: false,
      consigned: false,
      is_natal: true,
      is_phu_bao: false,
      is_non_fungible: true,
      fence_eligible: false,
      consign_eligible: false,
      lost: false,
      planted: false,
      is_bt: false,
      is_combat_pill: false,
    };
    assert.equal(isItemNatal(natalItem), true);
  });

  it("8. BuildPreflightStrip: stat tile override, strikethrough, C¹ Soft-Knee, Cost/Gate, Dead Healing %, positive matches & +N more", () => {
    const pf = makePreflight();
    const badges = buildPreflightBadgeItems(pf, "en", { healingPct: 28 });
    const stripped = badges.find((b) => b.id === "stripped-fire_palm");
    assert.equal(stripped?.strikethrough, true);
    const deadHeal = badges.find((b) => b.id === "dead-healing");
    assert.ok(deadHeal?.label.includes("+28%"));
    assert.ok(badges.some((b) => b.id === "scoped-match-0" && b.tone === "ok"));

    const overrides = extractStatOverridesFromPreflight(pf);
    const blockOv = overrides.get("block");
    assert.ok(blockOv !== undefined);
    const pres = resolveStatTileOverride(blockOv!, "24", "Block", "en");
    assert.equal(pres.valueText, "24 → 0");

    const softKnee = computeBreakthroughSoftKnee(14.0);
    assert.ok(softKnee.overflowPp > 0 && softKnee.backlashMitigationFrac > 0);

    const stripHtml = renderToStaticMarkup(
      createElement(BuildPreflightStrip, {
        items: badges,
        lang: "en",
        maxVisible: 2,
        costGate: { costLt: 120, seasons: 2, realmGate: "Foundation", gateOk: true, ready: true },
        breakthroughExtras: softKnee,
      }),
    );
    assert.match(stripHtml, /data-strikethrough="true"/);
    assert.match(stripHtml, /preflight-cost-gate-row/);
    assert.match(stripHtml, /preflight-bt-soft-knee/);
    assert.match(stripHtml, /preflight-overflow-toggle/);

    const skHtml = renderToStaticMarkup(createElement(BreakthroughSoftKneeBadge, { extras: softKnee, lang: "en" }));
    assert.match(skHtml, /C¹ Soft-Knee/);
    const cgHtml = renderToStaticMarkup(createElement(PreflightCostGateRow, { config: { costLt: 50, ready: false }, lang: "en" }));
    assert.match(cgHtml, /50 LT/);
  });

  it("9. Hygiene: all Lane 2 files <= 550 LOC, 0 raw hex/rgb/hsl, 0 raw checkmarks, 0 as any", () => {
    const charDir = path.resolve(import.meta.dirname, "../src/ui/windows/character");
    const files = [
      ...fs.readdirSync(charDir).filter((f) => (f.endsWith(".ts") || f.endsWith(".tsx")) && f !== "character_helpers.ts").map((f) => path.join(charDir, f)),
      path.resolve(import.meta.dirname, "../src/ui/components/BuildPreflightStrip.tsx"),
      path.resolve(import.meta.dirname, "../src/ui/widgets/LineageTreeCanvas.tsx"),
    ];
    for (const file of files) {
      const src = fs.readFileSync(file, "utf8");
      const codeOnly = src.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      const lines = src.split("\n").length;
      assert.ok(lines <= 550, `${path.basename(file)} is ${lines} LOC (> 550)`);
      assert.ok(!src.includes("\r"), `${path.basename(file)} has CR bytes`);
      assert.ok(!/\bas\s+any\b/.test(codeOnly), `${path.basename(file)} has as any`);
      assert.ok(!src.includes("✓"), `${path.basename(file)} has raw checkmark`);
      assert.ok(!/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), `${path.basename(file)} has raw hex`);
      assert.ok(!/\b(?:rgb|hsl)\(/.test(codeOnly), `${path.basename(file)} has raw rgb/hsl`);
    }
  });
});
