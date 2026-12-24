/**
 * Dedicated Vite Web Worker hosting `edge/sim-wasm/pkg` (`WasmSimHost`).
 *
 * Exposes the exact same `post` / `step` / `cancel` / `dispose` message protocol
 * as Electron's `apps/desktop/src/main/sim-process.js` `utilityProcess`.
 */

import initWasm, { WasmSimHost } from "../../../../edge/sim-wasm/pkg/sim_wasm.js";
import { encodeCommandFallback, isObjectRecord } from "./port_protocol.js";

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
const decoder = new TextDecoder();

let host: WasmSimHost | null = null;
let initPromise: Promise<WasmSimHost> | null = null;
let disposed = false;
let configuredSeed: string | undefined;
let revision = 0;
let lastSeason = 0;
let activeRun: ActiveStepRun | null = null;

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
  if (disposed) {
    throw new Error("WasmSimHost disposed");
  }
  if (host !== null) {
    return host;
  }
  if (initPromise === null) {
    const seed = seedOverride ?? readInitialSeed();
    initPromise = (async (): Promise<WasmSimHost> => {
      await initWasm();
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

function toUint8Array(value: unknown): Uint8Array | null {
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

function safeParseJson(bytes: Uint8Array): { text: string; value: Record<string, unknown> | null } {
  try {
    const text = decoder.decode(bytes);
    const parsed: unknown = JSON.parse(text);
    return { text, value: isObjectRecord(parsed) ? parsed : null };
  } catch {
    return { text: "", value: null };
  }
}

function extractSimErrorMessage(value: Record<string, unknown> | null, fallback: string): string {
  if (value === null) {
    return fallback;
  }
  if (value["kind"] === "sim_fault") {
    return typeof value["reason"] === "string" && value["reason"].length > 0
      ? value["reason"]
      : "simulation fault";
  }
  const errObj = value["error"];
  if (isObjectRecord(errObj) && typeof errObj["message"] === "string" && errObj["message"].length > 0) {
    return errObj["message"];
  }
  return fallback;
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
    const isCommand = isObjectRecord(req["cmd"]) && req["cmd"]["kind"] === "command";
    const inputBytes = toUint8Array(req["bytes"]) ?? encodeCommandFallback(req["cmd"]);
    const replyBytes = sim.post(inputBytes);

    if (req["rawBytes"] === true) {
      if (isCommand) {
        revision += 1;
      }
      workerScope.postMessage({ op: "post", reqId, replyBytes });
      return;
    }

    const { text, value } = safeParseJson(replyBytes);
    const kind = value?.["kind"];
    if (kind === "error" || kind === "sim_fault") {
      const code = kind === "sim_fault" ? "sim_fault" : "invalid_command";
      const message = extractSimErrorMessage(value, "simulation error");
      workerScope.postMessage({
        op: "post",
        reqId,
        reply: { ok: false, error: { code, message } },
      });
      return;
    }

    if (isCommand) {
      revision += 1;
    }
    workerScope.postMessage({
      op: "post",
      reqId,
      reply: {
        ok: true,
        revision,
        simHash: typeof value?.["state_hash"] === "string" ? value["state_hash"] : "0",
        rngState: typeof value?.["rng_state"] === "string" ? value["rng_state"] : "0",
        payloadJson: text,
      },
    });
  } catch (err: unknown) {
    if (disposed) {
      return;
    }
    const message = err instanceof Error ? err.message : String(err);
    workerScope.postMessage({
      op: "post",
      reqId,
      reply: { ok: false, error: { code: "sim_fault", message } },
    });
  }
}

function handleCancel(reqId: number, targetReqId: unknown): void {
  const startMs = Date.now();
  const hasTarget = typeof targetReqId === "number";
  if (activeRun !== null && (!hasTarget || activeRun.reqId === targetReqId)) {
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
        error: { code: "cancelled", message: "step run cancelled" },
      },
    });
    workerScope.postMessage({
      op: "cancel",
      reqId,
      reply: {
        ok: true,
        cancelled: true,
        completedSteps: run.completed,
        elapsedMs: Date.now() - startMs,
      },
    });
    return;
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
  const totalSteps =
    typeof rawSteps === "number" && Number.isInteger(rawSteps) && rawSteps > 1 ? rawSteps : 1;

  let sim: WasmSimHost;
  try {
    sim = await ensureHostLoaded();
    if (disposed) {
      return;
    }
  } catch (err: unknown) {
    if (disposed) {
      return;
    }
    const message = err instanceof Error ? err.message : String(err);
    workerScope.postMessage({
      op: "step",
      reqId,
      reply: { ok: false, error: { code: "sim_fault", message } },
    });
    return;
  }

  if (totalSteps > 1) {
    if (activeRun !== null) {
      const prev = activeRun;
      activeRun = null;
      prev.cancelled = true;
      if (prev.timer !== null) {
        clearTimeout(prev.timer);
        prev.timer = null;
      }
      workerScope.postMessage({
        op: "step",
        reqId: prev.reqId,
        reply: {
          ok: false,
          cancelled: true,
          completedSteps: prev.completed,
          season: lastSeason,
          error: { code: "cancelled", message: "step run superseded by new step request" },
        },
      });
    }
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
          workerScope.postMessage({
            op: "step",
            reqId: run.reqId,
            reply: {
              ok: false,
              error: {
                code: "sim_fault",
                message: extractSimErrorMessage(value, "unexpected step reply from wasm-sim"),
              },
            },
          });
          return;
        }
        revision += 1;
        lastSeason = typeof value["season"] === "number" ? value["season"] : lastSeason;
        run.completed += 1;
        run.remaining -= 1;
        if (run.completed === 1 && run.remaining > 0) {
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
              simHash: typeof value["state_hash"] === "string" ? value["state_hash"] : "0",
              rngState: typeof value["rng_state"] === "string" ? value["rng_state"] : "0",
              done: true,
              elapsedMs: Date.now() - run.startMs,
            },
          });
          return;
        }
        run.timer = setTimeout(tick, 0);
      } catch (err: unknown) {
        activeRun = null;
        const message = err instanceof Error ? err.message : String(err);
        workerScope.postMessage({
          op: "step",
          reqId: run.reqId,
          reply: { ok: false, error: { code: "sim_fault", message } },
        });
      }
    };

    run.timer = setTimeout(tick, 0);
    return;
  }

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
          simHash: typeof value["state_hash"] === "string" ? value["state_hash"] : "0",
          rngState: typeof value["rng_state"] === "string" ? value["rng_state"] : "0",
          done: true,
          elapsedMs: Date.now() - startMs,
        },
      });
      return;
    }
    workerScope.postMessage({
      op: "step",
      reqId,
      reply: {
        ok: false,
        error: {
          code: "sim_fault",
          message: extractSimErrorMessage(value, "unexpected step reply from wasm-sim"),
        },
      },
    });
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    workerScope.postMessage({
      op: "step",
      reqId,
      reply: { ok: false, error: { code: "sim_fault", message } },
    });
  }
}

function handleDispose(reqId: number): void {
  disposed = true;
  if (activeRun !== null) {
    if (activeRun.timer !== null) {
      clearTimeout(activeRun.timer);
    }
    activeRun.cancelled = true;
    activeRun = null;
  }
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
