/**
 * Wave 28 — Full Web Wiring Verification Suite against `@ttd/bridge-types`:
 * 1. Multi-slot server-side Divine Checkpoints (`god_mode_state_store`, `god_mode_chrome`, `GodModeDrawer`)
 * 2. Server-side Barter Tier-2 mirror-fight appraisal (`barter_appraisal`, `barter_partner_panel`, `barter/route`)
 * 3. Economy historical `annual_series` (`economy_catalog_meta`, `EconomySubTabs`)
 * 4. Server-side Character Finder filters (`finder_helpers`, `character_finder/route`)
 * 5. 24-fight batch Wilson 95% CI benchmark runner (`dao_logic`, `DaoDoSeedsBenchmarkPanel`, `DaoDoScreen`, `CharacterCombatSustainSection`)
 * 6. Strict file hygiene (`<= 550 LOC`, `barter/route.tsx <= 500 LOC`, LF-only, 0 `as any`, 0 `as unknown as`, 0 raw colors)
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
  BarterAppraisalView,
  CombatBenchmarkView,
  DivineCheckpointMetaDto,
  EconomyDetailView,
  WorldLegendsView,
} from "@ttd/bridge-types";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const SRC = path.join(WEB_ROOT, "src");

const STUB_EXPORTS: Readonly<Record<string, string>> = {
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {} export function useActiveWindowTooltipRootKey() { return null; }",
  "EntityLink.tsx":
    "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "UncontrolledTextInput.tsx":
    "export function UncontrolledTextInput({ id }) { return id ?? null; }",
  "VirtualList.tsx":
    "export function VirtualList() { return null; }",
};

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.endsWith(".css")) {
      return { url: "ttd-w28-stub://empty.css", shortCircuit: true };
    }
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
    if (url === "ttd-w28-stub://empty.css") {
      return { format: "module", source: "export default {};", shortCircuit: true };
    }
    if (url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const stub = STUB_EXPORTS[path.basename(filePath)];
      if (stub !== undefined) {
        return { format: "module", source: stub, shortCircuit: true };
      }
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

const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const noop = (): void => undefined;

const {
  buildDivineRollbackCommand,
  checkpointsFromGodModeView,
  getGodSessionSnapshot,
  recordGodIntervention,
  resetGodSessionStore,
  resolveSelectedCheckpointSlot,
} = await import("../src/ui/overlays/god_mode_state_store.js");
const { GodModeReplyFooterStrip } = await import("../src/ui/overlays/god_mode_chrome.js");
const { mapServerBarterAppraisal } = await import("../src/ui/windows/barter/barter_appraisal.js");
const { BarterPartnerPanel } = await import("../src/ui/windows/barter/barter_partner_panel.js");
const { buildEconomyChartLedgerInput, WORLD_START_YEAR } = await import("../src/ui/windows/economy/economy_catalog_meta.js");
const { EconomyTrendsTab } = await import("../src/ui/windows/economy/EconomySubTabs.js");
const { FINDER_TRAIT_FILTERS, matchesFinderTrait } = await import("../src/ui/windows/character_finder/finder_helpers.js");
const { mapCombatBenchmarkViewToResult, runLiveDaoBenchmark: runLiveDaoBenchmarkCore } = await import("../src/ui/windows/dao_do/dao_logic.js");
const { DaoDoBenchmarkPanel } = await import("../src/ui/windows/dao_do/DaoDoSeedsBenchmarkPanel.js");
const { evaluateAppraisedBarterFairness, resolveBarterCommitGuard } = await import("../src/ui/windows/barter/barter_appraisal.js");
const { computeBarterBootCalc } = await import("../src/ui/windows/barter/barter_helpers.js");

describe("Wave 28 — 1. Multi-slot server-side Divine Checkpoints", () => {
  it("stops faking checkpoints in recordGodIntervention and sorts authoritative DTOs newest-first", () => {
    resetGodSessionStore();
    recordGodIntervention({
      year: 1201,
      season: 0,
      op: "bless",
      category: "sculpt",
      opLabel: "Bless",
      summary: "Blessed p1",
      icon: "/assets/icons/ui/medallion_divine_decree.png",
    });
    assert.equal(getGodSessionSnapshot().checkpoints.length, 0, "recordGodIntervention must not fake checkpoint slots");

    const dtos: DivineCheckpointMetaDto[] = [
      { slot: 1, checkpoint_id: "cp1", year: 1205, season: 1, abs_season: 4821, decree_label: "Wrapped Newest", reason: "manual", living_count: 140, state_hash: "11" },
      { slot: 3, checkpoint_id: "cp3", year: 1205, season: 1, abs_season: 4821, decree_label: "Mid Same Season", reason: "manual", living_count: 152, state_hash: "33" },
      { slot: 2, checkpoint_id: "cp2", year: 1205, season: 1, abs_season: 4821, decree_label: "Oldest Same Season", reason: "auto", living_count: 148, state_hash: "22" },
    ];
    // A#11: must preserve server newest-first order without re-sorting wrapped same-season slots by slotIndex.
    const mapped = checkpointsFromGodModeView({ checkpoints: dtos });
    assert.deepEqual(mapped.map((s) => s.slotIndex), [1, 3, 2]);
    assert.equal(resolveSelectedCheckpointSlot(mapped, null), 1);
    assert.equal(resolveSelectedCheckpointSlot(mapped, 2), 2);
    assert.equal(resolveSelectedCheckpointSlot([], 2), null);
    assert.deepEqual(buildDivineRollbackCommand(2), { kind: "rollback_divine_checkpoint_slot", slot: 2 });
    assert.deepEqual(buildDivineRollbackCommand(null), { kind: "rollback_divine_checkpoint" });

    // Legacy fixture fallback when server checkpoints are null/absent.
    const fallback = checkpointsFromGodModeView({ checkpoints: null }, [{ slotIndex: 1, year: 1199, decree: "Legacy", savedAtMs: 100 }]);
    assert.equal(fallback.length, 1);
    assert.equal(fallback[0]?.decree, "Legacy");
  });

  it("renders slot labels, Save/Delete buttons, and authoritative cooldown_seasons vs ready badge", () => {
    const slots = checkpointsFromGodModeView({
      checkpoints: [
        { slot: 2, checkpoint_id: "cp2", year: 1205, season: 1, abs_season: 4821, decree_label: "Storm Decree", reason: "manual", living_count: 188, state_hash: "99" },
      ],
    });
    const cooldownHtml = renderToStaticMarkup(createElement(GodModeReplyFooterStrip, {
      lang: "en",
      checkpoints: slots,
      selectedCpSlot: 2,
      cooldownSec: 0,
      cooldownSeasons: 3,
      hasCheckpoint: true,
      sandboxOn: true,
      activeMapPick: null,
      busyCmd: false,
      cmdStatus: null,
      lastAffectedEntity: null,
      onSelectCpSlot: noop,
      onSaveCheckpoint: noop,
      onDeleteCheckpoint: noop,
      onArmRollback: noop,
      onCancelMapPick: noop,
      onViewEntity: noop,
    }));
    assert.ok(cooldownHtml.includes("#2 · Y1205 · Storm Decree · 188 living"));
    assert.ok(cooldownHtml.includes('data-testid="god-checkpoint-cooldown"'));
    assert.ok(cooldownHtml.includes("Auto-checkpoint cooldown: 3 seasons"));
    // A#2: manual save passes force=true on server, so button stays ENABLED during auto-checkpoint cooldown.
    assert.equal(/<button[^>]*disabled=""[^>]*data-testid="btn-god-save-checkpoint"/.test(cooldownHtml), false);
    assert.ok(cooldownHtml.includes('data-testid="btn-god-delete-checkpoint"'));
    assert.ok(cooldownHtml.includes('data-testid="btn-god-rollback"'));

    const readyHtml = renderToStaticMarkup(createElement(GodModeReplyFooterStrip, {
      lang: "en",
      checkpoints: slots,
      selectedCpSlot: 2,
      cooldownSec: 0,
      cooldownSeasons: 0,
      hasCheckpoint: true,
      sandboxOn: true,
      activeMapPick: null,
      busyCmd: false,
      cmdStatus: null,
      lastAffectedEntity: null,
      onSelectCpSlot: noop,
      onSaveCheckpoint: noop,
      onDeleteCheckpoint: noop,
      onArmRollback: noop,
      onCancelMapPick: noop,
      onViewEntity: noop,
    }));
    assert.ok(readyHtml.includes('data-testid="god-checkpoint-ready"'));
    assert.equal(/<button[^>]*disabled=""[^>]*data-testid="btn-god-save-checkpoint"/.test(readyHtml), false);

    const drawerSrc = readSrc("ui/overlays/GodModeDrawer.tsx");
    assert.ok(drawerSrc.includes("save_divine_checkpoint"));
    assert.ok(drawerSrc.includes("delete_divine_checkpoint_slot"));
    assert.ok(drawerSrc.includes("buildDivineRollbackCommand"));
    // A#11 / A-MIN-4: reset selectedCpSlot after save, delete, and rollback succeed.
    assert.ok((drawerSrc.match(/setSelectedCpSlot\(null\)/g) ?? []).length >= 3);
  });
});

describe("Wave 28 — 2. Server-side Barter Tier-2 mirror-fight appraisal", () => {
  it("maps BarterAppraisalView and renders mirror duels, per-item stats, and proxy fallback note", () => {
    const view: BarterAppraisalView = {
      valid: true,
      reason: "ok",
      message: "Appraised via mirror duels.",
      partner_id: "p2",
      partner_name: "Elder Li",
      attitude: 25,
      band: "warm",
      v_npc_received: 520,
      v_npc_ask_total: 480,
      balance_delta: 40,
      cash_max: 200,
      npc_boot_max: 150,
      player_boot_max: 500,
      will_accept_no_boot: true,
      cargo_ok: true,
      post_cargo_weight: 10,
      post_cargo_capacity: 30,
      mirror_fights_run: 12,
      from_cache: true,
      warnings: ["natal_treasure", "unknown_server_warning"],
      player_items: [{
        item_id: "i1",
        item_name: "Frost Blade",
        kind: "artifact",
        v_appraised: 520,
        evaluated_lt: 520,
        multiplier: 1.15,
        g_eval: 0.72,
        fit_raw: 0.85,
        is_upgrade: true,
        will_equip: true,
        wins_b: 8,
        wins_a: 3,
        draws: 1,
        n_mirror: 12,
        mean_hp_margin: 0.35,
        used_proxy: true,
        provenance_cap: "capped_0.9x",
      }],
      npc_items: [],
    };
    const mapped = mapServerBarterAppraisal(view);
    assert.equal(mapped.source, "server");
    assert.equal(mapped.mirror_fights_run, 12);
    assert.equal(mapped.from_cache, true);
    assert.deepEqual(mapped.warnings, ["natal_treasure"]);

    const html = renderToStaticMarkup(createElement(BarterPartnerPanel, {
      data: {
        partner_id: "p2",
        partner_name: "Elder Li",
        partner_attitude: 25,
        partner_realm_index: 2,
        partner_age: 60,
        partner_cash_max: 200,
        partner_ids: ["p2"],
        peers: [{ person_id: "p2", name: "Elder Li", realm_index: 2, age: 60 }],
        player_balance: 500,
        player_items: [],
        partner_items: [],
      },
      activePartnerId: "p2",
      activePartnerLabel: "Elder Li",
      isHostActivePartner: true,
      loading: false,
      giveSum: 500,
      takeSum: 480,
      giveCount: 1,
      takeCount: 1,
      effectiveBootDir: "player",
      activeBootDraft: "",
      maxBootForDir: 500,
      maxPlayerBoot: 500,
      maxNpcBoot: 0,
      clampedPlayerBoot: 0,
      clampedNpcBoot: 0,
      playerBoot: 0,
      npcBoot: 0,
      effectiveGive: 500,
      effectiveTake: 480,
      totalVolume: 980,
      balancePct: 51,
      isAcceptable: true,
      commitBlockedReason: null,
      advisoryUnderOffer: false,
      appraisalPhase: "fresh",
      appraisalResult: mapped,
      disabledAll: false,
      lang: "en",
      onSelectBootDir: noop,
      onChangeBootDraft: noop,
      onBlurBootDraft: noop,
      onMatchBalance: noop,
      onProposeAppraise: noop,
      onCommitBarter: noop,
      onAutoBalance: noop,
      onResetOffer: noop,
    }));
    assert.ok(html.includes("12 mirror duels"));
    assert.ok(html.includes("cached"));
    assert.ok(html.includes('data-testid="barter-appraisal-mirror-items"'));
    assert.ok(html.includes("Frost Blade"));
    assert.ok(html.includes("8W/3L/1D"));
    assert.ok(html.includes("g=0.72"));
    assert.ok(html.includes("×1.15"));
    assert.ok(html.includes("capped_0.9x"));
    assert.ok(html.includes('data-testid="barter-appraisal-proxy-note"'));

    const routeSrc = readSrc("ui/windows/barter/route.tsx");
    assert.ok(routeSrc.includes('kind: "barter_appraise"'));
    assert.ok(routeSrc.includes("appraisalSeqRef"));
    assert.ok(routeSrc.includes("mapServerBarterAppraisal"));
    // A#12: autoBalance bumps appraisalSeqRef and invalidates both fresh and appraising states.
    assert.match(routeSrc, /const autoBalance[\s\S]{0,220}appraisalSeqRef\.current \+= 1/);
    assert.match(routeSrc, /const autoBalance[\s\S]{0,360}p === "fresh" \|\| p === "appraising"/);
    // A#13-web: RPC rejection keeps stale phase and sets visible error instead of faking fresh 1.0x estimate.
    assert.equal(routeSrc.includes("computeBarterProposalAppraisal"), false);
    assert.ok(routeSrc.includes('errorCode: "appraisal_failed"'));

    // A-MIN-2: autoBalance uses takeSum (not effectiveTake) and matchBalance checks appraisalResult.valid.
    assert.ok(routeSrc.includes("selectBarterAutoBalanceIds(data.player_items, takeSum, clampedPlayerBoot)"));
    assert.ok(routeSrc.includes("appraisalResult !== null && appraisalResult.valid && appraisalPhase === \"fresh\" ? appraisalResult.v_npc_received : giveSum"));
    assert.ok(routeSrc.includes("appraisalResult !== null && appraisalResult.valid && appraisalPhase === \"fresh\" ? appraisalResult.v_npc_ask_total : takeSum"));

    // A-MIN-1: invalid fresh appraisal hides the green banner and mirror rows; duplicate item_id rows use index keys.
    const invalidFreshHtml = renderToStaticMarkup(createElement(BarterPartnerPanel, {
      data: {
        partner_id: "p2", partner_name: "Elder Li", partner_attitude: 25, partner_realm_index: 2,
        partner_age: 60, partner_cash_max: 200, partner_ids: ["p2"],
        peers: [{ person_id: "p2", name: "Elder Li", realm_index: 2, age: 60 }],
        player_balance: 500, player_items: [], partner_items: [],
      },
      activePartnerId: "p2", activePartnerLabel: "Elder Li", isHostActivePartner: true, loading: false,
      giveSum: 500, takeSum: 480, giveCount: 1, takeCount: 1,
      effectiveBootDir: "player", activeBootDraft: "", maxBootForDir: 500,
      maxPlayerBoot: 500, maxNpcBoot: 0, clampedPlayerBoot: 0, clampedNpcBoot: 0,
      playerBoot: 0, npcBoot: 0, effectiveGive: 500, effectiveTake: 480, totalVolume: 980,
      balancePct: 51, isAcceptable: true, commitBlockedReason: null, advisoryUnderOffer: false,
      appraisalPhase: "fresh", appraisalResult: { ...mapped, valid: false }, disabledAll: false, lang: "en",
      onSelectBootDir: noop, onChangeBootDraft: noop, onBlurBootDraft: noop, onMatchBalance: noop,
      onProposeAppraise: noop, onCommitBarter: noop, onAutoBalance: noop, onResetOffer: noop,
    }));
    assert.equal(invalidFreshHtml.includes("Appraisal fresh"), false);
    assert.equal(invalidFreshHtml.includes('data-testid="barter-appraisal-mirror-items"'), false);
    const partnerPanelSrc = readSrc("ui/windows/barter/barter_partner_panel.tsx");
    assert.ok(partnerPanelSrc.includes("key={`${it.item_id}-${idx}`}"));
  });

  it("A-MIN-7: evaluateAppraisedBarterFairness returns hasEval=false when phase is stale", () => {
    const validAppraisal = mapServerBarterAppraisal({
      valid: true, reason: "ok", message: "ok", partner_id: "p2", partner_name: "Elder Li",
      attitude: 25, band: "warm", v_npc_received: 520, v_npc_ask_total: 480, balance_delta: 40,
      cash_max: 200, npc_boot_max: 150, player_boot_max: 500, will_accept_no_boot: true,
      cargo_ok: true, post_cargo_weight: 10, post_cargo_capacity: 30, mirror_fights_run: 4,
      from_cache: false, warnings: [], player_items: [], npc_items: [],
    });
    const stale = evaluateAppraisedBarterFairness(validAppraisal, "stale", 0, 0);
    assert.equal(stale.hasEval, false);
    assert.equal(stale.hasFresh, false);
    assert.equal(stale.willAccept, false);
  });

  it("A#8: honors appraised upgrade valuation & npc_boot_max cap for They Add and Commit Barter", () => {
    const upgradeAppraisal = mapServerBarterAppraisal({
      valid: true,
      reason: "ok",
      message: "Upgrade valued above ask.",
      partner_id: "p2",
      partner_name: "Elder Li",
      attitude: 30,
      band: "friendly",
      v_npc_received: 700,
      v_npc_ask_total: 500,
      balance_delta: 200,
      cash_max: 250,
      npc_boot_max: 150,
      player_boot_max: 400,
      will_accept_no_boot: true,
      cargo_ok: true,
      post_cargo_weight: 8,
      post_cargo_capacity: 30,
      mirror_fights_run: 6,
      from_cache: false,
      warnings: [],
      player_items: [],
      npc_items: [],
    });

    // Even when raw giveSum (450) <= takeSum (500), appraised v_npc_received (700) > v_npc_ask_total (500).
    const bootCalc = computeBarterBootCalc({
      giveSum: upgradeAppraisal.v_npc_received,
      takeSum: upgradeAppraisal.v_npc_ask_total,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 999,
      npcBalance: 250,
      maxPlayerBootOverride: upgradeAppraisal.player_boot_max ?? null,
      maxNpcBootOverride: upgradeAppraisal.npc_boot_max ?? null,
      bootDirection: "npc",
      rawPlayerBoot: 0,
      rawNpcBoot: 150,
    });
    assert.equal(bootCalc.maxPlayerBoot, 400);
    assert.equal(bootCalc.maxNpcBoot, 150);
    assert.equal(bootCalc.effectiveBootDir, "npc");

    // Within cap: accepted.
    const okFairness = evaluateAppraisedBarterFairness(upgradeAppraisal, "fresh", 0, 150);
    assert.equal(okFairness.npcBootOverCap, false);
    assert.equal(okFairness.willAccept, true);
    assert.equal(resolveBarterCommitGuard({ baseBlockedReason: null, phase: "fresh", appraisal: upgradeAppraisal, fairness: okFairness, lang: "en" }), null);

    // Over cap (200 > 150, even though 700 >= 500+200): rejected with refusal reason!
    const overFairness = evaluateAppraisedBarterFairness(upgradeAppraisal, "fresh", 0, 200);
    assert.equal(overFairness.npcBootOverCap, true);
    assert.equal(overFairness.willAccept, false);
    const guardMsg = resolveBarterCommitGuard({ baseBlockedReason: null, phase: "fresh", appraisal: upgradeAppraisal, fairness: overFairness, lang: "en" });
    assert.ok(guardMsg !== null && guardMsg.includes("150"));

    // UI button They Add is enabled when raw giveSum (450) <= takeSum (500) on fresh upgrade appraisal.
    const theyAddHtml = renderToStaticMarkup(createElement(BarterPartnerPanel, {
      data: {
        partner_id: "p2", partner_name: "Elder Li", partner_attitude: 30, partner_realm_index: 2,
        partner_age: 60, partner_cash_max: 250, partner_ids: ["p2"],
        peers: [{ person_id: "p2", name: "Elder Li", realm_index: 2, age: 60 }],
        player_balance: 400, player_items: [], partner_items: [],
      },
      activePartnerId: "p2", activePartnerLabel: "Elder Li", isHostActivePartner: true, loading: false,
      giveSum: 450, takeSum: 500, giveCount: 1, takeCount: 1,
      effectiveBootDir: "npc", activeBootDraft: "150", maxBootForDir: 150,
      maxPlayerBoot: 400, maxNpcBoot: 150, clampedPlayerBoot: 0, clampedNpcBoot: 150,
      playerBoot: 0, npcBoot: 150, effectiveGive: 700, effectiveTake: 650, totalVolume: 1350,
      balancePct: 52, isAcceptable: true, commitBlockedReason: null, advisoryUnderOffer: false,
      appraisalPhase: "fresh", appraisalResult: upgradeAppraisal, disabledAll: false, lang: "en",
      onSelectBootDir: noop, onChangeBootDraft: noop, onBlurBootDraft: noop, onMatchBalance: noop,
      onProposeAppraise: noop, onCommitBarter: noop, onAutoBalance: noop, onResetOffer: noop,
    }));
    assert.equal(/<button[^>]*disabled=""[^>]*data-testid="btn-barter-boot-dir-npc"/.test(theyAddHtml), false);

    // Over-cap NPC boot disables Commit Barter in the rendered footer.
    const overCapHtml = renderToStaticMarkup(createElement(BarterPartnerPanel, {
      data: {
        partner_id: "p2", partner_name: "Elder Li", partner_attitude: 30, partner_realm_index: 2,
        partner_age: 60, partner_cash_max: 250, partner_ids: ["p2"],
        peers: [{ person_id: "p2", name: "Elder Li", realm_index: 2, age: 60 }],
        player_balance: 400, player_items: [], partner_items: [],
      },
      activePartnerId: "p2", activePartnerLabel: "Elder Li", isHostActivePartner: true, loading: false,
      giveSum: 450, takeSum: 500, giveCount: 1, takeCount: 1,
      effectiveBootDir: "npc", activeBootDraft: "200", maxBootForDir: 150,
      maxPlayerBoot: 400, maxNpcBoot: 150, clampedPlayerBoot: 0, clampedNpcBoot: 200,
      playerBoot: 0, npcBoot: 200, effectiveGive: 700, effectiveTake: 700, totalVolume: 1400,
      balancePct: 50, isAcceptable: true, commitBlockedReason: null, advisoryUnderOffer: false,
      appraisalPhase: "fresh", appraisalResult: upgradeAppraisal, disabledAll: false, lang: "en",
      onSelectBootDir: noop, onChangeBootDraft: noop, onBlurBootDraft: noop, onMatchBalance: noop,
      onProposeAppraise: noop, onCommitBarter: noop, onAutoBalance: noop, onResetOffer: noop,
    }));
    assert.match(overCapHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-barter-commit"/);
    assert.ok(overCapHtml.includes("Top-up over limit (150 LT)"));
  });
});

describe("Wave 28 — 3. Economy historical annual_series", () => {
  it("preserves eventMarkers & sectNames on live annual_series and shows live vs snapshot badge", () => {
    const legends: WorldLegendsView = {
      year: 1210,
      active_sect_count: 1,
      fallen_sect_count: 0,
      great_powers: [],
      eras: [{ era_id: "e1", name: "Golden Era", start_year: 1200, end_year: 1210, summary: "Peace" }],
      legends: [],
      legends_total: 0,
      fallen_legends_total: 0,
      wars: [],
      relics: [],
    };
    const baseEcon: EconomyDetailView = {
      total_money_m: 150000,
      player_balance: 500,
      ledger_gap: 0,
      market_count: 2,
      sect_treasury_count: 1,
      spreads: [{ market_id: "mk:s1", region_id: "r1", label: "Jade City", price_index: 1.0, pool_balance_lt: 2000 }],
      conservation: { label_key: "cons", total: 150000, steps: [] },
      sect_treasuries: [{ sect_id: "s1", name: "Azure Sect", treasury_lt: 80000, member_count: 100 }],
    };
    const liveEcon: EconomyDetailView = {
      ...baseEcon,
      annual_series: {
        years: [1200, 1205, 1210],
        moneySupply: [120000, 135000, 150000],
        gdpTurnover: [20000, 26000, 32000],
        commonsMinCover: [1.5, 1.8, 2.0],
      },
    };
    const input = buildEconomyChartLedgerInput(liveEcon, legends);
    assert.deepEqual(input.annualSeries.years, [1200, 1205, 1210]);
    assert.equal(input.eventMarkers?.[0]?.label, "Golden Era");
    assert.equal(input.sectNames?.["s1"], "Azure Sect");

    const liveHtml = renderToStaticMarkup(createElement(EconomyTrendsTab, { data: liveEcon, legends, lang: "en" }));
    assert.ok(liveHtml.includes('data-testid="economy-history-mode-badge"'));
    assert.ok(liveHtml.includes('data-mode="live_multi_year"'));
    assert.ok(liveHtml.includes("3 annual samples"));

    const snapHtml = renderToStaticMarkup(createElement(EconomyTrendsTab, { data: baseEcon, legends, lang: "en" }));
    assert.ok(snapHtml.includes('data-mode="snapshot"'));

    // B#13 / B-MIN-1: fallback year when both legends and annual_series are absent must be 1200 (WORLD_START_YEAR), never 200.
    assert.equal(WORLD_START_YEAR, 1200);
    const noLegendInput = buildEconomyChartLedgerInput(baseEcon, null);
    assert.deepEqual(noLegendInput.annualSeries.years, [1200]);
    const econRouteSrc = readSrc("ui/windows/economy/route.tsx");
    assert.ok(econRouteSrc.includes("legendsQuery.data?.year ?? WORLD_START_YEAR"));
    assert.equal(econRouteSrc.includes("?? 200"), false);
    const econAuctionsSrc = readSrc("ui/windows/economy/EconomyArbitrageAuctionsTabs.tsx");
    assert.ok(econAuctionsSrc.includes("currentYear = WORLD_START_YEAR"));
    assert.equal(econAuctionsSrc.includes("currentYear = 200"), false);
  });
});

describe("Wave 28 — 4. Server-side Character Finder filters", () => {
  it("enforces exact canonical trait ID equality and wires server filter payload", () => {
    const row = {
      person_id: "p1", name: "Lin", realm_index: 1, stage: 0, age: 25, alive: true,
      sect_id: null, sect_name: null, location_id: "l1", rating: 100, is_beast: false,
      trait_ids: ["ambitious"],
    };
    assert.equal(matchesFinderTrait(row, "ambitious"), true);
    assert.equal(matchesFinderTrait(row, " AMBITIOUS "), true);
    assert.equal(matchesFinderTrait(row, "amb"), false, "must use exact canonical equality, not substring");
    assert.equal(matchesFinderTrait(row, "all"), true);
    assert.equal(matchesFinderTrait(row, "any"), true);
    assert.equal(matchesFinderTrait(row, ""), true);

    const routeSrc = readSrc("ui/windows/character_finder/route.tsx");
    assert.ok(routeSrc.includes("person_ids: watchedOnly ? watchedIdsList : null"));
    assert.ok(routeSrc.includes("in_active_drama: dramaOnly ? true : null"));
    assert.ok(routeSrc.includes("trait_filter: traitFilter.length > 0 ? traitFilter : null"));
    assert.ok(routeSrc.includes("sort_by: sortMode") && routeSrc.includes("sort_dir: sortDir") && routeSrc.includes("known_only:") && routeSrc.includes("location_filter: locationFilter"));
    assert.ok(routeSrc.includes('${dramaOnly ? "1" : "0"}::${traitFilter}'));
    // B#1 / B-MIN-7: clear extraWatchedRows immediately, skip hydration when dramaOnly is on, and filter on traitFilter.
    assert.match(routeSrc, /setExtraWatchedRows\(\[\]\);\s+if \(!watchedOnly \|\| effectiveWatchedIds\.size === 0 \|\| dramaOnly\) return undefined;/);
    assert.ok(routeSrc.includes("if (!watchedOnly || effectiveWatchedIds.size === 0 || dramaOnly)"));
    assert.ok(routeSrc.includes("if (traitFilter.length > 0 && !matchesFinderTrait(row, traitFilter)) return null;"));
    assert.ok(routeSrc.includes("if (dramaOnly && !resolveRowDramaInfo(r, lang).hasDrama) return false;"));
    assert.ok(routeSrc.includes("if (traitFilter.length > 0 && !matchesFinderTrait(r, traitFilter)) return false;"));

    // B#6: every non-empty trait ID in FINDER_TRAIT_FILTERS must exist in assets/data/traits.json.
    const traitsPath = path.resolve(WEB_ROOT, "..", "..", "..", "assets", "data", "traits.json");
    const traitsRaw = JSON.parse(fs.readFileSync(traitsPath, "utf8")) as Record<string, unknown>;
    const validTraitIds = new Set<string>();
    for (const val of Object.values(traitsRaw)) {
      if (Array.isArray(val)) {
        for (const entry of val) {
          if (typeof entry === "object" && entry !== null && typeof (entry as { id?: unknown }).id === "string") {
            validTraitIds.add((entry as { id: string }).id);
          }
        }
      }
    }
    const configuredIds = FINDER_TRAIT_FILTERS.map((f) => f.id).filter((id) => id.length > 0);
    assert.equal(configuredIds.length, 8);
    for (const id of configuredIds) {
      assert.ok(validTraitIds.has(id), `FINDER_TRAIT_FILTERS contains nonexistent trait ID: ${id}`);
    }
  });
});

describe("Wave 28 — 5. 24-Fight Batch Wilson 95% CI Benchmark Runner", () => {
  it("queries single combat_benchmark view and renders dual buckets with cached/HP/DPS stats", async () => {
    const view: CombatBenchmarkView = {
      ok: true,
      cached: true,
      exclude_consumables: true,
      realm_index: 2,
      season: 8,
      samples: 24,
      build_hash: "abc123",
      typical: {
        ok: true, samples: 24, wins: 18, draws: 2, losses: 4, flights: 0,
        win_pct: 75, draw_pct: 8.3, score_pct: 79.2, ci_half: 15.8,
        median_s: 11.2, oom_pct: 4.2, avg_hp_left_pct: 48.5, avg_dps: 62.3,
      },
      top_end: {
        ok: true, samples: 24, wins: 9, draws: 3, losses: 12, flights: 1,
        win_pct: 37.5, draw_pct: 12.5, score_pct: 43.8, ci_half: 18.9,
        median_s: 14.7, oom_pct: 16.7, avg_hp_left_pct: 22.1, avg_dps: 49.0,
      },
    };
    const mapped = mapCombatBenchmarkViewToResult(view);
    assert.equal(mapped.ok, true);
    assert.equal(mapped.cached, true);
    assert.equal(mapped.typical?.avgHpLeftPct, 48.5);
    assert.equal(mapped.topEnd?.avgDps, 49.0);
    // B#2: flights (1) is a telemetry subset of wins/draws/losses (27+5+16 = 48), never added to draws!
    assert.equal(mapped.overall?.samples, 48);
    assert.equal(mapped.overall?.wins, 27);
    assert.equal(mapped.overall?.draws, 5);
    assert.equal(mapped.overall?.losses, 16);
    assert.equal(mapped.overall?.flights, 1);
    const expectedScorePct = ((27 + 0.5 * 5) / 48) * 100;
    assert.ok(Math.abs((mapped.overall?.scorePct ?? 0) - expectedScorePct) < 1e-6);

    let postCount = 0;
    let notifyCount = 0;
    const fakeClient = {
      async post(env: { payloadJson: string }) {
        postCount += 1;
        const req = JSON.parse(env.payloadJson) as { kind: string; view?: { kind: string; samples?: number } };
        assert.equal(req.kind, "view");
        assert.equal(req.view?.kind, "combat_benchmark");
        assert.equal(req.view?.samples, 24);
        return { ok: true as const, payloadJson: JSON.stringify({ kind: "combat_benchmark", ...view }) };
      },
    };
    // B#11: read-only combat_benchmark path must NOT invoke onCompleteNotify (notifySharedRevision).
    const res = await runLiveDaoBenchmarkCore(fakeClient as never, 24, noop, () => false, [], "en", () => { notifyCount += 1; });
    assert.equal(postCount, 1, "must execute a single authoritative combat_benchmark view query");
    assert.equal(notifyCount, 0, "read-only combat_benchmark must not trigger notifySharedRevision");
    assert.equal(res.cached, true);
    assert.equal(res.typical?.wins, 18);
    assert.equal(res.topEnd?.flights, 1);

    const panelHtml = renderToStaticMarkup(createElement(DaoDoBenchmarkPanel, {
      running: false, progress: 24, total: 24, result: res, locale: "en",
      onRerun: noop, onCancel: noop, onClose: noop,
    }));
    assert.ok(panelHtml.includes('data-testid="dao-benchmark-cached-badge"'));
    assert.ok(panelHtml.includes("HP 48.5%"));
    assert.ok(panelHtml.includes("DPS 62.3"));
    // B#2 / B-MIN-2: format outcome line as W / D / L (N fled), never / 1F /, and Flight X.X% after Score.
    assert.ok(panelHtml.includes("9W / 3D / 12L (1 fled)"));
    assert.equal(panelHtml.includes("/ 1F /"), false);
    const scoreIdx = panelHtml.indexOf("Score 43.8%");
    const flightIdx = panelHtml.indexOf("Flight 4.2%");
    assert.ok(scoreIdx >= 0 && flightIdx > scoreIdx, "Flight X.X% must appear after Score");

    // B#9 / B-MAJ-1: stale benchmark results clear on build / revision / person change and guard in-flight requests.
    const sustainSrc = readSrc("ui/windows/character/CharacterCombatSustainSection.tsx");
    assert.ok(sustainSrc.includes('kind: "combat_benchmark"'));
    assert.equal(sustainSrc.includes("awaits backend runner"), false);
    assert.ok(sustainSrc.includes("benchReqSeqRef"));
    assert.ok(sustainSrc.includes("setBenchResult(null);"));
    assert.ok(sustainSrc.includes("benchBuildKey"));
    assert.ok(sustainSrc.includes("fled"));
    assert.equal(sustainSrc.includes("/ ${b.flights}F"), false);

    const daoScreenSrc = readSrc("ui/windows/dao_do/DaoDoScreen.tsx");
    assert.ok(daoScreenSrc.includes("benchBuildKey"));
    assert.ok(daoScreenSrc.includes("benchReqSeqRef"));
    assert.ok(daoScreenSrc.includes("useEffect(() => { benchReqSeqRef.current += 1; benchBusyRef.current = false; setBenchBusy(false); setBenchResult(null); }, [benchBuildKey]);"));
  });

  it("B-MAJ-1: runLiveDaoBenchmark respects shouldCancel() after combat_benchmark resolves", async () => {
    let cancelled = false;
    let progressed = false;
    const view: CombatBenchmarkView = {
      ok: true, cached: false, exclude_consumables: true, realm_index: 2, season: 8, samples: 24, build_hash: "h",
      typical: {
        ok: true, samples: 24, wins: 12, draws: 4, losses: 8, flights: 0,
        win_pct: 50, draw_pct: 16.7, score_pct: 58.3, ci_half: 19, median_s: 10, oom_pct: 0,
      },
      top_end: null,
    };
    const fakeClient = {
      async post() {
        cancelled = true;
        return { ok: true as const, payloadJson: JSON.stringify({ kind: "combat_benchmark", ...view }) };
      },
    };
    const res = await runLiveDaoBenchmarkCore(
      fakeClient as never,
      24,
      () => { progressed = true; },
      () => cancelled,
      [],
      "en",
    );
    assert.equal(progressed, false, "must not report progress when cancelled after response");
    assert.equal(res.ok, false);
    assert.equal(res.errorMessage, "Benchmark cancelled.");
  });
});

describe("Wave 28 — 6. File Hygiene Gates", () => {
  const EDITED_FILES = [
    "ui/overlays/god_mode_state_store.ts",
    "ui/overlays/god_mode_chrome.tsx",
    "ui/overlays/GodModeDrawer.tsx",
    "ui/windows/barter/route.tsx",
    "ui/windows/barter/barter_appraisal.ts",
    "ui/windows/barter/barter_partner_panel.tsx",
    "ui/windows/barter/barter_helpers.ts",
    "ui/windows/economy/economy_catalog_meta.ts",
    "ui/windows/economy/EconomyArbitrageAuctionsTabs.tsx",
    "ui/windows/economy/route.tsx",
    "ui/windows/economy/EconomySubTabs.tsx",
    "ui/windows/character_finder/route.tsx",
    "ui/windows/character_finder/finder_helpers.ts",
    "ui/windows/character/CharacterCombatSustainSection.tsx",
    "ui/windows/dao_do/DaoDoScreen.tsx",
    "ui/windows/dao_do/DaoDoSeedsBenchmarkPanel.tsx",
    "ui/windows/dao_do/dao_logic.ts",
  ];

  it("enforces <= 550 LOC (barter/route.tsx <= 500), LF-only, 0 as any / as unknown as, 0 raw colors", () => {
    const colorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\s*\(|\bhsla?\s*\(/;
    const unsafeRe = /\bas\s+any\b|\bas\s+unknown\s+as\b/;
    for (const rel of EDITED_FILES) {
      const full = path.join(SRC, rel);
      const raw = fs.readFileSync(full, "utf8");
      const loc = raw.split("\n").length - (raw.endsWith("\n") ? 1 : 0);
      const cap = rel === "ui/windows/barter/route.tsx" ? 500 : 550;
      assert.ok(loc <= cap, `${rel} is ${loc} LOC (> ${cap})`);
      assert.equal(raw.includes("\r"), false, `${rel} contains CR byte`);
      const codeOnly = raw.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(unsafeRe.test(codeOnly), false, `${rel} contains unsafe cast`);
      assert.equal(colorRe.test(codeOnly), false, `${rel} contains raw color literal`);
    }
  });
});
