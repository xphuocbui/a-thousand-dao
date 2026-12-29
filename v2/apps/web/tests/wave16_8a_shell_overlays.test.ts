/**
 * Wave 16 Sub-Lane `8A` Regression Test Suite (Part 1: Shell, Client, Overlays, Tooltips & Contracts).
 * Covers `RC16-8A-P1-01`, `P1-03`, `P1-05..11`, `P2-02`, `P2-03`, `P2-05..07` + `IC-W16-M1-04/05/09/10/12`, `IC-W16-M4-03`.
 * Pure Node test runner (`node --test`), strict typing, strict LF.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type {
  AudioCue,
  CodexStateView,
  FrontendBlock,
  ObserverDashboardView,
  ObserverPauseEventDto,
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
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const DATA_DIR = path.join(REPO_ROOT, "assets/data");
const PORTRAITS_JSON = path.join(REPO_ROOT, "assets/portraits/portraits.json");
const SIM_PROTOCOL_JS = path.join(REPO_ROOT, "v2/apps/desktop/src/main/sim-protocol.js");

const {
  SessionMutationQueue,
  coalescePendingFrontend,
  resolveDrainedFrontendBlock,
} = await import("../src/ui/hud/session_mutation_queue.js");
const {
  buildSeasonPausePayload,
  dispatchReplyAudioCues,
  emitObserverSeasonPause,
  runWebAutosaveRing,
  shouldAcceptCommittedFrontend,
} = await import("../src/ui/hud/web_autosave_helpers.js");
const {
  OBSERVER_AUTO_PAUSE_PRESETS,
  OBSERVER_AUTO_PAUSE_TRIGGERS,
  applyAutoPausePreset,
  toggleAutoPauseTrigger,
} = await import("../src/ui/overlays/observer_auto_pause_presets.js");
const {
  buildSpotlightEntries,
  buildWatchlistGroups,
  normalizePausePreset,
  persistObserverAutoPause,
} = await import("../src/ui/overlays/hud_overlays_helpers.js");
const {
  ACHIEVEMENT_ID_RE,
  extractUnlockedAchievementIds,
  startDesktopSteamRuntime,
} = await import("../src/ui/shell/app_shell_helpers.js");
const { normalizeCastPortraitUrl, isCastP1PortraitUrl } = await import("../src/ui/hud/hud_format.js");
const {
  GOD_ARC_FAMILIES,
  GOD_TABS,
  STORY_SEED_LOCALIZED,
  localizeStorySeedDecree,
  shouldClearGodTargetOnTabSwitch,
} = await import("../src/ui/overlays/god_mode_catalog.js");
const { WORLD_REPLACE_COMMANDS } = await import("../src/client/port_protocol_helpers.js");
const { saveNamedSlotFromHost } = await import("../src/ui/overlays/game_menu_storage.js");
const { formatUserCommandError } = await import("../src/ui/components/window_runtime_helpers.js");
const { canRouteNavWindowForState, createFullScreenHostState } = await import(
  "../src/ui/shell/full_screen_host.js"
);

function makeFrontend(overrides: Partial<FrontendBlock> = {}): FrontendBlock {
  return {
    outliner_pins: [],
    focus_baselines: {},
    once_per_bottleneck: false,
    once_per_lifespan: false,
    observer_last_run_speed: "1x",
    observer_auto_pause: {
      ...OBSERVER_AUTO_PAUSE_PRESETS.story,
      preset: "story",
      spoiler_safe_duels: true,
    },
    observer_drawer_open: false,
    map_traveler_filter: { mortal: "all", observer: "watched" },
    observer_map_lens: "sect_realms",
    outliner_pins_structured: [],
    focus_baselines_structured: {},
    first_steps_dismissed: false,
    first_steps_done: [],
    ...overrides,
  };
}

describe("Wave 16 8A Mandatory P1 Regression Tests (Session, Auto-Pause, Overlays, Steam & Portraits)", () => {
  it("RC16-8A-P1-01: Web autosave live metadata/ring/dirty-on-fail, coalesced revert preservation, stale lastGood guard & AudioCue dispatch", async () => {
    // 1. Web autosave stamps live year/season/seed, preserves dirty=true on storage failure, and rotates ring monotonically.
    let dirty = true;
    let slotSeq = 0;
    const postedCmds: Array<Record<string, unknown>> = [];
    const fakeClient = {
      transport: "wasm" as const,
      async post(env: { readonly payloadJson: string }) {
        const parsed = JSON.parse(env.payloadJson) as { command: Record<string, unknown> };
        postedCmds.push(parsed.command);
        if (parsed.command["kind"] === "save_to_slot") {
          return {
            ok: true as const,
            revision: 1,
            simHash: "1",
            rngState: "1",
            payloadJson: JSON.stringify({ kind: "save_snapshot", ttd2_base64: "VFREMg==", raw_len: 4 }),
          };
        }
        return { ok: true as const, revision: 1, simHash: "1", rngState: "1", payloadJson: JSON.stringify({ kind: "action_ack", action: "delete_save_slot", message: "ok", audio_cues: [] }) };
      },
    };
    const queue = new SessionMutationQueue();
    const prevWin = (globalThis as { window?: unknown }).window;
    const prevNav = Object.getOwnPropertyDescriptor(globalThis, "navigator");
    const storageMap = new Map<string, string>();
    let failWrites = true;
    (globalThis as { window?: unknown }).window = {
      localStorage: {
        getItem: (k: string) => storageMap.get(k) ?? null,
        setItem: (k: string, v: string) => {
          if (failWrites) throw new Error("QuotaExceededError");
          storageMap.set(k, v);
        },
        removeItem: (k: string) => { storageMap.delete(k); },
      },
    };
    try {
      const okFail = await runWebAutosaveRing({
        getClient: () => fakeClient as never,
        getMeta: () => ({ year: 204, season: 2, seed: "777888" }),
        isDirty: () => dirty,
        setDirty: (d) => { dirty = d; },
        nextSlotSeq: () => ++slotSeq,
        mutationQueue: queue,
      });
      assert.equal(okFail, false, "storage failure must return false");
      assert.equal(dirty, true, "webDirtyRef must remain true when storage write fails");
      assert.ok(postedCmds.some((c) => c["kind"] === "delete_save_slot" && c["slot_id"] === "autosave_1"), "failed write must roll back host slot");
      const firstSave = postedCmds.find((c) => c["kind"] === "save_to_slot");
      assert.equal(firstSave?.["label"], "Autosave Y204", "must stamp live year, not Y0");

      failWrites = false;
      const ok2 = await runWebAutosaveRing({
        getClient: () => fakeClient as never,
        getMeta: () => ({ year: 205, season: 3, seed: "777888" }),
        isDirty: () => dirty,
        setDirty: (d) => { dirty = d; },
        nextSlotSeq: () => ++slotSeq,
        mutationQueue: queue,
      });
      assert.equal(ok2, true);
      assert.equal(dirty, false);
      const saveSlots = postedCmds.filter((c) => c["kind"] === "save_to_slot").map((c) => c["slot_id"]);
      assert.deepEqual(saveSlots, ["autosave_1", "autosave_2"], "ring sequence must advance monotonically without clobbering");
      const savedIndex = JSON.parse(storageMap.get("ttd2_save_slot_index_v1") ?? "{}") as Record<string, { seed: string; year: number }>;
      assert.equal(savedIndex["autosave_2"]?.seed, "777888", "must persist real world seed, not '0'");
      assert.equal(savedIndex["autosave_2"]?.year, 205);
    } finally {
      if (prevWin === undefined) delete (globalThis as { window?: unknown }).window;
      else (globalThis as { window?: unknown }).window = prevWin;
      if (prevNav !== undefined) Object.defineProperty(globalThis, "navigator", prevNav);
    }

    // 2. coalescePendingFrontend preserves unrelated queued pin when lens reverts back to baseline (both via base and via current.next).
    const base = makeFrontend({ outliner_pins: ["v1"], observer_map_lens: "sect_realms", observer_last_run_speed: "1x" });
    const q1 = coalescePendingFrontend(null, { ...base, outliner_pins: ["v1", "v2"] }, base);
    const q2 = coalescePendingFrontend(q1, { ...base, observer_map_lens: "qi_density" }, base);
    const q3FromBase = coalescePendingFrontend(q2, { ...base, observer_map_lens: "sect_realms" }, base);
    assert.deepEqual(q3FromBase.next.outliner_pins, ["v1", "v2"], "reverting lens from base must preserve queued pin");
    assert.equal(q3FromBase.next.observer_map_lens, "sect_realms");

    const q3Simul = coalescePendingFrontend(
      q2,
      { ...q2.next, observer_map_lens: "sect_realms", observer_last_run_speed: "4x" },
      base,
    );
    const drained = resolveDrainedFrontendBlock(q3Simul, base);
    assert.deepEqual(drained.outliner_pins, ["v1", "v2"], "simultaneous revert-A + modify-B must preserve pin");
    assert.equal(drained.observer_map_lens, "sect_realms");
    assert.equal(drained.observer_last_run_speed, "4x");

    // 3. Stale lastGood guard rejects rev-5 stale snapshot when committedRev is 6.
    assert.equal(shouldAcceptCommittedFrontend(true, 5, 6, true), false);
    assert.equal(shouldAcceptCommittedFrontend(true, 7, 6, true), false);
    assert.equal(shouldAcceptCommittedFrontend(false, 5, 6, true), false);
    assert.equal(shouldAcceptCommittedFrontend(false, 6, 6, true), true);
    assert.equal(shouldAcceptCommittedFrontend(false, 7, 6, true), true);

    // 4. Verify startup crash/isDisposed bail, isPaused guards & AudioCue dispatch in use_world_session.ts.
    const sessSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_world_session.ts"), "utf8");
    assert.ok(sessSrc.includes("if (c.isDisposed) {\n            return;"), "must bail immediately when ElectronGameClient crashed during handler attach");
    assert.ok(sessSrc.includes("if (!reconnectingRef.current) {\n          setStatusMessage("), "must not overwrite Reconnecting status");
    assert.ok(sessSrc.includes("clientRef.current !== c || reconnectingRef.current;"));
    assert.ok(sessSrc.includes("if (superseded()) return;\n        mutationQueueRef.current.resume();"), "a replaced or reconnecting host must not resume the queue");
    assert.ok(sessSrc.includes("mutationQueueRef.current.isPaused"));
    assert.ok(sessSrc.includes("dispatchReplyAudioCues(reply.audio_cues)"));
    const sampleCues: readonly AudioCue[] = [
      { kind: "ui_click", cue_id: "button_click" },
      { kind: "sfx", cue_id: "turn_settle" },
    ];
    assert.doesNotThrow(() => dispatchReplyAudioCues(sampleCues));
  });

  it("RC16-8A-P1-03 / IC-W16-M1-05: 17-key observer_mode.json preset parity, custom toggle, rollback & SeasonReport -> ttd:season-pause", async () => {
    const rawJson = JSON.parse(fs.readFileSync(path.join(DATA_DIR, "observer_mode.json"), "utf8")) as {
      presets: Record<"story" | "quiet" | "everything", Record<string, boolean>>;
    };
    assert.equal(OBSERVER_AUTO_PAUSE_TRIGGERS.length, 17);
    for (const presetName of ["story", "quiet", "everything"] as const) {
      const jsonPreset = rawJson.presets[presetName];
      const tsPreset = OBSERVER_AUTO_PAUSE_PRESETS[presetName];
      assert.deepEqual(tsPreset, jsonPreset, `preset ${presetName} must match assets/data/observer_mode.json 17/17`);
    }

    const baseCfg = makeFrontend().observer_auto_pause;
    const quietCfg = applyAutoPausePreset(baseCfg, "quiet");
    assert.equal(quietCfg.preset, "quiet");
    assert.equal(quietCfg.watched_npc_duel, false);
    assert.equal(quietCfg.great_power_shift, false);
    assert.equal(quietCfg.world_catastrophe_or_cycle, true);

    const customCfg = toggleAutoPauseTrigger(quietCfg, "watched_npc_duel", true);
    assert.equal(customCfg.preset, "custom");
    assert.equal(customCfg.watched_npc_duel, true);
    assert.equal(normalizePausePreset("custom"), "custom");

    // Failed persistObserverAutoPause invokes onRollback().
    let rolledBack = false;
    const prevWin = (globalThis as { window?: unknown }).window;
    const dispatched: Array<{ type: string; detail: unknown }> = [];
    (globalThis as { window?: unknown }).window = {
      dispatchEvent(ev: CustomEvent) {
        dispatched.push({ type: ev.type, detail: ev.detail });
        return true;
      },
    };
    try {
      const ok = await persistObserverAutoPause(
        { frontend: makeFrontend() } as never,
        quietCfg,
        () => { rolledBack = true; },
        async () => { throw new Error("persist failed"); },
      );
      assert.equal(ok, false);
      assert.equal(rolledBack, true, "rollback must execute on rejected updateFrontend");

      // SeasonReport observer_pause_events -> ttd:season-pause CustomEvent.
      const pauseEvents: readonly ObserverPauseEventDto[] = [
        {
          id: "ev_42",
          trigger_key: "watched_npc_duel",
          headline: "Grand Duel at Jade Peak",
          is_duel: true,
          spoiler_text: "Lin Xuan prevailed",
          replay_id: "replay_9",
          entity_id: "p12",
          entity_kind: "person",
        },
      ];
      const emitted = emitObserverSeasonPause(pauseEvents, 212, 1, true, "en");
      assert.equal(emitted, true);
      const pauseEv = dispatched.find((d) => d.type === "ttd:season-pause");
      assert.ok(pauseEv !== undefined);
      const payload = buildSeasonPausePayload(pauseEvents, 212, 1, true, "en");
      assert.equal(payload.events[0]?.entityKind, "npc");
      assert.equal(payload.events[0]?.replayId, "replay_9");
      assert.equal(payload.events[0]?.isDuel, true);
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }

    const bannerSrc = fs.readFileSync(path.join(SRC, "ui/hud/SeasonPauseBanner.tsx"), "utf8");
    assert.ok(bannerSrc.includes("(payload.recap ?? []).map((r) => r.id)"), "payloadKey must include recap IDs");
    const watchlistSrc = fs.readFileSync(path.join(SRC, "ui/hud/ObserverWatchlistPopover.tsx"), "utf8");
    assert.ok(watchlistSrc.includes("CapsuleSwitch") && watchlistSrc.includes("TRIGGER_GROUPS"), "ObserverWatchlistPopover must render all trigger switches via CapsuleSwitch");
  });

  it("RC16-8A-P1-05: Tooltip locked hover bail, EntityLink F2/Q & ADR-0005 focus-return/Tab-wrap/middle-click", () => {
    const portalSrc = fs.readFileSync(path.join(SRC, "ui/components/WindowTooltipPortal.tsx"), "utf8");
    const hoverBody = portalSrc.slice(portalSrc.indexOf("export function hoverWindowTooltip"), portalSrc.indexOf("export function leaveWindowTooltip"));
    assert.ok(hoverBody.includes("if (chain.isLocked()) {\n    return;\n  }"), "hoverWindowTooltip must bail when chain is locked");

    const entityLinkSrc = fs.readFileSync(path.join(SRC, "ui/components/EntityLink.tsx"), "utf8");
    assert.ok(entityLinkSrc.includes("openWindowTooltipImmediate("), "EntityLink must bind Q/F2 to openWindowTooltipImmediate");
    assert.ok(entityLinkSrc.includes('ev.key === "F2"') && entityLinkSrc.includes("letter_hotkeys"));

    const layerSrc = fs.readFileSync(path.join(SRC, "ui/tooltip/TooltipLayer.tsx"), "utf8");
    assert.ok(layerSrc.includes("returnFocusStackRef"), "TooltipLayer must maintain return-focus stack");
    assert.ok(layerSrc.includes("wrapTooltipCardTabKey"), "TooltipLayer must wrap Tab inside active locked card");
    assert.ok(layerSrc.includes("tabIndex={-1}"));
    const mdIdx = layerSrc.indexOf("const handleMouseDown");
    const mdBody = layerSrc.slice(mdIdx, mdIdx + 420);
    assert.ok(
      mdBody.indexOf("ev.button === 1") < mdBody.indexOf('closest("button, a")'),
      "middle-click lock must execute before closest('button, a') skip",
    );
  });

  it("RC16-8A-P1-06 / IC-W16-M1-04: GodModeDrawer removes module singleton, exposes advance_realm/force_duel flags, 8 arc families & forge tab reset", () => {
    const drawerSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GodModeDrawer.tsx"), "utf8");
    const chromeSrc = fs.readFileSync(path.join(SRC, "ui/overlays/god_mode_chrome.tsx"), "utf8");
    assert.equal(drawerSrc.includes("recordedCheckpointMeta"), false, "module-level recordedCheckpointMeta must be removed");
    assert.ok(drawerSrc.includes("data?.checkpoint_year"), "rollback must read authoritative checkpoint_year");
    assert.ok(drawerSrc.includes("data?.checkpoint_decree"), "rollback must read authoritative checkpoint_decree");
    assert.ok(drawerSrc.includes("useGodModeDrawerEffects(") && chromeSrc.includes("observer_drawer_open"), "GodModeDrawer must sync observer_drawer_open");

    const allOps = GOD_TABS.flatMap((t) => t.ops);
    const adv = allOps.find((o) => o.op === "advance_realm");
    const duel = allOps.find((o) => o.op === "force_duel");
    const arc = allOps.find((o) => o.op === "trigger_arc");
    const found = allOps.find((o) => o.op === "found_sect");
    const bless = allOps.find((o) => o.op === "bless_bloodline");
    assert.ok(adv?.flagLabelEn && adv.flagLabelEn.length > 0, "advance_realm must declare flag control");
    assert.ok(duel?.flagLabelEn && duel.flagLabelEn.length > 0, "force_duel must declare flag control");
    assert.equal(found?.pickerMode, "companion");
    assert.equal(bless?.pickerMode, "companion");

    const arcsJson = JSON.parse(fs.readFileSync(path.join(DATA_DIR, "npc_emergent_arcs.json"), "utf8")) as {
      families: ReadonlyArray<{ readonly id: string }>;
    };
    assert.deepEqual([...GOD_ARC_FAMILIES].sort(), arcsJson.families.map((f) => f.id).sort());
    assert.deepEqual(arc?.tokenChoices, GOD_ARC_FAMILIES);
    assert.equal(shouldClearGodTargetOnTabSwitch("forge", "p1"), true);
    assert.equal(shouldClearGodTargetOnTabSwitch("sculpt", "s1"), true);
    assert.equal(shouldClearGodTargetOnTabSwitch("sculpt", "p1"), false);
    assert.equal(localizeStorySeedDecree("spark_great_war", "vi"), STORY_SEED_LOCALIZED["spark_great_war"]?.[1]);
  });

  it("RC16-8A-P1-07 / RC16-8A-P1-08 / RC16-8A-P1-09: Detach-to-Observer, ObserverJournal arcs/memorials/routing, Places clues/GP guards & audio inTribulation ownership", () => {
    const menuSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GameMenuOverlay.tsx"), "utf8");
    assert.ok(menuSrc.includes("btn-game-menu-detach-observer"));
    assert.ok(menuSrc.includes("detach: true"));
    assert.equal(menuSrc.includes('kind: "load_from_slot"'), false, "dead load_from_slot fallback must be removed");

    const journalSrc = fs.readFileSync(path.join(SRC, "ui/overlays/ObserverJournalOverlay.tsx"), "utf8");
    assert.ok(journalSrc.includes("btn-observer-detach") && journalSrc.includes("detach: true"));
    assert.ok(journalSrc.includes("data.observer_mode && !hasEmbodiedPlayer"), "Exit Observer disabled when detached");
    assert.ok(journalSrc.includes('data-testid="observer-milestones-section"') && journalSrc.includes('testId="observer-headlines-panel"'));
    assert.ok(journalSrc.includes('"auction"') && journalSrc.includes("navigateToWindow"));
    assert.ok(journalSrc.includes("data-highlighted="));

    const placesSrc = fs.readFileSync(path.join(SRC, "ui/overlays/PlacesPanelOverlay.tsx"), "utf8");
    const placesLedgerSrc = fs.readFileSync(path.join(SRC, "ui/overlays/PlacesLedgerList.tsx"), "utf8");
    const discSrc = fs.readFileSync(path.join(SRC, "ui/overlays/places_discovery_section.tsx"), "utf8");
    assert.ok(placesSrc.includes("clues={data.clues}"), "PlacesPanelOverlay must pass PlaceDetailView.clues");
    assert.ok(placesSrc.includes("onAfterNavigate={onClose}"), "PlaceLandPlate must dismiss PlacesPanelOverlay on sect click");
    assert.ok(placesLedgerSrc.includes("disabled={busy || !hasPlace || playerAtPlace}"), "Travel Here must disable when playerAtPlace");
    // GP mutations refresh province detail through the revision bump of dispatchWindowCommand (T-130), not by hand.
    assert.equal(placesSrc.includes(".refetch()"), false, "GP mutations must rely on the revision bump");
    assert.equal(discSrc.includes("const isCity ="), false, "false isCity Search Wilds block must be removed");
    assert.ok(discSrc.includes("disabled={disabled || !playerAtPlace || clue.corroborated === true"), "Corroborate must require playerAtPlace");
    assert.ok(discSrc.includes("disabled={!canActHere || !needsRepair"), "Repair must require needs_repair");
    assert.ok(discSrc.includes("`name:${cleanRename}`"), "authorized GP rename must dispatch name:<custom>");

    const navSrc = fs.readFileSync(path.join(SRC, "ui/shell/shell_nav_effects.ts"), "utf8");
    assert.ok(
      navSrc.includes('...(activeFullKind !== "fight" ? { inTribulation: activeFullKind === "tribulation" } : {})'),
      "RC16-8A-P1-09: must not clobber FightScreen inTribulation: true on overlay toggles",
    );
  });

  it("RC16-8A-P1-10 / IC-W16-M1-09: Steam achievement sync uses canonical achievement_rows IDs (50/50 valid) and never caches failed unlocks", async () => {
    const metaAch = JSON.parse(fs.readFileSync(path.join(DATA_DIR, "meta_achievements.json"), "utf8")) as {
      achievements: Array<{ id: string }>;
    };
    assert.equal(metaAch.achievements.length, 50);
    for (const a of metaAch.achievements) {
      assert.ok(ACHIEVEMENT_ID_RE.test(a.id), `canonical ID ${a.id} must match ACHIEVEMENT_ID_RE`);
    }

    const codex: Pick<CodexStateView, "achievement_rows" | "achievements"> = {
      achievements: ["Trúc Cơ Thành Công"],
      achievement_rows: [
        { id: "truc_co", name: "Trúc Cơ Thành Công", unlocked: true },
        { id: "ket_dan", name: "Kết Thành Kim Đan", unlocked: false },
      ],
    };
    assert.deepEqual(extractUnlockedAchievementIds(codex), ["truc_co"]);

    const prevWin = (globalThis as { window?: unknown }).window;
    const calls: string[] = [];
    let shouldSucceed = false;
    (globalThis as { window?: unknown }).window = {
      setInterval: (_fn: () => void, _ms: number) => 1,
      clearInterval: (_id: number) => undefined,
      ttdDesktop: {
        unlockAchievement: async (id: string) => {
          calls.push(id);
          return shouldSucceed;
        },
      },
    };
    try {
      const stop1 = startDesktopSteamRuntime({
        onOverlayActive: () => undefined,
        getAchievements: async () => ["truc_co", "Trúc Cơ Thành Công"],
      });
      await new Promise((r) => setTimeout(r, 25));
      stop1();
      assert.deepEqual(calls, ["truc_co"], "must filter out localized display names and only pass valid ASCII IDs");

      // Re-run with shouldSucceed=true on a shared runtime timer tick to confirm false return does not permanently cache.
      let tickFn: (() => void) | null = null;
      (globalThis as { window?: unknown }).window = {
        setInterval: (fn: () => void, ms: number) => {
          if (ms === 5000) tickFn = fn;
          return 1;
        },
        clearInterval: (_id: number) => undefined,
        ttdDesktop: {
          unlockAchievement: async (id: string) => {
            calls.push(id);
            return shouldSucceed;
          },
        },
      };
      calls.length = 0;
      const stop2 = startDesktopSteamRuntime({
        onOverlayActive: () => undefined,
        getAchievements: async () => ["truc_co"],
      });
      await new Promise((r) => setTimeout(r, 20));
      assert.deepEqual(calls, ["truc_co"]);
      shouldSucceed = true;
      (tickFn as (() => void) | null)?.();
      await new Promise((r) => setTimeout(r, 20));
      assert.deepEqual(calls, ["truc_co", "truc_co"], "failed unlock must retry instead of permanently caching");
      (tickFn as (() => void) | null)?.();
      await new Promise((r) => setTimeout(r, 20));
      assert.deepEqual(calls, ["truc_co", "truc_co"], "succeeded unlock must be cached and not re-sent");
      stop2();
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }
  });

  it("RC16-8A-P1-11 / IC-W16-M4-03: PlayerPortraitDock strips excluded *__p1.webp to shipped base cast .webp across all 81 cast entries", () => {
    const manifest = JSON.parse(fs.readFileSync(PORTRAITS_JSON, "utf8")) as { cast: string[] };
    const p1Keys = manifest.cast.filter((k) => k.endsWith("__p1"));
    assert.ok(p1Keys.length >= 80, `expected >= 80 cast __p1 entries, got ${p1Keys.length}`);
    for (const key of p1Keys) {
      const p1Url = `/assets/portraits/cast/${key}.webp`;
      const baseSlug = key.slice(0, -4);
      const baseUrl = `/assets/portraits/cast/${baseSlug}.webp`;
      assert.equal(isCastP1PortraitUrl(p1Url), true);
      assert.equal(normalizeCastPortraitUrl(p1Url), baseUrl);
      assert.ok(
        fs.existsSync(path.join(REPO_ROOT, "assets/portraits/cast", `${baseSlug}.webp`)),
        `shipped base cast portrait must exist for ${key}`,
      );
    }
    assert.equal(normalizeCastPortraitUrl("/assets/portraits/cast/doan_ngoc_hanh__p1.webp"), "/assets/portraits/cast/doan_ngoc_hanh.webp");
    assert.equal(normalizeCastPortraitUrl("/assets/portraits/cast/doan_ngoc_hanh__p2.webp"), "/assets/portraits/cast/doan_ngoc_hanh__p2.webp");
  });
});

describe("Wave 16 8A P2 Shell, Protocol, Observer & Navigation Regression Tests", () => {
  it("RC16-8A-P2-02/03/05/06/07: WORLD_REPLACE_COMMANDS parity, save rollback, error fallbacks, Observer vitals/stars & routeNav modal guards", async () => {
    // P2-02: exact set equality between port_protocol_helpers.ts and desktop sim-protocol.js (9 canonical commands).
    const simProtoSrc = fs.readFileSync(SIM_PROTOCOL_JS, "utf8");
    const blockMatch = /WORLD_REPLACE_COMMANDS\s*=\s*new Set\(\[([\s\S]*?)\]\)/.exec(simProtoSrc);
    assert.ok(blockMatch !== null, "sim-protocol.js must define WORLD_REPLACE_COMMANDS");
    const desktopCmds = Array.from(blockMatch[1]!.matchAll(/"([a-z0-9_]+)"/g), (m) => m[1]!).sort();
    assert.deepEqual(Array.from(WORLD_REPLACE_COMMANDS).sort(), desktopCmds);
    assert.equal(WORLD_REPLACE_COMMANDS.has("load_from_slot" as never), false);

    // P2-02: wasm_worker cold-start cancel tracking & shared_session Electron native Y200 import.
    const workerSrc = fs.readFileSync(path.join(SRC, "client/wasm_worker.ts"), "utf8");
    assert.ok(workerSrc.includes("pendingCancelledReqIds") && workerSrc.includes("cancelAllBeforeReqId"));
    const sharedSessSrc = fs.readFileSync(path.join(SRC, "ui/shell/shared_session.ts"), "utf8");
    assert.ok(sharedSessSrc.includes("window.ttdDesktop?.importY200Fixture"));

    // P2-03: saveNamedSlotFromHost rollback + USER_ERROR_FALLBACKS.
    let rolledBackSlot = "";
    const prevStorage = (globalThis as { localStorage?: unknown }).localStorage;
    (globalThis as { localStorage?: unknown }).localStorage = {
      getItem: () => null,
      setItem: () => { throw new Error("disk full"); },
      removeItem: () => undefined,
    };
    try {
      const ok = await saveNamedSlotFromHost(
        async () => ({ kind: "save_snapshot", ttd2_base64: "VFREMg==" }),
        "quicksave",
        "Quicksave",
        210,
        1,
        "999111",
        async (sid) => { rolledBackSlot = sid; },
      );
      assert.equal(ok, false);
      assert.equal(rolledBackSlot, "quicksave");
    } finally {
      (globalThis as { localStorage?: unknown }).localStorage = prevStorage;
    }
    for (const code of ["host_storage_required", "invalid_talisman_category", "realm_too_low"]) {
      const msgEn = formatUserCommandError({ ok: false, message: code, errorCode: code }, "en");
      const msgVi = formatUserCommandError({ ok: false, message: code, errorCode: code }, "vi");
      assert.notEqual(msgEn, code);
      assert.notEqual(msgVi, code);
    }

    // P2-05: TitleNewGameModal v1 parity selectors.
    const titleSrc = fs.readFileSync(path.join(SRC, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    assert.ok(titleSrc.includes("playthrough_mode:") && titleSrc.includes("birth_mode:") && titleSrc.includes("tribulation_enabled:") && titleSrc.includes("gender,"));
    assert.ok(titleSrc.includes('lang !== "en" ? localizedName'));

    // P2-06 / IC-W16-M1-10: Observer HUD vitals, watchlist stars, spotlight portraits (zero __p1.webp) & tomb placeId.
    const dash: ObserverDashboardView = {
      observer_mode: true,
      year: 220,
      season: 2,
      storyteller_preset: "standard",
      living_count: 300,
      watched: [
        {
          target_id: "p7",
          target_kind: "person",
          label: "Đoàn Ngọc Hạnh",
          detail: "Deceased",
          alive: false,
          star_level: 2,
          portrait_path: "/assets/portraits/cast/doan_ngoc_hanh__p1.webp",
          place_id: "l88",
        },
      ],
      pinned_replays: [],
      recent_headlines: [],
      sandbox_enabled: false,
      milestones: [],
      arcs: [],
      memorials: [],
      total_events_count: 10,
      active_war_count: 4,
      active_drama_count: 7,
      active_market_count: 19,
    };
    const spots = buildSpotlightEntries(dash, "en");
    assert.equal(spots[0]?.alive, false);
    assert.equal(spots[0]?.placeId, "l88");
    assert.equal(spots[0]?.portraitUrl, "/assets/portraits/cast/doan_ngoc_hanh.webp");
    const groups = buildWatchlistGroups(dash);
    assert.equal(groups.npcs[0]?.starLevel, 2);

    // P2-07: routeNav blocks wiki & drawer pushes behind blocking modals even when fs.visible === false.
    const fsHidden = createFullScreenHostState();
    assert.equal(canRouteNavWindowForState("wiki", fsHidden, false, false, false, false, []), true);
    assert.equal(canRouteNavWindowForState("wiki", fsHidden, true, false, false, false, []), false, "settingsOpen must block wiki when fs.visible === false");
    assert.equal(canRouteNavWindowForState("wiki", fsHidden, false, false, true, false, ["game_menu"]), false);
    assert.equal(canRouteNavWindowForState("wiki", fsHidden, false, false, true, false, ["event_modal"]), false);
    assert.equal(canRouteNavWindowForState("character", fsHidden, false, false, true, false, ["event_modal"]), false);
    assert.equal(canRouteNavWindowForState("character", fsHidden, false, false, false, false, ["observer_journal"]), true);
    const navEffectsSrc = fs.readFileSync(path.join(SRC, "ui/shell/shell_nav_effects.ts"), "utf8");
    assert.ok(navEffectsSrc.includes("canRouteNavWindowForState("));
    assert.ok(navEffectsSrc.includes("if (!canRouteNavWindow(cleanKind, fs, g0.settingsOpen, g0.lensMenuOpen, g0.overlays))"));
    assert.ok(navEffectsSrc.includes("if (!canRouteNavWindow(cleanKind, fs, gDrawer.settingsOpen, gDrawer.lensMenuOpen, gDrawer.overlays))"));
  });
});
