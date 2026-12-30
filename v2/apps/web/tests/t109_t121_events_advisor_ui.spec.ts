/**
 * Wave 5B Lane 5B-6 Browser Proof (`T-109`, `T-121`, `HANDOFF-HUD-01`, `RC-W5B6-01..07`):
 * - `RC-W5B6-01` & `RC-W5B6-02`: Real `<ShellWindowHosts>` + `useShellHotkeys` Peek Map `inert` release,
 *   live HUD & map clickability while minimized, deterministic Escape unwind ordering (`map_context` ->
 *   `AdvisorFoldPopover` -> `WindowHost` drawer -> restore `EventDialogueModal`), and `Enter` End-Turn guard.
 * - `RC-W5B6-03`: Blocked News open under `isFullScreenLocked` preserves unread badge; mounting real `NewsPanel` clears it.
 * - `RC-W5B6-04`: `AdvisorFoldPopover` non-overlap geometry against 2-line `MapHoverTooltipCard`, `turn-controls`,
 *   and `.ttd-dev-strip` at both 720p and 1080p.
 * - `RC-W5B6-05`: Stale armed lethal choice auto-unarms on payload mutation (numeric hotkey works immediately)
 *   and `worldResetEpoch` (`resetWindowRuntimeState()`) resets `minimized` & `armedChoiceId`.
 * - `RC-W5B6-06`: Same-key `<TraitPill>` updates `<img src>` on prop change; `ttd:alert-mutes-changed` updates
 *   `topbar-advisor-badge` & `advisor-total-count` live without mutating `player` or `summary`.
 * - `RC-W5B6-07`: `PlaceholderArt` (`72x88`) renders unbroken `PLACEHOLDER` (`scrollWidth <= clientWidth`),
 *   `advisor-fold-scroll-body` starts at `scrollTop = 0`, and captures all 8 retained 720p/1080p PNGs.
 *
 * Strictly ZERO fixed sleep timers! Uses deterministic `expect` / `waitForFunction` / `requestAnimationFrame`.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Locator, type Page } from "@playwright/test";

declare global {
  interface Window {
    __setMode?: (mode: string) => void;
    __openMapContext?: () => void;
    __openTestDrawer?: () => void;
    __mutateDisableLethal?: () => void;
    __triggerWorldReset?: () => void;
    __reopenEvent?: () => void;
    __getShellCounters?: () => {
      readonly mapClicks: number;
      readonly endTurnCalls: number;
      readonly closeEventCalls: number;
      readonly commands: readonly { readonly kind?: string; readonly choice_id?: string }[];
    };
    __setDevMode?: (enabled: boolean) => void;
    __setNewsBlocked?: (blocked: boolean) => void;
    __openNewsPanel?: () => void;
    __setDynamicTrait?: (id: string, name: string) => void;
  }
}

const HERE = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(HERE, "../../../../production/qa/evidence/v2");
const SIZES = [
  { width: 1280, height: 720 },
  { width: 1920, height: 1080 },
] as const;

async function waitTwoFrames(page: Page): Promise<void> {
  await page.evaluate(
    () => new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))),
  );
}

async function assertImagesLoaded(page: Page): Promise<void> {
  await page.waitForFunction(() =>
    Array.from(document.querySelectorAll("img")).every((img) => img.complete && img.naturalWidth > 0),
  );
}

async function assertNoClipping(scope: Locator, label: string): Promise<void> {
  const clipped = await scope.evaluate((root) => {
    const frame = root.getBoundingClientRect();
    const bad: string[] = [];
    for (const el of root.querySelectorAll("button, strong, span, section")) {
      const r = el.getBoundingClientRect();
      if (r.width <= 0 || r.height <= 0) continue;
      if (r.right > frame.right + 2 || r.left < frame.left - 2) {
        bad.push(el.getAttribute("data-testid") ?? (el.textContent ?? "").trim().slice(0, 32));
      }
    }
    return bad;
  });
  expect(clipped, `Clipping detected in ${label}`).toEqual([]);
}

function buildHarnessHtml(scriptBody: string, title: string): string {
  return `<!doctype html>
<html lang="en" data-theme="rosewood" data-colorblind="false" data-locale="en">
<head><meta charset="utf-8" /><title>${title}</title></head>
<body>
  <div id="root"></div>
  <script type="module">
    import RefreshRuntime from "/@react-refresh";
    RefreshRuntime.injectIntoGlobalHook(window);
    window.$RefreshReg$ = () => {};
    window.$RefreshSig$ = () => (t) => t;
    window.__vite_plugin_react_preamble_installed__ = true;
    const __mainSrc = await (await fetch("/src/main.tsx")).text();
    const __reactUrl = /from\\s+["']([^"']*\\/react\\.js(?:\\?[^"']*)?)["']/.exec(__mainSrc)?.[1];
    const __reactDomUrl = /from\\s+["']([^"']*\\/react-dom_client\\.js(?:\\?[^"']*)?)["']/.exec(__mainSrc)?.[1];
    if (!__reactUrl || !__reactDomUrl) {
      throw new Error("Unable to resolve Vite React module URLs from /src/main.tsx");
    }
    const __reactMod = await import(__reactUrl);
    const React = __reactMod.default ?? __reactMod;
    const { useCallback, useReducer, useRef, useState } = React;
    const __reactDomMod = await import(__reactDomUrl);
    const createRoot = __reactDomMod.createRoot ?? __reactDomMod.default?.createRoot;
    await import("/src/theme/rosewood.css");
    await import("/src/theme/rosewood_kit.css");
    await import("/src/ui/hud/hud_chrome.css");
    ${scriptBody}
  </script>
</body>
</html>`;
}

let errors: string[] = [];

test.beforeEach(({ page }) => {
  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });
  errors = [];
  page.on("console", (msg) => {
    // Vite's HMR client cannot open its websocket from synthetic routed harness pages; not app output.
    if (
      msg.type() === "error" &&
      !msg.location().url.includes("/@vite/client") &&
      !msg.text().includes("ERR_BLOCKED_BY_LOCAL_NETWORK_ACCESS_CHECKS")
    ) {
      errors.push(`console.error: ${msg.text()}`);
    }
  });
  page.on("pageerror", (err) => errors.push(`pageerror: ${String(err)}`));
  page.on("response", (res) => {
    if (res.status() >= 400) errors.push(`HTTP ${res.status()} ${res.url()}`);
  });
});

test.afterEach(() => {
  expect(errors, "Zero console, page, and HTTP 4xx/5xx errors required").toEqual([]);
});

test("T-109 EventDialogueModal + ShellWindowHosts + useShellHotkeys: open PNG, Peek Map inert release, Esc stack & payload reset", async ({ page }) => {
  const html = buildHarnessHtml(
    `
    const { ShellWindowHosts } = await import("/src/ui/shell/ShellWindowHosts.tsx");
    const { createWindowHostState, windowHostReducer } = await import("/src/ui/shell/window_host.ts");
    const { createFullScreenHostState, fullScreenHostReducer } = await import("/src/ui/shell/full_screen_host.ts");
    const { useShellHotkeys } = await import("/src/ui/hud/use_shell_hotkeys.ts");
    const { TooltipChain } = await import("/src/ui/tooltip/tooltip_chain.ts");
    const { TopHudBar } = await import("/src/ui/hud/TopHudBar.tsx");
    const { PlayerPortraitDock } = await import("/src/ui/hud/PlayerPortraitDock.tsx");
    const { TurnControls } = await import("/src/ui/turn/TurnControls.tsx");
    const { bindSharedSession, resetWindowRuntimeState } = await import("/src/ui/components/window_runtime.ts");

    const commands = [];
    bindSharedSession({
      ensureClient: async () => ({
        request: async (req) => {
          if (req.kind === "view") {
            if (req.view.kind === "news_feed") {
              return { kind: "view", view: { kind: "news_feed", rows: [], total: 0, unread_ids: [], row_meta: {}, category_counts: { all: 0, world: 0, sects: 0, cast: 0, personal: 0, chronicles: 0, divine: 0, major: 0, watched: 0 } } };
            }
            if (req.view.kind === "observer_dashboard") {
              return { kind: "view", view: { kind: "observer_dashboard", observer_mode: false, sandbox_enabled: false } };
            }
            if (req.view.kind === "character_detail") {
              return { kind: "view", view: { kind: "character_detail", person_id: req.view.person_id, name: req.view.person_id === "p77" ? "Elder Mạc" : "Hàn Lập", age: 120, realm_index: 2, sect_id: null, sect_name: "Cloudmist Sect", sex: "m", portrait_path: null, ties: [], stats: [], traits: [], cong_phap: [], gear: [] } };
            }
          }
          return { kind: "action_ack", action: "ok", message: "Resolved.", audio_cues: [] };
        },
        close: () => {},
      }),
      bumpRevision: () => {},
      postCommand: async (cmd) => {
        commands.push(cmd);
        return { kind: "action_ack", action: cmd.kind, message: "Resolved.", audio_cues: [] };
      },
    });

    const player = {
      person_id: "p1", name: "Hàn Lập", nickname: null, is_player: true, alive: true,
      age: 34, lifespan_max: 120, realm_index: 1, realm_name: "Foundation Establishment", stage: 1, level: 4,
      tu_vi: 420, dan_doc: 18, tam_ma: 22, hp_ratio: 0.92, balance_lt: 680, combat_rating: 310,
      sect_id: "s1", sect_name: "Thiên Xu Tông", sect_rank: "Inner Disciple",
      location_id: "l10", location_name: "Jade Ridge",
      stats: [{ key: "tu_vi_req", label: "Req", total: 800 }, { key: "tu_vi_rate_season", label: "Rate", total: 42 }],
      cong_phap: [], gear: [], traits: [], ties: [], formation: { preset_slot: "0", diagram_id: null, diagram_name: "", slotted_arts: 0 },
      co_residing: false, known_manuals: [], plain_arts: [], qualified_variant_elems: [],
    };
    const summary = {
      year: 1204, season: 2, living_count: 5112, dead_count: 88, total_people: 5200,
      item_count: 400, sect_count: 50, province_count: 1296, place_count: 254, tie_count: 900,
      event_count: 24, player_id: "p1", player_balance: 680, money_ledger_gap: 0, sim_hash: "0x1",
      frontend: { outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false, observer_last_run_speed: "1x", observer_auto_pause: {}, observer_drawer_open: false, map_traveler_filter: { mortal: "off", observer: "watched" }, observer_map_lens: "sect_realms", outliner_pins_structured: [], focus_baselines_structured: {}, first_steps_dismissed: false, first_steps_done: [] },
      data_loaded: true, active_json_count: 88, player_at_war: false, in_calamity: false,
      observer_mode: false, playthrough_status: "active", retreat_wake_on_event: true, retreat_wake_on_season_cap: true, retreat_max_seasons: 20,
      advisor: { ripe_herb_count: 2, alchemy_ready: true, unspent_dao_points: 1, claim_box_count: 0, active_auction_count: 0, sect_duty_available: false, urgent_quest_count: 0, injured: false, beast_ready_count: 0, formation_issue: false, abode_upkeep_shortfall: false, unequipped_gear_slot: false, great_project_pending: false, tribulation_ready: false },
    };

    const baseEventPayload = {
      kind: "event",
      event_id: "ev_ridge_ambush",
      title: "Ambush at Cloudmist Ridge",
      body_markup: "A rogue Golden Core cultivator steps out from the mist, sword drawn, demanding your spirit herbs.",
      chain_id: "chain_ridge_01",
      speaker_id: "p77",
      speaker_name: "Elder Mạc",
      check_talisman_available: true,
      check_talisman_name: "Godspeed Talisman",
      check_talisman_bonus: 15,
      choices: [
        { choice_id: "evade", label: "Invoke Wind Step and slip past", hint: "65% · Agility check", disabled: false },
        { choice_id: "execute_foe", label: "Execute the ambusher without mercy", hint: "Deadly · Irreversible", disabled: false },
        { choice_id: "parley", label: "Offer 50 LT to pass peacefully", hint: "-50 LT", disabled: false },
      ],
    };

    const mercyPayload = {
      kind: "mercy",
      fight_id: "fight_77",
      opponent_id: "p77",
      opponent_name: "Lý Hắc",
      options: ["spare", "rob", "execute"],
      effect_lines: ["You shattered Lý Hắc's protective ward in 14 exchanges."],
      target_close_ties: 3,
    };

    function App() {
      const [windowState, dispatchWindow] = useReducer(windowHostReducer, undefined, () => createWindowHostState());
      const [fullScreenState, dispatchFullScreen] = useReducer(fullScreenHostReducer, undefined, () => createFullScreenHostState());
      const [activeOverlays, setActiveOverlays] = useState(() => [{ id: "event_modal", subject: "", payload: baseEventPayload }]);
      const [settingsOpen, setSettingsOpen] = useState(false);
      const [lensMenuOpen, setLensMenuOpen] = useState(false);
      const [observerRunning, setObserverRunning] = useState(false);
      const [mapClicks, setMapClicks] = useState(0);
      const endTurnCallsRef = useRef(0);
      const closeEventCallsRef = useRef(0);
      const tooltipChainRef = useRef(new TooltipChain());
      const wikiNavGenRef = useRef(0);

      const openOverlay = useCallback((id, subject = "", payload = undefined) => {
        setActiveOverlays((prev) => [...prev.filter((o) => o.id !== id), { id, subject, payload }]);
      }, []);
      const closeOverlay = useCallback((id) => {
        if (id === "event_modal") closeEventCallsRef.current += 1;
        setActiveOverlays((prev) => (id ? prev.filter((o) => o.id !== id) : prev.slice(0, -1)));
      }, []);

      window.__setMode = (m) => {
        setActiveOverlays([{ id: "event_modal", subject: "", payload: m === "event" ? baseEventPayload : mercyPayload }]);
      };
      window.__openMapContext = () => openOverlay("map_context", "v10", { x: 420, y: 260, label: "Cloudmist Ridge" });
      window.__openTestDrawer = () => dispatchWindow({ type: "push", kind: "news", subject: "", title: "News" });
      window.__mutateDisableLethal = () => {
        setActiveOverlays((prev) =>
          prev.map((o) =>
            o.id !== "event_modal"
              ? o
              : {
                  ...o,
                  payload: {
                    ...baseEventPayload,
                    choices: baseEventPayload.choices.map((c) =>
                      c.choice_id === "execute_foe" ? { ...c, disabled: true } : c,
                    ),
                  },
                },
          ),
        );
      };
      window.__triggerWorldReset = () => resetWindowRuntimeState();
      window.__reopenEvent = () => setActiveOverlays([{ id: "event_modal", subject: "", payload: baseEventPayload }]);
      window.__getShellCounters = () => ({
        mapClicks,
        endTurnCalls: endTurnCallsRef.current,
        closeEventCalls: closeEventCallsRef.current,
        commands: commands.slice(),
      });

      useShellHotkeys({
        tooltipChainRef,
        wikiNavGenRef,
        activeOverlays,
        settingsOpen,
        lensMenuOpen,
        observerRunning,
        selectedProvId: 10,
        windowState,
        fullScreenState,
        dispatchWindow,
        dispatchFullScreen,
        closeOverlay,
        openOverlay,
        setSettingsOpen,
        setLensMenuOpen,
        setObserverRunning,
        loadTooltip: async () => null,
        bumpTooltip: () => {},
        onEndTurn: () => { endTurnCallsRef.current += 1; },
      });

      const noop = () => {};
      const sessionContext = {
        client: null,
        revision: 1,
        bumpRevision: noop,
        observerModeActive: false,
        setObserverModeActive: noop,
        postCommand: async (cmd) => {
          commands.push(cmd);
          return { kind: "action_ack", action: cmd.kind, message: "Resolved.", audio_cues: [] };
        },
        openOverlay,
        closeOverlay,
        activeOverlays,
      };

      const chrome = React.createElement(TopHudBar, {
        transport: "wasm-worker", summary, player, realmSpecs: [], activeLens: "sect_realms",
        locale: "en", statusMessage: "Ready", busy: false, canImport: false, devMode: false,
        outlinerOpen: false, ledgerOpen: false, onToggleOutliner: noop, onToggleLedger: noop,
        onCycleLens: noop, onImportY200: noop, onOpenSettings: () => setSettingsOpen(true),
        onOpenGameMenu: () => openOverlay("game_menu"),
        onOpenWindow: (kind) => dispatchWindow({ type: "push", kind, subject: "", title: kind }),
      });

      return React.createElement(
        ShellWindowHosts,
        { sessionContext, windowState, dispatchWindow, fullScreenState, dispatchFullScreen, settingsOpen, lensMenuOpen, chrome },
        React.createElement("main", { className: "ttd-shell", style: { background: "radial-gradient(circle at 45% 42%, #3a2b1d, #1b120c)" } },
          React.createElement("button", {
            type: "button",
            className: "ttd-btn",
            "data-testid": "btn-map-inspect-target",
            style: { position: "absolute", left: 140, top: 240, zIndex: 10 },
            onClick: () => setMapClicks((c) => c + 1),
          }, "Inspect Cloudmist Ridge (" + mapClicks + ")"),
          React.createElement(PlayerPortraitDock, { player, locale: "en", onOpenCharacter: noop }),
          React.createElement(TurnControls, { focus: "cultivate", season: 2, reminderCount: 2, busy: false, hoverLabel: "Cloudmist Ridge (North Province)", locale: "en", onChangeFocus: noop, onOpenFocusComparison: noop, onNextSeason: () => { endTurnCallsRef.current += 1; } }),
        ),
      );
    }
    createRoot(document.getElementById("root")).render(React.createElement(App));
    `,
    "T-109 ShellWindowHosts + EventDialogueModal Proof",
  );

  await page.route("**/__t109_event.html", (route) =>
    route.fulfill({ status: 200, contentType: "text/html; charset=utf-8", body: html }),
  );
  await page.setViewportSize(SIZES[0]);
  await page.goto("/__t109_event.html", { waitUntil: "domcontentloaded" });

  await expect(page.getByTestId("overlay-event_modal")).toBeVisible();
  await expect(page.getByTestId("event-speaker-name")).toHaveText("Elder Mạc");
  await expect(page.getByTestId("event-talisman-name")).toHaveText("Godspeed Talisman");
  await expect(page.getByTestId("event-talisman-bonus")).toHaveText("+15 check");
  await assertImagesLoaded(page);

  // RC-W5B6-01: While EventDialogueModal is open, BOTH hud-chrome-layer and bgContent wrapper MUST be inert & aria-hidden.
  const readInertState = async () =>
    page.evaluate(() => {
      const chrome = document.querySelector<HTMLElement>('[data-testid="hud-chrome-layer"]');
      const mapBtn = document.querySelector<HTMLElement>('[data-testid="btn-map-inspect-target"]');
      const bgWrap = mapBtn?.closest("main")?.parentElement ?? null;
      return {
        chromeInert: chrome?.inert ?? null,
        chromeAriaHidden: chrome?.getAttribute("aria-hidden") ?? null,
        bgInert: bgWrap?.inert ?? null,
        bgAriaHidden: bgWrap?.getAttribute("aria-hidden") ?? null,
      };
    });

  expect(await readInertState()).toEqual({
    chromeInert: true,
    chromeAriaHidden: "true",
    bgInert: true,
    bgAriaHidden: "true",
  });

  // Toggle Talisman Aid armed -> check choice reveals +15 bonus preview pill.
  await page.getByTestId("btn-event-talisman-toggle").click();
  await expect(page.getByTestId("btn-event-talisman-toggle")).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByTestId("event-choice-talisman-bonus-evade")).toContainText("+15");

  // Arm lethal choice -> inline Cancel-first confirmation bar is visible; capture RC-W5B6-07 open modal PNGs at 720p & 1080p!
  await page.getByTestId("btn-event-choice-execute_foe").click();
  await expect(page.getByTestId("event-choice-confirm-bar")).toBeVisible();
  await expect(page.getByTestId("btn-event-confirm-cancel")).toBeFocused();
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await waitTwoFrames(page);
    await assertNoClipping(page.getByTestId("overlay-event_modal"), `event-open-${size.height}p`);
    await page.screenshot({ path: path.join(EVIDENCE_DIR, `t109_event_modal_open_${size.height}p.png`) });
  }
  await page.setViewportSize(SIZES[0]);

  // Escape unwinds armed confirmation without closing modal.
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("event-choice-confirm-bar")).toHaveCount(0);
  await expect(page.getByTestId("overlay-event_modal")).toBeVisible();

  // Minimize / Peek Map -> RC-W5B6-01 MUST release inert & aria-hidden synchronously on BOTH chrome and background!
  await page.getByTestId("btn-event-minimize").click();
  await expect(page.getByTestId("overlay-event_modal")).toHaveCount(0);
  await expect(page.getByTestId("event-modal-minimized-pill")).toBeVisible();
  expect(await readInertState()).toEqual({
    chromeInert: false,
    chromeAriaHidden: null,
    bgInert: false,
    bgAriaHidden: null,
  });

  // Real clicks inside ShellWindowHosts chrome (TopHudBar) AND background map MUST fire while minimized!
  await page.getByTestId("btn-map-inspect-target").click();
  await expect(page.getByTestId("btn-map-inspect-target")).toContainText("(1)");
  await page.getByTestId("btn-toggle-advisor-fold").click();
  await expect(page.getByTestId("advisor-fold-panel")).toBeVisible();

  // RC-W5B6-02 Esc order #2: Escape closes AdvisorFoldPopover while event stays minimized!
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("advisor-fold-panel")).toHaveCount(0);
  await expect(page.getByTestId("event-modal-minimized-pill")).toBeVisible();

  // Capture clean minimized screenshots at 720p & 1080p.
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await waitTwoFrames(page);
    await assertNoClipping(page.getByTestId("event-modal-minimized-pill"), `event-minimized-${size.height}p`);
    await page.screenshot({ path: path.join(EVIDENCE_DIR, `t109_event_modal_minimize_${size.height}p.png`) });
  }
  await page.setViewportSize(SIZES[0]);

  // RC-W5B6-02 Esc order #1: Open map_context above minimized event -> Esc closes map_context ONLY (never event_modal)!
  await page.evaluate(() => window.__openMapContext?.());
  await expect(page.getByTestId("overlay-map_context")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("overlay-map_context")).toHaveCount(0);
  await expect(page.getByTestId("event-modal-minimized-pill")).toBeVisible();

  // RC-W5B6-02 Esc order #3: Open WindowHost drawer -> Esc closes drawer while event stays minimized!
  await page.evaluate(() => window.__openTestDrawer?.());
  await expect(page.getByTestId("window-host-drawer")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0);
  await expect(page.getByTestId("event-modal-minimized-pill")).toBeVisible();

  // RC-W5B6-02 Enter guard: blur any focused button so Enter reaches useShellHotkeys and MUST NOT trigger onEndTurn!
  await page.evaluate(() => {
    if (document.activeElement instanceof HTMLElement) document.activeElement.blur();
  });
  await page.keyboard.press("Enter");
  const midCounters = await page.evaluate(() => window.__getShellCounters?.());
  expect(midCounters?.endTurnCalls).toBe(0);
  expect(midCounters?.closeEventCalls).toBe(0);

  // RC-W5B6-02 Esc order #5: With all higher surfaces closed, Esc restores EventDialogueModal (and never calls closeOverlay)!
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("overlay-event_modal")).toBeVisible();
  await expect(page.getByTestId("btn-event-talisman-toggle")).toHaveAttribute("aria-pressed", "true");
  expect(await readInertState()).toEqual({
    chromeInert: true,
    chromeAriaHidden: "true",
    bgInert: true,
    bgAriaHidden: "true",
  });
  const afterEscRestore = await page.evaluate(() => window.__getShellCounters?.());
  expect(afterEscRestore?.closeEventCalls).toBe(0);

  // Minimize and restore via btn-event-restore button -> inert returns cleanly.
  await page.getByTestId("btn-event-minimize").click();
  await expect(page.getByTestId("event-modal-minimized-pill")).toBeVisible();
  await page.getByTestId("btn-event-restore").click();
  await expect(page.getByTestId("overlay-event_modal")).toBeVisible();
  expect(await readInertState()).toEqual({
    chromeInert: true,
    chromeAriaHidden: "true",
    bgInert: true,
    bgAriaHidden: "true",
  });

  // RC-W5B6-05: worldResetEpoch bump (resetWindowRuntimeState) resets minimized & armedChoiceId on same event_id!
  await page.getByTestId("btn-event-minimize").click();
  await expect(page.getByTestId("event-modal-minimized-pill")).toBeVisible();
  await page.evaluate(() => window.__triggerWorldReset?.());
  await expect(page.getByTestId("overlay-event_modal")).toBeVisible();
  await expect(page.getByTestId("event-modal-minimized-pill")).toHaveCount(0);

  // RC-W5B6-05: Arm lethal choice execute_foe -> mutate choices disabling execute_foe on same event_id ->
  // confirm bar disappears AND numeric hotkey "3" immediately resolves parley!
  await page.getByTestId("btn-event-choice-execute_foe").click();
  await expect(page.getByTestId("event-choice-confirm-bar")).toBeVisible();
  await page.evaluate(() => window.__mutateDisableLethal?.());
  await expect(page.getByTestId("event-choice-confirm-bar")).toHaveCount(0);
  await page.keyboard.press("3");
  await page.waitForFunction(() => {
    const c = window.__getShellCounters?.();
    return Boolean(c?.commands.some((cmd) => cmd.kind === "resolve_event_choice" && cmd.choice_id === "parley"));
  });

  // Reopen in Mercy mode -> Execute arms Cancel-first confirmation -> Escape unwinds cleanly.
  await page.evaluate(() => window.__setMode?.("mercy"));
  await expect(page.getByTestId("event-payload-mercy")).toBeVisible();
  await page.getByTestId("btn-mercy-execute").click();
  await expect(page.getByTestId("mercy-confirm-bar")).toBeVisible();
  await expect(page.getByTestId("btn-mercy-confirm-cancel")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("mercy-confirm-bar")).toHaveCount(0);
  await expect(page.getByTestId("event-payload-mercy")).toBeVisible();
});

test("T-109 Advisor Fold & News Badge: geometry clearance, alert mute reactivity & NewsPanel unread sync", async ({ page }) => {
  const html = buildHarnessHtml(
    `
    const { SimSessionContext } = await import("/src/ui/hud/use_world_session.ts");
    const { TopHudBar } = await import("/src/ui/hud/TopHudBar.tsx");
    const { PlayerPortraitDock } = await import("/src/ui/hud/PlayerPortraitDock.tsx");
    const { TurnControls } = await import("/src/ui/turn/TurnControls.tsx");
    const { WindowTooltipPortal } = await import("/src/ui/components/WindowTooltipPortal.tsx");
    const { publishAuthoritativeNewsUnread } = await import("/src/ui/hud/advisor_news_sync.ts");
    const { bindSharedSession } = await import("/src/ui/components/window_runtime.ts");
    const { default: NewsPanel } = await import("/src/ui/windows/news/route.tsx");

    bindSharedSession({
      ensureClient: async () => ({
        request: async (req) => {
          if (req.kind === "view" && req.view.kind === "news_feed") {
            return { kind: "view", view: { kind: "news_feed", rows: [], total: 0, unread_ids: [], row_meta: {}, category_counts: { all: 0, world: 0, sects: 0, cast: 0, personal: 0, chronicles: 0, divine: 0, major: 0, watched: 0 } } };
          }
          if (req.kind === "view" && req.view.kind === "observer_dashboard") {
            return { kind: "view", view: { kind: "observer_dashboard", observer_mode: false, sandbox_enabled: false } };
          }
          return { kind: "action_ack", action: "ok", message: "", audio_cues: [] };
        },
        close: () => {},
      }),
      bumpRevision: () => {},
    });

    const player = {
      person_id: "p1", name: "Hàn Lập", nickname: null, is_player: true, alive: true,
      age: 112, lifespan_max: 120, realm_index: 2, realm_name: "Golden Core", stage: 3, level: 9,
      tu_vi: 1200, dan_doc: 58, tam_ma: 52, hp_ratio: 0.62, balance_lt: 12, combat_rating: 840,
      sect_id: "s1", sect_name: "Thiên Xu Tông", sect_rank: "Elder",
      location_id: "l10", location_name: "Ngọc Lộ",
      stats: [{ key: "tu_vi_req", label: "Req", total: 1000 }, { key: "tu_vi_rate_season", label: "Rate", total: 40 }],
      cong_phap: [], gear: [{ slot: "weapon", item_id: null, item_name: null, rarity: null }], traits: [], ties: [],
      formation: { preset_slot: "0", diagram_id: null, diagram_name: "", slotted_arts: 0 },
      co_residing: false, known_manuals: [], plain_arts: [], qualified_variant_elems: [],
    };
    const advisor = {
      ripe_herb_count: 3, alchemy_ready: true, unspent_dao_points: 4, claim_box_count: 2,
      active_auction_count: 1, sect_duty_available: true, urgent_quest_count: 1, injured: true,
      beast_ready_count: 1, formation_issue: true, abode_upkeep_shortfall: true,
      unequipped_gear_slot: true, great_project_pending: true, tribulation_ready: true,
    };
    const summary = {
      year: 1208, season: 0, living_count: 5112, dead_count: 102, total_people: 5214,
      item_count: 420, sect_count: 50, province_count: 1296, place_count: 254, tie_count: 920,
      event_count: 28, player_id: "p1", player_balance: 12, money_ledger_gap: 0, sim_hash: "0x2",
      frontend: { outliner_pins: [], focus_baselines: {}, once_per_bottleneck: false, once_per_lifespan: false, observer_last_run_speed: "1x", observer_auto_pause: {}, observer_drawer_open: false, map_traveler_filter: { mortal: "off", observer: "watched" }, observer_map_lens: "sect_realms", outliner_pins_structured: [], focus_baselines_structured: {}, first_steps_dismissed: false, first_steps_done: [] },
      data_loaded: true, active_json_count: 88, player_at_war: false, in_calamity: false,
      observer_mode: false, playthrough_status: "active", retreat_wake_on_event: true, retreat_wake_on_season_cap: true, retreat_max_seasons: 20,
      advisor,
    };

    function App() {
      const [devMode, setDevMode] = useState(false);
      const [newsBlocked, setNewsBlocked] = useState(true);
      const [newsOpen, setNewsOpen] = useState(false);
      window.__setDevMode = setDevMode;
      window.__setNewsBlocked = setNewsBlocked;
      window.__openNewsPanel = () => setNewsOpen(true);

      React.useEffect(() => {
        window.localStorage.removeItem("ttd2_muted_alert_kinds_v1");
        publishAuthoritativeNewsUnread(5, 28);
      }, []);

      const noop = () => {};
      const sessionCtx = {
        client: null, revision: 1, bumpRevision: noop, observerModeActive: false,
        setObserverModeActive: noop, postCommand: async () => ({ kind: "action_ack", action: "ok", message: "", audio_cues: [] }),
        openOverlay: noop, closeOverlay: noop, activeOverlays: [],
      };
      return React.createElement(
        SimSessionContext.Provider,
        { value: sessionCtx },
        React.createElement(WindowTooltipPortal),
        React.createElement("main", { className: "ttd-shell", style: { background: "radial-gradient(circle at 45% 42%, #3a2b1d, #1b120c)" } },
          React.createElement(TopHudBar, {
            transport: "wasm-worker", summary, player, realmSpecs: [], activeLens: "sect_realms",
            locale: "en", statusMessage: "Ready", busy: false, canImport: false, devMode,
            outlinerOpen: true, ledgerOpen: false,
            onToggleOutliner: noop, onToggleLedger: noop, onCycleLens: noop, onImportY200: noop,
            onOpenSettings: noop, onOpenGameMenu: noop,
            onOpenWindow: (kind) => {
              if (kind === "news" && !newsBlocked) setNewsOpen(true);
            },
          }),
          React.createElement(PlayerPortraitDock, { player, locale: "en", onOpenCharacter: noop }),
          React.createElement(TurnControls, { focus: "cultivate", season: 0, reminderCount: 1, busy: false, hoverLabel: "Ngọc Lộ (North Province)", locale: "en", onChangeFocus: noop, onOpenFocusComparison: noop, onNextSeason: noop }),
          newsOpen && React.createElement("aside", { style: { position: "fixed", top: 84, left: 16, width: 520, height: 420, zIndex: 40 } },
            React.createElement(NewsPanel, { subject: "", section: "", locked: false }),
          ),
        ),
      );
    }
    createRoot(document.getElementById("root")).render(React.createElement(App));
    `,
    "T-109 Advisor Fold & News Badge Proof",
  );

  await page.route("**/__t109_advisor.html", (route) =>
    route.fulfill({ status: 200, contentType: "text/html; charset=utf-8", body: html }),
  );
  await page.setViewportSize(SIZES[0]);
  await page.goto("/__t109_advisor.html", { waitUntil: "domcontentloaded" });

  await expect(page.getByTestId("btn-toggle-advisor-fold")).toBeVisible();
  await expect(page.getByTestId("topbar-advisor-badge")).toBeVisible();
  await page.getByTestId("btn-toggle-advisor-fold").click();
  await expect(page.getByTestId("advisor-fold-panel")).toBeVisible();
  await expect(page.getByTestId("advisor-news-badge")).toHaveText("5");
  await expect(page.getByTestId("advisor-section-toggle-warnings")).toHaveAttribute("aria-expanded", "true");
  await expect(page.getByTestId("advisor-section-toggle-opportunities")).toHaveAttribute("aria-expanded", "true");
  await assertImagesLoaded(page);

  // Verify collapsible fold interaction works cleanly.
  await page.getByTestId("advisor-section-toggle-opportunities").click();
  await expect(page.getByTestId("advisor-section-toggle-opportunities")).toHaveAttribute("aria-expanded", "false");
  await expect(page.getByTestId("advisor-section-list-opportunities")).toHaveCount(0);
  await page.getByTestId("advisor-section-toggle-opportunities").click();
  await expect(page.getByTestId("advisor-section-toggle-opportunities")).toHaveAttribute("aria-expanded", "true");

  // RC-W5B6-07: Reset advisor scroll body to top before capture and verify Urgent & Warnings header is fully framed!
  await page.evaluate(() => {
    const body = document.querySelector<HTMLElement>('[data-testid="advisor-fold-scroll-body"]');
    if (body !== null) body.scrollTop = 0;
  });
  await waitTwoFrames(page);
  const warningsFramed = await page.evaluate(() => {
    const body = document.querySelector<HTMLElement>('[data-testid="advisor-fold-scroll-body"]');
    const hdr = document.querySelector<HTMLElement>('[data-testid="advisor-section-toggle-warnings"]');
    if (body === null || hdr === null) return false;
    const b = body.getBoundingClientRect();
    const h = hdr.getBoundingClientRect();
    return h.top >= b.top - 1 && h.bottom <= b.bottom + 1;
  });
  expect(warningsFramed, "Urgent & Warnings header must be fully visible inside advisor-fold-scroll-body").toBe(true);

  // RC-W5B6-04: Verify non-overlap against 2-line MapHoverTooltipCard & turn-controls at BOTH 720p & 1080p!
  const assertGeometryClearance = async (expectDevStrip: boolean, label: string): Promise<void> => {
    const rects = await page.evaluate(() => {
      const pick = (id: string) => {
        const el = document.querySelector<HTMLElement>(`[data-testid="${id}"]`);
        if (el === null) return null;
        const r = el.getBoundingClientRect();
        return { top: r.top, bottom: r.bottom, left: r.left, right: r.right, height: r.height };
      };
      return {
        advisor: pick("advisor-fold-panel"),
        hover: pick("map-hover-label"),
        turn: pick("turn-controls"),
        devStrip: pick("dev-telemetry-strip"),
      };
    });
    expect(rects.advisor, `${label}: advisor present`).not.toBeNull();
    expect(rects.hover, `${label}: 2-line map hover present`).not.toBeNull();
    expect(rects.turn, `${label}: turn-controls present`).not.toBeNull();
    expect(rects.advisor!.bottom, `${label}: advisor clears 2-line MapHoverTooltipCard`).toBeLessThanOrEqual(rects.hover!.top - 4);
    expect(rects.advisor!.bottom, `${label}: advisor clears turn-controls`).toBeLessThanOrEqual(rects.turn!.top - 4);
    if (expectDevStrip) {
      expect(rects.devStrip, `${label}: dev strip present`).not.toBeNull();
      expect(rects.advisor!.top, `${label}: advisor clears dev strip`).toBeGreaterThanOrEqual(rects.devStrip!.bottom + 2);
    }
  };

  for (const size of SIZES) {
    await page.setViewportSize(size);
    await waitTwoFrames(page);
    await assertNoClipping(page.getByTestId("top-hud-bar"), `topbar-${size.height}p`);
    await assertNoClipping(page.getByTestId("advisor-fold-panel"), `advisor-${size.height}p`);
    await assertGeometryClearance(false, `normal-${size.height}p`);
    await page.screenshot({ path: path.join(EVIDENCE_DIR, `t109_advisor_news_badge_${size.height}p.png`) });
  }

  // RC-W5B6-04 in devMode: verify advisor clears .ttd-dev-strip AND 2-line MapHoverTooltipCard at BOTH 720p & 1080p!
  await page.evaluate(() => window.__setDevMode?.(true));
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await waitTwoFrames(page);
    await assertGeometryClearance(true, `devMode-${size.height}p`);
  }
  await page.evaluate(() => window.__setDevMode?.(false));
  await page.setViewportSize(SIZES[0]);
  await waitTwoFrames(page);

  // RC-W5B6-06: Alert mute reactivity without mutating player or summary!
  const initialTotal = Number(await page.getByTestId("advisor-total-count").innerText());
  const initialTopbar = Number(await page.getByTestId("topbar-advisor-badge").innerText());
  expect(initialTotal).toBeGreaterThan(2);
  expect(initialTopbar).toBe(initialTotal + 5);

  await page.evaluate(() => {
    window.localStorage.setItem("ttd2_muted_alert_kinds_v1", JSON.stringify(["lifespan", "health"]));
    window.dispatchEvent(new CustomEvent("ttd:alert-mutes-changed"));
  });
  await expect(page.getByTestId("advisor-total-count")).toHaveText(String(initialTotal - 2));
  await expect(page.getByTestId("topbar-advisor-badge")).toHaveText(String(initialTopbar - 2));

  // Clear alert mutes -> counts restore immediately.
  await page.evaluate(() => {
    window.localStorage.removeItem("ttd2_muted_alert_kinds_v1");
    window.dispatchEvent(new CustomEvent("ttd:alert-mutes-changed"));
  });
  await expect(page.getByTestId("advisor-total-count")).toHaveText(String(initialTotal));
  await expect(page.getByTestId("topbar-advisor-badge")).toHaveText(String(initialTopbar));

  // RC-W5B6-03 #1: When onOpenWindow("news") is blocked (isFullScreenLocked), clicking btn-advisor-open-news must NOT wipe badge!
  await page.getByTestId("btn-advisor-open-news").click();
  await expect(page.getByTestId("advisor-fold-panel")).toHaveCount(0);
  await page.getByTestId("btn-toggle-advisor-fold").click();
  await expect(page.getByTestId("advisor-news-badge")).toHaveText("5");
  await expect(page.getByTestId("topbar-advisor-badge")).toHaveText(String(initialTopbar));

  // RC-W5B6-03 #2: Mounting real NewsPanel (via N / rail / unblocked open) clears badge by 5 automatically!
  await page.evaluate(() => window.__openNewsPanel?.());
  await expect(page.getByTestId("window-news")).toBeVisible();
  await expect(page.getByTestId("topbar-advisor-badge")).toHaveText(String(initialTotal));
  await expect(page.getByTestId("advisor-news-caught-up")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("advisor-fold-panel")).toHaveCount(0);
});

test("T-121 <PlaceholderArt> & Readable <TraitPill> WCAG AA >= 4.5:1, dynamic icon update & 72x88 non-truncation", async ({ page }) => {
  const html = buildHarnessHtml(
    `
    const { L10nStore, PSEUDO_LOCALE, parsePo } = await import("/src/l10n/index.ts");
    const { ArtImageWithFallback, PlaceholderArt, TraitPill, TraitPillList } = await import("/src/ui/components/index.ts");
    const { WindowTooltipPortal } = await import("/src/ui/components/WindowTooltipPortal.tsx");
    const { TurnControls } = await import("/src/ui/turn/TurnControls.tsx");

    const traits = [
      { id: "enlightened", name: "Enlightened II", category: "virtue", tier: 2, summary: "+15% Comprehension speed." },
      { id: "cracked_dantian", name: "cracked_dantian", category: "affliction", tier: 1, summary: "Reduces Qi cap by 15%." },
      { id: "sword_heart", name: "Sword Heart", category: "dao", tier: 3, summary: "+20% Sword art affinity." },
      { id: "wanderer", name: "wanderer", category: "personality", summary: "Accustomed to long roads." },
    ];

    const pseudoStore = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"] });
    pseudoStore.registerCatalog("en", parsePo('msgid "ui.hud.end_turn_focus"\\nmsgstr "End turn: {focus}"\\n'));
    pseudoStore.setLocale(PSEUDO_LOCALE);

    function App() {
      const [dynTrait, setDynTrait] = useState({ id: "sword_heart", name: "Sword Heart", category: "dao" });
      window.__setDynamicTrait = (id, name) => setDynTrait({ id, name, category: "dao" });
      const noop = () => {};
      return React.createElement(React.Fragment, null,
        React.createElement(WindowTooltipPortal),
        React.createElement("main", { className: "ttd-shell", style: { padding: 28, display: "flex", flexDirection: "column", gap: 16, alignItems: "center", justifyContent: "center" } },
          React.createElement("div", {
            "data-testid": "t121-specimen-grid",
            style: { width: "min(1040px, calc(100vw - 56px))", display: "grid", gridTemplateColumns: "1fr 1fr", gap: 16 },
          },
            React.createElement("section", { className: "ttd-panel", "data-testid": "t121-lacquer-surface", style: { padding: 14, display: "flex", flexDirection: "column", gap: 12 } },
              React.createElement("strong", { style: { color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-large)" } }, "Dark Rosewood Lacquer — Placeholders & Trait Pills"),
              React.createElement("div", { style: { display: "flex", gap: 10, alignItems: "center", flexWrap: "wrap" } },
                React.createElement(PlaceholderArt, { width: 72, height: 88, kind: "portrait", label: "PORTRAIT", title: "Missing Cast Portrait", testId: "ph-lacquer-portrait" }),
                React.createElement(PlaceholderArt, { width: 96, height: 64, kind: "painting", variant: "crest", label: "SEAL", title: "Crest Placeholder", testId: "ph-lacquer-crest" }),
                React.createElement(ArtImageWithFallback, { src: null, alt: "Missing Relic", width: 56, height: 56, kind: "icon", fallbackLabel: "RELIC", testId: "ph-lacquer-fallback" }),
              ),
              React.createElement(TraitPillList, { traits, lang: "en", surface: "lacquer", testId: "traits-lacquer" }),
              React.createElement("div", { style: { display: "flex", gap: 8, alignItems: "center" } },
                React.createElement(TraitPill, { key: "same-react-key", trait: dynTrait, lang: "en", surface: "lacquer", testId: "trait-pill-dynamic" }),
              ),
            ),
            React.createElement("section", { className: "ttd-parchment-window", "data-testid": "t121-parchment-surface", style: { padding: 14, borderRadius: 4, border: "2px solid var(--ttd-brass-bright)", display: "flex", flexDirection: "column", gap: 12 } },
              React.createElement("strong", { style: { color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-large)" } }, "Warm Parchment Ledger — Placeholders & Trait Pills"),
              React.createElement("div", { style: { display: "flex", gap: 10, alignItems: "center", flexWrap: "wrap" } },
                React.createElement(PlaceholderArt, { width: 72, height: 88, kind: "portrait", label: "?", title: "Normalized Missing Portrait", testId: "ph-parchment-portrait" }),
                React.createElement(PlaceholderArt, { width: 128, height: 64, kind: "banner", label: "BANNER", title: "Missing Event Banner", testId: "ph-parchment-banner" }),
              ),
              React.createElement(TraitPillList, { traits, lang: "en", surface: "parchment", testId: "traits-parchment" }),
            ),
          ),
          React.createElement(TurnControls, { focus: "cultivate", season: 1, reminderCount: 0, busy: false, hoverLabel: "", locale: PSEUDO_LOCALE, l10n: pseudoStore, onChangeFocus: noop, onNextSeason: noop }),
        ),
      );
    }
    createRoot(document.getElementById("root")).render(React.createElement(App));
    `,
    "T-121 PlaceholderArt & Readable Trait Pills Proof",
  );

  await page.route("**/__t121_traits.html", (route) =>
    route.fulfill({ status: 200, contentType: "text/html; charset=utf-8", body: html }),
  );
  await page.setViewportSize(SIZES[0]);
  await page.goto("/__t121_traits.html", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("t121-specimen-grid")).toBeVisible();
  await assertImagesLoaded(page);

  // RC-W5B6-07: Verify 72x88 PlaceholderArt renders unbroken PLACEHOLDER with scrollWidth <= clientWidth!
  await expect(page.getByTestId("ph-parchment-portrait")).toContainText("PLACEHOLDER");
  const badgeFit = await page.getByTestId("ph-parchment-portrait").locator("span").evaluate((el) => ({
    scrollWidth: el.scrollWidth,
    clientWidth: el.clientWidth,
    text: el.textContent ?? "",
  }));
  expect(badgeFit.text).toBe("PLACEHOLDER");
  expect(badgeFit.scrollWidth, "72x88 PLACEHOLDER badge must not truncate with ellipsis").toBeLessThanOrEqual(badgeFit.clientWidth);

  // Zero raw snake_case and zero duplicate "Enlightened II II" tier labels.
  await expect(page.getByTestId("traits-parchment")).toContainText("Cracked Dantian");
  await expect(page.getByTestId("traits-parchment")).toContainText("Wanderer");
  await expect(page.getByTestId("traits-parchment")).not.toContainText("cracked_dantian");
  await expect(page.getByTestId("traits-parchment")).not.toContainText("Enlightened II II");

  // RC-W5B6-06: Same-key <TraitPill> updates <img src> live when trait.id prop changes!
  const dynImg = page.getByTestId("trait-pill-dynamic").locator("img");
  await expect(dynImg).toHaveAttribute("src", /\/sword_heart\.png$/);
  await page.evaluate(() => window.__setDynamicTrait?.("cracked_dantian", "Cracked Dantian"));
  await expect(dynImg).toHaveAttribute("src", /\/cracked_dantian\.png$/);
  await assertImagesLoaded(page);

  // Verify HANDOFF-HUD-01: TurnControls en_PSEUDO wraps strictly once.
  const endTurnText = await page.getByTestId("btn-next-season").innerText();
  expect((endTurnText.match(/««/g) ?? []).length).toBe(1);
  expect((endTurnText.match(/»»/g) ?? []).length).toBe(1);

  // Compute real WCAG AA contrast ratio (>= 4.5:1) for every TraitPill on BOTH surfaces in normal AND colorblind modes.
  const verifyTraitContrast = async (modeLabel: string): Promise<void> => {
    const ratios = await page.evaluate(() => {
      const parseRgb = (css: string): [number, number, number] => {
        const m = /rgba?\((\d+),\s*(\d+),\s*(\d+)/.exec(css);
        return m ? [Number(m[1]), Number(m[2]), Number(m[3])] : [0, 0, 0];
      };
      const lum = ([r, g, b]: [number, number, number]): number => {
        const lin = [r, g, b].map((c) => {
          const s = c / 255;
          return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
        });
        return 0.2126 * lin[0]! + 0.7152 * lin[1]! + 0.0722 * lin[2]!;
      };
      const contrast = (a: [number, number, number], b: [number, number, number]): number => {
        const l1 = lum(a);
        const l2 = lum(b);
        return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
      };
      return Array.from(document.querySelectorAll<HTMLElement>('[data-testid^="trait-pill-"]'))
        .filter((el) => !el.dataset.testid?.includes("-list") && !el.dataset.testid?.includes("-tier-") && !el.dataset.testid?.includes("-cb-"))
        .map((el) => {
          const cs = getComputedStyle(el);
          return {
            id: el.dataset.testid ?? "",
            surface: el.dataset.traitSurface ?? "",
            ratio: Number(contrast(parseRgb(cs.color), parseRgb(cs.backgroundColor)).toFixed(2)),
          };
        });
    });
    expect(ratios.length).toBeGreaterThanOrEqual(8);
    for (const r of ratios) {
      expect(r.ratio, `${modeLabel} ${r.id} (${r.surface}) WCAG AA >= 4.5:1`).toBeGreaterThanOrEqual(4.5);
    }
  };

  await verifyTraitContrast("normal");
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await waitTwoFrames(page);
    await assertNoClipping(page.getByTestId("t121-specimen-grid"), `t121-${size.height}p`);
    await page.screenshot({ path: path.join(EVIDENCE_DIR, `t121_placeholder_traits_${size.height}p.png`) });
  }

  // Flip Okabe-Ito colorblind mode and verify WCAG AA >= 4.5:1 holds across all pills too!
  await page.evaluate(() => {
    document.documentElement.dataset.colorblind = "true";
  });
  await waitTwoFrames(page);
  await verifyTraitContrast("colorblind");
});
