/**
 * Non-intrusive mount layer wiring the 8 HUD & Observer Mode widgets live on the map shell:
 * - Always-available HUD feedback: `AlertRow`, `SeasonPauseBanner`, `ToastStack`, `OnboardingHintBanner`
 * - Observer Mode chrome: `ObserverClockBar`, `ObserverSpotlightStrip`, `ObserverWatchlistPopover`, `ObserverWorldPulseDock`
 *
 * Uses `hud_layout_math.ts` for v1 `78px`/`108px` alert top anchor, open-lane centering when
 * left windows are open (`06_character.png`), and dynamic hint clearance above `MapBottomBar`.
 * Decouples `OnboardingHintBanner` dismissal strictly from `frontend.first_steps_dismissed` (`V03-07`).
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type {
  CharacterView, FrontendBlock, ObserverDashboardView, PendingModalView, PlaceDetailView, WorldSummaryView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { PSEUDO_LOCALE } from "../../l10n/index.js";
import { formatSeason, uiText, type UiLang } from "../components/panel_styles.js";
import { fetchWindowView, formatUserCommandError, jumpToProvinceTile } from "../components/window_runtime.js";
import { AlertRow } from "../hud/AlertRow.js";
import {
  buildDefaultOnboardingHint,
  computeAlertTopAnchorPx,
  computeBottomLaneBounds,
  computeHintBottomPx,
  computeOpenLaneBounds,
} from "../hud/hud_layout_math.js";
import {
  ObserverClockBar, ObserverWatchlistPopover,
  type ObserverClockSpeed, type PulseFeedRow, type WatchlistEntry,
} from "../hud/ObserverHudSuite.js";
import {
  HudErrorBanner, ObserverSideChrome, exitObserverPeek, isObserverPeekSession,
  notifyObserverPeekReadOnly, routeWatchEntityToShell, unwatchObserverEntity,
} from "./hud_overlays_observer.js";
import { OnboardingHintBanner, type OnboardingHintDescriptor } from "../hud/OnboardingHintBanner.js";
import { SeasonPauseBanner, type SeasonPausePayload } from "../hud/SeasonPauseBanner.js";
import { ToastStack, type ToastItem } from "../hud/ToastStack.js";
import type { ObserverSpeed } from "../turn/TurnControls.js";
import { resolveStorytellerPresetLabel } from "./storyteller_presets.js";
import {
  buildHudAlerts, buildPulseFeedRows, buildSpotlightEntries, buildWatchlistGroups, computePendingSig,
  createRunUntilState, evaluateRunUntilStop, normalizePausePreset, persistObserverAutoPause,
  readDismissedHint, saveDismissedHint, type RunUntilState,
} from "./hud_overlays_helpers.js";
import {
  applyAutoPausePreset, toggleAutoPauseTrigger,
  type AutoPausePresetId, type AutoPauseTriggerKey, type NamedAutoPausePresetId,
} from "./observer_auto_pause_presets.js";
import type { ObserverHotkeyAction } from "../hud/shell_hotkeys_helpers.js";
import { useSimSession } from "../hud/use_world_session.js";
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
  summary, player, errorMessage, onDismissError, onUpdateFrontend, observerRunning, activeSpeed,
  hasActiveOverlay, hideOnboardingHint = false, activeFullScreenKind: activeFullScreenKindProp, mapContextOpen = false,
  viewportWidth = 1920, leftWindowWidthPx = 0, mapBarHeightPx = 0,
  onSetObserverRunning, onSelectSpeed, onSelectMapLens, onNextSeason,
  onObserverModeChange, onOpenOverlay, onOpenWindow,
}: HudOverlaysMountProps) {
  const lang: UiLang =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  const [compact, setCompact] = useState<boolean>(() =>
    typeof window !== "undefined" ? window.innerHeight <= 768 || window.innerWidth <= 1366 : true,
  );
  const [hintDismissed, setHintDismissed] = useState<boolean>(readDismissedHint);
  const [snoozedAlerts, setSnoozedAlerts] = useState<ReadonlySet<string>>(() => new Set());
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const [pausePayload, setPausePayload] = useState<SeasonPausePayload | null>(null);
  const [watchlistOpen, setWatchlistOpen] = useState(false);
  const [followedPid, setFollowedPid] = useState("");
  const [spoilerSafe, setSpoilerSafe] = useState<boolean>(
    () => summary?.frontend.observer_auto_pause.spoiler_safe_duels ?? true,
  );
  const [pausePreset, setPausePreset] = useState<AutoPausePresetId>(() =>
    normalizePausePreset(summary?.frontend.observer_auto_pause.preset),
  );
  const [autoPauseConfig, setAutoPauseConfig] = useState<FrontendBlock["observer_auto_pause"] | null>(
    () => summary?.frontend.observer_auto_pause ?? null,
  );
  const { postCommand, activeOverlays } = useSimSession();
  const [observerData, setObserverData] = useState<ObserverDashboardView | null>(null);
  const [pendingModal, setPendingModal] = useState<PendingModalView | null>(null);
  const [runUntilState, setRunUntilState] = useState<RunUntilState | null>(null);
  const [obsRefreshNonce, setObsRefreshNonce] = useState(0);
  const lastAutoOpenedSigRef = useRef<string>("");
  const toastSeqRef = useRef(0);
  const followSeqRef = useRef(0);
  const autoPauseSeqRef = useRef(0);
  const autoPauseDraftRef = useRef<FrontendBlock["observer_auto_pause"] | null>(
    summary?.frontend.observer_auto_pause ?? null,
  );
  const hasActiveOverlayRef = useRef(hasActiveOverlay);
  hasActiveOverlayRef.current = hasActiveOverlay;
  const hasWorld = summary !== null && summary.living_count > 0;
  const seasonStamp = summary !== null ? `${summary.year}:${summary.season}` : "";

  useEffect(() => {
    if (worldResetNonce <= 0) return;
    setFollowedPid(""); setRunUntilState(null); setWatchlistOpen(false); setPausePayload(null);
    lastAutoOpenedSigRef.current = "";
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
    window.addEventListener("ttd:reset-seen-hints", onResetHints);
    return () => window.removeEventListener("ttd:reset-seen-hints", onResetHints);
  }, []);

  useEffect(() => { setSnoozedAlerts(new Set()); }, [seasonStamp]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setCompact(window.innerHeight <= 768 || window.innerWidth <= 1366);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  useEffect(() => {
    if (!hasWorld) {
      setObserverData(null);
      setPendingModal(null);
      return undefined;
    }
    let cancelled = false;
    void fetchWindowView<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
      { kind: "observer_dashboard" },
      { autoImportWorld: false },
    ).then((res) => { if (!cancelled) setObserverData(res); }).catch(() => undefined);
    void fetchWindowView<PendingModalView & { readonly kind: "pending_modal" }>(
      { kind: "pending_modal" },
      { autoImportWorld: false },
    ).then((res) => { if (!cancelled) setPendingModal(res); }).catch(() => undefined);
    return () => { cancelled = true; };
  }, [revision, hasWorld, obsRefreshNonce]);

  // Pause auto-advance & auto-open newly arriving blocking Z7 modals once per signature.
  useEffect(() => {
    const p = pendingModal?.payload;
    const sig = computePendingSig(pendingModal);
    if (sig.length === 0 || p === undefined || p.kind === "none") {
      lastAutoOpenedSigRef.current = "";
      return;
    }
    if (observerData?.observer_mode && p.kind === "life_over") return;
    if (sig === lastAutoOpenedSigRef.current) return;
    lastAutoOpenedSigRef.current = sig;
    onSetObserverRunning(false);
    setRunUntilState(null);
    if (p.kind === "perk_picker") onOpenOverlay("perk_picker", "", p);
    else if (p.kind === "way_glimpse") onOpenWindow("dao_do", "", "the_way");
    else if (p.kind === "tribulation_reward") onOpenWindow("tribulation", "", "");
    else onOpenOverlay("event_modal", "", p);
  }, [observerData?.observer_mode, onOpenOverlay, onOpenWindow, onSetObserverRunning, pendingModal]);

  // Real Observer `Run Until...` predicate & 40-season safety cap evaluator.
  useEffect(() => {
    if (runUntilState === null) return;
    if (!observerRunning) {
      setRunUntilState(null);
      return;
    }
    if (summary === null) return;
    const currentAbsSeason = summary.year * 4 + summary.season;
    const freshObserver =
      observerData !== null && observerData.year * 4 + observerData.season > runUntilState.startAbsSeason
        ? observerData
        : null;
    const check = evaluateRunUntilStop(runUntilState, currentAbsSeason, freshObserver);
    if (!check.stop) return;
    const predLabel = runUntilState.predicate.replace(/_/g, " ");
    setRunUntilState(null);
    onSetObserverRunning(false);
    window.dispatchEvent(
      new CustomEvent("ttd:toast", {
        detail: {
          kind: "notice",
          title:
            check.reason === "cap"
              ? uiText(lang, "Run Until paused at 40-season safety cap", "Tạm dừng tại giới hạn an toàn 40 mùa", "已达 40 季安全上限并暂停")
              : uiText(lang, `Run Until reached: ${predLabel}`, `Đã đạt điều kiện: ${predLabel}`, `已触发目标条件：${predLabel}`),
        },
      }),
    );
  }, [lang, observerData, observerRunning, onSetObserverRunning, runUntilState, summary]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onToast = (ev: Event): void => {
      const detail = (ev as CustomEvent<Partial<ToastItem>>).detail;
      if (detail === undefined || typeof detail.title !== "string" || detail.title.length === 0) return;
      toastSeqRef.current += 1;
      const item: ToastItem = {
        id: detail.id ?? `toast-${toastSeqRef.current}`,
        kind: detail.kind ?? "notice",
        title: detail.title,
        ...(detail.detail !== undefined ? { detail: detail.detail } : {}),
        ...(detail.iconUrl !== undefined ? { iconUrl: detail.iconUrl } : {}),
        ...(detail.durationMs !== undefined ? { durationMs: detail.durationMs } : {}),
      };
      playUiCue("toast_notify");
      setToasts((prev) => [...prev, item].slice(-12));
    };
    const onSeasonPause = (ev: Event): void => {
      const detail = (ev as CustomEvent<SeasonPausePayload | null>).detail;
      setPausePayload(detail ?? null);
    };
    const onMapCtx = (ev: Event): void => {
      if (hasActiveOverlayRef.current) return;
      const d = (ev as CustomEvent<Record<string, unknown> | undefined>).detail;
      if (d === undefined) return;
      const placeId = typeof d["placeId"] === "string" ? d["placeId"] : "";
      const provinceId = typeof d["provinceId"] === "string" ? d["provinceId"] : "";
      onOpenOverlay("map_context", placeId || provinceId, d);
    };
    window.addEventListener("ttd:toast", onToast);
    window.addEventListener("ttd:season-pause", onSeasonPause);
    window.addEventListener("ttd:map-context-menu", onMapCtx);
    return () => {
      window.removeEventListener("ttd:toast", onToast);
      window.removeEventListener("ttd:season-pause", onSeasonPause);
      window.removeEventListener("ttd:map-context-menu", onMapCtx);
    };
  }, [onOpenOverlay]);

  const dismissToast = useCallback((id: string) => {
    setToasts((prev) => prev.filter((t) => t.id !== id));
  }, []);

  const commitAutoPause = useCallback(
    (next: FrontendBlock["observer_auto_pause"], prev: FrontendBlock["observer_auto_pause"]): void => {
      const reqSeq = ++autoPauseSeqRef.current;
      autoPauseDraftRef.current = next;
      setAutoPauseConfig(next);
      setSpoilerSafe(next.spoiler_safe_duels);
      setPausePreset(normalizePausePreset(next.preset));
      void persistObserverAutoPause(
        summary,
        next,
        () => {
          if (autoPauseSeqRef.current !== reqSeq) return;
          autoPauseDraftRef.current = prev;
          setAutoPauseConfig(prev);
          setSpoilerSafe(prev.spoiler_safe_duels);
          setPausePreset(normalizePausePreset(prev.preset));
        },
        onUpdateFrontend,
      );
    },
    [onUpdateFrontend, summary],
  );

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
  const handleCycleStar = useCallback((_kind: string, id: string, nextStar: 1 | 2): void => {
    void postCommand({ kind: "world_misc_op", op: "set_watch_star", target_id: id, aux_id: String(nextStar), flag: null })
      .then((reply) => { if (reply.kind !== "error" && reply.kind !== "sim_fault") setObsRefreshNonce((n) => n + 1); });
  }, [postCommand]);

  const handleSpectateReplay = useCallback(
    (replayId: string): void => {
      void postCommand({ kind: "replay_spectator_fight", replay_id: replayId }).then((reply) => {
        if (reply.kind === "fight_playback") {
          onOpenWindow("fight", reply.fight_id || replayId, "playback");
        } else if (reply.kind === "error") {
          window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError({ ok: false, message: reply.error.message, errorCode: reply.error.code }, lang) } }));
        } else if (reply.kind === "sim_fault") {
          window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError({ ok: false, message: reply.reason, errorCode: "sim_fault" }, lang) } }));
        }
      });
    },
    [lang, onOpenWindow, postCommand],
  );

  const handleFollowSpotlight = useCallback(
    (pid: string): void => {
      const next = followedPid === pid ? "" : pid;
      setFollowedPid(next);
      const mySeq = ++followSeqRef.current;
      if (next.length === 0) return;
      void fetchWindowView<CharacterView & { readonly kind: "character_detail" }>(
        { kind: "character_detail", person_id: next },
        { autoImportWorld: false },
      )
        .then((ch) => {
          if (followSeqRef.current !== mySeq) return null;
          const loc = ch.location_id;
          if (!loc) return null;
          return fetchWindowView<PlaceDetailView & { readonly kind: "place_detail" }>(
            { kind: "place_detail", place_id: loc },
            { autoImportWorld: false },
          );
        })
        .then((pl) => {
          if (followSeqRef.current !== mySeq) return;
          if (pl !== null && pl.tile !== null) jumpToProvinceTile(pl.tile, 8);
        })
        .catch(() => undefined);
    },
    [followedPid],
  );

  const alerts = useMemo(
    () => buildHudAlerts(lang, pendingModal, player, errorMessage, snoozedAlerts),
    [errorMessage, lang, pendingModal, player, snoozedAlerts],
  );

  const hostFullScreenKind = useActiveFullScreenKind();
  const effectiveFullScreenKind = activeFullScreenKindProp ?? hostFullScreenKind;
  const isMapContextOpen = mapContextOpen || activeOverlays.some((o) => o.id === "map_context");
  const onboardingHint = useMemo<OnboardingHintDescriptor | null>(() => {
    if (!hasWorld || !newPlayerHints || hintDismissed || hasActiveOverlay || hideOnboardingHint || effectiveFullScreenKind !== null || isMapContextOpen || observerData?.observer_mode) return null;
    return buildDefaultOnboardingHint(lang);
  }, [effectiveFullScreenKind, hasActiveOverlay, hasWorld, hideOnboardingHint, hintDismissed, isMapContextOpen, lang, newPlayerHints, observerData?.observer_mode]);

  const isObserverActive = Boolean(observerData?.observer_mode);
  const isObserverPeek = isObserverPeekSession(observerData?.observer_mode, summary);
  const observerSandboxOn =
    Boolean(observerData?.sandbox_enabled) || observerData?.storyteller_preset === "sandbox";
  const observerArcEntries: readonly WatchlistEntry[] = useMemo(
    () => (observerData?.arcs ?? []).map((a) => ({ id: a.id, name: a.name, subtitle: a.subtitle, starLevel: a.star_level >= 2 ? 2 : 1 })),
    [observerData?.arcs],
  );
  const observerMemorialEntries: readonly WatchlistEntry[] = useMemo(
    () => (observerData?.memorials ?? []).map((m) => ({ id: m.id, name: m.name, subtitle: m.subtitle, starLevel: m.star_level >= 2 ? 2 : 1 })),
    [observerData?.memorials],
  );
  const routeWatchEntity = useCallback(
    (kind: string, id: string): void => routeWatchEntityToShell(kind, id, onOpenOverlay, onOpenWindow),
    [onOpenOverlay, onOpenWindow],
  );
  useEffect(() => { onObserverModeChange?.(isObserverActive); }, [isObserverActive, onObserverModeChange]);
  useEffect(() => { if (isObserverPeek) onSetObserverRunning(false); }, [isObserverPeek, observerRunning, onSetObserverRunning]);

  const topAnchor = computeAlertTopAnchorPx(devMode);
  const lane = computeOpenLaneBounds(viewportWidth, leftWindowWidthPx);
  const bottomLane = computeBottomLaneBounds(viewportWidth);
  const hintBottomPx = computeHintBottomPx(mapBarHeightPx, compact);
  const dateLabel = summary !== null ? `Y${summary.year} · ${formatSeason(summary.season, lang)}` : uiText(lang, "No World", "Chưa tải", "未载入世界");
  const clockSpeed: ObserverClockSpeed = !observerRunning ? "pause" : activeSpeed;
  const spotlightEntries = useMemo(() => buildSpotlightEntries(observerData, lang), [lang, observerData]);
  const watchlist = useMemo(() => buildWatchlistGroups(observerData), [observerData]);

  // Wire Observer Mode map hotkeys (`1`/`2`/`3`/`.`/`]`/`O`).
  useEffect(() => {
    if (typeof window === "undefined" || !isObserverActive) return undefined;
    const onObsHotkey = (ev: Event): void => {
      const action = (ev as CustomEvent<ObserverHotkeyAction>).detail;
      if (action === undefined) return;
      if (action.type === "speed" && action.speed !== "pause") {
        if (isObserverPeek) { notifyObserverPeekReadOnly(lang); return; }
        onSelectSpeed(action.speed);
        onSetObserverRunning(true);
      } else if (action.type === "step") {
        if (isObserverPeek) { notifyObserverPeekReadOnly(lang); return; }
        setRunUntilState(null);
        setPausePayload(null);
        onNextSeason(true);
      } else if (action.type === "toggle_run") {
        if (isObserverPeek) { notifyObserverPeekReadOnly(lang); return; }
        onSetObserverRunning(!observerRunning);
      } else if (action.type === "toggle_watchlist") {
        setWatchlistOpen((v) => !v);
      } else if (action.type === "cycle_spotlight" && spotlightEntries.length > 0) {
        const idx = spotlightEntries.findIndex((e) => e.pid === followedPid);
        const nextEntry = spotlightEntries[(idx + 1) % spotlightEntries.length];
        if (nextEntry !== undefined) handleFollowSpotlight(nextEntry.pid);
      }
    };
    window.addEventListener("ttd:observer-hotkey", onObsHotkey);
    return () => window.removeEventListener("ttd:observer-hotkey", onObsHotkey);
  }, [followedPid, handleFollowSpotlight, isObserverActive, isObserverPeek, lang, observerRunning, onNextSeason, onSelectSpeed, onSetObserverRunning, spotlightEntries]);
  const pulseFeed = useMemo<PulseFeedRow[]>(
    () => buildPulseFeedRows(observerData, dateLabel),
    [dateLabel, observerData],
  );

  return (
    <>
      {/* Unified top flex stack centered inside open map lane (`78px`/`108px`, clears left window & right rail) */}
      <div style={{ position: "absolute", top: topAnchor, left: isObserverActive ? 12 : lane.leftPx, right: isObserverActive ? "calc(var(--ttd-rail-width, 222px) + 24px)" : lane.rightPx, display: "flex", flexDirection: "column", alignItems: "center", gap: 6, zIndex: "var(--ttd-z-hud-stack, 34)", pointerEvents: "none" }}>
        <div style={{ width: "100%", display: "flex", flexWrap: compact ? "wrap" : "nowrap", alignItems: "flex-start", justifyContent: isObserverActive ? "space-between" : "center", gap: 8, pointerEvents: "none" }}>
          {isObserverActive && (
            <div style={{ position: "relative", pointerEvents: "none" }}>
              <ObserverClockBar
                speed={clockSpeed} dateLabel={dateLabel} peekOnly={isObserverPeek}
                {...(observerData?.storyteller_preset !== undefined ? { eraLabel: resolveStorytellerPresetLabel(observerData.storyteller_preset, lang) } : {})}
                sandboxMode={observerSandboxOn} runUntilActive={runUntilState !== null}
                watchCount={observerData?.watched.length ?? 0} busy={busy} locale={locale}
                onExitPeek={() => exitObserverPeek(lang, () => { onSetObserverRunning(false); setObsRefreshNonce((n) => n + 1); })}
                onSelectSpeed={(sp) => {
                  if (isObserverPeek) { notifyObserverPeekReadOnly(lang); return; }
                  if (sp === "pause") { setRunUntilState(null); onSetObserverRunning(false); }
                  else { onSelectSpeed(sp); onSetObserverRunning(true); }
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
                  onSetObserverRunning(true);
                  const predLabel = predicate.replace(/_/g, " ");
                  window.dispatchEvent(new CustomEvent("ttd:toast", {
                    detail: { kind: "notice", title: uiText(lang, `Running until: ${predLabel}`, `Đang chạy tới: ${predLabel}`, `运行至：${predLabel}`) },
                  }));
                }}
                onToggleWatchlist={() => setWatchlistOpen((v) => !v)}
                onOpenLegends={() => onOpenWindow("world_legends", "", "")}
                onToggleGodDrawer={() => onOpenOverlay("god_mode")}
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
                    autoPausePreset={pausePreset}
                    autoPauseConfig={autoPauseConfig}
                    spoilerSafeDuels={spoilerSafe}
                    locale={locale}
                    onChangePreset={handleChangePreset}
                    onToggleTrigger={handleToggleTrigger}
                    onToggleSpoilerSafe={handleToggleSpoilerSafe}
                    onCycleStar={handleCycleStar}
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

        {pausePayload !== null && (
          <div style={{ zIndex: 2, pointerEvents: "none" }}>
            <SeasonPauseBanner
              payload={{ ...pausePayload, spoilerSafeDefault: spoilerSafe }}
              compact={compact}
              locale={locale}
              onResume={() => {
                setPausePayload(null);
                if (isObserverActive) onSetObserverRunning(true);
              }}
              onStep={() => {
                setPausePayload(null);
                onNextSeason(isObserverActive);
              }}
              onSpectate={handleSpectateReplay}
              onInspectEntity={routeWatchEntity}
              onToggleSpoilerSafe={handleToggleSpoilerSafe}
              onDismiss={() => setPausePayload(null)}
            />
          </div>
        )}
      </div>

      {isObserverActive && (
        <ObserverSideChrome
          spotlightEntries={spotlightEntries}
          followedPid={followedPid}
          locale={locale}
          topAnchor={topAnchor}
          compact={compact}
          mapBarHeightPx={mapBarHeightPx}
          dateLabel={dateLabel}
          livingCount={observerData?.living_count ?? summary?.living_count ?? 0}
          {...(observerData !== null ? {
            activeWarCount: observerData.active_war_count,
            activeDramaCount: observerData.active_drama_count,
            activeMarketCount: observerData.active_market_count,
          } : {})}
          pulseFeed={pulseFeed}
          onFollow={handleFollowSpotlight}
          onLocateTomb={(_pid, placeId) => onOpenOverlay("places_panel", placeId)}
          onOpenWatchlist={() => setWatchlistOpen(true)}
          onOpenOverlay={onOpenOverlay}
          {...(onSelectMapLens !== undefined ? { onSelectMapLens } : {})}
          onOpenWindow={onOpenWindow}
        />
      )}

      <ToastStack toasts={toasts} deferred={hasActiveOverlay} compact={compact} reducedMotion={reducedMotion} locale={locale} onDismiss={dismissToast} />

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
