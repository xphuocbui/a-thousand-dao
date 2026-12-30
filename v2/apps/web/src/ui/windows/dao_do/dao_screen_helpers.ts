/**
 * Pure & async helpers extracted from `DaoDoScreen.tsx` so it stays well below
 * the 600 LOC ceiling (`RC508-P0-05`, `RC508-P2-25`, `RC508-P2-27`, `RC508-P2-29`,
 * `RC507-P1-09`, `RC507-P3-18`).
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import type {
  CharacterView,
  DaoDoView,
  DaoWayGraphView,
  Locale,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import { playDaoActionCue } from "../../../audio/dao_do_cues.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import type { PortGameClient } from "../../../client/port_protocol.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import type { DaoCanvasBindOptions, DaoDoScene } from "../../../render/dao_do/dao_scene.js";
import { MAX_PROJECTED_LABELS } from "../../../render/dao_do/dao_scene.js";
import { NODE_KIND_KEYSTONE, NODE_KIND_START, type GraphScenePayload, type ProjectedNodeLabel } from "../../../render/dao_do/types.js";
import type { ResourceScope } from "../../../render/resource_scope.js";
import type { WebGLHost } from "../../../render/webgl_host.js";
import { formatUserCommandError } from "../../components/window_runtime.js";
import {
  fetchWayGraph,
  type DaoCommandPayload,
  type DaoUiCatalogs,
} from "./dao_data_client.js";

/** Formats a thrown Dao Do command/view error into a localized player-facing notice. */
export function formatDaoErr(err: unknown, locale: SupportedUiLocale): string {
  const errorCode =
    typeof err === "object" && err !== null && typeof (err as { errorCode?: unknown }).errorCode === "string"
      ? (err as { errorCode: string }).errorCode
      : null;
  const message = err instanceof Error ? err.message : String(err);
  return formatUserCommandError({ ok: false, message, errorCode }, locale);
}

/** Dispatches the matching Rosewood audio cue for a committed Dao Do command. */
export function playDaoCommandSfx(cmd: DaoCommandPayload, newlyUnlocked: boolean): void {
  if (cmd.kind === "dao_choose_start") playDaoActionCue("choose_start");
  else if (cmd.kind === "side_tree_apply") playDaoActionCue("side_tree_apply");
  else if (cmd.kind === "side_tree_unallocate") playDaoActionCue("side_tree_unallocate");
  else if (cmd.kind === "way_unallocate") playDaoActionCue("way_unallocate");
  else if (cmd.kind === "way_apply" && cmd.way_id !== "decline") {
    playGameSfx(newlyUnlocked ? "sfx_way_unlock_guqin" : "sfx_daodo_mark_allocate");
  } else if (cmd.kind === "dao_apply_mastery") {
    playGameSfx("sfx_daodo_notable_unlock");
  } else if (cmd.kind === "dao_unallocate_mastery") {
    playGameSfx("sfx_respec_meridian_clear");
  } else if (cmd.kind === "way_apply") {
    playUiCue("button_click");
  }
}

/** Writes projected Dao node labels into the preallocated DOM label pool (0 idle allocations). */
export function applyProjectedLabelsToPool(
  pool: ReadonlyArray<HTMLDivElement | null>,
  labels: readonly ProjectedNodeLabel[],
): void {
  for (let i = 0; i < MAX_PROJECTED_LABELS; i += 1) {
    const el = pool[i];
    if (!el) continue;
    const item = labels[i];
    if (!item) {
      el.style.display = "none";
      continue;
    }
    el.style.display = "block";
    el.style.transform = `translate(${item.screenX + 10}px, ${item.screenY - 9}px)`;
    el.textContent = item.text;
    const baseClass = item.isSelected
      ? "dao-node-label dao-node-label-selected"
      : item.isMatch
        ? "dao-node-label dao-node-label-match"
        : item.kindCode === NODE_KIND_START
          ? "dao-node-label dao-node-label-start"
          : item.kindCode === NODE_KIND_KEYSTONE
            ? "dao-node-label dao-node-label-keystone"
            : "dao-node-label";
    el.className = item.isAmbient === true ? `${baseClass} dao-node-label-ambient` : baseClass;
  }
}

/** Reads the active wire locale from `[data-locale]` or falls back to `fallback`. */
export function readDaoWireLocale(fallback: Locale): Locale {
  if (typeof document === "undefined") return fallback;
  const raw = document.querySelector("[data-locale]")?.getAttribute("data-locale") ?? fallback;
  return raw === "vi" || raw === "zh_CN" || raw === "en_PSEUDO" ? raw : "en";
}

type DaoDoSceneWithOptions = DaoDoScene & {
  bindCanvasEvents(
    canvas: HTMLCanvasElement,
    scope: ResourceScope,
    optsOrIsInteractive?: (() => boolean) | DaoCanvasBindOptions,
  ): void;
};

/** Picks the nearest graph node in direction `(dx, dy)` from `fromRawId` (`IC-W17-M4-INT-01`). */
export function findDirectionalNeighborNode(
  payload: Pick<GraphScenePayload, "rawIds" | "denseByRaw" | "posX" | "posY"> | null,
  fromRawId: number | null,
  dx: number,
  dy: number,
): number | null {
  if (payload === null || payload.rawIds.length === 0) return null;
  const dirLen = Math.hypot(dx, dy);
  if (dirLen === 0) return null;
  const ux = dx / dirLen;
  const uy = dy / dirLen;
  const startDense = fromRawId !== null ? payload.denseByRaw.get(fromRawId) : undefined;
  if (startDense === undefined) return payload.rawIds[0] ?? null;
  const ox = payload.posX[startDense] ?? 0;
  const oy = payload.posY[startDense] ?? 0;
  let bestRawId: number | null = null;
  let bestScore = Number.POSITIVE_INFINITY;
  for (let i = 0; i < payload.rawIds.length; i += 1) {
    if (i === startDense) continue;
    const vx = (payload.posX[i] ?? 0) - ox;
    const vy = (payload.posY[i] ?? 0) - oy;
    const dist = Math.hypot(vx, vy);
    if (dist < 1e-4) continue;
    const dot = (vx * ux + vy * uy) / dist;
    if (dot < 0.35) continue;
    const score = dist / Math.max(0.35, dot * dot);
    if (score < bestScore) {
      bestScore = score;
      bestRawId = payload.rawIds[i] ?? null;
    }
  }
  return bestRawId;
}

/** Reads `has_pending_glimpse` from typed `DaoDoView`. */
export function readPendingGlimpse(state: DaoDoView | null): boolean {
  return state?.has_pending_glimpse === true;
}

/** Reads optional `pending_glimpse_way_id` from typed `DaoDoView`. */
export function readPendingGlimpseWayId(state: DaoDoView | null): string | null {
  const raw = state?.pending_glimpse_way_id;
  return typeof raw === "string" && raw.trim().length > 0 ? raw.trim() : null;
}

/** Detects `glimpse_waiting` errors so the recovery banner always activates even on legacy saves. */
export function isGlimpseWaitingError(err: unknown): boolean {
  if (typeof err === "object" && err !== null) {
    const rec = err as { readonly errorCode?: unknown; readonly code?: unknown; readonly message?: unknown };
    if (rec.errorCode === "glimpse_waiting" || rec.code === "glimpse_waiting") return true;
    if (typeof rec.message === "string" && rec.message.toLowerCase().includes("glimpse_waiting")) return true;
  }
  return err instanceof Error && err.message.toLowerCase().includes("glimpse_waiting");
}

/** Resolves the first Way ID to load when switching to "The Way" tab without hardcoded `"am"`. */
export function resolveInitialWayId(
  state: DaoDoView | null,
  catalogs: DaoUiCatalogs | undefined,
): string {
  return (
    readPendingGlimpseWayId(state) ??
    state?.unlocked_ways[0]?.way_id ??
    state?.glimpse_offers[0]?.way_id ??
    catalogs?.ways[0]?.id ??
    ""
  );
}

/** Resolves the real Way ID for a completed `way_glimpse` without regex-parsing localized messages. */
export function resolveGlimpsedWayId(
  cmd: DaoCommandPayload,
  prevState: DaoDoView | null,
  nextState: DaoDoView,
): string {
  if (cmd.kind !== "way_glimpse") return "";
  return (
    readPendingGlimpseWayId(nextState) ??
    prevState?.glimpse_offers.find((o) => o.slot_index === cmd.slot_index)?.way_id ??
    nextState.glimpse_offers.find((o) => o.slot_index === cmd.slot_index)?.way_id ??
    ""
  );
}

/** Resolves the real `start_id` for a Way before sending `way_apply` unlock (never hardcoded `0`). */
export async function resolveWayUnlockStartId(
  client: PortGameClient,
  wayId: string,
  startIdHint: number,
  activeWay: DaoWayGraphView | null,
  personId: string | null,
): Promise<{ readonly startId: number; readonly loadedWay: DaoWayGraphView | null }> {
  if (startIdHint > 0) return { startId: startIdHint, loadedWay: null };
  if (activeWay !== null && activeWay.way_id === wayId && activeWay.start_id > 0) {
    return { startId: activeWay.start_id, loadedWay: null };
  }
  const loadedWay = await fetchWayGraph(client, wayId, personId);
  return { startId: loadedWay.start_id, loadedWay };
}

/** Samples diverse living NPC opponent IDs for the 24-bout Dao benchmark (never empty `[]`). */
export async function fetchBenchmarkOpponentIds(
  client: PortGameClient,
  excludePersonId: string | null,
  locale: Locale,
): Promise<readonly string[]> {
  try {
    const req: WireRequest = {
      kind: "view",
      view: {
        kind: "character_finder",
        query: "",
        realm_filter: null,
        sect_filter: null,
        alive_only: true,
        offset: 0,
        limit: 48,
      },
      locale,
    };
    const res = await client.post(
      { kind: req.kind, locale, payloadJson: JSON.stringify(req) },
      { timeoutMs: 15_000 },
    );
    if (!res.ok) return [];
    const reply = JSON.parse(res.payloadJson) as WireReply;
    if (reply.kind !== "character_finder") return [];
    const rows = reply.rows
      .map((r) => r.person_id)
      .filter((id) => id.length > 0 && id !== excludePersonId);
    if (rows.length <= 24) return rows;
    // Spread across the ranked window so opponents span multiple tiers rather than 24 clones.
    const picked: string[] = [];
    const step = rows.length / 24;
    for (let i = 0; i < 24; i += 1) {
      const id = rows[Math.min(rows.length - 1, Math.floor(i * step))];
      if (id !== undefined && !picked.includes(id)) picked.push(id);
    }
    return picked;
  } catch {
    return [];
  }
}

/** Reads player spiritual-root element keys (`purity > 0`) for marking matching start nodes. */
export async function fetchPlayerRootElements(
  client: PortGameClient,
  personId: string | null,
  locale: Locale,
): Promise<readonly string[]> {
  try {
    const req: WireRequest = {
      kind: "view",
      view: { kind: "character_detail", person_id: personId },
      locale,
    };
    const res = await client.post(
      { kind: req.kind, locale, payloadJson: JSON.stringify(req) },
      { timeoutMs: 15_000 },
    );
    if (!res.ok) return [];
    const reply = JSON.parse(res.payloadJson) as WireReply;
    if (reply.kind !== "character_detail") return [];
    const charView = reply as CharacterView;
    const out: string[] = [];
    for (const row of charView.stats) {
      if (row.key.startsWith("linh_can_") && Number.isFinite(row.total) && row.total > 0) {
        out.push(row.key.slice("linh_can_".length).toLowerCase());
      }
    }
    return out;
  } catch {
    return [];
  }
}

/** Forwards interactive gate & keyboard navigation callbacks to `DaoDoScene.bindCanvasEvents` (`IC-W17-M4-INT-01`). */
export function bindDaoSceneEvents(
  scene: DaoDoScene,
  canvas: HTMLCanvasElement,
  scope: ResourceScope,
  optsOrIsInteractive: (() => boolean) | DaoCanvasBindOptions,
): void {
  (scene as DaoDoSceneWithOptions).bindCanvasEvents(canvas, scope, optsOrIsInteractive);
}

/**
 * Defers map remount across direct Fight <-> Dao Do switches so swapping full-screen
 * WebGL scenes does not mount and immediately dispose the campaign map.
 */
export function scheduleMapRemountIfIdle(webglHost: WebGLHost): void {
  queueMicrotask(() => {
    if (webglHost.stats().mounted) return;
    if (document.querySelector('[data-testid="fight-screen"], [data-testid="dao-do-screen"]') !== null) {
      return;
    }
    window.__ttdMapControls?.mountMap();
  });
}

/** CSS selector for modal overlays that block Dao Do canvas interaction (excludes non-modal drawers like `GodModeDrawer`). */
export const DAO_MODAL_BLOCKER_SELECTOR =
  '[role="dialog"]:not([aria-modal="false"]):not([data-testid="dao-mastery-popover"]):not([data-testid="way-glimpse-modal"]), [role="alertdialog"], [data-testid="settings-modal"], [data-testid="overlay-game_menu"], [data-testid="overlay-event_modal"]';

/** Returns true when a blocking overlay/dialog is open above Dao Do. */
export function hasBlockingDaoOverlay(): boolean {
  if (typeof document === "undefined") return false;
  return document.querySelector(DAO_MODAL_BLOCKER_SELECTOR) !== null;
}
