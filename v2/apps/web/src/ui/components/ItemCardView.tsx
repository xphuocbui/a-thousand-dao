/**
 * Reusable BG3 / Song-Ming Rosewood + Warm Parchment item card backed by live
 * `ItemCardDto` payloads and optional catalog enrichment (`src/ui/windows/item_card_view.gd`).
 *
 * Renders dark rosewood rarity-washed hero header, double-trim brass/rarity border
 * (`rarity >= 4` / unique), `sym_rarity_star`, hero stats, real combat comparison,
 * Natal nurture/bond banner, Phù Bảo charge pips + role badge + resale cap note,
 * cobalt affixes with `range_text`, Granted Arts/Wards/Reserve Aura, Unique Effects
 * with `Trade-off:` & `Not yet active`, Item Set checklist (`✓`/`○`) + tiered bonuses
 * + story, Provenance & italic lore, and hover hook into `TooltipLayer`.
 */

import type { CSSProperties, ReactNode } from "react";
import type { ItemCardDto, SetBonusDto } from "@ttd/bridge-types";
import { useDocumentColorblind } from "./asset_resolvers.js";
import type { UiLang } from "./panel_styles.js";
import { useItemCatalogVersion } from "./item_card_catalog.js";
import { buildItemCardModel, type ItemNatalInfo } from "./item_card_model.js";
import {
  ItemCardBodySections,
  ItemCardCompareStrip,
  ItemCardFooterBar,
  ItemCardHeroHeader,
  ItemCardNatalBanner,
  ItemCardPhuBaoBlock,
} from "./item_card_sections.js";
import { buildItemCardTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";
import { syncTooltipItemCardEpoch } from "../tooltip/tooltip_item_card.js";
import { useWindowRuntimeEpoch } from "./window_runtime.js";

export interface ItemCardViewProps {
  readonly item: ItemCardDto;
  readonly lang?: UiLang;
  readonly actions?: ReactNode;
  readonly testId?: string;
  readonly colorblind?: boolean;
  readonly compact?: boolean;
  readonly equippedComparison?: ItemCardDto | null;
  readonly setBonuses?: readonly SetBonusDto[];
  readonly wornItems?: readonly ItemCardDto[];
  readonly natalInfo?: ItemNatalInfo | null;
  readonly isSlottedTalisman?: boolean;
  readonly reservedSealing?: boolean;
  readonly disableTooltip?: boolean;
}

/** Full BG3-style structured item card harmonized with Song-Ming Rosewood & Warm Parchment tokens. */
export function ItemCardView({
  item,
  lang = "en",
  actions,
  testId,
  colorblind,
  compact = false,
  equippedComparison = null,
  setBonuses,
  wornItems,
  natalInfo,
  isSlottedTalisman = false,
  reservedSealing = false,
  disableTooltip = false,
}: ItemCardViewProps) {
  const docColorblind = useDocumentColorblind();
  const useCb = colorblind ?? docColorblind;
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  syncTooltipItemCardEpoch(worldResetEpoch);
  useItemCatalogVersion(lang);

  const model = buildItemCardModel(item, lang, {
    equippedComparison,
    ...(setBonuses !== undefined ? { setBonuses } : {}),
    ...(wornItems !== undefined ? { wornItems } : {}),
    ...(natalInfo !== undefined ? { natalInfo } : {}),
    isSlottedTalisman,
    reservedSealing,
  });

  const tooltipFallback = disableTooltip
    ? undefined
    : buildItemCardTooltip(item, lang, {
        equippedComparison,
        ...(setBonuses !== undefined ? { setBonuses } : {}),
        ...(wornItems !== undefined ? { wornItems } : {}),
        ...(natalInfo !== undefined ? { natalInfo } : {}),
        isSlottedTalisman,
        reservedSealing,
      });

  const tooltipProps = useTooltipTrigger<HTMLElement>({
    entityKey: `item:${item.id}`,
    inlineFallback: tooltipFallback,
    disabled: disableTooltip,
    placement: "top-left",
  });

  const cardStyle: CSSProperties = {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    overflow: "hidden",
    border: `1.5px solid ${model.rarityBorderVar}`,
    borderRadius: 3,
    backgroundColor: "var(--ttd-parchment-card)",
    color: "var(--ttd-ink-dark)",
    fontSize: "var(--ttd-text-compact)",
    boxShadow: "inset 0 1px 0 var(--ttd-parchment-light)",
  };

  return (
    <article
      className="ttd-item-card"
      style={cardStyle}
      tabIndex={0}
      data-testid={testId ?? `item-card-${item.id}`}
      data-rarity={model.rarity}
      data-double-trim={model.doubleTrim ? "true" : "false"}
      data-controlled={item.controlled ? "true" : "false"}
      data-overflow={item.overflow ? "true" : "false"}
      {...tooltipProps}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: compact ? 5 : 6, padding: compact ? "6px 7px" : "8px 9px" }}>
        <ItemCardHeroHeader
          item={item}
          model={model}
          lang={lang}
          compact={compact}
          colorblind={useCb}
        />

        {model.compare !== null && (
          <ItemCardCompareStrip compare={model.compare} lang={lang} compact={compact} colorblind={useCb} />
        )}

        <ItemCardNatalBanner model={model} lang={lang} />
        <ItemCardPhuBaoBlock model={model} lang={lang} compact={compact} />

        <ItemCardBodySections
          item={item}
          model={model}
          lang={lang}
          compact={compact}
          colorblind={useCb}
        />

        {actions !== undefined && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 6, marginTop: 2 }}>{actions}</div>
        )}
      </div>

      <ItemCardFooterBar model={model} compact={compact} />
    </article>
  );
}
