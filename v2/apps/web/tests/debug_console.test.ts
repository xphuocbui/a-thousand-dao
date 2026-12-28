/**
 * Unit test suite for the v2 `~` / `` ` `` Debug Console:
 * - Tokenizer, Tab autocomplete (LCP, single match, subcommands, quoting), CommandHistory ring buffer
 * - All showcase builders against real on-disk `assets/data/*.json` & `assets/fighters/fighters.json`
 * - Strict canonical `SimLogKind` verification (zero legacy `ward_raise`/`ward_absorb`/`ward_shatter` kinds)
 * - Living Fighters `cast_key` / `boss_id` / `is_tribulation` / `is_beast` metadata + `CombatRowTracker` replay
 * - Command dispatcher & `debug_fight_store` lifecycle
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { before, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";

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
  load(url, context, nextLoad) {
    if (url.endsWith(".css")) {
      return { format: "module", source: "export {};", shortCircuit: true };
    }
    if (url.endsWith(".tsx") || url.endsWith("/overlay_registry.ts")) {
      const filePath = fileURLToPath(url);
      let source = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/overlay_registry.ts")) {
        source = source.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
      const { outputText } = ts.transpileModule(source, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

import type { FightPlaybackView } from "@ttd/bridge-types";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");

const { CombatRowTracker } = await import("../src/audio/combat_row_state.js");
const {
  CommandHistory,
  MAX_HISTORY,
  computeAutocomplete,
  longestCommonPrefix,
  quoteTokenIfNeeded,
  tokenizeCommand,
} = await import("../src/ui/debug/debug_console_types.js");
const {
  loadDebugConsoleBundle,
  setDebugJsonFetcherForTest,
} = await import("../src/ui/debug/debug_console_data.js");
const {
  clearDebugFightStore,
  consumeDebugFight,
  dispatchDebugFight,
  setPendingDebugFight,
} = await import("../src/ui/debug/debug_fight_store.js");
const {
  buildBeastShowcaseFight,
  buildClashShowcaseFight,
  buildDummyShowcaseFight,
  buildLivingDuelShowcaseFight,
  buildTier3ShowcaseFight,
} = await import("../src/ui/debug/debug_showcase_core.js");
const {
  buildFlipbookPreviewFight,
  buildPolishShowcaseFight,
  buildSingleVfxPreviewFight,
  buildSingleWardPreviewFight,
  buildSupportShowcaseFight,
  buildTribulationShowcaseFight,
  buildVarietyShowcaseFight,
  buildWardsShowcaseFight,
} = await import("../src/ui/debug/debug_showcase_extra.js");
const { executeDebugCommand } = await import("../src/ui/debug/debug_console_commands.js");
const { bindSharedSession } = await import("../src/ui/components/window_runtime.js");

const CANONICAL_LOG_KINDS = new Set<string>([
  "pulse",
  "art",
  "hit",
  "tick",
  "qi_tick",
  "stacks",
  "status",
  "soul",
  "cleanse",
  "effect",
  "bank",
  "cull",
  "down",
  "escape",
  "step",
  "movement",
  "meter",
  "empower",
  "reflect",
  "return",
  "feed",
  "tal_ward",
  "pb_start",
  "pb_interrupt",
  "fatigue",
  "evade",
  "rhythm",
  "miss",
]);

const LEGACY_BANNED_KINDS = new Set<string>([
  "ward_raise",
  "ward_absorb",
  "ward_break",
  "ward_shatter",
  "heal",
  "tribulation_strike",
]);

function assertValidPlayback(pb: FightPlaybackView, label: string): void {
  assert.ok(pb.fight_id.length > 0, `${label}: fight_id non-empty`);
  assert.ok(pb.duration_ms > 0, `${label}: duration_ms > 0`);
  assert.ok(pb.log_rows.length > 0, `${label}: log_rows non-empty`);
  let prevT = -1;
  for (let i = 0; i < pb.log_rows.length; i += 1) {
    const row = pb.log_rows[i]!;
    assert.equal(row.index, i, `${label}: row[${i}].index sequential`);
    assert.ok(row.t_ms >= prevT, `${label}: row[${i}].t_ms non-decreasing`);
    prevT = row.t_ms;
    assert.ok(
      CANONICAL_LOG_KINDS.has(row.kind),
      `${label}: row[${i}] kind '${row.kind}' must be a canonical SimLogKind`,
    );
    assert.ok(
      !LEGACY_BANNED_KINDS.has(row.kind),
      `${label}: row[${i}] must never use legacy kind '${row.kind}'`,
    );
  }
  const tracker = new CombatRowTracker();
  tracker.replayToTime(pb, pb.duration_ms);
}

describe("Debug Console — Tokenizer, Autocomplete & History", () => {
  it("tokenizes quoted arguments and escapes cleanly", () => {
    assert.deepEqual(tokenizeCommand('ward raise A "Golden Bell (Kim Chung Tráo)"'), [
      "ward",
      "raise",
      "A",
      "Golden Bell (Kim Chung Tráo)",
    ]);
    assert.deepEqual(tokenizeCommand("fight living 'lang_hong_tieu' so_ngoc_ho"), [
      "fight",
      "living",
      "lang_hong_tieu",
      "so_ngoc_ho",
    ]);
    assert.equal(quoteTokenIfNeeded("Golden Bell"), '"Golden Bell"');
    assert.equal(quoteTokenIfNeeded("lang_hong_tieu"), "lang_hong_tieu");
    assert.equal(longestCommonPrefix(["vfx", "vfx_flipbook"]), "vfx");
  });

  it("completes single command with trailing space and multi-match with LCP + 8-hint cap", () => {
    const single = computeAutocomplete("sty");
    assert.equal(single.replacement, "style ");
    assert.deepEqual(single.hints, ["style"]);

    const multi = computeAutocomplete("vf");
    assert.equal(multi.replacement, "vfx");
    assert.deepEqual(multi.hints, ["vfx", "vfx_flipbook"]);

    const allCmds = computeAutocomplete("");
    assert.equal(allCmds.hints.length, 8);
    assert.ok(allCmds.moreCount > 0);
  });

  it("completes subcommands for fight, open, style, and ward", () => {
    assert.equal(computeAutocomplete("fight liv").replacement, "fight living");
    assert.equal(computeAutocomplete("fight dummy ti").replacement, "fight dummy tier");
    assert.equal(computeAutocomplete("style pa").replacement, "style painted");
    assert.equal(computeAutocomplete("open god").replacement, "open god_mode");
    assert.equal(computeAutocomplete("ward sh").replacement, "ward shatter");
    const wardName = computeAutocomplete("ward raise A Golden", {
      wardIds: ["Golden Bell (Kim Chung Tráo)"],
    });
    assert.equal(wardName.replacement, 'ward raise A "Golden Bell (Kim Chung Tráo)"');
  });

  it("preserves draft on Up/Down and enforces MAX_HISTORY ring buffer", () => {
    const h = new CommandHistory();
    h.push("help");
    h.push("fight tier3");
    assert.equal(h.stepUp("style ch"), "fight tier3");
    assert.equal(h.stepUp("fight tier3"), "help");
    assert.equal(h.stepDown("help"), "fight tier3");
    assert.equal(h.stepDown("fight tier3"), "style ch");

    for (let i = 0; i < MAX_HISTORY + 15; i += 1) {
      h.push(`cmd_${i}`);
    }
    assert.equal(h.length, MAX_HISTORY);
  });
});

describe("Debug Console — Showcase Builders against real on-disk assets", () => {
  let bundle: Awaited<ReturnType<typeof loadDebugConsoleBundle>>;

  before(async () => {
    setDebugJsonFetcherForTest(async (url: string) => {
      const rel = url.replace(/^\/+/, "");
      const full = path.join(repoRoot, rel);
      return JSON.parse(fs.readFileSync(full, "utf8")) as unknown;
    });
    bundle = await loadDebugConsoleBundle();
  });

  it("loads real combat_library, tribulation_bosses, vfx_recipes, and fighters manifests", () => {
    assert.ok(bundle.artIds.length >= 600);
    assert.ok(bundle.wardIds.length >= 50);
    assert.equal(bundle.fighterKeys.length, 51);
    assert.equal(bundle.beastKeys.length, 16);
    assert.equal(bundle.tribulationBossKeys.length, 15);
  });

  it("builds valid tier3, dummy (all/fire/tier3), variety (fire/talismans), clash, support, wards, polish", () => {
    const tier3 = buildTier3ShowcaseFight(bundle);
    assertValidPlayback(tier3, "tier3");
    assert.equal(tier3.side_a.cast_key, "lang_hong_tieu");
    assert.equal(tier3.side_b.cast_key, "so_ngoc_ho");

    for (const mode of ["all", "fire", "tier3"] as const) {
      const dummy = buildDummyShowcaseFight(bundle, mode);
      assertValidPlayback(dummy, `dummy:${mode}`);
      assert.equal(dummy.side_b.hp_max, 999_999_999);
    }

    const varFire = buildVarietyShowcaseFight(bundle, "fire", false);
    assertValidPlayback(varFire, "variety:fire");
    const varTal = buildVarietyShowcaseFight(bundle, "talismans", false);
    assertValidPlayback(varTal, "variety:talismans");
    assert.ok(varTal.log_rows.some((r) => r.kind === "pb_start"));
    assert.ok(varTal.log_rows.some((r) => r.kind === "pb_interrupt"));

    const clash = buildClashShowcaseFight(bundle);
    assertValidPlayback(clash, "clash");
    assert.ok(clash.log_rows.some((r) => r.vfx_recipe_key === "tribulation_strike"));

    const support = buildSupportShowcaseFight(bundle);
    assertValidPlayback(support, "support");
    assert.ok(support.log_rows.some((r) => r.kind === "cleanse"));
    assert.ok(support.log_rows.some((r) => r.kind === "reflect"));
    assert.ok(support.log_rows.some((r) => r.kind === "return"));

    const wards = buildWardsShowcaseFight(bundle);
    assertValidPlayback(wards, "wards");
    const tracker = new CombatRowTracker();
    tracker.replayToTime(wards, 1000);
    assert.ok(tracker.getSide("A").wardLeft >= 2000, "Side A should hold 3 stacked wards at 1.0s");
    assert.ok(tracker.getSide("B").wardLeft >= 1300, "Side B should hold 2 stacked wards at 1.0s");
    tracker.replayToTime(wards, 12_000);
    assert.ok(tracker.getSide("A").wardLeft > 0, "Side A should re-raise cinder-veil by 12.0s");
    assert.ok(tracker.getSide("B").wardLeft > 0, "Side B should re-raise body-mountain-gate-ward by 12.0s");

    const polish = buildPolishShowcaseFight(bundle);
    assertValidPlayback(polish, "polish");
    assert.ok(polish.log_rows.some((r) => r.kind === "feed"));
    assert.ok(polish.log_rows.some((r) => r.kind === "bank"));
    assert.ok(polish.log_rows.some((r) => r.kind === "cull"));
  });

  it("builds valid living, beast, and tribulation showcases with Living Fighters metadata", () => {
    const living = buildLivingDuelShowcaseFight(bundle, "lang_hong_tieu", "so_ngoc_ho");
    assertValidPlayback(living, "living");
    assert.equal(living.side_a.cast_key, "lang_hong_tieu");
    assert.equal(living.side_b.cast_key, "so_ngoc_ho");
    assert.ok((living.side_a.root_elements?.length ?? 0) > 0);
    assert.ok(living.side_a.ward_style_hint !== null);

    const beast = buildBeastShowcaseFight(bundle, "bach_ho_vuong");
    assertValidPlayback(beast, "beast:bach_ho_vuong");
    assert.equal(beast.side_b.is_beast, true);
    assert.equal(beast.side_b.species, "bach_ho_vuong");
    assert.equal(beast.side_b.boss_id, "bach_ho_vuong");

    const tribRand = buildTribulationShowcaseFight(bundle, "random");
    assertValidPlayback(tribRand, "tribulation:random");
    assert.equal(tribRand.side_b.is_tribulation, true);
    assert.ok(bundle.tribulationBossKeys.includes(tribRand.side_b.boss_id ?? ""));

    const tribExact = buildTribulationShowcaseFight(bundle, "tk_huyen_bang_loi");
    assertValidPlayback(tribExact, "tribulation:tk_huyen_bang_loi");
    assert.equal(tribExact.side_b.is_tribulation, true);
    assert.equal(tribExact.side_b.boss_id, "tk_huyen_bang_loi");
    const trMid = new CombatRowTracker();
    trMid.replayToTime(tribExact, 1500);
    assert.ok(trMid.getSide("B").hp > tribExact.side_b.hp_max * 0.5, "Phase 1 > 50% HP");
    trMid.replayToTime(tribExact, 6000);
    assert.ok(trMid.getSide("B").hp <= tribExact.side_b.hp_max * 0.5, "Phase 2 <= 50% HP");
  });

  it("builds valid single VFX, ward, and flipbook audition playbacks", () => {
    const vfx = buildSingleVfxPreviewFight(bundle, "corona-lance-of-totality", "A");
    assertValidPlayback(vfx, "vfx:corona-lance-of-totality");
    for (const act of ["raise", "absorb", "crack", "shatter", "clear"] as const) {
      const w = buildSingleWardPreviewFight(bundle, act, "A", "Golden Bell (Kim Chung Tráo)");
      assertValidPlayback(w, `ward:${act}`);
    }
    const fb = buildFlipbookPreviewFight("res://assets/vfx/flipbooks/imp_fire_bloom.webp", 4, 4, "B", 1100);
    assertValidPlayback(fb.playback, "vfx_flipbook");
    assert.equal(fb.customVfxRecipe.flipbookPath, "/assets/vfx/flipbooks/imp_fire_bloom.webp");
  });

  it("dispatches console commands and manages debug_fight_store cleanly", async () => {
    clearDebugFightStore();
    const dispatched: FightPlaybackView[] = [];
    const navigated: string[] = [];
    const ctx = {
      bundleLoader: async () => bundle,
      dispatchFight: (pb: FightPlaybackView) => {
        dispatched.push(pb);
        setPendingDebugFight(pb);
      },
      navigateWindow: (kind: string, subject = "", section = "") => {
        navigated.push(`${kind}:${subject}:${section}`);
      },
    };

    const helpRes = await executeDebugCommand("help fight", ctx);
    assert.equal(helpRes.ok, true);
    assert.ok(helpRes.lines.some((l) => l.text.includes("fight <")));

    const clearRes = await executeDebugCommand("cls", ctx);
    assert.equal(clearRes.clear, true);

    const liveRes = await executeDebugCommand("fight living lang_hong_tieu so_ngoc_ho", ctx);
    assert.equal(liveRes.ok, true);
    assert.equal(dispatched.length, 1);
    assert.equal(navigated[0], "fight:debug:living:lang_hong_tieu_vs_so_ngoc_ho:debug");

    const consumed = consumeDebugFight("debug:living:lang_hong_tieu_vs_so_ngoc_ho");
    assert.ok(consumed !== null);
    assert.equal(consumed.playback.side_a.cast_key, "lang_hong_tieu");

    const flagSet = await executeDebugCommand("flag set test_key 42", ctx);
    assert.equal(flagSet.ok, true);
    const flagGet = await executeDebugCommand("flag get test_key", ctx);
    assert.ok(flagGet.lines[0]?.text.includes("42"));

    dispatchDebugFight(dispatched[0]!);
    assert.ok(consumeDebugFight() !== null);
    clearDebugFightStore();
  });

  it("regression P0-1 & P1-1: dismisses blocking overlays + settings before debug fight and guards Tab focus trap", async () => {
    const closed: string[] = [];
    const order: string[] = [];
    let settingsCloseEvents = 0;
    const prevWindow = (globalThis as { window?: unknown }).window;
    const fakeWindow = {
      dispatchEvent(ev: Event): boolean {
        if (ev.type === "ttd:close-settings") {
          settingsCloseEvents += 1;
          order.push("close_settings");
        }
        return true;
      },
    };
    (globalThis as { window?: unknown }).window = fakeWindow;
    try {
      const res = await executeDebugCommand("fight living lang_hong_tieu so_ngoc_ho", {
        bundleLoader: async () => bundle,
        activeOverlays: [{ id: "title_new_game" }, { id: "game_menu" }, { id: "god_mode" }],
        closeOverlay: (id?: string) => {
          if (id) {
            closed.push(id);
            order.push(`close:${id}`);
          }
        },
        dispatchFight: () => {
          order.push("dispatch_fight");
        },
        navigateWindow: () => {
          order.push("navigate_fight");
        },
      });
      assert.equal(res.ok, true);
      assert.deepEqual(closed, ["title_new_game", "game_menu"]);
      assert.equal(settingsCloseEvents, 1);
      assert.deepEqual(order, [
        "close:title_new_game",
        "close:game_menu",
        "close_settings",
        "dispatch_fight",
        "navigate_fight",
      ]);
    } finally {
      if (prevWindow === undefined) {
        delete (globalThis as { window?: unknown }).window;
      } else {
        (globalThis as { window?: unknown }).window = prevWindow;
      }
    }

    const drawerSrc = fs.readFileSync(path.join(repoRoot, "v2/apps/web/src/ui/debug/DebugConsoleDrawer.tsx"), "utf8");
    const settingsSrc = fs.readFileSync(path.join(repoRoot, "v2/apps/web/src/ui/settings/SettingsModal.tsx"), "utf8");
    const focusTrapSrc = fs.readFileSync(path.join(repoRoot, "v2/apps/web/src/ui/overlays/modal_focus.ts"), "utf8");
    assert.ok(drawerSrc.includes("activeOverlays") && drawerSrc.includes("closeOverlay"));
    assert.ok(drawerSrc.includes("ev.stopPropagation();"));
    assert.ok(settingsSrc.includes('"ttd:close-settings"'));
    assert.ok(focusTrapSrc.includes("if (ev.defaultPrevented)"));
  });

  it("regression P1-2, P1-3, P1-4: polish cull side B, support soul 4-tuple, ward crack <= 30%", () => {
    const polish = buildPolishShowcaseFight(bundle);
    const cullRow = polish.log_rows.find((r) => r.kind === "cull");
    assert.ok(cullRow !== undefined);
    assert.equal(cullRow.side, "B", "culled victim Side B must be in row.side (matching Rust defeat.rs:93)");
    assert.equal(cullRow.other, "A", "attacker Side A must be in row.other");

    const support = buildSupportShowcaseFight(bundle);
    const soulRow = support.log_rows.find((r) => r.kind === "soul");
    assert.ok(soulRow !== undefined);
    assert.equal(soulRow.values.length, 4, "soul row must include [hp_dmg, qi_loss, bHp, bQi]");
    assert.equal(soulRow.values[0], 450);
    assert.equal(soulRow.values[1], 0);
    assert.ok((soulRow.values[2] ?? 0) > 0 && (soulRow.values[2] ?? 0) < support.side_b.hp_max);
    assert.ok((soulRow.values[3] ?? 0) > 0 && (soulRow.values[3] ?? 0) <= support.side_b.qi_max);

    const wardCrack = buildSingleWardPreviewFight(bundle, "crack", "A", "Golden Bell (Kim Chung Tráo)");
    const tracker = new CombatRowTracker();
    tracker.replayToTime(wardCrack, wardCrack.duration_ms);
    const stA = tracker.getSide("A");
    assert.equal(stA.wardCap, 2000);
    assert.equal(stA.wardLeft, 450);
    assert.ok(stA.wardLeft / stA.wardCap <= 0.3, "ward crack must leave ward at <= 30% HP");
  });

  it("regression R2-S1 P1-3: tier3 HP is monotonic and vfx/flipbook side B lowers Side A HP", () => {
    const tier3 = buildTier3ShowcaseFight(bundle);
    const tracker = new CombatRowTracker();
    let prevA = tier3.side_a.hp_max;
    let prevB = tier3.side_b.hp_max;
    const sampleTimes = Array.from(new Set([...tier3.log_rows.map((r) => r.t_ms), tier3.duration_ms])).sort(
      (a, b) => a - b,
    );
    for (const t of sampleTimes) {
      tracker.replayToTime(tier3, t);
      const hpA = tracker.getSide("A").hp;
      const hpB = tracker.getSide("B").hp;
      assert.ok(hpA <= prevA, `tier3 Side A HP jumped up at t=${t}: ${prevA} -> ${hpA}`);
      assert.ok(hpB <= prevB, `tier3 Side B HP jumped up at t=${t}: ${prevB} -> ${hpB}`);
      prevA = hpA;
      prevB = hpB;
    }
    assert.equal(prevB, 0, "tier3 Side B must finish at 0 HP");
    assert.equal(prevA, tier3.side_a.hp_end, "tier3 Side A final HP must match hp_end");

    const vfxB = buildSingleVfxPreviewFight(bundle, "corona-lance-of-totality", "B");
    assertValidPlayback(vfxB, "vfx:sideB");
    const vfxTracker = new CombatRowTracker();
    vfxTracker.replayToTime(vfxB, vfxB.duration_ms);
    assert.equal(vfxTracker.getSide("A").hp, vfxB.side_a.hp_max - 4800);
    assert.equal(vfxTracker.getSide("B").hp, vfxB.side_b.hp_max);
    assert.equal(vfxB.side_a.hp_end, vfxB.side_a.hp_max - 4800);
    assert.equal(vfxB.side_b.hp_end, vfxB.side_b.hp_max);

    const fbB = buildFlipbookPreviewFight("res://assets/vfx/flipbooks/imp_fire_bloom.webp", 4, 4, "B", 1100);
    assertValidPlayback(fbB.playback, "vfx_flipbook:sideB");
    const fbTracker = new CombatRowTracker();
    fbTracker.replayToTime(fbB.playback, fbB.playback.duration_ms);
    assert.equal(fbTracker.getSide("A").hp, fbB.playback.side_a.hp_max - 2400);
    assert.equal(fbTracker.getSide("B").hp, fbB.playback.side_b.hp_max);
    assert.equal(fbB.playback.side_a.hp_end, fbB.playback.side_a.hp_max - 2400);
    assert.equal(fbB.playback.side_b.hp_end, fbB.playback.side_b.hp_max);
  });

  it("regression R2-S1 P1-1 & P2: validates sandbox args before enabling sandbox and blocks shell hotkeys when console is open", async () => {
    let clientCalls = 0;
    const dispatchedCmds: string[] = [];
    bindSharedSession({
      ensureClient: async () => {
        clientCalls += 1;
        throw new Error("should not be called for invalid sandbox args");
      },
      bumpRevision: () => undefined,
      postCommand: async (cmd) => {
        dispatchedCmds.push(cmd.kind);
        throw new Error(`unexpected command: ${cmd.kind}`);
      },
    });

    for (const bad of [
      "realm",
      "realm bogus_realm",
      "stones",
      "stones -5",
      "stones abc",
      "stones 100abc",
      "add_stones",
      "add_stones 0",
      "add_stones nope",
      "tp",
      "event",
      "give_item",
      "give_item hoa_cau 0",
      "give_item hoa_cau xyz",
    ]) {
      const res = await executeDebugCommand(bad, { bundleLoader: async () => bundle });
      assert.equal(res.ok, false, `expected error for '${bad}'`);
    }
    assert.equal(clientCalls, 0, "invalid sandbox args must never query player/god state");
    assert.equal(dispatchedCmds.length, 0, "invalid sandbox args must never dispatch enable_sandbox_mode");

    const shellHotkeysSrc = fs.readFileSync(
      path.join(repoRoot, "v2/apps/web/src/ui/hud/use_shell_hotkeys.ts"),
      "utf8",
    );
    const shellNavSrc = fs.readFileSync(
      path.join(repoRoot, "v2/apps/web/src/ui/shell/shell_nav_effects.ts"),
      "utf8",
    );
    const drawerSrc = fs.readFileSync(
      path.join(repoRoot, "v2/apps/web/src/ui/debug/DebugConsoleDrawer.tsx"),
      "utf8",
    );
    assert.ok(shellHotkeysSrc.includes('[data-testid="debug-console-drawer"]'));
    assert.ok(shellNavSrc.includes('[data-testid="debug-console-drawer"]'));
    assert.ok(drawerSrc.includes("if (ev.repeat) return;"));
    assert.ok(drawerSrc.includes("onMouseUp={handleDrawerMouseUp}"));
    assert.ok(drawerSrc.includes('closest("button")'));
    assert.ok(drawerSrc.includes("getSelection()"));
    assert.ok(!/setOpen\(\s*\(prev\)\s*=>\s*\{[\s\S]*?setInput\(/.test(drawerSrc), "must not call setInput inside setOpen updater");
  });

  it("regression R3-S2 P1-1..P1-3 & P2: monotonic HP/Qi across showcases and observer_journal dismissal", async () => {
    const assertMonotonic = (pb: FightPlaybackView, label: string, checkHpA = true, checkHpB = true) => {
      const tr = new CombatRowTracker();
      let pHpA = pb.side_a.hp_max; let pHpB = pb.side_b.hp_max; let pQiA = pb.side_a.qi_max; let pQiB = pb.side_b.qi_max;
      for (const t of Array.from(new Set([...pb.log_rows.map((r) => r.t_ms), pb.duration_ms])).sort((a, b) => a - b)) {
        tr.replayToTime(pb, t);
        const a = tr.getSide("A"); const b = tr.getSide("B");
        if (checkHpA) assert.ok(a.hp <= pHpA, `${label} A HP rolled up at t=${t}: ${pHpA}->${a.hp}`);
        if (checkHpB) assert.ok(b.hp <= pHpB, `${label} B HP rolled up at t=${t}: ${pHpB}->${b.hp}`);
        assert.ok(a.qi <= pQiA, `${label} A Qi rolled up at t=${t}: ${pQiA}->${a.qi}`);
        assert.ok(b.qi <= pQiB, `${label} B Qi rolled up at t=${t}: ${pQiB}->${b.qi}`);
        pHpA = a.hp; pHpB = b.hp; pQiA = a.qi; pQiB = b.qi;
      }
      assert.equal(pHpA, pb.side_a.hp_end, `${label} A hp_end`); assert.equal(pHpB, pb.side_b.hp_end, `${label} B hp_end`);
      assert.equal(pQiA, pb.side_a.qi_end, `${label} A qi_end`); assert.equal(pQiB, pb.side_b.qi_end, `${label} B qi_end`);
      return { pHpA, pHpB, pQiA, pQiB };
    };
    const clashEnd = assertMonotonic(buildClashShowcaseFight(bundle), "clash");
    assert.ok(clashEnd.pQiA < 999_999 && clashEnd.pQiB < 999_999);
    const sA = buildSingleWardPreviewFight(bundle, "shatter", "A");
    const sB = buildSingleWardPreviewFight(bundle, "shatter", "B");
    assert.equal(assertMonotonic(sA, "ward:shatter:A").pHpA, sA.side_a.hp_max - 400);
    assert.equal(assertMonotonic(sB, "ward:shatter:B").pHpB, sB.side_b.hp_max - 400);
    assert.ok(assertMonotonic(buildSupportShowcaseFight(bundle), "support", false, true).pQiA < 999_999);
    assert.ok(assertMonotonic(buildVarietyShowcaseFight(bundle, "fire", false), "variety:fire").pQiA < 999_999);
    const tribP1 = buildTribulationShowcaseFight(bundle, "tk_huyen_bang_loi", "p1");
    assert.equal(assertMonotonic(tribP1, "trib:p1").pHpB, tribP1.side_b.hp_max - 10_000);
    const closed: string[] = []; const fallbackClosed: string[] = [];
    const baseCtx = { bundleLoader: async () => bundle, dispatchFight: () => undefined, navigateWindow: () => undefined };
    await executeDebugCommand("fight tier3", { ...baseCtx, activeOverlays: [{ id: "observer_journal" }, { id: "god_mode" }], closeOverlay: (id?: string) => { if (id) closed.push(id); } });
    await executeDebugCommand("fight tier3", { ...baseCtx, closeOverlay: (id?: string) => { if (id) fallbackClosed.push(id); } });
    assert.deepEqual(closed, ["observer_journal"]);
    assert.ok(fallbackClosed.includes("observer_journal") && !fallbackClosed.includes("god_mode"));
  });
});
