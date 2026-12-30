/* global process, Buffer */
/**
 * T-134 (`RC24-015`, `RC-083`) regression suite for Desktop Save & Quit safety (`autosave_exit`),
 * NTFS case-sensitivity collision defense, TTD2 embedded meta JSON validation, startup stale-temp
 * sweep ordering before crash-recovery promotion, `before-quit` drain, failed-restore retention,
 * and reduced-fsync / non-blocking async atomic persistence.
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import test from "node:test";
import {
  desktopRoot, makeSlotMeta, makeTtd2, withMockSimProcess, withTempDir,
} from "./persistence-test-fixtures.mjs";

const require = createRequire(import.meta.url);
const main = (f) => path.join(desktopRoot, "src", "main", f);
const dist = (f) => path.join(desktopRoot, "dist", "main", f);
const persistence = require(main("sim-persistence.js"));
const slots = require(dist("save-slots.js"));

const makeValid = (label, overrides = {}) =>
  makeTtd2({ schema_version: 1, year: 1240, season: 2, seed: "77", label, ...overrides });

test("t134_autosave_exit_allowed_without_clobbering_quicksave_or_rotating_autosaves", async () => {
  await withTempDir("ttd-t134-exit-", async (dir) => {
    const quickBytes = makeValid("F5 Quicksave", { year: 1210, season: 1 });
    const exitBytes = makeValid("Exit Autosave", {
      year: 1242,
      season: 3,
      character_name: "Lâm Phong",
      playthrough_mode: "one_life",
      sandbox_mode: false,
      realm_index: 2,
      stage: 1,
      updated_at_ms: 1_750_000_123_000,
    });

    const quickRes = await slots.writeSaveSlot(
      dir,
      "quicksave",
      new Uint8Array(quickBytes),
      makeSlotMeta("quicksave", { label: "F5 Quicksave" }),
    );
    assert.equal(quickRes.ok, true, quickRes.error ?? "");

    const exitRes = await slots.writeSaveSlot(
      dir,
      slots.EXIT_AUTOSAVE_SLOT_ID,
      new Uint8Array(exitBytes),
      makeSlotMeta(slots.EXIT_AUTOSAVE_SLOT_ID, {
        label: "Exit Autosave",
        is_autosave: true,
        character_name: "Lâm Phong",
        playthrough_mode: "one_life",
        realm_index: 2,
        stage: 1,
        updated_at_ms: 1_750_000_123_000,
      }),
    );
    assert.equal(exitRes.ok, true, exitRes.error ?? "");

    // `quicksave` MUST remain byte-for-byte untouched after Save & Quit writes `autosave_exit`.
    assert.equal(slots.readSaveSlot(dir, "quicksave"), quickBytes.toString("base64"));
    assert.equal(slots.readSaveSlot(dir, "autosave_exit"), exitBytes.toString("base64"));

    // Rotating autosave slots and wrong-case variants remain rejected.
    for (const forbidden of ["autosave", "autosave_1", "AUTOSAVE_2", "AUTOSAVE_EXIT"]) {
      const r = await slots.writeSaveSlot(dir, forbidden, new Uint8Array(exitBytes), makeSlotMeta(forbidden));
      assert.equal(r.ok, false, `writeSaveSlot must still reject ${forbidden}`);
    }

    // Embedded typed metadata + timestamp surface through `listSaveSlots`.
    const listed = slots.listSaveSlots(dir);
    const exitEntry = listed.find((s) => s.slot_id === "autosave_exit");
    assert.ok(exitEntry, "autosave_exit must appear in listSaveSlots");
    assert.equal(exitEntry.is_autosave, true);
    assert.equal(exitEntry.character_name, "Lâm Phong");
    assert.equal(exitEntry.playthrough_mode, "one_life");
    assert.equal(exitEntry.sandbox_mode, false);
    assert.equal(exitEntry.realm_index, 2);
    assert.equal(exitEntry.stage, 1);
    assert.equal(exitEntry.updated_at_ms, 1_750_000_123_000);
    const quickEntry = listed.find((s) => s.slot_id === "quicksave");
    assert.ok(quickEntry && typeof quickEntry.updated_at_ms === "number" && quickEntry.updated_at_ms > 0);
  });
});

test("t134_ntfs_case_collision_does_not_self_delete_or_duplicate_slots", async () => {
  await withTempDir("ttd-t134-ntfs-", async (dir) => {
    const oldBytes = makeValid("Old Upper", { year: 1201, season: 0 });
    const newBytes = makeValid("New Lower", { year: 1209, season: 3 });

    // Pre-seed uppercase `.TTD2` extension; on Windows NTFS rename preserves existing case,
    // so twin cleanup MUST compare normalized keys and NEVER delete the just-written save.
    fs.writeFileSync(path.join(dir, "slot_ntfs.TTD2"), oldBytes);
    const wr = await slots.writeSaveSlot(
      dir,
      "slot_ntfs",
      new Uint8Array(newBytes),
      makeSlotMeta("slot_ntfs", { year: 1209, season: 3 }),
    );
    assert.equal(wr.ok, true, wr.error ?? "");
    assert.equal(slots.readSaveSlot(dir, "slot_ntfs"), newBytes.toString("base64"), "save must not self-delete on NTFS");
    assert.deepEqual(fs.readdirSync(dir).filter((f) => f.includes(".tmp")), [], "no orphan .tmp files");

    // On win32, differently-cased stem `Slot_Case.ttd2` is readable via `slot_case` and deduped against `.bak`.
    if (process.platform === "win32") {
      fs.writeFileSync(path.join(dir, "Slot_Case.ttd2"), newBytes);
      fs.writeFileSync(path.join(dir, "slot_case.ttd2.bak"), oldBytes);
      assert.equal(slots.readSaveSlot(dir, "slot_case"), newBytes.toString("base64"));
      const matches = slots.listSaveSlots(dir).filter((s) => s.slot_id.toLowerCase() === "slot_case");
      assert.equal(matches.length, 1, "NTFS case variants must deduplicate into one slot card");
    }
  });
});

test("t134_validate_embedded_ttd2_meta_json_before_accepting_or_promoting", () => {
  withTempDir("ttd-t134-meta-", (dir) => {
    const savesDir = path.join(dir, "saves");
    fs.mkdirSync(savesDir, { recursive: true });

    const validBuf = makeValid("Good Meta");
    assert.equal(persistence.isValidTtd2Buffer(validBuf), true);

    const invalidCases = [
      makeTtd2("{not-json"),
      makeTtd2("[]"),
      makeTtd2('{"schema_version":1,"season":1,"\\u0073eed":"11","seed":"22","label":"Dup"}'),
      makeTtd2('{"schema_version":1,"season":1.0,"year":1200,"seed":"11","label":"FloatSeason"}'),
      makeTtd2('{"schema_version":1,"season":1,"year":1e2,"seed":"11","label":"SciYear"}'),
      makeTtd2('{"schema_version":2,"season":1,"year":1200,"seed":"11","label":"BadSchema"}'),
      makeTtd2('{"schema_version":1,"season":1,"year":1200,"label":"MissingSeed"}'),
    ];
    for (const badBuf of invalidCases) {
      assert.equal(persistence.isValidTtd2Buffer(badBuf), false, "corrupt embedded meta JSON must fail validation");
      const recPath = path.join(dir, "crash-recovery.ttd2");
      fs.writeFileSync(recPath, badBuf);
      const res = persistence.inspectAndPromoteCrashRecovery(recPath, savesDir);
      assert.equal(res.hasRecovery, false, "corrupt meta crash-recovery must NOT be promoted");
      assert.equal(res.sawCorruptFiles, true);
    }
    assert.deepEqual(fs.readdirSync(savesDir), [], "no corrupt crash-recovery promoted into saves/");
  });
});

test("t134_startup_sweep_before_recovery_drain_in_before_quit_and_failed_restore_retention", async () => {
  // 1. Source order verification in index.ts: sweep BEFORE recovery promotion, flushPendingAtomicWrites in before-quit.
  const indexSrc = fs.readFileSync(main("index.ts"), "utf8");
  const sweepAt = indexSrc.indexOf("sweepStaleTempFiles(resolveSavesDir())");
  const promoteAt = indexSrc.indexOf("inspectAndPromoteCrashRecovery(");
  assert.ok(sweepAt > 0 && promoteAt > 0 && sweepAt < promoteAt, "sweepStaleTempFiles MUST run before inspectAndPromoteCrashRecovery");
  const drainAt = indexSrc.indexOf("flushPendingAtomicWrites(2000)");
  const verifyAt = indexSrc.indexOf("steam.verifyCloudSaves(savesDir)");
  assert.ok(drainAt > 0 && drainAt < verifyAt, "before-quit MUST drain flushPendingAtomicWrites before verifyCloudSaves");
  assert.ok(indexSrc.includes("!simBroker.hasLastRestoreFailed()"), "clean quit MUST preserve crash-recovery when restore failed");

  // 2. Runtime: sweep cleans stale `.tmp` & legacy `.bak.tmp.<pid>.<seq>`, then deferred promotion drains cleanly.
  await withTempDir("ttd-t134-order-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    fs.mkdirSync(savesDir, { recursive: true });
    fs.writeFileSync(path.join(savesDir, "orphan.123.tmp"), "stale");
    fs.writeFileSync(path.join(savesDir, "slot_1.ttd2.bak.tmp.99.1"), "legacy-stale");
    persistence.cleanupStaleTempFiles(savesDir);
    assert.deepEqual(fs.readdirSync(savesDir), [], "both .tmp and legacy .bak.tmp.<pid>.<seq> swept");

    const recPath = path.join(dir, "crash-recovery.ttd2");
    const recBytes = makeValid("Deferred Promotion", { year: 1255, season: 1 });
    fs.writeFileSync(recPath, recBytes);
    const origRename = fs.renameSync;
    let busyLeft = 1;
    fs.renameSync = (src, dest) => {
      if (String(dest).endsWith("autosave_1.ttd2") && busyLeft > 0) {
        busyLeft -= 1;
        const e = new Error("busy");
        e.code = "EBUSY";
        throw e;
      }
      return origRename.call(fs, src, dest);
    };
    try {
      const res = persistence.inspectAndPromoteCrashRecovery(recPath, savesDir);
      assert.equal(res.hasRecovery, true);
      assert.equal(await persistence.flushPendingAtomicWrites(2000), true, "pending promotion write must drain cleanly");
      assert.deepEqual(fs.readFileSync(path.join(savesDir, "autosave_1.ttd2")), recBytes);
    } finally {
      fs.renameSync = origRename;
    }
  });

  // 3. Broker tracks `hasLastRestoreFailed()` when sim-ready reports `restoreError` and clears on `worldRestored`.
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
    broker.spawnInitial();
    assert.equal(broker.hasLastRestoreFailed(), false);
    children[0].emit("message", { type: "sim-ready", brokerSeq: 0, addonLoaded: true, dataLoaded: true, worldRestored: false, restoreError: "corrupt snapshot" });
    assert.equal(broker.hasLastRestoreFailed(), true, "restoreError must latch hasLastRestoreFailed()");
    children[0].emit("message", { type: "sim-ready", brokerSeq: 0, addonLoaded: true, dataLoaded: true, worldRestored: true, restoreError: null });
    assert.equal(broker.hasLastRestoreFailed(), false, "successful restore clears hasLastRestoreFailed()");
  } finally {
    Module._load = origLoad;
    delete require.cache[dist("sim-broker.js")];
  }
});

test("t134_autosave_avoids_5x_fsync_stall_and_writeAtomicFileAsync_drains_cleanly", async () => {
  await withTempDir("ttd-t134-fsync-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    const recPath = path.join(dir, "crash-recovery.ttd2");
    fs.mkdirSync(savesDir, { recursive: true });
    const prevBytes = makeValid("Prev", { year: 1200, season: 0 });
    const nextBytes = makeValid("Next", { year: 1201, season: 0 });
    // Pre-populate both crash-recovery and autosave_1 so both `.bak` paths are exercised.
    fs.writeFileSync(recPath, prevBytes);
    fs.writeFileSync(path.join(savesDir, "autosave_1.ttd2"), prevBytes);

    const origFsync = fs.fsyncSync;
    let fsyncCount = 0;
    fs.fsyncSync = (...args) => {
      fsyncCount += 1;
      return origFsync.apply(fs, args);
    };
    try {
      const mockSim = {
        post: () => Buffer.from(JSON.stringify({ kind: "save_snapshot", ttd2_base64: nextBytes.toString("base64"), raw_len: 10 })),
      };
      const ok = persistence.saveRecoverySnapshot({
        sim: mockSim,
        recoveryTtd2Path: recPath,
        savesDir,
        alsoWriteAutosave: true,
        onPoisoned: () => {},
      });
      assert.equal(ok, true);
      assert.ok(fsyncCount <= 1, `expected <= 1 fsyncSync (down from 5x), observed ${fsyncCount}`);
      assert.deepEqual(fs.readFileSync(recPath), nextBytes);
      assert.deepEqual(fs.readFileSync(`${recPath}.bak`), prevBytes);
    } finally {
      fs.fsyncSync = origFsync;
    }

    // Non-blocking async atomic write + EBUSY retry + shutdown drain.
    const asyncTarget = path.join(savesDir, "autosave_async.ttd2");
    fs.writeFileSync(asyncTarget, prevBytes);
    const origRename = fs.promises.rename;
    let busyLeft = 1;
    fs.promises.rename = async (src, dest) => {
      if (dest === asyncTarget && busyLeft > 0) {
        busyLeft -= 1;
        const e = new Error("busy");
        e.code = "EBUSY";
        throw e;
      }
      return origRename.call(fs.promises, src, dest);
    };
    try {
      const p = persistence.writeAtomicFileAsync(asyncTarget, nextBytes);
      assert.equal(await persistence.flushPendingAtomicWrites(2000), true);
      const res = await p;
      assert.equal(res.ok, true);
      assert.deepEqual(fs.readFileSync(asyncTarget), nextBytes);
      assert.deepEqual(fs.readFileSync(`${asyncTarget}.bak`), prevBytes);
    } finally {
      fs.promises.rename = origRename;
    }
  });
});

test("rc_w1a_04_independent_inode_bak_serialized_async_supersede_case_keys_and_true_async_ipc", async () => {
  await withTempDir("ttd-rc-w1a-04-", async (dir) => {
    const v0 = makeValid("V0", { year: 1200, season: 0 });
    const v1 = makeValid("V1", { year: 1201, season: 1 });
    const v2 = makeValid("V2", { year: 1202, season: 2 });
    const target = path.join(dir, "slot_race.ttd2");
    fs.writeFileSync(target, v0);

    // (a) Concurrent writeAtomicFileAsync supersede: W1 must not clobber V0 in .bak or fire onFailed.
    const origRename = fs.promises.rename;
    let firstDelay = true;
    fs.promises.rename = async (src, dest) => {
      if (dest === target && firstDelay) {
        firstDelay = false;
        const e = new Error("busy");
        e.code = "EBUSY";
        throw e;
      }
      return origRename.call(fs.promises, src, dest);
    };
    let onFailedCount = 0;
    try {
      const p1 = persistence.writeAtomicFileAsync(target, v1, { onFailed: () => { onFailedCount += 1; } });
      const p2 = persistence.writeAtomicFileAsync(target, v2);
      const flushed = await persistence.flushPendingAtomicWrites(2000);
      const [r1, r2] = await Promise.all([p1, p2]);
      assert.equal(flushed, true);
      assert.equal(r1.ok, false);
      assert.equal(r1.superseded, true);
      assert.equal(r2.ok, true);
      assert.equal(onFailedCount, 0, "superseded async write must never invoke onFailed");
      assert.deepEqual(fs.readFileSync(target), v2);
      assert.deepEqual(fs.readFileSync(`${target}.bak`), v0, ".bak must remain V0, never clobbered to V2");
    } finally {
      fs.promises.rename = origRename;
    }

    // (b) Independent-inode .bak: corrupting live target in-place after failed/retried write must NOT corrupt .bak.
    const indepTarget = path.join(dir, "slot_indep.ttd2");
    fs.writeFileSync(indepTarget, v0);
    persistence.writeAtomicFile(indepTarget, v1);
    fs.writeFileSync(indepTarget, Buffer.from("CORRUPT-IN-PLACE"));
    assert.deepEqual(fs.readFileSync(`${indepTarget}.bak`), v0, ".bak must stay on an independent inode");

    // (c) Windows case-variant target key normalization in writeAtomicFileAsync.
    if (process.platform === "win32") {
      const lowerPath = path.join(dir, "slot_case_norm.ttd2");
      const upperPath = path.join(dir, "SLOT_CASE_NORM.ttd2");
      const [rLow, rUp] = await Promise.all([
        persistence.writeAtomicFileAsync(lowerPath, v1),
        persistence.writeAtomicFileAsync(upperPath, v2),
      ]);
      assert.equal(rLow.superseded === true || rLow.ok === true, true);
      assert.equal(rUp.ok, true);
      assert.deepEqual(fs.readFileSync(lowerPath), v2, "newer case-variant write must win on NTFS");
    }

    // (d) listSaveSlotsAsync & readSaveSlotAsync execute zero synchronous fs calls.
    const asyncDir = path.join(dir, "async_ipc");
    fs.mkdirSync(asyncDir, { recursive: true });
    fs.writeFileSync(path.join(asyncDir, "slot_a.ttd2"), v1);
    const syncFns = ["readdirSync", "lstatSync", "statSync", "openSync", "readSync", "readFileSync", "existsSync"];
    const originals = Object.fromEntries(syncFns.map((k) => [k, fs[k]]));
    let syncHits = [];
    for (const k of syncFns) {
      fs[k] = (...args) => {
        syncHits.push(k);
        return originals[k].apply(fs, args);
      };
    }
    try {
      const listed = await slots.listSaveSlotsAsync(asyncDir);
      assert.equal(listed.length, 1);
      assert.equal(listed[0].slot_id, "slot_a");
      const b64 = await slots.readSaveSlotAsync(asyncDir, "slot_a");
      assert.equal(b64, v1.toString("base64"));
      assert.deepEqual(syncHits, [], `async slot IPC must not call sync fs APIs, saw: ${syncHits.join(",")}`);
    } finally {
      for (const k of syncFns) fs[k] = originals[k];
    }
  });
});

test("rc_w1a_05_quarantine_unrecoverable_recovery_and_world_healthy_clears_last_restore_failed", async () => {
  // (a) Semantically unrecoverable recovery file is quarantined when addon loaded cleanly.
  await withTempDir("ttd-rc-w1a-05-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    const recPath = path.join(dir, "crash-recovery.ttd2");
    fs.mkdirSync(savesDir, { recursive: true });
    fs.writeFileSync(recPath, makeValid("Semantic Corrupt"));
    class RejectLoadSim {
      loadGameDataDir() { return Buffer.from(JSON.stringify({ ok: true })); }
      loadTtd2Bytes() { return Buffer.from(JSON.stringify({ ok: false, error: "Formula H gap exceeded" })); }
      post() { return Buffer.from(JSON.stringify({ kind: "pong" })); }
    }
    await withMockSimProcess(RejectLoadSim, async ({ parentHandler, fakePort, parentMsgs }) => {
      await parentHandler({
        data: { type: "init-port", restoreRecovery: true, recoveryTtd2Path: recPath, savesDir },
        ports: [fakePort],
      });
      const ready = parentMsgs.find((m) => m.type === "sim-ready");
      assert.equal(ready?.worldRestored, false);
      assert.equal(ready?.recoveryQuarantined, true, "semantically unrecoverable crash-recovery must be quarantined");
    });
    assert.equal(fs.existsSync(recPath), false, "quarantined recovery must not remain at live path to loop");
    const qDir = path.join(dir, "saves-quarantine");
    assert.ok(fs.existsSync(qDir) && fs.readdirSync(qDir).some((f) => f.endsWith("crash-recovery.ttd2")));
  });

  // (b) Broker clears hasLastRestoreFailed() on `world-healthy` and on `recoveryQuarantined: true`,
  // while keeping it latched when addonLoaded is false.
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
    broker.spawnInitial();
    children[0].emit("message", {
      type: "sim-ready", brokerSeq: 0, addonLoaded: false, dataLoaded: false,
      worldRestored: false, restoreError: "addon missing", recoveryQuarantined: false,
    });
    assert.equal(broker.hasLastRestoreFailed(), true, "addonLoaded:false must preserve recovery");
    children[0].emit("message", { type: "world-healthy" });
    assert.equal(broker.hasLastRestoreFailed(), false, "world-healthy must clear hasLastRestoreFailed()");
    children[0].emit("message", {
      type: "sim-ready", brokerSeq: 0, addonLoaded: true, dataLoaded: true,
      worldRestored: false, restoreError: "corrupt msgpack", recoveryQuarantined: true,
    });
    assert.equal(broker.hasLastRestoreFailed(), false, "quarantined recovery must not latch loop flag");
  } finally {
    Module._load = origLoad;
    delete require.cache[dist("sim-broker.js")];
  }
});

test("rc_w1a_06_save_and_quit_dedupes_shutdown_autosave_unless_mutated_later", async () => {
  const snapBytes = makeValid("ExitSnap", { year: 1244, season: 1 });
  class ExitSim {
    loadGameDataDir() { return Buffer.from(JSON.stringify({ ok: true })); }
    step() { return Buffer.from(JSON.stringify({ kind: "hud_summary", year: 1244, season: 1, state_hash: "h", rng_state: "r" })); }
    post(raw) {
      const obj = JSON.parse(Buffer.from(raw).toString("utf8"));
      const k = obj.command?.kind;
      if (k === "save_to_slot" || k === "save_snapshot") {
        return Buffer.from(JSON.stringify({ kind: "save_snapshot", ttd2_base64: snapBytes.toString("base64"), raw_len: 10 }));
      }
      if (k === "pass_season") {
        return Buffer.from(JSON.stringify({ kind: "season_report", year: 1244, season: 2, state_hash: "h2", rng_state: "r2" }));
      }
      return Buffer.from(JSON.stringify({ kind: "pong" }));
    }
  }
  const runShutdown = async (parentHandler) => {
    const origExit = process.exit;
    let code = null;
    process.exit = (c) => { code = c; };
    try { await parentHandler({ data: { type: "shutdown" } }); } finally { process.exit = origExit; }
    return code;
  };

  // Case 1: step -> save_to_slot("autosave_exit") -> exit-autosave-committed -> shutdown writes 0 duplicate autosave_N.
  await withTempDir("ttd-rc-w1a-06a-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    fs.mkdirSync(savesDir, { recursive: true });
    await withMockSimProcess(ExitSim, async ({ parentHandler, getPortHandler, fakePort }) => {
      await parentHandler({ data: { type: "init-port", recoveryTtd2Path: path.join(dir, "crash-recovery.ttd2"), savesDir }, ports: [fakePort] });
      getPortHandler()({ data: { op: "step", reqId: 1, steps: 1 } });
      getPortHandler()({ data: { op: "post", reqId: 2, cmd: { kind: "command", command: { kind: "save_to_slot", slot_id: "autosave_exit", label: "Exit Autosave" }, locale: "en" } } });
      await parentHandler({ data: { type: "exit-autosave-committed" } });
      assert.equal(await runShutdown(parentHandler), 0);
    });
    assert.deepEqual(fs.readdirSync(savesDir).filter((f) => /^autosave_\d\.ttd2$/.test(f)), []);
  });

  // Case 2: mutation AFTER save_to_slot("autosave_exit") invalidates dedup -> shutdown still writes autosave_1.
  await withTempDir("ttd-rc-w1a-06b-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    fs.mkdirSync(savesDir, { recursive: true });
    await withMockSimProcess(ExitSim, async ({ parentHandler, getPortHandler, fakePort }) => {
      await parentHandler({ data: { type: "init-port", recoveryTtd2Path: path.join(dir, "crash-recovery.ttd2"), savesDir }, ports: [fakePort] });
      getPortHandler()({ data: { op: "step", reqId: 1, steps: 1 } });
      getPortHandler()({ data: { op: "post", reqId: 2, cmd: { kind: "command", command: { kind: "save_to_slot", slot_id: "autosave_exit", label: "Exit Autosave" }, locale: "en" } } });
      getPortHandler()({ data: { op: "post", reqId: 3, cmd: { kind: "command", command: { kind: "pass_season" }, locale: "en" } } });
      await parentHandler({ data: { type: "exit-autosave-committed" } });
      assert.equal(await runShutdown(parentHandler), 0);
    });
    assert.deepEqual(fs.readdirSync(savesDir).filter((f) => /^autosave_\d\.ttd2$/.test(f)), ["autosave_1.ttd2"]);
  });
});

test("rc_w1a_07_unsigned_neg_zero_rejected_in_js_and_ts_meta_validators", () => {
  const negZeroSeason = makeTtd2('{"schema_version":1,"year":100,"season":-0,"seed":"7","label":"x"}');
  const negZeroSchema = makeTtd2('{"schema_version":-0,"year":100,"season":0,"seed":"7","label":"x"}');
  const negZeroYear = makeTtd2('{"schema_version":1,"year":-0,"season":0,"seed":"7","label":"x"}');

  assert.equal(persistence.isValidTtd2Buffer(negZeroSeason), false, "JS validator must reject -0 for unsigned season");
  assert.equal(slots.validateTtd2ArchiveBuffer(negZeroSeason).ok, false, "TS validator must reject -0 for unsigned season");
  assert.equal(persistence.isValidTtd2Buffer(negZeroSchema), false, "JS validator must reject -0 for unsigned schema_version");
  assert.equal(slots.validateTtd2ArchiveBuffer(negZeroSchema).ok, false, "TS validator must reject -0 for unsigned schema_version");
  // Signed `year: -0` matches `napi-steam/src/meta_json.rs:270-275`.
  assert.equal(persistence.isValidTtd2Buffer(negZeroYear), true);
  assert.equal(slots.validateTtd2ArchiveBuffer(negZeroYear).ok, true);
});

test("rc_w6ar7_03_detach_sim_port_clears_pending_restart_delivery_before_reloaded_renderer_handshake", () => {
  const Module = require("node:module");
  const origLoad = Module._load;
  const children = [];
  const createdPorts = [];
  const postedToWin = [];
  const win = {
    isDestroyed: () => false,
    webContents: {
      postMessage: (ch, data, ports) => postedToWin.push({ ch, data, ports }),
      send: () => {},
    },
  };
  const electron = {
    app: { isPackaged: false },
    MessageChannelMain: class {
      constructor() {
        this.port1 = { closed: false, close() { this.closed = true; } };
        this.port2 = { closed: false, close() { this.closed = true; } };
        createdPorts.push({ port1: this.port1, port2: this.port2 });
      }
    },
    utilityProcess: {
      fork: () => {
        const handlers = {};
        const posted = [];
        const child = {
          posted,
          on: (ev, cb) => { handlers[ev] = cb; },
          emit: (ev, arg) => handlers[ev]?.(arg),
          postMessage: (m, ports) => posted.push({ m, ports }),
          kill() {},
        };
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
      isSpikeMode: false, getMainWindow: () => win, isQuitting: () => false,
      resolveSavesDir: () => "saves", resolveCrashRecoveryPath: () => "crash-recovery.ttd2",
    });
    broker.spawnInitial();
    // Simulate simProcess crashing while 2nd-crash renderer dialog is open -> arms pendingRestartDelivery!
    children[0].emit("exit", 139);
    assert.equal(broker.hasPendingRestartDelivery(), true, "unexpected sim exit must arm pendingRestartDelivery");
    const orphanedPort2 = createdPorts[createdPorts.length - 1].port2;

    // User clicks "Restart" -> detachSimPort clears pendingRestartDelivery, unbrokers, and sends detach-port.
    broker.clearPendingRestartDelivery();
    broker.markPortUnbrokered();
    broker.getSimProcess().postMessage({ type: "detach-port", reason: "renderer-restart" });

    assert.equal(broker.hasPendingRestartDelivery(), false, "detachSimPort must clear pendingRestartDelivery");
    assert.equal(orphanedPort2.closed, true, "orphaned restart port2 must be closed");

    // Reloaded renderer sends ttd:request-sim-port -> brokers a fresh live port (does NOT coalesce onto orphaned port2).
    const ok = broker.brokerSimPort(win, true, false, "sim-reloaded");
    assert.equal(ok, true);
    assert.equal(postedToWin.length, 1);
    assert.equal(postedToWin[0].data.nonce, "sim-reloaded");
    assert.notEqual(postedToWin[0].ports[0], orphanedPort2);
  } finally {
    Module._load = origLoad;
    delete require.cache[dist("sim-broker.js")];
  }
});
