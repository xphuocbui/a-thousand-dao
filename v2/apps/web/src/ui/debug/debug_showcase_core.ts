/**
 * Core showcase `FightPlaybackView` builders for the v2 Debug Console:
 * - `buildTier3ShowcaseFight` (4v4 curated Tier-2/3 arts with rigged Living Fighters)
 * - `buildDummyShowcaseFight` (`all|tier1|tier2|tier3|tier3_all|<element>`, 999M HP dummy + 1800 ward)
 * - `buildClashShowcaseFight` (4-wave 16v16 simultaneous crossfire + dual wards/companions + tribulation strike)
 * - `buildLivingDuelShowcaseFight` (any 2 of the 51 rigged fighters in `fighters.json`)
 * - `buildBeastShowcaseFight` (any of the 16 rigged spirit beasts in `fighters.json`)
 */

import type { FightPlaybackView } from "@ttd/bridge-types";
import { toLivingElementSlug, type DebugConsoleBundle } from "./debug_console_data.js";
import {
  DUMMY_ALL_CURATED,
  DUMMY_ELEMENTS,
  DUMMY_HP_MAX,
  DUMMY_QI_MAX,
  ShowcaseRowBuilder,
  makeShowcaseFight,
  makeShowcaseLook,
  prettySlugName,
  resolveArtId,
  resolveBeastKey,
  resolveFighterKey,
  tierCost,
  tierDamage,
} from "./debug_showcase_helpers.js";

export {
  DUMMY_ALL_CURATED,
  DUMMY_ELEMENTS,
  DUMMY_HP_MAX,
  DUMMY_QI_MAX,
  ShowcaseRowBuilder,
  makeShowcaseFight,
  makeShowcaseLook,
  prettySlugName,
  resolveArtId,
  resolveBeastKey,
  resolveFighterKey,
};

const CLASH_A_PREFERRED: ReadonlyArray<readonly [string, number]> = [
  ["answering-cut", 1], ["apricot-second-spring", 1], ["cloud-splitting-bolt", 1], ["cast-the-pearl", 1],
  ["ash-rebirth", 2], ["open-the-sky", 2], ["anvil-blow", 2], ["brimming-cup", 2], ["earth-mooring-drop", 2],
  ["earth-mountain-presses-sky", 3], ["metal-golden-coin-rain", 3], ["aftershock-slam", 3],
  ["wind-heron-takes-wing", 3], ["ambush-talisman", 3], ["blade-thousand-cut-return", 3], ["ash-feather-gale", 3],
];

const CLASH_B_PREFERRED: ReadonlyArray<readonly [string, number]> = [
  ["flint-volley", 1], ["a-thousand-sleeves", 2], ["black-ice-glaze", 1], ["bell-of-waking", 1],
  ["black-frost-seal", 2], ["crucible-guard", 2], ["blood-fed-pyre", 2], ["crescent-corona-arc", 2],
  ["the-chain-carries-it-down", 2], ["corona-lance-of-totality", 3], ["stilled-instant", 3],
  ["water-abyss-seal-descends", 3], ["penumbra-mirror-ward", 3], ["tribulation-seal", 3],
  ["umbral-eclipse-shroud", 3], ["soul-song-seal-thousand-string-dirge", 3],
];

/** 1. `fight tier3`: 4v4 curated Tier-2/3 showcase with rigged Living Fighters, wards, companions & KO. */
export function buildTier3ShowcaseFight(bundle: DebugConsoleBundle): FightPlaybackView {
  const aArts = ["a-thousand-sleeves", "corona-lance-of-totality", "blade-thousand-cut-return", "anvil-blow"]
    .map((id) => resolveArtId(id, bundle, 3));
  const bArts = ["black-frost-seal", "body-splitting-the-mountain", "ash-feather-gale", "aftershock-slam"]
    .map((id) => resolveArtId(id, bundle, 3));
  const hpMax = 20_000;
  const qiMax = 10_000;
  let hpA = hpMax;
  let qiA = qiMax;
  let hpB = hpMax;
  let qiB = qiMax;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiA);
  rb.pulse(0, "B", hpB, qiB);
  rb.wardRaise(200, "A", "Golden Bell (Kim Chung Tráo)", 2600, 14_000, 0, 2600, 1);
  rb.wardRaise(250, "B", "Black Tortoise Shell (Huyền Quy Giáp)", 2800, 14_000, 0, 2800, 1);

  const beats: ReadonlyArray<{ readonly t: number; readonly side: "A" | "B"; readonly art: string; readonly dmg: number; readonly soak: number; readonly crit?: boolean }> = [
    { t: 1000, side: "A", art: aArts[0] ?? "a-thousand-sleeves", dmg: 1800, soak: 1400 },
    { t: 2500, side: "B", art: bArts[0] ?? "black-frost-seal", dmg: 2000, soak: 1600 },
    { t: 4100, side: "A", art: aArts[1] ?? "corona-lance-of-totality", dmg: 3800, soak: 1400, crit: true },
    { t: 5700, side: "B", art: bArts[1] ?? "body-splitting-the-mountain", dmg: 3100, soak: 1000 },
    { t: 7400, side: "A", art: aArts[3] ?? "anvil-blow", dmg: 4600, soak: 0 },
    { t: 9000, side: "B", art: bArts[2] ?? "ash-feather-gale", dmg: 2600, soak: 0 },
    { t: 10_600, side: "B", art: bArts[3] ?? "aftershock-slam", dmg: 2800, soak: 0 },
    { t: 12_200, side: "A", art: aArts[2] ?? "blade-thousand-cut-return", dmg: 13_400, soak: 0, crit: true },
  ];

  for (const b of beats) {
    const post = Math.max(0, b.dmg - b.soak);
    if (b.side === "A") {
      qiA = Math.max(500, qiA - 240);
      hpB = Math.max(0, hpB - post);
      rb.art(b.t, "A", b.art, 240, hpA, qiA);
      rb.hit(b.t, "A", "B", b.art, {
        raw: b.dmg, post, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA,
        crit: b.crit, soaked: b.soak,
      });
      if (b.t === 4100) {
        rb.status(4200, "A", "B", "burn", 2, 10_500);
      }
    } else {
      qiB = Math.max(500, qiB - 240);
      hpA = Math.max(1200, hpA - post);
      rb.art(b.t, "B", b.art, 240, hpB, qiB);
      rb.hit(b.t, "B", "A", b.art, {
        raw: b.dmg, post, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB,
        crit: b.crit, soaked: b.soak,
      });
      if (b.t === 2500) {
        rb.status(2600, "B", "A", "frost", 2, 8500);
      } else if (b.t === 5700) {
        hpB = Math.max(0, hpB - 1400);
        rb.hit(6400, "A", "B", "water_dragon_seal", {
          raw: 1400, post: 1400, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA,
          hitKind: "companion", vfxKey: null,
        });
      }
    }
    if (b.t === 7400) {
      hpA = Math.max(1200, hpA - 900);
      rb.hit(8200, "B", "A", "bich_doc", {
        raw: 900, post: 900, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB,
        hitKind: "companion", vfxKey: null,
      });
    }
  }

  rb.down(13_100, "B", "down");
  rb.pulse(14_200, "A", hpA, qiA);
  rb.pulse(14_200, "B", 0, qiB);

  return makeShowcaseFight({
    fightId: "debug:tier3",
    sideA: makeShowcaseLook("A", {
      name: "Lăng Hồng Tiêu", element: "fire",
      hp_max: hpMax, qi_max: qiMax, hp_end: hpA, qi_end: qiA, dealt: 20_000, ward_paid: 2600,
      cast_key: "lang_hong_tieu", gender: "female", weapon_type: "sword",
      root_elements: ["hoa", "loi"], ward_style_hint: "brass_bell",
    }),
    sideB: makeShowcaseLook("B", {
      name: "Sở Ngọc Hồ", element: "ice",
      hp_max: hpMax, qi_max: qiMax, hp_end: 0, qi_end: qiB, dealt: 8800, ward_paid: 2800, down: true,
      cast_key: "so_ngoc_ho", gender: "female", weapon_type: "sword",
      root_elements: ["bang", "thuy"], ward_style_hint: "tortoise_shell",
    }),
    builder: rb, durationMs: 14_500, winCode: "A", ending: 0,
  });
}

/** 2. `fight dummy [mode]`: fires curated, tier-filtered, or element-filtered arts at a 999M HP Training Dummy. */
export function buildDummyShowcaseFight(bundle: DebugConsoleBundle, rawMode = "all"): FightPlaybackView {
  const mode = rawMode.trim().toLowerCase() || "all";
  let selected: string[];
  if (mode === "all") {
    selected = DUMMY_ALL_CURATED.filter((id) => id in bundle.vfxRecipes.arts);
  } else if (mode === "tier1" || mode === "tier2" || mode === "tier3" || mode === "tier3_all") {
    const targetTier = mode === "tier1" ? 1 : mode === "tier2" ? 2 : 3;
    const matches = bundle.artIds.filter((id) => (bundle.vfxRecipes.arts[id]?.tier ?? 1) === targetTier);
    selected = mode === "tier3_all" ? matches : matches.slice(0, 24);
  } else if (DUMMY_ELEMENTS.includes(mode)) {
    selected = bundle.artIds
      .filter((id) => (bundle.vfxRecipes.arts[id]?.element ?? "phys").toLowerCase() === mode)
      .slice(0, 24);
  } else {
    selected = DUMMY_ALL_CURATED.filter((id) => id in bundle.vfxRecipes.arts);
  }
  if (selected.length === 0) selected = bundle.artIds.slice(0, 12);

  const aHp = 40_000;
  let aQi = DUMMY_QI_MAX;
  let dummyHp = DUMMY_HP_MAX;
  let dummyWard = 1800;
  let dealt = 0;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", aHp, aQi);
  rb.pulse(0, "B", dummyHp, DUMMY_QI_MAX);
  rb.wardRaise(150, "B", "Golden Light Shield (Kim Quang Thuẫn)", 1800, 120_000, 0, 1800, 1);

  let curMs = 700;
  for (let i = 0; i < selected.length; i += 1) {
    const aid = selected[i] ?? "answering-cut";
    const rec = bundle.vfxRecipes.arts[aid];
    const tier = rec?.tier ?? 1;
    const cost = tierCost(tier);
    const dmg = tierDamage(tier, i);
    const soaked = dummyWard > 0 ? Math.min(dummyWard, dmg) : 0;
    const post = Math.max(0, dmg - soaked);
    dummyWard = Math.max(0, dummyWard - soaked);
    dummyHp = Math.max(1, dummyHp - post);
    aQi = Math.max(10_000, aQi - cost);
    dealt += post;

    rb.art(curMs, "A", aid, cost, aHp, aQi);
    if ((rec?.cast_role ?? "attack") === "attack") {
      rb.hit(curMs, "A", "B", aid, {
        raw: dmg, post, targetHp: dummyHp, targetQi: DUMMY_QI_MAX, actorHp: aHp, actorQi: aQi,
        crit: tier >= 3 && i % 3 === 0, soaked,
      });
    }
    curMs += 1350;
  }

  const endMs = Math.max(curMs + 800, 3200);
  rb.pulse(endMs, "A", aHp, aQi);
  rb.pulse(endMs, "B", dummyHp, DUMMY_QI_MAX);

  const elem = DUMMY_ELEMENTS.includes(mode) ? mode : "fire";
  return makeShowcaseFight({
    fightId: `debug:dummy:${mode}`,
    sideA: makeShowcaseLook("A", {
      name: `Lăng Hồng Tiêu (${mode.toUpperCase()})`, element: elem,
      hp_max: aHp, qi_max: DUMMY_QI_MAX, hp_end: aHp, qi_end: aQi, dealt,
      cast_key: "lang_hong_tieu", weapon_type: "sword", root_elements: [toLivingElementSlug(elem)],
    }),
    sideB: makeShowcaseLook("B", {
      name: "Training Dummy (Mộc Nhân Trụ)", element: "wood",
      portrait_path: "/assets/portraits/training_dummy.webp",
      hp_max: DUMMY_HP_MAX, qi_max: DUMMY_QI_MAX, hp_end: dummyHp, qi_end: DUMMY_QI_MAX,
      ward_paid: 1800 - dummyWard, cast_key: null, is_player: false, weapon_type: "none",
      root_elements: ["moc"], ward_style_hint: "brass_bell",
    }),
    builder: rb, durationMs: endMs + 400, winCode: "A", ending: 1,
  });
}

/** 3. `fight clash`: 4-wave 16v16 simultaneous crossfire with rigged Living Fighters, dual wards, companions & tribulation strike. */
export function buildClashShowcaseFight(bundle: DebugConsoleBundle): FightPlaybackView {
  const used = new Set<string>();
  const aIds = CLASH_A_PREFERRED.map(([id, tier]) => resolveArtId(id, bundle, tier, used));
  const bIds = CLASH_B_PREFERRED.map(([id, tier]) => resolveArtId(id, bundle, tier, used));

  let hpA = DUMMY_HP_MAX;
  let hpB = DUMMY_HP_MAX;
  let qiA = DUMMY_QI_MAX;
  let qiB = DUMMY_QI_MAX;
  let wardA = 2400;
  let wardB = 2400;
  let hitIdx = 0;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiA);
  rb.pulse(0, "B", hpB, qiB);
  rb.wardRaise(150, "A", "Golden Bell (Kim Chung Tráo)", 2400, 26_000, 0, 2400, 1);
  rb.wardRaise(200, "B", "Black Tortoise Shell (Huyền Quy Giáp)", 2400, 26_000, 0, 2400, 1);

  const fire = (tMs: number, side: "A" | "B", aid: string): void => {
    const tier = bundle.vfxRecipes.arts[aid]?.tier ?? 2;
    const cost = tierCost(tier);
    const dmg = tierDamage(tier, hitIdx++);
    if (side === "A") {
      const soak = wardB > 0 ? Math.min(wardB, dmg) : 0;
      wardB = Math.max(0, wardB - soak);
      const post = Math.max(0, dmg - soak);
      hpB = Math.max(1, hpB - post);
      qiA = Math.max(10_000, qiA - cost);
      rb.art(tMs, "A", aid, cost, hpA, qiA);
      rb.hit(tMs, "A", "B", aid, { raw: dmg, post, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: tier >= 3, soaked: soak });
    } else {
      const soak = wardA > 0 ? Math.min(wardA, dmg) : 0;
      wardA = Math.max(0, wardA - soak);
      const post = Math.max(0, dmg - soak);
      hpA = Math.max(1, hpA - post);
      qiB = Math.max(10_000, qiB - cost);
      rb.art(tMs, "B", aid, cost, hpB, qiB);
      rb.hit(tMs, "B", "A", aid, { raw: dmg, post, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, crit: tier >= 3, soaked: soak });
    }
  };

  // Wave 1..4 schedule
  const pairs: ReadonlyArray<readonly [number, number, number]> = [
    [800, 0, 0], [860, 1, 1], [2600, 2, 2], [2660, 3, 3],
    [5200, 4, 4], [5320, 5, 5], [8400, 6, 6], [8520, 7, 7], [10_200, 8, 8],
    [12_600, 9, 9], [14_400, 10, 10], [16_200, 11, 11], [17_200, 12, 12],
    [18_800, 13, 13], [18_890, 14, 14], [18_980, 15, 15],
    [22_500, 9, 9], [22_580, 14, 13],
  ];
  for (const [t, ia, ib] of pairs) {
    if (t === 8400) {
      hpB = Math.max(1, hpB - 1350);
      rb.hit(7000, "A", "B", "wolf_hound", { raw: 1350, post: 1350, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, hitKind: "companion", vfxKey: null });
      hpA = Math.max(1, hpA - 1250);
      rb.hit(7180, "B", "A", "thiet_khai", { raw: 1250, post: 1250, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, hitKind: "companion", vfxKey: null });
    }
    if (t === 12_600) {
      wardA = 2400;
      wardB = 2400;
      rb.wardRaise(12_000, "A", "cinder-veil", 2400, 26_000, 1, 2400, 1);
      rb.wardRaise(12_080, "B", "ice-glacier-shell", 2400, 26_000, 1, 2400, 1);
    }
    fire(t, "A", aIds[ia] ?? "answering-cut");
    fire(t + 40, "B", bIds[ib] ?? "flint-volley");
  }

  hpA = Math.max(1, hpA - 3600);
  rb.hit(23_000, "B", "A", "tribulation_strike", {
    raw: 3600, post: 3600, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, crit: true, vfxKey: "tribulation_strike",
  });
  rb.pulse(25_600, "A", hpA, qiA);
  rb.pulse(25_600, "B", hpB, qiB);

  return makeShowcaseFight({
    fightId: "debug:clash",
    sideA: makeShowcaseLook("A", {
      name: "Lăng Hồng Tiêu", element: "fire", hp_max: DUMMY_HP_MAX, qi_max: DUMMY_QI_MAX,
      hp_end: hpA, qi_end: qiA, dealt: 28_000, ward_paid: 4800,
      cast_key: "lang_hong_tieu", weapon_type: "sword", root_elements: ["hoa", "kim", "loi"], ward_style_hint: "brass_bell",
    }),
    sideB: makeShowcaseLook("B", {
      name: "Mạc Tam Phong", element: "thunder", hp_max: DUMMY_HP_MAX, qi_max: DUMMY_QI_MAX,
      hp_end: hpB, qi_end: qiB, dealt: 29_500, ward_paid: 4800,
      cast_key: "mac_tam_phong", gender: "male", weapon_type: "sword", root_elements: ["loi", "bang", "am"], ward_style_hint: "tortoise_shell",
    }),
    builder: rb, durationMs: 26_000, winCode: "A", ending: 1,
  });
}

/** 4. `fight living [fighterA] [fighterB]`: Living Fighters showcase supporting all 51 rigged fighters. */
export function buildLivingDuelShowcaseFight(
  bundle: DebugConsoleBundle,
  fighterAQuery?: string,
  fighterBQuery?: string,
): FightPlaybackView {
  const keyA = resolveFighterKey(fighterAQuery, bundle, "lang_hong_tieu");
  const keyB = resolveFighterKey(fighterBQuery, bundle, keyA === "so_ngoc_ho" ? "lang_hong_tieu" : "so_ngoc_ho");

  const hpMax = 18_000;
  const qiMax = 9000;
  let hpA = hpMax;
  let qiA = qiMax;
  let hpB = hpMax;
  let qiB = qiMax;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiA);
  rb.pulse(0, "B", hpB, qiB);
  rb.wardRaise(250, "A", "jade_lotus", 2200, 12_000, 0, 2200, 1);
  rb.wardRaise(300, "B", "ice-glacier-shell", 2400, 12_000, 0, 2400, 1);

  const a1 = resolveArtId("answering-cut", bundle, 1);
  const b1 = resolveArtId("black-frost-seal", bundle, 2);
  const a2 = resolveArtId("crescent-corona-arc", bundle, 2);
  const b2 = resolveArtId("stilled-instant", bundle, 3);
  const a3 = resolveArtId("blade-thousand-cut-return", bundle, 3);
  const a4 = resolveArtId("corona-lance-of-totality", bundle, 3);

  qiA -= 90;
  rb.art(950, "A", a1, 90, hpA, qiA);
  rb.hit(950, "A", "B", a1, { raw: 1400, post: 0, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, soaked: 1400 });

  qiB -= 120;
  rb.art(2200, "B", b1, 120, hpB, qiB);
  rb.hit(2200, "B", "A", b1, { raw: 1500, post: 0, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 1500 });
  rb.status(2300, "B", "A", "frost", 2, 7500);

  qiA -= 150;
  hpB = Math.max(0, hpB - 2400);
  rb.art(3600, "A", a2, 150, hpA, qiA);
  rb.hit(3600, "A", "B", a2, { raw: 3400, post: 2400, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, soaked: 1000, crit: true });
  rb.status(3700, "A", "B", "burn", 3, 9800);

  qiB -= 190;
  hpA = Math.max(2000, hpA - 4200);
  rb.art(5300, "B", b2, 190, hpB, qiB);
  rb.hit(5300, "B", "A", b2, { raw: 4900, post: 4200, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 700 });
  rb.status(5450, "B", "A", "bound", 1, 8600);

  qiA -= 220;
  hpB = Math.max(0, hpB - 7400);
  rb.art(7200, "A", a3, 220, hpA, qiA);
  rb.hit(7200, "A", "B", a3, { raw: 7400, post: 7400, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });

  qiA -= 260;
  rb.art(9200, "A", a4, 260, hpA, qiA);
  rb.hit(9200, "A", "B", a4, { raw: 8600, post: 8200, targetHp: 0, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });
  rb.down(10_000, "B", "down");
  rb.pulse(11_200, "A", hpA, qiA);
  rb.pulse(11_200, "B", 0, qiB);

  return makeShowcaseFight({
    fightId: `debug:living:${keyA}_vs_${keyB}`,
    sideA: makeShowcaseLook("A", {
      name: prettySlugName(keyA), element: "fire",
      hp_max: hpMax, qi_max: qiMax, hp_end: hpA, qi_end: qiA, dealt: 18_000, ward_paid: 2200,
      cast_key: keyA, weapon_type: "sword", root_elements: ["hoa", "loi"], ward_style_hint: "jade_lotus",
    }),
    sideB: makeShowcaseLook("B", {
      name: prettySlugName(keyB), element: "ice",
      hp_max: hpMax, qi_max: qiMax, hp_end: 0, qi_end: qiB, dealt: 4200, ward_paid: 2400, down: true,
      cast_key: keyB, weapon_type: "sword", root_elements: ["bang", "thuy"], ward_style_hint: "ice_crystal",
    }),
    builder: rb, durationMs: 11_600, winCode: "A", ending: 0,
  });
}

/** 5. `fight beast [id|random]`: Living Fighter vs any of the 16 rigged spirit beasts in `fighters.json`. */
export function buildBeastShowcaseFight(bundle: DebugConsoleBundle, beastQuery?: string): FightPlaybackView {
  const beastKey = resolveBeastKey(beastQuery, bundle, "bach_ho_vuong");
  const beastEl = bundle.fighters.bosses[beastKey]?.element ?? "metal";
  const hpMaxA = 20_000;
  const hpMaxB = 26_000;
  const qiMax = 10_000;
  let hpA = hpMaxA;
  let qiA = qiMax;
  let hpB = hpMaxB;
  let qiB = qiMax;

  const rb = new ShowcaseRowBuilder();
  rb.pulse(0, "A", hpA, qiA);
  rb.pulse(0, "B", hpB, qiB);
  rb.wardRaise(250, "A", "Golden Bell (Kim Chung Tráo)", 2800, 12_000, 0, 2800, 1);

  const a1 = resolveArtId("answering-cut", bundle, 1);
  const a2 = resolveArtId("corona-lance-of-totality", bundle, 3);
  const a3 = resolveArtId("blade-thousand-cut-return", bundle, 3);
  const b1 = resolveArtId("aftershock-slam", bundle, 3);
  const b2 = resolveArtId("anvil-blow", bundle, 2);

  qiA -= 110;
  hpB = Math.max(0, hpB - 4200);
  rb.art(900, "A", a1, 110, hpA, qiA);
  rb.hit(900, "A", "B", a1, { raw: 4200, post: 4200, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA });

  qiB -= 140;
  rb.art(2400, "B", b1, 140, hpB, qiB);
  rb.hit(2400, "B", "A", b1, { raw: 2800, post: 0, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, soaked: 2800 });

  qiA -= 240;
  hpB = Math.max(0, hpB - 8600);
  rb.art(4300, "A", a2, 240, hpA, qiA);
  rb.hit(4300, "A", "B", a2, { raw: 8600, post: 8600, targetHp: hpB, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });
  rb.status(4400, "A", "B", "burn", 2, 9500);

  qiB -= 160;
  hpA = Math.max(3000, hpA - 5200);
  rb.art(6200, "B", b2, 160, hpB, qiB);
  rb.hit(6200, "B", "A", b2, { raw: 5200, post: 5200, targetHp: hpA, targetQi: qiA, actorHp: hpB, actorQi: qiB, crit: true });

  qiA -= 260;
  rb.art(8200, "A", a3, 260, hpA, qiA);
  rb.hit(8200, "A", "B", a3, { raw: 13_400, post: 13_200, targetHp: 0, targetQi: qiB, actorHp: hpA, actorQi: qiA, crit: true });
  rb.down(9100, "B", "down");
  rb.pulse(10_200, "A", hpA, qiA);
  rb.pulse(10_200, "B", 0, qiB);

  return makeShowcaseFight({
    fightId: `debug:beast:${beastKey}`,
    sideA: makeShowcaseLook("A", {
      name: "Lăng Hồng Tiêu", element: "fire",
      hp_max: hpMaxA, qi_max: qiMax, hp_end: hpA, qi_end: qiA, dealt: hpMaxB, ward_paid: 2800,
      cast_key: "lang_hong_tieu", weapon_type: "sword", root_elements: ["hoa", "loi"], ward_style_hint: "brass_bell",
    }),
    sideB: makeShowcaseLook("B", {
      name: prettySlugName(beastKey), element: beastEl,
      hp_max: hpMaxB, qi_max: qiMax, hp_end: 0, qi_end: qiB, dealt: 5200, down: true,
      cast_key: null, is_player: false, is_beast: true, species: beastKey, boss_id: beastKey,
      weapon_type: "none", root_elements: [toLivingElementSlug(beastEl)],
    }),
    builder: rb, durationMs: 10_600, winCode: "A", ending: 0,
  });
}
