/**
 * T-087 (`CL-06`) Codex Web UI: World History counters and `New This Life`, typed eligibility and root tiers,
 * `Ctrl+F` search with virtualized scroll-to-match, and the compact/expanded scroll rail with its hover cards.
 *
 * The pure modules and the mounted parts run here; `t087_codex_web_ui.spec.ts` plays the whole window in a browser.
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type { AchievementEligibilityDto, CodexAchievementDto, CodexEntryDto, CodexStateView, PastLifeDto } from "@ttd/bridge-types";
import type { CodexRailItem } from "../src/ui/windows/codex/CodexScrollRail.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const file of [`${base}.ts`, `${base}.tsx`]) {
        if (fs.existsSync(file)) return nextResolve(pathToFileURL(file).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (!url.startsWith("file:") || !url.endsWith(".tsx")) return nextLoad(url, context);
    const out = ts.transpileModule(fs.readFileSync(fileURLToPath(url), "utf8"), {
      fileName: fileURLToPath(url),
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: out.outputText, shortCircuit: true };
  },
});

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();
const { createElement, useCallback, useRef } = await import("react");
const { renderToStaticMarkup } = await import("react-dom/server");
const { CodexLifeLedger, isKnownCodexEntry } = await import("../src/ui/windows/codex/codex_life_ledger.js");
const { buildEligibilityModel, formatPlaythroughMode, normalizeRootTiers } = await import("../src/ui/windows/codex/codex_eligibility.js");
const { achievementSearchDocs, entrySearchDocs, findCodexMatches, lifeSearchDocs, stepMatchIndex } = await import("../src/ui/windows/codex/codex_search.js");
const { CODEX_ELEVEN_SCROLLS, formatCodexEntryTitle } = await import("../src/ui/windows/codex/codex_helpers.js");
const { CodexScrollRail, buildScrollTooltip, isCompactCodexRail } = await import("../src/ui/windows/codex/CodexScrollRail.js");
const { CodexBookPane } = await import("../src/ui/windows/codex/CodexBookPane.js");
const { CodexOriginsTab, orderAchievements, parseAchievements } = await import("../src/ui/windows/codex/CodexTabs.js");
const { CodexVirtualList } = await import("../src/ui/windows/codex/CodexVirtualList.js");
const { CodexSearchBar, formatMatchCount } = await import("../src/ui/windows/codex/CodexSearchBar.js");
const { useCodexSearch } = await import("../src/ui/windows/codex/use_codex_search.js");
const {
  advanceWindowTooltipForTest, closeAllWindowTooltips, hoverWindowTooltip, isWindowTooltipLocked, isWindowTooltipOpen, openWindowTooltipImmediate,
} = await import("../src/ui/components/WindowTooltipPortal.js");
const { pushModalEscLayer } = await import("../src/ui/overlays/modal_focus.js");
const { routeEsc } = await import("../src/ui/shell/esc_router.js");
const { fold } = await import("../src/l10n/text_norm.js");

const HISTORY_TOTAL = 1_011;

const entry = (n: number, over: Partial<CodexEntryDto> = {}): CodexEntryDto => ({
  entry_id: `history:C${n}`, book: "history", title: "???", summary: "", state: "unknown", ...over,
});
const knownEntry = (n: number, summary = `Chronicle ${n}`): CodexEntryDto => entry(n, { title: `Y${n}: sect_founded`, summary, state: "known" });

const ELIGIBLE: AchievementEligibilityDto = {
  can_earn_normal: true, can_earn_one_life: true, can_earn_tribulation: true, birth_mode: "thien_dinh", cheated: false,
  playthrough_mode: "one_life", death_reloaded: false, tribulation_enabled: true, reasons: [],
};
const ACHIEVEMENTS: readonly CodexAchievementDto[] = [
  { id: "duel", name: "First Duel", unlocked: true, category: "combat_rankings", desc: "Win a duel." },
  { id: "ngu_can_hoa_than", name: "Ngũ Phẩm Hóa Thần", unlocked: false, category: "realms_roots", desc: "Reach Hóa Thần with every root tier." },
  { id: "truc_co", name: "Trúc Cơ Thành Công", unlocked: true, category: "realms_roots", desc: "Reach Foundation." },
];
const life = (n: number, over: Partial<PastLifeDto> = {}): PastLifeDto => ({
  life_number: n, name: `Life ${n}`, origin_id: "tan_tu", peak_realm: "Qi Refining", years_lived: 80, ending: "Old age", ...over,
});
const codex = (over: Partial<CodexStateView> = {}): CodexStateView => ({
  books: ["history"], discovered_count: 1, total_count: HISTORY_TOTAL, achievements: [], unlocked_origins: ["tan_tu"], entries: [], past_lives: [],
  achievements_total: ACHIEVEMENTS.length, achievement_rows: [...ACHIEVEMENTS], eligibility: ELIGIBLE, eligibility_ok: true, hoa_than_root_tiers: [], ...over,
});

describe("T-087 World History and New This Life", () => {
  const observe = (ledger: InstanceType<typeof CodexLifeLedger>, lifeKey: string | null, entries: readonly CodexEntryDto[], recordsCodex = true): string[] =>
    [...ledger.observe({ lifeKey, entries, recordsCodex })].sort();

  it("marks only entries that become known while the same life is played", () => {
    const ledger = new CodexLifeLedger();
    assert.deepEqual(observe(ledger, "w1:p1", [knownEntry(1), entry(2), entry(3)]), [], "carried-over knowledge is not new");
    const next = [knownEntry(1), knownEntry(2), entry(3, { state: "seen" })];
    assert.deepEqual(observe(ledger, "w1:p1", next), ["history:C2"], "a rumour (seen) is not a discovery");
    assert.deepEqual(observe(ledger, "w1:p1", next), ["history:C2"], "the same snapshot changes nothing");
    assert.deepEqual(observe(ledger, "w1:p1", [knownEntry(1), knownEntry(2), knownEntry(3)]), ["history:C2", "history:C3"]);
  });

  it("starts over for an heir, a reborn life or another world, and forgets rolled-back finds", () => {
    const ledger = new CodexLifeLedger();
    observe(ledger, "w1:p1", [entry(1)]);
    assert.deepEqual(observe(ledger, "w1:p1", [knownEntry(1)]), ["history:C1"]);
    assert.deepEqual(observe(ledger, null, [knownEntry(1)]), [], "nobody is playing");
    assert.deepEqual(observe(ledger, "w1:p1", [entry(1)]), [], "a checkpoint rollback takes the find back");
    assert.deepEqual(observe(ledger, "w1:p1", [knownEntry(1)]), ["history:C1"]);
    assert.deepEqual(observe(ledger, "w1:p2", [knownEntry(1)]), [], "the heir inherits it");
    assert.deepEqual(observe(ledger, "w2:p2", [knownEntry(1), knownEntry(2)]), []);
  });

  it("follows the host's writing gate: tainted lives and non-account books record nothing", () => {
    const ledger = new CodexLifeLedger();
    observe(ledger, "w1:p1", [entry(1)], false);
    assert.deepEqual(observe(ledger, "w1:p1", [knownEntry(1)], false), []);
    assert.deepEqual(observe(ledger, "w1:p1", [knownEntry(1), { entry_id: "life:1", book: "lives", title: "A", summary: "", state: "known" }]), []);
  });

  it("shows discovered / total, the new-this-life count and one badge per new entry", () => {
    const entries = [knownEntry(1), knownEntry(2), entry(3, { title: "Y3: tale", summary: "Rumour", state: "seen" })];
    const html = renderToStaticMarkup(createElement(CodexBookPane, {
      activeBook: "history", entries, newThisLife: new Set(["history:C2"]), knownCount: 2, seenCount: 1, totalCount: HISTORY_TOTAL,
      hideUndiscovered: false, onToggleHideUndiscovered: () => undefined, lang: "en",
    }));
    assert.match(html, /Discovered: 3 \/ 1,011/);
    assert.match(html, /New this life: 1</);
    assert.ok(html.includes("codex-new-history:C2") && !html.includes("codex-new-history:C1") && html.includes("New This Life"));
  });

  it("turns the host's `Y<year>: <slug>` titles into readable ones in every locale", () => {
    const row = { book: "history", title: "Y1162: sect_founded" };
    assert.deepEqual([formatCodexEntryTitle(row, "en"), formatCodexEntryTitle(row, "vi"), formatCodexEntryTitle(row, "zh_CN")], ["Year 1162 · Sect Founded", "Năm 1162 · Lập tông", "1162年 · 立宗"]);
    assert.equal(formatCodexEntryTitle({ book: "history", title: "Y5: licence" }, "vi"), "Năm 5", "no English leaks into Vietnamese");
    assert.equal(formatCodexEntryTitle({ book: "items", title: "Y5: blade" }, "en"), "Y5: blade");
  });
});

describe("T-087 AchievementEligibilityDto and hoa_than_root_tiers", () => {
  const blocked = (over: Partial<AchievementEligibilityDto>): AchievementEligibilityDto => ({
    ...ELIGIBLE, can_earn_normal: false, can_earn_one_life: false, can_earn_tribulation: false, ...over,
  });
  const statuses = (dto: AchievementEligibilityDto): string[] => buildEligibilityModel({ eligibility: dto }, "en").tracks.map((t) => t.status);

  it("reports all three tracks exactly as the host decided them", () => {
    assert.deepEqual(statuses(ELIGIBLE), ["eligible", "eligible", "eligible"]);
    const model = buildEligibilityModel({ eligibility: { ...ELIGIBLE, playthrough_mode: "continue", can_earn_one_life: false, reasons: ["continue_mode"] } }, "en");
    assert.deepEqual(model.tracks.map((t) => t.status), ["eligible", "blocked", "eligible"]);
    assert.match(model.tracks[1]!.reasons.join(), /Continue mode/);
    assert.deepEqual([model.tracks[0]!.reasons, model.tracks[2]!.reasons], [[], []], "a One Life reason is not pinned on other tracks");
  });

  for (const [name, dto, mode, reason] of [
    ["Observer", blocked({ playthrough_mode: "observer", reasons: ["mode_observer"] }), "Mode: Observer", /Observer mode/],
    ["Sandbox", blocked({ playthrough_mode: "sandbox", reasons: ["mode_sandbox"] }), "Mode: Sandbox", /Sandbox mode/],
    ["God Mode", blocked({ playthrough_mode: "continue", reasons: ["sandbox_latched", "continue_mode"] }), "God Mode used", /God Mode has altered/],
    ["Debug tools", blocked({ cheated: true, reasons: ["cheated"] }), "Debug tools used", /Debug tools or console/],
    ["Self-made birth", blocked({ birth_mode: "tu_dinh", reasons: ["custom_birth_mode"] }), "Self-made (Tự Định)", /Self-made/],
  ] as const) {
    it(`explains a ${name} run`, () => {
      const model = buildEligibilityModel({ eligibility: dto }, "en");
      assert.ok(model.facts.some((f) => f.label === mode), JSON.stringify(model.facts));
      for (const track of model.tracks) assert.match(track.reasons.join(" "), reason, track.id);
    });
  }

  it("explains the Mortal mode, for which the host sends no code, and keeps unknown slugs readable", () => {
    const { tracks } = buildEligibilityModel({ eligibility: { ...ELIGIBLE, playthrough_mode: "mortal", can_earn_one_life: false } }, "en");
    assert.deepEqual(tracks[1]!.reasons, ["Needs a One Life playthrough; this one is Mortal."]);
    assert.equal(formatPlaythroughMode("iron_path", "en"), "Iron Path");
  });

  it("never guesses: without the DTO only the Normal track is known", () => {
    const of = (source: Parameters<typeof buildEligibilityModel>[0]): string[] => buildEligibilityModel(source, "en").tracks.map((t) => t.status);
    assert.deepEqual(of({}), ["unknown", "unknown", "unknown"]);
    assert.deepEqual(of({ eligibility: null, eligibility_ok: false }), ["blocked", "unknown", "unknown"]);
  });

  it("lights exactly the recorded root tiers, in the panel and on the mastery achievement", () => {
    assert.deepEqual(normalizeRootTiers([5, 2, 2, 0, 9]), [2, 5]);
    const html = renderToStaticMarkup(createElement(CodexOriginsTab, { data: codex({ hoa_than_root_tiers: [2, 5] }), lang: "en" }));
    const lit = [...html.matchAll(/data-tier="(\d)" data-lit="true"/g)].map((m) => m[1]);
    assert.deepEqual(lit, ["2", "5", "2", "5"]);
    assert.ok(html.includes("codex-ach-root-tier-pips"));
  });

  it("groups achievements by the host's own categories, in catalog order", () => {
    const ordered = orderAchievements(parseAchievements([], 3, ACHIEVEMENTS).items);
    assert.deepEqual(ordered.map((a) => a.id), ["ngu_can_hoa_than", "truc_co", "duel"]);
  });
});

describe("T-087 search matching", () => {
  it("counts real hits only, ignoring Vietnamese diacritics and masked entries", () => {
    const docs = entrySearchDocs([knownEntry(1, "Lãng Đào's ferry"), entry(2), knownEntry(3, "A quiet year")], "en");
    assert.deepEqual(findCodexMatches(docs, fold("lang dao"))?.map((m) => m.id), ["history:C1"]);
    assert.deepEqual(findCodexMatches(docs, fold("undiscovered")), []);
    assert.equal(findCodexMatches(docs, "  "), null);
  });

  it("covers Past Lives, achievements and origins, mapping origins to their shared row", () => {
    assert.deepEqual(findCodexMatches(lifeSearchDocs([life(1), life(2, { epitaph: "Fearless blade" })], "en"), "fearless")?.map((m) => m.id), ["life:2"]);
    const docs = achievementSearchDocs(orderAchievements(parseAchievements([], 3, ACHIEVEMENTS).items), ["tan_tu"], "en");
    assert.deepEqual(findCodexMatches(docs, "reach")?.map((m) => m.id), ["ach:ngu_can_hoa_than", "ach:truc_co"]);
    assert.deepEqual(findCodexMatches(docs, "rogue"), [{ id: "origin:tan_tu", rowKey: "origins" }]);
  });

  it("steps forwards and backwards with wrap-around", () => {
    assert.deepEqual([stepMatchIndex(0, 3, 1), stepMatchIndex(2, 3, 1), stepMatchIndex(0, 3, -1), stepMatchIndex(-1, 0, 1)], [1, 0, 2, -1]);
  });

  it("words the counter, and points to other scrolls when this one has no hit", () => {
    assert.equal(formatMatchCount({ total: 1_200, activeIndex: 2, hitsByScroll: new Map() }, "en"), "3 of 1,200");
    assert.equal(formatMatchCount({ total: 0, activeIndex: -1, hitsByScroll: new Map([["items", 4], ["lives", 0]]) }, "en"), "None here; found in 1 other scroll");
    assert.equal(formatMatchCount({ total: 0, activeIndex: -1, hitsByScroll: new Map() }, "en"), "No matches");
  });
});

describe("T-087 virtualized scroll-to-match", () => {
  const items = Array.from({ length: HISTORY_TOTAL }, (_, n) => `row-${n}`);
  const list = (rowKey: string | null, token = "t"): ReturnType<typeof createElement> => createElement(CodexVirtualList<string>, {
    items, getItemKey: (id: string) => id, estimateSize: 48, renderItem: (id: string) => createElement("p", { "data-testid": id }, id),
    scrollTarget: rowKey === null ? null : { rowKey, token }, testId: "list", ariaLabel: "rows",
  });

  it("scrolls a row that was never mounted into view, and again for the same row on a new request", async () => {
    const tree = await mountTree(list(null));
    await until(() => tree.find("row-0") !== null, "first rows");
    assert.equal(tree.find("row-900"), null, "far rows are not mounted");
    const box = tree.find("list")!;
    const scrolls: { readonly top: number; readonly behavior?: string }[] = [];
    Object.assign(box, { scrollTo: (to: { readonly top: number; readonly behavior?: string }) => { scrolls.push(to); box.scrollTop = to.top; box.dispatchEvent({ type: "scroll" }); } });
    tree.render(list("row-900", "a"));
    await until(() => tree.find("row-900") !== null, "row 900");
    assert.ok(Math.abs(scrolls[0]!.top - 900 * 48) < 100, `scrolled to ${scrolls[0]!.top}`);
    assert.equal(scrolls[0]!.behavior, "smooth");
    await settle(300);

    scrolls.length = 0;
    tree.render(list("row-900", "a"));
    await settle();
    assert.equal(scrolls.length, 0, "a plain re-render never pulls the reader back");
    box.scrollTop = 0;
    box.dispatchEvent({ type: "scroll" });
    tree.render(list("row-900", "b"));
    await until(() => scrolls.length > 0, "second visit");
    tree.unmount();
  });
});

describe("T-087 scroll rail", () => {
  const items: readonly CodexRailItem[] = CODEX_ELEVEN_SCROLLS.map((s) => ({ id: s.id, known: 1, total: HISTORY_TOTAL, ...(s.id === "history" ? { newThisLife: 1 } : {}) }));
  const rail = (compact: boolean, lang: "en" | "vi" = "en"): string => renderToStaticMarkup(createElement(CodexScrollRail, {
    items, activeScrollId: "history", onSelect: () => undefined, compact, lang, hitsByScroll: new Map([["history", 7]]),
  }));

  it("folds below 1500px and stays 270px from there on", () => {
    assert.deepEqual([1280, 1499, 1500, 1920].map(isCompactCodexRail), [true, true, false, false]);
    assert.match(rail(true), /data-compact="true"[^>]*width:104px/);
    assert.match(rail(false), /data-compact="false"[^>]*width:270px/);
    assert.ok(rail(false).includes("ELEVEN SCROLLS</strong>") && rail(false).includes("[1/1,011]") && !rail(true).includes("<strong"));
  });

  it("keeps all 11 buttons named, counted and marked with search hits in both forms", () => {
    for (const compact of [true, false]) {
      const html = rail(compact);
      for (const { id, en } of CODEX_ELEVEN_SCROLLS) {
        assert.ok(html.includes(`aria-label="${en.replace("&", "&amp;")} [1/1,011]"`) && html.includes(`codex-scroll-${id}`), `${id} compact=${compact}`);
      }
      assert.match(html, /codex-rail-hits-history[^>]*>7</);
    }
  });

  it("gives every button a localized hover card with its purpose and progress", () => {
    for (const item of items) {
      const [en, vi] = [buildScrollTooltip(item, "en"), buildScrollTooltip(item, "vi")];
      assert.ok(en.title.length > 0 && en.body_markup.length > 20 && en.title !== vi.title && en.body_markup !== vi.body_markup, item.id);
      assert.match(en.subtitle ?? "", item.id === "lives" ? /1,011 lives/ : /1 of 1,011/);
    }
    assert.match(buildScrollTooltip(items[4]!, "en").subtitle ?? "", /1 new this life/);
  });

  it("wires that hover card to the pointer on all 11 buttons, compact and expanded", async () => {
    const { closeAllWindowTooltips, getWindowTooltipPointerHit } = await import("../src/ui/components/WindowTooltipPortal.js");
    for (const compact of [true, false]) {
      const tree = await mountTree(createElement(CodexScrollRail, { items, activeScrollId: "history", onSelect: () => undefined, compact, lang: "en" }));
      await until(() => tree.find("codex-scroll-recipes") !== null, "rail");
      for (const { id } of CODEX_ELEVEN_SCROLLS) {
        const node = tree.find(`codex-scroll-${id}`)!;
        const key = Object.keys(node).find((k) => k.startsWith("__reactProps$"))!;
        const props = Reflect.get(node, key) as { readonly onMouseEnter?: (ev: unknown) => void };
        props.onMouseEnter?.({ currentTarget: node });
        assert.equal(getWindowTooltipPointerHit().source, `ui:codex:scroll:${id}`, `compact=${compact}`);
        closeAllWindowTooltips();
      }
      tree.unmount();
    }
  });
});

interface ShimEl extends HTMLElement {
  value?: string;
  select?: () => void;
}

function asShimEl(node: unknown): ShimEl {
  if (node instanceof HTMLElement) return node;
  throw new Error("expected HTMLElement");
}

function matchesSimple(node: Node, token: string): boolean {
  if (!(node instanceof Element) || node.nodeType !== 1) return false;
  let rest = token.trim();
  const tagMatch = /^[a-zA-Z][a-zA-Z0-9_-]*/.exec(rest);
  if (tagMatch !== null) {
    if (node.nodeName.toLowerCase() !== tagMatch[0].toLowerCase()) return false;
    rest = rest.slice(tagMatch[0].length);
  }
  const attrRe = /\[([a-zA-Z0-9_-]+)(?:="([^"]*)")?\]/g;
  let matchedLen = 0;
  for (const m of rest.matchAll(attrRe)) {
    matchedLen += m[0].length;
    const [, attr, expected] = m;
    if (attr === undefined) return false;
    if (expected === undefined) {
      if (!node.hasAttribute(attr)) return false;
    } else if (node.getAttribute(attr) !== expected) {
      return false;
    }
  }
  return matchedLen === rest.length && token.trim().length > 0;
}

function matchesSelector(node: Node, selector: string): boolean {
  return selector.split(",").some((part) => {
    const chain = part.trim().split(/\s+/).filter(Boolean);
    if (chain.length === 0 || !matchesSimple(node, chain[chain.length - 1]!)) return false;
    let cur: Node | null = node.parentNode;
    for (let i = chain.length - 2; i >= 0; i -= 1) {
      while (cur !== null && !matchesSimple(cur, chain[i]!)) cur = cur.parentNode;
      if (cur === null) return false;
      cur = cur.parentNode;
    }
    return true;
  });
}

function reactPropsOf(node: object): Record<string, ((ev: unknown) => void) | undefined> {
  const key = Object.keys(node).find((k) => k.startsWith("__reactProps$"));
  return key === undefined ? {} : (Reflect.get(node, key) as Record<string, ((ev: unknown) => void) | undefined>);
}

async function withLiveDomShim<T>(fn: (shim: {
  readonly setActive: (el: Element | null) => void;
  readonly selectedNodes: Set<object>;
  readonly mountOverlay: (tag: string, attrs: Record<string, string>, child?: { tag: string; attrs: Record<string, string> }) => { el: ShimEl; childEl: ShimEl | null; remove: () => void };
}) => Promise<T>): Promise<T> {
  const proto = Object.getPrototypeOf(document.body) as Record<string, unknown>;
  const savedProto: Record<string, PropertyDescriptor | undefined> = {};
  for (const k of ["closest", "querySelector", "querySelectorAll", "focus", "blur", "select", "isConnected"]) {
    savedProto[k] = Object.getOwnPropertyDescriptor(proto, k);
  }
  const savedActive = Object.getOwnPropertyDescriptor(document, "activeElement");
  let activeEl: Element | null = document.body;
  const setActive = (el: Element | null): void => { activeEl = el; };
  const selectedNodes = new Set<object>();
  const overlays: HTMLElement[] = [];

  const walk = (root: Node, sel: string, out: Element[]): void => {
    for (const c of Array.from(root.childNodes)) {
      if (c instanceof Element && c.nodeType === 1 && matchesSelector(c, sel)) out.push(c);
      walk(c, sel, out);
    }
  };
  Object.defineProperty(document, "activeElement", {
    configurable: true,
    get: () => activeEl,
    set: (v: Element | null) => { activeEl = v; },
  });
  Object.defineProperty(proto, "isConnected", {
    configurable: true,
    get(this: Node) { return document.body.contains(this); },
  });
  proto["closest"] = function (this: Element, sel: string): Element | null {
    if (this.nodeType === 1 && matchesSelector(this, sel)) return this;
    for (let cur: Node | null = this.parentNode; cur !== null; cur = cur.parentNode) {
      if (cur instanceof Element && cur.nodeType === 1 && matchesSelector(cur, sel)) return cur;
    }
    return null;
  };
  proto["querySelectorAll"] = function (this: Node, sel: string): readonly Element[] {
    const out: Element[] = [];
    walk(this, sel, out);
    return out;
  };
  proto["querySelector"] = function (this: Node, sel: string): Element | null {
    const out: Element[] = [];
    walk(this, sel, out);
    return out[0] ?? null;
  };
  proto["focus"] = function (this: Element): void {
    setActive(this);
    reactPropsOf(this)["onFocus"]?.({ currentTarget: this, target: this });
  };
  proto["blur"] = function (this: Element): void {
    if (activeEl === this) activeEl = document.body;
    reactPropsOf(this)["onBlur"]?.({ currentTarget: this, target: this });
  };
  proto["select"] = function (this: Element): void { selectedNodes.add(this); };

  const mountOverlay = (tag: string, attrs: Record<string, string>, child?: { tag: string; attrs: Record<string, string> }) => {
    const el: ShimEl = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
    let childEl: ShimEl | null = null;
    if (child !== undefined) {
      const c: ShimEl = document.createElement(child.tag);
      for (const [k, v] of Object.entries(child.attrs)) c.setAttribute(k, v);
      el.appendChild(c);
      childEl = c;
    }
    document.body.appendChild(el);
    overlays.push(el);
    return { el, childEl, remove: () => { el.remove(); } };
  };

  try {
    return await fn({ setActive, selectedNodes, mountOverlay });
  } finally {
    closeAllWindowTooltips();
    for (const o of overlays) o.remove();
    for (const [k, desc] of Object.entries(savedProto)) {
      if (desc === undefined) delete proto[k];
      else Object.defineProperty(proto, k, desc);
    }
    if (savedActive !== undefined) Object.defineProperty(document, "activeElement", savedActive);
  }
}

describe("T-087 P1/P2 Codex search Escape, debounce sync & Ctrl+F guards", () => {
  const SAMPLE_ENTRIES: readonly CodexEntryDto[] = [
    knownEntry(1, "Sect of the White Cloud"),
    entry(2, { title: "Y2: tale", summary: "Bạch Vân pavilion chronicle", state: "known" }),
  ];

  async function mountHarness() {
    let latestSearch: ReturnType<typeof useCodexSearch> | null = null;
    function Harness() {
      const rootRef = useRef<HTMLDivElement | null>(null);
      const inputRef = useRef<HTMLInputElement | null>(null);
      const buildDocs = useCallback(() => new Map([["history", entrySearchDocs(SAMPLE_ENTRIES, "en")]]), []);
      const search = useCodexSearch({ activeScroll: "history", buildDocs, rootRef, inputRef });
      latestSearch = search;
      return createElement(
        "aside",
        { "data-testid": "window-host-drawer" },
        createElement(
          "div",
          { ref: rootRef, "data-testid": "window-codex" },
          createElement(CodexSearchBar, { search, inputRef, lang: "en" }),
          createElement("button", { type: "button", "data-testid": "codex-scroll-history" }, "World History"),
        ),
      );
    }
    const tree = await mountTree(createElement(Harness));
    await until(() => tree.find("codex-search-input") !== null && latestSearch !== null, "harness");
    const inputEl = asShimEl(tree.find("codex-search-input"));
    inputEl.value ??= "";
    const scrollBtn = asShimEl(tree.find("codex-scroll-history"));
    const drawerEl = asShimEl(tree.find("window-host-drawer"));
    return { tree, inputEl, scrollBtn, drawerEl, getSearch: () => latestSearch! };
  }

  function makeKeyEvent(key: string, opts: { ctrlKey?: boolean } = {}) {
    let prevented = false;
    return {
      type: "keydown", key, ctrlKey: opts.ctrlKey ?? false, metaKey: false, altKey: false, shiftKey: false, isComposing: false,
      get defaultPrevented() { return prevented; },
      preventDefault() { prevented = true; },
      stopPropagation() {},
    };
  }

  function dispatchWindowEvent(ev: object): void {
    Reflect.apply(window.dispatchEvent, window, [ev]);
  }

  function dispatchEscAndRoute() {
    const ev = makeKeyEvent("Escape");
    dispatchWindowEvent(ev);
    if (ev.defaultPrevented) return { codexConsumedEsc: true, shellOutcome: null as string | null };
    if (document.querySelector('[data-testid="debug-console-drawer"]') !== null) return { codexConsumedEsc: false, shellOutcome: "debug_console" };
    if (document.querySelector('[data-testid="overlay-map_context"]') !== null) return { codexConsumedEsc: false, shellOutcome: "submodal" };
    const active = document.activeElement;
    const focusEl = active instanceof Element
      ? active.closest('[data-testid="window-host-drawer"]') !== null ? "panel"
        : active.closest('[data-testid="overlay-places_panel"]') !== null ? "places"
          : active.closest('[data-testid="full-screen-host"], [data-testid="overlay-event_modal"], [data-testid="overlay-perk_picker"]') !== null ? "z7" : ""
      : "";
    const mapTipOpen = document.querySelector('[data-testid="tooltip-layer"]') !== null;
    const mapTipLocked = document.querySelector('[data-testid="tooltip-layer"] [data-locked="true"]') !== null;
    const modalOpen = document.querySelector('[data-testid="settings-modal"], [data-testid="map-lens-popover"]') !== null;
    const banner = document.querySelector('[data-testid="season-pause-banner"], [data-testid="season-pause-banner-pill"]') !== null;
    const placesOpen = document.querySelector('[data-testid="overlay-places_panel"]') !== null;
    const outcome = routeEsc({
      modal_open: modalOpen,
      tooltip_open: mapTipOpen || isWindowTooltipOpen(),
      banner,
      panel_open: true,
      places_open: placesOpen,
      focus: mapTipLocked || isWindowTooltipLocked() ? "tooltip" : focusEl,
    });
    return { codexConsumedEsc: false, shellOutcome: outcome };
  }

  function typeInSearch(inputEl: ShimEl, text: string): void {
    inputEl.focus();
    inputEl.value = text;
    reactPropsOf(inputEl)["onInput"]?.({ currentTarget: inputEl, target: inputEl });
  }

  function pressEscapeInSearch(inputEl: ShimEl): void {
    const raw = makeKeyEvent("Escape");
    dispatchWindowEvent(raw);
    if (raw.defaultPrevented) return;
    reactPropsOf(inputEl)["onKeyDown"]?.({
      key: "Escape", isComposing: false, nativeEvent: raw, currentTarget: inputEl, target: inputEl,
      get defaultPrevented() { return raw.defaultPrevented; },
      preventDefault() { raw.preventDefault(); },
      stopPropagation() {},
    });
  }

  it("P1-01: clears Codex search on Escape under unlocked tooltips and non-blocking surfaces while yielding to higher surfaces", async () => {
    await withLiveDomShim(async ({ setActive, mountOverlay }) => {
      const { tree, inputEl, scrollBtn, drawerEl, getSearch } = await mountHarness();
      try {
        const armSearch = async () => {
          getSearch().setQuery("sect", "sect");
          inputEl.value = "sect";
          await settle(20);
          assert.equal(getSearch().folded, "sect");
        };

        // 1. Unlocked hover/focus tooltip + focus inside drawer -> must clear search, then next Esc closes Codex.
        await armSearch();
        scrollBtn.focus();
        const tipLayer = mountOverlay("div", { "data-testid": "tooltip-layer" }, { tag: "article", attrs: { "data-locked": "false" } });
        hoverWindowTooltip("ui:codex:scroll:history", 100, 100, { key: "ui:codex:scroll:history", title: "World History", subtitle: "", body_markup: "", breakdown: null, wiki_slug: null }, scrollBtn);
        advanceWindowTooltipForTest(0.35);
        assert.equal(isWindowTooltipOpen(), true);
        assert.equal(isWindowTooltipLocked(), false);
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: true, shellOutcome: null });
        await settle(20);
        assert.equal(getSearch().folded, "");
        assert.equal(inputEl.value, "");
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "panel" });
        closeAllWindowTooltips();
        tipLayer.remove();

        // 2. overlay-god_mode (both focus inside drawer and on body) -> clears search instead of closing Codex.
        const god = mountOverlay("aside", { "data-testid": "overlay-god_mode" });
        for (const focusNode of [scrollBtn, document.body]) {
          await armSearch();
          setActive(focusNode);
          assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: true, shellOutcome: null });
          await settle(20);
          assert.equal(getSearch().folded, "");
        }
        god.remove();

        // 3. season-pause-banner: clears search when focused in drawer, yields to banner when focus is outside.
        const banner = mountOverlay("section", { "data-testid": "season-pause-banner" });
        await armSearch();
        scrollBtn.focus();
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: true, shellOutcome: null });
        await armSearch();
        setActive(document.body);
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "banner" });
        assert.equal(getSearch().folded, "sect");
        banner.remove();

        // 4. overlay-places_panel: clears search when unfocused/in Codex, yields when focused inside Places.
        const places = mountOverlay("aside", { "data-testid": "overlay-places_panel" }, { tag: "button", attrs: { "data-testid": "places-btn" } });
        await armSearch();
        scrollBtn.focus();
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: true, shellOutcome: null });
        await armSearch();
        places.childEl!.focus();
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "places" });
        assert.equal(getSearch().folded, "sect");
        places.remove();

        // 5. Genuine higher surfaces still stand down (anti-over-correction).
        await armSearch();
        scrollBtn.focus();
        openWindowTooltipImmediate("ui:codex:scroll:history", 100, 100, { key: "ui:codex:scroll:history", title: "World History", subtitle: "", body_markup: "", breakdown: null, wiki_slug: null }, scrollBtn);
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "tooltip" });
        assert.equal(getSearch().folded, "sect");
        closeAllWindowTooltips();

        const lockedMapTip = mountOverlay("div", { "data-testid": "tooltip-layer" }, { tag: "article", attrs: { "data-locked": "true" } });
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "tooltip" });
        lockedMapTip.remove();

        const unlockedMapTip = mountOverlay("div", { "data-testid": "tooltip-layer" }, { tag: "article", attrs: { "data-locked": "false" } });
        setActive(document.body);
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "tooltip" });
        unlockedMapTip.remove();

        scrollBtn.focus();
        const popModal = pushModalEscLayer(() => undefined);
        assert.equal(dispatchEscAndRoute().codexConsumedEsc, false);
        popModal();

        for (const tid of ["debug-console-drawer", "map-lens-popover", "overlay-map_context"]) {
          const ov = mountOverlay("div", { "data-testid": tid });
          assert.equal(dispatchEscAndRoute().codexConsumedEsc, false, tid);
          ov.remove();
        }
        drawerEl.setAttribute("inert", "");
        assert.equal(dispatchEscAndRoute().codexConsumedEsc, false, "inert drawer");
        drawerEl.removeAttribute("inert");
      } finally {
        tree.unmount();
      }
    });
  });

  it("P1-02: syncs debounce-window Escape in both directions, handles synchronous double-Esc, and NFC-normalizes Vietnamese", async () => {
    await withLiveDomShim(async () => {
      const { tree, inputEl, getSearch } = await mountHarness();
      try {
        // 1. Forward desync: type "sect" -> immediate Esc (< 80ms) -> Esc #2 clears -> Esc #3 closes Codex.
        typeInSearch(inputEl, "sect");
        pressEscapeInSearch(inputEl);
        await settle(120);
        assert.equal(document.activeElement, document.body);
        assert.equal(inputEl.value, "sect");
        assert.equal(getSearch().raw, "sect");
        assert.equal(getSearch().folded, "sect");
        assert.equal(getSearch().total, 1);
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: true, shellOutcome: null });
        await settle(20);
        assert.equal(inputEl.value, "");
        assert.equal(getSearch().raw, "");
        assert.equal(getSearch().folded, "");
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "panel" });

        // 2. Reverse desync: committed "sect" -> clear to "" -> immediate Esc (< 80ms).
        typeInSearch(inputEl, "sect");
        await settle(120);
        assert.equal(getSearch().folded, "sect");
        assert.equal(getSearch().total, 1);
        typeInSearch(inputEl, "");
        pressEscapeInSearch(inputEl);
        await settle(120);
        assert.equal(inputEl.value, "");
        assert.equal(getSearch().raw, "");
        assert.equal(getSearch().folded, "");
        assert.equal(getSearch().total, 0);
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: false, shellOutcome: "panel" });

        // 3. Synchronous double-Escape (zero render flush between Esc #1 and Esc #2).
        typeInSearch(inputEl, "sect");
        pressEscapeInSearch(inputEl);
        assert.deepEqual(dispatchEscAndRoute(), { codexConsumedEsc: true, shellOutcome: null });
        assert.equal(inputEl.value, "");
        await settle(20);
        assert.equal(getSearch().raw, "");
        assert.equal(getSearch().folded, "");

        // 4. Vietnamese NFD normalization on Escape blur.
        typeInSearch(inputEl, "Ba\u0323ch Va\u0302n");
        pressEscapeInSearch(inputEl);
        await settle(120);
        assert.equal(inputEl.value, "Bạch Vân");
        assert.equal(getSearch().folded, "bach van");
        assert.equal(getSearch().total, 1);
      } finally {
        tree.unmount();
      }
    });
  });

  it("P2-01: Ctrl+F yields to higher surfaces and external inputs, while focusing Codex search under unlocked tooltips or docked God Mode", async () => {
    await withLiveDomShim(async ({ setActive, selectedNodes, mountOverlay }) => {
      const { tree, inputEl, scrollBtn } = await mountHarness();
      try {
        const fireCtrlF = () => {
          selectedNodes.clear();
          const ev = makeKeyEvent("f", { ctrlKey: true });
          dispatchWindowEvent(ev);
          return ev.defaultPrevented;
        };

        for (const tid of ["debug-console-drawer", "map-lens-popover", "overlay-map_context"]) {
          setActive(document.body);
          const ov = mountOverlay("div", { "data-testid": tid });
          assert.equal(fireCtrlF(), false, tid);
          assert.notEqual(document.activeElement, inputEl, tid);
          ov.remove();
        }

        const popModal = pushModalEscLayer(() => undefined);
        setActive(document.body);
        assert.equal(fireCtrlF(), false, "modal esc layer");
        popModal();

        const lockedTip = mountOverlay("div", { "data-testid": "tooltip-layer" }, { tag: "article", attrs: { "data-locked": "true" } });
        setActive(scrollBtn);
        assert.equal(fireCtrlF(), false, "locked tooltip");
        lockedTip.remove();

        const extInput = mountOverlay("input", { type: "text", "data-testid": "watchlist-search" });
        extInput.el.focus();
        assert.equal(fireCtrlF(), false, "external text input");
        extInput.remove();

        const god = mountOverlay("aside", { "data-testid": "overlay-god_mode" });
        setActive(document.body);
        assert.equal(fireCtrlF(), false, "god_mode unfocused");
        scrollBtn.focus();
        assert.equal(fireCtrlF(), true, "god_mode focused in drawer");
        assert.equal(document.activeElement, inputEl);
        assert.equal(selectedNodes.has(inputEl), true);
        god.remove();

        const unlockedTip = mountOverlay("div", { "data-testid": "tooltip-layer" }, { tag: "article", attrs: { "data-locked": "false" } });
        setActive(document.body);
        assert.equal(fireCtrlF(), true, "unlocked tooltip does not block Ctrl+F");
        assert.equal(document.activeElement, inputEl);
        unlockedTip.remove();
      } finally {
        tree.unmount();
      }
    });
  });

  it("P2-02 & NIT-01..04: pure CodexLifeLedger peek/case-insensitivity/stability, Secret History title, singular life & search ribbons", () => {
    for (const s of ["known", "KNOWN", " discovered ", "Unlocked"]) assert.equal(isKnownCodexEntry({ state: s }), true, s);
    for (const s of ["seen", "unknown", ""]) assert.equal(isKnownCodexEntry({ state: s }), false, s);

    const ledger = new CodexLifeLedger();
    assert.equal(ledger.peek("w1:p1").size, 0);
    const first = ledger.observe({ lifeKey: "w1:p1", entries: [entry(1)], recordsCodex: true });
    assert.equal(first.size, 0);
    const found = ledger.observe({
      lifeKey: "w1:p1",
      entries: [entry(1, { book: "History", state: "DISCOVERED" })],
      recordsCodex: true,
    });
    assert.deepEqual([...found], ["history:C1"]);
    const again = ledger.observe({
      lifeKey: "w1:p1",
      entries: [entry(1, { book: "HISTORY", state: "Unlocked" })],
      recordsCodex: true,
    });
    assert.equal(again, found, "unchanged membership preserves Set identity");
    assert.equal(ledger.peek("w1:p1"), found, "peek returns observed fresh set without mutating");
    assert.equal(ledger.peek("w1:p2").size, 0);
    assert.equal(ledger.peek(null).size, 0);
    assert.equal(ledger.peek("w1:p1"), found, "peek never mutates active lifeKey");

    const routeSrc = fs.readFileSync(path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../src/ui/windows/codex/route.tsx"), "utf8");
    assert.ok(routeSrc.includes("codexLifeLedger.peek(lifeKey)"), "route initializes via pure peek");
    assert.match(routeSrc, /useEffect\(\(\)\s*=>\s*\{[\s\S]*?codexLifeLedger\.observe\(/, "route mutates ledger in useEffect");
    assert.doesNotMatch(routeSrc, /useMemo\(\(\)\s*=>\s*\{[\s\S]*?codexLifeLedger\.observe\(/, "route never mutates ledger in useMemo");

    // NIT-01, NIT-03, NIT-04
    assert.equal(formatCodexEntryTitle({ book: "history", title: "Y1162: hidden" }, "en"), "Year 1162 · Secret History");
    assert.equal(buildScrollTooltip({ id: "lives", known: 1, total: 1 }, "en").subtitle, "1 life recorded");
    const lDocs = lifeSearchDocs([{ ...life(1, { mode: "one_life" }), chronicle_summary: "Ascended through Jade Gorge" }], "en");
    assert.deepEqual(findCodexMatches(lDocs, "one life")?.map((m) => m.id), ["life:1"]);
    assert.deepEqual(findCodexMatches(lDocs, "jade gorge")?.map((m) => m.id), ["life:1"]);
    const aDocs = achievementSearchDocs([{ rowKey: "ach:trib", label: "Storm Walker", reqOneLife: true, reqTrib: true }], [], "en");
    assert.deepEqual(findCodexMatches(aDocs, "tribulation")?.map((m) => m.id), ["ach:trib"]);
    assert.deepEqual(findCodexMatches(aDocs, "one life")?.map((m) => m.id), ["ach:trib"]);
  });
});
