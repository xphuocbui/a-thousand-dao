/**
 * Stateless async session helpers extracted from `use_world_session.ts` to keep
 * `use_world_session.ts` comfortably under 600 LOC.
 */

import type { Command, FrontendBlock, Locale, TooltipView, WireReply, WireRequest } from "@ttd/bridge-types";
import {
  EXTENDED_TIMEOUT_COMMANDS,
  HEAVY_COMMAND_RPC_TIMEOUT_MS,
  WORLD_REPLACE_COMMANDS,
  isWorldReplaceCommand,
  type PortGameClient,
  type SimErrorWithDomain,
} from "../../client/port_protocol.js";
import { ADVANCE_SEASON_TIMEOUT_MS } from "../hud/web_autosave_helpers.js";
import { PSEUDO_LOCALE, trUiText, type SupportedUiLocale } from "../../l10n/index.js";
import {
  Y200_FIXTURE_URL,
  ensureSharedGameDataLoaded,
  focusVerbToTurnVerb,
  makeWireEnvelope,
  markSharedWorldLoaded,
  parseWireReply,
  toWireLocale,
  waitForSharedClient,
} from "./shared_session.js";

export { WORLD_REPLACE_COMMANDS };
export const MAX_TOOLTIP_CACHE_ENTRIES = 64;

/** Commands requiring game definitions to be indexed before dispatch. */
const DATA_PRELOAD_COMMANDS: ReadonlySet<Command["kind"]> = new Set([
  "new_game",
  "import_godot_json",
  "load_ttd2",
  "load_from_slot",
]);

/** Converts a non-ok transport/domain `Reply` error into a structured `WireReply` (`RC08-P1-01`). */
export function transportErrorToWireReply(err: SimErrorWithDomain): WireReply {
  if (err.code === "sim_fault" && err.domainCode === undefined) {
    return { kind: "sim_fault", reason: err.message };
  }
  return {
    kind: "error",
    error: {
      code: err.domainCode ?? err.code,
      message: err.message,
    },
  };
}

/** Throws an `Error` carrying `errorCode` (so toasts can localize it) if a `WireReply` is `error` or `sim_fault`. */
export function assertWireReplyOk(reply: WireReply): void {
  if (reply.kind === "error") {
    throw Object.assign(new Error(reply.error.message), { errorCode: reply.error.code });
  }
  if (reply.kind === "sim_fault") {
    throw Object.assign(new Error(reply.reason), { errorCode: "sim_fault" });
  }
}

/** Computes top-level and nested `map_traveler_filter` dirty keys changed between `base` and `incoming` (`RC15-8A-P1-04`). */
export function computeFrontendDirtyKeys(
  base: FrontendBlock | null,
  incoming: FrontendBlock,
): Set<string> {
  const dirty = new Set<string>();
  if (base === null) {
    for (const k of [
      "outliner_pins",
      "focus_baselines",
      "once_per_bottleneck",
      "once_per_lifespan",
      "observer_last_run_speed",
      "observer_auto_pause",
      "observer_drawer_open",
      "map_traveler_filter.mortal",
      "map_traveler_filter.observer",
      "observer_map_lens",
      "outliner_pins_structured",
      "focus_baselines_structured",
      "first_steps_dismissed",
      "first_steps_done",
    ]) {
      dirty.add(k);
    }
    return dirty;
  }
  if (JSON.stringify(incoming.outliner_pins) !== JSON.stringify(base.outliner_pins)) dirty.add("outliner_pins");
  if (JSON.stringify(incoming.focus_baselines) !== JSON.stringify(base.focus_baselines)) dirty.add("focus_baselines");
  if (incoming.once_per_bottleneck !== base.once_per_bottleneck) dirty.add("once_per_bottleneck");
  if (incoming.once_per_lifespan !== base.once_per_lifespan) dirty.add("once_per_lifespan");
  if (incoming.observer_last_run_speed !== base.observer_last_run_speed) dirty.add("observer_last_run_speed");
  if (JSON.stringify(incoming.observer_auto_pause) !== JSON.stringify(base.observer_auto_pause)) dirty.add("observer_auto_pause");
  if (incoming.observer_drawer_open !== base.observer_drawer_open) dirty.add("observer_drawer_open");
  if (incoming.map_traveler_filter.mortal !== base.map_traveler_filter.mortal) dirty.add("map_traveler_filter.mortal");
  if (incoming.map_traveler_filter.observer !== base.map_traveler_filter.observer) dirty.add("map_traveler_filter.observer");
  if (incoming.observer_map_lens !== base.observer_map_lens) dirty.add("observer_map_lens");
  if (JSON.stringify(incoming.outliner_pins_structured) !== JSON.stringify(base.outliner_pins_structured)) dirty.add("outliner_pins_structured");
  if (JSON.stringify(incoming.focus_baselines_structured) !== JSON.stringify(base.focus_baselines_structured)) dirty.add("focus_baselines_structured");
  if (incoming.first_steps_dismissed !== base.first_steps_dismissed) dirty.add("first_steps_dismissed");
  if (JSON.stringify(incoming.first_steps_done) !== JSON.stringify(base.first_steps_done)) dirty.add("first_steps_done");
  return dirty;
}

/** Applies strictly the marked `dirtyKeys` from `source` onto `target` so explicit reverts to baseline survive coalescing (`RC15-8A-P1-04`). */
export function applyFrontendDirtyKeys(
  target: FrontendBlock,
  source: FrontendBlock,
  dirtyKeys: ReadonlySet<string>,
): FrontendBlock {
  if (dirtyKeys.size === 0) return target;
  return {
    outliner_pins: dirtyKeys.has("outliner_pins") ? source.outliner_pins : target.outliner_pins,
    focus_baselines: dirtyKeys.has("focus_baselines") ? source.focus_baselines : target.focus_baselines,
    once_per_bottleneck: dirtyKeys.has("once_per_bottleneck") ? source.once_per_bottleneck : target.once_per_bottleneck,
    once_per_lifespan: dirtyKeys.has("once_per_lifespan") ? source.once_per_lifespan : target.once_per_lifespan,
    observer_last_run_speed: dirtyKeys.has("observer_last_run_speed") ? source.observer_last_run_speed : target.observer_last_run_speed,
    observer_auto_pause: dirtyKeys.has("observer_auto_pause") ? source.observer_auto_pause : target.observer_auto_pause,
    observer_drawer_open: dirtyKeys.has("observer_drawer_open") ? source.observer_drawer_open : target.observer_drawer_open,
    map_traveler_filter: {
      mortal: dirtyKeys.has("map_traveler_filter.mortal") ? source.map_traveler_filter.mortal : target.map_traveler_filter.mortal,
      observer: dirtyKeys.has("map_traveler_filter.observer") ? source.map_traveler_filter.observer : target.map_traveler_filter.observer,
    },
    observer_map_lens: dirtyKeys.has("observer_map_lens") ? source.observer_map_lens : target.observer_map_lens,
    outliner_pins_structured: dirtyKeys.has("outliner_pins_structured") ? source.outliner_pins_structured : target.outliner_pins_structured,
    focus_baselines_structured: dirtyKeys.has("focus_baselines_structured") ? source.focus_baselines_structured : target.focus_baselines_structured,
    first_steps_dismissed: dirtyKeys.has("first_steps_dismissed") ? source.first_steps_dismissed : target.first_steps_dismissed,
    first_steps_done: dirtyKeys.has("first_steps_done") ? source.first_steps_done : target.first_steps_done,
  };
}

/** Merges an updated `FrontendBlock` onto a queued block, keeping explicit revert values (`RC15-8A-P1-04`). */
export function mergeFrontendPatch(
  prev: FrontendBlock | null,
  incoming: FrontendBlock,
  baseline: FrontendBlock | null,
  dirtyKeys?: ReadonlySet<string>,
): FrontendBlock {
  if (prev === null) {
    return incoming;
  }
  if (dirtyKeys !== undefined) {
    return applyFrontendDirtyKeys(prev, incoming, dirtyKeys);
  }
  if (baseline === null) {
    return incoming;
  }
  return applyFrontendDirtyKeys(prev, incoming, computeFrontendDirtyKeys(baseline, incoming));
}

/** Inserts a resolved tooltip into a bounded insertion-order LRU cache. */
export function setBoundedTooltip(
  map: Map<string, TooltipView>,
  key: string,
  value: TooltipView,
): void {
  if (map.has(key)) {
    map.delete(key);
  }
  map.set(key, value);
  while (map.size > MAX_TOOLTIP_CACHE_ENTRIES) {
    const oldest = map.keys().next();
    if (oldest.done) break;
    map.delete(oldest.value);
  }
}

/** Time allowed for a command; undefined keeps the transport default. A run of several seasons gets the heavy budget (`T-058`). */
export function resolveSessionCommandTimeoutMs(command: Command): number | undefined {
  if (EXTENDED_TIMEOUT_COMMANDS.has(command.kind)) return HEAVY_COMMAND_RPC_TIMEOUT_MS;
  if (command.kind !== "run_turn_verb") return undefined;
  return (command.count ?? 1) === 1 ? ADVANCE_SEASON_TIMEOUT_MS : HEAVY_COMMAND_RPC_TIMEOUT_MS;
}

/** Dispatches a single typed `Command` to the shared `SimHost` client (never throws on domain or transport errors). */
export async function executeSessionCommand(
  command: Command,
  locale: Locale,
  onStatus: (msg: string) => void,
): Promise<{ readonly reply: WireReply; readonly replacedWorld: boolean }> {
  try {
    const uiLang: SupportedUiLocale =
      locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
    if (DATA_PRELOAD_COMMANDS.has(command.kind)) {
      await ensureSharedGameDataLoaded(onStatus);
    }
    if (command.kind === "new_game") {
      onStatus(
        trUiText(
          uiLang,
          "Generating new world… this may take a moment.",
          "Đang kiến tạo thế giới mới… xin chờ giây lát.",
          "正在生成新世界…请稍候。",
        ),
      );
    } else if (command.kind === "import_godot_json" || command.kind === "load_ttd2") {
      onStatus(
        trUiText(
          uiLang,
          "Loading world chronicle…",
          "Đang tải sử ký thế giới…",
          "正在加载世界存档…",
        ),
      );
    }
    const c = await waitForSharedClient();
    const wireLocale = toWireLocale(locale);
    const req: WireRequest = { kind: "command", command, locale: wireLocale };
    const timeoutMs = resolveSessionCommandTimeoutMs(command);
    const res = await c.post(makeWireEnvelope(req, wireLocale), timeoutMs === undefined ? undefined : { timeoutMs });
    if (!res.ok) {
      return {
        reply: transportErrorToWireReply(res.error as SimErrorWithDomain),
        replacedWorld: false,
      };
    }
    const reply = parseWireReply(res.payloadJson);
    const replacedWorld =
      reply.kind !== "error" &&
      reply.kind !== "sim_fault" &&
      isWorldReplaceCommand(command);
    return { reply, replacedWorld };
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    return {
      reply: { kind: "error", error: { code: "client_error", message } },
      replacedWorld: false,
    };
  }
}

/** Imports `y200_prestate.json` via Electron disk path when available, else renderer fetch. */
export async function executeImportY200(
  client: PortGameClient,
  locale: string,
  onStatus: (msg: string) => void,
): Promise<void> {
  const uiLang: SupportedUiLocale =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  await ensureSharedGameDataLoaded(onStatus);
  if (
    client.transport === "electron" &&
    typeof window !== "undefined" &&
    typeof window.ttdDesktop?.importY200Fixture === "function"
  ) {
    onStatus(trUiText(uiLang, "Importing Y200 world from disk...", "Đang nhập thế giới Y200 từ ổ đĩa...", "正在从磁盘导入 Y200 世界..."));
    const directRes = await window.ttdDesktop.importY200Fixture();
    if (!directRes.ok) throw new Error(directRes.error ?? trUiText(uiLang, "Direct Y200 fixture import failed", "Nhập thế giới Y200 trực tiếp thất bại", "直接导入 Y200 世界失败"));
  } else {
    onStatus(trUiText(uiLang, "Fetching Y200 fixture...", "Đang tải tệp thế giới Y200...", "正在获取 Y200 预设世界..."));
    const response = await fetch(Y200_FIXTURE_URL);
    if (!response.ok) throw new Error(`HTTP ${response.status} loading ${Y200_FIXTURE_URL}`);
    const jsonText = await response.text();
    onStatus(trUiText(uiLang, "Importing Y200 world...", "Đang nhập thế giới Y200...", "正在导入 Y200 世界..."));
    const wireLocale = toWireLocale(locale);
    const res = await client.post(
      makeWireEnvelope(
        { kind: "command", command: { kind: "import_godot_json", json: jsonText }, locale: wireLocale },
        wireLocale,
      ),
      { timeoutMs: HEAVY_COMMAND_RPC_TIMEOUT_MS },
    );
    if (!res.ok) throw new Error(res.error.message);
    const reply = parseWireReply(res.payloadJson);
    if (reply.kind === "error") throw new Error(reply.error.message);
    if (reply.kind === "sim_fault") throw new Error(reply.reason);
  }
  markSharedWorldLoaded(true);
}

/** Builds the wire command for advancing a season (observer-only or player Focus verb). */
export function buildAdvanceSeasonCommand(
  useObserverOnly: boolean,
  focusVerb: string,
  targetId: string | null,
): Command {
  if (useObserverOnly) {
    return { kind: "pass_season", observer_only: true };
  }
  return {
    kind: "run_turn_verb",
    verb: focusVerbToTurnVerb(focusVerb),
    count: 1,
    target_id: targetId,
  };
}
