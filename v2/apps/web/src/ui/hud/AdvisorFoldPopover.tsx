/**
 * Collapsible Song-Ming Rosewood Advisor Fold & News Unread Badge panel (`T-109`).
 *
 * Consumes `WorldSummaryView.advisor` (`AdvisorSummaryDto`) directly (zero extra RPCs),
 * folds server-authored recommendations into collapsible Warnings & Opportunities sections
 * cleanly at 720p & 1080p without clipping, and surfaces the synchronized News unread badge.
 * Strictly zero raw color literals, zero untyped casts, zero native HTML `title=`.
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import type { AdvisorSummaryDto, CharacterView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { PSEUDO_LOCALE } from "../../l10n/index.js";
import { uiText, type UiLang } from "../components/panel_styles.js";
import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../input/input_guards.js";
import { buildAdvisorFoldSections, useMutedAlertKinds, type AdvisorFoldSection } from "../overlays/hud_advisor_alerts.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { ALERT_ICON_MAP, type HudAlertItem } from "./AlertRow.js";
import { formatNewsUnreadBadge } from "./advisor_news_sync.js";
import { HUD_CHROME_ESC_UNWIND_EVENT } from "./shell_hotkeys_helpers.js";

export interface AdvisorFoldPopoverProps {
  readonly open: boolean;
  readonly player: CharacterView | null;
  readonly advisor: AdvisorSummaryDto | null | undefined;
  readonly newsUnreadCount: number;
  readonly locale: string;
  readonly mode?: "popover" | "inline";
  readonly devMode?: boolean;
  readonly onOpenWindow?: (kind: string, subject?: string, section?: string) => void;
  readonly onOpenNews?: () => void;
  readonly onClose?: () => void;
}

const POPOVER_SHELL_STYLE: CSSProperties = {
  position: "fixed",
  top: 76,
  right: 16,
  width: "min(360px, calc(100vw - 32px))",
  maxHeight: "calc(100vh - 224px)",
  display: "flex",
  flexDirection: "column",
  gap: 8,
  padding: 10,
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "0 12px 28px var(--ttd-shadow)",
  color: "var(--ttd-gold-text)",
  zIndex: "var(--ttd-z-hud-over-fullscreen, 46)",
  overflow: "hidden",
  pointerEvents: "auto",
};

const INLINE_SHELL_STYLE: CSSProperties = {
  ...POPOVER_SHELL_STYLE,
  position: "relative",
  top: undefined,
  right: undefined,
  width: "100%",
  maxWidth: 380,
  maxHeight: 460,
  zIndex: 1,
};

const SECTION_HEADER_BTN_STYLE: CSSProperties = {
  width: "100%",
  display: "flex",
  alignItems: "center",
  gap: 7,
  padding: "5px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-gold-tab)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  cursor: "pointer",
  textAlign: "left",
};

const ITEM_ROW_STYLE: CSSProperties = {
  width: "100%",
  display: "flex",
  alignItems: "flex-start",
  gap: 8,
  padding: "6px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-elevated)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  cursor: "pointer",
  textAlign: "left",
};

const COUNT_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  minWidth: 18,
  height: 18,
  padding: "0 5px",
  borderRadius: 9,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  fontVariantNumeric: "tabular-nums",
};

const NEWS_BADGE_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  minWidth: 18,
  height: 16,
  padding: "0 5px",
  borderRadius: 8,
  backgroundColor: "var(--ttd-news-badge-bg)",
  border: "1px solid var(--ttd-news-badge-border)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  lineHeight: 1,
  fontVariantNumeric: "tabular-nums",
};

/** Renders collapsible server-authored Advisor sections and the live News unread badge. */
export function AdvisorFoldPopover({
  open,
  player,
  advisor,
  newsUnreadCount,
  locale,
  mode = "popover",
  devMode = false,
  onOpenWindow,
  onOpenNews,
  onClose,
}: AdvisorFoldPopoverProps) {
  const lang: UiLang =
    locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  const panelRef = useRef<HTMLElement | null>(null);
  const mutedAlertKinds = useMutedAlertKinds();

  const sections = useMemo<readonly AdvisorFoldSection[]>(
    () => buildAdvisorFoldSections(lang, player, advisor, mutedAlertKinds),
    [advisor, lang, mutedAlertKinds, player],
  );
  const [expandedMap, setExpandedMap] = useState<Readonly<Record<string, boolean>>>(() => ({
    warnings: true,
    opportunities: true,
  }));

  useEffect(() => {
    if (!open || mode !== "popover" || onClose === undefined || typeof window === "undefined") {
      return undefined;
    }
    const unregister = registerHudPopoverEsc("advisor-fold", 35, onClose);
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev) || isCoveredByHigherSurface()) return;
      if (!isTopHudPopoverEsc("advisor-fold")) return;
      ev.preventDefault();
      ev.stopPropagation();
      onClose();
    };
    const onOutside = (ev: PointerEvent): void => {
      const target = ev.target;
      if (target instanceof Node && panelRef.current?.contains(target)) return;
      if (target instanceof Element && target.closest('[data-testid="btn-toggle-advisor-fold"]') !== null) return;
      onClose();
    };
    const onChromeUnwind = (ev: Event): void => {
      ev.preventDefault();
      onClose();
    };
    window.addEventListener("keydown", onEsc, { capture: true });
    window.addEventListener(HUD_CHROME_ESC_UNWIND_EVENT, onChromeUnwind);
    document.addEventListener("pointerdown", onOutside, { capture: true });
    return () => {
      unregister();
      window.removeEventListener("keydown", onEsc, { capture: true });
      window.removeEventListener(HUD_CHROME_ESC_UNWIND_EVENT, onChromeUnwind);
      document.removeEventListener("pointerdown", onOutside, { capture: true });
    };
  }, [mode, onClose, open]);

  if (!open) return null;

  const totalAlerts = sections.reduce((sum, s) => sum + s.items.length, 0);
  const newsBadgeText = formatNewsUnreadBadge(newsUnreadCount, 99);

  const newsTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:advisor:news",
    inlineFallback: buildInlineTooltip(
      "ui:advisor:news",
      uiText(lang, "World News & Chronicles", "Tin Thế Giới & Biên Niên", "天下邸报与编年"),
      newsUnreadCount > 0
        ? uiText(lang, `${newsUnreadCount} unread chronicle updates since your last visit.`, `${newsUnreadCount} tin mới chưa đọc kể từ lần xem trước.`, `自上次查阅以来新增 ${newsUnreadCount} 条未读邸报。`)
        : uiText(lang, "Open World News & Chronicles (N).", "Mở Tin Thế Giới & Biên Niên (N).", "打开天下邸报与编年 (N)。"),
    ),
  });

  const handleActivateItem = (item: HudAlertItem): void => {
    playUiCue("button_click");
    if (item.targetWindow !== undefined) {
      onOpenWindow?.(item.targetWindow, item.targetSubject ?? "", item.targetSection ?? "");
    }
    onClose?.();
  };

  const popoverShellStyle: CSSProperties =
    mode === "inline"
      ? INLINE_SHELL_STYLE
      : {
          ...POPOVER_SHELL_STYLE,
          top: devMode ? "116px" : "calc(76px + var(--ttd-dev-strip-offset, 0px))",
          maxHeight: devMode
            ? "calc(100vh - 312px)"
            : "calc(100vh - 272px - var(--ttd-dev-strip-offset, 0px))",
        };

  return (
    <section
      ref={panelRef}
      role="region"
      aria-label={uiText(lang, "Cultivation Advisor", "Cố Vấn Tu Luyện", "修行参谋")}
      data-testid="advisor-fold-panel"
      data-advisor-mode={mode}
      style={popoverShellStyle}
    >
      <header style={{ display: "flex", alignItems: "center", gap: 7, borderBottom: "1px solid var(--ttd-brass-line)", paddingBottom: 6 }}>
        <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={20} height={20} style={{ objectFit: "contain", flexShrink: 0 }} />
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-tab)", flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {uiText(lang, "Cultivation Advisor", "Cố Vấn Tu Luyện", "修行参谋")}
        </strong>
        <span style={COUNT_PILL_STYLE} data-testid="advisor-total-count">{totalAlerts}</span>
        {onClose !== undefined && mode === "popover" && (
          <button
            type="button"
            className="ttd-chrome-btn"
            aria-label={uiText(lang, "Close", "Đóng", "关闭")}
            data-testid="btn-advisor-close"
            onClick={onClose}
          >
            ×
          </button>
        )}
      </header>

      {/* Authoritative News Unread Badge bar (zero extra RPCs) */}
      <button
        type="button"
        data-testid="btn-advisor-open-news"
        style={{
          width: "100%",
          display: "flex",
          alignItems: "center",
          gap: 8,
          padding: "6px 9px",
          borderRadius: 3,
          border: `1px solid ${newsUnreadCount > 0 ? "var(--ttd-crimson-edge)" : "var(--ttd-brass-line)"}`,
          backgroundColor: newsUnreadCount > 0 ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-deep)",
          color: "var(--ttd-gold-tab)",
          fontFamily: "var(--ttd-font-body)",
          fontSize: "var(--ttd-text-compact)",
          fontWeight: 600,
          cursor: "pointer",
          textAlign: "left",
        }}
        onClick={() => {
          playUiCue("button_click");
          onOpenNews?.();
          onClose?.();
        }}
        {...newsTip}
      >
        <img src="/assets/icons/ui/win_news.png" alt="" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
        <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {uiText(lang, "World News & Chronicles", "Tin Thế Giới & Biên Niên", "天下邸报与编年")}
        </span>
        {newsBadgeText.length > 0 ? (
          <span style={NEWS_BADGE_PILL_STYLE} data-testid="advisor-news-badge">
            {newsBadgeText}
          </span>
        ) : (
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }} data-testid="advisor-news-caught-up">
            {uiText(lang, "Caught up", "Đã đọc hết", "已全部阅读")}
          </span>
        )}
      </button>

      {totalAlerts === 0 ? (
        <div
          data-testid="advisor-empty-state"
          style={{
            padding: "10px 8px",
            borderRadius: 3,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
            color: "var(--ttd-bone-muted)",
            fontSize: "var(--ttd-text-xs)",
            textAlign: "center",
          }}
        >
          {uiText(lang, "All clear — no pending advisor alerts.", "Mọi sự ổn thỏa — hiện không có cảnh báo cố vấn.", "诸事安稳——当前暂无参谋提醒。")}
        </div>
      ) : (
        <div
          data-testid="advisor-fold-scroll-body"
          style={{ flex: 1, minHeight: 0, overflowY: "auto", display: "flex", flexDirection: "column", gap: 8, paddingRight: 2 }}
        >
        {sections.map((section) => {
          if (section.items.length === 0) return null;
          const expanded = expandedMap[section.id] ?? section.defaultExpanded;
          return (
            <div key={section.id} style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid={`advisor-section-${section.id}`}>
              <button
                type="button"
                aria-expanded={expanded}
                data-testid={`advisor-section-toggle-${section.id}`}
                style={SECTION_HEADER_BTN_STYLE}
                onClick={() => {
                  playUiCue("tab_switch");
                  setExpandedMap((prev) => ({ ...prev, [section.id]: !expanded }));
                }}
              >
                <img src={section.iconUrl} alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {section.title}
                </span>
                <span style={COUNT_PILL_STYLE} data-testid={`advisor-section-count-${section.id}`}>
                  {section.items.length}
                </span>
                <span aria-hidden="true" style={{ color: "var(--ttd-brass-bright)", fontSize: "var(--ttd-text-xs)" }}>
                  {expanded ? "▾" : "▸"}
                </span>
              </button>

              {expanded && (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid={`advisor-section-list-${section.id}`}>
                  {section.items.map((item) => {
                    const iconSrc = ALERT_ICON_MAP[item.iconKey] ?? "/assets/icons/ui/win_news.png";
                    const itemTip = createTooltipTriggerProps<HTMLButtonElement>({
                      entityKey: `ui:advisor:item:${item.id}`,
                      inlineFallback: buildInlineTooltip(
                        `ui:advisor:item:${item.id}`,
                        item.title,
                        item.summary ?? uiText(lang, "Click to inspect.", "Nhấp để mở mục liên quan.", "点击查看详情。"),
                      ),
                    });
                    return (
                      <button
                        key={item.id}
                        type="button"
                        data-testid={`advisor-item-${item.id}`}
                        style={{
                          ...ITEM_ROW_STYLE,
                          borderLeftWidth: 3,
                          borderLeftColor: item.severity === "opportunity" ? "var(--ttd-jade)" : "var(--ttd-crimson-edge)",
                        }}
                        onClick={() => handleActivateItem(item)}
                        {...itemTip}
                      >
                        <img src={iconSrc} alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0, marginTop: 1 }} />
                        <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 1 }}>
                          <strong style={{ color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", lineHeight: 1.3 }}>
                            {item.title}
                          </strong>
                          {item.summary !== undefined && item.summary.length > 0 && (
                            <span style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-xs)", lineHeight: 1.3 }}>
                              {item.summary}
                            </span>
                          )}
                        </span>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          );
        })}
        </div>
      )}
    </section>
  );
}
