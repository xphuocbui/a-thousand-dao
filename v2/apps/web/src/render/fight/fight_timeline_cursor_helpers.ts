/**
 * Pure row extraction and per-frame projection helpers for `FightTimelineCursor` (`T-155`),
 * keeping every production module strictly under the 600-LOC cap.
 */

import type { LogRowDto } from "@ttd/bridge-types";
import {
  CombatRowTracker,
  isCompanionHitRow,
  isCritRow,
  isRealKoRow,
  isRefusedDeathRow,
  postMitigationDamage,
} from "../../audio/combat_row_state.js";
import { wardCrackStrength } from "./fight_constants.js";
import { PORTRAIT_CARD_H, PORTRAIT_CARD_W, type Vec2 } from "./fighter_visual.js";
import {
  floatingAnchorFor,
  projectWorldToScreen01,
  resolveCompanionUrl,
  resolveStatusAuraUrl,
  type CompanionStrikeState,
  type FloatingDamageNumber,
} from "./persistent_layer.js";
import {
  computeRowFlashOnsets,
  hasExplicitRecipe,
  isActionRow,
  type RowFlashOnsets,
} from "./vfx_flash_admission.js";
import { lookupWardRecipeExact, type VfxRecipesBundle } from "./vfx_recipes_loader.js";
import type { ScannedSideWard } from "./vfx_timeline_scan.js";

const WARD_RIPPLE_MS = 480;
const WARD_SHATTER_MS = 560;

const BUFF_STATUS_AURA_URLS = new Set<string>([
  "/assets/vfx/status_auras/aura_empowered.webp",
  "/assets/vfx/status_auras/aura_regen_vitality.webp",
]);

export function isBuffStatusAura(name: string, textureUrl: string): boolean {
  if (BUFF_STATUS_AURA_URLS.has(textureUrl)) return true;
  const low = name.trim().toLowerCase();
  return low.includes("regen") || low.includes("empower") || low.includes("heal") || low.includes("buff");
}

export interface PreExtractedRow {
  readonly row: LogRowDto;
  readonly dmg: number;
  readonly onsets: RowFlashOnsets;
  readonly actorSide: "A" | "B";
  readonly targetSide: "A" | "B";
  readonly isComp: boolean;
  readonly isAction: boolean;
  readonly hasRecipe: boolean;
  readonly isDamage: boolean;
  readonly isPopup: boolean;
  readonly isKo: boolean;
  readonly isRefused: boolean;
  readonly isWardRaise: boolean;
  readonly isStatusWardKey: boolean;
  readonly statusAuraUrl: string;
}

export interface ActiveStatusEntry {
  readonly key: string;
  readonly tMs: number;
  readonly untilMs: number;
  readonly textureUrl: string;
}

export interface WardKeyEntry {
  readonly key: string;
  readonly tMs: number;
  readonly fromStatus: boolean;
}

export interface RecentDamageEntry {
  readonly tMs: number;
  readonly dmg: number;
}

export interface SideCursorState {
  down: boolean;
  lastAbsorbMs: number;
  lastAbsorbIdx: number;
  lastShatterMs: number;
  recentDamage: RecentDamageEntry[];
  recentDamageHead: number;
  wardKeyHistory: WardKeyEntry[];
  activeStatuses: Map<string, ActiveStatusEntry>;
}

export function createSideState(): SideCursorState {
  return {
    down: false,
    lastAbsorbMs: -9999,
    lastAbsorbIdx: 0,
    lastShatterMs: -9999,
    recentDamage: [],
    recentDamageHead: 0,
    wardKeyHistory: [],
    activeStatuses: new Map(),
  };
}

export function resetSideState(s: SideCursorState): void {
  s.down = false;
  s.lastAbsorbMs = -9999;
  s.lastAbsorbIdx = 0;
  s.lastShatterMs = -9999;
  s.recentDamage.length = 0;
  s.recentDamageHead = 0;
  s.wardKeyHistory.length = 0;
  s.activeStatuses.clear();
}

export function isMonotonicRows(rows: readonly LogRowDto[]): boolean {
  let prev = -Infinity;
  for (let i = 0; i < rows.length; i += 1) {
    const t = rows[i]!.t_ms;
    if (t < prev) return false;
    prev = t;
  }
  return true;
}

export function resolveWardKeyAt(history: readonly WardKeyEntry[], tMs: number): string | null {
  for (let i = history.length - 1; i >= 0; i -= 1) {
    const e = history[i]!;
    if (!e.fromStatus || tMs - e.tMs <= 5000) return e.key;
  }
  return null;
}

export function extractTimelineRows(
  rows: readonly LogRowDto[],
  recipes: VfxRecipesBundle | null,
  isTrib: boolean,
): PreExtractedRow[] {
  const out: PreExtractedRow[] = new Array(rows.length);
  for (let i = 0; i < rows.length; i += 1) {
    const row = rows[i]!;
    const dmg = postMitigationDamage(row);
    const onsets = computeRowFlashOnsets(recipes, row, isTrib);
    const actorSide: "A" | "B" = row.side === "B" ? "B" : "A";
    const targetSide: "A" | "B" =
      row.other === "A" || row.other === "B" ? row.other : actorSide === "A" ? "B" : "A";
    const isComp = isCompanionHitRow(row);
    const isAction = isActionRow(row);
    const hasRecipe = isAction && hasExplicitRecipe(recipes, row);
    const isDamage =
      row.kind === "hit" ||
      row.kind === "soul" ||
      row.kind === "tick" ||
      row.kind === "reflect" ||
      row.kind === "return";
    const isHitPopup =
      row.kind === "hit" || row.kind === "soul" || row.kind === "reflect" || row.kind === "return";
    const isKo = isRealKoRow(row);
    const isRefused = isRefusedDeathRow(row);
    const isWardRaise =
      row.kind === "tal_ward" ||
      (row.kind === "effect" &&
        row.name.toLowerCase().startsWith("ward_raise") &&
        (row.values.length < 5 || (row.values[4] ?? 0) >= 0.5));
    const amount = Math.round(dmg);
    const isPopup = (isHitPopup && amount > 0) || row.kind === "evade" || isKo || isRefused || isWardRaise;
    const isStatusWardKey =
      row.kind === "status" && row.name.length > 0 && lookupWardRecipeExact(recipes, row.name) !== null;
    const statusAuraUrl = row.kind === "status" && row.name.length > 0 ? resolveStatusAuraUrl(row.name) : "";
    out[i] = {
      row, dmg, onsets, actorSide, targetSide, isComp, isAction, hasRecipe,
      isDamage, isPopup, isKo, isRefused, isWardRaise, isStatusWardKey, statusAuraUrl,
    };
  }
  return out;
}

export function buildFloatingNumbers(
  recentPopupRows: readonly PreExtractedRow[],
  recentPopupHead: number,
  tMs: number,
  baseA: Vec2,
  baseB: Vec2,
  halfX: number,
  halfY: number,
  reducedMotion: boolean,
): FloatingDamageNumber[] {
  const floatingNumbers: FloatingDamageNumber[] = [];
  const popupStart = Math.max(recentPopupHead, recentPopupRows.length - 10);
  for (let i = popupStart; i < recentPopupRows.length; i += 1) {
    const item = recentPopupRows[i]!;
    const row = item.row;
    const age = tMs - row.t_ms;
    const isHit =
      row.kind === "hit" || row.kind === "soul" || row.kind === "reflect" || row.kind === "return";
    const isEvade = row.kind === "evade";
    const amount = Math.round(item.dmg);
    const numSide: "A" | "B" = isHit ? item.targetSide : item.actorSide;
    const base = numSide === "A" ? baseA : baseB;
    const driftY = (age / 1100) * (reducedMotion ? 0.22 : 0.82);
    const jitterX = item.isKo ? 0 : ((row.index % 5) - 2) * 0.32;
    const inwardOffset = numSide === "A" ? PORTRAIT_CARD_W * 0.56 : -PORTRAIT_CARD_W * 0.56;
    const anchorY = item.isKo
      ? PORTRAIT_CARD_H * 0.72
      : floatingAnchorFor(item.isRefused ? "ko" : "damage") === "head"
        ? PORTRAIT_CARD_H * 0.54
        : PORTRAIT_CARD_H * 0.44;
    const proj = projectWorldToScreen01(
      { x: base.x + inwardOffset + jitterX, y: base.y + anchorY + driftY },
      halfX,
      halfY,
    );
    const crit = isCritRow(row);
    const isLastStand = item.isRefused && row.name.trim().toLowerCase() === "window";
    floatingNumbers.push({
      id: row.index,
      side: numSide,
      text: item.isKo ? "KO!" : isLastStand ? "LAST STAND!" : item.isRefused ? "REFUSED!" : isEvade ? "EVADE" : item.isWardRaise ? "WARD" : crit ? `${amount}!` : `${amount}`,
      kind: item.isKo ? "ko" : item.isRefused ? "status" : isEvade ? "evade" : item.isWardRaise ? "ward" : crit ? "crit" : "damage",
      screenX01: proj.x01,
      screenY01: proj.y01,
      opacity: Math.max(0, 1 - Math.pow(age / 1100, 1.8)),
      scale: item.isKo ? 1.25 : item.isRefused ? 1.16 : crit ? 1.18 : 1.0,
    });
  }

  for (const side of ["A", "B"] as const) {
    const ko = floatingNumbers.find((n) => n.side === side && n.kind === "ko");
    if (ko === undefined) continue;
    const minGap = ko.screenY01 < 0.14 ? 0.16 : 0.14;
    for (let i = 0; i < floatingNumbers.length; i += 1) {
      const entry = floatingNumbers[i]!;
      if (entry.side !== side || entry.kind === "ko") continue;
      if (entry.screenY01 < ko.screenY01 + minGap) {
        floatingNumbers[i] = { ...entry, screenY01: Math.min(0.76, ko.screenY01 + minGap) };
      }
    }
  }
  return floatingNumbers;
}

export function buildCompanionState(
  lastCompanionRow: PreExtractedRow | null,
  tMs: number,
  baseA: Vec2,
  baseB: Vec2,
): CompanionStrikeState | null {
  if (lastCompanionRow === null) return null;
  const compAge = tMs - lastCompanionRow.row.t_ms;
  if (compAge < 0 || compAge > 750) return null;
  const bp = compAge / 750;
  const from = lastCompanionRow.actorSide === "A" ? baseA : baseB;
  const to = lastCompanionRow.actorSide === "A" ? baseB : baseA;
  return {
    side: lastCompanionRow.actorSide,
    companionKey: lastCompanionRow.row.name,
    textureUrl: resolveCompanionUrl(lastCompanionRow.row.name),
    progress: bp,
    x: from.x + (to.x - from.x) * bp,
    y: from.y + Math.sin(bp * Math.PI) * 1.15,
  };
}

export function buildScannedSideWard(
  tracker: CombatRowTracker,
  side: "A" | "B",
  s: SideCursorState,
  tMs: number,
  reducedMotion: boolean,
): ScannedSideWard {
  const tr = tracker.getSide(side);
  const activeNow = tr.wardLeft > 1e-6;
  const ratio = tr.wardCap > 1e-6 ? Math.min(1, Math.max(0, tr.wardLeft / tr.wardCap)) : 0;
  const shatterAge = tMs - s.lastShatterMs;
  const shattering = shatterAge >= 0 && shatterAge <= WARD_SHATTER_MS;
  const absorbAge = tMs - s.lastAbsorbMs;
  const rippling = absorbAge >= 0 && absorbAge <= WARD_RIPPLE_MS;
  const hitU = side === "A" ? 0.72 : 0.28;
  const hitV = 0.34 + ((s.lastAbsorbIdx % 3) * 0.16);
  const key = resolveWardKeyAt(s.wardKeyHistory, tMs);
  return {
    active: activeNow || shattering,
    ratio,
    key: key ?? (tr.wardId.length > 0 ? tr.wardId : null),
    crackLevel: shattering ? 1 : tr.wardCap > 1e-6 && activeNow ? wardCrackStrength(ratio) : 0,
    absorbPulse: !reducedMotion && rippling ? Math.max(0, 1 - absorbAge / WARD_RIPPLE_MS) : 0,
    absorbStartMs: rippling ? s.lastAbsorbMs : null,
    shatterProgress: shattering ? Math.min(1, shatterAge / WARD_SHATTER_MS) : 0,
    shatterStartMs: shattering ? s.lastShatterMs : null,
    hitUv: [hitU, hitV],
    rippleProgress: rippling ? Math.min(1, absorbAge / WARD_RIPPLE_MS) : 1,
    rippleStrength: !reducedMotion && rippling ? 1.05 * Math.max(0, 1 - absorbAge / WARD_RIPPLE_MS) : 0,
  };
}
