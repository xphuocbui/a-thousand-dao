/**
 * Atomic `<userData>/settings.json` persistence, OS locale fallback, display
 * preference clamping (`ui_scale`, `window_mode`), and pure ADR-0007
 * `SettingsPatch` builder for `SimHost` boot and crash-restart replay.
 */

import fs from "node:fs";
import path from "node:path";

export type DesktopDisplayWindowMode = "windowed" | "borderless" | "fullscreen";

export interface DesktopSettingsReadResult {
  found: boolean;
  settings: Record<string, unknown>;
}

const VALID_LOCALES = new Set(["en", "vi", "zh_CN", "en_PSEUDO"]);
const VALID_WINDOW_MODES = new Set<DesktopDisplayWindowMode>([
  "windowed",
  "borderless",
  "fullscreen",
]);
const VALID_LOCK_MODES = new Set(["timer", "middle", "click"]);
const VALID_FIGHT_SPEEDS: readonly number[] = [0.5, 1, 2, 4];
const VALID_STONE_FORMATS = new Set(["plain", "graded"]);
const VALID_QUIET_SEASON_MODES = new Set(["toast", "modal"]);
const BOOL_SETTING_KEYS = [
  "letter_hotkeys",
  "vsync",
  "fight_auto_pace",
  "new_player_hints",
  "borders",
  "fight_formation_diagram",
  "outliner_open",
] as const;
const MAX_SETTINGS_BYTES = 256 * 1024;
const RETRY_DELAYS_MS = [15, 45, 100];
let tmpSeq = 0;

/** Maps an OS locale tag (e.g. `vi-VN`, `zh-Hans-CN`, `en-US`) to `"en" | "vi" | "zh_CN"`. */
export function detectOsLocale(rawLang?: string | null): "en" | "vi" | "zh_CN" {
  const norm = typeof rawLang === "string" ? rawLang.trim().toLowerCase().replace(/_/g, "-") : "";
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
    return 100;
  }
  return Math.round(Math.min(150, Math.max(75, raw)));
}

/** Normalizes `fighter_style` (`"style_c" | "painted"` -> `"style_c"`, `"chibi"` -> `"chibi"`, else `null`). */
export function normalizeDesktopFighterStyle(raw: unknown): "style_c" | "chibi" | null {
  if (typeof raw !== "string") {
    return null;
  }
  const norm = raw.trim().toLowerCase();
  if (norm === "style_c" || norm === "painted") {
    return "style_c";
  }
  if (norm === "chibi") {
    return "chibi";
  }
  return null;
}

/** Normalizes a window display mode onto `"windowed" | "borderless" | "fullscreen"`. */
export function normalizeWindowMode(raw: unknown): DesktopDisplayWindowMode {
  if (typeof raw === "string" && VALID_WINDOW_MODES.has(raw as DesktopDisplayWindowMode)) {
    return raw as DesktopDisplayWindowMode;
  }
  return "windowed";
}

/** Smallest window content area: the UI layout floor (`ui-scaling-rule.md`, v1 `UiScale.MIN_W/MIN_H`). */
export const DESKTOP_WINDOW_FLOOR = { width: 1280, height: 720 } as const;

/**
 * The window's minimum on a display of `displaySize` (DIPs). A display smaller than the floor (1080p at 175 % OS
 * scaling is 1097x617) lowers it, because the OS applies the minimum to fullscreen too and would push the UI off-screen.
 * An axis the OS reports as non-finite or not positive keeps the full floor.
 */
export function resolveDesktopWindowFloor(displaySize: {
  readonly width: number;
  readonly height: number;
}): { width: number; height: number } {
  const clampAxis = (floor: number, size: number): number =>
    Number.isFinite(size) && size >= 1 ? Math.min(floor, Math.floor(size)) : floor;
  return {
    width: clampAxis(DESKTOP_WINDOW_FLOOR.width, displaySize.width),
    height: clampAxis(DESKTOP_WINDOW_FLOOR.height, displaySize.height),
  };
}

/** The `BrowserWindow` surface `applyDesktopWindowMode` drives. */
export interface DesktopWindowModeTarget {
  isDestroyed(): boolean;
  isFullScreen(): boolean;
  setFullScreen(flag: boolean): void;
  isSimpleFullScreen(): boolean;
  setSimpleFullScreen(flag: boolean): void;
  setMenuBarVisibility(visible: boolean): void;
}

/**
 * Applies a display mode to the live window without rebuilding it (`frame` is fixed at creation, and a new
 * window would drop the brokered sim port). On Windows and Linux, Chromium fullscreen is a borderless window
 * at the display bounds with the native frame removed, never an exclusive mode, so `borderless` shares it.
 * macOS fullscreen moves to its own Space; `borderless` there uses frameless simple fullscreen instead.
 */
export function applyDesktopWindowMode(
  win: DesktopWindowModeTarget,
  mode: DesktopDisplayWindowMode,
  platform: NodeJS.Platform = process.platform,
): boolean {
  if (win.isDestroyed()) {
    return false;
  }
  try {
    const useSimple = platform === "darwin" && mode === "borderless";
    const useFull = mode !== "windowed" && !useSimple;
    win.setMenuBarVisibility(false);
    // Leave the old mode before entering the new one; every settings save re-applies, so skip no-ops.
    if (platform === "darwin" && !useSimple && win.isSimpleFullScreen()) {
      win.setSimpleFullScreen(false);
    }
    if (win.isFullScreen() !== useFull) {
      win.setFullScreen(useFull);
    }
    if (useSimple && !win.isSimpleFullScreen()) {
      win.setSimpleFullScreen(true);
    }
    return true;
  } catch {
    return false;
  }
}

/** Builds default desktop settings with OS-locale fallback (100% ADR-0007 pure; zero `retreat_*`). */
export function buildDefaultDesktopSettings(osLocale?: string | null): Record<string, unknown> {
  // Defaults mirror v1 `ui_windows.json` and Rust `SettingsView::default` (`audio_* = 80`, fullscreen).
  return {
    locale: detectOsLocale(osLocale),
    audio_mute: false,
    audio_master: 80,
    audio_music: 80,
    audio_ambience: 80,
    audio_sfx: 80,
    audio_ui: 80,
    tooltip_delay: 0.3,
    tooltip_lock_delay: 1.0,
    tooltip_close_grace: 0.3,
    tooltip_warm_window: 0.5,
    tooltip_depth_max: 5,
    tooltip_lock: ["timer", "middle", "click"],
    reduced_motion: false,
    colorblind: false,
    fighter_style: "style_c",
    letter_hotkeys: true,
    vsync: true,
    fight_speed: 1,
    fight_auto_pace: true,
    spirit_stone_format: "plain",
    new_player_hints: true,
    quiet_season_mode: "toast",
    borders: true,
    fight_formation_diagram: true,
    outliner_open: true,
    ui_scale: 100,
    window_mode: "fullscreen",
  };
}

/** Sanitizes persisted settings JSON, stripping removed `retreat_*` and invalid keys. */
export function sanitizeDesktopSettings(raw: unknown): Record<string, unknown> {
  if (typeof raw !== "object" || raw === null || Array.isArray(raw)) {
    return {};
  }
  const rec = raw as Record<string, unknown>;
  const out: Record<string, unknown> = {};

  if (typeof rec["locale"] === "string" && VALID_LOCALES.has(rec["locale"])) {
    out["locale"] = rec["locale"];
  }
  if (typeof rec["audio_mute"] === "boolean") {
    out["audio_mute"] = rec["audio_mute"];
  }
  for (const key of [
    "audio_master",
    "audio_music",
    "audio_ambience",
    "audio_sfx",
    "audio_ui",
  ] as const) {
    const val = rec[key];
    if (typeof val === "number" && Number.isFinite(val)) {
      out[key] = Math.round(Math.min(100, Math.max(0, val)));
    }
  }
  const secBounds: ReadonlyArray<readonly [string, number, number]> = [
    ["tooltip_delay", 0, 2],
    ["tooltip_lock_delay", 0.5, 3],
    ["tooltip_close_grace", 0.3, 2],
    ["tooltip_warm_window", 0, 2],
  ];
  for (const [key, lo, hi] of secBounds) {
    const val = rec[key];
    if (typeof val === "number" && Number.isFinite(val)) {
      out[key] = Math.min(hi, Math.max(lo, val));
    }
  }
  if (typeof rec["tooltip_depth_max"] === "number" && Number.isFinite(rec["tooltip_depth_max"])) {
    out["tooltip_depth_max"] = Math.round(Math.min(5, Math.max(1, rec["tooltip_depth_max"])));
  }
  if (Array.isArray(rec["tooltip_lock"])) {
    const hadInput = rec["tooltip_lock"].length > 0;
    const valid: string[] = [];
    for (const mode of rec["tooltip_lock"]) {
      if (typeof mode !== "string") continue;
      const trimmed = mode.trim();
      if (VALID_LOCK_MODES.has(trimmed) && !valid.includes(trimmed)) {
        valid.push(trimmed);
      }
    }
    if (!hadInput || valid.length > 0) {
      out["tooltip_lock"] = valid;
    }
  }
  if (typeof rec["reduced_motion"] === "boolean") {
    out["reduced_motion"] = rec["reduced_motion"];
  }
  if (typeof rec["colorblind"] === "boolean") {
    out["colorblind"] = rec["colorblind"];
  }
  const normFighterStyle = normalizeDesktopFighterStyle(rec["fighter_style"]);
  if (normFighterStyle !== null) {
    out["fighter_style"] = normFighterStyle;
  }
  // IC-W15-M1-SETTINGS: 7 additive v1 `SettingsView` fields, validated like `SettingsView::apply_patch`.
  for (const key of BOOL_SETTING_KEYS) {
    if (typeof rec[key] === "boolean") {
      out[key] = rec[key];
    }
  }
  const speed = typeof rec["fight_speed"] === "number" ? rec["fight_speed"] : Number.NaN;
  const canonicalSpeed = VALID_FIGHT_SPEEDS.find((v) => Math.abs(v - speed) < 1e-9);
  if (canonicalSpeed !== undefined) {
    out["fight_speed"] = canonicalSpeed;
  }
  const stoneFmt = typeof rec["spirit_stone_format"] === "string" ? rec["spirit_stone_format"].trim() : "";
  if (VALID_STONE_FORMATS.has(stoneFmt)) {
    out["spirit_stone_format"] = stoneFmt;
  }
  const quietMode = typeof rec["quiet_season_mode"] === "string" ? rec["quiet_season_mode"].trim() : "";
  if (VALID_QUIET_SEASON_MODES.has(quietMode)) {
    out["quiet_season_mode"] = quietMode;
  }
  if (typeof rec["ui_scale"] === "number" && Number.isFinite(rec["ui_scale"])) {
    out["ui_scale"] = clampUiScale(rec["ui_scale"]);
  }
  if (
    typeof rec["window_mode"] === "string" &&
    VALID_WINDOW_MODES.has(rec["window_mode"] as DesktopDisplayWindowMode)
  ) {
    out["window_mode"] = normalizeWindowMode(rec["window_mode"]);
  }
  if (
    typeof rec["profile"] === "object" &&
    rec["profile"] !== null &&
    !Array.isArray(rec["profile"])
  ) {
    const prof = rec["profile"] as Record<string, unknown>;
    const cleanProf: Record<string, unknown> = {};
    if (Array.isArray(prof["achievements"])) {
      cleanProf["achievements"] = Array.from(
        new Set(
          prof["achievements"].filter(
            (id): id is string => typeof id === "string" && id.length > 0 && id.length <= 64,
          ),
        ),
      ).slice(0, 512);
    }
    if (
      typeof prof["completed_runs"] === "number" &&
      Number.isInteger(prof["completed_runs"]) &&
      prof["completed_runs"] >= 0
    ) {
      cleanProf["completed_runs"] = prof["completed_runs"];
    }
    if (Object.keys(cleanProf).length > 0) {
      out["profile"] = cleanProf;
    }
  }
  return out;
}

/** Builds a pure ADR-0007 `SettingsPatch` for `SimHost` boot / crash-restart replay. */
export function buildSimSettingsPatch(
  persisted: Record<string, unknown>,
  osLocale?: string | null,
): Record<string, unknown> {
  const clean = sanitizeDesktopSettings(persisted);
  return {
    locale: typeof clean["locale"] === "string" ? clean["locale"] : detectOsLocale(osLocale),
    audio_mute: typeof clean["audio_mute"] === "boolean" ? clean["audio_mute"] : null,
    audio_master: typeof clean["audio_master"] === "number" ? clean["audio_master"] : null,
    audio_music: typeof clean["audio_music"] === "number" ? clean["audio_music"] : null,
    audio_ambience: typeof clean["audio_ambience"] === "number" ? clean["audio_ambience"] : null,
    audio_sfx: typeof clean["audio_sfx"] === "number" ? clean["audio_sfx"] : null,
    audio_ui: typeof clean["audio_ui"] === "number" ? clean["audio_ui"] : null,
    tooltip_delay: typeof clean["tooltip_delay"] === "number" ? clean["tooltip_delay"] : null,
    tooltip_lock_delay:
      typeof clean["tooltip_lock_delay"] === "number" ? clean["tooltip_lock_delay"] : null,
    tooltip_close_grace:
      typeof clean["tooltip_close_grace"] === "number" ? clean["tooltip_close_grace"] : null,
    tooltip_warm_window:
      typeof clean["tooltip_warm_window"] === "number" ? clean["tooltip_warm_window"] : null,
    tooltip_depth_max:
      typeof clean["tooltip_depth_max"] === "number" ? clean["tooltip_depth_max"] : null,
    tooltip_lock: Array.isArray(clean["tooltip_lock"]) ? clean["tooltip_lock"] : null,
    reduced_motion: typeof clean["reduced_motion"] === "boolean" ? clean["reduced_motion"] : null,
    colorblind: typeof clean["colorblind"] === "boolean" ? clean["colorblind"] : null,
    fighter_style: typeof clean["fighter_style"] === "string" ? clean["fighter_style"] : null,
    letter_hotkeys: typeof clean["letter_hotkeys"] === "boolean" ? clean["letter_hotkeys"] : null,
    vsync: typeof clean["vsync"] === "boolean" ? clean["vsync"] : null,
    fight_speed: typeof clean["fight_speed"] === "number" ? clean["fight_speed"] : null,
    fight_auto_pace:
      typeof clean["fight_auto_pace"] === "boolean" ? clean["fight_auto_pace"] : null,
    spirit_stone_format:
      typeof clean["spirit_stone_format"] === "string" ? clean["spirit_stone_format"] : null,
    new_player_hints:
      typeof clean["new_player_hints"] === "boolean" ? clean["new_player_hints"] : null,
    quiet_season_mode:
      typeof clean["quiet_season_mode"] === "string" ? clean["quiet_season_mode"] : null,
    borders: typeof clean["borders"] === "boolean" ? clean["borders"] : null,
    fight_formation_diagram:
      typeof clean["fight_formation_diagram"] === "boolean"
        ? clean["fight_formation_diagram"]
        : null,
    outliner_open: typeof clean["outliner_open"] === "boolean" ? clean["outliner_open"] : null,
  };
}

/**
 * Synchronously reads `<userDataDir>/settings.json` before `app.whenReady()` to honor `vsync`
 * (`IC-W16-M4-02`). Returns `true` unless persisted JSON explicitly sets `"vsync": false`.
 */
export function readInitialVsyncPreference(userDataDir: string): boolean {
  try {
    const loaded = readSettingsFile(path.join(userDataDir, "settings.json"));
    return loaded.settings["vsync"] !== false;
  } catch {
    return true;
  }
}

interface CachedSettingsEntry {
  found: boolean;
  sanitized: Record<string, unknown>;
  size: number;
  mtimeMs: number;
}

const settingsReadCache = new Map<string, CachedSettingsEntry>();

function settingsCacheKey(settingsPath: string): string {
  const resolved = path.resolve(settingsPath);
  return process.platform === "win32" ? resolved.toLowerCase() : resolved;
}

function cloneSanitizedSettings(src: Record<string, unknown>): Record<string, unknown> {
  const copy: Record<string, unknown> = { ...src };
  if (Array.isArray(src["tooltip_lock"])) {
    copy["tooltip_lock"] = [...src["tooltip_lock"]];
  }
  const prof = src["profile"];
  if (typeof prof === "object" && prof !== null && !Array.isArray(prof)) {
    const p = prof as Record<string, unknown>;
    copy["profile"] = {
      ...p,
      ...(Array.isArray(p["achievements"]) ? { achievements: [...p["achievements"]] } : {}),
    };
  }
  return copy;
}

/** Clears cached `settings.json` reads for `settingsPath` (or all paths when omitted). */
export function invalidateSettingsCache(settingsPath?: string): void {
  if (settingsPath === undefined) {
    settingsReadCache.clear();
  } else {
    settingsReadCache.delete(settingsCacheKey(settingsPath));
  }
}

/**
 * Reads `<userData>/settings.json` (cached per process, validated via `lstat`, and invalidated on write),
 * falling back cleanly to OS-locale defaults when absent, symlinked, oversized, or corrupted.
 */
export function readSettingsFile(
  settingsPath: string,
  osLocale?: string | null,
  options?: { bypassCache?: boolean },
): DesktopSettingsReadResult {
  const defaults = buildDefaultDesktopSettings(osLocale);
  const key = settingsCacheKey(settingsPath);
  let stat: fs.Stats;
  try {
    stat = fs.lstatSync(settingsPath);
  } catch {
    settingsReadCache.delete(key);
    return { found: false, settings: defaults };
  }
  if (!stat.isFile() || stat.size === 0 || stat.size > MAX_SETTINGS_BYTES) {
    settingsReadCache.delete(key);
    return { found: false, settings: defaults };
  }
  if (options?.bypassCache !== true) {
    const cached = settingsReadCache.get(key);
    if (cached !== undefined && cached.size === stat.size && cached.mtimeMs === stat.mtimeMs) {
      return cached.found
        ? { found: true, settings: { ...defaults, ...cloneSanitizedSettings(cached.sanitized) } }
        : { found: false, settings: defaults };
    }
  }
  try {
    const parsed: unknown = JSON.parse(fs.readFileSync(settingsPath, "utf8"));
    const sanitized = sanitizeDesktopSettings(parsed);
    if (Object.keys(sanitized).length === 0) {
      settingsReadCache.set(key, { found: false, sanitized: {}, size: stat.size, mtimeMs: stat.mtimeMs });
      return { found: false, settings: defaults };
    }
    settingsReadCache.set(key, {
      found: true,
      sanitized: cloneSanitizedSettings(sanitized),
      size: stat.size,
      mtimeMs: stat.mtimeMs,
    });
    return { found: true, settings: { ...defaults, ...cloneSanitizedSettings(sanitized) } };
  } catch {
    settingsReadCache.set(key, { found: false, sanitized: {}, size: stat.size, mtimeMs: stat.mtimeMs });
    return { found: false, settings: defaults };
  }
}

function isPlainRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function delayAsync(ms: number): Promise<void> {
  return new Promise((resolve) => {
    setTimeout(resolve, ms);
  });
}

const settingsQueues = new Map<string, Promise<void>>();

/** Resolves once every queued `settings.json` write has settled, bounded by `timeoutMs` (`before-quit` drain). */
export async function drainAllSettingsWrites(timeoutMs = 2000): Promise<void> {
  const pending = Array.from(settingsQueues.values());
  if (pending.length === 0) {
    return;
  }
  const timeout = new Promise<void>((resolve) => {
    const timer = setTimeout(resolve, timeoutMs);
    timer.unref();
  });
  await Promise.race([Promise.allSettled(pending).then(() => undefined), timeout]);
}

function enqueueSettingsWrite<T>(settingsPath: string, task: () => Promise<T>): Promise<T> {
  const resolved = path.resolve(settingsPath);
  const key = process.platform === "win32" ? resolved.toLowerCase() : resolved;
  const prev = settingsQueues.get(key) ?? Promise.resolve();
  const run = prev.catch(() => undefined).then(task);
  const tail = run.then(
    () => undefined,
    () => undefined,
  );
  settingsQueues.set(key, tail);
  void tail.finally(() => {
    if (settingsQueues.get(key) === tail) {
      settingsQueues.delete(key);
    }
  });
  return run;
}

/**
 * Atomically persists sanitized settings JSON (`tmp -> fsync -> rename`), merging
 * onto any valid existing fields so display prefs are not lost on partial writes.
 */
export async function writeSettingsFile(
  settingsPath: string,
  rawSettings: unknown,
  osLocale?: string | null,
): Promise<boolean> {
  const incoming = sanitizeDesktopSettings(rawSettings);
  if (Object.keys(incoming).length === 0) {
    return false;
  }
  return enqueueSettingsWrite(settingsPath, async () => {
    const existing = readSettingsFile(settingsPath, osLocale, { bypassCache: true });
    const base = existing.found ? existing.settings : buildDefaultDesktopSettings(osLocale);
    const mergedRaw: Record<string, unknown> = { ...base, ...incoming };
    // RC15-6-06: deep-merge `profile` so a partial write never wipes sibling profile fields.
    const oldProfile = base["profile"];
    const newProfile = incoming["profile"];
    if (isPlainRecord(oldProfile) && isPlainRecord(newProfile)) {
      mergedRaw["profile"] = { ...oldProfile, ...newProfile };
    }
    const merged = sanitizeDesktopSettings(mergedRaw);
    const payload = JSON.stringify(merged, null, 2) + "\n";

    tmpSeq += 1;
    const tmpPath = `${settingsPath}.${process.pid}.${Date.now()}.${tmpSeq}.tmp`;
    let fh: fs.promises.FileHandle | null = null;
    try {
      await fs.promises.mkdir(path.dirname(settingsPath), { recursive: true });
      fh = await fs.promises.open(tmpPath, "w");
      await fh.writeFile(payload, "utf8");
      await fh.sync();
      await fh.close();
      fh = null;

      let lastErr: unknown = null;
      for (let attempt = 0; attempt <= RETRY_DELAYS_MS.length; attempt += 1) {
        try {
          await fs.promises.rename(tmpPath, settingsPath);
          invalidateSettingsCache(settingsPath);
          return true;
        } catch (err: unknown) {
          lastErr = err;
          const code =
            typeof err === "object" && err !== null && "code" in err
              ? String((err as { code?: unknown }).code ?? "")
              : "";
          if (
            attempt < RETRY_DELAYS_MS.length &&
            (code === "EPERM" || code === "EBUSY" || code === "EACCES")
          ) {
            await delayAsync(RETRY_DELAYS_MS[attempt] ?? 15);
            continue;
          }
          throw err;
        }
      }
      throw lastErr;
    } catch {
      if (fh !== null) {
        try {
          await fh.close();
        } catch {
          // Best-effort close.
        }
      }
      try {
        await fs.promises.rm(tmpPath, { force: true });
      } catch {
        // Best-effort temp cleanup.
      }
      return false;
    }
  });
}
