/**
 * Wave 20 Stage S1 (`vc-08-inv-beasts`) parity & contract suite:
 * - No duplicate `ttd-kit-header-ribbon` in `inventory/route.tsx` or `beasts/route.tsx`.
 * - Zero raw `#hex`, zero `as any`, zero `three` imports, `<= 600` LOC, LF-only (`0` CR)
 *   across all 14 Inventory & Beasts production files.
 * - Inventory grouped dark-wood tile grid (`InventoryKindGrid`), BG3 hero `Selected`
 *   detail pane (no double-nested `IllustratedFrame`), compact 2-col `Equipped` socket
 *   strip (dead shadow `equippedBtnLabel` eliminated), `default`/`tier` sort modes.
 * - Beasts metadata row, 4 icon summary tiles, dark tab bar using `win_beasts.png`,
 *   2-col `BeastsEmptyState` with cinnabar `Open Inventory ›`, 4-link `<WindowHostFooter>`,
 *   and populated roster/detail components.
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
import type { BeastDto, InsectColonyDto, ItemCardDto } from "@ttd/bridge-types";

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
const SRC = path.resolve(HERE, "../src");

const LANE_FILES = [
  "ui/windows/inventory/route.tsx",
  "ui/windows/inventory/InventoryKindGrid.tsx",
  "ui/windows/inventory/InventoryDetailPane.tsx",
  "ui/windows/inventory/InventoryEquipmentStrip.tsx",
  "ui/windows/inventory/inventory_helpers.ts",
  "ui/windows/beasts/route.tsx",
  "ui/windows/beasts/BeastsEmptyState.tsx",
  "ui/windows/beasts/BeastsTab.tsx",
  "ui/windows/beasts/BeastRosterCard.tsx",
  "ui/windows/beasts/BeastDetailPane.tsx",
  "ui/windows/beasts/InsectsTab.tsx",
  "ui/windows/beasts/ColonyRosterCard.tsx",
  "ui/windows/beasts/ColonyDetailPane.tsx",
  "ui/windows/beasts/beasts_logic.ts",
] as const;

const {
  classifyInventoryDisplayGroup,
  filterInventoryItems,
  resolveKindGroupActionTarget,
  woodRarityBorderVar,
} = await import("../src/ui/windows/inventory/inventory_helpers.js");
const { InventoryKindGrid } = await import("../src/ui/windows/inventory/InventoryKindGrid.js");
const { InventoryDetailPane } = await import("../src/ui/windows/inventory/InventoryDetailPane.js");
const { InventoryEquipmentStrip } = await import("../src/ui/windows/inventory/InventoryEquipmentStrip.js");
const { computeBeastsSummary, filterBeastsByQuery, resolveInsectIcon } = await import(
  "../src/ui/windows/beasts/beasts_logic.js"
);
const { BeastsEmptyState } = await import("../src/ui/windows/beasts/BeastsEmptyState.js");
const { BeastRosterCard } = await import("../src/ui/windows/beasts/BeastRosterCard.js");
const { ColonyRosterCard } = await import("../src/ui/windows/beasts/ColonyRosterCard.js");

function makeItem(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "i1",
    name: "Phá Cảnh Phù",
    kind: "talisman",
    template_id: "pha_canh",
    element: "kim",
    grade: 1,
    rarity: 2,
    qty: 2,
    value_lt: 300,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: ["+12% Breakthrough Chance"],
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
    tier: 2,
    attuned_way_id: null,
    ...overrides,
  } as ItemCardDto;
}

describe("Wave 20 vc-08-inv-beasts structural & style hygiene", () => {
  it("enforces <= 600 LOC, LF-only, zero raw #hex, zero as any, and zero three imports", () => {
    const hexRe = /#[0-9a-fA-F]{3,8}\b/;
    for (const rel of LANE_FILES) {
      const full = path.join(SRC, rel);
      const raw = fs.readFileSync(full, "utf8");
      assert.equal(raw.includes("\r"), false, `${rel} must use LF line endings`);
      const lines = raw.split("\n").length;
      assert.ok(lines <= 600, `${rel} exceeds 600 LOC cap (${lines})`);
      assert.equal(raw.includes("as any"), false, `${rel} must not use 'as any'`);
      assert.equal(/from\s+["']three["']/.test(raw), false, `${rel} must not import three`);
      assert.equal(hexRe.test(raw), false, `${rel} must not contain raw #hex color literal`);
    }
  });

  it("removes duplicate crimson ribbons and fixes InventoryEquipmentStrip shadow bug", () => {
    const invRoute = fs.readFileSync(path.join(SRC, "ui/windows/inventory/route.tsx"), "utf8");
    const beastsRoute = fs.readFileSync(path.join(SRC, "ui/windows/beasts/route.tsx"), "utf8");
    const equipStrip = fs.readFileSync(path.join(SRC, "ui/windows/inventory/InventoryEquipmentStrip.tsx"), "utf8");
    const detailPane = fs.readFileSync(path.join(SRC, "ui/windows/inventory/InventoryDetailPane.tsx"), "utf8");

    assert.equal(invRoute.includes("ttd-kit-header-ribbon"), false);
    assert.equal(invRoute.includes("Satchel & Treasures"), false);
    assert.ok(invRoute.includes("WindowHostFooter"));
    assert.equal(beastsRoute.includes("ttd-kit-header-ribbon"), false);
    assert.equal(beastsRoute.includes('"Spirit Beasts & Colonies"'), false);
    assert.equal(beastsRoute.includes("family_lynx_tiger.webp"), false);
    assert.ok(beastsRoute.includes("win_beasts.png"));
    assert.ok(beastsRoute.includes("WindowHostFooter"));
    assert.equal(detailPane.includes("<IllustratedFrame"), false);
    assert.equal((equipStrip.match(/const equippedBtnLabel/g) ?? []).length, 1);
  });
});

describe("Wave 20 Inventory grouped dark-wood tiles & BG3 hero detail", () => {
  it("supports default/tier sorts, wood rarity tokens, and workshop jump specs", () => {
    assert.equal(woodRarityBorderVar(0), "var(--ttd-rarity-wood-0)");
    assert.equal(woodRarityBorderVar(5), "var(--ttd-rarity-wood-5)");
    assert.equal(classifyInventoryDisplayGroup(makeItem({ kind: "manual" })), "arts");
    assert.equal(classifyInventoryDisplayGroup(makeItem({ kind: "talisman" })), "talisman");
    assert.equal(resolveKindGroupActionTarget("talisman")?.jumpWindow, "talismans");
    assert.equal(resolveKindGroupActionTarget("herb")?.jumpWindow, "abode");

    const low = makeItem({ id: "t1", name: "Low", kind: "material", tier: 1, rarity: 1 });
    const high = makeItem({ id: "t2", name: "High", kind: "artifact", tier: 4, rarity: 1 });
    assert.equal(filterInventoryItems([low, high], "all", "tier")[0]?.id, "t2");
    assert.equal(filterInventoryItems([low, high], "all", "default")[0]?.id, "t2");
  });

  it("renders dark tile grids, workshop jump button, BG3 hero pane, and 2-col sockets", () => {
    const manual = makeItem({ id: "m1", name: "Bạch Kim Bí Điển", kind: "manual", qty: 1, rarity: 1 });
    const talisman = makeItem({ id: "t1", name: "Phá Cảnh Phù", kind: "talisman", qty: 2, rarity: 2 });

    const gridHtml = renderToStaticMarkup(
      createElement(InventoryKindGrid, {
        entries: [
          { item: manual, stackCount: 1, totalQty: 1 },
          { item: talisman, stackCount: 1, totalQty: 2 },
        ],
        selectedItemId: "m1",
        lang: "en",
        onSelectItem: () => undefined,
      }),
    );
    assert.ok(gridHtml.includes("inventory-group-arts"));
    assert.ok(gridHtml.includes("inventory-group-talisman"));
    assert.ok(gridHtml.includes("ttd-v1-tile"));
    assert.ok(gridHtml.includes("btn-inv-jump-talismans"));
    assert.ok(gridHtml.includes("Open Workshop"));
    assert.ok(gridHtml.includes("×2"));

    const detailHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: manual,
        equippedComparison: null,
        lang: "en",
        busy: false,
        canPawn: false,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.ok(detailHtml.includes("inventory-detail-pane"));
    assert.ok(detailHtml.includes("color-mix"));
    assert.ok(detailHtml.includes("item-card-footer") && detailHtml.includes("item-card-body-"));

    const stripHtml = renderToStaticMarkup(
      createElement(InventoryEquipmentStrip, {
        items: [{ ...manual, equipped: true, equipped_slot: "manual" }],
        selectedItemId: "m1",
        lang: "en",
        busyItemId: null,
        onSelectItem: () => undefined,
        onUnequipSlot: () => undefined,
      }),
    );
    assert.ok(stripHtml.includes("repeat(2, minmax(0, 1fr))"));
    assert.ok(stripHtml.includes("equip-slot-weapon") && stripHtml.includes("equip-slot-armour"));
  });
});

describe("Wave 20 Beasts & Colonies empty split, roster cards & honest summary", () => {
  it("computes honest summary counts, resolves insect icons, and filters beast search", () => {
    const beasts: BeastDto[] = [
      {
        entity_id: "b1",
        name: "Hỏa Phượng",
        species: "fire_phoenix",
        realm_index: 1,
        hatched: true,
        active_in_combat: true,
        is_natal: true,
        loyalty: 85,
      },
    ];
    const colonies: InsectColonyDto[] = [
      {
        colony_id: "c1",
        name: "Thiết Khải Swarm",
        species: "thiet_khai",
        population: 120,
        mode: "guard",
        deployed: true,
        stone_substitute: false,
        realm_index: 0,
      },
    ];
    const summary = computeBeastsSummary(beasts, colonies, 3, 2, 1);
    assert.equal(summary.beastCount, 1);
    assert.equal(summary.activeBeastCount, 1);
    assert.equal(summary.colonyCount, 1);
    assert.equal(summary.deployedColonyCount, 1);
    assert.equal(summary.natalBeastName, "Hỏa Phượng");
    assert.equal(summary.feedCoreCount, 3);
    assert.equal(filterBeastsByQuery(beasts, "hoa phuong").length, 1);
    assert.equal(resolveInsectIcon("thiet_khai"), "/assets/icons/insects/thiet_khai.png");
  });

  it("renders v1 BeastsEmptyState with cinnabar CTA and populated roster cards", () => {
    const emptyHtml = renderToStaticMarkup(
      createElement(BeastsEmptyState, {
        kind: "beasts",
        isWide: true,
        lang: "en",
        testId: "beasts-empty",
      }),
    );
    assert.ok(emptyHtml.includes("beasts-empty"));
    assert.ok(emptyHtml.includes("ttd-btn-commit"));
    assert.ok(emptyHtml.includes("Open Inventory ›"));
    assert.ok(emptyHtml.includes("Codex: Beasts ›"));
    assert.ok(emptyHtml.includes("divider_brass_filigree.png"));

    const beastCardHtml = renderToStaticMarkup(
      createElement(BeastRosterCard, {
        beast: {
          entity_id: "b1",
          name: "Bạch Hổ",
          species: "lynx_tiger",
          realm_index: 0,
          hatched: true,
          active_in_combat: true,
          is_natal: false,
          loyalty: 72,
        },
        selected: true,
        lang: "en",
        busy: false,
        onSelect: () => undefined,
        onToggleActive: () => undefined,
      }),
    );
    assert.ok(beastCardHtml.includes("beast-card-b1"));
    assert.ok(beastCardHtml.includes("Active"));
    assert.ok(beastCardHtml.includes("Recall"));

    const colonyCardHtml = renderToStaticMarkup(
      createElement(ColonyRosterCard, {
        colony: {
          colony_id: "c1",
          name: "Hàn Tàm",
          species: "han_tam",
          population: 88,
          mode: "breed",
          deployed: false,
          stone_substitute: false,
          realm_index: null,
        },
        index: 0,
        total: 2,
        selected: false,
        lang: "en",
        busy: false,
        onSelect: () => undefined,
        onMoveUp: () => undefined,
        onMoveDown: () => undefined,
      }),
    );
    assert.ok(colonyCardHtml.includes("colony-card-c1"));
    assert.ok(colonyCardHtml.includes("#1 Hàn Tàm"));
    assert.ok(colonyCardHtml.includes("Move Hàn Tàm up"));
  });
});
