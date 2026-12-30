/**
 * T-011: Combat tab stat grouping, formation lay token, guard operator polarity, dynamic talisman cap,
 * Sample Spar payload and compiled-profile telemetry.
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
import type { CharacterView, Command, StatSheetRowDto } from "@ttd/bridge-types";
import type { WireCombatDamageLayer, WireCombatSustain } from "../src/ui/windows/character/combat_loadout_wire.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && /\.tsx?$/.test(url) && !url.includes("/node_modules/")) {
      const fileName = fileURLToPath(url);
      const out = ts.transpileModule(fs.readFileSync(fileName, "utf8"), {
        fileName,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const REPO = path.resolve(import.meta.dirname, "..", "..", "..", "..");
const { CharacterCombatTab } = await import("../src/ui/windows/character/CharacterCombatTab.js");
const { computeSustainTelemetry } = await import("../src/ui/windows/character/CharacterCombatSustainSection.js");
const { classifyCombatStatGroup } = await import("../src/ui/windows/character/combat_stat_groups.js");
const { buildSampleSparCommand, isFormationLaid, nextLayMode, resolveCombatTalismanCap } = await import(
  "../src/ui/windows/character/combat_loadout_wire.js"
);
const { GUARD_OPS, GUARD_PRESET_SPECS, serializeRustGuardExpr } = await import(
  "../src/ui/windows/character/character_guard_helpers.js"
);

const mkStat = (key: string, total: number, unit = "pct"): StatSheetRowDto => ({
  key, label: key, total, unit, breakdown: { label_key: key, total, steps: [] },
});

function makeChar(stats: StatSheetRowDto[], extra: Record<string, unknown> = {}): CharacterView {
  const base: CharacterView = {
    person_id: "p1", name: "Lâm Hàn", nickname: null, is_player: true, alive: true, age: 20, lifespan_max: 120,
    realm_index: 1, realm_name: "Foundation", stage: 0, level: 5, tu_vi: 0, dan_doc: 0, tam_ma: 0,
    sect_id: null, sect_name: null, sect_rank: null, location_id: null, location_name: null, balance_lt: 100,
    combat_rating: 100, stats, cong_phap: [], gear: [], traits: [], ties: [],
    formation: { preset_slot: "default", diagram_id: "truong_xa", diagram_name: "Trường Xà", slotted_arts: 2 },
    co_residing: false, known_manuals: [], plain_arts: [], qualified_variant_elems: [],
  };
  return { ...base, ...extra };
}

/** HTML of one stat group or drawer, up to the next group/drawer marker. */
function section(html: string, testId: string): string {
  const start = html.indexOf(`data-testid="${testId}"`);
  assert.ok(start >= 0, `missing ${testId}`);
  const rest = html.slice(start + 1);
  const end = rest.search(/data-testid="(combat-group-|character-other-stats|character-zero-modifiers)/);
  return end < 0 ? rest : rest.slice(0, end);
}

describe("T-011 stat grouping", () => {
  it("puts attack, pierce, shield and evade in their combat groups", () => {
    const want: Record<string, string | null> = {
      attack_pct: "offence", artifact_attack_pct: "offence", pierce_pct: "offence", resist_pen_pct: "offence",
      accuracy_pct: "offence", crit_chance_pct: "offence", art_speed_pct: "offence", convert_pct: "offence",
      damage_layer_l1: "offence", damage_layer_l2: "offence", damage_layer_l3: "offence", damage_layer_l4: "offence",
      damage_layer_l5: "offence", L1: null,
      defense_pct: "defence", body_shield_pct: "defence", evade_pct: "defence", block_rating: "defence",
      ward_pts: "defence", ward_efficiency_pct: "defence", soul_res_pct: "defence", companion_health_pct: "defence",
      khi_huyet_max: "sustain", linh_luc_on_crit_pct: "sustain", linh_luc_on_hit_pct: "sustain",
      leech_health_pct: "sustain", qi_burn_per_s: "sustain", healing_taken_pct: "sustain", than_thuc: "sustain", combat_talisman_cap: "sustain",
      fire_resist_pct: "resistances", resist_pct: "resistances", status_resist_pct: "resistances",
      cultivation_speed_pct: null, tu_vi_req: null, tu_vi_rate_season: null, ngo_tinh: null, linh_can_kim: null,
      alchemy_success: null, travel_speed_pct: null, pill_effect_pct: null, lifespan_pct: null, dan_doc_resist_pct: null,
      tam_ma_resist_pct: null, burn_life_available: null, combat_rating_provisional: null, sect_contribution: null,
      qi_deviation_pct: null, khi_dao_level: null, dao_points_unspent: null,
    };
    for (const [key, group] of Object.entries(want)) assert.equal(classifyCombatStatGroup(key), group, key);
  });

  it("puts no craft, cultivation or world label of the real stat catalogue in a combat group", () => {
    const raw = JSON.parse(fs.readFileSync(path.join(REPO, "assets/data/character_stat_labels.json"), "utf8")) as {
      labels: Record<string, unknown>;
    };
    const outside = Object.keys(raw.labels).filter((k) => classifyCombatStatGroup(k) === null).sort();
    assert.deepEqual(outside, [
      "alchemy_success", "alchemy_yield", "artifact_slots", "beast_slots", "bonus_slots", "breakthrough_chance",
      "can_cot", "co_duyen_pct", "cultivation_speed_pct", "cultivation_speed_per_element_pct", "dan_doc_decay",
      "dan_doc_no_penalty", "dan_doc_resist_pct", "dao_tam", "density_bonus", "field_plots", "free_slots",
      "herb_growth_pct", "khi_van", "lifespan_pct", "lifespan_years", "mi_luc", "mission_income_pct", "ngo_tinh",
      "pill_effect_pct", "pill_quality_chance", "qi_deviation_pct", "refine_grade_chance", "refining_furnace",
      "refining_success", "safe_failure", "single_artifact", "stealth", "talisman_altar", "talisman_ink_pct",
      "talisman_keep_pct", "talisman_success", "tam_ma_resist_pct", "taming_chance", "than_hon", "travel_speed_pct",
    ]);
  });

  it("renders the groups, and keeps non-combat stats in their own drawer", () => {
    const html = renderToStaticMarkup(createElement(CharacterCombatTab, {
      lang: "en",
      data: makeChar([
        mkStat("ngo_tinh", 60, "flat"), mkStat("cultivation_speed_pct", 12), mkStat("khi_huyet_max", 800, "flat"),
        mkStat("attack_pct", 25), mkStat("pierce_pct", 8), mkStat("body_shield_pct", 10), mkStat("evade_pct", 6),
        mkStat("fire_resist_pct", 15), mkStat("leech_health_pct", 0),
      ]),
    }));
    const offence = section(html, "combat-group-offence");
    const defence = section(html, "combat-group-defence");
    const sustain = section(html, "combat-group-sustain");
    const other = section(html, "character-other-stats");
    for (const k of ["attack_pct", "pierce_pct"]) assert.ok(offence.includes(`stat-row-${k}"`), k);
    for (const k of ["body_shield_pct", "evade_pct"]) assert.ok(defence.includes(`stat-row-${k}"`), k);
    assert.ok(sustain.includes('stat-row-khi_huyet_max"'));
    assert.equal((sustain.match(/stat-row-/g) ?? []).length, 1, "Sustain holds only the health row");
    for (const k of ["ngo_tinh", "cultivation_speed_pct"]) assert.ok(other.includes(`stat-row-${k}"`), k);
    assert.ok(section(html, "character-zero-modifiers").includes('stat-row-leech_health_pct"'));
  });
});

describe("T-011 formation lay token", () => {
  const rust = fs.readFileSync(path.join(REPO, "v2/crates/sim-session/src/actions/observer_diagrams.rs"), "utf8");

  it("only sends tokens the Rust handler accepts, with the right meaning", () => {
    const body = (fn: string): string => rust.slice(rust.indexOf(`fn ${fn}(`), rust.indexOf("\n}\n", rust.indexOf(`fn ${fn}(`)));
    const off = body("is_lay_off");
    const accepted = body("set_diagram_lay");
    assert.ok(accepted.includes(`"${nextLayMode(true)}"`) && off.includes(`"${nextLayMode(true)}"`), "off token carries");
    assert.ok(accepted.includes(`"${nextLayMode(false)}"`) && !off.includes(`"${nextLayMode(false)}"`), "on token lays");
  });

  it("round-trips the toggle and reads every carried token as off", () => {
    assert.equal(isFormationLaid(nextLayMode(true)), false);
    assert.equal(isFormationLaid(nextLayMode(false)), true);
    for (const m of ["off", "none", "unlaid", "disabled", "save"]) assert.equal(isFormationLaid(m), false, m);
    for (const m of ["auto", "always", "foreseen", "manual", undefined, null]) assert.equal(isFormationLaid(m), true, String(m));
  });
});

describe("T-011 guard operators", () => {
  const holds: Record<string, (v: number, c: number) => boolean> = {
    "<=": (v, c) => v <= c, "<": (v, c) => v < c, ">=": (v, c) => v >= c, ">": (v, c) => v > c,
  };

  /** Mirrors `parse_guard_clause` (first match of `<= >= == < >`) and `holds_one` for one clause. */
  function rustHolds(clause: string, v: number): boolean {
    const op = ["<=", ">=", "==", "<", ">"].find((o) => clause.includes(o)) ?? "";
    return holds[op]?.(v, Number(clause.split(op)[1])) ?? false;
  }

  it("fires a custom guard on the same side of the threshold as the chosen operator", () => {
    for (const op of GUARD_OPS) {
      for (const read of ["own.hp_share", "own.qi_share", "foe.hp_share"] as const) {
        const expr = serializeRustGuardExpr([{ read, op, value: 0.35 }], "AND");
        assert.equal(expr, `${read}${op}0.35`);
        for (const v of [0.2, 0.35, 0.5]) assert.equal(rustHolds(expr, v), holds[op]?.(v, 0.35), `${expr} at ${v}`);
      }
      assert.equal(serializeRustGuardExpr([{ read: "fight.time", op, value: 10 }], "AND"), `fight.time${op}10`);
    }
  });

  it("matches the Rust evaluator's operator table", () => {
    const src = fs.readFileSync(path.join(REPO, "v2/crates/sim-combat/src/effects/mod.rs"), "utf8");
    for (const arm of ["Le => v <= c.value", "Ge => v >= c.value", "Lt => v < c.value", "Gt => v > c.value"]) {
      assert.ok(src.includes(`CondOp::${arm}`), arm);
    }
  });

  it("Low Power fires at low Spiritual Power, as in v1, and every preset label matches its operator", () => {
    const low = GUARD_PRESET_SPECS.find((p) => p.id === "low_power");
    assert.equal(low?.ruleExpr, "own.qi_share<=0.50");
    assert.equal(rustHolds(low?.ruleExpr ?? "", 0.2), true);
    assert.equal(rustHolds(low?.ruleExpr ?? "", 0.9), false);
    const guards = fs.readFileSync(path.join(REPO, "v2/crates/sim-session/src/actions/refining_talisman_guards.rs"), "utf8");
    for (const p of GUARD_PRESET_SPECS) {
      assert.ok(guards.includes(`"${p.ruleExpr}"`), `${p.id} accepted by Rust`);
      for (const pred of p.predicates) {
        for (const label of [p.en, p.vi, p.zh]) assert.ok(label.includes(` ${pred.op} `) || label.includes(`(${pred.op} `) || label.includes(`（${pred.op} `), label);
      }
    }
  });
});

describe("T-011 talisman cap", () => {
  it("prefers the compiled cap from a view field or a stat row, else base stock plus the stat", () => {
    assert.deepEqual(resolveCombatTalismanCap(makeChar([], { combat_talisman_cap: 5 })), { cap: 5, authoritative: true });
    assert.deepEqual(resolveCombatTalismanCap(makeChar([mkStat("combat_talisman_cap", 4)])), { cap: 4, authoritative: true });
    assert.deepEqual(resolveCombatTalismanCap(makeChar([mkStat("talisman_stock", 2.9)])), { cap: 5, authoritative: false });
    assert.deepEqual(resolveCombatTalismanCap(makeChar([])), { cap: 3, authoritative: false });
    const cfg = JSON.parse(fs.readFileSync(path.join(REPO, "assets/data/crafting_talismans.json"), "utf8")) as { base_stock: number };
    assert.equal(cfg.base_stock, 3, "fallback mirrors base_stock");
  });

  it("shows the resolved cap in the pouch header", () => {
    const html = renderToStaticMarkup(createElement(CharacterCombatTab, { data: makeChar([], { combat_talisman_cap: 6 }), lang: "en" }));
    assert.match(html, /data-testid="char-talisman-cap">Combat 0\/6 · Phù Bảo 0\/1</);
  });
});

describe("T-011 Sample Spar payload", () => {
  it("carries the tier and the consumables switch", () => {
    const pure: Command = buildSampleSparCommand("typical", false, 77);
    assert.deepEqual(pure, {
      kind: "run_practice_fight", opponent_id: null, seed: "77", opponent_tier: "typical", exclude_consumables: true,
    });
    const prep = buildSampleSparCommand("top_end", true, 0);
    assert.equal(prep.opponent_tier, "top_end");
    assert.equal(prep.exclude_consumables, false);
    assert.equal(prep.seed, "1", "a zero seed is replaced");
  });
});

const mkLayer = (
  layer: string, value: number, cap: number, over: Partial<WireCombatDamageLayer> = {},
): WireCombatDamageLayer => ({ layer, value, soft_cap: null, cap, past_soft_cap: false, capped: false, ...over });

/** A full `CombatSustainDto` as `sim-api` serializes it, with caps from the live `combat_engine.json`. */
function mkSustain(over: Partial<WireCombatSustain> = {}): WireCombatSustain {
  return {
    passive_qi_regen_per_s: 8.2, art_qi_restore_per_s: 2.3, qi_regen_per_s: 10.5,
    art_qi_burn_per_s: 6, ward_qi_burn_per_s: 1.5, qi_burn_per_s: 7.5,
    net_qi_per_s: 3, dry_at_s: null, sustainable: true, art_speed_eff_pct: 18.5,
    cost_red_pct: 24, cost_red_cap_pct: 95, evade_pct: 12, evade_cap_pct: 40,
    crit_pct: 33, crit_cap_pct: 100, pierce_pct: 16, pierce_cap_pct: 75,
    reserved_pct: 15, reserve_cap_pct: 90,
    layers: [
      mkLayer("L1", 190, 350, { soft_cap: 180, past_soft_cap: true }),
      mkLayer("L2", 0, 300),
      mkLayer("L3", 42, 250),
      mkLayer("L4", 150, 150, { capped: true }),
      mkLayer("L5", 11.5, 100),
    ],
    ...over,
  };
}

const capOf = (c: CharacterView, id: string): { valuePct: number; capPct: number; capped: boolean } | null => {
  const cap = computeSustainTelemetry(c).caps.find((x) => x.id === id);
  return cap === undefined ? null : { valuePct: cap.valuePct, capPct: cap.capPct, capped: cap.capped };
};

/** Text of the element with this test id (it must hold text only). */
function textOf(html: string, testId: string): string {
  const m = new RegExp(`data-testid="${testId}"[^>]*>([^<]*)<`).exec(html);
  assert.ok(m, `missing ${testId}`);
  return m[1] ?? "";
}

const renderTab = (data: CharacterView): string =>
  renderToStaticMarkup(createElement(CharacterCombatTab, { data, lang: "en" }));

describe("T-011 telemetry without a compiled profile", () => {
  it("estimates from the stats, with the default ceilings", () => {
    const c = makeChar([
      mkStat("qi_burn_per_s", 22), mkStat("attack_pct", 25), mkStat("element_damage_pct", 5), mkStat("crit_mult_pct", 310),
    ]);
    const s = computeSustainTelemetry(c);
    assert.equal(s.qiBurnPerS, 22);
    assert.deepEqual(s.layers.map((l) => l.value), [25, 5, 160, 0, 0]);
    assert.deepEqual(s.layers.map((l) => l.cap), [400, 300, 250, 150, 100]);
    assert.deepEqual(s.caps.map((x) => x.capPct), [50, 60, 75, 65, 50]);
  });

  it("does not let a malformed combat_sustain through", () => {
    const stats = [mkStat("qi_burn_per_s", 22, "flat")];
    for (const bad of [{ qi_burn_per_s: Number.NaN }, { crit_cap_pct: -1 }, { dry_at_s: -2 }]) {
      const s = computeSustainTelemetry(makeChar(stats, { combat_sustain: mkSustain(bad) }));
      assert.equal(s.qiBurnPerS, 22, JSON.stringify(bad));
    }
    const badLayer = mkSustain({ layers: [mkLayer("L1", Number.NaN, 400), mkLayer("L2", 7, 300)] });
    const s = computeSustainTelemetry(makeChar([mkStat("damage_layer_l1", 9, "flat")], { combat_sustain: badLayer }));
    assert.deepEqual(s.layers.map((l) => l.value), [9, 7, 0, 0, 0]);
    assert.equal(s.qiBurnPerS, 7.5, "one bad layer keeps the rest of the profile");
  });
});

describe("T-011 RC-W4CL04-01 (F-01, P0): compiled damage layers", () => {
  const rawDamage = [mkStat("attack_pct", 25), mkStat("element_damage_pct", 5), mkStat("crit_mult_pct", 310)];

  const fixtureA = makeChar(
    [
      mkStat("qi_regen_per_s", 14, "flat"), mkStat("qi_burn_per_s", 22, "flat"), ...rawDamage,
      mkStat("final_damage_pct", 9), mkStat("true_damage_pct", 4),
    ],
    { combat_sustain: mkSustain() },
  );

  it("A: nested combat_sustain rates and layers win over conflicting stats, zero included", () => {
    const s = computeSustainTelemetry(fixtureA);
    assert.deepEqual(
      [s.qiRegenPerS, s.qiBurnPerS, s.netQiPerS, s.dryAtS, s.sustainable],
      [10.5, 7.5, 3, null, true],
    );
    assert.deepEqual(s.layers, [
      { layer: "L1", value: 190, softCap: 180, cap: 350, pastSoft: true, capped: false },
      { layer: "L2", value: 0, softCap: null, cap: 300, pastSoft: false, capped: false },
      { layer: "L3", value: 42, softCap: null, cap: 250, pastSoft: false, capped: false },
      { layer: "L4", value: 150, softCap: null, cap: 150, pastSoft: false, capped: true },
      { layer: "L5", value: 11.5, softCap: null, cap: 100, pastSoft: false, capped: false },
    ]);
  });

  it("A: the tab renders the compiled layers with their SOFT and CAP marks", () => {
    const html = renderTab(fixtureA);
    assert.equal(textOf(html, "sustain-layer-L1"), "L1: 190 / 350 [SOFT]");
    assert.equal(textOf(html, "sustain-layer-L2"), "L2: 0 / 300");
    assert.equal(textOf(html, "sustain-layer-L4"), "L4: 150 / 150 [CAP]");
  });

  it("B: without combat_sustain, the damage_layer_l1..l5 stat rows win over the raw damage stats", () => {
    const s = computeSustainTelemetry(makeChar(
      [
        ...rawDamage, mkStat("damage_layer_l1", 215, "flat"), mkStat("damage_layer_l2", 0, "flat"),
        mkStat("damage_layer_l3", 35, "flat"), mkStat("damage_layer_l4", 18, "flat"), mkStat("damage_layer_l5", 4, "flat"),
      ],
      { combat_sustain: null },
    ));
    assert.deepEqual(s.layers.map((l) => l.value), [215, 0, 35, 18, 4]);
    assert.equal(s.layers[0]?.pastSoft, true);
  });
});

describe("T-011 RC-W4CL04-02 (F-02, P1): compiled timing, keystones and caps", () => {
  it("A: sub-second dry time, art speed, NoEvade, CritCapTo and engine caps win over conflicting stats", () => {
    const c = makeChar(
      [
        mkStat("linh_luc_max", 200, "flat"), mkStat("qi_regen_per_s", 10, "flat"), mkStat("qi_burn_per_s", 20, "flat"),
        mkStat("qi_reserved_pct", 40), mkStat("art_speed_pct", 5), mkStat("evade_pct", 32), mkStat("crit_chance_pct", 55),
        mkStat("pierce_pct", 12), mkStat("qi_cost_reduction_pct", 55),
      ],
      {
        combat_sustain: mkSustain({
          passive_qi_regen_per_s: 0, art_qi_restore_per_s: 1.5, qi_regen_per_s: 1.5,
          art_qi_burn_per_s: 15, ward_qi_burn_per_s: 4.5, qi_burn_per_s: 19.5,
          net_qi_per_s: -18, dry_at_s: 0.7, sustainable: false, art_speed_eff_pct: 28.5,
          cost_red_pct: -12.5, evade_pct: 0, crit_pct: 42, crit_cap_pct: 35, pierce_pct: 75, reserved_pct: 55,
        }),
      },
    );
    const s = computeSustainTelemetry(c);
    assert.deepEqual(
      [s.qiRegenPerS, s.qiBurnPerS, s.netQiPerS, s.dryAtS, s.sustainable, s.artSpeedPct],
      [1.5, 19.5, -18, 0.7, false, 28.5],
    );
    assert.deepEqual(capOf(c, "cost_red"), { valuePct: -12.5, capPct: 95, capped: false });
    assert.deepEqual(capOf(c, "evade"), { valuePct: 0, capPct: 40, capped: false });
    assert.deepEqual(capOf(c, "crit"), { valuePct: 42, capPct: 35, capped: true });
    assert.deepEqual(capOf(c, "pierce"), { valuePct: 75, capPct: 75, capped: true });
    assert.deepEqual(capOf(c, "reserved"), { valuePct: 55, capPct: 90, capped: false });
    assert.match(renderTab(c), /Dry at ~0\.7s/);
  });

  it("B: a crit cap of 0 and a dry time of 0 are real values", () => {
    const c = makeChar([], {
      combat_sustain: mkSustain({ crit_pct: 15, crit_cap_pct: 0, net_qi_per_s: -5, dry_at_s: 0, sustainable: false }),
    });
    const s = computeSustainTelemetry(c);
    assert.deepEqual(capOf(c, "crit"), { valuePct: 15, capPct: 0, capped: true });
    assert.equal(s.dryAtS, 0);
    assert.equal(s.sustainable, false);
    assert.equal(textOf(renderTab(c), "sustain-cap-crit"), "Crit 15% / 0% [CAP]");
  });

  it("C: the estimated dry time leaves out reserved Qi and is not floored to one second", () => {
    const dry = (reserved: number, burn: number): number | null => computeSustainTelemetry(makeChar([
      mkStat("linh_luc_max", 100, "flat"), mkStat("qi_reserved_pct", reserved),
      mkStat("qi_regen_per_s", 2, "flat"), mkStat("qi_burn_per_s", burn, "flat"),
    ])).dryAtS;
    assert.equal(dry(40, 12), 6);
    assert.equal(dry(0, 202), 0.5);
    assert.equal(dry(40, 2), null);
  });
});

describe("T-011 Combat tab ARIA state", () => {
  it("exposes the preset tabs, the lay toggle and the open stat tile", () => {
    const html = renderTab(makeChar([mkStat("attack_pct", 25), mkStat("pierce_pct", 8)]));
    const tag = (id: string): string => new RegExp(`<button[^>]*data-testid="${id}"[^>]*>`).exec(html)?.[0] ?? "";
    assert.match(tag("char-combat-preset-foreseen"), /role="tab" aria-selected="true"/);
    assert.match(tag("char-combat-preset-ambush"), /role="tab" aria-selected="false"/);
    assert.match(tag("btn-lay-when-foreseen"), /aria-pressed="(true|false)"/);
    assert.match(tag("stat-row-attack_pct"), /aria-expanded="true"/);
    assert.match(tag("stat-row-pierce_pct"), /aria-expanded="false"/);
  });
});
