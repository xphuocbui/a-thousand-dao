/**
 * Wave 5B Lane 5a (`T-059`, `T-080`, `T-100`) Comprehensive Unit & Contract Test Suite:
 * - `T-059`: Authoritative 3–5 line Seclusion Digest (`SeclusionDigestDto`) & anti-spam
 *   per-season receipt toasts (`SeclusionSeasonReceiptDto`) in `ToastStack` & `SeasonPauseBanner`.
 * - `T-080`: Observer auto-pause pacing (`ObserverPausePacingMetaDto` & `ObserverSpeedPacingDto`),
 *   server-ranked Top 3–5 Headline Dramas, selectable 40/120/400s Run-Until caps & scopes
 *   (`ObserverRunUntilStateDto`), and Watchlist Auto-Refill (`ObserverWatchlistRefillDto` &
 *   `ObserverRefillCandidateDto`) with 1-click Watch / Dismiss while preserving all `CL-04` fixes.
 * - `T-100`: Clean read-only 'Birth Into This Evolved Era' CTA in `ObserverClockBar` and
 *   `BirthIntoEraModal` dispatching `Command::BirthIntoEvolvedEra` with preservation guarantee.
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
  Command,
  ObserverDashboardView,
  ObserverPausePacingMetaDto,
  ObserverRunUntilStateDto,
  ObserverWatchlistItemDto,
  ObserverWatchlistRefillDto,
  SeclusionDigestDto,
  SeclusionSeasonReceiptDto,
  WorldSummaryView,
} from "@ttd/bridge-types";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.endsWith(".css")) return { url: "ttd-stub://empty.css", shortCircuit: true };
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url === "ttd-stub://empty.css") return { format: "module", source: "export default {};", shortCircuit: true };
    if (url.endsWith("/overlay_registry.ts") || url.endsWith("/window_registry.ts")) {
      const raw = fs.readFileSync(fileURLToPath(url), "utf8");
      return { format: "module-typescript", source: raw.replace(/import\.meta\.glob<[\s\S]*?>\([\s\S]*?\);/g, "{};"), shortCircuit: true };
    }
    if (url.endsWith(".tsx")) {
      const out = ts.transpileModule(fs.readFileSync(fileURLToPath(url), "utf8"), {
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const { installFakeDom, mountTree, page: fakePage, settle, until } = await import("./helpers/fake_dom.js");
const {
  buildSeclusionDigestBadges,
  buildSeclusionDigestLines,
  buildSeclusionDigestPausePayload,
  buildSeclusionReceiptToasts,
  formatSeclusionVerbLabel,
  formatSeclusionWakeReason,
} = await import("../src/ui/hud/seclusion_digest_format.js");
const { ToastStack, MAX_VISIBLE_TOASTS } = await import("../src/ui/hud/ToastStack.js");
const { SeasonPauseBanner } = await import("../src/ui/hud/SeasonPauseBanner.js");
const { ObserverClockBar } = await import("../src/ui/hud/ObserverClockBar.js");
const { ObserverRunUntilMenu } = await import("../src/ui/hud/observer_clock_menu.js");
const { ObserverWatchlistPopover } = await import("../src/ui/hud/ObserverWatchlistPopover.js");
const {
  BirthIntoEraModal,
  formatBirthIntoEraReason,
  resolveBirthIntoEraEligibility,
} = await import("../src/ui/hud/BirthIntoEraModal.js");
const {
  buildClearRunUntilCommand,
  buildDismissWatchlistRefillCommand,
  buildSetRunUntilCapCommand,
  buildSetRunUntilCommand,
} = await import("../src/ui/hud/observer_clock_run_until.js");
const {
  RUN_UNTIL_CAP_OPTIONS,
  createRunUntilState,
  evaluateRunUntilStop,
  formatRunUntilArmedLabel,
  normalizeRunUntilCap,
  normalizeRunUntilScope,
  projectHeadlineDramas,
  projectObserverPausePacing,
  shouldThrottleRealtimePause,
} = await import("../src/ui/overlays/observer_hud_projections.js");

const LANGS = ["en", "vi", "zh_CN"] as const;
const noop = (): void => undefined;

function sampleDigest(over: Partial<SeclusionDigestDto> = {}): SeclusionDigestDto {
  return {
    verb: "closed_door",
    seasons_elapsed: 8,
    wake_reason: "breakthrough_bottleneck",
    tu_vi_gained: 420.5,
    levels_gained: 2,
    realm_changed: false,
    new_ties_count: 1,
    lost_ties_count: 0,
    known_deaths_count: 1,
    rivals_delta: 1,
    sect_changed: false,
    sect_standing_delta: 12.5,
    newly_unlocked: ["Breakthrough ready", "Spirit herb ripe"],
    lines: [
      "Cultivation: +421 Tu Vi, +2 layer(s) over 8 season(s).",
      "Ties & rivals: +1 new, -0 ended, rivals +1, 1 known death(s).",
      "Sect: standing changed by +12.5.",
      "Unlocked: Breakthrough ready, Spirit herb ripe.",
      "Wake reason: Breakthrough bottleneck reached.",
    ],
    ...over,
  };
}

function sampleReceipts(): SeclusionSeasonReceiptDto[] {
  return [
    { year: 1201, season: 0, tu_vi_delta: 52, levels_gained: 0, line: "Y1201 Spring: +52 Tu Vi", highlight: null },
    { year: 1201, season: 1, tu_vi_delta: 55, levels_gained: 1, line: "Y1201 Summer: +55 Tu Vi, +1 layer(s)", highlight: null },
    { year: 1201, season: 2, tu_vi_delta: 50, levels_gained: 0, line: "Y1201 Autumn: +50 Tu Vi", highlight: "Spirit herb ripened" },
    { year: 1201, season: 3, tu_vi_delta: 58, levels_gained: 0, line: "Y1201 Winter: +58 Tu Vi", highlight: "1 known death(s)" },
    { year: 1202, season: 0, tu_vi_delta: 60, levels_gained: 1, line: "Y1202 Spring: +60 Tu Vi, +1 layer(s)", highlight: "Breakthrough bottleneck reached" },
  ];
}

function samplePacing(over: Partial<ObserverPausePacingMetaDto> = {}): ObserverPausePacingMetaDto {
  return {
    active_speed: "4x",
    active_min_gap_ms: 8_000,
    speed_spacing: [
      { speed: "1x", min_pause_gap_ms: 6_000, base_interval_ms: 1_200 },
      { speed: "4x", min_pause_gap_ms: 8_000, base_interval_ms: 300 },
      { speed: "10x", min_pause_gap_ms: 10_000, base_interval_ms: 0 },
    ],
    followup_bypass_window_seasons: 8,
    vip_star_threshold: 2,
    run_until_cap_options: [40, 120, 400],
    active_run_until_cap: 120,
    run_until_scope: "watched_and_top",
    ...over,
  };
}

function sampleRunUntil(over: Partial<ObserverRunUntilStateDto> = {}): ObserverRunUntilStateDto {
  return {
    active: true,
    predicate: "next_era",
    cap_seasons: 120,
    scope: "watched_and_top",
    start_abs_season: 4800,
    elapsed_seasons: 14,
    remaining_seasons: 106,
    ...over,
  };
}

function sampleHeadlines(): ObserverWatchlistItemDto[] {
  return [
    { id: "arc_1", name: "blood vendetta", subtitle: "Lin Chen · Stage 3 · Climax", star_level: 2, watched: true, family: "blood_vendetta", stage: 3, climax_imminent: true, headline_rank: 1, is_headline: true, drama_score: 1900 },
    { id: "arc_2", name: "sect schism", subtitle: "Cloud Sword · Stage 2 · Active", star_level: 1, watched: false, family: "sect_schism", stage: 2, climax_imminent: true, headline_rank: 2, is_headline: true, drama_score: 1400 },
    { id: "arc_3", name: "relic scramble", subtitle: "Jade Valley · Stage 2 · Active", star_level: 1, watched: false, family: "relic_scramble", stage: 2, climax_imminent: false, headline_rank: 3, is_headline: true, drama_score: 1120 },
  ];
}

function sampleRefills(): ObserverWatchlistRefillDto[] {
  return [
    {
      fallen_person_id: "p10",
      fallen_person_name: "Elder Su",
      death_year: 1208,
      auto_applied: true,
      replacement_id: "p21",
      replacement_name: "Su Qing",
      replacement_kind: "heir",
      explanation: "Auto-refilled fallen Elder Su (Y1208) with Su Qing (heir); also consider Black Fiend (killer).",
      suggestions: [
        { person_id: "p21", name: "Su Qing", relation_kind: "heir", realm_index: 2, reason: "Living heir of Elder Su" },
        { person_id: "p35", name: "Black Fiend", relation_kind: "killer", realm_index: 3, reason: "Slayer of Elder Su" },
      ],
    },
  ];
}

function sampleDashboard(over: Partial<ObserverDashboardView> = {}): ObserverDashboardView {
  return {
    observer_mode: true,
    year: 1208,
    season: 1,
    storyteller_preset: "standard",
    living_count: 5112,
    watched: [],
    pinned_replays: [],
    recent_headlines: [],
    sandbox_enabled: false,
    milestones: [],
    arcs: sampleHeadlines(),
    memorials: [],
    total_events_count: 50,
    active_war_count: 2,
    active_drama_count: 3,
    active_market_count: 4,
    headline_dramas: sampleHeadlines(),
    pause_pacing: samplePacing(),
    run_until: sampleRunUntil(),
    watchlist_refill_suggestions: sampleRefills(),
    can_birth_into_era: true,
    birth_into_era_reason: null,
    ...over,
  };
}

describe("T-059 — Seclusion Digest & Per-Season Receipt Toasts", () => {
  it("renders authoritative 3–5 line SeclusionDigestDto with stats, unlocks, and receipts in SeasonPauseBanner", () => {
    const digest = sampleDigest();
    const receipts = sampleReceipts();
    const payload = buildSeclusionDigestPausePayload(digest, "Y1202 · Spring", "en", receipts);
    const html = renderToStaticMarkup(
      createElement(SeasonPauseBanner, {
        payload,
        locale: "en",
        onResume: noop,
        onStep: noop,
        onDismiss: noop,
      }),
    );
    assert.ok(html.includes('data-testid="seclusion-digest-card"'));
    assert.ok(html.includes('data-seclusion-verb="closed_door"'));
    assert.ok(html.includes("8 seasons"));
    assert.ok(html.includes("Breakthrough bottleneck reached"));
    assert.ok(html.includes('data-testid="seclusion-digest-line-0"'));
    assert.ok(html.includes('data-testid="seclusion-digest-line-4"'));
    assert.ok(html.includes('data-testid="seclusion-digest-unlocks"'));
    assert.ok(html.includes("Spirit herb ripe"));
    assert.ok(html.includes('data-testid="seclusion-digest-receipts"'));
    assert.ok(html.includes("Season Receipts (5)"));

    const badges = buildSeclusionDigestBadges(digest, "en");
    assert.ok(badges.some((b) => b.id === "tu_vi" && b.label.includes("+421")));
    assert.ok(badges.some((b) => b.id === "layers" && b.label.includes("+2")));
    assert.ok(badges.some((b) => b.id === "deaths"));
    assert.ok(badges.some((b) => b.id === "rivals"));

    // Fallback when lines is empty still produces 3–5 clean localized lines for all verbs and locales.
    for (const lang of LANGS) {
      for (const verb of ["cultivate", "closed_door", "retreat_until_ripe"]) {
        assert.ok(formatSeclusionVerbLabel(verb, lang).length > 0);
        const lines = buildSeclusionDigestLines(sampleDigest({ verb, lines: [] }), lang);
        assert.ok(lines.length >= 3 && lines.length <= 5, `${verb}/${lang} lines count=${lines.length}`);
      }
      assert.equal(/_/.test(formatSeclusionWakeReason("herb_batch_ready", lang)), false);
    }
  });

  it("coalesces long per-season receipt bursts into <= MAX_VISIBLE_TOASTS cards without spam in ToastStack", () => {
    const receipts = sampleReceipts();
    const projected = buildSeclusionReceiptToasts(receipts, "en");
    assert.ok(projected.length <= MAX_VISIBLE_TOASTS, `Expected <= ${MAX_VISIBLE_TOASTS}, got ${projected.length}`);
    assert.ok(projected.some((t) => t.kind === "milestone" && t.iconUrl?.includes("medallion_breakthrough.png")));
    assert.ok(projected.some((t) => t.title.includes("coalesced")));

    // Quiet multi-season run collapses to 1 single summary toast instead of spamming N cards.
    const quiet40: SeclusionSeasonReceiptDto[] = Array.from({ length: 40 }, (_, i) => ({
      year: 1200 + Math.floor(i / 4),
      season: i % 4,
      tu_vi_delta: 20,
      levels_gained: 0,
      line: `Y${1200 + Math.floor(i / 4)} S${i % 4}: +20 Tu Vi`,
      highlight: null,
    }));
    const quietToasts = buildSeclusionReceiptToasts(quiet40, "en");
    assert.equal(quietToasts.length, 1);
    assert.ok(quietToasts[0]!.title.includes("40") && quietToasts[0]!.title.includes("+800"));

    const html = renderToStaticMarkup(
      createElement(ToastStack, {
        toasts: [],
        seclusionReceipts: receipts,
        locale: "en",
        onDismiss: noop,
      }),
    );
    assert.ok(html.includes('data-testid="toast-stack"'));
    assert.ok(html.includes('data-seclusion-receipt="true"'));
    assert.ok(html.includes('data-toast-kind="milestone"'));
  });
});

describe("T-080 — Observer Auto-Pause Pacing, Top-5 Headline Dramas, Run-Until Caps & Refill UI", () => {
  it("projects real-time pause pacing, VIP/follow-up bypass, selectable 40/120/400s caps & scopes", () => {
    assert.deepEqual([...RUN_UNTIL_CAP_OPTIONS], [40, 120, 400]);
    assert.equal(normalizeRunUntilCap(30), 40);
    assert.equal(normalizeRunUntilCap(120), 120);
    assert.equal(normalizeRunUntilCap(400), 400);
    assert.equal(normalizeRunUntilScope("watched"), "watched_only");
    assert.equal(normalizeRunUntilScope("world"), "world");
    assert.equal(normalizeRunUntilScope("watched_and_top"), "watched_and_top");

    const pacing = samplePacing();
    const projected = projectObserverPausePacing(pacing, "4x", "en");
    assert.equal(projected.minGapMs, 8_000);
    assert.equal(projected.minGapSeconds, 8);
    assert.equal(projected.activeCap, 120);
    assert.equal(projected.vipStarThreshold, 2);
    assert.equal(projected.followupWindowSeasons, 8);

    // Real-time spacing throttles non-VIP/non-followup events inside min_pause_gap_ms, bypasses VIP & follow-ups.
    assert.equal(shouldThrottleRealtimePause(10_000, 15_000, pacing, "4x"), true);
    assert.equal(shouldThrottleRealtimePause(10_000, 19_000, pacing, "4x"), false);
    assert.equal(shouldThrottleRealtimePause(10_000, 11_000, pacing, "4x", { vipPriority: true }), false);
    assert.equal(shouldThrottleRealtimePause(10_000, 11_000, pacing, "4x", { followupBypass: true }), false);

    // Run Until cap 120 & 400 work cleanly in createRunUntilState + evaluateRunUntilStop.
    const summary = { year: 1200, season: 0 } as WorldSummaryView;
    const dash120 = sampleDashboard({ year: 1200, season: 0, run_until: sampleRunUntil({ cap_seasons: 120 }) });
    const st120 = createRunUntilState("next_era", summary, dash120);
    assert.equal(st120.capSeasons, 120);
    assert.equal(st120.scope, "watched_and_top");
    assert.equal(evaluateRunUntilStop(st120, 4800 + 40, null).stop, false, "120s cap must not stop at 40s");
    assert.deepEqual(evaluateRunUntilStop(st120, 4800 + 120, null), { stop: true, reason: "cap" });
    assert.equal(formatRunUntilArmedLabel(null, "en", sampleRunUntil({ predicate: "next_era" })), "Next Era");

    // Server misc command builders match Rust `actions/observer_run_until.rs` wire schema 1:1.
    assert.deepEqual(buildSetRunUntilCapCommand(400, "world"), {
      kind: "world_misc_op", op: "set_run_until_cap", target_id: "world", aux_id: "400", flag: null,
    });
    assert.deepEqual(buildSetRunUntilCommand("next_era", 120, "watched_only"), {
      kind: "world_misc_op", op: "set_run_until", target_id: "next_era", aux_id: "120:watched_only", flag: true,
    });
    assert.deepEqual(buildClearRunUntilCommand(), {
      kind: "world_misc_op", op: "clear_run_until", target_id: null, aux_id: null, flag: null,
    });
    assert.deepEqual(buildDismissWatchlistRefillCommand("p10"), {
      kind: "world_misc_op", op: "dismiss_watchlist_refill", target_id: "p10", aux_id: null, flag: null,
    });
  });

  it("renders 40/120/400s caps, scope buttons & progress in ObserverRunUntilMenu while preserving CL-04 portaling", () => {
    const html = renderToStaticMarkup(
      createElement(ObserverRunUntilMenu, {
        locale: "en",
        currentYear: 1208,
        yearInput: "1215",
        selectedNpcId: "p1",
        selectedNpcName: "Lin Chen",
        btnStyle: {},
        disabledStyle: {},
        capOptions: [40, 120, 400],
        selectedCap: 120,
        selectedScope: "watched_and_top",
        serverRunUntil: sampleRunUntil(),
        onChangeYearInput: noop,
        onSelectPredicate: noop,
        onTriggerYear: noop,
      }),
    );
    assert.ok(html.includes('data-testid="btn-run-until-cap-40"'));
    assert.ok(html.includes('data-testid="btn-run-until-cap-120"'));
    assert.ok(html.includes('data-testid="btn-run-until-cap-400"'));
    assert.ok(html.includes('data-testid="btn-run-until-scope-watched_and_top"'));
    assert.ok(html.includes('data-testid="btn-run-until-scope-watched_only"'));
    assert.ok(html.includes('data-testid="btn-run-until-scope-world"'));
    assert.ok(html.includes('data-testid="run-until-progress"'));
    assert.ok(html.includes("14/120s"));
    assert.ok(html.includes("Safety cap: 120 seasons"));
  });

  it("renders Top 3–5 Headline Dramas, Pacing summary, and Watchlist Auto-Refill cards with Watch/Dismiss actions", async () => {
    const top = projectHeadlineDramas(sampleDashboard());
    assert.equal(top.length, 3);
    assert.equal(top[0]!.id, "arc_1");
    assert.equal(top[0]!.headline_rank, 1);

    const bannerHtml = renderToStaticMarkup(
      createElement(SeasonPauseBanner, {
        payload: {
          seasonLabel: "Y1208 · Summer",
          pacingMeta: samplePacing(),
          events: [{ id: "ev1", triggerKey: "watched_npc_death", headline: "Elder Su fell", vipPriority: true, followupBypass: true }],
        },
        locale: "en",
        onResume: noop,
        onStep: noop,
        onDismiss: noop,
      }),
    );
    assert.ok(bannerHtml.includes('data-testid="season-pause-pacing-meta"'));
    assert.ok(bannerHtml.includes('data-testid="pause-vip-ev1"'));
    assert.ok(bannerHtml.includes('data-testid="pause-followup-ev1"'));

    installFakeDom();
    const watchedCalls: string[] = [];
    const tree = await mountTree(
      createElement(ObserverWatchlistPopover, {
        open: true,
        npcs: [{ id: "p21", name: "Su Qing", subtitle: "Core Formation", starLevel: 2 }],
        sects: [],
        arcs: sampleHeadlines().map((h) => ({
          id: h.id, name: h.name, subtitle: h.subtitle, starLevel: (h.star_level >= 2 ? 2 : 1) as 1 | 2,
          watchedArc: h.watched === true, stage: h.stage ?? 1, climaxImminent: h.climax_imminent === true,
        })),
        memorials: [],
        headlineDramas: sampleHeadlines(),
        refillSuggestions: sampleRefills(),
        pausePacing: samplePacing(),
        runUntilState: sampleRunUntil(),
        autoPausePreset: "story",
        spoilerSafeDuels: true,
        locale: "en",
        onChangePreset: noop,
        onToggleSpoilerSafe: noop,
        onToggleWatchPerson: (pid: string, w: boolean) => { watchedCalls.push(`${pid}:${w}`); },
        onClose: noop,
      }),
    );
    try {
      await until(() => tree.find("observer-watchlist-refill-panel") !== null, "refill panel");
      assert.ok(tree.text().includes("Auto-refilled fallen Elder Su"));
      assert.ok(tree.find("watchlist-refill-candidate-p35") !== null);
      tree.click("btn-refill-watch-p35");
      assert.deepEqual(watchedCalls, ["p35:true"]);

      // Dismiss hides the refill card immediately.
      tree.click("btn-refill-dismiss-p10");
      await until(() => tree.find("watchlist-refill-card-p10") === null, "refill dismissed");

      // Switch to Dramas tab: Top Headline Dramas strip renders with ranks & watched indicator.
      tree.click("watchlist-tab-arcs");
      await until(() => tree.find("observer-headline-dramas") !== null, "headline dramas strip");
      assert.ok(tree.find("headline-drama-rank-arc_1") !== null);
      assert.ok(tree.find("headline-drama-watched-arc_1") !== null);
      assert.ok(tree.find("drama-headline-rank-arc_1") !== null);

      // Switch to Auto-Pause tab: Real-Time Pause Pacing strip renders.
      tree.click("watchlist-tab-auto_pause");
      await until(() => tree.find("observer-pacing-meta") !== null, "pacing strip");
      assert.ok(tree.text().includes("4x: 8s") && tree.text().includes("10x: 10s"));
    } finally {
      tree.unmount();
      await settle(10);
    }
  });
});

describe("T-100 — 'Birth Into This Evolved Era' CTA & Modal", () => {
  it("gates eligibility strictly on clean read-only Observer worlds and localizes every refusal code", () => {
    const clean = resolveBirthIntoEraEligibility({
      dashboard: sampleDashboard({ can_birth_into_era: true, birth_into_era_reason: null }),
      peekOnly: false,
      sandboxMode: false,
      decreeCount: 0,
      locale: "en",
    });
    assert.equal(clean.eligible, true);
    assert.equal(clean.reasonCode, null);

    const sandboxed = resolveBirthIntoEraEligibility({
      dashboard: sampleDashboard({ can_birth_into_era: true, sandbox_enabled: true }),
      peekOnly: false,
      sandboxMode: true,
      decreeCount: 0,
      locale: "en",
    });
    assert.equal(sandboxed.eligible, false);
    assert.equal(sandboxed.reasonCode, "sandbox_tainted");

    const decreed = resolveBirthIntoEraEligibility({
      dashboard: sampleDashboard({ can_birth_into_era: true, decree_count: 1 }),
      peekOnly: false,
      sandboxMode: false,
      decreeCount: 1,
      locale: "en",
    });
    assert.equal(decreed.eligible, false);
    assert.equal(decreed.reasonCode, "decree_tainted");

    const storytellerTainted = resolveBirthIntoEraEligibility({
      dashboard: sampleDashboard({ can_birth_into_era: false, birth_into_era_reason: "storyteller_tainted" }),
      peekOnly: false,
      sandboxMode: false,
      decreeCount: 0,
      locale: "en",
    });
    assert.equal(storytellerTainted.eligible, false);
    assert.equal(storytellerTainted.reasonCode, "storyteller_tainted");

    for (const lang of LANGS) {
      for (const code of ["sandbox_tainted", "decree_tainted", "storyteller_tainted", "prior_mortal_life", "world_tainted", "peek_only"]) {
        const text = formatBirthIntoEraReason(code, lang);
        assert.ok(text.length > 10 && !text.includes(code), `localized ${code} (${lang})`);
      }
    }

    const enabledClock = renderToStaticMarkup(
      createElement(ObserverClockBar, {
        speed: "pause", dateLabel: "Y1208 · Summer", currentYear: 1208, watchCount: 0,
        canBirthIntoEra: true, portalIntoTopbar: false, locale: "en",
        onSelectSpeed: noop, onStep: noop, onToggleWatchlist: noop,
      }),
    );
    assert.ok(enabledClock.includes('data-testid="btn-observer-birth-into-era"'));
    assert.ok(enabledClock.includes('data-birth-eligible="true"'));

    const disabledClock = renderToStaticMarkup(
      createElement(ObserverClockBar, {
        speed: "pause", dateLabel: "Y1208 · Summer", currentYear: 1208, watchCount: 0,
        canBirthIntoEra: false, birthIntoEraReason: "storyteller_tainted", portalIntoTopbar: false, locale: "en",
        onSelectSpeed: noop, onStep: noop, onToggleWatchlist: noop,
      }),
    );
    assert.ok(disabledClock.includes('data-birth-eligible="false"'));
    assert.ok(disabledClock.includes('data-birth-reason="storyteller_tainted"'));
  });

  it("renders preservation notice and dispatches Command::BirthIntoEvolvedEra cleanly", async () => {
    installFakeDom();
    const sent: Command[] = [];
    let closed = 0;
    const tree = await mountTree(
      createElement(BirthIntoEraModal, {
        open: true,
        currentYear: 1245,
        eraLabel: "Age of Burning Skies",
        locale: "en",
        onClose: () => { closed += 1; },
        onDispatchCommand: async (cmd: Command) => {
          sent.push(cmd);
          return { ok: true, message: "Born!", errorCode: null };
        },
      }),
    );
    try {
      await until(() => fakePage.find("birth-into-era-modal") !== null, "modal mounted");
      const noticeText = fakePage.text("birth-era-preservation-notice");
      assert.ok(noticeText.includes("Achievements") && noticeText.includes("Codex") && noticeText.includes("Karma"));
      assert.ok(fakePage.find("birth-era-origin-tan_tu") !== null);
      assert.ok(fakePage.find("birth-era-origin-tong_mon") !== null);
      assert.ok(fakePage.find("birth-era-origin-gia_toc") !== null);

      fakePage.click("birth-era-origin-gia_toc");
      fakePage.click("birth-era-gender-f");
      fakePage.click("birth-era-mode-continue");
      await settle(20);
      fakePage.click("btn-birth-era-confirm");
      await until(() => sent.length === 1 && closed === 1, "command dispatched");
      assert.deepEqual(sent[0], {
        kind: "birth_into_evolved_era",
        name: "Nameless",
        origin_id: "gia_toc",
        root_id: null,
        playthrough_mode: "continue",
        gender: "f",
        fighter_preset: null,
        portrait_key: null,
        tribulation_enabled: true,
      });
    } finally {
      tree.unmount();
      await settle(10);
    }
  });
});

describe("Wave 5B Lane 5a — Static Hygiene & Zero Forbidden Edits", () => {
  it("enforces pure LF, <= 550 LOC on wave25e files, <= 600 LOC on all prod files, zero as any / raw hex", () => {
    const prodFiles = [
      "ui/hud/ToastStack.tsx",
      "ui/hud/SeasonPauseBanner.tsx",
      "ui/hud/ObserverClockBar.tsx",
      "ui/hud/observer_clock_menu.tsx",
      "ui/hud/ObserverWatchlistPopover.tsx",
      "ui/hud/observer_watchlist_tabs.tsx",
      "ui/overlays/observer_hud_projections.ts",
      "ui/hud/seclusion_digest_format.ts",
      "ui/hud/SeclusionDigestPanel.tsx",
      "ui/hud/ObserverRefillSection.tsx",
      "ui/hud/BirthIntoEraModal.tsx",
      "ui/hud/observer_clock_run_until.ts",
    ];
    for (const rel of prodFiles) {
      const bytes = fs.readFileSync(path.join(SRC, rel));
      assert.equal(bytes.includes(13), false, `${rel} must be strict LF (0 CR)`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 550, `${rel} exceeds 550 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      assert.equal(/\bas\s+unknown\s+as\b/.test(text), false, `${rel} must not contain 'as unknown as'`);
      assert.equal(/@ts-(?:ignore|expect-error|nocheck)/.test(text), false, `${rel} must not contain @ts-*`);
      const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
      assert.equal(/\brgba?\s*\(/.test(codeOnly), false, `${rel} must not contain raw rgb()/rgba()`);
    }
  });
});
