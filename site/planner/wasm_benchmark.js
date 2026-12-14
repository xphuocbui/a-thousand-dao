/**
 * Cultivation World Compendium — Lazy Combat Simulation Backend (`fight_core.wasm`).
 *
 * Powers the Build Planner's "Combat Simulation" card ("Simulate 16 Duels").
 *
 * Dual-environment UMD module (Browser + Node.js) that lazily loads
 * `site/assets/wasm/fight_core.js` (+ `fight_core.wasm`) and `site/data/wasm_lib.json`
 * ONLY on first benchmark request, keeping initial Build Planner page load instant.
 *
 * Uses explicit Emscripten heap allocation (`_fc_wasm_alloc` / `stringToUTF8` /
 * `_fc_wasm_free` / `_fc_wasm_free_str`) so multi-megabyte combat libraries never
 * overflow the WASM stack.
 *
 * Auto-registers itself via `PlannerEngine.registerBenchmarkBackend("fight_core_wasm", api)`.
 */
(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    let pe = null;
    try {
      pe = require("./engine.js");
    } catch (_) {}
    const api = factory(pe, true);
    if (pe && typeof pe.registerBenchmarkBackend === "function") {
      pe.registerBenchmarkBackend("fight_core_wasm", api);
    }
    module.exports = api;
  } else {
    const pe = root.PlannerEngine || null;
    const api = factory(pe, false);
    root.WasmBenchmark = api;
    if (pe && typeof pe.registerBenchmarkBackend === "function") {
      pe.registerBenchmarkBackend("fight_core_wasm", api);
    }
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function (defaultPlannerEngine, isNodeEnv) {
  "use strict";

  // Player-facing copy only: no tooling, language or engine names.
  const FILE_PROTOCOL_MSG_EN = "Live duel simulation requires viewing over HTTP(S).";
  const FILE_PROTOCOL_MSG_VI = "Mô phỏng trận đấu trực tiếp cần mở trang qua HTTP(S).";
  const GENERIC_FAIL_EN = "The duel simulation could not run. Please try again.";
  const GENERIC_FAIL_VI = "Không thể chạy mô phỏng trận đấu. Vui lòng thử lại.";

  /** Opponent profiles with simulated reference fighters; any other Planner target kind duels "typical". */
  const SIM_PROFILE_KINDS = ["typical", "top_end", "top_end_the_tu"];

  /**
   * Map a Planner Target Profile kind (`baseline` | `typical` | `top_end` | `top_end_the_tu` | `custom` | `cast`)
   * onto the opponent kind the simulator can actually field.
   * @param {string} kind
   * @returns {string}
   */
  function normalizeTargetKind(kind) {
    const k = String(kind || "typical");
    if (k === "cast") return "cast";
    return SIM_PROFILE_KINDS.indexOf(k) >= 0 ? k : "typical";
  }

  // Capture base URL at script parse time in browsers for reliable relative asset resolution
  const _scriptSrc =
    !isNodeEnv && typeof document !== "undefined" && document.currentScript
      ? document.currentScript.src
      : "";

  let _initPromise = null;
  let _cached = null; // { mod, wasmLib, ladderJson }

  function resolvePlannerEngine(override) {
    if (override) return override;
    if (defaultPlannerEngine) return defaultPlannerEngine;
    if (typeof globalThis !== "undefined" && globalThis.PlannerEngine) return globalThis.PlannerEngine;
    return null;
  }

  function isFileProtocol() {
    if (isNodeEnv) return false;
    try {
      return typeof window !== "undefined" && window.location && window.location.protocol === "file:";
    } catch (_) {
      return false;
    }
  }

  function resolveBrowserUrl(relFromPlannerDir) {
    if (_scriptSrc) {
      try {
        return new URL(relFromPlannerDir, _scriptSrc).href;
      } catch (_) {}
    }
    return relFromPlannerDir;
  }

  function loadScriptOnce(url) {
    return new Promise((resolve, reject) => {
      if (typeof globalThis !== "undefined" && typeof globalThis.createFightCoreWasm === "function") {
        resolve(globalThis.createFightCoreWasm);
        return;
      }
      if (typeof document === "undefined") {
        reject(new Error("Cannot dynamically load script outside a browser document."));
        return;
      }
      const existing = document.querySelector('script[data-fc-wasm-loader="1"]');
      if (existing) {
        existing.addEventListener("load", () => resolve(globalThis.createFightCoreWasm), { once: true });
        existing.addEventListener("error", () => reject(new Error("Failed to load fight_core.js")), { once: true });
        return;
      }
      const s = document.createElement("script");
      s.src = url;
      s.async = true;
      s.dataset.fcWasmLoader = "1";
      s.onload = () => {
        if (typeof globalThis.createFightCoreWasm === "function") {
          resolve(globalThis.createFightCoreWasm);
        } else {
          reject(new Error("fight_core.js loaded but createFightCoreWasm factory was not found."));
        }
      };
      s.onerror = () => {
        if (s.parentNode) s.parentNode.removeChild(s);
        reject(new Error(`Failed to load ${url}`));
      };
      document.head.appendChild(s);
    });
  }

  function allocUtf8(mod, str) {
    const bytes = mod.lengthBytesUTF8(str) + 1;
    const ptr = mod._fc_wasm_alloc(bytes);
    if (!ptr) {
      throw new Error(`fc_wasm_alloc returned null for ${bytes} bytes`);
    }
    try {
      mod.stringToUTF8(str, ptr, bytes);
    } catch (err) {
      mod._fc_wasm_free(ptr);
      throw err;
    }
    return ptr;
  }

  function callJsonStr(mod, fn) {
    const ptr = fn();
    if (!ptr) {
      const errPtr = mod._fc_wasm_last_error();
      const errMsg = errPtr ? mod.UTF8ToString(errPtr) : "unknown WASM error";
      throw new Error(`WASM returned null pointer: ${errMsg}`);
    }
    try {
      return JSON.parse(mod.UTF8ToString(ptr));
    } finally {
      mod._fc_wasm_free_str(ptr);
    }
  }

  async function initRuntime() {
    if (_cached) return _cached;
    if (_initPromise) return _initPromise;

    _initPromise = (async () => {
      let createFightCoreWasm;
      let wasmLib;
      let wasmLocateDir = "";

      if (isNodeEnv) {
        const fs = require("node:fs");
        const path = require("node:path");
        const wasmJsPath = path.resolve(__dirname, "..", "assets", "wasm", "fight_core.js");
        const libJsonPath = path.resolve(__dirname, "..", "data", "wasm_lib.json");
        createFightCoreWasm = require(wasmJsPath);
        wasmLib = JSON.parse(fs.readFileSync(libJsonPath, "utf8"));
      } else {
        if (isFileProtocol()) {
          const err = new Error(FILE_PROTOCOL_MSG_EN);
          err.code = "file_protocol";
          err.messageVi = FILE_PROTOCOL_MSG_VI;
          throw err;
        }
        const wasmJsUrl = resolveBrowserUrl("../assets/wasm/fight_core.js");
        const wasmBinUrl = resolveBrowserUrl("../assets/wasm/fight_core.wasm");
        const libJsonUrl = resolveBrowserUrl("../data/wasm_lib.json");
        wasmLocateDir = wasmBinUrl;

        const [factoryFn, libResp] = await Promise.all([
          loadScriptOnce(wasmJsUrl),
          fetch(libJsonUrl, { cache: "default" })
        ]);
        if (!libResp.ok) {
          throw new Error(`Failed to fetch wasm_lib.json (HTTP ${libResp.status})`);
        }
        createFightCoreWasm = factoryFn;
        wasmLib = await libResp.json();
      }

      const modOpts = !isNodeEnv && wasmLocateDir
        ? {
            locateFile: (file) => (file.endsWith(".wasm") ? wasmLocateDir : file)
          }
        : {};
      const mod = await createFightCoreWasm(modOpts);

      const constJson = JSON.stringify(wasmLib.combat_engine);
      const libJson = JSON.stringify(wasmLib.library);
      let pConst = 0;
      let pLib = 0;
      let initRc = -1;
      try {
        pConst = allocUtf8(mod, constJson);
        pLib = allocUtf8(mod, libJson);
        initRc = mod._fc_wasm_init(pConst, pLib);
      } finally {
        if (pLib) mod._fc_wasm_free(pLib);
        if (pConst) mod._fc_wasm_free(pConst);
      }
      if (initRc !== 0) {
        const errPtr = mod._fc_wasm_last_error();
        const errMsg = errPtr ? mod.UTF8ToString(errPtr) : `rc=${initRc}`;
        throw new Error(`fc_wasm_init failed: ${errMsg}`);
      }

      const ladderJson = JSON.stringify(wasmLib.ladder);
      _cached = { mod, wasmLib, ladderJson };
      return _cached;
    })();

    try {
      return await _initPromise;
    } catch (err) {
      _initPromise = null;
      throw err;
    }
  }

  function isReady() {
    return Boolean(_cached);
  }

  async function ensureReady() {
    await initRuntime();
    return true;
  }

  /**
   * Simulate `nFights` full duels of a Planner build against an opponent in the real combat
   * engine, plus a ladder rating (Combat Power) for the build.
   *
   * @param {object} build   Planner build state
   * @param {object} catalog Planner catalog (from PlannerEngine.createCatalog)
   * @param {object} [opts]  { targetKind, targetRealm, targetCastId, nFights, seed, includeRating, nProbe, ratingSeed, plannerEngine }
   *   `targetKind` accepts any Planner Target Profile kind; see `normalizeTargetKind`.
   * @returns {Promise<object>} `{ ok, error, error_vi, errorCode?, n_fights, wins, losses, win_rate, avg_dps,
   *   avg_taken_dps, avg_t_sec, avg_hp_left_pct, avg_dry_at_sec, dry_rate, rating, power_number, ... }`.
   *   `error` / `error_vi` are player-facing; `errorDetail` carries the technical cause.
   */
  async function runBenchmark(build, catalog, opts) {
    const options = opts || {};
    const PE = resolvePlannerEngine(options.plannerEngine);
    if (!PE || typeof PE.toBuildFile !== "function") {
      return {
        ok: false,
        errorCode: "engine_missing",
        error: GENERIC_FAIL_EN,
        error_vi: GENERIC_FAIL_VI,
        errorDetail: "PlannerEngine.toBuildFile is unavailable."
      };
    }

    if (isFileProtocol()) {
      return {
        ok: false,
        errorCode: "file_protocol",
        error: FILE_PROTOCOL_MSG_EN,
        error_vi: FILE_PROTOCOL_MSG_VI
      };
    }

    let state;
    try {
      state = await initRuntime();
    } catch (err) {
      const isFile = Boolean(err && err.code === "file_protocol");
      return {
        ok: false,
        errorCode: err && err.code ? err.code : "init_failed",
        error: isFile ? FILE_PROTOCOL_MSG_EN : GENERIC_FAIL_EN,
        error_vi: isFile ? FILE_PROTOCOL_MSG_VI : GENERIC_FAIL_VI,
        errorDetail: err && err.message ? err.message : String(err)
      };
    }

    const { mod, wasmLib, ladderJson } = state;
    const realm = Math.max(0, Math.min(4, Math.round(Number(build && build.realm != null ? build.realm : 2))));
    const targetKind = normalizeTargetKind(options.targetKind);
    const targetRealm = Math.max(
      0,
      Math.min(4, Math.round(Number(options.targetRealm != null ? options.targetRealm : realm)))
    );
    const targetCastId = String(options.targetCastId || "").trim();
    const nFights = Math.max(1, Math.min(64, Math.round(Number(options.nFights || 16))));
    const seed = Number.isFinite(Number(options.seed)) ? Number(options.seed) : 42;
    const includeRating = options.includeRating !== false;
    const nProbe = Math.max(2, Math.min(16, Math.round(Number(options.nProbe || 4))));
    const ratingSeed = Number.isFinite(Number(options.ratingSeed)) ? Number(options.ratingSeed) : 12345;

    let buildFile;
    try {
      buildFile = PE.toBuildFile(build, catalog);
    } catch (err) {
      return {
        ok: false,
        errorCode: "build_compile_failed",
        error: GENERIC_FAIL_EN,
        error_vi: GENERIC_FAIL_VI,
        errorDetail: `Failed to compile Planner build: ${err && err.message ? err.message : String(err)}`
      };
    }

    // Resolve opponent (Cast Rival build_file vs Reference Fighter profile)
    let targetJson = "";
    let targetIsProfile = 1;
    let targetName = `typical-r${targetRealm}`;
    let resolvedTargetRealm = targetRealm;
    let resolvedTargetKind = targetKind;
    let fallback = false;
    let requestedTargetKind = "";
    let requestedTargetCastId = "";

    const rivalBuild =
      targetKind === "cast" && targetCastId && catalog && catalog.castById && catalog.castById.has(targetCastId)
        ? PE.fromCast(targetCastId, catalog)
        : null;

    if (rivalBuild) {
      const rivalFile = PE.toBuildFile(rivalBuild, catalog);
      targetJson = JSON.stringify(rivalFile);
      targetIsProfile = 0;
      targetName = rivalBuild.name || targetCastId;
      resolvedTargetRealm = rivalBuild.realm;
      resolvedTargetKind = "cast";
    } else {
      if (targetKind === "cast") {
        resolvedTargetKind = "typical";
        fallback = true;
        requestedTargetKind = "cast";
        requestedTargetCastId = targetCastId;
      }
      const refMap = wasmLib.reference_fighters || {};
      const refArr =
        (resolvedTargetKind === "top_end" && Array.isArray(refMap.top_end) && refMap.top_end) ||
        (resolvedTargetKind === "top_end_the_tu" && Array.isArray(refMap.top_end_the_tu) && refMap.top_end_the_tu) ||
        wasmLib.typical ||
        [];
      let prof = refArr[targetRealm];
      if (!prof && wasmLib.typical && wasmLib.typical[0]) {
        prof = wasmLib.typical[0];
        if (resolvedTargetKind !== "typical") {
          requestedTargetKind = requestedTargetKind || resolvedTargetKind;
          resolvedTargetKind = "typical";
          fallback = true;
        }
      }
      if (!prof) {
        return {
          ok: false,
          errorCode: "missing_profile",
          error: GENERIC_FAIL_EN,
          error_vi: GENERIC_FAIL_VI,
          errorDetail: `Missing opponent profile for ${resolvedTargetKind} realm ${targetRealm}.`
        };
      }
      targetJson = JSON.stringify(prof);
      targetIsProfile = 1;
      targetName = prof.name || `${resolvedTargetKind}-r${targetRealm}`;
      resolvedTargetRealm = prof.realm != null ? Number(prof.realm) : targetRealm;
    }

    const buildJson = JSON.stringify(buildFile);
    let pBuild = 0;
    let pTarget = 0;
    let benchRes = null;
    let rateRes = null;

    try {
      try {
        pBuild = allocUtf8(mod, buildJson);
        pTarget = allocUtf8(mod, targetJson);
        benchRes = callJsonStr(mod, () =>
          mod._fc_wasm_benchmark_build(pBuild, pTarget, targetIsProfile, realm, nFights, seed)
        );
      } catch (err) {
        return {
          ok: false,
          errorCode: "sim_failed",
          error: GENERIC_FAIL_EN,
          error_vi: GENERIC_FAIL_VI,
          errorDetail: err && err.message ? err.message : String(err)
        };
      } finally {
        if (pTarget) {
          mod._fc_wasm_free(pTarget);
          pTarget = 0;
        }
      }

      if (!benchRes || !benchRes.ok) {
        return {
          ok: false,
          errorCode: "sim_failed",
          error: GENERIC_FAIL_EN,
          error_vi: GENERIC_FAIL_VI,
          errorDetail: (benchRes && benchRes.error) || "fc_wasm_benchmark_build returned no result."
        };
      }

      if (includeRating) {
        let pLadder = 0;
        try {
          pLadder = allocUtf8(mod, ladderJson);
          rateRes = callJsonStr(mod, () =>
            mod._fc_wasm_rate_build(pBuild, pLadder, realm, nProbe, ratingSeed)
          );
        } catch (err) {
          rateRes = { ok: false, error: err && err.message ? err.message : String(err) };
        } finally {
          if (pLadder) {
            mod._fc_wasm_free(pLadder);
            pLadder = 0;
          }
        }
      }
    } finally {
      if (pBuild) {
        mod._fc_wasm_free(pBuild);
        pBuild = 0;
      }
    }

    const benchMs = Number(benchRes.elapsed_ms || 0);
    const rateMs = rateRes && rateRes.ok ? Number(rateRes.elapsed_ms || 0) : 0;

    const result = {
      ok: true,
      error: "",
      targetKind: targetIsProfile === 0 ? "cast" : resolvedTargetKind,
      targetCastId: targetIsProfile === 0 ? targetCastId : "",
      targetName,
      targetRealm: resolvedTargetRealm,
      fallback,
      n_fights: Number(benchRes.n_fights || nFights),
      wins: Number(benchRes.wins || 0),
      losses: Number(benchRes.losses || 0),
      draws: Number(benchRes.draws || 0),
      timeouts: Number(benchRes.timeouts || 0),
      flights: Number(benchRes.flights || 0),
      win_rate: Number(benchRes.win_rate || 0),
      raw_win_rate: Number(benchRes.raw_win_rate || 0),
      avg_dps: Number(benchRes.avg_dps || 0),
      avg_taken_dps: Number(benchRes.avg_taken_dps || 0),
      avg_t_sec: Number(benchRes.avg_t_sec || 0),
      avg_hp_left_pct: Number(benchRes.avg_hp_left_pct || 0),
      avg_dry_at_sec: benchRes.avg_dry_at_sec == null ? null : Number(benchRes.avg_dry_at_sec),
      dry_rate: Number(benchRes.dry_rate || 0),
      avg_healed_ps: Number(benchRes.avg_healed_ps || 0),
      avg_ward_paid_ps: Number(benchRes.avg_ward_paid_ps || 0),
      rating: rateRes && rateRes.ok ? Number(rateRes.rating) : null,
      power_number: rateRes && rateRes.ok ? Number(rateRes.power_number) : null,
      rating_fights: rateRes && rateRes.ok ? Number(rateRes.fights || 0) : 0,
      benchmark_ms: benchMs,
      rating_ms: rateMs,
      elapsed_ms: benchMs + rateMs
    };
    if (fallback) {
      result.requestedTargetKind = requestedTargetKind;
      if (requestedTargetKind === "cast") {
        result.requestedTargetCastId = requestedTargetCastId;
      }
    }
    return result;
  }

  return {
    name: "fight_core_wasm",
    isReady,
    isFileProtocol,
    ensureReady,
    normalizeTargetKind,
    runBenchmark,
    /** Player-facing alias used by the Combat Simulation card. */
    simulateDuels: runBenchmark
  };
});
