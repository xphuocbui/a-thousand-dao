/**
 * Song-Ming paperdoll equipment slot strip showing worn items with real painted icons,
 * rarity-colored borders, and click-to-inspect / quick unequip hooks.
 */

import type { CSSProperties } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import {
  isDocumentColorblind,
  rarityColorVar,
  resolveElementIcon,
  resolveItemIcon,
  SUBTLE_LABEL_STYLE,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  PANEL_SECTION_STYLE,
} from "../../components/panel_styles.js";
import { inferPaperdollSlotId, PAPERDOLL_SLOTS } from "./inventory_helpers.js";

export interface InventoryEquipmentStripProps {
  readonly items: readonly ItemCardDto[];
  readonly selectedItemId: string | null;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onSelectItem: (item: ItemCardDto) => void;
  readonly onUnequipSlot: (item: ItemCardDto) => void;
  readonly busyItemId: string | null;
}

const GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
  gap: 6,
};

/** 6-slot equipped artifact/robe/relic/talisman/manual visual strip. */
export function InventoryEquipmentStrip({
  items,
  selectedItemId,
  lang,
  locked = false,
  onSelectItem,
  onUnequipSlot,
  busyItemId,
}: InventoryEquipmentStripProps) {
  const useCb = isDocumentColorblind();
  const equippedItems = items.filter((it) => it.equipped);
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

  return (
    <section style={PANEL_SECTION_STYLE} data-testid="inventory-equipment-strip">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
        <span
          style={{
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 600,
            color: "var(--ttd-ink-gilt)",
          }}
        >
          {uiText(lang, "Equipped Loadout", "Trang Bị Đang Mang")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>
          {bySlot.size} / {PAPERDOLL_SLOTS.length}
          {overflowItems.length > 0 ? ` (+${overflowItems.length})` : ""}
        </span>
      </div>

      <div style={GRID_STYLE}>
        {PAPERDOLL_SLOTS.map((slot) => {
          const item = bySlot.get(slot.id) ?? null;
          const borderVar = item !== null ? rarityColorVar(item.rarity) : "var(--ttd-parchment-border)";
          const selected = item !== null && item.id === selectedItemId;
          const iconSrc =
            item !== null
              ? resolveItemIcon(item.template_id ?? item.id, item.kind, item.element, item.rarity)
              : slot.placeholderIcon;

          return (
            <div
              key={slot.id}
              data-testid={`equip-slot-${slot.id}`}
              style={{
                display: "flex",
                flexDirection: "column",
                gap: 3,
                padding: "5px 6px",
                borderRadius: 3,
                border: `${selected ? "2px" : "1px"} solid ${selected ? "var(--ttd-crimson-lacquer)" : borderVar}`,
                backgroundColor: item !== null ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-recess)",
                minWidth: 0,
              }}
            >
              <button
                type="button"
                onClick={() => {
                  if (item !== null) onSelectItem(item);
                }}
                disabled={item === null}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: 0,
                  border: "none",
                  background: "transparent",
                  cursor: item !== null ? "pointer" : "default",
                  textAlign: "left",
                  minWidth: 0,
                  color: "var(--ttd-ink-dark)",
                  fontFamily: "var(--ttd-font-body)",
                }}
              >
                <span
                  style={{
                    position: "relative",
                    width: 30,
                    height: 30,
                    flexShrink: 0,
                    borderRadius: 3,
                    border: `1px solid ${borderVar}`,
                    backgroundColor: "var(--ttd-lacquer-deep)",
                    display: "inline-flex",
                    alignItems: "center",
                    justifyContent: "center",
                    overflow: "hidden",
                    opacity: item !== null ? 1 : 0.42,
                  }}
                >
                  <img
                    src={iconSrc}
                    alt={item !== null ? item.name : uiText(lang, slot.en, slot.vi)}
                    width={26}
                    height={26}
                    style={{ width: 26, height: 26, objectFit: "contain" }}
                  />
                  {item !== null && item.element !== null && (
                    <img
                      src={resolveElementIcon(item.element, useCb)}
                      alt=""
                      aria-hidden="true"
                      width={11}
                      height={11}
                      style={{ position: "absolute", right: 1, bottom: 1, objectFit: "contain" }}
                    />
                  )}
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, slot.en, slot.vi)}
                  </div>
                  <div
                    style={{
                      fontSize: "var(--ttd-text-caption)",
                      fontWeight: item !== null ? 600 : 400,
                      color: item !== null ? borderVar : "var(--ttd-ink-muted)",
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                      whiteSpace: "nowrap",
                    }}
                    title={item !== null ? item.name : undefined}
                  >
                    {item !== null ? item.name : uiText(lang, "Empty", "Trống")}
                  </div>
                </div>
              </button>

              {item !== null && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={locked || busyItemId === item.id}
                  style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 6px" }}
                  onClick={() => onUnequipSlot(item)}
                >
                  {uiText(lang, "Unequip", "Tháo")}
                </button>
              )}
            </div>
          );
        })}
      </div>

      {overflowItems.length > 0 && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 4, marginTop: 4 }} data-testid="equip-overflow-list">
          {overflowItems.map((extra) => (
            <span
              key={extra.id}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "2px 6px",
                borderRadius: 3,
                border: `1px solid ${rarityColorVar(extra.rarity)}`,
                backgroundColor: "var(--ttd-parchment-light)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              <button
                type="button"
                onClick={() => onSelectItem(extra)}
                style={{ border: "none", background: "transparent", padding: 0, cursor: "pointer", color: "inherit", font: "inherit" }}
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
                {uiText(lang, "Unequip", "Tháo")}
              </button>
            </span>
          ))}
        </div>
      )}
    </section>
  );
}
