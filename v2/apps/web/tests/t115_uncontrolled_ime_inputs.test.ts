/**
 * T-115 (RC24-118): every text/search input in the web app is Vietnamese-IME safe.
 *
 * - A TypeScript-AST audit (independent of the Python lint) proves no raw controlled text input remains.
 * - `ImeValueSync` separates echoes of typed text from programmatic resets, including mid-composition.
 * - `v2_check.py --only banned` rejects a synthetic controlled input and honours documented waivers.
 *
 * Real-browser IME, caret, and reset behaviour is covered by `t115_uncontrolled_ime_inputs.spec.ts`.
 */
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const TOOLS_DIR = path.resolve(HERE, "../../../tools");

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.{1,2}\//.test(specifier) && specifier.endsWith(".js") && context.parentURL) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (!url.endsWith(".tsx")) return nextLoad(url, context);
    const out = ts.transpileModule(fs.readFileSync(fileURLToPath(url), "utf8"), {
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: out.outputText, shortCircuit: true };
  },
});

const { ImeValueSync } = await import("../src/ui/input/ime_value_sync.js");
const { UncontrolledTextInput } = await import("../src/ui/input/UncontrolledTextInput.js");

const NON_TEXT_TYPES = new Set(["number", "range", "checkbox", "radio", "file", "color", "date", "hidden", "button", "submit"]);

/** Lists `file:line` of every raw text `<input value>` / `<textarea value>` in a TSX source. */
function auditControlledTextInputs(fileName: string, source: string): string[] {
  const sf = ts.createSourceFile(fileName, source, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TSX);
  const hits: string[] = [];
  const visit = (node: ts.Node): void => {
    if (ts.isJsxSelfClosingElement(node) || ts.isJsxOpeningElement(node)) {
      const tag = node.tagName.getText(sf);
      if (tag === "input" || tag === "textarea") {
        const attrs = new Map(
          node.attributes.properties.filter(ts.isJsxAttribute).map((a) => [a.name.getText(sf), a.initializer] as const),
        );
        const typeInit = attrs.get("type");
        const isNonText = tag === "input" && typeInit !== undefined && ts.isStringLiteral(typeInit) && NON_TEXT_TYPES.has(typeInit.text);
        if (attrs.has("value") && !isNonText) {
          hits.push(`${fileName}:${sf.getLineAndCharacterOfPosition(node.getStart(sf)).line + 1}`);
        }
      }
    }
    ts.forEachChild(node, visit);
  };
  visit(sf);
  return hits;
}

/** Runs the real `v2_check.py` scanner over synthetic source. */
function lint(source: string): string[] {
  const code =
    "import json,sys; sys.path.insert(0, sys.argv[1]); import v2_check; " +
    "print(json.dumps(v2_check.scan_controlled_text_inputs('x.tsx', sys.stdin.buffer.read().decode('utf-8'))))";
  for (const python of ["python", "python3"]) {
    const run = spawnSync(python, ["-I", "-B", "-c", code, TOOLS_DIR], { input: source, encoding: "utf8" });
    if (run.error !== undefined) continue;
    assert.equal(run.status, 0, run.stderr);
    return JSON.parse(run.stdout) as string[];
  }
  throw new Error("python is required to exercise the v2_check.py IME lint");
}

describe("T-115: no raw controlled text inputs remain", () => {
  it("finds zero controlled text/search inputs or textareas in src/", () => {
    const files = fs.readdirSync(SRC, { recursive: true, encoding: "utf8" }).filter((f) => f.endsWith(".tsx"));
    assert.ok(files.length > 100, "audit must actually walk src/");
    assert.deepEqual(files.flatMap((f) => auditControlledTextInputs(f, fs.readFileSync(path.join(SRC, f), "utf8"))), []);
    assert.deepEqual(auditControlledTextInputs("x.tsx", 'const a = <input type="text" value={x} />;'), ["x.tsx:1"]);
  });

  it("keeps all 22 migrated sites on mirrored UncontrolledTextInput", () => {
    const sites: Readonly<Record<string, number>> = {
      "ui/debug/DebugConsoleDrawer.tsx": 1,
      "ui/hud/ObserverWatchlistPopover.tsx": 1,
      "ui/overlays/god_mode_ripples_tab.tsx": 1,
      "ui/overlays/god_mode_world_forge_tab.tsx": 12,
      "ui/windows/character/CharacterBioChronicleSection.tsx": 1,
      "ui/windows/character/CharacterInteractParamBar.tsx": 2,
      "ui/windows/provinces/ProvinceGreatProjectsSection.tsx": 1,
      "ui/windows/relationships/RelationshipsHeader.tsx": 1,
      "ui/windows/sect/SectRosterSection.tsx": 1,
      "ui/windows/succession/SuccessionRebirthPanel.tsx": 1,
    };
    for (const [rel, count] of Object.entries(sites)) {
      const src = fs.readFileSync(path.join(SRC, rel), "utf8");
      assert.equal(src.match(/<UncontrolledTextInput\b/g)?.length, count, rel);
      assert.equal(src.match(/\bsyncValue=/g)?.length, count, `${rel} must mirror state via syncValue`);
      assert.equal(src.match(/\bonRawInput=/g)?.length, count, `${rel} must report typing via onRawInput`);
    }
  });

  it("server-renders the mirrored value, test id, and style", () => {
    const html = renderToStaticMarkup(
      createElement(UncontrolledTextInput, { syncValue: "Nguye\u0302\u0303n", "data-testid": "t", style: { width: 90 }, type: "search" }),
    );
    assert.match(html, /value="Nguyễn"/);
    assert.match(html, /data-testid="t"/);
    assert.match(html, /style="width:90px"/);
    assert.doesNotMatch(html, /maxlength/i);
  });
});

describe("T-115: ImeValueSync", () => {
  const field = (value = ""): { value: string; writes: string[] } => {
    const writes: string[] = [];
    let current = value;
    return {
      writes,
      get value() { return current; },
      set value(v: string) { writes.push(v); current = v; },
    };
  };
  /** Simulates the browser changing the field natively, without going through the sync. */
  const typeNative = (el: { value: string; writes: string[] }, sync: InstanceType<typeof ImeValueSync>, v: string): void => {
    el.value = v;
    el.writes.pop();
    sync.noteInput(v);
  };

  it("never writes back Unikey Backspace + WM_CHAR echoes, even when they arrive late", () => {
    const el = field();
    const sync = new ImeValueSync();
    const burst = ["N", "Ng", "Ngu", "Nguy", "Nguye", "Nguy", "Nguyê", "Nguy", "Nguyễ", "Nguyễn"];
    for (const v of burst) typeNative(el, sync, v);
    for (const v of burst) assert.equal(sync.sync(el, v, false), "echo");
    assert.equal(el.value, "Nguyễn");
    assert.deepEqual(el.writes, []);
  });

  it("accepts a batched parent that only renders the latest keystroke", () => {
    const el = field();
    const sync = new ImeValueSync();
    for (const v of ["a", "ab", "abc"]) typeNative(el, sync, v);
    assert.equal(sync.sync(el, "abc", false), "echo");
    assert.equal(sync.sync(el, "ab", false), "written", "older text is no longer an echo once superseded");
  });

  it("applies programmatic resets (Clear, map pick, world switch) and NFC-normalizes them", () => {
    const el = field();
    const sync = new ImeValueSync();
    typeNative(el, sync, "Lâm");
    assert.equal(sync.sync(el, "Lâm", false), "echo");
    assert.equal(sync.sync(el, "", false), "written");
    assert.equal(el.value, "");
    assert.equal(sync.sync(el, "Tie\u0302u", false), "written");
    assert.equal(el.value, "Tiêu");
    assert.equal(sync.sync(el, "Tiêu", false), "unchanged");
  });

  it("does not clobber an active composition and applies the deferred reset when it ends", () => {
    const el = field("Tiê");
    const sync = new ImeValueSync();
    sync.beginComposition(el);
    assert.equal(sync.sync(el, "l42", true), "deferred");
    assert.equal(el.value, "Tiê");
    assert.equal(sync.endComposition(el), null);
    assert.equal(el.value, "l42");
  });

  it("lets text typed after a deferred reset win", () => {
    const el = field("Tiê");
    const sync = new ImeValueSync();
    sync.beginComposition(el);
    sync.sync(el, "", true);
    typeNative(el, sync, "Tiêu");
    assert.equal(sync.sync(el, "Tiêu", true), "echo");
    assert.equal(sync.endComposition(el), null);
    assert.equal(el.value, "Tiêu");
  });

  it("reports final composed text only when no input event carried it", () => {
    const el = field("a");
    const sync = new ImeValueSync();
    sync.beginComposition(el);
    assert.equal(sync.endComposition(el), null, "a cancelled composition reports nothing");
    sync.beginComposition(el);
    el.value = "â";
    assert.equal(sync.endComposition(el), "â");
    assert.equal(sync.sync(el, "â", false), "echo");
  });

  it("forgets un-echoed keystrokes on blur so a later identical reset still lands", () => {
    const el = field();
    const sync = new ImeValueSync();
    for (const v of ["s1", "s"]) typeNative(el, sync, v);
    sync.settle(el);
    assert.equal(sync.sync(el, "s1", false), "written");
    assert.equal(el.value, "s1");
  });
});

describe("T-115: v2_check.py IME lint", () => {
  it("rejects synthetic controlled text inputs and accepts safe or waived ones", () => {
    const bad = [
      '<input type="text" value={x} />',
      "<input value={x} onChange={(e) => set(e.target.value.replace(/`/g, \"\"))} type='search' />",
      "<textarea value={x}></textarea>",
    ];
    const good = [
      '<input type="number" value={x} />',
      '<input type="text" defaultValue={x} />',
      "<UncontrolledTextInput syncValue={x} onRawInput={setX} />",
      '{/* IME-WAIVER: read-only share code, never typed into */}\n<input type="text" value={x} readOnly />',
    ];
    const hits = lint([...bad, ...good].join("\n"));
    assert.deepEqual(hits.map((h) => h.split(": ")[0]), ["x.tsx:1", "x.tsx:2", "x.tsx:3"]);
    assert.match(hits[0] ?? "", /banned controlled text '<input value=\.\.\.>'/);
  });
});
