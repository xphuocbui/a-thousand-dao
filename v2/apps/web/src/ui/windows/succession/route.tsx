/**
 * Auto-registered `succession` full-screen Samsara & Succession hall backed by live
 * `ViewReq::SuccessionDetail`.
 *
 * Fixes RC08-P0-05 (post-death lock sync & exit on completion without dead Escape loops),
 * RC08-P1-33 (item lock filtering & pagination beyond 500), RC08-P1-45 (Karma balance &
 * per-heir cost display, aligned retire gate, canonical Deity Transformation naming),
 * RC08-P1-47 (`locked` guard preserving post-death actions), RC08-P2-04 (`zh_CN`),
 * RC08-P3-09 (removed redundant `WindowTooltipPortal`), and RC08-P3-10 testid rename.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { InventoryView, SettingsView, SuccessionDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  clearPostDeathSuccession,
  closeActiveFullScreen,
  formatLt,
  formatNum,
  formatRealm,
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
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../character/portrait_resolver.js";
import {
  SUCCESSION_BANNER_ID,
  SUCCESSION_MEMORIAL_ICON,
  SUCCESSION_SEAL_JADE,
  SUCCESSION_SEAL_VERMILION,
  buildSuccessionLineageGraph,
} from "./succession_helpers.js";
import { SuccessionActionBar, type SuccessionArmedAction } from "./SuccessionActionBar.js";
import {
  SuccessionHeirloomsSection,
  SuccessionHeirsSection,
  type ExtendedHeirCandidateDto,
  type ExtendedItemCardDto,
} from "./SuccessionHeirGrid.js";
import { useSuccessionInventory } from "./use_succession_inventory.js";

export const route: WindowRouteMeta = {
  kind: "succession",
  surface: "full_screen",
  titleKey: "ui.succession.title",
};

type ExtendedSuccessionDetailView = Omit<SuccessionDetailView, "heirs"> & {
  readonly heirs: ExtendedHeirCandidateDto[];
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
  const [selectedHeirId, setSelectedHeirId] = useState<string | null>(null);
  const [armedAction, setArmedAction] = useState<SuccessionArmedAction | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [loadingStalled, setLoadingStalled] = useState(false);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());

  // RC508-P3-20: disarm confirmation whenever the selected heir changes.
  useEffect(() => {
    setArmedAction(null);
  }, [selectedHeirId]);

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
      controller.attachSamsaraBackdrop();
    }
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const query = useWindowQuery<ExtendedSuccessionDetailView & { readonly kind: "succession_detail" }>(
    "succession_detail",
    { kind: "succession_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "succession_heirlooms_inv",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );

  const data = query.data;
  const activeHeirObj =
    selectedHeirId !== null
      ? (data?.heirs.find((h) => h.person_id === selectedHeirId) ?? data?.heirs[0] ?? null)
      : (data?.heirs[0] ?? null);

  const { allInvItems, transferableHeirlooms, lockFlagsVerified, invPageError } =
    useSuccessionInventory(
      invQuery.data?.items as readonly ExtendedItemCardDto[] | undefined,
      invQuery.data?.total ?? 0,
      revision,
      activeHeirObj?.realm_index ?? null,
    );

  // Reveal Retry / Return to Title fallback if loading stalls under post-death lock.
  useEffect(() => {
    if (!query.loading || data !== null) {
      setLoadingStalled(false);
      return undefined;
    }
    const timer = setTimeout(() => setLoadingStalled(true), 5000);
    return () => clearTimeout(timer);
  }, [data, query.loading]);

  // Keep shell post-death lock synchronized with live `data.post_death`.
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
      setArmedAction(null);
      query.refetch();
      invQuery.refetch();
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
    onSetPostDeathLock?.(false);
    requestFullScreenClose(onClose, true);
    openOverlay("title_new_game");
  };

  // Preserve post-death action interactivity when shell passes `locked={busy || isFullScreenLocked}`.
  const actionDisabled = busyCmd || (!(data?.post_death ?? false) && locked);
  const karmaTotal = data !== null ? data.karma_total : null;
  const activeHeir = activeHeirObj?.person_id ?? null;
  const activeHeirKarmaCost =
    activeHeirObj !== null && typeof activeHeirObj.karma_cost === "number"
      ? activeHeirObj.karma_cost
      : null;
  const insufficientKarma =
    karmaTotal !== null && activeHeirKarmaCost !== null && karmaTotal < activeHeirKarmaCost;

  const canRetirePeacefully = data !== null ? data.can_retire_peacefully : false;

  const handleLivingExit = (): void => {
    requestFullScreenClose(onClose, true);
  };

  const lineageGraph = useMemo(() => {
    if (data === null) return null;
    return buildSuccessionLineageGraph(data, manifest);
  }, [data, manifest]);

  return (
    <div
      ref={fxStageRef}
      data-testid="window-succession"
      data-post-death={data?.post_death ? "true" : "false"}
      style={{
        position: "relative",
        height: "100%",
        overflow: "hidden",
        backgroundColor: "var(--ttd-lacquer-deep)",
      }}
    >
      <img
        src={WATERMARK_BAGUA_URL}
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          right: "4%",
          bottom: "4%",
          width: 280,
          height: 280,
          objectFit: "contain",
          opacity: 0.06,
          pointerEvents: "none",
          zIndex: 1,
        }}
      />

      <div
        style={{
          position: "relative",
          zIndex: 10,
          height: "100%",
          overflowY: "auto",
          overflowX: "hidden",
          padding: 16,
        }}
      >
        <div style={{ ...LIST_STACK_STYLE, maxWidth: 980, margin: "0 auto" }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="succession-command-status"
          >
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}

        {invPageError !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="succession-inv-page-warning">
            {uiText(
              lang,
              `Partial heirloom list loaded (pagination error: ${invPageError}).`,
              `Chỉ tải được một phần di vật (lỗi phân trang: ${invPageError}).`,
              `仅载入部分遗物（分页失败：${invPageError}）。`,
            )}
          </div>
        )}

        {query.loading && data === null && (
          <div style={{ ...NOTICE_STYLE, display: "flex", flexDirection: "column", gap: 6 }}>
            <span>
              {uiText(lang, "Loading lineage ledger...", "Đang tải sổ truyền thừa...", "正在载入传承录...")}
            </span>
            {loadingStalled && (
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid="btn-succession-loading-retry"
                  onClick={() => query.refetch()}
                >
                  {uiText(lang, "Retry", "Thử lại", "重试")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  data-testid="btn-succession-loading-title"
                  onClick={handleReturnToTitle}
                >
                  {uiText(lang, "Return to Title", "Về màn hình chính", "返回标题")}
                </button>
              </div>
            )}
          </div>
        )}

        {query.error !== null && (
          <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", flexDirection: "column", gap: 6 }} role="alert" data-testid="succession-error-box">
            <span>{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</span>
            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                data-testid="btn-succession-retry"
                onClick={() => query.refetch()}
              >
                {uiText(lang, "Retry", "Thử lại", "重试")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                data-testid="btn-succession-error-title"
                onClick={handleReturnToTitle}
              >
                {uiText(lang, "Return to Title", "Về màn hình chính", "返回标题")}
              </button>
            </div>
          </div>
        )}

        {data !== null && (
          <div className="ttd-parchment-window" style={{ borderRadius: 6, padding: 12, display: "flex", flexDirection: "column", gap: 12 }}>
            <IllustratedFrame
              title={
                data.post_death
                  ? uiText(lang, "Legacy & Succession", "Di Trạch & Truyền Thừa", "遗泽与传承")
                  : uiText(lang, "Lineage & Heir Planning", "Gia Tộc & Người Kế Vị", "世系与继承筹划")
              }
              subtitle={
                data.death_cause !== null
                  ? `${data.person_name} — ${data.death_cause}`
                  : data.person_name
              }
              iconUrl={data.post_death ? SUCCESSION_SEAL_VERMILION : SUCCESSION_SEAL_JADE}
              bannerId={SUCCESSION_BANNER_ID}
              realmTone={data.peak_realm_index}
              badge={
                <span
                  style={{
                    ...PILL_BADGE_STYLE,
                    borderColor: data.post_death ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                    color: data.post_death ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                  }}
                >
                  {data.post_death
                    ? uiText(lang, "Fallen (Back Locked)", "Đã Vẫn Lạc", "已陨落（锁定）")
                    : uiText(lang, "Living", "Còn Sống", "在世")}
                </span>
              }
            >
              <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(140px, 1fr))", gap: 8 }}>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Age", "Tuổi thọ", "寿元")}</span>
                  <span style={KPI_VALUE_STYLE}>{formatNum(data.age, 1)}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Peak Realm", "Cảnh giới cao nhất", "最高境界")}</span>
                  <span style={KPI_VALUE_STYLE}>{formatRealm(data.peak_realm_index, lang)}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Estate", "Di sản", "家产")}</span>
                  <span style={KPI_VALUE_STYLE}>{formatLt(data.estate_lt)}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Past Lives", "Tiền kiếp", "前世")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.past_lives_count}</span>
                </div>
                {karmaTotal !== null && (
                  <div style={KPI_BOX_STYLE}>
                    <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Karma", "Nghiệp lực", "业力")}</span>
                    <span style={KPI_VALUE_STYLE} data-testid="succession-karma-total">{karmaTotal}</span>
                  </div>
                )}
              </div>

              {data.post_death && (
                <div style={ERROR_NOTICE_STYLE}>
                  {uiText(
                    lang,
                    "This life has ended. Return-to-map is disabled until you choose an heir, reincarnate, or detach to Observer mode.",
                    "Đời này đã khép lại. Không thể quay về bản đồ trước khi chọn người kế vị, luân hồi hoặc chuyển sang Quan Sát.",
                    "此世已终。须择定继承人、转世或转为观察模式后方可返回地图。",
                  )}
                </div>
              )}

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
                armedAction={armedAction}
                onArm={setArmedAction}
                busyCmd={busyCmd}
                actionDisabled={actionDisabled}
                lang={lang}
                onLivingExit={handleLivingExit}
                onRunAction={runAction}
              />
            </IllustratedFrame>

            {lineageGraph !== null && (
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                    <img src={SUCCESSION_MEMORIAL_ICON} alt="" aria-hidden="true" width={16} height={16} />
                    {uiText(lang, "Blood & Master-Disciple Lineage Tree", "Gia Phả Huyết Mạch & Sư Môn", "血脉与师门谱系")}
                  </span>
                </h3>
                <LineageTreeCanvas
                  nodes={lineageGraph.nodes}
                  edges={lineageGraph.edges}
                  locale={lang}
                  height={250}
                  onSelectPerson={(personId) => {
                    if (data.heirs.some((h) => h.person_id === personId)) {
                      setSelectedHeirId(personId);
                    } else {
                      navigateToWindow("character", personId);
                    }
                  }}
                />
              </section>
            )}

            <SuccessionHeirloomsSection
              items={transferableHeirlooms}
              totalItems={invQuery.data?.total ?? allInvItems.length}
              lockFlagsVerified={lockFlagsVerified}
              lang={lang}
            />

            <SuccessionHeirsSection
              heirs={data.heirs}
              activeHeirId={activeHeir}
              karmaTotal={karmaTotal}
              manifest={manifest}
              lang={lang}
              onSelectHeir={setSelectedHeirId}
            />
          </div>
        )}
        </div>
      </div>
    </div>
  );
}

export default SuccessionScreen;
