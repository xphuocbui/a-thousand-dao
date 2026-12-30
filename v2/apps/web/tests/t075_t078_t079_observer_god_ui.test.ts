/**
 * Wave 4B CL-04 (`T-075` / `T-078` / `T-079`): God Mode guard & chrome, Turn-1 Opening Flashpoints, and the
 * Observer top bar, docking, watchlist cap, Journal stamps and Spotlights.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement, useRef } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { Command, ObserverDashboardView, ObserverRippleLogEntryDto, OpeningFlashpointDto, WireReply } from "@ttd/bridge-types";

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

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
const guard = await import("../src/ui/overlays/god_mode_guard.js");
const { GOD_TABS } = await import("../src/ui/overlays/god_mode_catalog.js");
const { MEMORY_SLOT_STORE } = await import("../src/ui/overlays/game_menu_storage.js");
const dock = await import("../src/ui/hud/observer_dock_store.js");
const hooks = await import("../src/ui/hud/observer_dock_hooks.js");
const { lowestObstacleBottom } = hooks;
const { decideToolbarCompact, useTopbarObserverSlot } = await import("../src/ui/hud/observer_topbar_slot.js");
const { ObserverRunUntilMenu } = await import("../src/ui/hud/observer_clock_menu.js");
const ripples = await import("../src/ui/overlays/god_mode_ripples_tab.js");
const { GodModeRulesPanel } = await import("../src/ui/overlays/god_mode_rules_panel.js");
const godStore = await import("../src/ui/overlays/god_mode_state_store.js");
const { makeViewCacheKey } = await import("../src/client/use_view_revisions.js");
const { windowRevisionKey } = await import("../src/ui/components/window_channels.js");
const { viewRevisionDeps } = await import("../src/client/use_view_revisions.js");
const { getActiveRawLocale } = await import("../src/ui/components/window_locale.js");
const cache = await import("../src/ui/components/window_cache.js");
const live = await import("../src/ui/hud/observer_live_data.js");
const flash = await import("../src/ui/hud/observer_flashpoints_section.js");
const stars = await import("../src/ui/hud/observer_star_semantics.js");
const { collectJournalUnlocks, formatUnlockStamp, JOURNAL_MILESTONES } = await import("../src/ui/overlays/observer_journal_data.js");
const { JournalMilestoneCard } = await import("../src/ui/overlays/observer_journal_cards.js");
const { ObserverWatchlistPopover } = await import("../src/ui/hud/ObserverWatchlistPopover.js");

const LANGS = ["en", "vi", "zh_CN"] as const;
const noop = (): void => undefined;
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

function dashboard(over: Partial<ObserverDashboardView> = {}): ObserverDashboardView {
  return {
    observer_mode: true, year: 200, season: 0, storyteller_preset: "classic", living_count: 5112, watched: [],
    pinned_replays: [], recent_headlines: [], sandbox_enabled: false, milestones: [], arcs: [], memorials: [],
    total_events_count: 0, active_war_count: 0, active_drama_count: 0, active_market_count: 0, ...over,
  };
}

function flashpoint(over: Partial<OpeningFlashpointDto> = {}): OpeningFlashpointDto {
  return {
    id: "fp_border_s1_s2", kind: "border_dispute", title: "Border dispute", summary: "Two sects mass at the pass.",
    primary_kind: "sect", primary_id: "s1", secondary_id: "s2", place_id: "l5", place_name: "Cloud Pass", sect_id: "s1",
    person_ids: ["p12", "p40"], sect_ids: ["s1", "s2"], year: 200, season: 0, ...over,
  };
}

describe("T-075 — God Mode guard, branch saves and chrome", () => {
  it("names branch saves branch_y{yr}_s{sn}_{seq}, always past the highest used sequence", () => {
    assert.equal(guard.nextBranchSlotId(204, 0, []), "branch_y204_s1_1");
    assert.equal(guard.nextBranchSlotId(204, 0, ["branch_y204_s1_1", "branch_y204_s1_7"]), "branch_y204_s1_8");
    assert.equal(guard.nextBranchSlotId(204, 3, ["branch_y204_s1_7", "branch_y203_s4_9", "branch_204_3", "autosave"]), "branch_y204_s4_1");
  });

  it("never reuses a slot id across repeated saves in one season", async () => {
    MEMORY_SLOT_STORE.clear();
    const slots: string[] = [];
    const post = async (cmd: Command): Promise<WireReply> => {
      if (cmd.kind === "save_to_slot") slots.push(cmd.slot_id);
      return { kind: "error", error: { code: "rejected", message: "host said no" } } as WireReply;
    };
    const opts = { lang: "en", year: 200, season: 1, seed: "1", post } as const;
    const failed = await guard.saveDivineBranch({ ...opts, hostSlotIds: [] });
    assert.equal(failed.ok, false);
    assert.equal(failed.message, "host said no");
    await guard.saveDivineBranch({ ...opts, hostSlotIds: ["branch_y200_s2_1"] });
    assert.deepEqual(slots, ["branch_y200_s2_1", "branch_y200_s2_2"]);
  });

  it("asks before Sandbox, with Cancel first and focused, in all three languages", () => {
    const titles = new Set<string>();
    for (const lang of LANGS) {
      const html = renderToStaticMarkup(createElement(guard.GodModeSandboxConfirm, { lang, busyCmd: false, onCancel: noop, onConfirm: noop }));
      assert.ok(html.includes('role="alertdialog"'));
      assert.ok(html.indexOf("btn-god-sandbox-cancel") < html.indexOf("btn-god-sandbox-confirm"));
      const cancelTag = html.slice(html.lastIndexOf("<button", html.indexOf("btn-god-sandbox-cancel")), html.indexOf("btn-god-sandbox-cancel"));
      assert.match(cancelTag, /autofocus/i);
      titles.add(/aria-label="([^"]+)"/.exec(html)?.[1] ?? "");
    }
    assert.equal(titles.size, 3);
    const drawer = readSrc("ui/overlays/GodModeDrawer.tsx");
    const toggle = drawer.slice(drawer.indexOf('data-testid="btn-god-sandbox-toggle"') - 700, drawer.indexOf('data-testid="btn-god-sandbox-toggle"') + 500);
    assert.equal(toggle.includes("enable_sandbox"), false, "the toggle itself must not send the command");
  });

  it("gives Incarnate and Ripples their own banner and shows the spinner only while busy", () => {
    const tabs = [...GOD_TABS.map((t) => t.id), "incarnate", "ripples"] as const;
    const banners = tabs.map((t) => guard.resolveGodTabBanner(t).banner);
    for (const url of banners) assert.ok(fs.existsSync(path.resolve(HERE, "../../../..", url.slice(1))), `${url} is missing`);
    assert.equal(banners.filter((b) => b === guard.resolveGodTabBanner("incarnate").banner).length, 1);
    assert.equal(banners.filter((b) => b === guard.resolveGodTabBanner("ripples").banner).length, 1);
    const render = (busyCmd: boolean): string => renderToStaticMarkup(
      createElement(guard.GodModeTabBanner, { lang: "en", activeTab: "ripples", data: null, rippleCount: 3, busyCmd }),
    );
    assert.ok(render(false).includes("god-banner-ripples") && render(false).includes("3 recorded"));
    assert.equal(render(false).includes("god-busy-spinner"), false);
    assert.ok(render(true).includes("god-busy-spinner"));
  });

  it("runs one job for a same-tick double click and reopens after it settles or throws", async () => {
    installFakeDom();
    let started = 0;
    let finish: () => void = noop;
    function Probe() {
      const { busyCmd, runLocked } = guard.useGodActionLock();
      const go = (): void => { void runLocked(() => { started += 1; return new Promise<void>((_r, reject) => { finish = () => reject(new Error("x")); }); }).catch(noop); };
      return createElement("button", { "data-testid": "go", onClick: go }, busyCmd ? "busy" : "idle");
    }
    const tree = await mountTree(createElement(Probe));
    await until(() => tree.text() === "idle", "probe mount");
    tree.click("go");
    tree.click("go");
    await until(() => tree.text() === "busy", "busy state");
    assert.equal(started, 1);
    finish();
    await until(() => tree.text() === "idle", "lock release");
    tree.click("go");
    assert.equal(started, 2);
    finish();
    await settle(10);
    tree.unmount();
  });
});

describe("T-078 — Opening Flashpoints", () => {
  beforeEach(() => live.resetOpeningFlashpointsForTest());

  it("shows them on the first season after load, at most four, until time passes or the player hides them", () => {
    const five = Array.from({ length: 5 }, (_, i) => flashpoint({ id: `fp_${i}` }));
    assert.equal(live.readOpeningFlashpoints(null).length, 0);
    assert.equal(live.readOpeningFlashpoints(dashboard({ opening_flashpoints: five })).length, 4);
    assert.equal(live.readOpeningFlashpoints(dashboard({ opening_flashpoints: five, season: 1 })).length, 0);
    live.resetOpeningFlashpointsForTest();
    assert.equal(live.readOpeningFlashpoints(dashboard({ opening_flashpoints: five })).length, 4);
    live.dismissOpeningFlashpoints();
    assert.equal(live.readOpeningFlashpoints(dashboard({ opening_flashpoints: five })).length, 0);
  });

  it("restarts the window on a new world load only", () => {
    const first = live.advanceOpeningWindow(null, 1, 800);
    assert.equal(live.advanceOpeningWindow(first, 1, 801), first);
    assert.deepEqual(live.advanceOpeningWindow({ ...first, dismissed: true }, 2, 801), { epoch: 2, absSeason: 801, dismissed: false });
  });

  it("watches both sides of a dispute and follows a living lead", () => {
    const border = flashpoint();
    assert.deepEqual(flash.flashpointWatchTargets(border).map((t) => `${t.watchKind}:${t.targetId}`), ["sect:s1", "sect:s2"]);
    assert.equal(flash.isFlashpointWatched(border, new Set(["s1"])), false);
    assert.equal(flash.isFlashpointWatched(border, new Set(["s1", "s2"])), true);
    assert.equal(flash.flashpointLeadPid(border), "p12");
    const relic = flashpoint({ primary_kind: "person", primary_id: "p9", secondary_id: "it_blade" });
    assert.deepEqual(flash.flashpointWatchTargets(relic).map((t) => t.targetId), ["p9"]);
    assert.equal(flash.flashpointLeadPid(relic), "p9");
    assert.equal(flash.flashpointLeadPid(flashpoint({ person_ids: [] })), null);
  });

  it("renders working Jump / Watch / Follow buttons that report the clicked flashpoint", async () => {
    installFakeDom();
    const calls: string[] = [];
    const base = {
      flashpoints: [flashpoint(), flashpoint({ id: "fp_b", person_ids: [] })], lang: "en" as const, busyId: null,
      watchedIds: new Set(["s1", "s2"]), followedPid: "p12",
      onJump: (fp: OpeningFlashpointDto) => { calls.push(`jump ${fp.id}`); },
      onWatch: (fp: OpeningFlashpointDto) => { calls.push(`watch ${fp.id}`); },
      onFollow: (fp: OpeningFlashpointDto) => { calls.push(`follow ${fp.id}`); },
      onDismiss: () => { calls.push("hide"); },
    };
    const tree = await mountTree(createElement(flash.OpeningFlashpointsSection, base));
    await until(() => tree.find("observer-opening-flashpoints") !== null, "flashpoints");
    for (const action of ["jump", "watch", "follow"]) tree.click(`btn-flashpoint-${action}-fp_border_s1_s2`);
    tree.click("btn-flashpoints-dismiss");
    assert.deepEqual(calls, ["jump fp_border_s1_s2", "watch fp_border_s1_s2", "follow fp_border_s1_s2", "hide"]);
    assert.ok(tree.text().includes("Watching") && tree.text().includes("Following"));
    tree.unmount();
    const html = renderToStaticMarkup(createElement(flash.OpeningFlashpointsSection, base));
    const followB = html.slice(html.lastIndexOf("<button", html.indexOf("btn-flashpoint-follow-fp_b\"")), html.indexOf("btn-flashpoint-follow-fp_b\""));
    assert.ok(followB.includes("disabled"), "no lead cultivator: nothing to follow");
  });

  it("routes Follow through the shell's single camera-follow owner", () => {
    const followed: string[] = [];
    assert.equal(dock.requestObserverFollow("p1"), false);
    const release = dock.registerObserverFollow("p7", (pid) => { followed.push(pid); });
    assert.equal(dock.getObserverDockSnapshot().followedPid, "p7");
    assert.equal(dock.requestObserverFollow(" p12 "), true);
    assert.equal(dock.requestObserverFollow("  "), false);
    release();
    assert.deepEqual(followed, ["p12"]);
    assert.equal(dock.requestObserverFollow("p1"), false);
  });
});

describe("T-079 — top bar, docking, watchlist, journal and spotlights", () => {
  it("docks the God drawer left in a fight and clear of the pulse dock on the map", () => {
    const base = { viewportWidth: 1920, observerMode: true, fightOpen: false, pulseLeftPx: 1334 };
    const map = dock.computeGodDrawerDock(base);
    assert.equal(map.side, "right");
    assert.ok(typeof map.offset === "number" && 1920 - map.offset <= base.pulseLeftPx - dock.GOD_DRAWER_GAP_PX);
    assert.equal(dock.computeGodDrawerDock({ ...base, fightOpen: true }).side, "left");
    const narrow = dock.computeGodDrawerDock({ ...base, viewportWidth: 700, pulseLeftPx: 100 });
    assert.ok(typeof narrow.offset === "number" && 700 - narrow.offset - dock.GOD_DRAWER_WIDTH_PX >= 0);
  });

  it("lifts the God drawer above the map toolbar only where they cross", () => {
    const bar = { left: 373, right: 1310, top: 1004, width: 937 };
    assert.equal(dock.computeGodDrawerLift({ left: 986, right: 1326 }, bar, 1080), 84);
    assert.equal(dock.computeGodDrawerLift({ left: 1320, right: 1660 }, bar, 1080), null);
    assert.equal(dock.computeGodDrawerLift({ left: 986, right: 1326 }, { ...bar, width: 0 }, 1080), null);
  });

  it("measures only the bars that cross the pulse dock", () => {
    const col = { left: 1000, right: 1340 };
    assert.equal(lowestObstacleBottom(col, []), 0);
    assert.equal(lowestObstacleBottom(col, [{ left: 0, right: 1920, bottom: 70 }, { left: 300, right: 900, bottom: 130 }]), 70);
  });

  it("drops the docked clock to icons only when it does not fit, then settles", () => {
    assert.equal(decideToolbarCompact(false, null, "a", 500), null);
    assert.equal(decideToolbarCompact(false, { key: "a", fullWidth: 620 }, "a", 500), true);
    assert.equal(decideToolbarCompact(true, { key: "a", fullWidth: 620 }, "a", 500), null);
    assert.equal(decideToolbarCompact(true, { key: "a", fullWidth: 620 }, "a", 700), false);
    assert.equal(decideToolbarCompact(true, { key: "a", fullWidth: 620 }, "b", 500), false, "new content is measured again");
  });

  it("counts watched dramas against the server cap instead of every active drama", () => {
    const arcs = Array.from({ length: 70 }, (_, i) => ({ id: `arc_${i}`, name: `Arc ${i}`, subtitle: "", starLevel: 1 as const, watchedArc: i < 3 }));
    assert.deepEqual(live.resolveWatchedDramaUsage(arcs, dashboard({ watched_drama_count: 3, watched_drama_cap: 24 })), { count: 3, cap: 24 });
    assert.deepEqual(live.resolveWatchedDramaUsage(arcs, null), { count: 3, cap: 16 });
    const html = renderToStaticMarkup(createElement(ObserverWatchlistPopover, {
      open: true, npcs: [], sects: [], arcs, memorials: [], autoPausePreset: "story", spoilerSafeDuels: true, locale: "en",
      onChangePreset: noop, onToggleSpoilerSafe: noop, onClose: noop,
    }));
    assert.ok(html.includes("(3/16)"));
    assert.equal(html.includes("70/16"), false);
  });

  it("uses one meaning for stars: two pause, one only notifies", () => {
    for (const lang of LANGS) assert.notEqual(stars.watchStarMeta(1, lang).label, stars.watchStarMeta(2, lang).label);
    assert.ok(stars.watchStarMeta(2, "en").tip.includes("pauses the clock"));
    assert.ok(stars.watchStarMeta(1, "en").tip.includes("never pauses"));
    for (const rel of ["ui/hud/ObserverWatchlistPopover.tsx", "ui/hud/observer_watchlist_tabs.tsx"]) {
      assert.ok(readSrc(rel).includes("WatchStarButton"), rel);
    }
  });

  it("stamps milestones with their own year and season, and says nothing false for old saves", () => {
    const unlocks = collectJournalUnlocks({
      milestones: ["a", "b", "c"],
      milestone_entries: [{ id: "a", unlocked_year: 203, unlocked_season: 2 }, { id: "b", unlocked_year: null }],
    });
    assert.deepEqual([...unlocks], [["a", { year: 203, season: 2 }], ["b", null], ["c", null]]);
    assert.equal(formatUnlockStamp(unlocks.get("a") ?? null, "en"), "Year 203, Autumn");
    assert.equal(formatUnlockStamp({ year: 203, season: null }, "vi"), "Năm 203");
    assert.equal(formatUnlockStamp(null, "en"), null);
    const legacy = renderToStaticMarkup(createElement(JournalMilestoneCard, { lang: "en", ms: JOURNAL_MILESTONES[0]!, unlocked: true, stamp: null }));
    assert.equal(/Year \d/.test(legacy), false);
  });

  it("offers Quick Controls as an open tab, not a collapsed section", () => {
    const src = readSrc("ui/overlays/ObserverJournalOverlay.tsx");
    assert.ok(src.includes("journal-tab-quick-controls") && src.includes('role="tabpanel"'));
    assert.equal(src.includes("<details"), false);
  });

  it("shows realm, age, sect and goal in Spotlights instead of a bare 'alive'", () => {
    const entry = { pid: "p1", name: "Han Li", realmLabel: "alive", goalLine: "alive", alive: true };
    const watched = { target_id: "p1", target_kind: "person", label: "Han Li", detail: "Foundation · alive" };
    for (const lang of LANGS) {
      const [out] = live.mergeSpotlightEntries([entry], dashboard({ watched: [{ ...watched, realm_index: 1, age: 61.4, sect_name: "Yellow Maple", goal_line: "Seek a pill", alive: true }] }), lang);
      assert.ok(out!.realmLabel.includes("61") && out!.goalLine === "Yellow Maple · Seek a pill");
      assert.equal(/\balive\b/.test(`${out!.realmLabel} ${out!.goalLine}`), false);
    }
    const [bare] = live.mergeSpotlightEntries([entry], dashboard({ watched: [{ ...watched, realm_index: 1, alive: true }] }), "en");
    assert.equal(bare!.goalLine, "Wandering");
    assert.deepEqual(live.mergeSpotlightEntries([entry], null, "en"), [entry]);
  });

  it("labels memorials Ascended or Fallen in the player's language", () => {
    const row = { id: "p1", name: "Han Li", starLevel: 1 as const };
    const memo = { id: "p1", name: "Han Li", star_level: 1 };
    const [up] = live.mergeMemorialEntries([{ ...row, subtitle: "" }], dashboard({ memorials: [{ ...memo, subtitle: "Ascended", death_year: 205 }] }));
    const [down] = live.mergeMemorialEntries([{ ...row, subtitle: "Fallen" }], dashboard({ memorials: [{ ...memo, subtitle: "Fallen", death_year: 205 }] }));
    assert.deepEqual(LANGS.map((l) => live.formatMemorialFate(up!, l)), ["Ascended · Y205", "Phi Thăng · N205", "飞升 · 第205年"]);
    assert.deepEqual(LANGS.map((l) => live.formatMemorialFate(down!, l)), ["Fallen · Y205", "Vẫn lạc · N205", "陨落 · 第205年"]);
    assert.equal(live.formatMemorialCause(down!, "en"), "", "the badge already says it");
    assert.equal(/_/.test(live.formatMemorialCause({ subtitle: "Fallen", deathCause: "old_age" }, "vi")), false);
  });

  it("keeps the calendar visible in Observer mode and docks the clock in the top bar by default", () => {
    assert.ok(readSrc("ui/hud/ObserverClockBar.tsx").includes("portalIntoTopbar = true"));
    assert.equal(/!observerMode\s*&&[^;]{0,80}cartouche/i.test(readSrc("ui/hud/TopHudBar.tsx")), false);
  });
});

/* ---------- Fix pass RC-W4BCL04-01..07 ---------- */

type Intervention = Parameters<typeof godStore.recordGodIntervention>[0];

const renderWatchlist = (): string => renderToStaticMarkup(createElement(ObserverWatchlistPopover, {
  open: true, npcs: [], sects: [], arcs: [], memorials: [], autoPausePreset: "story", spoilerSafeDuels: true, locale: "en",
  onChangePreset: noop, onToggleSpoilerSafe: noop, onClose: noop,
}));

/** What `logGodActionResult` stores for a decree enacted in Y1202 Spring. */
function own(op: string, targetId?: string, summary = `ok ${op}`): Intervention {
  return {
    year: 1202, season: 0, op, category: "world", opLabel: op, summary, icon: "/assets/icons/ui/medallion_divine_decree.png",
    ...(targetId !== undefined ? { targetId } : {}),
    ...(targetId?.startsWith("l") ? { placeId: targetId } : {}),
    ...(targetId?.startsWith("s") ? { sectId: targetId } : {}),
  };
}

let eventSeq = 0;
/** A live host record: `log_divine_event()` never fills `place_id` or `sect_id`. */
function hostEvent(op: string, summary: string, targetId?: string): ObserverRippleLogEntryDto {
  eventSeq += 1;
  return { id: `e${eventSeq}`, year: 1202, season: 0, op, summary, ...(targetId !== undefined ? { target_id: targetId } : {}) } as ObserverRippleLogEntryDto;
}

/** Puts a dashboard with this ripple log where every `observer_dashboard` read finds it. */
function primeDashboard(rippleLog: readonly ObserverRippleLogEntryDto[]): void {
  const view = { kind: "observer_dashboard" } as const;
  const key = makeViewCacheKey(windowRevisionKey(viewRevisionDeps(view.kind)), getActiveRawLocale(), JSON.stringify(view));
  cache.setBoundedWindowView(key, { ...view, ...dashboard({ year: 1202, ripple_log: [...rippleLog] }) });
}

/** Renders the real Ripples tab over a session log and a host log, both newest first. */
function renderRipples(session: readonly Intervention[], host: readonly ObserverRippleLogEntryDto[]): { readonly html: string; readonly decrees: number } {
  godStore.resetGodSessionStore();
  for (const entry of [...session].reverse()) godStore.recordGodIntervention(entry);
  primeDashboard(host);
  try {
    const html = renderToStaticMarkup(createElement(ripples.GodModeRipplesTab, { lang: "en", data: null }));
    return { html, decrees: Number(/Decrees: (\d+)/.exec(html)?.[1]) };
  } finally {
    cache.clearAllWindowRuntimeCaches();
    godStore.resetGodSessionStore();
  }
}

/** WCAG 2.1 contrast of two `#rrggbb` colours. */
function contrast(a: string, b: string): number {
  const lum = (hex: string): number => {
    const [r, g, bl] = [1, 3, 5].map((i) => {
      const c = Number.parseInt(hex.slice(i, i + 2), 16) / 255;
      return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r! + 0.7152 * g! + 0.0722 * bl!;
  };
  const [hi, lo] = [lum(a), lum(b)].sort((x, y) => y - x);
  return (hi! + 0.05) / (lo! + 0.05);
}

/** Replaces `document.querySelector` for one test; the fake DOM only knows the locale lookup. */
function stubQuery(answer: (selector: string) => unknown): () => void {
  Object.defineProperty(document, "querySelector", { value: answer, configurable: true, writable: true });
  return () => { Reflect.deleteProperty(document, "querySelector"); };
}

describe("RC-W4BCL04-01 — the watchlist ends above Spotlights and the map toolbar", () => {
  const popover = { left: 12, right: 505, top: 84 };
  const box = (left: number, right: number, top: number, height = 60) => ({ left, right, top, width: right - left, height });
  const bar = box(360, 920, 614);

  it("stops 8px above the nearest visible obstacle that crosses it", () => {
    assert.equal(hooks.computePopoverMaxHeightPx(popover, [box(12, 330, 506), bar], 720), 414);
    assert.equal(hooks.computePopoverMaxHeightPx(popover, [box(12, 330, 444), bar], 720), 352);
    assert.equal(hooks.computePopoverMaxHeightPx(popover, [box(900, 1200, 200)], 720), 624, "beside it");
    assert.equal(hooks.computePopoverMaxHeightPx(popover, [box(12, 330, 16)], 720), 624, "above it");
    assert.equal(hooks.computePopoverMaxHeightPx(popover, [{ ...bar, height: 0 }], 720), 624, "hidden");
    assert.equal(hooks.computePopoverMaxHeightPx(popover, [box(12, 330, 120)], 720), 180, "never collapses");
  });

  it("follows an obstacle that grows while the list is open", async () => {
    installFakeDom();
    let stripTop = 506;
    let notify: () => void = noop;
    let watched = 0;
    class SpyObserver { constructor(cb: () => void) { notify = cb; } observe(): void { watched += 1; } unobserve(): void {} disconnect(): void {} }
    Object.defineProperty(globalThis, "ResizeObserver", { value: SpyObserver, configurable: true, writable: true });
    Object.defineProperty(globalThis, "innerHeight", { value: 720, configurable: true, writable: true });
    const restore = stubQuery((sel) =>
      sel.includes("observer-spotlight-strip") ? { getBoundingClientRect: () => box(-10, 330, stripTop) }
        : sel.includes("map-bottom-bar") ? { getBoundingClientRect: () => box(-10, 920, 614) } : null);
    function Probe() {
      const ref = useRef<HTMLDivElement | null>(null);
      const px = hooks.useWatchlistMaxHeight(true, ref);
      return createElement("div", { ref, "data-testid": "probe" }, String(px));
    }
    const tree = await mountTree(createElement(Probe));
    try {
      await until(() => tree.text() === "498", "first measurement");
      assert.ok(watched >= 2, "both obstacles are observed");
      stripTop = 444;
      notify();
      await until(() => tree.text() === "436", "shrinks with the taller strip");
    } finally {
      tree.unmount();
      await settle(10);
      restore();
      installFakeDom();
    }
  });

  it("lets the list body shrink and clips the frame", () => {
    const html = renderWatchlist();
    const frame = /<section[^>]*observer-watchlist-popover[^>]*>/.exec(html)?.[0] ?? "";
    assert.ok(frame.includes("overflow:hidden"), frame);
    assert.equal(frame.includes("calc(100vh - 110px)"), false);
    assert.equal(html.includes("min-height:160px"), false);
    assert.match(html, /class="ttd-v1-inset[^>]*min-height:0/);
  });
});

describe("RC-W4BCL04-02 — drama place links are readable on parchment", () => {
  it("puts the list body in the parchment scope, whose link colour passes WCAG AA", () => {
    assert.match(renderWatchlist(), /class="ttd-v1-inset ttd-parchment-window"/);
    const css = readSrc("theme/rosewood.css");
    const token = (name: string): string => new RegExp(`${name}:\\s*(#[0-9a-f]{6})`, "i").exec(css)?.[1] ?? "";
    assert.match(css, /\.ttd-parchment-window \.ttd-tooltip-link \{\s*color: var\(--ttd-ink-link\);/);
    const base = token("--ttd-parchment-base");
    assert.ok(contrast(token("--ttd-ink-link"), base) >= 4.5);
    assert.ok(contrast(token("--ttd-ink-dark"), base) >= 4.5, "hover");
    assert.ok(contrast(token("--ttd-amber-wood"), base) < 4.5, "the dark-wood link colour is the one that failed");
  });
});

describe("RC-W4BCL04-03 — the docked clock gives its row back to every window", () => {
  it("flags <html> only while the clock is docked", async () => {
    installFakeDom();
    const restore = stubQuery((sel) => (sel === "#ttd-topbar-observer-slot" ? document.createElement("div") : null));
    const slot = document.querySelector("#ttd-topbar-observer-slot");
    restore();
    const restoreStable = stubQuery((sel) => (sel === "#ttd-topbar-observer-slot" ? slot : null));
    const flag = (): string | undefined => document.documentElement.dataset["observerClockDocked"];
    function Probe({ on }: { readonly on: boolean }) { return createElement("i", null, useTopbarObserverSlot(on) === null ? "free" : "docked"); }
    const tree = await mountTree(createElement(Probe, { on: true }));
    try {
      await until(() => tree.text() === "docked", "docked");
      assert.equal(flag(), "true");
      tree.render(createElement(Probe, { on: false }));
      await until(() => tree.text() === "free", "undocked");
      assert.equal(flag(), undefined);
      tree.render(createElement(Probe, { on: true }));
      await until(() => flag() === "true", "docked again");
    } finally {
      tree.unmount();
      await settle(10);
      restoreStable();
    }
    assert.equal(flag(), undefined, "unmount");
  });

  it("overrides the Observer offset on elements that redeclare it, and keeps the undocked one", () => {
    const rule = /([^{}]*data-observer-clock-docked[^{}]*)\{([^}]*)\}/.exec(readSrc("ui/hud/hud_chrome.css"));
    assert.ok(rule !== null, "no docked rule");
    assert.ok(rule[1]!.includes(':root[data-observer-clock-docked="true"] [data-observer-mode="true"]'));
    assert.ok(rule[1]!.includes(':root[data-observer-mode="true"][data-observer-clock-docked="true"]'));
    assert.match(rule[2]!, /--ttd-window-top: 84px;/);
    assert.match(readSrc("theme/rosewood.css"), /:root\[data-observer-mode="true"\],\s*\[data-observer-mode="true"\] \{\s*--ttd-window-top: 122px;/);
  });
});

describe("RC-W4BCL04-04 — Ripples lists every decree exactly once", () => {
  const cases: readonly (readonly [string, Intervention, ObserverRippleLogEntryDto])[] = [
    ["shift_land_qi", own("shift_land_qi", "l1"), hostEvent("divine_shift_land_qi", "Divine decree shifted Qi multiplier at l1 to 1.50x.")],
    ["edit_sect_politics (relation)", own("edit_sect_politics", "s1"), hostEvent("divine_edit_sect_politics", "Divine decree set relation s1 <-> s2 = war.")],
    ["edit_sect_politics (succession)", own("edit_sect_politics", "s1"), hostEvent("divine_edit_sect_politics", "Divine decree forced succession in s1.", "p77")],
    ["edit_sect_treasury", own("edit_sect_treasury", "s1"), hostEvent("divine_edit_sect_treasury", "Divine decree adjusted s1 treasury by +1000 LT.")],
    ["shatter_sect", own("shatter_sect", "s1"), hostEvent("divine_shatter_sect", "Divine wrath shattered Yellow Maple (s1).")],
    ["drop_relic_lure", own("drop_relic_lure", "l1"), hostEvent("divine_relic_lure", "A radiant relic 'Old Sword' (i900) descended upon l1.")],
    ["create_cultivator", own("create_cultivator", "l1"), hostEvent("divine_create_cultivator", "Divine decree birthed cultivator Lam (p9999) at l1.", "p9999")],
    ["trigger_world_cycle (region)", own("trigger_world_cycle", "r1"), hostEvent("divine_world_cycle", "Divine decree ignited world cycle 'secret_realm'.")],
    ["trigger_world_cycle", own("trigger_world_cycle"), hostEvent("divine_world_cycle", "Divine decree ignited world cycle 'secret_realm'.")],
    ["trigger_tribulation (death)", own("trigger_tribulation", "p5"), hostEvent("tribulation_death", "Han Li fell to the tribulation.", "p5")],
    ["trigger_tribulation (ascension)", own("trigger_tribulation", "p6"), hostEvent("tribulation_ascension", "Han Li ascended.", "p6")],
    ["set_storyteller_rules", own("set_storyteller_rules"), hostEvent("divine_storyteller_rules", "Divine decree shifted storyteller preset to 'classic'.")],
    ["force_duel (lethal)", own("force_duel", "p5"), hostEvent("tick_duel_kill", "p5 slew p6.", "p5")],
  ];
  for (const [name, session, host] of cases) {
    it(`joins the host's record of ${name}`, () => {
      assert.equal(renderRipples([session], [host]).decrees, 1);
    });
  }

  it("keeps identical decrees of one season apart", () => {
    const grant = own("grant_stones", "p5267", "granted 1000 LT to p5267");
    const grantHost = () => hostEvent("divine_grant_stones", "Divine decree granted 1000 spirit stones to p5267.", "p5267");
    assert.equal(renderRipples([grant, grant], [grantHost(), grantHost()]).decrees, 2);
    const shiftHost = () => hostEvent("divine_shift_land_qi", "Divine decree shifted Qi multiplier at l1 to 5.00x.");
    assert.equal(renderRipples([], [shiftHost(), shiftHost()]).decrees, 2, "loaded save");
  });

  it("matches the decree by its target, whatever the order, and never mistakes l12 for l1", () => {
    const at = (id: string) => hostEvent("divine_shift_land_qi", `Divine decree shifted Qi multiplier at ${id} to 1.50x.`);
    for (const host of [[at("l1"), at("l12")], [at("l12"), at("l1")]]) {
      const { html, decrees } = renderRipples([own("shift_land_qi", "l1")], host);
      assert.equal(decrees, 2);
      assert.ok(html.includes("Place l1<"), "the live record keeps its place button");
      assert.ok(html.includes("at l12 to") && !html.includes("at l1 to"), "the saved l12 decree survives");
    }
    // The host log is one refresh behind: the older decree is not taken for the new one.
    assert.equal(renderRipples([own("shift_land_qi", "l2")], [at("l1")]).decrees, 2);
  });

  it("names and files loaded decrees like live ones", () => {
    const { html } = renderRipples([], [
      hostEvent("divine_relic_lure", "a"), hostEvent("divine_world_cycle", "b"),
      hostEvent("tribulation_death", "c", "p5"), hostEvent("divine_storyteller_rules", "d"),
    ]);
    for (const label of ["Drop Relic Lure", "Trigger World Cycle", "Trigger Tribulation", "Storyteller Rules"]) assert.ok(html.includes(`>${label}<`), label);
    const cats = ripples.mergeGodRipples([], ["divine_relic_lure", "divine_world_cycle", "tribulation_death", "divine_storyteller_rules", "divine_trigger_arc", "divine_grant_technique"].map((op) => hostEvent(op, "x")), "en").map((e) => e.category);
    assert.deepEqual(cats, ["forge", "world", "sculpt", "forge", "weave", "sculpt"]);
  });

  it("gives the banner the same count as the tab on a loaded save", () => {
    const saved = [1, 2, 3].map((n) => hostEvent("divine_grant_stones", `grant ${n}`, "p5"));
    assert.equal(renderRipples([], saved).decrees, 3);
    primeDashboard(saved);
    function Banner() {
      const rippleCount = ripples.useGodRipples("en", null).entries.length;
      return createElement(guard.GodModeTabBanner, { lang: "en", activeTab: "ripples", data: null, rippleCount, busyCmd: false });
    }
    try {
      assert.ok(renderToStaticMarkup(createElement(Banner)).includes("3 recorded"));
    } finally {
      cache.clearAllWindowRuntimeCaches();
    }
    assert.match(readSrc("ui/overlays/GodModeDrawer.tsx"), /const rippleCount = useGodRipples\(/);
  });

  it("logs Apply Rules, which the host does not", async () => {
    installFakeDom();
    const logged: unknown[] = [];
    const tree = await mountTree(createElement(GodModeRulesPanel, {
      lang: "en", currentPreset: "standard", busyCmd: false, sandboxOn: true,
      onRunAction: async (_fn: unknown, _sfx?: string, meta?: unknown) => { logged.push(meta); },
    }));
    await until(() => tree.find("btn-god-rules-apply") !== null, "rules panel");
    tree.click("btn-god-rules-apply");
    assert.deepEqual(logged, [{ op: "set_storyteller_rules", category: "forge", opLabel: "Storyteller Rules" }]);
    tree.unmount();
    await settle(10);
  });
});

describe("RC-W4BCL04-05..07 and Escape on the Sandbox confirm", () => {
  it("warns that achievements are disabled, in all three languages", () => {
    const expected = { en: /achievements are permanently disabled/i, vi: /thành tựu/i, zh_CN: /成就/ } as const;
    for (const lang of LANGS) {
      assert.match(renderToStaticMarkup(createElement(guard.GodModeSandboxConfirm, { lang, busyCmd: false, onCancel: noop, onConfirm: noop })), expected[lang]);
    }
  });

  it("cancels on Escape wherever focus is, unless a higher surface or a text field owns the key", async () => {
    installFakeDom();
    let cancelled = 0;
    let above: string | null = null;
    const asked: string[] = [];
    const restore = stubQuery((sel) => { asked.push(sel); return above !== null && sel.includes(above) ? {} : null; });
    const press = (key: string): boolean => {
      let prevented = false;
      const ev = { type: "keydown", key, defaultPrevented: false, target: null, preventDefault: () => { prevented = true; }, stopPropagation: noop };
      window.dispatchEvent(ev as never);
      return prevented;
    };
    const tree = await mountTree(createElement(guard.GodModeSandboxConfirm, { lang: "en", busyCmd: false, onCancel: () => { cancelled += 1; }, onConfirm: noop }));
    try {
      await until(() => tree.find("god-sandbox-confirm") !== null, "confirm");
      await settle(20);
      press("a");
      assert.equal(cancelled, 0);
      above = "settings-modal";
      press("Escape");
      assert.equal(cancelled, 0, "Settings is on top");
      above = "overlay-god_mode";
      assert.equal(press("Escape"), true);
      assert.equal(cancelled, 1, "the drawer the card lives in is not above it");
      assert.ok(asked.length > 0);
    } finally {
      tree.unmount();
      await settle(10);
      restore();
    }
  });

  it("lifts the docked Run Until menu out of the top bar's stacking context", async () => {
    installFakeDom();
    const base = {
      locale: "en", currentYear: 200, yearInput: "205", selectedNpcId: "", selectedNpcName: "", btnStyle: {}, disabledStyle: {},
      onChangeYearInput: noop, onSelectPredicate: noop, onTriggerYear: noop,
    };
    const inline = renderToStaticMarkup(createElement(ObserverRunUntilMenu, base));
    assert.ok(inline.includes("position:absolute") && inline.includes("z-index:4"));

    const body: { findByAttribute(name: string, value: string): { readonly style: Record<string, unknown> } | null } = document.body as never;
    const menuStyle = (): Record<string, unknown> | undefined => body.findByAttribute("data-testid", "observer-run-until-menu")?.style;
    const anchor = (left: number, overFullscreen: boolean): HTMLElement => ({
      getBoundingClientRect: () => ({ left, bottom: 58 }), closest: () => (overFullscreen ? {} : null),
    }) as never;
    for (const [el, left, z] of [
      [anchor(700, false), "700px", "var(--ttd-z-map-lens, 44)"],
      [anchor(1900, true), "1660px", "var(--ttd-z-hud-over-fullscreen, 46)"],
    ] as const) {
      const tree = await mountTree(createElement(ObserverRunUntilMenu, { ...base, anchorEl: el }));
      await until(() => menuStyle() !== undefined, "menu");
      assert.ok(tree.find("observer-run-until-menu") === null, "outside the bar's own tree");
      const style = menuStyle()!;
      assert.deepEqual([style["position"], style["left"], style["top"], style["zIndex"]], ["fixed", left, "62px", z]);
      tree.unmount();
      await until(() => menuStyle() === undefined, "menu gone");
    }
  });

  it("never sends a relic's item id to the watchlist", () => {
    const ids = (over: Partial<OpeningFlashpointDto>): readonly string[] => flash.flashpointWatchTargets(flashpoint(over)).map((t) => t.targetId);
    assert.deepEqual(ids({ kind: "contested_relic", primary_kind: "person", primary_id: "p9", secondary_id: "pill_nine_heavens" }), ["p9"]);
    assert.deepEqual(ids({ kind: "contested_relic", primary_kind: "sect", primary_id: "s1", secondary_id: "sword_01" }), ["s1"]);
    assert.deepEqual(ids({ kind: "contested_relic", primary_kind: "place", primary_id: "l4", secondary_id: "lotus_censer" }), ["l4"]);
    assert.deepEqual(ids({ kind: "brewing_schism", primary_kind: "sect", primary_id: "s1", secondary_id: "splinter" }), ["s1"]);
    assert.deepEqual(ids({}), ["s1", "s2"]);
  });
});
