/**
 * Pure parsing and wire-error normalization helpers extracted from `wasm_worker.ts`.
 * Keeps `wasm_worker.ts` under 600 LOC and mirrors Electron's `sim-protocol.js`.
 */

import { isObjectRecord, type WireTransportError } from "./port_protocol_helpers.js";

const decoder = new TextDecoder();
const PREFIX_PEEK_BYTES = 512;
const SMALL_JSON_PARSE_LIMIT = 16 * 1024;
const COMMAND_KIND_PREFIX_RE =
  /^\s*\{\s*(?:"(?:kind|locale)"\s*:\s*(?:"[^"]*"|null)\s*,\s*)*"command"\s*:\s*\{\s*"kind"\s*:\s*"([^"]+)"/;
const COMMAND_KIND_TAIL_RE =
  /,\s*"kind"\s*:\s*"([^"]+)"\s*\}\s*(?:,\s*"(?:kind|locale)"\s*:\s*(?:"[^"]*"|null)\s*)*\}\s*$/;
const ENVELOPE_KIND_PREFIX_RE =
  /^\s*\{\s*(?:"locale"\s*:\s*(?:"[^"]*"|null)\s*,\s*)?"kind"\s*:\s*"(command|view)"/;
const ENVELOPE_KIND_TAIL_RE =
  /"kind"\s*:\s*"(command|view)"(?:\s*,\s*"locale"\s*:\s*(?:"[^"]*"|null))?\s*\}\s*$/;

function extractCommandKindBounded(head: string, tail: string | null): string | null {
  const hm = COMMAND_KIND_PREFIX_RE.exec(head);
  if (hm?.[1] !== undefined && hm[1].length > 0) {
    return hm[1];
  }
  const tm = COMMAND_KIND_TAIL_RE.exec(tail ?? head);
  if (tm?.[1] !== undefined && tm[1].length > 0) {
    return tm[1];
  }
  return null;
}

function extractMiscOp(cmdObj: unknown, inputBytes: Uint8Array, commandKind: string | null): string | null {
  if (commandKind !== "world_misc_op") return null;
  if (isObjectRecord(cmdObj)) {
    const inner = cmdObj["command"];
    if (isObjectRecord(inner) && typeof inner["op"] === "string") return inner["op"];
    if (typeof cmdObj["op"] === "string") return cmdObj["op"];
  }
  if (inputBytes.byteLength > 0 && inputBytes.byteLength <= SMALL_JSON_PARSE_LIMIT) {
    try {
      const parsed: unknown = JSON.parse(decoder.decode(inputBytes));
      if (isObjectRecord(parsed) && isObjectRecord(parsed["command"]) && typeof parsed["command"]["op"] === "string") {
        return parsed["command"]["op"];
      }
    } catch {
      return null;
    }
  }
  return null;
}
const STANDARD_SIM_ERROR_CODES: ReadonlySet<string> = new Set([
  "invalid_command",
  "busy",
  "sim_fault",
  "transport_closed",
  "aborted",
]);

/** Converts transferable buffer views into a `Uint8Array` view. */
export function toUint8Array(value: unknown): Uint8Array | null {
  if (value instanceof Uint8Array) {
    return new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
  }
  if (ArrayBuffer.isView(value)) {
    return new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
  }
  if (value instanceof ArrayBuffer) {
    return new Uint8Array(value);
  }
  return null;
}

/** Parses UTF-8 JSON bytes safely, returning `{ text: "", value: null }` on corrupt output. */
export function safeParseJson(bytes: Uint8Array): { text: string; value: Record<string, unknown> | null } {
  try {
    const text = decoder.decode(bytes);
    const parsed: unknown = JSON.parse(text);
    return { text, value: isObjectRecord(parsed) ? parsed : null };
  } catch {
    return { text: "", value: null };
  }
}

/** Extracts a readable error message from a parsed `SimHost` JSON error or fault reply. */
export function extractSimErrorMessage(value: Record<string, unknown> | null, fallback: string): string {
  if (value === null) {
    return fallback;
  }
  if (value["kind"] === "sim_fault") {
    return typeof value["reason"] === "string" && value["reason"].length > 0
      ? value["reason"]
      : "simulation fault";
  }
  const errObj = value["error"];
  if (isObjectRecord(errObj) && typeof errObj["message"] === "string" && errObj["message"].length > 0) {
    return errObj["message"];
  }
  return fallback;
}

/** Normalizes a WASM `error` or `sim_fault` reply identically to Electron `sim-protocol.js`. */
export function normalizeWasmWireError(value: Record<string, unknown>): WireTransportError {
  const kind = value["kind"];
  if (kind === "sim_fault") {
    return {
      code: "sim_fault",
      message: extractSimErrorMessage(value, "simulation fault"),
    };
  }
  const errObj = value["error"];
  const rawCode =
    isObjectRecord(errObj) && typeof errObj["code"] === "string" && errObj["code"].length > 0
      ? errObj["code"]
      : "invalid_command";
  const message = extractSimErrorMessage(value, "simulation error");
  if (STANDARD_SIM_ERROR_CODES.has(rawCode)) {
    return { code: rawCode, message };
  }
  return { code: "invalid_command", domainCode: rawCode, message };
}

/**
 * Classifies an incoming `post` frame using explicit `commandKind` hint first,
 * falling back strictly to a bounded 512-byte prefix/tail envelope check (never
 * scanning multi-megabyte `import_godot_json` or `load_game_data_files` payloads).
 */
export function readEnvelopeMeta(
  cmdObj: unknown,
  inputBytes: Uint8Array,
  hintCommandKind?: unknown,
): { readonly isCommand: boolean; readonly commandKind: string | null; readonly miscOp: string | null } {
  if (typeof hintCommandKind === "string" && hintCommandKind.length > 0) {
    return {
      isCommand: true,
      commandKind: hintCommandKind,
      miscOp: extractMiscOp(cmdObj, inputBytes, hintCommandKind),
    };
  }
  if (isObjectRecord(cmdObj) && typeof cmdObj["commandKind"] === "string" && cmdObj["commandKind"].length > 0) {
    const ck = cmdObj["commandKind"];
    return { isCommand: true, commandKind: ck, miscOp: extractMiscOp(cmdObj, inputBytes, ck) };
  }
  if (isObjectRecord(cmdObj) && (cmdObj["kind"] === "command" || cmdObj["kind"] === "view")) {
    if (cmdObj["kind"] !== "command") {
      return { isCommand: false, commandKind: null, miscOp: null };
    }
    const inner = cmdObj["command"];
    const directKind = isObjectRecord(inner) && typeof inner["kind"] === "string" ? inner["kind"] : null;
    if (directKind !== null) {
      return { isCommand: true, commandKind: directKind, miscOp: extractMiscOp(cmdObj, inputBytes, directKind) };
    }
    if (inputBytes.byteLength > 0) {
      const head = decoder.decode(inputBytes.subarray(0, Math.min(inputBytes.byteLength, PREFIX_PEEK_BYTES)));
      const tail =
        inputBytes.byteLength > PREFIX_PEEK_BYTES
          ? decoder.decode(inputBytes.subarray(Math.max(0, inputBytes.byteLength - PREFIX_PEEK_BYTES)))
          : null;
      const boundedKind = extractCommandKindBounded(head, tail);
      if (boundedKind !== null) {
        return { isCommand: true, commandKind: boundedKind, miscOp: extractMiscOp(cmdObj, inputBytes, boundedKind) };
      }
      if (inputBytes.byteLength <= SMALL_JSON_PARSE_LIMIT) {
        try {
          const parsed: unknown = JSON.parse(decoder.decode(inputBytes));
          if (
            isObjectRecord(parsed) &&
            isObjectRecord(parsed["command"]) &&
            typeof parsed["command"]["kind"] === "string"
          ) {
            const k = parsed["command"]["kind"];
            const op = typeof parsed["command"]["op"] === "string" ? parsed["command"]["op"] : null;
            return { isCommand: true, commandKind: k, miscOp: k === "world_misc_op" ? op : null };
          }
        } catch {
          // Handled downstream by SimHost.
        }
      }
    }
    return { isCommand: true, commandKind: null, miscOp: null };
  }
  if (inputBytes.byteLength === 0) {
    return { isCommand: false, commandKind: null, miscOp: null };
  }
  const head = decoder.decode(inputBytes.subarray(0, Math.min(inputBytes.byteLength, PREFIX_PEEK_BYTES)));
  const tail =
    inputBytes.byteLength > PREFIX_PEEK_BYTES
      ? decoder.decode(inputBytes.subarray(Math.max(0, inputBytes.byteLength - PREFIX_PEEK_BYTES)))
      : null;
  const envMatch = ENVELOPE_KIND_PREFIX_RE.exec(head);
  if (envMatch !== null) {
    if (envMatch[1] === "view") {
      return { isCommand: false, commandKind: null, miscOp: null };
    }
    const boundedKind = extractCommandKindBounded(head, tail);
    if (boundedKind !== null) {
      return { isCommand: true, commandKind: boundedKind, miscOp: extractMiscOp(cmdObj, inputBytes, boundedKind) };
    }
    if (inputBytes.byteLength > SMALL_JSON_PARSE_LIMIT) {
      return { isCommand: true, commandKind: null, miscOp: null };
    }
  } else if (inputBytes.byteLength > SMALL_JSON_PARSE_LIMIT) {
    // Bounded tail check only for the outer envelope kind — never regex-scan nested payload slugs.
    const tailStr = tail ?? head;
    const tailEnv = ENVELOPE_KIND_TAIL_RE.exec(tailStr);
    const isCommand = tailEnv?.[1] === "command";
    if (!isCommand) {
      return { isCommand: false, commandKind: null, miscOp: null };
    }
    const boundedKind = extractCommandKindBounded(head, tailStr);
    return { isCommand: true, commandKind: boundedKind, miscOp: extractMiscOp(cmdObj, inputBytes, boundedKind) };
  }
  try {
    const parsed: unknown = JSON.parse(decoder.decode(inputBytes));
    if (isObjectRecord(parsed)) {
      const isCommand = parsed["kind"] === "command";
      const inner = parsed["command"];
      const commandKind =
        isCommand && isObjectRecord(inner) && typeof inner["kind"] === "string"
          ? inner["kind"]
          : null;
      const miscOp =
        commandKind === "world_misc_op" && isObjectRecord(inner) && typeof inner["op"] === "string"
          ? inner["op"]
          : null;
      return { isCommand, commandKind, miscOp };
    }
  } catch {
    // Handled downstream by SimHost.
  }
  return { isCommand: false, commandKind: null, miscOp: null };
}
