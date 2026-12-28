/**
 * Wave 15 Stage S2c (`U14`) — v1->v2 Frontend UI Contract Migration:
 * Fight Log Attribution/Folding, 2-Tab Autopsy, Auto-Pace, War Room Secrecy & Formation Board.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `unit/ui/ui_fight_log_test.gd`
 * - `unit/ui/ui_fight_playback_test.gd`
 * - `unit/ui/ui_fight_autopsy_and_war_room_test.gd`
 * - `unit/combat/combat_feel_and_autopsy_test.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type {
  FightPlaybackView,
  FormationBoardView,
  LogRowDto,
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
  CombatRowTracker,
  isCompanionHitRow,
  isCritRow,
  isPhuBaoHitRow,
  isRealKoRow,
  isRefusedDeathRow,
  parseWardRaiseTag,
  postMitigationDamage,
} = await import("../src/audio/combat_row_state.js");
const {
  COMBAT_JIAN_ICON,
  KEYFRET_STRIP_URL,
  SEAL_JADE_URL,
  SEAL_VERMILION_URL,
  SYM_ATK_ICON,
  SYM_CRIT_ICON,
  SYM_DEF_ICON,
  SYM_DODGE_ICON,
  SYM_FORMATION_ICON,
  SYM_WARD_ICON,
  WARD_DEFAULT_ICON,
  artIconUrl,
  buildMiniFormationPreview,
  buildVerdictSummary,
  computeFighterTraySummary,
  elementIconUrl,
  prettySlug,
  realmIconUrl,
  realmLabel,
} = await import("../src/ui/windows/fight/fight_dashboard_data.js");
const {
  formatVerdictCopy,
  localizedEndingVerb,
  localizedRealmLabel,
} = await import("../src/ui/windows/fight/fight_l10n.js");
const {
  isSideAPlayer,
  nextPracticeSeed,
} = await import("../src/ui/windows/fight/fight_playback_helpers.js");
const {
  computeAutoPaceMult,
  computeEffectivePlaybackSpeed,
} = await import("../src/ui/windows/fight/use_fight_playback.js");
const {
  CONDITIONS,
  GUARD_MODES,
  LAY_MODES,
  PRESETS,
  buildFeedArrowPath,
  polarityColor,
  polarityGlyph,
  resolveTalismanUseKind,
  slotCoord,
} = await import("../src/ui/windows/fight/formation_board_helpers.js");
const {
  ADVISOR_PREP_PRESETS,
  buildApplyAdvisorPrepPresetCommand,
  buildSetCombatBeltPillCommand,
  createFightWireError,
  filterCombatBeltPills,
  formatFightError,
} = await import("../src/ui/windows/fight/formation_prep_helpers.js");
const {
  buildSetFightPrepCommand,
  hydratePrepTalismanId,
} = await import("../src/ui/windows/fight/formation_prep_logic.js");

function makeRow(overrides: Partial<LogRowDto> & { readonly kind: string }): LogRowDto {
  return {
    index: 0,
    t_ms: 1000,
    side: "A",
    other: "B",
    hit_kind: "normal",
    name: "",
    values: [],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makePlayback(rows: readonly LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "fight_u14_1",
    seed: "42",
    win_code: "A",
    ending: 0,
    duration_ms: 12_000,
    side_a: {
      side: "A",
      person_id: "p_player",
      name: "Lâm Phong",
      realm_index: 2,
      portrait_path: null,
      element: "fire",
      hp_max: 1000,
      qi_max: 600,
      hp_end: 620,
      qi_end: 180,
      dealt: 0,
      healed: 0,
      ward_paid: 45,
      down: false,
      fled: false,
    },
    side_b: {
      side: "B",
      person_id: "p_foe",
      name: "Hắc Sát",
      realm_index: 2,
      portrait_path: null,
      element: "metal",
      hp_max: 1000,
      qi_max: 500,
      hp_end: 0,
      qi_end: 40,
      dealt: 0,
      healed: 0,
      ward_paid: 10,
      down: true,
      fled: false,
    },
    log_rows: [...rows],
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
    ...overrides,
  };
}

describe("U14 Combat row state, ward priority, death refusal & scrub-vs-play parity", () => {
  it("distinguishes crit/companion/phu_bao hits, real KO vs death refusal, postMitigationDamage & ward tags", () => {
    assert.equal(isCritRow(makeRow({ kind: "hit", values: [100, 80, 920, 500, 1000, 560, 1] })), true);
    assert.equal(isCritRow(makeRow({ kind: "hit", values: [100, 80, 920, 500, 1000, 560, 0] })), false);
    assert.equal(isCompanionHitRow(makeRow({ kind: "hit", hit_kind: "companion" })), true);
    assert.equal(isPhuBaoHitRow(makeRow({ kind: "hit", hit_kind: "phu_bao" })), true);

    assert.equal(isRealKoRow(makeRow({ kind: "cull" })), true);
    assert.equal(isRealKoRow(makeRow({ kind: "down", name: "down" })), true);
    assert.equal(isRealKoRow(makeRow({ kind: "down", name: "refused" })), false);
    assert.equal(isRealKoRow(makeRow({ kind: "down", name: "window" })), false);
    assert.equal(isRefusedDeathRow(makeRow({ kind: "down", name: "refused" })), true);
    assert.equal(isRefusedDeathRow(makeRow({ kind: "down", name: "window" })), true);
    assert.equal(isRefusedDeathRow(makeRow({ kind: "down", name: "down" })), false);

    assert.equal(postMitigationDamage(makeRow({ kind: "hit", values: [120, 85] })), 85);
    assert.equal(postMitigationDamage(makeRow({ kind: "tick", values: [40, 30] })), 30);
    assert.equal(postMitigationDamage(makeRow({ kind: "reflect", values: [50, 42] })), 42);
    assert.equal(postMitigationDamage(makeRow({ kind: "return", values: [60, 48] })), 48);
    assert.equal(postMitigationDamage(makeRow({ kind: "soul", values: [77, 10] })), 77);
    assert.equal(postMitigationDamage(makeRow({ kind: "fatigue", values: [33, 400] })), 33);
    assert.equal(postMitigationDamage(makeRow({ kind: "pulse", values: [900, 500] })), 0);
    assert.equal(postMitigationDamage(makeRow({ kind: "hit", values: [10, Number.NaN] })), 0);

    assert.equal(parseWardRaiseTag("ward_raise:golden_bell"), "golden_bell");
    assert.equal(parseWardRaiseTag("ward_raise:standing:0"), "");
    assert.equal(parseWardRaiseTag("ward_raise:sh:1"), "");
    assert.equal(parseWardRaiseTag("other_effect"), "");
  });

  it("drains multi-bar wards in ascending bar_id then tal order, expires timed wards, and matches scrub parity", () => {
    const tracker = new CombatRowTracker();
    const rows: LogRowDto[] = [
      makeRow({ index: 0, t_ms: 500, kind: "effect", side: "A", name: "ward_raise:standing:0", values: [60, -1, 0, 60, 1] }),
      makeRow({ index: 1, t_ms: 600, kind: "tal_ward", side: "A", name: "kim_cuong", values: [100, 2500] }),
      // Replacement of same tal_ward id must NOT stack (remains 90, not 190).
      makeRow({ index: 2, t_ms: 700, kind: "tal_ward", side: "A", name: "kim_cuong", values: [90, 2500] }),
      // Hit soaks 70 HP -> drains standing:0 (60) first, then 10 from tal:kim_cuong -> 80 left.
      makeRow({ index: 3, t_ms: 1000, kind: "hit", side: "B", other: "A", name: "slash", values: [100, 30, 970, 600, 1000, 480, 0, 70, 0, 0] }),
      // Drain ward hit (`values[9] = 20`) emits absorb without mutating shield HP.
      makeRow({ index: 4, t_ms: 1200, kind: "hit", side: "B", other: "A", name: "drain_poke", values: [40, 20, 950, 580, 1000, 460, 0, 0, 0, 20] }),
      // At t=3000ms, tal:kim_cuong (`untilMs=2500`) has expired.
      makeRow({ index: 5, t_ms: 3000, kind: "pulse", side: "A", other: null, values: [950, 580] }),
      // Reflect & soul rows update target HP/Qi cleanly.
      makeRow({ index: 6, t_ms: 3500, kind: "reflect", side: "A", other: "B", values: [50, 45, 955, 460] }),
      makeRow({ index: 7, t_ms: 3500, kind: "soul", side: "A", other: "B", name: "soul_lance", values: [110, 0, 845, 450] }),
      makeRow({ index: 8, t_ms: 4000, kind: "qi_tick", side: "A", other: "B", values: [25, 845, 425] }),
      makeRow({ index: 9, t_ms: 5000, kind: "fatigue", side: "B", other: null, values: [40, 805, 40] }),
    ];
    const pb = makePlayback(rows);

    tracker.replayToTime(pb, 1100);
    assert.equal(tracker.getSide("A").wardLeft, 80);
    assert.equal(tracker.getSide("A").hp, 970);

    // Drain-ward hit leaves shield HP intact at 80 and emits "absorb".
    const drainRes = tracker.consumeHitWard("A", rows[4]!);
    assert.equal(drainRes.event, "absorb");
    assert.equal(drainRes.drained, 20);
    assert.equal(tracker.getSide("A").wardLeft, 80);

    // Scrubbing forward to 5000 then back to 1100 yields identical state (scrub-vs-play parity).
    tracker.replayToTime(pb, 5000);
    assert.equal(tracker.getSide("A").wardLeft, 0, "timed tal_ward expired by t=3000ms");
    assert.equal(tracker.getSide("B").hp, 805, "fatigue row reduced Side B HP");
    assert.equal(tracker.getSide("B").qi, 425, "qi_tick reduced Side B Qi");

    tracker.replayToTime(pb, 1100);
    assert.equal(tracker.getSide("A").wardLeft, 80);
    assert.equal(tracker.getSide("A").hp, 970);
    assert.equal(tracker.getSide("B").hp, 1000);

    // Heal >= 6% max HP threshold & climax <= 25% HP fires strictly once.
    tracker.reset(pb);
    assert.equal(tracker.applyPulseAndCheckHeal("A", makeRow({ kind: "pulse", values: [900, 500] })), false);
    assert.equal(tracker.applyPulseAndCheckHeal("A", makeRow({ kind: "pulse", values: [970, 500] })), true);
    tracker.updateHpQi(makeRow({ kind: "pulse", side: "A", values: [200, 100] }));
    assert.equal(tracker.checkClimaxOnce(), true);
    assert.equal(tracker.checkClimaxOnce(), false, "climax triggers only once per fight");
  });
});

describe("U14 Fight trays, Verdict/Autopsy, L10n & Auto-Pace contracts", () => {
  it("humanizes slugs, verifies fight icons on disk, and computes live trays without leaking future rows", () => {
    assert.equal(prettySlug(""), "Unknown");
    assert.equal(prettySlug("hoa_cau-thuat"), "Hoa Cau Thuat");
    assert.equal(prettySlug("trigger_on_crit"), "Trigger On Crit");
    // Preserve localized Vietnamese diacritics & CJK without ASCII `\b\w` mid-word uppercasing.
    assert.equal(prettySlug("Phù Bảo"), "Phù Bảo");
    assert.equal(prettySlug("Thần Thức"), "Thần Thức");
    assert.equal(prettySlug("Kiệt Sức"), "Kiệt Sức");
    assert.equal(prettySlug("phù_bảo"), "Phù Bảo");
    assert.equal(prettySlug("神识"), "神识");

    for (const url of [
      COMBAT_JIAN_ICON,
      SEAL_VERMILION_URL,
      SEAL_JADE_URL,
      KEYFRET_STRIP_URL,
      SYM_FORMATION_ICON,
      SYM_ATK_ICON,
      SYM_DEF_ICON,
      SYM_DODGE_ICON,
      SYM_CRIT_ICON,
      SYM_WARD_ICON,
      WARD_DEFAULT_ICON,
      elementIconUrl("fire"),
      elementIconUrl("thunder"),
      realmIconUrl(0),
      realmIconUrl(4),
      artIconUrl("nonexistent_art_xyz"),
    ]) {
      assertAssetExists(url);
    }
    assert.equal(artIconUrl("nonexistent_art_xyz"), SYM_FORMATION_ICON);
    assert.equal(realmLabel(2, "vi"), "Kết Đan");
    assert.equal(localizedRealmLabel(4, "zh_CN"), "化神");
    assert.equal(localizedEndingVerb(2, "en"), "Flight");
    assert.equal(localizedEndingVerb(2, "vi"), "Độn tẩu");

    const rows: LogRowDto[] = [
      makeRow({ index: 0, t_ms: 1000, kind: "tal_ward", side: "A", name: "golden_bell", values: [180, 5000] }),
      makeRow({ index: 1, t_ms: 1500, kind: "hit", side: "A", other: "B", name: "fire_lance", values: [200, 160, 840, 480, 1000, 520, 1] }),
      makeRow({ index: 2, t_ms: 2000, kind: "reflect", side: "B", other: "A", name: "thorn_ward", values: [50, 40, 960, 520] }),
      makeRow({ index: 3, t_ms: 2200, kind: "effect", side: "A", name: "combat_belt:hoi_khi_dan", values: [1] }),
      makeRow({ index: 4, t_ms: 2400, kind: "status", side: "B", other: "A", name: "bleed", values: [2] }),
      makeRow({ index: 5, t_ms: 2600, kind: "evade", side: "A", other: "B", values: [] }),
      makeRow({ index: 6, t_ms: 9000, kind: "hit", side: "A", other: "B", name: "late_finisher", values: [500, 400, 440, 400, 960, 300, 0] }),
    ];
    const pb = makePlayback(rows);
    const mid = computeFighterTraySummary(pb, "A", 3000, 0.96, 0.85);
    assert.equal(mid.dealtToDate, 160, "future row at 9000ms excluded at t=3000ms");
    assert.equal(mid.takenToDate, 40, "reflect row from B to A credited as taken by A");
    assert.equal(mid.wardStat, 0, "tal_ward shield HP must NOT be counted as ward Qi spend");
    assert.equal(mid.critPct, 100);
    assert.equal(mid.evadePct, 100);
    assert.equal(mid.wards.length, 1);
    assert.equal(mid.items.length, 1);
    assert.equal(mid.debuffs.length, 1);
    assertAssetExists(mid.wards[0]!.iconUrl);
    assertAssetExists(mid.debuffs[0]!.iconUrl);
  });

  it("synthesizes localized Verdict summaries, Mini Formation previews, player side checks & Auto-Pace easing", () => {
    const emptyVerdict = buildVerdictSummary(null, true, "en");
    assert.equal(emptyVerdict.draw, true);

    const rows: LogRowDto[] = [
      makeRow({ index: 0, t_ms: 1000, kind: "art", side: "B", other: "A", name: "blood_saber", values: [30, 1000, 470] }),
      makeRow({ index: 1, t_ms: 1200, kind: "hit", side: "B", other: "A", hit_kind: "companion", name: "blood_saber", values: [260, 220, 780, 0, 1000, 470, 0] }),
      makeRow({ index: 2, t_ms: 3000, kind: "hit", side: "A", other: "B", name: "sword_flash", values: [400, 350, 650, 400, 780, 10, 1] }),
      makeRow({ index: 3, t_ms: 9500, kind: "cull", side: "A", other: "B", name: "cull", values: [] }),
    ];
    const pb = makePlayback(rows, { duration_ms: 9500 });
    const verdictEn = buildVerdictSummary(pb, true, "en");
    assert.equal(verdictEn.won, true);
    assert.ok(verdictEn.headline.includes("Knockout at 9.5 s"));
    assert.ok(verdictEn.bulletOne.includes("Companion"));
    assert.ok(verdictEn.qiExhaustLabel.includes("1.2 s"));
    assert.ok(verdictEn.turningPoint.includes("1.2 s"));
    assert.equal(verdictEn.wardQiSpent, 45);

    const verdictVi = buildVerdictSummary(pb, true, "vi");
    assert.ok(verdictVi.headline.includes("Hạ gục"));

    // v1 combat_feel_and_autopsy_test.gd: Side B self-fatigue MUST NOT be credited as damage taken by Side A,
    // and Vietnamese incoming channels ("Phù Bảo", "Thần Thức") MUST preserve diacritics cleanly in bulletOne.
    const pbFatigueB = makePlayback([
      makeRow({ index: 0, t_ms: 1000, kind: "fatigue", side: "B", other: null, name: "fatigue", values: [120, 880, 10] }),
      makeRow({ index: 1, t_ms: 2000, kind: "hit", side: "A", other: "B", name: "fire_lance", values: [200, 180, 700, 10, 1000, 500, 0] }),
    ]);
    const verdictFatigueB = buildVerdictSummary(pbFatigueB, true, "en");
    assert.ok(verdictFatigueB.bulletThree.includes("0 taken") || !verdictFatigueB.bulletThree.includes("120"), `Side B self-fatigue not credited to Side A taken: ${verdictFatigueB.bulletThree}`);
    const pbFatigueA = makePlayback([
      makeRow({ index: 0, t_ms: 1000, kind: "fatigue", side: "A", other: null, name: "fatigue", values: [95, 905, 5] }),
    ]);
    const verdictFatigueA = buildVerdictSummary(pbFatigueA, true, "en");
    assert.ok(verdictFatigueA.bulletThree.includes("95"), `Side A self-fatigue credited as Side A taken: ${verdictFatigueA.bulletThree}`);
    assert.ok(verdictFatigueA.bulletOne.includes("Fatigue"), `Side A fatigue channel labeled Fatigue: ${verdictFatigueA.bulletOne}`);

    const pbPhuBao = makePlayback([
      makeRow({ index: 0, t_ms: 1000, kind: "hit", side: "B", other: "A", hit_kind: "phu_bao", name: "co_kiem_phu", values: [200, 180, 820, 400, 1000, 400, 0] }),
    ]);
    const verdictPbVi = buildVerdictSummary(pbPhuBao, true, "vi");
    assert.ok(verdictPbVi.bulletOne.includes("Phù Bảo"), `Preserves Phù Bảo diacritics: ${verdictPbVi.bulletOne}`);
    assert.equal(verdictPbVi.bulletOne.includes("Phù BảO"), false);
    const pbSoul = makePlayback([
      makeRow({ index: 0, t_ms: 1000, kind: "soul", side: "B", other: "A", name: "soul_spike", values: [150, 0, 850, 400] }),
    ]);
    const verdictSoulVi = buildVerdictSummary(pbSoul, true, "vi");
    assert.ok(verdictSoulVi.bulletOne.includes("Thần Thức"), `Preserves Thần Thức diacritics: ${verdictSoulVi.bulletOne}`);
    assert.equal(verdictSoulVi.bulletOne.includes("ThầN ThứC"), false);
    const copyZh = formatVerdictCopy({
      lang: "zh_CN",
      ending: 2,
      durSec: 6.4,
      won: false,
      draw: false,
      playerName: "林风",
      foeName: "黑煞",
      kindShare: 80,
      topKindLabel: "神识",
      topArtLabel: "摄魂刺",
      artShare: 75,
      dealtFinal: 300,
      takenFinal: 500,
      firstQiDryMs: null,
      qiEnd: 0,
      qiMax: 500,
      firstHeavyMs: null,
    });
    assert.ok(copyZh.headline.includes("遁走"));
    assert.ok(copyZh.qiExhaustLabel.includes("耗尽"));

    const board: FormationBoardView = {
      person_id: "p_player",
      preset_slot: "default",
      active_diagram_id: "tam_tai",
      lay_mode: "auto",
      stone_fuel_cost: 120,
      qi_reserve_share: 0.25,
      offense_talisman: null,
      defense_talisman: null,
      diagrams: [{ id: "tam_tai", name: "Tam Tài Trận", grade: 2, realm_min: 1, skill_min: 1, unlocked: true, slot_count: 2 }],
      slots: [
        { slot_index: 0, polarity: "plus", art_id: "sword_flash", art_name: "Kiếm Quang", condition: "", feeds_to: [1] },
        { slot_index: 1, polarity: "minus", art_id: null, art_name: null, condition: "", feeds_to: [] },
      ],
      art_pool: [],
      armed_belt_pills: [],
      si_available_tags: [],
      prep_choices: [],
    };
    const miniA = buildMiniFormationPreview(board, pb, "A", "en");
    assert.equal(miniA.observedOnly, false);
    assert.equal(miniA.fillPct, 50);
    assert.ok(miniA.badgeText.includes("Nodes 1/2"));
    const miniB = buildMiniFormationPreview(board, pb, "B", "en");
    assert.equal(miniB.observedOnly, true);
    assert.equal(miniB.nodes.length, 1);

    assert.equal(isSideAPlayer(pb, "p_player", false), true);
    assert.equal(isSideAPlayer(pb, "p_foe", false), false);
    const s1 = nextPracticeSeed();
    const s2 = nextPracticeSeed();
    assert.ok(s1.length > 0 && s2.length > 0 && s1 !== s2);

    // Auto-Pace: off/null -> 1.0, peak (crit/cull/down) -> 0.55, regular action -> 0.9, quiet interval -> 1.45.
    assert.equal(computeAutoPaceMult(pb, 5000, false), 1.0);
    assert.equal(computeAutoPaceMult(null, 5000, true), 1.0);
    assert.equal(computeAutoPaceMult(pb, 3100, true), 0.55, "eases to 0.55 near crit hit at 3000ms");
    assert.equal(computeAutoPaceMult(pb, 9400, true), 0.55, "eases to 0.55 near cull KO at 9500ms");
    assert.equal(computeAutoPaceMult(pb, 1100, true), 0.9, "regular action beat runs at 0.9");
    assert.equal(computeAutoPaceMult(pb, 6000, true), 1.45, "quiet interval cruises at 1.45");

    assert.equal(computeEffectivePlaybackSpeed(false, 2, 1.45), 1);
    assert.equal(computeEffectivePlaybackSpeed(true, 2, 0.55), 1.1);
    assert.equal(computeEffectivePlaybackSpeed(true, 0, 1.0), 1);
  });
});

describe("U14 Formation Board geometry, prep commands & TSX structural contracts", () => {
  it("computes bounded SVG slot coords, mutual offset feed paths, polarity glyphs & talisman use-kinds", () => {
    assert.deepEqual(PRESETS, ["default", "foreseen", "ambush"]);
    assert.equal(LAY_MODES.length, 6);
    assert.equal(GUARD_MODES.length, 13);
    assert.equal(CONDITIONS.length, 8);
    assert.deepEqual(ADVISOR_PREP_PRESETS, ["default", "foreseen", "ambush"]);

    assert.deepEqual(slotCoord(0, 1), { x: 260, y: 185 });
    for (let i = 0; i < 6; i += 1) {
      const p = slotCoord(i, 6);
      assert.ok(p.x > 20 && p.x < 500 && p.y > 20 && p.y < 350, `slot ${i} out of viewBox: ${p.x},${p.y}`);
    }

    const p0 = slotCoord(0, 4);
    const p1 = slotCoord(1, 4);
    const singlePath = buildFeedArrowPath(p0, p1, false);
    const mutualAB = buildFeedArrowPath(p0, p1, true);
    const mutualBA = buildFeedArrowPath(p1, p0, true);
    assert.ok(singlePath.startsWith("M ") && singlePath.includes(" Q "));
    assert.notEqual(mutualAB, mutualBA, "mutual feed arrows offset on opposite curves");

    assert.equal(polarityGlyph("plus"), "+");
    assert.equal(polarityGlyph("minus"), "−");
    assert.equal(polarityGlyph("other"), "?");
    assert.ok(polarityColor("plus").startsWith("var(--ttd-"));
    assert.ok(polarityColor("minus").startsWith("var(--ttd-"));

    const tal: TalismanItemDto = {
      item_id: "tal_1",
      name: "Cuồng Bạo Phù",
      template_id: "cuong_bao_phu",
      is_phu_bao: false,
      tier: 1,
      charges: 2,
      max_charges: 2,
      qty: 1,
      use_kind: "",
      slotted: false,
      slot_index: null,
      guard_rule: "auto",
      active: false,
      active_contexts: [],
      reserved: false,
      consigned: false,
    };
    const useMap = new Map([["cuong_bao_phu", "prep_offense"]]);
    assert.equal(resolveTalismanUseKind(tal, useMap), "prep_offense");
    assert.equal(resolveTalismanUseKind({ ...tal, use_kind: "prep_defense" }, useMap), "prep_defense");

    assert.equal(hydratePrepTalismanId("cuong_bao_phu", [tal]), "tal_1");
    assert.equal(hydratePrepTalismanId("tal_1", [tal]), "tal_1");
    assert.equal(hydratePrepTalismanId("missing", [tal]), "");
    assert.deepEqual(buildSetFightPrepCommand("foreseen", "", null), {
      kind: "set_fight_prep",
      preset_slot: "foreseen",
      offense_talisman: "",
      defense_talisman: null,
    });
    assert.deepEqual(buildSetCombatBeltPillCommand(" pill_9 "), {
      kind: "world_misc_op",
      op: "set_combat_belt_pill",
      target_id: "pill_9",
      aux_id: null,
      flag: null,
    });
    assert.equal(buildApplyAdvisorPrepPresetCommand("").target_id, "foreseen");
    assert.equal(
      filterCombatBeltPills([
        { id: "p1", name: "Ok", kind: "pill", qty: 1, reserved: false, consigned: false, lost: false, is_combat_pill: true },
        { id: "p_non", name: "Cult", kind: "pill", qty: 1, reserved: false, consigned: false, lost: false, is_combat_pill: false },
        { id: "p2", name: "Res", kind: "pill", qty: 1, reserved: true, consigned: false, lost: false, is_combat_pill: true },
        { id: "p3", name: "Lost", kind: "pill", qty: 1, reserved: false, consigned: false, lost: true, is_combat_pill: true },
        { id: "m1", name: "Ore", kind: "material", qty: 2, reserved: false, consigned: false, lost: false, is_combat_pill: false },
      ]).length,
      1,
    );
    const wireErr = createFightWireError("Raw boom", "locked");
    assert.equal(wireErr.errorCode, "locked");
    assert.ok(formatFightError(wireErr, "en").length > 0);
  });

  it("enforces FightLogDrawer pulse exclusion, 2-tab AutopsyPanel, and zero banned OS emojis", () => {
    const logSrc = readWin("fight", "FightLogDrawer.tsx");
    assert.ok(logSrc.includes('filter((r) => r.kind !== "pulse")'), "FightLogDrawer excludes pulse rows");
    assert.ok(logSrc.includes("postMitigationDamage(r)"));
    assert.ok(logSrc.includes("onSeekMs(r.t_ms)"));
    assert.ok(logSrc.includes("HitBreakdownPanel"));

    const autopsySrc = readWin("fight", "AutopsyPanel.tsx");
    assert.ok(autopsySrc.includes('data-testid="btn-autopsy-tab-verdict"'));
    assert.ok(autopsySrc.includes('data-testid="btn-autopsy-tab-details"'));
    assert.ok(autopsySrc.includes("verdict.won && !verdict.draw ? SEAL_JADE_URL : SEAL_VERMILION_URL"));
    assert.ok(autopsySrc.includes("playback.missed_casts"));

    const boardSrc = readWin("fight", "FormationBoard.tsx");
    const canvasSrc = readWin("fight", "FormationCanvasSvg.tsx");
    assert.ok(canvasSrc.includes("const isMutual = targetSlot.feeds_to.includes(slot.slot_index);"));
    assert.ok(boardSrc.includes("setOffensePrep(\"\");") && boardSrc.includes("setDefensePrep(\"\");"));

    const bannedEmojiRe = /[\u{2694}\u{1F6E1}\u{1F525}\u{1F480}\u{2B50}\u{1F4B0}\u{26A1}\u{2764}]/u;
    for (const file of ["FightLogDrawer.tsx", "AutopsyPanel.tsx", "FormationBoard.tsx"]) {
      assert.equal(bannedEmojiRe.test(readWin("fight", file)), false, `${file} must contain zero banned OS emojis`);
    }
  });
});
