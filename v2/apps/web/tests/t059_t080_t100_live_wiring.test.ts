/**
 * Wave 5B Lane 5a (`T-059`, `T-080`, `T-100`) Round-1 Live-Wiring & Regression Suite (`RC-W5B5A-01..06`).
 * Every test here asserts live shell wiring, contrast, dismissal, pause-on-modal, cap authority,
 * and static hygiene — failing on pre-fix `540660a52` and passing post-fix.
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
  ObserverPauseEventDto,
  ObserverPausePacingMetaDto,
  ObserverRunUntilStateDto,
  SeclusionDigestDto,
  SeclusionSeasonReceiptDto,
  TurnLoopReceiptDto,
  WorldSummaryView,
} from "@ttd/bridge-types";
import type { RunUntilState } from "../src/ui/overlays/observer_hud_projections.js";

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
  buildSeclusionDigestPausePayload,
  shouldEmitSeclusionDigest,
} = await import("../src/ui/hud/seclusion_digest_format.js");
const {
  buildSeasonPausePayload,
  emitObserverSeasonPause,
  emitSeclusionTurnReceipt,
  executeAdvanceSeasonRpc,
  resetObserverPauseThrottleForTest,
} = await import("../src/ui/hud/web_autosave_helpers.js");
const { resetWorldModuleCaches, worldResetScopeFor } = await import("../src/ui/hud/world_reset_helpers.js");
const { WORLD_REPLACE_COMMANDS, isWorldReplaceCommand } = await import("../src/client/port_protocol_helpers.js");
const { SeasonPauseBanner } = await import("../src/ui/hud/SeasonPauseBanner.js");
const { ToastStack } = await import("../src/ui/hud/ToastStack.js");
const { ObserverClockBar } = await import("../src/ui/hud/ObserverClockBar.js");
const { BirthIntoEraModal } = await import("../src/ui/hud/BirthIntoEraModal.js");
const {
  evaluateRunUntilStop,
  resolveEffectiveRunUntilCap,
  resolveEffectiveRunUntilScope,
} = await import("../src/ui/overlays/observer_hud_projections.js");
const { useRunUntilStopWatcher } = await import("../src/ui/overlays/observer_hud_effects.js");
const { bindSharedSession } = await import("../src/ui/components/window_runtime.js");

const noop = (): void => undefined;

function sampleDigest(over: Partial<SeclusionDigestDto> = {}): SeclusionDigestDto {
  return {
    verb: "closed_door",
    seasons_elapsed: 8,
    wake_reason: "breakthrough_bottleneck",
    tu_vi_gained: 420,
    levels_gained: 2,
    realm_changed: false,
    new_ties_count: 1,
    lost_ties_count: 0,
    known_deaths_count: 1,
    rivals_delta: 1,
    sect_changed: false,
    sect_standing_delta: 12,
    newly_unlocked: ["Breakthrough ready"],
    lines: [
      "Cultivation: +420 Tu Vi, +2 layer(s) over 8 season(s).",
      "Ties & rivals: +1 new, -0 ended, rivals +1, 1 known death(s).",
      "Sect: standing changed by +12.",
      "Unlocked: Breakthrough ready.",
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
  ];
}

function sampleReceipt(over: Partial<TurnLoopReceiptDto> = {}): TurnLoopReceiptDto {
  return {
    verb: "closed_door",
    seasons_elapsed: 8,
    requested_seasons: 8,
    stop_reason: "breakthrough_bottleneck",
    blocker_kind: null,
    random_events_enabled: false,
    summary: "Closed-door seclusion completed.",
    digest: sampleDigest(),
    season_receipts: sampleReceipts(),
    ...over,
  };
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

function hexLuminance(hex: string): number {
  const clean = hex.replace("#", "");
  const r = Number.parseInt(clean.slice(0, 2), 16) / 255;
  const g = Number.parseInt(clean.slice(2, 4), 16) / 255;
  const b = Number.parseInt(clean.slice(4, 6), 16) / 255;
  const lin = (c: number): number => (c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4));
  return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
}

function contrastRatio(fgHex: string, bgHex: string): number {
  const l1 = hexLuminance(fgHex);
  const l2 = hexLuminance(bgHex);
  return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
}

describe("RC-W5B5A-01 (P0) — Live T-059 Seclusion Digest & Receipt Toast Wiring", () => {
  it("gates shouldEmitSeclusionDigest & emitSeclusionTurnReceipt accurately across closed_door, cultivate, retreat_until_ripe & life_over", async () => {
    installFakeDom();
    const events: Array<{ readonly type: string; readonly detail: unknown }> = [];
    const onPause = (ev: Event): void => { events.push({ type: "ttd:season-pause", detail: (ev as CustomEvent).detail }); };
    const onRec = (ev: Event): void => { events.push({ type: "ttd:seclusion-receipts", detail: (ev as CustomEvent).detail }); };
    window.addEventListener("ttd:season-pause", onPause);
    window.addEventListener("ttd:seclusion-receipts", onRec);
    try {
      // (a) 8-season closed_door -> emits both digest pause & receipts toast burst.
      assert.equal(shouldEmitSeclusionDigest(sampleReceipt()), true);
      assert.equal(emitSeclusionTurnReceipt({ year: 1202, season: 0, turn_receipt: sampleReceipt() }, "en"), true);
      assert.equal(events.filter((e) => e.type === "ttd:season-pause").length, 1);
      assert.equal(events.filter((e) => e.type === "ttd:seclusion-receipts").length, 1);
      const detail = events[0]!.detail as { seclusionDigest?: SeclusionDigestDto };
      assert.equal(detail.seclusionDigest?.seasons_elapsed, 8);

      // (b) 1-season ordinary Cultivate -> MUST emit 0 events (TRAP-1).
      events.length = 0;
      const singleCult = sampleReceipt({ verb: "cultivate", requested_seasons: 1, seasons_elapsed: 1 });
      assert.equal(shouldEmitSeclusionDigest(singleCult), false);
      assert.equal(emitSeclusionTurnReceipt({ year: 1202, season: 1, turn_receipt: singleCult }, "en"), false);
      assert.equal(events.length, 0);

      // (c) 4-season Cultivate -> emits both events.
      const multiCult = sampleReceipt({ verb: "cultivate", requested_seasons: 4, seasons_elapsed: 4, digest: sampleDigest({ verb: "cultivate", seasons_elapsed: 4 }) });
      assert.equal(shouldEmitSeclusionDigest(multiCult), true);
      assert.equal(emitSeclusionTurnReceipt({ year: 1203, season: 0, turn_receipt: multiCult }, "en"), true);
      assert.equal(events.length, 2);

      // (d) life_over stop_reason -> emits 0 pause banners.
      events.length = 0;
      const lifeOver = sampleReceipt({ stop_reason: "life_over" });
      assert.equal(shouldEmitSeclusionDigest(lifeOver), false);
      assert.equal(emitSeclusionTurnReceipt({ year: 1204, season: 0, turn_receipt: lifeOver }, "en"), false);
      assert.equal(events.length, 0);

      // (e) executeAdvanceSeasonRpc live path emits on closed_door and stays silent on 1-season cultivate.
      const mockSeasonReply = (turn_receipt: TurnLoopReceiptDto) => ({
        ok: true as const,
        revision: 1,
        payloadJson: JSON.stringify({
          kind: "season_report", year: 1205, season: 2, rng_state: "1", state_hash: "1",
          money_gap: 0, blocker: null, highlights: [], audio_cues: [], observer_pause_events: [], turn_receipt,
        }),
      });
      await executeAdvanceSeasonRpc({
        client: { transport: "wasm-worker", post: async () => mockSeasonReply(sampleReceipt()), dispose: async () => undefined } as never,
        command: { kind: "pass_season", observer_only: false },
        wireLocale: "en",
        activeLocale: "en",
        spoilerSafeDefault: true,
        isReconnecting: () => false,
        formatBlocker: () => null,
        txPaused: () => "Paused",
        onMeta: noop,
        onDirtyTick: noop,
        onBumpRevision: noop,
        onError: noop,
        onStatus: noop,
      });
      assert.equal(events.length, 2, "executeAdvanceSeasonRpc must emit both seclusion events for closed_door");
    } finally {
      window.removeEventListener("ttd:season-pause", onPause);
      window.removeEventListener("ttd:seclusion-receipts", onRec);
    }

    // Static wire check: use_world_session.ts postCommand invokes emitSeclusionTurnReceipt.
    const sessSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_world_session.ts"), "utf8");
    const postIdx = sessSrc.indexOf("const postCommand = useCallback(");
    const postEnd = sessSrc.indexOf("postCommandRef.current = postCommand;", postIdx);
    assert.ok(sessSrc.slice(postIdx, postEnd).includes("emitSeclusionTurnReceipt(reply, activeLocaleRef.current)"));
  });
});

describe("RC-W5B5A-02 (P1) — Live T-080 Real-Time Pause Pacing & Metadata Wiring", () => {
  it("preserves ObserverPauseEventDto pacing metadata, enforces real-time throttle, bypasses VIP/follow-up/mandatory triggers, and clears on world reset", () => {
    installFakeDom();
    resetObserverPauseThrottleForTest();
    const dispatched: unknown[] = [];
    const onPause = (ev: Event): void => { dispatched.push((ev as CustomEvent).detail); };
    window.addEventListener("ttd:season-pause", onPause);
    try {
      const baseEv: ObserverPauseEventDto = {
        id: "ev_1",
        trigger_key: "watched_npc_duel",
        headline: "Duel at Cloud Peak",
        is_duel: true,
        followup_bypass: true,
        vip_priority: true,
        min_realtime_gap_ms: 8_000,
        arc_id: "arc_77",
      };
      const payload = buildSeasonPausePayload([baseEv], 1210, 1, true, "en", samplePacing());
      assert.equal(payload.events[0]?.followupBypass, true);
      assert.equal(payload.events[0]?.vipPriority, true);
      assert.equal(payload.events[0]?.minRealtimeGapMs, 8_000);
      assert.equal(payload.events[0]?.arcId, "arc_77");
      assert.equal(payload.pacingMeta?.active_speed, "4x");

      const regular: ObserverPauseEventDto = {
        id: "ev_reg", trigger_key: "watched_milestone", headline: "Breakthrough", is_duel: false,
        followup_bypass: false, vip_priority: false, min_realtime_gap_ms: 8_000,
      };
      // 1st call at t=10_000 emits.
      assert.equal(emitObserverSeasonPause([regular], 1210, 1, true, "en", { speed: "4x", nowWallMs: 10_000, pacing: samplePacing() }), true);
      assert.equal(dispatched.length, 1);

      // 2nd regular call at t=13_000 is throttled.
      assert.equal(emitObserverSeasonPause([regular], 1210, 2, true, "en", { speed: "4x", nowWallMs: 13_000, pacing: samplePacing() }), false);
      assert.equal(dispatched.length, 1);

      // VIP bypasses throttle at t=13_500.
      assert.equal(
        emitObserverSeasonPause([{ ...regular, id: "ev_vip", vip_priority: true }], 1210, 2, true, "en", { speed: "4x", nowWallMs: 13_500, pacing: samplePacing() }),
        true,
      );
      // Follow-up bypasses throttle at t=14_000.
      assert.equal(
        emitObserverSeasonPause([{ ...regular, id: "ev_fu", followup_bypass: true }], 1210, 2, true, "en", { speed: "4x", nowWallMs: 14_000, pacing: samplePacing() }),
        true,
      );
      // Mandatory triggers (run_until_target_reached, world_era_change, era_shift) bypass even with vip=false & followup=false (TRAP-4).
      for (const trigger of ["run_until_target_reached", "world_era_change", "era_shift"]) {
        assert.equal(
          emitObserverSeasonPause([{ ...regular, id: `ev_${trigger}`, trigger_key: trigger }], 1210, 3, true, "en", { speed: "4x", nowWallMs: 14_500, pacing: samplePacing() }),
          true,
          `${trigger} must bypass real-time throttle`,
        );
      }
      // After gap elapses (>= 8_000ms after 14_500 -> 23_000), regular event emits again.
      assert.equal(emitObserverSeasonPause([regular], 1211, 0, true, "en", { speed: "4x", nowWallMs: 23_000, pacing: samplePacing() }), true);

      // World reset clears throttle clock so immediate pause in new world is never throttled (TRAP-5).
      resetWorldModuleCaches();
      assert.equal(emitObserverSeasonPause([regular], 1200, 0, true, "en", { speed: "4x", nowWallMs: 23_100, pacing: samplePacing() }), true);
    } finally {
      window.removeEventListener("ttd:season-pause", onPause);
      resetObserverPauseThrottleForTest();
    }
  });
});

describe("RC-W5B5A-03 (P1/P2) — Run-Until Cap Authority, Dynamic Toast, Empty-Watch Guard & Rollback", () => {
  it("prefers live server run_until cap over stale state, preserves {stop,reason} shape, and emits dynamic cap toast", async () => {
    const staleState: RunUntilState = {
      predicate: "next_era",
      startAbsSeason: 4800,
      baselineHeadlineCount: 0,
      baselineArcCount: 0,
      baselinePreset: "standard",
      capSeasons: 40,
      scope: "watched_and_top",
    };
    const liveRunUntil: ObserverRunUntilStateDto = {
      active: true, predicate: "next_era", cap_seasons: 120, scope: "world",
      start_abs_season: 4800, elapsed_seasons: 45, remaining_seasons: 75,
    };
    const obsData: ObserverDashboardView = {
      observer_mode: true, year: 1211, season: 1, storyteller_preset: "standard", living_count: 5000,
      watched: [], pinned_replays: [], recent_headlines: [], sandbox_enabled: false, milestones: [],
      arcs: [], memorials: [], total_events_count: 0, active_war_count: 0, active_drama_count: 0,
      active_market_count: 0, run_until: liveRunUntil,
    };

    assert.equal(resolveEffectiveRunUntilCap(staleState, obsData), 120);
    assert.equal(resolveEffectiveRunUntilScope(staleState, obsData), "world");
    assert.deepEqual(evaluateRunUntilStop(staleState, 4800 + 45, obsData), { stop: false, reason: null });
    assert.deepEqual(evaluateRunUntilStop(staleState, 4800 + 120, obsData), { stop: true, reason: "cap" });

    // Mount useRunUntilStopWatcher hitting 120-season cap -> toast mentions 120, NOT 40.
    installFakeDom();
    const toasts: string[] = [];
    const onToast = (ev: Event): void => {
      const d = (ev as CustomEvent<{ title?: string }>).detail;
      if (d?.title) toasts.push(d.title);
    };
    window.addEventListener("ttd:toast", onToast);
    function Harness() {
      useRunUntilStopWatcher({
        lang: "en",
        runUntilState: staleState,
        observerRunning: true,
        summary: { year: 1230, season: 0 } as WorldSummaryView,
        observerData: obsData,
        onClearRunUntil: noop,
        onSetObserverRunning: noop,
      });
      return null;
    }
    const tree = await mountTree(createElement(Harness));
    try {
      await until(() => toasts.length > 0, "cap toast emitted");
      assert.ok(toasts[0]!.includes("120"), `Expected dynamic 120 cap toast, got: ${toasts[0]}`);
      assert.equal(toasts[0]!.includes("40"), false, `Toast must not hardcode 40: ${toasts[0]}`);
    } finally {
      tree.unmount();
      window.removeEventListener("ttd:toast", onToast);
      await settle(10);
    }
  });

  it("blocks set_run_until on empty watchlist outside world scope, forwards {cap,scope}, and rolls back failed cap overrides", async () => {
    installFakeDom();
    const dispatchedCmds: Command[] = [];
    let rejectNextCap = false;
    bindSharedSession({
      ensureClient: async () => ({ transport: "wasm-worker", post: async () => ({ ok: true, revision: 1, payloadJson: "{}" }), dispose: async () => undefined } as never),
      bumpRevision: noop,
      postCommand: async (cmd: Command) => {
        dispatchedCmds.push(cmd);
        if (rejectNextCap && cmd.kind === "world_misc_op" && cmd.op === "set_run_until_cap") {
          return { kind: "error", error: { code: "invalid_command", message: "refused" } };
        }
        return { kind: "action_ack", action: cmd.kind, message: "ok", state_hash: "1", audio_cues: [] };
      },
    });
    const runUntilCalls: Array<{ pred: string; opts: unknown }> = [];
    const tree = await mountTree(
      createElement(ObserverClockBar, {
        speed: "pause", dateLabel: "Y1208 · Spring", currentYear: 1208, watchCount: 0,
        portalIntoTopbar: false, locale: "en",
        pausePacing: samplePacing({ active_run_until_cap: 40, run_until_scope: "watched_only" }),
        serverRunUntil: { active: false, predicate: null, cap_seasons: 40, scope: "watched_only", start_abs_season: 0, elapsed_seasons: 0, remaining_seasons: 40 },
        onSelectSpeed: noop,
        onStep: noop,
        onRunUntil: (pred: string, opts?: unknown) => { runUntilCalls.push({ pred, opts }); },
        onToggleWatchlist: noop,
      }),
    );
    try {
      await until(() => tree.find("btn-observer-run-until") !== null, "clock mounted");
      tree.click("btn-observer-run-until");
      await until(() => fakePage.find("observer-run-until-menu") !== null, "menu open");
      // Empty watchlist + watched_only -> must NOT send set_run_until to Rust!
      fakePage.click("btn-run-until-next_watched_event");
      await settle(20);
      assert.equal(dispatchedCmds.filter((c) => c.kind === "world_misc_op" && c.op === "set_run_until").length, 0);

      // Reopen menu, fail cap override -> rolls back to 40s.
      tree.click("btn-observer-run-until");
      await until(() => fakePage.find("btn-run-until-cap-120") !== null, "menu reopened");
      rejectNextCap = true;
      fakePage.click("btn-run-until-cap-120");
      await until(() => fakePage.find("btn-run-until-cap-40")?.getAttribute("aria-pressed") === "true", "cap rolled back to 40");
      rejectNextCap = false;

      // Switch to world scope -> next_watched_event DOES dispatch set_run_until and passes {cap, scope: "world"}.
      fakePage.click("btn-run-until-scope-world");
      await settle(15);
      fakePage.click("btn-run-until-next_watched_event");
      await until(() => dispatchedCmds.some((c) => c.kind === "world_misc_op" && c.op === "set_run_until"), "world scope armed");
      const lastCall = runUntilCalls[runUntilCalls.length - 1];
      assert.deepEqual(lastCall, { pred: "next_watched_event", opts: { cap: 40, scope: "world" } });
    } finally {
      tree.unmount();
      await settle(10);
    }
  });
});

describe("RC-W5B5A-04 (P1/P2) — Parchment Contrast >= 4.5:1, Mortal Footer, Dedup Header & Custom-Prefix Toast Dismissal", () => {
  it("uses ttd-parchment-window + --ttd-delta-pos (>= 4.5:1 normal & colorblind), deduplicates header, and renders mortal Continue footer", () => {
    const bannerSrc = fs.readFileSync(path.join(SRC, "ui/hud/SeasonPauseBanner.tsx"), "utf8");
    const panelSrc = fs.readFileSync(path.join(SRC, "ui/hud/SeclusionDigestPanel.tsx"), "utf8");
    assert.equal(bannerSrc.includes("var(--ttd-jade)"), false, "SeasonPauseBanner must not use low-contrast --ttd-jade on parchment");
    assert.equal(panelSrc.includes("var(--ttd-jade)"), false, "SeclusionDigestPanel must not use low-contrast --ttd-jade on parchment");

    // Verify WCAG 2.1 contrast of --ttd-delta-pos on --ttd-delta-pos-bg & --ttd-parchment-light in both themes.
    const css = fs.readFileSync(path.join(SRC, "theme/rosewood.css"), "utf8");
    const lightBg = /--ttd-parchment-light:\s*(#[0-9a-fA-F]{6})/.exec(css)?.[1] ?? "#e8d9b5";
    const normalPos = /--ttd-delta-pos:\s*(#[0-9a-fA-F]{6})/.exec(css)?.[1];
    const normalPosBg = /--ttd-delta-pos-bg:\s*(#[0-9a-fA-F]{6})/.exec(css)?.[1];
    const cbBlock = css.slice(css.indexOf('data-colorblind="true"'));
    const cbPos = /--ttd-delta-pos:\s*(#[0-9a-fA-F]{6})/.exec(cbBlock)?.[1];
    const cbPosBg = /--ttd-delta-pos-bg:\s*(#[0-9a-fA-F]{6})/.exec(cbBlock)?.[1];
    assert.ok(normalPos && normalPosBg && cbPos && cbPosBg, "rosewood.css must define --ttd-delta-pos & --ttd-delta-pos-bg in both themes");
    assert.ok(contrastRatio(normalPos, normalPosBg) >= 4.5, `normal badge contrast=${contrastRatio(normalPos, normalPosBg).toFixed(2)}`);
    assert.ok(contrastRatio(normalPos, lightBg) >= 4.5, `normal parchment contrast=${contrastRatio(normalPos, lightBg).toFixed(2)}`);
    assert.ok(contrastRatio(cbPos, cbPosBg) >= 4.5, `colorblind badge contrast=${contrastRatio(cbPos, cbPosBg).toFixed(2)}`);
    assert.ok(contrastRatio(cbPos, lightBg) >= 4.5, `colorblind parchment contrast=${contrastRatio(cbPos, lightBg).toFixed(2)}`);

    const payload = buildSeclusionDigestPausePayload(sampleDigest(), "Y1202 · Spring", "en", sampleReceipts());
    const html = renderToStaticMarkup(
      createElement(SeasonPauseBanner, {
        payload, compact: true, locale: "en", onResume: noop, onStep: noop, onDismiss: noop,
      }),
    );
    assert.ok(html.includes('class="ttd-parchment-window"'), "SeasonPauseBanner must apply ttd-parchment-window");
    assert.ok(html.includes('data-testid="season-pause-continue"'), "Mortal seclusion banner must render Continue button");
    assert.equal(html.includes('data-testid="season-pause-step"'), false, "Mortal seclusion banner must NOT render Observer Step +1");
    assert.equal(html.includes('data-testid="season-pause-resume"'), false, "Mortal seclusion banner must NOT render Observer Resume");
    assert.equal(html.split("Closed-Door Seclusion").length - 1, 2, "aria-label + single visible header only (no duplicate card title)");
    assert.ok(html.includes("min(280px, calc(100vh - 440px))"), "Compact seclusion banner must allocate 280px height budget");
  });

  it("caps compact seclusion toasts to <= 2 and dismisses custom idPrefix receipts cleanly via isSeclusionReceipt", async () => {
    installFakeDom();
    const tree = await mountTree(
      createElement(ToastStack, { toasts: [], compact: true, locale: "en", onDismiss: noop }),
    );
    try {
      await settle(30);
      window.dispatchEvent(
        new CustomEvent("ttd:seclusion-receipts", {
          detail: { receipts: sampleReceipts(), locale: "en", idPrefix: "custom-retreat" },
        }),
      );
      await until(() => fakePage.find("toast-stack") !== null, "toast-stack mounted");
      await settle(320);
      const stack = fakePage.find("toast-stack")!;
      const cards = stack.childNodes.filter((n) => n.getAttribute("data-seclusion-receipt") === "true");
      assert.ok(cards.length >= 1 && cards.length <= 2, `Compact seclusion toasts must be <= 2, got ${cards.length}`);
      const firstCard = cards[0]!;
      const firstTestId = firstCard.getAttribute("data-testid")!;
      const dismissBtn = firstCard.findByAttribute("type", "button")!;
      const propsKey = Object.keys(dismissBtn).find((k) => k.startsWith("__reactProps$"))!;
      (Reflect.get(dismissBtn, propsKey) as { onClick?: () => void }).onClick?.();
      await until(() => fakePage.find(firstTestId) === null, "custom-prefix toast dismissed");
    } finally {
      tree.unmount();
      await settle(10);
    }
  });
});

describe("RC-W5B5A-05 (P1/NIT) — T-100 Lifecycle Reset, Pause-on-Modal & Error Clear", () => {
  it("includes birth_into_evolved_era in WORLD_REPLACE_COMMANDS with lifecycle scope", () => {
    assert.equal(WORLD_REPLACE_COMMANDS.has("birth_into_evolved_era"), true);
    assert.equal(isWorldReplaceCommand({ kind: "birth_into_evolved_era" }), true);
    assert.equal(worldResetScopeFor("birth_into_evolved_era"), "lifecycle");
  });

  it("pauses Observer auto-advance when opening BirthIntoEraModal and clears stale modal errors on reopen", async () => {
    installFakeDom();
    const speeds: string[] = [];
    const clockTree = await mountTree(
      createElement(ObserverClockBar, {
        speed: "4x", dateLabel: "Y1208 · Spring", currentYear: 1208, watchCount: 0,
        canBirthIntoEra: true, portalIntoTopbar: false, locale: "en",
        onSelectSpeed: (sp: string) => { speeds.push(sp); },
        onStep: noop,
        onToggleWatchlist: noop,
      }),
    );
    try {
      await until(() => clockTree.find("btn-observer-birth-into-era") !== null, "clock mounted");
      clockTree.click("btn-observer-birth-into-era");
      await until(() => fakePage.find("birth-into-era-modal") !== null, "modal opened");
      assert.deepEqual(speeds, ["pause"], "Opening BirthIntoEraModal must pause running Observer speed");
    } finally {
      clockTree.unmount();
      await until(() => fakePage.find("birth-into-era-modal") === null, "clock modal unmounted");
      await settle(20);
    }

    const modalTree = await mountTree(
      createElement(BirthIntoEraModal, {
        open: true, currentYear: 1245, eraLabel: "Age of Burning Skies", locale: "en",
        onClose: noop,
        onDispatchCommand: async () => ({ ok: false, message: "world tainted", errorCode: "world_tainted" }),
      }),
    );
    try {
      await until(() => fakePage.find("btn-birth-era-confirm") !== null, "modal ready");
      await settle(20);
      fakePage.click("btn-birth-era-confirm");
      await until(() => fakePage.find("birth-era-error") !== null, "error rendered");
      modalTree.render(
        createElement(BirthIntoEraModal, {
          open: false, currentYear: 1245, eraLabel: "Age of Burning Skies", locale: "en", onClose: noop,
        }),
      );
      await until(() => fakePage.find("birth-into-era-modal") === null, "modal closed");
      modalTree.render(
        createElement(BirthIntoEraModal, {
          open: true, currentYear: 1245, eraLabel: "Age of Burning Skies", locale: "en", onClose: noop,
        }),
      );
      await until(() => fakePage.find("birth-into-era-modal") !== null, "modal reopened");
      assert.equal(fakePage.find("birth-era-error"), null, "Stale birth-era-error must clear on reopen");
    } finally {
      modalTree.unmount();
      await settle(10);
    }
  });
});

describe("RC-W5B5A-06 (P2) — Zero Native HTML title= Across All 12 Lane 5B-5a Prod Files", () => {
  it("contains zero native HTML title= attributes across all Lane 5B-5a prod files", () => {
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
      const text = fs.readFileSync(path.join(SRC, rel), "utf8");
      // Match lowercase native HTML JSX open tags containing a title= attribute (never uppercase component props).
      const nativeTitleRe = /<[a-z][a-z0-9-]*\b[^>]*\btitle\s*=\s*["'{]/gs;
      const matches = text.match(nativeTitleRe) ?? [];
      assert.equal(matches.length, 0, `${rel} must not use native HTML title= attributes: ${matches.join(", ")}`);
    }
  });
});
