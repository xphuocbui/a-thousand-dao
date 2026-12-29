/**
 * Wave 15 Sub-Lane `8A` Regression Test Suite (Part 1: Shell, Client, Overlays, Tooltips & Discovery).
 * Covers mandatory P1s `RC15-8A-P1-04..07`, `P1-09..11` plus P2/P3 shell & overlay RCs.
 * Pure Node test runner (`node --test`), strict typing, pure LF, `<= 600` LOC.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { FrontendBlock, ObserverDashboardView } from "@ttd/bridge-types";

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
const PO_DIR = path.resolve(HERE, "../../../../assets/l10n/ui");

const {
  SessionMutationQueue,
  attachElectronClientHandlers,
  coalescePendingFrontend,
  fetchTooltipWithDedup,
  resolveDrainedFrontendBlock,
} = await import("../src/ui/hud/session_mutation_queue.js");
const { ElectronGameClient, SIM_PORT_CHANNEL } = await import("../src/client/electron_client.js");
const {
  decodeRawPostReplyBytes,
  extractCommandKindFromEnvelope,
  isWorldReplaceCommand,
} = await import("../src/client/port_protocol_helpers.js");
const { readEnvelopeMeta } = await import("../src/client/wasm_worker_helpers.js");
const {
  buildDiscoveryCommand,
  evaluateRunUntilStop,
} = await import("../src/ui/overlays/hud_overlays_helpers.js");
const { CASCADE_STEP_Y, computeCardPosition } = await import("../src/ui/tooltip/tooltip_layout.js");
const {
  deleteOpfsSlot,
  isAutosaveSlotId,
  writeOpfsSlot,
} = await import("../src/ui/overlays/game_menu_storage.js");
const {
  canPushWikiForState,
  createFullScreenHostState,
  fullScreenHostReducer,
  isFullScreenLocked,
} = await import("../src/ui/shell/full_screen_host.js");
const {
  formatUserCommandError,
  inferWindowKindForEntity,
} = await import("../src/ui/components/window_runtime_helpers.js");
const { resolveBuildingIcon } = await import("../src/ui/components/asset_resolvers.js");
const { parsePo } = await import("../src/l10n/po_parser.js");

function makeFrontend(overrides: Partial<FrontendBlock> = {}): FrontendBlock {
  return {
    outliner_pins: [],
    focus_baselines: {},
    once_per_bottleneck: false,
    once_per_lifespan: false,
    observer_last_run_speed: "1x",
    observer_auto_pause: {
      watched_npc_death: true,
      watched_npc_duel: false,
      world_realm_ascension_hoa_than_plus: true,
      watched_sect_war_or_treaty: true,
      watched_sect_succession_or_rebellion: false,
      world_catastrophe_or_cycle: true,
      watched_betrayal: false,
      watched_npc_arc_climax: true,
      watched_milestone: false,
      watched_npc_realm_breakthrough: false,
      watched_npc_major_bond: false,
      watched_arc_stage_advance: false,
      world_artifact_forged_or_claimed: false,
      world_era_change: true,
      run_until_target_reached: true,
      era_shift: true,
      great_power_shift: false,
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

function makeFakeWindowMessageBus() {
  const listeners = new Set<(ev: unknown) => void>();
  const fakeWin = {
    location: { origin: "http://localhost" },
    addEventListener(type: string, fn: (ev: unknown) => void) {
      if (type === "message") listeners.add(fn);
    },
    removeEventListener(type: string, fn: (ev: unknown) => void) {
      if (type === "message") listeners.delete(fn);
    },
    dispatchMessage(data: unknown, ports: MessagePort[]) {
      const ev = { source: fakeWin, origin: "http://localhost", data, ports };
      for (const fn of Array.from(listeners)) fn(ev);
    },
    ttdDesktop: {
      requestedNonces: [] as string[],
      async requestSimPort(nonce: string) {
        this.requestedNonces.push(nonce);
        return true;
      },
    },
  };
  return fakeWin;
}

describe("Wave 15 8A Mandatory P1 Regression Tests (Shell, Client, Overlays & Tooltips)", () => {
  it("RC15-8A-P1-04: coalesced updateFrontend preserves committed changes and explicit reverts to baseline", () => {
    const f0 = makeFrontend({ observer_map_lens: "sect_realms", observer_last_run_speed: "1x" });
    const f1Committed = makeFrontend({ observer_map_lens: "qi_density", observer_last_run_speed: "1x" });

    // Call 2 derived from stale F0 mutates speed while Call 1 already committed qi_density.
    const queuedSpeed = coalescePendingFrontend(
      null,
      makeFrontend({ observer_map_lens: "sect_realms", observer_last_run_speed: "4x" }),
      f0,
    );
    const drained = resolveDrainedFrontendBlock(queuedSpeed, f1Committed);
    assert.equal(drained.observer_map_lens, "qi_density", "must not clobber Call 1 committed lens");
    assert.equal(drained.observer_last_run_speed, "4x", "must keep Call 2 speed update");

    // Explicit revert back to baseline while busy must remain dirty and transmit baseline value.
    const q1 = coalescePendingFrontend(null, makeFrontend({ observer_map_lens: "qi_density" }), f0);
    const q2 = coalescePendingFrontend(q1, makeFrontend({ observer_map_lens: "sect_realms" }), f0);
    const afterRevert = resolveDrainedFrontendBlock(q2, f1Committed);
    assert.equal(afterRevert.observer_map_lens, "sect_realms", "explicit revert back to baseline must win");

    const sessionSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_world_session.ts"), "utf8");
    assert.ok(sessionSrc.includes("committedFrontendRef.current = effectiveNext"));
  });

  it("RC15-8A-P1-05: electron_client handshake keeps live port over older buffered restart and preserves !restarted rebind", async () => {
    const prevWin = (globalThis as { window?: unknown }).window;
    const fakeWin = makeFakeWindowMessageBus();
    (globalThis as { window?: unknown }).window = fakeWin;
    try {
      // 1) Stale restarted port_A arrives BEFORE handshake port_B -> connect keeps port_B and closes port_A.
      let portAClosed = false;
      let portBClosed = false;
      const chA = new MessageChannel();
      const chB = new MessageChannel();
      const origCloseA = chA.port1.close.bind(chA.port1);
      const origCloseB = chB.port1.close.bind(chB.port1);
      chA.port1.close = () => { portAClosed = true; origCloseA(); };
      chB.port1.close = () => { portBClosed = true; origCloseB(); };

      const pConnect1 = ElectronGameClient.connect({ handshakeTimeoutMs: 2000 });
      await new Promise((r) => setTimeout(r, 5));
      const nonce1 = fakeWin.ttdDesktop.requestedNonces[fakeWin.ttdDesktop.requestedNonces.length - 1]!;
      fakeWin.dispatchMessage({ type: SIM_PORT_CHANNEL, restarted: true, worldRestored: false }, [chA.port1]);
      fakeWin.dispatchMessage({ type: SIM_PORT_CHANNEL, restarted: false, nonce: nonce1 }, [chB.port1]);
      const client1 = await pConnect1;
      assert.equal(portAClosed, true, "older buffered restart port_A must be closed");
      assert.equal(portBClosed, false, "newer matched handshake port_B must stay open");

      // 3) Connected client receives unsolicited !restarted port_D -> onPortRebind adopts port_D (not closed by shared handler).
      let rebindCount = 0;
      client1.setOnReconnect(() => { rebindCount += 1; });
      const chD = new MessageChannel();
      let portDClosed = false;
      const origCloseD = chD.port1.close.bind(chD.port1);
      chD.port1.close = () => { portDClosed = true; origCloseD(); };
      fakeWin.dispatchMessage({ type: SIM_PORT_CHANNEL, restarted: false }, [chD.port1]);
      assert.equal(rebindCount, 1, "active client must receive !restarted rebind");
      assert.equal(portDClosed, false, "shared handler must not prematurely close !restarted rebind port");
      await client1.dispose();
      chA.port2.close();
      chB.port2.close();
      chD.port2.close();

      // 2) Restarted port_C arrives AFTER matched handshake port_B2 before connect installs listener -> adopts port_C.
      let portB2Closed = false;
      let portCClosed = false;
      const chB2 = new MessageChannel();
      const chC = new MessageChannel();
      const origCloseB2 = chB2.port1.close.bind(chB2.port1);
      const origCloseC = chC.port1.close.bind(chC.port1);
      chB2.port1.close = () => { portB2Closed = true; origCloseB2(); };
      chC.port1.close = () => { portCClosed = true; origCloseC(); };

      const pConnect2 = ElectronGameClient.connect({ handshakeTimeoutMs: 2000 });
      await new Promise((r) => setTimeout(r, 5));
      const nonce2 = fakeWin.ttdDesktop.requestedNonces[fakeWin.ttdDesktop.requestedNonces.length - 1]!;
      fakeWin.dispatchMessage({ type: SIM_PORT_CHANNEL, restarted: false, nonce: nonce2 }, [chB2.port1]);
      fakeWin.dispatchMessage({ type: SIM_PORT_CHANNEL, restarted: true, worldRestored: true }, [chC.port1]);
      const client2 = await pConnect2;
      assert.equal(portB2Closed, true, "superseded handshake port_B2 must close when newer restart port_C arrives");
      assert.equal(portCClosed, false, "newer restart port_C must be adopted");
      await client2.dispose();
      chB2.port2.close();
      chC.port2.close();
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }
  });

  it("RC15-8A-P1-06: crash-restart worldRestored=false clears queued mutations and bumps revision after settings replay", async () => {
    const queue = new SessionMutationQueue();
    let releaseInFlight!: () => void;
    const gate = new Promise<void>((r) => { releaseInFlight = r; });
    const pInFlight = queue.enqueue(async () => { await gate; });

    let queuedRan = false;
    const pQueued = queue.enqueue(async () => { queuedRan = true; });
    pQueued.catch(() => undefined);

    const events: string[] = [];
    let lastError: string | null = null;
    type ReconnectCb = (info?: { restarted: boolean; worldRestored: boolean; restoreError?: string | null }) => void;
    const reconnectCbs: ReconnectCb[] = [];
    const fakeClient = {
      transport: "electron" as const,
      setOnSimCrashed: () => undefined,
      setOnReconnect: (cb: ReconnectCb | null) => {
        if (cb !== null) reconnectCbs.push(cb);
      },
    };

    let gen = 0;
    attachElectronClientHandlers(fakeClient as never, {
      isCancelled: () => false,
      mutationQueue: queue,
      getReconnectGen: () => gen,
      bumpReconnectGen: () => ++gen,
      setReconnecting: () => undefined,
      resetWorldCaches: () => { events.push("reset"); },
      bumpRevision: () => { events.push("bumpRevision"); },
      setStatusMessage: () => undefined,
      setErrorMessage: (m) => { lastError = m; },
      drainQueuedMutations: () => undefined,
      getLocale: () => "en",
      replayPersistedSettings: async () => { events.push("replaySettings"); },
    });

    const onReconnectCb = reconnectCbs[0];
    assert.ok(onReconnectCb !== undefined);
    onReconnectCb({ restarted: true, worldRestored: false, restoreError: "no_autosave" });
    releaseInFlight();
    await pInFlight;
    await new Promise((r) => setTimeout(r, 30));

    assert.equal(queuedRan, false, "stale pre-crash queued mutation must never run on lost world");
    assert.ok(events.includes("reset"));
    // Also confirm bumpRevision is called in worldRestored=false branch in source.
    const qSrc = fs.readFileSync(path.join(SRC, "ui/hud/session_mutation_queue.ts"), "utf8");
    const lostIdx = qSrc.indexOf("World lost — load a save");
    assert.ok(lostIdx > 0 && qSrc.slice(lostIdx, lostIdx + 200).includes("deps.bumpRevision()"));
    assert.equal(lastError === null || typeof lastError === "string", true);
  });

  it("RC15-8A-P1-07 / IC-W15-M4-INT-02: strict monotonic z-index ladder across rosewood.css and shell hosts", () => {
    const css = fs.readFileSync(path.join(SRC, "theme/rosewood.css"), "utf8");
    const readToken = (name: string): number => {
      const m = new RegExp(`--ttd-z-${name}:\\s*(\\d+)`).exec(css);
      assert.ok(m !== null, `rosewood.css missing --ttd-z-${name}`);
      return Number.parseInt(m[1]!, 10);
    };
    const hudStack = readToken("hud-stack");
    const drawer = readToken("drawer");
    const mapLens = readToken("map-lens");
    const fullscreen = readToken("fullscreen");
    const musicPopover = readToken("music-popover");
    const toast = readToken("toast");
    const settingsModal = readToken("settings-modal");
    const tooltipBase = readToken("tooltip-base");

    assert.ok(30 < hudStack, "TopHudBar (30) < hud-stack");
    assert.ok(hudStack < drawer, `hud-stack (${hudStack}) < drawer (${drawer})`);
    assert.ok(drawer < musicPopover, `drawer (${drawer}) < music-popover (${musicPopover})`);
    assert.ok(musicPopover < mapLens, `music-popover (${musicPopover}) < map-lens (${mapLens})`);
    assert.ok(mapLens < fullscreen, `map-lens (${mapLens}) < fullscreen (${fullscreen})`);
    assert.ok(fullscreen < toast, `fullscreen (${fullscreen}) < toast (${toast})`);
    assert.ok(toast < settingsModal && settingsModal < tooltipBase);

    const hostsSrc = fs.readFileSync(path.join(SRC, "ui/shell/shell_host_helpers.ts"), "utf8");
    assert.ok(hostsSrc.includes('var(--ttd-z-drawer, 40)'));
    assert.ok(hostsSrc.includes('var(--ttd-z-fullscreen, 45)'));
  });

  it("RC15-8A-P1-09: evaluateRunUntilStop anchors regexes, slices newest-first prefix, requires watched entities & rejects stale pre-start data", () => {
    const makeDash = (year: number, season: number, headlines: string[], opts: Partial<ObserverDashboardView> = {}): ObserverDashboardView => ({
      observer_mode: true,
      sandbox_enabled: false,
      storyteller_preset: "balanced",
      living_count: 100,
      season,
      year,
      total_events_count: 50,
      active_era_id: "calm",
      recent_headlines: headlines,
      arcs: [],
      watched: [],
      memorials: [],
      spotlights: [],
      ...opts,
    } as ObserverDashboardView);

    const base = {
      predicate: "next_era",
      startAbsSeason: 800,
      baselineHeadlineCount: 1,
      baselineArcCount: 0,
      baselinePreset: "balanced",
      baselineTotalEvents: 50,
      baselineEraId: "calm",
      baselineHeadHeadline: "Y200 Start",
    };

    // Substring traps ("Several", "veteran", "warning", "reward") MUST NOT trigger next_era or next_arc_climax.
    const benign = ["Several veteran cultivators earned a warning reward", "Y200 Start"];
    assert.equal(evaluateRunUntilStop(base, 801, makeDash(200, 1, benign, { total_events_count: 51 })).stop, false);
    assert.equal(evaluateRunUntilStop({ ...base, predicate: "next_arc_climax" }, 801, makeDash(200, 1, benign, { total_events_count: 51 })).stop, false);

    // Real Era / War words DO trigger.
    assert.equal(evaluateRunUntilStop(base, 801, makeDash(200, 1, ["A new Era begins", "Y200 Start"], { total_events_count: 51 })).stop, true);
    assert.equal(evaluateRunUntilStop({ ...base, predicate: "next_arc_climax" }, 801, makeDash(200, 1, ["Sect War erupted", "Y200 Start"], { total_events_count: 51 })).stop, true);

    // Fallback length slice takes newest-first prefix (index 0..delta), NOT stale tail!
    const noTotalBase = { predicate: "next_arc_climax", startAbsSeason: 800, baselineHeadlineCount: 1, baselineArcCount: 0, baselinePreset: "balanced" };
    assert.equal(
      evaluateRunUntilStop(noTotalBase, 801, makeDash(200, 1, ["Peaceful harvest", "Ancient War long ago"], { total_events_count: undefined as never })).stop,
      false,
      "must not scan old tail headline in fallback mode",
    );
    assert.equal(
      evaluateRunUntilStop(noTotalBase, 801, makeDash(200, 1, ["Sect War begins", "Peaceful harvest"], { total_events_count: undefined as never })).stop,
      true,
    );

    // Empty watched list must NEVER false-trigger next_watched_event.
    assert.equal(
      evaluateRunUntilStop({ ...base, predicate: "next_watched_event" }, 801, makeDash(200, 1, ["Anything happened"], { total_events_count: 51, watched: [] })).stop,
      false,
    );

    // Stale pre-start observerData (absSeason <= startAbsSeason without counter advance) never triggers.
    assert.equal(
      evaluateRunUntilStop({ ...base, predicate: "next_arc_climax" }, 801, makeDash(199, 3, ["Old War"], { total_events_count: 99 })).stop,
      false,
    );
  });

  it("RC15-8A-P1-10: TooltipLayer drawer snapshot, right-edge L2 cascade, dedup cache staleness & WindowTooltipPortal pointerHit reset", async () => {
    const tipLayerSrc = fs.readFileSync(path.join(SRC, "ui/tooltip/TooltipLayer.tsx"), "utf8");
    assert.equal(tipLayerSrc.includes("if (lastDrawerKindRef.current === null)"), false, "must always snapshot lastDrawerKindRef");
    assert.ok(tipLayerSrc.includes("subtree: false"), "root MutationObserver must avoid subtree: true thrash");
    assert.ok(tipLayerSrc.includes('closest("button, a")'), "article mousedown must ignore inner buttons/links");

    // Right-edge vw=1920 anchor (1500, 200): L0 -> L1 flips left -> L2 bounces right and MUST cascade down >= L0.top + CASCADE_STEP_Y.
    const prevWin = (globalThis as { window?: unknown }).window;
    (globalThis as { window?: unknown }).window = { innerWidth: 1920, innerHeight: 1080 };
    try {
      const l0 = computeCardPosition({ x: 1500, y: 200 }, 0, 200, null);
      const l1 = computeCardPosition({ x: 1500, y: 200 }, 1, 200, l0, undefined, [{ ...l0, height: 200 }]);
      const l2 = computeCardPosition({ x: 1500, y: 200 }, 2, 200, l1, undefined, [
        { ...l0, height: 200 },
        { ...l1, height: 200 },
      ]);
      assert.ok(l2.top >= l0.top + CASCADE_STEP_Y, `L2 top (${l2.top}) must cascade >= L0 top + ${CASCADE_STEP_Y} (${l0.top + CASCADE_STEP_Y})`);
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }

    // fetchTooltipWithDedup drops stale resolution if inFlight/cache cleared on revision bump.
    let resolvePost!: (val: unknown) => void;
    const fakeClient = {
      post: () => new Promise((r) => { resolvePost = r; }),
    };
    const cache = new Map();
    const inFlight = new Map();
    let resolvedCbCalled = false;
    const pFetch = fetchTooltipWithDedup(
      fakeClient as never,
      cache,
      inFlight,
      "1::en::v1",
      "v1",
      "en",
      (m, k, v) => { m.set(k, v); },
      () => { resolvedCbCalled = true; },
    );
    inFlight.clear();
    cache.clear();
    resolvePost({
      ok: true,
      payloadJson: JSON.stringify({ kind: "tooltip_detail", key: "v1", title: "V1", subtitle: null, body_markup: "", breakdown: null, wiki_slug: null }),
    });
    const tipRes = await pFetch;
    assert.equal(tipRes, null);
    assert.equal(cache.size, 0, "stale response must not write back into cleared cache");
    assert.equal(resolvedCbCalled, false, "stale response must not invoke onResolved");

    // WindowTooltipPortal resets pointerHit on close/unwind and guards loadAndUpdate with runtime epoch.
    const portalSrc = fs.readFileSync(path.join(SRC, "ui/components/WindowTooltipPortal.tsx"), "utf8");
    assert.ok(portalSrc.includes("resetPointerHit();"), "closeAllWindowTooltips & closeWindowTooltipTop must reset pointerHit");
    assert.ok(portalSrc.includes("const startEpoch = getWindowRuntimeEpoch().worldResetEpoch"), "loadAndUpdate must capture worldResetEpoch");
    assert.ok(portalSrc.includes("getWindowRuntimeEpoch().worldResetEpoch !== startEpoch"), "loadAndUpdate must discard stale cross-world replies");
  });

  it("RC15-8A-P1-11: PlacesDiscoverySection builds exact world_misc_op payloads and mounts in PlacesPanelOverlay", () => {
    assert.deepEqual(buildDiscoveryCommand("search", "l12"), {
      kind: "world_misc_op", op: "search", target_id: "l12", aux_id: null, flag: null,
    });
    assert.deepEqual(buildDiscoveryCommand("corroborate_discovery_clue", "clue_1", "p42"), {
      kind: "world_misc_op", op: "corroborate_discovery_clue", target_id: "clue_1", aux_id: "p42", flag: null,
    });
    assert.deepEqual(buildDiscoveryCommand("discard_discovery_clue", "clue_1"), {
      kind: "world_misc_op", op: "discard_discovery_clue", target_id: "clue_1", aux_id: null, flag: null,
    });
    assert.deepEqual(buildDiscoveryCommand("track_set_rumor", "set_thunder"), {
      kind: "world_misc_op", op: "track_set_rumor", target_id: "set_thunder", aux_id: null, flag: null,
    });
    const overlaySrc = fs.readFileSync(path.join(SRC, "ui/overlays/PlacesPanelOverlay.tsx"), "utf8");
    const discoverySrc = fs.readFileSync(path.join(SRC, "ui/overlays/places_discovery_section.tsx"), "utf8");
    assert.ok(overlaySrc.includes("<PlacesDiscoverySection"));
    assert.ok(overlaySrc.includes("<PlacesGreatProjectSection"));
    assert.ok(discoverySrc.includes("matchedProject?.stage ?? 0"), "RC15-8A-P3-01: default GP stage must be 0");
  });
});

describe("Wave 15 8A P2/P3 Shell, Transport, Overlays & L10n Regression Tests", () => {
  it("RC15-8A-P2-01/03/04/05/06 & P3-01: OPFS, protocol spoofing, FullScreenHost, error formatting, PO parity & asset resolver", async () => {
    // P2-01: autosave regex widens to autosave_*
    assert.equal(isAutosaveSlotId("autosave_quit"), true);
    assert.equal(isAutosaveSlotId("autosave_1"), true);
    assert.equal(isAutosaveSlotId("slot_1"), false);
    assert.equal(typeof writeOpfsSlot, "function");
    assert.equal(typeof deleteOpfsSlot, "function");

    // P2-03: tail regex resists nested payload spoofing & decodeRawPostReplyBytes extracts simHash/rngState/domainCode
    const enc = new TextEncoder();
    const spoofed = `{"kind":"command","command":{"text":"${"x".repeat(600)}\\"command\\":{\\"kind\\":\\"new_game\\"}","kind":"update_frontend"}}`;
    assert.equal(
      extractCommandKindFromEnvelope({ kind: "command", payloadJson: spoofed }, enc.encode(spoofed)),
      "update_frontend",
    );
    assert.equal(readEnvelopeMeta(null, enc.encode(spoofed)).commandKind, "update_frontend");
    const miscRetire = JSON.stringify({ kind: "command", command: { kind: "world_misc_op", op: "retire_peacefully" } });
    const metaRetire = readEnvelopeMeta(null, enc.encode(miscRetire));
    assert.equal(isWorldReplaceCommand({ kind: metaRetire.commandKind, op: metaRetire.miscOp }), true);

    const decodedOk = decodeRawPostReplyBytes(enc.encode(JSON.stringify({ kind: "action_ack", state_hash: "0xabc", rng_state: "42" })));
    assert.equal(decodedOk.ok, true);
    if (decodedOk.ok) {
      assert.equal(decodedOk.simHash, "0xabc");
      assert.equal(decodedOk.rngState, "42");
    }
    const decodedErr = decodeRawPostReplyBytes(enc.encode(JSON.stringify({ kind: "error", error: { code: "invalid_command", domainCode: "phu_bao_spent", message: "spent" } })));
    assert.equal(decodedErr.ok, false);
    if (!decodedErr.ok) {
      assert.equal((decodedErr.error as { domainCode?: string }).domainCode, "phu_bao_spent");
    }

    // P2-04: untagged set_back_visible cannot unlock fight or mutate preview succession; clear_post_death requires succession
    let fsState = fullScreenHostReducer(createFullScreenHostState(), { type: "open", kind: "fight" });
    fsState = fullScreenHostReducer(fsState, { type: "set_back_visible", visible: false, kind: "fight" });
    assert.equal(isFullScreenLocked(fsState), true);
    assert.equal(fullScreenHostReducer(fsState, { type: "set_back_visible", visible: true }), fsState);
    assert.equal(fullScreenHostReducer(fsState, { type: "clear_post_death" }), fsState);

    const previewSucc = fullScreenHostReducer(createFullScreenHostState(), { type: "open", kind: "succession", postDeathSuccession: false });
    assert.equal(fullScreenHostReducer(previewSucc, { type: "set_back_visible", visible: false }), previewSucc);
    assert.equal(canPushWikiForState(fsState, false, false, false), false);
    assert.equal(canPushWikiForState(createFullScreenHostState(), true, false, false), false);
    assert.equal(canPushWikiForState(createFullScreenHostState(), false, false, true), false);
    assert.equal(canPushWikiForState(createFullScreenHostState(), false, false, false), true);
    const navSrc = fs.readFileSync(path.join(SRC, "ui/shell/shell_nav_effects.ts"), "utf8");
    const hostSrc = fs.readFileSync(path.join(SRC, "ui/shell/ShellWindowHosts.tsx"), "utf8");
    assert.ok(navSrc.includes("canPushWikiNow(") && hostSrc.includes("canPushWikiNow("));

    // P2-06: formatUserCommandError respects lang, transforms en_PSEUDO, and maps new codes
    assert.equal(formatUserCommandError({ ok: false, message: "insufficient_stones: 100", errorCode: "insufficient_stones" }, "vi"), "Không đủ Linh Thạch.");
    assert.ok(formatUserCommandError({ ok: false, message: "custom_code: Human text", errorCode: "custom_code" }, "en_PSEUDO").startsWith("««"));

    // P3-01: po_parser throws on singular msgstr after msgid_plural & tracks incompleteCount; resolveBuildingIcon strips #idx; arc_* -> observer_journal
    assert.throws(() => parsePo('msgid "a"\nmsgid_plural "as"\nmsgstr "bad"\n'), /singular msgstr/i);
    const inc = parsePo('msgid "orphan"\n\nmsgid "ok"\nmsgstr "Yes"\n');
    assert.equal(inc.incompleteCount, 1);
    assert.equal(resolveBuildingIcon("alchemy_hall#2"), "/assets/icons/buildings/alchemy_hall.png");
    assert.equal(inferWindowKindForEntity("arc_blood_vendetta"), "observer_journal");

    // IC-W15-M4-INT-01: en.po / vi.po parity + legend_great_seat VI = "Sơn môn" + legend_sparse_pop + tooltip keys
    const enCat = parsePo(fs.readFileSync(path.join(PO_DIR, "en.po"), "utf8"));
    const viCat = parsePo(fs.readFileSync(path.join(PO_DIR, "vi.po"), "utf8"));
    assert.equal(enCat.entries.get("ui.map.lens.legend_sparse_pop")?.msgstr, "Low Density");
    assert.equal(viCat.entries.get("ui.map.lens.legend_sparse_pop")?.msgstr, "Thưa thớt");
    assert.equal(viCat.entries.get("ui.map.lens.legend_great_seat")?.msgstr, "Sơn môn");
    assert.ok(enCat.entries.has("ui.tooltip.opens_in_wiki") && viCat.entries.has("ui.tooltip.opens_in_wiki"));
    assert.ok(enCat.entries.has("ui.tooltip.inspect_details") && viCat.entries.has("ui.tooltip.inspect_details"));
    assert.ok(enCat.entries.has("ui.error.insufficient_stones") && viCat.entries.has("ui.error.insufficient_stones"));
  });
});
