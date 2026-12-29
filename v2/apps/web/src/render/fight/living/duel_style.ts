/**
 * Whole-duel fighter style policy (`fighter-look-decision.md`, `RC-098`): one look on screen at a time.
 * Both sides get living figures in the same style, or both keep framed portrait cards.
 */

import type { FighterLook } from "../fighter_visual.js";
import type { FighterRegistry, FighterStyleName, NormalizedBossEntry, NormalizedFighterEntry } from "./fighter_registry.js";
import { resolveBossKeyForLook, resolveLivingEntryForLook } from "./living_stage_helpers.js";

export type DuelStyle = FighterStyleName | "portrait";

export type DuelFigure =
  | { readonly kind: "boss"; readonly entry: NormalizedBossEntry }
  | { readonly kind: "living"; readonly entry: NormalizedFighterEntry };

export interface DuelStyleResolution {
  readonly style: DuelStyle;
  readonly figures: Readonly<Record<"A" | "B", DuelFigure | null>>;
}

const PORTRAIT_DUEL: DuelStyleResolution = { style: "portrait", figures: { A: null, B: null } };

function resolveFigure(reg: FighterRegistry, look: FighterLook, style: FighterStyleName, side: "A" | "B"): DuelFigure | null {
  const bossKey = resolveBossKeyForLook(reg, look);
  const boss = bossKey !== null ? reg.getBossEntry(bossKey) : null;
  // Boss art exists in the painted style only.
  if (boss !== null) return style === "painted" ? { kind: "boss", entry: boss } : null;
  const entry = resolveLivingEntryForLook(reg, look, style, side);
  return entry !== null ? { kind: "living", entry } : null;
}

/** Picks the first style both sides have art for: the requested one, then painted, then portrait cards. */
export function resolveDuelStyle(
  reg: FighterRegistry | null,
  lookA: FighterLook,
  lookB: FighterLook,
  requested: FighterStyleName,
): DuelStyleResolution {
  if (reg === null || !reg.isLoaded()) return PORTRAIT_DUEL;
  for (const style of requested === "painted" ? (["painted"] as const) : ([requested, "painted"] as const)) {
    const A = resolveFigure(reg, lookA, style, "A");
    const B = A !== null ? resolveFigure(reg, lookB, style, "B") : null;
    if (A !== null && B !== null) return { style, figures: { A, B } };
  }
  return PORTRAIT_DUEL;
}
