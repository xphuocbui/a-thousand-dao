/**
 * Pure DTO extensions and live cross-referencing helpers for Rankings (`rankings/`).
 * Eliminates hardcoded `"—"` cells in Sect Hegemony and unifies subject highlight logic.
 * Strictly zero raw color literals, zero untyped casts.
 */

import type { EconomyDetailView, RankingRowDto } from "@ttd/bridge-types";
import { formatSeason, uiText, type UiLang } from "../../components/index.js";
import type { ExtendedWorldLegendsView } from "../world_legends/world_legends_helpers.js";

export interface ExtendedRankingRowDto extends RankingRowDto {
  readonly base_rating?: number | null;
  readonly offset_rating?: number | null;
  readonly provisional?: boolean | null;
  readonly champion_count?: number | null;
  readonly is_stale?: boolean | null;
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
