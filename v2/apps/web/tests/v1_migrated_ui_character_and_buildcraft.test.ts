/**
 * Wave 15 Stage S2c (`U09`) — v1->v2 Migrated UI Contract Suite:
 * Character Window, 36-Verb Interact Tab, Build Preflight Strip, Buildcraft Views & Perk Picker.
 *
 * Source v1 suites:
 * - `unit/ui/ui_character_window_test.gd`
 * - `unit/ui/ui_interact_tab_test.gd`
 * - `unit/ui/ui_build_preflight_test.gd`
 * - `unit/ui/ui_buildcraft_breakthrough_and_beasts_test.gd`
 * - `unit/ui/ui_buildcraft_views_test.gd`
 * - `unit/ui/ui_perk_picker_and_fate_test.gd`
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

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const SRC = path.resolve(HERE, "../src");
const assetPath = (url: string): string => path.join(REPO_ROOT, url.replace(/^\/+/, ""));
const readSrc = (...segs: string[]): string => fs.readFileSync(path.join(SRC, ...segs), "utf8");

const {
  CHARACTER_TABS,
  ELEMENT_ROOT_SPECS,
  TALENT_SPECS,
  VITAL_ICON_URLS,
  computeLevelCostFromSpec,
  findStatTotal,
  formatCharRealm,
  formatCombatRating,
  formatStageLabel,
  qualityGrade,
  realmIconUrl,
  resolveCharacterTab,
  resolveCongPhapIconUrl,
  resolveGearIconUrl,
  resolveTieIconUrl,
} = await import("../src/ui/windows/character/character_helpers.js");
const {
  buildUnlockedCongPhapSlots,
  collectEligibleManualOptions,
  computeBacklashPreviewPct,
} = await import("../src/ui/windows/character/character_logic.js");
const {
  INTERACT_VERB_CATEGORIES,
  NPC_INTERACTION_CATALOG,
  buildConfirmCongPhapSlotCommand,
  buildInteractNpcCommand,
  buildReorderPlainArtCommand,
} = await import("../src/ui/windows/character/character_interact_catalog.js");
const { CharacterOverviewTab } = await import(
  "../src/ui/windows/character/CharacterOverviewTab.js"
);
const { CharacterInteractTab } = await import(
  "../src/ui/windows/character/CharacterInteractTab.js"
);
const { CharacterCongPhapEditor } = await import(
  "../src/ui/windows/character/CharacterCongPhapEditor.js"
);
const { BuildPreflightStrip } = await import("../src/ui/components/BuildPreflightStrip.js");

function makeCharacter(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p_player",
    name: "Lâm Thanh Kiếm",
    nickname: "Thanh Phong",
    is_player: true,
    alive: true,
    age: 34,
    lifespan_max: 200,
    realm_index: 1,
    stage: 1,
    level: 14,
    tu_vi: 120,
    dan_doc: 40,
    tam_ma: 35,
    balance_lt: 520,
    sect_id: "s1",
    sect_name: "Thiên Xu Môn",
    sect_rank: "inner",
    location_id: "l1",
    location_name: "Bạch Lộ",
    co_residing: false,
    combat_rating: 1420,
    traits: [{ id: "sword_heart", name: "Kiếm Tâm", category: "martial" }],
    stats: [
      { key: "ngo_tinh", label: "Ngộ tính", total: 88, unit: "flat", breakdown: { final_value: 88, steps: [] } },
      { key: "can_cot", label: "Căn cốt", total: 64, unit: "flat", breakdown: { final_value: 64, steps: [] } },
      { key: "dao_tam", label: "Đạo tâm", total: 20, unit: "flat", breakdown: { final_value: 20, steps: [] } },
      { key: "linh_can_kim", label: "Kim", total: 72, unit: "flat", breakdown: { final_value: 72, steps: [] } },
      { key: "linh_can_hoa", label: "Hỏa", total: 0, unit: "flat", breakdown: { final_value: 0, steps: [] } },
      { key: "tu_vi_req", label: "Tu vi req", total: 400, unit: "flat", breakdown: { final_value: 400, steps: [] } },
      { key: "tu_vi_rate_season", label: "Rate", total: 25, unit: "flat", breakdown: { final_value: 25, steps: [] } },
      { key: "khi_huyet_max", label: "HP", total: 960, unit: "flat", breakdown: { final_value: 960, steps: [] } },
      { key: "linh_luc_max", label: "Qi", total: 780, unit: "flat", breakdown: { final_value: 780, steps: [] } },
    ],
    gear: [],
    cong_phap: [
      { slot: "main", tech_id: "kim_kiem_quyet", name: "Kim Kiếm Quyết", layer: 3, elements: ["kim"], tech_kind: "main" },
    ],
    known_manuals: [
      { slot: "main", tech_id: "kim_kiem_quyet", name: "Kim Kiếm Quyết", layer: 3, elements: ["kim"], tech_kind: "main" },
      { slot: "main", tech_id: "hoa_viem_quyet", name: "Hỏa Viêm Quyết", layer: 1, elements: ["hoa"], tech_kind: "main" },
      { slot: "aux:0", tech_id: "than_hanh_buoc", name: "Thần Hành Bước", layer: 2, elements: ["kim"], tech_kind: "aux" },
    ],
    plain_arts: [],
    qualified_variant_elems: [],
    formation: { diagram_name: "Thanh Liên Trận", slotted_arts: 3 },
    ties: [{ target_id: "p2", target_name: "Tô Bạch", relation: "ket_nghia", score: 78 }],
    ...overrides,
  } as CharacterView;
}

describe("U09.1: Character Helpers, Ladder Curve Math & Icon Integrity", () => {
  it("verifies canonical tab/talent/element/vital orders and all disk icon assets", () => {
    assert.deepEqual(
      CHARACTER_TABS.map((t) => t.id),
      ["overview", "biography", "combat", "equipment", "fate", "interact"],
    );
    assert.deepEqual(
      TALENT_SPECS.map((t) => t.key),
      ["ngo_tinh", "can_cot", "than_hon", "khi_van", "dao_tam", "mi_luc"],
    );
    assert.deepEqual(
      ELEMENT_ROOT_SPECS.map((e) => e.key),
      ["moc", "hoa", "tho", "kim", "thuy"],
    );
    for (const tab of CHARACTER_TABS) assert.ok(fs.existsSync(assetPath(tab.icon)), `Missing tab icon: ${tab.icon}`);
    for (const tal of TALENT_SPECS) assert.ok(fs.existsSync(assetPath(tal.icon)), `Missing talent icon: ${tal.icon}`);
    for (const el of ELEMENT_ROOT_SPECS) assert.ok(fs.existsSync(assetPath(el.icon)), `Missing root icon: ${el.icon}`);
    for (const url of Object.values(VITAL_ICON_URLS)) assert.ok(fs.existsSync(assetPath(url)), `Missing vital icon: ${url}`);
    for (let r = 0; r <= 4; r += 1) {
      assert.ok(fs.existsSync(assetPath(realmIconUrl(r))), `Missing realm icon ${r}`);
    }
    for (const [slot, name] of [
      ["weapon", "Phi Kiếm"],
      ["armor", "Đạo Bào"],
      ["ring", "Linh Nhẫn"],
      ["jade", "Ngọc Bội"],
      ["bell", "Chuông Cổ"],
      ["diagram", "Formation"],
      ["misc", "Artifact"],
    ] as const) {
      assert.ok(fs.existsSync(assetPath(resolveGearIconUrl(slot, name))));
    }
    for (const els of [["hoa"], ["moc"], ["thuy"], ["tho"], ["kim"]] as const) {
      assert.ok(fs.existsSync(assetPath(resolveCongPhapIconUrl(els))));
    }
    assert.ok(fs.existsSync(assetPath(resolveTieIconUrl("ket_nghia"))));
  });

  it("matches exact v1 ladder level_cost curve against shipped cultivation_realms.json", () => {
    const raw = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/cultivation_realms.json"), "utf8"),
    ) as {
      realms: Array<{
        id: string;
        levels: [number, number];
        climb_total: number;
        climb_growth: number;
        base_rate: number;
      }>;
    };
    assert.equal(computeLevelCostFromSpec(null, 0, 1), null);
    assert.equal(computeLevelCostFromSpec([], 0, 1), null);

    raw.realms.forEach((realm, rIdx) => {
      const steps = realm.levels[1] - realm.levels[0];
      let sum = 0;
      let prev = 0;
      for (let lv = realm.levels[0]; lv < realm.levels[1]; lv += 1) {
        const cost = computeLevelCostFromSpec(raw.realms, rIdx, lv);
        assert.ok(cost !== null && cost > 0, `Invalid cost for ${realm.id} lv ${lv}`);
        if (realm.climb_growth > 1) {
          assert.ok(cost > prev, `Cost must strictly increase in ${realm.id}: ${cost} > ${prev}`);
        }
        prev = cost;
        sum += cost;
      }
      if (steps > 0) {
        assert.ok(
          Math.abs(sum - realm.climb_total) < 1e-3,
          `${realm.id} level cost sum (${sum}) must match climb_total (${realm.climb_total})`,
        );
      }
    });
  });

  it("formats realms, stages, quality grades, and ratings cleanly across EN/VI/ZH", () => {
    assert.equal(formatCharRealm(0, "en"), "Qi Refining");
    assert.equal(formatCharRealm(4, "vi"), "Hóa Thần");
    assert.equal(formatCharRealm(2, "zh_CN"), "结丹");
    assert.equal(formatCharRealm(99, "en"), "Deity Transformation");

    assert.equal(formatStageLabel(0, "en"), "Early");
    assert.equal(formatStageLabel(3, "vi"), "Viên mãn");
    assert.equal(formatStageLabel(3, "zh_CN"), "大圆满");

    assert.equal(qualityGrade(85, "en").label, "Apex");
    assert.equal(qualityGrade(60, "vi").label, "Thượng");
    assert.equal(qualityGrade(30, "zh_CN").label, "中");
    assert.equal(qualityGrade(10, "en").label, "Low");

    assert.equal(formatCombatRating(null, "en").text, "Unrated");
    assert.equal(findStatTotal(makeCharacter(), "ngo_tinh"), 88);
    assert.equal(findStatTotal(makeCharacter(), "missing_key"), null);

    // v1 ui_buildcraft_breakthrough_and_beasts_test.gd:723 — resolveCharacterTab normalizes "fight" -> "combat".
    assert.equal(resolveCharacterTab("fight"), "combat");
    assert.equal(resolveCharacterTab("  FIGHT "), "combat");
    assert.equal(resolveCharacterTab("combat"), "combat");
    assert.equal(resolveCharacterTab("overview"), "overview");
    assert.equal(resolveCharacterTab("unknown"), null);
    assert.equal(resolveCharacterTab(undefined), null);
  });
});

describe("U09.2: Character Logic — Backlash Formula, Cong Phap Slot Eligibility & Overview/Editor SSR", () => {
  it("computes exact tam_ma backlash preview and filters Cong Phap manuals by slot kind and owned roots", () => {
    assert.equal(computeBacklashPreviewPct(40, 20, 0), 30);
    assert.equal(computeBacklashPreviewPct(40, 20, 50), 45);
    assert.equal(computeBacklashPreviewPct(10, 40, 20), 0, "high Dao Heart clamps backlash at 0%");
    assert.equal(computeBacklashPreviewPct(100, 0, 80), 100, "backlash clamps at 100%");

    const char = makeCharacter();
    const unlocked = buildUnlockedCongPhapSlots(char.cong_phap);
    assert.deepEqual(unlocked.map((s) => s.slot), ["main", "aux:0", "aux:1"]);
    assert.equal(unlocked.some((s) => s.slot === "second"), false, "second slot stays gated on backend Cap #6");

    // Main slot excludes aux manual & fire manual (character only owns Kim root)
    const mainOpts = collectEligibleManualOptions(char, "main", "kim_kiem_quyet");
    assert.deepEqual(mainOpts.map((o) => o.id), ["kim_kiem_quyet"]);

    // Aux slot excludes main manuals and includes owned-root aux manual
    const auxOpts = collectEligibleManualOptions(char, "aux:0", null);
    assert.deepEqual(auxOpts.map((o) => o.id), ["than_hanh_buoc"]);
  });

  it("renders CharacterOverviewTab with dan_doc exemption vs penalty and tam_ma backlash, and CharacterCongPhapEditor read-only for NPC/locked", () => {
    const normalHtml = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: makeCharacter(), lang: "en" }));
    assert.ok(normalHtml.includes("Lâm Thanh Kiếm"));
    assert.ok(normalHtml.includes("20% pill penalty"), "dan_doc=40 renders 20% pill penalty");
    assert.ok(normalHtml.includes("backlash 25%"), "tam_ma=35, dao_tam=20 renders backlash 25%");

    const exemptChar = makeCharacter({
      traits: [{ id: "dan_doc_no_penalty", name: "Bách Độc Bất Xâm", category: "body" }],
    });
    const exemptHtml = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: exemptChar, lang: "en" }));
    assert.ok(exemptHtml.includes("Exempt (dan_doc_no_penalty)"));

    const playerEd = renderToStaticMarkup(
      createElement(CharacterCongPhapEditor, { data: makeCharacter({ is_player: true }), lang: "en", locked: true }),
    );
    assert.ok(playerEd.includes("select-cong-phap-main"));
    assert.ok(playerEd.includes("disabled=\"\""), "locked editor disables slot controls");

    const npcEd = renderToStaticMarkup(
      createElement(CharacterCongPhapEditor, { data: makeCharacter({ is_player: false }), lang: "en" }),
    );
    assert.equal(npcEd.includes("<select"), false, "NPC Cong Phap editor is strictly read-only");
  });
});

describe("U09.3: 36-Verb Interact Tab, BuildPreflightStrip (E7-E10) & PerkPickerOverlay", () => {
  it("exposes all 36 npc_interactions.json verbs across 5 categories with confirm prompts and command builders", () => {
    const shipped = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/npc_interactions.json"), "utf8"),
    ) as { verbs: Array<{ id: string }> };
    assert.equal(shipped.verbs.length, 36);
    assert.equal(NPC_INTERACTION_CATALOG.length, 37);
    assert.deepEqual(
      NPC_INTERACTION_CATALOG.map((v) => v.id).sort(),
      [...shipped.verbs.map((v) => v.id), "call_favour"].sort(),
    );
    assert.equal(INTERACT_VERB_CATEGORIES.length, 5);

    const counts = new Map<string, number>();
    for (const v of NPC_INTERACTION_CATALOG) {
      counts.set(v.category, (counts.get(v.category) ?? 0) + 1);
      assert.ok(fs.existsSync(assetPath(v.icon)), `Missing interact verb icon: ${v.icon}`);
      assert.equal(v.en.toLowerCase().includes("coming later"), false);
      if (v.category === "martial" || v.category === "bonds") {
        assert.equal(v.confirm, true, `Hostile/bond verb ${v.id} must require confirm`);
      }
    }
    assert.deepEqual(Object.fromEntries(counts), { social: 13, trade: 8, martial: 7, bonds: 7, sect: 2 });

    assert.deepEqual(buildInteractNpcCommand("p9", "gift", "10"), {
      kind: "interact_npc",
      target_id: "p9",
      verb: "gift",
      note: "10",
    });
    assert.deepEqual(buildReorderPlainArtCommand(" art_x ", -3), {
      kind: "world_misc_op",
      op: "reorder_plain_art",
      target_id: "art_x",
      aux_id: "0",
      flag: null,
    });
    assert.equal(buildConfirmCongPhapSlotCommand("main", "t1").slot, "confirm:main");
    assert.equal(buildConfirmCongPhapSlotCommand("confirm:main", "t1").slot, "confirm:main");

    // Live SSR of CharacterInteractTab: NPC living, NPC locked, deceased, and player
    const npcHtml = renderToStaticMarkup(
      createElement(CharacterInteractTab, {
        data: makeCharacter({ is_player: false, alive: true }),
        lang: "en",
        locked: false,
        onOpenBiography: () => undefined,
        onRefetch: () => undefined,
      }),
    );
    assert.ok(npcHtml.includes("btn-interact-greet") && npcHtml.includes("btn-interact-declare_enmity"));
    assert.equal(npcHtml.includes("Coming later"), false);

    const deadHtml = renderToStaticMarkup(
      createElement(CharacterInteractTab, {
        data: makeCharacter({ is_player: false, alive: false }),
        lang: "en",
        onOpenBiography: () => undefined,
        onRefetch: () => undefined,
      }),
    );
    assert.ok(deadHtml.includes("passed from this realm"));

    const playerRouteSrc = readSrc("ui/windows/character/route.tsx");
    assert.ok(playerRouteSrc.includes('CHARACTER_TABS.filter((t) => t.id !== "interact")'), "player sheet omits Interact tab");
    assert.ok(playerRouteSrc.includes('setActiveTab(data.is_player ? "overview" : "interact")'), "NPC sheet defaults to Interact");
  });

  it("renders BuildPreflightStrip for E7-E10 badges across EN/VI/ZH and validates PerkPickerOverlay contract", () => {
    const clearEn = renderToStaticMarkup(createElement(BuildPreflightStrip, { items: [], lang: "en" }));
    assert.ok(clearEn.includes("All readiness checks clear.") && clearEn.includes("Ready"));

    const clearVi = renderToStaticMarkup(createElement(BuildPreflightStrip, { items: [], lang: "vi" }));
    assert.ok(clearVi.includes("Tất cả kiểm tra đều ổn."));

    const e7ToE10Html = renderToStaticMarkup(
      createElement(BuildPreflightStrip, {
        lang: "en",
        items: [
          { id: "e7_keystone", label: "Keen Edge overrides block_rating", detail: "107 -> 0", tone: "warn", icon: "lock", targetKind: "dao_do" },
          { id: "e8_zero_offense", label: "Zero offensive arts active", tone: "error", icon: "strike", targetKind: "fight", targetSection: "formation" },
          { id: "e9_phantom", label: "Companion notable with 0 beasts", tone: "warn", icon: "warn" },
          { id: "e10_coexist", label: "Dual stances coexist cleanly", tone: "ok", icon: "ok" },
        ],
      }),
    );
    assert.ok(e7ToE10Html.includes("1 critical"));
    assert.ok(e7ToE10Html.includes('data-testid="preflight-badge-e7_keystone"'));
    assert.ok(e7ToE10Html.includes('data-tone="error"'));
    assert.ok(e7ToE10Html.includes("badge_lock_brass.png") && e7ToE10Html.includes("badge_verdict_no.png"));
    assert.ok(e7ToE10Html.includes("<button") && e7ToE10Html.includes("<span"));

    for (const icon of [
      "/assets/icons/ui/badge_lock_brass.png",
      "/assets/icons/ui/badge_warn_brass.png",
      "/assets/icons/ui/badge_verdict_no.png",
      "/assets/icons/ui/badge_verdict_yes.png",
    ]) {
      assert.ok(fs.existsSync(assetPath(icon)), `Missing preflight icon: ${icon}`);
    }

    const perkSrc = readSrc("ui/overlays/PerkPickerOverlay.tsx");
    assert.ok(perkSrc.includes('zLayer: "z7"'));
    assert.ok(perkSrc.includes('kind: "commit_perk"'));
    assert.ok(perkSrc.includes("scrimClose={!hasPendingOffers}") && perkSrc.includes("!hasPendingOffers ? { onClose } : {}"));
    assert.ok(perkSrc.includes('role="radiogroup"') && perkSrc.includes('ev.key === "ArrowRight"'));
    for (const perkId of [
      "dao_cot",
      "bat_diet_dao_tam",
      "to_truyen_linh_dien",
      "co_ngoc_tan_hon",
      "thien_do_ky_duyen",
      "dan_tam",
      "tho_nguyen",
      "linh_can_thuan_tinh",
    ]) {
      assert.ok(perkSrc.includes(`${perkId}:`), `PerkPickerOverlay missing mechanic hint for ${perkId}`);
    }
  });
});
