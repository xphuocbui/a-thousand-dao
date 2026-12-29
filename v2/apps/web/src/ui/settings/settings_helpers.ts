/**
 * Pure helper constants, persistence helpers (`IC-W14-M1-01`/`IC-W14-M3-01`), display
 * preference helpers (`ui_scale`, `window_mode`), and patch builders extracted from
 * `SettingsModal.tsx` so both `SettingsModal.tsx` and `use_world_session.ts` stay under 600 LOC.
 */

import type { SettingsPatch, SettingsView, WorldSummaryView } from "@ttd/bridge-types";
import { reportMutationFailure } from "../components/mutation_feedback.js";
import type { BusName } from "../../audio/index.js";
import type { L10nStore } from "../../l10n/index.js";
import { PSEUDO_LOCALE } from "../../l10n/index.js";
import type { DesktopDisplayWindowMode } from "../../vite-env.d.js";
import { DEFAULT_SETTINGS } from "../shell/shared_session.js";

export type DisplayWindowMode = DesktopDisplayWindowMode;

export interface PersistedDisplayPrefs {
  readonly ui_scale: number;
  readonly window_mode: DisplayWindowMode;
}

export type PersistedSettingsPayload = Partial<SettingsView> & Partial<PersistedDisplayPrefs>;

export interface PersistedSettingsLoadResult {
  readonly found: boolean;
  readonly data: PersistedSettingsPayload;
}

export interface RetreatWakePrefs {
  readonly wake_on_event: boolean;
  readonly wake_on_season_cap: boolean;
  readonly max_seasons: number;
}

export const LOCAL_SETTINGS_STORAGE_KEY = "ttd:settings:v1";
export const SETTINGS_UPDATED_EVENT = "ttd:settings-updated";

export const DEFAULT_DISPLAY_PREFS: PersistedDisplayPrefs = {
  ui_scale: 100,
  window_mode: "fullscreen",
};

/** Discrete v1 UI text scale steps matching `assets/data/ui_windows.json` (`RC16-8A-P2-04`). */
export const UI_SCALE_STEPS: readonly number[] = [75, 90, 100, 115, 125, 150];

export const DEFAULT_RETREAT_WAKE_PREFS: RetreatWakePrefs = {
  wake_on_event: true,
  wake_on_season_cap: true,
  max_seasons: 20,
};

export const WINDOW_MODE_OPTIONS: ReadonlyArray<{
  readonly id: DisplayWindowMode;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}> = [
  { id: "windowed", en: "Windowed", vi: "Cửa sổ", zh: "窗口模式" },
  { id: "borderless", en: "Borderless", vi: "Không viền", zh: "无边框窗口" },
  { id: "fullscreen", en: "Fullscreen", vi: "Toàn màn hình", zh: "全屏" },
];

export const BUS_LABELS: Readonly<Record<BusName, readonly [string, string, string]>> = {
  Master: ["Master", "Tổng", "主音量"],
  Music: ["Music", "Nhạc nền", "音乐"],
  Ambience: ["Ambience", "Âm môi trường", "环境"],
  SFX: ["SFX", "Hiệu ứng", "音效"],
  UI: ["UI", "Giao diện", "界面"],
};

export const LOCK_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  timer: ["Timer", "Hẹn giờ", "悬停锁定"],
  middle: ["Middle Click", "Nhấp giữa", "中键锁定"],
  click: ["Click", "Nhấp chuột", "点击锁定"],
};

export const LOCK_MODES: readonly string[] = ["timer", "middle", "click"];

const VALID_LOCALES: ReadonlySet<string> = new Set(["en", "vi", "zh_CN", PSEUDO_LOCALE]);
const VALID_WINDOW_MODES: ReadonlySet<string> = new Set(["windowed", "borderless", "fullscreen"]);
const VALID_STONE_FORMATS: ReadonlySet<string> = new Set(["plain", "graded"]);
const VALID_QUIET_MODES: ReadonlySet<string> = new Set(["toast", "modal"]);
const VALID_FIGHT_SPEEDS: readonly number[] = [0.5, 1.0, 2.0, 4.0];

/** Normalizes fighter style (`"style_c" | "painted"` -> `"style_c"`, `"chibi"` -> `"chibi"`, else `null`). */
export function normalizeFighterStyleValue(raw: unknown): "style_c" | "chibi" | null {
  if (typeof raw !== "string") return null;
  const norm = raw.trim().toLowerCase();
  if (norm === "style_c" || norm === "painted") return "style_c";
  if (norm === "chibi") return "chibi";
  return null;
}

/** Broadcasts live settings deltas to open views (e.g. `FightScreen` live `fighter_style` swap). */
export function emitSettingsUpdated(
  patch: Partial<SettingsPatch> & Partial<PersistedDisplayPrefs>,
): void {
  if (typeof window === "undefined" || typeof window.dispatchEvent !== "function") return;
  if (typeof CustomEvent !== "function") return;
  const detail: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(patch)) {
    if (v !== null && v !== undefined) detail[k] = v;
  }
  if (Object.keys(detail).length === 0) return;
  window.dispatchEvent(new CustomEvent(SETTINGS_UPDATED_EVENT, { detail }));
}

let lastLoadedPersisted: PersistedSettingsPayload = {};
let persistedCacheHydrated = false;

/** Resets the in-memory Desktop/Web persisted settings cache (for unit tests). */
export function resetPersistedSettingsCacheForTest(): void {
  lastLoadedPersisted = {};
  persistedCacheHydrated = false;
}

/** Returns the best-known cached persisted settings merged over `localStorage`. */
export function getCachedPersistedSettings(): PersistedSettingsPayload {
  return sanitizePersistedSettings({ ...loadPersistedSettingsSync().data, ...lastLoadedPersisted });
}

function normalizeFightSpeed(raw: number): number {
  let best = 1.0;
  let bestDist = Infinity;
  for (const s of VALID_FIGHT_SPEEDS) {
    const d = Math.abs(raw - s);
    if (d < bestDist) {
      bestDist = d;
      best = s;
    }
  }
  return best;
}

/** Detects first-run UI locale from OS/browser language (`"vi" | "zh_CN" | "en"`). */
export function detectOsLocale(rawLang?: string | null): "en" | "vi" | "zh_CN" {
  const source =
    typeof rawLang === "string"
      ? rawLang
      : typeof navigator !== "undefined" && typeof navigator.language === "string"
        ? navigator.language
        : "";
  const norm = source.trim().toLowerCase().replace(/_/g, "-");
  if (norm === "vi" || norm.startsWith("vi-")) {
    return "vi";
  }
  if (norm === "zh" || norm.startsWith("zh-")) {
    return "zh_CN";
  }
  return "en";
}

/** Clamps UI text scale percentage to `75..=150` (default `100`). */
export function clampUiScale(raw: unknown): number {
  if (typeof raw !== "number" || !Number.isFinite(raw)) {
    return DEFAULT_DISPLAY_PREFS.ui_scale;
  }
  return Math.round(Math.min(150, Math.max(75, raw)));
}

/** v1 `UiScale` layout constants (`src/ui/hud/ui_scale.gd`): auto-growth base & hard layout floor. */
const UI_LAYOUT_BASE = { w: 1920, h: 1080 } as const;
const UI_LAYOUT_FLOOR = { w: 1280, h: 720 } as const;

const isUsableViewport = (w: number, h: number): boolean => Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0;

/** Automatic growth above 1080p; never shrinks text, and an odd aspect ratio never inflates it. */
export function autoUiScaleFactor(w: number, h: number): number {
  if (!isUsableViewport(w, h)) return 1;
  return Math.max(1, Math.min(w / UI_LAYOUT_BASE.w, h / UI_LAYOUT_BASE.h));
}

/** Largest usable setting (75..150 %) that still leaves a 1280x720 layout area: 100 % at 720p, 150 % from 1080p. */
export function maxUiScalePct(w: number, h: number): number {
  if (!isUsableViewport(w, h)) return maxUiScalePct(UI_LAYOUT_BASE.w, UI_LAYOUT_BASE.h);
  const room = Math.min(w / UI_LAYOUT_FLOOR.w, h / UI_LAYOUT_FLOOR.h);
  return Math.min(150, Math.max(75, Math.floor((100 * room) / autoUiScaleFactor(w, h) + 1e-9)));
}

/** `--ttd-ui-scale` for a saved setting in a `w`x`h` CSS-pixel viewport. */
export function resolveUiScaleFactor(settingPct: number, w: number, h: number): number {
  const pct = Math.min(clampUiScale(settingPct), maxUiScalePct(w, h));
  return Number(((pct / 100) * autoUiScaleFactor(w, h)).toFixed(4));
}

/** Current layout viewport in CSS pixels (1080p base when there is no window). */
export function readUiViewport(): { readonly w: number; readonly h: number } {
  const w = typeof window !== "undefined" ? window.innerWidth : 0;
  const h = typeof window !== "undefined" ? window.innerHeight : 0;
  return w > 0 && h > 0 ? { w, h } : UI_LAYOUT_BASE;
}

/** Normalizes a window display mode slug onto the supported enum. */
export function normalizeWindowMode(raw: unknown): DisplayWindowMode {
  if (typeof raw === "string" && VALID_WINDOW_MODES.has(raw)) {
    return raw as DisplayWindowMode;
  }
  return DEFAULT_DISPLAY_PREFS.window_mode;
}

/** Reads per-save Retreat Wake prefs from `WorldSummaryView` (`IC-W14-M1-01`). */
export function extractRetreatWakePrefs(summary: WorldSummaryView | null | undefined): RetreatWakePrefs {
  if (summary === null || summary === undefined) {
    return DEFAULT_RETREAT_WAKE_PREFS;
  }
  const rawMax = Number.isFinite(summary.retreat_max_seasons) ? summary.retreat_max_seasons : 20;
  return {
    wake_on_event: summary.retreat_wake_on_event,
    wake_on_season_cap: summary.retreat_wake_on_season_cap,
    max_seasons: Math.max(1, Math.min(200, Math.round(rawMax))),
  };
}

/** Sanitizes persisted settings JSON, stripping removed `retreat_*` keys and clamping ranges. */
export function sanitizePersistedSettings(raw: unknown): PersistedSettingsPayload {
  if (typeof raw !== "object" || raw === null) {
    return {};
  }
  const rec = raw as Record<string, unknown>;
  const out: Record<string, unknown> = {};
  if (typeof rec["locale"] === "string" && VALID_LOCALES.has(rec["locale"])) {
    out["locale"] = rec["locale"];
  }
  if (typeof rec["audio_mute"] === "boolean") out["audio_mute"] = rec["audio_mute"];
  const pctKeys = ["audio_master", "audio_music", "audio_ambience", "audio_sfx", "audio_ui"] as const;
  for (const k of pctKeys) {
    const v = rec[k];
    if (typeof v === "number" && Number.isFinite(v)) {
      out[k] = Math.round(Math.min(100, Math.max(0, v)));
    }
  }
  const secBounds: ReadonlyArray<readonly [string, number, number]> = [
    ["tooltip_delay", 0, 2],
    ["tooltip_lock_delay", 0.5, 3],
    ["tooltip_close_grace", 0.3, 2],
    ["tooltip_warm_window", 0, 2],
  ];
  for (const [k, lo, hi] of secBounds) {
    const v = rec[k];
    if (typeof v === "number" && Number.isFinite(v)) {
      out[k] = Math.min(hi, Math.max(lo, v));
    }
  }
  if (typeof rec["tooltip_depth_max"] === "number" && Number.isFinite(rec["tooltip_depth_max"])) {
    out["tooltip_depth_max"] = Math.round(Math.min(5, Math.max(1, rec["tooltip_depth_max"])));
  }
  if (Array.isArray(rec["tooltip_lock"])) {
    const valid = rec["tooltip_lock"].filter(
      (m): m is string => typeof m === "string" && LOCK_MODES.includes(m),
    );
    out["tooltip_lock"] = Array.from(new Set(valid));
  }
  if (typeof rec["reduced_motion"] === "boolean") out["reduced_motion"] = rec["reduced_motion"];
  if (typeof rec["colorblind"] === "boolean") out["colorblind"] = rec["colorblind"];
  const normFighterStyle = normalizeFighterStyleValue(rec["fighter_style"]);
  if (normFighterStyle !== null) {
    out["fighter_style"] = normFighterStyle;
  }
  if (typeof rec["letter_hotkeys"] === "boolean") out["letter_hotkeys"] = rec["letter_hotkeys"];
  if (typeof rec["vsync"] === "boolean") out["vsync"] = rec["vsync"];
  if (typeof rec["fight_speed"] === "number" && Number.isFinite(rec["fight_speed"])) {
    out["fight_speed"] = normalizeFightSpeed(rec["fight_speed"]);
  }
  if (typeof rec["fight_auto_pace"] === "boolean") out["fight_auto_pace"] = rec["fight_auto_pace"];
  if (typeof rec["spirit_stone_format"] === "string" && VALID_STONE_FORMATS.has(rec["spirit_stone_format"])) {
    out["spirit_stone_format"] = rec["spirit_stone_format"];
  }
  if (typeof rec["new_player_hints"] === "boolean") out["new_player_hints"] = rec["new_player_hints"];
  if (typeof rec["quiet_season_mode"] === "string" && VALID_QUIET_MODES.has(rec["quiet_season_mode"])) {
    out["quiet_season_mode"] = rec["quiet_season_mode"];
  }
  if (typeof rec["borders"] === "boolean") out["borders"] = rec["borders"];
  if (typeof rec["fight_formation_diagram"] === "boolean") out["fight_formation_diagram"] = rec["fight_formation_diagram"];
  if (typeof rec["outliner_open"] === "boolean") out["outliner_open"] = rec["outliner_open"];
  if (typeof rec["ui_scale"] === "number" && Number.isFinite(rec["ui_scale"])) {
    out["ui_scale"] = clampUiScale(rec["ui_scale"]);
  }
  if (typeof rec["window_mode"] === "string" && VALID_WINDOW_MODES.has(rec["window_mode"])) {
    out["window_mode"] = normalizeWindowMode(rec["window_mode"]);
  }
  return out as PersistedSettingsPayload;
}

/** Synchronously reads persisted settings from `localStorage` (web fallback). */
export function loadPersistedSettingsSync(): PersistedSettingsLoadResult {
  try {
    if (typeof localStorage === "undefined") {
      return { found: false, data: {} };
    }
    const raw = localStorage.getItem(LOCAL_SETTINGS_STORAGE_KEY);
    if (raw === null || raw.trim().length === 0) {
      return { found: false, data: {} };
    }
    const parsed: unknown = JSON.parse(raw);
    const data = sanitizePersistedSettings(parsed);
    return { found: Object.keys(data).length > 0, data };
  } catch {
    return { found: false, data: {} };
  }
}

/** Loads persisted player settings from Desktop IPC (`ttd:settings-read`) or Web `localStorage`, mirroring into cache (`IC-W15-M4-07`). */
export async function loadPersistedSettings(): Promise<PersistedSettingsLoadResult> {
  try {
    const desktop = typeof window !== "undefined" ? window.ttdDesktop : undefined;
    if (desktop !== undefined && typeof desktop.readSettings === "function") {
      const raw = await desktop.readSettings();
      if (raw !== null && raw !== undefined) {
        const data = sanitizePersistedSettings(raw);
        if (Object.keys(data).length > 0) {
          lastLoadedPersisted = { ...data };
          persistedCacheHydrated = true;
          try {
            if (typeof localStorage !== "undefined") {
              localStorage.setItem(LOCAL_SETTINGS_STORAGE_KEY, JSON.stringify(data));
            }
          } catch {
            // Ignore restricted storage during mirror.
          }
          return { found: true, data };
        }
      }
    }
  } catch {
    // Fall back to localStorage below.
  }
  const sync = loadPersistedSettingsSync();
  if (sync.found) {
    lastLoadedPersisted = { ...sync.data };
    persistedCacheHydrated = true;
  }
  return sync;
}

/** Persists sanitized player settings to Web `localStorage` and Desktop IPC (`ttd:settings-write`). */
export async function savePersistedSettings(next: PersistedSettingsPayload): Promise<void> {
  const sanitized = sanitizePersistedSettings(next);
  lastLoadedPersisted = { ...sanitized };
  persistedCacheHydrated = true;
  try {
    if (typeof localStorage !== "undefined") {
      localStorage.setItem(LOCAL_SETTINGS_STORAGE_KEY, JSON.stringify(sanitized));
    }
  } catch {
    // Private browsing or quota limits must not block UI controls.
  }
  try {
    const desktop = typeof window !== "undefined" ? window.ttdDesktop : undefined;
    if (desktop !== undefined && typeof desktop.writeSettings === "function") {
      await desktop.writeSettings({ ...sanitized });
    }
  } catch (err: unknown) {
    // Desktop IPC failures must not crash the settings UI, but the player must know the change will not survive a restart.
    reportMutationFailure("write_desktop_settings", err);
  }
}

/** Patch-merges a partial settings/display delta onto the authoritative cached settings without clobbering Desktop IPC (`IC-W15-M4-07`). */
export async function patchPersistedSettings(
  delta: Partial<SettingsPatch> & Partial<PersistedDisplayPrefs>,
): Promise<PersistedSettingsPayload> {
  if (!persistedCacheHydrated) {
    await loadPersistedSettings();
  }
  const base = getCachedPersistedSettings();
  const merged = mergePersistedSettings(base, delta);
  await savePersistedSettings(merged);
  emitSettingsUpdated(sanitizePersistedSettings(delta));
  return merged;
}

/** Merges a `SettingsPatch` / display-pref update onto the existing persisted payload. */
export function mergePersistedSettings(
  base: PersistedSettingsPayload,
  patch: Partial<SettingsPatch> & Partial<PersistedDisplayPrefs>,
): PersistedSettingsPayload {
  const merged: Record<string, unknown> = { ...sanitizePersistedSettings(base) };
  for (const [k, v] of Object.entries(patch)) {
    if (v !== null && v !== undefined) {
      merged[k] = v;
    }
  }
  return sanitizePersistedSettings(merged);
}

/** Builds a pure ADR-0007 `SettingsPatch` for connect/reconnect replay (never includes `retreat_*`). */
export function buildSettingsReplayPatch(
  loaded: PersistedSettingsLoadResult,
  osLang?: string | null,
): SettingsPatch {
  if (!loaded.found) {
    return partialSettingsPatch({ locale: detectOsLocale(osLang) });
  }
  const d = loaded.data;
  return partialSettingsPatch({
    locale: d.locale ?? detectOsLocale(osLang),
    audio_mute: d.audio_mute ?? null,
    audio_master: d.audio_master ?? null,
    audio_music: d.audio_music ?? null,
    audio_ambience: d.audio_ambience ?? null,
    audio_sfx: d.audio_sfx ?? null,
    audio_ui: d.audio_ui ?? null,
    tooltip_delay: d.tooltip_delay ?? null,
    tooltip_lock_delay: d.tooltip_lock_delay ?? null,
    tooltip_close_grace: d.tooltip_close_grace ?? null,
    tooltip_warm_window: d.tooltip_warm_window ?? null,
    tooltip_depth_max: d.tooltip_depth_max ?? null,
    tooltip_lock: d.tooltip_lock !== undefined ? [...d.tooltip_lock] : null,
    reduced_motion: d.reduced_motion ?? null,
    colorblind: d.colorblind ?? null,
    fighter_style: d.fighter_style ?? null,
    letter_hotkeys: d.letter_hotkeys ?? null,
    vsync: d.vsync ?? null,
    fight_speed: d.fight_speed ?? null,
    fight_auto_pace: d.fight_auto_pace ?? null,
    spirit_stone_format: d.spirit_stone_format ?? null,
    new_player_hints: d.new_player_hints ?? null,
    quiet_season_mode: d.quiet_season_mode ?? null,
    borders: d.borders ?? null,
    fight_formation_diagram: d.fight_formation_diagram ?? null,
    outliner_open: d.outliner_open ?? null,
  });
}

/** Saved scale the document follows; the viewport cap limits only what is applied, never this value. */
let activeUiScalePct = DEFAULT_DISPLAY_PREFS.ui_scale;

function syncUiScaleToViewport(): void {
  if (typeof document === "undefined") return;
  const { w, h } = readUiViewport();
  document.documentElement.style.setProperty("--ttd-ui-scale", String(resolveUiScaleFactor(activeUiScalePct, w, h)));
}

/** Applies DOM-only display preferences (`--ttd-ui-scale` CSS var); Desktop `window_mode` persists via `patchPersistedSettings` (`RC16-8A-P2-04`). */
export function applyDisplayPrefsToDocument(prefs: Partial<PersistedDisplayPrefs>): void {
  if (prefs.ui_scale !== undefined) activeUiScalePct = clampUiScale(prefs.ui_scale);
  syncUiScaleToViewport();
}

// Scale from the first paint (title screen included) and follow every resize, monitor or fullscreen change.
if (typeof window !== "undefined" && typeof window.addEventListener === "function") {
  window.addEventListener("resize", syncUiScaleToViewport);
  // Hot reload replaces this module: without cleanup the old copy keeps applying its stale scale on resize.
  import.meta.hot?.dispose(() => window.removeEventListener("resize", syncUiScaleToViewport));
  applyDisplayPrefsToDocument(loadPersistedSettingsSync().data);
}

/** Requests or exits browser Fullscreen API when running outside Electron Desktop (`RC16-8A-P2-04`). */
export function applyWebWindowMode(mode: DisplayWindowMode): void {
  if (typeof document === "undefined") return;
  if (mode === "fullscreen") {
    if (document.fullscreenElement === null && typeof document.documentElement.requestFullscreen === "function") {
      void Promise.resolve(document.documentElement.requestFullscreen()).catch(() => undefined);
    }
  } else if (document.fullscreenElement !== null && typeof document.exitFullscreen === "function") {
    void Promise.resolve(document.exitFullscreen()).catch(() => undefined);
  }
}

export function busValue(settings: SettingsView, bus: BusName): number {
  switch (bus) {
    case "Master":
      return settings.audio_master;
    case "Music":
      return settings.audio_music;
    case "Ambience":
      return settings.audio_ambience;
    case "SFX":
      return settings.audio_sfx;
    case "UI":
      return settings.audio_ui;
  }
}

export function partialSettingsPatch(overrides: Partial<SettingsPatch>): SettingsPatch {
  return {
    locale: null,
    audio_mute: null,
    audio_master: null,
    audio_music: null,
    audio_ambience: null,
    audio_sfx: null,
    audio_ui: null,
    tooltip_delay: null,
    tooltip_lock_delay: null,
    tooltip_close_grace: null,
    tooltip_warm_window: null,
    tooltip_depth_max: null,
    tooltip_lock: null,
    reduced_motion: null,
    colorblind: null,
    fighter_style: null,
    letter_hotkeys: null,
    vsync: null,
    fight_speed: null,
    fight_auto_pace: null,
    spirit_stone_format: null,
    new_player_hints: null,
    quiet_season_mode: null,
    borders: null,
    fight_formation_diagram: null,
    outliner_open: null,
    ...overrides,
  };
}

export function busPatch(bus: BusName, pct: number): SettingsPatch {
  const clamped = Math.round(Math.min(100, Math.max(0, pct)));
  switch (bus) {
    case "Master":
      return partialSettingsPatch({ audio_master: clamped });
    case "Music":
      return partialSettingsPatch({ audio_music: clamped });
    case "Ambience":
      return partialSettingsPatch({ audio_ambience: clamped });
    case "SFX":
      return partialSettingsPatch({ audio_sfx: clamped });
    case "UI":
      return partialSettingsPatch({ audio_ui: clamped });
  }
}

export function resetDefaultsPatch(): SettingsPatch {
  return {
    locale: DEFAULT_SETTINGS.locale,
    audio_mute: DEFAULT_SETTINGS.audio_mute,
    audio_master: DEFAULT_SETTINGS.audio_master,
    audio_music: DEFAULT_SETTINGS.audio_music,
    audio_ambience: DEFAULT_SETTINGS.audio_ambience,
    audio_sfx: DEFAULT_SETTINGS.audio_sfx,
    audio_ui: DEFAULT_SETTINGS.audio_ui,
    tooltip_delay: DEFAULT_SETTINGS.tooltip_delay,
    tooltip_lock_delay: DEFAULT_SETTINGS.tooltip_lock_delay,
    tooltip_close_grace: Math.max(0.3, DEFAULT_SETTINGS.tooltip_close_grace),
    tooltip_warm_window: DEFAULT_SETTINGS.tooltip_warm_window,
    tooltip_depth_max: DEFAULT_SETTINGS.tooltip_depth_max,
    tooltip_lock: [...DEFAULT_SETTINGS.tooltip_lock],
    reduced_motion: DEFAULT_SETTINGS.reduced_motion,
    colorblind: DEFAULT_SETTINGS.colorblind,
    fighter_style: DEFAULT_SETTINGS.fighter_style,
    letter_hotkeys: DEFAULT_SETTINGS.letter_hotkeys,
    vsync: DEFAULT_SETTINGS.vsync,
    fight_speed: DEFAULT_SETTINGS.fight_speed,
    fight_auto_pace: DEFAULT_SETTINGS.fight_auto_pace,
    spirit_stone_format: DEFAULT_SETTINGS.spirit_stone_format,
    new_player_hints: DEFAULT_SETTINGS.new_player_hints,
    quiet_season_mode: DEFAULT_SETTINGS.quiet_season_mode,
    borders: DEFAULT_SETTINGS.borders ?? true,
    fight_formation_diagram: DEFAULT_SETTINGS.fight_formation_diagram ?? true,
    outliner_open: DEFAULT_SETTINGS.outliner_open ?? true,
  };
}

export function settingsLabel(l10n: L10nStore, key: string, fallback: string): string {
  const exact = l10n.tExact(key);
  if (exact !== null) {
    return exact;
  }
  const active = l10n.activeLocale();
  if (active === "en" || active === PSEUDO_LOCALE) {
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) {
      return out;
    }
  }
  return fallback;
}
