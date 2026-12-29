/**
 * Rich BG3 Item Hover Card renderer mounted inside `TooltipLayer` whenever a
 * tooltip carries an `item_card` payload or resolves an `item:*` entity key.
 */

import type { ReactNode } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";
import { useItemCatalogVersion } from "../components/item_card_catalog.js";
import { buildItemCardModel } from "../components/item_card_model.js";
import {
  ItemCardBodySections,
  ItemCardCompareStrip,
  ItemCardFooterBar,
  ItemCardHeroHeader,
  ItemCardNatalBanner,
  ItemCardPhuBaoBlock,
} from "../components/item_card_sections.js";
import type { UiLang } from "../components/panel_styles.js";
import { BreakdownTable } from "./BreakdownTable.js";
import { localizedTipLabel, tooltipShortcutHint } from "./TooltipLockRing.js";
import type { TooltipItemCardPayload } from "./tooltip_item_card.js";

export interface TooltipItemCardBodyProps {
  readonly view: TooltipView;
  readonly payload: TooltipItemCardPayload;
  readonly levelIdx: number;
  /** Lock / close cluster shown at the right of the hero header. */
  readonly controls: ReactNode;
  readonly wikiLevel: boolean;
  readonly colorblind: boolean;
  readonly l10n?: L10nStore;
  readonly onOpenWiki: (slug: string) => void;
}

function resolveLang(payload: TooltipItemCardPayload, l10n?: L10nStore): UiLang {
  if (payload.lang !== undefined) return payload.lang;
  const loc = l10n?.activeLocale();
  if (loc === "vi" || loc === "zh_CN") return loc;
  return "en";
}

/** Compact BG3 item card rendered inside a floating `TooltipLayer` popover. */
export function TooltipItemCardBody({
  view,
  payload,
  levelIdx,
  controls,
  wikiLevel,
  colorblind,
  l10n,
  onOpenWiki,
}: TooltipItemCardBodyProps): ReactNode {
  const lang = resolveLang(payload, l10n);
  useItemCatalogVersion(lang);
  const model = buildItemCardModel(payload.item, lang, {
    ...(payload.equippedComparison !== undefined ? { equippedComparison: payload.equippedComparison } : {}),
    ...(payload.setBonuses !== undefined ? { setBonuses: payload.setBonuses } : {}),
    ...(payload.wornItems !== undefined ? { wornItems: payload.wornItems } : {}),
    ...(payload.natalInfo !== undefined ? { natalInfo: payload.natalInfo } : {}),
    ...(payload.isSlottedTalisman !== undefined ? { isSlottedTalisman: payload.isSlottedTalisman } : {}),
    ...(payload.reservedSealing !== undefined ? { reservedSealing: payload.reservedSealing } : {}),
  });

  return (
    <div
      data-testid={`tooltip-item-card-${levelIdx}`}
      data-item-id={payload.item.id}
      style={{ display: "flex", flexDirection: "column", gap: 6 }}
    >
      <ItemCardHeroHeader
        item={payload.item}
        model={model}
        lang={lang}
        compact
        colorblind={colorblind}
        rightExtra={controls}
      />

      {model.compare !== null && (
        <ItemCardCompareStrip compare={model.compare} lang={lang} compact colorblind={colorblind} />
      )}

      <ItemCardNatalBanner model={model} lang={lang} />
      <ItemCardPhuBaoBlock model={model} lang={lang} compact />
      <ItemCardBodySections item={payload.item} model={model} lang={lang} compact colorblind={colorblind} />

      {view.breakdown !== null && (
        <BreakdownTable breakdown={view.breakdown} {...(l10n !== undefined ? { l10n } : {})} />
      )}

      <ItemCardFooterBar model={model} compact />

      {view.wiki_slug !== null && (
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {wikiLevel
              ? localizedTipLabel(l10n, "ui.tooltip.opens_in_the_wiki", "Next link opens Wiki", "Liên kết tiếp mở Bách khoa", "下一链接打开百科")
              : tooltipShortcutHint(l10n)}
          </span>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            data-testid={`tooltip-wiki-${levelIdx}`}
            onClick={(ev) => {
              ev.stopPropagation();
              onOpenWiki(view.wiki_slug ?? view.key);
            }}
          >
            {localizedTipLabel(l10n, "ui.tooltip.open_in_wiki", "Wiki", "Bách khoa", "百科")}
          </button>
        </div>
      )}
    </div>
  );
}
