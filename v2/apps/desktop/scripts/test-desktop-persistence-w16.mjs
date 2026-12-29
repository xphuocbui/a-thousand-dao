/* global process, Buffer */
/**
 * Wave 16 Sub-Lane 6 regression suite (`RC16-6-02..09`, `RC16-6-12`, `RC16-6-14`,
 * `IC-W16-M1-13`, `IC-W16-M3-INT-06`, `IC-W16-M4-02`).
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import test from "node:test";
import {
  desktopRoot, makeSlotMeta, makeTtd2, withMockSimProcess, withTempDir,
} from "./persistence-test-fixtures.mjs";
import { computeMaxSourceMtimeMs } from "./release-rss-check.mjs";
import { validateBuildFlavorPreflight } from "./smoke-packaged.mjs";

const require = createRequire(import.meta.url);
const main = (f) => path.join(desktopRoot, "src", "main", f);
const dist = (f) => path.join(desktopRoot, "dist", "main", f);
const protocol = require(main("sim-protocol.js"));
const persistence = require(main("sim-persistence.js"));
const slots = require(dist("save-slots.js"));
const settings = require(dist("settings-store.js"));

const json = (v) => Buffer.from(JSON.stringify(v));
const makeValid = (label, year = 1200, season = 1) =>
  makeTtd2({ schema_version: 1, year, season, seed: "11", label });

function simClass(onPost, extra = {}) {
  return class MockSim {
    loadGameDataDir() { return json({ ok: true }); }
    step() { return json({ kind: "hud_summary", year: 1200, season: 1, state_hash: "h", rng_state: "r" }); }
    loadTtd2Bytes(b) { return extra.loadTtd2Bytes ? extra.loadTtd2Bytes(b) : json({ ok: true, year: 1200, season: 1 }); }
    post(raw) {
      const obj = JSON.parse(Buffer.from(raw).toString("utf8"));
      if (obj.command?.kind === "save_snapshot") {
        return json({ kind: "save_snapshot", ttd2_base64: makeValid("snap").toString("base64"), raw_len: 10 });
      }
      return json(onPost(obj, obj.command?.kind));
    }
  };
}

async function shutdown(parentHandler) {
  const origExit = process.exit;
  let code = null;
  process.exit = (c) => { code = c; };
  try { await parentHandler({ data: { type: "shutdown" } }); } finally { process.exit = origExit; }
  return code;
}

test("rc16_6_02_recovery_marks_dirty_exit_nonzero_on_flush_fail_and_cold_launch_promote", async () => {
  // (a) restoreRecovery marks recovered world dirty so immediate clean quit writes autosave_*.ttd2.
  await withTempDir("ttd-w16-6-02a-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    const recPath = path.join(dir, "crash-recovery.ttd2");
    fs.mkdirSync(savesDir, { recursive: true });
    fs.writeFileSync(recPath, makeValid("REC"));
    await withMockSimProcess(simClass(() => ({ kind: "pong" })), async ({ parentHandler, fakePort, parentMsgs }) => {
      await parentHandler({ data: { type: "init-port", restoreRecovery: true, recoveryTtd2Path: recPath, savesDir }, ports: [fakePort] });
      assert.equal(parentMsgs.find((m) => m.type === "sim-ready")?.worldRestored, true);
      assert.equal(await shutdown(parentHandler), 0);
    });
    assert.ok(fs.readdirSync(savesDir).some((f) => /^autosave_\d\.ttd2$/.test(f)), "immediate clean quit after recovery must flush autosave");
  });

  // (b) failed/timed-out shutdown flush exits non-zero (never 0) preserving crash-recovery.ttd2.
  await withTempDir("ttd-w16-6-02b-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    const recPath = path.join(dir, "crash-recovery.ttd2");
    fs.mkdirSync(savesDir, { recursive: true });
    const origRename = fs.renameSync;
    fs.renameSync = (src, dest) => {
      if (String(dest).includes("autosave_")) {
        const err = new Error("locked");
        err.code = "EBUSY";
        throw err;
      }
      return origRename.call(fs, src, dest);
    };
    try {
      await withMockSimProcess(simClass(() => ({ kind: "season_report", year: 1200, season: 1 })), async ({ parentHandler, getPortHandler, fakePort }) => {
        await parentHandler({ data: { type: "init-port", recoveryTtd2Path: recPath, savesDir }, ports: [fakePort] });
        getPortHandler()({ data: { op: "post", reqId: 1, cmd: { kind: "command", command: { kind: "pass_season" }, locale: "en" } } });
        const exitCode = await shutdown(parentHandler);
        assert.notEqual(exitCode, 0, "failed/unflushed shutdown must exit non-zero");
      });
    } finally {
      fs.renameSync = origRename;
    }
  });

  // (c) cold launch promotes valid crash-recovery.ttd2 instead of blindly deleting it.
  await withTempDir("ttd-w16-6-02c-", (dir) => {
    const savesDir = path.join(dir, "saves");
    const recPath = path.join(dir, "crash-recovery.ttd2");
    const recBytes = makeValid("PROMOTED", 1205, 3);
    fs.mkdirSync(savesDir, { recursive: true });
    fs.writeFileSync(recPath, recBytes);
    const res = persistence.inspectAndPromoteCrashRecovery(recPath, savesDir);
    assert.equal(res.hasRecovery, true);
    assert.ok(res.promotedPath && fs.existsSync(res.promotedPath));
    assert.deepEqual(fs.readFileSync(res.promotedPath), recBytes);
    assert.equal(fs.existsSync(recPath), true, "recovery file stays intact for SimHost restore");
  });

  // (d) index.ts source guards: no blind pre-inspection delete, crash-loop exhaustion keeps recovery.
  const indexSrc = fs.readFileSync(main("index.ts"), "utf8");
  assert.ok(indexSrc.includes("inspectAndPromoteCrashRecovery"));
  assert.ok(indexSrc.includes("!simBroker.hasPendingCrashRecovery()"));
});

test("rc16_6_03_end_playthrough_is_dirty_and_flushes_on_clean_quit", async () => {
  assert.equal(protocol.isCleanWorldReplace("end_playthrough", null, null), false);
  assert.equal(protocol.isCleanWorldReplace("world_misc_op", { command: { kind: "world_misc_op", op: "end_playthrough" } }, null), false);
  assert.equal(protocol.isWorldDirtyingCommand("end_playthrough", null, null), true);
  assert.equal(protocol.isWorldDirtyingCommand("world_misc_op", { command: { kind: "world_misc_op", op: "end_playthrough" } }, null), true);

  await withTempDir("ttd-w16-6-03-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    fs.mkdirSync(savesDir, { recursive: true });
    await withMockSimProcess(simClass(() => ({ kind: "world_summary", year: 1200, season: 0 })), async ({ parentHandler, getPortHandler, fakePort }) => {
      await parentHandler({ data: { type: "init-port", recoveryTtd2Path: path.join(dir, "crash-recovery.ttd2"), savesDir }, ports: [fakePort] });
      getPortHandler()({ data: { op: "post", reqId: 1, cmd: { kind: "command", command: { kind: "end_playthrough", retire_peacefully: true }, locale: "en" } } });
      assert.equal(await shutdown(parentHandler), 0);
    });
    assert.ok(fs.readdirSync(savesDir).some((f) => /^autosave_\d\.ttd2$/.test(f)), "clean quit after end_playthrough must autosave");
  });
});

test("rc16_6_04_findSlotFiles_is_case_sensitive_on_stem_and_folds_only_extension", () => {
  const origReaddir = fs.readdirSync;
  fs.readdirSync = () => [
    { name: "Slot_1.ttd2", isFile: () => true },
    { name: "slot_1.ttd2", isFile: () => true },
    { name: "Slot_1.TTD2", isFile: () => true },
  ];
  try {
    const matches = slots.findSlotFiles("/virtual/saves", "Slot_1").map((p) => path.basename(p));
    assert.deepEqual(matches, ["Slot_1.ttd2", "Slot_1.TTD2"]);
    assert.equal(matches.includes("slot_1.ttd2"), false);
  } finally {
    fs.readdirSync = origReaddir;
  }
});

test("rc16_6_05_readInitialVsyncPreference_and_index_pre_ready_wiring", () => {
  withTempDir("ttd-w16-6-05-", (dir) => {
    const fp = path.join(dir, "settings.json");
    assert.equal(settings.readInitialVsyncPreference(dir), true, "missing file defaults true");
    fs.writeFileSync(fp, JSON.stringify({ vsync: false }), "utf8");
    assert.equal(settings.readInitialVsyncPreference(dir), false);
    fs.writeFileSync(fp, JSON.stringify({ vsync: true }), "utf8");
    assert.equal(settings.readInitialVsyncPreference(dir), true);
    fs.writeFileSync(fp, "{broken-json", "utf8");
    assert.equal(settings.readInitialVsyncPreference(dir), true, "corrupt file defaults true");
  });
  const indexSrc = fs.readFileSync(main("index.ts"), "utf8");
  const vsyncAt = indexSrc.indexOf('appendSwitch("disable-gpu-vsync")');
  const readyAt = indexSrc.indexOf("void app.whenReady().then(");
  assert.ok(vsyncAt > 0 && vsyncAt < readyAt, "disable-gpu-vsync must be appended before app.whenReady()");
});

test("rc16_6_06_open_abode_season_advance_slot_ops_non_dirty_and_rejected_load_keeps_dirty", async () => {
  assert.equal(protocol.isSeasonAdvancingCommand("abode_op", { command: { kind: "abode_op", op: "open_abode" } }, null), true);
  assert.equal(protocol.isSeasonAdvancingCommand("abode_op", { command: { kind: "abode_op", op: "build_work" } }, null), true);
  assert.equal(protocol.isSeasonAdvancingCommand("commit_perk", null, null), true);
  assert.equal(protocol.isSeasonAdvancingCommand("way_apply", null, null), true);
  assert.equal(protocol.isSeasonAdvancingCommand("resolve_event_choice", null, null), true);
  assert.equal(protocol.isSeasonAdvancingCommand("choose_mercy", null, null), true);
  assert.equal(protocol.isSeasonAdvancingCommand("choose_tribulation_reward", null, null), true);
  assert.equal(protocol.isSeasonAdvancingCommand("pick_perk", null, null), false);
  assert.equal(protocol.isSeasonAdvancingCommand("choose_dao_way", null, null), false);
  assert.equal(protocol.shouldMarkWorldDirty("save_to_slot"), false);
  assert.equal(protocol.shouldMarkWorldDirty("delete_save_slot"), false);

  await withTempDir("ttd-w16-6-06-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    fs.mkdirSync(savesDir, { recursive: true });
    let loadShouldFail = true;
    const sim = simClass((_o, k) => {
      if (k === "pass_season") return { kind: "season_report", year: 1200, season: 1, state_hash: "h", rng_state: "r" };
      if (k === "load_ttd2" && loadShouldFail) return { kind: "error", error: { code: "invalid_command", message: "corrupt" } };
      return { kind: "world_summary", year: 1200, season: 1 };
    });
    await withMockSimProcess(sim, async ({ parentHandler, getPortHandler, fakePort }) => {
      await parentHandler({ data: { type: "init-port", recoveryTtd2Path: path.join(dir, "crash-recovery.ttd2"), savesDir }, ports: [fakePort] });
      getPortHandler()({ data: { op: "post", reqId: 1, cmd: { kind: "command", command: { kind: "pass_season" }, locale: "en" } } });
      getPortHandler()({ data: { op: "post", reqId: 2, cmd: { kind: "command", command: { kind: "load_ttd2", base64_bytes: "BAD" }, locale: "en" } } });
      // Rejected load_ttd2 must keep dirty state alive so clean quit still saves autosave_2.
      const beforeQuitAutosaves = fs.readdirSync(savesDir).filter((f) => /^autosave_\d\.ttd2$/.test(f));
      assert.equal(await shutdown(parentHandler), 0);
      const afterQuitAutosaves = fs.readdirSync(savesDir).filter((f) => /^autosave_\d\.ttd2$/.test(f));
      assert.ok(afterQuitAutosaves.length > beforeQuitAutosaves.length, "rejected load_ttd2 must leave world dirty for shutdown autosave");
    });
  });
});

test("rc16_6_07_save_slots_atomic_bak_and_bak_fallback_on_corrupt_primary", async () => {
  await withTempDir("ttd-w16-6-07-", async (dir) => {
    const A = makeValid("V1", 1201, 1);
    const B = makeValid("V2", 1202, 2);
    assert.equal((await slots.writeSaveSlot(dir, "slot_bak", new Uint8Array(A), makeSlotMeta("slot_bak"))).ok, true);
    assert.equal((await slots.writeSaveSlot(dir, "slot_bak", new Uint8Array(B), makeSlotMeta("slot_bak"))).ok, true);
    assert.deepEqual(fs.readdirSync(dir).filter((f) => f.includes(".tmp")), [], "no lingering .bak.tmp.* files");
    fs.writeFileSync(path.join(dir, "slot_bak.ttd2"), Buffer.from("CORRUPT-PRIMARY"));
    assert.equal(slots.readSaveSlot(dir, "slot_bak"), A.toString("base64"));
    const listed = slots.listSaveSlots(dir).find((s) => s.slot_id === "slot_bak");
    assert.ok(listed && listed.year === 1201, "listSaveSlots must recover from .ttd2.bak");
  });
});

test("rc16_6_08_build_flavor_preflight_validator", () => {
  assert.equal(validateBuildFlavorPreflight({ smokeBuild: true }, { requireSmokeBuild: false }).ok, false);
  assert.equal(validateBuildFlavorPreflight({ smokeBuild: false }, { requireSmokeBuild: false }).ok, true);
  assert.equal(validateBuildFlavorPreflight({ smokeBuild: false }, { requireSmokeBuild: true }).ok, false);
  assert.equal(validateBuildFlavorPreflight({ smokeBuild: true }, { requireSmokeBuild: true }).ok, true);
  assert.equal(validateBuildFlavorPreflight(null, { requireSmokeBuild: false, asarSmokeBuild: true }).ok, false);
});

test("rc16_6_09_release_rss_check_scans_tests_and_web_public", () => {
  withTempDir("ttd-w16-6-09-", (v2Root) => {
    const f1 = path.join(v2Root, "tests", "sim-oracle-tests", "fixtures", "y200_prestate.json");
    const f2 = path.join(v2Root, "apps", "web", "public", "logo.webp");
    fs.mkdirSync(path.dirname(f1), { recursive: true });
    fs.mkdirSync(path.dirname(f2), { recursive: true });
    fs.writeFileSync(f1, "{}");
    fs.writeFileSync(f2, "img");
    const t1 = 1_700_001_000;
    const t2 = 1_700_002_000;
    fs.utimesSync(f1, t1, t1);
    fs.utimesSync(f2, t1 - 60, t1 - 60);
    assert.ok(Math.abs(computeMaxSourceMtimeMs(v2Root) - t1 * 1000) < 2000);
    fs.utimesSync(f2, t2, t2);
    assert.ok(Math.abs(computeMaxSourceMtimeMs(v2Root) - t2 * 1000) < 2000);
  });
});

test("rc16_6_12_settings_tooltip_lock_trim_fallback_and_ic_w16_m1_13_keys", () => {
  const defaults = settings.buildDefaultDesktopSettings("en-US");
  assert.deepEqual([defaults.borders, defaults.fight_formation_diagram, defaults.outliner_open], [true, true, true]);
  assert.deepEqual(settings.sanitizeDesktopSettings({ tooltip_lock: [" click ", "timer"] }).tooltip_lock, ["click", "timer"]);
  assert.equal("tooltip_lock" in settings.sanitizeDesktopSettings({ tooltip_lock: ["bogus_key"] }), false, "all-invalid retains prior/default");
  assert.deepEqual(settings.sanitizeDesktopSettings({ tooltip_lock: [] }).tooltip_lock, [], "explicit empty clears like Rust");
  const patch = settings.buildSimSettingsPatch({ borders: false, fight_formation_diagram: false, outliner_open: true }, "en");
  assert.deepEqual([patch.borders, patch.fight_formation_diagram, patch.outliner_open], [false, false, true]);
});

test("rc16_6_14_broker_ensureSpawned_rate_cap_and_strict_integer_json_tokens", () => {
  const Module = require("node:module");
  const origLoad = Module._load;
  const children = [];
  const electron = {
    app: { isPackaged: false },
    MessageChannelMain: class { constructor() { this.port1 = { close() {} }; this.port2 = { close() {} }; } },
    utilityProcess: {
      fork: () => {
        const handlers = {};
        const child = { on: (ev, cb) => { handlers[ev] = cb; }, emit: (ev, arg) => handlers[ev]?.(arg), postMessage() {}, kill() {} };
        children.push(child);
        return child;
      },
    },
  };
  Module._load = function (request, parent, isMain) {
    if (request === "electron") return electron;
    if (request === "./app-protocol.js") return { resolveAssetsRoot: () => "assets", resolveY200FixturePath: () => null };
    return origLoad.call(this, request, parent, isMain);
  };
  delete require.cache[dist("sim-broker.js")];
  try {
    const broker = require(dist("sim-broker.js")).createSimBroker({
      isSpikeMode: false, getMainWindow: () => null, isQuitting: () => false,
      resolveSavesDir: () => "saves", resolveCrashRecoveryPath: () => "crash-recovery.ttd2",
    });
    broker.spawnInitial(); // child 0
    for (let i = 0; i < 4; i += 1) {
      const cur = children[children.length - 1];
      cur.emit("exit", 1);
      broker.ensureSpawned();
    }
    assert.equal(children.length, 4, "1 initial + max 3 restarts in window; 4th activate must NOT spawn");
  } finally {
    Module._load = origLoad;
    delete require.cache[dist("sim-broker.js")];
  }

  const floatYear = makeTtd2('{"schema_version":1,"season":1,"year":1.0,"seed":"11","label":"x"}');
  const sciSeason = makeTtd2('{"schema_version":1,"season":1e2,"year":1200,"seed":"11","label":"x"}');
  const floatVer = makeTtd2('{"schema_version":1.0,"season":1,"year":1200,"seed":"11","label":"x"}');
  const nestedOk = makeTtd2('{"schema_version":1,"season":1,"year":1200,"seed":"11","label":"{\\"year\\":1.0}","extra":{"season":1e2}}');
  assert.equal(slots.validateTtd2ArchiveBuffer(floatYear).ok, false);
  assert.equal(slots.validateTtd2ArchiveBuffer(sciSeason).ok, false);
  assert.equal(slots.validateTtd2ArchiveBuffer(floatVer).ok, false);
  assert.equal(slots.validateTtd2ArchiveBuffer(nestedOk).ok, true);
});
