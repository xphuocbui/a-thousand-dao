/**
 * v1-faithful BG3-hero `SELECTED` item inspector pane for the Inventory right column.
 *
 * Strictly enforces v1 `inventory_window.gd:1032-1047` section order:
 * 1. Header (`SELECTED` + Copy + Close + dark rosewood rarity-washed BG3 Hero Header)
 * 2. Compare (`Compare vs Equipped` with real combat deltas: `ATK`, `DEF`, `Δ Power`, `matched_art_count`)
 * 3. Natal/Phù Bảo Extras & Verbs (Slot Chooser, Replace/Natal Warning, Use/Hatch confirms, all item verbs)
 * 4. Body / Lore (Properties, Cobalt Affixes, Granted Arts/Wards/Reserve Aura, Unique Effects, Set Checklist, Provenance & Lore)
 * 5. Footer (`kind · slot · weight` + `SpiritStoneAmount`)
 */

import type { CSSProperties } from "react";
import type { ItemCardDto, SetBonusDto } from "@ttd/bridge-types";
import {
  FocusComparison,
  SpiritStoneAmount,
  humanizeSlug,
  isDocumentColorblind,
  rarityLabel,
  resolveElementIcon,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { useItemCatalogVersion } from "../../components/item_card_catalog.js";
import {
  buildItemCardModel,
  formatItemCopyText,
  type ExtendedItemCardDto,
  type ItemNatalInfo,
} from "../../components/item_card_model.js";
import {
  ItemCardBodySections,
  ItemCardFooterBar,
  ItemCardHeroHeader,
  ItemCardNatalBanner,
  ItemCardPhuBaoBlock,
} from "../../components/item_card_sections.js";
import {
  buildItemComparisonRows,
  describeDefaultItemEffect,
  formatItemKindLabel,
  resolveInventoryIconKey,
} from "./inventory_helpers.js";
import { resolveTreasureUseSpec } from "./inventory_logic.js";
import {
  InventoryDetailVerbs,
  type InventoryActionKind,
  type InventoryBeastContext,
} from "./InventoryDetailVerbs.js";
import type { InventorySlotSummary } from "./inventory_slots.js";

export { resolveTreasureUseSpec };
export type { InventoryActionKind, InventoryBeastContext };

export interface InventoryDetailPaneProps {
  readonly item: ItemCardDto;
  readonly slotSummary?: InventorySlotSummary;
  readonly ownedElements?: readonly string[];
  readonly isSlottedTalisman?: boolean;
  readonly isPatternKnown?: boolean;
  readonly isBlueprintKnown?: boolean;
  readonly reservedSealing?: boolean;
  readonly natalInfo?: ItemNatalInfo | null;
  readonly setBonuses?: readonly SetBonusDto[];
  readonly wornItems?: readonly ItemCardDto[];
  readonly beastContext?: InventoryBeastContext;
  readonly focusYieldPct?: number | null;
  readonly locked?: boolean;
  readonly equippedComparison: ItemCardDto | null;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canPawn: boolean;
  readonly onAction: (item: ItemCardDto, action: InventoryActionKind, targetId?: string | null) => void;
  readonly onCopyText?: (text: string) => void;
  readonly onClose: () => void;
}

const META_ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "baseline",
  gap: 6,
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-ink-dark)",
};

/** v1 BG3-style dark hero item inspector matching Header -> Compare -> Verbs -> Body/Lore -> Footer. */
export function InventoryDetailPane({
  item,
  slotSummary,
  ownedElements,
  isSlottedTalisman = false,
  isPatternKnown = false,
  isBlueprintKnown = false,
  reservedSealing = false,
  natalInfo = null,
  setBonuses,
  wornItems,
  beastContext,
  focusYieldPct = null,
  locked = false,
  equippedComparison,
  lang,
  busy,
  canPawn,
  onAction,
  onCopyText,
  onClose,
}: InventoryDetailPaneProps) {
  const useCb = isDocumentColorblind();
  useItemCatalogVersion(lang);

  const model = buildItemCardModel(item, lang, {
    equippedComparison,
    ...(setBonuses !== undefined ? { setBonuses } : {}),
    ...(wornItems !== undefined ? { wornItems } : {}),
    natalInfo,
    isSlottedTalisman,
    reservedSealing,
  });

  const ext = item as ExtendedItemCardDto;
  const kindLabel = formatItemKindLabel(item.kind, lang);
  const fallbackEffectLine =
    model.modifiers.length === 0 ? describeDefaultItemEffect(item, lang) : null;
  const showAppraised =
    typeof item.appraised_lt === "number" && item.appraised_lt !== item.value_lt;
  const iconUrl = resolveItemIcon(resolveInventoryIconKey(item), item.kind, item.element, item.rarity);

  const extraProperties = (
    <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
      {item.tier !== null && item.tier !== undefined && (
        <div style={META_ROW_STYLE}>
          <span>{uiText(lang, `Tier ${item.tier}`, `Bậc ${item.tier}`, `${item.tier}阶`)}</span>
        </div>
      )}
      <div style={META_ROW_STYLE}>
        <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Kind:", "Loại:", "类别：")}</strong>
        <span>{kindLabel}</span>
      </div>
      {typeof ext.layers === "number" && ext.layers > 0 && (
        <div style={META_ROW_STYLE}>
          <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Layers:", "Tầng:", "层数：")}</strong>
          <span>{ext.layers}</span>
        </div>
      )}
      {item.element !== null && (
        <div style={{ ...META_ROW_STYLE, alignItems: "center" }}>
          <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Element:", "Ngũ hành:", "五行：")}</strong>
          <img
            src={resolveElementIcon(item.element, useCb)}
            alt=""
            aria-hidden="true"
            width={14}
            height={14}
            decoding="sync"
            style={{ objectFit: "contain" }}
          />
          <span>{humanizeSlug(item.element)}</span>
        </div>
      )}
      {showAppraised && (
        <div style={META_ROW_STYLE}>
          <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Appraised:", "Định giá:", "估价：")}</strong>
          <SpiritStoneAmount amount={item.appraised_lt!} size={14} mode="icon" />
        </div>
      )}
      {fallbackEffectLine !== null && (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
          {fallbackEffectLine}
        </div>
      )}
    </div>
  );

  return (
    <section
      className="ttd-v1-inset"
      data-testid="inventory-detail-pane"
      style={{ display: "flex", flexDirection: "column", overflow: "hidden" }}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px" }}>
        {/* 1. HEADER */}
        <div
          data-testid="inventory-detail-section-header"
          style={{ display: "flex", flexDirection: "column", gap: 6 }}
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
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
                src="/assets/icons/ui/badge_star_dao.png"
                alt=""
                aria-hidden="true"
                width={18}
                height={18}
                style={{ objectFit: "contain" }}
              />
              {uiText(lang, "Selected", "Đang chọn", "已选")}
            </span>
            <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
              {onCopyText !== undefined && (
                <button
                  type="button"
                  className="ttd-wood-btn"
                  data-testid="btn-copy-item-text"
                  onClick={() => onCopyText(formatItemCopyText(item, lang, model))}
                  style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                >
                  {uiText(lang, "Copy", "Chép", "复制")}
                </button>
              )}
              <button
                type="button"
                className="ttd-wood-btn"
                onClick={onClose}
                aria-label={uiText(lang, "Close selected item", "Đóng chi tiết vật phẩm", "关闭已选物品")}
                style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              >
                {uiText(lang, "Close", "Đóng", "关闭")}
              </button>
            </div>
          </div>

          <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

          <div data-testid={`inventory-detail-card-${item.id}`}>
            <ItemCardHeroHeader item={item} model={model} lang={lang} colorblind={useCb} />
          </div>
        </div>

        {/* 2. COMPARE (v1 order: directly beneath Hero Header, above Verbs) */}
        {equippedComparison !== null && (
          <div data-testid="inventory-detail-section-compare">
            <FocusComparison
              title={uiText(lang, "Compare vs Equipped", "So Sánh Trang Bị", "与已装备对比")}
              lang={lang}
              colorblind={useCb}
              combatCompare={model.compare}
              testId="inventory-focus-comparison"
              left={{
                id: equippedComparison.id,
                title: equippedComparison.name,
                subtitle: `${uiText(lang, "Equipped", "Đang mặc", "已装备")} · G${equippedComparison.grade}`,
                badge: rarityLabel(equippedComparison.rarity, lang),
                iconUrl: resolveItemIcon(
                  resolveInventoryIconKey(equippedComparison),
                  equippedComparison.kind,
                  equippedComparison.element,
                  equippedComparison.rarity,
                ),
              }}
              right={{
                id: item.id,
                title: item.name,
                subtitle: `${uiText(lang, "Selected", "Đang chọn", "已选")} · G${item.grade}`,
                badge: rarityLabel(item.rarity, lang),
                iconUrl,
              }}
              metrics={buildItemComparisonRows(equippedComparison, item, lang)}
            />
          </div>
        )}

        {/* 3. NATAL/PHÙ BẢO EXTRAS & VERBS */}
        <div
          data-testid="inventory-detail-section-verbs"
          style={{ display: "flex", flexDirection: "column", gap: 6 }}
        >
          <ItemCardNatalBanner model={model} lang={lang} />
          <ItemCardPhuBaoBlock model={model} lang={lang} />
          <InventoryDetailVerbs
            item={item}
            {...(slotSummary !== undefined ? { slotSummary } : {})}
            {...(ownedElements !== undefined ? { ownedElements } : {})}
            natalInfo={model.natal}
            isSlottedTalisman={isSlottedTalisman}
            isPatternKnown={isPatternKnown}
            isBlueprintKnown={isBlueprintKnown}
            reservedSealing={model.reservedSealing}
            {...(beastContext !== undefined ? { beastContext } : {})}
            focusYieldPct={focusYieldPct}
            locked={locked}
            lang={lang}
            busy={busy}
            canPawn={canPawn}
            onAction={onAction}
          />
        </div>

        {/* 4. BODY / LORE */}
        <div
          data-testid="inventory-detail-section-body"
          style={{ paddingTop: 6, borderTop: "1px solid var(--ttd-brass-dim)" }}
        >
          <ItemCardBodySections
            item={item}
            model={model}
            lang={lang}
            colorblind={useCb}
            extraProperties={extraProperties}
          />
        </div>
      </div>

      {/* 5. FOOTER */}
      <div data-testid="inventory-detail-section-footer">
        <ItemCardFooterBar model={model} />
      </div>
    </section>
  );
}
