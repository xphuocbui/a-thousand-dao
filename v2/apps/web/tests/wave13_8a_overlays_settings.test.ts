/**
 * Wave 13 Sub-Lane `8A` P1 regression tests:
 * - `RC608-P1-13`: Observer `Run Until...` 40-season cap + predicate match, `npc` watch kind in Spotlight/Watchlist/Journal,
 *   typed `milestones`/`sandbox_enabled`/`arcs`/`memorials` & `arcs -> arc` unwatch
 * - `RC608-P1-14`: All 10 canonical `seeds.rs` IDs localized with non-generic banners, `GOD_TABS` `zh`, sync `inputRef` + `btn-god-invoke-decree`
 * - `RC608-P1-15`: Strictly authoritative Desktop IPC in `game_menu_storage.ts` (zero OPFS/localStorage fallback),
 *   `deleteOpfsSlot` error propagation, `base64ByteLength`, `playthrough_status === "ended"`, `byte_len: 0` guard, Title beneath GameMenu
 * - `RC608-P1-16`: `DEFAULT_SETTINGS` `80/80/80/80/80` + Retreat Wake `(true, true, 20)`, `mergeSettingsPatch`,
 *   `SettingsModal` Retreat Wake `max={200}` + string draft + Reset to Defaults + slider commit dedup
 * - `RC608-P1-18`: `PlacesPanelOverlay` case-insensitive `place:L12 -> l12`, sync `fundInputRef`, invalid amount rejection, `residents` `<EntityLink>`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");

const {
  RUN_UNTIL_SEASON_CAP,
  buildSpotlightEntries,
  buildWatchlistGroups,
  classifyHeadline,
  evaluateRunUntilStop,
  isPersonWatchKind,
} = await import("../src/ui/overlays/hud_overlays_helpers.js");
const {
  GOD_TABS,
  STORY_SEED_LOCALIZED,
  resolveStorySeedBanner,
} = await import("../src/ui/overlays/god_mode_catalog.js");
const {
  base64ByteLength,
  deleteOpfsSlot,
  listPersistedSlots,
  writeOpfsSlot,
} = await import("../src/ui/overlays/game_menu_storage.js");
const { DEFAULT_SETTINGS, mergeSettingsPatch } = await import("../src/ui/shell/shared_session.js");
const { DEFAULT_RETREAT_WAKE_PREFS, partialSettingsPatch } = await import("../src/ui/settings/settings_helpers.js");

describe("Wave 13 8A RC608-P1-13: Observer Run Until, npc watch kind, & typed dashboard fields", () => {
  it("stops Run Until at 40-season safety cap and on matching predicate events", () => {
    assert.equal(RUN_UNTIL_SEASON_CAP, 40);
    const state = {
      predicate: "next_era",
      startAbsSeason: 800,
      baselineHeadlineCount: 1,
      baselineArcCount: 1,
      baselinePreset: "chronicle",
    };

    const obsEmpty = {
      recent_headlines: ["Initial headline"],
      arcs: [{ id: "a1", name: "Arc 1", subtitle: "", star_level: 1 }],
      watched: [],
      storyteller_preset: "chronicle",
    } as never;

    assert.deepEqual(evaluateRunUntilStop(state, 810, obsEmpty), { stop: false, reason: null });
    assert.deepEqual(evaluateRunUntilStop(state, 840, obsEmpty), { stop: true, reason: "cap" });

    // Rust orders `recent_headlines` newest-first, so only the leading prefix is new (`RC15-8A-P1-09`).
    const obsEraShift = {
      recent_headlines: ["A new Era of Tribulation begins!", "Initial headline"],
      arcs: [{ id: "a1", name: "Arc 1", subtitle: "", star_level: 1 }],
      watched: [],
      storyteller_preset: "chronicle",
    } as never;
    assert.deepEqual(evaluateRunUntilStop(state, 805, obsEraShift), { stop: true, reason: "matched" });

    const obsStaleTail = {
      recent_headlines: ["Initial headline", "A new Era of Tribulation begins!"],
      arcs: [{ id: "a1", name: "Arc 1", subtitle: "", star_level: 1 }],
      watched: [],
      storyteller_preset: "chronicle",
    } as never;
    assert.deepEqual(evaluateRunUntilStop(state, 805, obsStaleTail), { stop: false, reason: null });
  });

  it("recognizes both person and npc watch kinds in Spotlight & Watchlist and classifies zh_CN headlines", () => {
    assert.equal(isPersonWatchKind("person"), true);
    assert.equal(isPersonWatchKind("npc"), true);
    assert.equal(isPersonWatchKind("sect"), false);

    const obs = {
      watched: [
        { target_kind: "npc", target_id: "p7", label: "Elder Lin", detail: "Nascent Soul" },
        { target_kind: "person", target_id: "p8", label: "Fallen Disciple", detail: "Deceased" },
        { target_kind: "sect", target_id: "s1", label: "Azure Sword", detail: "Great Sect" },
      ],
    } as never;
    const spots = buildSpotlightEntries(obs, "en");
    assert.equal(spots.length, 2);
    assert.equal(spots[0]?.pid, "p7");
    assert.equal(spots[0]?.alive, true);
    assert.equal(spots[1]?.alive, false);

    const groups = buildWatchlistGroups(obs);
    assert.equal(groups.npcs.length, 2);
    assert.equal(groups.sects.length, 1);

    assert.equal(classifyHeadline("青云宗爆发大战"), "wars");
    assert.equal(classifyHeadline("万宝拍卖会圆满落幕"), "economy");
    assert.equal(classifyHeadline("修士突破化神境界"), "cast");
  });
});

describe("Wave 13 8A RC608-P1-14: GodModeDrawer 10 canonical Story Seeds, zh tabs, & sync refs", () => {
  it("maps all 10 canonical seeds.rs IDs to localized entries and non-generic banners", () => {
    const canonical10 = [
      "anoint_underdog",
      "spark_great_war",
      "awaken_rival_prodigies",
      "ancient_relic_awakening",
      "heavenly_tribulation_storm",
      "spark_coalition",
      "rise_of_new_dynasty",
      "shatter_the_hegemon",
      "relic_bloodbath",
      "age_of_cataclysm",
    ];
    for (const id of canonical10) {
      assert.ok(STORY_SEED_LOCALIZED[id] !== undefined, `missing localized story seed ${id}`);
      const banner = resolveStorySeedBanner(id);
      assert.ok(banner.startsWith("/assets/"), `banner for ${id} must be a valid asset path`);
      assert.notEqual(banner, "/assets/banners/drama_arc_banner_default.png", `seed ${id} must not fall back to generic banner`);
    }
    for (const tab of GOD_TABS) {
      assert.ok(tab.zh.length > 0, `tab ${tab.id} missing zh label`);
      for (const op of tab.ops) {
        assert.ok(op.zh.length > 0 && op.hintZh.length > 0, `op ${op.op} missing zh/hintZh`);
      }
    }

    const drawerSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GodModeDrawer.tsx"), "utf8");
    assert.ok(drawerSrc.includes("btn-god-invoke-decree"));
    assert.ok(drawerSrc.includes("targetInputRef.current?.value"));
    assert.ok(drawerSrc.includes("onRawInput={() => setPendingConfirmKey(null)}"));
  });
});

describe("Wave 13 8A RC608-P1-15: authoritative Desktop IPC saves, playthrough_status, & Title/GameMenu", () => {
  it("never falls back to OPFS/localStorage when Desktop IPC throws and propagates delete errors", async () => {
    const prevWin = (globalThis as Record<string, unknown>)["window"];
    try {
      (globalThis as Record<string, unknown>)["window"] = {
        ttdDesktop: {
          isDesktop: true,
          async listSaveSlots() {
            throw new Error("disk locked");
          },
          async writeSaveSlot() {
            throw new Error("disk full");
          },
          async deleteSaveSlot() {
            throw new Error("permission denied");
          },
          async readSaveSlot() {
            return null;
          },
        },
        localStorage: {
          getItem() {
            throw new Error("MUST NOT read localStorage in Desktop mode");
          },
          setItem() {
            throw new Error("MUST NOT write localStorage in Desktop mode");
          },
        },
      };

      const slots = await listPersistedSlots();
      assert.deepEqual(slots, [], "Desktop IPC error must NOT fall back to localStorage/OPFS");

      const writeRes = await writeOpfsSlot("slot_1", "SGVsbG8=", {
        slot_id: "slot_1",
        label: "Test",
        year: 200,
        season: 0,
        seed: "1",
        byte_len: 5,
        schema_version: 1,
        is_autosave: false,
      });
      assert.equal(writeRes.ok, false);
      assert.ok((writeRes.error ?? "").includes("disk full"));

      const delRes = await deleteOpfsSlot("slot_1");
      assert.equal(delRes.ok, false);
      assert.ok((delRes.error ?? "").includes("permission denied"));

      assert.equal(base64ByteLength("SGVsbG8="), 5);
      assert.equal(base64ByteLength("YWJj"), 3);
      assert.equal(base64ByteLength(""), 0);
    } finally {
      if (prevWin === undefined) delete (globalThis as Record<string, unknown>)["window"];
      else (globalThis as Record<string, unknown>)["window"] = prevWin;
    }

    const menuSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GameMenuOverlay.tsx"), "utf8");
    const menuStorageSrc = fs.readFileSync(path.join(SRC, "ui/overlays/game_menu_storage.ts"), "utf8");
    const titleSrc = fs.readFileSync(path.join(SRC, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    assert.ok(menuSrc.includes('playthrough_status === "ended"'));
    assert.ok(menuSrc.includes("byte_len > 0"));
    assert.ok(menuSrc.includes("Q / F2") || menuStorageSrc.includes("Q / F2"));
    assert.ok(titleSrc.includes('openOverlay("game_menu"'));
  });
});

describe("Wave 13 8A RC608-P1-16 / Wave 14 IC-W14-M1-01: Settings defaults 80/80/80/80/80, split Retreat Wake, & slider commit dedup", () => {
  it("aligns audio defaults to 80, keeps SettingsPatch pure, and wires Retreat Wake via set_retreat_wake_prefs", () => {
    assert.equal(DEFAULT_SETTINGS.audio_master, 80);
    assert.equal(DEFAULT_SETTINGS.audio_music, 80);
    assert.equal(DEFAULT_SETTINGS.audio_ambience, 80);
    assert.equal(DEFAULT_SETTINGS.audio_sfx, 80);
    assert.equal(DEFAULT_SETTINGS.audio_ui, 80);
    assert.equal(Object.hasOwn(DEFAULT_SETTINGS, "retreat_wake_on_event"), false);
    assert.equal(DEFAULT_RETREAT_WAKE_PREFS.wake_on_event, true);
    assert.equal(DEFAULT_RETREAT_WAKE_PREFS.wake_on_season_cap, true);
    assert.equal(DEFAULT_RETREAT_WAKE_PREFS.max_seasons, 20);

    const p1 = partialSettingsPatch({ audio_music: 55, reduced_motion: true });
    const p2 = partialSettingsPatch({ colorblind: true });
    const merged = mergeSettingsPatch(p1, p2);
    assert.equal(merged.audio_music, 55);
    assert.equal(merged.reduced_motion, true);
    assert.equal(merged.colorblind, true);

    const settingsSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsModal.tsx"), "utf8");
    const retreatSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsRetreatSection.tsx"), "utf8");
    assert.ok(settingsSrc.includes("set_retreat_wake_prefs"));
    assert.ok(settingsSrc.includes("extractRetreatWakePrefs"));
    assert.ok(settingsSrc.includes("max={200}") || retreatSrc.includes("max={200}"));
    assert.ok(settingsSrc.includes("committedSlidersRef"));
  });
});

describe("Wave 13 8A RC608-P1-18: PlacesPanelOverlay case-insensitive IDs, sync fund ref, & residents", () => {
  it("normalizes place:L12 -> l12, validates positive finite fund amounts from ref, and renders residents", () => {
    const src = fs.readFileSync(path.join(SRC, "ui/overlays/PlacesPanelOverlay.tsx"), "utf8");
    const gpSrc = fs.readFileSync(path.join(SRC, "ui/overlays/places_discovery_section.tsx"), "utf8");
    const stateSrc = fs.readFileSync(path.join(SRC, "ui/overlays/places_view_state.ts"), "utf8");
    assert.ok(stateSrc.includes("/^place:/i"));
    assert.ok(stateSrc.includes("toLowerCase()"));
    assert.ok(src.includes("fundInputRef") || gpSrc.includes("fundInputRef"));
    assert.ok(src.includes("!Number.isFinite(amt) || amt <= 0") || gpSrc.includes("!Number.isFinite(amt) || amt <= 0"));
    assert.ok(src.includes("data.residents.map("));
    assert.ok(src.includes("<EntityLink"));
  });
});
