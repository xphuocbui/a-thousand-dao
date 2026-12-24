/**
 * Reusable painted item offer tile grid for the 2-column Song-Ming Barter Table.
 *
 * Uses `resolveItemIcon` for every item so players visually appraise goods
 * on both sides of the table.
 */

import type { BarterItemDto } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  VirtualList,
  formatLt,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";

export interface BarterSideColumnProps {
  readonly title: string;
  readonly items: readonly BarterItemDto[];
  readonly selectedIds: readonly string[];
  readonly emptyText: string;
  readonly lang: UiLang;
  readonly sideTestId: string;
  readonly onToggle: (itemId: string) => void;
}

export function BarterSideColumn({
  title,
  items,
  selectedIds,
  emptyText,
  lang,
  sideTestId,
  onToggle,
}: BarterSideColumnProps) {
  const renderRow = (item: BarterItemDto) => {
    const checked = selectedIds.includes(item.item_id);
    const iconUrl = resolveItemIcon(item.item_id, item.category, null, item.value_lt >= 300 ? 3 : 1);
    return (
      <label
        key={item.item_id}
        data-testid={`${sideTestId}-item-${item.item_id}`}
        style={{
          display: "flex",
          alignItems: "center",
          gap: 7,
          padding: "5px 6px",
          borderBottom: "1px solid var(--ttd-parchment-border)",
          backgroundColor: checked ? "var(--ttd-parchment-light)" : "transparent",
          cursor: "pointer",
          color: "var(--ttd-ink-dark)",
          fontSize: "var(--ttd-text-compact)",
        }}
      >
        <input type="checkbox" checked={checked} onChange={() => onToggle(item.item_id)} />
        <span
          style={{
            width: 30,
            height: 30,
            borderRadius: 3,
            flexShrink: 0,
            border: `1px solid ${checked ? "var(--ttd-crimson-lacquer)" : "var(--ttd-brass-line)"}`,
            backgroundColor: "var(--ttd-lacquer-deep)",
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
            overflow: "hidden",
          }}
        >
          <img
            src={iconUrl}
            alt={item.name}
            width={26}
            height={26}
            style={{ width: 26, height: 26, objectFit: "contain" }}
          />
        </span>
        <span style={{ flex: 1, minWidth: 0 }}>
          <span
            style={{
              display: "block",
              fontWeight: checked ? 700 : 500,
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
            }}
            title={item.name}
          >
            {item.name}
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {humanizeSlug(item.category)}
          </span>
        </span>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 2,
            color: "var(--ttd-ink-gilt)",
            fontWeight: 700,
            fontSize: "var(--ttd-text-xs)",
            fontVariantNumeric: "tabular-nums",
            whiteSpace: "nowrap",
          }}
        >
          <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain" }} />
          {formatLt(item.value_lt)}
        </span>
      </label>
    );
  };

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        border: "1px solid var(--ttd-parchment-border)",
        borderRadius: 4,
        backgroundColor: "var(--ttd-parchment-card)",
        overflow: "hidden",
        minWidth: 0,
      }}
      data-testid={sideTestId}
    >
      <div
        style={{
          display: "flex",
          justifyContent: "space-between",
          alignItems: "center",
          padding: "5px 8px",
          backgroundColor: "var(--ttd-parchment-recess)",
          borderBottom: "1px solid var(--ttd-parchment-border)",
          fontFamily: "var(--ttd-font-heading)",
          fontSize: "var(--ttd-text-small)",
          fontWeight: 600,
          color: "var(--ttd-ink-gilt)",
        }}
      >
        <span>{title}</span>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {selectedIds.length} / {items.length}
        </span>
      </div>

      {items.length > 30 ? (
        <VirtualList
          items={items}
          estimateSize={42}
          height={240}
          getItemKey={(it) => it.item_id}
          renderItem={(it) => renderRow(it)}
          emptyState={uiText(lang, emptyText, emptyText)}
        />
      ) : items.length === 0 ? (
        <div style={{ ...NOTICE_STYLE, border: "none", borderRadius: 0 }}>{emptyText}</div>
      ) : (
        <div style={{ maxHeight: 260, overflowY: "auto" }}>{items.map((it) => renderRow(it))}</div>
      )}
    </div>
  );
}
