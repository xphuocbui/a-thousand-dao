/**
 * Wave 6A `T-133` + `RC-W6AR7-01..04` regression suite:
 * 1. Live `wasm_worker.ts` panic/trap poisoning & self-close without calling `host.free()`,
 *    strictly posting Frame 1 (`wasm_poisoned`) + Frame 2 (`worker-fault`) BEFORE any orphaned
 *    `activeRun` cancel frame (`RC-W6AR7-02`, `RC-W6AR7-04`).
 * 2. Macrotask-separated Frame 1 -> Frame 2 handling in `WasmWorkerGameClient` sealing BOTH
 *    `SessionMutationQueue.pump()` and `PortRpcSession.mutationPending`, plus `bootFailed` symmetry
 *    and in-flight reload exhaustion without banner clobber (`RC-W6AR7-01`, `RC-W6AR7-02`).
 * 3. Live React `useWorldSession` + `TitleNewGameModal` fatal exhaustion mid-game (`advanceSeason`)
 *    reopening Title Screen with `btn-title-boot-retry` (no 30s spinner) and recovering on Retry (`RC-W6AR7-01`).
 * 4. Electron `sim-process.js` per-port closure isolation + `detach-port` cancellation, `index.ts`
 *    `detachSimPort` atomic `clearPendingRestartDelivery()` (`RC-W6AR7-03`), and `ElectronGameClient`
 *    crash-gap / `buffered.meta` / idempotent `dispose()` races.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi, { createRequire } from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type { SimCrashInfo, SimReconnectInfo } from "../src/client/electron_client.js";
import type { SimPortWireRequest } from "../src/client/port_protocol.js";
import type { SimWorkerLike } from "../src/client/wasm_worker_client.js";
import type { WasmWorkerRespawnInfo } from "../src/client/worker_respawn.js";
import type { MountedTree } from "./helpers/fake_dom.js";

const CLIENT_STUB = `
  export const detectClientTransport = () => "wasm-worker";
  export const createGameClient = async () => globalThis.__t133Connect();
`;

const WASM_PKG_STUB = `
  export default async function initWasm() {
    return { memory: new WebAssembly.Memory({ initial: 1 }) };
  }
  export class WasmSimHost {
    constructor(seed) {
      this._impl = globalThis.__t133MakeWasmSim(seed);
    }
    post(bytes) { return this._impl.post(bytes); }
    handle_bytes(bytes) { return this._impl.handle_bytes ? this._impl.handle_bytes(bytes) : this._impl.post(bytes); }
    view_bytes(bytes) { return this._impl.view_bytes ? this._impl.view_bytes(bytes) : this._impl.post(bytes); }
    last_reply_was_error() { return this._impl.last_reply_was_error ? this._impl.last_reply_was_error() : false; }
    current_season() { return this._impl.current_season ? this._impl.current_season() : 1; }
    step() { return this._impl.step(); }
    free() { this._impl.free?.(); }
  }
`;

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.endsWith("sim_wasm.js")) {
      return { url: "file:///virtual/sim_wasm.js", shortCircuit: true };
    }
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const file of [`${base}.ts`, `${base}.tsx`]) {
        if (fs.existsSync(file)) return nextResolve(pathToFileURL(file).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url === "file:///virtual/sim_wasm.js") {
      return { format: "module", source: WASM_PKG_STUB, shortCircuit: true };
    }
    if (url.endsWith("/client/create_client.ts")) {
      return { format: "module", source: CLIENT_STUB, shortCircuit: true };
    }
    const usesGlob = url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts");
    if (!url.startsWith("file:") || !(url.endsWith(".tsx") || usesGlob)) return nextLoad(url, context);
    const raw = fs
      .readFileSync(fileURLToPath(url), "utf8")
      .replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
    const out = ts.transpileModule(raw, {
      fileName: fileURLToPath(url),
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: out.outputText, shortCircuit: true };
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const V2_ROOT = path.resolve(HERE, "../../..");
const DESKTOP_MAIN = path.join(V2_ROOT, "apps/desktop/src/main");
const require = createRequire(import.meta.url);

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();

const { createElement } = await import("react");
const { ElectronGameClient, SIM_PORT_CHANNEL } = await import("../src/client/electron_client.js");
const { clearViewCache } = await import("../src/client/use_view.js");
const { WasmWorkerGameClient } = await import("../src/client/wasm_worker_client.js");
const {
  DEFAULT_MAX_WORKER_RESPAWNS,
  WorkerRespawnBudget,
  attachWasmRespawnHandlers,
  isPoisonedReplyFrame,
  isWorkerFaultFrame,
} = await import("../src/client/worker_respawn.js");
const runtime = await import("../src/ui/components/window_runtime.js");
const { SessionMutationQueue } = await import("../src/ui/hud/session_mutation_queue.js");
const { SimSessionContext, useWorldSession } = await import("../src/ui/hud/use_world_session.js");
const { default: TitleNewGameModal } = await import("../src/ui/overlays/TitleNewGameModal.js");
const {
  SHARED_CORE_DATA_FILES,
  makeWireEnvelope,
  publishSharedClient,
  resetSharedSessionCachesIfOwner,
} = await import("../src/ui/shell/shared_session.js");

const enc = new TextEncoder();
const FRONTEND = {
  outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false,
  observer_last_run_speed: "1x", observer_drawer_open: false,
  observer_auto_pause: { preset: "balanced", spoiler_safe_duels: true },
  map_traveler_filter: { mortal: "off", observer: "off" }, observer_map_lens: "sect_realms",
  outliner_pins_structured: [], focus_baselines_structured: [], first_steps_dismissed: false, first_steps_done: [],
};

class MockSimWorker implements SimWorkerLike {
  readonly id: number;
  readonly sent: unknown[] = [];
  terminated = false;
  private readonly listeners = {
    message: new Set<(ev: MessageEvent<unknown>) => void>(),
    error: new Set<(ev: ErrorEvent) => void>(),
    messageerror: new Set<(ev: MessageEvent<unknown>) => void>(),
  };
  onPost?: (msg: unknown) => void;

  constructor(id: number) {
    this.id = id;
  }

  postMessage(message: unknown): void {
    this.sent.push(message);
    this.onPost?.(message);
  }

  emitMessage(data: unknown): void {
    const ev = { data } as MessageEvent<unknown>;
    for (const fn of [...this.listeners.message]) fn(ev);
  }

  emitError(message: string): void {
    const ev = { message } as ErrorEvent;
    for (const fn of [...this.listeners.error]) fn(ev);
  }

  addEventListener(type: "message" | "error" | "messageerror", listener: (ev: never) => void): void {
    this.listeners[type].add(listener as never);
  }

  removeEventListener(type: "message" | "error" | "messageerror", listener: (ev: never) => void): void {
    this.listeners[type].delete(listener as never);
  }

  terminate(): void {
    this.terminated = true;
  }
}

function makeElectronWindowBus() {
  const msgListeners = new Set<(ev: { source: unknown; origin: string; data: unknown; ports: MessagePort[] }) => void>();
  let crashListener: ((info: SimCrashInfo) => void) | null = null;
  let crashSubCount = 0;
  let crashUnsubCount = 0;
  const requestedNonces: string[] = [];

  const mockWin = {
    location: { origin: "http://localhost:5173", protocol: "http:" },
    addEventListener(type: string, fn: (ev: { source: unknown; origin: string; data: unknown; ports: MessagePort[] }) => void) {
      if (type === "message") msgListeners.add(fn);
    },
    removeEventListener(type: string, fn: (ev: { source: unknown; origin: string; data: unknown; ports: MessagePort[] }) => void) {
      if (type === "message") msgListeners.delete(fn);
    },
    ttdDesktop: {
      isDesktop: true,
      async requestSimPort(nonce?: string) {
        if (typeof nonce === "string") requestedNonces.push(nonce);
        return true;
      },
      onSimCrashed(cb: (info: SimCrashInfo) => void) {
        crashSubCount += 1;
        crashListener = cb;
        return () => {
          crashUnsubCount += 1;
          if (crashListener === cb) crashListener = null;
        };
      },
    },
  };

  return {
    mockWin,
    requestedNonces,
    getCrashSubCount: () => crashSubCount,
    getCrashUnsubCount: () => crashUnsubCount,
    hasActiveCrashListener: () => crashListener !== null,
    dispatchPort(port: MessagePort, data: Record<string, unknown>) {
      const ev = {
        source: mockWin,
        origin: "http://localhost:5173",
        data: { type: SIM_PORT_CHANNEL, ...data },
        ports: [port],
      };
      for (const fn of [...msgListeners]) fn(ev);
    },
    emitCrash(info: SimCrashInfo) {
      crashListener?.(info);
    },
  };
}

function createTrackedPortPair(): {
  readonly clientPort: MessagePort;
  readonly hostPort: MessagePort;
  readonly isClosed: () => boolean;
} {
  const ch = new MessageChannel();
  let closed = false;
  const origClose = ch.port1.close.bind(ch.port1);
  ch.port1.close = () => {
    closed = true;
    origClose();
    ch.port2.close();
  };
  ch.port2.start();
  ch.port2.addEventListener("message", (ev: MessageEvent<unknown>) => {
    const data = ev.data as { op?: string; reqId?: number } | null;
    if (data?.op === "dispose") {
      ch.port2.postMessage({ op: "dispose", reqId: data.reqId, ok: true });
    }
  });
  return { clientPort: ch.port1, hostPort: ch.port2, isClosed: () => closed };
}

const mountedTrees: MountedTree[] = [];
const fakeDomWindow = (globalThis as { window?: unknown }).window;

afterEach(async () => {
  for (const tree of mountedTrees.splice(0)) tree.unmount();
  await settle(15);
  clearViewCache();
  runtime.resetWindowRuntimeState();
  (globalThis as { window?: unknown }).window = fakeDomWindow;
  delete (globalThis as Record<string, unknown>)["__t133Connect"];
  delete (globalThis as Record<string, unknown>)["__t133MakeWasmSim"];
});

describe("T-133 — WASM panic/trap poisoning & bounded automatic worker respawn", () => {
  it("live wasm_worker.ts poisons without calling host.free(), emits Frame 1 + Frame 2 BEFORE orphaned step cancel, and self-closes", async () => {
    const posted: Array<Record<string, unknown>> = [];
    let workerMsgListener: ((ev: MessageEvent<unknown>) => void) | null = null;
    let workerClosed = false;
    let hostFreed = false;
    let postCallCount = 0;

    const g = globalThis as Record<string, unknown>;
    const origPostMessage = g["postMessage"];
    const origAddEventListener = g["addEventListener"];
    const origClose = g["close"];

    g["__t133MakeWasmSim"] = () => ({
      step() {
        return enc.encode(JSON.stringify({ kind: "hud_summary", season: 1, state_hash: "1", rng_state: "1" }));
      },
      post() {
        postCallCount += 1;
        throw new WebAssembly.RuntimeError("unreachable");
      },
      free() {
        hostFreed = true;
      },
    });
    g["postMessage"] = (msg: Record<string, unknown>) => {
      posted.push(msg);
    };
    g["addEventListener"] = (type: string, fn: (ev: MessageEvent<unknown>) => void) => {
      if (type === "message") workerMsgListener = fn;
    };
    g["close"] = () => {
      workerClosed = true;
    };

    try {
      await import("../src/client/wasm_worker.js");
      assert.ok(workerMsgListener !== null, "wasm_worker.ts must attach message listener");
      const dispatch = workerMsgListener as (ev: MessageEvent<unknown>) => void;

      // 1. Start a 10-step `activeRun` (reqId=10) so `activeRun` is live while a concurrent `ping` traps!
      dispatch({ data: { op: "step", reqId: 10, steps: 10 } } as MessageEvent<unknown>);
      await new Promise((r) => setTimeout(r, 15));

      // 2. Dispatch concurrent read-only `ping` (reqId=11) that traps inside WasmSimHost.post().
      const trapBytes = enc.encode(JSON.stringify({ kind: "command", command: { kind: "ping", nonce: "boom" }, locale: "en" }));
      dispatch({ data: { op: "post", reqId: 11, bytes: trapBytes, commandKind: "ping" } } as MessageEvent<unknown>);
      await new Promise((r) => setTimeout(r, 15));

      assert.equal(workerClosed, true, "wasm_worker.ts must self-close on WASM panic/trap");
      assert.equal(hostFreed, false, "wasm_worker.ts must NOT call host.free() on trapped WASM memory");

      // Exact frame order invariant (RC-W6AR7-02): Frame 1 (wasm_poisoned) -> Frame 2 (worker-fault) -> Frame 3 (orphaned step cancel).
      const postTrapFrames = posted.filter((f) => f["op"] !== "step-progress");
      assert.equal(postTrapFrames.length, 3, `expected [post:wasm_poisoned, worker-fault, step:cancelled], got ${JSON.stringify(postTrapFrames)}`);
      assert.equal(postTrapFrames[0]?.["op"], "post");
      assert.equal(postTrapFrames[0]?.["reqId"], 11);
      assert.equal(isPoisonedReplyFrame(postTrapFrames[0])?.message, "unreachable");
      assert.equal(postTrapFrames[1]?.["op"], "worker-fault");
      assert.equal(isWorkerFaultFrame(postTrapFrames[1])?.message, "unreachable");
      assert.equal(postTrapFrames[2]?.["op"], "step");
      assert.equal(postTrapFrames[2]?.["reqId"], 10);
      assert.equal(((postTrapFrames[2]?.["reply"] as Record<string, unknown>)?.["error"] as Record<string, unknown>)?.["code"], "cancelled");

      // 3. Subsequent message arriving before thread teardown MUST NOT touch WASM again.
      const beforePostCalls = postCallCount;
      dispatch({ data: { op: "post", reqId: 12, bytes: trapBytes, commandKind: "ping" } } as MessageEvent<unknown>);
      assert.equal(postCallCount, beforePostCalls, "poisoned worker must refuse post-trap calls without re-entering WASM");
      assert.equal(isPoisonedReplyFrame(posted[posted.length - 1])?.message, "unreachable");
    } finally {
      if (origPostMessage === undefined) delete g["postMessage"]; else g["postMessage"] = origPostMessage;
      if (origAddEventListener === undefined) delete g["addEventListener"]; else g["addEventListener"] = origAddEventListener;
      if (origClose === undefined) delete g["close"]; else g["close"] = origClose;
    }
  });

  it("WorkerRespawnBudget enforces rolling-window cap and recovers after window expiry", () => {
    let clock = 1_000;
    const budget = new WorkerRespawnBudget({ maxRespawns: 2, windowMs: 10_000, now: () => clock });
    assert.deepEqual(budget.tryConsume(), { allowed: true, attempt: 1, maxRespawns: 2 });
    clock += 1_000;
    assert.deepEqual(budget.tryConsume(), { allowed: true, attempt: 2, maxRespawns: 2 });
    clock += 1_000;
    assert.deepEqual(budget.tryConsume(), { allowed: false, attempt: 2, maxRespawns: 2 });
    clock += 10_500;
    assert.equal(budget.recentCount, 0);
    assert.deepEqual(budget.tryConsume(), { allowed: true, attempt: 1, maxRespawns: 2 });
  });

  it("RC-W6AR7-02: macrotask-separated Frame 1 -> Frame 2 seals BOTH SessionMutationQueue and PortRpcSession.mutationPending with 1 respawn", async () => {
    // Part A: SessionMutationQueue — Mutation #2 MUST NOT start or post onto dead worker #0.
    {
      const workers: MockSimWorker[] = [];
      const queue = new SessionMutationQueue();
      const respawns: WasmWorkerRespawnInfo[] = [];
      const client = new WasmWorkerGameClient({
        maxRespawns: 2,
        workerFactory: () => {
          const w = new MockSimWorker(workers.length + 1);
          w.onPost = (msg) => {
            const req = msg as SimPortWireRequest;
            if (req.op === "dispose") w.emitMessage({ op: "dispose", reqId: req.reqId, ok: true });
          };
          workers.push(w);
          return w;
        },
      });
      client.setOnRespawn((info) => {
        respawns.push(info);
        queue.pause();
        queue.clear("wasm simulation worker respawned");
      });

      try {
        let mut2Started = false;
        const m1 = queue.enqueue(() =>
          client.post(makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en")),
        );
        const m2 = queue.enqueue(() => {
          mut2Started = true;
          return client.post(makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en"));
        });
        const req1 = workers[0]!.sent.find((m) => (m as { op?: string }).op === "post") as { reqId: number };

        // Emit Frame 1 now, and Frame 2 in a SEPARATE macrotask!
        workers[0]!.emitMessage({
          op: "post",
          reqId: req1.reqId,
          reply: { ok: false, error: { code: "sim_fault", domainCode: "wasm_poisoned", message: "RuntimeError: unreachable" } },
        });
        setTimeout(() => {
          workers[0]!.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "RuntimeError: unreachable" });
        }, 0);

        const [r1, r2] = await Promise.allSettled([m1, m2]);
        await new Promise((r) => setTimeout(r, 20));

        assert.equal(r1.status, "fulfilled");
        if (r1.status === "fulfilled") {
          assert.equal(r1.value.ok, false);
          if (!r1.value.ok) assert.equal((r1.value.error as { domainCode?: string }).domainCode, "wasm_poisoned");
        }
        assert.equal(r2.status, "rejected", "queued Mutation #2 must be cancelled by synchronous Frame-1 respawn");
        assert.equal(mut2Started, false, "Mutation #2 must NEVER start in the macrotask gap");
        assert.equal(workers[0]!.sent.filter((m) => (m as { op?: string }).op === "post").length, 1, "dead worker #0 must receive strictly 1 post");
        assert.equal(workers[0]!.terminated, true);
        assert.equal(client.respawnCount, 1, "Frame 2 after Frame 1 must deduplicate (strictly 1 respawn)");
        assert.equal(respawns.length, 1);
      } finally {
        await client.dispose();
      }
    }

    // Part B: Direct PortRpcSession.mutationPending barrier — back-to-back client.post(mut1), client.post(mut2).
    {
      const workers: MockSimWorker[] = [];
      const client = new WasmWorkerGameClient({
        maxRespawns: 2,
        workerFactory: () => {
          const w = new MockSimWorker(workers.length + 1);
          w.onPost = (msg) => {
            const req = msg as SimPortWireRequest;
            if (req.op === "dispose") w.emitMessage({ op: "dispose", reqId: req.reqId, ok: true });
          };
          workers.push(w);
          return w;
        },
      });
      try {
        const p1 = client.post(makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en"));
        const p2 = client.post(makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en"));
        const req1 = workers[0]!.sent.find((m) => (m as { op?: string }).op === "post") as { reqId: number };

        workers[0]!.emitMessage({
          op: "post",
          reqId: req1.reqId,
          reply: { ok: false, error: { code: "sim_fault", domainCode: "wasm_poisoned", message: "trap1" } },
        });
        setTimeout(() => {
          workers[0]!.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "trap1" });
        }, 0);

        const [res1, res2] = await Promise.all([p1, p2]);
        await new Promise((r) => setTimeout(r, 20));
        assert.equal(res1.ok, false);
        assert.equal(res2.ok, false);
        if (!res2.ok) assert.equal(res2.error.code, "transport_closed");
        assert.equal(workers[0]!.sent.filter((m) => (m as { op?: string }).op === "post").length, 1, "PortRpcSession must never dispatch mut2 onto dead worker #0");
        assert.equal(client.respawnCount, 1);
      } finally {
        await client.dispose();
      }
    }
  });

  it("WasmWorkerGameClient respawns up to maxRespawns, preserves rawBytes, and faults cleanly when exhausted", async () => {
    const workers: MockSimWorker[] = [];
    const respawns: WasmWorkerRespawnInfo[] = [];
    const faults: string[] = [];

    const client = new WasmWorkerGameClient({
      seed: "777",
      maxRespawns: 2,
      workerFactory: () => {
        const w = new MockSimWorker(workers.length + 1);
        w.onPost = (msg) => {
          const req = msg as SimPortWireRequest;
          if (req.op === "dispose") {
            w.emitMessage({ op: "dispose", reqId: req.reqId, ok: true });
          } else if (req.op === "post") {
            assert.equal(req.rawBytes, true, "T-147 rawBytes must stay active across respawns");
            if (req.commandKind === "ping") {
              w.emitMessage({
                op: "post",
                reqId: req.reqId,
                replyBytes: enc.encode(JSON.stringify({ kind: "pong", state_hash: String(w.id), protocol: "v2", nonce: null })),
                revision: w.id,
                isError: false,
              });
            }
          }
        };
        workers.push(w);
        return w;
      },
      onRespawn: (info) => respawns.push(info),
      onFault: (msg) => faults.push(msg),
    });

    try {
      const panicReq = client.post(
        makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en"),
      );
      const sentReq = workers[0]!.sent.find((m) => (m as { op?: string }).op === "post") as { reqId: number };
      workers[0]!.emitMessage({
        op: "post",
        reqId: sentReq.reqId,
        reply: { ok: false, error: { code: "sim_fault", domainCode: "wasm_poisoned", message: "RuntimeError: unreachable" } },
      });
      workers[0]!.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "RuntimeError: unreachable" });

      assert.equal((await panicReq).ok, false);
      assert.equal(workers[0]!.terminated, true);
      assert.equal(workers.length, 2);
      assert.equal(client.respawnCount, 1);
      assert.equal(respawns.length, 1);

      // Late error from dead worker #0 must be ignored.
      workers[0]!.emitError("late error from dead worker");
      assert.equal(workers.length, 2);

      // Replacement worker #1 serves requests over rawBytes.
      const ping2 = await client.post(makeWireEnvelope({ kind: "command", command: { kind: "ping", nonce: "ok2" }, locale: "en" }, "en"));
      assert.equal(ping2.ok, true);
      if (ping2.ok) assert.equal(ping2.simHash, "2");

      // Crash #2 -> respawn #2; Crash #3 -> permanently faulted.
      workers[1]!.emitError("worker #2 crash");
      assert.equal(client.respawnCount, 2);
      assert.equal(faults.length, 0);
      workers[2]!.emitError("worker #3 crash");
      assert.equal(client.isDisposed, true);
      assert.deepEqual(faults, ["worker #3 crash"]);
    } finally {
      await client.dispose();
    }
  });

  it("RC-W6AR7-01 & RC-W6AR7-02: in-flight reload exhaustion preserves fatal banner/queue state & HTTP 503 reload failure latches bootFailed", async () => {
    const prevFetch = globalThis.fetch;

    // Case A: Crash #2 fires WHILE onRespawn's `load_game_data_files` is in flight on worker #2.
    {
      globalThis.fetch = async () => new Response("{}", { status: 200 });
      const workers: MockSimWorker[] = [];
      let triggeredReloadCrash = false;
      const client = new WasmWorkerGameClient({
        maxRespawns: 1,
        workerFactory: () => {
          const w = new MockSimWorker(workers.length + 1);
          w.onPost = (msg) => {
            const req = msg as SimPortWireRequest;
            if (req.op === "dispose") {
              w.emitMessage({ op: "dispose", reqId: req.reqId, ok: true });
            } else if (req.op === "post" && req.commandKind === "load_game_data_files" && !triggeredReloadCrash) {
              triggeredReloadCrash = true;
              // Exhaust budget mid-reload!
              w.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "trap2_during_reload" });
            }
          };
          workers.push(w);
          return w;
        },
      });
      publishSharedClient(client);

      let reconnectGen = 0;
      let reconnecting = false;
      let bootFailed = false;
      let clearClientCalls = 0;
      let drainCalls = 0;
      let lastError: string | null = null;
      let lastStatus = "";
      const queue = new SessionMutationQueue();

      attachWasmRespawnHandlers(client, {
        isCancelled: () => false,
        mutationQueue: queue,
        getReconnectGen: () => reconnectGen,
        bumpReconnectGen: () => ++reconnectGen,
        setReconnecting: (v) => { reconnecting = v; },
        resetWorldCaches: () => { lastError = null; },
        bumpRevision: () => {},
        setStatusMessage: (m) => { lastStatus = m; },
        setErrorMessage: (m) => { lastError = m; },
        drainQueuedMutations: () => { drainCalls += 1; },
        setBootFailed: (v) => { bootFailed = v; },
        clearClient: () => { clearClientCalls += 1; resetSharedSessionCachesIfOwner(client); },
        getLocale: () => "en",
      });

      try {
        assert.equal(DEFAULT_MAX_WORKER_RESPAWNS, 3);
        workers[0]!.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "trap1" });
        await new Promise((r) => setTimeout(r, 120));

        assert.equal(triggeredReloadCrash, true);
        assert.equal(bootFailed, true, "exhaustion must latch bootFailed=true");
        assert.equal(reconnecting, false);
        assert.equal(clearClientCalls, 1, "fatal onFault must detach client");
        assert.equal(drainCalls, 0, "stale onRespawn.finally() must NOT drain onto dead client");
        assert.equal(queue.isPaused, false, "fatal onFault must leave queue unpaused for subsequent retryBoot");
        assert.match(lastError ?? "", /Simulation worker crashed \(trap2_during_reload\)/, "onRespawn.catch() must NOT clobber fatal banner");
        assert.equal(lastStatus, "Simulation crashed", "onRespawn.catch() must NOT clobber fatal status");
      } finally {
        resetSharedSessionCachesIfOwner(client);
        await client.dispose();
        globalThis.fetch = prevFetch;
      }
    }

    // Case B: Non-crash HTTP 503 during respawn reload sets bootFailed=true; clean respawn clears bootFailed=false.
    {
      let failFetch = true;
      globalThis.fetch = async () => new Response("{}", { status: failFetch ? 503 : 200 });
      const workers: MockSimWorker[] = [];
      const client = new WasmWorkerGameClient({
        maxRespawns: 3,
        workerFactory: () => {
          const w = new MockSimWorker(workers.length + 1);
          w.onPost = (msg) => {
            const req = msg as SimPortWireRequest;
            if (req.op === "dispose") {
              w.emitMessage({ op: "dispose", reqId: req.reqId, ok: true });
            } else if (req.op === "post") {
              const payload =
                req.commandKind === "load_game_data_files"
                  ? { kind: "action_ack", action: "load_game_data_files", message: "ok", state_hash: "1", audio_cues: [] }
                  : { kind: "world_summary", data_loaded: true, active_json_count: SHARED_CORE_DATA_FILES.length };
              w.emitMessage({ op: "post", reqId: req.reqId, replyBytes: enc.encode(JSON.stringify(payload)), revision: 1, isError: false });
            }
          };
          workers.push(w);
          return w;
        },
      });
      publishSharedClient(client);

      let reconnectGen = 0;
      let bootFailed = false;
      const queue = new SessionMutationQueue();
      attachWasmRespawnHandlers(client, {
        isCancelled: () => false,
        mutationQueue: queue,
        getReconnectGen: () => reconnectGen,
        bumpReconnectGen: () => ++reconnectGen,
        setReconnecting: () => {},
        resetWorldCaches: () => {},
        bumpRevision: () => {},
        setStatusMessage: () => {},
        setErrorMessage: () => {},
        drainQueuedMutations: () => {},
        setBootFailed: (v) => { bootFailed = v; },
        getLocale: () => "en",
      });

      try {
        workers[0]!.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "trap_503" });
        await new Promise((r) => setTimeout(r, 80));
        assert.equal(bootFailed, true, "HTTP 503 during respawn data reload must latch bootFailed=true");

        failFetch = false;
        workers[1]!.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "trap_ok" });
        await new Promise((r) => setTimeout(r, 100));
        assert.equal(bootFailed, false, "clean respawn data reload must clear bootFailed=false");
      } finally {
        resetSharedSessionCachesIfOwner(client);
        await client.dispose();
        globalThis.fetch = prevFetch;
      }
    }
  });

  it("RC-W6AR7-01: live useWorldSession + TitleNewGameModal fatal exhaustion during advanceSeason reopens Title with btn-title-boot-retry and recovers on Retry", async () => {
    const prevFetch = globalThis.fetch;
    globalThis.fetch = async () => new Response("{}", { status: 200 });

    let connectCalls = 0;
    const spawnedWorkers: MockSimWorker[] = [];
    const makeLiveWorker = (trapOnAdvance: boolean): MockSimWorker => {
      const w = new MockSimWorker(spawnedWorkers.length + 1);
      w.onPost = (msg) => {
        const req = msg as SimPortWireRequest;
        if (req.op === "dispose") {
          w.emitMessage({ op: "dispose", reqId: req.reqId, ok: true });
          return;
        }
        if (req.op !== "post") return;
        const parsed = JSON.parse(new TextDecoder().decode(req.bytes)) as { kind: string; view?: { kind: string }; command?: { kind: string } };
        if (parsed.kind === "command") {
          const ck = parsed.command?.kind;
          if (trapOnAdvance && (ck === "pass_season" || ck === "run_turn_verb")) {
            w.emitMessage({
              op: "post",
              reqId: req.reqId,
              reply: { ok: false, error: { code: "sim_fault", domainCode: "wasm_poisoned", message: "fatal_mid_turn_trap" } },
            });
            w.emitMessage({ op: "worker-fault", poisoned: true, code: "sim_fault", message: "fatal_mid_turn_trap" });
            return;
          }
          const reply =
            ck === "update_settings"
              ? { kind: "settings", locale: "en" }
              : { kind: "action_ack", action: ck ?? "cmd", message: "ok", state_hash: "1", audio_cues: [] };
          w.emitMessage({ op: "post", reqId: req.reqId, replyBytes: enc.encode(JSON.stringify(reply)), revision: 1, isError: false });
          return;
        }
        const vk = parsed.view?.kind;
        if (vk === "world_summary") {
          w.emitMessage({
            op: "post",
            reqId: req.reqId,
            replyBytes: enc.encode(
              JSON.stringify({
                kind: "world_summary", year: 200, season: 1, living_count: 5000, dead_count: 0, total_people: 5000,
                item_count: 10, sect_count: 5, province_count: 10, place_count: 10, tie_count: 10, event_count: 1,
                player_id: "p1", player_balance: 100, money_ledger_gap: 0, sim_hash: "123", frontend: FRONTEND,
                data_loaded: true, active_json_count: SHARED_CORE_DATA_FILES.length,
                player_at_war: false, in_calamity: false, observer_mode: false, playthrough_status: "active",
                retreat_wake_on_event: true, retreat_wake_on_season_cap: true, retreat_max_seasons: 20,
              }),
            ),
            revision: 1,
            isError: false,
          });
        } else if (vk === "settings") {
          w.emitMessage({ op: "post", reqId: req.reqId, replyBytes: enc.encode(JSON.stringify({ kind: "settings", locale: "en" })), revision: 1, isError: false });
        } else if (vk === "player_hud_summary") {
          w.emitMessage({
            op: "post",
            reqId: req.reqId,
            replyBytes: enc.encode(
              JSON.stringify({
                kind: "player_hud_summary", person_id: "p1", name: "Tester", nickname: "", alive: true, age: 20,
                lifespan_max: 100, realm_index: 0, realm_name: "Qi", stage: 1, level: 1, tu_vi: 10, tu_vi_req: 100,
                tu_vi_rate_season: 5, dan_doc: 0, tam_ma: 0, hp_ratio: 1, hp_cur: 100, hp_max: 100, balance_lt: 100,
                combat_rating: 10, sect_id: null, sect_name: null, sect_rank: null, sect_contribution: 0,
                location_id: "l1", location_name: "Valley", sex: "m", portrait_path: "", can_breakthrough: false,
                unspent_dao_points: 0, free_respec_tokens: 0,
              }),
            ),
            revision: 1,
            isError: false,
          });
        } else if (vk === "map_snapshot") {
          w.emitMessage({
            op: "post",
            reqId: req.reqId,
            replyBytes: enc.encode(
              JSON.stringify({
                kind: "map_snapshot", year: 200, season: 1, lens: "sect_realms", provinces: [], places: [],
                travelers: [], player_tile: null, abode_tile: null, outliner_items: [], sect_labels: [], region_labels: [],
              }),
            ),
            revision: 1,
            isError: false,
          });
        } else if (vk === "title_state") {
          w.emitMessage({
            op: "post",
            reqId: req.reqId,
            replyBytes: enc.encode(
              JSON.stringify({
                kind: "title_state",
                has_active_world: true,
                current_seed: "1",
                origins: [],
                roots: [],
                storyteller_presets: [],
                storyteller_preset: "standard",
                year: 200,
                season: 1,
                living_count: 5000,
              }),
            ),
            revision: 1,
            isError: false,
          });
        } else {
          w.emitMessage({ op: "post", reqId: req.reqId, replyBytes: enc.encode(JSON.stringify({ kind: vk ?? "save_slots", active_seed: "1", slots: [] })), revision: 1, isError: false });
        }
      };
      spawnedWorkers.push(w);
      return w;
    };

    (globalThis as Record<string, unknown>)["__t133Connect"] = async () => {
      connectCalls += 1;
      const trap = connectCalls === 1;
      return new WasmWorkerGameClient({
        maxRespawns: 0,
        workerFactory: () => makeLiveWorker(trap),
      });
    };

    let latestSession: ReturnType<typeof useWorldSession> | null = null;
    const HostApp = () => {
      const s = useWorldSession();
      latestSession = s;
      const titleEntry = s.activeOverlays.find((o) => o.id === "title_new_game");
      return createElement(
        SimSessionContext.Provider,
        { value: s.contextValue },
        titleEntry !== undefined
          ? createElement(TitleNewGameModal, {
              subject: titleEntry.subject,
              onClose: () => s.closeOverlay("title_new_game"),
              payload: titleEntry.payload,
            })
          : null,
      );
    };

    try {
      const tree = await mountTree(createElement(HostApp));
      mountedTrees.push(tree);
      await until(() => latestSession !== null && latestSession.summary !== null && latestSession.activeOverlays.length === 0, "live world settled with title closed");

      // Trigger fatal WASM trap mid-turn during advanceSeason()!
      const advRes = await latestSession!.advanceSeason();
      assert.equal(advRes, "stopped");

      await until(
        () => tree.find("btn-title-boot-retry") !== null,
        "Title Screen reopens with btn-title-boot-retry after fatal WASM exhaustion",
      );
      assert.equal(latestSession!.client, null, "fatal exhaustion must clear React client so TitleNewGameModal enters hostDown (no 30s spinner)");
      assert.match(latestSession!.errorMessage ?? "", /Simulation worker crashed \(fatal_mid_turn_trap\)/, "advanceSeason catch must NOT clobber fatal crash banner");
      assert.equal(tree.find("title-boot-notice") !== null, true);

      // Clicking Retry spawns a fresh WasmWorkerGameClient and recovers cleanly!
      tree.click("btn-title-boot-retry");
      await until(() => connectCalls === 2 && latestSession!.client !== null && !latestSession!.client.isDisposed, "retryBoot spawns fresh working client");
      assert.equal(latestSession!.errorMessage, null);
    } finally {
      globalThis.fetch = prevFetch;
    }
  });
});

describe("T-133 — Electron sim-process per-port closure isolation & detach-port cancellation", () => {
  it("ignores stale port messages/dispose after rebind and cancels active step run on detach-port", async () => {
    const simProcPath = path.join(DESKTOP_MAIN, "sim-process.js");
    const ctrlPath = path.join(DESKTOP_MAIN, "sim-control.js");
    const origParentPort = (process as { parentPort?: unknown }).parentPort;
    const origExists = fs.existsSync;
    const Module = require("node:module") as { _load: (...args: unknown[]) => unknown };
    const origLoad = Module._load;

    let stepCalls = 0;
    class StepMockSim {
      loadGameDataDir() { return Buffer.from(JSON.stringify({ ok: true })); }
      step() {
        stepCalls += 1;
        return Buffer.from(JSON.stringify({ kind: "hud_summary", year: 1200, season: stepCalls, state_hash: "h", rng_state: "r" }));
      }
      post() {
        return Buffer.from(JSON.stringify({ kind: "pong", state_hash: "42", rng_state: "1", protocol: "v2", nonce: null }));
      }
    }

    const parentHandlerBox: { fn: ((ev: { data: unknown; ports?: unknown[] }) => Promise<void> | void) | null } = { fn: null };
    const makePort = () => {
      let msgFn: ((ev: { data: unknown }) => void) | null = null;
      let offCount = 0;
      let closed = false;
      const posted: Array<Record<string, unknown>> = [];
      return {
        port: {
          on(ev: string, fn: (e: { data: unknown }) => void) { if (ev === "message") msgFn = fn; },
          off(ev: string, fn: (e: { data: unknown }) => void) { if (ev === "message" && msgFn === fn) { offCount += 1; } },
          start() {},
          close() { closed = true; },
          postMessage(m: Record<string, unknown>) { posted.push(m); },
        },
        fireRaw: (data: unknown) => msgFn?.({ data }),
        isClosed: () => closed,
        getOffCount: () => offCount,
        posted,
      };
    };

    fs.existsSync = ((p: fs.PathLike) => String(p).endsWith("napi-sim.node") || origExists.call(fs, p)) as typeof fs.existsSync;
    Module._load = function (request: unknown, parent: unknown, isMain: unknown) {
      if (String(request).endsWith("napi-sim.node")) return { SimAddon: StepMockSim };
      return origLoad.call(this, request, parent, isMain);
    };
    Object.defineProperty(process, "parentPort", {
      value: {
        on(ev: string, cb: (e: { data: unknown; ports?: unknown[] }) => void) { if (ev === "message") parentHandlerBox.fn = cb; },
        postMessage() {},
      },
      configurable: true,
      writable: true,
    });
    delete require.cache[simProcPath];
    delete require.cache[ctrlPath];

    try {
      require(simProcPath);
      const parentHandler = parentHandlerBox.fn;
      assert.ok(parentHandler !== null);
      const portA = makePort();
      const portB = makePort();

      await parentHandler({ data: { type: "init-port" }, ports: [portA.port] });
      await parentHandler({ data: { type: "init-port" }, ports: [portB.port] });
      assert.equal(portA.isClosed(), true, "rebind must close previous port A");
      assert.equal(portA.getOffCount(), 1, "rebind must detach port A message listener");
      assert.equal(portB.isClosed(), false);

      // Stale `dispose` and `post` fired on old portA closure MUST NOT close or cross-talk onto live portB.
      portA.fireRaw({ op: "dispose", reqId: 900 });
      portA.fireRaw({ op: "post", reqId: 901, cmd: { kind: "command", command: { kind: "ping", nonce: "stale" }, locale: "en" } });
      assert.equal(portB.isClosed(), false);
      assert.equal(portB.posted.length, 0);

      // Live portB still responds normally.
      portB.fireRaw({ op: "post", reqId: 1, cmd: { kind: "command", command: { kind: "ping", nonce: "live" }, locale: "en" } });
      assert.equal(portB.posted.length, 1);
      assert.equal((portB.posted[0]?.["reply"] as { ok?: boolean })?.ok, true);

      // Start 50-step run on portB -> detach-port cancels run & closes portB immediately.
      stepCalls = 0;
      portB.fireRaw({ op: "step", reqId: 2, steps: 50 });
      await parentHandler({ data: { type: "detach-port", reason: "render-process-gone" } });
      const stepsAfterDetach = stepCalls;
      assert.equal(portB.isClosed(), true);
      assert.equal(portB.getOffCount(), 1);
      await new Promise((r) => setTimeout(r, 40));
      assert.equal(stepCalls, stepsAfterDetach);

      // Verify RC-W6AR7-03: detachSimPort atomically clears pendingRestartDelivery BEFORE markPortUnbrokered.
      const indexSrc = fs.readFileSync(path.join(DESKTOP_MAIN, "index.ts"), "utf8");
      const detachStart = indexSrc.indexOf("function detachSimPort(");
      const detachEnd = indexSrc.indexOf("function cleanupTempUserData(", detachStart);
      assert.ok(detachStart > 0 && detachEnd > detachStart);
      const detachBody = indexSrc.slice(detachStart, detachEnd);
      const clearIdx = detachBody.indexOf("simBroker.clearPendingRestartDelivery()");
      const unbrokerIdx = detachBody.indexOf("simBroker.markPortUnbrokered()");
      assert.ok(clearIdx > 0 && unbrokerIdx > clearIdx, "detachSimPort must clear pendingRestartDelivery before markPortUnbrokered");
    } finally {
      fs.existsSync = origExists;
      Module._load = origLoad;
      if (origParentPort !== undefined) {
        Object.defineProperty(process, "parentPort", { value: origParentPort, configurable: true, writable: true });
      } else {
        delete (process as { parentPort?: unknown }).parentPort;
      }
      delete require.cache[simProcPath];
      delete require.cache[ctrlPath];
    }
  });
});

describe("T-133 — ElectronGameClient crash-gap, buffered.meta, and dispose races", () => {
  it("catches sim crash fired in the microtask gap right after acquireElectronSimPort resolves", async () => {
    const bus = makeElectronWindowBus();
    (globalThis as { window?: unknown }).window = bus.mockWin;
    const pair = createTrackedPortPair();

    const connectP = ElectronGameClient.connect({ handshakeTimeoutMs: 1_000 });
    await new Promise((r) => setTimeout(r, 5));
    const nonce = bus.requestedNonces[bus.requestedNonces.length - 1]!;

    bus.dispatchPort(pair.clientPort, { restarted: false, nonce });
    assert.equal(bus.hasActiveCrashListener(), true);
    bus.emitCrash({ code: 139, error: "crash in microtask gap" });

    await assert.rejects(connectP, /crash in microtask gap/);
    assert.equal(pair.isClosed(), true);
    assert.equal(bus.hasActiveCrashListener(), false);
  });

  it("delivers newer buffered.meta without letting a superseded connect() steal it", async () => {
    const bus = makeElectronWindowBus();
    (globalThis as { window?: unknown }).window = bus.mockWin;

    const pair1 = createTrackedPortPair();
    const pairRestart = createTrackedPortPair();
    const pair2 = createTrackedPortPair();

    const c1P = ElectronGameClient.connect({ handshakeTimeoutMs: 1_000 });
    await new Promise((r) => setTimeout(r, 5));
    const nonce1 = bus.requestedNonces[bus.requestedNonces.length - 1]!;
    bus.dispatchPort(pair1.clientPort, { restarted: false, nonce: nonce1 });

    const c2P = ElectronGameClient.connect({ handshakeTimeoutMs: 1_000 });
    const nonce2 = bus.requestedNonces[bus.requestedNonces.length - 1]!;
    bus.dispatchPort(pair2.clientPort, { restarted: false, nonce: nonce2 });
    bus.dispatchPort(pairRestart.clientPort, {
      restarted: true,
      worldRestored: false,
      restoreError: "buffered meta preserved",
      nonce: nonce2,
    });

    await assert.rejects(c1P, /Superseded/);
    assert.equal(pair1.isClosed(), true);

    const client2 = await c2P;
    const seen: Array<SimReconnectInfo | undefined> = [];
    client2.setOnReconnect((info) => seen.push(info));
    assert.equal(seen.length, 1);
    assert.equal(seen[0]?.restarted, true);
    assert.equal(seen[0]?.worldRestored, false);
    assert.equal(seen[0]?.restoreError, "buffered meta preserved");
    assert.equal(pair2.isClosed(), true);
    assert.equal(pairRestart.isClosed(), false);

    await client2.dispose();
  });

  it("dispose() is idempotent, clears pending crash/reconnect metadata, and never leaks crash subscriptions", async () => {
    const bus = makeElectronWindowBus();
    (globalThis as { window?: unknown }).window = bus.mockWin;
    const pair = createTrackedPortPair();

    const cP = ElectronGameClient.connect({ handshakeTimeoutMs: 1_000 });
    await new Promise((r) => setTimeout(r, 5));
    const nonce = bus.requestedNonces[bus.requestedNonces.length - 1]!;
    bus.dispatchPort(pair.clientPort, { restarted: true, worldRestored: true, nonce });
    const client = await cP;

    const p1 = client.dispose();
    const p2 = client.dispose();
    assert.equal(p1, p2);
    await p1;

    assert.equal(client.isDisposed, true);
    assert.equal(pair.isClosed(), true);
    assert.equal(bus.hasActiveCrashListener(), false);
    assert.equal(bus.getCrashUnsubCount(), bus.getCrashSubCount());

    let reconnectFired = 0;
    let crashFired = 0;
    client.setOnReconnect(() => { reconnectFired += 1; });
    client.setOnSimCrashed(() => { crashFired += 1; });
    assert.equal(reconnectFired, 0);
    assert.equal(crashFired, 0);

    const cancelRes = await client.cancel();
    assert.equal(cancelRes.cancelled, false);
    const postRes = await client.post(
      makeWireEnvelope({ kind: "view", view: { kind: "settings" }, locale: "en" }, "en"),
    );
    assert.equal(postRes.ok, false);
  });
});
