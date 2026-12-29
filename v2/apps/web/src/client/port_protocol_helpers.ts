/**
 * Shared wire constants, envelope encoding, and `SimError` normalization helpers
 * extracted from `port_protocol.ts` so both Electron `MessagePort` and Web WASM Worker
 * share one SSOT under 600 LOC.
 */

import type { Command, CommandEnvelope, Reply, ReplyErr, SimError } from "@ttd/bridge-types";

/** Default per-request RPC timeout when callers omit `timeoutMs`. */
export const DEFAULT_RPC_TIMEOUT_MS = 30_000;

/** Grace window while waiting for the transport to acknowledge `dispose`. */
export const DEFAULT_DISPOSE_TIMEOUT_MS = 1_000;

/** Canonical 10-command set that replaces the active world/player lifecycle and cancels active step runs (matches `sim-protocol.js`). */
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

/** Canonical read-only command names permitted during multi-step runs. */
export const READ_ONLY_COMMANDS: ReadonlySet<string> = new Set([
  "ping",
  "save_snapshot",
  "replay_spectator_fight",
]);

/** Canonical non-simulation UI commands permitted during multi-step runs. */
export const NON_SIM_UI_COMMANDS: ReadonlySet<string> = new Set([
  "update_settings",
  "update_frontend",
  "set_frontend_block",
]);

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
const COMMAND_KIND_PREFIX_RE = /"command"\s*:\s*\{\s*"kind"\s*:\s*"([^"]+)"/;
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

/** Decodes raw UTF-8 `replyBytes` frames (`rawBytes: true`) into a typed `Reply` (`RC8A-P3-11`). */
export function decodeRawPostReplyBytes(replyBytes: Uint8Array): Reply {
  try {
    const payloadJson = textDecoder.decode(replyBytes);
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
      revision: 0,
      simHash: typeof parsed["state_hash"] === "string" ? parsed["state_hash"] : "0",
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
