/**
 * Browser `GameClient` backed by the dedicated `wasm_worker.ts` Web Worker.
 *
 * Uses the exact same `PortRpcSession` framing as `ElectronGameClient`, and adds
 * bounded automatic worker respawn (`T-133`) when `WasmSimHost` panics/traps.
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
import {
  DEFAULT_MAX_WORKER_RESPAWNS,
  DEFAULT_RESPAWN_WINDOW_MS,
  WorkerRespawnBudget,
  isPoisonedReplyFrame,
  isWorkerFaultFrame,
  type WasmWorkerRespawnInfo,
} from "./worker_respawn.js";

export type { WasmWorkerRespawnInfo } from "./worker_respawn.js";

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
  readonly maxRespawns?: number;
  readonly respawnWindowMs?: number;
  readonly now?: () => number;
  readonly onFault?: (message: string) => void;
  readonly onRespawn?: (info: WasmWorkerRespawnInfo) => void;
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
  private readonly seed: string | undefined;
  private readonly requestTimeoutMs: number;
  private readonly workerFactory: () => SimWorkerLike;
  private readonly respawnBudget: WorkerRespawnBudget;
  private worker!: SimWorkerLike;
  private rpc!: PortRpcSession;
  private onFaultCb: ((message: string) => void) | null;
  private onRespawnCb: ((info: WasmWorkerRespawnInfo) => void) | null;
  private pendingRespawnInfo: WasmWorkerRespawnInfo | null = null;
  private pendingFaultMessage: string | null = null;
  private clientDisposed = false;
  private disposePromise: Promise<void> | null = null;
  private faulted = false;
  private faultMessage = "wasm simulation worker faulted";
  private totalRespawns = 0;

  constructor(options?: WasmWorkerClientOptions) {
    this.seed = options?.seed;
    this.requestTimeoutMs = options?.requestTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS;
    this.workerFactory = options?.workerFactory ?? defaultWorkerFactory;
    this.respawnBudget = new WorkerRespawnBudget({
      maxRespawns: options?.maxRespawns ?? DEFAULT_MAX_WORKER_RESPAWNS,
      windowMs: options?.respawnWindowMs ?? DEFAULT_RESPAWN_WINDOW_MS,
      ...(options?.now !== undefined ? { now: options.now } : {}),
    });
    this.onFaultCb = options?.onFault ?? null;
    this.onRespawnCb = options?.onRespawn ?? null;
    this.attachWorker(this.workerFactory());
  }

  private attachWorker(nextWorker: SimWorkerLike): void {
    this.worker = nextWorker;
    if (this.seed !== undefined && this.seed.length > 0) {
      nextWorker.postMessage({ op: "init", reqId: 0, seed: this.seed });
    }
    const onFaultMessage = (event: MessageEvent<unknown>): void => {
      if (this.worker !== nextWorker || this.clientDisposed) return;
      const fault = isWorkerFaultFrame(event.data) ?? isPoisonedReplyFrame(event.data);
      if (fault !== null) {
        this.handleWorkerFault(nextWorker, fault.message);
      }
    };
    const onError = (event: ErrorEvent): void => {
      if (this.worker !== nextWorker || this.clientDisposed) return;
      this.handleWorkerFault(nextWorker, event.message || "wasm simulation worker error");
    };
    const onMessageError = (): void => {
      if (this.worker !== nextWorker || this.clientDisposed) return;
      this.handleWorkerFault(nextWorker, "wasm simulation worker message deserialization error");
    };
    // Attach `PortRpcSession` BEFORE `onFaultMessage` so any triggering `reqId` reply settles first.
    this.rpc = new PortRpcSession(nextWorker, {
      defaultTimeoutMs: this.requestTimeoutMs,
      preferRawBytes: true,
      onClose: () => {
        nextWorker.removeEventListener("message", onFaultMessage);
        nextWorker.removeEventListener("error", onError);
        nextWorker.removeEventListener("messageerror", onMessageError);
        nextWorker.terminate();
      },
    });
    nextWorker.addEventListener("message", onFaultMessage);
    nextWorker.addEventListener("error", onError);
    nextWorker.addEventListener("messageerror", onMessageError);
  }

  private markPermanentlyFaulted(prevRpc: PortRpcSession, msg: string): void {
    this.faulted = true;
    this.faultMessage = msg;
    this.pendingRespawnInfo = null;
    prevRpc.failAll("sim_fault", msg);
    prevRpc.closeImmediately();
    if (this.onFaultCb !== null) {
      this.onFaultCb(msg);
    } else {
      this.pendingFaultMessage = msg;
    }
  }

  private handleWorkerFault(deadWorker: SimWorkerLike, msg: string): void {
    if (this.clientDisposed || this.faulted || this.worker !== deadWorker) {
      return;
    }
    const prevRpc = this.rpc;
    const budget = this.respawnBudget.tryConsume();
    if (!budget.allowed) {
      this.markPermanentlyFaulted(prevRpc, msg);
      return;
    }
    let replacement: SimWorkerLike;
    try {
      replacement = this.workerFactory();
    } catch (spawnErr: unknown) {
      const spawnMsg = spawnErr instanceof Error ? spawnErr.message : String(spawnErr);
      this.markPermanentlyFaulted(prevRpc, `${msg} (respawn failed: ${spawnMsg})`);
      return;
    }
    this.totalRespawns += 1;
    this.attachWorker(replacement);
    prevRpc.failAll("transport_closed", "wasm simulation worker respawned");
    prevRpc.closeImmediately();
    const info: WasmWorkerRespawnInfo = {
      attempt: budget.attempt,
      maxRespawns: budget.maxRespawns,
      reason: msg,
    };
    if (this.onRespawnCb !== null) {
      this.onRespawnCb(info);
    } else {
      this.pendingRespawnInfo = info;
    }
  }

  /** Registers or clears a callback invoked after a bounded automatic worker respawn. */
  setOnRespawn(cb: ((info: WasmWorkerRespawnInfo) => void) | null): void {
    this.onRespawnCb = cb;
    if (cb !== null && this.pendingRespawnInfo !== null && !this.clientDisposed && !this.faulted) {
      const info = this.pendingRespawnInfo;
      this.pendingRespawnInfo = null;
      cb(info);
    }
  }

  /** Registers or clears a callback invoked when the worker faults and respawn budget is exhausted. */
  setOnFault(cb: ((message: string) => void) | null): void {
    this.onFaultCb = cb;
    if (cb !== null && this.pendingFaultMessage !== null && !this.clientDisposed) {
      const msg = this.pendingFaultMessage;
      this.pendingFaultMessage = null;
      cb(msg);
    }
  }

  /** Total automatic worker respawns performed by this client instance. */
  get respawnCount(): number {
    return this.totalRespawns;
  }

  get isDisposed(): boolean {
    return this.clientDisposed || this.faulted || this.rpc.isDisposed;
  }

  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    if (this.clientDisposed) {
      return Promise.resolve({ ok: false, error: { code: "transport_closed", message: "simulation client is disposed" } });
    }
    if (this.faulted) {
      return Promise.resolve({ ok: false, error: { code: "sim_fault", message: this.faultMessage } });
    }
    return this.rpc.post(cmd, options);
  }

  step(options?: StepOptions): Promise<StepReply> {
    if (this.clientDisposed) {
      return Promise.resolve({ ok: false, error: { code: "transport_closed", message: "simulation client is disposed" } });
    }
    if (this.faulted) {
      return Promise.resolve({ ok: false, error: { code: "sim_fault", message: this.faultMessage } });
    }
    return this.rpc.step(options);
  }

  cancel(targetReqId?: number): Promise<CancelReplyPayload> {
    if (this.clientDisposed || this.faulted) {
      return Promise.resolve({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0 });
    }
    return this.rpc.cancel(targetReqId);
  }

  dispose(): Promise<void> {
    if (this.disposePromise !== null) {
      return this.disposePromise;
    }
    this.clientDisposed = true;
    this.pendingRespawnInfo = null;
    this.pendingFaultMessage = null;
    this.onRespawnCb = null;
    this.onFaultCb = null;
    this.disposePromise = this.rpc.dispose();
    return this.disposePromise;
  }
}
