/** Holds one coalesced pending mutation and lets every merged caller await the command that finally carries it. */

interface Waiter {
  readonly resolve: () => void;
  readonly reject: (err: unknown) => void;
}

export interface TakenMutation<T> {
  readonly entry: T;
  /** Settles every merged caller with the outcome of the command that sends `entry`. */
  readonly settleWith: (run: Promise<void>) => void;
}

/** Single pending slot: `merge` while the queue is busy, `take` when it can be sent. */
export class CoalescedMutation<T> {
  private entry: T | null = null;
  private waiters: Waiter[] = [];

  /** Folds an update into the pending entry; the promise settles once the merged entry was really sent. */
  merge(update: (current: T | null) => T): Promise<void> {
    this.entry = update(this.entry);
    return new Promise<void>((resolve, reject) => { this.waiters.push({ resolve, reject }); });
  }

  /** Removes the pending entry; the taker must pass its command promise to `settleWith`. */
  take(): TakenMutation<T> | null {
    if (this.entry === null) return null;
    const entry = this.entry;
    const waiters = this.waiters;
    this.entry = null;
    this.waiters = [];
    return {
      entry,
      settleWith: (run) => {
        run.then(
          () => { for (const w of waiters) w.resolve(); },
          (err: unknown) => { for (const w of waiters) w.reject(err); },
        );
      },
    };
  }

  /** Forgets the pending entry (world replaced, unmount) and releases its callers. */
  drop(): void {
    this.entry = null;
    for (const w of this.waiters.splice(0)) w.resolve();
  }
}
