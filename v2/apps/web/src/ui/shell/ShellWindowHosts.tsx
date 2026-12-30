/**
 * Shell route host mounting auto-discovered `windowRegistry` panels inside the
 * `WindowHost` drawer (`.ttd-kit-frame-window`), full screens inside `FullScreenHost`,
 * right-edge rail, portal slots (`WindowHostFooterContext`), and a React context
 * exposing the single persistent `WebGLHost` singleton.
 */

import {
  createContext,
  useContext,
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  useSyncExternalStore,
  type CSSProperties,
  type Dispatch,
  type MutableRefObject,
  type ReactNode,
} from "react";
import {
  getSharedWebGLHost,
  subscribeSharedWebGLHost,
} from "../../render/webgl_context.js";
import type { WebGLHost } from "../../render/webgl_host.js";
import { playUiCue } from "../../audio/index.js";
import { WindowTooltipPortal } from "../components/WindowTooltipPortal.js";
import { getWindowL10n, useWindowLocale } from "../components/window_runtime.js";
import { uiText } from "../components/panel_styles.js";
import { useInertFocusRestore } from "../overlays/modal_focus.js";
import { useEventModalMinimized } from "../overlays/event_modal_minimize_store.js";
import {
  SimSessionContext,
  type SimSessionContextValue,
} from "../hud/use_world_session.js";
import {
  isFullScreenBackVisible,
  isFullScreenF1Locked,
  isFullScreenLocked,
  isHostedFullScreenKind,
  type FullScreenHostAction,
  type FullScreenHostState,
} from "./full_screen_host.js";
import { NON_BLOCKING_OVERLAY_IDS, overlayRegistry } from "./overlay_registry.js";
import {
  CUSTOM_FRAME_KINDS,
  DRAWER_STYLE,
  FLEX_BODY_STYLE,
  FLEX_FILL_KINDS,
  FULLSCREEN_STYLE,
  NO_FULLSCREEN_HEADER_KINDS,
  SCROLL_BODY_STYLE,
  SHELL_WINDOW_HOTKEYS,
  resolveFullScreenTitle,
  useLoadedRouteComponent,
} from "./shell_host_helpers.js";
import { windowRegistry } from "./window_registry.js";
import { canPushWikiNow, emitShellNavDismiss, useShellWindowEffects } from "./shell_nav_effects.js";
import { computePanelDrawerWidthPx } from "./ui_windows_config.js";
import {
  ActiveFullScreenKindProvider,
  FullScreenLeaveConfirmBar,
  FullScreenTopBar,
  WindowDrawerHeaderBar,
  WindowHostFooterSlotProvider,
  useProvinceWorksWing,
  useWindowDynamicTitleForKind,
} from "./WindowHostFooterContext.js";
import {
  SHELL_RAIL_ITEMS,
  WindowIconRail,
  resolveWindowIconUrl,
} from "./WindowIconRail.js";
import {
  canWindowGoBack,
  canWindowGoForward,
  currentWindowEntry,
  type WindowHostAction,
  type WindowHostState,
} from "./window_host.js";

export { SHELL_WINDOW_HOTKEYS, resolveFullScreenTitle };

/** Canonical launcher order mirrored from `WindowIconRail` for legacy imports. */
export const SHELL_LAUNCHER_ITEMS = SHELL_RAIL_ITEMS;

const WebGLHostContext = createContext<WebGLHost | null>(null);

/** Reads the single persistent `WebGLHost` instance shared across Map, Fight, and Dao Do scenes. */
export function useWebGLHost(): WebGLHost | null {
  return useContext(WebGLHostContext);
}

/** Provider exposing the persistent `WebGLHost` singleton without extra WebGL contexts. */
export function WebGLHostProvider({ children }: { readonly children: ReactNode }) {
  const host = useSyncExternalStore(
    subscribeSharedWebGLHost,
    getSharedWebGLHost,
    () => null,
  );
  return <WebGLHostContext.Provider value={host}>{children}</WebGLHostContext.Provider>;
}

export interface ShellWindowHostsProps {
  readonly sessionContext: SimSessionContextValue;
  readonly windowState: WindowHostState;
  readonly dispatchWindow: Dispatch<WindowHostAction>;
  readonly fullScreenState: FullScreenHostState;
  readonly dispatchFullScreen: Dispatch<FullScreenHostAction>;
  readonly devStripOpen?: boolean;
  readonly observerMode?: boolean;
  readonly outlinerOpen?: boolean;
  readonly settingsOpen?: boolean;
  readonly lensMenuOpen?: boolean;
  readonly letterHotkeys?: boolean;
  readonly selectedProvId?: number;
  readonly busy?: boolean;
  readonly newsUnreadCount?: number;
  readonly wikiNavGenRef?: MutableRefObject<number>;
  readonly onToggleOutliner?: () => void;
  /** Persistent HUD chrome (`TopHudBar`) kept outside the `inert` map layer so it stays live over full screens (`T-107`). */
  readonly chrome?: ReactNode;
  readonly children: ReactNode;
}

/**
 * Mounts the shared `WebGLHostProvider`, right-edge rail, `WindowHost` side drawer,
 * and `FullScreenHost` overlay with `F1` Wiki suspend/resume support.
 */
export function ShellWindowHosts({
  sessionContext,
  windowState,
  dispatchWindow,
  fullScreenState,
  dispatchFullScreen,
  devStripOpen = false,
  observerMode = false,
  outlinerOpen = false,
  settingsOpen = false,
  lensMenuOpen = false,
  letterHotkeys = true,
  selectedProvId = 0,
  busy = false,
  newsUnreadCount = 0,
  wikiNavGenRef: externalWikiNavGenRef,
  onToggleOutliner,
  chrome,
  children,
}: ShellWindowHostsProps) {
  const drawerScrollRef = useRef<HTMLDivElement | null>(null);
  const bgContentRef = useRef<HTMLDivElement | null>(null);
  const chromeRef = useRef<HTMLDivElement | null>(null);
  const drawerHostRef = useRef<HTMLElement | null>(null);
  const fullScreenHostRef = useRef<HTMLElement | null>(null);
  const [drawerFooterEl, setDrawerFooterEl] = useState<HTMLDivElement | null>(null);
  const [drawerExteriorEl, setDrawerExteriorEl] = useState<HTMLDivElement | null>(null);
  const fallbackWikiNavGenRef = useRef(0);
  const wikiNavGenRef = externalWikiNavGenRef ?? fallbackWikiNavGenRef;
  const fullScreenRef = useRef(fullScreenState);
  fullScreenRef.current = fullScreenState;
  const wikiGuardRef = useRef({ settingsOpen, lensMenuOpen, overlays: sessionContext.activeOverlays });
  wikiGuardRef.current = { settingsOpen, lensMenuOpen, overlays: sessionContext.activeOverlays };
  const activeLocale = useWindowLocale();
  const l10n = getWindowL10n();
  const worksWing = useProvinceWorksWing();
  const [viewportWidth, setViewportWidth] = useState<number>(() =>
    typeof window !== "undefined" ? window.innerWidth : 1280,
  );
  const activePanel = currentWindowEntry(windowState);
  const staticPanelTitle =
    activePanel !== null ? resolveFullScreenTitle(activePanel.kind, activeLocale, l10n) : "";
  const dynamicPanelTitle = useWindowDynamicTitleForKind(activePanel?.kind ?? null);
  const activePanelTitle = dynamicPanelTitle ?? staticPanelTitle;
  const activeFull = fullScreenState.visible ? fullScreenState.active : null;
  const staticFullTitle =
    activeFull !== null ? resolveFullScreenTitle(activeFull.kind, activeLocale, l10n) : "";
  const dynamicFullTitle = useWindowDynamicTitleForKind(activeFull?.kind ?? null);
  const activeFullTitle = dynamicFullTitle ?? staticFullTitle;

  const eventModalMinimized = useEventModalMinimized();
  const hasBlockingModal =
    settingsOpen ||
    sessionContext.activeOverlays.some((entry) => {
      if (NON_BLOCKING_OVERLAY_IDS.has(entry.id)) return false;
      if (entry.id === "event_modal" && eventModalMinimized) return false;
      const layer = overlayRegistry.get(entry.id)?.zLayer;
      return layer === "modal" || layer === "z7";
    });

  // The fight screen paints over the whole viewport, HUD chrome included.
  const chromeInert = hasBlockingModal || activeFull?.kind === "fight";

  // Layout phase: `inert` must be lifted before passive focus-trap cleanups refocus the opener.
  useLayoutEffect(() => {
    const el = bgContentRef.current;
    if (el !== null) {
      el.inert = activeFull !== null || hasBlockingModal;
    }
    if (chromeRef.current !== null) {
      chromeRef.current.inert = chromeInert;
    }
    if (drawerHostRef.current !== null) {
      drawerHostRef.current.inert = hasBlockingModal;
    }
    if (fullScreenHostRef.current !== null) {
      fullScreenHostRef.current.inert = hasBlockingModal;
    }
  }, [activeFull, activePanel, chromeInert, hasBlockingModal]);
  useInertFocusRestore(bgContentRef, activeFull !== null || hasBlockingModal);
  useInertFocusRestore(chromeRef, chromeInert);

  useShellWindowEffects({
    sessionContext,
    windowState,
    fullScreenState,
    activePanel,
    activeFullKind: activeFull?.kind ?? null,
    activeLocale,
    l10n,
    settingsOpen,
    observerMode,
    lensMenuOpen,
    letterHotkeys,
    selectedProvId,
    drawerScrollRef,
    wikiNavGenRef,
    dispatchWindow,
    dispatchFullScreen,
    onToggleOutliner,
  });

  const panelRoute = useLoadedRouteComponent(activePanel?.kind ?? null);
  const fullRoute = useLoadedRouteComponent(activeFull?.kind ?? null);

  useEffect(() => {
    if (typeof window === "undefined") {
      return undefined;
    }
    const onResize = (): void => setViewportWidth(window.innerWidth);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  // Reapply saved scroll position both on entry change and once lazy route mounts.
  useEffect(() => {
    const el = drawerScrollRef.current;
    if (el !== null && activePanel !== null && !panelRoute.loading) {
      el.scrollTop = activePanel.scrollY;
    }
  }, [activePanel?.kind, activePanel?.subject, activePanel?.scrollY, panelRoute.loading, panelRoute.Component]);

  const handleOpenLauncher = (kind: string, label: string, surface: "panel" | "full_screen"): void => {
    if (isFullScreenLocked(fullScreenState) && kind !== fullScreenState.active?.kind) {
      return;
    }
    if (surface === "full_screen") {
      if (isHostedFullScreenKind(kind)) {
        wikiNavGenRef.current += 1;
        if (fullScreenState.visible && fullScreenState.active?.kind === kind) {
          emitShellNavDismiss();
          dispatchFullScreen({ type: "request_back" });
        } else {
          emitShellNavDismiss();
          dispatchWindow({ type: "close" });
          sessionContext.closeOverlay("places_panel");
          dispatchFullScreen({ type: "open", kind, postDeathSuccession: false });
        }
      } else {
        emitShellNavDismiss();
        sessionContext.closeOverlay("places_panel");
        dispatchWindow({ type: "push", kind, title: label });
      }
      return;
    }
    const placesOpen = sessionContext.activeOverlays.some((entry) => entry.id === "places_panel");
    if (activePanel?.kind === kind && (activePanel.subject ?? "").length === 0) {
      if (placesOpen) {
        sessionContext.closeOverlay("places_panel");
        return;
      }
      handleClosePanel();
      return;
    }
    if (kind === "wiki" && fullScreenState.visible) {
      if (!canPushWikiNow(fullScreenState, settingsOpen, lensMenuOpen, sessionContext.activeOverlays)) {
        return;
      }
      const myGen = ++wikiNavGenRef.current;
      void windowRegistry.loadByKind("wiki").then((loaded) => {
        if (loaded === null || wikiNavGenRef.current !== myGen) return;
        const latestFs = fullScreenRef.current;
        const g = wikiGuardRef.current;
        if (!canPushWikiNow(latestFs, g.settingsOpen, g.lensMenuOpen, g.overlays)) {
          return;
        }
        emitShellNavDismiss();
        if (latestFs.visible) {
          dispatchFullScreen({ type: "suspend_for_wiki", wikiOpened: true });
        }
        sessionContext.closeOverlay("places_panel");
        dispatchWindow({
          type: "push",
          kind,
          subject: "",
          title: label,
          fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
        });
      });
      return;
    }
    wikiNavGenRef.current += 1;
    emitShellNavDismiss();
    if (kind !== "wiki" && fullScreenState.visible) {
      if (isFullScreenLocked(fullScreenState)) return;
      dispatchFullScreen({ type: "close" });
    } else if (kind !== "wiki" && fullScreenState.wikiSuspendedFull) {
      if (isFullScreenLocked(fullScreenState)) return;
      dispatchFullScreen({ type: "dismiss_suspended_for_window", windowKind: kind });
    }
    sessionContext.closeOverlay("places_panel");
    dispatchWindow({
      type: "push",
      kind,
      subject: "",
      title: label,
      fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
    });
  };

  const handleClosePanel = (): void => {
    const hadWiki =
      activePanel?.kind === "wiki" || windowState.history.some((entry) => entry.kind === "wiki");
    emitShellNavDismiss();
    dispatchWindow({ type: "close" });
    if (hadWiki && fullScreenState.wikiSuspendedFull) {
      dispatchFullScreen({ type: "resume_from_wiki" });
    }
  };

  const godModeOpen = sessionContext.activeOverlays.some((entry) => entry.id === "god_mode");
  const windowTopExpr = devStripOpen
    ? "calc(var(--ttd-window-top, 84px) + 32px)"
    : "calc(var(--ttd-window-top, 84px) + var(--ttd-dev-strip-offset, 0px))";
  const topbarBottomExpr = devStripOpen
    ? "calc(var(--ttd-topbar-bottom, 72px) + 32px)"
    : "calc(var(--ttd-topbar-bottom, 72px) + var(--ttd-dev-strip-offset, 0px))";
  const drawerWidthPx =
    activePanel !== null
      ? computePanelDrawerWidthPx(viewportWidth, activePanel.kind, {
          provinceWorksWingOpen: worksWing.open,
          godModeOpen,
        })
      : 580;
  const drawerStyle: CSSProperties = {
    ...DRAWER_STYLE,
    top: windowTopExpr,
    width: drawerWidthPx,
  };
  const exteriorSlotStyle: CSSProperties = {
    top: `calc(${windowTopExpr} + 88px)`,
    left: 18 + drawerWidthPx,
    zIndex: "var(--ttd-z-drawer, 40)",
  };

  const isCustomFrame = activePanel !== null && CUSTOM_FRAME_KINDS.has(activePanel.kind);
  const isFlexFill = activePanel !== null && FLEX_FILL_KINDS.has(activePanel.kind);
  const omitFullHeader = activeFull !== null && NO_FULLSCREEN_HEADER_KINDS.has(activeFull.kind);
  const fullScreenStyle: CSSProperties =
    activeFull !== null && activeFull.kind === "fight"
      ? { ...FULLSCREEN_STYLE, top: 0 } // Keep `top` set: dropping it on a swap clears that side of `inset` and collapses the screen.
      : { ...FULLSCREEN_STYLE, top: topbarBottomExpr };

  return (
    <SimSessionContext.Provider value={sessionContext}>
      <WebGLHostProvider>
        <ActiveFullScreenKindProvider kind={activeFull?.kind ?? null}>
        <WindowTooltipPortal />
        {chrome !== undefined && (
          <div
            ref={chromeRef}
            className="ttd-hud-chrome-layer"
            aria-hidden={chromeInert ? true : undefined}
            data-testid="hud-chrome-layer"
            data-over-fullscreen={activeFull !== null && !chromeInert ? "true" : "false"}
          >
            {chrome}
          </div>
        )}
        <div
          ref={bgContentRef}
          aria-hidden={activeFull !== null || hasBlockingModal ? true : undefined}
          style={{ width: "100%", height: "100%" }}
        >
          {children}
          <WindowIconRail
            activePanelKind={activePanel?.kind ?? null}
            activeFullKind={activeFull?.kind ?? null}
            topOffsetPx={devStripOpen ? 90 : 88}
            observerMode={observerMode}
            outlinerOpen={outlinerOpen}
            selectedProvId={selectedProvId}
            newsUnreadCount={newsUnreadCount}
            disabled={activeFull !== null}
            {...(onToggleOutliner !== undefined ? { onToggleOutliner } : {})}
            onOpen={handleOpenLauncher}
          />
        </div>

        {activePanel !== null && activeFull === null && (
          <WindowHostFooterSlotProvider
            footerSlotEl={drawerFooterEl}
            exteriorSlotEl={drawerExteriorEl}
            kind={activePanel.kind}
          >
            <aside
              ref={drawerHostRef}
              className={
                isCustomFrame
                  ? "ttd-window-frame ttd-drawer-enter"
                  : "ttd-window-frame ttd-kit-frame-window ttd-drawer-enter"
              }
              style={drawerStyle}
              aria-label={activePanelTitle}
              data-testid="window-host-drawer"
              data-window-kind={activePanel.kind}
              data-observer-mode={observerMode ? "true" : "false"}
              data-custom-frame={isCustomFrame ? "true" : "false"}
            >
              {isCustomFrame ? (
                <div ref={drawerScrollRef} style={{ ...FLEX_BODY_STYLE, padding: 0 }}>
                  {panelRoute.loading && (
                    <div style={{ padding: 12, color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-small)" }}>
                      {uiText(activeLocale, "Loading...", "Đang tải...", "加载中...")}
                    </div>
                  )}
                  {panelRoute.error !== null && (
                    <div style={{ padding: 12, color: "var(--ttd-cinnabar-light)", fontSize: "var(--ttd-text-small)" }}>
                      {panelRoute.error}
                    </div>
                  )}
                  {panelRoute.Component !== null && (
                    <panelRoute.Component
                      subject={activePanel.subject}
                      section={activePanel.section}
                      locked={busy}
                    />
                  )}
                </div>
              ) : (
                <div className="ttd-kit-frame-window-content">
                  <WindowDrawerHeaderBar
                    activeLocale={activeLocale}
                    title={activePanelTitle}
                    iconUrl={resolveWindowIconUrl(activePanel.kind)}
                    canBack={canWindowGoBack(windowState)}
                    canForward={canWindowGoForward(windowState)}
                    onBack={() => {
                      playUiCue("tab_switch");
                      emitShellNavDismiss();
                      dispatchWindow({
                        type: "back",
                        fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
                      });
                    }}
                    onForward={() => {
                      playUiCue("tab_switch");
                      emitShellNavDismiss();
                      dispatchWindow({
                        type: "forward",
                        fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
                      });
                    }}
                    onClose={handleClosePanel}
                  />
                  <div
                    ref={drawerScrollRef}
                    className="ttd-parchment-window"
                    style={isFlexFill ? FLEX_BODY_STYLE : SCROLL_BODY_STYLE}
                  >
                    {panelRoute.loading && (
                      <div style={{ color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-small)" }}>
                        {uiText(activeLocale, "Loading...", "Đang tải...", "加载中...")}
                      </div>
                    )}
                    {panelRoute.error !== null && (
                      <div style={{ color: "var(--ttd-delta-neg)", fontSize: "var(--ttd-text-small)" }}>
                        {panelRoute.error}
                      </div>
                    )}
                    {panelRoute.Component !== null && (
                      <panelRoute.Component
                        subject={activePanel.subject}
                        section={activePanel.section}
                        locked={busy}
                      />
                    )}
                  </div>
                  <div ref={setDrawerFooterEl} id="ttd-window-footer-slot" className="ttd-window-footer-slot" />
                </div>
              )}
            </aside>
            <div
              ref={setDrawerExteriorEl}
              id="ttd-window-exterior-slot"
              className="ttd-window-exterior-slot"
              style={exteriorSlotStyle}
            />
          </WindowHostFooterSlotProvider>
        )}

        {activeFull !== null && (
          <section
            ref={fullScreenHostRef}
            className="ttd-fullscreen-enter"
            style={fullScreenStyle}
            aria-label={activeFullTitle}
            data-testid="full-screen-host"
            data-fullscreen-kind={activeFull.kind}
          >
            <WindowHostFooterSlotProvider footerSlotEl={null} kind={activeFull.kind}>
              {omitFullHeader ? (
                <span className="ttd-sr-only" aria-hidden="true" data-testid="fullscreen-host-title">
                  {activeFullTitle}
                </span>
              ) : (
                <FullScreenTopBar
                  activeLocale={activeLocale}
                  title={activeFullTitle}
                  iconUrl={resolveWindowIconUrl(activeFull.kind)}
                  showBack={isFullScreenBackVisible(fullScreenState)}
                  showWiki={
                    isFullScreenBackVisible(fullScreenState) &&
                    !isFullScreenF1Locked(fullScreenState)
                  }
                  onBack={() => dispatchFullScreen({ type: "request_back" })}
                  onOpenWiki={() =>
                    handleOpenLauncher("wiki", uiText(activeLocale, "Wiki", "Bách khoa", "百科"), "panel")
                  }
                />
              )}
              {fullScreenState.pendingLeaveDecision && (
                <FullScreenLeaveConfirmBar
                  activeLocale={activeLocale}
                  onStay={() => dispatchFullScreen({ type: "leave_decided", go: false })}
                  onLeave={() => dispatchFullScreen({ type: "leave_decided", go: true })}
                />
              )}
              <div style={{ flex: 1, minHeight: 0, position: "relative", overflow: "hidden" }}>
                {fullRoute.loading && (
                  <div style={{ padding: 16, color: "var(--ttd-bone-muted)" }}>
                    {uiText(activeLocale, "Loading...", "Đang tải...", "加载中...")}
                  </div>
                )}
                {fullRoute.error !== null && (
                  <div style={{ padding: 16, color: "var(--ttd-cinnabar-light)" }}>
                    {fullRoute.error}
                  </div>
                )}
                {fullRoute.Component !== null && (
                  <fullRoute.Component
                    subject={activeFull.subject}
                    section={activeFull.section}
                    locked={busy}
                  />
                )}
              </div>
            </WindowHostFooterSlotProvider>
          </section>
        )}

        {sessionContext.activeOverlays.map((entry) => {
          const reg = overlayRegistry.get(entry.id);
          if (reg === null) {
            return null;
          }
          const OverlayComp = reg.component;
          return (
            <OverlayComp
              key={entry.id === "map_context" ? `${entry.id}:${entry.subject}` : entry.id}
              subject={entry.subject}
              payload={entry.payload}
              onClose={() => sessionContext.closeOverlay(entry.id)}
            />
          );
        })}
        </ActiveFullScreenKindProvider>
      </WebGLHostProvider>
    </SimSessionContext.Provider>
  );
}
