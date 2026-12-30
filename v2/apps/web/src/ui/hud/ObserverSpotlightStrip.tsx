/**
 * v1 Observer Mode Bottom-Left 2x2 Spotlight Strip (`V19` OB-05, OB-06, Wave 25E Parity).
 *
 * - Renders up to 4 watched cultivator medallion cards in fixed v1 grid sizing
 *   (`278x64` wide / `272x50` compact 2-card peek / `186x48` compact expanded)
 * - Auto-suggested spotlights with `"Auto"` pill + 1-click Pin when 0 watched
 * - 3rd drama/goal/place micro-line on every card
 * - Fallen card: `Last Site` locate button + `Inspect Bio` icon button + optional `Follow Linked`
 * - Separate `focusedPid` (card focus for `]` / `Shift+]`) vs `followedPid` (camera lock)
 * - Collapse chevron glyphs (`▸`/`▾`) & compact 2-card peek toggle (`+n` / `2`)
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { registerObserverFollow } from "./observer_dock_store.js";
import { mergeSpotlightEntries, toObserverLang, useObserverDashboard } from "./observer_live_data.js";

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
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
};

export interface SpotlightEntry {
  readonly pid: string;
  readonly name: string;
  readonly realmLabel: string;
  readonly goalLine?: string;
  readonly alive: boolean;
  readonly isAutoSuggested?: boolean;
  readonly realmIndex?: number;
  readonly portraitUrl?: string;
  readonly placeId?: string;
  readonly linkedPid?: string;
  readonly linkedName?: string;
}

export interface ObserverSpotlightStripProps {
  readonly entries: readonly SpotlightEntry[];
  readonly suggestedEntries?: readonly SpotlightEntry[];
  readonly followedPid?: string;
  readonly focusedPid?: string;
  readonly compact?: boolean;
  readonly locale?: string;
  readonly onFollow: (pid: string) => void;
  readonly onInspect: (pid: string) => void;
  readonly onLocate?: (pid: string, placeId: string) => void;
  readonly onFollowLinked?: (pid: string) => void;
  readonly onPinSuggested?: (pid: string) => void;
  readonly onOpenWatchlist?: () => void;
}

function realmFrameBorderColor(realmIndex: number | undefined, alive: boolean): string {
  if (!alive) return "var(--ttd-sepia-line)";
  if ((realmIndex ?? 0) >= 4) return "var(--ttd-gold-tab)";
  if ((realmIndex ?? 0) >= 2) return "var(--ttd-brass-bright)";
  return "var(--ttd-brass-line)";
}

/** Flush bottom-left `576px` 2x2 Spotlight Strip of up to 4 watched or auto-suggested cultivator cards. */
export function ObserverSpotlightStrip({
  entries: baseEntries,
  suggestedEntries = [],
  followedPid = "",
  focusedPid = "",
  compact = false,
  locale = "en",
  onFollow,
  onInspect,
  onLocate,
  onFollowLinked,
  onPinSuggested,
  onOpenWatchlist,
}: ObserverSpotlightStripProps) {
  const [collapsed, setCollapsed] = useState(false);
  const [compactExpanded, setCompactExpanded] = useState(false);
  const entries = mergeSpotlightEntries(baseEntries, useObserverDashboard(), toObserverLang(locale));

  const onFollowRef = useRef(onFollow);
  onFollowRef.current = onFollow;
  useEffect(() => registerObserverFollow(followedPid, (pid) => onFollowRef.current(pid)), [followedPid]);

  const usingAuto = entries.length === 0 && suggestedEntries.length > 0;
  const sourceList = usingAuto
    ? suggestedEntries.slice(0, 4).map((e) => ({ ...e, isAutoSuggested: true }))
    : entries.slice(0, 4);
  const visibleCap = compact && !compactExpanded ? 2 : 4;
  const shown = sourceList.slice(0, visibleCap);
  const hiddenCount = Math.max(0, sourceList.length - shown.length);

  const stripWidth =
    sourceList.length === 0 || collapsed
      ? 260
      : compact && !compactExpanded
        ? 286
        : compact
          ? "min(392px, calc(100vw - 24px))"
          : "min(576px, calc(100vw - 24px))";

  const gridCols =
    compact && !compactExpanded
      ? "272px"
      : compact
        ? "repeat(2, minmax(0, 186px))"
        : "repeat(2, minmax(0, 278px))";

  return (
    <aside
      data-testid="observer-spotlight-strip"
      data-auto-suggested={usingAuto ? "true" : "false"}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 6,
        padding: 6,
        width: stripWidth,
        borderRadius: 3,
        backgroundColor: "var(--ttd-lacquer-translucent)",
        border: "1.5px solid var(--ttd-brass-bright)",
        boxShadow: "0 6px 18px var(--ttd-shadow)",
        color: "var(--ttd-gold-text)",
        pointerEvents: "auto",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
        <button
          type="button"
          onClick={() => setCollapsed((v) => !v)}
          data-testid="btn-spotlight-collapse"
          style={{ ...BTN_STYLE, flex: 1, justifyContent: "space-between", height: 26, padding: "0 8px" }}
        >
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={14} height={14} />
            <span>
              {obsText(locale, "Spotlights", "Tiêu điểm", "焦点")} ({sourceList.length}/4)
            </span>
          </span>
          <span>{collapsed ? "▸" : "▾"}</span>
        </button>

        {compact && !collapsed && sourceList.length > 2 && (
          <button
            type="button"
            style={BTN_STYLE}
            data-testid="btn-spotlight-peek-toggle"
            onClick={() => setCompactExpanded((v) => !v)}
          >
            {compactExpanded ? "2" : `+${hiddenCount}`}
          </button>
        )}
      </div>

      {!collapsed && (
        sourceList.length === 0 ? (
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
              gridTemplateColumns: gridCols,
              gap: 6,
            }}
          >
            {shown.map((item) => {
              const isFollowed = followedPid === item.pid;
              const isFocused = focusedPid === item.pid;
              const cardMinHeight = compact ? (compactExpanded ? 48 : 50) : 64;
              return (
                <div
                  key={item.pid}
                  data-testid={`spotlight-card-${item.pid}`}
                  data-focused={isFocused ? "true" : "false"}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 7,
                    minHeight: cardMinHeight,
                    padding: compact ? "4px 6px" : "6px 8px",
                    borderRadius: 2,
                    backgroundColor: isFollowed || isFocused ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-bg)",
                    border: `1.5px solid ${isFollowed || isFocused ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}`,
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
                      width: compact ? 34 : 42,
                      height: compact ? 40 : 50,
                      padding: 0,
                      flexShrink: 0,
                      borderRadius: 2,
                      overflow: "hidden",
                      border: `2px solid ${realmFrameBorderColor(item.realmIndex, item.alive)}`,
                      backgroundColor: "var(--ttd-lacquer-deep)",
                      cursor: "pointer",
                    }}
                  >
                    <img
                      src={item.alive ? (item.portraitUrl ?? "/assets/icons/ui/win_character.png") : "/assets/icons/ui/badge_memorial_tablet.png"}
                      alt={item.name}
                      width={42}
                      height={50}
                      style={{
                        width: "100%",
                        height: "100%",
                        objectFit: "cover",
                        objectPosition: "top center",
                        display: "block",
                        filter: item.alive ? undefined : "grayscale(0.85) sepia(0.3)",
                      }}
                    />
                  </button>
                  <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 1 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 4, minWidth: 0 }}>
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
                          flex: 1,
                          minWidth: 0,
                        }}
                      >
                        {item.name}
                      </button>
                      {item.isAutoSuggested && (
                        <span
                          data-testid="spotlight-auto-pill"
                          style={{
                            padding: "0 4px",
                            borderRadius: 2,
                            border: "1px solid var(--ttd-brass-line)",
                            backgroundColor: "var(--ttd-lacquer-header)",
                            color: "var(--ttd-bone-muted)",
                            fontSize: "var(--ttd-text-xs)",
                            flexShrink: 0,
                          }}
                        >
                          {obsText(locale, "Auto", "Tự động", "推荐")}
                        </span>
                      )}
                    </div>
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
                    {item.goalLine && item.goalLine.trim().length > 0 && (
                      <div
                        data-testid={`spotlight-goal-${item.pid}`}
                        style={{
                          fontSize: "var(--ttd-text-xs)",
                          color: "var(--ttd-gold-text)",
                          opacity: 0.88,
                          overflow: "hidden",
                          textOverflow: "ellipsis",
                          whiteSpace: "nowrap",
                        }}
                      >
                        {item.goalLine}
                      </div>
                    )}
                  </div>

                  <div style={{ display: "inline-flex", alignItems: "center", gap: 3, flexShrink: 0 }}>
                    {item.isAutoSuggested && onPinSuggested !== undefined && (
                      <button
                        type="button"
                        style={BTN_ACTIVE_STYLE}
                        data-testid={`btn-spotlight-pin-${item.pid}`}
                        aria-label={obsText(locale, `Pin ${item.name} to watchlist`, `Ghim ${item.name}`, `关注 ${item.name}`)}
                        onClick={() => onPinSuggested(item.pid)}
                      >
                        <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={12} height={12} />
                        <span>{obsText(locale, "Pin", "Ghim", "关注")}</span>
                      </button>
                    )}

                    {item.alive ? (
                      <button
                        type="button"
                        aria-label={obsText(locale, `Follow ${item.name}`, `Theo dõi ${item.name}`, `跟随 ${item.name}`)}
                        {...createTooltipTriggerProps<HTMLButtonElement>({
                          entityKey: `ui:spotlight:follow:${item.pid}`,
                          inlineFallback: buildInlineTooltip(`ui:spotlight:follow:${item.pid}`, item.name, obsText(locale, "Lock camera follow across seasons", "Khóa camera theo dõi qua các mùa", "跨季节锁定视角跟随")),
                          placement: "top-left",
                        })}
                        style={{ ...(isFollowed ? BTN_ACTIVE_STYLE : BTN_STYLE), width: 26, height: 26, padding: 0, borderRadius: "50%" }}
                        onClick={() => onFollow(item.pid)}
                      >
                        <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={13} height={13} />
                      </button>
                    ) : (
                      <>
                        {item.placeId !== undefined && onLocate !== undefined && (
                          <button
                            type="button"
                            style={BTN_STYLE}
                            data-testid={`btn-spotlight-last-place-${item.pid}`}
                            {...createTooltipTriggerProps<HTMLButtonElement>({
                              entityKey: `ui:spotlight:last_place:${item.pid}`,
                              inlineFallback: buildInlineTooltip(`ui:spotlight:last_place:${item.pid}`, obsText(locale, "Last Place", "Nơi cuối cùng", "最后行迹"), item.name),
                              placement: "top-left",
                            })}
                            onClick={() => onLocate(item.pid, item.placeId!)}
                          >
                            {obsText(locale, "Last Site", "Mộ địa", "故地")}
                          </button>
                        )}
                        <button
                          type="button"
                          style={{ ...BTN_STYLE, padding: "0 5px" }}
                          data-testid={`btn-spotlight-bio-${item.pid}`}
                          aria-label={obsText(locale, `Inspect Bio of ${item.name}`, `Xem tiểu sử ${item.name}`, `查看 ${item.name} 生平`)}
                          onClick={() => onInspect(item.pid)}
                        >
                          {obsText(locale, "Bio", "Sử", "传")}
                        </button>
                        {item.linkedPid && onFollowLinked !== undefined && (
                          <button
                            type="button"
                            style={BTN_ACTIVE_STYLE}
                            data-testid={`btn-spotlight-linked-${item.pid}`}
                            {...createTooltipTriggerProps<HTMLButtonElement>({
                              entityKey: `ui:spotlight:linked:${item.pid}`,
                              inlineFallback: buildInlineTooltip(`ui:spotlight:linked:${item.pid}`, item.linkedName ?? item.linkedPid, obsText(locale, "Follow linked cultivator", "Theo dõi người liên kết", "追随关联修士")),
                              placement: "top-left",
                            })}
                            onClick={() => onFollowLinked(item.linkedPid!)}
                          >
                            {obsText(locale, "Follow Linked", "Theo người thân", "追随关联")}
                          </button>
                        )}
                      </>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )
      )}
    </aside>
  );
}
