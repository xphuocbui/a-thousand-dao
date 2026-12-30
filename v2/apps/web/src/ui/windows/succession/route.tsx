/**
 * Auto-registered `succession` full-screen Samsara & Succession hall (`V19` SU-01..SU-05).
 *
 * Mounted inside `<FullScreenParchmentShell kind="succession" columnWidth={1440}>`
 * with sticky `SuccessionKarmaBar`, dark rosewood `SuccessionEpitaphPlaque` (removing
 * the wrong `thien_dao_header.png` banner), 2-column `HEIRS` vs `REBIRTH & HEIRLOOM`
 * split, collapsible `LineageTreeCanvas` (hidden when `heirs.length === 0`), and
 * sticky `SuccessionActionBar` footer.
 */

import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";
import { useEffect, useMemo, useReducer, useRef, useState } from "react";
import type { AbodeDetailView, CodexStateView, InventoryView, SettingsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  WATERMARK_BAGUA_URL,
  clearPostDeathSuccession,
  closeActiveFullScreen,
  dispatchWindowCommand,
  formatUserCommandError,
  navigateToWindow,
  syncFullScreenBackVisible,
  uiText,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import { LineageTreeCanvas } from "../../widgets/LineageTreeCanvas.js";
import {
  SUCCESSION_MEMORIAL_ICON,
  buildSuccessionLineageGraph,
} from "./succession_helpers.js";
import { KeepWatchingModal } from "./KeepWatchingModal.js";
import { SuccessionActionBar } from "./SuccessionActionBar.js";
import { SuccessionCarryoverPanel } from "./SuccessionCarryoverPanel.js";
import { SuccessionEpitaphPlaque } from "./SuccessionEpitaphPlaque.js";
import { SuccessionEstateEscrowPanel } from "./SuccessionEstateEscrowPanel.js";
import {
  SuccessionHeirsSection,
  type ExtendedItemCardDto,
} from "./SuccessionHeirGrid.js";
import { SuccessionKarmaBar } from "./SuccessionKarmaBar.js";
import { SuccessionRebirthPanel } from "./SuccessionRebirthPanel.js";
import { effectiveHeirAbodeChoice, resolveInheritableAbode } from "./succession_estate.js";
import {
  DEFAULT_LINEAGE_KARMA_COST,
  EXTRA_PERK_KARMA_COST,
  effectiveBirthMode,
  maxExtraPerks,
  summarizeKarmaLedger,
  type ExtendedSuccessionView,
} from "./succession_logic.js";
import { createInitialSelection, successionSelectionReducer } from "./succession_selection.js";
import { useSuccessionInventory } from "./use_succession_inventory.js";
import { usePortraitManifest } from "../character/use_portrait_manifest.js";

export const route: WindowRouteMeta = {
  kind: "succession",
  surface: "full_screen",
  titleKey: "ui.succession.title",
};

type SuccessionRouteProps = WindowRouteProps & {
  readonly onClose?: () => void;
  readonly onSetPostDeathLock?: (postDeath: boolean) => void;
};

function requestFullScreenClose(onClose?: () => void, unlock = true): void {
  if (unlock) {
    clearPostDeathSuccession();
    syncFullScreenBackVisible(true, "succession");
  }
  if (typeof onClose === "function") {
    onClose();
    return;
  }
  closeActiveFullScreen();
}

function SuccessionScreen({ locked, onClose, onSetPostDeathLock }: SuccessionRouteProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const { revision } = useWindowRuntimeEpoch();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [selection, dispatchSelection] = useReducer(successionSelectionReducer, null, createInitialSelection);
  const [keepWatchingOpen, setKeepWatchingOpen] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [loadingStalled, setLoadingStalled] = useState(false);
  const [showLineageTree, setShowLineageTree] = useState(true);
  const manifest = usePortraitManifest();

  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
    }
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  const query = useWindowQuery<ExtendedSuccessionView & { readonly kind: "succession_detail" }>(
    "succession_detail",
    { kind: "succession_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "succession_heirlooms_inv",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );
  const abodeQuery = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "succession_abode_escrow",
    { kind: "abode_detail" },
  );

  const codexQuery = useWindowQuery<CodexStateView & { readonly kind: "codex_state" }>(
    "succession_carryover_codex",
    { kind: "codex_state" },
  );

  const data = query.data;
  const { rebirth: rebirthConfig, inheritAbode, reattuneAbode, priorityItemIds, armedAction } = selection;
  const rebirthSelected = rebirthConfig.selectionKind !== "none";
  // A rebirth has no heir: showing one as chosen would promise an estate that never passes.
  const activeHeirObj = rebirthSelected
    ? null
    : (data?.heirs.find((h) => h.person_id === selection.heirId) ?? data?.heirs[0] ?? null);

  const { allInvItems, transferableHeirlooms, blockedHeirlooms, lockFlagsVerified, invPageError } =
    useSuccessionInventory(
      invQuery.data?.items as readonly ExtendedItemCardDto[] | undefined,
      invQuery.data?.total ?? 0,
      revision,
      activeHeirObj?.realm_index ?? null,
    );

  const inventoryLoaded = invQuery.data !== null;
  useEffect(() => {
    if (!inventoryLoaded || priorityItemIds.length === 0) return;
    dispatchSelection({ type: "prune_pins", eligibleIds: new Set(transferableHeirlooms.map((it) => it.id)) });
  }, [inventoryLoaded, priorityItemIds.length, transferableHeirlooms]);

  const lifeKey = data !== null ? `${data.person_id ?? ""}|${data.post_death}` : null;
  useEffect(() => {
    if (lifeKey !== null) dispatchSelection({ type: "sync_life", lifeKey });
  }, [lifeKey]);

  useEffect(() => {
    if (!query.loading || data !== null) {
      setLoadingStalled(false);
      return undefined;
    }
    const timer = setTimeout(() => setLoadingStalled(true), 5000);
    return () => clearTimeout(timer);
  }, [data, query.loading]);

  useEffect(() => {
    if (data === null) return;
    onSetPostDeathLock?.(data.post_death);
    if (data.post_death) {
      syncFullScreenBackVisible(false, "succession");
    } else {
      clearPostDeathSuccession();
      syncFullScreenBackVisible(true, "succession");
    }
  }, [data?.post_death, onSetPostDeathLock]);

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    pulseSamsara = false,
    exitOnSuccess = false,
    openTitleOnSuccess = false,
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (pulseSamsara) {
        playGameSfx("breakthrough_success");
        fxRef.current?.trigger("succession", { intensity: 0.85, durationSec: 1.4 });
      } else {
        playUiCue("button_click");
      }
      dispatchSelection({ type: "reset" });
      if (exitOnSuccess) {
        onSetPostDeathLock?.(false);
        requestFullScreenClose(onClose, true);
        if (openTitleOnSuccess) openOverlay("title_new_game");
      }
    } else {
      playUiCue("refusal");
    }
  };

  const handleReturnToTitle = (): void => {
    dispatchSelection({ type: "reset" });
    onSetPostDeathLock?.(false);
    requestFullScreenClose(onClose, true);
    openOverlay("title_new_game");
  };

  const actionDisabled = busyCmd || (!(data?.post_death ?? false) && locked);
  const karmaTotal = data !== null ? data.karma_total : null;
  const activeHeir = activeHeirObj?.person_id ?? null;
  const activeHeirKarmaCost =
    activeHeirObj !== null && typeof activeHeirObj.karma_cost === "number"
      ? activeHeirObj.karma_cost
      : null;
  const rebirthLineageCost =
    rebirthConfig.selectionKind === "rebirth_lineage_sect" || rebirthConfig.selectionKind === "rebirth_lineage_clan"
      ? (data?.lineage?.cost ?? DEFAULT_LINEAGE_KARMA_COST)
      : 0;
  const baseSpendKarma = rebirthSelected ? rebirthLineageCost : (activeHeirKarmaCost ?? 0);
  const nextBirthMode = effectiveBirthMode(rebirthSelected, rebirthConfig.birthMode, data?.birth_mode);
  const extraPerks = Math.min(selection.extraPerks, maxExtraPerks(nextBirthMode, karmaTotal, baseSpendKarma));
  const totalSpendKarma = baseSpendKarma + extraPerks * EXTRA_PERK_KARMA_COST;
  const insufficientKarma =
    karmaTotal !== null && (rebirthSelected || activeHeirKarmaCost !== null) && karmaTotal < totalSpendKarma;
  const canRetirePeacefully = data !== null ? data.can_retire_peacefully : false;
  const karmaLedger = useMemo(() => (data !== null ? summarizeKarmaLedger(data, lang) : null), [data, lang]);

  const selectHeir = (heirId: string): void => {
    dispatchSelection({ type: "select_heir", heirId, currentHeirId: activeHeir });
  };

  const handleConfirmKeepWatching = async (watchIds: readonly string[]): Promise<void> => {
    setKeepWatchingOpen(false);
    await runAction(async () => {
      for (const pid of watchIds) {
        await dispatchWindowCommand({ kind: "observer_watch", watch_kind: "person", target_id: pid, watched: true });
      }
      return dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true });
    }, false, true, false);
  };

  const lineageGraph = useMemo(() => {
    if (data === null) return null;
    return buildSuccessionLineageGraph(data, manifest, lang);
  }, [data, lang, manifest]);

  return (
    <FullScreenParchmentShell
      kind="succession"
      columnWidth={1440}
      testId="window-succession"
      stickyHeader={
        data !== null ? (
          <SuccessionKarmaBar
            karmaTotal={karmaTotal}
            spendKarma={totalSpendKarma}
            ledger={karmaLedger ?? undefined}
            postDeath={data.post_death}
            lang={lang}
          />
        ) : undefined
      }
      footer={
        data !== null ? (
          <SuccessionActionBar
            postDeath={data.post_death}
            sandboxActive={data.sandbox_active}
            canDetachObserver={data.can_detach_observer}
            canRetirePeacefully={canRetirePeacefully}
            playthroughMode={data.playthrough_mode}
            heirCount={data.heirs.length}
            activeHeirId={activeHeir}
            activeHeirName={activeHeirObj?.name ?? null}
            activeHeirKarmaCost={activeHeirKarmaCost}
            defaultHeirKarmaCost={typeof data.heirs[0]?.karma_cost === "number" ? data.heirs[0].karma_cost : null}
            karmaTotal={karmaTotal}
            insufficientKarma={insufficientKarma}
            spendKarma={totalSpendKarma}
            {...effectiveHeirAbodeChoice(resolveInheritableAbode(data, abodeQuery.data), inheritAbode, reattuneAbode)}
            priorityItemIds={priorityItemIds}
            extraPerks={extraPerks}
            rebirthSelected={rebirthSelected}
            rebirthConfig={rebirthConfig}
            armedAction={armedAction}
            onArm={(action) => {
              // The default heir must be the one on screen, never another heir's pins or extras.
              const defaultHeir = data.heirs[0];
              if (action === "default_heir" && defaultHeir !== undefined) selectHeir(defaultHeir.person_id);
              dispatchSelection({ type: "arm", action });
            }}
            busyCmd={busyCmd}
            actionDisabled={actionDisabled}
            lang={lang}
            onLivingExit={() => requestFullScreenClose(onClose, true)}
            onRequestKeepWatching={() => setKeepWatchingOpen(true)}
            onRunAction={runAction}
          />
        ) : undefined
      }
    >
      <div
        ref={fxStageRef}
        data-post-death={data?.post_death ? "true" : "false"}
        style={{ position: "relative", display: "flex", flexDirection: "column", gap: 10 }}
      >
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          data-testid="succession-hall-bagua-watermark"
          style={{
            position: "fixed",
            left: "50%",
            top: "52%",
            transform: "translate(-50%, -50%)",
            width: 420,
            height: 420,
            objectFit: "contain",
            opacity: 0.06,
            pointerEvents: "none",
            zIndex: 0,
          }}
        />
        {cmdStatus !== null && (
          <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="succession-command-status">
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}

        {invPageError !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="succession-inv-page-warning">
            {uiText(lang, `Partial heirloom list loaded (${invPageError}).`, `Chỉ tải được một phần di vật (${invPageError}).`, `仅载入部分遗物（${invPageError}）。`)}
          </div>
        )}

        {query.loading && data === null && (
          <div style={{ ...NOTICE_STYLE, display: "flex", flexDirection: "column", gap: 6 }}>
            <span>{uiText(lang, "Loading lineage ledger...", "Đang tải sổ truyền thừa...", "正在载入传承录...")}</span>
            {loadingStalled && (
              <div style={FILTER_ROW_STYLE}>
                <button type="button" className="ttd-wood-btn" data-testid="btn-succession-loading-retry" onClick={() => query.refetch()}>
                  {uiText(lang, "Retry", "Thử lại", "重试")}
                </button>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-succession-loading-title" onClick={handleReturnToTitle}>
                  {uiText(lang, "Return to Title", "Về màn hình chính", "返回标题")}
                </button>
              </div>
            )}
          </div>
        )}

        <QueryErrorNotice query={query} lang={lang} testId="succession-error-box" retryTestId="btn-succession-retry">
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-succession-error-title" onClick={handleReturnToTitle}>
            {uiText(lang, "Return to Title", "Về màn hình chính", "返回标题")}
          </button>
        </QueryErrorNotice>

        {data !== null && (
          <>
            <SuccessionEpitaphPlaque data={data} lang={lang} />

            {data.post_death && (
              <div style={ERROR_NOTICE_STYLE}>
                {uiText(
                  lang,
                  "This life has ended. Return-to-map is disabled until you choose an heir or a rebirth, detach to Observer mode, or end this playthrough.",
                  "Đời này đã khép lại. Không thể quay về bản đồ trước khi chọn người kế vị hoặc luân hồi, chuyển sang Quan Sát hoặc kết thúc kiếp này.",
                  "此世已终。须择定继承人或转世、转为观察模式或结束本局后方可返回。",
                )}
              </div>
            )}

            {/* v1 Two-Column Split: HEIRS left vs REBIRTH & HEIRLOOM right */}
            <div
              data-testid="succession-two-col-hall"
              style={{
                display: "grid",
                gridTemplateColumns: "repeat(auto-fit, minmax(min(420px, 100%), 1fr))",
                gap: 12,
                alignItems: "start",
              }}
            >
              <div style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }}>
                <SuccessionHeirsSection
                  heirs={data.heirs}
                  activeHeirId={activeHeir}
                  karmaTotal={karmaTotal}
                  postDeath={data.post_death}
                  manifest={manifest}
                  lang={lang}
                  onSelectHeir={selectHeir}
                />
                <SuccessionCarryoverPanel
                  codex={codexQuery.data}
                  pastLivesCount={data.past_lives_count}
                  karmaAfter={karmaTotal !== null && !insufficientKarma ? karmaTotal - totalSpendKarma : null}
                  lang={lang}
                />
              </div>

              <div style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }}>
                <SuccessionRebirthPanel
                  data={data}
                  config={rebirthConfig}
                  karmaTotal={karmaTotal ?? 0}
                  disabled={actionDisabled}
                  lang={lang}
                  onChange={(config) => dispatchSelection({ type: "edit_rebirth", config })}
                  onSelectRebirth={(kind, originId) => dispatchSelection({ type: "toggle_rebirth", kind, originId })}
                />

                <SuccessionEstateEscrowPanel
                  data={data}
                  abodeData={abodeQuery.data}
                  items={transferableHeirlooms}
                  blockedItems={blockedHeirlooms}
                  activeHeir={activeHeirObj}
                  rebirthSelected={rebirthSelected}
                  totalItems={invQuery.data?.total ?? allInvItems.length}
                  lockFlagsVerified={lockFlagsVerified}
                  inheritAbode={inheritAbode}
                  reattuneAbode={reattuneAbode}
                  priorityItemIds={priorityItemIds}
                  extraPerks={extraPerks}
                  karmaRemainingBeforePerks={Math.max(0, (karmaTotal ?? 0) - baseSpendKarma)}
                  birthMode={nextBirthMode}
                  disabled={actionDisabled}
                  lang={lang}
                  onToggleInheritAbode={(on) => dispatchSelection({ type: "set_inherit_abode", on })}
                  onToggleReattuneAbode={(on) => dispatchSelection({ type: "set_reattune_abode", on })}
                  onTogglePriorityItem={(itemId) => dispatchSelection({ type: "toggle_pin", itemId })}
                  onClearPriorityItems={() => dispatchSelection({ type: "clear_pins" })}
                  onChangeExtraPerks={(count) => dispatchSelection({ type: "set_extra_perks", count })}
                />
              </div>
            </div>

            {/* Lineage Tree (open by default even when heirs.length === 0 for full ceremonial weight) */}
            {lineageGraph !== null && (
              <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6, fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                    <img src={SUCCESSION_MEMORIAL_ICON} alt="" aria-hidden="true" width={16} height={16} decoding="sync" />
                    {uiText(lang, "Blood & Master-Disciple Lineage Tree", "Gia Phả Huyết Mạch & Sư Môn", "血脉与师门谱系")}
                  </span>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    data-testid="btn-succession-toggle-tree"
                    onClick={() => setShowLineageTree((v) => !v)}
                  >
                    {showLineageTree
                      ? uiText(lang, "Hide Tree", "Ẩn gia phả", "隐藏谱系")
                      : uiText(lang, "Show Lineage Tree", "Xem gia phả", "展开谱系")}
                  </button>
                </div>
                {showLineageTree && (
                  <LineageTreeCanvas
                    nodes={lineageGraph.nodes}
                    edges={lineageGraph.edges}
                    locale={lang}
                    height={250}
                    nodeMinWidth={196}
                    nodeMaxWidth={220}
                    onSelectPerson={(personId) => {
                      if (data.heirs.some((h) => h.person_id === personId)) {
                        selectHeir(personId);
                      } else if (!data.post_death) {
                        navigateToWindow("character", personId);
                      }
                    }}
                  />
                )}
              </section>
            )}

            {keepWatchingOpen && (
              <KeepWatchingModal
                data={data}
                busy={busyCmd}
                lang={lang}
                onCancel={() => setKeepWatchingOpen(false)}
                onConfirmDetach={(watchIds) => void handleConfirmKeepWatching(watchIds)}
              />
            )}
          </>
        )}
      </div>
    </FullScreenParchmentShell>
  );
}

export default SuccessionScreen;
