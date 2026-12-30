/**
 * Browser `GameClient` backed by the dedicated `wasm_worker.ts` Web Worker.
 *
 * Uses the exact same `PortRpcSession` framing as `ElectronGameClient`.
 */

import type { CommandEnvelope, Reply, StepReply } from "@ttd/bridge-types";
import {
  DEFAULT_RPC_TIMEOUT_MS,
  PortRpcSession,
  type CancelReplyPayload,
  type MessageEndpoint,
  type PortGameClient,
  type PostOptions,
  type StepOptions,
} from "./port_protocol.js";

/** Minimal Worker surface needed by `WasmWorkerGameClient` (supports injection in tests). */
export interface SimWorkerLike extends MessageEndpoint {
  addEventListener(type: "message", listener: (event: MessageEvent<unknown>) => void): void;
  addEventListener(type: "error", listener: (event: ErrorEvent) => void): void;
  addEventListener(type: "messageerror", listener: (event: MessageEvent<unknown>) => void): void;
  removeEventListener(type: "message", listener: (event: MessageEvent<unknown>) => void): void;
  removeEventListener(type: "error", listener: (event: ErrorEvent) => void): void;
  removeEventListener(type: "messageerror", listener: (event: MessageEvent<unknown>) => void): void;
  terminate(): void;
}

/** Configuration options for `WasmWorkerGameClient`. */
export interface WasmWorkerClientOptions {
  readonly seed?: string;
  readonly requestTimeoutMs?: number;
  readonly workerFactory?: () => SimWorkerLike;
  readonly onFault?: (message: string) => void;
}

function defaultWorkerFactory(): Worker {
  // Keep `new URL(...)` inline inside `new Worker(...)` so Vite statically emits the worker chunk.
  return new Worker(new URL("./wasm_worker.ts", import.meta.url), {
    type: "module",
    name: "ttd-sim-wasm",
  });
}

/**
 * `GameClient` implementation communicating with `wasm_worker.ts` over `Worker.postMessage`.
 */
export class WasmWorkerGameClient implements PortGameClient {
  readonly transport = "wasm-worker" as const;
  private readonly worker: SimWorkerLike;
  private readonly rpc: PortRpcSession;
  private readonly onError: (event: ErrorEvent) => void;
  private readonly onMessageError: (event: MessageEvent<unknown>) => void;
  private faulted = false;
  private faultMessage = "wasm simulation worker faulted";

  constructor(options?: WasmWorkerClientOptions) {
    this.worker = options?.workerFactory
      ? options.workerFactory()
      : defaultWorkerFactory();

    if (options?.seed !== undefined && options.seed.length > 0) {
      this.worker.postMessage({ op: "init", reqId: 0, seed: options.seed });
    }

    const markFaulted = (msg: string): void => {
      if (this.faulted) {
        return;
      }
      this.faulted = true;
      this.faultMessage = msg;
      this.rpc.failAll("sim_fault", msg);
      this.rpc.closeImmediately();
      options?.onFault?.(msg);
    };

    this.onError = (event: ErrorEvent) => {
      markFaulted(event.message || "wasm simulation worker error");
    };
    this.onMessageError = () => {
      markFaulted("wasm simulation worker message deserialization error");
    };

    this.worker.addEventListener("error", this.onError);
    this.worker.addEventListener("messageerror", this.onMessageError);

    this.rpc = new PortRpcSession(this.worker, {
      defaultTimeoutMs: options?.requestTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS,
      preferRawBytes: true,
      onClose: () => {
        this.worker.removeEventListener("error", this.onError);
        this.worker.removeEventListener("messageerror", this.onMessageError);
        this.worker.terminate();
      },
    });
  }

  get isDisposed(): boolean {
    return this.faulted || this.rpc.isDisposed;
  }

  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    if (this.faulted) {
      return Promise.resolve({ ok: false, error: { code: "sim_fault", message: this.faultMessage } });
    }
    return this.rpc.post(cmd, options);
  }

  step(options?: StepOptions): Promise<StepReply> {
    if (this.faulted) {
      return Promise.resolve({ ok: false, error: { code: "sim_fault", message: this.faultMessage } });
    }
    return this.rpc.step(options);
  }

  cancel(targetReqId?: number): Promise<CancelReplyPayload> {
    return this.rpc.cancel(targetReqId);
  }

  dispose(): Promise<void> {
    return this.rpc.dispose();
  }
}
