/**
 * Special-event breakthrough / tribulation stinger & follow-up state machine
 * extracted from `music_director.ts` so `music_director.ts` stays well under 600 LOC
 * (`RC607-P1-11`, `RC607-P2-12`).
 */

import type { MusicContext, MusicTrackDef } from "./audio_types.js";
import { PauseableTimeout } from "./music_timers.js";

/** Resolves localized track title (`titleZh` -> `titleVi` -> `title`), or `""` when null. */
export function formatDisplayTrackTitle(track: MusicTrackDef | null, locale: string): string {
  if (track === null) return "";
  const low = locale.trim().toLowerCase();
  if (low.startsWith("zh") && track.titleZh !== undefined && track.titleZh.length > 0) {
    return track.titleZh;
  }
  if (low.startsWith("vi") && track.titleVi.length > 0) {
    return track.titleVi;
  }
  return track.title;
}

/** Builds an ephemeral stinger `MusicContext` without mutating `baseCtx` (`RC607-P1-11`, `RC607-P2-12`). */
export function buildStingerContext(baseCtx: MusicContext | null, cleanPreferred: string): MusicContext {
  const { preferredTrackId: _prevPref, ...rest } = baseCtx ?? {};
  return {
    ...rest,
    specialEvent: true,
    inMenu: false,
    ...(cleanPreferred.length > 0 ? { preferredTrackId: cleanPreferred } : {}),
  };
}

export interface StingerEndOutcome {
  readonly hadStinger: boolean;
  readonly followUpTrackId: string;
}

/** Tracks active stinger, follow-up calm track, pause-expired deferral, and stinger timer. */
export class MusicStingerState {
  private active = false;
  private afterTrackId = "";
  private lastPreferredId = "";
  private followUpPending = false;
  private expiredWhilePaused = false;
  private readonly timer: PauseableTimeout;
  private readonly useTimers: boolean;

  constructor(useTimers: boolean) {
    this.useTimers = useTimers;
    this.timer = new PauseableTimeout(useTimers);
  }

  isActive(): boolean {
    return this.active;
  }

  isFollowUpPending(): boolean {
    return this.followUpPending;
  }

  isExpiredWhilePaused(): boolean {
    return this.expiredWhilePaused;
  }

  markExpiredWhilePaused(): void {
    this.expiredWhilePaused = true;
  }

  clearExpiredWhilePaused(): void {
    this.expiredWhilePaused = false;
  }

  setFollowUpPending(pending: boolean): void {
    this.followUpPending = pending;
  }

  /** Consumes the pending follow-up flag, returning `true` if a follow-up was pending. */
  consumeFollowUp(): boolean {
    if (!this.followUpPending) return false;
    this.followUpPending = false;
    return true;
  }

  /**
   * Activates (or refreshes) a temporary special-event stinger and arms its timeout.
   * Preserves an existing follow-up track if the same stinger is re-triggered without a new follow-up.
   */
  activate(
    preferredTrackId: string,
    durationSec: number,
    followUpTrackId: string,
    paused: boolean,
    onTimeout: () => void,
  ): { readonly cleanPreferred: string; readonly cleanFollowUp: string } {
    const cleanPreferred = preferredTrackId.trim();
    const cleanFollowUp = followUpTrackId.trim();
    const preserveFollowUp =
      this.active &&
      cleanFollowUp.length === 0 &&
      this.afterTrackId.length > 0 &&
      (cleanPreferred.length === 0 || cleanPreferred === this.lastPreferredId);
    this.active = true;
    this.lastPreferredId = cleanPreferred;
    if (!preserveFollowUp) {
      this.afterTrackId = cleanFollowUp;
    }
    this.followUpPending = false;
    this.timer.clear();
    this.expiredWhilePaused = false;
    if (this.useTimers && durationSec > 0) {
      this.timer.arm(Math.round(durationSec * 1000), onTimeout, paused);
    }
    return { cleanPreferred, cleanFollowUp: this.afterTrackId };
  }

  /** Consumes an active stinger when its track ends or its timer fires. */
  consumeActive(): StingerEndOutcome {
    if (!this.active) {
      return { hadStinger: false, followUpTrackId: "" };
    }
    const followUpTrackId = this.afterTrackId;
    this.clear();
    return { hadStinger: true, followUpTrackId };
  }

  /** Clears active stinger state & timer (does not clear an already-queued follow-up). */
  clear(): void {
    this.active = false;
    this.expiredWhilePaused = false;
    this.afterTrackId = "";
    this.lastPreferredId = "";
    this.timer.clear();
  }

  pauseTimer(): void {
    this.timer.pause();
  }

  resumeTimer(): void {
    this.timer.resume();
  }

  dispose(): void {
    this.clear();
    this.followUpPending = false;
  }
}
