/**
 * Verified URL registries and runtime helpers for all 9 UI cues, 37 non-combat
 * gameplay SFX cues, and 5 ambience pools (12 `.ogg` tracks) under `/assets/audio/`.
 *
 * Pure zero-React module safe in Node, headless Playwright, and Web Audio runtimes.
 * Every path is verified against `assets/audio/` on disk — zero 404 URLs.
 */

import type { AudioCue } from "@ttd/bridge-types";
import { DEFAULT_AUDIO_ASSET_PREFIX, normalizeAssetUrl } from "./audio_types.js";

/** All 5 ambience pools mapped strictly to verified `.ogg` files on disk. */
export const AMBIENCE_POOL_FILES: Readonly<Record<string, readonly string[]>> = {
  map_default: [
    "audio/ambience/map_default/amb_bamboo_grove_stream.ogg",
    "audio/ambience/map_default/amb_cloud_pavilion_chimes.ogg",
    "audio/ambience/map_default/amb_courtyard_rain_eaves.ogg",
    "audio/ambience/map_default/amb_misty_mountain_wind.ogg",
    "audio/ambience/map_default/amb_twilight_valley_stillness.ogg",
  ],
  abode_sanctum: [
    "audio/ambience/abode_sanctum/abode_sanctum_01.ogg",
    "audio/ambience/abode_sanctum/abode_sanctum_02.ogg",
  ],
  market_auction: [
    "audio/ambience/market_auction/market_auction_01.ogg",
    "audio/ambience/market_auction/market_auction_02.ogg",
  ],
  tribulation_storm: [
    "audio/ambience/tribulation_storm/tribulation_storm_01.ogg",
  ],
  winter_peaks: [
    "audio/ambience/winter_peaks/winter_peaks_01.ogg",
    "audio/ambience/winter_peaks/winter_peaks_02.ogg",
  ],
};

/** All 9 verified UI feedback cues under `assets/audio/ui/`. */
export const UI_CUE_PATHS = {
  alert_warn: "audio/ui/alert_warn/alert_warn.ogg",
  button_click: "audio/ui/button_click/button_click.ogg",
  refusal: "audio/ui/refusal/refusal.ogg",
  save_ok: "audio/ui/save_ok/save_ok.ogg",
  slider_tick: "audio/ui/slider_tick/slider_tick.ogg",
  tab_switch: "audio/ui/tab_switch/tab_switch.ogg",
  toast_notify: "audio/ui/toast_notify/toast_notify.ogg",
  window_close: "audio/ui/window_close/window_close.ogg",
  window_open: "audio/ui/window_open/window_open.ogg",
} as const;

export type UiCueId = keyof typeof UI_CUE_PATHS;

/** Friendly UI cue aliases mapping shorthand names onto canonical `audio_config.json` UI cues. */
export const UI_CUE_ALIASES = {
  confirm: "save_ok",
} as const satisfies Readonly<Record<string, UiCueId>>;

export type UiCueAliasId = keyof typeof UI_CUE_ALIASES;
export type UiCueKey = UiCueId | UiCueAliasId;

/** All 37 verified non-combat gameplay SFX cues under `assets/audio/sfx/`. */
export const GAME_SFX_PATHS = {
  achievement_unlock: "audio/sfx/achievement_unlock/achievement_unlock.ogg",
  auction_bid: "audio/sfx/auction_bid/auction_bid.ogg",
  auction_won: "audio/sfx/auction_won/auction_won.ogg",
  beast_tame: "audio/sfx/beast_tame/beast_tame.ogg",
  breakthrough_fail: "audio/sfx/breakthrough_fail/breakthrough_fail.ogg",
  breakthrough_success: "audio/sfx/breakthrough_success/breakthrough_success.ogg",
  combat_crit: "audio/sfx/combat_crit/combat_crit.ogg",
  combat_hit: "audio/sfx/combat_hit/combat_hit.ogg",
  combat_loss: "audio/sfx/combat_loss/combat_loss.ogg",
  combat_start: "audio/sfx/combat_start/combat_start.ogg",
  combat_win: "audio/sfx/combat_win/combat_win.ogg",
  craft_forge: "audio/sfx/craft_forge/craft_forge.ogg",
  craft_pill: "audio/sfx/craft_pill/craft_pill.ogg",
  craft_talisman: "audio/sfx/craft_talisman/craft_talisman.ogg",
  event_open: "audio/sfx/event_open/event_open.ogg",
  sfx_dao_companion_guzheng: "audio/sfx/sfx_dao_companion_guzheng.ogg",
  sfx_daodo_keystone_awaken: "audio/sfx/sfx_daodo_keystone_awaken.ogg",
  sfx_daodo_mark_allocate: "audio/sfx/sfx_daodo_mark_allocate.ogg",
  sfx_daodo_notable_unlock: "audio/sfx/sfx_daodo_notable_unlock.ogg",
  sfx_field_harvest: "audio/sfx/sfx_field_harvest.ogg",
  sfx_field_plant: "audio/sfx/sfx_field_plant.ogg",
  sfx_gp_pledge: "audio/sfx/sfx_gp_pledge/sfx_gp_pledge.ogg",
  sfx_gp_setback: "audio/sfx/sfx_gp_setback/sfx_gp_setback.ogg",
  sfx_gp_stage_complete: "audio/sfx/sfx_gp_stage_complete/sfx_gp_stage_complete.ogg",
  sfx_mercy_execute: "audio/sfx/sfx_mercy_execute.ogg",
  sfx_mercy_spare: "audio/sfx/sfx_mercy_spare.ogg",
  sfx_refine_crack_fail: "audio/sfx/sfx_refine_crack_fail.ogg",
  sfx_respec_meridian_clear: "audio/sfx/sfx_respec_meridian_clear.ogg",
  sfx_sect_rank_bell: "audio/sfx/sfx_sect_rank_bell.ogg",
  sfx_talisman_brush_seal: "audio/sfx/sfx_talisman_brush_seal.ogg",
  sfx_trade_spirit_stones: "audio/sfx/sfx_trade_spirit_stones.ogg",
  sfx_way_unlock_guqin: "audio/sfx/sfx_way_unlock_guqin.ogg",
  tribulation_fail: "audio/sfx/tribulation_fail/tribulation_fail.ogg",
  tribulation_pass: "audio/sfx/tribulation_pass/tribulation_pass.ogg",
  tribulation_start: "audio/sfx/tribulation_start/tribulation_start.ogg",
  tribulation_wave: "audio/sfx/tribulation_wave/tribulation_wave.ogg",
  turn_settle: "audio/sfx/turn_settle/turn_settle.ogg",
} as const;

export type GameSfxId = keyof typeof GAME_SFX_PATHS;

/** Friendly cue aliases mapping shorthand names onto canonical `audio_config.json` IDs. */
export const GAME_SFX_ALIASES = {
  turn_end: "turn_settle",
  breakthrough: "breakthrough_success",
  craft: "craft_forge",
  coin_trade: "sfx_trade_spirit_stones",
  trade: "sfx_trade_spirit_stones",
  rank_up: "sfx_sect_rank_bell",
  harvest: "sfx_field_harvest",
  plant: "sfx_field_plant",
  dao_bond: "sfx_dao_companion_guzheng",
  way_unlock: "sfx_way_unlock_guqin",
  refine_fail: "sfx_refine_crack_fail",
  sfx_dao_allocate: "sfx_daodo_mark_allocate",
  sfx_dao_respec: "sfx_respec_meridian_clear",
} as const satisfies Readonly<Record<string, GameSfxId>>;

export type GameSfxAliasId = keyof typeof GAME_SFX_ALIASES;
export type GameSfxCueKey = GameSfxId | GameSfxAliasId;

export interface PlayCueOptions {
  readonly cooldownMs?: number;
  readonly pitchMult?: number;
  readonly volumeOffsetDb?: number;
}

export interface AudioCueEventDetail {
  readonly cue: string;
  readonly opts?: PlayCueOptions;
}

/** DOM CustomEvent names allowing any window/overlay to trigger audio decoupled from React props. */
export const AUDIO_UI_EVENT = "ttd:audio-ui";
export const AUDIO_SFX_EVENT = "ttd:audio-sfx";
export const AUDIO_CONTEXT_EVENT = "ttd:audio-context";

/** Resolves canonical UI cue ID (`null` when unknown). */
export function resolveUiCueId(cue: string): UiCueId | null {
  const clean = cue.trim();
  if (Object.prototype.hasOwnProperty.call(UI_CUE_PATHS, clean)) {
    return clean as UiCueId;
  }
  if (Object.prototype.hasOwnProperty.call(UI_CUE_ALIASES, clean)) {
    return UI_CUE_ALIASES[clean as UiCueAliasId];
  }
  return null;
}

/** Resolves a UI cue ID to its asset-relative path under `assets/` (`null` when unknown). */
export function resolveUiCuePath(cue: string): string | null {
  const id = resolveUiCueId(cue);
  return id !== null ? UI_CUE_PATHS[id] : null;
}

/** Resolves a UI cue ID to a web-served `/assets/audio/ui/...` URL (`""` when unknown). */
export function resolveUiCueUrl(
  cue: string,
  basePrefix: string = DEFAULT_AUDIO_ASSET_PREFIX,
): string {
  const rel = resolveUiCuePath(cue);
  return rel !== null ? normalizeAssetUrl(rel, basePrefix) : "";
}

/** Resolves a gameplay SFX cue or alias to its canonical `audio_config.json` ID (`null` when unknown). */
export function resolveGameSfxId(cue: string): GameSfxId | null {
  const clean = cue.trim();
  if (Object.prototype.hasOwnProperty.call(GAME_SFX_PATHS, clean)) {
    return clean as GameSfxId;
  }
  if (Object.prototype.hasOwnProperty.call(GAME_SFX_ALIASES, clean)) {
    return GAME_SFX_ALIASES[clean as GameSfxAliasId];
  }
  return null;
}

/** Resolves a gameplay SFX cue or alias to its asset-relative path (`null` when unknown). */
export function resolveGameSfxPath(cue: string): string | null {
  const id = resolveGameSfxId(cue);
  return id !== null ? GAME_SFX_PATHS[id] : null;
}

/** Resolves a gameplay SFX cue or alias to a web-served `/assets/audio/sfx/...` URL (`""` when unknown). */
export function resolveGameSfxUrl(
  cue: string,
  basePrefix: string = DEFAULT_AUDIO_ASSET_PREFIX,
): string {
  const rel = resolveGameSfxPath(cue);
  return rel !== null ? normalizeAssetUrl(rel, basePrefix) : "";
}

/**
 * Resolves any cue/router stem (`ui/<cue>`, `sfx/<cue>`, `combat/...`, or bare cue ID)
 * to its verified `/assets/audio/...` URL (`""` when blank).
 */
export function resolveSfxStemUrl(
  stem: string,
  basePrefix: string = DEFAULT_AUDIO_ASSET_PREFIX,
): string {
  const clean = stem.trim().replace(/^\/+/, "");
  if (clean.length === 0) {
    return "";
  }
  if (clean.startsWith("res://") || clean.startsWith("audio/")) {
    const withExt = /\.[a-z0-9]+$/i.test(clean) ? clean : `${clean}.ogg`;
    return normalizeAssetUrl(withExt, basePrefix);
  }
  if (clean.startsWith("ui/")) {
    const cue = clean.slice(3);
    const known = resolveUiCuePath(cue);
    return normalizeAssetUrl(known ?? `audio/ui/${cue}/${cue}.ogg`, basePrefix);
  }
  if (clean.startsWith("sfx/")) {
    const cue = clean.slice(4);
    const known = resolveGameSfxPath(cue);
    return normalizeAssetUrl(known ?? `audio/sfx/${cue}.ogg`, basePrefix);
  }
  const knownGame = resolveGameSfxPath(clean);
  if (knownGame !== null) {
    return normalizeAssetUrl(knownGame, basePrefix);
  }
  const knownUi = resolveUiCuePath(clean);
  if (knownUi !== null) {
    return normalizeAssetUrl(knownUi, basePrefix);
  }
  const withExt = /\.[a-z0-9]+$/i.test(clean) ? clean : `${clean}.ogg`;
  return normalizeAssetUrl(`audio/sfx/${withExt}`, basePrefix);
}

/** Lists every verified UI cue ID (9 entries). */
export const ALL_UI_CUE_IDS: readonly UiCueId[] = Object.keys(UI_CUE_PATHS) as UiCueId[];

/** Lists every verified non-combat gameplay SFX cue ID (37 entries). */
export const ALL_GAME_SFX_IDS: readonly GameSfxId[] = Object.keys(GAME_SFX_PATHS) as GameSfxId[];

export interface CueRuntimeHandler {
  playUi(cue: UiCueKey | string, opts?: PlayCueOptions): boolean;
  playSfx(cue: GameSfxCueKey | string, opts?: PlayCueOptions): boolean;
}

let activeHandler: CueRuntimeHandler | null = null;

/** Registers the active audio runtime handler (called by `audio_runtime.ts`). */
export function registerCueRuntimeHandler(handler: CueRuntimeHandler | null): void {
  activeHandler = handler;
}

/** Plays a UI feedback cue (`window_open`, `window_close`, `tab_switch`, `save_ok`, ...). */
export function playUiCue(cue: UiCueKey | string, opts?: PlayCueOptions): boolean {
  const id = resolveUiCueId(cue);
  if (id === null || activeHandler === null) {
    return false;
  }
  return activeHandler.playUi(id, opts);
}

/** Plays a non-combat gameplay SFX cue or alias (`turn_end`, `breakthrough`, `craft`, `coin_trade`, ...). */
export function playGameSfx(cue: GameSfxCueKey | string, opts?: PlayCueOptions): boolean {
  const id = resolveGameSfxId(cue);
  if (id === null || activeHandler === null) {
    return false;
  }
  return activeHandler.playSfx(id, opts);
}

/** Dispatches backend `Reply.audio_cues` entries (`IC-W16-M1-12`) to `playUiCue` / `playGameSfx`. */
export function dispatchReplyAudioCues(cues: readonly AudioCue[] | null | undefined): number {
  if (cues === null || cues === undefined || cues.length === 0) {
    return 0;
  }
  let played = 0;
  for (const cue of cues) {
    if (cue.kind === "ui_click") {
      if (playUiCue(cue.cue_id)) played += 1;
    } else if (cue.kind === "sfx") {
      if (playGameSfx(cue.cue_id)) played += 1;
    }
  }
  return played;
}

/** Dispatches a decoupled `ttd:audio-ui` CustomEvent on `window` when available. */
export function emitUiCueEvent(cue: UiCueId | string, opts?: PlayCueOptions): void {
  if (typeof window === "undefined" || typeof CustomEvent !== "function") {
    return;
  }
  const detail: AudioCueEventDetail = opts !== undefined ? { cue, opts } : { cue };
  window.dispatchEvent(new CustomEvent<AudioCueEventDetail>(AUDIO_UI_EVENT, { detail }));
}

/** Dispatches a decoupled `ttd:audio-sfx` CustomEvent on `window` when available. */
export function emitGameSfxEvent(cue: GameSfxCueKey | string, opts?: PlayCueOptions): void {
  if (typeof window === "undefined" || typeof CustomEvent !== "function") {
    return;
  }
  const detail: AudioCueEventDetail = opts !== undefined ? { cue, opts } : { cue };
  window.dispatchEvent(new CustomEvent<AudioCueEventDetail>(AUDIO_SFX_EVENT, { detail }));
}
