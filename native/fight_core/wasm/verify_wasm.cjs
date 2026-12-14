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
const POWER_BASE = [100.0, 1000.0, 10000.0, 100000.0, 1000000.0];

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

function round3sf(x) {
  if (x <= 0 || !Number.isFinite(x)) return 0;
  const e = Math.floor(Math.log10(x));
  const scale = Math.pow(10, e - 2);
  return Math.round(x / scale) * scale;
}

function formulaEPowerNumber(rating, anchors, powerBase = POWER_BASE) {
  const n = anchors.length;
  if (n < 2 || powerBase.length < n) return 1;
  let rs = 0;
  for (let r = n - 2; r >= 0; r--) {
    if (anchors[r] <= rating) {
      rs = r;
      break;
    }
  }
  const denom = anchors[rs + 1] - anchors[rs];
  if (Math.abs(denom) < 1e-12) return 1;
  const raw = powerBase[rs] * Math.pow(10.0, (rating - anchors[rs]) / denom);
  const rounded = Math.round(round3sf(raw));
  return rounded < 1 ? 1 : rounded;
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

function extractFixtureSetup(doc) {
  const setup = doc.setup && typeof doc.setup === "object" ? { ...doc.setup } : {};
  if ("no_heal" in doc && !("no_heal" in setup)) setup.no_heal = Boolean(doc.no_heal);
  if ("tags" in doc && !("tags" in setup)) setup.tags = doc.tags;
  if ("start_health_share" in doc && !("start_health_share" in setup)) {
    setup.start_health_share = Number(doc.start_health_share);
  }
  if ("start_qi_share" in doc && !("start_qi_share" in setup)) {
    setup.start_qi_share = Number(doc.start_qi_share);
  }
  return setup;
}

function assertExactFightMatch(res, exp, fname, tol = 1e-12) {
  const expRes = exp.result;
  assert.equal(res.ok, true, `${fname}: run_fight failed: ${res.error}`);
  assert.equal(res.win, expRes.win, `${fname}: win mismatch (${res.win} vs ${expRes.win})`);
  assert.equal(res.t_ms, expRes.t_ms, `${fname}: t_ms mismatch (${res.t_ms} vs ${expRes.t_ms})`);
  for (const [sideKey, gotEnd] of [["A", res.a_end], ["B", res.b_end]]) {
    const wantEnd = expRes[sideKey];
    for (const field of ["hp", "qi", "hp_max", "qi_base", "dealt", "spent", "fat", "healed", "ward_paid"]) {
      assert.ok(
        approxEq(gotEnd[field], wantEnd[field], tol),
        `${fname}: ${sideKey}.${field} ${gotEnd[field]} vs ${wantEnd[field]}`
      );
    }
    assert.deepEqual(gotEnd.fired, wantEnd.fired, `${fname}: ${sideKey}.fired mismatch`);
    assert.equal(gotEnd.down, Boolean(wantEnd.down), `${fname}: ${sideKey}.down mismatch`);
  }
  const logErr = diffLog(res.plog, exp.rows, fname, tol);
  assert.equal(logErr, "", logErr);
}

async function main() {
  const tTotal0 = performance.now();
  const jsSize = fs.statSync(WASM_JS).size;
  const wasmSize = fs.statSync(WASM_BIN).size;
  console.log(`Artifacts: fight_core.js = ${jsSize.toLocaleString()} B, fight_core.wasm = ${wasmSize.toLocaleString()} B (${(wasmSize / 1024).toFixed(1)} KiB)`);
  assert.ok(wasmSize < 1024 * 1024, `fight_core.wasm (${wasmSize}) should be < 1 MiB`);

  const createFightCoreWasm = require(WASM_JS);

  // 0. Uninitialized-engine negative-path checks on a fresh WASM instance (no trap!)
  {
    const modUninit = await createFightCoreWasm();
    assert.equal(modUninit._fc_wasm_version(), 1, "uninit fc_wasm_version should be 1");
    const pObj = allocUtf8(modUninit, "{}");
    const rUninitFight = callJsonStr(modUninit, () => modUninit._fc_wasm_run_fight(pObj, 1, pObj, 1, 1, 1, 0, 0));
    const rUninitBench = callJsonStr(modUninit, () => modUninit._fc_wasm_benchmark_build(pObj, pObj, 1, 0, 1, 1));
    const rUninitRate = callJsonStr(modUninit, () => modUninit._fc_wasm_rate_build(pObj, pObj, 0, 2, 1));
    modUninit._fc_wasm_free(pObj);
    assert.equal(rUninitFight.ok, false, "uninit run_fight must return ok=false");
    assert.match(rUninitFight.error, /not initialized/i);
    assert.equal(rUninitBench.ok, false, "uninit benchmark_build must return ok=false");
    assert.match(rUninitBench.error, /not initialized/i);
    assert.equal(rUninitRate.ok, false, "uninit rate_build must return ok=false");
    assert.match(rUninitRate.error, /not initialized/i);

    const pBadConst = allocUtf8(modUninit, "{not valid json");
    const badInitRc = modUninit._fc_wasm_init(pBadConst, 0);
    modUninit._fc_wasm_free(pBadConst);
    assert.notEqual(badInitRc, 0, "fc_wasm_init must fail on malformed constants JSON");
    assert.ok(modUninit.UTF8ToString(modUninit._fc_wasm_last_error()).length > 0, "last_error populated on init fail");
    console.log("Uninitialized & bad-init error-path PASS (4/4 clean errors, 0 traps)");
  }

  const tLoad0 = performance.now();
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

  // Single Python helper batch: pack all tests/parity/expected/*.json via _native_pack AND compute compile_cases refs
  const expectedDir = path.join(PARITY_DIR, "expected");
  const expectedFiles = fs.readdirSync(expectedDir).filter((f) => f.endsWith(".json")).sort();
  assert.ok(expectedFiles.length >= 62, `expected >= 62 parity fixtures, found ${expectedFiles.length}`);
  const sampleIndices = [0, 1, 2, 10, 25, 50, 100, 158];

  const tPy0 = performance.now();
  const pyScript = `
import sys, json, glob, os
sys.path.insert(0, r'${path.join(REPO_ROOT, "tools", "design", "combat_sim")}')
import engine as E, _native_pack as NP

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

def dict_to_shield(s):
    return E.Shield(**{k: v for k, v in s.items() if k in E.Shield.__dataclass_fields__})

def dict_to_build(d):
    arts = [dict_to_art(a) for a in d.get('arts', [])]
    alt_arts = [dict_to_art(a) for a in d.get('alt_arts', [])]
    shields = [dict_to_shield(s) for s in d.get('shields', [])]
    d2 = {k: v for k, v in d.items() if k in E.Build.__dataclass_fields__}
    d2['arts'] = arts
    d2['shields'] = shields
    if 'alt_arts' in d:
        d2['alt_arts'] = alt_arts
    b = E.Build(**d2)
    for k in EXTRA_BUILD_ATTRS:
        if k in d:
            setattr(b, k, d[k])
    return b

packed_expected = {}
for p in sorted(glob.glob(os.path.join(r'${expectedDir}', '*.json'))):
    d = json.load(open(p, encoding='utf-8'))
    packed_expected[os.path.basename(p)] = {
        'a': NP.profile_to_dict(dict_to_build(d['a']), E),
        'b': NP.profile_to_dict(dict_to_build(d['b']), E),
    }

cases = json.load(open(r'${path.join(PARITY_DIR, "compile", "compile_cases.json")}', encoding='utf-8'))['cases']
typ = json.load(open(r'${path.join(DATA_DIR, "combat_reference_fighters.json")}', encoding='utf-8'))['fighters']['typical']
compile_refs = {}
for idx in ${JSON.stringify(sampleIndices)}:
    c = cases[idx]
    b_a = dict_to_build(c['build'])
    b_b = dict_to_build(typ[c['input'].get('realm', 0)])
    res = E.fight(b_a, b_b, seed=101+idx, order='fixed')
    compile_refs[str(idx)] = {
        'win': res['win'],
        't_ms': res['t_ms'],
        'a_hp': res['A'].hp,
        'b_hp': res['B'].hp,
        'a_dealt': res['A'].dealt,
        'b_dealt': res['B'].dealt,
        'a_ward_paid': res['A'].ward_paid,
    }

print(json.dumps({'packed_expected': packed_expected, 'compile_refs': compile_refs}))
`;
  const pyData = JSON.parse(
    execFileSync("python", ["-I", "-c", pyScript], { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 })
  );
  const tPyMs = performance.now() - tPy0;
  const packedExpected = pyData.packed_expected;
  const nativeRefs = pyData.compile_refs;
  console.log(`Python pack (62 expected) + compile_sim refs (${sampleIndices.length} cases): ${tPyMs.toFixed(1)} ms`);

  // 2a. Direct unpacked resolved-build normalizer parity (t1_* + t3_stacks_exact pipe-key stack_eff/stack_dur)
  const directNormalizerFiles = [
    "t1_mirror_qr.json",
    "t1_realm_gap.json",
    "t1_stall.json",
    "t1_hazards.json",
    "t3_stacks_exact.json",
  ];
  const tNorm0 = performance.now();
  for (const fname of directNormalizerFiles) {
    const exp = readJson(path.join(expectedDir, fname));
    const pA = allocUtf8(mod, JSON.stringify(exp.a));
    const pB = allocUtf8(mod, JSON.stringify(exp.b));
    const pSetup = allocUtf8(mod, JSON.stringify(extractFixtureSetup(exp)));
    const res = callJsonStr(mod, () =>
      mod._fc_wasm_run_fight(pA, 1, pB, 1, exp.seed, 1, pSetup, 1)
    );
    mod._fc_wasm_free(pA);
    mod._fc_wasm_free(pB);
    mod._fc_wasm_free(pSetup);
    assertExactFightMatch(res, exp, `direct:${fname}`, 1e-12);
  }
  console.log(`Direct resolved-build normalizer parity PASS (${directNormalizerFiles.length}/${directNormalizerFiles.length}, tol=1e-12): ${(performance.now() - tNorm0).toFixed(1)} ms`);

  // 2b. Full ALL chance-free tests/parity/expected/*.json bit-exact parity sweep + chancy deterministic smoke
  const tParity0 = performance.now();
  let chanceFreeCount = 0;
  let chancyCount = 0;
  let totalLogRows = 0;
  for (const fname of expectedFiles) {
    const exp = readJson(path.join(expectedDir, fname));
    const pk = packedExpected[fname];
    assert.ok(pk, `missing packed fixture for ${fname}`);
    const pA = allocUtf8(mod, JSON.stringify(pk.a));
    const pB = allocUtf8(mod, JSON.stringify(pk.b));
    const pSetup = allocUtf8(mod, JSON.stringify(extractFixtureSetup(exp)));

    if (exp.chance_free) {
      const res = callJsonStr(mod, () =>
        mod._fc_wasm_run_fight(pA, 1, pB, 1, exp.seed, 1, pSetup, 1)
      );
      mod._fc_wasm_free(pA);
      mod._fc_wasm_free(pB);
      mod._fc_wasm_free(pSetup);
      assertExactFightMatch(res, exp, fname, 1e-12);
      chanceFreeCount++;
      totalLogRows += res.plog.length;
    } else {
      // RNG-chance statistical fixtures (1000-seed statistical parity lives in combat_parity_test.gd):
      // verify clean execution + exact repeat determinism in WASM.
      const r1 = callJsonStr(mod, () => mod._fc_wasm_run_fight(pA, 1, pB, 1, 1001, 0, pSetup, 0));
      const r2 = callJsonStr(mod, () => mod._fc_wasm_run_fight(pA, 1, pB, 1, 1001, 0, pSetup, 0));
      mod._fc_wasm_free(pA);
      mod._fc_wasm_free(pB);
      mod._fc_wasm_free(pSetup);
      assert.equal(r1.ok, true, `${fname} (chancy smoke): run_fight failed: ${r1.error}`);
      assert.equal(r2.ok, true, `${fname} (chancy smoke repeat): run_fight failed: ${r2.error}`);
      assert.ok(r1.t_ms > 0 && Number.isFinite(r1.a_end.hp) && Number.isFinite(r1.b_end.hp), `${fname}: invalid end state`);
      assert.equal(r1.win, r2.win, `${fname}: chancy determinism win`);
      assert.equal(r1.t_ms, r2.t_ms, `${fname}: chancy determinism t_ms`);
      assert.equal(r1.a_end.hp, r2.a_end.hp, `${fname}: chancy determinism a_end.hp`);
      assert.equal(r1.b_end.hp, r2.b_end.hp, `${fname}: chancy determinism b_end.hp`);
      chancyCount++;
    }
  }
  const tParityMs = performance.now() - tParity0;
  assert.ok(chanceFreeCount >= 49, `expected >= 49 chance-free fixtures, tested ${chanceFreeCount}`);
  console.log(
    `Full parity sweep PASS: ${chanceFreeCount}/${chanceFreeCount} chance-free exact (tol=1e-12, ${totalLogRows.toLocaleString()} log rows) + ${chancyCount}/${chancyCount} chancy deterministic smoke (${expectedFiles.length}/${expectedFiles.length} total) in ${tParityMs.toFixed(1)} ms`
  );

  // 3. Build-file compiler parity against native Windows/Linux fight_core_py.dll via combat_sim
  const compileCases = readJson(path.join(PARITY_DIR, "compile", "compile_cases.json")).cases;
  const refFighters = readJson(path.join(DATA_DIR, "combat_reference_fighters.json")).fighters;
  const typicals = refFighters.typical;

  const tComp0 = performance.now();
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
  }
  console.log(`Compile+DLL parity PASS (${sampleIndices.length}/${sampleIndices.length} cases, diff<=1e-12): ${(performance.now() - tComp0).toFixed(1)} ms`);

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

  // 3c. Resolved-art extra_elements forwarding test (normalize_resolved_art -> unpack_art_base)
  {
    const makeExtraElemBuild = (extraEls) => {
      const b = JSON.parse(JSON.stringify(typicals[0]));
      b.crit = 0.0;
      b.evade = 0.0;
      b.effects = [
        {
          id: "extra_fire_trigger",
          on: "art_fired",
          filter: { element: "fire" },
          actions: [{ verb: "mod", arg: { L5: 0.75, for: 10.0 } }],
        },
      ];
      b.arts = [
        {
          name: "dual_metal_fire_slash",
          c: 1.5,
          cost: 0.0,
          cd: 2.0,
          element: "metal",
          dtype: "phys",
          extra_elements: extraEls,
        },
      ];
      return b;
    };
    const oppCtrl = JSON.parse(JSON.stringify(typicals[0]));
    oppCtrl.crit = 0.0;
    oppCtrl.evade = 0.0;

    const pWith = allocUtf8(mod, JSON.stringify(makeExtraElemBuild(["fire"])));
    const pWithout = allocUtf8(mod, JSON.stringify(makeExtraElemBuild([])));
    const pBadEl = allocUtf8(mod, JSON.stringify(makeExtraElemBuild(["nonexistent_elem"])));
    const pOppCtrl = allocUtf8(mod, JSON.stringify(oppCtrl));

    const rWith = callJsonStr(mod, () => mod._fc_wasm_run_fight(pWith, 1, pOppCtrl, 1, 707, 1, 0, 1));
    const rWithout = callJsonStr(mod, () => mod._fc_wasm_run_fight(pWithout, 1, pOppCtrl, 1, 707, 1, 0, 1));
    const rBadEl = callJsonStr(mod, () => mod._fc_wasm_run_fight(pBadEl, 1, pOppCtrl, 1, 707, 1, 0, 0));

    mod._fc_wasm_free(pWith);
    mod._fc_wasm_free(pWithout);
    mod._fc_wasm_free(pBadEl);
    mod._fc_wasm_free(pOppCtrl);

    assert.equal(rWith.ok, true, `extra_elements=["fire"] failed: ${rWith.error}`);
    assert.equal(rWithout.ok, true, `extra_elements=[] failed: ${rWithout.error}`);
    const firedWith = rWith.plog.some((row) => row[0] === "effect" && row[2] === "A" && row[3] === "extra_fire_trigger");
    const firedWithout = rWithout.plog.some((row) => row[0] === "effect" && row[2] === "A" && row[3] === "extra_fire_trigger");
    assert.equal(firedWith, true, "extra_elements=['fire'] must trigger fire-filtered art_fired effect");
    assert.equal(firedWithout, false, "control art without extra_elements must not trigger fire-filtered effect");
    assert.ok(
      rWith.a_end.dealt > rWithout.a_end.dealt,
      `extra_elements=['fire'] L5 buff should increase A dealt damage (with=${rWith.a_end.dealt} vs without=${rWithout.a_end.dealt})`
    );
    assert.equal(rBadEl.ok, false, "invalid extra_elements entry must be rejected by unpack_art_base");
    assert.match(rBadEl.error, /extra_element/i, `expected extra_element error, got: ${rBadEl.error}`);
    console.log(
      `Resolved-art extra_elements PASS: fire-filtered trigger fired=true (dealt=${rWith.a_end.dealt.toFixed(1)} vs ctrl ${rWithout.a_end.dealt.toFixed(1)}), invalid rejected cleanly`
    );
  }
  mod._fc_wasm_free(pOpp0);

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

  const pBld = allocUtf8(mod, r2BuildJson);
  const pTyp2 = allocUtf8(mod, r2TypicalJson);
  const bench1 = callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBld, pTyp2, 1, 2, 1, 42));
  assert.equal(bench1.ok, true, `1-fight benchmark failed: ${bench1.error}`);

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
  console.log(`1-fight benchmark latency: ${bench1.elapsed_ms.toFixed(2)} ms | 16-fight R2 benchmark: ${bench16a.elapsed_ms.toFixed(2)} ms (win_rate=${bench16a.win_rate.toFixed(3)})`);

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
  console.log(`16-fight Strong R2 benchmark PASS: wins=${benchStrong.wins}/16, hp_left=${benchStrong.avg_hp_left_pct.toFixed(1)}%, elapsed=${benchStrong.elapsed_ms.toFixed(2)} ms`);

  // 5. Elo + Formula E Power Rating parity & edge checks across R0, R2, R4 + weak negative-rung build + repeat determinism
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
  const realmChecks = [
    { realm: 0, nProbe: 4, minPow: 75, maxPow: 140 },
    { realm: 2, nProbe: 8, minPow: 9000, maxPow: 11500 },
    { realm: 4, nProbe: 4, minPow: 750000, maxPow: 1350000 },
  ];
  for (const rc of realmChecks) {
    const pTyp = allocUtf8(mod, JSON.stringify(typicals[rc.realm]));
    const rateA = callJsonStr(mod, () => mod._fc_wasm_rate_build(pTyp, pLad, rc.realm, rc.nProbe, 12345));
    const rateB = callJsonStr(mod, () => mod._fc_wasm_rate_build(pTyp, pLad, rc.realm, rc.nProbe, 12345));
    mod._fc_wasm_free(pTyp);

    assert.equal(rateA.ok, true, `rate_build(typical-r${rc.realm}) failed: ${rateA.error}`);
    assert.equal(rateA.realm, rc.realm, `typical-r${rc.realm}: realm mismatch`);
    assert.ok(Number.isFinite(rateA.rating), `typical-r${rc.realm}: non-finite rating`);
    assert.ok(Number.isFinite(rateA.power_number) && rateA.power_number >= 1, `typical-r${rc.realm}: invalid power_number`);
    const expPow = formulaEPowerNumber(rateA.rating, rankings.anchors, POWER_BASE);
    assert.equal(rateA.power_number, expPow, `typical-r${rc.realm}: Formula E power_number ${rateA.power_number} vs ${expPow}`);
    assert.ok(
      Math.abs(rateA.rating - rankings.anchors[rc.realm]) < 500,
      `typical-r${rc.realm} Elo ${rateA.rating} too far from anchor ${rankings.anchors[rc.realm]}`
    );
    assert.ok(
      rateA.power_number >= rc.minPow && rateA.power_number <= rc.maxPow,
      `typical-r${rc.realm} power_number ${rateA.power_number} outside [${rc.minPow}, ${rc.maxPow}]`
    );
    // Exact deterministic repeat consistency
    assert.equal(rateA.rating, rateB.rating, `typical-r${rc.realm}: repeat rating determinism`);
    assert.equal(rateA.power_number, rateB.power_number, `typical-r${rc.realm}: repeat power_number determinism`);
    assert.equal(rateA.fights, rateB.fights, `typical-r${rc.realm}: repeat fights determinism`);
    assert.deepEqual(rateA.probes, rateB.probes, `typical-r${rc.realm}: repeat probes determinism`);
    console.log(
      `Rate self-check [typical-r${rc.realm}]: Elo=${rateA.rating.toFixed(1)} (anchor=${rankings.anchors[rc.realm]}), Power=${rateA.power_number} (Formula E exact), fights=${rateA.fights}, elapsed=${rateA.elapsed_ms.toFixed(2)} ms`
    );
  }

  // Rich R2 build rating + repeat consistency
  const pBldRate = allocUtf8(mod, r2BuildJson);
  const rateBuildA = callJsonStr(mod, () => mod._fc_wasm_rate_build(pBldRate, pLad, 2, 4, 12345));
  const rateBuildB = callJsonStr(mod, () => mod._fc_wasm_rate_build(pBldRate, pLad, 2, 4, 12345));
  mod._fc_wasm_free(pBldRate);
  assert.equal(rateBuildA.ok, true, `rate_build(R2 build) failed: ${rateBuildA.error}`);
  assert.equal(rateBuildA.power_number, formulaEPowerNumber(rateBuildA.rating, rankings.anchors, POWER_BASE), "R2 build Formula E exact");
  assert.equal(rateBuildA.rating, rateBuildB.rating, "R2 build repeat rating determinism");
  assert.deepEqual(rateBuildA.probes, rateBuildB.probes, "R2 build repeat probes determinism");
  console.log(`Rate R2 build (n_probe=4): Elo=${rateBuildA.rating.toFixed(1)}, Power=${rateBuildA.power_number}, fights=${rateBuildA.fights}, elapsed=${rateBuildA.elapsed_ms.toFixed(2)} ms`);

  // Weak negative-rung R2 build edge check
  const weakNegRungBuild = {
    name: "Weak Core Formation Novice",
    realm: 2,
    layers: [10.0, 5.0, 5.0, 0.0, 0.0],
    n_body: 0.4,
    n_qi: 0.4,
    ward: { ws_base: 8.0 },
    arts: [{ lib: "flying-sword" }],
  };
  const pWeak = allocUtf8(mod, JSON.stringify(weakNegRungBuild));
  const rateWeakA = callJsonStr(mod, () => mod._fc_wasm_rate_build(pWeak, pLad, 2, 4, 12345));
  const rateWeakB = callJsonStr(mod, () => mod._fc_wasm_rate_build(pWeak, pLad, 2, 4, 12345));
  mod._fc_wasm_free(pWeak);
  assert.equal(rateWeakA.ok, true, `rate_build(weak R2) failed: ${rateWeakA.error}`);
  assert.ok(Number.isFinite(rateWeakA.rating), "weak R2 rating must be finite");
  assert.ok(rateWeakA.probes.some((pr) => pr[0] < 0), `weak R2 expected negative-rung probe, got ${JSON.stringify(rateWeakA.probes)}`);
  assert.ok(rateWeakA.rating < rankings.anchors[2], `weak R2 Elo ${rateWeakA.rating} should be below R2 anchor ${rankings.anchors[2]}`);
  assert.ok(rateWeakA.power_number >= 1 && rateWeakA.power_number < 10000, `weak R2 power_number ${rateWeakA.power_number} should be < 10000`);
  assert.equal(rateWeakA.power_number, formulaEPowerNumber(rateWeakA.rating, rankings.anchors, POWER_BASE), "weak R2 Formula E exact");
  assert.equal(rateWeakA.rating, rateWeakB.rating, "weak R2 repeat rating determinism");
  assert.deepEqual(rateWeakA.probes, rateWeakB.probes, "weak R2 repeat probes determinism");
  console.log(
    `Rate weak negative-rung R2 build PASS: Elo=${rateWeakA.rating.toFixed(1)}, Power=${rateWeakA.power_number} (Formula E exact), min_k=${Math.min(...rateWeakA.probes.map((p) => p[0]))}, fights=${rateWeakA.fights}`
  );

  // 6. Comprehensive negative-path / error-JSON checks (must return clean {ok: false}, zero WASM traps!)
  {
    const pBad = allocUtf8(mod, "{not valid json");
    const pEmptyObj = allocUtf8(mod, "{}");
    const pBlank = allocUtf8(mod, "");
    const pTyp0 = allocUtf8(mod, JSON.stringify(typicals[0]));
    const pBadRealmBuild = allocUtf8(mod, JSON.stringify({ realm: 99, layers: [10, 10, 10, 10, 10] }));
    const pNegRealmProf = allocUtf8(mod, JSON.stringify({ ...typicals[0], realm: -1 }));
    const pHiRealmProf = allocUtf8(mod, JSON.stringify({ ...typicals[0], realm: 99 }));

    const negCases = [
      ["malformed json (benchmark)", callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBad, pTyp0, 1, 0, 4, 1)), /json|parse/i],
      ["malformed json (rate_build)", callJsonStr(mod, () => mod._fc_wasm_rate_build(pBad, pLad, 0, 2, 1)), /json|parse/i],
      ["malformed json (run_fight)", callJsonStr(mod, () => mod._fc_wasm_run_fight(pBad, 1, pTyp0, 1, 1, 1, 0, 0)), /json|parse/i],
      ["malformed setup_json", callJsonStr(mod, () => mod._fc_wasm_run_fight(pTyp0, 1, pTyp0, 1, 1, 1, pBad, 0)), /setup_json/i],
      ["invalid realm=99 (benchmark)", callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBadRealmBuild, pTyp0, 1, 99, 2, 1)), /realm/i],
      ["invalid realm=99 (rate_build)", callJsonStr(mod, () => mod._fc_wasm_rate_build(pBadRealmBuild, pLad, 99, 2, 1)), /realm/i],
      ["invalid realm=-1 (run_fight)", callJsonStr(mod, () => mod._fc_wasm_run_fight(pNegRealmProf, 1, pTyp0, 1, 1, 1, 0, 0)), /realm/i],
      ["invalid realm=99 (run_fight)", callJsonStr(mod, () => mod._fc_wasm_run_fight(pHiRealmProf, 1, pTyp0, 1, 1, 1, 0, 0)), /realm/i],
      ["zero n_fights (benchmark)", callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pTyp0, pTyp0, 1, 0, 0, 1)), /n_fights/i],
      ["negative n_fights (benchmark)", callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pTyp0, pTyp0, 1, 0, -3, 1)), /n_fights/i],
      ["empty build '{}' (benchmark)", callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pEmptyObj, pTyp0, 1, 0, 1, 1)), /layers|required|compile/i],
      ["empty build '{}' (rate_build)", callJsonStr(mod, () => mod._fc_wasm_rate_build(pEmptyObj, pLad, 0, 2, 1)), /layers|required|compile/i],
      ["empty string '' (benchmark)", callJsonStr(mod, () => mod._fc_wasm_benchmark_build(pBlank, pTyp0, 1, 0, 1, 1)), /json|parse/i],
      ["empty ladder '{}' (rate_build)", callJsonStr(mod, () => mod._fc_wasm_rate_build(pTyp0, pEmptyObj, 0, 2, 1)), /anchors|ladder/i],
    ];

    mod._fc_wasm_free(pBad);
    mod._fc_wasm_free(pEmptyObj);
    mod._fc_wasm_free(pBlank);
    mod._fc_wasm_free(pTyp0);
    mod._fc_wasm_free(pBadRealmBuild);
    mod._fc_wasm_free(pNegRealmProf);
    mod._fc_wasm_free(pHiRealmProf);

    for (const [label, res, pat] of negCases) {
      assert.equal(res.ok, false, `${label}: expected ok=false, got ${JSON.stringify(res)}`);
      assert.ok(typeof res.error === "string" && res.error.length > 0, `${label}: expected non-empty error`);
      assert.match(res.error, pat, `${label}: unexpected error "${res.error}"`);
    }
    console.log(`Negative-path error-JSON PASS (${negCases.length}/${negCases.length} clean {ok:false} responses, 0 traps)`);
  }

  mod._fc_wasm_free(pLad);
  const totalMs = performance.now() - tTotal0;
  console.log(`\nALL WASM VERIFICATION CHECKS PASSED! (total=${totalMs.toFixed(1)} ms)`);
}

main().catch((err) => {
  console.error("VERIFICATION FAILED:", err);
  process.exit(1);
});
