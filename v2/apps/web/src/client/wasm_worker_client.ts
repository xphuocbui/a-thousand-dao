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

  constructor(options?: WasmWorkerClientOptions) {
    this.worker = options?.workerFactory
      ? options.workerFactory()
      : defaultWorkerFactory();

    if (options?.seed !== undefined && options.seed.length > 0) {
      this.worker.postMessage({ op: "init", reqId: 0, seed: options.seed });
    }

    this.onError = (event: ErrorEvent) => {
      const msg = event.message || "wasm simulation worker error";
      this.rpc.failAll("sim_fault", msg);
    };
    this.onMessageError = () => {
      this.rpc.failAll("sim_fault", "wasm simulation worker message deserialization error");
    };

    this.worker.addEventListener("error", this.onError);
    this.worker.addEventListener("messageerror", this.onMessageError);

    this.rpc = new PortRpcSession(this.worker, {
      defaultTimeoutMs: options?.requestTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS,
      onClose: () => {
        this.worker.removeEventListener("error", this.onError);
        this.worker.removeEventListener("messageerror", this.onMessageError);
        this.worker.terminate();
      },
    });
  }

  get isDisposed(): boolean {
    return this.rpc.isDisposed;
  }

  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    return this.rpc.post(cmd, options);
  }

  step(options?: StepOptions): Promise<StepReply> {
    return this.rpc.step(options);
  }

  cancel(targetReqId?: number): Promise<CancelReplyPayload> {
    return this.rpc.cancel(targetReqId);
  }

  dispose(): Promise<void> {
    return this.rpc.dispose();
  }
}
