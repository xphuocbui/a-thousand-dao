/**
 * BG3 / PoE2-style Item Card body sections & footer bar, plus re-exports of
 * header/compare/Phù Bảo/Natal sub-components (`<= 550` LOC).
 */

import type { CSSProperties, ReactNode } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { InlineSymbol, SpiritStoneAmount } from "./InlineSymbol.js";
import { uiText, type UiLang } from "./panel_styles.js";
import { inferStatSymbolId, type RichItemCardModel } from "./item_card_model.js";
import {
  ItemCardCompareStrip,
  ItemCardHeroHeader,
  ItemCardNatalBanner,
  ItemCardPhuBaoBlock,
  type ItemCardHeroHeaderProps,
} from "./item_card_header_compare.js";

export {
  ItemCardCompareStrip,
  ItemCardHeroHeader,
  ItemCardNatalBanner,
  ItemCardPhuBaoBlock,
  type ItemCardHeroHeaderProps,
};

const BRASS_DIVIDER_STYLE: CSSProperties = {
  height: 1,
  backgroundColor: "var(--ttd-brass-dim)",
  opacity: 0.58,
  margin: "2px 0",
  border: 0,
};

const SECTION_HEAD_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  textTransform: "uppercase",
  letterSpacing: "0.04em",
  color: "var(--ttd-ink-muted)",
};

/** PoE2/BG3 brass-divided body sections: Affixes, Granted Arts/Wards/Reserve Aura, Unique Effects, Item Set, Notes, Provenance & Lore. */
export function ItemCardBodySections({
  item,
  model,
  lang,
  compact = false,
  colorblind = false,
  extraProperties,
}: {
  readonly item: ItemCardDto;
  readonly model: RichItemCardModel;
  readonly lang: UiLang;
  readonly compact?: boolean;
  readonly colorblind?: boolean;
  readonly extraProperties?: ReactNode;
}) {
  let rendered = 0;
  const divider = () => (rendered++ > 0 ? <hr aria-hidden="true" style={BRASS_DIVIDER_STYLE} /> : null);

  return (
    <div data-testid={`item-card-body-${item.id}`} style={{ display: "flex", flexDirection: "column", gap: compact ? 4 : 6 }}>
      {extraProperties !== undefined && (
        <>
          {divider()}
          {extraProperties}
        </>
      )}

      {model.modifiers.length > 0 && (
        <>
          {divider()}
          <div data-testid="item-card-modifiers" style={{ display: "flex", flexDirection: "column", gap: 2 }}>
            <span style={SECTION_HEAD_STYLE}>
              {model.allAffixes ? uiText(lang, "Affixes", "Thuộc tính phụ", "词缀") : uiText(lang, "Modifiers", "Thuộc tính", "属性加成")}
            </span>
            {model.modifiers.map((mod, idx) => {
              const sym = inferStatSymbolId(mod.text);
              return (
                <div
                  key={`${item.id}-mod-${idx}`}
                  style={{
                    display: "flex", alignItems: "baseline", gap: 4, flexWrap: "wrap",
                    fontSize: compact ? "var(--ttd-text-xs)" : "var(--ttd-text-compact)",
                    color: "var(--ttd-player-paper)", fontWeight: 600,
                  }}
                >
                  {sym && <InlineSymbol id={sym} size={14} colorblind={colorblind} />}
                  <span>{mod.text}</span>
                  {mod.rangeText && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 400 }}>
                      {mod.rangeText}
                    </span>
                  )}
                </div>
              );
            })}
          </div>
        </>
      )}

      {model.granted.length > 0 && (
        <>
          {divider()}
          <div data-testid="item-card-granted" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={SECTION_HEAD_STYLE}>{uiText(lang, "Grants", "Kèm pháp thuật", "附带神通")}</span>
            {model.granted.map((g, idx) => {
              const badgeText =
                g.kind === "ward"
                  ? uiText(lang, "WARD", "HỘ THUẪN", "护盾")
                  : g.kind === "reserve_art"
                    ? uiText(lang, "RESERVE AURA", "HẬU BỊ", "备阵光环")
                    : uiText(lang, "ART", "PHÁP THUẬT", "术法");
              const badgeBorder =
                g.kind === "ward" ? "var(--ttd-player-wood)" : g.kind === "reserve_art" ? "var(--ttd-rarity-wood-3)" : "var(--ttd-brass-bright)";
              return (
                <div
                  key={`${item.id}-grant-${idx}`}
                  data-testid={`item-grant-card-${g.kind}`}
                  style={{
                    padding: compact ? "4px 6px" : "5px 7px", borderRadius: 2,
                    border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-recess)",
                    display: "flex", flexDirection: "column", gap: 2,
                  }}
                >
                  <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                    <span style={{ padding: "1px 5px", borderRadius: 2, border: `1px solid ${badgeBorder}`, backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
                      {badgeText}
                    </span>
                    <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>{g.name}</strong>
                    {g.meta && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{g.meta}</span>}
                  </div>
                  {g.rule && <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>{g.rule}</div>}
                  {g.lore && <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>{g.lore}</div>}
                </div>
              );
            })}
          </div>
        </>
      )}

      {model.effects.length > 0 && (
        <>
          {divider()}
          <div data-testid="item-card-effects" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <span style={{ ...SECTION_HEAD_STYLE, color: "var(--ttd-foe-paper)" }}>
              {uiText(lang, "Unique Effects", "Hiệu ứng đặc thù", "专属特效")}
            </span>
            {model.effects.map((ef, idx) => (
              <div
                key={`${item.id}-effect-${idx}`}
                data-testid="item-unique-effect-card"
                style={{
                  padding: compact ? "4px 6px" : "5px 7px", borderRadius: 2,
                  border: "1px solid var(--ttd-foe-paper)", backgroundColor: "var(--ttd-row-paper-sel)",
                  display: "flex", flexDirection: "column", gap: 2,
                }}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                  <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-foe-paper)" }}>{ef.name}</strong>
                  {ef.notYetActive && (
                    <span
                      data-testid="item-effect-not-active-pill"
                      style={{
                        padding: "1px 5px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)",
                        backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)",
                        fontSize: "var(--ttd-text-xs)", fontWeight: 600,
                      }}
                    >
                      {uiText(lang, "Not yet active", "Chưa kích hoạt", "尚未生效")}
                    </span>
                  )}
                </div>
                {ef.rule && <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>{ef.rule}</div>}
                {ef.tradeOff && (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 600 }}>
                    {uiText(lang, "Trade-off:", "Đánh đổi:", "代价：")} {ef.tradeOff}
                  </div>
                )}
              </div>
            ))}
          </div>
        </>
      )}

      {model.setInfo !== null && (
        <>
          {divider()}
          <div data-testid="item-card-set-section" style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-delta-pos)" }}>
              {uiText(lang, "Set", "Bộ", "套装")}: {model.setInfo.name} ({model.setInfo.worn}/{model.setInfo.total})
            </strong>
            {model.setInfo.pieces.length > 0 && (
              <div data-testid="item-set-pieces" style={{ display: "flex", flexDirection: "column", gap: 1 }}>
                {model.setInfo.pieces.map((p) => (
                  <div key={p.id} style={{ fontSize: "var(--ttd-text-xs)", fontWeight: p.worn ? 700 : 400, color: p.worn ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)" }}>
                    {p.worn ? "✓" : "○"} {p.name}
                  </div>
                ))}
              </div>
            )}
            {model.setInfo.bonuses.length > 0 && (
              <div data-testid="item-set-bonuses" style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                {model.setInfo.bonuses.map((b, idx) => (
                  <div key={`${model.setInfo!.id}-b-${idx}`} style={{ fontSize: "var(--ttd-text-xs)", color: b.active ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>
                    <strong style={{ color: b.active ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)" }}>({b.pieces})</strong>{" "}
                    {b.lines.join(" · ")}
                    {b.effectName ? `${b.lines.length > 0 ? " · " : ""}${b.effectName}${b.effectRule ? `: ${b.effectRule}` : ""}` : ""}
                  </div>
                ))}
              </div>
            )}
            {model.setInfo.story && (
              <div data-testid="item-set-story" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                {model.setInfo.story}
              </div>
            )}
          </div>
        </>
      )}

      {model.notes.length > 0 && (
        <>
          {divider()}
          <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
            {model.notes.map((n, idx) => (
              <div key={`${item.id}-note-${idx}`} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{n}</div>
            ))}
          </div>
        </>
      )}

      {(model.provenance !== null || model.lore !== null) && (
        <>
          {divider()}
          <div data-testid="item-card-lore-section" style={{ display: "flex", flexDirection: "column", gap: 2 }}>
            {model.provenance !== null && (
              <strong data-testid="item-card-provenance" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                {model.provenance}
              </strong>
            )}
            {model.lore !== null && (
              <p data-testid="item-card-lore" style={{ margin: 0, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic", lineHeight: 1.4 }}>
                {model.lore}
              </p>
            )}
          </div>
        </>
      )}
    </div>
  );
}

/** Pinned BG3 bottom footer bar (kind · slot · weight on left, Spirit Stone valuation on right). */
export function ItemCardFooterBar({ model, compact = false }: { readonly model: RichItemCardModel; readonly compact?: boolean }) {
  return (
    <footer
      data-testid="item-card-footer"
      style={{
        display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8,
        padding: compact ? "4px 7px" : "6px 10px", backgroundColor: "var(--ttd-parchment-recess)",
        borderTop: "1px solid var(--ttd-brass-dim)",
        fontSize: compact ? "var(--ttd-text-xs)" : "var(--ttd-text-compact)",
        color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums",
      }}
    >
      <span style={{ color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
        {model.footerLeft}
      </span>
      <SpiritStoneAmount amount={model.footerRightLt} size={14} mode="icon" style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)" }} />
    </footer>
  );
}
