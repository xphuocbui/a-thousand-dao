/**
 * Pause-aware one-shot countdown timer helper for `MusicDirector`.
 * Preserves remaining delay across `setPaused(true)` / `setPaused(false)` so pausing
 * during a silence gap or stinger never leaves music permanently silent (v1 parity).
 */

/** Monotonic millisecond clock immune to NTP/DST wall-clock jumps (RC07-P2-14). */
function monotonicNowMs(): number {
  return typeof performance !== "undefined" ? performance.now() : Date.now();
}

export class PauseableTimeout {
  private readonly useTimers: boolean;
  private handle: ReturnType<typeof setTimeout> | null = null;
  private callback: (() => void) | null = null;
  private armedAtMs = 0;
  private remainingMs = 0;
  private active = false;

  constructor(useTimers: boolean) {
    this.useTimers = useTimers;
  }

  arm(delayMs: number, onFire: () => void, paused: boolean): void {
    this.clear();
    this.callback = onFire;
    this.remainingMs = Math.max(0, Math.round(delayMs));
    this.active = true;
    if (!this.useTimers || paused) {
      return;
    }
    if (this.remainingMs <= 0) {
      this.fireNow();
      return;
    }
    this.schedule();
  }

  pause(): void {
    if (!this.active || this.handle === null) return;
    const elapsed = monotonicNowMs() - this.armedAtMs;
    this.remainingMs = Math.max(0, this.remainingMs - elapsed);
    clearTimeout(this.handle);
    this.handle = null;
  }

  /** Resumes countdown; returns `true` if it fired synchronously due to expired delay. */
  resume(): boolean {
    if (!this.active || !this.useTimers || this.handle !== null) return false;
    if (this.remainingMs <= 0) {
      this.fireNow();
      return true;
    }
    this.schedule();
    return false;
  }

  isActive(): boolean {
    return this.active;
  }

  clear(): void {
    if (this.handle !== null) {
      clearTimeout(this.handle);
      this.handle = null;
    }
    this.callback = null;
    this.remainingMs = 0;
    this.armedAtMs = 0;
    this.active = false;
  }

  private schedule(): void {
    this.armedAtMs = monotonicNowMs();
    this.handle = setTimeout(() => {
      this.handle = null;
      this.fireNow();
    }, this.remainingMs);
    if (typeof this.handle === "object" && "unref" in this.handle) {
      this.handle.unref();
    }
  }

  private fireNow(): void {
    const cb = this.callback;
    this.clear();
    cb?.();
  }
}
