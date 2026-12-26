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
import { isAdditiveFlipbookUrl, normalizeVfxUrl } from "./archetypes.js";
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
import { lookupVfxRecipe, lookupWardRecipeExact, type VfxRecipesBundle } from "./vfx_recipes_loader.js";

const WARD_RIPPLE_MS = 480;
const WARD_SHATTER_MS = 560;

export interface ScannedSideWard {
  readonly active: boolean;
  readonly ratio: number;
  readonly key: string | null;
  readonly crackLevel: number;
  readonly absorbPulse: number;
  readonly shatterProgress: number;
  readonly shatterStartMs: number | null;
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
  readonly koRowMs: number | null;
  readonly candidateFlashMs: readonly number[];
  readonly floatingNumbers: readonly FloatingDamageNumber[];
  readonly statuses: readonly StatusAuraState[];
  readonly activeRow: LogRowDto | null;
  readonly activeRowIndex: number;
  readonly recipeRow: LogRowDto | null;
  readonly companion: CompanionStrikeState | null;
}

export interface RowFlashOnsets {
  readonly impactDelayMs: number;
  readonly damageOrKoT: number | null;
  readonly flipbookT: number | null;
  readonly tribPillarT: number | null;
  readonly beatDurationMs: number;
}

const BUFF_STATUS_AURA_URLS = new Set<string>([
  "/assets/vfx/status_auras/aura_empowered.webp",
  "/assets/vfx/status_auras/aura_regen_vitality.webp",
]);

function isBuffStatusAura(name: string, textureUrl: string): boolean {
  if (BUFF_STATUS_AURA_URLS.has(textureUrl)) return true;
  const low = name.trim().toLowerCase();
  return low.includes("regen") || low.includes("empower") || low.includes("heal") || low.includes("buff");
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

function isReactionRow(row: LogRowDto): boolean {
  return row.kind === "evade" || row.kind === "down" || row.kind === "cull" || row.kind === "reflect" || row.kind === "return";
}

function rowActingSide(row: LogRowDto): "A" | "B" {
  const side = row.side === "B" ? "B" : "A";
  return row.kind === "evade" || row.kind === "down" || row.kind === "cull" ? (side === "A" ? "B" : "A") : side;
}

function hasExplicitRecipe(recipes: VfxRecipesBundle | null, row: LogRowDto): boolean {
  if (recipes === null) return false;
  if (row.vfx_recipe_key !== null && row.vfx_recipe_key.length > 0) return true;
  const k = row.name.trim();
  if (k.length === 0) return false;
  return k in recipes.arts || k in recipes.special || k in recipes.talismans;
}

/**
 * Computes all photosensitive flash-candidate onset timestamps for one `LogRowDto` (`RC15-7B-P0-01`):
 * - damage/KO flash at impact beat (or `row.t_ms`)
 * - additive flipbook onset at impact or afterglow beat (covering all 76 additive afterglow-only recipes & 0-dmg casts)
 * - tribulation bolt pillar onset on boss strike turns
 */
export function computeRowFlashOnsets(
  recipes: VfxRecipesBundle | null,
  row: LogRowDto,
  isTrib: boolean,
): RowFlashOnsets {
  const isHitOrSoul = row.kind === "hit" || row.kind === "soul";
  const dmg = postMitigationDamage(row);
  const rec = isActionRow(row) ? lookupVfxRecipe(recipes, row.vfx_recipe_key ?? row.name) : null;
  let earliestImpact = Infinity;
  let earliestAfterglow = Infinity;
  let earliestStrike = Infinity;
  let maxEnd = 0;
  for (const b of rec?.beats ?? []) {
    const end = b.delay_ms + Math.max(40, b.duration_ms);
    if (end > maxEnd) maxEnd = end;
    if (b.kind === "impact" && b.delay_ms >= 0 && b.delay_ms < earliestImpact) earliestImpact = b.delay_ms;
    if (b.kind === "afterglow" && b.delay_ms >= 0 && b.delay_ms < earliestAfterglow) earliestAfterglow = b.delay_ms;
    if ((b.kind === "strike" || b.kind === "travel") && b.delay_ms >= 0 && b.delay_ms < earliestStrike) {
      earliestStrike = b.delay_ms;
    }
  }
  const beatDurationMs = Math.max(rec?.duration_ms ?? 640, 260, maxEnd);
  const impactDelayMs = Number.isFinite(earliestImpact) ? earliestImpact : 0;
  const damageOrKoT = isHitOrSoul && dmg > 0 ? row.t_ms + impactDelayMs : isRealKoRow(row) ? row.t_ms : null;

  let flipbookT: number | null = null;
  const sig = rec?.signature;
  const isHealCast = (rec?.cast_role ?? "").toLowerCase().includes("heal") || (sig?.heal_flipbook ?? "").length > 0;
  const rawFlip = sig?.heal_flipbook && sig.heal_flipbook.length > 0 ? sig.heal_flipbook : sig?.impact_flipbook;
  const flipUrl = normalizeVfxUrl(rawFlip);
  if (isActionRow(row) && !isReactionRow(row) && flipUrl !== null && isAdditiveFlipbookUrl(flipUrl, isHealCast)) {
    const flipDelay = Number.isFinite(earliestImpact)
      ? earliestImpact
      : Number.isFinite(earliestAfterglow)
        ? earliestAfterglow
        : (rec?.beats.length ?? 0) === 0
          ? Math.round(beatDurationMs * 0.15)
          : 0;
    flipbookT = row.t_ms + flipDelay;
  }

  const isTribBossRow =
    isTrib &&
    isActionRow(row) &&
    !isReactionRow(row) &&
    (rowActingSide(row) === "B" || row.name === "tribulation_strike" || row.vfx_recipe_key === "tribulation_strike");
  const tribPillarT = isTribBossRow ? row.t_ms + (Number.isFinite(earliestStrike) ? earliestStrike : 0) : null;

  return { impactDelayMs, damageOrKoT, flipbookT, tribPillarT, beatDurationMs };
}

export interface FrameFlashAdmission {
  readonly flashAdmitted: boolean;
  readonly flipbookAdmitted: boolean;
  readonly tribPillarAdmitted: boolean;
  readonly effFlashIntensity: number;
  readonly activeFlashBeatKeys: readonly string[];
}

/** Resolves per-event beat admission and active beat keys for `evalFightFrame` (`RC15-7B-P0-01`). */
export function resolveFrameFlashAdmission(
  recipes: VfxRecipesBundle | null,
  tMs: number,
  reducedMotion: boolean,
  isTrib: boolean,
  isTribBossTurn: boolean,
  koActive: boolean,
  chosenRow: LogRowDto | null,
  activeRow: LogRowDto | null,
  beatElapsedMs: number,
  beatDur: number,
  scan: TimelineScanResult,
  admittedSet: ReadonlySet<number>,
  flashIntensity: number,
  latestFlashMs: number | null,
): FrameFlashAdmission {
  const isAdmittedTs = (ts: number | null): boolean =>
    reducedMotion ? false : ts === null || ts > tMs ? true : admittedSet.has(ts);
  const chosenOnsets = chosenRow !== null ? computeRowFlashOnsets(recipes, chosenRow, isTrib) : null;
  const activeOnsets = activeRow !== null ? computeRowFlashOnsets(recipes, activeRow, isTrib) : null;
  const activeRowAdmitted =
    !reducedMotion &&
    isAdmittedTs(chosenOnsets?.damageOrKoT ?? null) &&
    isAdmittedTs(activeOnsets?.damageOrKoT ?? null);
  const flipbookAdmitted =
    !reducedMotion &&
    activeRowAdmitted &&
    isAdmittedTs(chosenOnsets?.flipbookT ?? null) &&
    (!koActive || isAdmittedTs(scan.koRowMs));
  const shatterAdmittedA = !reducedMotion && isAdmittedTs(scan.wardA.shatterStartMs);
  const shatterAdmittedB = !reducedMotion && isAdmittedTs(scan.wardB.shatterStartMs);
  const tribPillarAdmitted =
    !reducedMotion && (!isTribBossTurn || isAdmittedTs(chosenOnsets?.tribPillarT ?? null));
  const flashAdmitted = reducedMotion
    ? false
    : activeRowAdmitted && flipbookAdmitted && shatterAdmittedA && shatterAdmittedB && tribPillarAdmitted;
  const effFlashIntensity = flashAdmitted ? flashIntensity : 0;

  const beatKeySet = new Set<string>();
  const addKey = (ts: number | null, alive: boolean): void => {
    if (alive && ts !== null && ts <= tMs) beatKeySet.add(`ts:${ts}`);
  };
  const chosenAlive = chosenRow !== null && beatElapsedMs <= beatDur;
  const activeAlive = activeRow !== null && activeOnsets !== null && tMs - activeRow.t_ms <= activeOnsets.beatDurationMs;
  addKey(chosenOnsets?.damageOrKoT ?? null, chosenAlive);
  addKey(chosenOnsets?.flipbookT ?? null, chosenAlive);
  addKey(chosenOnsets?.tribPillarT ?? null, chosenAlive && isTribBossTurn);
  addKey(activeOnsets?.damageOrKoT ?? null, activeAlive);
  addKey(scan.wardA.shatterStartMs, scan.wardA.shatterProgress > 0);
  addKey(scan.wardB.shatterStartMs, scan.wardB.shatterProgress > 0);
  if (latestFlashMs !== null && effFlashIntensity > 0) beatKeySet.add(`ts:${latestFlashMs}`);
  return {
    flashAdmitted,
    flipbookAdmitted,
    tribPillarAdmitted,
    effFlashIntensity,
    activeFlashBeatKeys: Array.from(beatKeySet),
  };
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
  isTrib: boolean = false,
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
  let koRowMs: number | null = null;

  const lastAbsorbMs: Record<"A" | "B", number> = { A: -9999, B: -9999 };
  const lastAbsorbIdx: Record<"A" | "B", number> = { A: 0, B: 0 };
  const lastShatterMs: Record<"A" | "B", number> = { A: -9999, B: -9999 };
  const wardKey: Record<"A" | "B", string | null> = { A: null, B: null };
  let hadLoggedHp = false;

  const candidateFlashMs: number[] = [];
  const flashSeen = new Set<number>();
  const recordFlashCandidate = (ts: number | null): void => {
    if (ts !== null && ts <= tMs && !flashSeen.has(ts)) {
      flashSeen.add(ts);
      candidateFlashMs.push(ts);
    }
  };
  const floatingNumbers: FloatingDamageNumber[] = [];
  const activeStatuses: Record<
    "A" | "B",
    Map<string, { readonly key: string; readonly tMs: number; readonly untilMs: number; readonly textureUrl: string }>
  > = {
    A: new Map(),
    B: new Map(),
  };
  let activeRow: LogRowDto | null = null;
  let activeRowIndex = -1;
  let recipeRow: LogRowDto | null = null;
  let companion: CompanionStrikeState | null = null;

  for (const row of playback?.log_rows ?? []) {
    if (row.t_ms > tMs) continue;
    const dmg = postMitigationDamage(row);
    const onsets = computeRowFlashOnsets(recipes, row, isTrib);
    recordFlashCandidate(onsets.damageOrKoT);
    recordFlashCandidate(onsets.flipbookT);
    recordFlashCandidate(onsets.tribPillarT);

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
          // Align ward-shatter visual & flash with delayed impact beat (`RC15-7B-P0-01`).
          const shatterT = row.t_ms + onsets.impactDelayMs;
          lastShatterMs[targetSide] = shatterT;
          lastAbsorbMs[targetSide] = shatterT;
          lastAbsorbIdx[targetSide] = row.index;
          recordFlashCandidate(shatterT);
        } else if (wOutcome.event === "absorb") {
          lastAbsorbMs[targetSide] = row.vfx_recipe_key !== null ? row.t_ms + onsets.impactDelayMs : row.t_ms;
          lastAbsorbIdx[targetSide] = row.index;
        }
      }
      hadLoggedHp = true;
    } else if (row.kind === "tal_ward") {
      tracker.pruneExpiredWards(row.t_ms);
      if (tracker.getSide(actorSide).wardLeft <= 1e-6) lastAbsorbMs[actorSide] = -9999;
      tracker.applyTalWard(actorSide, row.name, row.values[0] ?? 0, row.values[1], row.t_ms);
      if (row.name.length > 0) wardKey[actorSide] = row.name;
    } else if (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise")) {
      tracker.pruneExpiredWards(row.t_ms);
      const wasEmpty = tracker.getSide(actorSide).wardLeft <= 1e-6;
      const res = tracker.applyWardRaise(actorSide, row);
      if (wasEmpty && tracker.getSide(actorSide).wardLeft > 1e-6) lastAbsorbMs[actorSide] = -9999;
      if (res.wardId.length > 0) wardKey[actorSide] = res.wardId;
    } else if (row.kind === "status" && row.name.length > 0) {
      // Status rows emit side = source, other = target (`statuses.rs:669-675`); exact lookup avoids substring collisions (RC507-P2-13).
      const statusTarget = row.other === "A" || row.other === "B" ? row.other : actorSide;
      if (age <= 5000 && lookupWardRecipeExact(recipes, row.name) !== null) {
        wardKey[statusTarget] = row.name;
      }
      const auraUrl = resolveStatusAuraUrl(row.name);
      if (auraUrl.length > 0) {
        const rawUntil = row.values[1];
        const untilMs =
          rawUntil !== undefined && Number.isFinite(rawUntil)
            ? rawUntil < 0
              ? Infinity
              : rawUntil > 0
                ? rawUntil
                : row.t_ms + 5000
            : row.t_ms + 5000;
        activeStatuses[statusTarget].set(row.name.trim().toLowerCase(), {
          key: row.name,
          tMs: row.t_ms,
          untilMs,
          textureUrl: auraUrl,
        });
      }
    } else if (row.kind === "cleanse") {
      const cleanseTarget: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actorSide;
      const targetName = row.name.trim().toLowerCase();
      const map = activeStatuses[cleanseTarget];
      if (targetName.length > 0) {
        map.delete(targetName);
      } else {
        for (const [k, entry] of [...map.entries()]) {
          if (!isBuffStatusAura(entry.key, entry.textureUrl)) {
            map.delete(k);
          }
        }
      }
    } else if (isRealKoRow(row)) {
      if (actorSide === "A") downA = true;
      else downB = true;
      koRowMs = row.t_ms;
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

    if (age >= 0 && age <= 1100) {
      const isHit = row.kind === "hit" || row.kind === "soul" || row.kind === "reflect" || row.kind === "return";
      const isEvade = row.kind === "evade";
      const isKo = isRealKoRow(row);
      const isRefused = isRefusedDeathRow(row);
      const amount = Math.round(dmg);
      const isWardRaise =
        row.kind === "tal_ward" ||
        (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise") && (row.values.length < 5 || (row.values[4] ?? 0) >= 0.5));
      if ((isHit && amount > 0) || isEvade || isKo || isRefused || isWardRaise) {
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
        const isLastStand = isRefused && row.name.trim().toLowerCase() === "window";
        // Evict oldest floating popup so the 10 most recent hits stay visible (RC507-P3-14).
        if (floatingNumbers.length >= 10) floatingNumbers.shift();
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
      crackLevel: tr.wardCap > 1e-6 && ratio < 0.45 ? Math.min(0.90, Math.max(0, ((0.45 - ratio) / 0.45) * 0.90)) : 0,
      absorbPulse: rippling ? Math.max(0, 1 - absorbAge / WARD_RIPPLE_MS) : 0,
      shatterProgress: shattering ? Math.min(1, shatterAge / WARD_SHATTER_MS) : 0,
      shatterStartMs: shattering ? lastShatterMs[side] : null,
      hitUv: [hitU, hitV],
      rippleProgress: rippling ? Math.min(1, absorbAge / WARD_RIPPLE_MS) : 1,
      rippleStrength: rippling ? (reducedMotion ? 0.45 : 1.05) * Math.max(0, 1 - absorbAge / WARD_RIPPLE_MS) : 0,
    };
  };

  const statuses: StatusAuraState[] = [];
  for (const side of ["A", "B"] as const) {
    for (const entry of activeStatuses[side].values()) {
      const age = tMs - entry.tMs;
      if (age >= 0 && tMs <= entry.untilMs) {
        const span = Number.isFinite(entry.untilMs) ? Math.max(1, entry.untilMs - entry.tMs) : 5000;
        statuses.push({
          side,
          key: entry.key,
          textureUrl: entry.textureUrl,
          intensity: Number.isFinite(entry.untilMs) ? Math.max(0.35, 1 - age / span) : 0.85,
        });
      }
    }
  }

  tracker.pruneExpiredWards(tMs);
  const stA = tracker.getSide("A");
  const stB = tracker.getSide("B");
  const useLoggedBars = hadLoggedHp || (playback !== null && playback.log_rows.length > 0);
  const sideAHp = useLoggedBars
    ? Math.min(1, Math.max(0, stA.hp / hpMaxA))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_a.hp_end ?? hpMaxA) / hpMaxA - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));
  const sideBHp = useLoggedBars
    ? Math.min(1, Math.max(0, stB.hp / hpMaxB))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_b.hp_end ?? hpMaxB) / hpMaxB - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));
  const sideAQi = useLoggedBars
    ? Math.min(1, Math.max(0, stA.qi / qiMaxA))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_a.qi_end ?? qiMaxA) / qiMaxA - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));
  const sideBQi = useLoggedBars
    ? Math.min(1, Math.max(0, stB.qi / qiMaxB))
    : Math.min(1, Math.max(0, 1 + ((playback?.side_b.qi_end ?? qiMaxB) / qiMaxB - 1) * (tMs / Math.max(playback?.duration_ms ?? 1, 1))));

  candidateFlashMs.sort((a, b) => a - b);

  return {
    sideAHp, sideAQi, sideBHp, sideBQi,
    recentToA, recentToB,
    wardA: buildWard("A"),
    wardB: buildWard("B"),
    downA, downB, koRowMs,
    candidateFlashMs, floatingNumbers, statuses,
    activeRow, activeRowIndex, recipeRow, companion,
  };
}
