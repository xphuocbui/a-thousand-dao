/**
 * Virtualized scroll list powered by `@tanstack/react-virtual`.
 *
 * Smoothly renders long sect rosters, combat rankings ladders, and large
 * inventories (`> 100` rows) while preserving Rosewood layout styling.
 */

import { useRef, type CSSProperties, type ReactNode } from "react";
import { useVirtualizer } from "@tanstack/react-virtual";

export interface VirtualListProps<T> {
  readonly items: readonly T[];
  readonly estimateSize?: number;
  readonly height?: number;
  readonly overscan?: number;
  readonly getItemKey?: (item: T, index: number) => string | number;
  readonly renderItem: (item: T, index: number) => ReactNode;
  readonly emptyState?: ReactNode;
  readonly ariaLabel?: string;
  readonly testId?: string;
  readonly style?: CSSProperties;
}

/** Renders a windowed virtualized vertical list using `@tanstack/react-virtual`. */
export function VirtualList<T>({
  items,
  estimateSize = 36,
  height = 300,
  overscan = 8,
  getItemKey,
  renderItem,
  emptyState = null,
  ariaLabel,
  testId = "virtual-list",
  style,
}: VirtualListProps<T>) {
  const scrollRef = useRef<HTMLDivElement | null>(null);

  const virtualizer = useVirtualizer({
    count: items.length,
    getScrollElement: () => scrollRef.current,
    estimateSize: () => estimateSize,
    overscan,
    ...(getItemKey !== undefined
      ? {
          getItemKey: (index: number) => {
            const item = items[index];
            return item !== undefined ? getItemKey(item, index) : index;
          },
        }
      : {}),
  });

  if (items.length === 0) {
    return (
      <div
        data-testid={testId}
        style={{
          padding: "10px 8px",
          border: "1px solid var(--ttd-tile-edge)",
          borderRadius: 3,
          backgroundColor: "var(--ttd-recess)",
          color: "var(--ttd-bone-muted)",
          fontSize: "var(--ttd-text-compact)",
          textAlign: "center",
          ...style,
        }}
      >
        {emptyState}
      </div>
    );
  }

  const virtualItems = virtualizer.getVirtualItems();

  return (
    <div
      ref={scrollRef}
      role="list"
      aria-label={ariaLabel}
      data-testid={testId}
      data-total-rows={items.length}
      style={{
        height,
        overflowY: "auto",
        border: "1px solid var(--ttd-tile-edge)",
        borderRadius: 3,
        backgroundColor: "var(--ttd-recess)",
        position: "relative",
        ...style,
      }}
    >
      <div
        style={{
          height: virtualizer.getTotalSize(),
          width: "100%",
          position: "relative",
        }}
      >
        {virtualItems.map((vRow) => {
          const item = items[vRow.index];
          if (item === undefined) {
            return null;
          }
          return (
            <div
              key={vRow.key}
              role="listitem"
              data-index={vRow.index}
              ref={virtualizer.measureElement}
              style={{
                position: "absolute",
                top: 0,
                left: 0,
                width: "100%",
                transform: `translateY(${vRow.start}px)`,
              }}
            >
              {renderItem(item, vRow.index)}
            </div>
          );
        })}
      </div>
    </div>
  );
}
