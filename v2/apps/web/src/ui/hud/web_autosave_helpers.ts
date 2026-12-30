/**
 * Web autosave ring helpers, `committedFrontendRef` stale guards, `AudioCue` dispatch
 * (`IC-W16-M1-12`), and `ObserverPauseEventDto` -> `ttd:season-pause` emitter (`IC-W16-M1-05`)
 * extracted from `use_world_session.ts` (`RC16-8A-P1-01`).
 */

import type {
  AudioCue,
  ObserverPauseEventDto,
  ObserverPausePacingMetaDto,
  TurnLoopReceiptDto,
} from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/ui_cues.js";
import type { PortGameClient } from "../../client/port_protocol.js";
import { saveNamedSlotFromHost } from "../overlays/game_menu_storage.js";
import { shouldThrottleRealtimePause } from "../overlays/observer_hud_projections.js";
import { makeWireEnvelope, parseWireReply } from "../shell/shared_session.js";
import { formatDateLong } from "./hud_format.js";
import type { PauseEventRow, SeasonPausePayload } from "./SeasonPauseBanner.js";
import {
  buildSeclusionDigestPausePayload,
  shouldEmitSeclusionDigest,
} from "./seclusion_digest_format.js";
import { MODAL_BLOCKER_DOMAIN_CODES, type SessionMutationQueue } from "./session_mutation_queue.js";
import { registerWorldModuleCacheClearer } from "./world_cache_registry.js";

/** Timeout budget for a single `advanceSeason` RPC matching `executeImportY200` (`W22-WEB-P1-02`). */
export const ADVANCE_SEASON_TIMEOUT_MS = 60_000;

export interface LiveWorldSaveMeta {
  readonly year: number;
  readonly season: number;
  readonly seed: string;
}

/** Dispatches wire `AudioCue[]` emitted by Rust `action_ack` / `season_report` (`IC-W16-M1-12`). */
export function dispatchReplyAudioCues(cues: readonly AudioCue[] | undefined): void {
  if (cues === undefined || cues.length === 0) return;
  for (const cue of cues) {
    if (cue.kind === "ui_click" && cue.cue_id.length > 0) {
      playUiCue(cue.cue_id);
    } else if (cue.kind === "sfx" && cue.cue_id.length > 0) {
      playGameSfx(cue.cue_id);
    }
  }
}

function normalizePauseEntityKind(
  raw: string | null | undefined,
): PauseEventRow["entityKind"] | undefined {
  if (raw === "person" || raw === "npc") return "npc";
  if (raw === "sect" || raw === "place" || raw === "arc") return raw;
  return undefined;
}

const MANDATORY_PAUSE_TRIGGERS: ReadonlySet<string> = new Set([
  "run_until_target_reached",
  "world_era_change",
  "era_shift",
]);

let lastObserverPauseWallMs: number | null = null;
registerWorldModuleCacheClearer(() => {
  lastObserverPauseWallMs = null;
});

/** Resets the real-time Observer pause throttle clock (deterministic test hook, `T-080`). */
export function resetObserverPauseThrottleForTest(): void {
  lastObserverPauseWallMs = null;
}

export interface EmitObserverPauseOptions {
  readonly speed?: string;
  readonly nowWallMs?: number;
  readonly pacing?: ObserverPausePacingMetaDto | null;
}

export interface SeclusionSeasonReplySlice {
  readonly year: number;
  readonly season: number;
  readonly turn_receipt?: TurnLoopReceiptDto | null;
}

/** Emits `ttd:season-pause` (Seclusion Digest) & `ttd:seclusion-receipts` for seclusion/multi-season turns (`T-059`). */
export function emitSeclusionTurnReceipt(
  reply: SeclusionSeasonReplySlice,
  locale: string,
): boolean {
  const receipt = reply.turn_receipt;
  if (!shouldEmitSeclusionDigest(receipt) || receipt?.digest == null) return false;
  if (typeof window !== "undefined") {
    const receipts = receipt.season_receipts ?? [];
    const detail = buildSeclusionDigestPausePayload(
      receipt.digest,
      formatDateLong(reply.year, reply.season, locale),
      locale,
      receipts,
    );
    window.dispatchEvent(new CustomEvent("ttd:season-pause", { detail }));
    if (receipts.length > 0) {
      window.dispatchEvent(
        new CustomEvent("ttd:seclusion-receipts", {
          detail: {
            receipts,
            locale,
            idPrefix: `seclusion-receipt-${reply.year}-${reply.season}`,
          },
        }),
      );
    }
  }
  return true;
}

/** Maps `ObserverPauseEventDto[]` from `SeasonReport` into a `SeasonPausePayload` (`IC-W16-M1-05`, `T-080`). */
export function buildSeasonPausePayload(
  events: readonly ObserverPauseEventDto[],
  year: number,
  season: number,
  spoilerSafeDefault: boolean,
  locale: string,
  pacingMeta?: ObserverPausePacingMetaDto | null,
): SeasonPausePayload {
  const rows: PauseEventRow[] = events.map((ev) => {
    const entityKind = normalizePauseEntityKind(ev.entity_kind);
    return {
      id: ev.id,
      triggerKey: ev.trigger_key,
      headline: ev.headline,
      isDuel: ev.is_duel,
      ...(ev.spoiler_text !== null && ev.spoiler_text !== undefined ? { spoilerText: ev.spoiler_text } : {}),
      ...(ev.replay_id !== null && ev.replay_id !== undefined ? { replayId: ev.replay_id } : {}),
      ...(entityKind !== undefined ? { entityKind } : {}),
      ...(ev.entity_id !== null && ev.entity_id !== undefined ? { entityId: ev.entity_id } : {}),
      ...(ev.detail !== null && ev.detail !== undefined ? { detail: ev.detail } : {}),
      ...(ev.category_label !== null && ev.category_label !== undefined ? { categoryLabel: ev.category_label } : {}),
      ...(ev.linked_duel_id !== null && ev.linked_duel_id !== undefined ? { linkedDuelId: ev.linked_duel_id } : {}),
      ...(ev.actor_portrait_url !== null && ev.actor_portrait_url !== undefined ? { actorPortraitUrl: ev.actor_portrait_url } : {}),
      ...(ev.actor_dead !== null && ev.actor_dead !== undefined ? { actorDead: ev.actor_dead } : {}),
      ...(ev.tile !== null && ev.tile !== undefined ? { tile: ev.tile } : {}),
      ...(ev.followup_bypass !== null && ev.followup_bypass !== undefined ? { followupBypass: ev.followup_bypass } : {}),
      ...(ev.vip_priority !== null && ev.vip_priority !== undefined ? { vipPriority: ev.vip_priority } : {}),
      ...(ev.min_realtime_gap_ms !== null && ev.min_realtime_gap_ms !== undefined ? { minRealtimeGapMs: ev.min_realtime_gap_ms } : {}),
      ...(ev.arc_id !== null && ev.arc_id !== undefined ? { arcId: ev.arc_id } : {}),
    };
  });
  const runUntilReason = events.find((e) => e.run_until_reason)?.run_until_reason ?? undefined;
  return {
    seasonLabel: formatDateLong(year, season, locale),
    ...(runUntilReason !== undefined ? { runUntilReason } : {}),
    events: rows,
    spoilerSafeDefault,
    ...(pacingMeta !== undefined && pacingMeta !== null ? { pacingMeta } : {}),
  };
}

/** Emits `ttd:season-pause` onto `window` when `SeasonReport.observer_pause_events` is non-empty (`IC-W16-M1-05`, `T-080`). */
export function emitObserverSeasonPause(
  events: readonly ObserverPauseEventDto[] | undefined,
  year: number,
  season: number,
  spoilerSafeDefault: boolean,
  locale: string,
  options?: EmitObserverPauseOptions,
): boolean {
  if (events === undefined || events.length === 0) return false;
  const nowWallMs = options?.nowWallMs ?? Date.now();
  const hasMandatoryBypass = events.some(
    (ev) =>
      MANDATORY_PAUSE_TRIGGERS.has(ev.trigger_key) ||
      ev.vip_priority === true ||
      ev.followup_bypass === true ||
      (ev.run_until_reason !== null && ev.run_until_reason !== undefined && ev.run_until_reason.length > 0),
  );
  if (!hasMandatoryBypass) {
    const gapCandidates = events
      .map((ev) => ev.min_realtime_gap_ms)
      .filter((ms): ms is number => typeof ms === "number" && ms > 0);
    const minRealtimeGapMs = gapCandidates.length > 0 ? Math.min(...gapCandidates) : undefined;
    if (
      shouldThrottleRealtimePause(
        lastObserverPauseWallMs,
        nowWallMs,
        options?.pacing,
        options?.speed ?? "1x",
        minRealtimeGapMs !== undefined ? { minRealtimeGapMs } : undefined,
      )
    ) {
      return false;
    }
  }
  lastObserverPauseWallMs = nowWallMs;
  if (typeof window !== "undefined") {
    const detail = buildSeasonPausePayload(events, year, season, spoilerSafeDefault, locale, options?.pacing);
    window.dispatchEvent(new CustomEvent("ttd:season-pause", { detail }));
  }
  return true;
}

/** Returns true ONLY when `summaryView` holds a fresh, non-stale snapshot at or beyond `committedRev` (`RC16-8A-P1-01`). */
export function shouldAcceptCommittedFrontend(
  isStale: boolean,
  snapshotRevision: number | null,
  committedRev: number,
  hasCommitted: boolean,
): boolean {
  if (isStale) return false;
  if (!hasCommitted) return true;
  return snapshotRevision !== null && snapshotRevision >= committedRev;
}

export interface SerializedWebAutosaveArgs {
  readonly getClient: () => PortGameClient | null;
  readonly getMeta: () => LiveWorldSaveMeta;
  readonly isDirty: () => boolean;
  readonly setDirty: (dirty: boolean) => void;
  readonly nextSlotSeq: () => number;
  readonly mutationQueue: SessionMutationQueue;
  readonly serialize?: boolean;
}

/**
 * Persists one rotating Web OPFS autosave (`autosave_1..3`) using live `year`/`season`/`seed`,
 * keeping `dirty = true` on storage failure and advancing the ring monotonically (`RC16-8A-P1-01`).
 */
export async function runWebAutosaveRing(args: SerializedWebAutosaveArgs): Promise<boolean> {
  const c0 = args.getClient();
  if (c0 === null || c0.transport === "electron" || !args.isDirty()) return false;
  const execute = async (): Promise<boolean> => {
    const c = args.getClient();
    if (c === null || c.transport === "electron" || !args.isDirty()) return false;
    const meta = args.getMeta();
    const slotNum = args.nextSlotSeq();
    const slotId = `autosave_${((Math.max(1, slotNum) - 1) % 3) + 1}`;
    const ok = await saveNamedSlotFromHost(
      async (sid, lbl) => {
        const res = await c.post(
          makeWireEnvelope({ kind: "command", command: { kind: "save_to_slot", slot_id: sid, label: lbl }, locale: "en" }, "en"),
        );
        return res.ok ? (parseWireReply(res.payloadJson) as { kind: string; ttd2_base64?: string }) : { kind: "error" };
      },
      slotId,
      `Autosave Y${meta.year}`,
      meta.year,
      meta.season,
      meta.seed,
      async (sid) => {
        await c.post(
          makeWireEnvelope({ kind: "command", command: { kind: "delete_save_slot", slot_id: sid }, locale: "en" }, "en"),
        );
      },
    ).catch(() => false);
    if (ok) {
      args.setDirty(false);
    }
    return ok;
  };
  if (args.serialize === false) {
    return execute();
  }
  return args.mutationQueue.enqueue(execute).catch(() => false);
}

export interface AdvanceSeasonExecDeps {
  readonly client: PortGameClient;
  readonly command: import("@ttd/bridge-types").Command;
  readonly wireLocale: import("@ttd/bridge-types").Locale;
  readonly activeLocale: string;
  readonly activeSpeed?: string;
  readonly spoilerSafeDefault: boolean;
  readonly isReconnecting: () => boolean;
  readonly formatBlocker: (code: string | undefined, locale: string) => string | null;
  readonly txPaused: () => string;
  readonly onMeta: (year: number, season: number, seasonsElapsed?: number | null) => void;
  readonly onDirtyTick: () => void;
  readonly onBumpRevision: () => void;
  readonly onError: (msg: string) => void;
  readonly onStatus: (msg: string) => void;
}

/** Executes one serialized `advanceSeason` RPC, dispatching audio cues & observer pause events (`RC16-8A-P1-01`, `IC-W16-M1-05/12`, `W22-WEB-P1-02`). */
export async function executeAdvanceSeasonRpc(
  deps: AdvanceSeasonExecDeps,
): Promise<"ok" | "stopped"> {
  const res = await deps.client.post(
    makeWireEnvelope({ kind: "command", command: deps.command, locale: deps.wireLocale }, deps.wireLocale),
    { timeoutMs: ADVANCE_SEASON_TIMEOUT_MS },
  );
  if (!res.ok) {
    const errWithDomain = res.error as import("../../client/port_protocol.js").SimErrorWithDomain;
    const domainCode = errWithDomain.domainCode;
    const blockerMsg = deps.formatBlocker(domainCode, deps.activeLocale);
    if (blockerMsg !== null) {
      deps.onError(blockerMsg);
      deps.onStatus(blockerMsg);
      deps.onBumpRevision();
      return "stopped";
    }
    if (
      domainCode === "timeout" ||
      (domainCode !== undefined && MODAL_BLOCKER_DOMAIN_CODES.has(domainCode))
    ) {
      deps.onBumpRevision();
    }
    const err = new Error(errWithDomain.message) as Error & { code?: string; domainCode?: string };
    err.code = errWithDomain.code;
    if (domainCode !== undefined) err.domainCode = domainCode;
    throw err;
  }
  const reply = parseWireReply(res.payloadJson);
  const replyErrorCode = reply.kind === "error" ? reply.error.code : undefined;
  const replyBlockerMsg =
    reply.kind === "error" ? deps.formatBlocker(replyErrorCode, deps.activeLocale) : null;
  if (replyBlockerMsg !== null) {
    deps.onError(replyBlockerMsg);
    deps.onStatus(replyBlockerMsg);
    deps.onBumpRevision();
    return "stopped";
  }
  if (reply.kind === "error") {
    if (replyErrorCode !== undefined && MODAL_BLOCKER_DOMAIN_CODES.has(replyErrorCode)) {
      deps.onBumpRevision();
    }
    throw new Error(reply.error.message);
  }
  if (reply.kind === "sim_fault") throw new Error(reply.reason);
  if (reply.kind === "season_report") {
    deps.onMeta(reply.year, reply.season, reply.turn_receipt?.seasons_elapsed ?? null);
    dispatchReplyAudioCues(reply.audio_cues);
  } else if (reply.kind === "action_ack") {
    dispatchReplyAudioCues(reply.audio_cues);
  }
  deps.onDirtyTick();
  deps.onBumpRevision();
  if (reply.kind === "season_report") {
    if (
      emitObserverSeasonPause(
        reply.observer_pause_events,
        reply.year,
        reply.season,
        deps.spoilerSafeDefault,
        deps.activeLocale,
        deps.activeSpeed !== undefined ? { speed: deps.activeSpeed } : undefined,
      )
    ) {
      return "stopped";
    }
    emitSeclusionTurnReceipt(reply, deps.activeLocale);
    if (reply.blocker !== null) {
      deps.onStatus(`${deps.txPaused()}: ${reply.blocker.title}`);
      return "stopped";
    }
  }
  return "ok";
}
