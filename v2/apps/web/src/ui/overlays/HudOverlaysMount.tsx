/**
 * Non-intrusive mount layer wiring the 8 HUD & Observer Mode widgets live on the map shell:
 * - Always-available HUD feedback: `AlertRow`, `SeasonPauseBanner`, `ToastStack`, `OnboardingHintBanner`
 * - Observer Mode chrome: `ObserverClockBar`, `ObserverSpotlightStrip`, `ObserverWatchlistPopover`, `ObserverWorldPulseDock`
 *
 * Wave 25E Parity:
 * - Dynamic Era Pill (CRITICAL #7) via `resolveActiveDynamicEra` -> World Legends `"ledger"`
 * - Continuous camera-follow across season ticks (CRITICAL #8)
 * - Living-only `]` / `Shift+]` spotlight cycling, `lastRunSpeed` resume, 5-predicate `Run Until...`,
 *   auto-suggested spotlights, Ones to Watch population, living delta, and God Mode Pick-on-Map bridge
 * - Preserves Wave 25A-3 `quietSeasonMode === "modal"` and `hud_advisor_alerts` wiring verbatim
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type {
  AbodeDetailView, AuctionDetailView, BeastsDetailView, CharacterView, DaoDoView,
  FrontendBlock, ObserverDashboardView, PendingModalView, PlaceDetailView, QuestsView, WorldSummaryView,
} from "@ttd/bridge-types";
import { deriveLiveAdvisorSignals, type AdvisorSignals } from "./hud_advisor_alerts.js";
import { playUiCue } from "../../audio/index.js";
import { PSEUDO_LOCALE } from "../../l10n/index.js";
import { formatSeason, uiText, type UiLang } from "../components/panel_styles.js";
import { fetchWindowView, formatUserCommandError, jumpToProvinceTile, useWindowLocale } from "../components/window_runtime.js";
import { AlertRow } from "../hud/AlertRow.js";
import {
  buildDefaultOnboardingHint, computeAlertTopAnchorPx, computeBottomLaneBounds,
  computeHintBottomPx, computeOpenLaneBounds,
} from "../hud/hud_layout_math.js";
import {
  ObserverClockBar, ObserverWatchlistPopover,
  type ObserverClockSpeed, type ObserverRunSpeed, type PulseFeedRow, type WatchlistEntry,
} from "../hud/ObserverHudSuite.js";
import { resolveActiveDynamicEra } from "../hud/observer_era_helpers.js";
import {
  HudErrorBanner, ObserverSideChrome, exitObserverPeek, isObserverPeekSession,
  notifyObserverPeekReadOnly, routeWatchEntityToShell, unwatchObserverEntity,
} from "./hud_overlays_observer.js";
import { OnboardingHintBanner, type OnboardingHintDescriptor } from "../hud/OnboardingHintBanner.js";
import { SeasonPauseBanner, type SeasonPausePayload } from "../hud/SeasonPauseBanner.js";
import { ToastStack, type ToastItem } from "../hud/ToastStack.js";
import type { ObserverSpeed } from "../shell/shell_host_helpers.js";
import {
  buildHudAlerts, buildOnesToWatchEntries, buildPulseFeedRows, buildSpotlightEntries,
  buildSuggestedSpotlightEntries, buildWatchlistGroups,
  createRunUntilState, formatRunUntilArmedLabel, normalizePausePreset,
  persistObserverAutoPause, readDismissedHint, saveDismissedHint, type RunUntilState,
} from "./hud_overlays_helpers.js";
import {
  applyAutoPausePreset, toggleAutoPauseTrigger,
  type AutoPausePresetId, type AutoPauseTriggerKey, type NamedAutoPausePresetId,
} from "./observer_auto_pause_presets.js";
import { resetGodSessionStore, useGodSessionSnapshot } from "./god_mode_state_store.js";
import {
  selectPendingModal,
  useContinuousSpotlightFollow,
  useHudShellDomEvents,
  useObserverAuxiliaryViews,
  useObserverHotkeysListener,
  usePendingModalAutoOpen,
  useRunUntilStopWatcher,
  pollWindowView,
  useObserverWatchCommands,
  type PendingModalState,
} from "./observer_hud_effects.js";
import { useSimSession } from "../hud/use_world_session.js";
import { QueryErrorNotice } from "../components/QueryErrorNotice.js";
import { shouldDeferLifeOverModal } from "../shell/full_screen_host.js";
import { useActiveFullScreenKind } from "../shell/WindowHostFooterContext.js";

export interface HudOverlaysMountProps {
  readonly locale: string;
  readonly devMode: boolean;
  readonly busy: boolean;
  readonly reducedMotion: boolean;
  readonly revision: number;
  readonly worldResetNonce?: number;
  readonly newPlayerHints?: boolean;
  readonly quietSeasonMode?: string;
  readonly summary: WorldSummaryView | null;
  readonly player: CharacterView | null;
  readonly errorMessage: string | null;
  readonly onDismissError?: () => void;
  readonly onUpdateFrontend?: (next: FrontendBlock) => Promise<void>;
  readonly observerRunning: boolean;
  readonly activeSpeed: ObserverSpeed;
  readonly hasActiveOverlay: boolean;
  readonly hideOnboardingHint?: boolean;
  readonly activeFullScreenKind?: string | null;
  readonly mapContextOpen?: boolean;
  readonly viewportWidth?: number;
  readonly leftWindowWidthPx?: number;
  readonly mapBarHeightPx?: number;
  readonly onSetObserverRunning: (running: boolean) => void;
  readonly onSelectSpeed: (speed: ObserverSpeed) => void;
  readonly onSelectMapLens?: (lensId: string) => void;
  readonly onNextSeason: (observerOnly?: boolean) => void;
  readonly onObserverModeChange?: (active: boolean) => void;
  readonly onOpenOverlay: (id: string, subject?: string, payload?: unknown) => void;
  readonly onOpenWindow: (kind: string, subject?: string, section?: string) => void;
}

/** Mounts live HUD notifications, contextual onboarding hint, alerts, and Observer Mode chrome. */
export function HudOverlaysMount({
  locale, devMode, busy, reducedMotion, revision, worldResetNonce = 0, newPlayerHints = true,
  quietSeasonMode = "toast",
  summary, player, errorMessage, onDismissError, onUpdateFrontend, observerRunning, activeSpeed,
  hasActiveOverlay, hideOnboardingHint = false, activeFullScreenKind: activeFullScreenKindProp, mapContextOpen = false,
  viewportWidth = 1920, leftWindowWidthPx = 0, mapBarHeightPx = 0,
  onSetObserverRunning, onSelectSpeed, onSelectMapLens, onNextSeason,
  onObserverModeChange, onOpenOverlay, onOpenWindow,
}: HudOverlaysMountProps) {
  const lang: UiLang =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  // Fetches follow this, not `props.locale`: the prop changes before the runtime sends requests in the new language.
  const windowLocale = useWindowLocale();
  const [compact, setCompact] = useState<boolean>(() =>
    typeof window !== "undefined" ? window.innerHeight <= 768 || window.innerWidth <= 1366 : true,
  );
  const [hintDismissed, setHintDismissed] = useState<boolean>(readDismissedHint);
  const [snoozedAlerts, setSnoozedAlerts] = useState<ReadonlySet<string>>(() => new Set());
  const [alertMuteNonce, setAlertMuteNonce] = useState(0);
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const [pausePayload, setPausePayload] = useState<SeasonPausePayload | null>(null);
  const [watchlistOpen, setWatchlistOpen] = useState(false);
  const [followedPid, setFollowedPid] = useState("");
  const [focusedSpotlightPid, setFocusedSpotlightPid] = useState("");
  const [lastRunSpeed, setLastRunSpeed] = useState<ObserverRunSpeed>("1x");
  const [livingDelta, setLivingDelta] = useState(0);
  const [spoilerSafe, setSpoilerSafe] = useState<boolean>(
    () => summary?.frontend.observer_auto_pause.spoiler_safe_duels ?? true,
  );
  const [pausePreset, setPausePreset] = useState<AutoPausePresetId>(() =>
    normalizePausePreset(summary?.frontend.observer_auto_pause.preset),
  );
  const [autoPauseConfig, setAutoPauseConfig] = useState<FrontendBlock["observer_auto_pause"] | null>(
    () => summary?.frontend.observer_auto_pause ?? null,
  );
  const { postCommand, activeOverlays, observerModeActive, viewError = null } = useSimSession();
  const godSession = useGodSessionSnapshot();
  const [observerData, setObserverData] = useState<ObserverDashboardView | null>(null);
  const [pendingModalState, setPendingModalState] = useState<PendingModalState>({ nonce: worldResetNonce, view: null });
  const pendingModal = selectPendingModal(pendingModalState, worldResetNonce);
  const [advisorSignals, setAdvisorSignals] = useState<AdvisorSignals>({});
  const [runUntilState, setRunUntilState] = useState<RunUntilState | null>(null);
  const [obsRefreshNonce, setObsRefreshNonce] = useState(0);
  const lastAutoOpenedSigRef = useRef<string>("");
  const prevSeasonStampRef = useRef<string>("");
  const prevLivingCountRef = useRef<number | null>(null);
  const autoPauseSeqRef = useRef(0);
  const autoPauseDraftRef = useRef<FrontendBlock["observer_auto_pause"] | null>(summary?.frontend.observer_auto_pause ?? null);
  const hasActiveOverlayRef = useRef(hasActiveOverlay); hasActiveOverlayRef.current = hasActiveOverlay;
  const hasWorld = summary !== null && summary.living_count > 0;
  const seasonStamp = summary !== null ? `${summary.year}:${summary.season}` : "";

  useEffect(() => {
    if (worldResetNonce <= 0) return;
    setFollowedPid(""); setFocusedSpotlightPid(""); setRunUntilState(null);
    setWatchlistOpen(false); setPausePayload(null); setLivingDelta(0);
    setObserverData(null); setAdvisorSignals({});
    prevLivingCountRef.current = null; prevSeasonStampRef.current = "";
    resetGodSessionStore();
  }, [worldResetNonce]);
  useEffect(() => {
    const auto = summary?.frontend.observer_auto_pause;
    if (auto === undefined) return;
    autoPauseDraftRef.current = auto; setAutoPauseConfig(auto); setSpoilerSafe(auto.spoiler_safe_duels);
    setPausePreset(normalizePausePreset(auto.preset));
  }, [summary?.frontend.observer_auto_pause, worldResetNonce]);
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResetHints = (): void => setHintDismissed(false);
    const onAlertMutesChanged = (): void => setAlertMuteNonce((n) => n + 1);
    window.addEventListener("ttd:reset-seen-hints", onResetHints);
    window.addEventListener("ttd:alert-mutes-changed", onAlertMutesChanged);
    return () => {
      window.removeEventListener("ttd:reset-seen-hints", onResetHints);
      window.removeEventListener("ttd:alert-mutes-changed", onAlertMutesChanged);
    };
  }, []);

  useEffect(() => {
    setSnoozedAlerts(new Set());
    if (seasonStamp.length === 0) return;
    const prev = prevSeasonStampRef.current;
    prevSeasonStampRef.current = seasonStamp;
    if (
      prev.length > 0 &&
      prev !== seasonStamp &&
      quietSeasonMode === "modal" &&
      !observerData?.observer_mode &&
      (pendingModal === null || pendingModal.payload.kind === "none") &&
      summary !== null
    ) {
      const label = `Y${summary.year} · ${formatSeason(summary.season, lang)}`;
      onOpenOverlay("event_modal", "", {
        kind: "season_summary",
        seasonLabel: label,
        summaryLines: [
          uiText(lang, `The season passed quietly into ${label}.`, `Mùa vụ trôi qua yên bình sang ${label}.`, `本季平安度过，时序步入 ${label}。`),
          player !== null
            ? uiText(lang, `${player.name} (${player.realm_name}) · Purse: ${Math.floor(player.balance_lt)} LT`, `${player.name} (${player.realm_name}) · Linh thạch: ${Math.floor(player.balance_lt)} LT`, `${player.name}（${player.realm_name}）· 灵石：${Math.floor(player.balance_lt)}`)
            : uiText(lang, "Continue when ready to choose your next seasonal focus.", "Nhấn Tiếp tục khi sẵn sàng chọn trọng tâm kế tiếp.", "准备就绪后点击继续安排下季重心。"),
        ],
      });
    }
  }, [lang, observerData?.observer_mode, onOpenOverlay, pendingModal, player, quietSeasonMode, seasonStamp, summary]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setCompact(window.innerHeight <= 768 || window.innerWidth <= 1366);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  useEffect(() => {
    if (!hasWorld) { setPendingModalState({ nonce: worldResetNonce, view: null }); return undefined; }
    return pollWindowView<PendingModalView & { readonly kind: "pending_modal" }>({ kind: "pending_modal" }, (res) => setPendingModalState({ nonce: worldResetNonce, view: res }));
  }, [revision, hasWorld, obsRefreshNonce, worldResetNonce, windowLocale]);
  // Mortal play never shows the dashboard, so it is polled only for observers.
  const needsObserverDashboard = hasWorld && (observerModeActive || summary.observer_mode || !summary.player_id);
  useEffect(() => {
    if (!needsObserverDashboard) { setObserverData(null); return undefined; }
    return pollWindowView<ObserverDashboardView & { readonly kind: "observer_dashboard" }>({ kind: "observer_dashboard" }, (res) => {
      setObserverData(res);
      if (prevLivingCountRef.current !== null && res.living_count !== prevLivingCountRef.current) {
        setLivingDelta(res.living_count - prevLivingCountRef.current);
      }
      prevLivingCountRef.current = res.living_count;
    });
  }, [revision, needsObserverDashboard, obsRefreshNonce, worldResetNonce, windowLocale]);

  // While a same-world reset (rollback, possession) refetches the dashboard, keep the session's mode so the HUD never flickers.
  const isObserverActive = hasWorld && (observerData?.observer_mode ?? observerModeActive);
  const currentAbsSeason = summary !== null ? summary.year * 4 + summary.season : 0;
  useEffect(() => {
    if (!hasWorld || isObserverActive || player === null) { setAdvisorSignals({}); return undefined; }
    let cancelled = false;
    const locId = player.location_id ?? "";
    void Promise.all([
      fetchWindowView<AbodeDetailView & { readonly kind: "abode_detail" }>({ kind: "abode_detail" }, { autoImportWorld: false }).catch(() => null),
      fetchWindowView<DaoDoView & { readonly kind: "dao_do_state" }>({ kind: "dao_do_state", person_id: null }, { autoImportWorld: false }).catch(() => null),
      fetchWindowView<AuctionDetailView & { readonly kind: "auction_detail" }>({ kind: "auction_detail" }, { autoImportWorld: false }).catch(() => null),
      fetchWindowView<QuestsView & { readonly kind: "quests_state" }>({ kind: "quests_state" }, { autoImportWorld: false }).catch(() => null),
      fetchWindowView<BeastsDetailView & { readonly kind: "beasts_detail" }>({ kind: "beasts_detail" }, { autoImportWorld: false }).catch(() => null),
      /^l\d+$/i.test(locId) ? fetchWindowView<PlaceDetailView & { readonly kind: "place_detail" }>({ kind: "place_detail", place_id: locId }, { autoImportWorld: false }).catch(() => null) : Promise.resolve(null),
    ]).then(([abode, dao, auction, quests, beasts, place]) => {
      if (!cancelled) setAdvisorSignals(deriveLiveAdvisorSignals({ player, currentAbsSeason, abode, dao, auction, quests, beasts, place }));
    });
    return () => { cancelled = true; };
  }, [currentAbsSeason, hasWorld, isObserverActive, player, revision]);
  const { legendsData, finderRows } = useObserverAuxiliaryViews(hasWorld, isObserverActive, revision, obsRefreshNonce);
  const clearFollow = useCallback(() => setFollowedPid(""), []);
  useContinuousSpotlightFollow(followedPid, isObserverActive, revision, clearFollow);
  const clearRunUntil = useCallback(() => setRunUntilState(null), []);
  const hostFullScreenKind = useActiveFullScreenKind();
  const effectiveFullScreenKind = activeFullScreenKindProp ?? hostFullScreenKind;
  usePendingModalAutoOpen({ pendingModal, worldResetNonce, observerMode: isObserverActive || shouldDeferLifeOverModal(effectiveFullScreenKind), lastAutoOpenedSigRef, onSetObserverRunning, onClearRunUntil: clearRunUntil, onOpenOverlay, onOpenWindow });
  useRunUntilStopWatcher({ lang, runUntilState, observerRunning, summary, observerData, onClearRunUntil: clearRunUntil, onSetObserverRunning });
  const pushToastItem = useCallback((item: ToastItem) => { setToasts((prev) => [...prev, item].slice(-12)); }, []);
  useHudShellDomEvents({ hasActiveOverlayRef, onToastItem: pushToastItem, onSeasonPause: setPausePayload, onOpenOverlay });
  const dismissToast = useCallback((id: string) => { setToasts((prev) => prev.filter((t) => t.id !== id)); }, []);

  const commitAutoPause = useCallback((next: FrontendBlock["observer_auto_pause"], prev: FrontendBlock["observer_auto_pause"]): void => {
    const reqSeq = ++autoPauseSeqRef.current;
    autoPauseDraftRef.current = next; setAutoPauseConfig(next); setSpoilerSafe(next.spoiler_safe_duels); setPausePreset(normalizePausePreset(next.preset));
    void persistObserverAutoPause(summary, next, () => {
      if (autoPauseSeqRef.current !== reqSeq) return;
      autoPauseDraftRef.current = prev; setAutoPauseConfig(prev); setSpoilerSafe(prev.spoiler_safe_duels); setPausePreset(normalizePausePreset(prev.preset));
    }, onUpdateFrontend);
  }, [onUpdateFrontend, summary]);

  const handleToggleSpoilerSafe = useCallback((enabled: boolean): void => {
    const prev = autoPauseDraftRef.current ?? summary?.frontend.observer_auto_pause ?? null;
    if (prev !== null) commitAutoPause({ ...prev, spoiler_safe_duels: enabled }, prev);
  }, [commitAutoPause, summary]);
  const handleChangePreset = useCallback((preset: NamedAutoPausePresetId): void => {
    const prev = autoPauseDraftRef.current ?? summary?.frontend.observer_auto_pause ?? null;
    if (prev !== null) commitAutoPause(applyAutoPausePreset(prev, preset), prev);
  }, [commitAutoPause, summary]);
  const handleToggleTrigger = useCallback((key: AutoPauseTriggerKey, enabled: boolean): void => {
    const prev = autoPauseDraftRef.current ?? summary?.frontend.observer_auto_pause ?? null;
    if (prev !== null) commitAutoPause(toggleAutoPauseTrigger(prev, key, enabled), prev);
  }, [commitAutoPause, summary]);
  const { handleCycleStar, handleToggleWatchPerson, handleWatchAllLeads } = useObserverWatchCommands(postCommand, lang);

  const handleSpectateReplay = useCallback((replayId: string): void => {
    void postCommand({ kind: "replay_spectator_fight", replay_id: replayId }).then((reply) => {
      if (reply.kind === "fight_playback") onOpenWindow("fight", reply.fight_id || replayId, "playback");
      else if (reply.kind === "error") window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError({ ok: false, message: reply.error.message, errorCode: reply.error.code }, lang) } }));
      else if (reply.kind === "sim_fault") window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError({ ok: false, message: reply.reason, errorCode: "sim_fault" }, lang) } }));
    });
  }, [lang, onOpenWindow, postCommand]);

  const handleFollowSpotlight = useCallback((pid: string): void => {
    const next = followedPid === pid ? "" : pid;
    setFollowedPid(next);
    if (next.length > 0) setFocusedSpotlightPid(next);
  }, [followedPid]);

  const alerts = useMemo(
    () => buildHudAlerts(lang, pendingModal, player, errorMessage, snoozedAlerts, advisorSignals),
    [advisorSignals, alertMuteNonce, errorMessage, lang, pendingModal, player, snoozedAlerts],
  );

  const isMapContextOpen = mapContextOpen || activeOverlays.some((o) => o.id === "map_context");
  const onboardingHint = useMemo<OnboardingHintDescriptor | null>(() => {
    if (!hasWorld || !newPlayerHints || hintDismissed || hasActiveOverlay || hideOnboardingHint || effectiveFullScreenKind !== null || isMapContextOpen || isObserverActive) return null;
    return buildDefaultOnboardingHint(lang);
  }, [effectiveFullScreenKind, hasActiveOverlay, hasWorld, hideOnboardingHint, hintDismissed, isMapContextOpen, isObserverActive, lang, newPlayerHints]);

  const isObserverPeek = isObserverPeekSession(observerData?.observer_mode, summary);
  const observerSandboxOn = Boolean(observerData?.sandbox_enabled) || observerData?.storyteller_preset === "sandbox";
  const observerArcEntries: readonly WatchlistEntry[] = useMemo(
    () => (observerData?.arcs ?? []).map((a) => ({ id: a.id, name: a.name, subtitle: a.subtitle, starLevel: a.star_level >= 2 ? 2 : 1, watchedArc: true })),
    [observerData?.arcs],
  );
  const observerMemorialEntries: readonly WatchlistEntry[] = useMemo(
    () => (observerData?.memorials ?? []).map((m) => ({ id: m.id, name: m.name, subtitle: m.subtitle, starLevel: m.star_level >= 2 ? 2 : 1 })),
    [observerData?.memorials],
  );
  const priorHostIdSet = useMemo(() => new Set(godSession.priorHosts.map((h) => h.personId)), [godSession.priorHosts]);
  const routeWatchEntity = useCallback(
    (kind: string, id: string): void => routeWatchEntityToShell(kind, id, onOpenOverlay, onOpenWindow),
    [onOpenOverlay, onOpenWindow],
  );
  useEffect(() => {
    if (!hasWorld) onObserverModeChange?.(false);
    else if (observerData !== null) onObserverModeChange?.(observerData.observer_mode);
  }, [hasWorld, observerData, onObserverModeChange]);
  useEffect(() => { if (isObserverPeek) onSetObserverRunning(false); }, [isObserverPeek, observerRunning, onSetObserverRunning]);

  const topAnchor = computeAlertTopAnchorPx(devMode);
  const lane = computeOpenLaneBounds(viewportWidth, leftWindowWidthPx);
  const bottomLane = computeBottomLaneBounds(viewportWidth);
  const hintBottomPx = computeHintBottomPx(mapBarHeightPx, compact);
  const dateLabel = hasWorld && summary !== null ? `Y${summary.year} · ${formatSeason(summary.season, lang)}` : uiText(lang, "No World", "Chưa tải", "未载入世界");
  const clockSpeed: ObserverClockSpeed = !observerRunning ? "pause" : activeSpeed;
  const spotlightEntries = useMemo(() => buildSpotlightEntries(observerData, lang), [lang, observerData]);
  const suggestedSpotlights = useMemo(() => buildSuggestedSpotlightEntries(finderRows, lang), [finderRows, lang]);
  const watchlist = useMemo(() => buildWatchlistGroups(observerData, priorHostIdSet), [observerData, priorHostIdSet]);
  const watchedPersonIdSet = useMemo(() => new Set(watchlist.npcs.map((n) => n.id)), [watchlist.npcs]);
  const onesToWatch = useMemo(
    () => buildOnesToWatchEntries(finderRows, legendsData, watchedPersonIdSet, lang),
    [finderRows, lang, legendsData, watchedPersonIdSet],
  );
  const activeEra = useMemo(
    () => resolveActiveDynamicEra(observerData, legendsData, summary?.year ?? null, lang),
    [lang, legendsData, observerData, summary?.year],
  );

  useObserverHotkeysListener({
    isObserverActive, isObserverPeek, lang, observerRunning, lastRunSpeed,
    focusedSpotlightPid, followedPid, spotlightEntries, suggestedSpotlights,
    onSetLastRunSpeed: setLastRunSpeed, onSelectSpeed, onSetObserverRunning,
    onStepSeason: () => { setRunUntilState(null); setPausePayload(null); onNextSeason(true); },
    onToggleWatchlist: () => setWatchlistOpen((v) => !v), onFocusSpotlight: setFocusedSpotlightPid,
  });

  const pulseFeed = useMemo<PulseFeedRow[]>(
    () => buildPulseFeedRows(observerData, dateLabel),
    [dateLabel, observerData],
  );
  const selectedNpcEntry = spotlightEntries.find((e) => e.pid === (focusedSpotlightPid || followedPid)) ?? spotlightEntries[0] ?? null;
  const climaxCount = observerArcEntries.filter((a) => a.climaxImminent || (a.stage ?? 0) >= 3).length;

  return (
    <>
      <div style={{ position: "absolute", top: topAnchor, left: isObserverActive ? 12 : lane.leftPx, right: isObserverActive ? "calc(var(--ttd-rail-width, 222px) + 24px)" : lane.rightPx, display: "flex", flexDirection: "column", alignItems: "center", gap: 6, zIndex: "var(--ttd-z-hud-stack, 34)", pointerEvents: "none" }}>
        <div style={{ width: "100%", display: "flex", flexWrap: compact ? "wrap" : "nowrap", alignItems: "flex-start", justifyContent: isObserverActive ? "space-between" : "center", gap: 8, pointerEvents: "none" }}>
          {isObserverActive && (
            <div style={{ position: "relative", pointerEvents: "none" }}>
              <ObserverClockBar
                speed={clockSpeed}
                lastRunSpeed={lastRunSpeed}
                dateLabel={dateLabel}
                currentYear={summary?.year ?? observerData?.year ?? 1200}
                eraLabel={activeEra.label}
                eraTooltipBody={activeEra.tooltipBody}
                peekOnly={isObserverPeek}
                sandboxMode={observerSandboxOn}
                decreeCount={observerData?.decree_count ?? godSession.interventions.length}
                runUntilActive={runUntilState !== null}
                runUntilLabel={formatRunUntilArmedLabel(runUntilState, lang)}
                selectedNpcId={selectedNpcEntry?.pid ?? ""}
                selectedNpcName={selectedNpcEntry?.name ?? ""}
                ratingsFreshnessLabel={dateLabel}
                watchCount={observerData?.watched.length ?? 0}
                busy={busy}
                locale={locale}
                onExitPeek={() => exitObserverPeek(lang, () => { onSetObserverRunning(false); setObsRefreshNonce((n) => n + 1); })}
                onSelectSpeed={(sp) => {
                  if (isObserverPeek) { notifyObserverPeekReadOnly(lang); return; }
                  if (sp === "pause") { setRunUntilState(null); onSetObserverRunning(false); }
                  else { setLastRunSpeed(sp); onSelectSpeed(sp); onSetObserverRunning(true); }
                }}
                onStep={() => {
                  if (isObserverPeek) { notifyObserverPeekReadOnly(lang); return; }
                  setRunUntilState(null); setPausePayload(null); onNextSeason(true);
                }}
                onRunUntil={(predicate) => {
                  if (isObserverPeek) { notifyObserverPeekReadOnly(lang); return; }
                  if (predicate === "next_watched_event" && (observerData?.watched.length ?? 0) === 0) {
                    window.dispatchEvent(new CustomEvent("ttd:toast", {
                      detail: { kind: "warning", title: uiText(lang, "Add a watched entity first to run until a watched event.", "Hãy theo dõi ít nhất một mục tiêu trước.", "请先关注至少一个目标再运行。") },
                    }));
                    return;
                  }
                  setPausePayload(null);
                  setRunUntilState(createRunUntilState(predicate, summary, observerData));
                  onSelectSpeed(lastRunSpeed);
                  onSetObserverRunning(true);
                  const predLabel = predicate.replace(/_/g, " ");
                  window.dispatchEvent(new CustomEvent("ttd:toast", {
                    detail: { kind: "notice", title: uiText(lang, `Running until: ${predLabel}`, `Đang chạy tới: ${predLabel}`, `运行至：${predLabel}`) },
                  }));
                }}
                onCancelRunUntil={() => { setRunUntilState(null); onSetObserverRunning(false); }}
                onToggleWatchlist={() => setWatchlistOpen((v) => !v)}
                onOpenLegends={() => onOpenWindow("world_legends", "", "ledger")}
                onToggleGodDrawer={() => onOpenOverlay("god_mode")}
                onSandboxSealClick={() => onOpenOverlay("god_mode")}
                onOpenFinder={() => onOpenWindow("character_finder", "", "")}
                onOpenRankings={() => onOpenWindow("rankings", "", "")}
              />
              {watchlistOpen && (
                <div style={{ position: "absolute", top: "calc(100% + 6px)", left: 0, zIndex: 3, pointerEvents: "none" }}>
                  <ObserverWatchlistPopover
                    open={watchlistOpen}
                    npcs={watchlist.npcs}
                    sects={watchlist.sects}
                    places={watchlist.places}
                    arcs={observerArcEntries}
                    memorials={observerMemorialEntries}
                    onesToWatch={onesToWatch}
                    autoPausePreset={pausePreset}
                    autoPauseConfig={autoPauseConfig}
                    spoilerSafeDuels={spoilerSafe}
                    busy={busy}
                    locale={locale}
                    onChangePreset={handleChangePreset}
                    onToggleTrigger={handleToggleTrigger}
                    onToggleSpoilerSafe={handleToggleSpoilerSafe}
                    onCycleStar={handleCycleStar}
                    onToggleWatchPerson={handleToggleWatchPerson}
                    onWatchAllLeads={handleWatchAllLeads}
                    onLocatePlace={(placeId) => onOpenOverlay("places_panel", placeId)}
                    onRemove={(kind, id) => { unwatchObserverEntity(kind, id, lang); setObsRefreshNonce((n) => n + 1); }}
                    onSelectEntity={routeWatchEntity}
                    onFollowEntity={handleFollowSpotlight}
                    onOpenFinder={() => { setWatchlistOpen(false); onOpenWindow("character_finder", "", ""); }}
                    onClose={() => setWatchlistOpen(false)}
                  />
                </div>
              )}
            </div>
          )}

          {alerts.length > 0 && (
            <AlertRow
              alerts={alerts}
              compact={compact}
              availableWidthPx={Math.max(220, viewportWidth - lane.leftPx - lane.rightPx)}
              locale={locale}
              onActivate={(alert) => {
                playUiCue("button_click");
                if (alert.targetWindow?.startsWith("overlay:")) onOpenOverlay(alert.targetWindow.slice("overlay:".length));
                else if (alert.targetWindow !== undefined) onOpenWindow(alert.targetWindow, alert.targetSubject ?? "", alert.targetSection ?? "");
              }}
              onSnooze={(id) => {
                playUiCue("tab_switch");
                setSnoozedAlerts((prev) => new Set(prev).add(id));
              }}
            />
          )}
        </div>

        {errorMessage !== null && (
          <HudErrorBanner message={errorMessage} lang={lang} onDismiss={onDismissError} />
        )}

        {viewError !== null && (
          <div style={{ pointerEvents: "auto", maxWidth: 520 }}><QueryErrorNotice query={viewError} lang={lang} testId="shell-view-error" /></div>
        )}

        {pausePayload !== null && (
          <div style={{ zIndex: 2, pointerEvents: "none" }}>
            <SeasonPauseBanner
              payload={{ ...pausePayload, spoilerSafeDefault: spoilerSafe }}
              compact={compact}
              locale={locale}
              onResume={() => { setPausePayload(null); if (isObserverActive) onSetObserverRunning(true); }}
              onStep={() => { setPausePayload(null); onNextSeason(isObserverActive); }}
              onSpectate={handleSpectateReplay}
              onInspectEntity={routeWatchEntity}
              onLocateTile={(tile) => jumpToProvinceTile(tile, 8)}
              onToggleSpoilerSafe={handleToggleSpoilerSafe}
              onDismiss={() => setPausePayload(null)}
            />
          </div>
        )}
      </div>

      {isObserverActive && (
        <ObserverSideChrome
          spotlightEntries={spotlightEntries}
          suggestedSpotlights={suggestedSpotlights}
          followedPid={followedPid}
          focusedPid={focusedSpotlightPid}
          locale={locale}
          topAnchor={topAnchor}
          compact={compact}
          mapBarHeightPx={mapBarHeightPx}
          dateLabel={dateLabel}
          livingCount={observerData?.living_count ?? summary?.living_count ?? 0}
          livingDelta={observerData?.living_delta ?? livingDelta}
          climaxCount={observerData?.climax_arc_count ?? climaxCount}
          auctionCount={observerData?.active_auction_count ?? 0}
          {...(observerData !== null ? {
            activeWarCount: observerData.active_war_count,
            activeDramaCount: observerData.active_drama_count,
            activeMarketCount: observerData.active_market_count,
          } : {})}
          pulseFeed={pulseFeed}
          onFollow={handleFollowSpotlight}
          onPinSuggested={(pid) => handleToggleWatchPerson(pid, true)}
          onLocateTomb={(_pid, placeId) => onOpenOverlay("places_panel", placeId)}
          onOpenWatchlist={() => setWatchlistOpen(true)}
          onOpenOverlay={onOpenOverlay}
          {...(onSelectMapLens !== undefined ? { onSelectMapLens } : {})}
          onOpenWindow={onOpenWindow}
        />
      )}

      <ToastStack toasts={toasts} deferred={hasActiveOverlay} compact={compact} reducedMotion={reducedMotion} locale={locale} leftWindowWidthPx={leftWindowWidthPx} barClearancePx={hintBottomPx} onDismiss={dismissToast} />

      {onboardingHint !== null && (
        <div style={{ position: "absolute", bottom: hintBottomPx, left: bottomLane.laneCenterPx, transform: "translateX(-50%)", maxWidth: bottomLane.maxWidthPx, zIndex: 22, pointerEvents: "none" }}>
          <OnboardingHintBanner
            hint={onboardingHint} compact={compact} locale={locale}
            onOpenWiki={(slug) => onOpenWindow("wiki", slug, "Wiki")}
            onDismiss={() => { playUiCue("button_click"); saveDismissedHint(); setHintDismissed(true); }}
          />
        </div>
      )}
    </>
  );
}
