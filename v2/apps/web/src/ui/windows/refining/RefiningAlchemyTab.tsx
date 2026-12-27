/**
 * Upgraded Alchemy cauldron recipe table extracted from `RefiningRecipesTab.tsx` (`W21-09-04`).
 *
 * Displays required herb/element ingredients with painted icons and live owned counts,
 * pill effect/yield/toxicity summaries, `<SpiritStoneAmount>` kiln fees, rich tooltips,
 * and `<= 600` LOC compliance across all refining modules.
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto, RefiningRecipeDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  NOTICE_STYLE,
  SECTION_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  dispatchWindowCommand,
  formatNum,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { formatAbodeHerbOrRecipeName } from "../abode/abode_helpers.js";
import {
  REFINING_SOCKET_STYLE,
  formatAlchemyEffectSummary,
  formatRefiningElementLabel,
  loadAlchemyRecipeMeta,
  resolveRecipeIcon,
  type AlchemyRecipeMeta,
} from "./refining_helpers.js";

export interface RefiningAlchemyTabProps {
  readonly recipes: readonly RefiningRecipeDto[];
  readonly invItems: readonly ItemCardDto[];
  readonly onFilterChange: (folded: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "alchemy" | "refining" | "craft_masterwork",
    sfxCue?: "craft_forge" | "craft_pill",
  ) => Promise<void>;
}

/** Renders the upgraded Alchemy Cauldron Recipes ledger with ingredients, owned counts, and effects. */
export function RefiningAlchemyTab({
  recipes,
  invItems,
  onFilterChange,
  busyCmd,
  lang,
  onRunAction,
}: RefiningAlchemyTabProps) {
  const [metaMap, setMetaMap] = useState<ReadonlyMap<string, AlchemyRecipeMeta>>(() => new Map());

  useEffect(() => {
    let cancelled = false;
    void loadAlchemyRecipeMeta().then((map) => {
      if (!cancelled) setMetaMap(map);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  const ownedQtyByTemplate = useMemo(() => {
    const map = new Map<string, number>();
    for (const it of invItems) {
      if (it.qty <= 0 || it.reserved || it.consigned) continue;
      const key = (it.template_id ?? it.id).trim().toLowerCase();
      map.set(key, (map.get(key) ?? 0) + Math.floor(it.qty));
    }
    return map;
  }, [invItems]);

  return (
    <section style={SECTION_STYLE} data-testid="refining-alchemy-panel">
      <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center", justifyContent: "space-between" }}>
        <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
          {uiText(lang, "Alchemy Cauldron Recipes", "Đan Phương Luyện Đan", "炼丹丹方")}
        </span>
        <UncontrolledTextInput
          id="refining-recipe-search"
          type="search"
          className="ttd-input"
          ariaLabel={uiText(lang, "Search recipes", "Tìm công thức", "搜索丹方")}
          placeholder={uiText(lang, "Filter alchemy recipes (Ctrl+F)...", "Lọc đan phương (Ctrl+F)...", "筛选丹方 (Ctrl+F)...")}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => onFilterChange(folded)}
        />
      </div>
      <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
      {recipes.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No recipes match your filter.", "Không tìm thấy công thức phù hợp.", "没有符合筛选条件的丹方。")}
        </div>
      ) : (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Recipe", "Công thức", "丹方")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Ingredients & Owned", "Dược liệu & Đang giữ", "所需药材与持有")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Effect & Yield", "Hiệu quả & Sản lượng", "丹效与产出")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Tier", "Bậc", "品阶")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                  {uiText(lang, "Fuel Fee", "Phí lò", "炉费")}
                </th>
                <th style={{ ...TABLE_CELL_STYLE, minWidth: 108, textAlign: "right" }}>
                  {uiText(lang, "Success Rate", "Tỷ lệ", "成功率")}
                </th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Action", "Thao tác", "操作")}</th>
              </tr>
            </thead>
            <tbody>
              {recipes.map((rec) => {
                const displayTier = Math.max(1, Math.min(5, rec.tier));
                const ratePct = Math.max(0, Math.min(100, rec.success_rate * 100));
                const meta = metaMap.get(rec.recipe_id);
                const rowTip = createTooltipTriggerProps({
                  entityKey: `ui:refining:alchemy:${rec.recipe_id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:refining:alchemy:${rec.recipe_id}`,
                    `${rec.name} (T${displayTier})`,
                    meta !== undefined
                      ? `${meta.desc} · ${formatAlchemyEffectSummary(meta, lang, rec.known)} · ${uiText(lang, `Yield ${meta.yieldQty}`, `Sản lượng ${meta.yieldQty}`, `产出 ${meta.yieldQty}`)}`
                      : uiText(lang, `${rec.name} — Alchemy cauldron recipe.`, `${rec.name} — Đan phương luyện đan.`, `${rec.name} — 炼丹丹方。`),
                  ),
                });
                return (
                  <tr
                    key={rec.recipe_id}
                    data-testid={`refining-recipe-${rec.recipe_id}`}
                    {...rowTip}
                  >
                    <td style={TABLE_CELL_STYLE}>
                      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                        <span style={{ ...REFINING_SOCKET_STYLE, width: 32, height: 32 }}>
                          <img
                            src={resolveRecipeIcon(rec)}
                            alt={rec.name}
                            width={26}
                            height={26}
                            decoding="sync"
                            style={{ objectFit: "contain" }}
                          />
                        </span>
                        <div>
                          <div style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>{rec.name}</div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            {humanizeSlug(rec.category)} ·{" "}
                            {rec.known
                              ? uiText(lang, "Known", "Đã học", "已掌握")
                              : uiText(lang, "Locked", "Chưa học", "未解锁")}
                          </div>
                        </div>
                      </div>
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      {meta === undefined || meta.ingredients.length === 0 ? (
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                          {uiText(lang, "Auto-matched herbs", "Tự chọn dược thảo", "自动匹配灵药")}
                        </span>
                      ) : (
                        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                          {meta.ingredients.map((ing, idx) => {
                            const herbKey = ing.herb ?? ing.usual ?? "";
                            const owned = herbKey.length > 0 ? (ownedQtyByTemplate.get(herbKey.toLowerCase()) ?? 0) : 0;
                            const needQty = ing.qty ?? 1;
                            const label = ing.herb !== undefined
                              ? `${formatAbodeHerbOrRecipeName(ing.herb)} ×${needQty}${ing.minAge ? ` (${ing.minAge}y+)` : ""}`
                              : `${formatRefiningElementLabel(ing.element ?? "", lang)} val ${ing.value ?? 0}${ing.usual ? ` (${formatAbodeHerbOrRecipeName(ing.usual)})` : ""}`;
                            return (
                              <span
                                key={`${rec.recipe_id}-ing-${idx}`}
                                style={{
                                  display: "inline-flex",
                                  alignItems: "center",
                                  gap: 5,
                                  fontSize: "var(--ttd-text-xs)",
                                  color: owned > 0 ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                                }}
                              >
                                {herbKey.length > 0 && (
                                  <img
                                    src={resolveItemIcon(herbKey, "herb")}
                                    alt=""
                                    aria-hidden="true"
                                    width={15}
                                    height={15}
                                    decoding="sync"
                                    style={{ objectFit: "contain" }}
                                  />
                                )}
                                <span>{label}</span>
                                <span style={{ color: owned > 0 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)", fontWeight: 600, whiteSpace: "nowrap" }}>
                                  [{uiText(lang, `own ${owned}`, `có ${owned}`, `持${owned}`)}]
                                </span>
                              </span>
                            );
                          })}
                        </div>
                      )}
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      {meta !== undefined ? (
                        <div style={{ display: "flex", flexDirection: "column", gap: 2, fontSize: "var(--ttd-text-xs)" }}>
                          <strong style={{ color: !rec.known && meta.effectType === "breakthrough" && meta.effectValue <= 0 ? "var(--ttd-ink-muted)" : "var(--ttd-ink-dark)" }}>
                            {formatAlchemyEffectSummary(meta, lang, rec.known)}
                          </strong>
                          <span style={{ color: "var(--ttd-ink-muted)" }}>
                            {uiText(
                              lang,
                              `Yield ${meta.yieldQty} · Toxicity +${meta.toxicity}`,
                              `Sản lượng ${meta.yieldQty} · Đan độc +${meta.toxicity}`,
                              `产出 ${meta.yieldQty} · 丹毒 +${meta.toxicity}`,
                            )}
                          </span>
                        </div>
                      ) : (
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>—</span>
                      )}
                    </td>
                    <td style={TABLE_CELL_STYLE}>T{displayTier}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                      {rec.kiln_fee_lt <= 0 ? (
                        <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 400 }}>—</span>
                      ) : (
                        <SpiritStoneAmount amount={rec.kiln_fee_lt} mode="icon_unit" size={14} />
                      )}
                    </td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                      <div style={{ display: "flex", flexDirection: "column", gap: 3, alignItems: "flex-end" }}>
                        <span style={{ color: ratePct >= 65 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)", fontWeight: 600, fontSize: "var(--ttd-text-xs)" }}>
                          {formatNum(ratePct, 0)}%
                        </span>
                        <div className="ttd-kit-bar-trough" style={{ width: 88, height: 7, minHeight: 7 }}>
                          <div
                            style={{
                              height: "100%",
                              width: `${ratePct.toFixed(0)}%`,
                              backgroundColor: ratePct >= 65 ? "var(--ttd-cult-bar-fill)" : "var(--ttd-brass-bright)",
                              borderRadius: 2,
                            }}
                          />
                        </div>
                      </div>
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      <span
                        style={{ display: "inline-flex" }}
                        {...createTooltipTriggerProps<HTMLSpanElement>({
                          entityKey: `ui:refining:alchemy:craft:${rec.recipe_id}`,
                          inlineFallback: buildInlineTooltip(
                            `ui:refining:alchemy:craft:${rec.recipe_id}`,
                            uiText(lang, `Brew ${rec.name}`, `Luyện ${rec.name}`, `炼制${rec.name}`),
                            !rec.known
                              ? uiText(lang, "Learn this alchemy recipe before brewing.", "Cần học đan phương này trước khi khai lò.", "请先学习该丹方再开炉。")
                              : uiText(lang, `Brew 1 batch (${rec.kiln_fee_lt} LT fuel fee).`, `Luyện 1 lò (phí lửa ${rec.kiln_fee_lt} LT).`, `开炉炼制1份（炉费 ${rec.kiln_fee_lt} 灵石）。`),
                          ),
                        })}
                      >
                        <button
                          type="button"
                          className="ttd-wood-btn"
                          disabled={busyCmd || !rec.known}
                          onClick={() =>
                            void onRunAction(
                              () =>
                                dispatchWindowCommand({
                                  kind: "craft_action",
                                  action: "craft",
                                  recipe_id: rec.recipe_id,
                                  qty: 1,
                                  target_item_id: null,
                                }),
                              "alchemy",
                              "craft_pill",
                            )
                          }
                        >
                          {uiText(lang, "Craft", "Luyện", "炼制")}
                        </button>
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}
