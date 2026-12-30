/**
 * Fight-time queue for combat cues that belong to a later visual impact beat.
 *
 * Cues are keyed on absolute fight milliseconds and fire only when the playback clock is advanced past
 * them, so pausing holds them, 2x/auto-pace moves them with the picture, and a seek can drop them all.
 */

interface DelayedCue {
  readonly dueMs: number;
  readonly fire: () => void;
}

export class DelayedCueQueue {
  private pending: DelayedCue[] = [];

  /** Queues `fire` for fight time `dueMs`. A non-finite time plays on the next advance instead of never. */
  schedule(dueMs: number, fire: () => void): void {
    this.pending.push({ dueMs: Number.isFinite(dueMs) ? dueMs : 0, fire });
  }

  /** Fires every cue due at or before fight time `tMs`, earliest first (insertion order on ties). */
  advanceTo(tMs: number): void {
    if (!Number.isFinite(tMs) || this.pending.length === 0) return;
    const due = this.pending.filter((c) => c.dueMs <= tMs);
    if (due.length === 0) return;
    this.pending = this.pending.filter((c) => c.dueMs > tMs);
    for (const cue of due.sort((a, b) => a.dueMs - b.dueMs)) cue.fire();
  }

  clear(): void { this.pending = []; }
  count(): number { return this.pending.length; }
}
