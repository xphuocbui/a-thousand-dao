/**
 * Shared types, context, and pure selector helpers extracted from `use_world_session.ts`
 * so `use_world_session.ts` stays comfortably under 600 LOC.
 */

import { createContext, useContext } from "react";
import type {
  Command,
  FrontendBlock,
  Locale,
  TravelerScope,
  WorldSummaryView,
  WireReply,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../../client/port_protocol.js";
import type { RevisionBump } from "../../client/use_view_revisions.js";
import type { QueryErrorSource } from "../components/QueryErrorNotice.js";

/** Tri-state result for `advanceSeason()` so transient `"busy"` collisions never stop auto-advance. */
export type AdvanceSeasonResult = "ok" | "busy" | "stopped";

/** Options for advancing a season via player Focus verb or explicit observer step. */
export interface AdvanceSeasonOptions {
  readonly observerOnly?: boolean;
  readonly focusVerb?: string;
  readonly targetId?: string | null;
}

/** Active overlay entry managed by `useWorldSession` and rendered by `ShellWindowHosts`. */
export interface ActiveOverlayEntry {
  readonly id: string;
  readonly subject: string;
  readonly payload: unknown;
}

/** React context surface exposing the single shared `PortGameClient` and overlay controls. */
export interface SimSessionContextValue {
  readonly client: PortGameClient | null;
  /** Simulation revision: unchanged by frontend or settings edits. */
  readonly revision: number;
  /** Invalidates the views reading `scope` (default: all of them). */
  readonly bumpRevision: (scope?: RevisionBump) => void;
  readonly observerModeActive: boolean;
  readonly setObserverModeActive: (active: boolean) => void;
  readonly postCommand: (command: Command, locale?: Locale) => Promise<WireReply>;
  readonly openOverlay: (id: string, subject?: string, payload?: unknown) => void;
  readonly closeOverlay: (id?: string) => void;
  readonly activeOverlays: readonly ActiveOverlayEntry[];
  /** Failed shell view (summary, map, player, settings, ledger) with its Retry. */
  readonly viewError?: QueryErrorSource | null;
}

const DEFAULT_CONTEXT_VALUE: SimSessionContextValue = {
  client: null,
  revision: 0,
  bumpRevision: () => {},
  observerModeActive: false,
  setObserverModeActive: () => {},
  postCommand: () => Promise.reject(new Error("SimSessionContext not mounted")),
  openOverlay: () => {},
  closeOverlay: () => {},
  activeOverlays: [],
};

/** React context providing the single app-wide `SimHost` client and overlay APIs. */
export const SimSessionContext = createContext<SimSessionContextValue>(DEFAULT_CONTEXT_VALUE);

/** Reads the single shared `SimHost` session context. */
export function useSimSession(): SimSessionContextValue {
  return useContext(SimSessionContext);
}

/** Selects the `.observer` traveler filter slot in non-detached observer mode or when no player exists (RC508-P1-03). */
export function usesObserverTravelerSlot(
  summary: WorldSummaryView | null | undefined,
  observerModeActive: boolean,
): boolean {
  if (observerModeActive || Boolean(summary?.observer_mode)) {
    return true;
  }
  const pid = summary?.player_id;
  return pid === null || pid === undefined || pid.length === 0;
}

/** Reads the active traveler scope for the current mortal vs observer mode. */
export function selectActiveTravelerScope(
  summary: WorldSummaryView | null | undefined,
  observerModeActive: boolean,
): TravelerScope {
  if (summary === null || summary === undefined) {
    return "off";
  }
  return usesObserverTravelerSlot(summary, observerModeActive)
    ? summary.frontend.map_traveler_filter.observer
    : summary.frontend.map_traveler_filter.mortal;
}

/** Builds an updated `FrontendBlock` writing `nextScope` into the active mortal vs observer slot. */
export function withUpdatedTravelerScope(
  summary: WorldSummaryView,
  observerModeActive: boolean,
  nextScope: TravelerScope,
): FrontendBlock {
  const isObs = usesObserverTravelerSlot(summary, observerModeActive);
  return {
    ...summary.frontend,
    map_traveler_filter: isObs
      ? { ...summary.frontend.map_traveler_filter, observer: nextScope }
      : { ...summary.frontend.map_traveler_filter, mortal: nextScope },
  };
}
