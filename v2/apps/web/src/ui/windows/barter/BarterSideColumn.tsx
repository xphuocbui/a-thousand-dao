/**
 * Reusable painted item offer tile grid for the 2-column Song-Ming Barter Table (`V12` `BRT-10`).
 *
 * Renders inline `▲ +Δ% Power · Set X/Y` & `Stage-1 Fit · wtp_mult×` pills on Tier-2 cards
 * and rich hover tooltips with stats, equipped comparison, and fit/WTP details (`barter_window.gd:1530-1636`).
 *
 * Strictly zero raw `#hex` literals.
 */

import { useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  PILL_BADGE_STYLE,
  SpiritStoneAmount,
  VirtualList,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { createItemCardTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { computeEquippedComparison } from "../market/market_parity_helpers.js";
import { buildBarterItemCard, type ExtendedBarterItemDto } from "./barter_appraisal.js";
import { estimateBarterItemRarity } from "./barter_helpers.js";

export interface BarterSideColumnProps {
  readonly title: string;
  readonly headerIcon?: string;
  readonly helperNote?: string;
  readonly pricePrefix?: "est" | "ask";
  readonly items: readonly ExtendedBarterItemDto[];
  readonly selectedIds: readonly string[];
  readonly equippedItems?: readonly ItemCardDto[];
  readonly emptyText: string;
  readonly lang: UiLang;
  readonly sideTestId: string;
  readonly onToggle: (itemId: string) => void;
  readonly onFocusItem?: (item: ExtendedBarterItemDto) => void;
}

function formatFitLabel(fit: string, lang: UiLang): string {
  const norm = fit.trim().toLowerCase();
  if (norm === "usable_fit") return uiText(lang, "Usable Fit", "Hợp dùng", "适用");
  if (norm === "collector") return uiText(lang, "Collector", "Sưu tầm", "收藏");
  if (norm === "fodder") return uiText(lang, "Fodder", "Phụ liệu", "材料");
  return humanizeSlug(fit);
}

export function BarterSideColumn({
  title,
  headerIcon = "/assets/icons/ui/badge_combat_jian.png",
  helperNote,
  pricePrefix = "est",
  items,
  selectedIds,
  equippedItems = [],
  emptyText,
  lang,
  sideTestId,
  onToggle,
  onFocusItem,
}: BarterSideColumnProps) {
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [brokenIcons, setBrokenIcons] = useState<ReadonlySet<string>>(() => new Set());

  const renderRow = (item: ExtendedBarterItemDto) => {
    const checked = selectedIds.includes(item.item_id);
    const hovered = hoveredId === item.item_id;
    const estRarity = item.rarity ?? estimateBarterItemRarity(item);
    const iconKey = /^(?:i\d+|lot_)/i.test(item.item_id.trim()) ? item.name : item.item_id;
    const iconBroken = brokenIcons.has(item.item_id);
    const iconUrl = iconBroken
      ? "/assets/icons/ui/win_inventory.png"
      : resolveItemIcon(iconKey, item.category, item.element ?? null, estRarity);
    const rarityBorder = `var(--ttd-rarity-wood-${Math.max(0, Math.min(5, estRarity))})`;
    const rarityInk = `var(--ttd-rarity-${Math.max(0, Math.min(5, estRarity))})`;

    const cardDto = buildBarterItemCard(item);
    const cmp = computeEquippedComparison(cardDto, equippedItems);
    const dpPct =
      typeof item.delta_power_pct === "number" && Number.isFinite(item.delta_power_pct)
        ? item.delta_power_pct
        : (cmp?.deltaPowerPct ?? null);
    const setProg = item.set_progress?.trim() ?? "";
    const matchedArts = item.matched_arts_count ?? 0;

    const pwrParts: string[] = [];
    if (dpPct !== null && Math.abs(dpPct) >= 0.05) {
      pwrParts.push(`${dpPct > 0 ? "▲ +" : "▼ "}${dpPct.toFixed(1)}% ${uiText(lang, "Power", "Chiến lực", "战力")}`);
    }
    if (setProg.length > 0) pwrParts.push(`${uiText(lang, "Set", "Bộ", "套装")} ${setProg}`);
    if (pwrParts.length === 0 && matchedArts > 0) pwrParts.push(`${matchedArts} ${uiText(lang, "Arts", "Công pháp", "神通")}`);
    const pwrText = pwrParts.join(" · ");

    const fitCode = item.stage1_fit?.trim() ?? "";
    const wtp = pricePrefix === "est" ? item.wtp_mult : (item.ask_mult ?? item.wtp_mult);
    const fitParts: string[] = [];
    if (fitCode.length > 0) fitParts.push(formatFitLabel(fitCode, lang));
    if (typeof wtp === "number" && Number.isFinite(wtp)) fitParts.push(`${wtp.toFixed(2)}×`);
    const fitText = fitParts.join(" · ");

    const extraNotes = [
      ...(pwrText.length > 0 ? [pwrText] : []),
      ...(fitText.length > 0 ? [`${uiText(lang, "Fit", "Độ hợp", "适配")}: ${fitText}`] : []),
      ...(cmp !== null ? [`${uiText(lang, "vs Equipped", "So đang dùng", "对比已装备")} ${cmp.equippedName}: ${cmp.valueDeltaLt >= 0 ? "+" : ""}${cmp.valueDeltaLt} LT`] : []),
    ];
    const rowTip = createItemCardTooltipTriggerProps<HTMLLabelElement>({
      item: {
        ...cardDto,
        stat_labels: [...cardDto.stat_labels, ...extraNotes],
      },
      lang,
      placement: "right",
      ...(equippedItems.length > 0 ? { wornItems: equippedItems } : {}),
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
          minHeight: 68,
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
        <input type="checkbox" checked={checked} onChange={() => onToggle(item.item_id)} className="ttd-sr-only" />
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
          {checked && <img src="/assets/ui/ornaments/seal_jade.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />}
        </span>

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
              if (!iconBroken) setBrokenIcons((prev) => new Set(prev).add(item.item_id));
            }}
            style={{ width: 42, height: 42, objectFit: "contain", display: "block" }}
          />
        </span>

        <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
          <span style={{ display: "block", fontWeight: 700, fontSize: "var(--ttd-text-body)", color: rarityInk, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
            {item.name}
          </span>
          <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
            {humanizeSlug(item.category)}
          </span>
          {(pwrText.length > 0 || fitText.length > 0) && (
            <span style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
              {pwrText.length > 0 && (
                <span
                  data-testid={`barter-power-pill-${item.item_id}`}
                  style={{
                    ...PILL_BADGE_STYLE,
                    backgroundColor: (dpPct ?? 0) >= 0 ? "var(--ttd-delta-good-bg)" : "var(--ttd-delta-bad-bg)",
                    borderColor: (dpPct ?? 0) >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                    color: (dpPct ?? 0) >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                  }}
                >
                  {pwrText}
                </span>
              )}
              {fitText.length > 0 && (
                <span
                  data-testid={`barter-fit-pill-${item.item_id}`}
                  style={{
                    ...PILL_BADGE_STYLE,
                    backgroundColor: fitCode === "usable_fit" ? "var(--ttd-delta-good-bg)" : "var(--ttd-parchment-well)",
                    borderColor: fitCode === "usable_fit" ? "var(--ttd-delta-pos)" : "var(--ttd-brass-dim)",
                    color: fitCode === "usable_fit" ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)",
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                  }}
                >
                  {fitText}
                </span>
              )}
            </span>
          )}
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
      style={{ display: "flex", flexDirection: "column", padding: "8px 10px", gap: 6, minWidth: 0, minHeight: 280 }}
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
          estimateSize={74}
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
