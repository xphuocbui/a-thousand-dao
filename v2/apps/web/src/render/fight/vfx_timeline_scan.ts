/**
 * Deterministic `LogRowDto` timeline scanner for `evalFightFrame`:
 * - uses exact `CombatRowTracker` HP/Qi snapshots & post-mitigation damage
 * - tracks exact per-side ward raise / absorb / shatter / hit-ripple state
 * - routes status auras strictly to `targetSide` (`row.other ?? row.side`)
 * - detects real crits (`values[6]`), companion strikes (`hit_kind === "companion"`),
 *   and distinguishes refused deaths (`down` named `"refused"`/`"window"`) from real KO
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import {
  CombatRowTracker,
  isCompanionHitRow,
  isCritRow,
  isRealKoRow,
  isRefusedDeathRow,
  postMitigationDamage,
} from "../../audio/combat_row_state.js";
import type { Vec2 } from "./fighter_visual.js";
import {
  floatingAnchorFor,
  projectWorldToScreen01,
  resolveCompanionUrl,
  resolveStatusAuraUrl,
  type CompanionStrikeState,
  type FloatingDamageNumber,
  type StatusAuraState,
} from "./persistent_layer.js";
import { lookupWardRecipe, type VfxRecipesBundle } from "./vfx_recipes_loader.js";

const WARD_RIPPLE_MS = 480;
const WARD_SHATTER_MS = 560;

export interface ScannedSideWard {
  readonly active: boolean;
  readonly ratio: number;
  readonly key: string | null;
  readonly crackLevel: number;
  readonly absorbPulse: number;
  readonly shatterProgress: number;
  readonly hitUv: readonly [number, number];
  readonly rippleProgress: number;
  readonly rippleStrength: number;
}

export interface TimelineScanResult {
  readonly sideAHp: number;
  readonly sideAQi: number;
  readonly sideBHp: number;
  readonly sideBQi: number;
  readonly recentToA: number;
  readonly recentToB: number;
  readonly wardA: ScannedSideWard;
  readonly wardB: ScannedSideWard;
  readonly downA: boolean;
  readonly downB: boolean;
  readonly candidateFlashMs: readonly number[];
  readonly floatingNumbers: readonly FloatingDamageNumber[];
  readonly statuses: readonly StatusAuraState[];
  readonly activeRow: LogRowDto | null;
  readonly activeRowIndex: number;
  readonly recipeRow: LogRowDto | null;
  readonly companion: CompanionStrikeState | null;
}

function isActionRow(row: LogRowDto): boolean {
  return (
    row.kind === "art" ||
    row.kind === "hit" ||
    row.kind === "soul" ||
    row.kind === "cleanse" ||
    row.kind === "tal_ward" ||
    row.kind === "evade" ||
    row.kind === "down" ||
    row.kind === "cull" ||
    row.kind === "pb_start" ||
    row.kind === "pb_interrupt" ||
    row.kind === "reflect" ||
    row.kind === "return"
  );
}

function hasExplicitRecipe(recipes: VfxRecipesBundle | null, row: LogRowDto): boolean {
  if (recipes === null) return false;
  if (row.vfx_recipe_key !== null && row.vfx_recipe_key.length > 0) return true;
  const k = row.name.trim();
  if (k.length === 0) return false;
  return k in recipes.arts || k in recipes.special || k in recipes.talismans;
}

/** Scans all `LogRowDto` entries up to `tMs` with zero heuristics and exact sim semantics. */
export function scanFightTimeline(
  playback: FightPlaybackView | null,
  recipes: VfxRecipesBundle | null,
  tMs: number,
  baseA: Vec2,
  baseB: Vec2,
  halfX: number,
  halfY: number,
  reducedMotion: boolean,
): TimelineScanResult {
  const tracker = new CombatRowTracker();
  if (playback !== null) tracker.reset(playback);

  const hpMaxA = Math.max(playback?.side_a.hp_max ?? 100, 1);
  const hpMaxB = Math.max(playback?.side_b.hp_max ?? 100, 1);
  const qiMaxA = Math.max(playback?.side_a.qi_max ?? 100, 1);
  const qiMaxB = Math.max(playback?.side_b.qi_max ?? 100, 1);

  let recentToA = 0;
  let recentToB = 0;
  let downA = false;
  let downB = false;

  const lastAbsorbMs: Record<"A" | "B", number> = { A: -9999, B: -9999 };
  const lastAbsorbIdx: Record<"A" | "B", number> = { A: 0, B: 0 };
  const lastShatterMs: Record<"A" | "B", number> = { A: -9999, B: -9999 };
  const wardKey: Record<"A" | "B", string | null> = { A: null, B: null };
  let hadLoggedHp = false;

  const candidateFlashMs: number[] = [];
  const floatingNumbers: FloatingDamageNumber[] = [];
  const statuses: StatusAuraState[] = [];
  const statusSeen = new Set<string>();
  let activeRow: LogRowDto | null = null;
  let activeRowIndex = -1;
  let recipeRow: LogRowDto | null = null;
  let companion: CompanionStrikeState | null = null;

  for (const row of playback?.log_rows ?? []) {
    const dmg = postMitigationDamage(row);
    if ((row.kind === "hit" || row.kind === "soul" || isRealKoRow(row)) && dmg > 0) {
      candidateFlashMs.push(row.t_ms);
    }
    if (row.t_ms > tMs) continue;

    const actorSide: "A" | "B" = row.side === "B" ? "B" : "A";
    const targetSide: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actorSide === "A" ? "B" : "A";
    const age = tMs - row.t_ms;

    if (row.kind === "hit" || row.kind === "soul" || row.kind === "tick" || row.kind === "reflect" || row.kind === "return") {
      if (targetSide === "A") {
        if (age <= 2600) recentToA += dmg;
      } else if (age <= 2600) {
        recentToB += dmg;
      }
      if (row.kind === "hit") {
        const wOutcome = tracker.consumeHitWard(targetSide, row);
        if (wOutcome.event === "shatter") {
          lastShatterMs[targetSide] = row.t_ms;
          lastAbsorbMs[targetSide] = row.t_ms;
          lastAbsorbIdx[targetSide] = row.index;
        } else if (wOutcome.event === "absorb") {
          lastAbsorbMs[targetSide] = row.t_ms;
          lastAbsorbIdx[targetSide] = row.index;
        }
      }
      hadLoggedHp = true;
    } else if (row.kind === "tal_ward") {
      tracker.applyTalWard(actorSide, row.name, row.values[0] ?? 0);
      if (row.name.length > 0) wardKey[actorSide] = row.name;
    } else if (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise")) {
      const res = tracker.applyWardRaise(actorSide, row);
      if (res.wardId.length > 0) wardKey[actorSide] = res.wardId;
    } else if (row.kind === "status" && row.name.length > 0 && age <= 5000) {
      // Status rows emit side = source, other = target (`statuses.rs:669-675`).
      const statusTarget = row.other === "A" || row.other === "B" ? row.other : actorSide;
      if (lookupWardRecipe(recipes, row.name) !== null) {
        wardKey[statusTarget] = row.name;
      }
      const auraUrl = resolveStatusAuraUrl(row.name);
      const skey = `${statusTarget}:${row.name}`;
      if (auraUrl.length > 0 && !statusSeen.has(skey)) {
        statusSeen.add(skey);
        statuses.push({
          side: statusTarget,
          key: row.name,
          textureUrl: auraUrl,
          intensity: Math.max(0.35, 1 - age / 5000),
        });
      }
    } else if (isRealKoRow(row)) {
      if (actorSide === "A") downA = true;
      else downB = true;
    } else if (row.kind === "pulse" || row.kind === "art") {
      hadLoggedHp = true;
    }

    tracker.updateHpQi(row);

    const isComp = isCompanionHitRow(row);
    if (isActionRow(row) && age <= 1250) {
      if (!isComp || hasExplicitRecipe(recipes, row) || activeRow === null) {
        activeRow = row;
        activeRowIndex = row.index;
      }
      if (hasExplicitRecipe(recipes, row)) {
        recipeRow = row;
      }
    }

    if (age >= 0 && age <= 1100 && floatingNumbers.length < 10) {
      const isHit = row.kind === "hit" || row.kind === "soul" || row.kind === "reflect" || row.kind === "return";
      const isEvade = row.kind === "evade";
      const isKo = isRealKoRow(row);
      const isRefused = isRefusedDeathRow(row);
      const isWardRaise =
        row.kind === "tal_ward" ||
        (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise") && (row.values.length < 5 || (row.values[4] ?? 0) >= 0.5));
      if (isHit || isEvade || isKo || isRefused || isWardRaise) {
        const numSide: "A" | "B" = isHit ? targetSide : actorSide;
        const base = numSide === "A" ? baseA : baseB;
        const driftY = (age / 1100) * (reducedMotion ? 0.25 : 0.95);
        const jitterX = ((row.index % 5) - 2) * 0.22;
        const inwardOffset = numSide === "A" ? 0.65 : -0.65;
        const proj = projectWorldToScreen01(
          {
            x: base.x + inwardOffset + jitterX,
            y: base.y + (floatingAnchorFor(isKo || isRefused ? "ko" : "damage") === "head" ? 1.15 : 0.45) + driftY,
          },
          halfX,
          halfY,
        );
        const crit = isCritRow(row);
        const amount = Math.round(dmg);
        const isLastStand = isRefused && row.name.trim().toLowerCase() === "window";
        floatingNumbers.push({
          id: row.index,
          side: numSide,
          text: isKo
            ? "KO!"
            : isLastStand
              ? "LAST STAND!"
              : isRefused
                ? "REFUSED!"
                : isEvade
                  ? "EVADE"
                  : isWardRaise
                    ? "WARD"
                    : crit
                      ? `${amount}!`
                      : `${amount}`,
          kind: isKo
            ? "ko"
            : isRefused
              ? "status"
              : isEvade
                ? "evade"
                : isWardRaise
                  ? "ward"
                  : crit
                    ? "crit"
                    : "damage",
          screenX01: proj.x01,
          screenY01: proj.y01,
          opacity: Math.max(0, 1 - Math.pow(age / 1100, 1.8)),
          scale: isKo ? 1.25 : isRefused ? 1.16 : crit ? 1.18 : 1.0,
        });
      }
    }

    if (isComp && age >= 0 && age <= 750) {
      const bp = age / 750;
      const from = actorSide === "A" ? baseA : baseB;
      const to = actorSide === "A" ? baseB : baseA;
      companion = {
        side: actorSide,
        companionKey: row.name,
        textureUrl: resolveCompanionUrl(row.name),
        progress: bp,
        x: from.x + (to.x - from.x) * bp,
        y: from.y + Math.sin(bp * Math.PI) * 1.15,
      };
    }
  }

  const buildWard = (side: "A" | "B"): ScannedSideWard => {
    const tr = tracker.getSide(side);
    const activeNow = tr.wardLeft > 1e-6;
    const ratio = tr.wardCap > 1e-6 ? Math.min(1, Math.max(0, tr.wardLeft / tr.wardCap)) : 0;
    const shatterAge = tMs - lastShatterMs[side];
    const shattering = shatterAge >= 0 && shatterAge <= WARD_SHATTER_MS;
    const absorbAge = tMs - lastAbsorbMs[side];
    const rippling = absorbAge >= 0 && absorbAge <= WARD_RIPPLE_MS;
    const hitU = side === "A" ? 0.72 : 0.28;
    const hitV = 0.34 + ((lastAbsorbIdx[side] % 3) * 0.16);
    return {
      active: activeNow || shattering,
      ratio,
      key: wardKey[side] ?? (tr.wardId.length > 0 ? tr.wardId : null),
      crackLevel: tr.wardCap > 1e-6 ? Math.min(1, Math.max(0, 1 - ratio)) : 0,
      absorbPulse: rippling ? Math.max(0, 1 - absorbAge / WARD_RIPPLE_MS) : 0,
      shatterProgress: shattering ? Math.min(1, shatterAge / WARD_SHATTER_MS) : 0,
      hitUv: [hitU, hitV],
      rippleProgress: rippling ? Math.min(1, absorbAge / WARD_RIPPLE_MS) : 1,
      rippleStrength: rippling ? (reducedMotion ? 0.45 : 1.05) * Math.max(0, 1 - absorbAge / WARD_RIPPLE_MS) : 0,
    };
  };

  const stA = tracker.getSide("A");
  const stB = tracker.getSide("B");
  const sideAHp = hadLoggedHp
    ? Math.min(1, Math.max(0, stA.hp / hpMaxA))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_a.hp_end ?? hpMaxA) / hpMaxA - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));
  const sideBHp = hadLoggedHp
    ? Math.min(1, Math.max(0, stB.hp / hpMaxB))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_b.hp_end ?? hpMaxB) / hpMaxB - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));
  const sideAQi = hadLoggedHp
    ? Math.min(1, Math.max(0, stA.qi / qiMaxA))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_a.qi_end ?? qiMaxA) / qiMaxA - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));
  const sideBQi = hadLoggedHp
    ? Math.min(1, Math.max(0, stB.qi / qiMaxB))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_b.qi_end ?? qiMaxB) / qiMaxB - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));

  return {
    sideAHp, sideAQi, sideBHp, sideBQi,
    recentToA, recentToB,
    wardA: buildWard("A"),
    wardB: buildWard("B"),
    downA, downB,
    candidateFlashMs, floatingNumbers, statuses,
    activeRow, activeRowIndex, recipeRow, companion,
  };
}
