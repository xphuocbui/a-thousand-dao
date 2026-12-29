/** Browser harness mounting the real campaign HUD around the real shell hosts, without WASM (`T-107`). */
import { StrictMode, useReducer, useRef, useState } from "react";
import { createRoot } from "react-dom/client";
import type { CharacterView, WorldSummaryView } from "@ttd/bridge-types";
import "../../src/theme/rosewood.css";
import "../../src/theme/rosewood_kit.css";
import "../../src/ui/hud/hud_chrome.css";
import { AlertRow, type HudAlertItem } from "../../src/ui/hud/AlertRow.js";
import { MapBottomBar, type MapBottomBarProps } from "../../src/ui/hud/MapBottomBar.js";
import { OnboardingHintBanner } from "../../src/ui/hud/OnboardingHintBanner.js";
import { PlayerPortraitDock } from "../../src/ui/hud/PlayerPortraitDock.js";
import { RightRailStack } from "../../src/ui/hud/RightRailStack.js";
import { ToastStack, type ToastItem } from "../../src/ui/hud/ToastStack.js";
import { TopHudBar } from "../../src/ui/hud/TopHudBar.js";
import { buildDefaultOnboardingHint, computeBottomLaneBounds, computeHintBottomPx } from "../../src/ui/hud/hud_layout_math.js";
import { useShellHotkeys } from "../../src/ui/hud/use_shell_hotkeys.js";
import { ShellWindowHosts } from "../../src/ui/shell/ShellWindowHosts.js";
import { createFullScreenHostState, fullScreenHostReducer } from "../../src/ui/shell/full_screen_host.js";
import { createWindowHostState, windowHostReducer } from "../../src/ui/shell/window_host.js";
import { TooltipChain } from "../../src/ui/tooltip/tooltip_chain.js";
import { TurnControls } from "../../src/ui/turn/TurnControls.js";

const log: string[] = [];
const noop = (): void => {};

interface HudState {
  readonly locale: "en" | "vi" | "zh_CN";
  readonly summary: Partial<WorldSummaryView>;
  readonly player: Partial<CharacterView>;
  readonly playerSettled: boolean;
  readonly alerts: readonly HudAlertItem[];
  readonly toasts: readonly ToastItem[];
  readonly hint: boolean;
  readonly settingsOpen: boolean;
  readonly bar: Partial<MapBottomBarProps>;
  readonly pins: number;
  readonly leftWindowWidthPx: number;
}

const INITIAL: HudState = {
  locale: "en",
  summary: { year: 1202, season: 0, living_count: 5112, province_count: 1296, sect_count: 50, money_ledger_gap: 0, player_id: "p1" },
  player: {
    person_id: "p1", name: "Hàn Lập", alive: true, age: 20, lifespan_max: 122, realm_index: 0, realm_name: "Qi Refining", stage: 0, level: 3,
    tu_vi: 90, dan_doc: 35, tam_ma: 60, hp_ratio: 0.8, balance_lt: 30, combat_rating: 22, sect_id: null, sect_name: null,
    stats: [{ key: "tu_vi_req", label: "", total: 100 }, { key: "tu_vi_rate_season", label: "", total: 13.5 }] as never,
  },
  playerSettled: true, alerts: [], toasts: [], hint: false, settingsOpen: false, bar: {}, pins: 0, leftWindowWidthPx: 0,
};

function Harness() {
  const [hud, setHud] = useState<HudState>(INITIAL);
  const [barHeight, setBarHeight] = useState(0);
  const [windowState, dispatchWindow] = useReducer(windowHostReducer, undefined, () => createWindowHostState());
  const [fullScreenState, dispatchFullScreen] = useReducer(fullScreenHostReducer, undefined, () => createFullScreenHostState());
  const chain = useRef(new TooltipChain<never>());
  const patch = (next: Partial<HudState>): void => setHud((prev) => ({ ...prev, ...next, player: { ...prev.player, ...next.player }, summary: { ...prev.summary, ...next.summary } }));
  Object.assign(window, { __log: log, __hud: { patch, dispatchWindow, dispatchFullScreen } });
  useShellHotkeys({
    tooltipChainRef: chain as never, wikiNavGenRef: useRef(0), activeOverlays: [], settingsOpen: hud.settingsOpen, lensMenuOpen: false,
    observerRunning: false, selectedProvId: 0, windowState, fullScreenState, dispatchWindow, dispatchFullScreen,
    closeOverlay: noop, openOverlay: noop, setSettingsOpen: noop, setLensMenuOpen: noop, setObserverRunning: noop,
    loadTooltip: () => Promise.resolve(null), bumpTooltip: noop, onEndTurn: noop, onQuickLoad: noop,
  });
  const vw = window.innerWidth;
  const compact = vw < 1500;
  const summary = hud.summary as WorldSummaryView;
  const player = hud.player as CharacterView;
  const lane = computeBottomLaneBounds(vw);
  const hintBottom = computeHintBottomPx(barHeight, compact);
  const pinned = Array.from({ length: hud.pins }, (_, i) => `v${i + 1}`);
  return (
    <ShellWindowHosts
      sessionContext={{
        client: null, revision: 0, bumpRevision: noop, observerModeActive: false, setObserverModeActive: noop,
        postCommand: () => Promise.reject(new Error("harness")), openOverlay: noop, closeOverlay: noop, activeOverlays: [],
      }}
      windowState={windowState} dispatchWindow={dispatchWindow} fullScreenState={fullScreenState} dispatchFullScreen={dispatchFullScreen}
      settingsOpen={hud.settingsOpen}
      chrome={
        <TopHudBar
          transport={"wasm-worker" as never} summary={summary} player={player} playerSettled={hud.playerSettled} realmSpecs={[]} activeLens="sect_realms"
          locale={hud.locale} statusMessage="" busy={false} canImport devMode={false} compact={compact} outlinerOpen ledgerOpen={false}
          musicWidget={<div data-testid="music-stub" style={{ width: 115, height: 28, flexShrink: 0 }} />}
          onToggleOutliner={noop} onToggleLedger={noop} onCycleLens={noop} onImportY200={noop} onOpenSettings={() => log.push("settings")}
          onOpenGameMenu={() => log.push("menu")} onOpenWindow={(kind) => log.push(`window:${kind}`)}
        />
      }
    >
      <main className="ttd-shell">
        <button type="button" data-testid="open-abode" style={{ position: "absolute", top: 200, left: 300 }} onClick={() => dispatchFullScreen({ type: "open", kind: "abode" })}>abode</button>
        {hud.alerts.length > 0 && (
          <div style={{ position: "absolute", top: 78, left: 12, right: 131, display: "flex", justifyContent: "center", zIndex: 34 }}>
            <AlertRow alerts={hud.alerts} compact={compact} locale={hud.locale} onActivate={(a) => log.push(`alert:${a.id}`)} />
          </div>
        )}
        <RightRailStack
          open worldLoaded observerMode={false} locale={hud.locale} newPlayerHints firstStepsDismissed={false} firstStepsDone={[]} elapsedSeasons={0}
          items={pinned.map((id, i) => ({ pin_id: id, kind: "province", title: `Province ${i + 1}`, subtitle: null, tile: [1, 1] })) as never}
          pinnedIds={pinned} selectedProvinceId={0} selectedProvinceName="" busy={false} onActivateFirstStep={noop} onDismissFirstSteps={noop}
          onAddPin={noop} onRemovePin={noop} onJumpTile={noop} onHoverPin={noop} onLeavePin={noop} onCloseOutliner={noop}
        />
        <PlayerPortraitDock player={player} locale={hud.locale} onOpenCharacter={noop} />
        <MapBottomBar
          activeLens="sect_realms" travelerScope="off" showBorders showNames={false} lensMenuOpen={false} disabled={false} locale={hud.locale}
          viewportWidth={vw} onHeightChange={setBarHeight} onSelectLens={noop} onToggleLensMenu={noop} onCycleTravelers={noop} onToggleBorders={noop}
          onToggleNames={noop} onRegionView={noop} onZoomIn={noop} onZoomOut={noop} onResetView={noop} {...hud.bar}
        />
        <TurnControls focus="cultivate" season={0} reminderCount={4} busy={false} hoverLabel="" locale={hud.locale} onChangeFocus={noop} onOpenFocusComparison={noop} onNextSeason={noop} onClickReminder={noop} />
        <ToastStack
          toasts={hud.toasts} compact={compact} locale={hud.locale} leftWindowWidthPx={hud.leftWindowWidthPx} barClearancePx={hintBottom}
          onDismiss={(id) => { log.push(`dismiss:${id}`); setHud((prev) => ({ ...prev, toasts: prev.toasts.filter((t) => t.id !== id) })); }}
        />
        {hud.hint && fullScreenState.active === null && (
          <div style={{ position: "absolute", bottom: hintBottom, left: lane.laneCenterPx, transform: "translateX(-50%)", maxWidth: lane.maxWidthPx, zIndex: 22 }}>
            <OnboardingHintBanner hint={buildDefaultOnboardingHint(hud.locale)} compact={compact} locale={hud.locale} onOpenWiki={noop} onDismiss={noop} />
          </div>
        )}
      </main>
    </ShellWindowHosts>
  );
}

/** Mounts the harness; explicit so Vite re-importing this module for Fast Refresh never mounts it twice. */
export function mountHudHarness(): void {
  createRoot(document.getElementById("root")!).render(<StrictMode><Harness /></StrictMode>);
}
