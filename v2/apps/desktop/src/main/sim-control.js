"use strict";

/**
 * Parent-port control-message handlers (`init-port`, `import-y200`, `test-crash`, `shutdown`)
 * extracted from `sim-process.js` to keep `sim-process.js <= 600` LOC.
 */

const fs = require("node:fs");
const path = require("node:path");
const { flushPendingAtomicWrites, isPoisonedFault } = require("./sim-persistence.js");
const { encoder, normalizeWireError, safeParseJson } = require("./sim-protocol.js");

function quarantineFailedRecoveryFiles(recoveryPath) {
  let movedAny = false;
  const quarantineDir = path.join(path.dirname(recoveryPath), "saves-quarantine");
  const stamp = Date.now();
  for (const candidate of [recoveryPath, `${recoveryPath}.bak`]) {
    if (!fs.existsSync(candidate)) continue;
    try {
      fs.mkdirSync(quarantineDir, { recursive: true });
      const dest = path.join(quarantineDir, `${stamp}-${path.basename(candidate)}`);
      try {
        fs.renameSync(candidate, dest);
      } catch {
        fs.copyFileSync(candidate, dest);
        fs.rmSync(candidate, { force: true });
      }
      movedAny = true;
    } catch {
      // Best-effort forensic quarantine.
    }
  }
  return movedAny;
}

function closePortQuietly(port) {
  try {
    port.close();
  } catch {
    // Port may already be closed.
  }
}

function preloadSimAndData(msg, ctx) {
  if (typeof msg.isPackaged === "boolean" && typeof ctx.setIsPackaged === "function") ctx.setIsPackaged(msg.isPackaged);
  const sim = ctx.ensureSimLoaded(msg.seed);
  if (!ctx.isDataPreloaded() && typeof msg.dataDir === "string" && msg.dataDir.length > 0 && typeof sim.loadGameDataDir === "function") {
    const { value } = safeParseJson(sim.loadGameDataDir(msg.dataDir));
    if (value && value.ok === true) {
      ctx.setDataLoadState(true, null);
    } else {
      ctx.maybeRestartIfPoisoned(value);
      const loadErr = String((value && (value.error || value.reason)) || "loadGameDataDir failed");
      ctx.setDataLoadState(false, loadErr);
      console.error("[sim-process] native loadGameDataDir failed:", loadErr);
      if (isPoisonedFault(value)) return { sim, poisoned: true };
    }
  }
  return { sim, poisoned: false };
}

function createParentMessageHandler(ctx) {
  return async (event) => {
    const msg = event.data;
    if (!msg || typeof msg !== "object") {
      return;
    }
    if (msg.type === "preload") {
      try { preloadSimAndData(msg, ctx); } catch (err) {
        console.warn("[sim-process] boot preload skipped:", err instanceof Error ? err.message : String(err));
      }
      return;
    }
    if (msg.type === "init-port" && Array.isArray(event.ports) && event.ports[0]) {
      ctx.cancelActiveRun("port rebound");
      ctx.closePort();
      let worldRestored = false;
      let restoreError = null;
      let recoveryQuarantined = false;
      const brokerSeq = typeof msg.brokerSeq === "number" ? msg.brokerSeq : null;
      try {
        const { sim, poisoned } = preloadSimAndData(msg, ctx);
        if (typeof msg.y200Path === "string" && msg.y200Path.length > 0) ctx.setY200FixturePath(msg.y200Path);
        if (typeof msg.recoveryTtd2Path === "string" && msg.recoveryTtd2Path.length > 0) ctx.setRecoveryTtd2Path(msg.recoveryTtd2Path);
        if (typeof msg.savesDir === "string" && msg.savesDir.length > 0) ctx.setSavesDir(msg.savesDir);
        if (poisoned) {
          closePortQuietly(event.ports[0]);
          return;
        }
        const recoveryPath = ctx.getRecoveryTtd2Path();
        if (
          msg.restoreRecovery === true &&
          recoveryPath &&
          typeof sim.loadTtd2Bytes === "function"
        ) {
          let sawRecoveryCandidate = false;
          // RC15-6-17: fall back to `crash-recovery.ttd2.bak` when the primary snapshot is missing/invalid.
          for (const candidate of [recoveryPath, `${recoveryPath}.bak`]) {
            if (!fs.existsSync(candidate)) {
              continue;
            }
            sawRecoveryCandidate = true;
            try {
              const { value } = safeParseJson(sim.loadTtd2Bytes(fs.readFileSync(candidate)));
              if (value && value.ok === true) {
                worldRestored = true;
                restoreError = null;
                // RC16-6-02: crash-recovered worlds are unsaved relative to autosave_*.ttd2 until flushed.
                if (typeof ctx.markWorldRestoredDirty === "function") {
                  ctx.markWorldRestoredDirty();
                } else {
                  ctx.markWorldLoaded();
                }
                ctx.syncCalendar(value.year, value.season);
                ctx.bumpRevision();
                break;
              }
              ctx.maybeRestartIfPoisoned(value);
              if (isPoisonedFault(value)) {
                closePortQuietly(event.ports[0]);
                return;
              }
              restoreError = String(
                (value && (value.error || value.reason)) || "recovery snapshot invalid",
              );
            } catch (err) {
              restoreError = err instanceof Error ? err.message : String(err);
            }
          }
          // RC-W1A-05: quarantine semantically unrecoverable recovery files when addon loaded fine
          // so forensic bytes are preserved without causing an infinite startup restore-failure loop.
          if (sawRecoveryCandidate && !worldRestored && restoreError !== null) {
            recoveryQuarantined = quarantineFailedRecoveryFiles(recoveryPath);
          }
        }
        let settingsReplayError = null;
        if (
          msg.initialSettingsPatch &&
          typeof msg.initialSettingsPatch === "object" &&
          !Array.isArray(msg.initialSettingsPatch) &&
          typeof sim.post === "function"
        ) {
          try {
            const patchLocale =
              typeof msg.initialSettingsPatch.locale === "string"
                ? msg.initialSettingsPatch.locale
                : null;
            // `Command::UpdateSettings { settings }` has no `patch` alias (RC15-6-01 / IC-W15-M4-07).
            const settingsReq = encoder.encode(
              JSON.stringify({
                kind: "command",
                command: { kind: "update_settings", settings: msg.initialSettingsPatch },
                locale: patchLocale,
              }),
            );
            const { value: settingsReply } = safeParseJson(sim.post(settingsReq));
            ctx.maybeRestartIfPoisoned(settingsReply);
            if (isPoisonedFault(settingsReply)) {
              closePortQuietly(event.ports[0]);
              return;
            }
            if (!settingsReply || settingsReply.kind !== "settings") {
              const code = settingsReply && settingsReply.error && settingsReply.error.code;
              settingsReplayError = String(
                (settingsReply &&
                  ((settingsReply.error && settingsReply.error.message) || settingsReply.reason)) ||
                  "unexpected settings reply",
              );
              console.warn(
                "[sim-process] initial settings replay rejected:",
                JSON.stringify({ code: code || null, kind: settingsReply?.kind ?? null }),
                settingsReplayError,
              );
            }
          } catch (err) {
            settingsReplayError = err instanceof Error ? err.message : String(err);
            console.warn("[sim-process] initial settings replay failed:", settingsReplayError);
          }
        }
        process.parentPort.postMessage({
          type: "sim-ready",
          brokerSeq,
          addonLoaded: true,
          dataLoaded: ctx.isDataPreloaded(),
          addonPath: ctx.getAddonPath(),
          worldRestored,
          restoreError,
          recoveryQuarantined,
          settingsReplayError,
          error: ctx.getDataLoadError(),
        });
      } catch (err) {
        const message = err instanceof Error ? err.message : String(err);
        console.error("[sim-process] failed to load napi-sim.node:", message);
        process.parentPort.postMessage({
          type: "sim-ready",
          brokerSeq,
          addonLoaded: false,
          dataLoaded: false,
          addonPath: null,
          worldRestored: false,
          restoreError: message,
          recoveryQuarantined: false,
          error: message,
        });
      }
      ctx.attachPort(event.ports[0]);
      return;
    }

    if (msg.type === "import-y200") {
      ctx.cancelActiveRun("import-y200 started", { skipSnapshot: true });
      const reqId = typeof msg.reqId === "number" ? msg.reqId : 0;
      const targetPath =
        typeof msg.filePath === "string" && msg.filePath.length > 0
          ? msg.filePath
          : ctx.getY200FixturePath();
      if (!targetPath) {
        process.parentPort.postMessage({
          type: "import-y200-reply",
          reqId,
          result: { ok: false, error: "y200 fixture path not configured" },
        });
        return;
      }
      try {
        if (typeof ctx.flushOutgoingAutosaveBeforeReplace === "function") {
          ctx.flushOutgoingAutosaveBeforeReplace();
        }
        const sim = ctx.ensureSimLoaded();
        const lowerTarget = targetPath.toLowerCase();
        const isJsonTarget = lowerTarget.endsWith(".json");
        const isTtd2Target = lowerTarget.endsWith(".ttd2");
        const stemPath = isJsonTarget ? targetPath.slice(0, -5) : targetPath;
        const rawTtd2Path = isJsonTarget ? `${stemPath}.ttd2` : null;
        const b64Ttd2Path = isJsonTarget ? `${stemPath}.ttd2.b64` : null;
        const targetExists = fs.existsSync(targetPath);
        const targetMtimeMs = targetExists ? fs.statSync(targetPath).mtimeMs : 0;
        const isFresh = (candPath) =>
          candPath !== null &&
          fs.existsSync(candPath) &&
          fs.statSync(candPath).mtimeMs >= targetMtimeMs;
        let value = null;
        if (isTtd2Target && targetExists && typeof sim.loadTtd2Bytes === "function") {
          try {
            value = safeParseJson(sim.loadTtd2Bytes(fs.readFileSync(targetPath))).value;
            ctx.maybeRestartIfPoisoned(value);
            if (isPoisonedFault(value)) {
              process.parentPort.postMessage({
                type: "import-y200-reply",
                reqId,
                result: {
                  ok: false,
                  error: String((value && (value.error || value.reason)) || "sim addon poisoned"),
                },
              });
              return;
            }
          } catch (err) {
            value = { ok: false, error: err instanceof Error ? err.message : String(err) };
          }
        } else if (typeof sim.loadTtd2Bytes === "function" && isFresh(rawTtd2Path)) {
          try {
            value = safeParseJson(sim.loadTtd2Bytes(fs.readFileSync(rawTtd2Path))).value;
            ctx.maybeRestartIfPoisoned(value);
            if (isPoisonedFault(value)) {
              process.parentPort.postMessage({
                type: "import-y200-reply",
                reqId,
                result: {
                  ok: false,
                  error: String((value && (value.error || value.reason)) || "sim addon poisoned"),
                },
              });
              return;
            }
          } catch (err) {
            value = { ok: false, error: err instanceof Error ? err.message : String(err) };
          }
        } else if (isFresh(b64Ttd2Path)) {
          try {
            const b64 = fs.readFileSync(b64Ttd2Path, "utf8");
            const loadReq = encoder.encode(
              JSON.stringify({
                kind: "command",
                command: { kind: "load_ttd2", base64_bytes: b64 },
                locale: "en",
              }),
            );
            const parsed = safeParseJson(sim.post(loadReq));
            ctx.maybeRestartIfPoisoned(parsed.value);
            if (isPoisonedFault(parsed.value)) {
              process.parentPort.postMessage({
                type: "import-y200-reply",
                reqId,
                result: {
                  ok: false,
                  error: String(
                    (parsed.value && (parsed.value.error || parsed.value.reason)) ||
                      "sim addon poisoned",
                  ),
                },
              });
              return;
            }
            value =
              parsed.value && parsed.value.kind === "world_summary"
                ? { ok: true, year: parsed.value.year, season: parsed.value.season }
                : {
                    ok: false,
                    error: String(
                      (parsed.value &&
                        ((parsed.value.error && parsed.value.error.message) ||
                          parsed.value.reason)) ||
                        "ttd2 load failed",
                    ),
                  };
          } catch (err) {
            value = { ok: false, error: err instanceof Error ? err.message : String(err) };
          }
        }
        // Fall back to raw JSON import when no fresh .ttd2 exists or pre-encoded load fails.
        if (
          !isTtd2Target &&
          (!value || value.ok !== true) &&
          targetExists &&
          typeof sim.importGodotJsonBytes === "function"
        ) {
          value = safeParseJson(sim.importGodotJsonBytes(fs.readFileSync(targetPath))).value;
          ctx.maybeRestartIfPoisoned(value);
        } else if (!value && !targetExists) {
          value = { ok: false, error: `fixture file not found: ${targetPath}` };
        } else if (!value) {
          value = {
            ok: false,
            error: isTtd2Target
              ? "napi-sim lacks loadTtd2Bytes"
              : "napi-sim lacks importGodotJsonBytes",
          };
        }
        if (value && value.ok === true) {
          ctx.markWorldLoaded();
          ctx.syncCalendar(value.year, value.season);
          ctx.bumpRevision();
          ctx.resetRecoveryCounterAndSave();
        }
        process.parentPort.postMessage({
          type: "import-y200-reply",
          reqId,
          result:
            value && value.ok === true
              ? { ok: true }
              : {
                  ok: false,
                  error: String((value && (value.error || value.reason)) || "import failed"),
                },
        });
        if (value && value.ok === true) {
          process.parentPort.postMessage({ type: "world-healthy" });
        }
      } catch (err) {
        process.parentPort.postMessage({
          type: "import-y200-reply",
          reqId,
          result: { ok: false, error: err instanceof Error ? err.message : String(err) },
        });
      }
      return;
    }

    if (msg.type === "detach-port") {
      const reason = typeof msg.reason === "string" && msg.reason.length > 0 ? msg.reason : "port detached";
      ctx.cancelActiveRun(reason);
      ctx.closePort();
      return;
    }

    if (msg.type === "exit-autosave-committed") {
      if (typeof ctx.markExitAutosaveCommitted === "function") {
        ctx.markExitAutosaveCommitted();
      }
      return;
    }

    if (msg.type === "test-crash" && ctx.allowTestCrash) {
      process.exit(137);
    }

    if (msg.type === "shutdown") {
      if (typeof ctx.markShuttingDown === "function") {
        ctx.markShuttingDown();
      }
      ctx.cancelActiveRun("sim-process shutdown", { skipSnapshot: true });
      ctx.closePort();
      if (typeof ctx.cancelDeferredRecoverySnapshot === "function") {
        ctx.cancelDeferredRecoverySnapshot();
      }
      const saved = typeof ctx.flushAutosaveOnShutdown === "function"
        ? ctx.flushAutosaveOnShutdown()
        : (ctx.flushAutosaveIfDirty(), true);
      const flushed = await flushPendingAtomicWrites(1000);
      const stillDirty = typeof ctx.isWorldDirty === "function" ? ctx.isWorldDirty() : false;
      ctx.disposeSim();
      // RC16-6-02: never exit 0 when shutdown flush failed, timed out, or left the world dirty.
      process.exit(saved !== false && flushed && !stillDirty ? 0 : 1);
    }
  };
}

function normalizeStepError(value) {
  if (value && (value.kind === "error" || value.kind === "sim_fault")) {
    return normalizeWireError(value);
  }
  return {
    code: "sim_fault",
    message:
      value && typeof value.reason === "string"
        ? value.reason
        : "unexpected step reply from napi-sim",
  };
}

/** Handles `step` port operations (single and multi-step) with accurate error normalization. */
function handleStepOp(req, ctx) {
  const startMs = Date.now();
  const port = ctx.getPort();
  if (port === null) {
    return;
  }
  if (
    req.steps !== undefined &&
    (typeof req.steps !== "number" || !Number.isInteger(req.steps) || req.steps < 1)
  ) {
    port.postMessage({
      op: "step",
      reqId: req.reqId,
      reply: {
        ok: false,
        completedSteps: 0,
        error: { code: "invalid_command", message: "steps must be a positive integer" },
      },
    });
    return;
  }
  const totalSteps = req.steps === undefined ? 1 : req.steps;

  let sim;
  try {
    sim = ctx.ensureSimLoaded();
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    port.postMessage({
      op: "step",
      reqId: req.reqId,
      reply: {
        ok: false,
        completedSteps: 0,
        error: { code: "sim_fault", message },
      },
    });
    return;
  }

  if (totalSteps > 1) {
    ctx.cancelActiveRun("step run superseded by new step request");
    const run = {
      reqId: req.reqId,
      remaining: totalSteps,
      completed: 0,
      cancelled: false,
      startMs,
      timer: null,
    };
    ctx.setActiveRun(run);

    const tick = () => {
      const livePort = ctx.getPort();
      if (run.cancelled || ctx.getActiveRun() !== run || livePort === null || livePort !== port) {
        return;
      }
      try {
        const replyBytes = sim.step();
        const { value } = safeParseJson(replyBytes);
        if (!value || value.kind !== "hud_summary") {
          ctx.setActiveRun(null);
          ctx.maybeRestartIfPoisoned(value);
          livePort.postMessage({
            op: "step",
            reqId: run.reqId,
            reply: {
              ok: false,
              completedSteps: run.completed,
              error: normalizeStepError(value),
            },
          });
          return;
        }
        run.completed += 1;
        run.remaining -= 1;
        ctx.recordStepCompletion(value);
        if (run.remaining > 0) {
          livePort.postMessage({
            op: "step-progress",
            reqId: run.reqId,
            completedSteps: run.completed,
            season: ctx.getLastSeason(),
          });
        }
        if (run.remaining <= 0) {
          ctx.setActiveRun(null);
          livePort.postMessage({
            op: "step",
            reqId: run.reqId,
            reply: {
              ok: true,
              revision: ctx.getRevision(),
              season: ctx.getLastSeason(),
              completedSteps: run.completed,
              simHash: typeof value.state_hash === "string" ? value.state_hash : "0",
              rngState: typeof value.rng_state === "string" ? value.rng_state : "0",
              done: true,
              elapsedMs: Date.now() - run.startMs,
            },
          });
          return;
        }
        run.timer = setTimeout(tick, 0);
      } catch (err) {
        ctx.setActiveRun(null);
        const message = err instanceof Error ? err.message : String(err);
        livePort.postMessage({
          op: "step",
          reqId: run.reqId,
          reply: {
            ok: false,
            completedSteps: run.completed,
            error: { code: "sim_fault", message },
          },
        });
      }
    };

    run.timer = setTimeout(tick, 0);
    return;
  }

  ctx.cancelActiveRun("step run superseded by single step");
  try {
    const replyBytes = sim.step();
    const { value } = safeParseJson(replyBytes);
    if (value && value.kind === "hud_summary") {
      ctx.recordStepCompletion(value);
      port.postMessage({
        op: "step",
        reqId: req.reqId,
        reply: {
          ok: true,
          revision: ctx.getRevision(),
          season: ctx.getLastSeason(),
          completedSteps: 1,
          simHash: typeof value.state_hash === "string" ? value.state_hash : "0",
          rngState: typeof value.rng_state === "string" ? value.rng_state : "0",
          done: true,
          elapsedMs: Date.now() - startMs,
        },
      });
      return;
    }
    ctx.maybeRestartIfPoisoned(value);
    port.postMessage({
      op: "step",
      reqId: req.reqId,
      reply: {
        ok: false,
        completedSteps: 0,
        error: normalizeStepError(value),
      },
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    port.postMessage({
      op: "step",
      reqId: req.reqId,
      reply: {
        ok: false,
        completedSteps: 0,
        error: { code: "sim_fault", message },
      },
    });
  }
}

module.exports = { createParentMessageHandler, handleStepOp };
