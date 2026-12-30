import { useCallback, useEffect, useMemo, useReducer, useRef, useState } from "react";
import type { ProvinceRow, TooltipView, WireReply } from "@ttd/bridge-types";
import "./ui/hud/hud_chrome.css";
import { MusicPlayerWidget } from "./audio/index.js";
import { mountMapHost, type MapHostHandle } from "./render/map/map_host.js";
import type { MapFloatingLabel } from "./render/map/map_labels.js";
import { MapBottomBar } from "./ui/hud/MapBottomBar.js";
import { MapActionBubbles } from "./ui/hud/MapActionBubbles.js";
import { MapFloatingLabels } from "./ui/hud/MapFloatingLabels.js";
import { MAP_LENS_OPTIONS, MapLensPopover } from "./ui/hud/MapLensPopover.js";
import { PlayerPortraitDock } from "./ui/hud/PlayerPortraitDock.js";
import { RightRailStack } from "./ui/hud/RightRailStack.js";
import { TravelerClusterPopover } from "./ui/hud/TravelerClusterPopover.js";
import { HudOverlaysMount } from "./ui/overlays/HudOverlaysMount.js";
import { PROVINCE_PAGE_SIZE, ProvinceLedgerPanel } from "./ui/hud/ProvinceLedgerPanel.js";
import { TopHudBar } from "./ui/hud/TopHudBar.js";
import { useObserverAutoAdvance } from "./ui/hud/use_observer_loop.js";
import { useShellHotkeys } from "./ui/hud/use_shell_hotkeys.js";
import { applyAudioVolumes, useShellMedia } from "./ui/hud/use_shell_media.js";
import { makePlaceholderTip, numericProvId, useWorldSession } from "./ui/hud/use_world_session.js";
import { countRemainingFirstSteps } from "./ui/hud/hud_layout_math.js";
import type { FirstStepId } from "./ui/outliner/FirstStepsCard.js";
import { OUTLINER_PINS_MAX } from "./ui/outliner/OutlinerPanel.js";
import { bindShellMapEvents } from "./ui/shell/shell_event_bus.js";
import { partialSettingsPatch } from "./ui/settings/settings_helpers.js";
import { SettingsModal } from "./ui/settings/SettingsModal.js";
import { createFullScreenHostState, fullScreenHostReducer, isFullScreenLocked } from "./ui/shell/full_screen_host.js";
import { hasBlockingOverlay as hasBlockingOverlayIds } from "./ui/shell/overlay_registry.js";
import { fetchWindowView, navigateToWindow } from "./ui/components/window_runtime.js";
import {
  extractUnlockedAchievementIds, observeMapBottomBarMargin, readOsReducedMotion,
  resolveRegionFocusTile, runExclusive, runQuickLoadFlow, runQuickSaveFlow, startDesktopSteamRuntime,
  subscribeOsReducedMotion, toggleFrontendPin,
} from "./ui/shell/app_shell_helpers.js";
import { readOpfsSlot, saveNamedSlotFromHost } from "./ui/overlays/game_menu_storage.js";
import { normalizeLensId } from "./render/map/map_palettes.js";
import { trUiText, type SupportedUiLocale } from "./l10n/index.js";
import { withUpdatedTravelerScope } from "./ui/hud/world_session_types.js";
import { closeAllWindowTooltips, configureWindowTooltipChain } from "./ui/components/WindowTooltipPortal.js";
import { ShellWindowHosts } from "./ui/shell/ShellWindowHosts.js";
import { resolveMapClickAction } from "./ui/shell/map_click_router.js";
import {
  INITIAL_STAGED_FOCUS, computePlayerActionBubbleContext, normalizeStagedFocusDetail,
  resolveShellMapHover, routeMapActionBubbleClick, type ClusterPopoverState, type StagedFocusState,
} from "./ui/shell/app_hud_wiring.js";
import { computePanelDrawerWidthPx, UI_COMPACT_WIDTH } from "./ui/shell/ui_windows_config.js";
import { createWindowHostState, currentWindowEntry, windowHostReducer } from "./ui/shell/window_host.js";
import { TooltipLayer, type TooltipAnchor } from "./ui/tooltip/TooltipLayer.js";
import { TooltipChain, notifyTooltipChainActivated } from "./ui/tooltip/tooltip_chain.js";
import { useTooltipChainBridge, type TooltipPointerState } from "./ui/tooltip/use_tooltip_chain_bridge.js";
import { TRAVELER_ORDER } from "./ui/shell/shell_host_helpers.js";
import { resolveCharacterPortraitUrl } from "./ui/windows/character/portrait_resolver.js";
import { usePortraitManifest } from "./ui/windows/character/use_portrait_manifest.js";
import { syncWindowLocaleFromDom } from "./ui/components/window_locale.js";
import { useManagedTimeout } from "./ui/components/use_transient_flag.js";
import { TurnControls } from "./ui/turn/TurnControls.js";
import { DebugConsoleMount } from "./ui/debug/DebugConsoleMount.js";

export function App() {
  const stageRef = useRef<HTMLDivElement | null>(null);
  const mapHostRef = useRef<MapHostHandle | null>(null);
  const tooltipChainRef = useRef<TooltipChain<TooltipView>>(new TooltipChain<TooltipView>());
  const pointerHitRef = useRef<TooltipPointerState>({ level: -1, word: "", source: "", content: null, inSafeTriangle: false });

  const devMode = useMemo(() => typeof window !== "undefined" && new URLSearchParams(window.location.search).get("dev") === "1", []);
  const [ledgerOpen, setLedgerOpen] = useState(devMode);
  const session = useWorldSession({ ledgerOpen });
  const { settings, activeLocale, summary, activeLens, activeSpeed, mapSnapshot, provinces, playerView, realmSpecs } = session;
  const { l10n, audioEngine, musicDirector, localeVersion } = useShellMedia(activeLocale, summary, playerView);
  const tooltipReqSeqRef = useRef(0);
  const wikiNavGenRef = useRef(0);
  const quickLoadInFlightRef = useRef(false);
  const startAbsSeasonRef = useRef<number | null>(null);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [viewportWidth, setViewportWidth] = useState(() => (typeof window !== "undefined" ? window.innerWidth : 1280));
  const [mapBarHeightPx, setMapBarHeightPx] = useState(0);
  const [osReducedMotion, setOsReducedMotion] = useState(readOsReducedMotion);
  const effectiveReducedMotion = settings.reduced_motion || osReducedMotion;
  const [lensMenuOpen, setLensMenuOpen] = useState(false);
  const [outlinerOpen, setOutlinerOpen] = useState(true);
  const [showBorders, setShowBorders] = useState(true);
  const [showNames, setShowNames] = useState(false);
  const [isNearZoom, setIsNearZoom] = useState(false);
  const [stagedFocus, setStagedFocus] = useState<StagedFocusState>(INITIAL_STAGED_FOCUS);
  const [clusterPopover, setClusterPopover] = useState<ClusterPopoverState | null>(null);
  const [observerRunRequested, setObserverRunning] = useState(false);
  const observerModeActive = session.observerModeActive;
  // Mortal play is strictly discrete seasonal turns: auto-advance can only ever run in Observer Mode (`RC24-005`).
  const observerRunning = observerModeActive && observerRunRequested;
  const [hoverLabel, setHoverLabel] = useState("");
  const [mapLabels, setMapLabels] = useState<readonly MapFloatingLabel[]>([]);
  const [selectedProv, setSelectedProv] = useState<{ id: number; name: string }>({ id: 0, name: "" });
  const [tooltipVersion, setTooltipVersion] = useState(0);
  const [tooltipAnchor, setTooltipAnchor] = useState<TooltipAnchor>({ x: 360, y: 120 });
  const [seenNewsCount, setSeenNewsCount] = useState<number | null>(null);
  const [windowState, dispatchWindow] = useReducer(windowHostReducer, undefined, createWindowHostState);
  const [fullScreenState, dispatchFullScreen] = useReducer(fullScreenHostReducer, undefined, createFullScreenHostState);
  const bumpTooltip = useCallback(() => setTooltipVersion(tooltipChainRef.current.version), []);
  useTooltipChainBridge("map", tooltipChainRef, pointerHitRef, bumpTooltip);
  const loadTooltip = useCallback(async (key: string): Promise<TooltipView | null> =>
    session.fetchTooltipDetail(key, () => {
      const cached = session.getCachedTooltip(key);
      if (cached !== null) {
        tooltipChainRef.current.updateLevelContent(key, cached);
        if (pointerHitRef.current.source === key) pointerHitRef.current = { ...pointerHitRef.current, content: cached };
      }
      bumpTooltip();
    }), [bumpTooltip, session.fetchTooltipDetail, session.getCachedTooltip]);
  useEffect(() => subscribeOsReducedMotion(setOsReducedMotion), []);
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setViewportWidth(window.innerWidth);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  useEffect(() => {
    if (typeof document !== "undefined") {
      document.documentElement.dataset.theme = "rosewood";
      document.documentElement.dataset.colorblind = settings.colorblind ? "true" : "false";
      document.documentElement.dataset.reducedMotion = effectiveReducedMotion ? "true" : "false";
      document.documentElement.lang = activeLocale === "zh_CN" ? "zh-CN" : activeLocale === "vi" ? "vi" : "en";
      document.title = activeLocale === "vi" ? "Vạn Đạo Trường Sinh" : activeLocale === "zh_CN" ? "万道长生" : "Ten Thousand Daos";
    }
    applyAudioVolumes(audioEngine, { Master: settings.audio_master, Music: settings.audio_music, Ambience: settings.audio_ambience, SFX: settings.audio_sfx, UI: settings.audio_ui }, settings.audio_mute);
    tooltipChainRef.current.configure(settings);
    configureWindowTooltipChain(settings);
  }, [activeLocale, audioEngine, effectiveReducedMotion, settings]);
  useEffect(() => {
    if (typeof document === "undefined") return undefined;
    document.documentElement.dataset.observerMode = observerModeActive ? "true" : "false";
    return () => { document.documentElement.dataset.observerMode = "false"; };
  }, [observerModeActive]);
  useEffect(() => {
    if (session.worldResetNonce <= 0) return;
    startAbsSeasonRef.current = null; setSeenNewsCount(null); tooltipReqSeqRef.current += 1;
    tooltipChainRef.current.closeAll(); closeAllWindowTooltips();
    pointerHitRef.current = { level: -1, word: "", source: "", content: null }; bumpTooltip();
    setSelectedProv({ id: 0, name: "" }); setHoverLabel(""); setLensMenuOpen(false);
    setClusterPopover(null); setStagedFocus(INITIAL_STAGED_FOCUS); session.closeOverlay("map_context");
    mapHostRef.current?.resetWorldEffects(); dispatchWindow({ type: "reset" }); dispatchFullScreen({ type: "reset" }); setObserverRunning(false);
  }, [bumpTooltip, session.closeOverlay, session.worldResetNonce]);

  const initialMapSyncRef = useRef({ reducedMotion: effectiveReducedMotion, colorblind: settings.colorblind, locale: activeLocale, mapSnapshot });
  initialMapSyncRef.current = { reducedMotion: effectiveReducedMotion, colorblind: settings.colorblind, locale: activeLocale, mapSnapshot };
  const latestRef = useRef({ getCachedTooltip: session.getCachedTooltip, loadTooltip, bumpTooltip, observerModeActive, mapSnapshot, activeLens, activeLocale, fullScreenLocked: false });

  useEffect(() => {
    latestRef.current = { getCachedTooltip: session.getCachedTooltip, loadTooltip, bumpTooltip, observerModeActive, mapSnapshot, activeLens, activeLocale, fullScreenLocked: isFullScreenLocked(fullScreenState) };
    tooltipChainRef.current.resolve = (key: string) => {
      const cached = session.getCachedTooltip(key);
      if (cached !== null) return cached;
      void loadTooltip(key);
      return makePlaceholderTip(key);
    };
  }, [activeLens, activeLocale, bumpTooltip, fullScreenState, loadTooltip, mapSnapshot, observerModeActive, session.getCachedTooltip]);

  const mapContextOpen = session.activeOverlays.some((o) => o.id === "map_context");
  const mapContextOpenRef = useRef(mapContextOpen);
  mapContextOpenRef.current = mapContextOpen;
  useEffect(() => {
    if (!mapContextOpen) return;
    pointerHitRef.current = { level: -1, word: "", source: "", content: null };
    tooltipChainRef.current.closeAll();
    bumpTooltip();
  }, [bumpTooltip, mapContextOpen]);

  useEffect(() => {
    let lastMs = performance.now();
    const timer = window.setInterval(() => {
      const nowMs = performance.now();
      const dt = Math.min(0.2, Math.max(0.01, (nowMs - lastMs) / 1000));
      lastMs = nowMs;
      if (mapContextOpenRef.current) return;
      const chain = tooltipChainRef.current;
      const wasOpen = chain.isOpen();
      const prevVer = chain.version;
      chain.advance(dt, pointerHitRef.current);
      if (!wasOpen && chain.isOpen()) notifyTooltipChainActivated("map");
      if (chain.version !== prevVer) setTooltipVersion(chain.version);
    }, 50);
    return () => window.clearInterval(timer);
  }, []);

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
            if (pointerHitRef.current.level < 0) pointerHitRef.current = { level: -1, word: "", source: "", content: null };
            return;
          }
          const hovered = resolveShellMapHover({
            ev, lens: latestRef.current.activeLens, pxPerTile: mapHostRef.current?.mapScene.info().pxPerTile,
            snapshot: latestRef.current.mapSnapshot, locale: latestRef.current.activeLocale,
            getCachedTooltip: latestRef.current.getCachedTooltip,
          });
          setHoverLabel(hovered.label);
          if (mapContextOpenRef.current) return;
          if (pointerHitRef.current.level < 0 && hovered.key !== null) {
            if (!tooltipChainRef.current.isLocked()) setTooltipAnchor({ x: ev.screenX, y: ev.screenY });
            pointerHitRef.current = { level: -1, word: "", source: hovered.key, content: hovered.tip ?? makePlaceholderTip(hovered.key) };
            if (!hovered.synthetic && hovered.tip === null) void latestRef.current.loadTooltip(hovered.key);
          }
        },
        onProvinceClick: (ev) => {
          const consumed = tooltipChainRef.current.click(0, pointerHitRef.current, true);
          latestRef.current.bumpTooltip();
          if (consumed) return;
          const snap = latestRef.current.mapSnapshot;
          const action = resolveMapClickAction(ev, { observerMode: latestRef.current.observerModeActive, playerTile: snap?.player_tile ?? null, abodeTile: snap?.abode_tile ?? null, pxPerTile: mapHostRef.current?.mapScene.info().pxPerTile });
          if (action === null) return;
          tooltipChainRef.current.closeAll();
          latestRef.current.bumpTooltip();
          if (ev.provinceId > 0) setSelectedProv({ id: ev.provinceId, name: ev.name });
          if (latestRef.current.fullScreenLocked) return;
          if (action.kind === "traveler_cluster") {
            setClusterPopover({ cluster: action.traveler, x: action.screenX, y: action.screenY });
            return;
          }
          setClusterPopover(null);
          if (action.kind === "window") {
            if (action.windowKind === "provinces" && ev.provinceId > 0) mapHostRef.current?.setSelectedProvince(ev.provinceId);
            navigateToWindow(action.windowKind, action.subject, action.section);
          } else {
            navigateToWindow("places_panel", action.subject, "");
          }
        },
        onNavigationStarted: () => {
          if (tooltipChainRef.current.isOpen()) { tooltipChainRef.current.closeAll(); latestRef.current.bumpTooltip(); }
          setClusterPopover(null);
          setIsNearZoom((mapHostRef.current?.mapScene.info().pxPerTile ?? 0) >= 6.0);
        },
        onLabelsUpdate: (labels) => setMapLabels(labels),
      },
      forceSpike,
    );
    mapHostRef.current = handle;
    handle.setReducedMotion(initialMapSyncRef.current.reducedMotion);
    handle.setColorblind(initialMapSyncRef.current.colorblind);
    handle.setLocale(initialMapSyncRef.current.locale);
    if (initialMapSyncRef.current.mapSnapshot !== null) handle.setSnapshot(initialMapSyncRef.current.mapSnapshot);
    return () => {
      handle.dispose();
      mapHostRef.current = null;
    };
  }, []);

  useEffect(() => { mapHostRef.current?.setReducedMotion(effectiveReducedMotion); mapHostRef.current?.setColorblind(settings.colorblind); }, [effectiveReducedMotion, settings.colorblind]);
  useEffect(() => { mapHostRef.current?.setLocale(activeLocale); syncWindowLocaleFromDom(); }, [activeLocale]);
  useEffect(() => { mapHostRef.current?.setSnapshot(mapSnapshot); }, [mapSnapshot]);
  useEffect(() => { mapHostRef.current?.setLoopPaused(fullScreenState.visible); if (fullScreenState.visible) setLensMenuOpen(false); }, [fullScreenState.visible]);
  useEffect(() => observeMapBottomBarMargin((px) => mapHostRef.current?.setBottomSafeMargin(px)), []);
  useEffect(() => startDesktopSteamRuntime({
    onOverlayActive: () => setObserverRunning(false),
    getAchievements: () => fetchWindowView<Extract<WireReply, { kind: "codex_state" }>>({ kind: "codex_state" }).then((v) => extractUnlockedAchievementIds(v)).catch(() => []),
  }), []);
  useEffect(() => { if (settings.borders !== undefined) setShowBorders(settings.borders); }, [settings.borders]);
  useEffect(() => { if (settings.outliner_open !== undefined) setOutlinerOpen(settings.outliner_open); }, [settings.outliner_open]);
  useEffect(() => { mapHostRef.current?.setBordersVisible(showBorders); }, [showBorders]);
  useEffect(() => { mapHostRef.current?.setTravelersVisible(session.travelerScope !== "off"); }, [session.travelerScope]);

  const portraitManifest = usePortraitManifest();
  const hideMortalVitals = observerModeActive || (fullScreenState.visible && fullScreenState.active?.kind === "succession" && fullScreenState.active.postDeathSuccession);
  const playerPortraitUrl = useMemo(() => (playerView !== null && !hideMortalVitals ? resolveCharacterPortraitUrl(playerView, portraitManifest) : null), [hideMortalVitals, playerView, portraitManifest]);
  useEffect(() => { mapHostRef.current?.setNamesVisible(showNames); }, [showNames]);
  useEffect(() => { mapHostRef.current?.setPlayerPortraitUrl(playerPortraitUrl); }, [playerPortraitUrl]);
  const shellEventHandlersRef = useRef({ onLens: (_lens: string) => undefined as void, onBorderScrub: (_y: number, _s: number) => undefined as void });
  useEffect(() => {
    const onOpenSettings = (): void => setSettingsOpen(true);
    const onStageFocus = (ev: Event): void => {
      const next = normalizeStagedFocusDetail((ev as CustomEvent<StagedFocusState | undefined>).detail);
      if (next !== null) setStagedFocus(next);
    };
    const offMapEvents = bindShellMapEvents({ onLens: (l) => shellEventHandlersRef.current.onLens(l), onBorderScrub: (y, s) => shellEventHandlersRef.current.onBorderScrub(y, s) });
    window.addEventListener("ttd:open-settings", onOpenSettings);
    window.addEventListener("ttd:stage-turn-focus", onStageFocus);
    return () => { offMapEvents(); window.removeEventListener("ttd:open-settings", onOpenSettings); window.removeEventListener("ttd:stage-turn-focus", onStageFocus); };
  }, []);

  const busyRef = useRef(session.busy); busyRef.current = session.busy;
  const worldLoaded = (summary?.living_count ?? 0) > 0;
  const outlinerVisible = outlinerOpen && worldLoaded && !observerModeActive;
  const activeOverlayIds = session.activeOverlays.map((o) => o.id);
  const hasBlockingOverlay = settingsOpen || fullScreenState.visible || hasBlockingOverlayIds(activeOverlayIds);
  const placesPanelOpen = activeOverlayIds.includes("places_panel");
  const isObserverPeek = observerModeActive && Boolean(summary?.player_id?.trim());
  const canAutoAdvanceRef = useRef(false);
  canAutoAdvanceRef.current = worldLoaded && !session.busy && !isObserverPeek && !settingsOpen && !lensMenuOpen && !fullScreenState.visible && !hasBlockingOverlayIds(activeOverlayIds);
  const uiLocale: SupportedUiLocale = activeLocale === "vi" || activeLocale === "zh_CN" || activeLocale === "en_PSEUDO" ? activeLocale : "en";
  const currentAbsSeason = summary !== null ? summary.year * 4 + summary.season : 0;
  if (worldLoaded && startAbsSeasonRef.current === null) startAbsSeasonRef.current = currentAbsSeason;
  const elapsedSeasons = startAbsSeasonRef.current !== null ? Math.max(0, currentAbsSeason - startAbsSeasonRef.current) : 0;

  const markFirstStepDone = useCallback((stepId: FirstStepId): void => {
    if (summary === null || observerModeActive || summary.frontend.first_steps_done.includes(stepId)) return;
    void session.updateFrontend({ ...summary.frontend, first_steps_done: [...summary.frontend.first_steps_done, stepId] });
  }, [observerModeActive, session.updateFrontend, summary]);
  const activePanelEntry = currentWindowEntry(windowState);
  useEffect(() => { if (!windowState.visible || activePanelEntry?.kind !== "provinces") mapHostRef.current?.setSelectedProvince(0); }, [activePanelEntry?.kind, windowState.visible]);
  useEffect(() => { if (worldLoaded && !observerModeActive && activePanelEntry?.kind === "market") markFirstStepDone("market"); }, [activePanelEntry?.kind, markFirstStepDone, observerModeActive, worldLoaded]);
  useEffect(() => { if (!worldLoaded || summary === null) return; if (seenNewsCount === null || activePanelEntry?.kind === "news") setSeenNewsCount(summary.event_count); }, [activePanelEntry?.kind, seenNewsCount, summary, worldLoaded]);
  useEffect(() => {
    if (!worldLoaded || observerModeActive || !fullScreenState.visible) return;
    if (fullScreenState.active?.kind === "abode") markFirstStepDone("abode");
    else if (fullScreenState.active?.kind === "fight") markFirstStepDone("practice");
  }, [fullScreenState.active?.kind, fullScreenState.visible, markFirstStepDone, observerModeActive, worldLoaded]);
  useEffect(() => { if (worldLoaded && !observerModeActive && elapsedSeasons >= 1) markFirstStepDone("focus"); }, [elapsedSeasons, markFirstStepDone, observerModeActive, worldLoaded]);

  const handleNextSeason = useCallback(async (observerOnly?: boolean): Promise<"ok" | "busy" | "stopped"> => {
    tooltipChainRef.current.closeAll(); closeAllWindowTooltips(); bumpTooltip();
    const talismanList = stagedFocus.travelTalismans ? Object.entries(stagedFocus.travelTalismans).filter(([, on]) => on).map(([k]) => k) : null;
    if (!observerOnly && stagedFocus.focusId === "travel" && stagedFocus.targetId !== null) {
      await session.postCommand({ kind: "run_turn_verb", verb: { kind: "travel" }, count: Math.max(1, stagedFocus.seasons), target_id: stagedFocus.targetId, route_posture: stagedFocus.routePosture ?? null, travel_talismans: talismanList });
      setStagedFocus(INITIAL_STAGED_FOCUS); return "ok";
    }
    if (!observerOnly && stagedFocus.seasons > 1 && (stagedFocus.focusId === "closed_door" || stagedFocus.focusId === "cultivate" || stagedFocus.focusId === "explore" || stagedFocus.focusId === "mission" || stagedFocus.focusId === "draw_talisman" || stagedFocus.focusId === "retreat_until_ripe")) {
      await session.postCommand({ kind: "run_turn_verb", verb: { kind: stagedFocus.focusId }, count: Math.max(1, stagedFocus.seasons), target_id: null });
      setStagedFocus(INITIAL_STAGED_FOCUS); return "ok";
    }
    const result = await session.advanceSeason({ ...(observerOnly !== undefined ? { observerOnly } : {}), focusVerb: stagedFocus.focusId });
    if (result === "stopped") setObserverRunning(false);
    return result;
  }, [bumpTooltip, session, stagedFocus.focusId, stagedFocus.routePosture, stagedFocus.seasons, stagedFocus.targetId, stagedFocus.travelTalismans]);
  useObserverAutoAdvance({ observerRunning, activeSpeed, busyRef, canAutoAdvanceRef, onNextSeason: handleNextSeason });

  const handleQuickSave = useCallback(() => {
    if (!worldLoaded || session.busy) return;
    runQuickSaveFlow({
      saveSlot: async () => {
        const seed = await fetchWindowView<Extract<WireReply, { kind: "save_slots" }>>({ kind: "save_slots" }).then((s) => s.active_seed).catch(() => "0");
        return saveNamedSlotFromHost(
          (sid, lbl) => session.postCommand({ kind: "save_to_slot", slot_id: sid, label: lbl }) as Promise<{ kind: string; ttd2_base64?: string }>,
          "quicksave", "Quicksave", summary?.year ?? 0, summary?.season ?? 0, seed,
          (sid) => session.postCommand({ kind: "delete_save_slot", slot_id: sid }),
        );
      },
      okLabel: trUiText(uiLocale, "Quicksaved.", "Đã lưu nhanh.", "已快速保存。", l10n),
      failLabel: trUiText(uiLocale, "Quicksave failed.", "Lưu nhanh thất bại.", "快速保存失败。", l10n),
    });
  }, [l10n, session, summary?.season, summary?.year, uiLocale, worldLoaded]);

  const handleQuickLoad = useCallback(() => {
    if (session.busy) return;
    // `session.busy` only rises once the load is posted, after two async reads; the ref covers that gap.
    runExclusive(quickLoadInFlightRef, () => runQuickLoadFlow({
      readPlaythroughMode: async () => (await fetchWindowView<Extract<WireReply, { kind: "title_state" }>>({ kind: "title_state" })).playthrough_mode,
      readSlot: () => readOpfsSlot("quicksave"),
      loadBytes: async (b64) => (await session.postCommand({ kind: "load_ttd2", base64_bytes: b64 })).kind === "world_summary",
      okLabel: trUiText(uiLocale, "Quickloaded.", "Đã tải nhanh.", "已快速读取。", l10n),
      oneLifeLabel: trUiText(uiLocale, "One Life: F9 Quick Load is disabled.", "Nhất Sinh: F9 tải nhanh bị khóa.", "一世模式：F9 快速读取已禁用。", l10n),
      emptyLabel: trUiText(uiLocale, "No saved bytes found for this slot.", "Không tìm thấy dữ liệu lưu cho ô này.", "未找到该槽位的存档数据。", l10n),
      failLabel: trUiText(uiLocale, "Quickload failed.", "Tải nhanh thất bại.", "快速读取失败。", l10n),
    }));
  }, [l10n, session, uiLocale]);

  const handleToggleOutliner = useCallback(() => {
    setOutlinerOpen(!outlinerOpen);
    void session.patchSettings(partialSettingsPatch({ outliner_open: !outlinerOpen }));
  }, [outlinerOpen, session.patchSettings]);
  const handleToggleBorders = useCallback(() => {
    setShowBorders(!showBorders);
    void session.patchSettings(partialSettingsPatch({ borders: !showBorders }));
  }, [session.patchSettings, showBorders]);

  useShellHotkeys({
    tooltipChainRef, tooltipReqSeqRef, wikiNavGenRef, activeOverlays: session.activeOverlays, settingsOpen, lensMenuOpen, observerRunning,
    observerMode: observerModeActive, observerPeek: isObserverPeek, letterHotkeys: settings.letter_hotkeys, selectedProvId: selectedProv.id, windowState, fullScreenState,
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
    void session.updateFrontend({ ...summary.frontend, observer_map_lens: lensId }, trUiText(uiLocale, `Lens set to ${lensId}`, `Đã chuyển lớp bản đồ: ${lensId}`, `地图图层已切换：${lensId}`, l10n));
  };
  shellEventHandlersRef.current = { onLens: (l) => handleSelectLens(normalizeLensId(l)), onBorderScrub: (y, s) => { setShowBorders(true); session.setStatusMessage(trUiText(uiLocale, `Borders view: Y${y} S${s + 1}`, `Biên giới: Y${y} M${s + 1}`, `疆界年份：Y${y} 第${s + 1}季`, l10n)); } };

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

  const handleOpenWindowSafe = (kind: string, subject = "", section = ""): void => {
    if (!isFullScreenLocked(fullScreenState)) navigateToWindow(kind, subject, section);
  };
  const handleActivateFirstStep = (stepId: FirstStepId): void => {
    markFirstStepDone(stepId);
    if (stepId === "focus") document.querySelector<HTMLSelectElement>('[data-testid="select-turn-focus"]')?.focus();
    else if (stepId === "abode") handleOpenWindowSafe("abode");
    else if (stepId === "market") handleOpenWindowSafe("market");
    else if (stepId === "practice") handleOpenWindowSafe("fight");
  };
  const focusSoon = useManagedTimeout();
  const handleFocusFirstSteps = (): void => {
    if (!outlinerOpen) setOutlinerOpen(true);
    if (summary !== null && summary.frontend.first_steps_dismissed) void session.updateFrontend({ ...summary.frontend, first_steps_dismissed: false });
    focusSoon(() => {
      document.querySelector<HTMLElement>('[data-testid="first-steps-card"] button[data-step-done="false"], [data-testid="first-steps-card"] button')?.focus();
    }, 0);
  };
  const handleSelectProvinceRow = (row: ProvinceRow, x: number, y: number): void => {
    const numId = numericProvId(row.id);
    if (numId > 0) { setSelectedProv({ id: numId, name: row.name }); mapHostRef.current?.setSelectedProvince(numId); }
    setTooltipAnchor({ x: Math.min(x + 12, window.innerWidth - 340), y: Math.max(y, 70) });
    const reqSeq = ++tooltipReqSeqRef.current;
    void loadTooltip(row.id).then((tip) => {
      if (tip !== null && reqSeq === tooltipReqSeqRef.current) { notifyTooltipChainActivated("map"); tooltipChainRef.current.openKeyboard(row.id, tip); bumpTooltip(); }
    });
  };
  const leftWindowWidthPx = windowState.visible && activePanelEntry !== null && !fullScreenState.visible ? computePanelDrawerWidthPx(viewportWidth, activePanelEntry.kind) : 0;
  const remainingFirstSteps = countRemainingFirstSteps(worldLoaded, observerModeActive, summary?.frontend.first_steps_dismissed ?? false, summary?.frontend.first_steps_done ?? []);
  const newsUnreadCount = worldLoaded && summary !== null && seenNewsCount !== null ? Math.max(0, summary.event_count - seenNewsCount) : 0;
  const mapTooltipOpen = tooltipChainRef.current.isOpen();
  const actionBubbleCtx = computePlayerActionBubbleContext({ mapHost: mapHostRef.current, snapshot: mapSnapshot, player: playerView, bottomSafeMarginPx: mapBarHeightPx });
  const sampleActionBubbleAnchor = useCallback(() => computePlayerActionBubbleContext({ mapHost: mapHostRef.current, snapshot: latestRef.current.mapSnapshot, player: playerView, bottomSafeMarginPx: mapBarHeightPx }), [mapBarHeightPx, playerView]);

  return (
    <ShellWindowHosts
      sessionContext={session.contextValue} windowState={windowState} dispatchWindow={dispatchWindow}
      fullScreenState={fullScreenState} dispatchFullScreen={dispatchFullScreen} devStripOpen={devMode}
      observerMode={observerModeActive} outlinerOpen={outlinerVisible} settingsOpen={settingsOpen}
      lensMenuOpen={lensMenuOpen} letterHotkeys={settings.letter_hotkeys}
      selectedProvId={selectedProv.id} busy={session.busy} newsUnreadCount={newsUnreadCount} wikiNavGenRef={wikiNavGenRef}
      onToggleOutliner={handleToggleOutliner}
      chrome={<TopHudBar
        transport={session.transport} summary={summary} player={playerView} playerSettled={session.playerViewSettled} realmSpecs={realmSpecs}
        activeLens={activeLens} locale={activeLocale} statusMessage={session.statusMessage} busy={session.busy}
        canImport={session.canImport} devMode={devMode} compact={viewportWidth < UI_COMPACT_WIDTH}
        outlinerOpen={outlinerVisible} ledgerOpen={ledgerOpen}
        observerMode={observerModeActive} hideVitals={hideMortalVitals} spiritStoneFormat={settings.spirit_stone_format} worldResetNonce={session.worldResetNonce} l10n={l10n}
        musicWidget={musicDirector !== null ? <MusicPlayerWidget director={musicDirector} engine={audioEngine} l10n={l10n} locale={activeLocale} initialVolumePct={settings.audio_music} compact={viewportWidth < 1600} onPersistSettings={(p) => void session.patchSettings(partialSettingsPatch({ audio_mute: p.audio_mute ?? null, audio_music: p.audio_music ?? null }))} /> : undefined}
        onToggleOutliner={handleToggleOutliner} onToggleLedger={() => setLedgerOpen((prev) => !prev)}
        onCycleLens={handleCycleLens} onImportY200={() => void session.importY200()}
        onOpenSettings={() => setSettingsOpen(true)} onOpenGameMenu={() => session.openOverlay("game_menu")}
        onOpenWiki={() => handleOpenWindowSafe("wiki")} onOpenWindow={(kind, subj, sec) => handleOpenWindowSafe(kind, subj, sec)}
      />}
    >
    <main
      className="ttd-shell" data-theme="rosewood" data-locale={activeLocale} data-l10n-ver={localeVersion}
      data-observer-mode={observerModeActive ? "true" : "false"}
      data-colorblind={settings.colorblind ? "true" : "false"} data-reduced-motion={effectiveReducedMotion ? "true" : "false"}
    >
      <div ref={stageRef} className="ttd-stage" data-testid="webgl-stage" />
      <div className="ttd-viewport-vignette" aria-hidden="true" />
      <MapFloatingLabels labels={mapLabels} />
      <MapActionBubbles {...actionBubbleCtx} observerMode={observerModeActive} hidden={hasBlockingOverlay || mapContextOpen} locale={activeLocale} sampleAnchor={sampleActionBubbleAnchor} onActivate={(kind, pid, sid) => routeMapActionBubbleClick(kind, pid, handleOpenWindowSafe, session.openOverlay, sid)} />
      <TravelerClusterPopover cluster={clusterPopover?.cluster ?? null} anchorX={clusterPopover?.x ?? 0} anchorY={clusterPopover?.y ?? 0} observerMode={observerModeActive} locale={activeLocale} onInspect={(pid) => handleOpenWindowSafe("character", pid)} onFollow={(pid, tile) => { mapHostRef.current?.focusTile(tile, 10); void session.postCommand({ kind: "observer_watch", watch_kind: "person", target_id: pid, watched: true }); }} onClose={() => setClusterPopover(null)} />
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
      <RightRailStack
        open={outlinerVisible} worldLoaded={worldLoaded} observerMode={observerModeActive} devStripOpen={devMode}
        locale={activeLocale} l10n={l10n} newPlayerHints={settings.new_player_hints}
        firstStepsDismissed={summary?.frontend.first_steps_dismissed ?? false}
        firstStepsDone={summary?.frontend.first_steps_done ?? []} elapsedSeasons={elapsedSeasons}
        items={mapSnapshot?.outliner_items ?? []} pinnedIds={summary?.frontend.outliner_pins ?? []}
        abodeTile={mapSnapshot?.abode_tile ?? null} playerTile={mapSnapshot?.player_tile ?? null}
        homePlaceName={mapSnapshot?.abode_place_name ?? null} abodeEtaSeasons={mapSnapshot?.abode_eta_seasons ?? null}
        sectId={playerView?.sect_id ?? null} sectSeatName={mapSnapshot?.sect_seat_name ?? playerView?.sect_name ?? null} sectSeatTile={mapSnapshot?.sect_seat_tile ?? null} sectSeatEtaSeasons={mapSnapshot?.sect_seat_eta_seasons ?? null}
        selectedProvinceId={selectedProv.id} selectedProvinceName={selectedProv.name} busy={session.busy}
        onActivateFirstStep={handleActivateFirstStep}
        onDismissFirstSteps={() => { if (summary !== null) void session.updateFrontend({ ...summary.frontend, first_steps_dismissed: true }); }}
        onAddPin={(pinId) => { if (summary === null) return; const { next, capped } = toggleFrontendPin(summary.frontend, pinId); if (!capped && !summary.frontend.outliner_pins.includes(pinId)) void session.updateFrontend(next); }}
        onRemovePin={handleTogglePin}
        onJumpTile={(tile, pinId) => { mapHostRef.current?.focusTile(tile, 8); const numId = numericProvId(pinId); if (numId > 0) mapHostRef.current?.setSelectedProvince(numId); }}
        onOpenWindow={handleOpenWindowSafe}
        onHoverPin={(pinId, x, y) => {
          if (tooltipChainRef.current.isLocked()) return;
          setTooltipAnchor({ x: x - 330, y });
          const cached = session.getCachedTooltip(pinId);
          pointerHitRef.current = { level: -1, word: "", source: pinId, content: cached ?? makePlaceholderTip(pinId) };
          if (cached === null) void loadTooltip(pinId);
        }}
        onLeavePin={() => { if (pointerHitRef.current.level < 0) pointerHitRef.current = { level: -1, word: "", source: "", content: null }; }}
        onCloseOutliner={() => setOutlinerOpen(false)}
      />
      <PlayerPortraitDock player={playerView} locale={activeLocale} observerMode={observerModeActive} hideVitals={hideMortalVitals} onOpenCharacter={() => handleOpenWindowSafe("character")} />
      <MapBottomBar
        activeLens={activeLens} travelerScope={session.travelerScope} showBorders={showBorders} showNames={showNames}
        lensMenuOpen={lensMenuOpen} observerMode={observerModeActive} isNearZoom={isNearZoom} disabled={session.busy || summary === null} locale={activeLocale}
        viewportWidth={viewportWidth} l10n={l10n} onHeightChange={setMapBarHeightPx}
        onSelectLens={handleSelectLens} onToggleLensMenu={() => setLensMenuOpen((prev) => !prev)} onCycleTravelers={handleCycleTravelers}
        onToggleBorders={handleToggleBorders} onToggleNames={() => setShowNames((prev) => !prev)}
        onRegionView={() => {
          if (isNearZoom) { mapHostRef.current?.resetView(); setIsNearZoom(false); return; }
          const target = resolveRegionFocusTile(mapSnapshot?.player_tile, mapSnapshot?.outliner_items, selectedProv.id, numericProvId);
          if (target !== null) { mapHostRef.current?.focusTile(target, 10); setIsNearZoom(true); }
          else { mapHostRef.current?.resetView(); setIsNearZoom(false); }
        }}
        onZoomIn={() => { mapHostRef.current?.zoomIn(); setIsNearZoom((mapHostRef.current?.mapScene.info().pxPerTile ?? 0) >= 6.0); }}
        onZoomOut={() => { mapHostRef.current?.zoomOut(); setIsNearZoom((mapHostRef.current?.mapScene.info().pxPerTile ?? 0) >= 6.0); }}
        onResetView={() => { mapHostRef.current?.resetView(); setIsNearZoom(false); }}
      />
      {!observerModeActive && worldLoaded && (
        <TurnControls
          focus={stagedFocus.focusId}
          stagedTargetName={stagedFocus.targetName} stagedSeasons={stagedFocus.seasons} season={summary?.season ?? 0}
          reminderCount={remainingFirstSteps} busy={session.busy} hoverLabel={mapTooltipOpen ? "" : hoverLabel}
          oneLifeEnded={summary?.playthrough_status === "ended"}
          locale={activeLocale} l10n={l10n}
          onChangeFocus={(nextFocus) => { setStagedFocus({ focusId: nextFocus, targetId: null, targetName: null, seasons: 1 }); markFirstStepDone("focus"); }}
          onOpenFocusComparison={() => session.openOverlay("focus_comparison", "", { currentFocusId: stagedFocus.focusId, targetPlaceId: stagedFocus.targetId, targetPlaceName: stagedFocus.targetName, ...(stagedFocus.routePosture !== undefined ? { routePosture: stagedFocus.routePosture } : {}) })}
          onNextSeason={() => void handleNextSeason()}
          onClickReminder={handleFocusFirstSteps}
          onKeepWatchingWorld={() => void session.postCommand({ kind: "set_observer_mode", enabled: true, detach: true })}
        />
      )}
      <SettingsModal open={settingsOpen} settings={settings} summary={summary ?? null} audioEngine={audioEngine} l10n={l10n} busy={session.busy} onPatchSettings={(patch) => void session.patchSettings(patch)} onClose={() => setSettingsOpen(false)} />

      <HudOverlaysMount
        locale={activeLocale} devMode={devMode} busy={session.busy} reducedMotion={effectiveReducedMotion}
        revision={session.revision} worldResetNonce={session.worldResetNonce}
        newPlayerHints={settings.new_player_hints} quietSeasonMode={settings.quiet_season_mode}
        summary={summary ?? null} player={playerView} errorMessage={session.errorMessage}
        onDismissError={session.clearErrorMessage} onUpdateFrontend={session.updateFrontend}
        observerRunning={observerRunning} activeSpeed={activeSpeed} hasActiveOverlay={hasBlockingOverlay}
        hideOnboardingHint={hasBlockingOverlay || lensMenuOpen || placesPanelOpen}
        mapContextOpen={mapContextOpen} viewportWidth={viewportWidth}
        leftWindowWidthPx={leftWindowWidthPx} mapBarHeightPx={mapBarHeightPx}
        onSetObserverRunning={setObserverRunning}
        onSelectSpeed={(speed) => { if (summary !== null) void session.updateFrontend({ ...summary.frontend, observer_last_run_speed: speed }); }}
        onNextSeason={(obsOnly) => void handleNextSeason(obsOnly ?? (observerModeActive || !(summary?.player_id)))}
        onSelectMapLens={handleSelectLens} onObserverModeChange={session.setObserverModeActive}
        onOpenOverlay={session.openOverlay} onOpenWindow={handleOpenWindowSafe}
      />

      <TooltipLayer
        chain={tooltipChainRef.current} version={tooltipVersion} anchor={tooltipAnchor} l10n={l10n}
        onPointerLevelChange={(level, word) => { pointerHitRef.current = { level, word, source: "", content: null, inSafeTriangle: false }; }}
        onSafeTriangleChange={(inCorridor) => { pointerHitRef.current = { ...pointerHitRef.current, inSafeTriangle: inCorridor }; }}
        onPressWord={(level, key, keyboard) => {
          const res = tooltipChainRef.current.pressWord(level, key, keyboard);
          if (res === "opened") { void loadTooltip(key); bumpTooltip(); }
          else if (res === "wiki") {
            tooltipChainRef.current.closeAll(); bumpTooltip(); navigateToWindow("wiki", key);
            session.setStatusMessage(trUiText(uiLocale, `Wiki: ${key}`, `Bách khoa: ${key}`, `百科：${key}`, l10n));
          }
        }}
        onLevelClick={(level, button) => { tooltipChainRef.current.click(button, { level }, false); bumpTooltip(); }}
        onCloseTop={() => {
          tooltipChainRef.current.closeTop();
          if (!tooltipChainRef.current.isOpen()) pointerHitRef.current = { level: -1, word: "", source: "", content: null };
          bumpTooltip();
        }}
        onCloseAll={() => { tooltipChainRef.current.closeAll(); pointerHitRef.current = { level: -1, word: "", source: "", content: null }; bumpTooltip(); }}
        onOpenWiki={(slug) => {
          tooltipChainRef.current.closeAll(); pointerHitRef.current = { level: -1, word: "", source: "", content: null }; bumpTooltip();
          navigateToWindow("wiki", slug);
          session.setStatusMessage(trUiText(uiLocale, `Wiki: ${slug}`, `Bách khoa: ${slug}`, `百科：${slug}`, l10n));
        }}
      />
      <DebugConsoleMount />
    </main>
    </ShellWindowHosts>
  );
}
