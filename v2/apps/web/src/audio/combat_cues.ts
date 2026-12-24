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
  postMitigationDamage,
  type SimLogKind,
} from "./combat_row_state.js";
import type { GameSfxCueKey } from "./ui_cues.js";

export type WardEventKind = "raise" | "absorb" | "shatter";
export type CinemaCueName = "t3_clash" | "ko_finisher" | "climax_pulse";
export type MechanicCueKind =
  | "cull"
  | "empower"
  | "dipper_7"
  | "dipper"
  | "cleanse"
  | "reflect"
  | "return"
  | "heal"
  | "belt_pill"
  | "combat_belt_pill"
  | "combo_step"
  | "combo"
  | "step"
  | "death_refusal_trigger"
  | "death_refusal"
  | "escape";

export interface StemCueSpec {
  readonly stem: string;
  readonly role: string;
  readonly pitchScale: number;
  readonly gainDb: number;
  readonly tier: number;
  readonly duckDb: number;
  readonly duckSec: number;
  readonly canonicalKey: string;
}

/** Companion species/family alias map ordered specific -> broad (mirrors v1). */
const COMPANION_ALIAS_PAIRS: readonly (readonly [string, string])[] = [
  ["frost-wolf", "frost_wolf"], ["frost_wolf", "frost_wolf"], ["frost wolf", "frost_wolf"],
  ["tuyết lang", "frost_wolf"], ["tuyet_lang", "frost_wolf"], ["băng nguyên", "frost_wolf"],
  ["water_dragon", "water_dragon_seal"], ["dragon", "water_dragon_seal"], ["serpent", "water_dragon_seal"],
  ["linh giao", "water_dragon_seal"], ["carp", "water_dragon_seal"], ["phoenix", "phoenix_luan"],
  ["luan", "phoenix_luan"], ["loan", "phoenix_luan"], ["eagle", "eagle_raptor"],
  ["hawk", "eagle_raptor"], ["roc", "eagle_raptor"], ["crane", "crane_raptor"],
  ["hạc", "crane_raptor"], ["jade_tiger", "jade_tiger"], ["tiger", "jade_tiger"],
  ["lynx", "lynx_tiger"], ["tortoise", "iron_tortoise"], ["turtle", "iron_tortoise"],
  ["cattle", "cattle_turtle"], ["ox", "cattle_turtle"], ["moth", "swarm_generic"],
  ["stormcloud", "stormcloud_spirit"], ["horse", "spirit_steed"], ["steed", "spirit_steed"],
  ["sable", "sable_marten"], ["marten", "sable_marten"], ["wolf", "wolf_hound"],
  ["hound", "wolf_hound"], ["seal", "seal_aquatic"], ["aquatic", "seal_aquatic"],
  ["warden", "stone_warden"], ["golem", "stone_warden"], ["swallow", "spirit_bird"],
  ["petrel", "spirit_bird"], ["bird", "spirit_bird"],
];

/** Canonical mechanic cue specifications using verified shipped combat stems. */
export const MECHANIC_CUE_SPECS: Readonly<Record<string, StemCueSpec>> = {
  cull: {
    canonicalKey: "cull", stem: "combat/resonance/thunder_roll", role: "impact",
    pitchScale: 0.94, gainDb: -1.0, tier: 2, duckDb: -3.0, duckSec: 0.45,
  },
  empower: {
    canonicalKey: "empower", stem: "combat/cast/qi_channel", role: "resonance",
    pitchScale: 1.25, gainDb: -4.0, tier: 1, duckDb: 0, duckSec: 0,
  },
  dipper_7: {
    canonicalKey: "dipper_7", stem: "combat/resonance/jade_chime", role: "resonance",
    pitchScale: 1.22, gainDb: -3.0, tier: 2, duckDb: 0, duckSec: 0,
  },
  cleanse: {
    canonicalKey: "cleanse", stem: "combat/impact/prism_chime", role: "resonance",
    pitchScale: 1.3, gainDb: -4.0, tier: 1, duckDb: 0, duckSec: 0,
  },
  reflect: {
    canonicalKey: "reflect", stem: "combat/cinema/ward_raise_sword_ring", role: "impact",
    pitchScale: 1.18, gainDb: -3.0, tier: 1, duckDb: 0, duckSec: 0,
  },
  heal: {
    canonicalKey: "heal", stem: "combat/elem/water_surge", role: "elem",
    pitchScale: 1.16, gainDb: -5.0, tier: 1, duckDb: 0, duckSec: 0,
  },
  belt_pill: {
    canonicalKey: "belt_pill", stem: "craft_pill/craft_pill", role: "resonance",
    pitchScale: 1.08, gainDb: -2.0, tier: 1, duckDb: 0, duckSec: 0,
  },
  combo_step: {
    canonicalKey: "combo_step", stem: "combat/elem/metal_shing", role: "cast",
    pitchScale: 1.12, gainDb: -5.5, tier: 0, duckDb: 0, duckSec: 0,
  },
  death_refusal_trigger: {
    canonicalKey: "death_refusal_trigger", stem: "combat/cinema/ward_shatter_bell", role: "shatter",
    pitchScale: 0.96, gainDb: 0.0, tier: 2, duckDb: -3.5, duckSec: 0.65,
  },
  escape: {
    canonicalKey: "escape", stem: "combat/elem/wind_gust", role: "elem",
    pitchScale: 1.18, gainDb: -4.5, tier: 1, duckDb: 0, duckSec: 0,
  },
};

/** Dramatic cinematography cue specifications (`combat/cinema/`). */
export const CINEMA_CUE_SPECS: Readonly<Record<CinemaCueName, StemCueSpec>> = {
  t3_clash: {
    canonicalKey: "t3_clash", stem: "combat/cinema/cinema_t3_clash_boom", role: "hero",
    pitchScale: 1.0, gainDb: 0.5, tier: 3, duckDb: -4.0, duckSec: 1.2,
  },
  ko_finisher: {
    canonicalKey: "ko_finisher", stem: "combat/cinema/cinema_ko_finisher_gong", role: "hero",
    pitchScale: 1.0, gainDb: 1.0, tier: 3, duckDb: -6.0, duckSec: 1.8,
  },
  climax_pulse: {
    canonicalKey: "climax_pulse", stem: "combat/cinema/cinema_climax_tension_pulse", role: "hero",
    pitchScale: 1.0, gainDb: -1.0, tier: 2, duckDb: 0, duckSec: 0,
  },
};

/** All verified tribulation lifecycle transition stems (`combat/tribulation/`). */
export const TRIBULATION_TRANSITION_STEMS: readonly string[] = [
  "combat/tribulation/trib_cloud_strike_impact",
  "combat/tribulation/trib_death_fall",
  "combat/tribulation/trib_phase2_manifest",
  "combat/tribulation/trib_survived_ascend",
  "combat/tribulation/trib_wave_reveal",
];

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
  const stem = recipeStem && recipeStem.length > 0 ? recipeStem : (materialStem || fallbackStem);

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

/** Minimal mixer contract consumed by `dispatchCombatRowAudio`. */
export interface CombatAudioSink {
  recipeFor(artId: string): { readonly tier: number; readonly element: string; readonly heroClip: string } | null;
  playArt(artId: string, meta?: { readonly tier?: number; readonly element?: string }): unknown;
  playWardEvent(wardId: string, eventKind: WardEventKind): unknown;
  playCinemaCue(cueName: CinemaCueName): unknown;
  playCompanionStrike(companionId: string, isSwarm?: boolean): unknown;
  playMechanicCue(kind: string): unknown;
  playTribulationBossCue(bossId: string): unknown;
  playTribulationTransition(cueId: string): unknown;
  playTribulationStrike(bossId?: string): unknown;
  playPbStart(artId?: string): unknown;
  playPbInterrupt(artId?: string): unknown;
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

/**
 * Collects all SFX stems referenced by a fight playback payload so the live
 * `AsyncSfxLoader` can warm hero clips, layers, cinema, and tribulation cues.
 * Uses `sfx/<cue>` keys to match `AudioCueRouter` lookup (zero double-fetch).
 */
export function collectFightPreloadStems(
  playback: FightPlaybackView,
  recipes: SfxRecipes,
): string[] {
  const out = new Set<string>([
    "sfx/combat_start", "sfx/combat_hit", "sfx/combat_crit", "sfx/combat_win", "sfx/combat_loss",
    "sfx/tribulation_start", "sfx/tribulation_wave", "sfx/tribulation_pass", "sfx/tribulation_fail",
    ...Object.values(CINEMA_CUE_SPECS).map((s) => s.stem),
    ...Object.values(MECHANIC_CUE_SPECS).map((s) => s.stem),
    ...TRIBULATION_TRANSITION_STEMS,
  ]);
  for (const key of playback.vfx_recipe_keys) {
    const rec = recipes.arts[key] ?? recipes.talismans[key] ?? recipes.special[key];
    if (rec === undefined) continue;
    if (rec.heroClip.length > 0) out.add(rec.heroClip);
    for (const l of rec.layers) if (l.stem.length > 0) out.add(l.stem);
  }
  for (const row of playback.log_rows) {
    const k = row.vfx_recipe_key ?? row.name;
    const rec = recipes.arts[k] ?? recipes.talismans[k] ?? recipes.special[k];
    if (rec !== undefined) {
      if (rec.heroClip.length > 0) out.add(rec.heroClip);
      for (const l of rec.layers) if (l.stem.length > 0) out.add(l.stem);
    }
    if (row.kind === "tal_ward" || (row.kind === "effect" && row.name.toLowerCase().startsWith("ward_raise"))) {
      out.add(resolveWardEventSpec(row.name, "raise", recipes).stem);
      out.add(resolveWardEventSpec(row.name, "absorb", recipes).stem);
      out.add(resolveWardEventSpec(row.name, "shatter", recipes).stem);
    }
  }
  return [...out];
}

function dispatchWardFromHit(
  mixer: CombatAudioSink,
  tracker: CombatRowTracker,
  targetSide: "A" | "B",
  row: LogRowDto,
): void {
  const outcome = tracker.consumeHitWard(targetSide, row);
  if (outcome.event === "shatter") {
    mixer.playWardEvent(outcome.wardId || row.name, "shatter");
  } else if (outcome.event === "absorb") {
    mixer.playWardEvent(outcome.wardId || row.name, "absorb");
  }
}

/**
 * Dispatches real layered combat audio for any canonical Rust `sim-combat` `LogRowDto`.
 * Uses post-mitigation damage, `values[6]` crit flag, `hit_kind` companion/phu_bao,
 * tracked ward raise/absorb/shatter, refused-death distinction, and silent `status`.
 */
export function dispatchCombatRowAudio(
  mixer: CombatAudioSink,
  row: LogRowDto,
  playback: FightPlaybackView,
  onGameSfx?: (cue: GameSfxCueKey | string, opts?: { pitchMult?: number; volumeOffsetDb?: number }) => void,
): void {
  const tracker = getTrackerForSink(mixer, playback);
  const actorSide: "A" | "B" = row.side === "B" ? "B" : "A";
  const targetSide: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actorSide === "A" ? "B" : "A";
  const actor = actorSide === "B" ? playback.side_b : playback.side_a;
  const target = targetSide === "B" ? playback.side_b : playback.side_a;
  const rowKey = (row.vfx_recipe_key ?? row.sfx_cue_key ?? row.name).trim();
  const nameLow = row.name.trim().toLowerCase();
  const kind = row.kind.trim().toLowerCase() as SimLogKind;
  const dmg = postMitigationDamage(row);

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
        mixer.playTribulationStrike(nameLow.startsWith("tk_") ? row.name : "");
        onGameSfx?.("tribulation_start");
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
        mixer.playCompanionStrike(row.name, nameLow.includes("swarm") || nameLow.includes("colony"));
        dispatchWardFromHit(mixer, tracker, targetSide, row);
        break;
      }
      if (row.name === "tribulation_strike" || rowKey === "tribulation_strike" || nameLow.startsWith("tk_")) {
        mixer.playTribulationStrike(nameLow.startsWith("tk_") ? row.name : "");
        onGameSfx?.("tribulation_start");
        dispatchWardFromHit(mixer, tracker, targetSide, row);
        break;
      }
      const heavy = dmg >= Math.max(15, target.hp_max * 0.15);
      const crit = isCritRow(row);
      if (isPhuBaoHitRow(row)) {
        const pbKey = rowKey || "phu_bao";
        const pbRec = mixer.recipeFor(pbKey);
        mixer.playArt(pbKey, { tier: pbRec?.tier ?? 2, element: pbRec?.element || normalizeAudioElement(actor.element) });
      }
      if (crit) {
        onGameSfx?.("combat_crit", { pitchMult: heavy ? 0.96 : 1.0, volumeOffsetDb: heavy ? 1.5 : 0 });
      } else {
        onGameSfx?.("combat_hit", { pitchMult: heavy ? 0.88 : 1.0, volumeOffsetDb: heavy ? 2.0 : -1.0 });
      }
      if (heavy && !isPhuBaoHitRow(row)) {
        mixer.playArt(rowKey || "heavy_hit", { tier: 2, element: normalizeAudioElement(actor.element) });
      }
      dispatchWardFromHit(mixer, tracker, targetSide, row);
      break;
    }
    case "soul": {
      const heavy = dmg >= Math.max(15, target.hp_max * 0.15);
      onGameSfx?.("combat_hit", { pitchMult: heavy ? 0.88 : 1.0, volumeOffsetDb: heavy ? 2.0 : -1.0 });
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
      tracker.applyTalWard(actorSide, row.name, row.values[0] ?? 0);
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

  tracker.updateHpQi(row);
  if (kind !== "down" && kind !== "cull" && tracker.checkClimaxOnce()) {
    mixer.playCinemaCue("climax_pulse");
  }
}
