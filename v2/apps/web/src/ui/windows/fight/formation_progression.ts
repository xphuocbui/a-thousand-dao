/**
 * Formation Diagram strength, level and Raise-Level preview maths (`design/gdd/formations.md` F1-F3, rule 7).
 *
 * The host sends the effective level as `active_diagram_level`. Only for views without it is the level read back
 * from other evidence: which slots are `open`, which feeds run, and the exact fuel cost. The numbers
 * mirror `sim-session` `diagram_strength` / `diagram_fuel_cost` / `diagram_raise_cost` and come from
 * `crafting_diagrams.json` + `events_budgets.json`; nothing here decides an outcome.
 */

import type { DiagramSlotDto, FormationBoardView } from "@ttd/bridge-types";
import type { DiagramVisualCatalogEntry, RawDiagramLinkSpec, RawDiagramNodeSpec } from "./formation_figures.js";

export interface FormationProgressionConfig {
  readonly gradeMult: readonly number[];
  readonly levelGrowth: number;
  readonly sMin: number;
  readonly sMax: number;
  readonly fuelFrac: readonly number[];
  readonly fuelGrowth: number;
  readonly costLt: readonly number[];
  readonly costGrowth: number;
  /** `linh_thach_max` per realm index (`0..4`). */
  readonly realmBudgets: readonly number[];
}

/** Level range the live board is consistent with; `min === max` when the evidence settles it. */
export interface FormationLevelRange {
  readonly min: number;
  readonly max: number;
  readonly maxLevel: number;
}

const REALM_KEYS = ["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"] as const;

type JsonRecord = Readonly<Record<string, unknown>>;

function asRecord(raw: unknown): JsonRecord {
  return typeof raw === "object" && raw !== null && !Array.isArray(raw) ? (raw as JsonRecord) : {};
}

function asNumbers(raw: unknown): readonly number[] {
  return Array.isArray(raw) ? raw.filter((v): v is number => typeof v === "number" && Number.isFinite(v)) : [];
}

/** Parses the F1-F3 tables; returns `null` when any table is missing so no value is ever made up. */
export function parseFormationProgressionConfig(diagramsJson: unknown, budgetsJson: unknown): FormationProgressionConfig | null {
  const root = asRecord(diagramsJson);
  const strength = asRecord(root["strength"]);
  const fuel = asRecord(root["fuel"]);
  const perRealm = asRecord(asRecord(budgetsJson)["per_realm"]);
  const cfg: FormationProgressionConfig = {
    gradeMult: asNumbers(strength["grade_mult"]),
    levelGrowth: Number(strength["level_growth"]),
    sMin: Number(strength["s_min"]),
    sMax: Number(strength["s_max"]),
    fuelFrac: asNumbers(fuel["fuel_frac"]),
    fuelGrowth: Number(fuel["fuel_growth"]),
    costLt: asNumbers(root["cost_lt"]),
    costGrowth: Number(root["cost_growth"]),
    realmBudgets: REALM_KEYS.map((key) => Number(asRecord(perRealm[key])["linh_thach_max"])),
  };
  const scalars = [cfg.levelGrowth, cfg.sMin, cfg.sMax, cfg.fuelGrowth, cfg.costGrowth, ...cfg.realmBudgets];
  const complete =
    cfg.gradeMult.length > 0 && cfg.fuelFrac.length > 0 && cfg.costLt.length > 0 && scalars.every(Number.isFinite);
  return complete ? cfg : null;
}

let progressionPromise: Promise<FormationProgressionConfig | null> | null = null;

async function fetchJson(url: string): Promise<unknown> {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
  return res.json();
}

/** Loads the F1-F3 tables once; a failed load resolves to `null` and is retried on the next call. */
export function loadFormationProgressionConfig(): Promise<FormationProgressionConfig | null> {
  progressionPromise ??= Promise.all([
    fetchJson("/assets/data/crafting_diagrams.json"),
    fetchJson("/assets/data/events_budgets.json"),
  ])
    .then(([diagrams, budgets]) => parseFormationProgressionConfig(diagrams, budgets))
    .catch((err: unknown) => {
      console.warn("[formation] progression tables failed to load", err);
      progressionPromise = null;
      return null;
    });
  return progressionPromise;
}

function atGrade(table: readonly number[], grade: number): number {
  return table[Math.min(Math.max(0, Math.trunc(grade)), table.length - 1)] ?? 0;
}

/** Formula F1: `S = grade_mult * level_growth^(L-1) * (1 + formation_power_pct / 100)`, clamped to `s_min..s_max`. */
export function computeDiagramStrength(cfg: FormationProgressionConfig, grade: number, level: number, powerPct: number): number {
  const safeLevel = Number.isFinite(level) ? Math.max(1, level) : 1;
  const safePower = Number.isFinite(powerPct) ? powerPct : 0;
  const raw = atGrade(cfg.gradeMult, grade) * cfg.levelGrowth ** (safeLevel - 1) * (1 + safePower / 100);
  return Math.min(cfg.sMax, Math.max(cfg.sMin, raw));
}

/** Formula F2: spirit stones one laying burns with `openNodes` nodes open. */
export function computeDiagramFuel(
  cfg: FormationProgressionConfig, grade: number, level: number, openNodes: number, realmIndex: number,
): number {
  const budget = atGrade(cfg.realmBudgets, realmIndex);
  const raw = openNodes * atGrade(cfg.fuelFrac, grade) * cfg.fuelGrowth ** Math.max(0, level - 1) * budget;
  return Math.max(0, Math.ceil(raw - 1e-6));
}

/** Formula F3: spirit stones to reach `targetLevel` from the level below it. */
export function computeDiagramRaiseCost(cfg: FormationProgressionConfig, grade: number, targetLevel: number): number {
  return Math.round(atGrade(cfg.costLt, grade) * cfg.costGrowth ** Math.max(0, targetLevel - 2));
}

/** True when a catalog node or link is open at `level`. */
export function isOpenAtLevel(entry: Pick<RawDiagramNodeSpec | RawDiagramLinkSpec, "unlock">, level: number): boolean {
  return (entry.unlock ?? 1) <= level;
}

function feedKeysAtLevel(entry: DiagramVisualCatalogEntry, level: number): string {
  const keys = new Set<string>();
  for (const lk of entry.links) {
    if (lk.kind === "feed" && isOpenAtLevel(lk, level)) keys.add(`${(lk.from ?? 0) - 1}-${(lk.to ?? 0) - 1}`);
  }
  return [...keys].sort().join("|");
}

/**
 * The host's `active_diagram_level`, held to the diagram's own maximum. Without it, narrows the level from live slot
 * locks, live feeds and the live fuel cost; `null` when nothing fits.
 */
export function resolveFormationLevel(
  view: Pick<FormationBoardView, "slots" | "stone_fuel_cost" | "active_diagram_level">,
  entry: DiagramVisualCatalogEntry,
  cfg: FormationProgressionConfig | null,
  realmIndex: number | null,
): FormationLevelRange | null {
  const maxLevel = Math.max(1, entry.max_level ?? 1);
  const hostLevel = view.active_diagram_level;
  if (typeof hostLevel === "number" && Number.isFinite(hostLevel) && hostLevel >= 1) {
    const level = Math.min(maxLevel, Math.trunc(hostLevel));
    return { min: level, max: level, maxLevel };
  }
  const liveFeeds = [...new Set(view.slots.flatMap((s) => s.feeds_to.map((to) => `${s.slot_index}-${to}`)))].sort().join("|");
  const fits: number[] = [];
  for (let level = 1; level <= maxLevel; level += 1) {
    const slotsFit = view.slots.every(
      (s) => typeof s.open !== "boolean" || s.open === ((s.unlock_level ?? entry.nodes[s.slot_index]?.unlock ?? 1) <= level),
    );
    if (slotsFit && feedKeysAtLevel(entry, level) === liveFeeds) fits.push(level);
  }
  if (cfg !== null && realmIndex !== null && fits.length > 1) {
    const byFuel = fits.filter((level) => {
      const open = entry.nodes.filter((nd) => isOpenAtLevel(nd, level)).length;
      return computeDiagramFuel(cfg, entry.grade, level, open, realmIndex) === view.stone_fuel_cost;
    });
    if (byFuel.length > 0) fits.splice(0, fits.length, ...byFuel);
  }
  const min = fits[0];
  const max = fits[fits.length - 1];
  return min === undefined || max === undefined ? null : { min, max, maxLevel };
}

/** Live lock state of one slot: the host's `open` wins; the catalog index rule only covers views without it. */
export function isSlotLocked(slot: DiagramSlotDto, diagramKnown: boolean, slotCount: number): boolean {
  if (!diagramKnown) return true;
  return typeof slot.open === "boolean" ? !slot.open : slot.slot_index >= slotCount;
}

export interface FormationRaisePreview {
  /** `raise` shows a next level, `maxed` has none left, `unknown` cannot settle the current level. */
  readonly state: "raise" | "maxed" | "unknown";
  readonly level: FormationLevelRange | null;
  readonly nextLevel: number;
  readonly costLt: number;
  readonly strengthNow: number;
  readonly strengthNext: number;
  readonly fuelNow: number;
  readonly fuelNext: number | null;
  readonly openNow: number;
  readonly openNext: number;
  readonly totalSlots: number;
  /** Zero-based slots the next level opens. */
  readonly newSlots: readonly number[];
  readonly newLinks: number;
}

/** Builds what one Raise changes: strength, stone cost, fuel, and the slots and links that open. */
export function buildRaisePreview(
  view: FormationBoardView, entry: DiagramVisualCatalogEntry, cfg: FormationProgressionConfig, realmIndex: number | null,
): FormationRaisePreview {
  const level = resolveFormationLevel(view, entry, cfg, realmIndex);
  const cur = level?.min ?? 1;
  const next = cur + 1;
  const powerPct = view.formation_power_pct ?? 0;
  const openAt = (lv: number): number => entry.nodes.filter((nd) => isOpenAtLevel(nd, lv)).length;
  const opensNext = (part: { readonly unlock?: number }): boolean => !isOpenAtLevel(part, cur) && isOpenAtLevel(part, next);
  return {
    state: level === null || (level.min !== level.max) ? "unknown" : cur >= level.maxLevel ? "maxed" : "raise",
    level,
    nextLevel: next,
    costLt: computeDiagramRaiseCost(cfg, entry.grade, next),
    strengthNow: computeDiagramStrength(cfg, entry.grade, cur, powerPct),
    strengthNext: computeDiagramStrength(cfg, entry.grade, next, powerPct),
    fuelNow: view.stone_fuel_cost,
    fuelNext: realmIndex === null ? null : computeDiagramFuel(cfg, entry.grade, next, openAt(next), realmIndex),
    openNow: openAt(cur),
    openNext: openAt(next),
    totalSlots: entry.nodes.length,
    newSlots: entry.nodes.flatMap((nd, idx) => (opensNext(nd) ? [idx] : [])),
    newLinks: entry.links.filter(opensNext).length,
  };
}
