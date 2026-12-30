/**
 * Wave 5B Lane 3a (`T-031` & `T-081` + `T-011` 90% ward cap label) comprehensive unit suite:
 *
 * Task 1 (`T-031`):
 *  - Công Pháp wire (`manual_speed_factor`, `harmony_mult`, `beyond_realm`) + duplicate Equipment foldout removed.
 *  - `Math.floor` parity with `TopHudBar` (`formatLifespanLeft`, `formatCultivationHud`).
 *  - Typed `CharacterFateDto` (`perks` description/effects, `edge`, `tribulation` preview).
 *  - Dynamic window title (`Character — <Name>` across EN/VI/ZH).
 *  - Quick Heal safety (full-HP block on HP pills, detox bypass, high `dan_doc` warning & 2-step confirm, immunity exempt).
 *  - Responsive `ResizeObserver` grids (`useContainerWidth`, `resolveCharContainerLayoutMode`) & `>= 32px` hit targets.
 *  - `T-011` carry-over label polish (`"Cap 90% with wards"` EN/VI/ZH).
 *
 * Task 2 (`T-081`):
 *  - Observer separation (Interact tab excluded in Observer mode; player-only footer links pruned on NPC & Observer sheets).
 *  - Mortal C5 quick-action bar (`Talk` / `Gift` / `Pin` / `Travel` / `Open Interact`).
 *  - Dedicated per-person `biography_events` rendered via `<RichMarkupText />` (`[[id|Name]]` clickable links,
 *    `stripLinkMarkup` deleted!), epitaph/lineage wiring, and FoW-gated `CharacterAmbitionDto`.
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
import type {
  CharacterAmbitionDto,
  CharacterBiographyEventDto,
  CharacterFateDto,
  CharacterView,
  StatSheetRowDto,
} from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && /\.tsx?$/.test(url) && !url.includes(`${path.sep}node_modules${path.sep}`)) {
      const fileName = fileURLToPath(url);
      const out = ts.transpileModule(fs.readFileSync(fileName, "utf8"), {
        fileName,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const CHAR_DIR = path.resolve(import.meta.dirname, "../src/ui/windows/character");
const readChar = (name: string): string => fs.readFileSync(path.join(CHAR_DIR, name), "utf8");

const { formatCultivationHud, formatLifespanLeft, formatStoneCount } = await import("../src/ui/hud/hud_format.js");
const {
  HIGH_DAN_DOC_WARN_THRESHOLD,
  canMutatePlayerCharacter,
  classifyQuickHealPillKind,
  computeFlooredCultivationPct,
  computeFlooredLifespanMetrics,
  evaluateQuickHealSafety,
  formatCharacterWindowTitle,
  resolveCharContainerLayoutMode,
  resolveCharacterFooterQuickLinks,
  resolveCharacterVisibleTabs,
  resolveDefaultCharacterTab,
} = await import("../src/ui/windows/character/character_display_helpers.js");
const { resolveFateLadderCols } = await import("../src/ui/windows/character/character_fate_helpers.js");
const { computeLifespanHeaderInfo } = await import("../src/ui/windows/character/character_header_helpers.js");
const { resolveCongPhapSlotWireMetrics } = await import("../src/ui/windows/character/character_logic.js");
const { CharacterHeaderStrip } = await import("../src/ui/windows/character/CharacterHeaderStrip.js");
const { CharacterOverviewTab } = await import("../src/ui/windows/character/CharacterOverviewTab.js");
const { CharacterOverviewCongPhapCard } = await import("../src/ui/windows/character/CharacterOverviewCongPhapCard.js");
const { CharacterOverviewVitalsCard } = await import("../src/ui/windows/character/CharacterOverviewVitalsCard.js");
const { CharacterCombatTab } = await import("../src/ui/windows/character/CharacterCombatTab.js");
const { CharacterEquipmentTab } = await import("../src/ui/windows/character/CharacterEquipmentTab.js");
const { CharacterFateTab } = await import("../src/ui/windows/character/CharacterFateTab.js");
const { CharacterCombatFormationSection } = await import("../src/ui/windows/character/CharacterCombatFormationSection.js");
const { CharacterBiographyTab } = await import("../src/ui/windows/character/CharacterBiographyTab.js");
const { formatAmbitionGoalLabel } = await import("../src/ui/windows/character/CharacterBioHeaderCards.js");
const {
  CharacterBioChronicleSection,
  extractSearchableBioText,
  mapBiographyEventDtos,
} = await import("../src/ui/windows/character/CharacterBioChronicleSection.js");
const {
  CharacterNpcActionBar,
  resolveNpcQuickActionGuards,
} = await import("../src/ui/windows/character/CharacterNpcActionBar.js");

function mkStat(key: string, total: number, unit = "flat"): StatSheetRowDto {
  return { key, label: key, total, unit, breakdown: { label_key: key, total, steps: [] } };
}

function makeChar(overrides: Partial<CharacterView> & Record<string, unknown> = {}): CharacterView {
  const base: CharacterView = {
    person_id: "p1",
    name: "Lâm Phong",
    nickname: "Thanh Phong",
    is_player: true,
    alive: true,
    age: 22.9,
    lifespan_max: 120.4,
    realm_index: 2,
    realm_name: "Golden Core",
    stage: 1,
    level: 25,
    tu_vi: 99.6,
    dan_doc: 12,
    tam_ma: 8,
    sect_id: "s1",
    sect_name: "Thanh Vân Tông",
    sect_rank: "noi_mon",
    location_id: "l1",
    location_name: "Bạch Vân Trấn",
    balance_lt: 1200,
    combat_rating: 680,
    stats: [
      mkStat("tu_vi_req", 100),
      mkStat("tu_vi_rate_season", 12),
      mkStat("cultivation_speed_pct", 50, "pct"),
      mkStat("khi_huyet_max", 800),
      mkStat("hp_cur", 800),
      mkStat("linh_luc_max", 500),
      mkStat("than_thuc_max", 240),
      mkStat("linh_can_moc", 70),
      mkStat("linh_can_hoa", 60),
      mkStat("linh_can_kim", 50),
    ],
    cong_phap: [
      {
        slot: "main",
        tech_id: "t_wood_main",
        name: "Thanh Mộc Quyết",
        layer: 3,
        elements: ["moc"],
        tech_kind: "main",
        layers: 6,
        manual_speed_factor: 0.42,
        harmony_mult: null,
        beyond_realm: true,
      },
      {
        slot: "aux:0",
        tech_id: "t_fire_sec",
        name: "Xích Hỏa Bí Thuật",
        layer: 2,
        elements: ["hoa"],
        tech_kind: "secret",
        layers: 6,
        manual_speed_factor: null,
        harmony_mult: 1.15,
        beyond_realm: false,
      },
      {
        slot: "aux:1",
        tech_id: "t_metal_sec",
        name: "Canh Kim Bí Thuật",
        layer: 2,
        elements: ["kim"],
        tech_kind: "secret",
        layers: 6,
        manual_speed_factor: null,
        harmony_mult: 0.6,
        beyond_realm: false,
      },
    ],
    gear: [{ slot: "weapon", item_id: "i1", item_name: "Thanh Phong Kiếm", grade: 3, controlled: true }],
    traits: [],
    ties: [],
    formation: { preset_slot: "foreseen", diagram_id: "d1", diagram_name: "Ngũ Hành Trận", slotted_arts: 2 },
    co_residing: false,
    known_manuals: [],
    plain_arts: [],
    qualified_variant_elems: [],
    hp_max: 800,
    hp_cur: 800,
    hp_ratio: 1.0,
  };
  return { ...base, ...overrides } as CharacterView;
}

describe("T-031 — Công Pháp Wire & Duplicate Equipment Foldout Removal", () => {
  it("consumes server manual_speed_factor, harmony_mult, and beyond_realm on CongPhapSlotDto", () => {
    const ch = makeChar();
    const mainWire = resolveCongPhapSlotWireMetrics(ch.cong_phap[0]!);
    assert.equal(mainWire.manualSpeedFactor, 0.42);
    assert.equal(mainWire.beyondRealm, true);
    assert.equal(mainWire.harmonyMult, null);

    const aux0Wire = resolveCongPhapSlotWireMetrics(ch.cong_phap[1]!);
    assert.equal(aux0Wire.harmonyMult, 1.15);
    assert.equal(aux0Wire.harmonyTone, "pos");

    const aux1Wire = resolveCongPhapSlotWireMetrics(ch.cong_phap[2]!);
    assert.equal(aux1Wire.harmonyMult, 0.6);
    assert.equal(aux1Wire.harmonyTone, "neg");

    const html = renderToStaticMarkup(createElement(CharacterOverviewCongPhapCard, { data: ch, lang: "en" }));
    // Must show server manual_speed_factor (×0.42), NOT stat-derived 1 + 50/100 = ×1.50
    assert.match(html, /cong-phap-main-speed-line/);
    assert.match(html, /×0\.42/);
    assert.doesNotMatch(html, /×1\.50/);
    assert.match(html, /cong-phap-main-beyond-realm/);
    assert.match(html, /cong-phap-beyond-realm-main/);
    assert.match(html, /cong-phap-harmony-aux:0/);
    assert.match(html, /Harmony ×1\.15/);
    assert.match(html, /cong-phap-harmony-aux:1/);
    assert.match(html, /Clash ×0\.60/);
  });

  it("removes duplicate Công Pháp foldout from CharacterEquipmentTab", () => {
    const equipHtml = renderToStaticMarkup(createElement(CharacterEquipmentTab, { data: makeChar(), lang: "en" }));
    assert.doesNotMatch(equipHtml, /character-cong-phap-quick-editor-summary/);
    assert.doesNotMatch(equipHtml, /CÔNG PHÁP SLOTS/i);
    assert.equal(readChar("CharacterEquipmentTab.tsx").includes("CharacterCongPhapEditor"), false);
  });
});

describe("T-031 — Math.floor Parity with TopHudBar", () => {
  it("matches TopHudBar Math.floor for lifespan (age, max, remaining years) and cultivation pct", () => {
    // Fractional values that would diverge under Math.round:
    // age=22.9, lifespan_max=120.4 -> floor(22.9)=22, floor(120.4)=120, floor(97.5)=97 (round would be 98!)
    // tu_vi=99.6, req=100 -> floor(99.6%)=99% (round would be 100%!)
    const ch = makeChar({ age: 22.9, lifespan_max: 120.4, tu_vi: 99.6 });
    const hudLife = formatLifespanLeft(ch.age, ch.lifespan_max, "en");
    const hudCult = formatCultivationHud(ch, [], "en");
    const charLife = computeFlooredLifespanMetrics(ch.age, ch.lifespan_max);
    const hdrLife = computeLifespanHeaderInfo(ch);
    const charCultPct = computeFlooredCultivationPct(ch.tu_vi, 100);

    assert.equal(hudLife.text, "97y left");
    assert.equal(charLife.remainingYears, 97);
    assert.equal(hdrLife.remainingYears, 97);
    assert.equal(charLife.ageFloor, 22);
    assert.equal(charLife.maxFloor, 120);
    assert.equal(hudCult.pct, 99);
    assert.equal(charCultPct, 99);

    const hdrHtml = renderToStaticMarkup(createElement(CharacterHeaderStrip, { data: ch, lang: "en" }));
    assert.match(hdrHtml, /Age 22 \/ 120/);
    assert.match(hdrHtml, /97y left/);

    const ovHtml = renderToStaticMarkup(createElement(CharacterOverviewTab, { data: ch, lang: "en" }));
    assert.match(ovHtml, /age 22 \/ 120/);
    assert.match(ovHtml, /\(99%\)/);

    const fateHtml = renderToStaticMarkup(createElement(CharacterFateTab, { data: ch, lang: "en" }));
    assert.match(fateHtml, /22 \/ 120 years/);
    assert.match(fateHtml, /97 years remaining/);
  });
});

describe("T-031 — Typed CharacterFateDto, Dynamic Title, Quick Heal Safety, Responsive Grids & T-011 90% Label", () => {
  it("renders authoritative CharacterFateDto (perks, edge, tribulation preview)", () => {
    const fate: CharacterFateDto = {
      birth_mode: "thien_dinh",
      origin_id: "wandering_scholar",
      origin_name: "Wandering Scholar",
      background: "Scribe of Qingzhou",
      perks: [
        {
          id: "dao_cot",
          name: "Dao Bone",
          description: "Born with resonant meridians.",
          effects: ["Breakthrough Chance +12%", "Physique +10"],
        },
      ],
      edge: {
        edge_on: true,
        gate_bonus_pp: 18,
        co_duyen_left: 2,
        co_duyen_limit: 3,
        co_duyen_used: 1,
      },
      tribulation: {
        enabled: true,
        has_upcoming_step: true,
        step_id: "ket_dan_to_nguyen_anh",
        step_name: "Nascent Soul Heavenly Tribulation",
        wave_count: 3,
        boss_pool_count: 2,
        boss_names: ["Nine-Heavens Thunder Envoy", "Crimson Sky Fiend"],
        has_escape_art: false,
        pending_reward: true,
      },
    };
    const html = renderToStaticMarkup(createElement(CharacterFateTab, { data: makeChar({ fate }), lang: "en" }));
    assert.match(html, /Wandering Scholar/);
    assert.match(html, /Scribe of Qingzhou/);
    assert.match(html, /Born with resonant meridians\./);
    assert.match(html, /Breakthrough Chance \+12%/);
    assert.match(html, /\+18 pp/);
    assert.match(html, /2 \/ 3/);
    assert.match(html, /used 1/);
    assert.match(html, /fate-tribulation-preview/);
    assert.match(html, /Nascent Soul Heavenly Tribulation/);
    assert.match(html, /3 waves · 2 boss pool/);
    assert.match(html, /Nine-Heavens Thunder Envoy, Crimson Sky Fiend/);
    assert.match(html, /No escape art slotted/);
    assert.match(html, /btn-fate-open-tribulation/);
  });

  it("formats dynamic Character window title across EN/VI/ZH", () => {
    assert.equal(formatCharacterWindowTitle("Lâm Phong", "en"), "Character — Lâm Phong");
    assert.equal(formatCharacterWindowTitle("Lâm Phong", "vi"), "Nhân vật — Lâm Phong");
    assert.equal(formatCharacterWindowTitle("林风", "zh_CN"), "人物 — 林风");
    assert.equal(formatCharacterWindowTitle("   ", "en"), null);
    assert.equal(formatCharacterWindowTitle(null, "en"), null);
    assert.match(readChar("route.tsx"), /useWindowDynamicTitle\("character",\s*formatCharacterWindowTitle/);
  });

  it("enforces Quick Heal safety guards (full HP block + high dan_doc warn/confirm + detox/immunity bypass)", () => {
    const hpPill = { item_id: "p_hx", name: "Hồi Xuân Đan", template_id: "hoi_xuan_dan" };
    const detoxPill = { item_id: "p_td", name: "Thanh Độc Đan", template_id: "thanh_doc_dan" };
    assert.equal(classifyQuickHealPillKind(hpPill), "hp");
    assert.equal(classifyQuickHealPillKind(detoxPill), "detox");

    // Full HP blocks HP pill but allows detox pill
    const fullHpGuard = evaluateQuickHealSafety(hpPill, { hpCur: 800, hpMax: 800, hpRatio: 1, danDoc: 10, danDocImmune: false });
    assert.equal(fullHpGuard.blockedFullHp, true);
    assert.equal(fullHpGuard.guardCode, "full_hp");

    const detoxAtFullHp = evaluateQuickHealSafety(detoxPill, { hpCur: 800, hpMax: 800, hpRatio: 1, danDoc: 85, danDocImmune: false });
    assert.equal(detoxAtFullHp.blockedFullHp, false);
    assert.equal(detoxAtFullHp.requiresConfirm, false);
    assert.equal(detoxAtFullHp.guardCode, "ok");

    // Injured + high dan_doc warns & requires confirm unless immune
    const highDocGuard = evaluateQuickHealSafety(hpPill, {
      hpCur: 400,
      hpMax: 800,
      hpRatio: 0.5,
      danDoc: HIGH_DAN_DOC_WARN_THRESHOLD,
      danDocImmune: false,
    });
    assert.equal(highDocGuard.blockedFullHp, false);
    assert.equal(highDocGuard.highDanDocWarning, true);
    assert.equal(highDocGuard.requiresConfirm, true);
    assert.equal(highDocGuard.guardCode, "high_dan_doc");

    const immuneGuard = evaluateQuickHealSafety(hpPill, {
      hpCur: 400,
      hpMax: 800,
      hpRatio: 0.5,
      danDoc: 95,
      danDocImmune: true,
    });
    assert.equal(immuneGuard.highDanDocWarning, false);
    assert.equal(immuneGuard.requiresConfirm, false);

    // SSR: full HP renders disabled Full HP button; injured + high dan_doc renders warning banner
    const fullHtml = renderToStaticMarkup(
      createElement(CharacterOverviewVitalsCard, {
        data: makeChar({ hp_cur: 800, hp_max: 800, dan_doc: 10, quick_heal_pills: [{ item_id: "p_hx", name: "Hồi Xuân Đan", qty: 2 }] }),
        lang: "en",
        layoutMode: "full",
      }),
    );
    assert.match(fullHtml, /data-testid="btn-quick-heal-p_hx"[^>]*data-guard="full_hp"/);
    assert.match(fullHtml, /disabled=""/);
    assert.match(fullHtml, /Full HP/);

    const highDocHtml = renderToStaticMarkup(
      createElement(CharacterOverviewVitalsCard, {
        data: makeChar({ hp_cur: 400, hp_max: 800, dan_doc: 75, quick_heal_pills: [{ item_id: "p_hx", name: "Hồi Xuân Đan", qty: 2 }] }),
        lang: "en",
        layoutMode: "full",
      }),
    );
    assert.match(highDocHtml, /vitals-quick-heal-dan-doc-warn/);
    assert.match(highDocHtml, /data-guard="high_dan_doc"/);
    assert.match(highDocHtml, /min-height:32px/);
  });

  it("uses ResizeObserver container layout modes and updates T-011 ward cap label to 90%", () => {
    assert.equal(resolveCharContainerLayoutMode(760, 1280, 720), "compact");
    assert.equal(resolveCharContainerLayoutMode(960, 1600, 900), "mid");
    assert.equal(resolveCharContainerLayoutMode(1150, 1920, 1080), "full");
    assert.equal(resolveCharContainerLayoutMode(0, 1920, 1080), "full");

    assert.match(readChar("character_display_helpers.ts"), /new ResizeObserver/);
    for (const file of [
      "CharacterOverviewTab.tsx",
      "CharacterCombatTab.tsx",
      "CharacterCombatFormationSection.tsx",
      "CharacterEquipmentTab.tsx",
      "CharacterFateTab.tsx",
      "CharacterBiographyTab.tsx",
    ]) {
      assert.match(readChar(file), /useContainerWidth/, `${file} must wire ResizeObserver via useContainerWidth`);
    }

    const formEn = renderToStaticMarkup(createElement(CharacterCombatFormationSection, { data: makeChar(), lang: "en", locked: false }));
    const formVi = renderToStaticMarkup(createElement(CharacterCombatFormationSection, { data: makeChar(), lang: "vi", locked: false }));
    const formZh = renderToStaticMarkup(createElement(CharacterCombatFormationSection, { data: makeChar(), lang: "zh_CN", locked: false }));
    assert.match(formEn, /Cap 90% with wards/);
    assert.doesNotMatch(formEn, /Cap 50% with wards/);
    assert.match(formVi, /Trần 90% cùng hộ thuẫn/);
    assert.match(formZh, /含护盾上限 90%/);
  });
});

describe("T-081 — Observer Separation, Mortal C5 Action Bar, Dedicated Biography [[id|Name]] & FoW Ambition", () => {
  it("excludes Interact tab in Observer mode and prunes player-only footer links on NPC/Observer sheets", () => {
    const mortalNpcTabs = resolveCharacterVisibleTabs(false, false).map((t) => t.id);
    assert.ok(mortalNpcTabs.includes("interact"));
    assert.equal(resolveDefaultCharacterTab(false, false), "interact");

    const observerNpcTabs = resolveCharacterVisibleTabs(false, true).map((t) => t.id);
    assert.equal(observerNpcTabs.includes("interact"), false);
    assert.equal(resolveDefaultCharacterTab(false, true), "overview");
    assert.equal(resolveDefaultCharacterTab(false, true, "interact"), "overview");

    const playerLinks = resolveCharacterFooterQuickLinks(true, false, "en").map((l) => l.id);
    assert.deepEqual(playerLinks, ["inventory", "dao_do", "rankings", "companions"]);

    const npcLinks = resolveCharacterFooterQuickLinks(false, false, "en").map((l) => l.id);
    assert.deepEqual(npcLinks, ["rankings"]);

    const obsLinks = resolveCharacterFooterQuickLinks(false, true, "en").map((l) => l.id);
    assert.deepEqual(obsLinks, ["rankings"]);

    const routeSrc = readChar("route.tsx");
    assert.match(routeSrc, /const hideInteractTab = data\?\.is_player === true \|\| sim\.observerModeActive/);
    assert.match(routeSrc, /showNpcActionBar && \(\s*<CharacterNpcActionBar/);
    assert.match(routeSrc, /showAscendObserver &&/);
  });

  it("renders Mortal C5 quick-action bar (Talk / Gift / Pin / Travel / Open Interact) with >= 32px hit targets", () => {
    const npc = makeChar({
      person_id: "p2",
      name: "Mộ Dung Tuyết",
      is_player: false,
      location_id: "l2",
      location_name: "Thanh Phong Thành",
      interact: {
        npc_id: "p2",
        met: true,
        here: false,
        attitude: 20,
        attitude_band: "warm",
        interactions_used: 0,
        interactions_max: 2,
        season_time_used: 0,
        season_time_left: 1,
        pending_event_blocks: false,
        player_stones: 1000,
        npc_stones: 400,
        haggled_this_season: false,
        flags: [],
        open_loans: [],
        callable_favours: [],
        can_call_sworn_help: false,
        can_co_reside_dao_lu: false,
        verbs: [],
      },
    });
    const html = renderToStaticMarkup(
      createElement(CharacterNpcActionBar, {
        data: npc,
        lang: "en",
        effectiveTab: "overview",
        onOpenInteract: () => undefined,
      }),
    );
    assert.match(html, /npc-c5-action-bar/);
    assert.match(html, /btn-npc-c5-talk/);
    assert.match(html, /btn-npc-c5-gift/);
    assert.match(html, /btn-npc-c5-pin/);
    assert.match(html, /btn-npc-c5-travel/);
    assert.match(html, /btn-npc-c5-open-interact/);
    assert.match(html, /min-height:32px/);
    // Not here: Travel enabled, Talk disabled
    assert.match(html, /data-testid="btn-npc-c5-talk"[^>]*disabled=""|disabled=""[^>]*data-testid="btn-npc-c5-talk"/);
    assert.doesNotMatch(html, /data-testid="btn-npc-c5-travel"[^>]*disabled=""|disabled=""[^>]*data-testid="btn-npc-c5-travel"/);
  });

  it("renders dedicated biography_events with clickable [[id|Name]] RichMarkupText links and deletes stripLinkMarkup", () => {
    const bioSecSrc = readChar("CharacterBioChronicleSection.tsx");
    assert.equal(bioSecSrc.includes("stripLinkMarkup"), false, "stripLinkMarkup MUST be deleted");
    assert.match(bioSecSrc, /RichMarkupText/);

    const bioDtos: readonly CharacterBiographyEventDto[] = [
      {
        id: "e70",
        year: 205,
        season: 2,
        event_type: "breakthrough",
        chapter: "core_formation",
        text_markup: "[[p2|Mộ Dung Tuyết]] triumphed over [[p1|Lâm Phong]] at [[l2|Thanh Phong Thành]].",
        entity_ids: ["p2", "p1", "l2"],
        entity_labels: { p2: "Mộ Dung Tuyết", p1: "Lâm Phong", l2: "Thanh Phong Thành" },
        importance_tier: 2,
      },
    ];
    const mapped = mapBiographyEventDtos(bioDtos);
    assert.equal(mapped.length, 1);
    assert.equal(mapped[0]?.chapter, "rise");
    assert.equal(extractSearchableBioText(mapped[0]!.textMarkup), "Mộ Dung Tuyết triumphed over Lâm Phong at Thanh Phong Thành.");

    const secHtml = renderToStaticMarkup(
      createElement(CharacterBioChronicleSection, {
        events: mapped,
        totalCount: 70,
        lang: "en",
      }),
    );
    assert.match(secHtml, /bio-chronicle-total/);
    assert.match(secHtml, /of 70 total/);
    assert.match(secHtml, /data-entity-key="p2"/);
    assert.match(secHtml, /data-entity-key="p1"/);
    assert.match(secHtml, /data-entity-key="l2"/);
    assert.doesNotMatch(secHtml, /\[\[p2\|/);
  });

  it("FoW-gates NPC CharacterAmbitionDto and wires top-level epitaph & dao_lineage fields", () => {
    const hiddenAmb: CharacterAmbitionDto = {
      visible: false,
      visibility_reason: "hidden",
      goal_id: null,
      goal_label: null,
      goal_desc: null,
      arc_id: null,
      milestone_kind: null,
      milestone_label: null,
      milestone_progress: null,
      milestone_duration: null,
      traveling: null,
      travel_dest_id: null,
      travel_dest_name: null,
      travel_eta_seasons: null,
    };
    const hiddenHtml = renderToStaticMarkup(
      createElement(CharacterBiographyTab, {
        data: makeChar({ is_player: false, person_id: "p2", name: "Mộ Dung Tuyết", ambition: hiddenAmb, biography_events: [] }),
        lang: "en",
        observerMode: false,
      }),
    );
    assert.match(hiddenHtml, /bio-ambition-fow-hidden/);
    assert.match(hiddenHtml, /data-reason="hidden"/);
    assert.doesNotMatch(hiddenHtml, /bio-ambition-goal/);
    assert.doesNotMatch(hiddenHtml, /bio-ambition-travel/);

    const revealedAmb: CharacterAmbitionDto = {
      visible: true,
      visibility_reason: "observer",
      goal_id: "usurp_elder_seat",
      goal_label: "Usurp Elder Seat",
      goal_desc: "Schemes to claim the inner peak seat.",
      arc_id: "arc_42",
      milestone_kind: "usurp_elder_seat",
      milestone_label: "Gather Elder Faction Support",
      milestone_progress: 3,
      milestone_duration: 5,
      traveling: true,
      travel_dest_id: "l2",
      travel_dest_name: "Thanh Phong Thành",
      travel_eta_seasons: 2,
    };
    const revealedHtml = renderToStaticMarkup(
      createElement(CharacterBiographyTab, {
        data: makeChar({
          is_player: false,
          person_id: "p2",
          name: "Mộ Dung Tuyết",
          ambition: revealedAmb,
          dao_lineage_name: "Băng Tâm Đạo Mạch",
          dao_lineage_renown: 240,
          biography_events: [
            {
              id: "e1",
              year: 201,
              season: 0,
              event_type: "sect_join",
              chapter: "sect",
              text_markup: "[[p2|Mộ Dung Tuyết]] joined [[s1|Thanh Vân Tông]].",
              entity_ids: ["p2", "s1"],
              entity_labels: { p2: "Mộ Dung Tuyết", s1: "Thanh Vân Tông" },
              importance_tier: 2,
            },
          ],
          biography_total: 1,
        }),
        lang: "en",
        observerMode: true,
      }),
    );
    assert.doesNotMatch(revealedHtml, /bio-ambition-fow-hidden/);
    assert.match(revealedHtml, /data-reason="observer"/);
    assert.match(revealedHtml, /Usurp Elder Seat/);
    assert.match(revealedHtml, /Gather Elder Faction Support/);
    assert.match(revealedHtml, /bio-ambition-travel/);
    assert.match(revealedHtml, /data-entity-key="l2"/);
    assert.match(revealedHtml, /Thanh Phong Thành/);
    assert.match(revealedHtml, /ETA 2s/);
    assert.match(revealedHtml, /Băng Tâm Đạo Mạch/);
    assert.match(revealedHtml, /data-entity-key="s1"/);

    // Fallen epitaph wires top-level Rust fields + floored lived years
    const fallenHtml = renderToStaticMarkup(
      createElement(CharacterBiographyTab, {
        data: makeChar({
          alive: false,
          is_player: false,
          age: 142.8,
          epitaph_year: 215,
          epitaph_cause: "duel_kill",
          epitaph_killer_id: "p9",
          epitaph_killer_name: "Huyết Ma",
          biography_events: [],
        }),
        lang: "en",
      }),
    );
    assert.match(fallenHtml, /Lived 142 Years/);
    assert.match(fallenHtml, /Y215/);
    assert.match(fallenHtml, /data-entity-key="p9"/);
    assert.match(fallenHtml, /Huyết Ma/);
  });
});

describe("Wave 5B-3a Remediation Contracts (RC-W5B3A-02..07)", () => {
  it("RC-W5B3A-02: blocks dead & Peek Observer mutations across Overview, Combat & Equipment", () => {
    const hpPill = { item_id: "p_hx", name: "Hồi Xuân Đan", template_id: "hoi_xuan_dan" };
    assert.equal(canMutatePlayerCharacter({ is_player: true, alive: true }, false), true);
    assert.equal(canMutatePlayerCharacter({ is_player: true, alive: false }, false), false);
    assert.equal(canMutatePlayerCharacter({ is_player: true, alive: true }, true), false);
    assert.equal(canMutatePlayerCharacter({ is_player: false, alive: true }, false), false);

    const deadGuard = evaluateQuickHealSafety(hpPill, {
      hpCur: 0,
      hpMax: 800,
      hpRatio: 0,
      danDoc: 0,
      danDocImmune: false,
      alive: false,
      observerMode: false,
    });
    assert.equal(deadGuard.guardCode, "dead");
    assert.equal(deadGuard.blockedUnavailable, true);
    assert.equal(deadGuard.requiresConfirm, false);

    const obsGuard = evaluateQuickHealSafety(hpPill, {
      hpCur: 400,
      hpMax: 800,
      hpRatio: 0.5,
      danDoc: 0,
      danDocImmune: false,
      alive: true,
      observerMode: true,
    });
    assert.equal(obsGuard.guardCode, "observer_mode");
    assert.equal(obsGuard.blockedUnavailable, true);
    assert.equal(obsGuard.requiresConfirm, false);

    const livingPlayer = makeChar({
      is_player: true,
      alive: true,
      stage: 3,
      hp_cur: 400,
      hp_max: 800,
      quick_heal_pills: [{ item_id: "p_hx", name: "Hồi Xuân Đan", qty: 2 }],
    });
    const deadPlayer = makeChar({
      is_player: true,
      alive: false,
      stage: 3,
      hp_cur: 0,
      hp_max: 800,
      quick_heal_pills: [{ item_id: "p_hx", name: "Hồi Xuân Đan", qty: 2 }],
    });

    // Control: living mortal player DOES show mutation controls (non-tautological baseline)
    const livingOv = renderToStaticMarkup(
      createElement(CharacterOverviewTab, { data: livingPlayer, lang: "en", observerMode: false }),
    );
    assert.match(livingOv, /vitals-quick-heal-row/);
    assert.match(livingOv, /btn-change-cong-phap-main/);
    assert.match(livingOv, /overview-bottleneck-panel/);

    const livingCombat = renderToStaticMarkup(
      createElement(CharacterCombatTab, { data: livingPlayer, lang: "en", observerMode: false }),
    );
    assert.match(livingCombat, /character-plain-arts-section/);
    assert.match(livingCombat, /char-talisman-pouch/);
    assert.match(livingCombat, /btn-char-inline-place-art/);

    const livingEquip = renderToStaticMarkup(
      createElement(CharacterEquipmentTab, { data: livingPlayer, lang: "en", observerMode: false }),
    );
    assert.match(livingEquip, /<button[^>]*data-testid="empty-gear-slot-armour-0"/);
    assert.doesNotMatch(
      livingEquip,
      /<button[^>]*disabled=""[^>]*data-testid="btn-equipment-edit-formation"/,
    );

    // Dead player & Peek Observer player MUST hide/disable all mortal mutation controls
    for (const [caseName, ch, obs] of [
      ["dead player", deadPlayer, false],
      ["Peek Observer player", livingPlayer, true],
    ] as const) {
      const ovHtml = renderToStaticMarkup(
        createElement(CharacterOverviewTab, { data: ch, lang: "en", observerMode: obs }),
      );
      assert.doesNotMatch(ovHtml, /vitals-quick-heal-row/, `${caseName}: Quick Heal hidden`);
      assert.doesNotMatch(ovHtml, /btn-change-cong-phap-main/, `${caseName}: Công Pháp Change hidden`);
      assert.doesNotMatch(ovHtml, /overview-bottleneck-panel/, `${caseName}: Breakthrough panel hidden`);

      const combatHtml = renderToStaticMarkup(
        createElement(CharacterCombatTab, { data: ch, lang: "en", observerMode: obs }),
      );
      assert.doesNotMatch(combatHtml, /character-plain-arts-section/, `${caseName}: Plain Arts hidden`);
      assert.doesNotMatch(combatHtml, /char-talisman-pouch/, `${caseName}: Talisman Pouch hidden`);
      assert.doesNotMatch(combatHtml, /btn-char-inline-place-art/, `${caseName}: Inline place art hidden`);
      assert.match(
        combatHtml,
        /<button[^>]*disabled=""[^>]*data-testid="btn-character-formation"/,
        `${caseName}: Formation Board button disabled`,
      );
      assert.match(
        combatHtml,
        /<button[^>]*disabled=""[^>]*data-testid="btn-lay-when-foreseen"/,
        `${caseName}: Lay When Foreseen disabled`,
      );

      const equipHtml = renderToStaticMarkup(
        createElement(CharacterEquipmentTab, { data: ch, lang: "en", observerMode: obs }),
      );
      assert.match(
        equipHtml,
        /<div[^>]*data-testid="empty-gear-slot-armour-0"/,
        `${caseName}: empty gear slot renders non-clickable div`,
      );
      assert.doesNotMatch(
        equipHtml,
        /<button[^>]*data-testid="empty-gear-slot-armour-0"/,
        `${caseName}: empty gear slot must not render button`,
      );
      assert.match(
        equipHtml,
        /<button[^>]*disabled=""[^>]*data-testid="btn-equipment-edit-formation"/,
        `${caseName}: Equipment Edit button disabled`,
      );
    }

    const routeSrc = readChar("route.tsx");
    assert.match(routeSrc, /<CharacterOverviewTab[\s\S]*?observerMode=\{sim\.observerModeActive\}/);
    assert.match(routeSrc, /<CharacterBiographyTab[\s\S]*?observerMode=\{sim\.observerModeActive\}/);
    assert.match(routeSrc, /<CharacterCombatTab[\s\S]*?observerMode=\{sim\.observerModeActive\}/);
    assert.match(routeSrc, /<CharacterEquipmentTab[\s\S]*?observerMode=\{sim\.observerModeActive\}/);
  });

  it("RC-W5B3A-03: computes Fate Longevity Ladder columns from right-column width and guards overflow", () => {
    assert.equal(resolveFateLadderCols(760, false), 3);
    assert.equal(resolveFateLadderCols(1150, false), 5);
    assert.equal(resolveFateLadderCols(440, true), 3);
    assert.equal(resolveFateLadderCols(520, true), 5);
    assert.equal(resolveFateLadderCols(0, false), 5);

    const fateHtml = renderToStaticMarkup(createElement(CharacterFateTab, { data: makeChar(), lang: "en" }));
    assert.match(fateHtml, /data-testid="fate-longevity-ladder"[^>]*data-cols="5"/);
    assert.match(fateHtml, /data-testid="fate-ladder-tile-1"[^>]*min-width:0/);
    assert.match(fateHtml, /overflow-wrap:anywhere/);
  });

  it("RC-W5B3A-04: keys CharacterBioChronicleSection by data.person_id to reset local filter/page state", () => {
    const bioSrc = readChar("CharacterBiographyTab.tsx");
    assert.match(bioSrc, /<CharacterBioChronicleSection[\s\S]*?key=\{data\.person_id\}/);
  });

  it("RC-W5B3A-05: disables Talk/Gift when interact === null and guards stale async command write-back", () => {
    const livingNoInteract = makeChar({
      person_id: "p_beast_1",
      name: "Thanh Loan",
      is_player: false,
      alive: true,
      interact: null,
    });
    const guards = resolveNpcQuickActionGuards(livingNoInteract, "en");
    assert.ok(guards.talkDisabledReason !== null && guards.talkDisabledReason.length > 0);
    assert.ok(guards.giftDisabledReason !== null && guards.giftDisabledReason.length > 0);

    const html = renderToStaticMarkup(
      createElement(CharacterNpcActionBar, {
        data: livingNoInteract,
        lang: "en",
        effectiveTab: "overview",
        onOpenInteract: () => undefined,
      }),
    );
    assert.match(html, /<button[^>]*disabled=""[^>]*data-testid="btn-npc-c5-talk"/);
    assert.match(html, /<button[^>]*disabled=""[^>]*data-testid="btn-npc-c5-gift"/);

    for (const file of [
      "CharacterNpcActionBar.tsx",
      "CharacterOverviewVitalsCard.tsx",
      "CharacterOverviewCongPhapCard.tsx",
    ]) {
      const src = readChar(file);
      assert.match(src, /activePersonRef/, `${file} must track activePersonRef`);
      assert.match(src, /reqSeqRef/, `${file} must track reqSeqRef`);
      assert.match(
        src,
        /activePersonRef\.current !== targetPersonId \|\| reqSeq !== reqSeqRef\.current/,
        `${file} must drop stale async write-back after await`,
      );
    }
  });

  it("RC-W5B3A-06: enforces Math.floor parity on Vitals HP, dan_doc penalty %, and Formation Spirit Stones", () => {
    const vitalsHtml = renderToStaticMarkup(
      createElement(CharacterOverviewVitalsCard, {
        data: makeChar({ hp_cur: 499.6, hp_max: 670.6, dan_doc: 199.4 }),
        lang: "en",
        layoutMode: "full",
      }),
    );
    assert.match(vitalsHtml, /499 \/ 670/);
    assert.doesNotMatch(vitalsHtml, /500 \/ 671/);
    assert.match(vitalsHtml, /99% pill penalty/);
    assert.doesNotMatch(vitalsHtml, /100% pill penalty/);

    assert.equal(formatStoneCount(99.6, "en"), "99");
    const formHtml = renderToStaticMarkup(
      createElement(CharacterCombatFormationSection, {
        data: makeChar({ balance_lt: 99.6 }),
        lang: "en",
        locked: false,
      }),
    );
    assert.match(formHtml, /0 \/ 99 LT/);
    assert.doesNotMatch(formHtml, /0 \/ 100 LT/);
  });

  it("RC-W5B3A-07: normalizes IDLE CULTIVATING and residual ALL-CAPS ambition tokens across locales", () => {
    assert.equal(
      formatAmbitionGoalLabel("IDLE CULTIVATING", null, 4, "en"),
      "Cultivating steadily in Deity Transformation",
    );
    assert.equal(
      formatAmbitionGoalLabel("IDLE_CULTIVATING", null, 4, "en"),
      "Cultivating steadily in Deity Transformation",
    );
    assert.equal(
      formatAmbitionGoalLabel("SEEK_BREAKTHROUGH_PILL", null, 2, "en"),
      "Seek Breakthrough Pill",
    );
    assert.equal(formatAmbitionGoalLabel("Usurp Elder Seat", null, 2, "en"), "Usurp Elder Seat");
    assert.equal(
      formatAmbitionGoalLabel("Tranh đoạt vị trí Trưởng lão", null, 2, "vi"),
      "Tranh đoạt vị trí Trưởng lão",
    );
    assert.equal(
      formatAmbitionGoalLabel("争夺长老之位", null, 2, "zh_CN"),
      "争夺长老之位",
    );

    const idleAmb: CharacterAmbitionDto = {
      visible: true,
      visibility_reason: "observer",
      goal_id: "idle_cultivating",
      goal_label: "IDLE CULTIVATING",
      goal_desc: null,
      arc_id: null,
      milestone_kind: null,
      milestone_label: null,
      milestone_progress: null,
      milestone_duration: null,
      traveling: false,
      travel_dest_id: null,
      travel_dest_name: null,
      travel_eta_seasons: null,
    };
    const bioHtml = renderToStaticMarkup(
      createElement(CharacterBiographyTab, {
        data: makeChar({
          is_player: false,
          person_id: "p2",
          realm_index: 4,
          ambition: idleAmb,
          biography_events: [],
        }),
        lang: "en",
        observerMode: true,
      }),
    );
    assert.doesNotMatch(bioHtml, /IDLE CULTIVATING/);
    assert.match(bioHtml, /Cultivating steadily in Deity Transformation/);
  });
});
