/**
 * Shared MessagePort / Web Worker wire protocol matching Electron's `sim-process.js`.
 *
 * Keeps Electron `utilityProcess` and the browser WASM Worker on the exact same
 * `post` / `step` / `cancel` / `dispose` request-response framing.
 */

import type { CommandEnvelope, GameClient, Reply, SimError, StepReply } from "@ttd/bridge-types";
import {
  DEFAULT_DISPOSE_TIMEOUT_MS, DEFAULT_RPC_TIMEOUT_MS, awaitBarrierWithSignal, buildCompactWireCmd,
  chainBarrierTail, decodeRawPostReplyBytes, encodeCommandEnvelope, extractCommandKindFromEnvelope,
  extractCommandOpFromEnvelope, isMutatingSimCommand, isWireResponseFrame, isWorldReplaceCommand,
  makeReplyErr, normalizeSimError, resolveRpcTimeoutMs, type SimErrorWithDomain, type WireTransportError,
} from "./port_protocol_helpers.js";

export {
  ABODE_SEASON_OPS, DEFAULT_DISPOSE_TIMEOUT_MS, DEFAULT_RPC_TIMEOUT_MS, EXTENDED_TIMEOUT_COMMANDS,
  HEAVY_COMMAND_RPC_TIMEOUT_MS, LOAD_FROM_DISK_COMMANDS, NON_SIM_UI_COMMANDS, NON_WORLD_DIRTY_COMMANDS,
  READ_ONLY_COMMANDS, SEASON_ADVANCE_COMMANDS, WORLD_REPLACE_COMMANDS, WORLD_REPLACE_MISC_OPS,
  decodeRawPostReplyBytes, encodeCommandEnvelope, encodeCommandFallback, extractCommandKindFromEnvelope,
  extractCommandOpFromEnvelope, extractReplySimHash, isMutatingSimCommand, isNonSimUiCommand,
  isObjectRecord, isReadOnlyCommand, isWorldReplaceCommand, makeReplyErr, normalizeSimError,
  resolveRpcTimeoutMs, type RawPostReplyMeta, type SimErrorWithDomain, type WireTransportError,
} from "./port_protocol_helpers.js";

/** Wire command envelope augmented with optional `commandKind` / `commandOp` hints for large payloads. */
export type WireCommandEnvelope = CommandEnvelope & {
  readonly commandKind?: string;
  readonly commandOp?: string;
};

/** Request frame sent over either Electron `MessagePort` or Web `Worker`. */
export type SimPortWireRequest =
  | {
      readonly op: "post";
      readonly reqId: number;
      readonly cmd: WireCommandEnvelope;
      readonly commandKind?: string;
      readonly commandOp?: string;
      readonly bytes?: Uint8Array;
      readonly rawBytes?: boolean;
    }
  | {
      readonly op: "step";
      readonly reqId: number;
      readonly steps?: number;
    }
  | {
      readonly op: "cancel";
      readonly reqId: number;
      readonly targetReqId?: number;
    }
  | {
      readonly op: "dispose";
      readonly reqId: number;
    };

/** Response returned for an explicit `cancel` control frame. */
export interface CancelReplyPayload {
  readonly ok: true;
  readonly cancelled: boolean;
  readonly completedSteps: number;
  readonly elapsedMs: number;
  readonly timedOut?: boolean;
}

/** Step reply payload matching `sim-process.js` (includes optional multi-step cancellation metadata). */
export type WireStepReply =
  | (Extract<StepReply, { readonly ok: true }> & {
      readonly completedSteps?: number;
    })
  | {
      readonly ok: false;
      readonly cancelled?: boolean;
      readonly completedSteps?: number;
      readonly season?: number;
      readonly error: WireTransportError;
    };

/** Response frame emitted by either Electron `sim-process.js` or `wasm_worker.ts`. */
export type SimPortWireResponse =
  | {
      readonly op: "post";
      readonly reqId: number;
      readonly reply?: Reply;
      readonly replyBytes?: Uint8Array;
      readonly revision?: number;
      readonly isError?: boolean;
    }
  | {
      readonly op: "step";
      readonly reqId: number;
      readonly reply: WireStepReply;
    }
  | {
      readonly op: "step-progress";
      readonly reqId: number;
      readonly completedSteps: number;
      readonly season: number;
    }
  | {
      readonly op: "cancel";
      readonly reqId: number;
      readonly reply: CancelReplyPayload;
    }
  | {
      readonly op: "dispose";
      readonly reqId: number;
      readonly ok: true;
    };

/** Per-call options for `post()`. */
export interface PostOptions {
  readonly timeoutMs?: number;
  readonly signal?: AbortSignal;
}

/** Per-call options for `step()`. */
export interface StepOptions {
  readonly steps?: number;
  readonly timeoutMs?: number;
  readonly maxTimeoutMs?: number;
  readonly signal?: AbortSignal;
  readonly onProgress?: (completedSteps: number, season: number) => void;
}

/** Extended simulation client surface implemented by both Electron and WASM transports. */
export interface PortGameClient extends GameClient {
  readonly isDisposed: boolean;
  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply>;
  step(options?: StepOptions): Promise<StepReply>;
  cancel(targetReqId?: number): Promise<CancelReplyPayload>;
}

/** Minimal endpoint contract satisfied by both browser `MessagePort` and `Worker`. */
export interface MessageEndpoint {
  postMessage(message: unknown, transfer?: Transferable[]): void;
  addEventListener(type: "message", listener: (event: MessageEvent<unknown>) => void): void;
  removeEventListener(type: "message", listener: (event: MessageEvent<unknown>) => void): void;
  start?(): void;
  close?(): void;
}

interface PendingEntry {
  readonly op: "post" | "step" | "cancel" | "dispose";
  readonly settle: (response: SimPortWireResponse | null, err: SimErrorWithDomain | null) => void;
  timer: ReturnType<typeof setTimeout> | null;
  readonly ceilingTimer: ReturnType<typeof setTimeout> | null;
  readonly resetTimer: (() => void) | undefined;
  readonly onProgress: ((completedSteps: number, season: number) => void) | undefined;
  readonly cleanupAbort: (() => void) | undefined;
}

function isWireResponse(value: unknown): value is SimPortWireResponse {
  return isWireResponseFrame(value);
}

/**
 * Request-ID correlated RPC multiplexer shared by `ElectronGameClient` and `WasmWorkerGameClient`.
 */
export class PortRpcSession {
  private readonly endpoint: MessageEndpoint;
  private readonly defaultTimeoutMs: number;
  private readonly cancelBarrierTimeoutMs: number;
  private readonly allowTransfer: boolean;
  private readonly preferRawBytes: boolean;
  private readonly onClose: () => void;
  private readonly pending = new Map<number, PendingEntry>();
  private readonly messageHandler: (event: MessageEvent<unknown>) => void;
  private nextReqId = 1;
  private disposed = false;
  private disposePromise: Promise<void> | null = null;
  private cancelBarrier: Promise<void> | null = null;
  private mutationPending: Promise<void> | null = null;
  private postMutationPending: Promise<void> | null = null;

  constructor(
    endpoint: MessageEndpoint,
    options?: {
      readonly defaultTimeoutMs?: number;
      readonly cancelBarrierTimeoutMs?: number;
      readonly allowTransfer?: boolean;
      readonly preferRawBytes?: boolean;
      readonly onClose?: () => void;
    },
  ) {
    this.endpoint = endpoint;
    this.defaultTimeoutMs = options?.defaultTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS;
    this.cancelBarrierTimeoutMs = options?.cancelBarrierTimeoutMs ?? DEFAULT_DISPOSE_TIMEOUT_MS;
    this.allowTransfer = options?.allowTransfer ?? true;
    this.preferRawBytes = options?.preferRawBytes ?? this.allowTransfer;
    this.onClose = options?.onClose ?? (() => {});
    this.messageHandler = (event: MessageEvent<unknown>) => {
      this.handleMessage(event.data);
    };
    this.endpoint.addEventListener("message", this.messageHandler);
    this.endpoint.start?.();
  }

  get isDisposed(): boolean {
    return this.disposed;
  }

  get isMutationPending(): boolean {
    return this.mutationPending !== null;
  }

  /** Sends one `post` command or view query and resolves a typed `Reply`. */
  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    if (this.disposed) {
      return Promise.resolve(makeReplyErr("transport_closed", "simulation client is disposed"));
    }
    if (options?.signal?.aborted) {
      return Promise.resolve(makeReplyErr("aborted", "request aborted before dispatch"));
    }
    const bytes = encodeCommandEnvelope(cmd);
    const commandKind = extractCommandKindFromEnvelope(cmd, bytes);
    const commandOp = extractCommandOpFromEnvelope(cmd, bytes, commandKind);
    const mutating = isMutatingSimCommand(cmd, commandKind);
    const timeoutMs = resolveRpcTimeoutMs(commandKind, options?.timeoutMs, this.defaultTimeoutMs);
    const dispatchPost = (): Promise<Reply> => {
      if (this.disposed) {
        return Promise.resolve(makeReplyErr("transport_closed", "simulation client is disposed"));
      }
      if (options?.signal?.aborted) {
        return Promise.resolve(makeReplyErr("aborted", "request aborted before dispatch"));
      }
      const reqId = this.nextReqId++;
      const wireCmd: WireCommandEnvelope = buildCompactWireCmd(cmd, commandKind, commandOp);
      const frame: SimPortWireRequest = {
        op: "post",
        reqId,
        cmd: wireCmd,
        ...(commandKind !== undefined ? { commandKind } : {}),
        ...(commandOp !== undefined ? { commandOp } : {}),
        bytes,
        ...(this.preferRawBytes ? { rawBytes: true } : {}),
      };
      const transfer: Transferable[] | undefined =
        this.allowTransfer &&
        bytes.byteOffset === 0 &&
        bytes.byteLength === bytes.buffer.byteLength &&
        bytes.buffer instanceof ArrayBuffer
          ? [bytes.buffer]
          : undefined;

      return new Promise<Reply>((resolve) => {
        this.registerPending(reqId, "post", timeoutMs, undefined, options?.signal, undefined, (res, err) => {
          if (err !== null) return resolve({ ok: false, error: err });
          if (res === null || res.op !== "post") return resolve(makeReplyErr("sim_fault", "unexpected response frame for post"));
          if (res.reply === undefined) {
            return resolve(
              res.replyBytes instanceof Uint8Array
                ? decodeRawPostReplyBytes(res.replyBytes, {
                    ...(res.revision !== undefined ? { revision: res.revision } : {}),
                    ...(res.isError !== undefined ? { isError: res.isError } : {}),
                  })
                : makeReplyErr("sim_fault", "unexpected response frame for post"),
            );
          }
          resolve(res.reply.ok ? res.reply : { ok: false, error: normalizeSimError(res.reply.error) });
        });
        this.sendFrame(reqId, frame, transfer);
      });
    };

    if (!mutating) {
      return dispatchPost();
    }
    const isReplace = isWorldReplaceCommand({ kind: commandKind, op: commandOp });
    const prevToAwait = isReplace ? this.postMutationPending : this.mutationPending;
    let resolveRun!: () => void;
    const runGate = new Promise<void>((r) => { resolveRun = r; });
    const postChain = chainBarrierTail(this.postMutationPending, runGate, (t) => {
      if (this.postMutationPending === t) this.postMutationPending = null;
    });
    const allChain = chainBarrierTail(this.mutationPending, runGate, (t) => {
      if (this.mutationPending === t) this.mutationPending = null;
    });
    this.postMutationPending = postChain.tail;
    this.mutationPending = allChain.tail;

    return (async (): Promise<Reply> => {
      try {
        if (prevToAwait !== null && !(await awaitBarrierWithSignal(prevToAwait, options?.signal))) {
          return makeReplyErr("aborted", "request aborted while awaiting prior mutation");
        }
        if (this.cancelBarrier !== null && !(await this.awaitCancelBarriers(options?.signal))) {
          return makeReplyErr("aborted", "request aborted while awaiting cancel ack");
        }
        return await dispatchPost();
      } finally {
        resolveRun();
        if (postChain.isPrevDone()) postChain.tryClear();
        if (allChain.isPrevDone()) allChain.tryClear();
      }
    })();
  }

  /** Advances the simulation by one or more seasons, yielding cleanly between steps. */
  step(options?: StepOptions): Promise<StepReply> {
    if (this.disposed) {
      return Promise.resolve(makeReplyErr("transport_closed", "simulation client is disposed"));
    }
    if (options?.signal?.aborted) {
      return Promise.resolve(makeReplyErr("aborted", "step aborted before dispatch"));
    }
    const dispatchStep = (): Promise<StepReply> => {
      if (this.disposed) {
        return Promise.resolve(makeReplyErr("transport_closed", "simulation client is disposed"));
      }
      if (options?.signal?.aborted) {
        return Promise.resolve(makeReplyErr("aborted", "step aborted before dispatch"));
      }
      const reqId = this.nextReqId++;
      const frame: SimPortWireRequest =
        options?.steps !== undefined && options.steps > 1
          ? { op: "step", reqId, steps: options.steps }
          : { op: "step", reqId };
      const timeoutMs = options?.timeoutMs ?? this.defaultTimeoutMs;
      return new Promise<StepReply>((resolve) => {
        this.registerPending(
          reqId,
          "step",
          timeoutMs,
          options?.maxTimeoutMs,
          options?.signal,
          options?.onProgress,
          (res, err) => {
            if (err !== null) return resolve({ ok: false, error: err });
            if (res === null || res.op !== "step") return resolve(makeReplyErr("sim_fault", "unexpected response frame for step"));
            if (!res.reply.ok) return resolve({ ok: false, error: normalizeSimError(res.reply.error) });
            resolve({
              ok: true,
              revision: res.reply.revision,
              season: res.reply.season,
              simHash: res.reply.simHash,
              rngState: res.reply.rngState,
              done: res.reply.done,
              elapsedMs: res.reply.elapsedMs,
            });
          },
        );
        this.sendFrame(reqId, frame);
      });
    };

    const prevAll = this.mutationPending;
    let resolveRun!: () => void;
    const runGate = new Promise<void>((r) => { resolveRun = r; });
    const allChain = chainBarrierTail(prevAll, runGate, (t) => {
      if (this.mutationPending === t) this.mutationPending = null;
    });
    this.mutationPending = allChain.tail;

    return (async (): Promise<StepReply> => {
      try {
        if (prevAll !== null && !(await awaitBarrierWithSignal(prevAll, options?.signal))) {
          return makeReplyErr("aborted", "step aborted while awaiting pending mutation");
        }
        if (this.cancelBarrier !== null && !(await this.awaitCancelBarriers(options?.signal))) {
          return makeReplyErr("aborted", "step aborted while awaiting cancel ack");
        }
        return await dispatchStep();
      } finally {
        resolveRun();
        if (allChain.isPrevDone()) allChain.tryClear();
      }
    })();
  }

  private async awaitCancelBarriers(signal: AbortSignal | undefined): Promise<boolean> {
    while (this.cancelBarrier !== null) {
      const current = this.cancelBarrier;
      if (!(await awaitBarrierWithSignal(current, signal))) {
        return false;
      }
    }
    return true;
  }

  /** Requests cooperative cancellation of an active multi-step run and tracks its ack barrier. */
  cancel(targetReqId?: number): Promise<CancelReplyPayload> {
    if (this.disposed) {
      return Promise.resolve({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0 });
    }
    const reqId = this.nextReqId++;
    const frame: SimPortWireRequest =
      targetReqId !== undefined ? { op: "cancel", reqId, targetReqId } : { op: "cancel", reqId };
    const promise = new Promise<CancelReplyPayload>((resolve) => {
      this.registerPending(reqId, "cancel", this.cancelBarrierTimeoutMs, undefined, undefined, undefined, (res) => {
        if (res !== null && res.op === "cancel") return resolve(res.reply);
        resolve({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0, timedOut: true });
      });
      this.sendFrame(reqId, frame);
    });
    const prev = this.cancelBarrier;
    const nextBarrier = (prev !== null ? prev.then(() => promise) : promise).then(() => undefined, () => undefined);
    this.cancelBarrier = nextBarrier;
    void nextBarrier.finally(() => { if (this.cancelBarrier === nextBarrier) this.cancelBarrier = null; });
    return promise;
  }

  /** Fails every in-flight request (e.g. on worker crash or unrecoverable message error). */
  failAll(code: SimError["code"], message: string): void {
    const entries = Array.from(this.pending.values());
    this.pending.clear();
    for (const entry of entries) {
      this.clearEntryHooks(entry);
      entry.settle(null, { code, message });
    }
  }

  /** Synchronously detaches listeners, fails pending calls, and closes a dead endpoint without waiting for ack. */
  closeImmediately(): void {
    if (this.disposed) return;
    this.disposed = true;
    this.disposePromise = Promise.resolve();
    this.endpoint.removeEventListener("message", this.messageHandler);
    this.failAll("transport_closed", "simulation client closed");
    try { this.endpoint.close?.(); } catch { /* Endpoint may already be terminated. */ }
    this.onClose();
  }

  /** Idempotently sends `dispose`, settles remaining requests, and closes the endpoint. */
  dispose(options?: { readonly waitForAck?: boolean }): Promise<void> {
    if (options?.waitForAck === false) {
      this.closeImmediately();
      return this.disposePromise ?? Promise.resolve();
    }
    if (this.disposePromise !== null) return this.disposePromise;
    this.disposed = true;
    const reqId = this.nextReqId++;
    const frame: SimPortWireRequest = { op: "dispose", reqId };
    this.disposePromise = new Promise<void>((resolve) => {
      let settled = false;
      const finish = (): void => {
        if (settled) return;
        settled = true;
        this.endpoint.removeEventListener("message", this.messageHandler);
        this.failAll("transport_closed", "simulation client disposed");
        this.endpoint.close?.();
        this.onClose();
        resolve();
      };
      const timer = setTimeout(finish, DEFAULT_DISPOSE_TIMEOUT_MS);
      this.pending.set(reqId, {
        op: "dispose", timer, ceilingTimer: null, resetTimer: undefined,
        onProgress: undefined, cleanupAbort: undefined, settle: () => finish(),
      });
      // Settle any pre-existing non-dispose calls immediately so callers never hang during teardown.
      for (const [id, entry] of Array.from(this.pending.entries())) {
        if (id === reqId) continue;
        this.pending.delete(id);
        this.clearEntryHooks(entry);
        entry.settle(null, { code: "transport_closed", message: "simulation client disposed" });
      }
      try {
        this.endpoint.postMessage(frame);
      } catch {
        this.pending.delete(reqId);
        clearTimeout(timer);
        finish();
      }
    });
    return this.disposePromise;
  }

  private registerPending(
    reqId: number,
    op: PendingEntry["op"],
    timeoutMs: number,
    maxTimeoutMs: number | undefined,
    signal: AbortSignal | undefined,
    onProgress: ((completedSteps: number, season: number) => void) | undefined,
    settle: PendingEntry["settle"],
  ): void {
    const expire = (msg: string): void => {
      const entry = this.pending.get(reqId);
      if (entry === undefined) return;
      this.pending.delete(reqId);
      this.clearEntryHooks(entry);
      if (op === "step") {
        void this.cancel(reqId);
      }
      entry.settle(null, { code: "aborted", message: msg, domainCode: "timeout" });
    };
    const armWatchdog = (): ReturnType<typeof setTimeout> | null =>
      timeoutMs > 0 && Number.isFinite(timeoutMs)
        ? setTimeout(() => expire(`${op} request timed out after ${timeoutMs}ms`), timeoutMs)
        : null;
    const ceilingTimer =
      maxTimeoutMs !== undefined && maxTimeoutMs > 0 && Number.isFinite(maxTimeoutMs)
        ? setTimeout(() => expire(`${op} request exceeded max timeout of ${maxTimeoutMs}ms`), maxTimeoutMs)
        : null;
    let cleanupAbort: (() => void) | undefined;
    if (signal !== undefined) {
      const onAbort = (): void => {
        const entry = this.pending.get(reqId);
        if (entry === undefined) return;
        this.pending.delete(reqId);
        this.clearEntryHooks(entry);
        if (op === "step") {
          void this.cancel(reqId);
        }
        entry.settle(null, { code: "aborted", message: `${op} request aborted` });
      };
      signal.addEventListener("abort", onAbort, { once: true });
      cleanupAbort = () => {
        signal.removeEventListener("abort", onAbort);
      };
    }
    const entry: PendingEntry = {
      op,
      settle,
      timer: armWatchdog(),
      ceilingTimer,
      resetTimer:
        op === "step"
          ? () => {
              const cur = this.pending.get(reqId);
              if (cur === undefined) return;
              if (cur.timer !== null) clearTimeout(cur.timer);
              cur.timer = armWatchdog();
            }
          : undefined,
      onProgress,
      cleanupAbort,
    };
    this.pending.set(reqId, entry);
  }

  private sendFrame(reqId: number, frame: SimPortWireRequest, transfer?: Transferable[]): void {
    try {
      if (transfer !== undefined && transfer.length > 0) this.endpoint.postMessage(frame, transfer);
      else this.endpoint.postMessage(frame);
    } catch (err: unknown) {
      const entry = this.pending.get(reqId);
      if (entry === undefined) return;
      this.pending.delete(reqId);
      this.clearEntryHooks(entry);
      entry.settle(null, { code: "transport_closed", message: err instanceof Error ? err.message : String(err) });
    }
  }

  private clearEntryHooks(entry: PendingEntry): void {
    if (entry.timer !== null) clearTimeout(entry.timer);
    if (entry.ceilingTimer !== null) clearTimeout(entry.ceilingTimer);
    entry.cleanupAbort?.();
  }

  private handleMessage(data: unknown): void {
    if (!isWireResponse(data)) return;
    const entry = this.pending.get(data.reqId);
    if (entry === undefined) return;
    if (data.op === "step-progress") {
      entry.resetTimer?.();
      entry.onProgress?.(data.completedSteps, data.season);
      return;
    }
    this.pending.delete(data.reqId);
    this.clearEntryHooks(entry);
    entry.settle(data, null);
  }
}
