/**
 * Combat SFX cue resolvers & `FightPlaybackView` row dispatcher matching
 * v1 `src/ui/audio/combat_sfx_mixer.gd` and `src/ui/fight/fight_screen.gd`.
 *
 * Every stem below is verified against `assets/audio/sfx/` on disk (zero 404s).
 * Pure zero-React module safe in headless Node tests.
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { SfxRecipes, WardSfxRecipe } from "./audio_types.js";
import {
  CombatRowTracker,
  isCompanionHitRow,
  isCritRow,
  isPhuBaoHitRow,
  isRefusedDeathRow,
  isTribulationFight,
  parseWardRaiseTag,
  postMitigationDamage,
  tribulationBossSide,
  type SimLogKind,
} from "./combat_row_state.js";
import type { GameSfxCueKey } from "./ui_cues.js";

import {
  CINEMA_CUE_SPECS,
  CINEMA_OPENING_STEMS,
  COMPANION_ALIAS_PAIRS,
  DEFAULT_RECIPE_STEM_BYTES_EST,
  FIGHT_PRELOAD_MAX_BYTES,
  KNOWN_STEM_BYTES_48K,
  MECHANIC_CUE_SPECS,
  TRIBULATION_LATE_STEMS,
  TRIBULATION_OPENING_STEMS,
  TRIBULATION_TRANSITION_STEMS,
  type CinemaCueName,
  type MechanicCueKind,
  type StemCueSpec,
  type WardEventKind,
} from "./combat_cue_tables.js";
export {
  CINEMA_CUE_SPECS,
  CINEMA_OPENING_STEMS,
  FIGHT_PRELOAD_MAX_BYTES,
  MECHANIC_CUE_SPECS,
  TRIBULATION_LATE_STEMS,
  TRIBULATION_OPENING_STEMS,
  TRIBULATION_TRANSITION_STEMS,
  type CinemaCueName,
  type MechanicCueKind,
  type StemCueSpec,
  type WardEventKind,
};

/** Normalizes localized element names to canonical audio slugs. */
export function normalizeAudioElement(raw: string): string {
  const el = raw.trim().toLowerCase();
  switch (el) {
    case "hoa": case "fire": return "fire";
    case "moc": case "wood": return "wood";
    case "thuy": case "water": return "water";
    case "tho": case "earth": return "earth";
    case "kim": case "metal": return "metal";
    case "bang": case "cold": case "ice": return "ice";
    case "phong": case "wind": return "wind";
    case "loi": case "lightning": case "thunder": return "thunder";
    case "hon_don": case "chaos": return "chaos";
    case "soul": return "soul";
    case "phys": case "physical": return "phys";
    default: return el || "phys";
  }
}

/** Resolves a material-matched ward SFX stem for `raise`/`absorb`/`shatter`. */
export function resolveWardEventSpec(
  wardId: string,
  eventKind: WardEventKind,
  recipes: SfxRecipes,
): StemCueSpec {
  const cleanWard = wardId.trim();
  const def: WardSfxRecipe | undefined = recipes.wards[cleanWard];
  const low = cleanWard.toLowerCase();
  const style = (def?.style ?? "").toLowerCase();
  const elem = normalizeAudioElement(def?.element ?? "");
  const raiseLow = (def?.raiseStem ?? "").toLowerCase();

  let materialStem = "";
  if (eventKind === "raise" || eventKind === "shatter") {
    if (style === "brass_bell" || low.includes("bell") || low.includes("gong") || raiseLow.includes("bell")) {
      materialStem = eventKind === "raise" ? "combat/cinema/ward_raise_bell" : "combat/cinema/ward_shatter_bell";
    } else if (style === "sword" || style === "blade" || low.includes("sword") || low.includes("blade")) {
      materialStem = eventKind === "raise" ? "combat/cinema/ward_raise_sword_ring" : "combat/cinema/ward_shatter_crystal";
    } else if (
      style === "frost_aegis" || style === "jade_lotus" ||
      elem === "ice" || elem === "water" ||
      low.includes("frost") || low.includes("ice") || low.includes("jade") || low.includes("lotus")
    ) {
      materialStem = eventKind === "raise" ? "combat/cinema/ward_raise_frost" : "combat/cinema/ward_shatter_crystal";
    } else if (
      style === "talisman" || style === "vajra" ||
      low.startsWith("tal:") || low.includes("talisman") || low.includes("seal") || low.includes("golden light")
    ) {
      materialStem = eventKind === "raise" ? "combat/cinema/ward_raise_talisman" : "combat/cinema/ward_shatter_seal";
    }
  }

  const recipeStem =
    eventKind === "raise" ? def?.raiseStem : eventKind === "shatter" ? def?.shatterStem : def?.absorbStem;
  const fallbackStem =
    eventKind === "raise"
      ? "combat/cinema/ward_raise_talisman"
      : eventKind === "shatter"
        ? "combat/cinema/ward_shatter_crystal"
        : "combat/ward/absorb_shell_phys";
  // Restore v1 precedence: material-matched ward stem outranks generic recipe stem (RC07-P2-18).
  const stem = materialStem || (recipeStem && recipeStem.length > 0 ? recipeStem : fallbackStem);

  return {
    canonicalKey: `ward:${cleanWard || "ward"}:${eventKind}`,
    stem,
    role: eventKind,
    pitchScale: def?.pitchScale ?? 1.0,
    gainDb: def?.gainDb ?? 0,
    tier: eventKind === "shatter" ? 2 : 1,
    duckDb: 0,
    duckSec: 0,
  };
}

/** Resolves a companion species/family key matching v1 `combat_sfx_mixer.gd`. */
export function resolveCompanionKey(
  companionId: string,
  isSwarm: boolean,
  recipes: SfxRecipes,
): string {
  const comps = recipes.companions;
  const clean = companionId.trim();
  const low = clean.toLowerCase();
  if (clean.length > 0 && comps[clean] !== undefined) return clean;
  if (low.length > 0 && comps[low] !== undefined) return low;

  let stripped = low;
  for (const prefix of ["beast:", "colony:", "swarm:", "companion:"]) {
    if (stripped.startsWith(prefix)) {
      stripped = stripped.slice(prefix.length).trim();
      break;
    }
  }
  if (stripped.length > 0 && comps[stripped] !== undefined) return stripped;
  for (const k of Object.keys(comps)) {
    if (k !== "beast_generic" && k !== "swarm_generic" && stripped.includes(k)) {
      return k;
    }
  }
  for (const [token, target] of COMPANION_ALIAS_PAIRS) {
    if (stripped.includes(token) && (Object.keys(comps).length === 0 || comps[target] !== undefined)) {
      return target;
    }
  }
  const fallback = isSwarm ? "swarm_generic" : "beast_generic";
  return comps[fallback] !== undefined ? fallback : (comps["beast_generic"] !== undefined ? "beast_generic" : fallback);
}

/** Resolves mechanic alias keys to their canonical `StemCueSpec`. */
export function resolveMechanicCueSpec(kind: string): StemCueSpec | null {
  const key = kind.trim().toLowerCase();
  const aliasMap: Readonly<Record<string, string>> = {
    dipper: "dipper_7",
    return: "reflect",
    combat_belt_pill: "belt_pill",
    combo: "combo_step",
    step: "combo_step",
    death_refusal: "death_refusal_trigger",
  };
  const canon = aliasMap[key] ?? key;
  return MECHANIC_CUE_SPECS[canon] ?? null;
}

/** Resolves a tribulation boss stem with verified hero fallback. */
export function resolveTribulationBossSpec(bossId: string, recipes: SfxRecipes): StemCueSpec {
  const clean = bossId.trim();
  const bossDef = recipes.tribulationBosses[clean];
  const stem =
    bossDef?.heroClip ||
    bossDef?.layers[0]?.stem ||
    "combat/hero/tribulation_strike";
  const duckDb = bossDef !== undefined && bossDef.musicDuckDb < 0 ? bossDef.musicDuckDb : -4.5;
  const duckSec = bossDef !== undefined && bossDef.musicDuckMs > 0 ? bossDef.musicDuckMs / 1000 : 1.2;
  return {
    canonicalKey: `trib_boss:${clean}`,
    stem,
    role: "hero",
    pitchScale: 1.0,
    gainDb: bossDef?.heroGainDb ?? 0.5,
    tier: 3,
    duckDb,
    duckSec,
  };
}

/** Resolves a tribulation transition stem (`trib_phase2_manifest`, `trib_wave_reveal`, etc.). */
export function resolveTribulationTransitionSpec(cueId: string): StemCueSpec {
  const base = cueId.trim().split("/").pop()?.replace(/\.[^.]+$/, "") || "trib_wave_reveal";
  const isPhase2 = base === "trib_phase2_manifest";
  const isOutcome = base === "trib_survived_ascend" || base === "trib_death_fall";
  const stem = `combat/tribulation/${base}`;
  const valid = TRIBULATION_TRANSITION_STEMS.includes(stem)
    ? stem
    : "combat/tribulation/trib_wave_reveal";
  return {
    canonicalKey: `trib_transition:${base}`,
    stem: valid,
    role: "hero",
    pitchScale: 1.0,
    gainDb: isPhase2 ? 0.5 : 0.0,
    tier: isPhase2 ? 3 : 2,
    duckDb: isPhase2 ? -5.5 : isOutcome ? -3.5 : 0,
    duckSec: isPhase2 ? 1.35 : isOutcome ? 0.9 : 0,
  };
}

/** Metadata forwarded to `recipeFor` / `playArt` for talisman & Phù Bảo resolution (RC507-P1-05). */
export interface CombatArtAudioMeta {
  readonly tier?: number;
  readonly element?: string;
  readonly hitKind?: string;
  readonly sealedArtId?: string;
}

/** Minimal mixer contract consumed by `dispatchCombatRowAudio`. */
export interface CombatAudioSink {
  recipeFor(
    artId: string,
    meta?: CombatArtAudioMeta,
  ): { readonly tier: number; readonly element: string; readonly heroClip: string } | null;
  playArt(artId: string, meta?: CombatArtAudioMeta): unknown;
  playWardEvent(wardId: string, eventKind: WardEventKind): unknown;
  playCinemaCue(cueName: CinemaCueName): unknown;
  playCompanionStrike(companionId: string, isSwarm?: boolean): unknown;
  playMechanicCue(kind: string): unknown;
  playTribulationBossCue(bossId: string): unknown;
  playTribulationTransition(cueId: string): unknown;
  playTribulationStrike(bossId?: string): unknown;
  playPbStart(artId?: string): unknown;
  playPbInterrupt(artId?: string): unknown;
  /** Holds a cue until fight time `dueMs`; sinks without it play delayed cues at once. */
  scheduleCue?(dueMs: number, fire: () => void): void;
}

const trackerBySink = new WeakMap<CombatAudioSink, CombatRowTracker>();

function getTrackerForSink(sink: CombatAudioSink, playback: FightPlaybackView): CombatRowTracker {
  let tr = trackerBySink.get(sink);
  if (tr === undefined) {
    tr = new CombatRowTracker();
    trackerBySink.set(sink, tr);
  }
  tr.ensureInitialized(playback);
  return tr;
}

/** Resets tracked ward/HP/climax audio state for a sink (call on scrub or new duel). */
export function resetCombatAudioState(sink: CombatAudioSink, playback?: FightPlaybackView): void {
  const tr = trackerBySink.get(sink);
  if (tr !== undefined) {
    tr.reset(playback);
  } else if (playback !== undefined) {
    const fresh = new CombatRowTracker();
    fresh.reset(playback);
    trackerBySink.set(sink, fresh);
  }
}

/** True once per tribulation fight, on the row that takes the boss to `<= 50%` HP. Call after dispatching `row`. */
export function crossesTribulationPhase2(sink: CombatAudioSink, playback: FightPlaybackView): boolean {
  return isTribulationFight(playback) &&
    getTrackerForSink(sink, playback).checkBossPhase2Once(tribulationBossSide(playback));
}

/** Silently replays prior rows up to `tMs` so scrubbing keeps ward/HP/climax audio in sync (RC507-P1-16). */
export function syncCombatAudioStateToTime(
  sink: CombatAudioSink,
  playback: FightPlaybackView,
  tMs: number,
): number {
  let tr = trackerBySink.get(sink);
  if (tr === undefined) {
    tr = new CombatRowTracker();
    trackerBySink.set(sink, tr);
  }
  return tr.replayToTime(playback, tMs);
}

/**
 * Collects occurring SFX stems referenced by a fight playback payload within `FIGHT_PRELOAD_MAX_BYTES`
 * (`<= 4.2 MiB` @ 48 kHz; RC07-P1-18). Mechanic stems and the phase-2 manifest
 * are listed only when this fight's rows trigger them.
 * Uses `sfx/<cue>` keys to match `AudioCueRouter` lookup (zero double-fetch).
 */
export function collectFightPreloadStems(
  playback: FightPlaybackView,
  recipes: SfxRecipes,
  options?: { readonly isTribulation?: boolean; readonly maxBytes?: number },
): string[] {
  const maxBytes = options?.maxBytes ?? FIGHT_PRELOAD_MAX_BYTES;
  const isTrib = options?.isTribulation === true || isTribulationFight(playback);
  const out = new Set<string>();
  let bytesUsed = 0;
  const tryAdd = (stem: string): void => {
    if (stem.length === 0 || out.has(stem)) return;
    const cost = KNOWN_STEM_BYTES_48K[stem] ?? DEFAULT_RECIPE_STEM_BYTES_EST;
    if (bytesUsed + cost > maxBytes) return;
    out.add(stem);
    bytesUsed += cost;
  };

  // Drop one-shot opening horns from fixed preload so occurring art/ward stems fit (RC507-P2-07).
  for (const s of ["sfx/combat_hit", "sfx/combat_crit"]) tryAdd(s);
  if (isTrib) {
    // `trib_wave_reveal` belongs to the Tribulation window; no fight row plays it.
    for (const s of ["sfx/tribulation_wave", resolveTribulationTransitionSpec("trib_cloud_strike_impact").stem]) tryAdd(s);
  } else {
    tryAdd("sfx/combat_win");
    tryAdd("sfx/combat_loss");
  }
  for (const s of CINEMA_OPENING_STEMS) tryAdd(s);

  const scan = new CombatRowTracker();
  scan.reset(playback);
  for (const row of playback.log_rows) {
    if (scan.applyDipperRow(row)) tryAdd(resolveMechanicCueSpec("dipper_7")?.stem ?? "");
    scan.updateHpQi(row);
    if (isTrib && scan.checkBossPhase2Once(tribulationBossSide(playback))) {
      tryAdd(resolveTribulationTransitionSpec("trib_phase2_manifest").stem);
    }
    if (row.kind === "down" && isRefusedDeathRow(row)) {
      const refStem = MECHANIC_CUE_SPECS["death_refusal_trigger"]?.stem;
      if (refStem !== undefined) tryAdd(refStem);
    } else if (row.kind === "cleanse") {
      const st = MECHANIC_CUE_SPECS["cleanse"]?.stem;
      if (st !== undefined) tryAdd(st);
    } else if (row.kind === "cull") {
      const st = MECHANIC_CUE_SPECS["cull"]?.stem;
      if (st !== undefined) tryAdd(st);
    } else if (row.kind === "effect" && row.name.toLowerCase().startsWith("combat_belt:")) {
      const st = MECHANIC_CUE_SPECS["belt_pill"]?.stem;
      if (st !== undefined) tryAdd(st);
    }
  }
  for (const key of playback.vfx_recipe_keys) {
    const rec = recipes.arts[key] ?? recipes.talismans[key] ?? recipes.special[key];
    if (rec === undefined) continue;
    if (rec.heroClip.length > 0) tryAdd(rec.heroClip);
    for (const l of rec.layers) if (l.stem.length > 0) tryAdd(l.stem);
  }
  for (const row of playback.log_rows) {
    const k = row.vfx_recipe_key ?? row.name;
    const rec = recipes.arts[k] ?? recipes.talismans[k] ?? recipes.special[k];
    if (rec !== undefined) {
      if (rec.heroClip.length > 0) tryAdd(rec.heroClip);
      for (const l of rec.layers) if (l.stem.length > 0) tryAdd(l.stem);
    }
    if (row.kind === "tal_ward" || (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise"))) {
      const wid = row.kind === "tal_ward" ? row.name.trim() : parseWardRaiseTag(row.name);
      if (wid.length > 0) {
        tryAdd(resolveWardEventSpec(wid, "raise", recipes).stem);
        tryAdd(resolveWardEventSpec(wid, "absorb", recipes).stem);
        tryAdd(resolveWardEventSpec(wid, "shatter", recipes).stem);
      }
    }
  }
  return [...out];
}

/** Plays `fire` on the row's visible impact beat, or at once when the beat is on the row itself. */
export function playOnImpact(mixer: CombatAudioSink, row: LogRowDto, delayMs: number, fire: () => void): void {
  const dueMs = row.t_ms + delayMs;
  if (delayMs > 0 && Number.isFinite(dueMs) && mixer.scheduleCue !== undefined) mixer.scheduleCue(dueMs, fire);
  else fire();
}

function dispatchWardFromHit(
  mixer: CombatAudioSink,
  tracker: CombatRowTracker,
  targetSide: "A" | "B",
  row: LogRowDto,
  impactDelayMs: number,
): void {
  // Ward state moves with the row; only the sound waits.
  const { event, wardId } = tracker.consumeHitWard(targetSide, row);
  if (event === "none") return;
  // Same rule as `scanFightTimeline`: a partial absorb without its own recipe ripples at once.
  const delayMs = event === "absorb" && row.vfx_recipe_key === null ? 0 : impactDelayMs;
  playOnImpact(mixer, row, delayMs, () => mixer.playWardEvent(wardId || row.name, event));
}

/**
 * Dispatches real layered combat audio for any canonical Rust `sim-combat` `LogRowDto`.
 * Uses post-mitigation damage, `values[6]` crit flag, `hit_kind` companion/phu_bao,
 * tracked ward raise/absorb/shatter, refused-death distinction, and silent `status`.
 *
 * `impactDelayMs` (fight time, from the row's VFX recipe) holds hit/crit/soul/companion/ward cues for the
 * visible impact. Layered art recipes start on the row: their layers carry their own authored delays.
 */
export function dispatchCombatRowAudio(
  mixer: CombatAudioSink,
  row: LogRowDto,
  playback: FightPlaybackView,
  onGameSfx?: (cue: GameSfxCueKey | string, opts?: { pitchMult?: number; volumeOffsetDb?: number }) => void,
  impactDelayMs: number = 0,
): void {
  const tracker = getTrackerForSink(mixer, playback);
  const actorSide: "A" | "B" = row.side === "B" ? "B" : "A";
  const targetSide: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actorSide === "A" ? "B" : "A";
  const actor = actorSide === "B" ? playback.side_b : playback.side_a;
  const target = targetSide === "B" ? playback.side_b : playback.side_a;
  const rowKey = (row.vfx_recipe_key ?? row.name).trim();
  const nameLow = row.name.trim().toLowerCase();
  const kind = row.kind.trim().toLowerCase() as SimLogKind;
  const dmg = postMitigationDamage(row);
  const tribBossId = nameLow.startsWith("tk_")
    ? row.name
    : playback.side_b.person_id?.startsWith("tk_") === true
      ? playback.side_b.person_id
      : playback.side_b.name.startsWith("tk_")
        ? playback.side_b.name
        : "";

  switch (kind) {
    case "pb_start":
      mixer.playPbStart(rowKey);
      break;
    case "pb_interrupt":
      mixer.playPbInterrupt(rowKey);
      break;
    case "art": {
      if (nameLow.startsWith("tk_")) {
        mixer.playTribulationBossCue(row.name);
        break;
      }
      if (row.name === "tribulation_strike" || rowKey === "tribulation_strike") {
        mixer.playTribulationStrike(tribBossId);
        break;
      }
      const recipe = mixer.recipeFor(rowKey) ?? mixer.recipeFor(row.name);
      const tier = recipe?.tier ?? 1;
      const element = recipe?.element || normalizeAudioElement(actor.element);
      const chosenKey = recipe !== null ? (mixer.recipeFor(rowKey) !== null ? rowKey : row.name) : row.name;
      mixer.playArt(chosenKey, { tier, element });
      if (tier >= 3) mixer.playCinemaCue("t3_clash");
      break;
    }
    case "hit": {
      if (isCompanionHitRow(row)) {
        const isSwarm = nameLow.includes("swarm") || nameLow.includes("colony");
        playOnImpact(mixer, row, impactDelayMs, () => mixer.playCompanionStrike(row.name, isSwarm));
        dispatchWardFromHit(mixer, tracker, targetSide, row, impactDelayMs);
        break;
      }
      if (row.name === "tribulation_strike" || rowKey === "tribulation_strike" || nameLow.startsWith("tk_")) {
        mixer.playTribulationStrike(tribBossId);
        dispatchWardFromHit(mixer, tracker, targetSide, row, impactDelayMs);
        break;
      }
      const heavy = dmg >= Math.max(15, target.hp_max * 0.15);
      const crit = isCritRow(row);
      if (isPhuBaoHitRow(row)) {
        const pbKey = rowKey || "phu_bao";
        const pbElemRaw = actor.element.trim().length > 0 ? normalizeAudioElement(actor.element) : "";
        const pbMetaBase: CombatArtAudioMeta = { hitKind: row.hit_kind, element: pbElemRaw };
        const pbRec = mixer.recipeFor(pbKey, pbMetaBase);
        mixer.playArt(pbKey, {
          hitKind: row.hit_kind,
          tier: pbRec?.tier ?? 2,
          element: pbRec?.element || normalizeAudioElement(actor.element),
        });
      }
      playOnImpact(mixer, row, impactDelayMs, () => {
        if (crit) onGameSfx?.("combat_crit", { pitchMult: heavy ? 0.96 : 1.0, volumeOffsetDb: heavy ? 1.5 : 0 });
        else onGameSfx?.("combat_hit", { pitchMult: heavy ? 0.88 : 1.0, volumeOffsetDb: heavy ? 2.0 : -1.0 });
      });
      if (heavy && !isPhuBaoHitRow(row)) {
        mixer.playArt(rowKey || "heavy_hit", { tier: 2, element: normalizeAudioElement(actor.element) });
      }
      dispatchWardFromHit(mixer, tracker, targetSide, row, impactDelayMs);
      break;
    }
    case "soul": {
      const heavy = dmg >= Math.max(15, target.hp_max * 0.15);
      playOnImpact(mixer, row, impactDelayMs, () =>
        onGameSfx?.("combat_hit", { pitchMult: heavy ? 0.88 : 1.0, volumeOffsetDb: heavy ? 2.0 : -1.0 }));
      if (heavy) {
        mixer.playArt(rowKey || "heavy_hit", { tier: 2, element: "soul" });
      }
      break;
    }
    case "tick": {
      const heavy = dmg >= Math.max(15, target.hp_max * 0.15);
      if (heavy) {
        mixer.playArt(rowKey || "heavy_hit", { tier: 2, element: normalizeAudioElement(actor.element) });
      }
      break;
    }
    case "tal_ward": {
      tracker.applyTalWard(actorSide, row.name, row.values[0] ?? 0, row.values[1], row.t_ms);
      mixer.playWardEvent(row.name, "raise");
      break;
    }
    case "effect": {
      if (nameLow === "ward_raise" || nameLow.startsWith("ward_raise:")) {
        const res = tracker.applyWardRaise(actorSide, row);
        if (res.freshRaise) {
          mixer.playWardEvent(res.wardId || row.name, "raise");
        }
      } else if (nameLow.startsWith("combat_belt:")) {
        mixer.playMechanicCue("belt_pill");
      }
      break;
    }
    case "pulse": {
      if (tracker.applyPulseAndCheckHeal(actorSide, row)) {
        mixer.playMechanicCue("heal");
      }
      break;
    }
    case "step":
      mixer.playMechanicCue("combo_step");
      break;
    case "empower":
      mixer.playMechanicCue("empower");
      break;
    case "escape":
      mixer.playMechanicCue(nameLow === "failed" ? "reflect" : "escape");
      break;
    case "evade":
      mixer.playMechanicCue("escape");
      break;
    case "cleanse":
      mixer.playMechanicCue("cleanse");
      break;
    case "reflect":
    case "return":
      mixer.playMechanicCue("reflect");
      break;
    case "cull":
      mixer.playMechanicCue("cull");
      mixer.playCinemaCue("ko_finisher");
      break;
    case "down":
      if (isRefusedDeathRow(row)) {
        mixer.playMechanicCue("death_refusal_trigger");
      } else if (nameLow === "down") {
        mixer.playCinemaCue("ko_finisher");
      }
      break;
    case "status":
    case "qi_tick":
    case "stacks":
    case "bank":
    case "movement":
    case "meter":
    case "feed":
    case "fatigue":
    case "rhythm":
    case "miss":
      // Explicitly silent rows matching v1 `fight_screen.gd`.
      break;
    default: {
      const _exhaustive: never = kind;
      void _exhaustive;
      break;
    }
  }

  if (tracker.applyDipperRow(row)) mixer.playMechanicCue("dipper_7");
  tracker.updateHpQi(row);
  if (kind !== "down" && kind !== "cull" && tracker.checkClimaxOnce()) {
    mixer.playCinemaCue("climax_pulse");
  }
}
