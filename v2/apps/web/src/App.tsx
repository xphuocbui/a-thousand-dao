import { useCallback, useEffect, useMemo, useReducer, useRef, useState } from "react";
import type { ProvinceRow, TooltipView, WireReply } from "@ttd/bridge-types";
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
import { useObserverAutoAdvance } from "./ui/hud/use_observer_loop.js";
import { useShellHotkeys } from "./ui/hud/use_shell_hotkeys.js";
import { applyAudioVolumes, useShellMedia } from "./ui/hud/use_shell_media.js";
import {
  makePlaceholderTip,
  numericProvId,
  useWorldSession,
} from "./ui/hud/use_world_session.js";
import { OUTLINER_PINS_MAX, OutlinerPanel } from "./ui/outliner/OutlinerPanel.js";
import { partialSettingsPatch } from "./ui/settings/settings_helpers.js";
import { SettingsModal } from "./ui/settings/SettingsModal.js";
import {
  createFullScreenHostState,
  fullScreenHostReducer,
  isFullScreenLocked,
} from "./ui/shell/full_screen_host.js";
import { fetchWindowView, navigateToWindow } from "./ui/components/window_runtime.js";
import {
  emitShellToast,
  observeMapBottomBarMargin,
  readOsReducedMotion,
  resolveRegionFocusTile,
  startDesktopSteamRuntime,
  subscribeOsReducedMotion,
  toggleFrontendPin,
} from "./ui/shell/app_shell_helpers.js";
import { readOpfsSlot, saveNamedSlotFromHost } from "./ui/overlays/game_menu_storage.js";
import { normalizeLensId } from "./render/map/map_palettes.js";
import { trUiText, type SupportedUiLocale } from "./l10n/index.js";
import { withUpdatedTravelerScope } from "./ui/hud/world_session_types.js";
import { closeAllWindowTooltips, configureWindowTooltipChain } from "./ui/components/WindowTooltipPortal.js";
import { ShellWindowHosts } from "./ui/shell/ShellWindowHosts.js";
import { createWindowHostState, windowHostReducer } from "./ui/shell/window_host.js";
import { TooltipLayer, type TooltipAnchor } from "./ui/tooltip/TooltipLayer.js";
import { TooltipChain } from "./ui/tooltip/tooltip_chain.js";
import { TRAVELER_ORDER } from "./ui/shell/shell_host_helpers.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  resolveCharacterPortraitUrl,
  type PortraitManifest,
} from "./ui/windows/character/portrait_resolver.js";
import { TurnControls } from "./ui/turn/TurnControls.js";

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

  const devMode = useMemo(() => typeof window !== "undefined" && new URLSearchParams(window.location.search).get("dev") === "1", []);
  const session = useWorldSession();
  const { settings, activeLocale, summary, activeLens, activeSpeed, mapSnapshot, provinces, playerView, realmSpecs } = session;
  const { l10n, audioEngine, musicDirector, localeVersion } = useShellMedia(activeLocale, summary, playerView);
  const tooltipReqSeqRef = useRef(0);
  const wikiNavGenRef = useRef(0);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [osReducedMotion, setOsReducedMotion] = useState(readOsReducedMotion);
  const effectiveReducedMotion = settings.reduced_motion || osReducedMotion;
  const [lensMenuOpen, setLensMenuOpen] = useState(false);
  const [outlinerOpen, setOutlinerOpen] = useState(true);
  const [ledgerOpen, setLedgerOpen] = useState(devMode);
  const [showBorders, setShowBorders] = useState(true);
  const [showNames, setShowNames] = useState(false);
  const [turnFocus, setTurnFocus] = useState("cultivate");
  const [observerRunning, setObserverRunning] = useState(false);
  const [observerModeActive, setObserverModeActive] = useState(false);
  const [hoverLabel, setHoverLabel] = useState("");
  const [mapLabels, setMapLabels] = useState<readonly MapFloatingLabel[]>([]);
  const [selectedProv, setSelectedProv] = useState<{ id: number; name: string }>({ id: 0, name: "" });
  const [tooltipVersion, setTooltipVersion] = useState(0);
  const [tooltipAnchor, setTooltipAnchor] = useState<TooltipAnchor>({ x: 360, y: 120 });
  const [windowState, dispatchWindow] = useReducer(windowHostReducer, undefined, createWindowHostState);
  const [fullScreenState, dispatchFullScreen] = useReducer(fullScreenHostReducer, undefined, createFullScreenHostState);
  const bumpTooltip = useCallback(() => setTooltipVersion(tooltipChainRef.current.version), []);
  const loadTooltip = useCallback(
    async (key: string): Promise<TooltipView | null> =>
      session.fetchTooltipDetail(key, () => {
        const cached = session.getCachedTooltip(key);
        if (cached !== null) {
          tooltipChainRef.current.updateLevelContent(key, cached);
          if (pointerHitRef.current.source === key) {
            pointerHitRef.current = { ...pointerHitRef.current, content: cached };
          }
        }
        bumpTooltip();
      }),
    [bumpTooltip, session.fetchTooltipDetail, session.getCachedTooltip],
  );
  useEffect(() => subscribeOsReducedMotion(setOsReducedMotion), []);
  useEffect(() => {
    if (typeof document !== "undefined") {
      document.documentElement.dataset.theme = "rosewood";
      document.documentElement.dataset.colorblind = settings.colorblind ? "true" : "false";
      document.documentElement.dataset.reducedMotion = effectiveReducedMotion ? "true" : "false";
      document.documentElement.lang =
        activeLocale === "zh_CN" ? "zh-CN" : activeLocale === "vi" ? "vi" : "en";
      document.title =
        activeLocale === "vi"
          ? "Vạn Đạo Trường Sinh"
          : activeLocale === "zh_CN"
            ? "万道长生"
            : "Ten Thousand Daos";
    }
    applyAudioVolumes(audioEngine, { Master: settings.audio_master, Music: settings.audio_music, Ambience: settings.audio_ambience, SFX: settings.audio_sfx, UI: settings.audio_ui }, settings.audio_mute);
    tooltipChainRef.current.configure(settings);
    configureWindowTooltipChain(settings);
  }, [activeLocale, audioEngine, effectiveReducedMotion, settings]);
  useEffect(() => {
    if (session.worldResetNonce > 0) {
      tooltipReqSeqRef.current += 1;
      tooltipChainRef.current.closeAll();
      closeAllWindowTooltips();
      pointerHitRef.current = { level: -1, word: "", source: "", content: null };
      bumpTooltip();
      setSelectedProv({ id: 0, name: "" });
      setHoverLabel("");
      setLensMenuOpen(false);
      mapHostRef.current?.resetWorldEffects();
      dispatchWindow({ type: "reset" });
      dispatchFullScreen({ type: "reset" });
      setObserverRunning(false);
    }
  }, [bumpTooltip, session.worldResetNonce]);

  const initialMapSyncRef = useRef({ reducedMotion: effectiveReducedMotion, colorblind: settings.colorblind, locale: activeLocale, mapSnapshot });
  initialMapSyncRef.current = { reducedMotion: effectiveReducedMotion, colorblind: settings.colorblind, locale: activeLocale, mapSnapshot };
  const latestRef = useRef({ getCachedTooltip: session.getCachedTooltip, loadTooltip, bumpTooltip });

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
            const cached = latestRef.current.getCachedTooltip(key);
            if (!tooltipChainRef.current.isLocked()) {
              setTooltipAnchor({ x: ev.screenX, y: ev.screenY });
            }
            pointerHitRef.current = {
              level: -1,
              word: "",
              source: key,
              content: cached ?? makePlaceholderTip(key),
            };
            if (cached === null) {
              void latestRef.current.loadTooltip(key);
            }
          }
        },
        onProvinceClick: (ev) => {
          const consumed = tooltipChainRef.current.click(0, pointerHitRef.current, true);
          latestRef.current.bumpTooltip();
          if (consumed || ev.provinceId <= 0) return;
          const key = `v${ev.provinceId}`;
          setSelectedProv({ id: ev.provinceId, name: ev.name });
          setTooltipAnchor({ x: ev.screenX, y: ev.screenY });
          const reqSeq = ++tooltipReqSeqRef.current;
          void latestRef.current.loadTooltip(key).then((tip) => {
            if (tip !== null && reqSeq === tooltipReqSeqRef.current) {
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
    // Apply initial accessibility settings, locale & snapshot immediately after mount (`RC608-P1-17`, `IC-M4-01`).
    handle.setReducedMotion(initialMapSyncRef.current.reducedMotion);
    handle.setColorblind(initialMapSyncRef.current.colorblind);
    handle.setLocale(initialMapSyncRef.current.locale);
    if (initialMapSyncRef.current.mapSnapshot !== null) {
      handle.setSnapshot(initialMapSyncRef.current.mapSnapshot);
    }
    return () => {
      handle.dispose();
      mapHostRef.current = null;
    };
  }, []);

  useEffect(() => {
    mapHostRef.current?.setReducedMotion(effectiveReducedMotion);
    mapHostRef.current?.setColorblind(settings.colorblind);
  }, [effectiveReducedMotion, settings.colorblind]);
  useEffect(() => { mapHostRef.current?.setLocale(activeLocale); }, [activeLocale]);
  useEffect(() => { mapHostRef.current?.setSnapshot(mapSnapshot); }, [mapSnapshot]);
  // Pause map loop whenever ANY full-screen route is visible so `FightScreen`/`DaoDoScreen` own `WebGLHost` (`RC8A-P1-03`).
  useEffect(() => { mapHostRef.current?.setLoopPaused(fullScreenState.visible); }, [fullScreenState.visible]);
  useEffect(() => observeMapBottomBarMargin((px) => mapHostRef.current?.setBottomSafeMargin(px)), []);
  useEffect(
    () =>
      startDesktopSteamRuntime({
        onOverlayActive: () => setObserverRunning(false),
        getAchievements: () =>
          fetchWindowView<Extract<WireReply, { kind: "codex_state" }>>({ kind: "codex_state" })
            .then((v) => v.achievements)
            .catch(() => []),
      }),
    [],
  );
  useEffect(() => { mapHostRef.current?.setBordersVisible(showBorders); }, [showBorders]);
  useEffect(() => { mapHostRef.current?.setTravelersVisible(session.travelerScope !== "off"); }, [session.travelerScope]);

  const [portraitManifest, setPortraitManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());
  useEffect(() => {
    if (portraitManifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => { if (!cancelled && loaded !== null) setPortraitManifest(loaded); });
    return () => { cancelled = true; };
  }, [portraitManifest]);
  const hideMortalVitals =
    observerModeActive ||
    (fullScreenState.visible && fullScreenState.active?.kind === "succession" && fullScreenState.active.postDeathSuccession);
  const playerPortraitUrl = useMemo(
    () => (playerView !== null && !hideMortalVitals ? resolveCharacterPortraitUrl(playerView, portraitManifest) : null),
    [hideMortalVitals, playerView, portraitManifest],
  );
  useEffect(() => { mapHostRef.current?.setNamesVisible(showNames); }, [showNames]);
  useEffect(() => { mapHostRef.current?.setPlayerPortraitUrl(playerPortraitUrl); }, [playerPortraitUrl]);

  useEffect(() => {
    const onOpenSettings = (): void => setSettingsOpen(true);
    window.addEventListener("ttd:open-settings", onOpenSettings);
    return () => window.removeEventListener("ttd:open-settings", onOpenSettings);
  }, []);

  const busyRef = useRef(session.busy);
  busyRef.current = session.busy;
  const worldLoaded = (summary?.living_count ?? 0) > 0;
  const hasBlockingOverlay =
    settingsOpen ||
    fullScreenState.visible ||
    session.activeOverlays.some((o) => o.id !== "map_context");
  const canAutoAdvanceRef = useRef(false);
  canAutoAdvanceRef.current =
    worldLoaded &&
    !session.busy &&
    !settingsOpen &&
    !lensMenuOpen &&
    !fullScreenState.visible &&
    session.activeOverlays.length === 0;

  const uiLocale: SupportedUiLocale =
    activeLocale === "vi" || activeLocale === "zh_CN" || activeLocale === "en_PSEUDO"
      ? activeLocale
      : "en";

  const handleNextSeason = useCallback(
    async (observerOnly?: boolean): Promise<"ok" | "busy" | "stopped"> => {
      tooltipChainRef.current.closeAll();
      closeAllWindowTooltips();
      bumpTooltip();
      const result = await session.advanceSeason({
        ...(observerOnly !== undefined ? { observerOnly } : {}),
        focusVerb: turnFocus,
      });
      if (result === "stopped") setObserverRunning(false);
      return result;
    },
    [bumpTooltip, session.advanceSeason, turnFocus],
  );

  useObserverAutoAdvance({
    observerRunning,
    activeSpeed,
    busyRef,
    canAutoAdvanceRef,
    onNextSeason: handleNextSeason,
  });

  const handleQuickSave = useCallback(() => {
    if (!worldLoaded || session.busy) return;
    void saveNamedSlotFromHost(
      (sid, lbl) => session.postCommand({ kind: "save_to_slot", slot_id: sid, label: lbl }) as Promise<{ kind: string; ttd2_base64?: string }>,
      "quicksave", "Quicksave", summary?.year ?? 0, summary?.season ?? 0,
    ).then((ok) => emitShellToast(ok ? trUiText(uiLocale, "Quicksaved.", "Đã lưu nhanh.", "已快速保存。", l10n) : trUiText(uiLocale, "Quicksave failed.", "Lưu nhanh thất bại.", "快速保存失败。", l10n), ok ? "notice" : "warning"));
  }, [l10n, session, summary?.season, summary?.year, uiLocale, worldLoaded]);

  const handleQuickLoad = useCallback(() => {
    if (session.busy) return;
    void readOpfsSlot("quicksave").then(async (b64) => {
      const reply = b64 !== null ? await session.postCommand({ kind: "load_ttd2", base64_bytes: b64 }) : await session.postCommand({ kind: "load_from_slot", slot_id: "quicksave" });
      const ok = reply.kind === "world_summary";
      emitShellToast(ok ? trUiText(uiLocale, "Quickloaded.", "Đã tải nhanh.", "已快速读取。", l10n) : trUiText(uiLocale, "No quicksave found.", "Chưa có bản lưu nhanh.", "未找到快速存档。", l10n), ok ? "notice" : "warning");
    });
  }, [l10n, session, uiLocale]);

  useShellHotkeys({
    tooltipChainRef, tooltipReqSeqRef, wikiNavGenRef, activeOverlays: session.activeOverlays, settingsOpen, lensMenuOpen, observerRunning,
    observerMode: observerModeActive, letterHotkeys: settings.letter_hotkeys, selectedProvId: selectedProv.id, windowState, fullScreenState,
    dispatchWindow, dispatchFullScreen, closeOverlay: session.closeOverlay, openOverlay: session.openOverlay,
    setSettingsOpen, setLensMenuOpen, setObserverRunning, loadTooltip, bumpTooltip,
    onQuickSave: handleQuickSave, onQuickLoad: handleQuickLoad, onEndTurn: () => { if (worldLoaded && !session.busy) void handleNextSeason(); },
  });

  const handleTogglePin = (pinId: string): void => {
    if (summary === null) return;
    const { next, capped } = toggleFrontendPin(summary.frontend, pinId);
    if (capped) {
      session.setStatusMessage(trUiText(uiLocale, `Pin limit reached (${OUTLINER_PINS_MAX}/${OUTLINER_PINS_MAX}).`, `Đã đạt giới hạn ghim (${OUTLINER_PINS_MAX}/${OUTLINER_PINS_MAX}).`, `固定上限已满 (${OUTLINER_PINS_MAX}/${OUTLINER_PINS_MAX})。`, l10n));
      return;
    }
    void session.updateFrontend(next);
  };

  const handleSelectLens = (lensId: string): void => {
    if (summary === null) return;
    setLensMenuOpen(false);
    void session.updateFrontend(
      { ...summary.frontend, observer_map_lens: lensId },
      trUiText(uiLocale, `Lens set to ${lensId}`, `Đã chuyển lớp bản đồ: ${lensId}`, `地图图层已切换：${lensId}`, l10n),
    );
  };

  const handleCycleLens = (): void => {
    if (summary === null) return;
    const normalized = normalizeLensId(activeLens);
    const idx = MAP_LENS_OPTIONS.findIndex((o) => o.id === normalized);
    handleSelectLens(MAP_LENS_OPTIONS[(idx + 1) % MAP_LENS_OPTIONS.length]?.id ?? "sect_realms");
  };

  const handleCycleTravelers = (): void => {
    if (summary === null) return;
    const idx = TRAVELER_ORDER.indexOf(session.travelerScope);
    const nextScope = TRAVELER_ORDER[(idx + 1) % TRAVELER_ORDER.length] ?? "off";
    void session.updateFrontend(withUpdatedTravelerScope(summary, observerModeActive, nextScope));
  };

  const handleOpenCharacter = (): void => {
    if (isFullScreenLocked(fullScreenState)) return;
    navigateToWindow("character");
  };

  const handleSelectProvinceRow = (row: ProvinceRow, x: number, y: number): void => {
    const numId = numericProvId(row.id);
    if (numId > 0) {
      setSelectedProv({ id: numId, name: row.name });
      mapHostRef.current?.setSelectedProvince(numId);
    }
    setTooltipAnchor({ x: Math.min(x + 12, window.innerWidth - 340), y: Math.max(y, 70) });
    const reqSeq = ++tooltipReqSeqRef.current;
    void loadTooltip(row.id).then((tip) => {
      if (tip !== null && reqSeq === tooltipReqSeqRef.current) {
        tooltipChainRef.current.openKeyboard(row.id, tip);
        bumpTooltip();
      }
    });
  };

  return (
    <ShellWindowHosts
      sessionContext={session.contextValue} windowState={windowState} dispatchWindow={dispatchWindow}
      fullScreenState={fullScreenState} dispatchFullScreen={dispatchFullScreen} devStripOpen={devMode}
      observerMode={observerModeActive} outlinerOpen={outlinerOpen} settingsOpen={settingsOpen}
      lensMenuOpen={lensMenuOpen} letterHotkeys={settings.letter_hotkeys}
      selectedProvId={selectedProv.id} busy={session.busy} wikiNavGenRef={wikiNavGenRef}
      onToggleOutliner={() => setOutlinerOpen((prev) => !prev)}
    >
    <main
      className="ttd-shell" data-theme="rosewood" data-locale={activeLocale} data-l10n-ver={localeVersion}
      data-colorblind={settings.colorblind ? "true" : "false"} data-reduced-motion={effectiveReducedMotion ? "true" : "false"}
    >
      <div ref={stageRef} className="ttd-stage" data-testid="webgl-stage" />
      <MapFloatingLabels labels={mapLabels} />

      <TopHudBar
        transport={session.transport} summary={summary} player={playerView} realmSpecs={realmSpecs}
        activeLens={activeLens} locale={activeLocale} statusMessage={session.statusMessage} busy={session.busy}
        canImport={session.canImport} devMode={devMode} outlinerOpen={outlinerOpen} ledgerOpen={ledgerOpen}
        observerMode={observerModeActive} hideVitals={hideMortalVitals} worldResetNonce={session.worldResetNonce} l10n={l10n}
        musicWidget={musicDirector !== null ? <MusicPlayerWidget director={musicDirector} engine={audioEngine} l10n={l10n} locale={activeLocale} initialVolumePct={settings.audio_music} compact onPersistSettings={(p) => void session.patchSettings(partialSettingsPatch({ audio_mute: p.audio_mute ?? null, audio_music: p.audio_music ?? null }))} /> : undefined}
        onToggleOutliner={() => setOutlinerOpen((prev) => !prev)} onToggleLedger={() => setLedgerOpen((prev) => !prev)}
        onCycleLens={handleCycleLens} onImportY200={() => void session.importY200()}
        onOpenSettings={() => setSettingsOpen(true)} onOpenGameMenu={() => session.openOverlay("game_menu")}
      />
      <MapLensPopover
        open={lensMenuOpen} activeLens={activeLens} travelerScope={session.travelerScope}
        disabled={session.busy || summary === null} locale={activeLocale} l10n={l10n} onSelectLens={handleSelectLens}
        onSelectTravelerScope={(scope) => {
          if (summary === null) return;
          void session.updateFrontend(withUpdatedTravelerScope(summary, observerModeActive, scope));
        }}
        onClose={() => setLensMenuOpen(false)}
      />
      <ProvinceLedgerPanel
        open={ledgerOpen} provinces={provinces} provinceOffset={session.provinceOffset} busy={session.busy}
        selectedProvinceId={selectedProv.id} pinnedIds={summary?.frontend.outliner_pins ?? []} l10n={l10n}
        onPage={(delta) => { if (provinces !== null) session.setProvinceOffset(Math.min(Math.max(0, session.provinceOffset + delta), Math.max(0, provinces.total - PROVINCE_PAGE_SIZE))); }}
        onSelectProvince={handleSelectProvinceRow} onTogglePin={handleTogglePin} onClose={() => setLedgerOpen(false)}
      />
      <OutlinerPanel
        open={outlinerOpen} items={mapSnapshot?.outliner_items ?? []} pinnedIds={summary?.frontend.outliner_pins ?? []}
        selectedProvinceId={selectedProv.id} selectedProvinceName={selectedProv.name} busy={session.busy} l10n={l10n}
        onAddPin={(pinId) => { if (summary === null) return; const { next, capped } = toggleFrontendPin(summary.frontend, pinId); if (!capped && !summary.frontend.outliner_pins.includes(pinId)) void session.updateFrontend(next); }}
        onRemovePin={handleTogglePin}
        onJumpTile={(tile, pinId) => { mapHostRef.current?.focusTile(tile, 8); const numId = numericProvId(pinId); if (numId > 0) mapHostRef.current?.setSelectedProvince(numId); }}
        onHoverPin={(pinId, x, y) => {
          if (tooltipChainRef.current.isLocked()) return;
          setTooltipAnchor({ x: x - 330, y });
          const cached = session.getCachedTooltip(pinId);
          pointerHitRef.current = { level: -1, word: "", source: pinId, content: cached ?? makePlaceholderTip(pinId) };
          if (cached === null) void loadTooltip(pinId);
        }}
        onLeavePin={() => {
          if (pointerHitRef.current.level < 0) {
            pointerHitRef.current = { level: -1, word: "", source: "", content: null };
          }
        }}
        onClose={() => setOutlinerOpen(false)}
      />
      <PlayerPortraitDock player={playerView} locale={activeLocale} observerMode={observerModeActive} hideVitals={hideMortalVitals} onOpenCharacter={handleOpenCharacter} />
      <MapBottomBar
        activeLens={activeLens} travelerScope={session.travelerScope} showBorders={showBorders} showNames={showNames}
        lensMenuOpen={lensMenuOpen} disabled={session.busy || summary === null} locale={activeLocale} l10n={l10n}
        onSelectLens={handleSelectLens} onToggleLensMenu={() => setLensMenuOpen((prev) => !prev)} onCycleTravelers={handleCycleTravelers}
        onToggleBorders={() => setShowBorders((prev) => !prev)} onToggleNames={() => setShowNames((prev) => !prev)}
        onRegionView={() => {
          const target = resolveRegionFocusTile(mapSnapshot?.player_tile, mapSnapshot?.outliner_items, selectedProv.id, numericProvId);
          if (target !== null) mapHostRef.current?.focusTile(target, 10);
          else mapHostRef.current?.resetView();
        }}
        onZoomIn={() => mapHostRef.current?.zoomIn()} onZoomOut={() => mapHostRef.current?.zoomOut()} onResetView={() => mapHostRef.current?.resetView()}
      />
      {!observerModeActive && (
        <TurnControls
          running={observerRunning} speed={activeSpeed} focus={turnFocus} busy={session.busy} hoverLabel={hoverLabel}
          locale={activeLocale} l10n={l10n} onChangeFocus={setTurnFocus} onNextSeason={() => void handleNextSeason()}
          onToggleRunning={() => setObserverRunning((prev) => !prev)}
          onSelectSpeed={(speed) => { if (summary !== null) void session.updateFrontend({ ...summary.frontend, observer_last_run_speed: speed }); }}
        />
      )}
      <SettingsModal open={settingsOpen} settings={settings} summary={summary ?? null} audioEngine={audioEngine} l10n={l10n} busy={session.busy} onPatchSettings={(patch) => void session.patchSettings(patch)} onClose={() => setSettingsOpen(false)} />

      <HudOverlaysMount
        locale={activeLocale}
        devMode={devMode}
        busy={session.busy}
        reducedMotion={effectiveReducedMotion}
        revision={session.revision}
        summary={summary ?? null}
        player={playerView}
        errorMessage={session.errorMessage}
        onDismissError={session.clearErrorMessage}
        onUpdateFrontend={session.updateFrontend}
        observerRunning={observerRunning}
        activeSpeed={activeSpeed}
        hasActiveOverlay={hasBlockingOverlay}
        onSetObserverRunning={setObserverRunning}
        onSelectSpeed={(speed) => {
          if (summary !== null) {
            void session.updateFrontend({ ...summary.frontend, observer_last_run_speed: speed });
          }
        }}
        onNextSeason={(obsOnly) =>
          void handleNextSeason(obsOnly ?? (observerModeActive || !(summary?.player_id)))
        }
        onObserverModeChange={(active) => {
          setObserverModeActive(active);
          session.setObserverModeActive(active);
        }}
        onOpenOverlay={session.openOverlay}
        onOpenWindow={(kind, subject = "", section = "") => {
          if (!isFullScreenLocked(fullScreenState)) {
            navigateToWindow(kind, subject, section);
          }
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
            tooltipChainRef.current.closeAll();
            bumpTooltip();
            navigateToWindow("wiki", key);
            session.setStatusMessage(
              trUiText(uiLocale, `Wiki: ${key}`, `Bách khoa: ${key}`, `百科：${key}`, l10n),
            );
          }
        }}
        onLevelClick={(level, button) => {
          tooltipChainRef.current.click(button, { level }, false);
          bumpTooltip();
        }}
        onCloseTop={() => {
          tooltipChainRef.current.closeTop();
          if (!tooltipChainRef.current.isOpen()) pointerHitRef.current = { level: -1, word: "", source: "", content: null };
          bumpTooltip();
        }}
        onCloseAll={() => {
          tooltipChainRef.current.closeAll();
          pointerHitRef.current = { level: -1, word: "", source: "", content: null };
          bumpTooltip();
        }}
        onOpenWiki={(slug) => {
          tooltipChainRef.current.closeAll();
          pointerHitRef.current = { level: -1, word: "", source: "", content: null };
          bumpTooltip();
          navigateToWindow("wiki", slug);
          session.setStatusMessage(
            trUiText(uiLocale, `Wiki: ${slug}`, `Bách khoa: ${slug}`, `百科：${slug}`, l10n),
          );
        }}
      />
    </main>
    </ShellWindowHosts>
  );
}
