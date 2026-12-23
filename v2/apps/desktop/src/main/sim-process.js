/* global require, __dirname, TextDecoder, TextEncoder */
/* eslint-disable @typescript-eslint/no-require-imports */
"use strict";

/**
 * Synchronous JS-loop simulation host running inside Electron's utilityProcess.
 * Blueprint §3.2: NO inner Rust std::thread, NO worker_threads, NO mpsc/TSFN.
 */

const fs = require("node:fs");
const path = require("node:path");

const decoder = new TextDecoder();
const encoder = new TextEncoder();
const ALLOW_TEST_CRASH = process.argv.includes("--allow-test-crash");

let port = null;
let sim = null;
let addonPath = null;
let revision = 0;
let lastSeason = 0;
let activeRun = null;

function resolveSimAddonPath() {
  const candidates = [];
  if (typeof process.resourcesPath === "string" && process.resourcesPath.length > 0) {
    candidates.push(path.join(process.resourcesPath, "native", "napi-sim.node"));
  }
  candidates.push(path.resolve(__dirname, "../../native/napi-sim.node"));
  candidates.push(path.resolve(__dirname, "../../../edge/napi-sim/napi-sim.node"));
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

function toUint8Array(value) {
  if (value instanceof Uint8Array) {
    return new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
  }
  if (ArrayBuffer.isView(value)) {
    return new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
  }
  if (value instanceof ArrayBuffer) {
    return new Uint8Array(value);
  }
  return null;
}

function encodeCommandFallback(cmd) {
  if (!cmd || typeof cmd !== "object") {
    return encoder.encode(JSON.stringify({ kind: "view", view: { kind: "hud_summary" }, locale: null }));
  }
  if (cmd.kind === "command" || cmd.kind === "view") {
    return encoder.encode(JSON.stringify(cmd));
  }
  const wireReq = {
    kind: "command",
    command: cmd.kind === "ping" ? { kind: "ping", nonce: cmd.nonce ?? null } : cmd,
    locale: typeof cmd.locale === "string" ? cmd.locale : null,
  };
  return encoder.encode(JSON.stringify(wireReq));
}

function safeParseJson(bytes) {
  try {
    const text = decoder.decode(bytes);
    return { text, value: JSON.parse(text) };
  } catch {
    return { text: "", value: null };
  }
}

function handlePortMessage(event) {
  const req = event.data;
  if (!req || typeof req !== "object" || typeof req.reqId !== "number" || port === null) {
    return;
  }

  if (req.op === "post") {
    try {
      ensureSimLoaded();
      const inputBytes = toUint8Array(req.bytes) || encodeCommandFallback(req.cmd);
      const replyBytes = sim.post(inputBytes);
      revision += 1;

      if (req.rawBytes === true) {
        port.postMessage({
          op: "post",
          reqId: req.reqId,
          replyBytes,
        });
        return;
      }

      const { text, value } = safeParseJson(replyBytes);
      const isFault =
        value !== null &&
        typeof value === "object" &&
        (value.kind === "error" || value.kind === "sim_fault");
      if (isFault) {
        const message =
          value.kind === "sim_fault"
            ? String(value.reason || "simulation fault")
            : String((value.error && value.error.message) || "simulation error");
        port.postMessage({
          op: "post",
          reqId: req.reqId,
          reply: {
            ok: false,
            error: {
              code: value.kind === "sim_fault" ? "sim_fault" : "invalid_command",
              message,
            },
          },
        });
        return;
      }

      port.postMessage({
        op: "post",
        reqId: req.reqId,
        reply: {
          ok: true,
          revision,
          simHash: value && typeof value.state_hash === "string" ? value.state_hash : "0",
          rngState: value && typeof value.rng_state === "string" ? value.rng_state : "0",
          payloadJson: text,
        },
      });
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      port.postMessage({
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
    if (
      activeRun !== null &&
      (req.targetReqId === undefined || activeRun.reqId === req.targetReqId)
    ) {
      const run = activeRun;
      activeRun = null;
      run.cancelled = true;
      if (run.timer !== null) {
        clearTimeout(run.timer);
        run.timer = null;
      }
      port.postMessage({
        op: "step",
        reqId: run.reqId,
        reply: {
          ok: false,
          cancelled: true,
          completedSteps: run.completed,
          season: lastSeason,
          error: { code: "cancelled", message: "step run cancelled" },
        },
      });
      port.postMessage({
        op: "cancel",
        reqId: req.reqId,
        reply: {
          ok: true,
          cancelled: true,
          completedSteps: run.completed,
          elapsedMs: Date.now() - startMs,
        },
      });
      return;
    }
    port.postMessage({
      op: "cancel",
      reqId: req.reqId,
      reply: {
        ok: true,
        cancelled: false,
        completedSteps: 0,
        elapsedMs: Date.now() - startMs,
      },
    });
    return;
  }

  if (req.op === "test-crash" && ALLOW_TEST_CRASH) {
    process.exit(137);
  }

  if (req.op === "step") {
    const startMs = Date.now();
    const totalSteps =
      typeof req.steps === "number" && Number.isInteger(req.steps) && req.steps > 1
        ? req.steps
        : 1;

    if (totalSteps > 1) {
      try {
        ensureSimLoaded();
      } catch (err) {
        const message = err instanceof Error ? err.message : String(err);
        port.postMessage({
          op: "step",
          reqId: req.reqId,
          reply: {
            ok: false,
            error: { code: "sim_fault", message },
          },
        });
        return;
      }
      const run = {
        reqId: req.reqId,
        remaining: totalSteps,
        completed: 0,
        cancelled: false,
        startMs,
        timer: null,
      };
      activeRun = run;

      const tick = () => {
        if (run.cancelled || activeRun !== run || port === null) {
          return;
        }
        try {
          const replyBytes = sim.step();
          revision += 1;
          const { value } = safeParseJson(replyBytes);
          if (!value || value.kind !== "hud_summary") {
            activeRun = null;
            port.postMessage({
              op: "step",
              reqId: run.reqId,
              reply: {
                ok: false,
                error: {
                  code: "sim_fault",
                  message:
                    value && typeof value.reason === "string"
                      ? value.reason
                      : "unexpected step reply from napi-sim",
                },
              },
            });
            return;
          }
          lastSeason = typeof value.season === "number" ? value.season : lastSeason;
          run.completed += 1;
          run.remaining -= 1;
          if (run.completed === 1 && run.remaining > 0) {
            port.postMessage({
              op: "step-progress",
              reqId: run.reqId,
              completedSteps: run.completed,
              season: lastSeason,
            });
          }
          if (run.remaining <= 0) {
            activeRun = null;
            port.postMessage({
              op: "step",
              reqId: run.reqId,
              reply: {
                ok: true,
                revision,
                season: lastSeason,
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
          activeRun = null;
          const message = err instanceof Error ? err.message : String(err);
          port.postMessage({
            op: "step",
            reqId: run.reqId,
            reply: {
              ok: false,
              error: { code: "sim_fault", message },
            },
          });
        }
      };

      run.timer = setTimeout(tick, 0);
      return;
    }

    try {
      ensureSimLoaded();
      const replyBytes = sim.step();
      revision += 1;
      const { value } = safeParseJson(replyBytes);
      if (value && value.kind === "hud_summary") {
        lastSeason = typeof value.season === "number" ? value.season : lastSeason;
        port.postMessage({
          op: "step",
          reqId: req.reqId,
          reply: {
            ok: true,
            revision,
            season: lastSeason,
            simHash: typeof value.state_hash === "string" ? value.state_hash : "0",
            rngState: typeof value.rng_state === "string" ? value.rng_state : "0",
            done: true,
            elapsedMs: Date.now() - startMs,
          },
        });
        return;
      }
      port.postMessage({
        op: "step",
        reqId: req.reqId,
        reply: {
          ok: false,
          error: {
            code: "sim_fault",
            message:
              value && typeof value.reason === "string"
                ? value.reason
                : "unexpected step reply from napi-sim",
          },
        },
      });
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      port.postMessage({
        op: "step",
        reqId: req.reqId,
        reply: {
          ok: false,
          error: { code: "sim_fault", message },
        },
      });
    }
    return;
  }

  if (req.op === "dispose") {
    port.postMessage({ op: "dispose", reqId: req.reqId, ok: true });
    port.close();
  }
}

process.parentPort.on("message", (event) => {
  const msg = event.data;
  if (!msg || typeof msg !== "object") {
    return;
  }
  if (msg.type === "init-port" && Array.isArray(event.ports) && event.ports[0]) {
    if (port) {
      port.close();
    }
    try {
      ensureSimLoaded(msg.seed);
      process.parentPort.postMessage({
        type: "sim-ready",
        addonLoaded: true,
        addonPath,
      });
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      console.error("[sim-process] failed to load napi-sim.node:", message);
      process.parentPort.postMessage({
        type: "sim-ready",
        addonLoaded: false,
        addonPath: null,
        error: message,
      });
    }
    port = event.ports[0];
    port.on("message", handlePortMessage);
    port.start();
    return;
  }
  if (msg.type === "test-crash" && ALLOW_TEST_CRASH) {
    process.exit(137);
  }
  if (msg.type === "shutdown") {
    if (activeRun !== null && activeRun.timer !== null) {
      clearTimeout(activeRun.timer);
      activeRun = null;
    }
    if (port) {
      port.close();
      port = null;
    }
    sim = null;
    process.exit(0);
  }
});
