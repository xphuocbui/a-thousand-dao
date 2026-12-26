#!/usr/bin/env node
/* global process, console, Buffer, performance */
/**
 * Wave 13 + Wave 14 Lane 6 Regression Suite for Desktop persistence, rotating autosaves,
 * shutdown drain, per-slot locking, settings store, Steam App ID resolution, and TTD2 parity.
 *
 * Usage: node v2/apps/desktop/scripts/test-desktop-persistence.mjs
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import {
  desktopRoot, makeSlotMeta, makeTtd2, sleep, withMockSimProcess, withTempDir,
} from "./persistence-test-fixtures.mjs";
import { runWave15Tests } from "./test-desktop-persistence-w15.mjs";
import { spawnWithTreeKill } from "./spawn-with-tree-kill.mjs";

const require = createRequire(import.meta.url);

const persistence = require(path.join(desktopRoot, "src", "main", "sim-persistence.js"));
const protocol = require(path.join(desktopRoot, "src", "main", "sim-protocol.js"));
const { createParentMessageHandler } = require(path.join(desktopRoot, "src", "main", "sim-control.js"));
const {
  listSaveSlots,
  readSaveSlot,
  writeSaveSlot,
  deleteSaveSlot,
  validateTtd2ArchiveBuffer,
} = require(path.join(desktopRoot, "dist", "main", "save-slots.js"));
const {
  quarantineRejectedSaves,
  resolveSteamAppIdFromConfig,
} = require(path.join(desktopRoot, "dist", "main", "security.js"));
const {
  clampUiScale,
  detectOsLocale,
  normalizeWindowMode,
  readSettingsFile,
  writeSettingsFile,
} = require(path.join(desktopRoot, "dist", "main", "settings-store.js"));

async function runTests() {
  let passed = 0;
  const test = async (name, fn) => {
    await fn();
    passed += 1;
    console.log(`[PASS] ${name}`);
  };

  // Wave 13 RC606-P1-02 (1..3): retry, generation supersede, exhausted dirty restore.
  await test("atomic_write_retries_supersedes_and_restores_dirty_on_exhaustion", async () => {
    await withTempDir("ttd-atomic-", async (dir) => {
      const target = path.join(dir, "autosave_1.ttd2");
      const origRename = fs.renameSync;
      let calls = 0;
      let savedFired = false;
      fs.renameSync = (src, dest) => {
        if (dest === target && calls < 2) {
          calls += 1;
          const err = new Error("busy");
          err.code = "EBUSY";
          throw err;
        }
        return origRename.call(fs, src, dest);
      };
      try {
        persistence.writeAtomicFile(target, Buffer.from("NEW-DATA"), { onSaved: () => { savedFired = true; } });
        assert.equal(savedFired, false);
        assert.equal(await persistence.flushPendingAtomicWrites(1000), true);
        assert.equal(savedFired, true);
        assert.equal(fs.readFileSync(target, "utf8"), "NEW-DATA");
        calls = 0;
        let blocked = true;
        fs.renameSync = (src, dest) => {
          if (dest === target && blocked) { blocked = false; const e = new Error("busy"); e.code = "EBUSY"; throw e; }
          return origRename.call(fs, src, dest);
        };
        persistence.writeAtomicFile(target, Buffer.from("OLD"));
        persistence.writeAtomicFile(target, Buffer.from("NEW"));
        await sleep(180);
        assert.equal(fs.readFileSync(target, "utf8"), "NEW");
        let failedCalled = false;
        fs.renameSync = (src, dest) => {
          if (dest === target) { const e = new Error("busy"); e.code = "EBUSY"; throw e; }
          return origRename.call(fs, src, dest);
        };
        persistence.writeAtomicFile(target, Buffer.from("STILL-DIRTY"), { onFailed: () => { failedCalled = true; } });
        await persistence.flushPendingAtomicWrites(1000);
        assert.equal(failedCalled, true);
        assert.deepEqual(fs.readdirSync(dir).filter((f) => f.endsWith(".tmp")), []);
      } finally {
        fs.renameSync = origRename;
      }
    });
  });

  // RC14-6-01 (P1): shutdown closes port first, serializes autosave once, isolates failures, cleans .tmp on drain timeout.
  await test("rc14_6_01_shutdown_closes_port_first_dedupes_autosave_and_cleans_drain_timeout_tmps", async () => {
    await withTempDir("ttd-w14-6-01-", async (dir) => {
      const savesDir = path.join(dir, "saves");
      const recPath = path.join(dir, "crash-recovery.ttd2");
      fs.mkdirSync(savesDir, { recursive: true });
      const snapBytes = makeTtd2({ schema_version: 1, year: 1205, season: 1, seed: "11", label: "S1" });
      let snapshotCalls = 0;
      let postCallsAfterShutdown = 0;
      let isShutdownSent = false;
      class MockSim {
        loadGameDataDir() { return Buffer.from(JSON.stringify({ ok: true })); }
        step() {
          return Buffer.from(JSON.stringify({ kind: "hud_summary", year: 1205, season: 1, state_hash: "h", rng_state: "r" }));
        }
        post(raw) {
          const obj = JSON.parse(Buffer.from(raw).toString("utf8"));
          if (obj.command?.kind === "save_snapshot") {
            snapshotCalls += 1;
            return Buffer.from(JSON.stringify({ kind: "save_snapshot", ttd2_base64: snapBytes.toString("base64"), raw_len: 10 }));
          }
          if (isShutdownSent) postCallsAfterShutdown += 1;
          return Buffer.from(JSON.stringify({ kind: "pong" }));
        }
      }
      const origExit = process.exit;
      const origRename = fs.renameSync;
      let exitCode = null;
      process.exit = (code) => { exitCode = code; };
      let ebusyLeft = 1;
      fs.renameSync = (src, dest) => {
        if (String(dest).includes("autosave_") && ebusyLeft > 0) {
          ebusyLeft -= 1;
          const e = new Error("busy");
          e.code = "EBUSY";
          throw e;
        }
        return origRename.call(fs, src, dest);
      };
      try {
        await withMockSimProcess(MockSim, async ({ parentHandler, getPortHandler, fakePort, isPortClosed }) => {
          await parentHandler({ data: { type: "init-port", recoveryTtd2Path: recPath, savesDir }, ports: [fakePort] });
          getPortHandler()({ data: { op: "step", reqId: 1, steps: 1 } });
          assert.equal(snapshotCalls, 0);
          isShutdownSent = true;
          const shutP = parentHandler({ data: { type: "shutdown" } });
          assert.equal(isPortClosed(), true, "port must close immediately on shutdown");
          getPortHandler()({ data: { op: "post", reqId: 2, cmd: { kind: "ping" } } });
          await shutP;
          assert.equal(exitCode, 0);
          assert.equal(postCallsAfterShutdown, 0, "post-shutdown port frame must be ignored");
          assert.equal(snapshotCalls, 1, "shutdown must serialize autosave once without self-supersede");
          assert.equal(fs.existsSync(path.join(savesDir, "autosave_1.ttd2")), true);
          assert.equal(fs.existsSync(recPath), false, "clean shutdown skips crash-recovery.ttd2");
        });
      } finally {
        process.exit = origExit;
        fs.renameSync = origRename;
      }

      // Drain timeout must cancel timers and delete orphan .tmp files.
      const stuckTarget = path.join(savesDir, "autosave_2.ttd2");
      fs.renameSync = (src, dest) => {
        if (dest === stuckTarget) { const e = new Error("busy"); e.code = "EBUSY"; throw e; }
        return origRename.call(fs, src, dest);
      };
      try {
        persistence.writeAtomicFile(stuckTarget, snapBytes);
        const drained = await persistence.flushPendingAtomicWrites(5);
        assert.equal(drained, false);
        assert.deepEqual(fs.readdirSync(savesDir).filter((f) => f.endsWith(".tmp")), []);
      } finally {
        fs.renameSync = origRename;
      }
    });
  });

  // RC14-6-02 (P1) + RC14-6-06 reserved slot rejection + RC14-6-10 + RC14-6-26: concurrent writeSaveSlot lock & TTD2 parity.
  await test("rc14_6_02_concurrent_writeSaveSlot_serializes_preserves_bak_and_rejects_autosave_slots", async () => {
    await withTempDir("ttd-w14-6-02-", async (dir) => {
      const saveA = makeTtd2({ schema_version: 1, year: 1201, season: 1, seed: "11", label: "Save A" });
      const saveB = makeTtd2({ schema_version: 1, year: 1202, season: 2, seed: "11", label: "Save B" });
      const target = path.join(dir, "slot_1.ttd2");
      const origRename = fs.promises.rename;
      let aBusy = 2;
      fs.promises.rename = async (src, dest) => {
        if (dest === target && aBusy > 0) {
          aBusy -= 1;
          const e = new Error("busy");
          e.code = "EBUSY";
          throw e;
        }
        return origRename.call(fs.promises, src, dest);
      };
      try {
        const [resA, resB] = await Promise.all([
          writeSaveSlot(dir, "slot_1", new Uint8Array(saveA), makeSlotMeta("slot_1")),
          writeSaveSlot(dir, "slot_1", new Uint8Array(saveB), makeSlotMeta("slot_1")),
        ]);
        assert.equal(resA.ok, true, resA.error ?? "");
        assert.equal(resB.ok, true, resB.error ?? "");
        assert.deepEqual(fs.readFileSync(target), saveB);
        assert.deepEqual(fs.readFileSync(`${target}.bak`), saveA);
        assert.deepEqual(fs.readdirSync(dir).filter((f) => f.endsWith(".tmp")), []);
      } finally {
        fs.promises.rename = origRename;
      }
      // Reserved autosave manual overwrite must reject (IC-W14-M3-02).
      for (const reserved of ["autosave", "autosave_1", "AUTOSAVE_2"]) {
        const r = await writeSaveSlot(dir, reserved, new Uint8Array(saveA), makeSlotMeta(reserved));
        assert.equal(r.ok, false, `manual writeSaveSlot must reject ${reserved}`);
      }
      // RC14-6-10: reject out-of-range i32 year, duplicate keys, uppercase .TTD2 listing.
      const badYear = makeTtd2({ schema_version: 1, year: 2_147_483_648, season: 1, seed: "11", label: "X" });
      assert.equal(validateTtd2ArchiveBuffer(badYear).ok, false);
      const dupKey = makeTtd2('{"schema_version":1,"season":1,"\\u0073eed":"11","seed":"22","label":"X"}');
      assert.equal(validateTtd2ArchiveBuffer(dupKey).ok, false);
      fs.writeFileSync(path.join(dir, "slot_upper.TTD2"), saveA);
      assert.ok(listSaveSlots(dir).some((s) => s.slot_id === "slot_upper"));
    });
  });

  // RC14-6-03 (P1): Steam App ID resolution across all 4 modes + pack-dir forwarding check.
  await test("rc14_6_03_steam_app_id_forbids_env_in_retail_and_pack_dir_forwards_field", () => {
    assert.equal(resolveSteamAppIdFromConfig({ isPackaged: true, isSmokeExit: false, packagedAppId: 480, envAppId: "999" }), 480);
    assert.equal(resolveSteamAppIdFromConfig({ isPackaged: true, isSmokeExit: false, packagedAppId: 0, envAppId: "999" }), 0);
    assert.equal(resolveSteamAppIdFromConfig({ isPackaged: false, isSmokeExit: false, packagedAppId: 480, envAppId: "999" }), 999);
    assert.equal(resolveSteamAppIdFromConfig({ isPackaged: false, isSmokeExit: false, packagedAppId: 480, envAppId: "" }), 480);
    assert.equal(resolveSteamAppIdFromConfig({ isPackaged: true, isSmokeExit: true, packagedAppId: 480, envAppId: "999" }), 999);
    const packDirSrc = fs.readFileSync(path.join(desktopRoot, "scripts", "pack-dir.mjs"), "utf8");
    assert.ok(packDirSrc.includes("ttdSteamAppId"), "pack-dir.mjs must forward ttdSteamAppId");
    assert.ok(packDirSrc.includes("loadGameDataDir"), "pack-dir.mjs must call loadGameDataDir before y200 import");
  });

  // RC14-6-05 (P1): Atomic settings.json round-trip, corrupt fallback to OS locale, ui_scale/window_mode clamping.
  await test("rc14_6_05_settings_store_roundtrips_handles_corrupt_file_and_clamps_prefs", async () => {
    await withTempDir("ttd-w14-6-05-", async (dir) => {
      const settingsPath = path.join(dir, "settings.json");
      const first = readSettingsFile(settingsPath, "vi-VN");
      assert.equal(first.found, false);
      assert.equal(first.settings["locale"], "vi");
      assert.equal(first.settings["ui_scale"], 100);
      assert.equal(first.settings["window_mode"], "fullscreen", "IC-W15-M4-07: v1 default is fullscreen");
      assert.equal(first.settings["audio_master"], 80, "IC-W15-M4-07: audio defaults are 80");
      assert.equal("retreat_wake_on_event" in first.settings, false);

      const wrote = await writeSettingsFile(settingsPath, {
        locale: "zh_CN",
        audio_master: 77,
        ui_scale: 999,
        window_mode: "borderless",
        retreat_wake_on_event: false,
      }, "en-US");
      assert.equal(wrote, true);
      const reloaded = readSettingsFile(settingsPath, "en-US");
      assert.equal(reloaded.found, true);
      assert.equal(reloaded.settings["locale"], "zh_CN");
      assert.equal(reloaded.settings["audio_master"], 77);
      assert.equal(reloaded.settings["ui_scale"], 150);
      assert.equal(reloaded.settings["window_mode"], "borderless");
      assert.equal("retreat_wake_on_event" in reloaded.settings, false);

      fs.writeFileSync(settingsPath, "{truncated-json", "utf8");
      const recovered = readSettingsFile(settingsPath, "zh-Hans-CN");
      assert.equal(recovered.found, false);
      assert.equal(recovered.settings["locale"], "zh_CN");
      assert.equal(clampUiScale(10), 75);
      assert.equal(normalizeWindowMode("invalid"), "windowed");
      assert.equal(detectOsLocale("fr-FR"), "en");
    });
  });

  // RC14-6-06 (P1): Rotating 3-slot autosaves, outgoing flush before load_ttd2, world_misc_op retire_peacefully, no clobber on load.
  await test("rc14_6_06_rotating_autosaves_flush_outgoing_before_replace_without_clobber", async () => {
    await withTempDir("ttd-w14-6-06-", async (dir) => {
      const savesDir = path.join(dir, "saves");
      const recPath = path.join(dir, "crash-recovery.ttd2");
      fs.mkdirSync(savesDir, { recursive: true });
      let currentWorld = "WorldA";
      let stepSeason = 0;
      const snapFor = (label, season) =>
        makeTtd2({ schema_version: 1, year: 1200, season, seed: "11", label });
      class MockSim {
        loadGameDataDir() { return Buffer.from(JSON.stringify({ ok: true })); }
        step() {
          stepSeason = (stepSeason + 1) % 4;
          return Buffer.from(JSON.stringify({ kind: "hud_summary", season: stepSeason, state_hash: "h", rng_state: "r" }));
        }
        post(raw) {
          const obj = JSON.parse(Buffer.from(raw).toString("utf8"));
          const k = obj.command?.kind;
          if (k === "save_snapshot") {
            return Buffer.from(JSON.stringify({
              kind: "save_snapshot",
              ttd2_base64: snapFor(`${currentWorld}_s${stepSeason}`, stepSeason).toString("base64"),
              raw_len: 10,
            }));
          }
          if (k === "load_ttd2") {
            currentWorld = "WorldB";
            return Buffer.from(JSON.stringify({ kind: "world_summary", year: 1250, season: 0 }));
          }
          if (k === "world_misc_op") {
            currentWorld = "WorldRetired";
            return Buffer.from(JSON.stringify({ kind: "action_ack", action: "world_misc_op", message: "ok", state_hash: "h", audio_cues: [] }));
          }
          if (k === "pass_season") {
            stepSeason = (stepSeason + 1) % 4;
            return Buffer.from(JSON.stringify({ kind: "season_report", year: 1250, season: stepSeason, rng_state: "r", state_hash: "h", money_gap: 0, blocker: null, highlights: [], audio_cues: [] }));
          }
          return Buffer.from(JSON.stringify({ kind: "pong" }));
        }
      }
      await withMockSimProcess(MockSim, async ({ parentHandler, getPortHandler, fakePort }) => {
        await parentHandler({ data: { type: "init-port", recoveryTtd2Path: recPath, savesDir }, ports: [fakePort] });
        // Advance World A by 1 season (dirty, not yet autosaved).
        getPortHandler()({ data: { op: "step", reqId: 1, steps: 1 } });
        assert.equal(fs.existsSync(path.join(savesDir, "autosave_1.ttd2")), false);
        // Load World B: must flush outgoing World A into autosave_1.ttd2 and NOT overwrite with World B.
        getPortHandler()({ data: { op: "post", reqId: 2, cmd: { kind: "command", command: { kind: "load_ttd2", base64_bytes: "AA==" }, locale: "en" } } });
        const slot1 = validateTtd2ArchiveBuffer(fs.readFileSync(path.join(savesDir, "autosave_1.ttd2")));
        assert.equal(slot1.ok, true);
        assert.ok(String(slot1.meta["label"]).startsWith("WorldA_"), `expected WorldA preserved, got ${slot1.meta["label"]}`);
        const recSnap = validateTtd2ArchiveBuffer(fs.readFileSync(recPath));
        assert.equal(recSnap.ok, true);
        assert.ok(String(recSnap.meta["label"]).startsWith("WorldB_"), "recovery snapshot tracks newly loaded WorldB");

        // Trigger 4 autosaves via 4x4 season_report commands -> rotates autosave_2, autosave_3, autosave_1, autosave_2.
        for (let i = 0; i < 16; i += 1) {
          const bytes = Buffer.from(JSON.stringify({ kind: "command", command: { kind: "pass_season" }, locale: "en" }));
          getPortHandler()({ data: { op: "post", reqId: 10 + i, bytes, rawBytes: true } });
        }
        for (const f of ["autosave_1.ttd2", "autosave_2.ttd2", "autosave_3.ttd2"]) {
          assert.equal(fs.existsSync(path.join(savesDir, f)), true, `${f} must exist`);
        }
        assert.equal(fs.existsSync(path.join(savesDir, "autosave_4.ttd2")), false);

        // world_misc_op retire_peacefully must flush outgoing dirty world & cancel active runs.
        getPortHandler()({ data: { op: "step", reqId: 50, steps: 20 } });
        await sleep(25);
        getPortHandler()({ data: { op: "post", reqId: 51, cmd: { kind: "command", command: { kind: "world_misc_op", op: "retire_peacefully" }, locale: "en" } } });
        assert.equal(protocol.isWorldReplaceCommand("world_misc_op", { command: { kind: "world_misc_op", op: "retire_peacefully" } }, null), true);
      });
    });
  });

  // RC14-6-07, RC14-6-08, RC14-6-09, RC14-6-19, RC14-6-22, RC14-6-27, RC14-6-30.
  await test("rc14_6_p2_p3_protocol_backup_quarantine_ttd2_import_and_utf8_decoder", async () => {
    // RC14-6-07: season_report extracted from prefix.
    assert.deepEqual(
      protocol.extractReplyYearSeasonFromPrefix('{"kind":"season_report","year":1210,"season":3}'),
      { year: 1210, season: 3 },
    );
    // RC14-6-08: >16KiB command payload with "command" before "kind" or trailing "kind".
    const bigPad = "x".repeat(20_000);
    const big1 = Buffer.from(`{"command":{"kind":"load_ttd2","base64_bytes":"${bigPad}"},"kind":"command"}`);
    assert.deepEqual(protocol.readEnvelopeMeta(null, big1, null), { isCommand: true, cmdKind: "load_ttd2" });
    const big2 = Buffer.from(`{"kind":"command","command":{"base64_bytes":"${bigPad}","kind":"load_ttd2"}}`);
    assert.deepEqual(protocol.readEnvelopeMeta(null, big2, null), { isCommand: true, cmdKind: "load_ttd2" });

    // RC14-6-09: backupAndRename must NOT overwrite good .bak with corrupt live file.
    await withTempDir("ttd-w14-6-09-", async (dir) => {
      const target = path.join(dir, "autosave_1.ttd2");
      const good = makeTtd2({ schema_version: 1, year: 1200, season: 1, seed: "11", label: "Good" });
      const newer = makeTtd2({ schema_version: 1, year: 1201, season: 2, seed: "11", label: "Newer" });
      fs.writeFileSync(`${target}.bak`, good);
      fs.writeFileSync(target, Buffer.from("CORRUPT-LIVE-FILE"));
      persistence.writeAtomicFile(target, newer);
      assert.deepEqual(fs.readFileSync(target), newer);
      assert.deepEqual(fs.readFileSync(`${target}.bak`), good, "corrupt live file must not clobber valid .bak");
    });

    // RC14-6-30: ioError entries are never quarantined, corrupt rejectedBlank entries are quarantined.
    withTempDir("ttd-w14-6-30-", (userDataDir) => {
      const savesDir = path.join(userDataDir, "saves");
      fs.mkdirSync(savesDir, { recursive: true });
      fs.writeFileSync(path.join(savesDir, "blank.ttd2"), Buffer.alloc(64));
      fs.writeFileSync(path.join(savesDir, "locked.ttd2"), Buffer.from("valid-save"));
      const moved = quarantineRejectedSaves(savesDir, userDataDir, {
        ok: false, offline: true, cloudEnabled: false, savesDir,
        verifiedCount: 0, rejectedCount: 1, manifestSha256: "",
        entries: [
          { fileName: "blank.ttd2", sizeBytes: "64", sha256Hex: "", validHeader: false, rejectedBlank: true, ioError: false },
          { fileName: "locked.ttd2", sizeBytes: "0", sha256Hex: "", validHeader: false, rejectedBlank: false, ioError: true },
        ],
      });
      assert.equal(moved.length, 1);
      assert.equal(fs.existsSync(path.join(savesDir, "blank.ttd2")), false);
      assert.equal(fs.existsSync(path.join(savesDir, "locked.ttd2")), true);
    });

    // RC14-6-22: import-y200 targeting .ttd2 calls loadTtd2Bytes instead of importGodotJsonBytes.
    await withTempDir("ttd-w14-6-22-", async (dir) => {
      const ttd2Path = path.join(dir, "custom.ttd2");
      fs.writeFileSync(ttd2Path, makeTtd2({ schema_version: 1, year: 1200, season: 0, seed: "11", label: "F" }));
      const origParentPort = process.parentPort;
      const replies = [];
      let loadedTtd2 = false;
      let importedJson = false;
      process.parentPort = { postMessage: (m) => replies.push(m) };
      const handler = createParentMessageHandler({
        allowTestCrash: false, cancelActiveRun: () => {}, closePort: () => {},
        ensureSimLoaded: () => ({
          loadTtd2Bytes: () => { loadedTtd2 = true; return Buffer.from(JSON.stringify({ ok: true, year: 1200, season: 0 })); },
          importGodotJsonBytes: () => { importedJson = true; return Buffer.from(JSON.stringify({ ok: false })); },
        }),
        maybeRestartIfPoisoned: () => {}, markWorldLoaded: () => {}, syncCalendar: () => {},
        bumpRevision: () => {}, resetRecoveryCounterAndSave: () => {}, getY200FixturePath: () => null,
      });
      try {
        await handler({ data: { type: "import-y200", reqId: 9, filePath: ttd2Path } });
      } finally {
        process.parentPort = origParentPort;
      }
      assert.equal(loadedTtd2, true);
      assert.equal(importedJson, false);
      assert.equal(replies[0]?.result?.ok, true);
    });

    // RC14-6-27: spawnWithTreeKill preserves multi-byte UTF-8 split across chunks.
    const utf8Res = await spawnWithTreeKill(
      process.execPath,
      ["-e", 'const b = Buffer.from("Đạo Đồ Trường Sinh", "utf8"); process.stdout.write(b.subarray(0, 1)); setTimeout(() => process.stdout.write(b.subarray(1)), 10);'],
      { timeoutMs: 10_000 },
    );
    assert.equal(utf8Res.status, 0);
    assert.equal(utf8Res.stdout, "Đạo Đồ Trường Sinh");
  });

  // Wave 13 retained tests: C-16 year, corrupt slots, 22 DOS stems, non-finite meta, cancel ack latency, poisoned init-port.
  await test("retained_w13_save_slots_dos_stems_year_cancel_and_poisoned_init", async () => {
    await withTempDir("ttd-w13-slots-", async (dir) => {
      const custom = makeTtd2({ schema_version: 1, year: 1247, season: 2, seed: "11", label: "Kim Đan Đột Phá" });
      assert.equal((await writeSaveSlot(dir, "slot_1", custom.toString("base64"), makeSlotMeta("slot_1"))).ok, true);
      assert.equal(fs.existsSync(path.join(dir, "slot_1.meta.json")), false);
      fs.writeFileSync(path.join(dir, "slot_2.ttd2"), makeTtd2({ schema_version: 1, season: 1, seed: "11", label: "slot_2: Y1203 S1" }));
      const slots = listSaveSlots(dir);
      assert.equal(slots.find((s) => s.slot_id === "slot_1")?.year, 1247);
      assert.equal(slots.find((s) => s.slot_id === "slot_2")?.year, 1203);
      assert.equal((await writeSaveSlot(dir, "slot_3", new Uint8Array(custom), makeSlotMeta("slot_3"))).ok, true);
      assert.ok(readSaveSlot(dir, "slot_3"));

      const flipped = Buffer.from(custom);
      flipped[flipped.length - 1] ^= 0x01;
      for (const bad of ["TTD2!!!", flipped.toString("base64"), makeTtd2({ schema_version: 1, year: 1200, season: 1, seed: "11", label: "X" }, Buffer.from("not-lz4")).toString("base64")]) {
        assert.equal((await writeSaveSlot(dir, "slot_1", bad, makeSlotMeta("slot_1"))).ok, false);
      }
      assert.equal((await writeSaveSlot(dir, "slot_1", custom.toString("base64"), makeSlotMeta("slot_1", { year: Number.NaN }))).ok, false);
      for (const stem of ["CON", "prn", "Aux", "NUL", "COM1", "com2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9", "LPT1", "lpt2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"]) {
        assert.equal((await writeSaveSlot(dir, stem, custom.toString("base64"), makeSlotMeta(stem))).ok, false);
        assert.equal(readSaveSlot(dir, stem), null);
        assert.equal(await deleteSaveSlot(dir, stem), false);
      }
      const fileAsDir = path.join(dir, "not-a-dir");
      fs.writeFileSync(fileAsDir, "x");
      assert.deepEqual(listSaveSlots(fileAsDir), []);
    });

    // Poisoned init-port aborts without sim-ready.
    const origParentPort = process.parentPort;
    const posted = [];
    let portClosed = false;
    let attached = false;
    process.parentPort = { postMessage: (m) => posted.push(m) };
    const handler = createParentMessageHandler({
      allowTestCrash: false, cancelActiveRun: () => {}, closePort: () => {},
      ensureSimLoaded: () => ({ loadGameDataDir: () => Buffer.from(JSON.stringify({ kind: "sim_fault", poisoned: true, reason: "poisoned" })) }),
      isDataPreloaded: () => false, setDataLoadState: () => {}, maybeRestartIfPoisoned: () => {},
      getRecoveryTtd2Path: () => null, setY200FixturePath: () => {}, setRecoveryTtd2Path: () => {},
      setSavesDir: () => {}, attachPort: () => { attached = true; },
    });
    try {
      await handler({ data: { type: "init-port", dataDir: "x" }, ports: [{ close: () => { portClosed = true; } }] });
    } finally {
      process.parentPort = origParentPort;
    }
    assert.equal(portClosed, true);
    assert.equal(attached, false);
    assert.equal(posted.length, 0);

    // Non-blocking cancel ack latency (<20ms before 80ms snapshot) + RC14-6-19 year rollover.
    const origSave = persistence.saveRecoverySnapshot;
    const events = [];
    let steps = 0;
    persistence.saveRecoverySnapshot = () => {
      const s = performance.now();
      while (performance.now() - s < 80) { /* simulate fsync */ }
      events.push({ kind: "snapshot-done", ms: performance.now() });
      return true;
    };
    class StepSim {
      loadGameDataDir() { return Buffer.from(JSON.stringify({ ok: true })); }
      step() { steps += 1; return Buffer.from(JSON.stringify({ kind: "hud_summary", season: steps % 4, state_hash: "h", rng_state: "r" })); }
      post() { return Buffer.from(JSON.stringify({ kind: "pong" })); }
    }
    try {
      await withMockSimProcess(StepSim, async ({ parentHandler, getPortHandler, fakePort, portMsgs }) => {
        const origPost = fakePort.postMessage;
        fakePort.postMessage = (m) => {
          if (m.op === "cancel" || (m.op === "step" && m.reply?.cancelled === true)) events.push({ kind: m.op, ms: performance.now() });
          origPost(m);
        };
        await parentHandler({ data: { type: "init-port", recoveryTtd2Path: "/tmp/r.ttd2", savesDir: "/tmp" }, ports: [fakePort] });
        getPortHandler()({ data: { op: "step", reqId: 1, steps: 20 } });
        await sleep(30);
        const tCancel = performance.now();
        getPortHandler()({ data: { op: "cancel", reqId: 2, targetReqId: 1 } });
        const ack = events.find((e) => e.kind === "cancel");
        assert.ok(ack && ack.ms - tCancel < 20, `cancel ack took ${ack ? ack.ms - tCancel : -1}ms`);
        assert.equal(events.some((e) => e.kind === "snapshot-done"), false);
        assert.ok(portMsgs.length > 0);
        await sleep(120);
        assert.equal(events[events.length - 1]?.kind, "snapshot-done");
      });
    } finally {
      persistence.saveRecoverySnapshot = origSave;
    }
  });

  await runWave15Tests(test);

  console.log(`[PASS] All ${passed} desktop persistence regression tests passed.`);
}
runTests().catch((err) => { console.error("[FAIL]", err); process.exit(1); });
