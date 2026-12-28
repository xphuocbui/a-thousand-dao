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
import { TOOLTIP_BADGE_STYLE, TooltipLockRing, localizedTipLabel } from "./TooltipLockRing.js";
import type { TooltipChain } from "./tooltip_chain.js";
import type { TooltipItemCardPayload } from "./tooltip_item_card.js";

export interface TooltipItemCardBodyProps {
  readonly view: TooltipView;
  readonly payload: TooltipItemCardPayload;
  readonly chain: TooltipChain<TooltipView>;
  readonly levelIdx: number;
  readonly isTop: boolean;
  readonly locked: boolean;
  readonly wikiLevel: boolean;
  readonly colorblind: boolean;
  readonly reducedMotion: boolean;
  readonly l10n?: L10nStore;
  readonly onCloseTop: () => void;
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
  chain,
  levelIdx,
  isTop,
  locked,
  wikiLevel,
  colorblind,
  reducedMotion,
  l10n,
  onCloseTop,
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

  const controls = (
    <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
      {!locked && chain.lockTimer && chain.lockDelay > 0 && (
        <TooltipLockRing chain={chain} levelIdx={levelIdx} reducedMotion={reducedMotion} />
      )}
      <span style={TOOLTIP_BADGE_STYLE}>
        {levelIdx + 1}/{chain.depthMax}
      </span>
      {locked && (
        <span
          style={{ ...TOOLTIP_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}
          data-testid={`tooltip-locked-${levelIdx}`}
        >
          <img
            src="/assets/ui/ornaments/tooltip_pin_brass.png"
            alt=""
            aria-hidden="true"
            width={12}
            height={12}
            style={{ objectFit: "contain" }}
          />
          {localizedTipLabel(l10n, "ui.common.locked", "Locked", "Đã khóa", "已锁定")}
        </span>
      )}
      {isTop && (
        <button
          type="button"
          className="ttd-chrome-btn"
          aria-label={localizedTipLabel(l10n, "ui.common.close", "Close tooltip", "Đóng chú giải", "关闭提示")}
          onClick={(ev) => {
            ev.stopPropagation();
            onCloseTop();
          }}
        >
          ×
        </button>
      )}
    </div>
  );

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
              : "Esc · Q"}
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
