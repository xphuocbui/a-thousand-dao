/**
 * Top-layer nested lockable tooltip overlay (`ADR-0005`, `W21-02-04`, `W21-02-05`).
 *
 * Portals to `document.body` outside `bgContentRef.inert` (`RC608-P0-01`, `IC-M4-03`),
 * preserves `card_tooltip.png` painted parchment vignette, renders a rosewood header
 * icon plaque + brass filigree divider, renders `TooltipView.body_markup` strictly
 * through `parseMarkup` with `<InlineSymbol>` support (zero `dangerouslySetInnerHTML`),
 * attaches `<BreakdownTable>` when present, and supports safe-triangle pointer transit.
 */

import type { ReactNode } from "react";
import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type KeyboardEvent, type MouseEvent } from "react";
import { createPortal } from "react-dom";
import type { TooltipView } from "@ttd/bridge-types";
import { parseMarkup, type L10nStore, type MarkupNode } from "../../l10n/index.js";
import { useDocumentColorblind } from "../components/asset_resolvers.js";
import { resolveEntityInlineIcon } from "../components/InlineSymbol.js";
import type { UiLang } from "../components/panel_styles.js";
import { BreakdownTable } from "./BreakdownTable.js";
import { TooltipBreadcrumbs, TooltipHeaderControls } from "./TooltipChrome.js";
import { TooltipItemCardBody } from "./TooltipItemCardBody.js";
import { resolveTooltipItemCard } from "./tooltip_item_card.js";
import {
  TOOLTIP_HEADER_BAR_STYLE, TOOLTIP_HINT_FOOTER_STYLE,
  TOOLTIP_ICON_PLAQUE_STYLE, TOOLTIP_SUBTITLE_STYLE, TOOLTIP_TITLE_STYLE,
  localizedTipLabel, renderTooltipMarkupNodes, tooltipShortcutHint, type TooltipWordHover,
} from "./TooltipLockRing.js";
import {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  closeAllRegisteredTooltipChains,
  runTooltipFocusRestore,
  type TooltipChain,
  type TooltipLevel,
  type TooltipPoint,
} from "./tooltip_chain.js";
import {
  CARD_EST_HEIGHT, CARD_WIDTH, EDGE_MARGIN, LOADING_SUBTITLE_FALLBACK_MS, TOP_BAR_SAFE_Y,
  computeCardPosition, formatTooltipTitle, hasTooltipInteractiveContent, isPendingLoadingView,
  isProvinceTooltipKey, measureCards, sameMeasurements, wrapTooltipCardTabKey,
  type MeasuredCard, type TooltipAnchor, type TooltipAvoidRect,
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
  /** Where the pointer left the root trigger: `null` while still on it, `undefined` when unknown. */
  readonly getTriggerExit?: () => TooltipPoint | null | undefined;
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
  nodes: readonly MarkupNode[], levelIdx: number, currentKey: string, isWikiLevel: boolean,
  colorblind: boolean, onWordHover: TooltipWordHover,
  onPressWord: (level: number, key: string, keyboard: boolean) => void, pathPrefix: string, l10n?: L10nStore,
): ReactNode[] {
  return renderTooltipMarkupNodes(nodes, levelIdx, currentKey, isWikiLevel, colorblind, onWordHover, onPressWord, pathPrefix, l10n);
}

/** Renders the active stacked tooltip chain inside a top-layer popover portaled to `document.body`. */
export function TooltipLayer({
  chain,
  version,
  anchor: liveAnchor,
  l10n,
  idPrefix = "ttd-tooltip-card",
  avoidRects: liveAvoidRects,
  portal = true,
  onPointerLevelChange,
  onSafeTriangleChange,
  getTriggerExit,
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
  /** Chain levels at the last focus pass (the chain mutates its own array, so this is a copy). */
  const prevLevelsRef = useRef<readonly TooltipLevel<TooltipView>[]>([]);
  const safeCorridorRef = useRef<SafeCorridorState | null>(null);

  const [measured, setMeasured] = useState<Readonly<Record<number, MeasuredCard>>>({});
  const [timedOutKeys, setTimedOutKeys] = useState<ReadonlySet<string>>(() => new Set());
  const levels: readonly TooltipLevel<TooltipView>[] = chain.levels;
  const isOpen = levels.length > 0;
  const topLevel = levels[levels.length - 1];
  const topPending = topLevel !== undefined && isPendingLoadingView(topLevel.content);
  const topKey = topLevel?.key ?? "";

  // Hosts move the anchor as soon as a sibling is hovered; an open root card stays where it opened.
  const placementRef = useRef<{ readonly root: TooltipLevel<TooltipView> | undefined; readonly anchor: TooltipAnchor; readonly avoidRects: readonly TooltipAvoidRect[] | undefined } | null>(null);
  if (placementRef.current === null || !isOpen || placementRef.current.root !== levels[0]) {
    placementRef.current = { root: levels[0], anchor: liveAnchor, avoidRects: liveAvoidRects };
  }
  const { anchor, avoidRects } = placementRef.current;

  /** Closes every card above `count`, then drops the pointer level those cards held. */
  const unwindTo = (count: number): void => {
    if (count <= 0) {
      onCloseAll();
      onPointerLevelChange(-1, "");
      return;
    }
    for (let n = levels.length; n > count; n -= 1) onCloseTop();
    onPointerLevelChange(-1, "");
  };

  const handleWordHover: TooltipWordHover = (levelIdx, word, exit) => {
    if (levels[levelIdx + 1] !== undefined) {
      if (exit !== undefined) safeCorridorRef.current = { apex: exit, targetIdx: levelIdx + 1 };
      else if (levels[levelIdx + 1]?.source === word) safeCorridorRef.current = null;
    }
    onPointerLevelChange(levelIdx, word);
  };

  // Diagonal safe-triangle corridor tracking for nested cards and smooth trigger-to-card-0 transit (`W21-02-05`).
  useTooltipSafeTriangle(isOpen, anchor, levels, cardRefs, safeCorridorRef, onSafeTriangleChange, getTriggerExit);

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
      setMeasured((prev) => (Object.keys(prev).length === 0 ? prev : {}));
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

  // Show the popover, then measure, both before paint: cards inside a hidden popover measure 0.
  useLayoutEffect(() => {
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

  // Place cards by their real height before the browser paints, so they never appear and then jump.
  useLayoutEffect(() => {
    if (!isOpen) return undefined;
    const measure = (): void => {
      setMeasured((prev) => {
        const next = measureCards(cardRefs.current, levels.length);
        return sameMeasurements(prev, next) ? prev : next;
      });
    };
    measure();
    if (typeof ResizeObserver === "undefined") return undefined;
    // Item catalogs and fallback text can resize a card without a chain version change.
    const observer = new ResizeObserver(measure);
    for (const el of cardRefs.current.values()) observer.observe(el);
    return () => observer.disconnect();
  }, [isOpen, levels, levels.length, version]);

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
  // `Q` / `F2` over an open hover card replaces it, so a new card can appear without the level count growing.
  useEffect(() => {
    const prevLevels = prevLevelsRef.current;
    const prevCount = prevLevels.length;
    const nextCount = levels.length;
    prevLevelsRef.current = [...levels];
    if (typeof document === "undefined") return;
    const grew = nextCount > prevCount;
    const replaced = !grew && topLevel?.locked === true && topLevel.keyboard && !prevLevels.includes(topLevel);
    if (grew || replaced) {
      const from = grew ? prevCount : nextCount - 1;
      const active = document.activeElement instanceof HTMLElement ? document.activeElement : null;
      // A replaced card that held focus drops it to `body`; its own return target is still the right one.
      const origin = replaced && active === document.body ? (returnFocusStackRef.current[from] ?? null) : active;
      returnFocusStackRef.current.length = Math.min(returnFocusStackRef.current.length, nextCount);
      for (let i = from; i < nextCount; i += 1) {
        returnFocusStackRef.current[i] = i === from ? origin : null;
      }
      if (topLevel?.locked) {
        const cardEl = cardRefs.current.get(nextCount - 1);
        // Focus the dialog itself: its first control would be `×`, one Enter away from closing it.
        cardEl?.focus({ preventScroll: true });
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
      // Closed cards drop focus to `body`; anywhere else means the player moved on, so leave it there.
      const active = document.activeElement;
      if (active !== null && active !== document.body && popRef.current?.contains(active) !== true) return;
      const target = restoreTarget ?? (nextCount > 0 ? cardRefs.current.get(nextCount - 1) : undefined);
      runTooltipFocusRestore(() => target?.focus({ preventScroll: true }));
    }
  }, [levels, levels.length, topLevel]);

  const ITEM_CARD_TOOLTIP_WIDTH = 348;
  const rawLocaleForCards = l10n?.activeLocale();
  const cardLangForPos: UiLang = rawLocaleForCards === "vi" || rawLocaleForCards === "zh_CN" ? rawLocaleForCards : "en";
  const cardPositions: Array<{ readonly left: number; readonly top: number; readonly height: number; readonly width: number }> = [];
  if (isOpen) {
    for (let i = 0; i < levels.length; i += 1) {
      const lv = levels[i];
      const isItemCard = lv !== undefined && !isPendingLoadingView(lv.content) && resolveTooltipItemCard(lv.content, cardLangForPos) !== null;
      const w = isItemCard ? ITEM_CARD_TOOLTIP_WIDTH : CARD_WIDTH;
      const parentPos = i > 0 ? (cardPositions[i - 1] ?? null) : null;
      const h = measured[i]?.height ?? CARD_EST_HEIGHT;
      const pos = computeCardPosition(anchor, i, h, parentPos, avoidRects, cardPositions, w);
      cardPositions.push({ left: pos.left, top: pos.top, height: h, width: w });
    }
  }

  const content = !isOpen ? (
    <div ref={popRef} popover="manual" className="ttd-tooltip-popover" aria-hidden="true" />
  ) : (
    <div ref={popRef} popover="manual" className="ttd-tooltip-popover" data-testid="tooltip-layer">
      {levels.map((level, idx) => {
        const view = level.content;
        const pos = cardPositions[idx] ?? { left: EDGE_MARGIN, top: TOP_BAR_SAFE_Y };
        const wikiLevel = chain.isWikiLevel(idx);
        const nodes = parseMarkup(view.body_markup);
        const headerIcon = resolveEntityInlineIcon(view.key, colorblind);
        const pending = isPendingLoadingView(view);
        const loadingTimedOut = pending && timedOutKeys.has(level.key);
        const rawLoc = l10n?.activeLocale();
        const itemCardLang: UiLang = rawLoc === "vi" || rawLoc === "zh_CN" ? rawLoc : "en";
        const itemCardPayload = !pending ? resolveTooltipItemCard(view, itemCardLang) : null;
        const displayTitle = formatTooltipTitle(view, pending, l10n);
        const displaySubtitle = loadingTimedOut
          ? localizedTipLabel(l10n, "ui.tooltip.unavailable", "Details unavailable", "Chưa có chi tiết", "暂无详情")
          : view.subtitle;
        const showProvinceHint = idx === 0 && !pending && isProvinceTooltipKey(view.key);
        const hasInteractiveContent = hasTooltipInteractiveContent(level.locked, view, nodes, {
          scrollable: measured[idx]?.overflows === true,
        });
        const controls = (
          <TooltipHeaderControls
            levelIdx={idx}
            locked={level.locked}
            interactive={hasInteractiveContent}
            lockDelay={chain.lockTimer ? chain.lockDelay : 0}
            l10n={l10n}
            onClose={() => unwindTo(idx)}
          />
        );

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
            role={level.locked ? "dialog" : "tooltip"}
            aria-label={level.locked ? displayTitle : undefined}
            tabIndex={-1}
            className="ttd-kit-tooltip-card"
            data-testid={`tooltip-card-${idx}`}
            data-tooltip-key={view.key}
            data-locked={level.locked ? "true" : "false"}
            data-interactive={hasInteractiveContent ? "true" : "false"}
            data-item-card={itemCardPayload !== null ? "true" : undefined}
            style={{
              ...CARD_STYLE,
              ...(itemCardPayload !== null ? { width: 348 } : {}),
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
            <TooltipBreadcrumbs
              levels={levels}
              levelIdx={idx}
              depthMax={chain.depthMax}
              l10n={l10n}
              onReturnTo={(target) => {
                // Lock directly: `chain.click` ignores left-clicks when the "click" lock setting is off.
                chain.lock(target);
                unwindTo(target + 1);
              }}
            />
            {itemCardPayload !== null ? (
              <TooltipItemCardBody
                view={view}
                payload={itemCardPayload}
                levelIdx={idx}
                controls={controls}
                wikiLevel={wikiLevel}
                colorblind={colorblind}
                {...(l10n !== undefined ? { l10n } : {})}
                onOpenWiki={onOpenWiki}
              />
            ) : (
              <>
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
              {controls}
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
                renderMarkupNodes(nodes, idx, level.key, wikiLevel, colorblind, handleWordHover, onPressWord, `lvl-${idx}`, l10n)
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

            {!pending && view.wiki_slug !== null && (
              <div style={{ marginTop: 8, display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {wikiLevel
                    ? localizedTipLabel(l10n, "ui.tooltip.opens_in_the_wiki", "Next link opens Wiki", "Liên kết tiếp mở Bách khoa", "下一链接打开百科")
                    : tooltipShortcutHint(l10n)}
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
              </>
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
