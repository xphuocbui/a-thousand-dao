/**
 * Auto-registered `refining` full-screen warm-parchment 4-tab Artifact Refining & Alchemy
 * workshop (`Forge`, `Alchemy`, `Temper & Nurture`, `Named Forge`) backed by
 * `ViewReq::RefiningDetail`.
 *
 * Uses `IllustratedFrame`, `BuildPreflightStrip`, painted `artifact_*.png` /
 * `resolveItemIcon` sockets, kiln success gauges, `NonCombatFxController`
 * (`heal_golden_furnace` / `craft_masterwork` flipbooks), and audio cues.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type {
  InventoryView,
  ItemCardDto,
  RefiningDetailView,
  SettingsView,
  TalismanDetailView,
} from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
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
  formatLt,
  formatUserCommandError,
  uiText,
  useResolvedSection,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import { expandMaterialCounts, reconcileMaterialCounts } from "../beasts/beasts_logic.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import { usePaginatedInventory } from "../inventory/use_paginated_inventory.js";
import {
  REFINING_BANNER_ID,
  REFINING_FORGE_ICON,
  REFINING_LT_ICON,
  REFINING_SCREEN_STYLE,
  REFINING_SCROLL_STYLE,
  REFINING_TABS,
  isAlchemyRecipe,
  type RefiningTabId,
} from "./refining_helpers.js";
import { RefiningRecipesTab } from "./RefiningRecipesTab.js";
import { RefiningKilnAndNamedTab } from "./RefiningKilnAndNamedTab.js";
import { RefiningItemsTab } from "./RefiningItemsTab.js";
import { filterSealableCombatTalismans } from "./refining_logic.js";

export { filterSealableCombatTalismans };

export const route: WindowRouteMeta = {
  kind: "refining",
  surface: "full_screen",
  hotkey: "f",
  titleKey: "ui.refining.title",
};

function resolveRefiningTab(section: string | undefined): RefiningTabId {
  return section === "alchemy" || section === "items" || section === "kiln" || section === "recipes"
    ? section
    : "recipes";
}

function RefiningScreen(props: WindowRouteProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedSection = useResolvedSection("refining", props.section);
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [tab, setTab] = useState<RefiningTabId>(() => resolveRefiningTab(resolvedSection));

  useEffect(() => {
    if (resolvedSection.length > 0) {
      setTab(resolveRefiningTab(resolvedSection));
    }
  }, [resolvedSection]);
  const [recipeFilterFolded, setRecipeFilterFolded] = useState("");
  const [customName, setCustomName] = useState("");
  const [selectedMaterialCounts, setSelectedMaterialCounts] = useState<Readonly<Record<string, number>>>({});
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    if (fxStageRef.current !== null) controller.attachOverlay(fxStageRef.current);
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  const query = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>(
    "refining_detail",
    { kind: "refining_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "refining_blueprints_inv",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );
  const talQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    "refining_talisman_detail",
    { kind: "talisman_detail" },
  );
  const paginatedInv = usePaginatedInventory({
    firstPageItems: invQuery.data?.items,
    total: invQuery.data?.total ?? 0,
    pageSize: 500,
    category: null,
    revision,
  });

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
        fxRef.current.trigger(fxCue, { intensity: 0.85, durationSec: 1.2 });
      }
      query.refetch();
      invQuery.refetch();
      talQuery.refetch();
    } else {
      playGameSfx("sfx_refine_crack_fail");
    }
  };

  const invItems = paginatedInv.items;
  const itemById = useMemo(() => {
    const map = new Map<string, ItemCardDto>();
    for (const it of invItems) map.set(it.id, it);
    return map;
  }, [invItems]);

  // Prune consumed/removed material IDs and clamp counts against live stack quantities.
  useEffect(() => {
    if (invQuery.data === null) return;
    setSelectedMaterialCounts((prev) => reconcileMaterialCounts(prev, invItems));
  }, [invQuery.data, invItems]);

  const selectedMaterials = useMemo(
    () => expandMaterialCounts(selectedMaterialCounts),
    [selectedMaterialCounts],
  );

  const adjustMaterial = (id: string, delta: number): void => {
    const maxQty = Math.max(1, Math.floor(itemById.get(id)?.qty ?? 1));
    setSelectedMaterialCounts((prev) => {
      const nextQty = Math.max(0, Math.min(maxQty, (prev[id] ?? 0) + delta));
      if (nextQty <= 0) {
        if (!(id in prev)) return prev;
        const copy = { ...prev };
        delete copy[id];
        return copy;
      }
      if (prev[id] === nextQty) return prev;
      return { ...prev, [id]: nextQty };
    });
  };

  const removeMaterial = (id: string): void => {
    setSelectedMaterialCounts((prev) => {
      if (!(id in prev)) return prev;
      const copy = { ...prev };
      delete copy[id];
      return copy;
    });
  };

  const busyOrLocked = busyCmd || props.locked;
  const data = query.data;
  const blueprintScrolls = invItems.filter((it) =>
    it.kind.toLowerCase().includes("blueprint"),
  );
  const allRecipes = data?.recipes ?? [];
  const filteredRecipes = allRecipes.filter((r) => {
    const isAlch = isAlchemyRecipe(r);
    const isNamedForge = r.category.trim().toLowerCase() === "named_forge";
    const tabMatches = tab === "alchemy" ? isAlch : !isAlch && !isNamedForge;
    if (!tabMatches) return false;
    if (recipeFilterFolded.length === 0) return true;
    return fold(`${r.name} ${r.category} ${r.recipe_id}`).includes(recipeFilterFolded);
  });
  const ownedTalismans = useMemo(
    () => filterSealableCombatTalismans(talQuery.data?.talismans ?? []),
    [talQuery.data?.talismans],
  );
  const activeJobLabel = data?.active_multi_job ?? null;
  const isJobPaused = data?.active_multi_job_paused === true;

  const handlePickMaterial = (): void => {
    playUiCue("window_open");
    openOverlay("material_picker", "", {
      mode: "material",
      title: uiText(lang, "Select Refining Material", "Chọn Nguyên Liệu Luyện Khí"),
      onSelect: (id: string) => {
        adjustMaterial(id, 1);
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
      <div style={{ ...LIST_STACK_STYLE, ...REFINING_SCROLL_STYLE }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="refining-command-status"
          >
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}

        {paginatedInv.pageError !== null && (
          <div
            style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}
            role="alert"
            data-testid="refining-inv-page-error"
          >
            <span>
              {uiText(
                lang,
                `Failed to load remaining workshop materials (${paginatedInv.pageError}).`,
                `Không tải được phần nguyên liệu còn lại (${paginatedInv.pageError}).`,
                `加载其余炼器材料失败（${paginatedInv.pageError}）。`,
              )}
            </span>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={paginatedInv.retryPage}>
              {uiText(lang, "Retry", "Thử lại", "重试")}
            </button>
          </div>
        )}

        {paginatedInv.loadingExtra && (
          <div style={NOTICE_STYLE} data-testid="refining-inv-loading-extra">
            {uiText(lang, "Loading remaining workshop inventory...", "Đang tải thêm vật phẩm luyện khí...", "正在加载其余炼器物品...")}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading Refining Furnace...", "Đang tải Luyện Đan / Luyện Khí...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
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
                  disabled={busyOrLocked}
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
                    {activeJobLabel ?? uiText(lang, "Idle", "Rảnh")}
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
                itemById={itemById}
                onRemoveMaterial={removeMaterial}
                onFilterChange={setRecipeFilterFolded}
                customName={customName}
                onCustomNameCommit={setCustomName}
                busyCmd={busyOrLocked}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "kiln" && (
              <RefiningKilnAndNamedTab
                data={data}
                ownedTalismans={ownedTalismans}
                isJobPaused={isJobPaused}
                selectedMaterials={selectedMaterials}
                selectedMaterialCounts={selectedMaterialCounts}
                itemById={itemById}
                onRemoveMaterial={removeMaterial}
                onAdjustMaterial={adjustMaterial}
                onPickMaterial={handlePickMaterial}
                customName={customName}
                onCustomNameCommit={setCustomName}
                busyCmd={busyOrLocked}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "items" && (
              <RefiningItemsTab
                items={data.items}
                recipes={data.recipes}
                selectedMaterials={selectedMaterials}
                busyCmd={busyOrLocked}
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
