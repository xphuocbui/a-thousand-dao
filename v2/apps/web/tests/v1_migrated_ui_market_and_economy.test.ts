/**
 * Wave 15 Stage S2c (`U15`) — v1->v2 Frontend UI Contract Test Migration:
 * Market Window, T1 Surplus / Lock Safety, Continental Economy 53 Trade Goods & Cutout Views.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `integration/ui/ui_market_window_test.gd`
 * - `unit/ui/market_surplus_safety_test.gd`
 * - `unit/ui/economy_window_test.gd`
 * - `unit/ui/ui_trade_goods_views_test.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "EntityLink.tsx": "export function EntityLink() { return null; } export function RichMarkupText() { return null; }",
  "ItemCardView.tsx": "export function ItemCardView() { return null; }",
  "PlaceLandPlate.tsx": "export function PlaceLandPlate() { return null; }",
  "FocusComparison.tsx": "export function FocusComparison() { return null; }",
  "IllustratedFrame.tsx": "export function IllustratedFrame() { return null; }",
  "TextPanel.tsx": "export function TextPanel() { return null; }",
  "BuildPreflightStrip.tsx": "export function BuildPreflightStrip() { return null; }",
  "PlaceholderArt.tsx": "export function PlaceholderArt() { return null; }",
  "VirtualList.tsx": "export function VirtualList() { return null; }",
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {}",
};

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
    if (url.endsWith(".tsx")) {
      const base = path.basename(fileURLToPath(url));
      const stub = TSX_STUBS[base];
      if (stub !== undefined) {
        return { format: "module", source: stub, shortCircuit: true };
      }
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");
const ASSETS_DIR = path.join(REPO_ROOT, "assets");

const {
  GOOD_TO_MARKET_CLASS,
  MARKET_CARRY_CAP_WT,
  PAWN_APPRAISAL_RATE,
  PHU_BAO_COLLECTOR_RATE,
  SPIRIT_ORE_FIXED_SELL_LT,
  buildMarketListings,
  computeArbitrageSummary,
  computeBulkSellUnitQuote,
  computeCargoCapacity,
  computeCarryWeight,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  computeSellUnitMultiplier,
  evaluateMarketDetailBuy,
  extractMarketSectId,
  formatMarketItemKind,
  formatMarketTitle,
  formatPriceDelta,
  inferGoodCategory,
  isEligibleFenceItem,
  isItemMarketLocked,
  isMarketShadowDeskActive,
  isPhuBaoItem,
  isPhuBaoSpent,
  isShowcaseLotBuyableHere,
  isTier2PawnableItem,
  normalizeMarketNumber,
  resolveGoodIconUrl,
  resolveItemIconUrl,
  resolveMarketClassId,
} = await import("../src/ui/windows/market/market_helpers.js");

const {
  ECONOMY_BANNER_URL,
  ECONOMY_ICON_URL,
  ECONOMY_LT_URL,
  ECONOMY_TABS,
  ECONOMY_TRADE_ICON,
  TRADE_GOODS_CATALOG,
} = await import("../src/ui/windows/economy/economy_helpers.js");

const { resolveItemIcon } = await import("../src/ui/components/asset_resolvers.js");
const { fold } = await import("../src/l10n/text_norm.js");

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "it_1",
    name: "Tinh Thiết",
    kind: "material",
    template_id: "tinh_thiet",
    element: null,
    grade: 1,
    rarity: 1,
    qty: 1,
    value_lt: 100,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: [],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    lost: false,
    planted: false,
    is_bt: false,
    tier: 1,
    ...overrides,
  };
}

function assetDiskPath(url: string): string {
  return path.join(REPO_ROOT, url.replace(/^\//, ""));
}

describe("U15 — Market helpers, pricing, cargo & lock safety contracts", () => {
  it("computes Formula G sell multipliers, fixed 7 LT spirit ore buyback, and live price index quotes", () => {
    // Raw goods = 0.90 spread * place margin; finished items = 0.60 spread * place margin.
    assert.ok(Math.abs(computeSellUnitMultiplier("herb", "city") - 0.9) < 1e-9);
    assert.ok(Math.abs(computeSellUnitMultiplier("material", "town") - 0.9 * 0.95) < 1e-9);
    assert.ok(Math.abs(computeSellUnitMultiplier("herb", "village") - 0.9 * 0.9) < 1e-9);
    assert.ok(Math.abs(computeSellUnitMultiplier("artifact", "great_seat") - 0.6) < 1e-9);
    assert.ok(Math.abs(computeSellUnitMultiplier("pill", "village") - 0.6 * 0.9) < 1e-9);
    assert.ok(Math.abs(computeSellUnitMultiplier("talisman", null) - 0.6 * 0.95) < 1e-9);

    // Fixed 7 LT buyback for linh_thach_khoang regardless of regional index/margin.
    const ore = makeItem({ template_id: "linh_thach_khoang", kind: "material", value_lt: 25 });
    assert.equal(computeBulkSellUnitQuote(ore, 0.9, 1.5), SPIRIT_ORE_FIXED_SELL_LT);
    assert.equal(computeBulkSellUnitQuote(ore, 0.81, 0.5), SPIRIT_ORE_FIXED_SELL_LT);

    // Non-ore commodities honor appraised_lt (when > 0) * sellMult * livePriceIndex.
    const herb = makeItem({ template_id: "ngung_khi_thao", kind: "herb", value_lt: 100, appraised_lt: 120 });
    assert.ok(Math.abs(computeBulkSellUnitQuote(herb, 0.9, 1.25) - 135) < 1e-9);
    const herbNoApp = makeItem({ template_id: "ngung_khi_thao", kind: "herb", value_lt: 100, appraised_lt: null });
    assert.ok(Math.abs(computeBulkSellUnitQuote(herbNoApp, 0.9, 1.2) - 108) < 1e-9);
  });

  it("enforces market lock safety for armed/reserved combat belt pills, consigned rows, bound, equipped, and natal items", () => {
    const armedBeltPill = makeItem({
      id: "pill_hoi_xuan",
      kind: "pill",
      template_id: "hoi_xuan_dan",
      reserved: true,
    });
    const equippedBlade = makeItem({ id: "eq_1", kind: "artifact", equipped: true, is_non_fungible: true });
    const natalBlade = makeItem({ id: "nat_1", kind: "artifact", is_natal: true, is_non_fungible: true });
    const consignedItem = makeItem({ id: "con_1", kind: "artifact", consigned: true, is_non_fungible: true });
    const boundItem = makeItem({ id: "bnd_1", kind: "material", bound: true });
    const freeSurplus = makeItem({ id: "free_1", kind: "artifact", is_non_fungible: false });

    assert.equal(isItemMarketLocked(armedBeltPill), true);
    assert.equal(isItemMarketLocked(equippedBlade), true);
    assert.equal(isItemMarketLocked(natalBlade), true);
    assert.equal(isItemMarketLocked(consignedItem), true);
    assert.equal(isItemMarketLocked(boundItem), true);
    assert.equal(isItemMarketLocked(freeSurplus), false);

    // Locked items are never eligible to fence even if fence_eligible is stamped true.
    assert.equal(isEligibleFenceItem({ ...armedBeltPill, fence_eligible: true }), false);
    assert.equal(isEligibleFenceItem({ ...consignedItem, fence_eligible: true }), false);
    assert.equal(isEligibleFenceItem({ ...freeSurplus, fence_eligible: true }), true);

    // Locked Tier-2 artifacts remain classified as Tier-2 pawnable (rendered disabled in Pawn UI).
    assert.equal(isTier2PawnableItem(equippedBlade), true);
    assert.equal(isTier2PawnableItem(natalBlade), true);
    assert.equal(isTier2PawnableItem(freeSurplus), false);

    // Phù Bảo collector quotes floor(appraised_lt * 0.60); spent Phù Bảo yields 0.
    const validPb = makeItem({
      kind: "talisman",
      is_phu_bao: true,
      value_lt: 900,
      charges: 2,
      max_charges: 3,
      appraised_lt: null,
    });
    assert.equal(isPhuBaoItem(validPb), true);
    assert.equal(isPhuBaoSpent(validPb), false);
    assert.equal(computePhuBaoCollectorQuote(validPb), Math.floor(900 * (2 / 3) * PHU_BAO_COLLECTOR_RATE));

    const zeroChargePb = makeItem({ kind: "talisman", is_phu_bao: true, charges: 0, max_charges: 3, value_lt: 900 });
    assert.equal(isPhuBaoSpent(zeroChargePb), true);
    assert.equal(computePhuBaoCollectorQuote(zeroChargePb), 0);
    assert.equal(computeMarketFloorQuote(201, PAWN_APPRAISAL_RATE), 110);
  });

  it("computes carry weight (storage & planted = 0 wt) and rarity-tiered cargo capacity", () => {
    const items = [
      makeItem({ id: "bag", kind: "storage", rarity: 3, qty: 1 }),
      makeItem({ id: "planted_herb", kind: "herb", planted: true, qty: 10 }),
      makeItem({ id: "ore", kind: "material", qty: 4 }),
      makeItem({ id: "herb", kind: "herb", qty: 2.2 }),
    ];
    assert.equal(computeCarryWeight(items), 4 + 3);
    assert.equal(computeCargoCapacity(items), 1000);
    assert.equal(computeCargoCapacity([makeItem({ kind: "herb", qty: 5 })]), MARKET_CARRY_CAP_WT);
    assert.equal(computeCargoCapacity([makeItem({ kind: "storage", rarity: 6 })]), 15_000);
  });

  it("evaluates MarketDetailPane purchasability, stock clamping, deficit, and showcase host colocation", () => {
    // Bulk with authoritative maxBuyQty caps qty cleanly and computes exact deficit.
    const bulkOk = evaluateMarketDetailBuy(
      { source: "bulk", stock: 2500, priceLt: 18.2, maxBuyQty: 12 },
      500,
      20,
    );
    assert.equal(bulkOk.outOfStock, false);
    assert.equal(bulkOk.maxStock, 12);
    assert.equal(bulkOk.effectiveQty, 12);
    assert.equal(bulkOk.unitCost, 19);
    assert.equal(bulkOk.roundedTotal, 228);
    assert.equal(bulkOk.canAfford, true);
    assert.equal(bulkOk.deficit, 0);

    const bulkShort = evaluateMarketDetailBuy(
      { source: "bulk", stock: 2500, priceLt: 100, maxBuyQty: 5 },
      150,
      2,
    );
    assert.equal(bulkShort.canAfford, false);
    assert.equal(bulkShort.deficit, 50);

    const bulkEmpty = evaluateMarketDetailBuy(
      { source: "bulk", stock: 500, priceLt: 100, maxBuyQty: 0 },
      1000,
      1,
    );
    assert.equal(bulkEmpty.outOfStock, true);
    assert.equal(bulkEmpty.canAfford, false);

    // Showcase lot forces qty = 1 and requires matching host place_id when present.
    const showcaseEval = evaluateMarketDetailBuy(
      { source: "showcase", stock: 1, priceLt: 450 },
      450,
      9,
    );
    assert.equal(showcaseEval.effectiveQty, 1);
    assert.equal(showcaseEval.roundedTotal, 450);
    assert.equal(showcaseEval.canAfford, true);

    assert.equal(isShowcaseLotBuyableHere({ place_id: "l42" }, "l42", true), true);
    assert.equal(isShowcaseLotBuyableHere({ place_id: "l42" }, "l99", true), false);
    assert.equal(isShowcaseLotBuyableHere({ place_id: "l42" }, "l42", false), false);
    assert.equal(isShowcaseLotBuyableHere({ place_id: null }, "l99", true), true);
  });

  it("computes real cross-market arbitrage routes (ready vs liquidity-blocked) and price deltas", () => {
    const spreads = [
      { market_id: "mk:s1", region_id: "r1", label: "Thiên Xu", price_index: 0.90, pool_balance_lt: 1200 },
      { market_id: "mk:s2", region_id: "r2", label: "Tùng Đào", price_index: 1.05, pool_balance_lt: 800 },
      { market_id: "mk:s3", region_id: "r3", label: "Hàn Cốc", price_index: 1.25, pool_balance_lt: 120 },
      { market_id: "mk:s4", region_id: "r4", label: "Lạc Hà", price_index: 0.93, pool_balance_lt: 900 },
    ];
    // Pairs with |diff| >= 0.08:
    // (s1,s2)=0.15 ready; (s1,s3)=0.35 blocked; (s2,s3)=0.20 blocked; (s2,s4)=0.12 ready; (s3,s4)=0.32 blocked.
    const summary = computeArbitrageSummary(spreads);
    assert.deepEqual(summary, { readyRoutes: 2, blockedRoutes: 3 });

    // Price delta formatting & -0 / NaN normalization.
    assert.equal(formatPriceDelta(1.002).label, "● 0%");
    assert.equal(formatPriceDelta(1.25).label, "▲ +25%");
    assert.equal(formatPriceDelta(0.82).label, "▼ -18%");
    assert.equal(Object.is(normalizeMarketNumber(-0), 0), true);
    assert.equal(normalizeMarketNumber(Number.NaN), 0);
    assert.equal(normalizeMarketNumber(-0.0001, 2), 0);

    // Market title & sect ID formatting never leak raw mk:s1 ids.
    assert.equal(extractMarketSectId("mk:s3"), "s3");
    assert.equal(extractMarketSectId("l12"), null);
    assert.equal(formatMarketTitle("mk:s1", "mk:s1", "Thiên Xu Tông", "en"), "Thiên Xu Tông · Market");
    assert.equal(formatMarketTitle("", "mk:s2", null, "vi"), "Phường Thị Tông 2");
    assert.equal(formatMarketTitle("Lạc Hà Tiên Thành", "mk:s3", null, "en"), "Lạc Hà Tiên Thành");
    assert.equal(formatMarketItemKind("cong_phap", "vi"), "Công pháp");
    assert.equal(formatMarketItemKind("diagram", "en"), "Formation");

    // Shadow desk gate requires both has_shadow_desk and positive fence_mult.
    assert.equal(isMarketShadowDeskActive(null), false);
    assert.equal(isMarketShadowDeskActive({ has_shadow_desk: true, shadow_fence_mult: 0 }), false);
    assert.equal(isMarketShadowDeskActive({ has_shadow_desk: true, shadow_fence_mult: 0.72 }), true);
  });

  it("builds 200+ unified market listings cleanly within fast latency budget", () => {
    const prices = Array.from({ length: 120 }, (_, i) => ({
      good_id: i % 2 === 0 ? "tinh_thiet" : "ngung_khi_thao",
      name: i % 2 === 0 ? `Tinh Thiết #${i}` : `Ngưng Khí Thảo #${i}`,
      price_lt: 20 + i,
      price_index: 0.85 + (i % 5) * 0.1,
      stock: 500 + i * 10,
      max_buy_qty: 20,
      base_value_lt: 20 + i,
    }));
    const lots = Array.from({ length: 80 }, (_, i) => ({
      item_id: `lot_${i}`,
      name: i % 2 === 0 ? `Kiếm Phổ #${i}` : `Huyền Thiết Kiếm #${i}`,
      kind: i % 2 === 0 ? "cong_phap" : "artifact",
      grade: (i % 3) + 1,
      price_lt: 300 + i * 25,
      place_id: "l10",
      place_name: "Lạc Hà Thành",
    }));

    const t0 = performance.now();
    const listings = buildMarketListings(prices, lots, "vi");
    const elapsedMs = performance.now() - t0;

    assert.equal(listings.length, 200);
    assert.ok(elapsedMs < 150, `200 listings should build well under 150ms (got ${elapsedMs.toFixed(2)}ms)`);
    assert.equal(listings[0]?.section, "arts");
    assert.equal(listings[1]?.section, "gear");
    assert.equal(listings[80]?.section, "bulk");
    assert.equal(listings[80]?.iconUrl, "/assets/icons/trade_goods/tinh_thiet.png");
    assert.equal(listings[81]?.iconUrl, "/assets/icons/trade_goods/ngung_khi_thao.png");
  });
});

describe("U15 — Continental Economy 52 trade goods catalog & cutout icon integrity", () => {
  it("aligns all 52 trade goods 1:1 with items_herbs.json (28) + items_materials.json (24, excluding money-only linh_thach_khoang), GOOD_TO_MARKET_CLASS, and disk cutouts", () => {
    const herbsJson = JSON.parse(
      fs.readFileSync(path.join(ASSETS_DIR, "data/items_herbs.json"), "utf8"),
    ) as { readonly herbs: readonly { readonly id: string }[] };
    const matsJson = JSON.parse(
      fs.readFileSync(path.join(ASSETS_DIR, "data/items_materials.json"), "utf8"),
    ) as { readonly materials: readonly { readonly id: string }[] };

    assert.equal(herbsJson.herbs.length, 28, "items_herbs.json must define 28 herbs");
    assert.equal(matsJson.materials.length, 25, "items_materials.json must define 25 materials");
    assert.equal(TRADE_GOODS_CATALOG.length, 52, "TRADE_GOODS_CATALOG must contain all 52 non-currency goods");

    const catalogIds = new Set(TRADE_GOODS_CATALOG.map((g) => g.id));
    assert.equal(catalogIds.size, 52, "TRADE_GOODS_CATALOG IDs must be unique");
    assert.ok(!catalogIds.has("linh_thach_khoang"), "linh_thach_khoang is money-only and must not appear in TRADE_GOODS_CATALOG");
    assert.equal(GOOD_TO_MARKET_CLASS["linh_thach_khoang"], undefined, "linh_thach_khoang must not appear in GOOD_TO_MARKET_CLASS");

    const dataIds = new Set([
      ...herbsJson.herbs.map((h) => h.id),
      ...matsJson.materials.map((m) => m.id).filter((id) => id !== "linh_thach_khoang"),
    ]);
    assert.deepEqual(catalogIds, dataIds, "TRADE_GOODS_CATALOG must match authored herb+material IDs 1:1 (excluding linh_thach_khoang)");

    const validClassRe = /^(?:herb[1-3]|ore[1-2]|beast[1-2]|special[1-2])$/;
    for (const good of TRADE_GOODS_CATALOG) {
      assert.ok(good.en.trim().length > 0 && good.vi.trim().length > 0 && good.zh.trim().length > 0, `good ${good.id} localized in EN/VI/ZH`);
      const cls = GOOD_TO_MARKET_CLASS[good.id];
      assert.ok(cls !== undefined && validClassRe.test(cls), `GOOD_TO_MARKET_CLASS[${good.id}] valid (got ${String(cls)})`);
      assert.equal(resolveMarketClassId(good.id), cls);
      assert.equal(inferGoodCategory(good.id), good.category, `inferGoodCategory(${good.id}) matches catalog category`);

      const iconUrl = resolveGoodIconUrl(good.id);
      assert.equal(iconUrl, `/assets/icons/trade_goods/${good.id}.png`);
      assert.ok(fs.existsSync(assetDiskPath(iconUrl)), `cutout icon exists on disk: ${iconUrl}`);
    }
    // Lock ore-before-hoa classification for khoang/hoang ores and botanical herbs with kim/thiet/hoa tokens.
    assert.equal(inferGoodCategory("linh_thach_khoang"), "ore");
    assert.equal(resolveMarketClassId("linh_thach_khoang"), "", "linh_thach_khoang must not map to a priced market class");
    assert.equal(
      resolveGoodIconUrl("linh_thach_khoang"),
      "/assets/icons/trade_goods/linh_thach_khoang.png",
      "linh_thach_khoang retains its painted cutout icon for legacy inventory display",
    );
    assert.equal(inferGoodCategory("huyen_hoang_thach"), "ore");
    assert.equal(inferGoodCategory("cuu_u_hoang_thach"), "ore");
    assert.equal(inferGoodCategory("bach_kim_hoa"), "herb");
    assert.equal(inferGoodCategory("thiet_tuyen_thao"), "herb");
    assert.equal(inferGoodCategory("kim_tuy_qua"), "herb");

    // Class fallback icons & Economy banner/header icons exist on disk.
    for (const clsUrl of [
      "/assets/icons/trade_goods/class_herb1.png",
      "/assets/icons/trade_goods/class_ore1.png",
      "/assets/icons/trade_goods/class_beast1.png",
      "/assets/icons/trade_goods/class_special1.png",
      ECONOMY_BANNER_URL,
      ECONOMY_ICON_URL,
      ECONOMY_LT_URL,
      ECONOMY_TRADE_ICON,
    ]) {
      assert.ok(fs.existsSync(assetDiskPath(clsUrl)), `verified economy/trade_good asset on disk: ${clsUrl}`);
    }
  });

  it("routes raw goods to transparent cutout icons while keeping artifacts/pills/manuals/talismans on item icons", () => {
    // Raw goods route to /assets/icons/trade_goods/*.png via resolveGoodIconUrl and resolveItemIcon.
    assert.equal(resolveGoodIconUrl("ngung_khi_thao"), "/assets/icons/trade_goods/ngung_khi_thao.png");
    assert.equal(resolveGoodIconUrl("tinh_thiet"), "/assets/icons/trade_goods/tinh_thiet.png");
    assert.equal(resolveGoodIconUrl("ore99"), "/assets/icons/trade_goods/class_ore1.png");
    assert.equal(resolveGoodIconUrl("beast99"), "/assets/icons/trade_goods/class_beast1.png");

    // Non-raw items stay under /assets/icons/items/ (never hijacked by trade_goods cutouts).
    assert.ok(resolveItemIconUrl("artifact", "Huyền Thiết Kiếm").startsWith("/assets/icons/items/"));
    assert.ok(resolveItemIconUrl("pill", "Trúc Cơ Đan").startsWith("/assets/icons/items/"));
    assert.ok(resolveItemIconUrl("cong_phap", "Kiếm Quyết").startsWith("/assets/icons/items/"));
    assert.ok(resolveItemIconUrl("talisman", "Phá Cảnh Phù").startsWith("/assets/icons/items/"));
    assert.ok(resolveItemIcon("pill_hoi_xuan_dan", "pill").startsWith("/assets/icons/items/"));
    assert.ok(resolveItemIcon("diagram_manual", "diagram").startsWith("/assets/icons/items/"));
  });

  it("supports diacritic-folded Vietnamese search across TRADE_GOODS_CATALOG and 7-tab Economy routing", () => {
    const search = (q: string) => {
      const f = fold(q);
      return TRADE_GOODS_CATALOG.filter((g) =>
        fold(`${g.en} ${g.vi} ${g.zh} ${g.id.replace(/_/g, " ")}`).includes(f),
      ).map((g) => g.id);
    };
    assert.deepEqual(search("huyen hoang thach"), ["huyen_hoang_thach"]);
    assert.deepEqual(search("xich dong"), ["xich_dong"]);
    assert.deepEqual(search("ngung khi thao"), ["ngung_khi_thao"]);
    assert.ok(search("hoa").includes("thien_hoa_tinh"));

    assert.deepEqual(
      ECONOMY_TABS.map((t) => t.id),
      ["overview", "goods", "sects", "markets", "arbitrage", "auctions", "wonders", "trends"],
    );
  });

  it("verifies Market & Economy route wiring: 4+1 tabs, read-only remote banner, World Economy deep-link, zero raw #hex", () => {
    const marketRoute = fs.readFileSync(path.join(WIN_DIR, "market/route.tsx"), "utf8");
    const marketSell =
      fs.readFileSync(path.join(WIN_DIR, "market/MarketSellTab.tsx"), "utf8") +
      "\n" +
      fs.readFileSync(path.join(WIN_DIR, "market/MarketSellDetailPane.tsx"), "utf8");
    const marketDetail = fs.readFileSync(path.join(WIN_DIR, "market/MarketDetailPane.tsx"), "utf8");
    const ecoRoute = fs.readFileSync(path.join(WIN_DIR, "economy/route.tsx"), "utf8");
    const ecoTabs = fs.readFileSync(path.join(WIN_DIR, "economy/EconomySubTabs.tsx"), "utf8");

    assert.ok(marketRoute.includes('data-testid="market-remote-readonly"'));
    assert.ok(marketRoute.includes('data-testid="market-inv-page-warning"'));
    assert.ok(marketRoute.includes("isMarketShadowDeskActive(data)"));
    assert.ok(marketSell.includes('data-testid="market-sell-lock-note"'));
    assert.ok(marketSell.includes("disabled={busy || activeLocked || sellLiquidityBlocked}"));
    assert.ok(marketDetail.includes('navigateToWindow("economy")'));
    assert.ok(marketDetail.includes('data-testid="market-showcase-remote-host"'));
    assert.ok(ecoTabs.includes('navigateToWindow("market", localMarketId ?? "", id)'));
    assert.ok(ecoTabs.includes('navigateToWindow("sect", st.sect_id)'));
    assert.ok(ecoRoute.includes('data-testid="economy-ledger-status"'));

    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    for (const rel of [
      "market/market_helpers.ts",
      "market/market_logic.ts",
      "market/MarketSellTab.tsx",
      "market/MarketDetailPane.tsx",
      "economy/economy_helpers.ts",
      "economy/EconomySubTabs.tsx",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      assert.equal(rawHexRe.test(src), false, `${rel} must contain zero raw #hex literals`);
    }
  });
});
