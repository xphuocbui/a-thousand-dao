/**
 * Wave 25a — v1-vs-v2 UI/UX Parity Test Suite for:
 * 1. Rich BG3 `ItemCardView` (double-trim, rarity stars, hero_stats, Granted Arts/Wards/Reserve Aura,
 *    Unique Effects w/ Trade-off & Not yet active, Affixes w/ range_text, Set checklist/bonuses/story,
 *    Phù Bảo charge pips + role badge + resale cap note, Natal bond banner, Provenance & Lore).
 * 2. Real Combat Comparison (`ATK`, `DEF`, `Δ Power`, `before → after`, `matched_art_count`, colourblind badges).
 * 3. Global Item Hover Cards inside `TooltipLayer` (inline payload, registry resolution, synthesized `item:*`).
 * 4. Complete Inventory Window v1 parity (detail order, dynamic slots, UnslottedBadge, header metrics,
 *    multi-toggle chips, weight sort, search dimming, Consigned/Reserved notices, Natal bond-break warning,
 *    all 16 item verbs, Ctrl+C copy text, rarity 1..6 borders).
 * 5. Hygiene: <= 550 LOC, 0 CR, 0 `as any`, 0 `as unknown as`, 0 raw hex/rgb/hsl.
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
import type { ItemCardDto, TooltipView } from "@ttd/bridge-types";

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

const { registerItemCatalogDataForTest, resetItemCatalogForTest } = await import(
  "../src/ui/components/item_card_catalog.js"
);
const {
  computeItemCombatComparison,
  formatItemCopyText,
  parseCombatStatsFromItem,
  resolveTalismanRoleBadge,
} = await import("../src/ui/components/item_card_model.js");
const { ItemCardView } = await import("../src/ui/components/ItemCardView.js");
const { TooltipChain } = await import("../src/ui/tooltip/tooltip_chain.js");
const { TooltipLayer } = await import("../src/ui/tooltip/TooltipLayer.js");
const {
  buildItemCardTooltip,
  clearTooltipItemCardRegistry,
  registerTooltipItemCard,
  resolveTooltipItemCard,
  syncTooltipItemCardEpoch,
} = await import("../src/ui/tooltip/tooltip_item_card.js");
const {
  V1_INVENTORY_KIND_CHIPS,
  buildItemComparisonRows,
  classifyV1ChipKind,
  matchesInventorySearch,
  matchesVisibleKindChips,
  sortInventoryItems,
  woodRarityBorderVar,
} = await import("../src/ui/windows/inventory/inventory_helpers.js");
const {
  buildElementPreviewOptions,
  buildNatalBondBreakWarning,
  computeFittingSlotsForItem,
  deriveInventorySlotSummary,
} = await import("../src/ui/windows/inventory/inventory_slots.js");
const { InventoryDetailPane } = await import("../src/ui/windows/inventory/InventoryDetailPane.js");
const { InventoryHeaderBar } = await import("../src/ui/windows/inventory/InventoryHeaderBar.js");
const { InventoryKindGrid } = await import("../src/ui/windows/inventory/InventoryKindGrid.js");

function makeItem(overrides: Partial<ItemCardDto> & Record<string, unknown> = {}): ItemCardDto {
  return {
    id: "i1",
    name: "Mirror-Trace Flying Sword",
    kind: "artifact",
    template_id: "blade-mirror-trace-sword",
    element: "kim",
    grade: 3,
    rarity: 4,
    qty: 1,
    value_lt: 1200,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: ["+182 ATK", "+10% Attack [8%–12%]", "+7% Crit [5%–9%]"],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: true,
    fence_eligible: true,
    consign_eligible: true,
    charges: null,
    max_charges: null,
    appraised_lt: 1200,
    lost: false,
    planted: false,
    is_bt: false,
    tier: 2,
    is_combat_pill: false,
    ...overrides,
  } as ItemCardDto;
}

describe("Wave 25a.1 — Rich BG3 ItemCardView & Catalog Sub-Sections", () => {
  it("renders double-trim hero header, rarity star, hero_stats, cobalt affixes w/ range_text, Granted Arts/Wards/Reserve Aura, Unique Effects, Item Set checklist/story, Natal banner & Provenance/Lore", () => {
    resetItemCatalogForTest();
    registerItemCatalogDataForTest({
      namedJson: {
        named: [
          {
            id: "bt-glazed-frost-sword",
            name: "Glazed Frost Sword",
            base: "phi_kiem",
            grade: 3,
            element: "bang",
            unique: true,
            arts: [{ id: "art-frost-cut", name: "Glazed Frost Cut", rule: "Deals Ice Sword damage and applies Frost." }],
            wards: [{ id: "ward-frost-veil", name: "Frost Veil", rule: "Absorbs 120 incoming damage." }],
            reserve_arts: [{ id: "res-cold-aura", name: "Clear Glaze Aura", rule: "+8% Ice damage while in reserve." }],
            effects: [{ name: "Mirror Frost", rule: "Every 3rd cut chills the target.", closes: "-10% Fire resistance", not_run: true }],
          },
        ],
      },
      setsJson: {
        sets: [
          {
            id: "bt-clear-glaze",
            name: "Clear Glaze",
            pieces: ["bt-glazed-frost-sword", "bt-frost-star-ring", "bt-ink-frost-robe"],
            bonuses: [
              { pieces: 2, modifiers: [{ key: "crit_chance_pct", value: 4 }] },
              { pieces: 3, effect: "Every Fifth a Star" },
            ],
            story: "The sword and ring are the Keeper's gifts at Core Formation.",
          },
        ],
      },
      artifactsJson: {
        grades: [{ rank: 3, power_mult: 2.2 }],
        tiers: [{ realm: "luyen_khi", name: "Pháp khí", power_scale: 1 }, { realm: "truc_co", name: "Pháp bảo", power_scale: 10 }],
        bases: [{ id: "phi_kiem", name: "Phi Kiếm", damage_type: "Physical", attack: 30, defense: 0, weight: 25 }],
      },
      locale: "en",
      l10nDomains: {
        items_named: {
          records: {
            "bt-glazed-frost-sword": {
              name: "Glazed Frost Sword",
              provenance: "Băng Tâm Các · Keeper's Heirloom",
              lore: "Cut from river-bottom quartz that rings cold in summer.",
            },
          },
        },
      },
    });

    const wornRing = makeItem({ id: "i_ring", template_id: "bt-frost-star-ring", name: "Frost Star Ring", equipped: true, equipped_slot: "ring" });
    const sword = makeItem({
      id: "i_frost",
      name: "Glazed Frost Sword",
      template_id: "bt-glazed-frost-sword",
      element: "bang",
      rarity: 5,
      is_natal: true,
      equipped: true,
      equipped_slot: "weapon",
      set_id: "bt-clear-glaze",
      stat_labels: ["+18% Sword Damage [12%–20%]"],
      natal_seasons: 14,
      natal_bonus_pct: 7.5,
      natal_paused: false,
    });

    const html = renderToStaticMarkup(
      createElement(ItemCardView, {
        item: sword,
        lang: "en",
        wornItems: [wornRing, sword],
      }),
    );

    assert.ok(html.includes('data-double-trim="true"'), "rarity>=4/unique renders double-trim border");
    assert.ok(html.includes('data-testid="item-rarity-star-i_frost"'), "renders sym_rarity_star");
    assert.ok(html.includes('data-testid="item-hero-stats-i_frost"'), "renders BG3 hero_stats callout");
    assert.ok(html.includes('data-testid="item-natal-bond-banner"') && html.includes("3y 2s") && html.includes("+7.5% ATK/DEF"));
    assert.ok(html.includes("[12%–20%]") && html.includes("var(--ttd-player-paper)"), "renders cobalt affix with range_text");
    assert.ok(html.includes('data-testid="item-grant-card-art"') && html.includes("Glazed Frost Cut"));
    assert.ok(html.includes('data-testid="item-grant-card-ward"') && html.includes("Frost Veil"));
    assert.ok(html.includes('data-testid="item-grant-card-reserve_art"') && html.includes("Clear Glaze Aura"));
    assert.ok(html.includes('data-testid="item-unique-effect-card"') && html.includes("Trade-off:") && html.includes("-10% Fire resistance"));
    assert.ok(html.includes('data-testid="item-effect-not-active-pill"') && html.includes("Not yet active"));
    assert.ok(html.includes('data-testid="item-set-pieces"') && html.includes("✓") && html.includes("○"));
    assert.ok(html.includes("Clear Glaze (2/3)") && html.includes("(2)") && html.includes("(3)") && html.includes("Every Fifth a Star"));
    assert.ok(html.includes('data-testid="item-set-story"'));
    assert.ok(html.includes('data-testid="item-card-provenance"') && html.includes("Băng Tâm Các"));
    assert.ok(html.includes('data-testid="item-card-lore"') && html.includes("river-bottom quartz"));
    resetItemCatalogForTest();
  });

  it("renders Phù Bảo charge pips (● ● ○ 2/3), exact cross-screen talisman role badge (never 'used automatically'), and resale cap note", () => {
    const pb = makeItem({
      id: "pb1",
      name: "Crimson Sword Phù Bảo",
      kind: "talisman",
      template_id: "phu_bao",
      is_phu_bao: true,
      rarity: 4,
      value_lt: 900,
      charges: 2,
      max_charges: 3,
      stat_labels: [],
    });
    const html = renderToStaticMarkup(createElement(ItemCardView, { item: pb, lang: "en", isSlottedTalisman: true }));
    assert.ok(html.includes("● ● ○"), "renders charge pips glyphs");
    assert.ok(html.includes("2/3"), "renders charge count");
    assert.ok(html.includes("Slotted · Safety Latch"), "renders slotted safety latch role badge");
    assert.ok(html.includes("67%"), "renders capped resale percentage note");
    assert.equal(html.toLowerCase().includes("used automatically"), false, "never prints 'used automatically'");
    assert.equal(resolveTalismanRoleBadge(pb, "en", false)?.includes("Unslotted"), true);
  });

  it("computes real combat comparisons (ATK, DEF, Δ Power, before → after, matched_art_count) instead of generic metadata", () => {
    const equipped = makeItem({
      id: "eq_old",
      name: "Iron Flying Sword",
      equipped: true,
      equipped_slot: "weapon",
      grade: 1,
      rarity: 1,
      stat_labels: ["+40 ATK", "+10 DEF"],
    });
    const candidate = makeItem({
      id: "cand_new",
      name: "Azure Sword",
      equipped: false,
      grade: 3,
      rarity: 4,
      stat_labels: ["+95 ATK", "+5 DEF", "+12% Sword Crit"],
    });
    const cmp = computeItemCombatComparison(equipped, candidate, "en");
    assert.equal(cmp.againstName, "Iron Flying Sword");
    assert.equal(cmp.rows.find((r) => r.key === "atk")?.delta, 55);
    assert.equal(cmp.rows.find((r) => r.key === "def")?.delta, -5);
    assert.ok(cmp.deltaPower > 0 && cmp.afterPower > cmp.beforePower);
    assert.ok(cmp.matchedArtCount >= 1);

    const metricRows = buildItemComparisonRows(equipped, candidate, "en");
    const keys = metricRows.map((r) => r.key);
    assert.ok(keys.includes("atk") && keys.includes("def") && keys.includes("power") && keys.includes("matched_arts"));
    assert.equal(keys.includes("rarity"), false, "must NOT compare generic rarity metadata");
    assert.equal(keys.includes("grade"), false, "must NOT compare generic grade metadata");
  });
});

describe("Wave 25a.2 — Global Item Hover Cards in TooltipLayer", () => {
  const renderTooltip = (view: TooltipView): string => {
    const chain = new TooltipChain<TooltipView>();
    chain.openKeyboard(view.key, view);
    return renderToStaticMarkup(
      createElement(TooltipLayer, {
        chain,
        version: chain.version,
        anchor: { x: 200, y: 180 },
        portal: false,
        onPointerLevelChange: () => undefined,
        onPressWord: () => undefined,
        onLevelClick: () => undefined,
        onCloseTop: () => undefined,
        onCloseAll: () => undefined,
        onOpenWiki: () => undefined,
      }),
    );
  };

  it("renders rich BG3 ItemCardView + equipped comparison inside TooltipLayer for explicit payload, registry key, and synthesized item:* key", () => {
    clearTooltipItemCardRegistry();
    const eq = makeItem({ id: "eq_1", name: "Old Blade", equipped: true, equipped_slot: "weapon", stat_labels: ["+30 ATK"] });
    const cand = makeItem({ id: "cand_1", name: "Sky-Splitting Blade", rarity: 4, stat_labels: ["+85 ATK", "+10% Crit"] });

    // 1. Explicit item_card payload from buildItemCardTooltip
    const richView = buildItemCardTooltip(cand, "en", { equippedComparison: eq });
    const html1 = renderTooltip(richView);
    assert.ok(html1.includes('data-item-card="true"'));
    assert.ok(html1.includes('data-testid="tooltip-item-card-0"'));
    assert.ok(html1.includes('data-testid="item-card-compare-strip"'));
    assert.ok(html1.includes("Old Blade") && html1.includes("Δ Power"));

    // 2. Wire-only TooltipView resolved via global item hover registry
    registerTooltipItemCard({ item: cand, equippedComparison: eq, lang: "en" });
    const wireView: TooltipView = {
      key: "item:cand_1",
      title: "Sky-Splitting Blade",
      subtitle: "Heaven · Artifact · G3",
      body_markup: "+85 ATK",
      breakdown: null,
      wiki_slug: "item/cand_1",
    };
    const html2 = renderTooltip(wireView);
    assert.ok(html2.includes('data-testid="tooltip-item-card-0"') && html2.includes("Old Blade"));

    // 3. Unregistered plain item:* wire TooltipView must NOT be hijacked into a synthesized BG3 card (Audit 3 CRITICAL #3)
    clearTooltipItemCardRegistry();
    const synthView: TooltipView = {
      key: "item:blade-rain-calling-sword",
      title: "Rain-Calling Sword",
      subtitle: "Earth · Artifact · G3",
      body_markup: "+60 ATK · +15% Sword Damage",
      breakdown: null,
      wiki_slug: "item/blade-rain-calling-sword",
    };
    const html3 = renderTooltip(synthView);
    assert.equal(html3.includes('data-item-card="true"'), false);
    assert.ok(html3.includes('data-testid="tooltip-header-0"') && html3.includes("Rain-Calling Sword"));

    // 4. Non-item tooltips remain standard parchment tooltips
    const provHtml = renderTooltip({
      key: "v12",
      title: "Qingzhou",
      subtitle: "Province",
      body_markup: "Fertile river valley.",
      breakdown: null,
      wiki_slug: "v12",
    });
    assert.equal(provHtml.includes('data-item-card="true"'), false);
    assert.ok(provHtml.includes('data-testid="tooltip-header-0"'));
  });
});

describe("Wave 25a.3 — Inventory Window v1 Parity", () => {
  it("enforces v1 InventoryDetailPane section order (Header -> Compare -> Verbs -> Body -> Footer) & renders Consigned / Reserved / all verbs", () => {
    const eq = makeItem({ id: "eq_w", name: "Old Sword", equipped: true, equipped_slot: "weapon", stat_labels: ["+20 ATK"] });
    const cand = makeItem({ id: "cand_w", name: "Heavenly Sword", rarity: 4, stat_labels: ["+70 ATK"] });
    const summary = deriveInventorySlotSummary([eq, cand]);

    const html = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: cand,
        slotSummary: summary,
        equippedComparison: eq,
        lang: "en",
        busy: false,
        canPawn: true,
        onAction: () => undefined,
        onCopyText: () => undefined,
        onClose: () => undefined,
      }),
    );

    const idxHeader = html.indexOf('data-testid="inventory-detail-section-header"');
    const idxCompare = html.indexOf('data-testid="inventory-detail-section-compare"');
    const idxVerbs = html.indexOf('data-testid="inventory-detail-section-verbs"');
    const idxBody = html.indexOf('data-testid="inventory-detail-section-body"');
    const idxFooter = html.indexOf('data-testid="inventory-detail-section-footer"');
    assert.ok(idxHeader > 0 && idxHeader < idxCompare && idxCompare < idxVerbs && idxVerbs < idxBody && idxBody < idxFooter, "must strictly match Header -> Compare -> Verbs -> Body -> Footer");
    assert.ok(html.includes("btn-attune-natal-cand_w") && html.includes("btn-upgrade-temper-cand_w") && html.includes("btn-copy-item-text"));

    // Consigned notice hides verbs; Reserved Sealing renders lock banner
    const consignedHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: makeItem({ id: "lot1", consigned: true }),
        equippedComparison: null,
        lang: "en",
        busy: false,
        canPawn: true,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.ok(consignedHtml.includes('data-testid="inventory-consigned-notice"'));
    assert.equal(consignedHtml.includes("btn-pawn-lot1"), false);

    const reservedHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: makeItem({ id: "res1", reserved: true }),
        equippedComparison: null,
        lang: "en",
        busy: false,
        canPawn: true,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.ok(reservedHtml.includes('data-testid="inventory-reserved-sealing-badge"'));

    // Special kind verbs: Blueprint, Talisman Pattern, Beast Egg, Insect Brood
    for (const [item, expectedBtn] of [
      [makeItem({ id: "bp1", kind: "artifact_blueprint", name: "Sword Blueprint" }), "btn-learn-blueprint-bp1"],
      [makeItem({ id: "tp1", kind: "talisman_pattern", name: "Fire Pattern" }), "btn-learn-pattern-tp1"],
      [makeItem({ id: "eg1", kind: "beast_egg", name: "Crane Egg" }), "btn-hatch-beast-eg1"],
      [makeItem({ id: "br1", kind: "insect_brood", name: "Jade Brood" }), "btn-hatch-insect-br1"],
    ] as const) {
      const h = renderToStaticMarkup(
        createElement(InventoryDetailPane, {
          item,
          equippedComparison: null,
          lang: "en",
          busy: false,
          canPawn: true,
          onAction: () => undefined,
          onClose: () => undefined,
        }),
      );
      assert.ok(h.includes(expectedBtn), `expected verb ${expectedBtn} for kind ${item.kind}`);
    }
  });

  it("supports dynamic slots, Slot Chooser, Natal bond-break warning, header counts, multi-toggle chips, weight sort, search dimming, Ctrl+C copy & rarity 1..6", () => {
    const natalSword = makeItem({ id: "nat1", name: "Natal Blade", equipped: true, equipped_slot: "weapon", is_natal: true });
    const robe = makeItem({ id: "arm1", name: "Jade Robe", equipped: true, equipped_slot: "armour" });
    const ring1 = makeItem({ id: "r1", name: "Ring A", equipped: true, equipped_slot: "ring" });
    const extra1 = makeItem({ id: "ex1", name: "Extra Bell", equipped: true, equipped_slot: "extra" });
    const unslotted = makeItem({ id: "un1", name: "Overflow Mirror", equipped: true, equipped_slot: "unslotted", overflow: true });
    const consigned = makeItem({ id: "c1", name: "Auction Jade", consigned: true });
    const newSword = makeItem({ id: "sw2", name: "Replacement Blade", equipped: false, kind: "artifact" });

    const summary = deriveInventorySlotSummary([natalSword, robe, ring1, extra1, unslotted, consigned]);
    assert.equal(summary.baseUsed, 3);
    assert.equal(summary.baseTotal, 5);
    assert.equal(summary.extraUsed, 1);
    assert.equal(summary.extraLimit, 1);
    assert.equal(summary.unslottedCount, 1);
    assert.equal(summary.consignedCount, 1);
    assert.deepEqual(summary.slots.map((s) => `${s.slot}:${s.size}`), ["weapon:1", "armour:1", "ring:2", "necklace:1", "extra:1"]);

    // Slot Chooser detects Natal displacement and emits exact Natal bond-break warning
    const slotOpts = computeFittingSlotsForItem(newSword, summary, "en");
    const weaponOpt = slotOpts.find((o) => o.slotKey === "weapon");
    assert.equal(weaponOpt?.occupiedBy?.id, "nat1");
    assert.equal(weaponOpt?.displacesNatal, true);
    const warn = buildNatalBondBreakWarning("Natal Blade", "Replacement Blade", { seasons: 8, bonusPct: 6.0, paused: false }, "en");
    assert.ok(warn.includes("Natal Treasure bond") && warn.includes("2 yr") && warn.includes("+6% ATK/DEF"));

    const elOpts = buildElementPreviewOptions({ id: "q1", template_id: "linh_can_qua" }, [{ id: "hoa", en: "Fire (Hỏa)", vi: "Hỏa", zh: "火" }], "en");
    assert.ok(elOpts[0]?.previewLine.includes("Awaken missing"));

    // Header renders base/extra, consigned_count, UnslottedBadge, weight sort & multi-toggle chips
    const headerHtml = renderToStaticMarkup(
      createElement(InventoryHeaderBar, {
        balanceLt: 1240,
        totalItems: 6,
        pillsAndHerbsCount: 2,
        slotSummary: summary,
        searchInputRef: { current: null },
        searchMatchCount: 2,
        visiblePoolCount: 6,
        hideNonMatches: false,
        sortMode: "weight",
        presentChips: V1_INVENTORY_KIND_CHIPS,
        hiddenKinds: new Set(["herb"]),
        lang: "en",
        onSearchChange: () => undefined,
        onToggleHideNonMatches: () => undefined,
        onChangeSortMode: () => undefined,
        onShowAllChips: () => undefined,
        onToggleChip: () => undefined,
      }),
    );
    assert.ok(headerHtml.includes("3/5 base") && headerHtml.includes("1/1 extra"));
    assert.ok(headerHtml.includes('data-testid="inventory-consigned-count"') && headerHtml.includes("Consigned: 1"));
    assert.ok(headerHtml.includes('data-testid="inventory-unslotted-badge"') && headerHtml.includes("1 unslotted"));
    assert.ok(headerHtml.includes('value="weight"') && headerHtml.includes("inventory-cat-artifact_blueprint") && headerHtml.includes("inventory-cat-beast_egg"));

    // Multi-toggle hiding & search dimming
    assert.equal(classifyV1ChipKind(makeItem({ kind: "artifact_blueprint" })), "artifact_blueprint");
    assert.equal(classifyV1ChipKind(makeItem({ kind: "talisman_pattern" })), "talisman_pattern");
    assert.equal(classifyV1ChipKind(makeItem({ kind: "beast_egg" })), "beast_egg");
    assert.equal(classifyV1ChipKind(makeItem({ kind: "insect_brood" })), "insect_brood");
    assert.equal(matchesVisibleKindChips(makeItem({ kind: "herb" }), new Set(["herb"])), false);
    assert.equal(matchesInventorySearch(makeItem({ name: "Thanh Phong Phi Kiếm" }), "phi kiem", "vi"), true);

    const gridHtml = renderToStaticMarkup(
      createElement(InventoryKindGrid, {
        entries: [
          { item: natalSword, stackCount: 1, totalQty: 1 },
          { item: robe, stackCount: 1, totalQty: 1 },
        ],
        searchMatchedIds: new Set(["nat1"]),
        selectedItemId: "nat1",
        lang: "en",
        onSelectItem: () => undefined,
      }),
    );
    assert.ok(gridHtml.includes('data-search-match="true"') && gridHtml.includes('data-search-match="false"') && gridHtml.includes("opacity:0.45"));

    // Weight sort (v1 ascending: lightest first) & Ctrl+C copy text & rarity 1..6 borders
    const heavy = makeItem({ id: "h", kind: "artifact", weight: 5.0 });
    const light = makeItem({ id: "l", kind: "pill", weight: 0.1 });
    assert.deepEqual(sortInventoryItems([heavy, light], "weight").map((x) => x.id), ["l", "h"]);
    const copyText = formatItemCopyText(natalSword, "en");
    assert.ok(copyText.includes("Natal Blade") && copyText.includes("LT"));
    assert.equal(woodRarityBorderVar(1), "var(--ttd-rarity-wood-1)");
    assert.equal(woodRarityBorderVar(5), "var(--ttd-rarity-wood-5)");
    assert.equal(woodRarityBorderVar(6), "var(--ttd-rarity-wood-6, var(--ttd-gold-underline))");
  });

  it("enforces Wave 27W-2 fixes: no fake ATK/DEF on explicit 0, tooltip epoch reset & no tpl clobber, serverCounts, extra slot purity, look-only & focus guards", () => {
    // 1. Explicit attack: 0, defense: 0 must NOT synthesize fallback ATK/DEF
    const zeroGear = makeItem({ id: "zg", kind: "weapon", attack: 0, defense: 0, stat_labels: [] });
    const zeroStats = parseCombatStatsFromItem(zeroGear, "en");
    assert.equal(zeroStats.atk, 0);
    assert.equal(zeroStats.def, 0);

    // 2. Tooltip registry clears on epoch change and does not clobber item:<tpl> across instances
    clearTooltipItemCardRegistry();
    syncTooltipItemCardEpoch(1);
    const instA = makeItem({ id: "inst_a", template_id: "shared_sword", name: "First Sword" });
    const instB = makeItem({ id: "inst_b", template_id: "shared_sword", name: "Second Sword" });
    registerTooltipItemCard({ item: instA, lang: "en" });
    registerTooltipItemCard({ item: instB, lang: "en" });
    const makeStubView = (key: string): TooltipView => ({
      key,
      title: "t",
      subtitle: null,
      body_markup: "",
      breakdown: null,
      wiki_slug: null,
    });
    assert.equal(resolveTooltipItemCard(makeStubView("item:shared_sword"))?.item.id, "inst_a");
    assert.equal(resolveTooltipItemCard(makeStubView("item:inst_b"))?.item.id, "inst_b");
    syncTooltipItemCardEpoch(2);
    assert.equal(resolveTooltipItemCard(makeStubView("item:inst_a")), null);
    assert.equal(resolveTooltipItemCard(makeStubView("item:inst_b")), null);

    // 3. ItemCardView with disableTooltip does not register into tooltip registry
    const noTipItem = makeItem({ id: "no_tip_1", template_id: "no_tip_tpl", name: "Silent Card" });
    renderToStaticMarkup(createElement(ItemCardView, { item: noTipItem, lang: "en", disableTooltip: true }));
    assert.equal(resolveTooltipItemCard(makeStubView("item:no_tip_1")), null);

    // 4. Server slot counts & extra-only slot options for relics/bells
    const bell = makeItem({ id: "bell_1", kind: "relic", name: "Copper Bell", template_id: "copper_bell" });
    const serverSummary = deriveInventorySlotSummary([bell], undefined, undefined, {
      baseUsed: 4,
      baseTotal: 5,
      extraUsed: 2,
      extraLimit: 3,
      unslottedCount: 1,
      consignedCount: 2,
    });
    assert.equal(serverSummary.baseUsed, 4);
    assert.equal(serverSummary.extraUsed, 2);
    assert.equal(serverSummary.extraLimit, 3);
    assert.equal(serverSummary.unslottedCount, 1);
    assert.equal(serverSummary.consignedCount, 2);
    assert.deepEqual(computeFittingSlotsForItem(bell, serverSummary, "en").map((o) => o.slotKey), ["extra"]);

    // 5. Look-only lock keeps navigation verbs enabled while disabling mutation verbs; <50% focus disables attune/hatch
    const egg = makeItem({ id: "egg_locked", kind: "beast_egg", name: "Spirit Egg" });
    const lockedEggHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: egg,
        equippedComparison: null,
        lang: "en",
        busy: false,
        locked: false,
        focusYieldPct: 40,
        canPawn: false,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.match(lockedEggHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-hatch-beast-egg_locked"/);

    const artLockedHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: makeItem({ id: "art_nav", kind: "artifact", name: "Nav Sword" }),
        equippedComparison: null,
        lang: "en",
        busy: false,
        locked: true,
        canPawn: true,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.match(artLockedHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-equip-art_nav"/);
    assert.doesNotMatch(artLockedHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-upgrade-temper-art_nav"/);
  });
});

describe("Wave 25a.4 — Hygiene Gate (<= 550 LOC, LF only, 0 as any, 0 raw colors)", () => {
  it("enforces strict size, LF, type-safety, and token-only hygiene on all modified/created files", () => {
    const files = [
      "ui/components/ItemCardView.tsx",
      "ui/components/item_card_catalog.ts",
      "ui/components/item_card_compare.ts",
      "ui/components/item_card_model.ts",
      "ui/components/item_card_header_compare.tsx",
      "ui/components/item_card_sections.tsx",
      "ui/components/FocusComparison.tsx",
      "ui/tooltip/TooltipLayer.tsx",
      "ui/tooltip/TooltipLockRing.tsx",
      "ui/tooltip/TooltipItemCardBody.tsx",
      "ui/tooltip/tooltip_item_card.ts",
      "ui/tooltip/use_tooltip_trigger.ts",
      "ui/windows/inventory/route.tsx",
      "ui/windows/inventory/InventoryHeaderBar.tsx",
      "ui/windows/inventory/InventoryDetailPane.tsx",
      "ui/windows/inventory/InventoryDetailVerbs.tsx",
      "ui/windows/inventory/InventoryVerbChoosers.tsx",
      "ui/windows/inventory/InventoryEquipmentStrip.tsx",
      "ui/windows/inventory/InventoryKindGrid.tsx",
      "ui/windows/inventory/inventory_actions.ts",
      "ui/windows/inventory/inventory_helpers.ts",
      "ui/windows/inventory/inventory_slots.ts",
    ];
    for (const rel of files) {
      const full = path.join(SRC, rel);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must be LF-only (0 CR bytes)`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 550, `${rel} has ${loc} LOC (must be <= 550)`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must have 0 'as any'`);
      assert.equal(/\bas\s+unknown\s+as\b/.test(text), false, `${rel} must have 0 'as unknown as'`);
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(text), false, `${rel} must have 0 raw hex literals`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(text), false, `${rel} must have 0 raw rgb/hsl literals`);
      assert.equal(/\bdangerouslySetInnerHTML\s*=/.test(text), false, `${rel} must never use dangerouslySetInnerHTML`);
    }
    assert.ok(fs.existsSync(path.join(REPO_ROOT, "assets/data/items_named.json")));
  });
});
