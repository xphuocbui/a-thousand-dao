/**
 * Wave 25c UI/UX & Visual Parity Regression Suite for:
 * 1. Fight Screen + FormationBoard (`FightPrepOverlay`, `FighterCardView`, `HitBreakdownPanel`,
 *    Art-Slot Log Filter, `CompanionsStrip`, `PhuBaoFightSlot`/`TalismanSlot`, Live Art-Slot
 *    Tooltips, Rosewood Telegraph Tooltips, Uncapped Autopsy + Multi-Reason + Clickable Metrics,
 *    FightLogDrawer Summary default, 26+ Custom Array Figures + `nd.pos` + `adj`/`feed` links +
 *    Guard Policy Layers + Talisman Pouch / Phù Bảo Guard Inspector + Plain Row Priority).
 * 2. Heavenly Tribulation (CRITICAL `Starting Vitality` HP ratio fix, Wave-by-Wave Result View,
 *    `no_heal` Suppressed Heal Sources + Sanctuary Rest Pulses, Odds Breakdown + Pavilion +
 *    Protector + Post-Fail Backlash, Full `YOUR SETUP`, `AscensionSanctuaryCard`, zero `title=`).
 * 3. Succession (Interactive Rebirth Flow w/ 6 Thiên Phú & 5 Elements & 8 Variants + Origins +
 *    Paid Lineages, Cave Abode Escrow + Priority Heirlooms uncapped + Protected Planted Herbs,
 *    `KeepWatchingModal` + Starter-Watch Picker, Karma Breakdown + Extra Perks, Rich Heir
 *    Tooltips + zero `title=` on `heir-inspect`).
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
  CharacterView,
  FightPlaybackView,
  FormationBoardView,
  LogRowDto,
  TribulationDetailView,
} from "@ttd/bridge-types";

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
    if (url.startsWith("file:") && url.endsWith(".css")) {
      return { format: "module", source: "export default {};", shortCircuit: true };
    }
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      let raw = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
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
const WEB_SRC = path.resolve(HERE, "../src");

const { FightPrepOverlay, estimatePreFightOddsPct } = await import("../src/ui/windows/fight/FightPrepOverlay.js");
const { FighterCardView } = await import("../src/ui/windows/fight/FighterCardView.js");
const { HitBreakdownPanel, computeHitBreakdownNumbers } = await import("../src/ui/windows/fight/HitBreakdownPanel.js");
const { CompanionsStrip } = await import("../src/ui/windows/fight/CompanionsStrip.js");
const { TalismanPhuBaoStrip } = await import("../src/ui/windows/fight/TalismanPhuBaoStrip.js");
const { FightTelegraphStrip } = await import("../src/ui/windows/fight/FightTelegraphStrip.js");
const { AutopsyMetricGrid, groupMissedCasts } = await import("../src/ui/windows/fight/AutopsyMetricGrid.js");
const { FightLogDrawer } = await import("../src/ui/windows/fight/FightLogDrawer.js");
const { FormationCanvasSvg } = await import("../src/ui/windows/fight/FormationCanvasSvg.js");
const { FormationGuardInspector } = await import("../src/ui/windows/fight/FormationGuardInspector.js");
const {
  buildDiagramGeometry,
  describeGuardPolicyLayers,
  generateFigureWorldPolylines,
} = await import("../src/ui/windows/fight/formation_figures.js");
const { computeLiveArtStatsMap } = await import("../src/ui/windows/fight/fight_live_art_stats.js");
const { buildVerdictSummary, computeFighterTraySummary } = await import("../src/ui/windows/fight/fight_dashboard_data.js");

const {
  buildTribulationResultPayload,
  collectSuppressedHealSources,
  computeTribulationOddsDetails,
  resolveStartingVitalityPct,
} = await import("../src/ui/windows/tribulation/tribulation_logic.js");
const { TribulationConfirmGrid } = await import("../src/ui/windows/tribulation/TribulationConfirmGrid.js");
const { TribulationResultView } = await import("../src/ui/windows/tribulation/TribulationResultView.js");
const { TribulationPrepControls } = await import("../src/ui/windows/tribulation/TribulationPrepControls.js");

const {
  CUSTOM_VARIANTS,
  buildKarmaBreakdownEntries,
  qualifiesCustomVariant,
} = await import("../src/ui/windows/succession/succession_logic.js");
const {
  SuccessionRebirthPanel,
  createInitialRebirthConfig,
} = await import("../src/ui/windows/succession/SuccessionRebirthPanel.js");
const { SuccessionEstateEscrowPanel } = await import("../src/ui/windows/succession/SuccessionEstateEscrowPanel.js");
const { KeepWatchingModal } = await import("../src/ui/windows/succession/KeepWatchingModal.js");
const { SuccessionKarmaBar } = await import("../src/ui/windows/succession/SuccessionKarmaBar.js");
const { SuccessionHeirsSection } = await import("../src/ui/windows/succession/SuccessionHeirGrid.js");

function makeRow(overrides: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">): LogRowDto {
  return {
    other: overrides.side === "A" ? "B" : "A",
    hit_kind: "elem",
    values: [150, 90, 500, 80, 410, 60, 0, 25, 15, 12],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makePlayback(): FightPlaybackView {
  return {
    fight_id: "w25c-fight",
    seed: "777",
    win_code: "A",
    ending: 0,
    duration_ms: 6000,
    side_a: {
      side: "A", person_id: "p1", name: "Hàn Lập", realm_index: 2, portrait_path: null,
      element: "wood", hp_max: 1200, qi_max: 400, hp_end: 820, qi_end: 140,
      dealt: 950, healed: 0, ward_paid: 35, down: false, fled: false,
      root_elements: ["wood", "water"],
      death_refusal_source: "Jade Talisman",
      has_dipper: true,
      has_soul_art: true,
    },
    side_b: {
      side: "B", person_id: "p2", name: "Mặc Cư Nhân", realm_index: 2, portrait_path: null,
      element: "metal", hp_max: 950, qi_max: 320, hp_end: 0, qi_end: 0,
      dealt: 380, healed: 0, ward_paid: 0, down: true, fled: false,
    },
    log_rows: [
      makeRow({ index: 0, t_ms: 400, kind: "art", side: "A", name: "thanh_truc_kiem", values: [25, 400, 375] }),
      makeRow({ index: 1, t_ms: 600, kind: "hit", side: "A", other: "B", name: "thanh_truc_kiem", values: [220, 160, 790, 320, 1200, 375, 1, 30, 10, 14] }),
      makeRow({ index: 2, t_ms: 1500, kind: "step", side: "A", name: "thanh_truc_kiem", values: [2, 3] }),
      makeRow({ index: 3, t_ms: 1900, kind: "empower", side: "A", name: "thanh_truc_kiem", values: [1, 4500] }),
      makeRow({ index: 4, t_ms: 2800, kind: "fatigue", side: "A", other: null, name: "fatigue", values: [20, 900, 0] }),
      makeRow({ index: 5, t_ms: 3600, kind: "art", side: "A", name: "thanh_truc_kiem", values: [30, 0, 0] }),
    ],
    autopsy: [],
    missed_casts: [
      { side: "A", art_id: "art_one", first_reason: "no_qi", first_t_ms: 1200, count: 3 },
      { side: "A", art_id: "art_one", first_reason: "stunned", first_t_ms: 1800, count: 1 },
      { side: "A", art_id: "art_two", first_reason: "cooldown", first_t_ms: 2100, count: 2 },
      { side: "A", art_id: "art_three", first_reason: "sealed", first_t_ms: 2500, count: 1 },
      { side: "A", art_id: "art_four", first_reason: "no_charges", first_t_ms: 3100, count: 1 },
    ],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
  };
}

describe("Wave 25c — Fight Screen & FormationBoard Parity", () => {
  it("renders Pre-Fight Prep Overlay (two-col Enemy Intel, Odds, Presets, Companions, Phù Bảo Latch, Belt, Dao Prep, Pure-Arena)", () => {
    const pb = makePlayback();
    assert.ok(estimatePreFightOddsPct(pb) >= 50);
    const html = renderToStaticMarkup(
      createElement(FightPrepOverlay, {
        client: null,
        playback: pb,
        formationView: null,
        pureArena: false,
        situation: "foreseen",
        lang: "en",
        onClose: () => undefined,
        onOpenFormationEditor: () => undefined,
        onBeginFight: () => undefined,
      }),
    );
    assert.match(html, /fight-prep-overlay/);
    assert.match(html, /prep-enemy-intel/);
    assert.match(html, /prep-odds-preview/);
    assert.match(html, /prep-formation-presets/);
    assert.match(html, /prep-companions/);
    assert.match(html, /prep-talismans/);
    assert.match(html, /prep-phu-bao-latch/);
    assert.match(html, /prep-combat-belt/);
    assert.match(html, /btn-prep-begin-fight/);

    const pureHtml = renderToStaticMarkup(
      createElement(FightPrepOverlay, {
        client: null, playback: pb, formationView: null, pureArena: true, lang: "en",
        onClose: () => undefined, onOpenFormationEditor: () => undefined, onBeginFight: () => undefined,
      }),
    );
    assert.match(pureHtml, /prep-pure-arena-banner/);
  });

  it("renders 404px FighterCardView dossier & HitBreakdownPanel step-by-step math", () => {
    const pb = makePlayback();
    const trayA = computeFighterTraySummary(pb, "A", 2000, 0.8, 0.6, "en");
    const dossierHtml = renderToStaticMarkup(
      createElement(FighterCardView, {
        side: "A",
        look: pb.side_a,
        name: pb.side_a.name,
        realmIndex: pb.side_a.realm_index,
        element: pb.side_a.element,
        portraitUrl: null,
        tray: trayA,
        qiReserveShare: 0.15,
        formationLabel: "Long Serpent Line",
        observedArts: ["thanh_truc_kiem"],
        lang: "en",
      }),
    );
    assert.match(dossierHtml, /fighter-dossier-card-a/);
    assert.match(dossierHtml, /width:404px/);
    assert.match(dossierHtml, /Linh Căn/);
    assert.match(dossierHtml, /Divine Sense/);
    assert.match(dossierHtml, /Soul Res/);
    assert.match(dossierHtml, /Long Serpent Line/);

    const hitRow = pb.log_rows[1]!;
    const nums = computeHitBreakdownNumbers(hitRow);
    assert.equal(nums.rawIn, 220);
    assert.equal(nums.wardSoak, 30);
    assert.equal(nums.bodySoak, 10);
    assert.equal(nums.hpLost, 160);
    assert.equal(nums.stoppedByResBlock, 20);
    assert.equal(nums.wardQiDrain, 14);
    assert.equal(nums.defenderHpAfter, 790);

    const bdHtml = renderToStaticMarkup(
      createElement(HitBreakdownPanel, {
        row: hitRow, attackerName: "Hàn Lập", defenderName: "Mặc Cư Nhân", lang: "en", onClose: () => undefined,
      }),
    );
    assert.match(bdHtml, /hit-breakdown-panel/);
    assert.match(bdHtml, /hit-breakdown-hp-lost/);
    assert.match(bdHtml, /Soaked by ward shields/);
    assert.match(bdHtml, /Soaked by body shield/);
  });

  it("renders CompanionsStrip (+N overflow), PhuBaoFightSlot/TalismanSlot, zero title= on FightTelegraphStrip, uncapped Autopsy & Summary-default FightLogDrawer", () => {
    const pb = makePlayback();
    const compHtml = renderToStaticMarkup(
      createElement(CompanionsStrip, {
        side: "A",
        companions: [
          { id: "c1", name: "Phệ Kim Trùng", kind: "Swarm", count: 12, intervalSec: 1.5 },
          { id: "c2", name: "Huyền Quy", kind: "Beast", count: 1, intervalSec: 2.5 },
          { id: "c3", name: "Hỏa Phượng", kind: "Beast", count: 1, intervalSec: 2.1 },
          { id: "c4", name: "Thanh Loan", kind: "Beast", count: 1, intervalSec: 1.9 },
          { id: "c5", name: "Bạch Hổ", kind: "Beast", count: 1, intervalSec: 2.2 },
        ],
        lang: "en",
      }),
    );
    assert.match(compHtml, /companions-strip-a/);
    assert.match(compHtml, /companion-tile-a-0/);
    assert.match(compHtml, /companion-overflow-a/);
    assert.match(compHtml, /\+1/);

    const slotHtml = renderToStaticMarkup(
      createElement(TalismanPhuBaoStrip, {
        side: "A",
        phuBao: { name: "Hoàng Kim Ấn", charges: 2, maxCharges: 3, armed: true, realmGap: 1, windupPct: 45 },
        talismans: [
          { id: "t1", kind: "kim_cuong", name: "Kim Cương Phù", remaining: 2, tier: 2 },
          { id: "t2", kind: "than_hanh", name: "Thần Hành Phù", remaining: 1, tier: 1 },
        ],
        lang: "en",
      }),
    );
    assert.match(slotHtml, /phu-bao-fight-slot-a/);
    assert.match(slotHtml, /phu-bao-windup-a/);
    assert.match(slotHtml, /2\/3/);
    assert.match(slotHtml, /talisman-slot-a-kim_cuong/);
    assert.match(slotHtml, /talisman-slot-a-than_hanh/);

    // Zero native HTML `title=` on FightTelegraphStrip
    const teleHtml = renderToStaticMarkup(
      createElement(FightTelegraphStrip, {
        side: "A",
        telegraphs: {
          rhythm: "composed",
          stances: ["Sword"],
          modePills: [],
          deathRefusal: "armed",
          deathRefusalSource: "Jade Talisman",
          thresholdNotches: [0.25],
          wardIntents: ["canopy"],
          soul: { visible: true, cur: 90, max: 100, ratio: 0.9, parityRatio: 0.8 },
          slots: [
            { kind: "dipper", key: "dip", stars: 5, maxStars: 7, eastReady: false, nearCashout: false, pulseGold: false, lost: false },
            { kind: "empower", key: "emp", artId: "thanh_truc_kiem", label: "Next Sword", count: 1 },
          ],
        },
        lang: "en",
      }),
    );
    assert.equal(/\btitle="/.test(teleHtml), false, "FightTelegraphStrip must have zero native title= attributes");

    // Live art stats map populates fired, damage, charge, step, empowered, holdReason
    const liveStats = computeLiveArtStatsMap(pb, "A", 2000, [
      { art_id: "thanh_truc_kiem", name: "Thanh Trúc Kiếm", element: "wood", cooldown_s: 3.0, group: "sword", guard_mode: "hp_le_50" },
    ]);
    const st = liveStats.get("thanh_truc_kiem");
    assert.ok(st !== undefined);
    assert.equal(st.firedCount, 1);
    assert.equal(st.damageSoFar, 160);
    assert.equal(st.stepCur, 2);
    assert.equal(st.stepMax, 3);
    assert.equal(st.empowered, true);

    // Autopsy uncapped missed casts (4 distinct arts > 3) + multi-reason `+1` + clickable Qi/Fatigue metrics
    const grouped = groupMissedCasts(pb.missed_casts);
    assert.equal(grouped.length, 4);
    assert.equal(grouped[0]!.reasonsBreakdown.length, 2);
    // Rust wire `by_reason` breakdown takes precedence over legacy `reasons`
    const wireGrouped = groupMissedCasts([
      { side: "A", art_id: "wire_art", first_reason: "no_qi", first_t_ms: 900, count: 4, by_reason: { no_qi: 3, stunned: 1 } },
    ]);
    assert.equal(wireGrouped[0]!.reasonsBreakdown.length, 2);
    assert.equal(wireGrouped[0]!.totalCount, 4);
    const verdict = buildVerdictSummary(pb, true, "en");
    assert.equal(verdict.firstFatigueMs, 2800);
    assert.equal(verdict.firstQiDryMs, 3600);
    const metricHtml = renderToStaticMarkup(
      createElement(AutopsyMetricGrid, {
        verdict, missedCasts: pb.missed_casts, lang: "en", onSeekMs: () => undefined,
      }),
    );
    assert.match(metricHtml, /btn-autopsy-metric-qi/);
    assert.match(metricHtml, /btn-autopsy-metric-fatigue/);
    assert.match(metricHtml, /autopsy-missed-row-3/, "Must render 4th missed cast (no .slice(0, 3) cap)");
    assert.match(metricHtml, /autopsy-missed-multi-0/, "Must render +N multi-reason badge");

    // FightLogDrawer defaults to Summary mode + displays artFilter banner when set
    const logHtml = renderToStaticMarkup(
      createElement(FightLogDrawer, {
        playback: pb,
        tMs: 4000,
        artFilter: { side: "A", artId: "thanh_truc_kiem", label: "Thanh Trúc Kiếm" },
        onClearArtFilter: () => undefined,
        onSeekMs: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.match(logHtml, /fight-log-art-filter-banner/);
    assert.match(logHtml, /btn-fight-log-clear-art-filter/);
    assert.match(logHtml, />Summary</);
  });

  it("renders all 26+ custom FormationBoard array figures, real nd.pos, adj/feed links, warnings, L<n>, Okabe-Ito shapes, and Guard Inspector + Plain Row", () => {
    const allShapes = [
      "circle", "arc", "poly", "chevron", "wave", "spiral", "taiji", "star", "rays",
      "trigrams", "petals", "wheel", "sword", "branch", "zigzag", "mountains", "gates",
      "strings", "flame", "crystal", "net", "cloud", "bell", "crescent", "grid", "band",
      "vajra", "lanterns", "drill", "wings", "cauldron", "swirl",
    ];
    for (const shape of allShapes) {
      const polys = generateFigureWorldPolylines({
        shape, c: [0, 0], from: [-1, 0], to: [1, 0], points: [[0, 0], [1, 1], [2, 0]],
        r: 1, r0: 0.2, r1: 1, a0: 0, a1: 180, n: 5, step: 2, w: 0.3, h: 0.5, rings: 2, spokes: 6, arms: 3,
      });
      assert.ok(polys.length >= 1, `figure shape '${shape}' must emit at least 1 polyline`);
    }

    const diagramsJson = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/crafting_diagrams.json"), "utf8"),
    ) as { diagrams: Array<{ id: string; name: string; grade: number; nodes: []; links: []; figure: [] }> };
    const serpent = diagramsJson.diagrams.find((d) => d.id === "truong_xa")!;
    const boardView: FormationBoardView = {
      person_id: "p1", preset_slot: "foreseen", active_diagram_id: "truong_xa", lay_mode: "auto",
      stone_fuel_cost: 30, qi_reserve_share: 0.12, diagrams: [{ id: "truong_xa", name: "Long Serpent Line", grade: 1, realm_min: 0, skill_min: 0, unlocked: true, slot_count: 2 }],
      slots: [
        { slot_index: 0, polarity: "plus", condition: "hp_le_50", art_id: "a1", art_name: "Blade", feeds_to: [1] },
        { slot_index: 1, polarity: "minus", condition: null, art_id: null, art_name: null, feeds_to: [] },
        { slot_index: 2, polarity: "cond", condition: null, art_id: null, art_name: null, feeds_to: [] },
      ],
      art_pool: [], armed_belt_pills: [], si_available_tags: [], prep_choices: [],
    };
    const geom = buildDiagramGeometry(serpent, boardView.slots);
    assert.ok(geom.figurePaths.length > 0);
    assert.equal(describeGuardPolicyLayers("hp_le_50", "qi_ge_25", true).badgeText, "User · Innate · Gate");

    const canvasHtml = renderToStaticMarkup(
      createElement(FormationCanvasSvg, {
        view: boardView, activeDiag: boardView.diagrams[0]!, catalogEntry: serpent,
        preset: "foreseen", safeSlotIndex: 0, locale: "en", onSelectSlot: () => undefined,
      }),
    );
    assert.match(canvasHtml, /formation-board-bagua-watermark/);
    assert.match(canvasHtml, /formation-custom-figures/);
    assert.match(canvasHtml, /formation-power-badge/);
    assert.match(canvasHtml, /formation-preset-badge/);
    assert.match(canvasHtml, /formation-node-warning-1/);
    assert.match(canvasHtml, /formation-node-locked-2/);
    assert.match(canvasHtml, /data-polarity-shape="diamond"/);
    assert.match(canvasHtml, /data-polarity-shape="square"/);
    assert.match(canvasHtml, /formation-feed-pill-0-1/);

    const inspHtml = renderToStaticMarkup(
      createElement(FormationGuardInspector, {
        locale: "en",
        disabled: false,
        talismanDetail: {
          player_id: "p1", sealing_exhaustion_seasons: 0, active_sealing_job: null,
          active_sealing_job_paused: false, phu_bao_blind_auto_arm: true, phu_bao_safety_latch: true,
          patterns: [], sealable_arts: [], player_realm_index: 1,
          talismans: [
            { item_id: "pb1", template_id: "pb_1", name: "Hoàng Kim Ấn", tier: 2, qty: 1, charges: 2, max_charges: 3, is_phu_bao: true, reserved: false, consigned: false, use_kind: "phu_bao", active: true, guard_rule: "auto", active_contexts: ["combat"], slotted: true },
            { item_id: "t1", template_id: "kim_cuong", name: "Kim Cương Phù", tier: 1, qty: 2, charges: 2, max_charges: 2, is_phu_bao: false, reserved: false, consigned: false, use_kind: "prep_defense", active: true, guard_rule: "auto", active_contexts: ["combat"], slotted: true },
          ],
        },
        plainArts: [{ art_id: "a1", name: "Sword Slash" }, { art_id: "a2", name: "Flame Palm" }],
        onToggleBlindAutoArm: () => undefined,
        onToggleSafetyLatch: () => undefined,
        onMovePlainArt: () => undefined,
      }),
    );
    assert.match(inspHtml, /formation-talisman-pouch/);
    assert.match(inspHtml, /formation-phu-bao-inspector/);
    assert.match(inspHtml, /formation-pb-pips/);
    assert.match(inspHtml, /formation-plain-row-controls/);
    assert.match(inspHtml, /btn-plain-art-up-a2/);
  });
});

describe("Wave 25c — Heavenly Tribulation Parity", () => {
  it("CRITICAL FIX: Starting Vitality reads true HP ratio and NEVER subtracts charData.dan_doc", () => {
    const trib: TribulationDetailView = {
      person_id: "p1", current_realm_index: 2, target_realm_index: 3, target_realm_name: "Nascent Soul",
      boss_id: "tk_kim_loi_ton", boss_name: "Kim Lôi Tôn", strike_waves: 3, survival_estimate: 0.65,
      pending: false, replay_fight_id: "f_trib_1", rewards: [], prep_notes: [], pha_canh_count: 1, burn_life_available: true,
      pavilion_label: "Tĩnh Thất", pavilion_fee_lt: 80, pavilion_affordable: true, pavilion_backlash_mult: 0.5,
      protector_name: "Lâm Tố", protector_tu_vi_loss_mult: 0.7, protector_tam_ma_gain_mult: 0.7,
      last_survived: true, last_fatal: false,
      result_waves: [1, 2, 3].map((wave) => ({
        wave, boss_id: "tk_kim_loi_ton", boss_name: "Kim Lôi Tôn", cleared: true, ending: "victory", seconds: 9.5,
        hp_end: 1200 - wave * 150, hp_max: 1200, qi_end: 300, qi_max: 400, replay_fight_id: `f_trib_1_w${wave}`,
      })),
    };
    const toxicChar: CharacterView = {
      person_id: "p1", name: "Hàn Lập", nickname: null, is_player: true, alive: true,
      age: 120, lifespan_max: 500, realm_index: 2, realm_name: "Golden Core", stage: 3, level: 80,
      tu_vi: 1000, dan_doc: 85, tam_ma: 15, sect_id: null, sect_name: null, sect_rank: null,
      location_id: "l1", location_name: "Peak", balance_lt: 900, combat_rating: 1200,
      stats: [{ key: "healing_pct", label: "Healing Bonus", unit: "pct", total: 25, breakdown: { label_key: "healing_pct", total: 25, steps: [] } }],
      cong_phap: [], gear: [], traits: [], ties: [],
      formation: { preset_slot: "foreseen", diagram_id: "truong_xa", diagram_name: "Long Serpent Line", slotted_arts: 2 },
      co_residing: false, known_manuals: [],
      plain_arts: [{ art_id: "hoi_phuc_quyet", name: "Healing Mist" }, { art_id: "kiem_quyet", name: "Sword Art" }],
      qualified_variant_elems: [],
      breakthrough_quote: {
        at_bottleneck: true, is_pill: true, condition_met: true, condition_kind: "tam_ma_max", condition_text: "heart demon 15.00, at most 60",
        pill_id: "i9", pill_rank: 1, chance_pct: 65, chance_with_talisman_pct: 70, bare_chance_pct: 12, talisman_bonus_pp: 5, talisman_effective_pp: 5,
        extras_pp: 14, effective_extras_pp: 10.4, soft_knee_pp: 6, ceiling_pp: 10, overflow_pp: 4, backlash_mitigation_frac: 0.1667,
        fail_tam_ma_gain: 18, projected_fail_tam_ma: 93, backlash_after_fail_pct: 41, lethal_threshold: 90, failure_is_lethal: true, lethal_chance_pct: 14.4,
        burn_life_available: true, burn_age_cost: 12, retry_chance_pct: 50, combined_chance_pct: 81.2, cap22_active: false,
        pavilion_active: true, pavilion_label: "Tĩnh Thất", pavilion_fee_lt: 80, pavilion_affordable: true, pavilion_backlash_mult: 0.5,
        protector_name: "Lâm Tố", protector_tu_vi_loss_mult: 0.7, protector_tam_ma_gain_mult: 0.7,
      },
    };
    // With dan_doc = 85 and full HP, vitality MUST be 100% (never 15%!).
    assert.equal(resolveStartingVitalityPct(trib, toxicChar), 100);
    // Explicit vitality = 0.72 -> 72%.
    assert.equal(resolveStartingVitalityPct({ ...trib, vitality: 0.72 }, toxicChar), 72);

    // No-heal waste audit finds both Healing Mist art & Healing Bonus stat
    const suppressed = collectSuppressedHealSources(trib, toxicChar);
    assert.ok(suppressed.length >= 2);
    const odds = computeTribulationOddsDetails(trib, toxicChar, { useTalisman: false, burnLife: true, lang: "en" });
    assert.equal(odds.effectiveChancePct, 65);
    assert.equal(odds.burnLifeCombinedPct, 81.2);
    assert.equal(odds.pavilion?.backlashCutPct, 50);

    const gridHtml = renderToStaticMarkup(
      createElement(TribulationConfirmGrid, {
        data: trib, charData: toxicChar, abodeArrayLevel: 2, useTalisman: true, burnLife: true,
        isPeakRealm: true, isHeavenlyTribulation: true, bossRevealed: true,
        bossPortraitUrl: "/assets/portraits/tribulation/tk_kim_loi_ton.webp",
        phase2Preview: false, onTogglePhase2: () => undefined, ownedDefTalismans: [], phaCanhCount: 1,
        prepControlsSlot: createElement(TribulationPrepControls, {
          data: trib, lang: "en", breakthroughPills: [], selectedPillId: "", onSelectPill: () => undefined,
          useTalisman: false, onToggleTalisman: () => undefined, phaCanhCount: 1, isPeakRealm: false,
          playerLevel: 80, busyCmd: false, locked: false, onRunCommand: async () => undefined,
        }),
        lang: "en",
      }),
    );
    assert.match(gridHtml, /tribulation-suppressed-heal-box/);
    assert.match(gridHtml, /tribulation-rest-pulse-note/);
    assert.match(gridHtml, /tribulation-pavilion-row/);
    assert.match(gridHtml, /tribulation-protector-row/);
    assert.match(gridHtml, /tribulation-post-fail-row/);
    assert.match(gridHtml, /tribulation-setup-formation/);
    assert.match(gridHtml, /tribulation-setup-ground-tags/);
    assert.match(gridHtml, /tribulation-setup-slotted-arts/);
    assert.match(gridHtml, /tribulation-setup-phu-bao/);
    assert.match(gridHtml, /tribulation-ascension-sanctuary-card/);
    assert.match(gridHtml, /100%/);
    assert.equal(/\btitle="/.test(gridHtml), false, "Tribulation confirm & prep controls must have zero native title=");

    // Wave-by-wave result screen
    const resPayload = buildTribulationResultPayload(trib, "success", false);
    assert.equal(resPayload.waves.length, 3);
    const resHtml = renderToStaticMarkup(
      createElement(TribulationResultView, {
        result: resPayload, targetRealmIndex: 3, lang: "en", onContinue: () => undefined, onProceedToSuccession: () => undefined,
      }),
    );
    assert.match(resHtml, /tribulation-result-view/);
    assert.match(resHtml, /tribulation-wave-card-1/);
    assert.match(resHtml, /btn-tribulation-watch-wave-1/);
    assert.match(resHtml, /btn-tribulation-next-wave/);
    assert.match(resHtml, /btn-tribulation-reveal-all/);
  });
});

describe("Wave 25c — Succession Parity", () => {
  it("renders Interactive Rebirth Flow (custom stats/elements/variants, origins, lineages), Cave Abode Escrow, uncapped Priority Heirlooms, KeepWatchingModal, Karma Breakdown & zero title= on heir-inspect", () => {
    const voidDef = CUSTOM_VARIANTS.find((v) => v.id === "hu_khong")!;
    assert.equal(qualifiesCustomVariant(voidDef, new Set(["kim"])), true);
    assert.equal(qualifiesCustomVariant(voidDef, new Set(["kim", "moc"])), true);
    assert.equal(qualifiesCustomVariant(voidDef, new Set(["kim", "moc", "hoa"])), false);
    assert.equal(qualifiesCustomVariant(CUSTOM_VARIANTS.find((v) => v.id === "phong")!, new Set(["kim"])), true);
    assert.equal(qualifiesCustomVariant(CUSTOM_VARIANTS.find((v) => v.id === "huyet")!, new Set(["kim"])), true);
    assert.equal(qualifiesCustomVariant(CUSTOM_VARIANTS.find((v) => v.id === "quang")!, new Set(["hoa"])), true);
    assert.equal(qualifiesCustomVariant(CUSTOM_VARIANTS.find((v) => v.id === "quang")!, new Set(["kim"])), false);

    const succData = {
      post_death: true, sandbox_active: false, person_id: "p1", person_name: "Lão Tổ",
      age: 480, peak_realm_index: 3, death_cause: "Heavenly Tribulation", past_lives_count: 2,
      estate_lt: 5000, can_detach_observer: true, karma_total: 12, can_retire_peacefully: false,
      playthrough_mode: "continue",
      fresh_karma_breakdown: { major_quest_clear: 4, na_ht_stage_climb: 8 },
      abode_escrow: { place_id: "l9", place_name: "Thanh Vân Động", grade: 3, reattune_fee_lt: 360, reattune_affordable: true },
      lineage: { cost: 3, sect_id: "s1", sect_name: "Hoàng Phong Cốc", sect_alive: true, clan_available: true, clan_surname: "Hàn" },
      heirs: [
        {
          person_id: "p2", name: "Hàn Thiếu", relation: "child", realm_index: 1, age: 24,
          sect_name: "Hoàng Phong Cốc", estate_lt: 5000, karma_cost: 2,
          roots_label: "Wood / Water", traits: ["Dao Heart"], perks: ["Sword Genius"], dao_way: "sword_way",
        },
      ],
    };

    const cfg = { ...createInitialRebirthConfig(), birthMode: "tu_dinh" as const };
    const rebirthHtml = renderToStaticMarkup(
      createElement(SuccessionRebirthPanel, {
        data: succData, config: cfg, karmaTotal: 12, disabled: false, lang: "en",
        onChange: () => undefined, onSelectRebirth: () => undefined,
      }),
    );
    assert.match(rebirthHtml, /input-rebirth-name/);
    assert.match(rebirthHtml, /btn-rebirth-gender-male/);
    assert.match(rebirthHtml, /succession-custom-birth-panel/);
    assert.match(rebirthHtml, /btn-stat-ngo_tinh-p5/);
    assert.match(rebirthHtml, /btn-elem-kim-p10/);
    assert.match(rebirthHtml, /btn-variant-phong/);
    assert.match(rebirthHtml, /btn-rebirth-origin-tan_tu/);
    assert.match(rebirthHtml, /btn-rebirth-lineage-sect/);
    assert.match(rebirthHtml, /btn-rebirth-lineage-clan/);

    // 15 heirlooms -> ALL 15 rendered (no `.slice(0, 12)` cap!)
    const manyItems = Array.from({ length: 15 }, (_, i) => ({
      id: `i${i}`, template_id: `tpl_${i}`, name: `Relic ${i}`, kind: "artifact",
      rarity: 3, grade: 2, tier: 1, qty: 1, value_lt: 100 + i, equipped: false, equipped_slot: null,
      bound: false, controlled: false, overflow: false, set_id: null, element: null, stat_labels: [],
      is_non_fungible: true, fence_eligible: false, consign_eligible: false,
      charges: null, max_charges: null, appraised_lt: 100 + i, is_combat_pill: false,
    }));
    const escrowHtml = renderToStaticMarkup(
      createElement(SuccessionEstateEscrowPanel, {
        data: succData,
        abodeData: {
          has_abode: true, abode_grade: 3, abode_slot: "slot_1", place_id: "l9", place_name: "Thanh Vân Động",
          qi_density: 2.2, array_level: 2, unpaid_seasons: 0, player_balance: 5000,
          plots: [{ plot_index: 0, herb_id: "h1", herb_name: "Thiên Niên Linh Chi", progress: 0.6, seasons_left: 2, ripe: false }],
          works: [], known_herbs: [], price_mult: 1, is_rented: false, can_leave_abode: true,
        },
        items: manyItems, totalItems: 15, lockFlagsVerified: true,
        inheritAbode: true, reattuneAbode: false, priorityItemIds: ["i0"], extraPerks: 1,
        karmaRemainingBeforePerks: 10, birthMode: "thien_dinh", disabled: false, lang: "en",
        onToggleInheritAbode: () => undefined, onToggleReattuneAbode: () => undefined,
        onTogglePriorityItem: () => undefined, onClearPriorityItems: () => undefined,
        onChangeExtraPerks: () => undefined,
      }),
    );
    assert.match(escrowHtml, /btn-abode-escrow-toggle/);
    assert.match(escrowHtml, /btn-abode-escrow-free/);
    assert.match(escrowHtml, /btn-abode-escrow-reattune/);
    assert.match(escrowHtml, /succession-protected-herbs/);
    assert.match(escrowHtml, /Thiên Niên Linh Chi/);
    assert.match(escrowHtml, /heirloom-item-i14/, "Must render item #15 (removed .slice(0, 12) cap)");
    assert.match(escrowHtml, /succession-extra-perks-panel/);

    const kwHtml = renderToStaticMarkup(
      createElement(KeepWatchingModal, {
        data: succData, busy: false, lang: "en", onCancel: () => undefined, onConfirmDetach: () => undefined,
      }),
    );
    assert.match(kwHtml, /keep-watching-modal/);
    assert.match(kwHtml, /keep-watching-forfeit-warning/);
    assert.match(kwHtml, /btn-watch-candidate-p2/);

    const karmaEntries = buildKarmaBreakdownEntries(succData);
    assert.equal(karmaEntries.length, 2);
    const karmaHtml = renderToStaticMarkup(
      createElement(SuccessionKarmaBar, {
        karmaTotal: 12, spendKarma: 4, breakdownEntries: karmaEntries, postDeath: true, lang: "en",
      }),
    );
    assert.match(karmaHtml, /succession-karma-breakdown-chips/);

    const heirsHtml = renderToStaticMarkup(
      createElement(SuccessionHeirsSection, {
        heirs: succData.heirs, activeHeirId: "p2", karmaTotal: 12, postDeath: true,
        manifest: null, lang: "en", onSelectHeir: () => undefined,
      }),
    );
    assert.equal(/\btitle="/.test(heirsHtml), false, "SuccessionHeirsSection must have zero native title= on heir-inspect");
  });
});

describe("Wave 25c — Strict LOC, LF, Zero #hex, Zero as any Hygiene", () => {
  it("enforces <= 550 LOC on all modified/created files, strict LF, zero raw #hex/rgb/hsl, and zero as any", () => {
    const ownedFiles = [
      "ui/windows/fight/FightPrepOverlay.tsx",
      "ui/windows/fight/FighterCardView.tsx",
      "ui/windows/fight/HitBreakdownPanel.tsx",
      "ui/windows/fight/CompanionsStrip.tsx",
      "ui/windows/fight/TalismanPhuBaoStrip.tsx",
      "ui/windows/fight/fight_live_art_stats.ts",
      "ui/windows/fight/use_fight_aux_data.ts",
      "ui/windows/fight/FormationCanvasSvg.tsx",
      "ui/windows/fight/FormationGuardInspector.tsx",
      "ui/windows/fight/formation_figures.ts",
      "ui/windows/fight/formation_figure_shapes.ts",
      "ui/windows/fight/FightScreen.tsx",
      "ui/windows/fight/FightDuelHeader.tsx",
      "ui/windows/fight/FightVitalsHeader.tsx",
      "ui/windows/fight/FightTelegraphStrip.tsx",
      "ui/windows/fight/FightBottomTrays.tsx",
      "ui/windows/fight/FightTrayGrid.tsx",
      "ui/windows/fight/MiniFormationBoard.tsx",
      "ui/windows/fight/FightLogDrawer.tsx",
      "ui/windows/fight/AutopsyMetricGrid.tsx",
      "ui/windows/fight/FormationBoard.tsx",
      "ui/windows/fight/fight_verdict_data.ts",
      "ui/windows/tribulation/route.tsx",
      "ui/windows/tribulation/tribulation_logic.ts",
      "ui/windows/tribulation/TribulationConfirmGrid.tsx",
      "ui/windows/tribulation/TribulationBossPoolCard.tsx",
      "ui/windows/tribulation/TribulationAscensionCard.tsx",
      "ui/windows/tribulation/TribulationResultView.tsx",
      "ui/windows/tribulation/TribulationPrepControls.tsx",
      "ui/windows/succession/route.tsx",
      "ui/windows/succession/succession_logic.ts",
      "ui/windows/succession/SuccessionRebirthPanel.tsx",
      "ui/windows/succession/SuccessionEstateEscrowPanel.tsx",
      "ui/windows/succession/KeepWatchingModal.tsx",
      "ui/windows/succession/SuccessionKarmaBar.tsx",
      "ui/windows/succession/SuccessionHeirGrid.tsx",
      "ui/windows/succession/SuccessionActionBar.tsx",
    ];
    for (const rel of ownedFiles) {
      const raw = fs.readFileSync(path.join(WEB_SRC, rel), "utf8");
      const loc = raw.split("\n").length;
      assert.ok(loc <= 550, `${rel}: LOC=${loc} exceeds 550`);
      assert.equal(raw.includes("\r"), false, `${rel}: contains CR bytes`);
      assert.equal(/\bas\s+any\b/.test(raw), false, `${rel}: contains banned 'as any'`);
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(raw), false, `${rel}: contains raw #hex`);
      assert.equal(/\b(?:rgb|hsl)a?\s*\(/.test(raw), false, `${rel}: contains raw rgb/hsl`);
    }
  });
});
