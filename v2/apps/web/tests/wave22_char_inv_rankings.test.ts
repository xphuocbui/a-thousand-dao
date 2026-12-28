/**
 * Wave 22 Lane `w22-w3-char-inv-rankings` regression suite:
 * - W22-WEB-P1-07: Character Overview `CÔNG PHÁP` / `功法` card `flex: "1 0 auto"`, `minHeight >= 112`,
 *   and name/empty label `flexShrink: 0` + `minHeight: 16` (no 5px vertical clip).
 * - W22-WEB-P1-08: Inventory `zh_CN` category tabs & paperdoll slots (`Manual` -> `功法`, never `手动`),
 *   `localizeEquippedSlot` parity across `en`/`vi`/`zh_CN`, and `InventoryDetailPane` footer dedup.
 * - W22-WEB-P1-09: Rankings row portraits drop `loading="lazy"` for `decoding="sync"` and warm top 20 URLs.
 * - W22-WEB-P1-06 (slice): Disabled `<button>` tooltip spreads wrapped in non-disabled `<span>` across
 *   `CharacterCombatTab.tsx`, `CharacterEquipmentTab.tsx`, and `InventoryEquipmentStrip.tsx`.
 * - Hygiene: strict LF (`0` CR), `<= 600` LOC, `0` `as any`, `0` raw `#hex`/`rgb()`/`hsl()`, `0` `three`.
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
import type { CharacterView, ItemCardDto } from "@ttd/bridge-types";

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
  "ui/windows/character/character_styles.ts",
  "ui/windows/character/CharacterOverviewCongPhapCard.tsx",
  "ui/windows/character/CharacterCombatTab.tsx",
  "ui/windows/character/CharacterEquipmentTab.tsx",
  "ui/windows/inventory/inventory_helpers.ts",
  "ui/windows/inventory/route.tsx",
  "ui/windows/inventory/InventoryEquipmentStrip.tsx",
  "ui/windows/inventory/InventoryDetailPane.tsx",
  "ui/windows/rankings/route.tsx",
] as const;

const { charCongPhapCardStyle } = await import("../src/ui/windows/character/character_styles.js");
const { CharacterOverviewCongPhapCard } = await import(
  "../src/ui/windows/character/CharacterOverviewCongPhapCard.js"
);
const { CharacterCombatTab } = await import("../src/ui/windows/character/CharacterCombatTab.js");
const { CharacterEquipmentTab } = await import(
  "../src/ui/windows/character/CharacterEquipmentTab.js"
);
const {
  INVENTORY_CATEGORIES,
  PAPERDOLL_SLOTS,
  formatItemKindLabel,
  localizeEquippedSlot,
} = await import("../src/ui/windows/inventory/inventory_helpers.js");
const { InventoryDetailPane } = await import(
  "../src/ui/windows/inventory/InventoryDetailPane.js"
);
const { InventoryEquipmentStrip } = await import(
  "../src/ui/windows/inventory/InventoryEquipmentStrip.js"
);

function readSrc(rel: string): string {
  return fs.readFileSync(path.join(SRC, rel), "utf8");
}

function makeChar(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p1",
    name: "Huyền Hàn",
    nickname: null,
    is_player: false,
    alive: true,
    age: 22,
    lifespan_max: 120,
    realm_index: 0,
    realm_name: "Qi Refining",
    stage: 0,
    level: 1,
    tu_vi: 12,
    dan_doc: 0,
    tam_ma: 0,
    sect_id: null,
    sect_name: null,
    sect_rank: null,
    location_id: "l1",
    location_name: "Tùng Hạ Thị",
    balance_lt: 50,
    combat_rating: 90,
    stats: [],
    cong_phap: [
      {
        slot: "main",
        tech_id: "huyen_hoang_cong",
        name: "Huyền Hoàng Công",
        layer: 1,
        elements: ["tho"],
        tech_kind: "main",
      },
    ],
    known_manuals: [],
    plain_arts: [],
    gear: [{ slot: "weapon", item_id: null, item_name: null, grade: 0, controlled: false }],
    traits: [],
    ties: [],
    formation: { preset_slot: "default", diagram_id: "d1", diagram_name: "Tam Tài", slotted_arts: 0 },
    co_residing: false,
    qualified_variant_elems: [],
    ...overrides,
  };
}

function makeItem(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "m1",
    name: "Huyền Hoàng Công",
    kind: "cong_phap",
    template_id: "huyen_hoang_cong",
    element: "tho",
    grade: 1,
    rarity: 1,
    qty: 1,
    value_lt: 120,
    equipped: true,
    equipped_slot: "manual",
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
    attuned_way_id: null,
    ...overrides,
  } as ItemCardDto;
}

describe("Wave 22 w22-w3-char-inv-rankings hygiene", () => {
  it("enforces LF-only, <= 600 LOC, zero unsafe any-casts, zero raw colors, zero three imports", () => {
    const bannedCast = ["as", "any"].join(" ");
    const targets = [
      ...LANE_FILES.map((rel) => ({ label: rel, full: path.join(SRC, rel) })),
      { label: "tests/wave22_char_inv_rankings.test.ts", full: path.join(HERE, "wave22_char_inv_rankings.test.ts") },
    ];
    for (const t of targets) {
      const buf = fs.readFileSync(t.full);
      assert.equal(buf.includes(13), false, `${t.label} contains CR byte`);
      const text = buf.toString("utf8");
      const lines = text.split("\n").length;
      assert.ok(lines <= 600, `${t.label} exceeds 600 LOC (${lines})`);
      const codeLines = text.split("\n").filter((l) => {
        const s = l.trimStart();
        return !s.startsWith("*") && !s.startsWith("/*") && !s.startsWith("//");
      });
      for (const line of codeLines) {
        assert.equal(line.includes(bannedCast), false, `${t.label} contains '${bannedCast}': ${line}`);
        if (t.label !== "tests/wave22_char_inv_rankings.test.ts") {
          assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(line), false, `${t.label} raw #hex: ${line}`);
          assert.equal(/\b(?:rgb|hsl)\(/.test(line), false, `${t.label} raw rgb/hsl: ${line}`);
          assert.equal(/from\s+["']three["']/.test(line), false, `${t.label} imports three: ${line}`);
        }
      }
    }
  });
});

describe("W22-WEB-P1-07 Character Công Pháp card vertical clip fix", () => {
  it("sets charCongPhapCardStyle to flex: 1 0 auto and minHeight >= 112", () => {
    for (const active of [false, true]) {
      const style = charCongPhapCardStyle(active);
      assert.equal(style.flex, "1 0 auto");
      assert.ok(typeof style.minHeight === "number" && style.minHeight >= 112);
    }
  });

  it("renders manual name and Empty labels with flex-shrink:0 and min-height:16px in all 3 locales", () => {
    for (const lang of ["en", "vi", "zh_CN"] as const) {
      const html = renderToStaticMarkup(
        createElement(CharacterOverviewCongPhapCard, { data: makeChar(), lang }),
      );
      assert.match(html, /min-height:16px;flex-shrink:0/);
      assert.ok(html.includes("Huyền Hoàng Công"));
    }
  });
});

describe("W22-WEB-P1-08 Inventory zh_CN localization & equipped_slot footer dedup", () => {
  it("defines non-empty zh labels for all categories and paperdoll slots without 手动 collision", () => {
    const expectedCats: Readonly<Record<string, string>> = {
      all: "全部",
      artifact: "法宝",
      manual: "功法",
      pill: "丹药灵草",
      material: "材料",
      talisman: "符箓",
      treasure: "奇珍",
    };
    for (const cat of INVENTORY_CATEGORIES) {
      assert.ok(cat.zh.trim().length > 0, `Category ${cat.id} missing zh`);
      assert.equal(cat.zh, expectedCats[cat.id]);
    }
    const expectedSlots: Readonly<Record<string, string>> = {
      weapon: "兵器",
      robe: "护甲",
      accessory: "饰佩",
      relic: "古宝",
      talisman: "符箓",
      manual: "功法",
    };
    for (const slot of PAPERDOLL_SLOTS) {
      assert.ok(slot.zh.trim().length > 0, `Slot ${slot.id} missing zh`);
      assert.equal(slot.zh, expectedSlots[slot.id]);
      assert.notEqual(slot.zh, "手动");
    }
    assert.match(readSrc("ui/windows/inventory/InventoryHeaderBar.tsx"), /uiText\(lang,\s*chip\.en,\s*chip\.vi,\s*chip\.zh\)/);
  });

  it("localizes equipped_slot consistently across en/vi/zh_CN and prevents Manual -> 手动", () => {
    for (const lang of ["en", "vi", "zh_CN"] as const) {
      assert.equal(localizeEquippedSlot("manual", lang), formatItemKindLabel("manual", lang));
      assert.notEqual(localizeEquippedSlot("manual", lang), "手动");
    }
    assert.equal(localizeEquippedSlot("manual", "zh_CN"), "功法");
    assert.equal(localizeEquippedSlot(null, "zh_CN"), null);
    assert.equal(localizeEquippedSlot("   ", "en"), null);
    assert.equal(localizeEquippedSlot("relic", "zh_CN"), "古宝");
    assert.equal(localizeEquippedSlot("custom_slot", "en"), "Custom Slot");
  });

  it("deduplicates footer kind/slot for equipped manuals in en/vi/zh_CN and renders zh slots in strip", () => {
    for (const kind of ["cong_phap", "manual"] as const) {
      for (const lang of ["en", "vi", "zh_CN"] as const) {
        const html = renderToStaticMarkup(
          createElement(InventoryDetailPane, {
            item: makeItem({ kind, equipped_slot: "manual" }),
            equippedComparison: null,
            lang,
            busy: false,
            canPawn: false,
            onAction: () => undefined,
            onClose: () => undefined,
          }),
        );
        const footer = html.match(/<footer[\s\S]*?<\/footer>/)?.[0] ?? "";
        assert.equal(footer.includes("Công pháp · Manual"), false, `${kind}/${lang} leaked vi Manual`);
        assert.equal(footer.includes("Công pháp · Bí tịch"), false, `${kind}/${lang} duplicated manual`);
        assert.equal(footer.includes("功法 · Manual"), false, `${kind}/${lang} leaked zh Manual`);
        assert.equal(footer.includes("手动"), false, `${kind}/${lang} leaked 手动`);
        assert.equal(footer.includes("Manual · Manual"), false, `${kind}/${lang} duplicated Manual slot: ${footer}`);
        assert.equal(footer.includes("Công pháp · Công pháp"), false, `${kind}/${lang} duplicated Công pháp slot: ${footer}`);
        assert.equal(footer.includes("功法 · 功法"), false, `${kind}/${lang} duplicated 功法 slot: ${footer}`);
      }
    }

    const artifactHtml = renderToStaticMarkup(
      createElement(InventoryDetailPane, {
        item: makeItem({ id: "a1", name: "Phi Kiếm", kind: "artifact", equipped_slot: "weapon" }),
        equippedComparison: null,
        lang: "zh_CN",
        busy: false,
        canPawn: false,
        onAction: () => undefined,
        onClose: () => undefined,
      }),
    );
    const artifactFooter = artifactHtml.match(/<footer[\s\S]*?<\/footer>/)?.[0] ?? "";
    assert.ok(artifactFooter.includes("法器 · 法兵"), `Expected distinct slot label, got: ${artifactFooter}`);

    const stripHtml = renderToStaticMarkup(
      createElement(InventoryEquipmentStrip, {
        items: [],
        selectedItemId: null,
        lang: "zh_CN",
        busyItemId: null,
        onSelectItem: () => undefined,
        onUnequipSlot: () => undefined,
      }),
    );
    for (const label of ["兵器", "护甲", "戒指", "玉佩", "副槽"]) {
      assert.ok(stripHtml.includes(label), `Strip missing zh slot ${label}`);
    }
    assert.equal(stripHtml.includes("手动"), false);
  });
});

describe("W22-WEB-P1-09 Rankings portrait eager decode & warming", () => {
  it("drops loading=\"lazy\", uses decoding=\"sync\", and warms top 20 displayRows portraits", () => {
    const src = readSrc("ui/windows/rankings/route.tsx");
    assert.equal(src.includes('loading="lazy"'), false, "rankings/route.tsx must not use loading=\"lazy\"");
    assert.match(src, /<img src=\{portrait\}[^>]*decoding="sync"/);
    assert.match(src, /displayRows\.slice\(0,\s*20\)/);
    assert.match(src, /warmImageUrls\(topUrls\)/);
  });
});

describe("W22-WEB-P1-06 disabled-button tooltip wrapper slice", () => {
  it("has zero disabled <button> elements with direct tooltip spreads in the 3 owned files", () => {
    const sliceFiles = [
      "ui/windows/character/CharacterCombatTab.tsx",
      "ui/windows/character/CharacterEquipmentTab.tsx",
      "ui/windows/inventory/InventoryEquipmentStrip.tsx",
    ];
    for (const rel of sliceFiles) {
      const code = readSrc(rel);
      const sf = ts.createSourceFile(rel, code, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TSX);
      const violations: number[] = [];
      const visit = (node: ts.Node): void => {
        if (ts.isJsxOpeningElement(node) || ts.isJsxSelfClosingElement(node)) {
          if (node.tagName.getText(sf) === "button") {
            let hasDisabled = false;
            let hasTipSpread = false;
            for (const prop of node.attributes.properties) {
              if (ts.isJsxAttribute(prop) && prop.name.getText(sf) === "disabled") {
                hasDisabled = true;
              }
              if (ts.isJsxSpreadAttribute(prop)) {
                const txt = prop.expression.getText(sf);
                if (/TooltipTrigger|slotTipProps|tipProps/i.test(txt)) hasTipSpread = true;
              }
            }
            if (hasDisabled && hasTipSpread) {
              const ln = sf.getLineAndCharacterOfPosition(node.getStart(sf)).line + 1;
              violations.push(ln);
            }
          }
        }
        ts.forEachChild(node, visit);
      };
      visit(sf);
      assert.deepEqual(violations, [], `${rel} has direct tooltip spread on disabled <button> at lines ${violations.join(",")}`);
    }
  });

  it("wraps disabled buttons in non-disabled spans while preserving button disabled state", () => {
    const ch = makeChar();
    const combatHtml = renderToStaticMarkup(createElement(CharacterCombatTab, { data: ch, lang: "en" }));
    assert.match(combatHtml, /<span style="display:inline-flex"[^>]*><button[^>]*disabled=""[^>]*data-testid="btn-character-formation"/);

    const equipHtml = renderToStaticMarkup(createElement(CharacterEquipmentTab, { data: ch, lang: "en" }));
    assert.match(equipHtml, /<span style="display:flex;width:100%"[^>]*><button[^>]*disabled=""[^>]*data-testid="char-gear-row-weapon"/);

    const stripHtml = renderToStaticMarkup(
      createElement(InventoryEquipmentStrip, {
        items: [],
        selectedItemId: null,
        lang: "en",
        busyItemId: null,
        onSelectItem: () => undefined,
        onUnequipSlot: () => undefined,
      }),
    );
    assert.match(stripHtml, /<span style="display:inline-flex"[^>]*><button[^>]*data-testid="equip-slot-weapon"[^>]*disabled=""/);
  });
});
