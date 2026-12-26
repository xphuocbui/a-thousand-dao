/**
 * Top-layer nested lockable tooltip overlay (`ADR-0005`).
 *
 * Portals to `document.body` outside `bgContentRef.inert` (`RC608-P0-01`, `IC-M4-03`),
 * renders `TooltipView.body_markup` strictly through `parseMarkup` (zero `dangerouslySetInnerHTML`),
 * attaches `<BreakdownTable>` when present, and supports pointer hover/click/middle-click
 * locking plus keyboard `Esc` unwind.
 */

import { useEffect, useRef, useState, type CSSProperties, type MouseEvent, type ReactNode } from "react";
import { createPortal } from "react-dom";
import type { TooltipView } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, parseMarkup, trUiText, type L10nStore, type MarkupNode, type SupportedUiLocale } from "../../l10n/index.js";
import { isImeComposingEvent } from "../input/input_guards.js";
import { BreakdownTable } from "./BreakdownTable.js";
import {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  type TooltipChain,
  type TooltipLevel,
} from "./tooltip_chain.js";
import {
  CARD_EST_HEIGHT,
  CARD_WIDTH,
  EDGE_MARGIN,
  LOADING_SUBTITLE_FALLBACK_MS,
  TOP_BAR_SAFE_Y,
  computeCardPosition,
  formatTooltipTitle,
  isPendingLoadingView,
  tooltipLabel,
  type TooltipAnchor,
  type TooltipAvoidRect,
} from "./tooltip_layout.js";

export type { TooltipAnchor, TooltipAvoidRect };

export interface TooltipLayerProps {
  readonly chain: TooltipChain<TooltipView>;
  readonly version: number;
  readonly anchor: TooltipAnchor;
  readonly l10n?: L10nStore;
  readonly idPrefix?: string;
  readonly avoidRects?: readonly TooltipAvoidRect[];
  readonly portal?: boolean;
  readonly onPointerLevelChange: (level: number, word: string) => void;
  readonly onPressWord: (level: number, key: string, keyboard: boolean) => void;
  readonly onLevelClick: (level: number, button: number) => void;
  readonly onCloseTop: () => void;
  readonly onCloseAll: () => void;
  readonly onOpenWiki: (slug: string) => void;
}

const CARD_STYLE: CSSProperties = {
  width: CARD_WIDTH,
  maxWidth: "calc(100vw - 28px)",
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
};

const TITLE_STYLE: CSSProperties = {
  margin: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-large)",
  fontWeight: 700,
  color: "var(--ttd-ink-gilt)",
  lineHeight: 1.15,
};

const SUBTITLE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-ink-muted)",
  marginTop: 2,
};

const BADGE_STYLE: CSSProperties = {
  padding: "1px 5px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-card)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-ink-gilt)",
  whiteSpace: "nowrap",
};

function resolveTipLang(l10n?: L10nStore): SupportedUiLocale {
  const raw = l10n?.activeLocale() ?? "en";
  return raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE ? raw : "en";
}

function localizedTipLabel(
  l10n: L10nStore | undefined,
  key: string,
  en: string,
  vi: string,
  zh: string,
): string {
  return tooltipLabel(l10n, key, trUiText(resolveTipLang(l10n), en, vi, zh, l10n));
}

function TooltipLockRing({
  chain,
  levelIdx,
  reducedMotion,
}: {
  readonly chain: TooltipChain<TooltipView>;
  readonly levelIdx: number;
  readonly reducedMotion: boolean;
}) {
  const [progress, setProgress] = useState<number>(() => {
    const lvl = chain.levels[levelIdx];
    if (lvl === undefined || lvl.locked || !chain.lockTimer || chain.lockDelay <= 0) return 0;
    return Math.min(1, Math.max(0, lvl.rest / chain.lockDelay));
  });

  useEffect(() => {
    if (!chain.lockTimer || chain.lockDelay <= 0) return undefined;
    let lastPv = -1;
    const timer = window.setInterval(() => {
      if (chain.progressVersion === lastPv) return;
      lastPv = chain.progressVersion;
      const lvl = chain.levels[levelIdx];
      if (lvl === undefined || lvl.locked) {
        setProgress(0);
        return;
      }
      setProgress(Math.min(1, Math.max(0, lvl.rest / chain.lockDelay)));
    }, 60);
    return () => window.clearInterval(timer);
  }, [chain, levelIdx]);

  if (progress <= 0) return null;
  return (
    <svg width={14} height={14} viewBox="0 0 16 16" aria-hidden="true" data-testid={`tooltip-lock-ring-${levelIdx}`}>
      <circle cx={8} cy={8} r={6} fill="none" stroke="var(--ttd-parchment-border)" strokeWidth={2} />
      <circle
        cx={8}
        cy={8}
        r={6}
        fill="none"
        stroke="var(--ttd-ink-gilt)"
        strokeWidth={2}
        strokeDasharray={37.7}
        strokeDashoffset={reducedMotion ? 0 : 37.7 * (1 - progress)}
        transform="rotate(-90 8 8)"
      />
    </svg>
  );
}

function renderMarkupNodes(
  nodes: readonly MarkupNode[],
  levelIdx: number,
  currentKey: string,
  isWikiLevel: boolean,
  onWordHover: (level: number, word: string) => void,
  onPressWord: (level: number, key: string, keyboard: boolean) => void,
  pathPrefix: string,
  l10n?: L10nStore,
): ReactNode[] {
  const curNorm = currentKey.trim().toLowerCase();
  return nodes.map((node, i) => {
    const reactKey = `${pathPrefix}-${i}`;
    if (node.kind === "text") {
      return <span key={reactKey}>{node.text}</span>;
    }
    if (node.kind === "italic") {
      return (
        <em key={reactKey}>
          {renderMarkupNodes(
            node.children,
            levelIdx,
            currentKey,
            isWikiLevel,
            onWordHover,
            onPressWord,
            reactKey,
            l10n,
          )}
        </em>
      );
    }
    if (curNorm.length > 0 && node.key.trim().toLowerCase() === curNorm) {
      return <span key={reactKey}>{node.shown}</span>;
    }
    return (
      <button
        key={reactKey}
        type="button"
        className="ttd-tooltip-link"
        data-tooltip-word={node.key}
        data-testid={`tooltip-link-${levelIdx}-${node.key}`}
        aria-label={`${node.shown} — ${isWikiLevel ? localizedTipLabel(l10n, "ui.tooltip.opens_in_wiki", "Opens in Wiki", "Mở trong Bách khoa", "在百科中打开") : localizedTipLabel(l10n, "ui.tooltip.inspect_details", "Inspect details", "Xem chi tiết", "查看详情")}`}
        onMouseEnter={() => onWordHover(levelIdx, node.key)}
        onMouseLeave={() => onWordHover(levelIdx, "")}
        onClick={(ev) => {
          ev.stopPropagation();
          onPressWord(levelIdx, node.key, false);
        }}
        onKeyDown={(ev) => {
          if (isImeComposingEvent(ev.nativeEvent)) return;
          if (ev.key === "Enter" || ev.key === "q" || ev.key === "Q" || ev.key === "F2") {
            ev.preventDefault();
            ev.stopPropagation();
            onPressWord(levelIdx, node.key, true);
          }
        }}
      >
        {node.shown}
        {isWikiLevel ? " ↗" : ""}
      </button>
    );
  });
}

/** Renders the active stacked tooltip chain inside a top-layer popover portaled to `document.body`. */
export function TooltipLayer({
  chain,
  version,
  anchor,
  l10n,
  idPrefix = "ttd-tooltip-card",
  avoidRects,
  portal = true,
  onPointerLevelChange,
  onPressWord,
  onLevelClick,
  onCloseTop,
  onCloseAll,
  onOpenWiki,
}: TooltipLayerProps) {
  const popRef = useRef<HTMLDivElement | null>(null);
  const lastDrawerKindRef = useRef<string | null>(null);
  const cardRefs = useRef<Map<number, HTMLElement>>(new Map());
  const [measuredHeights, setMeasuredHeights] = useState<Readonly<Record<number, number>>>({});
  const [timedOutKeys, setTimedOutKeys] = useState<ReadonlySet<string>>(() => new Set());
  const levels: readonly TooltipLevel<TooltipView>[] = chain.levels;
  const isOpen = levels.length > 0;
  const topLevel = levels[levels.length - 1];
  const topPending = topLevel !== undefined && isPendingLoadingView(topLevel.content);
  const topKey = topLevel?.key ?? "";
  const reducedMotion =
    typeof document !== "undefined" && document.documentElement.dataset.reducedMotion === "true";

  // Clear resolved or closed keys from `timedOutKeys` so retries never stay stuck.
  useEffect(() => {
    if (!topPending && topKey.length > 0) {
      setTimedOutKeys((prev) => {
        if (!prev.has(topKey)) return prev;
        const next = new Set(prev);
        next.delete(topKey);
        return next;
      });
    } else if (!isOpen) {
      setTimedOutKeys((prev) => (prev.size === 0 ? prev : new Set()));
    }
  }, [isOpen, topKey, topPending]);

  // Observe direct children of `#root` and any mounted `window-host-drawer` attribute cleanly (`RC8A-P1-07`, `RC15-8A-P1-10`).
  useEffect(() => {
    if (typeof document === "undefined") {
      return undefined;
    }
    const findDrawer = (): Element | null => document.querySelector('[data-testid="window-host-drawer"]');
    const readKind = (): string | null => findDrawer()?.getAttribute("data-window-kind") ?? null;
    // Always snapshot the current drawer kind on every open/close transition (`RC15-8A-P1-10`).
    lastDrawerKindRef.current = readKind();
    if (!isOpen) {
      setMeasuredHeights((prev) => (Object.keys(prev).length === 0 ? prev : {}));
      return undefined;
    }
    const root = document.getElementById("root") ?? document.body;
    let observedDrawer: Element | null = findDrawer();
    const onCheck = (): void => {
      const curDrawer = findDrawer();
      const nextKind = curDrawer?.getAttribute("data-window-kind") ?? null;
      if (curDrawer !== observedDrawer) {
        observedDrawer = curDrawer;
        if (curDrawer !== null) {
          drawerObserver.disconnect();
          drawerObserver.observe(curDrawer, { attributes: true, attributeFilter: ["data-window-kind"] });
        }
      }
      if (nextKind !== lastDrawerKindRef.current) {
        lastDrawerKindRef.current = nextKind;
        if (chain.isOpen()) {
          onCloseAll();
        }
      }
    };
    const rootObserver = new MutationObserver(onCheck);
    const drawerObserver = new MutationObserver(onCheck);
    rootObserver.observe(root, { childList: true, subtree: false });
    if (observedDrawer !== null) {
      drawerObserver.observe(observedDrawer, { attributes: true, attributeFilter: ["data-window-kind"] });
    }
    return () => {
      rootObserver.disconnect();
      drawerObserver.disconnect();
    };
  }, [chain, isOpen, onCloseAll]);

  // Measure rendered card heights only on structural version changes (decoupled from hover rest, `RC608-P2-12`).
  useEffect(() => {
    if (!isOpen) return;
    const next: Record<number, number> = {};
    let changed = false;
    for (let i = 0; i < levels.length; i += 1) {
      const el = cardRefs.current.get(i);
      if (el !== undefined) {
        const h = Math.round(el.getBoundingClientRect().height);
        if (h > 0 && measuredHeights[i] !== h) changed = true;
        next[i] = h;
      }
    }
    if (changed) setMeasuredHeights(next);
  }, [isOpen, levels.length, version]);

  // Graceful fallback if async entity fetch stalls: retain "Details unavailable" without close/reopen flicker (`RC608-P1-11`).
  useEffect(() => {
    if (!topPending || topKey.length === 0) {
      return undefined;
    }
    const fallbackTimer = window.setTimeout(() => {
      setTimedOutKeys((prev) => {
        if (prev.has(topKey)) return prev;
        const next = new Set(prev);
        next.add(topKey);
        return next;
      });
    }, LOADING_SUBTITLE_FALLBACK_MS);
    return () => {
      window.clearTimeout(fallbackTimer);
    };
  }, [topKey, topPending]);

  useEffect(() => {
    const el = popRef.current;
    if (el === null) {
      return;
    }
    const popEl = el as HTMLDivElement & {
      showPopover?: () => void;
      hidePopover?: () => void;
    };
    try {
      if (isOpen && typeof popEl.showPopover === "function" && !el.matches(":popover-open")) {
        popEl.showPopover();
      } else if (!isOpen && typeof popEl.hidePopover === "function" && el.matches(":popover-open")) {
        popEl.hidePopover();
      }
    } catch {
      // Fallback fixed positioning renders cleanly if browser lacks popover API.
    }
  }, [isOpen, version]);

  const cardPositions: Array<{ readonly left: number; readonly top: number; readonly height: number }> = [];
  if (isOpen) {
    for (let i = 0; i < levels.length; i += 1) {
      const parentPos = i > 0 ? (cardPositions[i - 1] ?? null) : null;
      const h = measuredHeights[i] ?? CARD_EST_HEIGHT;
      const pos = computeCardPosition(anchor, i, h, parentPos, avoidRects, cardPositions);
      cardPositions.push({ left: pos.left, top: pos.top, height: h });
    }
  }

  const content = !isOpen ? (
    <div
      ref={popRef}
      popover="manual"
      className="ttd-tooltip-popover"
      aria-hidden="true"
    />
  ) : (
    <div
      ref={popRef}
      popover="manual"
      className="ttd-tooltip-popover"
      data-testid="tooltip-layer"
      aria-live="polite"
    >
      {levels.map((level, idx) => {
        const view = level.content;
        const pos = cardPositions[idx] ?? { left: EDGE_MARGIN, top: TOP_BAR_SAFE_Y };
        const wikiLevel = chain.isWikiLevel(idx);
        const nodes = parseMarkup(view.body_markup);

        const handleMouseDown = (ev: MouseEvent<HTMLElement>): void => {
          if (ev.target instanceof Element && ev.target.closest("button, a") !== null) {
            return;
          }
          if (ev.button === 1) {
            ev.preventDefault();
            ev.stopPropagation();
            onLevelClick(idx, MOUSE_BUTTON_MIDDLE);
          } else if (ev.button === 0) {
            ev.stopPropagation();
            onLevelClick(idx, MOUSE_BUTTON_LEFT);
          }
        };

        const pending = isPendingLoadingView(view);
        const loadingTimedOut = pending && timedOutKeys.has(level.key);
        const displayTitle = formatTooltipTitle(view, pending, l10n);
        const displaySubtitle = loadingTimedOut
          ? localizedTipLabel(l10n, "ui.tooltip.unavailable", "Details unavailable", "Chưa có chi tiết", "暂无详情")
          : view.subtitle;

        return (
          <article
            key={`${level.key}-${idx}`}
            ref={(el) => {
              if (el !== null) cardRefs.current.set(idx, el);
              else cardRefs.current.delete(idx);
            }}
            id={`${idPrefix}-${idx}`}
            role="tooltip"
            className="ttd-kit-tooltip-card"
            data-testid={`tooltip-card-${idx}`}
            data-tooltip-key={view.key}
            data-locked={level.locked ? "true" : "false"}
            style={{
              ...CARD_STYLE,
              left: pos.left,
              top: pos.top,
              maxHeight: `calc(100vh - ${TOP_BAR_SAFE_Y + EDGE_MARGIN}px)`,
              overflowY: "auto",
              zIndex: `calc(var(--ttd-z-tooltip-base, 90) + ${idx})`,
              pointerEvents: "auto",
            }}
            onMouseEnter={() => {
              onPointerLevelChange(idx, "");
            }}
            onMouseLeave={() => {
              onPointerLevelChange(-1, "");
            }}
            onMouseDown={handleMouseDown}
          >
            {level.locked && (
              <span className="ttd-kit-tooltip-pin" aria-hidden="true" data-testid={`tooltip-pin-${idx}`} />
            )}
            <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 8 }}>
              <div style={{ minWidth: 0 }}>
                <h3 style={TITLE_STYLE}>{displayTitle}</h3>
                {displaySubtitle !== null && <div style={SUBTITLE_STYLE}>{displaySubtitle}</div>}
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 4, flex: "none" }}>
                {!level.locked && chain.lockTimer && chain.lockDelay > 0 && (
                  <TooltipLockRing chain={chain} levelIdx={idx} reducedMotion={reducedMotion} />
                )}
                <span style={BADGE_STYLE}>
                  {idx + 1}/{chain.depthMax}
                </span>
                {level.locked && (
                  <span style={{ ...BADGE_STYLE, borderColor: "var(--ttd-sepia-line)", display: "inline-flex", alignItems: "center", gap: 3 }} data-testid={`tooltip-locked-${idx}`}>
                    <img src="/assets/ui/ornaments/tooltip_pin_brass.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                    {localizedTipLabel(l10n, "ui.common.locked", "Locked", "Đã khóa", "已锁定")}
                  </span>
                )}
                {idx === levels.length - 1 && (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    aria-label={localizedTipLabel(l10n, "ui.common.close", "Close tooltip", "Đóng chú giải", "关闭提示")}
                    onClick={(ev) => {
                      ev.stopPropagation();
                      onCloseTop();
                    }}
                  >
                    ×
                  </button>
                )}
              </div>
            </div>

            <div style={{ marginTop: 6, color: "var(--ttd-ink-dark)" }}>
              {loadingTimedOut ? (
                <span style={{ fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
                  {localizedTipLabel(l10n, "ui.tooltip.no_extra_details", "No additional details recorded yet.", "Chưa ghi nhận thêm chi tiết.", "暂无更多详细记录。")}
                </span>
              ) : (
                renderMarkupNodes(
                  nodes,
                  idx,
                  level.key,
                  wikiLevel,
                  onPointerLevelChange,
                  onPressWord,
                  `lvl-${idx}`,
                  l10n,
                )
              )}
            </div>

            {view.breakdown !== null && (
              <BreakdownTable breakdown={view.breakdown} {...(l10n !== undefined ? { l10n } : {})} />
            )}

            {view.wiki_slug !== null && (
              <div style={{ marginTop: 8, display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {wikiLevel
                    ? localizedTipLabel(l10n, "ui.tooltip.opens_in_the_wiki", "Next link opens Wiki", "Liên kết tiếp mở Bách khoa", "下一链接打开百科")
                    : "Esc · Q"}
                </span>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid={`tooltip-wiki-${idx}`}
                  onClick={(ev) => {
                    ev.stopPropagation();
                    onOpenWiki(view.wiki_slug ?? view.key);
                  }}
                >
                  {localizedTipLabel(l10n, "ui.tooltip.open_in_wiki", "Wiki", "Bách khoa", "百科")}
                </button>
              </div>
            )}
          </article>
        );
      })}
    </div>
  );

  if (portal && typeof document !== "undefined") {
    return createPortal(content, document.body);
  }
  return content;
}
