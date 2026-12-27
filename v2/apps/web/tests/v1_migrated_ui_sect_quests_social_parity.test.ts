/**
 * Wave 15 Stage S2c (`U17`) — v1->v2 Frontend UI Contract Test Migration:
 * Domain Windows Parity: Sect, Quests, News, Relationships & Event/Mercy Contracts.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `unit/ui/ui_domain_windows_parity_test.gd`
 * - `unit/ui/ui_sect_window_test.gd`
 * - `unit/ui/ui_world_sect_and_social_test.gd`
 * - `unit/ui/ui_quests_news_event_test.gd`
 * - `unit/ui/ui_relationships_window_test.gd`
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
const WEB_ROOT = path.resolve(HERE, "..");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");
const OVERLAY_DIR = path.join(WEB_ROOT, "src/ui/overlays");

const {
  DEFAULT_CONG_PHAP_TIER_VALUES,
  DEFAULT_PAVILION_CONTRIB_BY_TIER,
  DEFAULT_PAVILION_STANDING_BY_RANK,
  GREAT_SECTS_CATALOG,
  canonicalSectLadderRank,
  computePavilionManualQuote,
  evaluatePavilionManualEligibility,
  formatSectAlignment,
  formatSectRank,
  isSectDiplomacyRank,
  isSectGreatProjectLeaderRank,
  isSectHeadRank,
  isSectLeadRank,
  isSectRallyBannerRank,
  isStrictElderRank,
  normalizeSectRankId,
  resolveSectVisualMeta,
} = await import("../src/ui/windows/sect/sect_helpers.js");

const {
  canAdoptTieDisciple,
  canInteractWithTieTarget,
  canMutateTieVerbs,
  clampTieFavour,
} = await import("../src/ui/windows/relationships/tie_logic.js");

const {
  NEWS_CATEGORIES,
  formatNewsEntityFallbackLabel,
  resolveNewsCategoryIcon,
  resolveSeasonIcon,
} = await import("../src/ui/windows/news/news_helpers.js");

const {
  inferEventBannerId,
  isPendingModalPayload,
  mercyOptionHint,
  mercyOptionLabel,
  parseHintChips,
  resolveWireChoiceId,
} = await import("../src/ui/overlays/event_modal_helpers.js");

function assetDiskPath(url: string): string {
  return path.join(REPO_ROOT, url.replace(/^\//, ""));
}

function makeTie(overrides: Record<string, unknown> = {}) {
  return {
    tie_id: "t1",
    target_id: "p_npc",
    target_name: "Nam Cung Uyển",
    target_realm_index: 2,
    category: "friend",
    pinned: false,
    label: "friend",
    affinity: 55,
    feud_score: 0,
    debt_lt: 0,
    debt_strength: 30,
    alive: true,
    co_residing: false,
    colocated: true,
    target_age: 22,
    is_disciple: false,
    target_sect_id: null,
    has_conflicting_pin: false,
    ...overrides,
  };
}

describe("U17 — Sect rank ladder, Pavilion gates, diplomacy authority & Great Sects contracts", () => {
  it("normalizes canonical/localized EN/VI/ZH sect ranks and enforces exact authority predicates", () => {
    assert.equal(normalizeSectRankId("Tông Chủ"), "tong_chu");
    assert.equal(normalizeSectRankId("Sect Head"), "tong_chu");
    assert.equal(normalizeSectRankId("宗主"), "tong_chu");
    assert.equal(normalizeSectRankId("Thái Thượng Trưởng Lão"), "thai_thuong");
    assert.equal(normalizeSectRankId("Khách Khanh"), "khach_khanh");
    assert.equal(normalizeSectRankId("Chân Truyền"), "chan_truyen");
    assert.equal(normalizeSectRankId("none"), "");

    // Canonical ladder collapsing for diplomacy & rally banner.
    assert.equal(canonicalSectLadderRank("thai_thuong"), "truong_lao");
    assert.equal(canonicalSectLadderRank("retired_head"), "truong_lao");
    assert.equal(canonicalSectLadderRank("khach_khanh"), "truong_lao");
    assert.equal(canonicalSectLadderRank("chan_truyen"), "noi_mon");
    assert.equal(canonicalSectLadderRank("chap_su"), "noi_mon");
    assert.equal(canonicalSectLadderRank("tap_dich"), "ngoai_mon");

    // Distinct authority predicates match Rust handlers.
    assert.equal(isSectHeadRank("tong_chu"), true);
    assert.equal(isSectHeadRank("pho_tong_chu"), false);
    assert.equal(isStrictElderRank("truong_lao"), true);
    assert.equal(isStrictElderRank("thai_thuong"), false);
    assert.equal(isStrictElderRank("khach_khanh"), false);
    assert.equal(isSectLeadRank("retired_head"), true);
    assert.equal(isSectLeadRank("khach_khanh"), false);
    assert.equal(isSectGreatProjectLeaderRank("pho_tong_chu"), true);
    assert.equal(isSectGreatProjectLeaderRank("retired_head"), false);
    assert.equal(isSectDiplomacyRank("khach_khanh"), true);
    assert.equal(isSectDiplomacyRank("noi_mon"), false);
    assert.equal(isSectRallyBannerRank("chap_su"), true);
    assert.equal(isSectRallyBannerRank("ngoai_mon"), false);

    // Localized formatting in EN / VI / ZH.
    assert.equal(formatSectRank("tong_chu", "en"), "Sect Head");
    assert.equal(formatSectRank("tong_chu", "vi"), "Tông Chủ");
    assert.equal(formatSectRank("tong_chu", "zh_CN"), "宗主");
    assert.equal(formatSectRank("", "en"), "Rogue Cultivator");
    assert.equal(formatSectAlignment("chinh", "en"), "Righteous");
    assert.equal(formatSectAlignment("ma", "vi"), "Ma Đạo");
    assert.equal(formatSectAlignment("trung", "zh_CN"), "中立");
  });

  it("computes Scripture Pavilion manual quotes and enforces HQ/rank/contrib/standing/realm/skill gates", () => {
    assert.deepEqual(DEFAULT_PAVILION_CONTRIB_BY_TIER, [80, 220, 600, 1500, 3500]);
    assert.deepEqual(DEFAULT_CONG_PHAP_TIER_VALUES, [30, 200, 1500, 12000, 60000]);
    assert.equal(DEFAULT_PAVILION_STANDING_BY_RANK.noi_mon, 15);

    // Tier 0: max(80, round(30*0.4)=12) = 80; Tier 3: max(1500, round(12000*0.4)=4800) = 4800.
    assert.deepEqual(computePavilionManualQuote({ tier: 0, reqRank: "ngoai_mon" }), { contribCost: 80, reqStanding: 0 });
    assert.deepEqual(computePavilionManualQuote({ tier: 3, reqRank: "truong_lao" }), { contribCost: 4800, reqStanding: 40 });
    assert.deepEqual(
      computePavilionManualQuote({ tier: 2, reqRank: "noi_mon", contribOverride: 555, standingOverride: 22 }),
      { contribCost: 555, reqStanding: 22 },
    );

    const base = {
      isMember: true,
      atSectHq: true,
      playerRank: "noi_mon",
      playerContrib: 800,
      playerStanding: 25,
      playerRealmIndex: 2,
      playerSkillLevel: 4,
      reqRank: "noi_mon",
      reqContrib: 600,
      reqStanding: 15,
      minRealm: 1,
      minSkill: 3,
    };
    assert.deepEqual(evaluatePavilionManualEligibility(base), { allowed: true, reason: null });
    assert.deepEqual(evaluatePavilionManualEligibility({ ...base, isMember: false }), { allowed: false, reason: "not_member" });
    assert.deepEqual(evaluatePavilionManualEligibility({ ...base, atSectHq: false }), { allowed: false, reason: "not_at_seat" });
    assert.deepEqual(evaluatePavilionManualEligibility({ ...base, playerRank: "ngoai_mon" }), { allowed: false, reason: "rank_too_low" });
    assert.deepEqual(evaluatePavilionManualEligibility({ ...base, playerContrib: 599 }), { allowed: false, reason: "insufficient_contrib" });
    assert.deepEqual(evaluatePavilionManualEligibility({ ...base, playerStanding: 14 }), { allowed: false, reason: "insufficient_standing" });
    assert.deepEqual(evaluatePavilionManualEligibility({ ...base, playerRealmIndex: 0 }), { allowed: false, reason: "realm_too_low" });
    assert.deepEqual(evaluatePavilionManualEligibility({ ...base, playerSkillLevel: 2 }), { allowed: false, reason: "skill_too_low" });
  });

  it("verifies all 7 Great Sects catalog banners exist on disk and Sect dialogs/works preserve v1 domain parity", () => {
    assert.equal(GREAT_SECTS_CATALOG.length, 7);
    for (const s of GREAT_SECTS_CATALOG) {
      assert.ok(fs.existsSync(assetDiskPath(s.bannerUrl)), `Great Sect banner exists: ${s.bannerUrl}`);
      const meta = resolveSectVisualMeta(s.key, s.name, s.alignmentEn);
      assert.equal(meta.hanzi, s.hanzi);
      assert.ok(fs.existsSync(assetDiskPath(meta.bannerUrl)));
    }
    const fallbackMeta = resolveSectVisualMeta("custom_sect", "Thanh Vân Phái", "ma");
    assert.equal(fallbackMeta.sealGlyph, "T");
    assert.ok(fs.existsSync(assetDiskPath(fallbackMeta.bannerUrl)));

    const sectRoute = fs.readFileSync(path.join(WIN_DIR, "sect/route.tsx"), "utf8");
    const dlgSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectActionDialogs.tsx"), "utf8");
    const worksSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectWorksSection.tsx"), "utf8");

    // Promote, 2-step Leave confirmation, outsider join check, diplomacy, petition, succession, atonement, sovereign pin.
    assert.ok(sectRoute.includes('data-testid="btn-sect-promote"'));
    assert.ok(sectRoute.includes('data-testid="btn-sect-leave"'));
    assert.ok(sectRoute.includes('data-testid="btn-sect-join"'));
    assert.ok(sectRoute.includes('data-testid="sect-join-reason"'));
    assert.ok(dlgSrc.includes('testId="sect-leave-confirm-dialog"'));
    assert.ok(dlgSrc.includes('data-testid="btn-sect-challenge-head"'));
    assert.ok(dlgSrc.includes('data-testid="btn-sect-claim-succession"'));
    assert.ok(dlgSrc.includes('data-testid="btn-sect-petition-thien-xu"'));
    assert.ok(dlgSrc.includes('data-testid="btn-sect-atone-expulsion"'));
    assert.ok(dlgSrc.includes('op: "use_sect_lever_vassal"'));
    assert.ok(worksSrc.includes('op: "pin_sovereign_priority"'));
  });
});

describe("U17 — Quests, News, Event/Mercy & Relationships domain parity contracts", () => {
  it("verifies Event/Mercy modal payload guards, banner inference, wire choice IDs, localized mercy labels & hint chips", () => {
    assert.equal(isPendingModalPayload({ kind: "event" }), true);
    assert.equal(isPendingModalPayload({ kind: "mercy" }), true);
    assert.equal(isPendingModalPayload({ kind: "perk_picker" }), true);
    assert.equal(isPendingModalPayload({ kind: "life_over" }), true);
    assert.equal(isPendingModalPayload({ kind: "way_glimpse" }), true);
    assert.equal(isPendingModalPayload({ kind: "tribulation_reward" }), true);
    assert.equal(isPendingModalPayload({ kind: "none" }), true);
    assert.equal(isPendingModalPayload({ kind: "bogus" }), false);
    assert.equal(isPendingModalPayload(null), false);

    assert.equal(
      inferEventBannerId({ kind: "mercy", fight_id: "f1", opponent_id: "p1", opponent_name: "Foe", options: ["spare"] }),
      "event_ambush",
    );
    assert.equal(
      inferEventBannerId({ kind: "tribulation_reward", target_realm_index: 2, rewards: [] }),
      "tribulation_storm",
    );
    assert.equal(
      inferEventBannerId({ kind: "life_over", person_name: "Lâm Phong", death_cause: "old_age", sandbox_active: false }),
      "observer_chronicle_header",
    );
    assert.equal(
      inferEventBannerId({ kind: "event", event_id: "ev_alchemy_01", title: "Luyện Đan", body_markup: "", choices: [] }),
      "event_alchemy",
    );
    assert.equal(
      inferEventBannerId({ kind: "event", event_id: "ev_ruin_02", title: "Cổ Mộ Di Tích", body_markup: "", choices: [] }),
      "event_ruin",
    );
    assert.equal(
      inferEventBannerId({ kind: "event", event_id: "ev_unknown", title: "Wandering", body_markup: "", choices: [] }),
      "event_road",
    );

    // Wire choice ID fallback never emits empty string.
    assert.equal(resolveWireChoiceId("  fight_back  ", 0), "fight_back");
    assert.equal(resolveWireChoiceId("   ", 2), "choice_2");

    // Mercy labels and hints localize cleanly without raw slugs in EN / VI / ZH.
    for (const lang of ["en", "vi", "zh_CN"] as const) {
      for (const opt of ["spare", "rob", "execute"]) {
        const lbl = mercyOptionLabel(opt, lang);
        const hint = mercyOptionHint(opt, lang);
        assert.ok(lbl.trim().length > 0 && !lbl.includes("_"));
        assert.ok(hint.trim().length > 0 && !hint.includes("_"));
      }
    }
    assert.equal(mercyOptionLabel("custom_mercy_verb", "en"), "Custom Mercy Verb");

    // Hint chip splitter caps at 4 clean chips.
    assert.deepEqual(parseHintChips(null), []);
    assert.deepEqual(parseHintChips("  "), []);
    assert.deepEqual(parseHintChips(" +10 LT | -5 HP · Story ; Rare | Extra "), ["+10 LT", "-5 HP", "Story", "Rare"]);
  });

  it("verifies News categories, entity fallback labels (zero raw P/S/L/V IDs), and verified disk icons", () => {
    const catIds = NEWS_CATEGORIES.map((c) => c.id);
    assert.ok(catIds.includes("all"));
    assert.ok(catIds.includes("personal"));
    assert.ok(catIds.includes("war"));
    assert.ok(catIds.includes("breakthrough"));
    assert.ok(catIds.includes("auction"));
    assert.ok(catIds.includes("sects"));
    assert.ok(catIds.includes("chronicles"));

    for (const c of NEWS_CATEGORIES) {
      assert.ok(fs.existsSync(assetDiskPath(c.iconUrl)), `news category icon exists on disk: ${c.iconUrl}`);
    }
    for (const cat of ["war", "breakthrough", "auction", "sect", "death", "relic", "era", "bond", "other"]) {
      const icon = resolveNewsCategoryIcon(cat);
      assert.ok(fs.existsSync(assetDiskPath(icon)), `news row icon exists on disk: ${icon}`);
    }
    for (let s = 0; s < 4; s += 1) {
      const sIcon = resolveSeasonIcon(s);
      assert.ok(fs.existsSync(assetDiskPath(sIcon)), `season icon exists on disk: ${sIcon}`);
    }
    assert.equal(resolveSeasonIcon(-1), resolveSeasonIcon(3));

    // Entity fallback never leaks raw p12/s3/l9/v4 tokens.
    assert.equal(formatNewsEntityFallbackLabel("p42", undefined, "en"), "Cultivator");
    assert.equal(formatNewsEntityFallbackLabel("p42", undefined, "vi"), "Tu sĩ");
    assert.equal(formatNewsEntityFallbackLabel("s7", undefined, "zh_CN"), "宗门");
    assert.equal(formatNewsEntityFallbackLabel("l18", undefined, "en"), "Place");
    assert.equal(formatNewsEntityFallbackLabel("v3", undefined, "vi"), "Châu quận");
    assert.equal(formatNewsEntityFallbackLabel("p42", "Hàn Lập", "en"), "Hàn Lập");
  });

  it("verifies Relationships tie predicates: adopt-disciple rules, dimensionless favour clamp, and self/foreign verb gating", () => {
    // Adopt disciple checks colocated (not co_residing), younger age, same/unaffiliated sect, no feud/pin/kin/sworn/dao_lu/master (`RC16-8C-P0-01`).
    assert.equal(canAdoptTieDisciple(makeTie({ target_age: 18, target_realm_index: 4 }), true, 0, 35, "s1"), true);
    assert.equal(canAdoptTieDisciple(makeTie({ colocated: false }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ target_age: 35 }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ target_age: null }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ target_sect_id: "s2" }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ target_sect_id: "s1" }), true, 3, 35, "s1"), true);
    assert.equal(canAdoptTieDisciple(makeTie({ has_conflicting_pin: true }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ feud_score: 12 }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ alive: false }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ is_disciple: true }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ category: "dao_lu", label: "dao_lu" }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ category: "sworn", label: "ket_nghia" }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ category: "master", label: "su_do" }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ category: "family", label: "kin" }), true, 3, 35, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie(), false, 3, 35, "s1"), false);

    // Dimensionless favour clamp (0..100).
    assert.equal(clampTieFavour(-10), 0);
    assert.equal(clampTieFavour(42.5), 42.5);
    assert.equal(clampTieFavour(250), 100);
    assert.equal(clampTieFavour(Number.NaN), 0);

    // Interaction verb gating blocks self-target, dead target, non-colocated target, and foreign-subject views (`RC16-8C-P0-01`).
    assert.equal(canMutateTieVerbs(true), true);
    assert.equal(canMutateTieVerbs(false), false);
    assert.equal(canInteractWithTieTarget({ target_id: "p2", alive: true, colocated: true }, true, "p1"), true);
    assert.equal(canInteractWithTieTarget({ target_id: "p2", alive: true, colocated: false }, true, "p1"), false);
    assert.equal(canInteractWithTieTarget({ target_id: "p1", alive: true, colocated: true }, true, "p1"), false);
    assert.equal(canInteractWithTieTarget({ target_id: "p2", alive: false, colocated: true }, true, "p1"), false);
    assert.equal(canInteractWithTieTarget({ target_id: "p2", alive: true, colocated: true }, false, "p1"), false);
  });

  it("verifies Quests journal/board/abandon/mission wiring, Relationships Giang Ho controls, and zero banned emojis or raw #hex", () => {
    const questsRoute = fs.readFileSync(path.join(WIN_DIR, "quests/route.tsx"), "utf8");
    const questCards = fs.readFileSync(path.join(WIN_DIR, "quests/QuestCards.tsx"), "utf8");
    const tieCard = fs.readFileSync(path.join(WIN_DIR, "relationships/TieCard.tsx"), "utf8");
    const relRoute = fs.readFileSync(path.join(WIN_DIR, "relationships/route.tsx"), "utf8");
    const eventHelpers = fs.readFileSync(path.join(OVERLAY_DIR, "event_modal_helpers.ts"), "utf8");

    // Quests: 4 tabs, composite board dedup, colocated non-beast Ask for Work, mission/stage/deliver/2-step abandon.
    assert.ok(questsRoute.includes('data-testid="quests-tab-active"'));
    assert.ok(questsRoute.includes('data-testid="quests-tab-available"'));
    assert.ok(questsRoute.includes('data-testid="quests-tab-completed"'));
    assert.ok(questsRoute.includes('data-testid="quests-tab-failed"'));
    assert.ok(questsRoute.includes('op: "quest_ask_work"'));
    assert.ok(questsRoute.includes("deduplicateQuestBoardOffers("));
    assert.ok(questsRoute.includes("BOARD_PAGE_SIZE = 50"));
    assert.ok(questCards.includes("resolveQuestStepAction("));
    assert.ok(questCards.includes("btn-quest-confirm-abandon-"));
    assert.ok(questCards.includes("btn-quest-deliver-"));
    assert.ok(questCards.includes("btn-quest-locate-board-"));

    // Relationships: soft/pinned caps, 4 contextual Giang Ho social verbs, rival affinity negation.
    assert.ok(relRoute.includes('data-testid="ties-pinned-cap"'));
    assert.ok(relRoute.includes('data-testid="ties-soft-cap"'));
    assert.ok(tieCard.includes('kind: "co_reside_dao_lu"'));
    assert.ok(tieCard.includes('kind: "call_sworn_sibling_help"'));
    assert.ok(tieCard.includes('kind: "dispatch_disciple_errand"'));
    assert.ok(tieCard.includes('kind: "adopt_disciple"'));
    assert.ok(tieCard.includes('if ((lbl.includes("rival") || cat.includes("rival")) && raw > 0)'));

    // Zero raw #hex literals or banned OS emojis across domain parity files.
    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    const bannedEmojiRe = /[\u{1F300}-\u{1FAFF}\u2694\u26A0]/u;
    for (const [label, src] of [
      ["quests/route.tsx", questsRoute],
      ["quests/QuestCards.tsx", questCards],
      ["relationships/TieCard.tsx", tieCard],
      ["relationships/route.tsx", relRoute],
      ["event_modal_helpers.ts", eventHelpers],
    ] as const) {
      assert.equal(rawHexRe.test(src), false, `${label} must contain zero raw #hex literals`);
      assert.equal(bannedEmojiRe.test(src), false, `${label} must contain zero banned OS emojis`);
    }
  });
});
