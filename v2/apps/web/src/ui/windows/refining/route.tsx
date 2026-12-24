/**
 * Auto-registered `refining` full-screen warm-parchment 4-tab Artifact Refining & Alchemy
 * workshop (`Forge`, `Alchemy`, `Temper & Nurture`, `Named Forge`) backed by
 * `ViewReq::RefiningDetail`.
 *
 * Uses `IllustratedFrame`, `BuildPreflightStrip`, painted `artifact_*.png` /
 * `resolveItemIcon` sockets, kiln success gauges, `NonCombatFxController`
 * (`heal_golden_furnace` / `craft_masterwork` flipbooks), and audio cues.
 */

import { useEffect, useRef, useState } from "react";
import type { InventoryView, RefiningDetailView } from "@ttd/bridge-types";
import { useSimSession } from "../../hud/use_world_session.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { BuildPreflightStrip, type PreflightBadgeItem } from "../../components/BuildPreflightStrip.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  formatLt,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  REFINING_BANNER_ID,
  REFINING_FORGE_ICON,
  REFINING_LT_ICON,
  REFINING_SCREEN_STYLE,
  REFINING_TABS,
  isAlchemyRecipe,
  type RefiningTabId,
} from "./refining_helpers.js";
import { RefiningRecipesTab } from "./RefiningRecipesTab.js";
import { RefiningKilnAndNamedTab } from "./RefiningKilnAndNamedTab.js";
import { RefiningItemsTab } from "./RefiningItemsTab.js";

export const route: WindowRouteMeta = {
  kind: "refining",
  surface: "full_screen",
  hotkey: "f",
  titleKey: "ui.refining.title",
};

function RefiningScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [tab, setTab] = useState<RefiningTabId>("recipes");
  const [recipeFilterFolded, setRecipeFilterFolded] = useState("");
  const [customName, setCustomName] = useState("");
  const [selectedMaterials, setSelectedMaterials] = useState<readonly string[]>([]);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  useEffect(() => {
    const controller = new NonCombatFxController(false);
    fxRef.current = controller;
    if (fxStageRef.current !== null) controller.attachOverlay(fxStageRef.current);
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  const query = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>(
    "refining_detail",
    { kind: "refining_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "refining_blueprints_inv",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 200 },
  );

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "alchemy" | "refining" | "craft_masterwork",
    sfxCue?: "craft_forge" | "craft_pill",
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (fxCue !== undefined && fxRef.current !== null) {
        fxRef.current.trigger(fxCue, { intensity: 0.85, durationSec: 1.2 }, performance.now());
        fxRef.current.advance(0.18);
      }
      query.refetch();
      invQuery.refetch();
    } else {
      playGameSfx("sfx_refine_crack_fail");
    }
  };

  const data = query.data;
  const blueprintScrolls = (invQuery.data?.items ?? []).filter((it) =>
    it.kind.toLowerCase().includes("blueprint"),
  );
  const allRecipes = data?.recipes ?? [];
  const filteredRecipes = allRecipes.filter((r) => {
    const tabMatches = tab === "alchemy" ? isAlchemyRecipe(r) : !isAlchemyRecipe(r);
    if (!tabMatches && allRecipes.some((x) => (tab === "alchemy" ? isAlchemyRecipe(x) : !isAlchemyRecipe(x)))) {
      return false;
    }
    if (recipeFilterFolded.length === 0) return true;
    return `${r.name} ${r.category} ${r.recipe_id}`.toLowerCase().includes(recipeFilterFolded);
  });

  const handlePickMaterial = (): void => {
    playUiCue("window_open");
    openOverlay("material_picker", "", {
      mode: "material",
      title: uiText(lang, "Select Refining Material", "Chọn Nguyên Liệu Luyện Khí"),
      onSelect: (id: string) => {
        setSelectedMaterials((prev) => (prev.includes(id) ? prev : [...prev, id]));
      },
    });
  };

  const preflightItems: PreflightBadgeItem[] = [];
  if (data !== null) {
    preflightItems.push({
      id: "blueprints",
      label: uiText(
        lang,
        `${data.known_blueprint_count} Blueprints`,
        `${data.known_blueprint_count} Đồ Phổ`,
      ),
      tone: data.known_blueprint_count > 0 ? "ok" : "warn",
      icon: data.known_blueprint_count > 0 ? "ok" : "warn",
    });
    preflightItems.push({
      id: "materials",
      label: uiText(
        lang,
        `${selectedMaterials.length} Slotted Materials`,
        `${selectedMaterials.length} Nguyên Liệu`,
      ),
      tone: selectedMaterials.length > 0 ? "ok" : "neutral",
      icon: selectedMaterials.length > 0 ? "ok" : "warn",
    });
    preflightItems.push({
      id: "kiln_state",
      label:
        data.active_multi_job !== null
          ? uiText(lang, `Kiln Step ${data.multi_step_index}`, `Lò Bước ${data.multi_step_index}`)
          : uiText(lang, "Furnace Idle", "Lò Đang Rảnh"),
      tone: data.active_multi_job !== null ? "warn" : "ok",
      icon: data.active_multi_job !== null ? "warn" : "ok",
    });
  }

  return (
    <div
      ref={fxStageRef}
      className="ttd-parchment-window"
      style={REFINING_SCREEN_STYLE}
      data-testid="window-refining"
    >
      <WindowTooltipPortal />

      <div style={{ ...LIST_STACK_STYLE, position: "relative", zIndex: 10 }}>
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
            <IllustratedFrame
              title={uiText(lang, "Refining & Alchemy Furnace", "Luyện Khí & Đan Lô")}
              subtitle={uiText(
                lang,
                "Forge diagrams, alchemy pills, custom/named artifacts, tempering & natal attunement.",
                "Rèn theo đồ phổ, luyện đan, rèn danh bảo, tôi luyện và tế luyện bản mệnh.",
              )}
              iconUrl={REFINING_FORGE_ICON}
              bannerId={REFINING_BANNER_ID}
              compact
              headerAction={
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
              }
            >
              <div
                style={{
                  display: "grid",
                  gridTemplateColumns: "repeat(auto-fit, minmax(150px, 1fr))",
                  gap: 6,
                }}
              >
                <div style={KPI_BOX_STYLE}>
                  <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                    <img src={REFINING_LT_ICON} alt="" aria-hidden="true" width={12} height={12} />
                    {uiText(lang, "Player Balance", "Linh thạch")}
                  </span>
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

              <BuildPreflightStrip
                items={preflightItems}
                lang={lang}
                compact
                testId="refining-preflight"
              />

              <div style={FILTER_ROW_STYLE}>
                {REFINING_TABS.map((t) => (
                  <button
                    key={t.id}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${tab === t.id ? "ttd-btn-active" : ""}`}
                    style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                    data-testid={t.testId}
                    onClick={() => {
                      playUiCue("tab_switch");
                      setTab(t.id);
                    }}
                  >
                    <img src={t.icon} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
                    {uiText(lang, t.en, t.vi)}
                  </button>
                ))}
              </div>
            </IllustratedFrame>

            {(tab === "recipes" || tab === "alchemy") && (
              <RefiningRecipesTab
                mode={tab === "alchemy" ? "alchemy" : "forge"}
                recipes={filteredRecipes}
                blueprintScrolls={blueprintScrolls}
                selectedMaterials={selectedMaterials}
                onRemoveMaterial={(mid) =>
                  setSelectedMaterials((prev) => prev.filter((x) => x !== mid))
                }
                onFilterChange={setRecipeFilterFolded}
                customName={customName}
                onCustomNameCommit={setCustomName}
                busyCmd={busyCmd}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "kiln" && (
              <RefiningKilnAndNamedTab
                data={data}
                selectedMaterials={selectedMaterials}
                onRemoveMaterial={(mid) =>
                  setSelectedMaterials((prev) => prev.filter((x) => x !== mid))
                }
                onPickMaterial={handlePickMaterial}
                customName={customName}
                onCustomNameCommit={setCustomName}
                busyCmd={busyCmd}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "items" && (
              <RefiningItemsTab
                items={data.items}
                recipes={data.recipes}
                selectedMaterials={selectedMaterials}
                busyCmd={busyCmd}
                lang={lang}
                onRunAction={runAction}
              />
            )}
          </>
        )}
      </div>
    </div>
  );
}

export default RefiningScreen;
