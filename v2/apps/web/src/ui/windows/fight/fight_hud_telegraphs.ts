/**
 * Live Combat HUD Telegraphs (E12, E14, E15, E16) — pure deterministic derivations
 * from `FightPlaybackView` and `tMs` with zero React / Three / DOM dependencies.
 */

import type { FightPlaybackView, FighterLookDto } from "@ttd/bridge-types";
import {
  CombatRowTracker,
  isRealKoRow,
  isRefusedDeathRow,
  parseWardRaiseTag,
} from "../../../audio/combat_row_state.js";
import { prettySlug } from "./fight_dashboard_data.js";

export const MAX_TELEGRAPH_SLOTS = 6;
const COMPOSED_AFTER_MS = 2000;
const HELD_REST_DEFAULT_MS = 2000;

export type DeathRefusalState = "none" | "armed" | "spent";
export type FightRhythmState = "composed" | "pressing" | "neutral";
export type FightModePillId = "wall" | "fuse" | "held_rest" | "silence";
export type WardIntentKind = "canopy" | "reflect" | "reserved" | "drain" | "cast";

export interface FightModePill { readonly id: FightModePillId; readonly label: string }
export interface DipperTelegraphSlot {
  readonly kind: "dipper"; readonly key: string; readonly stars: number; readonly maxStars: 7;
  readonly nearCashout: boolean; readonly eastReady: boolean; readonly lost: boolean; readonly pulseGold: boolean;
}
export interface EmpowerTelegraphSlot {
  readonly kind: "empower"; readonly key: string; readonly artId: string; readonly label: string; readonly count: number;
}
export interface CounterTelegraphSlot {
  readonly kind: "counter"; readonly key: string; readonly id: string; readonly label: string;
  readonly cur: number; readonly cap: number; readonly nearCashout: boolean; readonly ready: boolean; readonly pulseGold: boolean;
}
export type TelegraphSlot = DipperTelegraphSlot | EmpowerTelegraphSlot | CounterTelegraphSlot;

export interface SoulTrackState {
  readonly visible: boolean; readonly ratio: number; readonly parityRatio: number; readonly cur: number; readonly max: number;
}

export interface SideTelegraphState {
  readonly thresholdNotches: readonly number[];
  readonly deathRefusal: DeathRefusalState;
  readonly deathRefusalSource: string;
  readonly slots: readonly TelegraphSlot[];
  readonly rhythm: FightRhythmState;
  readonly stances: readonly string[];
  readonly modePills: readonly FightModePill[];
  readonly soul: SoulTrackState;
  readonly wardIntents: readonly WardIntentKind[];
}

/** Optional additive pre-fight telegraph hints emitted on `FighterLookDto`. */
export interface FighterLookTelegraphHints {
  readonly death_refusal_source?: string | null | undefined;
  readonly threshold_notches?:
    | readonly number[]
    | { readonly hp?: readonly number[] | null | undefined; readonly qi?: readonly number[] | null | undefined }
    | null | undefined;
  readonly has_dipper?: boolean | null | undefined;
  readonly has_soul_art?: boolean | null | undefined;
  readonly ward_intents?: readonly string[] | null | undefined;
}
export type FighterLookWithTelegraphHints = FighterLookDto & FighterLookTelegraphHints;

interface CounterMeta { readonly id: string; readonly cap: number; readonly label: string }
interface CounterBatch { n: number; readonly untilMs: number; readonly isDebuff: boolean; readonly seq: number }

const DEBUFF_COUNTER_IDS: ReadonlySet<string> = new Set(["ice", "stagnation", "burn", "frost", "poison"]);

const COUNTER_CAP_MAP: Readonly<Record<string, CounterMeta>> = {
  ice: { id: "ice", cap: 4, label: "Ice" }, frost: { id: "ice", cap: 4, label: "Ice" },
  fold: { id: "fold", cap: 9, label: "Fold" }, folds: { id: "fold", cap: 9, label: "Fold" },
  tolls: { id: "tolls", cap: 8, label: "Tolls" }, toll: { id: "tolls", cap: 8, label: "Tolls" },
  bell_tolls: { id: "tolls", cap: 8, label: "Tolls" }, tide: { id: "tide", cap: 4, label: "Tide" },
  seal: { id: "seal", cap: 9, label: "Seal" }, plumage: { id: "plumage", cap: 5, label: "Plumage" },
  cloud: { id: "cloud", cap: 5, label: "Cloud" }, clouds: { id: "cloud", cap: 5, label: "Cloud" },
  stagnation: { id: "stagnation", cap: 6, label: "Stag" }, measure: { id: "measure", cap: 4, label: "Measure" },
};

const REFUSAL_KEYWORDS: readonly string[] = [
  "nine-wicks", "nine_wicks", "nine wicks", "grave-silk", "grave_silk", "grave silk",
  "blood-debt", "blood_debt", "blood debt", "s2a-a11-blood-ward", "last-breath", "last_breath",
  "last breath", "refuse_down", "refuse-down", "ash-rebirth", "last-blossom",
  "nirvana-of-the-red-wall", "pawn-the-pearl", "the-lamp-stays-lit",
];

const EMPOWER_EFFECT_TO_ART: Readonly<Record<string, string>> = {
  "third-price-reveal": "third-price", "third-price-mod": "third-price", third_price_hits: "third-price",
  "silent-place-arm": "the-silent-place", "silent-place-ignore": "the-silent-place", silent_place: "the-silent-place",
  "assay-none-crit": "assay", "assay-sure-crit": "assay", assay_crit: "assay",
  "glaze-hold": "black-ice-glaze", "black-ice-glaze": "black-ice-glaze",
  "pl-activate-full": "five-colour-plumage", "pl-activate-half": "five-colour-plumage",
  "pl-held-mod-full": "five-colour-plumage", "pl-held-mod-half": "five-colour-plumage", pl_armed: "five-colour-plumage",
};

const COMPOSED_STANCE_IDS: ReadonlySet<string> = new Set([
  "bark-closes", "rooted-form", "deep-winter-form", "sitting-in-the-snow", "empty-green-wets-the-robe",
  "heart-in-the-jade-vessel", "hold-the-sand", "iron-hide-stance", "lotus-seal-ground",
  "pine-against-the-wind", "root-in-the-crack", "follows-the-wind-into-the-night",
]);

const COEXISTING_STANCE_PAIRS: Readonly<Record<string, readonly string[]>> = {
  "bark-closes": ["rooted-form", "iron-hide-stance", "lotus-seal-ground", "root-in-the-crack"],
  "rooted-form": ["bark-closes", "pine-against-the-wind", "iron-hide-stance", "root-in-the-crack"],
  "deep-winter-form": ["sitting-in-the-snow", "heart-in-the-jade-vessel"],
  "sitting-in-the-snow": ["deep-winter-form", "heart-in-the-jade-vessel"],
  "empty-green-wets-the-robe": ["lotus-seal-ground", "follows-the-wind-into-the-night"],
  "hold-the-sand": ["iron-hide-stance", "rooted-form"],
};

const isFiniteNumberArray = (val: unknown): val is readonly number[] =>
  Array.isArray(val) && val.every((x) => typeof x === "number" && Number.isFinite(x));
const isStringArray = (val: unknown): val is readonly string[] =>
  Array.isArray(val) && val.every((x) => typeof x === "string");

/** Safely reads optional pre-fight telegraph hints from `FighterLookDto` without type assertions. */
export function readFighterTelegraphHints(look: FighterLookDto | null | undefined): FighterLookTelegraphHints {
  if (look === null || look === undefined || typeof look !== "object") return {};
  const m = new Map<string, unknown>(Object.entries(look));
  const rawNotches = m.get("threshold_notches");
  let thresholdNotches: FighterLookTelegraphHints["threshold_notches"];
  if (isFiniteNumberArray(rawNotches)) {
    thresholdNotches = rawNotches;
  } else if (rawNotches !== null && typeof rawNotches === "object") {
    const sub = new Map<string, unknown>(Object.entries(rawNotches));
    const hpRaw = sub.get("hp");
    const qiRaw = sub.get("qi");
    thresholdNotches = {
      hp: isFiniteNumberArray(hpRaw) ? hpRaw : undefined,
      qi: isFiniteNumberArray(qiRaw) ? qiRaw : undefined,
    };
  }
  const rawRef = m.get("death_refusal_source");
  const rawDip = m.get("has_dipper");
  const rawSoul = m.get("has_soul_art");
  const rawWards = m.get("ward_intents");
  return {
    death_refusal_source: typeof rawRef === "string" ? rawRef : undefined,
    threshold_notches: thresholdNotches,
    has_dipper: typeof rawDip === "boolean" ? rawDip : undefined,
    has_soul_art: typeof rawSoul === "boolean" ? rawSoul : undefined,
    ward_intents: isStringArray(rawWards) ? rawWards : undefined,
  };
}

/** Classifies a ward slug/name/intent token into one of the 5 canonical E16 Ward-Intent glyphs. */
export function classifyWardIntentName(raw: string): WardIntentKind {
  const s = raw.trim().toLowerCase();
  if (s === "canopy" || s === "reflect" || s === "reserved" || s === "drain" || s === "cast") return s;
  if (s.includes("canopy") || s.includes("parasol") || s.includes("s2a-a6") || s.includes("umbrella")) return "canopy";
  if (s.includes("reflect") || s.includes("thorn") || s.includes("parry") || s.includes("mirror") ||
      s.includes("counter") || s.includes("per_hit") || s.includes("s2a-a3") || s.includes("s2a-a5") || s.includes("s2a-a14")) return "reflect";
  if (s.includes("reserved") || s.includes("reserve") || s.includes("cornerstone") || s.includes("anchor") || s.includes("s2a-a4")) return "reserved";
  if (s.includes("drain") || s.includes("frost-veil") || s.includes("pear-blossom") || s.includes("silence-ward") ||
      s.includes("s2a-a1") || s.includes("s2a-a9") || s.includes("veil")) return "drain";
  return "cast";
}

function addNotch(bucket: Map<number, number>, raw: number): void {
  if (!Number.isFinite(raw) || raw < 0.04 || raw > 0.96) return;
  const key = Math.round(raw * 100);
  bucket.set(key, key / 100);
}

const matchesRefusalKeyword = (s: string): boolean => REFUSAL_KEYWORDS.some((kw) => s.toLowerCase().includes(kw));
const isDipperToken = (s: string): boolean => {
  const low = s.toLowerCase();
  return low === "dipper" || low === "handle" || low.includes("the-handle-points-east") || low.startsWith("handle-");
};
const isStanceSlug = (raw: string): boolean => {
  const low = raw.trim().toLowerCase();
  return low.length > 0 && (low.startsWith("stance:") || COMPOSED_STANCE_IDS.has(low) ||
    low.includes("-stance") || low.includes("_stance") || low.endsWith("-form") || low.endsWith("_form"));
};
const normalizeStanceSlug = (raw: string): string => raw.trim().toLowerCase().replace(/^stance:/i, "").trim();
const stancesCanCoexist = (a: string, b: string): boolean => {
  if (a === b) return false;
  if (COEXISTING_STANCE_PAIRS[a]?.includes(b) || COEXISTING_STANCE_PAIRS[b]?.includes(a)) return true;
  return COMPOSED_STANCE_IDS.has(a) && COMPOSED_STANCE_IDS.has(b);
};
function resolveUntilMs(rowTMs: number, rawUntil: number | undefined, defaultDurMs: number): number {
  if (rawUntil !== undefined && Number.isFinite(rawUntil)) return rawUntil < 0 ? Infinity : rawUntil > 0 ? rawUntil : rowTMs + defaultDurMs;
  return defaultDurMs === Infinity ? Infinity : rowTMs + defaultDurMs;
}
function parseRhythmValue(name: string, val0: number | undefined): FightRhythmState {
  if (name === "composed" || (val0 !== undefined && Math.round(val0) === 2)) return "composed";
  if (name === "pressing" || (val0 !== undefined && Math.round(val0) === 1)) return "pressing";
  return "neutral";
}
function resolveCounterMeta(rawName: string): CounterMeta | null {
  const low = rawName.trim().toLowerCase();
  if (COUNTER_CAP_MAP[low] !== undefined) return COUNTER_CAP_MAP[low]!;
  if (low.includes("bell") && low.includes("toll")) return COUNTER_CAP_MAP["tolls"] ?? null;
  if (low.includes("stagnat")) return COUNTER_CAP_MAP["stagnation"] ?? null;
  if (low.includes("plumage")) return COUNTER_CAP_MAP["plumage"] ?? null;
  return null;
}

/** Pure deterministic E12 / E14 / E15 / E16 HUD telegraph derivation for one side at `tMs`. */
export function computeSideTelegraphs(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
  hpRatioOverride?: number,
): SideTelegraphState {
  const look = side === "A" ? playback?.side_a : playback?.side_b;
  const hints = readFighterTelegraphHints(look);
  const rows = playback?.log_rows ?? [];
  const hpMax = look !== undefined && look.hp_max > 0 ? look.hp_max : 100;

  let hpRatio = hpRatioOverride;
  if (hpRatio === undefined) {
    if (playback !== null) {
      const tracker = new CombatRowTracker();
      tracker.replayToTime(playback, tMs);
      hpRatio = Math.min(1, Math.max(0, tracker.getSide(side).hp / Math.max(1, hpMax)));
    } else {
      hpRatio = 1;
    }
  } else {
    hpRatio = Math.min(1, Math.max(0, hpRatio));
  }

  // Whole-fight scan for build-level hints (thresholds, future refusal, dipper, soul visibility, bind-the-flame).
  const notchBucket = new Map<number, number>();
  const rawHintNotches = hints.threshold_notches;
  const hintNotches: readonly number[] =
    rawHintNotches === null || rawHintNotches === undefined
      ? []
      : isFiniteNumberArray(rawHintNotches)
        ? rawHintNotches
        : "hp" in rawHintNotches && rawHintNotches.hp !== null && rawHintNotches.hp !== undefined
          ? rawHintNotches.hp
          : [];
  for (const v of hintNotches) addNotch(notchBucket, v);

  let hasFutureRefusal = false;
  let refusalSource = hints.death_refusal_source?.trim() ?? "";
  let hasDipper = hints.has_dipper === true;
  let hasSoulRowForSide = false;
  let hasBindFlame = false;
  let hasLampFlares = false;

  for (const row of rows) {
    const actor: "A" | "B" = row.side === "B" ? "B" : "A";
    const target: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actor === "A" ? "B" : "A";
    const nameLow = row.name.trim().toLowerCase();
    if (row.kind === "soul" && (actor === side || target === side)) hasSoulRowForSide = true;
    if (actor !== side) continue;
    if (isRefusedDeathRow(row)) {
      hasFutureRefusal = true;
      if (refusalSource.length === 0) refusalSource = "Death Refusal";
    } else if (refusalSource.length === 0 && matchesRefusalKeyword(nameLow)) {
      refusalSource = prettySlug(row.name);
    }
    if (isDipperToken(nameLow)) hasDipper = true;
    if (nameLow.includes("bind-the-flame") || nameLow.includes("bind_the_flame")) hasBindFlame = true;
    if (nameLow.includes("the-lamp-flares") || nameLow.includes("lamp_flares")) hasLampFlares = true;
    if (nameLow.includes("bell") || nameLow.includes("toll")) { addNotch(notchBucket, 0.75); addNotch(notchBucket, 0.5); addNotch(notchBucket, 0.25); }
    if (nameLow.includes("granary") || nameLow.includes("blood-debt") || nameLow.includes("s2a-a11") || nameLow.includes("ash-rebirth")) { addNotch(notchBucket, 0.5); addNotch(notchBucket, 0.4); addNotch(notchBucket, 0.2); }
    if (nameLow.includes("tide") || nameLow.includes("still-moon") || nameLow.includes("deep-lake") || nameLow.includes("brimming")) addNotch(notchBucket, 0.5);
  }
  const soulVisible = hints.has_soul_art === true || hasSoulRowForSide;
  if (soulVisible) addNotch(notchBucket, 0.5);

  // Prefix scan up to tMs for live combat state.
  let refusalSpent = false;
  let dipperStars = 0;
  let dipperLost = false;
  const armedEmpowers = new Map<string, { readonly artId: string; readonly count: number }>();
  const counterStacks = new Map<string, { readonly meta: CounterMeta; batches: CounterBatch[] }>();
  let batchSeq = 0;
  const counterLatest = new Map<string, { readonly meta: CounterMeta; readonly cur: number; readonly untilMs: number }>();
  let hasRhythmSignal = false;
  let explicitRhythm: FightRhythmState = "neutral";
  let lastPressingOrArtMs = -1;
  let hasMovementPressing = false;
  let sideDown = false;
  const activeStances: string[] = [];
  let bindMode: "wall" | "fuse" | null = null;
  let heldRestUntilMs = -1;
  let silenceUntilMs = -1;
  let soulDmgTaken = 0;
  const activeWardNames = new Map<string, { readonly name: string; readonly untilMs: number }>();

  const prefixRows = rows.filter((r) => r.t_ms <= tMs).sort((a, b) => a.t_ms - b.t_ms || a.index - b.index);
  for (const row of prefixRows) {
    const actor: "A" | "B" = row.side === "B" ? "B" : "A";
    const target: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actor === "A" ? "B" : "A";
    const kind = row.kind.trim().toLowerCase();
    const nameLow = row.name.trim().toLowerCase();

    if (actor === side) {
      if (isRefusedDeathRow(row)) refusalSpent = true;
      if (isRealKoRow(row)) sideDown = true;
      if (kind === "art" || kind === "hit" || kind === "soul" || kind === "pb_start") {
        lastPressingOrArtMs = Math.max(lastPressingOrArtMs, row.t_ms);
      }
      if (kind === "rhythm") {
        hasRhythmSignal = true;
        explicitRhythm = parseRhythmValue(nameLow, row.values[0]);
        hasMovementPressing = false;
        if (explicitRhythm === "pressing") lastPressingOrArtMs = Math.max(lastPressingOrArtMs, row.t_ms);
      } else if (kind === "movement" && (nameLow === "pressing" || nameLow === "composed" || nameLow === "neutral")) {
        hasRhythmSignal = true;
        explicitRhythm = nameLow;
        hasMovementPressing = nameLow === "pressing";
        if (nameLow === "pressing") lastPressingOrArtMs = Math.max(lastPressingOrArtMs, row.t_ms);
      }

      if (isDipperToken(nameLow)) {
        hasDipper = true;
        if (nameLow === "handle-clear" || nameLow === "handle-east-done") dipperStars = 0;
        else if (nameLow === "handle-lost" || nameLow === "handle_lost") dipperLost = true;
        else if (nameLow === "handle-star") dipperStars = Math.min(7, dipperStars + Math.max(1, Math.round(row.values[0] ?? 1)));
        else if (kind === "step") dipperStars = Math.min(7, Math.max(0, row.values[0] !== undefined && Number.isFinite(row.values[0]) ? Math.round(row.values[0]) : dipperStars + 1));
        else if (kind === "stacks" || kind === "status" || kind === "meter") {
          const v = row.values[0] !== undefined && Number.isFinite(row.values[0]) ? Math.round(row.values[0]) : 1;
          dipperStars = kind === "stacks" ? Math.min(7, Math.max(0, dipperStars + v)) : Math.min(7, Math.max(0, v));
        }
      }

      if (kind === "empower") {
        const artId = row.name.trim() || "empower";
        armedEmpowers.set(artId, { artId, count: (armedEmpowers.get(artId)?.count ?? 0) + 1 });
      } else if ((kind === "effect" || kind === "status") && EMPOWER_EFFECT_TO_ART[nameLow] !== undefined) {
        const artId = EMPOWER_EFFECT_TO_ART[nameLow]!;
        armedEmpowers.set(artId, { artId, count: (armedEmpowers.get(artId)?.count ?? 0) + 1 });
      } else if ((kind === "art" || kind === "hit") && armedEmpowers.size > 0) {
        armedEmpowers.clear();
      }

      if (nameLow === "bind-the-flame-fuse" || nameLow === "seal_fuse" || (nameLow.includes("bind-the-flame") && nameLow.includes("fuse"))) bindMode = "fuse";
      else if (nameLow === "bind-the-flame-wall" || nameLow === "seal_wall" || (nameLow.includes("bind-the-flame") && nameLow.includes("wall"))) bindMode = "wall";

      if ((kind === "art" || kind === "status" || kind === "effect") && isStanceSlug(nameLow)) {
        const slug = normalizeStanceSlug(nameLow);
        if (!activeStances.includes(slug)) {
          if (activeStances.length === 0) activeStances.push(slug);
          else if (activeStances.length === 1 && stancesCanCoexist(activeStances[0]!, slug)) activeStances.push(slug);
          else if (activeStances.length >= 2 && stancesCanCoexist(activeStances[1]!, slug)) { activeStances.shift(); activeStances.push(slug); }
          else activeStances.splice(0, activeStances.length, slug);
        }
      }

      if (kind === "tal_ward") {
        activeWardNames.set(nameLow || `tal:${row.index}`, { name: row.name || "cast", untilMs: resolveUntilMs(row.t_ms, row.values[1], Infinity) });
      } else if (kind === "effect" && (nameLow === "ward_raise" || nameLow.startsWith("ward_raise:"))) {
        const tag = parseWardRaiseTag(row.name) || nameLow;
        if ((row.values[0] ?? 0) > 0) activeWardNames.set(tag, { name: tag, untilMs: resolveUntilMs(row.t_ms, row.values[1], Infinity) });
        else activeWardNames.delete(tag);
      }

      if ((kind === "step" || kind === "meter") && !isDipperToken(nameLow)) {
        const meta = resolveCounterMeta(nameLow);
        if (meta !== null) counterLatest.set(meta.id, { meta, cur: Math.max(0, Math.round(row.values[0] ?? 1)), untilMs: Infinity });
      }
    }

    const statusTarget: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actor;
    if (kind === "soul" && target === side) soulDmgTaken += Math.max(0, row.values[0] ?? 0);
    if (statusTarget !== side) continue;

    if (kind === "status" || kind === "effect") {
      if (nameLow === "held_rest" || nameLow === "held-rest") heldRestUntilMs = Math.max(heldRestUntilMs, resolveUntilMs(row.t_ms, row.values[1], HELD_REST_DEFAULT_MS));
      else if (nameLow === "silence" || nameLow === "silenced" || nameLow === "sealed" || nameLow.includes("sealed_meridian") || nameLow.includes("sealed-meridian")) {
        silenceUntilMs = Math.max(silenceUntilMs, resolveUntilMs(row.t_ms, row.values[1], 5000));
      }
    }
    if (kind === "stacks" && !isDipperToken(nameLow)) {
      const meta = resolveCounterMeta(nameLow);
      if (meta !== null) {
        const entry = counterStacks.get(meta.id) ?? { meta, batches: [] };
        const isDebuff =
          row.values[2] !== undefined && Number.isFinite(row.values[2])
            ? row.values[2] < 0.5
            : actor !== statusTarget || DEBUFF_COUNTER_IDS.has(meta.id);
        entry.batches.push({
          n: Math.max(0, Math.round(row.values[0] ?? 1)),
          untilMs: resolveUntilMs(row.t_ms, row.values[1], Infinity),
          isDebuff,
          seq: batchSeq++,
        });
        counterStacks.set(meta.id, entry);
      }
    } else if (kind === "status" && !isDipperToken(nameLow)) {
      const meta = resolveCounterMeta(nameLow);
      if (meta !== null) counterLatest.set(meta.id, { meta, cur: Math.max(0, Math.round(row.values[0] ?? 1)), untilMs: resolveUntilMs(row.t_ms, row.values[1], Infinity) });
    } else if (kind === "cleanse") {
      if (nameLow.length === 0) {
        let left = Math.max(1, Math.round(row.values[0] ?? 1));
        const activeDebuffs: CounterBatch[] = [];
        for (const entry of counterStacks.values()) {
          for (const batch of entry.batches) {
            if (batch.isDebuff && batch.n > 0 && batch.untilMs >= row.t_ms) activeDebuffs.push(batch);
          }
        }
        activeDebuffs.sort((a, b) => (a.untilMs !== b.untilMs ? a.untilMs - b.untilMs : a.seq - b.seq));
        for (const batch of activeDebuffs) {
          if (left <= 0) break;
          const take = Math.min(left, batch.n);
          batch.n -= take;
          left -= take;
        }
      } else {
        if (nameLow.includes("silence") || nameLow.includes("seal")) silenceUntilMs = -1;
        const meta = resolveCounterMeta(nameLow);
        if (meta !== null) { counterStacks.delete(meta.id); counterLatest.delete(meta.id); }
      }
    }
  }

  const deathRefusal: DeathRefusalState = refusalSpent ? "spent" : refusalSource.length > 0 || hasFutureRefusal ? "armed" : "none";
  const slots: TelegraphSlot[] = [];
  if (hasDipper) {
    const stars = Math.min(7, Math.max(0, dipperStars));
    slots.push({ kind: "dipper", key: "dipper", stars, maxStars: 7, nearCashout: stars >= 6 && !dipperLost, eastReady: stars >= 7 && !dipperLost, lost: dipperLost, pulseGold: stars >= 6 && !dipperLost });
  }
  for (const emp of armedEmpowers.values()) {
    if (slots.length >= MAX_TELEGRAPH_SLOTS) break;
    slots.push({ kind: "empower", key: `empower:${emp.artId}`, artId: emp.artId, label: prettySlug(emp.artId), count: emp.count });
  }

  const counterMap = new Map<string, { readonly meta: CounterMeta; readonly cur: number }>();
  for (const [id, entry] of counterStacks.entries()) {
    const total = entry.batches.reduce((acc, b) => (tMs <= b.untilMs ? acc + b.n : acc), 0);
    if (total > 0) counterMap.set(id, { meta: entry.meta, cur: total });
  }
  for (const [id, entry] of counterLatest.entries()) {
    if (tMs <= entry.untilMs && entry.cur > 0) counterMap.set(id, { meta: entry.meta, cur: Math.max(counterMap.get(id)?.cur ?? 0, entry.cur) });
  }
  const counterSlots: CounterTelegraphSlot[] = Array.from(counterMap.values()).map(({ meta, cur }) => {
    const nearCashout = meta.cap > 1 && cur >= meta.cap - 1 && cur < meta.cap;
    const ready = cur >= meta.cap;
    return { kind: "counter", key: `counter:${meta.id}`, id: meta.id, label: meta.label, cur, cap: meta.cap, nearCashout, ready, pulseGold: nearCashout || ready };
  });
  counterSlots.sort((a, b) => {
    const pa = a.nearCashout ? 2 : a.ready ? 1 : 0;
    const pb = b.nearCashout ? 2 : b.ready ? 1 : 0;
    if (pa !== pb) return pb - pa;
    const ra = a.cur / Math.max(1, a.cap);
    const rb = b.cur / Math.max(1, b.cap);
    return Math.abs(ra - rb) > 1e-6 ? rb - ra : a.id.localeCompare(b.id);
  });
  for (const cs of counterSlots) {
    if (slots.length >= MAX_TELEGRAPH_SLOTS) break;
    slots.push(cs);
  }

  const rhythm: FightRhythmState = sideDown
    ? "neutral"
    : hasRhythmSignal
      ? explicitRhythm === "pressing"
        ? !hasMovementPressing && lastPressingOrArtMs >= 0 && tMs - lastPressingOrArtMs >= COMPOSED_AFTER_MS
          ? "composed"
          : "pressing"
        : explicitRhythm
      : activeStances.some((st) => COMPOSED_STANCE_IDS.has(st))
        ? "composed"
        : "neutral";

  const modePills: FightModePill[] = [];
  const resolvedBindMode = bindMode ?? (hasBindFlame ? (hasLampFlares ? "fuse" : "wall") : null);
  if (resolvedBindMode === "wall") modePills.push({ id: "wall", label: "WALL" });
  else if (resolvedBindMode === "fuse") modePills.push({ id: "fuse", label: "FUSE" });
  if (heldRestUntilMs >= tMs) modePills.push({ id: "held_rest", label: "HELD REST +35% DR" });
  if (silenceUntilMs >= tMs) modePills.push({ id: "silence", label: "SILENCE" });

  const soulCur = Math.max(0, hpMax - soulDmgTaken);
  const soulRatio = Math.min(1, Math.max(0, soulCur / Math.max(1, hpMax)));
  const wardIntents: WardIntentKind[] = [];
  const pushIntent = (intent: WardIntentKind): void => { if (!wardIntents.includes(intent)) wardIntents.push(intent); };
  for (const rawHint of hints.ward_intents ?? []) if (rawHint.trim().length > 0) pushIntent(classifyWardIntentName(rawHint));
  for (const w of activeWardNames.values()) if (tMs <= w.untilMs) pushIntent(classifyWardIntentName(w.name));

  return {
    thresholdNotches: Array.from(notchBucket.entries()).sort((a, b) => a[0] - b[0]).map(([, val]) => val),
    deathRefusal,
    deathRefusalSource: refusalSource,
    slots,
    rhythm,
    stances: activeStances.slice(0, 2).map((s) => prettySlug(s)),
    modePills,
    soul: { visible: soulVisible, ratio: soulRatio, parityRatio: Math.min(hpRatio, soulRatio), cur: Math.round(soulCur), max: Math.round(hpMax) },
    wardIntents,
  };
}
