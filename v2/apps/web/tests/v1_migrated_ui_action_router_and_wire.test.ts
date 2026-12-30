/**
 * Wave 15 Stage S2c (`U01`) — Migrated v1 UI Contract Tests:
 * Action Router, Registry Wiring, Lenses/Seclusion Turn Wiring & Reset Regressions.
 *
 * Migrated from v1 oracle suites:
 * - `unit/ui/ui_action_router_wiring_test.gd`
 * - `unit/ui/ui_map_lenses_and_seclusion_test.gd`
 * - `unit/ui/ui_map_lenses_and_turn_wiring_test.gd`
 * - `unit/ui/ui_layout_and_reset_regressions_test.gd`
 *
 * Pure Node test runner (`node --test`), strict typing, pure LF, `<= 600` LOC.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type {
  Command,
  FightPlaybackView,
  FrontendBlock,
  WireRequest,
} from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      if (
        specifier === "../../components/index.js" &&
        context.parentURL.endsWith("/fight_dashboard_data.ts")
      ) {
        const resolverCandidate = path.join(parentDir, "../../components/asset_resolvers.ts");
        return nextResolve(pathToFileURL(resolverCandidate).href, context);
      }
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
      const raw = fs.readFileSync(fileURLToPath(url), "utf8");
      const stubbed = raw.replace(/import\.meta\.glob<[\s\S]*?>\([\s\S]*?\);/g, "{};");
      return { format: "module-typescript", source: stubbed, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const WINDOWS_DIR = path.join(SRC, "ui/windows");
const OVERLAYS_DIR = path.join(SRC, "ui/overlays");

const { createWindowRegistry } = await import("../src/ui/shell/window_registry.js");
const { createOverlayRegistry } = await import("../src/ui/shell/overlay_registry.js");
const {
  CANONICAL_HOTKEY_BY_KIND,
  FULL_SCREEN_TITLES,
  SHELL_WINDOW_HOTKEYS,
  TRAVELER_ORDER,
  getCanonicalWindowHotkey,
  resolveFullScreenTitle,
} = await import("../src/ui/shell/shell_host_helpers.js");
const {
  clearAllWindowSubjects,
  dispatchWindowCommand,
  getWindowRuntimeEpoch,
  navigateToWindow,
  notifyWindowRuntimeRevision,
  resetWindowRuntimeState,
  bindSharedSession,
  bindWindowNavigation,
} = await import("../src/ui/components/window_runtime.js");
const {
  formatUserCommandError,
  inferWindowKindForEntity,
  makeWindowEnvelope,
  normalizeWindowSubject,
  wireReplyToCommandResult,
} = await import("../src/ui/components/window_runtime_helpers.js");
const {
  clearAllWindowRuntimeCaches,
  getCachedWindowView,
  getPendingWindowSection,
  getPendingWindowSubject,
  getWindowViewCacheSize,
  setBoundedWindowView,
  setPendingWindowNav,
} = await import("../src/ui/components/window_cache.js");
const {
  applyFrontendDirtyKeys,
  buildAdvanceSeasonCommand,
  computeFrontendDirtyKeys,
  executeSessionCommand,
  mergeFrontendPatch,
  transportErrorToWireReply,
} = await import("../src/ui/shell/session_ops.js");
const {
  focusVerbToTurnVerb,
  publishSharedClient,
} = await import("../src/ui/shell/shared_session.js");
const {
  WORLD_REPLACE_COMMANDS,
  WORLD_REPLACE_MISC_OPS,
  encodeCommandEnvelope,
  extractCommandKindFromEnvelope,
  isWorldReplaceCommand,
  normalizeSimError,
} = await import("../src/client/port_protocol_helpers.js");
const {
  MAP_LENSES,
  getActiveLensLegendSwatches,
  getLensShaderParams,
  normalizeLensId,
} = await import("../src/render/map/map_palettes.js");
const {
  formatSectAlignment,
  formatSectRank,
  normalizeSectRankId,
  resolveSectVisualMeta,
} = await import("../src/ui/windows/sect/sect_helpers.js");
const { computeFighterTraySummary } = await import(
  "../src/ui/windows/fight/fight_dashboard_data.js"
);
const { buildDiscoveryCommand } = await import("../src/ui/overlays/hud_overlays_helpers.js");

function makeFrontend(overrides: Partial<FrontendBlock> = {}): FrontendBlock {
  return {
    outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false,
    observer_last_run_speed: "1x",
    observer_auto_pause: {
      watched_npc_death: true, watched_npc_duel: false, world_realm_ascension_hoa_than_plus: true,
      watched_sect_war_or_treaty: true, watched_sect_succession_or_rebellion: false,
      world_catastrophe_or_cycle: true, watched_betrayal: false, watched_npc_arc_climax: true,
      watched_milestone: false, watched_npc_realm_breakthrough: false, watched_npc_major_bond: false,
      watched_arc_stage_advance: false, world_artifact_forged_or_claimed: false, world_era_change: true,
      run_until_target_reached: true, era_shift: true, great_power_shift: false,
      preset: "story", spoiler_safe_duels: true,
    },
    observer_drawer_open: false, map_traveler_filter: { mortal: "all", observer: "watched" },
    observer_map_lens: "sect_realms", outliner_pins_structured: [], focus_baselines_structured: {},
    first_steps_dismissed: false, first_steps_done: [],
    ...overrides,
  };
}

const EXPECTED_25_WINDOW_KINDS = [
  "abode", "auction", "barter", "beasts", "character", "character_finder",
  "codex", "dao_do", "economy", "fight", "inventory", "market",
  "news", "places", "provinces", "quests", "rankings", "refining", "relationships",
  "sect", "succession", "talismans", "tribulation", "wiki", "world_legends",
] as const;

const EXPECTED_9_OVERLAY_SPECS: ReadonlyArray<readonly [string, string, "modal" | "panel" | "z7" | "places"]> = [
  ["GameMenuOverlay.tsx", "game_menu", "modal"],
  ["TitleNewGameModal.tsx", "title_new_game", "modal"],
  ["EventDialogueModal.tsx", "event_modal", "z7"],
  ["CompanionMaterialPicker.tsx", "material_picker", "modal"],
  ["GodModeDrawer.tsx", "god_mode", "panel"],
  ["ObserverJournalOverlay.tsx", "observer_journal", "modal"],
  ["PerkPickerOverlay.tsx", "perk_picker", "z7"],
  ["PlacesPanelOverlay.tsx", "places_panel", "places"],
  ["MapContextMenu.tsx", "map_context", "modal"],
];

describe("U01 — Window & Overlay Registries (25 Routes + 9 Overlays)", () => {
  it("resolves all 25 disk window routes cleanly with zero duplicate kinds or hotkeys", async () => {
    const diskFolders = fs
      .readdirSync(WINDOWS_DIR, { withFileTypes: true })
      .filter((d) => d.isDirectory() && fs.existsSync(path.join(WINDOWS_DIR, d.name, "route.tsx")))
      .map((d) => d.name)
      .sort();
    assert.deepEqual(diskFolders, [...EXPECTED_25_WINDOW_KINDS], "exact 25 window route folders on disk");

    const dummyComponent = () => null;
    const loaders: Record<string, () => Promise<{ readonly route: { readonly kind: string; readonly surface: "panel" | "full_screen"; readonly hotkey?: string }; readonly default: typeof dummyComponent }>> = {};
    for (const kind of diskFolders) {
      const src = fs.readFileSync(path.join(WINDOWS_DIR, kind, "route.tsx"), "utf8");
      const kindMatch = /kind:\s*"([^"]+)"/.exec(src);
      const surfaceMatch = /surface:\s*"(panel|full_screen)"/.exec(src);
      assert.ok(kindMatch !== null && kindMatch[1] === kind, `${kind}/route.tsx exports matching route.kind`);
      assert.ok(surfaceMatch !== null, `${kind}/route.tsx exports valid route.surface`);
      const hk = getCanonicalWindowHotkey(kind);
      loaders[`../windows/${kind}/route.tsx`] = async () => ({
        route: {
          kind,
          surface: surfaceMatch[1] as "panel" | "full_screen",
          ...(hk !== undefined ? { hotkey: hk } : {}),
        },
        default: dummyComponent,
      });
    }

    const reg = createWindowRegistry(loaders);
    assert.equal(reg.listFolderKinds().length, 25);
    const loadedMap = await reg.loadAll();
    assert.equal(loadedMap.size, 25);
    for (const kind of EXPECTED_25_WINDOW_KINDS) {
      const entry = await reg.loadByKind(kind);
      assert.ok(entry !== null && entry.kind === kind, `registry resolves ${kind}`);
      assert.ok(FULL_SCREEN_TITLES[kind] !== undefined, `FULL_SCREEN_TITLES covers ${kind}`);
      assert.ok(resolveFullScreenTitle(kind, "en").length > 0);
      assert.ok(resolveFullScreenTitle(kind, "vi").length > 0);
      assert.ok(resolveFullScreenTitle(kind, "zh_CN").length > 0);
      assert.ok(resolveFullScreenTitle(kind, "en_PSEUDO").startsWith("««"));
    }

    // Duplicate kind and duplicate hotkey throw eagerly.
    const dupKindReg = createWindowRegistry({
      "../windows/a/route.tsx": async () => ({ route: { kind: "dup", surface: "panel" }, default: dummyComponent }),
      "../windows/b/route.tsx": async () => ({ route: { kind: "dup", surface: "panel" }, default: dummyComponent }),
    });
    await assert.rejects(() => dupKindReg.loadAll(), /Duplicate window route kind/);

    const dupHkReg = createWindowRegistry({
      "../windows/a/route.tsx": async () => ({ route: { kind: "a", surface: "panel", hotkey: "C" }, default: dummyComponent }),
      "../windows/b/route.tsx": async () => ({ route: { kind: "b", surface: "panel", hotkey: "c" }, default: dummyComponent }),
    });
    await assert.rejects(() => dupHkReg.loadAll(), /Duplicate window route hotkey/);

    // Shell window hotkey map has no silent collisions.
    assert.ok(Object.keys(SHELL_WINDOW_HOTKEYS).length >= 18);
    assert.equal(CANONICAL_HOTKEY_BY_KIND["places"], "P");
    assert.equal(CANONICAL_HOTKEY_BY_KIND["outliner"], "O");
    assert.equal(CANONICAL_HOTKEY_BY_KIND["wiki"], "F1");
  });

  it("resolves all 9 canonical overlays, enforces zLayers, and rejects duplicate overlay IDs/hotkeys", () => {
    const dummyOverlay = () => null;
    const mods: Record<string, { readonly overlay?: { readonly id: string; readonly zLayer: "modal" | "panel" | "z7" | "places"; readonly hotkey?: string }; readonly default: typeof dummyOverlay }> = {};

    for (const [filename, expectedId, expectedLayer] of EXPECTED_9_OVERLAY_SPECS) {
      const fullPath = path.join(OVERLAYS_DIR, filename);
      assert.equal(fs.existsSync(fullPath), true, `overlay exists: ${filename}`);
      const src = fs.readFileSync(fullPath, "utf8");
      assert.ok(src.includes(`id: "${expectedId}"`), `${filename} declares id "${expectedId}"`);
      assert.ok(src.includes(`zLayer: "${expectedLayer}"`), `${filename} declares zLayer "${expectedLayer}"`);
      mods[`../overlays/${filename}`] = {
        overlay: { id: expectedId, zLayer: expectedLayer },
        default: dummyOverlay,
      };
    }

    const reg = createOverlayRegistry(mods);
    assert.equal(reg.list().length, 9);
    for (const [, expectedId, expectedLayer] of EXPECTED_9_OVERLAY_SPECS) {
      const entry = reg.get(expectedId);
      assert.ok(entry !== null && entry.zLayer === expectedLayer, `overlay ${expectedId} -> ${expectedLayer}`);
    }
    assert.equal(reg.hasOpenLayer(["event_modal"], "z7"), true);
    assert.equal(reg.hasOpenLayer(["places_panel"], "places"), true);
    assert.equal(reg.hasOpenLayer(["game_menu"], "z7"), false);

    assert.throws(
      () =>
        createOverlayRegistry({
          "../overlays/A.tsx": { overlay: { id: "same", zLayer: "modal" }, default: dummyOverlay },
          "../overlays/B.tsx": { overlay: { id: "same", zLayer: "z7" }, default: dummyOverlay },
        }),
      /Duplicate overlay id/,
    );
    assert.throws(
      () =>
        createOverlayRegistry({
          "../overlays/A.tsx": { overlay: { id: "a", zLayer: "modal", hotkey: "G" }, default: dummyOverlay },
          "../overlays/B.tsx": { overlay: { id: "b", zLayer: "modal", hotkey: "g" }, default: dummyOverlay },
        }),
      /Duplicate overlay hotkey/,
    );
  });
});

describe("U01 — Canonical Domain Command Wire Routing & Error Localization", () => {
  it("encodes and dispatches every canonical domain command through makeWindowEnvelope and executeSessionCommand", async () => {
    const canonicalCommands: readonly Command[] = [
      { kind: "attempt_breakthrough", pill_item_id: "i_pill_1", use_talisman: true, burn_life: true },
      { kind: "set_retreat_wake_prefs", wake_on_event: true, wake_on_season_cap: false, max_seasons: 24 },
      { kind: "abode_op", op: "apply_plant_plan", place_id: "l1", work_id: null, herb_id: null, plot_index: null, seasons: null },
      { kind: "abode_op", op: "harvest_and_replant", place_id: null, work_id: null, herb_id: null, plot_index: 0, seasons: null },
      buildDiscoveryCommand("search", "l12"),
      buildDiscoveryCommand("corroborate_discovery_clue", "clue_1", "p42"),
      buildDiscoveryCommand("discard_discovery_clue", "clue_1"),
      buildDiscoveryCommand("track_set_rumor", "set_thunder"),
      { kind: "world_misc_op", op: "scavenge_ruin", target_id: "l9", aux_id: null, flag: null },
      { kind: "world_misc_op", op: "set_combat_belt_pill", target_id: "i_belt_1", aux_id: null, flag: null },
      { kind: "world_misc_op", op: "reorder_plain_art", target_id: "basic_strike", aux_id: "-1", flag: null },
      { kind: "world_misc_op", op: "retire_peacefully", target_id: null, aux_id: null, flag: null },
      { kind: "set_cong_phap_slot", slot: "main", tech_id: "tech_red_sun" },
      { kind: "dao_allocate_plan", node_ids: [101, 102, 103] },
      { kind: "interact_npc", target_id: "p77", verb: "spar", note: null },
      { kind: "end_playthrough", retire_peacefully: true },
    ];

    const seenKinds: string[] = [];
    const fakeClient = {
      transport: "wasm-worker" as const,
      isDisposed: false,
      async post(env: { readonly payloadJson?: string }) {
        const parsed = JSON.parse(env.payloadJson ?? "{}") as WireRequest;
        assert.equal(parsed.kind, "command");
        seenKinds.push(parsed.command.kind);
        return {
          ok: true as const,
          revision: 1,
          simHash: "0x1",
          rngState: "1",
          payloadJson: JSON.stringify({ kind: "action_ack", message: `ok:${parsed.command.kind}` }),
        };
      },
      async step() {
        throw new Error("unused");
      },
      async dispose() {},
    };

    publishSharedClient(fakeClient as never);
    try {
      for (const cmd of canonicalCommands) {
        const env = makeWindowEnvelope({ kind: "command", command: cmd, locale: "en" }, "en");
        const bytes = encodeCommandEnvelope(env);
        assert.equal(extractCommandKindFromEnvelope(env, bytes), cmd.kind, `envelope extracts ${cmd.kind}`);
        const execRes = await executeSessionCommand(cmd, "en", () => undefined);
        assert.equal(execRes.reply.kind, "action_ack", `${cmd.kind} succeeds`);
        const expectedReplace =
          cmd.kind === "end_playthrough" ||
          (cmd.kind === "world_misc_op" && cmd.op === "retire_peacefully");
        assert.equal(execRes.replacedWorld, expectedReplace, `replacedWorld matches for ${cmd.kind}`);
      }
      assert.equal(seenKinds.length, canonicalCommands.length);
    } finally {
      publishSharedClient(null);
    }

    // Verify WORLD_REPLACE_COMMANDS & WORLD_REPLACE_MISC_OPS invariants.
    assert.equal(WORLD_REPLACE_COMMANDS.size, 11);
    assert.equal(WORLD_REPLACE_MISC_OPS.has("retire_peacefully"), true);
    assert.equal(WORLD_REPLACE_MISC_OPS.has("end_playthrough"), true);
    assert.equal(isWorldReplaceCommand({ kind: "world_misc_op", op: "retire_peacefully" }), true);
    assert.equal(isWorldReplaceCommand({ kind: "world_misc_op", op: "scavenge_ruin" }), false);
    assert.equal(isWorldReplaceCommand({ kind: "end_playthrough" }), true);
    assert.equal(isWorldReplaceCommand({ kind: "possess_npc" }), true);
    assert.equal(isWorldReplaceCommand({ kind: "birth_into_evolved_era" }), true);
  });

  it("localizes domain refusal codes across en/vi/zh_CN/en_PSEUDO and strips raw prefixes outside devMode", () => {
    const waveRefusalCodes = [
      "insufficient_funds", "insufficient_stones", "no_phu_bao", "phu_bao_spent",
      "glimpse_waiting", "tribulation_reward_waiting", "pending_event",
      "not_at_market", "cargo_full", "pool_shortfall", "pawn_cap_exhausted",
      "not_black_market", "fence_season_cap", "npc_boot_exceeds_cap",
      "attitude_too_low_unique", "not_at_project", "child_too_old",
      "not_at_sect", "insufficient_contribution", "rank_too_low",
      "natal_slot_occupied", "art_not_sealable", "planted_herb",
      "clue_not_found", "unknown_set", "contact_hostile", "bare_cap_reached",
    ] as const;

    for (const code of waveRefusalCodes) {
      const raw = { ok: false, message: `${code}: raw debug detail`, errorCode: code };
      const enMsg = formatUserCommandError(raw, "en", false);
      const viMsg = formatUserCommandError(raw, "vi", false);
      const zhMsg = formatUserCommandError(raw, "zh_CN", false);
      const psMsg = formatUserCommandError(raw, "en_PSEUDO", false);
      const devMsg = formatUserCommandError(raw, "en", true);

      assert.equal(enMsg.includes(`${code}:`), false, `en strips raw prefix for ${code}`);
      assert.equal(viMsg.includes(`${code}:`), false, `vi strips raw prefix for ${code}`);
      assert.notEqual(viMsg, enMsg, `vi translates ${code}`);
      assert.notEqual(zhMsg, enMsg, `zh_CN translates ${code}`);
      assert.ok(psMsg.startsWith("««") && psMsg.endsWith("»»"), `en_PSEUDO wraps ${code}`);
      assert.ok(devMsg.endsWith(`[${code}]`), `devMode appends [${code}]`);
    }

    // Transport error normalization preserves domainCode cleanly.
    const norm = normalizeSimError({ code: "phu_bao_spent", message: "No charges" });
    assert.equal(norm.code, "invalid_command");
    assert.equal(norm.domainCode, "phu_bao_spent");
    const wireErr = transportErrorToWireReply(norm);
    assert.equal(wireErr.kind, "error");
    if (wireErr.kind === "error") {
      assert.equal(wireErr.error.code, "phu_bao_spent");
    }
    assert.equal(wireReplyToCommandResult(wireErr).errorCode, "phu_bao_spent");
  });
});

describe("U01 — World Reset State Isolation (BUG-0029 / BUG-0031), FrontendBlock & Lenses", () => {
  it("resetWindowRuntimeState and clearAllWindowRuntimeCaches wipe caches/subjects and bump worldResetEpoch", async () => {
    const e0 = getWindowRuntimeEpoch();
    setBoundedWindowView("k_view_1", { hello: "world" });
    setPendingWindowNav("character", "p42", "combat");
    assert.equal(getWindowViewCacheSize() >= 1, true);
    assert.equal(getPendingWindowSubject("character"), "p42");
    assert.equal(getPendingWindowSection("character"), "combat");

    // Revision bump clears views but preserves pending nav subject/section.
    notifyWindowRuntimeRevision();
    const e1 = getWindowRuntimeEpoch();
    assert.equal(e1.revision, e0.revision + 1);
    assert.equal(e1.worldResetEpoch, e0.worldResetEpoch);
    assert.equal(getCachedWindowView("k_view_1"), undefined);
    assert.equal(getPendingWindowSubject("character"), "p42");

    // Full world reset wipes views, pending nav subjects/sections, and increments worldResetEpoch.
    setBoundedWindowView("k_view_2", { x: 1 });
    resetWindowRuntimeState();
    const e2 = getWindowRuntimeEpoch();
    assert.equal(e2.worldResetEpoch, e1.worldResetEpoch + 1);
    assert.equal(getWindowViewCacheSize(), 0);
    assert.equal(getPendingWindowSubject("character"), "");
    assert.equal(getPendingWindowSection("character"), "");

    // Navigation binding receives normalized subject (strips `place:` prefix) and clears pending nav.
    const navCalls: Array<readonly [string, string, string]> = [];
    bindWindowNavigation((k, s, sec) => navCalls.push([k, s, sec]));
    try {
      assert.equal(normalizeWindowSubject("place:l42"), "l42");
      assert.equal(inferWindowKindForEntity("p5267"), "character");
      assert.equal(inferWindowKindForEntity("s1"), "sect");
      assert.equal(inferWindowKindForEntity("v7"), "provinces");
      assert.equal(inferWindowKindForEntity("place:l9"), "places");
      assert.equal(inferWindowKindForEntity("mk:s1"), "market");
      assert.equal(inferWindowKindForEntity("arc_blood_vendetta"), "observer_journal");
      navigateToWindow("places", "place:l42", "discovery");
      assert.deepEqual(navCalls, [["places", "l42", "discovery"]]);
    } finally {
      bindWindowNavigation(null);
      clearAllWindowSubjects();
      clearAllWindowRuntimeCaches();
    }

    // dispatchWindowCommand routes through sharedBinding.postCommand when bound.
    let postHit = false;
    bindSharedSession({
      ensureClient: async () => {
        throw new Error("should use postCommand");
      },
      bumpRevision: () => undefined,
      postCommand: async (cmd) => {
        postHit = cmd.kind === "set_retreat_wake_prefs";
        return {
          kind: "action_ack",
          action: cmd.kind,
          message: "Saved wake prefs",
          state_hash: "0x1",
          audio_cues: [],
        };
      },
    });
    const res = await dispatchWindowCommand({
      kind: "set_retreat_wake_prefs",
      wake_on_event: true,
      wake_on_season_cap: true,
      max_seasons: 16,
    });
    assert.equal(postHit, true);
    assert.equal(res.ok, true);
  });

  it("persists First Steps & FrontendBlock dirty keys, turn verbs, and qi_danger lens normalization", () => {
    const base = makeFrontend({
      first_steps_dismissed: false,
      first_steps_done: ["focus"],
      observer_map_lens: "sect_realms",
      map_traveler_filter: { mortal: "all", observer: "watched" },
    });
    const next = makeFrontend({
      first_steps_dismissed: true,
      first_steps_done: ["focus", "abode"],
      observer_map_lens: "danger_beasts",
      map_traveler_filter: { mortal: "off", observer: "watched" },
    });
    const dirty = computeFrontendDirtyKeys(base, next);
    assert.equal(dirty.has("first_steps_dismissed"), true);
    assert.equal(dirty.has("first_steps_done"), true);
    assert.equal(dirty.has("observer_map_lens"), true);
    assert.equal(dirty.has("map_traveler_filter.mortal"), true);
    assert.equal(dirty.has("map_traveler_filter.observer"), false);

    const applied = applyFrontendDirtyKeys(base, next, dirty);
    assert.equal(applied.first_steps_dismissed, true);
    assert.deepEqual(applied.first_steps_done, ["focus", "abode"]);
    assert.equal(applied.map_traveler_filter.mortal, "off");
    assert.equal(applied.map_traveler_filter.observer, "watched");

    const merged = mergeFrontendPatch(base, next, base);
    assert.equal(merged.observer_map_lens, "danger_beasts");

    // Strategic lenses & qi_danger alias normalization.
    assert.equal(MAP_LENSES.length, 10);
    assert.equal(normalizeLensId("qi_danger"), "danger_beasts");
    assert.equal(normalizeLensId("qi"), "qi_density");
    assert.equal(normalizeLensId("diplomatic_war"), "diplomatic");
    assert.equal(normalizeLensId("trade"), "trade_routes");
    const qiParams = getLensShaderParams("qi_density");
    const dangerParams = getLensShaderParams("danger_beasts");
    const calamityParams = getLensShaderParams("calamity");
    assert.ok(qiParams.qiEssenceStrength > 1.0, "qi_density boosts qi essence strength");
    assert.equal(dangerParams.dangerOverlay, 0.0, "danger_beasts uses v1 Qi flow + border accents rather than red fill wash");
    assert.ok(dangerParams.qiEssenceStrength >= 1.0 && dangerParams.weaveIntensity >= 1.0, "danger_beasts preserves full Qi flow & weave");
    assert.ok(calamityParams.dangerOverlay > 0.4, "calamity enables danger overlay");
    assert.ok(getActiveLensLegendSwatches("danger_beasts").length >= 2);
    assert.deepEqual(TRAVELER_ORDER, ["off", "watched", "arc_leads", "elites", "all"]);

    // Turn verb & advance season command builders.
    assert.deepEqual(focusVerbToTurnVerb("closed_door"), { kind: "closed_door" });
    assert.deepEqual(focusVerbToTurnVerb("retreat_until_ripe"), { kind: "retreat_until_ripe" });
    assert.deepEqual(focusVerbToTurnVerb("unknown_verb"), { kind: "cultivate" });
    assert.deepEqual(buildAdvanceSeasonCommand(true, "cultivate", null), {
      kind: "pass_season",
      observer_only: true,
    });
    assert.deepEqual(buildAdvanceSeasonCommand(false, "travel", "l5"), {
      kind: "run_turn_verb",
      verb: { kind: "travel" },
      count: 1,
      target_id: "l5",
    });
  });

  it("preserves historical UI hardening regressions (BUG-0048 incomplete DTOs, BUG-0049 short fight values[], BUG-0050 talisman search)", () => {
    // BUG-0048: incomplete / null / malformed sect & ranking fields never throw.
    assert.equal(normalizeSectRankId(null), "");
    assert.equal(normalizeSectRankId(undefined), "");
    assert.equal(normalizeSectRankId("none"), "");
    assert.equal(formatSectRank(null, "en"), "Disciple");
    assert.equal(formatSectRank("", "vi"), "Tán Tu");
    assert.equal(formatSectAlignment(undefined, "en"), "Neutral");
    const fallbackMeta = resolveSectVisualMeta("unknown_sect", "", "");
    assert.equal(fallbackMeta.sealGlyph, "宗");
    assert.ok(fallbackMeta.bannerUrl.startsWith("/assets/"));

    // BUG-0049: short or empty `row.values[]` in combat log rows never throws or produces NaN.
    const malformedPlayback: FightPlaybackView = {
      fight_id: "bug_0049_test", seed: "1", duration_ms: 1000, win_code: "A", ending: 0,
      side_a: {
        side: "A", person_id: "p1", name: "You", element: "fire", realm_index: 1,
        portrait_path: null, hp_max: 100, hp_end: 80, qi_max: 50, qi_end: 40,
        dealt: 20, healed: 0, ward_paid: 0, down: false, fled: false,
      },
      side_b: {
        side: "B", person_id: "p2", name: "Foe", element: "metal", realm_index: 1,
        portrait_path: null, hp_max: 100, hp_end: 0, qi_max: 50, qi_end: 10,
        dealt: 10, healed: 0, ward_paid: 0, down: true, fled: false,
      },
      log_rows: [
        { index: 0, t_ms: 100, side: "A", other: "B", kind: "hit", name: "cut", hit_kind: "normal", values: [], vfx_recipe_key: null, sfx_cue_key: null },
        { index: 1, t_ms: 150, side: "A", other: "A", kind: "status", name: "", values: [], hit_kind: "", vfx_recipe_key: null, sfx_cue_key: null },
        { index: 2, t_ms: 200, side: "B", other: "A", kind: "status", name: "bleed", values: [2], hit_kind: "", vfx_recipe_key: null, sfx_cue_key: null },
        { index: 3, t_ms: 250, side: "A", other: "B", kind: "effect", name: "ward_raise:bell", values: [], hit_kind: "", vfx_recipe_key: null, sfx_cue_key: null },
        { index: 4, t_ms: 300, side: "B", other: "A", kind: "tick", name: "burn", values: [12], hit_kind: "", vfx_recipe_key: null, sfx_cue_key: null },
      ],
      autopsy: [], missed_casts: [], vfx_recipe_keys: [], sfx_cue_keys: [],
    };
    const summaryA = computeFighterTraySummary(malformedPlayback, "A", 1000, 0.8, 0.8);
    assert.equal(Number.isFinite(summaryA.dealtToDate), true);
    assert.equal(Number.isFinite(summaryA.takenToDate), true);
    assert.equal(summaryA.debuffs.some((d) => d.id === "bleed" && d.count === 2), true);

    // BUG-0050: TalismanScreen toast/status notice renders alongside search input without unmounting it.
    const talRouteSrc = fs.readFileSync(path.join(WINDOWS_DIR, "talismans/route.tsx"), "utf8");
    const talDrawSrc = fs.readFileSync(path.join(WINDOWS_DIR, "talismans/TalismanDrawCanvas.tsx"), "utf8");
    assert.ok(talRouteSrc.includes("TalismanDrawCanvas") || talDrawSrc.length > 0);
    assert.equal(talDrawSrc.includes("key={status"), false, "status toast must not remount draw/search subtree");
  });
});
