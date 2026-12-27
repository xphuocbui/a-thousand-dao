/**
 * Wave 22 Lane `w22-w5-trade-auction-barter` regression test suite.
 *
 * Covers:
 * - W22-WEB-P1-13: AuctionMetaBar & AuctionLiveStage remove all 8 native `title=` attributes,
 *   wrap disabled controls in non-disabled Rosewood tooltip `<span>` triggers, and dim
 *   disabled `Claim Box` with `AUCTION_DISABLED_CONTROL_STYLE` (`opacity: 0.52`).
 * - W22-WEB-P1-14: Barter clears/replaces stale `cmdStatus` on every manual & auto partner
 *   switch and clarifies `BarterTier1Pane` satchel-reference vs NPC-purchase copy (`en`/`vi`/`zh_CN`).
 * - W22-WEB-P1-06 (lane slice): Wraps disabled buttons in `barter_partner_panel.tsx` (2) and
 *   `MarketDetailPane.tsx` (1 full-width flex wrapper) + checks all lane files for zero direct
 *   tooltip spreads on disabled `<button>` elements.
 * - Strict hygiene: `<= 600` LOC (`<= 500` for `barter/route.tsx`), strict LF (`0` CR),
 *   `0` `as any`, `0` raw `#hex`/`rgb()`/`hsl()`, `0` `three` imports.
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
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {} export function useActiveWindowTooltipRootKey() { return null; }",
  "EntityLink.tsx":
    "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "ItemCardView.tsx":
    "export function ItemCardView({ item }) { return item ? 'ITEM_CARD_VIEW:' + item.name : null; }",
  "UncontrolledTextInput.tsx":
    "export function UncontrolledTextInput({ id }) { return id ?? null; }",
  "VirtualList.tsx":
    "export function VirtualList() { return null; }",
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
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const LANE_SRC_FILES: readonly string[] = [
  "auction/AuctionMetaBar.tsx",
  "auction/AuctionLiveStage.tsx",
  "barter/route.tsx",
  "barter/BarterFooterBar.tsx",
  "barter/barter_partner_panel.tsx",
  "barter/barter_helpers.ts",
  "market/MarketDetailPane.tsx",
];

function readWin(rel: string): string {
  return fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
}

function findDisabledButtonDirectTooltipIssues(rel: string): string[] {
  const src = readWin(rel);
  const sf = ts.createSourceFile(rel, src, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TSX);
  const issues: string[] = [];

  const visit = (node: ts.Node): void => {
    if (ts.isJsxOpeningElement(node) || ts.isJsxSelfClosingElement(node)) {
      if (node.tagName.getText(sf) === "button") {
        let hasDisabled = false;
        const badAttrs: string[] = [];
        for (const attr of node.attributes.properties) {
          if (ts.isJsxAttribute(attr)) {
            const name = attr.name.getText(sf);
            if (name === "disabled") hasDisabled = true;
            if (name === "title") badAttrs.push("title=");
          } else if (ts.isJsxSpreadAttribute(attr)) {
            const expr = attr.expression.getText(sf);
            if (/tip|tooltip/i.test(expr)) {
              badAttrs.push(`{...${expr}}`);
            }
          }
        }
        if (hasDisabled && badAttrs.length > 0) {
          const line = sf.getLineAndCharacterOfPosition(node.getStart(sf)).line + 1;
          issues.push(`${rel}:${line} disabled <button> has ${badAttrs.join(", ")}`);
        }
      }
    }
    ts.forEachChild(node, visit);
  };
  visit(sf);
  return issues;
}

const { AuctionMetaBar } = await import("../src/ui/windows/auction/AuctionMetaBar.js");
const { AuctionLiveStage } = await import("../src/ui/windows/auction/AuctionLiveStage.js");
const { formatBarterAutoSwitchNotice } = await import("../src/ui/windows/barter/barter_helpers.js");
const { BarterTier1Pane } = await import("../src/ui/windows/barter/BarterFooterBar.js");
const { BarterPartnerPanel } = await import("../src/ui/windows/barter/barter_partner_panel.js");
const { MarketDetailPane } = await import("../src/ui/windows/market/MarketDetailPane.js");

describe("Wave 22 w22-w5 — Auction tooltips & disabled contrast (P1-13)", () => {
  it("removes all native HTML title= attributes from AuctionMetaBar and AuctionLiveStage", () => {
    for (const rel of ["auction/AuctionMetaBar.tsx", "auction/AuctionLiveStage.tsx"]) {
      const src = readWin(rel);
      assert.equal(/\btitle=/.test(src), false, `${rel} must contain zero native HTML title= attributes`);
      assert.ok(src.includes("createTooltipTriggerProps"), `${rel} must use Rosewood createTooltipTriggerProps`);
    }
  });

  it("dims disabled Claim Box with AUCTION_DISABLED_CONTROL_STYLE (opacity: 0.52) and wraps in tooltip span", () => {
    const metaSrc = readWin("auction/AuctionMetaBar.tsx");
    assert.ok(metaSrc.includes("AUCTION_DISABLED_CONTROL_STYLE"), "AuctionMetaBar must import/apply AUCTION_DISABLED_CONTROL_STYLE");

    const disabledHtml = renderToStaticMarkup(
      React.createElement(AuctionMetaBar, {
        playerBalance: 500,
        reservedFeeLt: 0,
        claimBoxHereCount: 0,
        claimBoxCount: 0,
        claimBoxVenues: [],
        canCollectClaimBoxHere: false,
        activeAuctionId: "auc_1",
        sessionCount: 1,
        sessionsOpen: false,
        onToggleSessions: () => {},
        sessionWatched: false,
        onWatchSession: () => {},
        onCollectClaimBox: () => {},
        gradedStones: false,
        onToggleStoneFormat: () => {},
        disabledAll: false,
        lang: "en",
      }),
    );
    assert.match(
      disabledHtml,
      /<span[^>]*display:inline-flex[^>]*><button[^>]*disabled=""[^>]*style="[^"]*opacity:0\.52[^"]*"[^>]*data-testid="btn-auction-claim-box"/,
      "Disabled Claim Box must be wrapped in inline-flex span and dimmed to opacity:0.52",
    );
    assert.equal(/\btitle="/.test(disabledHtml), false, "Rendered AuctionMetaBar must emit zero native title attributes");

    const enabledHtml = renderToStaticMarkup(
      React.createElement(AuctionMetaBar, {
        playerBalance: 500,
        reservedFeeLt: 0,
        claimBoxHereCount: 2,
        claimBoxCount: 2,
        claimBoxVenues: [],
        canCollectClaimBoxHere: true,
        activeAuctionId: "auc_1",
        sessionCount: 1,
        sessionsOpen: false,
        onToggleSessions: () => {},
        sessionWatched: false,
        onWatchSession: () => {},
        onCollectClaimBox: () => {},
        gradedStones: false,
        onToggleStoneFormat: () => {},
        disabledAll: false,
        lang: "en",
      }),
    );
    assert.equal(
      enabledHtml.includes("opacity:0.52"),
      false,
      "Enabled Claim Box must render at full opacity",
    );
  });

  it("wraps disabled AuctionLiveStage bid/pass buttons in non-disabled tooltip spans", () => {
    const html = renderToStaticMarkup(
      React.createElement(AuctionLiveStage, {
        lots: [
          {
            lot_id: "lot_1",
            item_id: "i1",
            name: "Celestial Bell",
            category: "artifact",
            status: "live",
            reserve_lt: 1000,
            current_bid_lt: 0,
            leader_id: null,
            leader_name: null,
            watched: false,
            is_player_consigned: false,
          },
        ],
        activeAuctionId: "auc_1",
        activeSession: { place_name: "Grand Hall", year: 1200, season: 0, status: "live" },
        spotlightLotId: "lot_1:i1",
        onSelectSpotlight: () => {},
        bidDrafts: {},
        onChangeBidDraft: () => {},
        busyCmd: false,
        playerEntered: true,
        playerBalance: 200,
        lang: "en",
        onRunAction: async () => true,
      }),
    );
    for (const testId of ["btn-auction-bid-min", "btn-auction-jump-15", "btn-auction-jump-30"]) {
      assert.match(
        html,
        new RegExp(`<span[^>]*display:inline-flex[^>]*><button[^>]*disabled=""[^>]*data-testid="${testId}"`),
        `${testId} must be wrapped inside a non-disabled inline-flex span when disabled`,
      );
    }
    assert.equal(/\btitle="/.test(html), false, "Rendered AuctionLiveStage must emit zero native title attributes");
  });
});

describe("Wave 22 w22-w5 — Barter stale cmdStatus & Tier-1 copy accuracy (P1-14)", () => {
  it("formats clear non-error auto-switch notices in en, vi, and zh_CN", () => {
    const en = formatBarterAutoSwitchNotice("Sài Thanh Phong", "Ông Định Hóa", "en");
    const vi = formatBarterAutoSwitchNotice("Sài Thanh Phong", "Ông Định Hóa", "vi");
    const zh = formatBarterAutoSwitchNotice("Sài Thanh Phong", "Ông Định Hóa", "zh_CN");
    assert.equal(en, "Sài Thanh Phong only conducts Tier-2 swaps — switched to Ông Định Hóa.");
    assert.ok(vi.includes("Sài Thanh Phong") && vi.includes("Ông Định Hóa") && vi.includes("Bậc 2"));
    assert.ok(zh.includes("Sài Thanh Phong") && zh.includes("Ông Định Hóa") && zh.includes("二阶"));
  });

  it("clears or replaces cmdStatus on every manual and automatic partner switch in barter/route.tsx", () => {
    const src = readWin("barter/route.tsx");
    assert.ok(
      src.includes("formatBarterAutoSwitchNotice("),
      "barter/route.tsx must replace stranded not_tier1 errors with formatBarterAutoSwitchNotice",
    );
    assert.match(src, /onSelectPartner=\{\(pid\)\s*=>\s*\{[^}]*setCmdStatus\(null\)/);
    assert.match(src, /onSwitchToHostPartner=\{\(\)\s*=>\s*\{[^}]*setCmdStatus\(null\)/);
    assert.match(src, /onSwitchPartner=\{\(pid\)\s*=>\s*\{[^}]*setCmdStatus\(null\)/);
    assert.match(src, /onSelectTab=\{\(tab\)\s*=>\s*\{[\s\S]*?setCmdStatus\(/);
    assert.match(src, /const reconciled = reconcileBarterPartnerId\([\s\S]*?setCmdStatus\(null\)/);
    assert.match(src, /if \(resolvedPartnerId\.length > 0\)\s*\{[^}]*setCmdStatus\(null\)/);
  });

  it("clarifies BarterTier1Pane satchel-reference vs NPC-purchase copy across locales", () => {
    const paneSrc = readWin("barter/BarterFooterBar.tsx");
    assert.equal(paneSrc.includes("TIER-1 SPARE GOODS EXCHANGE"), false);
    assert.equal(paneSrc.includes("Est. Subtotal:"), false);

    const enHtml = renderToStaticMarkup(
      React.createElement(BarterTier1Pane, {
        partnerLabel: "Ông Định Hóa",
        isHostActivePartner: true,
        activePartnerId: "p1",
        tier1Status: "capable",
        tier1Qty: 2,
        disabledAll: false,
        lang: "en",
        onChangeTier1Qty: () => {},
        onCommitTier1: () => {},
      }),
    );
    assert.ok(enHtml.includes("TIER-1 PARTNER PURCHASE"));
    assert.ok(enHtml.includes('data-testid="barter-tier1-reference-label"'));
    assert.ok(enHtml.includes("Reference item type (your satchel — buys matching tier-1 stock from partner)"));
    assert.ok(enHtml.includes("reference-only"));
    assert.ok(enHtml.includes("Buy Tier-1 (×2)"));

    const viHtml = renderToStaticMarkup(
      React.createElement(BarterTier1Pane, {
        partnerLabel: "Ông Định Hóa",
        isHostActivePartner: true,
        activePartnerId: "p1",
        tier1Status: "capable",
        tier1Qty: 1,
        disabledAll: false,
        lang: "vi",
        onChangeTier1Qty: () => {},
        onCommitTier1: () => {},
      }),
    );
    assert.ok(viHtml.includes("MUA HÀNG BẬC 1 TỪ ĐỐI PHƯƠNG"));
    assert.ok(viHtml.includes("chỉ để tham khảo"));

    const zhHtml = renderToStaticMarkup(
      React.createElement(BarterTier1Pane, {
        partnerLabel: "Ông Định Hóa",
        isHostActivePartner: true,
        activePartnerId: "p1",
        tier1Status: "capable",
        tier1Qty: 1,
        disabledAll: false,
        lang: "zh_CN",
        onChangeTier1Qty: () => {},
        onCommitTier1: () => {},
      }),
    );
    assert.ok(zhHtml.includes("向对方购买一阶散货"));
    assert.ok(zhHtml.includes("仅供参考"));
  });
});

describe("Wave 22 w22-w5 — Disabled-button tooltip wrapping (P1-06 slice)", () => {
  it("has zero disabled <button> elements with direct tooltip spreads or native title= across lane files", () => {
    const allIssues: string[] = [];
    for (const rel of [
      "auction/AuctionMetaBar.tsx",
      "auction/AuctionLiveStage.tsx",
      "barter/BarterFooterBar.tsx",
      "barter/barter_partner_panel.tsx",
      "market/MarketDetailPane.tsx",
    ]) {
      allIssues.push(...findDisabledButtonDirectTooltipIssues(rel));
    }
    assert.deepEqual(allIssues, [], `Found unwrapped disabled button tooltips: ${allIssues.join("; ")}`);
  });

  it("wraps MarketDetailPane full-width buy button in a flex width:100% span when disabled", () => {
    const html = renderToStaticMarkup(
      React.createElement(MarketDetailPane, {
        listing: {
          id: "showcase:lot_9",
          source: "showcase",
          section: "gear",
          itemId: "lot_9",
          name: "Jade Seal",
          subtitle: "Artifact · T3",
          category: "gear",
          v1Group: "artifact",
          rarity: 3,
          grade: 3,
          stock: 1,
          maxBuyQty: 1,
          unitWeight: 1,
          priceLt: 500,
          baseValueLt: 400,
          priceIndex: 1.0,
          iconUrl: "/assets/icons/trade_goods/class_herb1.png",
          isRawCutout: false,
          placeId: "loc_remote",
          placeName: "Remote Town",
        },
        playerBalanceLt: 1000,
        playerLocationId: "loc_here",
        isLocalMarket: true,
        busy: false,
        marketLabel: "Local Market",
        lang: "en",
        onBuy: () => {},
      }),
    );
    assert.match(
      html,
      /<span[^>]*display:flex;width:100%[^>]*><button[^>]*disabled=""[^>]*data-testid="btn-market-buy-selected"/,
      "MarketDetailPane Buy button must be wrapped in a full-width flex span",
    );
  });

  it("wraps BarterPartnerPanel They Add and Commit Barter disabled buttons in non-disabled spans", () => {
    const sampleData = {
      partner_id: "p2",
      partner_name: "Ông Định Hóa",
      partner_attitude: 5,
      partner_realm_index: 1,
      partner_age: 40,
      partner_cash_max: 20,
      partner_ids: ["p2"],
      peers: [{ person_id: "p2", name: "Ông Định Hóa", realm_index: 1, age: 40 }],
      player_balance: 50,
      player_items: [],
      partner_items: [],
    };
    const html = renderToStaticMarkup(
      React.createElement(BarterPartnerPanel, {
        data: sampleData,
        activePartnerId: "p2",
        activePartnerLabel: "Ông Định Hóa",
        isHostActivePartner: true,
        loading: false,
        giveSum: 0,
        takeSum: 0,
        giveCount: 0,
        takeCount: 0,
        effectiveBootDir: "player",
        activeBootDraft: "",
        maxBootForDir: 50,
        maxPlayerBoot: 50,
        maxNpcBoot: 0,
        clampedPlayerBoot: 0,
        clampedNpcBoot: 0,
        playerBoot: 0,
        npcBoot: 0,
        effectiveGive: 0,
        effectiveTake: 0,
        totalVolume: 0,
        balancePct: 0,
        isAcceptable: false,
        commitBlockedReason: "Requires Warm regard (10+).",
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
    assert.match(
      html,
      /<span[^>]*display:inline-flex[^>]*><button[^>]*disabled=""[^>]*data-testid="btn-barter-boot-dir-npc"/,
      "They Add disabled button must be wrapped in a non-disabled inline-flex span",
    );
    assert.match(
      html,
      /<span[^>]*display:inline-flex;margin-left:auto[^>]*><button[^>]*disabled=""[^>]*data-testid="btn-barter-commit"/,
      "Commit Barter disabled button must be wrapped in an inline-flex margin-left:auto span",
    );
  });
});

describe("Wave 22 w22-w5 — Static hygiene gates", () => {
  it("enforces <= 600 LOC (<= 500 barter/route.tsx), 0 CR, 0 as any, 0 raw colors, 0 three imports", () => {
    const rawColorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(/;
    const targets: readonly { readonly label: string; readonly full: string; readonly isSrc: boolean }[] = [
      ...LANE_SRC_FILES.map((rel) => ({ label: rel, full: path.join(WIN_DIR, rel), isSrc: true })),
      { label: "tests/wave22_trade_auction_barter.test.ts", full: path.join(WEB_ROOT, "tests/wave22_trade_auction_barter.test.ts"), isSrc: false },
    ];
    for (const { label: rel, full, isSrc } of targets) {
      const raw = fs.readFileSync(full, "utf8");
      const crCount = (raw.match(/\r/g) ?? []).length;
      const splitLines = raw.split("\n").length;
      const locCap = rel === "barter/route.tsx" ? 500 : 600;
      assert.equal(crCount, 0, `${rel} must use strict LF (found ${crCount} CR)`);
      assert.ok(splitLines <= locCap, `${rel} LOC ${splitLines} exceeds cap ${locCap}`);
      if (isSrc) {
        assert.equal(rawColorRe.test(raw), false, `${rel} must contain zero raw #hex/rgb()/hsl() literals`);
        assert.equal(/\bas\s+any\b/.test(raw), false, `${rel} must contain zero 'as any'`);
        assert.equal(/from\s+["']three["']/.test(raw), false, `${rel} must not import three`);
      }
    }
  });
});
