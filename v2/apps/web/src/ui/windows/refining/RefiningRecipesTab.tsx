/**
 * Forge 45%/55% 2-column workbench + Alchemy tab delegation (`refining/`).
 *
 * Restores T0..T4 tier pills, Unbound Tradeable vs Personal Soul-Imprint forge mode
 * toggle (with spirit stone savings), live Grade Odds / Affix Bias / Itemized Fuel
 * preview, and pre-commit Forge Confirmation when confirm reasons exist.
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto, RefiningRecipeDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  InlineSymbol,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  dispatchWindowCommand,
  formatNum,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ARTIFACT_ROLE_CHIPS,
  REFINING_SOCKET_STYLE,
  VALID_ARTIFACT_BASES,
  findAutoFillMaterialIds,
  loadArtifactBaseMeta,
  resolveRecipeIcon,
  type ArtifactBaseMeta,
  type ArtifactRoleChipId,
} from "./refining_helpers.js";
import { computeTierScaledForgePreview } from "./refining_logic.js";
import {
  computeItemizedFuelBreakdown,
  computeRefiningGradeOdds,
  deriveCrafterSnapshot,
  evaluateForgeConfirmReasons,
  type CrafterStatsSnapshot,
  type RefiningOutcomePayload,
} from "./refining_preview_logic.js";
import { RefiningForgePreviewPane } from "./RefiningForgePreviewPane.js";
import { RefiningAlchemyTab } from "./RefiningAlchemyTab.js";
import { formatAccentedSlug } from "../character/character_helpers.js";

export interface RefiningRecipesTabProps {
  readonly mode: "forge" | "alchemy";
  readonly recipes: readonly RefiningRecipeDto[];
  readonly playerBalance?: number;
  readonly invItems?: readonly ItemCardDto[];
  readonly blueprintScrolls: readonly ItemCardDto[];
  readonly selectedMaterials: readonly string[];
  readonly qualifiedVariantElems?: readonly string[];
  readonly itemById?: ReadonlyMap<string, ItemCardDto>;
  readonly crafter?: CrafterStatsSnapshot;
  readonly onPickMaterial?: () => void;
  readonly onAutoFillMaterials?: (ids: readonly string[]) => void;
  readonly onClearMaterials?: () => void;
  readonly onRemoveMaterial: (id: string) => void;
  readonly onAdjustMaterial?: (id: string, delta: number) => void;
  readonly onFilterChange: (folded: string) => void;
  readonly customName: string;
  readonly onCustomNameCommit: (val: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "alchemy" | "refining" | "craft_masterwork",
    sfxCue?: "craft_forge" | "craft_pill",
    outcomeCtx?: Omit<RefiningOutcomePayload, "outcome" | "message" | "leveledUp" | "newLevel">,
  ) => Promise<void>;
}

const HEADING_STYLE = {
  margin: 0,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-small)",
  fontWeight: 700,
  textTransform: "uppercase" as const,
  letterSpacing: "0.06em",
  color: "var(--ttd-ink-gilt)",
};

const COMPACT_CHIP_STYLE = { minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" };

/** Displays 2-column Forge workbench or delegates to upgraded Alchemy cauldron table. */
export function RefiningRecipesTab({
  mode,
  recipes,
  playerBalance = 0,
  invItems = [],
  blueprintScrolls,
  selectedMaterials,
  qualifiedVariantElems = [],
  itemById,
  crafter,
  onPickMaterial,
  onAutoFillMaterials,
  onClearMaterials,
  onRemoveMaterial,
  onAdjustMaterial,
  onFilterChange,
  customName,
  onCustomNameCommit,
  busyCmd,
  lang,
  onRunAction,
}: RefiningRecipesTabProps) {
  const effectiveCrafter = crafter ?? deriveCrafterSnapshot(null);
  const [selectedBase, setSelectedBase] = useState<string>(VALID_ARTIFACT_BASES[0] ?? "phi_kiem");
  const [selectedRecipeId, setSelectedRecipeId] = useState<string>("");
  const [selectedRole, setSelectedRole] = useState<ArtifactRoleChipId>("all");
  const [selectedTier, setSelectedTier] = useState<number>(1);
  const [isBoundMode, setIsBoundMode] = useState<boolean>(false);
  const [armedConfirm, setArmedConfirm] = useState<boolean>(false);
  const [selectedVariantElem, setSelectedVariantElem] = useState<string>("");
  const [baseMetaMap, setBaseMetaMap] = useState<ReadonlyMap<string, ArtifactBaseMeta>>(() => new Map());

  useEffect(() => {
    if (mode !== "forge") return undefined;
    let cancelled = false;
    void loadArtifactBaseMeta().then((map) => { if (!cancelled) setBaseMetaMap(map); });
    return () => { cancelled = true; };
  }, [mode]);

  useEffect(() => { setArmedConfirm(false); }, [selectedRecipeId, selectedTier, isBoundMode, selectedMaterials.length]);

  const groupedMaterials = useMemo(() => {
    const counts = new Map<string, number>();
    for (const mid of selectedMaterials) counts.set(mid, (counts.get(mid) ?? 0) + 1);
    return [...counts.entries()];
  }, [selectedMaterials]);

  const selectedMaterialItems = useMemo(
    () => selectedMaterials.map((id) => itemById?.get(id)).filter((x): x is ItemCardDto => x !== undefined),
    [selectedMaterials, itemById],
  );

  const roleFilteredRecipes = useMemo(() => {
    if (mode !== "forge" || selectedRole === "all") return recipes;
    return recipes.filter((r) => {
      const meta = baseMetaMap.get(r.recipe_id);
      if (meta === undefined || meta.roles.length === 0) return true;
      if (selectedRole === "jewelry") {
        return meta.roles.includes("necklace") || meta.roles.includes("ring");
      }
      return meta.roles.includes(selectedRole);
    });
  }, [mode, recipes, selectedRole, baseMetaMap]);

  const activeForgeRecipe = useMemo(() => {
    if (mode !== "forge") return null;
    return (
      roleFilteredRecipes.find((r) => r.recipe_id === selectedRecipeId) ??
      roleFilteredRecipes.find((r) => r.recipe_id === selectedBase) ??
      roleFilteredRecipes[0] ??
      recipes[0] ??
      null
    );
  }, [mode, roleFilteredRecipes, recipes, selectedRecipeId, selectedBase]);

  const autoFillIds = useMemo(() => findAutoFillMaterialIds(invItems), [invItems]);

  if (mode === "alchemy") {
    return (
      <RefiningAlchemyTab
        recipes={recipes}
        invItems={invItems}
        onFilterChange={onFilterChange}
        busyCmd={busyCmd}
        lang={lang}
        onRunAction={onRunAction}
      />
    );
  }

  const rec = activeForgeRecipe;
  const isNamedBlueprintRow = rec?.category.trim().toLowerCase() === "named_forge";
  const scaledActive = rec !== null ? computeTierScaledForgePreview(rec, selectedTier) : null;
  const displayTier = scaledActive !== null ? scaledActive.displayTier : selectedTier;
  const zeroTier = Math.max(0, Math.min(4, displayTier - 1));
  const fuel = computeItemizedFuelBreakdown({
    zeroBasedTier: zeroTier,
    baseKilnFeeLt: scaledActive?.kilnFeeLt ?? 0,
    playerBalance,
    hoaPurity: effectiveCrafter.firePurity,
    furnaceLevel: effectiveCrafter.furnaceLevel,
    isBoundMode,
    isNamedBlueprint: isNamedBlueprintRow,
  });
  const requiredFeeLt = fuel.totalFeeLt;
  const affordable = playerBalance >= requiredFeeLt;
  const hasMaterials = selectedMaterials.length > 0;
  const matchingScroll = rec !== null ? (blueprintScrolls.find((s) => s.template_id === rec.recipe_id) ?? null) : null;
  const activeBaseMeta = baseMetaMap.get(rec?.recipe_id ?? selectedBase) ?? null;

  const slottedMatValueLt = selectedMaterialItems.reduce(
    (acc, m) => acc + Math.max(0, m.value_lt),
    0,
  );
  const gradeOdds = computeRefiningGradeOdds({
    zeroBasedTier: zeroTier,
    skillLevel: effectiveCrafter.skillLevel,
    hoaPurity: effectiveCrafter.firePurity,
    furnaceLevel: effectiveCrafter.furnaceLevel,
    khiVan: effectiveCrafter.khiVan,
    slottedMatValueLt,
    avgMatRarity: selectedMaterialItems.length > 0
      ? selectedMaterialItems.reduce((a, m) => a + Math.max(1, m.rarity || 1), 0) / selectedMaterialItems.length
      : zeroTier + 1,
    hasForgeScarred: effectiveCrafter.hasForgeScarred,
  });
  const confirmCheck = evaluateForgeConfirmReasons({
    selectedMaterials: selectedMaterialItems,
    zeroBasedTier: zeroTier,
    successRate: scaledActive?.successRate ?? 0.5,
    rho: gradeOdds.rho,
    isBoundMode,
    isNamedBlueprint: isNamedBlueprintRow,
    totalCostLt: requiredFeeLt,
    lang,
  });

  const autoFillEnabled = autoFillIds.length > 0;
  const canForge = rec !== null && rec.known && hasMaterials && affordable;
  const forgeBlockReason = rec === null
    ? uiText(lang, "Select an artifact base to begin forging.", "Chọn một phôi pháp bảo để bắt đầu.", "请选择一种法宝器型。")
    : !rec.known
      ? uiText(lang, "Blueprint locked — learn the matching scroll first.", "Đồ phổ chưa mở — cần học quyển đồ phổ trước.", "图谱未解锁——请先学习对应图谱。")
      : !hasMaterials
        ? autoFillEnabled
          ? uiText(lang, "Slot at least 1 structural material (or click Auto-Fill).", "Cần đặt ít nhất 1 nguyên liệu cấu trúc (hoặc nhấn Tự Động Chọn).", "请至少置入1件主材（或点击自动填材）。")
          : uiText(lang, "Acquire structural materials from Market or Exploration to forge.", "Hãy tìm nguyên liệu cấu trúc từ Phường Thị hoặc Thám Hiểm để khai lò.", "请先通过坊市或探索获取主材后再开炉。")
        : !affordable
          ? uiText(lang, `Insufficient Spirit Stones (need ${requiredFeeLt} LT, have ${Math.floor(playerBalance)} LT).`, `Không đủ Linh Thạch (cần ${requiredFeeLt} LT, có ${Math.floor(playerBalance)} LT).`, `灵石不足（需 ${requiredFeeLt} 灵石，当前 ${Math.floor(playerBalance)} 灵石）。`)
          : null;

  const dispatchForge = (): void => {
    const targetRec = rec;
    const recipeId = targetRec !== null ? targetRec.recipe_id : selectedBase;
    const tierArg = isNamedBlueprintRow ? displayTier : selectedTier;
    const label = targetRec !== null ? targetRec.name : humanizeSlug(selectedBase);
    void onRunAction(
      () => dispatchWindowCommand({
        kind: "refining_op",
        op: isNamedBlueprintRow ? "named_forge" : "custom_forge",
        item_id: null,
        recipe_id: recipeId,
        tier: tierArg,
        material_ids: [...selectedMaterials],
        extra_key: customName.trim().length > 0 ? customName.trim() : null,
        variant_elem: !isNamedBlueprintRow && selectedVariantElem.length > 0 ? selectedVariantElem : null,
        bound: isBoundMode,
      }),
      "refining",
      "craft_forge",
      {
        itemName: label,
        tierLabel: `T${Math.max(0, tierArg - 1)}`,
        rolledStats: [],
        oddsPct: (scaledActive?.successRate ?? 0.5) * 100,
        fuelBurnedLt: fuel.burnFeeLt,
        commissionFeeLt: fuel.commissionFeeLt,
        xpGained: fuel.xpSuccess,
        oldLevel: effectiveCrafter.skillLevel,
      },
    );
  };

  const variantControlSlot = qualifiedVariantElems.length > 0 ? (
    <select
      className="ttd-input"
      style={{ flex: "0 1 auto", width: "auto", minWidth: 0, maxWidth: 148 }}
      value={selectedVariantElem}
      aria-label={uiText(lang, "Variant Convergence", "Linh Căn Biến Dị", "变异灵根")}
      data-testid="refining-recipes-variant-select"
      onChange={(ev) => setSelectedVariantElem(ev.target.value)}
    >
      <option value="">{uiText(lang, "No Variant", "Thường", "无变异")}</option>
      {qualifiedVariantElems.map((elem) => <option key={elem} value={elem}>{formatAccentedSlug(elem)}</option>)}
    </select>
  ) : null;

  return (
    <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 0.45fr) minmax(0, 0.55fr)", gap: 12, alignItems: "stretch" }} data-testid="refining-forge-split">
      <div style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }}>
        <section style={{ ...PANEL_SECTION_STYLE, flex: 1, display: "flex", flexDirection: "column" }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
            <h3 style={HEADING_STYLE}>{uiText(lang, "Target & Mode", "Phôi & Chế Độ Rèn", "目标器型与品阶")}</h3>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{roleFilteredRecipes.length} {uiText(lang, "bases", "phôi", "种")}</span>
          </div>
          <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

          <UncontrolledTextInput
            id="refining-recipe-search"
            type="search"
            className="ttd-input"
            ariaLabel={uiText(lang, "Search recipes", "Tìm công thức", "搜索器型")}
            placeholder={uiText(lang, "Search bases (Ctrl+F)...", "Tìm phôi pháp bảo (Ctrl+F)...", "搜索法宝器型 (Ctrl+F)...")}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => onFilterChange(folded)}
          />

          <div className="ttd-tab-bar" data-testid="refining-role-chips">
            {ARTIFACT_ROLE_CHIPS.map((chip) => (
              <button key={chip.id} type="button" className={`ttd-v1-tab ${selectedRole === chip.id ? "ttd-v1-tab-active" : ""}`} style={COMPACT_CHIP_STYLE} data-testid={`refining-role-${chip.id}`} onClick={() => setSelectedRole(chip.id)}>
                {uiText(lang, chip.en, chip.vi, chip.zh)}
              </button>
            ))}
          </div>

          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Forge Tier (T0–T4)", "Bậc rèn (T0–T4)", "炼制品阶 (T0–T4)")}</span>
            <div style={FILTER_ROW_STYLE}>
              {[1, 2, 3, 4, 5].map((t) => (
                <button key={t} type="button" className={`ttd-v1-tab ${selectedTier === t ? "ttd-v1-tab-active" : ""}`} style={COMPACT_CHIP_STYLE} data-testid={`refining-tier-pill-${t - 1}`} onClick={() => setSelectedTier(t)}>
                  T{t - 1}
                </button>
              ))}
            </div>
          </div>

          {/* Unbound Tradeable vs Personal Soul-Imprint toggle */}
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }} data-testid="refining-forge-mode-toggle">
            <div style={FILTER_ROW_STYLE}>
              <button type="button" className={`ttd-v1-tab ${!isBoundMode ? "ttd-v1-tab-active" : ""}`} style={COMPACT_CHIP_STYLE} data-testid="btn-refining-mode-unbound" onClick={() => setIsBoundMode(false)}>
                {uiText(lang, "Unbound Tradeable", "Giao Dịch Tự Do", "可交易")}
              </button>
              <button type="button" className={`ttd-v1-tab ${isBoundMode ? "ttd-v1-tab-active" : ""}`} style={COMPACT_CHIP_STYLE} data-testid="btn-refining-mode-personal" onClick={() => setIsBoundMode(true)}>
                {uiText(lang, "Personal Soul-Imprint", "Hồn Ấn Cá Nhân", "个人魂印")}
              </button>
            </div>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: isBoundMode ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)", fontWeight: isBoundMode ? 700 : 400 }} data-testid="refining-mode-savings">
              {fuel.personalSavingsLt > 0
                ? uiText(lang, isBoundMode ? `Saves ${fuel.personalSavingsLt} LT` : `Imprint saves ${fuel.personalSavingsLt} LT`, isBoundMode ? `Tiết kiệm ${fuel.personalSavingsLt} LT` : `Hồn ấn tiết kiệm ${fuel.personalSavingsLt} LT`, isBoundMode ? `省 ${fuel.personalSavingsLt} 灵石` : `魂印可省 ${fuel.personalSavingsLt} 灵石`)
                : ""}
            </span>
          </div>

          {roleFilteredRecipes.length === 0 ? (
            <div style={NOTICE_STYLE}>{uiText(lang, "No bases match your filter.", "Không tìm thấy phôi phù hợp.", "没有符合筛选条件的器型。")}</div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4, flex: 1, minHeight: 350, maxHeight: 500, overflowY: "auto", paddingRight: 2 }} data-testid="refining-base-list">
              {roleFilteredRecipes.map((row) => {
                const rowScaled = computeTierScaledForgePreview(row, selectedTier);
                const rowRate = Math.max(0, Math.min(100, rowScaled.successRate * 100));
                const rowIsBase = row.category.trim().toLowerCase() === "forge";
                const isSelected = activeForgeRecipe?.recipe_id === row.recipe_id;
                const meta = baseMetaMap.get(row.recipe_id);
                return (
                  <button
                    key={row.recipe_id}
                    type="button"
                    data-testid={`refining-recipe-${row.recipe_id}`}
                    onClick={() => { setSelectedRecipeId(row.recipe_id); if (VALID_ARTIFACT_BASES.includes(row.recipe_id)) setSelectedBase(row.recipe_id); }}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 8,
                      width: "100%",
                      textAlign: "left",
                      padding: "6px 8px",
                      borderRadius: 2,
                      border: isSelected ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: isSelected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
                      color: "var(--ttd-ink-dark)",
                      cursor: "pointer",
                    }}
                  >
                    <span style={{ ...REFINING_SOCKET_STYLE, width: 30, height: 30 }}>
                      <img src={resolveRecipeIcon(row)} alt="" width={24} height={24} decoding="sync" style={{ objectFit: "contain" }} />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-compact)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{row.name}</div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {rowIsBase ? uiText(lang, "Base Shape", "Phôi Cơ Bản", "基础器型") : row.known ? uiText(lang, "Known", "Đã học", "已掌握") : uiText(lang, "Locked", "Chưa học", "未解锁")}
                        {meta !== undefined ? ` · ATK ${formatNum(meta.attack, 0)} / DEF ${formatNum(meta.defense, 0)}` : ""}
                      </div>
                    </div>
                    <div style={{ textAlign: "right", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}>
                      <div style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 4 }}>
                        <span>T{Math.max(0, rowScaled.displayTier - 1)} ·</span>
                        <SpiritStoneAmount amount={rowScaled.kilnFeeLt} mode="icon_unit" size={14} />
                      </div>
                      <div style={{ color: rowRate >= 65 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)" }}>{formatNum(rowRate, 0)}%</div>
                    </div>
                  </button>
                );
              })}
            </div>
          )}
        </section>

        <section style={PANEL_SECTION_STYLE} data-testid="refining-structural-materials">
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
            <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
              {uiText(lang, "Structural Materials", "Nguyên Liệu Cấu Trúc", "主材槽位")} ({selectedMaterials.length})
            </span>
            <div style={FILTER_ROW_STYLE}>
              {onAutoFillMaterials !== undefined && (
                <button type="button" className="ttd-wood-btn" disabled={busyCmd || autoFillIds.length === 0} data-testid="btn-refining-auto-fill" onClick={() => onAutoFillMaterials(autoFillIds)}>
                  {uiText(lang, "Auto-Fill", "Tự Chọn", "自动填材")}
                </button>
              )}
              {onPickMaterial !== undefined && (
                <button type="button" className="ttd-wood-btn" disabled={busyCmd} onClick={onPickMaterial}>
                  {uiText(lang, "Add Material", "Thêm Vật Liệu", "添加材料")}
                </button>
              )}
              {onClearMaterials !== undefined && selectedMaterials.length > 0 && (
                <button type="button" className="ttd-wood-btn" disabled={busyCmd} onClick={onClearMaterials}>
                  {uiText(lang, "Clear All", "Xóa Hết", "清空")}
                </button>
              )}
            </div>
          </div>
          <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
          {groupedMaterials.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {autoFillEnabled
                ? uiText(lang, "No materials slotted. Click Auto-Fill or Add Material.", "Chưa đặt nguyên liệu. Nhấn Tự Chọn hoặc Thêm Vật Liệu.", "尚未置入材料，点击自动填材或添加材料。")
                : uiText(lang, "Acquire structural materials from Market or Exploration to forge.", "Hãy tìm nguyên liệu cấu trúc từ Phường Thị hoặc Thám Hiểm để khai lò.", "请先通过坊市或探索获取主材后再开炉。")}
            </div>
          ) : (
            <div style={FILTER_ROW_STYLE}>
              {groupedMaterials.map(([mid, count]) => {
                const mat = itemById?.get(mid);
                const matLabel = mat?.name ?? humanizeSlug(mid);
                const matIcon = resolveItemIcon(mat?.template_id ?? mid, mat?.kind ?? "material", mat?.element ?? null, mat?.rarity ?? null);
                return (
                  <button
                    key={mid}
                    type="button"
                    className="ttd-wood-btn"
                    style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => (onAdjustMaterial !== undefined && count > 1 ? onAdjustMaterial(mid, -1) : onRemoveMaterial(mid))}
                    {...createTooltipTriggerProps({
                      entityKey: `ui:refining:mat:${mid}`,
                      inlineFallback: buildInlineTooltip(`ui:refining:mat:${mid}`, matLabel, uiText(lang, "Click to remove from furnace.", "Nhấn để gỡ khỏi lò.", "点击移出。")),
                    })}
                  >
                    <img src={matIcon} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                    <span>{matLabel}{count > 1 ? ` ×${count}` : ""}</span>
                    {count > 1 ? <span aria-hidden="true">(-1)</span> : <InlineSymbol id="cross_no" size={14} />}
                  </button>
                );
              })}
            </div>
          )}

          {blueprintScrolls.length > 0 && (
            <div style={{ ...FILTER_ROW_STYLE, paddingTop: 6, borderTop: "1px solid var(--ttd-parchment-border)" }} data-testid="refining-owned-blueprints">
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Owned Blueprints:", "Đồ phổ đang giữ:", "持有图谱：")}</span>
              {blueprintScrolls.map((scroll) => (
                <button key={scroll.id} type="button" className="ttd-wood-btn" disabled={busyCmd} data-testid={`btn-learn-blueprint-${scroll.id}`} onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "refining_op", op: "learn_blueprint", item_id: scroll.id, recipe_id: scroll.template_id ?? scroll.id, tier: null, material_ids: [], extra_key: null }))}>
                  {uiText(lang, `Learn ${scroll.name}`, `Học ${scroll.name}`, `学习${scroll.name}`)}
                </button>
              ))}
            </div>
          )}
        </section>
      </div>

      <RefiningForgePreviewPane
        activeRecipe={rec}
        selectedBase={selectedBase}
        selectedTier={selectedTier}
        baseMeta={activeBaseMeta}
        playerBalance={playerBalance}
        selectedMaterialsCount={selectedMaterials.length}
        selectedMaterialItems={selectedMaterialItems}
        variantElem={selectedVariantElem}
        isBoundMode={isBoundMode}
        crafter={effectiveCrafter}
        confirmCheck={confirmCheck}
        armedConfirm={armedConfirm}
        onConfirmCommit={() => { setArmedConfirm(false); dispatchForge(); }}
        onCancelConfirm={() => setArmedConfirm(false)}
        variantControlSlot={variantControlSlot}
        onCustomNameCommit={onCustomNameCommit}
        matchingScroll={matchingScroll}
        busyCmd={busyCmd}
        onLearnMatchingScroll={rec !== null && matchingScroll !== null ? () => void onRunAction(() => dispatchWindowCommand({ kind: "refining_op", op: "learn_blueprint", item_id: matchingScroll.id, recipe_id: rec.recipe_id, tier: displayTier, material_ids: [], extra_key: null })) : null}
        lang={lang}
        commitSlot={
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
            <span data-testid="refining-forge-status-text" style={{ fontSize: "var(--ttd-text-xs)", color: canForge ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>
              {canForge && rec !== null
                ? uiText(lang, `Ready to forge ${rec.name} (T${zeroTier}) with ${selectedMaterials.length} material(s).`, `Sẵn sàng khai lò ${rec.name} (T${zeroTier}) với ${selectedMaterials.length} nguyên liệu.`, `就绪：以 ${selectedMaterials.length} 件主材开炉炼制 ${rec.name}（T${zeroTier}）。`)
                : forgeBlockReason}
            </span>
            <span
              tabIndex={0}
              style={{ display: "inline-flex" }}
              {...createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:refining:forge-commit:${rec?.recipe_id ?? selectedBase}`,
                inlineFallback: buildInlineTooltip(
                  `ui:refining:forge-commit:${rec?.recipe_id ?? selectedBase}`,
                  rec !== null ? rec.name : uiText(lang, "Custom Forge", "Rèn Tùy Biến", "自定义炼器"),
                  forgeBlockReason ?? uiText(lang, "Ignite furnace with selected materials.", "Khai lò với nguyên liệu đã chọn.", "以所选主材开炉炼制。"),
                ),
              })}
            >
              <button
                type="button"
                className="ttd-btn ttd-btn-commit"
                disabled={busyCmd || !canForge}
                data-testid="btn-refining-custom-forge"
                onClick={() => {
                  if (confirmCheck.required) {
                    setArmedConfirm(true);
                    return;
                  }
                  dispatchForge();
                }}
              >
                {rec !== null ? uiText(lang, `Ignite Furnace · ${rec.name}`, `Khai Lò · ${rec.name}`, `开炉炼制 · ${rec.name}`) : uiText(lang, "Custom Forge", "Rèn Tùy Biến", "自定义炼器")}
              </button>
            </span>
          </div>
        }
      />
    </div>
  );
}
