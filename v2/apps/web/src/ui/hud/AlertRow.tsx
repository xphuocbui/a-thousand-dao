/**
 * Top-center Z1a Alert Row of clickable Rosewood & antique-brass hanging pennants
 * ported from v1 `src/ui/hud/alert_row.gd`.
 *
 * Features hanging pennant silhouette (top brass rod + rounded bottom `7px`), brass
 * vertical divider between blocking & advisory alerts, width-aware `z1a_slot_cap` folding,
 * complete 18+ advisor icon mappings, assertive & polite `aria-live` announcements,
 * and right-click / Delete per-season snooze.
 *
 * While a non-fight full screen covers the map, the row docks into the live top bar slot.
 */

import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { buildInlineTooltip, createTooltipTriggerProps, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";
import {
  isCoveredByHigherSurface, isImeComposingEvent, isTextInputActive, isTopHudPopoverEsc, registerHudPopoverEsc,
} from "../input/input_guards.js";
import { useActiveFullScreenKind } from "../shell/WindowHostFooterContext.js";
import { HUD_CHROME_ESC_UNWIND_EVENT } from "./shell_hotkeys_helpers.js";

/** Flexible `TopHudBar` gap that hosts the alert row while a full screen covers the map (`T-107`). */
export const TOPBAR_ALERT_SLOT_ID = "ttd-topbar-alert-slot";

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
  readonly availableWidthPx?: number;
  readonly locale?: string;
  readonly onActivate: (alert: HudAlertItem) => void;
  readonly onSnooze?: (alertId: string) => void;
}

export const ALERT_ICON_MAP: Readonly<Record<string, string>> = {
  event: "/assets/icons/ui/win_news.png",
  combat: "/assets/icons/ui/badge_combat_jian.png",
  mercy: "/assets/icons/ui/badge_combat_jian.png",
  perk: "/assets/icons/ui/badge_star_dao.png",
  succession: "/assets/icons/ui/seal_way_mastered.png",
  lifespan: "/assets/icons/hud/res_lifespan.png",
  breakthrough: "/assets/icons/ui/medallion_breakthrough.png",
  bottleneck: "/assets/icons/hud/res_cultivation.png",
  harvest: "/assets/icons/buildings/spirit_fields.png",
  herbs: "/assets/icons/buildings/spirit_fields.png",
  field: "/assets/icons/buildings/spirit_fields.png",
  alchemy: "/assets/icons/buildings/alchemy_hall.png",
  dan_doc: "/assets/icons/buildings/alchemy_hall.png",
  toxicity: "/assets/icons/buildings/alchemy_hall.png",
  injury: "/assets/icons/ui/tp_can_cot.png",
  health: "/assets/icons/ui/tp_can_cot.png",
  heart_demon: "/assets/icons/ui/tp_dao_tam.png",
  dao_do: "/assets/icons/ui/win_dao_do.png",
  dao: "/assets/icons/ui/win_dao_do.png",
  auction: "/assets/icons/ui/medallion_auction_bell.png",
  market_auction: "/assets/icons/ui/medallion_auction_bell.png",
  market: "/assets/icons/ui/bubble_market.png",
  claim_box: "/assets/icons/ui/achievement_earned.png",
  tribulation: "/assets/icons/ui/seal_way_keystoned.png",
  sect: "/assets/icons/ui/win_sect.png",
  quest: "/assets/icons/ui/win_quests.png",
  beast: "/assets/icons/ui/win_beasts.png",
  companion: "/assets/icons/ui/win_beasts.png",
  formation: "/assets/icons/buildings/formation_hall.png",
  abode: "/assets/icons/ui/win_abode.png",
  gear: "/assets/icons/buildings/artifact_forge.png",
  artifact: "/assets/icons/ui/medallion_relic_spark.png",
  money: "/assets/icons/hud/res_linh_thach.png",
  technique: "/assets/icons/buildings/scripture_pavilion.png",
  great_project: "/assets/icons/ui/prov_dev.png",
};

const SEVERITY_ORDER: Readonly<Record<AlertSeverity, number>> = { blocking: 0, warning: 1, opportunity: 2 };

const SEVERITY_STYLE: Readonly<Record<AlertSeverity, { readonly bg: string; readonly border: string; readonly pip: string }>> = {
  blocking: { bg: "var(--ttd-crimson-lacquer)", border: "var(--ttd-crimson-edge)", pip: "/assets/icons/ui/badge_warn_brass.png" },
  warning: { bg: "var(--ttd-ink-gilt)", border: "var(--ttd-brass-bright)", pip: "/assets/icons/ui/badge_star_dao.png" },
  opportunity: { bg: "var(--ttd-delta-pos)", border: "var(--ttd-jade)", pip: "/assets/icons/ui/status_star.png" },
};

const STRIP_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", minHeight: 42, gap: 6, padding: "3px 7px",
  borderRadius: 4, backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1px solid var(--ttd-brass-line)", boxShadow: "0 4px 12px var(--ttd-shadow)", pointerEvents: "auto",
};

/** The top bar already supplies the lacquer plate, so the docked row drops its own. */
const DOCKED_STRIP_STYLE: CSSProperties = {
  minHeight: 0, padding: 0, border: "none", backgroundColor: "transparent", boxShadow: "none",
};

const BLOCKING_DIVIDER_STYLE: CSSProperties = {
  width: 2, height: 26, margin: "0 2px", borderRadius: 1,
  backgroundColor: "var(--ttd-brass-bright)", opacity: 0.85, flexShrink: 0,
};

const OVERFLOW_CHIP_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", justifyContent: "center", minWidth: 34, minHeight: 32,
  padding: "0 6px", borderRadius: "2px 2px 7px 7px",
  backgroundColor: "var(--ttd-lacquer-elevated)", border: "1px solid var(--ttd-brass-bright)",
  borderTop: "3px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-caption)", fontWeight: 700,
};

function alertText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

/** Width-aware `z1a_slot_cap` matching v1 `alert_row.gd:371-380`. */
export function computeAlertSlotCap(compact: boolean, availableWidthPx?: number): number {
  const baseCap = compact ? 4 : 8;
  if (availableWidthPx === undefined || !Number.isFinite(availableWidthPx) || availableWidthPx <= 0) {
    return baseCap;
  }
  const slotPitch = compact ? 42 : 46;
  const widthCap = Math.max(2, Math.floor((availableWidthPx - 92) / slotPitch));
  return Math.min(baseCap, widthCap);
}

const DOCK_SLOT_PITCH_PX = 40;
const DOCK_DIVIDER_PX = 12;

/** Pennants that fit a docked row of `widthPx`, keeping room for each overflow chip the folded rest needs. */
export function computeDockedAlertCap(widthPx: number, blockingCount: number, otherCount: number): number {
  const total = blockingCount + otherCount;
  const dividerPx = blockingCount > 0 && otherCount > 0 ? DOCK_DIVIDER_PX : 0;
  const slots = Math.max(0, Math.floor((widthPx - dividerPx + 6) / DOCK_SLOT_PITCH_PX));
  if (total <= slots) return total;
  const withOneChip = Math.max(0, slots - 1);
  return withOneChip >= blockingCount || otherCount === 0 ? withOneChip : Math.max(0, slots - 2);
}

/** Renders sorted clickable hanging-pennant alerts with blocking divider, width folding & aria-live. */
export function AlertRow({ alerts, compact = false, availableWidthPx, locale = "en", onActivate, onSnooze }: AlertRowProps) {
  const [overflowMode, setOverflowMode] = useState<"blocking" | "other" | null>(null);
  const toolbarRef = useRef<HTMLDivElement | null>(null);

  const fullScreenKind = useActiveFullScreenKind();
  const wantsDock = fullScreenKind !== null && fullScreenKind !== "fight";
  const [dock, setDock] = useState<{ readonly el: HTMLElement; readonly widthPx: number } | null>(null);
  const docked = wantsDock && dock !== null;
  const lastFocusedAlertRef = useRef("");

  useLayoutEffect(() => {
    const el = wantsDock ? document.getElementById(TOPBAR_ALERT_SLOT_ID) : null;
    if (el === null) { setDock(null); return undefined; }
    const measure = (): void => setDock((prev) => (prev?.el === el && prev.widthPx === el.clientWidth ? prev : { el, widthPx: el.clientWidth }));
    measure();
    if (typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(measure);
    obs.observe(el);
    return () => obs.disconnect();
  }, [wantsDock]);

  // Moving between the map and the top bar remounts the pennants, so hand focus back by alert id.
  useEffect(() => {
    if (wantsDock || lastFocusedAlertRef.current.length === 0) return;
    if (document.activeElement !== null && document.activeElement !== document.body) return;
    toolbarRef.current?.querySelector<HTMLElement>(`[data-testid="alert-btn-${CSS.escape(lastFocusedAlertRef.current)}"]`)?.focus({ preventScroll: true });
  }, [wantsDock]);

  const blockingCount = alerts.filter((a) => a.severity === "blocking").length;
  const maxShown = docked ? computeDockedAlertCap(dock.widthPx, blockingCount, alerts.length - blockingCount) : computeAlertSlotCap(compact, availableWidthPx);
  const sorted = [...alerts].sort((a, b) => SEVERITY_ORDER[a.severity] - SEVERITY_ORDER[b.severity]);
  const visible = sorted.slice(0, maxShown);
  const hidden = sorted.slice(maxShown);
  const hiddenBlockingList = hidden.filter((a) => a.severity === "blocking");
  const hiddenOtherList = hidden.filter((a) => a.severity !== "blocking");
  const hiddenBlocking = hiddenBlockingList.length;
  const hiddenOther = hiddenOtherList.length;
  const popoverAlerts = overflowMode === "blocking" ? hiddenBlockingList : overflowMode === "other" ? hiddenOtherList : [];
  const lastBlockingIdx = visible.reduce((acc, a, i) => (a.severity === "blocking" ? i : acc), -1);
  const hasAdvisoryVisible = visible.some((a) => a.severity !== "blocking");

  useEffect(() => {
    if (overflowMode !== null && popoverAlerts.length === 0) setOverflowMode(null);
  }, [overflowMode, popoverAlerts.length]);

  useEffect(() => {
    if (overflowMode === null || popoverAlerts.length === 0 || typeof window === "undefined") return undefined;
    const unregister = registerHudPopoverEsc("alert-overflow", 34, () => setOverflowMode(null));
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev) || isCoveredByHigherSurface()) return;
      if (!isTopHudPopoverEsc("alert-overflow")) return;
      ev.preventDefault(); ev.stopPropagation(); setOverflowMode(null);
    };
    const onOutsidePointerDown = (ev: PointerEvent): void => {
      if (ev.target instanceof Node && toolbarRef.current?.contains(ev.target)) return;
      setOverflowMode(null);
    };
    window.addEventListener("keydown", onEsc, { capture: true });
    // Under a full screen the shell router owns Escape and asks the topmost surface to unwind first.
    const onChromeUnwind = (ev: Event): void => { ev.preventDefault(); setOverflowMode(null); };
    document.addEventListener("pointerdown", onOutsidePointerDown);
    window.addEventListener(HUD_CHROME_ESC_UNWIND_EVENT, onChromeUnwind);
    return () => {
      unregister();
      window.removeEventListener(HUD_CHROME_ESC_UNWIND_EVENT, onChromeUnwind);
      window.removeEventListener("keydown", onEsc, { capture: true });
      document.removeEventListener("pointerdown", onOutsidePointerDown);
    };
  }, [overflowMode, popoverAlerts.length]);

  const blockingOverflowLabel = alertText(locale, `${hiddenBlocking} more blocking alerts`, `${hiddenBlocking} cảnh báo khẩn khác`, `另有 ${hiddenBlocking} 条紧急提醒`);
  const otherOverflowLabel = alertText(locale, `${hiddenOther} more alerts`, `${hiddenOther} cảnh báo khác`, `另有 ${hiddenOther} 条提醒`);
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

  if (alerts.length === 0) return null;
  const small = compact || docked;
  const btnW = small ? 34 : 38;
  const btnH = small ? 36 : 40;
  const blockingAnnouncement = sorted.filter((a) => a.severity === "blocking").map((a) => a.title).join("; ");
  const advisoryAnnouncement = sorted.filter((a) => a.severity !== "blocking").map((a) => a.title).join("; ");

  const row = (
    <div ref={toolbarRef} style={{ ...STRIP_STYLE, ...(docked ? DOCKED_STRIP_STYLE : {}), position: "relative" }} data-docked={docked ? "true" : "false"} role="toolbar" aria-label={alertText(locale, "Active Alerts", "Hàng cảnh báo", "当前提醒")} data-testid="hud-alert-row">
      <span className="ttd-sr-only" aria-live="assertive" data-testid="alert-live-assertive">{blockingAnnouncement}</span>
      <span className="ttd-sr-only" aria-live="polite" data-testid="alert-live-polite">{advisoryAnnouncement}</span>

      {visible.map((alert, idx) => {
        const sev = SEVERITY_STYLE[alert.severity];
        const iconUrl = ALERT_ICON_MAP[alert.iconKey] ?? "/assets/icons/ui/win_news.png";
        const canSnooze = alert.snoozable !== false && alert.severity !== "blocking" && onSnooze !== undefined;
        const alertTip = createTooltipTriggerProps<HTMLButtonElement>({
          entityKey: `ui:alert:${alert.id}`,
          inlineFallback: buildInlineTooltip(
            `ui:alert:${alert.id}`, alert.title, alert.summary ?? alert.title,
            canSnooze ? alertText(locale, "Right-click or Delete to snooze", "Nhấp phải hoặc Delete để ẩn tạm", "右键或按 Delete 暂隐") : null,
          ),
        });
        return (
          <span key={alert.id} style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <button
              type="button"
              data-testid={`alert-btn-${alert.id}`}
              data-alert-severity={alert.severity}
              data-pennant="true"
              {...alertTip}
              aria-label={alert.title}
              onFocus={(ev) => { lastFocusedAlertRef.current = alert.id; alertTip.onFocus(ev); }}
              onClick={() => onActivate(alert)}
              onContextMenu={(ev) => { if (!canSnooze) return; ev.preventDefault(); onSnooze(alert.id); }}
              onKeyDown={(ev) => {
                if (ev.key === "Delete" && canSnooze) { ev.preventDefault(); onSnooze(alert.id); return; }
                alertTip.onKeyDown(ev);
              }}
              style={{
                position: "relative", width: btnW, height: btnH, display: "inline-flex", alignItems: "center",
                justifyContent: "center", padding: 3, borderRadius: "2px 2px 7px 7px",
                backgroundColor: sev.bg, border: `1.5px solid ${sev.border}`,
                borderTop: "3px solid var(--ttd-brass-bright)", boxShadow: "0 3px 7px var(--ttd-shadow)", cursor: "pointer",
              }}
            >
              <img src={iconUrl} alt="" width={btnW - 14} height={btnW - 14} style={{ objectFit: "contain" }} />
              <img src={sev.pip} alt="" width={11} height={11} style={{ position: "absolute", right: 1, bottom: 2, objectFit: "contain" }} />
            </button>
            {idx === lastBlockingIdx && hasAdvisoryVisible && (
              <span style={BLOCKING_DIVIDER_STYLE} aria-hidden="true" data-testid="alert-blocking-divider" />
            )}
          </span>
        );
      })}

      {hiddenBlocking > 0 && (
        <button type="button" style={{ ...OVERFLOW_CHIP_STYLE, backgroundColor: "var(--ttd-crimson-lacquer)", borderColor: "var(--ttd-crimson-edge)", color: "var(--ttd-gold-text)", cursor: "pointer" }} aria-expanded={overflowMode === "blocking"} aria-label={blockingOverflowLabel} {...blockingOverflowTip} onClick={() => setOverflowMode((m) => (m === "blocking" ? null : "blocking"))} data-testid="alert-overflow-blocking">
          +{hiddenBlocking}!
        </button>
      )}

      {hiddenOther > 0 && (
        <button type="button" style={{ ...OVERFLOW_CHIP_STYLE, cursor: "pointer" }} aria-expanded={overflowMode === "other"} aria-label={otherOverflowLabel} {...otherOverflowTip} onClick={() => setOverflowMode((m) => (m === "other" ? null : "other"))} data-testid="alert-overflow-other">
          +{hiddenOther}
        </button>
      )}

      {overflowMode !== null && popoverAlerts.length > 0 && (
        <div role="menu" aria-label={alertText(locale, "More alerts", "Cảnh báo khác", "更多提醒")} data-testid="alert-overflow-popover" style={{ position: "absolute", top: "calc(100% + 6px)", right: 0, minWidth: 240, maxWidth: 340, maxHeight: 260, overflowY: "auto", display: "flex", flexDirection: "column", gap: 4, padding: 6, borderRadius: 4, backgroundColor: "var(--ttd-lacquer-deep)", border: "1.5px solid var(--ttd-brass-bright)", boxShadow: "0 10px 24px var(--ttd-shadow)", zIndex: 2 }}>
          {popoverAlerts.map((alert) => {
            const iconUrl = ALERT_ICON_MAP[alert.iconKey] ?? "/assets/icons/ui/win_news.png";
            const canSnooze = alert.snoozable !== false && alert.severity !== "blocking" && onSnooze !== undefined;
            return (
              <button key={alert.id} type="button" role="menuitem" onClick={() => { setOverflowMode(null); onActivate(alert); }} onContextMenu={(ev) => { if (!canSnooze) return; ev.preventDefault(); onSnooze(alert.id); }} onKeyDown={(ev) => { if (ev.key === "Delete" && canSnooze) { ev.preventDefault(); onSnooze(alert.id); } }} style={{ display: "flex", alignItems: "center", gap: 6, width: "100%", padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-elevated)", color: "var(--ttd-gold-text)", textAlign: "left", fontSize: "var(--ttd-text-caption)", cursor: "pointer" }}>
                <img src={iconUrl} alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{alert.title}</span>
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
  return docked ? createPortal(row, dock.el) : row;
}
