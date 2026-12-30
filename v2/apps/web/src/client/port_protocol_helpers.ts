/**
 * Shared wire constants, envelope encoding, and `SimError` normalization helpers
 * extracted from `port_protocol.ts` so both Electron `MessagePort` and Web WASM Worker
 * share one SSOT under 600 LOC.
 */

import type { Command, CommandEnvelope, Reply, ReplyErr, SimError } from "@ttd/bridge-types";

/** Default per-request RPC timeout when callers omit `timeoutMs`. */
export const DEFAULT_RPC_TIMEOUT_MS = 30_000;

/** Extended RPC timeout for heavy worldgen/import commands (`new_game`, `import_godot_json`, `load_ttd2`, `load_game_data_files`). */
export const HEAVY_COMMAND_RPC_TIMEOUT_MS = 120_000;

/** Grace window while waiting for the transport to acknowledge `dispose` or `cancel`. */
export const DEFAULT_DISPOSE_TIMEOUT_MS = 1_000;

/** Commands whose cold WASM/worldgen execution legitimately exceeds the 30s interactive RPC timeout. */
export const EXTENDED_TIMEOUT_COMMANDS: ReadonlySet<Command["kind"]> = new Set([
  "new_game",
  "import_godot_json",
  "load_ttd2",
  "load_game_data_files",
]);

/** Resolves the effective RPC timeout for a `post` command when caller omits `timeoutMs`. */
export function resolveRpcTimeoutMs(
  commandKind: string | undefined,
  explicitTimeoutMs: number | undefined,
  defaultTimeoutMs = DEFAULT_RPC_TIMEOUT_MS,
): number {
  if (explicitTimeoutMs !== undefined) {
    return explicitTimeoutMs;
  }
  if (
    commandKind !== undefined &&
    (EXTENDED_TIMEOUT_COMMANDS.has(commandKind as Command["kind"]) ||
      commandKind === "run_turn_verb")
  ) {
    return Math.max(defaultTimeoutMs, HEAVY_COMMAND_RPC_TIMEOUT_MS);
  }
  return defaultTimeoutMs;
}

/** Canonical 11-command set that replaces the active world/player lifecycle and cancels active step runs (matches `sim-protocol.js`). */
export const WORLD_REPLACE_COMMANDS: ReadonlySet<Command["kind"]> = new Set([
  "new_game",
  "import_godot_json",
  "load_ttd2",
  "rollback_divine_checkpoint",
  "rollback_divine_checkpoint_slot",
  "succeed_life",
  "set_observer_mode",
  "end_playthrough",
  "finalize_sandbox_death",
  "possess_npc",
  "birth_into_evolved_era",
]);

/** `world_misc_op` operations that replace/end the active playthrough (`IC-W14-M3-02`). */
export const WORLD_REPLACE_MISC_OPS: ReadonlySet<string> = new Set([
  "retire_peacefully",
  "end_playthrough",
]);

/** Returns true if `command` replaces or ends the active world/playthrough lifecycle (`IC-W14-M3-02`). */
export function isWorldReplaceCommand(
  command: Command | { readonly kind?: unknown; readonly op?: unknown } | null | undefined,
): boolean {
  if (command === null || command === undefined || typeof command !== "object") {
    return false;
  }
  const kind = typeof command.kind === "string" ? command.kind : "";
  if (WORLD_REPLACE_COMMANDS.has(kind as Command["kind"])) {
    return true;
  }
  if (kind === "world_misc_op" && "op" in command && typeof command.op === "string") {
    return WORLD_REPLACE_MISC_OPS.has(command.op);
  }
  return false;
}

/** Canonical season-advancing command names (synced with `sim-protocol.js` & `Command.ts`). */
export const SEASON_ADVANCE_COMMANDS: ReadonlySet<Command["kind"]> = new Set([
  "pass_season",
  "run_turn_verb",
  "attempt_breakthrough",
  "meditate_heart_demon",
  "choose_tribulation_reward",
  "commit_perk",
  "way_apply",
  "resolve_event_choice",
  "choose_mercy",
]);

/** Canonical `abode_op` ops that advance seasons (synced with `sim-protocol.js`). */
export const ABODE_SEASON_OPS: ReadonlySet<string> = new Set([
  "formation_build",
  "open_abode",
  "build_work",
]);

/** Canonical world-replace commands whose resulting state is already on disk. */
export const LOAD_FROM_DISK_COMMANDS: ReadonlySet<Command["kind"]> = new Set(["load_ttd2"]);

/** Canonical read-only command names permitted during multi-step runs. */
export const READ_ONLY_COMMANDS: ReadonlySet<Command["kind"]> = new Set([
  "ping",
  "save_snapshot",
  "replay_spectator_fight",
]);

/** Canonical non-simulation UI commands permitted during multi-step runs. */
export const NON_SIM_UI_COMMANDS: ReadonlySet<Command["kind"]> = new Set([
  "update_settings",
  "update_frontend",
  "set_frontend_block",
]);

/** Checks whether `cmdKind` is a read-only command permitted during multi-step runs. */
export function isReadOnlyCommand(cmdKind: string | null | undefined): boolean {
  return typeof cmdKind === "string" && READ_ONLY_COMMANDS.has(cmdKind as Command["kind"]);
}

/** Checks whether `cmdKind` is a non-simulation UI command permitted during multi-step runs. */
export function isNonSimUiCommand(cmdKind: string | null | undefined): boolean {
  return typeof cmdKind === "string" && NON_SIM_UI_COMMANDS.has(cmdKind as Command["kind"]);
}

/** Canonical commands that do not dirty live world state (synced with `sim-protocol.js`). */
export const NON_WORLD_DIRTY_COMMANDS: ReadonlySet<Command["kind"]> = new Set([
  ...READ_ONLY_COMMANDS,
  ...NON_SIM_UI_COMMANDS,
  ...[...WORLD_REPLACE_COMMANDS].filter((k) => k !== "end_playthrough"),
  "load_from_slot",
  "load_game_data_files",
  "save_to_slot",
  "delete_save_slot",
]);

/** Returns true when `cmd` is a mutating simulation command that must honor cancel/mutation barriers. */
export function isMutatingSimCommand(
  cmd: CommandEnvelope,
  commandKind: string | undefined,
): boolean {
  if (cmd.kind !== "command") {
    return false;
  }
  if (commandKind === undefined) {
    return true;
  }
  return (
    !READ_ONLY_COMMANDS.has(commandKind as Command["kind"]) &&
    !NON_SIM_UI_COMMANDS.has(commandKind as Command["kind"])
  );
}

/** Awaits a barrier promise, resolving `false` early if `signal` aborts. */
export function awaitBarrierWithSignal(
  barrier: Promise<void>,
  signal: AbortSignal | undefined,
): Promise<boolean> {
  if (signal === undefined) {
    return barrier.then(() => true);
  }
  if (signal.aborted) {
    return Promise.resolve(false);
  }
  return new Promise<boolean>((resolve) => {
    let settled = false;
    const onAbort = (): void => {
      if (settled) return;
      settled = true;
      resolve(false);
    };
    signal.addEventListener("abort", onAbort, { once: true });
    void barrier.then(() => {
      if (settled) return;
      settled = true;
      signal.removeEventListener("abort", onAbort);
      resolve(!signal.aborted);
    });
  });
}

/** Wire error payload emitted by `sim-process.js` and `wasm_worker.ts`. */
export interface WireTransportError {
  readonly code?: string;
  readonly domainCode?: string;
  readonly message?: string;
}

/** Extended simulation error preserving backend domain error codes outside the 5 transport codes. */
export type SimErrorWithDomain = SimError & { readonly domainCode?: string };

const STANDARD_CODES: ReadonlySet<string> = new Set([
  "invalid_command",
  "busy",
  "sim_fault",
  "transport_closed",
  "aborted",
]);

const PREFIX_PEEK_BYTES = 512;
const SMALL_ENVELOPE_PARSE_LIMIT = 16 * 1024;
const COMMAND_KIND_PREFIX_RE =
  /^\s*\{\s*(?:"(?:kind|locale)"\s*:\s*(?:"[^"]*"|null)\s*,\s*)*"command"\s*:\s*\{\s*"kind"\s*:\s*"([^"]+)"/;
const COMMAND_KIND_TAIL_RE = /,\s*"kind"\s*:\s*"([^"]+)"\s*\}\s*(?:,\s*"(?:kind|locale)"\s*:\s*(?:"[^"]*"|null)\s*)*\}\s*$/;
const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

/** Checks whether an unknown value is a plain object record. */
export function isObjectRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null;
}

/**
 * Normalizes transport error codes onto `@ttd/bridge-types` `SimError["code"]`,
 * preserving `domainCode` for both Electron (`code: "invalid_command", domainCode`)
 * and WASM domain errors (classified as `"invalid_command"`, never `"sim_fault"`).
 */
export function normalizeSimError(raw: WireTransportError | undefined): SimErrorWithDomain {
  const code = raw?.code;
  const domainCode =
    typeof raw?.domainCode === "string" && raw.domainCode.length > 0
      ? raw.domainCode
      : undefined;
  const message =
    typeof raw?.message === "string" && raw.message.length > 0
      ? raw.message
      : "simulation transport error";
  if (code !== undefined && STANDARD_CODES.has(code)) {
    const stdCode = code as SimError["code"];
    return domainCode !== undefined ? { code: stdCode, message, domainCode } : { code: stdCode, message };
  }
  if (code === "cancelled") {
    return { code: "aborted", message, domainCode: domainCode ?? "cancelled" };
  }
  if (typeof code === "string" && code.length > 0) {
    return { code: "invalid_command", message, domainCode: domainCode ?? code };
  }
  return domainCode !== undefined ? { code: "sim_fault", message, domainCode } : { code: "sim_fault", message };
}

/** Encodes a `CommandEnvelope` identically to `sim-process.js` fallback encoding. */
export function encodeCommandFallback(cmd: unknown): Uint8Array {
  if (!isObjectRecord(cmd)) {
    return textEncoder.encode(
      JSON.stringify({ kind: "view", view: { kind: "hud_summary" }, locale: null }),
    );
  }
  if (cmd["kind"] === "command" || cmd["kind"] === "view") {
    return textEncoder.encode(JSON.stringify(cmd));
  }
  const kind = cmd["kind"];
  const locale = typeof cmd["locale"] === "string" ? cmd["locale"] : null;
  const command = kind === "ping" ? { kind: "ping", nonce: cmd["nonce"] ?? null } : cmd;
  return textEncoder.encode(JSON.stringify({ kind: "command", command, locale }));
}

/** Encodes a `CommandEnvelope` into UTF-8 JSON bytes, honoring explicit `payloadJson`. */
export function encodeCommandEnvelope(cmd: CommandEnvelope): Uint8Array {
  if (typeof cmd.payloadJson === "string" && cmd.payloadJson.length > 0) {
    return textEncoder.encode(cmd.payloadJson);
  }
  return encodeCommandFallback(cmd);
}

/** Extracts `command.kind` from an envelope or bounded 512-byte head/tail slices without scanning large payloads. */
export function extractCommandKindFromEnvelope(
  cmd: CommandEnvelope,
  bytes: Uint8Array,
): string | undefined {
  if (cmd.kind !== "command") {
    return undefined;
  }
  if (isObjectRecord(cmd)) {
    const inner = cmd["command"];
    if (isObjectRecord(inner) && typeof inner["kind"] === "string" && inner["kind"].length > 0) {
      return inner["kind"];
    }
  }
  if (bytes.byteLength > 0) {
    const head = textDecoder.decode(bytes.subarray(0, Math.min(bytes.byteLength, PREFIX_PEEK_BYTES)));
    const headMatch = COMMAND_KIND_PREFIX_RE.exec(head);
    if (headMatch?.[1] !== undefined && headMatch[1].length > 0) {
      return headMatch[1];
    }
    const tail =
      bytes.byteLength > PREFIX_PEEK_BYTES
        ? textDecoder.decode(bytes.subarray(Math.max(0, bytes.byteLength - PREFIX_PEEK_BYTES)))
        : head;
    const tailMatch = COMMAND_KIND_TAIL_RE.exec(tail);
    if (tailMatch?.[1] !== undefined && tailMatch[1].length > 0) {
      return tailMatch[1];
    }
    if (bytes.byteLength <= SMALL_ENVELOPE_PARSE_LIMIT) {
      try {
        const parsed: unknown = JSON.parse(textDecoder.decode(bytes));
        if (
          isObjectRecord(parsed) &&
          isObjectRecord(parsed["command"]) &&
          typeof parsed["command"]["kind"] === "string" &&
          parsed["command"]["kind"].length > 0
        ) {
          return parsed["command"]["kind"];
        }
      } catch {
        // Malformed JSON handled downstream by SimHost.
      }
    }
  }
  return undefined;
}

/** Extracts `command.op` for `world_misc_op` / `abode_op` without scanning large payloads. */
export function extractCommandOpFromEnvelope(
  cmd: CommandEnvelope,
  bytes: Uint8Array,
  commandKind: string | undefined,
): string | undefined {
  if (commandKind !== "world_misc_op" && commandKind !== "abode_op") {
    return undefined;
  }
  if (isObjectRecord(cmd)) {
    const inner = cmd["command"];
    if (isObjectRecord(inner) && typeof inner["op"] === "string" && inner["op"].length > 0) {
      return inner["op"];
    }
    if (typeof cmd["op"] === "string" && cmd["op"].length > 0) {
      return cmd["op"];
    }
  }
  if (bytes.byteLength > 0 && bytes.byteLength <= SMALL_ENVELOPE_PARSE_LIMIT) {
    try {
      const parsed: unknown = JSON.parse(textDecoder.decode(bytes));
      if (
        isObjectRecord(parsed) &&
        isObjectRecord(parsed["command"]) &&
        typeof parsed["command"]["op"] === "string" &&
        parsed["command"]["op"].length > 0
      ) {
        return parsed["command"]["op"];
      }
    } catch {
      // Malformed JSON handled downstream by SimHost.
    }
  }
  return undefined;
}

/** Extracts `state_hash ?? sim_hash` from a parsed SimHost reply (`WorldSummaryView` emits `sim_hash`). */
export function extractReplySimHash(value: Record<string, unknown>): string {
  const stateHash = value["state_hash"];
  if (typeof stateHash === "string" && stateHash.length > 0) {
    return stateHash;
  }
  const simHash = value["sim_hash"];
  if (typeof simHash === "string" && simHash.length > 0) {
    return simHash;
  }
  return "0";
}

/** Optional worker-supplied metadata accompanying a `rawBytes` reply frame (`T-147`). */
export interface RawPostReplyMeta {
  readonly revision?: number;
  readonly isError?: boolean;
}

const RAW_ERROR_HEAD_RE = /^\s*\{\s*"kind"\s*:\s*"(?:error|sim_fault)"/;
const RAW_ERROR_ANY_RE = /"kind"\s*:\s*"(?:error|sim_fault)"/;
const RAW_NON_ERROR_KIND_RE = /^\s*\{\s*"kind"\s*:\s*"(?!error"|sim_fault")[a-z0-9_]+"/;
const RAW_HEAD_KIND_RE = /^\s*\{\s*"kind"\s*:\s*"([a-z0-9_]+)"/;
const RAW_TAIL_KIND_RE = /,\s*"kind"\s*:\s*"([a-z0-9_]+)"\s*\}\s*$/;
const RAW_HASH_REPLY_KINDS: ReadonlySet<string> = new Set([
  "pong",
  "hud_summary",
  "season_report",
  "action_ack",
  "world_summary",
]);
const RAW_ACTION_ACK_FULL_SCAN_LIMIT = 65_536;
const RAW_STATE_HASH_RE = /(?:^|[{,])\s*"state_hash"\s*:\s*"([^"]+)"/;
const RAW_SIM_HASH_RE = /(?:^|[{,])\s*"sim_hash"\s*:\s*"([^"]+)"/;
const RAW_RNG_STATE_RE = /(?:^|[{,])\s*"rng_state"\s*:\s*"([^"]+)"/;

function looksLikeRawErrorJson(payloadJson: string): boolean {
  const head = payloadJson.slice(0, 256);
  if (RAW_ERROR_HEAD_RE.test(head)) return true;
  if (RAW_NON_ERROR_KIND_RE.test(head)) return false;
  if (RAW_ERROR_ANY_RE.test(head)) return true;
  if (payloadJson.length > 256) {
    return RAW_ERROR_ANY_RE.test(payloadJson.slice(-256));
  }
  return false;
}

function extractRawReplyField(payloadJson: string, re: RegExp, allowFullScan: boolean): string | null {
  const headMatch = re.exec(payloadJson.slice(0, 2048));
  if (headMatch?.[1] !== undefined && headMatch[1].length > 0) {
    return headMatch[1];
  }
  if (payloadJson.length > 2048) {
    const tailMatch = re.exec(payloadJson.slice(-512));
    if (tailMatch?.[1] !== undefined && tailMatch[1].length > 0) {
      return tailMatch[1];
    }
    if (allowFullScan) {
      const fullMatch = re.exec(payloadJson);
      if (fullMatch?.[1] !== undefined && fullMatch[1].length > 0) {
        return fullMatch[1];
      }
    }
  }
  return null;
}

/**
 * Decodes raw UTF-8 `replyBytes` frames (`rawBytes: true`) into a typed `Reply` (`RC8A-P3-11`, `T-147`).
 *
 * Non-error payloads skip `JSON.parse` so the caller performs the single JSON parse on the main thread.
 */
export function decodeRawPostReplyBytes(replyBytes: Uint8Array, meta?: RawPostReplyMeta): Reply {
  try {
    const payloadJson = textDecoder.decode(replyBytes);
    const trimmed = payloadJson.trim();
    if (trimmed.length < 2 || trimmed[0] !== "{" || trimmed[trimmed.length - 1] !== "}") {
      return makeReplyErr("sim_fault", "raw replyBytes did not decode to an object");
    }
    const revision =
      typeof meta?.revision === "number" && Number.isFinite(meta.revision) ? meta.revision : 0;
    const mustParseError =
      meta?.isError === true || (meta?.isError === undefined && looksLikeRawErrorJson(trimmed));
    if (!mustParseError) {
      const replyKind =
        RAW_HEAD_KIND_RE.exec(trimmed.slice(0, 64))?.[1] ??
        RAW_TAIL_KIND_RE.exec(trimmed.length > 128 ? trimmed.slice(-128) : trimmed)?.[1];
      if (replyKind === undefined || !RAW_HASH_REPLY_KINDS.has(replyKind)) {
        return { ok: true, revision, simHash: "0", rngState: "0", payloadJson };
      }
      const allowFullScan =
        replyKind === "action_ack" && payloadJson.length <= RAW_ACTION_ACK_FULL_SCAN_LIMIT;
      const simHash =
        extractRawReplyField(payloadJson, RAW_STATE_HASH_RE, allowFullScan) ??
        extractRawReplyField(payloadJson, RAW_SIM_HASH_RE, allowFullScan) ??
        "0";
      const rngState = extractRawReplyField(payloadJson, RAW_RNG_STATE_RE, allowFullScan) ?? "0";
      return { ok: true, revision, simHash, rngState, payloadJson };
    }
    const parsed: unknown = JSON.parse(payloadJson);
    if (!isObjectRecord(parsed)) {
      return makeReplyErr("sim_fault", "raw replyBytes did not decode to an object");
    }
    const kind = parsed["kind"];
    if (kind === "sim_fault") {
      const reason =
        typeof parsed["reason"] === "string" && parsed["reason"].length > 0
          ? parsed["reason"]
          : "simulation fault";
      return makeReplyErr("sim_fault", reason);
    }
    if (kind === "error") {
      const errObj = parsed["error"];
      if (isObjectRecord(errObj)) {
        const wireErr: WireTransportError = {
          ...(typeof errObj["code"] === "string" ? { code: errObj["code"] } : {}),
          ...(typeof errObj["domainCode"] === "string" ? { domainCode: errObj["domainCode"] } : {}),
          ...(typeof errObj["message"] === "string" ? { message: errObj["message"] } : {}),
        };
        return { ok: false, error: normalizeSimError(wireErr) };
      }
      return makeReplyErr("invalid_command", "simulation error");
    }
    return {
      ok: true,
      revision,
      simHash: extractReplySimHash(parsed),
      rngState: typeof parsed["rng_state"] === "string" ? parsed["rng_state"] : "0",
      payloadJson,
    };
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    return makeReplyErr("sim_fault", `failed to decode raw replyBytes: ${msg}`);
  }
}

/** Constructs a typed `ReplyErr` packet. */
export function makeReplyErr(code: SimError["code"], message: string, domainCode?: string): ReplyErr {
  const err: SimErrorWithDomain = domainCode !== undefined ? { code, message, domainCode } : { code, message };
  return { ok: false, error: err };
}

/** Validates an untrusted wire frame received from `sim-process.js` or `wasm_worker.ts`. */
export function isWireResponseFrame(value: unknown): boolean {
  if (!isObjectRecord(value)) return false;
  const op = value["op"];
  const reqId = value["reqId"];
  if (typeof reqId !== "number" || !Number.isFinite(reqId)) return false;
  if (op === "post") return isObjectRecord(value["reply"]) || value["replyBytes"] instanceof Uint8Array;
  if (op === "step" || op === "cancel") return isObjectRecord(value["reply"]);
  if (op === "step-progress") return typeof value["completedSteps"] === "number" && typeof value["season"] === "number";
  return op === "dispose" && value["ok"] === true;
}

/** Chains a new barrier gate onto `prev` so aborting a middle op never unblocks successors before `prev`. */
export function chainBarrierTail(
  prev: Promise<void> | null,
  gate: Promise<void>,
  onClear: (tail: Promise<void>) => void,
): { readonly tail: Promise<void>; readonly isPrevDone: () => boolean; readonly tryClear: () => void } {
  let prevDone = prev === null;
  if (prev !== null) void prev.then(() => { prevDone = true; });
  const tail = prev === null ? gate : Promise.all([prev, gate]).then(() => undefined);
  const tryClear = (): void => { onClear(tail); };
  void tail.finally(tryClear);
  return { tail, isPrevDone: () => prevDone, tryClear };
}

/** Builds a deduplicated `post` wire command envelope (stripping duplicate `payloadJson` once encoded). */
export function buildCompactWireCmd(
  cmd: CommandEnvelope,
  commandKind: string | undefined,
  commandOp: string | undefined,
): CommandEnvelope & { readonly commandKind?: string; readonly commandOp?: string } {
  if (typeof cmd.payloadJson === "string" && cmd.payloadJson.length > 0) {
    return {
      kind: cmd.kind,
      ...(cmd.locale !== undefined ? { locale: cmd.locale } : {}),
      ...(commandKind !== undefined ? { commandKind } : {}),
      ...(commandOp !== undefined ? { commandOp } : {}),
      payloadJson: "",
    };
  }
  if (commandKind !== undefined || commandOp !== undefined) {
    return {
      ...cmd,
      ...(commandKind !== undefined ? { commandKind } : {}),
      ...(commandOp !== undefined ? { commandOp } : {}),
    };
  }
  return cmd;
}
