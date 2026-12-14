"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const WASM_BENCH_PATH = path.resolve(__dirname, "../../../site/planner/wasm_benchmark.js");
const WASM_BENCH_SRC = fs.readFileSync(WASM_BENCH_PATH, "utf8");

function makeSyntheticWasmLib() {
  return {
    combat_engine: { version: 1 },
    library: { arts: {} },
    ladder: { anchors: [0, 100, 200, 300, 400], ladders: [] },
    typical: [
      { name: "Typical R0", realm: 0 },
      { name: "Typical R1", realm: 1 },
      { name: "Typical R2", realm: 2 },
      { name: "Typical R3", realm: 3 },
      { name: "Typical R4", realm: 4 }
    ],
    reference_fighters: {
      typical: [
        { name: "Typical R0", realm: 0 },
        { name: "Typical R1", realm: 1 },
        { name: "Typical R2", realm: 2 },
        { name: "Typical R3", realm: 3 },
        { name: "Typical R4", realm: 4 }
      ],
      top_end: [
        { name: "TopEnd R0", realm: 0 },
        { name: "TopEnd R1", realm: 1 },
        { name: "TopEnd R2", realm: 2 }
      ],
      top_end_the_tu: [
        { name: "Body R0", realm: 0 }
      ]
    }
  };
}

function makeFakePlannerEngine() {
  const registered = new Map();
  return {
    registered,
    registerBenchmarkBackend(name, api) {
      registered.set(name, api);
    },
    toBuildFile(build) {
      return { name: build.name || "Test Build", realm: build.realm ?? 2 };
    },
    fromCast(castId, catalog) {
      const entry = catalog && catalog.castById ? catalog.castById.get(castId) : null;
      return entry ? { name: entry.name, realm: entry.realm } : null;
    }
  };
}

function createHarness(opts = {}) {
  const heap = new Map(); // ptr -> { size, text }
  const strHeap = new Map(); // ptr -> text
  let nextPtr = 100;
  let nextStrPtr = 10000;
  let allocCount = 0;
  let lastErrorText = "";
  let initCalls = 0;

  const allocStr = (text) => {
    const ptr = nextStrPtr++;
    strHeap.set(ptr, String(text));
    return ptr;
  };

  const fakeMod = {
    lengthBytesUTF8(str) {
      return Buffer.byteLength(String(str), "utf8");
    },
    _fc_wasm_alloc(bytes) {
      allocCount += 1;
      if (opts.failAllocAt && opts.failAllocAt === allocCount) {
        return 0;
      }
      if (opts.throwAllocAt && opts.throwAllocAt === allocCount) {
        throw new Error(`simulated alloc throw #${allocCount}`);
      }
      const ptr = nextPtr++;
      heap.set(ptr, { size: bytes, text: "" });
      return ptr;
    },
    stringToUTF8(str, ptr, maxBytes) {
      if (opts.throwStringToUTF8At && opts.throwStringToUTF8At === allocCount) {
        throw new Error(`simulated stringToUTF8 throw #${allocCount}`);
      }
      const rec = heap.get(ptr);
      assert.ok(rec, `stringToUTF8 called on unallocated ptr ${ptr}`);
      assert.ok(maxBytes <= rec.size, "stringToUTF8 buffer overflow");
      rec.text = String(str);
    },
    _fc_wasm_free(ptr) {
      assert.ok(heap.has(ptr), `invalid or double _fc_wasm_free(${ptr})`);
      heap.delete(ptr);
    },
    _fc_wasm_free_str(ptr) {
      assert.ok(strHeap.has(ptr), `invalid or double _fc_wasm_free_str(${ptr})`);
      strHeap.delete(ptr);
    },
    _fc_wasm_last_error() {
      return lastErrorText ? allocStr(lastErrorText) : 0;
    },
    UTF8ToString(ptr) {
      if (strHeap.has(ptr)) return strHeap.get(ptr);
      if (heap.has(ptr)) return heap.get(ptr).text;
      throw new Error(`UTF8ToString called on unknown ptr ${ptr}`);
    },
    _fc_wasm_init(pConst, pLib) {
      initCalls += 1;
      assert.ok(heap.has(pConst), "pConst not allocated");
      assert.ok(heap.has(pLib), "pLib not allocated");
      if (typeof opts.onInit === "function") {
        const rc = opts.onInit(initCalls, (msg) => {
          lastErrorText = msg;
        });
        if (rc !== 0) return rc;
      }
      return 0;
    },
    _fc_wasm_benchmark_build(pBuild, pTarget, targetIsProfile, realm, nFights, seed) {
      assert.ok(heap.has(pBuild), "pBuild not allocated");
      assert.ok(heap.has(pTarget), "pTarget not allocated");
      if (typeof opts.onBenchmark === "function") {
        const res = opts.onBenchmark({
          build: JSON.parse(heap.get(pBuild).text),
          target: JSON.parse(heap.get(pTarget).text),
          targetIsProfile,
          realm,
          nFights,
          seed,
          setError: (msg) => {
            lastErrorText = msg;
          }
        });
        if (res === null) return 0;
        return allocStr(typeof res === "string" ? res : JSON.stringify(res));
      }
      return allocStr(
        JSON.stringify({
          ok: true,
          n_fights: nFights,
          wins: Math.ceil(nFights / 2),
          losses: Math.floor(nFights / 2),
          draws: 0,
          timeouts: 0,
          flights: 0,
          win_rate: 0.5,
          raw_win_rate: 0.5,
          avg_dps: 1200,
          avg_taken_dps: 900,
          avg_t_sec: 14.5,
          avg_hp_left_pct: 42,
          avg_dry_at_sec: null,
          dry_rate: 0,
          avg_healed_ps: 50,
          avg_ward_paid_ps: 200,
          elapsed_ms: 4.2
        })
      );
    },
    _fc_wasm_rate_build(pBuild, pLadder, realm, nProbe, ratingSeed) {
      assert.ok(heap.has(pBuild), "pBuild not allocated");
      assert.ok(heap.has(pLadder), "pLadder not allocated");
      if (typeof opts.onRate === "function") {
        const res = opts.onRate({
          realm,
          nProbe,
          ratingSeed,
          setError: (msg) => {
            lastErrorText = msg;
          }
        });
        if (res === null) return 0;
        return allocStr(typeof res === "string" ? res : JSON.stringify(res));
      }
      return allocStr(
        JSON.stringify({
          ok: true,
          rating: 1450.5,
          power_number: 32100,
          fights: 8,
          elapsed_ms: 2.1
        })
      );
    }
  };

  // Clear lastErrorText strings from leak accounting since _fc_wasm_last_error returns static C buffer in Emscripten
  const staticErrPtrs = new Set();
  fakeMod._fc_wasm_last_error = () => {
    if (!lastErrorText) return 0;
    const ptr = nextStrPtr++;
    strHeap.set(ptr, lastErrorText);
    staticErrPtrs.add(ptr);
    return ptr;
  };

  const fakePE = makeFakePlannerEngine();
  const fakeLibJson = JSON.stringify(opts.wasmLib || makeSyntheticWasmLib());
  const createFightCoreWasm = async () => fakeMod;

  const customRequire = (reqPath) => {
    if (reqPath === "./engine.js") return fakePE;
    if (reqPath === "node:fs") {
      return {
        readFileSync: () => fakeLibJson
      };
    }
    if (reqPath === "node:path") return path;
    if (String(reqPath).endsWith("fight_core.js")) return createFightCoreWasm;
    throw new Error(`Unexpected require in test harness: ${reqPath}`);
  };

  const modObj = { exports: {} };
  const sandbox = {
    module: modObj,
    exports: modObj.exports,
    require: customRequire,
    __dirname: path.dirname(WASM_BENCH_PATH),
    __filename: WASM_BENCH_PATH,
    Buffer,
    URL,
    console,
    Promise,
    Number,
    Math,
    JSON,
    Error,
    String,
    Boolean,
    Array,
    Object
  };
  sandbox.globalThis = sandbox;
  vm.createContext(sandbox);
  vm.runInContext(WASM_BENCH_SRC, sandbox, { filename: WASM_BENCH_PATH });

  const assertZeroLeaks = () => {
    assert.strictEqual(heap.size, 0, `leaked WASM heap pointers: ${[...heap.keys()].join(", ")}`);
    const leakedStrs = [...strHeap.keys()].filter((p) => !staticErrPtrs.has(p));
    assert.strictEqual(leakedStrs.length, 0, `leaked WASM return string pointers: ${leakedStrs.join(", ")}`);
  };

  return {
    api: modObj.exports,
    fakePE,
    heap,
    strHeap,
    getAllocCount: () => allocCount,
    getInitCalls: () => initCalls,
    assertZeroLeaks
  };
}

test("happy path runs benchmark + rating with 0 leaked pointers", async () => {
  const h = createHarness();
  const res = await h.api.runBenchmark({ name: "Sword", realm: 2 }, {}, { targetKind: "typical", targetRealm: 2 });

  assert.strictEqual(res.ok, true);
  assert.strictEqual(res.targetKind, "typical");
  assert.strictEqual(res.targetCastId, "");
  assert.strictEqual(res.fallback, false);
  assert.strictEqual(res.rating, 1450.5);
  assert.strictEqual(res.power_number, 32100);
  assert.strictEqual(res.rating_fights, 8);
  assert.strictEqual(h.api.isReady(), true);
  h.assertZeroLeaks();
});

test("sequential allocation failures (#1..#5) and stringToUTF8 throw leak 0 WASM pointers", async () => {
  // Alloc sequence: #1 pConst, #2 pLib, #3 pBuild, #4 pTarget, #5 pLadder
  for (let failAt = 1; failAt <= 5; failAt++) {
    const h = createHarness({ failAllocAt: failAt });
    const res = await h.api.runBenchmark({ name: "Sword", realm: 2 }, {}, { includeRating: true });
    if (failAt <= 2) {
      assert.strictEqual(res.ok, false, `failAllocAt=${failAt} should fail init`);
      assert.strictEqual(res.errorCode, "init_failed");
      assert.strictEqual(h.api.isReady(), false);
    } else if (failAt <= 4) {
      assert.strictEqual(res.ok, false, `failAllocAt=${failAt} should fail benchmark`);
      assert.strictEqual(res.errorCode, "sim_failed");
    } else {
      // #5 pLadder failure is non-fatal for benchmark; rating becomes null, pBuild still freed
      assert.strictEqual(res.ok, true, "pLadder alloc failure should degrade gracefully to rating=null");
      assert.strictEqual(res.rating, null);
      assert.strictEqual(res.power_number, null);
      assert.strictEqual(res.rating_fights, 0);
    }
    h.assertZeroLeaks();
  }

  // Also test stringToUTF8 throwing on second allocation (pLib) and opponent allocation (pTarget)
  for (const throwAt of [2, 4]) {
    const h = createHarness({ throwStringToUTF8At: throwAt });
    const res = await h.api.runBenchmark({ name: "Sword", realm: 2 }, {});
    assert.strictEqual(res.ok, false);
    h.assertZeroLeaks();
  }
});

test("init retries cleanly after a failed init and leaks 0 pointers", async () => {
  const h = createHarness({
    onInit(attempt, setError) {
      if (attempt === 1) {
        setError("transient init failure");
        return -7;
      }
      return 0;
    }
  });

  const first = await h.api.runBenchmark({ name: "Sword", realm: 2 }, {});
  assert.strictEqual(first.ok, false);
  assert.strictEqual(first.errorCode, "init_failed");
  assert.match(first.errorDetail, /transient init failure/);
  assert.strictEqual(h.api.isReady(), false);
  h.assertZeroLeaks();

  const second = await h.api.runBenchmark({ name: "Sword", realm: 2 }, {});
  assert.strictEqual(second.ok, true);
  assert.strictEqual(h.api.isReady(), true);
  assert.strictEqual(h.getInitCalls(), 2);
  h.assertZeroLeaks();
});

test("handles null, invalid JSON, and ok:false returns from benchmark without leaking pointers", async () => {
  // 1. Null pointer return
  const hNull = createHarness({
    onBenchmark({ setError }) {
      setError("null bench ptr");
      return null;
    }
  });
  const rNull = await hNull.api.runBenchmark({ name: "Sword", realm: 2 }, {});
  assert.strictEqual(rNull.ok, false);
  assert.strictEqual(rNull.errorCode, "sim_failed");
  assert.match(rNull.errorDetail, /null bench ptr/);
  hNull.assertZeroLeaks();

  // 2. Invalid JSON return (returned string pointer MUST still be freed via _fc_wasm_free_str)
  const hBadJson = createHarness({
    onBenchmark() {
      return "{not valid json";
    }
  });
  const rBadJson = await hBadJson.api.runBenchmark({ name: "Sword", realm: 2 }, {});
  assert.strictEqual(rBadJson.ok, false);
  assert.strictEqual(rBadJson.errorCode, "sim_failed");
  hBadJson.assertZeroLeaks();

  // 3. Valid JSON with ok:false
  const hNotOk = createHarness({
    onBenchmark() {
      return { ok: false, error: "bad fighter spec" };
    }
  });
  const rNotOk = await hNotOk.api.runBenchmark({ name: "Sword", realm: 2 }, {});
  assert.strictEqual(rNotOk.ok, false);
  assert.strictEqual(rNotOk.errorCode, "sim_failed");
  assert.strictEqual(rNotOk.errorDetail, "bad fighter spec");
  hNotOk.assertZeroLeaks();
});

test("rating failure (null / invalid JSON / ok:false) preserves valid benchmark output and leaks 0 pointers", async () => {
  for (const mode of ["null", "bad_json", "not_ok"]) {
    const h = createHarness({
      onRate({ setError }) {
        if (mode === "null") {
          setError("rate null");
          return null;
        }
        if (mode === "bad_json") return "<<<broken>>>";
        return { ok: false, error: "ladder error" };
      }
    });
    const res = await h.api.runBenchmark({ name: "Sword", realm: 2 }, {}, { includeRating: true });
    assert.strictEqual(res.ok, true, `mode=${mode} should still return ok:true`);
    assert.strictEqual(res.rating, null);
    assert.strictEqual(res.power_number, null);
    assert.strictEqual(res.rating_fights, 0);
    assert.strictEqual(res.wins, 8);
    h.assertZeroLeaks();
  }
});

test("missing cast opponent falls back to typical and reports accurate fallback metadata", async () => {
  let capturedProfileFlag = null;
  let capturedTarget = null;
  const h = createHarness({
    onBenchmark({ targetIsProfile, target }) {
      capturedProfileFlag = targetIsProfile;
      capturedTarget = target;
      return {
        ok: true,
        n_fights: 8,
        wins: 5,
        losses: 3,
        win_rate: 0.625,
        raw_win_rate: 0.625,
        avg_dps: 1500,
        elapsed_ms: 3
      };
    }
  });

  const catalog = {
    castById: new Map([["rival_1", { name: "Thôi Khinh Hồng", realm: 4 }]])
  };

  // Missing cast ID -> falls back to typical
  const miss = await h.api.runBenchmark(
    { name: "Hero", realm: 2 },
    catalog,
    { targetKind: "cast", targetCastId: "nonexistent_npc", targetRealm: 2, nFights: 8 }
  );
  assert.strictEqual(miss.ok, true);
  assert.strictEqual(capturedProfileFlag, 1, "fallback must run as reference profile");
  assert.strictEqual(capturedTarget.name, "Typical R2");
  assert.strictEqual(miss.targetKind, "typical");
  assert.strictEqual(miss.targetCastId, "");
  assert.strictEqual(miss.targetName, "Typical R2");
  assert.strictEqual(miss.fallback, true);
  assert.strictEqual(miss.requestedTargetKind, "cast");
  assert.strictEqual(miss.requestedTargetCastId, "nonexistent_npc");
  assert.strictEqual(miss.wins, 5);
  h.assertZeroLeaks();

  // Existing cast ID -> runs cast rival with fallback: false
  const hit = await h.api.runBenchmark(
    { name: "Hero", realm: 2 },
    catalog,
    { targetKind: "cast", targetCastId: "rival_1", targetRealm: 2, nFights: 8 }
  );
  assert.strictEqual(hit.ok, true);
  assert.strictEqual(capturedProfileFlag, 0, "valid cast rival must run as compiled build_file");
  assert.strictEqual(hit.targetKind, "cast");
  assert.strictEqual(hit.targetCastId, "rival_1");
  assert.strictEqual(hit.targetName, "Thôi Khinh Hồng");
  assert.strictEqual(hit.targetRealm, 4);
  assert.strictEqual(hit.fallback, false);
  assert.strictEqual(hit.requestedTargetKind, undefined);
  assert.strictEqual(hit.requestedTargetCastId, undefined);
  h.assertZeroLeaks();
});
