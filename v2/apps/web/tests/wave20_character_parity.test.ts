/**
 * Wave 20 Stage S1 (`vc-07-character`, `V07_CHARACTER.md`) parity regression tests:
 * - Full 1080p Overview scale (`270px` left col, `266px` portrait, `54px` crest, `15px` brass cult bar,
 *   `14px` Linh Căn bars w/ slate-steel `Kim` token, expanded `TRAITS`, `64×64` Công Pháp slot cards).
 * - Secondary tabs structure (`Biography` holds Lineage+Ties, `Combat` 4-col tiles, `Equipment` Đạo Đồ+Crafts,
 *   `Fate` Fate+Lifespan gradient bar).
 * - `route.tsx` dark mahogany tabs, `Companions -> beasts`, `WindowHostFooter`, inline `Ascend to Observer View`.
 * - Zero raw `#hex` literals across all `vc-07` files.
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
import type { CharacterView } from "@ttd/bridge-types";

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

const CHAR_DIR = path.resolve(import.meta.dirname, "..", "src", "ui", "windows", "character");

function readChar(name: string): string {
  return fs.readFileSync(path.join(CHAR_DIR, name), "utf8");
}

const {
  ELEMENT_ROOT_SPECS,
  describeSpiritRootTier,
  qualityGrade,
  resolveTechniqueIconUrl,
} = await import("../src/ui/windows/character/character_helpers.js");
const { REALM_FRAME_APERTURES } = await import("../src/ui/windows/character/portrait_resolver.js");
const {
  resolveCharLayoutMode,
  resolveCharPortraitHeight,
} = await import("../src/ui/windows/character/character_styles.js");
const { CharacterOverviewTab } = await import("../src/ui/windows/character/CharacterOverviewTab.js");
const {
  CharacterBiographyTab,
  CharacterCombatTab,
  CharacterEquipmentTab,
  CharacterFateTab,
} = await import("../src/ui/windows/character/CharacterTabs.js");

function makeSampleCharacter(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p1",
    name: "Vô Danh",
    nickname: null,
    is_player: true,
    alive: true,
    age: 16,
    lifespan_max: 120,
    realm_index: 0,
    realm_name: "Qi Refining",
    stage: 0,
    level: 1,
    tu_vi: 0,
    dan_doc: 0,
    tam_ma: 0,
    sect_id: null,
    sect_name: null,
    sect_rank: null,
    location_id: "pl1",
    location_name: "Tùng Hạ Thị",
    balance_lt: 30,
    combat_rating: null,
    stats: [
      { key: "ngo_tinh", label: "Ngo tinh", total: 35, unit: "flat", breakdown: { label_key: "ngo_tinh", total: 35, steps: [] } },
      { key: "can_cot", label: "Can cot", total: 40, unit: "flat", breakdown: { label_key: "can_cot", total: 40, steps: [] } },
      { key: "than_hon", label: "Than hon", total: 68, unit: "flat", breakdown: { label_key: "than_hon", total: 68, steps: [] } },
      { key: "khi_van", label: "Khi van", total: 54, unit: "flat", breakdown: { label_key: "khi_van", total: 54, steps: [] } },
      { key: "dao_tam", label: "Dao tam", total: 48, unit: "flat", breakdown: { label_key: "dao_tam", total: 48, steps: [] } },
      { key: "mi_luc", label: "Mi luc", total: 36, unit: "flat", breakdown: { label_key: "mi_luc", total: 36, steps: [] } },
      { key: "khi_huyet_max", label: "Health", total: 400, unit: "flat", breakdown: { label_key: "khi_huyet_max", total: 400, steps: [] } },
      { key: "linh_luc_max", label: "Spiritual Power", total: 56, unit: "flat", breakdown: { label_key: "linh_luc_max", total: 56, steps: [] } },
      { key: "than_thuc", label: "Divine Sense", total: 68, unit: "flat", breakdown: { label_key: "than_thuc", total: 68, steps: [] } },
      { key: "linh_can_tho", label: "Tho", total: 31, unit: "flat", breakdown: { label_key: "linh_can_tho", total: 31, steps: [] } },
      { key: "linh_can_kim", label: "Kim", total: 66, unit: "flat", breakdown: { label_key: "linh_can_kim", total: 66, steps: [] } },
      { key: "linh_can_thuy", label: "Thuy", total: 51, unit: "flat", breakdown: { label_key: "linh_can_thuy", total: 51, steps: [] } },
      { key: "tu_vi_req", label: "Tu vi req", total: 39, unit: "flat", breakdown: { label_key: "tu_vi_req", total: 39, steps: [] } },
      { key: "tu_vi_rate_season", label: "Rate", total: 6.98, unit: "flat", breakdown: { label_key: "tu_vi_rate_season", total: 6.98, steps: [] } },
      { key: "cultivation_speed_pct", label: "Cult speed", total: -13, unit: "pct", breakdown: { label_key: "cultivation_speed_pct", total: -13, steps: [] } },
      { key: "fire_resist_pct", label: "Fire resist", total: 12, unit: "pct", breakdown: { label_key: "fire_resist_pct", total: 12, steps: [] } },
      { key: "bleed_bonus", label: "Bleed bonus", total: 0, unit: "flat", breakdown: { label_key: "bleed_bonus", total: 0, steps: [] } },
    ],
    cong_phap: [
      { slot: "main", tech_id: "bach_kim_bi_dien", name: "Bạch Kim Bí Điển", layer: 1, elements: ["kim"], tech_kind: "main" },
    ],
    known_manuals: [
      { slot: "main", tech_id: "bach_kim_bi_dien", name: "Bạch Kim Bí Điển", layer: 1, elements: ["kim"], tech_kind: "main" },
      { slot: "aux:0", tech_id: "than_hanh_buoc", name: "Thần Hành Bộ", layer: 1, elements: ["kim"], tech_kind: "aux" },
    ],
    plain_arts: [
      { art_id: "kim_kiem", name: "Kim Kiếm" },
    ],
    gear: [
      { slot: "weapon", item_id: "it1", item_name: "Thanh Phong Kiếm", grade: 1, controlled: false },
    ],
    traits: [],
    ties: [
      { target_id: "p2", target_name: "Lâm Sư Huynh", relation: "senior_brother", score: 50, pinned: false },
    ],
    formation: { preset_slot: "default", diagram_id: "d1", diagram_name: "Tam Tài Trận", slotted_arts: 1 },
    co_residing: false,
    qualified_variant_elems: ["loi"],
    ...overrides,
  };
}

describe("Wave 20 V07 Character Window parity", () => {
  it("matches v1 layout breakpoints, portrait heights, and REALM_FRAME_APERTURES", () => {
    assert.equal(resolveCharLayoutMode(1920, 1080), "full");
    assert.equal(resolveCharLayoutMode(1600, 900), "mid");
    assert.equal(resolveCharLayoutMode(1280, 720), "compact");
    assert.equal(resolveCharPortraitHeight("full"), 234);
    assert.equal(resolveCharPortraitHeight("mid"), 212);
    assert.equal(resolveCharPortraitHeight("compact"), 118);
    assert.deepEqual(REALM_FRAME_APERTURES[0], [0.05, 0.04, 0.95, 0.96]);
    assert.deepEqual(REALM_FRAME_APERTURES[4], [0.08, 0.15, 0.92, 0.92]);
  });

  it("uses v1 gauge tokens (slate-steel Kim), gilt Trung/Mid grade, and spirit root tier multipliers", () => {
    const kim = ELEMENT_ROOT_SPECS.find((e) => e.key === "kim");
    assert.equal(kim?.barColorVar, "var(--ttd-el-kim-gauge)");
    for (const el of ELEMENT_ROOT_SPECS) {
      assert.match(el.barColorVar, /^var\(--ttd-el-[a-z]+-gauge\)$/);
    }
    assert.equal(qualityGrade(45, "vi").colorVar, "var(--ttd-ink-gilt)");
    assert.equal(qualityGrade(45, "en").colorVar, "var(--ttd-ink-gilt)");
    assert.equal(qualityGrade(45, "zh_CN").colorVar, "var(--ttd-ink-gilt)");
    assert.equal(describeSpiritRootTier(3, "en").label, "TRIPLE ROOT");
    assert.equal(describeSpiritRootTier(3, "en").speedMult, 0.5);
    assert.equal(resolveTechniqueIconUrl("am_anh_bi_thuat", ["kim"]), "/assets/icons/techniques/tech_am_anh_bi_thuat.png");
    assert.equal(resolveTechniqueIconUrl("bach_kim_bi_dien", ["kim"]), "/assets/icons/techniques/tech_main_kim_low.png");
    assert.equal(resolveTechniqueIconUrl("huyen_hoang_cong", ["tho"]), "/assets/icons/techniques/tech_main_tho_low.png");
    const repoRoot = path.resolve(import.meta.dirname, "../../../..");
    for (const url of [
      resolveTechniqueIconUrl("am_anh_bi_thuat", ["kim"]),
      resolveTechniqueIconUrl("bach_kim_bi_dien", ["kim"]),
      resolveTechniqueIconUrl("huyen_hoang_cong", ["tho"]),
      resolveTechniqueIconUrl("unknown_manual", ["hoa", "moc"]),
      resolveTechniqueIconUrl("unknown_body", [], "body"),
      resolveTechniqueIconUrl("unknown_secret", ["thuy"], "secret"),
    ]) {
      assert.ok(fs.existsSync(path.join(repoRoot, url.replace(/^\//, ""))), `Technique icon missing on disk: ${url}`);
    }
  });

  it("renders full 1080p Overview proportions, brass cultivation bar, 64x64 Công Pháp cards & spare list", () => {
    const html = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: makeSampleCharacter(), lang: "en" }));
    assert.match(html, /grid-template-columns:270px minmax\(0, 1fr\)/);
    assert.match(html, /data-portrait-height="234"/);
    assert.match(html, /crest_socket_realm\.png/);
    assert.match(html, /height:15px/);
    assert.match(html, /var\(--ttd-brass-bright\)/);
    assert.match(html, /a season here/);
    assert.match(html, /sym_time\.png/);
    assert.doesNotMatch(html, /next level in ~\d+ season/);
    assert.match(html, /seal_way_keystoned\.png/);
    assert.match(html, /TRIPLE ROOT/);
    assert.match(html, /×0\.50/);
    assert.match(html, /height:14px/);
    assert.match(html, /var\(--ttd-el-kim-gauge\)/);
    assert.doesNotMatch(html, /Purity from innate root/);
    assert.match(html, /tp_khi_van\.png/);
    assert.match(html, /Vitality/);
    assert.match(html, /Pill toxicity/);
    assert.match(html, /0% pill penalty/);
    assert.match(html, /sym_scroll\.png/);
    assert.match(html, /Speed factor:/);
    assert.match(html, /width:64px;height:64px/);
    assert.match(html, /btn-change-cong-phap-main/);
    assert.match(html, /Thần Hành Bộ/);
    assert.doesNotMatch(html, /Lv\.1/);
  });

  it("aligns Biography, Combat, Equipment, and Fate secondary tabs to v1 placement", () => {
    const ch = makeSampleCharacter();
    const bioHtml = renderToStaticMarkup(createElement(CharacterBiographyTab, { data: ch, lang: "en" }));
    assert.match(bioHtml, /character-lineage-section/);
    assert.match(bioHtml, /character-biography-ties-section/);

    const combatHtml = renderToStaticMarkup(createElement(CharacterCombatTab, { data: ch, lang: "en" }));
    assert.match(combatHtml, /repeat\(4, minmax\(0, 1fr\)\)/);
    assert.match(combatHtml, /Zero Modifiers/);
    assert.match(combatHtml, /btn-character-formation/);

    const equipHtml = renderToStaticMarkup(createElement(CharacterEquipmentTab, { data: ch, lang: "en" }));
    assert.match(equipHtml, /character-equipment-daodo-card/);
    assert.match(equipHtml, /character-equipment-crafts-card/);

    const fateHtml = renderToStaticMarkup(createElement(CharacterFateTab, { data: ch, lang: "en" }));
    assert.match(fateHtml, /FATE/);
    assert.match(fateHtml, /LIFESPAN/);
    assert.match(fateHtml, /Next Realm Longevity Milestone/);
    assert.doesNotMatch(fateHtml, /character-lineage-section/);
  });

  it("routes Companions to beasts, uses dark v1 tabs, pins inline footer, and keeps zero raw #hex", () => {
    const routeSrc = readChar("route.tsx");
    assert.match(routeSrc, /target:\s*"beasts"/);
    assert.match(routeSrc, /win_beasts\.png/);
    assert.doesNotMatch(routeSrc, /target:\s*"relationships"/);
    assert.match(routeSrc, /ttd-v1-tab-active/);
    assert.match(routeSrc, /WindowHostFooter/);
    assert.doesNotMatch(routeSrc, /marginLeft:\s*"auto"/);

    const files = [
      "character_styles.ts",
      "route.tsx",
      "character_helpers.ts",
      "portrait_resolver.ts",
      "CharacterPortraitFrame.tsx",
      "CharacterOverviewTab.tsx",
      "CharacterOverviewLeftCol.tsx",
      "CharacterOverviewMidCards.tsx",
      "CharacterOverviewCongPhapCard.tsx",
      "CharacterTabs.tsx",
      "CharacterBiographyTab.tsx",
      "CharacterCombatTab.tsx",
      "CharacterEquipmentTab.tsx",
      "CharacterFateTab.tsx",
    ];
    for (const f of files) {
      const text = readChar(f);
      const codeLines = text
        .split("\n")
        .filter((line) => {
          const t = line.trimStart();
          return !t.startsWith("*") && !t.startsWith("/*") && !t.startsWith("//");
        });
      for (const line of codeLines) {
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(line), false, `Unexpected raw #hex in ${f}: ${line}`);
      }
    }
  });
});
