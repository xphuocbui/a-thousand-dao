/**
 * Wave 13 Sub-Lane `8A` P1 regression tests:
 * - `RC608-P1-07`: WASM worker `handleStep` preserves `code: "invalid_command"` + `domainCode` (never `"sim_fault"`)
 * - `RC608-P1-08`: Real `en.po` + `zh_CN.po` lookup (`"Close"` -> `"关闭"`, `"Companions"` -> `"亲友"`) + homonym exclusion + PO plural validation
 * - `RC608-P1-09`: Supplementary-plane combining marks (`U+20041` + `U+0300`) in `toNfc`/`fold` (no 16-bit BMP overflow)
 * - `RC608-P1-10`: `WORLD_REPLACE_COMMANDS.has("possess_npc")`, `SessionMutationQueue` FIFO + pause/resume across reconnect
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
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const PO_DIR = path.join(REPO_ROOT, "assets/l10n/ui");

const { L10nStore } = await import("../src/l10n/l10n.js");
const { buildReverseEnLookup } = await import("../src/l10n/reverse_lookup.js");
const { parsePo } = await import("../src/l10n/po_parser.js");
const { fold, toNfc } = await import("../src/l10n/text_norm.js");
const { trUiText } = await import("../src/l10n/ui_text.js");
const { ZH_UI_DICT_B } = await import("../src/l10n/zh_ui_dict_b.js");
const { WORLD_REPLACE_COMMANDS } = await import("../src/client/port_protocol_helpers.js");
const { readEnvelopeMeta, normalizeWasmWireError } = await import("../src/client/wasm_worker_helpers.js");
const {
  SessionMutationQueue,
  isTransientReconnectError,
  resolveDrainedFrontendBlock,
} = await import("../src/ui/hud/session_mutation_queue.js");

describe("Wave 13 8A RC608-P1-08: zh_CN l10n glossary precedence & PO parser validation", () => {
  it("resolves Close -> 关闭 and Companions -> 亲友 with real en.po + zh_CN.po loaded", () => {
    const enSrc = fs.readFileSync(path.join(PO_DIR, "en.po"), "utf8");
    const zhSrc = fs.readFileSync(path.join(PO_DIR, "zh_CN.po"), "utf8");
    const store = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
    store.registerPoSource("en", enSrc);
    store.registerPoSource("zh_CN", zhSrc);
    store.setLocale("zh_CN");

    assert.equal(trUiText("zh_CN", "Close", "Đóng", undefined, store), "关闭");
    // RC8A-P3-03: live `.po` reverse lookup takes precedence over static ZH_* dictionaries;
    // static glossary still provides fallback when no `.po` store is supplied.
    assert.equal(trUiText("zh_CN", "Companions", "Đồng Hành", undefined, store), "随从");
    assert.equal(trUiText("zh_CN", "Companions", "Đồng Hành"), "亲友");
    assert.equal(ZH_UI_DICT_B["world supply (m)"], "总供给 (M)");
  });

  it("excludes conflicting English homonyms from reverse lookup map", () => {
    const enCat = parsePo(
      [
        'msgid "ui.btn.close"',
        'msgstr "Close"',
        "",
        'msgid "ties.tier.close"',
        'msgstr "Close"',
        "",
        'msgid "ui.unique.label"',
        'msgstr "Unique Label"',
      ].join("\n"),
    );
    const zhCat = parsePo(
      [
        'msgid "ui.btn.close"',
        'msgstr "关闭"',
        "",
        'msgid "ties.tier.close"',
        'msgstr "亲密"',
        "",
        'msgid "ui.unique.label"',
        'msgstr "唯一标签"',
      ].join("\n"),
    );
    const rev = buildReverseEnLookup(enCat, zhCat);
    assert.equal(rev.get("close"), undefined, "conflicting homonym must be excluded");
    assert.equal(rev.get("unique label"), "唯一标签");
  });

  it("rejects malformed plural PO blocks (missing msgid_plural, duplicate index, out-of-range)", () => {
    assert.throws(
      () => parsePo('msgid "bad.plural"\nmsgstr[0] "one"\n'),
      /msgid_plural/,
    );
    assert.throws(
      () => parsePo('msgid "dup.idx"\nmsgid_plural "dup.idx.p"\nmsgstr[0] "a"\nmsgstr[0] "b"\n'),
      /duplicate/i,
    );
    assert.throws(
      () => parsePo('msgid "big.idx"\nmsgid_plural "big.idx.p"\nmsgstr[99] "x"\n'),
      /range|index/i,
    );
  });
});

describe("Wave 13 8A RC608-P1-09: supplementary-plane combining marks in toNfc/fold", () => {
  it("preserves U+20041 + U+0300 without BMP bit-shift corruption", () => {
    const input = "\u{20041}\u{0300}";
    assert.equal(toNfc(input), "\u{20041}\u{0300}");
    assert.equal(fold(input), "\u{20041}");
  });
});

describe("Wave 13 8A RC608-P1-07: WASM worker error normalization & envelope parsing", () => {
  it("maps pending_event / domain errors to invalid_command + domainCode instead of sim_fault", () => {
    const norm = normalizeWasmWireError({
      kind: "error",
      error: { code: "pending_event", message: "Resolve pending narrative event first" },
    });
    assert.equal(norm.code, "invalid_command");
    assert.equal(norm.domainCode, "pending_event");
    assert.equal(norm.message, "Resolve pending narrative event first");

    const faultNorm = normalizeWasmWireError({
      kind: "sim_fault",
      reason: "internal invariant panic",
    });
    assert.equal(faultNorm.code, "sim_fault");
  });

  it("extracts command kind from locale-first envelopes and >16 KiB import_godot_json payloads", () => {
    const enc = new TextEncoder();
    const localeFirst = JSON.stringify({
      locale: "zh_CN",
      kind: "command",
      command: { kind: "possess_npc", person_id: "p42" },
    });
    const meta1 = readEnvelopeMeta(null, enc.encode(localeFirst));
    assert.equal(meta1.isCommand, true);
    assert.equal(meta1.commandKind, "possess_npc");

    const bigPayload = `{"kind":"command","command":{"kind":"import_godot_json","blob":"${"x".repeat(20_000)}"}}`;
    const meta2 = readEnvelopeMeta(null, enc.encode(bigPayload));
    assert.equal(meta2.isCommand, true);
    assert.equal(meta2.commandKind, "import_godot_json");

    const workerSrc = fs.readFileSync(path.resolve(HERE, "../src/client/wasm_worker.ts"), "utf8");
    assert.ok(
      workerSrc.includes("normalizeWasmWireError"),
      "wasm_worker.ts must normalize handleStep error replies",
    );
  });
});

describe("Wave 13 8A RC608-P1-10: possess_npc world replace & SessionMutationQueue FIFO/reconnect", () => {
  it("marks possess_npc as a world-replacing command", () => {
    assert.equal(WORLD_REPLACE_COMMANDS.has("possess_npc"), true);
    assert.equal(WORLD_REPLACE_COMMANDS.has("new_game"), true);
    assert.equal(WORLD_REPLACE_COMMANDS.has("load_ttd2"), true);
    assert.equal(WORLD_REPLACE_COMMANDS.has("load_from_slot"), false, "RC16-8A-P2-02: dead load_from_slot removed to match sim-protocol.js 9/9");
  });

  it("executes concurrent tasks strictly FIFO and pauses/resumes cleanly across reconnect", async () => {
    const queue = new SessionMutationQueue();
    const order: string[] = [];
    let releaseFirst!: () => void;
    const firstGate = new Promise<void>((resolve) => {
      releaseFirst = resolve;
    });

    const p1 = queue.enqueue(async () => {
      order.push("start:1");
      await firstGate;
      order.push("end:1");
      return 1;
    });
    const p2 = queue.enqueue(async () => {
      order.push("run:2");
      return 2;
    });

    // Pause while task 1 is in flight (simulating Electron reconnect starting).
    queue.pause();
    assert.equal(queue.isPaused, true);
    releaseFirst();
    assert.equal(await p1, 1);

    // Task 2 must stay blocked while paused.
    await new Promise((r) => setTimeout(r, 15));
    assert.deepEqual(order, ["start:1", "end:1"]);
    assert.equal(queue.pendingCount, 1);

    const p3 = queue.enqueue(async () => {
      order.push("run:3");
      return 3;
    });
    queue.resume();
    assert.deepEqual(await Promise.all([p2, p3]), [2, 3]);
    assert.deepEqual(order, ["start:1", "end:1", "run:2", "run:3"]);
  });

  it("recognizes transient reconnect errors and re-merges drained frontend deltas", () => {
    assert.equal(isTransientReconnectError(Object.assign(new Error("closed"), { code: "transport_closed" })), true);
    assert.equal(isTransientReconnectError(new Error("simulation port rebound")), true);
    assert.equal(isTransientReconnectError(new Error("real validation error")), false);

    const base = {
      observer_map_lens: "sect_realms",
      observer_last_run_speed: "1x",
      outliner_pins: ["v1"],
      map_traveler_filter: { mortal: "off", observer: "off" },
      observer_auto_pause: { preset: "story", spoiler_safe_duels: true },
    } as never;
    const next = {
      observer_map_lens: "qi_density",
      observer_last_run_speed: "1x",
      outliner_pins: ["v1"],
      map_traveler_filter: { mortal: "off", observer: "off" },
      observer_auto_pause: { preset: "story", spoiler_safe_duels: true },
    } as never;
    const latest = {
      observer_map_lens: "sect_realms",
      observer_last_run_speed: "4x",
      outliner_pins: ["v1", "v2"],
      map_traveler_filter: { mortal: "local", observer: "off" },
      observer_auto_pause: { preset: "story", spoiler_safe_duels: true },
    } as never;
    const drained = resolveDrainedFrontendBlock({ next, base }, latest);
    assert.equal(drained.observer_map_lens, "qi_density");
    assert.equal(drained.observer_last_run_speed, "4x");
    assert.deepEqual(drained.outliner_pins, ["v1", "v2"]);
    assert.equal(drained.map_traveler_filter.mortal, "local");
  });
});
