/**
 * Upgraded Alchemy cauldron recipe table (`refining/`, audit #28).
 *
 * Includes category filter chips (`All` / `Ready` / `Breakthrough` / `Cultivation` / `Recovery`),
 * the server's brews-per-season batch limit, and the `DualFurnaceSelect` second pill (`T-048`).
 */

import { useEffect, useMemo, useState } from "react";
import type { Command, ItemCardDto, RefiningRecipeDto } from "@ttd/bridge-types";
import { useSimSession } from "../../hud/use_world_session.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  SECTION_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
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

import {
  buildRefiningOutcomePayload,
  describeCraftOutcome,
  runCraftCommands,
  type RefiningOutcomePayload,
  type RunRefiningAction,
} from "./craft_outcome.js";
import { RefiningOutcomeModal } from "./RefiningOutcomeModal.js";
import { seasonTimeWarning } from "./refining_preview_logic.js";

export type AlchemyCategoryFilter = "all" | "ready" | "breakthrough" | "cultivation" | "recovery";

export const ALCHEMY_CATEGORY_CHIPS: ReadonlyArray<{
  readonly id: AlchemyCategoryFilter;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}> = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "ready", en: "Ready", vi: "Sẵn sàng", zh: "可炼" },
  { id: "breakthrough", en: "Breakthrough", vi: "Đột phá", zh: "突破" },
  { id: "cultivation", en: "Cultivation", vi: "Tu luyện", zh: "修炼" },
  { id: "recovery", en: "Recovery", vi: "Hồi phục", zh: "回复" },
];

export function classifyAlchemyCategory(meta: AlchemyRecipeMeta | undefined): Exclude<AlchemyCategoryFilter, "all" | "ready"> {
  if (meta === undefined) return "cultivation";
  if (meta.effectType === "breakthrough") return "breakthrough";
  if (meta.effectType === "heal_pct" || meta.effectType === "dan_doc" || meta.effectType === "lifespan") return "recovery";
  return "cultivation";
}

export interface RefiningAlchemyTabProps {
  readonly recipes: readonly RefiningRecipeDto[];
  readonly invItems: readonly ItemCardDto[];
  readonly dualFurnaceUnlocked?: boolean;
  /** Đan Đạo level from the server, or `null` while unknown. */
  readonly alchemyLevel?: number | null;
  /** Season time left (`0..100`). */
  readonly focusPct?: number;
  /** Spirit Stones on hand, or `null` while unknown (the server still checks the cost). */
  readonly playerBalance?: number | null;
  readonly onFilterChange: (folded: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  /** Host busy/notice wrapper; the tab itself reads the structured outcome and shows the result card. */
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

export interface AlchemyCauldronPanelProps extends Omit<RefiningAlchemyTabProps, "onRunAction"> {
  readonly onRunAction: RunRefiningAction;
}

/** Why this brew would be refused, or `null` when the server would accept it. */
export function alchemyBlockReason(params: {
  readonly recipe: RefiningRecipeDto;
  readonly qty: number;
  readonly alchemyLevel: number | null;
  readonly balanceLt: number | null;
  readonly lang: UiLang;
}): string | null {
  const { recipe, qty, lang } = params;
  if (!recipe.known) return uiText(lang, "Learn this alchemy recipe before brewing.", "Cần học đan phương này trước khi khai lò.", "请先学习该丹方再开炉。");
  const minLevel = recipe.min_skill_level ?? 0;
  if (params.alchemyLevel !== null && params.alchemyLevel + 1 < minLevel) {
    return uiText(lang, `Needs Đan Đạo Lv.${minLevel - 1} or higher.`, `Cần Đan Đạo C${minLevel - 1} trở lên.`, `需丹道 ${minLevel - 1} 级以上。`);
  }
  if (recipe.ingredients_ready === false) return uiText(lang, "Missing herbs for this brew.", "Thiếu dược liệu cho lò này.", "缺少所需药材。");
  const cost = recipe.kiln_fee_lt * qty;
  if (params.balanceLt !== null && params.balanceLt < cost) {
    return uiText(lang, `Insufficient Spirit Stones (need ${formatNum(cost, 0)} LT).`, `Không đủ Linh Thạch (cần ${formatNum(cost, 0)} LT).`, `灵石不足（需 ${formatNum(cost, 0)} 灵石）。`);
  }
  return null;
}

/** Renders the Alchemy Cauldron ledger with category chips, batch stepper, and Dual-Furnace selector. */
export function AlchemyCauldronPanel({
  recipes,
  invItems,
  dualFurnaceUnlocked = false,
  alchemyLevel = null,
  focusPct = 100,
  playerBalance = null,
  onFilterChange,
  busyCmd,
  lang,
  onRunAction,
}: AlchemyCauldronPanelProps) {
  const [metaMap, setMetaMap] = useState<ReadonlyMap<string, AlchemyRecipeMeta>>(() => new Map());
  const [category, setCategory] = useState<AlchemyCategoryFilter>("all");
  const [batchRaw, setBatchQty] = useState<number>(1);
  const [secondRecipeId, setSecondRecipeId] = useState<string>("");

  useEffect(() => {
    let cancelled = false;
    void loadAlchemyRecipeMeta().then((map) => { if (!cancelled) setMetaMap(map); });
    return () => { cancelled = true; };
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

  const knownRecipes = useMemo(() => recipes.filter((r) => r.known), [recipes]);
  const readyRecipes = useMemo(() => knownRecipes.filter((r) => r.ingredients_ready !== false), [knownRecipes]);
  const maxBrews = Math.max(1, ...recipes.map((r) => r.max_brews_per_season ?? 1));
  const secondRecipe = dualFurnaceUnlocked ? (knownRecipes.find((r) => r.recipe_id === secondRecipeId) ?? null) : null;
  // A Dual-Furnace pair already uses both of the season's brews.
  const maxBatch = secondRecipe !== null ? 1 : maxBrews;
  const batchQty = Math.max(1, Math.min(maxBatch, batchRaw));
  const seasonWarning = seasonTimeWarning(focusPct, lang, Math.round(((secondRecipe !== null ? 2 : batchQty) / maxBrews) * 100));

  const filteredRecipes = useMemo(() => {
    return recipes.filter((rec) => {
      if (category === "all") return true;
      if (category === "ready") return rec.known && rec.ingredients_ready !== false;
      return classifyAlchemyCategory(metaMap.get(rec.recipe_id)) === category;
    });
  }, [recipes, category, metaMap]);

  const handleCraft = (rec: RefiningRecipeDto): void => {
    const brew = (recipeId: string): Command => ({ kind: "craft_action", action: "craft", recipe_id: recipeId, qty: batchQty, target_item_id: null });
    void onRunAction({
      commands: secondRecipe !== null ? [brew(rec.recipe_id), brew(secondRecipe.recipe_id)] : [brew(rec.recipe_id)],
      fxCue: "alchemy",
      sfxCue: "craft_pill",
      targetName: rec.name,
      repeatable: true,
    });
  };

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

      {/* Category Filters + Batch Quantity Stepper + Dual-Furnace Select */}
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <div className="ttd-tab-bar" data-testid="alchemy-category-chips">
          {ALCHEMY_CATEGORY_CHIPS.map((chip) => {
            const countLabel = chip.id === "all"
              ? ` (${recipes.length})`
              : chip.id === "ready"
                ? ` (${readyRecipes.length})`
                : "";
            return (
              <button
                key={chip.id}
                type="button"
                className={`ttd-v1-tab ${category === chip.id ? "ttd-v1-tab-active" : ""}`}
                style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                data-testid={`alchemy-filter-${chip.id}`}
                onClick={() => setCategory(chip.id)}
              >
                {uiText(lang, chip.en, chip.vi, chip.zh)}{countLabel}
              </button>
            );
          })}
        </div>

        <div style={FILTER_ROW_STYLE}>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }} data-testid="alchemy-batch-stepper">
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Batch:", "Số lò:", "批量：")}</span>
            <button type="button" className="ttd-wood-btn" style={{ minWidth: 24, padding: "2px 6px" }} disabled={batchQty <= 1} onClick={() => setBatchQty(Math.max(1, batchQty - 1))}>-</button>
            <input
              type="number"
              min={1}
              max={maxBatch}
              className="ttd-input"
              style={{ flex: "none", width: 48, textAlign: "center" }}
              value={batchQty}
              aria-label={uiText(lang, "Batch quantity", "Số lượng lò", "炼制数量")}
              data-testid="alchemy-batch-input"
              onChange={(ev) => setBatchQty(Math.max(1, Math.min(maxBatch, Math.trunc(Number(ev.target.value) || 1))))}
            />
            <button type="button" className="ttd-wood-btn" style={{ minWidth: 24, padding: "2px 6px" }} disabled={batchQty >= maxBatch} onClick={() => setBatchQty(Math.min(maxBatch, batchQty + 1))}>+</button>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="alchemy-batch-limit">/ {maxBatch} {uiText(lang, "this season", "mùa này", "本季")}</span>
          </div>

          <label style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)" }}>
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Dual-Furnace:", "Song Lò:", "双炉：")}</span>
            <select
              className="ttd-input"
              style={{ flex: "none", maxWidth: 165 }}
              value={dualFurnaceUnlocked ? secondRecipeId : ""}
              disabled={busyCmd || !dualFurnaceUnlocked}
              data-testid="alchemy-dual-furnace-select"
              aria-label={uiText(lang, "Dual-Furnace second pill", "Đan thứ hai Song Lò", "双炉副丹")}
              onChange={(ev) => setSecondRecipeId(ev.currentTarget.value)}
            >
              <option value="">
                {dualFurnaceUnlocked
                  ? uiText(lang, "None (Single Pill)", "Không (Đơn Lò)", "无（单炉）")
                  : uiText(lang, "Locked (needs Dual-Furnace Đạo)", "Khóa (cần Đạo Song Lò)", "未解锁（需双炉大道）")}
              </option>
              {dualFurnaceUnlocked && knownRecipes.map((r) => (
                <option key={r.recipe_id} value={r.recipe_id}>{r.name}</option>
              ))}
            </select>
          </label>
        </div>
      </div>

      <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
      {seasonWarning !== null && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }} data-testid="alchemy-season-warning">{seasonWarning}</div>
      )}
      {filteredRecipes.length === 0 ? (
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
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Fuel Fee", "Phí lò", "炉费")}</th>
                <th style={{ ...TABLE_CELL_STYLE, minWidth: 108, textAlign: "right" }}>{uiText(lang, "Success Rate", "Tỷ lệ", "成功率")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Action", "Thao tác", "操作")}</th>
              </tr>
            </thead>
            <tbody>
              {filteredRecipes.map((rec) => {
                const displayTier = Math.max(1, Math.min(5, rec.tier));
                const ratePct = Math.max(0, Math.min(100, rec.success_rate * 100));
                const meta = metaMap.get(rec.recipe_id);
                const blockReason = alchemyBlockReason({ recipe: rec, qty: batchQty, alchemyLevel, balanceLt: playerBalance, lang })
                  ?? (secondRecipe !== null
                    ? alchemyBlockReason({ recipe: secondRecipe, qty: 1, alchemyLevel, balanceLt: playerBalance === null ? null : playerBalance - rec.kiln_fee_lt, lang })
                    : null);
                return (
                  <tr key={rec.recipe_id} data-testid={`refining-recipe-${rec.recipe_id}`}>
                    <td style={TABLE_CELL_STYLE}>
                      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                        <span style={{ ...REFINING_SOCKET_STYLE, width: 32, height: 32 }}>
                          <img src={resolveRecipeIcon(rec)} alt={rec.name} width={26} height={26} decoding="sync" style={{ objectFit: "contain" }} />
                        </span>
                        <div>
                          <div style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>{rec.name}</div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            {humanizeSlug(rec.category)} · {rec.known ? uiText(lang, "Known", "Đã học", "已掌握") : uiText(lang, "Locked", "Chưa học", "未解锁")}
                          </div>
                        </div>
                      </div>
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      {meta === undefined || meta.ingredients.length === 0 ? (
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Auto-matched herbs", "Tự chọn dược thảo", "自动匹配灵药")}</span>
                      ) : (
                        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                          {meta.ingredients.map((ing, idx) => {
                            const herbKey = ing.herb ?? ing.usual ?? "";
                            const owned = herbKey.length > 0 ? (ownedQtyByTemplate.get(herbKey.toLowerCase()) ?? 0) : 0;
                            const needQty = (ing.qty ?? 1) * batchQty;
                            const label = ing.herb !== undefined
                              ? `${formatAbodeHerbOrRecipeName(ing.herb)} ×${needQty}${ing.minAge ? ` (${ing.minAge}y+)` : ""}`
                              : `${formatRefiningElementLabel(ing.element ?? "", lang)} val ${ing.value ?? 0}${ing.usual ? ` (${formatAbodeHerbOrRecipeName(ing.usual)})` : ""}`;
                            return (
                              <span key={`${rec.recipe_id}-ing-${idx}`} style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: owned > 0 ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>
                                {herbKey.length > 0 && <img src={resolveItemIcon(herbKey, "herb")} alt="" aria-hidden="true" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />}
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
                            {uiText(lang, `Yield ${meta.yieldQty * batchQty} · Toxicity +${meta.toxicity}`, `Sản lượng ${meta.yieldQty * batchQty} · Đan độc +${meta.toxicity}`, `产出 ${meta.yieldQty * batchQty} · 丹毒 +${meta.toxicity}`)}
                          </span>
                        </div>
                      ) : (
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>—</span>
                      )}
                    </td>
                    <td style={TABLE_CELL_STYLE}>T{displayTier}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                      {rec.kiln_fee_lt <= 0 ? <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 400 }}>—</span> : <SpiritStoneAmount amount={rec.kiln_fee_lt * batchQty} mode="icon_unit" size={14} />}
                    </td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                      <div style={{ display: "flex", flexDirection: "column", gap: 3, alignItems: "flex-end" }}>
                        <span style={{ color: ratePct >= 65 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)", fontWeight: 600, fontSize: "var(--ttd-text-xs)" }}>{formatNum(ratePct, 0)}%</span>
                        <div className="ttd-kit-bar-trough" style={{ width: 88, height: 7, minHeight: 7 }}>
                          <div style={{ height: "100%", width: `${ratePct.toFixed(0)}%`, backgroundColor: ratePct >= 65 ? "var(--ttd-cult-bar-fill)" : "var(--ttd-brass-bright)", borderRadius: 2 }} />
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
                            blockReason ?? uiText(lang, `Brew ×${batchQty}${secondRecipe !== null ? ` + Dual-Furnace ${secondRecipe.name}` : ""}.`, `Luyện ×${batchQty}${secondRecipe !== null ? ` + Song Lò ${secondRecipe.name}` : ""}.`, `炼制 ×${batchQty}${secondRecipe !== null ? ` + 双炉 ${secondRecipe.name}` : ""}。`),
                          ),
                        })}
                      >
                        <button type="button" className="ttd-wood-btn" disabled={busyCmd || blockReason !== null} data-testid={`btn-alchemy-craft-${rec.recipe_id}`} onClick={() => handleCraft(rec)}>
                          {secondRecipe !== null ? uiText(lang, `Dual Brew ×${batchQty}`, `Song Luyện ×${batchQty}`, `双炼 ×${batchQty}`) : uiText(lang, `Craft ×${batchQty}`, `Luyện ×${batchQty}`, `炼制 ×${batchQty}`)}
                        </button>
                      </span>
                      {rec.known && blockReason !== null && (
                        <div style={{ marginTop: 3, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", maxWidth: 150 }} data-testid={`alchemy-block-${rec.recipe_id}`}>{blockReason}</div>
                      )}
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

/** Self-contained cauldron for hosts without their own result card (Cave Abode). */
export function RefiningAlchemyTab({ onRunAction, ...panel }: RefiningAlchemyTabProps) {
  const { postCommand } = useSimSession();
  const [results, setResults] = useState<readonly RefiningOutcomePayload[]>([]);
  const { lang } = panel;

  const runBrew: RunRefiningAction = async (request) => {
    await onRunAction(async () => {
      const { status, outcomes } = await runCraftCommands(postCommand, request.commands);
      const payloads = outcomes.map(({ outcome, message }) =>
        buildRefiningOutcomePayload({ outcome, message, lang, targetName: outcomes.length === 1 ? request.targetName : undefined }));
      setResults(payloads);
      return status.ok && payloads.length > 0
        ? { ...status, message: payloads.map((p) => describeCraftOutcome(p, lang)).join(" ") }
        : status;
    });
  };

  const [first, ...rest] = results;
  return (
    <>
      <AlchemyCauldronPanel {...panel} onRunAction={runBrew} />
      {first !== undefined && (
        <RefiningOutcomeModal payload={first} extraPayloads={rest} lang={lang} busy={panel.busyCmd} onClose={() => setResults([])} />
      )}
    </>
  );
}
