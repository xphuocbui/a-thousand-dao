/**
 * Wave 18 Sub-Lane `8C-win-world` test suite covering ALL 4 P2 RCs:
 *   - `RC18-8C-01`: Sect 2-col panoramic grid (`minmax(400px, 1fr)`) & Rankings drops `"Season T-1"`
 *   - `RC18-8C-02`: Auction opaque ID icon routing (`IC-W18-M4-INT-02`), Market planted herb exclusion
 *                   & unit/payout rounding alignment (`IC-W18-M3-02`), Unicode-safe market title-casing
 *   - `RC18-8C-03`: TieCard visible non-colocated badge, Economy disabled tournament contrast,
 *                   and Barter `"Spirit-Stone Top-Up"` copy (if `barter_partner_panel.tsx` updated)
 *   - `RC18-8C-04`: Provinces Great Project `"Refine"` (`action: "refine"`) control (`IC-W18-M3-04`)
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

const TSX_STUBS: Readonly<Record<string, string>> = {
  "EntityLink.tsx": "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "ItemCardView.tsx": "export function ItemCardView() { return null; }",
  "PlaceLandPlate.tsx": "export function PlaceLandPlate() { return null; }",
  "FocusComparison.tsx": "export function FocusComparison() { return null; }",
  "IllustratedFrame.tsx": "export function IllustratedFrame({ children }) { return children ?? null; }",
  "TextPanel.tsx": "export function TextPanel() { return null; }",
  "BuildPreflightStrip.tsx": "export function BuildPreflightStrip() { return null; }",
  "PlaceholderArt.tsx": "export function PlaceholderArt() { return null; }",
  "VirtualList.tsx": "export function VirtualList() { return null; }",
  "UncontrolledTextInput.tsx": "export function UncontrolledTextInput() { return null; }",
  "BreakdownTable.tsx": "export function BreakdownTable() { return null; }",
  "LineageTreeCanvas.tsx": "export function LineageTreeCanvas() { return null; }",
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {} export function useActiveWindowTooltipRootKey() { return null; }",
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
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) {
        return nextResolve(pathToFileURL(tsxCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const base = path.basename(filePath);
      const stub = TSX_STUBS[base];
      if (stub !== undefined) {
        return { format: "module", source: stub, shortCircuit: true };
      }
      const raw = fs.readFileSync(filePath, "utf8");
      const transpiled = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: transpiled.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const { SectGreatList } = await import("../src/ui/windows/sect/SectGreatList.js");
const { resolveAuctionLotIcon } = await import("../src/ui/windows/auction/auction_helpers.js");
const { MarketSellTab } = await import("../src/ui/windows/market/MarketSellTab.js");
const { formatMarketTitle } = await import("../src/ui/windows/market/market_helpers.js");
const { TieCard } = await import("../src/ui/windows/relationships/TieCard.js");
const {
  GREAT_PROJECT_MAX_STAGES,
  ProvinceProjectsTab,
  maxStagesForKind,
} = await import("../src/ui/windows/provinces/ProvinceWorksTab.js");

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "it_1",
    name: "Test Herb",
    kind: "herb",
    template_id: "ngung_khi_thao",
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
    tier: 1,
    planted: false,
    ...overrides,
  };
}

describe("Wave 18 Sub-Lane 8C-win-world — All 4 RCs (RC18-8C-01..04)", () => {
  it("RC18-8C-01: SectGreatList renders 2-column panoramic minmax(400px, 1fr) grid and Rankings drops Season T-1 copy", () => {
    const greatHtml = renderToStaticMarkup(
      React.createElement(SectGreatList, {
        activeSectId: "s1",
        activeMemberCount: 864,
        liveSects: {},
        playerLocationId: "l51",
        busy: false,
        onInspectSect: () => {},
        onTravelToSeat: () => {},
        lang: "en",
      }),
    );
    assert.ok(greatHtml.includes('data-testid="great-sects-grid"'));
    assert.ok(greatHtml.includes("repeat(auto-fit, minmax(400px, 1fr))"));
    assert.equal(greatHtml.includes("minmax(250px, 1fr)"), false);

    const rankingsSrc = fs.readFileSync(path.join(WIN_DIR, "rankings/route.tsx"), "utf8");
    assert.equal(rankingsSrc.includes("Season T-1"), false);
    assert.ok(rankingsSrc.includes("Heavenly Rankings · Realm Combat Ratings"));
  });

  it("RC18-8C-02: Auction routes opaque /^i\\d+$/i lot IDs to lot.name, MarketSellTab filters planted herbs & aligns qty=1 rounding, and formatMarketTitle uses Unicode title-case", () => {
    // Template IDs still pass through verbatim.
    assert.equal(
      resolveAuctionLotIcon({ item_id: "pill_truc_co_dan", name: "Trúc Cơ Đan", category: "pill" }),
      "/assets/icons/items/pill_truc_co_dan.png",
    );
    // Opaque entity IDs route through lot.name (e.g. robe/bell/ring).
    assert.equal(
      resolveAuctionLotIcon({ item_id: "i4919", name: "Huyền Thủy Đạo Bào", category: "artifact" }),
      "/assets/icons/items/artifact_dao_bao.png",
    );
    assert.equal(
      resolveAuctionLotIcon({ item_id: "i4920", name: "Kim Chung Chuông", category: "artifact" }),
      "/assets/icons/items/artifact_chuong.png",
    );
    // Storage ring lot resolves via lot.name (`gioi`/`storage` matcher lands via 8A `asset_resolvers.ts`).
    const ringSrc = fs.readFileSync(path.join(WIN_DIR, "auction/auction_helpers.ts"), "utf8");
    assert.ok(ringSrc.includes("/^i\\d+$/i"));
    const ringIcon = resolveAuctionLotIcon({
      item_id: "i4918",
      name: "Linh Không Giới",
      category: "storage",
    });
    assert.ok(ringIcon.startsWith("/assets/icons/items/"));

    // MarketSellTab excludes planted: true herbs defensively and floors unitValue consistently for qty === 1.
    const sellHtml = renderToStaticMarkup(
      React.createElement(MarketSellTab, {
        items: [
          makeItem({ id: "h_planted", name: "Planted Herb", planted: true, value_lt: 50 }),
          makeItem({ id: "h_ready", name: "Harvested Herb", planted: false, value_lt: 19.7, qty: 1 }),
        ],
        prices: [{ good_id: "ngung_khi_thao", name: "Ngưng Khí Thảo", price_lt: 19.7, base_value_lt: 19.7, price_index: 1.0, stock: 10, max_buy_qty: 10 }],
        placeKind: "city",
        foldedSearch: "",
        catFilter: "all",
        sortMode: "default",
        busy: false,
        lang: "en",
        onSell: () => {},
      }),
    );
    assert.equal(sellHtml.includes("market-sell-row-h_planted"), false);
    assert.ok(sellHtml.includes("market-sell-row-h_ready"));
    // 19.7 * 0.9 = 17.73 -> floored to 17 LT in row, Unit quote, and Est. payout!
    const unitQuoteMatch = /Unit quote[^<]*:\s*([^<]+)/.exec(sellHtml);
    const estPayoutMatch = /Est\. payout[^<]*:\s*([^<]+)/.exec(sellHtml);
    assert.ok(unitQuoteMatch && estPayoutMatch);
    assert.equal(unitQuoteMatch[1]?.trim(), estPayoutMatch[1]?.trim());

    // Unicode-safe title-casing does not split after Vietnamese diacritics.
    assert.equal(formatMarketTitle("", "mk:tân_thiên_môn", null, "vi"), "Tân Thiên Môn");
    assert.equal(formatMarketTitle("", "mk:đông_hải", null, "vi"), "Đông Hải");
  });

  it("RC18-8C-03: TieCard displays visible non-colocated badge, Economy disabled tournament button uses high-contrast styling, and Barter clarifies Top-Up copy", () => {
    const remoteHtml = renderToStaticMarkup(
      React.createElement(TieCard, {
        tie: {
          tie_id: "t_remote",
          target_id: "p2",
          target_name: "Li Wei",
          target_realm_index: 1,
          category: "soft",
          pinned: false,
          label: "friend",
          affinity: 40,
          feud_score: 0,
          debt_lt: 0,
          debt_strength: 0,
          alive: true,
          co_residing: false,
          colocated: false,
          is_disciple: false,
        },
        playerId: "p1",
        isSelfSubject: true,
        lang: "en",
        busy: false,
        onVerb: () => {},
        onCommand: () => {},
      }),
    );
    assert.ok(remoteHtml.includes('data-testid="tie-remote-t_remote"'));
    assert.ok(remoteHtml.includes("Away (different location)"));

    const localHtml = renderToStaticMarkup(
      React.createElement(TieCard, {
        tie: {
          tie_id: "t_local",
          target_id: "p3",
          target_name: "Zhang Min",
          target_realm_index: 1,
          category: "soft",
          pinned: false,
          label: "friend",
          affinity: 40,
          feud_score: 0,
          debt_lt: 0,
          debt_strength: 0,
          alive: true,
          co_residing: false,
          colocated: true,
          is_disciple: false,
        },
        playerId: "p1",
        isSelfSubject: true,
        lang: "en",
        busy: false,
        onVerb: () => {},
        onCommand: () => {},
      }),
    );
    assert.equal(localHtml.includes('data-testid="tie-remote-t_local"'), false);

    const ecoSrc = fs.readFileSync(path.join(WIN_DIR, "economy/route.tsx"), "utf8");
    assert.ok(ecoSrc.includes("{hasOpenTournament && ("));
    assert.ok(ecoSrc.includes('className="ttd-btn-gold"'));
    assert.ok(ecoSrc.includes('data-testid="btn-economy-enter-evergreen"'));

    const barterPanelSrc = fs.readFileSync(path.join(WIN_DIR, "barter/barter_partner_panel.tsx"), "utf8");
    assert.ok(barterPanelSrc.includes("Spirit-Stone Top-Up:"));
    assert.equal(barterPanelSrc.includes("Spirit-Stone Boot:"), false);
  });

  it("RC18-8C-04: ProvinceProjectsTab exposes Refine strictly on idle intact max-stage monuments and forwards action='refine'", () => {
    assert.deepEqual(GREAT_PROJECT_MAX_STAGES, {
      tinh_that: 2,
      dan_lo: 3,
      linh_dien: 3,
      linh_mach_cu: 3,
      tang_kinh_cac: 3,
      hai_de: 4,
      ho_thanh_dai_tran: 4,
      thien_the: 4,
      thuong_hoi_quan: 4,
      tu_linh_dai_tran: 5,
    });
    assert.equal(maxStagesForKind("linh_dien"), 3);
    assert.equal(maxStagesForKind("tu_linh_dai_tran"), 5);
    assert.equal(maxStagesForKind("unknown_kind"), Number.POSITIVE_INFINITY);

    const html = renderToStaticMarkup(
      React.createElement(ProvinceProjectsTab, {
        province: {
          province_id: "v1",
          name: "Thanh Châu",
          region_id: "r1",
          region_name: "Đông Vực",
          owner_sect_id: "s1",
          owner_sect_name: "Thủy Vi",
          population: 1000,
          tax_base: 10,
          infra: 1,
          seat_place_id: "l1110",
          seat_tile: [10, 10],
          places: [],
          buildings: [],
          buildable_kinds: [],
          slots_used: 0,
          slots_cap: 4,
          great_projects: [
            {
              id: "gp_idle_max",
              name: "Azure-Luan Terraces",
              kind: "linh_dien",
              stage: 3,
              standing_state: "intact",
              needs_repair: false,
              pool_lt: 0,
              target_cost_lt: 0,
              place_id: "l1110",
              owner_player_id: null,
              founder_sect_id: "s1",
              public_access: true,
            },
            {
              id: "gp_incomplete",
              name: "Jade Vessel Array",
              kind: "tu_linh_dai_tran",
              stage: 4,
              standing_state: "intact",
              needs_repair: false,
              pool_lt: 0,
              target_cost_lt: 0,
              place_id: "l214",
              owner_player_id: null,
              founder_sect_id: "s1",
              public_access: true,
            },
            {
              id: "gp_active_order",
              name: "Busy Pavilion",
              kind: "tang_kinh_cac",
              stage: 3,
              standing_state: "intact",
              needs_repair: false,
              pool_lt: 500,
              target_cost_lt: 5000,
              place_id: "l21",
              owner_player_id: null,
              founder_sect_id: "s1",
              public_access: true,
            },
          ],
          breakdowns: [],
        },
        playerId: "p1",
        playerLocationId: "l1110",
        playerSectId: "s1",
        lang: "en",
        busy: false,
        onProjectAction: () => {},
        onToggleAccess: () => {},
      }),
    );
    assert.ok(html.includes('data-testid="btn-gp-refine-gp_idle_max"'));
    assert.equal(html.includes('data-testid="btn-gp-refine-gp_incomplete"'), false);
    assert.equal(html.includes('data-testid="btn-gp-refine-gp_active_order"'), false);

    const routeSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/route.tsx"), "utf8");
    assert.ok(routeSrc.includes('action === "refine" ? 0 : amountLt'));
  });
});
