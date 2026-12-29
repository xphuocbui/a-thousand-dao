/**
 * T-105 (`CL-05`): the Title Screen opens itself over an empty world, Continue loads the newest save from disk,
 * the Codex and Settings return to where they were opened, the dev import stays hidden from players, and
 * Retire Peacefully follows the host's gate.
 *
 * The session hook and both overlays run for real on a fake DOM against a fake `PortGameClient`.
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import vm from "node:vm";
import ts from "typescript";
import type { Command, CommandEnvelope, Reply, ViewReq, WireRequest } from "@ttd/bridge-types";
import type { PortGameClient } from "../src/client/port_protocol.js";
import type { SaveSlotCardMeta } from "../src/ui/overlays/game_menu_storage.js";
import type { MountedTree } from "./helpers/fake_dom.js";

const CLIENT_STUB = `
  export const detectClientTransport = () => "electron";
  export const createGameClient = async () => globalThis.t105Connect();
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
const { createElement } = await import("react");
const { renderToStaticMarkup } = await import("react-dom/server");
const { ElectronGameClient } = await import("../src/client/electron_client.js");
const { clearViewCache } = await import("../src/client/use_view.js");
const runtime = await import("../src/ui/components/window_runtime.js");
const { TopHudBar, isDevOrE2eBoot } = await import("../src/ui/hud/TopHudBar.js");
const { reconcileAutoTitle, useWorldSession } = await import("../src/ui/hud/use_world_session.js");
const { SimSessionContext } = await import("../src/ui/hud/world_session_types.js");
const { GameMenuMainPage } = await import("../src/ui/overlays/GameMenuMainPage.js");
const { default: GameMenuOverlay } = await import("../src/ui/overlays/GameMenuOverlay.js");
const { TitleLandingPage, formatLatestSaveSummary } = await import("../src/ui/overlays/TitleLandingPage.js");
const { default: TitleNewGameModal } = await import("../src/ui/overlays/TitleNewGameModal.js");
const { MEMORY_SLOT_STORE } = await import("../src/ui/overlays/game_menu_storage.js");

type Session = ReturnType<typeof useWorldSession>;
type MainPageProps = Parameters<typeof GameMenuMainPage>[0];

const noop = (): void => undefined;
const FRONTEND = {
  outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false,
  observer_last_run_speed: "1x", observer_drawer_open: false,
  observer_auto_pause: { preset: "balanced", spoiler_safe_duels: true },
  map_traveler_filter: { mortal: "off", observer: "off" }, observer_map_lens: "sect_realms",
  outliner_pins_structured: [], focus_baselines_structured: [], first_steps_dismissed: false, first_steps_done: [],
};

/** Host double holding only a population count; any world-switch command fills or fails to fill the world. */
class FakeHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  readonly commands: Command[] = [];
  livingCount = 0;
  canRetire = false;
  refuseLoad = false;
  /** Fails every `world_summary` view; the first request (the game-data probe) is always answered. */
  summaryDown = false;
  dataLoaded = true;
  reconnect: (info: { readonly restarted: boolean; readonly worldRestored?: boolean; readonly restoreError?: string }) => void = noop;
  private summaryRequests = 0;
  viewGate: Promise<void> = Promise.resolve();
  successionGate: Promise<void> = Promise.resolve();
  private counter = 0;

  async post(envelope: CommandEnvelope): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as WireRequest;
    if (req.kind === "command") {
      this.commands.push(req.command);
      if (req.command.kind === "load_ttd2") {
        if (this.refuseLoad) return this.ok({ kind: "error", error: { code: "bad_save", message: "Corrupt save." } });
        this.livingCount = 5000;
        return this.ok(this.view({ kind: "world_summary" }));
      }
      return this.ok({ kind: "action_ack", message: "ok", audio_cues: [] });
    }
    if (req.view.kind === "world_summary" && ++this.summaryRequests > 1 && this.summaryDown) {
      return { ok: false, error: { code: "sim_fault", domainCode: "summary_failed", message: "Summary failed" } };
    }
    await this.viewGate;
    if (req.view.kind === "succession_detail") await this.successionGate;
    return this.ok(this.view(req.view));
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}
  setOnSimCrashed(): void {}
  setOnReconnect(fn: FakeHost["reconnect"]): void { this.reconnect = fn; }

  private ok(payload: unknown): Reply {
    return { revision: ++this.counter, ok: true, payloadJson: JSON.stringify(payload), simHash: "0", rngState: "0" };
  }
  private view(view: ViewReq): unknown {
    const live = this.livingCount > 0;
    switch (view.kind) {
      case "world_summary":
        return {
          kind: view.kind, year: live ? 200 : 0, season: 1, living_count: this.livingCount, event_count: 0, player_id: live ? "p1" : null,
          frontend: FRONTEND, observer_mode: false, data_loaded: this.dataLoaded, active_json_count: 10_000,
        };
      case "title_state":
        return {
          kind: view.kind, has_active_world: live, playthrough_mode: live ? "continue" : "none", current_year: live ? 200 : 0, current_season: 1,
          current_seed: "7", storyteller_preset: "standard", origins: [], roots: [], storyteller_presets: [], active_player_name: live ? "Hàn Lập" : null,
        };
      case "succession_detail": return { kind: view.kind, can_retire_peacefully: this.canRetire };
      case "save_slots": return { kind: view.kind, slots: [], max_manual_slots: 20, active_seed: "77" };
      case "settings": return { kind: view.kind, locale: "en" };
      case "pending_modal": return { kind: view.kind, payload: { kind: "none" } };
      default: return { kind: view.kind, rows: [], total: 0 };
    }
  }
}

const slot = (over: Partial<SaveSlotCardMeta>): SaveSlotCardMeta => ({
  slot_id: "slot_1", label: "slot_1", year: 201, season: 2, seed: "7", byte_len: 4, schema_version: 1, is_autosave: false, ...over,
});
function store(base64: string, over: Partial<SaveSlotCardMeta>): void {
  const meta = slot(over);
  MEMORY_SLOT_STORE.set(meta.slot_id, { base64, slot: meta });
}

const mounted: MountedTree[] = [];
beforeEach(() => { location.search = ""; MEMORY_SLOT_STORE.clear(); });
afterEach(async () => {
  for (const tree of mounted.splice(0)) tree.unmount();
  await settle(10);
  clearViewCache();
  runtime.resetWindowRuntimeState();
});

interface Shell { readonly tree: MountedTree; readonly session: () => Session; readonly overlays: () => string[] }

/** Mounts the real session and draws its Title Screen / Game Menu overlays the way the shell does. */
async function mountShell(host: FakeHost, waitForData = true, connect: () => PortGameClient = () => host): Promise<Shell> {
  Object.assign(globalThis, { t105Connect: connect });
  let latest: Session | null = null;
  const App = () => {
    const session = useWorldSession({ ledgerOpen: false });
    latest = session;
    const drawn = session.activeOverlays.map((o) => {
      const props = { key: o.id, subject: o.subject, payload: o.payload, onClose: () => session.closeOverlay(o.id) };
      return o.id === "title_new_game" ? createElement(TitleNewGameModal, props) : createElement(GameMenuOverlay, props);
    });
    return createElement(SimSessionContext.Provider, { value: session.contextValue }, drawn);
  };
  const tree = await mountTree(createElement(App));
  mounted.push(tree);
  const session = (): Session => { assert.ok(latest !== null); return latest; };
  await until(() => latest !== null, "first render");
  if (waitForData) {
    await until(() => session().summary !== null && !session().busy, "world summary");
    await settle();
  }
  return { tree, session, overlays: () => session().activeOverlays.map((o) => o.id) };
}

/** Compared as a boolean: a failed assertion on the node itself would try to print the whole circular tree. */
const isShown = (tree: MountedTree, testId: string): boolean => tree.find(testId) !== null;

function pressEscape(): boolean {
  const ev = Object.assign(new Event("keydown", { cancelable: true }), { key: "Escape" });
  document.dispatchEvent(ev);
  return ev.defaultPrevented;
}

describe("T-105 cold-boot Title Screen", () => {
  it("is on screen, with its curtain, before the host has answered anything", async () => {
    const host = new FakeHost();
    let open = noop;
    host.viewGate = new Promise((resolve) => { open = resolve; });
    const { tree, session } = await mountShell(host, false);
    await until(() => tree.find("overlay-title_new_game") !== null, "title");
    assert.equal(session().summary, null);
    assert.equal(isShown(tree, "title-curtain"), true, "the empty map must never be visible");
    open();
    await until(() => session().summary !== null, "summary");
    await settle();
    assert.equal(isShown(tree, "overlay-title_new_game"), true);
    assert.equal(isShown(tree, "title-curtain"), true);
  });

  it("steps aside when the host already holds a living world", async () => {
    const host = new FakeHost();
    host.livingCount = 5000;
    const { overlays } = await mountShell(host);
    assert.deepEqual(overlays(), []);
  });

  it("comes back when the world is lost, and never opens in dev or e2e boots", async () => {
    const host = new FakeHost();
    host.livingCount = 5000;
    const { session, overlays } = await mountShell(host);
    host.livingCount = 0;
    session().bumpRevision("sim");
    await until(() => overlays().includes("title_new_game"), "title after the world was lost");

    for (const search of ["?dev=1", "?e2e=1"]) {
      location.search = search;
      const quiet = await mountShell(new FakeHost());
      assert.deepEqual(quiet.overlays(), [], search);
    }
  });

  it("reconcileAutoTitle only ever touches the title it opened itself", () => {
    const menu = { id: "game_menu", subject: "", payload: null };
    const byPlayer = { id: "title_new_game", subject: "", payload: { view: "new_game" } };
    const opened = reconcileAutoTitle([menu], 0, null);
    assert.deepEqual(opened.map((o) => o.id), ["title_new_game", "game_menu"], "the title goes under open menus");
    assert.equal(reconcileAutoTitle(opened, 0, null), opened, "no state change when nothing changed");
    assert.equal(reconcileAutoTitle(opened, null, null), opened);
    const [title, under] = reconcileAutoTitle(opened, null, "No host.", true);
    assert.deepEqual(title?.payload, { view: "title", auto: true, notice: "No host.", retryable: true }, "a boot error reaches the open title before any summary");
    assert.equal(under, menu);
    for (const kept of [[menu], [byPlayer]]) assert.equal(reconcileAutoTitle(kept, null, "x", true), kept, "an unsettled summary opens nothing");
    assert.deepEqual(reconcileAutoTitle(opened, 0, "Sim crashed.")[0]?.payload, { view: "title", auto: true, notice: "Sim crashed.", retryable: false });
    assert.deepEqual(reconcileAutoTitle(opened, 5000, null), [menu]);
    const manual = [byPlayer];
    assert.equal(reconcileAutoTitle(manual, 5000, null), manual);
    assert.equal(reconcileAutoTitle(manual, 0, "x"), manual);
  });
});

describe("T-105 cold-boot failures on the Title Screen (RC-W3CL05-03)", () => {
  it("shows a failed connection with Retry, and Retry connects", async () => {
    let attempts = 0;
    const host = new FakeHost();
    const { tree, session } = await mountShell(host, false, () => {
      attempts += 1;
      if (attempts === 1) throw new Error("WASM init boom");
      return host;
    });
    await until(() => tree.find("title-boot-notice") !== null, "boot notice");
    assert.match(tree.find("title-boot-notice")?.textContent ?? "", /WASM init boom/);
    assert.doesNotMatch(tree.text(), /Loading chronicle options/);
    tree.click("btn-title-boot-retry");
    await until(() => session().summary !== null && tree.find("title-footer-seed") !== null, "connected on retry");
    await settle();
    assert.equal(attempts, 2);
    assert.equal(isShown(tree, "title-boot-notice"), false);
    assert.equal(isShown(tree, "btn-title-open-new-game"), true);
    assert.equal(session().canImport, true);
  });

  it("shows a failed world summary with Retry, and Retry reads it again", async () => {
    const host = new FakeHost();
    host.summaryDown = true;
    const { tree, session } = await mountShell(host, false);
    await until(() => tree.find("title-boot-notice") !== null, "boot notice");
    assert.match(tree.find("title-boot-notice")?.textContent ?? "", /Summary failed/);
    host.summaryDown = false;
    tree.click("btn-title-boot-retry");
    await until(() => session().summary !== null, "summary on retry");
    await until(() => tree.find("title-boot-notice") === null, "notice cleared");
  });

  it("shows failed game data with Retry, and Retry loads it", async () => {
    const host = new FakeHost();
    host.dataLoaded = false;
    const { tree } = await mountShell(host, false);
    await until(() => tree.find("btn-title-boot-retry") !== null, "retry button");
    assert.match(tree.find("title-boot-notice")?.textContent ?? "", /HTTP 404/);
    host.dataLoaded = true;
    tree.click("btn-title-boot-retry");
    await until(() => tree.find("title-boot-notice") === null, "notice cleared");
    await settle();
    assert.equal(isShown(tree, "title-boot-notice"), false);
  });

  /** The session wires crash handlers only on an `ElectronGameClient`. */
  const asElectron = (host: FakeHost): PortGameClient => new Proxy(host, { getPrototypeOf: () => ElectronGameClient.prototype });

  it("explains a world lost in a crash, with nothing to retry", async () => {
    const host = new FakeHost();
    host.livingCount = 5000;
    const { tree, overlays } = await mountShell(host, true, () => asElectron(host));
    assert.deepEqual(overlays(), []);
    host.livingCount = 0;
    host.reconnect({ restarted: true, worldRestored: false, restoreError: "no_autosave" });
    await until(() => tree.find("title-boot-notice") !== null, "world-loss notice");
    await settle();
    assert.match(tree.find("title-boot-notice")?.textContent ?? "", /active world was lost \(no_autosave\)/);
    assert.equal(isShown(tree, "btn-title-boot-retry"), false);
  });

  it("opens the title when a reconnect ends without any other state change", async () => {
    const host = new FakeHost();
    host.livingCount = 5000;
    const { session, overlays } = await mountShell(host, true, () => asElectron(host));
    host.livingCount = 0;
    host.dataLoaded = false;
    // The game data reload hangs, then the port drops: a failure the session deliberately keeps quiet about.
    const realFetch = globalThis.fetch;
    let drop = noop;
    const hung = new Promise<never>((_resolve, reject) => { drop = () => reject(Object.assign(new Error("port closed"), { code: "transport_closed" })); });
    globalThis.fetch = () => hung;
    try {
      host.reconnect({ restarted: true, worldRestored: false });
      await until(() => session().summary?.living_count === 0, "empty summary during the reconnect");
      await settle();
      assert.deepEqual(overlays(), [], "nothing is decided while reconnecting");
      drop();
      await until(() => overlays().includes("title_new_game"), "title once the reconnect is over");
    } finally {
      globalThis.fetch = realFetch;
    }
  });
});

describe("T-105 Continue Latest Save", () => {
  it("offers the newest save by timestamp and loads exactly its bytes", async () => {
    store("b2xk", { slot_id: "slot_9", label: "older", updated_at_ms: 1_000 });
    store("bmV3", { slot_id: "autosave_1", label: "newer", character_name: "Hàn Lập", realm_index: 1, stage: 0, updated_at_ms: 2_000 });
    const host = new FakeHost();
    const { tree, overlays } = await mountShell(host);
    await until(() => tree.find("btn-title-continue") !== null, "continue button");
    assert.match(tree.find("title-latest-save-meta")?.textContent ?? "", /^Hàn Lập · .+ · Year 201 /);
    tree.click("btn-title-continue");
    await until(() => overlays().length === 0, "title closed");
    assert.deepEqual(host.commands.filter((c) => c.kind === "load_ttd2"), [{ kind: "load_ttd2", base64_bytes: "bmV3" }]);
  });

  it("keeps the title up with the reason when the save is refused", async () => {
    store("YmFk", { updated_at_ms: 1_000 });
    const host = new FakeHost();
    host.refuseLoad = true;
    const { tree, overlays } = await mountShell(host);
    await until(() => tree.find("btn-title-continue") !== null, "continue button");
    tree.click("btn-title-continue");
    await until(() => tree.find("title-command-status")?.getAttribute("role") === "alert", "refusal");
    assert.deepEqual(overlays(), ["title_new_game"]);
    tree.click("btn-title-load-saves");
    await until(() => overlays().includes("game_menu"), "load page");
    assert.equal(isShown(tree, "title-command-status"), false, "the refusal does not outlive the visit to Load Game");
  });

  it("has no Continue without a save, and says Resume once a world is live", async () => {
    const { tree } = await mountShell(new FakeHost());
    assert.equal(isShown(tree, "btn-title-continue"), false);
    assert.match(tree.find("btn-title-open-new-game")?.getAttribute("class") ?? "", /ttd-btn-commit/);
    assert.equal(tree.find("title-footer-seed")?.textContent, "No world loaded · v2.0.0");
    assert.equal(isShown(tree, "btn-title-copy-seed"), false);

    const props = { lang: "en", busy: false, hasDesktopQuit: false, onContinue: noop, onNewLife: noop, onLoadGame: noop, onOpenCodex: noop, onChangeLocale: noop, onOpenSettings: noop, onQuitDesktop: noop } as const;
    const live = renderToStaticMarkup(createElement(TitleLandingPage, { ...props, data: { has_active_world: true, current_year: 200, current_season: 1 } as never, latestSave: slot({}) }));
    assert.match(live, /Resume Journey/);
    assert.doesNotMatch(live, /Continue Latest Save|title-latest-save-meta/);
  });

  it("summarises bare slots without inventing a year", () => {
    assert.equal(formatLatestSaveSummary(slot({ label: "quicksave", year: 0, byte_len: 0 }), "en"), "quicksave");
    assert.match(formatLatestSaveSummary(slot({ character_name: "Hàn Lập" }), "vi"), /^Hàn Lập · Năm 201 /);
  });
});

describe("T-105 navigation returns", () => {
  it("Codex opens inside the title and both Back and Esc lead home", async () => {
    const { tree, overlays } = await mountShell(new FakeHost());
    for (const leave of [() => tree.click("btn-title-codex-back"), () => { assert.equal(pressEscape(), true); }]) {
      tree.click("btn-title-codex");
      await until(() => tree.find("btn-title-codex-back") !== null, "codex view");
      assert.equal(isShown(tree, "title-curtain"), true);
      leave();
      await until(() => tree.find("btn-title-codex") !== null, "title view");
      assert.deepEqual(overlays(), ["title_new_game"]);
    }
    assert.equal(pressEscape(), false, "Esc on the title itself is left to the shell");
  });

  it("Load Game opened from the title goes back to the title", async () => {
    const { tree, overlays } = await mountShell(new FakeHost());
    tree.click("btn-title-load-saves");
    await until(() => tree.find("btn-game-menu-back") !== null, "load page");
    tree.click("btn-game-menu-back");
    await until(() => tree.find("overlay-game_menu") === null, "menu closed");
    assert.deepEqual(overlays(), ["title_new_game"]);
  });

  it("Settings opens over the Game Menu, which is still there afterwards; subpages go back to the menu", async () => {
    const host = new FakeHost();
    host.livingCount = 5000;
    const { tree, session, overlays } = await mountShell(host);
    let settingsAsked = 0;
    const onAsk = (): void => { settingsAsked += 1; };
    window.addEventListener("ttd:open-settings", onAsk);
    session().openOverlay("game_menu");
    await until(() => tree.find("btn-game-menu-settings") !== null, "game menu");
    tree.click("btn-game-menu-settings");
    await settle();
    window.removeEventListener("ttd:open-settings", onAsk);
    assert.equal(settingsAsked, 1);
    assert.deepEqual(overlays(), ["game_menu"]);
    tree.click("game-menu-tab-help");
    await until(() => tree.find("btn-game-menu-back") !== null, "help page");
    tree.click("btn-game-menu-back");
    await until(() => tree.find("btn-game-menu-settings") !== null, "menu page again");
  });
});

describe("T-105 Retire Peacefully gate", () => {
  it("follows the host: closed with its reason before the pinnacle, open and confirmed at it", async () => {
    for (const canRetire of [false, true]) {
      const host = new FakeHost();
      host.livingCount = 5000;
      host.canRetire = canRetire;
      const { tree, session } = await mountShell(host);
      session().openOverlay("game_menu");
      await until(() => tree.find("btn-game-menu-retire") !== null, "retire button");
      await until(() => (tree.find("game-menu-retire-gate") === null) === canRetire, "gate settled");
      assert.equal(tree.find("btn-game-menu-retire")?.hasAttribute("disabled"), !canRetire);
      if (!canRetire) continue;
      tree.click("btn-game-menu-retire");
      await until(() => /This life ends here/.test(tree.text()), "confirmation");
      assert.equal(host.commands.some((c) => c.kind === "end_playthrough"), false, "one click never ends a life");
    }
  });

  it("claims no reason while the gate is still being read", async () => {
    const host = new FakeHost();
    host.livingCount = 5000;
    let answer = noop;
    host.successionGate = new Promise((resolve) => { answer = resolve; });
    const { tree, session } = await mountShell(host);
    session().openOverlay("game_menu");
    await until(() => tree.find("btn-game-menu-retire") !== null, "retire button");
    await settle();
    assert.equal(isShown(tree, "game-menu-retire-gate"), false);
    assert.equal(tree.find("btn-game-menu-retire")?.hasAttribute("disabled"), true);
    answer();
    await until(() => tree.find("game-menu-retire-gate") !== null, "gate settled");
  });

  it("names the gate and the read-only peek in all 3 locales", () => {
    const props = {
      busy: false, hasWorld: true, hasEmbodiedPlayer: true, canMutateWorld: true, canRetire: false, obsActive: false, confirmRetire: false, confirmDetach: false,
      hasDesktopQuit: false, detachTestId: "d", onResume: noop, onOpenSave: noop, onOpenLoad: noop, onToggleObserver: noop, onDetachObserver: noop, onCancelDetach: noop,
      onOpenSettings: noop, onOpenWiki: noop, onOpenHelp: noop, onRetire: noop, onCancelRetire: noop, onNewGame: noop, onQuitDesktop: noop,
    } satisfies Omit<MainPageProps, "lang">;
    for (const [lang, gate, peek] of [["en", "Requires Deity Transformation pinnacle", "Read-only Observer: OFF"], ["vi", "Cần Hóa Thần Đại Viên Mãn", "Quan sát (chỉ đọc)"], ["zh_CN", "需化神大圆满", "只读观想"]] as const) {
      const html = renderToStaticMarkup(createElement(GameMenuMainPage, { ...props, lang }));
      assert.ok(html.includes(gate) && html.includes(peek), lang);
    }
  });
});

describe("T-105 dev import button", () => {
  const bar = (devMode: boolean): string =>
    renderToStaticMarkup(createElement(TopHudBar, {
      transport: "wasm-worker", summary: null, player: null, realmSpecs: [], activeLens: "sect_realms", locale: "en", statusMessage: "", busy: false,
      canImport: true, devMode, outlinerOpen: false, ledgerOpen: false, onToggleOutliner: noop, onToggleLedger: noop, onCycleLens: noop,
      onImportY200: noop, onOpenSettings: noop, onOpenGameMenu: noop,
    }));

  it("is absent for players and present for dev and e2e boots", () => {
    assert.doesNotMatch(bar(false), /btn-import-y200/);
    assert.match(bar(true), /btn-import-y200/);
    location.search = "?e2e=1";
    assert.match(bar(false), /btn-import-y200/);
  });

  it("Resume from the Game Menu of an empty e2e boot leaves the shell usable (RC-W3CL05-01)", async () => {
    location.search = "?e2e=1";
    const { tree, session, overlays } = await mountShell(new FakeHost());
    session().openOverlay("game_menu");
    await until(() => tree.find("btn-game-menu-resume") !== null, "game menu");
    await settle();
    tree.click("btn-game-menu-resume");
    await settle();
    assert.deepEqual(overlays(), []);
    assert.equal(isShown(tree, "title-curtain"), false);
  });

  it("New Game in an empty dev boot has no curtain and can be left", async () => {
    location.search = "?dev=1";
    const { tree, session, overlays } = await mountShell(new FakeHost());
    session().openOverlay("title_new_game", "", { view: "new_game" });
    await until(() => tree.find("btn-title-back") !== null, "new game");
    await settle();
    assert.equal(isShown(tree, "title-curtain"), false);
    assert.equal(isShown(tree, "btn-title-close"), true);
    tree.click("btn-title-back");
    await until(() => overlays().length === 0, "closed");
  });

  it("isDevOrE2eBoot reads only an explicit flag", () => {
    assert.deepEqual(["", "?dev=0", "?e2e=true", "?spike=s3"].map((s) => isDevOrE2eBoot(s)), [false, false, false, false]);
    assert.deepEqual(["?dev=1", "?spike=s3&e2e=1", null].map((s) => isDevOrE2eBoot(s)), [true, true, true]);
  });
});

describe("T-105 callers of the empty shell", () => {
  const read = (rel: string): string => fs.readFileSync(fileURLToPath(new URL(rel, import.meta.url)), "utf8");

  it("every Playwright spec that needs the bare shell says so in its URL (RC-W3CL05-01)", () => {
    const offenders: string[] = [];
    for (const file of fs.readdirSync(fileURLToPath(new URL("./", import.meta.url)))) {
      if (!file.endsWith(".spec.ts") || file.startsWith("t105_cold_boot")) continue;
      for (const [, url = ""] of read(`./${file}`).matchAll(/\.goto\(\s*["'`]([^"'`]*)/g)) {
        if (!url.startsWith("/__") && !/[?&](?:e2e|dev)=1/.test(url)) offenders.push(`${file}: ${url}`);
      }
    }
    assert.deepEqual(offenders, []);
  });

  it("the smoke, compare and live-probe runners boot past the title too (RC-W3CL05-01)", () => {
    assert.match(read("../scripts/smoke_3browser_runner.mjs"), /page\.goto\(`\$\{PREVIEW_URL\}\/\?e2e=1`/);
    assert.match(read("../../../tools/compare_preview.py"), /http:\/\/127\.0\.0\.1:\{port\}\/\?e2e=1/);
    const probe = read("../../../tools/qa/ui_live_probe.mjs");
    assert.match(probe, /page\.goto\(resolveProbeUrl\(opts\.url, opts\.skipY200\)/);
    const source = /function resolveProbeUrl[\s\S]*?\n\}/.exec(probe)?.[0] ?? "";
    const resolve = vm.runInNewContext(`(${source})`, { URL }) as (url: string, skipY200: boolean) => string;
    assert.equal(resolve("http://h:1/", false), "http://h:1/?e2e=1");
    assert.equal(resolve("http://h:1/?dev=1", false), "http://h:1/?dev=1");
    assert.equal(resolve("http://h:1/", true), "http://h:1/", "a title-screen probe keeps the player's boot");
  });

  it("App mounts the turn controls only over a live world (RC-W3CL05-02)", () => {
    assert.match(read("../src/App.tsx"), /\{!observerModeActive && worldLoaded && \(\s*<TurnControls/);
  });
});
