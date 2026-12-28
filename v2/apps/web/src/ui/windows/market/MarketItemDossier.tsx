/**
 * Rich item dossier wrapper combining `<ItemCardView>` with Element + Root Match,
 * Affixes, Granted Arts, Equipped Comparison, Lore, and Elixir-Cap Note.
 *
 * Strictly zero raw `#hex` literals and zero edits to `ItemCardView.tsx`.
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import { ItemCardView } from "../../components/ItemCardView.js";
import { PILL_BADGE_STYLE, formatLt, humanizeSlug, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trMarket } from "./market_helpers.js";
import type { EquippedComparisonResult, MarketDisruptionSummary } from "./market_parity_helpers.js";

/** Renders v1 `ChronicShortageBanner` and `WarSeveredLinksBanner` with hover tooltips. */
export function MarketDisruptionBanners({
  disruptions,
  lang,
}: {
  readonly disruptions: MarketDisruptionSummary;
  readonly lang: UiLang;
}) {
  if (!disruptions.hasChronic && disruptions.warSeveredCount <= 0) return null;

  const chronicLabel =
    disruptions.chronicClasses.length > 0
      ? trMarket(
          lang,
          `Chronic shortage: ${disruptions.chronicClasses.map(humanizeSlug).join(", ")} — persistent multi-season deficit elevating local prices.`,
          `Thiếu hụt kéo dài: ${disruptions.chronicClasses.map(humanizeSlug).join(", ")} — nguồn cung hụt liên tiếp khiến giá tăng cao.`,
          `长期紧缺：${disruptions.chronicClasses.map(humanizeSlug).join("、")}——多季供应不足推高本地价格。`,
        )
      : trMarket(
          lang,
          "Chronic shortage active in this market — persistent multi-season deficit elevating prices.",
          "Thiếu hụt kéo dài đang diễn ra tại phường thị này — giá vật phẩm tăng cao.",
          "本坊市正处于长期紧缺状态——多季缺货推高物价。",
        );
  const warLabel =
    disruptions.warSeveredPartners.length > 0
      ? trMarket(
          lang,
          `War-severed trade links (${disruptions.warSeveredCount}): ${disruptions.warSeveredPartners.join(", ")} — cross-border caravans halted by active war.`,
          `Tuyến thương mại bị cắt do chiến tranh (${disruptions.warSeveredCount}): ${disruptions.warSeveredPartners.join(", ")} — thương đoàn xuyên vùng đình trệ.`,
          `战乱断绝商路 (${disruptions.warSeveredCount})：${disruptions.warSeveredPartners.join("、")}——跨境商队因战事中断。`,
        )
      : trMarket(
          lang,
          `War-severed trade links (${disruptions.warSeveredCount}) — cross-border supply routes cut by active war.`,
          `Tuyến thương mại bị cắt do chiến tranh (${disruptions.warSeveredCount}) — đường tiếp tế xuyên vùng bị gián đoạn.`,
          `战乱断绝商路 (${disruptions.warSeveredCount})——跨境补给商路受战事阻断。`,
        );

  const chronicTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:market:chronic_shortage",
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:market:chronic_shortage",
      trMarket(lang, "Chronic Shortage", "Thiếu hụt kéo dài", "长期紧缺"),
      chronicLabel,
    ),
  });
  const warTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:market:war_severed",
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:market:war_severed",
      trMarket(lang, "War-Severed Trade Links", "Tuyến thương mại bị cắt", "战乱断绝商路"),
      warLabel,
    ),
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 5 }} data-testid="market-disruption-banners">
      {disruptions.hasChronic && (
        <div
          {...chronicTip}
          tabIndex={0}
          role="status"
          data-testid="market-chronic-shortage-banner"
          style={{
            padding: "6px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-delta-warn)",
            backgroundColor: "var(--ttd-parchment-well)",
            color: "var(--ttd-delta-warn)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 600,
          }}
        >
          {chronicLabel}
        </div>
      )}
      {disruptions.warSeveredCount > 0 && (
        <div
          {...warTip}
          tabIndex={0}
          role="status"
          data-testid="market-war-severed-banner"
          style={{
            padding: "6px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-delta-neg)",
            backgroundColor: "var(--ttd-delta-bad-bg)",
            color: "var(--ttd-delta-neg)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 600,
          }}
        >
          {warLabel}
        </div>
      )}
    </div>
  );
}

export interface MarketItemDossierProps {
  readonly itemCard: ItemCardDto;
  readonly element?: string | null;
  readonly rootMatch?: boolean | null;
  readonly affixes?: readonly string[];
  readonly grantedArts?: readonly string[];
  readonly comparison?: EquippedComparisonResult | null;
  readonly lore?: string | null;
  readonly elixirCapNote?: string | null;
  readonly lang: UiLang;
}

/** Renders `<ItemCardView>` alongside Element/Root match, Affixes, Granted Arts & Equipped comparison. */
export function MarketItemDossier({
  itemCard,
  element,
  rootMatch,
  affixes,
  grantedArts,
  comparison,
  lore,
  elixirCapNote,
  lang,
}: MarketItemDossierProps) {
  const effectiveElement = element ?? itemCard.element;
  const hasAffixes = affixes !== undefined && affixes.length > 0;
  const hasArts = grantedArts !== undefined && grantedArts.length > 0;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="market-item-dossier">
      <ItemCardView item={itemCard} lang={lang} disableTooltip />

      {(effectiveElement !== null || rootMatch === true) && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid="market-dossier-element-row">
          {effectiveElement !== null && (
            <span
              style={{
                ...PILL_BADGE_STYLE,
                backgroundColor: "var(--ttd-parchment-well)",
                borderColor: "var(--ttd-brass-dim)",
                color: "var(--ttd-ink-dark)",
              }}
            >
              {trMarket(lang, "Element", "Ngũ hành", "五行")}: {humanizeSlug(effectiveElement)}
            </span>
          )}
          {rootMatch === true && (
            <span
              data-testid="market-dossier-root-match"
              style={{
                ...PILL_BADGE_STYLE,
                backgroundColor: "var(--ttd-delta-good-bg)",
                borderColor: "var(--ttd-delta-pos)",
                color: "var(--ttd-delta-pos)",
                fontWeight: 700,
              }}
            >
              {trMarket(lang, "Root Match", "Hợp Linh Căn", "契合灵根")}
            </span>
          )}
        </div>
      )}

      {hasAffixes && (
        <div
          data-testid="market-dossier-affixes"
          style={{
            padding: "5px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-ink-dark)",
            display: "flex",
            flexDirection: "column",
            gap: 2,
          }}
        >
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {trMarket(lang, "Affixes", "Thuộc tính", "词条")}
          </strong>
          {affixes.map((aff, i) => (
            <span key={`aff-${i}`}>• {aff}</span>
          ))}
        </div>
      )}

      {hasArts && (
        <div
          data-testid="market-dossier-granted-arts"
          style={{
            padding: "5px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-ink-dark)",
            display: "flex",
            flexDirection: "column",
            gap: 3,
          }}
        >
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {trMarket(lang, "Granted Arts", "Chiêu thức kèm", "附带神通")}
          </strong>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
            {grantedArts.map((art, i) => (
              <span
                key={`art-${i}`}
                style={{
                  ...PILL_BADGE_STYLE,
                  backgroundColor: "var(--ttd-lacquer-bg)",
                  borderColor: "var(--ttd-brass-dim)",
                  color: "var(--ttd-gold-text)",
                }}
              >
                {art}
              </span>
            ))}
          </div>
        </div>
      )}

      {comparison !== null && comparison !== undefined && (
        <div
          data-testid="market-dossier-equipped-compare"
          style={{
            padding: "6px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-dim)",
            backgroundColor: "var(--ttd-parchment-well)",
            fontSize: "var(--ttd-text-xs)",
            fontVariantNumeric: "tabular-nums",
            display: "flex",
            flexDirection: "column",
            gap: 2,
          }}
        >
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {trMarket(lang, "Compared to Equipped", "So với trang bị đang dùng", "对比已装备")}: {comparison.equippedName}
          </strong>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}>
            <span style={{ color: comparison.gradeDelta >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)", fontWeight: 700 }}>
              {trMarket(lang, "Tier", "Bậc", "品阶")}: {comparison.gradeDelta >= 0 ? `+${comparison.gradeDelta}` : comparison.gradeDelta}
            </span>
            <span style={{ color: comparison.valueDeltaLt >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)", fontWeight: 700 }}>
              {trMarket(lang, "Value", "Giá trị", "价值")}: {comparison.valueDeltaLt >= 0 ? "+" : ""}
              {formatLt(comparison.valueDeltaLt, lang)}
            </span>
            {comparison.deltaPowerPct !== null && (
              <span
                style={{
                  color: comparison.deltaPowerPct >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                  fontWeight: 700,
                }}
              >
                {comparison.deltaPowerPct >= 0 ? `▲ +${comparison.deltaPowerPct}%` : `▼ ${comparison.deltaPowerPct}%`}
              </span>
            )}
          </div>
        </div>
      )}

      {elixirCapNote !== undefined && elixirCapNote !== null && elixirCapNote.trim().length > 0 && (
        <div
          data-testid="market-dossier-elixir-cap"
          style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 600, color: "var(--ttd-delta-warn)" }}
        >
          {elixirCapNote}
        </div>
      )}

      {lore !== undefined && lore !== null && lore.trim().length > 0 && (
        <div
          data-testid="market-dossier-lore"
          style={{ fontSize: "var(--ttd-text-xs)", fontStyle: "italic", color: "var(--ttd-ink-muted)", lineHeight: 1.35 }}
        >
          {lore}
        </div>
      )}
    </div>
  );
}
