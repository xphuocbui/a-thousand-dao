/**
 * Canonical music pool metadata, localized display labels (all 9 live pools +
 * 7 great sect themes in EN/VI/ZH/en_PSEUDO), and catalog validation helpers
 * (`T-118` / `RC24-126` / `U18-P1-04`).
 *
 * Pure zero-React module usable by both `MusicDirector` and `MusicPlayerWidget`.
 */

import { PSEUDO_LOCALE, pseudoTransform } from "../l10n/pseudo_transform.js";
import type { MusicConfig, MusicContext, MusicPoolDef } from "./audio_types.js";
import { musicConditionMatches, tracksForMusicPool } from "./music_selector.js";

/** All 9 live music pool IDs matching `assets/data/audio_config.json`. */
export const CANONICAL_MUSIC_POOL_IDS = [
  "menu",
  "event_special",
  "tribulation",
  "calamity",
  "war",
  "sect_theme",
  "map_peace",
  "map_peace_solo",
  "map_peace_medieval",
] as const;

export type CanonicalMusicPoolId = (typeof CANONICAL_MUSIC_POOL_IDS)[number];

/** All 7 Great Sect `sect_theme` audio keys matching `audio_config.json`. */
export const CANONICAL_SECT_AUDIO_KEYS = [
  "thien_xu",
  "tung_dao",
  "lac_ha",
  "thinh_vu",
  "bang_tam",
  "thuy_vi",
  "phuong_minh",
] as const;

/** Localized `[en, vi, zh_CN]` display names for all 9 live music pools. */
export const MUSIC_POOL_DISPLAY_NAMES: Readonly<Record<CanonicalMusicPoolId, readonly [string, string, string]>> = {
  menu: ["Title Overture", "Khúc Khai Đạo", "问仙序曲"],
  event_special: ["Fateful Encounter", "Kỳ Duyên Biến Cố", "奇遇变故"],
  tribulation: ["Heavenly Tribulation", "Thiên Kiếp Lôi Đình", "天劫雷鸣"],
  calamity: ["Age of Calamity", "Đại Kiếp Giáng Lâm", "大劫临世"],
  war: ["War Drums", "Chiến Cổ Tông Môn", "宗门战鼓"],
  sect_theme: ["Sect Sanctuary", "Sơn Môn Tĩnh Lặng", "宗门雅韵"],
  map_peace: ["Tranquil Realms", "Thiên Hạ Thanh Bình", "山河宁静"],
  map_peace_solo: ["Peaceful Wilds", "Bình Yên Du Hành", "幽境漫步"],
  map_peace_medieval: ["Ancient Roads", "Cổ Đạo Hành Trình", "古道悠悠"],
};

/** Localized `[en, vi, zh_CN]` sect display names for `sect_theme` audio suffixes. */
export const SECT_AUDIO_DISPLAY_NAMES: Readonly<Record<string, readonly [string, string, string]>> = {
  thien_xu: ["Thiên Xu Tông", "Thiên Xu Tông", "天枢宗"],
  tung_dao: ["Tùng Đào Cung", "Tùng Đào Cung", "松涛宫"],
  lac_ha: ["Lạc Hà Tông", "Lạc Hà Tông", "落霞宗"],
  thinh_vu: ["Thính Vũ Lâu", "Thính Vũ Lâu", "听雨楼"],
  bang_tam: ["Băng Tâm Các", "Băng Tâm Các", "冰心阁"],
  thuy_vi: ["Thúy Vi Tông", "Thúy Vi Tông", "翠微宗"],
  phuong_minh: ["Phượng Minh Cung", "Phượng Minh Cung", "凤鸣宫"],
};

const CANONICAL_POOL_SET: ReadonlySet<string> = new Set(CANONICAL_MUSIC_POOL_IDS);

/** Returns true if `poolId` is one of the 9 canonical `audio_config.json` music pools. */
export function isCanonicalMusicPoolId(poolId: string): poolId is CanonicalMusicPoolId {
  return CANONICAL_POOL_SET.has(poolId.trim().toLowerCase());
}

function selectTriplet(entry: readonly [string, string, string], locale: string): string {
  const trimmed = locale.trim();
  if (trimmed === PSEUDO_LOCALE || trimmed.toLowerCase() === "en_pseudo") {
    return pseudoTransform(entry[0]);
  }
  const low = trimmed.toLowerCase().replace(/-/g, "_");
  if (low === "vi" || low.startsWith("vi_")) {
    return entry[1];
  }
  if (low === "zh" || low.startsWith("zh_")) {
    return entry[2];
  }
  return entry[0];
}

/** Formats a Great Sect audio key into its localized display name, or `""` if unknown. */
export function formatSectAudioDisplayName(sectKey: string, locale: string): string {
  const clean = sectKey.trim().toLowerCase();
  if (clean.length === 0) {
    return "";
  }
  const entry = SECT_AUDIO_DISPLAY_NAMES[clean];
  return entry === undefined ? "" : selectTriplet(entry, locale);
}

/**
 * Localizes any of the 9 live music pool IDs cleanly in `en`, `vi`, `zh_CN`, and `en_PSEUDO`,
 * appending the localized sect name when `poolId === "sect_theme"` and `sectKey` is provided.
 */
export function formatMusicPoolDisplayName(
  poolId: string,
  locale: string,
  sectKey: string = "",
): string {
  const clean = poolId.trim().toLowerCase();
  if (clean.length === 0) {
    return "";
  }
  let base: string;
  if (isCanonicalMusicPoolId(clean)) {
    base = selectTriplet(MUSIC_POOL_DISPLAY_NAMES[clean], locale);
  } else {
    const humanized = clean.replace(/_/g, " ").replace(/\b\w/g, (c) => c.toUpperCase());
    base =
      locale.trim() === PSEUDO_LOCALE || locale.trim().toLowerCase() === "en_pseudo"
        ? pseudoTransform(humanized)
        : humanized;
  }
  if (clean === "sect_theme" && sectKey.trim().length > 0) {
    const sectName = formatSectAudioDisplayName(sectKey, locale);
    if (sectName.length > 0) {
      return `${base} · ${sectName}`;
    }
  }
  return base;
}

/** Returns all enabled, condition-matching, non-empty pools sorted by descending priority. */
export function listEligibleMusicPools(
  musicCfg: MusicConfig,
  ctx: MusicContext,
  disabledPools: ReadonlySet<string> = new Set(),
  stingerActive: boolean = false,
): readonly MusicPoolDef[] {
  const sectKey = (ctx.sectKey ?? "").trim().toLowerCase();
  const eligible: MusicPoolDef[] = [];
  for (const poolId of Object.keys(musicCfg.pools).sort()) {
    if (disabledPools.has(poolId)) {
      continue;
    }
    const pdef = musicCfg.pools[poolId];
    if (
      pdef === undefined ||
      !musicConditionMatches(musicCfg, pdef.condition, ctx, stingerActive)
    ) {
      continue;
    }
    if (tracksForMusicPool(musicCfg, poolId, sectKey).length === 0) {
      continue;
    }
    eligible.push(pdef);
  }
  eligible.sort((a, b) => b.priority - a.priority || a.id.localeCompare(b.id));
  return eligible;
}

export interface MusicPoolCatalogReport {
  readonly ok: boolean;
  readonly missingCanonicalPools: readonly string[];
  readonly emptyPools: readonly string[];
  readonly missingSectThemes: readonly string[];
  readonly orphanTrackPools: readonly string[];
}

/** Audits a parsed `MusicConfig` against all 9 canonical pools and 7 Great Sect themes. */
export function validateMusicPoolCatalog(musicCfg: MusicConfig): MusicPoolCatalogReport {
  const missingCanonicalPools: string[] = [];
  const emptyPools: string[] = [];
  const missingSectThemes: string[] = [];
  const orphanPoolSet = new Set<string>();

  for (const id of CANONICAL_MUSIC_POOL_IDS) {
    if (musicCfg.pools[id] === undefined) {
      missingCanonicalPools.push(id);
    }
  }
  for (const id of Object.keys(musicCfg.pools).sort()) {
    if (tracksForMusicPool(musicCfg, id).length === 0) {
      emptyPools.push(id);
    }
  }
  for (const sectKey of CANONICAL_SECT_AUDIO_KEYS) {
    if (tracksForMusicPool(musicCfg, "sect_theme", sectKey).length === 0) {
      missingSectThemes.push(sectKey);
    }
  }
  for (const track of musicCfg.tracks) {
    for (const poolId of track.pools) {
      if (musicCfg.pools[poolId] === undefined) {
        orphanPoolSet.add(poolId);
      }
    }
  }
  const orphanTrackPools = Array.from(orphanPoolSet).sort();
  return {
    ok:
      missingCanonicalPools.length === 0 &&
      emptyPools.length === 0 &&
      missingSectThemes.length === 0 &&
      orphanTrackPools.length === 0,
    missingCanonicalPools,
    emptyPools,
    missingSectThemes,
    orphanTrackPools,
  };
}
