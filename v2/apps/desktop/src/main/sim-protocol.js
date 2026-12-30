"use strict";

/**
 * Wire-protocol constants, envelope classification (with `commandKind` fast path +
 * bounded tail scan for `> 16 KiB` payloads), and `SimError` code normalization
 * shared by `sim-process.js`.
 */

const decoder = new TextDecoder();
const encoder = new TextEncoder();

// Canonical lifecycle set minus `load_from_slot` (RC15-6-26): Rust `lifecycle.rs` always answers it
// with `host_storage_required` and never replaces the world, so it must not flush an outgoing autosave.
const WORLD_REPLACE_COMMANDS = new Set([
  "new_game",
  "import_godot_json",
  "load_ttd2",
  "rollback_divine_checkpoint",
  "rollback_divine_checkpoint_slot",
  "succeed_life",
  "set_observer_mode",
  "possess_npc",
  "end_playthrough",
  "finalize_sandbox_death",
  "birth_into_evolved_era",
]);
const WORLD_REPLACE_MISC_OPS = new Set(["retire_peacefully", "end_playthrough"]);
// World replacements whose resulting world is already on disk: stay clean after the command.
// `end_playthrough` mutates retirement/karma/observer state in memory and MUST dirty the world (RC16-6-03).
const LOAD_FROM_DISK_COMMANDS = new Set(["load_ttd2"]);
const SEASON_ADVANCE_COMMANDS = new Set([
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
const ABODE_SEASON_OPS = new Set(["formation_build", "open_abode", "build_work"]);
const READ_ONLY_COMMANDS = new Set(["ping", "save_snapshot", "replay_spectator_fight"]);
const NON_SIM_UI_COMMANDS = new Set(["update_settings", "update_frontend", "set_frontend_block"]);
const NON_WORLD_DIRTY_COMMANDS = new Set([
  ...READ_ONLY_COMMANDS,
  ...NON_SIM_UI_COMMANDS,
  ...[...WORLD_REPLACE_COMMANDS].filter((k) => k !== "end_playthrough"),
  "load_from_slot",
  "load_game_data_files",
  "save_to_slot",
  "delete_save_slot",
]);
const STANDARD_SIM_ERROR_CODES = new Set([
  "invalid_command",
  "busy",
  "sim_fault",
  "transport_closed",
  "aborted",
]);

const SMALL_JSON_PARSE_LIMIT = 16 * 1024;
const PREFIX_PEEK_BYTES = 512;
const COMMAND_KIND_PREFIX_RE =
  /^\s*\{\s*(?:"(?:kind|locale)"\s*:\s*(?:"[^"]*"|null)\s*,\s*)*"command"\s*:\s*\{\s*"kind"\s*:\s*"([^"]+)"/;
const COMMAND_KIND_TRAILING_RE =
  /,\s*"kind"\s*:\s*"([^"]+)"\s*\}\s*(?:,\s*"(?:kind|locale)"\s*:\s*(?:"[^"]*"|null)\s*)*\}\s*$/;
const COMMAND_KIND_TAIL_PREFIX_RE =
  /"command"\s*:\s*\{\s*"kind"\s*:\s*"([^"]+)"[^}]*\}\s*(?:,\s*"(?:kind|locale)"\s*:\s*(?:"[^"]*"|null)\s*)*\}\s*$/;
const ENVELOPE_KIND_PREFIX_RE =
  /^\s*\{\s*(?:"locale"\s*:\s*(?:"[^"]*"|null)\s*,\s*)?"kind"\s*:\s*"(command|view)"/;
const ENVELOPE_KIND_TAIL_RE =
  /"kind"\s*:\s*"(command|view)"(?:\s*,\s*"locale"\s*:\s*(?:"[^"]*"|null))?\s*\}\s*$/;
const FAULT_PREFIX_RE = /^\s*\{\s*"kind"\s*:\s*"(sim_fault|error)"/;
const NON_FAULT_REPLY_KIND_RE =
  /"kind"\s*:\s*"(?:world_summary|hud_summary|season_report|save_snapshot|pong|action_ack|settings|frontend_state)"/;
const REPLY_SUMMARY_KIND_RE = /"kind"\s*:\s*"(?:world_summary|hud_summary|season_report)"/;
const REPLY_YEAR_PREFIX_RE = /"year"\s*:\s*(-?\d+)/;
const REPLY_SEASON_PREFIX_RE = /"season"\s*:\s*(\d+)/;
const ABODE_OP_SEASON_RE = /"op"\s*:\s*"(?:formation_build|open_abode|build_work)"/;
const SEASON_REPORT_KIND_RE = /"kind"\s*:\s*"season_report"/;
const WORLD_MISC_REPLACE_OP_RE = /"op"\s*:\s*"(?:retire_peacefully|end_playthrough)"/;

function toUint8Array(value) {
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

function encodeCommandFallback(cmd) {
  if (!cmd || typeof cmd !== "object") {
    return encoder.encode(
      JSON.stringify({ kind: "view", view: { kind: "hud_summary" }, locale: null }),
    );
  }
  if (cmd.kind === "command" || cmd.kind === "view") {
    return encoder.encode(JSON.stringify(cmd));
  }
  const wireReq = {
    kind: "command",
    command: cmd.kind === "ping" ? { kind: "ping", nonce: cmd.nonce ?? null } : cmd,
    locale: typeof cmd.locale === "string" ? cmd.locale : null,
  };
  return encoder.encode(JSON.stringify(wireReq));
}

function safeParseJson(bytes) {
  try {
    const text = decoder.decode(bytes);
    return { text, value: JSON.parse(text) };
  } catch {
    return { text: "", value: null };
  }
}

function scanTailForCommandKind(inputBytes) {
  const start = Math.max(0, inputBytes.byteLength - PREFIX_PEEK_BYTES);
  const tail = decoder.decode(inputBytes.subarray(start));
  const envMatch = ENVELOPE_KIND_TAIL_RE.exec(tail);
  const cmdMatch = COMMAND_KIND_TRAILING_RE.exec(tail) || COMMAND_KIND_TAIL_PREFIX_RE.exec(tail);
  return {
    envKind: envMatch ? envMatch[1] : null,
    cmdKind: cmdMatch ? cmdMatch[1] : null,
  };
}

function readEnvelopeMeta(cmdObj, inputBytes, hintCommandKind) {
  if (typeof hintCommandKind === "string" && hintCommandKind.length > 0) {
    return { isCommand: true, cmdKind: hintCommandKind };
  }
  if (cmdObj && typeof cmdObj.commandKind === "string" && cmdObj.commandKind.length > 0) {
    return { isCommand: true, cmdKind: cmdObj.commandKind };
  }
  if (
    cmdObj &&
    typeof cmdObj === "object" &&
    (cmdObj.kind === "command" || cmdObj.kind === "view")
  ) {
    if (cmdObj.kind !== "command") {
      return { isCommand: false, cmdKind: null };
    }
    const cmdKind =
      cmdObj.command && typeof cmdObj.command.kind === "string" ? cmdObj.command.kind : null;
    if (cmdKind !== null) {
      return { isCommand: true, cmdKind };
    }
    if (inputBytes && inputBytes.byteLength > 0) {
      const head = decoder.decode(
        inputBytes.subarray(0, Math.min(inputBytes.byteLength, PREFIX_PEEK_BYTES)),
      );
      const km = COMMAND_KIND_PREFIX_RE.exec(head);
      if (km) {
        return { isCommand: true, cmdKind: km[1] };
      }
      if (inputBytes.byteLength <= SMALL_JSON_PARSE_LIMIT) {
        try {
          const parsed = JSON.parse(decoder.decode(inputBytes));
          if (
            parsed &&
            typeof parsed === "object" &&
            parsed.command &&
            typeof parsed.command.kind === "string"
          ) {
            return { isCommand: true, cmdKind: parsed.command.kind };
          }
        } catch {
          // Handled downstream by SimHost.
        }
      } else {
        const tailInfo = scanTailForCommandKind(inputBytes);
        if (tailInfo.cmdKind !== null) {
          return { isCommand: true, cmdKind: tailInfo.cmdKind };
        }
      }
    }
    return { isCommand: true, cmdKind: null };
  }
  if (!inputBytes || inputBytes.byteLength === 0) {
    return { isCommand: false, cmdKind: null };
  }
  const head = decoder.decode(
    inputBytes.subarray(0, Math.min(inputBytes.byteLength, PREFIX_PEEK_BYTES)),
  );
  const envMatch = ENVELOPE_KIND_PREFIX_RE.exec(head);
  if (envMatch) {
    if (envMatch[1] === "view") {
      return { isCommand: false, cmdKind: null };
    }
    const km = COMMAND_KIND_PREFIX_RE.exec(head);
    if (km) {
      return { isCommand: true, cmdKind: km[1] };
    }
    if (inputBytes.byteLength > SMALL_JSON_PARSE_LIMIT) {
      const tailInfo = scanTailForCommandKind(inputBytes);
      return { isCommand: true, cmdKind: tailInfo.cmdKind };
    }
  } else if (inputBytes.byteLength > SMALL_JSON_PARSE_LIMIT) {
    const tailInfo = scanTailForCommandKind(inputBytes);
    if (tailInfo.envKind === "view") {
      return { isCommand: false, cmdKind: null };
    }
    if (tailInfo.envKind === "command") {
      const headCmd = COMMAND_KIND_PREFIX_RE.exec(head);
      return { isCommand: true, cmdKind: headCmd ? headCmd[1] : tailInfo.cmdKind };
    }
    return { isCommand: false, cmdKind: null };
  }
  try {
    const parsed = JSON.parse(decoder.decode(inputBytes));
    if (parsed && typeof parsed === "object") {
      const isCommand = parsed.kind === "command";
      const cmdKind =
        isCommand && parsed.command && typeof parsed.command.kind === "string"
          ? parsed.command.kind
          : null;
      return { isCommand, cmdKind };
    }
  } catch {
    // Unparseable JSON handled downstream by SimHost.
  }
  return { isCommand: false, cmdKind: null };
}

function shouldMarkWorldDirty(cmdKind) {
  return cmdKind === null || !NON_WORLD_DIRTY_COMMANDS.has(cmdKind);
}

/** `true` when a command mutates live world/session state and must trigger shutdown autosave. */
function isWorldDirtyingCommand(cmdKindOrObj, cmdObj, inputBytes) {
  if (cmdKindOrObj && typeof cmdKindOrObj === "object") {
    const inner = cmdKindOrObj.command && typeof cmdKindOrObj.command === "object"
      ? cmdKindOrObj.command
      : cmdKindOrObj;
    const kind = typeof inner.kind === "string"
      ? inner.kind
      : (typeof inner.type === "string" ? inner.type : null);
    return isWorldDirtyingCommand(kind, cmdKindOrObj, null);
  }
  const cmdKind = cmdKindOrObj ?? null;
  if (cmdKind === "world_misc_op") {
    const op = cmdObj && (cmdObj.commandOp ?? cmdObj.command?.op ?? cmdObj.op);
    if (op === "end_playthrough") {
      return true;
    }
    if (typeof op !== "string" && inputBytes && inputBytes.byteLength > 0) {
      const head = decoder.decode(
        inputBytes.subarray(0, Math.min(inputBytes.byteLength, PREFIX_PEEK_BYTES)),
      );
      if (WORLD_MISC_REPLACE_OP_RE.test(head)) {
        return true;
      }
    }
  }
  return shouldMarkWorldDirty(cmdKind);
}

function normalizeWireError(value) {
  if (value.kind === "sim_fault") {
    return {
      code: "sim_fault",
      message: String(value.reason || "simulation fault"),
    };
  }
  const message = String((value.error && value.error.message) || "simulation error");
  const rawCode =
    typeof (value.error && value.error.code) === "string" && value.error.code.length > 0
      ? value.error.code
      : "invalid_command";
  if (STANDARD_SIM_ERROR_CODES.has(rawCode)) {
    return { code: rawCode, message };
  }
  return {
    code: "invalid_command",
    domainCode: rawCode,
    message,
  };
}

function isWorldReplaceCommand(cmdKind, cmdObj, inputBytes) {
  if (cmdKind === null) {
    return false;
  }
  if (WORLD_REPLACE_COMMANDS.has(cmdKind)) {
    return true;
  }
  if (cmdKind !== "world_misc_op") {
    return false;
  }
  if (cmdObj && typeof cmdObj === "object") {
    if (typeof cmdObj.commandOp === "string" && cmdObj.commandOp.length > 0) {
      return WORLD_REPLACE_MISC_OPS.has(cmdObj.commandOp);
    }
    if (
      cmdObj.command &&
      typeof cmdObj.command === "object" &&
      typeof cmdObj.command.op === "string"
    ) {
      return WORLD_REPLACE_MISC_OPS.has(cmdObj.command.op);
    }
  }
  if (!inputBytes || inputBytes.byteLength === 0) {
    return false;
  }
  const head = decoder.decode(
    inputBytes.subarray(0, Math.min(inputBytes.byteLength, PREFIX_PEEK_BYTES)),
  );
  if (WORLD_MISC_REPLACE_OP_RE.test(head)) {
    return true;
  }
  if (inputBytes.byteLength <= SMALL_JSON_PARSE_LIMIT) {
    try {
      const parsed = JSON.parse(decoder.decode(inputBytes));
      return Boolean(
        parsed &&
          typeof parsed === "object" &&
          parsed.command &&
          typeof parsed.command.op === "string" &&
          WORLD_REPLACE_MISC_OPS.has(parsed.command.op),
      );
    } catch {
      return false;
    }
  }
  const tail = decoder.decode(
    inputBytes.subarray(Math.max(0, inputBytes.byteLength - PREFIX_PEEK_BYTES)),
  );
  return WORLD_MISC_REPLACE_OP_RE.test(tail);
}

/** `true` when a world-replacing command leaves the world identical to what is already on disk. */
function isCleanWorldReplace(cmdKind) {
  if (cmdKind && typeof cmdKind === "object") {
    const inner = cmdKind.command && typeof cmdKind.command === "object"
      ? cmdKind.command
      : cmdKind;
    const kind = typeof inner.kind === "string"
      ? inner.kind
      : (typeof inner.type === "string" ? inner.type : null);
    return LOAD_FROM_DISK_COMMANDS.has(kind);
  }
  return LOAD_FROM_DISK_COMMANDS.has(cmdKind);
}

function isSeasonAdvancingCommand(cmdKind, cmdObj, inputBytes) {
  if (cmdKind === null) {
    return false;
  }
  if (SEASON_ADVANCE_COMMANDS.has(cmdKind)) {
    return true;
  }
  if (cmdKind !== "abode_op") {
    return false;
  }
  if (cmdObj && typeof cmdObj === "object") {
    if (typeof cmdObj.commandOp === "string" && cmdObj.commandOp.length > 0) {
      return ABODE_SEASON_OPS.has(cmdObj.commandOp);
    }
    if (
      cmdObj.command &&
      typeof cmdObj.command === "object" &&
      typeof cmdObj.command.op === "string"
    ) {
      return ABODE_SEASON_OPS.has(cmdObj.command.op);
    }
  }
  if (!inputBytes || inputBytes.byteLength === 0) {
    return false;
  }
  const head = decoder.decode(
    inputBytes.subarray(0, Math.min(inputBytes.byteLength, PREFIX_PEEK_BYTES)),
  );
  if (ABODE_OP_SEASON_RE.test(head)) {
    return true;
  }
  if (inputBytes.byteLength <= SMALL_JSON_PARSE_LIMIT) {
    try {
      const parsed = JSON.parse(decoder.decode(inputBytes));
      return Boolean(
        parsed &&
          typeof parsed === "object" &&
          parsed.command &&
          typeof parsed.command.op === "string" &&
          ABODE_SEASON_OPS.has(parsed.command.op),
      );
    } catch {
      return false;
    }
  }
  const tail = decoder.decode(
    inputBytes.subarray(Math.max(0, inputBytes.byteLength - PREFIX_PEEK_BYTES)),
  );
  return ABODE_OP_SEASON_RE.test(tail);
}

/** Reads `state_hash ?? sim_hash` from a parsed SimHost reply (`WorldSummaryView` emits `sim_hash`). */
function extractReplySimHash(value) {
  if (!value || typeof value !== "object") {
    return "0";
  }
  if (typeof value.state_hash === "string" && value.state_hash.length > 0) {
    return value.state_hash;
  }
  if (typeof value.sim_hash === "string" && value.sim_hash.length > 0) {
    return value.sim_hash;
  }
  return "0";
}

function isSeasonReportReplyPrefix(replyPrefix) {
  return SEASON_REPORT_KIND_RE.test(replyPrefix);
}

function extractReplyYearSeasonFromPrefix(replyPrefix) {
  if (!REPLY_SUMMARY_KIND_RE.test(replyPrefix)) {
    return { year: null, season: null };
  }
  const ym = REPLY_YEAR_PREFIX_RE.exec(replyPrefix);
  const sm = REPLY_SEASON_PREFIX_RE.exec(replyPrefix);
  return {
    year: ym ? Number.parseInt(ym[1], 10) : null,
    season: sm ? Number.parseInt(sm[1], 10) : null,
  };
}

/** Season gap between two absolute season counters (1 when the reply carries no usable calendar). */
function computeSeasonDelta(prevAbs, year, season) {
  if (
    typeof year === "number" &&
    Number.isFinite(year) &&
    typeof season === "number" &&
    Number.isFinite(season)
  ) {
    const nextAbs = year * 4 + season;
    if (prevAbs !== null && nextAbs > prevAbs) {
      return nextAbs - prevAbs;
    }
  }
  return 1;
}

module.exports = {
  decoder,
  computeSeasonDelta,
  encoder,
  WORLD_REPLACE_COMMANDS,
  WORLD_REPLACE_MISC_OPS,
  SEASON_ADVANCE_COMMANDS,
  ABODE_SEASON_OPS,
  READ_ONLY_COMMANDS,
  NON_SIM_UI_COMMANDS,
  NON_WORLD_DIRTY_COMMANDS,
  LOAD_FROM_DISK_COMMANDS,
  FAULT_PREFIX_RE,
  NON_FAULT_REPLY_KIND_RE,
  toUint8Array,
  encodeCommandFallback,
  safeParseJson,
  readEnvelopeMeta,
  shouldMarkWorldDirty,
  isWorldDirtyingCommand,
  isWorldReplaceCommand,
  isCleanWorldReplace,
  isSeasonAdvancingCommand,
  isSeasonReportReplyPrefix,
  normalizeWireError,
  extractReplySimHash,
  extractReplyYearSeasonFromPrefix,
};
