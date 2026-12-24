/**
 * Non-intrusive mount layer wiring the 8 new HUD & Observer Mode widgets live on the map shell:
 * - Always-available HUD feedback: `AlertRow`, `SeasonPauseBanner`, `ToastStack`, `OnboardingHintBanner`
 * - Observer Mode chrome: `ObserverClockBar`, `ObserverSpotlightStrip`, `ObserverWatchlistPopover`, `ObserverWorldPulseDock`
 *
 * Named exports only so `overlay_registry.ts` skips this mount helper.
 * Strictly zero raw `#hex` literals, `fontSize >= 10px`, and dual 720p/1080p safe spacing.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type {
  CharacterView,
  ObserverDashboardView,
  PendingModalView,
  WorldSummaryView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { formatSeason, uiText, type UiLang } from "../components/panel_styles.js";
import { fetchWindowView } from "../components/window_runtime.js";
import { AlertRow, type HudAlertItem } from "../hud/AlertRow.js";
import {
  ObserverClockBar,
  ObserverSpotlightStrip,
  ObserverWatchlistPopover,
  ObserverWorldPulseDock,
  type ObserverClockSpeed,
  type PulseFeedRow,
  type SpotlightEntry,
  type WatchlistEntry,
} from "../hud/ObserverHudSuite.js";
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

const HINT_STORAGE_KEY = "ttd2_onboarding_hint_dismissed_v1";

export interface HudOverlaysMountProps {
  readonly locale: string;
  readonly devMode: boolean;
  readonly busy: boolean;
  readonly reducedMotion: boolean;
  readonly revision: number;
  readonly summary: WorldSummaryView | null;
  readonly player: CharacterView | null;
  readonly errorMessage: string | null;
  readonly observerRunning: boolean;
  readonly activeSpeed: ObserverSpeed;
  readonly hasActiveOverlay: boolean;
  readonly onSetObserverRunning: (running: boolean) => void;
  readonly onSelectSpeed: (speed: ObserverSpeed) => void;
  readonly onNextSeason: () => void;
  readonly onOpenOverlay: (id: string, subject?: string, payload?: unknown) => void;
  readonly onOpenWindow: (kind: string, subject?: string, title?: string) => void;
}

function readDismissedHint(): boolean {
  if (typeof window === "undefined") return false;
  try {
    return window.localStorage.getItem(HINT_STORAGE_KEY) === "1";
  } catch {
    return false;
  }
}

function saveDismissedHint(): void {
  if (typeof window === "undefined") return;
  try {
    window.localStorage.setItem(HINT_STORAGE_KEY, "1");
  } catch {
    // Ignore storage denial in private/headless modes.
  }
}

function classifyHeadline(line: string): PulseFeedRow["category"] {
  const low = line.toLowerCase();
  if (low.includes("war") || low.includes("battle") || low.includes("duel") || low.includes("chiến")) return "wars";
  if (low.includes("market") || low.includes("trade") || low.includes("auction") || low.includes("thương")) return "economy";
  if (low.includes("divine") || low.includes("heaven") || low.includes("thiên")) return "divine";
  if (low.includes("ascend") || low.includes("die") || low.includes("realm") || low.includes("đột phá")) return "cast";
  return "dramas";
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
  observerRunning,
  activeSpeed,
  hasActiveOverlay,
  onSetObserverRunning,
  onSelectSpeed,
  onNextSeason,
  onOpenOverlay,
  onOpenWindow,
}: HudOverlaysMountProps) {
  const lang: UiLang = locale === "vi" ? "vi" : locale === "zh_CN" ? "zh_CN" : "en";
  const [compact, setCompact] = useState<boolean>(() =>
    typeof window !== "undefined" ? window.innerHeight <= 768 : true,
  );
  const [hintDismissed, setHintDismissed] = useState<boolean>(readDismissedHint);
  const [snoozedAlerts, setSnoozedAlerts] = useState<ReadonlySet<string>>(() => new Set());
  const [toasts, setToasts] = useState<ToastItem[]>([]);
  const [pausePayload, setPausePayload] = useState<SeasonPausePayload | null>(null);
  const [watchlistOpen, setWatchlistOpen] = useState(false);
  const [followedPid, setFollowedPid] = useState("");
  const [spoilerSafe, setSpoilerSafe] = useState(false);
  const [pausePreset, setPausePreset] = useState<"quiet" | "story" | "everything">("story");
  const [observerData, setObserverData] = useState<ObserverDashboardView | null>(null);
  const [pendingModal, setPendingModal] = useState<PendingModalView | null>(null);
  const [clockTenXSelected, setClockTenXSelected] = useState(false);
  const toastSeqRef = useRef(0);
  const hasWorld = summary !== null && summary.living_count > 0;

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setCompact(window.innerHeight <= 768);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  // Poll lightweight live state on revision changes only once a world is loaded.
  // Passing `{ autoImportWorld: false }` ensures passive HUD polling never auto-imports Y200.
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
    )
      .then((res) => {
        if (!cancelled) setObserverData(res);
      })
      .catch(() => undefined);
    void fetchWindowView<PendingModalView & { readonly kind: "pending_modal" }>(
      { kind: "pending_modal" },
      { autoImportWorld: false },
    )
      .then((res) => {
        if (!cancelled) setPendingModal(res);
      })
      .catch(() => undefined);
    return () => {
      cancelled = true;
    };
  }, [revision, hasWorld]);

  // Listen for decoupled DOM CustomEvents emitted by overlays/windows (`ttd:toast`, `ttd:season-pause`).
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
      setToasts((prev) => [item, ...prev].slice(0, 6));
    };
    const onSeasonPause = (ev: Event): void => {
      const detail = (ev as CustomEvent<SeasonPausePayload | null>).detail;
      setPausePayload(detail ?? null);
    };
    window.addEventListener("ttd:toast", onToast);
    window.addEventListener("ttd:season-pause", onSeasonPause);
    return () => {
      window.removeEventListener("ttd:toast", onToast);
      window.removeEventListener("ttd:season-pause", onSeasonPause);
    };
  }, []);

  const dismissToast = useCallback((id: string) => {
    setToasts((prev) => prev.filter((t) => t.id !== id));
  }, []);

  const alerts = useMemo<HudAlertItem[]>(() => {
    const list: HudAlertItem[] = [];
    const payload = pendingModal?.payload;
    if (payload !== undefined) {
      if (payload.kind === "event") {
        list.push({
          id: `pending-event-${payload.event_id}`,
          severity: "blocking",
          iconKey: "event",
          title: payload.title,
          summary: uiText(lang, "Pending narrative choice", "Sự kiện đang chờ quyết định"),
          targetWindow: "overlay:event_modal",
          snoozable: false,
        });
      } else if (payload.kind === "mercy") {
        list.push({
          id: `pending-mercy-${payload.fight_id}`,
          severity: "blocking",
          iconKey: "combat",
          title: uiText(lang, `Fate of ${payload.opponent_name}`, `Định đoạt ${payload.opponent_name}`),
          targetWindow: "overlay:event_modal",
          snoozable: false,
        });
      } else if (payload.kind === "perk_picker") {
        list.push({
          id: "pending-perk",
          severity: "opportunity",
          iconKey: "perk",
          title: uiText(lang, "Destiny Perk Available", "Có Thiên Phú Chờ Chọn"),
          summary: payload.prompt,
          targetWindow: "overlay:perk_picker",
        });
      } else if (payload.kind === "life_over") {
        list.push({
          id: "pending-life-over",
          severity: "blocking",
          iconKey: "succession",
          title: uiText(lang, `${payload.person_name} — Life Concluded`, `${payload.person_name} — Đời Khép Lại`),
          summary: payload.death_cause,
          targetWindow: "overlay:event_modal",
          snoozable: false,
        });
      }
    }
    if (player !== null && player.alive && player.lifespan_max > 0) {
      const ratio = (player.lifespan_max - player.age) / player.lifespan_max;
      if (ratio < 0.15) {
        list.push({
          id: "low-lifespan",
          severity: "warning",
          iconKey: "lifespan",
          title: uiText(lang, "Lifespan Waning", "Thọ Nguyên Sắp Cạn"),
          summary: `${Math.max(0, Math.round(player.lifespan_max - player.age))}y`,
          targetWindow: "character",
          targetSubject: player.person_id,
        });
      }
    }
    if (errorMessage !== null && errorMessage.length > 0) {
      list.push({
        id: "runtime-error",
        severity: "warning",
        iconKey: "tribulation",
        title: uiText(lang, "Host Notice", "Thông Báo Hệ Thống"),
        summary: errorMessage,
      });
    }
    return list.filter((a) => !snoozedAlerts.has(a.id));
  }, [errorMessage, lang, pendingModal, player, snoozedAlerts]);

  const onboardingHint = useMemo<OnboardingHintDescriptor | null>(() => {
    if (hintDismissed || hasActiveOverlay || observerData?.observer_mode) return null;
    return {
      id: "map-intro-v1",
      text: uiText(
        lang,
        "Click any province to inspect, right-click for quick actions, or press C / T / F1 for Character, Đạo Đồ & Wiki.",
        "Nhấp châu quận để xem chi tiết, nhấp phải để mở thao tác nhanh, hoặc nhấn C / T / F1 để mở Nhân Vật, Đạo Đồ & Bách Khoa.",
      ),
      wikiTarget: "getting_started",
    };
  }, [hasActiveOverlay, hintDismissed, lang, observerData?.observer_mode]);

  const isObserverActive = Boolean(observerData?.observer_mode);
  const topAnchor = devMode ? 88 : 58;

  const dateLabel =
    summary !== null
      ? `Y${summary.year} · ${formatSeason(summary.season, lang)}`
      : uiText(lang, "No World", "Chưa tải");

  // Reset local 10x indicator whenever shell speed leaves 4x (the fastest supported shell step).
  useEffect(() => {
    if (activeSpeed !== "4x" && clockTenXSelected) {
      setClockTenXSelected(false);
    }
  }, [activeSpeed, clockTenXSelected]);

  const clockSpeed: ObserverClockSpeed = !observerRunning
    ? "pause"
    : activeSpeed === "4x"
      ? clockTenXSelected
        ? "10x"
        : "4x"
      : "1x";

  const spotlightEntries = useMemo<SpotlightEntry[]>(() => {
    return (observerData?.watched ?? [])
      .filter((w) => w.target_kind === "person")
      .slice(0, 4)
      .map((w) => ({
        pid: w.target_id,
        name: w.label,
        realmLabel: w.detail || uiText(lang, "Watched", "Đang theo dõi"),
        alive: true,
      }));
  }, [lang, observerData?.watched]);

  const watchlistNpcs = useMemo<WatchlistEntry[]>(
    () =>
      (observerData?.watched ?? [])
        .filter((w) => w.target_kind === "person")
        .map((w) => ({ id: w.target_id, name: w.label, subtitle: w.detail, starLevel: 1 })),
    [observerData?.watched],
  );
  const watchlistSects = useMemo<WatchlistEntry[]>(
    () =>
      (observerData?.watched ?? [])
        .filter((w) => w.target_kind === "sect")
        .map((w) => ({ id: w.target_id, name: w.label, subtitle: w.detail, starLevel: 1 })),
    [observerData?.watched],
  );
  const watchlistPlaces = useMemo<WatchlistEntry[]>(
    () =>
      (observerData?.watched ?? [])
        .filter((w) => w.target_kind === "place")
        .map((w) => ({ id: w.target_id, name: w.label, subtitle: w.detail, starLevel: 1 })),
    [observerData?.watched],
  );

  const pulseFeed = useMemo<PulseFeedRow[]>(
    () =>
      (observerData?.recent_headlines ?? []).map((headline, idx) => ({
        id: `pulse-${idx}`,
        category: classifyHeadline(headline),
        headline,
        dateLabel,
      })),
    [dateLabel, observerData?.recent_headlines],
  );

  return (
    <>
      {/* Top-center Alert Row (Z1a) */}
      {alerts.length > 0 && (
        <div
          style={{
            position: "absolute",
            top: topAnchor,
            left: "50%",
            transform: "translateX(-50%)",
            zIndex: 27,
            pointerEvents: "none",
          }}
        >
          <AlertRow
            alerts={alerts}
            compact={compact}
            locale={locale}
            onActivate={(alert) => {
              playUiCue("button_click");
              if (alert.targetWindow?.startsWith("overlay:")) {
                onOpenOverlay(alert.targetWindow.slice("overlay:".length));
              } else if (alert.targetWindow !== undefined) {
                onOpenWindow(alert.targetWindow, alert.targetSubject, alert.targetWindow);
              }
            }}
            onSnooze={(id) => {
              playUiCue("tab_switch");
              setSnoozedAlerts((prev) => new Set(prev).add(id));
            }}
          />
        </div>
      )}

      {/* Season Pause Banner (coalesced non-blocking overlay below AlertRow) */}
      {pausePayload !== null && (
        <div
          style={{
            position: "absolute",
            top: topAnchor + (alerts.length > 0 ? 48 : 4),
            left: "50%",
            transform: "translateX(-50%)",
            zIndex: 31,
            pointerEvents: "none",
          }}
        >
          <SeasonPauseBanner
            payload={pausePayload}
            compact={compact}
            locale={locale}
            onResume={() => {
              setPausePayload(null);
              onSetObserverRunning(true);
            }}
            onStep={() => onNextSeason()}
            onInspectEntity={(kind, entityId) => {
              const target = kind === "sect" ? "sect" : kind === "place" ? "provinces" : "character";
              onOpenWindow(target, entityId);
            }}
            onToggleSpoilerSafe={(enabled) => setSpoilerSafe(enabled)}
            onDismiss={() => setPausePayload(null)}
          />
        </div>
      )}

      {/* Observer Mode Chrome (4 v1 widgets mounted strictly when Observer Mode is active) */}
      {isObserverActive && (
        <>
          <div style={{ position: "absolute", top: topAnchor, left: 12, zIndex: 26, pointerEvents: "none" }}>
            <ObserverClockBar
              speed={clockSpeed}
              dateLabel={dateLabel}
              {...(observerData?.storyteller_preset !== undefined
                ? { eraLabel: observerData.storyteller_preset }
                : {})}
              watchCount={observerData?.watched.length ?? 0}
              busy={busy}
              locale={locale}
              onSelectSpeed={(sp) => {
                if (sp === "pause") {
                  onSetObserverRunning(false);
                } else {
                  setClockTenXSelected(sp === "10x");
                  onSelectSpeed(sp === "1x" ? "1x" : "4x");
                  onSetObserverRunning(true);
                }
              }}
              onStep={() => onNextSeason()}
              onToggleWatchlist={() => setWatchlistOpen((v) => !v)}
              onOpenLegends={() => onOpenWindow("world_legends", "", "Legends")}
              onToggleGodDrawer={() => onOpenOverlay("god_mode")}
              onOpenFinder={() => onOpenWindow("character_finder", "", "Finder")}
            />
          </div>

          {watchlistOpen && (
            <div style={{ position: "absolute", top: topAnchor + 38, left: 12, zIndex: 34, pointerEvents: "none" }}>
              <ObserverWatchlistPopover
                open={watchlistOpen}
                npcs={watchlistNpcs}
                sects={watchlistSects}
                arcs={watchlistPlaces}
                memorials={[]}
                autoPausePreset={pausePreset}
                spoilerSafeDuels={spoilerSafe}
                locale={locale}
                onChangePreset={(p) => setPausePreset(p)}
                onToggleSpoilerSafe={(en) => setSpoilerSafe(en)}
                onSelectEntity={(kind, id) => {
                  const target = kind === "sects" ? "sect" : kind === "arcs" ? "provinces" : "character";
                  onOpenWindow(target, id);
                }}
                onClose={() => setWatchlistOpen(false)}
              />
            </div>
          )}

          <div style={{ position: "absolute", bottom: 162, left: 12, zIndex: 23, pointerEvents: "none" }}>
            <ObserverSpotlightStrip
              entries={spotlightEntries}
              followedPid={followedPid}
              locale={locale}
              onFollow={(pid) => setFollowedPid((prev) => (prev === pid ? "" : pid))}
              onInspect={(pid) => onOpenWindow("character", pid, "Character")}
            />
          </div>

          <div style={{ position: "absolute", top: topAnchor + 4, right: 98, zIndex: 23, pointerEvents: "none" }}>
            <ObserverWorldPulseDock
              dateLabel={dateLabel}
              livingCount={observerData?.living_count ?? summary?.living_count ?? 0}
              warCount={pulseFeed.filter((r) => r.category === "wars").length}
              dramaCount={pulseFeed.filter((r) => r.category === "dramas").length}
              marketCount={pulseFeed.filter((r) => r.category === "economy").length}
              feed={pulseFeed}
              locale={locale}
              onOpenLegends={() => onOpenWindow("world_legends", "", "Legends")}
            />
          </div>
        </>
      )}

      {/* Bottom-center Toast Stack (clears MapBottomBar & OnboardingHintBanner) */}
      <div
        style={{
          position: "absolute",
          bottom: onboardingHint !== null ? (compact ? 148 : 162) : compact ? 104 : 112,
          left: "50%",
          transform: "translateX(-50%)",
          zIndex: 33,
          pointerEvents: "none",
        }}
      >
        <ToastStack
          toasts={toasts}
          deferred={hasActiveOverlay}
          compact={compact}
          reducedMotion={reducedMotion}
          locale={locale}
          onDismiss={dismissToast}
        />
      </div>

      {/* Bottom-center contextual Onboarding Hint Banner (clears MapBottomBar, PortraitDock, TurnControls) */}
      {onboardingHint !== null && (
        <div
          style={{
            position: "absolute",
            bottom: compact ? 98 : 106,
            left: "50%",
            transform: "translateX(-50%)",
            maxWidth: "min(680px, calc(100vw - 440px))",
            zIndex: 22,
            pointerEvents: "none",
          }}
        >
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
