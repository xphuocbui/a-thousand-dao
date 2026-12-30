/**
 * Shared Rust `sim-combat` `LogRowDto` schema helpers matching
 * `v2/crates/sim-session/src/views/fight.rs:386-417` and `v2/crates/sim-combat/src/engine/`.
 *
 * Pure zero-React / zero-Three module so audio, VFX, and UI share one exact contract.
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";

/** All 28 canonical `LogKind` strings emitted by Rust `sim-combat`. */
export type SimLogKind =
  | "pulse"
  | "art"
  | "hit"
  | "tick"
  | "qi_tick"
  | "stacks"
  | "status"
  | "soul"
  | "cleanse"
  | "effect"
  | "bank"
  | "cull"
  | "down"
  | "escape"
  | "step"
  | "movement"
  | "meter"
  | "empower"
  | "reflect"
  | "return"
  | "feed"
  | "tal_ward"
  | "pb_start"
  | "pb_interrupt"
  | "fatigue"
  | "evade"
  | "rhythm"
  | "miss";

/** True when a `hit` row carries Rust's crit flag (`values[6] >= 0.5`). */
export function isCritRow(row: LogRowDto): boolean {
  return row.kind === "hit" && (row.values[6] ?? 0) >= 0.5;
}

/** True when a `hit` row is a spirit-beast or swarm companion strike (`hit_kind === "companion"`). */
export function isCompanionHitRow(row: LogRowDto): boolean {
  return row.kind === "hit" && row.hit_kind.trim().toLowerCase() === "companion";
}

/** True when a `hit` row is a Phù Bảo trump strike (`hit_kind === "phu_bao"`). */
export function isPhuBaoHitRow(row: LogRowDto): boolean {
  return row.kind === "hit" && row.hit_kind.trim().toLowerCase() === "phu_bao";
}

/** True only on real KO rows (`cull`, or `down` named `"down"` — never `"refused"`/`"window"`). */
export function isRealKoRow(row: LogRowDto): boolean {
  if (row.kind === "cull") return true;
  if (row.kind === "down") {
    return row.name.trim().toLowerCase() === "down";
  }
  return false;
}

/** True on death-refusal or last-act survival windows emitted as `down` rows. */
export function isRefusedDeathRow(row: LogRowDto): boolean {
  if (row.kind !== "down") return false;
  const sub = row.name.trim().toLowerCase();
  return sub === "refused" || sub === "window";
}

/** Returns exact post-mitigation damage dealt matching `hit_dot_soul.rs` / `actions_advanced.rs`. */
export function postMitigationDamage(row: LogRowDto): number {
  let raw: number | undefined;
  switch (row.kind) {
    case "hit":
    case "tick":
    case "reflect":
    case "return":
      raw = row.values[1];
      break;
    case "soul":
    case "fatigue":
      raw = row.values[0];
      break;
    default:
      raw = undefined;
  }
  return raw !== undefined && Number.isFinite(raw) && raw > 0 ? raw : 0;
}

/** Extracts a concrete ward ID from an `effect` row named `ward_raise:*`, or `""` for generic standing shields. */
export function parseWardRaiseTag(name: string): string {
  const clean = name.trim();
  const low = clean.toLowerCase();
  if (!low.startsWith("ward_raise:")) return "";
  const tag = clean.slice("ward_raise:".length).trim();
  const tagLow = tag.toLowerCase();
  if (tagLow === "" || tagLow === "standing" || tagLow.startsWith("standing:") || tagLow.startsWith("sh:")) {
    return "";
  }
  return tag;
}

export interface WardHitOutcome {
  readonly event: "none" | "absorb" | "shatter";
  readonly wardId: string;
  readonly soaked: number;
  readonly drained: number;
}

export interface WardBar {
  left: number;
  cap: number;
  untilMs: number;
  wardId: string;
}

interface SideTrack {
  wardLeft: number;
  wardCap: number;
  wardId: string;
  wardBars: Map<string, WardBar>;
  hp: number;
  hpMax: number;
  qi: number;
  qiMax: number;
}

function resolveWardBarKey(row: LogRowDto): string {
  const clean = row.name.trim();
  const low = clean.toLowerCase();
  const rawTag = low.startsWith("ward_raise:") ? clean.slice("ward_raise:".length).trim() : "";
  const rawLow = rawTag.toLowerCase();
  const barIdRaw = row.values[2];
  const hasBarId = barIdRaw !== undefined && Number.isFinite(barIdRaw);
  if (rawLow.startsWith("standing:")) {
    return `standing:${rawTag.slice("standing:".length).trim()}`;
  }
  if (rawLow === "standing") {
    return `standing:${hasBarId ? Math.floor(barIdRaw) : 0}`;
  }
  if (rawLow.startsWith("sh:")) {
    return `sh:${rawTag.slice("sh:".length).trim()}`;
  }
  if (hasBarId) {
    return `bar:${Math.floor(barIdRaw)}`;
  }
  if (rawTag.length > 0) {
    return `named:${rawLow}`;
  }
  return "standing:0";
}

function nonTalBarRank(key: string): readonly [number, number] {
  if (key.startsWith("standing:")) {
    const n = Number.parseInt(key.slice("standing:".length), 10);
    return [Number.isFinite(n) ? n : 0, 0];
  }
  if (key.startsWith("sh:")) {
    const n = Number.parseInt(key.slice("sh:".length), 10);
    return [Number.isFinite(n) ? n : 1, 1];
  }
  if (key.startsWith("bar:")) {
    const n = Number.parseInt(key.slice("bar:".length), 10);
    return [Number.isFinite(n) ? n : 1, 2];
  }
  return [Number.MAX_SAFE_INTEGER, 3];
}

function recomputeSideWardTotals(st: SideTrack): void {
  let totalLeft = 0;
  let totalCap = 0;
  let lastNamedId = "";
  for (const bar of st.wardBars.values()) {
    if (bar.left > 1e-6) {
      totalLeft += bar.left;
      totalCap += Math.max(bar.cap, bar.left);
      if (bar.wardId.length > 0) {
        lastNamedId = bar.wardId;
      }
    }
  }
  st.wardLeft = totalLeft;
  st.wardCap = totalCap;
  if (lastNamedId.length > 0) {
    st.wardId = lastNamedId;
  }
}

/** True when a side is a Heavenly Tribulation boss: flagged by the host, or carrying a `tk_*` id. */
function isTribulationSideLook(look: FightPlaybackView["side_a"]): boolean {
  return look.is_tribulation === true || [look.boss_id, look.person_id, look.name].some((id) => id?.startsWith("tk_") === true);
}

/** Side a Heavenly Tribulation boss fights on; bosses take side B unless the look says otherwise. */
export function tribulationBossSide(playback: FightPlaybackView): "A" | "B" {
  return isTribulationSideLook(playback.side_a) ? "A" : "B";
}

/** True when either side is a tribulation boss or a tribulation strike lands in the log. */
export function isTribulationFight(playback: FightPlaybackView): boolean {
  return isTribulationSideLook(playback.side_a) || isTribulationSideLook(playback.side_b) ||
    playback.log_rows.some((r) => r.name === "tribulation_strike" || r.vfx_recipe_key === "tribulation_strike");
}

/** Tracks per-fight ward pool (multi-bar keyed by `standing:`/`sh:`/`tal:`), logged HP/Qi, and climax state. */
export class CombatRowTracker {
  private readonly sides: Record<"A" | "B", SideTrack> = {
    A: { wardLeft: 0, wardCap: 0, wardId: "", wardBars: new Map(), hp: 100, hpMax: 100, qi: 100, qiMax: 100 },
    B: { wardLeft: 0, wardCap: 0, wardId: "", wardBars: new Map(), hp: 100, hpMax: 100, qi: 100, qiMax: 100 },
  };
  private climaxPlayed = false;
  private initializedFightId = "";
  private bossPhase2Played = false;
  private readonly dipperStars: Record<"A" | "B", number> = { A: 0, B: 0 };
  private talSeq = 0;

  reset(playback?: FightPlaybackView): void {
    this.climaxPlayed = false;
    this.bossPhase2Played = false;
    this.dipperStars.A = 0;
    this.dipperStars.B = 0;
    this.initializedFightId = playback?.fight_id ?? "";
    this.talSeq = 0;
    const hpA = Math.max(1, playback?.side_a.hp_max ?? 100);
    const qiA = Math.max(1, playback?.side_a.qi_max ?? 100);
    const hpB = Math.max(1, playback?.side_b.hp_max ?? 100);
    const qiB = Math.max(1, playback?.side_b.qi_max ?? 100);
    this.sides.A = { wardLeft: 0, wardCap: 0, wardId: "", wardBars: new Map(), hp: hpA, hpMax: hpA, qi: qiA, qiMax: qiA };
    this.sides.B = { wardLeft: 0, wardCap: 0, wardId: "", wardBars: new Map(), hp: hpB, hpMax: hpB, qi: qiB, qiMax: qiB };
  }

  ensureInitialized(playback: FightPlaybackView): void {
    if (this.initializedFightId !== playback.fight_id) {
      this.reset(playback);
    }
  }

  getSide(side: "A" | "B"): Readonly<Omit<SideTrack, "wardBars">> {
    return this.sides[side];
  }

  /** Live per-bar view of `side`; a raise or refresh replaces the bar object, a hit drains it in place. */
  getWardBars(side: "A" | "B"): ReadonlyMap<string, Readonly<WardBar>> {
    return this.sides[side].wardBars;
  }

  /** Prunes timed ward bars whose `untilMs >= 0 && untilMs <= tMs` across both sides (`RC607-P1-17`). */
  pruneExpiredWards(tMs: number): void {
    if (!Number.isFinite(tMs)) return;
    for (const side of ["A", "B"] as const) {
      const st = this.sides[side];
      let changed = false;
      for (const [key, bar] of [...st.wardBars.entries()]) {
        if (bar.untilMs >= 0 && bar.untilMs <= tMs) {
          st.wardBars.delete(key);
          changed = true;
        }
      }
      if (changed) {
        recomputeSideWardTotals(st);
      }
    }
  }

  applyTalWard(side: "A" | "B", wardId: string, amount: number, untilMs: number = -1, tMs?: number): void {
    if (tMs !== undefined) this.pruneExpiredWards(tMs);
    const st = this.sides[side];
    const add = Number.isFinite(amount) && amount > 0 ? amount : 0;
    if (add <= 0) return;
    const safeUntil = Number.isFinite(untilMs) ? untilMs : -1;
    if (tMs !== undefined && safeUntil >= 0 && safeUntil <= tMs) return;
    // Match Rust `act_fire.rs:130` (`retain(|ts| ts.id_hash != art.base.id_hash)`): replace matching `wardId` rather than stacking.
    const cleanId = wardId.trim().toLowerCase();
    const key = cleanId.length > 0 ? `tal:${cleanId}` : `tal:#${++this.talSeq}`;
    if (cleanId.length > 0) st.wardBars.delete(key);
    st.wardBars.set(key, { left: add, cap: add, untilMs: safeUntil, wardId });
    if (wardId.length > 0) st.wardId = wardId;
    recomputeSideWardTotals(st);
  }

  /** Applies `effect` row named `ward_raise:*` (`[left, until_w, bar_id, cap, raised_flag]`). Returns true when freshly raised. */
  applyWardRaise(side: "A" | "B", row: LogRowDto): { readonly freshRaise: boolean; readonly wardId: string } {
    this.pruneExpiredWards(row.t_ms);
    const st = this.sides[side];
    const left = row.values[0];
    const untilRaw = row.values[1];
    const capRaw = row.values[3];
    const freshRaise = row.values.length < 5 || (row.values[4] ?? 0) >= 0.5;
    const tag = parseWardRaiseTag(row.name);
    const key = resolveWardBarKey(row);
    const safeLeft = left !== undefined && Number.isFinite(left) ? Math.max(0, left) : 0;
    const safeUntil = untilRaw !== undefined && Number.isFinite(untilRaw) ? untilRaw : -1;
    const safeCap =
      capRaw !== undefined && Number.isFinite(capRaw) && capRaw > 0
        ? Math.max(capRaw, safeLeft)
        : Math.max(st.wardBars.get(key)?.cap ?? 0, safeLeft);
    if (safeLeft <= 1e-6 || (safeUntil >= 0 && safeUntil <= row.t_ms)) {
      st.wardBars.delete(key);
    } else {
      st.wardBars.set(key, { left: safeLeft, cap: safeCap, untilMs: safeUntil, wardId: tag });
    }
    if (tag.length > 0) st.wardId = tag;
    recomputeSideWardTotals(st);
    return { freshRaise, wardId: st.wardId || tag };
  }

  /**
   * Reads `values[7]` (shield HP soaked) and `values[9]` (Qi drained by a Drain ward) from a `hit` row.
   * Deducts ONLY `soaked` from active shield bars in FIFO order (`RC607-P1-16`, `RC607-P1-17`);
   * `drained` triggers `"absorb"` ripple feedback without mutating shield HP.
   */
  consumeHitWard(targetSide: "A" | "B", row: LogRowDto): WardHitOutcome {
    this.pruneExpiredWards(row.t_ms);
    const st = this.sides[targetSide];
    const soaked = Math.max(0, row.values[7] ?? 0);
    const drained = Math.max(0, row.values[9] ?? 0);
    if (soaked <= 1e-6 && drained <= 1e-6) {
      return { event: "none", wardId: st.wardId, soaked: 0, drained: 0 };
    }
    const wasActive = st.wardLeft > 1e-6;
    if (soaked > 1e-6 && wasActive) {
      let rem = soaked;
      // Match Rust `defence_shields.rs:208`: drain non-`tal:` bars in ascending `bar_id` order (`standing:0` before `sh:1`), then `tal:`.
      const nonTal = [...st.wardBars.entries()]
        .filter(([key]) => !key.startsWith("tal:"))
        .sort(([a], [b]) => {
          const [an, at] = nonTalBarRank(a);
          const [bn, bt] = nonTalBarRank(b);
          return an !== bn ? an - bn : at - bt;
        });
      const talOnly = [...st.wardBars.entries()].filter(([key]) => key.startsWith("tal:"));
      for (const [key, bar] of [...nonTal, ...talOnly]) {
        if (rem <= 1e-6) break;
        const take = Math.min(bar.left, rem);
        bar.left = Math.max(0, bar.left - take);
        rem -= take;
        if (bar.left <= 1e-6) {
          st.wardBars.delete(key);
        }
      }
      recomputeSideWardTotals(st);
    }
    if (soaked > 1e-6 && wasActive && st.wardLeft <= 1e-6) {
      return { event: "shatter", wardId: st.wardId, soaked, drained };
    }
    return { event: "absorb", wardId: st.wardId, soaked, drained };
  }

  /** Checks `pulse` row HP increase; returns true when heal >= 6% of max HP. */
  applyPulseAndCheckHeal(side: "A" | "B", row: LogRowDto): boolean {
    const st = this.sides[side];
    const nextHp = row.values[0];
    const nextQi = row.values[1];
    let healed = 0;
    if (nextHp !== undefined && Number.isFinite(nextHp)) {
      healed = nextHp - st.hp;
      st.hp = nextHp;
    }
    if (nextQi !== undefined && Number.isFinite(nextQi)) {
      st.qi = nextQi;
    }
    return healed > 0 && healed / Math.max(1, st.hpMax) >= 0.06;
  }

  /** Updates logged HP/Qi snapshots from `hit`, `tick`, `soul`, `art`, `qi_tick`, `reflect`, `return`, `fatigue`. */
  updateHpQi(row: LogRowDto): void {
    this.pruneExpiredWards(row.t_ms);
    const actor: "A" | "B" = row.side === "B" ? "B" : "A";
    const other: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actor === "A" ? "B" : "A";
    switch (row.kind) {
      case "hit": {
        if (row.values[2] !== undefined && Number.isFinite(row.values[2])) this.sides[other].hp = row.values[2];
        if (row.values[3] !== undefined && Number.isFinite(row.values[3])) this.sides[other].qi = row.values[3];
        if (row.values[4] !== undefined && Number.isFinite(row.values[4])) this.sides[actor].hp = row.values[4];
        if (row.values[5] !== undefined && Number.isFinite(row.values[5])) this.sides[actor].qi = row.values[5];
        break;
      }
      case "tick":
      case "soul":
      case "reflect":
      case "return": {
        if (row.values[2] !== undefined && Number.isFinite(row.values[2])) this.sides[other].hp = row.values[2];
        if (row.values[3] !== undefined && Number.isFinite(row.values[3])) this.sides[other].qi = row.values[3];
        break;
      }
      case "qi_tick": {
        if (row.values[1] !== undefined && Number.isFinite(row.values[1])) this.sides[other].hp = row.values[1];
        if (row.values[2] !== undefined && Number.isFinite(row.values[2])) this.sides[other].qi = row.values[2];
        break;
      }
      case "art": {
        if (row.values[1] !== undefined && Number.isFinite(row.values[1])) this.sides[actor].hp = row.values[1];
        if (row.values[2] !== undefined && Number.isFinite(row.values[2])) this.sides[actor].qi = row.values[2];
        break;
      }
      case "pulse": {
        if (row.values[0] !== undefined && Number.isFinite(row.values[0])) this.sides[actor].hp = row.values[0];
        if (row.values[1] !== undefined && Number.isFinite(row.values[1])) this.sides[actor].qi = row.values[1];
        break;
      }
      case "fatigue": {
        if (row.values[1] !== undefined && Number.isFinite(row.values[1])) this.sides[actor].hp = row.values[1];
        break;
      }
      default:
        break;
    }
  }

  /** Returns true exactly once per fight when either fighter drops to `<= 25%` HP. */
  checkClimaxOnce(): boolean {
    if (this.climaxPlayed) return false;
    const lowA = this.sides.A.hp <= this.sides.A.hpMax * 0.25 && this.sides.A.hp > 0;
    const lowB = this.sides.B.hp <= this.sides.B.hpMax * 0.25 && this.sides.B.hp > 0;
    if (lowA || lowB) {
      this.climaxPlayed = true;
      return true;
    }
    return false;
  }

  /** Returns true once, when a tribulation boss first stands at `<= 50%` HP (v1 `_sync_tribulation_portrait_phase`). */
  checkBossPhase2Once(bossSide: "A" | "B"): boolean {
    const boss = this.sides[bossSide];
    if (this.bossPhase2Played || boss.hp <= 0 || boss.hp > boss.hpMax * 0.5) return false;
    this.bossPhase2Played = true;
    return true;
  }

  /**
   * Follows the Dipper Handle's stars from the effect rows of `the-handle-points-east`
   * (`combat_library.json`) and returns true on the row that lights the seventh.
   */
  applyDipperRow(row: LogRowDto): boolean {
    const side = row.side === "B" ? "B" : "A";
    const before = this.dipperStars[side];
    let next = before;
    if (row.kind === "effect") {
      if (row.name === "handle-star") next = before + 1;
      else if (row.name === "handle-lose-order") next = 0;
      else if (row.name === "handle-east-broken") next = 3;
    } else if (row.name === "the-handle-points-east") {
      if (row.kind === "empower") next = 0;
      else if (row.kind === "step") next = Math.max(0, Math.round(row.values[0] ?? 0));
    }
    this.dipperStars[side] = next;
    return before < 7 && next >= 7;
  }

  /**
   * Silently replays state-mutating rows up to `tMs` (inclusive) without triggering SFX,
   * returning the highest replayed `row.index` (`-1` if none; RC507-P1-16).
   */
  replayToTime(playback: FightPlaybackView, tMs: number): number {
    this.reset(playback);
    const eligible = playback.log_rows
      .filter((row) => row.t_ms <= tMs)
      .sort((a, b) => a.t_ms - b.t_ms || a.index - b.index);
    let lastIdx = -1;
    for (const row of eligible) {
      if (row.index > lastIdx) lastIdx = row.index;
      const actorSide: "A" | "B" = row.side === "B" ? "B" : "A";
      const targetSide: "A" | "B" =
        row.other === "A" || row.other === "B" ? row.other : actorSide === "A" ? "B" : "A";
      const kind = row.kind.trim().toLowerCase();
      const nameLow = row.name.trim().toLowerCase();
      if (kind === "tal_ward") {
        this.applyTalWard(actorSide, row.name, row.values[0] ?? 0, row.values[1], row.t_ms);
      } else if (kind === "effect" && (nameLow === "ward_raise" || nameLow.startsWith("ward_raise:"))) {
        this.applyWardRaise(actorSide, row);
      } else if (kind === "hit") {
        this.consumeHitWard(targetSide, row);
      } else if (kind === "pulse") {
        this.applyPulseAndCheckHeal(actorSide, row);
      }
      this.updateHpQi(row);
      this.applyDipperRow(row);
      this.checkBossPhase2Once(tribulationBossSide(playback));
      if (kind !== "down" && kind !== "cull") {
        this.checkClimaxOnce();
      }
    }
    this.pruneExpiredWards(tMs);
    return lastIdx;
  }
}
