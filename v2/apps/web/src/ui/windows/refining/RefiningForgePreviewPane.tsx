/**
 * Right-column R4 Live Preview + pinned R5 Commit Bar for the Artifact Refining
 * `Forge` workbench (`V10` R-03..R-06).
 *
 * Displays selected base shape metadata from read-only `items_artifacts.json`, real
 * DTO kiln fee & success rate gauge, honest `DTO-GAP` notices for Grade Odds / Affix
 * Bias, inscription & variant selectors, and the single pinned R5 commit bar.
 */

import type { ReactNode } from "react";
import type { ItemCardDto, RefiningRecipeDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  REFINING_SOCKET_STYLE,
  formatRefiningBaseName,
  resolveRecipeIcon,
  type ArtifactBaseMeta,
} from "./refining_helpers.js";
import { computeTierScaledForgePreview } from "./refining_logic.js";

export interface RefiningForgePreviewPaneProps {
  readonly activeRecipe: RefiningRecipeDto | null;
  readonly selectedBase: string;
  readonly selectedTier: number;
  readonly baseMeta: ArtifactBaseMeta | null;
  readonly playerBalance: number;
  readonly selectedMaterialsCount: number;
  readonly variantControlSlot?: ReactNode;
  readonly onCustomNameCommit: (val: string) => void;
  readonly matchingScroll: ItemCardDto | null;
  readonly busyCmd: boolean;
  readonly onLearnMatchingScroll: (() => void) | null;
  readonly commitSlot: ReactNode;
  readonly lang: UiLang;
}

/** Renders the R4 Live Preview ledger and pinned R5 commit bar (55% right column). */
export function RefiningForgePreviewPane({
  activeRecipe,
  selectedBase,
  selectedTier,
  baseMeta,
  playerBalance,
  selectedMaterialsCount,
  variantControlSlot,
  onCustomNameCommit,
  matchingScroll,
  busyCmd,
  onLearnMatchingScroll,
  commitSlot,
  lang,
}: RefiningForgePreviewPaneProps) {
  const displayName = activeRecipe !== null ? activeRecipe.name : formatRefiningBaseName(selectedBase);
  const scaled = activeRecipe !== null
    ? computeTierScaledForgePreview(activeRecipe, selectedTier)
    : computeTierScaledForgePreview(
        { category: "forge", tier: selectedTier, kiln_fee_lt: 0, success_rate: 0.5 },
        selectedTier,
      );
  const displayTier = scaled.displayTier;
  const ratePct = activeRecipe !== null ? Math.max(0, Math.min(100, scaled.successRate * 100)) : null;
  const kilnFeeLt = scaled.kilnFeeLt;
  const affordable = playerBalance >= kilnFeeLt;
  const iconUrl = activeRecipe !== null
    ? resolveRecipeIcon(activeRecipe)
    : resolveRecipeIcon({ recipe_id: selectedBase, category: "forge", tier: selectedTier, name: displayName });

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 10,
        minWidth: 0,
        height: "100%",
      }}
      data-testid="refining-r4-preview"
    >
      <section style={{ ...PANEL_SECTION_STYLE, flex: 1 }}>
        <h3
          style={{
            margin: 0,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 700,
            textTransform: "uppercase",
            letterSpacing: "0.06em",
            color: "var(--ttd-ink-gilt)",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
          }}
        >
          <span>{uiText(lang, "Live Forge Preview", "Xem Trước Luyện Bảo", "炼器实时预览")}</span>
          <span style={PILL_BADGE_STYLE} data-testid="refining-preview-tier-badge">T{displayTier}</span>
        </h3>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 12,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
          }}
        >
          <div style={{ ...REFINING_SOCKET_STYLE, width: 54, height: 54, borderColor: "var(--ttd-brass-bright)" }}>
            <img src={iconUrl} alt={displayName} width={44} height={44} decoding="sync" style={{ objectFit: "contain" }} />
          </div>
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
            <strong style={{ fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}>
              {displayName}
            </strong>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {baseMeta !== null && baseMeta.roles.length > 0 && (
                <span>{baseMeta.roles.map(humanizeSlug).join(" · ")}</span>
              )}
              {baseMeta !== null && (
                <span>
                  ATK {formatNum(baseMeta.attack, 0)} · DEF {formatNum(baseMeta.defense, 0)} · Wt {formatNum(baseMeta.weight, 0)}
                </span>
              )}
            </div>
          </div>
          {matchingScroll !== null && onLearnMatchingScroll !== null && (
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busyCmd}
              onClick={onLearnMatchingScroll}
            >
              {uiText(lang, "Learn Scroll", "Học Đồ Phổ", "学习图谱")}
            </button>
          )}
        </div>

        <div
          style={{ display: "flex", flexDirection: "column", gap: 4 }}
          tabIndex={0}
          {...createTooltipTriggerProps({
            entityKey: "ui:refining:preview:odds",
            inlineFallback: buildInlineTooltip(
              "ui:refining:preview:odds",
              uiText(lang, "Estimated Success Rate", "Tỷ Lệ Thành Công Dự Tính", "预估成功率"),
              scaled.isScaledEstimate
                ? uiText(
                    lang,
                    `Tier-scaled estimate for T${displayTier} (difficulty ${scaled.difficulty}). Final odds adjust with Khí Đạo level, Kim/Hỏa purity, and furnace bonus.`,
                    `Ước tính theo bậc T${displayTier} (độ khó ${scaled.difficulty}). Tỷ lệ cuối phụ thuộc tạo nghệ Khí Đạo và hỏa lò.`,
                    `按 T${displayTier} 品阶（难度 ${scaled.difficulty}）估算，最终概率受器道造诣与地火炉加成影响。`,
                  )
                : uiText(
                    lang,
                    `Live base success estimate from the furnace (difficulty ${scaled.difficulty}).`,
                    `Tỷ lệ cơ bản từ lò rèn (độ khó ${scaled.difficulty}).`,
                    `炼炉实时基础成功率（难度 ${scaled.difficulty}）。`,
                  ),
            ),
          })}
        >
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-compact)" }}>
            <span style={SUBTLE_LABEL_STYLE}>
              {scaled.isScaledEstimate
                ? uiText(lang, `Success Chance (T${displayTier} est.)`, `Tỷ lệ thành công (ước T${displayTier})`, `成功率（T${displayTier}预估）`)
                : uiText(lang, "Success Chance", "Tỷ lệ thành công", "成功率")}
            </span>
            <strong
              data-testid="refining-preview-rate"
              style={{ color: ratePct !== null && ratePct >= 65 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)" }}
            >
              {ratePct !== null ? `${formatNum(ratePct, 1)}%` : uiText(lang, "Calculated on forge", "Tính khi khai lò", "开炉结算")}
            </strong>
          </div>
          <div className="ttd-kit-bar-trough" style={{ height: 14, minHeight: 14 }}>
            <div
              style={{
                height: "100%",
                width: `${(ratePct ?? 0).toFixed(1)}%`,
                backgroundColor:
                  ratePct !== null && ratePct >= 65
                    ? "var(--ttd-cult-bar-fill)"
                    : "var(--ttd-brass-bright)",
                borderRadius: 2,
              }}
            />
          </div>
        </div>

        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
            gap: 8,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Itemized Kiln Fee", "Phí khai lò", "开炉耗费")}</div>
            <div
              data-testid="refining-preview-fee"
              style={{ display: "inline-flex", alignItems: "center", gap: 4, fontWeight: 700, color: affordable ? "var(--ttd-ink-gilt)" : "var(--ttd-delta-neg)", marginTop: 2 }}
            >
              <SpiritStoneAmount amount={kilnFeeLt} mode="icon_unit" size={14} />
            </div>
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Slotted Structural Materials", "Nguyên liệu đã đặt", "已置入主材")}</div>
            <div style={{ fontWeight: 700, color: selectedMaterialsCount > 0 ? "var(--ttd-ink-dark)" : "var(--ttd-delta-neg)", marginTop: 2 }}>
              {selectedMaterialsCount} {uiText(lang, "unit(s)", "món", "件")}
            </div>
          </div>
        </div>

        <div
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
            gap: 8,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
          }}
          data-testid="refining-preview-breakdown-cards"
        >
          <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
            <strong style={{ color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
              {uiText(lang, "Structural Value Target", "Định mức Linh Tài", "主材估值基准")}
            </strong>
            <span style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
              {formatNum(scaled.structuralValueReq, 0)} {uiText(lang, "equiv. (T" + displayTier + ")", "điểm (T" + displayTier + ")", "基准（T" + displayTier + "）")}
            </span>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Exceeding target boosts grade odds.", "Vượt định mức tăng tỷ lệ thượng phẩm.", "超额投入可提升成器品阶。")}
            </span>
          </div>
          <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
            <strong style={{ color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
              {uiText(lang, "Fuel & Difficulty", "Hệ Số Lửa & Độ Khó", "炉耗倍率与难度")}
            </strong>
            <span style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
              {Math.round(scaled.fuelRate * 100)}% {uiText(lang, "fuel · Diff", "nhiên liệu · Khó", "炉耗 · 难度")} {scaled.difficulty}
            </span>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Earth Fire Furnace & Fire root lower fee.", "Địa Hỏa Lò và Hỏa căn giảm phí lửa.", "地火炉与火灵根可降低炉费。")}
            </span>
          </div>
        </div>

        <div
          style={{
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-ink-muted)",
            display: "flex",
            flexDirection: "column",
            gap: 4,
          }}
        >
          <strong style={{ color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.05em" }}>
            {uiText(lang, "Material Affinity & Affix Bias", "Ngũ Hành Tương Tính & Từ Điều", "材料亲和与词条倾向")}
          </strong>
          <span>
            {uiText(
              lang,
              "Final grade tier, critical masterwork chance, and elemental affix weights are computed by the furnace from your Khí Đạo mastery and slotted materials upon ignition.",
              "Phẩm cấp cuối, tỷ lệ tuyệt phẩm và trọng số từ điều ngũ hành được lò tính trực tiếp từ tạo nghệ Khí Đạo và nguyên liệu khi khai lò.",
              "成器品阶、绝品暴击及词条权重将于开炉时依器道造诣与所置主材实时结算。",
            )}
          </span>
        </div>

        <div style={FILTER_ROW_STYLE}>
          <UncontrolledTextInput
            id="refining-custom-name"
            className="ttd-input"
            ariaLabel={uiText(lang, "Custom inscription note", "Ghi chú khắc tên", "自定义铭文备注")}
            placeholder={uiText(lang, "Inscription note (optional)...", "Khắc hiệu (tùy chọn)...", "铭文备注（可选）...")}
            onCommit={onCustomNameCommit}
          />
          {variantControlSlot}
        </div>
      </section>

      <div
        style={{
          padding: "10px 12px",
          borderRadius: 2,
          border: "1.5px solid var(--ttd-brass-bright)",
          backgroundColor: "var(--ttd-parchment-card)",
          display: "flex",
          flexDirection: "column",
          gap: 6,
        }}
        data-testid="refining-r5-commit-bar"
      >
        {commitSlot}
      </div>
    </div>
  );
}
