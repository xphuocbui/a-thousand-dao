/**
 * Extended showcase & live-audition `FightPlaybackView` builders for the v2 Debug Console:
 * - `buildVarietyShowcaseFight` (greedy diversity scorer across 15 modes + 12 talismans & Phù Bảo)
 * - `buildSupportShowcaseFight` (7-act heal flipbooks, stances, coexistence, cleanse, curses, DoT, reflect)
 * - `buildWardsShowcaseFight` (3v2 concentric stacked wards, absorbs, outer shatter, re-raise)
 * - `buildPolishShowcaseFight` (6-feature showcase: auras, feed/bank/step/empower, companions, movement, PB, cull)
 * - `buildTribulationShowcaseFight` (all 15 two-phase tribulation bosses with Phase 1 -> Phase 2 morph)
 * - `buildSingleVfxPreviewFight`, `buildSingleWardPreviewFight`, `buildFlipbookPreviewFight`
 */

import type { FightPlaybackView } from "@ttd/bridge-types";
import { toLivingElementSlug, type DebugConsoleBundle } from "./debug_console_data.js";
import type { CustomFlipbookVfxSpec } from "./debug_fight_store.js";
import {
  DUMMY_ELEMENTS,
  DUMMY_HP_MAX,
  DUMMY_QI_MAX,
  ShowcaseRowBuilder,
  makeShowcaseFight,
  makeShowcaseLook,
  prettySlugName,
  resolveArtId,
  tierCost,
  tierDamage,
} from "./debug_showcase_helpers.js";

/** Exact 12 talisman templates from legacy `debug_console.gd:_VARIETY_TALISMAN_TEMPLATES`. */
export const VARIETY_TALISMAN_TEMPLATES: readonly string[] = [
  "hoa_cau", "kim_cuong", "thanh_tam", "liet_hoa_phu", "canh_kim_phu", "doc_sat_phu",
  "thiet_cot_phu", "huyen_thuan_phu", "than_hanh", "an_than", "suc_dia", "pha_canh",
];

const WARD_TALISMANS: ReadonlySet<string> = new Set(["kim_cuong", "huyen_thuan_phu", "thiet_cot_phu"]);

function selectVarietyArts(bundle: DebugConsoleBundle, mode: string, maxCount: number): string[] {
  const pool = bundle.artIds.filter((aid) => {
    const vr = bundle.vfxRecipes.arts[aid];
    if (vr === undefined) return false;
    const el = (vr.element ?? "phys").toLowerCase();
    const role = (vr.cast_role ?? "attack").toLowerCase();
    const tier = vr.tier ?? 1;
    if (mode === "support") return role !== "attack";
    if (mode === "tier2") return tier === 2;
    if (mode === "tier3") return tier >= 3;
    return DUMMY_ELEMENTS.includes(mode) ? el === mode : true;
  });
  const picked: string[] = [];
  const seen = {
    id: new Set<string>(), path: new Set<string>(), prop: new Set<string>(), rig: new Set<string>(),
    fb: new Set<string>(), imp: new Set<string>(), role: new Set<string>(), el: new Set<string>(),
  };
  const cap = Math.max(1, Math.min(60, maxCount));
  while (picked.length < cap && picked.length < pool.length) {
    let bestId = "";
    let bestScore = -999;
    for (const aid of pool) {
      if (seen.id.has(aid)) continue;
      const vr = bundle.vfxRecipes.arts[aid];
      const sig = vr?.signature;
      let sc = 0;
      if (sig?.path_style && !seen.path.has(sig.path_style)) sc += 6;
      if (sig?.prop_id && !seen.prop.has(sig.prop_id)) sc += 5;
      if (sig?.support_rig && !seen.rig.has(sig.support_rig)) sc += 8;
      if (sig?.impact_flipbook && !seen.fb.has(sig.impact_flipbook)) sc += 6;
      if (sig?.heal_flipbook && !seen.fb.has(sig.heal_flipbook)) sc += 7;
      if (sig?.impact_style && !seen.imp.has(sig.impact_style)) sc += 3;
      if (!seen.role.has(vr?.cast_role ?? "attack")) sc += 4;
      if (!seen.el.has(vr?.element ?? "")) sc += 4;
      if (sc > bestScore) { bestScore = sc; bestId = aid; }
    }
    if (bestId.length === 0) break;
    picked.push(bestId);
    seen.id.add(bestId);
    const bvr = bundle.vfxRecipes.arts[bestId];
    const bsig = bvr?.signature;
    if (bsig?.path_style) seen.path.add(bsig.path_style);
    if (bsig?.prop_id) seen.prop.add(bsig.prop_id);
    if (bsig?.support_rig) seen.rig.add(bsig.support_rig);
    if (bsig?.impact_flipbook) seen.fb.add(bsig.impact_flipbook);
    if (bsig?.heal_flipbook) seen.fb.add(bsig.heal_flipbook);
    if (bsig?.impact_style) seen.imp.add(bsig.impact_style);
    seen.role.add(bvr?.cast_role ?? "attack");
    seen.el.add(bvr?.element ?? "");
  }
  if (DUMMY_ELEMENTS.includes(mode)) {
    picked.sort((a, b) => {
      const ta = bundle.vfxRecipes.arts[a]?.tier ?? 0;
      const tb = bundle.vfxRecipes.arts[b]?.tier ?? 0;
      return ta !== tb ? ta - tb : a.localeCompare(b);
    });
  }
  return picked;
}

/** 1. `fight variety [mode] [all]`: greedy VFX diversity audit or 12-talisman + Phù Bảo audit. */
export function buildVarietyShowcaseFight(
  bundle: DebugConsoleBundle,
  rawMode = "wood",
  showAll = false,
): FightPlaybackView {
  const mode = rawMode.trim().toLowerCase() || "wood";
  const aHp = 40_000;
  let aQi = DUMMY_QI_MAX;
  let dummyHp = DUMMY_HP_MAX;
  let dealt = 0;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", aHp, aQi);
  rb.pulse(0, "B", dummyHp, DUMMY_QI_MAX);

  let curMs = 700;
  if (mode === "talismans") {
    for (let i = 0; i < VARIETY_TALISMAN_TEMPLATES.length; i += 1) {
      const talId = VARIETY_TALISMAN_TEMPLATES[i] ?? "hoa_cau";
      const role = (bundle.vfxRecipes.talismans[talId]?.cast_role ?? "attack").toLowerCase();
      rb.art(curMs, "A", talId, 0, aHp, aQi, talId);
      if (WARD_TALISMANS.has(talId)) {
        rb.talWard(curMs + 100, "A", talId, 900, curMs + 4500);
      } else if (role === "attack") {
        const dmg = 480 + i * 45;
        dummyHp = Math.max(1, dummyHp - dmg);
        dealt += dmg;
        rb.hit(curMs, "A", "B", talId, { raw: dmg, post: dmg, targetHp: dummyHp, targetQi: DUMMY_QI_MAX, actorHp: aHp, actorQi: aQi, vfxKey: talId });
      }
      curMs += 1650;
    }
    rb.add(curMs, "pb_start", "A", "phu_bao", [180, 600], null, "", "pb_start");
    rb.add(curMs + 520, "pb_interrupt", "A", "phu_bao", [180], null, "", "pb_interrupt");
    curMs += 1650;
    rb.add(curMs, "pb_start", "A", "phu_bao", [240, 550], null, "", "pb_start");
    dummyHp = Math.max(1, dummyHp - 3400);
    dealt += 3400;
    rb.hit(curMs + 620, "A", "B", "phu_bao", {
      raw: 3400, post: 3400, targetHp: dummyHp, targetQi: DUMMY_QI_MAX, actorHp: aHp, actorQi: aQi,
      hitKind: "phu_bao", crit: true, vfxKey: resolveArtId("blade-thousand-cut-return", bundle, 3),
    });
    curMs += 1650;
  } else {
    const selected = selectVarietyArts(bundle, mode, showAll ? 60 : 14);
    for (let i = 0; i < selected.length; i += 1) {
      const aid = selected[i] ?? "answering-cut";
      const rec = bundle.vfxRecipes.arts[aid];
      const tier = rec?.tier ?? 1;
      const cost = tierCost(tier);
      aQi = Math.max(1000, aQi - cost);
      rb.art(curMs, "A", aid, cost, aHp, aQi);
      if ((rec?.cast_role ?? "attack").toLowerCase() === "attack") {
        const dmg = tierDamage(tier, i);
        dummyHp = Math.max(1, dummyHp - dmg);
        dealt += dmg;
        rb.hit(curMs, "A", "B", aid, { raw: dmg, post: dmg, targetHp: dummyHp, targetQi: DUMMY_QI_MAX, actorHp: aHp, actorQi: aQi });
      }
      curMs += 1650;
    }
  }

  const endMs = Math.max(curMs + 800, 3000);
  rb.pulse(endMs, "A", aHp, aQi);
  rb.pulse(endMs, "B", dummyHp, DUMMY_QI_MAX);
  const el = DUMMY_ELEMENTS.includes(mode) ? mode : "wood";
  return makeShowcaseFight({
    fightId: `debug:variety:${mode}${showAll ? "_all" : ""}`,
    sideA: makeShowcaseLook("A", {
      name: `Variety Audit (${mode})`, element: el, hp_max: aHp, qi_max: DUMMY_QI_MAX,
      hp_end: aHp, qi_end: aQi, dealt, cast_key: "lang_hong_tieu", root_elements: [toLivingElementSlug(el)],
    }),
    sideB: makeShowcaseLook("B", {
      name: "Training Dummy (Mộc Nhân Trụ)", element: "wood", portrait_path: "/assets/portraits/training_dummy.webp",
      hp_max: DUMMY_HP_MAX, qi_max: DUMMY_QI_MAX, hp_end: dummyHp, qi_end: DUMMY_QI_MAX,
      cast_key: null, is_player: false, weapon_type: "none", root_elements: ["moc"],
    }),
    builder: rb, durationMs: endMs + 400, winCode: "A", ending: 1,
  });
}

/** 2. `fight support`: 7-act heal flipbooks, stances, 6+ stackable states, cleanse, curses, DoT, reflect/return. */
export function buildSupportShowcaseFight(bundle: DebugConsoleBundle): FightPlaybackView {
  const hpMax = 24_000;
  let aHp = hpMax - 6000;
  let aQi = DUMMY_QI_MAX;
  let bHp = hpMax;
  let bQi = DUMMY_QI_MAX;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", aHp, aQi);
  rb.pulse(0, "B", bHp, bQi);
  rb.wardRaise(200, "A", "Golden Bell (Kim Chung Tráo)", 1800, 20_000, 0, 1800, 1);

  const regenPts = [1900, 2900, 3900, 4900, 5900];
  let rp = 0;
  for (const [t, aid, amt] of [
    [900, "apricot-second-spring", 1600], [2700, "bend-not-break", 1500],
    [4500, "bank-the-furnace", 1500], [6300, "cold-night-lamp", 1400],
  ] as const) {
    while (rp < regenPts.length && regenPts[rp]! < t) { aHp = Math.min(hpMax, aHp + 200); rb.pulse(regenPts[rp++]!, "A", aHp, aQi); }
    aQi = Math.max(200, aQi - 120);
    aHp = Math.min(hpMax, aHp + amt);
    rb.art(t, "A", resolveArtId(aid, bundle), 120, aHp, aQi);
    rb.pulse(t + 100, "A", aHp, aQi);
    if (t === 900) rb.stacks(900, "A", "A", "wood", 2, 6900, true);
  }

  for (const [t, aid] of [[8200, "bank-the-kiln-stance"], [10_300, "bark-closes"], [12_400, "crucible-guard"]] as const) {
    aQi = Math.max(200, aQi - 140);
    rb.art(t, "A", resolveArtId(aid, bundle), 140, aHp, aQi);
  }
  rb.stacks(12_400, "A", "A", "earth", 2, 20_400, true);

  aQi = Math.max(200, aQi - 120); rb.art(13_800, "A", resolveArtId("bark-mantle", bundle), 120, aHp, aQi);
  rb.stacks(13_800, "A", "A", "wood", 3, 23_800, true);
  aQi = Math.max(200, aQi - 120); rb.art(14_800, "A", resolveArtId("bind-the-flame", bundle), 120, aHp, aQi);
  rb.add(15_200, "empower", "A", "bind-the-flame", []);
  rb.status(15_600, "B", "A", "burn", 2, 24_000);
  rb.status(15_900, "B", "A", "frost", 2, 24_000);
  rb.status(16_200, "B", "A", "bound", 2, 24_000);
  rb.stacks(16_500, "B", "A", "dark", 2, 24_000, false);

  aQi = Math.max(200, aQi - 120); rb.art(19_000, "A", resolveArtId("bell-of-waking", bundle), 120, aHp, aQi);
  rb.cleanse(19_200, "A", "A", "", 16);
  aQi = Math.max(200, aQi - 120); rb.art(20_500, "A", resolveArtId("call-the-grain-rain", bundle), 120, aHp, aQi);

  aQi = Math.max(200, aQi - 140); rb.art(22_000, "A", resolveArtId("a-thousand-years", bundle), 140, aHp, aQi);
  rb.stacks(22_600, "A", "B", "dark", 3, 31_600, false);
  aQi = Math.max(200, aQi - 120); rb.art(23_500, "A", resolveArtId("cold-ledger", bundle), 120, aHp, aQi);
  rb.status(24_100, "A", "B", "frost", 3, 32_500);
  rb.status(24_900, "A", "B", "burn", 3, 33_200);
  aQi = Math.max(200, aQi - 140); rb.art(25_900, "A", resolveArtId("autumn-comes", bundle), 140, aHp, aQi);
  rb.status(26_600, "A", "B", "bound", 2, 34_200);
  rb.status(27_200, "A", "B", "sundered", 2, 34_200);

  bHp = Math.max(1, bHp - 320);
  rb.add(28_500, "tick", "A", "burn", [320, 320, bHp, bQi], "B");
  bQi = Math.max(100, bQi - 180);
  rb.add(29_500, "qi_tick", "A", "qi_drain", [180, bHp, bQi], "B");
  bHp = Math.max(1, bHp - 450);
  rb.add(30_600, "soul", "A", "soul", [450, 0, bHp, bQi], "B");
  bHp = Math.max(1, bHp - 420);
  rb.add(32_200, "reflect", "A", "metal", [420, 420, bHp, bQi], "B");
  aHp = Math.max(1, aHp - 380);
  rb.add(33_400, "return", "B", "fire", [380, 380, aHp, aQi], "A");
  rb.pulse(36_000, "A", aHp, aQi);
  rb.pulse(36_000, "B", bHp, bQi);

  return makeShowcaseFight({
    fightId: "debug:support",
    sideA: makeShowcaseLook("A", {
      name: "Lăng Hồng Tiêu (Support)", element: "wood", hp_max: hpMax, qi_max: DUMMY_QI_MAX,
      hp_end: aHp, qi_end: aQi, healed: 7000, cast_key: "lang_hong_tieu", root_elements: ["moc", "thuy"], ward_style_hint: "jade_lotus",
    }),
    sideB: makeShowcaseLook("B", {
      name: "Sở Ngọc Hồ", element: "ice", hp_max: hpMax, qi_max: DUMMY_QI_MAX,
      hp_end: bHp, qi_end: bQi, cast_key: "so_ngoc_ho", root_elements: ["bang", "am"],
    }),
    builder: rb, durationMs: 36_400, winCode: "A", ending: 1,
  });
}

/** 3. `fight wards`: 3v2 concentric stacked wards demonstrating `ward_raise:*`, hit absorb, outer shatter & re-raise. */
export function buildWardsShowcaseFight(bundle: DebugConsoleBundle): FightPlaybackView {
  const hpMax = 24_000;
  const qiMax = 12_000;
  let hpA = hpMax;
  let qiA = qiMax;
  let hpB = hpMax;
  let qiB = qiMax;
  const a1 = resolveArtId("a-branch-in-spring", bundle);
  const a2 = resolveArtId("aftershock-slam", bundle);
  const b1 = resolveArtId("a-thousand-washings", bundle);
  const b2 = resolveArtId("ambush-talisman", bundle);

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiA);
  rb.pulse(0, "B", hpB, qiB);
  rb.wardRaise(150, "A", "Black Tortoise Shell (Huyền Quy Giáp)", 900, 15_000, 0, 900, 1);
  rb.wardRaise(250, "A", "Golden Bell (Kim Chung Tráo)", 700, 15_000, 1, 700, 1);
  rb.talWard(800, "A", "kim_cuong", 600, 15_000);
  rb.wardRaise(200, "B", "ice-glacier-shell", 800, 15_000, 0, 800, 1);
  rb.wardRaise(300, "B", "blade-edge-hiding-veil", 600, 15_000, 1, 600, 1);

  qiB -= 40;
  rb.art(2000, "B", b1, 40, hpB, qiB);
  rb.hit(2000, "B", "A", b1, { raw: 300, post: 0, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 300 });
  qiA -= 40;
  rb.art(3400, "A", a1, 40, hpA, qiA);
  rb.hit(3400, "A", "B", a1, { raw: 280, post: 0, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, soaked: 280 });
  qiB -= 80;
  hpA -= 50;
  rb.art(4800, "B", b2, 80, hpB, qiB);
  rb.hit(4800, "B", "A", b2, { raw: 650, post: 50, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 600 });
  qiA -= 120;
  hpB -= 20;
  rb.art(6800, "A", a2, 120, hpA, qiA);
  rb.hit(6800, "A", "B", a2, { raw: 1140, post: 20, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, soaked: 1120, crit: true });
  rb.hit(8400, "B", "A", b1, { raw: 700, post: 0, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 700 });
  hpA -= 50;
  rb.hit(9200, "B", "A", b2, { raw: 650, post: 50, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 600, crit: true });
  rb.wardRaise(11_200, "A", "cinder-veil", 900, 18_000, 2, 900, 1);
  rb.wardRaise(11_400, "B", "body-mountain-gate-ward", 900, 18_000, 2, 900, 1);
  rb.pulse(13_500, "A", hpA, qiA);
  rb.pulse(13_500, "B", hpB, qiB);

  return makeShowcaseFight({
    fightId: "debug:wards",
    sideA: makeShowcaseLook("A", {
      name: "Lăng Hồng Tiêu (3 Wards)", element: "metal", hp_max: hpMax, qi_max: qiMax,
      hp_end: hpA, qi_end: qiA, ward_paid: 2200, cast_key: "lang_hong_tieu", root_elements: ["kim", "hoa"], ward_style_hint: "brass_bell",
    }),
    sideB: makeShowcaseLook("B", {
      name: "Sở Ngọc Hồ (2 Wards)", element: "ice", hp_max: hpMax, qi_max: qiMax,
      hp_end: hpB, qi_end: qiB, ward_paid: 1400, cast_key: "so_ngoc_ho", root_elements: ["bang", "tho"], ward_style_hint: "ice_crystal",
    }),
    builder: rb, durationMs: 13_900, winCode: "A", ending: 1,
  });
}

/** 4. `fight polish`: 6-feature showcase (auras, feed/bank/step/empower, companions, movement, PB interrupt, heal, escape, cull). */
export function buildPolishShowcaseFight(bundle: DebugConsoleBundle): FightPlaybackView {
  const hpMax = 10_000;
  const qiMax = 6000;
  let hpA = hpMax;
  let qiA = qiMax;
  let hpB = hpMax;
  const qiB = qiMax;
  const a1 = resolveArtId("ice-toll-stamp", bundle);
  const a2 = resolveArtId("answering-cut", bundle);
  const a3 = resolveArtId("blade-thousand-cut-return", bundle);
  const healArt = resolveArtId("apricot-second-spring", bundle);

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiA);
  rb.pulse(0, "B", hpB, qiB);
  rb.status(400, "A", "B", "burn", 2, 7200);
  rb.status(450, "A", "B", "frost", 2, 7200);
  rb.status(500, "A", "B", "sealed", 1, 6200);
  rb.add(550, "empower", "A", a1, []);
  rb.add(1100, "feed", "A", "", [0, 1, 800]);
  rb.add(1400, "bank", "A", "qi_bank", [1.5]);
  rb.add(1700, "step", "A", a2, [2]);
  rb.add(1900, "empower", "A", a2, []);
  hpB -= 900;
  rb.hit(2300, "A", "B", "water_dragon_seal", { raw: 900, post: 900, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, hitKind: "companion", vfxKey: null });
  rb.add(3100, "movement", "A", "pressing", [1]);
  qiA -= 40;
  hpB -= 1200;
  rb.art(3250, "A", a2, 40, hpA, qiA);
  rb.hit(3250, "A", "B", a2, { raw: 1200, post: 1200, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA });
  rb.add(3800, "pb_start", "B", "phu_bao", [], null, "", "pb_start");
  rb.add(4600, "pb_interrupt", "B", "phu_bao", [], null, "", "pb_interrupt");
  hpA -= 1600;
  rb.hit(5200, "B", "A", "bich_doc", { raw: 1600, post: 1600, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, hitKind: "companion", vfxKey: null });
  rb.add(5800, "movement", "A", "composed", [0]);
  hpA = Math.min(hpMax, hpA + 1500);
  rb.art(5950, "A", healArt, 60, hpA, qiA - 60);
  rb.pulse(6000, "A", hpA, qiA - 60);
  rb.add(6400, "escape", "B", "mist_escape", []);
  qiA -= 160;
  hpB = 2100;
  rb.art(6900, "A", a3, 120, hpA, qiA);
  rb.hit(6900, "A", "B", a3, { raw: 5800, post: 5800, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });
  rb.cull(7400, "B", "A", a3, 2100);
  rb.pulse(8200, "A", hpA, qiA);
  rb.pulse(8200, "B", 0, qiB);

  return makeShowcaseFight({
    fightId: "debug:polish",
    sideA: makeShowcaseLook("A", {
      name: "Lăng Hồng Tiêu (Polish)", element: "ice", hp_max: hpMax, qi_max: qiMax,
      hp_end: hpA, qi_end: qiA, dealt: 10_000, healed: 1500, cast_key: "lang_hong_tieu", root_elements: ["bang", "kim"],
    }),
    sideB: makeShowcaseLook("B", {
      name: "Mạc Tam Phong", element: "wood", hp_max: hpMax, qi_max: qiMax,
      hp_end: 0, qi_end: qiB, dealt: 1600, down: true, cast_key: "mac_tam_phong", gender: "male", root_elements: ["moc", "hoa"],
    }),
    builder: rb, durationMs: 8600, winCode: "A", ending: 0,
  });
}

/** 5. `fight tribulation [boss_id|random] [p1|p2]`: Two-phase Heavenly Tribulation Boss showcase. */
export function buildTribulationShowcaseFight(
  bundle: DebugConsoleBundle,
  bossQuery?: string,
  phaseMode?: string,
): FightPlaybackView {
  const q = (bossQuery ?? "").trim().toLowerCase();
  const keys = bundle.tribulationBossKeys;
  let bossId = "tk_huyen_bang_loi";
  if (q === "random" && keys.length > 0) {
    bossId = keys[Math.floor(Math.random() * keys.length)] ?? bossId;
  } else if (q.length > 0) {
    const byName = bundle.tribulationBosses.bosses.find((b) => b.name.toLowerCase().includes(q))?.id;
    bossId = keys.find((k) => k === q) ?? keys.find((k) => k.includes(q)) ??
      (byName !== undefined && keys.includes(byName) ? byName : keys[0] ?? bossId);
  } else if (!keys.includes(bossId) && keys.length > 0) {
    bossId = keys[0] ?? bossId;
  }

  const def = bundle.tribulationDefsById[bossId.toLowerCase()];
  const bossEl = bundle.fighters.bosses[bossId]?.element ?? "loi";
  const bossName = def?.name ?? prettySlugName(bossId);
  const phase = (phaseMode ?? "both").trim().toLowerCase();

  const hpMaxA = 24_000;
  const hpMaxB = 30_000;
  const qiMax = 12_000;
  let hpA = hpMaxA;
  let qiA = qiMax;
  let hpB = phase === "p2" ? Math.round(hpMaxB * 0.44) : hpMaxB;
  const qiB = qiMax;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiA);
  rb.pulse(0, "B", hpB, qiB);
  rb.wardRaise(250, "A", "Golden Bell (Kim Chung Tráo)", 3200, 14_000, 0, 3200, 1);

  const p1 = resolveArtId("corona-lance-of-totality", bundle, 3);
  const p2 = resolveArtId("blade-thousand-cut-return", bundle, 3);
  const p3 = resolveArtId("earth-mountain-presses-sky", bundle, 3);

  rb.hit(1200, "B", "A", "tribulation_strike", { raw: 2400, post: 0, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 2400, vfxKey: "tribulation_strike" });

  qiA -= 220;
  const d1 = phase === "p1" ? 5000 : phase === "p2" ? 4000 : 9500;
  hpB = Math.max(phase === "p1" ? Math.round(hpMaxB * 0.62) : 1000, hpB - d1);
  rb.art(3000, "A", p1, 220, hpA, qiA);
  rb.hit(3000, "A", "B", p1, { raw: d1, post: d1, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });

  qiA -= 260;
  const d2 = phase === "p1" ? 3000 : 8500;
  hpB = Math.max(phase === "p1" ? Math.round(hpMaxB * 0.56) : 3500, hpB - d2);
  rb.art(5000, "A", p2, 260, hpA, qiA);
  rb.hit(5000, "A", "B", p2, { raw: d2, post: d2, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });

  hpA = Math.max(4000, hpA - 4200);
  rb.hit(7000, "B", "A", "tribulation_strike", { raw: 5000, post: 4200, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 800, crit: true, vfxKey: "tribulation_strike" });
  rb.status(7150, "B", "A", "burn", 2, 11_000);

  hpA = Math.max(3000, hpA - 3600);
  rb.hit(9200, "B", "A", "tribulation_strike", { raw: 3600, post: 3600, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, vfxKey: "tribulation_strike" });

  qiA -= 280;
  if (phase === "p1") hpB = Math.max(1, hpB - 2000);
  else hpB = 0;
  rb.art(11_200, "A", p3, 280, hpA, qiA);
  rb.hit(11_200, "A", "B", p3, { raw: 9200, post: phase === "p1" ? 2000 : 9200, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });
  if (phase !== "p1") rb.down(12_000, "B", "down");
  rb.pulse(13_000, "A", hpA, qiA);
  rb.pulse(13_000, "B", hpB, qiB);

  return makeShowcaseFight({
    fightId: `debug:tribulation:${bossId}:${phase}`,
    sideA: makeShowcaseLook("A", {
      name: "Lăng Hồng Tiêu", element: "fire", hp_max: hpMaxA, qi_max: qiMax,
      hp_end: hpA, qi_end: qiA, dealt: hpMaxB - hpB, ward_paid: 3200,
      cast_key: "lang_hong_tieu", weapon_type: "sword", root_elements: ["hoa", "loi"], ward_style_hint: "brass_bell",
    }),
    sideB: makeShowcaseLook("B", {
      name: bossName, element: bossEl, hp_max: hpMaxB, qi_max: qiMax,
      hp_end: hpB, qi_end: qiB, dealt: 7800, down: hpB <= 0,
      cast_key: null, is_player: false, is_tribulation: true, boss_id: bossId,
      weapon_type: "none", root_elements: [toLivingElementSlug(bossEl)],
    }),
    builder: rb, durationMs: 13_400, winCode: "A", ending: hpB <= 0 ? 0 : 1,
  });
}

/** 6. `vfx <art_id|tribulation> [A|B]`: live single-recipe VFX audition on the Fight stage. */
export function buildSingleVfxPreviewFight(
  bundle: DebugConsoleBundle,
  rawArtId: string,
  side: "A" | "B" = "A",
): FightPlaybackView {
  const clean = rawArtId.trim();
  const isTrib = clean.toLowerCase() === "tribulation" || clean.toLowerCase() === "tribulation_strike";
  const key = isTrib ? "tribulation_strike" : clean;
  const other: "A" | "B" = side === "A" ? "B" : "A";
  const hpMax = 50_000;
  const qiMax = 20_000;
  const rec = bundle.vfxRecipes.arts[key] ?? bundle.vfxRecipes.talismans[key] ?? bundle.vfxRecipes.special[key];
  const dur = Math.max(1200, rec?.duration_ms ?? 1400);

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpMax, qiMax);
  rb.pulse(0, "B", hpMax, qiMax);
  let targetHp = hpMax;
  let actorQi = qiMax;
  for (const t of [600, 600 + dur + 800]) {
    targetHp = Math.max(0, targetHp - 2400);
    if (!isTrib) {
      actorQi = Math.max(0, actorQi - 100);
      rb.art(t, side, key, 100, hpMax, actorQi, key);
    }
    rb.hit(t, side, other, key, { raw: 2400, post: 2400, targetHp, targetQi: qiMax, actorHp: hpMax, actorQi, crit: true, vfxKey: key });
  }
  const endMs = 600 + (dur + 800) * 2 + 800;
  rb.pulse(endMs, side, hpMax, actorQi);
  rb.pulse(endMs, other, targetHp, qiMax);

  const hpEndA = other === "A" ? targetHp : hpMax;
  const hpEndB = other === "B" ? targetHp : hpMax;
  return makeShowcaseFight({
    fightId: `debug:vfx:${key}:${side}`,
    sideA: makeShowcaseLook("A", { name: "Lăng Hồng Tiêu", hp_max: hpMax, qi_max: qiMax, hp_end: hpEndA, cast_key: "lang_hong_tieu", root_elements: ["hoa", "loi"] }),
    sideB: makeShowcaseLook("B", {
      name: isTrib ? "Huyền Băng Lôi Kiếp" : "Sở Ngọc Hồ", hp_max: hpMax, qi_max: qiMax, hp_end: hpEndB,
      cast_key: isTrib ? null : "so_ngoc_ho", is_tribulation: isTrib, boss_id: isTrib ? "tk_huyen_bang_loi" : null, root_elements: ["bang", "thuy"],
    }),
    builder: rb, durationMs: endMs + 400, winCode: side, ending: 1,
  });
}

/** 7. `ward <raise|absorb|crack|shatter|clear> [A|B] [ward_id]`: live ward state audition. */
export function buildSingleWardPreviewFight(
  _bundle: DebugConsoleBundle,
  action: "raise" | "absorb" | "crack" | "shatter" | "clear",
  side: "A" | "B" = "A",
  rawWardId = "Golden Bell (Kim Chung Tráo)",
): FightPlaybackView {
  const wardId = rawWardId.trim() || "Golden Bell (Kim Chung Tráo)";
  const attacker: "A" | "B" = side === "A" ? "B" : "A";
  const hpMax = 24_000;
  const qiMax = 12_000;
  let hpA = hpMax;
  let hpB = hpMax;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiMax);
  rb.pulse(0, "B", hpB, qiMax);
  rb.wardRaise(200, side, wardId, 2000, 10_000, 0, 2000, 1);

  if (action === "absorb") {
    rb.hit(1100, attacker, side, "answering-cut", { raw: 500, post: 0, targetHp: hpMax, targetQi: qiMax, actorHp: hpMax, actorQi: qiMax, soaked: 500 });
    rb.hit(2400, attacker, side, "answering-cut", { raw: 450, post: 0, targetHp: hpMax, targetQi: qiMax, actorHp: hpMax, actorQi: qiMax, soaked: 450 });
  } else if (action === "crack") {
    rb.hit(1000, attacker, side, "anvil-blow", { raw: 1550, post: 0, targetHp: hpMax, targetQi: qiMax, actorHp: hpMax, actorQi: qiMax, soaked: 1550 });
  } else if (action === "shatter") {
    if (side === "A") hpA -= 400;
    else hpB -= 400;
    const targetHp = side === "A" ? hpA : hpB;
    const actorHp = attacker === "A" ? hpA : hpB;
    rb.hit(1100, attacker, side, "corona-lance-of-totality", { raw: 2400, post: 400, targetHp, targetQi: qiMax, actorHp, actorQi: qiMax, soaked: 2000, crit: true });
  } else if (action === "clear") {
    rb.wardRaise(1400, side, wardId, 0, -1, 0, 2000, 0);
  }
  rb.pulse(4600, "A", hpA, qiMax);
  rb.pulse(4600, "B", hpB, qiMax);

  return makeShowcaseFight({
    fightId: `debug:ward:${action}:${side}`,
    sideA: makeShowcaseLook("A", { name: "Lăng Hồng Tiêu", hp_max: hpMax, qi_max: qiMax, hp_end: hpA, cast_key: "lang_hong_tieu", ward_style_hint: side === "A" ? "brass_bell" : null }),
    sideB: makeShowcaseLook("B", { name: "Sở Ngọc Hồ", hp_max: hpMax, qi_max: qiMax, hp_end: hpB, cast_key: "so_ngoc_ho", ward_style_hint: side === "B" ? "tortoise_shell" : null }),
    builder: rb, durationMs: 5000, winCode: "A", ending: 1,
  });
}

/** 8. `vfx_flipbook <path> [cols] [rows] [A|B] [duration_ms]`: live flipbook texture audition. */
export function buildFlipbookPreviewFight(
  rawPath: string,
  cols = 4,
  rows = 4,
  side: "A" | "B" = "A",
  durationMs = 1200,
): { readonly playback: FightPlaybackView; readonly customVfxRecipe: CustomFlipbookVfxSpec } {
  let cleanPath = rawPath.trim();
  if (cleanPath.startsWith("res://")) cleanPath = `/${cleanPath.slice("res://".length)}`;
  if (!cleanPath.startsWith("/") && !cleanPath.startsWith("http")) cleanPath = `/${cleanPath}`;
  const dur = Math.max(250, Math.min(10_000, Math.round(durationMs)));
  const key = "debug_flipbook_preview";
  const other: "A" | "B" = side === "A" ? "B" : "A";
  const hpMax = 30_000;
  const qiMax = 10_000;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpMax, qiMax);
  rb.pulse(0, "B", hpMax, qiMax);
  rb.art(500, side, key, 0, hpMax, qiMax, key);
  rb.hit(500, side, other, key, { raw: 1200, post: 1200, targetHp: hpMax - 1200, targetQi: qiMax, actorHp: hpMax, actorQi: qiMax, vfxKey: key });
  rb.art(500 + dur + 600, side, key, 0, hpMax, qiMax, key);
  rb.hit(500 + dur + 600, side, other, key, { raw: 1200, post: 1200, targetHp: hpMax - 2400, targetQi: qiMax, actorHp: hpMax, actorQi: qiMax, vfxKey: key });
  const endMs = 500 + (dur + 600) * 2 + 800;
  const hpEndA = other === "A" ? hpMax - 2400 : hpMax;
  const hpEndB = other === "B" ? hpMax - 2400 : hpMax;
  rb.pulse(endMs, side, hpMax, qiMax);
  rb.pulse(endMs, other, hpMax - 2400, qiMax);

  return {
    playback: makeShowcaseFight({
      fightId: `debug:flipbook:${side}`,
      sideA: makeShowcaseLook("A", { name: "Lăng Hồng Tiêu", hp_max: hpMax, qi_max: qiMax, hp_end: hpEndA, cast_key: "lang_hong_tieu" }),
      sideB: makeShowcaseLook("B", { name: "Sở Ngọc Hồ", hp_max: hpMax, qi_max: qiMax, hp_end: hpEndB, cast_key: "so_ngoc_ho" }),
      builder: rb, durationMs: endMs + 400, winCode: side, ending: 1,
    }),
    customVfxRecipe: { key, flipbookPath: cleanPath, cols, rows, durationMs: dur, side },
  };
}
