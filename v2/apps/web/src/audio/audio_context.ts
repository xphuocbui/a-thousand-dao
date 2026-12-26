/**
 * Audio context types, derivation, sect key mapping, and fallback config
 * extracted from `audio_runtime.ts` so `audio_runtime.ts` stays well under 600 LOC.
 */

import type { AmbienceContext, AudioConfig, MusicContext } from "./audio_types.js";

/** Shell-driven audio context pushed by `ShellWindowHosts` / `FightScreen`. */
export interface AudioShellContextPatch {
  readonly activePanelKind?: string | null;
  readonly activeFullKind?: string | null;
  readonly inPauseMenu?: boolean;
  readonly inFight?: boolean;
  readonly inTribulation?: boolean;
  readonly tribulationSurvived?: boolean;
  readonly inAbode?: boolean;
  readonly inWorkshop?: boolean;
  readonly inMarket?: boolean;
  readonly inBarter?: boolean;
  readonly inAuction?: boolean;
  readonly inSuccession?: boolean;
  readonly onTitleScreen?: boolean;
  readonly specialEvent?: boolean;
  readonly preferredTrackId?: string;
}

/** World-driven audio context pushed by `TopHudBar` / session hooks. */
export interface AudioWorldContextPatch {
  readonly onTitleScreen?: boolean;
  readonly season?: number;
  readonly sectKey?: string;
  readonly atWar?: boolean;
  readonly inCalamity?: boolean;
  readonly placeName?: string;
  readonly regionName?: string;
  readonly biome?: string;
  readonly climateBand?: string;
  readonly tempC?: number;
}

const SECT_AUDIO_KEY_BY_ID: Readonly<Record<string, string>> = {
  s1: "thien_xu", s2: "tung_dao", s3: "lac_ha", s4: "thinh_vu",
  s5: "bang_tam", s6: "thuy_vi", s7: "phuong_minh",
};

const SECT_NAME_HINTS: readonly (readonly [string, string])[] = [
  ["thien xu", "thien_xu"], ["tung dao", "tung_dao"], ["lac ha", "lac_ha"],
  ["thinh vu", "thinh_vu"], ["bang tam", "bang_tam"], ["thuy vi", "thuy_vi"],
  ["phuong minh", "phuong_minh"],
];

/** Maps Y200 sect IDs (`s1..s7`) or localized names to the 7 audio `sect_theme` keys. */
export function sectIdToAudioKey(sectId?: string | null, sectName?: string | null): string {
  const idClean = (sectId ?? "").trim().toLowerCase();
  if (idClean in SECT_AUDIO_KEY_BY_ID) {
    return SECT_AUDIO_KEY_BY_ID[idClean] ?? "";
  }
  for (const key of Object.values(SECT_AUDIO_KEY_BY_ID)) {
    if (idClean === key) return key;
  }
  const folded = (sectName ?? "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase();
  for (const [hint, key] of SECT_NAME_HINTS) {
    if (folded.includes(hint)) return key;
  }
  return "";
}

/** Derives canonical `MusicContext` + `AmbienceContext` + ducking levels from shell & world state. */
export function deriveAudioContexts(
  shell: AudioShellContextPatch,
  world: AudioWorldContextPatch,
): {
  readonly music: MusicContext;
  readonly ambience: AmbienceContext;
  readonly pauseDuckDb: number;
  readonly ambiencePauseDuckDb: number;
  readonly inFight: boolean;
} {
  const full = (shell.activeFullKind ?? "").trim().toLowerCase();
  const panel = (shell.activePanelKind ?? "").trim().toLowerCase();
  const inFight = shell.inFight === true || full === "fight";
  const tribCalm = shell.tribulationSurvived === true && !inFight;
  const inTribulation = (shell.inTribulation === true || full === "tribulation") && !tribCalm;
  const inSuccession = shell.inSuccession === true || full === "succession";
  const inAbode =
    shell.inAbode === true || shell.inWorkshop === true ||
    full === "abode" || full === "refining" || full === "talismans";
  const inAuction = shell.inAuction === true || full === "auction";
  const inMarket = shell.inMarket === true || panel === "market";
  const inBarter = shell.inBarter === true || panel === "barter";
  const inPauseMenu = shell.inPauseMenu === true;
  // Locked IC-M4-02 truth table: in-world audio activates ONLY when title overlay is closed AND world is loaded.
  const onTitleScreen = shell.onTitleScreen === true || (world.onTitleScreen ?? true);
  const specialActive = shell.specialEvent === true || inSuccession || tribCalm;
  const preferredTrackId =
    shell.preferredTrackId ??
    (inSuccession ? "elegy_of_passing_seasons" : tribCalm ? "after_the_tribulation_rain" : undefined);

  const music: MusicContext = {
    inMenu: onTitleScreen && !inFight && !inTribulation,
    specialEvent: specialActive,
    inTribulation,
    inCalamity: world.inCalamity === true && !inFight,
    atWar: inFight || world.atWar === true,
    inFight,
    sectKey: world.sectKey ?? "",
    ...(preferredTrackId !== undefined ? { preferredTrackId } : {}),
  };

  const ambience: AmbienceContext = {
    onTitleScreen: onTitleScreen && !inFight && !inTribulation,
    inTribulation,
    inAbode,
    inWorkshop: shell.inWorkshop === true || full === "refining" || full === "talismans",
    inMarketAuction: inAuction || inMarket || inBarter,
    inMarket,
    inBarter,
    inAuction,
    ...(world.season !== undefined ? { season: world.season } : {}),
    ...(world.placeName !== undefined ? { placeName: world.placeName } : {}),
    ...(world.regionName !== undefined ? { regionName: world.regionName } : {}),
    ...(world.biome !== undefined ? { biome: world.biome } : {}),
    ...(world.climateBand !== undefined ? { climateBand: world.climateBand } : {}),
    ...(world.tempC !== undefined ? { tempC: world.tempC } : {}),
  };

  return {
    music,
    ambience,
    pauseDuckDb: inPauseMenu ? -4.0 : 0.0,
    ambiencePauseDuckDb: inPauseMenu ? -4.0 : 0.0,
    inFight,
  };
}

export const FALLBACK_AUDIO_CONFIG: AudioConfig = {
  schemaVersion: 1,
  buses: ["Master", "Music", "Ambience", "SFX", "UI"],
  supportedExtensions: [".ogg"],
  music: {
    gapMinSec: 4, gapMaxSec: 12, fadeSec: 2.2, interruptFadeSec: 0.9,
    longRemainingSec: 60, defaultMinRepeatGap: 5, pools: {}, tracks: [],
  },
  ambience: {
    fadeSec: 2.5, rotateSec: 120, volumeDb: -8, trackVolumesDb: {}, pools: {},
  },
  sfx: { poolSize: 8, folder: "audio/sfx", cues: {} },
  ui: { poolSize: 4, folder: "audio/ui", cues: {} },
};
