/**
 * Session-scoped reactive store backing God Mode v1 parity features whose
 * backend DTOs are pending Rust sync:
 * - Paginated intervention log & downstream ripple matching (`Ripples` tab)
 * - Prior hosts history (`Incarnate` tab)
 * - Multi-slot Divine Checkpoints (1..3) & cooldown countdown (`divine_checkpoint_min_interval_sec: 120`)
 * - Pick-on-Map targeting mode bridge (`npc`, `place`, `province`, `tile_drop`, `sect`)
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import { useSyncExternalStore } from "react";

export type GodMapPickMode = "npc" | "place" | "province" | "tile_drop" | "sect";

export interface GodMapPickRequest {
  readonly mode: GodMapPickMode;
  readonly field: string;
  readonly kind?: GodMapPickMode;
  readonly opId?: string;
}

export interface GodMapPickResult {
  readonly mode: GodMapPickMode;
  readonly entityId: string;
  readonly label?: string;
  readonly req?: GodMapPickRequest | null;
}

export interface GodInterventionLogEntry {
  readonly id: string;
  readonly year: number;
  readonly season: number;
  readonly op: string;
  readonly category: "sculpt" | "weave" | "world" | "forge" | "seeds";
  readonly opLabel: string;
  readonly summary: string;
  readonly targetId?: string;
  readonly secondaryId?: string;
  readonly placeId?: string;
  readonly sectId?: string;
  readonly icon: string;
}

export interface GodPriorHostEntry {
  readonly personId: string;
  readonly name: string;
  readonly realmIndex: number;
  readonly detachedYear: number;
}

export interface GodCheckpointSlot {
  readonly slotIndex: 1 | 2 | 3;
  readonly year: number | null;
  readonly decree: string | null;
  readonly savedAtMs: number;
}

export interface GodSessionSnapshot {
  readonly interventions: readonly GodInterventionLogEntry[];
  readonly priorHosts: readonly GodPriorHostEntry[];
  readonly checkpoints: readonly GodCheckpointSlot[];
  readonly activeMapPick: GodMapPickRequest | null;
  readonly createdCultivatorCount: number;
  readonly droppedRelicCount: number;
}

export const DIVINE_CHECKPOINT_COOLDOWN_SEC = 120;
export const MAX_GOD_CREATED_CULTIVATORS = 32;
export const MAX_UNOWNED_MAP_RELICS = 64;
export const GOD_MAP_PICK_EVENT = "ttd:god-map-pick-mode";
export const GOD_MAP_PICK_RESULT_EVENT = "ttd:god-map-pick-result";

let state: GodSessionSnapshot = {
  interventions: [],
  priorHosts: [],
  checkpoints: [],
  activeMapPick: null,
  createdCultivatorCount: 0,
  droppedRelicCount: 0,
};

let seq = 1;
const listeners = new Set<() => void>();

function emit(): void {
  for (const fn of listeners) fn();
}

export function subscribeGodSession(fn: () => void): () => void {
  listeners.add(fn);
  return () => {
    listeners.delete(fn);
  };
}

export function getGodSessionSnapshot(): GodSessionSnapshot {
  return state;
}

export function useGodSessionSnapshot(): GodSessionSnapshot {
  return useSyncExternalStore(subscribeGodSession, getGodSessionSnapshot, getGodSessionSnapshot);
}

/** Records a newly executed God Mode decree into the session intervention log & rotating checkpoint ring. */
export function recordGodIntervention(entry: Omit<GodInterventionLogEntry, "id">): void {
  const full: GodInterventionLogEntry = { ...entry, id: `decree-${seq++}` };
  const nextInterventions = [full, ...state.interventions].slice(0, 128);
  const slotNum = (((state.checkpoints.length) % 3) + 1) as 1 | 2 | 3;
  const nextSlot: GodCheckpointSlot = {
    slotIndex: slotNum,
    year: entry.year,
    decree: entry.opLabel,
    savedAtMs: Date.now(),
  };
  const nextCheckpoints = [nextSlot, ...state.checkpoints.filter((c) => c.slotIndex !== slotNum)]
    .sort((a, b) => a.slotIndex - b.slotIndex)
    .slice(0, 3);
  state = {
    ...state,
    interventions: nextInterventions,
    checkpoints: nextCheckpoints,
    createdCultivatorCount: state.createdCultivatorCount + (entry.op === "create_cultivator" ? 1 : 0),
    droppedRelicCount: state.droppedRelicCount + (entry.op === "drop_relic_lure" ? 1 : 0),
  };
  emit();
}

/** Records a previously embodied mortal host when detaching or switching vessels. */
export function recordPriorHost(entry: GodPriorHostEntry): void {
  const cleanId = entry.personId.trim();
  if (cleanId.length === 0) return;
  const filtered = state.priorHosts.filter((h) => h.personId !== cleanId);
  state = {
    ...state,
    priorHosts: [{ ...entry, personId: cleanId }, ...filtered].slice(0, 16),
  };
  emit();
}

/** Activates or cancels Pick-on-Map mode and notifies the campaign map shell. */
export function setGodMapPickMode(req: GodMapPickRequest | null): void {
  state = { ...state, activeMapPick: req };
  emit();
  if (typeof window !== "undefined") {
    window.dispatchEvent(new CustomEvent(GOD_MAP_PICK_EVENT, { detail: req }));
  }
}

/** Emits a resolved map-pick selection back to `GodModeDrawer`. */
export function emitGodMapPickResult(result: GodMapPickResult): void {
  const req = state.activeMapPick;
  state = { ...state, activeMapPick: null };
  emit();
  if (typeof window !== "undefined") {
    window.dispatchEvent(
      new CustomEvent<GodMapPickResult>(GOD_MAP_PICK_RESULT_EVENT, {
        detail: { ...result, req: result.req !== undefined ? result.req : req },
      }),
    );
  }
}

/** Computes remaining Divine Checkpoint cooldown seconds (`0` when ready). */
export function computeCheckpointCooldownSec(nowMs = Date.now()): number {
  const newest = state.checkpoints.reduce<number>((max, c) => Math.max(max, c.savedAtMs), 0);
  if (newest <= 0) return 0;
  const elapsedSec = (nowMs - newest) / 1000;
  return Math.max(0, Math.ceil(DIVINE_CHECKPOINT_COOLDOWN_SEC - elapsedSec));
}

/** Resets session store (used on world reset or in unit tests). */
export function resetGodSessionStore(): void {
  state = {
    interventions: [],
    priorHosts: [],
    checkpoints: [],
    activeMapPick: null,
    createdCultivatorCount: 0,
    droppedRelicCount: 0,
  };
  seq = 1;
  emit();
}
