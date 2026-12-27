/**
 * v1 Observer Mode Bottom-Left 2x2 Spotlight Strip (`V19` OB-05, OB-06).
 *
 * Renders up to 4 watched cultivator medallion cards in a `576px` 2x2 grid
 * (`repeat(2, 278px)`, `64px` card height) on dark rosewood lacquer with
 * realm-framed portraits, activity/realm line, inspect/follow/tomb actions,
 * and an empty-state CTA to pick rising figures from Watchlist.
 */

import { useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

const BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  gap: 4,
  height: 24,
  padding: "0 6px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};

const BTN_ACTIVE_STYLE: CSSProperties = {
  ...BTN_STYLE,
  backgroundColor: "var(--ttd-tab-active-bg)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
};

export interface SpotlightEntry {
  readonly pid: string;
  readonly name: string;
  readonly realmLabel: string;
  readonly alive: boolean;
  readonly portraitUrl?: string;
  readonly placeId?: string;
}

export interface ObserverSpotlightStripProps {
  readonly entries: readonly SpotlightEntry[];
  readonly followedPid?: string;
  readonly locale?: string;
  readonly onFollow: (pid: string) => void;
  readonly onInspect: (pid: string) => void;
  readonly onLocate?: (pid: string, placeId: string) => void;
  readonly onOpenWatchlist?: () => void;
}

/** Flush bottom-left `576px` 2x2 Spotlight Strip of up to 4 watched cultivator cards. */
export function ObserverSpotlightStrip({
  entries,
  followedPid = "",
  locale = "en",
  onFollow,
  onInspect,
  onLocate,
  onOpenWatchlist,
}: ObserverSpotlightStripProps) {
  const [collapsed, setCollapsed] = useState(false);
  const shown = entries.slice(0, 4);

  return (
    <aside
      data-testid="observer-spotlight-strip"
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 6,
        padding: 6,
        width: shown.length > 0 && !collapsed ? "min(576px, calc(100vw - 24px))" : 260,
        borderRadius: 3,
        backgroundColor: "var(--ttd-lacquer-translucent)",
        border: "1.5px solid var(--ttd-brass-bright)",
        boxShadow: "0 6px 18px var(--ttd-shadow)",
        color: "var(--ttd-gold-text)",
        pointerEvents: "auto",
      }}
    >
      <button
        type="button"
        onClick={() => setCollapsed((v) => !v)}
        style={{ ...BTN_STYLE, width: "100%", justifyContent: "space-between", height: 26, padding: "0 8px" }}
      >
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={14} height={14} />
          <span>
            {obsText(locale, "Spotlights", "Tiêu điểm", "焦点")} ({shown.length}/4)
          </span>
        </span>
        <span>{collapsed ? "+" : "−"}</span>
      </button>

      {!collapsed && (
        shown.length === 0 ? (
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, padding: "4px 6px" }}>
            <span style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-bone-muted)" }}>
              {obsText(locale, "No watched cultivators yet.", "Chưa theo dõi nhân vật nào.", "暂未关注修士。")}
            </span>
            {onOpenWatchlist !== undefined && (
              <button type="button" style={BTN_ACTIVE_STYLE} onClick={onOpenWatchlist} data-testid="btn-spotlight-pick-rising">
                {obsText(locale, "Pick rising figures", "Chọn nhân vật", "挑选关注")}
              </button>
            )}
          </div>
        ) : (
          <div
            data-testid="observer-spotlight-grid"
            style={{
              display: "grid",
              gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))",
              gap: 6,
            }}
          >
            {shown.map((item) => {
              const isFollowed = followedPid === item.pid;
              return (
                <div
                  key={item.pid}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 8,
                    minHeight: 64,
                    padding: "6px 8px",
                    borderRadius: 2,
                    backgroundColor: isFollowed ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-bg)",
                    border: `1px solid ${isFollowed ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}`,
                  }}
                >
                  <button
                    type="button"
                    onClick={() => onInspect(item.pid)}
                    {...createTooltipTriggerProps<HTMLButtonElement>({
                      entityKey: item.pid,
                      inlineFallback: buildInlineTooltip(item.pid, item.name, obsText(locale, "Inspect character", "Xem hồ sơ", "查看人物")),
                      placement: "top-left",
                    })}
                    style={{
                      width: 42,
                      height: 50,
                      padding: 0,
                      flexShrink: 0,
                      borderRadius: 2,
                      overflow: "hidden",
                      border: `1.5px solid ${item.alive ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`,
                      backgroundColor: "var(--ttd-lacquer-deep)",
                      cursor: "pointer",
                    }}
                  >
                    <img
                      src={item.alive ? (item.portraitUrl ?? "/assets/icons/ui/win_character.png") : "/assets/icons/ui/badge_memorial_tablet.png"}
                      alt={item.name}
                      width={42}
                      height={50}
                      style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
                    />
                  </button>
                  <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                    <button
                      type="button"
                      onClick={() => onInspect(item.pid)}
                      style={{
                        border: "none",
                        background: "transparent",
                        padding: 0,
                        textAlign: "left",
                        color: "var(--ttd-gold-tab)",
                        fontWeight: 700,
                        fontSize: "var(--ttd-text-compact)",
                        overflow: "hidden",
                        textOverflow: "ellipsis",
                        whiteSpace: "nowrap",
                        cursor: "pointer",
                      }}
                    >
                      {item.name}
                    </button>
                    <div
                      style={{
                        fontSize: "var(--ttd-text-xs)",
                        color: "var(--ttd-bone-muted)",
                        overflow: "hidden",
                        textOverflow: "ellipsis",
                        whiteSpace: "nowrap",
                      }}
                    >
                      {item.realmLabel}
                    </div>
                  </div>
                  {item.alive ? (
                    <button
                      type="button"
                      aria-label={obsText(locale, `Follow ${item.name}`, `Theo dõi ${item.name}`, `跟随 ${item.name}`)}
                      {...createTooltipTriggerProps<HTMLButtonElement>({
                        entityKey: `ui:spotlight:follow:${item.pid}`,
                        inlineFallback: buildInlineTooltip(`ui:spotlight:follow:${item.pid}`, item.name, obsText(locale, "Lock camera follow", "Khóa camera theo dõi", "锁定视角跟随")),
                        placement: "top-left",
                      })}
                      style={{ ...(isFollowed ? BTN_ACTIVE_STYLE : BTN_STYLE), width: 28, height: 28, padding: 0, borderRadius: "50%" }}
                      onClick={() => onFollow(item.pid)}
                    >
                      <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={14} height={14} />
                    </button>
                  ) : item.placeId !== undefined && onLocate !== undefined ? (
                    <button
                      type="button"
                      style={BTN_STYLE}
                      onClick={() => onLocate(item.pid, item.placeId!)}
                    >
                      {obsText(locale, "Site", "Mộ", "陵墓")}
                    </button>
                  ) : null}
                </div>
              );
            })}
          </div>
        )
      )}
    </aside>
  );
}
