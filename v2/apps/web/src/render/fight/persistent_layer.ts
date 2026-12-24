/**
 * Persistent & combat-juice state contracts:
 * - active status auras (`assets/vfx/status_auras/aura_*.webp`)
 * - ward mandalas (`vfx_ward_mandala` shader + crack/absorb/shatter)
 * - 8 companion strikes (`assets/vfx/companions/comp_*.webp`)
 * - chains/ambient motes
 * - `Composed` / `Pressing` / `Neutral` stance badges
 * - floating damage numbers (projected for razor-sharp DOM rendering)
 * - KO climax trigger
 */

import type { FighterAnchorName, Vec2 } from "./fighter_visual.js";
import { COMPANION_TEXTURE_PATHS, STATUS_AURA_PATHS, WARD_SHELL_PATHS } from "./archetypes.js";

/** Stance badge matching `fight_vfx_layer.gd` `sync_stance_state`. */
export type FighterStance = "composed" | "pressing" | "neutral";

/** One active lingering ward barrier rendered via `vfx_ward_mandala`. */
export interface WardVisualState {
  readonly side: "A" | "B";
  readonly active: boolean;
  readonly ratio: number;
  readonly style: string;
  readonly textureUrl: string;
  readonly crackLevel: number;
  readonly absorbPulse: number;
  readonly shatterProgress: number;
  readonly hitUv: readonly [number, number];
  readonly rippleProgress: number;
  readonly rippleStrength: number;
}

/** One active lingering status aura icon/ring on a fighter. */
export interface StatusAuraState {
  readonly side: "A" | "B";
  readonly key: string;
  readonly textureUrl: string;
  readonly intensity: number;
}

/** One companion spirit-beast strike graphic. */
export interface CompanionStrikeState {
  readonly side: "A" | "B";
  readonly companionKey: string;
  readonly textureUrl: string;
  readonly progress: number;
  readonly x: number;
  readonly y: number;
}

/** Projected floating damage/heal/status text entry consumed by `FightScreen` DOM overlay. */
export interface FloatingDamageNumber {
  readonly id: number;
  readonly side: "A" | "B";
  readonly text: string;
  readonly kind: "damage" | "crit" | "heal" | "evade" | "ward" | "status" | "ko";
  readonly screenX01: number;
  readonly screenY01: number;
  readonly opacity: number;
  readonly scale: number;
}

/** Resolves the stance badge from HP/Qi momentum across the fight timeline. */
export function resolveFighterStance(
  hpRatio: number,
  qiRatio: number,
  dealtRecent: number,
  takenRecent: number,
): FighterStance {
  if (dealtRecent > takenRecent * 1.15 && qiRatio >= 0.35) {
    return "pressing";
  }
  if (hpRatio >= 0.55 && takenRecent <= dealtRecent * 1.1) {
    return "composed";
  }
  return "neutral";
}

/** Maps a status name to one of the 8 real status aura textures (`assets/vfx/status_auras/`). */
export function resolveStatusAuraUrl(statusName: string): string {
  const s = statusName.trim().toLowerCase();
  if (s.includes("burn") || s.includes("hoa") || s.includes("ignite")) return STATUS_AURA_PATHS["burn"] ?? "";
  if (s.includes("bleed") || s.includes("huyet") || s.includes("wound")) return STATUS_AURA_PATHS["bleed"] ?? "";
  if (s.includes("frost") || s.includes("ice") || s.includes("cold") || s.includes("freeze")) return STATUS_AURA_PATHS["frost"] ?? "";
  if (s.includes("poison") || s.includes("doc") || s.includes("venom")) return STATUS_AURA_PATHS["poison"] ?? "";
  if (s.includes("seal") || s.includes("bind") || s.includes("stun") || s.includes("silence")) return STATUS_AURA_PATHS["sealed"] ?? "";
  if (s.includes("regen") || s.includes("heal") || s.includes("vital")) return STATUS_AURA_PATHS["regen"] ?? "";
  if (s.includes("curse") || s.includes("hex") || s.includes("shadow") || s.includes("wither") || s.includes("rot") || s.includes("stagnat") || s.includes("sunder") || s.includes("expose") || s.includes("heavy") || s.includes("slow")) return STATUS_AURA_PATHS["curse"] ?? "";
  if (s.includes("empower") || s.includes("buff") || s.includes("haste") || s.includes("might") || s.includes("surge") || s.includes("focus") || s.includes("ward") || s.includes("shield")) return STATUS_AURA_PATHS["empowered"] ?? "";
  return "";
}

/** Maps a ward style slug to one of the 10 real ward shell textures. */
export function resolveWardShellUrl(style: string): string {
  const key = style.trim().toLowerCase();
  return WARD_SHELL_PATHS[key] ?? WARD_SHELL_PATHS["porcelain"] ?? "/assets/vfx/wards/ward_spirit_barrier.webp";
}

/** Maps a companion key to one of the 8 real companion strike textures. */
export function resolveCompanionUrl(key: string): string {
  const clean = key.trim().toLowerCase();
  if (clean in COMPANION_TEXTURE_PATHS) {
    return COMPANION_TEXTURE_PATHS[clean] ?? "";
  }
  const entries = Object.values(COMPANION_TEXTURE_PATHS);
  const hash = clean.split("").reduce((acc, ch) => acc + ch.charCodeAt(0), 0);
  return entries[hash % entries.length] ?? "/assets/vfx/companions/comp_dragon_claw.webp";
}

/** Projects a Duel Scroll plane coordinate (`worldZ = 0`) to normalized `[0..1]` overlay coords. */
export function projectWorldToScreen01(
  worldPos: Vec2,
  halfSpanX: number,
  halfSpanY: number,
): { readonly x01: number; readonly y01: number } {
  return {
    x01: Math.min(0.96, Math.max(0.04, 0.5 + worldPos.x / Math.max(halfSpanX * 2, 1))),
    y01: Math.min(0.92, Math.max(0.06, 0.5 - worldPos.y / Math.max(halfSpanY * 2, 1))),
  };
}

/** Convenience anchor offset generator for floating numbers when fighters move. */
export function floatingAnchorFor(kind: FloatingDamageNumber["kind"]): FighterAnchorName {
  return kind === "ko" || kind === "status" ? "head" : "chest";
}
