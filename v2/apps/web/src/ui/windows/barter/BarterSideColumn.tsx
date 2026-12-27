/**
 * Reusable painted item offer tile grid for the 2-column Song-Ming Barter Table (`V12` `BRT-10`).
 *
 * Uses `.ttd-v1-inset` with full-width `10px` brass filigree header, custom `20x20`
 * dark-rosewood checkboxes with `seal_jade.png` check marks, `48x48` rarity-rimmed
 * dark-trough sockets, `16px` item names, `Est.`/`Ask:` lines, and `minHeight: 280`
 * so empty columns never collapse leaving a 50% empty void.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useState } from "react";
import type { BarterItemDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  SpiritStoneAmount,
  VirtualList,
  formatNum,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { estimateBarterItemRarity } from "./barter_helpers.js";

export interface BarterSideColumnProps {
  readonly title: string;
  readonly headerIcon?: string;
  readonly helperNote?: string;
  readonly pricePrefix?: "est" | "ask";
  readonly items: readonly BarterItemDto[];
  readonly selectedIds: readonly string[];
  readonly emptyText: string;
  readonly lang: UiLang;
  readonly sideTestId: string;
  readonly onToggle: (itemId: string) => void;
  readonly onFocusItem?: (item: BarterItemDto) => void;
}

export function BarterSideColumn({
  title,
  headerIcon = "/assets/icons/ui/badge_combat_jian.png",
  helperNote,
  pricePrefix = "est",
  items,
  selectedIds,
  emptyText,
  lang,
  sideTestId,
  onToggle,
  onFocusItem,
}: BarterSideColumnProps) {
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [brokenIcons, setBrokenIcons] = useState<ReadonlySet<string>>(() => new Set());

  const renderRow = (item: BarterItemDto) => {
    const checked = selectedIds.includes(item.item_id);
    const hovered = hoveredId === item.item_id;
    const estRarity = estimateBarterItemRarity(item);
    const iconKey = /^(?:i\d+|lot_)/i.test(item.item_id.trim()) ? item.name : item.item_id;
    const iconBroken = brokenIcons.has(item.item_id);
    const iconUrl = iconBroken
      ? "/assets/icons/ui/win_inventory.png"
      : resolveItemIcon(iconKey, item.category, null, estRarity);
    const rarityBorder = `var(--ttd-rarity-wood-${estRarity})`;
    const rarityInk = `var(--ttd-rarity-${estRarity})`;
    const rowTip = createTooltipTriggerProps<HTMLLabelElement>({
      entityKey: `item:${item.item_id}`,
      placement: "right",
      inlineFallback: buildInlineTooltip(
        `item:${item.item_id}`,
        item.name,
        `${humanizeSlug(item.category)} · ${formatNum(Math.round(item.value_lt), 0)} LT`,
      ),
    });

    return (
      <label
        key={item.item_id}
        {...rowTip}
        data-testid={`${sideTestId}-item-${item.item_id}`}
        onMouseEnter={(ev) => {
          setHoveredId(item.item_id);
          rowTip.onMouseEnter(ev);
        }}
        onMouseLeave={(ev) => {
          setHoveredId((prev) => (prev === item.item_id ? null : prev));
          rowTip.onMouseLeave(ev);
        }}
        onClick={() => onFocusItem?.(item)}
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          minHeight: 66,
          padding: "7px 8px",
          borderRadius: 2,
          border: checked || hovered ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
          backgroundColor: checked ? "var(--ttd-row-paper-sel)" : hovered ? "var(--ttd-parchment-card)" : "var(--ttd-row-paper)",
          cursor: "pointer",
          color: "var(--ttd-ink-dark)",
          fontSize: "var(--ttd-text-body)",
          transition: "background-color 110ms ease, border-color 110ms ease",
        }}
      >
        {/* Accessible hidden checkbox + custom 20x20 dark-rosewood v1 SelectCheckbox */}
        <input
          type="checkbox"
          checked={checked}
          onChange={() => onToggle(item.item_id)}
          className="ttd-sr-only"
        />
        <span
          aria-hidden="true"
          style={{
            width: 20,
            height: 20,
            flexShrink: 0,
            borderRadius: 2,
            border: `1.5px solid ${checked ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`,
            backgroundColor: "var(--ttd-lacquer-bg)",
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          {checked && (
            <img src="/assets/ui/ornaments/seal_jade.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          )}
        </span>

        {/* 48x48 rarity-rimmed dark wood socket */}
        <span
          style={{
            width: 48,
            height: 48,
            borderRadius: 2,
            flexShrink: 0,
            border: `2px solid ${rarityBorder}`,
            backgroundColor: "var(--ttd-meter-trough)",
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
            overflow: "hidden",
          }}
        >
          <img
            src={iconUrl}
            alt={item.name}
            width={42}
            height={42}
            decoding="sync"
            onError={() => {
              if (!iconBroken) {
                setBrokenIcons((prev) => {
                  const next = new Set(prev);
                  next.add(item.item_id);
                  return next;
                });
              }
            }}
            style={{ width: 42, height: 42, objectFit: "contain", display: "block" }}
          />
        </span>

        <span style={{ flex: 1, minWidth: 0 }}>
          <span
            style={{
              display: "block",
              fontWeight: 700,
              fontSize: "var(--ttd-text-body)",
              color: rarityInk,
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
            }}
          >
            {item.name}
          </span>
          <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
            {humanizeSlug(item.category)}
          </span>
        </span>

        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 4,
            color: "var(--ttd-ink-dark)",
            fontWeight: 700,
            fontSize: "var(--ttd-text-small)",
            fontVariantNumeric: "tabular-nums",
            whiteSpace: "nowrap",
          }}
        >
          <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
            {pricePrefix === "ask"
              ? uiText(lang, "Ask:", "Đòi:", "要价：")
              : uiText(lang, "Est:", "Định:", "估价：")}
          </span>
          <SpiritStoneAmount amount={Math.round(item.value_lt)} size={14} />
        </span>
      </label>
    );
  };

  return (
    <section
      className="ttd-v1-inset"
      style={{
        display: "flex",
        flexDirection: "column",
        padding: "8px 10px",
        gap: 6,
        minWidth: 0,
        minHeight: 280,
      }}
      data-testid={sideTestId}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div
          style={{
            display: "flex",
            justifyContent: "space-between",
            alignItems: "center",
            gap: 6,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            fontWeight: 700,
            letterSpacing: "0.04em",
            textTransform: "uppercase",
            color: "var(--ttd-ink-gilt)",
          }}
        >
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src={headerIcon} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            {title}
          </span>
          <span style={{ fontSize: "var(--ttd-text-small)", fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)", textTransform: "none" }}>
            ({selectedIds.length} / {items.length})
          </span>
        </div>
        <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
      </div>

      {helperNote !== undefined && (
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", lineHeight: 1.3 }}>
          {helperNote}
        </div>
      )}

      {items.length > 30 ? (
        <VirtualList
          items={items}
          estimateSize={72}
          height={280}
          getItemKey={(it) => it.item_id}
          renderItem={(it) => renderRow(it)}
          emptyState={emptyText}
        />
      ) : items.length === 0 ? (
        <div
          style={{
            flex: 1,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            textAlign: "center",
            padding: "20px 12px",
            borderRadius: 2,
            border: "1px dashed var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-small)",
            color: "var(--ttd-ink-muted)",
            lineHeight: 1.45,
          }}
        >
          {emptyText}
        </div>
      ) : (
        <div style={{ flex: 1, display: "flex", flexDirection: "column", gap: 5, maxHeight: 320, overflowY: "auto", paddingRight: 2 }}>
          {items.map((it) => renderRow(it))}
        </div>
      )}
    </section>
  );
}
