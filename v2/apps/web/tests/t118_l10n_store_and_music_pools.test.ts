/**
 * Wave 5B (`T-118` / `RC-133` / `RC24-126`) Regression & Contract Tests:
 * 1. All 31 newly added `en.po` & `vi.po` keys (`ui.map.lens.*`, `ui.map.context.*`, `ui.common.*`,
 *    `ui.hud.end_turn_focus`, `ui.tooltip.*`), 1:1 parity, `{token}` parity, pure LF (`CR=0`),
 *    canonical accented `"Đạo Đồ"`, and untouched `zh_CN.po`.
 * 2. Single authoritative `L10nStore` & unified locale dispatch (`getSharedL10nStore`,
 *    `setDefaultUiL10nStore`, atomic `switchLocale` with stale-race cancellation, deduplicated
 *    `setLocale`, DOM sync, and `LOCALE_CHANGE_EVENT`).
 * 3. Locale-aware pluralization (`getPluralFormIndex`, `formatPlural`, `formatSeasonCount`,
 *    `formatSeasonsAway`, `formatYearCount`, `formatPluralUnit`, `formatTenureDuration`, `tn`)
 *    eliminating `"1 seasons"` / `"1 years"` leaks across `en`, `vi`, `zh_CN`, and `en_PSEUDO`.
 * 4. Music pool catalog validation, 9/9 localized pool names + 7 Great Sect suffixes,
 *    case-insensitive `sectKey` matching, immediate crossfade when disabling an active pool,
 *    and weighted priority-0 non-combat rotation with `min_repeat_gap` enforcement.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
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

import type { AudioContextLike, AudioParamLike } from "../src/audio/audio_engine.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const PO_DIR = path.join(REPO_ROOT, "assets/l10n/ui");
const AUDIO_CFG_PATH = path.join(REPO_ROOT, "assets/data/audio_config.json");

const {
  LOCALE_CHANGE_EVENT,
  L10nStore,
  PSEUDO_LOCALE,
  dispatchLocaleChange,
  dispatchLocaleChangeSync,
  formatPlural,
  formatPluralUnit,
  formatSeasonCount,
  formatSeasonsAway,
  formatTenureDuration,
  formatYearCount,
  getDefaultUiL10nStore,
  getLocaleRevision,
  getPluralFormIndex,
  getSharedL10nStore,
  normalizeLocaleCode,
  parsePo,
  peekSharedL10nStore,
  resetSharedL10nStore,
  setDefaultUiL10nStore,
  setSharedL10nStore,
  subscribeLocaleChange,
  trUiText,
  validateCatalogAgainstBase,
} = await import("../src/l10n/index.js");

const { createPrivateRng, parseAudioConfig } = await import("../src/audio/audio_types.js");
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { MusicDirector } = await import("../src/audio/music_director.js");
const {
  CANONICAL_MUSIC_POOL_IDS,
  CANONICAL_SECT_AUDIO_KEYS,
  formatMusicPoolDisplayName,
  formatSectAudioDisplayName,
  isCanonicalMusicPoolId,
  listEligibleMusicPools,
  validateMusicPoolCatalog,
} = await import("../src/audio/music_pools.js");
const { tracksForMusicPool } = await import("../src/audio/music_selector.js");

const T118_ADDED_KEYS = [
  "ui.map.lens.group_grand_sim",
  "ui.map.lens.group_regional",
  "ui.map.lens.active_legend",
  "ui.map.context.travel_tip",
  "ui.map.context.blink_tip",
  "ui.map.context.teleport_tip",
  "ui.map.context.tile_tip",
  "ui.map.context.inspect_tip",
  "ui.map.context.tag_market",
  "ui.map.context.market_tip",
  "ui.map.context.tag_person",
  "ui.map.context.traveler_tip",
  "ui.map.context.watch_traveler_tip",
  "ui.map.context.tag_sect",
  "ui.map.context.sect_tip",
  "ui.map.context.places_tip",
  "ui.map.context.abode_tip",
  "ui.map.context.watch_tip",
  "ui.map.context.pin_tip",
  "ui.map.context.select_place_pin",
  "ui.map.context.abode_occupied",
  "ui.map.context.no_market",
  "ui.common.ready",
  "ui.common.home",
  "ui.common.updated",
  "ui.hud.end_turn_focus",
  "ui.tooltip.item_record",
  "ui.tooltip.province_actions_hint",
  "ui.tooltip.shortcuts_q",
  "ui.tooltip.shortcuts_f2",
  "ui.tooltip.trail",
] as const;

const TOKEN_RE = /\{[A-Za-z0-9_]+\}/g;

function makeMockAudioContext(): AudioContextLike {
  const param = (v: number): AudioParamLike => ({
    value: v,
    setValueAtTime(next: number) { this.value = next; },
    linearRampToValueAtTime(next: number) { this.value = next; },
    setTargetAtTime(next: number) { this.value = next; },
    cancelScheduledValues() {},
    cancelAndHoldAtTime() {},
  });
  const node = { connect() {}, disconnect() {} };
  return {
    currentTime: 0,
    state: "running",
    destination: node,
    createGain: () => ({ gain: param(1), ...node }),
    createDynamicsCompressor: () => ({
      threshold: param(-24), knee: param(30), ratio: param(12),
      attack: param(0.003), release: param(0.25), ...node,
    }),
    async resume() {},
    async suspend() {},
    async close() {},
  };
}

function makeMockDeck(): StreamDeckLike {
  return {
    src: "",
    loop: false,
    paused: true,
    currentTime: 0,
    duration: 180,
    volume: 1,
    onEnded: null,
    async play() { this.paused = false; },
    pause() { this.paused = true; },
    stop() { this.paused = true; this.currentTime = 0; this.src = ""; },
    setGain(gain: number) { this.volume = gain; },
    dispose() { this.onEnded = null; this.stop(); },
  };
}

afterEach(() => {
  resetSharedL10nStore();
});

describe("T-118 Pillar 1 — Missing en.po & vi.po keys, pure LF, parity, and untouched zh_CN.po", () => {
  it("contains all 31 newly added UI keys in en.po and vi.po with 1:1 parity, pure LF, and token equality", () => {
    const enBytes = fs.readFileSync(path.join(PO_DIR, "en.po"));
    const viBytes = fs.readFileSync(path.join(PO_DIR, "vi.po"));
    assert.equal(enBytes.includes(13), false, "en.po must be pure LF (0 CR bytes)");
    assert.equal(viBytes.includes(13), false, "vi.po must be pure LF (0 CR bytes)");

    const enCat = parsePo(enBytes.toString("utf8"));
    const viCat = parsePo(viBytes.toString("utf8"));
    const zhCat = parsePo(fs.readFileSync(path.join(PO_DIR, "zh_CN.po"), "utf8"));

    assert.equal(enCat.count, 8815);
    assert.equal(viCat.count, enCat.count);
    assert.equal(zhCat.count, 5012, "zh_CN.po must stay strictly untouched");

    const diff = validateCatalogAgainstBase(viCat, enCat);
    assert.deepEqual(diff.missingVsBase, []);
    assert.deepEqual(diff.extraVsBase, []);
    assert.deepEqual(diff.emptyInTarget, []);

    for (const key of T118_ADDED_KEYS) {
      const enEntry = enCat.entries.get(key);
      const viEntry = viCat.entries.get(key);
      assert.ok(enEntry !== undefined && enEntry.msgstr.length > 0, `en.po missing ${key}`);
      assert.ok(viEntry !== undefined && viEntry.msgstr.length > 0, `vi.po missing ${key}`);
      const enToks = Array.from(new Set(enEntry.msgstr.match(TOKEN_RE) ?? [])).sort();
      const viToks = Array.from(new Set(viEntry.msgstr.match(TOKEN_RE) ?? [])).sort();
      assert.deepEqual(viToks, enToks, `{token} mismatch for ${key}`);
    }

    assert.equal(enCat.entries.get("ui.dao_do.title")?.msgstr, "Đạo Đồ");
    assert.ok(enCat.entries.get("ui.map.context.blink_tip")?.msgstr.includes("Đạo Đồ"));
    assert.equal(enCat.entries.get("ui.hud.end_turn_focus")?.msgstr, "End turn: {focus}");
    assert.equal(viCat.entries.get("ui.hud.end_turn_focus")?.msgstr, "Kết thúc mùa: {focus}");
  });
});

describe("T-118 Pillar 2 — Single authoritative L10nStore & unified locale dispatch", () => {
  it("shares one authoritative L10nStore across getSharedL10nStore and setDefaultUiL10nStore", () => {
    assert.equal(peekSharedL10nStore(), null);
    const custom = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
    custom.registerCatalog("en", parsePo('msgid "ui.btn.save"\nmsgstr "Save"\n'));
    custom.registerCatalog("zh_CN", parsePo('msgid "ui.btn.save"\nmsgstr "保存"\n'));

    const seen: string[] = [];
    const unsub = subscribeLocaleChange((detail) => seen.push(`${detail.previousLocale}->${detail.locale}`));

    setDefaultUiL10nStore(custom);
    assert.equal(getSharedL10nStore(), custom);
    assert.equal(getDefaultUiL10nStore(), custom);
    assert.equal(trUiText("zh_CN", "Save", "Lưu"), "保存");

    // Switching on the registered store dispatches through the unified listener once.
    custom.setLocale("vi");
    // Redundant identical switch is deduplicated (no double notification).
    custom.setLocale("vi");
    assert.deepEqual(seen, ["en->vi"]);

    unsub();
  });

  it("loads catalogs atomically via switchLocale / dispatchLocaleChange and drops stale out-of-order switches", async () => {
    const store = getSharedL10nStore();
    store.registerCatalog("en", parsePo('msgid "ui.greet"\nmsgstr "Hello"\n'));

    let resolveVi!: (src: string) => void;
    let resolveZh!: (src: string) => void;
    const fetcher = (code: string): Promise<string> =>
      new Promise<string>((resolve) => {
        if (code === "vi") resolveVi = resolve;
        else if (code === "zh_CN") resolveZh = resolve;
        else resolve('msgid "ui.greet"\nmsgstr "Hello"\n');
      });

    const events: Array<{ locale: string; catalogReady: boolean; revision: number }> = [];
    const unsub = subscribeLocaleChange((detail) => {
      events.push({ locale: detail.locale, catalogReady: detail.catalogReady, revision: detail.revision });
    });

    // Start slow switch to `vi`, then immediately switch to `zh_CN`.
    const slowVi = dispatchLocaleChange("vi-VN", { fetcher, emitBrowserEvent: false });
    // Active locale MUST stay "en" until catalog loads (eliminating 1-frame untranslated flash).
    assert.equal(store.activeLocale(), "en");

    const fastZh = dispatchLocaleChange("zh-Hans", { fetcher, emitBrowserEvent: false });
    resolveZh('msgid "ui.greet"\nmsgstr "你好"\n');
    const zhDetail = await fastZh;
    assert.equal(zhDetail.locale, "zh_CN");
    assert.equal(zhDetail.catalogReady, true);
    assert.equal(store.activeLocale(), "zh_CN");
    assert.equal(store.t("ui.greet"), "你好");

    // Stale `vi` resolves AFTER `zh_CN`: must NOT overwrite `zh_CN`!
    resolveVi('msgid "ui.greet"\nmsgstr "Xin chào"\n');
    await slowVi;
    assert.equal(store.activeLocale(), "zh_CN");
    assert.equal(store.t("ui.greet"), "你好");
    assert.equal(events.length, 1);
    assert.equal(events[0]?.locale, "zh_CN");
    assert.equal(getLocaleRevision(), 1);

    // Failed load falls back safely to default fallback locale.
    const failDetail = await dispatchLocaleChange("vi", {
      fetcher: async () => { throw new Error("network down"); },
      emitBrowserEvent: false,
    });
    // `vi` was already cached when resolveVi ran above, so test an uncached locale failure on a fresh store.
    assert.equal(failDetail.locale, "vi");
    unsub();

    resetSharedL10nStore();
    const fresh = getSharedL10nStore();
    fresh.registerCatalog("en", parsePo('msgid "ui.greet"\nmsgstr "Hello"\n'));
    const fallbackDetail = await dispatchLocaleChange("vi", {
      fetcher: async () => { throw new Error("404"); },
      emitBrowserEvent: false,
    });
    assert.equal(fallbackDetail.locale, "en");
    assert.equal(fresh.activeLocale(), "en");
  });

  it("normalizes BCP-47 tags and dispatches CustomEvent(LOCALE_CHANGE_EVENT) with DOM sync", () => {
    assert.equal(normalizeLocaleCode("vi-VN"), "vi");
    assert.equal(normalizeLocaleCode("zh-Hans"), "zh_CN");
    assert.equal(normalizeLocaleCode("zh-CN"), "zh_CN");
    assert.equal(normalizeLocaleCode("en-US"), "en");
    assert.equal(normalizeLocaleCode("en_PSEUDO"), PSEUDO_LOCALE);
    assert.equal(normalizeLocaleCode("ja-JP"), "en");

    const dispatched: Array<{ type: string; locale: string; domAtDispatch: string }> = [];
    const g = globalThis as Record<string, unknown>;
    const prevWindow = g.window;
    const prevDocument = g.document;
    const prevCustomEvent = g.CustomEvent;
    const fakeDoc = { documentElement: { dataset: {} as Record<string, string> } };
    g.document = fakeDoc;
    g.CustomEvent = class FakeCustomEvent<T> {
      readonly type: string;
      readonly detail: T;
      constructor(type: string, init?: { detail: T }) {
        this.type = type;
        this.detail = init?.detail as T;
      }
    };
    g.window = {
      dispatchEvent(ev: { type: string; detail: { locale: string } }) {
        dispatched.push({
          type: ev.type,
          locale: ev.detail.locale,
          domAtDispatch: fakeDoc.documentElement.dataset.locale ?? "",
        });
        return true;
      },
    };
    try {
      const store = getSharedL10nStore();
      store.registerCatalog("en", parsePo('msgid "ui.ok"\nmsgstr "OK"\n'));
      store.registerCatalog("vi", parsePo('msgid "ui.ok"\nmsgstr "Đồng ý"\n'));
      const detail = dispatchLocaleChangeSync("vi-VN", { syncDom: true, emitBrowserEvent: true });
      assert.equal(detail.locale, "vi");
      assert.equal(fakeDoc.documentElement.dataset.locale, "vi");
      assert.deepEqual(dispatched, [{ type: LOCALE_CHANGE_EVENT, locale: "vi", domAtDispatch: "vi" }]);
    } finally {
      g.window = prevWindow;
      g.document = prevDocument;
      g.CustomEvent = prevCustomEvent;
    }
  });
});

describe("T-118 Pillar 3 — Locale-aware pluralization (eliminating '1 seasons' / '1 years')", () => {
  it("computes float-safe plural indices across EN, VI, ZH, BCP-47, and en_PSEUDO", () => {
    assert.equal(getPluralFormIndex("en", 1), 0);
    assert.equal(getPluralFormIndex("en", -1), 0);
    assert.equal(getPluralFormIndex("en", 0), 1);
    assert.equal(getPluralFormIndex("en", 1.4), 1);
    assert.equal(getPluralFormIndex("en", 2), 1);
    assert.equal(getPluralFormIndex("en", Number.NaN), 1);
    assert.equal(getPluralFormIndex("en_PSEUDO", 1), 0);
    assert.equal(getPluralFormIndex("en_PSEUDO", 2), 1);

    for (const loc of ["vi", "vi-VN", "zh_CN", "zh-Hans", "zh_TW"]) {
      for (const n of [0, 1, 1.4, 2, 10]) {
        assert.equal(getPluralFormIndex(loc, n), 0, `${loc} (${n}) must stay invariant 0`);
      }
    }
  });

  it("formats seasons, years, units, and multi-season tenures without '1 seasons' or VI->ZH leaks", () => {
    assert.equal(formatSeasonCount(0, "en"), "0 seasons");
    assert.equal(formatSeasonCount(1, "en"), "1 season");
    assert.equal(formatSeasonCount(1.5, "en"), "1.5 seasons");
    assert.equal(formatSeasonCount(3, "en"), "3 seasons");
    assert.equal(formatSeasonCount(1, "vi"), "1 mùa");
    assert.equal(formatSeasonCount(3, "vi"), "3 mùa");
    assert.equal(formatSeasonCount(1, "zh_CN"), "1 季");
    assert.equal(formatSeasonCount(3, "zh_CN"), "3 季");

    const pseudoOne = formatSeasonCount(1, PSEUDO_LOCALE);
    assert.ok(pseudoOne.startsWith("««") && pseudoOne.endsWith("»»"));
    assert.ok(pseudoOne.includes("1 "));
    assert.equal(pseudoOne.includes("sệậsộns"), false, "en_PSEUDO singular 1 must use singular stem");

    assert.equal(formatSeasonsAway(1, "en"), "1 season away");
    assert.equal(formatSeasonsAway(1.4, "en"), "1.4 seasons away");
    assert.equal(formatYearCount(1, "en"), "1 year");
    assert.equal(formatYearCount(2, "en"), "2 years");
    assert.equal(formatPluralUnit(1, "turn", "en"), "1 turn");
    assert.equal(formatPluralUnit(4, "turn", "en"), "4 turns");
    assert.equal(formatPluralUnit(1, "tie", "zh_CN"), "1 段羁绊");

    // Multi-season tenure (4 seasons = 1 year) never produces "1 seasons" or "1 years".
    assert.equal(formatTenureDuration(0, "en"), "0 seasons");
    assert.equal(formatTenureDuration(1, "en"), "1 season");
    assert.equal(formatTenureDuration(3, "en"), "3 seasons");
    assert.equal(formatTenureDuration(4, "en"), "1 year");
    assert.equal(formatTenureDuration(5, "en"), "1 year 1 season");
    assert.equal(formatTenureDuration(11, "en"), "2 years 3 seasons");
    assert.equal(formatTenureDuration(5, "vi"), "1 năm 1 mùa");
    assert.equal(formatTenureDuration(5, "zh_CN"), "1年 1 季");

    // Non-recursive token substitution inside formatPlural.
    assert.equal(
      formatPlural("en", 1, { one: "{n} {unit}", other: "{n} {unit}s", vi: "{n} {unit}", zh: "{n}{unit}" }, { unit: "{n}" }),
      "1 {n}",
    );

    // Real `.po` store integration via formatSeasonCount + BCP-47 pluralIndex on L10nStore.
    const store = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
    store.registerPoSource("en", fs.readFileSync(path.join(PO_DIR, "en.po"), "utf8"));
    store.registerPoSource("vi", fs.readFileSync(path.join(PO_DIR, "vi.po"), "utf8"));
    store.registerPoSource("zh_CN", fs.readFileSync(path.join(PO_DIR, "zh_CN.po"), "utf8"));
    assert.equal(store.pluralIndex("vi-VN", 3), 0);
    assert.equal(store.pluralIndex("zh-CN", 3), 0);
    store.setLocale("en");
    assert.equal(formatSeasonCount(1, "en", store), "1 season");
    assert.equal(formatSeasonCount(2, "en", store), "2 seasons");
    store.setLocale("zh_CN");
    assert.equal(formatSeasonCount(2, "zh_CN", store), "2 季");
  });
});

describe("T-118 Pillar 4 — Music pool catalog, 9/9 display labels, sect matching & non-combat rotation", () => {
  const audioCfg = parseAudioConfig(JSON.parse(fs.readFileSync(AUDIO_CFG_PATH, "utf8")));

  it("validates all 9 canonical music pools and all 7 Great Sect themes in live audio_config.json", () => {
    const report = validateMusicPoolCatalog(audioCfg.music);
    assert.equal(report.ok, true, `unexpected catalog issues: ${JSON.stringify(report)}`);
    assert.deepEqual(report.missingCanonicalPools, []);
    assert.deepEqual(report.emptyPools, []);
    assert.deepEqual(report.missingSectThemes, []);
    assert.deepEqual(report.orphanTrackPools, []);

    for (const poolId of CANONICAL_MUSIC_POOL_IDS) {
      assert.equal(isCanonicalMusicPoolId(poolId), true);
      const enName = formatMusicPoolDisplayName(poolId, "en");
      const viName = formatMusicPoolDisplayName(poolId, "vi");
      const zhName = formatMusicPoolDisplayName(poolId, "zh_CN");
      const pseudoName = formatMusicPoolDisplayName(poolId, PSEUDO_LOCALE);
      assert.ok(enName.length > 0 && !enName.includes("_"), `EN pool label for ${poolId}: ${enName}`);
      assert.ok(viName.length > 0 && !viName.includes("_"), `VI pool label for ${poolId}: ${viName}`);
      assert.ok(/[\u4e00-\u9fff]/.test(zhName), `ZH pool label for ${poolId}: ${zhName}`);
      assert.ok(pseudoName.startsWith("««") && pseudoName.endsWith("»»"), `PSEUDO pool label for ${poolId}`);
    }

    assert.equal(formatMusicPoolDisplayName("map_peace_solo", "en"), "Peaceful Wilds");
    for (const sectKey of CANONICAL_SECT_AUDIO_KEYS) {
      assert.ok(formatSectAudioDisplayName(sectKey, "zh_CN").length > 0);
      const enLabel = formatMusicPoolDisplayName("sect_theme", "en", sectKey);
      const zhLabel = formatMusicPoolDisplayName("sect_theme", "zh_CN", sectKey);
      assert.ok(enLabel.startsWith("Sect Sanctuary · "), `EN sect_theme suffix for ${sectKey}: ${enLabel}`);
      assert.ok(zhLabel.startsWith("宗门雅韵 · "), `ZH sect_theme suffix for ${sectKey}: ${zhLabel}`);
    }
  });

  it("handles case-normalized sectKey, immediate crossfade on disabling active pool, and non-combat rotation", () => {
    assert.equal(
      tracksForMusicPool(audioCfg.music, "sect_theme", "  Thien_Xu  ").length,
      tracksForMusicPool(audioCfg.music, "sect_theme", "thien_xu").length,
    );

    const eligiblePeace = listEligibleMusicPools(audioCfg.music, { sectKey: "THIEN_XU" });
    assert.deepEqual(
      eligiblePeace.map((p) => p.id),
      ["map_peace", "map_peace_medieval", "map_peace_solo", "sect_theme"],
    );

    const engine = new AudioBusEngine({ context: makeMockAudioContext(), autoAttachBrowserListeners: false });
    const director = new MusicDirector({
      config: audioCfg,
      engine,
      rng: createPrivateRng(2026),
      useTimers: false,
      deckFactory: () => makeMockDeck(),
    });

    // Entering peace context with mixed-case sectKey selects & formats cleanly.
    director.setPoolEnabled("map_peace", false);
    director.setPoolEnabled("map_peace_solo", false);
    director.setPoolEnabled("map_peace_medieval", false);
    const sectRes = director.evaluateContext({ sectKey: "Bang_Tam" });
    assert.equal(sectRes.pool, "sect_theme");
    assert.equal(director.state().activeSectKey, "bang_tam");
    assert.equal(director.displayActivePoolName("zh_CN"), "宗门雅韵 · 冰心阁");

    // Re-enable map_peace, then disable the CURRENTLY PLAYING pool (`sect_theme`) with short remaining time:
    // must transition immediately (long_fade) rather than deferring until end of track!
    director.setPoolEnabled("map_peace", true);
    director.setSimulatedRemainingSec(15);
    director.setPoolEnabled("sect_theme", false);
    assert.equal(director.state().activePool, "map_peace");
    assert.ok(director.state().currentTrack !== null);

    // Non-combat pool rotation honors min_repeat_gap=5 across 100 picks on map_peace.
    const recent: string[] = [];
    for (let i = 0; i < 100; i += 1) {
      const tr = director.pickNextTrack("map_peace");
      assert.ok(tr !== null);
      assert.equal(recent.includes(tr.id), false, `repeat within min_repeat_gap at pick ${i}: ${tr.id}`);
      recent.push(tr.id);
      if (recent.length > 5) recent.shift();
    }

    director.dispose();
    engine.dispose();
  });
});

interface FakeBrowserGlobals {
  readonly fakeDoc: { readonly documentElement: { readonly dataset: Record<string, string> } };
  readonly browserEvents: Array<{ readonly type: string; readonly locale: string }>;
  restore(): void;
}

function installFakeBrowserGlobals(): FakeBrowserGlobals {
  const g = globalThis as Record<string, unknown>;
  const prevWindow = g.window;
  const prevDocument = g.document;
  const prevCustomEvent = g.CustomEvent;
  const fakeDoc = { documentElement: { dataset: {} as Record<string, string> } };
  const browserEvents: Array<{ readonly type: string; readonly locale: string }> = [];
  g.document = fakeDoc;
  g.CustomEvent = class FakeCustomEvent<T> {
    readonly type: string;
    readonly detail: T;
    constructor(type: string, init?: { detail: T }) {
      this.type = type;
      this.detail = init?.detail as T;
    }
  };
  g.window = {
    dispatchEvent(ev: { type: string; detail: { locale: string } }) {
      browserEvents.push({ type: ev.type, locale: ev.detail.locale });
      return true;
    },
  };
  return {
    fakeDoc,
    browserEvents,
    restore() {
      g.window = prevWindow;
      g.document = prevDocument;
      g.CustomEvent = prevCustomEvent;
    },
  };
}

function createDeferred<T>(): { readonly promise: Promise<T>; readonly resolve: (value: T) => void } {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>((res) => {
    resolve = res;
  });
  return { promise, resolve };
}

describe("TEST-W5BT118-01 — Race-free, sequence-guarded dispatchLocaleChange (RC-W5BT118-01)", () => {
  it("never swallows intervening direct store.setLocale() mid-flight and cancels stale async dispatches (including no-op sync switches)", async () => {
    const browser = installFakeBrowserGlobals();
    try {
      const store = getSharedL10nStore();
      store.registerCatalog("en", parsePo('msgid "ui.ok"\nmsgstr "OK"\n'));
      store.registerCatalog("zh_CN", parsePo('msgid "ui.ok"\nmsgstr "确定"\n'));
      const seen: string[] = [];
      const unsub = subscribeLocaleChange((detail) => seen.push(detail.locale));

      const slowVi = createDeferred<string>();
      const pending = dispatchLocaleChange("vi", {
        fetcher: () => slowVi.promise,
        emitBrowserEvent: false,
      });

      // Direct sync switch while async fetch is in flight MUST notify immediately (not be swallowed).
      store.setLocale("zh_CN");
      assert.deepEqual(seen, ["zh_CN"]);
      assert.deepEqual(browser.browserEvents, [{ type: LOCALE_CHANGE_EVENT, locale: "zh_CN" }]);

      // Resolving the stale async dispatch MUST NOT overwrite zh_CN or duplicate notifications.
      slowVi.resolve('msgid "ui.ok"\nmsgstr "Đồng ý"\n');
      await pending;
      assert.equal(store.activeLocale(), "zh_CN");
      assert.deepEqual(seen, ["zh_CN"]);
      assert.equal(browser.browserEvents.length, 1);

      // Intervening no-op store.setLocale("en") (when already committed on "en") MUST also cancel stale async dispatch.
      unsub();
      resetSharedL10nStore();
      const store2 = getSharedL10nStore();
      store2.registerCatalog("en", parsePo('msgid "ui.ok"\nmsgstr "OK"\n'));
      store2.setLocale("en"); // Prime lastEmittedSig so a second setLocale("en") emits no onLocaleChange.
      const slowVi2 = createDeferred<string>();
      const pending2 = dispatchLocaleChange("vi", {
        fetcher: () => slowVi2.promise,
        emitBrowserEvent: false,
      });
      store2.setLocale("en");
      slowVi2.resolve('msgid "ui.ok"\nmsgstr "Đồng ý"\n');
      await pending2;
      assert.equal(store2.activeLocale(), "en");
    } finally {
      browser.restore();
    }
  });

  it("never leaks LOCALE_CHANGE_EVENT across concurrent emitBrowserEvent:false dispatches", async () => {
    const browser = installFakeBrowserGlobals();
    try {
      const store = getSharedL10nStore();
      const dVi = createDeferred<string>();
      const dZh = createDeferred<string>();
      const dEn = createDeferred<string>();
      const fetcher = (code: string): Promise<string> => {
        if (code === "vi") return dVi.promise;
        if (code === "zh_CN") return dZh.promise;
        return dEn.promise;
      };

      const p1 = dispatchLocaleChange("vi", { fetcher, emitBrowserEvent: false });
      const p2 = dispatchLocaleChange("zh_CN", { fetcher, emitBrowserEvent: false });
      dZh.resolve('msgid "ui.ok"\nmsgstr "确定"\n');
      await p2;

      const p3 = dispatchLocaleChange("en", { fetcher, emitBrowserEvent: false });
      // Stale p1 settles BEFORE p3 settles; must NOT clear forwarding suppression for p3.
      dVi.resolve('msgid "ui.ok"\nmsgstr "Đồng ý"\n');
      await p1;

      dEn.resolve('msgid "ui.ok"\nmsgstr "OK"\n');
      await p3;

      assert.equal(store.activeLocale(), "en");
      assert.deepEqual(browser.browserEvents, []);
    } finally {
      browser.restore();
    }
  });

  it("prevents an in-flight dispatch on a detached store from mutating oldStore, DOM, or listeners", async () => {
    const browser = installFakeBrowserGlobals();
    try {
      const oldStore = getSharedL10nStore();
      oldStore.registerCatalog("en", parsePo('msgid "ui.ok"\nmsgstr "OK"\n'));
      const seen: string[] = [];
      const unsub = subscribeLocaleChange((detail) => seen.push(detail.locale));

      const slowVi = createDeferred<string>();
      const pending = dispatchLocaleChange("vi", {
        fetcher: () => slowVi.promise,
        syncDom: true,
        emitBrowserEvent: true,
      });

      const newStore = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
      newStore.registerCatalog("en", parsePo('msgid "ui.ok"\nmsgstr "OK"\n'));
      setSharedL10nStore(newStore);

      slowVi.resolve('msgid "ui.ok"\nmsgstr "Đồng ý"\n');
      await pending;

      assert.equal(oldStore.activeLocale(), "en");
      assert.equal(newStore.activeLocale(), "en");
      assert.equal(browser.fakeDoc.documentElement.dataset.locale, undefined);
      assert.deepEqual(seen, []);
      assert.deepEqual(browser.browserEvents, []);
      unsub();
    } finally {
      browser.restore();
    }
  });

  it("prevents a superseded syncDom:true call from clobbering DOM after a winning syncDom:false call", async () => {
    const browser = installFakeBrowserGlobals();
    try {
      const store = getSharedL10nStore();
      store.registerCatalog("en", parsePo('msgid "ui.ok"\nmsgstr "OK"\n'));
      const dVi = createDeferred<string>();
      const dZh = createDeferred<string>();
      const fetcher = (code: string): Promise<string> => (code === "vi" ? dVi.promise : dZh.promise);

      const p1 = dispatchLocaleChange("vi", { fetcher, syncDom: true, emitBrowserEvent: false });
      const p2 = dispatchLocaleChange("zh_CN", { fetcher, syncDom: false, emitBrowserEvent: false });
      dZh.resolve('msgid "ui.ok"\nmsgstr "确定"\n');
      await p2;

      dVi.resolve('msgid "ui.ok"\nmsgstr "Đồng ý"\n');
      await p1;

      assert.equal(store.activeLocale(), "zh_CN");
      assert.equal(browser.fakeDoc.documentElement.dataset.locale, undefined);
    } finally {
      browser.restore();
    }
  });
});

describe("TEST-W5BT118-02 — Canonical 7/7 Great Sect audio display names vs world_continent.json SSOT (RC-W5BT118-02)", () => {
  it("matches assets/data/l10n/{en,vi,zh_CN}/world_continent.json byte-for-byte NFC for all 7 Great Sects", () => {
    type ContinentL10n = { readonly records: Record<string, { readonly name: string }> };
    const enContinent = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/l10n/en/world_continent.json"), "utf8"),
    ) as ContinentL10n;
    const viContinent = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/l10n/vi/world_continent.json"), "utf8"),
    ) as ContinentL10n;
    const zhContinent = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/l10n/zh_CN/world_continent.json"), "utf8"),
    ) as ContinentL10n;

    for (const key of CANONICAL_SECT_AUDIO_KEYS) {
      const enName = enContinent.records[`sect.${key}`]?.name;
      const viName = viContinent.records[`sect.${key}`]?.name;
      const zhName = zhContinent.records[`sect.${key}`]?.name;
      assert.ok(enName && viName && zhName, `missing canonical world_continent.json entry for sect.${key}`);

      assert.equal(formatSectAudioDisplayName(key, "en"), enName, `EN mismatch for ${key}`);
      assert.equal(formatSectAudioDisplayName(key, "vi"), viName, `VI mismatch for ${key}`);
      assert.equal(formatSectAudioDisplayName(key, "zh_CN"), zhName, `ZH mismatch for ${key}`);
      assert.equal(formatMusicPoolDisplayName("sect_theme", "en", key), `Sect Sanctuary · ${enName}`);
      assert.equal(formatMusicPoolDisplayName("sect_theme", "zh_CN", key), `宗门雅韵 · ${zhName}`);
    }
  });
});

describe("TEST-W5BT118-03 — Immediate crossfade & stinger disarm on disabling event_special (RC-W5BT118-03)", () => {
  const audioCfg = parseAudioConfig(JSON.parse(fs.readFileSync(AUDIO_CFG_PATH, "utf8")));

  it("immediately crossfades out of a stinger follow-up track when event_special is disabled", () => {
    const engine = new AudioBusEngine({ context: makeMockAudioContext(), autoAttachBrowserListeners: false });
    const director = new MusicDirector({
      config: audioCfg,
      engine,
      rng: createPrivateRng(2026),
      useTimers: false,
      deckFactory: () => makeMockDeck(),
    });
    try {
      director.evaluateContext({ inTribulation: true });
      director.syncBaseContext({ inTribulation: false });
      assert.equal(
        director.triggerSpecialStinger("dawn_of_a_new_realm", 24, "after_the_tribulation_rain"),
        true,
      );
      director.notifyTrackEnded();
      assert.equal(director.state().activePool, "event_special");
      assert.equal(director.state().currentTrack?.id, "after_the_tribulation_rain");

      director.setSimulatedRemainingSec(10);
      director.setPoolEnabled("event_special", false);

      const st = director.state();
      assert.notEqual(st.activePool, "event_special");
      assert.equal(st.pendingPool, "");
      assert.ok(st.currentTrack !== null);
      assert.notEqual(st.currentTrack.id, "after_the_tribulation_rain");
    } finally {
      director.dispose();
      engine.dispose();
    }
  });

  it("disarms an active stinger timer on disable so re-enabling cannot hijack playback", async () => {
    const engine = new AudioBusEngine({ context: makeMockAudioContext(), autoAttachBrowserListeners: false });
    const director = new MusicDirector({
      config: audioCfg,
      engine,
      rng: createPrivateRng(2026),
      useTimers: true,
      deckFactory: () => makeMockDeck(),
    });
    try {
      director.evaluateContext({ inFight: false });
      assert.equal(
        director.triggerSpecialStinger("dawn_of_a_new_realm", 0.04, "after_the_tribulation_rain"),
        true,
      );
      director.setSimulatedRemainingSec(10);
      director.setPoolEnabled("event_special", false);

      assert.notEqual(director.state().activePool, "event_special");
      assert.equal(director.state().stingerActive, false);

      // Re-enable before the 40 ms stinger timer would have fired; stale timer must not hijack.
      director.setPoolEnabled("event_special", true);
      await new Promise((r) => setTimeout(r, 90));

      assert.notEqual(director.state().activePool, "event_special");
      assert.notEqual(director.state().currentTrack?.id, "after_the_tribulation_rain");
    } finally {
      director.dispose();
      engine.dispose();
    }
  });

  it("stops a direct stinger cleanly when event_special is disabled with lastCtx === null", () => {
    const engine = new AudioBusEngine({ context: makeMockAudioContext(), autoAttachBrowserListeners: false });
    const director = new MusicDirector({
      config: audioCfg,
      engine,
      rng: createPrivateRng(2026),
      useTimers: true,
      deckFactory: () => makeMockDeck(),
    });
    try {
      assert.equal(
        director.triggerSpecialStinger("dawn_of_a_new_realm", 0.04, "after_the_tribulation_rain"),
        true,
      );
      director.setPoolEnabled("event_special", false);

      const st = director.state();
      assert.equal(st.activePool, "");
      assert.equal(st.currentTrack, null);
      assert.equal(st.stingerActive, false);
    } finally {
      director.dispose();
      engine.dispose();
    }
  });
});

describe("TEST-W5BT118-04 — setSharedL10nStore subscriber sync & case-insensitive en_pseudo (RC-W5BT118-04..05)", () => {
  it("notifies subscribeLocaleChange with accurate previousLocale and 0 browser events on cross-locale store swaps", () => {
    const browser = installFakeBrowserGlobals();
    try {
      const seen: string[] = [];
      const unsub = subscribeLocaleChange((detail) => seen.push(`${detail.previousLocale}->${detail.locale}`));

      const viStore = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
      viStore.setLocale("vi");
      setSharedL10nStore(viStore);
      assert.deepEqual(seen, ["en->vi"]);
      assert.deepEqual(browser.browserEvents, []);

      const enStore = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
      setSharedL10nStore(enStore);
      assert.deepEqual(seen, ["en->vi", "vi->en"]);
      assert.deepEqual(browser.browserEvents, []);

      // Swapping to another store already on the same locale must NOT emit a spurious "en->en" event.
      const enStore2 = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
      setSharedL10nStore(enStore2);
      assert.deepEqual(seen, ["en->vi", "vi->en"]);
      unsub();
    } finally {
      browser.restore();
    }
  });

  it("handles lowercase en_pseudo case-insensitively in L10nStore.pluralIndex on custom fallback stores", () => {
    const viFallbackStore = new L10nStore({
      defaultFallbackLocale: "vi",
      enabledLocales: ["vi", "en"],
    });
    assert.equal(viFallbackStore.pluralIndex("en_PSEUDO", 2), 0);
    assert.equal(viFallbackStore.pluralIndex("en_pseudo", 2), 0);
  });
});
