/**
 * Forge & Alchemy recipe table tab with painted icons, kiln fee, success gauge, and material chips.
 */

import { useState } from "react";
import type { ItemCardDto, RefiningRecipeDto } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  SECTION_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  REFINING_LT_ICON,
  REFINING_SOCKET_STYLE,
  VALID_ARTIFACT_BASES,
  resolveRecipeIcon,
} from "./refining_helpers.js";

export interface RefiningRecipesTabProps {
  readonly mode: "forge" | "alchemy";
  readonly recipes: readonly RefiningRecipeDto[];
  readonly blueprintScrolls: readonly ItemCardDto[];
  readonly selectedMaterials: readonly string[];
  readonly itemById?: ReadonlyMap<string, ItemCardDto>;
  readonly onRemoveMaterial: (id: string) => void;
  readonly onFilterChange: (folded: string) => void;
  readonly customName: string;
  readonly onCustomNameCommit: (val: string) => void;
  readonly busyCmd: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "alchemy" | "refining" | "craft_masterwork",
    sfxCue?: "craft_forge" | "craft_pill",
  ) => Promise<void>;
}

/** Displays filtered Forge or Alchemy recipes with real painted icons and success-rate gauges. */
export function RefiningRecipesTab({
  mode,
  recipes,
  blueprintScrolls,
  selectedMaterials,
  itemById,
  onRemoveMaterial,
  onFilterChange,
  customName,
  onCustomNameCommit,
  busyCmd,
  lang,
  onRunAction,
}: RefiningRecipesTabProps) {
  const [selectedBase, setSelectedBase] = useState<string>(VALID_ARTIFACT_BASES[0] ?? "phi_kiem");
  const [selectedTier, setSelectedTier] = useState<number>(1);
  return (
    <section style={SECTION_STYLE}>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center" }}>
        <UncontrolledTextInput
          id="refining-recipe-search"
          type="search"
          className="ttd-input"
          ariaLabel={uiText(lang, "Search recipes", "Tìm công thức")}
          placeholder={uiText(lang, "Filter blueprints...", "Lọc đồ phổ...")}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => onFilterChange(folded)}
        />
        {mode === "forge" && (
          <>
            <select
              className="ttd-input"
              style={{ flex: "none", width: 132 }}
              value={selectedBase}
              aria-label={uiText(lang, "Artifact base design", "Mẫu pháp bảo gốc")}
              data-testid="refining-base-select"
              onChange={(ev) => setSelectedBase(ev.target.value)}
            >
              {VALID_ARTIFACT_BASES.map((baseId) => (
                <option key={baseId} value={baseId}>
                  {humanizeSlug(baseId)}
                </option>
              ))}
            </select>
            <select
              className="ttd-input"
              style={{ flex: "none", width: 64 }}
              value={selectedTier}
              aria-label={uiText(lang, "Forge tier", "Bậc rèn")}
              onChange={(ev) => setSelectedTier(Math.max(1, Math.min(5, Number(ev.target.value) || 1)))}
            >
              {[1, 2, 3, 4, 5].map((t) => (
                <option key={t} value={t}>
                  T{t}
                </option>
              ))}
            </select>
            <UncontrolledTextInput
              id="refining-custom-name"
              className="ttd-input"
              ariaLabel={uiText(lang, "Custom inscription note", "Ghi chú khắc tên")}
              placeholder={uiText(lang, "Inscription note (optional)...", "Khắc hiệu (tùy chọn)...")}
              onCommit={onCustomNameCommit}
            />
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busyCmd}
              data-testid="btn-refining-custom-forge"
              onClick={() =>
                void onRunAction(
                  () =>
                    dispatchWindowCommand({
                      kind: "refining_op",
                      op: "custom_forge",
                      item_id: null,
                      recipe_id: selectedBase,
                      tier: selectedTier,
                      material_ids: [...selectedMaterials],
                      extra_key: customName.trim().length > 0 ? customName.trim() : null,
                    }),
                  "refining",
                  "craft_forge",
                )
              }
            >
              {uiText(lang, "Custom Forge", "Rèn Tùy Biến")}
            </button>
          </>
        )}
      </div>

      {selectedMaterials.length > 0 && (
        <div style={FILTER_ROW_STYLE}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials:", "Nguyên liệu:")}</span>
          {selectedMaterials.map((mid) => {
            const mat = itemById?.get(mid);
            const matLabel = mat?.name ?? humanizeSlug(mid);
            const matIcon = resolveItemIcon(mat?.template_id ?? mid, mat?.kind ?? "material", mat?.element ?? null, mat?.rarity ?? null);
            return (
              <button
                key={mid}
                type="button"
                className="ttd-btn ttd-btn-compact"
                style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }}
                onClick={() => onRemoveMaterial(mid)}
              >
                <img src={matIcon} alt="" aria-hidden="true" width={14} height={14} />
                <span>{matLabel} ✕</span>
              </button>
            );
          })}
        </div>
      )}

      {mode === "forge" && blueprintScrolls.length > 0 && (
        <div style={FILTER_ROW_STYLE} data-testid="refining-owned-blueprints">
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Owned Blueprints:", "Đồ phổ đang giữ:")}</span>
          {blueprintScrolls.map((scroll) => (
            <button
              key={scroll.id}
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busyCmd}
              data-testid={`btn-learn-blueprint-${scroll.id}`}
              onClick={() =>
                void onRunAction(() =>
                  dispatchWindowCommand({
                    kind: "refining_op",
                    op: "learn_blueprint",
                    item_id: scroll.id,
                    recipe_id: scroll.template_id ?? scroll.id,
                    tier: null,
                    material_ids: [],
                    extra_key: null,
                  }),
                )
              }
            >
              {uiText(lang, `Learn ${scroll.name}`, `Học ${scroll.name}`)}
            </button>
          ))}
        </div>
      )}

      {recipes.length === 0 ? (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No recipes match your filter.", "Không tìm thấy công thức phù hợp.")}
        </div>
      ) : (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Recipe", "Công thức")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Tier", "Bậc")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
                    <img src={REFINING_LT_ICON} alt="" aria-hidden="true" width={11} height={11} />
                    {uiText(lang, "Kiln Fee", "Phí lò")}
                  </span>
                </th>
                <th style={{ ...TABLE_CELL_STYLE, minWidth: 110, textAlign: "right" }}>
                  {uiText(lang, "Success Rate", "Tỷ lệ")}
                </th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Action", "Thao tác")}</th>
              </tr>
            </thead>
            <tbody>
              {recipes.map((rec) => {
                const displayTier = Math.max(1, Math.min(5, rec.tier));
                const ratePct = Math.max(0, Math.min(100, rec.success_rate * 100));
                const isNamedBlueprintRow = rec.category.trim().toLowerCase() === "named_forge";
                const matchingScroll =
                  blueprintScrolls.find((s) => s.template_id === rec.recipe_id) ?? null;
                return (
                  <tr key={rec.recipe_id} data-testid={`refining-recipe-${rec.recipe_id}`}>
                    <td style={TABLE_CELL_STYLE}>
                      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                        <span style={{ ...REFINING_SOCKET_STYLE, width: 34, height: 34 }}>
                          <img
                            src={resolveRecipeIcon(rec)}
                            alt={rec.name}
                            width={28}
                            height={28}
                            style={{ objectFit: "contain" }}
                          />
                        </span>
                        <div>
                          <div style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>{rec.name}</div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            {humanizeSlug(rec.category)} ·{" "}
                            {rec.known ? uiText(lang, "Known", "Đã học") : uiText(lang, "Locked", "Chưa học")}
                          </div>
                        </div>
                      </div>
                    </td>
                    <td style={TABLE_CELL_STYLE}>T{displayTier}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                      {formatLt(rec.kiln_fee_lt)}
                    </td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                      <div style={{ display: "flex", flexDirection: "column", gap: 3, alignItems: "flex-end" }}>
                        <span
                          style={{
                            color: ratePct >= 65 ? "var(--ttd-jade)" : "var(--ttd-ink-gilt)",
                            fontWeight: 600,
                            fontSize: "var(--ttd-text-xs)",
                          }}
                        >
                          {formatNum(ratePct, 0)}%
                        </span>
                        <div className="ttd-kit-bar-trough" style={{ width: 88, height: 8 }}>
                          <div
                            style={{
                              height: "100%",
                              width: `${ratePct.toFixed(0)}%`,
                              backgroundColor:
                                ratePct >= 65
                                  ? "var(--ttd-cult-bar-fill)"
                                  : "var(--ttd-brass-bright)",
                              borderRadius: 2,
                            }}
                          />
                        </div>
                      </div>
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      <div style={FILTER_ROW_STYLE}>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          disabled={busyCmd || !rec.known}
                          title={
                            !rec.known
                              ? uiText(lang, "Learn the matching blueprint or reach the required level first.", "Cần học đồ phổ trước khi luyện.")
                              : undefined
                          }
                          onClick={() =>
                            void onRunAction(
                              () =>
                                dispatchWindowCommand(
                                  mode === "alchemy"
                                    ? {
                                        kind: "craft_action",
                                        action: "craft",
                                        recipe_id: rec.recipe_id,
                                        qty: 1,
                                        target_item_id: null,
                                      }
                                    : {
                                        kind: "refining_op",
                                        // Base designs (`category === "forge"`) route to `custom_forge`; named blueprints use `named_forge`.
                                        op: isNamedBlueprintRow ? "named_forge" : "custom_forge",
                                        item_id: null,
                                        recipe_id: rec.recipe_id,
                                        tier: isNamedBlueprintRow ? displayTier : selectedTier,
                                        material_ids: [...selectedMaterials],
                                        extra_key: customName.trim().length > 0 ? customName.trim() : null,
                                      },
                                ),
                              mode === "alchemy" ? "alchemy" : "refining",
                              mode === "alchemy" ? "craft_pill" : "craft_forge",
                            )
                          }
                        >
                          {uiText(lang, "Craft", "Luyện")}
                        </button>
                        {(isNamedBlueprintRow || matchingScroll !== null) && (
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd || matchingScroll === null}
                            title={
                              matchingScroll === null
                                ? uiText(lang, "Requires owning the matching blueprint scroll.", "Cần sở hữu đồ phổ tương ứng trong hành trang.")
                                : undefined
                            }
                            onClick={() => {
                              if (matchingScroll === null) return;
                              void onRunAction(() =>
                                dispatchWindowCommand({
                                  kind: "refining_op",
                                  op: "learn_blueprint",
                                  item_id: matchingScroll.id,
                                  recipe_id: rec.recipe_id,
                                  tier: displayTier,
                                  material_ids: [],
                                  extra_key: null,
                                }),
                              );
                            }}
                          >
                            {uiText(lang, "Learn", "Học")}
                          </button>
                        )}
                      </div>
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
