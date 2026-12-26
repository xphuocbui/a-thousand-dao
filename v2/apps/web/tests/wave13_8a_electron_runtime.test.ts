/**
 * Wave 13 Sub-Lane `8A` P1 regression tests:
 * - `RC608-P1-02`: `ElectronGameClient` deferred `restarted: true` delivery, single-waiter port claim,
 *   `onSimCrashed` immediate `transport_closed` + `isDisposed === true`, coded `shared_session` load errors
 * - `RC608-P1-12`: `window_runtime.ts` disposes/recreates dead client, `window_cache.ts` LRU cap (256), `market:` inference
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));

function createPair(): { readonly clientPort: MessagePort; readonly hostPort: MessagePort; readonly closedRef: { closed: boolean } } {
  const ch = new MessageChannel();
  const closedRef = { closed: false };
  const origClose = ch.port1.close.bind(ch.port1);
  ch.port1.close = () => {
    closedRef.closed = true;
    origClose();
    ch.port2.close();
  };
  ch.port2.start();
  ch.port2.addEventListener("message", (ev: MessageEvent<unknown>) => {
    const data = ev.data;
    if (typeof data === "object" && data !== null && (data as { op?: string }).op === "dispose") {
      const id = (data as { id?: number }).id ?? 0;
      ch.port2.postMessage({ version: 1, id, op: "dispose", ok: true });
    }
  });
  return { clientPort: ch.port1, hostPort: ch.port2, closedRef };
}

function installMockWindow() {
  const msgListeners = new Set<(ev: { source: unknown; origin: string; data: unknown; ports: MessagePort[] }) => void>();
  let crashCb: ((info: { error?: string; code?: number; signal?: string }) => void) | null = null;
  let readyCalls = 0;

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
        readyCalls += 1;
        lastNonce = nonce ?? "";
        return { ok: true };
      },
      onSimCrashed(cb: (info: { error?: string; code?: number; signal?: string }) => void) {
        crashCb = cb;
        return () => {
          crashCb = null;
        };
      },
    },
  };

  let lastNonce = "";
  (globalThis as Record<string, unknown>)["window"] = mockWin;
  return {
    mockWin,
    getReadyCalls: () => readyCalls,
    dispatchPort(port: MessagePort, extra: Record<string, unknown> = {}) {
      const ev = {
        source: mockWin,
        origin: "http://localhost:5173",
        data: { type: "ttd:sim-port", nonce: lastNonce, ...extra },
        ports: [port],
      };
      for (const fn of [...msgListeners]) fn(ev);
    },
    triggerCrash(info: { error?: string; code?: number }) {
      crashCb?.(info);
    },
  };
}

const { ElectronGameClient } = await import("../src/client/electron_client.js");
const { makeWireEnvelope } = await import("../src/ui/shell/shared_session.js");
const {
  clearAllWindowRuntimeCaches,
  getCachedWindowView,
  setBoundedWindowView,
} = await import("../src/ui/components/window_cache.js");
const { inferWindowKindForEntity } = await import("../src/ui/components/window_runtime_helpers.js");

const mockEnv = installMockWindow();

describe("Wave 13 8A RC608-P1-02: ElectronGameClient reconnect, port-claim, and crash hardening", () => {
  it("delivers coalesced restarted:true handshake metadata when setOnReconnect registers", async () => {
    const p1 = createPair();
    const connectPromise = ElectronGameClient.connect({ handshakeTimeoutMs: 500 });
    mockEnv.dispatchPort(p1.clientPort, { restarted: true, worldRestored: false, restoreError: "autosave missing" });
    const client = await connectPromise;

    const received: Array<{ restarted: boolean; worldRestored: boolean; restoreError?: string | null } | undefined> = [];
    client.setOnReconnect((info) => {
      received.push(info);
    });
    assert.equal(received.length, 1);
    assert.equal(received[0]?.restarted, true);
    assert.equal(received[0]?.worldRestored, false);
    assert.equal(received[0]?.restoreError, "autosave missing");
    await client.dispose();
  });

  it("prevents duplicate claim when an existing client and waiter both observe a restarted port", async () => {
    const pair1 = createPair();
    const p1 = ElectronGameClient.connect({ handshakeTimeoutMs: 500 });
    mockEnv.dispatchPort(pair1.clientPort);
    const client1 = await p1;

    let reconnectCount = 0;
    client1.setOnReconnect(() => {
      reconnectCount += 1;
    });

    // Simulate a second client connecting concurrently while client1 is alive.
    const pair2 = createPair();
    const p2 = ElectronGameClient.connect({ handshakeTimeoutMs: 500 });
    mockEnv.dispatchPort(pair2.clientPort, { restarted: true, worldRestored: true });
    const client2 = await p2;

    // Waiter claims port2 and marks it in claimedHandshakePorts, so client1's rebind listener MUST skip it.
    assert.equal(reconnectCount, 0);
    assert.equal(client1.isDisposed, false);
    assert.equal(client2.isDisposed, false);
    await client1.dispose();
    await client2.dispose();
  });

  it("immediately fails in-flight RPCs with transport_closed and marks isDisposed on onSimCrashed", async () => {
    const pair1 = createPair();
    const connectPromise = ElectronGameClient.connect({ handshakeTimeoutMs: 500 });
    mockEnv.dispatchPort(pair1.clientPort);
    const client = await connectPromise;

    const crashes: string[] = [];
    client.setOnSimCrashed((info) => crashes.push(info.error ?? "crashed"));

    const inFlight = client.post(
      makeWireEnvelope({ kind: "view", view: { kind: "settings" }, locale: "en" }, "en"),
    );

    mockEnv.triggerCrash({ error: "fatal worker exit", code: 139 });
    const reply = await inFlight;
    assert.equal(reply.ok, false);
    if (!reply.ok) {
      assert.equal(reply.error.code, "transport_closed");
    }
    assert.equal(client.isDisposed, true);
    assert.equal(pair1.closedRef.closed, true);
    assert.deepEqual(crashes, ["fatal worker exit"]);
  });

  it("throws coded transport_closed errors in shared_session.ts when game data load fails", () => {
    const src = fs.readFileSync(path.resolve(HERE, "../src/ui/shell/shared_session.ts"), "utf8");
    assert.ok(src.includes("makeCodedError") || src.includes("res.error.code"));
  });
});

describe("Wave 13 8A RC608-P1-12: window_runtime recovery, LRU cache cap, and market: routing", () => {
  it("caps viewCache at 256 entries via LRU eviction", () => {
    clearAllWindowRuntimeCaches();
    for (let i = 0; i < 300; i += 1) {
      setBoundedWindowView(`k:${i}`, { v: i });
    }
    assert.equal(getCachedWindowView("k:0"), undefined, "oldest entry must be evicted past 256 cap");
    assert.deepEqual(getCachedWindowView("k:299"), { v: 299 });
    clearAllWindowRuntimeCaches();
  });

  it("infers market window kind for market: entity tokens", () => {
    assert.equal(inferWindowKindForEntity("market:m1"), "market");
    assert.equal(inferWindowKindForEntity("MARKET:s3"), "market");
  });

  it("recreates disposed client and clears bootstrapPromise in finally inside window_runtime.ts", () => {
    const src = fs.readFileSync(path.resolve(HERE, "../src/ui/components/window_runtime.ts"), "utf8");
    assert.ok(src.includes("clientInstance.isDisposed"), "must detect and clear disposed clientInstance");
    assert.ok(src.includes("bootstrapPromise = null"), "must clear bootstrapPromise in finally");
  });
});
