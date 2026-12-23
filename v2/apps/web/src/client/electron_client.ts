/**
 * Electron renderer `GameClient` backed by preload's `MessagePort` handshake.
 *
 * Uses the exact channel and handshake implemented in
 * `v2/apps/desktop/src/preload/index.ts` (`window.ttdDesktop.requestSimPort()`).
 */

import type { CommandEnvelope, Reply, StepReply } from "@ttd/bridge-types";
import {
  DEFAULT_RPC_TIMEOUT_MS,
  PortRpcSession,
  isObjectRecord,
  type CancelReplyPayload,
  type PortGameClient,
  type PostOptions,
  type StepOptions,
} from "./port_protocol.js";

/** Preload window message channel carrying the transferred simulation `MessagePort`. */
export const SIM_PORT_CHANNEL = "ttd:sim-port";

/** Default timeout while waiting for Electron main to broker the simulation `MessagePort`. */
export const DEFAULT_HANDSHAKE_TIMEOUT_MS = 10_000;

/** Configuration options for `ElectronGameClient.connect()`. */
export interface ElectronClientOptions {
  readonly handshakeTimeoutMs?: number;
  readonly requestTimeoutMs?: number;
}

/** Returns true when executing inside Electron with the preload `ttdDesktop` bridge present. */
export function isElectronBridgeAvailable(): boolean {
  return (
    typeof window !== "undefined" &&
    window.ttdDesktop !== undefined &&
    typeof window.ttdDesktop.requestSimPort === "function"
  );
}

/**
 * Acquires the transferred `MessagePort` from Electron preload by registering the
 * window listener before invoking `window.ttdDesktop.requestSimPort()`.
 */
export function acquireElectronSimPort(
  handshakeTimeoutMs: number = DEFAULT_HANDSHAKE_TIMEOUT_MS,
): Promise<MessagePort> {
  if (!isElectronBridgeAvailable() || window.ttdDesktop === undefined) {
    return Promise.reject(new Error("Electron preload bridge window.ttdDesktop is unavailable"));
  }
  const bridge = window.ttdDesktop;

  return new Promise<MessagePort>((resolve, reject) => {
    let settled = false;
    let timer: ReturnType<typeof setTimeout> | null = null;

    const cleanup = (): void => {
      window.removeEventListener("message", onMessage);
      if (timer !== null) {
        clearTimeout(timer);
        timer = null;
      }
    };

    const fail = (err: Error): void => {
      if (settled) {
        return;
      }
      settled = true;
      cleanup();
      reject(err);
    };

    const onMessage = (event: MessageEvent<unknown>): void => {
      if (event.source !== window || !isObjectRecord(event.data)) {
        return;
      }
      if (event.data["type"] !== SIM_PORT_CHANNEL) {
        return;
      }
      const transferred = event.ports[0];
      if (!(transferred instanceof MessagePort)) {
        return;
      }
      if (settled) {
        transferred.close();
        return;
      }
      settled = true;
      cleanup();
      resolve(transferred);
    };

    window.addEventListener("message", onMessage);
    timer = setTimeout(() => {
      fail(new Error(`Timed out waiting for ${SIM_PORT_CHANNEL} MessagePort after ${handshakeTimeoutMs}ms`));
    }, handshakeTimeoutMs);

    void bridge.requestSimPort().then(
      (ok) => {
        if (!ok) {
          fail(new Error("Electron main refused ttd:request-sim-port handshake"));
        }
      },
      (err: unknown) => {
        const message = err instanceof Error ? err.message : String(err);
        fail(new Error(`ttd:request-sim-port failed: ${message}`));
      },
    );
  });
}

/**
 * `GameClient` implementation communicating with Electron's `sim-process.js`
 * `utilityProcess` over a dedicated transferred `MessagePort`.
 */
export class ElectronGameClient implements PortGameClient {
  readonly transport = "electron" as const;
  private readonly rpc: PortRpcSession;

  private constructor(port: MessagePort, requestTimeoutMs: number) {
    this.rpc = new PortRpcSession(port, {
      defaultTimeoutMs: requestTimeoutMs,
    });
  }

  /** Connects via Electron preload's `window.ttdDesktop.requestSimPort()` handshake. */
  static async connect(options?: ElectronClientOptions): Promise<ElectronGameClient> {
    const port = await acquireElectronSimPort(
      options?.handshakeTimeoutMs ?? DEFAULT_HANDSHAKE_TIMEOUT_MS,
    );
    return new ElectronGameClient(port, options?.requestTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS);
  }

  /** Wraps an already-acquired `MessagePort` (useful for unit tests and custom hosts). */
  static fromPort(port: MessagePort, options?: Pick<ElectronClientOptions, "requestTimeoutMs">): ElectronGameClient {
    return new ElectronGameClient(port, options?.requestTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS);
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
