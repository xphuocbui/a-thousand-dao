/**
 * Top-layer nested lockable tooltip overlay (`ADR-0005`, `W21-02-04`, `W21-02-05`).
 *
 * Portals to `document.body` outside `bgContentRef.inert` (`RC608-P0-01`, `IC-M4-03`),
 * preserves `card_tooltip.png` painted parchment vignette, renders a rosewood header
 * icon plaque + brass filigree divider, renders `TooltipView.body_markup` strictly
 * through `parseMarkup` with `<InlineSymbol>` support (zero `dangerouslySetInnerHTML`),
 * attaches `<BreakdownTable>` when present, and supports safe-triangle pointer transit.
 */

import { useEffect, useRef, useState, type CSSProperties, type KeyboardEvent, type MouseEvent, type ReactNode } from "react";
import { createPortal } from "react-dom";
import type { TooltipView } from "@ttd/bridge-types";
import { parseMarkup, type L10nStore, type MarkupNode } from "../../l10n/index.js";
import { useDocumentColorblind } from "../components/asset_resolvers.js";
import { InlineSymbol, resolveEntityInlineIcon } from "../components/InlineSymbol.js";
import { isImeComposingEvent } from "../input/input_guards.js";
import { BreakdownTable } from "./BreakdownTable.js";
import {
  TOOLTIP_BADGE_STYLE, TOOLTIP_HEADER_BAR_STYLE, TOOLTIP_HINT_FOOTER_STYLE,
  TOOLTIP_ICON_PLAQUE_STYLE, TOOLTIP_SUBTITLE_STYLE, TOOLTIP_TITLE_STYLE,
  TooltipLockRing, TooltipWikiArrow, localizedTipLabel, splitLeadingWord,
} from "./TooltipLockRing.js";
import {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  closeAllRegisteredTooltipChains,
  type TooltipChain,
  type TooltipLevel,
} from "./tooltip_chain.js";
import {
  CARD_EST_HEIGHT, CARD_WIDTH, EDGE_MARGIN, LOADING_SUBTITLE_FALLBACK_MS, TOP_BAR_SAFE_Y,
  computeCardPosition, formatTooltipTitle, hasTooltipInteractiveContent, isPendingLoadingView,
  isProvinceTooltipKey, wrapTooltipCardTabKey, type TooltipAnchor, type TooltipAvoidRect,
} from "./tooltip_layout.js";
import { useTooltipSafeTriangle, type SafeCorridorState } from "./use_tooltip_chain_bridge.js";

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
  readonly onSafeTriangleChange?: (inCorridor: boolean) => void;
  readonly onPressWord: (level: number, key: string, keyboard: boolean) => void;
  readonly onLevelClick: (level: number, button: number) => void;
  readonly onCloseTop: () => void;
  readonly onCloseAll: () => void;
  readonly onOpenWiki: (slug: string) => void;
}

const CARD_STYLE: CSSProperties = {
  width: CARD_WIDTH,
  maxWidth: "calc(100vw - 28px)",
  color: "var(--ttd-ink-dark)",
};

function renderMarkupNodes(
  nodes: readonly MarkupNode[],
  levelIdx: number,
  currentKey: string,
  isWikiLevel: boolean,
  colorblind: boolean,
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
    if (node.kind === "symbol") {
      return <InlineSymbol key={reactKey} id={node.src ?? node.id} size={14} gapRight={2} colorblind={colorblind} />;
    }
    if (node.kind === "italic") {
      return (
        <em key={reactKey}>
          {renderMarkupNodes(node.children, levelIdx, currentKey, isWikiLevel, colorblind, onWordHover, onPressWord, reactKey, l10n)}
        </em>
      );
    }
    if (curNorm.length > 0 && node.key.trim().toLowerCase() === curNorm) {
      return <span key={reactKey}>{node.shown}</span>;
    }
    const linkIcon = resolveEntityInlineIcon(node.key, colorblind);
    const [firstWord, restLabel] = linkIcon !== null ? splitLeadingWord(node.shown) : [node.shown, ""];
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
        {linkIcon !== null ? (
          <>
            <span style={{ whiteSpace: "nowrap" }}>
              <img
                src={linkIcon}
                alt=""
                aria-hidden="true"
                width={14}
                height={14}
                decoding="sync"
                style={{ display: "inline-block", width: 14, height: 14, verticalAlign: "-0.15em", marginRight: 3, objectFit: "contain" }}
              />
              {firstWord}
            </span>
            {restLabel}
          </>
        ) : (
          node.shown
        )}
        {isWikiLevel && <TooltipWikiArrow />}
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
  onSafeTriangleChange,
  onPressWord,
  onLevelClick,
  onCloseTop,
  onCloseAll,
  onOpenWiki,
}: TooltipLayerProps) {
  const colorblind = useDocumentColorblind();
  const popRef = useRef<HTMLDivElement | null>(null);
  const lastDrawerSigRef = useRef<string | null>(null);
  const cardRefs = useRef<Map<number, HTMLElement>>(new Map());
  const returnFocusStackRef = useRef<Array<HTMLElement | null>>([]);
  const prevLevelCountRef = useRef(0);
  const safeCorridorRef = useRef<SafeCorridorState | null>(null);

  const [measuredHeights, setMeasuredHeights] = useState<Readonly<Record<number, number>>>({});
  const [timedOutKeys, setTimedOutKeys] = useState<ReadonlySet<string>>(() => new Set());
  const levels: readonly TooltipLevel<TooltipView>[] = chain.levels;
  const isOpen = levels.length > 0;
  const topLevel = levels[levels.length - 1];
  const topPending = topLevel !== undefined && isPendingLoadingView(topLevel.content);
  const topKey = topLevel?.key ?? "";
  const reducedMotion =
    typeof document !== "undefined" && document.documentElement.dataset.reducedMotion === "true";

  // Diagonal safe-triangle corridor tracking for nested cards and smooth trigger-to-card-0 transit (`W21-02-05`).
  useTooltipSafeTriangle(isOpen, anchor, levels, cardRefs, safeCorridorRef, onSafeTriangleChange);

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

  // Dismiss all registered tooltip chains immediately on shell navigation (`W22-WEB-P1-05`).
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onShellNav = (): void => {
      closeAllRegisteredTooltipChains();
      if (chain.isOpen()) onCloseAll();
    };
    window.addEventListener("ttd:shell-nav", onShellNav);
    return () => window.removeEventListener("ttd:shell-nav", onShellNav);
  }, [chain, onCloseAll]);

  // Observe `#root`, drawer, and full-screen host transitions cleanly (`RC8A-P1-07`, `RC15-8A-P1-10`, `W22-WEB-P1-05`).
  useEffect(() => {
    if (typeof document === "undefined") return undefined;
    const findDrawer = (): Element | null => document.querySelector('[data-testid="window-host-drawer"]');
    const findFull = (): Element | null => document.querySelector('[data-testid="full-screen-host"]');
    const readHostSig = (): string => {
      const d = findDrawer();
      const f = findFull();
      return `${d?.getAttribute("data-window-kind") ?? ""}|${d?.getAttribute("data-window-subject") ?? ""}|${f?.getAttribute("data-fullscreen-kind") ?? ""}`;
    };
    lastDrawerSigRef.current = readHostSig();
    if (!isOpen) {
      setMeasuredHeights((prev) => (Object.keys(prev).length === 0 ? prev : {}));
      return undefined;
    }
    const root = document.getElementById("root") ?? document.body;
    let observedDrawer: Element | null = findDrawer();
    let observedFull: Element | null = findFull();
    const bindAttrs = (
      obs: MutationObserver,
      target: Element | null,
      attrs: string[],
    ): void => {
      obs.disconnect();
      if (target !== null) obs.observe(target, { attributes: true, attributeFilter: attrs });
    };
    const onCheck = (): void => {
      const curDrawer = findDrawer();
      const curFull = findFull();
      if (curDrawer !== observedDrawer) {
        observedDrawer = curDrawer;
        bindAttrs(drawerObserver, curDrawer, ["data-window-kind", "data-window-subject"]);
      }
      if (curFull !== observedFull) {
        observedFull = curFull;
        bindAttrs(fullObserver, curFull, ["data-fullscreen-kind"]);
      }
      const nextSig = readHostSig();
      if (nextSig !== lastDrawerSigRef.current) {
        lastDrawerSigRef.current = nextSig;
        closeAllRegisteredTooltipChains();
        if (chain.isOpen()) onCloseAll();
      }
    };
    const rootObserver = new MutationObserver(onCheck);
    const drawerObserver = new MutationObserver(onCheck);
    const fullObserver = new MutationObserver(onCheck);
    rootObserver.observe(root, { childList: true, subtree: false });
    if (root.firstElementChild !== null && root.firstElementChild !== observedDrawer && root.firstElementChild !== observedFull) {
      rootObserver.observe(root.firstElementChild, { childList: true, subtree: false });
    }
    if (observedDrawer?.parentElement !== null && observedDrawer?.parentElement !== undefined && observedDrawer.parentElement !== root) {
      rootObserver.observe(observedDrawer.parentElement, { childList: true, subtree: false });
    }
    if (observedFull?.parentElement !== null && observedFull?.parentElement !== undefined && observedFull.parentElement !== root) {
      rootObserver.observe(observedFull.parentElement, { childList: true, subtree: false });
    }
    bindAttrs(drawerObserver, observedDrawer, ["data-window-kind", "data-window-subject"]);
    bindAttrs(fullObserver, observedFull, ["data-fullscreen-kind"]);
    return () => {
      rootObserver.disconnect();
      drawerObserver.disconnect();
      fullObserver.disconnect();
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
    if (!topPending || topKey.length === 0) return undefined;
    const fallbackTimer = window.setTimeout(() => {
      setTimedOutKeys((prev) => {
        if (prev.has(topKey)) return prev;
        const next = new Set(prev);
        next.add(topKey);
        return next;
      });
    }, LOADING_SUBTITLE_FALLBACK_MS);
    return () => window.clearTimeout(fallbackTimer);
  }, [topKey, topPending]);

  // ADR-0005 focus management: capture return-focus per level, focus keyboard-opened locked cards, restore on close (`RC16-8A-P1-05`).
  useEffect(() => {
    const prevCount = prevLevelCountRef.current;
    const nextCount = levels.length;
    prevLevelCountRef.current = nextCount;
    if (typeof document === "undefined") return;
    if (nextCount > prevCount) {
      const origin = document.activeElement instanceof HTMLElement ? document.activeElement : null;
      for (let i = prevCount; i < nextCount; i += 1) {
        returnFocusStackRef.current[i] = i === prevCount ? origin : null;
      }
      const top = levels[nextCount - 1];
      if (top?.locked) {
        const cardEl = cardRefs.current.get(nextCount - 1);
        if (cardEl !== undefined) {
          const focusable = cardEl.querySelector<HTMLElement>(
            'button:not([disabled]), a[href], [tabindex]:not([tabindex="-1"])',
          );
          (focusable ?? cardEl).focus();
        }
      }
    } else if (nextCount < prevCount) {
      let restoreTarget: HTMLElement | null = null;
      for (let i = nextCount; i < prevCount; i += 1) {
        const candidate = returnFocusStackRef.current[i] ?? null;
        if (candidate !== null && candidate.isConnected) {
          restoreTarget = candidate;
          break;
        }
      }
      returnFocusStackRef.current.length = nextCount;
      if (restoreTarget !== null && restoreTarget.isConnected) {
        restoreTarget.focus();
      } else if (nextCount > 0) {
        cardRefs.current.get(nextCount - 1)?.focus();
      }
    }
  }, [levels.length]);

  useEffect(() => {
    const el = popRef.current;
    if (el === null) return;
    const popEl = el as HTMLDivElement & { showPopover?: () => void; hidePopover?: () => void };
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
    <div ref={popRef} popover="manual" className="ttd-tooltip-popover" aria-hidden="true" />
  ) : (
    <div ref={popRef} popover="manual" className="ttd-tooltip-popover" data-testid="tooltip-layer" aria-live="polite">
      {levels.map((level, idx) => {
        const view = level.content;
        const pos = cardPositions[idx] ?? { left: EDGE_MARGIN, top: TOP_BAR_SAFE_Y };
        const wikiLevel = chain.isWikiLevel(idx);
        const nodes = parseMarkup(view.body_markup);
        const headerIcon = resolveEntityInlineIcon(view.key, colorblind);
        const pending = isPendingLoadingView(view);
        const loadingTimedOut = pending && timedOutKeys.has(level.key);
        const displayTitle = formatTooltipTitle(view, pending, l10n);
        const displaySubtitle = loadingTimedOut
          ? localizedTipLabel(l10n, "ui.tooltip.unavailable", "Details unavailable", "Chưa có chi tiết", "暂无详情")
          : view.subtitle;
        const showProvinceHint = idx === 0 && !pending && isProvinceTooltipKey(view.key);
        const hasInteractiveContent = hasTooltipInteractiveContent(level.locked, view, nodes);

        const handleMouseDown = (ev: MouseEvent<HTMLElement>): void => {
          if (ev.button === 1) {
            ev.preventDefault();
            ev.stopPropagation();
            onLevelClick(idx, MOUSE_BUTTON_MIDDLE);
            return;
          }
          if (ev.target instanceof Element && ev.target.closest("button, a") !== null) return;
          if (ev.button === 0) {
            ev.stopPropagation();
            onLevelClick(idx, MOUSE_BUTTON_LEFT);
          }
        };

        const handleCardKeyDown = (ev: KeyboardEvent<HTMLElement>): void => {
          if (level.locked && idx === levels.length - 1) {
            wrapTooltipCardTabKey(ev, cardRefs.current.get(idx));
          }
        };

        return (
          <article
            key={`${level.key}-${idx}`}
            ref={(el) => {
              if (el !== null) cardRefs.current.set(idx, el);
              else cardRefs.current.delete(idx);
            }}
            id={`${idPrefix}-${idx}`}
            role="tooltip"
            tabIndex={-1}
            className="ttd-kit-tooltip-card"
            data-testid={`tooltip-card-${idx}`}
            data-tooltip-key={view.key}
            data-locked={level.locked ? "true" : "false"}
            data-interactive={hasInteractiveContent ? "true" : "false"}
            style={{
              ...CARD_STYLE,
              left: pos.left,
              top: pos.top,
              maxHeight: `calc(100vh - ${TOP_BAR_SAFE_Y + EDGE_MARGIN}px)`,
              overflowY: "auto",
              zIndex: `calc(var(--ttd-z-tooltip-base, 90) + ${idx})`,
              pointerEvents: hasInteractiveContent ? "auto" : "none",
            }}
            onMouseEnter={() => {
              safeCorridorRef.current = null;
              onPointerLevelChange(idx, "");
            }}
            onMouseLeave={(ev) => {
              if (idx + 1 < levels.length) {
                safeCorridorRef.current = { apex: { x: ev.clientX, y: ev.clientY }, targetIdx: idx + 1 };
              }
              onPointerLevelChange(-1, "");
            }}
            onMouseDown={handleMouseDown}
            onKeyDown={handleCardKeyDown}
          >
            {level.locked && (
              <span className="ttd-kit-tooltip-pin" aria-hidden="true" data-testid={`tooltip-pin-${idx}`} />
            )}
            <div style={TOOLTIP_HEADER_BAR_STYLE} data-testid={`tooltip-header-${idx}`}>
              <div style={{ display: "flex", alignItems: "center", gap: 6, minWidth: 0 }}>
                {headerIcon !== null && (
                  <span style={TOOLTIP_ICON_PLAQUE_STYLE} data-testid={`tooltip-header-icon-${idx}`}>
                    <img src={headerIcon} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ width: 18, height: 18, objectFit: "contain" }} />
                  </span>
                )}
                <div style={{ minWidth: 0 }}>
                  <h3 style={TOOLTIP_TITLE_STYLE}>{displayTitle}</h3>
                  {displaySubtitle !== null && <div style={TOOLTIP_SUBTITLE_STYLE}>{displaySubtitle}</div>}
                </div>
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 4, flex: "none" }}>
                {!level.locked && chain.lockTimer && chain.lockDelay > 0 && (
                  <TooltipLockRing chain={chain} levelIdx={idx} reducedMotion={reducedMotion} />
                )}
                <span style={TOOLTIP_BADGE_STYLE}>{idx + 1}/{chain.depthMax}</span>
                {level.locked && (
                  <span style={{ ...TOOLTIP_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }} data-testid={`tooltip-locked-${idx}`}>
                    <img src="/assets/ui/ornaments/tooltip_pin_brass.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                    {localizedTipLabel(l10n, "ui.common.locked", "Locked", "Đã khóa", "已锁定")}
                  </span>
                )}
                {idx === levels.length - 1 && (
                  <button
                    type="button"
                    className="ttd-chrome-btn"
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

            <img
              src="/assets/ui/ornaments/divider_brass_filigree.png"
              alt=""
              aria-hidden="true"
              data-testid={`tooltip-divider-${idx}`}
              style={{ width: "100%", height: 6, objectFit: "contain", opacity: 0.72, marginTop: 4, display: "block" }}
            />

            <div style={{ marginTop: 5, color: "var(--ttd-ink-dark)" }}>
              {loadingTimedOut ? (
                <span style={{ fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
                  {localizedTipLabel(l10n, "ui.tooltip.no_extra_details", "No additional details recorded yet.", "Chưa ghi nhận thêm chi tiết.", "暂无更多详细记录。")}
                </span>
              ) : (
                renderMarkupNodes(nodes, idx, level.key, wikiLevel, colorblind, onPointerLevelChange, onPressWord, `lvl-${idx}`, l10n)
              )}
            </div>

            {view.breakdown !== null && (
              <BreakdownTable breakdown={view.breakdown} {...(l10n !== undefined ? { l10n } : {})} />
            )}

            {showProvinceHint && (
              <div style={TOOLTIP_HINT_FOOTER_STYLE} data-testid={`tooltip-province-hint-${idx}`}>
                {localizedTipLabel(
                  l10n,
                  "ui.tooltip.province_actions_hint",
                  "Click to inspect · Right-click actions",
                  "Nhấp để xem · Nhấp phải thao tác",
                  "左键查看 · 右键快捷操作",
                )}
              </div>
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
