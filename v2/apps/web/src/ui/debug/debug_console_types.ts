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
}

export interface AutocompleteResult {
  readonly replacement: string | null;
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
    desc: "Advance the live world simulation by 1..20 seasons.",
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

/**
 * Quote-aware command tokenizer supporting `"..."` and `'...'` plus backslash escapes
 * inside quotes, matching legacy `debug_console.gd` semantics.
 */
export function tokenizeCommand(raw: string): string[] {
  const out: string[] = [];
  let cur = "";
  let inQuote: '"' | "'" | null = null;
  let hasToken = false;

  for (let i = 0; i < raw.length; i += 1) {
    const ch = raw[i] ?? "";
    if (inQuote !== null) {
      if (ch === "\\" && i + 1 < raw.length) {
        const next = raw[i + 1] ?? "";
        if (next === inQuote || next === "\\") {
          cur += next;
          i += 1;
          continue;
        }
      }
      if (ch === inQuote) {
        inQuote = null;
      } else {
        cur += ch;
      }
      hasToken = true;
    } else if (ch === '"' || ch === "'") {
      inQuote = ch;
      hasToken = true;
    } else if (/\s/.test(ch)) {
      if (hasToken) {
        out.push(cur);
        cur = "";
        hasToken = false;
      }
    } else {
      cur += ch;
      hasToken = true;
    }
  }
  if (hasToken) out.push(cur);
  return out;
}

/** Wraps a token in double quotes if it contains whitespace. */
export function quoteTokenIfNeeded(token: string): string {
  return /\s/.test(token) ? `"${token.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"` : token;
}

/** Returns the longest case-preserving common prefix of non-empty candidate strings. */
export function longestCommonPrefix(items: readonly string[]): string {
  if (items.length === 0) return "";
  let prefix = items[0] ?? "";
  for (let i = 1; i < items.length; i += 1) {
    const s = items[i] ?? "";
    let j = 0;
    const maxLen = Math.min(prefix.length, s.length);
    while (j < maxLen && prefix[j]?.toLowerCase() === s[j]?.toLowerCase()) {
      j += 1;
    }
    prefix = prefix.slice(0, j);
    if (prefix.length === 0) break;
  }
  return prefix;
}

function uniqueSorted(items: readonly string[]): string[] {
  return Array.from(new Set(items)).sort((a, b) => a.localeCompare(b));
}

function getArgCandidates(
  cmdKey: string,
  argIndex: number,
  prevArgs: readonly string[],
  catalog: AutocompleteCatalog,
): readonly string[] {
  const firstArg = (prevArgs[0] ?? "").toLowerCase();
  if (cmdKey === "help") {
    return argIndex === 0 ? COMMAND_ORDER : [];
  }
  if (cmdKey === "open") {
    return argIndex === 0 ? ["list", ...OPEN_SCREENS] : [];
  }
  if (cmdKey === "style") {
    return argIndex === 0 ? STYLE_MODES : [];
  }
  if (cmdKey === "audio") {
    return argIndex === 0 ? AUDIO_SUBCOMMANDS : [];
  }
  if (cmdKey === "flag") {
    return argIndex === 0 ? FLAG_SUBCOMMANDS : [];
  }
  if (cmdKey === "realm") {
    return argIndex === 0 ? ["1", "2", "3", "4", "5", "luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"] : [];
  }
  if (cmdKey === "tp" || cmdKey === "event" || cmdKey === "give_item") {
    return argIndex === 0 ? ["list"] : [];
  }
  if (cmdKey === "ward") {
    if (argIndex === 0) return WARD_ACTIONS;
    if (argIndex === 1) return ["A", "B"];
    if (argIndex === 2) return catalog.wardIds ?? [];
    return [];
  }
  if (cmdKey === "vfx") {
    if (argIndex === 0) return uniqueSorted(["list", "tribulation", ...(catalog.artIds ?? [])]);
    if (argIndex === 1 && firstArg !== "list") return ["A", "B"];
    return [];
  }
  if (cmdKey === "fight") {
    if (argIndex === 0) return FIGHT_SUBCOMMANDS;
    if (argIndex === 1) {
      if (firstArg === "dummy") return DUMMY_MODES;
      if (firstArg === "variety") return VARIETY_MODES;
      if (firstArg === "living") return catalog.fighterKeys ?? [];
      if (firstArg === "beast") return ["random", ...(catalog.beastKeys ?? [])];
      if (firstArg === "tribulation") return ["random", ...(catalog.tribulationBossKeys ?? [])];
    }
    if (argIndex === 2) {
      if (firstArg === "variety") return ["all"];
      if (firstArg === "living") return catalog.fighterKeys ?? [];
      if (firstArg === "tribulation") return ["p1", "p2"];
    }
  }
  return [];
}

/**
 * Computes Tab autocomplete replacement & hint bar entries:
 * - Single command match appends trailing space; quotes tokens containing spaces.
 * - Multi-match extends to longest common prefix and returns up to 8 hints + `moreCount`.
 */
export function computeAutocomplete(
  input: string,
  catalog: AutocompleteCatalog = {},
): AutocompleteResult {
  const trailingSpace = /\s$/.test(input);
  const tokens = tokenizeCommand(input);

  // Case 1: Completing command name (token 0)
  if (tokens.length === 0 || (tokens.length === 1 && !trailingSpace)) {
    const prefix = (tokens[0] ?? "").toLowerCase();
    const allNames = uniqueSorted([...COMMAND_ORDER, ...Object.keys(COMMAND_ALIASES)]);
    const matches = allNames.filter((name) => name.toLowerCase().startsWith(prefix));
    if (matches.length === 0) return { replacement: null, hints: [], moreCount: 0 };
    if (matches.length === 1) {
      return { replacement: `${matches[0]} `, hints: matches, moreCount: 0 };
    }
    const lcp = longestCommonPrefix(matches);
    const replacement = lcp.length > prefix.length ? lcp : null;
    return {
      replacement,
      hints: matches.slice(0, MAX_HINT_COUNT),
      moreCount: Math.max(0, matches.length - MAX_HINT_COUNT),
    };
  }

  // Case 2: Completing argument N
  const cmdRaw = tokens[0] ?? "";
  const cmdKey = resolveCommandKey(cmdRaw);
  if (cmdKey === null) return { replacement: null, hints: [], moreCount: 0 };

  const completedArgs = trailingSpace ? tokens.slice(1) : tokens.slice(1, -1);
  const currentPrefix = trailingSpace ? "" : (tokens[tokens.length - 1] ?? "");
  const argIndex = completedArgs.length;
  const candidates = getArgCandidates(cmdKey, argIndex, completedArgs, catalog);
  if (candidates.length === 0) return { replacement: null, hints: [], moreCount: 0 };

  const lowPrefix = currentPrefix.toLowerCase();
  const matches = candidates.filter((c) => c.toLowerCase().startsWith(lowPrefix));
  if (matches.length === 0) return { replacement: null, hints: [], moreCount: 0 };

  const prefixParts = [cmdRaw, ...completedArgs.map(quoteTokenIfNeeded)].join(" ");
  if (matches.length === 1) {
    const single = quoteTokenIfNeeded(matches[0] ?? "");
    return {
      replacement: `${prefixParts} ${single}`,
      hints: matches,
      moreCount: 0,
    };
  }
  const lcp = longestCommonPrefix(matches);
  const replacement =
    lcp.length > currentPrefix.length ? `${prefixParts} ${quoteTokenIfNeeded(lcp)}` : null;
  return {
    replacement,
    hints: matches.slice(0, MAX_HINT_COUNT),
    moreCount: Math.max(0, matches.length - MAX_HINT_COUNT),
  };
}

/** Ring-buffer command history (`MAX_HISTORY = 80`) that preserves the live draft line. */
export class CommandHistory {
  private readonly items: string[] = [];
  private cursor = 0;
  private draft = "";

  get length(): number {
    return this.items.length;
  }

  list(): readonly string[] {
    return this.items;
  }

  push(raw: string): void {
    const clean = raw.trim();
    if (clean.length === 0) return;
    if (this.items[this.items.length - 1] !== clean) {
      this.items.push(clean);
      if (this.items.length > MAX_HISTORY) {
        this.items.shift();
      }
    }
    this.cursor = this.items.length;
    this.draft = "";
  }

  stepUp(currentInput: string): string {
    if (this.items.length === 0) return currentInput;
    if (this.cursor === this.items.length) {
      this.draft = currentInput;
    }
    if (this.cursor > 0) {
      this.cursor -= 1;
    }
    return this.items[this.cursor] ?? currentInput;
  }

  stepDown(currentInput: string): string {
    if (this.items.length === 0) return currentInput;
    if (this.cursor >= this.items.length) {
      return currentInput;
    }
    this.cursor += 1;
    if (this.cursor >= this.items.length) {
      this.cursor = this.items.length;
      return this.draft;
    }
    return this.items[this.cursor] ?? this.draft;
  }

  resetCursor(): void {
    this.cursor = this.items.length;
    this.draft = "";
  }
}
