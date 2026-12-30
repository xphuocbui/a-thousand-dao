"use strict";

/**
 * Synchronous JS-loop simulation host running inside Electron's utilityProcess.
 * Blueprint §3.2: NO inner Rust std::thread, NO worker_threads, NO mpsc/TSFN.
 */

const fs = require("node:fs");
const path = require("node:path");
const {
  decoder,
  encoder,
  READ_ONLY_COMMANDS,
  NON_SIM_UI_COMMANDS,
  FAULT_PREFIX_RE,
  NON_FAULT_REPLY_KIND_RE,
  toUint8Array,
  encodeCommandFallback,
  safeParseJson,
  readEnvelopeMeta,
  shouldMarkWorldDirty,
  isWorldReplaceCommand,
  isCleanWorldReplace,
  isSeasonAdvancingCommand,
  isSeasonReportReplyPrefix,
  normalizeWireError,
  extractReplySimHash,
  extractReplyYearSeasonFromPrefix,
  computeSeasonDelta,
} = require("./sim-protocol.js");
const { isPoisonedFault, saveRecoverySnapshot } = require("./sim-persistence.js");
const { createParentMessageHandler, handleStepOp } = require("./sim-control.js");

const ALLOW_TEST_CRASH = process.argv.includes("--allow-test-crash");
const RECOVERY_SAVE_INTERVAL_SEASONS = 4;

let port = null;
let activePortCleanup = null;
let sim = null;
let addonPath = null;
let dataPreloaded = false;
let dataLoadError = null;
let y200FixturePath = null;
let recoveryTtd2Path = null;
let savesDir = null;
let hasLoadedWorld = false;
let worldDirtySinceAutosave = false;
let worldDirtySeq = 0;
let inFlightAutosaveDirtySeq = null;
let lastExitSlotSaveDirtySeq = null;
let shuttingDown = false;
let isPackagedFlag = null;
let restartScheduled = false;
let seasonsSinceRecoverySave = 0;
let deferredSnapshotTimer = null;
let deferredSnapshotAlsoAutosave = false;
let revision = 0;
let lastYear = null;
let lastSeason = 0;
let lastAbsSeason = null;
let activeRun = null;

function resolveSimAddonPath() {
  const isPackagedAsar = isPackagedFlag !== null ? isPackagedFlag : __dirname.includes("app.asar");
  if (isPackagedAsar) {
    if (typeof process.resourcesPath !== "string" || process.resourcesPath.length === 0) {
      return null;
    }
    const packagedCandidate = path.join(process.resourcesPath, "native", "napi-sim.node");
    return fs.existsSync(packagedCandidate) ? packagedCandidate : null;
  }
  const candidates = [];
  if (typeof process.resourcesPath === "string" && process.resourcesPath.length > 0) {
    candidates.push(path.join(process.resourcesPath, "native", "napi-sim.node"));
  }
  candidates.push(path.resolve(__dirname, "../../native/napi-sim.node"));
  candidates.push(path.resolve(__dirname, "../../../../edge/napi-sim/napi-sim.node"));
  for (const candidate of candidates) {
    if (candidate.length > 0 && fs.existsSync(candidate)) {
      return candidate;
    }
  }
  return null;
}

function ensureSimLoaded(seedDecimal) {
  if (sim !== null) {
    return;
  }
  const resolved = resolveSimAddonPath();
  if (resolved === null) {
    throw new Error("napi-sim.node not found in staged native/ or edge/napi-sim/");
  }
  const addon = require(resolved);
  if (!addon || typeof addon.SimAddon !== "function") {
    throw new Error(`napi-sim.node at ${resolved} does not export SimAddon`);
  }
  const seed =
    typeof seedDecimal === "string" && seedDecimal.length > 0
      ? seedDecimal
      : typeof process.env.TTD_SIM_SEED === "string" && process.env.TTD_SIM_SEED.length > 0
        ? process.env.TTD_SIM_SEED
        : undefined;
  sim = new addon.SimAddon(seed);
  addonPath = resolved;
}

function syncCalendar(year, season) {
  const hasExplicitYear = typeof year === "number" && Number.isFinite(year);
  const hasSeason = typeof season === "number" && Number.isFinite(season);
  const nextSeason = hasSeason ? season : lastSeason;
  let nextYear = hasExplicitYear ? year : lastYear;
  if (!hasExplicitYear && hasSeason && lastYear !== null && nextSeason < lastSeason) {
    nextYear = lastYear + 1;
  }
  lastYear = nextYear;
  lastSeason = nextSeason;
  if (nextYear !== null && typeof nextSeason === "number") {
    const candidateAbs = nextYear * 4 + nextSeason;
    if (lastAbsSeason === null || candidateAbs >= lastAbsSeason || hasExplicitYear) {
      lastAbsSeason = candidateAbs;
    }
  }
}

function maybeRestartIfPoisoned(value) {
  if (!restartScheduled && isPoisonedFault(value)) {
    restartScheduled = true;
    // Let Electron main run its clean restart + crash-recovery flow instead of staying bricked.
    setTimeout(() => process.exit(70), 25);
  }
}

function markWorldDirty() {
  // A mutating `post` on the default `SimHost::new(seed)` world must still be flushed on quit (RC15-6-02).
  hasLoadedWorld = true;
  worldDirtySinceAutosave = true;
  worldDirtySeq += 1;
}

/**
 * Post-`sim.post` bookkeeping for a successful world-replacing command. Loads from disk /
 * ended playthroughs stay clean; `new_game`, `succeed_life`, `possess_npc`, `set_observer_mode`,
 * `finalize_sandbox_death` keep the new world dirty so a clean quit rotates an autosave for it
 * (`crash-recovery.ttd2` alone is deleted on clean exit).
 */
function applyWorldReplace(cmdKind, cmdObj, inputBytes) {
  hasLoadedWorld = true;
  seasonsSinceRecoverySave = 0;
  lastExitSlotSaveDirtySeq = null;
  cancelDeferredRecoverySnapshot();
  if (isCleanWorldReplace(cmdKind, cmdObj, inputBytes)) {
    worldDirtySinceAutosave = false;
  } else {
    markWorldDirty();
  }
  writeCrashRecoverySnapshot({ alsoWriteAutosave: false });
  if (process.parentPort && typeof process.parentPort.postMessage === "function") {
    process.parentPort.postMessage({ type: "world-healthy" });
  }
}

function isExitAutosaveSaveToSlot(cmdKind, cmdObj, inputBytes) {
  if (cmdKind !== "save_to_slot") return false;
  if (cmdObj && typeof cmdObj === "object" && cmdObj.command && typeof cmdObj.command === "object") {
    return cmdObj.command.slot_id === "autosave_exit";
  }
  if (inputBytes) {
    const parsed = safeParseJson(inputBytes).value;
    return Boolean(parsed && parsed.command && parsed.command.slot_id === "autosave_exit");
  }
  return false;
}

/** Marks a season-advancing command dirty and fires the periodic recovery + autosave snapshot. */
function applySeasonAdvance(prevAbs, year, season) {
  markWorldDirty();
  seasonsSinceRecoverySave += computeSeasonDelta(prevAbs, year, season);
  if (seasonsSinceRecoverySave >= RECOVERY_SAVE_INTERVAL_SEASONS) {
    seasonsSinceRecoverySave = 0;
    cancelDeferredRecoverySnapshot();
    writeCrashRecoverySnapshot({ alsoWriteAutosave: true });
  }
}

function writeCrashRecoverySnapshot(options = {}) {
  const alsoWriteAutosave = Boolean(options && options.alsoWriteAutosave === true);
  const skipRecovery = Boolean(options && options.skipRecovery === true);
  const keepDirty = Boolean(options && options.keepDirty === true);
  const snapshotDirtySeq = worldDirtySeq;
  if (alsoWriteAutosave && !keepDirty) inFlightAutosaveDirtySeq = snapshotDirtySeq;
  const started = saveRecoverySnapshot({
    sim, recoveryTtd2Path, savesDir, alsoWriteAutosave, skipRecovery,
    onPoisoned: maybeRestartIfPoisoned,
    onAutosaveSaved: alsoWriteAutosave && !keepDirty
      ? () => {
          if (inFlightAutosaveDirtySeq === snapshotDirtySeq) inFlightAutosaveDirtySeq = null;
          if (worldDirtySeq === snapshotDirtySeq) worldDirtySinceAutosave = false;
        }
      : null,
    onAutosaveFailed: alsoWriteAutosave
      ? () => {
          if (inFlightAutosaveDirtySeq === snapshotDirtySeq) inFlightAutosaveDirtySeq = null;
          worldDirtySinceAutosave = true;
        }
      : null,
  });
  if (!started && alsoWriteAutosave && !keepDirty && inFlightAutosaveDirtySeq === snapshotDirtySeq) {
    inFlightAutosaveDirtySeq = null;
  }
  return started;
}

function flushOutgoingAutosaveBeforeReplace() {
  cancelDeferredRecoverySnapshot();
  if (hasLoadedWorld && worldDirtySinceAutosave && inFlightAutosaveDirtySeq !== worldDirtySeq) {
    // RC16-6-06: keep dirty bit set until the replacement command actually returns Ok.
    writeCrashRecoverySnapshot({ skipRecovery: true, alsoWriteAutosave: true, keepDirty: true });
  }
}

function flushAutosaveOnShutdown() {
  cancelDeferredRecoverySnapshot();
  if (!hasLoadedWorld || !worldDirtySinceAutosave || inFlightAutosaveDirtySeq === worldDirtySeq) {
    return true;
  }
  return writeCrashRecoverySnapshot({ skipRecovery: true, alsoWriteAutosave: true });
}

function cancelDeferredRecoverySnapshot() {
  if (deferredSnapshotTimer !== null) { clearTimeout(deferredSnapshotTimer); deferredSnapshotTimer = null; }
  deferredSnapshotAlsoAutosave = false;
}

function scheduleDeferredRecoverySnapshot(alsoWriteAutosave) {
  deferredSnapshotAlsoAutosave = deferredSnapshotAlsoAutosave || alsoWriteAutosave;
  if (deferredSnapshotTimer !== null) return;
  deferredSnapshotTimer = setTimeout(() => {
    const writeAuto = deferredSnapshotAlsoAutosave;
    deferredSnapshotTimer = null;
    deferredSnapshotAlsoAutosave = false;
    if (worldDirtySinceAutosave) writeCrashRecoverySnapshot({ alsoWriteAutosave: writeAuto });
  }, 0);
}

function flushDeferredRecoverySnapshot() {
  if (deferredSnapshotTimer === null) return;
  const writeAuto = deferredSnapshotAlsoAutosave;
  cancelDeferredRecoverySnapshot();
  if (hasLoadedWorld && worldDirtySinceAutosave) writeCrashRecoverySnapshot({ alsoWriteAutosave: writeAuto });
}

function cancelActiveRun(message, options = {}) {
  if (activeRun === null) return { cancelled: false, completedSteps: 0 };
  const run = activeRun;
  activeRun = null;
  run.cancelled = true;
  if (run.timer !== null) { clearTimeout(run.timer); run.timer = null; }
  if (port !== null) {
    try {
      port.postMessage({
        op: "step", reqId: run.reqId,
        reply: { ok: false, cancelled: true, completedSteps: run.completed, season: lastSeason, error: { code: "cancelled", message } },
      });
    } catch { /* Old port may already be closing. */ }
  }
  if (!options.skipSnapshot && run.completed > 0 && worldDirtySinceAutosave) {
    seasonsSinceRecoverySave = 0;
    scheduleDeferredRecoverySnapshot(true);
  }
  return { cancelled: true, completedSteps: run.completed };
}

function recordStepCompletion(value) {
  revision += 1;
  syncCalendar(value.year, value.season);
  hasLoadedWorld = true;
  markWorldDirty();
  seasonsSinceRecoverySave += 1;
  if (seasonsSinceRecoverySave >= RECOVERY_SAVE_INTERVAL_SEASONS) {
    seasonsSinceRecoverySave = 0;
    cancelDeferredRecoverySnapshot();
    writeCrashRecoverySnapshot({ alsoWriteAutosave: true });
  }
}

function detachCurrentPort() {
  if (activePortCleanup !== null) {
    const cleanup = activePortCleanup;
    activePortCleanup = null;
    cleanup();
  }
  if (port !== null) {
    const oldPort = port;
    port = null;
    try { oldPort.close(); } catch { /* Port already closed. */ }
  }
}

function attachPort(nextPort) {
  detachCurrentPort();
  port = nextPort;
  const boundPort = nextPort;
  const listener = (event) => {
    if (port !== boundPort || shuttingDown) return;
    handlePortMessage(event, boundPort);
  };
  activePortCleanup = () => {
    if (typeof boundPort.off === "function") boundPort.off("message", listener);
    else if (typeof boundPort.removeListener === "function") boundPort.removeListener("message", listener);
  };
  boundPort.on("message", listener);
  boundPort.start();
}

function handlePortMessage(event, boundPort) {
  const req = event.data;
  if (shuttingDown || !req || typeof req !== "object" || typeof req.reqId !== "number" || port !== boundPort) {
    return;
  }

  if (req.op === "post") {
    try {
      ensureSimLoaded();
      const inputBytes = toUint8Array(req.bytes) || encodeCommandFallback(req.cmd);
      const { isCommand, cmdKind } = readEnvelopeMeta(req.cmd, inputBytes, req.commandKind);
      const isWorldReplace = isCommand && isWorldReplaceCommand(cmdKind, req.cmd, inputBytes);
      if (
        isCommand &&
        activeRun !== null &&
        (cmdKind === null ||
          (!NON_SIM_UI_COMMANDS.has(cmdKind) && !READ_ONLY_COMMANDS.has(cmdKind)))
      ) {
        if (isWorldReplace) {
          cancelActiveRun(`step run cancelled by ${cmdKind}`, { skipSnapshot: true });
        } else if (req.rawBytes === true) {
          const busyBytes = encoder.encode(
            JSON.stringify({
              kind: "error",
              error: { code: "busy", message: "multi-step run in progress" },
            }),
          );
          boundPort.postMessage({ op: "post", reqId: req.reqId, replyBytes: busyBytes });
          return;
        } else {
          boundPort.postMessage({
            op: "post",
            reqId: req.reqId,
            reply: {
              ok: false,
              error: { code: "busy", message: "multi-step run in progress" },
            },
          });
          return;
        }
      }

      // IC-W14-M3-02: flush outgoing dirty world to rotating autosave BEFORE world replacement.
      if (isWorldReplace) {
        flushOutgoingAutosaveBeforeReplace();
      }

      const replyBytes = sim.post(inputBytes);

      // Fast path for `rawBytes === true`: avoid full JSON.parse on 64-256 KiB payloads.
      if (req.rawBytes === true) {
        const head = decoder.decode(replyBytes.subarray(0, Math.min(replyBytes.byteLength, 256)));
        const looksLikeFault =
          FAULT_PREFIX_RE.test(head) ||
          (/"kind"\s*:\s*"(sim_fault|error)"/.test(head) && !NON_FAULT_REPLY_KIND_RE.test(head)) ||
          (!/"kind"\s*:/.test(head) &&
            /"kind"\s*:\s*"(sim_fault|error)"/.test(
              decoder.decode(replyBytes.subarray(Math.max(0, replyBytes.byteLength - 512))),
            ));
        let isFaultReply = false;
        if (looksLikeFault) {
          const { value: faultVal } = safeParseJson(replyBytes);
          maybeRestartIfPoisoned(faultVal);
          // RC15-6-20: a regex false-positive on a valid reply kind must still get command bookkeeping.
          isFaultReply =
            faultVal === null || faultVal.kind === "error" || faultVal.kind === "sim_fault";
        }
        if (!isFaultReply && isCommand) {
          if (cmdKind === null || !READ_ONLY_COMMANDS.has(cmdKind)) {
            revision += 1;
          }
          if (!isWorldReplace && shouldMarkWorldDirty(cmdKind)) {
            markWorldDirty();
          } else if (isExitAutosaveSaveToSlot(cmdKind, req.cmd, inputBytes)) {
            lastExitSlotSaveDirtySeq = worldDirtySeq;
          }
          const prevAbs = lastAbsSeason;
          const cal = extractReplyYearSeasonFromPrefix(head);
          if (cal.year !== null || cal.season !== null) {
            syncCalendar(cal.year, cal.season);
          }
          const replyAdvanced =
            isSeasonReportReplyPrefix(head) ||
            (prevAbs !== null && lastAbsSeason !== null && lastAbsSeason > prevAbs);
          if (isWorldReplace) {
            applyWorldReplace(cmdKind, req.cmd, inputBytes);
          } else if (replyAdvanced || isSeasonAdvancingCommand(cmdKind, req.cmd, inputBytes)) {
            applySeasonAdvance(prevAbs, cal.year, cal.season);
          }
        }
        boundPort.postMessage({
          op: "post",
          reqId: req.reqId,
          replyBytes,
        });
        return;
      }

      const { text, value } = safeParseJson(replyBytes);
      if (value === null || typeof value !== "object") {
        boundPort.postMessage({
          op: "post",
          reqId: req.reqId,
          reply: {
            ok: false,
            error: { code: "sim_fault", message: "corrupt or unparseable reply from napi-sim" },
          },
        });
        return;
      }
      const isFault = value.kind === "error" || value.kind === "sim_fault";

      if (isFault) {
        maybeRestartIfPoisoned(value);
        boundPort.postMessage({
          op: "post",
          reqId: req.reqId,
          reply: {
            ok: false,
            error: normalizeWireError(value),
          },
        });
        return;
      }

      if (isCommand) {
        const prevAbs = lastAbsSeason;
        if (typeof value.year === "number" || typeof value.season === "number") {
          syncCalendar(value.year, value.season);
        }
        if (cmdKind === null || !READ_ONLY_COMMANDS.has(cmdKind)) {
          revision += 1;
        }
        if (!isWorldReplace && shouldMarkWorldDirty(cmdKind)) {
          markWorldDirty();
        } else if (isExitAutosaveSaveToSlot(cmdKind, req.cmd, inputBytes)) {
          lastExitSlotSaveDirtySeq = worldDirtySeq;
        }
        const replyAdvanced =
          value.kind === "season_report" ||
          (prevAbs !== null && lastAbsSeason !== null && lastAbsSeason > prevAbs);
        if (isWorldReplace) {
          applyWorldReplace(cmdKind, req.cmd, inputBytes);
        } else if (replyAdvanced || isSeasonAdvancingCommand(cmdKind, req.cmd, inputBytes)) {
          applySeasonAdvance(prevAbs, value.year, value.season);
        }
      }

      boundPort.postMessage({
        op: "post",
        reqId: req.reqId,
        reply: {
          ok: true,
          revision,
          simHash: extractReplySimHash(value),
          rngState: typeof value.rng_state === "string" ? value.rng_state : "0",
          payloadJson: text,
        },
      });
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      boundPort.postMessage({
        op: "post",
        reqId: req.reqId,
        reply: {
          ok: false,
          error: { code: "sim_fault", message },
        },
      });
    }
    return;
  }

  if (req.op === "cancel") {
    const startMs = Date.now();
    const shouldCancel =
      activeRun !== null &&
      (req.targetReqId === undefined || activeRun.reqId === req.targetReqId);
    const res = shouldCancel ? cancelActiveRun("step run cancelled") : { cancelled: false, completedSteps: 0 };
    boundPort.postMessage({
      op: "cancel", reqId: req.reqId,
      reply: { ok: true, cancelled: res.cancelled, completedSteps: res.completedSteps, elapsedMs: Date.now() - startMs },
    });
    return;
  }

  if (req.op === "test-crash" && ALLOW_TEST_CRASH) { process.exit(137); }

  if (req.op === "step") {
    handleStepOp(req, {
      getPort: () => (port === boundPort ? boundPort : null),
      ensureSimLoaded: () => { ensureSimLoaded(); return sim; },
      cancelActiveRun,
      maybeRestartIfPoisoned,
      getActiveRun: () => activeRun,
      setActiveRun: (run) => { activeRun = run; },
      recordStepCompletion,
      getRevision: () => revision,
      getLastSeason: () => lastSeason,
    });
    return;
  }

  if (req.op === "dispose") {
    cancelActiveRun("port disposed");
    try { boundPort.postMessage({ op: "dispose", reqId: req.reqId, ok: true }); } catch { /* closing */ }
    if (port === boundPort) detachCurrentPort();
  }
}

process.parentPort.on(
  "message",
  createParentMessageHandler({
    allowTestCrash: ALLOW_TEST_CRASH,
    cancelActiveRun,
    maybeRestartIfPoisoned,
    syncCalendar,
    ensureSimLoaded: (seedDecimal) => {
      ensureSimLoaded(seedDecimal);
      return sim;
    },
    isDataPreloaded: () => dataPreloaded,
    getDataLoadError: () => dataLoadError,
    setDataLoadState: (loaded, err) => {
      dataPreloaded = loaded;
      dataLoadError = err;
    },
    getAddonPath: () => addonPath,
    getY200FixturePath: () => y200FixturePath,
    setY200FixturePath: (p) => { y200FixturePath = p; },
    getRecoveryTtd2Path: () => recoveryTtd2Path,
    setRecoveryTtd2Path: (p) => { recoveryTtd2Path = p; },
    setSavesDir: (dir) => { savesDir = dir; },
    setIsPackaged: (flag) => { isPackagedFlag = flag; },
    markShuttingDown: () => { shuttingDown = true; },
    markWorldLoaded: () => { hasLoadedWorld = true; },
    markWorldRestoredDirty: () => markWorldDirty(),
    markExitAutosaveCommitted: () => {
      if (lastExitSlotSaveDirtySeq !== null && worldDirtySeq === lastExitSlotSaveDirtySeq) {
        worldDirtySinceAutosave = false;
      }
      lastExitSlotSaveDirtySeq = null;
    },
    isWorldDirty: () => worldDirtySinceAutosave,
    bumpRevision: () => { revision += 1; },
    resetRecoveryCounterAndSave: () => {
      worldDirtySinceAutosave = false;
      seasonsSinceRecoverySave = 0;
      cancelDeferredRecoverySnapshot();
      writeCrashRecoverySnapshot({ alsoWriteAutosave: false });
    },
    cancelDeferredRecoverySnapshot,
    flushDeferredRecoverySnapshot,
    flushOutgoingAutosaveBeforeReplace,
    flushAutosaveOnShutdown,
    flushAutosaveIfDirty: () => {
      if (hasLoadedWorld && worldDirtySinceAutosave) writeCrashRecoverySnapshot({ alsoWriteAutosave: true });
    },
    attachPort,
    closePort: detachCurrentPort,
    disposeSim: () => { sim = null; },
  }),
);
