/**
 * T-130 (`RC-059`, `RC24-002`, `RC24-048`, `RC-134`): `useView` always settles, failures keep the last data,
 * requests are shared and aborted, revisions are split, hidden panels do not poll, commands do not refetch by hand.
 *
 * The hooks run for real: `react-dom/client` mounts them on a fake DOM against a fake `PortGameClient`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";
import type { Command, CommandEnvelope, Reply, SimError, ViewReq, WireRequest } from "@ttd/bridge-types";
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
// Catalog and data files are not served here; the shell must cope with that.
globalThis.fetch = async () => new Response(null, { status: 404 });
const { StrictMode, createElement } = await import("react");
const { renderToStaticMarkup } = await import("react-dom/server");
const { clearViewCache, invalidateViewCache, useView } = await import("../src/client/use_view.js");
const { commandRevisionScope, isStaticTooltipKey, viewRevisionDeps } = await import("../src/client/use_view_revisions.js");
const { MAX_VIEW_RETRIES } = await import("../src/client/use_view_store.js");
const runtime = await import("../src/ui/components/window_runtime.js");
const { QueryErrorNotice } = await import("../src/ui/components/QueryErrorNotice.js");
const { CoalescedMutation } = await import("../src/ui/hud/coalesced_mutation.js");
const { useWorldSession } = await import("../src/ui/hud/use_world_session.js");
const { SimSessionContext } = await import("../src/ui/hud/world_session_types.js");
const { HudOverlaysMount } = await import("../src/ui/overlays/HudOverlaysMount.js");

type ViewKind = ViewReq["kind"];
type Session = ReturnType<typeof useWorldSession>;

const FRONTEND = {
  outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false,
  observer_last_run_speed: "1x", observer_drawer_open: false,
  observer_auto_pause: { preset: "balanced", spoiler_safe_duels: true },
  map_traveler_filter: { mortal: "off", observer: "off" }, observer_map_lens: "sect_realms",
  outliner_pins_structured: [], focus_baselines_structured: [], first_steps_dismissed: false, first_steps_done: [],
};
const TIMEOUT: SimError = Object.assign({ code: "sim_fault" as const, message: "timed out after 30000 ms" }, { domainCode: "timeout" });

/** Host double: answers every view with a serial number and records what was asked. */
class FakeHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  readonly views: ViewKind[] = [];
  readonly commands: Command[] = [];
  readonly signals: (AbortSignal | undefined)[] = [];
  failing: SimError | null = null;
  observerMode = false;
  playerId = "p1";
  commandGate: Promise<void> = Promise.resolve();
  viewGate: Promise<void> = Promise.resolve();
  private counter = 0;

  count(kind: ViewKind): number { return this.views.filter((v) => v === kind).length; }

  async post(envelope: CommandEnvelope, options?: PostOptions): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as WireRequest;
    const revision = ++this.counter;
    if (req.kind === "command") {
      this.commands.push(req.command);
      await this.commandGate;
      return this.ok({ kind: "action_ack", message: "ok", audio_cues: [] }, revision);
    }
    this.views.push(req.view.kind);
    this.signals.push(options?.signal);
    await this.viewGate;
    if (this.failing !== null) return { ok: false, error: this.failing };
    return this.ok(this.viewPayload(req.view, revision), revision);
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}

  private ok(payload: unknown, revision: number): Reply {
    return { revision, ok: true, payloadJson: JSON.stringify(payload), simHash: "0", rngState: "0" };
  }
  private viewPayload(view: ViewReq, serial: number): unknown {
    const common = { kind: view.kind, serial };
    switch (view.kind) {
      case "world_summary":
        return {
          ...common, year: 200, season: 1, living_count: 5000, event_count: 0, player_id: this.playerId, frontend: FRONTEND,
          observer_mode: this.observerMode, data_loaded: true, active_json_count: 10_000,
        };
      case "settings": return { ...common, locale: "en" };
      case "pending_modal": return { ...common, payload: { kind: "none" } };
      case "observer_dashboard":
        return { ...common, observer_mode: this.observerMode, living_count: 5000, arcs: [], memorials: [], watched: [], spotlight: [], pulse: [] };
      case "world_legends": return { ...common, arcs: [], eras: [], entries: [] };
      default: return { ...common, rows: [], total: 0 };
    }
  }
}

function makeEnvelope(view: ViewReq): CommandEnvelope {
  return { payloadJson: JSON.stringify({ kind: "view", view, locale: "en" }) } as CommandEnvelope;
}

const mounted: MountedTree[] = [];
async function mount(node: Parameters<typeof mountTree>[0]): Promise<MountedTree> {
  const tree = await mountTree(node);
  mounted.push(tree);
  return tree;
}
afterEach(async () => {
  for (const tree of mounted.splice(0)) tree.unmount();
  await settle(10);
  clearViewCache();
  runtime.resetWindowRuntimeState();
});

interface ViewProbe<T> { latest: T | null; renders: number }
function makeProbe<T>(): ViewProbe<T> { return { latest: null, renders: 0 }; }

/** Component reading one view through `useView` and exposing its snapshot. */
function ViewReader(props: { readonly host: FakeHost; readonly view: ViewReq; readonly isBusy?: boolean; readonly probe: ViewProbe<ReturnType<typeof useView<{ serial: number }>>> }): null {
  props.probe.latest = useView<{ serial: number }>({
    client: props.host, locale: "en", requestKey: JSON.stringify(props.view), request: makeEnvelope(props.view),
    dependsOn: viewRevisionDeps(props.view.kind), isBusy: props.isBusy ?? false,
  });
  props.probe.renders += 1;
  return null;
}

/** Component reading one panel view through `useWindowQuery`. */
function PanelReader(props: { readonly view: ViewReq; readonly probe: ViewProbe<ReturnType<typeof runtime.useWindowQuery>> }): null {
  props.probe.latest = runtime.useWindowQuery(props.view.kind, props.view);
  props.probe.renders += 1;
  return null;
}

const NEWS: ViewReq = { kind: "codex_state" };
const SUMMARY: ViewReq = { kind: "world_summary" };

describe("T-130 useView settles on timeout and keeps its data (RC-059, T-D6a-14)", () => {
  it("leaves isLoading, reports the timeout, preserves the last payload, and recovers through refetch", async () => {
    const host = new FakeHost();
    const probe = makeProbe<ReturnType<typeof useView<{ serial: number }>>>();
    await mount(createElement(ViewReader, { host, view: NEWS, probe }));
    await until(() => probe.latest?.data !== null && probe.latest !== null, "first payload");
    const first = probe.latest?.data?.serial;

    host.failing = TIMEOUT;
    invalidateViewCache("sim");
    await until(() => probe.latest?.error !== null, "terminal error");
    assert.equal(probe.latest?.isLoading, false, "a timed-out view must not spin forever");
    assert.equal(probe.latest?.data?.serial, first, "the last good payload stays visible");
    assert.equal(probe.latest?.isStale, true);
    assert.equal(host.count("codex_state"), 1 + 1 + MAX_VIEW_RETRIES, "retries are bounded");

    const query = { data: probe.latest?.data, error: probe.latest?.error?.message ?? null, refetch: () => probe.latest?.refetch() };
    const html = renderToStaticMarkup(createElement(QueryErrorNotice, { query, lang: "en" }));
    assert.match(html, /role="alert"/);
    assert.match(html, /data-stale="true"/);
    assert.match(html, /Showing the last loaded data\./);
    assert.match(html, /data-testid="btn-query-retry"/);

    host.failing = null;
    query.refetch();
    await until(() => probe.latest?.error === null && probe.latest.isStale === false, "recovery");
    assert.notEqual(probe.latest?.data?.serial, first);
  });

  it("settles without any earlier payload, including under StrictMode", async () => {
    const host = new FakeHost();
    host.failing = TIMEOUT;
    const probe = makeProbe<ReturnType<typeof useView<{ serial: number }>>>();
    await mount(createElement(StrictMode, null, createElement(ViewReader, { host, view: NEWS, probe })));
    await until(() => probe.latest?.error !== null && probe.latest !== null, "terminal error");
    assert.equal(probe.latest?.isLoading, false);
    assert.equal(probe.latest?.data, null);
  });

  it("useWindowQuery keeps the last payload beside its error", async () => {
    const host = bindPanels();
    const probe = makeProbe<ReturnType<typeof runtime.useWindowQuery>>();
    await mount(createElement(PanelReader, { view: NEWS, probe }));
    await until(() => probe.latest?.data !== null && probe.latest !== null, "panel payload");
    host.failing = TIMEOUT;
    runtime.notifyWindowRuntimeRevision("sim");
    await until(() => probe.latest?.error !== null, "panel error");
    assert.equal(probe.latest?.loading, false);
    assert.notEqual(probe.latest?.data, null);
    assert.equal(probe.latest?.error, "The simulation did not answer in time.");
  });

  it("renders nothing while healthy and no stale note without data", () => {
    const base = { refetch: () => undefined };
    assert.equal(renderToStaticMarkup(createElement(QueryErrorNotice, { query: { ...base, data: {}, error: null }, lang: "en" })), "");
    const empty = renderToStaticMarkup(createElement(QueryErrorNotice, { query: { ...base, data: null, error: "Boom." }, lang: "en" }));
    assert.match(empty, /data-stale="false"/);
    assert.equal(empty.includes("last loaded data"), false);
  });
});

describe("T-130 shared requests (RC24-002, T-D6a-15)", () => {
  it("two readers of one view share a single fetch; other slots are not re-rendered", async () => {
    const host = new FakeHost();
    const probes = [makeProbe<ReturnType<typeof useView<{ serial: number }>>>(), makeProbe<ReturnType<typeof useView<{ serial: number }>>>()];
    const other = makeProbe<ReturnType<typeof useView<{ serial: number }>>>();
    await mount(createElement(ViewReader, { host, view: { kind: "quests_state" }, probe: other }));
    await until(() => other.latest?.data !== null && other.latest !== null, "other slot");
    const rendersBefore = other.renders;
    await mount(probes.map((probe, key) => createElement(ViewReader, { key, host, view: NEWS, probe })));
    await until(() => probes.every((p) => p.latest !== null && p.latest.data !== null), "both readers");
    assert.equal(host.count("codex_state"), 1);
    assert.equal(probes[0]?.latest?.data, probes[1]?.latest?.data, "the payload is decoded once");
    assert.equal(other.renders, rendersBefore, "listeners are keyed by slot");
  });

  it("aborts the request once the last reader unmounts, not before", async () => {
    const host = new FakeHost();
    host.viewGate = new Promise(() => undefined);
    const make = (): Promise<MountedTree> => mount(createElement(ViewReader, { host, view: NEWS, probe: makeProbe<ReturnType<typeof useView<{ serial: number }>>>() }));
    const [a, b] = [await make(), await make()];
    await until(() => host.count("codex_state") === 1, "request");
    a.unmount();
    await settle();
    assert.equal(host.signals[0]?.aborted, false);
    b.unmount();
    await settle();
    assert.equal(host.signals[0]?.aborted, true);
  });

  it("going busy delays a new request but keeps the one already running", async () => {
    const host = new FakeHost();
    const probe = makeProbe<ReturnType<typeof useView<{ serial: number }>>>();
    const reader = (isBusy: boolean): ReturnType<typeof createElement> => createElement(ViewReader, { host, view: NEWS, probe, isBusy });
    const tree = await mount(reader(true));
    await settle();
    assert.equal(host.count("codex_state"), 0);
    let open = (): void => undefined;
    host.viewGate = new Promise((resolve) => { open = resolve; });
    tree.render(reader(false));
    await until(() => host.count("codex_state") === 1, "request");
    tree.render(reader(true));
    await settle();
    tree.render(reader(false));
    await settle();
    open();
    await until(() => probe.latest?.data !== null, "payload");
    assert.equal(host.count("codex_state"), 1);
    assert.equal(host.signals[0]?.aborted, false);
  });

  it("fetchWindowView dedupes concurrent requests and aborts only for its last caller", async () => {
    const host = bindPanels();
    let open = (): void => undefined;
    host.viewGate = new Promise((resolve) => { open = resolve; });
    const leaving = new AbortController();
    const left = runtime.fetchWindowView(NEWS, undefined, leaving.signal);
    const kept = runtime.fetchWindowView(NEWS);
    leaving.abort();
    await assert.rejects(left, /aborted/);
    open();
    assert.equal((await kept).kind, "codex_state");
    assert.equal(host.count("codex_state"), 1);
    assert.equal(host.signals[0]?.aborted, false);
  });
});

/** Binds the panel runtime to a fresh fake host. */
function bindPanels(): FakeHost {
  const host = new FakeHost();
  runtime.bindSharedSession({ ensureClient: async () => host, bumpRevision: (scope) => runtime.notifyWindowRuntimeRevision(scope) });
  return host;
}

describe("T-130 split revisions (RC24-048, T-D6a-15)", () => {
  it("classifies commands, views and tooltips by the host store they touch", () => {
    assert.equal(commandRevisionScope("update_settings"), "settings");
    assert.equal(commandRevisionScope("update_frontend"), "frontend");
    assert.equal(commandRevisionScope("use_item"), "sim");
    assert.deepEqual(viewRevisionDeps("character_detail"), ["sim"]);
    assert.deepEqual(viewRevisionDeps("settings"), ["settings"]);
    assert.deepEqual(viewRevisionDeps("map_snapshot"), ["sim", "frontend"]);
    assert.equal(isStaticTooltipKey("glossary:qi"), true);
    assert.equal(isStaticTooltipKey("item:i42"), false);
  });

  it("frontend and settings bumps neither refetch nor re-render a simulation view", async () => {
    const host = new FakeHost();
    const sim = makeProbe<ReturnType<typeof useView<{ serial: number }>>>();
    const summary = makeProbe<ReturnType<typeof useView<{ serial: number }>>>();
    await mount([
      createElement(ViewReader, { key: "sim", host, view: NEWS, probe: sim }),
      createElement(ViewReader, { key: "summary", host, view: SUMMARY, probe: summary }),
    ]);
    await until(() => [sim, summary].every((p) => p.latest !== null && p.latest.data !== null), "both views");
    const renders = sim.renders;
    invalidateViewCache("settings");
    await settle();
    assert.deepEqual([host.count("codex_state"), host.count("world_summary")], [1, 1]);
    invalidateViewCache("frontend");
    await until(() => host.count("world_summary") === 2, "summary refetch");
    await settle();
    assert.equal(host.count("codex_state"), 1);
    assert.equal(sim.renders, renders);
    invalidateViewCache("sim");
    await until(() => host.count("codex_state") === 2, "sim refetch");
  });

  it("panels follow the same scopes", async () => {
    const host = bindPanels();
    const probe = makeProbe<ReturnType<typeof runtime.useWindowQuery>>();
    await mount(createElement(PanelReader, { view: NEWS, probe }));
    await until(() => probe.latest?.data !== null && probe.latest !== null, "panel payload");
    await runtime.dispatchWindowCommand(JSON.parse(JSON.stringify({ kind: "update_frontend", frontend: FRONTEND })) as Command);
    await settle();
    assert.equal(host.count("codex_state"), 1);
    await runtime.dispatchWindowCommand({ kind: "meditate_heart_demon" });
    await until(() => host.count("codex_state") === 2, "one refetch after a simulation command");
    await settle();
    assert.equal(host.count("codex_state"), 2);
  });

  it("static tooltips survive a simulation bump and are dropped with the world", async () => {
    const host = bindPanels();
    for (const key of ["glossary:qi", "item:i42"]) await runtime.fetchWindowTooltip(key);
    runtime.notifyWindowRuntimeRevision("sim");
    assert.notEqual(runtime.getCachedWindowTooltip("glossary:qi"), null);
    assert.equal(runtime.getCachedWindowTooltip("item:i42"), null);
    runtime.resetWindowRuntimeState();
    assert.equal(runtime.getCachedWindowTooltip("glossary:qi"), null);
    assert.equal(host.count("tooltip_detail"), 2);
  });
});

describe("T-130 coalesced mutations (T-D6a-14)", () => {
  it("settles merged callers with the command that carries their entry, and releases them on drop", async () => {
    const slot = new CoalescedMutation<number>();
    const log: string[] = [];
    const note = (name: string, p: Promise<void>): Promise<void> => p.then(() => { log.push(`${name}:ok`); }, () => { log.push(`${name}:failed`); });
    const merged = [note("a", slot.merge((c) => (c ?? 0) + 1)), note("b", slot.merge((c) => (c ?? 0) + 2))];
    const taken = slot.take();
    assert.equal(taken?.entry, 3);
    assert.equal(slot.take(), null);
    let finish = (): void => undefined;
    taken?.settleWith(new Promise<void>((resolve) => { finish = resolve; }));
    await settle(10);
    assert.deepEqual(log, [], "callers must wait for the in-flight command");
    finish();
    await Promise.all(merged);
    assert.deepEqual(log, ["a:ok", "b:ok"]);

    const failed = note("c", slot.merge(() => 9));
    slot.take()?.settleWith(Promise.reject(new Error("refused")));
    const dropped = note("d", slot.merge(() => 1));
    slot.drop();
    await Promise.all([failed, dropped]);
    assert.deepEqual(log.slice(2).sort(), ["c:failed", "d:ok"]);
  });

  it("patchSettings called while the host is busy resolves only after its own command was sent", async () => {
    const { host, session } = await mountSession();
    let open = (): void => undefined;
    host.commandGate = new Promise((resolve) => { open = resolve; });
    const before = host.commands.length;
    const command = session().postCommand({ kind: "meditate_heart_demon" });
    await until(() => host.commands.length === before + 1, "busy command");
    let done = 0;
    const patches = [session().patchSettings({ audio_mute: true }), session().patchSettings({ colorblind: true })]
      .map((p) => p.then(() => { done += 1; }));
    await settle();
    assert.equal(done, 0);
    open();
    await Promise.all([command, ...patches]);
    const sent = host.commands.slice(before + 1).filter((c) => c.kind === "update_settings");
    assert.equal(sent.length, 1, "both patches travel in one command");
    const settings = Object.entries(sent[0]?.kind === "update_settings" ? sent[0].settings : {}).filter(([, v]) => v !== null);
    assert.deepEqual(settings, [["audio_mute", true], ["colorblind", true]]);
  });
});

/** Mounts the real `useWorldSession` on a fake host and waits for the first world summary. */
async function mountSession(ledgerOpen = false): Promise<{ host: FakeHost; session: () => Session; setLedger: (open: boolean) => void }> {
  const host = new FakeHost();
  Object.assign(globalThis, { t130Client: host });
  let latest: Session | null = null;
  const Shell = (props: { readonly ledgerOpen: boolean }): null => { latest = useWorldSession(props); return null; };
  const tree = await mount(createElement(Shell, { ledgerOpen }));
  const session = (): Session => { assert.ok(latest !== null); return latest; };
  await until(() => latest !== null && latest.mapSnapshot !== null && latest.playerView !== null && !latest.busy, "shell views");
  await settle(120);
  return { host, session, setLedger: (open) => tree.render(createElement(Shell, { ledgerOpen: open })) };
}

describe("T-130 shell session (RC24-048, T-D6a-15)", () => {
  it("fetches province_list only while the ledger is open", async () => {
    const { host, session, setLedger } = await mountSession();
    assert.equal(host.count("province_list"), 0);
    await session().postCommand({ kind: "meditate_heart_demon" });
    await settle();
    assert.equal(host.count("province_list"), 0, "a closed ledger must not poll after a command");
    setLedger(true);
    await until(() => session().provinces !== null, "ledger page");
    assert.equal(host.count("province_list"), 1);
  });

  it("a settings patch refetches settings only and leaves the simulation revision alone", async () => {
    const { host, session } = await mountSession();
    const revision = session().revision;
    const before = host.views.length;
    await session().patchSettings({ audio_mute: true });
    await until(() => host.views.length > before, "settings refetch");
    await settle();
    assert.deepEqual(host.views.slice(before), ["settings"]);
    assert.equal(session().revision, revision);
  });

  it("a frontend update refetches only the views carrying the frontend block", async () => {
    const { host, session } = await mountSession();
    const before = host.views.length;
    await session().updateFrontend({ ...FRONTEND, first_steps_dismissed: true } as never);
    await settle();
    assert.deepEqual(host.views.slice(before).sort(), ["map_snapshot", "world_summary"]);
  });

  it("exposes a failed shell view with a retry while the old summary stays", async () => {
    const { host, session } = await mountSession();
    host.failing = { code: "sim_fault", message: "Boom." };
    session().bumpRevision("sim");
    await until(() => session().contextValue.viewError !== null, "shell view error");
    assert.notEqual(session().summary, null);
    host.failing = null;
    session().contextValue.viewError?.refetch();
    await until(() => session().contextValue.viewError === null, "recovery");
  });
});

describe("T-130 hidden HUD polls (T-D6a-15)", () => {
  const noop = (): void => undefined;
  async function mountHud(host: FakeHost, observerModeActive: boolean): Promise<() => Promise<void>> {
    runtime.bindSharedSession({ ensureClient: async () => host, bumpRevision: noop });
    const summary = JSON.parse((await host.post(makeEnvelope(SUMMARY)) as { payloadJson: string }).payloadJson) as never;
    const hud = (revision: number): ReturnType<typeof createElement> => createElement(
      SimSessionContext.Provider,
      { value: { client: host, revision, bumpRevision: noop, observerModeActive, setObserverModeActive: noop, postCommand: () => Promise.reject(new Error("unused")), openOverlay: noop, closeOverlay: noop, activeOverlays: [] } },
      createElement(HudOverlaysMount, {
        locale: "en", devMode: false, busy: false, reducedMotion: true, revision, summary, player: null, errorMessage: null,
        observerRunning: false, activeSpeed: "1x", hasActiveOverlay: false, hideOnboardingHint: true,
        onSetObserverRunning: noop, onSelectSpeed: noop, onNextSeason: noop, onOpenOverlay: noop, onOpenWindow: noop,
      }),
    );
    const tree = await mount(hud(1));
    await until(() => host.count("pending_modal") === 1, "pending modal poll");
    await settle();
    return async () => {
      runtime.notifyWindowRuntimeRevision("sim");
      tree.render(hud(2));
      await until(() => host.count("pending_modal") === 2, "second poll");
      await settle();
    };
  }

  it("mortal play never asks for the observer dashboard", async () => {
    const host = new FakeHost();
    const tick = await mountHud(host, false);
    await tick();
    assert.equal(host.count("observer_dashboard"), 0);
  });

  it("observers get it on every revision", async () => {
    const host = new FakeHost();
    host.observerMode = true;
    const tick = await mountHud(host, true);
    assert.equal(host.count("observer_dashboard"), 1);
    await tick();
    assert.equal(host.count("observer_dashboard"), 2);
  });
});

describe("T-130 static contracts (RC-134, T-D6a-15/16)", () => {
  const SRC = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../src");
  const files = (fs.readdirSync(SRC, { recursive: true }) as string[])
    .filter((rel) => /\.tsx?$/.test(rel) && !/\.test\.tsx?$/.test(rel)).map((rel) => rel.replaceAll("\\", "/"));
  const read = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

  it("no command handler refetches by hand; only retry and inspect controls hold a refetch handle", () => {
    const sites = files.flatMap((rel) => read(rel).split("\n").filter((l) => /\.refetch\b/.test(l)).map((l) => `${rel}: ${l.trim()}`));
    assert.deepEqual(sites.filter((s) => !/(QueryErrorNotice\.tsx|use_session_views\.ts|btn-succession-loading-retry|abode\/route\.tsx: onRefetch=)/.test(s)), []);
  });

  it("no state updater fires an RPC in the shell or the fight screen", () => {
    for (const rel of ["App.tsx", "ui/windows/fight/FightScreen.tsx"]) {
      const updaters = read(rel).match(/\bset[A-Z]\w*\(\((?:prev|v|n)\) => \{[\s\S]*?\n? *\}\)/g) ?? [];
      for (const body of updaters) assert.doesNotMatch(body, /patchSettings|patchPersistedSettings|postFightWire|updateFrontend/, rel);
    }
  });

  it("no host command swallows its failure", () => {
    for (const rel of files) {
      const statements = read(rel).split(";\n");
      const bad = statements.filter((s) => /\.catch\(\(\) => (?:undefined|\{\})\)\s*$/.test(s) && /(postCommand|dispatchWindowCommand|postFightWire|rollbackFn|replayPersistedSettings\w*)\((?![\s\S]*\bconst\b)/.test(s));
      assert.deepEqual(bad.map((s) => s.trim().slice(-160)), [], rel);
    }
  });
});
