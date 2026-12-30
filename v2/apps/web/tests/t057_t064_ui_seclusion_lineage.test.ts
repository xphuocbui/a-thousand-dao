/**
 * T-057 (seclusion, travel staging, retreat wake keys) and T-064 (relationships, lineage tree):
 * projection maths, wake-key hydration, option cards, tie/deceased markup and lineage view maths.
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
import type { LineageNode } from "../src/ui/widgets/LineageTreeCanvasModel.js";
import type { ExtendedTieRowDto, MetAcquaintanceDto } from "../src/ui/windows/relationships/tie_logic.js";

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

const focus = await import("../src/ui/overlays/focus_comparison_helpers.js");
const { FocusRetreatControls, FocusTravelControls } = await import("../src/ui/overlays/focus_comparison_controls.js");
const { SettingsRetreatSection } = await import("../src/ui/settings/SettingsRetreatSection.js");
const model = await import("../src/ui/widgets/LineageTreeCanvasModel.js");
const { LineageTreeCanvas } = await import("../src/ui/widgets/LineageTreeCanvas.js");
const { TieCard } = await import("../src/ui/windows/relationships/TieCard.js");
const { MetCard } = await import("../src/ui/windows/relationships/MetCard.js");
const { TieActionConfirm, tieConfirmPrompt } = await import("../src/ui/windows/relationships/TieActionConfirm.js");
const { resolveTieKind } = await import("../src/ui/windows/relationships/tie_logic.js");
const { provinceFundBlockReason } = await import("../src/ui/windows/provinces/province_route_helpers.js");

const noop = (): void => {};
const WEB = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const src = (rel: string): string => fs.readFileSync(path.join(WEB, "src/ui", rel), "utf8");
const tag = (html: string, testId: string): string => new RegExp(`<[a-z]+[^>]*data-testid="${testId}"[^>]*>`).exec(html)?.[0] ?? "";

function player(opts: { rate?: number; req?: number; tuVi?: number; secluded?: boolean; realm?: number; tamMa?: number } = {}): CharacterView {
  const steps = opts.secluded === true ? [{ label_key: "closed_door" }] : [];
  const view: unknown = {
    person_id: "p1", tu_vi: opts.tuVi ?? 0, realm_index: opts.realm ?? 0, tam_ma: opts.tamMa ?? 0, sect_id: null,
    stats: [
      { key: "tu_vi_rate_season", total: opts.rate ?? 100, breakdown: { steps } },
      { key: "tu_vi_req", total: opts.req ?? 1000, breakdown: null },
    ],
  };
  return view as CharacterView;
}

type OptionParams = Parameters<typeof focus.buildFocusComparisonOptions>[0];
function option(id: string, over: Partial<OptionParams> = {}) {
  const all = focus.buildFocusComparisonOptions({
    lang: "en", player: player(), targetPlaceId: "l12", targetPlaceName: "Thanh Vân", travelSeasons: 1,
    retreatSeasons: 4, sucDia: false, anThan: false, hasAbode: true, ...over,
  });
  const hit = all.find((o) => o.id === id);
  assert.ok(hit, `option ${id}`);
  return hit;
}

describe("T-057 seclusion projection", () => {
  it("applies x1.20 only at home and only after the settling-in season", () => {
    const fresh = focus.projectSeclusion(player(), 4, true);
    assert.equal(fresh.openGain, 400);
    assert.ok(Math.abs(fresh.gain - 460) < 1e-9);
    assert.equal(fresh.warmupSeasons, 1);
    const away = focus.projectSeclusion(player(), 4, false);
    assert.equal(away.gain, away.openGain);
    assert.equal(away.warmupSeasons, 0);
    assert.equal(focus.projectSeclusion(player(), 1, true).gain, 100);
  });

  it("does not count the multiplier twice when the rate already includes it", () => {
    const p = player({ rate: 120, secluded: true });
    assert.equal(focus.openCultivationRate(p), 100);
    const proj = focus.projectSeclusion(p, 3, true);
    assert.ok(Math.abs(proj.gain - 360) < 1e-9);
    assert.equal(proj.warmupSeasons, 0);
  });

  it("finds the smallest season count that really fills the bar", () => {
    for (const secluded of [false, true]) for (const atHome of [false, true]) for (const req of [90, 100, 101, 220, 340, 1000, 2500]) {
      const p = player({ rate: secluded ? 120 : 100, req, secluded });
      const n = focus.estimateSeasonsToBottleneck(p, atHome);
      const label = `req=${req} atHome=${atHome} secluded=${secluded} n=${n}`;
      assert.ok(focus.projectSeclusion(p, n, atHome).gain >= req - 1e-6, `${label} fills`);
      if (n > 1) assert.ok(focus.projectSeclusion(p, n - 1, atHome).gain < req - 1e-6, `${label} is minimal`);
    }
    assert.equal(focus.estimateSeasonsToBottleneck(player({ tuVi: 1000 })), 1);
    assert.equal(focus.estimateSeasonsToBottleneck(player({ req: 1_000_000 })), 40);
    assert.equal(focus.estimateSeasonsToBottleneck(null), 4);
  });

  it("shows closed-door, open and explore gains on the cards", () => {
    assert.match(option("closed_door", { atHome: true }).gainText, /^\+460 /);
    assert.match(option("closed_door", { atHome: false }).gainText, /^\+400 /);
    assert.match(option("cultivate").gainText, /^\+100 /);
    assert.doesNotMatch(option("explore").gainText, /\d/);
    assert.equal(option("closed_door", { player: player({ tamMa: 60 }) }).riskTier, "high");
    assert.equal(option("closed_door", { retreatSeasons: 1 }).seasonText, "1 season");
  });

  it("explains the projection and warns when nothing can wake the player", () => {
    const render = (atHome: boolean, wakePrefs = focus.DEFAULT_GRANULAR_WAKE_PREFS): string =>
      renderToStaticMarkup(createElement(FocusRetreatControls, {
        lang: "en", projection: focus.projectSeclusion(player(), 4, atHome), bottleneckSeasons: 9, wakePrefs, onSeasons: noop, onToggleWake: noop,
      }));
    const home = render(true);
    assert.match(home, /\+460 \(\+60\)/);
    assert.match(home, /settling in at the normal rate/);
    assert.equal(home.match(/data-testid="focus-wake-pref-/g)?.length, 6);
    assert.doesNotMatch(home, /focus-wake-none/);
    assert.match(render(false), /away from your abode/);
    assert.match(render(true, focus.withMasterWake(focus.DEFAULT_GRANULAR_WAKE_PREFS, false)), /focus-wake-none/);
  });
});

describe("T-057 retreat wake keys", () => {
  const D = focus.DEFAULT_GRANULAR_WAKE_PREFS;

  it("prefers the save's keys and keeps the fallback for keys it never set", () => {
    assert.equal(focus.granularWakeFromSummary(null, D), D);
    const mixed = focus.granularWakeFromSummary({ retreat_wake_on_event: true, retreat_wake_heart_demon: false, retreat_wake_open_secret_realm: true } as never, D);
    assert.deepEqual(mixed, { ...D, heart_demon: false, open_secret_realm: true });
  });

  it("treats an old save with the master switch off as waking on nothing", () => {
    assert.ok(Object.values(focus.granularWakeFromSummary({ retreat_wake_on_event: false } as never, D)).every((v) => !v));
    assert.equal(focus.granularWakeFromSummary({ retreat_wake_on_event: false, retreat_wake_ripe_herb: true } as never, D).ripe_herb, true);
  });

  it("moves all six keys with the master switch without losing a custom set", () => {
    const off = focus.withMasterWake(D, false);
    assert.ok(Object.values(off).every((v) => !v));
    assert.deepEqual(focus.withMasterWake(off, true), D);
    const custom = { ...off, heart_demon: true };
    assert.equal(focus.withMasterWake(custom, true), custom);
  });

  it("renders six switches in Settings, all locked without a world", () => {
    const render = (hasActiveWorld: boolean): string =>
      renderToStaticMarkup(createElement(SettingsRetreatSection, {
        busy: false, hasActiveWorld, wakeOnEvent: true, wakeOnSeasonCap: true, maxRetreatSeasonsDraft: "20", wakeStatus: null,
        granularWake: D, sectionStyle: {}, tx: (en: string) => en, onChangeWakeOnEvent: noop, onChangeWakeOnSeasonCap: noop,
        onChangeMaxSeasonsDraft: noop, onBlurMaxSeasons: noop, onApply: noop,
      }));
    for (const spec of focus.RETREAT_WAKE_PREF_SPECS) {
      const live = tag(render(true), `toggle-wake-pref-${spec.key}`);
      assert.match(live, new RegExp(`aria-checked="${D[spec.key]}"`), spec.key);
      assert.doesNotMatch(live, /disabled=""/);
      assert.match(tag(render(false), `toggle-wake-pref-${spec.key}`), /disabled=""/, spec.key);
    }
  });
});

describe("T-057 wake edits are kept only once applied", () => {
  it("writes the device copy from Apply and Confirm, never from a toggle", () => {
    const section = src("settings/SettingsRetreatSection.tsx");
    const modal = src("overlays/FocusComparisonModal.tsx");
    assert.equal(section.match(/saveGranularWakePrefs\(/g)?.length, 1);
    // FocusComparisonModal writes wake prefs only on Confirm (closed_door confirm + T-058 cultivate loop confirm), never on toggle.
    assert.equal(modal.match(/saveGranularWakePrefs\(/g)?.length, 2);
    const toggleBody = modal.slice(modal.indexOf("const toggleWakePref"), modal.indexOf("const stagePlan"));
    assert.doesNotMatch(toggleBody, /saveGranularWakePrefs\(/);
    assert.match(section, /saveGranularWakePrefs\(granularWake\);\s*onApply\(\);/);
    assert.match(modal, /=== "closed_door"\) \{\s*saveGranularWakePrefs\(wakePrefs\);/);
  });

  it("warns about seclusion from the heart-demon level that wakes the player", () => {
    const rules: unknown = JSON.parse(fs.readFileSync(path.join(WEB, "../../../assets/data/session_actions.json"), "utf8"));
    assert.match(JSON.stringify(rules), new RegExp(`"heart_demon_wake_threshold":${focus.HEART_DEMON_SECLUSION_THRESHOLD}[,}]`));
    assert.equal(option("closed_door", { player: player({ tamMa: 40 }) }).riskTier, "high");
    assert.equal(option("closed_door", { player: player({ tamMa: 39 }) }).riskTier, "low");
  });
});

describe("T-057 travel staging", () => {
  it("estimates distance, posture and Súc Địa the way the road tick spends them", () => {
    const from = [0, 0] as const;
    const raw = focus.estimateTravelSeasonsRaw({ from, to: [84, 0], realmIndex: 0, posture: "fastest" });
    assert.ok(raw !== null && Math.abs(raw - 2) < 1e-9);
    const safe = focus.estimateTravelSeasonsRaw({ from, to: [84, 0], realmIndex: 0, posture: "safest" });
    assert.ok(safe !== null && Math.abs(safe - 2.3) < 1e-9);
    assert.equal(focus.estimateTravelSeasonsRaw({ from, to: null, realmIndex: 0, posture: "fastest" }), null);
    assert.equal(focus.effectiveTravelSeasons(2.3, false), 3);
    assert.equal(focus.effectiveTravelSeasons(4, true), 2);
    assert.equal(focus.effectiveTravelSeasons(6, true), 4);
    assert.equal(focus.effectiveTravelSeasons(0, false), 1);
    assert.equal(focus.effectiveTravelSeasons(99, false), 12);
  });

  it("lowers ambush odds for the safest road and Ẩn Thân, and raises them with danger", () => {
    const at = (danger: number, posture: "fastest" | "safest", anThan: boolean): number => focus.travelHazardChance({ danger, realmIndex: 0, posture, anThan });
    assert.ok(at(4, "fastest", false) > at(1, "fastest", false));
    assert.ok(Math.abs(at(3, "safest", false) / at(3, "fastest", false) - 0.65) < 1e-9);
    assert.ok(Math.abs(at(3, "fastest", true) / at(3, "fastest", false) - 0.5) < 1e-9);
    assert.equal(option("travel", { targetDanger: 4 }).riskTier, "high");
    assert.match(option("travel", { targetDanger: 4 }).riskLabel, /~\d+%/);
  });

  it("offers only talismans the player can spend", () => {
    const stack = (template_id: string, qty: number, over = {}) => ({ kind: "talisman", template_id, qty, reserved: false, consigned: false, lost: false, is_phu_bao: false, ...over });
    assert.deepEqual(
      focus.countTravelTalismans([stack("suc_dia", 2), stack("than_hanh", 1), stack("an_than", 3, { reserved: true }), stack("an_khi", 1, { is_phu_bao: true }), stack("hoa_cau", 9)]),
      { sucDia: 3, anThan: 0 },
    );
    const html = renderToStaticMarkup(createElement(FocusTravelControls, {
      lang: "en", posture: "safest", sucDia: false, anThan: false, held: { sucDia: 3, anThan: 0 },
      onPosture: noop, onSucDia: noop, onAnThan: noop, onClear: noop,
    }));
    assert.doesNotMatch(tag(html, "toggle-talisman-suc_dia"), /disabled/);
    assert.match(tag(html, "toggle-talisman-an_than"), /disabled=""/);
    assert.match(tag(html, "btn-focus-route-safest"), /aria-pressed="true"/);
    assert.match(html, /btn-focus-clear-destination/);
  });

  it("neither counts nor prices pattern scrolls, locked stacks or empty stacks", () => {
    const stack = (template_id: string, qty: number, value_lt: number, over: { kind?: string; reserved?: boolean } = {}) =>
      ({ kind: "talisman", template_id, qty, value_lt, reserved: false, consigned: false, lost: false, is_phu_bao: false, ...over });
    const patSuc = stack("suc_dia", 2, 600, { kind: "talisman_pattern" });
    const patAn = stack("an_than", 1, 450, { kind: "talisman_pattern" });
    const resSuc = stack("suc_dia", 1, 999, { reserved: true });
    const realSuc = stack("suc_dia", 1, 215);
    const zeroAn = stack("an_than", 0, 42);
    assert.deepEqual(focus.countTravelTalismans([patSuc, patAn, zeroAn]), { sucDia: 0, anThan: 0 });
    assert.deepEqual(focus.countTravelTalismans([patSuc, resSuc, realSuc]), { sucDia: 1, anThan: 0 });
    assert.deepEqual(focus.travelTalismanValues([patSuc, patAn, resSuc, zeroAn]), { sucDia: 0, anThan: 0 });
    assert.deepEqual(focus.travelTalismanValues([patSuc, resSuc, realSuc]), { sucDia: 215, anThan: 0 });
    const modal = src("overlays/FocusComparisonModal.tsx");
    assert.match(modal, /travelTalismanValues\(talismanItems/);
    assert.doesNotMatch(modal, /template_id/);
  });

  it("refuses a journey to the place the player already stands at", () => {
    const at = (location_id: string | null) => ({ ...player(), location_id }) as CharacterView;
    const same = option("travel", { player: at("l12"), targetPlaceId: "l12" });
    assert.equal(same.enabled, false);
    assert.match(same.disabledReason ?? "", /Already at this location/);
    const elsewhere = option("travel", { player: at("l12"), targetPlaceId: "l99", targetPlaceName: "Hàn Đàm" });
    assert.equal(elsewhere.enabled, true);
    assert.equal(elsewhere.disabledReason, undefined);
    assert.equal(option("travel", { player: at(null), targetPlaceId: "l12" }).enabled, true);
    assert.match(option("travel", { player: at("l12"), targetPlaceId: null }).disabledReason ?? "", /No destination/);
  });

  it("points every focus card at an icon that exists", () => {
    for (const o of focus.buildFocusComparisonOptions({ lang: "en", player: null, targetPlaceId: null, targetPlaceName: null, travelSeasons: 1, retreatSeasons: 1, sucDia: false, anThan: false, hasAbode: false })) {
      assert.ok(fs.existsSync(path.join(WEB, "../../..", o.icon)), o.icon);
    }
  });

  it("drops the destination from the card and the plan once cleared", () => {
    assert.equal(option("travel").enabled, true);
    const cleared = option("travel", { targetPlaceId: null, targetPlaceName: null });
    assert.equal(cleared.enabled, false);
    assert.doesNotMatch(cleared.title, /Thanh Vân/);
    assert.deepEqual(focus.CLEARED_FOCUS_PLAN, { focusId: "cultivate", targetId: null, targetName: null, seasons: 1 });
  });

  it("sends Provinces travel to Season Focus and confirms only Explore in place", () => {
    const route = src("windows/provinces/route.tsx");
    assert.match(route, /openOverlay\("focus_comparison"/);
    assert.match(route, /setArmedExplore\(null\)/);
    assert.doesNotMatch(route, /verb: "travel"/);
  });

  it("names the first reason a province cannot be funded", () => {
    const ok = { inSect: true, ownsProvince: true, expelled: false, standingOk: true };
    assert.equal(provinceFundBlockReason(ok, "en"), null);
    assert.match(provinceFundBlockReason({ ...ok, inSect: false }, "en") ?? "", /Join a sect/);
    assert.match(provinceFundBlockReason({ ...ok, ownsProvince: false }, "en") ?? "", /does not control/);
    assert.match(provinceFundBlockReason({ ...ok, expelled: true }, "en") ?? "", /Expelled/);
    assert.match(provinceFundBlockReason({ ...ok, standingOk: false }, "en") ?? "", /standing/);
  });
});

function tie(over: Partial<ExtendedTieRowDto> = {}): ExtendedTieRowDto {
  return {
    tie_id: "t1", target_id: "n1", target_name: "Lý Thanh", target_realm_index: 1, target_age: 40, target_sect_id: null,
    category: "soft", label: "friend", affinity: 40, feud_score: 0, debt_strength: 0, debt_lt: 0, pinned: false, alive: true,
    is_disciple: false, colocated: true, has_conflicting_pin: false, place_id: "l12", place_name: "Thanh Vân", ...over,
  } as ExtendedTieRowDto;
}
const tieHtml = (over: Partial<ExtendedTieRowDto> = {}, isSelfSubject = true): string =>
  renderToStaticMarkup(createElement(TieCard, { tie: tie(over), playerId: "p1", isSelfSubject, lang: "en", busy: false, onVerb: noop, onCommand: noop, onVisit: noop }));

describe("T-064 relationship cards", () => {
  it("resolves what a tie is from the DTO", () => {
    const cases: ReadonlyArray<readonly [Partial<ExtendedTieRowDto>, string]> = [
      [{ is_disciple: true, category: "master", label: "su_do" }, "disciple"],
      [{ category: "master", label: "su_do" }, "master"],
      [{ category: "dao_lu", label: "dao_lu" }, "dao_lu"],
      [{ category: "ket_nghia", label: "ket_nghia" }, "sworn"],
      [{ category: "family", label: "parent" }, "kin"],
      [{ category: "enmity", label: "feud" }, "feud"],
      [{ category: "enmity", label: "enmity" }, "enmity"],
      [{ category: "soft", label: "debt" }, "debt"],
      [{ category: "soft", label: "friend" }, "friend"],
      [{ category: "soft", label: "zzz" }, "other"],
    ];
    for (const [over, kind] of cases) {
      assert.equal(resolveTieKind(tie(over)), kind, JSON.stringify(over));
      assert.match(tieHtml(over), new RegExp(`data-tie-kind="${kind}"`));
    }
  });

  it("marks the dead plainly and stops every verb aimed at them", () => {
    const dead = tieHtml({ alive: false, colocated: false });
    assert.match(dead, /data-alive="false"/);
    assert.match(dead, /data-testid="tie-deceased-t1"/);
    assert.match(dead, /grayscale/);
    for (const verb of ["talk", "gift", "spar"]) assert.match(tag(dead, `btn-tie-${verb}-n1`), /disabled=""/, verb);
    const living = tieHtml();
    assert.doesNotMatch(living, /tie-deceased-/);
    for (const verb of ["talk", "gift", "spar"]) assert.doesNotMatch(tag(living, `btn-tie-${verb}-n1`), /disabled=""/, verb);
  });

  it("never puts a tooltip on a disabled button", () => {
    for (const html of [tieHtml({ alive: false }), tieHtml({ colocated: false }), tieHtml({}, false)]) {
      for (const btn of html.match(/<button[^>]*disabled=""[^>]*>/g) ?? []) assert.doesNotMatch(btn, / title=/);
    }
  });

  it("asks before giving stones or sparring, Cancel first", () => {
    assert.match(tieConfirmPrompt("gift", "Lý Thanh", "en"), /Give Lý Thanh 10/);
    const html = renderToStaticMarkup(createElement(TieActionConfirm, { verb: "spar", targetId: "n1", targetName: "Lý Thanh", lang: "en", busy: false, onCancel: noop, onConfirm: noop }));
    assert.match(html, /role="alertdialog"/);
    assert.ok(html.indexOf("btn-tie-confirm-cancel-n1") < html.indexOf("btn-tie-confirm-ok-n1"));
  });

  it("offers no visit to a dead acquaintance", () => {
    const met = (alive: boolean): string => renderToStaticMarkup(createElement(MetCard, {
      met: { id: "m1", name: "Trần An", realm_index: 0, alive, location_id: "l3", place_name: "Hàn Đàm" } as MetAcquaintanceDto,
      sectName: null, pinned: false, dimmed: false, lang: "en", busy: false, onPin: noop, onVisit: noop,
    }));
    assert.match(met(true), /Visit/);
    assert.match(met(false), /data-alive="false"/);
    assert.doesNotMatch(met(false), /Visit/);
  });
});

describe("T-064 relationship prompts, visits and the dead", () => {
  const confirmHtml = (busy: boolean): string =>
    renderToStaticMarkup(createElement(TieActionConfirm, { verb: "gift", targetId: "n1", targetName: "Lý Thanh", lang: "en", busy, onCancel: noop, onConfirm: noop }));

  it("routes the prompt's Escape through the shared stack and locks it while a command runs", () => {
    const text = src("windows/relationships/TieActionConfirm.tsx");
    assert.match(text, /useModalEscLayer\(\(\) => \{\s*if \(!busy\) onCancel\(\);\s*\}, true\)/);
    assert.doesNotMatch(text, /onKeyDown|"Escape"/);
    for (const btn of ["cancel", "ok"]) {
      assert.match(tag(confirmHtml(true), `btn-tie-confirm-${btn}-n1`), /disabled=""/, btn);
      assert.doesNotMatch(tag(confirmHtml(false), `btn-tie-confirm-${btn}-n1`), /disabled=""/, btn);
    }
    const card = src("windows/relationships/TieCard.tsx");
    assert.match(card, /onCancel=\{cancelArmed\}/);
    assert.match(card, /ref=\{giftBtnRef\}/);
    assert.match(card, /ref=\{sparBtnRef\}/);
    assert.match(src("windows/provinces/route.tsx"), /useModalEscLayer\(.*setArmedExplore\(null\).*armedExplore !== null\)/);
  });

  it("offers Visit by where the player stands, not where the subject stands", () => {
    const visit = (over: Partial<ExtendedTieRowDto>, isSelfSubject: boolean, playerLocationId: string | null): boolean =>
      renderToStaticMarkup(createElement(TieCard, { tie: tie(over), playerId: "p1", playerLocationId, isSelfSubject, lang: "en", busy: false, onVerb: noop, onCommand: noop, onVisit: noop })).includes("btn-tie-visit-n1");
    assert.equal(visit({ colocated: false, place_id: "l12" }, false, "l12"), false);
    assert.equal(visit({ colocated: false, place_id: "l12" }, false, "l99"), true);
    assert.equal(visit({ colocated: true, place_id: "l88" }, false, "l99"), true);
    assert.equal(visit({ colocated: true, place_id: "l12" }, true, "l12"), false);
    assert.equal(visit({ colocated: true }, false, null), false);
    assert.equal(visit({ colocated: false }, true, null), true);
  });

  it("offers no visit to an acquaintance beside the player", () => {
    const met = (playerLocationId: string | null): string => renderToStaticMarkup(createElement(MetCard, {
      met: { id: "m1", name: "Trần An", realm_index: 0, alive: true, location_id: "l12", place_name: "Thanh Vân" } as MetAcquaintanceDto,
      sectName: null, pinned: false, dimmed: false, lang: "en", busy: false, playerLocationId, onPin: noop, onVisit: noop,
    }));
    assert.doesNotMatch(met("l12"), /btn-met-visit-m1/);
    assert.match(met("l99"), /btn-met-visit-m1/);
    assert.match(met(null), /btn-met-visit-m1/);
    const route = src("windows/relationships/route.tsx");
    assert.equal(route.match(/playerLocationId=\{playerLocationId\}/g)?.length, 2);
    assert.match(route, /placeId === playerLocationId\) return;/);
  });

  it("shows no live feud warnings on the dead", () => {
    const feud = (alive: boolean): string =>
      tieHtml({ alive, category: "enmity", label: "feud", feud_score: 70, in_player_region: true, alarm_protected: true, ambush_chance: 0.35 });
    assert.match(feud(true), /Vendetta Heat/);
    assert.match(feud(true), /Alarm Array/);
    assert.doesNotMatch(feud(false), /tie-giangho-badges-|Vendetta Heat|Alarm Array/);
  });
});

const node = (id: string, over: Partial<LineageNode> = {}): LineageNode => ({
  id, name: `Name ${id}`, roleLabel: "Kin", realmIndex: 0, alive: true, branch: "blood", generation: "self", ...over,
});
const FAMILY: readonly LineageNode[] = [
  node("me", { branch: "subject", isSubject: true, roleLabel: "Subject" }),
  node("dad", { generation: "parent", roleLabel: "Parent", alive: false, realmLabel: "Trúc Cơ" }),
  node("sp", { generation: "parent", branch: "su_mon", roleKey: "master", roleLabel: "Master" }),
  node("wife", { roleKey: "dao_lu", roleLabel: "dao_lu" }),
  node("bro", { roleKey: "ket_nghia", roleLabel: "ket_nghia" }),
  node("kid", { generation: "child", roleLabel: "Child" }),
  node("dt", { generation: "child", branch: "su_mon", roleKey: "disciple", roleLabel: "Disciple" }),
];
const EDGES = [
  { fromId: "dad", toId: "me", branch: "blood" }, { fromId: "sp", toId: "me", branch: "su_mon" }, { fromId: "me", toId: "wife", branch: "blood" },
  { fromId: "me", toId: "kid", branch: "blood" }, { fromId: "me", toId: "dt", branch: "su_mon" },
] as const;
const layoutOf = (nodes: readonly LineageNode[], filter: "all" | "blood" | "su_mon" = "all", expanded: readonly ("child")[] = []) =>
  model.computeLineageLayout({ nodes, edges: EDGES, filter, cardW: 150, expandedGens: new Set(expanded), locale: "en" });

describe("T-064 lineage tree", () => {
  it("tells master, disciple, spouse, sworn and kin apart", () => {
    assert.deepEqual(FAMILY.map(model.relationKindOf), ["subject", "kin", "master", "spouse", "sworn", "kin", "disciple"]);
    const shown = (f: "blood" | "su_mon"): string[] => FAMILY.filter((n) => model.matchesLineageFilter(n, f)).map((n) => n.id);
    assert.deepEqual(shown("blood"), ["me", "dad", "wife", "kid"]);
    assert.deepEqual(shown("su_mon"), ["me", "sp", "dt"]);
    assert.equal(model.relationLabelOf(FAMILY[3]!, "en"), "Dao Companion");
    assert.equal(model.relationLabelOf(FAMILY[4]!, "vi"), "Kết nghĩa");
  });

  it("keeps every card inside the stage without overlaps", () => {
    const crowd = [...FAMILY, ...Array.from({ length: 14 }, (_, i) => node(`c${i}`, { generation: "child" }))];
    for (const layout of [layoutOf(FAMILY), layoutOf(crowd), layoutOf(crowd, "all", ["child"])]) {
      const cards = [...layout.positions.values()];
      cards.forEach((a, i) => {
        assert.ok(a.x >= 0 && a.x + 150 <= layout.width && a.y >= 0 && a.y + model.CARD_H <= layout.height, a.node.id);
        for (const b of cards.slice(i + 1)) assert.ok(a.y !== b.y || Math.abs(a.x - b.x) >= 150, `${a.node.id}/${b.node.id}`);
      });
      for (const o of layout.overflowBadges) assert.ok(o.x + 150 <= layout.width);
    }
    assert.equal(layoutOf(crowd).overflowBadges[0]?.count, 8);
    assert.equal(layoutOf(crowd, "all", ["child"]).overflowBadges.length, 0);
  });

  it("never hides a single person behind a +1 slot of the same width", () => {
    const row = (n: number) => model.computeLineageLayout({
      nodes: Array.from({ length: n }, (_, i) => node(`c${i}`, { generation: "child" })), edges: [], filter: "all", cardW: 150, expandedGens: new Set(), locale: "en", rowCap: 4,
    });
    assert.equal(row(5).overflowBadges.length, 0);
    assert.equal(row(5).positions.size, 5);
    assert.equal(row(6).overflowBadges[0]?.count, 2);
    assert.equal(row(6).width, row(5).width);
  });

  it("bends connectors above the lower row's label and still fits four rows", () => {
    const a = { x: 0, y: 34, node: FAMILY[0]! };
    const b = { x: 400, y: 34 + model.ROW_STRIDE, node: FAMILY[1]! };
    const labelTop = b.y - model.ROW_BAND_LABEL_H;
    const points = [...model.lineageEdgePath(a, b, 150).matchAll(/(-?[\d.]+) (-?[\d.]+)/g)].map((m) => [Number(m[1]), Number(m[2])] as const);
    assert.deepEqual(points.at(-1), [b.x + 75, b.y]);
    for (const [x, y] of points) assert.ok(x === b.x + 75 || y <= labelTop, `${x},${y}`);
    assert.ok(points.filter(([, y]) => y > labelTop).length === 1);
    assert.ok(model.fitLineageView({ width: 400, height: 10 + 4 * model.ROW_STRIDE }, { width: 960, height: 330 }).zoom >= 0.7);
    const html = renderToStaticMarkup(createElement(LineageTreeCanvas, { nodes: FAMILY, edges: EDGES, locale: "en", onSelectPerson: noop }));
    assert.ok(html.indexOf("lineage-band-label-child") > html.indexOf("</svg>"));
  });

  it("re-arms clicks after a drag on a macrotask, and only for its own lost capture", () => {
    const text = src("widgets/LineageTreeCanvas.tsx");
    assert.match(text, /window\.setTimeout\(\(\) => \{ suppressClickRef\.current = false; \}, 0\)/);
    assert.doesNotMatch(text, /queueMicrotask/);
    assert.match(text, /onLostPointerCapture=\{\(ev\) => \{ if \(ev\.target === ev\.currentTarget\) endDrag/);
  });

  it("collapses rows to what a readable opening view can hold", () => {
    const crowd = [...FAMILY, ...Array.from({ length: 14 }, (_, i) => node(`c${i}`, { generation: "child" }))];
    for (const viewportW of [450, 700, 960, 1600]) {
      const rowCap = model.lineageRowCap(viewportW, 150);
      const layout = model.computeLineageLayout({ nodes: crowd, edges: EDGES, filter: "all", cardW: 150, expandedGens: new Set(), locale: "en", rowCap });
      assert.ok(model.fitLineageView(layout, { width: viewportW, height: 2000 }).zoom >= 0.7, `${viewportW}`);
      assert.ok(layout.positions.has("me"));
      const shown = [...layout.positions.values()].filter((p) => p.node.generation === "child").length;
      assert.equal(shown + (layout.overflowBadges.find((b) => b.gen === "child")?.count ?? 0), 16);
    }
    assert.equal(model.lineageRowCap(4000, 150), 8);
  });

  it("fits, zooms about the cursor and never loses the tree off screen", () => {
    const layout = { width: 1400, height: 540 };
    const vp = { width: 620, height: 320 };
    const fit = model.fitLineageView(layout, vp);
    assert.ok(fit.x >= 0 && fit.x + layout.width * fit.zoom <= vp.width + 1e-6);
    assert.ok(fit.y >= 0 && fit.y + layout.height * fit.zoom <= vp.height + 1e-6);
    assert.ok(model.fitLineageView({ width: 100, height: 50 }, vp).zoom <= 1);

    const v = { zoom: 0.8, x: -120, y: -40 };
    const z = model.zoomLineageViewAt(v, 1.2, 200, 90);
    assert.ok(Math.abs((200 - v.x) / v.zoom - (200 - z.x) / z.zoom) < 1e-9);
    assert.ok(Math.abs((90 - v.y) / v.zoom - (90 - z.y) / z.zoom) < 1e-9);
    assert.equal(model.zoomLineageViewAt(v, 99, 0, 0).zoom, model.MAX_ZOOM);
    assert.equal(model.zoomLineageViewAt(v, 0, 0, 0).zoom, model.MIN_ZOOM);

    for (const x of [-1e5, 1e5]) {
      const c = model.clampLineageView({ zoom: 1, x, y: x }, layout, vp);
      assert.ok(c.x <= 12 && c.x + layout.width >= vp.width - 12);
      const small = model.clampLineageView({ zoom: 1, x, y: x }, { width: 300, height: 100 }, vp);
      assert.ok(small.x >= 0 && small.x + 300 <= vp.width && small.y >= 0 && small.y + 100 <= vp.height);
    }
  });

  it("opens readable, centred on the subject when the whole tree would be tiny", () => {
    const vp = { width: 620, height: 320 };
    const pos = { x: 1800, y: 200, node: FAMILY[0]! };
    const view = model.initialLineageView(pos, 150, { width: 3000, height: 540 }, vp);
    assert.ok(view.zoom >= 0.7);
    assert.ok(Math.abs(view.x + (pos.x + 75) * view.zoom - vp.width / 2) < 1e-6);
    const off = { zoom: 1, x: 0, y: 0 };
    const shown = model.revealLineageCard(off, pos, 150, vp);
    assert.ok(shown.x + pos.x >= 0 && shown.x + pos.x + 150 <= vp.width);
    assert.equal(model.revealLineageCard(shown, pos, 150, vp), shown);
  });

  it("renders relation badges, a deceased tablet and an empty notice", () => {
    const html = renderToStaticMarkup(createElement(LineageTreeCanvas, { nodes: FAMILY, edges: EDGES, locale: "en", onSelectPerson: noop }));
    for (const [id, kind, pip] of [["sp", "master", "tie_master"], ["dt", "disciple", "tie_disciple"], ["wife", "spouse", "tie_dao_lu"], ["bro", "sworn", "tie_ket_nghia"], ["dad", "kin", "tie_kin"]] as const) {
      assert.match(tag(html, `lineage-node-${id}`), new RegExp(`data-relation="${kind}"`));
      assert.match(html, new RegExp(`src="/assets/icons/ui/${pip}\\.png"[^>]*data-testid="lineage-pip-${id}"`));
      assert.ok(fs.existsSync(path.join(WEB, "../../../assets/icons/ui", `${pip}.png`)), pip);
    }
    assert.match(tag(html, "lineage-node-dad"), /data-alive="false"/);
    assert.match(html, /data-testid="lineage-deceased-dad"/);
    assert.match(html, /Deceased · Trúc Cơ/);
    assert.equal(html.match(/data-testid="lineage-deceased-/g)?.length, 1);
    assert.match(renderToStaticMarkup(createElement(LineageTreeCanvas, { nodes: [FAMILY[0]!], locale: "en", onSelectPerson: noop })), /lineage-empty-notice/);
  });
});

describe("T-057/T-064 file hygiene", () => {
  const FILES = [
    "overlays/FocusComparisonModal.tsx", "overlays/focus_comparison_helpers.ts", "overlays/focus_comparison_controls.tsx",
    "settings/SettingsRetreatSection.tsx", "widgets/LineageTreeCanvas.tsx", "widgets/LineageTreeCanvasModel.ts",
    "windows/provinces/route.tsx", "windows/provinces/ProvincePlacesTab.tsx", "windows/provinces/province_route_helpers.ts",
    "windows/relationships/route.tsx", "windows/relationships/TieCard.tsx", "windows/relationships/MetCard.tsx",
    "windows/relationships/TieActionConfirm.tsx", "windows/relationships/TieGiangHoRow.tsx", "windows/relationships/tie_logic.ts",
  ];
  it("stays within 600 lines, pure LF, token colours and typed", () => {
    for (const file of FILES) {
      const text = src(file);
      assert.ok(text.split("\n").length <= 600, `${file} length`);
      assert.ok(!text.includes("\r"), `${file} CR`);
      assert.doesNotMatch(text, /#[0-9a-fA-F]{3,8}\b(?=["';, )])|\brgba?\(|\bhsla?\(/, `${file} colours`);
      assert.doesNotMatch(text, /\bas any\b/, `${file} any`);
    }
  });
});
