/**
 * Extracted Observer Mode side chrome (flush bottom-left 2x2 spotlight strip +
 * right-docked `340px` world pulse dock + entity routing) keeping `HudOverlaysMount.tsx`
 * well under 600 LOC.
 *
 * Named exports only so `overlay_registry.ts` skips this helper.
 */

import { createPortal } from "react-dom";
import type { ObserverDashboardView, WorldSummaryView } from "@ttd/bridge-types";
import {
  ObserverSpotlightStrip,
  ObserverWorldPulseDock,
  type PulseFeedRow,
  type SpotlightEntry,
} from "../hud/ObserverHudSuite.js";
import { mapObserverDashboardToPulseRows } from "../hud/world_feed_coalescer.js";
import {
  dispatchWindowCommand,
  formatUserCommandError,
  uiText,
  type UiLang,
} from "../components/index.js";

/** True when Observer Mode is toggled while an embodied mortal player remains attached (read-only peek). */
export function isObserverPeekSession(
  observerMode: boolean | undefined,
  summary: Pick<WorldSummaryView, "player_id"> | null,
): boolean {
  return Boolean(observerMode) && Boolean(summary?.player_id && summary.player_id.trim().length > 0);
}

/** Emits a localized notice toast when a time-advance hotkey is pressed in read-only Observer Peek mode. */
export function notifyObserverPeekReadOnly(lang: UiLang): void {
  if (typeof window === "undefined") return;
  window.dispatchEvent(
    new CustomEvent("ttd:toast", {
      detail: {
        kind: "notice",
        title: uiText(
          lang,
          "Observer Peek is read-only — detach to observer or return to mortal play to advance seasons.",
          "Quan Sát Tạm chỉ đọc — tách sang Quan Sát hoặc quay lại phàm trần để qua mùa.",
          "观想预览为只读模式——脱离角色或返回凡尘后方可推进季节。",
        ),
      },
    }),
  );
}

/** Returns from read-only Observer Peek to embodied mortal play. */
export function exitObserverPeek(lang: UiLang, onOk: () => void): void {
  void dispatchWindowCommand({ kind: "set_observer_mode", enabled: false, detach: false }).then((res) => {
    if (res.ok) {
      onOk();
    } else if (typeof window !== "undefined") {
      window.dispatchEvent(
        new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError(res, lang) } }),
      );
    }
  });
}

/** Unwatches an entity from Observer Mode, surfacing a localized warning toast on failure. */
export function unwatchObserverEntity(kind: string, id: string, lang: UiLang): void {
  const wk = kind === "sects" ? "sect" : kind === "places" ? "place" : kind === "arcs" ? "arc" : "person";
  void dispatchWindowCommand({ kind: "observer_watch", watch_kind: wk, target_id: id, watched: false }).then((res) => {
    if (!res.ok) {
      window.dispatchEvent(
        new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError(res, lang) } }),
      );
    }
  });
}

/** Portaled top-layer error banner outside `bgContentRef.inert`. */
export function HudErrorBanner({
  message,
  lang,
  onDismiss,
}: {
  readonly message: string;
  readonly lang: UiLang;
  readonly onDismiss?: (() => void) | undefined;
}) {
  const banner = (
    <div
      role="alert"
      data-testid="hud-error"
      style={{
        position: "fixed",
        top: 62,
        left: "50%",
        transform: "translateX(-50%)",
        zIndex: "var(--ttd-z-toast, 62)",
        display: "inline-flex",
        alignItems: "center",
        gap: 8,
        maxWidth: "min(500px, calc(100vw - 24px))",
        padding: "6px 10px",
        backgroundColor: "var(--ttd-crimson-lacquer)",
        border: "1px solid var(--ttd-brass-bright)",
        borderRadius: 4,
        boxShadow: "0 8px 22px var(--ttd-shadow)",
        color: "var(--ttd-gold-text)",
        fontSize: "var(--ttd-text-compact)",
        pointerEvents: "auto",
      }}
    >
      <span>{message}</span>
      {onDismiss !== undefined && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          aria-label={uiText(lang, "Dismiss error", "Đóng thông báo lỗi", "关闭错误提示")}
          data-testid="btn-dismiss-hud-error"
          onClick={onDismiss}
        >
          ×
        </button>
      )}
    </div>
  );
  return typeof document !== "undefined" ? createPortal(banner, document.body) : banner;
}

/** Routes a clicked watched entity or chronicle subject to the matching overlay or window. */
export function routeWatchEntityToShell(
  kind: string,
  id: string,
  onOpenOverlay: (id: string, subject?: string) => void,
  onOpenWindow: (kind: string, subject?: string, section?: string) => void,
): void {
  const clean = id.trim();
  if (kind === "arcs" || kind === "arc" || /^arc_/i.test(clean)) {
    onOpenOverlay("observer_journal", clean);
  } else if (kind === "auctions" || kind === "auction") {
    onOpenWindow("auction", clean);
  } else if (kind === "places" || kind === "place" || /^l\d+$/i.test(clean)) {
    onOpenOverlay("places_panel", clean);
  } else if (kind === "sects" || kind === "sect" || /^s\d+$/i.test(clean)) {
    onOpenWindow("sect", clean);
  } else if (/^v\d+$/i.test(clean)) {
    onOpenWindow("provinces", clean);
  } else {
    onOpenWindow("character", clean);
  }
}

export interface ObserverSideChromeProps {
  readonly spotlightEntries: readonly SpotlightEntry[];
  readonly suggestedSpotlights?: readonly SpotlightEntry[];
  readonly followedPid: string;
  readonly focusedPid?: string;
  readonly locale: string;
  readonly topAnchor: number;
  readonly compact: boolean;
  readonly mapBarHeightPx?: number;
  readonly dateLabel: string;
  readonly livingCount: number;
  readonly livingDelta?: number;
  readonly activeWarCount?: number;
  readonly activeDramaCount?: number;
  readonly climaxCount?: number;
  readonly activeMarketCount?: number;
  readonly auctionCount?: number;
  readonly pulseFeed: readonly PulseFeedRow[];
  readonly onFollow: (pid: string) => void;
  readonly onPinSuggested?: (pid: string) => void;
  readonly onLocateTomb?: (pid: string, placeId: string) => void;
  readonly onOpenWatchlist?: () => void;
  readonly onOpenOverlay?: (id: string, subject?: string) => void;
  readonly onSelectMapLens?: (lensId: string) => void;
  readonly onOpenWindow: (kind: string, subject?: string, section?: string) => void;
}

/** Projects `ObserverDashboardView` (`recent_pulse_entries` with legacy `recent_headlines` fallback) into `PulseFeedRow[]`. */
export function buildObserverPulseFeedRows(
  observerData: ObserverDashboardView | null,
  fallbackDateLabel: string,
  classifyHeadline: (line: string) => PulseFeedRow["category"],
  locale?: string,
): PulseFeedRow[] {
  return mapObserverDashboardToPulseRows(observerData, fallbackDateLabel, classifyHeadline, locale);
}

/** Routes a World Pulse feed row to its referenced entity window or category fallback (`W21-07-14`). */
export function routePulseFeedRow(
  row: PulseFeedRow,
  onOpenWindow: (kind: string, subject?: string, section?: string) => void,
  onOpenOverlay?: (id: string, subject?: string) => void,
): void {
  const id = row.targetId?.trim() ?? "";
  if (row.targetKind === "character" && id.length > 0) {
    onOpenWindow("character", id, "Character");
    return;
  }
  const sectTarget = id.length > 0 ? id : (row.sectId?.trim() ?? "");
  if (row.targetKind === "sect" && sectTarget.length > 0) {
    onOpenWindow("sect", sectTarget, "Sect");
    return;
  }
  const placeTarget = id.length > 0 ? id : (row.placeId?.trim() ?? "");
  if (row.targetKind === "places" && placeTarget.length > 0) {
    if (onOpenOverlay !== undefined) onOpenOverlay("places_panel", placeTarget);
    else onOpenWindow("places", placeTarget, "");
    return;
  }
  if (row.targetKind === "economy" || row.category === "economy") {
    onOpenWindow("economy", id, "Economy");
    return;
  }
  if (row.category === "wars") {
    onOpenWindow("world_legends", "", "wars");
    return;
  }
  onOpenWindow("world_legends", "", "Legends");
}

/** Renders the flush bottom-left 2x2 Spotlight Strip and right-docked `340px` World Pulse Dock. */
export function ObserverSideChrome({
  spotlightEntries,
  suggestedSpotlights = [],
  followedPid,
  focusedPid = "",
  locale,
  topAnchor,
  compact,
  mapBarHeightPx = 0,
  dateLabel,
  livingCount,
  livingDelta = 0,
  activeWarCount,
  activeDramaCount,
  climaxCount = 0,
  activeMarketCount,
  auctionCount = 0,
  pulseFeed,
  onFollow,
  onPinSuggested,
  onLocateTomb,
  onOpenWatchlist,
  onOpenOverlay,
  onSelectMapLens,
  onOpenWindow,
}: ObserverSideChromeProps) {
  const dockTop = topAnchor + (compact ? 46 : 4);
  const dockBottom = Math.max(mapBarHeightPx + 16, compact ? 120 : 96);
  const dockMaxHeight = `calc(100vh - ${dockTop + dockBottom}px)`;

  return (
    <>
      <div style={{ position: "absolute", bottom: dockBottom, left: 12, zIndex: 23, pointerEvents: "none" }}>
        <ObserverSpotlightStrip
          entries={spotlightEntries}
          suggestedEntries={suggestedSpotlights}
          followedPid={followedPid}
          focusedPid={focusedPid}
          compact={compact}
          locale={locale}
          onFollow={onFollow}
          onInspect={(pid) => onOpenWindow("character", pid, "Character")}
          {...(onPinSuggested !== undefined ? { onPinSuggested } : {})}
          {...(onLocateTomb !== undefined ? { onLocate: onLocateTomb } : {})}
          {...(onOpenWatchlist !== undefined ? { onOpenWatchlist } : {})}
        />
      </div>

      <div
        style={{
          position: "absolute",
          top: dockTop,
          bottom: dockBottom,
          right: "calc(var(--ttd-rail-width, 222px) + 24px)",
          display: "flex",
          flexDirection: "column",
          zIndex: 23,
          pointerEvents: "none",
        }}
      >
        <ObserverWorldPulseDock
          dateLabel={dateLabel}
          livingCount={livingCount}
          livingDelta={livingDelta}
          warCount={activeWarCount ?? pulseFeed.filter((r) => r.category === "wars").length}
          dramaCount={activeDramaCount ?? pulseFeed.filter((r) => r.category === "dramas").length}
          climaxCount={climaxCount}
          marketCount={activeMarketCount ?? pulseFeed.filter((r) => r.category === "economy").length}
          auctionCount={auctionCount}
          feed={pulseFeed}
          locale={locale}
          maxHeightExpr={dockMaxHeight}
          onRequestMode={(modeId) => {
            if (onSelectMapLens !== undefined) {
              onSelectMapLens(modeId);
            } else if (modeId === "sect_realms") onOpenWindow("rankings", "", "Rankings");
            else if (modeId === "diplomatic") onOpenWindow("news", "", "wars");
            else if (modeId === "calamity") onOpenWindow("world_legends", "", "Legends");
            else if (modeId === "trade_routes") onOpenWindow("economy", "", "Economy");
          }}
          onOpenLegends={() => onOpenWindow("world_legends", "", "Legends")}
          onOpenFeedRow={(row) => routePulseFeedRow(row, onOpenWindow, onOpenOverlay)}
          onLocatePlace={(placeId) => {
            if (onOpenOverlay !== undefined) onOpenOverlay("places_panel", placeId);
            else onOpenWindow("places", placeId, "");
          }}
        />
      </div>
    </>
  );
}
