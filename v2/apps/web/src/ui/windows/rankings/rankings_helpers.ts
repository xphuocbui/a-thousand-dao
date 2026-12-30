/**
 * Pure DTO extensions and live cross-referencing helpers for Rankings (`rankings/`).
 * Eliminates hardcoded `"—"` cells in Sect Hegemony and unifies subject highlight logic.
 * Strictly zero raw color literals, zero untyped casts.
 */

import type { EconomyDetailView, RankingRowDto, RankingsView, SectHegemonyDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { formatSeason, uiText, type UiLang } from "../../components/index.js";
import type { ExtendedWorldLegendsView } from "../world_legends/world_legends_helpers.js";

export interface ExtendedRankingRowDto extends RankingRowDto {
  readonly base_rating?: number | null;
  readonly offset_rating?: number | null;
  readonly provisional?: boolean | null;
  readonly champion_count?: number | null;
  readonly is_stale?: boolean | null;
}

export interface PodiumSlotEntry {
  readonly rank: 1 | 2 | 3;
  readonly slot: "left" | "center" | "right";
  readonly row: ExtendedRankingRowDto;
}

export interface SectHegemonyRow {
  readonly id: string;
  readonly name: string;
  readonly rank: number;
  readonly prevRank: number | null;
  readonly rankDelta: number;
  readonly tier: string;
  readonly provCount: number | null;
  readonly rankedCount: number;
  readonly totalRating: number;
  readonly treasuryLt: number | null;
  readonly champions: number;
  readonly activeWars: number;
  readonly leaderName: string | null;
  readonly isPlayerSect: boolean;
}

export function isRowProvisional(row: ExtendedRankingRowDto): boolean {
  if (typeof row.provisional === "boolean") return row.provisional;
  return row.matches < 5;
}

/** Computes `#1` realm/apex champions per person ID from loaded rows when Rust omits `champion_count`. */
export function computeChampionCountsByPerson(rows: readonly ExtendedRankingRowDto[]): ReadonlyMap<string, number> {
  const counts = new Map<string, number>();
  const bestOverall = rows.reduce<ExtendedRankingRowDto | null>(
    (best, r) => (best === null || r.rating > best.rating ? r : best),
    null,
  );
  if (bestOverall !== null) counts.set(bestOverall.person_id, (counts.get(bestOverall.person_id) ?? 0) + 1);

  const bestByRealm = new Map<number, ExtendedRankingRowDto>();
  for (const r of rows) {
    const cur = bestByRealm.get(r.realm_index);
    if (cur === undefined || r.rating > cur.rating) bestByRealm.set(r.realm_index, r);
  }
  for (const winner of bestByRealm.values()) {
    if (winner.person_id !== bestOverall?.person_id) {
      counts.set(winner.person_id, (counts.get(winner.person_id) ?? 0) + 1);
    }
  }
  return counts;
}

/** Builds live 8-column Sect Hegemony rows cross-referencing Economy, World Legends & Rankings. */
export function computeSectHegemonyRows(params: {
  readonly rows: readonly ExtendedRankingRowDto[];
  readonly economyData: EconomyDetailView | null;
  readonly legendsData: ExtendedWorldLegendsView | null;
  readonly championByPerson: ReadonlyMap<string, number>;
  readonly playerSectId: string | null;
}): readonly SectHegemonyRow[] {
  const treasuryMap = new Map<string, { treasury: number; members: number; name: string }>();
  for (const t of params.economyData?.sect_treasuries ?? []) {
    treasuryMap.set(t.sect_id, { treasury: t.treasury_lt, members: t.member_count, name: t.name });
  }
  const gpMap = new Map<string, { regions: number | null; rank: number; name: string; members: number; leader: string | null }>();
  for (const gp of params.legendsData?.great_powers ?? []) {
    const leader = gp.tenures?.[0]?.leader_name ?? null;
    gpMap.set(gp.sect_id, { regions: gp.regions ?? null, rank: gp.hegemony_rank, name: gp.name, members: gp.member_count, leader });
  }
  const warCountMap = new Map<string, number>();
  for (const w of params.legendsData?.wars ?? []) {
    if (["active", "ongoing"].includes(w.status.toLowerCase())) {
      warCountMap.set(w.attacker_id, (warCountMap.get(w.attacker_id) ?? 0) + 1);
      warCountMap.set(w.defender_id, (warCountMap.get(w.defender_id) ?? 0) + 1);
    }
  }

  interface Accum {
    id: string;
    name: string;
    count: number;
    totalRating: number;
    totalPrevRating: number;
    hasPrev: boolean;
    champions: number;
    leaderName: string | null;
    leaderRating: number;
  }
  const map = new Map<string, Accum>();
  for (const r of params.rows) {
    if (r.sect_id === null) continue;
    const cur = map.get(r.sect_id) ?? {
      id: r.sect_id, name: r.sect_name ?? r.sect_id, count: 0, totalRating: 0,
      totalPrevRating: 0, hasPrev: false, champions: 0, leaderName: null, leaderRating: -1,
    };
    cur.count += 1;
    cur.totalRating += r.rating;
    cur.totalPrevRating += r.prev_rating ?? r.rating;
    if (r.prev_rating !== null) cur.hasPrev = true;
    const ch = typeof r.champion_count === "number" ? r.champion_count : (params.championByPerson.get(r.person_id) ?? 0);
    cur.champions += ch;
    if (r.rating > cur.leaderRating) { cur.leaderRating = r.rating; cur.leaderName = r.name; }
    map.set(r.sect_id, cur);
  }

  // Ensure Great Powers / Economy sects appear even if missing from the current rankings slice.
  for (const [sid, info] of gpMap) {
    if (!map.has(sid)) {
      map.set(sid, {
        id: sid, name: info.name, count: 0, totalRating: info.members * 10,
        totalPrevRating: info.members * 10, hasPrev: false, champions: 0,
        leaderName: info.leader, leaderRating: -1,
      });
    }
  }

  const list = [...map.values()];
  const prevOrder = [...list].sort((a, b) => b.totalPrevRating - a.totalPrevRating || a.id.localeCompare(b.id));
  const prevRankById = new Map<string, number>();
  prevOrder.forEach((s, idx) => prevRankById.set(s.id, idx + 1));

  const sorted = [...list].sort((a, b) => b.totalRating - a.totalRating || a.id.localeCompare(b.id));
  return sorted.map((s, idx) => {
    const rank = idx + 1;
    const gp = gpMap.get(s.id);
    const econ = treasuryMap.get(s.id);
    const prevRank = s.hasPrev ? (prevRankById.get(s.id) ?? rank) : (gp?.rank ?? rank);
    const rankDelta = prevRank - rank;
    const membersEst = econ?.members ?? gp?.members ?? s.count;
    const tier = rank <= 3 || membersEst >= 80 ? "Great" : membersEst >= 35 ? "Major" : "Minor";
    return {
      id: s.id,
      name: s.name || gp?.name || econ?.name || s.id,
      rank,
      prevRank,
      rankDelta,
      tier,
      provCount: gp?.regions ?? null,
      rankedCount: s.count,
      totalRating: s.totalRating,
      treasuryLt: econ ? econ.treasury : null,
      champions: s.champions,
      activeWars: warCountMap.get(s.id) ?? 0,
      leaderName: gp?.leader ?? s.leaderName,
      isPlayerSect: params.playerSectId !== null && params.playerSectId === s.id,
    };
  });
}

/** Computes the zero-based page offset containing a 1-based server `subject_rank` (`T-082`). */
export function computeSubjectPageOffset(
  subjectRank: number | null | undefined,
  pageLimit: number,
): number | null {
  if (typeof subjectRank !== "number" || !Number.isFinite(subjectRank) || subjectRank < 1 || pageLimit <= 0) {
    return null;
  }
  return Math.floor((Math.trunc(subjectRank) - 1) / pageLimit) * pageLimit;
}

export interface JumpToMeState {
  readonly enabled: boolean;
  readonly targetOffset: number | null;
}

/** Resolves whether `Jump to me` is enabled and its immediate target offset, including during active search (`T-082`). */
export function resolveJumpToMeState(params: {
  readonly effectiveSubjectId: string;
  readonly subjectRank: number | null;
  readonly subjectRow: Pick<RankingRowDto, "rank"> | null;
  readonly searchFold: string;
  readonly cachedUnfilteredRank: number | null | undefined;
  readonly pageLimit: number;
}): JumpToMeState {
  if (params.effectiveSubjectId.length === 0) {
    return { enabled: false, targetOffset: null };
  }
  if (params.subjectRank !== null || params.subjectRow !== null) {
    const rank = params.subjectRank ?? params.subjectRow?.rank ?? null;
    return { enabled: true, targetOffset: computeSubjectPageOffset(rank, params.pageLimit) };
  }
  if (params.searchFold.length > 0) {
    if (params.cachedUnfilteredRank === undefined) {
      return { enabled: true, targetOffset: null };
    }
    if (params.cachedUnfilteredRank !== null) {
      return {
        enabled: true,
        targetOffset: computeSubjectPageOffset(params.cachedUnfilteredRank, params.pageLimit),
      };
    }
  }
  return { enabled: false, targetOffset: null };
}

export type PendingJumpStep =
  | { readonly kind: "wait" }
  | { readonly kind: "set_offset"; readonly offset: number }
  | { readonly kind: "scroll"; readonly index: number }
  | { readonly kind: "clear" };

/** Advances a pending `Jump to me` across search clear -> page offset navigation -> scroll/focus (`T-082`). */
export function resolvePendingJumpStep(params: {
  readonly pendingJumpId: string | null;
  readonly searchFold: string;
  readonly offset: number;
  readonly subjectPageOffset: number | null;
  readonly dataOffset: number | null;
  readonly loading: boolean;
  readonly targetRowIndex: number;
}): PendingJumpStep {
  if (params.pendingJumpId === null || params.searchFold.length > 0) {
    return { kind: "wait" };
  }
  if (params.subjectPageOffset !== null && params.offset !== params.subjectPageOffset) {
    return { kind: "set_offset", offset: params.subjectPageOffset };
  }
  if (params.targetRowIndex >= 0) {
    return { kind: "scroll", index: params.targetRowIndex };
  }
  if (!params.loading && params.dataOffset === params.offset) {
    return { kind: "clear" };
  }
  return { kind: "wait" };
}

/** Filters Sect Hegemony rows by folded query across sect name, leader name, and sect ID (`T-082`). */
export function filterSectHegemonyRows(
  sects: readonly SectHegemonyRow[],
  searchFold: string,
): readonly SectHegemonyRow[] {
  if (searchFold.length === 0) return sects;
  return sects.filter(
    (s) =>
      fold(s.name).includes(searchFold) ||
      fold(s.leaderName ?? "").includes(searchFold) ||
      fold(s.id).includes(searchFold),
  );
}

/**
 * Arranges the top-3 podium entries in classic `2-1-3` visual order (silver left, gold elevated
 * center, bronze right) while handling 1- and 2-row boards cleanly (`T-082`).
 */
export function orderPodiumSlots(rows: readonly ExtendedRankingRowDto[]): readonly PodiumSlotEntry[] {
  const first = rows[0];
  const second = rows[1];
  const third = rows[2];
  if (first === undefined) return [];
  if (second === undefined) return [{ rank: 1, slot: "center", row: first }];
  if (third === undefined) {
    return [
      { rank: 2, slot: "left", row: second },
      { rank: 1, slot: "center", row: first },
    ];
  }
  return [
    { rank: 2, slot: "left", row: second },
    { rank: 1, slot: "center", row: first },
    { rank: 3, slot: "right", row: third },
  ];
}

/**
 * Prevents the `#1` double-crown artifact (`T-082`): when `#1` already displays the gold rank-1
 * crown medal, suppress a redundant `×1` champion star pill and only show multi-title badges (`×2+`).
 */
export function shouldShowChampionCrownBadge(
  displayRank: number,
  championCount: number,
  hasRankMedal: boolean,
): boolean {
  if (championCount <= 0) return false;
  if (displayRank === 1 && hasRankMedal) return championCount > 1;
  return true;
}

/** Returns true when the board is in the Day-1 pending-compilation empty state (`T-082`). */
export function isRankingsDayOneEmpty(
  data: Pick<RankingsView, "total" | "ratings_season"> | null,
  searchFold: string,
  realmFilter: number | null,
): boolean {
  return data !== null && data.total === 0 && searchFold.length === 0 && realmFilter === null;
}

/** Maps authoritative full-world server `SectHegemonyDto` rows directly to `SectHegemonyRow` (`T-082`). */
export function mapServerSectHegemony(dtos: readonly SectHegemonyDto[]): readonly SectHegemonyRow[] {
  return dtos.map((s) => ({
    id: s.sect_id,
    name: s.name,
    rank: s.rank,
    prevRank: s.prev_rank ?? null,
    rankDelta: s.rank_delta,
    tier: s.tier,
    provCount: s.provinces,
    rankedCount: s.ranked_count,
    totalRating: s.power_score,
    treasuryLt: s.treasury_lt,
    champions: s.champions,
    activeWars: s.active_wars,
    leaderName: s.leader_name ?? null,
    isPlayerSect: s.is_player_sect,
  }));
}

const CHALLENGE_REASON_COPY: Readonly<Record<string, readonly [string, string, string]>> = {
  observer_mode: ["Rank challenges are only available in Mortal play.", "Khiêu chiến bảng chỉ khả dụng ở chế độ Phàm Trần.", "排位挑战仅在凡尘模式开放。"],
  no_player: ["No active character to issue a rank challenge.", "Không có nhân vật đang hoạt động để khiêu chiến.", "当前无活跃角色可发起排位挑战。"],
  life_over: ["You must be alive to issue a rank challenge.", "Nhân vật phải còn sống để khiêu chiến xếp hạng.", "唯有在世修士方可发起排位挑战。"],
  player_unavailable: ["Your character cannot currently issue a rank challenge.", "Nhân vật hiện không thể khiêu chiến xếp hạng.", "当前角色暂时无法发起排位挑战。"],
  perk_waiting: ["Choose your waiting destiny perk before issuing a rank challenge.", "Hãy chọn thiên mệnh đang chờ trước khi khiêu chiến.", "请先选择待决天命后再发起排位挑战。"],
  glimpse_waiting: ["Resolve the waiting Dao glimpse before issuing a rank challenge.", "Hãy hoàn tất ngộ đạo đang chờ trước khi khiêu chiến.", "请先处理待决悟道后再发起排位挑战。"],
  tribulation_reward_waiting: ["Claim your tribulation reward before issuing a rank challenge.", "Hãy nhận thưởng độ kiếp trước khi khiêu chiến.", "请先领取渡劫机缘后再发起排位挑战。"],
  event_waiting: ["Resolve the waiting event before issuing a rank challenge.", "Hãy giải quyết sự kiện đang chờ trước khi khiêu chiến.", "请先处理待决事件后再发起排位挑战。"],
  mercy_waiting: ["Decide your defeated foe's fate before issuing a rank challenge.", "Hãy định đoạt số phận kẻ bại trận trước khi khiêu chiến.", "请先处置手下败将后再发起排位挑战。"],
  player_ascended: ["Ascended cultivators stand outside the mortal ladder.", "Tu sĩ phi thăng không còn nằm trong bảng phàm giới.", "已飞升修士不在凡界榜单之列。"],
  self: ["You cannot challenge yourself.", "Không thể tự khiêu chiến chính mình.", "无法挑战自己。"],
  opponent_not_found: ["Opponent not found.", "Không tìm thấy đối thủ.", "未找到该对手。"],
  opponent_unavailable: ["That cultivator cannot accept a rank challenge.", "Tu sĩ này hiện không thể tiếp nhận khiêu chiến.", "该修士当前无法接受排位挑战。"],
  opponent_unknown: ["You do not know this cultivator's current whereabouts.", "Bạn chưa biết tung tích hiện tại của tu sĩ này.", "你尚未得知该修士的当前行踪。"],
  different_realm: ["Rank challenges require an opponent in the same realm.", "Chỉ có thể khiêu chiến đối thủ cùng đại cảnh giới.", "排位挑战仅限同境界修士。"],
  player_unranked: ["Wait for your first ratings placement before challenging for rank.", "Hãy chờ kỳ xếp hạng đầu tiên trước khi khiêu chiến.", "请待首次评定上榜后再发起排位挑战。"],
  opponent_unranked: ["That cultivator is not currently ranked.", "Tu sĩ này hiện chưa được xếp hạng.", "该修士当前尚未上榜。"],
  out_of_rank_band: ["Opponent is outside your reachable rank band.", "Đối thủ nằm ngoài phạm vi hạng có thể khiêu chiến.", "对手超出当前可挑战的排名区间。"],
  hostile_opponent: ["Hostile rivals require a formal duel, not a ranking challenge.", "Với kẻ thù địch cần sinh tử quyết đấu, không thể khiêu chiến giao hữu.", "敌对仇敌需正式决斗，不可发起排位切磋。"],
  challenge_cooldown: ["You must wait before issuing another rank challenge.", "Cần chờ hồi chiêu trước khi khiêu chiến xếp hạng tiếp.", "排位挑战冷却中，请稍后再试。"],
  opponent_cooldown: ["You recently challenged this cultivator.", "Bạn vừa khiêu chiến tu sĩ này gần đây.", "你近期已挑战过该修士。"],
  season_spent: ["Not enough season time remaining for a rank challenge.", "Không đủ thời gian trong mùa cho trận khiêu chiến.", "本季剩余时间不足以发起排位挑战。"],
  combat_compile_failed: ["Could not stage the rank challenge bout; no time was spent.", "Không thể lập trận khiêu chiến; không tiêu hao thời gian.", "未能组建排位挑战战局，未消耗本季时间。"],
};

/** Formats a server `challenge_reason` slug into localized EN / VI / ZH tooltip copy (`T-083`). */
export function formatChallengeReason(code: string | null | undefined, lang: UiLang): string {
  const clean = (code ?? "").trim().toLowerCase();
  const entry = CHALLENGE_REASON_COPY[clean];
  if (entry !== undefined) return uiText(lang, entry[0], entry[1], entry[2]);
  return uiText(
    lang,
    "Cannot challenge this cultivator right now.",
    "Hiện không thể khiêu chiến tu sĩ này.",
    "当前无法挑战该修士。",
  );
}

/** Formats raw monotonic season index (`4808`) into readable `Y1202 · Spring`. */
export function formatRankingsSeasonBadge(ratingsSeason: number, lang: UiLang): string {
  const safe = Number.isFinite(ratingsSeason) ? Math.max(0, Math.trunc(ratingsSeason)) : 0;
  return `Y${Math.floor(safe / 4)} · ${formatSeason(((safe % 4) + 4) % 4, lang)}`;
}

/** Formats the `base`/`offset` rating breakdown tooltip text. */
export function formatRatingBreakdownTooltip(row: ExtendedRankingRowDto, lang: UiLang): string {
  if (typeof row.base_rating === "number" || typeof row.offset_rating === "number") {
    const base = Math.round(row.base_rating ?? row.rating);
    const offset = Math.round(row.offset_rating ?? 0);
    return `${uiText(lang, "Rating", "Điểm", "战力")}: ${Math.round(row.rating)} (${uiText(lang, "base", "nền", "基础")} ${base} ${offset >= 0 ? "+" : ""}${offset})`;
  }
  const delta = row.prev_rating !== null ? Math.round(row.rating - row.prev_rating) : null;
  const prov = isRowProvisional(row) ? ` · ${uiText(lang, "Provisional (<5 fights)", "Tạm tính (<5 trận)", "暂定（<5战）")}` : "";
  return `${uiText(lang, "Rating", "Điểm", "战力")}: ${Math.round(row.rating)}${delta !== null ? ` (${delta >= 0 ? "+" : ""}${delta} vs prev)` : ""} · ${row.matches} ${uiText(lang, "fights", "trận", "战")}${prov}`;
}
