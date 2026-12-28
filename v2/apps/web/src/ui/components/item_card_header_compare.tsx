/**
 * BG3 Item Card Hero Header, Combat Compare Strip, Phù Bảo Pips & Natal Banner
 * split from `item_card_sections.tsx` (`<= 550` LOC).
 */

import type { CSSProperties, ReactNode } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { InlineSymbol } from "./InlineSymbol.js";
import { resolveElementIcon, resolveItemIcon } from "./asset_resolvers.js";
import { formatNum, humanizeSlug, uiText, type UiLang } from "./panel_styles.js";
import {
  formatNatalTenure,
  type FlagTone,
  type ItemCombatCompare,
  type RichItemCardModel,
} from "./item_card_model.js";

function flagPillStyle(tone: FlagTone): CSSProperties {
  const base: CSSProperties = {
    display: "inline-flex", alignItems: "center", padding: "1px 6px", borderRadius: 2,
    border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-el-chip-bg)",
    color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
    letterSpacing: "0.03em", textTransform: "uppercase", lineHeight: 1.3, whiteSpace: "nowrap",
  };
  switch (tone) {
    case "unique": return { ...base, borderColor: "var(--ttd-gold-underline)", color: "var(--ttd-gold-highlight)" };
    case "equipped": return { ...base, borderColor: "var(--ttd-jade)", color: "var(--ttd-delta-pos-wood)" };
    case "warn": return { ...base, borderColor: "var(--ttd-delta-neg-wood)", color: "var(--ttd-delta-neg-wood)" };
    case "bound": return { ...base, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-text)" };
    case "natal_active": return { ...base, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)" };
    case "natal_paused": return { ...base, borderColor: "var(--ttd-delta-neg-wood)", color: "var(--ttd-amber-wood)" };
    case "reserved": return { ...base, borderColor: "var(--ttd-amber-wood)", color: "var(--ttd-amber-wood)" };
    case "info": return { ...base, borderColor: "var(--ttd-qi-pill-fg)", color: "var(--ttd-qi-pill-fg)" };
    default: return base;
  }
}

export interface ItemCardHeroHeaderProps {
  readonly item: ItemCardDto;
  readonly model: RichItemCardModel;
  readonly lang: UiLang;
  readonly compact?: boolean;
  readonly colorblind?: boolean;
  readonly rightExtra?: ReactNode;
}

/** Dark rosewood rarity-washed BG3 hero banner with double-trim border (`rarity >= 4` / unique), rarity star & hero stats. */
export function ItemCardHeroHeader({
  item, model, lang, compact = false, colorblind = false, rightExtra,
}: ItemCardHeroHeaderProps) {
  const tplKey = (item.template_id ?? "").trim();
  const iconKey = tplKey.length > 0 && !/^(?:i\d+|lot_)/i.test(tplKey) ? tplKey : item.name || item.id;
  const iconUrl = resolveItemIcon(iconKey, item.kind, item.element, item.rarity);
  const elemIcon = item.element !== null ? resolveElementIcon(item.element, colorblind) : null;
  const iconBoxPx = compact ? 56 : 72;
  const imgPx = compact ? 48 : 64;
  const washedBg = `color-mix(in srgb, var(--ttd-lacquer-header) 87%, ${model.rarityBorderVar})`;
  const titleColor = `color-mix(in srgb, ${model.rarityBorderVar} 55%, var(--ttd-gold-tab))`;

  const innerContent = (
    <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: compact ? 8 : 10 }}>
      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: compact ? 2 : 4 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 5, minWidth: 0 }}>
          {model.showRarityStar && (
            <InlineSymbol id="sym_rarity_star" size={compact ? 14 : 16} colorblind={colorblind} testId={`item-rarity-star-${item.id}`} />
          )}
          <h3
            data-testid={`item-hero-title-${item.id}`}
            style={{
              margin: 0, fontFamily: "var(--ttd-font-heading)",
              fontSize: compact ? "var(--ttd-text-body)" : "var(--ttd-text-large)",
              fontWeight: 700, lineHeight: 1.15, wordBreak: "break-word", color: titleColor,
            }}
          >
            {item.name}
          </h3>
        </div>
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)", opacity: 0.9 }}>
          {model.subtitle}
        </div>
        {model.flags.length > 0 && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4, paddingTop: 2 }}>
            {model.flags.map((flag, idx) => (
              <span
                key={`${item.id}-flag-${idx}`}
                data-testid={flag.label.toLowerCase().includes("planted") ? `item-badge-planted-${item.id}` : undefined}
                style={flagPillStyle(flag.tone)}
              >
                {flag.label}
              </span>
            ))}
          </div>
        )}
        {(model.heroStats.length > 0 || model.isJewelleryFocus) && (
          <div
            data-testid={`item-hero-stats-${item.id}`}
            style={{
              display: "flex", flexDirection: "column", gap: 2, marginTop: 3, paddingTop: 4,
              borderTop: `1px solid color-mix(in srgb, ${model.rarityBorderVar} 45%, transparent)`,
            }}
          >
            {model.isJewelleryFocus ? (
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontStyle: "italic" }}>
                {uiText(lang, "Jewellery · Modifier Focus", "Trang sức · Chuyên dòng thuộc tính", "饰品 · 词条专精")}
              </span>
            ) : (
              model.heroStats.map((hs, idx) => (
                <div key={`${item.id}-hs-${idx}`} style={{ display: "inline-flex", alignItems: "baseline", gap: 5, flexWrap: "wrap", fontVariantNumeric: "tabular-nums" }}>
                  {hs.symbolId && <InlineSymbol id={hs.symbolId} size={compact ? 14 : 16} colorblind={colorblind} />}
                  <strong style={{ fontSize: compact ? "var(--ttd-text-body)" : "var(--ttd-text-large)", color: "var(--ttd-gold-tab)" }}>
                    {hs.value}
                  </strong>
                  <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-brass-bright)", textTransform: "uppercase" }}>
                    {hs.label}
                  </span>
                  {hs.detail && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>({hs.detail})</span>}
                </div>
              ))
            )}
          </div>
        )}
      </div>

      <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-end", gap: 4, flexShrink: 0 }}>
        {rightExtra}
        <div
          style={{
            position: "relative", width: iconBoxPx, height: iconBoxPx, borderRadius: 2,
            border: `2px solid ${model.rarityBorderVar}`, backgroundColor: "var(--ttd-lacquer-deep)",
            display: "inline-flex", alignItems: "center", justifyContent: "center", overflow: "hidden",
          }}
        >
          <img src={iconUrl} alt={item.name} width={imgPx} height={imgPx} decoding="sync" style={{ width: imgPx, height: imgPx, objectFit: "contain", display: "block" }} />
          {elemIcon !== null && (
            <img src={elemIcon} alt="" aria-hidden="true" width={compact ? 15 : 18} height={compact ? 15 : 18} decoding="sync" style={{ position: "absolute", right: 2, bottom: 2, objectFit: "contain" }} />
          )}
        </div>
      </div>
    </div>
  );

  if (model.doubleTrim) {
    return (
      <div
        data-testid={`item-hero-header-${item.id}`}
        data-double-trim="true"
        style={{
          padding: 2, borderRadius: 3, backgroundColor: washedBg,
          border: `${model.isMythic ? 3 : 2}px solid color-mix(in srgb, ${model.rarityBorderVar} 68%, var(--ttd-brass-bright))`,
        }}
      >
        <div style={{ padding: compact ? "6px 7px" : "8px 10px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: washedBg, color: "var(--ttd-gold-tab)" }}>
          {innerContent}
        </div>
      </div>
    );
  }
  return (
    <div
      data-testid={`item-hero-header-${item.id}`}
      data-double-trim="false"
      style={{ padding: compact ? "6px 7px" : "8px 10px", borderRadius: 3, border: `2px solid ${model.rarityBorderVar}`, backgroundColor: washedBg, color: "var(--ttd-gold-tab)" }}
    >
      {innerContent}
    </div>
  );
}

/** v1 `build_compare` combat delta strip (`ATK`, `DEF`, `Δ Power`, `before → after`, `matched_art_count`). */
export function ItemCardCompareStrip({
  compare, lang, compact = false, colorblind = false,
}: {
  readonly compare: ItemCombatCompare; readonly lang: UiLang; readonly compact?: boolean; readonly colorblind?: boolean;
}) {
  const dpSign = compare.deltaPower > 1e-4 ? `+${formatNum(compare.deltaPower, 1, lang)}` : compare.deltaPower < -1e-4 ? `-${formatNum(Math.abs(compare.deltaPower), 1, lang)}` : "±0";
  const dpTone = compare.deltaPower > 1e-4 ? "pos" : compare.deltaPower < -1e-4 ? "neg" : "neutral";
  const artTone = compare.matchedArtCount > 0 ? "pos" : compare.rawModifiersMine > 0 ? "neg" : "neutral";

  const pillColors = (tone: "pos" | "neg" | "neutral"): CSSProperties => ({
    display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 6px", borderRadius: 2,
    fontSize: "var(--ttd-text-xs)", fontWeight: 700, fontVariantNumeric: "tabular-nums",
    border: `1px solid ${tone === "pos" ? "var(--ttd-delta-pos)" : tone === "neg" ? "var(--ttd-delta-neg)" : "var(--ttd-parchment-border)"}`,
    backgroundColor: tone === "pos" ? "var(--ttd-delta-pos-bg)" : tone === "neg" ? "var(--ttd-delta-bad-bg)" : "var(--ttd-parchment-well)",
    color: tone === "pos" ? "var(--ttd-delta-pos)" : tone === "neg" ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)",
  });

  const artText =
    compare.matchedArtCount <= 0
      ? uiText(lang, "0 active arts matched", "0 pháp thuật khớp", "匹配0门术法")
      : compare.matchedArtCount === 1
        ? uiText(lang, "Matches 1 active art", "Khớp 1 pháp thuật", "匹配1门术法")
        : uiText(lang, `Matches ${compare.matchedArtCount} active arts`, `Khớp ${compare.matchedArtCount} pháp thuật`, `匹配${compare.matchedArtCount}门术法`);

  return (
    <div
      data-testid="item-card-compare-strip"
      style={{
        display: "flex", flexDirection: "column", gap: compact ? 3 : 4,
        padding: compact ? "4px 6px" : "6px 8px", borderRadius: 2,
        border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)",
      }}
    >
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 600 }}>
        {uiText(lang, "vs Equipped", "So với đang mặc", "对比已装备")}
        {compare.againstSlot ? ` (${humanizeSlug(compare.againstSlot)})` : ""}: {compare.againstName}
      </div>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
        <span data-testid="compare-matched-arts-badge" style={pillColors(artTone)}>
          <InlineSymbol id={compare.matchedArtCount > 0 ? "sym_check_ok" : "status_warn"} size={14} colorblind={colorblind} />
          {artText}
          {compare.equippedMatchedArtCount !== compare.matchedArtCount ? ` (vs ${compare.equippedMatchedArtCount})` : ""}
        </span>
        <span data-testid="compare-delta-power-badge" style={pillColors(dpTone)}>
          <InlineSymbol id="rating" size={14} colorblind={colorblind} />
          {uiText(lang, "Δ Power", "Δ Chiến lực", "Δ 战力")} {dpSign}
          {(compare.beforePower > 0 || compare.afterPower > 0) &&
            ` (${formatNum(compare.beforePower, 0, lang)} → ${formatNum(compare.afterPower, 0, lang)})`}
        </span>
      </div>
      {compare.rows.length > 0 && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: compact ? 8 : 12, fontVariantNumeric: "tabular-nums" }}>
          {compare.rows.map((r) => {
            const color = r.direction === "up" ? "var(--ttd-delta-pos)" : r.direction === "down" ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)";
            const badge = r.direction === "up" ? `▲ +${formatNum(r.delta, 1, lang)}${r.unit}` : r.direction === "down" ? `▼ -${formatNum(Math.abs(r.delta), 1, lang)}${r.unit}` : "=";
            return (
              <span key={r.key} data-testid={`compare-row-${r.key}`} style={{ display: "inline-flex", alignItems: "center", gap: 3, fontSize: "var(--ttd-text-compact)", fontWeight: r.direction !== "eq" ? 700 : 500, color }}>
                {r.symbolId && <InlineSymbol id={r.symbolId} size={14} colorblind={colorblind} />}
                <span>{r.label} {formatNum(r.mine, 1, lang)}{r.unit} {badge}</span>
              </span>
            );
          })}
        </div>
      )}
    </div>
  );
}

/** Phù Bảo charge pips row (`● ● ○ X/Y`), role badge, and resale cap note (`item_card_view.gd:1165-1255`). */
export function ItemCardPhuBaoBlock({ model, lang, compact = false }: { readonly model: RichItemCardModel; readonly lang: UiLang; readonly compact?: boolean }) {
  if (model.talismanRoleBadge === null && model.phuBao === null) return null;
  return (
    <div data-testid="item-card-phu-bao-block" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
      {model.talismanRoleBadge !== null && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
          <span
            data-testid="item-talisman-role-badge"
            style={{
              display: "inline-flex", alignItems: "center", padding: "2px 7px", borderRadius: 2,
              border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-bg)",
              color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)", fontWeight: 600,
            }}
          >
            {model.talismanRoleBadge}
          </span>
        </div>
      )}
      {model.phuBao !== null && (
        <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
          <div data-testid="item-phu-bao-pips-row" style={{ display: "inline-flex", alignItems: "center", gap: compact ? 5 : 7, fontVariantNumeric: "tabular-nums" }}>
            <span data-testid="item-phu-bao-pips-glyphs" style={{ fontSize: compact ? "var(--ttd-text-small)" : "var(--ttd-text-body)", color: model.phuBao.charges > 0 ? "var(--ttd-ink-gilt)" : "var(--ttd-delta-neg)", letterSpacing: "0.08em" }}>
              {model.phuBao.pipsGlyphs}
            </span>
            <strong data-testid="item-phu-bao-pips-count" style={{ fontSize: compact ? "var(--ttd-text-compact)" : "var(--ttd-text-small)", color: model.phuBao.charges > 0 ? "var(--ttd-ink-dark)" : "var(--ttd-delta-neg)" }}>
              {model.phuBao.charges}/{model.phuBao.maxCharges}
            </strong>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "charges", "lượt", "次充能")}</span>
          </div>
          <div data-testid="item-phu-bao-resale-cap" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {model.phuBao.resaleCapNote}
          </div>
        </div>
      )}
    </div>
  );
}

/** Natal Treasure nurture & bond status banner (`inventory_window.gd:1098-1115`). */
export function ItemCardNatalBanner({ model, lang }: { readonly model: RichItemCardModel; readonly lang: UiLang }) {
  if (model.natal === null) return null;
  const { seasons, bonusPct, paused } = model.natal;
  return (
    <div
      data-testid="item-natal-bond-banner"
      style={{
        display: "flex", alignItems: "center", flexWrap: "wrap", gap: 5, padding: "4px 8px", borderRadius: 2,
        border: `1px solid ${paused ? "var(--ttd-delta-neg)" : "var(--ttd-brass-bright)"}`,
        backgroundColor: "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)",
      }}
    >
      <InlineSymbol id="badge_star_dao" size={14} />
      <strong style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Natal Treasure", "Bản Mệnh Pháp Bảo", "本命法宝")}</strong>
      <span>· {formatNatalTenure(seasons, lang)} ·</span>
      <strong style={{ color: "var(--ttd-delta-pos)" }}>+{formatNum(bonusPct, 1, lang)}% ATK/DEF</strong>
      <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: paused ? "var(--ttd-delta-neg)" : "var(--ttd-delta-pos)" }}>
        ({paused ? uiText(lang, "Paused — unslotted", "Tạm dừng — chưa đeo", "暂停 — 未装备") : uiText(lang, "Active", "Đang nuôi", "温养中")})
      </span>
    </div>
  );
}
