/**
 * Virtualized Codex reader that can be sent to any row, mounted or not (`T-087` scroll-to-match).
 * Fills its flex parent; rows are measured, so a jump lands on the row even across unmeasured ones.
 */

import { useEffect, useRef, type ReactNode } from "react";
import { useVirtualizer } from "@tanstack/react-virtual";
import { getCachedPersistedSettings } from "../../settings/settings_helpers.js";

/** Assumed size until the element is measured; also what a server render lays out. */
const INITIAL_RECT = { width: 640, height: 1200 } as const;

export interface CodexScrollTarget {
  readonly rowKey: string;
  /** Changes with every request, so visiting the same row twice scrolls twice. */
  readonly token: string;
}

export interface CodexVirtualListProps<T> {
  readonly items: readonly T[];
  readonly getItemKey: (item: T) => string;
  readonly estimateSize: number;
  readonly renderItem: (item: T) => ReactNode;
  readonly scrollTarget: CodexScrollTarget | null;
  readonly ariaLabel: string;
  readonly testId: string;
  readonly emptyState?: ReactNode;
}

function prefersReducedMotion(): boolean {
  const chosen = getCachedPersistedSettings().reduced_motion;
  if (typeof chosen === "boolean") return chosen;
  return typeof window !== "undefined" && typeof window.matchMedia === "function"
    && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

export function CodexVirtualList<T>({
  items, getItemKey, estimateSize, renderItem, scrollTarget, ariaLabel, testId, emptyState = null,
}: CodexVirtualListProps<T>) {
  const scrollRef = useRef<HTMLDivElement | null>(null);
  const virtualizer = useVirtualizer({
    count: items.length,
    getScrollElement: () => scrollRef.current,
    estimateSize: () => estimateSize,
    overscan: 6,
    paddingStart: 6,
    paddingEnd: 6,
    initialRect: INITIAL_RECT,
    getItemKey: (index: number) => {
      const item = items[index];
      return item === undefined ? index : getItemKey(item);
    },
  });

  const latest = useRef({ items, getItemKey, virtualizer });
  latest.current = { items, getItemKey, virtualizer };
  const token = scrollTarget?.token ?? null;
  const rowKey = scrollTarget?.rowKey ?? null;
  // `items` is left out on purpose: a data refresh must not pull the reader back to the match.
  useEffect(() => {
    if (token === null || rowKey === null) return;
    const now = latest.current;
    const index = now.items.findIndex((item) => now.getItemKey(item) === rowKey);
    if (index >= 0) now.virtualizer.scrollToIndex(index, { align: "center", behavior: prefersReducedMotion() ? "auto" : "smooth" });
  }, [rowKey, token]);

  return (
    <div
      ref={scrollRef}
      role="list"
      aria-label={ariaLabel}
      data-testid={testId}
      data-total-rows={items.length}
      style={{ flex: 1, minHeight: 0, overflowY: "auto", overflowX: "hidden", position: "relative" }}
    >
      {items.length === 0 ? emptyState : (
        <div style={{ height: virtualizer.getTotalSize(), width: "100%", position: "relative" }}>
          {virtualizer.getVirtualItems().map((row) => {
            const item = items[row.index];
            if (item === undefined) return null;
            return (
              <div
                key={row.key}
                role="listitem"
                data-index={row.index}
                ref={virtualizer.measureElement}
                style={{ position: "absolute", top: 0, left: 0, width: "100%", boxSizing: "border-box", padding: "0 8px 6px", transform: `translateY(${row.start}px)` }}
              >
                {renderItem(item)}
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
