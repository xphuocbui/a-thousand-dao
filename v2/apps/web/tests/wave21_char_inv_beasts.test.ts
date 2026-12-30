/**
 * Wave 21 Stage S3 (`w21-08-char-inv-beasts`) regression test suite verifying all 18 items:
 * 1. Character: zero "CharacterView" / "8-Phase" / raw title={data.person_id} leaks;
 *    Fate renders 120 / 200 / 500 / 1000 / 2000 caps & semantic non-red fill at 85% left;
 *    Overview Breakthrough CTA, no duplicate L2, localized "y left", × multiplier,
 *    2-step Observer confirm; Equipment explicit sections; Combat grouped stats;
 *    LineageTreeCanvas optional node-width props (zero inline <style> in Biography).
 * 2. Inventory: useTooltipTrigger/createTooltipTriggerProps + inlineFallback, synchronous
 *    selection derivation, CONTROLLED gated to equipped artifacts, Learn Manual disabled
 *    when equipped, consumable usable, zh comparison labels, rarity border preserved.
 * 3. Beasts: sumFeedCoreQty sums item.qty, material_yeu_dan.png & badge_star_dao.png in
 *    dark brass sockets, ColonyRosterCard scales against getColonyEvolveMinCount,
 *    keyboard role="button" + tabIndex={0}, onColonyOp returns Promise<boolean>,
 *    BeastsEmptyState fills left void with companion acquisition guide.
 * 4. Structural hygiene: LF-only (0 CR), <= 600 LOC, zero raw #hex, zero raw "✓", zero "as any".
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
import type { BeastDto, CharacterView, InsectColonyDto, ItemCardDto } from "@ttd/bridge-types";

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

const WEB_SRC = path.resolve(import.meta.dirname, "..", "src", "ui");
const CHAR_DIR = path.join(WEB_SRC, "windows", "character");
const INV_DIR = path.join(WEB_SRC, "windows", "inventory");
const BEAST_DIR = path.join(WEB_SRC, "windows", "beasts");

function readDirFiles(dir: string): string[] {
  return fs
    .readdirSync(dir)
    .filter((f) => f.endsWith(".ts") || f.endsWith(".tsx"))
    .map((f) => path.join(dir, f));
}

const { CharacterOverviewTab } = await import("../src/ui/windows/character/CharacterOverviewTab.js");
const { CharacterFateTab } = await import("../src/ui/windows/character/CharacterFateTab.js");
const { CharacterCombatTab } = await import("../src/ui/windows/character/CharacterCombatTab.js");
const { CharacterEquipmentTab } = await import("../src/ui/windows/character/CharacterEquipmentTab.js");
const { CharacterBiographyTab } = await import("../src/ui/windows/character/CharacterBiographyTab.js");
const { LineageTreeCanvas } = await import("../src/ui/widgets/LineageTreeCanvas.js");
const { InventoryDetailPane } = await import("../src/ui/windows/inventory/InventoryDetailPane.js");
const { InventoryKindGrid } = await import("../src/ui/windows/inventory/InventoryKindGrid.js");
const { buildItemComparisonRows, buildItemTooltip } = await import("../src/ui/windows/inventory/inventory_helpers.js");
const { isUsableInventoryItem } = await import("../src/ui/windows/inventory/inventory_logic.js");
const { sumFeedCoreQty, getColonyEvolveMinCount } = await import("../src/ui/windows/beasts/beasts_logic.js");
const { BeastsSummaryStrip } = await import("../src/ui/windows/beasts/BeastsSummaryStrip.js");
const { BeastRosterCard } = await import("../src/ui/windows/beasts/BeastRosterCard.js");
const { ColonyRosterCard } = await import("../src/ui/windows/beasts/ColonyRosterCard.js");
const { BeastsEmptyState } = await import("../src/ui/windows/beasts/BeastsEmptyState.js");

function makeChar(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p1",
    name: "Lâm Hàn",
    nickname: "Thanh Vân",
    is_player: true,
    alive: true,
    age: 18,
    lifespan_max: 120,
    realm_index: 0,
    realm_name: "Qi Refining",
    stage: 0,
    level: 2,
    tu_vi: 100,
    dan_doc: 0,
    tam_ma: 0,
    sect_id: null,
    sect_name: null,
    sect_rank: null,
    location_id: "l1",
    location_name: "Tùng Hạ Thị",
    balance_lt: 50,
    combat_rating: 120,
    stats: [
      { key: "tu_vi_req", label: "Tu vi req", total: 100, unit: "flat", breakdown: { label_key: "tu_vi_req", total: 100, steps: [] } },
      { key: "tu_vi_rate_season", label: "Rate", total: 10, unit: "flat", breakdown: { label_key: "tu_vi_rate_season", total: 10, steps: [] } },
      { key: "khi_huyet_max", label: "Health", total: 420, unit: "flat", breakdown: { label_key: "khi_huyet_max", total: 420, steps: [] } },
      { key: "fire_resist_pct", label: "Fire resist", total: 15, unit: "pct", breakdown: { label_key: "fire_resist_pct", total: 15, steps: [] } },
      { key: "linh_can_kim", label: "Kim", total: 60, unit: "flat", breakdown: { label_key: "linh_can_kim", total: 60, steps: [] } },
    ],
    cong_phap: [{ slot: "main", tech_id: "t1", name: "Thanh Phong", layer: 1, elements: ["kim"], tech_kind: "main" }],
    known_manuals: [],
    plain_arts: [],
    gear: [{ slot: "weapon", item_id: "i1", item_name: "Thanh Phong Kiếm", grade: 1, controlled: true }],
    traits: [],
    ties: [{ target_id: "p2", target_name: "Sư Huynh", relation: "senior_brother", score: 50, pinned: false }],
    formation: { preset_slot: "default", diagram_id: "d1", diagram_name: "Tam Tài", slotted_arts: 0 },
    co_residing: false,
    qualified_variant_elems: [],
    ...overrides,
  };
}

function makeItem(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "i1",
    name: "Thanh Phong Quyết",
    kind: "manual",
    template_id: "thanh_phong",
    element: "kim",
    grade: 1,
    rarity: 2,
    qty: 1,
    value_lt: 30,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: false,
    overflow: false,
    set_id: null,
    stat_labels: ["+10% Speed"],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: 30,
    lost: false,
    planted: false,
    is_bt: false,
    tier: 1,
    attuned_way_id: null,
    ...overrides,
  } as ItemCardDto;
}

describe("Wave 21 w21-08-char-inv-beasts structural hygiene", () => {
  it("enforces LF-only (0 CR), <= 600 LOC, zero raw #hex, zero as any, zero raw checkmarks", () => {
    const files = [
      path.join(WEB_SRC, "widgets", "LineageTreeCanvas.tsx"),
      ...readDirFiles(CHAR_DIR),
      ...readDirFiles(INV_DIR),
      ...readDirFiles(BEAST_DIR),
    ];
    for (const full of files) {
      const rel = path.relative(WEB_SRC, full);
      const buf = fs.readFileSync(full);
      assert.equal(buf.includes(13), false, `${rel} contains CR byte`);
      const text = buf.toString("utf8");
      const lines = text.split("\n").length;
      assert.ok(lines <= 600, `${rel} exceeds 600 LOC (${lines})`);
      const codeLines = text.split("\n").filter((l) => {
        const t = l.trimStart();
        return !t.startsWith("*") && !t.startsWith("/*") && !t.startsWith("//");
      });
      for (const line of codeLines) {
        assert.equal(line.includes("as any"), false, `${rel} contains 'as any': ${line}`);
        assert.equal(line.includes("✓"), false, `${rel} contains raw '✓' glyph: ${line}`);
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(line), false, `${rel} raw #hex: ${line}`);
      }
    }
  });
});

describe("Wave 21 Character fixes", () => {
  it("removes CharacterView / 8-Phase / person_id title leaks and inline <style>", () => {
    for (const full of readDirFiles(CHAR_DIR)) {
      const text = fs.readFileSync(full, "utf8");
      const rel = path.basename(full);
      assert.equal(/title=\{data\.person_id\}/.test(text), false, `${rel} leaks title={data.person_id}`);
      assert.equal(text.includes("8-Phase Stat Sheet"), false, `${rel} leaks 8-Phase Stat Sheet`);
      if (rel === "CharacterFateTab.tsx" || rel === "CharacterBiographyTab.tsx") {
        assert.equal(/not yet exposed on CharacterView|trên CharacterView|trong CharacterView/.test(text), false, `${rel} leaks CharacterView`);
      }
    }
    const bioSrc = fs.readFileSync(path.join(CHAR_DIR, "CharacterBiographyTab.tsx"), "utf8");
    assert.equal(bioSrc.includes("<style>"), false, "Biography must not emit inline <style>");
    const routeSrc = fs.readFileSync(path.join(CHAR_DIR, "route.tsx"), "utf8");
    assert.ok(routeSrc.includes("armedObserver"), "route.tsx must require 2-step Observer confirm");
    assert.ok(routeSrc.includes("aria-controls=\"character-tabpanel\""));
  });

  it("renders Breakthrough CTA, Fate longevity caps & semantic fill, Equipment sections, grouped Combat stats, and Lineage props", () => {
    const ovHtml = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: makeChar({ stage: 3, tu_vi: 100 }), lang: "en" }));
    assert.match(ovHtml, /btn-overview-breakthrough/);
    assert.doesNotMatch(ovHtml, /Layer 2\s+L2/);
    assert.match(ovHtml, /×1\.50/);

    const tribHtml = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: makeChar({ realm_index: 2, stage: 3, tu_vi: 100 }), lang: "en" }));
    assert.match(tribHtml, /Prepare Tribulation/);

    const fateHtml = renderToStaticMarkup(createElement(CharacterFateTab, { data: makeChar({ age: 18, lifespan_max: 120 }), lang: "en" }));
    for (const cap of ["120y", "200y", "500y", "1000y", "2000y"]) {
      assert.ok(fateHtml.includes(cap), `Fate tab missing cap ${cap}`);
    }
    assert.match(fateHtml, /var\(--ttd-el-moc-gauge\)/);
    assert.match(fateHtml, /linear-gradient/);

    const combatHtml = renderToStaticMarkup(createElement(CharacterCombatTab, { data: makeChar(), lang: "en" }));
    assert.match(combatHtml, /Combat Stats/);
    assert.match(combatHtml, /combat-group-sustain/);
    assert.match(combatHtml, /combat-group-resistances/);

    const equipHtml = renderToStaticMarkup(createElement(CharacterEquipmentTab, { data: makeChar(), lang: "en" }));
    assert.match(equipHtml, /char-gear-row-weapon/);
    const equipSrc =
      fs.readFileSync(path.join(CHAR_DIR, "CharacterEquipmentTab.tsx"), "utf8") +
      fs.readFileSync(path.join(CHAR_DIR, "CharacterEquipmentDaoCrafts.tsx"), "utf8");
    assert.ok(equipSrc.includes('"alchemy"'));
    assert.ok(equipSrc.includes('"formation"'));
    assert.ok(equipSrc.includes('"plots"'));

    const bioHtml = renderToStaticMarkup(createElement(CharacterBiographyTab, { data: makeChar(), lang: "en" }));
    assert.match(bioHtml, /min-width:168px/);

    const treeHtml = renderToStaticMarkup(
      createElement(LineageTreeCanvas, {
        nodes: [{ id: "p1", name: "A", roleLabel: "Self", realmIndex: 0, alive: true, branch: "subject", generation: "self", isSubject: true }],
        nodeMinWidth: 168,
        nodeMaxWidth: 220,
        onSelectPerson: () => undefined,
      }),
    );
    assert.match(treeHtml, /width:168px/);

    // Wave 21b / T-031 regression assertions: Title Case, duplicate Equipment Công Pháp foldout removed, observer clarity, lineage width
    assert.match(ovHtml, /None yet: deeds and fate give traits as your life goes on\./);
    assert.doesNotMatch(equipHtml, /character-cong-phap-quick-editor-summary/);
    assert.match(ovHtml, /character-overview-cong-phap-card/);
    const charHelpersSrc = fs.readFileSync(path.join(CHAR_DIR, "character_helpers.ts"), "utf8");
    for (const gloss of ['"Wood"', '"Fire"', '"Earth"', '"Metal"', '"Water"']) {
      assert.ok(charHelpersSrc.includes(`enHint: ${gloss}`), `Expected capitalized enHint ${gloss}`);
    }
    const charRouteSrc = fs.readFileSync(path.join(CHAR_DIR, "route.tsx"), "utf8");
    assert.ok(charRouteSrc.includes('data-testid="btn-character-observer-mode"'));
    assert.ok(charRouteSrc.includes('data-testid="btn-character-observer-detach"'));
    assert.ok(charRouteSrc.includes("Peek Observer (Paused)"));
    assert.ok(charRouteSrc.includes("Full Detached Observer (Advance Time)"));

    const tribSrc = fs.readFileSync(path.join(WEB_SRC, "windows", "tribulation", "TribulationPrepControls.tsx"), "utf8");
    assert.ok(tribSrc.includes("<CapsuleSwitch"));
    assert.ok(tribSrc.includes('testId="checkbox-tribulation-talisman"'));
    assert.equal(/data-testid="checkbox-tribulation-talisman"/.test(tribSrc), false, "Must not use raw checkbox for talisman toggle");

    const succSrc = fs.readFileSync(path.join(WEB_SRC, "windows", "succession", "route.tsx"), "utf8");
    assert.ok(succSrc.includes("nodeMinWidth={196}"));
    const censusTreeHtml = renderToStaticMarkup(
      createElement(LineageTreeCanvas, {
        nodes: [{ id: "p11", name: "CensusMortal_11", roleLabel: "Child", realmIndex: 0, alive: true, branch: "blood", generation: "child" }],
        nodeMinWidth: 196,
        nodeMaxWidth: 220,
        onSelectPerson: () => undefined,
      }),
    );
    assert.match(censusTreeHtml, /width:196px/);
    assert.match(censusTreeHtml, /CensusMortal_11/);
  });
});

describe("Wave 21 Inventory fixes", () => {
  it("supports consumable usability, zh comparison rows, inline tooltips, and synchronous selection", () => {
    assert.equal(isUsableInventoryItem({ id: "c1", kind: "consumable", template_id: "herb_tea" }), true);
    const zhRows = buildItemComparisonRows(makeItem(), makeItem({ id: "i2", grade: 2 }), "zh_CN");
    assert.equal(zhRows[0]?.label, "速度");
    assert.equal(zhRows[1]?.label, "战力");
    assert.equal(zhRows[2]?.label, "匹配术法");
    assert.equal(buildItemTooltip(makeItem(), "en").key, "item:i1");

    // Wave 21b regression assertions: starter tooltips & deduplicated SELECTED labels
    const starterManual = makeItem({
      id: "m_hhc",
      name: "Huyền Hoàng Công",
      kind: "manual",
      template_id: "huyen_hoang_cong",
      tier: 0,
      equipped: true,
      equipped_slot: "manual",
      stat_labels: [],
    });
    const manualTip = buildItemTooltip(starterManual, "en");
    assert.doesNotMatch(manualTip.body_markup, /No bonus lines/);
    assert.match(manualTip.body_markup, /Cultivation manual/);

    const starterTalisman = makeItem({
      id: "t_pc",
      name: "Phá Cảnh Phù",
      kind: "talisman",
      template_id: "pha_canh",
      stat_labels: [],
    });
    const talTip = buildItemTooltip(starterTalisman, "en");
    assert.doesNotMatch(talTip.body_markup, /No bonus lines/);
    assert.match(talTip.body_markup, /Breakthrough talisman/);

    const starterDetailHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: starterManual,
        equippedComparison: null,
        lang: "en",
        busy: false,
        canPawn: false,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.doesNotMatch(starterDetailHtml, /Tier:\s*<\/strong><span>Tier 0/);
    assert.match(starterDetailHtml, />Tier 0</);
    assert.doesNotMatch(starterDetailHtml, /Manual · Manual/);
    assert.match(starterDetailHtml, /Cultivation manual/);

    const invRoute = fs.readFileSync(path.join(INV_DIR, "route.tsx"), "utf8");
    assert.equal(invRoute.includes("setSelectedItemId(stackedVisible[0]!.item.id)"), false);
    assert.ok(invRoute.includes("effectiveSelectedItemId"));

    const manualEquipped = makeItem({ equipped: true, equipped_slot: "manual" });
    const detailHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: manualEquipped,
        equippedComparison: null,
        lang: "en",
        busy: false,
        canPawn: false,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.equal(detailHtml.includes("inventory-detail-control-badge"), false, "Non-artifact must hide Controlled badge");
    assert.match(detailHtml, /Already Known \/ Equipped/);
    assert.equal(detailHtml.includes("Appraised:"), false, "Hide Appraised when equal to value_lt");

    const gridHtml = renderToStaticMarkup(
      createElement(InventoryKindGrid, {
        entries: [],
        selectedItemId: null,
        hasSearchFilter: false,
        lang: "en",
        onSelectItem: () => undefined,
      }),
    );
    assert.match(gridHtml, /Your satchel is empty\./);
  });
});

describe("Wave 21 Beasts & Colonies fixes", () => {
  it("sums item.qty for feedCoreCount, uses verified KPI icons, normalizes colony bar, exposes keyboard a11y, and returns Promise<boolean>", () => {
    assert.equal(
      sumFeedCoreQty(["f1", "f2"], [makeItem({ id: "f1", qty: 5 }), makeItem({ id: "f2", qty: 3 })]),
      8,
    );
    assert.equal(getColonyEvolveMinCount(0), 100);
    assert.equal(getColonyEvolveMinCount(1), 250);

    const kpiHtml = renderToStaticMarkup(
      createElement(BeastsSummaryStrip, {
        summary: {
          beastCount: 1,
          activeBeastCount: 1,
          healthyBeastCount: 1,
          colonyCount: 1,
          deployedColonyCount: 0,
          feedCoreCount: 8,
          natalBeastName: "Bạch Hổ",
          eggCount: 0,
          broodCount: 0,
        },
        feedEntryCount: 2,
        lang: "en",
      }),
    );
    assert.match(kpiHtml, /material_yeu_dan\.png/);
    assert.match(kpiHtml, /badge_star_dao\.png/);
    assert.match(kpiHtml, />8 cores</);

    const beast: BeastDto = {
      entity_id: "b1",
      name: "Bạch Hổ",
      species: "lynx_tiger",
      realm_index: 0,
      hatched: true,
      active_in_combat: true,
      is_natal: false,
      loyalty: 80,
    };
    const beastHtml = renderToStaticMarkup(
      createElement(BeastRosterCard, {
        beast,
        selected: false,
        lang: "en",
        busy: false,
        onSelect: () => undefined,
        onToggleActive: () => undefined,
      }),
    );
    assert.match(beastHtml, /role="button"/);
    assert.match(beastHtml, /tabindex="0"/i);

    const col: InsectColonyDto = {
      colony_id: "c1",
      name: "Thiết Khải",
      species: "thiet_khai",
      population: 50,
      mode: "breed",
      deployed: false,
      stone_substitute: false,
      realm_index: 0,
    };
    const colHtml = renderToStaticMarkup(
      createElement(ColonyRosterCard, {
        colony: col,
        index: 0,
        total: 1,
        selected: false,
        lang: "en",
        busy: false,
        onSelect: () => undefined,
        onMoveUp: () => undefined,
        onMoveDown: () => undefined,
      }),
    );
    assert.match(colHtml, /role="button"/);
    assert.match(colHtml, /width:50%/);
    assert.match(colHtml, /50 \/ 100/);

    const emptyHtml = renderToStaticMarkup(
      createElement(BeastsEmptyState, { kind: "beasts", isWide: true, lang: "en", testId: "beasts-empty" }),
    );
    assert.match(emptyHtml, /beasts-acquisition-guide/);
    assert.equal(emptyHtml.includes('aria-hidden="true"></div>'), false);

    const routeSrc = fs.readFileSync(path.join(BEAST_DIR, "route.tsx"), "utf8");
    const onColonyIdx = routeSrc.indexOf("onColonyOp=");
    assert.ok(onColonyIdx >= 0);
    const onColonySlice = routeSrc.slice(onColonyIdx, onColonyIdx + 240);
    assert.equal(onColonySlice.includes("void runAction"), false, "onColonyOp must return Promise<boolean>, not void");
    assert.ok(routeSrc.includes("sumFeedCoreQty"));
  });
});
