/**
 * Pure resolution, viewport metric, status extraction, and timeline helpers for
 * `LivingStageController` (keeps `living_stage_controller.ts` strictly `<= 600` LOC).
 */

import type { FightPlaybackView, FighterLookDto } from "@ttd/bridge-types";
import { CombatRowTracker } from "../../../audio/combat_row_state.js";
import type { FighterLook } from "../fighter_visual.js";
import { PORTRAIT_CARD_Z } from "../fight_stage_layout.js";
import type { StatusAuraState } from "../persistent_layer.js";
import type { FighterRegistry, NormalizedFighterEntry } from "./fighter_registry.js";
import type { FormationDiagramNode, FormationFireEvent } from "./formation_ring_fx.js";
import { clamp01, type BodyStatusStrengths } from "./living_gpu_helpers.js";

export const LOGICAL_STAGE_H = 443;
export const FOOT_INSET_X_1920 = 330;
export const DEFEAT_SETTLE_SEC = 0.65;

export interface StageViewportInput {
  readonly stageW: number;
  readonly stageH: number;
  readonly visibleHalfX: number;
  readonly visibleHalfY: number;
  readonly cameraDist: number;
  readonly flankOffsetX: number;
  readonly sideBaseY: number;
  readonly cardScale: number;
}

export interface ComputedStageWorldMetrics {
  readonly footXA: number;
  readonly footXB: number;
  readonly groundY: number;
  readonly stageScale: number;
  readonly worldPerPx: number;
}

/** Forward-compatible extension of `FighterLookDto` for optional living fields added by Lane R1. */
export type ExtendedFighterLookDto = FighterLookDto & {
  readonly cast_key?: string | null;
  readonly gender?: string | null;
  readonly is_beast?: boolean | null;
  readonly species?: string | null;
  readonly boss_id?: string | null;
  readonly is_tribulation?: boolean | null;
  readonly is_player?: boolean | null;
  readonly fighter_preset?: string | null;
  readonly weapon_type?: string | null;
  readonly root_elements?: readonly string[] | null;
  readonly ward_style_hint?: string | null;
};

const BLADE_ARCHETYPES: ReadonlySet<string> = new Set([
  "single_slash",
  "cross_x_cleave",
  "crescent_wave",
  "triple_flurry",
  "spear_pierce",
  "sword_rain_barrage",
  "giant_descending_blade",
]);

/** Returns true when a combat art archetype uses `FlyingWeaponFx` (*ngự kiếm*). */
export function isBladeArchetype(archetype: string): boolean {
  return BLADE_ARCHETYPES.has(archetype.trim().toLowerCase());
}

/** Pure KO defeat settle step (`0..1` over `0.65 s`, instant `1.0` in `reducedMotion`, `0.0` when alive). */
export function stepDefeatSettle(
  current: number,
  defeated: boolean,
  dtSeconds: number,
  reducedMotion: boolean,
): number {
  if (!defeated) return 0;
  if (reducedMotion) return 1;
  return clamp01(current + Math.max(dtSeconds, 0) / DEFEAT_SETTLE_SEC);
}

/** Extracts the 5 shader-rendered on-body status strengths (`0..1`) from v2 `StatusAuraState[]`. */
export function extractBodyStatusStrengths(
  statuses: readonly StatusAuraState[],
  side: "A" | "B",
): BodyStatusStrengths {
  let burn = 0;
  let frost = 0;
  let poison = 0;
  let bound = 0;
  let soul = 0;
  for (const st of statuses) {
    if (st.side !== side) continue;
    const k = st.key.trim().toLowerCase();
    const u = st.textureUrl.toLowerCase();
    const inten = clamp01(st.intensity);
    if (k.includes("burn") || k.includes("ignite") || k.includes("scorch") || u.includes("burn")) {
      burn = Math.max(burn, inten);
    } else if (k.includes("frost") || k.includes("chill") || k.includes("freeze") || k.includes("slow") || u.includes("frost")) {
      frost = Math.max(frost, inten);
    } else if (k.includes("poison") || k.includes("venom") || k.includes("rot") || u.includes("poison")) {
      poison = Math.max(poison, inten);
    } else if (k.includes("bound") || k.includes("bind") || k.includes("seal") || k.includes("stun") || k.includes("silence") || u.includes("sealed")) {
      bound = Math.max(bound, inten);
    } else if (k.includes("soul") || k.includes("curse") || k.includes("fear") || k.includes("wither") || u.includes("curse")) {
      soul = Math.max(soul, inten);
    }
  }
  return { burn, frost, poison, bound, soul_slip: soul };
}

function slugifyLookup(raw: string): string {
  return raw
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/đ/g, "d")
    .replace(/Đ/g, "D")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

/** Converts a wire `FighterLookDto` into the renderer's `FighterLook`. */
export function buildFighterLookFromDto(
  dto: ExtendedFighterLookDto | undefined,
  side: "A" | "B",
  isTrib: boolean,
  phase: 1 | 2,
): FighterLook {
  const isTribSide = side === "B" && (isTrib || dto?.is_tribulation === true);
  const isBeast = dto?.is_beast === true;
  return {
    side,
    name: dto?.name ?? (side === "A" ? "Cultivator A" : "Cultivator B"),
    realmIndex: dto?.realm_index ?? 0,
    element: dto?.element ?? (side === "A" ? "metal" : "fire"),
    portraitPath: dto?.portrait_path ?? null,
    entityId: dto?.person_id ?? null,
    kind: isTribSide ? "tribulation" : isBeast ? "beast" : undefined,
    phase: isTribSide ? phase : undefined,
    castKey: dto?.cast_key ?? null,
    gender: dto?.gender ?? null,
    isBeast: dto?.is_beast ?? undefined,
    species: dto?.species ?? null,
    bossId: dto?.boss_id ?? null,
    isTribulation: dto?.is_tribulation ?? isTribSide,
    isPlayer: dto?.is_player ?? undefined,
    fighterPreset: dto?.fighter_preset ?? null,
    weaponType: dto?.weapon_type ?? null,
    rootElements: dto?.root_elements ?? undefined,
    wardStyleHint: dto?.ward_style_hint ?? null,
  };
}

/** Resolves a tribulation boss or spirit-beast key for `look` if present in `reg`. */
export function resolveBossKeyForLook(reg: FighterRegistry, look: FighterLook): string | null {
  const isTrib = look.isTribulation === true || look.kind === "tribulation";
  const opts = { isTribulation: isTrib, bossId: look.bossId };
  const directCandidates = [look.bossId, look.species, look.castKey, look.entityId, look.portraitPath];
  for (const c of directCandidates) {
    if (c !== null && c !== undefined && c.trim().length > 0 && reg.hasBoss(c)) {
      return reg.resolveBossKey([c], opts);
    }
  }
  const isExplicitBoss =
    isTrib ||
    look.isBeast === true ||
    look.kind === "beast";
  if (!isExplicitBoss) return null;
  return reg.resolveBossKey([...directCandidates, look.name], opts);
}

/** Resolves a style-strict living cultivator entry (direct key or D7 player preset). */
export function resolveLivingEntryForLook(
  reg: FighterRegistry,
  look: FighterLook,
  styleName: "painted" | "chibi",
  side: "A" | "B",
): NormalizedFighterEntry | null {
  const candidates = [look.castKey, look.entityId, look.portraitPath, slugifyLookup(look.name)];
  for (const c of candidates) {
    if (c !== null && c !== undefined && c.trim().length > 0 && reg.hasFighter(c, styleName)) {
      return reg.getFighterEntry(c, styleName);
    }
  }
  const hasPreset =
    look.fighterPreset !== null &&
    look.fighterPreset !== undefined &&
    look.fighterPreset.trim().length > 0;
  if (hasPreset || (side === "A" && look.isPlayer === true)) {
    return reg.resolvePlayerPreset(look.fighterPreset, styleName);
  }
  return null;
}

/**
 * Perspective parallax scale converting coordinates & sizes authored on `refZ` (`PORTRAIT_CARD_Z = 0.25`)
 * onto depth plane `zMesh` so both project to the exact same screen pixel through `PerspectiveCamera(0, 0, cameraDist)`.
 */
export function perspectiveScale(
  cameraDist: number | undefined,
  zMesh: number,
  refZ = PORTRAIT_CARD_Z,
): number {
  if (
    cameraDist === undefined ||
    !Number.isFinite(cameraDist) ||
    cameraDist <= refZ + 0.25 ||
    cameraDist <= zMesh + 0.1
  ) {
    return 1;
  }
  return (cameraDist - zMesh) / (cameraDist - refZ);
}

/** Maps stage pixel dimensions and camera distance onto exact z=0.25 world foot coordinates. */
export function computeStageWorldMetrics(vp: StageViewportInput): ComputedStageWorldMetrics {
  const depthScale = vp.cameraDist > PORTRAIT_CARD_Z + 0.5 ? (vp.cameraDist - PORTRAIT_CARD_Z) / vp.cameraDist : 1;
  const effHalfX = vp.visibleHalfX * depthScale;
  const effHalfY = vp.visibleHalfY * depthScale;
  const worldPerPx = (2 * effHalfY) / Math.max(vp.stageH, 1);
  const stageScale = vp.stageH >= 400 ? 1.0 : Math.min(1.0, Math.max(0.42, vp.stageH / LOGICAL_STAGE_H));
  const insetPx = Math.min(340, Math.max(130, vp.stageW * (FOOT_INSET_X_1920 / 1920)));
  const groundInsetPx = Math.max(24, vp.stageH * 0.08);
  return {
    footXA: -effHalfX + insetPx * worldPerPx,
    footXB: effHalfX - insetPx * worldPerPx,
    groundY: -effHalfY + groundInsetPx * worldPerPx,
    stageScale,
    worldPerPx,
  };
}

/** Scans playback `log_rows` up to `tMs` for deterministic `FormationRingFx` firing pulses matched by art slot. */
export function collectRingFireEvents(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
  nodes?: readonly FormationDiagramNode[],
): FormationFireEvent[] {
  const out: FormationFireEvent[] = [];
  if (nodes === undefined || nodes.length === 0) return out;
  const artToNode = new Map<string, number>();
  for (let i = 0; i < nodes.length; i += 1) {
    const nd = nodes[i]!;
    const rawArt = nd.artId?.trim().toLowerCase() ?? "";
    if (rawArt.length === 0) continue;
    const nodeId = nd.n ?? (nd.slotIndex !== undefined ? nd.slotIndex + 1 : i + 1);
    if (!artToNode.has(rawArt)) artToNode.set(rawArt, nodeId);
  }
  if (artToNode.size === 0) return out;

  for (const row of playback?.log_rows ?? []) {
    if (row.t_ms > tMs) break;
    if ((row.side === "B" ? "B" : "A") !== side) continue;
    if (row.kind !== "art" && row.kind !== "talisman") continue;
    const key = row.name.trim().toLowerCase();
    if (key.length === 0) continue;
    const matched = artToNode.get(key);
    if (matched !== undefined) out.push({ time: row.t_ms / 1000, node: matched });
  }
  return out;
}

export interface SideWardTimelineInfo {
  readonly raisedAt: number;
  readonly struckAt: number;
  readonly brokenAt: number;
  readonly wardKey: string | null;
}

/** Derives real `raisedAt`, `struckAt`, and `brokenAt` timestamps (in seconds) from `playback.log_rows` up to `tMs`. */
export function scanWardTimelineForSide(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
): SideWardTimelineInfo {
  const tracker = new CombatRowTracker();
  if (playback !== null) tracker.reset(playback);
  let raisedAt = -1;
  let struckAt = -1;
  let brokenAt = -1;
  let wardKey: string | null = null;
  for (const row of playback?.log_rows ?? []) {
    if (row.t_ms > tMs) break;
    const actorSide: "A" | "B" = row.side === "B" ? "B" : "A";
    const targetSide: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : (actorSide === "A" ? "B" : "A");
    const rowT = row.t_ms / 1000;
    const lowName = row.name.trim().toLowerCase();
    if (row.kind === "tal_ward") {
      tracker.applyTalWard(actorSide, row.name, row.values[0] ?? 0, row.values[1], row.t_ms);
      if (actorSide === side) {
        raisedAt = rowT;
        brokenAt = -1;
        if (row.name.length > 0) wardKey = row.name;
      }
    } else if (row.kind === "effect" && lowName.startsWith("ward_raise")) {
      const wasEmpty = tracker.getSide(actorSide).wardLeft <= 1e-6;
      const res = tracker.applyWardRaise(actorSide, row);
      if (actorSide === side) {
        if (res.freshRaise || wasEmpty || raisedAt < 0) {
          raisedAt = rowT;
          brokenAt = -1;
          wardKey = res.wardId.length > 0 ? res.wardId : null;
        } else if (res.wardId.length > 0) {
          wardKey = res.wardId;
        }
      }
    } else if (
      row.kind === "ward_break" ||
      row.kind === "ward_shatter" ||
      (row.kind === "effect" && (lowName.startsWith("ward_break") || lowName.startsWith("ward_shatter")))
    ) {
      const breakSide: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : actorSide;
      if (breakSide === side) {
        brokenAt = rowT;
        struckAt = rowT;
      }
    } else if (row.kind === "hit") {
      const outcome = tracker.consumeHitWard(targetSide, row);
      if (targetSide === side) {
        if (outcome.event === "shatter") {
          brokenAt = rowT;
          struckAt = rowT;
        } else if (outcome.event === "absorb") {
          struckAt = rowT;
        }
      }
    }
  }
  return { raisedAt, struckAt, brokenAt, wardKey };
}
