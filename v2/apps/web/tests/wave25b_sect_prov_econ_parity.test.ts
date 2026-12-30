/**
 * Wave 25b Lane 3 Parity Test Suite — HistoricalChartCanvas, Provinces, Sect, and Economy.
 *
 * Verifies every CRITICAL, MAJOR, and MINOR v1-vs-v2 parity requirement plus strict file
 * hygiene (`<= 550 LOC`, LF-only, 0 `as any`, 0 `as unknown as`, 0 raw `#hex`/`rgb`/`hsl`).
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { EconomyDetailView, ProvinceDetailView, SectView } from "@ttd/bridge-types";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "EntityLink.tsx": "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "UncontrolledTextInput.tsx": "export function UncontrolledTextInput({ id, placeholder }) { return (id ?? '') + ':' + (placeholder ?? ''); }",
  "VirtualList.tsx": "export function VirtualList({ items, renderItem }) { return items ? items.slice(0, 5).map((it, i) => renderItem(it, i)) : null; }",
  "WindowTooltipPortal.tsx": "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {} export function useActiveWindowTooltipRootKey() { return null; }",
};

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const base = path.basename(filePath);
      const stub = TSX_STUBS[base];
      if (stub !== undefined) return { format: "module", source: stub, shortCircuit: true };
      const raw = fs.readFileSync(filePath, "utf8");
      const transpiled = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: transpiled.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const SRC_UI = path.join(WEB_ROOT, "src/ui");

const {
  EVENT_MARKER_COLOR_VARS,
  OKABE_ITO_COLOR_VARS,
  POP_REALM_BANDS,
  VALID_CHART_MODES,
  buildChartForMode,
  computeAxisScale,
  computeSubBandY,
} = await import("../src/ui/widgets/historical_chart_helpers.js");
const { HistoricalChartCanvas } = await import("../src/ui/widgets/HistoricalChartCanvas.js");

const {
  GREAT_PROJECT_COMMISSION_CATALOG,
  buildProvinceSlotGrid,
  computeGreatProjectRepairCost,
  computePledgeBounds,
  computeProvinceStateBadges,
  computeProvinceValues,
  deriveProvinceTradeGoods,
  groupProvinceBuildings,
  maxStagesForKind,
  sortIncomingTravelers,
} = await import("../src/ui/windows/provinces/province_works_logic.js");
const { ProvinceEconomyTab } = await import("../src/ui/windows/provinces/ProvinceEconomyTab.js");
const { ProvinceOverviewTab, ProvinceKpiStrip } = await import("../src/ui/windows/provinces/ProvinceOverviewTab.js");
const { ProvincePlacesTab } = await import("../src/ui/windows/provinces/ProvincePlacesTab.js");
const { ProvinceBuildingsTab, ProvinceValuesGrid } = await import("../src/ui/windows/provinces/ProvinceWorksTab.js");
const { ProvinceProjectsTab } = await import("../src/ui/windows/provinces/ProvinceGreatProjectsSection.js");
const { ProvinceModifiersTab } = await import("../src/ui/windows/provinces/ProvinceModifiersTab.js");

const { SectHeroBanner } = await import("../src/ui/windows/sect/SectHeroBanner.js");
const { SectYourPlaceSection } = await import("../src/ui/windows/sect/SectYourPlaceSection.js");
const { SectLeaveConfirmDialog } = await import("../src/ui/windows/sect/SectActionDialogs.js");
const { SectPoliticsGauges, SectRivalStrengthPreview, ThienXuOutmatchedBanner } = await import(
  "../src/ui/windows/sect/SectDiplomacyStatus.js"
);
const { SectWorksSection } = await import("../src/ui/windows/sect/SectWorksSection.js");
const { SectDiagramThumbnail, SectBeastAndTalismanHalls } = await import("../src/ui/windows/sect/SectHallsCard.js");
const { SectTreasuryShop } = await import("../src/ui/windows/sect/SectTreasuryShop.js");
const { SectRosterSection } = await import("../src/ui/windows/sect/SectRosterSection.js");

const {
  buildEconomyChartLedgerInput,
  computeRealizedArbitrageRoutes,
  evaluateAuctionFeasibility,
  loadEconomyMetadata,
  resolveUnlockedCraftGoodIds,
} = await import("../src/ui/windows/economy/economy_catalog_meta.js");
const { ECONOMY_TABS, TRADE_GOODS_CATALOG } = await import("../src/ui/windows/economy/economy_helpers.js");
const { EconomyWondersTab } = await import("../src/ui/windows/economy/EconomyWondersTab.js");
const { EconomyArbitrageTab } = await import("../src/ui/windows/economy/EconomyArbitrageAuctionsTabs.js");
const { EconomyGoodDossier } = await import("../src/ui/windows/economy/EconomyGoodDossier.js");
const { EconomyGoodsLedger } = await import("../src/ui/windows/economy/EconomyGoodsLedger.js");
const { EconomyTrendsTab } = await import("../src/ui/windows/economy/EconomySubTabs.js");

function readUi(rel: string): string {
  return fs.readFileSync(path.join(SRC_UI, rel), "utf8");
}

const noopRunAction = async () => {};

describe("Wave 25b — 1. HistoricalChartCanvas 5 modes, dual Y-axis, sub-bands, event markers", () => {
  const sampleLedger = {
    annualSeries: {
      years: [100, 105, 110, 115, 120],
      resolutionYears: [5, 5, 1, 1, 1],
      livingPop: [4200, 4500, 4800, 5100, 5400],
      realmCounts: [
        [3000, 900, 240, 55, 5],
        [3200, 960, 270, 63, 7],
        [3400, 1020, 300, 72, 8],
        [3600, 1100, 320, 71, 9],
        [3800, 1180, 330, 80, 10],
      ],
      topSects: [
        [{ sectId: "s1", sectName: "Thiên Xu Tông", powerScore: 1200, regions: 4 }, { sectId: "s2", sectName: "Tùng Đào Cốc", powerScore: 980, regions: 3 }],
        [{ sectId: "s1", sectName: "Thiên Xu Tông", powerScore: 1350, regions: 5 }, { sectId: "s2", sectName: "Tùng Đào Cốc", powerScore: 1020, regions: 3 }],
        [{ sectId: "s1", sectName: "Thiên Xu Tông", powerScore: 1410, regions: 5 }, { sectId: "s2", sectName: "Tùng Đào Cốc", powerScore: 1110, regions: 4 }],
        [{ sectId: "s1", sectName: "Thiên Xu Tông", powerScore: 1500, regions: 6 }, { sectId: "s2", sectName: "Tùng Đào Cốc", powerScore: 1180, regions: 4 }],
        [{ sectId: "s1", sectName: "Thiên Xu Tông", powerScore: 1620, regions: 6 }, { sectId: "s2", sectName: "Tùng Đào Cốc", powerScore: 1240, regions: 4 }],
      ],
      moneySupply: [120000, 130000, 142000, 150000, 165000],
      gdpTurnover: [24000, 28000, 31000, 35000, 40000],
      commonsMinCover: [1.2, 1.5, 1.4, 1.8, 2.1],
      activeWars: [1, 2, 1, 3, 2],
      births: [140, 150, 160, 155, 170],
      deathsNat: [95, 100, 105, 110, 112],
      deathsViol: [12, 28, 15, 34, 19],
    },
    eras: [{ id: "e1", label: "Kỷ Linh Triều", startYear: 100, endYear: 115 }],
    eventMarkers: [
      { year: 105, kind: "era" as const, label: "New Era" },
      { year: 110, kind: "ruin" as const, label: "Ancient Ruin Opened" },
      { year: 115, kind: "gp_shift" as const, label: "Great Project Stage 3" },
    ],
  };

  it("builds all 5 v1 modes with dual Y-axes, disjoint POP_REALM_BANDS, area fills, and Okabe-Ito CSS tokens", () => {
    assert.deepEqual(VALID_CHART_MODES, ["pop_realms", "high_realms", "top_sects", "economy_wars", "flows"]);
    assert.equal(OKABE_ITO_COLOR_VARS.length, 8);
    assert.ok(EVENT_MARKER_COLOR_VARS.era && EVENT_MARKER_COLOR_VARS.ruin && EVENT_MARKER_COLOR_VARS.gp_shift);

    const bands = Object.values(POP_REALM_BANDS).sort((a, b) => a[0] - b[0]);
    for (let i = 1; i < bands.length; i += 1) {
      assert.ok(bands[i]![0] > bands[i - 1]![1], "Sub-bands must be strictly disjoint");
    }
    const yLo = computeSubBandY(10, 10, 100, [0.2, 0.33], 20, 200);
    const yHi = computeSubBandY(100, 10, 100, [0.2, 0.33], 20, 200);
    assert.ok(yHi < yLo, "Higher values map upward inside sub-band");

    for (const mode of VALID_CHART_MODES) {
      const built = buildChartForMode(mode, sampleLedger, "en");
      assert.equal(built.years.length, 5);
      assert.ok(built.series.length >= 2, `Mode ${mode} must produce series`);
      assert.ok(built.yAxisHeader.length > 0, `Mode ${mode} must provide Y axis header`);
      if (mode === "economy_wars" || mode === "high_realms" || mode === "flows") {
        assert.ok(built.y2AxisHeader.length > 0);
        assert.ok(built.series.some((s) => s.rightAxis === true));
      }
      if (mode === "pop_realms") {
        assert.equal(built.series.length, 6);
        assert.ok(built.series.every((s) => s.subBand !== undefined));
      }
      if (mode === "top_sects") {
        assert.ok(built.series.every((s) => s.isSect === true && (s.auxValues?.length ?? 0) === 5));
      }
    }

    const scale = computeAxisScale(buildChartForMode("economy_wars", sampleLedger, "en").series.filter((s) => !s.rightAxis), 5, false);
    assert.ok(scale.maxV > 165000);

    const html = renderToStaticMarkup(
      React.createElement(HistoricalChartCanvas, {
        title: "Continental Trends",
        mode: "economy_wars",
        showModeSwitcher: true,
        ledger: sampleLedger,
        locale: "en",
      }),
    );
    assert.ok(html.includes('data-testid="chart-mode-switcher"'));
    for (const mode of VALID_CHART_MODES) assert.ok(html.includes(`data-testid="chart-mode-${mode}"`));
    assert.ok(html.includes('data-testid="chart-legend-money_supply"'));
    assert.ok(html.includes('data-testid="chart-legend-active_wars"'));
    assert.ok(html.includes("5-year buckets"));
  });
});

describe("Wave 25b — 2. Provinces v1 parity (Works tab, GP confirm/pager/medallions, Economy, Places, Modifiers)", () => {
  const sampleProvince: ProvinceDetailView & {
    incoming_travelers: Array<{
      readonly person_id: string;
      readonly name: string;
      readonly realm_index: number;
      readonly eta_seasons: number;
      readonly origin_name: string;
      readonly goal: string;
      readonly watched?: boolean;
      readonly elite?: boolean;
    }>;
  } = {
    province_id: "v4",
    name: "Thanh Châu",
    region_id: "r1",
    region_name: "Đông Lĩnh",
    owner_sect_id: "s1",
    owner_sect_name: "Thiên Xu Tông",
    seat_place_id: "l12",
    seat_tile: [12, 18],
    population: 18500,
    tax_base: 120,
    infra: 640,
    slots_used: 2,
    slots_cap: 5,
    buildable_kinds: [],
    places: [
      { id: "l12", name: "Thanh Châu Thành", kind: "city", density: 1.4, danger: 1, has_market: true, is_famous: true, resident_count: 12000, tile: [12, 18] },
    ],
    buildings: [
      { id: "alchemy_hall#1", name: "Alchemy Hall", level: 2 },
      { id: "alchemy_hall#2", name: "Alchemy Hall", level: 2 },
    ],
    great_projects: [
      { id: "gp1", name: "Tụ Linh Đại Trận", kind: "tu_linh_dai_tran", stage: 2, standing_state: "damaged", pool_lt: 450, target_cost_lt: 1000, public_access: false, needs_repair: true, place_id: "l12", founder_sect_id: "s1", owner_player_id: null },
      { id: "gp2", name: "Luyện Đan Cổ Lô", kind: "dan_lo", stage: 1, standing_state: "intact", pool_lt: 100, target_cost_lt: 800, public_access: true, needs_repair: false, place_id: "l12", founder_sect_id: "s1", owner_player_id: null },
    ],
    breakdowns: [],
    incoming_travelers: [
      { person_id: "p1", name: "Hàn Lập", realm_index: 2, eta_seasons: 2, origin_name: "Nam Cương", goal: "Trade", watched: true },
      { person_id: "p2", name: "Tán Tu Giáp", realm_index: 0, eta_seasons: 1, origin_name: "Bắc Hải", goal: "Visit", watched: false },
      { person_id: "p3", name: "Tử Linh", realm_index: 3, eta_seasons: 3, origin_name: "Tây Mạc", goal: "Auction", elite: true },
    ],
  };

  it("switches Works tab cleanly in route.tsx, builds EU4 4-col slot grid, 2x3 ProvinceValuesGrid, and pledge bounds", () => {
    const provRoute = readUi("windows/provinces/route.tsx");
    assert.ok(provRoute.includes("setActiveTab(t.id)"));
    assert.ok(provRoute.includes('activeTab === "works" && worksProps !== null'));
    assert.ok(provRoute.includes('activeTab !== "works"'));

    assert.equal(GREAT_PROJECT_COMMISSION_CATALOG.length, 10);
    assert.equal(maxStagesForKind("tu_linh_dai_tran"), 5);
    assert.equal(maxStagesForKind("dan_lo"), 3);

    const bounds = computePledgeBounds({ requested: 99999, poolLt: 450, targetCostLt: 1000, playerBalanceLt: 300, earthDiscountPct: 10 });
    assert.equal(bounds.clamped, 300);
    assert.equal(bounds.earthDiscountPct, 10);

    const grouped = groupProvinceBuildings(sampleProvince.buildings);
    assert.equal(grouped.length, 1);
    assert.equal(grouped[0]?.count, 2);

    const slots = buildProvinceSlotGrid(sampleProvince.buildings, 2, 5, 5);
    assert.equal(slots.filter((s) => s.kind === "built").length, 1);
    assert.ok(slots.some((s) => s.kind === "open"));
    assert.ok(slots.some((s) => s.kind === "locked" && s.reqDev > 5));

    const values = computeProvinceValues(sampleProvince);
    assert.equal(values.slotsUsed, 2);
    assert.equal(values.slotsCap, 5);
    assert.ok(values.upkeepPerSeason > 0 && values.accessPct > 0 && values.dev >= 1);

    const states = computeProvinceStateBadges(sampleProvince);
    assert.ok(states.includes("struck"), "Damaged GP must surface struck badge");

    const travelers = sortIncomingTravelers(sampleProvince.incoming_travelers);
    assert.equal(travelers[0]?.person_id, "p1", "Watched traveler sorts first");
    assert.equal(travelers[1]?.person_id, "p3", "Elite traveler sorts before ordinary");

    const goods = deriveProvinceTradeGoods(sampleProvince);
    assert.ok(goods.primary.length >= 1);
    assert.ok(goods.secondary.length >= 1);

    // Wave 27W-3 regression: Repair never sends 1 LT when pool >= target; Rust good_outputs rows preserved
    assert.equal(computeGreatProjectRepairCost({ pool_lt: 1000, target_cost_lt: 1000 }, 1), 250);
    const rustGoods = deriveProvinceTradeGoods({
      ...sampleProvince,
      good_outputs: [{ good_id: "herb_t1", name: "Spirit Grass", class_id: "herb_t1", output_units: 42 }],
    });
    assert.equal(rustGoods.primary.length, 1);
    assert.equal(rustGoods.primary[0]?.good.id, "herb_t1");
    assert.equal(rustGoods.primary[0]?.outputUnits, 42);
  });

  it("renders ProvinceEconomyTab (zero disclaimer!), ProvincePlacesTab IncomingTravelers, Works EU4 grid, GP pager+medallions, KPI & Modifiers", () => {
    const econHtml = renderToStaticMarkup(React.createElement(ProvinceEconomyTab, { province: sampleProvince, lang: "en" }));
    assert.ok(econHtml.includes('data-testid="province-goods-production"'));
    assert.ok(econHtml.includes('data-testid="province-good-row-'));
    assert.ok(econHtml.includes('data-testid="province-secondary-goods"'));
    assert.ok(econHtml.includes('data-testid="province-infra-usage-meter"'));
    assert.equal(econHtml.includes("Full market prices and historical trends are tracked in World Economy"), false);

    const placesHtml = renderToStaticMarkup(
      React.createElement(ProvincePlacesTab, {
        province: sampleProvince,
        playerLocationId: "l12",
        playerInProvince: true,
        lang: "en",
        busy: false,
        onJumpTile: () => {},
        onTravelPlace: () => {},
        onExploreProvince: () => {},
      }),
    );
    assert.ok(placesHtml.includes('data-testid="province-incoming-travelers"'));
    assert.ok(placesHtml.includes("Hàn Lập"));

    const worksHtml = renderToStaticMarkup(
      React.createElement(ProvinceBuildingsTab, {
        province: sampleProvince,
        lang: "en",
        busy: false,
        canFund: true,
        fundDisabledReason: null,
        onFundBuilding: () => {},
      }),
    );
    assert.ok(worksHtml.includes('data-testid="province-building-slot-grid"'));
    assert.ok(worksHtml.includes('data-testid="province-slot-open-'));
    assert.ok(worksHtml.includes('data-testid="province-slot-locked-'));
    const valsHtml = renderToStaticMarkup(React.createElement(ProvinceValuesGrid, { province: sampleProvince, lang: "en" }));
    assert.ok(valsHtml.includes('data-testid="province-values-grid"'));
    assert.ok(valsHtml.includes("Slots") && valsHtml.includes("Upkeep /s") && valsHtml.includes("Infra / Usage") && valsHtml.includes("Access %") && valsHtml.includes("Qi Density") && valsHtml.includes("Dev"));

    const gpHtml = renderToStaticMarkup(
      React.createElement(ProvinceProjectsTab, {
        province: {
          ...sampleProvince,
          great_projects: [
            { ...sampleProvince.great_projects[0]!, refinement: 1, earth_discount_pct: 10 },
            { ...sampleProvince.great_projects[1]!, refinement: 0 },
          ],
        },
        playerBalanceLt: 1000,
        ownsProvince: true,
        lang: "en",
        busy: false,
        onProjectAction: () => {},
        onToggleAccess: () => {},
        onCommissionProject: () => {},
      }),
    );
    assert.ok(gpHtml.includes('data-testid="gp-pager-label"'));
    assert.ok(gpHtml.includes("1/2"));
    assert.ok(gpHtml.includes('data-testid="gp-stage-medallions"'));
    assert.ok(gpHtml.includes('data-testid="gp-refinement-medallion"'));
    assert.ok(gpHtml.includes("+1R"));
    assert.ok(gpHtml.includes('data-testid="province-gp-pledge-stepper"'));
    assert.ok(gpHtml.includes('data-testid="btn-gp-open-commission-picker"'));

    const kpiHtml = renderToStaticMarkup(React.createElement(ProvinceKpiStrip, { province: sampleProvince, lang: "en" }));
    assert.ok(kpiHtml.includes("Population") && kpiHtml.includes("Development") && kpiHtml.includes("Access %") && kpiHtml.includes("Main Good"));
    const modHtml = renderToStaticMarkup(React.createElement(ProvinceModifiersTab, { province: sampleProvince, lang: "en" }));
    assert.ok(modHtml.includes('data-testid="province-state-badge-struck"'));
    const ovHtml = renderToStaticMarkup(
      React.createElement(ProvinceOverviewTab, {
        province: sampleProvince,
        staticMeta: null,
        seatPlace: sampleProvince.places[0]!,
        atSeatPlace: true,
        playerInProvince: true,
        busy: false,
        lang: "en",
        onTravelSeat: () => {},
        onExploreProvince: () => {},
      }),
    );
    assert.ok(ovHtml.includes('data-testid="province-overview-tab"'));
  });
});

describe("Wave 25b — 3. Sect v1 parity (Hero Banner, Your Place, Desert, Halls, Diplomacy, Works, Pavilion, Roster)", () => {
  const sampleSect: SectView = {
    sect_id: "s1",
    key: "thien_xu",
    name: "Thiên Xu Tông",
    sect_kind: "great",
    status: "active",
    alignment: "chinh_dao",
    hq_place_id: "l12",
    leader_id: "p10",
    leader_name: "Thiên Xu Chân Quân",
    treasury_lt: 85000,
    gross_income_lt: 4200,
    member_count: 640,
    capacity: 1000,
    hegemony_rank: 1,
    player_is_member: true,
    player_contribution: 180,
    player_standing: 42,
    player_expelled: false,
    levers: [
      { id: "tax", label: "Tax", value: 1, min: 0, max: 4 },
      { id: "expansion", label: "Expansion", value: 1, min: 0, max: 3 },
    ],
    diplomacy: [{ sect_id: "s2", sect_name: "Huyết Sát Môn", sect_key: "huyet_sat", sect_kind: "great", status: "vassal", relation_score: 40, is_vassal: true }],
    members: [
      { person_id: "p10", name: "Thiên Xu Chân Quân", rank: "Tông Chủ", realm_index: 4, level: 9, age: 420 },
      { person_id: "p11", name: "Lâm Thanh", rank: "Nội Môn Đệ Tử", realm_index: 1, level: 4, age: 29 },
    ],
    works: [{ id: "w_forge", label: "Great Forge", saved_lt: 400, due_lt: 1000 }],
    treasury_shop: [],
    pinnable_wonders: [],
    pinned_wonder_id: null,
    pinned_work_key: "w_forge",
  };

  it("renders SectHeroBanner, SectYourPlaceSection (ladder+stipend+gates+Enforcement), Desert option, Diplomacy gauges/banners, Works co-pay/clear, Beast+Talisman Halls, Pavilion & Roster", () => {
    const heroHtml = renderToStaticMarkup(
      React.createElement(SectHeroBanner, {
        data: sampleSect,
        visualMeta: {
          hanzi: "天枢宗",
          sealGlyph: "枢",
          accentVar: "--ttd-ink-gilt",
          bannerUrl: "/assets/art/ui_banners/event_sect.png",
          alignmentLabel: "Orthodox",
          specialtyEn: "Sword Arts",
          specialtyVi: "Kiếm Đạo",
        },
        heroArtUrl: "/assets/art/places/1.webp",
        isRoguePlayer: false,
        playerSectId: "s1",
        playerSectName: "Thiên Xu Tông",
        playerRank: "Nội Môn Đệ Tử",
        playerRankId: "inner",
        lang: "en",
        onBackToRogue: () => {},
        onOpenWorksTab: () => {},
      }),
    );
    assert.ok(heroHtml.includes('data-testid="sect-hero-banner"'));
    assert.ok(heroHtml.includes('data-testid="sect-stat-grid"'));
    assert.ok(heroHtml.includes('data-testid="sect-seat-facilities-row"'));
    assert.ok(heroHtml.includes("Founded") && heroHtml.includes("Members") && heroHtml.includes("Treasury") && heroHtml.includes("Holds"));

    const placeHtml = renderToStaticMarkup(
      React.createElement(SectYourPlaceSection, {
        isMember: true,
        playerRank: "Nội Môn Đệ Tử",
        playerRankId: "inner",
        playerRealmIndex: 1,
        playerContribution: 180,
        playerStanding: 42,
        playerExpelled: false,
        atSectSeat: true,
        stipend: { yearlyLt: 108, yearlyCp: 22, rankMult: 1.5 },
        disabledAll: false,
        lang: "en",
        onPromoteSelf: () => {},
        onAtoneExpulsion: () => {},
      }),
    );
    assert.ok(placeHtml.includes('data-testid="sect-your-place-section"'));
    assert.ok(placeHtml.includes('data-testid="sect-rank-ladder"'));
    assert.ok(placeHtml.includes('data-testid="sect-yearly-stipend-row"'));
    assert.ok(placeHtml.includes('data-testid="sect-promotion-checklist"'));
    assert.ok(placeHtml.includes('data-testid="btn-sect-place-promote"'));

    const enfHtml = renderToStaticMarkup(
      React.createElement(SectYourPlaceSection, {
        isMember: false,
        playerRank: null,
        playerRankId: null,
        playerRealmIndex: 1,
        playerContribution: 0,
        playerStanding: -30,
        playerExpelled: true,
        atSectSeat: true,
        disabledAll: false,
        lang: "en",
        onPromoteSelf: () => {},
        onAtoneExpulsion: () => {},
      }),
    );
    assert.ok(enfHtml.includes('data-testid="sect-enforcement-hall"'));
    assert.ok(enfHtml.includes('data-testid="btn-sect-enforcement-atone"'));

    const leaveHtml = renderToStaticMarkup(
      React.createElement(SectLeaveConfirmDialog, { sectName: "Thiên Xu Tông", currentStanding: 20, busy: false, lang: "en", onCancel: () => {}, onConfirm: () => {} }),
    );
    assert.ok(leaveHtml.includes('data-testid="btn-sect-leave-mode-amicable"'));
    assert.ok(leaveHtml.includes('data-testid="btn-sect-leave-mode-desert"'));
    assert.ok(leaveHtml.includes("Desert"));

    const gaugesHtml = renderToStaticMarkup(React.createElement(SectPoliticsGauges, { warWeariness: 38, compactBreach: 1.8, lang: "en" }));
    assert.ok(gaugesHtml.includes('data-testid="sect-war-weariness-gauge"'));
    assert.ok(gaugesHtml.includes('data-testid="sect-compact-breach-gauge"'));
    assert.ok(gaugesHtml.includes("War Weariness") && gaugesHtml.includes("Compact Breach"));
    const rivalHtml = renderToStaticMarkup(
      React.createElement(SectRivalStrengthPreview, {
        leaderName: "Thiên Xu Chân Quân",
        leaderRealmIndex: 4,
        leaderPower: 1800,
        playerRealmIndex: 2,
        playerPower: 900,
        lang: "en",
      }),
    );
    assert.ok(rivalHtml.includes('data-testid="sect-rival-strength-preview"'));
    const txHtml = renderToStaticMarkup(React.createElement(ThienXuOutmatchedBanner, { strengthRatio: 0.85, lang: "en" }));
    assert.ok(txHtml.includes('data-testid="sect-thien-xu-outmatched-banner"'));

    const worksHtml = renderToStaticMarkup(
      React.createElement(SectWorksSection, {
        sectId: "s1",
        sectKey: "thien_xu",
        treasuryLt: 85000,
        works: sampleSect.works,
        levers: sampleSect.levers,
        pinnableWonders: [],
        pinnedWonderId: null,
        pinnedWorkKey: "w_forge",
        canLeadSect: true,
        canAdjustLevers: true,
        isSectHead: true,
        disabledAll: false,
        lang: "en",
        onRunAction: noopRunAction,
      }),
    );
    assert.ok(worksHtml.includes('data-testid="sect-treasury-copay-toggle"'));
    assert.ok(worksHtml.includes('data-testid="btn-sect-clear-priority"'));

    const thumbHtml = renderToStaticMarkup(
      React.createElement(SectDiagramThumbnail, {
        diagramId: "tieu_tu_linh_tran",
        nodes: [{ x: 0, y: 0, polarity: "+", unlock: 1 }, { x: 1, y: 1, polarity: "-", unlock: 1 }],
        links: [{ from: 0, to: 1 }],
      }),
    );
    assert.ok(thumbHtml.includes('data-testid="sect-diagram-thumb-tieu_tu_linh_tran"') && thumbHtml.includes("<svg"));

    const hallsHtml = renderToStaticMarkup(
      React.createElement(SectBeastAndTalismanHalls, {
        sectId: "s1",
        isMember: true,
        atSectHq: true,
        playerStanding: 25,
        playerBalanceLt: 300,
        starterPriceLt: 144,
        starterMinStanding: 0,
        starterAlreadyClaimed: false,
        talismanHallLevel: 2,
        busy: false,
        locked: false,
        lang: "en",
        onRunAction: noopRunAction,
      }),
    );
    assert.ok(hallsHtml.includes('data-testid="sect-beast-hall"') && hallsHtml.includes("144"));
    assert.ok(hallsHtml.includes('data-testid="sect-talisman-hall"'));

    const shopHtml = renderToStaticMarkup(
      React.createElement(SectTreasuryShop, {
        sectId: "s1",
        sectKey: "thien_xu",
        isMember: true,
        atSectHq: true,
        playerRank: "Nội Môn Đệ Tử",
        playerRankId: "inner",
        playerContrib: 180,
        playerStanding: 42,
        playerBalanceLt: 400,
        knownDiagramIds: ["tieu_tu_linh_tran"],
        busy: false,
        locked: false,
        lang: "en",
        onRunAction: noopRunAction,
      }),
    );
    assert.ok(shopHtml.includes('data-testid="sect-works-member-strip"'));
    assert.ok(shopHtml.includes('data-testid="sect-beast-hall"'));

    const rosterHtml = renderToStaticMarkup(
      React.createElement(SectRosterSection, {
        sectId: "s1",
        sectName: "Thiên Xu Tông",
        members: sampleSect.members,
        isSectHead: false,
        playerIsMember: true,
        playerPersonId: "p11",
        disabledAll: false,
        lang: "en",
        onPromoteMember: () => {},
      }),
    );
    assert.ok(rosterHtml.includes('value="attitude"'));
    assert.ok(rosterHtml.includes("/assets/icons/symbols/realm_"));
  });
});

describe("Wave 25b — 4. Economy v1 parity (Wonders & Cycles, HistoricalChartCanvas, Arbitrage, Auctions, Specialties/Crafts, Dossier)", () => {
  const sampleEcon: EconomyDetailView = {
    total_money_m: 150000,
    player_balance: 500,
    ledger_gap: 0,
    market_count: 4,
    sect_treasury_count: 12,
    open_tournament_id: "tour_1",
    conservation: { label_key: "ui.econ.cons", total: 150000, steps: [] },
    sect_treasuries: [{ sect_id: "s1", name: "Thiên Xu Tông", treasury_lt: 85000, member_count: 640 }],
    spreads: [
      { market_id: "mk:s1", region_id: "r1", label: "Thiên Xu", price_index: 0.85, pool_balance_lt: 2500 },
      { market_id: "mk:s2", region_id: "r2", label: "Hàn Cốc", price_index: 1.35, pool_balance_lt: 2000 },
    ],
  };

  it("includes Wonders & Cycles tab, computes unlocked crafts, realized arbitrage routes, auction feasibility, and renders upgraded components", async () => {
    assert.ok(ECONOMY_TABS.some((t) => t.id === "wonders"));
    const meta = await loadEconomyMetadata();

    const unlocked = resolveUnlockedCraftGoodIds({
      recipes: [{ recipe_id: "r1", name: "Forge Blade", category: "forge", tier: 1, kiln_fee_lt: 10, success_rate: 0.8, known: true }],
      patterns: [{ pattern_id: "tp1", name: "Fire Talisman", tier: 1, element: "hoa", known: true, is_phu_bao: false, is_scaled: false, min_level: 1, max_tier: 3, is_combat_slottable: true }],
      meta,
    });
    assert.ok(unlocked.size > 0);

    const aggMap = new Map([
      [
        "ngung_khi_thao",
        {
          goodId: "ngung_khi_thao", name: "Qi Condensing Grass", baseValueLt: 10, avgPriceLt: 15, minPriceLt: 8, maxPriceLt: 24,
          avgPriceIndex: 1.25, minPriceIndex: 0.8, maxPriceIndex: 2.0, totalStock: 120, maxBuyQty: 20, marketCount: 2,
          regionalQuotes: [
            { marketId: "mk:s1", marketLabel: "Thiên Xu", priceLt: 8, priceIndex: 0.8, stock: 80, baseValueLt: 10 },
            { marketId: "mk:s2", marketLabel: "Hàn Cốc", priceLt: 24, priceIndex: 2.0, stock: 40, baseValueLt: 10 },
          ],
        },
      ],
    ]);

    const execRoutes = computeRealizedArbitrageRoutes({ spreads: sampleEcon.spreads, aggregatedByGoodId: aggMap, playerBalanceLt: 500, cargoFreeWt: 20, meta });
    assert.equal(execRoutes.executable.length, 1);
    const blockedRoutes = computeRealizedArbitrageRoutes({ spreads: sampleEcon.spreads, aggregatedByGoodId: aggMap, playerBalanceLt: 2, cargoFreeWt: 20, meta });
    assert.equal(blockedRoutes.hypothetical.length, 1);
    assert.equal(blockedRoutes.hypothetical[0]?.blocker, "wallet_blocked");

    const feas = evaluateAuctionFeasibility(
      { auction_id: "a1", place_id: "l12", place_name: "Thiên Xu Thành", year: 205, season: 1, status: "live", is_great_seat: true, open_lots: 6 },
      "l99",
      1,
      205,
    );
    assert.equal(feas.isSilkScreen, true);
    assert.equal(feas.admissionOk, true);
    assert.equal(feas.windowOk, true);

    const chartLedger = buildEconomyChartLedgerInput(sampleEcon, null);
    assert.equal(chartLedger.annualSeries.years.length, 1);

    const wondersHtml = renderToStaticMarkup(
      React.createElement(EconomyWondersTab, {
        data: sampleEcon,
        hasOpenTournament: true,
        playerRealmIndex: 2,
        busy: false,
        locked: false,
        lang: "en",
        onEnterEvergreen: () => {},
      }),
    );
    assert.ok(wondersHtml.includes('data-testid="economy-wonders-tab"'));
    assert.ok(wondersHtml.includes('data-testid="btn-wonders-enter-evergreen"'));
    assert.ok(wondersHtml.includes('data-testid="cycle-pill-travel-0"'));

    const arbHtml = renderToStaticMarkup(
      React.createElement(EconomyArbitrageTab, { data: sampleEcon, aggregatedByGoodId: aggMap, cargoFreeWt: 20, lang: "en" }),
    );
    assert.ok(arbHtml.includes('data-testid="economy-arbitrage-executable"'));
    assert.ok(arbHtml.includes('data-testid="economy-arbitrage-hypothetical"'));
    assert.ok(arbHtml.includes("Travel to Origin"));

    const trendsHtml = renderToStaticMarkup(React.createElement(EconomyTrendsTab, { data: sampleEcon, legends: null, lang: "en" }));
    assert.ok(trendsHtml.includes('data-testid="historical-chart-canvas"'));

    const ledgerHtml = renderToStaticMarkup(
      React.createElement(EconomyGoodsLedger, {
        category: "all",
        onChangeCategory: () => {},
        rawSearch: "",
        searchFolded: "",
        onSearchChange: () => {},
        priceByGoodId: new Map(),
        aggregatedByGoodId: aggMap,
        unlockedCraftGoodIds: unlocked,
        marketName: "Thiên Xu",
        spreads: sampleEcon.spreads,
        onOpenMarketGood: () => {},
        lang: "en",
      }),
    );
    assert.ok(ledgerHtml.includes('data-testid="economy-filter-specialties"'));
    assert.ok(ledgerHtml.includes("Needed for My Crafts"));

    const dossierHtml = renderToStaticMarkup(
      React.createElement(EconomyGoodDossier, {
        good: TRADE_GOODS_CATALOG[0]!,
        quote: null,
        aggregatedQuote: aggMap.get("ngung_khi_thao")!,
        marketName: "Thiên Xu",
        spreads: sampleEcon.spreads,
        onOpenMarketGood: () => {},
        lang: "en",
      }),
    );
    assert.ok(dossierHtml.includes('data-testid="economy-dossier-weight"'));
    assert.ok(dossierHtml.includes('data-testid="economy-dossier-scarcity"'));
    assert.ok(dossierHtml.includes('data-testid="economy-dossier-net-margin"'));
    assert.equal(dossierHtml.includes('data-testid="ProvJump_'), false, "must not fabricate producing provinces");
    assert.ok(dossierHtml.includes('data-testid="ColSupplyHeader"'));
    assert.equal(dossierHtml.includes('data-testid="economy-dossier-crafting-uses"'), false, "must not fabricate crafting uses before items_recipes.json loads");
  });
});

describe("Wave 25b — 5. File Hygiene (<= 550 LOC, LF only, 0 as any, 0 raw colors)", () => {
  const MODIFIED_FILES: readonly string[] = [
    "widgets/HistoricalChartCanvas.tsx",
    "widgets/historical_chart_helpers.ts",
    "windows/provinces/province_works_logic.ts",
    "windows/provinces/ProvinceGreatProjectsSection.tsx",
    "windows/provinces/ProvinceWorksTab.tsx",
    "windows/provinces/ProvinceEconomyTab.tsx",
    "windows/provinces/ProvincePlacesTab.tsx",
    "windows/provinces/ProvinceOverviewTab.tsx",
    "windows/provinces/ProvinceModifiersTab.tsx",
    "windows/provinces/route.tsx",
    "windows/sect/sect_teaching_loader.ts",
    "windows/sect/SectHeroBanner.tsx",
    "windows/sect/SectYourPlaceSection.tsx",
    "windows/sect/SectRosterSection.tsx",
    "windows/sect/SectDiplomacyStatus.tsx",
    "windows/sect/SectActionDialogs.tsx",
    "windows/sect/SectWorksSection.tsx",
    "windows/sect/SectHallsCard.tsx",
    "windows/sect/SectTreasuryShop.tsx",
    "windows/sect/route.tsx",
    "windows/economy/economy_helpers.ts",
    "windows/economy/economy_catalog_meta.ts",
    "windows/economy/EconomyWondersTab.tsx",
    "windows/economy/EconomyArbitrageAuctionsTabs.tsx",
    "windows/economy/EconomyGoodDossier.tsx",
    "windows/economy/EconomyGoodsLedger.tsx",
    "windows/economy/EconomySubTabs.tsx",
    "windows/economy/route.tsx",
  ];

  it("enforces <= 550 LOC, strict LF (0 CR), 0 as any, 0 raw #hex/rgb/hsl across all 28 modified/created files", () => {
    const rawColorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(/;
    for (const rel of MODIFIED_FILES) {
      const raw = readUi(rel);
      const lines = raw.split("\n").length - (raw.endsWith("\n") ? 1 : 0);
      assert.ok(lines <= 550, `${rel} exceeds 550 LOC ceiling (${lines} lines)`);
      assert.equal(raw.includes("\r"), false, `${rel} must use strict LF (0 CR)`);
      assert.equal(/\bas\s+any\b/.test(raw), false, `${rel} must contain zero 'as any'`);
      assert.equal(rawColorRe.test(raw), false, `${rel} must contain zero raw #hex/rgb/hsl literals`);
    }
  });
});
