/**
 * Wave 15 Stage S2c (`U02`) — Migrated v1 UI Contract Tests:
 * Save UI Hardening, Rolling Autosave Ring, GameMenu & Title/Settings Contracts.
 *
 * Migrated from v1 oracle suites:
 * - `unit/ui/save_ui_hardening_test.gd`
 * - `unit/ui/ui_game_menu_test.gd`
 * - `unit/ui/ui_title_screen_and_settings_test.gd`
 *
 * Pure Node test runner (`node --test`), strict typing, pure LF, `<= 600` LOC.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { SaveSlotDto } from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const DATA_DIR = path.resolve(HERE, "../../../../assets/data");

const {
  DEFAULT_SLOT_MAX_BYTES,
  DEFAULT_SLOT_STEM,
  MIN_SLOT_MAX_BYTES,
  RESERVED_SLOT_PREFIX,
  fold,
  isWindowsReserved,
  safeSlotStem,
  toNfc,
} = await import("../src/l10n/text_norm.js");
const {
  MEMORY_SLOT_STORE,
  base64ByteLength,
  base64ToUint8Array,
  deleteOpfsSlot,
  isAutosaveSlotId,
  listPersistedSlots,
  nextFreeSlotId,
  persistWebAutosaveRing,
  readOpfsSlot,
  saveNamedSlotFromHost,
  uint8ArrayToBase64,
  writeOpfsSlot,
} = await import("../src/ui/overlays/game_menu_storage.js");
const {
  DEFAULT_DISPLAY_PREFS,
  LOCAL_SETTINGS_STORAGE_KEY,
  WINDOW_MODE_OPTIONS,
  applyDisplayPrefsToDocument,
  buildSettingsReplayPatch,
  clampUiScale,
  detectOsLocale,
  extractRetreatWakePrefs,
  loadPersistedSettings,
  loadPersistedSettingsSync,
  mergePersistedSettings,
  normalizeWindowMode,
  patchPersistedSettings,
  resetDefaultsPatch,
  resetPersistedSettingsCacheForTest,
  sanitizePersistedSettings,
  savePersistedSettings,
} = await import("../src/ui/settings/settings_helpers.js");
const {
  STORYTELLER_PRESETS,
  STORYTELLER_PRESET_IDS,
  normalizeStorytellerPresetId,
  resolveStorytellerPresetLabel,
} = await import("../src/ui/overlays/storyteller_presets.js");

function makeMemoryStorage(): Storage {
  const map = new Map<string, string>();
  return {
    get length() {
      return map.size;
    },
    clear() {
      map.clear();
    },
    getItem(k: string) {
      return map.get(k) ?? null;
    },
    key(i: number) {
      return Array.from(map.keys())[i] ?? null;
    },
    removeItem(k: string) {
      map.delete(k);
    },
    setItem(k: string, v: string) {
      map.set(k, v);
    },
  };
}

function makeFakeOpfs(options: { readonly failMetaWrite?: boolean; readonly failDelete?: boolean } = {}) {
  const files = new Map<string, string>();
  const dirHandle = {
    async getFileHandle(name: string, opts?: { create?: boolean }) {
      if (!opts?.create && !files.has(name)) {
        throw new DOMException("NotFoundError", "NotFoundError");
      }
      return {
        kind: "file" as const,
        async getFile() {
          return { async text() { return files.get(name) ?? ""; } };
        },
        async createWritable() {
          let buf = "";
          return {
            async write(data: string) {
              if (options.failMetaWrite === true && name.endsWith(".meta.json")) {
                throw new Error("Simulated disk full during metadata write");
              }
              buf += data;
            },
            async close() {
              files.set(name, buf);
            },
          };
        },
      };
    },
    async removeEntry(name: string) {
      if (options.failDelete === true) {
        throw new Error("Simulated EACCES delete failure");
      }
      if (!files.has(name)) {
        throw new DOMException("NotFoundError", "NotFoundError");
      }
      files.delete(name);
    },
    async *entries() {
      for (const [name, content] of files.entries()) {
        yield [
          name,
          {
            kind: "file" as const,
            async getFile() {
              return { async text() { return content; } };
            },
          },
        ] as const;
      }
    },
  };
  return {
    files,
    navigatorStorage: {
      async getDirectory() {
        return {
          async getDirectoryHandle() {
            return dirHandle;
          },
        };
      },
    },
  };
}

function makeSlotMeta(slotId: string, overrides: Partial<SaveSlotDto> = {}): SaveSlotDto {
  return {
    slot_id: slotId,
    label: slotId,
    year: 1200,
    season: 0,
    seed: "7",
    byte_len: 12,
    schema_version: 2,
    is_autosave: isAutosaveSlotId(slotId),
    ...overrides,
  };
}

describe("U02 — Save Slot Stem Sanitization & Windows DOS Device Defense", () => {
  it("blocks all 22 Windows DOS reserved device stems (case-insensitive & extension-stripped)", () => {
    const all22 = [
      "CON", "PRN", "AUX", "NUL",
      "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
      "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
    ];
    for (const dev of all22) {
      assert.equal(isWindowsReserved(dev), true, `${dev} reserved`);
      assert.equal(isWindowsReserved(dev.toLowerCase()), true, `${dev.toLowerCase()} reserved`);
      assert.equal(isWindowsReserved(`${dev}.ttd2`), true, `${dev}.ttd2 reserved`);
      assert.equal(isWindowsReserved(`${dev}.meta.json`), true, `${dev}.meta.json reserved`);
      const safe = safeSlotStem(dev);
      assert.equal(safe, `${RESERVED_SLOT_PREFIX}${dev.toLowerCase()}`, `safeSlotStem(${dev}) prefixes slot_`);
      assert.equal(isWindowsReserved(safe), false, `prefixed stem ${safe} is safe`);
    }
    assert.equal(isWindowsReserved(""), false);
    assert.equal(isWindowsReserved("con1"), false);
    assert.equal(isWindowsReserved("slot_con"), false);

    // Vietnamese words that fold to DOS reserved stems MUST also be prefixed!
    assert.equal(safeSlotStem("Còn"), "slot_con");
    assert.equal(safeSlotStem("Côn"), "slot_con");
  });

  it("canonicalizes NFD Vietnamese, folds diacritics, strips control chars, and enforces 64-byte UTF-8 cap", () => {
    assert.equal(safeSlotStem("  Lâm — Trúc Cơ #2!  "), "lam_truc_co_2");
    assert.equal(safeSlotStem("L\u0061\u0302m Phong"), "lam_phong");
    assert.equal(toNfc("a\u0302\u0301"), "ấ");
    assert.equal(fold("Đạo Hữu — Trúc Cơ"), "dao huu — truc co");
    assert.equal(safeSlotStem(".."), DEFAULT_SLOT_STEM);
    assert.equal(safeSlotStem("\u0001\u001f\u007f"), DEFAULT_SLOT_STEM);
    assert.equal(safeSlotStem("   ***   "), DEFAULT_SLOT_STEM);

    // Pure CJK produces deterministic FNV-1a hex stem without splitting multi-byte chars.
    const cjkA = safeSlotStem("太上忘情道君");
    const cjkB = safeSlotStem("太上忘情道君");
    assert.equal(cjkA, cjkB);
    assert.match(cjkA, /^save_[0-9a-f]{8}$/);
    assert.ok(new TextEncoder().encode(cjkA).byteLength <= DEFAULT_SLOT_MAX_BYTES);

    // 120-char ASCII and long Vietnamese inputs stay strictly <= 64 UTF-8 bytes (and respect MIN_SLOT_MAX_BYTES).
    const longAscii = safeSlotStem("a".repeat(120));
    assert.ok(new TextEncoder().encode(longAscii).byteLength <= DEFAULT_SLOT_MAX_BYTES);
    const longVi = safeSlotStem("Đạo Hữu Trường Sinh Bất Lão " + "Ất ".repeat(30));
    assert.ok(new TextEncoder().encode(longVi).byteLength <= DEFAULT_SLOT_MAX_BYTES);
    assert.equal(longVi.endsWith("_"), false);
    const tightCap = safeSlotStem("x".repeat(40), 4);
    assert.equal(new TextEncoder().encode(tightCap).byteLength, MIN_SLOT_MAX_BYTES);
  });
});

describe("U02 — nextFreeSlotId, Rolling Autosave Ring & OPFS Hardening", () => {
  it("nextFreeSlotId allocates lowest unused manual slot_N and isAutosaveSlotId guards rolling autosaves", () => {
    assert.equal(nextFreeSlotId([]), "slot_1");
    assert.equal(nextFreeSlotId(["slot_1", "slot_2"]), "slot_3");
    assert.equal(nextFreeSlotId(["SLOT_1", "Slot_2"]), "slot_3", "case-insensitive Windows/macOS collision guard");
    assert.equal(nextFreeSlotId(["SLOT_2", "slot_1", "Slot_4"]), "slot_3", "case-insensitive lowest free gap");
    assert.equal(nextFreeSlotId(["slot_1", "slot_3", "slot_2"]), "slot_4");
    assert.equal(nextFreeSlotId(["slot_2", "slot_3"]), "slot_1", "fills gap at slot_1");
    assert.equal(nextFreeSlotId(["autosave_1", "autosave_2", "hero_run"]), "slot_1", "ignores autosaves and named slots");
    assert.equal(nextFreeSlotId(["slot_0", "slot_-1", "slot_abc"]), "slot_1", "ignores non-positive/invalid slot IDs");

    // Autosave protection regex.
    assert.equal(isAutosaveSlotId("autosave"), true);
    assert.equal(isAutosaveSlotId("autosave_1"), true);
    assert.equal(isAutosaveSlotId("autosave_2"), true);
    assert.equal(isAutosaveSlotId("autosave_3"), true);
    assert.equal(isAutosaveSlotId("autosave_quit"), true);
    assert.equal(isAutosaveSlotId("AUTOSAVE_1"), true);
    assert.equal(isAutosaveSlotId("slot_1"), false);
    assert.equal(isAutosaveSlotId("my_autosave_backup"), false);

    // ui_windows.json rolling autosave config integrity.
    const wcfg = JSON.parse(fs.readFileSync(path.join(DATA_DIR, "ui_windows.json"), "utf8")) as {
      schema_version: number;
      saves: { autosave_interval_seasons: number; autosave_slots: number; autosave_on_quit: boolean };
    };
    assert.ok(wcfg.schema_version >= 1);
    assert.ok(wcfg.saves.autosave_interval_seasons >= 1);
    assert.ok(wcfg.saves.autosave_slots >= 2);
    assert.equal(typeof wcfg.saves.autosave_on_quit, "boolean");
  });

  it("OPFS failed metadata write restores prior bytes, delete propagates errors, and rolling ring leaves manual slots intact", async () => {
    const prevWin = (globalThis as { window?: unknown }).window;
    const prevNav = Object.getOwnPropertyDescriptor(globalThis, "navigator");
    const storage = makeMemoryStorage();
    const fakeOpfs = makeFakeOpfs({ failMetaWrite: false });

    (globalThis as { window?: unknown }).window = { localStorage: storage };
    Object.defineProperty(globalThis, "navigator", {
      value: { storage: fakeOpfs.navigatorStorage },
      configurable: true,
      writable: true,
    });
    MEMORY_SLOT_STORE.clear();

    try {
      // Seed a manual slot and verify base64 byte-length helpers.
      const manualPayload = uint8ArrayToBase64(new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]));
      assert.equal(base64ByteLength(manualPayload), 8);
      assert.deepEqual(Array.from(base64ToUint8Array(manualPayload)), [1, 2, 3, 4, 5, 6, 7, 8]);

      const wManual = await writeOpfsSlot("slot_1", manualPayload, makeSlotMeta("slot_1", { label: "Manual Hero" }));
      assert.equal(wManual.ok, true);
      assert.equal(wManual.backend, "opfs");

      // Rolling autosave ring wraps 1 -> 2 -> 3 -> 1 and NEVER touches manual slot_1.
      for (const n of [1, 2, 3, 4]) {
        const b64 = btoa(`AUTO_${n}`);
        const res = await persistWebAutosaveRing(n, b64, 1200 + n, n % 4, "7");
        assert.equal(res.ok, true);
      }
      assert.equal(await readOpfsSlot("slot_1"), manualPayload, "manual slot untouched by rolling autosave ring");
      assert.equal(await readOpfsSlot("autosave_1"), btoa("AUTO_4"), "slot 4 wrapped back to autosave_1");
      assert.equal(await readOpfsSlot("autosave_2"), btoa("AUTO_2"));
      assert.equal(await readOpfsSlot("autosave_3"), btoa("AUTO_3"));

      const listed = await listPersistedSlots();
      const ids = listed.map((s) => s.slot_id);
      assert.ok(ids.includes("slot_1") && ids.includes("autosave_1") && ids.includes("autosave_2") && ids.includes("autosave_3"));

      // Failed metadata write during overwrite MUST restore prior payload bytes (never destroy existing save).
      const failMetaOpfs = makeFakeOpfs({ failMetaWrite: true });
      failMetaOpfs.files.set("slot_1.ttd2.b64", manualPayload);
      failMetaOpfs.files.set("slot_1.meta.json", JSON.stringify(makeSlotMeta("slot_1")));
      Object.defineProperty(globalThis, "navigator", {
        value: { storage: failMetaOpfs.navigatorStorage },
        configurable: true,
        writable: true,
      });
      // Remove localStorage so fallback cannot mask the OPFS failure.
      (globalThis as { window?: unknown }).window = {};
      const failedWrite = await writeOpfsSlot("slot_1", btoa("CORRUPT_NEW"), makeSlotMeta("slot_1"));
      assert.equal(failedWrite.ok, false);
      assert.equal(failMetaOpfs.files.get("slot_1.ttd2.b64"), manualPayload, "prior save bytes restored after metadata failure");

      // Real storage error during deleteOpfsSlot propagates ok=false with error message.
      const failDelOpfs = makeFakeOpfs({ failDelete: true });
      Object.defineProperty(globalThis, "navigator", {
        value: { storage: failDelOpfs.navigatorStorage },
        configurable: true,
        writable: true,
      });
      const delRes = await deleteOpfsSlot("slot_1");
      assert.equal(delRes.ok, false);
      assert.ok((delRes.error ?? "").includes("EACCES"));

      // saveNamedSlotFromHost rejects non-save_snapshot replies cleanly without corrupting store.
      (globalThis as { window?: unknown }).window = { localStorage: storage };
      Object.defineProperty(globalThis, "navigator", {
        value: { storage: fakeOpfs.navigatorStorage },
        configurable: true,
        writable: true,
      });
      const badSave = await saveNamedSlotFromHost(async () => ({ kind: "error" }), "slot_9", "Bad", 1200, 0);
      assert.equal(badSave, false);
      const okSave = await saveNamedSlotFromHost(
        async () => ({ kind: "save_snapshot", ttd2_base64: btoa("SNAP_OK") }),
        "slot_9",
        "Good",
        1201,
        1,
      );
      assert.equal(okSave, true);
      assert.equal(await readOpfsSlot("slot_9"), btoa("SNAP_OK"));
    } finally {
      MEMORY_SLOT_STORE.clear();
      (globalThis as { window?: unknown }).window = prevWin;
      if (prevNav !== undefined) {
        Object.defineProperty(globalThis, "navigator", prevNav);
      } else {
        delete (globalThis as { navigator?: unknown }).navigator;
      }
    }
  });
});

describe("U02 — Settings Sanitization, Display Persistence & Storyteller Presets", () => {
  it("clamps all numeric/enum settings, strips retreat_* from global settings, and persists display prefs", async () => {
    const sanitized = sanitizePersistedSettings({
      locale: "invalid_loc",
      audio_master: 140,
      audio_music: -20,
      audio_sfx: Number.NaN,
      tooltip_delay: 9.0,
      tooltip_lock_delay: 0.1,
      tooltip_close_grace: 0.0,
      tooltip_depth_max: 99,
      tooltip_lock: ["timer", "bogus", "timer", "middle"],
      fight_speed: 2.1,
      spirit_stone_format: "bogus",
      quiet_season_mode: "modal",
      ui_scale: 250,
      window_mode: "bogus_mode",
      vsync: false,
      retreat_wake_on_event: false,
      retreat_max_seasons: 99,
    });

    assert.equal(sanitized.locale, undefined, "invalid locale dropped");
    assert.equal(sanitized.audio_master, 100, "audio_master clamped <= 100");
    assert.equal(sanitized.audio_music, 0, "audio_music clamped >= 0");
    assert.equal(sanitized.audio_sfx, undefined, "NaN dropped");
    assert.equal(sanitized.tooltip_delay, 2, "tooltip_delay clamped <= 2");
    assert.equal(sanitized.tooltip_lock_delay, 0.5, "tooltip_lock_delay clamped >= 0.5");
    assert.equal(sanitized.tooltip_close_grace, 0.3, "tooltip_close_grace clamped >= 0.3");
    assert.equal(sanitized.tooltip_depth_max, 5, "tooltip_depth_max clamped <= 5");
    assert.deepEqual(sanitized.tooltip_lock, ["timer", "middle"], "deduped valid lock modes");
    assert.equal(sanitized.fight_speed, 2.0, "fight_speed snapped to nearest allowed step");
    assert.equal(sanitized.spirit_stone_format, undefined, "invalid stone format dropped");
    assert.equal(sanitized.quiet_season_mode, "modal");
    assert.equal(sanitized.ui_scale, 150, "ui_scale clamped <= 150");
    assert.equal(sanitized.window_mode, undefined, "invalid window_mode dropped");
    assert.equal(sanitized.vsync, false);
    assert.equal(Object.hasOwn(sanitized, "retreat_wake_on_event"), false, "retreat_* stripped from global settings");

    assert.equal(clampUiScale(10), 75);
    assert.equal(clampUiScale(115), 115);
    assert.equal(clampUiScale("bad"), DEFAULT_DISPLAY_PREFS.ui_scale);
    assert.equal(normalizeWindowMode("borderless"), "borderless");
    assert.equal(normalizeWindowMode("unknown"), "fullscreen");
    assert.equal(WINDOW_MODE_OPTIONS.length, 3);

    const defaults = resetDefaultsPatch();
    assert.equal(defaults.vsync, true);
    assert.equal(defaults.fight_speed, 1.0);
    assert.equal(defaults.fight_auto_pace, true);
    assert.equal(defaults.spirit_stone_format, "plain");

    // Retreat wake prefs extract safely from WorldSummaryView and clamp max_seasons to [1, 200].
    const wake = extractRetreatWakePrefs({
      retreat_wake_on_event: false,
      retreat_wake_on_season_cap: true,
      retreat_max_seasons: 500,
    } as never);
    assert.deepEqual(wake, { wake_on_event: false, wake_on_season_cap: true, max_seasons: 200 });
    assert.deepEqual(extractRetreatWakePrefs(null), {
      wake_on_event: true,
      wake_on_season_cap: true,
      max_seasons: 20,
    });

    // Persistence round-trip + mergePersistedSettings + applyDisplayPrefsToDocument.
    const prevStorage = (globalThis as { localStorage?: unknown }).localStorage;
    const prevWin = (globalThis as { window?: unknown }).window;
    const prevDoc = (globalThis as { document?: unknown }).document;
    const store = makeMemoryStorage();
    const cssProps = new Map<string, string>();
    const appliedModes: string[] = [];
    (globalThis as { localStorage?: unknown }).localStorage = store;
    (globalThis as { window?: unknown }).window = {
      ttdDesktop: {
        async setWindowMode(mode: string) {
          appliedModes.push(mode);
        },
      },
    };
    (globalThis as { document?: unknown }).document = {
      documentElement: {
        style: {
          setProperty(k: string, v: string) {
            cssProps.set(k, v);
          },
        },
      },
    };
    resetPersistedSettingsCacheForTest();
    try {
      await savePersistedSettings({ locale: "vi", ui_scale: 125, window_mode: "windowed", vsync: false });
      assert.ok(store.getItem(LOCAL_SETTINGS_STORAGE_KEY) !== null);
      const loaded = await loadPersistedSettings();
      assert.equal(loaded.found, true);
      assert.equal(loaded.data.locale, "vi");
      assert.equal(loaded.data.window_mode, "windowed");
      assert.equal(loaded.data.vsync, false);

      const patched = await patchPersistedSettings({ audio_sfx: 55 });
      assert.equal(patched.locale, "vi");
      assert.equal(patched.audio_sfx, 55);
      assert.equal(loadPersistedSettingsSync().data.audio_sfx, 55);

      const merged = mergePersistedSettings(patched, { audio_sfx: null, reduced_motion: true });
      assert.equal(merged.audio_sfx, 55, "null in patch preserves prior value");
      assert.equal(merged.reduced_motion, true);

      const replay = buildSettingsReplayPatch(loaded, "zh-CN");
      assert.equal(replay.locale, "vi");
      assert.equal(buildSettingsReplayPatch({ found: false, data: {} }, "zh-Hans").locale, "zh_CN");
      assert.equal(detectOsLocale("vi_VN"), "vi");
      assert.equal(detectOsLocale("zh_CN"), "zh_CN");
      assert.equal(detectOsLocale("de-DE"), "en");

      applyDisplayPrefsToDocument({ ui_scale: 125, window_mode: "borderless" });
      assert.equal(cssProps.get("--ttd-ui-scale"), "1.25");
      assert.deepEqual(appliedModes, [], "RC16-8A-P2-04: applyDisplayPrefsToDocument must not duplicate desktop.setWindowMode IPC");
    } finally {
      resetPersistedSettingsCacheForTest();
      (globalThis as { localStorage?: unknown }).localStorage = prevStorage;
      (globalThis as { window?: unknown }).window = prevWin;
      (globalThis as { document?: unknown }).document = prevDoc;
    }
  });

  it("verifies GameMenuOverlay, GameMenuSaveList, TitleNewGameModal & Storyteller Preset contracts", () => {
    // All 4 canonical Storyteller presets + alias normalization + localized labels.
    assert.equal(STORYTELLER_PRESETS.length, 4);
    assert.deepEqual(STORYTELLER_PRESET_IDS, [
      "standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos",
    ]);
    assert.equal(normalizeStorytellerPresetId("classic"), "standard");
    assert.equal(normalizeStorytellerPresetId("story"), "standard");
    assert.equal(normalizeStorytellerPresetId("peaceful"), "peaceful_dao");
    assert.equal(normalizeStorytellerPresetId("turbulent"), "turbulent_jianghu");
    assert.equal(normalizeStorytellerPresetId("chaotic"), "cataclysmic_chaos");
    assert.equal(normalizeStorytellerPresetId("nonexistent"), null);
    assert.equal(resolveStorytellerPresetLabel("sandbox", "vi"), "Sandbox");
    assert.equal(resolveStorytellerPresetLabel("standard", "zh_CN"), "标准纪元");

    // GameMenuOverlay contracts: ended-life read-only disables save/retire, arm-confirm on retire/overwrite/delete/load,
    // sessionless return to title on resume when world is empty, and rollback on disk persist failure.
    const menuSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GameMenuOverlay.tsx"), "utf8");
    assert.ok(menuSrc.includes('const playthroughEnded = worldQuery.data?.playthrough_status === "ended"'));
    assert.ok(menuSrc.includes("const canMutateWorld = hasWorld && !playthroughEnded && !busy"));
    assert.ok(menuSrc.includes("disabled={!canMutateWorld}"), "ended playthrough disables Save New Slot & Retire");
    assert.ok(menuSrc.includes("if (!confirmRetire) { setConfirmRetire(true); return; }"), "Retire arms before commit");
    assert.ok(menuSrc.includes('openOverlay("title_new_game")'), "sessionless close reopens Title modal");
    assert.ok(menuSrc.includes("if (!writeRes.ok)"), "failed disk persist cleans server slot and surfaces error");

    // GameMenuSaveList contracts: confirm-in-place arming for overwrite, load, delete + autosave read-only.
    const listSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GameMenuSaveList.tsx"), "utf8");
    assert.ok(listSrc.includes('kind: "overwrite"') && listSrc.includes('kind: "load"') && listSrc.includes('kind: "delete"'));
    assert.ok(listSrc.includes("disabled={busy || !canSave || isAutosave}"));
    assert.ok(listSrc.includes("onSetConfirm(null)"), "Cancel button disarms cleanly");

    // TitleNewGameModal contracts: sessionless backdrop non-dismissible (except dev / e2e boots, T-105), active world arms confirmNewGame,
    // digit-only seed validation, NFC name normalization, Observer start toggle, and title_new_game kept mounted under game_menu.
    const titleSrc = fs.readFileSync(path.join(SRC, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    assert.ok(titleSrc.includes("const canDismissBackdrop = (hasWorld || devOrE2e) && !busy"));
    assert.ok(titleSrc.includes("if (Boolean(data?.has_active_world) && !confirmNewGame)"));
    assert.ok(titleSrc.includes('normalize("NFC").trim()'));
    assert.ok(titleSrc.includes("!/^\\d+$/.test(rawSeed)"));
    assert.ok(titleSrc.includes("observer_start: observerStart"));
    assert.ok(titleSrc.includes('openOverlay("game_menu"'));
  });
});
