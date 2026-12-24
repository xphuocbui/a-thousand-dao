/**
 * Shell route host mounting auto-discovered `windowRegistry` panels inside the
 * `WindowHost` drawer, full screens inside `FullScreenHost`, compact launcher pills,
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
  type ComponentType,
  type Dispatch,
  type ReactNode,
} from "react";
import {
  getSharedWebGLHost,
  subscribeSharedWebGLHost,
} from "../../render/webgl_context.js";
import type { WebGLHost } from "../../render/webgl_host.js";
import type { L10nStore } from "../../l10n/index.js";
import type { UiLang } from "../components/panel_styles.js";
import { getWindowL10n, useWindowLocale } from "../components/window_runtime.js";
import { playGameSfx, playUiCue, updateAudioShellContext } from "../../audio/index.js";
import {
  SimSessionContext,
  type SimSessionContextValue,
} from "../hud/use_world_session.js";
import {
  isFullScreenBackVisible,
  isHostedFullScreenKind,
  type FullScreenHostAction,
  type FullScreenHostState,
} from "./full_screen_host.js";
import { overlayRegistry } from "./overlay_registry.js";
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
import {
  windowRegistry,
  type WindowRouteProps,
} from "./window_registry.js";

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

const RAW_TOKEN_RE = /\{[A-Za-z_][A-Za-z0-9_]*\}/;

interface FullScreenTitleSpec {
  readonly l10nKey?: string;
  readonly en: string;
  readonly vi: string;
  readonly zh_CN: string;
}

const FULL_SCREEN_TITLES: Readonly<Record<string, FullScreenTitleSpec>> = {
  abode: { en: "Cave Abode", vi: "Động Phủ", zh_CN: "洞府" },
  auction: {
    l10nKey: "ui.auction.auction_house",
    en: "Grand Auction House",
    vi: "Đấu Giá Hành",
    zh_CN: "拍卖行",
  },
  dao_do: { l10nKey: "ui.dao_do.ao_o", en: "Đạo Đồ", vi: "Đạo Đồ", zh_CN: "道图" },
  refining: {
    l10nKey: "ui.places.artifact_refining",
    en: "Artifact Refining",
    vi: "Luyện Bảo",
    zh_CN: "炼宝",
  },
  talismans: { l10nKey: "ui.dyn.talismans", en: "Talismans", vi: "Phù lục", zh_CN: "符箓" },
  tribulation: {
    l10nKey: "ui.dyn.heavenly_tribulation",
    en: "Heavenly Tribulation",
    vi: "Thiên Kiếp",
    zh_CN: "天劫",
  },
  succession: { en: "Succession", vi: "Luân Hồi Kế Thừa", zh_CN: "轮回传承" },
  fight: { en: "Fight Arena", vi: "Đấu Pháp Trường", zh_CN: "斗法场" },
};

/** Resolves a localized display title for a full-screen route kind (never raw snake_case). */
export function resolveFullScreenTitle(
  kind: string,
  locale: UiLang,
  l10n?: L10nStore,
): string {
  const spec = FULL_SCREEN_TITLES[kind];
  if (spec === undefined) {
    return kind
      .split(/[._-]+/)
      .filter((part) => part.length > 0)
      .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
      .join(" ");
  }
  if (spec.l10nKey !== undefined && l10n !== undefined) {
    const activeCatalog = l10n.getCatalog(locale);
    if (activeCatalog?.entries.has(spec.l10nKey) === true) {
      const translated = l10n.t(spec.l10nKey);
      if (
        translated.length > 0 &&
        !translated.startsWith("[MISSING:") &&
        !RAW_TOKEN_RE.test(translated)
      ) {
        return translated;
      }
    }
  }
  if (locale === "vi") return spec.vi;
  if (locale === "zh_CN") return spec.zh_CN;
  return spec.en;
}

/** Canonical single-letter hotkeys mapped to `windowRegistry` route kinds (Wave 4). */
export const SHELL_WINDOW_HOTKEYS: Readonly<
  Record<string, { readonly kind: string; readonly label: string }>
> = {
  a: { kind: "abode", label: "Abode" },
  u: { kind: "auction", label: "Auction" },
  f: { kind: "refining", label: "Refining" },
  y: { kind: "talismans", label: "Talismans" },
  b: { kind: "beasts", label: "Beasts" },
  v: { kind: "barter", label: "Barter" },
  k: { kind: "character_finder", label: "Finder" },
  x: { kind: "codex", label: "Codex" },
  e: { kind: "economy", label: "Economy" },
  w: { kind: "world_legends", label: "Legends" },
};

/** Canonical launcher order mirrored from `WindowIconRail` for legacy imports. */
export const SHELL_LAUNCHER_ITEMS = SHELL_RAIL_ITEMS;

export interface ShellWindowHostsProps {
  readonly sessionContext: SimSessionContextValue;
  readonly windowState: WindowHostState;
  readonly dispatchWindow: Dispatch<WindowHostAction>;
  readonly fullScreenState: FullScreenHostState;
  readonly dispatchFullScreen: Dispatch<FullScreenHostAction>;
  readonly devStripOpen?: boolean;
  readonly children: ReactNode;
}

const DRAWER_STYLE: CSSProperties = {
  position: "absolute",
  top: 56,
  left: 10,
  bottom: 142,
  width: 580,
  maxWidth: "calc(100vw - 116px)",
  display: "flex",
  flexDirection: "column",
  zIndex: 40,
};

const FULLSCREEN_STYLE: CSSProperties = {
  position: "absolute",
  inset: 0,
  zIndex: 45,
  display: "flex",
  flexDirection: "column",
  backgroundColor: "var(--ttd-lacquer-deep)",
  pointerEvents: "auto",
};

function useLoadedRouteComponent(kind: string | null): {
  readonly Component: ComponentType<WindowRouteProps> | null;
  readonly loading: boolean;
  readonly error: string | null;
} {
  const [state, setState] = useState<{
    readonly kind: string | null;
    readonly Component: ComponentType<WindowRouteProps> | null;
    readonly loading: boolean;
    readonly error: string | null;
  }>({ kind: null, Component: null, loading: false, error: null });

  useEffect(() => {
    if (kind === null) {
      setState({ kind: null, Component: null, loading: false, error: null });
      return undefined;
    }
    const cached = windowRegistry.getLoaded(kind);
    if (cached !== null) {
      setState({ kind, Component: cached.component, loading: false, error: null });
      return undefined;
    }
    let cancelled = false;
    setState({ kind, Component: null, loading: true, error: null });
    void windowRegistry.loadByKind(kind).then(
      (loaded) => {
        if (cancelled) return;
        if (loaded === null) {
          setState({ kind, Component: null, loading: false, error: `No route registered for "${kind}".` });
        } else {
          setState({ kind, Component: loaded.component, loading: false, error: null });
        }
      },
      (err: unknown) => {
        if (cancelled) return;
        setState({
          kind,
          Component: null,
          loading: false,
          error: err instanceof Error ? err.message : String(err),
        });
      },
    );
    return () => {
      cancelled = true;
    };
  }, [kind]);

  return {
    Component: state.kind === kind ? state.Component : null,
    loading: state.kind === kind ? state.loading : kind !== null,
    error: state.kind === kind ? state.error : null,
  };
}

/**
 * Mounts the shared `WebGLHostProvider`, compact launcher pills, `WindowHost` side drawer,
 * and `FullScreenHost` overlay with `F1` Wiki suspend/resume support.
 */
export function ShellWindowHosts({
  sessionContext,
  windowState,
  dispatchWindow,
  fullScreenState,
  dispatchFullScreen,
  devStripOpen = false,
  children,
}: ShellWindowHostsProps) {
  const drawerScrollRef = useRef<HTMLDivElement | null>(null);
  const activeLocale = useWindowLocale();
  const l10n = getWindowL10n();
  const [viewportWidth, setViewportWidth] = useState<number>(() =>
    typeof window !== "undefined" ? window.innerWidth : 1280,
  );
  const activePanel = currentWindowEntry(windowState);
  const activeFull = fullScreenState.visible ? fullScreenState.active : null;
  const activeFullTitle =
    activeFull !== null ? resolveFullScreenTitle(activeFull.kind, activeLocale, l10n) : "";
  const prevAudioNavRef = useRef<{ panel: string | null; full: string | null; overlays: string[] }>({
    panel: null, full: null, overlays: [],
  });

  useEffect(() => {
    const ids = sessionContext.activeOverlays.map((o) => o.id);
    const panelKind = activePanel?.kind ?? null;
    const fullKind = activeFull?.kind ?? null;
    updateAudioShellContext({
      activePanelKind: panelKind,
      activeFullKind: fullKind,
      inPauseMenu: ids.includes("game_menu"),
      onTitleScreen: ids.includes("title_new_game"),
      inFight: fullKind === "fight",
      inTribulation: fullKind === "tribulation",
      inSuccession: fullKind === "succession",
      inAbode: fullKind === "abode" || fullKind === "refining" || fullKind === "talismans",
      inWorkshop: fullKind === "refining" || fullKind === "talismans",
      inAuction: fullKind === "auction",
      inMarket: panelKind === "market",
      inBarter: panelKind === "barter",
    });
    const prev = prevAudioNavRef.current;
    if (prev.panel !== panelKind) {
      if (panelKind !== null && prev.panel === null) playUiCue("window_open");
      else if (panelKind === null && prev.panel !== null) playUiCue("window_close");
      else if (panelKind !== null && prev.panel !== null) playUiCue("tab_switch");
    }
    if (prev.full !== fullKind) {
      if (fullKind !== null) playUiCue("window_open");
      else if (prev.full !== null) playUiCue("window_close");
    }
    const openedOverlay = ids.find((id) => !prev.overlays.includes(id));
    if (openedOverlay !== undefined) {
      if (openedOverlay === "event_dialogue") playGameSfx("event_open");
      else playUiCue("window_open");
    } else if (prev.overlays.some((id) => !ids.includes(id))) {
      playUiCue("window_close");
    }
    prevAudioNavRef.current = { panel: panelKind, full: fullKind, overlays: ids };
  }, [activePanel?.kind, activeFull?.kind, sessionContext.activeOverlays]);

  useEffect(() => {
    if (typeof document === "undefined") return undefined;
    const onTabClick = (ev: MouseEvent): void => {
      const target = ev.target;
      if (target instanceof Element && target.closest('[role="tab"]') !== null) playUiCue("tab_switch");
    };
    document.addEventListener("click", onTabClick, { passive: true });
    return () => document.removeEventListener("click", onTabClick);
  }, []);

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

  useEffect(() => {
    const el = drawerScrollRef.current;
    if (el !== null && activePanel !== null) {
      el.scrollTop = activePanel.scrollY;
    }
  }, [activePanel?.kind, activePanel?.subject, activePanel?.scrollY]);

  const handleOpenLauncher = (kind: string, label: string, surface: "panel" | "full_screen"): void => {
    if (surface === "full_screen") {
      if (isHostedFullScreenKind(kind)) {
        dispatchFullScreen({ type: "open", kind });
      } else {
        dispatchWindow({ type: "push", kind, title: label });
      }
      return;
    }
    if (kind === "wiki" && fullScreenState.visible) {
      dispatchFullScreen({ type: "suspend_for_wiki", wikiOpened: true });
    } else if (kind !== "wiki" && fullScreenState.wikiSuspendedFull) {
      dispatchFullScreen({ type: "dismiss_suspended_for_window", windowKind: kind });
    }
    dispatchWindow({
      type: "push",
      kind,
      title: label,
      fromScrollY: drawerScrollRef.current?.scrollTop ?? 0,
    });
  };

  const handleClosePanel = (): void => {
    const closingWiki = activePanel?.kind === "wiki";
    dispatchWindow({ type: "close" });
    if (closingWiki && fullScreenState.wikiSuspendedFull) {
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
            Math.max(560, computePanelDrawerWidthPx(viewportWidth, activePanel.kind)),
            Math.max(420, viewportWidth - 116),
          ),
        }
      : { ...DRAWER_STYLE, top: topClearancePx };

  return (
    <SimSessionContext.Provider value={sessionContext}>
    <WebGLHostProvider>
      {children}

      <WindowIconRail
        activePanelKind={activePanel?.kind ?? null}
        activeFullKind={activeFull?.kind ?? null}
        topOffsetPx={devStripOpen ? 90 : 62}
        onOpen={handleOpenLauncher}
      />

      {activePanel !== null && (
        <aside
          className="ttd-window-frame"
          style={drawerStyle}
          aria-label={activePanel.title || activePanel.kind}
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
              aria-label="Back"
              title="Back (Alt+Left)"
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
              aria-label="Forward"
              title="Forward (Alt+Right)"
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
              {activePanel.title || activePanel.kind}
            </strong>
            <button
              type="button"
              className="ttd-chrome-btn"
              onClick={handleClosePanel}
              data-testid="btn-window-close"
              aria-label="Close"
              title="Close (Esc)"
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
                Loading {activePanel.kind}...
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
                locked={false}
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
                ← Back to map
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
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ marginLeft: "auto" }}
              onClick={() => handleOpenLauncher("wiki", "Wiki", "panel")}
              data-testid="btn-fullscreen-wiki"
            >
              Wiki (F1)
            </button>
          </div>
          <div style={{ flex: 1, position: "relative", overflow: "hidden" }}>
            {fullRoute.loading && (
              <div style={{ padding: 16, color: "var(--ttd-bone-muted)" }}>
                Loading {activeFullTitle}...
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
                locked={false}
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
            key={entry.id}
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
