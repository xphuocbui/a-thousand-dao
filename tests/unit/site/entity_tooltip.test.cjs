"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const TOOLTIP_PATH = path.resolve(__dirname, "../../../site/assets/entity_tooltip.js");
const TOOLTIP_SRC = fs.readFileSync(TOOLTIP_PATH, "utf8");

function makeClassList() {
  const set = new Set();
  return {
    add(...cls) {
      for (const c of cls) set.add(c);
    },
    remove(...cls) {
      for (const c of cls) set.delete(c);
    },
    contains(c) {
      return set.has(c);
    }
  };
}

function makeElement(tagName) {
  const listeners = new Map();
  const attrs = new Map();
  const children = [];
  let innerHtmlVal = "";
  let idVal = "";

  const el = {
    tagName: String(tagName || "DIV").toUpperCase(),
    get id() {
      return idVal;
    },
    set id(v) {
      idVal = String(v || "");
      attrs.set("id", idVal);
    },
    src: "",
    async: false,
    className: "",
    classList: makeClassList(),
    style: {},
    scrollTop: 0,
    textContent: "",
    parentNode: null,
    children,
    onload: null,
    onerror: null,
    get innerHTML() {
      return innerHtmlVal;
    },
    set innerHTML(html) {
      innerHtmlVal = String(html || "");
      // Create minimal sub-elements referenced by sheet/footer querySelector calls
      children.length = 0;
      const idMatches = [...innerHtmlVal.matchAll(/id="([^"]+)"/g)];
      for (const m of idMatches) {
        const sub = makeElement("div");
        sub.id = m[1];
        sub.parentNode = el;
        children.push(sub);
      }
    },
    setAttribute(k, v) {
      attrs.set(k, String(v));
      if (k === "id") idVal = String(v);
    },
    getAttribute(k) {
      return attrs.has(k) ? attrs.get(k) : null;
    },
    hasAttribute(k) {
      return attrs.has(k);
    },
    removeAttribute(k) {
      attrs.delete(k);
    },
    appendChild(child) {
      if (child.parentNode && child.parentNode !== el) {
        child.parentNode.removeChild(child);
      }
      child.parentNode = el;
      children.push(child);
      return child;
    },
    removeChild(child) {
      const idx = children.indexOf(child);
      if (idx >= 0) {
        children.splice(idx, 1);
        child.parentNode = null;
      }
      return child;
    },
    remove() {
      if (el.parentNode) el.parentNode.removeChild(el);
    },
    contains(target) {
      if (target === el) return true;
      for (const ch of children) {
        if (ch.contains(target)) return true;
      }
      return false;
    },
    querySelector(sel) {
      if (sel.startsWith("#")) {
        const wantId = sel.slice(1);
        for (const ch of children) {
          if (ch.id === wantId) return ch;
          const nested = ch.querySelector(sel);
          if (nested) return nested;
        }
        return null;
      }
      const srcMatch = sel.match(/^script\[src\*="([^"]+)"\]$/);
      if (srcMatch) {
        const needle = srcMatch[1];
        for (const ch of children) {
          if (ch.tagName === "SCRIPT" && String(ch.src || "").includes(needle)) return ch;
          const nested = ch.querySelector(sel);
          if (nested) return nested;
        }
      }
      return null;
    },
    addEventListener(type, fn, opts) {
      if (!listeners.has(type)) listeners.set(type, []);
      listeners.get(type).push({ fn, once: Boolean(opts && opts.once) });
    },
    dispatch(type, ev = {}) {
      if (type === "load" && typeof el.onload === "function") el.onload(ev);
      if (type === "error" && typeof el.onerror === "function") el.onerror(ev);
      const list = (listeners.get(type) || []).slice();
      for (const rec of list) {
        if (rec.once) {
          const arr = listeners.get(type);
          const idx = arr.indexOf(rec);
          if (idx >= 0) arr.splice(idx, 1);
        }
        rec.fn(ev);
      }
    },
    focus() {},
    getBoundingClientRect() {
      return { top: 10, left: 10, right: 100, bottom: 30, width: 90, height: 20 };
    }
  };
  return el;
}

function createTooltipEnv() {
  const head = makeElement("head");
  const body = makeElement("body");
  const root = makeElement("html");
  root.appendChild(head);
  root.appendChild(body);

  const appendedScripts = [];
  const origHeadAppend = head.appendChild.bind(head);
  head.appendChild = (child) => {
    if (child.tagName === "SCRIPT") appendedScripts.push(child);
    return origHeadAppend(child);
  };

  const doc = {
    readyState: "complete",
    head,
    body,
    documentElement: { clientWidth: 1280, clientHeight: 800 },
    activeElement: body,
    createElement: (tag) => makeElement(tag),
    querySelector: (sel) => root.querySelector(sel),
    addEventListener() {}
  };

  const sandbox = {
    document: doc,
    innerWidth: 1280,
    innerHeight: 800,
    addEventListener() {},
    setTimeout(fn) {
      // Run deterministically only when needed; do not leave real Node timers open
      return { fn };
    },
    clearTimeout() {},
    SiteShell: {
      getLang: () => "en",
      pageUrl: (rel) => "../" + rel,
      mediaUrl: (rel) => "../media/" + rel
    },
    console,
    Date,
    Math,
    Map,
    Set,
    Array,
    Object,
    String,
    Number,
    Boolean,
    RegExp,
    Promise,
    encodeURIComponent
  };
  sandbox.window = sandbox;
  sandbox.globalThis = sandbox;
  vm.createContext(sandbox);
  vm.runInContext(TOOLTIP_SRC, sandbox, { filename: TOOLTIP_PATH });

  return {
    ET: sandbox.EntityTooltip,
    window: sandbox,
    document: doc,
    head,
    body,
    appendedScripts
  };
}

function flushMicrotasks() {
  return new Promise((resolve) => setImmediate(resolve));
}

test("concurrent ensureBundleForType calls deduplicate to one <script> and resolve together", async () => {
  const env = createTooltipEnv();

  const p1 = env.ET.ensureBundleForType("art");
  const p2 = env.ET.ensureBundleForType("item"); // also maps to "codex"
  assert.strictEqual(p1, p2, "concurrent calls for same bundle must share one Promise");
  assert.strictEqual(env.appendedScripts.length, 1);

  env.window.CODEX_DATA = {
    tabs: {
      arts: [{ id: "flying-sword", name: { en: "Flying Sword", vi: "Phi Kiếm" } }]
    }
  };
  env.appendedScripts[0].dispatch("load");

  const [r1, r2] = await Promise.all([p1, p2]);
  assert.strictEqual(r1, true);
  assert.strictEqual(r2, true);
  assert.strictEqual(env.ET.canResolve("art", "flying-sword"), true);
});

test("script error removes failed <script> so retry appends a fresh <script> and resolves", async () => {
  const env = createTooltipEnv();

  const pFail = env.ET.ensureBundleForType("art");
  assert.strictEqual(env.appendedScripts.length, 1);
  const firstScript = env.appendedScripts[0];
  assert.strictEqual(env.head.children.includes(firstScript), true);

  // Trigger network/script load error
  firstScript.dispatch("error");
  const ok1 = await pFail;
  assert.strictEqual(ok1, false);
  assert.strictEqual(env.head.children.includes(firstScript), false, "failed script must be removed from DOM");

  // Retry must append a brand-new <script> element rather than hanging on the failed one
  const pRetry = env.ET.ensureBundleForType("art");
  assert.strictEqual(env.appendedScripts.length, 2);
  const secondScript = env.appendedScripts[1];
  assert.notStrictEqual(secondScript, firstScript);
  assert.strictEqual(env.head.children.includes(secondScript), true);

  env.window.CODEX_DATA = {
    tabs: {
      arts: [{ id: "flying-sword", name: { en: "Flying Sword", vi: "Phi Kiếm" } }]
    }
  };
  secondScript.dispatch("load");

  const ok2 = await pRetry;
  assert.strictEqual(ok2, true);
  assert.strictEqual(env.ET.canResolve("art", "flying-sword"), true);
});

test("missing global after script load resolves false, cleans up script, and allows retry", async () => {
  const env = createTooltipEnv();

  // Unknown type resolves false without inserting any script
  assert.strictEqual(await env.ET.ensureBundleForType("nonexistent_type"), false);
  assert.strictEqual(env.appendedScripts.length, 0);

  // Script loads but fails to populate window.CODEX_DATA
  const p1 = env.ET.ensureBundleForType("art");
  assert.strictEqual(env.appendedScripts.length, 1);
  const s1 = env.appendedScripts[0];
  s1.dispatch("load");
  assert.strictEqual(await p1, false);
  assert.strictEqual(env.head.children.includes(s1), false, "script with missing global must be cleaned up");

  // Subsequent retry creates a fresh script and succeeds when global is populated
  const p2 = env.ET.ensureBundleForType("art");
  assert.strictEqual(env.appendedScripts.length, 2);
  env.window.CODEX_DATA = {
    tabs: {
      arts: [{ id: "flying-sword", name: { en: "Flying Sword", vi: "Phi Kiếm" } }]
    }
  };
  env.appendedScripts[1].dispatch("load");
  assert.strictEqual(await p2, true);
});

test("openSheet A -> B out-of-order resolution ignores stale A completion", async () => {
  const env = createTooltipEnv();

  // Open A ("art" -> loads codex), then immediately open B ("dao" -> loads dao)
  env.ET.openSheet("art", "art_alpha");
  assert.strictEqual(env.appendedScripts.length, 1);
  const codexScript = env.appendedScripts[0];
  assert.match(codexScript.src, /codex\.data\.js/);

  env.ET.openSheet("dao", "dao_beta");
  assert.strictEqual(env.appendedScripts.length, 2);
  const daoScript = env.appendedScripts[1];
  assert.match(daoScript.src, /dao\.data\.js/);

  const sheetEl = env.body.querySelector("#siteEntitySheet");
  const bodyEl = sheetEl.querySelector("#siteEntitySheetBody");

  // B resolves first
  env.window.DAO_DATA = {
    ways: [{ id: "dao_beta", name: "Thunder Dao", title: "Way of Storms", gloss: "Lightning mastery" }]
  };
  daoScript.dispatch("load");
  await flushMicrotasks();

  const htmlAfterB = bodyEl.innerHTML;
  assert.match(htmlAfterB, /Thunder Dao/);

  // Stale A resolves AFTER B — must be ignored!
  env.window.CODEX_DATA = {
    tabs: {
      arts: [{ id: "art_alpha", name: { en: "Stale Alpha Sword", vi: "Kiếm Cũ" } }]
    }
  };
  codexScript.dispatch("load");
  await flushMicrotasks();

  assert.strictEqual(bodyEl.innerHTML, htmlAfterB, "stale A resolution must not overwrite active B sheet");
  assert.doesNotMatch(bodyEl.innerHTML, /Stale Alpha Sword/);
});

test("closeSheet before async bundle resolution prevents late DOM mutation", async () => {
  const env = createTooltipEnv();

  env.ET.openSheet("art", "art_alpha");
  assert.strictEqual(env.appendedScripts.length, 1);
  const codexScript = env.appendedScripts[0];

  const sheetEl = env.body.querySelector("#siteEntitySheet");
  const bodyEl = sheetEl.querySelector("#siteEntitySheetBody");
  const loadingHtml = bodyEl.innerHTML;
  assert.match(loadingHtml, /et-loading/);

  // User closes the sheet while bundle is still in flight
  env.ET.closeSheet();
  assert.strictEqual(sheetEl.getAttribute("aria-hidden"), "true");
  assert.strictEqual(sheetEl.classList.contains("open"), false);

  // Bundle finishes loading later
  env.window.CODEX_DATA = {
    tabs: {
      arts: [{ id: "art_alpha", name: { en: "Late Alpha Sword", vi: "Kiếm Muộn" } }]
    }
  };
  codexScript.dispatch("load");
  await flushMicrotasks();

  assert.strictEqual(sheetEl.getAttribute("aria-hidden"), "true");
  assert.strictEqual(sheetEl.classList.contains("open"), false);
  assert.strictEqual(bodyEl.innerHTML, loadingHtml, "closed sheet must not be mutated by late resolution");
  assert.doesNotMatch(bodyEl.innerHTML, /Late Alpha Sword/);
});
