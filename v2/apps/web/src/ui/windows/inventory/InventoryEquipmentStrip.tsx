/**
 * v1-faithful compact 2-column `EQUIPPED` socket strip for the Inventory right column.
 *
 * Preserves all 6 `PAPERDOLL_SLOTS` IDs and `data-testid="equip-slot-*"` hooks while
 * rendering `38x38` recessed sockets (dark wood + rarity rim when filled, etched
 * parchment placeholder when empty). Deletes the duplicate shadowed `equippedBtnLabel`
 * helper (`INV-12`).
 */

import { useEffect, type CSSProperties } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import {
  SUBTLE_LABEL_STYLE,
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
  uiText,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  PAPERDOLL_SLOTS,
  buildItemTooltip,
  inferPaperdollSlotId,
  resolveInventoryIconKey,
  woodRarityBorderVar,
} from "./inventory_helpers.js";
import { resolveInventoryEquippedAction } from "./inventory_logic.js";

export interface InventoryEquipmentStripProps {
  readonly items: readonly ItemCardDto[];
  readonly selectedItemId: string | null;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onSelectItem: (item: ItemCardDto) => void;
  readonly onFilterCategory?: (categoryId: string) => void;
  readonly onUnequipSlot: (item: ItemCardDto) => void;
  readonly busyItemId: string | null;
}

const SLOT_FILTER_CATEGORY: Readonly<Record<string, string>> = {
  weapon: "artifact",
  robe: "artifact",
  accessory: "artifact",
  relic: "treasure",
  talisman: "talisman",
  manual: "manual",
};

const GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
  gap: 6,
};

/** Compact 2-column 6-slot equipped socket grid seated beneath `Selected`. */
export function InventoryEquipmentStrip({
  items,
  selectedItemId,
  lang,
  locked = false,
  onSelectItem,
  onFilterCategory,
  onUnequipSlot,
  busyItemId,
}: InventoryEquipmentStripProps) {
  const useCb = isDocumentColorblind();
  const equippedItems = items.filter((it) => it.equipped);
  useEffect(() => {
    void warmImageUrls([
      ...PAPERDOLL_SLOTS.map((s) => s.placeholderIcon),
      ...equippedItems.map((it) => resolveItemIcon(resolveInventoryIconKey(it), it.kind, it.element, it.rarity)),
    ]);
  }, [equippedItems.length]);
  const bySlot = new Map<string, ItemCardDto>();
  const overflowItems: ItemCardDto[] = [];
  for (const eq of equippedItems) {
    const slotId = inferPaperdollSlotId(eq);
    if (!bySlot.has(slotId)) {
      bySlot.set(slotId, eq);
    } else {
      overflowItems.push(eq);
    }
  }

  const equippedBtnLabel = (it: ItemCardDto): string => {
    const mode = resolveInventoryEquippedAction(it);
    if (mode === "manage_manual") return uiText(lang, "Manage", "Quản lý", "管理");
    if (mode === "unslot_talisman") return uiText(lang, "Unslot", "Tháo phù", "卸下");
    return uiText(lang, "Unequip", "Tháo", "卸下");
  };

  return (
    <section
      className="ttd-v1-inset"
      data-testid="inventory-equipment-strip"
      style={{ display: "flex", flexDirection: "column", gap: 6, padding: "8px 10px" }}
    >
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 6,
            fontSize: "var(--ttd-text-compact)",
            fontWeight: 700,
            textTransform: "uppercase",
            letterSpacing: "0.04em",
            color: "var(--ttd-ink-dark)",
          }}
        >
          <img
            src="/assets/icons/ui/win_character.png"
            alt=""
            aria-hidden="true"
            width={18}
            height={18}
            style={{ objectFit: "contain" }}
          />
          {uiText(lang, "Equipped", "Đang mang", "已装备")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>
          {bySlot.size} / {PAPERDOLL_SLOTS.length}
          {overflowItems.length > 0 ? ` (+${overflowItems.length})` : ""}
        </span>
      </div>

      <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

      <div style={GRID_STYLE}>
        {PAPERDOLL_SLOTS.map((slot) => {
          const item = bySlot.get(slot.id) ?? null;
          const borderVar = item !== null ? woodRarityBorderVar(item.rarity) : "var(--ttd-brass-dim)";
          const selected = item !== null && item.id === selectedItemId;
          const iconSrc =
            item !== null
              ? resolveItemIcon(resolveInventoryIconKey(item), item.kind, item.element, item.rarity)
              : slot.placeholderIcon;
          const filterCat = SLOT_FILTER_CATEGORY[slot.id] ?? "all";
          const canClickEmpty = item === null && onFilterCategory !== undefined;
          const slotTipProps = createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: item !== null ? `item:${item.template_id ?? item.id}` : `ui:inv:slot:${slot.id}`,
            inlineFallback:
              item !== null
                ? buildItemTooltip(item, lang)
                : buildInlineTooltip(
                    `ui:inv:slot:${slot.id}`,
                    uiText(lang, slot.en, slot.vi, slot.zh),
                    canClickEmpty
                      ? uiText(lang, "Empty — click to filter satchel.", "Trống — nhấn để lọc hành trang.", "空槽 — 点击筛选行囊。")
                      : uiText(lang, "Empty equipment slot.", "Ô trang bị đang trống.", "空置装备槽。"),
                  ),
            placement: "top-left",
          });

          return (
            <span key={slot.id} style={{ display: "flex", minWidth: 0 }} {...slotTipProps}>
              <button
                type="button"
                data-testid={`equip-slot-${slot.id}`}
                disabled={item === null && !canClickEmpty}
                onClick={() => {
                  if (item !== null) onSelectItem(item);
                  else if (canClickEmpty) onFilterCategory(filterCat);
                }}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  width: "100%",
                  flex: 1,
                  padding: 4,
                  borderRadius: 2,
                  border: `${selected ? "2px" : "1px"} solid ${selected ? "var(--ttd-gold-underline)" : borderVar}`,
                  backgroundColor: item !== null ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
                  cursor: item !== null || canClickEmpty ? "pointer" : "default",
                  textAlign: "left",
                  minWidth: 0,
                  color: "var(--ttd-ink-dark)",
                  fontFamily: "var(--ttd-font-body)",
                }}
              >
                <span
                  style={{
                    position: "relative",
                    width: 38,
                    height: 38,
                    flexShrink: 0,
                    borderRadius: 2,
                    border: `${item !== null ? 2 : 1}px solid ${borderVar}`,
                    backgroundColor: item !== null ? "var(--ttd-lacquer-bg)" : "var(--ttd-parchment-recess)",
                    display: "inline-flex",
                    alignItems: "center",
                    justifyContent: "center",
                    overflow: "hidden",
                  }}
                >
                  <img
                    src={iconSrc}
                    alt={item !== null ? item.name : uiText(lang, slot.en, slot.vi, slot.zh)}
                    width={item !== null ? 30 : 22}
                    height={item !== null ? 30 : 22}
                    decoding="sync"
                    style={{
                      width: item !== null ? 30 : 22,
                      height: item !== null ? 30 : 22,
                      objectFit: "contain",
                      opacity: item !== null ? 1 : 0.55,
                    }}
                  />
                  {item !== null && item.element !== null && (
                    <img
                      src={resolveElementIcon(item.element, useCb)}
                      alt=""
                      aria-hidden="true"
                      width={14}
                      height={14}
                      decoding="sync"
                      style={{ position: "absolute", right: 1, bottom: 1, objectFit: "contain" }}
                    />
                  )}
                </span>

                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, slot.en, slot.vi, slot.zh)}
                  </div>
                  <div
                    style={{
                      fontSize: "var(--ttd-text-xs)",
                      fontWeight: item !== null ? 600 : 400,
                      color: item !== null ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                      whiteSpace: "nowrap",
                    }}
                  >
                    {item !== null ? item.name : uiText(lang, "Empty", "Trống", "空")}
                  </div>
                </div>
              </button>
            </span>
          );
        })}
      </div>

      {overflowItems.length > 0 && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 4, marginTop: 2 }} data-testid="equip-overflow-list">
          {overflowItems.map((extra) => (
            <span
              key={extra.id}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "2px 6px",
                borderRadius: 2,
                border: `1px solid ${woodRarityBorderVar(extra.rarity)}`,
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <button
                type="button"
                onClick={() => onSelectItem(extra)}
                style={{
                  border: "none",
                  background: "transparent",
                  padding: 0,
                  cursor: "pointer",
                  color: "inherit",
                  font: "inherit",
                }}
              >
                {extra.name}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={locked || busyItemId === extra.id}
                style={{ fontSize: "var(--ttd-text-xs)", padding: "1px 4px" }}
                onClick={() => onUnequipSlot(extra)}
              >
                {equippedBtnLabel(extra)}
              </button>
            </span>
          ))}
        </div>
      )}
    </section>
  );
}
