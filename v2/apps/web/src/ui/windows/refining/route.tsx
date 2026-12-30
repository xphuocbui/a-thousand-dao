/**
 * Auto-registered `refining` full-screen 4-tab Artifact Refining & Alchemy
 * workbench (`Forge`, `Alchemy`, `Temper & Nurture`, `Named Forge`) backed by
 * `ViewReq::RefiningDetail` and live `CharacterView`.
 *
 * Mounts `<RefiningHeaderBar>` (R1 tabs + R2 furnace/skill/roots/focus strip) and
 * `<RefiningOutcomeModal>` (R6 result card fed by the server's `CraftOutcomeDto`, `T-048`).
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type {
  CharacterView,
  Command,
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
import { playUiCue } from "../../../audio/ui_cues.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  formatUserCommandError,
  uiText,
  useResolvedSection,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  warmImageUrls,
} from "../../components/index.js";
import { loadTalismanMaterialRarities } from "../talismans/talisman_helpers.js";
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
import { RefiningHeaderBar } from "./RefiningHeaderBar.js";
import { RefiningOutcomeModal } from "./RefiningOutcomeModal.js";
import { RefiningRecipesTab } from "./RefiningRecipesTab.js";
import { RefiningKilnAndNamedTab } from "./RefiningKilnAndNamedTab.js";
import { RefiningItemsTab } from "./RefiningItemsTab.js";
import { filterSealableCombatTalismans } from "./refining_logic.js";
import { deriveCrafterSnapshot } from "./refining_preview_logic.js";
import {
  craftAgainBlockReason,
  type RefiningFxCue,
  type RefiningSfxCue,
} from "./craft_outcome.js";
import { useCraftRunner } from "./use_craft_runner.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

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
  const { openOverlay, postCommand } = useSimSession();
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
    if (resolvedSection.length > 0) setTab(resolveRefiningTab(resolvedSection));
  }, [resolvedSection]);

  const [recipeFilterFolded, setRecipeFilterFolded] = useState("");
  const [customName, setCustomName] = useState("");
  const [selectedMaterialCounts, setSelectedMaterialCounts] = useState<Readonly<Record<string, number>>>({});
  const [materialRarities, setMaterialRarities] = useState<ReadonlyMap<string, number>>(() => new Map());

  useEffect(() => {
    let cancelled = false;
    void loadTalismanMaterialRarities().then((map) => { if (!cancelled) setMaterialRarities(map); });
    return () => { cancelled = true; };
  }, []);

  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>("settings", { kind: "settings" });
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    if (fxStageRef.current !== null) controller.attachOverlay(fxStageRef.current);
    return () => { controller.dispose(); fxRef.current = null; };
  }, []);

  useEffect(() => { fxRef.current?.setReducedMotion(reducedMotion); }, [reducedMotion]);

  const query = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>("refining_detail", { kind: "refining_detail" });
  const charQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>("refining_char_detail", { kind: "character_detail", person_id: null });
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>("refining_blueprints_inv", { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 });
  const talQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>("refining_talisman_detail", { kind: "talisman_detail" });
  const paginatedInv = usePaginatedInventory({
    firstPageItems: invQuery.data?.items,
    total: invQuery.data?.total ?? 0,
    pageSize: 500,
    category: null,
    revision,
  });

  const crafter = useMemo(() => deriveCrafterSnapshot(charQuery.data, query.data?.venue_quote), [charQuery.data, query.data?.venue_quote]);

  const { busy: busyCmd, status: cmdStatus, result: outcomeModal, closeResult, run: runAction } = useCraftRunner<RefiningFxCue, RefiningSfxCue>({
    post: postCommand,
    lang,
    failSfx: "sfx_refine_crack_fail",
    onSuccessFx: (cue) => fxRef.current?.trigger(cue, { intensity: 0.85, durationSec: 1.2 }),
  });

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

  const selectedMaterials = useMemo(() => expandMaterialCounts(selectedMaterialCounts), [selectedMaterialCounts]);

  const adjustMaterial = (id: string, delta: number): void => {
    const maxQty = Math.max(1, Math.floor(itemById.get(id)?.qty ?? 1));
    setSelectedMaterialCounts((prev) => {
      const nextQty = Math.max(0, Math.min(maxQty, (prev[id] ?? 0) + delta));
      if (nextQty <= 0) { if (!(id in prev)) return prev; const copy = { ...prev }; delete copy[id]; return copy; }
      return prev[id] === nextQty ? prev : { ...prev, [id]: nextQty };
    });
  };

  const removeMaterial = (id: string): void => {
    setSelectedMaterialCounts((prev) => { if (!(id in prev)) return prev; const copy = { ...prev }; delete copy[id]; return copy; });
  };

  const recipeReady = (recipeId: string): boolean =>
    query.data?.recipes.find((r) => r.recipe_id === recipeId)?.ingredients_ready !== false;
  const seasonShareOf = (commands: readonly Command[]): number =>
    commands.reduce((sum, c) => {
      if (c.kind !== "craft_action" || c.action !== "craft") return sum + 100;
      const brews = query.data?.recipes.find((r) => r.recipe_id === c.recipe_id)?.max_brews_per_season ?? 1;
      return sum + (100 * c.qty) / Math.max(1, brews);
    }, 0);
  const againBlockReason = outcomeModal === null ? null : craftAgainBlockReason({
    commands: outcomeModal.request.commands,
    ownedQty: (id) => Math.floor(itemById.get(id)?.qty ?? 0),
    balanceLt: query.data?.player_balance ?? 0,
    lastCostLt: outcomeModal.payloads.reduce((sum, p) => sum + p.fuelBurnedLt + p.commissionFeeLt, 0),
    focusRemainingPct: crafter.quoted ? crafter.focusPct : null,
    focusNeededPct: seasonShareOf(outcomeModal.request.commands),
    recipeReady,
    lang,
  });

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && (ev.key === "f" || ev.key === "F")) {
        const input = document.getElementById("refining-recipe-search");
        if (input instanceof HTMLInputElement) { ev.preventDefault(); input.focus(); input.select(); }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  useEffect(() => {
    warmImageUrls([
      REFINING_FORGE_ICON,
      ...REFINING_TABS.map((t) => t.icon),
      ...(query.data?.recipes.slice(0, 32).map((r) => resolveRecipeIcon(r)) ?? []),
    ]);
  }, [query.data?.recipes.length]);

  const busyOrLocked = busyCmd || props.locked;
  const data = query.data;
  const blueprintScrolls = invItems.filter((it) => it.kind.toLowerCase().includes("blueprint"));
  const allRecipes = data?.recipes ?? [];
  const filteredRecipes = allRecipes.filter((r) => {
    const isAlch = isAlchemyRecipe(r);
    const isNamedForge = r.category.trim().toLowerCase() === "named_forge";
    const tabMatches = tab === "alchemy" ? isAlch : !isAlch && !isNamedForge;
    if (!tabMatches) return false;
    return recipeFilterFolded.length === 0 || fold(`${r.name} ${r.category} ${r.recipe_id}`).includes(recipeFilterFolded);
  });
  const ownedTalismans = useMemo(() => filterSealableCombatTalismans(talQuery.data?.talismans ?? []), [talQuery.data?.talismans]);

  const handlePickMaterial = (): void => {
    playUiCue("window_open");
    openOverlay("material_picker", "", {
      mode: "material",
      title: uiText(lang, "Select Refining Material", "Chọn Nguyên Liệu Luyện Khí", "选择炼器材料"),
      onSelect: (id: string) => adjustMaterial(id, 1),
    });
  };

  const headerNode = (
    <RefiningHeaderBar
      tab={tab}
      onSelectTab={setTab}
      selectedMaterialsCount={selectedMaterials.length}
      busyOrLocked={busyOrLocked}
      onPickMaterial={handlePickMaterial}
      data={data}
      crafter={crafter}
      lang={lang}
    />
  );

  return (
    <FullScreenParchmentShell kind="refining" columnWidth={1440} stickyHeader={headerNode}>
      <div ref={fxStageRef} style={REFINING_SCREEN_STYLE} data-testid="window-refining">
        <div style={REFINING_SCROLL_STYLE}>
          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="refining-command-status">
              {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
            </div>
          )}

          {paginatedInv.pageError !== null && (
            <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }} role="alert">
              <span>{uiText(lang, `Failed to load remaining materials (${paginatedInv.pageError}).`, `Không tải được nguyên liệu (${paginatedInv.pageError}).`, `加载材料失败（${paginatedInv.pageError}）。`)}</span>
              <button type="button" className="ttd-wood-btn" onClick={paginatedInv.retryPage}>{uiText(lang, "Retry", "Thử lại", "重试")}</button>
            </div>
          )}

          {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading Refining Furnace...", "Đang tải Luyện Đan / Luyện Khí...", "正在加载炼器炼丹炉...")}</div>}
          <QueryErrorNotice query={query} lang={lang} />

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
                  crafter={crafter}
                  tierQuotes={data.forge_tier_quotes ?? []}
                  materialRarityById={materialRarities}
                  dualFurnaceUnlocked={data.dual_furnace_unlocked === true}
                  alchemyLevel={data.crafter_alchemy_level ?? null}
                  onPickMaterial={handlePickMaterial}
                  onAutoFillMaterials={setSelectedMaterialCounts}
                  onClearMaterials={() => setSelectedMaterialCounts({})}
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
                  isJobPaused={data.active_multi_job_paused === true}
                  selectedMaterials={selectedMaterials}
                  selectedMaterialCounts={selectedMaterialCounts}
                  itemById={itemById}
                  materialRarityById={materialRarities}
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

      {outcomeModal !== null && (
        <RefiningOutcomeModal
          payload={outcomeModal.payloads[0]}
          extraPayloads={outcomeModal.payloads.slice(1)}
          lang={lang}
          busy={busyOrLocked}
          onClose={closeResult}
          {...(outcomeModal.request.repeatable === true ? { onForgeAgain: () => void runAction(outcomeModal.request) } : {})}
          forgeAgainBlockReason={againBlockReason}
          refusalMessage={cmdStatus !== null && !cmdStatus.ok ? formatUserCommandError(cmdStatus, lang) : null}
        />
      )}
    </FullScreenParchmentShell>
  );
}

export default RefiningScreen;
