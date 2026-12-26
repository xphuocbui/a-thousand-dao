/**
 * Extracted Observer Mode side chrome (bottom-left spotlight strip + top-right world pulse dock
 * + entity routing) keeping `HudOverlaysMount.tsx` well under 540 LOC.
 *
 * Named exports only so `overlay_registry.ts` skips this helper.
 */

import {
  ObserverSpotlightStrip,
  ObserverWorldPulseDock,
  type PulseFeedRow,
  type SpotlightEntry,
} from "../hud/ObserverHudSuite.js";
import {
  dispatchWindowCommand,
  formatUserCommandError,
  uiText,
  type UiLang,
} from "../components/index.js";

/** Unwatches an entity from Observer Mode, surfacing a localized warning toast on failure (`RC8A-P3-18`). */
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

/** Unified top-stack error banner with dismiss affordance (`RC8A-P2-06`). */
export function HudErrorBanner({
  message,
  lang,
  onDismiss,
}: {
  readonly message: string;
  readonly lang: UiLang;
  readonly onDismiss?: (() => void) | undefined;
}) {
  return (
    <div
      role="alert"
      data-testid="hud-error"
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: 8,
        maxWidth: 460,
        padding: "6px 10px",
        backgroundColor: "var(--ttd-crimson-lacquer)",
        border: "1px solid var(--ttd-brass-bright)",
        borderRadius: 4,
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
}

/** Routes a clicked watched entity or chronicle subject to the matching overlay or window (`RC8A-P2-17`). */
export function routeWatchEntityToShell(
  kind: string,
  id: string,
  onOpenOverlay: (id: string, subject?: string) => void,
  onOpenWindow: (kind: string, subject?: string, section?: string) => void,
): void {
  const clean = id.trim();
  if (kind === "arcs" || kind === "arc" || /^arc_/i.test(clean)) {
    onOpenOverlay("observer_journal", clean);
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
  readonly followedPid: string;
  readonly locale: string;
  readonly topAnchor: number;
  readonly compact: boolean;
  readonly dateLabel: string;
  readonly livingCount: number;
  readonly pulseFeed: readonly PulseFeedRow[];
  readonly onFollow: (pid: string) => void;
  readonly onOpenWindow: (kind: string, subject?: string, section?: string) => void;
}

/** Renders the Observer Mode Spotlight Strip and World Pulse Dock on the map edges. */
export function ObserverSideChrome({
  spotlightEntries,
  followedPid,
  locale,
  topAnchor,
  compact,
  dateLabel,
  livingCount,
  pulseFeed,
  onFollow,
  onOpenWindow,
}: ObserverSideChromeProps) {
  return (
    <>
      <div style={{ position: "absolute", bottom: 162, left: 12, zIndex: 23, pointerEvents: "none" }}>
        <ObserverSpotlightStrip
          entries={spotlightEntries}
          followedPid={followedPid}
          locale={locale}
          onFollow={onFollow}
          onInspect={(pid) => onOpenWindow("character", pid, "Character")}
        />
      </div>

      <div
        style={{
          position: "absolute",
          top: topAnchor + (compact ? 46 : 4),
          right: "calc(var(--ttd-rail-width, 118px) + 24px)",
          zIndex: 23,
          pointerEvents: "none",
        }}
      >
        <ObserverWorldPulseDock
          dateLabel={dateLabel}
          livingCount={livingCount}
          warCount={pulseFeed.filter((r) => r.category === "wars").length}
          dramaCount={pulseFeed.filter((r) => r.category === "dramas").length}
          marketCount={pulseFeed.filter((r) => r.category === "economy").length}
          feed={pulseFeed}
          locale={locale}
          onRequestMode={(modeId) => {
            if (modeId === "diplomatic") onOpenWindow("rankings", "", "Rankings");
            else if (modeId === "danger_beasts") onOpenWindow("news", "", "wars");
            else if (modeId === "great_projects") onOpenWindow("world_legends", "", "Legends");
            else if (modeId === "trade_routes") onOpenWindow("economy", "", "Economy");
          }}
          onOpenLegends={() => onOpenWindow("world_legends", "", "Legends")}
        />
      </div>
    </>
  );
}
