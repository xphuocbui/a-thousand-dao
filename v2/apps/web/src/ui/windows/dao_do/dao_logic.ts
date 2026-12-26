/**
 * Pure zero-JSX Dao Do domain logic (`RC608-P0-02`, `RC608-P1-19`, `RC608-P1-30`).
 */

import type {
  CharacterView,
  CommandEnvelope,
  DaoDoView,
  DaoWayOfferDto,
  FightPlaybackView,
  Locale,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { fnv1a32 } from "../../../l10n/text_norm.js";

export const BENCHMARK_SAMPLE_COUNT = 24;

export interface DaoWayCatalogLike {
  readonly id: string;
  readonly name: string;
  readonly category: string;
  readonly summary: string;
}

/**
 * Fail-closed read-only guard for `DaoDoScreen` (`RC608-P0-02`, `RC8B-P1-10`, `IC-X05`).
 *
 * When inspecting an explicit `subjectPersonId` (e.g. `character/route.tsx` -> Dao Do),
 * mutations stay LOCKED whenever `daoState` is stale (`daoState.person_id !== subjectPersonId`),
 * `daoState.is_player !== true`, or `subjectPersonId !== playerPersonId`.
 */
export function computeDaoReadOnly(
  locked: boolean | undefined,
  subjectPersonId: string | null,
  daoState: (Pick<DaoDoView, "is_player"> & { readonly person_id?: string | null }) | null,
  playerPersonId: string | null,
): boolean {
  if (locked === true) return true;
  if (subjectPersonId === null) return daoState !== null && daoState.is_player === false;
  if (daoState !== null) {
    const loadedId = typeof daoState.person_id === "string" ? daoState.person_id.trim() : "";
    if (loadedId.length > 0 && loadedId !== subjectPersonId) return true;
    return daoState.is_player !== true;
  }
  if (playerPersonId !== null) return subjectPersonId !== playerPersonId;
  return true;
}

/** Synchronous in-flight gate preventing async double-submits (`RC8B-P1-11`). */
export function createAsyncSubmitGate(): {
  readonly isBusy: () => boolean;
  readonly run: <T>(fn: () => Promise<T>) => Promise<T | undefined>;
} {
  let active = false;
  return {
    isBusy: () => active,
    run: async <T,>(fn: () => Promise<T>): Promise<T | undefined> => {
      if (active) return undefined;
      active = true;
      try {
        return await fn();
      } finally {
        active = false;
      }
    },
  };
}

/**
 * Resolves unlockable pending glimpse offers, falling back to `pending_glimpse_way_id`
 * when a story event triggered a glimpse with an empty `glimpse_offers` array (`RC608-P1-19`).
 */
export function resolvePendingGlimpseOffers(
  state: Pick<DaoDoView, "glimpse_offers" | "has_pending_glimpse" | "pending_glimpse_way_id">,
  waysCatalog: readonly DaoWayCatalogLike[],
): readonly DaoWayOfferDto[] {
  if (state.glimpse_offers.length > 0) return state.glimpse_offers;
  const pinnedId = (state.pending_glimpse_way_id ?? "").trim();
  if (pinnedId.length === 0) return [];
  const meta = waysCatalog.find((w) => w.id === pinnedId);
  return [
    {
      slot_index: 0,
      way_id: pinnedId,
      name: meta?.name ?? pinnedId,
      category: meta?.category ?? "way",
      source: "story_event",
      summary: meta?.summary ?? "",
    },
  ];
}

export interface DaoBenchmarkBucket {
  readonly samples: number;
  readonly wins: number;
  readonly draws: number;
  readonly flights: number;
  readonly losses: number;
  readonly winPct: number;
  readonly drawPct: number;
  readonly flightPct: number;
  readonly scorePct: number;
  readonly ciHalfPct: number;
  readonly medianSec: number;
  readonly oomPct: number;
}

export interface DaoBenchmarkResult {
  readonly ok: boolean;
  readonly samples: number;
  readonly failedBouts: number;
  readonly errorMessage: string | null;
  readonly overall: DaoBenchmarkBucket | null;
}

/** Classifies a fight `win_code` cleanly, distinguishing `"flight"` from losses (`RC608-P1-30`). */
export function classifyBenchmarkWinCode(winCode: string): "win" | "draw" | "flight" | "loss" {
  const w = winCode.trim().toLowerCase();
  if (w === "a") return "win";
  if (w === "flight" || w === "flee" || w === "escape") return "flight";
  if (w === "draw" || w === "time" || w === "") return "draw";
  return "loss";
}

function wilsonHalfWidthPct(wins: number, draws: number, n: number): number {
  if (n <= 0) return 0;
  const z = 1.96;
  const p = Math.max(0, Math.min(1, (wins + 0.5 * draws) / n));
  const denom = 1 + (z * z) / n;
  const half = (z * Math.sqrt((p * (1 - p) + (z * z) / (4 * n)) / n)) / denom;
  return half * 100;
}

function median(values: readonly number[]): number {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (sorted.length % 2 === 1) return sorted[mid] ?? 0;
  return ((sorted[mid - 1] ?? 0) + (sorted[mid] ?? 0)) / 2;
}

/** Fetches live `linh_can_*` spiritual root purities for ranking Build Seeds (`RC608-P0-02`). */
export async function fetchDaoSeedPurities(
  client: PortGameClient,
  personId: string | null = null,
): Promise<Record<string, number>> {
  const out: Record<string, number> = {};
  try {
    const req: WireRequest = { kind: "view", view: { kind: "character_detail", person_id: personId }, locale: "en" };
    const env: CommandEnvelope = { kind: req.kind, locale: "en", payloadJson: JSON.stringify(req) };
    const res = await client.post(env, { timeoutMs: 15_000 });
    if (!res.ok) return out;
    const reply = JSON.parse(res.payloadJson) as WireReply;
    if (reply.kind !== "character_detail") return out;
    const charView = reply as CharacterView;
    for (const row of charView.stats) {
      if (row.key.startsWith("linh_can_") && Number.isFinite(row.total) && row.total > 0) {
        out[row.key.slice("linh_can_".length)] = row.total;
      }
    }
  } catch {
    // Optional enrichment: panel falls back cleanly to kim/hoa/thuy seeds.
  }
  return out;
}

/** Runs `samples` live `run_practice_fight` bouts through `SimHost` and aggregates Wilson 95% CI stats (`RC608-P1-30`). */
export async function runLiveDaoBenchmark(
  client: PortGameClient,
  samples: number,
  onProgress: (done: number, total: number) => void,
  shouldCancel: () => boolean,
  opponentIds: readonly string[] = [],
  locale: Locale = "en",
  onCompleteNotify?: () => void,
): Promise<DaoBenchmarkResult> {
  const total = Math.max(1, Math.trunc(samples));
  const baseSeed = fnv1a32(`dao_bench:${Date.now()}`);
  let wins = 0;
  let draws = 0;
  let flights = 0;
  let losses = 0;
  let oomCount = 0;
  let failedBouts = 0;
  const durationsSec: number[] = [];

  for (let i = 0; i < total; i += 1) {
    if (shouldCancel()) break;
    const seed = String(((baseSeed + Math.imul(i + 1, 7919)) >>> 0) || 1);
    const opponentId = opponentIds.length > 0 ? (opponentIds[i % opponentIds.length] ?? null) : null;
    const cmdReq: WireRequest = {
      kind: "command",
      command: { kind: "run_practice_fight", opponent_id: opponentId, seed },
      locale,
    };
    const cmdRes = await client.post(
      { kind: cmdReq.kind, locale, payloadJson: JSON.stringify(cmdReq) },
      { timeoutMs: 25_000 },
    );
    if (!cmdRes.ok) {
      onCompleteNotify?.();
      return { ok: false, samples: i, failedBouts, errorMessage: cmdRes.error.message, overall: null };
    }
    const cmdReply = JSON.parse(cmdRes.payloadJson) as WireReply;
    if (cmdReply.kind === "error") {
      onCompleteNotify?.();
      return { ok: false, samples: i, failedBouts, errorMessage: cmdReply.error.message, overall: null };
    }
    if (cmdReply.kind === "sim_fault") {
      onCompleteNotify?.();
      return { ok: false, samples: i, failedBouts, errorMessage: cmdReply.reason, overall: null };
    }
    let fbReply: FightPlaybackView | null = null;
    if (cmdReply.kind === "fight_playback") {
      fbReply = cmdReply;
    } else {
      const fbReq: WireRequest = { kind: "view", view: { kind: "fight_playback", fight_id: null }, locale };
      const fbRes = await client.post(
        { kind: fbReq.kind, locale, payloadJson: JSON.stringify(fbReq) },
        { timeoutMs: 25_000 },
      );
      if (fbRes.ok) {
        const parsed = JSON.parse(fbRes.payloadJson) as WireReply;
        if (parsed.kind === "fight_playback") fbReply = parsed;
      }
    }
    if (fbReply !== null) {
      const cls = classifyBenchmarkWinCode(fbReply.win_code);
      if (cls === "win") wins += 1;
      else if (cls === "flight") flights += 1;
      else if (cls === "draw") draws += 1;
      else losses += 1;
      durationsSec.push(Math.max(0, fbReply.duration_ms / 1000));
      if (
        fbReply.log_rows.some((r) => r.kind.toLowerCase().includes("oom")) ||
        fbReply.missed_casts.some((m) => m.first_reason.toLowerCase().includes("qi") || m.first_reason.toLowerCase().includes("oom"))
      ) {
        oomCount += 1;
      }
    } else {
      failedBouts += 1;
    }
    onProgress(i + 1, total);
  }

  onCompleteNotify?.();
  const completed = wins + draws + flights + losses;
  if (completed === 0) {
    return {
      ok: false,
      samples: 0,
      failedBouts,
      errorMessage: "Benchmark cancelled or returned no bouts.",
      overall: null,
    };
  }
  const nonDecisive = draws + flights;
  const overall: DaoBenchmarkBucket = {
    samples: completed,
    wins,
    draws,
    flights,
    losses,
    winPct: (wins / completed) * 100,
    drawPct: (draws / completed) * 100,
    flightPct: (flights / completed) * 100,
    scorePct: ((wins + 0.5 * nonDecisive) / completed) * 100,
    ciHalfPct: wilsonHalfWidthPct(wins, nonDecisive, completed),
    medianSec: median(durationsSec),
    oomPct: (oomCount / completed) * 100,
  };
  return { ok: true, samples: completed, failedBouts, errorMessage: null, overall };
}
