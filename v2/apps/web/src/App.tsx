import { useCallback, useEffect, useMemo, useReducer, useRef, useState } from "react";
import type { ProvinceRow, TooltipView, TravelerScope } from "@ttd/bridge-types";
import { MusicPlayerWidget } from "./audio/index.js";
import { mountMapHost, type MapHostHandle } from "./render/map/map_host.js";
import type { MapFloatingLabel } from "./render/map/map_labels.js";
import { MapBottomBar } from "./ui/hud/MapBottomBar.js";
import { MapFloatingLabels } from "./ui/hud/MapFloatingLabels.js";
import { MAP_LENS_OPTIONS, MapLensPopover } from "./ui/hud/MapLensPopover.js";
import { PlayerPortraitDock } from "./ui/hud/PlayerPortraitDock.js";
import { HudOverlaysMount } from "./ui/overlays/HudOverlaysMount.js";
import { PROVINCE_PAGE_SIZE, ProvinceLedgerPanel } from "./ui/hud/ProvinceLedgerPanel.js";
import { TopHudBar } from "./ui/hud/TopHudBar.js";
import { useShellHotkeys } from "./ui/hud/use_shell_hotkeys.js";
import { applyAudioVolumes, useShellMedia } from "./ui/hud/use_shell_media.js";
import {
  makePlaceholderTip,
  numericProvId,
  useWorldSession,
} from "./ui/hud/use_world_session.js";
import { OUTLINER_PINS_MAX, OutlinerPanel } from "./ui/outliner/OutlinerPanel.js";
import { SettingsModal } from "./ui/settings/SettingsModal.js";
import {
  createFullScreenHostState,
  fullScreenHostReducer,
} from "./ui/shell/full_screen_host.js";
import { ShellWindowHosts } from "./ui/shell/ShellWindowHosts.js";
import { createWindowHostState, windowHostReducer } from "./ui/shell/window_host.js";
import { TooltipLayer, type TooltipAnchor } from "./ui/tooltip/TooltipLayer.js";
import { TooltipChain } from "./ui/tooltip/tooltip_chain.js";
import { TurnControls, type ObserverSpeed } from "./ui/turn/TurnControls.js";

const SPEED_INTERVAL_MS: Readonly<Record<ObserverSpeed, number>> = {
  "1x": 900,
  "2x": 450,
  "4x": 225,
};

const TRAVELER_ORDER: readonly TravelerScope[] = ["off", "watched", "all"];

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

  const devMode = useMemo(
    () =>
      typeof window !== "undefined" &&
      new URLSearchParams(window.location.search).get("dev") === "1",
    [],
  );

  const session = useWorldSession();
  const {
    settings,
    activeLocale,
    summary,
    activeLens,
    activeSpeed,
    mapSnapshot,
    provinces,
    playerView,
    realmSpecs,
  } = session;
  const { l10n, audioEngine, musicDirector } = useShellMedia(activeLocale);

  const [settingsOpen, setSettingsOpen] = useState(false);
  const [lensMenuOpen, setLensMenuOpen] = useState(false);
  const [outlinerOpen, setOutlinerOpen] = useState(false);
  const [ledgerOpen, setLedgerOpen] = useState(devMode);
  const [showBorders, setShowBorders] = useState(true);
  const [showNames, setShowNames] = useState(true);
  const [turnFocus, setTurnFocus] = useState("cultivate");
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

  useEffect(() => {
    mapHostRef.current?.setBordersVisible(showBorders);
  }, [showBorders]);

  useEffect(() => {
    mapHostRef.current?.setTravelersVisible(session.travelerScope !== "off");
  }, [session.travelerScope]);

  useEffect(() => {
    mapHostRef.current?.setNamesVisible(showNames);
  }, [showNames]);

  useEffect(() => {
    const onOpenSettings = (): void => setSettingsOpen(true);
    window.addEventListener("ttd:open-settings", onOpenSettings);
    return () => window.removeEventListener("ttd:open-settings", onOpenSettings);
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

  useShellHotkeys({
    tooltipChainRef,
    activeOverlays: session.activeOverlays,
    settingsOpen,
    lensMenuOpen,
    observerRunning,
    selectedProvId: selectedProv.id,
    windowState,
    fullScreenState,
    dispatchWindow,
    dispatchFullScreen,
    closeOverlay: session.closeOverlay,
    openOverlay: session.openOverlay,
    setSettingsOpen,
    setLensMenuOpen,
    setObserverRunning,
    loadTooltip,
    bumpTooltip,
  });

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

  const handleCycleTravelers = (): void => {
    if (summary === null) return;
    const idx = TRAVELER_ORDER.indexOf(session.travelerScope);
    const nextScope = TRAVELER_ORDER[(idx + 1) % TRAVELER_ORDER.length] ?? "off";
    const isMortal = summary.player_id !== null && summary.player_id.length > 0;
    void session.updateFrontend({
      ...summary.frontend,
      map_traveler_filter: isMortal
        ? { ...summary.frontend.map_traveler_filter, mortal: nextScope }
        : { ...summary.frontend.map_traveler_filter, observer: nextScope },
    });
  };

  const handleOpenCharacter = (): void => {
    if (fullScreenState.wikiSuspendedFull) {
      dispatchFullScreen({ type: "dismiss_suspended_for_window", windowKind: "character" });
    }
    dispatchWindow({ type: "push", kind: "character", title: "Character" });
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
      devStripOpen={devMode}
    >
    <main className="ttd-shell" data-theme="rosewood" data-locale={activeLocale}>
      <div ref={stageRef} className="ttd-stage" data-testid="webgl-stage" />
      <MapFloatingLabels labels={showNames ? mapLabels : []} />

      <TopHudBar
        transport={session.transport}
        summary={summary}
        player={playerView}
        realmSpecs={realmSpecs}
        activeLens={activeLens}
        locale={activeLocale}
        statusMessage={session.statusMessage}
        busy={session.busy}
        canImport={session.canImport}
        devMode={devMode}
        outlinerOpen={outlinerOpen}
        ledgerOpen={ledgerOpen}
        l10n={l10n}
        musicWidget={
          musicDirector !== null ? (
            <MusicPlayerWidget
              director={musicDirector}
              engine={audioEngine}
              l10n={l10n}
              locale={activeLocale}
              initialVolumePct={settings.audio_music}
              compact
            />
          ) : undefined
        }
        onToggleOutliner={() => setOutlinerOpen((prev) => !prev)}
        onToggleLedger={() => setLedgerOpen((prev) => !prev)}
        onCycleLens={handleCycleLens}
        onImportY200={() => void session.importY200()}
        onOpenSettings={() => setSettingsOpen(true)}
        onOpenGameMenu={() => session.openOverlay("game_menu")}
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
            const isMortal = summary.player_id !== null && summary.player_id.length > 0;
            void session.updateFrontend({
              ...summary.frontend,
              map_traveler_filter: isMortal
                ? { ...summary.frontend.map_traveler_filter, mortal: scope }
                : { ...summary.frontend.map_traveler_filter, observer: scope },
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
            top: devMode ? 90 : 60,
            left: "50%",
            transform: "translateX(-50%)",
            maxWidth: 420,
            padding: "6px 10px",
            backgroundColor: "var(--ttd-crimson-lacquer)",
            border: "1px solid var(--ttd-brass-bright)",
            borderRadius: 4,
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-compact)",
            zIndex: 35,
          }}
        >
          {session.errorMessage}
        </div>
      )}

      <ProvinceLedgerPanel
        open={ledgerOpen}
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
        onClose={() => setLedgerOpen(false)}
      />

      <OutlinerPanel
        open={outlinerOpen}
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
        onClose={() => setOutlinerOpen(false)}
      />

      <PlayerPortraitDock
        player={playerView}
        locale={activeLocale}
        onOpenCharacter={handleOpenCharacter}
      />

      <MapBottomBar
        activeLens={activeLens}
        travelerScope={session.travelerScope}
        showBorders={showBorders}
        showNames={showNames}
        lensMenuOpen={lensMenuOpen}
        disabled={session.busy || summary === null}
        locale={activeLocale}
        onSelectLens={handleSelectLens}
        onToggleLensMenu={() => setLensMenuOpen((prev) => !prev)}
        onCycleTravelers={handleCycleTravelers}
        onToggleBorders={() => setShowBorders((prev) => !prev)}
        onToggleNames={() => setShowNames((prev) => !prev)}
        onRegionView={() => {
          if (mapSnapshot?.player_tile !== null && mapSnapshot?.player_tile !== undefined) {
            mapHostRef.current?.focusTile(mapSnapshot.player_tile, 10);
            return;
          }
          mapHostRef.current?.zoomIn();
        }}
        onZoomIn={() => mapHostRef.current?.zoomIn()}
        onZoomOut={() => mapHostRef.current?.zoomOut()}
        onResetView={() => mapHostRef.current?.resetView()}
      />

      <TurnControls
        running={observerRunning}
        speed={activeSpeed}
        focus={turnFocus}
        busy={session.busy}
        hoverLabel={hoverLabel}
        locale={activeLocale}
        l10n={l10n}
        onChangeFocus={setTurnFocus}
        onNextSeason={() => void handleNextSeason()}
        onToggleRunning={() => setObserverRunning((prev) => !prev)}
        onSelectSpeed={(speed) => {
          if (summary !== null) {
            void session.updateFrontend({ ...summary.frontend, observer_last_run_speed: speed });
          }
        }}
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

      <HudOverlaysMount
        locale={activeLocale}
        devMode={devMode}
        busy={session.busy}
        reducedMotion={settings.reduced_motion}
        revision={session.revision}
        summary={summary ?? null}
        player={playerView}
        errorMessage={session.errorMessage}
        observerRunning={observerRunning}
        activeSpeed={activeSpeed}
        hasActiveOverlay={settingsOpen || fullScreenState.visible || session.activeOverlays.length > 0}
        onSetObserverRunning={setObserverRunning}
        onSelectSpeed={(speed) => {
          if (summary !== null) {
            void session.updateFrontend({ ...summary.frontend, observer_last_run_speed: speed });
          }
        }}
        onNextSeason={() => void handleNextSeason()}
        onOpenOverlay={session.openOverlay}
        onOpenWindow={(kind, subject = "", title) => {
          dispatchWindow({ type: "push", kind, subject, title: title ?? kind });
        }}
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
