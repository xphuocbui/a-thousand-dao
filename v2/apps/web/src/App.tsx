import { useCallback, useEffect, useReducer, useRef, useState } from "react";
import type { ProvinceRow, TooltipView } from "@ttd/bridge-types";
import { MusicPlayerWidget } from "./audio/index.js";
import { mountMapHost, type MapHostHandle } from "./render/map/map_host.js";
import type { MapFloatingLabel } from "./render/map/map_labels.js";
import { MapFloatingLabels } from "./ui/hud/MapFloatingLabels.js";
import { MAP_LENS_OPTIONS, MapLensPopover } from "./ui/hud/MapLensPopover.js";
import { PROVINCE_PAGE_SIZE, ProvinceLedgerPanel } from "./ui/hud/ProvinceLedgerPanel.js";
import { TopHudBar } from "./ui/hud/TopHudBar.js";
import { applyAudioVolumes, useShellMedia } from "./ui/hud/use_shell_media.js";
import {
  makePlaceholderTip,
  numericProvId,
  useWorldSession,
} from "./ui/hud/use_world_session.js";
import {
  handleEscapeBlurFirst,
  isImeComposingEvent,
  isTextInputActive,
  shouldSuppressHotkey,
} from "./ui/input/index.js";
import { OUTLINER_PINS_MAX, OutlinerPanel } from "./ui/outliner/OutlinerPanel.js";
import { SettingsModal } from "./ui/settings/SettingsModal.js";
import { routeEsc } from "./ui/shell/esc_router.js";
import {
  createFullScreenHostState,
  fullScreenHostReducer,
  isHostedFullScreenKind,
} from "./ui/shell/full_screen_host.js";
import { overlayRegistry } from "./ui/shell/overlay_registry.js";
import { SHELL_WINDOW_HOTKEYS, ShellWindowHosts } from "./ui/shell/ShellWindowHosts.js";
import { windowRegistry } from "./ui/shell/window_registry.js";
import { createWindowHostState, windowHostReducer } from "./ui/shell/window_host.js";
import { TooltipLayer, type TooltipAnchor } from "./ui/tooltip/TooltipLayer.js";
import { TooltipChain } from "./ui/tooltip/tooltip_chain.js";
import { TurnControls, type ObserverSpeed } from "./ui/turn/TurnControls.js";

const SPEED_INTERVAL_MS: Readonly<Record<ObserverSpeed, number>> = {
  "1x": 900,
  "2x": 450,
  "4x": 225,
};

export function App() {
  const stageRef = useRef<HTMLDivElement | null>(null);
  const mapHostRef = useRef<MapHostHandle | null>(null);
  const tooltipChainRef = useRef<TooltipChain<TooltipView>>(new TooltipChain<TooltipView>());
  const pointerHitRef = useRef<{
    level: number;
    word: string;
    source: string;
    content: TooltipView | null;
  }>({ level: -1, word: "", source: "", content: null });

  const session = useWorldSession();
  const { settings, activeLocale, summary, activeLens, activeSpeed, mapSnapshot, provinces } = session;
  const { l10n, audioEngine, musicDirector } = useShellMedia(activeLocale);

  const [settingsOpen, setSettingsOpen] = useState(false);
  const [lensMenuOpen, setLensMenuOpen] = useState(false);
  const [observerRunning, setObserverRunning] = useState(false);
  const [hoverLabel, setHoverLabel] = useState("");
  const [mapLabels, setMapLabels] = useState<readonly MapFloatingLabel[]>([]);
  const [selectedProv, setSelectedProv] = useState<{ id: number; name: string }>({ id: 0, name: "" });
  const [tooltipVersion, setTooltipVersion] = useState(0);
  const [tooltipAnchor, setTooltipAnchor] = useState<TooltipAnchor>({ x: 360, y: 120 });

  const [windowState, dispatchWindow] = useReducer(windowHostReducer, undefined, () =>
    createWindowHostState(),
  );
  const [fullScreenState, dispatchFullScreen] = useReducer(
    fullScreenHostReducer,
    undefined,
    () => createFullScreenHostState(),
  );

  const bumpTooltip = useCallback(() => {
    setTooltipVersion(tooltipChainRef.current.version);
  }, []);

  const loadTooltip = useCallback(
    async (key: string): Promise<TooltipView | null> =>
      session.fetchTooltipDetail(key, () => {
        const cached = session.getCachedTooltip(key);
        if (cached !== null) {
          tooltipChainRef.current.updateLevelContent(key, cached);
        }
        bumpTooltip();
      }),
    [bumpTooltip, session.fetchTooltipDetail, session.getCachedTooltip],
  );

  useEffect(() => {
    applyAudioVolumes(
      audioEngine,
      {
        Master: settings.audio_master,
        Music: settings.audio_music,
        Ambience: settings.audio_ambience,
        SFX: settings.audio_sfx,
        UI: settings.audio_ui,
      },
      settings.audio_mute,
    );
    tooltipChainRef.current.configure(settings);
    mapHostRef.current?.setReducedMotion(settings.reduced_motion);
    mapHostRef.current?.setColorblind(settings.colorblind);
  }, [audioEngine, settings]);

  useEffect(() => {
    mapHostRef.current?.setSnapshot(mapSnapshot);
  }, [mapSnapshot]);

  const latestRef = useRef({
    getCachedTooltip: session.getCachedTooltip,
    loadTooltip,
    bumpTooltip,
  });

  useEffect(() => {
    latestRef.current = { getCachedTooltip: session.getCachedTooltip, loadTooltip, bumpTooltip };
    tooltipChainRef.current.resolve = (key: string) => {
      const cached = session.getCachedTooltip(key);
      if (cached !== null) return cached;
      void loadTooltip(key);
      return makePlaceholderTip(key);
    };
  }, [bumpTooltip, loadTooltip, session.getCachedTooltip]);

  // Fixed-step clock driving TooltipChain warm window, hover delay, lock delay & grace decay.
  useEffect(() => {
    let lastMs = performance.now();
    const timer = window.setInterval(() => {
      const nowMs = performance.now();
      const dt = Math.min(0.2, Math.max(0.01, (nowMs - lastMs) / 1000));
      lastMs = nowMs;
      const chain = tooltipChainRef.current;
      const prevVer = chain.version;
      chain.advance(dt, pointerHitRef.current);
      if (chain.version !== prevVer) setTooltipVersion(chain.version);
    }, 50);
    return () => window.clearInterval(timer);
  }, []);

  // Mount persistent WebGLHost ONCE running MapScene by default (?spike=s3 mounts SpikeScene).
  useEffect(() => {
    const stage = stageRef.current;
    if (stage === null) return undefined;
    const forceSpike = new URLSearchParams(window.location.search).get("spike") === "s3";
    const handle = mountMapHost(
      stage,
      {
        onProvinceHover: (ev) => {
          if (ev === null) {
            setHoverLabel("");
            if (pointerHitRef.current.level < 0) {
              pointerHitRef.current = { level: -1, word: "", source: "", content: null };
            }
            return;
          }
          setHoverLabel(ev.place !== null ? `${ev.place.name} (${ev.name})` : ev.name);
          if (pointerHitRef.current.level < 0 && ev.provinceId > 0) {
            const key = `v${ev.provinceId}`;
            pointerHitRef.current = {
              level: -1,
              word: "",
              source: key,
              content: latestRef.current.getCachedTooltip(key),
            };
          }
        },
        onProvinceClick: (ev) => {
          const consumed = tooltipChainRef.current.click(0, pointerHitRef.current, true);
          latestRef.current.bumpTooltip();
          if (consumed || ev.provinceId <= 0) return;
          const key = `v${ev.provinceId}`;
          setSelectedProv({ id: ev.provinceId, name: ev.name });
          setTooltipAnchor({ x: ev.screenX, y: ev.screenY });
          void latestRef.current.loadTooltip(key).then((tip) => {
            if (tip !== null) {
              tooltipChainRef.current.openKeyboard(key, tip);
              latestRef.current.bumpTooltip();
            }
          });
        },
        onNavigationStarted: () => {
          if (tooltipChainRef.current.isOpen() && !tooltipChainRef.current.isLocked()) {
            tooltipChainRef.current.closeAll();
            latestRef.current.bumpTooltip();
          }
        },
        onLabelsUpdate: (labels) => {
          setMapLabels(labels);
        },
      },
      forceSpike,
    );
    mapHostRef.current = handle;
    return () => {
      handle.dispose();
      mapHostRef.current = null;
    };
  }, []);

  const handleNextSeason = useCallback(async (): Promise<void> => {
    tooltipChainRef.current.closeAll();
    bumpTooltip();
    const ok = await session.advanceSeason();
    if (!ok) setObserverRunning(false);
  }, [bumpTooltip, session.advanceSeason]);

  useEffect(() => {
    if (!observerRunning) return undefined;
    const timer = window.setInterval(() => {
      if (!session.busy) void handleNextSeason();
    }, SPEED_INTERVAL_MS[activeSpeed] ?? 900);
    return () => window.clearInterval(timer);
  }, [activeSpeed, handleNextSeason, observerRunning, session.busy]);

  // Global Escape router (`routeEsc`) & keyboard Q/F2 tooltip shortcut.
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      const overlayIds = session.activeOverlays.map((o) => o.id);
      const hasModalOverlay = overlayRegistry.hasOpenLayer(overlayIds, "modal");
      const hasZ7Overlay = overlayRegistry.hasOpenLayer(overlayIds, "z7");
      if (ev.key === "Escape") {
        const activeEl = document.activeElement;
        const isNonTextInput =
          !isImeComposingEvent(ev) &&
          activeEl instanceof HTMLInputElement &&
          (activeEl.type === "range" ||
            activeEl.type === "checkbox" ||
            activeEl.type === "radio" ||
            activeEl.type === "button");
        const outcome = routeEsc({
          modal_open: settingsOpen || lensMenuOpen || hasModalOverlay,
          text_input_active: isNonTextInput ? false : isTextInputActive(ev),
          tooltip_open: tooltipChainRef.current.isOpen(),
          running: observerRunning,
          panel_open: windowState.visible,
          z7_open: fullScreenState.visible || hasZ7Overlay,
          focus: tooltipChainRef.current.isLocked() ? "tooltip" : "",
        });
        if (outcome === "modal") {
          if (hasModalOverlay) {
            const topModal = [...session.activeOverlays]
              .reverse()
              .find((o) => overlayRegistry.get(o.id)?.zLayer === "modal");
            if (topModal !== undefined) session.closeOverlay(topModal.id);
          } else {
            setSettingsOpen(false);
            setLensMenuOpen(false);
          }
        } else if (outcome === "tooltip") {
          tooltipChainRef.current.closeTop();
          bumpTooltip();
        } else if (outcome === "stop") {
          setObserverRunning(false);
        } else if (outcome === "panel") {
          const closingWiki = windowState.history[windowState.at]?.kind === "wiki";
          dispatchWindow({ type: "close" });
          if (closingWiki && fullScreenState.wikiSuspendedFull) {
            dispatchFullScreen({ type: "resume_from_wiki" });
          }
        } else if (outcome === "z7") {
          if (hasZ7Overlay) {
            const topZ7 = [...session.activeOverlays]
              .reverse()
              .find((o) => overlayRegistry.get(o.id)?.zLayer === "z7");
            if (topZ7 !== undefined) session.closeOverlay(topZ7.id);
          } else {
            dispatchFullScreen({ type: "escape" });
          }
        } else if (outcome === "text_blur") {
          handleEscapeBlurFirst(ev);
        } else if (outcome === "menu") {
          session.openOverlay("game_menu");
        }
        return;
      }
      if (ev.key === "F1" && !ev.isComposing && ev.keyCode !== 229) {
        ev.preventDefault();
        if (fullScreenState.visible) {
          dispatchFullScreen({ type: "suspend_for_wiki", wikiOpened: true });
        }
        dispatchWindow({ type: "push", kind: "wiki", title: "Wiki" });
        return;
      }
      if (shouldSuppressHotkey(ev) || ev.ctrlKey || ev.metaKey || ev.altKey || ev.repeat) {
        return;
      }
      if ((ev.key === "q" || ev.key === "Q" || ev.key === "F2") && selectedProv.id > 0) {
        ev.preventDefault();
        const key = `v${selectedProv.id}`;
        void loadTooltip(key).then((tip) => {
          if (tip !== null) {
            tooltipChainRef.current.openKeyboard(key, tip);
            bumpTooltip();
          }
        });
        return;
      }
      if (ev.key.length === 1) {
        const lowerKey = ev.key.toLowerCase();
        const matchedOverlay = overlayRegistry.findByHotkey(lowerKey);
        if (matchedOverlay !== null) {
          ev.preventDefault();
          if (session.activeOverlays.some((o) => o.id === matchedOverlay.id)) {
            session.closeOverlay(matchedOverlay.id);
          } else {
            session.openOverlay(matchedOverlay.id);
          }
          return;
        }
        const matchedWindow = SHELL_WINDOW_HOTKEYS[lowerKey];
        if (matchedWindow !== undefined) {
          ev.preventDefault();
          void windowRegistry.loadByKind(matchedWindow.kind).then((loaded) => {
            if (loaded === null) return;
            if (loaded.surface === "full_screen" && isHostedFullScreenKind(loaded.kind)) {
              if (fullScreenState.visible && fullScreenState.active?.kind === loaded.kind) {
                dispatchFullScreen({ type: "request_back" });
              } else {
                dispatchFullScreen({ type: "open", kind: loaded.kind });
              }
            } else {
              if (fullScreenState.wikiSuspendedFull) {
                dispatchFullScreen({
                  type: "dismiss_suspended_for_window",
                  windowKind: loaded.kind,
                });
              }
              dispatchWindow({ type: "push", kind: loaded.kind, title: matchedWindow.label });
            }
          });
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [
    bumpTooltip,
    fullScreenState.active?.kind,
    fullScreenState.visible,
    fullScreenState.wikiSuspendedFull,
    lensMenuOpen,
    loadTooltip,
    observerRunning,
    selectedProv.id,
    session.activeOverlays,
    session.closeOverlay,
    session.openOverlay,
    settingsOpen,
    windowState.at,
    windowState.history,
    windowState.visible,
  ]);

  const handleTogglePin = (pinId: string): void => {
    if (summary === null) return;
    const existing = summary.frontend.outliner_pins;
    const nextPins = existing.includes(pinId)
      ? existing.filter((id) => id !== pinId)
      : existing.length < OUTLINER_PINS_MAX
        ? [...existing, pinId]
        : existing;
    void session.updateFrontend({ ...summary.frontend, outliner_pins: nextPins });
  };

  const handleSelectLens = (lensId: string): void => {
    if (summary === null) return;
    setLensMenuOpen(false);
    void session.updateFrontend({ ...summary.frontend, observer_map_lens: lensId }, `Lens set to ${lensId}`);
  };

  const handleCycleLens = (): void => {
    if (summary === null) return;
    const idx = MAP_LENS_OPTIONS.findIndex((o) => o.id === activeLens);
    handleSelectLens(MAP_LENS_OPTIONS[(idx + 1) % MAP_LENS_OPTIONS.length]?.id ?? "sect_realms");
  };

  const handleSelectProvinceRow = (row: ProvinceRow, x: number, y: number): void => {
    const numId = numericProvId(row.id);
    if (numId > 0) {
      setSelectedProv({ id: numId, name: row.name });
      mapHostRef.current?.setSelectedProvince(numId);
    }
    setTooltipAnchor({ x: Math.min(x + 12, window.innerWidth - 340), y: Math.max(y, 70) });
    void loadTooltip(row.id).then((tip) => {
      if (tip !== null) {
        tooltipChainRef.current.openKeyboard(row.id, tip);
        bumpTooltip();
      }
    });
  };

  return (
    <ShellWindowHosts
      sessionContext={session.contextValue}
      windowState={windowState}
      dispatchWindow={dispatchWindow}
      fullScreenState={fullScreenState}
      dispatchFullScreen={dispatchFullScreen}
    >
    <main className="ttd-shell" data-theme="rosewood" data-locale={activeLocale}>
      <div ref={stageRef} className="ttd-stage" data-testid="webgl-stage" />
      <MapFloatingLabels labels={mapLabels} />

      <TopHudBar
        transport={session.transport}
        summary={summary}
        activeLens={activeLens}
        locale={activeLocale}
        statusMessage={session.statusMessage}
        busy={session.busy}
        canImport={session.canImport}
        lensMenuOpen={lensMenuOpen}
        l10n={l10n}
        onToggleLensMenu={() => setLensMenuOpen((prev) => !prev)}
        onCycleLens={handleCycleLens}
        onImportY200={() => void session.importY200()}
        onOpenSettings={() => setSettingsOpen(true)}
      />

      <MapLensPopover
        open={lensMenuOpen}
        activeLens={activeLens}
        travelerScope={session.travelerScope}
        disabled={session.busy || summary === null}
        l10n={l10n}
        onSelectLens={handleSelectLens}
        onSelectTravelerScope={(scope) => {
          if (summary !== null) {
            void session.updateFrontend({
              ...summary.frontend,
              map_traveler_filter: { ...summary.frontend.map_traveler_filter, observer: scope },
            });
          }
        }}
        onClose={() => setLensMenuOpen(false)}
      />

      {session.errorMessage !== null && (
        <div
          role="alert"
          data-testid="hud-error"
          style={{
            position: "absolute",
            top: 64,
            left: 338,
            maxWidth: 420,
            padding: "6px 10px",
            backgroundColor: "var(--ttd-cinnabar)",
            border: "1px solid var(--ttd-cinnabar-light)",
            borderRadius: 4,
            color: "var(--ttd-bone)",
            fontSize: "var(--ttd-text-compact)",
            zIndex: 35,
          }}
        >
          {session.errorMessage}
        </div>
      )}

      <ProvinceLedgerPanel
        provinces={provinces}
        provinceOffset={session.provinceOffset}
        busy={session.busy}
        selectedProvinceId={selectedProv.id}
        pinnedIds={summary?.frontend.outliner_pins ?? []}
        l10n={l10n}
        onPage={(delta) => {
          if (provinces === null) return;
          const maxOffset = Math.max(0, provinces.total - PROVINCE_PAGE_SIZE);
          session.setProvinceOffset(Math.min(Math.max(0, session.provinceOffset + delta), maxOffset));
        }}
        onSelectProvince={handleSelectProvinceRow}
        onTogglePin={handleTogglePin}
      />

      <OutlinerPanel
        items={mapSnapshot?.outliner_items ?? []}
        pinnedIds={summary?.frontend.outliner_pins ?? []}
        selectedProvinceId={selectedProv.id}
        selectedProvinceName={selectedProv.name}
        busy={session.busy}
        l10n={l10n}
        onAddPin={(pinId) => {
          if (summary !== null && !summary.frontend.outliner_pins.includes(pinId)) {
            void session.updateFrontend({
              ...summary.frontend,
              outliner_pins: [...summary.frontend.outliner_pins, pinId].slice(0, OUTLINER_PINS_MAX),
            });
          }
        }}
        onRemovePin={handleTogglePin}
        onJumpTile={(tile, pinId) => {
          mapHostRef.current?.focusTile(tile, 8);
          const numId = numericProvId(pinId);
          if (numId > 0) mapHostRef.current?.setSelectedProvince(numId);
        }}
        onHoverPin={(pinId, x, y) => {
          setTooltipAnchor({ x: x - 330, y });
          pointerHitRef.current = {
            level: -1,
            word: "",
            source: pinId,
            content: session.getCachedTooltip(pinId),
          };
          void loadTooltip(pinId);
        }}
        onLeavePin={() => {
          pointerHitRef.current = { level: -1, word: "", source: "", content: null };
        }}
      />

      {musicDirector !== null && (
        <div className="ttd-music-dock">
          <MusicPlayerWidget
            director={musicDirector}
            engine={audioEngine}
            l10n={l10n}
            locale={activeLocale}
            initialVolumePct={settings.audio_music}
          />
        </div>
      )}

      <TurnControls
        running={observerRunning}
        speed={activeSpeed}
        busy={session.busy}
        hoverLabel={hoverLabel}
        l10n={l10n}
        onNextSeason={() => void handleNextSeason()}
        onToggleRunning={() => setObserverRunning((prev) => !prev)}
        onSelectSpeed={(speed) => {
          if (summary !== null) {
            void session.updateFrontend({ ...summary.frontend, observer_last_run_speed: speed });
          }
        }}
        onZoomIn={() => mapHostRef.current?.zoomIn()}
        onZoomOut={() => mapHostRef.current?.zoomOut()}
        onResetView={() => mapHostRef.current?.resetView()}
      />

      <SettingsModal
        open={settingsOpen}
        settings={settings}
        audioEngine={audioEngine}
        l10n={l10n}
        busy={session.busy}
        onPatchSettings={(patch) => void session.patchSettings(patch)}
        onClose={() => setSettingsOpen(false)}
      />

      <TooltipLayer
        chain={tooltipChainRef.current}
        version={tooltipVersion}
        anchor={tooltipAnchor}
        l10n={l10n}
        onPointerLevelChange={(level, word) => {
          pointerHitRef.current = { level, word, source: "", content: null };
        }}
        onPressWord={(level, key, keyboard) => {
          const res = tooltipChainRef.current.pressWord(level, key, keyboard);
          if (res === "opened") {
            void loadTooltip(key);
            bumpTooltip();
          } else if (res === "wiki") {
            dispatchWindow({ type: "push", kind: "wiki", subject: key, title: key });
            session.setStatusMessage(`Wiki: ${key}`);
          }
        }}
        onLevelClick={(level, button) => {
          tooltipChainRef.current.click(button, { level }, false);
          bumpTooltip();
        }}
        onCloseTop={() => {
          tooltipChainRef.current.closeTop();
          bumpTooltip();
        }}
        onOpenWiki={(slug) => {
          dispatchWindow({ type: "push", kind: "wiki", subject: slug, title: slug });
          session.setStatusMessage(`Wiki: ${slug}`);
        }}
      />
    </main>
    </ShellWindowHosts>
  );
}
