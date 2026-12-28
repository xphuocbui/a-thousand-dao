/**
 * Pure live combat art telemetry, companion extraction, and Phù Bảo/Talisman slot derivation
 * for Fight Arena bottom bays (`MiniFormationBoard`, `CompanionsStrip`, `TalismanPhuBaoStrip`).
 */

import type {
  BeastsDetailView,
  DiagramArtPoolDto,
  FightPlaybackView,
  TalismanDetailView,
} from "@ttd/bridge-types";
import { isCompanionHitRow, postMitigationDamage } from "../../../audio/combat_row_state.js";
import type { FightCompanionTile } from "./CompanionsStrip.js";
import type { CombatTalismanSlotState, PhuBaoSlotState } from "./TalismanPhuBaoStrip.js";
import { prettySlug } from "./fight_dashboard_data.js";

export interface LiveArtSlotStats {
  readonly artId: string;
  readonly cooldownSec: number | null;
  readonly qiCost: number | null;
  readonly element: string | null;
  readonly dtype: string | null;
  readonly ruleText: string | null;
  readonly firedCount: number;
  readonly damageSoFar: number;
  readonly chargePct: number;
  readonly stepCur: number;
  readonly stepMax: number;
  readonly empowered: boolean;
  readonly holdReason: string | null;
}

/** Computes live per-art tooltip metrics up to `tMs` matching `fight_screen.gd:_art_tip`. */
export function computeLiveArtStatsMap(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
  artPool: readonly DiagramArtPoolDto[] = [],
): ReadonlyMap<string, LiveArtSlotStats> {
  const poolById = new Map<string, DiagramArtPoolDto>();
  for (const a of artPool) poolById.set(a.art_id, a);

  const fired = new Map<string, number>();
  const dmg = new Map<string, number>();
  const lastCastMs = new Map<string, number>();
  const qiCostMap = new Map<string, number>();
  const dtypeMap = new Map<string, string>();
  const stepCurMap = new Map<string, number>();
  const stepMaxMap = new Map<string, number>();
  const empoweredSet = new Set<string>();

  for (const row of playback?.log_rows ?? []) {
    if (row.t_ms > tMs) break;
    if (row.side !== side) continue;
    const aid = row.name.trim();
    if (!aid) continue;

    if (row.kind === "art") {
      fired.set(aid, (fired.get(aid) ?? 0) + 1);
      lastCastMs.set(aid, row.t_ms);
      if (row.values[0] !== undefined && row.values[0] >= 0) qiCostMap.set(aid, Math.round(row.values[0]));
      empoweredSet.delete(aid);
    } else if (row.kind === "hit" || row.kind === "soul") {
      const dealt = postMitigationDamage(row);
      if (dealt > 0) dmg.set(aid, (dmg.get(aid) ?? 0) + dealt);
      if (row.hit_kind && row.hit_kind !== "normal") dtypeMap.set(aid, row.hit_kind);
    } else if (row.kind === "empower") {
      empoweredSet.add(aid);
    } else if (row.kind === "step") {
      const cur = Math.max(1, Math.round(row.values[0] ?? 1));
      const mx = Math.max(cur, Math.round(row.values[1] ?? cur));
      stepCurMap.set(aid, cur);
      stepMaxMap.set(aid, mx);
    }
  }

  const holdMap = new Map<string, string>();
  for (const mc of playback?.missed_casts ?? []) {
    if (mc.side === side && mc.first_t_ms <= tMs && !holdMap.has(mc.art_id)) {
      holdMap.set(mc.art_id, mc.first_reason);
    }
  }

  const allIds = new Set<string>([
    ...poolById.keys(),
    ...fired.keys(),
    ...dmg.keys(),
    ...holdMap.keys(),
  ]);
  const out = new Map<string, LiveArtSlotStats>();
  for (const aid of allIds) {
    const pool = poolById.get(aid);
    const cd = pool?.cooldown_s ?? null;
    const last = lastCastMs.get(aid);
    let chargePct = 100;
    if (cd !== null && cd > 0 && last !== undefined) {
      const elapsedSec = Math.max(0, (tMs - last) / 1000);
      chargePct = Math.min(100, Math.round((elapsedSec / cd) * 100));
    }
    out.set(aid, {
      artId: aid,
      cooldownSec: cd,
      qiCost: qiCostMap.get(aid) ?? null,
      element: pool?.element ?? null,
      dtype: dtypeMap.get(aid) ?? (pool?.group ?? null),
      ruleText: pool?.guard_mode && pool.guard_mode !== "auto" ? `Guard: ${prettySlug(pool.guard_mode)}` : null,
      firedCount: fired.get(aid) ?? 0,
      damageSoFar: Math.round(dmg.get(aid) ?? 0),
      chargePct,
      stepCur: stepCurMap.get(aid) ?? 0,
      stepMax: stepMaxMap.get(aid) ?? 0,
      empowered: empoweredSet.has(aid),
      holdReason: holdMap.get(aid) ?? null,
    });
  }
  return out;
}

/** Extracts live combat companions for a side from `BeastsDetailView` (player) + observed `log_rows`. */
export function collectFightCompanions(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  beastsView: BeastsDetailView | null,
  isPlayerSide: boolean,
): readonly FightCompanionTile[] {
  const map = new Map<string, FightCompanionTile>();
  if (isPlayerSide && beastsView !== null) {
    for (const b of beastsView.beasts) {
      if (!b.active_in_combat) continue;
      map.set(b.entity_id, {
        id: b.entity_id,
        name: b.name,
        kind: "Spirit Beast",
        count: 1,
        intervalSec: 2.4,
      });
    }
    for (const c of beastsView.colonies) {
      if (!c.deployed || c.population <= 0) continue;
      map.set(c.colony_id, {
        id: c.colony_id,
        name: c.name,
        kind: "Insect Swarm",
        count: c.population,
        intervalSec: 1.8,
      });
    }
  }
  for (const row of playback?.log_rows ?? []) {
    if (row.side !== side || !isCompanionHitRow(row)) continue;
    const cid = row.name.trim() || `companion_${side.toLowerCase()}`;
    if (!map.has(cid)) {
      map.set(cid, {
        id: cid,
        name: prettySlug(cid),
        kind: "Companion",
        count: 1,
        intervalSec: 2.0,
      });
    }
  }
  return Array.from(map.values());
}

/** Derives pre-populated Phù Bảo slot & combat talisman slots (`kim_cuong` / `than_hanh`) up to `tMs`. */
export function collectSidePhuBaoAndTalismans(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
  talismanView: TalismanDetailView | null,
  isPlayerSide: boolean,
): {
  readonly phuBao: PhuBaoSlotState | null;
  readonly talismans: readonly CombatTalismanSlotState[];
} {
  let pbSpent = 0;
  let pbWindupPct = 0;
  const talSpent = new Map<string, number>();

  for (const row of playback?.log_rows ?? []) {
    if (row.t_ms > tMs) break;
    if (row.side !== side) continue;
    if (row.kind === "pb_start") {
      const dur = Math.max(400, (row.values[2] ?? row.t_ms + 1800) - row.t_ms);
      pbWindupPct = Math.min(100, Math.max(5, Math.round(((tMs - row.t_ms) / dur) * 100)));
    } else if (row.kind === "pb_interrupt") {
      pbWindupPct = 0;
    } else if (row.hit_kind === "phu_bao") {
      pbSpent += 1;
      pbWindupPct = 0;
    } else if (row.kind === "tal_ward") {
      const k = (row.name || "kim_cuong").trim().toLowerCase();
      talSpent.set(k, (talSpent.get(k) ?? 0) + 1);
    }
  }

  let phuBao: PhuBaoSlotState | null = null;
  const talismans: CombatTalismanSlotState[] = [];

  if (isPlayerSide && talismanView !== null) {
    const activePb = talismanView.talismans.find((t) => t.is_phu_bao && !t.reserved && !t.consigned) ?? null;
    if (activePb !== null) {
      phuBao = {
        name: activePb.name,
        charges: Math.max(0, activePb.charges - pbSpent),
        maxCharges: Math.max(1, activePb.max_charges),
        armed: !talismanView.phu_bao_safety_latch,
        realmGap: Math.max(0, activePb.tier - talismanView.player_realm_index),
        ...(pbWindupPct > 0 ? { windupPct: pbWindupPct } : {}),
      };
    }
    for (const t of talismanView.talismans) {
      if (t.is_phu_bao || t.reserved || t.consigned || t.charges <= 0) continue;
      const tpl = (t.template_id ?? t.item_id).toLowerCase();
      const kind: CombatTalismanSlotState["kind"] =
        tpl.includes("kim_cuong") ? "kim_cuong" : tpl.includes("than_hanh") ? "than_hanh" : "talisman";
      if (kind !== "kim_cuong" && kind !== "than_hanh") continue;
      const spent = talSpent.get(tpl) ?? talSpent.get(kind) ?? 0;
      talismans.push({
        id: t.item_id,
        kind,
        name: t.name,
        remaining: Math.max(0, Math.round(t.charges) - spent),
        tier: t.tier,
      });
    }
  }

  return { phuBao, talismans };
}
