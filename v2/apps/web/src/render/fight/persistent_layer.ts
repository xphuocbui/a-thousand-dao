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
import type { Rgb } from "./palette.js";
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
  readonly tintRgb: Rgb;
  readonly coreRgb: Rgb;
  readonly rotationRadPerSec: number;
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

/** Exact v1-parity status ID map (`fight_vfx_layer.gd:10949-10971` + `combat_engine.json`). */
const EXACT_STATUS_AURA_KEYS: Readonly<Record<string, string>> = {
  burn: "burn",
  ghost_fire: "burn",
  bleed: "bleed",
  frost: "frost",
  slowed_time: "frost",
  poison: "poison",
  corpse_rot: "poison",
  sealed: "sealed",
  sealed_bound: "sealed",
  sealed_meridian: "sealed",
  sealed_qi: "sealed",
  silence: "sealed",
  bound: "sealed",
  stagnation: "sealed",
  sundered: "sealed",
  curse: "curse",
  shadow_curse: "curse",
  afraid: "curse",
  slackened_soul: "curse",
  withering: "curse",
  regen: "regen",
  regen_vitality: "regen",
  empowered: "empowered",
  leaking_ward: "",
};

/** Maps a status name to one of the 8 real status aura textures (`assets/vfx/status_auras/`). */
export function resolveStatusAuraUrl(statusName: string): string {
  const s = statusName.trim().toLowerCase().replace(/[-\s]+/g, "_");
  if (s.length === 0) return "";
  if (s in EXACT_STATUS_AURA_KEYS) {
    const mapped = EXACT_STATUS_AURA_KEYS[s] ?? "";
    return mapped.length > 0 ? (STATUS_AURA_PATHS[mapped] ?? "") : "";
  }
  if (s.includes("burn") || s.includes("ignite") || s.includes("scorch") || s.includes("fire") || s.includes("hoa") || s.includes("flame")) return STATUS_AURA_PATHS["burn"] ?? "";
  if (s.includes("bleed") || s.includes("hemorrhage") || s.includes("rend") || s.includes("huyet") || s.includes("blood") || s.includes("wound")) return STATUS_AURA_PATHS["bleed"] ?? "";
  if (s.includes("frost") || s.includes("chill") || s.includes("freeze") || s.includes("rime") || s.includes("slow") || s.includes("cold") || s.includes("ice") || s.includes("bang")) return STATUS_AURA_PATHS["frost"] ?? "";
  if (s.includes("poison") || s.includes("canker") || s.includes("blight") || s.includes("toxic") || s.includes("doc") || s.includes("venom") || s.includes("rot")) return STATUS_AURA_PATHS["poison"] ?? "";
  if (s.includes("shadow") || s.includes("afraid") || s.includes("heart_demon") || s.includes("curse") || s.includes("soul_shaken") || s.includes("slackened") || s.includes("dark") || s.includes("tam_ma") || s.includes("fear") || s.includes("wither") || s.includes("hex")) return STATUS_AURA_PATHS["curse"] ?? "";
  if (s.includes("silence") || s.includes("seal") || s.includes("bound") || s.includes("bind") || s.includes("stun") || s.includes("root") || s.includes("lock") || s.includes("stagnat") || s.includes("sunder")) return STATUS_AURA_PATHS["sealed"] ?? "";
  if (s.includes("empower") || s.includes("bank") || s.includes("pressing") || s.includes("surge") || s.includes("buff") || s.includes("haste") || s.includes("might") || s.includes("focus")) return STATUS_AURA_PATHS["empowered"] ?? "";
  if (s.includes("regen") || s.includes("heal") || s.includes("cleanse") || s.includes("composed") || s.includes("vital") || s.includes("hot")) return STATUS_AURA_PATHS["regen"] ?? "";
  return "";
}

/** The 5 statuses the `living_fighter` body shader paints itself. */
export type BodyStatusChannel = "burn" | "frost" | "poison" | "bound" | "soul_slip";

const BODY_STATUS_BY_TEXTURE: readonly (readonly [string, BodyStatusChannel | null])[] = [
  ["aura_burn", "burn"], ["aura_frost", "frost"], ["aura_poison", "poison"],
  ["aura_sealed", "bound"], ["aura_shadow_curse", "soul_slip"],
  ["aura_bleed", null], ["aura_regen", null], ["aura_empowered", null],
];

const BODY_STATUS_BY_KEYWORD: readonly (readonly [readonly string[], BodyStatusChannel])[] = [
  [["burn", "ignite", "scorch"], "burn"],
  [["frost", "chill", "freeze", "slow"], "frost"],
  [["poison", "venom", "rot"], "poison"],
  [["bound", "bind", "seal", "stun", "silence"], "bound"],
  [["soul", "curse", "fear", "wither"], "soul_slip"],
];

/**
 * Body-shader channel that renders `st`, or `null` when only its aura sprite shows it (bleed, regen, empowered).
 * The resolved aura texture decides; keywords are the fallback for statuses without one. Body strengths and
 * sprite suppression share this, so a status is always drawn exactly once.
 */
export function classifyBodyStatus(st: Pick<StatusAuraState, "key" | "textureUrl">): BodyStatusChannel | null {
  const url = st.textureUrl.toLowerCase();
  for (const [stem, channel] of BODY_STATUS_BY_TEXTURE) if (url.includes(stem)) return channel;
  const key = st.key.trim().toLowerCase();
  for (const [words, channel] of BODY_STATUS_BY_KEYWORD) if (words.some((w) => key.includes(w))) return channel;
  return null;
}

/** Maps a ward style slug to one of the 10 real ward shell textures. */
export function resolveWardShellUrl(style: string): string {
  const key = style.trim().toLowerCase();
  return WARD_SHELL_PATHS[key] ?? WARD_SHELL_PATHS["porcelain"] ?? "/assets/vfx/wards/ward_spirit_barrier.webp";
}

const COMPANION_KEY_KEYWORDS: readonly (readonly [string, readonly string[]])[] = [
  ["insect_swarm", [
    "insect", "swarm", "colony", "cicada", "scorpion", "bee", "wasp", "hornet",
    "centipede", "silkworm", "worm", "spider", "beetle", "scarab", "locust",
    "moth", "linh nga", "gnat", "leech", "bich_doc", "han_tam", "loi_cham", "thiet_khai",
    "huyet_sat", "xich_diem", "thon_linh", "u_anh",
  ]],
  ["dragon_claw", [
    "dragon", "wyrm", "serpent", "flood_dragon", "loong", "jiao", "water_dragon",
    "carp", "linh ngư", "linh lý", "linh giao", "giao",
  ]],
  ["phoenix_dive", [
    "phoenix", "luan", "loan", "fire_bird", "vermilion", "roc",
    "tieu_loan", "xich_quan", "tieu_vi", "wutong",
  ]],
  ["tiger_fang", [
    "tiger", "lynx", "lion", "leopard", "white_tiger", "bach_ho",
    "tiem_anh", "jade_tiger", "linh hổ", "linh miêu",
  ]],
  ["wolf_frost_lunge", [
    "wolf", "hound", "frost_wolf", "han_tich", "bat_phe", "tuyết lang", "linh lang",
  ]],
  ["tortoise_stomp", [
    "tortoise", "turtle", "cattle", "cow", "steed", "horse", "mare",
    "stone_warden", "bear", "ox", "dap_van", "hong_tong", "lao_hoang",
    "linh quy", "linh mã", "linh kỳ",
  ]],
  ["crane_gale", [
    "crane", "eagle", "hawk", "spirit_bird", "raptor", "wind", "stormcloud",
    "sparrow", "drongo", "magpie", "kingfisher", "swallow", "petrel", "jay", "bird",
    "han_vu", "bat_phi", "thanh_dien", "thuong_muc", "que_tuoc", "mac_vu", "quy_thuoc", "ngu_cau",
    "linh điểu", "linh tước", "yến đàn", "hạc",
  ]],
  ["spirit_fox_wisp", [
    "fox", "marten", "sable", "seal_aquatic", "seal", "ngoc_dieu", "ngan_ti",
    "lang_nhi", "tiem_nhi", "linh điêu", "thanh điêu",
  ]],
];

const COMPANION_DEFAULT_ELEMENTS: Readonly<Record<string, string>> = {
  dragon_claw: "water",
  phoenix_dive: "fire",
  tiger_fang: "metal",
  wolf_frost_lunge: "ice",
  tortoise_stomp: "earth",
  insect_swarm: "wood",
  crane_gale: "wind",
  spirit_fox_wisp: "soul",
};

/** Classifies a companion ID/name deterministically matching v1 `_resolve_companion_sprite_key`. */
export function resolveCompanionSpriteKey(key: string): string {
  const clean = key.trim().toLowerCase();
  if (clean in COMPANION_TEXTURE_PATHS) return clean;
  for (const [spriteKey, kws] of COMPANION_KEY_KEYWORDS) {
    if (kws.some((kw) => clean.includes(kw))) return spriteKey;
  }
  return "spirit_fox_wisp";
}

/** Resolves a companion's default element for sprite tinting (matching v1 `_default_element_for_companion_key`). */
export function resolveCompanionElement(key: string): string {
  const spriteKey = resolveCompanionSpriteKey(key);
  return COMPANION_DEFAULT_ELEMENTS[spriteKey] ?? "metal";
}

/** Maps a companion key deterministically to one of the 8 real companion strike textures (RC07-P2-11). */
export function resolveCompanionUrl(key: string): string {
  const spriteKey = resolveCompanionSpriteKey(key);
  return COMPANION_TEXTURE_PATHS[spriteKey] ?? "/assets/vfx/companions/comp_spirit_fox_wisp.webp";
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
