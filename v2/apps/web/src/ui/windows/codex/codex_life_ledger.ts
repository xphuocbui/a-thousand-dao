/**
 * "New This Life" tracking for the Codex (`T-087`).
 *
 * The host counts `session.k_new_this_life` but `CodexStateView` carries neither that counter nor a per-entry
 * flag, so this ledger watches the real server states instead: an account-book entry that turns `known` while
 * the same life is being played is new this life. It applies the host's own writing gate
 * (`can_write_codex`, mirrored by `eligibility.can_earn_normal`) and `ACCOUNT_CODEX_BOOKS`. What was already
 * known when the Codex was first read in this life is never claimed as new.
 */

import type { CodexEntryDto } from "@ttd/bridge-types";

/** Mirrors `ACCOUNT_CODEX_BOOKS` (`sim-session/src/codex_discovery.rs`). */
const ACCOUNT_CODEX_BOOKS: ReadonlySet<string> = new Set([
  "recipes", "variants", "secrets", "cast", "history", "techniques", "items", "beasts", "herbs",
]);

const NONE: ReadonlySet<string> = new Set<string>();
const KNOWN_STATES: ReadonlySet<string> = new Set(["known", "discovered", "unlocked"]);

/** True when a Codex entry is mastered/recorded (`known`, `discovered`, or `unlocked`, case-insensitive). */
export function isKnownCodexEntry(entry: Pick<CodexEntryDto, "state">): boolean {
  return KNOWN_STATES.has(entry.state.trim().toLowerCase());
}

function sameSet(a: ReadonlySet<string>, b: ReadonlySet<string>): boolean {
  if (a.size !== b.size) return false;
  for (const id of a) {
    if (!b.has(id)) return false;
  }
  return true;
}

export interface CodexLifeObservation {
  /** World and character being played; `null` when nobody is (title screen, detached observer). */
  readonly lifeKey: string | null;
  readonly entries: readonly Pick<CodexEntryDto, "entry_id" | "book" | "state">[];
  /** `eligibility.can_earn_normal`: only such a life writes to the account Codex. */
  readonly recordsCodex: boolean;
}

/** Remembers, for the current life only, which entries became `known` after the first Codex read. */
export class CodexLifeLedger {
  private lifeKey: string | null = null;
  private known: ReadonlySet<string> = NONE;
  private fresh: ReadonlySet<string> = NONE;

  /** Pure read of already-observed fresh entries for `lifeKey` (never mutates the ledger). */
  peek(lifeKey: string | null): ReadonlySet<string> {
    return lifeKey !== null && lifeKey === this.lifeKey ? this.fresh : NONE;
  }

  /** Feeds one server snapshot; the same snapshot may be fed twice without changing the answer. */
  observe({ lifeKey, entries, recordsCodex }: CodexLifeObservation): ReadonlySet<string> {
    if (lifeKey === null) return NONE;
    const known = new Set<string>();
    const fresh = new Set<string>();
    const sameLife = lifeKey === this.lifeKey;
    for (const entry of entries) {
      if (!isKnownCodexEntry(entry)) continue;
      known.add(entry.entry_id);
      if (!sameLife || !ACCOUNT_CODEX_BOOKS.has(entry.book.trim().toLowerCase())) continue;
      if (this.fresh.has(entry.entry_id) || (recordsCodex && !this.known.has(entry.entry_id))) fresh.add(entry.entry_id);
    }
    this.lifeKey = lifeKey;
    this.known = known;
    const nextFresh = fresh.size === 0 ? NONE : sameSet(this.fresh, fresh) ? this.fresh : fresh;
    this.fresh = nextFresh;
    return nextFresh;
  }
}

/** Outlives the Codex window, which unmounts between visits. */
export const codexLifeLedger = new CodexLifeLedger();
