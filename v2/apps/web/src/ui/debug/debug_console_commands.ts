/**
 * Async command dispatcher for the v2 `~` / `` ` `` Debug Console (Wave 25E Parity).
 *
 * Routes showcase & live combat commands to `FightScreen` via `debug_fight_store`,
 * live style changes to `patchPersistedSettings` + `Command::UpdateSettings`,
 * navigation to `navigateToWindow` / overlays, and world/sandbox mutations to
 * `debug_console_world_cmds.ts`. Never throws uncaught errors.
 */

import type {
  CharacterView,
  Command,
  FightPlaybackView,
  GodModeStateView,
  ViewReq,
  WorldSummaryView,
} from "@ttd/bridge-types";
import {
  dispatchWindowCommand,
  ensureWindowClient,
  fetchWindowView,
  navigateToWindow,
  type WindowCommandResult,
} from "../components/window_runtime.js";
import {
  getCachedPersistedSettings,
  normalizeFighterStyleValue,
  partialSettingsPatch,
  patchPersistedSettings,
} from "../settings/settings_helpers.js";
import { isBlockingOverlayId, overlayRegistry } from "../shell/overlay_registry.js";
import { makeWireEnvelope, notifySharedRevision, parseWireReply } from "../shell/shared_session.js";
import { nextPracticeSeed } from "../windows/fight/fight_playback_helpers.js";
import { loadDebugConsoleBundle, type DebugConsoleBundle } from "./debug_console_data.js";
import {
  COMMAND_ORDER,
  COMMANDS,
  OPEN_SCREENS,
  resolveCommandKey,
  tokenizeCommand,
  type ConsoleLogEntry,
  type DebugCommandResult,
} from "./debug_console_types.js";
import { executeWorldSandboxCommand } from "./debug_console_world_cmds.js";
import { dispatchDebugFight, type CustomFlipbookVfxSpec } from "./debug_fight_store.js";
import {
  buildBeastShowcaseFight,
  buildClashShowcaseFight,
  buildDummyShowcaseFight,
  buildLivingDuelShowcaseFight,
  buildTier3ShowcaseFight,
} from "./debug_showcase_core.js";
import {
  buildFlipbookPreviewFight,
  buildPolishShowcaseFight,
  buildSingleVfxPreviewFight,
  buildSingleWardPreviewFight,
  buildSupportShowcaseFight,
  buildTribulationShowcaseFight,
  buildVarietyShowcaseFight,
  buildWardsShowcaseFight,
} from "./debug_showcase_extra.js";

export interface DebugCommandContext {
  readonly openOverlay?: (id: string, subject?: string) => void;
  readonly closeOverlay?: (id?: string) => void;
  readonly activeOverlays?: readonly { readonly id: string }[];
  readonly openSettings?: () => void;
  readonly navigateWindow?: (kind: string, subject?: string, section?: string) => void;
  readonly bundleLoader?: () => Promise<DebugConsoleBundle>;
  readonly dispatchFight?: (pb: FightPlaybackView, customVfx?: CustomFlipbookVfxSpec | null) => void;
  readonly dispatchCommand?: (command: Command) => Promise<WindowCommandResult>;
  readonly fetchView?: <T>(req: ViewReq) => Promise<T>;
}

const FALLBACK_BLOCKING_OVERLAY_IDS: readonly string[] = [
  "title_new_game",
  "game_menu",
  "event_modal",
  "material_picker",
  "perk_picker",
  "observer_journal",
];

const SEASON_NAMES = ["Spring", "Summer", "Autumn", "Winter"] as const;

const OPEN_SCREEN_MAP: Readonly<Record<string, { readonly kind: string; readonly overlay?: boolean; readonly settings?: boolean }>> = {
  character: { kind: "character" }, dao_do: { kind: "dao_do" }, sect: { kind: "sect" },
  inventory: { kind: "inventory" }, combat: { kind: "fight" }, fight: { kind: "fight" },
  market: { kind: "market" }, beasts: { kind: "beasts" }, talismans: { kind: "talismans" },
  refining: { kind: "refining" }, alchemy: { kind: "refining" }, abode: { kind: "abode" },
  rankings: { kind: "rankings" }, chronicle: { kind: "world_legends" }, world_legends: { kind: "world_legends" },
  encyclopedia: { kind: "wiki" }, wiki: { kind: "wiki" }, travel: { kind: "places_panel" },
  places_panel: { kind: "places_panel" }, tribulation: { kind: "tribulation" },
  settings: { kind: "settings", settings: true }, relationships: { kind: "relationships" },
  quests: { kind: "quests" }, provinces: { kind: "provinces" }, great_projects: { kind: "provinces" },
  economy: { kind: "economy" }, codex: { kind: "codex" }, auction: { kind: "auction" },
  barter: { kind: "barter" }, news: { kind: "news" }, god_mode: { kind: "god_mode", overlay: true },
};

const okLines = (...texts: string[]): DebugCommandResult => ({
  ok: true,
  lines: texts.map((text) => ({ text, kind: "ok" })),
});
const errLine = (text: string): DebugCommandResult => ({ ok: false, lines: [{ text, kind: "err" }] });
const infoLines = (entries: readonly ConsoleLogEntry[], ok = true): DebugCommandResult => ({ ok, lines: entries });
const parseSide = (raw: string | undefined, fallback: "A" | "B" = "A"): "A" | "B" =>
  (raw ?? "").trim().toUpperCase() === "B" ? "B" : fallback;

function pushDebugFight(
  ctx: DebugCommandContext,
  pb: FightPlaybackView,
  customVfx: CustomFlipbookVfxSpec | null = null,
): void {
  if (ctx.closeOverlay !== undefined) {
    if (ctx.activeOverlays !== undefined) {
      for (const entry of ctx.activeOverlays) {
        if (isBlockingOverlayId(entry.id)) ctx.closeOverlay(entry.id);
      }
    } else {
      const ids = new Set<string>(FALLBACK_BLOCKING_OVERLAY_IDS);
      for (const meta of overlayRegistry.list()) ids.add(meta.id);
      for (const id of ids) {
        if (isBlockingOverlayId(id)) ctx.closeOverlay(id);
      }
    }
  }
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent("ttd:close-settings"));
  }
  (ctx.dispatchFight ?? dispatchDebugFight)(pb, customVfx);
  (ctx.navigateWindow ?? navigateToWindow)("fight", pb.fight_id, "debug");
}

function cmdHelp(args: readonly string[]): DebugCommandResult {
  if (args.length > 0) {
    const key = resolveCommandKey(args[0] ?? "");
    if (key === null) return errLine(`Unknown command '${args[0] ?? ""}'. Type 'help' to list all commands.`);
    const doc = COMMANDS[key]!;
    const aliasText = doc.aliases && doc.aliases.length > 0 ? ` (aliases: ${doc.aliases.join(", ")})` : "";
    return infoLines([
      { text: `${doc.usage}${aliasText}`, kind: "cyan" },
      { text: `  [${doc.cat}] ${doc.desc}`, kind: "info" },
    ]);
  }
  const byCat = new Map<string, string[]>();
  for (const name of COMMAND_ORDER) {
    const doc = COMMANDS[name];
    if (doc === undefined) continue;
    const list = byCat.get(doc.cat) ?? [];
    list.push(`  ${doc.usage.padEnd(42)} ${doc.desc}`);
    byCat.set(doc.cat, list);
  }
  const lines: ConsoleLogEntry[] = [
    { text: "=== Ten Thousand Daos v2 Debug Console (Tab: autocomplete, ↑/↓: history, Esc/` : close) ===", kind: "cyan" },
  ];
  for (const [cat, items] of byCat.entries()) {
    lines.push({ text: `[${cat}]`, kind: "ok" });
    for (const item of items) lines.push({ text: item, kind: "info" });
  }
  return infoLines(lines);
}

async function cmdState(): Promise<DebugCommandResult> {
  const style = getCachedPersistedSettings().fighter_style ?? "style_c";
  try {
    const [summary, player, god] = await Promise.all([
      fetchWindowView<WorldSummaryView & { readonly kind: "world_summary" }>({ kind: "world_summary" }),
      fetchWindowView<CharacterView & { readonly kind: "character_detail" }>({ kind: "character_detail", person_id: null }).catch(() => null),
      fetchWindowView<GodModeStateView & { readonly kind: "god_mode_state" }>({ kind: "god_mode_state" }).catch(() => null),
    ]);
    const seasonName = SEASON_NAMES[summary.season % 4] ?? String(summary.season);
    const lines: ConsoleLogEntry[] = [
      {
        text: `World: Year ${summary.year} (${seasonName}) · Living: ${summary.living_count} · Places: ${summary.place_count} · Observer: ${summary.observer_mode ? "ON" : "OFF"} · Sandbox: ${god?.sandbox_enabled ? "ON" : "OFF"}`,
        kind: "cyan",
      },
      { text: `Fighter Style: ${style === "chibi" ? "chibi" : "painted (style_c)"}`, kind: "muted" },
    ];
    if (player !== null) {
      lines.push({
        text: `Player: ${player.name} (${player.person_id}) · ${player.realm_name} [idx=${player.realm_index}, stage=${player.stage}, lv=${player.level}] · Stones: ${Math.round(player.balance_lt)} LT`,
        kind: "ok",
      });
      lines.push({
        text: `Location: ${player.location_name ?? "?"} (${player.location_id ?? "-"}) · Sect: ${player.sect_name ?? "None"} · Arts: ${player.plain_arts.length}`,
        kind: "info",
      });
    } else {
      lines.push({ text: "No active player character loaded yet.", kind: "muted" });
    }
    return infoLines(lines);
  } catch (err: unknown) {
    const msg = err instanceof Error ? err.message : String(err);
    return infoLines([
      { text: `Session not loaded (${msg}).`, kind: "muted" },
      { text: `Fighter Style: ${style === "chibi" ? "chibi" : "painted (style_c)"} · Showcase fights & VFX commands work without a save.`, kind: "info" },
    ]);
  }
}

function cmdOpen(args: readonly string[], ctx: DebugCommandContext): DebugCommandResult {
  const target = (args[0] ?? "list").trim().toLowerCase();
  if (target === "list" || target.length === 0) {
    return infoLines([{ text: `Screens (${OPEN_SCREENS.length}): ${OPEN_SCREENS.join(", ")}`, kind: "cyan" }]);
  }
  const spec = OPEN_SCREEN_MAP[target];
  if (spec === undefined) return errLine(`Unknown screen '${target}'. Run 'open list' to see supported screens.`);
  if (spec.settings) {
    if (ctx.openSettings !== undefined) ctx.openSettings();
    else if (typeof window !== "undefined") window.dispatchEvent(new CustomEvent("ttd:open-settings"));
    return okLines("Opened Settings modal.");
  }
  if (spec.overlay) {
    if (ctx.openOverlay === undefined) return errLine(`Overlay '${spec.kind}' requires active shell session.`);
    ctx.openOverlay(spec.kind, args[1] ?? "");
    return okLines(`Opened overlay '${spec.kind}'.`);
  }
  (ctx.navigateWindow ?? navigateToWindow)(spec.kind, args[1] ?? "", args[2] ?? "");
  return okLines(`Opened screen '${spec.kind}'${args[1] ? ` (subject: ${args[1]})` : ""}.`);
}

async function cmdStyle(args: readonly string[]): Promise<DebugCommandResult> {
  const raw = (args[0] ?? "").trim().toLowerCase();
  if (raw.length === 0) {
    const cur = getCachedPersistedSettings().fighter_style ?? "style_c";
    return infoLines([{ text: `Current fighter style: ${cur === "chibi" ? "chibi" : "painted (style_c)"}. Usage: style <painted|chibi>`, kind: "cyan" }]);
  }
  const normalized = normalizeFighterStyleValue(raw);
  if (normalized === null) return errLine(`Invalid style '${raw}'. Use 'style painted' or 'style chibi'.`);
  await patchPersistedSettings({ fighter_style: normalized });
  const res = await dispatchWindowCommand({
    kind: "update_settings",
    settings: partialSettingsPatch({ fighter_style: normalized }),
  });
  if (!res.ok) return errLine(`Fighter style saved locally, but the host refused it: ${res.message}`);
  return okLines(`Fighter style switched live to ${normalized === "chibi" ? "chibi" : "painted (style_c)"}.`);
}

async function runLivePracticeViaHost(opponentId: string | null): Promise<FightPlaybackView> {
  const client = await ensureWindowClient({ autoImportWorld: false });
  const env = makeWireEnvelope(
    { kind: "command", command: { kind: "run_practice_fight", opponent_id: opponentId, seed: nextPracticeSeed() }, locale: "en" },
    "en",
  );
  const res = await client.post(env, { timeoutMs: 30_000 });
  if (!res.ok) throw new Error(res.error.message);
  const reply = parseWireReply(res.payloadJson);
  if (reply.kind !== "fight_playback") {
    throw new Error(reply.kind === "error" ? reply.error.message : `Unexpected reply kind: ${reply.kind}`);
  }
  notifySharedRevision("sim");
  return reply;
}

async function cmdFight(args: readonly string[], ctx: DebugCommandContext): Promise<DebugCommandResult> {
  const sub = (args[0] ?? "tier3").trim().toLowerCase();
  if (sub === "random" || sub === "blind") {
    try {
      const opp = args[1] && args[1].trim().length > 0 ? args[1].trim() : null;
      const pb = await runLivePracticeViaHost(opp);
      pushDebugFight(ctx, pb);
      return okLines(`Started live ${sub} practice fight: ${pb.side_a.name} vs ${pb.side_b.name} (${pb.log_rows.length} rows).`);
    } catch (err: unknown) {
      return errLine(`Live fight unavailable (${err instanceof Error ? err.message : String(err)}). Load a world first or run 'fight living' / 'fight tier3'.`);
    }
  }

  const bundle = await (ctx.bundleLoader ?? loadDebugConsoleBundle)();
  if (sub === "tribulation" && (args[1] ?? "").trim().toLowerCase() === "list") {
    const q = (args[2] ?? "").trim().toLowerCase();
    const keys = q.length > 0
      ? bundle.tribulationBossKeys.filter((k) => {
          const def = bundle.tribulationDefsById[k.toLowerCase()];
          return k.toLowerCase().includes(q) || (def?.name.toLowerCase().includes(q) ?? false);
        })
      : bundle.tribulationBossKeys;
    return infoLines([
      { text: `Tribulation bosses (${keys.length}):`, kind: "cyan" },
      ...keys.map((k) => {
        const def = bundle.tribulationDefsById[k.toLowerCase()];
        return { text: `  ${k}${def ? ` · ${def.name}` : ""}`, kind: "info" as const };
      }),
    ]);
  }

  let pb: FightPlaybackView;
  let label: string;
  switch (sub) {
    case "tier3": pb = buildTier3ShowcaseFight(bundle); label = "Tier-3 4v4 Living Fighters Showcase"; break;
    case "dummy": pb = buildDummyShowcaseFight(bundle, args[1] ?? "all"); label = `Training Dummy (${args[1] ?? "all"})`; break;
    case "variety": {
      const all = (args[2] ?? "").toLowerCase() === "all";
      pb = buildVarietyShowcaseFight(bundle, args[1] ?? "wood", all);
      label = `Variety Audit (${args[1] ?? "wood"}${all ? " all" : ""})`;
      break;
    }
    case "clash": pb = buildClashShowcaseFight(bundle); label = "4-Wave 16v16 Clash Showcase"; break;
    case "support": pb = buildSupportShowcaseFight(bundle); label = "7-Act Support & Status Showcase"; break;
    case "wards": pb = buildWardsShowcaseFight(bundle); label = "3v2 Stacked Wards Showcase"; break;
    case "polish": pb = buildPolishShowcaseFight(bundle); label = "6-Feature Combat Polish Showcase"; break;
    case "tribulation":
      pb = buildTribulationShowcaseFight(bundle, args[1], args[2]);
      label = `Tribulation Boss: ${pb.side_b.name} (${pb.side_b.boss_id ?? ""})`;
      break;
    case "living":
      pb = buildLivingDuelShowcaseFight(bundle, args[1], args[2]);
      label = `Living Duel: ${pb.side_a.name} (${pb.side_a.cast_key ?? ""}) vs ${pb.side_b.name} (${pb.side_b.cast_key ?? ""})`;
      break;
    case "beast":
      pb = buildBeastShowcaseFight(bundle, args[1]);
      label = `Spirit Beast: ${pb.side_b.name} (${pb.side_b.boss_id ?? ""})`;
      break;
    default:
      return errLine(`Unknown fight mode '${sub}'. Try: tier3, dummy, variety, clash, support, wards, polish, tribulation, living, beast, random.`);
  }
  pushDebugFight(ctx, pb);
  return okLines(`Launched ${label} (${pb.log_rows.length} rows, ${(pb.duration_ms / 1000).toFixed(1)}s).`);
}

async function cmdVfx(args: readonly string[], ctx: DebugCommandContext): Promise<DebugCommandResult> {
  const bundle = await (ctx.bundleLoader ?? loadDebugConsoleBundle)();
  const first = (args[0] ?? "list").trim();
  if (first.toLowerCase() === "list" || first.length === 0) {
    const q = (args[1] ?? "").trim().toLowerCase();
    const all = [...bundle.artIds, ...bundle.talismanIds, "tribulation_strike"];
    const matches = q.length > 0 ? all.filter((id) => id.toLowerCase().includes(q)) : all;
    return infoLines([
      { text: `VFX recipes matching '${q || "*"}' (${matches.length} total):`, kind: "cyan" },
      { text: matches.slice(0, 30).join(", ") + (matches.length > 30 ? ` (+${matches.length - 30} more)` : ""), kind: "info" },
    ]);
  }
  const side = parseSide(args[1], "A");
  pushDebugFight(ctx, buildSingleVfxPreviewFight(bundle, first, side));
  return okLines(`Auditioning VFX '${first}' on Side ${side}.`);
}

function cmdVfxFlipbook(args: readonly string[], ctx: DebugCommandContext): DebugCommandResult {
  const pathArg = (args[0] ?? "").trim();
  if (pathArg.length === 0) return errLine("Usage: vfx_flipbook <path> [cols] [rows] [A|B] [duration_ms]");
  const cols = Math.max(1, Number.parseInt(args[1] ?? "4", 10) || 4);
  const rows = Math.max(1, Number.parseInt(args[2] ?? "4", 10) || 4);
  const side = parseSide(args[3], "A");
  const durationMs = Math.max(250, Number.parseInt(args[4] ?? "1200", 10) || 1200);
  const { playback, customVfxRecipe } = buildFlipbookPreviewFight(pathArg, cols, rows, side, durationMs);
  pushDebugFight(ctx, playback, customVfxRecipe);
  return okLines(`Auditioning flipbook ${customVfxRecipe.flipbookPath} (${cols}x${rows}, ${durationMs}ms) on Side ${side}.`);
}

async function cmdWard(args: readonly string[], ctx: DebugCommandContext): Promise<DebugCommandResult> {
  const bundle = await (ctx.bundleLoader ?? loadDebugConsoleBundle)();
  const action = (args[0] ?? "raise").trim().toLowerCase();
  if (action === "list") {
    const q = (args[1] ?? "").trim().toLowerCase();
    const matches = q.length > 0 ? bundle.wardIds.filter((id) => id.toLowerCase().includes(q)) : bundle.wardIds;
    return infoLines([
      { text: `Wards (${matches.length}):`, kind: "cyan" },
      { text: matches.slice(0, 24).join(", ") + (matches.length > 24 ? ` (+${matches.length - 24} more)` : ""), kind: "info" },
    ]);
  }
  if (action !== "raise" && action !== "absorb" && action !== "crack" && action !== "shatter" && action !== "clear") {
    return errLine("Usage: ward <raise|absorb|crack|shatter|clear|list> [A|B] [ward_id]");
  }
  const side = parseSide(args[1], "A");
  const wardId = args.slice(2).join(" ").trim() || "Golden Bell (Kim Chung Tráo)";
  pushDebugFight(ctx, buildSingleWardPreviewFight(bundle, action, side, wardId));
  return okLines(`Auditioning ward '${action}' (${wardId}) on Side ${side}.`);
}

/** Executes one raw console command line and returns structured colored output lines. */
export async function executeDebugCommand(
  rawLine: string,
  ctx: DebugCommandContext = {},
): Promise<DebugCommandResult> {
  const tokens = tokenizeCommand(rawLine);
  if (tokens.length === 0) return { ok: true, lines: [] };
  const cmdKey = resolveCommandKey(tokens[0] ?? "");
  if (cmdKey === null) return errLine(`Unknown command '${tokens[0] ?? ""}'. Type 'help' to list available commands.`);
  const args = tokens.slice(1);
  try {
    switch (cmdKey) {
      case "help": return cmdHelp(args);
      case "clear": return { ok: true, lines: [], clear: true };
      case "state": return await cmdState();
      case "open": return cmdOpen(args, ctx);
      case "style": return await cmdStyle(args);
      case "fight": return await cmdFight(args, ctx);
      case "vfx": return await cmdVfx(args, ctx);
      case "vfx_flipbook": return cmdVfxFlipbook(args, ctx);
      case "ward": return await cmdWard(args, ctx);
      default: return await executeWorldSandboxCommand(cmdKey, args, ctx);
    }
  } catch (err: unknown) {
    return errLine(`Command '${cmdKey}' failed: ${err instanceof Error ? err.message : String(err)}`);
  }
}
