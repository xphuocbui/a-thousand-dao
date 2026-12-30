/**
 * Wave 4B Non-UI Lane (`T-147` + `T-058` / `CL-02`) regression suite:
 * 1. Transferable `rawBytes` RPC fast path across the Web Worker boundary with single `JSON.parse`
 *    on the main thread, safe non-neutering WASM linear memory handling, and Desktop IPC / mock fallback.
 * 2. Lightweight `player_hud_summary` polling in `useSessionViews` / `useWorldSession` (zero
 *    routine `character_detail` fetches), graceful fallback for mock/legacy hosts, and on-demand full detail.
 * 3. Multi-season `run_turn_verb` Web OPFS autosave interval & year-boundary triggers + 120s timeout.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type {
  Command,
  CommandEnvelope,
  PlayerHudSummaryView,
  Reply,
  SimError,
  ViewReq,
  WireRequest,
} from "@ttd/bridge-types";
import type {
  PortGameClient,
  PostOptions,
  SimErrorWithDomain,
  SimPortWireRequest,
} from "../src/client/port_protocol.js";
import type { RawBytesSimHostLike } from "../src/client/wasm_worker_helpers.js";
import type { MountedTree } from "./helpers/fake_dom.js";

const CLIENT_STUB = `
  export const detectClientTransport = () => globalThis.__t147Client?.transport ?? "wasm-worker";
  export const createGameClient = async () => globalThis.__t147Client;
`;

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const file of [`${base}.ts`, `${base}.tsx`]) {
        if (fs.existsSync(file)) return nextResolve(pathToFileURL(file).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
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

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();
globalThis.fetch = async () => new Response(null, { status: 404 });

const { createElement } = await import("react");
const {
  HEAVY_COMMAND_RPC_TIMEOUT_MS,
  PortRpcSession,
  decodeRawPostReplyBytes,
  resolveRpcTimeoutMs,
} = await import("../src/client/port_protocol.js");
const { ElectronGameClient } = await import("../src/client/electron_client.js");
const { WasmWorkerGameClient } = await import("../src/client/wasm_worker_client.js");
const {
  executeRawBytesPost,
  isRawReplyErrorPrefix,
  prepareTransferableBytes,
} = await import("../src/client/wasm_worker_helpers.js");
const { clearViewCache } = await import("../src/client/use_view.js");
const runtime = await import("../src/ui/components/window_runtime.js");
const { formatCultivationHud } = await import("../src/ui/hud/hud_format.js");
const {
  WEB_AUTOSAVE_INTERVAL_SEASONS,
  computeElapsedSeasonsForAutosave,
  stepWebAutosaveCounter,
} = await import("../src/ui/hud/hud_autosave_interval.js");
const {
  UNSUPPORTED_HUD_SUMMARY_TAG,
  decodePlayerHudReply,
  isUnsupportedHudSummaryError,
  projectPlayerHudSummaryToCharacterView,
} = await import("../src/ui/hud/player_hud_adapter.js");
const { useWorldSession } = await import("../src/ui/hud/use_world_session.js");
const { executeAdvanceSeasonRpc } = await import("../src/ui/hud/web_autosave_helpers.js");
const { buildGameplayAdvisorAlerts } = await import("../src/ui/overlays/hud_advisor_alerts.js");
const { makeWireEnvelope, parseWireReply } = await import("../src/ui/shell/shared_session.js");

const HERE = path.dirname(fileURLToPath(import.meta.url));
const V2_ROOT = path.resolve(HERE, "../../..");
const enc = new TextEncoder();

interface CapturedSend {
  readonly message: unknown;
  readonly transfer?: Transferable[];
}

class RecordingWorkerEndpoint {
  readonly sent: CapturedSend[] = [];
  private readonly msgListeners = new Set<(ev: MessageEvent<unknown>) => void>();
  onSend?: (message: unknown, transfer?: Transferable[]) => void;

  postMessage(message: unknown, transfer?: Transferable[]): void {
    this.sent.push(transfer !== undefined ? { message, transfer } : { message });
    this.onSend?.(message, transfer);
  }

  emit(data: unknown): void {
    const ev = { data } as MessageEvent<unknown>;
    for (const fn of [...this.msgListeners]) fn(ev);
  }

  addEventListener(type: string, listener: (ev: never) => void): void {
    if (type === "message") this.msgListeners.add(listener as (ev: MessageEvent<unknown>) => void);
  }

  removeEventListener(type: string, listener: (ev: never) => void): void {
    if (type === "message") this.msgListeners.delete(listener as (ev: MessageEvent<unknown>) => void);
  }

  start(): void {}
  close(): void {}
  terminate(): void {}
}

function countJsonParses<T>(fn: () => Promise<T>): Promise<{ readonly result: T; readonly parseCalls: number }> {
  const origParse = JSON.parse;
  let parseCalls = 0;
  JSON.parse = ((text: string, reviver?: (this: unknown, key: string, value: unknown) => unknown) => {
    parseCalls += 1;
    return origParse.call(JSON, text, reviver);
  }) as typeof JSON.parse;
  return fn()
    .then((result) => ({ result, parseCalls }))
    .finally(() => {
      JSON.parse = origParse;
    });
}

const FRONTEND = {
  outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false,
  observer_last_run_speed: "1x", observer_drawer_open: false,
  observer_auto_pause: { preset: "balanced", spoiler_safe_duels: true },
  map_traveler_filter: { mortal: "off", observer: "off" }, observer_map_lens: "sect_realms",
  outliner_pins_structured: [], focus_baselines_structured: [], first_steps_dismissed: false, first_steps_done: [],
};

const SAMPLE_HUD_SUMMARY: PlayerHudSummaryView = {
  person_id: "p42",
  name: "Hàn Lập",
  nickname: "Thất Huyền Tán Tu",
  alive: true,
  age: 34,
  lifespan_max: 120,
  realm_index: 1,
  realm_name: "Foundation Establishment",
  stage: 1,
  level: 14,
  tu_vi: 420,
  tu_vi_req: 1000,
  tu_vi_rate_season: 65,
  dan_doc: 12,
  tam_ma: 8,
  hp_ratio: 0.85,
  hp_cur: 850,
  hp_max: 1000,
  balance_lt: 2450,
  combat_rating: 312,
  sect_id: "s1",
  sect_name: "Thiên Xu Các",
  sect_rank: "inner_disciple",
  sect_contribution: 185,
  location_id: "l17",
  location_name: "Hoàng Phong Cốc",
  sex: "m",
  portrait_path: "/assets/portraits/cast/han_lap.webp",
  can_breakthrough: false,
  unspent_dao_points: 3,
  free_respec_tokens: 1,
};

type HudSummaryMode =
  | "supported"
  | "transport_unsupported"
  | "wire_unsupported"
  | "sim_fault"
  | "not_found_domain"
  | "legacy_bad_request";

class SessionFakeHost implements PortGameClient {
  readonly transport: "wasm-worker" | "electron";
  readonly isDisposed = false;
  readonly views: ViewReq["kind"][] = [];
  readonly commands: Command[] = [];
  hudMode: HudSummaryMode = "supported";
  formationIssue = false;
  year = 200;
  season = 1;
  nextTurnReport: { readonly year: number; readonly season: number; readonly seasonsElapsed: number } | null = null;
  nextLoadCalendar: { readonly year: number; readonly season: number } | null = null;
  nextRollbackCalendar: { readonly year: number; readonly season: number } | null = null;
  summaryGate: (() => Promise<void>) | null = null;
  characterDetailGate: (() => Promise<void>) | null = null;
  private counter = 0;

  constructor(transport: "wasm-worker" | "electron" = "wasm-worker") {
    this.transport = transport;
  }

  count(kind: ViewReq["kind"]): number {
    return this.views.filter((v) => v === kind).length;
  }

  async post(envelope: CommandEnvelope, _options?: PostOptions): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as WireRequest;
    const rev = ++this.counter;
    if (req.kind === "command") {
      this.commands.push(req.command);
      if (req.command.kind === "save_to_slot") {
        return this.ok({ kind: "save_snapshot", ttd2_base64: "VFREMg==", raw_len: 4 }, rev);
      }
      if (req.command.kind === "delete_save_slot") {
        return this.ok({ kind: "action_ack", action: "delete_save_slot", message: "ok", state_hash: "1", audio_cues: [] }, rev);
      }
      if (req.command.kind === "run_turn_verb") {
        const rep = this.nextTurnReport ?? { year: this.year, season: this.season + 1, seasonsElapsed: 1 };
        this.year = rep.year;
        this.season = rep.season;
        return this.ok(
          {
            kind: "season_report",
            year: rep.year,
            season: rep.season,
            rng_state: "99",
            state_hash: String(rev),
            money_gap: 0,
            blocker: null,
            highlights: [],
            audio_cues: [],
            observer_pause_events: [],
            turn_receipt: {
              verb: "cultivate",
              seasons_elapsed: rep.seasonsElapsed,
              requested_seasons: 40,
              stop_reason: "completed",
              random_events_enabled: true,
              summary: "ok",
            },
          },
          rev,
        );
      }
      if (req.command.kind === "load_ttd2" && this.nextLoadCalendar !== null) {
        this.year = this.nextLoadCalendar.year;
        this.season = this.nextLoadCalendar.season;
      }
      if (req.command.kind === "rollback_divine_checkpoint" && this.nextRollbackCalendar !== null) {
        this.year = this.nextRollbackCalendar.year;
        this.season = this.nextRollbackCalendar.season;
      }
      return this.ok({ kind: "action_ack", action: req.command.kind, message: "ok", state_hash: "1", audio_cues: [] }, rev);
    }

    this.views.push(req.view.kind);
    if (req.view.kind === "player_hud_summary") {
      if (this.hudMode === "transport_unsupported") {
        return { ok: false, error: { code: "invalid_command", message: "unknown variant `player_hud_summary`" } };
      }
      if (this.hudMode === "legacy_bad_request") {
        const err: SimErrorWithDomain = {
          code: "invalid_command",
          domainCode: "bad_request",
          message: "unknown variant `player_hud_summary`, expected one of `hud_summary`",
        };
        return { ok: false, error: err };
      }
      if (this.hudMode === "not_found_domain") {
        const err: SimErrorWithDomain = {
          code: "invalid_command",
          domainCode: "not_found",
          message: "no character available in WorldDb",
        };
        return { ok: false, error: err };
      }
      if (this.hudMode === "wire_unsupported") {
        return this.ok(
          { kind: "error", error: { code: "invalid_command", message: "unknown variant `player_hud_summary`" } },
          rev,
        );
      }
      if (this.hudMode === "sim_fault") {
        return { ok: false, error: { code: "sim_fault", message: "Boom." } };
      }
      return this.ok({ kind: "player_hud_summary", ...SAMPLE_HUD_SUMMARY }, rev);
    }
    if (req.view.kind === "character_detail") {
      if (this.characterDetailGate !== null) await this.characterDetailGate();
      return this.ok(
        {
          kind: "character_detail",
          ...projectPlayerHudSummaryToCharacterView(SAMPLE_HUD_SUMMARY),
          name: "Hàn Lập (Full)",
        },
        rev,
      );
    }
    if (req.view.kind === "world_summary") {
      if (this.summaryGate !== null) await this.summaryGate();
      return this.ok(
        {
          kind: "world_summary",
          year: this.year,
          season: this.season,
          living_count: 5000,
          dead_count: 100,
          total_people: 5100,
          item_count: 200,
          sect_count: 20,
          province_count: 80,
          place_count: 120,
          tie_count: 500,
          event_count: 10,
          player_id: "p42",
          player_balance: 2450,
          money_ledger_gap: 0,
          sim_hash: "12345",
          frontend: FRONTEND,
          data_loaded: true,
          active_json_count: 10_000,
          player_at_war: false,
          in_calamity: false,
          observer_mode: false,
          playthrough_status: "active",
          retreat_wake_on_event: true,
          retreat_wake_on_season_cap: true,
          retreat_max_seasons: 20,
          advisor: {
            ripe_herb_count: 0,
            alchemy_ready: false,
            unspent_dao_points: 0,
            claim_box_count: 0,
            active_auction_count: 0,
            sect_duty_available: false,
            urgent_quest_count: 0,
            injured: false,
            beast_ready_count: 0,
            formation_issue: this.formationIssue,
            abode_upkeep_shortfall: false,
            unequipped_gear_slot: false,
            great_project_pending: false,
            tribulation_ready: false,
          },
        },
        rev,
      );
    }
    if (req.view.kind === "settings") {
      return this.ok({ kind: "settings", locale: "en" }, rev);
    }
    if (req.view.kind === "map_snapshot") {
      return this.ok(
        {
          kind: "map_snapshot",
          year: this.year,
          season: this.season,
          lens: "sect_realms",
          provinces: [],
          places: [],
          travelers: [],
          player_tile: null,
          abode_tile: null,
          outliner_items: [],
          sect_labels: [],
          region_labels: [],
        },
        rev,
      );
    }
    return this.ok({ kind: req.view.kind, rows: [], total: 0 }, rev);
  }

  step(): Promise<never> {
    return Promise.reject(new Error("unused"));
  }
  cancel(): Promise<never> {
    return Promise.reject(new Error("unused"));
  }
  async dispose(): Promise<void> {}

  private ok(payload: unknown, revision: number): Reply {
    return { ok: true, revision, simHash: "12345", rngState: "99", payloadJson: JSON.stringify(payload) };
  }
}

const mounted: MountedTree[] = [];
async function mount(node: Parameters<typeof mountTree>[0]): Promise<MountedTree> {
  const tree = await mountTree(node);
  mounted.push(tree);
  return tree;
}

afterEach(async () => {
  for (const tree of mounted.splice(0)) tree.unmount();
  await settle(15);
  clearViewCache();
  runtime.resetWindowRuntimeState();
  delete (globalThis as Record<string, unknown>)["__t147Client"];
});

describe("T-147 — Transferable rawBytes RPC fast path & single JSON.parse", () => {
  it("WasmWorkerGameClient activates rawBytes + Transferable buffers while ElectronGameClient preserves Desktop IPC framing", async () => {
    const workerEp = new RecordingWorkerEndpoint();
    let viewBytesCalls = 0;
    let handleBytesCalls = 0;
    let postCalls = 0;
    let lastErr = false;
    let curSeason = 2;
    const mockSim: RawBytesSimHostLike = {
      post(b) {
        postCalls += 1;
        return b;
      },
      view_bytes() {
        viewBytesCalls += 1;
        lastErr = false;
        return enc.encode(
          JSON.stringify({ kind: "world_summary", year: 200, season: 2, sim_hash: "777888", rng_state: "55" }),
        );
      },
      handle_bytes() {
        handleBytesCalls += 1;
        lastErr = false;
        curSeason = 3;
        return enc.encode(
          JSON.stringify({ kind: "season_report", year: 200, season: 3, state_hash: "999000", rng_state: "56" }),
        );
      },
      last_reply_was_error: () => lastErr,
      current_season: () => curSeason,
    };

    let workerRev = 0;
    let workerSeason = 1;
    const workerTransfers: Transferable[][] = [];
    workerEp.onSend = (msg) => {
      const req = msg as SimPortWireRequest;
      if (req.op !== "post") return;
      assert.equal(req.rawBytes, true, "WasmWorkerGameClient must send rawBytes: true");
      const isCmd = req.cmd.kind === "command";
      const out = executeRawBytesPost(mockSim, req.bytes!, isCmd, false, workerRev, workerSeason, null);
      workerRev = out.revision;
      workerSeason = out.season;
      workerTransfers.push(out.transfer);
      workerEp.emit({
        op: "post",
        reqId: req.reqId,
        replyBytes: out.view,
        revision: out.revision,
        isError: out.isError,
      });
    };

    const wasmClient = new WasmWorkerGameClient({ workerFactory: () => workerEp });
    try {
      // 1. View request: worker uses view_bytes(), 0 parses in worker, 0 parses in PortRpcSession, 1 parse in caller.
      const { result: viewReply, parseCalls: viewParses } = await countJsonParses(async () => {
        const reply = await wasmClient.post(
          makeWireEnvelope({ kind: "view", view: { kind: "world_summary" }, locale: "en" }, "en"),
        );
        assert.equal(reply.ok, true);
        if (!reply.ok) throw new Error("unreachable");
        assert.equal(reply.simHash, "777888");
        assert.equal(reply.rngState, "55");
        assert.equal(reply.revision, 0);
        return parseWireReply(reply.payloadJson);
      });
      assert.equal(viewReply.kind, "world_summary");
      assert.equal(viewParses, 1, "entire worker -> main-thread view round-trip must invoke JSON.parse exactly once");
      assert.equal(viewBytesCalls, 1);
      assert.equal(handleBytesCalls, 0);
      assert.equal(postCalls, 0);
      assert.equal(workerEp.sent[0]?.transfer?.length, 1, "outgoing request bytes must be transferred");
      assert.equal(workerTransfers[0]?.length, 1, "worker reply buffer must be transferred");

      // 2. Command request: worker uses handle_bytes(), increments revision, updates season, single JSON.parse total.
      const { result: cmdReply, parseCalls: cmdParses } = await countJsonParses(async () => {
        const reply = await wasmClient.post(
          makeWireEnvelope({ kind: "command", command: { kind: "pass_season", observer_only: false }, locale: "en" }, "en"),
        );
        assert.equal(reply.ok, true);
        if (!reply.ok) throw new Error("unreachable");
        assert.equal(reply.revision, 1);
        assert.equal(reply.simHash, "999000");
        assert.equal(reply.rngState, "56");
        return parseWireReply(reply.payloadJson);
      });
      assert.equal(cmdReply.kind, "season_report");
      assert.equal(cmdParses, 1, "entire worker -> main-thread command round-trip must invoke JSON.parse exactly once");
      assert.equal(handleBytesCalls, 1);
      assert.equal(workerSeason, 3);
    } finally {
      await wasmClient.dispose();
    }

    // 3. ElectronGameClient disables allowTransfer & rawBytes so Desktop IPC stays 100% compatible.
    const ch = new MessageChannel();
    const seenOnElectron: Array<Record<string, unknown>> = [];
    ch.port2.start();
    ch.port2.addEventListener("message", (ev: MessageEvent<unknown>) => {
      const data = ev.data as Record<string, unknown>;
      seenOnElectron.push(data);
      if (data["op"] === "post") {
        ch.port2.postMessage({
          op: "post",
          reqId: data["reqId"],
          reply: { ok: true, revision: 7, simHash: "11", rngState: "22", payloadJson: JSON.stringify({ kind: "pong", state_hash: "11", protocol: "1", nonce: null }) },
        });
      } else if (data["op"] === "dispose") {
        ch.port2.postMessage({ op: "dispose", reqId: data["reqId"], ok: true });
      }
    });
    const electronClient = ElectronGameClient.fromPort(ch.port1);
    try {
      const res = await electronClient.post(
        makeWireEnvelope({ kind: "command", command: { kind: "ping", nonce: "e1" }, locale: "en" }, "en"),
      );
      assert.equal(res.ok, true);
      if (res.ok) assert.equal(res.revision, 7);
      assert.equal(seenOnElectron[0]?.["rawBytes"], undefined, "ElectronGameClient must not force rawBytes over Desktop IPC");
    } finally {
      await electronClient.dispose();
      ch.port2.close();
    }
  });

  it("never neuters WASM linear memory or parent buffers when preparing Transferable reply bytes", () => {
    // 1. Subarray backed by a simulated wasm.memory.buffer MUST be copied before transfer.
    const wasmMem = new WebAssembly.Memory({ initial: 1 });
    const wasmSlice = new Uint8Array(wasmMem.buffer, 64, 16);
    wasmSlice.set(enc.encode('{"kind":"pong"}').subarray(0, 16));
    const safeFromWasm = prepareTransferableBytes(wasmSlice, wasmMem.buffer);
    assert.notEqual(safeFromWasm.view.buffer, wasmMem.buffer, "must copy bytes backed by wasm.memory.buffer");
    assert.equal(safeFromWasm.transfer[0], safeFromWasm.view.buffer);
    assert.equal(wasmMem.buffer.byteLength, 65_536, "wasm.memory.buffer must remain intact and un-neutered");

    // 2. Full-length view directly aliasing wasm.memory.buffer MUST still be copied.
    const fullWasmView = new Uint8Array(wasmMem.buffer);
    const safeFromFullWasm = prepareTransferableBytes(fullWasmView, wasmMem.buffer);
    assert.notEqual(safeFromFullWasm.view.buffer, wasmMem.buffer);

    // 3. Subarray of a larger non-WASM ArrayBuffer MUST be copied so parent buffer is not neutered.
    const parent = new Uint8Array(128);
    const sub = parent.subarray(16, 32);
    const safeFromSub = prepareTransferableBytes(sub, wasmMem.buffer);
    assert.notEqual(safeFromSub.view.buffer, parent.buffer);
    assert.equal(safeFromSub.view.byteLength, 16);

    // 4. Standalone exact Uint8Array (not wasm.memory.buffer) transfers zero-copy.
    const standalone = enc.encode('{"kind":"pong"}');
    const zeroCopy = prepareTransferableBytes(standalone, wasmMem.buffer);
    assert.equal(zeroCopy.view, standalone);
    assert.equal(zeroCopy.transfer[0], standalone.buffer);
  });

  it("handles rawBytes errors, legacy reply fallback, and mock hosts without view_bytes/last_reply_was_error", async () => {
    // Error reply normalizes domainCode and does not bump revision.
    const errSim: RawBytesSimHostLike = {
      post: () => enc.encode(JSON.stringify({ kind: "error", error: { code: "event_waiting", message: "Resolve event" } })),
    };
    const errOut = executeRawBytesPost(errSim, enc.encode("{}"), true, false, 4, 2, null);
    assert.equal(errOut.isError, true);
    assert.equal(errOut.revision, 4, "error reply must not increment worker revision");
    assert.equal(isRawReplyErrorPrefix(errOut.view), true);

    const decodedErr = decodeRawPostReplyBytes(errOut.view, { revision: errOut.revision, isError: errOut.isError });
    assert.equal(decodedErr.ok, false);
    if (!decodedErr.ok) {
      assert.equal(decodedErr.error.code, "invalid_command");
      assert.equal((decodedErr.error as { domainCode?: string }).domainCode, "event_waiting");
    }

    // Legacy mock endpoint returning `{ reply }` instead of `{ replyBytes }` still works cleanly.
    const ep = new RecordingWorkerEndpoint();
    const session = new PortRpcSession(ep);
    ep.onSend = (msg) => {
      const req = msg as SimPortWireRequest;
      if (req.op === "post") {
        ep.emit({
          op: "post",
          reqId: req.reqId,
          reply: { ok: true, revision: 9, simHash: "abc", rngState: "1", payloadJson: JSON.stringify({ kind: "pong" }) },
        });
      }
    };
    const legacyRes = await session.post(
      makeWireEnvelope({ kind: "command", command: { kind: "ping", nonce: null }, locale: "en" }, "en"),
    );
    assert.equal(legacyRes.ok, true);
    if (legacyRes.ok) assert.equal(legacyRes.revision, 9);
    await session.dispose({ waitForAck: false });
  });

  it("integrates live rebuilt sim-wasm WasmSimHost through executeRawBytesPost -> decodeRawPostReplyBytes with 1 JSON.parse", async () => {
    const pkgDir = path.join(V2_ROOT, "edge/sim-wasm/pkg");
    const jsPath = path.join(pkgDir, "sim_wasm.js");
    const wasmPath = path.join(pkgDir, "sim_wasm_bg.wasm");
    if (!fs.existsSync(jsPath) || !fs.existsSync(wasmPath)) {
      return;
    }
    const wasmMod = (await import(pathToFileURL(jsPath).href)) as {
      initSync: (arg: { readonly module: Uint8Array }) => { readonly memory: WebAssembly.Memory };
      WasmSimHost: new (seed?: string) => RawBytesSimHostLike & { free(): void };
    };
    const exports = wasmMod.initSync({ module: fs.readFileSync(wasmPath) });
    const host = new wasmMod.WasmSimHost("20261223");
    try {
      const reqBytes = enc.encode(JSON.stringify({ kind: "view", view: { kind: "world_summary" }, locale: "en" }));
      const { result, parseCalls } = await countJsonParses(async () => {
        const out = executeRawBytesPost(host, reqBytes, false, false, 0, 0, exports.memory.buffer);
        assert.equal(out.isError, false);
        assert.notEqual(out.view.buffer, exports.memory.buffer, "must never transfer live WASM memory");
        const reply = decodeRawPostReplyBytes(out.view, { revision: out.revision, isError: out.isError });
        assert.equal(reply.ok, true);
        if (!reply.ok) throw new Error("expected ok reply");
        return parseWireReply(reply.payloadJson);
      });
      assert.equal(result.kind, "world_summary");
      assert.equal(parseCalls, 1, "live WasmSimHost -> decodeRawPostReplyBytes -> parseWireReply must parse JSON once");
    } finally {
      host.free();
    }
  });
});

describe("T-147 — Lightweight player_hud_summary HUD vitals polling & graceful fallback", () => {
  async function mountHudSession(
    host: SessionFakeHost,
    opts?: { readonly includeFullCharacterDetail?: boolean },
  ): Promise<() => ReturnType<typeof useWorldSession>> {
    (globalThis as Record<string, unknown>)["__t147Client"] = host;
    let latest: ReturnType<typeof useWorldSession> | null = null;
    const Probe = (): null => {
      latest = useWorldSession(opts);
      return null;
    };
    await mount(createElement(Probe));
    await until(() => latest !== null && latest.summary !== null && !latest.busy, "session boot");
    return () => {
      assert.ok(latest !== null);
      return latest;
    };
  }

  it("polls player_hud_summary (never character_detail) on boot and sim ticks, projecting all HUD vitals accurately", async () => {
    const host = new SessionFakeHost("wasm-worker");
    const session = await mountHudSession(host);
    await until(() => session().playerView !== null && session().playerViewSettled, "player hud settled");

    assert.equal(host.count("player_hud_summary"), 1, "boot must fetch lightweight player_hud_summary");
    assert.equal(host.count("character_detail"), 0, "routine HUD polling must never fetch heavy character_detail");

    const pv = session().playerView!;
    assert.equal(pv.person_id, "p42");
    assert.equal(pv.name, "Hàn Lập");
    assert.equal(pv.balance_lt, 2450);
    assert.equal(pv.combat_rating, 312);
    assert.equal(pv.sect_id, "s1");
    assert.equal(pv.sect_contribution, 185);
    assert.equal(pv.hp_ratio, 0.85);
    assert.equal(pv.stats.find((s) => s.key === "sect_contribution")?.total, 185);
    assert.equal(pv.stats.find((s) => s.key === "tu_vi_req")?.total, 1000);
    assert.equal(pv.stats.find((s) => s.key === "tu_vi_rate_season")?.total, 65);

    const cult = formatCultivationHud(pv, [], "en");
    assert.equal(cult.pct, 42);
    assert.equal(cult.rateText, "+6.5%/season");

    const rawHud = session().playerHudSummary;
    assert.notEqual(rawHud, null);
    assert.equal(rawHud?.unspent_dao_points, 3);
    assert.equal(rawHud?.free_respec_tokens, 1);

    // Simulation bump refreshes player_hud_summary without ever touching character_detail.
    session().bumpRevision("sim");
    await until(() => host.count("player_hud_summary") === 2, "sim tick refresh");
    await settle(25);
    assert.equal(host.count("character_detail"), 0);
  });

  it("gracefully falls back to character_detail when a mock/legacy host lacks player_hud_summary", async () => {
    for (const mode of ["transport_unsupported", "wire_unsupported"] as const) {
      const host = new SessionFakeHost("wasm-worker");
      host.hudMode = mode;
      const session = await mountHudSession(host);
      await until(() => session().playerView !== null && session().playerViewSettled, `fallback (${mode})`);
      assert.equal(host.count("player_hud_summary"), 1);
      assert.equal(host.count("character_detail"), 1, `host mode ${mode} must fall back to character_detail`);
      assert.equal(session().playerView?.name, "Hàn Lập (Full)");
      assert.equal(session().contextValue.viewError, null, "successful fallback must not surface a viewError");
      for (const tree of mounted.splice(0)) tree.unmount();
      await settle(10);
      clearViewCache();
      runtime.resetWindowRuntimeState();
    }
  });

  it("loads full character_detail on demand when opted in, and surfaces genuine sim_fault without spurious fallback", async () => {
    const optInHost = new SessionFakeHost("wasm-worker");
    const optInSession = await mountHudSession(optInHost, { includeFullCharacterDetail: true });
    await until(() => optInSession().playerView !== null, "opt-in full detail");
    assert.equal(optInHost.count("player_hud_summary"), 0);
    assert.equal(optInHost.count("character_detail"), 1);
    assert.equal(optInSession().playerView?.name, "Hàn Lập (Full)");

    for (const tree of mounted.splice(0)) tree.unmount();
    await settle(10);
    clearViewCache();
    runtime.resetWindowRuntimeState();

    // Genuine sim_fault must surface viewError and NOT fall back to character_detail.
    const faultHost = new SessionFakeHost("wasm-worker");
    faultHost.hudMode = "sim_fault";
    const faultSession = await mountHudSession(faultHost);
    await until(() => faultSession().contextValue.viewError !== null, "sim_fault surfaced");
    assert.equal(faultHost.count("character_detail"), 0);
    assert.equal(isUnsupportedHudSummaryError({ code: "sim_fault", message: "Boom." } as SimError), false);
    assert.equal(isUnsupportedHudSummaryError({ code: "invalid_command", message: "unknown" } as SimError), true);

    const decodedDirect = decodePlayerHudReply(JSON.stringify({ kind: "player_hud_summary", ...SAMPLE_HUD_SUMMARY }));
    assert.equal(decodedDirect.character.balance_lt, 2450);
    assert.equal(decodedDirect.hudSummary?.person_id, "p42");
  });
});

describe("T-058 / CL-02 — Multi-season run_turn_verb OPFS autosave & RPC timeout", () => {
  it("promotes run_turn_verb to >= 120s timeout in resolveRpcTimeoutMs and PortRpcSession.post", async () => {
    assert.ok(HEAVY_COMMAND_RPC_TIMEOUT_MS >= 120_000);
    assert.ok(resolveRpcTimeoutMs("run_turn_verb", undefined) >= 120_000);
    assert.equal(resolveRpcTimeoutMs("run_turn_verb", 5_000), 5_000);

    const ep = new RecordingWorkerEndpoint();
    const session = new PortRpcSession(ep, { defaultTimeoutMs: 40 });
    ep.onSend = (msg) => {
      const req = msg as SimPortWireRequest;
      if (req.op === "post" && req.commandKind === "run_turn_verb") {
        setTimeout(() => {
          const bytes = enc.encode(
            JSON.stringify({ kind: "season_report", year: 210, season: 1, state_hash: "1", rng_state: "1" }),
          );
          ep.emit({ op: "post", reqId: req.reqId, replyBytes: bytes, revision: 1, isError: false });
        }, 75);
      }
    };
    const res = await session.post(
      makeWireEnvelope(
        {
          kind: "command",
          command: { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 40, target_id: "until_something_matters" },
          locale: "en",
        },
        "en",
      ),
    );
    assert.equal(res.ok, true, "40-season run_turn_verb must not hit 40ms default RPC timeout");
    await session.dispose({ waitForAck: false });
  });

  it("stepWebAutosaveCounter triggers on 4-season interval and multi-season year boundaries without firing on 0-season blocks", () => {
    assert.equal(WEB_AUTOSAVE_INTERVAL_SEASONS, 4);
    const y200s1 = { year: 200, season: 1, seed: "7" };

    // Single-season cadence: ticks 1, 2, 3 -> false; tick 4 -> true & resets to 0.
    let ticks = 0;
    for (let i = 1; i <= 3; i += 1) {
      const s = stepWebAutosaveCounter(ticks, { year: 200, season: i - 1, seed: "7" }, 200, i, 1);
      assert.equal(s.shouldAutosave, false);
      ticks = s.nextTicks;
    }
    const fourth = stepWebAutosaveCounter(ticks, { year: 200, season: 3, seed: "7" }, 201, 0, 1);
    assert.equal(fourth.shouldAutosave, true);
    assert.equal(fourth.nextTicks, 0);

    // 40-season Cultivate-Until-Wake in one RPC triggers cleanly.
    const forty = stepWebAutosaveCounter(0, y200s1, 210, 1, 40);
    assert.equal(forty.elapsedSeasons, 40);
    assert.equal(forty.shouldAutosave, true);
    assert.equal(forty.nextTicks, 0);

    // 2-season run crossing calendar year boundary (Y200 S3 -> Y201 S1) triggers cleanly.
    const crossYear = stepWebAutosaveCounter(0, { year: 200, season: 3, seed: "7" }, 201, 1, 2);
    assert.equal(crossYear.shouldAutosave, true);
    assert.equal(crossYear.nextTicks, 0);

    // Fallback to calendar delta when turn_receipt is omitted.
    assert.equal(computeElapsedSeasonsForAutosave({ year: 200, season: 1, seed: "7" }, 202, 3, null), 10);

    // Immediately blocked 0-season run does NOT fire autosave or mutate ticks.
    const blocked = stepWebAutosaveCounter(2, y200s1, 200, 1, 0);
    assert.equal(blocked.elapsedSeasons, 0);
    assert.equal(blocked.shouldAutosave, false);
    assert.equal(blocked.nextTicks, 2);
  });

  it("triggers rotating Web OPFS autosave when multi-season run_turn_verb crosses an autosave boundary in useWorldSession", async () => {
    const storageMap = new Map<string, string>();
    const prevStorageDesc = Object.getOwnPropertyDescriptor(globalThis.window, "localStorage");
    Object.defineProperty(globalThis.window, "localStorage", {
      configurable: true,
      writable: true,
      value: {
        getItem: (k: string) => storageMap.get(k) ?? null,
        setItem: (k: string, v: string) => { storageMap.set(k, v); },
        removeItem: (k: string) => { storageMap.delete(k); },
      },
    });

    try {
      const host = new SessionFakeHost("wasm-worker");
      (globalThis as Record<string, unknown>)["__t147Client"] = host;
      let latest: ReturnType<typeof useWorldSession> | null = null;
      const Probe = (): null => {
        latest = useWorldSession();
        return null;
      };
      await mount(createElement(Probe));
      await until(() => latest !== null && latest.summary !== null && !latest.busy, "web session ready");

      // 1. 10-season Cultivate-Until-Wake (Y200 S1 -> Y202 S3) triggers autosave_1 with Y202.
      host.nextTurnReport = { year: 202, season: 3, seasonsElapsed: 10 };
      const r1 = await latest!.postCommand({
        kind: "run_turn_verb",
        verb: { kind: "cultivate" },
        count: 0,
        target_id: "until_something_matters",
      });
      assert.equal(r1.kind, "season_report");
      await until(
        () => host.commands.some((c) => c.kind === "save_to_slot" && c.slot_id === "autosave_1"),
        "autosave_1 after 10-season cultivate",
      );
      const save1 = host.commands.find((c) => c.kind === "save_to_slot" && c.slot_id === "autosave_1");
      assert.ok(save1 !== undefined && save1.kind === "save_to_slot");
      assert.equal(save1.label, "Autosave Y202");

      // 2. 40-season Retreat (Y202 S3 -> Y212 S3) rotates cleanly to autosave_2 with Y212.
      host.nextTurnReport = { year: 212, season: 3, seasonsElapsed: 40 };
      const r2 = await latest!.postCommand({
        kind: "run_turn_verb",
        verb: { kind: "closed_door" },
        count: 40,
        target_id: null,
      });
      assert.equal(r2.kind, "season_report");
      await until(
        () => host.commands.some((c) => c.kind === "save_to_slot" && c.slot_id === "autosave_2"),
        "autosave_2 after 40-season retreat",
      );
      const save2 = host.commands.find((c) => c.kind === "save_to_slot" && c.slot_id === "autosave_2");
      assert.ok(save2 !== undefined && save2.kind === "save_to_slot");
      assert.equal(save2.label, "Autosave Y212");

      // Verify exactly 2 autosaves were written (not 12+ redundant saves per season).
      const totalSaves = host.commands.filter((c) => c.kind === "save_to_slot").length;
      assert.equal(totalSaves, 2);
    } finally {
      if (prevStorageDesc !== undefined) {
        Object.defineProperty(globalThis.window, "localStorage", prevStorageDesc);
      } else {
        Reflect.deleteProperty(globalThis.window, "localStorage");
      }
    }
  });
});

describe("Wave 4B Step-3 regressions (RC-W4BT147-01..07)", () => {
  it("RC-W4BT147-01 (P0-1): live sim-wasm view_bytes transparently falls back to handle_bytes on locale_override_requires_post & command_requires_post with exact revision accounting", async () => {
    const pkgDir = path.join(V2_ROOT, "edge/sim-wasm/pkg");
    const jsPath = path.join(pkgDir, "sim_wasm.js");
    const wasmPath = path.join(pkgDir, "sim_wasm_bg.wasm");
    assert.ok(fs.existsSync(jsPath) && fs.existsSync(wasmPath), "rebuilt sim-wasm pkg must exist");

    const wasmMod = (await import(pathToFileURL(jsPath).href)) as {
      initSync: (arg: { readonly module: Uint8Array }) => { readonly memory: WebAssembly.Memory };
      WasmSimHost: new (seed?: string) => RawBytesSimHostLike & { free(): void };
    };
    const exports = wasmMod.initSync({ module: fs.readFileSync(wasmPath) });
    const host = new wasmMod.WasmSimHost("20261223");
    const memGetter = () => exports.memory.buffer;
    try {
      // 1. Switch host settings locale to Vietnamese (`vi`).
      const setViBytes = enc.encode(
        JSON.stringify({ kind: "command", command: { kind: "update_settings", settings: { locale: "vi" } }, locale: "vi" }),
      );
      const setViOut = executeRawBytesPost(host, setViBytes, true, false, 0, 1, memGetter);
      assert.equal(setViOut.isError, false);
      assert.equal(setViOut.revision, 1);

      // 2. Query `save_slots` with hardcoded `locale: "en"` via view_bytes path (must fall back without bumping revision).
      const saveSlotsBytes = enc.encode(JSON.stringify({ kind: "view", view: { kind: "save_slots" }, locale: "en" }));
      const { result: slotsParsed, parseCalls: slotsParses } = await countJsonParses(async () => {
        const out = executeRawBytesPost(host, saveSlotsBytes, false, false, setViOut.revision, setViOut.season, memGetter);
        assert.equal(out.isError, false, "locale_override_requires_post on save_slots must transparently retry via handle_bytes");
        assert.equal(out.revision, 1, "locale_override_requires_post fallback must NOT bump worker revision");
        const reply = decodeRawPostReplyBytes(out.view, { revision: out.revision, isError: out.isError });
        assert.equal(reply.ok, true);
        if (!reply.ok) throw new Error("expected ok save_slots reply");
        return parseWireReply(reply.payloadJson);
      });
      assert.equal(slotsParsed.kind, "save_slots");
      if (slotsParsed.kind === "save_slots") {
        assert.equal(slotsParsed.active_seed, "20261223");
      }
      assert.equal(slotsParses, 1, "single JSON.parse total across fallback");

      // 3. Query `world_summary` with hardcoded `locale: "en"` via view_bytes path.
      const sumBytes = enc.encode(JSON.stringify({ kind: "view", view: { kind: "world_summary" }, locale: "en" }));
      const { result: sumParsed, parseCalls: sumParses } = await countJsonParses(async () => {
        const out = executeRawBytesPost(host, sumBytes, false, false, 1, setViOut.season, memGetter);
        assert.equal(out.isError, false, "locale_override_requires_post on world_summary must transparently retry via handle_bytes");
        assert.equal(out.revision, 1, "world_summary fallback must NOT bump worker revision");
        const reply = decodeRawPostReplyBytes(out.view, { revision: out.revision, isError: out.isError });
        assert.equal(reply.ok, true);
        if (!reply.ok) throw new Error("expected ok world_summary reply");
        return parseWireReply(reply.payloadJson);
      });
      assert.equal(sumParsed.kind, "world_summary");
      assert.equal(sumParses, 1);

      // 4. Host settings locale must remain `vi` after temporary per-request `en` override.
      const settingsBytes = enc.encode(JSON.stringify({ kind: "view", view: { kind: "settings" }, locale: null }));
      const settingsOut = executeRawBytesPost(host, settingsBytes, false, false, 1, setViOut.season, memGetter);
      assert.equal(settingsOut.isError, false);
      const settingsReply = decodeRawPostReplyBytes(settingsOut.view, { revision: settingsOut.revision, isError: settingsOut.isError });
      assert.equal(settingsReply.ok, true);
      if (settingsReply.ok) {
        const parsedSettings = parseWireReply(settingsReply.payloadJson);
        assert.equal(parsedSettings.kind, "settings");
        if (parsedSettings.kind === "settings") assert.equal(parsedSettings.locale, "vi");
      }

      // 5. Misclassified command (`isCommand: false`) hits `command_requires_post`, retries via handle_bytes, and MUST bump revision.
      const muteCmdBytes = enc.encode(
        JSON.stringify({ kind: "command", command: { kind: "update_settings", settings: { audio_mute: true } }, locale: null }),
      );
      const { result: muteParsed, parseCalls: muteParses } = await countJsonParses(async () => {
        const out = executeRawBytesPost(host, muteCmdBytes, false, false, 1, setViOut.season, memGetter);
        assert.equal(out.isError, false, "command_requires_post must transparently retry via handle_bytes");
        assert.equal(out.revision, 2, "command_requires_post fallback MUST bump worker revision");
        const reply = decodeRawPostReplyBytes(out.view, { revision: out.revision, isError: out.isError });
        assert.equal(reply.ok, true);
        if (!reply.ok) throw new Error("expected ok settings reply");
        return parseWireReply(reply.payloadJson);
      });
      assert.equal(muteParsed.kind, "settings");
      assert.equal(muteParses, 1);
    } finally {
      host.free();
    }
  });

  it("RC-W4BT147-02 (P1-1): Alert #12 (advisor-formation) fires via WorldSummaryView.advisor.formation_issue with 0 character_detail RPCs and memoized playerView identity", async () => {
    const host = new SessionFakeHost("wasm-worker");
    host.formationIssue = true;
    // Delay world_summary slightly to ensure order-independent merge regardless of fetch settle order.
    let releaseSummary: (() => void) | null = null;
    let gateUsed = false;
    host.summaryGate = () => {
      if (gateUsed) return Promise.resolve();
      gateUsed = true;
      return new Promise<void>((resolve) => {
        releaseSummary = resolve;
      });
    };

    (globalThis as Record<string, unknown>)["__t147Client"] = host;
    let latest: ReturnType<typeof useWorldSession> | null = null;
    const Probe = (): null => {
      latest = useWorldSession();
      return null;
    };
    await mount(createElement(Probe));
    await until(() => releaseSummary !== null, "world_summary reached gate");
    releaseSummary!();
    await until(() => latest !== null && latest.playerView !== null && latest.playerViewSettled, "playerView settled");

    assert.equal(host.count("player_hud_summary"), 1);
    assert.equal(host.count("character_detail"), 0, "must not query character_detail for Alert #12");

    const alertsOn = buildGameplayAdvisorAlerts("en", latest!.playerView, {});
    const formationAlert = alertsOn.find((a) => a.id === "advisor-formation");
    assert.ok(formationAlert !== undefined, "Alert #12 advisor-formation must fire when advisor.formation_issue is true");
    assert.equal(formationAlert.severity, "warning");
    assert.equal(formationAlert.targetWindow, "fight");

    // Unrelated shell re-render must preserve referential identity of playerView (prevents 6-RPC storm).
    const prevPlayerView = latest!.playerView;
    latest!.setProvinceOffset(10);
    await settle(15);
    assert.equal(latest!.provinceOffset, 10);
    assert.equal(latest!.playerView, prevPlayerView, "playerView reference must stay memo-stable across unrelated renders");

    // Clearing advisor.formation_issue removes Alert #12 on next sim tick.
    host.formationIssue = false;
    latest!.bumpRevision("sim");
    await until(() => host.count("player_hud_summary") === 2 && latest!.playerViewSettled, "formation issue cleared");
    const alertsOff = buildGameplayAdvisorAlerts("en", latest!.playerView, {});
    assert.equal(
      alertsOff.some((a) => a.id === "advisor-formation"),
      false,
      "advisor-formation must clear when advisor.formation_issue becomes false",
    );
  });

  it("RC-W4BT147-03 (P1-2): tight domain-error classification + per-client latching across sim ticks with zero playerView null-flash", async () => {
    // 3A. Domain errors must never be misclassified as unsupported view.
    assert.equal(
      isUnsupportedHudSummaryError({
        code: "invalid_command",
        domainCode: "not_found",
        message: "no character available in WorldDb",
      } as SimErrorWithDomain),
      false,
    );
    assert.equal(
      isUnsupportedHudSummaryError({
        code: "invalid_command",
        domainCode: "not_found",
        message: "unknown person p42",
      } as SimErrorWithDomain),
      false,
    );
    assert.equal(
      isUnsupportedHudSummaryError({
        code: "invalid_command",
        domainCode: "locale_override_requires_post",
        message: "Locale override on view_bytes requires post().",
      } as SimErrorWithDomain),
      false,
    );
    assert.equal(
      isUnsupportedHudSummaryError({
        code: "invalid_command",
        domainCode: "bad_request",
        message: "missing field `locale`",
      } as SimErrorWithDomain),
      false,
    );
    assert.equal(
      isUnsupportedHudSummaryError({
        code: "invalid_command",
        domainCode: "bad_request",
        message: "unknown variant `player_hud_summary`, expected one of `hud_summary`",
      } as SimErrorWithDomain),
      true,
    );

    // decodePlayerHudReply must NOT tag wire `not_found` containing "unknown" as unsupported.
    assert.throws(
      () => decodePlayerHudReply(JSON.stringify({ kind: "error", error: { code: "not_found", message: "unknown person p42" } })),
      (err: unknown) =>
        err instanceof Error &&
        !err.message.startsWith(UNSUPPORTED_HUD_SUMMARY_TAG) &&
        err.message === "unknown person p42",
    );

    // Mounted session with `not_found` domain error surfaces viewError and NEVER falls back to character_detail.
    const notFoundHost = new SessionFakeHost("wasm-worker");
    notFoundHost.hudMode = "not_found_domain";
    (globalThis as Record<string, unknown>)["__t147Client"] = notFoundHost;
    let nfSession: ReturnType<typeof useWorldSession> | null = null;
    const NfProbe = (): null => {
      nfSession = useWorldSession();
      return null;
    };
    await mount(createElement(NfProbe));
    await until(() => nfSession !== null && nfSession.contextValue.viewError !== null, "not_found surfaced");
    assert.equal(notFoundHost.count("character_detail"), 0, "domain not_found must not trigger character_detail fallback");

    for (const tree of mounted.splice(0)) tree.unmount();
    await settle(10);
    clearViewCache();
    runtime.resetWindowRuntimeState();

    // 3B. Legacy host returning `bad_request` + "unknown variant `player_hud_summary`" latches per client with zero null-flash.
    const legacyHost = new SessionFakeHost("wasm-worker");
    legacyHost.hudMode = "legacy_bad_request";
    (globalThis as Record<string, unknown>)["__t147Client"] = legacyHost;
    let legSession: ReturnType<typeof useWorldSession> | null = null;
    let settledOnce = false;
    let observedNullAfterSettle = false;
    const LegacyProbe = (): null => {
      legSession = useWorldSession();
      if (settledOnce && legSession.playerView === null) {
        observedNullAfterSettle = true;
      }
      return null;
    };
    await mount(createElement(LegacyProbe));
    await until(() => legSession !== null && legSession.playerView !== null && legSession.playerViewSettled, "legacy fallback settled");
    settledOnce = true;
    assert.equal(legacyHost.count("player_hud_summary"), 1);
    assert.equal(legacyHost.count("character_detail"), 1);

    // Gate the 2nd character_detail fetch, bump sim revision, and verify zero null-flash and zero player_hud_summary re-probes.
    let releaseChar2: (() => void) | null = null;
    legacyHost.characterDetailGate = () =>
      new Promise<void>((resolve) => {
        releaseChar2 = resolve;
      });
    legSession!.bumpRevision("sim");
    await until(() => releaseChar2 !== null, "tick-2 character_detail in flight");
    await settle(10);
    assert.notEqual(legSession!.playerView, null, "playerView must remain populated while tick-2 character_detail is pending");
    assert.equal(observedNullAfterSettle, false, "playerView must never flash null across sim ticks after latching");
    assert.equal(legacyHost.count("player_hud_summary"), 1, "latched client must never re-probe player_hud_summary");

    releaseChar2!();
    legacyHost.characterDetailGate = null;
    await until(() => legSession!.playerViewSettled && legacyHost.count("character_detail") === 2, "tick-2 settled");
    assert.equal(legacyHost.count("player_hud_summary"), 1);
    assert.equal(legacyHost.count("character_detail"), 2);
  });

  it("RC-W4BT147-04 (P1-3): stale summary render never clobbers summaryMetaRef before queued autosave, and load_ttd2/rollback reset calendar guard", async () => {
    const storageMap = new Map<string, string>();
    const prevStorageDesc = Object.getOwnPropertyDescriptor(globalThis.window, "localStorage");
    Object.defineProperty(globalThis.window, "localStorage", {
      configurable: true,
      writable: true,
      value: {
        getItem: (k: string) => storageMap.get(k) ?? null,
        setItem: (k: string, v: string) => { storageMap.set(k, v); },
        removeItem: (k: string) => { storageMap.delete(k); },
      },
    });

    const prevFetch = globalThis.fetch;
    globalThis.fetch = async (input) => {
      const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
      if (url.includes("/assets/data/")) {
        return new Response("{}", { status: 200, headers: { "content-type": "application/json" } });
      }
      return new Response(null, { status: 404 });
    };

    try {
      const host = new SessionFakeHost("wasm-worker");
      (globalThis as Record<string, unknown>)["__t147Client"] = host;
      let latest: ReturnType<typeof useWorldSession> | null = null;
      const Probe = (): null => {
        latest = useWorldSession();
        return null;
      };
      await mount(createElement(Probe));
      await until(() => latest !== null && latest.summary !== null && !latest.busy, "session ready");

      // 4A. Hold post-turn world_summary gated so React renders with stale Y200 summary before queued autosave runs.
      const gateRef: { release: (() => void) | null } = { release: null };
      host.summaryGate = () =>
        new Promise<void>((resolve) => {
          gateRef.release = resolve;
        });
      host.nextTurnReport = { year: 202, season: 3, seasonsElapsed: 10 };
      const r1 = await latest!.postCommand({
        kind: "run_turn_verb",
        verb: { kind: "cultivate" },
        count: 0,
        target_id: "until_something_matters",
      });
      assert.equal(r1.kind, "season_report");

      // Wait for autosave_1 WHILE world_summary is still gated (isStale === true, summary.year === 200).
      await until(
        () => host.commands.some((c) => c.kind === "save_to_slot" && c.slot_id === "autosave_1"),
        "autosave_1 fired while world_summary stale",
      );
      const save1 = host.commands.find((c) => c.kind === "save_to_slot" && c.slot_id === "autosave_1");
      assert.ok(save1 !== undefined && save1.kind === "save_to_slot");
      assert.equal(save1.label, "Autosave Y202", "stale Y200 summary render must not clobber Y202 autosave label");

      host.summaryGate = null;
      gateRef.release?.();
      await until(() => latest!.summary?.year === 202 && !latest!.busy, "Y202 summary settled");

      // 4B. World-switch `load_ttd2` resets summaryMetaMinAbsRef so earlier Y150 world hydrates and crosses year boundary cleanly.
      host.nextLoadCalendar = { year: 150, season: 3 };
      const loadReply = await latest!.postCommand({ kind: "load_ttd2", base64_bytes: "VFREMg==" });
      assert.equal(loadReply.kind, "action_ack", "load_ttd2 must succeed");
      await until(() => latest!.summary?.year === 150 && latest!.playerViewSettled, "Y150 world settled");

      host.nextTurnReport = { year: 151, season: 1, seasonsElapsed: 2 };
      const turnAfterLoad = await latest!.postCommand({ kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 2, target_id: null });
      assert.equal(turnAfterLoad.kind, "season_report");
      await until(
        () => host.commands.some((c) => c.kind === "save_to_slot" && c.label === "Autosave Y151"),
        "autosave after load_ttd2 switch + 2-season year crossing",
      );

      // Lifecycle `rollback_divine_checkpoint` MUST also reset summaryMetaMinAbsRef so Y140 hydrates and crosses year boundary cleanly.
      host.nextRollbackCalendar = { year: 140, season: 3 };
      const rbReply = await latest!.postCommand({ kind: "rollback_divine_checkpoint" });
      assert.equal(rbReply.kind, "action_ack", "rollback_divine_checkpoint must succeed");
      await until(() => latest!.summary?.year === 140 && latest!.playerViewSettled, "Y140 rollback settled");

      host.nextTurnReport = { year: 141, season: 1, seasonsElapsed: 2 };
      const turnAfterRb = await latest!.postCommand({ kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 2, target_id: null });
      assert.equal(turnAfterRb.kind, "season_report");
      await until(
        () => host.commands.some((c) => c.kind === "save_to_slot" && c.label === "Autosave Y141"),
        "autosave after lifecycle rollback + 2-season year crossing",
      );
    } finally {
      globalThis.fetch = prevFetch;
      if (prevStorageDesc !== undefined) {
        Object.defineProperty(globalThis.window, "localStorage", prevStorageDesc);
      } else {
        Reflect.deleteProperty(globalThis.window, "localStorage");
      }
    }
  });

  it("RC-W4BT147-05 (P2-1): executeRawBytesPost resolves wasmMemory.buffer getter AFTER handle_bytes across WebAssembly.Memory.grow()", () => {
    const mem = new WebAssembly.Memory({ initial: 1, maximum: 4 });
    const sim: RawBytesSimHostLike = {
      post: () => enc.encode('{"kind":"pong"}'),
      handle_bytes: () => {
        mem.grow(1);
        const fullView = new Uint8Array(mem.buffer);
        fullView.set(enc.encode('{"kind":"pong"}'), 0);
        return fullView;
      },
      last_reply_was_error: () => false,
    };
    const out = executeRawBytesPost(
      sim,
      enc.encode('{"kind":"command","command":{"kind":"ping"}}'),
      true,
      true,
      0,
      0,
      () => mem.buffer,
    );
    assert.equal(mem.buffer.byteLength, 131_072);
    assert.notEqual(out.view.buffer, mem.buffer, "must copy full view backed by newly grown wasm.memory.buffer");
  });

  it("RC-W4BT147-06 (P2-2): decodeRawPostReplyBytes ignores nested GodModeStateView state_hash and extracts ActionAck state_hash beyond 2048 B without spoof match", () => {
    // 1. GodModeStateView embeds nested checkpoint `state_hash`; top-level simHash & rngState must stay "0".
    const godModeJson = JSON.stringify({
      kind: "god_mode_state",
      enabled: true,
      checkpoints: [{ slot_id: "cp1", year: 200, season: 1, state_hash: "987654321012345" }],
    });
    const godDecoded = decodeRawPostReplyBytes(enc.encode(godModeJson), { revision: 3, isError: false });
    assert.equal(godDecoded.ok, true);
    if (godDecoded.ok) {
      assert.equal(godDecoded.simHash, "0", "nested checkpoint state_hash must never leak into GodModeStateView simHash");
      assert.equal(godDecoded.rngState, "0");
    }

    // 2. ActionAck with >2048 B message containing escaped spoof + >512 B craft_outcome places real state_hash in the middle.
    const bigMessage = `${"x".repeat(2400)} "state_hash":"spoof" ${"y".repeat(120)}`;
    const bigCraftOutcome = { summary: "z".repeat(1000) };
    const ackJson = JSON.stringify({
      kind: "action_ack",
      action: "craft",
      message: bigMessage,
      state_hash: "555666777",
      audio_cues: [],
      craft_outcome: bigCraftOutcome,
    });
    const ackDecoded = decodeRawPostReplyBytes(enc.encode(ackJson), { revision: 4, isError: false });
    assert.equal(ackDecoded.ok, true);
    if (ackDecoded.ok) {
      assert.equal(ackDecoded.simHash, "555666777", "must extract real ActionAck state_hash past 2048 B without matching escaped spoof");
    }
  });

  it("RC-W4BT147-07 (NIT-1): executeAdvanceSeasonRpc forwards turn_receipt.seasons_elapsed to onMeta", async () => {
    for (const expectedElapsed of [4, 0] as const) {
      const seen: Array<{ readonly year: number; readonly season: number; readonly elapsed: number | null | undefined }> = [];
      const fakeClient = {
        transport: "wasm-worker" as const,
        isDisposed: false,
        async post(): Promise<Reply> {
          return {
            ok: true,
            revision: 1,
            simHash: "1",
            rngState: "1",
            payloadJson: JSON.stringify({
              kind: "season_report",
              year: 205,
              season: 2,
              rng_state: "1",
              state_hash: "1",
              money_gap: 0,
              blocker: null,
              highlights: [],
              audio_cues: [],
              observer_pause_events: [],
              turn_receipt: {
                verb: "cultivate",
                seasons_elapsed: expectedElapsed,
                requested_seasons: 4,
                stop_reason: "completed",
                random_events_enabled: true,
                summary: "ok",
              },
            }),
          };
        },
      };
      const outcome = await executeAdvanceSeasonRpc({
        client: fakeClient as never,
        command: { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 4, target_id: null },
        wireLocale: "en",
        activeLocale: "en",
        spoilerSafeDefault: true,
        isReconnecting: () => false,
        formatBlocker: () => null,
        txPaused: () => "Paused",
        onMeta: (year, season, seasonsElapsed) => {
          seen.push({ year, season, elapsed: seasonsElapsed });
        },
        onDirtyTick: () => undefined,
        onBumpRevision: () => undefined,
        onError: () => undefined,
        onStatus: () => undefined,
      });
      assert.equal(outcome, "ok");
      assert.deepEqual(seen, [{ year: 205, season: 2, elapsed: expectedElapsed }]);
    }
  });
});
