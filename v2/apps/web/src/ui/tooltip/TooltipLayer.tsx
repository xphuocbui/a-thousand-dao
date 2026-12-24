/**
 * Top-layer nested lockable tooltip overlay (`ADR-0005`).
 *
 * Uses `popover="manual"` (with safe feature-detection for older engines),
 * renders `TooltipView.body_markup` strictly through Lane 2D `parseMarkup`
 * (zero `dangerouslySetInnerHTML`), attaches `<BreakdownTable>` when present,
 * and supports pointer hover/click/middle-click locking plus keyboard `Esc` unwind.
 */

import { useEffect, useRef, useState, type CSSProperties, type MouseEvent, type ReactNode } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import { parseMarkup, type L10nStore, type MarkupNode } from "../../l10n/index.js";
import { BreakdownTable } from "./BreakdownTable.js";
import {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  type TooltipChain,
  type TooltipLevel,
} from "./tooltip_chain.js";

export interface TooltipAnchor {
  readonly x: number;
  readonly y: number;
}

export interface TooltipLayerProps {
  readonly chain: TooltipChain<TooltipView>;
  readonly version: number;
  readonly anchor: TooltipAnchor;
  readonly l10n?: L10nStore;
  readonly onPointerLevelChange: (level: number, word: string) => void;
  readonly onPressWord: (level: number, key: string, keyboard: boolean) => void;
  readonly onLevelClick: (level: number, button: number) => void;
  readonly onCloseTop: () => void;
  readonly onOpenWiki: (slug: string) => void;
}

const CARD_WIDTH = 312;
const CARD_EST_HEIGHT = 220;
const CARD_GAP_X = 22;
const CARD_GAP_Y = 14;
const EDGE_MARGIN = 14;
const LOADING_SUBTITLE_FALLBACK_MS = 1400;
const LOADING_AUTO_DISMISS_MS = 2200;
const RAW_ENTITY_ID_RE = /^(?:[psvl]\d+|mk:[A-Za-z0-9_]+)$/i;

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

function isPendingLoadingView(view: TooltipView): boolean {
  return (
    view.body_markup.length === 0 &&
    view.breakdown === null &&
    (view.subtitle === "Loading..." || view.subtitle === "Loading…")
  );
}

function formatTooltipTitle(view: TooltipView, pending: boolean, l10n?: L10nStore): string {
  if (pending && RAW_ENTITY_ID_RE.test(view.title.trim())) {
    const id = view.title.trim().toLowerCase();
    if (id.startsWith("p")) return label(l10n, "ui.tooltip.character_record", "Character details");
    if (id.startsWith("s")) return label(l10n, "ui.tooltip.sect_record", "Sect details");
    if (id.startsWith("v")) return label(l10n, "ui.tooltip.province_record", "Province details");
    if (id.startsWith("l")) return label(l10n, "ui.tooltip.place_record", "Place details");
    if (id.startsWith("mk:")) return label(l10n, "ui.tooltip.market_record", "Market details");
  }
  return view.title;
}

function label(l10n: L10nStore | undefined, key: string, fallback: string): string {
  if (l10n !== undefined) {
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) {
      return out;
    }
  }
  return fallback;
}

function renderMarkupNodes(
  nodes: readonly MarkupNode[],
  levelIdx: number,
  isWikiLevel: boolean,
  onWordHover: (level: number, word: string) => void,
  onPressWord: (level: number, key: string, keyboard: boolean) => void,
  pathPrefix: string,
): ReactNode[] {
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
            isWikiLevel,
            onWordHover,
            onPressWord,
            reactKey,
          )}
        </em>
      );
    }
    return (
      <button
        key={reactKey}
        type="button"
        className="ttd-tooltip-link"
        data-tooltip-word={node.key}
        data-testid={`tooltip-link-${levelIdx}-${node.key}`}
        title={isWikiLevel ? "Opens in Wiki" : "Inspect details"}
        onMouseEnter={() => onWordHover(levelIdx, node.key)}
        onMouseLeave={() => onWordHover(levelIdx, "")}
        onClick={(ev) => {
          ev.stopPropagation();
          onPressWord(levelIdx, node.key, false);
        }}
        onKeyDown={(ev) => {
          if (ev.key === "Enter" || ev.key === "q" || ev.key === "Q") {
            ev.preventDefault();
            ev.stopPropagation();
            onPressWord(levelIdx, node.key, true);
          }
        }}
      >
        {node.shown}
      </button>
    );
  });
}

function computeCardPosition(
  anchor: TooltipAnchor,
  index: number,
): { readonly left: number; readonly top: number } {
  const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
  const vh = typeof window !== "undefined" ? window.innerHeight : 720;
  let left = anchor.x + CARD_GAP_X + index * 24;
  if (left + CARD_WIDTH + EDGE_MARGIN > vw) {
    const flipped = anchor.x - CARD_WIDTH - CARD_GAP_X - index * 12;
    left = flipped >= EDGE_MARGIN ? flipped : Math.max(EDGE_MARGIN, vw - CARD_WIDTH - EDGE_MARGIN - index * 12);
  }
  let top = anchor.y + CARD_GAP_Y + index * 20;
  if (top + CARD_EST_HEIGHT + EDGE_MARGIN > vh) {
    const flippedTop = anchor.y - CARD_EST_HEIGHT - CARD_GAP_Y - index * 10;
    top = flippedTop >= EDGE_MARGIN ? flippedTop : Math.max(EDGE_MARGIN, vh - CARD_EST_HEIGHT - EDGE_MARGIN - index * 10);
  }
  return { left, top };
}

/** Renders the active stacked tooltip chain inside a top-layer popover. */
export function TooltipLayer({
  chain,
  version: _version,
  anchor,
  l10n,
  onPointerLevelChange,
  onPressWord,
  onLevelClick,
  onCloseTop,
  onOpenWiki,
}: TooltipLayerProps) {
  const popRef = useRef<HTMLDivElement | null>(null);
  const lastDrawerKindRef = useRef<string | null>(null);
  const [timedOutKeys, setTimedOutKeys] = useState<ReadonlySet<string>>(() => new Set());
  const levels: readonly TooltipLevel<TooltipView>[] = chain.levels;
  const isOpen = levels.length > 0;
  const topLevel = levels[levels.length - 1];
  const topPending = topLevel !== undefined && isPendingLoadingView(topLevel.content);
  const topKey = topLevel?.key ?? "";
  const topLocked = topLevel?.locked ?? false;

  // Dismiss stale tooltips automatically when switching drawer windows so cards never linger across views.
  useEffect(() => {
    if (typeof document === "undefined" || !isOpen) {
      lastDrawerKindRef.current =
        typeof document !== "undefined"
          ? (document.querySelector('[data-testid="window-host-drawer"]')?.getAttribute("data-window-kind") ?? null)
          : null;
      return undefined;
    }
    const readKind = (): string | null =>
      document.querySelector('[data-testid="window-host-drawer"]')?.getAttribute("data-window-kind") ?? null;
    if (lastDrawerKindRef.current === null) {
      lastDrawerKindRef.current = readKind();
    }
    const observer = new MutationObserver(() => {
      const nextKind = readKind();
      if (nextKind !== lastDrawerKindRef.current) {
        lastDrawerKindRef.current = nextKind;
        if (chain.isOpen()) {
          chain.closeAll();
          onCloseTop();
        }
      }
    });
    observer.observe(document.body, {
      attributes: true,
      subtree: true,
      childList: true,
      attributeFilter: ["data-window-kind"],
    });
    return () => observer.disconnect();
  }, [chain, isOpen, onCloseTop]);

  // Graceful fallback if async entity fetch returns empty or stalls on "Loading...".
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
    const dismissTimer = !topLocked
      ? window.setTimeout(() => {
          const cur = chain.levels[chain.levels.length - 1];
          if (cur !== undefined && cur.key === topKey && !cur.locked && isPendingLoadingView(cur.content)) {
            onCloseTop();
          }
        }, LOADING_AUTO_DISMISS_MS)
      : null;
    return () => {
      window.clearTimeout(fallbackTimer);
      if (dismissTimer !== null) window.clearTimeout(dismissTimer);
    };
  }, [chain, onCloseTop, topKey, topLocked, topPending]);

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
  }, [isOpen, _version]);

  if (!isOpen) {
    return (
      <div
        ref={popRef}
        popover="manual"
        className="ttd-tooltip-popover"
        aria-hidden="true"
      />
    );
  }

  return (
    <div
      ref={popRef}
      popover="manual"
      className="ttd-tooltip-popover"
      data-testid="tooltip-layer"
    >
      {levels.map((level, idx) => {
        const view = level.content;
        const pos = computeCardPosition(anchor, idx);
        const wikiLevel = chain.isWikiLevel(idx);
        const nodes = parseMarkup(view.body_markup);

        const handleMouseDown = (ev: MouseEvent<HTMLElement>): void => {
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
          ? label(l10n, "ui.tooltip.unavailable", "Details unavailable")
          : view.subtitle;

        return (
          <article
            key={`${level.key}-${idx}`}
            id={`ttd-tooltip-card-${idx}`}
            role="tooltip"
            className="ttd-kit-tooltip-card"
            data-testid={`tooltip-card-${idx}`}
            data-tooltip-key={view.key}
            data-locked={level.locked ? "true" : "false"}
            style={{
              ...CARD_STYLE,
              left: pos.left,
              top: pos.top,
              zIndex: 90 + idx,
              pointerEvents: level.locked ? "auto" : "none",
            }}
            onMouseEnter={() => {
              if (level.locked) onPointerLevelChange(idx, "");
            }}
            onMouseLeave={() => {
              if (level.locked) onPointerLevelChange(-1, "");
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
                <span style={BADGE_STYLE}>
                  {idx + 1}/{chain.depthMax}
                </span>
                {level.locked && (
                  <span style={{ ...BADGE_STYLE, borderColor: "var(--ttd-sepia-line)", display: "inline-flex", alignItems: "center", gap: 3 }} data-testid={`tooltip-locked-${idx}`}>
                    <img src="/assets/ui/ornaments/tooltip_pin_brass.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                    {label(l10n, "ui.common.locked", "Locked")}
                  </span>
                )}
                {idx === levels.length - 1 && (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    aria-label={label(l10n, "ui.common.close", "Close tooltip")}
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
                  {label(l10n, "ui.tooltip.no_extra_details", "No additional details recorded yet.")}
                </span>
              ) : (
                renderMarkupNodes(
                  nodes,
                  idx,
                  wikiLevel,
                  onPointerLevelChange,
                  onPressWord,
                  `lvl-${idx}`,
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
                    ? label(l10n, "ui.tooltip.opens_in_the_wiki", "Next link opens Wiki")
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
                  {label(l10n, "ui.tooltip.open_in_wiki", "Wiki")}
                </button>
              </div>
            )}
          </article>
        );
      })}
    </div>
  );
}
