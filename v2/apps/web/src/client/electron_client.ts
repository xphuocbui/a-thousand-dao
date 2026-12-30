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
export const DEFAULT_HANDSHAKE_TIMEOUT_MS = 20_000;

/** Metadata forwarded by Electron main when a simulation `MessagePort` is rebound. */
export interface SimReconnectInfo {
  readonly restarted: boolean;
  readonly worldRestored: boolean;
  readonly restoreError?: string | null;
  readonly nonce?: string | null;
}

/** Payload emitted when Electron main gives up restarting the simulation utility process. */
export interface SimCrashInfo {
  readonly code: number | null;
  readonly error: string;
}

/** Configuration options for `ElectronGameClient.connect()`. */
export interface ElectronClientOptions {
  readonly handshakeTimeoutMs?: number;
  readonly requestTimeoutMs?: number;
  readonly signal?: AbortSignal;
  readonly onReconnect?: (info?: SimReconnectInfo) => void;
  readonly onSimCrashed?: (info: SimCrashInfo) => void;
}

interface PortWaiter {
  readonly nonce: string;
  readonly seq: number;
  readonly resolve: (port: MessagePort) => void;
  readonly reject: (err: Error) => void;
  readonly cleanup: () => void;
}

const HANDSHAKE_NONCE_PREFIX = "sim-";
let nextHandshakeNonceSeq = 1;
let nextPortArrivalSeq = 0;
let latestIssuedNonceSeq = 0;
let latestIssuedNonce = "";
const portWaitersByNonce = new Map<string, PortWaiter>();
const claimedHandshakePorts = new WeakSet<MessagePort>();
const handshakeReconnectMeta = new WeakMap<MessagePort, SimReconnectInfo>();
const handshakeArrivalSeq = new WeakMap<MessagePort, number>();
const handshakeNonceSeq = new WeakMap<MessagePort, number>();
let activeRebindListeners = 0;
let activeConnectInFlight = 0;
let pendingConnectRestartPort: {
  readonly port: MessagePort;
  readonly meta: SimReconnectInfo;
  readonly arrivalSeq: number;
} | null = null;
let installedPortWindow: Window | null = null;

type CrashBridgeLike = { readonly onSimCrashed?: (cb: (info: SimCrashInfo) => void) => () => void };
const crashSubscribers = new Set<(info: SimCrashInfo) => void>();
let installedCrashBridge: CrashBridgeLike | null = null;
let installedCrashUnsub: (() => void) | null = null;

function closePortQuietly(port: MessagePort): void {
  try { port.close(); } catch { /* Port already closed. */ }
}

/**
 * Multiplexes `window.ttdDesktop.onSimCrashed` across `connect()`, `acquireElectronSimPort()`,
 * and active `ElectronGameClient` instances so handoffs have ZERO microtask crash gap (`T-133`)
 * without clobbering single-slot test mocks.
 */
function subscribeSimCrashed(
  bridge: CrashBridgeLike | null | undefined,
  listener: (info: SimCrashInfo) => void,
): (() => void) | null {
  if (bridge === null || bridge === undefined || typeof bridge.onSimCrashed !== "function") {
    return null;
  }
  if (installedCrashBridge !== bridge) {
    installedCrashUnsub?.();
    installedCrashUnsub = null;
    installedCrashBridge = bridge;
    installedCrashUnsub = bridge.onSimCrashed((info) => {
      for (const fn of Array.from(crashSubscribers)) fn(info);
    });
  }
  crashSubscribers.add(listener);
  let active = true;
  return () => {
    if (!active) return;
    active = false;
    crashSubscribers.delete(listener);
    if (crashSubscribers.size === 0) {
      const unsub = installedCrashUnsub;
      installedCrashUnsub = null;
      installedCrashBridge = null;
      unsub?.();
    }
  };
}

function bufferConnectRestartPort(
  transferred: MessagePort,
  data: Record<string, unknown>,
  nonce: string | null,
  arrivalSeq: number,
): void {
  const addressedToInFlightConnect = activeConnectInFlight > 0 && nonce !== null && nonce === latestIssuedNonce;
  if (activeRebindListeners > 0 && !addressedToInFlightConnect) return;
  claimedHandshakePorts.add(transferred);
  if (activeConnectInFlight > 0) {
    if (pendingConnectRestartPort !== null) closePortQuietly(pendingConnectRestartPort.port);
    pendingConnectRestartPort = {
      port: transferred,
      arrivalSeq,
      meta: {
        restarted: true,
        worldRestored: data["worldRestored"] === true,
        restoreError: typeof data["restoreError"] === "string" ? data["restoreError"] : null,
        nonce,
      },
    };
  } else {
    closePortQuietly(transferred);
  }
}

function parseHandshakeNonceSeq(nonce: string | null): number | null {
  if (nonce === null || !nonce.startsWith(HANDSHAKE_NONCE_PREFIX)) return null;
  const seq = Number.parseInt(nonce.slice(HANDSHAKE_NONCE_PREFIX.length), 10);
  return Number.isInteger(seq) && seq > 0 ? seq : null;
}

function isAllowedOrigin(origin: string): boolean {
  if (typeof window === "undefined") return true;
  const winOrigin = window.location.origin;
  if (origin === "null") return false;
  if (winOrigin === "null" || winOrigin.length === 0) return origin.length === 0;
  return origin === winOrigin;
}

function handleSharedSimPortMessage(event: MessageEvent<unknown>): void {
  if (event.source !== window || !isAllowedOrigin(event.origin) || !isObjectRecord(event.data)) return;
  if (event.data["type"] !== SIM_PORT_CHANNEL) return;
  const transferred = event.ports[0];
  if (!(transferred instanceof MessagePort) || claimedHandshakePorts.has(transferred)) return;
  const arrivalSeq = ++nextPortArrivalSeq;
  const msgNonce = typeof event.data["nonce"] === "string" ? event.data["nonce"] : null;
  const restarted = event.data["restarted"] === true;

  // Check explicit nonce waiters BEFORE dropping `restarted: true` frames so coalesced
  // crash-recovery handshakes resolve `acquireElectronSimPort()` instead of leaking the port.
  if (msgNonce !== null) {
    const matched = portWaitersByNonce.get(msgNonce);
    if (matched !== undefined) {
      portWaitersByNonce.delete(msgNonce);
      if (matched.seq < latestIssuedNonceSeq) {
        matched.cleanup();
        matched.reject(new DOMException("Superseded Electron sim port handshake", "AbortError"));
        claimedHandshakePorts.add(transferred);
        closePortQuietly(transferred);
        return;
      }
      if (restarted) {
        handshakeReconnectMeta.set(transferred, {
          restarted: true,
          worldRestored: event.data["worldRestored"] === true,
          restoreError: typeof event.data["restoreError"] === "string" ? event.data["restoreError"] : null,
          nonce: msgNonce,
        });
      }
      handshakeArrivalSeq.set(transferred, arrivalSeq);
      handshakeNonceSeq.set(transferred, matched.seq);
      claimedHandshakePorts.add(transferred);
      matched.cleanup();
      matched.resolve(transferred);
      return;
    }
    if (restarted) {
      // Unmatched restart port belongs to an active client's `onPortRebind` listener or an in-flight `connect()` (`RC8A-P2-03`).
      bufferConnectRestartPort(transferred, event.data, msgNonce, arrivalSeq);
      return;
    }
    const msgSeq = parseHandshakeNonceSeq(msgNonce);
    if (msgSeq !== null && msgSeq < latestIssuedNonceSeq) {
      claimedHandshakePorts.add(transferred);
      closePortQuietly(transferred);
      return;
    }
    // Preserve unmatched `!restarted` rebind frames when an active client listener is attached (`RC15-8A-P1-05`).
    if (activeRebindListeners > 0 && portWaitersByNonce.size === 0) return;
    claimedHandshakePorts.add(transferred);
    closePortQuietly(transferred);
    return;
  }
  if (restarted) {
    bufferConnectRestartPort(transferred, event.data, null, arrivalSeq);
    return;
  }
  // Legacy preload fallback (no nonce): leave for `onPortRebind` when connected with no handshake waiter (`RC15-8A-P1-05`).
  if (portWaitersByNonce.size === 0 && activeRebindListeners > 0) return;
  if (portWaitersByNonce.size !== 1) {
    claimedHandshakePorts.add(transferred);
    closePortQuietly(transferred);
    return;
  }
  const first = portWaitersByNonce.entries().next();
  if (first.done) {
    claimedHandshakePorts.add(transferred);
    closePortQuietly(transferred);
    return;
  }
  const [key, entry] = first.value;
  portWaitersByNonce.delete(key);
  handshakeArrivalSeq.set(transferred, arrivalSeq);
  handshakeNonceSeq.set(transferred, entry.seq);
  claimedHandshakePorts.add(transferred);
  entry.cleanup();
  entry.resolve(transferred);
}

function ensurePortDispatcher(): void {
  if (typeof window === "undefined" || installedPortWindow === window) return;
  installedPortWindow?.removeEventListener("message", handleSharedSimPortMessage);
  installedPortWindow = window;
  window.addEventListener("message", handleSharedSimPortMessage);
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
 * Acquires the transferred `MessagePort` from Electron preload using a monotonic
 * `nonce`-keyed waiter map so React StrictMode double-mounts never cross-wire ports.
 */
export function acquireElectronSimPort(
  handshakeTimeoutMs: number = DEFAULT_HANDSHAKE_TIMEOUT_MS,
  signal?: AbortSignal,
): Promise<MessagePort> {
  if (!isElectronBridgeAvailable() || window.ttdDesktop === undefined) {
    return Promise.reject(new Error("Electron preload bridge window.ttdDesktop is unavailable"));
  }
  if (signal?.aborted) return Promise.reject(new DOMException("Electron sim port handshake aborted", "AbortError"));
  ensurePortDispatcher();
  const bridge = window.ttdDesktop;
  const seq = nextHandshakeNonceSeq++;
  const nonce = `${HANDSHAKE_NONCE_PREFIX}${seq}`;
  latestIssuedNonceSeq = seq;
  latestIssuedNonce = nonce;
  for (const [oldNonce, oldWaiter] of Array.from(portWaitersByNonce.entries())) {
    portWaitersByNonce.delete(oldNonce);
    oldWaiter.cleanup();
    oldWaiter.reject(new DOMException("Superseded Electron sim port handshake", "AbortError"));
  }
  return new Promise<MessagePort>((resolve, reject) => {
    let settled = false;
    let timer: ReturnType<typeof setTimeout> | null = null;
    let unsubCrash: (() => void) | null = null;
    const cleanup = (): void => {
      if (timer !== null) { clearTimeout(timer); timer = null; }
      if (unsubCrash !== null) { unsubCrash(); unsubCrash = null; }
      signal?.removeEventListener("abort", onAbort);
    };
    const fail = (err: Error): void => {
      if (settled) return;
      settled = true;
      if (portWaitersByNonce.get(nonce) === waiter) portWaitersByNonce.delete(nonce);
      cleanup();
      reject(err);
    };
    const onAbort = (): void => fail(new DOMException("Electron sim port handshake aborted", "AbortError"));

    const waiter: PortWaiter = {
      nonce,
      seq,
      resolve: (port: MessagePort) => {
        if (settled) {
          claimedHandshakePorts.add(port);
          closePortQuietly(port);
          return;
        }
        settled = true;
        resolve(port);
      },
      reject: fail,
      cleanup,
    };

    portWaitersByNonce.set(nonce, waiter);
    signal?.addEventListener("abort", onAbort, { once: true });
    unsubCrash = subscribeSimCrashed(bridge, (info) => fail(new Error(`Simulation crashed during startup: ${info.error}`)));
    timer = setTimeout(
      () => fail(new Error(`Timed out waiting for ${SIM_PORT_CHANNEL} MessagePort after ${handshakeTimeoutMs}ms`)),
      handshakeTimeoutMs,
    );

    void bridge.requestSimPort(nonce).then(
      (ok) => { if (!ok) fail(new Error("Electron main refused ttd:request-sim-port handshake")); },
      (err: unknown) => fail(new Error(`ttd:request-sim-port failed: ${err instanceof Error ? err.message : String(err)}`)),
    );
  });
}

/**
 * `GameClient` implementation communicating with Electron's `sim-process.js`
 * `utilityProcess` over a dedicated transferred `MessagePort`.
 * Keeps a persistent `ttd:sim-port` listener so post-crash utility restarts
 * cleanly rebind to the replacement `MessagePort`.
 */
export class ElectronGameClient implements PortGameClient {
  readonly transport = "electron" as const;
  private currentPort: MessagePort;
  private rpc: PortRpcSession;
  private readonly requestTimeoutMs: number;
  private readonly listenForRebind: boolean;
  private rebindListenerActive = false;
  private readonly onPortRebind: (event: MessageEvent<unknown>) => void;
  private unsubCrash: (() => void) | null = null;
  private onReconnect: ((info?: SimReconnectInfo) => void) | null;
  private onSimCrashed: ((info: SimCrashInfo) => void) | null;
  private pendingInitialReconnectMeta: SimReconnectInfo | null;
  private pendingCrashInfo: SimCrashInfo | null = null;
  private clientDisposed = false;
  private disposePromise: Promise<void> | null = null;

  private constructor(
    port: MessagePort,
    requestTimeoutMs: number,
    listenForRebind: boolean,
    onReconnect?: (info?: SimReconnectInfo) => void,
    onSimCrashed?: (info: SimCrashInfo) => void,
    initialReconnectMeta?: SimReconnectInfo,
  ) {
    this.currentPort = port;
    this.requestTimeoutMs = requestTimeoutMs;
    this.listenForRebind = listenForRebind && typeof window !== "undefined";
    this.onReconnect = onReconnect ?? null;
    this.onSimCrashed = onSimCrashed ?? null;
    this.pendingInitialReconnectMeta = initialReconnectMeta ?? null;
    // Electron 45 `MessagePort` -> `utilityProcess` `MessagePortMain` delivers
    // `event.data === null` if an `ArrayBuffer` is listed in `transfer`.
    // Keep `wireCmd.payloadJson = ""` deduplication in `PortRpcSession`, but disable transferables here.
    this.rpc = new PortRpcSession(port, { defaultTimeoutMs: requestTimeoutMs, allowTransfer: false });
    this.onPortRebind = (event: MessageEvent<unknown>): void => {
      if (event.source !== window || !isAllowedOrigin(event.origin) || !isObjectRecord(event.data)) return;
      if (event.data["type"] !== SIM_PORT_CHANNEL) return;
      const nextPort = event.ports[0];
      if (!(nextPort instanceof MessagePort)) return;
      if (this.clientDisposed) { closePortQuietly(nextPort); return; }
      if (nextPort === this.currentPort || claimedHandshakePorts.has(nextPort)) return;
      const restarted = event.data["restarted"] === true;
      const msgNonce = typeof event.data["nonce"] === "string" ? event.data["nonce"] : null;
      // Ignore handshake ports targeted at an active `acquireElectronSimPort` waiter.
      if (!restarted) {
        if (portWaitersByNonce.size > 0) return;
        const msgSeq = parseHandshakeNonceSeq(msgNonce);
        if (
          msgNonce !== null &&
          msgNonce !== latestIssuedNonce &&
          ((latestIssuedNonceSeq > 0 && msgSeq === null) || (msgSeq !== null && msgSeq < latestIssuedNonceSeq))
        ) {
          claimedHandshakePorts.add(nextPort);
          closePortQuietly(nextPort);
          return;
        }
      }
      claimedHandshakePorts.add(nextPort);
      const worldRestored = event.data["worldRestored"] === true;
      const restoreError = typeof event.data["restoreError"] === "string" ? event.data["restoreError"] : null;
      const previous = this.rpc;
      this.currentPort = nextPort;
      this.rpc = new PortRpcSession(nextPort, { defaultTimeoutMs: this.requestTimeoutMs, allowTransfer: false });
      previous.failAll("transport_closed", restarted ? "simulation utility process restarted" : "simulation port rebound");
      previous.closeImmediately();
      const reconnectInfo: SimReconnectInfo = { restarted, worldRestored, restoreError, nonce: msgNonce };
      if (this.onReconnect !== null) this.onReconnect(reconnectInfo);
      else this.pendingInitialReconnectMeta = reconnectInfo;
    };
    if (this.listenForRebind) {
      window.addEventListener("message", this.onPortRebind);
      this.rebindListenerActive = true;
      activeRebindListeners += 1;
    }
    const bridge = this.listenForRebind ? (window.ttdDesktop ?? null) : null;
    this.unsubCrash = subscribeSimCrashed(bridge, (info) => {
      if (this.clientDisposed) return;
      this.clientDisposed = true;
      this.pendingInitialReconnectMeta = null;
      this.detachRebindListener();
      this.detachCrashListener();
      this.rpc.failAll("transport_closed", info.error || "simulation process crashed");
      this.rpc.closeImmediately();
      closePortQuietly(this.currentPort);
      if (this.onSimCrashed !== null) this.onSimCrashed(info);
      else this.pendingCrashInfo = info;
    });
    if (this.pendingInitialReconnectMeta !== null && this.onReconnect !== null && !this.clientDisposed) {
      const initialMeta = this.pendingInitialReconnectMeta;
      this.pendingInitialReconnectMeta = null;
      this.onReconnect(initialMeta);
    }
  }

  private detachRebindListener(): void {
    if (!this.rebindListenerActive) return;
    this.rebindListenerActive = false;
    activeRebindListeners = Math.max(0, activeRebindListeners - 1);
    window.removeEventListener("message", this.onPortRebind);
  }

  private detachCrashListener(): void {
    if (this.unsubCrash === null) return;
    const unsub = this.unsubCrash;
    this.unsubCrash = null;
    unsub();
  }

  /** Connects via Electron preload's `window.ttdDesktop.requestSimPort(nonce)` handshake. */
  static async connect(options?: ElectronClientOptions): Promise<ElectronGameClient> {
    activeConnectInFlight += 1;
    let crashDuringConnect: SimCrashInfo | null = null;
    const bridge = typeof window !== "undefined" ? (window.ttdDesktop ?? null) : null;
    const unsubGapCrash = subscribeSimCrashed(bridge, (info) => {
      if (crashDuringConnect === null) crashDuringConnect = info;
    });
    try {
      let port = await acquireElectronSimPort(
        options?.handshakeTimeoutMs ?? DEFAULT_HANDSHAKE_TIMEOUT_MS,
        options?.signal,
      );
      const matchedSeq = handshakeNonceSeq.get(port) ?? 0;
      handshakeNonceSeq.delete(port);
      const matchedArrivalSeq = handshakeArrivalSeq.get(port) ?? 0;
      handshakeArrivalSeq.delete(port);
      let meta = handshakeReconnectMeta.get(port);
      if (meta !== undefined) handshakeReconnectMeta.delete(port);
      if (options?.signal?.aborted) {
        claimedHandshakePorts.add(port);
        closePortQuietly(port);
        throw new DOMException("Electron sim port handshake aborted", "AbortError");
      }
      if (matchedSeq > 0 && matchedSeq < latestIssuedNonceSeq) {
        claimedHandshakePorts.add(port);
        closePortQuietly(port);
        throw new DOMException("Superseded Electron sim port handshake", "AbortError");
      }
      if (crashDuringConnect !== null) {
        claimedHandshakePorts.add(port);
        closePortQuietly(port);
        throw new Error(`Simulation crashed during startup: ${(crashDuringConnect as SimCrashInfo).error}`);
      }
      if (pendingConnectRestartPort !== null) {
        const buffered = pendingConnectRestartPort;
        pendingConnectRestartPort = null;
        if (buffered.arrivalSeq > matchedArrivalSeq) {
          claimedHandshakePorts.add(port);
          closePortQuietly(port);
          port = buffered.port;
          meta = buffered.meta;
        } else {
          closePortQuietly(buffered.port);
        }
      }
      return new ElectronGameClient(
        port,
        options?.requestTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS,
        true,
        options?.onReconnect,
        options?.onSimCrashed,
        meta,
      );
    } finally {
      unsubGapCrash?.();
      activeConnectInFlight = Math.max(0, activeConnectInFlight - 1);
      if (activeConnectInFlight === 0 && pendingConnectRestartPort !== null) {
        closePortQuietly(pendingConnectRestartPort.port);
        pendingConnectRestartPort = null;
      }
    }
  }

  /** Wraps an already-acquired `MessagePort` (useful for unit tests and custom hosts). */
  static fromPort(port: MessagePort, options?: Pick<ElectronClientOptions, "requestTimeoutMs">): ElectronGameClient {
    return new ElectronGameClient(port, options?.requestTimeoutMs ?? DEFAULT_RPC_TIMEOUT_MS, false);
  }

  /** Registers or clears a callback invoked after a post-crash `MessagePort` rebind. */
  setOnReconnect(cb: ((info?: SimReconnectInfo) => void) | null): void {
    this.onReconnect = cb;
    if (cb !== null && this.pendingInitialReconnectMeta !== null && !this.clientDisposed) {
      const meta = this.pendingInitialReconnectMeta;
      this.pendingInitialReconnectMeta = null;
      cb(meta);
    }
  }

  /** Registers or clears a callback invoked when Electron main reports an unrecoverable sim crash. */
  setOnSimCrashed(cb: ((info: SimCrashInfo) => void) | null): void {
    this.onSimCrashed = cb;
    if (cb !== null && this.pendingCrashInfo !== null) {
      const info = this.pendingCrashInfo;
      this.pendingCrashInfo = null;
      cb(info);
    }
  }

  get isDisposed(): boolean {
    return this.clientDisposed || this.rpc.isDisposed;
  }

  post(cmd: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    if (this.clientDisposed) {
      return Promise.resolve({ ok: false, error: { code: "transport_closed", message: "simulation client is disposed" } });
    }
    return this.rpc.post(cmd, options);
  }

  step(options?: StepOptions): Promise<StepReply> {
    if (this.clientDisposed) {
      return Promise.resolve({ ok: false, error: { code: "transport_closed", message: "simulation client is disposed" } });
    }
    return this.rpc.step(options);
  }

  cancel(targetReqId?: number): Promise<CancelReplyPayload> {
    if (this.clientDisposed) return Promise.resolve({ ok: true, cancelled: false, completedSteps: 0, elapsedMs: 0 });
    return this.rpc.cancel(targetReqId);
  }

  dispose(): Promise<void> {
    if (this.disposePromise !== null) return this.disposePromise;
    this.clientDisposed = true;
    this.pendingInitialReconnectMeta = null;
    this.pendingCrashInfo = null;
    this.onReconnect = null;
    this.onSimCrashed = null;
    this.detachRebindListener();
    this.detachCrashListener();
    const rpcToDispose = this.rpc;
    const portToClose = this.currentPort;
    this.disposePromise = rpcToDispose.dispose().finally(() => closePortQuietly(portToClose));
    return this.disposePromise;
  }
}
