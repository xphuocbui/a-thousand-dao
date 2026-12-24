/**
 * Auto-registered `talismans` full-screen warm-parchment 3-tab Talisman Hall
 * (`Draw`, `Arsenal`, `Wards & Guards`) backed by live `ViewReq::TalismanDetail`.
 *
 * Uses `IllustratedFrame`, interactive brush-stroke `TalismanDrawCanvas`, painted
 * `talisman_*.png` sockets, `NonCombatFxController` (`imp_cinnabar_seal` /
 * `imp_talisman_detonate` flipbooks), and `sfx_talisman_brush_seal` cues.
 */

import { useEffect, useRef, useState } from "react";
import type { InventoryView, TalismanDetailView } from "@ttd/bridge-types";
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
  WindowTooltipPortal,
  dispatchWindowCommand,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  TALISMAN_BANNER_ID,
  TALISMAN_HALL_ICON,
  TALISMAN_SCREEN_STYLE,
  TALISMAN_TABS,
  type TalismanTabId,
} from "./talisman_helpers.js";
import { TalismanDrawCanvas } from "./TalismanDrawCanvas.js";
import { TalismanArsenalTab, TalismanGuardsTab } from "./TalismanArsenalTab.js";

export const route: WindowRouteMeta = {
  kind: "talismans",
  surface: "full_screen",
  hotkey: "y",
  titleKey: "ui.talismans.title",
};

function TalismansScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [tab, setTab] = useState<TalismanTabId>("draw");
  const [selectedPatternId, setSelectedPatternId] = useState("");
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

  const query = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    "talisman_detail",
    { kind: "talisman_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "talismans_pattern_scrolls",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 200 },
  );

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "seal_glow" | "talisman",
    sfxCue?: "craft_talisman" | "sfx_talisman_brush_seal",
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
        fxRef.current.trigger(fxCue, { intensity: 0.85, durationSec: 1.05 }, performance.now());
        fxRef.current.advance(0.18);
      }
      query.refetch();
      invQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const data = query.data;
  const patternScrolls = (invQuery.data?.items ?? []).filter((it) =>
    it.kind.toLowerCase().includes("pattern"),
  );
  const activePatternId =
    selectedPatternId.length > 0
      ? selectedPatternId
      : (data?.patterns[0]?.pattern_id ?? "");

  return (
    <div
      ref={fxStageRef}
      className="ttd-parchment-window"
      style={TALISMAN_SCREEN_STYLE}
      data-testid="window-talismans"
    >
      <WindowTooltipPortal />

      <div style={{ ...LIST_STACK_STYLE, position: "relative", zIndex: 10 }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="talismans-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading Talisman Workshop...", "Đang tải Phù Lục Đài...")}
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
                    disabled={busyCmd}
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
                    disabled={busyCmd}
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

              {data.active_sealing_job !== null && (
                <div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "talisman_op",
                          op: "cancel_sealing_job",
                          pattern_id: data.active_sealing_job,
                          item_id: null,
                          slot_index: null,
                          flag: null,
                        }),
                      )
                    }
                  >
                    {uiText(lang, "Cancel Sealing Job", "Hủy Công Việc Phong Ấn")}
                  </button>
                </div>
              )}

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
                busyCmd={busyCmd}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "arsenal" && (
              <TalismanArsenalTab
                data={data}
                patternScrolls={patternScrolls}
                busyCmd={busyCmd}
                lang={lang}
                onRunAction={runAction}
              />
            )}

            {tab === "guards" && (
              <TalismanGuardsTab
                data={data}
                patternScrolls={patternScrolls}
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

export default TalismansScreen;
