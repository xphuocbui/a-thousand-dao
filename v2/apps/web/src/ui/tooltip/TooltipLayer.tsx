/**
 * Top-layer nested lockable tooltip overlay (`ADR-0005`).
 *
 * Uses `popover="manual"` (with safe feature-detection for older engines),
 * renders `TooltipView.body_markup` strictly through Lane 2D `parseMarkup`
 * (zero `dangerouslySetInnerHTML`), attaches `<BreakdownTable>` when present,
 * and supports pointer hover/click/middle-click locking plus keyboard `Esc` unwind.
 */

import { useEffect, useRef, type CSSProperties, type MouseEvent, type ReactNode } from "react";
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
const EDGE_MARGIN = 14;

const CARD_STYLE: CSSProperties = {
  position: "fixed",
  width: CARD_WIDTH,
  maxWidth: "calc(100vw - 28px)",
  padding: "10px 12px",
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  boxShadow: "0 10px 28px var(--ttd-shadow)",
  color: "var(--ttd-bone)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  lineHeight: 1.45,
  pointerEvents: "auto",
  zIndex: 90,
};

const TITLE_STYLE: CSSProperties = {
  margin: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-large)",
  fontWeight: 600,
  color: "var(--ttd-brass)",
  lineHeight: 1.15,
};

const SUBTITLE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-bone-muted)",
  marginTop: 2,
};

const BADGE_STYLE: CSSProperties = {
  padding: "1px 5px",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-dim)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-amber-wood)",
  whiteSpace: "nowrap",
};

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
  let left = anchor.x + 16 + index * 28;
  let top = anchor.y + 12 + index * 26;
  if (left + CARD_WIDTH + EDGE_MARGIN > vw) {
    left = Math.max(EDGE_MARGIN, vw - CARD_WIDTH - EDGE_MARGIN - index * 12);
  }
  if (top + 220 + EDGE_MARGIN > vh) {
    top = Math.max(EDGE_MARGIN, vh - 220 - EDGE_MARGIN - index * 10);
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
  const levels: readonly TooltipLevel<TooltipView>[] = chain.levels;
  const isOpen = levels.length > 0;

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

        return (
          <article
            key={`${level.key}-${idx}`}
            id={`ttd-tooltip-card-${idx}`}
            role="tooltip"
            data-testid={`tooltip-card-${idx}`}
            data-tooltip-key={view.key}
            data-locked={level.locked ? "true" : "false"}
            style={{
              ...CARD_STYLE,
              left: pos.left,
              top: pos.top,
              zIndex: 90 + idx,
              borderColor: level.locked ? "var(--ttd-amber-wood)" : "var(--ttd-brass)",
            }}
            onMouseEnter={() => onPointerLevelChange(idx, "")}
            onMouseLeave={() => onPointerLevelChange(-1, "")}
            onMouseDown={handleMouseDown}
          >
            <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 8 }}>
              <div style={{ minWidth: 0 }}>
                <h3 style={TITLE_STYLE}>{view.title}</h3>
                {view.subtitle !== null && <div style={SUBTITLE_STYLE}>{view.subtitle}</div>}
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 4, flex: "none" }}>
                <span style={BADGE_STYLE}>
                  {idx + 1}/{chain.depthMax}
                </span>
                {level.locked && (
                  <span style={{ ...BADGE_STYLE, borderColor: "var(--ttd-amber-wood)" }} data-testid={`tooltip-locked-${idx}`}>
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

            <div style={{ marginTop: 6, color: "var(--ttd-bone)" }}>
              {renderMarkupNodes(
                nodes,
                idx,
                wikiLevel,
                onPointerLevelChange,
                onPressWord,
                `lvl-${idx}`,
              )}
            </div>

            {view.breakdown !== null && (
              <BreakdownTable breakdown={view.breakdown} {...(l10n !== undefined ? { l10n } : {})} />
            )}

            {view.wiki_slug !== null && (
              <div style={{ marginTop: 8, display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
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
