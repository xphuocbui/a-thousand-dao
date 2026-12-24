/**
 * Top-center Z1a Alert Row of clickable Rosewood & antique-brass hanging pennants
 * ported from v1 `src/ui/hud/alert_row.gd`.
 *
 * Groups alerts deterministically (`blocking -> warning -> opportunity`), folds overflow
 * into separate `+N !` (blocking) and `+N` (non-blocking) chips, routes left-click to
 * target window/subject, and right-click / Delete key to per-season snooze.
 * Strictly Song-Ming Rosewood CSS variables (zero raw `#hex`) & verified `/assets/icons/ui/`.
 */

import type { CSSProperties } from "react";

export type AlertSeverity = "blocking" | "warning" | "opportunity";

export interface HudAlertItem {
  readonly id: string;
  readonly severity: AlertSeverity;
  readonly iconKey: string;
  readonly title: string;
  readonly summary?: string;
  readonly targetWindow?: string;
  readonly targetSubject?: string;
  readonly snoozable?: boolean;
}

export interface AlertRowProps {
  readonly alerts: readonly HudAlertItem[];
  readonly compact?: boolean;
  readonly locale?: string;
  readonly onActivate: (alert: HudAlertItem) => void;
  readonly onSnooze?: (alertId: string) => void;
}

const ALERT_ICON_MAP: Readonly<Record<string, string>> = {
  event: "/assets/icons/ui/win_news.png",
  combat: "/assets/icons/ui/badge_combat_jian.png",
  perk: "/assets/icons/ui/badge_star_dao.png",
  succession: "/assets/icons/ui/seal_way_mastered.png",
  lifespan: "/assets/icons/ui/badge_warn_brass.png",
  breakthrough: "/assets/icons/ui/medallion_breakthrough.png",
  dao_do: "/assets/icons/ui/win_dao_do.png",
  auction: "/assets/icons/ui/medallion_auction_bell.png",
  market: "/assets/icons/ui/bubble_market.png",
  tribulation: "/assets/icons/ui/seal_way_keystoned.png",
  sect: "/assets/icons/ui/win_sect.png",
  quest: "/assets/icons/ui/win_quests.png",
  beast: "/assets/icons/ui/win_beasts.png",
  abode: "/assets/icons/ui/win_abode.png",
  artifact: "/assets/icons/ui/medallion_relic_spark.png",
  great_project: "/assets/icons/ui/prov_dev.png",
};

const SEVERITY_ORDER: Readonly<Record<AlertSeverity, number>> = {
  blocking: 0,
  warning: 1,
  opportunity: 2,
};

const SEVERITY_STYLE: Readonly<
  Record<AlertSeverity, { readonly bg: string; readonly border: string; readonly pip: string }>
> = {
  blocking: {
    bg: "var(--ttd-crimson-lacquer)",
    border: "var(--ttd-crimson-edge)",
    pip: "/assets/icons/ui/badge_warn_brass.png",
  },
  warning: {
    bg: "var(--ttd-ink-gilt)",
    border: "var(--ttd-brass-bright)",
    pip: "/assets/icons/ui/badge_star_dao.png",
  },
  opportunity: {
    bg: "var(--ttd-delta-pos)",
    border: "var(--ttd-jade)",
    pip: "/assets/icons/ui/status_star.png",
  },
};

const STRIP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 6,
  padding: "3px 6px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1px solid var(--ttd-brass-line)",
  boxShadow: "0 4px 12px var(--ttd-shadow)",
  pointerEvents: "auto",
};

const OVERFLOW_CHIP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  minWidth: 34,
  height: 32,
  padding: "0 6px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 700,
};

/** Renders sorted clickable alert medallions with overflow folding and snooze support. */
export function AlertRow({
  alerts,
  compact = false,
  locale = "en",
  onActivate,
  onSnooze,
}: AlertRowProps) {
  if (alerts.length === 0) {
    return null;
  }

  const maxShown = compact ? 4 : 8;
  const sorted = [...alerts].sort((a, b) => SEVERITY_ORDER[a.severity] - SEVERITY_ORDER[b.severity]);
  const visible = sorted.slice(0, maxShown);
  const hidden = sorted.slice(maxShown);
  const hiddenBlocking = hidden.filter((a) => a.severity === "blocking").length;
  const hiddenOther = hidden.length - hiddenBlocking;
  const btnW = compact ? 34 : 38;
  const btnH = compact ? 34 : 38;

  return (
    <div
      style={STRIP_STYLE}
      role="toolbar"
      aria-label={locale === "vi" ? "Hàng cảnh báo" : "Active Alerts"}
      data-testid="hud-alert-row"
    >
      {visible.map((alert) => {
        const sev = SEVERITY_STYLE[alert.severity];
        const iconUrl = ALERT_ICON_MAP[alert.iconKey] ?? "/assets/icons/ui/win_news.png";
        const canSnooze = alert.snoozable !== false && alert.severity !== "blocking" && onSnooze !== undefined;
        return (
          <button
            key={alert.id}
            type="button"
            data-testid={`alert-btn-${alert.id}`}
            data-alert-severity={alert.severity}
            title={alert.summary ? `${alert.title} — ${alert.summary}` : alert.title}
            aria-label={alert.title}
            onClick={() => onActivate(alert)}
            onContextMenu={(ev) => {
              if (!canSnooze) return;
              ev.preventDefault();
              onSnooze(alert.id);
            }}
            onKeyDown={(ev) => {
              if (ev.key === "Delete" && canSnooze) {
                ev.preventDefault();
                onSnooze(alert.id);
              }
            }}
            style={{
              position: "relative",
              width: btnW,
              height: btnH,
              display: "inline-flex",
              alignItems: "center",
              justifyContent: "center",
              padding: 3,
              borderRadius: 4,
              backgroundColor: sev.bg,
              border: `1.5px solid ${sev.border}`,
              boxShadow: "0 2px 6px var(--ttd-shadow)",
              cursor: "pointer",
            }}
          >
            <img src={iconUrl} alt="" width={btnW - 14} height={btnH - 14} style={{ objectFit: "contain" }} />
            <img
              src={sev.pip}
              alt=""
              width={11}
              height={11}
              style={{
                position: "absolute",
                right: 1,
                bottom: 1,
                objectFit: "contain",
              }}
            />
          </button>
        );
      })}

      {hiddenBlocking > 0 && (
        <span
          style={{
            ...OVERFLOW_CHIP_STYLE,
            backgroundColor: "var(--ttd-crimson-lacquer)",
            borderColor: "var(--ttd-crimson-edge)",
            color: "var(--ttd-gold-text)",
          }}
          title={`${hiddenBlocking} more blocking alerts`}
          data-testid="alert-overflow-blocking"
        >
          +{hiddenBlocking}!
        </span>
      )}

      {hiddenOther > 0 && (
        <span
          style={OVERFLOW_CHIP_STYLE}
          title={`${hiddenOther} more alerts`}
          data-testid="alert-overflow-other"
        >
          +{hiddenOther}
        </span>
      )}
    </div>
  );
}
