/**
 * Shared MessagePort / Web Worker wire protocol matching Electron's `sim-process.js`.
 *
 * Keeps Electron `utilityProcess` and the browser WASM Worker on the exact same
 * `post` / `step` / `cancel` / `dispose` request-response framing.
 */

import type { CommandEnvelope, GameClient, Reply, SimError, StepReply } from "@ttd/bridge-types";
import {
  DEFAULT_DISPOSE_TIMEOUT_MS,
  DEFAULT_RPC_TIMEOUT_MS,
  NON_SIM_UI_COMMANDS,
  READ_ONLY_COMMANDS,
  WORLD_REPLACE_COMMANDS,
  WORLD_REPLACE_MISC_OPS,
  decodeRawPostReplyBytes,
  encodeCommandEnvelope,
  encodeCommandFallback,
  extractCommandKindFromEnvelope,
  isObjectRecord,
  isWorldReplaceCommand,
  makeReplyErr,
  normalizeSimError,
  type SimErrorWithDomain,
  type WireTransportError,
} from "./port_protocol_helpers.js";

export {
  DEFAULT_DISPOSE_TIMEOUT_MS,
  DEFAULT_RPC_TIMEOUT_MS,
  NON_SIM_UI_COMMANDS,
  READ_ONLY_COMMANDS,
  WORLD_REPLACE_COMMANDS,
  WORLD_REPLACE_MISC_OPS,
  decodeRawPostReplyBytes,
  encodeCommandEnvelope,
  encodeCommandFallback,
  extractCommandKindFromEnvelope,
  isObjectRecord,
  isWorldReplaceCommand,
  makeReplyErr,
  normalizeSimError,
  type SimErrorWithDomain,
  type WireTransportError,
};

/** Wire command envelope augmented with optional `commandKind` hint for large payloads. */
export type WireCommandEnvelope = CommandEnvelope & { readonly commandKind?: string };

/** Request frame sent over either Electron `MessagePort` or Web `Worker`. */
export type SimPortWireRequest =
  | {
      readonly op: "post";
      readonly reqId: number;
      readonly cmd: WireCommandEnvelope;
      readonly commandKind?: string;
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
  readonly timer: ReturnType<typeof setTimeout> | null;
  readonly onProgress: ((completedSteps: number, season: number) => void) | undefined;
  readonly cleanupAbort: (() => void) | undefined;
}

function isWireResponse(value: unknown): value is SimPortWireResponse {
  if (!isObjectRecord(value)) {
    return false;
  }
  const op = value["op"];
  const reqId = value["reqId"];
  if (typeof reqId !== "number" || !Number.isFinite(reqId)) {
    return false;
  }
  if (op === "post") {
    return isObjectRecord(value["reply"]) || value["replyBytes"] instanceof Uint8Array;
  }
  if (op === "step" || op === "cancel") {
    return isObjectRecord(value["reply"]);
  }
  if (op === "step-progress") {
    return typeof value["completedSteps"] === "number" && typeof value["season"] === "number";
  }
  if (op === "dispose") {
    return value["ok"] === true;
  }
  return false;
}

/**
 * Request-ID correlated RPC multiplexer shared by `ElectronGameClient` and `WasmWorkerGameClient`.
 */
export class PortRpcSession {
  private readonly endpoint: MessageEndpoint;
  private readonly defaultTimeoutMs: number;
  private readonly allowTransfer: boolean;
  private readonly onClose: () => void;
  private readonly pending = new Map<number, PendingEntry>();
  private readonly messageHandler: (event: MessageEvent<unknown>) => void;
  private nextReqId = 1;
  private disposed = false;
  private disposePromise: Promise<void> | null = null;

  constructor(
    endpoint: MessageEndpoint,
    options?: {
      readonly defaultTimeoutMs?: number;
      readonly allowTransfer?: boolean;
      readonly onClose?: () => void;
    },
  ) {
    this.endpoint = endpoint;
    this.defaultTimeoutMs = options?.defaultTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS;
    this.allowTransfer = options?.allowTransfer ?? true;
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

  /** Sends one `post` command or view query and resolves a typed `Reply`. */
  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    if (this.disposed) {
      return Promise.resolve(makeReplyErr("transport_closed", "simulation client is disposed"));
    }
    if (options?.signal?.aborted) {
      return Promise.resolve(makeReplyErr("aborted", "request aborted before dispatch"));
    }
    const reqId = this.nextReqId++;
    const bytes = encodeCommandEnvelope(cmd);
    const commandKind = extractCommandKindFromEnvelope(cmd, bytes);
    // Strip duplicate `payloadJson` once UTF-8 bytes are encoded so large payloads
    // (85-file `load_game_data_files`, Y200 save) are never cloned twice.
    const wireCmd: WireCommandEnvelope =
      typeof cmd.payloadJson === "string" && cmd.payloadJson.length > 0
        ? {
            kind: cmd.kind,
            ...(cmd.locale !== undefined ? { locale: cmd.locale } : {}),
            ...(commandKind !== undefined ? { commandKind } : {}),
            payloadJson: "",
          }
        : commandKind !== undefined
          ? { ...cmd, commandKind }
          : cmd;
    const frame: SimPortWireRequest =
      commandKind !== undefined
        ? { op: "post", reqId, cmd: wireCmd, commandKind, bytes }
        : { op: "post", reqId, cmd: wireCmd, bytes };
    const transfer: Transferable[] | undefined =
      this.allowTransfer &&
      bytes.byteOffset === 0 &&
      bytes.byteLength === bytes.buffer.byteLength &&
      bytes.buffer instanceof ArrayBuffer
        ? [bytes.buffer]
        : undefined;
    const timeoutMs = options?.timeoutMs ?? this.defaultTimeoutMs;

    return new Promise<Reply>((resolve) => {
      this.registerPending(reqId, "post", timeoutMs, options?.signal, undefined, (res, err) => {
        if (err !== null) {
          resolve({ ok: false, error: err });
          return;
        }
        if (res === null || res.op !== "post") {
          resolve(makeReplyErr("sim_fault", "unexpected response frame for post"));
          return;
        }
        if (res.reply === undefined) {
          if (res.replyBytes instanceof Uint8Array) {
            resolve(decodeRawPostReplyBytes(res.replyBytes));
            return;
          }
          resolve(makeReplyErr("sim_fault", "unexpected response frame for post"));
          return;
        }
        if (!res.reply.ok) {
          resolve({ ok: false, error: normalizeSimError(res.reply.error) });
          return;
        }
        resolve(res.reply);
      });
      this.sendFrame(reqId, frame, transfer);
    });
  }

  /** Advances the simulation by one or more seasons, yielding cleanly between steps. */
  step(options?: StepOptions): Promise<StepReply> {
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
        options?.signal,
        options?.onProgress,
        (res, err) => {
          if (err !== null) {
            resolve({ ok: false, error: err });
            return;
          }
          if (res === null || res.op !== "step") {
            resolve(makeReplyErr("sim_fault", "unexpected response frame for step"));
            return;
          }
          if (res.reply.ok) {
            resolve({
              ok: true,
              revision: res.reply.revision,
              season: res.reply.season,
              simHash: res.reply.simHash,
              rngState: res.reply.rngState,
              done: res.reply.done,
              elapsedMs: res.reply.elapsedMs,
            });
            return;
          }
          resolve({ ok: false, error: normalizeSimError(res.reply.error) });
        },
      );
      this.sendFrame(reqId, frame);
    });
  }

  /** Requests cooperative cancellation of an active multi-step run. */
  cancel(targetReqId?: number): Promise<CancelReplyPayload> {
    if (this.disposed) {
      return Promise.resolve({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0 });
    }
    const reqId = this.nextReqId++;
    const frame: SimPortWireRequest =
      targetReqId !== undefined
        ? { op: "cancel", reqId, targetReqId }
        : { op: "cancel", reqId };

    return new Promise<CancelReplyPayload>((resolve) => {
      this.registerPending(reqId, "cancel", DEFAULT_DISPOSE_TIMEOUT_MS, undefined, undefined, (res) => {
        if (res !== null && res.op === "cancel") {
          resolve(res.reply);
          return;
        }
        resolve({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0, timedOut: true });
      });
      this.sendFrame(reqId, frame);
    });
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
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.disposePromise = Promise.resolve();
    this.endpoint.removeEventListener("message", this.messageHandler);
    this.failAll("transport_closed", "simulation client closed");
    try {
      this.endpoint.close?.();
    } catch {
      // Endpoint may already be terminated.
    }
    this.onClose();
  }

  /** Idempotently sends `dispose`, settles remaining requests, and closes the endpoint. */
  dispose(options?: { readonly waitForAck?: boolean }): Promise<void> {
    if (options?.waitForAck === false) {
      this.closeImmediately();
      return this.disposePromise ?? Promise.resolve();
    }
    if (this.disposePromise !== null) {
      return this.disposePromise;
    }
    this.disposed = true;
    const reqId = this.nextReqId++;
    const frame: SimPortWireRequest = { op: "dispose", reqId };

    this.disposePromise = new Promise<void>((resolve) => {
      let settled = false;
      const finish = (): void => {
        if (settled) {
          return;
        }
        settled = true;
        this.endpoint.removeEventListener("message", this.messageHandler);
        this.failAll("transport_closed", "simulation client disposed");
        this.endpoint.close?.();
        this.onClose();
        resolve();
      };

      const timer = setTimeout(finish, DEFAULT_DISPOSE_TIMEOUT_MS);
      this.pending.set(reqId, {
        op: "dispose",
        timer,
        onProgress: undefined,
        cleanupAbort: undefined,
        settle: () => {
          finish();
        },
      });

      // Settle any pre-existing non-dispose calls immediately so callers never hang during teardown.
      for (const [id, entry] of Array.from(this.pending.entries())) {
        if (id === reqId) {
          continue;
        }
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
    signal: AbortSignal | undefined,
    onProgress: ((completedSteps: number, season: number) => void) | undefined,
    settle: PendingEntry["settle"],
  ): void {
    const timer =
      timeoutMs > 0 && Number.isFinite(timeoutMs)
        ? setTimeout(() => {
            const entry = this.pending.get(reqId);
            if (entry === undefined) {
              return;
            }
            this.pending.delete(reqId);
            this.clearEntryHooks(entry);
            if (op === "step") {
              this.trySendCancel(reqId);
            }
            entry.settle(null, {
              code: "aborted",
              message: `${op} request timed out after ${timeoutMs}ms`,
              domainCode: "timeout",
            });
          }, timeoutMs)
        : null;

    let cleanupAbort: (() => void) | undefined;
    if (signal !== undefined) {
      const onAbort = (): void => {
        const entry = this.pending.get(reqId);
        if (entry === undefined) {
          return;
        }
        this.pending.delete(reqId);
        this.clearEntryHooks(entry);
        if (op === "step") {
          this.trySendCancel(reqId);
        }
        entry.settle(null, { code: "aborted", message: `${op} request aborted` });
      };
      signal.addEventListener("abort", onAbort, { once: true });
      cleanupAbort = () => {
        signal.removeEventListener("abort", onAbort);
      };
    }

    this.pending.set(reqId, { op, settle, timer, onProgress, cleanupAbort });
  }

  private sendFrame(reqId: number, frame: SimPortWireRequest, transfer?: Transferable[]): void {
    try {
      if (transfer !== undefined && transfer.length > 0) {
        this.endpoint.postMessage(frame, transfer);
      } else {
        this.endpoint.postMessage(frame);
      }
    } catch (err: unknown) {
      const entry = this.pending.get(reqId);
      if (entry === undefined) {
        return;
      }
      this.pending.delete(reqId);
      this.clearEntryHooks(entry);
      const message = err instanceof Error ? err.message : String(err);
      entry.settle(null, { code: "transport_closed", message });
    }
  }

  private trySendCancel(targetReqId: number): void {
    try {
      const cancelFrame: SimPortWireRequest = {
        op: "cancel",
        reqId: this.nextReqId++,
        targetReqId,
      };
      this.endpoint.postMessage(cancelFrame);
    } catch {
      // Transport is already shutting down; caller already received abort settlement.
    }
  }

  private clearEntryHooks(entry: PendingEntry): void {
    if (entry.timer !== null) {
      clearTimeout(entry.timer);
    }
    entry.cleanupAbort?.();
  }

  private handleMessage(data: unknown): void {
    if (!isWireResponse(data)) {
      return;
    }
    const entry = this.pending.get(data.reqId);
    if (entry === undefined) {
      return;
    }
    if (data.op === "step-progress") {
      entry.onProgress?.(data.completedSteps, data.season);
      return;
    }
    this.pending.delete(data.reqId);
    this.clearEntryHooks(entry);
    entry.settle(data, null);
  }
}
