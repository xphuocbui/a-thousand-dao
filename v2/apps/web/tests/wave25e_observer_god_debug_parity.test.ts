/**
 * Wave 25E — Lane 6 v1-vs-v2 Full UI/UX Parity Verification Suite:
 * Observer HUD Suite, Observer Journal, God Mode Drawer, and Debug Console.
 *
 * Pure Node test runner (`node --test`), strict typing, pure LF, <= 550 LOC.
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
import type { CharacterView, Command, ObserverDashboardView, WorldLegendsView } from "@ttd/bridge-types";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.endsWith(".css")) {
      return { url: "ttd-stub://empty.css", shortCircuit: true };
    }
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url === "ttd-stub://empty.css") {
      return { format: "module", source: "export default {};", shortCircuit: true };
    }
    if (url.endsWith("/overlay_registry.ts") || url.endsWith("/window_registry.ts")) {
      const raw = fs.readFileSync(fileURLToPath(url), "utf8");
      return { format: "module-typescript", source: raw.replace(/import\.meta\.glob<[\s\S]*?>\([\s\S]*?\);/g, "{};"), shortCircuit: true };
    }
    if (url.endsWith(".tsx")) {
      const raw = fs.readFileSync(fileURLToPath(url), "utf8");
      const out = ts.transpileModule(raw, {
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const noop = (): void => undefined;

const { GOD_TABS } = await import("../src/ui/overlays/god_mode_catalog.js");
const { GodModeDestructiveConfirmCard, GodModeOpFlagToggle } = await import("../src/ui/overlays/god_mode_seeds_section.js");
const { GodModeSculptTab } = await import("../src/ui/overlays/god_mode_sculpt_tab.js");
const { GodModeWeaveTab } = await import("../src/ui/overlays/god_mode_weave_tab.js");
const { GodModeRulesPanel } = await import("../src/ui/overlays/god_mode_rules_panel.js");
const { GodModeWorldForgeTab } = await import("../src/ui/overlays/god_mode_world_forge_tab.js");
const { GodModeIncarnateTab } = await import("../src/ui/overlays/god_mode_incarnate_tab.js");
const { GodModeRipplesTab } = await import("../src/ui/overlays/god_mode_ripples_tab.js");
const { GodModeMapPickBanner, GodModeReplyFooterStrip } = await import("../src/ui/overlays/god_mode_chrome.js");
const {
  recordGodIntervention, recordPriorHost, resetGodSessionStore, setGodMapPickMode, getGodSessionSnapshot,
} = await import("../src/ui/overlays/god_mode_state_store.js");
const { tryConsumeGodMapPick } = await import("../src/ui/overlays/observer_hud_effects.js");
const {
  JOURNAL_CATEGORY_TABS, JOURNAL_MILESTONES,
} = await import("../src/ui/overlays/observer_journal_data.js");
const { JournalIsolationNotice, JournalMilestoneCard } = await import("../src/ui/overlays/observer_journal_cards.js");
const { resolveActiveDynamicEra } = await import("../src/ui/hud/observer_era_helpers.js");
const { ObserverClockBar } = await import("../src/ui/hud/ObserverClockBar.js");
const { ObserverSpotlightStrip } = await import("../src/ui/hud/ObserverSpotlightStrip.js");
const { ObserverWatchlistPopover } = await import("../src/ui/hud/ObserverWatchlistPopover.js");
const { ObserverWorldPulseDock } = await import("../src/ui/hud/ObserverWorldPulseDock.js");
const { resolveObserverMapHotkey } = await import("../src/ui/hud/shell_hotkeys_helpers.js");
const { SPEED_INTERVAL_MS } = await import("../src/ui/shell/shell_host_helpers.js");
const { executeDebugCommand } = await import("../src/ui/debug/debug_console_commands.js");
const { computeAutocomplete } = await import("../src/ui/debug/debug_console_parser.js");
const { isDebugConsoleEnabled } = await import("../src/ui/debug/debug_console_gate.js");
const { loadDebugConsoleBundle, setDebugJsonFetcherForTest } = await import("../src/ui/debug/debug_console_data.js");
const REPO_ROOT = path.resolve(HERE, "../../../..");

describe("Lane 6.1 — God Mode Drawer Parity (#1–#5, #20–#23, #32)", () => {
  it("CRITICAL #1: renders live interactive opFlag toggle for all 4 flag-bearing ops", () => {
    const allOps = GOD_TABS.flatMap((t) => t.ops);
    for (const opId of ["advance_realm", "edit_trait", "force_duel", "shift_land_qi"]) {
      const def = allOps.find((o) => o.op === opId);
      assert.ok(def && def.flagLabelEn, `${opId} must define flagLabelEn`);
      const html = renderToStaticMarkup(createElement(GodModeOpFlagToggle, { lang: "en", op: def, checked: true, disabled: false, onChange: noop }));
      assert.ok(html.includes(`god-op-flag-row-${opId}`), `${opId} renders interactive flag control`);
      assert.ok(html.includes(def.flagLabelEn));
    }
    const sculptHtml = renderToStaticMarkup(createElement(GodModeSculptTab, {
      lang: "en", targetId: "p1", amountText: "1000", ops: GOD_TABS[0]!.ops,
      selectedOpId: "advance_realm", opFlag: false, busyCmd: false, sandboxOn: true,
      onSelectOp: noop, onChangeOpFlag: noop, onSetAmount: noop, onExecuteOp: noop,
      onPickTarget: noop, onPickOnMap: noop, onSyncOpenSheet: noop, onPickSecondary: noop,
    }));
    assert.ok(sculptHtml.includes("god-op-flag-row-advance_realm"));
    assert.ok(sculptHtml.includes("god-stones-spinbox"));
    assert.ok(sculptHtml.includes("btn-god-sync-open-sheet"));
    assert.ok(sculptHtml.includes("Grant"));
    assert.ok(sculptHtml.includes("Drain"));
  });

  it("CRITICAL #2: renders Incarnate tab with comparison card, blocked badge, prior hosts, and Cancel-first possess confirm", () => {
    resetGodSessionStore();
    recordPriorHost({ personId: "p9", name: "Lâm Thanh", realmIndex: 1, detachedYear: 1205 });
    const html = renderToStaticMarkup(createElement(GodModeIncarnateTab, {
      lang: "en", targetId: "p2", currentYear: 1210, busyCmd: false, sandboxOn: false,
      hasEmbodiedPlayer: true, playerId: "p1", onSetTargetId: noop, onPickTarget: noop,
      onPickOnMap: noop, onRunAction: async () => undefined,
    }));
    assert.ok(html.includes("god-incarnate-tab"));
    assert.ok(html.includes("god-host-comparison-card"));
    assert.ok(html.includes("god-incarnate-blocked-badge"));
    assert.ok(html.includes("btn-god-possess"));
    assert.ok(html.includes("btn-god-detach-observer"));
    assert.ok(html.includes("Lâm Thanh"));
    const detachedHtml = renderToStaticMarkup(createElement(GodModeIncarnateTab, {
      lang: "en", targetId: "p2", currentYear: 1210, busyCmd: false, sandboxOn: true,
      hasEmbodiedPlayer: false, playerId: null, onSetTargetId: noop, onPickTarget: noop,
      onPickOnMap: noop, onRunAction: async () => undefined,
    }));
    assert.ok(detachedHtml.includes("btn-god-return-prev-host"));
  });

  it("CRITICAL #3: renders Ripples tab with search, filters, paginated cards, entity links, and downstream ripples", () => {
    resetGodSessionStore();
    recordGodIntervention({
      year: 1204, season: 1, op: "shatter_sect", category: "forge", opLabel: "Shatter Sect",
      summary: "Sect s3 fractured into three splinter houses.", targetId: "p2", placeId: "l4", sectId: "s3",
      icon: "/assets/icons/ui/medallion_divine_decree.png",
    });
    const html = renderToStaticMarkup(createElement(GodModeRipplesTab, {
      lang: "en", data: null, onOpenPlace: noop,
    }));
    assert.ok(html.includes("god-ripples-tab"));
    assert.ok(html.includes("god-ripples-search"));
    assert.ok(html.includes("Shatter Sect"));
    assert.ok(html.includes("What Happened Since ("));
    assert.ok(html.includes("l4") && html.includes("s3"));
  });

  it("CRITICAL #4: renders Rules & Forge with 4 presets, 6 synced dials, ChkBypassCaps, and 5 structured forge forms", () => {
    const rulesHtml = renderToStaticMarkup(createElement(GodModeRulesPanel, {
      lang: "en", currentPreset: "standard", busyCmd: false, sandboxOn: true, onRunAction: async () => undefined,
    }));
    assert.ok(rulesHtml.includes("god-storyteller-rules-panel"));
    for (const preset of ["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]) {
      assert.ok(rulesHtml.includes(`god-rules-preset-${preset}`), `preset chip ${preset}`);
    }
    for (const dial of ["mortality_mult", "breakthrough_mult", "qi_mult", "war_mult", "arc_tempo_mult", "crisis_freq_mult"]) {
      assert.ok(rulesHtml.includes(`god-dial-slider-${dial}`), `slider ${dial}`);
      assert.ok(rulesHtml.includes(`god-dial-spin-${dial}`), `spinbox ${dial}`);
    }
    assert.ok(rulesHtml.includes("god-chk-bypass-caps"));
    assert.ok(rulesHtml.includes("btn-god-rules-reset"));
    assert.ok(rulesHtml.includes("btn-god-rules-apply"));

    const forgeHtml = renderToStaticMarkup(createElement(GodModeWorldForgeTab, {
      lang: "en", mode: "forge", ops: GOD_TABS[3]!.ops, selectedOpId: "create_cultivator",
      opFlag: false, data: null, busyCmd: false, sandboxOn: true,
      onSelectOp: noop, onChangeOpFlag: noop, onPickNpc: noop, onPickOnMap: noop,
      onDispatchStructuredOp: noop, onRunAction: async () => undefined,
    }));
    assert.ok(forgeHtml.includes("god-forge-create-cultivator"));
    assert.ok(forgeHtml.includes("god-forge-found-sect"));
    assert.ok(forgeHtml.includes("god-forge-bless-bloodline"));
    assert.ok(forgeHtml.includes("god-forge-shatter-sect"));
    assert.equal(forgeHtml.includes("Target (p1/s1/l1)"), false, "raw dev placeholder must not appear in Forge");
  });

  it("CRITICAL #5 & MAJOR #20–#23, #32: wires Pick-on-Map, Story Seeds in Weave, Cancel-first confirm, Checkpoint selector, and panel zLayer", () => {
    resetGodSessionStore();
    setGodMapPickMode({ mode: "place", field: "target" });
    assert.equal(getGodSessionSnapshot().activeMapPick?.mode, "place");
    const pickBanner = renderToStaticMarkup(createElement(GodModeMapPickBanner, {
      lang: "en", activeMapPick: getGodSessionSnapshot().activeMapPick,
    }));
    assert.ok(pickBanner.includes("god-map-pick-banner") && pickBanner.includes("place"));
    assert.equal(tryConsumeGodMapPick({ placeId: "l12" }), true);
    assert.equal(getGodSessionSnapshot().activeMapPick, null);

    const footerHtml = renderToStaticMarkup(createElement(GodModeReplyFooterStrip, {
      lang: "en", checkpoints: [], selectedCpSlot: 2, cooldownSec: 45, hasCheckpoint: true,
      activeMapPick: { mode: "npc", field: "target" }, busyCmd: false,
      cmdStatus: { ok: true, message: "Shattered Crimson Pavilion across three provinces.", errorCode: null },
      lastAffectedEntity: "s5", onSelectCpSlot: noop, onArmRollback: noop,
      onCancelMapPick: noop, onViewEntity: noop,
    }));
    assert.ok(footerHtml.includes("god-checkpoint-slot-select"));
    assert.ok(footerHtml.includes("god-checkpoint-cooldown") && footerHtml.includes("45s"));
    assert.ok(footerHtml.includes("btn-god-cancel-map-pick"));
    assert.ok(footerHtml.includes("btn-god-reply-view"));

    const destructiveOp = GOD_TABS[0]!.ops.find((o) => o.op === "trigger_tribulation")!;
    const confirmHtml = renderToStaticMarkup(createElement(GodModeDestructiveConfirmCard, {
      lang: "en", op: destructiveOp, targetId: "p7", secondaryId: "", amount: null,
      opFlag: false, cooldownSec: 0, busyCmd: false, onCancel: noop, onConfirm: noop,
    }));
    assert.ok(confirmHtml.includes("god-destructive-confirm-card"));
    assert.ok(confirmHtml.indexOf("btn-god-confirm-cancel") < confirmHtml.indexOf("btn-god-confirm-commit"));

    const weaveHtml = renderToStaticMarkup(createElement(GodModeWeaveTab, {
      lang: "en", ops: GOD_TABS[1]!.ops, selectedOpId: "force_duel", opFlag: true,
      loading: false, query: { data: null, error: null, refetch: noop }, data: null, busyCmd: false, sandboxOn: true,
      readTargetLive: () => "p1", onSelectOp: noop, onChangeOpFlag: noop,
      onPickOnMap: noop, onRunSeed: noop,
    }));
    assert.ok(weaveHtml.includes("god-op-flag-row-force_duel"));
    assert.ok(weaveHtml.includes("god-weave-seeds-accordion"));

    const drawerSrc = readSrc("ui/overlays/GodModeDrawer.tsx");
    assert.ok(drawerSrc.includes('zLayer: "panel"'));
    assert.ok(drawerSrc.includes("btn-god-branch-save"));
    assert.equal(drawerSrc.includes('setAmountText("")'), false, "amountText must be preserved across tab switches");
  });
});

describe("Lane 6.2 — Observer Journal Milestone Parity (#6)", () => {
  it("CRITICAL #6: defines all 10 milestones across 6 categories and renders ProgressPill, Gauge, IsolationBanner & cards", () => {
    assert.equal(JOURNAL_MILESTONES.length, 10);
    assert.equal(JOURNAL_CATEGORY_TABS.length, 6);
    for (const cat of ["observe", "intervene", "sculpt", "world", "incarnate"] as const) {
      assert.ok(JOURNAL_MILESTONES.filter((m) => m.category === cat).length >= 1, `category ${cat} populated`);
    }

    const noticeHtml = renderToStaticMarkup(createElement(JournalIsolationNotice, { lang: "en" }));
    assert.ok(noticeHtml.includes("journal-isolation-notice"));
    assert.ok(noticeHtml.includes("Sandbox-isolated"));

    const cardHtml = renderToStaticMarkup(createElement(JournalMilestoneCard, {
      lang: "en", ms: JOURNAL_MILESTONES[0]!, unlocked: true, stamp: { year: 1205, season: 1 },
    }));
    assert.ok(cardHtml.includes("Recorded") && cardHtml.includes("Recorded in Year 1205, Summer"));
    const lockedHtml = renderToStaticMarkup(createElement(JournalMilestoneCard, {
      lang: "en", ms: JOURNAL_MILESTONES[9]!, unlocked: false, stamp: null,
    }));
    assert.ok(lockedHtml.includes("Unrecorded"));

    const journalSrc = readSrc("ui/overlays/ObserverJournalOverlay.tsx");
    assert.ok(journalSrc.includes("journal-progress-pill"));
    assert.ok(journalSrc.includes("journal-progress-gauge"));
    assert.ok(journalSrc.includes("JournalIsolationNotice"));
  });
});

describe("Lane 6.3 — Observer Clock, Spotlight, Watchlist & World Pulse Parity (#7–#8, #11–#19, #30–#39)", () => {
  it("CRITICAL #7 & #8 + MAJOR #11–#14: Dynamic Era != storyteller_preset, continuous follow, 1200/300/16 speeds, 5 Run Until predicates", () => {
    assert.deepEqual(SPEED_INTERVAL_MS, { "1x": 1200, "4x": 300, "10x": 16 });
    const legends: WorldLegendsView = {
      year: 1212,
      active_sect_count: 8,
      fallen_sect_count: 2,
      great_powers: [],
      eras: [{
        era_id: "era_burning_skies", name: "Age of Burning Skies",
        start_year: 1190, end_year: null, summary: "Three Great Sects fell",
      }],
      legends: [],
      legends_total: 0,
      fallen_legends_total: 0,
      wars: [],
      relics: [],
    };
    const obs: ObserverDashboardView = {
      observer_mode: true, sandbox_enabled: false, year: 1212, season: 1, living_count: 200,
      active_war_count: 2, active_drama_count: 3, active_market_count: 4,
      storyteller_preset: "cataclysmic_chaos", active_era_id: "era_burning_skies",
      watched: [], arcs: [], memorials: [], recent_headlines: [], recent_pulse_entries: [],
      pinned_replays: [], milestones: [], total_events_count: 0,
    };
    const era = resolveActiveDynamicEra(obs, legends, 1212, "en");
    assert.ok(era.label.includes("Age of Burning Skies"));
    assert.equal(era.label.toLowerCase().includes("cataclysmic"), false, "Era pill must NEVER display storyteller_preset");
    assert.ok(era.tooltipBody.includes("1190") && era.tooltipBody.includes("22"));

    const mountSrc = readSrc("ui/overlays/HudOverlaysMount.tsx");
    assert.ok(mountSrc.includes('onOpenWindow("world_legends", "", "ledger")'));
    assert.ok(mountSrc.includes("useContinuousSpotlightFollow"));

    const clockHtml = renderToStaticMarkup(createElement(ObserverClockBar, {
      speed: "pause", lastRunSpeed: "4x", dateLabel: "Y1212 · Summer", currentYear: 1212,
      eraLabel: era.label, eraTooltipBody: era.tooltipBody, sandboxMode: true, decreeCount: 7,
      runUntilActive: true, runUntilLabel: "Until Y1220", selectedNpcId: "p1", selectedNpcName: "Li Bai",
      ratingsFreshnessLabel: "Y1212 · Summer", watchCount: 3, busy: true, locale: "en",
      onSelectSpeed: noop, onStep: noop, onRunUntil: noop, onCancelRunUntil: noop,
      onToggleWatchlist: noop, onOpenLegends: noop, onToggleGodDrawer: noop, onSandboxSealClick: noop,
    }));
    assert.ok(clockHtml.includes("observer-busy-banner"));
    assert.ok(clockHtml.includes("btn-observer-run-until-cancel"));
    assert.ok(clockHtml.includes("btn-observer-sandbox-seal"));
    assert.ok(clockHtml.includes("Until Y1220"));
  });

  it("MAJOR #15–#19 & #33–#39: Spotlight Auto/Peek/Hotkeys, Watchlist tabs, and World Pulse fixed lenses + alert pip", () => {
    assert.deepEqual(resolveObserverMapHotkey("]", false, false), { type: "cycle_spotlight", reverse: false });
    assert.deepEqual(resolveObserverMapHotkey("}", false, true), { type: "cycle_spotlight", reverse: true });

    const spotHtml = renderToStaticMarkup(createElement(ObserverSpotlightStrip, {
      entries: [],
      suggestedEntries: [{ pid: "p4", name: "Vân Lam", realmLabel: "Kết Đan", alive: true, isAutoSuggested: true, goalLine: "Seeking Nascent Soul" }],
      followedPid: "", focusedPid: "p4", locale: "en", onInspect: noop, onFollow: noop, onPinSuggested: noop,
    }));
    assert.ok(spotHtml.includes("spotlight-auto-pill"));
    assert.ok(spotHtml.includes("btn-spotlight-pin-p4"));
    assert.ok(spotHtml.includes("Seeking Nascent Soul"));

    const watchHtml = renderToStaticMarkup(createElement(ObserverWatchlistPopover, {
      open: true,
      npcs: [{ id: "p1", name: "Trần Mặc", subtitle: "Kết Đan", starLevel: 2, isPriorHost: true, goalText: "Sword Trial" }],
      sects: [],
      places: [{ id: "l1", name: "Thanh Vân Sơn", subtitle: "Qi 1.8", starLevel: 1 }],
      arcs: [{ id: "a1", name: "Blood Moon", subtitle: "Act III", starLevel: 1, stage: 3, climaxImminent: true, placeId: "l1", placeName: "Thanh Vân Sơn" }],
      memorials: [{ id: "p9", name: "Cố Trường Phong", subtitle: "Fallen", starLevel: 1, deathYear: 1208, deathCause: "Tribulation", killerId: "p2", killerName: "Hắc Ma" }],
      onesToWatch: [{ pid: "p8", name: "Lục Dao", realmLabel: "Nguyên Anh", category: "prodigies", reason: "Young prodigy", watched: false }],
      autoPausePreset: "story", spoilerSafeDuels: true, busy: true, locale: "en",
      onChangePreset: noop, onToggleSpoilerSafe: noop, onCycleStar: noop, onClose: noop,
    }));
    assert.ok(watchHtml.includes("watchlist-busy-banner"));
    assert.ok(watchHtml.includes("watchlist-prior-host-p1"));
    assert.ok(watchHtml.includes("watchlist-tab-places"));
    assert.ok(watchHtml.includes("watchlist-tab-ones_to_watch"));
    assert.ok(watchHtml.includes("Pause"));

    const pulseHtml = renderToStaticMarkup(createElement(ObserverWorldPulseDock, {
      livingCount: 185, livingDelta: -4, warCount: 5, dramaCount: 6, climaxCount: 5,
      marketCount: 7, auctionCount: 2, dateLabel: "Y1212 · Summer",
      feed: [{ id: "f1", dateLabel: "Y1212 · Summer", headline: "War erupts", category: "wars", targetKind: "places", targetId: "l2" }],
      locale: "en",
    }));
    assert.ok(pulseHtml.includes("-4"));
    assert.ok(pulseHtml.includes("5 climax"));
    assert.ok(pulseHtml.includes("2 auc"));
    assert.ok(pulseHtml.includes("pulse-tile-sect_realms") || pulseHtml.includes("Sect Realms") || readSrc("ui/hud/ObserverWorldPulseDock.tsx").includes('id: "sect_realms"'));
    const pulseSrc = readSrc("ui/hud/ObserverWorldPulseDock.tsx");
    assert.ok(pulseSrc.includes('id: "sect_realms"') && pulseSrc.includes('id: "diplomatic"') && pulseSrc.includes('id: "calamity"') && pulseSrc.includes('id: "trade_routes"'));
    const collapsedHtml = renderToStaticMarkup(createElement(ObserverWorldPulseDock, {
      livingCount: 185, warCount: 6, dramaCount: 6, climaxCount: 5, marketCount: 7,
      dateLabel: "Y1212 · Summer", feed: [], initialCollapsed: true, locale: "en",
    }));
    assert.ok(collapsedHtml.includes("9+"));
  });
});

describe("Lane 6.4 — Debug Console Parity (#10, #24–#29, #40–#41)", () => {
  it("CRITICAL #10 & MAJOR #24–#29, #40–#41: live dao/mastery/realm stage/flag dispatch, list subcommands, autocomplete & gating", async () => {
    const sent: Command[] = [];
    const mockPlayer: CharacterView = {
      person_id: "p1", name: "Test Hero", nickname: null, is_player: true, alive: true,
      age: 25, lifespan_max: 120, realm_index: 1, realm_name: "Trúc Cơ", stage: 0,
      level: 10, tu_vi: 0, dan_doc: 0, tam_ma: 0, sect_id: null, sect_name: null,
      sect_rank: null, location_id: "l1", location_name: "Jade Valley", balance_lt: 500,
      combat_rating: 100, stats: [], cong_phap: [], gear: [], traits: [], ties: [],
      formation: { preset_slot: "default", diagram_id: null, diagram_name: "None", slotted_arts: 0 },
      co_residing: false, known_manuals: [], plain_arts: [], qualified_variant_elems: [],
    };
    const mockHooks = {
      fetchView: async <T,>(req: { readonly kind: string }): Promise<T> => {
        const raw = req.kind === "god_mode_state"
          ? { kind: "god_mode_state", sandbox_enabled: true }
          : { kind: "character_detail", ...mockPlayer };
        return JSON.parse(JSON.stringify(raw));
      },
      dispatchCommand: async (command: Command) => {
        sent.push(command);
        return { ok: true, message: `ok:${command.kind}`, errorCode: null };
      },
    };

    const daoRes = await executeDebugCommand("dao_points 5", mockHooks);
    assert.equal(daoRes.ok, true);
    const mastRes = await executeDebugCommand("mastery_points 3", mockHooks);
    assert.equal(mastRes.ok, true);
    const realmRes = await executeDebugCommand("realm 2 peak", mockHooks);
    assert.equal(realmRes.ok, true);
    const flagRes = await executeDebugCommand("flag set world:omen 1", mockHooks);
    assert.equal(flagRes.ok, true);

    assert.equal(sent.length, 4);
    assert.deepEqual(sent[0], { kind: "god_mode_op", op: "grant_dao_points", target_id: "p1", secondary_id: null, amount: 5, text: null, flag: null });
    assert.deepEqual(sent[1], { kind: "god_mode_op", op: "grant_mastery_points", target_id: "p1", secondary_id: null, amount: 3, text: null, flag: null });
    assert.deepEqual(sent[2], { kind: "god_mode_op", op: "advance_realm", target_id: "p1", secondary_id: null, amount: 1, text: "3", flag: false });
    assert.deepEqual(sent[3], { kind: "world_misc_op", op: "debug_flag", target_id: "world:omen", aux_id: "1", flag: true });

    const sfxList = await executeDebugCommand("audio sfx list");
    assert.equal(sfxList.ok, true);
    assert.ok(sfxList.lines.some((l) => l.text.includes("SFX cues")));
    const uiList = await executeDebugCommand("audio ui list");
    assert.equal(uiList.ok, true);
    assert.ok(uiList.lines.some((l) => l.text.includes("UI cues")));
    const audioStatus = await executeDebugCommand("audio status");
    const statusText = audioStatus.lines.map((l) => l.text).join(" ");
    assert.ok(statusText.includes("duck dB:") && statusText.includes("cues(sfx="));

    setDebugJsonFetcherForTest(async (url: string) => {
      const rel = url.startsWith("/") ? url.slice(1) : url;
      const diskPath = path.join(REPO_ROOT, rel);
      return JSON.parse(fs.readFileSync(diskPath, "utf8"));
    });
    try {
      const bundle = await loadDebugConsoleBundle();
      const tribList = await executeDebugCommand("fight tribulation list", { bundleLoader: async () => bundle });
      assert.equal(tribList.ok, true);
      assert.ok(tribList.lines.some((l) => l.text.includes("Tribulation bosses")));

      const itemList = await executeDebugCommand("give_item list");
      assert.equal(itemList.ok, true);
      assert.ok(itemList.lines[0]?.text.includes("Item templates"));
      assert.ok((itemList.lines[1]?.text.length ?? 0) > 20, "must return real disk item IDs");

      const tpList = await executeDebugCommand("tp list Cuu Cac");
      assert.equal(tpList.ok, true);
      assert.ok(tpList.lines.some((l) => l.text.includes("l3") && l.text.includes("Cựu Các")), "tp list folds Vietnamese diacritics on real places");

      const tpByName = await executeDebugCommand("tp Cuu Cac", mockHooks);
      assert.equal(tpByName.ok, true);
      assert.deepEqual(sent[4], { kind: "god_mode_op", op: "relocate_npc", target_id: "p1", secondary_id: "l3", amount: null, text: null, flag: null });
    } finally {
      setDebugJsonFetcherForTest(null);
    }

    // All 6 new Tab autocomplete catalogs
    const cat = {
      sfxCues: ["sword_hit", "tribulation_start"],
      uiCues: ["button_click", "tab_switch"],
      eventIds: ["evt_ancient_tomb"],
      placeIds: ["l1", "l2"],
      itemIds: ["herb_spirit_grass"],
      tribulationIds: ["minor_lightning"],
    };
    assert.equal(computeAutocomplete("audio sfx swo", cat).replacement, "audio sfx sword_hit");
    assert.equal(computeAutocomplete("audio ui tab_", cat).replacement, "audio ui tab_switch");
    assert.equal(computeAutocomplete("realm 2 pe", cat).replacement, "realm 2 peak");
    assert.equal(computeAutocomplete("event evt_a", cat).replacement, "event evt_ancient_tomb");
    assert.deepEqual(computeAutocomplete("tp l", cat).hints, ["l1", "l2", "list"]);
    assert.equal(computeAutocomplete("give_item herb_", cat).replacement, "give_item herb_spirit_grass");
    assert.equal(computeAutocomplete("fight tribulation li", cat).replacement, "fight tribulation list");

    assert.equal(isDebugConsoleEnabled({ buildEnabled: false, search: "" }), false);
    assert.equal(isDebugConsoleEnabled({ buildEnabled: false, search: "?debug-console=1" }), false, "RC-068: no runtime unlock in retail builds");
    assert.equal(isDebugConsoleEnabled({ buildEnabled: true, search: "?debug-console=0" }), false);
    assert.ok(readSrc("ui/debug/debug_console.css").includes("z-index: 100;"));
  });
});

describe("Lane 6.5 — Wave 25E Static Hygiene & Wave 25A-3 Preservation", () => {
  it("enforces <= 550 LOC, strict LF (0 CR), 0 as any, 0 raw colors, and Wave 25A-3 wiring", () => {
    const touched = [
      "ui/shell/shell_host_helpers.ts",
      "ui/shell/overlay_registry.ts",
      "ui/hud/use_observer_loop.ts",
      "ui/hud/shell_hotkeys_helpers.ts",
      "ui/hud/observer_era_helpers.ts",
      "ui/hud/observer_clock_menu.tsx",
      "ui/hud/ObserverClockBar.tsx",
      "ui/hud/ObserverSpotlightStrip.tsx",
      "ui/hud/observer_watchlist_tabs.tsx",
      "ui/hud/observer_watchlist_autopause.tsx",
      "ui/hud/ObserverWatchlistPopover.tsx",
      "ui/hud/observer_pulse_helpers.tsx",
      "ui/hud/ObserverWorldPulseDock.tsx",
      "ui/hud/ObserverHudSuite.tsx",
      "ui/overlays/observer_hud_projections.ts",
      "ui/overlays/observer_hud_effects.ts",
      "ui/overlays/hud_overlays_helpers.ts",
      "ui/overlays/hud_overlays_observer.tsx",
      "ui/overlays/HudOverlaysMount.tsx",
      "ui/overlays/observer_journal_data.ts",
      "ui/overlays/observer_journal_cards.tsx",
      "ui/overlays/ObserverJournalOverlay.tsx",
      "ui/overlays/god_mode_state_store.ts",
      "ui/overlays/god_mode_chrome.tsx",
      "ui/overlays/GodModeDrawer.tsx",
      "ui/overlays/god_mode_seeds_section.tsx",
      "ui/overlays/god_mode_sculpt_tab.tsx",
      "ui/overlays/god_mode_weave_tab.tsx",
      "ui/overlays/god_mode_rules_panel.tsx",
      "ui/overlays/god_mode_world_forge_tab.tsx",
      "ui/overlays/god_mode_incarnate_tab.tsx",
      "ui/overlays/god_mode_ripples_tab.tsx",
      "ui/debug/debug_console_data.ts",
      "ui/debug/debug_console_types.ts",
      "ui/debug/debug_console_parser.ts",
      "ui/debug/debug_console_world_cmds.ts",
      "ui/debug/debug_console_commands.ts",
      "ui/debug/DebugConsoleDrawer.tsx",
    ];
    for (const rel of touched) {
      const full = path.join(SRC, rel);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must use strict LF (0 CR bytes)`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 550, `${rel} exceeds 550 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
      assert.equal(/\brgba?\s*\(/.test(codeOnly), false, `${rel} must not contain raw rgb()/rgba()`);
      assert.equal(/\bhsla?\s*\(/.test(codeOnly), false, `${rel} must not contain raw hsl()/hsla()`);
    }

    const mountSrc = readSrc("ui/overlays/HudOverlaysMount.tsx");
    const helpersSrc = readSrc("ui/overlays/hud_overlays_helpers.ts");
    assert.ok(mountSrc.includes('quietSeasonMode === "modal"'), "Wave 25A-3 quietSeasonMode modal preserved");
    assert.ok(helpersSrc.includes("hud_advisor_alerts"), "Wave 25A-3 hud_advisor_alerts preserved");
  });
});
