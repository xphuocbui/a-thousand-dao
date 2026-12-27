/**
 * Wave 14 Sub-Lane `8A` Regression Test Suite (`57` RCs: ALL `10` mandatory P1s + P2/P3 coverage).
 *
 * Pure Node test runner (`node --test`), strict typing, pure LF, `<= 600` LOC.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) {
        return nextResolve(pathToFileURL(tsxCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const PO_DIR = path.resolve(HERE, "../../../../assets/l10n/ui");

const { SessionMutationQueue, replayPersistedSettingsToClient } = await import(
  "../src/ui/hud/session_mutation_queue.js"
);
const {
  buildHigherSurfaceSelector,
  isCoveredByHigherSurface,
  setRegisteredOverlayIds,
} = await import("../src/ui/input/input_guards.js");
const {
  createFullScreenHostState,
  fullScreenHostReducer,
  isFullScreenLocked,
} = await import("../src/ui/shell/full_screen_host.js");
const { evaluateRunUntilStop } = await import("../src/ui/overlays/hud_overlays_helpers.js");
const {
  MEMORY_SLOT_STORE,
  deleteOpfsSlot,
  listPersistedSlots,
  readOpfsSlot,
  writeOpfsSlot,
} = await import("../src/ui/overlays/game_menu_storage.js");
const {
  LOCAL_SETTINGS_STORAGE_KEY,
  buildSettingsReplayPatch,
  clampUiScale,
  detectOsLocale,
  extractRetreatWakePrefs,
  loadPersistedSettingsSync,
  savePersistedSettings,
} = await import("../src/ui/settings/settings_helpers.js");
const {
  decodeRawPostReplyBytes,
  extractCommandKindFromEnvelope,
  isWorldReplaceCommand,
} = await import("../src/client/port_protocol_helpers.js");
const { readEnvelopeMeta } = await import("../src/client/wasm_worker_helpers.js");
const { formatUserCommandError } = await import("../src/ui/components/window_runtime_helpers.js");
const {
  getWindowRuntimeEpoch,
  notifyWindowRuntimeRevision,
  resetWindowRuntimeState,
} = await import("../src/ui/components/window_runtime.js");
const { resolveBeastIcon, resolveItemIcon } = await import("../src/ui/components/asset_resolvers.js");
const { buildStructuredPin } = await import("../src/ui/shell/app_shell_helpers.js");
const { formatCultivationHud } = await import("../src/ui/hud/hud_format.js");
const { computeCardPosition } = await import("../src/ui/tooltip/tooltip_layout.js");
const { inferEventBannerId, isPendingModalPayload } = await import("../src/ui/overlays/event_modal_helpers.js");
const { GOD_TABS } = await import("../src/ui/overlays/god_mode_catalog.js");
const { L10nStore } = await import("../src/l10n/l10n.js");
const { parsePo } = await import("../src/l10n/po_parser.js");
const { trUiText } = await import("../src/l10n/ui_text.js");

function makeMemoryStorage(): Storage {
  const map = new Map<string, string>();
  return {
    get length() { return map.size; },
    clear() { map.clear(); },
    getItem(k: string) { return map.get(k) ?? null; },
    key(i: number) { return Array.from(map.keys())[i] ?? null; },
    removeItem(k: string) { map.delete(k); },
    setItem(k: string, v: string) { map.set(k, v); },
  };
}

describe("Wave 14 8A Mandatory P1 Regression Tests (RC8A-P1-01..10)", () => {
  it("RC8A-P1-01: mutation_queue_drains_coalesced_settings_and_frontend_after_inflight_command", async () => {
    const dispatched: string[] = [];
    let pendingSettings: { audio_music?: number } | null = null;
    let pendingFrontend: { lens?: string } | null = null;
    let releaseFirst!: () => void;
    const gate = new Promise<void>((r) => { releaseFirst = r; });

    const queue = new SessionMutationQueue();
    queue.setOnIdle(() => {
      assert.equal(queue.isRunning, false, "onIdle must run strictly after isRunning resets to false");
      if (pendingSettings !== null) {
        const s = pendingSettings;
        pendingSettings = null;
        void queue.enqueue(async () => { dispatched.push(`settings:${s.audio_music}`); });
        return;
      }
      if (pendingFrontend !== null) {
        const f = pendingFrontend;
        pendingFrontend = null;
        void queue.enqueue(async () => { dispatched.push(`frontend:${f.lens}`); });
      }
    });

    const p1 = queue.enqueue(async () => {
      dispatched.push("cmd:start");
      await gate;
      dispatched.push("cmd:end");
    });

    assert.equal(queue.isRunning, true);
    pendingSettings = { audio_music: 42 };
    pendingFrontend = { lens: "qi_density" };

    releaseFirst();
    await p1;
    await new Promise((r) => setTimeout(r, 20));
    assert.deepEqual(dispatched, ["cmd:start", "cmd:end", "settings:42", "frontend:qi_density"]);

    const sessionSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_world_session.ts"), "utf8");
    assert.ok(sessionSrc.includes("q.setOnIdle("), "use_world_session must wire queue.setOnIdle");
  });

  it("RC8A-P1-02: popover_escape_closes_popover_before_shell_hotkeys_and_respects_higher_modals", () => {
    setRegisteredOverlayIds(["material_picker", "god_mode", "observer_journal", "places_panel", "map_context"]);
    const selector = buildHigherSurfaceSelector();
    assert.equal(selector.includes("overlay-companion_picker"), false);
    assert.ok(selector.includes('[data-testid="overlay-material_picker"]'));
    assert.ok(selector.includes('[data-testid="overlay-god_mode"]'));
    assert.ok(selector.includes('[data-testid="overlay-observer_journal"]'));
    assert.ok(selector.includes('[data-testid="overlay-map_context"]'));

    const prevDoc = (globalThis as { document?: unknown }).document;
    try {
      (globalThis as { document?: unknown }).document = {
        querySelector(sel: string) {
          return sel.includes("overlay-material_picker") ? {} : null;
        },
      };
      assert.equal(isCoveredByHigherSurface(), true);
      (globalThis as { document?: unknown }).document = { querySelector: () => null };
      assert.equal(isCoveredByHigherSurface(), false);
    } finally {
      (globalThis as { document?: unknown }).document = prevDoc;
    }

    for (const rel of ["ui/shell/WindowIconRail.tsx", "ui/hud/AlertRow.tsx", "ui/hud/ObserverWatchlistPopover.tsx"]) {
      const src = fs.readFileSync(path.join(SRC, rel), "utf8");
      assert.ok(/addEventListener\(\s*["']keydown["'],\s*\w+,\s*\{\s*capture:\s*true\s*\}\)/.test(src), `${rel} capture Escape`);
      assert.ok(src.includes("isCoveredByHigherSurface()"), `${rel} checks isCoveredByHigherSurface()`);
      assert.ok(src.includes("isImeComposingEvent(ev)"), `${rel} checks isImeComposingEvent`);
    }
  });

  it("RC8A-P1-03: app_pauses_map_host_for_all_full_screen_routes", () => {
    const appSrc = fs.readFileSync(path.join(SRC, "App.tsx"), "utf8");
    assert.ok(appSrc.includes("mapHostRef.current?.setLoopPaused(fullScreenState.visible)"));
    assert.equal(appSrc.includes("opaqueNonWebglFullScreen"), false);
  });

  it("RC8A-P1-04: fight_unmount_sync_back_visible_cannot_unlock_post_death_succession", () => {
    let state = createFullScreenHostState();
    state = fullScreenHostReducer(state, {
      type: "open",
      kind: "succession",
      subject: "",
      postDeathSuccession: true,
    });
    assert.equal(isFullScreenLocked(state), true);

    const afterFight = fullScreenHostReducer(state, { type: "set_back_visible", visible: true, kind: "fight" });
    assert.equal(afterFight, state);
    assert.equal(isFullScreenLocked(afterFight), true);

    const afterUntagged = fullScreenHostReducer(state, { type: "set_back_visible", visible: true });
    assert.equal(afterUntagged, state);
    assert.equal(isFullScreenLocked(afterUntagged), true);

    const afterSelf = fullScreenHostReducer(state, { type: "set_back_visible", visible: true, kind: "succession" });
    assert.equal(isFullScreenLocked(afterSelf), false);

    const navSrc = fs.readFileSync(path.join(SRC, "ui/shell/shell_nav_effects.ts"), "utf8");
    const syncBlock = navSrc.slice(navSrc.indexOf("syncBackVisible:"), navSrc.indexOf("clearPostDeath:"));
    assert.ok(syncBlock.includes('{ type: "set_back_visible", visible, kind }'));
    assert.equal(syncBlock.includes("kind: fsRef.current.active?.kind"), false, "must not stamp active kind onto caller");
  });

  it("RC8A-P1-05: perk_picker_keyboard_arrows_move_focus_and_enter_activates_claim", () => {
    const src = fs.readFileSync(path.join(SRC, "ui/overlays/PerkPickerOverlay.tsx"), "utf8");
    assert.ok(src.includes("cardRefsMap.current.get(next.perk_id)?.focus()"), "arrows must move DOM focus to selected card");
    assert.ok(src.includes("if (ev.target !== ev.currentTarget) return;"), "card keydown must not intercept nested controls");
    assert.ok(src.includes('if (ev.key === "Enter" || ev.key === " ")') && src.includes("void handleCommit(offer.perk_id)"));
  });

  it("RC8A-P1-06: observer_run_until_diffs_newest_first_ring_using_total_events_count", () => {
    const makeDash = (totalEvents: number, headlines: string[], eraId = "calm") => ({
      observer_mode: true,
      sandbox_enabled: false,
      storyteller_preset: "balanced",
      living_count: 100,
      season: 0,
      year: 200,
      total_events_count: totalEvents,
      active_era_id: eraId,
      recent_headlines: headlines,
      arcs: [],
      watched: [],
      memorials: [],
      spotlights: [],
    }) as never;

    const baseline = {
      predicate: "next_arc_climax",
      startAbsSeason: 800,
      baselineHeadlineCount: 12,
      baselineArcCount: 0,
      baselinePreset: "balanced",
      baselineTotalEvents: 50,
      baselineEraId: "calm",
      baselineHeadHeadline: "Y200 Old event",
    };

    const full12 = Array.from({ length: 12 }, (_, i) => (i === 0 ? "Y201 Great Sect War erupts" : `Y200 Filler ${i}`));
    const stop = evaluateRunUntilStop(baseline, 801, makeDash(51, full12));
    assert.equal(stop.stop, true, "must detect newest-first prepended war headline");
    assert.equal(stop.reason, "matched");

    const stale12 = Array.from({ length: 12 }, (_, i) => (i === 11 ? "Y190 Ancient War" : `Y200 Calm ${i}`));
    assert.equal(evaluateRunUntilStop(baseline, 801, makeDash(50, stale12)).stop, false);

    const eraBaseline = { ...baseline, predicate: "next_era" };
    assert.equal(evaluateRunUntilStop(eraBaseline, 801, makeDash(50, stale12, "calamity_surge")).stop, true);
  });

  it("RC8A-P1-07: tooltip_layer_closes_when_sibling_window_host_drawer_changes_kind", () => {
    const src = fs.readFileSync(path.join(SRC, "ui/tooltip/TooltipLayer.tsx"), "utf8");
    assert.ok(src.includes('document.getElementById("root") ?? document.body'));
    assert.equal(src.includes("observer.observe(el, { childList: true"), false);
  });

  it("RC8A-P1-08: window_tooltip_portal_middle_click_locks_root_source_and_swallows_matching_event", () => {
    const src = fs.readFileSync(path.join(SRC, "ui/components/WindowTooltipPortal.tsx"), "utf8");
    assert.ok(src.includes("mountedOwners"), "must maintain ordered owner set");
    assert.ok(src.includes("if (mountedOwners.size === 0)"), "must clear pointerHit when last owner unmounts");
    assert.ok(src.includes("const sourceClickable ="));
    assert.ok(src.includes("chain.click(btn, pointerHit, sourceClickable)"));
    assert.ok(src.includes("ev.button !== 0 && ev.button !== 1"));
    assert.ok(src.includes('window.addEventListener("mouseup", onMouseUp, { capture: true, once: true })'));
    assert.ok(src.includes('const swallowEventType = ev.button === 1 ? "auxclick" : "click"'));
  });

  it("RC8A-P1-09: desktop_save_slots_never_shadowed_by_memory_store_and_autosave_not_overwritable", async () => {
    const diskBytes = new Map<string, Uint8Array>();
    const diskMeta = new Map<string, Record<string, unknown>>();
    const prevWin = (globalThis as { window?: unknown }).window;
    const prevStorage = (globalThis as { localStorage?: unknown }).localStorage;
    (globalThis as { localStorage?: unknown }).localStorage = makeMemoryStorage();

    MEMORY_SLOT_STORE.clear();
    MEMORY_SLOT_STORE.set("slot_1", {
      slot: {
        slot_id: "slot_1",
        label: "Stale Slot",
        year: 200,
        season: 0,
        seed: "1",
        byte_len: 9,
        schema_version: 2,
        is_autosave: false,
      },
      base64: btoa("STALE_MEM"),
    });

    let receivedBinary = false;
    (globalThis as { window?: unknown }).window = {
      ttdDesktop: {
        async listSaveSlots() { return Array.from(diskMeta.values()); },
        async readSaveSlot(id: string) { return diskBytes.get(id) ?? null; },
        async writeSaveSlot(id: string, bytes: Uint8Array | string, meta: Record<string, unknown>) {
          receivedBinary = bytes instanceof Uint8Array;
          diskBytes.set(id, bytes instanceof Uint8Array ? bytes : new TextEncoder().encode(bytes));
          diskMeta.set(id, meta);
          return { ok: true, error: null };
        },
        async deleteSaveSlot(id: string) {
          diskMeta.delete(id);
          return diskBytes.delete(id);
        },
      },
    };
    try {
      // Stale MEMORY_SLOT_STORE entry must NOT shadow Desktop IPC.
      assert.equal(await readOpfsSlot("slot_1"), null);
      assert.deepEqual(await listPersistedSlots(), []);

      // Writing on Desktop must pass Uint8Array (RC8A-P3-14) and round-trip cleanly.
      const wr = await writeOpfsSlot("slot_desktop", btoa("DESKTOP_BYTES"), {
        slot_id: "slot_desktop",
        label: "Desktop Save",
        year: 201,
        season: 1,
        seed: "42",
        byte_len: 13,
        schema_version: 2,
        is_autosave: false,
      });
      assert.equal(wr.ok, true);
      assert.equal(receivedBinary, true, "desktop.writeSaveSlot must receive Uint8Array");
      assert.equal(await readOpfsSlot("slot_desktop"), btoa("DESKTOP_BYTES"));
      const listed = await listPersistedSlots();
      assert.deepEqual(listed.map((s) => s.slot_id), ["slot_desktop"]);
      await deleteOpfsSlot("slot_desktop");
      assert.equal(await readOpfsSlot("slot_desktop"), null);
    } finally {
      MEMORY_SLOT_STORE.clear();
      (globalThis as { window?: unknown }).window = prevWin;
      (globalThis as { localStorage?: unknown }).localStorage = prevStorage;
    }

    const saveListSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GameMenuSaveList.tsx"), "utf8");
    assert.ok(saveListSrc.includes("isAutosaveSlotId(slot.slot_id)"));
    assert.ok(saveListSrc.includes("disabled={busy || !canSave || isAutosave}"));
    assert.ok(saveListSrc.includes('kind: "load"'));
    const titleSrc = fs.readFileSync(path.join(SRC, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    assert.ok(titleSrc.includes("confirmNewGame"));
  });

  it("RC8A-P1-10: settings_persist_to_localstorage_and_replay_on_reconnect_without_retreat_fields", async () => {
    const storage = makeMemoryStorage();
    const prevStorage = (globalThis as { localStorage?: unknown }).localStorage;
    const prevWin = (globalThis as { window?: unknown }).window;
    (globalThis as { localStorage?: unknown }).localStorage = storage;
    (globalThis as { window?: unknown }).window = {};
    try {
      await savePersistedSettings({
        locale: "vi",
        audio_master: 65,
        reduced_motion: true,
        ui_scale: 120,
        window_mode: "fullscreen",
      });
      assert.ok(storage.getItem(LOCAL_SETTINGS_STORAGE_KEY) !== null);
      const loaded = loadPersistedSettingsSync();
      assert.equal(loaded.found, true);
      assert.equal(loaded.data.locale, "vi");
      assert.equal(loaded.data.audio_master, 65);
      assert.equal(loaded.data.ui_scale, 120);

      const patch = buildSettingsReplayPatch(loaded);
      assert.equal(patch.locale, "vi");
      assert.equal(patch.audio_master, 65);
      assert.equal(Object.hasOwn(patch, "retreat_wake_on_event"), false);

      const posted: string[] = [];
      const fakeClient = {
        transport: "wasm-worker" as const,
        isDisposed: false,
        async post(env: { payloadJson?: string }) {
          posted.push(env.payloadJson ?? "");
          return {
            ok: true as const,
            revision: 1,
            simHash: "0",
            rngState: "0",
            payloadJson: JSON.stringify({ kind: "action_ack", message: "ok" }),
          };
        },
        async step() { throw new Error("unused"); },
        async dispose() {},
      };
      await replayPersistedSettingsToClient(fakeClient as never);
      assert.equal(posted.length, 1);
      assert.equal(posted[0]?.includes("retreat_wake"), false);
      assert.equal(posted[0]?.includes('"audio_master":65'), true);

      const r = extractRetreatWakePrefs({
        retreat_wake_on_event: false,
        retreat_wake_on_season_cap: false,
        retreat_max_seasons: 45,
      } as never);
      assert.deepEqual(r, { wake_on_event: false, wake_on_season_cap: false, max_seasons: 45 });
      assert.equal(clampUiScale(50), 75);
      assert.equal(clampUiScale(200), 150);
      assert.equal(detectOsLocale("vi-VN"), "vi");
      assert.equal(detectOsLocale("zh-CN"), "zh_CN");
      assert.equal(detectOsLocale("fr-FR"), "en");
    } finally {
      (globalThis as { localStorage?: unknown }).localStorage = prevStorage;
      (globalThis as { window?: unknown }).window = prevWin;
    }
  });
});

describe("Wave 14 8A Key P2/P3 & Shared Contract Regression Tests", () => {
  it("IC-W14-M4-INT-02 / IC-W14-M4-04: formatUserCommandError hides raw codes outside devMode and appends [code] in devMode", () => {
    const err = { ok: false, message: "insufficient_funds: need 100 LT", errorCode: "insufficient_funds" };
    assert.equal(formatUserCommandError(err, "en", false), "Insufficient Spirit Stones.");
    assert.equal(formatUserCommandError(err, "vi", false), "Không đủ Linh Thạch.");
    assert.equal(formatUserCommandError(err, "zh_CN", false), "灵石不足。");
    assert.equal(formatUserCommandError(err, "en", true), "Insufficient Spirit Stones. [insufficient_funds]");
    const unknown = { ok: false, message: "custom_slug: Human readable reason", errorCode: "custom_slug" };
    assert.equal(formatUserCommandError(unknown, "en", false), "Human readable reason");
  });

  it("IC-W14-M4-INT-05: getWindowRuntimeEpoch tracks revision and worldResetEpoch transitions", () => {
    const e0 = getWindowRuntimeEpoch();
    notifyWindowRuntimeRevision();
    const e1 = getWindowRuntimeEpoch();
    assert.equal(e1.revision, e0.revision + 1);
    assert.equal(e1.worldResetEpoch, e0.worldResetEpoch);
    resetWindowRuntimeState();
    const e2 = getWindowRuntimeEpoch();
    assert.equal(e2.worldResetEpoch, e1.worldResetEpoch + 1);
  });

  it("IC-W14-M3-02 / RC8A-P2-14 / RC8A-P3-11: world_misc_op replace, tail kind extraction, and raw replyBytes decoding", () => {
    assert.equal(isWorldReplaceCommand({ kind: "world_misc_op", op: "retire_peacefully" } as never), true);
    assert.equal(isWorldReplaceCommand({ kind: "world_misc_op", op: "end_playthrough" } as never), true);
    assert.equal(isWorldReplaceCommand({ kind: "world_misc_op", op: "travel" } as never), false);

    const enc = new TextEncoder();
    const tailJson = `{"kind":"command","command":{"blob":"${"a".repeat(20_000)}","kind":"import_godot_json"}}`;
    assert.equal(extractCommandKindFromEnvelope({ kind: "command", payloadJson: tailJson }, enc.encode(tailJson)), "import_godot_json");
    assert.equal(readEnvelopeMeta(null, enc.encode(tailJson)).commandKind, "import_godot_json");

    const okBytes = decodeRawPostReplyBytes(enc.encode(JSON.stringify({ kind: "action_ack", message: "Saved" })));
    assert.equal(okBytes.ok, true);
    const errBytes = decodeRawPostReplyBytes(enc.encode(JSON.stringify({ kind: "error", error: { code: "pin_cap", message: "Max pins" } })));
    assert.equal(errBytes.ok, false);
    if (!errBytes.ok) assert.equal(errBytes.error.code, "invalid_command");
  });

  it("RC8A-P2-15 / RC8A-P2-16 / RC8A-P2-20 / RC8A-P3-07 / RC8A-P3-12 / RC8A-P3-17: overlay, resolver, HUD & layout helpers", () => {
    assert.equal(isPendingModalPayload({ kind: "way_glimpse" } as never), true);
    assert.equal(isPendingModalPayload({ kind: "tribulation_reward" } as never), true);
    assert.equal(inferEventBannerId({ kind: "way_glimpse" } as never), "thien_dao_header");
    assert.equal(inferEventBannerId({ kind: "tribulation_reward" } as never), "tribulation_storm");

    const allOps = GOD_TABS.flatMap((t) => t.ops);
    const triggerArc = allOps.find((o) => o.op === "trigger_arc");
    assert.equal(triggerArc?.needsSecondary, true, "IC-W14-M4-02: trigger_arc exposes optional secondary_id");

    assert.equal(resolveItemIcon("earth_stone", "material").includes("item_art"), false);
    assert.equal(resolveBeastIcon("wild_horse").includes("beast_ho"), false);

    assert.equal(buildStructuredPin("S1").kind, "sect");
    assert.equal(buildStructuredPin("P5267").kind, "person");

    const hud = formatCultivationHud(
      { realm_idx: 2, level: 22, tu_vi: 50, stats: [] } as never,
      [{ id: "r2", name: "Core", stage_names: ["Early", "Mid", "Late"], levels: [20, 29], climb_total: 100, climb_growth: 0.5, base_rate: 5 }],
      "en",
    );
    assert.equal(hud.label.length > 0, true);
    assert.equal(Number.isFinite(hud.pct), true);

    const prevWin = (globalThis as { window?: unknown }).window;
    (globalThis as { window?: unknown }).window = { innerWidth: 1500, innerHeight: 900 };
    try {
      const flipped = computeCardPosition(
        { x: 1320, y: 200 },
        2,
        200,
        { left: 1180, top: 200 },
      );
      assert.ok(flipped.top >= 200 + 28, "depth >= 2 left-flip on wide viewport must cascade vertically");
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }
  });

  it("RC8A-P3-03 / RC8A-P3-05 / RC8A-P3-06 / IC-W14-M4-INT-04: l10n generation guard, PO parser hardening, and en/vi PO coverage", async () => {
    const store = new L10nStore({ enabledLocales: ["en", "zh_CN"] });
    let resolveLoad!: (src: string) => void;
    const inflight = store.loadLocale("en", () => new Promise<string>((r) => { resolveLoad = r; }));
    store.registerPoSource("en", 'msgid "k"\nmsgstr "NEW"\n');
    resolveLoad('msgid "k"\nmsgstr "STALE"\n');
    await inflight;
    assert.equal(store.t("k"), "NEW");

    assert.throws(() => parsePo('msgctxt "a"\nmsgctxt "b"\nmsgid "x"\nmsgstr "y"\n'), /duplicate msgctxt/i);
    const partial = parsePo('msgid "orphan_no_msgstr"\n\nmsgid "ok"\nmsgstr "Yes"\n');
    assert.equal(partial.entries.has("orphan_no_msgstr"), false);
    assert.equal(partial.entries.get("ok")?.msgstr, "Yes");

    assert.equal(trUiText("zh_CN", "constructor", "constructor"), "constructor");

    const enCat = parsePo(fs.readFileSync(path.join(PO_DIR, "en.po"), "utf8"));
    const viCat = parsePo(fs.readFileSync(path.join(PO_DIR, "vi.po"), "utf8"));
    for (const key of [
      "ui.map.lens.legend_lowland",
      "ui.map.lens.legend_highland",
      "ui.map.lens.legend_rivers_coast",
      "ui.map.lens.legend_calm_era",
      "ui.map.lens.legend_calamity_scarred",
      "ui.map.lens.legend_active_calamity",
      "ui.map.lens.legend_safe",
      "ui.map.lens.legend_neutral",
      "ui.map.lens.legend_modest",
      "ui.map.lens.legend_standard_land",
      "ui.map.bottom_bar.label",
      "ui.map.place_names_on_the_map",
      "ui.map.lens.calamity.label",
      "ui.map.context.claim_abode",
      "ui.error.insufficient_funds",
      "ui.error.no_phu_bao",
    ]) {
      assert.ok(enCat.entries.has(key), `en.po missing ${key}`);
      assert.ok(viCat.entries.has(key), `vi.po missing ${key}`);
    }
  });
});
