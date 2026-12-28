/**
 * v1-faithful grouped dark-rosewood item tile grid for the Inventory left column.
 *
 * Groups visible stacked items into `.ttd-v1-inset` kind sections with brass filigree
 * rules, workshop jump plaques, dark-wood `.ttd-v1-tile` cards (`142x120` general /
 * `116x132` talisman), full BG3 `ItemCardView` hover tooltips (+ equipped comparison),
 * v1 search dimming (`opacity: 0.45` on non-matches), and `<= 2` micro-signals.
 */

import { useEffect, type CSSProperties } from "react";
import type { ItemCardDto, SetBonusDto } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  navigateToWindow,
  resolveItemIcon,
  uiText,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import type { ItemNatalInfo } from "../../components/item_card_model.js";
import { createItemCardTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  INVENTORY_KIND_GROUP_ORDER,
  classifyInventoryDisplayGroup,
  findEquippedComparisonTarget,
  resolveInventoryIconKey,
  woodRarityBorderVar,
  type InventoryKindGroupSpec,
} from "./inventory_helpers.js";
import type { StackedInventoryEntry } from "./inventory_logic.js";

export interface InventoryKindGridProps {
  readonly entries: readonly StackedInventoryEntry[];
  readonly fullPool?: readonly ItemCardDto[];
  readonly setBonuses?: readonly SetBonusDto[];
  readonly slottedTalismanIds?: ReadonlySet<string>;
  readonly reservedSealingIds?: ReadonlySet<string>;
  readonly natalInfo?: ItemNatalInfo | null;
  readonly searchMatchedIds?: ReadonlySet<string> | null;
  readonly selectedItemId: string | null;
  readonly hasSearchFilter?: boolean;
  readonly lang: UiLang;
  readonly onSelectItem: (item: ItemCardDto) => void;
}

const SECTION_HEADER_ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  minHeight: 24,
};

const SECTION_LABEL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 6,
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  textTransform: "uppercase",
  letterSpacing: "0.04em",
  color: "var(--ttd-ink-dark)",
};

const TILE_WRAP_STYLE: CSSProperties = {
  display: "flex",
  flexWrap: "wrap",
  gap: 8,
  paddingTop: 4,
};

const CORNER_PLATE_STYLE: CSSProperties = {
  position: "absolute",
  top: 4,
  right: 4,
  padding: "1px 5px",
  borderRadius: 2,
  border: "1px solid var(--ttd-el-chip-border)",
  backgroundColor: "var(--ttd-el-chip-bg)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  lineHeight: 1.25,
  fontVariantNumeric: "tabular-nums",
};

const CORNER_LEFT_BADGE_STYLE: CSSProperties = {
  position: "absolute",
  top: 4,
  left: 4,
  padding: "1px 4px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-el-chip-bg)",
  border: "1px solid var(--ttd-amber-wood)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  lineHeight: 1.2,
};

const CORNER_SEAL_STYLE: CSSProperties = {
  position: "absolute",
  top: 4,
  left: 4,
  width: 16,
  height: 16,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  borderRadius: 2,
  backgroundColor: "var(--ttd-el-chip-bg)",
  border: "1px solid var(--ttd-brass-dim)",
};

const TILE_LABEL_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  lineHeight: 1.22,
  textAlign: "center",
  color: "var(--ttd-gold-text)",
  display: "-webkit-box",
  WebkitLineClamp: 2,
  WebkitBoxOrient: "vertical",
  overflow: "hidden",
  textOverflow: "ellipsis",
  wordBreak: "break-word",
  width: "100%",
};

interface GroupedBucket {
  readonly spec: InventoryKindGroupSpec;
  readonly entries: readonly StackedInventoryEntry[];
}

function buildKindBuckets(entries: readonly StackedInventoryEntry[]): readonly GroupedBucket[] {
  const byGroup = new Map<string, StackedInventoryEntry[]>();
  for (const entry of entries) {
    const groupId = classifyInventoryDisplayGroup(entry.item);
    const list = byGroup.get(groupId);
    if (list !== undefined) list.push(entry);
    else byGroup.set(groupId, [entry]);
  }
  const out: GroupedBucket[] = [];
  for (const spec of INVENTORY_KIND_GROUP_ORDER) {
    const list = byGroup.get(spec.id);
    if (list !== undefined && list.length > 0) {
      out.push({ spec, entries: list });
    }
  }
  return out;
}

/** Grouped dark-rosewood item tile grids rendered inside the Inventory left ground column. */
export function InventoryKindGrid({
  entries,
  fullPool = [],
  setBonuses,
  slottedTalismanIds,
  reservedSealingIds,
  natalInfo = null,
  searchMatchedIds = null,
  selectedItemId,
  hasSearchFilter = false,
  lang,
  onSelectItem,
}: InventoryKindGridProps) {
  useEffect(() => {
    const urls = entries.map((e) =>
      resolveItemIcon(resolveInventoryIconKey(e.item), e.item.kind, e.item.element, e.item.rarity),
    );
    void warmImageUrls(urls);
  }, [entries]);

  if (entries.length === 0) {
    return (
      <div style={NOTICE_STYLE} data-testid="inventory-empty">
        {hasSearchFilter
          ? uiText(lang, "No items match your filter.", "Không tìm thấy vật phẩm phù hợp.", "没有匹配的物品。")
          : uiText(lang, "Your satchel is empty.", "Hành trang đang trống.", "行囊空空如也。")}
      </div>
    );
  }

  const buckets = buildKindBuckets(entries);
  const wornItems = fullPool.filter((it) => it.equipped);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10 }} data-testid="inventory-list">
      {buckets.map(({ spec, entries: groupEntries }) => (
        <section
          key={spec.id}
          className="ttd-v1-inset"
          style={{ display: "flex", flexDirection: "column", gap: 6, padding: "8px 10px" }}
          data-testid={`inventory-group-${spec.id}`}
        >
          <div style={SECTION_HEADER_ROW_STYLE}>
            <span style={SECTION_LABEL_STYLE}>
              <img
                src={spec.iconUrl}
                alt=""
                aria-hidden="true"
                width={18}
                height={18}
                decoding="sync"
                style={{ objectFit: "contain", flexShrink: 0 }}
              />
              <span>
                {uiText(lang, spec.en, spec.vi, spec.zh)} ({groupEntries.length})
              </span>
            </span>
            {spec.jumpWindow !== undefined && (
              <button
                type="button"
                className="ttd-wood-btn"
                data-testid={`btn-inv-jump-${spec.jumpWindow}`}
                onClick={() => {
                  playUiCue("button_click");
                  navigateToWindow(spec.jumpWindow!);
                }}
              >
                {spec.jumpIconUrl !== undefined && (
                  <img
                    src={spec.jumpIconUrl}
                    alt=""
                    aria-hidden="true"
                    width={14}
                    height={14}
                    style={{ objectFit: "contain" }}
                  />
                )}
                <span>{uiText(lang, spec.jumpEn ?? spec.en, spec.jumpVi ?? spec.vi, spec.jumpZh ?? spec.zh)}</span>
              </button>
            )}
          </div>

          <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

          <div style={TILE_WRAP_STYLE}>
            {groupEntries.map((entry) => {
              const item = entry.item;
              const isSelected = selectedItemId === item.id;
              const isSearchMatch = searchMatchedIds === null || searchMatchedIds.has(item.id);
              const isTalisman = spec.isTalismanTile === true;
              const tileW = isTalisman ? 116 : 142;
              const tileH = isTalisman ? 132 : 120;
              const iconSize = isTalisman ? 64 : 52;
              const rarityBorder = woodRarityBorderVar(item.rarity);
              const focusHalo = isSelected
                ? "0 0 0 2px var(--ttd-gold-underline), inset 0 0 0 1px var(--ttd-gold-underline)"
                : item.equipped
                  ? "0 0 0 1px var(--ttd-brass-bright)"
                  : undefined;
              const iconUrl = resolveItemIcon(resolveInventoryIconKey(item), item.kind, item.element, item.rarity);
              const hasQty = entry.totalQty > 1;
              const hasCharges =
                typeof item.charges === "number" && typeof item.max_charges === "number" && item.max_charges > 0;
              const cornerText = hasCharges ? `${item.charges}/${item.max_charges}` : hasQty ? `×${entry.totalQty}` : null;
              const sealIcon = item.is_natal
                ? "/assets/icons/ui/badge_star_dao.png"
                : item.equipped
                  ? "/assets/icons/ui/medal_rank_1_gold.png"
                  : null;
              const isReserved = item.reserved || (reservedSealingIds?.has(item.id) ?? false);
              const equippedComparison =
                fullPool.length > 0 ? findEquippedComparisonTarget(fullPool, item) : null;
              const tipProps = createItemCardTooltipTriggerProps<HTMLButtonElement>({
                item,
                lang,
                equippedComparison,
                ...(setBonuses !== undefined ? { setBonuses } : {}),
                wornItems,
                ...(item.is_natal && natalInfo !== null ? { natalInfo } : {}),
                isSlottedTalisman: slottedTalismanIds?.has(item.id) === true,
                reservedSealing: isReserved,
                placement: "right",
              });

              const tileOpacity = !isSearchMatch ? 0.45 : item.lost === true ? 0.6 : 1;

              return (
                <button
                  key={item.id}
                  type="button"
                  className="ttd-v1-tile"
                  aria-pressed={isSelected}
                  data-stack-count={entry.stackCount}
                  data-rarity={item.rarity}
                  data-search-match={isSearchMatch ? "true" : "false"}
                  data-testid={`item-card-${item.id}`}
                  onClick={() => {
                    onSelectItem(item);
                    playUiCue("tab_switch");
                  }}
                  {...tipProps}
                  style={{
                    position: "relative",
                    width: tileW,
                    minHeight: tileH,
                    padding: "10px 6px 8px",
                    display: "flex",
                    flexDirection: "column",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 6,
                    borderWidth: 2,
                    borderStyle: "solid",
                    borderColor: rarityBorder,
                    boxShadow: focusHalo,
                    backgroundColor: isSelected ? "var(--ttd-lacquer-elevated)" : undefined,
                    opacity: tileOpacity,
                    textAlign: "center",
                    fontFamily: "var(--ttd-font-body)",
                  }}
                >
                  <span
                    aria-hidden="true"
                    style={{
                      position: "absolute",
                      bottom: 4,
                      right: 4,
                      width: 6,
                      height: 6,
                      borderRadius: "50%",
                      backgroundColor: rarityBorder,
                      pointerEvents: "none",
                    }}
                  />
                  {sealIcon !== null ? (
                    <span aria-hidden="true" style={CORNER_SEAL_STYLE}>
                      <img src={sealIcon} alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                    </span>
                  ) : item.consigned ? (
                    <span style={CORNER_LEFT_BADGE_STYLE} data-testid={`tile-consigned-${item.id}`}>
                      {uiText(lang, "Lot", "Ký", "寄")}
                    </span>
                  ) : isReserved ? (
                    <span style={CORNER_LEFT_BADGE_STYLE} data-testid={`tile-reserved-${item.id}`}>
                      {uiText(lang, "Seal", "Ấn", "封")}
                    </span>
                  ) : null}

                  {cornerText !== null && (
                    <span
                      style={CORNER_PLATE_STYLE}
                      data-testid={entry.stackCount > 1 ? `inventory-stack-${item.id}` : undefined}
                    >
                      {cornerText}
                    </span>
                  )}

                  <span
                    style={{
                      width: iconSize + 10,
                      height: iconSize + 10,
                      display: "inline-flex",
                      alignItems: "center",
                      justifyContent: "center",
                      borderRadius: 2,
                      backgroundColor: "var(--ttd-recess)",
                      border: `1px solid ${rarityBorder}`,
                      flexShrink: 0,
                      overflow: "hidden",
                    }}
                  >
                    <img
                      src={iconUrl}
                      alt={item.name}
                      width={iconSize}
                      height={iconSize}
                      decoding="sync"
                      style={{ width: iconSize, height: iconSize, objectFit: "contain", display: "block" }}
                    />
                  </span>

                  <span style={TILE_LABEL_STYLE}>{item.name}</span>
                </button>
              );
            })}
          </div>
        </section>
      ))}
    </div>
  );
}
