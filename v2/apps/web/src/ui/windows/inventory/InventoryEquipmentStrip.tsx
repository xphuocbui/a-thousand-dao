/**
 * v1-faithful dynamic 2-column `EQUIPPED` socket strip (`inventory_window.gd:855-950`).
 *
 * Renders dynamic slot groups (`weapon`, `armour`, `ring`×2, `necklace`, `extra`×N)
 * with recessed `38x38` sockets, etched placeholders when empty, full BG3 `ItemCardView`
 * hover tooltips on filled sockets, and the cinnabar `UnslottedBadge` warning + tooltip
 * whenever equipped pieces exceed the controlled extra slot limit.
 */

import { useEffect, useMemo, type CSSProperties } from "react";
import type { EquipSlotDto, ItemCardDto, SetBonusDto } from "@ttd/bridge-types";
import {
  InlineSymbol,
  SUBTLE_LABEL_STYLE,
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
  uiText,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import type { ItemNatalInfo } from "../../components/item_card_model.js";
import {
  buildInlineTooltip,
  createItemCardTooltipTriggerProps,
  createTooltipTriggerProps,
} from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { resolveInventoryIconKey, woodRarityBorderVar } from "./inventory_helpers.js";
import { resolveInventoryEquippedAction } from "./inventory_logic.js";
import {
  DYNAMIC_SLOT_SPECS,
  deriveInventorySlotSummary,
  type InventorySlotSummary,
} from "./inventory_slots.js";

export interface InventoryEquipmentStripProps {
  readonly items: readonly ItemCardDto[];
  readonly charGear?: readonly EquipSlotDto[];
  readonly slotSummary?: InventorySlotSummary;
  readonly setBonuses?: readonly SetBonusDto[];
  readonly natalInfo?: ItemNatalInfo | null;
  readonly selectedItemId: string | null;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onSelectItem: (item: ItemCardDto) => void;
  readonly onFilterCategory?: (categoryId: string) => void;
  readonly onUnequipSlot: (item: ItemCardDto) => void;
  readonly busyItemId: string | null;
}

const GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
  gap: 8,
};

/** Dynamic 2-column equipped socket grid (`weapon`, `armour`, `ring`×2, `necklace`, `extra`×N). */
export function InventoryEquipmentStrip({
  items,
  charGear,
  slotSummary,
  setBonuses,
  natalInfo = null,
  selectedItemId,
  lang,
  locked = false,
  onSelectItem,
  onFilterCategory,
  onUnequipSlot,
  busyItemId,
}: InventoryEquipmentStripProps) {
  const useCb = isDocumentColorblind();
  const summary = useMemo(
    () => slotSummary ?? deriveInventorySlotSummary(items, charGear),
    [charGear, items, slotSummary],
  );
  const equippedItems = useMemo(() => items.filter((it) => it.equipped), [items]);

  useEffect(() => {
    void warmImageUrls([
      ...DYNAMIC_SLOT_SPECS.map((s) => s.placeholderIcon),
      ...equippedItems.map((it) => resolveItemIcon(resolveInventoryIconKey(it), it.kind, it.element, it.rarity)),
    ]);
  }, [equippedItems.length]);

  const equippedBtnLabel = (it: ItemCardDto): string => {
    const mode = resolveInventoryEquippedAction(it);
    if (mode === "manage_manual") return uiText(lang, "Manage", "Quản lý", "管理");
    if (mode === "unslot_talisman") return uiText(lang, "Unslot", "Tháo phù", "卸下");
    return uiText(lang, "Unequip", "Tháo", "卸下");
  };

  const unslottedTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:inv:unslotted_gear",
    inlineFallback: buildInlineTooltip(
      "ui:inv:unslotted_gear",
      uiText(lang, "Unslotted Gear", "Trang bị vượt ô", "未入槽法宝"),
      uiText(
        lang,
        "Equipped pieces beyond your extra slot limit add no combat stats until a slot is freed.",
        "Các món đang mang vượt quá giới hạn ô phụ không cộng chỉ số cho tới khi có ô trống.",
        "超出副槽上限的已装备法宝在腾出槽位前不提供属性加成。",
      ),
    ),
    placement: "top-left",
  });

  const overflowList = summary.extraOverflowItems;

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
        <span style={SUBTLE_LABEL_STYLE} data-testid="equip-strip-counts">
          {summary.baseUsed}/{summary.baseTotal} {uiText(lang, "base", "chính", "主")} · {summary.extraUsed}/{summary.extraLimit} {uiText(lang, "extra", "phụ", "副")}
        </span>
      </div>

      <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

      <div style={GRID_STYLE} data-testid="equipped-slots-grid">
        {summary.slots.map((group) => {
          const slotLabel = uiText(lang, group.en, group.vi, group.zh);
          const count = Math.max(group.size, group.items.length);
          return (
            <div
              key={group.slot}
              data-testid={`equip-slot-group-${group.slot}`}
              style={{ display: "flex", flexDirection: "column", gap: 3, minWidth: 0 }}
            >
              <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
                {slotLabel} ({group.items.length}/{group.size})
              </span>
              <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
                {Array.from({ length: count }, (_, idx) => {
                  const item = group.items[idx] ?? null;
                  const borderVar = item !== null ? woodRarityBorderVar(item.rarity) : "var(--ttd-brass-dim)";
                  const selected = item !== null && item.id === selectedItemId;
                  const iconSrc =
                    item !== null
                      ? resolveItemIcon(resolveInventoryIconKey(item), item.kind, item.element, item.rarity)
                      : group.placeholderIcon;
                  const canClickEmpty = item === null && onFilterCategory !== undefined;
                  const socketTestId = idx === 0 ? `equip-slot-${group.slot}` : `equip-slot-${group.slot}-${idx}`;

                  const tipProps =
                    item !== null
                      ? createItemCardTooltipTriggerProps<HTMLSpanElement>({
                          item,
                          lang,
                          ...(setBonuses !== undefined ? { setBonuses } : {}),
                          wornItems: equippedItems,
                          ...(item.is_natal && natalInfo !== null ? { natalInfo } : {}),
                          placement: "top-left",
                        })
                      : createTooltipTriggerProps<HTMLSpanElement>({
                          entityKey: `ui:inv:slot:${group.slot}:${idx}`,
                          inlineFallback: buildInlineTooltip(
                            `ui:inv:slot:${group.slot}:${idx}`,
                            slotLabel,
                            canClickEmpty
                              ? uiText(lang, "Empty — click to filter satchel.", "Trống — nhấn để lọc hành trang.", "空槽 — 点击筛选行囊。")
                              : uiText(lang, "Empty — equip a piece that fits this slot.", "Trống — trang bị món phù hợp vào ô này.", "空置 — 可装备适配此槽位的法宝。"),
                          ),
                          placement: "top-left",
                        });

                  return (
                    <span key={`${group.slot}-${idx}`} style={{ display: "inline-flex" }} {...tipProps}>
                      <button
                        type="button"
                        data-testid={socketTestId}
                        aria-label={item !== null ? `${slotLabel}: ${item.name}` : `${slotLabel}: ${uiText(lang, "Empty", "Trống", "空")}`}
                        disabled={item === null && !canClickEmpty}
                        onClick={() => {
                          if (item !== null) onSelectItem(item);
                          else if (canClickEmpty) onFilterCategory(group.filterCategory);
                        }}
                        style={{
                          position: "relative",
                          width: 38,
                          height: 38,
                          padding: 0,
                          borderRadius: 2,
                          border: `${selected ? 2 : item !== null ? 2 : 1}px solid ${selected ? "var(--ttd-gold-underline)" : borderVar}`,
                          backgroundColor: item !== null ? "var(--ttd-lacquer-bg)" : "var(--ttd-parchment-recess)",
                          display: "inline-flex",
                          alignItems: "center",
                          justifyContent: "center",
                          overflow: "hidden",
                          cursor: item !== null || canClickEmpty ? "pointer" : "default",
                        }}
                      >
                        <img
                          src={iconSrc}
                          alt={item !== null ? item.name : slotLabel}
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
                      </button>
                    </span>
                  );
                })}
              </div>
            </div>
          );
        })}
      </div>

      {summary.unslottedCount > 0 && (
        <div
          data-testid="equip-unslotted-warning"
          {...unslottedTip}
          style={{
            display: "flex",
            alignItems: "center",
            gap: 6,
            padding: "4px 7px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-crimson-lacquer)",
            color: "var(--ttd-gold-tab)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
          }}
        >
          <InlineSymbol id="badge_combat_jian" size={14} />
          <span>
            {summary.unslottedCount === 1
              ? uiText(lang, "1 equipped piece is unslotted — it adds nothing.", "1 món đang mặc bị vượt ô — không cộng chỉ số.", "1件已装备法宝未入槽——不提供加成。")
              : uiText(lang, `${summary.unslottedCount} equipped pieces are unslotted — they add nothing.`, `${summary.unslottedCount} món đang mặc bị vượt ô — không cộng chỉ số.`, `${summary.unslottedCount}件已装备法宝未入槽——不提供加成。`)}
          </span>
        </div>
      )}

      {overflowList.length > 0 && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 4, marginTop: 2 }} data-testid="equip-overflow-list">
          {overflowList.map((extra) => (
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
                {equippedBtnLabel(extra)}
              </button>
            </span>
          ))}
        </div>
      )}
    </section>
  );
}
