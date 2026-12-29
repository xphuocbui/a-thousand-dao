/**
 * Ward-shell timeline for `WardShellFx`: follows every ward bar in the combat log (standing shield, cast
 * wards, talismans) onto at most 3 stable concentric slots, each with its own raise, hit and break times.
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import { CombatRowTracker, type WardBar } from "../../../audio/combat_row_state.js";
import { SUBDUED_WARD_RIPPLE_MAX } from "../fight_constants.js";
import type { WardVisualState } from "../persistent_layer.js";
import { computeRowFlashOnsets } from "../vfx_flash_admission.js";
import { lookupWardRecipeExact, type VfxRecipesBundle } from "../vfx_recipes_loader.js";
import {
  MAX_CONCENTRIC_SHELLS,
  WARD_SHATTER_LIFETIME,
  matchWardStyleHint,
  resolveWardStyle,
  type WardShellConfig,
} from "./ward_shell_fx.js";

/** One ward bar pinned to a concentric slot (times in seconds, `-1` = not yet). */
export interface WardShellTrack {
  /** Ward or talisman id, or `""` for a generic standing shield. */
  readonly wardId: string;
  readonly hpRatio: number;
  readonly raisedAt: number;
  readonly struckAt: number;
  readonly brokenAt: number;
}

type WardBars = ReadonlyMap<string, Readonly<WardBar>>;

interface SlotState {
  barKey: string;
  live: boolean;
  wardId: string;
  hpRatio: number;
  raisedAt: number;
  struckAt: number;
  prevStruckAt: number;
  brokenAt: number;
}

function isRaiseRow(row: LogRowDto): boolean {
  return row.kind === "tal_ward" || (row.kind === "effect" && row.name.trim().toLowerCase().startsWith("ward_raise"));
}

function isBreakRow(row: LogRowDto): boolean {
  if (row.kind === "ward_break" || row.kind === "ward_shatter") return true;
  const low = row.name.trim().toLowerCase();
  return row.kind === "effect" && (low.startsWith("ward_break") || low.startsWith("ward_shatter"));
}

/**
 * Scans `log_rows` up to `tMs` into 3 slots (index 0 = innermost). A bar keeps its slot for life; a new bar
 * takes the innermost empty slot. Bars beyond 3 wait until a slot's bar expires or its shards are gone.
 * `impactDelayMsOf` shifts hits and breaks onto the visible impact beat; its `event` says whether the row
 * took the side's last ward (`"shatter"`) or only part of it (`"absorb"`).
 */
export function scanWardShellsForSide(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
  impactDelayMsOf: (row: LogRowDto, event: "absorb" | "shatter") => number = () => 0,
): readonly (WardShellTrack | null)[] {
  const slots: (SlotState | null)[] = Array.from({ length: MAX_CONCENTRIC_SHELLS }, () => null);
  const tracker = new CombatRowTracker();
  if (playback !== null) tracker.reset(playback);
  /** Bars ended by an explicit break row; the tracker keeps them, so they stay hidden until raised again. */
  const brokenKeys = new Set<string>();

  const breakSlot = (s: SlotState, at: number): void => {
    s.live = false;
    s.prevStruckAt = s.struckAt;
    s.struckAt = at;
    s.brokenAt = at;
  };
  const isUnplaced = (key: string, bar: Readonly<WardBar>): boolean =>
    bar.left > 1e-6 && !brokenKeys.has(key) && !slots.some((s) => s?.live === true && s.barKey === key);
  const placeBar = (idx: number, key: string, bar: Readonly<WardBar>, at: number): void => {
    slots[idx] = {
      barKey: key, live: true, wardId: bar.wardId, hpRatio: bar.left / Math.max(bar.cap, bar.left),
      raisedAt: at, struckAt: -1, prevStruckAt: -1, brokenAt: -1,
    };
  };
  const placeNewBars = (bars: WardBars, rowT: number): void => {
    for (const [key, bar] of bars) {
      if (!isUnplaced(key, bar)) continue;
      // Shards keep their slot until they are gone, unless this very ward was raised again.
      const own = slots.findIndex((s) => s?.barKey === key && rowT < s.brokenAt + WARD_SHATTER_LIFETIME);
      const idx = own >= 0 ? own : slots.findIndex((s) => s === null || (!s.live && rowT >= s.brokenAt + WARD_SHATTER_LIFETIME));
      if (idx >= 0) placeBar(idx, key, bar, rowT);
    }
  };
  /** When a slot's bar expires or its shards are gone (seconds), or `Infinity`. */
  const slotFreeAt = (s: SlotState | null, bars: WardBars): number => {
    if (s === null) return Infinity;
    if (!s.live) return s.brokenAt + WARD_SHATTER_LIFETIME;
    const untilMs = bars.get(s.barKey)?.untilMs ?? -1;
    return untilMs >= 0 ? untilMs / 1000 : Infinity;
  };
  /** Raises waiting bars into slots that came free by `now`, at the moment each slot came free. */
  const placeWaitingBars = (bars: WardBars, now: number): void => {
    for (;;) {
      const freeAt = slots.map((s) => slotFreeAt(s, bars));
      const at = Math.min(...freeAt);
      if (at > now) return;
      const next = [...bars].find(([key, bar]) => isUnplaced(key, bar) && (bar.untilMs < 0 || bar.untilMs / 1000 > at));
      if (next === undefined) return;
      placeBar(freeAt.indexOf(at), next[0], next[1], at);
    }
  };

  const rows = (playback?.log_rows ?? []).filter((row) => row.t_ms <= tMs).sort((a, b) => a.t_ms - b.t_ms || a.index - b.index);
  for (const row of rows) {
    const rowT = row.t_ms / 1000;
    const actor: "A" | "B" = row.side === "B" ? "B" : "A";
    if (isBreakRow(row)) {
      const target = row.other === "A" || row.other === "B" ? row.other : actor;
      if (target !== side) continue;
      placeWaitingBars(tracker.getWardBars(side), rowT);
      const breakT = (row.t_ms + impactDelayMsOf(row, "shatter")) / 1000;
      for (const s of slots) if (s?.live === true) { brokenKeys.add(s.barKey); breakSlot(s, breakT); }
      continue;
    }
    const raise = isRaiseRow(row);
    if (!raise && row.kind !== "hit") continue;

    const bars = tracker.getWardBars(side);
    placeWaitingBars(bars, rowT);
    const before = new Map([...bars].map(([k, b]) => [k, { left: b.left, untilMs: b.untilMs, bar: b }]));
    let absorbed = false;
    let hitT = rowT;
    let fresh = false;
    if (row.kind === "tal_ward") {
      tracker.applyTalWard(actor, row.name, row.values[0] ?? 0, row.values[1], row.t_ms);
      fresh = actor === side;
    } else if (raise) {
      fresh = tracker.applyWardRaise(actor, row).freshRaise && actor === side;
    } else {
      const target: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actor === "A" ? "B" : "A";
      const { event } = tracker.consumeHitWard(target, row);
      absorbed = event !== "none" && target === side;
      if (event !== "none") hitT = (row.t_ms + impactDelayMsOf(row, event)) / 1000;
    }
    tracker.pruneExpiredWards(row.t_ms);
    // The tracker replaces a bar on every raise, so a re-cast shows again even at the same amount.
    if (raise && actor === side) for (const [k, b] of bars) if (b !== before.get(k)?.bar) brokenKeys.delete(k);

    let struckAny = false;
    slots.forEach((s, i) => {
      if (s === null || !s.live) return;
      const prev = before.get(s.barKey);
      const bar = bars.get(s.barKey);
      if (bar === undefined) {
        const expired = prev !== undefined && prev.untilMs >= 0 && prev.untilMs <= row.t_ms;
        if (absorbed && !expired) { breakSlot(s, hitT); struckAny = true; }
        else slots[i] = null;
        return;
      }
      s.hpRatio = bar.left / Math.max(bar.cap, bar.left);
      if (absorbed && prev !== undefined && bar.left < prev.left - 1e-6) {
        s.prevStruckAt = s.struckAt;
        s.struckAt = hitT;
        struckAny = true;
      } else if (fresh && bar.left > (prev?.left ?? 0) + 1e-6) {
        s.raisedAt = rowT;
        s.wardId = bar.wardId;
      }
    });
    // A Drain ward pays in qi and loses no shield HP: ripple on the outermost standing shell.
    if (absorbed && !struckAny) {
      const outer = [...slots].reverse().find((s) => s?.live === true);
      if (outer !== undefined && outer !== null) { outer.prevStruckAt = outer.struckAt; outer.struckAt = hitT; }
    }
    placeNewBars(bars, rowT);
  }

  const now = tMs / 1000;
  const bars = tracker.getWardBars(side);
  placeWaitingBars(bars, now);
  tracker.pruneExpiredWards(tMs);
  return slots.map((s): WardShellTrack | null => {
    if (s === null || (s.live && !bars.has(s.barKey)) || (!s.live && now >= s.brokenAt + WARD_SHATTER_LIFETIME)) return null;
    const landed = !s.live && now >= s.brokenAt;
    return {
      wardId: s.wardId,
      hpRatio: landed ? 0 : s.hpRatio,
      raisedAt: s.raisedAt,
      // A blow still travelling must not cut off the ripple of the previous one.
      struckAt: s.struckAt <= now ? s.struckAt : s.prevStruckAt,
      brokenAt: s.brokenAt,
    };
  });
}

/** Ripple gain `0..1`: full on an admitted strobe, easing to (or held at) the subdued ring otherwise. */
export function wardRippleGain(flashAllowed: boolean, absorbPulse: number): number {
  if (!flashAllowed) return SUBDUED_WARD_RIPPLE_MAX;
  const u = Math.min(1, Math.max(0, absorbPulse / 0.3));
  return SUBDUED_WARD_RIPPLE_MAX + (1 - SUBDUED_WARD_RIPPLE_MAX) * u * u * (3 - 2 * u);
}

export interface WardShellConfigInput {
  readonly playback: FightPlaybackView | null;
  readonly recipes: VfxRecipesBundle | null;
  readonly side: "A" | "B";
  readonly combatT: number;
  readonly ward: WardVisualState;
  readonly isTribulation: boolean;
  readonly element: string;
  readonly styleHint: string | null;
}

/** Builds the per-slot `WardShellFx` configs for one side, or `[]` when nothing is standing or shattering. */
export function buildWardShellConfigs(input: WardShellConfigInput): readonly (WardShellConfig | null)[] {
  const { playback, recipes, side, combatT, ward, isTribulation, element, styleHint } = input;
  const hint = styleHint !== null && styleHint.trim().length > 0 ? styleHint : ward.style;
  const lookFor = (wardId: string): string => {
    const id = wardId.trim();
    const style = id.length > 0 ? (lookupWardRecipeExact(recipes, id)?.style ?? null) : null;
    const named = matchWardStyleHint(style ?? id) ?? (id.toLowerCase().startsWith("tal_") ? "talisman" : null);
    return named ?? resolveWardStyle(hint, element);
  };
  // Same delay rule as the card mandala (`scanFightTimeline`): a partial absorb without a recipe lands at once.
  const tracks = scanWardShellsForSide(playback, side, Math.round(combatT * 1000), (row, event) =>
    event === "absorb" && row.vfx_recipe_key === null ? 0 : computeRowFlashOnsets(recipes, row, isTribulation).impactDelayMs);
  if (tracks.some((t) => t !== null)) {
    return tracks.map((t) => (t === null ? null : {
      look: lookFor(t.wardId), hpRatio: t.hpRatio, raisedAt: t.raisedAt, struckAt: t.struckAt, brokenAt: t.brokenAt, element,
    }));
  }
  // Frames built without a combat log still show the aggregate ward.
  if (!ward.active || (playback?.log_rows.length ?? 0) > 0) return [];
  return [{
    look: lookFor(""), hpRatio: ward.ratio, raisedAt: 0, element,
    struckAt: ward.absorbPulse > 0.01 ? combatT - ward.rippleProgress * 0.48 : -1,
    brokenAt: ward.shatterProgress > 0.001 ? combatT - ward.shatterProgress * 0.56 : -1,
  }];
}
