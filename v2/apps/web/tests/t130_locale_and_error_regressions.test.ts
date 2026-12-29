/**
 * T-130 Fix G regressions (`RC-W2G-01`..`RC-W2G-07`): a locale switch refetches every imperative reader in the
 * new language without a simulation bump, and failures keep their error code, one formatting pass and a Retry.
 *
 * Real components run on a fake DOM against a host double that answers in the locale each request asked for.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type { CommandEnvelope, ItemCardDto, Locale, Reply, SimError, ViewReq, WireReply, WireRequest } from "@ttd/bridge-types";
import type { PortGameClient, PostOptions } from "../src/client/port_protocol.js";
import type { MountedTree } from "./helpers/fake_dom.js";

const CLIENT_STUB = `
  export const detectClientTransport = () => "electron";
  export const createGameClient = async () => globalThis.t130Client;
`;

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
    if (url.endsWith("/client/create_client.ts")) return { format: "module", source: CLIENT_STUB, shortCircuit: true };
    const usesGlob = url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts");
    if (!url.startsWith("file:") || !(url.endsWith(".tsx") || usesGlob)) return nextLoad(url, context);
    const raw = fs.readFileSync(fileURLToPath(url), "utf8").replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
    const out = ts.transpileModule(raw, {
      fileName: fileURLToPath(url),
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: out.outputText, shortCircuit: true };
  },
});

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();
globalThis.fetch = async () => new Response(null, { status: 404 });
const { createElement, useCallback, useEffect } = await import("react");
const { renderToStaticMarkup } = await import("react-dom/server");
const { clearViewCache, useView } = await import("../src/client/use_view.js");
const { makeViewCacheKey, viewRevisionDeps } = await import("../src/client/use_view_revisions.js");
const viewStore = await import("../src/client/use_view_store.js");
const runtime = await import("../src/ui/components/window_runtime.js");
const { QueryErrorNotice } = await import("../src/ui/components/QueryErrorNotice.js");
const { reportMutationFailure } = await import("../src/ui/components/mutation_feedback.js");
const { useWorldSession } = await import("../src/ui/hud/use_world_session.js");
const { SimSessionContext } = await import("../src/ui/hud/world_session_types.js");
const { HudOverlaysMount } = await import("../src/ui/overlays/HudOverlaysMount.js");
const { assertWireReplyOk } = await import("../src/ui/shell/session_ops.js");
const { default: AuctionScreen } = await import("../src/ui/windows/auction/route.js");
const { CharacterInteractParamBar } = await import("../src/ui/windows/character/CharacterInteractParamBar.js");
const { default: CharacterFinderPanel } = await import("../src/ui/windows/character_finder/route.js");
const { postFightWire } = await import("../src/ui/windows/fight/game_data_loader.js");
const { usePaginatedInventory } = await import("../src/ui/windows/inventory/use_paginated_inventory.js");
const { useMarketExtraInventory } = await import("../src/ui/windows/market/market_hooks.js");
const { useSuccessionInventory } = await import("../src/ui/windows/succession/use_succession_inventory.js");
const { FINDER_ROW_HEIGHT } = await import("../src/ui/windows/character_finder/finder_helpers.js");

type Session = ReturnType<typeof useWorldSession>;
type Element = ReturnType<typeof createElement>;
interface SentView { readonly kind: ViewReq["kind"]; readonly locale: string; readonly offset: number; readonly signal: AbortSignal | undefined }

const PAGE = 500;
const TIMEOUT: SimError = Object.assign({ code: "sim_fault" as const, message: "timed out after 30000 ms" }, { domainCode: "timeout" });
const FRONTEND = {
  outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false,
  observer_last_run_speed: "1x", observer_drawer_open: false,
  observer_auto_pause: { preset: "balanced", spoiler_safe_duels: true },
  map_traveler_filter: { mortal: "off", observer: "off" }, observer_map_lens: "sect_realms",
  outliner_pins_structured: [], focus_baselines_structured: [], first_steps_dismissed: false, first_steps_done: [],
};

/** Host double: every localized text carries the locale of the request that produced it. */
class LocaleAwareHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  readonly sent: SentView[] = [];
  observerMode = false;
  /** Fails or delays the views it returns something for. */
  fail: (view: ViewReq) => SimError | null = () => null;
  gate: (view: ViewReq) => Promise<void> | null = () => null;
  finderTotal = 3;
  private settingsLocale = "en";
  private counter = 0;

  locales(kind: ViewReq["kind"], from = 0): string[] {
    return this.sent.slice(from).filter((v) => v.kind === kind).map((v) => v.locale);
  }

  async post(envelope: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as WireRequest;
    const revision = ++this.counter;
    if (req.kind === "command") {
      if (req.command.kind === "update_settings") this.settingsLocale = req.command.settings.locale ?? this.settingsLocale;
      return this.ok({ kind: "action_ack", message: "ok", audio_cues: [] }, revision);
    }
    const { view } = req;
    const locale = req.locale ?? "unset";
    this.sent.push({ kind: view.kind, locale, offset: "offset" in view ? (view.offset ?? 0) : 0, signal: options?.signal });
    await this.gate(view);
    const error = this.fail(view);
    return error !== null ? { ok: false, error } : this.ok(this.payload(view, locale, revision), revision);
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}

  private ok(payload: unknown, revision: number): Reply {
    return { revision, ok: true, payloadJson: JSON.stringify(payload), simHash: "0", rngState: "0" };
  }
  private payload(view: ViewReq, loc: string, serial: number): unknown {
    const common = { kind: view.kind, serial, year: 200, season: 1, living_count: 5000 };
    switch (view.kind) {
      case "world_summary":
        return { ...common, event_count: 0, player_id: this.observerMode ? "" : "p1", frontend: FRONTEND, observer_mode: this.observerMode, data_loaded: true, active_json_count: 10_000 };
      case "settings": return { ...common, locale: this.settingsLocale };
      case "pending_modal": return { ...common, payload: { kind: "event", event_id: "e1", title: `Event-${loc}`, prompt: "", choices: [] } };
      case "observer_dashboard":
        return { ...common, observer_mode: this.observerMode, arcs: [], memorials: [], watched: [], recent_headlines: [`Headline-${loc}`] };
      case "world_legends":
        return { ...common, great_powers: [], eras: [{ era_id: "e", name: `Era-${loc}`, start_year: 100, end_year: null, summary: "" }], legends: [], wars: [], relics: [], arcs: [] };
      case "inventory": {
        const offset = view.offset ?? 0;
        return { ...common, total: 600, items: [makeItem(`i${offset}`, `Item-${loc}`)] };
      }
      case "auction_detail":
        return {
          ...common, active_auction_id: "c1", lots: [], claim_box_count: 0, reserved_fee_lt: 0, player_balance: 0, player_entered: false,
          claim_box_here_count: 0, claim_box_place_ids: [], session_watched: false, claim_box_place_names: [],
          auctions: [{ auction_id: "c1", place_id: "l1", place_name: "Town", status: "announced", year: 200, season: 1, open_lots: 0, is_great_seat: false }],
        };
      case "character_finder": {
        const offset = view.offset ?? 0;
        const rows = Array.from({ length: Math.min(view.limit ?? PAGE, this.finderTotal - offset) }, (_, i) => makeFinderRow(offset + i));
        return { ...common, query: "", offset, limit: view.limit, total: this.finderTotal, rows };
      }
      default: return { ...common, rows: [], total: 0 };
    }
  }
}

function makeItem(id: string, name: string): ItemCardDto {
  return {
    id, name, kind: "material", template_id: null, element: null, grade: 1, rarity: 3, qty: 1, value_lt: 10, equipped: false,
    equipped_slot: null, bound: false, controlled: true, overflow: false, set_id: null, stat_labels: [], reserved: false,
    consigned: false, is_natal: false, is_phu_bao: false, is_non_fungible: false, fence_eligible: false, consign_eligible: true,
    lost: false, planted: false, is_bt: false, is_combat_pill: false,
  };
}
function makeFinderRow(index: number): Record<string, unknown> {
  return {
    person_id: `p${index}`, name: `Cultivator-${index}`, realm_index: 0, stage: 1, age: 20, lifespan: 100, alive: true,
    sect_id: null, sect_name: null, location_id: null, rating: 10, is_beast: false,
  };
}

const mounted: MountedTree[] = [];
async function mount(node: Element): Promise<MountedTree> {
  const tree = await mountTree(node);
  mounted.push(tree);
  return tree;
}
afterEach(async () => {
  for (const tree of mounted.splice(0)) tree.unmount();
  await settle(10);
  // The panel locale is module state: put it back to "en" for the next test.
  document.documentElement.setAttribute("data-locale", "en");
  runtime.syncWindowLocaleFromDom();
  document.documentElement.removeAttribute("data-locale");
  await settle(10);
  clearViewCache();
  runtime.resetWindowRuntimeState();
});

interface Shell { readonly tree: MountedTree; readonly session: () => Session; readonly switchLocale: (locale: string) => Promise<void> }

/** Mounts `render` below the real session, syncing the panel locale from a parent effect exactly like `App.tsx`. */
async function mountShell(host: LocaleAwareHost, render: (session: Session) => Element, onRender: (session: Session) => void = () => undefined): Promise<Shell> {
  Object.assign(globalThis, { t130Client: host });
  let latest: Session | null = null;
  const Root = (): Element => {
    const session = useWorldSession();
    latest = session;
    onRender(session);
    useEffect(() => { runtime.syncWindowLocaleFromDom(); }, [session.activeLocale]);
    return createElement("main", { "data-locale": session.activeLocale }, createElement(SimSessionContext.Provider, { value: session.contextValue }, render(session)));
  };
  const tree = await mount(createElement(Root));
  const session = (): Session => { assert.ok(latest !== null); return latest; };
  await until(() => latest !== null && latest.mapSnapshot !== null && !latest.busy, "shell views");
  await settle(120);
  return {
    tree, session,
    switchLocale: async (locale) => {
      await session().patchSettings({ locale: locale as Locale });
      await until(() => session().activeLocale === locale, `locale ${locale}`);
      await settle(120);
    },
  };
}

describe("TEST-W2G-01 HUD and observer views follow a locale switch (RC-W2G-01, RC-W2G-07)", () => {
  const noop = (): void => undefined;

  it("refetches every localized HUD view in the new locale, both ways, without a simulation bump", async () => {
    const host = new LocaleAwareHost();
    host.observerMode = true;
    const modeEvents: boolean[] = [];
    let summaryDrops = 0;
    const Hud = ({ session }: { readonly session: Session }): Element => {
      const { setObserverModeActive } = session;
      const onObserverModeChange = useCallback((active: boolean) => { modeEvents.push(active); setObserverModeActive(active); }, [setObserverModeActive]);
      return createElement(HudOverlaysMount, {
        locale: session.activeLocale, devMode: false, busy: session.busy, reducedMotion: true, revision: session.revision, worldResetNonce: session.worldResetNonce,
        summary: session.summary, player: null, errorMessage: null, observerRunning: false, activeSpeed: "1x", hasActiveOverlay: false,
        hideOnboardingHint: true, onSetObserverRunning: noop, onSelectSpeed: noop, onNextSeason: noop, onObserverModeChange, onOpenOverlay: noop, onOpenWindow: noop,
      });
    };
    const { tree, session, switchLocale } = await mountShell(host, (s) => createElement(Hud, { session: s }), (s) => { if (s.summary === null) summaryDrops += 1; });
    const shows = (loc: string): boolean => ["Event", "Headline", "Era"].every((name) => tree.text().includes(`${name}-${loc}`));
    await until(() => shows("en"), "English HUD");

    const revision = session().revision;
    modeEvents.length = 0;
    summaryDrops = 0;
    for (const locale of ["vi", "en", "en_PSEUDO", "en"]) {
      const from = host.sent.length;
      await switchLocale(locale);
      for (const kind of ["pending_modal", "observer_dashboard", "world_legends", "character_finder"] as const) {
        assert.deepEqual(host.locales(kind, from), [locale], `${kind} is refetched once, in ${locale}`);
      }
      await until(() => shows(locale), `HUD text in ${locale}`);
      assert.equal(session().revision, revision, "a locale switch is not a simulation change");
    }
    assert.equal(summaryDrops, 0, "the summary must survive the switch");
    assert.equal(modeEvents.includes(false), false, "Observer Mode must not be torn down");
  });
});

/** Every loader reading inventory outside `useWindowQuery`; each renders the item names it holds. */
const FIRST_PAGE = [makeItem("first", "First")];
const pageErrors: (string | null)[] = [];
const INVENTORY_LOADERS: Readonly<Record<string, { readonly offset: number; readonly Reader: () => Element }>> = {
  usePaginatedInventory: {
    offset: PAGE,
    Reader: () => {
      const { revision } = runtime.useWindowRuntimeEpoch();
      const { items, pageError } = usePaginatedInventory({ firstPageItems: FIRST_PAGE, total: 600, pageSize: PAGE, category: null, revision });
      pageErrors.push(pageError);
      return createElement("p", null, items.map((it) => it.name).join());
    },
  },
  useMarketExtraInventory: {
    offset: PAGE,
    Reader: () => {
      const { revision } = runtime.useWindowRuntimeEpoch();
      const { extraInvItems, invPageError } = useMarketExtraInventory(600, 1, revision);
      pageErrors.push(invPageError);
      return createElement("p", null, extraInvItems.map((it) => it.name).join());
    },
  },
  useSuccessionInventory: {
    offset: PAGE,
    Reader: () => {
      const { revision } = runtime.useWindowRuntimeEpoch();
      const { allInvItems, invPageError } = useSuccessionInventory(FIRST_PAGE, 600, revision, null);
      pageErrors.push(invPageError);
      return createElement("p", null, allInvItems.map((it) => it.name).join());
    },
  },
  AuctionScreen: { offset: PAGE, Reader: () => createElement(AuctionScreen, { subject: "", locked: false } as never) },
  CharacterInteractParamBar: {
    offset: 0,
    Reader: () => createElement(CharacterInteractParamBar, {
      verb: { id: "trade_curio", paramKind: "curio" }, target: { ties: [], known_manuals: [], cong_phap: [], person_id: "p2", name: "Target" }, lang: runtime.useWindowLocale(),
      busy: false, natalConfirmItemId: null, onSubmit: () => undefined, onCancel: () => undefined,
    } as never),
  },
};

describe("TEST-W2G-02 inventory loaders follow a locale switch (RC-W2G-02)", () => {
  for (const [name, { offset, Reader }] of Object.entries(INVENTORY_LOADERS)) {
    const pages = (host: LocaleAwareHost): SentView[] => host.sent.filter((v) => v.kind === "inventory" && v.offset === offset);
    // The auction reads page 1 through `useWindowQuery`, so its own page is recognised by offset, not by text alone.
    it(`${name} reloads its page in the new locale, both ways`, async () => {
      const host = new LocaleAwareHost();
      const { tree, switchLocale } = await mountShell(host, () => createElement(Reader));
      await until(() => tree.text().includes("Item-en"), "English items");
      const { revision } = runtime.getWindowRuntimeEpoch();
      for (const locale of ["vi", "en"]) {
        const seen = pages(host).length;
        await switchLocale(locale);
        assert.deepEqual(pages(host).slice(seen).map((v) => v.locale), [locale]);
        const other = locale === "vi" ? "en" : "vi";
        assert.equal(tree.text().includes(`Item-${locale}`), true);
        assert.equal(tree.text().includes(`Item-${other}`), false, "no page may stay in the previous language");
        assert.equal(runtime.getWindowRuntimeEpoch().revision, revision, "the panel revision tracks the simulation only");
      }
    });

    it(`${name} aborts a superseded page and the one pending at unmount, without reporting an error`, async () => {
      const host = new LocaleAwareHost();
      host.gate = (view) => (view.kind === "inventory" && (view.offset ?? 0) === offset ? new Promise(() => undefined) : null);
      pageErrors.length = 0;
      const { tree, switchLocale } = await mountShell(host, () => createElement(Reader));
      await until(() => pages(host).length > 0, "pending page");
      await switchLocale("vi");
      const [english, vietnamese] = [pages(host).filter((v) => v.locale === "en"), pages(host).filter((v) => v.locale === "vi")];
      assert.equal(english.every((v) => v.signal?.aborted === true), true, "the English page is superseded");
      assert.deepEqual(vietnamese.map((v) => v.signal?.aborted), [false]);
      assert.equal(tree.find("auction-inv-page-warning"), null);
      tree.unmount();
      await settle();
      assert.equal(vietnamese[0]?.signal?.aborted, true, "unmounting releases the pending page");
      assert.deepEqual(pageErrors.filter((e) => e !== null), []);
    });
  }
});

/** Runs `action` and returns the `detail` line of the toast it raised. */
async function toastDetail(action: () => Promise<void>): Promise<string> {
  const seen: string[] = [];
  const onToast = (ev: Event): void => { seen.push((ev as CustomEvent<{ detail: string }>).detail.detail); };
  window.addEventListener("ttd:toast", onToast);
  try { await action(); } finally { window.removeEventListener("ttd:toast", onToast); }
  assert.equal(seen.length, 1);
  return seen[0] ?? "";
}

describe("TEST-W2G-03 the error notice formats once (RC-W2G-03)", () => {
  it("shows an already localized error verbatim under en_PSEUDO", () => {
    const error = runtime.formatUserCommandError({ ok: false, message: "timed out", errorCode: "timeout" }, "en_PSEUDO");
    const html = renderToStaticMarkup(createElement(QueryErrorNotice, { query: { data: null, error, refetch: () => undefined }, lang: "en_PSEUDO" }));
    assert.equal(html.includes(`>${error}</span>`), true, html);
  });
});

describe("TEST-W2G-04 failures keep their code (RC-W2G-04)", () => {
  const cases: readonly (readonly [string, () => void | Promise<unknown>, string])[] = [
    ["a refused reply", () => assertWireReplyOk({ kind: "error", error: { code: "insufficient_funds", message: "Raw English" } }), "Không đủ Linh Thạch."],
    ["a host fault", () => assertWireReplyOk({ kind: "sim_fault", reason: "Raw English" } as WireReply), "Mô phỏng gặp lỗi nội bộ."],
    ["a fight transport timeout", () => failingFightWire(TIMEOUT), "Hệ thống mô phỏng không phản hồi kịp thời."],
    ["a busy fight transport", () => failingFightWire({ code: "busy", message: "Raw English" }), "Hệ thống đang xử lý — vui lòng đợi."],
  ];
  function failingFightWire(error: SimError): Promise<unknown> {
    const host = new LocaleAwareHost();
    host.fail = () => error;
    return postFightWire(host, { kind: "view", view: { kind: "codex_state" }, locale: "vi" });
  }
  for (const [name, act, expected] of cases) {
    it(`${name} is reported in Vietnamese`, async () => {
      const detail = await toastDetail(async () => {
        try { await act(); } catch (err: unknown) { reportMutationFailure("test", err, "vi"); }
      });
      assert.equal(detail, expected);
    });
  }
});

describe("TEST-W2G-05 Character Finder recovers from a failed page (RC-W2G-05)", () => {
  const isPage = (offset: number) => (view: ViewReq): boolean => view.kind === "character_finder" && view.limit === PAGE && (view.offset ?? 0) === offset;
  const mountFinder = (host: LocaleAwareHost): Promise<Shell> => mountShell(host, () => createElement(CharacterFinderPanel, { subject: "", locked: false } as never));

  it("retries the first page, and re-words the error when the locale changes", async () => {
    const host = new LocaleAwareHost();
    host.fail = (view) => (isPage(0)(view) ? TIMEOUT : null);
    const { tree, switchLocale } = await mountFinder(host);
    await until(() => tree.find("btn-query-retry") !== null, "retry button");
    assert.match(tree.text(), /The simulation did not answer in time\./);
    await switchLocale("vi");
    assert.match(tree.text(), /Hệ thống mô phỏng không phản hồi kịp thời\./);
    host.fail = () => null;
    tree.click("btn-query-retry");
    await until(() => tree.text().includes("Cultivator-0"), "rows");
    assert.equal(tree.find("btn-query-retry"), null);
  });

  it("retries the later page that failed, once per click, while loaded rows stay", async () => {
    const host = new LocaleAwareHost();
    host.finderTotal = 520;
    host.fail = (view) => (isPage(PAGE)(view) ? TIMEOUT : null);
    const { tree } = await mountFinder(host);
    await until(() => tree.text().includes("Cultivator-0"), "first page");
    const list = tree.find("character-finder-virtual-list");
    assert.ok(list !== null);
    list.scrollTop = (PAGE + 5) * FINDER_ROW_HEIGHT;
    list.dispatchEvent({ type: "scroll" });
    await until(() => tree.find("btn-query-retry") !== null, "retry button");
    await settle(200);
    const attempts = (): number => host.sent.filter((v) => v.kind === "character_finder" && v.offset === PAGE).length;
    assert.equal(attempts(), 1, "a failed page must not be requested again on every render");
    assert.equal(tree.find("query-error-notice")?.getAttribute("data-stale"), "true");
    host.fail = () => null;
    tree.click("btn-query-retry");
    await until(() => tree.text().includes(`Cultivator-${PAGE + 5}`), "later rows");
    assert.equal(attempts(), 2);
    assert.equal(tree.find("btn-query-retry"), null);
  });
});

interface Probe { latest: ReturnType<typeof useView<{ serial: number }>> | null }
const CODEX: ViewReq = { kind: "codex_state" };
const CODEX_KEY = JSON.stringify(CODEX);
function ViewReader(props: { readonly host: LocaleAwareHost; readonly probe: Probe; readonly locale?: Locale; readonly isBusy?: boolean }): null {
  const locale = props.locale ?? "en";
  props.probe.latest = useView<{ serial: number }>({
    client: props.host, locale, requestKey: CODEX_KEY, dependsOn: viewRevisionDeps(CODEX.kind), isBusy: props.isBusy ?? false,
    request: { payloadJson: JSON.stringify({ kind: "view", view: CODEX, locale }) } as CommandEnvelope,
  });
  return null;
}

describe("TEST-W2G-06 useView releases what it no longer needs (RC-W2G-06, RC-W2G-07)", () => {
  it("fetches again when its entry was dropped between settling and rendering", async () => {
    const host = new LocaleAwareHost();
    const deps = viewRevisionDeps(CODEX.kind);
    const probe: Probe = { latest: null };
    const reader = (isBusy: boolean): Element => createElement(ViewReader, { host, probe, isBusy });
    const tree = await mount(reader(true));
    await settle();
    let dropped = false;
    const stop = viewStore.subscribeViewSlot(host, `en::${CODEX_KEY}`, deps, () => {
      if (dropped) return;
      dropped = true;
      viewStore.forgetView(host, makeViewCacheKey(`${viewStore.currentViewRevisionKey(deps)}.r0`, "en", CODEX_KEY), `en::${CODEX_KEY}`);
    });
    tree.render(reader(false));
    await until(() => dropped, "dropped entry");
    await settle();
    stop();
    tree.render(reader(true));
    await settle();
    tree.render(reader(false));
    await until(() => (probe.latest?.data ?? null) !== null && probe.latest?.isStale === false, "recovery");
    assert.equal(host.sent.length, 2);
  });

  it("does not keep the cache of a client nobody reads", async () => {
    const before = viewStore.countActiveViewCaches();
    viewStore.subscribeViewSlot(new LocaleAwareHost(), "en::x", ["sim"], () => undefined)();
    assert.equal(viewStore.countActiveViewCaches(), before);

    const host = new LocaleAwareHost();
    host.gate = () => new Promise(() => undefined);
    const tree = await mount(createElement(ViewReader, { host, probe: { latest: null } }));
    await until(() => host.sent.length === 1, "request");
    assert.equal(viewStore.countActiveViewCaches(), before + 1);
    tree.unmount();
    await settle();
    assert.equal(host.sent[0]?.signal?.aborted, true);
    assert.equal(viewStore.countActiveViewCaches(), before, "an aborted request must not keep the cache either");
  });

  it("shows the old payload while the first fetch in a new locale runs", async () => {
    const host = new LocaleAwareHost();
    const probe: Probe = { latest: null };
    const tree = await mount(createElement(ViewReader, { host, probe, locale: "en" }));
    await until(() => (probe.latest?.data ?? null) !== null, "English payload");
    const english = probe.latest?.data;
    let open = (): void => undefined;
    const gate = new Promise<void>((resolve) => { open = resolve; });
    host.gate = () => gate;
    tree.render(createElement(ViewReader, { host, probe, locale: "vi" }));
    await until(() => host.locales("codex_state").includes("vi"), "Vietnamese request");
    assert.equal(probe.latest?.data, english);
    assert.equal(probe.latest?.isStale, true);
    open();
    await until(() => probe.latest?.isStale === false, "Vietnamese payload");
    assert.notEqual(probe.latest?.data, english);
  });
});
