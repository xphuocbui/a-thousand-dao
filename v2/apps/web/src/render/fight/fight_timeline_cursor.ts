/**
 * Pre-extracted monotonic per-side timeline cursor for `FightScene` & `evalFightFrame` (`T-155`).
 *
 * Processes each `LogRowDto` at most once during forward playback (`O(1)` amortized per frame),
 * caches per-row `computeRowFlashOnsets` once per playback, and cleanly resets on backward
 * scrub/seek (`tMs < lastTMs`) to guarantee 100% bit-exact parity with `scanFightTimeline`.
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import { CombatRowTracker } from "../../audio/combat_row_state.js";
import type { Vec2 } from "./fighter_visual.js";
import type { StatusAuraState } from "./persistent_layer.js";
import type { VfxRecipesBundle } from "./vfx_recipes_loader.js";
import { scanFightTimeline, type TimelineScanResult } from "./vfx_timeline_scan.js";
import {
  buildCompanionState,
  buildFloatingNumbers,
  buildScannedSideWard,
  createSideState,
  extractTimelineRows,
  isBuffStatusAura,
  isMonotonicRows,
  resetSideState,
  type PreExtractedRow,
  type SideCursorState,
} from "./fight_timeline_cursor_helpers.js";

export interface FightTimelineCursorStats {
  readonly rowsProcessedTotal: number;
  readonly resetCount: number;
  readonly cursorIndex: number;
  readonly lastTMs: number;
}

/**
 * Stateful per-side monotonic timeline cursor backing `FightScene`.
 * Supports O(1)-amortized forward playback and exact reset on backward scrub/seek.
 */
export class FightTimelineCursor {
  private boundPlayback: FightPlaybackView | null = null;
  private boundRecipes: VfxRecipesBundle | null = null;
  private boundIsTrib = false;
  private boundRowCount = -1;
  private monotonic = true;
  private extracted: PreExtractedRow[] = [];

  private readonly tracker = new CombatRowTracker();
  private readonly sides: Record<"A" | "B", SideCursorState> = {
    A: createSideState(),
    B: createSideState(),
  };

  private rowCursor = 0;
  private lastTMs = -1;
  private hadLoggedHp = false;
  private koRowMs: number | null = null;
  private readonly candidateFlashMs: number[] = [];
  private readonly flashSeen = new Set<number>();
  private pendingFlashCandidates: number[] = [];
  private recentActionRows: PreExtractedRow[] = [];
  private recentActionHead = 0;
  private recentPopupRows: PreExtractedRow[] = [];
  private recentPopupHead = 0;
  private lastCompanionRow: PreExtractedRow | null = null;

  private rowsProcessedTotal = 0;
  private resetCount = 0;

  /** Clears bound playback and internal cursor state (called on unmount/dispose or new playback). */
  clear(): void {
    this.boundPlayback = null;
    this.boundRecipes = null;
    this.boundIsTrib = false;
    this.boundRowCount = -1;
    this.monotonic = true;
    this.extracted = [];
    this.resetProgress(null);
  }

  /** Returns cursor counters for unit testing & perf diagnostics. */
  getStats(): FightTimelineCursorStats {
    return {
      rowsProcessedTotal: this.rowsProcessedTotal,
      resetCount: this.resetCount,
      cursorIndex: this.rowCursor,
      lastTMs: this.lastTMs,
    };
  }

  /** Evaluates the exact `TimelineScanResult` at `tMs`, advancing monotonically or resetting on backward seek. */
  scan(
    playback: FightPlaybackView | null,
    recipes: VfxRecipesBundle | null,
    tMs: number,
    baseA: Vec2,
    baseB: Vec2,
    halfX: number,
    halfY: number,
    reducedMotion: boolean,
    isTrib = false,
  ): TimelineScanResult {
    const rowCount = playback?.log_rows.length ?? 0;
    if (
      playback !== this.boundPlayback ||
      recipes !== this.boundRecipes ||
      isTrib !== this.boundIsTrib ||
      rowCount !== this.boundRowCount
    ) {
      this.bind(playback, recipes, isTrib);
    }

    if (!this.monotonic) {
      return scanFightTimeline(playback, recipes, tMs, baseA, baseB, halfX, halfY, reducedMotion, isTrib);
    }

    if (this.lastTMs >= 0 && tMs < this.lastTMs) {
      this.resetProgress(playback);
      this.resetCount += 1;
    }

    this.advanceTo(tMs);
    this.lastTMs = tMs;
    return this.buildResult(playback, tMs, baseA, baseB, halfX, halfY, reducedMotion);
  }

  private bind(playback: FightPlaybackView | null, recipes: VfxRecipesBundle | null, isTrib: boolean): void {
    this.boundPlayback = playback;
    this.boundRecipes = recipes;
    this.boundIsTrib = isTrib;
    const rows = playback?.log_rows ?? [];
    this.boundRowCount = rows.length;
    this.monotonic = isMonotonicRows(rows);
    this.extracted = this.monotonic ? extractTimelineRows(rows, recipes, isTrib) : [];
    this.resetProgress(playback);
  }

  private resetProgress(playback: FightPlaybackView | null): void {
    this.tracker.reset(playback ?? undefined);
    resetSideState(this.sides.A);
    resetSideState(this.sides.B);
    this.rowCursor = 0;
    this.lastTMs = -1;
    this.hadLoggedHp = false;
    this.koRowMs = null;
    this.candidateFlashMs.length = 0;
    this.flashSeen.clear();
    this.pendingFlashCandidates.length = 0;
    this.recentActionRows.length = 0;
    this.recentActionHead = 0;
    this.recentPopupRows.length = 0;
    this.recentPopupHead = 0;
    this.lastCompanionRow = null;
  }

  private recordFlash(ts: number | null, tMs: number): boolean {
    if (ts === null) return false;
    if (ts > tMs) {
      this.pendingFlashCandidates.push(ts);
      return false;
    }
    if (this.flashSeen.has(ts)) return false;
    this.flashSeen.add(ts);
    this.candidateFlashMs.push(ts);
    return true;
  }

  private advanceTo(tMs: number): void {
    let flashDirty = false;
    if (this.pendingFlashCandidates.length > 0) {
      const remaining: number[] = [];
      for (let i = 0; i < this.pendingFlashCandidates.length; i += 1) {
        const ts = this.pendingFlashCandidates[i]!;
        if (ts <= tMs) {
          if (!this.flashSeen.has(ts)) {
            this.flashSeen.add(ts);
            this.candidateFlashMs.push(ts);
            flashDirty = true;
          }
        } else {
          remaining.push(ts);
        }
      }
      this.pendingFlashCandidates = remaining;
    }

    const total = this.extracted.length;
    while (this.rowCursor < total) {
      const item = this.extracted[this.rowCursor]!;
      const row = item.row;
      if (row.t_ms > tMs) break;
      this.rowCursor += 1;
      this.rowsProcessedTotal += 1;

      if (this.recordFlash(item.onsets.damageOrKoT, tMs)) flashDirty = true;
      if (this.recordFlash(item.onsets.flipbookT, tMs)) flashDirty = true;
      if (this.recordFlash(item.onsets.tribPillarT, tMs)) flashDirty = true;

      const actorSt = this.sides[item.actorSide];
      const targetSt = this.sides[item.targetSide];

      if (item.isDamage) {
        targetSt.recentDamage.push({ tMs: row.t_ms, dmg: item.dmg });
        if (row.kind === "hit") {
          const wOutcome = this.tracker.consumeHitWard(item.targetSide, row);
          if (wOutcome.event === "shatter") {
            const shatterT = row.t_ms + item.onsets.impactDelayMs;
            targetSt.lastShatterMs = shatterT;
            targetSt.lastAbsorbMs = shatterT;
            targetSt.lastAbsorbIdx = row.index;
            if (this.recordFlash(shatterT, tMs)) flashDirty = true;
          } else if (wOutcome.event === "absorb") {
            const absorbT = row.vfx_recipe_key !== null ? row.t_ms + item.onsets.impactDelayMs : row.t_ms;
            targetSt.lastAbsorbMs = absorbT;
            targetSt.lastAbsorbIdx = row.index;
            if (this.recordFlash(absorbT, tMs)) flashDirty = true;
          }
        }
        this.hadLoggedHp = true;
      } else if (row.kind === "tal_ward") {
        this.tracker.pruneExpiredWards(row.t_ms);
        if (this.tracker.getSide(item.actorSide).wardLeft <= 1e-6) actorSt.lastAbsorbMs = -9999;
        this.tracker.applyTalWard(item.actorSide, row.name, row.values[0] ?? 0, row.values[1], row.t_ms);
        if (row.name.length > 0) actorSt.wardKeyHistory.push({ key: row.name, tMs: row.t_ms, fromStatus: false });
      } else if (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise")) {
        this.tracker.pruneExpiredWards(row.t_ms);
        const wasEmpty = this.tracker.getSide(item.actorSide).wardLeft <= 1e-6;
        const res = this.tracker.applyWardRaise(item.actorSide, row);
        if (wasEmpty && this.tracker.getSide(item.actorSide).wardLeft > 1e-6) actorSt.lastAbsorbMs = -9999;
        if (res.wardId.length > 0) actorSt.wardKeyHistory.push({ key: res.wardId, tMs: row.t_ms, fromStatus: false });
      } else if (row.kind === "status" && row.name.length > 0) {
        const statusTarget: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : item.actorSide;
        const stSide = this.sides[statusTarget];
        if (item.isStatusWardKey) stSide.wardKeyHistory.push({ key: row.name, tMs: row.t_ms, fromStatus: true });
        if (item.statusAuraUrl.length > 0) {
          const rawUntil = row.values[1];
          const untilMs =
            rawUntil !== undefined && Number.isFinite(rawUntil)
              ? rawUntil < 0 ? Infinity : rawUntil > 0 ? rawUntil : row.t_ms + 5000
              : row.t_ms + 5000;
          stSide.activeStatuses.set(row.name.trim().toLowerCase(), {
            key: row.name, tMs: row.t_ms, untilMs, textureUrl: item.statusAuraUrl,
          });
        }
      } else if (row.kind === "cleanse") {
        const cleanseTarget: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : item.actorSide;
        const targetName = row.name.trim().toLowerCase();
        const map = this.sides[cleanseTarget].activeStatuses;
        if (targetName.length > 0) {
          map.delete(targetName);
        } else {
          for (const [k, entry] of [...map.entries()]) {
            if (!isBuffStatusAura(entry.key, entry.textureUrl)) map.delete(k);
          }
        }
      } else if (item.isKo) {
        actorSt.down = true;
        this.koRowMs = row.t_ms;
      } else if (row.kind === "pulse" || row.kind === "art") {
        this.hadLoggedHp = true;
      }

      this.tracker.updateHpQi(row);
      if (item.isAction) this.recentActionRows.push(item);
      if (item.isPopup) this.recentPopupRows.push(item);
      if (item.isComp) this.lastCompanionRow = item;
    }

    if (flashDirty) this.candidateFlashMs.sort((a, b) => a - b);

    for (const side of ["A", "B"] as const) {
      const s = this.sides[side];
      while (s.recentDamageHead < s.recentDamage.length && tMs - s.recentDamage[s.recentDamageHead]!.tMs > 2600) {
        s.recentDamageHead += 1;
      }
    }
    while (this.recentActionHead < this.recentActionRows.length && tMs - this.recentActionRows[this.recentActionHead]!.row.t_ms > 1250) {
      this.recentActionHead += 1;
    }
    while (this.recentPopupHead < this.recentPopupRows.length && tMs - this.recentPopupRows[this.recentPopupHead]!.row.t_ms > 1100) {
      this.recentPopupHead += 1;
    }
    this.tracker.pruneExpiredWards(tMs);
  }

  private buildResult(
    playback: FightPlaybackView | null,
    tMs: number,
    baseA: Vec2,
    baseB: Vec2,
    halfX: number,
    halfY: number,
    reducedMotion: boolean,
  ): TimelineScanResult {
    const hpMaxA = Math.max(playback?.side_a.hp_max ?? 100, 1);
    const hpMaxB = Math.max(playback?.side_b.hp_max ?? 100, 1);
    const qiMaxA = Math.max(playback?.side_a.qi_max ?? 100, 1);
    const qiMaxB = Math.max(playback?.side_b.qi_max ?? 100, 1);

    let recentToA = 0;
    for (let i = this.sides.A.recentDamageHead; i < this.sides.A.recentDamage.length; i += 1) {
      recentToA += this.sides.A.recentDamage[i]!.dmg;
    }
    let recentToB = 0;
    for (let i = this.sides.B.recentDamageHead; i < this.sides.B.recentDamage.length; i += 1) {
      recentToB += this.sides.B.recentDamage[i]!.dmg;
    }

    let activeRow: LogRowDto | null = null;
    let activeRowIndex = -1;
    let recipeRow: LogRowDto | null = null;
    for (let i = this.recentActionHead; i < this.recentActionRows.length; i += 1) {
      const item = this.recentActionRows[i]!;
      if (!item.isComp || item.hasRecipe || activeRow === null) {
        activeRow = item.row;
        activeRowIndex = item.row.index;
      }
      if (item.hasRecipe) recipeRow = item.row;
    }

    const statuses: StatusAuraState[] = [];
    for (const side of ["A", "B"] as const) {
      for (const entry of this.sides[side].activeStatuses.values()) {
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

    const stA = this.tracker.getSide("A");
    const stB = this.tracker.getSide("B");
    const useLoggedBars = this.hadLoggedHp || (playback !== null && playback.log_rows.length > 0);
    const dur = Math.max(playback?.duration_ms ?? 1, 1);
    const sideAHp = useLoggedBars
      ? Math.min(1, Math.max(0, stA.hp / hpMaxA))
      : Math.min(1, Math.max(0, 1 + ((playback?.side_a.hp_end ?? hpMaxA) / hpMaxA - 1) * (tMs / dur)));
    const sideBHp = useLoggedBars
      ? Math.min(1, Math.max(0, stB.hp / hpMaxB))
      : Math.min(1, Math.max(0, 1 + ((playback?.side_b.hp_end ?? hpMaxB) / hpMaxB - 1) * (tMs / dur)));
    const sideAQi = useLoggedBars
      ? Math.min(1, Math.max(0, stA.qi / qiMaxA))
      : Math.min(1, Math.max(0, 1 + ((playback?.side_a.qi_end ?? qiMaxA) / qiMaxA - 1) * (tMs / dur)));
    const sideBQi = useLoggedBars
      ? Math.min(1, Math.max(0, stB.qi / qiMaxB))
      : Math.min(1, Math.max(0, 1 + ((playback?.side_b.qi_end ?? qiMaxB) / qiMaxB - 1) * (tMs / dur)));

    return {
      sideAHp, sideAQi, sideBHp, sideBQi, recentToA, recentToB,
      wardA: buildScannedSideWard(this.tracker, "A", this.sides.A, tMs, reducedMotion),
      wardB: buildScannedSideWard(this.tracker, "B", this.sides.B, tMs, reducedMotion),
      downA: this.sides.A.down, downB: this.sides.B.down, koRowMs: this.koRowMs,
      candidateFlashMs: this.candidateFlashMs.slice(),
      floatingNumbers: buildFloatingNumbers(this.recentPopupRows, this.recentPopupHead, tMs, baseA, baseB, halfX, halfY, reducedMotion),
      statuses, activeRow, activeRowIndex, recipeRow,
      companion: buildCompanionState(this.lastCompanionRow, tMs, baseA, baseB),
    };
  }
}
