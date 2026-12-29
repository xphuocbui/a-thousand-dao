/**
 * Separate `revision`, `locale` and `navigation` notification channels for window panels, so a pending
 * navigation or a catalog load never re-renders (or refetches) panels that only read simulation views.
 */

import { useSyncExternalStore } from "react";
import {
  INITIAL_REVISIONS, advanceRevisions, revisionKeyFor,
  type RevisionBump, type RevisionScope, type RevisionVector,
} from "../../client/use_view_revisions.js";

export interface StoreChannel {
  readonly subscribe: (listener: () => void) => () => void;
  readonly emit: () => void;
}

export function createStoreChannel(): StoreChannel {
  const listeners = new Set<() => void>();
  return {
    subscribe: (listener) => {
      listeners.add(listener);
      return () => { listeners.delete(listener); };
    },
    emit: () => { for (const listener of [...listeners]) listener(); },
  };
}

export const revisionChannel = createStoreChannel();
export const localeChannel = createStoreChannel();
export const navigationChannel = createStoreChannel();

/** Simulation revision and world identity as seen by panels; unchanged by frontend/settings edits. */
export interface WindowRuntimeEpoch {
  readonly revision: number;
  readonly worldResetEpoch: number;
}

let revisions: RevisionVector = INITIAL_REVISIONS;
let epochSnapshot: WindowRuntimeEpoch = { revision: 0, worldResetEpoch: 0 };

/** Advances the panel revisions for `scope`; `newWorld` also advances `worldResetEpoch`. */
export function bumpWindowRevisions(scope: RevisionBump, newWorld = false): void {
  revisions = advanceRevisions(revisions, scope);
  const worldResetEpoch = epochSnapshot.worldResetEpoch + (newWorld ? 1 : 0);
  if (epochSnapshot.revision !== revisions.sim || epochSnapshot.worldResetEpoch !== worldResetEpoch) {
    epochSnapshot = { revision: revisions.sim, worldResetEpoch };
  }
  revisionChannel.emit();
}

/** Cache-key fragment of the world epoch plus the revisions a view depends on. */
export function windowRevisionKey(deps: readonly RevisionScope[]): string {
  return `w${epochSnapshot.worldResetEpoch}.${revisionKeyFor(revisions, deps)}`;
}

/** Returns the live `(revision, worldResetEpoch)` snapshot outside React (`IC-W14-M4-INT-05`). */
export function getWindowRuntimeEpoch(): WindowRuntimeEpoch {
  return epochSnapshot;
}

/**
 * External-store hook exposing `(revision, worldResetEpoch)` inside both `<SimSessionProvider>`
 * and standalone E2E roots so paginated panels reliably invalidate across world resets (`IC-W14-M4-INT-05`).
 */
export function useWindowRuntimeEpoch(): WindowRuntimeEpoch {
  return useSyncExternalStore(revisionChannel.subscribe, getWindowRuntimeEpoch, getWindowRuntimeEpoch);
}
