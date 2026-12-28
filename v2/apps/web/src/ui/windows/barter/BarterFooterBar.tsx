/**
 * Re-exports dual-column `BarterTier1Pane` and renders the rich `BarterSelectedInspector`
 * with embedded `<ItemCardView>`, equipped comparison, `▲ +Δ% Power · Set X/Y` & `Fit · wtp_mult×`
 * pills, and `Ctrl+C` copyable breakdown (`barter_window.gd:1490-1636`, Wave 25b parity).
 *
 * Strictly zero raw `#hex` literals.
 */

import { useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { ItemCardView } from "../../components/ItemCardView.js";
import {
  PILL_BADGE_STYLE,
  SpiritStoneAmount,
  formatLt,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { computeEquippedComparison } from "../market/market_parity_helpers.js";
import { buildBarterItemCard, type ExtendedBarterItemDto } from "./barter_appraisal.js";
import { BarterTier1Pane, type BarterTier1CommitPayload, type BarterTier1PaneProps } from "./BarterTier1Pane.js";

export { BarterTier1Pane, type BarterTier1CommitPayload, type BarterTier1PaneProps };

export interface BarterSelectedInspectorProps {
  readonly item: ExtendedBarterItemDto | null;
  readonly sideLabel: string;
  readonly equippedItems?: readonly ItemCardDto[];
  readonly lang: UiLang;
}

function formatFitBadge(fit: string, lang: UiLang): string {
  const norm = fit.trim().toLowerCase();
  if (norm === "usable_fit") return uiText(lang, "Usable Fit", "Hợp dùng", "适用");
  if (norm === "collector") return uiText(lang, "Collector", "Sưu tầm", "收藏");
  if (norm === "fodder") return uiText(lang, "Fodder", "Phụ liệu", "材料");
  return humanizeSlug(fit);
}

/** Rich Selected Item Inspector with `<ItemCardView>`, equipped comparison, pills & `Ctrl+C` copy. */
export function BarterSelectedInspector({
  item,
  sideLabel,
  equippedItems = [],
  lang,
}: BarterSelectedInspectorProps) {
  const [copied, setCopied] = useState(false);

  if (item === null) return null;

  const itemCard = buildBarterItemCard(item);
  const comparison = computeEquippedComparison(itemCard, equippedItems);
  const deltaPowerPct =
    typeof item.delta_power_pct === "number" && Number.isFinite(item.delta_power_pct)
      ? item.delta_power_pct
      : (comparison?.deltaPowerPct ?? null);
  const setProgress = item.set_progress?.trim() ?? "";
  const matchedArts = item.matched_arts_count ?? 0;

  const pwrParts: string[] = [];
  if (deltaPowerPct !== null && Math.abs(deltaPowerPct) >= 0.05) {
    pwrParts.push(`${deltaPowerPct > 0 ? "▲ +" : "▼ "}${deltaPowerPct.toFixed(1)}% ${uiText(lang, "Power", "Chiến lực", "战力")}`);
  }
  if (setProgress.length > 0) pwrParts.push(`${uiText(lang, "Set", "Bộ", "套装")} ${setProgress}`);
  if (pwrParts.length === 0 && matchedArts > 0) pwrParts.push(`${matchedArts} ${uiText(lang, "Arts", "Công pháp", "神通")}`);

  const fitCode = item.stage1_fit?.trim() ?? "";
  const wtpVal = item.wtp_mult ?? item.ask_mult ?? null;
  const fitText = [
    fitCode.length > 0 ? formatFitBadge(fitCode, lang) : "",
    typeof wtpVal === "number" && Number.isFinite(wtpVal) ? `${wtpVal.toFixed(2)}×` : "",
  ]
    .filter((s) => s.length > 0)
    .join(" · ");

  const copySummary = [
    `${item.name} (${sideLabel} · ${humanizeSlug(item.category)})`,
    `${uiText(lang, "Appraised", "Định giá", "估价")}: ${Math.round(item.value_lt)} LT`,
    ...(pwrParts.length > 0 ? [pwrParts.join(" · ")] : []),
    ...(fitText.length > 0 ? [`Fit: ${fitText}`] : []),
    ...(comparison !== null ? [`vs Equipped ${comparison.equippedName}: ${comparison.valueDeltaLt >= 0 ? "+" : ""}${comparison.valueDeltaLt} LT`] : []),
  ].join("\n");

  const copyBreakdown = (): void => {
    if (typeof navigator !== "undefined" && navigator.clipboard?.writeText) {
      void navigator.clipboard.writeText(copySummary).then(() => setCopied(true)).catch(() => {});
    } else {
      setCopied(true);
    }
  };

  return (
    <section
      className="ttd-v1-inset"
      tabIndex={0}
      data-testid="barter-selected-inspector"
      onKeyDown={(ev) => {
        if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "c") {
          ev.preventDefault();
          copyBreakdown();
        }
      }}
      style={{ display: "flex", flexDirection: "column", gap: 7, padding: "9px 11px" }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
          <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, `Item Comparison & Dossier — ${item.name}`, `So Sánh & Chi Tiết — ${item.name}`, `物品对比与详情——${item.name}`)}
        </div>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-small)", fontVariantNumeric: "tabular-nums" }}>
          <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{sideLabel} ·</span>
          <SpiritStoneAmount amount={Math.round(item.value_lt)} size={14} style={{ fontWeight: 700 }} />
          <button
            type="button"
            className="ttd-tooltip-link"
            data-testid="btn-barter-inspector-copy"
            style={{ fontSize: "var(--ttd-text-xs)", padding: 0 }}
            onClick={copyBreakdown}
          >
            {copied ? uiText(lang, "Copied!", "Đã chép!", "已复制！") : uiText(lang, "Copy (Ctrl+C)", "Chép (Ctrl+C)", "复制 (Ctrl+C)")}
          </button>
        </div>
      </div>

      <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.85 }} />

      {(pwrParts.length > 0 || fitText.length > 0) && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          {pwrParts.length > 0 && (
            <span
              data-testid="barter-inspector-power-pill"
              style={{
                ...PILL_BADGE_STYLE,
                backgroundColor: (deltaPowerPct ?? 0) >= 0 ? "var(--ttd-delta-good-bg)" : "var(--ttd-delta-bad-bg)",
                borderColor: (deltaPowerPct ?? 0) >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                color: (deltaPowerPct ?? 0) >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                fontWeight: 700,
              }}
            >
              {pwrParts.join(" · ")}
            </span>
          )}
          {fitText.length > 0 && (
            <span
              data-testid="barter-inspector-fit-pill"
              style={{
                ...PILL_BADGE_STYLE,
                backgroundColor: fitCode === "usable_fit" ? "var(--ttd-delta-good-bg)" : "var(--ttd-parchment-well)",
                borderColor: fitCode === "usable_fit" ? "var(--ttd-delta-pos)" : "var(--ttd-brass-dim)",
                color: fitCode === "usable_fit" ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)",
                fontWeight: 700,
              }}
            >
              {fitText}
            </span>
          )}
        </div>
      )}

      {comparison !== null && (
        <div
          data-testid="barter-inspector-equipped-compare"
          style={{
            padding: "5px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-dim)",
            backgroundColor: "var(--ttd-parchment-well)",
            fontSize: "var(--ttd-text-xs)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          <strong>{uiText(lang, "Compared to Equipped", "So với trang bị đang dùng", "对比已装备")}: {comparison.equippedName}</strong>{" "}
          <span style={{ color: comparison.valueDeltaLt >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)", fontWeight: 700 }}>
            ({comparison.valueDeltaLt >= 0 ? "+" : ""}{formatLt(comparison.valueDeltaLt, lang)}
            {comparison.deltaPowerPct !== null ? ` · ${comparison.deltaPowerPct >= 0 ? "+" : ""}${comparison.deltaPowerPct}%` : ""})
          </span>
        </div>
      )}

      <ItemCardView item={itemCard} lang={lang} disableTooltip />
    </section>
  );
}
