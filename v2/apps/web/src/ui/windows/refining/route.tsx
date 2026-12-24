/**
 * Auto-registered `refining` full-screen view backed by live `ViewReq::RefiningDetail`.
 *
 * Covers alchemy/forge recipes, custom & named forging (with Vietnamese-safe
 * `<UncontrolledTextInput>`), multi-step kiln controls, tier-raise, temper, elevate,
 * nurture, natal attune, and reusable `material_picker` overlay integration.
 */

import { useState, type CSSProperties } from "react";
import type { RefiningDetailView } from "@ttd/bridge-types";
import { useSimSession } from "../../hud/use_world_session.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceholderArt,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatNum,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "refining",
  surface: "full_screen",
  hotkey: "f",
  titleKey: "ui.refining.title",
};

type RefiningTab = "recipes" | "kiln" | "items";

const SCREEN_STYLE: CSSProperties = {
  height: "100%",
  overflowY: "auto",
  padding: 14,
  display: "flex",
  flexDirection: "column",
  gap: 12,
  backgroundColor: "var(--ttd-rosewood)",
};

function RefiningScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const [tab, setTab] = useState<RefiningTab>("recipes");
  const [recipeFilterFolded, setRecipeFilterFolded] = useState("");
  const [customName, setCustomName] = useState("");
  const [selectedMaterials, setSelectedMaterials] = useState<readonly string[]>([]);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>(
    "refining_detail",
    { kind: "refining_detail" },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
    }
  };

  const data = query.data;
  const filteredRecipes = (data?.recipes ?? []).filter((r) => {
    if (recipeFilterFolded.length === 0) return true;
    const hay = `${r.name} ${r.category} ${r.recipe_id}`.toLowerCase();
    return hay.includes(recipeFilterFolded);
  });

  const handlePickMaterial = (): void => {
    openOverlay("material_picker", "", {
      mode: "material",
      title: uiText(lang, "Select Refining Material", "Chọn Nguyên Liệu Luyện Khí"),
      onSelect: (id: string) => {
        setSelectedMaterials((prev) => (prev.includes(id) ? prev : [...prev, id]));
      },
    });
  };

  return (
    <div style={SCREEN_STYLE} data-testid="window-refining">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="refining-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading Refining Furnace...", "Đang tải Luyện Đan / Luyện Khí...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
              <PlaceholderArt width={56} height={56} label="KILN" />
              <div style={{ flex: 1, minWidth: 200 }}>
                <h2
                  style={{
                    margin: 0,
                    fontFamily: "var(--ttd-font-heading)",
                    fontSize: "var(--ttd-text-title)",
                    color: "var(--ttd-brass)",
                  }}
                >
                  {uiText(lang, "Refining & Alchemy Furnace", "Luyện Khí & Đan Lô")}
                </h2>
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(
                    lang,
                    "Forge diagrams, custom/named artifacts, multi-step kiln firing, tier raise, temper & natal attunement.",
                    "Rèn theo đồ phổ, rèn tùy biến/đặt tên, lò nhiều bước, thăng bậc, tôi luyện và tế luyện bản mệnh.",
                  )}
                </div>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid="btn-refining-pick-material"
                  onClick={handlePickMaterial}
                >
                  {uiText(
                    lang,
                    `Pick Materials (${selectedMaterials.length})`,
                    `Chọn Nguyên Liệu (${selectedMaterials.length})`,
                  )}
                </button>
              </div>
            </div>

            <div style={{ ...STAT_GRID_STYLE, gridTemplateColumns: "repeat(4, minmax(0, 1fr))" }}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Player Balance", "Linh thạch")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="refining-balance">
                  {formatLt(data.player_balance)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Known Blueprints", "Đồ phổ đã học")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="refining-blueprint-count">
                  {data.known_blueprint_count}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Active Kiln Job", "Lò đang chạy")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {data.active_multi_job ?? uiText(lang, "Idle", "Rảnh")}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Kiln Step", "Bước hiện tại")}</span>
                <span style={KPI_VALUE_STYLE}>{data.multi_step_index}</span>
              </div>
            </div>

            <div style={FILTER_ROW_STYLE}>
              {([
                { id: "recipes", en: "Recipes & Forge", vi: "Công Thức & Rèn" },
                { id: "kiln", en: "Multi-Step Kiln", vi: "Lò Nhiều Bước" },
                { id: "items", en: "Upgrade & Natal", vi: "Nâng Cấp & Bản Mệnh" },
              ] as const).map((t) => (
                <button
                  key={t.id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${tab === t.id ? "ttd-btn-active" : ""}`}
                  data-testid={`refining-tab-${t.id}`}
                  onClick={() => setTab(t.id)}
                >
                  {uiText(lang, t.en, t.vi)}
                </button>
              ))}
            </div>
          </section>

          {tab === "recipes" && (
            <section style={SECTION_STYLE}>
              <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center" }}>
                <UncontrolledTextInput
                  id="refining-recipe-search"
                  type="search"
                  className="ttd-input"
                  ariaLabel={uiText(lang, "Search recipes", "Tìm công thức")}
                  placeholder={uiText(lang, "Filter blueprints...", "Lọc đồ phổ...")}
                  debounceMs={80}
                  onDebouncedChange={(_raw, folded) => setRecipeFilterFolded(folded)}
                />
                <UncontrolledTextInput
                  id="refining-custom-name"
                  className="ttd-input"
                  ariaLabel={uiText(lang, "Custom artifact name", "Tên pháp bảo tùy chọn")}
                  placeholder={uiText(lang, "Named forge label...", "Tên đặt khi rèn...")}
                  onCommit={(val) => setCustomName(val)}
                />
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "refining_op",
                        op: customName.length > 0 ? "named_forge" : "custom_forge",
                        item_id: null,
                        recipe_id: filteredRecipes[0]?.recipe_id ?? null,
                        tier: filteredRecipes[0]?.tier ?? 1,
                        material_ids: [...selectedMaterials],
                        extra_key: customName.length > 0 ? customName : null,
                      }),
                    )
                  }
                >
                  {customName.length > 0
                    ? uiText(lang, "Named Forge", "Rèn Đặt Tên")
                    : uiText(lang, "Custom Forge", "Rèn Tùy Biến")}
                </button>
              </div>

              {selectedMaterials.length > 0 && (
                <div style={FILTER_ROW_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Materials:", "Nguyên liệu:")}</span>
                  {selectedMaterials.map((mid) => (
                    <button
                      key={mid}
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
                      onClick={() => setSelectedMaterials((prev) => prev.filter((x) => x !== mid))}
                    >
                      {mid} ✕
                    </button>
                  ))}
                </div>
              )}

              {filteredRecipes.length === 0 ? (
                <div style={NOTICE_STYLE}>
                  {uiText(lang, "No recipes match your filter.", "Không tìm thấy công thức phù hợp.")}
                </div>
              ) : (
                <table style={TABLE_STYLE}>
                  <thead>
                    <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-gilt)" }}>
                      <th style={TABLE_CELL_STYLE}>{uiText(lang, "Recipe", "Công thức")}</th>
                      <th style={TABLE_CELL_STYLE}>{uiText(lang, "Tier", "Bậc")}</th>
                      <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Kiln Fee", "Phí lò")}</th>
                      <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Rate", "Tỷ lệ")}</th>
                      <th style={TABLE_CELL_STYLE}>{uiText(lang, "Action", "Thao tác")}</th>
                    </tr>
                  </thead>
                  <tbody>
                    {filteredRecipes.map((rec) => (
                      <tr key={rec.recipe_id} data-testid={`refining-recipe-${rec.recipe_id}`}>
                        <td style={TABLE_CELL_STYLE}>
                          <div style={{ color: "var(--ttd-parchment)", fontWeight: 600 }}>{rec.name}</div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                            {humanizeSlug(rec.category)} · {rec.known ? uiText(lang, "Known", "Đã học") : uiText(lang, "Locked", "Chưa học")}
                          </div>
                        </td>
                        <td style={TABLE_CELL_STYLE}>T{rec.tier}</td>
                        <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-amber-wood)" }}>
                          {formatLt(rec.kiln_fee_lt)}
                        </td>
                        <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-jade)" }}>
                          {formatNum(rec.success_rate * 100, 0)}%
                        </td>
                        <td style={TABLE_CELL_STYLE}>
                          <div style={FILTER_ROW_STYLE}>
                            <button
                              type="button"
                              className="ttd-btn ttd-btn-compact ttd-btn-commit"
                              disabled={busyCmd}
                              onClick={() =>
                                void runAction(() =>
                                  dispatchWindowCommand({
                                    kind: "craft_action",
                                    action: "craft",
                                    recipe_id: rec.recipe_id,
                                    qty: 1,
                                    target_item_id: null,
                                  }),
                                )
                              }
                            >
                              {uiText(lang, "Craft", "Luyện")}
                            </button>
                            <button
                              type="button"
                              className="ttd-btn ttd-btn-compact"
                              disabled={busyCmd}
                              onClick={() =>
                                void runAction(() =>
                                  dispatchWindowCommand({
                                    kind: "refining_op",
                                    op: "learn_blueprint",
                                    item_id: null,
                                    recipe_id: rec.recipe_id,
                                    tier: rec.tier,
                                    material_ids: [],
                                    extra_key: null,
                                  }),
                                )
                              }
                            >
                              {uiText(lang, "Learn", "Học")}
                            </button>
                          </div>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </section>
          )}

          {tab === "kiln" && (
            <section style={SECTION_STYLE} data-testid="refining-kiln-panel">
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Multi-Step Kiln Control", "Điều Khiển Lò Nhiều Bước")}</span>
                <span style={PILL_BADGE_STYLE}>
                  {data.active_multi_job ?? uiText(lang, "No Active Session", "Chưa mở lò")}
                </span>
              </h3>
              <div style={FILTER_ROW_STYLE}>
                {(["multi_begin", "multi_step", "multi_continue", "multi_end"] as const).map((op) => (
                  <button
                    key={op}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${op === "multi_begin" ? "ttd-btn-commit" : ""}`}
                    disabled={busyCmd}
                    data-testid={`btn-refining-${op}`}
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "refining_op",
                          op,
                          item_id: null,
                          recipe_id: data.recipes[0]?.recipe_id ?? null,
                          tier: data.recipes[0]?.tier ?? 1,
                          material_ids: [...selectedMaterials],
                          extra_key: null,
                        }),
                      )
                    }
                  >
                    {humanizeSlug(op)}
                  </button>
                ))}
              </div>
            </section>
          )}

          {tab === "items" && (
            <section style={SECTION_STYLE} data-testid="refining-items-panel">
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Owned Artifacts & Upgrade Bench", "Pháp Bảo & Đài Nâng Cấp")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.items.length}</span>
              </h3>
              {data.items.length === 0 ? (
                <div style={NOTICE_STYLE}>
                  {uiText(lang, "No eligible items found in inventory.", "Chưa có vật phẩm phù hợp trong hành trang.")}
                </div>
              ) : (
                <div style={LIST_STACK_STYLE}>
                  {data.items.map((it) => (
                    <div
                      key={it.item_id}
                      style={{
                        display: "flex",
                        flexWrap: "wrap",
                        alignItems: "center",
                        justifyContent: "space-between",
                        gap: 8,
                        padding: "7px 9px",
                        border: "1px solid var(--ttd-tile-edge)",
                        borderRadius: 4,
                        backgroundColor: "var(--ttd-recess)",
                        fontSize: "var(--ttd-text-compact)",
                      }}
                    >
                      <div style={{ minWidth: 180 }}>
                        <strong style={{ color: it.is_natal ? "var(--ttd-amber-wood)" : "var(--ttd-parchment)" }}>
                          {it.name} {it.is_natal ? "★" : ""}
                        </strong>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                          {it.item_id} · T{it.tier} · G{it.grade}
                        </div>
                      </div>
                      <div style={FILTER_ROW_STYLE}>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "craft_action",
                                action: "tier_raise",
                                recipe_id: it.item_id,
                                qty: 1,
                                target_item_id: it.item_id,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Tier Raise", "Thăng bậc")}
                        </button>
                        {(
                          [
                            ["commission_tier_raise", "Commission", "Ủy thác"],
                            ["temper_affixes", "Temper", "Tôi luyện"],
                            ["elevate_grade", "Elevate", "Thăng phẩm"],
                            ["reattune_masterwork_art", "Reattune", "Điều âm"],
                            ["nurture", "Nurture", "Ôn dưỡng"],
                            ["attune_natal", "Natal", "Bản mệnh"],
                          ] as const
                        ).map(([op, en, vi]) => (
                          <button
                            key={op}
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() =>
                              void runAction(() =>
                                dispatchWindowCommand({
                                  kind: "refining_op",
                                  op,
                                  item_id: it.item_id,
                                  recipe_id: null,
                                  tier: it.tier + 1,
                                  material_ids: [...selectedMaterials],
                                  extra_key: null,
                                }),
                              )
                            }
                          >
                            {uiText(lang, en, vi)}
                          </button>
                        ))}
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </section>
          )}
        </>
      )}
    </div>
  );
}

export default RefiningScreen;
