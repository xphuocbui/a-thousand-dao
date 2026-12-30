/**
 * Extracted overlay & sidebar panels for `DaoDoScreen.tsx` (`MasteryPopover`,
 * `DaoDoBuildSeedsPanel`, `DaoDoBenchmarkPanel`, `WayPanel`, `WayGlimpseModal`, `SideTreePanel`).
 * Keeps `DaoDoScreen.tsx` well under the 600 LOC ceiling.
 */

import type {
  DaoDoView,
  DaoWayGraphNodeDto,
  DaoWayGraphView,
} from "@ttd/bridge-types";
import { projectLandWatermarks } from "../../../render/dao_do/dao_labels.js";
import { MAX_PROJECTED_LABELS, type DaoDoScene } from "../../../render/dao_do/dao_scene.js";
import { DEFAULT_OPEN_SCALE, type ProjectedNodeLabel, type WorldRect } from "../../../render/dao_do/types.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import { DaoDoMinimap } from "./DaoDoMinimap.js";
import { DaoBtnIcon } from "./DaoDoToolbarGroups.js";
import {
  BENCHMARK_SAMPLE_COUNT,
  DaoDoBenchmarkPanel,
  DaoDoBuildSeedsPanel,
  type BenchmarkTierMode,
  type DaoBenchmarkBaseline,
  type DaoBenchmarkResult,
} from "./DaoDoSeedsBenchmarkPanel.js";
import type { DaoTabId } from "./DaoDoToolbar.js";
import { MasteryPopover } from "./MasteryPopover.js";
import { SideTreePanel } from "./SideTreePanel.js";
import { WayGlimpseModal } from "./WayGlimpseModal.js";
import { WayPanel } from "./WayPanel.js";
import type { DaoBootstrapBundle, DaoCommandPayload } from "./dao_data_client.js";
import { resolvePendingGlimpseOffers } from "./dao_logic.js";
import { masteryPointsRemaining } from "./dao_plan_summary.js";
import { resolveDaoRespecCosts } from "./dao_respec_costs.js";
import type { DaoPlans } from "./use_dao_plans.js";
import type { GraphScenePayload } from "../../../render/dao_do/types.js";

export interface DaoDoCanvasHudProps {
  readonly activeTab: DaoTabId;
  readonly activePayload: GraphScenePayload | null;
  readonly viewportRect: WorldRect;
  readonly openSet: ReadonlySet<number>;
  readonly plannedIds?: readonly number[];
  /** Search / filter hits (`null` when no filter is active). */
  readonly matchIds?: ReadonlySet<number> | null;
  readonly statusMsg: string;
  readonly loadingMsg?: string;
  readonly labelPoolRefs: { current: Array<HTMLDivElement | null> };
  readonly sceneRef: { current: DaoDoScene | null };
}

/** Label pool, zoom pill, stacked status/loading toasts, and minimap. */
export function DaoDoCanvasHud({
  activeTab,
  activePayload,
  viewportRect,
  openSet,
  plannedIds = [],
  matchIds = null,
  statusMsg,
  loadingMsg = "",
  labelPoolRefs,
  sceneRef,
}: DaoDoCanvasHudProps) {
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const watermarks =
    activeTab === "dao_do"
      ? projectLandWatermarks(sceneRef.current?.getStats().camera ?? null, locale)
      : [];
  const showStatus = statusMsg.length > 0 && activeTab !== "side_trees";
  const showLoading = loadingMsg.length > 0;
  return (
    <>
      {watermarks.length > 0 && (
        <div className="dao-watermark-layer" aria-hidden="true">
          {watermarks.map((wm) => (
            <div
              key={wm.key}
              className={`dao-watermark-label dao-watermark-${wm.key}`}
              style={{
                transform: `translate(${wm.screenX}px, ${wm.screenY}px) translate(-50%, -50%)`,
                opacity: wm.opacity,
                fontSize: `${wm.fontSizePx}px`,
              }}
            >
              {wm.text}
            </div>
          ))}
        </div>
      )}
      <div className="dao-labels-layer" aria-hidden="true">
        {Array.from({ length: MAX_PROJECTED_LABELS }, (_, idx) => (
          <div key={idx} ref={(el) => { labelPoolRefs.current[idx] = el; }} className="dao-node-label" style={{ display: "none" }} />
        ))}
      </div>
      {activeTab !== "side_trees" && (
        <div className="dao-zoom-pill" data-testid="dao-zoom-controls">
          <button type="button" className="ttd-btn ttd-btn-compact dao-zoom-step-btn" data-testid="btn-dao-zoom-out" aria-label={trUiText(locale, "Zoom out", "Thu nhỏ", "缩小", l10n)} onClick={() => sceneRef.current?.zoomStep(1 / 1.28)}>−</button>
          <button type="button" className="ttd-btn ttd-btn-compact dao-zoom-step-btn" data-testid="btn-dao-zoom-in" aria-label={trUiText(locale, "Zoom in", "Phóng to", "放大", l10n)} onClick={() => sceneRef.current?.zoomStep(1.28)}>+</button>
          <button type="button" className="ttd-btn ttd-btn-compact dao-icon-btn dao-zoom-label-btn" data-testid="btn-dao-fit" onClick={() => sceneRef.current?.fitView()}>
            <DaoBtnIcon src="/assets/icons/ui/zoom_fit.png" />
            <span>{trUiText(locale, "Whole tree", "Toàn cảnh", "全景", l10n)}</span>
          </button>
          <button type="button" className="ttd-btn ttd-btn-compact dao-icon-btn dao-zoom-label-btn" data-testid="btn-dao-my-marks" onClick={() => sceneRef.current?.focusMyMarks(openSet, DEFAULT_OPEN_SCALE)}>
            <DaoBtnIcon src="/assets/icons/ui/status_star.png" />
            <span>{trUiText(locale, "My marks", "Dấu ấn", "已点亮", l10n)}</span>
          </button>
        </div>
      )}
      {(showLoading || showStatus) && (
        <div className="dao-toast-stack" data-testid="dao-toast-stack">
          {showLoading && (
            <div className="dao-loading-overlay" data-testid="dao-loading">{loadingMsg}</div>
          )}
          {showStatus && (
            <div className="dao-status-bar" data-testid="dao-status-bar">{statusMsg}</div>
          )}
        </div>
      )}
      {activeTab !== "side_trees" && (
        <DaoDoMinimap
          payload={activePayload}
          viewportRect={viewportRect}
          openIds={openSet}
          plannedIds={plannedIds}
          matchIds={matchIds}
          onJumpWorld={(wx, wy) => sceneRef.current?.focusWorld(wx, wy, undefined, false)}
        />
      )}
    </>
  );
}
export type { ProjectedNodeLabel };

export interface DaoDoStageOverlaysProps {
  readonly activeTab: DaoTabId;
  readonly bundle: DaoBootstrapBundle | null;
  readonly daoState: DaoDoView | null;
  readonly masteryPopoverCluster: number | null;
  readonly plans: DaoPlans;
  readonly busy: boolean;
  readonly readOnly: boolean;
  readonly locale: SupportedUiLocale;
  readonly seedsOpen: boolean;
  readonly seedPurities: Readonly<Record<string, number>>;
  readonly benchOpen: boolean;
  readonly benchBusy: boolean;
  readonly benchProgress: number;
  readonly benchTotal?: number;
  readonly benchResult: DaoBenchmarkResult | null;
  readonly benchTierMode?: BenchmarkTierMode;
  readonly benchBaseline?: DaoBenchmarkBaseline | null;
  readonly onRunCommand: (cmd: DaoCommandPayload, refreshWay?: boolean) => Promise<boolean>;
  readonly respecPills?: number;
  readonly onCloseMastery: () => void;
  readonly onPickSeedElement: (elem: string) => void;
  readonly onCloseSeeds: () => void;
  readonly onSelectBenchTierMode?: (mode: BenchmarkTierMode) => void;
  readonly onPinBenchBaseline?: () => void;
  readonly onClearBenchBaseline?: () => void;
  readonly onRerunBenchmark: () => void;
  readonly onCancelBenchmark: () => void;
  readonly onCloseBenchmark: () => void;
}

/** Floating popovers rendered inside the Dao Do WebGL canvas stage. */
export function DaoDoStageOverlays({
  activeTab,
  bundle,
  daoState,
  masteryPopoverCluster,
  plans,
  busy,
  readOnly,
  locale,
  seedsOpen,
  seedPurities,
  benchOpen,
  benchBusy,
  benchProgress,
  benchTotal = BENCHMARK_SAMPLE_COUNT,
  benchResult,
  benchTierMode = "peer",
  benchBaseline = null,
  onRunCommand,
  respecPills = 0,
  onCloseMastery,
  onPickSeedElement,
  onCloseSeeds,
  onSelectBenchTierMode,
  onPinBenchBaseline,
  onClearBenchBaseline,
  onRerunBenchmark,
  onCancelBenchmark,
  onCloseBenchmark,
}: DaoDoStageOverlaysProps) {
  const { stagedMasteries } = plans.plan;
  const mastery = masteryPopoverCluster !== null ? plans.masterySlot(masteryPopoverCluster) : null;
  const freeRespecTokens = Math.max(0, daoState?.free_respec_tokens ?? 0);
  return (
    <>
      {masteryPopoverCluster !== null && mastery !== null && bundle !== null && activeTab === "dao_do" && (
        <MasteryPopover
          key={masteryPopoverCluster}
          clusterId={masteryPopoverCluster}
          catalogs={bundle.catalogs}
          slot={mastery.slot}
          unlockedByPlan={mastery.unlockedByPlan}
          allMasteries={daoState?.masteries ?? []}
          stagedMasteries={stagedMasteries}
          stagedMasteryId={stagedMasteries[masteryPopoverCluster] ?? null}
          masteryPointsLeft={daoState !== null ? masteryPointsRemaining(daoState) : null}
          reallocateCostLt={resolveDaoRespecCosts(daoState).mastery}
          respecPills={respecPills}
          freeRespecTokens={freeRespecTokens}
          busy={busy}
          readOnly={readOnly}
          onStageMastery={plans.stageMastery}
          onApply={(cid, mid) =>
            void onRunCommand({ kind: "dao_apply_mastery", cluster_id: cid, mastery_id: mid }).then((ok) => {
              if (ok) plans.stageMastery(cid, null);
            })
          }
          onUnallocate={(cid, payWithPill) =>
            void onRunCommand({
              kind: "dao_unallocate_mastery",
              cluster_id: cid,
              pay_with_pill: payWithPill ?? false,
            })
          }
          onClose={onCloseMastery}
        />
      )}

      {seedsOpen && (
        <DaoDoBuildSeedsPanel
          purities={seedPurities}
          locale={locale}
          onPickElement={onPickSeedElement}
          onClose={onCloseSeeds}
        />
      )}

      {benchOpen && (
        <DaoDoBenchmarkPanel
          running={benchBusy}
          progress={benchProgress}
          total={benchTotal}
          result={benchResult}
          tierMode={benchTierMode}
          baseline={benchBaseline}
          locale={locale}
          readOnly={readOnly}
          {...(onSelectBenchTierMode !== undefined ? { onSelectTierMode: onSelectBenchTierMode } : {})}
          {...(onPinBenchBaseline !== undefined ? { onPinBaseline: onPinBenchBaseline } : {})}
          {...(onClearBenchBaseline !== undefined ? { onClearBaseline: onClearBenchBaseline } : {})}
          onRerun={onRerunBenchmark}
          onCancel={onCancelBenchmark}
          onClose={onCloseBenchmark}
        />
      )}
    </>
  );
}

export interface DaoDoTabPanelsProps {
  readonly activeTab: DaoTabId;
  readonly daoState: DaoDoView | null;
  readonly bundle: DaoBootstrapBundle | null;
  readonly activeWay: DaoWayGraphView | null;
  readonly selectedWayNode: DaoWayGraphNodeDto | null;
  readonly glimpseModalOpen: boolean;
  readonly glimpseModalSlot: number | null;
  readonly hasPendingGlimpse: boolean;
  readonly payWithPill: boolean;
  readonly respecPills?: number;
  readonly busy: boolean;
  readonly readOnly: boolean;
  readonly onLoadWay: (wayId: string) => void;
  readonly onConfirmUnlock: (wayId: string, startIdHint: number) => void;
  readonly onOpenGlimpseModal: (slot?: number) => void;
  readonly onCloseGlimpseModal: () => void;
  readonly onRunCommand: (cmd: DaoCommandPayload, refreshWay?: boolean) => Promise<boolean>;
  readonly onTogglePill: (val: boolean) => void;
  readonly plans: DaoPlans;
  readonly onToggleWayPlanNode: (nodeId: number) => void;
  /** Opens the toolbar's Apply confirm for the active tab. */
  readonly onRequestApplyPlan: () => void;
}

/** Way sidebar, Way Glimpse modal, and Side-Trees full overlay panel. */
export function DaoDoTabPanels({
  activeTab,
  daoState,
  bundle,
  activeWay,
  selectedWayNode,
  glimpseModalOpen,
  glimpseModalSlot,
  hasPendingGlimpse,
  payWithPill,
  respecPills = 0,
  busy,
  readOnly,
  onLoadWay,
  onConfirmUnlock,
  onOpenGlimpseModal,
  onCloseGlimpseModal,
  onRunCommand,
  onTogglePill,
  plans,
  onToggleWayPlanNode,
  onRequestApplyPlan,
}: DaoDoTabPanelsProps) {
  if (daoState === null || bundle === null) return null;
  const extras = bundle.catalogs.extras;
  const setFocusCategory = (cat: string) =>
    void onRunCommand({
      kind: "world_misc_op",
      op: "set_dao_focus_category",
      target_id: cat,
      aux_id: null,
      flag: null,
    });
  const rerollWithFocus = (focusCat?: string) => {
    const clean = (focusCat ?? "").trim();
    const run = () => void onRunCommand({ kind: "way_glimpse", slot_index: 0 }, true);
    if (clean.length > 0 && clean !== (daoState.dao_focus_category ?? "")) {
      void onRunCommand({
        kind: "world_misc_op",
        op: "set_dao_focus_category",
        target_id: clean,
        aux_id: null,
        flag: null,
      }).then(run);
    } else {
      run();
    }
  };
  return (
    <>
      {activeTab === "the_way" && (
        <WayPanel
          state={daoState}
          waysCatalog={bundle.catalogs.ways}
          {...(extras ? { wayExtrasById: extras.wayExtrasById, nodeCost: extras.wayNodeCost } : {})}
          wayPlan={plans.plan.way}
          plan={plans.overview.byTab.the_way}
          activeWay={activeWay}
          selectedWayNode={selectedWayNode}
          payWithPill={payWithPill}
          respecPills={respecPills}
          busy={busy}
          readOnly={readOnly}
          hasPendingGlimpse={hasPendingGlimpse}
          onSelectWay={onLoadWay}
          onGlimpse={(slot, focusCat) => {
            if (hasPendingGlimpse) rerollWithFocus(focusCat);
            else void onRunCommand({ kind: "way_glimpse", slot_index: slot }, true);
          }}
          onSetFocusCategory={setFocusCategory}
          onConfirmUnlock={(wid, startId) => onConfirmUnlock(wid, startId)}
          onDeclineGlimpse={() =>
            void onRunCommand({ kind: "way_apply", way_id: "decline", node_id: 0 }, true)
          }
          onOpenGlimpseModal={onOpenGlimpseModal}
          onApplyNode={(wid, nid) =>
            void onRunCommand({ kind: "way_apply", way_id: wid, node_id: nid }, true)
          }
          onTogglePlanNode={onToggleWayPlanNode}
          onResetPlan={() => plans.clearTab("the_way")}
          onRequestApplyPlan={onRequestApplyPlan}
          onUnallocateNode={(wid, nid, usePill) =>
            void onRunCommand(
              { kind: "way_unallocate", way_id: wid, node_id: nid, pay_with_pill: usePill ?? payWithPill },
              true,
            )
          }
          onTogglePill={onTogglePill}
        />
      )}

      {glimpseModalOpen && (
        <WayGlimpseModal
          offers={resolvePendingGlimpseOffers(daoState, bundle.catalogs.ways)}
          waysCatalog={bundle.catalogs.ways}
          {...(extras ? { wayExtrasById: extras.wayExtrasById } : {})}
          activeWay={activeWay}
          initialSlot={glimpseModalSlot}
          unspentPoints={daoState.budget.unspent}
          unlockedWayCount={daoState.unlocked_ways.length}
          hasFifthDaoSlot={daoState.has_fifth_dao_slot ?? null}
          avatarWayId={daoState.avatar_way_id ?? null}
          isAvatarGlimpse={daoState.is_avatar_glimpse ?? null}
          focusCategory={daoState.dao_focus_category ?? ""}
          busy={busy}
          readOnly={readOnly}
          hasPendingGlimpse={hasPendingGlimpse}
          rerollsUsed={daoState.pending_glimpse_rerolls_used}
          pinnedWayId={daoState.pending_glimpse_way_id ?? null}
          onSetFocusCategory={setFocusCategory}
          onCommitGlimpse={(slot) =>
            void onRunCommand({ kind: "way_glimpse", slot_index: slot }, true)
          }
          onRerollGlimpse={(focusCat) => rerollWithFocus(focusCat)}
          onConfirmUnlock={(wid, startId) => onConfirmUnlock(wid, startId)}
          onDeclineGlimpse={() =>
            void onRunCommand({ kind: "way_apply", way_id: "decline", node_id: 0 }, true)
          }
          onInspectWay={onLoadWay}
          onClose={onCloseGlimpseModal}
        />
      )}

      {activeTab === "side_trees" && (
        <SideTreePanel
          state={daoState}
          catalog={bundle.catalogs.sideTrees}
          sidePlan={plans.plan.side}
          plan={plans.overview.byTab.side_trees}
          payWithPill={payWithPill}
          respecPills={respecPills}
          busy={busy}
          readOnly={readOnly}
          onApply={(tid, nid) =>
            void onRunCommand({ kind: "side_tree_apply", tree_id: tid, node_id: nid })
          }
          onPlanChange={plans.setSidePlan}
          onRequestApplyPlan={onRequestApplyPlan}
          onUnallocate={(tid, nid, usePill) =>
            void onRunCommand({
              kind: "side_tree_unallocate",
              tree_id: tid,
              node_id: nid,
              pay_with_pill: usePill ?? payWithPill,
            })
          }
          onTogglePill={onTogglePill}
        />
      )}
    </>
  );
}
