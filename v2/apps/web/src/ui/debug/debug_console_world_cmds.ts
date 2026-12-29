/**
 * World, sandbox, audio, item-catalog, teleport, and flag commands extracted
 * from `debug_console_commands.ts` (Wave 25E Parity, keeps all debug files <= 500 LOC).
 */

import type {
  CharacterView,
  Command,
  DaoDoView,
  GodModeStateView,
  ProvinceListView,
  ViewReq,
  WorldSummaryView,
} from "@ttd/bridge-types";
import {
  ALL_GAME_SFX_IDS,
  ALL_UI_CUE_IDS,
  getAudioRuntime,
  playGameSfx,
  playUiCue,
} from "../../audio/index.js";
import { fold } from "../../l10n/text_norm.js";
import {
  dispatchWindowCommand,
  fetchWindowView,
  type WindowCommandResult,
} from "../components/window_runtime.js";
import {
  loadEventTemplateIds,
  loadItemCatalogIds,
  loadPlaceCatalogEntries,
} from "./debug_console_data.js";
import { fetchConsoleWorldStatus, isDetachedSummary } from "./debug_console_status.js";
import {
  REALM_ALIASES,
  REALM_STAGE_ALIASES,
  type ConsoleLogEntry,
  type DebugCommandResult,
} from "./debug_console_types.js";

const sessionDebugFlags = new Map<string, string>();
const REALM_LABELS = ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"] as const;
const STAGE_LABELS = ["Early", "Mid", "Late", "Peak"] as const;

const okLines = (...texts: string[]): DebugCommandResult => ({
  ok: true,
  lines: texts.map((text) => ({ text, kind: "ok" })),
});
const errLine = (text: string): DebugCommandResult => ({ ok: false, lines: [{ text, kind: "err" }] });
const infoLines = (entries: readonly ConsoleLogEntry[], ok = true): DebugCommandResult => ({ ok, lines: entries });

export interface WorldCmdHostHooks {
  readonly dispatchCommand?: (command: Command) => Promise<WindowCommandResult>;
  readonly fetchView?: <T>(req: ViewReq) => Promise<T>;
}

/** One-shot opt-in accepted by every cheat command, equivalent to running `sandbox confirm` first. */
const SANDBOX_FLAG = "--sandbox";

const SANDBOX_WARNING =
  "WARNING: sandbox mode permanently marks this save as cheated. It cannot be undone and applies to One Life saves too.";
const SANDBOX_ENABLED_LINE: ConsoleLogEntry = {
  text: "SANDBOX ENABLED: this save is now permanently marked as cheated.",
  kind: "err",
};

async function enableSandbox(hooks?: WorldCmdHostHooks): Promise<DebugCommandResult> {
  const res = await (hooks?.dispatchCommand ?? dispatchWindowCommand)({ kind: "enable_sandbox_mode" });
  return res.ok ? infoLines([SANDBOX_ENABLED_LINE]) : errLine(`Could not enable sandbox mode: ${res.message}`);
}

async function cmdSandbox(args: readonly string[], hooks?: WorldCmdHostHooks): Promise<DebugCommandResult> {
  const sub = (args[0] ?? "status").trim().toLowerCase();
  if (sub !== "status" && sub !== "confirm") return errLine("Usage: sandbox <status|confirm>");
  const status = await fetchConsoleWorldStatus(hooks?.fetchView);
  if (!status.worldLoaded) return errLine("No world loaded.");
  if (status.sandbox) return infoLines([{ text: "Sandbox mode is ON for this save.", kind: "cyan" }]);
  if (sub === "confirm") return enableSandbox(hooks);
  return infoLines([
    { text: "Sandbox mode is OFF for this save.", kind: "cyan" },
    { text: `${SANDBOX_WARNING} Run 'sandbox confirm' to enable it.`, kind: "err" },
  ]);
}

/**
 * Resolves the embodied player for a cheat command. Never enables sandbox on its own:
 * without `sandboxConsent`, a clean save is refused and left untouched (`RC24-075`).
 */
async function ensureSandboxPlayer(sandboxConsent: boolean, hooks?: WorldCmdHostHooks): Promise<
  | { readonly ok: true; readonly player: CharacterView; readonly notices: readonly ConsoleLogEntry[] }
  | { readonly ok: false; readonly refusal: DebugCommandResult }
> {
  const query = hooks?.fetchView ?? fetchWindowView;
  try {
    const player = await query<CharacterView & { readonly kind: "character_detail" }>({
      kind: "character_detail",
      person_id: null,
    });
    const god = await query<GodModeStateView & { readonly kind: "god_mode_state" }>({
      kind: "god_mode_state",
    });
    if (god.sandbox_enabled) return { ok: true, player, notices: [] };
    if (!sandboxConsent) {
      return {
        ok: false,
        refusal: infoLines([
          { text: "Refused: this save is not in sandbox mode. Nothing was changed.", kind: "err" },
          { text: `${SANDBOX_WARNING} Run 'sandbox confirm', or repeat the command with ${SANDBOX_FLAG}.`, kind: "err" },
        ], false),
      };
    }
    const enabled = await enableSandbox(hooks);
    return enabled.ok ? { ok: true, player, notices: enabled.lines } : { ok: false, refusal: enabled };
  } catch (err: unknown) {
    const reason = err instanceof Error ? err.message : String(err);
    return { ok: false, refusal: errLine(`No embodied player to act on (${reason}). Load a world and leave Observer mode first.`) };
  }
}

async function cmdAdvance(args: readonly string[], hooks?: WorldCmdHostHooks): Promise<DebugCommandResult> {
  const query = hooks?.fetchView ?? fetchWindowView;
  const dispatch = hooks?.dispatchCommand ?? dispatchWindowCommand;
  const n = Math.max(1, Math.min(20, Number.parseInt(args[0] ?? "1", 10) || 1));
  let summary: WorldSummaryView;
  try {
    summary = await query<WorldSummaryView & { readonly kind: "world_summary" }>({ kind: "world_summary" });
  } catch (err: unknown) {
    return errLine(`Cannot advance: ${err instanceof Error ? err.message : String(err)}`);
  }
  if (summary.living_count <= 0) return errLine("Cannot advance: no world loaded.");
  const observerOnly = isDetachedSummary(summary);
  for (let i = 0; i < n; i += 1) {
    const res = await dispatch({ kind: "pass_season", observer_only: observerOnly });
    if (!res.ok) return errLine(`Stopped after ${i}/${n} season(s): ${res.message}`);
  }
  return okLines(`Advanced ${n} season(s)${observerOnly ? " as observer" : ""}.`);
}

async function runGodOp(
  op: string,
  p: {
    readonly targetId?: string | null;
    readonly secondaryId?: string | null;
    readonly amount?: number | null;
    readonly text?: string | null;
    readonly flag?: boolean | null;
  },
  hooks?: WorldCmdHostHooks,
): Promise<DebugCommandResult> {
  const dispatch = hooks?.dispatchCommand ?? dispatchWindowCommand;
  const res = await dispatch({
    kind: "god_mode_op",
    op,
    target_id: p.targetId ?? null,
    secondary_id: p.secondaryId ?? null,
    amount: p.amount ?? null,
    text: p.text ?? null,
    flag: p.flag ?? null,
  });
  return res.ok ? okLines(res.message || `Applied ${op}.`) : errLine(res.message || `Failed ${op}.`);
}

function parseStrictNumber(raw: string): number {
  const s = raw.trim();
  return s.length > 0 && /^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(s) ? Number(s) : Number.NaN;
}

async function tryDispatchFlagHost(
  cmd: Command,
  hooks?: WorldCmdHostHooks,
): Promise<WindowCommandResult | null> {
  if (hooks?.dispatchCommand !== undefined) {
    return hooks.dispatchCommand(cmd).catch(() => null);
  }
  if (typeof window === "undefined") return null;
  return dispatchWindowCommand(cmd).catch(() => null);
}

async function cmdFlag(args: readonly string[], hooks?: WorldCmdHostHooks): Promise<DebugCommandResult> {
  const sub = (args[0] ?? "list").trim().toLowerCase();
  if (sub === "list") {
    const hostRes = await tryDispatchFlagHost({
      kind: "world_misc_op",
      op: "debug_flag",
      target_id: null,
      aux_id: "list",
      flag: null,
    }, hooks);
    if (hostRes?.ok && hostRes.message.trim().length > 0) {
      return infoLines([{ text: hostRes.message, kind: "info" }]);
    }
    if (sessionDebugFlags.size === 0) return infoLines([{ text: "No debug flags set.", kind: "muted" }]);
    return infoLines(Array.from(sessionDebugFlags.entries()).map(([k, v]) => ({ text: `${k} = ${v}`, kind: "info" })));
  }
  const key = (args[1] ?? "").trim();
  if (key.length === 0) return errLine("Usage: flag <list|get|set|clear> [key] [value]");
  if (sub === "get") {
    const hostRes = await tryDispatchFlagHost({
      kind: "world_misc_op",
      op: "debug_flag",
      target_id: key,
      aux_id: "get",
      flag: null,
    }, hooks);
    if (hostRes?.ok && hostRes.message.trim().length > 0) {
      return infoLines([{ text: hostRes.message, kind: "info" }]);
    }
    return infoLines([{ text: `${key} = ${sessionDebugFlags.get(key) ?? "<unset>"}`, kind: "info" }]);
  }
  if (sub === "set") {
    const val = args.slice(2).join(" ") || "true";
    const hostRes = await tryDispatchFlagHost({
      kind: "world_misc_op",
      op: "debug_flag",
      target_id: key,
      aux_id: val,
      flag: true,
    }, hooks);
    sessionDebugFlags.set(key, val);
    if (hostRes?.ok) return okLines(hostRes.message || `World flag '${key}' set to '${val}'.`);
    return okLines(`Flag '${key}' set to '${val}'.`);
  }
  if (sub === "clear") {
    const hostRes = await tryDispatchFlagHost({
      kind: "world_misc_op",
      op: "debug_flag",
      target_id: key,
      aux_id: "clear",
      flag: false,
    }, hooks);
    sessionDebugFlags.delete(key);
    if (hostRes?.ok) return okLines(hostRes.message || `World flag '${key}' cleared.`);
    return okLines(`Flag '${key}' cleared.`);
  }
  return errLine("Usage: flag <list|get|set|clear> [key] [value]");
}

function cmdAudio(args: readonly string[]): DebugCommandResult {
  const sub = (args[0] ?? "status").trim().toLowerCase();
  const rt = getAudioRuntime();
  if (sub === "status") {
    const m = rt.getMusicDirector()?.state();
    const snap = rt.engine.snapshot();
    const musicDuckDb = snap.Music.effectiveDb;
    const ambDuckDb = snap.Ambience.effectiveDb;
    return infoLines([
      {
        text: `Audio configured: ${rt.isConfigured()} · User paused: ${rt.isUserPaused()} · cues(sfx=${ALL_GAME_SFX_IDS.length}, ui=${ALL_UI_CUE_IDS.length})`,
        kind: "cyan",
      },
      {
        text: `Music pool: ${m?.activePool || "none"} · Track: ${m?.currentTrack?.id ?? "none"} · Crossfading: ${m?.crossfading ? "yes" : "no"} · duck dB: music=${musicDuckDb.toFixed(1)}dB, amb=${ambDuckDb.toFixed(1)}dB`,
        kind: "info",
      },
    ]);
  }
  if (sub === "list") {
    const q = (args[1] ?? "").trim().toLowerCase();
    const sfxMatches = q.length > 0 ? ALL_GAME_SFX_IDS.filter((id) => id.toLowerCase().includes(q)) : ALL_GAME_SFX_IDS;
    const uiMatches = q.length > 0 ? ALL_UI_CUE_IDS.filter((id) => id.toLowerCase().includes(q)) : ALL_UI_CUE_IDS;
    return infoLines([
      { text: `SFX cues (${sfxMatches.length}/${ALL_GAME_SFX_IDS.length}):`, kind: "cyan" },
      { text: sfxMatches.join(", "), kind: "info" },
      { text: `UI cues (${uiMatches.length}/${ALL_UI_CUE_IDS.length}):`, kind: "cyan" },
      { text: uiMatches.join(", "), kind: "info" },
    ]);
  }
  if (sub === "sfx") {
    const c = (args[1] ?? "").trim();
    if (!c) return errLine("Usage: audio sfx <cue_id|list [query]>");
    if (c.toLowerCase() === "list") {
      const q = (args[2] ?? "").trim().toLowerCase();
      const matches = q.length > 0 ? ALL_GAME_SFX_IDS.filter((id) => id.toLowerCase().includes(q)) : ALL_GAME_SFX_IDS;
      return infoLines([
        { text: `SFX cues (${matches.length}/${ALL_GAME_SFX_IDS.length}):`, kind: "cyan" },
        { text: matches.join(", "), kind: "info" },
      ]);
    }
    playGameSfx(c);
    return okLines(`Played SFX '${c}'.`);
  }
  if (sub === "ui") {
    const c = (args[1] ?? "").trim();
    if (!c) return errLine("Usage: audio ui <cue_id|list [query]>");
    if (c.toLowerCase() === "list") {
      const q = (args[2] ?? "").trim().toLowerCase();
      const matches = q.length > 0 ? ALL_UI_CUE_IDS.filter((id) => id.toLowerCase().includes(q)) : ALL_UI_CUE_IDS;
      return infoLines([
        { text: `UI cues (${matches.length}/${ALL_UI_CUE_IDS.length}):`, kind: "cyan" },
        { text: matches.join(", "), kind: "info" },
      ]);
    }
    playUiCue(c);
    return okLines(`Played UI cue '${c}'.`);
  }
  if (sub === "skip") {
    const d = rt.getMusicDirector();
    if (!d) return errLine("MusicDirector is not active yet.");
    d.skipTrack();
    return okLines("Skipped to next music track.");
  }
  return errLine("Usage: audio <status|list [query]|sfx <cue|list>|ui <cue|list>|skip>");
}

/** Dispatches all World & Sandbox Debug Console commands. */
export async function executeWorldSandboxCommand(
  cmd: string,
  rawArgs: readonly string[],
  hooks?: WorldCmdHostHooks,
): Promise<DebugCommandResult> {
  if (cmd === "flag") return cmdFlag(rawArgs, hooks);
  if (cmd === "audio") return cmdAudio(rawArgs);
  if (cmd === "sandbox") return cmdSandbox(rawArgs, hooks);
  if (cmd === "advance") return cmdAdvance(rawArgs, hooks);

  const sandboxConsent = rawArgs.includes(SANDBOX_FLAG);
  const args = rawArgs.filter((a) => a !== SANDBOX_FLAG);

  if (cmd === "event" && (args[0] ?? "").toLowerCase() === "list") {
    const q = (args[1] ?? "").trim().toLowerCase();
    const ids = await loadEventTemplateIds();
    const matches = q.length > 0 ? ids.filter((id) => id.toLowerCase().includes(q)) : ids;
    return infoLines([
      { text: `Event templates (${matches.length}):`, kind: "cyan" },
      { text: matches.slice(0, 30).join(", ") + (matches.length > 30 ? ` (+${matches.length - 30} more)` : ""), kind: "info" },
    ]);
  }

  if (cmd === "tp" && (args[0] ?? "").toLowerCase() === "list") {
    const qFolded = fold(args.slice(1).join(" "));
    const catalogPlaces = await loadPlaceCatalogEntries();
    if (catalogPlaces.length > 0) {
      const matches = qFolded.length > 0
        ? catalogPlaces.filter((p) => fold(`${p.placeId} ${p.provinceId} ${p.name} ${p.provinceName}`).includes(qFolded))
        : catalogPlaces;
      const shown = matches.slice(0, 40);
      return infoLines([
        { text: `Places matching '${args.slice(1).join(" ") || "*"}' (${matches.length} total, showing ${shown.length}):`, kind: "cyan" },
        ...shown.map((p) => ({ text: `  ${p.placeId} (${p.provinceId}) · ${p.name} — ${p.provinceName}`, kind: "info" as const })),
      ]);
    }
    try {
      const query = hooks?.fetchView ?? fetchWindowView;
      const provs = await query<ProvinceListView & { readonly kind: "province_list" }>({ kind: "province_list", offset: 0, limit: 100 });
      const filtered = qFolded.length > 0
        ? provs.rows.filter((r) => fold(`${r.id} ${r.name}`).includes(qFolded))
        : provs.rows;
      return infoLines([
        { text: `Provinces (${filtered.length}/${provs.total}):`, kind: "cyan" },
        ...filtered.slice(0, 40).map((r) => ({ text: `  ${r.id} · ${r.name}`, kind: "info" as const })),
      ]);
    } catch (err: unknown) {
      return errLine(`Cannot list places: ${err instanceof Error ? err.message : String(err)}`);
    }
  }

  if (cmd === "give_item" && (args[0] ?? "").toLowerCase() === "list") {
    const q = (args[1] ?? "").trim().toLowerCase();
    const allIds = await loadItemCatalogIds();
    const matches = q.length > 0 ? allIds.filter((id) => id.toLowerCase().includes(q)) : allIds;
    return infoLines([
      { text: `Item templates matching '${q || "*"}' (${matches.length} total):`, kind: "cyan" },
      {
        text: matches.length > 0
          ? matches.slice(0, 40).join(", ") + (matches.length > 40 ? ` (+${matches.length - 40} more)` : "")
          : "No matching item templates.",
        kind: "info",
      },
    ]);
  }

  // Validate mutating command arguments BEFORE calling `ensureSandboxPlayer()` so a typo with `--sandbox` never flips sandbox/cheated.
  const firstArg = (args[0] ?? "").trim();
  let realmTarget: number | undefined;
  let realmStage: number | undefined;
  let stonesTarget = 0;
  let addStonesDelta = 0;
  let pointsDelta: number | null = null;
  let giveItemQty = 1;

  switch (cmd) {
    case "heal":
      break;
    case "dao_points":
    case "mastery_points":
      if (firstArg.length === 0) {
        try {
          const query = hooks?.fetchView ?? fetchWindowView;
          const dao = await query<DaoDoView & { readonly kind: "dao_do_state" }>({ kind: "dao_do_state", person_id: null });
          return infoLines([
            { text: `Dao Đồ (${dao.person_id}): open nodes=${dao.open_nodes.length}, masteries=${dao.masteries.length}, ways=${dao.unlocked_ways.length}`, kind: "cyan" },
            { text: `Budget: ${JSON.stringify(dao.budget)} · Usage: ${cmd} <delta>`, kind: "muted" },
          ]);
        } catch (err: unknown) {
          return errLine(`Dao Đồ unavailable: ${err instanceof Error ? err.message : String(err)}`);
        }
      }
      pointsDelta = parseStrictNumber(firstArg);
      if (!Number.isFinite(pointsDelta) || !Number.isInteger(pointsDelta) || pointsDelta === 0) {
        return errLine(`Usage: ${cmd} <non-zero integer delta>`);
      }
      break;
    case "realm":
      realmTarget = REALM_ALIASES[firstArg.toLowerCase()];
      if (realmTarget === undefined) {
        return errLine("Usage: realm <1..6|luyen_khi|truc_co|ket_dan|nguyen_anh|hoa_than> [0..3|early|mid|late|peak]");
      }
      if (args[1] !== undefined && args[1].trim().length > 0) {
        realmStage = REALM_STAGE_ALIASES[args[1].trim().toLowerCase()];
        if (realmStage === undefined) {
          return errLine("Invalid stage. Use 0..3 or early|mid|late|peak.");
        }
      }
      break;
    case "stones":
      stonesTarget = parseStrictNumber(firstArg);
      if (!Number.isFinite(stonesTarget) || stonesTarget < 0) return errLine("Usage: stones <non-negative amount>");
      break;
    case "add_stones":
      addStonesDelta = parseStrictNumber(firstArg);
      if (!Number.isFinite(addStonesDelta) || addStonesDelta === 0) return errLine("Usage: add_stones <non-zero delta>");
      break;
    case "tp":
      if (!firstArg) return errLine("Usage: tp <place_id|place_name|list [query]>");
      break;
    case "event":
      if (!firstArg) return errLine("Usage: event <id|list [query]>");
      break;
    case "give_item": {
      if (!firstArg) return errLine("Usage: give_item <template_id|list [query]> [count]");
      const rawQty = (args[1] ?? "").trim();
      if (rawQty.length > 0) {
        if (!/^\d+$/.test(rawQty)) return errLine("Usage: give_item <template_id|list> [count]");
        const parsed = Number.parseInt(rawQty, 10);
        if (parsed < 1) return errLine("Usage: give_item <template_id|list> [count]");
        giveItemQty = Math.min(99, parsed);
      }
      break;
    }
    default:
      return errLine(`Unhandled command '${cmd}'.`);
  }

  const sp = await ensureSandboxPlayer(sandboxConsent, hooks);
  if (!sp.ok) return sp.refusal;
  const pid = sp.player.person_id;

  const applyToPlayer = async (): Promise<DebugCommandResult> => {
    if (cmd === "heal") return runGodOp("restore_vitality", { targetId: pid }, hooks);
    if (cmd === "dao_points") {
      return runGodOp("grant_dao_points", { targetId: pid, amount: pointsDelta }, hooks);
    }
    if (cmd === "mastery_points") {
      return runGodOp("grant_mastery_points", { targetId: pid, amount: pointsDelta }, hooks);
    }
    if (cmd === "realm") {
      const target = realmTarget!;
      const res = await runGodOp("advance_realm", {
        targetId: pid,
        amount: target,
        ...(realmStage !== undefined ? { text: String(realmStage) } : {}),
        flag: target < sp.player.realm_index,
      }, hooks);
      const stageTxt = realmStage !== undefined ? ` (${STAGE_LABELS[realmStage] ?? realmStage})` : "";
      return res.ok
        ? okLines(`Set ${sp.player.name} to ${REALM_LABELS[target] ?? `Realm ${target}`}${stageTxt} (idx=${target}). ${res.lines[0]?.text ?? ""}`.trim())
        : res;
    }
    if (cmd === "stones") {
      const delta = Math.round(stonesTarget - sp.player.balance_lt);
      if (delta === 0) return okLines(`Player already has ${Math.round(sp.player.balance_lt)} LT.`);
      return runGodOp(delta > 0 ? "grant_stones" : "drain_stones", { targetId: pid, amount: Math.abs(delta) }, hooks);
    }
    if (cmd === "add_stones") {
      return runGodOp(addStonesDelta > 0 ? "grant_stones" : "drain_stones", { targetId: pid, amount: Math.abs(addStonesDelta) }, hooks);
    }
    if (cmd === "tp") {
      const rawTarget = args.join(" ").trim();
      let resolvedPlaceId = rawTarget;
      if (!/^l\d+$/i.test(rawTarget)) {
        const places = await loadPlaceCatalogEntries();
        const qFolded = fold(rawTarget);
        const exact = places.find((p) => fold(p.placeId) === qFolded || fold(p.provinceId) === qFolded || fold(p.name) === qFolded);
        const partial = exact ?? places.find((p) => fold(p.name).includes(qFolded) || fold(p.provinceName).includes(qFolded));
        if (partial !== undefined) resolvedPlaceId = partial.placeId;
      }
      return runGodOp("relocate_npc", { targetId: pid, secondaryId: resolvedPlaceId }, hooks);
    }
    if (cmd === "event") return runGodOp("trigger_event", { targetId: pid, text: firstArg }, hooks);
    return runGodOp("spawn_item", { targetId: pid, text: firstArg, amount: giveItemQty }, hooks);
  };
  const res = await applyToPlayer();
  return sp.notices.length > 0 ? { ...res, lines: [...sp.notices, ...res.lines] } : res;
}
