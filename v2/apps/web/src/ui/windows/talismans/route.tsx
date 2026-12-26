/**
 * Auto-registered `talismans` full-screen warm-parchment 3-tab Talisman Hall
 * (`Draw`, `Arsenal`, `Wards & Guards`) backed by live `ViewReq::TalismanDetail`.
 *
 * Uses `IllustratedFrame`, interactive brush-stroke `TalismanDrawCanvas`, painted
 * `talisman_*.png` sockets, `NonCombatFxController` (`imp_cinnabar_seal` /
 * `imp_talisman_detonate` flipbooks), and `sfx_talisman_brush_seal` cues.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { InventoryView, SettingsView, TalismanDetailView } from "@ttd/bridge-types";
import { useSimSession } from "../../hud/use_world_session.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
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
import { filterSealableCombatTalismans } from "../refining/refining_logic.js";
import { hasActiveSlottedPhuBao, sumTalismanTotalCharges } from "./talisman_logic.js";
import {
  TALISMAN_BANNER_ID,
  TALISMAN_HALL_ICON,
  TALISMAN_SCREEN_STYLE,
  TALISMAN_SCROLL_STYLE,
  TALISMAN_TABS,
  type TalismanTabId,
} from "./talisman_helpers.js";
import { TalismanDrawCanvas } from "./TalismanDrawCanvas.js";
import { TalismanArsenalTab, TalismanGuardsTab, TalismanSealControlBar } from "./TalismanArsenalTab.js";

export const route: WindowRouteMeta = {
  kind: "talismans",
  surface: "full_screen",
  hotkey: "t",
  titleKey: "ui.talismans.title",
};

function resolveTalismanTab(section: string | undefined): TalismanTabId {
  return section === "arsenal" || section === "guards" || section === "draw" ? section : "draw";
}

function TalismansScreen(props: WindowRouteProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedSection = useResolvedSection("talismans", props.section);
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [tab, setTab] = useState<TalismanTabId>(() => resolveTalismanTab(resolvedSection));

  useEffect(() => {
    if (resolvedSection.length > 0) {
      setTab(resolveTalismanTab(resolvedSection));
    }
  }, [resolvedSection]);
  const [selectedPatternId, setSelectedPatternId] = useState("");
  const [selectedSealTalismanId, setSelectedSealTalismanId] = useState("");
  const [selectedSealTier, setSelectedSealTier] = useState<number>(3);
  const [selectedSealArtId, setSelectedSealArtId] = useState<string>("");
  const [selectedSealMaterialCounts, setSelectedSealMaterialCounts] = useState<Readonly<Record<string, number>>>({});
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

  const query = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    "talisman_detail",
    { kind: "talisman_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "talismans_inventory_all",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );
  const paginatedInv = usePaginatedInventory({
    firstPageItems: invQuery.data?.items,
    total: invQuery.data?.total ?? 0,
    pageSize: 500,
    category: null,
    revision,
  });

  useEffect(() => {
    if (invQuery.data === null) return;
    setSelectedSealMaterialCounts((prev) => reconcileMaterialCounts(prev, paginatedInv.items));
  }, [invQuery.data, paginatedInv.items]);

  const selectedSealMaterials = useMemo(
    () => expandMaterialCounts(selectedSealMaterialCounts),
    [selectedSealMaterialCounts],
  );

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
    opts?: { readonly verifyDrawCount?: boolean },
  ): Promise<void> => {
    const prevTotalQty = opts?.verifyDrawCount
      ? sumTalismanTotalCharges(query.data?.talismans ?? [])
      : 0;
    const prevOwnedCount = opts?.verifyDrawCount ? (query.data?.talismans.length ?? 0) : 0;
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    if (res.ok && opts?.verifyDrawCount) {
      let drawFailed = false;
      const refreshed = await fetchWindowView<TalismanDetailView & { readonly kind: "talisman_detail" }>({
        kind: "talisman_detail",
      }).catch(() => null);
      if (refreshed !== null) {
        const nextQty = sumTalismanTotalCharges(refreshed.talismans);
        drawFailed = refreshed.talismans.length <= prevOwnedCount && nextQty <= prevTotalQty;
      }
      setBusyCmd(false);
      setCmdStatus(
        drawFailed
          ? {
              ok: false,
              message: uiText(lang, "Inscription failed — ink was consumed.", "Họa phù thất bại — đã hao tốn chu sa."),
              errorCode: "draw_failed",
            }
          : res,
      );
      if (drawFailed) {
        playUiCue("refusal");
      } else {
        if (sfxCue !== undefined) playGameSfx(sfxCue);
        else playUiCue("button_click");
        if (fxCue !== undefined && fxRef.current !== null) {
          fxRef.current.trigger(fxCue, { intensity: 0.85, durationSec: 1.05 });
        }
      }
      query.refetch();
      invQuery.refetch();
      return;
    }
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (fxCue !== undefined && fxRef.current !== null) {
        fxRef.current.trigger(fxCue, { intensity: 0.85, durationSec: 1.05 });
      }
      query.refetch();
      invQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const busyOrLocked = busyCmd || props.locked;

  const data = query.data;
  const sealableArts = data?.sealable_arts ?? [];
  const itemById = useMemo(() => new Map(paginatedInv.items.map((it) => [it.id, it])), [paginatedInv.items]);
  const patternScrolls = paginatedInv.items.filter((it) =>
    it.kind.toLowerCase().includes("pattern"),
  );
  const sealableTalismans = useMemo(
    () => filterSealableCombatTalismans(data?.talismans ?? []),
    [data?.talismans],
  );
  const activeSealTalismanId =
    selectedSealTalismanId.length > 0 &&
    sealableTalismans.some((t) => t.item_id === selectedSealTalismanId)
      ? selectedSealTalismanId
      : "";
  const hasSlottedPhuBao = hasActiveSlottedPhuBao(data?.talismans ?? []);
  const isSealingPaused = data?.active_sealing_job_paused === true;
  const activeSealArtId =
    selectedSealArtId.length > 0 && sealableArts.some((a) => a.id === selectedSealArtId)
      ? selectedSealArtId
      : "";
  const activePatternId =
    selectedPatternId.length > 0
      ? selectedPatternId
      : (data?.patterns[0]?.pattern_id ?? "");
  const handlePickSealMaterial = (): void => {
    playUiCue("window_open");
    openOverlay("material_picker", "", {
      mode: "material",
      title: uiText(lang, "Select Sealing Material", "Chọn Nguyên Liệu Phong Ấn", "选择封印材料"),
      onSelect: (id: string) => {
        const maxQty = Math.max(1, Math.floor(itemById.get(id)?.qty ?? 1));
        setSelectedSealMaterialCounts((prev) => {
          const nextQty = Math.min(maxQty, (prev[id] ?? 0) + 1);
          return prev[id] === nextQty ? prev : { ...prev, [id]: nextQty };
        });
      },
    });
  };

  return (
    <div
      ref={fxStageRef}
      className="ttd-parchment-window"
      style={TALISMAN_SCREEN_STYLE}
      data-testid="window-talismans"
    >
      <div style={{ ...LIST_STACK_STYLE, ...TALISMAN_SCROLL_STYLE }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="talismans-command-status"
          >
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}

        {paginatedInv.pageError !== null && (
          <div
            style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}
            role="alert"
            data-testid="talismans-inv-page-error"
          >
            <span>
              {uiText(
                lang,
                `Failed to load remaining pattern scrolls (${paginatedInv.pageError}).`,
                `Không tải được phần phù đồ còn lại (${paginatedInv.pageError}).`,
                `加载其余符图失败（${paginatedInv.pageError}）。`,
              )}
            </span>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={paginatedInv.retryPage}>
              {uiText(lang, "Retry", "Thử lại", "重试")}
            </button>
          </div>
        )}

        {paginatedInv.loadingExtra && (
          <div style={NOTICE_STYLE} data-testid="talismans-inv-loading-extra">
            {uiText(lang, "Loading remaining pattern scrolls...", "Đang tải thêm quyển phù đồ...", "正在加载其余符图...")}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading Talisman Workshop...", "Đang tải Phù Lục Đài...")}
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
              title={uiText(lang, "Talisman & Phu Bao Workshop", "Chế Phù & Phong Ấn Phù Bảo")}
              subtitle={uiText(
                lang,
                "Inscribe cinnabar strokes, master Phù Bảo seals, and configure guardian triggers.",
                "Họa phù chu sa, lĩnh ngộ Phù Bảo và thiết lập bùa hộ thân.",
              )}
              iconUrl={TALISMAN_HALL_ICON}
              bannerId={TALISMAN_BANNER_ID}
              compact
              headerAction={
                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${data.phu_bao_blind_auto_arm ? "ttd-btn-active" : ""}`}
                    disabled={busyOrLocked || !hasSlottedPhuBao}
                    title={
                      !hasSlottedPhuBao
                        ? uiText(lang, "Requires a slotted Phù Bảo.", "Cần gắn Phù Bảo vào ô hộ thân trước.", "需要先装备符宝。")
                        : undefined
                    }
                    data-testid="btn-phu-bao-auto-arm"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "talisman_op",
                          op: "set_phu_bao_blind_auto_arm",
                          pattern_id: null,
                          item_id: null,
                          slot_index: null,
                          flag: !data.phu_bao_blind_auto_arm,
                        }),
                      )
                    }
                  >
                    {uiText(lang, "Blind Auto-Arm", "Tự Kích Hoạt Mù")}: {data.phu_bao_blind_auto_arm ? "ON" : "OFF"}
                  </button>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${data.phu_bao_safety_latch ? "ttd-btn-active" : ""}`}
                    disabled={busyOrLocked || !hasSlottedPhuBao}
                    title={
                      !hasSlottedPhuBao
                        ? uiText(lang, "Requires a slotted Phù Bảo.", "Cần gắn Phù Bảo vào ô hộ thân trước.", "需要先装备符宝。")
                        : undefined
                    }
                    data-testid="btn-phu-bao-safety-latch"
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "talisman_op",
                          op: "set_phu_bao_safety_latch",
                          pattern_id: null,
                          item_id: null,
                          slot_index: null,
                          flag: !data.phu_bao_safety_latch,
                        }),
                      )
                    }
                  >
                    {uiText(lang, "Safety Latch", "Khóa An Toàn")}: {data.phu_bao_safety_latch ? "ON" : "OFF"}
                  </button>
                </div>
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
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Sealing Exhaustion", "Hao tổn phong ấn")}</span>
                  <span style={KPI_VALUE_STYLE} data-testid="talismans-exhaustion">
                    {data.sealing_exhaustion_seasons} {uiText(lang, "seasons", "quý")}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Active Sealing Job", "Đang phong ấn")}</span>
                  <span style={KPI_VALUE_STYLE}>
                    {data.active_sealing_job ?? uiText(lang, "None", "Không")}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Patterns", "Phù văn")}</span>
                  <span style={KPI_VALUE_STYLE} data-testid="talismans-pattern-count">
                    {data.patterns.length}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Owned Talismans", "Phù đang giữ")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.talismans.length}</span>
                </div>
              </div>

              <TalismanSealControlBar
                data={data}
                lang={lang}
                busyOrLocked={busyOrLocked}
                isSealingPaused={isSealingPaused}
                sealableTalismans={sealableTalismans}
                activeSealTalismanId={activeSealTalismanId}
                onSelectSealTalisman={setSelectedSealTalismanId}
                selectedSealTier={selectedSealTier}
                onSelectSealTier={setSelectedSealTier}
                sealableArts={sealableArts}
                activeSealArtId={activeSealArtId}
                onSelectSealArt={setSelectedSealArtId}
                selectedSealMaterials={selectedSealMaterials}
                onPickSealMaterial={handlePickSealMaterial}
                onClearSealMaterials={() => setSelectedSealMaterialCounts({})}
                onRunAction={runAction}
              />

              <div style={FILTER_ROW_STYLE}>
                {TALISMAN_TABS.map((t) => (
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

            {tab === "draw" && (
              <TalismanDrawCanvas
                patterns={data.patterns}
                selectedPatternId={activePatternId}
                onSelectPattern={setSelectedPatternId}
                busyCmd={busyOrLocked}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "arsenal" && (
              <TalismanArsenalTab
                data={data}
                patternScrolls={patternScrolls}
                busyCmd={busyOrLocked}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "guards" && (
              <TalismanGuardsTab
                data={data}
                patternScrolls={patternScrolls}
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

export default TalismansScreen;
