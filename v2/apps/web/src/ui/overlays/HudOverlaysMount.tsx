/**
 * Non-intrusive mount layer wiring the 8 HUD & Observer Mode widgets live on the map shell:
 * - Always-available HUD feedback: `AlertRow`, `SeasonPauseBanner`, `ToastStack`, `OnboardingHintBanner`
 * - Observer Mode chrome: `ObserverClockBar`, `ObserverSpotlightStrip`, `ObserverWatchlistPopover`, `ObserverWorldPulseDock`
 *
 * Named exports only so `overlay_registry.ts` skips this mount helper.
 * Strictly zero raw `#hex` literals, `fontSize >= 10px`, and dual 720p/1080p safe spacing.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type {
  CharacterView,
  FrontendBlock,
  ObserverDashboardView,
  PendingModalView,
  PlaceDetailView,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { PSEUDO_LOCALE } from "../../l10n/index.js";
import { formatSeason, uiText, type UiLang } from "../components/panel_styles.js";
import {
  fetchWindowView,
  formatUserCommandError,
  jumpToProvinceTile,
} from "../components/window_runtime.js";
import { AlertRow } from "../hud/AlertRow.js";
import {
  ObserverClockBar,
  ObserverWatchlistPopover,
  type ObserverClockSpeed,
  type PulseFeedRow,
  type WatchlistEntry,
} from "../hud/ObserverHudSuite.js";
import {
  HudErrorBanner,
  ObserverSideChrome,
  routeWatchEntityToShell,
  unwatchObserverEntity,
} from "./hud_overlays_observer.js";
import {
  OnboardingHintBanner,
  type OnboardingHintDescriptor,
} from "../hud/OnboardingHintBanner.js";
import {
  SeasonPauseBanner,
  type SeasonPausePayload,
} from "../hud/SeasonPauseBanner.js";
import { ToastStack, type ToastItem } from "../hud/ToastStack.js";
import type { ObserverSpeed } from "../turn/TurnControls.js";
import { resolveStorytellerPresetLabel } from "./storyteller_presets.js";
import {
  buildHudAlerts,
  buildSpotlightEntries,
  buildWatchlistGroups,
  classifyHeadline,
  computePendingSig,
  evaluateRunUntilStop,
  normalizePausePreset,
  persistObserverAutoPause,
  readDismissedHint,
  saveDismissedHint,
  type RunUntilState,
} from "./hud_overlays_helpers.js";
import { useSimSession } from "../hud/use_world_session.js";

export interface HudOverlaysMountProps {
  readonly locale: string;
  readonly devMode: boolean;
  readonly busy: boolean;
  readonly reducedMotion: boolean;
  readonly revision: number;
  readonly summary: WorldSummaryView | null;
  readonly player: CharacterView | null;
  readonly errorMessage: string | null;
  readonly onDismissError?: () => void;
  readonly onUpdateFrontend?: (next: FrontendBlock) => Promise<void>;
  readonly observerRunning: boolean;
  readonly activeSpeed: ObserverSpeed;
  readonly hasActiveOverlay: boolean;
  readonly onSetObserverRunning: (running: boolean) => void;
  readonly onSelectSpeed: (speed: ObserverSpeed) => void;
  readonly onNextSeason: (observerOnly?: boolean) => void;
  readonly onObserverModeChange?: (active: boolean) => void;
  readonly onOpenOverlay: (id: string, subject?: string, payload?: unknown) => void;
  readonly onOpenWindow: (kind: string, subject?: string, section?: string) => void;
}

/** Mounts live HUD notifications, contextual onboarding hint, alerts, and Observer Mode chrome. */
export function HudOverlaysMount({
  locale,
  devMode,
  busy,
  reducedMotion,
  revision,
  summary,
  player,
  errorMessage,
  onDismissError,
  onUpdateFrontend,
  observerRunning,
  activeSpeed,
  hasActiveOverlay,
  onSetObserverRunning,
  onSelectSpeed,
  onNextSeason,
  onObserverModeChange,
  onOpenOverlay,
  onOpenWindow,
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
  const [pausePreset, setPausePreset] = useState<"quiet" | "story" | "everything">(() =>
    normalizePausePreset(summary?.frontend.observer_auto_pause.preset),
  );
  const { postCommand } = useSimSession();
  const [observerData, setObserverData] = useState<ObserverDashboardView | null>(null);
  const [pendingModal, setPendingModal] = useState<PendingModalView | null>(null);
  const [runUntilState, setRunUntilState] = useState<RunUntilState | null>(null);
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

  // Hydrate observer auto-pause prefs strictly from `summary.frontend.observer_auto_pause` (`RC08-P1-17`).
  useEffect(() => {
    const auto = summary?.frontend.observer_auto_pause;
    if (auto === undefined) return;
    autoPauseDraftRef.current = auto;
    setSpoilerSafe(auto.spoiler_safe_duels);
    setPausePreset(normalizePausePreset(auto.preset));
  }, [summary?.frontend.observer_auto_pause.preset, summary?.frontend.observer_auto_pause.spoiler_safe_duels]);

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
  }, [revision, hasWorld]);

  // Pause auto-advance & auto-open newly arriving blocking Z7 modals once per signature (`RC608-P0-03`).
  useEffect(() => {
    const p = pendingModal?.payload;
    const sig = computePendingSig(pendingModal);
    if (sig.length === 0 || p === undefined || p.kind === "none") {
      lastAutoOpenedSigRef.current = "";
      return;
    }
    if (sig === lastAutoOpenedSigRef.current) return;
    lastAutoOpenedSigRef.current = sig;
    onSetObserverRunning(false);
    setRunUntilState(null);
    if (p.kind === "perk_picker") onOpenOverlay("perk_picker");
    else if (p.kind === "way_glimpse") onOpenWindow("dao_do", "", "the_way");
    else if (p.kind === "tribulation_reward") onOpenWindow("tribulation", "", "");
    else onOpenOverlay("event_modal");
  }, [onOpenOverlay, onOpenWindow, onSetObserverRunning, pendingModal]);

  // Real Observer `Run Until...` predicate & 40-season safety cap evaluator (`RC608-P1-13`).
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
      // Defense-in-depth: ignore map right-click when settings/fullscreen/modal is covering the map (`RC08-P3-04`).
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

  const handleToggleSpoilerSafe = useCallback(
    (enabled: boolean): void => {
      const prev = autoPauseDraftRef.current ?? summary?.frontend.observer_auto_pause ?? null;
      if (prev === null) return;
      const merged: FrontendBlock["observer_auto_pause"] = { ...prev, spoiler_safe_duels: enabled };
      const reqSeq = ++autoPauseSeqRef.current;
      autoPauseDraftRef.current = merged;
      setSpoilerSafe(enabled);
      void persistObserverAutoPause(
        summary,
        merged,
        () => {
          if (autoPauseSeqRef.current !== reqSeq) return;
          autoPauseDraftRef.current = prev;
          setSpoilerSafe(prev.spoiler_safe_duels);
        },
        onUpdateFrontend,
      );
    },
    [onUpdateFrontend, summary],
  );

  const handleChangePreset = useCallback(
    (preset: "quiet" | "story" | "everything"): void => {
      const prev = autoPauseDraftRef.current ?? summary?.frontend.observer_auto_pause ?? null;
      if (prev === null) return;
      const merged: FrontendBlock["observer_auto_pause"] = { ...prev, preset };
      const reqSeq = ++autoPauseSeqRef.current;
      autoPauseDraftRef.current = merged;
      setPausePreset(preset);
      void persistObserverAutoPause(
        summary,
        merged,
        () => {
          if (autoPauseSeqRef.current !== reqSeq) return;
          autoPauseDraftRef.current = prev;
          setPausePreset(normalizePausePreset(prev.preset));
        },
        onUpdateFrontend,
      );
    },
    [onUpdateFrontend, summary],
  );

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

  const onboardingHint = useMemo<OnboardingHintDescriptor | null>(() => {
    if (!hasWorld || hintDismissed || hasActiveOverlay || observerData?.observer_mode) return null;
    return {
      id: "map-intro-v1",
      text: uiText(
        lang,
        "Click any province to inspect, right-click for quick actions, or press C / D / F1 for Character, Đạo Đồ & Wiki.",
        "Nhấp châu quận để xem chi tiết, nhấp phải để mở thao tác nhanh, hoặc nhấn C / D / F1 để mở Nhân Vật, Đạo Đồ & Bách Khoa.",
        "点击州郡查看详情，右键打开快捷操作，或按 C / D / F1 打开人物、道图与百科。",
      ),
      wikiTarget: "getting_started",
    };
  }, [hasActiveOverlay, hasWorld, hintDismissed, lang, observerData?.observer_mode]);

  const isObserverActive = Boolean(observerData?.observer_mode);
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

  const topAnchor = devMode ? 88 : 58;
  const dateLabel = summary !== null ? `Y${summary.year} · ${formatSeason(summary.season, lang)}` : uiText(lang, "No World", "Chưa tải", "未载入世界");
  const clockSpeed: ObserverClockSpeed = !observerRunning ? "pause" : activeSpeed;
  const spotlightEntries = useMemo(() => buildSpotlightEntries(observerData, lang), [lang, observerData]);
  const watchlist = useMemo(() => buildWatchlistGroups(observerData), [observerData]);
  const pulseFeed = useMemo<PulseFeedRow[]>(
    () => (observerData?.recent_headlines ?? []).map((headline, idx) => ({ id: `pulse-${idx}`, category: classifyHeadline(headline), headline, dateLabel })),
    [dateLabel, observerData?.recent_headlines],
  );

  return (
    <>
      {/* Unified top flex stack preventing 720p collisions between ClockBar, AlertRow, and SeasonPauseBanner (`RC508-P1-12`, `RC608-P2-07`, `RC15-8A-P1-07`). */}
      <div style={{ position: "absolute", top: topAnchor, left: 12, right: "calc(var(--ttd-rail-width, 118px) + 24px)", display: "flex", flexDirection: "column", alignItems: "center", gap: 6, zIndex: "var(--ttd-z-hud-stack, 34)", pointerEvents: "none" }}>
        <div style={{ width: "100%", display: "flex", flexWrap: compact ? "wrap" : "nowrap", alignItems: "flex-start", justifyContent: isObserverActive ? "space-between" : "center", gap: 8, pointerEvents: "none" }}>
          {isObserverActive && (
            <div style={{ position: "relative", pointerEvents: "none" }}>
              <ObserverClockBar
                speed={clockSpeed}
                dateLabel={dateLabel}
                {...(observerData?.storyteller_preset !== undefined
                  ? { eraLabel: resolveStorytellerPresetLabel(observerData.storyteller_preset, lang) }
                  : {})}
                sandboxMode={observerSandboxOn}
                runUntilActive={runUntilState !== null}
                watchCount={observerData?.watched.length ?? 0}
                busy={busy}
                locale={locale}
                onSelectSpeed={(sp) => {
                  if (sp === "pause") {
                    setRunUntilState(null);
                    onSetObserverRunning(false);
                  } else {
                    onSelectSpeed(sp);
                    onSetObserverRunning(true);
                  }
                }}
                onStep={() => {
                  setRunUntilState(null);
                  setPausePayload(null);
                  onNextSeason(true);
                }}
                onRunUntil={(predicate) => {
                  if (predicate === "next_watched_event" && (observerData?.watched.length ?? 0) === 0) {
                    window.dispatchEvent(new CustomEvent("ttd:toast", {
                      detail: { kind: "warning", title: uiText(lang, "Add a watched entity first to run until a watched event.", "Hãy theo dõi ít nhất một mục tiêu trước.", "请先关注至少一个目标再运行。") },
                    }));
                    return;
                  }
                  setPausePayload(null);
                  const startAbsSeason = summary !== null ? summary.year * 4 + summary.season : 0;
                  setRunUntilState({
                    predicate,
                    startAbsSeason,
                    baselineHeadlineCount: observerData?.recent_headlines.length ?? 0,
                    baselineArcCount: observerData?.arcs.length ?? 0,
                    baselinePreset: observerData?.storyteller_preset ?? "",
                    ...(observerData?.total_events_count !== undefined
                      ? { baselineTotalEvents: observerData.total_events_count }
                      : {}),
                    baselineEraId: observerData?.active_era_id ?? null,
                    baselineHeadHeadline: observerData?.recent_headlines[0] ?? "",
                  });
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
                    spoilerSafeDuels={spoilerSafe}
                    locale={locale}
                    onChangePreset={handleChangePreset}
                    onToggleSpoilerSafe={handleToggleSpoilerSafe}
                    onRemove={(kind, id) => unwatchObserverEntity(kind, id, lang)}
                    onSelectEntity={routeWatchEntity}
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
          dateLabel={dateLabel}
          livingCount={observerData?.living_count ?? summary?.living_count ?? 0}
          pulseFeed={pulseFeed}
          onFollow={handleFollowSpotlight}
          onOpenWindow={onOpenWindow}
        />
      )}

      <ToastStack toasts={toasts} deferred={hasActiveOverlay} compact={compact} reducedMotion={reducedMotion} locale={locale} onDismiss={dismissToast} />

      {onboardingHint !== null && (
        <div style={{ position: "absolute", bottom: compact ? 98 : 106, left: "50%", transform: "translateX(-50%)", maxWidth: "min(680px, calc(100vw - 440px))", zIndex: 22, pointerEvents: "none" }}>
          <OnboardingHintBanner
            hint={onboardingHint}
            compact={compact}
            locale={locale}
            onOpenWiki={(slug) => onOpenWindow("wiki", slug, "Wiki")}
            onDismiss={() => {
              playUiCue("button_click");
              saveDismissedHint();
              setHintDismissed(true);
            }}
          />
        </div>
      )}
    </>
  );
}
