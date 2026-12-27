/**
 * Auto-registered `refining` full-screen 1:1 v1 4-tab Artifact Refining & Alchemy
 * workbench (`Forge`, `Alchemy`, `Temper & Nurture`, `Named Forge`) backed by
 * `ViewReq::RefiningDetail`.
 *
 * Wrapped in `<FullScreenParchmentShell kind="refining" columnWidth={1440}>` with
 * zero stretched banners, R1 dark mahogany tab bar, R2 compact parchment context strip,
 * and 45%/55% 2-column Forge workbench + pinned R5 commit bar.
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
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatUserCommandError,
  uiText,
  useResolvedSection,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { expandMaterialCounts, reconcileMaterialCounts } from "../beasts/beasts_logic.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import { usePaginatedInventory } from "../inventory/use_paginated_inventory.js";
import {
  REFINING_FORGE_ICON,
  REFINING_SCREEN_STYLE,
  REFINING_SCROLL_STYLE,
  REFINING_TABS,
  isAlchemyRecipe,
  resolveRecipeIcon,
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

  useWindowDynamicTitle(
    "refining",
    uiText(lang, "Artifact Refining Workbench (Khí Đạo)", "Đài Luyện Khí (Khí Đạo)", "炼器台（器道）"),
  );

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

  const clearMaterials = (): void => {
    setSelectedMaterialCounts({});
  };

  const autoFillMaterials = (ids: readonly string[]): void => {
    if (ids.length === 0) return;
    setSelectedMaterialCounts((prev) => {
      const next = { ...prev };
      for (const id of ids) {
        const maxQty = Math.max(1, Math.floor(itemById.get(id)?.qty ?? 1));
        next[id] = Math.min(maxQty, Math.max(1, next[id] ?? 1));
      }
      return next;
    });
  };

  // Local `Ctrl+F` focuses the active Refining search field (`W21-09-11`).
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && (ev.key === "f" || ev.key === "F")) {
        const input = document.getElementById("refining-recipe-search");
        if (input instanceof HTMLInputElement) {
          ev.preventDefault();
          input.focus();
          input.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  // Pre-warm Refining tab, bench, and recipe icons (`W21-09-12`).
  useEffect(() => {
    const urls = [
      REFINING_FORGE_ICON,
      ...REFINING_TABS.map((t) => t.icon),
      ...(query.data?.recipes.slice(0, 32).map((r) => resolveRecipeIcon(r)) ?? []),
    ];
    warmImageUrls(urls);
  }, [query.data?.recipes.length]);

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
      title: uiText(lang, "Select Refining Material", "Chọn Nguyên Liệu Luyện Khí", "选择炼器材料"),
      onSelect: (id: string) => {
        adjustMaterial(id, 1);
      },
    });
  };

  const stickyHeader = (
    <div style={{ display: "flex", flexDirection: "column" }} data-testid="refining-workbench-header">
      {/* R1 Dark Mahogany Tab Bar */}
      <div
        style={{
          display: "flex",
          flexWrap: "wrap",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          padding: "6px 12px",
          backgroundColor: "var(--ttd-lacquer-bg)",
          borderBottom: "2px solid var(--ttd-brass-dim)",
        }}
        data-testid="refining-r1-tabs"
      >
        <div className="ttd-tab-bar">
          {REFINING_TABS.map((t, idx) => (
            <button
              key={t.id}
              type="button"
              className={`ttd-v1-tab ${tab === t.id ? "ttd-v1-tab-active" : ""}`}
              data-testid={t.testId}
              onClick={() => {
                playUiCue("tab_switch");
                setTab(t.id);
              }}
            >
              <img src={t.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
              <span>{idx + 1}. {uiText(lang, t.en, t.vi, t.zh)}</span>
            </button>
          ))}
        </div>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={busyOrLocked}
          data-testid="btn-refining-pick-material"
          onClick={handlePickMaterial}
        >
          {uiText(
            lang,
            `Pick Materials (${selectedMaterials.length})`,
            `Chọn Nguyên Liệu (${selectedMaterials.length})`,
            `选择材料 (${selectedMaterials.length})`,
          )}
        </button>
      </div>

      {/* R2 Warm Parchment Context Strip */}
      {data !== null && (
        <div
          style={{
            display: "flex",
            flexWrap: "wrap",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 10,
            padding: "6px 12px",
            backgroundColor: "var(--ttd-parchment-card)",
            color: "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-compact)",
          }}
          data-testid="refining-r2-context"
        >
          <div style={{ display: "flex", alignItems: "center", gap: 10, flexWrap: "wrap" }}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
              <img src={REFINING_FORGE_ICON} alt="" aria-hidden="true" width={16} height={16} decoding="sync" />
              {uiText(lang, "Artifact & Alchemy Furnace", "Lò Luyện Khí & Luyện Đan", "炼器炼丹炉")}
            </span>
            <span>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Named Blueprints", "Đồ Phổ Danh Bảo", "名器图谱")}: </span>
              <strong data-testid="refining-blueprint-count">{data.known_blueprint_count}</strong>
            </span>
            <span>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Kiln", "Lò", "炼炉")}: </span>
              <strong>{activeJobLabel ?? uiText(lang, "Idle", "Rảnh", "空闲")}</strong>
              {activeJobLabel !== null ? ` · ${uiText(lang, `Step ${data.multi_step_index}`, `Bước ${data.multi_step_index}`, `第${data.multi_step_index}步`)}` : ""}
            </span>
          </div>

          <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="refining-balance">
              <SpiritStoneAmount amount={data.player_balance} mode="icon_unit" size={14} />
            </span>
          </div>
        </div>
      )}
    </div>
  );

  return (
    <FullScreenParchmentShell kind="refining" columnWidth={1440} stickyHeader={stickyHeader}>
      <div
        ref={fxStageRef}
        style={REFINING_SCREEN_STYLE}
        data-testid="window-refining"
      >
        <div style={REFINING_SCROLL_STYLE}>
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
              <button type="button" className="ttd-wood-btn" onClick={paginatedInv.retryPage}>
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
              {uiText(lang, "Loading Refining Furnace...", "Đang tải Luyện Đan / Luyện Khí...", "正在加载炼器炼丹炉...")}
            </div>
          )}

          {query.error !== null && (
            <div style={ERROR_NOTICE_STYLE} role="alert">
              {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
            </div>
          )}

          {data !== null && (
            <>
              {(tab === "recipes" || tab === "alchemy") && (
                <RefiningRecipesTab
                  mode={tab === "alchemy" ? "alchemy" : "forge"}
                  recipes={filteredRecipes}
                  playerBalance={data.player_balance}
                  invItems={invItems}
                  blueprintScrolls={blueprintScrolls}
                  selectedMaterials={selectedMaterials}
                  qualifiedVariantElems={data.qualified_variant_elems}
                  itemById={itemById}
                  onPickMaterial={handlePickMaterial}
                  onAutoFillMaterials={autoFillMaterials}
                  onClearMaterials={clearMaterials}
                  onRemoveMaterial={removeMaterial}
                  onAdjustMaterial={adjustMaterial}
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
                  sealingExhaustionSeasons={talQuery.data?.sealing_exhaustion_seasons ?? 0}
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
    </FullScreenParchmentShell>
  );
}

export default RefiningScreen;
