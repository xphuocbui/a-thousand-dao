/** Browser harness mounting the real shell hosts, Escape router, and window sub-modals without WASM. */
import { StrictMode, useReducer, useRef, useState } from "react";
import { createRoot } from "react-dom/client";
import "../../src/theme/rosewood.css";
import { ShellWindowHosts } from "../../src/ui/shell/ShellWindowHosts.js";
import { createWindowHostState, windowHostReducer } from "../../src/ui/shell/window_host.js";
import { createFullScreenHostState, fullScreenHostReducer } from "../../src/ui/shell/full_screen_host.js";
import { TooltipChain } from "../../src/ui/tooltip/tooltip_chain.js";
import { configureWindowTooltipChain, hoverWindowTooltip, openWindowTooltipImmediate } from "../../src/ui/components/WindowTooltipPortal.js";
import { useShellHotkeys } from "../../src/ui/hud/use_shell_hotkeys.js";
import { CompanionAdvanceModal, NatalDecisionModal } from "../../src/ui/windows/beasts/BeastsModals.js";
import { RefiningOutcomeModal } from "../../src/ui/windows/refining/RefiningOutcomeModal.js";
import { TalismanConfirmSealModal } from "../../src/ui/windows/talismans/TalismanConfirmSealModal.js";
import { KeepWatchingModal } from "../../src/ui/windows/succession/KeepWatchingModal.js";
import { SectLeaveConfirmDialog } from "../../src/ui/windows/sect/SectActionDialogs.js";

const log: string[] = [];
Object.assign(window, { __log: log });
const noop = (): void => {};
const tip = (wiki_slug: string | null) =>
  ({ key: "tip", title: "Tip", subtitle: "", body_markup: "Body", breakdown: null, wiki_slug }) as never;
const hoverTip = (wiki: string | null): void => hoverWindowTooltip("tip", 300, 300, tip(wiki));
const openTip = (wiki: string | null): void => openWindowTooltipImmediate("tip", 300, 300, tip(wiki), document.activeElement);
const count = (n: number): number[] => Array.from({ length: n }, (_, i) => i);

const MODALS: Record<string, (close: () => void) => React.ReactNode> = {
  natal: (close) => (
    <NatalDecisionModal
      spec={{ kind: "natal_unbind_release", beastId: "b1", beastName: "Huyền Quy" }} lang="en" busy={false}
      onCancel={close} onBind={noop} onPeacefulUnbind={noop} onSeverRelease={noop}
    />
  ),
  advance: (close) => (
    <CompanionAdvanceModal
      kind="beast" targetName="Huyền Quy" selectedCounts={{}} lang="en" busy={false} onAdjust={noop} onClose={close} onConfirm={noop}
      materials={count(20).map((i) => ({ id: `m${i}`, name: `Material ${i}`, qty: 3, rarity: 2, value_lt: 40 })) as never}
    />
  ),
  refining: (close) => (
    <RefiningOutcomeModal
      lang="en" onClose={close} onForgeAgain={noop} onReturn={noop}
      payload={{
        outcome: "crit", itemName: "Phi Kiếm", tierLabel: "T2", rolledStats: count(200).map((i) => `+${i} Attack`), oddsPct: 72,
        fuelBurnedLt: 40, commissionFeeLt: 5, xpGained: 80, leveledUp: true, oldLevel: 1, newLevel: 2, message: "Masterwork",
      }}
    />
  ),
  talisman: (close) => (
    <TalismanConfirmSealModal
      lang="en" busy={false} onCancel={close} onConfirm={noop}
      preview={{
        tier: 3, seasons: 8, artName: "Hỏa Cầu Thuật", elementName: "Fire", ageBefore: 40, ageAfter: 42, lifespanAfter: 60,
        stonesBefore: 900, stonesAfter: 500, inkLt: 400, materialStacks: 3, vStruct: 800, vReq: 700, successPct: 60, cPb: 3,
        mPb: 4, xpSuccess: 90, xpFail: 30, exhaustionPenaltyPct: -30, exhaustionSuccessSeasons: 2, exhaustionFailSeasons: 4,
        stopTriggers: count(7).map((i) => `Automatic stop trigger number ${i + 1}`),
      }}
    />
  ),
  keep: (close) => (
    <KeepWatchingModal
      busy={false} lang="en" onCancel={close} onConfirmDetach={noop}
      data={{ heirs: count(12).map((i) => ({ person_id: `p${i}`, name: `Heir ${i}`, realm_index: 1, relation: "child" })) } as never}
    />
  ),
  sect: (close) => (
    <SectLeaveConfirmDialog sectName="Thiên Xu Tông" currentStanding={20} busy lang="en" onCancel={close} onConfirm={noop} />
  ),
};

function Harness() {
  const [windowState, dispatchWindow] = useReducer(windowHostReducer, undefined, () => createWindowHostState());
  const [fullScreenState, dispatchFullScreen] = useReducer(fullScreenHostReducer, undefined, () => createFullScreenHostState());
  const [overlays, setOverlays] = useState<readonly { id: string; subject: string; payload: unknown }[]>([]);
  const [modals, setModals] = useState<readonly string[]>([]);
  const chain = useRef(new TooltipChain<never>());
  const openOverlay = (id: string, subject = "", payload: unknown = null): void => {
    log.push(`open:${id}`);
    if (id !== "game_menu") setOverlays((prev) => [...prev, { id, subject, payload }]);
  };
  const closeOverlay = (id?: string): void => setOverlays((prev) => prev.filter((o) => o.id !== id));
  const openModal = (id: string): void => setModals((prev) => [...prev, id]);
  const closeModal = (id: string): void => { log.push(`close:${id}`); setModals((prev) => prev.filter((m) => m !== id)); };
  Object.assign(window, { __h: { openModal, openOverlay, dispatchWindow, dispatchFullScreen, hoverTip, openTip, configureTips: configureWindowTooltipChain } });
  useShellHotkeys({
    tooltipChainRef: chain as never, wikiNavGenRef: useRef(0), activeOverlays: overlays, settingsOpen: false, lensMenuOpen: false,
    observerRunning: false, selectedProvId: 0, windowState, fullScreenState, dispatchWindow, dispatchFullScreen,
    closeOverlay, openOverlay, setSettingsOpen: () => log.push("settings"), setLensMenuOpen: noop, setObserverRunning: noop,
    loadTooltip: () => Promise.resolve(null), bumpTooltip: noop, onEndTurn: () => log.push("end_turn"), onQuickLoad: () => log.push("quickload"),
  });
  return (
    <ShellWindowHosts
      sessionContext={{
        client: null, revision: 0, bumpRevision: noop, observerModeActive: false, setObserverModeActive: noop,
        postCommand: () => Promise.reject(new Error("harness")), openOverlay, closeOverlay, activeOverlays: overlays,
      }}
      windowState={windowState} dispatchWindow={dispatchWindow} fullScreenState={fullScreenState} dispatchFullScreen={dispatchFullScreen}
    >
      {/* Reproduces a drawer / full-screen host: its own stacking context, clipped and transformed. */}
      <div data-testid="trapped-host" style={{ position: "absolute", top: 100, right: 260, width: 300, height: 160, zIndex: 45, overflow: "hidden", transform: "translateZ(0)" }}>
        {Object.keys(MODALS).map((id) => (
          <button key={id} type="button" data-testid={`open-${id}`} onClick={() => openModal(id)}>{id}</button>
        ))}
        <button type="button" data-testid="open-focus" onClick={() => openOverlay("focus_comparison")}>focus</button>
        <button type="button" data-testid="open-full" onClick={() => dispatchFullScreen({ type: "open", kind: "refining" })}>full</button>
        {modals.map((id) => <div key={id}>{MODALS[id]?.(() => closeModal(id))}</div>)}
      </div>
    </ShellWindowHosts>
  );
}

/** Mounts the harness; explicit so Vite re-importing this module for Fast Refresh never mounts it twice. */
export function mountHarness(): void {
  createRoot(document.getElementById("root")!).render(<StrictMode><Harness /></StrictMode>);
}
