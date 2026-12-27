/**
 * Top-center Z1a Alert Row of clickable Rosewood & antique-brass hanging pennants
 * ported from v1 `src/ui/hud/alert_row.gd`.
 *
 * Groups alerts deterministically (`blocking -> warning -> opportunity`), folds overflow
 * into separate `+N !` (blocking) and `+N` (non-blocking) chips, routes left-click to
 * target window/subject, and right-click / Delete key to per-season snooze.
 * Strictly Song-Ming Rosewood CSS variables (zero raw `#hex`) & verified `/assets/icons/ui/`.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import {
  buildInlineTooltip,
  createTooltipTriggerProps,
  useTooltipTrigger,
} from "../tooltip/use_tooltip_trigger.js";
import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../input/input_guards.js";

export type AlertSeverity = "blocking" | "warning" | "opportunity";

export interface HudAlertItem {
  readonly id: string;
  readonly severity: AlertSeverity;
  readonly iconKey: string;
  readonly title: string;
  readonly summary?: string;
  readonly targetWindow?: string;
  readonly targetSubject?: string;
  readonly targetSection?: string;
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
  minHeight: 40,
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

function alertText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

/** Renders sorted clickable alert medallions with interactive overflow popover and snooze support. */
export function AlertRow({
  alerts,
  compact = false,
  locale = "en",
  onActivate,
  onSnooze,
}: AlertRowProps) {
  const [overflowMode, setOverflowMode] = useState<"blocking" | "other" | null>(null);
  const toolbarRef = useRef<HTMLDivElement | null>(null);

  const maxShown = compact ? 4 : 8;
  const sorted = [...alerts].sort((a, b) => SEVERITY_ORDER[a.severity] - SEVERITY_ORDER[b.severity]);
  const visible = sorted.slice(0, maxShown);
  const hidden = sorted.slice(maxShown);
  const hiddenBlockingList = hidden.filter((a) => a.severity === "blocking");
  const hiddenOtherList = hidden.filter((a) => a.severity !== "blocking");
  const hiddenBlocking = hiddenBlockingList.length;
  const hiddenOther = hiddenOtherList.length;
  const popoverAlerts =
    overflowMode === "blocking"
      ? hiddenBlockingList
      : overflowMode === "other"
        ? hiddenOtherList
        : [];

  useEffect(() => {
    if (overflowMode !== null && popoverAlerts.length === 0) {
      setOverflowMode(null);
    }
  }, [overflowMode, popoverAlerts.length]);

  useEffect(() => {
    if (overflowMode === null || popoverAlerts.length === 0 || typeof window === "undefined") {
      return undefined;
    }
    const unregister = registerHudPopoverEsc("alert-overflow", 34, () => setOverflowMode(null));
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev) || isCoveredByHigherSurface()) return;
      if (!isTopHudPopoverEsc("alert-overflow")) return;
      ev.preventDefault();
      ev.stopPropagation();
      setOverflowMode(null);
    };
    const onOutsidePointerDown = (ev: PointerEvent): void => {
      const target = ev.target;
      if (target instanceof Node && toolbarRef.current?.contains(target)) {
        return;
      }
      setOverflowMode(null);
    };
    window.addEventListener("keydown", onEsc, { capture: true });
    document.addEventListener("pointerdown", onOutsidePointerDown);
    return () => {
      unregister();
      window.removeEventListener("keydown", onEsc, { capture: true });
      document.removeEventListener("pointerdown", onOutsidePointerDown);
    };
  }, [overflowMode, popoverAlerts.length]);

  const blockingOverflowLabel = alertText(
    locale,
    `${hiddenBlocking} more blocking alerts`,
    `${hiddenBlocking} cảnh báo khẩn khác`,
    `另有 ${hiddenBlocking} 条紧急提醒`,
  );
  const otherOverflowLabel = alertText(
    locale,
    `${hiddenOther} more alerts`,
    `${hiddenOther} cảnh báo khác`,
    `另有 ${hiddenOther} 条提醒`,
  );
  const blockingOverflowTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:alerts:overflow_blocking",
    inlineFallback: buildInlineTooltip("ui:alerts:overflow_blocking", blockingOverflowLabel, alertText(locale, "Click to view remaining urgent alerts.", "Nhấp để xem các cảnh báo khẩn khác.", "点击查看其余紧急提醒。")),
    disabled: hiddenBlocking === 0,
  });
  const otherOverflowTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:alerts:overflow_other",
    inlineFallback: buildInlineTooltip("ui:alerts:overflow_other", otherOverflowLabel, alertText(locale, "Click to view remaining alerts.", "Nhấp để xem các cảnh báo khác.", "点击查看其余提醒。")),
    disabled: hiddenOther === 0,
  });

  if (alerts.length === 0) {
    return null;
  }
  const btnW = compact ? 34 : 38;
  const btnH = compact ? 34 : 38;

  return (
    <div
      ref={toolbarRef}
      style={{ ...STRIP_STYLE, position: "relative" }}
      role="toolbar"
      aria-label={alertText(locale, "Active Alerts", "Hàng cảnh báo", "当前提醒")}
      data-testid="hud-alert-row"
    >
      {visible.map((alert) => {
        const sev = SEVERITY_STYLE[alert.severity];
        const iconUrl = ALERT_ICON_MAP[alert.iconKey] ?? "/assets/icons/ui/win_news.png";
        const canSnooze = alert.snoozable !== false && alert.severity !== "blocking" && onSnooze !== undefined;
        const alertTip = createTooltipTriggerProps<HTMLButtonElement>({
          entityKey: `ui:alert:${alert.id}`,
          inlineFallback: buildInlineTooltip(
            `ui:alert:${alert.id}`,
            alert.title,
            alert.summary ?? alert.title,
            canSnooze ? alertText(locale, "Right-click or Delete to snooze", "Nhấp phải hoặc Delete để ẩn tạm", "右键或按 Delete 暂隐") : null,
          ),
        });
        return (
          <button
            key={alert.id}
            type="button"
            data-testid={`alert-btn-${alert.id}`}
            data-alert-severity={alert.severity}
            {...alertTip}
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
                return;
              }
              alertTip.onKeyDown(ev);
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
        <button
          type="button"
          style={{
            ...OVERFLOW_CHIP_STYLE,
            backgroundColor: "var(--ttd-crimson-lacquer)",
            borderColor: "var(--ttd-crimson-edge)",
            color: "var(--ttd-gold-text)",
            cursor: "pointer",
          }}
          aria-expanded={overflowMode === "blocking"}
          aria-label={blockingOverflowLabel}
          {...blockingOverflowTip}
          onClick={() => setOverflowMode((m) => (m === "blocking" ? null : "blocking"))}
          data-testid="alert-overflow-blocking"
        >
          +{hiddenBlocking}!
        </button>
      )}

      {hiddenOther > 0 && (
        <button
          type="button"
          style={{ ...OVERFLOW_CHIP_STYLE, cursor: "pointer" }}
          aria-expanded={overflowMode === "other"}
          aria-label={otherOverflowLabel}
          {...otherOverflowTip}
          onClick={() => setOverflowMode((m) => (m === "other" ? null : "other"))}
          data-testid="alert-overflow-other"
        >
          +{hiddenOther}
        </button>
      )}

      {overflowMode !== null && popoverAlerts.length > 0 && (
        <div
          role="menu"
          aria-label={alertText(locale, "More alerts", "Cảnh báo khác", "更多提醒")}
          data-testid="alert-overflow-popover"
          style={{
            position: "absolute",
            top: "calc(100% + 6px)",
            right: 0,
            minWidth: 240,
            maxWidth: 340,
            maxHeight: 260,
            overflowY: "auto",
            display: "flex",
            flexDirection: "column",
            gap: 4,
            padding: 6,
            borderRadius: 4,
            backgroundColor: "var(--ttd-lacquer-deep)",
            border: "1.5px solid var(--ttd-brass-bright)",
            boxShadow: "0 10px 24px var(--ttd-shadow)",
            zIndex: 2,
          }}
        >
          {popoverAlerts.map((alert) => {
            const iconUrl = ALERT_ICON_MAP[alert.iconKey] ?? "/assets/icons/ui/win_news.png";
            const canSnooze = alert.snoozable !== false && alert.severity !== "blocking" && onSnooze !== undefined;
            return (
              <button
                key={alert.id}
                type="button"
                role="menuitem"
                onClick={() => {
                  setOverflowMode(null);
                  onActivate(alert);
                }}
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
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  width: "100%",
                  padding: "4px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-brass-line)",
                  backgroundColor: "var(--ttd-lacquer-elevated)",
                  color: "var(--ttd-gold-text)",
                  textAlign: "left",
                  fontSize: "var(--ttd-text-caption)",
                  cursor: "pointer",
                }}
              >
                <img src={iconUrl} alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {alert.title}
                </span>
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
