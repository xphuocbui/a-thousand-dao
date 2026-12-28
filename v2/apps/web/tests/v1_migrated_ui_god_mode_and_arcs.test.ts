/**
 * Wave 15 Stage S2c (`U06`) — v1->v2 Migrated UI Contract Suite:
 * God Mode v2, 10 Story Seeds, 4 Storyteller Presets, Emergent Arcs & Observer World Pulse/Lenses.
 *
 * Source v1 suites:
 * - `unit/ui/god_mode_v2_ui_contract_test.gd`
 * - `unit/ui/emergent_arcs_ui_contract_test.gd`
 * - `unit/ui/observer_world_pulse_and_lenses_test.gd`
 * - `unit/ui/map_lenses_v2_test.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { MapProvinceCell, ObserverDashboardView, WorldLegendsView } from "@ttd/bridge-types";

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
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const SRC = path.resolve(HERE, "../src");
const assetPath = (url: string): string => path.join(REPO_ROOT, url.replace(/^\/+/, ""));
const readSrc = (...segs: string[]): string => fs.readFileSync(path.join(SRC, ...segs), "utf8");

const {
  STORYTELLER_PRESETS,
  STORYTELLER_PRESET_IDS,
  normalizeStorytellerPresetId,
  resolveStorytellerPresetLabel,
} = await import("../src/ui/overlays/storyteller_presets.js");
const {
  GOD_SECT_POLITICS_ACTIONS,
  GOD_SECT_RELATIONS,
  GOD_STORYTELLER_PRESETS,
  GOD_TABS,
  GOD_TIE_KINDS,
  GOD_WORLD_CYCLE_IDS,
  STORY_SEED_LOCALIZED,
  formatDivineRollbackConfirm,
  resolveStorySeedBanner,
  resolveStorySeedIcon,
} = await import("../src/ui/overlays/god_mode_catalog.js");
const { GodModeRollbackConfirm } = await import("../src/ui/overlays/god_mode_seeds_section.js");
const {
  RUN_UNTIL_SEASON_CAP,
  buildSpotlightEntries,
  buildWatchlistGroups,
  classifyHeadline,
  evaluateRunUntilStop,
} = await import("../src/ui/overlays/hud_overlays_helpers.js");
const {
  LEGENDS_CLASH_ICON,
  LEGENDS_DEATH_ICON,
  LEGENDS_HEADER_BANNER,
  LEGENDS_ICON_URL,
  LEGENDS_MEMORIAL_ICON,
  LEGENDS_RELIC_BANNER,
  LEGENDS_RELIC_ICON,
  LEGENDS_TABS,
  LEGENDS_WAR_BANNER,
  resolveEraBannerUrl,
  resolveRankMedalUrl,
} = await import("../src/ui/windows/world_legends/world_legends_helpers.js");
const {
  LegendsImmortalsTab,
  LegendsLedgerTab,
  LegendsRelicsTab,
  LegendsWarsTab,
  resolveLegendHolderTarget,
} = await import("../src/ui/windows/world_legends/WorldLegendsTabs.js");
const {
  MAP_LENSES,
  PALETTE_TEX_WIDTH,
  SECT_EXT_PALETTE,
  SECT_EXT_PALETTE_CB,
  SECT_REALM_PALETTE,
  SECT_REALM_PALETTE_CB,
  collectProjectProvinceIds,
  fillProvincePaletteBuffer,
  getActiveLensLegendSwatches,
  getLensShaderParams,
  hasVisibleProject,
  normalizeLensId,
  regionFallbackColor,
  resolveProvinceColor,
} = await import("../src/render/map/map_palettes.js");
const { MAP_LENS_OPTIONS } = await import("../src/ui/hud/MapLensPopover.js");
const { PSEUDO_LOCALE } = await import("../src/l10n/index.js");

const BANNED_EMOJI_RE = /[\u2694\u26A0\u2B50\u{1F300}-\u{1FAFF}]/u;

function makeLegendsFixture(overrides: Partial<WorldLegendsView> = {}): WorldLegendsView {
  return {
    year: 245,
    active_sect_count: 14,
    fallen_sect_count: 3,
    eras: [
      { era_id: "era_strife", name: "Age of Strife", start_year: 190, end_year: 225, summary: "Wars across the plains." },
      { era_id: "era_relic", name: "Relic Awakening", start_year: 225, end_year: null, summary: "Ancient blades resurface." },
    ],
    great_powers: [
      { sect_id: "s1", name: "Thiên Xu Môn", hegemony_rank: 1, status: "hegemon", alignment: "righteous", member_count: 140 },
      { sect_id: "s2", name: "Tùng Đạo Tông", hegemony_rank: 2, status: "great_power", alignment: "righteous", member_count: 112 },
      { sect_id: "s3", name: "Lạc Hà Các", hegemony_rank: 3, status: "rising", alignment: "neutral", member_count: 94 },
    ],
    legends: [
      { person_id: "p10", name: "Lâm Huyền", realm_index: 4, epitaph: "First Sword of the North", death_year: null, age: 412 },
      { person_id: "p20", name: "Tô Minh", realm_index: 3, epitaph: "Fell at Crimson Gorge", death_year: 238, age: 295 },
    ],
    legends_total: 12,
    fallen_legends_total: 5,
    wars: [],
    relics: [],
    ...overrides,
  };
}

function makeObserverDashboard(overrides: Partial<ObserverDashboardView> = {}): ObserverDashboardView {
  return {
    observer_mode: true,
    sandbox_enabled: false,
    storyteller_preset: "standard",
    living_count: 185,
    year: 210,
    season: 1,
    total_events_count: 12,
    active_era_id: "era_peace",
    recent_headlines: [],
    arcs: [],
    watched: [],
    memorials: [],
    pinned_replays: [],
    milestones: [],
    active_war_count: 0,
    active_drama_count: 0,
    active_market_count: 0,
    ...overrides,
  };
}

describe("U06.1: Storyteller Presets SSOT & Alias Normalization", () => {
  it("exposes exact 4 canonical presets with EN/VI/ZH copy and existing disk icons", () => {
    assert.deepEqual(STORYTELLER_PRESET_IDS, [
      "standard",
      "peaceful_dao",
      "turbulent_jianghu",
      "cataclysmic_chaos",
    ]);
    assert.deepEqual(GOD_STORYTELLER_PRESETS, STORYTELLER_PRESET_IDS);
    for (const preset of STORYTELLER_PRESETS) {
      assert.ok(preset.en.trim().length > 0);
      assert.ok(preset.vi.trim().length > 0);
      assert.ok(/[\u4e00-\u9fff]/.test(preset.zh), `ZH preset label for ${preset.preset_id} must contain Hanzi`);
      assert.ok(preset.summaryEn.trim().length > 0 && preset.summaryVi.trim().length > 0 && preset.summaryZh.trim().length > 0);
      assert.ok(fs.existsSync(assetPath(preset.icon)), `Missing preset icon on disk: ${preset.icon}`);
    }
  });

  it("normalizes canonical IDs, legacy aliases, and resolves localized labels including sandbox and en_PSEUDO", () => {
    assert.equal(normalizeStorytellerPresetId("standard"), "standard");
    assert.equal(normalizeStorytellerPresetId("  PEACEFUL_DAO "), "peaceful_dao");
    assert.equal(normalizeStorytellerPresetId("classic"), "standard");
    assert.equal(normalizeStorytellerPresetId("story"), "standard");
    assert.equal(normalizeStorytellerPresetId("balanced"), "standard");
    assert.equal(normalizeStorytellerPresetId("peaceful"), "peaceful_dao");
    assert.equal(normalizeStorytellerPresetId("turbulent"), "turbulent_jianghu");
    assert.equal(normalizeStorytellerPresetId("chaotic"), "cataclysmic_chaos");
    assert.equal(normalizeStorytellerPresetId("chaotic_realm"), "cataclysmic_chaos");
    assert.equal(normalizeStorytellerPresetId("unknown_preset"), null);
    assert.equal(normalizeStorytellerPresetId(null), null);
    assert.equal(normalizeStorytellerPresetId(undefined), null);

    assert.equal(resolveStorytellerPresetLabel("sandbox", "en"), "Sandbox");
    assert.equal(resolveStorytellerPresetLabel("sandbox", "zh_CN"), "沙盒");
    assert.equal(resolveStorytellerPresetLabel("turbulent", "vi"), "Giang Hồ Loạn Thế");
    assert.equal(resolveStorytellerPresetLabel("cataclysmic_chaos", "zh_CN"), "浩劫混沌");
    assert.equal(resolveStorytellerPresetLabel("bogus", "en"), "Standard");
    const pseudo = resolveStorytellerPresetLabel("peaceful_dao", PSEUDO_LOCALE);
    assert.ok(pseudo.length > "Peaceful Dao".length, `en_PSEUDO should expand label: ${pseudo}`);
  });
});

describe("U06.2: God Mode v2 Catalog, 10 Story Seeds, Destructive Guards & L10n Symmetry", () => {
  it("validates 4 God Mode tabs (25 unique ops), token catalogs, and every icon/banner path on disk", () => {
    assert.deepEqual(
      GOD_TABS.map((t) => [t.id, t.ops.length]),
      [
        ["sculpt", 10],
        ["fate", 5],
        ["world", 4],
        ["forge", 6],
      ],
    );
    const seenOps = new Set<string>();
    const destructiveOps = new Set<string>();
    for (const tab of GOD_TABS) {
      assert.ok(fs.existsSync(assetPath(tab.icon)), `Missing tab icon: ${tab.icon}`);
      assert.ok(fs.existsSync(assetPath(tab.banner)), `Missing tab banner: ${tab.banner}`);
      for (const op of tab.ops) {
        assert.equal(seenOps.has(op.op), false, `Duplicate God Mode op: ${op.op}`);
        seenOps.add(op.op);
        if (op.destructive) destructiveOps.add(op.op);
        assert.ok(fs.existsSync(assetPath(op.icon)), `Missing op icon for ${op.op}: ${op.icon}`);
        assert.ok(op.en.length > 0 && op.vi.length > 0 && op.zh.length > 0);
        assert.ok(op.hintEn.length > 0 && op.hintVi.length > 0 && op.hintZh.length > 0);
      }
    }
    assert.equal(seenOps.size, 25);
    for (const mustBeDestructive of ["drain_stones", "trigger_tribulation", "force_duel", "shatter_sect"]) {
      assert.ok(destructiveOps.has(mustBeDestructive), `${mustBeDestructive} must carry destructive confirm guard`);
    }
    assert.equal(GOD_TIE_KINDS.length, 8);
    assert.equal(GOD_WORLD_CYCLE_IDS.length, 7);
    assert.equal(GOD_SECT_POLITICS_ACTIONS.length, 3);
    assert.equal(GOD_SECT_RELATIONS.length, 5);
  });

  it("covers all 10 canonical Story Seeds in EN/VI/ZH with existing disk banners and medallions", () => {
    const expectedSeeds = [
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
    assert.deepEqual(Object.keys(STORY_SEED_LOCALIZED), expectedSeeds);
    expectedSeeds.forEach((seedId, idx) => {
      const entry = STORY_SEED_LOCALIZED[seedId];
      assert.ok(entry !== undefined);
      for (const field of entry) assert.ok(field.trim().length > 0, `Empty seed field for ${seedId}`);
      const icon = resolveStorySeedIcon(seedId, idx);
      const banner = resolveStorySeedBanner(seedId);
      assert.ok(fs.existsSync(assetPath(icon)), `Missing seed icon for ${seedId}: ${icon}`);
      assert.ok(fs.existsSync(assetPath(banner)), `Missing seed banner for ${seedId}: ${banner}`);
    });
    assert.ok(fs.existsSync(assetPath(resolveStorySeedBanner("unknown_custom_seed"))));
  });

  it("enforces ADR-0006/ADR-0017 zero WorldDB, zero banned emojis, and destructive armed-confirm guard in GodModeDrawer", () => {
    const drawerSrc = readSrc("ui/overlays/GodModeDrawer.tsx");
    const seedsSrc = readSrc("ui/overlays/god_mode_seeds_section.tsx");
    const catSrc = readSrc("ui/overlays/god_mode_catalog.ts");
    for (const [label, text] of [
      ["GodModeDrawer.tsx", drawerSrc],
      ["god_mode_seeds_section.tsx", seedsSrc],
      ["god_mode_catalog.ts", catSrc],
    ] as const) {
      assert.equal(text.includes("WorldDB"), false, `${label} must not reference WorldDB`);
      assert.equal(BANNED_EMOJI_RE.test(text), false, `${label} must not contain banned OS emoji chrome`);
    }
    assert.ok(drawerSrc.includes("if (item.destructive && pendingConfirmKey !== confirmKey)"));
    assert.ok(drawerSrc.includes("btn-god-sandbox-toggle"));
    assert.ok(drawerSrc.includes("btn-god-rollback"));
    assert.ok(drawerSrc.includes("setArmedRollback(true)"), "first click on btn-god-rollback arms confirmation instead of firing immediately");
    assert.ok(drawerSrc.includes("<GodModeRollbackConfirm"), "armed rollback renders Cancel-first confirmation showing years lost");
    assert.ok(drawerSrc.includes("god-sandbox-required-notice"));
    assert.ok(seedsSrc.includes("seed.requires_target && readTargetLive().length === 0"));

    // 2-step armed Divine Rollback confirmation shows years lost, checkpoint year, decree, and Cancel-first button order.
    const rbInfo = formatDivineRollbackConfirm(214, 200, "Drop Relic Lure");
    assert.equal(rbInfo.yearsLost, 14);
    assert.ok(rbInfo.summaryEn.includes("14 yr") && rbInfo.summaryEn.includes("Y200") && rbInfo.summaryEn.includes("Drop Relic Lure"));
    assert.ok(rbInfo.summaryVi.includes("14 năm") && rbInfo.summaryVi.includes("200"));
    assert.ok(rbInfo.summaryZh.includes("14 年") && rbInfo.summaryZh.includes("200"));
    const rbHtml = renderToStaticMarkup(
      createElement(GodModeRollbackConfirm, {
        lang: "en",
        currentYear: 214,
        checkpointYear: 200,
        decreeLabel: "Drop Relic Lure",
        busyCmd: false,
        onCancel: () => undefined,
        onConfirm: () => undefined,
      }),
    );
    assert.ok(rbHtml.includes('data-testid="god-rollback-confirm"'));
    assert.ok(rbHtml.includes("14 yr") && rbHtml.includes("Y200") && rbHtml.includes("Drop Relic Lure"));
    const cancelIdx = rbHtml.indexOf('data-testid="btn-god-rollback-cancel"');
    const confirmIdx = rbHtml.indexOf('data-testid="btn-god-rollback-confirm"');
    assert.ok(cancelIdx > 0 && confirmIdx > cancelIdx, "Cancel button precedes Confirm button (Cancel-first)");
  });

  it("verifies shipped assets/data/l10n/{en,vi}/observer_mode.json symmetry and placeholder token parity", () => {
    const enJson = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/data/l10n/en/observer_mode.json"), "utf8")) as {
      records: Record<string, Record<string, string>>;
    };
    const viJson = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/data/l10n/vi/observer_mode.json"), "utf8")) as {
      records: Record<string, Record<string, string>>;
    };
    const enKeys = Object.keys(enJson.records).sort();
    const viKeys = Object.keys(viJson.records).sort();
    assert.deepEqual(enKeys, viKeys, "EN and VI observer_mode.json record keys must match 1-to-1");
    const tokRe = /\{([A-Za-z0-9_]+)\}/g;
    for (const rk of enKeys) {
      const enRec = enJson.records[rk]!;
      const viRec = viJson.records[rk]!;
      assert.deepEqual(Object.keys(enRec).sort(), Object.keys(viRec).sort(), `Field parity failed for ${rk}`);
      for (const fk of Object.keys(enRec)) {
        const ev = String(enRec[fk]).trim();
        const vv = String(viRec[fk]).trim();
        assert.ok(ev.length > 0 && vv.length > 0, `Empty l10n value for ${rk}.${fk}`);
        const enToks = Array.from(new Set(Array.from(ev.matchAll(tokRe), (m) => m[1]))).sort();
        const viToks = Array.from(new Set(Array.from(vv.matchAll(tokRe), (m) => m[1]))).sort();
        assert.deepEqual(enToks, viToks, `Token mismatch for ${rk}.${fk}`);
      }
    }
  });
});

describe("U06.3: World Legends, Emergent Arcs & Observer World Pulse Helpers", () => {
  it("classifies headlines across EN/VI/ZH into wars, economy, divine, cast, and dramas", () => {
    assert.equal(classifyHeadline("Great Sect War erupted at Jade Peak"), "wars");
    assert.equal(classifyHeadline("Đại chiến tông môn bùng nổ"), "wars");
    assert.equal(classifyHeadline("两大宗门斗法激战"), "wars");
    assert.equal(classifyHeadline("Grand Auction cleared 500 LT"), "economy");
    assert.equal(classifyHeadline("Phường thị thương hội mở cửa"), "economy");
    assert.equal(classifyHeadline("坊市拍卖盛会开启"), "economy");
    assert.equal(classifyHeadline("Heavenly tribulation descends"), "divine");
    assert.equal(classifyHeadline("Thiên Đạo giáng lệnh"), "divine");
    assert.equal(classifyHeadline("天道敕令降临"), "divine");
    assert.equal(classifyHeadline("Elder Lin achieved a breakthrough"), "cast");
    assert.equal(classifyHeadline("Trưởng lão đột phá Hóa Thần"), "cast");
    assert.equal(classifyHeadline("宗门长老突破化神"), "cast");
    assert.equal(classifyHeadline("A secret vendetta smolders beneath calm tea"), "dramas");
  });

  it("caps Spotlight entries at 4, flags fallen cultivators, and partitions Watchlist groups", () => {
    const dash = makeObserverDashboard({
      watched: [
        { target_kind: "person", target_id: "p1", label: "A", detail: "Golden Core" },
        { target_kind: "npc", target_id: "p2", label: "B", detail: "Fallen in Y204" },
        { target_kind: "person", target_id: "p3", label: "C", detail: "Đã mất Y205" },
        { target_kind: "person", target_id: "p4", label: "D", detail: "陨落" },
        { target_kind: "person", target_id: "p5", label: "E", detail: "Nascent Soul" },
        { target_kind: "sect", target_id: "s1", label: "Thiên Xu", detail: "Hegemon" },
        { target_kind: "place", target_id: "l1", label: "Bạch Lộ", detail: "Market Hub" },
      ],
    });
    const spots = buildSpotlightEntries(dash, "en");
    assert.equal(spots.length, 4, "Spotlight strip caps at 4 cultivators");
    assert.equal(spots[0]?.alive, true);
    assert.equal(spots[1]?.alive, false);
    assert.equal(spots[2]?.alive, false);
    assert.equal(spots[3]?.alive, false);

    const groups = buildWatchlistGroups(dash);
    assert.equal(groups.npcs.length, 5);
    assert.equal(groups.sects.length, 1);
    assert.equal(groups.places.length, 1);

    // Run-Until safety cap at 40 seasons
    assert.equal(RUN_UNTIL_SEASON_CAP, 40);
    const capRes = evaluateRunUntilStop(
      { predicate: "next_era", startAbsSeason: 800, baselineHeadlineCount: 0, baselineArcCount: 0, baselinePreset: "standard" },
      840,
      dash,
    );
    assert.deepEqual(capRes, { stop: true, reason: "cap" });
  });

  it("validates WorldLegends helpers, holder target routing, zero GodMode leakage, and live tab rendering", () => {
    assert.equal(LEGENDS_TABS.length, 5);
    for (const url of [
      LEGENDS_HEADER_BANNER,
      LEGENDS_WAR_BANNER,
      LEGENDS_RELIC_BANNER,
      LEGENDS_ICON_URL,
      LEGENDS_CLASH_ICON,
      LEGENDS_RELIC_ICON,
      LEGENDS_DEATH_ICON,
      LEGENDS_MEMORIAL_ICON,
    ]) {
      assert.ok(fs.existsSync(assetPath(url)), `Missing WorldLegends asset: ${url}`);
    }
    assert.ok(resolveRankMedalUrl(1)?.includes("medal_rank_1_gold"));
    assert.ok(resolveRankMedalUrl(2)?.includes("medal_rank_2_silver"));
    assert.ok(resolveRankMedalUrl(3)?.includes("medal_rank_3_bronze"));
    assert.equal(resolveRankMedalUrl(4), null);
    assert.ok(resolveEraBannerUrl({ era_id: "blood_war", name: "Blood War" }, 0).includes("observer_war_header"));
    assert.ok(resolveEraBannerUrl({ era_id: "relic_dawn", name: "Relic Dawn" }, 1).includes("arc_relic_scramble"));
    assert.ok(resolveEraBannerUrl({ era_id: "sect_schism", name: "Schism" }, 2).includes("arc_sect_schism"));

    // Holder target resolution (RC8C-P2-11 / RC8C-P3-12)
    assert.deepEqual(resolveLegendHolderTarget("p42"), { kind: "character", targetId: "p42" });
    assert.deepEqual(resolveLegendHolderTarget("s7"), { kind: "sect", targetId: "s7" });
    assert.deepEqual(resolveLegendHolderTarget("l12"), { kind: "places", targetId: "l12" });
    assert.deepEqual(resolveLegendHolderTarget("showcase:l9"), { kind: "market", targetId: "l9" });
    assert.equal(resolveLegendHolderTarget("vault:s1"), null);
    assert.equal(resolveLegendHolderTarget("  "), null);
    assert.equal(resolveLegendHolderTarget(null), null);

    // ADR-0017: WorldLegends views are read-only and never dispatch god_mode_op
    const routeSrc = readSrc("ui/windows/world_legends/route.tsx");
    const tabsSrc = readSrc("ui/windows/world_legends/WorldLegendsTabs.tsx");
    assert.equal(routeSrc.includes("god_mode_op") || tabsSrc.includes("god_mode_op"), false);

    const fixture = makeLegendsFixture({
      relics: [
        { relic_id: "rel_1", name: "Huyền Băng Kiếm", grade: 4, holder_id: "p10", holder_name: "Lâm Huyền" },
        { relic_id: "rel_2", name: "Cổ Đỉnh", grade: 3, holder_id: "vault:hidden", holder_name: "Sealed Vault" },
      ],
    });
    const warsHtml = renderToStaticMarkup(createElement(LegendsWarsTab, { data: fixture, lang: "en" }));
    assert.ok(warsHtml.includes("Thiên Xu Môn"));
    assert.ok(warsHtml.includes("medal_rank_1_gold.png"));

    const relicsHtml = renderToStaticMarkup(createElement(LegendsRelicsTab, { data: fixture, lang: "en" }));
    assert.ok(relicsHtml.includes("Huyền Băng Kiếm"));
    assert.ok(relicsHtml.includes("Sealed Vault"));

    const emptyRelicsHtml = renderToStaticMarkup(
      createElement(LegendsRelicsTab, { data: makeLegendsFixture({ relics: [] }), lang: "vi" }),
    );
    assert.ok(emptyRelicsHtml.includes("legends-relics-empty"));

    const immHtml = renderToStaticMarkup(createElement(LegendsImmortalsTab, { data: fixture, lang: "en", manifest: null }));
    assert.ok(immHtml.includes("2 / 12"), "sampled immortals count displays visible/total");
    assert.ok(immHtml.includes("badge_memorial_tablet.png"), "fallen legend uses memorial tablet icon");

    const ledgerHtml = renderToStaticMarkup(createElement(LegendsLedgerTab, { data: fixture, lang: "zh_CN" }));
    assert.ok(ledgerHtml.includes("7 / 5"), "ledger displays living (12-5=7) / fallen (5)");
  });
});

describe("U06.4: Grand-Sim Map Lenses v2, Palette Uniqueness & Buffer Packing", () => {
  it("exposes all 10 localized lenses, normalizes v1/Rust aliases, and provides CSS-var-only swatches", () => {
    assert.equal(MAP_LENSES.length, 10);
    assert.deepEqual([...MAP_LENS_OPTIONS.map((o) => o.id)].sort(), [...MAP_LENSES].sort());
    for (const opt of MAP_LENS_OPTIONS) {
      assert.ok(opt.label.length > 0 && opt.labelVi.length > 0 && /[\u4e00-\u9fff]/.test(opt.labelZh));
      assert.ok(opt.hint.length > 0 && opt.hintVi.length > 0 && opt.hintZh.length > 0);
    }
    assert.equal(normalizeLensId("political"), "sect_realms");
    assert.equal(normalizeLensId("terrain"), "geography");
    assert.equal(normalizeLensId("qi"), "qi_density");
    assert.equal(normalizeLensId("development"), "tax_base");
    assert.equal(normalizeLensId("prosperity"), "tax_base");
    assert.equal(normalizeLensId("wonders"), "great_projects");
    assert.equal(normalizeLensId("qi_danger"), "danger_beasts");
    assert.equal(normalizeLensId("economy"), "trade_routes");
    assert.equal(normalizeLensId("diplomatic_war"), "diplomatic");
    assert.equal(normalizeLensId("calamities"), "calamity");
    assert.equal(normalizeLensId("unknown_fallback"), "sect_realms");

    for (const lens of MAP_LENSES) {
      const swatches = getActiveLensLegendSwatches(lens);
      assert.ok(swatches.length >= 2, `Lens ${lens} must provide >= 2 legend swatches`);
      for (const sw of swatches) {
        assert.ok(sw.swatchVar.startsWith("var(--ttd-"), `Swatch must use CSS var token: ${sw.swatchVar}`);
      }
      const shader = getLensShaderParams(lens);
      assert.equal(shader.nearTintFloor, lens === "sect_realms" ? 0.45 : 1.0);
    }
  });

  it("reserves 9 strictly unique sect colors in both normal and CB palettes and packs 705-province DataTexture", () => {
    for (const [name, pal] of [
      ["normal", SECT_REALM_PALETTE],
      ["colorblind", SECT_REALM_PALETTE_CB],
    ] as const) {
      assert.equal(pal.length, 9, `${name} sect realm palette must hold 9 slots`);
      const keys = new Set(pal.map(([r, g, b]) => `${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)}`));
      assert.equal(keys.size, 9, `all 9 named realms must have strictly unique RGBs (${name})`);
    }
    assert.equal(SECT_EXT_PALETTE.length, 4);
    assert.equal(SECT_EXT_PALETTE_CB.length, 4);

    // v1 map_lenses_v2_test.gd:803 — ALL 36 pairs in SECT_REALM_PALETTE_CB clear CIE Lab dE76 >= 26 under BOTH deut & prot,
    // plus s2 vs s5 >= 26 even when 50%-blended on parchment.
    const srgbToLin = (v: number): number => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
    const cvdLab = ([r, g, b]: readonly [number, number, number], isProt: boolean): readonly [number, number, number] => {
      const lr = srgbToLin(r);
      const lg = srgbToLin(g);
      const lb = srgbToLin(b);
      const sr = Math.min(1, Math.max(0, isProt ? 0.152286 * lr + 1.052583 * lg - 0.204868 * lb : 0.367322 * lr + 0.860646 * lg - 0.227968 * lb));
      const sg = Math.min(1, Math.max(0, isProt ? 0.114503 * lr + 0.786281 * lg + 0.099216 * lb : 0.280085 * lr + 0.672501 * lg + 0.047413 * lb));
      const sb = Math.min(1, Math.max(0, isProt ? -0.003882 * lr - 0.048116 * lg + 1.051998 * lb : -0.011820 * lr + 0.042940 * lg + 0.968881 * lb));
      const x = (sr * 0.4124564 + sg * 0.3575761 + sb * 0.1804375) / 0.95047;
      const y = sr * 0.2126729 + sg * 0.7151522 + sb * 0.0721750;
      const z = (sr * 0.0193339 + sg * 0.1191920 + sb * 0.9503041) / 1.08883;
      const f = (t: number): number => (t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116);
      const fx = f(x);
      const fy = f(y);
      const fz = f(z);
      return [116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)];
    };
    const dE76 = (a: readonly [number, number, number], b: readonly [number, number, number]): number =>
      Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
    for (let i = 0; i < SECT_REALM_PALETTE_CB.length; i += 1) {
      for (let j = i + 1; j < SECT_REALM_PALETTE_CB.length; j += 1) {
        const c1 = SECT_REALM_PALETTE_CB[i]!;
        const c2 = SECT_REALM_PALETTE_CB[j]!;
        const dDeut = dE76(cvdLab(c1, false), cvdLab(c2, false));
        const dProt = dE76(cvdLab(c1, true), cvdLab(c2, true));
        assert.ok(dDeut >= 26, `SECT_REALM_PALETTE_CB deut dE(s${i + 1},s${j + 1})=${dDeut.toFixed(1)} >= 26`);
        assert.ok(dProt >= 26, `SECT_REALM_PALETTE_CB prot dE(s${i + 1},s${j + 1})=${dProt.toFixed(1)} >= 26`);
      }
    }
    const parch: readonly [number, number, number] = [0.898, 0.851, 0.741];
    const blend = (c: readonly [number, number, number]): readonly [number, number, number] => [
      (parch[0] + c[0]) / 2,
      (parch[1] + c[1]) / 2,
      (parch[2] + c[2]) / 2,
    ];
    assert.ok(dE76(cvdLab(blend(SECT_REALM_PALETTE_CB[1]!), false), cvdLab(blend(SECT_REALM_PALETTE_CB[4]!), false)) >= 26);
    assert.ok(dE76(cvdLab(blend(SECT_REALM_PALETTE_CB[1]!), true), cvdLab(blend(SECT_REALM_PALETTE_CB[4]!), true)) >= 26);

    assert.deepEqual(regionFallbackColor(1, false), SECT_REALM_PALETTE[0]);
    assert.deepEqual(regionFallbackColor(10, true), SECT_REALM_PALETTE_CB[0]);

    // Project visibility & diplomatic / calamity distinct bands
    assert.equal(hasVisibleProject({ project_key: "tower", project_stage: 0, project_completed: false }), false);
    assert.equal(hasVisibleProject({ project_key: "tower", project_stage: 1, project_completed: false }), true);
    assert.equal(hasVisibleProject({ project_key: "tower", project_stage: 0, project_completed: true }), true);
    const projSet = collectProjectProvinceIds([
      { province_id: 12, project_key: "tower", project_stage: 2, project_completed: false },
      { province_id: 13, project_key: "tower", project_stage: 0, project_completed: false },
      { province_id: null, project_key: "tower", project_stage: 3, project_completed: true },
    ]);
    assert.deepEqual([...projSet], [12]);

    const mkCell = (id: number, colorSlot: number, metricNorm: number): MapProvinceCell => ({
      id,
      region_id: 1,
      owner_sect_id: null,
      color_slot: colorSlot,
      name: `P${id}`,
      metric_norm: metricNorm,
    });
    const dipWar = resolveProvinceColor(mkCell(1, 1, 0.9), "diplomatic", false);
    const dipAlly = resolveProvinceColor(mkCell(2, 1, 0.3), "diplomatic", false);
    assert.notDeepEqual(dipWar.rgb, dipAlly.rgb);

    const calCalm = resolveProvinceColor(mkCell(1, 1, 0.0), "calamity", false);
    const calScar = resolveProvinceColor(mkCell(2, 1, 0.3), "calamity", false);
    const calActive = resolveProvinceColor(mkCell(3, 1, 0.8), "calamity", false);
    assert.ok(calCalm.alpha < calScar.alpha && calScar.alpha < calActive.alpha);

    const buf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    const cells: MapProvinceCell[] = [
      mkCell(1, 1, 0.8),
      mkCell(2, 2, 0.4),
      mkCell(12, 0, 0.5),
    ];
    fillProvincePaletteBuffer(buf, cells, "sect_realms", false);
    assert.equal(buf[3], 0, "index 0 water remains transparent");
    assert.ok(buf[1 * 4 + 3]! > 0 && buf[2 * 4 + 3]! > 0, "great sect slots are tinted");
    assert.equal(buf[12 * 4 + 3], 0, "unclaimed land stays untinted in sect_realms");

    fillProvincePaletteBuffer(buf, cells, "great_projects", false, projSet);
    assert.ok(buf[12 * 4 + 3]! > buf[1 * 4 + 3]!, "province with active Great Project stands out strongly");
  });
});
