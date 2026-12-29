/**
 * Wave 2 `T-132` (`RC-056`, `RC-086`, `#59`) regression suite:
 * - `sim-protocol.js` & `port_protocol_helpers.ts` command table parity against generated `Command.ts`
 * - `state_hash ?? sim_hash` extraction across raw reply bytes, `wasm_worker.ts`, and `sim-protocol.js`
 * - `>= 120s` timeout + progress feedback for `new_game` and `import_godot_json`
 * - `step()` watchdog timer reset on `step-progress`, ceiling enforcement, cancel-ack & `mutationPending` barriers
 * - `ensureSharedGameDataLoaded` JSON retry cache, `btn-import-y200` disabled while indexing, Title Back error clear
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi, { createRequire } from "node:module";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) {
          return nextResolve(pathToFileURL(candidate).href, context);
        }
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const V2_ROOT = path.resolve(HERE, "../../..");
const WEB_SRC = path.resolve(HERE, "../src");
const COMMAND_TS_PATH = path.join(V2_ROOT, "packages/bridge-types/src/generated/Command.ts");
const SIM_PROTOCOL_PATH = path.join(V2_ROOT, "apps/desktop/src/main/sim-protocol.js");

const require = createRequire(import.meta.url);
const simProtocol = require(SIM_PROTOCOL_PATH) as {
  readonly WORLD_REPLACE_COMMANDS: ReadonlySet<string>;
  readonly WORLD_REPLACE_MISC_OPS: ReadonlySet<string>;
  readonly SEASON_ADVANCE_COMMANDS: ReadonlySet<string>;
  readonly ABODE_SEASON_OPS: ReadonlySet<string>;
  readonly READ_ONLY_COMMANDS: ReadonlySet<string>;
  readonly NON_SIM_UI_COMMANDS: ReadonlySet<string>;
  readonly NON_WORLD_DIRTY_COMMANDS: ReadonlySet<string>;
  readonly LOAD_FROM_DISK_COMMANDS: ReadonlySet<string>;
  readEnvelopeMeta(cmdObj: unknown, inputBytes: Uint8Array | null, hint?: string | null): { isCommand: boolean; cmdKind: string | null };
  isSeasonAdvancingCommand(cmdKind: string | null, cmdObj: unknown, inputBytes: Uint8Array | null): boolean;
  isWorldReplaceCommand(cmdKind: string | null, cmdObj: unknown, inputBytes: Uint8Array | null): boolean;
  extractReplySimHash(value: unknown): string;
};

const {
  ABODE_SEASON_OPS,
  DEFAULT_RPC_TIMEOUT_MS,
  EXTENDED_TIMEOUT_COMMANDS,
  HEAVY_COMMAND_RPC_TIMEOUT_MS,
  LOAD_FROM_DISK_COMMANDS,
  NON_SIM_UI_COMMANDS,
  NON_WORLD_DIRTY_COMMANDS,
  PortRpcSession,
  READ_ONLY_COMMANDS,
  SEASON_ADVANCE_COMMANDS,
  WORLD_REPLACE_COMMANDS,
  WORLD_REPLACE_MISC_OPS,
  decodeRawPostReplyBytes,
  extractCommandKindFromEnvelope,
  extractReplySimHash,
  resolveRpcTimeoutMs,
} = await import("../src/client/port_protocol.js");
const { readEnvelopeMeta: readWasmEnvelopeMeta } = await import("../src/client/wasm_worker_helpers.js");

const { executeImportY200, executeSessionCommand } = await import("../src/ui/shell/session_ops.js");
const {
  SHARED_CORE_DATA_FILES,
  clearFetchedGameDataRetryCache,
  ensureSharedGameDataLoaded,
  invalidateSharedGameData,
  isSharedGameDataIndexing,
  makeWireEnvelope,
  publishSharedClient,
  resetSharedSessionCachesIfOwner,
  subscribeSharedDataIndexing,
} = await import("../src/ui/shell/shared_session.js");
const { TopHudBar } = await import("../src/ui/hud/TopHudBar.js");

interface CapturedFrame {
  readonly op: string;
  readonly reqId: number;
  readonly commandKind?: string;
  readonly commandOp?: string;
  readonly targetReqId?: number;
  readonly steps?: number;
}

class MockEndpoint {
  readonly sent: CapturedFrame[] = [];
  private readonly listeners = new Set<(ev: MessageEvent<unknown>) => void>();
  onSend?: (frame: CapturedFrame) => void;

  postMessage(message: unknown): void {
    const frame = message as CapturedFrame;
    this.sent.push(frame);
    this.onSend?.(frame);
  }

  emit(data: unknown): void {
    const ev = { data } as MessageEvent<unknown>;
    for (const fn of [...this.listeners]) fn(ev);
  }

  addEventListener(_type: "message", listener: (ev: MessageEvent<unknown>) => void): void {
    this.listeners.add(listener);
  }

  removeEventListener(_type: "message", listener: (ev: MessageEvent<unknown>) => void): void {
    this.listeners.delete(listener);
  }

  start(): void {}
  close(): void {}
}

function parseGeneratedCommandKinds(): Set<string> {
  const src = fs.readFileSync(COMMAND_TS_PATH, "utf8");
  const kinds = new Set<string>();
  for (const m of src.matchAll(/\{\s*"kind":\s*"([a-z0-9_]+)"/g)) {
    if (m[1] !== undefined) kinds.add(m[1]);
  }
  return kinds;
}

const sorted = (s: ReadonlySet<string>): string[] => [...s].sort();
const sleep = (ms: number): Promise<void> => new Promise((r) => setTimeout(r, ms));

describe("T-132 (RC-056) — sim-protocol.js & port_protocol command-table parity against Command.ts", () => {
  it("contains zero drifted/phantom command names and matches port_protocol_helpers 1:1", () => {
    const generatedKinds = parseGeneratedCommandKinds();
    assert.ok(generatedKinds.size >= 80, `expected >= 80 generated commands, got ${generatedKinds.size}`);

    const desktopTables: Array<[string, ReadonlySet<string>, ReadonlySet<string>]> = [
      ["WORLD_REPLACE_COMMANDS", simProtocol.WORLD_REPLACE_COMMANDS, WORLD_REPLACE_COMMANDS],
      ["SEASON_ADVANCE_COMMANDS", simProtocol.SEASON_ADVANCE_COMMANDS, SEASON_ADVANCE_COMMANDS],
      ["READ_ONLY_COMMANDS", simProtocol.READ_ONLY_COMMANDS, READ_ONLY_COMMANDS],
      ["NON_SIM_UI_COMMANDS", simProtocol.NON_SIM_UI_COMMANDS, NON_SIM_UI_COMMANDS],
      ["LOAD_FROM_DISK_COMMANDS", simProtocol.LOAD_FROM_DISK_COMMANDS, LOAD_FROM_DISK_COMMANDS],
      ["NON_WORLD_DIRTY_COMMANDS", simProtocol.NON_WORLD_DIRTY_COMMANDS, NON_WORLD_DIRTY_COMMANDS],
    ];

    for (const [name, desktopSet, webSet] of desktopTables) {
      assert.deepEqual(sorted(desktopSet), sorted(webSet), `${name} drifted between sim-protocol.js and port_protocol_helpers.ts`);
      for (const cmd of desktopSet) {
        assert.ok(generatedKinds.has(cmd), `${name} contains phantom command "${cmd}" absent from Command.ts`);
      }
    }
    assert.deepEqual(sorted(simProtocol.WORLD_REPLACE_MISC_OPS), sorted(WORLD_REPLACE_MISC_OPS));
    assert.deepEqual(sorted(simProtocol.ABODE_SEASON_OPS), sorted(ABODE_SEASON_OPS));

    // Wave 1 T-104 preservation + RC-056 repaired season-advance table.
    assert.equal(simProtocol.WORLD_REPLACE_COMMANDS.has("rollback_divine_checkpoint_slot"), true);
    assert.equal(simProtocol.SEASON_ADVANCE_COMMANDS.has("pick_perk"), false);
    assert.equal(simProtocol.SEASON_ADVANCE_COMMANDS.has("choose_dao_way"), false);
    for (const real of ["commit_perk", "way_apply", "resolve_event_choice", "choose_mercy"]) {
      assert.equal(simProtocol.isSeasonAdvancingCommand(real, null, null), true, `${real} must be season-advancing`);
    }
    for (const abodeOp of ["open_abode", "formation_build", "build_work"]) {
      assert.equal(simProtocol.isSeasonAdvancingCommand("abode_op", { command: { kind: "abode_op", op: abodeOp } }, null), true);
      assert.equal(simProtocol.isSeasonAdvancingCommand("abode_op", { commandOp: abodeOp }, null), true);
      const raw = new TextEncoder().encode(JSON.stringify({ kind: "command", command: { kind: "abode_op", op: abodeOp }, locale: "en" }));
      assert.equal(simProtocol.isSeasonAdvancingCommand("abode_op", null, raw), true);
    }
    assert.equal(simProtocol.isWorldReplaceCommand("world_misc_op", { commandOp: "retire_peacefully" }, null), true);
  });

  it("uses anchored tail regexes so large view payloads containing nested command-like strings are never misclassified", () => {
    const pad = "a".repeat(20_000);
    const spoofedView = new TextEncoder().encode(
      `{"view":{"note":"${pad}\\"kind\\":\\"command\\",\\"command\\":{\\"kind\\":\\"new_game\\"}"},"kind":"view","locale":"en"}`,
    );
    assert.deepEqual(simProtocol.readEnvelopeMeta(null, spoofedView, null), { isCommand: false, cmdKind: null });

    const realTrailing = new TextEncoder().encode(
      `{"kind":"command","command":{"base64_bytes":"${pad}","kind":"load_ttd2"},"locale":"en"}`,
    );
    assert.deepEqual(simProtocol.readEnvelopeMeta(null, realTrailing, null), { isCommand: true, cmdKind: "load_ttd2" });
  });

  it("t132_anchored_command_kind_prefix_rejects_nested_object (RC-W2A-07)", () => {
    const pad = "z".repeat(20_000);
    const payload = `{"kind":"command","command":{"nested":{"command":{"kind":"ping"}},"files":"${pad}","kind":"load_game_data_files"},"locale":"en"}`;
    const bytes = new TextEncoder().encode(payload);
    assert.equal(
      extractCommandKindFromEnvelope({ kind: "command", locale: "en", payloadJson: payload }, bytes),
      "load_game_data_files",
    );
    assert.equal(readWasmEnvelopeMeta(null, bytes, undefined).commandKind, "load_game_data_files");
    assert.deepEqual(simProtocol.readEnvelopeMeta(null, bytes, null), {
      isCommand: true,
      cmdKind: "load_game_data_files",
    });
  });
});

describe("T-132 (RC-056) — state_hash ?? sim_hash decode parity", () => {
  it("t132_sim_process_post_extracts_world_summary_sim_hash (RC-W2A-04)", async () => {
    const simProcessPath = path.join(V2_ROOT, "apps/desktop/src/main/sim-process.js");
    const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "ttd-t132-simproc-"));
    const nativeDir = path.join(tmpRoot, "native");
    fs.mkdirSync(nativeDir, { recursive: true });
    const fakeAddonPath = path.join(nativeDir, "napi-sim.node");
    fs.writeFileSync(fakeAddonPath, "mock-addon");

    const origParentPortDesc = Object.getOwnPropertyDescriptor(process, "parentPort");
    const origResourcesDesc = Object.getOwnPropertyDescriptor(process, "resourcesPath");
    const origNodeExt = require.extensions[".node"];

    let postCall = 0;
    class MockSimAddon {
      loadGameDataDir(): Buffer {
        return Buffer.from(JSON.stringify({ ok: true }));
      }
      post(): Buffer {
        postCall += 1;
        if (postCall === 1) {
          return Buffer.from(
            JSON.stringify({
              kind: "world_summary",
              year: 1200,
              season: 1,
              living_count: 5000,
              sim_hash: "9876543210987654321",
              rng_state: "77",
            }),
          );
        }
        return Buffer.from(
          JSON.stringify({
            kind: "season_report",
            year: 1200,
            season: 2,
            state_hash: "111",
            sim_hash: "222",
            rng_state: "88",
          }),
        );
      }
    }

    const handlers: {
      parent: ((ev: { data: unknown; ports?: unknown[] }) => Promise<void> | void) | null;
      port: ((ev: { data: unknown }) => void) | null;
    } = { parent: null, port: null };
    const portReplies: Array<{ op: string; reqId: number; reply?: { ok: boolean; simHash?: string } }> = [];
    const fakePort = {
      on(ev: string, fn: (e: { data: unknown }) => void) {
        if (ev === "message") handlers.port = fn;
      },
      start() {},
      close() {},
      postMessage(msg: { op: string; reqId: number; reply?: { ok: boolean; simHash?: string } }) {
        portReplies.push(msg);
      },
    };

    try {
      require.extensions[".node"] = (mod, filename) => {
        if (path.resolve(filename) === path.resolve(fakeAddonPath)) {
          mod.exports = { SimAddon: MockSimAddon };
          return;
        }
        origNodeExt?.(mod, filename);
      };
      Object.defineProperty(process, "resourcesPath", { value: tmpRoot, configurable: true, writable: true });
      Object.defineProperty(process, "parentPort", {
        value: {
          on(ev: string, fn: (e: { data: unknown; ports?: unknown[] }) => Promise<void> | void) {
            if (ev === "message") handlers.parent = fn;
          },
          postMessage() {},
        },
        configurable: true,
        writable: true,
      });
      delete require.cache[require.resolve(simProcessPath)];
      require(simProcessPath);

      assert.ok(handlers.parent !== null, "sim-process.js must register parentPort message handler");
      await handlers.parent({ data: { type: "init-port" }, ports: [fakePort] });
      assert.ok(handlers.port !== null, "init-port must attach port message handler");

      handlers.port({
        data: {
          op: "post",
          reqId: 1,
          cmd: { kind: "view", view: { kind: "world_summary" }, locale: "en" },
        },
      });
      handlers.port({
        data: {
          op: "post",
          reqId: 2,
          cmd: { kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" },
        },
      });

      const r1 = portReplies.find((m) => m.op === "post" && m.reqId === 1)?.reply;
      const r2 = portReplies.find((m) => m.op === "post" && m.reqId === 2)?.reply;
      assert.equal(r1?.ok, true);
      assert.equal(r1?.simHash, "9876543210987654321");
      assert.equal(r2?.ok, true);
      assert.equal(r2?.simHash, "111");
    } finally {
      delete require.cache[require.resolve(simProcessPath)];
      delete require.cache[fakeAddonPath];
      if (origNodeExt !== undefined) require.extensions[".node"] = origNodeExt;
      else Reflect.deleteProperty(require.extensions, ".node");
      if (origResourcesDesc !== undefined) Object.defineProperty(process, "resourcesPath", origResourcesDesc);
      if (origParentPortDesc !== undefined) Object.defineProperty(process, "parentPort", origParentPortDesc);
      else delete (process as { parentPort?: unknown }).parentPort;
      fs.rmSync(tmpRoot, { recursive: true, force: true });
    }
  });
  it("reads sim_hash when state_hash is absent (WorldSummaryView) and prefers state_hash when present", () => {
    const summaryBytes = new TextEncoder().encode(
      JSON.stringify({ kind: "world_summary", sim_hash: "4242424242", rng_state: "77", year: 1200, season: 1 }),
    );
    const decoded = decodeRawPostReplyBytes(summaryBytes);
    assert.equal(decoded.ok, true);
    if (decoded.ok) {
      assert.equal(decoded.simHash, "4242424242");
      assert.equal(decoded.rngState, "77");
    }

    assert.equal(extractReplySimHash({ state_hash: "999", sim_hash: "111" }), "999");
    assert.equal(extractReplySimHash({ sim_hash: "111" }), "111");
    assert.equal(extractReplySimHash({}), "0");
    assert.equal(simProtocol.extractReplySimHash({ state_hash: "999", sim_hash: "111" }), "999");
    assert.equal(simProtocol.extractReplySimHash({ sim_hash: "111" }), "111");

    const workerSrc = fs.readFileSync(path.join(WEB_SRC, "client/wasm_worker.ts"), "utf8");
    assert.ok(workerSrc.includes("extractReplySimHash(value)"), "wasm_worker.ts must read state_hash ?? sim_hash");
    assert.equal(workerSrc.includes('typeof value["state_hash"]'), false, "wasm_worker.ts must not drop sim_hash");
  });
});

describe("T-132 (RC-086 / #59) — >= 120s new_game/import timeout, step-progress reset & cancel-ack barrier", () => {
  it("promotes heavy worldgen/import commands to >= 120s timeout and emits progress status", async () => {
    assert.ok(HEAVY_COMMAND_RPC_TIMEOUT_MS >= 120_000);
    for (const heavy of ["new_game", "import_godot_json", "load_ttd2", "load_game_data_files"]) {
      assert.equal(EXTENDED_TIMEOUT_COMMANDS.has(heavy as never), true);
      assert.ok(resolveRpcTimeoutMs(heavy, undefined) >= 120_000);
    }
    assert.equal(resolveRpcTimeoutMs("pass_season", undefined), DEFAULT_RPC_TIMEOUT_MS);
    assert.equal(resolveRpcTimeoutMs("new_game", 500), 500);

    // PortRpcSession.post promotes `new_game` even when session defaultTimeoutMs is short (40ms).
    const ep = new MockEndpoint();
    const session = new PortRpcSession(ep, { defaultTimeoutMs: 40 });
    ep.onSend = (frame) => {
      if (frame.op === "post" && frame.commandKind === "new_game") {
        setTimeout(() => {
          ep.emit({
            op: "post",
            reqId: frame.reqId,
            reply: { ok: true, revision: 1, simHash: "123", rngState: "456", payloadJson: JSON.stringify({ kind: "world_summary", sim_hash: "123" }) },
          });
        }, 70);
      }
    };
    const res = await session.post(
      makeWireEnvelope(
        {
          kind: "command",
          command: {
            kind: "new_game",
            seed: "7",
            name: "Test",
            origin_id: "tong_mon",
            root_id: "five",
            observer_start: false,
            storyteller_preset: "standard",
          },
          locale: "en",
        },
        "en",
      ),
    );
    assert.equal(res.ok, true, "new_game must not hit 40ms default RPC timeout");
    await session.dispose({ waitForAck: false });

    // executeSessionCommand passes >= 120s timeout and emits progress text before dispatch.
    const capturedOpts: Array<{ readonly timeoutMs?: number } | undefined> = [];
    const statuses: string[] = [];
    const mockClient = {
      transport: "electron" as const,
      isDisposed: false,
      async post(cmd: { readonly kind: string; readonly payloadJson?: string }, opts?: { readonly timeoutMs?: number }) {
        capturedOpts.push(opts);
        const parsed = cmd.payloadJson ? JSON.parse(cmd.payloadJson) as { kind: string; view?: { kind: string } } : null;
        if (parsed?.kind === "view" && parsed.view?.kind === "world_summary") {
          return {
            ok: true as const,
            revision: 1,
            simHash: "1",
            rngState: "1",
            payloadJson: JSON.stringify({ kind: "world_summary", data_loaded: true, active_json_count: SHARED_CORE_DATA_FILES.length }),
          };
        }
        return {
          ok: true as const,
          revision: 2,
          simHash: "99",
          rngState: "1",
          payloadJson: JSON.stringify({ kind: "world_summary", sim_hash: "99" }),
        };
      },
      step: async () => ({ ok: true as const, revision: 2, season: 1, simHash: "99", rngState: "1", done: true, elapsedMs: 1 }),
      cancel: async () => ({ ok: true as const, cancelled: false, completedSteps: 0, elapsedMs: 0 }),
      dispose: async () => {},
    };
    publishSharedClient(mockClient);
    try {
      const out = await executeSessionCommand(
        {
          kind: "new_game",
          seed: "7",
          name: "Test",
          origin_id: "tong_mon",
          root_id: "five",
          observer_start: false,
          storyteller_preset: "standard",
        },
        "en",
        (m) => statuses.push(m),
      );
      assert.equal(out.replacedWorld, true);
      assert.ok(statuses.some((s) => /generating new world/i.test(s)), `expected progress status, got ${JSON.stringify(statuses)}`);
      const newGameOpt = capturedOpts[capturedOpts.length - 1];
      assert.ok((newGameOpt?.timeoutMs ?? 0) >= 120_000, `expected >= 120000ms, got ${newGameOpt?.timeoutMs}`);

      // executeImportY200 (browser fetch path) also passes >= 120s timeout.
      const prevFetch = globalThis.fetch;
      let importTimeout = 0;
      globalThis.fetch = async () => new Response("{}", { status: 200 });
      const webClient = {
        ...mockClient,
        transport: "wasm-worker" as const,
        async post(_cmd: unknown, opts?: { readonly timeoutMs?: number }) {
          importTimeout = opts?.timeoutMs ?? 0;
          return { ok: true as const, revision: 3, simHash: "100", rngState: "1", payloadJson: JSON.stringify({ kind: "world_summary" }) };
        },
      };
      try {
        await executeImportY200(webClient, "en", () => {});
        assert.ok(importTimeout >= 120_000, `expected import_godot_json timeout >= 120000ms, got ${importTimeout}`);
      } finally {
        globalThis.fetch = prevFetch;
      }
    } finally {
      publishSharedClient(null);
    }
  });

  it("resets step() watchdog timer on every step-progress frame and enforces optional maxTimeoutMs ceiling", async () => {
    const ep = new MockEndpoint();
    const session = new PortRpcSession(ep);
    const progressLog: Array<{ readonly completed: number; readonly season: number }> = [];

    ep.onSend = (frame) => {
      if (frame.op === "step" && frame.steps === 4) {
        // Total duration ~140ms > 70ms per-step watchdog; each progress arrives every 30ms.
        [1, 2, 3].forEach((n) => {
          setTimeout(() => {
            ep.emit({ op: "step-progress", reqId: frame.reqId, completedSteps: n, season: n });
          }, n * 30);
        });
        setTimeout(() => {
          ep.emit({
            op: "step",
            reqId: frame.reqId,
            reply: { ok: true, revision: 4, season: 4, simHash: "h4", rngState: "r4", done: true, elapsedMs: 130 },
          });
        }, 125);
      }
    };

    const res = await session.step({
      steps: 4,
      timeoutMs: 70,
      onProgress: (completed, season) => progressLog.push({ completed, season }),
    });
    assert.equal(res.ok, true, "step() must not time out while step-progress frames reset the watchdog");
    assert.equal(progressLog.length, 3);

    // Optional ceiling timer still aborts even when progress keeps arriving.
    const timers: Array<ReturnType<typeof setTimeout>> = [];
    ep.onSend = (frame) => {
      if (frame.op === "step" && frame.steps === 20) {
        for (let i = 1; i <= 10; i += 1) {
          timers.push(setTimeout(() => ep.emit({ op: "step-progress", reqId: frame.reqId, completedSteps: i, season: i }), i * 25));
        }
      } else if (frame.op === "cancel") {
        ep.emit({ op: "cancel", reqId: frame.reqId, reply: { ok: true, cancelled: true, completedSteps: 2, elapsedMs: 1 } });
      }
    };
    const capped = await session.step({ steps: 20, timeoutMs: 80, maxTimeoutMs: 95 });
    for (const t of timers) clearTimeout(t);
    assert.equal(capped.ok, false);
    if (!capped.ok) {
      assert.equal(capped.error.code, "aborted");
      assert.equal((capped.error as { domainCode?: string }).domainCode, "timeout");
    }
    await session.dispose({ waitForAck: false });
  });

  it("holds follow-up mutating post()/step() behind cancel-ack barrier without blocking read-only views", async () => {
    const ep = new MockEndpoint();
    const session = new PortRpcSession(ep, { cancelBarrierTimeoutMs: 500 });
    const events: string[] = [];
    let releaseCancelAck: (() => void) | null = null;

    ep.onSend = (frame) => {
      if (frame.op === "step") {
        events.push(`send:step:${frame.reqId}`);
        if (events.filter((e) => e.startsWith("send:step:")).length === 2) {
          ep.emit({
            op: "step",
            reqId: frame.reqId,
            reply: { ok: true, revision: 2, season: 2, simHash: "h2", rngState: "r2", done: true, elapsedMs: 1 },
          });
        }
      } else if (frame.op === "cancel") {
        events.push(`send:cancel:${frame.targetReqId}`);
        releaseCancelAck = () => {
          events.push("emit:cancel-ack");
          ep.emit({ op: "cancel", reqId: frame.reqId, reply: { ok: true, cancelled: true, completedSteps: 0, elapsedMs: 10 } });
        };
      } else if (frame.op === "post") {
        events.push(`send:post:${frame.commandKind ?? "view"}`);
        ep.emit({
          op: "post",
          reqId: frame.reqId,
          reply: { ok: true, revision: 1, simHash: "h1", rngState: "r1", payloadJson: JSON.stringify({ kind: "pong" }) },
        });
      }
    };

    // Trigger step timeout -> sends cancel and raises cancelBarrier.
    const timedOut = await session.step({ steps: 5, timeoutMs: 35 });
    assert.equal(timedOut.ok, false);
    assert.ok(releaseCancelAck !== null, "timed-out step must emit cancel frame");

    // Immediately fire: (1) mutating command, (2) read-only view, (3) follow-up step.
    const mutatingP = session.post(
      makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en"),
    );
    const viewP = session.post(
      makeWireEnvelope({ kind: "view", view: { kind: "hud_summary" }, locale: "en" }, "en"),
    );
    const nextStepP = session.step({ steps: 1 });

    // Read-only view MUST resolve immediately even while cancel-ack is still pending.
    const viewRes = await viewP;
    assert.equal(viewRes.ok, true);
    assert.equal(events.includes("send:post:view"), true);
    assert.equal(events.includes("send:post:pass_season"), false, "mutating post must wait for cancel ack");
    assert.equal(events.filter((e) => e.startsWith("send:step:")).length, 1, "follow-up step must wait for cancel ack");

    // Release cancel ack -> mutating post and follow-up step now dispatch cleanly in order.
    const ackFn: () => void = releaseCancelAck;
    ackFn();
    const [mutRes, stepRes] = await Promise.all([mutatingP, nextStepP]);
    assert.equal(mutRes.ok, true);
    assert.equal(stepRes.ok, true);
    const secondStepIdx = events.map((e, i) => (e.startsWith("send:step:") ? i : -1)).filter((i) => i >= 0).pop() ?? -1;
    assert.ok(events.indexOf("emit:cancel-ack") < events.indexOf("send:post:pass_season"));
    assert.ok(secondStepIdx > events.indexOf("send:post:pass_season"), `expected second step after pass_season, events=${JSON.stringify(events)}`);

    // Verify mutationPending barrier holds step() until in-flight mutating post settles.
    let finishMut: (() => void) | null = null;
    const order: string[] = [];
    ep.onSend = (frame) => {
      if (frame.op === "post" && frame.commandKind === "pass_season") {
        order.push("mut-sent");
        finishMut = () => {
          order.push("mut-replied");
          ep.emit({ op: "post", reqId: frame.reqId, reply: { ok: true, revision: 3, simHash: "h3", rngState: "r3", payloadJson: "{}" } });
        };
      } else if (frame.op === "step") {
        order.push("step-sent");
        ep.emit({ op: "step", reqId: frame.reqId, reply: { ok: true, revision: 4, season: 3, simHash: "h4", rngState: "r4", done: true, elapsedMs: 1 } });
      }
    };
    const slowMutP = session.post(
      makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en"),
    );
    assert.equal(session.isMutationPending, true);
    const queuedStepP = session.step({ steps: 1 });
    await sleep(15);
    assert.deepEqual(order, ["mut-sent"], "step() must wait behind in-flight mutating post");
    if (finishMut !== null) (finishMut as () => void)();
    await Promise.all([slowMutP, queuedStepP]);
    assert.deepEqual(order, ["mut-sent", "mut-replied", "step-sent"]);
    assert.equal(session.isMutationPending, false);
    await session.dispose({ waitForAck: false });
  });

  it("t132_port_rpc_serializes_step_and_mutations_loops_chained_cancels_and_preserves_world_replace_preemption (RC-W2A-05)", async () => {
    const passSeasonEnv = makeWireEnvelope(
      { kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" },
      "en",
    );
    const newGameEnv = makeWireEnvelope(
      {
        kind: "command",
        command: {
          kind: "new_game",
          seed: "7",
          name: "Test",
          origin_id: "tong_mon",
          root_id: "five",
          observer_start: false,
          storyteller_preset: "standard",
        },
        locale: "en",
      },
      "en",
    );
    const replyPost = (ep: MockEndpoint, reqId: number): void =>
      ep.emit({ op: "post", reqId, reply: { ok: true, revision: reqId, simHash: "h", rngState: "r", payloadJson: "{}" } });
    const replyStep = (ep: MockEndpoint, reqId: number): void =>
      ep.emit({ op: "step", reqId, reply: { ok: true, revision: reqId, season: 1, simHash: "h", rngState: "r", done: true, elapsedMs: 1 } });
    const replyCancel = (ep: MockEndpoint, reqId: number): void =>
      ep.emit({ op: "cancel", reqId, reply: { ok: true, cancelled: true, completedSteps: 0, elapsedMs: 1 } });

    // Race 1: M1 -> step(2) -> M2 must serialize strictly [M1], then [step], then [M2].
    {
      const ep = new MockEndpoint();
      const s = new PortRpcSession(ep);
      const m1 = s.post(passSeasonEnv);
      const st = s.step({ steps: 2 });
      const m2 = s.post(passSeasonEnv);
      assert.deepEqual(ep.sent.map((f) => `${f.op}:${f.commandKind ?? ""}`), ["post:pass_season"]);
      replyPost(ep, ep.sent[0]!.reqId);
      await sleep(15);
      assert.deepEqual(ep.sent.map((f) => `${f.op}:${f.commandKind ?? ""}`), ["post:pass_season", "step:"]);
      replyStep(ep, ep.sent[1]!.reqId);
      await sleep(15);
      assert.deepEqual(ep.sent.map((f) => `${f.op}:${f.commandKind ?? ""}`), ["post:pass_season", "step:", "post:pass_season"]);
      replyPost(ep, ep.sent[2]!.reqId);
      const [r1, rs, r2] = await Promise.all([m1, st, m2]);
      assert.equal(r1.ok && rs.ok && r2.ok, true);
      await s.dispose({ waitForAck: false });
    }

    // Race 2: cancelBarrier -> step(2) -> M1 must hold M1 until step(2) settles.
    {
      const ep = new MockEndpoint();
      const s = new PortRpcSession(ep, { cancelBarrierTimeoutMs: 500 });
      const c1 = s.cancel(99);
      const st = s.step({ steps: 2 });
      const m1 = s.post(passSeasonEnv);
      assert.deepEqual(ep.sent.map((f) => f.op), ["cancel"]);
      replyCancel(ep, ep.sent[0]!.reqId);
      await c1;
      await sleep(15);
      assert.deepEqual(ep.sent.map((f) => f.op), ["cancel", "step"]);
      replyStep(ep, ep.sent[1]!.reqId);
      await sleep(15);
      assert.deepEqual(ep.sent.map((f) => f.op), ["cancel", "step", "post"]);
      replyPost(ep, ep.sent[2]!.reqId);
      const [rs, r1] = await Promise.all([st, m1]);
      assert.equal(rs.ok && r1.ok, true);
      await s.dispose({ waitForAck: false });
    }

    // Race 3: chained cancel(10) -> M1 -> cancel(20) must hold M1 until BOTH cancels ack.
    {
      const ep = new MockEndpoint();
      const s = new PortRpcSession(ep, { cancelBarrierTimeoutMs: 500 });
      const c1 = s.cancel(10);
      const m1 = s.post(passSeasonEnv);
      const c2 = s.cancel(20);
      assert.deepEqual(ep.sent.map((f) => `${f.op}:${f.targetReqId}`), ["cancel:10", "cancel:20"]);
      replyCancel(ep, ep.sent[0]!.reqId);
      await c1;
      await sleep(15);
      assert.equal(ep.sent.some((f) => f.op === "post"), false, "M1 must wait for cancel(20) too");
      replyCancel(ep, ep.sent[1]!.reqId);
      await c2;
      await sleep(15);
      assert.equal(ep.sent.length, 3);
      assert.equal(ep.sent[2]?.op, "post");
      replyPost(ep, ep.sent[2]!.reqId);
      assert.equal((await m1).ok, true);
      await s.dispose({ waitForAck: false });
    }

    // Preemption preserved: world_replace (`new_game`) dispatches immediately during in-flight `step(20)`.
    {
      const ep = new MockEndpoint();
      const s = new PortRpcSession(ep);
      const st = s.step({ steps: 20 });
      const ng = s.post(newGameEnv);
      assert.deepEqual(ep.sent.map((f) => `${f.op}:${f.commandKind ?? ""}`), ["step:", "post:new_game"]);
      replyStep(ep, ep.sent[0]!.reqId);
      replyPost(ep, ep.sent[1]!.reqId);
      assert.equal((await st).ok && (await ng).ok, true);
      await s.dispose({ waitForAck: false });
    }

    // Abort-safe queue tail: M0 -> M1(aborted) -> M2 keeps M2 behind M0 until M0 settles.
    {
      const ep = new MockEndpoint();
      const s = new PortRpcSession(ep);
      const ac = new AbortController();
      const m0 = s.post(passSeasonEnv);
      const m1 = s.post(passSeasonEnv, { signal: ac.signal });
      const m2 = s.post(passSeasonEnv);
      ac.abort();
      const r1 = await m1;
      assert.equal(r1.ok, false);
      if (!r1.ok) assert.equal(r1.error.code, "aborted");
      await sleep(15);
      assert.equal(ep.sent.length, 1, "M2 must stay queued behind M0 even after M1 aborts");
      replyPost(ep, ep.sent[0]!.reqId);
      await sleep(15);
      assert.equal(ep.sent.length, 2);
      replyPost(ep, ep.sent[1]!.reqId);
      assert.equal((await m0).ok && (await m2).ok, true);
      await s.dispose({ waitForAck: false });
    }
  });
});

describe("T-132 (#59) — JSON retry cache, btn-import-y200 indexing disable & Title Back error clear", () => {
  it("caches fetched JSON across load_game_data_files retries, disables btn-import-y200 while indexing, and releases cache on success", async () => {
    clearFetchedGameDataRetryCache();
    const prevFetch = globalThis.fetch;
    let fetchCalls = 0;
    globalThis.fetch = async () => {
      fetchCalls += 1;
      return new Response("{}", { status: 200 });
    };

    let loadAttempts = 0;
    let htmlWhileIndexing = "";
    const indexingTransitions: boolean[] = [];
    const unsub = subscribeSharedDataIndexing(() => indexingTransitions.push(isSharedGameDataIndexing()));

    const renderBar = (): string =>
      renderToStaticMarkup(
        createElement(TopHudBar, {
          transport: "wasm-worker",
          summary: null,
          player: null,
          realmSpecs: [],
          activeLens: "sect_realms",
          locale: "en",
          statusMessage: "",
          busy: false,
          canImport: true,
          devMode: false,
          outlinerOpen: false,
          ledgerOpen: false,
          onToggleOutliner: () => undefined,
          onToggleLedger: () => undefined,
          onCycleLens: () => undefined,
          onImportY200: () => undefined,
          onOpenSettings: () => undefined,
          onOpenGameMenu: () => undefined,
        }),
      );

    const mockClient = {
      transport: "wasm-worker" as const,
      isDisposed: false,
      async post(_cmd: unknown, opts?: { readonly timeoutMs?: number }) {
        loadAttempts += 1;
        assert.ok((opts?.timeoutMs ?? 0) >= 120_000, "load_game_data_files must use >= 120s timeout");
        if (loadAttempts === 1) {
          assert.equal(isSharedGameDataIndexing(), true);
          htmlWhileIndexing = renderBar();
          return { ok: false as const, error: { code: "aborted" as const, message: "post request timed out" } };
        }
        return {
          ok: true as const,
          revision: 1,
          simHash: "1",
          rngState: "1",
          payloadJson: JSON.stringify({ kind: "action_ack", action: "load_game_data_files", message: "ok", state_hash: "1", audio_cues: [] }),
        };
      },
      step: async () => ({ ok: true as const, revision: 1, season: 0, simHash: "1", rngState: "1", done: true, elapsedMs: 1 }),
      cancel: async () => ({ ok: true as const, cancelled: false, completedSteps: 0, elapsedMs: 0 }),
      dispose: async () => {},
    };

    publishSharedClient(mockClient);
    try {
      // Attempt 1 fails during SimHost indexing -> fetched JSON MUST be retained for retry.
      await assert.rejects(() => ensureSharedGameDataLoaded(), /timed out/i);
      const fetchesAfterAttempt1 = fetchCalls;
      assert.ok(fetchesAfterAttempt1 >= SHARED_CORE_DATA_FILES.length);
      assert.equal(isSharedGameDataIndexing(), false);
      assert.ok(htmlWhileIndexing.includes('data-testid="btn-import-y200"'));
      assert.ok(htmlWhileIndexing.includes("disabled"), "btn-import-y200 must be disabled while indexing");
      assert.ok(htmlWhileIndexing.includes("Indexing…"), "btn-import-y200 must display Indexing… while indexing");

      // Attempt 2 retries indexing with ZERO redundant HTTP fetches.
      await ensureSharedGameDataLoaded();
      assert.equal(loadAttempts, 2);
      assert.equal(fetchCalls, fetchesAfterAttempt1, "retry must reuse cached JSON without re-fetching");
      assert.equal(isSharedGameDataIndexing(), false);
      assert.deepEqual(indexingTransitions, [true, false, true, false]);

      // After success, cache is freed: an explicit invalidation re-fetches cleanly.
      invalidateSharedGameData();
      await ensureSharedGameDataLoaded();
      assert.ok(fetchCalls > fetchesAfterAttempt1, "cache must be released after indexing succeeds");
    } finally {
      unsub();
      publishSharedClient(null);
      clearFetchedGameDataRetryCache();
      globalThis.fetch = prevFetch;
    }
  });

  it("t132_shared_data_indexing_never_wedges_on_invalidate_or_client_swap (RC-W2A-06)", async () => {
    clearFetchedGameDataRetryCache();
    const prevFetch = globalThis.fetch;
    let gate = (): void => {};
    let gatePromise = new Promise<void>((r) => { gate = r; });
    const resetGate = (): void => {
      gatePromise = new Promise<void>((r) => { gate = r; });
    };
    globalThis.fetch = async () => {
      await gatePromise;
      return new Response("{}", { status: 200 });
    };
    const makeClient = (transport: "wasm-worker" | "electron" = "wasm-worker") => ({
      transport,
      isDisposed: false,
      async post() {
        return {
          ok: true as const,
          revision: 1,
          simHash: "1",
          rngState: "1",
          payloadJson: JSON.stringify({ kind: "action_ack", action: "load_game_data_files", message: "ok", state_hash: "1", audio_cues: [] }),
        };
      },
      step: async () => ({ ok: true as const, revision: 1, season: 0, simHash: "1", rngState: "1", done: true, elapsedMs: 1 }),
      cancel: async () => ({ ok: true as const, cancelled: false, completedSteps: 0, elapsedMs: 0 }),
      dispose: async () => {},
    });

    const client1 = makeClient("wasm-worker");
    const client2 = makeClient("wasm-worker");
    publishSharedClient(client1);
    try {
      // 1. Invalidate mid-fetch clears indexing immediately and stays false after stale p1 settles.
      const p1 = ensureSharedGameDataLoaded();
      await sleep(10);
      assert.equal(isSharedGameDataIndexing(), true);
      invalidateSharedGameData();
      assert.equal(isSharedGameDataIndexing(), false);
      gate();
      await p1;
      assert.equal(isSharedGameDataIndexing(), false);

      // 2. Non-null client swap mid-fetch clears indexing immediately and stays false after p2 settles.
      resetGate();
      const p2 = ensureSharedGameDataLoaded();
      await sleep(10);
      assert.equal(isSharedGameDataIndexing(), true);
      publishSharedClient(client2);
      assert.equal(isSharedGameDataIndexing(), false);
      gate();
      await p2;
      assert.equal(isSharedGameDataIndexing(), false);

      // 3. Overlap safety: stale pA settling MUST NOT clear indexing while newer pB is still running.
      let releaseA = (): void => {};
      const waitA = new Promise<void>((r) => { releaseA = r; });
      let releaseB = (): void => {};
      const waitB = new Promise<void>((r) => { releaseB = r; });
      let phase: "A" | "B" = "A";
      globalThis.fetch = async () => {
        await (phase === "A" ? waitA : waitB);
        return new Response("{}", { status: 200 });
      };
      const pA = ensureSharedGameDataLoaded();
      await sleep(10);
      assert.equal(isSharedGameDataIndexing(), true);
      invalidateSharedGameData();
      phase = "B";
      const pB = ensureSharedGameDataLoaded();
      await sleep(10);
      assert.equal(isSharedGameDataIndexing(), true);
      releaseA();
      await pA;
      assert.equal(isSharedGameDataIndexing(), true, "stale pA must not clobber active pB indexing state");
      releaseB();
      await pB;
      assert.equal(isSharedGameDataIndexing(), false);
    } finally {
      publishSharedClient(null);
      clearFetchedGameDataRetryCache();
      globalThis.fetch = prevFetch;
    }
  });

  it("t132_retry_cache_cleared_on_disposal_and_immune_to_stale_epoch_overwrite (RC-W2A-06)", async () => {
    clearFetchedGameDataRetryCache();
    const prevFetch = globalThis.fetch;
    let totalFetches = 0;
    let releaseBatch1 = (): void => {};
    let blockBatch1 = true;
    const batch1Gate = new Promise<void>((r) => { releaseBatch1 = r; });
    globalThis.fetch = async () => {
      totalFetches += 1;
      if (blockBatch1) await batch1Gate;
      return new Response("{}", { status: 200 });
    };

    const makeWasmClient = (failLoad = false) => ({
      transport: "wasm-worker" as const,
      isDisposed: false,
      async post() {
        if (failLoad) {
          return { ok: false as const, error: { code: "aborted" as const, message: "load timeout" } };
        }
        return {
          ok: true as const,
          revision: 1,
          simHash: "1",
          rngState: "1",
          payloadJson: JSON.stringify({ kind: "action_ack", action: "load_game_data_files", message: "ok", state_hash: "1", audio_cues: [] }),
        };
      },
      step: async () => ({ ok: true as const, revision: 1, season: 0, simHash: "1", rngState: "1", done: true, elapsedMs: 1 }),
      cancel: async () => ({ ok: true as const, cancelled: false, completedSteps: 0, elapsedMs: 0 }),
      dispose: async () => {},
    });
    const desktopAlreadyLoaded = {
      transport: "electron" as const,
      isDisposed: false,
      async post() {
        return {
          ok: true as const,
          revision: 1,
          simHash: "1",
          rngState: "1",
          payloadJson: JSON.stringify({ kind: "world_summary", data_loaded: true, active_json_count: SHARED_CORE_DATA_FILES.length }),
        };
      },
      step: async () => ({ ok: true as const, revision: 1, season: 0, simHash: "1", rngState: "1", done: true, elapsedMs: 1 }),
      cancel: async () => ({ ok: true as const, cancelled: false, completedSteps: 0, elapsedMs: 0 }),
      dispose: async () => {},
    };

    try {
      // 1. Stale-epoch overwrite: Epoch 1 WASM blocked in batch 1, swapped to Desktop alreadyLoaded.
      publishSharedClient(makeWasmClient());
      const epoch1P = ensureSharedGameDataLoaded();
      await sleep(10);
      publishSharedClient(desktopAlreadyLoaded);
      await ensureSharedGameDataLoaded();
      blockBatch1 = false;
      releaseBatch1();
      await epoch1P;
      const fetchesAfterStaleAbort = totalFetches;
      assert.ok(
        fetchesAfterStaleAbort < SHARED_CORE_DATA_FILES.length,
        `superseded epoch 1 must abort early instead of fetching all files (saw ${fetchesAfterStaleAbort})`,
      );

      // Fresh Epoch 3 WASM MUST fetch from network (stale Epoch 1 must NOT have populated retry cache).
      publishSharedClient(makeWasmClient());
      await ensureSharedGameDataLoaded();
      assert.ok(
        totalFetches - fetchesAfterStaleAbort >= SHARED_CORE_DATA_FILES.length,
        "stale epoch 1 must not populate cachedFetchedDataFiles",
      );

      // 2. Disposal leak: failed load populates retry cache; disposal must clear it.
      const failingClient = makeWasmClient(true);
      publishSharedClient(failingClient);
      await assert.rejects(() => ensureSharedGameDataLoaded(), /load timeout/i);
      const fetchesBeforeDispose = totalFetches;
      resetSharedSessionCachesIfOwner(failingClient);
      publishSharedClient(makeWasmClient(false));
      await ensureSharedGameDataLoaded();
      assert.ok(
        totalFetches - fetchesBeforeDispose >= SHARED_CORE_DATA_FILES.length,
        "resetSharedSessionCachesIfOwner must clear retry cache so disposed session does not retain ~53 MiB JSON",
      );
    } finally {
      publishSharedClient(null);
      clearFetchedGameDataRetryCache();
      globalThis.fetch = prevFetch;
    }
  });

  it("clears stale TitleNewGameModal errors on Back and shows progress while generating", () => {
    const titleSrc = fs.readFileSync(path.join(WEB_SRC, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    const backIdx = titleSrc.indexOf('data-testid="btn-title-back"');
    assert.ok(backIdx > 0, "btn-title-back must exist in TitleNewGameModal.tsx");
    const backBlock = titleSrc.slice(backIdx, backIdx + 360);
    assert.ok(backBlock.includes("setStatus(null)"), "btn-title-back must clear stale status error");
    assert.ok(backBlock.includes("setConfirmNewGame(false)"), "btn-title-back must reset confirmNewGame");
    assert.ok(titleSrc.includes("Generating new world…"), "TitleNewGameModal must display worldgen progress notice");
    assert.ok(titleSrc.includes("Generating…"), "TitleNewGameModal submit CTA must show Generating… while busy");
  });
});
