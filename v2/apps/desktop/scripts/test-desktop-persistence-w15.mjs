/* global process, console, Buffer */
/**
 * Wave 15 Sub-Lane 6 regression suite (`RC15-6-01..30`, `IC-W15-M4-07`, `IC-W15-M1-SETTINGS`) for the
 * desktop persistence stack. Invoked from `test-desktop-persistence.mjs` via `runWave15Tests(test)`.
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import {
  desktopRoot, makeSlotMeta, makeTtd2, sleep, withMockSimProcess, withTempDir,
} from "./persistence-test-fixtures.mjs";

const require = createRequire(import.meta.url);
const main = (f) => path.join(desktopRoot, "src", "main", f);
const dist = (f) => path.join(desktopRoot, "dist", "main", f);
const protocol = require(main("sim-protocol.js"));
const slots = require(dist("save-slots.js"));
const settings = require(dist("settings-store.js"));
const { isPackagedSmokeAllowed, resolveMainWindowAppUrl } = require(dist("security.js"));

const json = (v) => Buffer.from(JSON.stringify(v));
const VALID_TTD2 = (label) => makeTtd2({ schema_version: 1, year: 1200, season: 1, seed: "11", label });
const SUMMARY = { kind: "world_summary", year: 1200, season: 0 };
const REPORT = { kind: "season_report", year: 1200, season: 1, state_hash: "h", rng_state: "r" };

/** Mock addon whose `post` answers `save_snapshot` itself and delegates every other command to `onPost`. */
function simClass(onPost, extra = {}) {
  return class MockSim {
    loadGameDataDir() { return json({ ok: true }); }
    step() { return json({ kind: "hud_summary", year: 1200, season: 1, state_hash: "h", rng_state: "r" }); }
    loadTtd2Bytes(bytes) { return extra.loadTtd2Bytes ? extra.loadTtd2Bytes(bytes) : json({ ok: true, year: 1200, season: 0 }); }
    post(raw) {
      const obj = JSON.parse(Buffer.from(raw).toString("utf8"));
      if (obj.command?.kind === "save_snapshot") {
        return json({ kind: "save_snapshot", ttd2_base64: VALID_TTD2("snap").toString("base64"), raw_len: 10 });
      }
      return json(onPost(obj, obj.command?.kind));
    }
  };
}

/** Sends `shutdown` with `process.exit` stubbed; resolves with the requested exit code. */
async function shutdown(parentHandler) {
  const origExit = process.exit;
  let code = null;
  process.exit = (c) => { code = c; };
  try { await parentHandler({ data: { type: "shutdown" } }); } finally { process.exit = origExit; }
  return code;
}

/** Runs `cmds` through a mock sim-process on a fresh dir, then clean-quits; returns saved autosave names. */
async function quitAfter(cmds, onPost, { raw = false, setup, inspect } = {}) {
  return withTempDir("ttd-w15-6-", async (dir) => {
    const savesDir = path.join(dir, "saves");
    fs.mkdirSync(savesDir, { recursive: true });
    if (setup) setup(savesDir);
    await withMockSimProcess(simClass(onPost), async ({ parentHandler, getPortHandler, fakePort }) => {
      await parentHandler({ data: { type: "init-port", recoveryTtd2Path: path.join(dir, "crash-recovery.ttd2"), savesDir }, ports: [fakePort] });
      cmds.forEach((command, i) => {
        const env = { kind: "command", command, locale: "en" };
        getPortHandler()({ data: raw ? { op: "post", reqId: i + 1, bytes: Buffer.from(JSON.stringify(env)), rawBytes: true } : { op: "post", reqId: i + 1, cmd: env } });
      });
      assert.equal(await shutdown(parentHandler), 0);
    });
    if (inspect) inspect(savesDir);
    return fs.readdirSync(savesDir).filter((f) => /^autosave_\d\.ttd2$/.test(f)).sort();
  });
}

async function withConsoleWarn(fn) {
  const warns = [];
  const orig = console.warn;
  console.warn = (...a) => warns.push(a.map(String).join(" "));
  try { await fn(); } finally { console.warn = orig; }
  return warns;
}

/** Registers every Wave 15 Lane 6 regression via the caller's `test(name, fn)` runner. */
export async function runWave15Tests(test) {
  // RC15-6-01 (P1) + IC-W15-M4-07 + RC15-6-17: init-port settings replay shape, surfaced errors, .bak recovery.
  await test("rc15_6_01_init_port_settings_replay_uses_settings_field_and_surfaces_errors", async () => {
    const run = async (reply, extra) => {
      const seen = [];
      let state = null;
      const warns = await withConsoleWarn(async () => {
        await withMockSimProcess(simClass((o) => { seen.push(o.command); return reply(o.command); }, extra), async (h) => {
          await h.parentHandler({ data: { type: "init-port", initialSettingsPatch: { locale: "vi", audio_master: 80 } }, ports: [h.fakePort] });
          state = { ready: h.parentMsgs.find((m) => m.type === "sim-ready"), attached: h.getPortHandler() !== null };
        });
      });
      return { seen, warns, ...state };
    };
    // Schema-checking stub: mirrors `Command::UpdateSettings { settings }` (no `patch` alias).
    const strict = (c) => (c.kind === "update_settings" && typeof c.settings === "object" && c.settings !== null
      ? { kind: "settings", locale: "vi" }
      : { kind: "error", error: { code: "bad_request", message: "missing field `settings`" } });
    const ok = await run(strict);
    assert.equal(ok.seen[0].kind, "update_settings");
    assert.equal(typeof ok.seen[0].settings, "object");
    assert.equal("patch" in ok.seen[0], false);
    assert.equal(ok.warns.some((w) => w.includes("settings replay")), false);
    assert.equal(ok.ready.settingsReplayError, null);
    const bad = await run(() => ({ kind: "error", error: { code: "bad_request", message: "nope" } }));
    assert.ok(bad.warns.some((w) => w.includes("initial settings replay rejected") && w.includes("bad_request")));
    assert.equal(bad.ready.settingsReplayError, "nope");
    assert.equal(bad.attached, true, "non-poisoned error must not abort the init-port handshake");

    // RC15-6-17: invalid/missing `crash-recovery.ttd2` falls back to `crash-recovery.ttd2.bak`.
    await withTempDir("ttd-w15-6-17-", async (dir) => {
      const rec = path.join(dir, "crash-recovery.ttd2");
      const loaded = [];
      fs.writeFileSync(rec, Buffer.from("garbage-primary"));
      fs.writeFileSync(`${rec}.bak`, VALID_TTD2("BAK"));
      const extra = { loadTtd2Bytes: (b) => { loaded.push(Buffer.from(b).length); return loaded.length === 1 ? json({ ok: false, error: "bad" }) : json({ ok: true, year: 1200, season: 0 }); } };
      await withMockSimProcess(simClass(() => ({ kind: "pong" }), extra), async (h) => {
        await h.parentHandler({ data: { type: "init-port", restoreRecovery: true, recoveryTtd2Path: rec }, ports: [h.fakePort] });
        const ready = h.parentMsgs.find((m) => m.type === "sim-ready");
        assert.equal(ready.worldRestored, true);
        assert.equal(ready.restoreError, null);
      });
      assert.deepEqual(loaded, ["garbage-primary".length, VALID_TTD2("BAK").length]);
    });
  });

  // RC15-6-02 (P1) + RC15-6-20 + RC15-6-26: clean quit keeps new worlds, default-world mutations, no ring clobber.
  await test("rc15_6_02_clean_quit_autosaves_new_worlds_and_default_world_mutations", async () => {
    const reply = (_o, k) => (k === "pass_season" ? REPORT : SUMMARY);
    for (const kind of ["new_game", "succeed_life", "possess_npc", "set_observer_mode", "finalize_sandbox_death"]) {
      assert.deepEqual(await quitAfter([{ kind }], reply), ["autosave_1.ttd2"], `${kind} then quit must autosave`);
    }
    // (b) default `SimHost::new(seed)` world: a season-advancing `post` is flushed on quit.
    assert.deepEqual(await quitAfter([{ kind: "pass_season" }], reply), ["autosave_1.ttd2"]);
    // (c) `load_ttd2` is already on disk, so a quit right after it must not rotate/clobber the ring.
    const SENTINEL = VALID_TTD2("SENTINEL");
    const sentinel = (dir) => fs.writeFileSync(path.join(dir, "autosave_1.ttd2"), SENTINEL);
    const untouched = (dir) => assert.deepEqual(fs.readFileSync(path.join(dir, "autosave_1.ttd2")), SENTINEL);
    assert.deepEqual(
      await quitAfter([{ kind: "load_ttd2", base64_bytes: "AA==" }], reply, { setup: sentinel, inspect: untouched }),
      ["autosave_1.ttd2"],
    );
    // RC15-6-20: a regex false-positive on a valid, non-whitelisted reply kind still gets bookkeeping.
    const falsePositive = () => ({ kind: "custom_ok", detail: { kind: "error" }, year: 1200, season: 1 });
    assert.deepEqual(await quitAfter([{ kind: "pass_season" }], falsePositive, { raw: true }), ["autosave_1.ttd2"]);
    // RC15-6-26: `load_from_slot` never replaces the world, so it is not a world-replace command.
    assert.equal(protocol.isWorldReplaceCommand("load_from_slot", null, null), false);
    assert.equal(protocol.isWorldReplaceCommand("new_game", null, null), true);
    assert.equal(protocol.isCleanWorldReplace("load_ttd2", null, null), true);
    assert.equal(protocol.isCleanWorldReplace("new_game", null, null), false);
    const misc = (op) => ({ command: { kind: "world_misc_op", op } });
    // RC16-6-03: `end_playthrough` mutates retirement/karma/observer state in memory and must stay dirty.
    assert.equal(protocol.isCleanWorldReplace("end_playthrough", null, null), false);
    assert.equal(protocol.isCleanWorldReplace("world_misc_op", misc("end_playthrough"), null), false);
    assert.equal(protocol.isWorldDirtyingCommand("end_playthrough", null, null), true);
    assert.equal(protocol.isWorldDirtyingCommand("world_misc_op", misc("end_playthrough"), null), true);
    assert.equal(protocol.isCleanWorldReplace("world_misc_op", misc("retire_peacefully"), null), false);
    assert.ok(protocol.NON_FAULT_REPLY_KIND_RE.test('{"kind":"settings"'));
  });

  // RC15-6-06, RC15-6-16 (IC-W15-M4-07 / IC-W15-M1-SETTINGS), RC15-6-03 settings drain.
  await test("rc15_6_settings_defaults_m1_fields_profile_merge_and_drain", async () => {
    const d = settings.buildDefaultDesktopSettings("en-US");
    assert.deepEqual([d.window_mode, d.audio_master, d.audio_sfx, d.audio_ui], ["fullscreen", 80, 80, 80]);
    assert.deepEqual(
      [d.letter_hotkeys, d.vsync, d.fight_speed, d.fight_auto_pace, d.spirit_stone_format, d.new_player_hints, d.quiet_season_mode],
      [true, true, 1, true, "plain", true, "toast"],
    );
    const clean = settings.sanitizeDesktopSettings({ letter_hotkeys: false, vsync: "yes", fight_speed: 3, fight_auto_pace: false, spirit_stone_format: " graded ", new_player_hints: false, quiet_season_mode: "popup" });
    assert.deepEqual(clean, { letter_hotkeys: false, fight_auto_pace: false, spirit_stone_format: "graded", new_player_hints: false });
    assert.equal(settings.sanitizeDesktopSettings({ fight_speed: 4 }).fight_speed, 4);
    const patch = settings.buildSimSettingsPatch({ fight_speed: 2, quiet_season_mode: "modal" }, "en");
    assert.deepEqual([patch.fight_speed, patch.quiet_season_mode, patch.vsync, patch.letter_hotkeys], [2, "modal", null, null]);
    for (const key of ["letter_hotkeys", "vsync", "fight_speed", "fight_auto_pace", "spirit_stone_format", "new_player_hints", "quiet_season_mode"]) {
      assert.ok(key in patch, `sim patch must forward ${key}`);
    }
    await withTempDir("ttd-w15-6-06-", async (dir) => {
      const file = path.join(dir, "settings.json");
      assert.equal(await settings.writeSettingsFile(file, { profile: { achievements: ["first_blood"] } }, "en"), true);
      assert.equal(await settings.writeSettingsFile(file, { profile: { completed_runs: 3 } }, "en"), true);
      assert.deepEqual(settings.readSettingsFile(file, "en").settings.profile, { achievements: ["first_blood"], completed_runs: 3 });
      const pending = settings.writeSettingsFile(file, { audio_master: 33 }, "en");
      await settings.drainAllSettingsWrites(3000);
      assert.equal(settings.readSettingsFile(file, "en").settings.audio_master, 33, "drain must wait for the in-flight write");
      assert.equal(await pending, true);
    });
  });

  // RC15-6-03, -05, -10, -14, -18: save-slot drain, retry-inside-backup, case-variant files, TOCTOU copy, reserved delete.
  await test("rc15_6_save_slots_drain_retry_case_variants_copy_and_reserved_delete", async () => {
    await withTempDir("ttd-w15-6-slots-", async (dir) => {
      const A = VALID_TTD2("A");
      const B = VALID_TTD2("B");
      const target = path.join(dir, "slot_1.ttd2");
      // RC15-6-05: transient EBUSY while validating the existing target is retried, not fatal.
      assert.equal((await slots.writeSaveSlot(dir, "slot_1", new Uint8Array(A), makeSlotMeta("slot_1"))).ok, true);
      const origLstat = fs.promises.lstat;
      let busy = 1;
      fs.promises.lstat = async (p, ...rest) => {
        if (p === target && busy > 0) { busy -= 1; const e = new Error("busy"); e.code = "EBUSY"; throw e; }
        return origLstat.call(fs.promises, p, ...rest);
      };
      try {
        const res = await slots.writeSaveSlot(dir, "slot_1", new Uint8Array(B), makeSlotMeta("slot_1"));
        assert.equal(res.ok, true, res.error ?? "");
      } finally { fs.promises.lstat = origLstat; }
      assert.deepEqual(fs.readFileSync(target), B);
      assert.deepEqual(fs.readFileSync(`${target}.bak`), A);

      // RC15-6-14: the validated bytes are copied before the async queue (caller mutation cannot leak in).
      const view = new Uint8Array(A);
      const copied = slots.writeSaveSlot(dir, "slot_2", view, makeSlotMeta("slot_2"));
      view.fill(0);
      assert.equal((await copied).ok, true);
      assert.deepEqual(fs.readFileSync(path.join(dir, "slot_2.ttd2")), A);

      // RC15-6-03: drain waits for a write stuck mid-rename.
      const origRename = fs.promises.rename;
      fs.promises.rename = async (s, d) => { await sleep(80); return origRename.call(fs.promises, s, d); };
      try {
        const inflight = slots.writeSaveSlot(dir, "slot_3", new Uint8Array(B), makeSlotMeta("slot_3"));
        await slots.drainAllSaveSlotOps(3000);
        assert.equal(fs.existsSync(path.join(dir, "slot_3.ttd2")), true, "drain must wait for in-flight slot write");
        assert.equal((await inflight).ok, true);
      } finally { fs.promises.rename = origRename; }

      // RC15-6-10: an uppercase `.TTD2` file is readable, listed once, and deletable by slot id.
      fs.writeFileSync(path.join(dir, "slot_up.TTD2"), A);
      assert.equal(slots.readSaveSlot(dir, "slot_up"), A.toString("base64"));
      assert.equal(slots.listSaveSlots(dir).filter((s) => s.slot_id === "slot_up").length, 1);
      assert.equal(await slots.deleteSaveSlot(dir, "slot_up"), true);
      assert.equal(fs.readdirSync(dir).some((f) => f.toLowerCase() === "slot_up.ttd2"), false);

      // RC15-6-18: reserved rotating autosaves are never deletable from the renderer.
      fs.writeFileSync(path.join(dir, "autosave_1.ttd2"), A);
      for (const id of ["autosave", "autosave_1", "AUTOSAVE_2"]) assert.equal(await slots.deleteSaveSlot(dir, id), false);
      assert.equal(fs.existsSync(path.join(dir, "autosave_1.ttd2")), true);
    });
  });

  // RC15-6-30: a sim respawned by `ensureSpawned()` (macOS re-activate) must still restore recovery.
  await test("rc15_6_30_respawn_via_ensure_spawned_still_restores_recovery", () => {
    const Module = require("node:module");
    const origLoad = Module._load;
    const children = [];
    const electron = {
      app: { isPackaged: false },
      MessageChannelMain: class { constructor() { this.port1 = { close() {} }; this.port2 = { close() {} }; } },
      utilityProcess: {
        fork: () => {
          const handlers = {};
          const child = { sent: [], on: (ev, cb) => { handlers[ev] = cb; }, emit: (ev, arg) => handlers[ev]?.(arg), postMessage: (m) => child.sent.push(m), kill() {} };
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
      let win = null;
      const broker = require(dist("sim-broker.js")).createSimBroker({
        isSpikeMode: false, getMainWindow: () => win, isQuitting: () => false,
        resolveSavesDir: () => "saves", resolveCrashRecoveryPath: () => "crash-recovery.ttd2",
      });
      broker.spawnInitial();
      children[0].emit("exit", 70); // sim crashes while no window is mounted
      broker.ensureSpawned();
      win = { isDestroyed: () => false, webContents: { postMessage() {}, send() {} } };
      assert.equal(broker.brokerSimPort(win), true);
      const initMsg = children[1].sent.find((m) => m.type === "init-port");
      assert.ok(initMsg, "expected init-port message on respawned sim");
      assert.equal(initMsg.restoreRecovery, true);
      broker.clearPendingRestartDelivery();
    } finally {
      Module._load = origLoad;
      delete require.cache[dist("sim-broker.js")];
    }
  });

  // RC15-6-13 runtime gate + source-order guards for Electron-only modules (index/ipc/broker/steam typings).
  await test("rc15_6_smoke_gate_and_electron_main_source_guards", () => {
    const gate = (isPackaged, envAllow, ttdSmokeBuild) => isPackagedSmokeAllowed({ isPackaged, envAllow, ttdSmokeBuild });
    assert.equal(gate(true, "1", true), true);
    assert.equal(gate(true, "1", undefined), false, "retail asar without marker ignores ambient env");
    assert.equal(gate(true, "1", "true"), false);
    assert.equal(gate(true, undefined, true), false);
    assert.equal(gate(false, undefined, undefined), true);
    const url = (isPackaged, envAllow, ttdSmokeBuild) => resolveMainWindowAppUrl({ isPackaged, envAllow, ttdSmokeBuild });
    assert.equal(url(true, "1", true), "app://local/?e2e=1");
    assert.equal(url(true, "1", undefined), "app://local/", "retail ignores ambient env and opens the Title Screen");
    assert.equal(url(true, undefined, true), "app://local/");
    assert.equal(url(false, undefined, undefined), "app://local/");
    assert.equal(url(false, "1", undefined), "app://local/?e2e=1");
    const src = (f) => fs.readFileSync(main(f), "utf8");
    const index = src("index.ts");
    assert.ok(/devUrl\.href : resolveMainWindowAppUrl\(SMOKE_GATE\)/.test(index), "RC-W3CL05-01: main window uses the guarded URL");
    const drainAt = index.indexOf("await Promise.allSettled([drainAllSaveSlotOps()");
    assert.ok(drainAt > 0 && drainAt < index.indexOf("steam.verifyCloudSaves(savesDir)"), "RC15-6-03: drain before verifyCloudSaves");
    assert.ok(/if \(cleanSimExit\) \{\s*cleanupCrashRecoveryFiles\(\);/.test(index), "RC15-6-12: recovery kept after forced kill");
    assert.ok(index.includes("ttdSmokeBuild"), "RC15-6-13");
    const broker = src("sim-broker.ts");
    assert.ok(/wedged\.kill\(\)/.test(broker) && broker.includes("pendingCrashRecovery"), "RC15-6-04 / RC15-6-30");
    assert.ok(src("ipc-handlers.ts").includes("sanitizeDesktopSettings(rawSettings)"), "RC15-6-07");
    assert.ok(src("steam-controller.ts").includes("ioError?: boolean"), "RC15-6-19");
  });
}
