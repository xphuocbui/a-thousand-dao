/**
 * Right-column R4 Live Preview + pinned R5 Commit Bar for the Artifact Refining
 * `Forge` workbench (`V10` R-03..R-06, audit #26, #27, #29).
 *
 * Displays base metadata, the server-quoted odds, 5-segment Grade Odds Bar (`Phàm` .. `Cực` with
 * cap marker), Khí Vận crit, Affix Weight Bias, Fuel & XP, and a Cancel-first pre-commit confirm.
 * Quotes assume exactly the required materials, and the pane says so (`T-048`).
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
import {
  GRADE_LABELS,
  computeAffixBiasWeights,
  deriveCrafterSnapshot,
  forgeCostIsMinimum,
  forgeCostLt,
  formatFacilityLabel,
  resolveForgeQuote,
  type CrafterStatsSnapshot,
  type ForgeConfirmCheck,
  type ForgeQuote,
} from "./refining_preview_logic.js";

export interface RefiningForgePreviewPaneProps {
  readonly activeRecipe: RefiningRecipeDto | null;
  readonly selectedBase: string;
  /** Server quote for the target; falls back to the recipe row's own quote when omitted. */
  readonly quote?: ForgeQuote;
  readonly baseMeta: ArtifactBaseMeta | null;
  readonly playerBalance: number;
  readonly selectedMaterialsCount: number;
  readonly selectedMaterialItems?: readonly ItemCardDto[];
  readonly materialRarityById?: ReadonlyMap<string, number>;
  readonly variantElem?: string;
  readonly isBoundMode?: boolean;
  readonly crafter?: CrafterStatsSnapshot;
  readonly confirmCheck?: ForgeConfirmCheck | null;
  readonly armedConfirm?: boolean;
  readonly onConfirmCommit?: () => void;
  readonly onCancelConfirm?: () => void;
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
  quote: quoteProp,
  baseMeta,
  playerBalance,
  selectedMaterialsCount,
  selectedMaterialItems = [],
  materialRarityById,
  variantElem = "",
  isBoundMode = false,
  crafter,
  confirmCheck = null,
  armedConfirm = false,
  onConfirmCommit,
  onCancelConfirm,
  variantControlSlot,
  onCustomNameCommit,
  matchingScroll,
  busyCmd,
  onLearnMatchingScroll,
  commitSlot,
  lang,
}: RefiningForgePreviewPaneProps) {
  const effectiveCrafter = crafter ?? deriveCrafterSnapshot(null);
  const displayName = activeRecipe !== null ? activeRecipe.name : formatRefiningBaseName(selectedBase);
  const quote = quoteProp ?? resolveForgeQuote({ recipe: activeRecipe, selectedTier: activeRecipe?.tier ?? 1, tierQuotes: [] });
  const { displayTier, zeroTier, gradeProbs, gradeCap, oddsPct } = quote;
  const capLabel = gradeCap !== null ? GRADE_LABELS[gradeCap] : undefined;
  const { critPct } = effectiveCrafter;
  const costLt = forgeCostLt(quote, isBoundMode);
  const costIsScaled = isBoundMode ? quote.personalIsScaled : quote.unboundIsScaled;
  const costIsMinimum = forgeCostIsMinimum(quote, selectedMaterialItems, materialRarityById);
  const costPrefix = costIsMinimum ? "≥ " : "";
  const balanceAfterLt = costLt !== null ? Math.floor(playerBalance) - costLt : null;
  const affordable = balanceAfterLt === null || balanceAfterLt >= 0;
  const facility = formatFacilityLabel(effectiveCrafter.facilityKind, effectiveCrafter.furnaceLevel || effectiveCrafter.sectHallLevel, lang);
  const facilityPts = effectiveCrafter.furnaceSuccessPts + effectiveCrafter.sectHallSuccessPts;

  const affixBias = computeAffixBiasWeights({
    selectedMaterials: selectedMaterialItems,
    variantElem,
    lang,
  });

  const iconUrl = activeRecipe !== null
    ? resolveRecipeIcon(activeRecipe)
    : resolveRecipeIcon({ recipe_id: selectedBase, category: "forge", tier: displayTier, name: displayName });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0, height: "100%" }} data-testid="refining-r4-preview">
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
          <span style={PILL_BADGE_STYLE} data-testid="refining-preview-tier-badge">T{zeroTier}</span>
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
          <div style={{ ...REFINING_SOCKET_STYLE, width: 50, height: 50, borderColor: "var(--ttd-brass-bright)" }}>
            <img src={iconUrl} alt={displayName} width={40} height={40} decoding="sync" style={{ objectFit: "contain" }} />
          </div>
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
            <strong style={{ fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}>{displayName}</strong>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {baseMeta !== null && baseMeta.roles.length > 0 && <span>{baseMeta.roles.map(humanizeSlug).join(" · ")}</span>}
              {baseMeta !== null && (
                <span>ATK {formatNum(baseMeta.attack, 0)} · DEF {formatNum(baseMeta.defense, 0)} · Wt {formatNum(baseMeta.weight, 0)}</span>
              )}
            </div>
          </div>
          {matchingScroll !== null && onLearnMatchingScroll !== null && (
            <button type="button" className="ttd-wood-btn" disabled={busyCmd} onClick={onLearnMatchingScroll}>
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
              uiText(
                lang,
                `Quoted for the required materials at ${facility} (+${formatNum(facilityPts, 0)}%). Khí Đạo Lv.${effectiveCrafter.skillLevel}, Metal ${effectiveCrafter.metalPurity}.`,
                `Tính theo đúng nguyên liệu yêu cầu tại ${facility} (+${formatNum(facilityPts, 0)}%). Khí Đạo C${effectiveCrafter.skillLevel}, Kim ${effectiveCrafter.metalPurity}.`,
                `按所需主材于${facility}计算（+${formatNum(facilityPts, 0)}%）。器道 ${effectiveCrafter.skillLevel}级，金 ${effectiveCrafter.metalPurity}。`,
              ),
            ),
          })}
        >
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-compact)" }}>
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Success Chance", "Tỷ lệ thành công", "成功率")} · {uiText(lang, "at required materials", "đúng nguyên liệu yêu cầu", "按所需主材")}</span>
            <strong
              data-testid="refining-preview-rate"
              style={{ color: oddsPct !== null && oddsPct >= 65 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)" }}
            >
              {oddsPct !== null ? `${formatNum(oddsPct, 1)}%` : "—"}
            </strong>
          </div>
          <div className="ttd-kit-bar-trough" style={{ height: 12, minHeight: 12 }}>
            <div
              style={{
                height: "100%",
                width: `${(oddsPct ?? 0).toFixed(1)}%`,
                backgroundColor: oddsPct !== null && oddsPct >= 65 ? "var(--ttd-cult-bar-fill)" : "var(--ttd-brass-bright)",
                borderRadius: 2,
              }}
            />
          </div>
        </div>

        {/* Server-quoted grade distribution, cap marker & Khí Vận crit; named artifacts have a fixed grade. */}
        {gradeProbs !== null && <div
          data-testid="refining-grade-odds-section"
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 5,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }}>
            <strong style={{ color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.05em" }}>
              {uiText(lang, "Grade Odds Bar", "Tỷ Lệ Phẩm Cấp", "品阶概率分布")}
            </strong>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Cap", "Trần", "上限")}: <strong>{capLabel !== undefined ? uiText(lang, capLabel.en, capLabel.vi, capLabel.zh) : "—"}</strong>
              {effectiveCrafter.hasForgeScarred ? ` · ${uiText(lang, "Forge-Scarred", "Thương Lò", "伤炉")}` : ""}
            </span>
          </div>

          <div
            data-testid="refining-grade-odds-bar"
            style={{
              display: "flex",
              alignItems: "stretch",
              gap: 1,
              height: 20,
              padding: 2,
              borderRadius: 2,
              border: "2px solid var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-ink-dark)",
            }}
          >
            {GRADE_LABELS.map((g, idx) => {
              const prob = gradeProbs[idx] ?? 0;
              const pct = prob * 100;
              const showMarker = idx === gradeCap && gradeCap < 4;
              return (
                <div key={g.idx} style={{ display: "contents" }}>
                  {prob > 0.0005 && (
                    <div
                      data-testid={`refining-grade-seg-${idx}`}
                      tabIndex={0}
                      style={{
                        flexGrow: Math.max(0.01, prob),
                        flexBasis: 0,
                        minWidth: 4,
                        backgroundColor: g.barColorVar,
                        borderRadius: 1,
                        cursor: "help",
                      }}
                      {...createTooltipTriggerProps({
                        entityKey: `ui:refining:grade:${idx}`,
                        inlineFallback: buildInlineTooltip(
                          `ui:refining:grade:${idx}`,
                          uiText(lang, g.en, g.vi, g.zh),
                          uiText(lang, `${pct.toFixed(1)}% chance to roll this grade.`, `${pct.toFixed(1)}% cơ hội ra phẩm cấp này.`, `出现该品阶概率为 ${pct.toFixed(1)}%。`),
                        ),
                      })}
                    />
                  )}
                  {showMarker && (
                    <div
                      data-testid="refining-grade-cap-marker"
                      tabIndex={0}
                      style={{ width: 3, backgroundColor: "var(--ttd-bone)", flexShrink: 0, cursor: "help" }}
                      {...createTooltipTriggerProps({
                        entityKey: "ui:refining:grade:cap",
                        inlineFallback: buildInlineTooltip(
                          "ui:refining:grade:cap",
                          uiText(lang, "Grade Cap Marker", "Mốc Trần Phẩm Cấp", "品阶上限标记"),
                          uiText(lang, `Capped at ${g.en}. Raise Khí Đạo or slot rarer materials to lift the cap.`, `Chạm trần tại ${g.vi}. Nâng Khí Đạo hoặc dùng nguyên liệu hiếm hơn để nâng trần.`, `当前上限为${g.zh}。提升器道或使用更稀有的主材可提高上限。`),
                        ),
                      })}
                    />
                  )}
                </div>
              );
            })}
          </div>

          <div style={{ display: "flex", flexWrap: "wrap", gap: 8, fontSize: "var(--ttd-text-xs)" }} data-testid="refining-grade-odds-legend">
            {GRADE_LABELS.map((g, idx) => {
              const pct = (gradeProbs[idx] ?? 0) * 100;
              return (
                <span key={g.idx} style={{ color: g.textColorVar, fontWeight: idx === gradeCap ? 700 : 500 }}>
                  {uiText(lang, g.en.split(" ")[0] ?? g.vi, g.vi.split(" ")[0] ?? g.vi, g.zh)} {pct.toFixed(1)}%
                  {idx === gradeCap ? ` [${uiText(lang, "Cap", "Trần", "上限")}]` : ""}
                </span>
              );
            })}
          </div>

          {critPct !== null && <div
            data-testid="refining-khi-van-crit"
            tabIndex={0}
            style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 700, cursor: "help" }}
            {...createTooltipTriggerProps({
              entityKey: "ui:refining:crit",
              inlineFallback: buildInlineTooltip(
                "ui:refining:crit",
                uiText(lang, "Khí Vận Critical Forge", "Khí Vận Chí Mạng", "气运暴击"),
                uiText(lang, `${critPct.toFixed(1)}% chance to elevate the rolled artifact by +1 grade rank (derived from Khí Vận ${effectiveCrafter.khiVan}).`, `${critPct.toFixed(1)}% cơ hội nâng +1 phẩm cấp pháp bảo (theo Khí Vận ${effectiveCrafter.khiVan}).`, `${critPct.toFixed(1)}% 几率令成器品阶+1（依气运 ${effectiveCrafter.khiVan} 计算）。`),
              ),
            })}
          >
            {uiText(
              lang,
              `Khí Vận Crit (+1 grade rank): ${critPct.toFixed(1)}%`,
              `Khí Vận Chí Mạng (+1 phẩm): ${critPct.toFixed(1)}%`,
              `气运暴击（+1品）：${critPct.toFixed(1)}%`,
            )}
          </div>}
        </div>}

        {/* Affix Weight Bias Multiplier Grid */}
        <div
          data-testid="refining-affix-bias-section"
          style={{
            display: "flex",
            flexDirection: "column",
            gap: 5,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <strong style={{ color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.05em" }}>
            {uiText(lang, "Affix Weight Bias", "Trọng Số Từ Điều", "词条权重倾向")}
          </strong>
          {affixBias.length === 0 ? (
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Baseline weights (slot elemental, beast, or rare materials to bias affixes).", "Trọng số cơ bản (thêm nguyên liệu ngũ hành/yêu thú để nghiêng từ điều).", "当前为基础权重（置入五行/妖兽/珍稀材料可偏向词条）。")}
            </span>
          ) : (
            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4 }}>
              {affixBias.map((entry) => (
                <span
                  key={entry.key}
                  data-testid={`refining-bias-${entry.key}`}
                  tabIndex={0}
                  style={{ ...PILL_BADGE_STYLE, justifyContent: "space-between", color: "var(--ttd-delta-pos)", borderColor: "var(--ttd-jade)", cursor: "help" }}
                  {...createTooltipTriggerProps({
                    entityKey: `ui:refining:bias:${entry.key}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:refining:bias:${entry.key}`,
                      `${entry.label} (${entry.multiplier.toFixed(1)}×)`,
                      uiText(lang, `Biased by ${entry.source} materials inside the furnace.`, `Được tăng tỷ lệ bởi nguyên liệu ${entry.source}.`, `受炉内${entry.source}材料影响而提升权重。`),
                    ),
                  })}
                >
                  <span>{entry.label}</span>
                  <strong>×{entry.multiplier.toFixed(1)}</strong>
                </span>
              ))}
            </div>
          )}
        </div>

        {/* Itemized Fuel & XP Breakdown */}
        <div
          data-testid="refining-itemized-fuel-section"
          style={{
            display: "grid",
            gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
            gap: 6,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Fuel (after Fire cut)", "Phí lửa (đã giảm Hỏa căn)", "炉火费（已减免）")}</div>
            <div data-testid="refining-preview-fee" style={{ fontWeight: 700, color: affordable ? "var(--ttd-ink-gilt)" : "var(--ttd-delta-neg)", display: "inline-flex", alignItems: "center", gap: 4 }}>
              {(costIsMinimum || costIsScaled) && <span>{costIsMinimum ? "≥" : "≈"}</span>}
              {costLt !== null ? <SpiritStoneAmount amount={costLt} mode="icon_unit" size={14} /> : <span>—</span>}
              {effectiveCrafter.fuelCutPct !== null && <span>(-{effectiveCrafter.fuelCutPct.toFixed(1)}%)</span>}
            </div>
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Kiln Fee (included)", "Phí lò (đã gồm)", "炉费（已含）")}</div>
            <strong style={{ color: "var(--ttd-ink-dark)" }} data-testid="refining-preview-kiln-fee">
              {effectiveCrafter.isSeatForge && effectiveCrafter.kilnFeeLt > 0
                ? uiText(lang, `${effectiveCrafter.kilnFeeLt} LT when used`, `${effectiveCrafter.kilnFeeLt} LT nếu dùng`, `使用时 ${effectiveCrafter.kilnFeeLt} 灵石`)
                : uiText(lang, "None", "Không", "无")}
            </strong>
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Post-Craft Balance", "Số dư sau khai lò", "开炉后余额")}</div>
            <strong data-testid="refining-post-balance" style={{ color: affordable ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>
              {balanceAfterLt !== null ? `${costIsMinimum ? "≤ " : ""}${formatNum(balanceAfterLt, 0)} LT` : "—"}{!affordable ? ` (${uiText(lang, "Short", "Thiếu", "不足")})` : ""}
            </strong>
          </div>
          <div>
            <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Khí Đạo XP (Succ / Fail)", "Kinh nghiệm (Thành / Bại)", "器道经验（成/败）")}</div>
            <strong data-testid="refining-preview-xp" style={{ color: "var(--ttd-ink-dark)" }}>
              {quote.xpSuccess !== null && quote.xpFail !== null ? `+${formatNum(quote.xpSuccess, 0)} / +${formatNum(quote.xpFail, 0)} XP` : "—"}
            </strong>
          </div>
          {costIsMinimum && (
            <div data-testid="refining-fuel-minimum-note" style={{ gridColumn: "1 / -1", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Quoted at the required materials. Yours are better, which can raise both the grade odds and the fuel.", "Báo giá theo đúng nguyên liệu yêu cầu. Nguyên liệu của bạn tốt hơn nên phẩm cấp và phí lửa đều có thể tăng.", "报价按所需主材计算。你的主材更好，成色几率与炉火费都可能上升。")}
            </div>
          )}
        </div>

        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="refining-preview-slot-count">
          <span>{uiText(lang, "Slotted Materials:", "Nguyên liệu đã đặt:", "已置入主材：")}</span>
          <strong style={{ color: selectedMaterialsCount > 0 ? "var(--ttd-ink-dark)" : "var(--ttd-delta-neg)" }}>{selectedMaterialsCount}</strong>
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
          border: `1.5px solid ${armedConfirm ? "var(--ttd-delta-neg)" : "var(--ttd-brass-bright)"}`,
          backgroundColor: "var(--ttd-parchment-card)",
          display: "flex",
          flexDirection: "column",
          gap: 6,
        }}
        data-testid="refining-r5-commit-bar"
      >
        {armedConfirm && confirmCheck !== null && confirmCheck.required ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="refining-confirm-strip">
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 600 }}>
              {confirmCheck.reasons.join(" ")}
            </div>
            <div style={{ display: "flex", justifyContent: "flex-end", gap: 8 }}>
              <button type="button" className="ttd-wood-btn" autoFocus data-testid="btn-refining-confirm-cancel" onClick={onCancelConfirm}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busyCmd} data-testid="btn-refining-confirm-go" onClick={onConfirmCommit}>
                {uiText(lang, `Confirm Forge (${costPrefix}${confirmCheck.totalCostLt} LT)`, `Xác Nhận Rèn (${costPrefix}${confirmCheck.totalCostLt} LT)`, `确认开炉 (${costPrefix}${confirmCheck.totalCostLt} 灵石)`)}
              </button>
            </div>
          </div>
        ) : (
          commitSlot
        )}
      </div>
    </div>
  );
}
