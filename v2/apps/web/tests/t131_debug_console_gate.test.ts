/**
 * T-131 (`RC-068`, `RC24-075`) — Debug Console build gate, lazy split, sandbox guard,
 * Observer `advance`, height cap, live status pill, and Tab autocomplete cycling.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { Command, FightPlaybackView, ViewReq } from "@ttd/bridge-types";
import ts from "typescript";
import { build } from "vite";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith(".css")) return { format: "module", source: "export {};", shortCircuit: true };
    if (url.endsWith(".tsx") || url.endsWith("/overlay_registry.ts")) {
      const fileName = fileURLToPath(url);
      const source = fs.readFileSync(fileName, "utf8").replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      const { outputText } = ts.transpileModule(source, {
        fileName,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const WEB_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const SRC = path.join(WEB_ROOT, "src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const { isDebugConsoleEnabled } = await import("../src/ui/debug/debug_console_gate.js");
const { executeDebugCommand } = await import("../src/ui/debug/debug_console_commands.js");
const { computeAutocomplete, stepAutocomplete } = await import("../src/ui/debug/debug_console_parser.js");
const { fetchConsoleWorldStatus, formatConsoleStatus } = await import("../src/ui/debug/debug_console_status.js");
const { clearDebugFightStore, dispatchDebugFight, setPendingDebugFight } = await import("../src/ui/debug/debug_fight_store.js");
const { consumeFightInjection, registerFightInjectionProvider, subscribeFightInjection } = await import(
  "../src/ui/windows/fight/fight_injection.js"
);

interface HostState {
  living: number;
  playerId: string | null;
  observerMode: boolean;
  sandbox: boolean;
}

/** Host double mirroring the `sim-session` rules these commands rely on. */
function makeHost(init: Partial<HostState> = {}) {
  const state: HostState = { living: 5000, playerId: "p1", observerMode: false, sandbox: false, ...init };
  const sent: Command[] = [];
  const views: string[] = [];
  const viewFor = (req: ViewReq): unknown => {
    if (req.kind === "world_summary") {
      return { kind: req.kind, living_count: state.living, player_id: state.playerId, observer_mode: state.observerMode };
    }
    if (req.kind === "god_mode_state") return { kind: req.kind, sandbox_enabled: state.sandbox };
    if (req.kind === "character_detail" && state.playerId !== null) {
      return { kind: req.kind, person_id: state.playerId, name: "Test Hero", realm_index: 1, balance_lt: 500 };
    }
    throw new Error("no character available in WorldDb");
  };
  return {
    state,
    sent,
    views,
    hooks: {
      fetchView: async <T,>(req: ViewReq): Promise<T> => {
        views.push(req.kind);
        return JSON.parse(JSON.stringify(viewFor(req)));
      },
      dispatchCommand: async (command: Command) => {
        sent.push(command);
        if (command.kind === "enable_sandbox_mode") state.sandbox = true;
        return { ok: true, message: `ok:${command.kind}`, errorCode: null };
      },
    },
  };
}

const textOf = (res: { readonly lines: readonly { readonly text: string }[] }): string =>
  res.lines.map((l) => l.text).join("\n");

describe("T-131 build gate & lazy split (RC-068)", () => {
  it("never unlocks at runtime in a retail build, and only ?debug-console=0 hides it in an enabled build", () => {
    for (const search of ["", "?debug-console=1", "?debug-console=true"]) {
      assert.equal(isDebugConsoleEnabled({ buildEnabled: false, search }), false, `retail must refuse '${search}'`);
    }
    assert.equal(isDebugConsoleEnabled({ buildEnabled: true, search: "" }), true);
    assert.equal(isDebugConsoleEnabled({ buildEnabled: true, search: "?debug-console=0" }), false);
    const gate = readSrc("ui/debug/debug_console_gate.ts").replace(/\/\*[\s\S]*?\*\//g, "");
    assert.doesNotMatch(gate, /localStorage|__TTD_DEBUG_CONSOLE__/);
  });

  it("emits no drawer code from a retail Vite build and a separate chunk when VITE_ENABLE_DEBUG_CONSOLE=1", async () => {
    const buildMount = async (flag: string | undefined): Promise<Map<string, string>> => {
      const prev = process.env["VITE_ENABLE_DEBUG_CONSOLE"];
      if (flag === undefined) delete process.env["VITE_ENABLE_DEBUG_CONSOLE"];
      else process.env["VITE_ENABLE_DEBUG_CONSOLE"] = flag;
      try {
        const out = await build({
          root: WEB_ROOT,
          configFile: false,
          publicDir: false,
          logLevel: "silent",
          // Only the gate is under test, so stand in for the drawer instead of bundling the whole app.
          plugins: [{
            name: "stub-drawer",
            enforce: "pre",
            load: (id) =>
              id.endsWith("DebugConsoleDrawer.tsx") ? "export const DebugConsoleDrawer = () => 'DRAWER_BODY';" : null,
          }],
          build: {
            write: false,
            minify: false,
            rollupOptions: {
              input: path.join(SRC, "ui/debug/DebugConsoleMount.tsx"),
              preserveEntrySignatures: "strict",
              external: [/^react/, /^three/],
            },
          },
        });
        const chunks = new Map<string, string>();
        for (const result of Array.isArray(out) ? out : [out]) {
          if (!("output" in result)) continue;
          for (const file of result.output) {
            if (file.type === "chunk") chunks.set(file.isEntry ? "entry" : file.name, file.code);
          }
        }
        return chunks;
      } finally {
        if (prev === undefined) delete process.env["VITE_ENABLE_DEBUG_CONSOLE"];
        else process.env["VITE_ENABLE_DEBUG_CONSOLE"] = prev;
      }
    };

    for (const flag of [undefined, "0", "true"]) {
      const retail = await buildMount(flag);
      assert.deepEqual([...retail.keys()], ["entry"], `flag=${flag}: only the mount stub may be emitted`);
      assert.doesNotMatch(retail.get("entry") ?? "", /DRAWER_BODY|DebugConsoleDrawer|import\(/);
    }
    const enabled = await buildMount("1");
    assert.match(enabled.get("DebugConsoleDrawer") ?? "", /DRAWER_BODY/, "opted-in build must emit the drawer as its own chunk");
    assert.doesNotMatch(enabled.get("entry") ?? "", /DRAWER_BODY/, "drawer must not be inlined in the entry");
  });

  it("keeps every production module off ui/debug except App's lazy mount", () => {
    const offenders: string[] = [];
    for (const rel of fs.readdirSync(SRC, { recursive: true, encoding: "utf8" })) {
      const posix = rel.replaceAll("\\", "/");
      if (!/\.tsx?$/.test(posix) || posix.startsWith("ui/debug/")) continue;
      for (const m of readSrc(posix).matchAll(/(?:from|import)\s*\(?\s*["']([^"']*\bdebug\/[^"']*)["']/g)) {
        offenders.push(`${posix} -> ${m[1]}`);
      }
    }
    assert.deepEqual(offenders, ["App.tsx -> ./ui/debug/DebugConsoleMount.js"]);
  });
});

describe("T-131 FightScreen injection seam", () => {
  const playback = JSON.parse('{"fight_id":"debug:t131"}') as FightPlaybackView;
  const base = { schema_version: 1, archetypes: [], arts: {}, wards: {}, special: {}, talismans: {}, tribulation_bosses: {} };
  afterEach(() => clearDebugFightStore());

  it("delivers queued and live debug fights, with custom flipbook recipes, through fight_injection", () => {
    const spec = { key: "fb", flipbookPath: "/x.webp", cols: 4, rows: 4, durationMs: 800, side: "A" } as const;
    setPendingDebugFight(playback, spec);
    const queued = consumeFightInjection("debug:t131");
    assert.equal(queued?.playback.fight_id, "debug:t131");
    assert.ok("fb" in (queued?.extendVfxRecipes(base).arts ?? {}));
    assert.deepEqual(base.arts, {}, "shared recipe bundle must not be mutated");

    const live: string[] = [];
    const unsubscribe = subscribeFightInjection((inj) => live.push(inj.playback.fight_id));
    dispatchDebugFight(playback);
    unsubscribe();
    dispatchDebugFight(playback);
    assert.deepEqual(live, ["debug:t131"]);
  });

  it("yields nothing when no provider registered, as in retail builds", async () => {
    const { consumeDebugFight } = await import("../src/ui/debug/debug_fight_store.js");
    setPendingDebugFight(playback);
    registerFightInjectionProvider(null);
    assert.equal(consumeFightInjection("debug:t131"), null);
    assert.ok(consumeDebugFight("debug:t131") !== null, "queue itself is untouched");
  });
});

describe("T-131 sandbox taint guard (RC24-075)", () => {
  const CHEATS = [
    "heal", "realm 2", "stones 900", "add_stones 5", "dao_points 1", "mastery_points 1", "tp l3", "event evt_x", "give_item herb",
  ];

  it("refuses every cheat command on a clean save without sending any command", async () => {
    for (const line of CHEATS) {
      const host = makeHost();
      const res = await executeDebugCommand(line, host.hooks);
      assert.equal(res.ok, false, `${line} must be refused`);
      assert.equal(host.sent.length, 0, `${line} must not touch the save`);
      assert.match(textOf(res), /not in sandbox mode[\s\S]*sandbox confirm[\s\S]*--sandbox/);
    }
  });

  it("enables sandbox only through 'sandbox confirm'; bare 'sandbox' just warns", async () => {
    const host = makeHost();
    const status = await executeDebugCommand("sandbox", host.hooks);
    assert.match(textOf(status), /OFF[\s\S]*WARNING/);
    assert.equal((await executeDebugCommand("sandbox yes", host.hooks)).ok, false);
    assert.equal(host.sent.length, 0);

    const confirmed = await executeDebugCommand("sandbox confirm", host.hooks);
    assert.match(textOf(confirmed), /SANDBOX ENABLED/);
    assert.deepEqual(host.sent.map((c) => c.kind), ["enable_sandbox_mode"]);
    await executeDebugCommand("sandbox confirm", host.hooks);
    assert.equal(host.sent.length, 1, "already-sandbox save must not be re-tainted");
    assert.equal((await executeDebugCommand("heal", host.hooks)).ok, true);
  });

  it("accepts a one-shot --sandbox flag, reports the taint, and never taints on a typo", async () => {
    const host = makeHost();
    assert.equal((await executeDebugCommand("stones abc --sandbox", host.hooks)).ok, false);
    assert.equal(host.sent.length, 0);
    const res = await executeDebugCommand("add_stones --sandbox 25", host.hooks);
    assert.equal(res.ok, true);
    assert.match(res.lines[0]?.text ?? "", /SANDBOX ENABLED/);
    assert.deepEqual(host.sent.map((c) => (c.kind === "god_mode_op" ? `${c.op}:${c.amount}` : c.kind)), [
      "enable_sandbox_mode",
      "grant_stones:25",
    ]);
  });

  it("does not run the cheat when enabling sandbox fails", async () => {
    const host = makeHost();
    const attempted: string[] = [];
    const res = await executeDebugCommand("heal --sandbox", {
      ...host.hooks,
      dispatchCommand: async (command: Command) => {
        attempted.push(command.kind);
        return { ok: false, message: "host refused", errorCode: "x" };
      },
    });
    assert.equal(res.ok, false);
    assert.match(textOf(res), /host refused/);
    assert.deepEqual(attempted, ["enable_sandbox_mode"]);
  });
});

describe("T-131 advance", () => {
  it("steps a detached observer without asking for an embodied player or sandbox", async () => {
    const host = makeHost({ playerId: null, observerMode: true });
    const res = await executeDebugCommand("advance 3", host.hooks);
    assert.equal(res.ok, true);
    assert.match(textOf(res), /Advanced 3 season\(s\) as observer/);
    assert.deepEqual(host.sent, Array(3).fill({ kind: "pass_season", observer_only: true }));
    assert.ok(!host.views.includes("character_detail"));
  });

  it("steps an embodied player normally and refuses with no world", async () => {
    const host = makeHost();
    await executeDebugCommand("advance", host.hooks);
    assert.deepEqual(host.sent, [{ kind: "pass_season", observer_only: false }]);
    const empty = makeHost({ living: 0, playerId: null });
    assert.equal((await executeDebugCommand("advance", empty.hooks)).ok, false);
    assert.equal(empty.sent.length, 0);
  });
});

describe("T-131 status pill", () => {
  const pill = async (init: Partial<HostState>, fightOpen = false): Promise<string> =>
    formatConsoleStatus(await fetchConsoleWorldStatus(makeHost(init).hooks.fetchView), fightOpen);

  it("reflects live host state", async () => {
    assert.equal(await pill({ living: 0, playerId: null }), "NO WORLD");
    assert.equal(await pill({}), "READY");
    assert.equal(await pill({ sandbox: true }), "SANDBOX");
    assert.equal(await pill({ playerId: null }), "OBSERVER");
    assert.equal(await pill({}, true), "FIGHT OPEN");
    assert.equal(await pill({ playerId: null, sandbox: true }, true), "OBSERVER · SANDBOX · FIGHT OPEN");
    const unreachable = await fetchConsoleWorldStatus(() => Promise.reject(new Error("closed")));
    assert.equal(formatConsoleStatus(unreachable, false), "NO WORLD");
  });
});

describe("T-131 Tab autocomplete cycling", () => {
  const press = (start: string, dirs: readonly (1 | -1)[]): string[] => {
    let line = start;
    let cycle: ReturnType<typeof stepAutocomplete>["cycle"] = null;
    return dirs.map((dir) => {
      const step = stepAutocomplete(line, {}, cycle, dir);
      ({ line, cycle } = step);
      return line;
    });
  };

  it("lists first, then cycles forward, backward, and around the ends", () => {
    assert.deepEqual(press("ward ", [1, 1, 1, -1]), ["ward ", "ward raise", "ward absorb", "ward raise"]);
    assert.deepEqual(press("ward ", [-1, -1, 1]), ["ward ", "ward list", "ward raise"]);
    assert.deepEqual(press("fight dummy tier3", [1, 1, 1]), ["fight dummy tier3", "fight dummy tier3_all", "fight dummy tier3"]);
  });

  it("completes the common prefix first and changes the line on every later press", () => {
    assert.deepEqual(press("vf", [1, 1, 1]), ["vfx", "vfx_flipbook", "vfx"]);
    assert.deepEqual(press("sty", [1]), ["style "]);
  });

  it("restarts after the user edits the line", () => {
    const first = stepAutocomplete("ward ", {}, null, 1);
    const second = stepAutocomplete(first.line, {}, first.cycle, 1);
    assert.equal(second.line, "ward raise");
    assert.equal(stepAutocomplete("ward s", {}, second.cycle, 1).line, "ward shatter");
  });

  it("marks the current match and pages hints beyond the first eight", () => {
    const total = computeAutocomplete("open ").candidates.length;
    let step = stepAutocomplete("open ", {}, null, 1);
    assert.match(step.hintsText, new RegExp(`\\(\\+${total - 8} more\\)`));
    for (let i = 0; i < 9; i += 1) step = stepAutocomplete(step.line, {}, step.cycle, 1);
    const ninth = computeAutocomplete("open ").candidates[8]?.label ?? "";
    assert.equal(step.line, `open ${ninth}`);
    assert.ok(step.hintsText.includes(`[${ninth}]`));
  });
});

describe("T-131 drawer height cap", () => {
  it("never exceeds 280px in either size", () => {
    const css = readSrc("ui/debug/debug_console.css");
    const rule = (selector: string): string => css.split(`${selector} {`)[1]?.split("}")[0] ?? "";
    const drawer = rule(".ttd-debug-console");
    assert.match(drawer, /[^-]height: min\(32vh, 280px\);/);
    assert.match(drawer, /max-height: 280px;/);
    const px = [...(drawer + rule(".ttd-debug-console--compact")).matchAll(/height: (\d+)px/g)].map((m) => Number(m[1]));
    assert.ok(px.length >= 3 && px.every((v) => v <= 280), `heights: ${px.join(", ")}`);
  });
});
