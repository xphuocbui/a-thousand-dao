/**
 * T-024 (server breakthrough quote, real tribulation waves, Sanctuary gate, fatal route to Succession)
 * and T-058 (cultivate-until-wake presets, wake stops, stop receipt).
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
import type { BreakthroughQuoteDto, CharacterView, Command, PendingModalView, TribulationDetailView, TribulationWaveResultDto, TurnLoopReceiptDto, WireReply } from "@ttd/bridge-types";
import type { TribulationResultPayload } from "../src/ui/windows/tribulation/tribulation_logic.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) return nextResolve(pathToFileURL(candidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && (url.endsWith(".tsx") || url.endsWith(".ts"))) {
      const filePath = fileURLToPath(url);
      if (!filePath.includes(`${path.sep}node_modules${path.sep}`)) {
        const out = ts.transpileModule(fs.readFileSync(filePath, "utf8"), {
          fileName: filePath,
          compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
        });
        return { format: "module", shortCircuit: true, source: out.outputText };
      }
    }
    return nextLoad(url, context);
  },
});

const quoteLib = await import("../src/ui/windows/character/breakthrough_quote.js");
const { CharacterBreakthroughPanel } = await import("../src/ui/windows/character/CharacterBreakthroughPanel.js");
const trib = await import("../src/ui/windows/tribulation/tribulation_logic.js");
const labels = await import("../src/ui/windows/tribulation/tribulation_result_labels.js");
const { TribulationConfirmGrid } = await import("../src/ui/windows/tribulation/TribulationConfirmGrid.js");
const resultView = await import("../src/ui/windows/tribulation/TribulationResultView.js");
const { TribulationResultView } = resultView;
const { TribulationFooterBar } = await import("../src/ui/windows/tribulation/TribulationFooterBar.js");
const { TribulationPrepControls } = await import("../src/ui/windows/tribulation/TribulationPrepControls.js");
const { TribulationAscensionCard } = await import("../src/ui/windows/tribulation/TribulationAscensionCard.js");
const tribHelpers = await import("../src/ui/windows/tribulation/tribulation_helpers.js");
const host = await import("../src/ui/shell/full_screen_host.js");
const { decidePendingAutoOpen } = await import("../src/ui/overlays/observer_hud_effects.js");
const { resolveSessionCommandTimeoutMs } = await import("../src/ui/shell/session_ops.js");
const loop = await import("../src/ui/turn/cultivate_until_wake.js");
const { CultivateLoopControls, CultivateReceiptPanel } = await import("../src/ui/turn/CultivateLoopControls.js");
const { DEFAULT_RPC_TIMEOUT_MS } = await import("../src/client/port_protocol_helpers.js");

const noop = (): void => {};
const LANGS = ["en", "vi", "zh_CN"] as const;
const WEB = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const src = (rel: string): string => fs.readFileSync(path.join(WEB, "src/ui", rel), "utf8");
const tag = (html: string, testId: string): string => new RegExp(`<[a-z]+[^>]*data-testid="${testId}"[^>]*>`).exec(html)?.[0] ?? "";
const count = (html: string, needle: RegExp): number => html.match(new RegExp(needle.source, "g"))?.length ?? 0;

/** Figures no client formula would produce, so a match proves the server value is shown. */
function makeQuote(over: Partial<BreakthroughQuoteDto> = {}): BreakthroughQuoteDto {
  return {
    at_bottleneck: true, is_pill: true, condition_met: true, condition_kind: "tam_ma_max", condition_text: "heart demon 15.00, at most 20",
    pill_id: "i9", pill_rank: 1, chance_pct: 41.3, chance_with_talisman_pct: 44.9, bare_chance_pct: 11.7, talisman_bonus_pp: 5, talisman_effective_pp: 3.6,
    extras_pp: 14, effective_extras_pp: 8.8, soft_knee_pp: 6, ceiling_pp: 10, overflow_pp: 4, backlash_mitigation_frac: 0.17,
    fail_tam_ma_gain: 7.7, projected_fail_tam_ma: 98.7, backlash_after_fail_pct: 42.3, lethal_threshold: 90, failure_is_lethal: true, lethal_chance_pct: 24.8,
    burn_life_available: true, burn_age_cost: 13, retry_chance_pct: 28.9, combined_chance_pct: 58.3, cap22_active: false,
    pavilion_active: true, pavilion_label: "Cloud Calm Pavilion", pavilion_fee_lt: 36, pavilion_affordable: true, pavilion_backlash_mult: 0.57,
    protector_name: "Lâm Tố", protector_tu_vi_loss_mult: 0.7, protector_tam_ma_gain_mult: 0.7, ...over,
  };
}

function makeChar(over: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p1", name: "Hàn Lập", nickname: null, is_player: true, alive: true, age: 60, lifespan_max: 120,
    realm_index: 0, realm_name: "Qi Refining", stage: 3, level: 10, tu_vi: 300, dan_doc: 0, tam_ma: 91,
    sect_id: null, sect_name: null, sect_rank: null, location_id: "l1", location_name: "Peak", balance_lt: 900, combat_rating: 100,
    stats: [], cong_phap: [], gear: [], traits: [], ties: [],
    formation: { preset_slot: "foreseen", diagram_id: "truong_xa", diagram_name: "Long Serpent Line", slotted_arts: 1 },
    co_residing: false, known_manuals: [], plain_arts: [], qualified_variant_elems: [], breakthrough_quote: makeQuote(), ...over,
  };
}

function makeWave(wave: number, over: Partial<TribulationWaveResultDto> = {}): TribulationWaveResultDto {
  return {
    wave, boss_id: "tk_kim_loi_ton", boss_name: `Boss ${wave}`, cleared: true, ending: "ko", seconds: 3.5,
    hp_end: 700, hp_max: 1000, qi_end: 300, qi_max: 400, main_kind: "body", replay_fight_id: `fight_w${wave}`, ...over,
  };
}

function makeTrib(over: Partial<TribulationDetailView> = {}): TribulationDetailView {
  return {
    person_id: "p1", current_realm_index: 2, target_realm_index: 3, target_realm_name: "Nascent Soul", boss_id: "", boss_name: "Minor Tribulation",
    strike_waves: 2, survival_estimate: 0.374, pending: false, replay_fight_id: null, rewards: [], prep_notes: [], pha_canh_count: 1, burn_life_available: true,
    is_peak_realm: false, ...over,
  };
}

const panelHtml = (data: CharacterView, lang: "en" | "vi" | "zh_CN" = "en"): string =>
  renderToStaticMarkup(createElement(CharacterBreakthroughPanel, { data, layerReq: 297, isFull: true, lang }));

const gridHtml = (data: TribulationDetailView, charData: CharacterView, isPeakRealm: boolean, useTalisman = false): string =>
  renderToStaticMarkup(createElement(TribulationConfirmGrid, {
    data, charData, useTalisman, burnLife: false, isPeakRealm, isHeavenlyTribulation: true, bossRevealed: false, bossPortraitUrl: "/x.webp",
    phase2Preview: false, onTogglePhase2: noop, ownedDefTalismans: [], phaCanhCount: 1, prepControlsSlot: null, lang: "en",
  }));

const resultHtml = (result: TribulationResultPayload, lang: "en" | "vi" | "zh_CN" = "en"): string =>
  renderToStaticMarkup(createElement(TribulationResultView, { result, targetRealmIndex: 3, lang, onContinue: noop, onProceedToSuccession: noop }));

describe("T-024 breakthrough quote", () => {
  it("picks the quoted figure for the talisman instead of adding to the chance", () => {
    const quote = makeQuote();
    const plain = quoteLib.readBreakthroughQuote(quote, { useTalisman: false, burnLife: false });
    assert.deepEqual([plain.chancePct, plain.talismanApplied, plain.combinedPct], [41.3, false, 58.3]);
    const armed = quoteLib.readBreakthroughQuote(quote, { useTalisman: true, burnLife: false });
    assert.deepEqual([armed.chancePct, armed.talismanPp], [44.9, 3.6]);
    // The server quotes the combined chance without a talisman, so none is claimed with one.
    assert.equal(armed.combinedPct, null);
  });

  it("ignores the talisman on a bare attempt and burn-life when it is not on offer", () => {
    const view = quoteLib.readBreakthroughQuote(makeQuote({ is_pill: false, burn_life_available: false }), { useTalisman: true, burnLife: true });
    assert.deepEqual([view.chancePct, view.talismanApplied, view.burnLifeArmed], [41.3, false, false]);
  });

  it("passes the 6 / 10 soft knee through as quoted", () => {
    const knee = quoteLib.quoteSoftKnee(makeQuote());
    assert.deepEqual([knee.rawExtrasPp, knee.effectiveExtrasPp, knee.softKneePp, knee.ceilingPp, knee.overflowPp], [14, 8.8, 6, 10, 4]);
  });

  it("states the lethal chance, and an upper bound once a talisman is armed", () => {
    const quote = makeQuote();
    const line = (useTalisman: boolean, lang: "en" | "vi" | "zh_CN"): string =>
      quoteLib.formatQuoteLethalLine(quoteLib.readBreakthroughQuote(quote, { useTalisman, burnLife: false }), lang);
    assert.match(line(false, "en"), /Heart Demon to 98\.7 \(limit 90\).*: 24\.8%/);
    assert.match(line(true, "en"), /at most 24\.8%/);
    assert.match(line(true, "vi"), /tối đa 24,8%/);
    assert.match(line(true, "zh_CN"), /至多 24\.8%/);
  });

  it("takes the years burned from the quote", () => {
    const quote = makeQuote();
    const view = quoteLib.readBreakthroughQuote(quote, { useTalisman: false, burnLife: true });
    assert.equal(quoteLib.formatBurnLifeLine(quote, view, 60, "en"), "Age cost: −13y · Lifespan left: 60y → 47y · Retry: 28.9% · Combined: 58.3%");
  });

  it("shows server figures in the panel, and never the old missing-quote text", () => {
    const html = panelHtml(makeChar());
    for (const text of ["41.3%", "98.7", "24.8%", "Cloud Calm Pavilion", "36 LT", "−43%", "Lâm Tố"]) assert.ok(html.includes(text), text);
    assert.notEqual(tag(html, "bt-lethal-warning"), "");
    assert.notEqual(tag(html, "preflight-bt-soft-knee"), "");
    assert.doesNotMatch(html, /unavailable/i);
  });

  it("drops the warning and helpers the server does not quote", () => {
    const html = panelHtml(makeChar({ breakthrough_quote: makeQuote({ failure_is_lethal: false, lethal_chance_pct: 0, pavilion_active: false, pavilion_label: null, pavilion_fee_lt: null, protector_name: null }) }));
    for (const id of ["bt-lethal-warning", "bt-pavilion-row", "bt-protector-row"]) assert.equal(tag(html, id), "", id);
  });

  it("follows the server on a full bar when the level cost on screen is higher", () => {
    assert.match(panelHtml(makeChar({ tu_vi: 240 })), /Cultivation bar full \(240\)/);
    assert.match(panelHtml(makeChar({ tu_vi: 300 })), /Cultivation bar full \(300 \/ 297\)/);
  });

  it("renders in Vietnamese and Chinese", () => {
    assert.match(panelHtml(makeChar(), "vi"), /Lần đột phá này: 41,3% thành công/);
    assert.match(panelHtml(makeChar(), "zh_CN"), /本次突破：41\.3% 成功/);
  });

  it("keeps no breakthrough formula in the client", () => {
    for (const rel of ["windows/character/CharacterBreakthroughPanel.tsx", "windows/character/breakthrough_quote.ts", "windows/tribulation/tribulation_logic.ts"]) {
      assert.doesNotMatch(src(rel), /Math\.exp|softKnee\(|\+ 5\b|BASE_CHANCE/, rel);
    }
  });
});

describe("T-024 tribulation hall", () => {
  it("counts an armed talisman once", () => {
    const char = makeChar({ realm_index: 2 });
    const odds = (useTalisman: boolean) => trib.computeTribulationOddsDetails(makeTrib(), char, { useTalisman, burnLife: false, lang: "en" });
    assert.equal(odds(false).effectiveChancePct, 41.3);
    assert.equal(odds(true).effectiveChancePct, 44.9);
    // The server estimate already includes a held talisman, so the switch leaves it alone.
    assert.equal(odds(true).survivalPct, odds(false).survivalPct);
    assert.equal(odds(true).breakdownLines.filter((l) => l.includes("Phá Cảnh Phù")).length, 1);
  });

  it("shows only the waves the server sent", () => {
    const real = trib.buildTribulationResultPayload(makeTrib({ last_survived: true, last_fatal: false, result_waves: [makeWave(1), makeWave(2)] }), "success", false);
    assert.deepEqual(real.waves.map((w) => w.boss_name), ["Boss 1", "Boss 2"]);
    assert.deepEqual([real.wave_count, real.waves_cleared], [2, 2]);
    for (const empty of [null, makeTrib(), makeTrib({ last_survived: true, last_fatal: false, result_waves: null })]) {
      assert.deepEqual(trib.buildTribulationResultPayload(empty, "success", false).waves, []);
    }
  });

  it("does not pass off an older tribulation's waves as this attempt's", () => {
    const stale = makeTrib({ last_survived: true, last_fatal: false, result_waves: [makeWave(1)] });
    assert.deepEqual(trib.buildTribulationResultPayload(stale, "failed", false).waves, []);
    assert.deepEqual(trib.buildTribulationResultPayload(stale, "fatal", false).waves, []);
  });

  it("ties each replay button to its own wave and disables it without a recording", () => {
    const base = trib.buildTribulationResultPayload(makeTrib({ last_survived: true, last_fatal: false, result_waves: [makeWave(1)] }), "success", false);
    assert.doesNotMatch(tag(resultHtml(base), "btn-tribulation-watch-wave-1"), /disabled=""/);
    assert.match(tag(resultHtml({ ...base, waves: [makeWave(1, { replay_fight_id: null })] }), "btn-tribulation-watch-wave-1"), /disabled=""/);
    assert.match(src("windows/tribulation/TribulationResultView.tsx"), /navigateToWindow\("fight", replayId, "playback"\)/);
  });

  it("sends a life that ended to Succession", () => {
    const dead = trib.buildTribulationResultPayload(
      makeTrib({ strike_waves: 4, last_survived: false, last_fatal: true, result_waves: [makeWave(1, { cleared: false, hp_end: 0, run_remaining: { "tal:pha_canh:t2": 2 } })] }), "fatal", true);
    const html = resultHtml(dead);
    assert.match(tag(html, "tribulation-result-hero"), /data-outcome="fatal"/);
    assert.equal(count(html, /tribulation-wave-card-/), 1);
    assert.notEqual(tag(html, "btn-tribulation-proceed-succession"), "");
    assert.equal(tag(html, "btn-tribulation-result-continue"), "");
    assert.match(html, /Pha Canh ×2/);

    const ascended = resultHtml({ ...dead, survived: true, fatal: false });
    assert.notEqual(tag(ascended, "btn-tribulation-proceed-succession"), "");
    const lived = resultHtml({ ...dead, survived: true, fatal: false, is_ascension: false });
    assert.equal(tag(lived, "btn-tribulation-proceed-succession"), "");
    assert.notEqual(tag(lived, "btn-tribulation-result-continue"), "");
    assert.match(src("windows/tribulation/route.tsx"), /navigateToWindow\("succession", "", "post_death"\)/);
  });

  it("shows the Sanctuary only at the peak realm", () => {
    const sanctuary = { sanctuary_prep_mult: 1.43, sanctuary_fee_lt: 27_000, sanctuary_affordable: true, base_rest_pulses: 8, bonus_rest_pulses: 4, rest_pulses: 12 };
    assert.equal(tag(gridHtml(makeTrib(sanctuary), makeChar({ realm_index: 2 }), false), "tribulation-ascension-sanctuary-card"), "");
    const peak = gridHtml(makeTrib({ ...sanctuary, current_realm_index: 4, target_realm_index: 4, is_peak_realm: true, strike_waves: 4 }), makeChar({ realm_index: 4, breakthrough_quote: null }), true);
    assert.notEqual(tag(peak, "tribulation-ascension-sanctuary-card"), "");
    assert.match(peak, /×1\.43/);
  });

  it("words every outcome in three languages", () => {
    const base: TribulationResultPayload = { survived: false, fatal: false, is_ascension: false, wave_count: 2, waves_cleared: 1, waves: [] };
    const outcomes: readonly TribulationResultPayload[] = [
      { ...base, survived: true, is_ascension: true }, { ...base, survived: true }, { ...base, fatal: true }, { ...base, fatal: true, wave_count: 0 }, { ...base, wave_count: 0 },
    ];
    const titles = new Set(outcomes.flatMap((o) => LANGS.map((lang) => labels.tribulationOutcomeText(o, 3, lang).title)));
    assert.equal(titles.size, outcomes.length * LANGS.length);
  });
});

describe("REG-W4BCL02-01 the life_over dialogue waits for the tribulation hall", () => {
  const pending = (payload: PendingModalView["payload"]): PendingModalView => ({ payload }) as PendingModalView;
  const over = pending({ kind: "life_over", person_name: "Han" } as PendingModalView["payload"]);
  const decide = (view: PendingModalView, screen: string | null, handled: string) =>
    decidePendingAutoOpen(view, 0, host.shouldDeferLifeOverModal(screen), handled);

  it("holds it back on the hall, a replay and Succession only", () => {
    for (const kind of ["tribulation", "fight", "succession"]) assert.equal(host.shouldDeferLifeOverModal(kind), true, kind);
    for (const kind of [null, undefined, "", "abode", "dao_do", "auction"]) assert.equal(host.shouldDeferLifeOverModal(kind), false, String(kind));
  });

  it("never marks it as handled while it waits, so the map opens it at once", () => {
    let handled = "";
    for (const screen of ["tribulation", "fight", "tribulation", "succession", "tribulation"]) {
      const step = decide(over, screen, handled);
      assert.deepEqual(step, { key: "", open: null }, screen);
      handled = step.key;
    }
    const onMap = decide(over, null, handled);
    assert.equal(onMap.open, over.payload);
    assert.match(onMap.key, /^0::life_over:/);
  });

  it("lets every other dialogue through", () => {
    for (const payload of [{ kind: "event", event_id: "e1" }, { kind: "tribulation_reward", step_id: "s1", rewards: [] }]) {
      const view = pending(payload as PendingModalView["payload"]);
      assert.equal(decide(view, "tribulation", "").open, view.payload, payload.kind);
    }
  });

  it("is wired to the screen that is open", () => {
    const mount = src("overlays/HudOverlaysMount.tsx");
    assert.match(mount, /usePendingModalAutoOpen\(\{[^}]*observerMode: isObserverActive \|\| shouldDeferLifeOverModal\(effectiveFullScreenKind\)/);
    assert.ok(mount.split("\n").length <= 551);
  });

  it("closes combat preparation once the life has ended", () => {
    const footer = (lifeEnded: boolean): string => renderToStaticMarkup(createElement(TribulationFooterBar, { canAttempt: false, isPeakRealm: true, lifeEnded, onArmAttempt: noop, lang: "en" }));
    assert.match(tag(footer(true), "btn-tribulation-prepare-combat"), /disabled=""/);
    assert.doesNotMatch(tag(footer(false), "btn-tribulation-prepare-combat"), /disabled=""/);
  });
});

describe("REG-W4BCL02-02 every attempt starts its own reveal", () => {
  const two: TribulationResultPayload = { survived: true, fatal: false, is_ascension: false, wave_count: 2, waves_cleared: 2, waves: [makeWave(1), makeWave(2)] };

  it("starts at the first wave, or at the end for a result already seen", () => {
    const start = resultView.computeInitialRevealState;
    assert.deepEqual(start(0), { revealedCount: 0, finalShown: true });
    assert.deepEqual(start(1), { revealedCount: 1, finalShown: true });
    assert.deepEqual(start(2), { revealedCount: 1, finalShown: false });
    assert.deepEqual(start(4, true), { revealedCount: 4, finalShown: true });
  });

  it("renders the steps for a new result and every replay for a stored one", () => {
    const fresh = resultHtml(two);
    for (const id of ["tribulation-wave-card-1", "btn-tribulation-next-wave", "btn-tribulation-reveal-all"]) assert.notEqual(tag(fresh, id), "", id);
    assert.equal(tag(fresh, "tribulation-wave-card-2"), "");
    const stored = renderToStaticMarkup(createElement(TribulationResultView, { result: two, targetRealmIndex: 3, lang: "en", initialRevealAll: true, onContinue: noop, onProceedToSuccession: noop }));
    for (const id of ["btn-tribulation-watch-wave-1", "btn-tribulation-watch-wave-2", "btn-tribulation-result-continue"]) assert.notEqual(tag(stored, id), "", id);
    assert.equal(tag(stored, "btn-tribulation-next-wave"), "");
  });

  it("drops the previous result when an attempt starts, and remounts for the next", () => {
    const route = src("windows/tribulation/route.tsx");
    assert.match(route, /if \(kind === "attempt" \|\| kind === "ascension"\) \{\s*setLiveResultPayload\(null\);/);
    assert.match(route, /key=\{liveResultPayload !== null \? `live-\$\{resultSeq\}`/);
    const view = src("windows/tribulation/TribulationResultView.tsx");
    assert.match(view, /if \(revealedFor !== result\)/);
    assert.match(view, /scrollIntoView\(\{ block: "start" \}\);\s*\}, \[result\]\)/);
  });
});

describe("REG-W4BCL02-03 a wave replay returns to the tribulation hall", () => {
  type HostState = ReturnType<typeof host.createFullScreenHostState>;
  type HostAction = Parameters<typeof host.fullScreenHostReducer>[1];
  const run = (...actions: readonly HostAction[]): HostState => actions.reduce<HostState>((s, a) => host.fullScreenHostReducer(s, a), host.createFullScreenHostState());
  const hall: HostAction = { type: "open", kind: "tribulation" };
  const replay: HostAction = { type: "open", kind: "fight", subject: "trib_w1", section: "playback" };

  it("goes back however the replay is left, once", () => {
    assert.equal(run(hall, replay).active?.kind, "fight");
    const leaving: readonly (readonly HostAction[])[] = [
      [{ type: "close" }], [{ type: "escape" }], [{ type: "request_back" }],
      [{ type: "set_uncommitted_edits", dirty: true }, { type: "request_back" }, { type: "leave_decided", go: true }],
    ];
    for (const leave of leaving) {
      const back = run(hall, replay, ...leave);
      assert.deepEqual([back.visible, back.active?.kind, back.returnTo ?? null, back.backVisible], [true, "tribulation", null, true], leave[0]!.type);
      assert.equal(host.isFullScreenLocked(back), false);
      assert.equal(host.fullScreenHostReducer(back, { type: "close" }).visible, false);
    }
  });

  it("keeps the way back while the Wiki covers the replay", () => {
    const back = run(hall, replay, { type: "suspend_for_wiki", wikiOpened: true }, { type: "resume_from_wiki" }, { type: "close" });
    assert.equal(back.active?.kind, "tribulation");
  });

  it("closes to the map for a new world, any other fight, and Succession", () => {
    for (const state of [
      run(hall, replay, { type: "reset" }),
      run(replay, { type: "close" }),
      run(hall, { type: "open", kind: "fight", subject: "x" }, { type: "close" }),
      run({ type: "open", kind: "abode" }, replay, { type: "close" }),
    ]) assert.deepEqual([state.visible, state.active, state.returnTo ?? null], [false, null, null]);
    const succession = run(hall, replay, { type: "open", kind: "succession", postDeathSuccession: true });
    assert.deepEqual([succession.active?.kind, succession.returnTo ?? null], ["succession", null]);
  });

  it("rebuilds the result from the waves the server keeps", () => {
    const hydrate = trib.hydrateTribulationResultPayload;
    const waves = [makeWave(1), makeWave(2), makeWave(3), makeWave(4)];
    for (const none of [null, makeTrib(), makeTrib({ last_survived: true, result_waves: null }), makeTrib({ last_survived: true, result_waves: [] }), makeTrib({ result_waves: waves })]) assert.equal(hydrate(none), null);
    const brief = (r: TribulationResultPayload | null) => r && [r.survived, r.fatal, r.is_ascension, r.wave_count, r.waves_cleared, r.waves.length];
    assert.deepEqual(brief(hydrate(makeTrib({ pending: true, last_survived: true, last_fatal: false, result_waves: waves.slice(0, 2) }))), [true, false, false, 2, 2, 2]);
    const peak = { is_peak_realm: true, strike_waves: 4 };
    assert.deepEqual(brief(hydrate(makeTrib({ ...peak, last_survived: false, last_fatal: true, result_waves: [makeWave(1, { cleared: false })] }))), [false, true, true, 4, 0, 1]);
    assert.deepEqual(brief(hydrate(makeTrib({ ...peak, last_survived: true, last_fatal: false, result_waves: waves }))), [true, false, true, 4, 4, 4]);
  });

  it("keeps talisman names for the same person in the same world", () => {
    tribHelpers.rememberTribulationStockNames(3, "p1", new Map([["pha_canh", "Phá Cảnh Phù"]]));
    assert.equal(tribHelpers.recallTribulationStockNames(3, "p1")?.get("pha_canh"), "Phá Cảnh Phù");
    assert.equal(tribHelpers.recallTribulationStockNames(4, "p1"), null);
    assert.equal(tribHelpers.recallTribulationStockNames(3, "p2"), null);
  });
});

describe("RC-W4BCL02-04..09 tribulation and breakthrough wording", () => {
  const pill = { id: "i9", name: "Hóa Anh Đan", kind: "pill", template_id: "hoa_anh_dan", qty: 1, grade: 1 } as never;
  const prep = (quote: BreakthroughQuoteDto, lang: "en" | "vi" | "zh_CN" = "en"): string => renderToStaticMarkup(createElement(TribulationPrepControls, {
    data: makeTrib(), lang, quote, breakthroughPills: [pill], selectedPillId: "", onSelectPill: noop, useTalisman: false, onToggleTalisman: noop,
    phaCanhCount: 2, isPeakRealm: false, playerLevel: 80, busyCmd: false, locked: false, onRunCommand: async () => {},
  }));

  it("prices a Sanctuary the player cannot pay for", () => {
    const card = (affordable: boolean, mult: number, lang: "en" | "vi" = "en"): string => renderToStaticMarkup(createElement(TribulationAscensionCard, {
      data: makeTrib({ strike_waves: 4, sanctuary_prep_mult: mult, sanctuary_fee_lt: 27_000, sanctuary_affordable: affordable }), lang }));
    const short = card(false, 1);
    assert.match(short, /27\.0K LT \(Short\)/);
    assert.doesNotMatch(short, /None \(/);
    assert.match(card(true, 1.43, "vi"), /×1,43/);
  });

  it("enables the talisman switch only when the attempt can use it", () => {
    assert.doesNotMatch(tag(prep(makeQuote()), "checkbox-tribulation-talisman"), /disabled=""/);
    assert.match(tag(prep(makeQuote({ is_pill: false })), "checkbox-tribulation-talisman"), /disabled=""/);
    assert.match(src("windows/tribulation/TribulationPrepControls.tsx"), /quote\?\.is_pill === false\s*\? uiText\(lang, "The realm condition is not met/);
  });

  it("writes percentage points and decimals in the active language", () => {
    assert.match(prep(makeQuote(), "vi"), /\+3,6 điểm %/);
    assert.match(prep(makeQuote(), "zh_CN"), /\+3\.6 个百分点/);
    const quote = makeQuote({ condition_text: "heart demon 15.50, at most 20" });
    assert.equal(quoteLib.formatBreakthroughCondition(quote, "vi"), "Tâm ma 15,5 (tối đa 20)");
    assert.equal(quoteLib.formatBreakthroughCondition(makeQuote(), "en"), "Heart Demon 15 (at most 20)");
  });

  it("mentions Last Radiance only while it is counted", () => {
    assert.notEqual(tag(panelHtml(makeChar({ breakthrough_quote: makeQuote({ cap22_active: true }) })), "bt-last-radiance"), "");
    assert.equal(tag(panelHtml(makeChar()), "bt-last-radiance"), "");
  });

  it("leaves Sanctuary pulses out below the peak realm", () => {
    const html = gridHtml(makeTrib({ base_rest_pulses: 8, bonus_rest_pulses: 4, rest_pulses: 12 }), makeChar({ realm_index: 2 }), false);
    assert.match(tag(html, "tribulation-rest-pulse-note") + html.slice(html.indexOf("tribulation-rest-pulse-note"), html.indexOf("tribulation-rest-pulse-note") + 600), /\b8\b/);
    assert.doesNotMatch(html.slice(html.indexOf("tribulation-rest-pulse-note"), html.indexOf("tribulation-rest-pulse-note") + 600), /\b12\b/);
  });
});

describe("T-058 cultivate until wake", () => {
  const receipt = (over: Partial<TurnLoopReceiptDto> = {}): TurnLoopReceiptDto => ({
    verb: "cultivate", seasons_elapsed: 6, requested_seasons: 40, stop_reason: "breakthrough_bottleneck", random_events_enabled: true, summary: "server text", ...over,
  });
  const prefs = { quest_deadline: true, watched_auction: false, upkeep_shortfall: true, heart_demon: true, open_secret_realm: false, ripe_herb: true };
  const controls = (presetId: "one" | "until_wake", lang: "en" | "vi" | "zh_CN" = "en"): string =>
    renderToStaticMarkup(createElement(CultivateLoopControls, { lang, presetId, wakePrefs: prefs, disabled: false, onPreset: noop, onToggleWake: noop }));

  it("builds an open Cultivate command, not a retreat", () => {
    assert.deepEqual(loop.buildCultivateLoopCommand(loop.cultivatePreset("until_wake")), { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 0, target_id: "until_something_matters" });
    assert.deepEqual(loop.CULTIVATE_PRESETS.map((p) => p.count), [1, 4, 12, 0]);
  });

  it("matches the season limit in the game data", () => {
    const data = JSON.parse(fs.readFileSync(path.resolve(WEB, "../../../assets/data/session_actions.json"), "utf8")) as { cultivate?: { max_seasons_per_command?: number } };
    assert.equal(data.cultivate?.max_seasons_per_command, loop.CULTIVATE_MAX_SEASONS);
    assert.ok(DEFAULT_RPC_TIMEOUT_MS >= 30_000);
  });

  it("saves the six wake stops and keeps the saved season cap", () => {
    assert.deepEqual(loop.buildWakePrefsCommand(prefs, { retreat_wake_on_season_cap: false, retreat_max_seasons: 9 }), {
      kind: "set_retreat_wake_prefs", wake_on_event: true, wake_on_season_cap: false, max_seasons: 9, wake_quest_deadline: true, wake_watched_auction: false,
      wake_upkeep_shortfall: true, wake_heart_demon: true, wake_open_secret_realm: false, wake_ripe_herb: true,
    });
  });

  it("shows presets always, and wake stops only for a longer run", () => {
    const one = controls("one");
    for (const p of loop.CULTIVATE_PRESETS) assert.notEqual(tag(one, `focus-cultivate-preset-${p.id}`), "", p.id);
    assert.equal(tag(one, "focus-cultivate-wake-prefs"), "");
    const open = controls("until_wake");
    assert.match(tag(open, "focus-cultivate-preset-until_wake"), /aria-pressed="true"/);
    assert.match(tag(open, "focus-cultivate-wake-ripe_herb"), /aria-pressed="true"/);
    assert.match(tag(open, "focus-cultivate-wake-watched_auction"), /aria-pressed="false"/);
    for (const s of loop.ALWAYS_ON_STOPS) assert.match(tag(open, `focus-cultivate-stop-${s.id}`), /^<span/, s.id);
    assert.match(open, /Random events stay on/);
    assert.match(controls("until_wake", "vi"), /Sự kiện ngẫu nhiên vẫn diễn ra/);
    assert.match(controls("until_wake", "zh_CN"), /随机事件照常发生/);
  });

  it("saves the stops first, then runs, and returns the receipt", async () => {
    const sent: Command["kind"][] = [];
    const report: Partial<Extract<WireReply, { kind: "season_report" }>> = { kind: "season_report", turn_receipt: receipt() };
    const wake = loop.buildWakePrefsCommand(prefs, null);
    const out = await loop.runCultivateLoop(async (c) => { sent.push(c.kind); return report as WireReply; }, loop.cultivatePreset("until_wake"), wake);
    assert.deepEqual(sent, ["set_retreat_wake_prefs", "run_turn_verb"]);
    assert.deepEqual(out, { ok: true, receipt: receipt() });
  });

  it("reports a refusal, a lost connection and a missing receipt as failures", async () => {
    const preset = loop.cultivatePreset("until_wake");
    const wake = loop.buildWakePrefsCommand(prefs, null);
    let posts = 0;
    const refused = await loop.runCultivateLoop(async () => { posts += 1; return { kind: "error", error: { code: "modal_open", message: "An event waits." } } as WireReply; }, preset, wake);
    assert.deepEqual([refused, posts], [{ ok: false, message: "An event waits.", errorCode: "modal_open" }, 1]);
    const lost = await loop.runCultivateLoop(async () => { throw new Error("gone"); }, preset, wake);
    assert.deepEqual(lost, { ok: false, message: "gone", errorCode: null });
    const bare = await loop.runCultivateLoop(async () => ({ kind: "season_report" }) as WireReply, preset, wake);
    assert.equal(bare.ok, false);
  });

  it("explains every stop reason in three languages without the English wire text", () => {
    const reasons = ["completed", "breakthrough_bottleneck", "critical_health", "low_lifespan", "ripe_herb", "known_death", "quest_deadline", "heart_demon", "watched_auction", "upkeep_shortfall", "open_secret_realm", "life_over", "modal_blocker"];
    const texts = reasons.flatMap((stop_reason) => LANGS.map((lang) => loop.describeReceipt(receipt({ stop_reason }), 0, lang).reason));
    assert.equal(new Set(texts).size, reasons.length * LANGS.length);
    assert.ok(!texts.includes("server text"));
    const blockers = ["perk_waiting", "glimpse_waiting", "tribulation_reward_waiting", "mercy_waiting", "event_waiting"];
    assert.equal(new Set(blockers.map((k) => loop.blockerLabel(k, "vi"))).size, blockers.length);
  });

  it("renders the seasons, the reason and where to go", () => {
    const html = (r: TurnLoopReceiptDto, realmIndex: number, lang: "en" | "vi" | "zh_CN" = "en"): string =>
      renderToStaticMarkup(createElement(CultivateReceiptPanel, { receipt: r, realmIndex, lang, onLeave: noop }));
    const low = html(receipt(), 0);
    assert.match(tag(low, "cultivate-receipt"), /data-stop-reason="breakthrough_bottleneck"/);
    assert.match(low, /Cultivated for 6 seasons \(1\.5 years\)/);
    assert.match(low, /Go to Breakthrough/);
    assert.match(html(receipt(), 2), /Prepare Tribulation/);
    const blocked = html(receipt({ stop_reason: "modal_blocker", blocker_kind: "mercy_waiting", seasons_elapsed: 1 }), 0);
    assert.match(blocked, /Cultivated for 1 season</);
    assert.match(blocked, /a defeated foe&#x27;s fate/);
    assert.equal(tag(blocked, "btn-cultivate-receipt-action"), "");
    assert.match(html(receipt(), 0, "vi"), /Đã tu luyện 6 mùa \(1,5 năm\)/);
  });

  it("leads to the full screen that opened under the modal, and to nothing for a dialogue above it", () => {
    const action = (blocker_kind: string) => loop.describeReceipt(receipt({ stop_reason: "modal_blocker", blocker_kind }), 0, "en").action;
    assert.deepEqual([action("glimpse_waiting")?.window, action("glimpse_waiting")?.section], ["dao_do", "the_way"]);
    assert.deepEqual([action("tribulation_reward_waiting")?.window, action("tribulation_reward_waiting")?.section], ["tribulation", ""]);
    for (const kind of ["event_waiting", "mercy_waiting", "perk_waiting"]) assert.equal(action(kind), null, kind);
  });

  it("gives a run of several seasons the long time limit", () => {
    const run = (count?: number): number | undefined => resolveSessionCommandTimeoutMs({ kind: "run_turn_verb", verb: { kind: "cultivate" }, count: count ?? null, target_id: null } as Command);
    assert.deepEqual([run(0), run(4), run(12), run(1), run()], [120_000, 120_000, 120_000, 60_000, 60_000]);
    assert.equal(resolveSessionCommandTimeoutMs({ kind: "new_game" } as Command), 120_000);
    assert.equal(resolveSessionCommandTimeoutMs({ kind: "meditate_heart_demon" }), undefined);
  });

  it("starts one run per press, keeps the stops locally and clears the staged focus", () => {
    const modal = src("overlays/FocusComparisonModal.tsx");
    const start = modal.slice(modal.indexOf("const startCultivateLoop"), modal.indexOf("const handleConfirm"));
    assert.match(start, /if \(runningRef\.current\) return;\s*runningRef\.current = true;/);
    assert.match(start, /finally\(\(\) => \{\s*runningRef\.current = false;\s*if \(openRef\.current\) setRunning\(false\);/);
    assert.ok(start.indexOf("saveGranularWakePrefs(wakePrefs)") > 0 && start.indexOf("saveGranularWakePrefs(wakePrefs)") < start.indexOf("runCultivateLoop("));
    assert.match(start, /seasons_elapsed > 0\) window\.dispatchEvent\(new CustomEvent\("ttd:stage-turn-focus", \{ detail: CLEARED_FOCUS_PLAN \}\)\)/);
    assert.match(modal.slice(modal.indexOf("const handleConfirm")), /^const handleConfirm = \(\): void => \{\s*if \(runningRef\.current\) return;/);
  });

  it("wires the presets into the Season Focus modal", () => {
    const modal = src("overlays/FocusComparisonModal.tsx");
    for (const text of ["<CultivateLoopControls", "<CultivateReceiptPanel", "runCultivateLoop(postCommand"]) assert.ok(modal.includes(text), text);
  });
});

describe("T-024 / T-058 file hygiene", () => {
  it("keeps files small, LF, typed and on theme colours", () => {
    const dir = path.join(WEB, "src/ui/windows/tribulation");
    const files = [
      ...fs.readdirSync(dir).map((f) => `windows/tribulation/${f}`),
      "windows/character/CharacterBreakthroughPanel.tsx", "windows/character/breakthrough_quote.ts",
      "overlays/FocusComparisonModal.tsx", "turn/CultivateLoopControls.tsx", "turn/cultivate_until_wake.ts",
    ];
    for (const rel of files) {
      const text = src(rel);
      assert.ok(text.split("\n").length <= 600, `${rel} is too long`);
      assert.ok(!text.includes("\r"), `${rel} has CR`);
      const code = text.replace(/\/\*[\s\S]*?\*\//g, "");
      assert.doesNotMatch(code, /\bas any\b|\bas unknown as\b|@ts-(?:ignore|expect-error)/, rel);
      assert.doesNotMatch(code, /#[0-9a-fA-F]{6}\b|\brgba?\(|\stitle="/, rel);
    }
  });
});
