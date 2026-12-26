/**
 * Shared types, constants, pure math, and JSON config parsers for the
 * 5-bus Web Audio engine (`Master`, `Music`, `Ambience`, `SFX`, `UI`).
 *
 * Matches `default_bus_layout.tres`, `assets/data/audio_config.json`,
 * `assets/data/sfx_recipes.json`, and `src/ui/audio/audio_bus_controller.gd`.
 */

/** Canonical 5-bus layout order. */
export const BUS_NAMES = ["Master", "Music", "Ambience", "SFX", "UI"] as const;
export type BusName = (typeof BUS_NAMES)[number];

/** Silence floor in dB applied at 0% volume. */
export const MIN_DB = -80.0;
/** Deepest allowed temporary music ducking offset in dB. */
export const MIN_DUCK_DB = -12.0;
/** Maximum (no-op) music ducking offset in dB. */
export const MAX_DUCK_DB = 0.0;
/** Fraction of duck duration held at peak attenuation before linear release. */
export const DUCK_HOLD_RATIO = 0.6;
/** Hard decoded PCM cache ceiling for short SFX buffers (`6 MiB`). */
export const SFX_CACHE_MAX_BYTES = 6 * 1024 * 1024;
/** Pre-allocated / hard polyphony caps matching Godot `audio_config.json` & `CombatSfxMixer`. */
export const SFX_VOICE_CAP = 8;
export const UI_VOICE_CAP = 4;
export const COMBAT_VOICE_CAP = 6;
/** Default asset URL prefix served by Vite dev/preview or Electron `app://`. */
export const DEFAULT_AUDIO_ASSET_PREFIX = "/assets/";

export interface MusicPoolDef {
  readonly id: string;
  readonly priority: number;
  readonly interrupts: boolean;
  readonly interruptConditions: readonly string[];
  readonly condition: string;
  readonly weight: number;
  readonly minRepeatGap: number;
  readonly folder: string;
}

export interface MusicTrackDef {
  readonly id: string;
  readonly title: string;
  readonly titleVi: string;
  readonly titleZh?: string;
  readonly file: string;
  readonly pools: readonly string[];
  readonly sectKey: string;
  readonly weight: number;
}

export interface MusicConfig {
  readonly gapMinSec: number;
  readonly gapMaxSec: number;
  readonly fadeSec: number;
  readonly interruptFadeSec: number;
  readonly longRemainingSec: number;
  readonly defaultMinRepeatGap: number;
  readonly pools: Readonly<Record<string, MusicPoolDef>>;
  readonly tracks: readonly MusicTrackDef[];
}

export interface AmbiencePoolDef {
  readonly id: string;
  readonly folder: string;
  readonly volumeDb: number;
}

export interface AmbienceConfig {
  readonly fadeSec: number;
  readonly rotateSec: number;
  readonly volumeDb: number;
  readonly trackVolumesDb: Readonly<Record<string, number>>;
  readonly pools: Readonly<Record<string, AmbiencePoolDef>>;
}

export interface SfxCueDef {
  readonly id: string;
  readonly volumeDb: number;
  readonly pitchJitter: number;
}

export interface SfxBusConfig {
  readonly poolSize: number;
  readonly folder: string;
  readonly cues: Readonly<Record<string, SfxCueDef>>;
}

export interface AudioConfig {
  readonly schemaVersion: number;
  readonly buses: readonly BusName[];
  readonly supportedExtensions: readonly string[];
  readonly music: MusicConfig;
  readonly ambience: AmbienceConfig;
  readonly sfx: SfxBusConfig;
  readonly ui: SfxBusConfig;
}

export interface ArtSfxLayer {
  readonly role: string;
  readonly stem: string;
  readonly delayMs: number;
  readonly pitchScale: number;
  readonly gainDb: number;
  readonly lowpassHz: number;
}

export interface ArtSfxRecipe {
  readonly tier: number;
  readonly group: string;
  readonly element: string;
  readonly heroClip: string;
  readonly heroGainDb: number;
  readonly musicDuckDb: number;
  readonly musicDuckMs: number;
  readonly layers: readonly ArtSfxLayer[];
}

export interface WardSfxRecipe {
  readonly element: string;
  readonly style: string;
  readonly raiseStem: string;
  readonly absorbStem: string;
  readonly shatterStem: string;
  readonly pitchScale: number;
  readonly gainDb: number;
}

export interface CompanionSfxRecipe {
  readonly stem: string;
  readonly pitchScale: number;
  readonly gainDb: number;
}

export interface SfxRecipes {
  readonly schemaVersion: number;
  readonly arts: Readonly<Record<string, ArtSfxRecipe>>;
  readonly wards: Readonly<Record<string, WardSfxRecipe>>;
  readonly special: Readonly<Record<string, ArtSfxRecipe>>;
  readonly companions: Readonly<Record<string, CompanionSfxRecipe>>;
  readonly talismans: Readonly<Record<string, ArtSfxRecipe>>;
  readonly tribulationBosses: Readonly<Record<string, ArtSfxRecipe>>;
}

export interface MusicContext {
  readonly inMenu?: boolean;
  readonly specialEvent?: boolean;
  readonly inTribulation?: boolean;
  readonly inCalamity?: boolean;
  readonly atWar?: boolean;
  readonly inFight?: boolean;
  readonly sectKey?: string;
  readonly preferredTrackId?: string;
}

export interface AmbienceContext {
  readonly onTitleScreen?: boolean;
  readonly silentAmbience?: boolean;
  readonly inTribulation?: boolean;
  readonly inAbode?: boolean;
  readonly inWorkshop?: boolean;
  readonly inMarketAuction?: boolean;
  readonly inMarket?: boolean;
  readonly inBarter?: boolean;
  readonly inAuction?: boolean;
  readonly isWinterPeaks?: boolean;
  readonly season?: number;
  readonly climateBand?: string;
  readonly tempC?: number;
  readonly biome?: string;
  readonly regionName?: string;
  readonly placeName?: string;
}

/** Clamps `value` to `[lo, hi]`, substituting `lo` on NaN/non-finite inputs. */
export function clampNum(value: number, lo: number, hi: number): number {
  if (!Number.isFinite(value)) {
    return lo;
  }
  return Math.min(hi, Math.max(lo, value));
}

/** Converts a `[0, 100]` bus slider percentage into decibels (`-80 dB` at `<= 0`). */
export function percentToDb(pct: number): number {
  if (!Number.isFinite(pct) || pct <= 0) {
    return MIN_DB;
  }
  const linear = clampNum(pct / 100.0, 0.0001, 1.0);
  return Math.max(MIN_DB, 20.0 * Math.log10(linear));
}

/** Converts decibels into linear Web Audio gain (`0` at `<= MIN_DB`). */
export function dbToGain(db: number): number {
  if (!Number.isFinite(db) || db <= MIN_DB + 0.001) {
    return 0;
  }
  return Math.pow(10.0, db / 20.0);
}

/** Converts a `res://assets/...` path into a web-served asset URL. */
export function normalizeAssetUrl(
  resPath: string,
  basePrefix: string = DEFAULT_AUDIO_ASSET_PREFIX,
): string {
  const clean = resPath.trim();
  if (clean.length === 0) {
    return "";
  }
  const normalizedPrefix = basePrefix.endsWith("/")
    ? basePrefix
    : `${basePrefix}/`;
  if (clean.startsWith("res://assets/")) {
    return `${normalizedPrefix}${clean.slice("res://assets/".length)}`;
  }
  if (clean.startsWith("res://")) {
    return `${normalizedPrefix}${clean.slice("res://".length)}`;
  }
  if (/^(https?:|app:|blob:|\/)/.test(clean)) {
    return clean;
  }
  return `${normalizedPrefix}${clean.replace(/^\/+/, "")}`;
}

/** Private presentation-only PRNG (Mulberry32). Never touches simulation RNG. */
export function createPrivateRng(seed: number = 0x9e3779b9): () => number {
  let state = seed >>> 0;
  return (): number => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function asRecord(val: unknown): Record<string, unknown> {
  return val !== null && typeof val === "object" && !Array.isArray(val)
    ? (val as Record<string, unknown>)
    : {};
}

function asString(val: unknown, fallback: string = ""): string {
  return typeof val === "string" ? val : fallback;
}

function asNumber(val: unknown, fallback: number = 0): number {
  return typeof val === "number" && Number.isFinite(val) ? val : fallback;
}

function asStringArray(val: unknown): string[] {
  if (!Array.isArray(val)) {
    return [];
  }
  return val.filter((item): item is string => typeof item === "string");
}

function parseCueBlock(raw: unknown, defaultPoolSize: number): SfxBusConfig {
  const obj = asRecord(raw);
  const cuesRaw = asRecord(obj["cues"]);
  const cues: Record<string, SfxCueDef> = {};
  for (const [id, entry] of Object.entries(cuesRaw)) {
    const e = asRecord(entry);
    cues[id] = {
      id,
      volumeDb: asNumber(e["volume_db"], 0),
      pitchJitter: Math.max(0, asNumber(e["pitch_jitter"], 0)),
    };
  }
  return {
    poolSize: Math.max(1, Math.floor(asNumber(obj["pool_size"], defaultPoolSize))),
    folder: asString(obj["folder"]),
    cues,
  };
}

/** Parses raw `assets/data/audio_config.json` into a strictly typed `AudioConfig`. */
export function parseAudioConfig(raw: unknown): AudioConfig {
  const root = asRecord(raw);
  const musicRaw = asRecord(root["music"]);
  const musicPoolsRaw = asRecord(musicRaw["pools"]);
  const musicPools: Record<string, MusicPoolDef> = {};
  for (const [id, val] of Object.entries(musicPoolsRaw)) {
    const p = asRecord(val);
    musicPools[id] = {
      id,
      priority: Math.floor(asNumber(p["priority"], 0)),
      interrupts: p["interrupts"] === true,
      interruptConditions: asStringArray(p["interrupt_conditions"]),
      condition: asString(p["condition"], "always"),
      weight: Math.max(0.01, asNumber(p["weight"], 1.0)),
      minRepeatGap: Math.max(
        0,
        Math.floor(
          asNumber(p["min_repeat_gap"], asNumber(musicRaw["default_min_repeat_gap"], 5)),
        ),
      ),
      folder: asString(p["folder"]),
    };
  }

  const tracksRaw = Array.isArray(musicRaw["tracks"]) ? musicRaw["tracks"] : [];
  const tracks: MusicTrackDef[] = [];
  for (const item of tracksRaw) {
    const t = asRecord(item);
    const id = asString(t["id"]).trim();
    const file = asString(t["file"]).trim();
    if (id.length === 0 || file.length === 0) {
      continue;
    }
    const titleZh = asString(t["title_zh"]);
    tracks.push({
      id,
      title: asString(t["title"], id),
      titleVi: asString(t["title_vi"]),
      ...(titleZh.length > 0 ? { titleZh } : {}),
      file,
      pools: asStringArray(t["pools"]),
      sectKey: asString(t["sect_key"]).trim(),
      weight: Math.max(0.01, asNumber(t["weight"], 1.0)),
    });
  }

  const ambRaw = asRecord(root["ambience"]);
  const ambPoolsRaw = asRecord(ambRaw["pools"]);
  const ambPools: Record<string, AmbiencePoolDef> = {};
  for (const [id, val] of Object.entries(ambPoolsRaw)) {
    const p = asRecord(val);
    ambPools[id] = {
      id,
      folder: asString(p["folder"]),
      volumeDb: asNumber(p["volume_db"], 0),
    };
  }
  const trackVolRaw = asRecord(ambRaw["track_volumes_db"]);
  const trackVolumesDb: Record<string, number> = {};
  for (const [id, val] of Object.entries(trackVolRaw)) {
    trackVolumesDb[id] = asNumber(val, 0);
  }

  const gapMin = Math.max(0, asNumber(musicRaw["gap_min_sec"], 4.0));
  return {
    schemaVersion: Math.floor(asNumber(root["schema_version"], 1)),
    buses: [...BUS_NAMES],
    supportedExtensions: asStringArray(root["supported_extensions"]),
    music: {
      gapMinSec: gapMin,
      gapMaxSec: Math.max(gapMin, asNumber(musicRaw["gap_max_sec"], 12.0)),
      fadeSec: Math.max(0, asNumber(musicRaw["fade_sec"], 2.2)),
      interruptFadeSec: Math.max(0, asNumber(musicRaw["interrupt_fade_sec"], 0.9)),
      longRemainingSec: Math.max(0, asNumber(musicRaw["long_remaining_sec"], 60.0)),
      defaultMinRepeatGap: Math.max(
        0,
        Math.floor(asNumber(musicRaw["default_min_repeat_gap"], 5)),
      ),
      pools: musicPools,
      tracks,
    },
    ambience: {
      fadeSec: Math.max(0, asNumber(ambRaw["fade_sec"], 2.5)),
      rotateSec: Math.max(0, asNumber(ambRaw["rotate_sec"], 120.0)),
      volumeDb: asNumber(ambRaw["volume_db"], -8.0),
      trackVolumesDb,
      pools: ambPools,
    },
    sfx: parseCueBlock(root["sfx"], SFX_VOICE_CAP),
    ui: parseCueBlock(root["ui"], UI_VOICE_CAP),
  };
}

function parseArtRecipe(raw: unknown): ArtSfxRecipe {
  const r = asRecord(raw);
  const rawLayers = Array.isArray(r["layers"]) ? r["layers"] : [];
  const layers: ArtSfxLayer[] = rawLayers.map((item) => {
    const l = asRecord(item);
    return {
      role: asString(l["role"], "impact").toLowerCase(),
      stem: asString(l["stem"]).trim(),
      delayMs: Math.max(0, Math.floor(asNumber(l["delay_ms"], 0))),
      pitchScale: asNumber(l["pitch_scale"], 1.0),
      gainDb: asNumber(l["gain_db"], 0.0),
      lowpassHz: Math.max(0, asNumber(l["lowpass_hz"], 0)),
    };
  });
  return {
    tier: Math.floor(clampNum(asNumber(r["tier"], 0), 0, 3)),
    group: asString(r["group"]),
    element: asString(r["element"]),
    heroClip: (asString(r["hero_clip"]) || asString(r["stem"])).trim(),
    heroGainDb: asNumber(r["hero_gain_db"], asNumber(r["gain_db"], 0)),
    musicDuckDb: asNumber(r["music_duck_db"], 0),
    musicDuckMs: Math.max(0, Math.floor(asNumber(r["music_duck_ms"], 0))),
    layers,
  };
}

function parseArtRecipeMap(raw: unknown): Record<string, ArtSfxRecipe> {
  const obj = asRecord(raw);
  const out: Record<string, ArtSfxRecipe> = {};
  for (const [id, val] of Object.entries(obj)) {
    out[id] = parseArtRecipe(val);
  }
  return out;
}

/** Parses raw `assets/data/sfx_recipes.json` into a strictly typed `SfxRecipes`. */
export function parseSfxRecipes(raw: unknown): SfxRecipes {
  const root = asRecord(raw);
  const wards: Record<string, WardSfxRecipe> = {};
  for (const [id, val] of Object.entries(asRecord(root["wards"]))) {
    const w = asRecord(val);
    wards[id] = {
      element: asString(w["element"]),
      style: asString(w["style"]),
      raiseStem: asString(w["raise_stem"]).trim(),
      absorbStem: asString(w["absorb_stem"]).trim(),
      shatterStem: asString(w["shatter_stem"]).trim(),
      pitchScale: asNumber(w["pitch_scale"], 1.0),
      gainDb: asNumber(w["gain_db"], 0),
    };
  }
  const companions: Record<string, CompanionSfxRecipe> = {};
  for (const [id, val] of Object.entries(asRecord(root["companions"]))) {
    const c = asRecord(val);
    companions[id] = {
      stem: asString(c["stem"]).trim(),
      pitchScale: asNumber(c["pitch_scale"], 1.0),
      gainDb: asNumber(c["gain_db"], -1.5),
    };
  }
  return {
    schemaVersion: Math.floor(asNumber(root["schema_version"], 1)),
    arts: parseArtRecipeMap(root["arts"]),
    wards,
    special: parseArtRecipeMap(root["special"]),
    companions,
    talismans: parseArtRecipeMap(root["talismans"]),
    tribulationBosses: parseArtRecipeMap(root["tribulation_bosses"]),
  };
}
