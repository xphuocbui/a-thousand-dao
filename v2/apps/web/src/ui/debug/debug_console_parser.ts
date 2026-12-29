/**
 * Quote-aware tokenizer, Tab autocomplete engine, and ring-buffer `CommandHistory`
 * extracted from `debug_console_types.ts` (keeps both files <= 360 LOC).
 */

import {
  AUDIO_SUBCOMMANDS,
  COMMAND_ALIASES,
  COMMAND_ORDER,
  DUMMY_MODES,
  FIGHT_SUBCOMMANDS,
  FLAG_SUBCOMMANDS,
  MAX_HINT_COUNT,
  MAX_HISTORY,
  OPEN_SCREENS,
  REALM_STAGE_CANDIDATES,
  SANDBOX_SUBCOMMANDS,
  STYLE_MODES,
  VARIETY_MODES,
  WARD_ACTIONS,
  resolveCommandKey,
  type AutocompleteCandidate,
  type AutocompleteCatalog,
  type AutocompleteResult,
} from "./debug_console_types.js";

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
      if (ch === inQuote) inQuote = null;
      else cur += ch;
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
    while (j < maxLen && prefix[j]?.toLowerCase() === s[j]?.toLowerCase()) j += 1;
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
  if (cmdKey === "help") return argIndex === 0 ? COMMAND_ORDER : [];
  if (cmdKey === "open") return argIndex === 0 ? ["list", ...OPEN_SCREENS] : [];
  if (cmdKey === "style") return argIndex === 0 ? STYLE_MODES : [];
  if (cmdKey === "audio") {
    if (argIndex === 0) return AUDIO_SUBCOMMANDS;
    if (argIndex === 1 && firstArg === "sfx") return uniqueSorted(["list", ...(catalog.sfxCues ?? [])]);
    if (argIndex === 1 && firstArg === "ui") return uniqueSorted(["list", ...(catalog.uiCues ?? [])]);
    return [];
  }
  if (cmdKey === "sandbox") return argIndex === 0 ? SANDBOX_SUBCOMMANDS : [];
  if (cmdKey === "flag") return argIndex === 0 ? FLAG_SUBCOMMANDS : [];
  if (cmdKey === "realm") {
    if (argIndex === 0) return ["1", "2", "3", "4", "5", "luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"];
    if (argIndex === 1) return REALM_STAGE_CANDIDATES;
    return [];
  }
  if (cmdKey === "tp") return argIndex === 0 ? uniqueSorted(["list", ...(catalog.placeIds ?? [])]) : [];
  if (cmdKey === "event") return argIndex === 0 ? uniqueSorted(["list", ...(catalog.eventIds ?? [])]) : [];
  if (cmdKey === "give_item") return argIndex === 0 ? uniqueSorted(["list", ...(catalog.itemIds ?? [])]) : [];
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
      if (firstArg === "tribulation") return ["list", "random", ...(catalog.tribulationBossKeys ?? [])];
    }
    if (argIndex === 2) {
      if (firstArg === "variety") return ["all"];
      if (firstArg === "living") return catalog.fighterKeys ?? [];
      if (firstArg === "tribulation") return ["p1", "p2"];
    }
  }
  return [];
}

const NO_COMPLETIONS: AutocompleteResult = { replacement: null, candidates: [], hints: [], moreCount: 0 };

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

  if (tokens.length === 0 || (tokens.length === 1 && !trailingSpace)) {
    const prefix = (tokens[0] ?? "").toLowerCase();
    const allNames = uniqueSorted([...COMMAND_ORDER, ...Object.keys(COMMAND_ALIASES)]);
    const matches = allNames.filter((name) => name.toLowerCase().startsWith(prefix));
    if (matches.length === 0) return NO_COMPLETIONS;
    const candidates = matches.map((name) => ({ label: name, line: name }));
    if (matches.length === 1) return { replacement: `${matches[0]} `, candidates, hints: matches, moreCount: 0 };
    const lcp = longestCommonPrefix(matches);
    const replacement = lcp.length > prefix.length ? lcp : null;
    return { replacement, candidates, hints: matches.slice(0, MAX_HINT_COUNT), moreCount: Math.max(0, matches.length - MAX_HINT_COUNT) };
  }

  const cmdRaw = tokens[0] ?? "";
  const cmdKey = resolveCommandKey(cmdRaw);
  if (cmdKey === null) return NO_COMPLETIONS;

  const completedArgs = trailingSpace ? tokens.slice(1) : tokens.slice(1, -1);
  const currentPrefix = trailingSpace ? "" : (tokens[tokens.length - 1] ?? "");
  const argIndex = completedArgs.length;
  const candidates = getArgCandidates(cmdKey, argIndex, completedArgs, catalog);
  if (candidates.length === 0) return NO_COMPLETIONS;

  const lowPrefix = currentPrefix.toLowerCase();
  const matches = candidates.filter((c) => c.toLowerCase().startsWith(lowPrefix));
  if (matches.length === 0) return NO_COMPLETIONS;

  const prefixParts = [cmdRaw, ...completedArgs.map(quoteTokenIfNeeded)].join(" ");
  const completions = matches.map((m) => ({ label: m, line: `${prefixParts} ${quoteTokenIfNeeded(m)}` }));
  if (matches.length === 1) {
    return { replacement: completions[0]?.line ?? null, candidates: completions, hints: matches, moreCount: 0 };
  }
  const lcp = longestCommonPrefix(matches);
  const replacement = lcp.length > currentPrefix.length ? `${prefixParts} ${quoteTokenIfNeeded(lcp)}` : null;
  return { replacement, candidates: completions, hints: matches.slice(0, MAX_HINT_COUNT), moreCount: Math.max(0, matches.length - MAX_HINT_COUNT) };
}

/** Position in a run of repeated Tab presses. */
export interface AutocompleteCycle {
  readonly candidates: readonly AutocompleteCandidate[];
  /** Highlighted candidate, or `-1` before the first one is picked. */
  readonly index: number;
  /** Line the last Tab press left behind; any other input starts a new run. */
  readonly line: string;
}

export interface AutocompleteStep {
  readonly line: string;
  readonly hintsText: string;
  readonly cycle: AutocompleteCycle | null;
}

function formatHints(candidates: readonly AutocompleteCandidate[], index: number): string {
  if (candidates.length === 0) return "No completions.";
  const start = Math.floor(Math.max(0, index) / MAX_HINT_COUNT) * MAX_HINT_COUNT;
  const shown = candidates.slice(start, start + MAX_HINT_COUNT);
  const labels = shown.map((c, i) => (start + i === index ? `[${c.label}]` : c.label));
  const more = candidates.length - shown.length;
  return `Matches: ${labels.join("  ")}${more > 0 ? ` (+${more} more)` : ""}`;
}

/**
 * Applies one Tab (`dir = 1`) or Shift+Tab (`dir = -1`) press. The first press completes the
 * common prefix and lists matches; each repeat picks the next or previous match, wrapping around.
 */
export function stepAutocomplete(
  input: string,
  catalog: AutocompleteCatalog,
  prev: AutocompleteCycle | null,
  dir: 1 | -1,
): AutocompleteStep {
  if (prev === null || prev.line !== input) {
    const ac = computeAutocomplete(input, catalog);
    const line = ac.replacement ?? input;
    const cycle = ac.candidates.length > 1 ? { candidates: ac.candidates, index: -1, line } : null;
    return { line, hintsText: formatHints(ac.candidates, -1), cycle };
  }
  const n = prev.candidates.length;
  let index = prev.index < 0 && dir < 0 ? n - 1 : (prev.index + dir + n) % n;
  // The common prefix can itself be a match (`vfx`); step past it so every press changes the line.
  if (prev.candidates[index]?.line === input) index = (index + dir + n) % n;
  const line = prev.candidates[index]?.line ?? input;
  return { line, hintsText: formatHints(prev.candidates, index), cycle: { ...prev, index, line } };
}

/** Ring-buffer command history (`MAX_HISTORY = 80`) that preserves the live draft line. */
export class CommandHistory {
  private readonly items: string[] = [];
  private cursor = 0;
  private draft = "";

  get length(): number { return this.items.length; }
  list(): readonly string[] { return this.items; }

  push(raw: string): void {
    const clean = raw.trim();
    if (clean.length === 0) return;
    if (this.items[this.items.length - 1] !== clean) {
      this.items.push(clean);
      if (this.items.length > MAX_HISTORY) this.items.shift();
    }
    this.cursor = this.items.length;
    this.draft = "";
  }

  stepUp(currentInput: string): string {
    if (this.items.length === 0) return currentInput;
    if (this.cursor === this.items.length) this.draft = currentInput;
    if (this.cursor > 0) this.cursor -= 1;
    return this.items[this.cursor] ?? currentInput;
  }

  stepDown(currentInput: string): string {
    if (this.items.length === 0) return currentInput;
    if (this.cursor >= this.items.length) return currentInput;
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
