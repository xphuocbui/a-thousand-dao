/**
 * Shell route host mounting auto-discovered `windowRegistry` panels inside the
 * `WindowHost` drawer, full screens inside `FullScreenHost`, right-edge rail,
 * and a React context exposing the single persistent `WebGLHost` singleton.
 */

import {
  createContext,
  useContext,
  useEffect,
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
import { closeAllWindowTooltips, WindowTooltipPortal } from "../components/WindowTooltipPortal.js";
import { getWindowL10n, useWindowLocale } from "../components/window_runtime.js";
import { uiText } from "../components/panel_styles.js";
import {
  SimSessionContext,
  type SimSessionContextValue,
} from "../hud/use_world_session.js";
import {
  FULL_SCREEN_F1_LOCKED_KINDS,
  isFullScreenBackVisible,
  isFullScreenLocked,
  isHostedFullScreenKind,
  type FullScreenHostAction,
  type FullScreenHostState,
} from "./full_screen_host.js";
import { overlayRegistry } from "./overlay_registry.js";
import {
  SHELL_WINDOW_HOTKEYS,
  resolveFullScreenTitle,
  useLoadedRouteComponent,
} from "./shell_host_helpers.js";
import { windowRegistry } from "./window_registry.js";
import { canPushWikiNow, useShellWindowEffects } from "./shell_nav_effects.js";
import { computePanelDrawerWidthPx } from "./ui_windows_config.js";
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
  readonly wikiNavGenRef?: MutableRefObject<number>;
  readonly onToggleOutliner?: () => void;
  readonly children: ReactNode;
}

const DRAWER_STYLE: CSSProperties = {
  position: "absolute",
  top: 56,
  left: 10,
  bottom: 142,
  width: 580,
  maxWidth: "calc(100vw - 132px)",
  display: "flex",
  flexDirection: "column",
  zIndex: "var(--ttd-z-drawer, 40)",
};

const FULLSCREEN_STYLE: CSSProperties = {
  position: "absolute",
  inset: 0,
  zIndex: "var(--ttd-z-fullscreen, 45)",
  display: "flex",
  flexDirection: "column",
  backgroundColor: "var(--ttd-lacquer-deep)",
  pointerEvents: "auto",
};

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
  wikiNavGenRef: externalWikiNavGenRef,
  onToggleOutliner,
  children,
}: ShellWindowHostsProps) {
  const drawerScrollRef = useRef<HTMLDivElement | null>(null);
  const bgContentRef = useRef<HTMLDivElement | null>(null);
  const fallbackWikiNavGenRef = useRef(0);
  const wikiNavGenRef = externalWikiNavGenRef ?? fallbackWikiNavGenRef;
  const fullScreenRef = useRef(fullScreenState);
  fullScreenRef.current = fullScreenState;
  const wikiGuardRef = useRef({ settingsOpen, lensMenuOpen, overlays: sessionContext.activeOverlays });
  wikiGuardRef.current = { settingsOpen, lensMenuOpen, overlays: sessionContext.activeOverlays };
  const activeLocale = useWindowLocale();
  const l10n = getWindowL10n();
  const [viewportWidth, setViewportWidth] = useState<number>(() =>
    typeof window !== "undefined" ? window.innerWidth : 1280,
  );
  const activePanel = currentWindowEntry(windowState);
  const activePanelTitle =
    activePanel !== null ? resolveFullScreenTitle(activePanel.kind, activeLocale, l10n) : "";
  const activeFull = fullScreenState.visible ? fullScreenState.active : null;
  const activeFullTitle =
    activeFull !== null ? resolveFullScreenTitle(activeFull.kind, activeLocale, l10n) : "";

  useEffect(() => {
    const el = bgContentRef.current;
    if (el !== null) {
      el.inert = activeFull !== null;
    }
  }, [activeFull]);

  useShellWindowEffects({
    sessionContext,
    windowState,
    fullScreenState,
    activePanel,
    activeFullKind: activeFull?.kind ?? null,
    activeLocale,
    l10n,
    settingsOpen,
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
          dispatchFullScreen({ type: "request_back" });
        } else {
          dispatchWindow({ type: "close" });
          sessionContext.closeOverlay("places_panel");
          closeAllWindowTooltips();
          dispatchFullScreen({ type: "open", kind, postDeathSuccession: false });
        }
      } else {
        dispatchWindow({ type: "push", kind, title: label });
      }
      return;
    }
    if (activePanel?.kind === kind && (activePanel.subject ?? "").length === 0) {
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
        if (latestFs.visible) {
          dispatchFullScreen({ type: "suspend_for_wiki", wikiOpened: true });
        }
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
    if (kind !== "wiki" && fullScreenState.visible) {
      if (isFullScreenLocked(fullScreenState)) return;
      dispatchFullScreen({ type: "close" });
    } else if (kind !== "wiki" && fullScreenState.wikiSuspendedFull) {
      if (isFullScreenLocked(fullScreenState)) return;
      dispatchFullScreen({ type: "dismiss_suspended_for_window", windowKind: kind });
    }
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
    dispatchWindow({ type: "close" });
    if (hadWiki && fullScreenState.wikiSuspendedFull) {
      dispatchFullScreen({ type: "resume_from_wiki" });
    }
  };

  const topClearancePx = devStripOpen ? 90 : 56;
  const drawerStyle: CSSProperties =
    activePanel !== null
      ? {
          ...DRAWER_STYLE,
          top: topClearancePx,
          width: Math.min(
            computePanelDrawerWidthPx(viewportWidth, activePanel.kind),
            Math.max(420, viewportWidth - 132),
          ),
        }
      : { ...DRAWER_STYLE, top: topClearancePx };

  return (
    <SimSessionContext.Provider value={sessionContext}>
    <WebGLHostProvider>
      <WindowTooltipPortal />
      <div
        ref={bgContentRef}
        aria-hidden={activeFull !== null ? true : undefined}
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
          disabled={activeFull !== null}
          {...(onToggleOutliner !== undefined ? { onToggleOutliner } : {})}
          onOpen={handleOpenLauncher}
        />
      </div>

      {activePanel !== null && activeFull === null && (
        <aside
          className="ttd-window-frame"
          style={drawerStyle}
          aria-label={activePanelTitle}
          data-testid="window-host-drawer"
          data-window-kind={activePanel.kind}
        >
          <div className="ttd-window-keyfret" aria-hidden="true" />
          <div className="ttd-window-header">
            <button
              type="button"
              className="ttd-chrome-btn"
              disabled={!canWindowGoBack(windowState)}
              onClick={() => {
                playUiCue("tab_switch");
                dispatchWindow({
                  type: "back",
                  fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
                });
              }}
              data-testid="btn-window-back"
              aria-label={uiText(activeLocale, "Back", "Quay lại", "后退")}
              title={uiText(activeLocale, "Back (Alt+Left)", "Quay lại (Alt+Left)", "后退 (Alt+Left)")}
            >
              ‹
            </button>
            <button
              type="button"
              className="ttd-chrome-btn"
              disabled={!canWindowGoForward(windowState)}
              onClick={() => {
                playUiCue("tab_switch");
                dispatchWindow({
                  type: "forward",
                  fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
                });
              }}
              data-testid="btn-window-forward"
              aria-label={uiText(activeLocale, "Forward", "Tiến tới", "前进")}
              title={uiText(activeLocale, "Forward (Alt+Right)", "Tiến tới (Alt+Right)", "前进 (Alt+Right)")}
            >
              ›
            </button>
            <span
              aria-hidden="true"
              style={{
                width: 28,
                height: 28,
                display: "inline-flex",
                alignItems: "center",
                justifyContent: "center",
                borderRadius: 3,
                backgroundColor: "var(--ttd-lacquer-deep)",
                border: "1px solid var(--ttd-brass-bright)",
                flexShrink: 0,
              }}
            >
              <img
                src={resolveWindowIconUrl(activePanel.kind)}
                alt=""
                width={22}
                height={22}
                style={{ objectFit: "contain" }}
              />
            </span>
            <strong
              style={{
                flex: 1,
                fontFamily: "var(--ttd-font-heading)",
                color: "var(--ttd-gold-text)",
                fontSize: "var(--ttd-text-heading)",
                fontWeight: 600,
                letterSpacing: "0.02em",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
              data-testid="window-host-title"
            >
              {activePanelTitle}
            </strong>
            <button
              type="button"
              className="ttd-chrome-btn"
              onClick={handleClosePanel}
              data-testid="btn-window-close"
              aria-label={uiText(activeLocale, "Close", "Đóng", "关闭")}
              title={`${uiText(activeLocale, "Close", "Đóng", "关闭")} (Esc)`}
            >
              ×
            </button>
          </div>
          <div
            ref={drawerScrollRef}
            className="ttd-parchment-window"
            style={{ flex: 1, overflowY: "auto", padding: 10 }}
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
        </aside>
      )}

      {activeFull !== null && (
        <section
          style={FULLSCREEN_STYLE}
          aria-label={activeFullTitle}
          data-testid="full-screen-host"
          data-fullscreen-kind={activeFull.kind}
        >
          <div className="ttd-window-header" style={{ padding: "6px 12px", gap: 8 }}>
            {isFullScreenBackVisible(fullScreenState) && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                onClick={() => dispatchFullScreen({ type: "request_back" })}
                data-testid="btn-fullscreen-back"
              >
                ← {uiText(activeLocale, "Back to map", "Quay lại bản đồ", "返回地图")}
              </button>
            )}
            <img
              src={resolveWindowIconUrl(activeFull.kind)}
              alt=""
              width={24}
              height={24}
              style={{ objectFit: "contain", flexShrink: 0 }}
            />
            <strong
              style={{
                fontFamily: "var(--ttd-font-heading)",
                color: "var(--ttd-gold-text)",
                fontSize: "var(--ttd-text-heading)",
              }}
              data-testid="fullscreen-host-title"
            >
              {activeFullTitle}
            </strong>
            {isFullScreenBackVisible(fullScreenState) &&
              !FULL_SCREEN_F1_LOCKED_KINDS.has(activeFull.kind) && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  style={{ marginLeft: "auto" }}
                  onClick={() => handleOpenLauncher("wiki", uiText(activeLocale, "Wiki", "Bách khoa", "百科"), "panel")}
                  data-testid="btn-fullscreen-wiki"
                >
                  {uiText(activeLocale, "Wiki (F1)", "Bách khoa (F1)", "百科 (F1)")}
                </button>
              )}
          </div>
          {fullScreenState.pendingLeaveDecision && (
            <div
              role="alertdialog"
              data-testid="fullscreen-leave-confirm"
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "6px 12px",
                backgroundColor: "var(--ttd-crimson-lacquer)",
                borderBottom: "1px solid var(--ttd-brass-bright)",
                color: "var(--ttd-gold-text)",
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <span>{uiText(activeLocale, "Discard unsaved changes and leave?", "Bỏ thay đổi chưa lưu và rời đi?", "放弃未保存的更改并离开？")}</span>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                onClick={() => dispatchFullScreen({ type: "leave_decided", go: false })}
                data-testid="btn-fullscreen-stay"
              >
                {uiText(activeLocale, "Stay", "Ở lại", "留在此处")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                onClick={() => dispatchFullScreen({ type: "leave_decided", go: true })}
                data-testid="btn-fullscreen-leave"
              >
                {uiText(activeLocale, "Leave", "Rời đi", "离开")}
              </button>
            </div>
          )}
          <div style={{ flex: 1, position: "relative", overflow: "hidden" }}>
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
    </WebGLHostProvider>
    </SimSessionContext.Provider>
  );
}
