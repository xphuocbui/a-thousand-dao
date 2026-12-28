/**
 * Wave 15 Stage S2c (`U10`) — v1->v2 Migrated UI Contract Suite:
 * Inventory Window Ordering/Filtering, Paperdoll Slots, PoE2-Style ItemCardView & Provenance Lore Escaping.
 *
 * Source v1 suites:
 * - `unit/ui/ui_inventory_window_test.gd`
 * - `unit/ui/ui_item_card_test.gd`
 * - `unit/ui/item_lore_tooltip_test.gd`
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
import type { ItemCardDto } from "@ttd/bridge-types";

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

const {
  INVENTORY_CATEGORIES,
  PAPERDOLL_SLOTS,
  buildItemComparisonRows,
  describeItemQuickValue,
  filterInventoryItems,
  findEquippedComparisonTarget,
  inferPaperdollSlotId,
} = await import("../src/ui/windows/inventory/inventory_helpers.js");
const {
  ARTIFACT_KINDS,
  NON_COMBAT_TALISMAN_TEMPLATES,
  canDiscardBoundArtifact,
  canPawnInventoryItem,
  classifySpecialInventoryItemHint,
  classifyUseTargetKind,
  computeInventoryExtraOffsets,
  extractInnateOwnedElements,
  findEquippedArtifactComparison,
  isCombatSlottableTalisman,
  isUsableInventoryItem,
  resolveSlotTalismanRecipeId,
  resolveTreasureUseSpec,
} = await import("../src/ui/windows/inventory/inventory_logic.js");
const { ItemCardView } = await import("../src/ui/components/ItemCardView.js");
const { InventoryDetailPane } = await import(
  "../src/ui/windows/inventory/InventoryDetailPane.js"
);
const { InventoryEquipmentStrip } = await import(
  "../src/ui/windows/inventory/InventoryEquipmentStrip.js"
);
const { extractMarkupLinks, parseMarkup, stripMarkup } = await import("../src/l10n/markup.js");
const { fold, toNfc } = await import("../src/l10n/text_norm.js");

function makeItem(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "i1",
    name: "Thanh Phong Phi Kiếm",
    kind: "artifact",
    template_id: "phi_kiem",
    element: "kim",
    grade: 2,
    rarity: 2,
    qty: 1,
    value_lt: 420,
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
    tier: null,
    attuned_way_id: null,
    ...overrides,
  } as ItemCardDto;
}

describe("U10.1: Inventory Categories, Paperdoll Slots, Filtering, Sorting & 200-Item Performance", () => {
  it("enforces fixed INVENTORY_CATEGORIES & PAPERDOLL_SLOTS order and verifies all disk icons", () => {
    assert.deepEqual(
      INVENTORY_CATEGORIES.map((c) => c.id),
      ["all", "artifact", "manual", "pill", "material", "talisman", "treasure"],
    );
    assert.deepEqual(
      PAPERDOLL_SLOTS.map((s) => s.id),
      ["weapon", "robe", "accessory", "relic", "talisman", "manual"],
    );
    for (const c of INVENTORY_CATEGORIES) {
      assert.ok(fs.existsSync(assetPath(c.iconUrl)), `Missing category icon: ${c.iconUrl}`);
    }
    for (const s of PAPERDOLL_SLOTS) {
      assert.ok(fs.existsSync(assetPath(s.placeholderIcon)), `Missing slot placeholder icon: ${s.placeholderIcon}`);
    }
  });

  it("filters strictly by exact kind allowlists, sorts by rarity/value/grade/name, and handles 200 items quickly", () => {
    const items: ItemCardDto[] = [
      makeItem({ id: "a1", name: "Phi Kiếm", kind: "artifact", rarity: 3, grade: 2, value_lt: 900 }),
      makeItem({ id: "m1", name: "Phụ Trợ Quyết", kind: "manual", rarity: 2, grade: 3, value_lt: 1200 }),
      makeItem({ id: "p1", name: "Tụ Khí Đan", kind: "pill", rarity: 1, grade: 1, value_lt: 80 }),
      makeItem({ id: "h1", name: "Linh Chi", kind: "herb", rarity: 1, grade: 1, value_lt: 60 }),
      makeItem({ id: "mat1", name: "Tinh Thiết", kind: "material", rarity: 0, grade: 0, value_lt: 30 }),
      makeItem({ id: "t1", name: "Hỏa Cầu Phù", kind: "talisman", template_id: "hoa_cau", rarity: 1, grade: 1, value_lt: 110 }),
      makeItem({ id: "tr1", name: "Linh Căn Quả", kind: "treasure", template_id: "linh_can_qua", rarity: 4, grade: 4, value_lt: 5000 }),
    ];

    assert.deepEqual(filterInventoryItems(items, "artifact", "rarity").map((x) => x.id), ["a1"]);
    assert.deepEqual(filterInventoryItems(items, "manual", "rarity").map((x) => x.id), ["m1"]);
    assert.deepEqual(filterInventoryItems(items, "pill", "rarity").map((x) => x.id), ["p1", "h1"]);
    assert.deepEqual(filterInventoryItems(items, "material", "rarity").map((x) => x.id), ["mat1"]);
    assert.deepEqual(filterInventoryItems(items, "talisman", "rarity").map((x) => x.id), ["t1"]);
    assert.deepEqual(filterInventoryItems(items, "treasure", "rarity").map((x) => x.id), ["tr1"]);

    assert.equal(filterInventoryItems(items, "all", "rarity")[0]?.id, "tr1");
    assert.equal(filterInventoryItems(items, "all", "value")[0]?.id, "tr1");
    assert.equal(filterInventoryItems(items, "all", "grade")[0]?.id, "tr1");
    assert.equal(filterInventoryItems(items, "all", "name")[0]?.name, "Hỏa Cầu Phù");

    // 200-item filter & sort budget (< 50 ms)
    const bigBag = Array.from({ length: 200 }, (_, idx) =>
      makeItem({
        id: `bulk_${idx}`,
        name: `Vật Phẩm ${idx}`,
        kind: idx % 3 === 0 ? "artifact" : idx % 3 === 1 ? "pill" : "material",
        rarity: idx % 5,
        grade: idx % 4,
        value_lt: idx * 17,
      }),
    );
    const t0 = performance.now();
    const res = filterInventoryItems(bigBag, "all", "rarity");
    const elapsed = performance.now() - t0;
    assert.equal(res.length, 200);
    assert.ok(elapsed < 50, `200-item inventory filter/sort took ${elapsed.toFixed(1)}ms (budget < 50ms)`);

    // Vietnamese diacritic-folded search parity
    assert.equal(fold("Thanh Phong Phi Kiếm").includes(fold("phi kiem")), true);
    assert.equal(fold("Đạo Bào Huyền Thiết").includes(fold("dao bao")), true);
    assert.equal(fold(toNfc("Tru\u0301c C\u01a1 \u0110an")), "truc co dan");
  });

  it("maps paperdoll slots, performs artifact-only comparison, and builds real combat comparison rows", () => {
    const eqSword = makeItem({ id: "eq_w", name: "Old Sword", kind: "artifact", equipped: true, equipped_slot: "weapon", grade: 1, rarity: 1, value_lt: 200, stat_labels: ["+10 ATK"] });
    const candSword = makeItem({ id: "cand_w", name: "New Sword", kind: "artifact", equipped: false, template_id: "phi_kiem", grade: 3, rarity: 3, value_lt: 1400, stat_labels: ["+35 ATK", "+12% Crit"] });
    const pill = makeItem({ id: "p_cmp", name: "Pill", kind: "pill", equipped: false });

    assert.equal(inferPaperdollSlotId(eqSword), "weapon");
    assert.equal(inferPaperdollSlotId(makeItem({ equipped_slot: "armor" })), "robe");
    assert.equal(inferPaperdollSlotId(makeItem({ equipped_slot: "ring" })), "accessory");
    assert.equal(inferPaperdollSlotId(makeItem({ equipped_slot: "natal" })), "relic");
    assert.equal(inferPaperdollSlotId(makeItem({ kind: "talisman" })), "talisman");
    assert.equal(inferPaperdollSlotId(makeItem({ kind: "manual" })), "manual");

    assert.equal(findEquippedComparisonTarget([eqSword, candSword], candSword)?.id, "eq_w");
    assert.equal(findEquippedComparisonTarget([eqSword, candSword], eqSword), null);
    assert.equal(findEquippedComparisonTarget([eqSword, pill], pill), null, "non-artifacts never compare against equipped gear");
    assert.equal(findEquippedArtifactComparison([eqSword, pill], pill, inferPaperdollSlotId), null);

    const rows = buildItemComparisonRows(eqSword, candSword, "en");
    assert.deepEqual(rows.map((r) => r.key), ["atk", "crit", "power", "matched_arts"]);
    assert.equal(rows[0]?.leftValue, 10);
    assert.equal(rows[0]?.rightValue, 35);
    assert.equal(describeItemQuickValue(candSword).includes("G3"), true);
  });
});

describe("U10.2: Inventory Action Logic — Treasures, Pawn, Discard, Talismans & Pagination", () => {
  it("resolves element/way/retired treasure targeting rules and 5-root linh_can_qua deepening", () => {
    assert.equal(classifyUseTargetKind({ id: "1", template_id: "linh_can_qua" }), "element");
    assert.equal(classifyUseTargetKind({ id: "2", template_id: "ngu_sac_linh_lo" }), "element");
    assert.equal(classifyUseTargetKind({ id: "3", template_id: "dia_mach_linh_tam" }), "element");
    assert.equal(classifyUseTargetKind({ id: "4", template_id: "dao_slip" }), "way");
    assert.equal(classifyUseTargetKind({ id: "5", template_id: "dao_an" }), "retired_relic");

    // Partial roots: linh_can_qua targets MISSING roots; ngu_sac_linh_lo targets OWNED roots; dia_mach_linh_tam accepts all 5
    const quaMissing = resolveTreasureUseSpec({ id: "q1", template_id: "linh_can_qua", attuned_way_id: null }, "", ["kim", "moc"]);
    assert.deepEqual(quaMissing.allowedElements.map((e) => e.id), ["thuy", "hoa", "tho"]);
    assert.equal(quaMissing.deepensWeakestRoot, false);
    assert.equal(quaMissing.effectiveTarget, "thuy");

    const quaFull = resolveTreasureUseSpec({ id: "q2", template_id: "linh_can_qua", attuned_way_id: null }, "", ["kim", "moc", "thuy", "hoa", "tho"]);
    assert.equal(quaFull.deepensWeakestRoot, true);
    assert.equal(quaFull.useDisabled, false);
    assert.equal(quaFull.effectiveTarget, null);

    const loSpec = resolveTreasureUseSpec({ id: "l1", template_id: "ngu_sac_linh_lo", attuned_way_id: null }, "moc", ["kim", "moc"]);
    assert.deepEqual(loSpec.allowedElements.map((e) => e.id), ["kim", "moc"]);
    assert.equal(loSpec.effectiveTarget, "moc");

    const veinSpec = resolveTreasureUseSpec({ id: "v1", template_id: "dia_mach_linh_tam", attuned_way_id: null }, "hoa", ["kim"]);
    assert.equal(veinSpec.allowedElements.length, 5);
    assert.equal(veinSpec.effectiveTarget, "hoa");

    // Attuned vs unattuned dao_slip and retired dao_an
    const slipAttuned = resolveTreasureUseSpec({ id: "s1", template_id: "dao_slip", attuned_way_id: "sword_way" }, "");
    assert.equal(slipAttuned.useTargetKind, "way");
    assert.equal(slipAttuned.attunedWayId, "sword_way");
    assert.equal(slipAttuned.useDisabled, false);

    const slipOpen = resolveTreasureUseSpec({ id: "s2", template_id: "dao_slip", attuned_way_id: null }, "");
    assert.equal(slipOpen.useTargetKind, null);
    assert.equal(slipOpen.useDisabled, false);

    const keepsake = resolveTreasureUseSpec({ id: "k1", template_id: "dao_an", attuned_way_id: null }, "");
    assert.equal(keepsake.useTargetKind, "retired_relic");
    assert.equal(keepsake.useDisabled, true);
  });

  it("enforces bound discard, pawn guards, special item hints, talisman slotting, and pagination offsets", () => {
    assert.equal(canDiscardBoundArtifact({ bound: true, kind: "artifact" }), true);
    assert.equal(canDiscardBoundArtifact({ bound: false, kind: "artifact" }), false);
    assert.equal(canDiscardBoundArtifact({ bound: true, kind: "pill" }), false);

    assert.equal(canPawnInventoryItem({ equipped: false, bound: false, reserved: false, consigned: false }), true);
    assert.equal(canPawnInventoryItem({ equipped: true, bound: false, reserved: false, consigned: false }), false);
    assert.equal(canPawnInventoryItem({ equipped: false, bound: true, reserved: false, consigned: false }), false);
    assert.equal(canPawnInventoryItem({ equipped: false, bound: false, reserved: true, consigned: false }), false);
    assert.equal(canPawnInventoryItem({ equipped: false, bound: false, reserved: false, consigned: true }), false);

    for (const nonCombat of NON_COMBAT_TALISMAN_TEMPLATES) {
      assert.equal(isCombatSlottableTalisman({ id: "t", kind: "talisman", template_id: nonCombat, is_phu_bao: false }), false);
    }
    assert.equal(isCombatSlottableTalisman({ id: "t", kind: "talisman", template_id: "hoa_cau", is_phu_bao: false }), true);
    assert.equal(isCombatSlottableTalisman({ id: "pb", kind: "phu_bao", template_id: null, is_phu_bao: true }), true);
    assert.equal(resolveSlotTalismanRecipeId({ id: "pb", template_id: null, is_phu_bao: true }), "phu_bao");

    assert.equal(classifySpecialInventoryItemHint({ id: "p", template_id: "truc_co_dan" }), "breakthrough");
    assert.equal(classifySpecialInventoryItemHint({ id: "p", template_id: "tay_mach_dan" }), "respec");
    assert.equal(classifySpecialInventoryItemHint({ id: "r", template_id: "dao_an" }), "keepsake");
    assert.equal(isUsableInventoryItem({ id: "p", kind: "pill", template_id: "tu_khi_dan" }), true);
    assert.equal(isUsableInventoryItem({ id: "p", kind: "pill", template_id: "truc_co_dan" }), false);

    assert.deepEqual(
      extractInnateOwnedElements([
        { key: "linh_can_hoa", total: 15, breakdown: { steps: [{ label: "dao_do_road", value: 15 }] } },
        { key: "linh_can_thuy", total: 50, breakdown: { steps: [{ label_key: "innate", value: 50 }] } },
      ]),
      ["thuy"],
    );
    assert.ok(ARTIFACT_KINDS.has("artifact") && ARTIFACT_KINDS.has("weapon") && ARTIFACT_KINDS.has("relic"));
    assert.deepEqual(computeInventoryExtraOffsets(200, 200), []);
    assert.deepEqual(computeInventoryExtraOffsets(550, 200), [200, 400]);
  });
});

describe("U10.3: ItemCardView, DetailPane, EquipmentStrip SSR & Provenance Lore Bracket Escaping", () => {
  it("renders Grade 0 vs Grade 3 ItemCardView with badges, rarity ribbons, element CB icons, and stat lines", () => {
    const g0 = makeItem({ id: "g0", name: "Iron Sword", grade: 0, rarity: 0, element: null, stat_labels: [] });
    const g0Html = renderToStaticMarkup(createElement(ItemCardView, { item: g0, lang: "en" }));
    assert.ok(g0Html.includes("Iron Sword") && g0Html.includes("Mortal") && g0Html.includes("G0"));
    assert.ok(g0Html.includes("Controlled"));

    const g3 = makeItem({
      id: "g3",
      name: "Rain-Calling Sword",
      grade: 3,
      rarity: 3,
      element: "thuy",
      equipped: true,
      equipped_slot: "weapon",
      bound: true,
      controlled: false,
      overflow: true,
      set_id: "bt_jade_set",
      stat_labels: ["+42 ATK", "+15% Sword Damage", "Unique: Lingering Afterimage"],
    });
    const g3Html = renderToStaticMarkup(createElement(ItemCardView, { item: g3, lang: "en", colorblind: true }));
    assert.ok(g3Html.includes("Rain-Calling Sword") && g3Html.includes("Earth") && g3Html.includes("G3"));
    assert.ok(g3Html.includes("Uncontrolled") && g3Html.includes("Overflow") && g3Html.includes("Equipped") && g3Html.includes("Bound"));
    assert.ok(g3Html.includes("Set") && g3Html.includes("+42 ATK") && g3Html.includes("Unique: Lingering Afterimage"));
    assert.ok(g3Html.includes("elem_thuy"), "element icon resolved onto item socket");
  });

  it("renders InventoryEquipmentStrip and InventoryDetailPane with FocusComparison and look-only disabling", () => {
    const eqW = makeItem({ id: "eq1", name: "Jade Sword", equipped: true, equipped_slot: "weapon", grade: 1, rarity: 1, value_lt: 250 });
    const extraW = makeItem({ id: "eq2", name: "Backup Blade", equipped: true, equipped_slot: "unslotted", overflow: true, grade: 2, rarity: 2, value_lt: 500 });
    const candW = makeItem({ id: "c1", name: "Azure Blade", equipped: false, grade: 3, rarity: 3, value_lt: 1100 });

    const stripHtml = renderToStaticMarkup(
      createElement(InventoryEquipmentStrip, {
        items: [eqW, extraW],
        selectedItemId: "eq1",
        lang: "en",
        locked: true,
        busyItemId: null,
        onSelectItem: () => undefined,
        onUnequipSlot: () => undefined,
      }),
    );
    assert.ok(stripHtml.includes("inventory-equipment-strip"));
    assert.ok(stripHtml.includes("equip-overflow-list") && stripHtml.includes("Backup Blade"));
    assert.ok(stripHtml.includes("equip-unslotted-warning"), "unslotted piece renders cinnabar warning");
    assert.ok(stripHtml.includes("disabled=\"\""), "locked equipment strip disables Unequip");

    const detailHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: candW,
        equippedComparison: eqW,
        lang: "en",
        busy: true,
        canPawn: true,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.ok(detailHtml.includes("inventory-focus-comparison"), "artifact selection renders FocusComparison");
    assert.ok(detailHtml.includes("Compare vs Equipped"));
    assert.ok(detailHtml.includes("disabled=\"\""), "busy/look-only disables action verbs");

    const boundArtHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: makeItem({ id: "b1", bound: true, kind: "artifact" }),
        equippedComparison: null,
        lang: "vi",
        busy: false,
        canPawn: true,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.ok(boundArtHtml.includes("btn-discard-bound-b1"));
    assert.equal(boundArtHtml.includes("btn-pawn-b1"), false, "bound artifact must not show Pawn button");
  });

  it("preserves literal brackets verbatim in parseMarkup/stripMarkup and verifies shipped EN/VI provenance lore", () => {
    const rawLore = "Stamped [Seal-IV] beside [b]unparsed[/b] and <script>x</script> tally.";
    const nodes = parseMarkup(rawLore);
    assert.equal(nodes.length, 1);
    assert.equal(nodes[0]?.kind, "text");
    assert.equal(stripMarkup(rawLore), rawLore, "literal brackets & HTML tags never eaten or misparsed");

    const rich = "[i]Forged for [[set_jade|Jade Vessel]] in [Year 12].[/i]";
    const richNodes = parseMarkup(rich);
    assert.equal(richNodes[0]?.kind, "italic");
    assert.deepEqual(extractMarkupLinks(richNodes), [{ kind: "link", key: "set_jade", shown: "Jade Vessel" }]);
    assert.equal(stripMarkup(rich), "Forged for Jade Vessel in [Year 12].");

    // Verify shipped EN & VI named-item provenance lore files parse cleanly without [MISSING:] sentinels
    const enNamed = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/data/l10n/en/items_named.json"), "utf8")) as {
      records: Record<string, { name?: string; lore?: string }>;
    };
    const viNamed = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/data/l10n/vi/items_named.json"), "utf8")) as {
      records: Record<string, { name?: string; lore?: string }>;
    };
    const enLoreIds = Object.entries(enNamed.records).filter(([, rec]) => (rec.lore ?? "").trim().length > 0);
    const viLoreIds = Object.entries(viNamed.records).filter(([, rec]) => (rec.lore ?? "").trim().length > 0);
    assert.ok(enLoreIds.length > 0 && viLoreIds.length > 0, "shipped named items provide EN and VI provenance lore");
    for (const [id, rec] of [...enLoreIds, ...viLoreIds]) {
      assert.equal(String(rec.lore).includes("[MISSING:"), false, `Lore for ${id} leaked [MISSING:]`);
    }
    const itemCardSrc = fs.readFileSync(path.join(SRC, "ui/components/ItemCardView.tsx"), "utf8");
    assert.equal(itemCardSrc.includes("dangerouslySetInnerHTML"), false, "ItemCardView must never use dangerouslySetInnerHTML");
  });
});
