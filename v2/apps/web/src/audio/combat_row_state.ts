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

interface SideTrack {
  wardLeft: number;
  wardCap: number;
  wardId: string;
  hp: number;
  hpMax: number;
  qi: number;
  qiMax: number;
}

/** Tracks per-fight ward pool, logged HP/Qi snapshots, and climax pulse state. */
export class CombatRowTracker {
  private readonly sides: Record<"A" | "B", SideTrack> = {
    A: { wardLeft: 0, wardCap: 0, wardId: "", hp: 100, hpMax: 100, qi: 100, qiMax: 100 },
    B: { wardLeft: 0, wardCap: 0, wardId: "", hp: 100, hpMax: 100, qi: 100, qiMax: 100 },
  };
  private climaxPlayed = false;
  private initializedFightId = "";

  reset(playback?: FightPlaybackView): void {
    this.climaxPlayed = false;
    this.initializedFightId = playback?.fight_id ?? "";
    const hpA = Math.max(1, playback?.side_a.hp_max ?? 100);
    const qiA = Math.max(1, playback?.side_a.qi_max ?? 100);
    const hpB = Math.max(1, playback?.side_b.hp_max ?? 100);
    const qiB = Math.max(1, playback?.side_b.qi_max ?? 100);
    this.sides.A = { wardLeft: 0, wardCap: 0, wardId: "", hp: hpA, hpMax: hpA, qi: qiA, qiMax: qiA };
    this.sides.B = { wardLeft: 0, wardCap: 0, wardId: "", hp: hpB, hpMax: hpB, qi: qiB, qiMax: qiB };
  }

  ensureInitialized(playback: FightPlaybackView): void {
    if (this.initializedFightId !== playback.fight_id) {
      this.reset(playback);
    }
  }

  getSide(side: "A" | "B"): Readonly<SideTrack> {
    return this.sides[side];
  }

  applyTalWard(side: "A" | "B", wardId: string, amount: number): void {
    const st = this.sides[side];
    const add = Number.isFinite(amount) && amount > 0 ? amount : 0;
    st.wardLeft += add;
    if (st.wardLeft > st.wardCap) st.wardCap = st.wardLeft;
    if (wardId.length > 0) st.wardId = wardId;
  }

  /** Applies `effect` row named `ward_raise:*` (`[left, -1, bar_id, cap, raised_flag]`). Returns true when freshly raised. */
  applyWardRaise(side: "A" | "B", row: LogRowDto): { readonly freshRaise: boolean; readonly wardId: string } {
    const st = this.sides[side];
    const left = row.values[0];
    const cap = row.values[3];
    const freshRaise = row.values.length < 5 || (row.values[4] ?? 0) >= 0.5;
    if (left !== undefined && Number.isFinite(left)) {
      st.wardLeft = Math.max(0, left);
    }
    if (cap !== undefined && Number.isFinite(cap) && cap > 0) {
      st.wardCap = Math.max(cap, st.wardLeft);
    } else if (st.wardLeft > st.wardCap) {
      st.wardCap = st.wardLeft;
    }
    const tag = parseWardRaiseTag(row.name);
    if (tag.length > 0) st.wardId = tag;
    return { freshRaise, wardId: st.wardId || tag };
  }

  /** Reads `values[7]` (ward soak) and `values[9]` (ward drain) from a `hit` row on the defender. */
  consumeHitWard(targetSide: "A" | "B", row: LogRowDto): WardHitOutcome {
    const st = this.sides[targetSide];
    const soaked = Math.max(0, row.values[7] ?? 0);
    const drained = Math.max(0, row.values[9] ?? 0);
    const total = soaked + drained;
    if (total <= 1e-6) {
      return { event: "none", wardId: st.wardId, soaked: 0, drained: 0 };
    }
    const wasActive = st.wardLeft > 1e-6;
    if (wasActive) {
      st.wardLeft = Math.max(0, st.wardLeft - total);
    }
    if (wasActive && st.wardLeft <= 1e-6) {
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
}
