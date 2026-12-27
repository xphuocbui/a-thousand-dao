/**
 * Wave 20 Stage S1 (`vc-10-sect-market`) parity suite covering `V11` (Sect) + `V12` (Market & Barter).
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
  "ItemCardView.tsx": "export function ItemCardView({ item }) { return item ? 'ITEM_CARD_VIEW:' + item.name : null; }",
  "UncontrolledTextInput.tsx": "export function UncontrolledTextInput({ id, placeholder }) { return id + ':' + (placeholder ?? ''); }",
  "VirtualList.tsx": "export function VirtualList() { return null; }",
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const { GREAT_SECTS_CATALOG } = await import("../src/ui/windows/sect/sect_helpers.js");
const { sortGreatSectsCanonical } = await import("../src/ui/windows/sect/use_sect_catalog.js");
const { SectRogueView } = await import("../src/ui/windows/sect/SectRogueView.js");
const {
  MARKET_CATEGORY_ORDER,
  buildMarketListings,
  marketIconSocketStyle,
} = await import("../src/ui/windows/market/market_helpers.js");
const { MarketListPane } = await import("../src/ui/windows/market/MarketListPane.js");
const { MarketDetailPane } = await import("../src/ui/windows/market/MarketDetailPane.js");
const {
  classifyBarterAttitude,
  resolveBarterRealmCrestUrl,
  resolveDefaultBarterTab,
} = await import("../src/ui/windows/barter/barter_helpers.js");
const { BarterHeaderBar } = await import("../src/ui/windows/barter/BarterHeaderBar.js");
const { BarterPartnerPanel } = await import("../src/ui/windows/barter/barter_partner_panel.js");
const { BarterSideColumn } = await import("../src/ui/windows/barter/BarterSideColumn.js");

function assetDiskPath(url: string): string {
  return path.join(REPO_ROOT, url.replace(/^\//, ""));
}

describe("Wave 20 VC-10 — Sect (V11) 1:1 visual clone contracts", () => {
  it("maps all 7 Great Sects to native 1536x864 seat paintings on disk, accurate Y200 regions, and canonical s1..s7 order", () => {
    const expectedArt = [
      "/assets/art/places/5.webp",
      "/assets/art/places/2.webp",
      "/assets/art/places/558.webp",
      "/assets/art/places/874.webp",
      "/assets/art/places/214.webp",
      "/assets/art/places/1110.webp",
      "/assets/art/places/449.webp",
    ];
    assert.deepEqual(GREAT_SECTS_CATALOG.map((s) => s.bannerUrl), expectedArt);
    for (const url of expectedArt) {
      assert.ok(fs.existsSync(assetDiskPath(url)), `seat art exists: ${url}`);
    }
    assert.ok(GREAT_SECTS_CATALOG[2]?.seatLabel.includes("Ngư Ca Xuyên"));
    assert.ok(GREAT_SECTS_CATALOG[3]?.seatLabel.includes("Kinh Trập Sơn"));
    assert.ok(GREAT_SECTS_CATALOG[4]?.seatLabel.includes("Ngọc Hồ Sơn"));
    assert.ok(GREAT_SECTS_CATALOG[5]?.seatLabel.includes("Thanh Loan Lĩnh"));
    assert.ok(GREAT_SECTS_CATALOG[6]?.seatLabel.includes("Đan Huyệt Châu"));

    const scrambled = [
      { sectId: "s4" },
      { sectId: "s1" },
      { sectId: "s7" },
      { sectId: "s3" },
      { sectId: "s2" },
      { sectId: "s6" },
      { sectId: "s5" },
    ];
    assert.deepEqual(
      sortGreatSectsCanonical(scrambled).map((s) => s.sectId),
      ["s1", "s2", "s3", "s4", "s5", "s6", "s7"],
    );
  });

  it("renders clean SectRogueView with 156x100 brass frames, clickable title links, solo Visit pills, and zero inline roster", () => {
    const liveSects = Object.fromEntries(
      GREAT_SECTS_CATALOG.map((s, idx) => [
        s.sectId,
        {
          sect_id: s.sectId,
          sect_kind: "great",
          status: "active",
          key: s.key,
          name: s.name,
          alignment: s.alignmentEn.toLowerCase(),
          hq_place_id: `l${[5, 2, 558, 874, 214, 1110, 449][idx]}`,
          member_count: 500 + idx * 50,
          capacity: 960,
          treasury_lt: 100000,
          gross_income_lt: 10000,
          hegemony_rank: idx + 1,
          leader_id: "p1",
          leader_name: "Leader",
          player_is_member: false,
          player_expelled: false,
          members: [],
          diplomacy: [],
          works: [],
          levers: [],
          pinnable_wonders: [],
          treasury_shop: [],
        },
      ]),
    );
    const html = renderToStaticMarkup(
      React.createElement(SectRogueView, {
        activeSectId: "s1",
        activeMemberCount: 500,
        liveSects,
        catalog: GREAT_SECTS_CATALOG,
        playerLocationId: "l51",
        localSectName: null,
        busy: false,
        lang: "en",
        onInspectSect: () => {},
        onTravelToSeat: () => {},
      }),
    );
    assert.ok(html.includes('data-testid="sect-rogue-view"'));
    assert.ok(html.includes('data-testid="sect-loose-status-strip"'));
    assert.ok(html.includes("Sect here: none · Other sects here: none"));
    assert.ok(html.includes("width:156px;height:100px"));
    assert.ok(html.includes('data-testid="btn-sect-inspect-s1"'));
    assert.ok(html.includes('data-testid="btn-sect-inspect-s7"'));
    assert.ok(html.includes("/assets/icons/ui/win_places.png"));
    assert.ok(html.includes("Visit the seat…"));
    assert.equal(html.includes("MEMBER ROSTER"), false);
    assert.equal(html.includes(">Inspect<"), false);
    assert.equal(html.includes("sect-roster-virtual"), false);
  });
});

describe("Wave 20 VC-10 — Local Market (V12) 1:1 visual clone contracts", () => {
  it("groups Buy listings into 10-slot MARKET_CATEGORY_ORDER with 54px rarity sockets, raw cutouts, and affordable ink prices", () => {
    assert.equal(MARKET_CATEGORY_ORDER.length, 10);
    assert.deepEqual(
      MARKET_CATEGORY_ORDER.map((g) => g.key),
      ["artifact", "cong_phap", "diagram_manual", "pill", "treasure", "talisman", "beast_egg", "insect_brood", "herb", "material"],
    );

    const listings = buildMarketListings(
      [
        { good_id: "ngung_khi_thao", name: "Ngưng Khí Thảo", price_lt: 12, price_index: 1.15, stock: 50, max_buy_qty: 20, base_value_lt: 10 },
        { good_id: "tinh_thiet", name: "Tinh Thiết", price_lt: 45, price_index: 0.85, stock: 40, max_buy_qty: 10, base_value_lt: 52 },
      ],
      [
        { item_id: "i10", name: "Thanh Liên Kiếm", kind: "artifact", grade: 1, price_lt: 80, place_id: "l5", place_name: "Thị Trấn" },
        { item_id: "i11", name: "Huyền Thủy Quyết", kind: "cong_phap", grade: 2, price_lt: 140, place_id: "l5", place_name: "Thị Trấn" },
      ],
      "en",
    );

    const html = renderToStaticMarkup(
      React.createElement(MarketListPane, {
        listings,
        selectedId: listings[0]?.id ?? null,
        onSelect: () => {},
        playerBalanceLt: 30,
        spreadsCount: 7,
        readyRoutes: 12,
        blockedRoutes: 4,
        lang: "en",
      }),
    );
    assert.ok(html.includes('data-testid="market-group-artifact"'));
    assert.ok(html.includes('data-testid="market-group-cong_phap"'));
    assert.ok(html.includes('data-testid="market-group-herb"'));
    assert.ok(html.includes('data-testid="market-group-material"'));
    assert.ok(html.includes('data-cutout="true"'));
    assert.ok(html.includes('data-cutout="false"'));
    assert.ok(html.includes("Realized Net Arbitrage: 12 ready route(s) · 4 blocked"));
    assert.ok(html.includes("Open Arbitrage Ledger"));

    // Transparent cutout vs dark rarity-rimmed socket styles.
    const cutoutStyle = marketIconSocketStyle(54, 1, true);
    assert.equal(cutoutStyle.backgroundColor, "transparent");
    const boxStyle = marketIconSocketStyle(54, 2, false);
    assert.equal(boxStyle.backgroundColor, "var(--ttd-meter-trough)");
  });

  it("renders MarketDetailPane After preview, 58px socket, manual resale note, and optional ItemCardView dossier", () => {
    const manualListing = buildMarketListings(
      [],
      [{ item_id: "i11", name: "Huyền Thủy Quyết", kind: "cong_phap", grade: 2, price_lt: 140, place_id: "l5", place_name: "Thị Trấn" }],
      "en",
    )[0]!;

    const html = renderToStaticMarkup(
      React.createElement(MarketDetailPane, {
        listing: manualListing,
        playerBalanceLt: 30,
        carryWeight: 3,
        cargoCap: 30,
        busy: false,
        marketLabel: "Thị Trấn",
        lang: "en",
        onBuy: () => {},
        itemCard: {
          id: "i11",
          name: "Huyền Thủy Quyết",
          kind: "cong_phap",
          template_id: null,
          element: "thuy",
          grade: 2,
          rarity: 2,
          qty: 1,
          value_lt: 140,
          equipped: false,
          equipped_slot: null,
          bound: false,
          controlled: true,
          overflow: false,
          set_id: null,
          stat_labels: ["+15% Qi"],
          reserved: false,
          consigned: false,
          is_natal: false,
          is_phu_bao: false,
          is_non_fungible: true,
          fence_eligible: false,
          consign_eligible: false,
          charges: null,
          max_charges: null,
          appraised_lt: 140,
          lost: false,
          planted: false,
          is_bt: false,
          is_combat_pill: false,
          tier: 2,
        },
      }),
    );
    assert.ok(html.includes('data-testid="market-after-preview"'));
    assert.ok(html.includes("After:"));
    assert.ok(html.includes("width:58px;height:58px"));
    assert.ok(html.includes("0.55× resale"));
    assert.ok(html.includes("ITEM_CARD_VIEW:Huyền Thủy Quyết"));
  });
});

describe("Wave 20 VC-10 — Barter (V12) 1:1 visual clone contracts", () => {
  it("resolves default Barter tab, realm crests on disk, and renders clean Header + Trays + 240x24 Trough + Antique-Gold Commit", () => {
    assert.equal(resolveDefaultBarterTab(0, 2, 2), "tier1");
    assert.equal(resolveDefaultBarterTab(15, 0, 0), "tier1");
    assert.equal(resolveDefaultBarterTab(15, 1, 0), "tier2");
    for (let r = 0; r <= 4; r += 1) {
      const url = resolveBarterRealmCrestUrl(r);
      assert.ok(fs.existsSync(assetDiskPath(url)), `realm crest exists: ${url}`);
    }
    assert.equal(classifyBarterAttitude(35).en, "Friendly");
    assert.equal(classifyBarterAttitude(10).en, "Warm");
    assert.equal(classifyBarterAttitude(0).en, "Neutral");
    assert.equal(classifyBarterAttitude(-20).en, "Cold");

    const sampleData = {
      partner_id: "p2",
      partner_name: "Sài Thanh Phong",
      partner_attitude: 0,
      partner_realm_index: 2,
      partner_age: 45,
      partner_cash_max: 0,
      partner_ids: ["p2"],
      peers: [{ person_id: "p2", name: "Sài Thanh Phong", realm_index: 2, age: 45 }],
      player_balance: 30,
      player_items: [],
      partner_items: [],
    };

    const headerHtml = renderToStaticMarkup(
      React.createElement(BarterHeaderBar, {
        data: sampleData,
        peerMeta: new Map(),
        activePartnerId: "p2",
        activePartnerLabel: "Sài Thanh Phong",
        activeRealmIndex: 2,
        partnerPortrait: "/assets/icons/ui/win_character.png",
        isHostActivePartner: true,
        activeTab: "tier1",
        carryWeight: 3,
        cargoCap: 30,
        stoneFormat: "plain",
        lang: "en",
        onSelectPartner: () => {},
        onSwitchToHostPartner: () => {},
        onSelectTab: () => {},
        onToggleStoneFormat: () => {},
      }),
    );
    assert.ok(headerHtml.includes('data-testid="barter-npc-header"'));
    assert.ok(headerHtml.includes('data-testid="barter-attitude-pill"'));
    assert.ok(headerHtml.includes('data-testid="barter-will-wont-badge"'));
    assert.ok(headerHtml.includes('data-testid="barter-liquidity-row"'));
    assert.ok(headerHtml.includes('data-testid="barter-tab-tier1"'));
    assert.ok(headerHtml.includes('data-testid="barter-tab-tier2"'));
    assert.equal(headerHtml.includes("ttd-kit-header-ribbon"), false);

    const footerHtml = renderToStaticMarkup(
      React.createElement(BarterPartnerPanel, {
        data: sampleData,
        activePartnerId: "p2",
        activePartnerLabel: "Sài Thanh Phong",
        isHostActivePartner: true,
        loading: false,
        giveSum: 0,
        takeSum: 0,
        giveCount: 0,
        takeCount: 0,
        effectiveBootDir: "player",
        activeBootDraft: "",
        maxBootForDir: 30,
        maxPlayerBoot: 30,
        maxNpcBoot: 0,
        clampedPlayerBoot: 0,
        clampedNpcBoot: 0,
        playerBoot: 0,
        npcBoot: 0,
        effectiveGive: 0,
        effectiveTake: 0,
        totalVolume: 0,
        balancePct: 50,
        isAcceptable: false,
        commitBlockedReason: "Requires Warm regard (10+). Current: 0.",
        advisoryUnderOffer: false,
        disabledAll: false,
        lang: "en",
        onSelectBootDir: () => {},
        onChangeBootDraft: () => {},
        onBlurBootDraft: () => {},
        onMatchBalance: () => {},
        onCommitBarter: () => {},
        onAutoBalance: () => {},
        onResetOffer: () => {},
      }),
    );
    assert.ok(footerHtml.includes("width:240px;height:24px"));
    assert.ok(footerHtml.includes("var(--ttd-meter-trough)"));
    assert.ok(footerHtml.includes('class="ttd-btn-gold"'));
    assert.equal(footerHtml.includes("ttd-btn-commit"), false, "Barter Commit must NEVER use Cinnabar .ttd-btn-commit");
    assert.ok(footerHtml.includes('data-testid="btn-barter-boot-dir-player"'));
    assert.ok(footerHtml.includes('data-testid="btn-barter-boot-dir-npc"'));

    const colHtml = renderToStaticMarkup(
      React.createElement(BarterSideColumn, {
        title: "YOUR OFFER",
        items: [{ item_id: "it1", name: "Thanh Liên Kiếm", category: "artifact", value_lt: 200 }],
        selectedIds: ["it1"],
        emptyText: "Empty",
        lang: "en",
        sideTestId: "barter-col-player",
        onToggle: () => {},
      }),
    );
    assert.ok(colHtml.includes("width:20px;height:20px"));
    assert.ok(colHtml.includes("width:48px;height:48px"));
    assert.ok(colHtml.includes("min-height:280px"));
  });

  it("enforces <= 600 LOC (<= 500 for barter/route.tsx), 0 CR, 0 raw #hex, 0 as any, and 0 three imports across all VC-10 prod files", () => {
    const ownedFiles = [
      "sect/SectRogueView.tsx",
      "sect/SectFooterBar.tsx",
      "sect/route.tsx",
      "sect/use_sect_catalog.ts",
      "sect/sect_helpers.ts",
      "sect/SectGreatList.tsx",
      "market/market_class_map.ts",
      "market/market_helpers.ts",
      "market/MarketFilterChrome.tsx",
      "market/MarketHeaderBar.tsx",
      "market/MarketListPane.tsx",
      "market/MarketDetailPane.tsx",
      "market/MarketSellTab.tsx",
      "market/MarketNetworkTabs.tsx",
      "market/MarketShadowDeskTab.tsx",
      "market/route.tsx",
      "barter/BarterHeaderBar.tsx",
      "barter/BarterFooterBar.tsx",
      "barter/BarterSideColumn.tsx",
      "barter/barter_partner_panel.tsx",
      "barter/route.tsx",
      "barter/barter_helpers.ts",
    ];
    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    const asAnyRe = /\bas\s+any\b/;
    const threeRe = /from\s+["']three["']/;

    for (const rel of ownedFiles) {
      const full = path.join(WIN_DIR, rel);
      const raw = fs.readFileSync(full, "utf8");
      const lines = raw.split("\n").length;
      const cap = rel === "barter/route.tsx" ? 500 : 600;
      assert.ok(lines <= cap, `${rel} LOC ${lines} exceeds cap ${cap}`);
      assert.equal(raw.includes("\r"), false, `${rel} must use strict LF (0 CR)`);
      assert.equal(rawHexRe.test(raw), false, `${rel} must contain zero raw #hex`);
      assert.equal(asAnyRe.test(raw), false, `${rel} must contain zero as any`);
      assert.equal(threeRe.test(raw), false, `${rel} must not import three`);
    }
  });
});
