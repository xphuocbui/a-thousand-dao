/**
 * Dedicated Vite Web Worker hosting `edge/sim-wasm/pkg` (`WasmSimHost`).
 *
 * Exposes the exact same `post` / `step` / `cancel` / `dispose` message protocol
 * as Electron's `apps/desktop/src/main/sim-process.js` `utilityProcess`.
 */

import initWasm, { WasmSimHost } from "../../../../edge/sim-wasm/pkg/sim_wasm.js";
import {
  encodeCommandFallback,
  extractReplySimHash,
  isNonSimUiCommand,
  isObjectRecord,
  isReadOnlyCommand,
  isWorldReplaceCommand,
} from "./port_protocol_helpers.js";
import {
  executeRawBytesPost,
  extractSimErrorMessage,
  normalizeWasmWireError,
  prepareTransferableBytes,
  readEnvelopeMeta,
  safeParseJson,
  toUint8Array,
} from "./wasm_worker_helpers.js";

interface WorkerGlobalLike {
  readonly location?: { readonly search?: string };
  postMessage(message: unknown): void;
  addEventListener(type: "message", listener: (event: MessageEvent<unknown>) => void): void;
  close?: () => void;
}

interface ActiveStepRun {
  readonly reqId: number;
  remaining: number;
  completed: number;
  cancelled: boolean;
  readonly startMs: number;
  timer: ReturnType<typeof setTimeout> | null;
}

const workerScope: WorkerGlobalLike = globalThis;
const encoder = new TextEncoder();

function postWorkerMessage(message: unknown, transfer?: Transferable[]): void {
  if (transfer !== undefined && transfer.length > 0) {
    Reflect.apply(workerScope.postMessage, workerScope, [message, transfer]);
  } else {
    workerScope.postMessage(message);
  }
}

let host: WasmSimHost | null = null;
let wasmMemory: WebAssembly.Memory | null = null;
let initPromise: Promise<WasmSimHost> | null = null;
let disposed = false;
let poisoned = false;
let poisonReason = "";
let configuredSeed: string | undefined;
let revision = 0;
let lastSeason = 0;
let activeRun: ActiveStepRun | null = null;
const pendingStepReqIds = new Set<number>();
const pendingCancelledReqIds = new Set<number>();
let cancelAllBeforeReqId = 0;

function poisonAndCloseWorker(
  reason: string,
  replyCtx?: { readonly op: "post" | "step"; readonly reqId: number },
): void {
  const safeReason = reason.length > 0 ? reason : "wasm simulation host panicked";
  if (poisoned) {
    if (replyCtx !== undefined) {
      workerScope.postMessage({
        op: replyCtx.op,
        reqId: replyCtx.reqId,
        reply: { ok: false, error: { code: "sim_fault", domainCode: "wasm_poisoned", message: poisonReason || safeReason } },
      });
    }
    return;
  }
  poisoned = true;
  disposed = true;
  poisonReason = safeReason;
  let orphanedRun: ActiveStepRun | null = null;
  if (activeRun !== null) {
    if (activeRun.timer !== null) {
      clearTimeout(activeRun.timer);
      activeRun.timer = null;
    }
    activeRun.cancelled = true;
    if (!(replyCtx?.op === "step" && activeRun.reqId === replyCtx.reqId)) {
      orphanedRun = activeRun;
    }
    activeRun = null;
  }
  // Never call `host.free()` after a WASM panic/trap: Rust `panic = "abort"` leaves linear memory unwound.
  host = null;
  initPromise = null;
  wasmMemory = null;
  if (replyCtx !== undefined) {
    workerScope.postMessage({
      op: replyCtx.op,
      reqId: replyCtx.reqId,
      reply: { ok: false, error: { code: "sim_fault", domainCode: "wasm_poisoned", message: safeReason } },
    });
  }
  workerScope.postMessage({
    op: "worker-fault",
    poisoned: true,
    code: "sim_fault",
    message: safeReason,
  });
  if (orphanedRun !== null) {
    workerScope.postMessage({
      op: "step",
      reqId: orphanedRun.reqId,
      reply: {
        ok: false,
        cancelled: true,
        completedSteps: orphanedRun.completed,
        season: lastSeason,
        error: { code: "cancelled", message: `wasm simulation host poisoned: ${safeReason}` },
      },
    });
  }
  workerScope.close?.();
}

function readInitialSeed(): string | undefined {
  if (configuredSeed !== undefined && configuredSeed.length > 0) {
    return configuredSeed;
  }
  const search = workerScope.location?.search;
  if (typeof search !== "string" || search.length === 0) {
    return undefined;
  }
  const value = new URLSearchParams(search).get("seed");
  return value !== null && value.length > 0 ? value : undefined;
}

async function ensureHostLoaded(seedOverride?: string): Promise<WasmSimHost> {
  if (poisoned) {
    throw new Error(poisonReason || "WasmSimHost poisoned");
  }
  if (disposed) {
    throw new Error("WasmSimHost disposed");
  }
  if (host !== null) {
    return host;
  }
  if (initPromise === null) {
    const seed = seedOverride ?? readInitialSeed();
    initPromise = (async (): Promise<WasmSimHost> => {
      const wasmExports = await initWasm();
      wasmMemory = wasmExports?.memory ?? null;
      if (disposed) {
        throw new Error("WasmSimHost disposed during init");
      }
      const created = new WasmSimHost(seed);
      if (disposed) {
        created.free();
        throw new Error("WasmSimHost disposed after init");
      }
      host = created;
      return created;
    })().catch((err: unknown) => {
      initPromise = null;
      throw err;
    });
  }
  return initPromise;
}

function cancelActiveRun(message: string): { readonly cancelled: boolean; readonly completedSteps: number } {
  if (activeRun === null) {
    return { cancelled: false, completedSteps: 0 };
  }
  const run = activeRun;
  activeRun = null;
  run.cancelled = true;
  if (run.timer !== null) {
    clearTimeout(run.timer);
    run.timer = null;
  }
  workerScope.postMessage({
    op: "step",
    reqId: run.reqId,
    reply: {
      ok: false,
      cancelled: true,
      completedSteps: run.completed,
      season: lastSeason,
      error: { code: "cancelled", message },
    },
  });
  return { cancelled: true, completedSteps: run.completed };
}

function updateLastSeasonFromReply(value: Record<string, unknown> | null): void {
  if (value === null) {
    return;
  }
  if (typeof value["season"] === "number" && Number.isFinite(value["season"])) {
    lastSeason = value["season"];
  }
}

async function handlePost(reqId: number, req: Record<string, unknown>): Promise<void> {
  if (disposed) {
    return;
  }
  try {
    const sim = await ensureHostLoaded();
    if (disposed) {
      return;
    }
    const inputBytes = toUint8Array(req["bytes"]) ?? encodeCommandFallback(req["cmd"]);
    const meta = readEnvelopeMeta(req["cmd"], inputBytes, req["commandKind"]);
    const isCommand = meta.isCommand;
    const cmdKind = meta.commandKind;
    const isReadOnlyCommandFlag = isReadOnlyCommand(cmdKind);
    const isUiCommand = isNonSimUiCommand(cmdKind);
    const effectiveMiscOp =
      typeof req["commandOp"] === "string" && req["commandOp"].length > 0
        ? req["commandOp"]
        : meta.miscOp;
    if (isCommand && activeRun !== null && !isReadOnlyCommandFlag && !isUiCommand) {
      if (isWorldReplaceCommand({ kind: cmdKind, op: effectiveMiscOp })) {
        cancelActiveRun(`step run cancelled by ${cmdKind ?? "world_replace"}`);
      } else if (req["rawBytes"] === true) {
        const busyBytes = encoder.encode(
          JSON.stringify({ kind: "error", error: { code: "busy", message: "multi-step run in progress" } }),
        );
        const { view, transfer } = prepareTransferableBytes(busyBytes, wasmMemory?.buffer);
        postWorkerMessage({ op: "post", reqId, replyBytes: view, revision, isError: true }, transfer);
        return;
      } else {
        workerScope.postMessage({
          op: "post",
          reqId,
          reply: { ok: false, error: { code: "busy", message: "multi-step run in progress" } },
        });
        return;
      }
    }
    if (req["rawBytes"] === true) {
      const out = executeRawBytesPost(
        sim,
        inputBytes,
        isCommand,
        isReadOnlyCommandFlag,
        revision,
        lastSeason,
        () => wasmMemory?.buffer,
      );
      revision = out.revision;
      lastSeason = out.season;
      postWorkerMessage(
        { op: "post", reqId, replyBytes: out.view, revision: out.revision, isError: out.isError },
        out.transfer,
      );
      return;
    }

    const replyBytes = sim.post(inputBytes);
    const { text, value } = safeParseJson(replyBytes);

    if (value === null) {
      workerScope.postMessage({
        op: "post",
        reqId,
        reply: { ok: false, error: { code: "sim_fault", message: "corrupt JSON reply from wasm sim" } },
      });
      return;
    }

    const kind = value["kind"];
    const isErr = kind === "error" || kind === "sim_fault";

    if (isErr) {
      workerScope.postMessage({
        op: "post",
        reqId,
        reply: { ok: false, error: normalizeWasmWireError(value) },
      });
      return;
    }

    if (isCommand && !isReadOnlyCommandFlag) {
      revision += 1;
    }
    updateLastSeasonFromReply(value);
    workerScope.postMessage({
      op: "post",
      reqId,
      reply: {
        ok: true,
        revision,
        simHash: extractReplySimHash(value),
        rngState: typeof value["rng_state"] === "string" ? value["rng_state"] : "0",
        payloadJson: text,
      },
    });
  } catch (err: unknown) {
    if (disposed && !poisoned) {
      return;
    }
    const message = err instanceof Error ? err.message : String(err);
    poisonAndCloseWorker(message, { op: "post", reqId });
  }
}

function handleCancel(reqId: number, targetReqId: unknown): void {
  const startMs = Date.now();
  const hasTarget = typeof targetReqId === "number";
  if (activeRun !== null && (!hasTarget || activeRun.reqId === targetReqId)) {
    const res = cancelActiveRun("step run cancelled");
    workerScope.postMessage({
      op: "cancel",
      reqId,
      reply: {
        ok: true,
        cancelled: res.cancelled,
        completedSteps: res.completedSteps,
        elapsedMs: Date.now() - startMs,
      },
    });
    return;
  }

  if (pendingStepReqIds.size > 0) {
    let matchedPending = false;
    if (hasTarget) {
      if (pendingStepReqIds.has(targetReqId)) {
        pendingCancelledReqIds.add(targetReqId);
        matchedPending = true;
      }
    } else {
      cancelAllBeforeReqId = Math.max(cancelAllBeforeReqId, reqId);
      for (const pendingId of pendingStepReqIds) {
        pendingCancelledReqIds.add(pendingId);
      }
      matchedPending = true;
    }
    if (matchedPending) {
      workerScope.postMessage({
        op: "cancel",
        reqId,
        reply: {
          ok: true,
          cancelled: true,
          completedSteps: 0,
          elapsedMs: Date.now() - startMs,
        },
      });
      return;
    }
  }

  workerScope.postMessage({
    op: "cancel",
    reqId,
    reply: {
      ok: true,
      cancelled: false,
      completedSteps: 0,
      elapsedMs: Date.now() - startMs,
    },
  });
}

async function handleStep(reqId: number, rawSteps: unknown): Promise<void> {
  if (disposed) {
    return;
  }
  const startMs = Date.now();
  if (
    rawSteps !== undefined &&
    rawSteps !== null &&
    (typeof rawSteps !== "number" || !Number.isInteger(rawSteps) || rawSteps <= 0)
  ) {
    workerScope.postMessage({
      op: "step",
      reqId,
      reply: { ok: false, error: { code: "invalid_command", message: "steps must be a positive integer" } },
    });
    return;
  }
  const totalSteps = typeof rawSteps === "number" ? rawSteps : 1;
  pendingStepReqIds.add(reqId);

  let sim: WasmSimHost;
  try {
    sim = await ensureHostLoaded();
    if (disposed) {
      return;
    }
  } catch (err: unknown) {
    if (disposed && !poisoned) {
      return;
    }
    const message = err instanceof Error ? err.message : String(err);
    poisonAndCloseWorker(message, { op: "step", reqId });
    return;
  } finally {
    pendingStepReqIds.delete(reqId);
  }

  if (pendingCancelledReqIds.delete(reqId) || reqId < cancelAllBeforeReqId) {
    workerScope.postMessage({
      op: "step",
      reqId,
      reply: {
        ok: false,
        cancelled: true,
        completedSteps: 0,
        season: lastSeason,
        error: { code: "cancelled", message: "step run cancelled" },
      },
    });
    return;
  }

  if (totalSteps > 1) {
    cancelActiveRun("step run superseded by new step request");
    const run: ActiveStepRun = {
      reqId,
      remaining: totalSteps,
      completed: 0,
      cancelled: false,
      startMs,
      timer: null,
    };
    activeRun = run;

    const tick = (): void => {
      if (disposed || run.cancelled || activeRun !== run) {
        return;
      }
      try {
        const replyBytes = sim.step();
        const { value } = safeParseJson(replyBytes);
        if (value === null || value["kind"] !== "hud_summary") {
          activeRun = null;
          const wireErr =
            value !== null && (value["kind"] === "error" || value["kind"] === "sim_fault")
              ? normalizeWasmWireError(value)
              : {
                  code: "sim_fault",
                  message: extractSimErrorMessage(value, "unexpected step reply from wasm-sim"),
                };
          workerScope.postMessage({
            op: "step",
            reqId: run.reqId,
            reply: { ok: false, error: wireErr },
          });
          return;
        }
        revision += 1;
        lastSeason = typeof value["season"] === "number" ? value["season"] : lastSeason;
        run.completed += 1;
        run.remaining -= 1;
        if (run.remaining > 0) {
          workerScope.postMessage({
            op: "step-progress",
            reqId: run.reqId,
            completedSteps: run.completed,
            season: lastSeason,
          });
        }
        if (run.remaining <= 0) {
          activeRun = null;
          workerScope.postMessage({
            op: "step",
            reqId: run.reqId,
            reply: {
              ok: true,
              revision,
              season: lastSeason,
              completedSteps: run.completed,
              simHash: extractReplySimHash(value),
              rngState: typeof value["rng_state"] === "string" ? value["rng_state"] : "0",
              done: true,
              elapsedMs: Date.now() - run.startMs,
            },
          });
          return;
        }
        run.timer = setTimeout(tick, 0);
      } catch (err: unknown) {
        const message = err instanceof Error ? err.message : String(err);
        poisonAndCloseWorker(message, { op: "step", reqId: run.reqId });
      }
    };

    run.timer = setTimeout(tick, 0);
    return;
  }

  cancelActiveRun("step run superseded by single step");
  try {
    const replyBytes = sim.step();
    const { value } = safeParseJson(replyBytes);
    if (value !== null && value["kind"] === "hud_summary") {
      revision += 1;
      lastSeason = typeof value["season"] === "number" ? value["season"] : lastSeason;
      workerScope.postMessage({
        op: "step",
        reqId,
        reply: {
          ok: true,
          revision,
          season: lastSeason,
          simHash: extractReplySimHash(value),
          rngState: typeof value["rng_state"] === "string" ? value["rng_state"] : "0",
          done: true,
          elapsedMs: Date.now() - startMs,
        },
      });
      return;
    }
    const singleWireErr =
      value !== null && (value["kind"] === "error" || value["kind"] === "sim_fault")
        ? normalizeWasmWireError(value)
        : {
            code: "sim_fault",
            message: extractSimErrorMessage(value, "unexpected step reply from wasm-sim"),
          };
    workerScope.postMessage({
      op: "step",
      reqId,
      reply: { ok: false, error: singleWireErr },
    });
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    poisonAndCloseWorker(message, { op: "step", reqId });
  }
}

function handleDispose(reqId: number): void {
  disposed = true;
  cancelActiveRun("worker disposed");
  if (host !== null) {
    host.free();
    host = null;
  }
  initPromise = null;
  workerScope.postMessage({ op: "dispose", reqId, ok: true });
  workerScope.close?.();
}

workerScope.addEventListener("message", (event: MessageEvent<unknown>) => {
  const req = event.data;
  if (!isObjectRecord(req) || typeof req["reqId"] !== "number") {
    return;
  }
  const reqId = req["reqId"];
  const op = req["op"];
  if (poisoned) {
    if (op === "post" || op === "step") {
      workerScope.postMessage({
        op,
        reqId,
        reply: { ok: false, error: { code: "sim_fault", domainCode: "wasm_poisoned", message: poisonReason } },
      });
    } else if (op === "dispose") {
      workerScope.postMessage({ op: "dispose", reqId, ok: true });
    }
    return;
  }
  if (op === "init" && typeof req["seed"] === "string" && req["seed"].length > 0) {
    configuredSeed = req["seed"];
    return;
  }
  if (op === "post") {
    void handlePost(reqId, req);
  } else if (op === "step") {
    void handleStep(reqId, req["steps"]);
  } else if (op === "cancel") {
    handleCancel(reqId, req["targetReqId"]);
  } else if (op === "dispose") {
    handleDispose(reqId);
  }
});
