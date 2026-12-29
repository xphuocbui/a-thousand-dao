/**
 * Core types, command registry, quote-aware tokenizer, Tab autocomplete, and
 * ring-buffer command history for the v2 `~` / `` ` `` Debug Console.
 *
 * Pure zero-React, zero-Three module so both UI and Node unit tests share one contract.
 */

export type ConsoleLogKind = "ok" | "err" | "info" | "muted" | "cyan";

export interface ConsoleLogEntry {
  readonly text: string;
  readonly kind: ConsoleLogKind;
}

export interface ConsoleLogLine extends ConsoleLogEntry {
  readonly id: number;
}

export interface CommandDoc {
  readonly name: string;
  readonly cat: string;
  readonly usage: string;
  readonly desc: string;
  readonly aliases?: readonly string[];
}

export interface DebugCommandResult {
  readonly ok: boolean;
  readonly lines: readonly ConsoleLogEntry[];
  readonly clear?: boolean;
}

export interface AutocompleteCatalog {
  readonly artIds?: readonly string[];
  readonly wardIds?: readonly string[];
  readonly fighterKeys?: readonly string[];
  readonly beastKeys?: readonly string[];
  readonly tribulationBossKeys?: readonly string[];
  readonly sfxCues?: readonly string[];
  readonly uiCues?: readonly string[];
  readonly eventIds?: readonly string[];
  readonly itemIds?: readonly string[];
  readonly placeIds?: readonly string[];
}

export interface AutocompleteCandidate {
  /** Bare completion shown in the hint bar. */
  readonly label: string;
  /** Full input line after accepting this completion. */
  readonly line: string;
}

export interface AutocompleteResult {
  readonly replacement: string | null;
  readonly candidates: readonly AutocompleteCandidate[];
  readonly hints: readonly string[];
  readonly moreCount: number;
}

export const MAX_HISTORY = 80;
export const MAX_LOG_LINES = 400;
export const MAX_HINT_COUNT = 8;

export const FIGHT_SUBCOMMANDS = [
  "tier3",
  "dummy",
  "variety",
  "clash",
  "support",
  "wards",
  "polish",
  "tribulation",
  "living",
  "beast",
  "blind",
  "random",
] as const;

export const DUMMY_MODES = [
  "all",
  "tier1",
  "tier2",
  "tier3",
  "tier3_all",
  "fire",
  "ice",
  "earth",
  "metal",
  "wood",
  "water",
  "wind",
  "thunder",
  "chaos",
  "soul",
  "phys",
] as const;

export const VARIETY_MODES = [
  "wood",
  "fire",
  "water",
  "earth",
  "metal",
  "ice",
  "wind",
  "thunder",
  "soul",
  "chaos",
  "phys",
  "support",
  "tier2",
  "tier3",
  "talismans",
] as const;

export const WARD_ACTIONS = ["raise", "absorb", "crack", "shatter", "clear", "list"] as const;
export const STYLE_MODES = ["painted", "chibi"] as const;
export const AUDIO_SUBCOMMANDS = ["status", "sfx", "ui", "skip"] as const;
export const SANDBOX_SUBCOMMANDS = ["status", "confirm"] as const;
export const FLAG_SUBCOMMANDS = ["list", "get", "set", "clear"] as const;

export const OPEN_SCREENS = [
  "character",
  "dao_do",
  "sect",
  "inventory",
  "combat",
  "fight",
  "market",
  "beasts",
  "talismans",
  "refining",
  "alchemy",
  "abode",
  "rankings",
  "chronicle",
  "world_legends",
  "encyclopedia",
  "wiki",
  "travel",
  "places_panel",
  "tribulation",
  "settings",
  "relationships",
  "quests",
  "provinces",
  "economy",
  "codex",
  "auction",
  "barter",
  "news",
  "god_mode",
] as const;

export const REALM_STAGE_ALIASES: Readonly<Record<string, number>> = {
  "0": 0,
  "1": 1,
  "2": 2,
  "3": 3,
  early: 0,
  mid: 1,
  late: 2,
  peak: 3,
};

export const REALM_STAGE_CANDIDATES = [
  "0",
  "1",
  "2",
  "3",
  "early",
  "mid",
  "late",
  "peak",
] as const;

export const REALM_ALIASES: Readonly<Record<string, number>> = {
  "1": 0,
  "2": 1,
  "3": 2,
  "4": 3,
  "5": 4,
  "6": 4,
  luyen_khi: 0,
  qi_condensation: 0,
  truc_co: 1,
  foundation: 1,
  ket_dan: 2,
  golden_core: 2,
  core: 2,
  nguyen_anh: 3,
  nascent_soul: 3,
  nascent: 3,
  hoa_than: 4,
  soul_formation: 4,
  deity: 4,
  luyen_hu: 4,
  void: 4,
};

export const COMMAND_ORDER: readonly string[] = [
  "help",
  "clear",
  "state",
  "open",
  "style",
  "fight",
  "vfx",
  "vfx_flipbook",
  "ward",
  "sandbox",
  "event",
  "realm",
  "stones",
  "add_stones",
  "dao_points",
  "mastery_points",
  "heal",
  "tp",
  "flag",
  "advance",
  "audio",
  "give_item",
];

export const COMMANDS: Readonly<Record<string, CommandDoc>> = {
  help: {
    name: "help",
    cat: "General",
    usage: "help [cmd]",
    desc: "List all commands grouped by category, or show detailed usage for one command.",
    aliases: ["?"],
  },
  clear: {
    name: "clear",
    cat: "General",
    usage: "clear",
    desc: "Clear the console output log.",
    aliases: ["cls"],
  },
  state: {
    name: "state",
    cat: "General",
    usage: "state",
    desc: "Print player name, realm/stage, spirit stones, location, living count, and fighter style.",
    aliases: ["whoami"],
  },
  open: {
    name: "open",
    cat: "Navigation & UI",
    usage: "open <screen|list>",
    desc: "Open any v2 window, full screen, settings modal, or god_mode drawer.",
  },
  style: {
    name: "style",
    cat: "Navigation & UI",
    usage: "style <painted|chibi>",
    desc: "Switch Living Fighters rendering style live (`painted` = Style C, `chibi` = Chibi).",
  },
  fight: {
    name: "fight",
    cat: "Combat & VFX",
    usage: "fight <tier3|dummy|variety|clash|support|wards|polish|tribulation|living|beast|blind|random> [args...]",
    desc: "Launch a curated VFX/Living Fighters showcase or a live simulated practice duel.",
  },
  vfx: {
    name: "vfx",
    cat: "Combat & VFX",
    usage: "vfx <art_id|tribulation|list [query]> [A|B]",
    desc: "List VFX art recipes or immediately audition one art/tribulation recipe on the Fight stage.",
  },
  vfx_flipbook: {
    name: "vfx_flipbook",
    cat: "Combat & VFX",
    usage: "vfx_flipbook <path> [cols] [rows] [A|B] [duration_ms]",
    desc: "Audition an arbitrary flipbook texture sheet live on the Fight stage.",
  },
  ward: {
    name: "ward",
    cat: "Combat & VFX",
    usage: "ward <raise|absorb|crack|shatter|clear|list> [A|B] [ward_id]",
    desc: "Audition ward raise, absorb ripple, crack, shatter, or clear on the Fight stage.",
  },
  sandbox: {
    name: "sandbox",
    cat: "World & Sandbox",
    usage: "sandbox <status|confirm>",
    desc: "Show sandbox state, or permanently mark this save as sandbox to unlock cheat commands.",
  },
  event: {
    name: "event",
    cat: "World & Sandbox",
    usage: "event <id|list [query]>",
    desc: "Search narrative event templates or immediately trigger an event via sandbox God Mode.",
  },
  realm: {
    name: "realm",
    cat: "World & Sandbox",
    usage: "realm <1..6|name> [stage]",
    desc: "Elevate or set the active player's cultivation realm via sandbox God Mode.",
  },
  stones: {
    name: "stones",
    cat: "World & Sandbox",
    usage: "stones <amount>",
    desc: "Set player spirit stone balance (Linh Thạch) to an exact target amount.",
  },
  add_stones: {
    name: "add_stones",
    cat: "World & Sandbox",
    usage: "add_stones <delta>",
    desc: "Grant (+delta) or drain (-delta) player spirit stones.",
  },
  dao_points: {
    name: "dao_points",
    cat: "World & Sandbox",
    usage: "dao_points [delta]",
    desc: "Inspect current Dao Đồ point budget (alias: `dp`).",
    aliases: ["dp"],
  },
  mastery_points: {
    name: "mastery_points",
    cat: "World & Sandbox",
    usage: "mastery_points [delta]",
    desc: "Inspect current Dao Mastery slot budget (alias: `mp`).",
    aliases: ["mp"],
  },
  heal: {
    name: "heal",
    cat: "World & Sandbox",
    usage: "heal",
    desc: "Restore full player vitality and clear injuries via sandbox God Mode.",
  },
  tp: {
    name: "tp",
    cat: "World & Sandbox",
    usage: "tp <place|list>",
    desc: "List known places or relocate the active player to `<place_id>`.",
  },
  flag: {
    name: "flag",
    cat: "World & Sandbox",
    usage: "flag <list|get|set|clear> [key] [value]",
    desc: "Inspect or toggle session-scoped debug flags.",
  },
  advance: {
    name: "advance",
    cat: "World & Sandbox",
    usage: "advance [1..20]",
    desc: "Advance the live world simulation by 1..20 seasons, embodied or as a detached observer.",
  },
  audio: {
    name: "audio",
    cat: "World & Sandbox",
    usage: "audio <status|sfx <cue>|ui <cue>|skip>",
    desc: "Inspect Web Audio runtime state, audition SFX/UI cues, or skip the current music track.",
  },
  give_item: {
    name: "give_item",
    cat: "World & Sandbox",
    usage: "give_item <id|list [query]> [count]",
    desc: "List known item templates or spawn `<count>` of `<id>` into the player's inventory.",
  },
};

export const COMMAND_ALIASES: Readonly<Record<string, string>> = {
  "?": "help",
  cls: "clear",
  whoami: "state",
  dp: "dao_points",
  mp: "mastery_points",
};

/** Resolves a command name or alias to its canonical key in `COMMANDS`, or `null`. */
export function resolveCommandKey(raw: string): string | null {
  const key = raw.trim().toLowerCase();
  if (key.length === 0) return null;
  if (key in COMMANDS) return key;
  const aliased = COMMAND_ALIASES[key];
  return aliased !== undefined && aliased in COMMANDS ? aliased : null;
}

export {
  CommandHistory,
  computeAutocomplete,
  longestCommonPrefix,
  quoteTokenIfNeeded,
  stepAutocomplete,
  tokenizeCommand,
} from "./debug_console_parser.js";
