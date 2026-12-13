#!/usr/bin/env node
"use strict";

const assert = require("node:assert/strict");
const { execFileSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const { performance } = require("node:perf_hooks");

const REPO_ROOT = path.resolve(__dirname, "..", "..", "..");
const WASM_JS = path.join(REPO_ROOT, "site", "assets", "wasm", "fight_core.js");
const WASM_BIN = path.join(REPO_ROOT, "site", "assets", "wasm", "fight_core.wasm");
const DATA_DIR = path.join(REPO_ROOT, "assets", "data");
const PARITY_DIR = path.join(REPO_ROOT, "tests", "parity");

function readJson(p) {
  return JSON.parse(fs.readFileSync(p, "utf8"));
}

function allocUtf8(mod, str) {
  const bytes = mod.lengthBytesUTF8(str) + 1;
  const ptr = mod._fc_wasm_alloc(bytes);
  if (!ptr) throw new Error("fc_wasm_alloc returned null for " + bytes + " bytes");
  mod.stringToUTF8(str, ptr, bytes);
  return ptr;
}

function callJsonStr(mod, fn) {
  const ptr = fn();
  if (!ptr) {
    throw new Error("WASM returned null pointer: " + mod.UTF8ToString(mod._fc_wasm_last_error()));
  }
  try {
    return JSON.parse(mod.UTF8ToString(ptr));
  } finally {
    mod._fc_wasm_free_str(ptr);
  }
}

function approxEq(a, b, tol = 1e-11) {
  if (a === b) return true;
  const d = Math.abs(a - b);
  const scale = Math.max(1.0, Math.abs(a), Math.abs(b));
  return d <= tol * scale;
}

function diffLog(got, want, label, tol = 1e-11) {
  if (got.length !== want.length) {
    return `${label}: log length ${got.length} vs ${want.length}`;
  }
  for (let i = 0; i < got.length; i++) {
    const g = got[i];
    const w = want[i];
    // Council P0-1: native/WASM "hit" rows carry 4 trailing autopsy floats [is_crit, ward_sh, body_sh, ward_drain]
    // while Python _normalize_plog_row keeps the 11 canonical parity columns.
    const isExtendedHit = g[0] === "hit" && w[0] === "hit" && g.length === 15 && w.length === 11;
    if (!isExtendedHit && g.length !== w.length) {
      return `${label}[${i}]: row length ${g.length} vs ${w.length}`;
    }
    const cmpLen = isExtendedHit ? 11 : g.length;
    for (let j = 0; j < cmpLen; j++) {
      if (typeof g[j] === "number" && typeof w[j] === "number") {
        if (!approxEq(g[j], w[j], tol)) {
          return `${label}[${i}][${j}]: ${g[j]} vs ${w[j]} (diff=${Math.abs(g[j] - w[j])})`;
        }
      } else if (g[j] !== w[j]) {
        return `${label}[${i}][${j}]: ${JSON.stringify(g[j])} vs ${JSON.stringify(w[j])}`;
      }
    }
    if (isExtendedHit) {
      if (g[11] !== 0 && g[11] !== 1) {
        return `${label}[${i}][11]: invalid is_crit=${g[11]}`;
      }
      for (let j = 12; j < 15; j++) {
        if (typeof g[j] !== "number" || !Number.isFinite(g[j]) || g[j] < -1e-9) {
          return `${label}[${i}][${j}]: invalid autopsy value=${g[j]}`;
        }
      }
    }
  }
  return "";
}

async function main() {
  const jsSize = fs.statSync(WASM_JS).size;
  const wasmSize = fs.statSync(WASM_BIN).size;
  console.log(`Artifacts: fight_core.js = ${jsSize.toLocaleString()} B, fight_core.wasm = ${wasmSize.toLocaleString()} B (${(wasmSize / 1024).toFixed(1)} KiB)`);
  assert.ok(wasmSize < 1024 * 1024, `fight_core.wasm (${wasmSize}) should be < 1 MiB`);

  const tLoad0 = performance.now();
  const createFightCoreWasm = require(WASM_JS);
  const mod = await createFightCoreWasm();
  const tLoadMs = performance.now() - tLoad0;
  console.log(`WASM instantiate: ${tLoadMs.toFixed(2)} ms`);

  assert.equal(mod._fc_wasm_version(), 1, "fc_wasm_version should be 1");

  // 1. Initialize with full real game data (combat_engine + combat_library + combat_effects + items_sets)
  const combatEngineText = fs.readFileSync(path.join(DATA_DIR, "combat_engine.json"), "utf8");
  const combatLibrary = readJson(path.join(DATA_DIR, "combat_library.json"));
  const combatEffects = readJson(path.join(DATA_DIR, "combat_effects.json"));
  const itemsSets = readJson(path.join(DATA_DIR, "items_sets.json"));
  const libraryText = JSON.stringify({
    combat_library: combatLibrary,
    combat_effects: combatEffects,
    items_sets: itemsSets,
  });

  const tInit0 = performance.now();
  const pConst = allocUtf8(mod, combatEngineText);
  const pLib = allocUtf8(mod, libraryText);
  const initRc = mod._fc_wasm_init(pConst, pLib);
  mod._fc_wasm_free(pConst);
  mod._fc_wasm_free(pLib);
  const tInitMs = performance.now() - tInit0;
  const initErr = mod.UTF8ToString(mod._fc_wasm_last_error());
  assert.equal(initRc, 0, `fc_wasm_init failed: ${initErr}`);
  console.log(`fc_wasm_init (2,188 effects + 615 arts + 661 items + sets): ${tInitMs.toFixed(2)} ms`);

  // 2. Bit-exact / 1e-12 parity against tests/parity/expected/t1_*.json
  const t1Files = ["t1_mirror_qr.json", "t1_realm_gap.json", "t1_stall.json", "t1_hazards.json"];
  for (const fname of t1Files) {
    const exp = readJson(path.join(PARITY_DIR, "expected", fname));
    const pA = allocUtf8(mod, JSON.stringify(exp.a));
    const pB = allocUtf8(mod, JSON.stringify(exp.b));
    const pSetup = allocUtf8(mod, JSON.stringify(exp.setup || {}));
    const res = callJsonStr(mod, () =>
      mod._fc_wasm_run_fight(pA, 1, pB, 1, exp.seed, 1, pSetup, 1)
    );
    mod._fc_wasm_free(pA);
    mod._fc_wasm_free(pB);
    mod._fc_wasm_free(pSetup);

    const expRes = exp.result;
    assert.equal(res.ok, true, `${fname}: run_fight failed: ${res.error}`);
    assert.equal(res.win, expRes.win, `${fname}: win mismatch`);
    assert.equal(res.t_ms, expRes.t_ms, `${fname}: t_ms mismatch`);
    assert.ok(approxEq(res.a_end.hp, expRes.A.hp, 1e-12), `${fname}: a_end.hp ${res.a_end.hp} vs ${expRes.A.hp}`);
    assert.ok(approxEq(res.b_end.hp, expRes.B.hp, 1e-12), `${fname}: b_end.hp ${res.b_end.hp} vs ${expRes.B.hp}`);
    assert.ok(approxEq(res.a_end.dealt, expRes.A.dealt, 1e-12), `${fname}: a_end.dealt mismatch`);
    assert.ok(approxEq(res.b_end.dealt, expRes.B.dealt, 1e-12), `${fname}: b_end.dealt mismatch`);
    assert.ok(approxEq(res.a_end.ward_paid, expRes.A.ward_paid, 1e-12), `${fname}: a_end.ward_paid mismatch`);
    assert.ok(approxEq(res.b_end.ward_paid, expRes.B.ward_paid, 1e-12), `${fname}: b_end.ward_paid mismatch`);
    const logErr = diffLog(res.plog, exp.rows, fname, 1e-12);
    assert.equal(logErr, "", logErr);
    console.log(`Parity PASS [${fname}]: win=${res.win}, t_ms=${res.t_ms}, log_rows=${res.plog.length}, max_tol=1e-12`);
  }

  // 3. Build-file compiler parity against native Windows/Linux fight_core_py.dll via combat_sim
  const compileCases = readJson(path.join(PARITY_DIR, "compile", "compile_cases.json")).cases;
  const refFighters = readJson(path.join(DATA_DIR, "combat_reference_fighters.json")).fighters;
  const typicals = refFighters.typical;

  const sampleIndices = [0, 1, 2, 10, 25, 158];
  const pyScript = `
import sys, json
sys.path.insert(0, r'${path.join(REPO_ROOT, "tools", "design", "combat_sim")}')
import engine as E
cases = json.load(open(r'${path.join(PARITY_DIR, "compile", "compile_cases.json")}', encoding='utf-8'))['cases']
typ = json.load(open(r'${path.join(DATA_DIR, "combat_reference_fighters.json")}', encoding='utf-8'))['fighters']['typical']
EXTRA_BUILD_ATTRS = (
    'diagram_always', 'formation_standing', 'base_lifespan', 'max_art_slots',
    'weapon_count', 'sword_count', 'incomplete_sets', 'qi_max_bonus_pct', 'untaught_variant_elem',
)
EXTRA_ART_ATTRS = ('is_common_rolled', 'has_user_guard', 'adapted_copy', 'extra_elements')
def dict_to_art(a):
    ea = E.Art(**{k: v for k, v in a.items() if k in E.Art.__dataclass_fields__})
    for k in EXTRA_ART_ATTRS:
        if k in a:
            setattr(ea, k, tuple(a[k]) if k == 'extra_elements' else a[k])
    return ea
def dict_to_build(d):
    arts = [dict_to_art(a) for a in d.get('arts', [])]
    alt_arts = [dict_to_art(a) for a in d.get('alt_arts', [])]
    d2 = {k: v for k, v in d.items() if k in E.Build.__dataclass_fields__}
    d2['arts'] = arts
    if 'alt_arts' in d:
        d2['alt_arts'] = alt_arts
    b = E.Build(**d2)
    for k in EXTRA_BUILD_ATTRS:
        if k in d:
            setattr(b, k, d[k])
    return b
out = {}
for idx in ${JSON.stringify(sampleIndices)}:
    c = cases[idx]
    b_a = dict_to_build(c['build'])
    b_b = dict_to_build(typ[c['input'].get('realm', 0)])
    res = E.fight(b_a, b_b, seed=101+idx, order='fixed')
    out[str(idx)] = {
        'win': res['win'],
        't_ms': res['t_ms'],
        'a_hp': res['A'].hp,
        'b_hp': res['B'].hp,
        'a_dealt': res['A'].dealt,
        'b_dealt': res['B'].dealt,
        'a_ward_paid': res['A'].ward_paid,
    }
print(json.dumps(out))
`;
  const nativeRefs = JSON.parse(execFileSync("python", ["-I", "-c", pyScript], { encoding: "utf8" }));

  for (const idx of sampleIndices) {
    const c = compileCases[idx];
    const opp = typicals[c.input.realm || 0];
    const pInput = allocUtf8(mod, JSON.stringify(c.input));
    const pOpp = allocUtf8(mod, JSON.stringify(opp));
    const rCompile = callJsonStr(mod, () => mod._fc_wasm_run_fight(pInput, 0, pOpp, 1, 101 + idx, 1, 0, 0));
    mod._fc_wasm_free(pInput);
    mod._fc_wasm_free(pOpp);

    const nref = nativeRefs[String(idx)];
    assert.equal(rCompile.ok, true, `${c.name}: compile run failed: ${rCompile.error}`);
    assert.equal(rCompile.win, nref.win, `${c.name}: win mismatch (${rCompile.win} vs ${nref.win})`);
    assert.equal(rCompile.t_ms, nref.t_ms, `${c.name}: t_ms mismatch (${rCompile.t_ms} vs ${nref.t_ms})`);
    assert.ok(approxEq(rCompile.a_end.hp, nref.a_hp, 1e-12), `${c.name}: a_end.hp ${rCompile.a_end.hp} vs ${nref.a_hp}`);
    assert.ok(approxEq(rCompile.b_end.hp, nref.b_hp, 1e-12), `${c.name}: b_end.hp ${rCompile.b_end.hp} vs ${nref.b_hp}`);
    assert.ok(approxEq(rCompile.a_end.dealt, nref.a_dealt, 1e-12), `${c.name}: a_end.dealt ${rCompile.a_end.dealt} vs ${nref.a_dealt}`);
    assert.ok(approxEq(rCompile.b_end.dealt, nref.b_dealt, 1e-12), `${c.name}: b_end.dealt ${rCompile.b_end.dealt} vs ${nref.b_dealt}`);
    assert.ok(approxEq(rCompile.a_end.ward_paid, nref.a_ward_paid, 1e-12), `${c.name}: a_end.ward_paid mismatch`);
    console.log(`Compile+DLL parity PASS [${c.name}]: win=${rCompile.win}, t_ms=${rCompile.t_ms}, a_hp=${rCompile.a_end.hp.toFixed(6)}, diff<=1e-12`);
  }

  // 3b. Resolved sim-build normalizer parity (guards, movements, steps, empower, null stack dur -> -1.0, counters array)
  const resolvedFeatureBuild = JSON.parse(JSON.stringify(typicals[0]));
  resolvedFeatureBuild.counters = [{ id: "mv_cnt", cap: 5 }, { id: "perm_gate", cap: 5 }];
  resolvedFeatureBuild.effects = [
    {
      id: "set_gate",
      on: "fight_start",
      actions: [{ verb: "counter", arg: { id: "perm_gate", set: 1 } }],
    },
  ];
  resolvedFeatureBuild.arts = [
    {
      name: "norm_feature_art",
      c: 1.5,
      cost: 0.0,
      cd: 1.0,
      element: "fire",
      dtype: "fire",
      buff: [2.0, null],
      debuff: [1.0, null],
      guards: [{ read: { side: 0, key: "counter", param: "perm_gate", window_ms: 0, what: "" }, op: ">=", value: 1 }],
      movements: [{ n: 1, do: [{ verb: "counter", arg: { id: "mv_cnt", add: 1 } }] }],
      movement_counter: "mv_cnt",
      steps: [{ unlock: [{ read: { side: 0, key: "counter", param: "perm_gate", window_ms: 0, what: "" }, op: ">=", value: 1 }], c_mult: 1.5 }],
      empower: [{ if: [{ read: { side: 0, key: "counter", param: "perm_gate", window_ms: 0, what: "" }, op: ">=", value: 1 }], c_mult: 2.0 }],
    },
  ];
  const pFeat = allocUtf8(mod, JSON.stringify(resolvedFeatureBuild));
  const pOpp0 = allocUtf8(mod, JSON.stringify(typicals[0]));
  const rFeat = callJsonStr(mod, () => mod._fc_wasm_run_fight(pFeat, 1, pOpp0, 1, 303, 1, 0, 1));
  mod._fc_wasm_free(pFeat);
  mod._fc_wasm_free(pOpp0);
  assert.equal(rFeat.ok, true, `resolvedFeatureBuild failed: ${rFeat.error}`);
  const permStackRow = rFeat.plog.find((row) => row[0] === "stacks" && row[2] === "A" && row[3] === "A" && row[4] === "fire");
  assert.ok(permStackRow, "expected permanent fire stack row from buff=[2.0, null]");
  assert.equal(permStackRow[6], -1, "null buff duration normalized to permanent -1 ms");
  const permDebuffRow = rFeat.plog.find((row) => row[0] === "stacks" && row[2] === "A" && row[3] === "B" && row[4] === "fire");
  assert.ok(permDebuffRow, "expected permanent fire debuff row from debuff=[1.0, null]");
  assert.equal(permDebuffRow[6], -1, "null debuff duration normalized to permanent -1 ms");
  assert.ok(rFeat.plog.some((row) => row[0] === "step" && row[3] === "norm_feature_art"), "expected step row");
  assert.ok(rFeat.plog.some((row) => row[0] === "empower" && row[3] === "norm_feature_art"), "expected empower row");
  assert.ok(rFeat.plog.some((row) => row[0] === "movement" && row[3] === "norm_feature_art"), "expected movement row");
  console.log("WASM resolved-build normalizer PASS: guards, movements, steps, empower, null->-1.0, counters array");

  // 4. Real 16-fight headless benchmark of a rich Core Formation (Realm 2) build vs Realm 2 Typical Dummy
  const r2BuildFile = {
    name: "Core Formation Sword Cultivator",
    realm: 2,
    layers: [140.0, 90.0, 80.0, 35.0, 20.0],
    n_body: 3.1,
    n_qi: 3.0,
    ward: { ws_base: 52.0 },
    arts: [
      { lib: "blade-thousand-cut-return" },
      { lib: "phantom-sword" },
      { lib: "triple-draw" },
      { lib: "flying-sword" },
    ],
    items: [
      "blade-thousand-cut-sword",
      "blade-edge-hiding-robe",
    ],
    modifiers: [
      { key: "attack_pct", value: 25.0 },
      { key: "crit_chance_pct", value: 12.0 },
      { key: "art_speed_pct", value: 14.0 },
    ],
    purity: { metal: 78.0, earth: 55.0 },
  };

  const r2BuildJson = JSON.stringify(r2BuildFile);
  const r2TypicalJson = JSON.stringify(typicals[2]);

  // Single-fight latency measurement
  const pBld = allocUtf8(mod, r2BuildJson);
  const pTyp2 = allocUtf8(mod, r2TypicalJson);
  const bench1 = callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBld, pTyp2, 1, 2, 1, 42));
  assert.equal(bench1.ok, true, `1-fight benchmark failed: ${bench1.error}`);

  // 16-fight benchmark + determinism check
  const bench16a = callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBld, pTyp2, 1, 2, 16, 42));
  const bench16b = callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBld, pTyp2, 1, 2, 16, 42));
  mod._fc_wasm_free(pBld);
  mod._fc_wasm_free(pTyp2);

  assert.equal(bench16a.ok, true, `16-fight benchmark failed: ${bench16a.error}`);
  assert.equal(bench16a.n_fights, 16);
  assert.equal(bench16a.wins + bench16a.losses + bench16a.draws + bench16a.timeouts + bench16a.flights, 16);
  assert.equal(bench16a.wins, bench16b.wins, "determinism wins");
  assert.equal(bench16a.avg_dps, bench16b.avg_dps, "determinism avg_dps");
  assert.equal(bench16a.avg_t_sec, bench16b.avg_t_sec, "determinism avg_t_sec");

  console.log(`1-fight benchmark latency: ${bench1.elapsed_ms.toFixed(2)} ms`);
  console.log(`16-fight benchmark (R2 build vs typical-r2):`, JSON.stringify({
    wins: bench16a.wins,
    losses: bench16a.losses,
    win_rate: Number(bench16a.win_rate.toFixed(4)),
    avg_dps: Number(bench16a.avg_dps.toFixed(2)),
    avg_taken_dps: Number(bench16a.avg_taken_dps.toFixed(2)),
    avg_t_sec: Number(bench16a.avg_t_sec.toFixed(2)),
    avg_hp_left_pct: Number(bench16a.avg_hp_left_pct.toFixed(2)),
    avg_dry_at_sec: bench16a.avg_dry_at_sec == null ? null : Number(bench16a.avg_dry_at_sec.toFixed(2)),
    dry_rate: Number(bench16a.dry_rate.toFixed(3)),
    avg_healed_ps: Number(bench16a.avg_healed_ps.toFixed(2)),
    avg_ward_paid_ps: Number(bench16a.avg_ward_paid_ps.toFixed(2)),
    elapsed_ms: Number(bench16a.elapsed_ms.toFixed(2)),
  }));

  // 4b. Strong winning R2 build with real set pieces & realistic stats vs typical-r2
  const r2StrongBuild = {
    name: "Core Formation Sword Master",
    realm: 2,
    layers: [220.0, 120.0, 110.0, 50.0, 25.0],
    n_body: 4.9,
    n_qi: 4.8,
    ward: { ws_base: 56.0, layers: [55.0, 55.0, 35.0, 15.0] },
    arts: [
      { lib: "blade-thousand-cut-return" },
      { lib: "phantom-sword" },
      { lib: "triple-draw" },
      { lib: "flying-sword" },
    ],
    items: [
      "blade-thousand-cut-sword",
      "blade-edge-hiding-robe",
      "blade-sword-intent-jade",
    ],
    modifiers: [
      { key: "attack_pct", value: 30.0 },
      { key: "crit_chance_pct", value: 15.0 },
      { key: "art_speed_pct", value: 16.0 },
      { key: "regen_bonus_pp", value: 4.0 },
    ],
    purity: { metal: 82.0, earth: 60.0 },
  };
  const pStrong = allocUtf8(mod, JSON.stringify(r2StrongBuild));
  const pTyp2b = allocUtf8(mod, r2TypicalJson);
  const benchStrong = callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pStrong, pTyp2b, 1, 2, 16, 42));
  mod._fc_wasm_free(pStrong);
  mod._fc_wasm_free(pTyp2b);
  assert.equal(benchStrong.ok, true, `strong R2 benchmark failed: ${benchStrong.error}`);
  assert.ok(benchStrong.wins > 0, `expected strong R2 build to win at least 1 fight, got wins=${benchStrong.wins}`);
  assert.ok(benchStrong.avg_hp_left_pct > 0, "expected positive avg_hp_left_pct for winning build");
  console.log(`16-fight benchmark (Strong R2 vs typical-r2):`, JSON.stringify({
    wins: benchStrong.wins,
    losses: benchStrong.losses,
    win_rate: Number(benchStrong.win_rate.toFixed(4)),
    avg_dps: Number(benchStrong.avg_dps.toFixed(2)),
    avg_taken_dps: Number(benchStrong.avg_taken_dps.toFixed(2)),
    avg_t_sec: Number(benchStrong.avg_t_sec.toFixed(2)),
    avg_hp_left_pct: Number(benchStrong.avg_hp_left_pct.toFixed(2)),
    avg_dry_at_sec: benchStrong.avg_dry_at_sec == null ? null : Number(benchStrong.avg_dry_at_sec.toFixed(2)),
    dry_rate: Number(benchStrong.dry_rate.toFixed(3)),
    elapsed_ms: Number(benchStrong.elapsed_ms.toFixed(2)),
  }));

  // 5. Elo + Formula E Power Rating check against real combat_rankings.json ladder
  const rankings = readJson(path.join(DATA_DIR, "combat_rankings.json"));
  const ladderPayload = JSON.stringify({
    anchors: rankings.anchors,
    ladders: rankings.ladders,
    k_max: rankings.k_max,
    k_min: rankings.k_min ?? -rankings.k_max,
    rung_div: rankings.rung_div,
    cold_step: rankings.cold_step,
    prior_games: rankings.prior_games,
    typical: typicals,
  });

  const pLad = allocUtf8(mod, ladderPayload);
  const pTyp2Self = allocUtf8(mod, r2TypicalJson);
  const rateSelf = callJsonStr(mod, () => mod._fc_wasm_rate_build(pTyp2Self, pLad, 2, 8, 12345));
  mod._fc_wasm_free(pTyp2Self);
  assert.equal(rateSelf.ok, true, `rate_build(typical-r2) failed: ${rateSelf.error}`);
  console.log(`Rate self-check [typical-r2]: Elo=${rateSelf.rating.toFixed(1)} (anchor=${rankings.anchors[2]}), Power=${rateSelf.power_number} (expected ~10000), fights=${rateSelf.fights}, elapsed=${rateSelf.elapsed_ms.toFixed(2)} ms`);
  assert.ok(Math.abs(rateSelf.rating - rankings.anchors[2]) < 500, `typical-r2 Elo too far from anchor: ${rateSelf.rating}`);
  assert.ok(rateSelf.power_number >= 9000 && rateSelf.power_number <= 11500, `typical-r2 power_number out of band: ${rateSelf.power_number}`);

  const pBldRate = allocUtf8(mod, r2BuildJson);
  const rateBuild = callJsonStr(mod, () => mod._fc_wasm_rate_build(pBldRate, pLad, 2, 4, 12345));
  mod._fc_wasm_free(pBldRate);
  mod._fc_wasm_free(pLad);
  assert.equal(rateBuild.ok, true, `rate_build(R2 build) failed: ${rateBuild.error}`);
  console.log(`Rate R2 build (n_probe=4): Elo=${rateBuild.rating.toFixed(1)}, Power=${rateBuild.power_number}, fights=${rateBuild.fights}, elapsed=${rateBuild.elapsed_ms.toFixed(2)} ms`);

  // 6. Malformed input graceful error check (no WASM trap!)
  const pBad = allocUtf8(mod, "{not valid json");
  const badRes = callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBad, pBad, 1, 0, 4, 1));
  mod._fc_wasm_free(pBad);
  assert.equal(badRes.ok, false);
  assert.ok(badRes.error.length > 0);
  console.log(`Error handling PASS: "${badRes.error}"`);

  console.log("\nALL WASM VERIFICATION CHECKS PASSED!");
}

main().catch((err) => {
  console.error("VERIFICATION FAILED:", err);
  process.exit(1);
});
