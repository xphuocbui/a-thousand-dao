/**
 * Auto-registered `abode` full-screen warm-parchment Cave Abode sanctuary backed by
 * live `ViewReq::AbodeDetail`.
 *
 * Uses real painted `bubble_abode.png`, `resolvePlaceArt`, `herb_*.png`,
 * `resolveBuildingIcon`, `ho_thanh_dai_tran.png`, `BuildPreflightStrip`,
 * `IllustratedFrame`, `ttd-kit-bar-trough` Qi meters, `NonCombatFxController`
 * (`abode_heal` / `harvest` flipbooks + `spirit_array` backdrop), and audio cues.
 */

import { useEffect, useRef, useState } from "react";
import type { AbodeDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { BuildPreflightStrip, type PreflightBadgeItem } from "../../components/BuildPreflightStrip.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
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
import {
  ABODE_EMBLEM_URL,
  ABODE_HUD_LT_URL,
  ABODE_HUD_QI_URL,
  ABODE_HUD_SECT_URL,
  ABODE_SCREEN_STYLE,
  ABODE_TWO_COL_STYLE,
  resolveAbodePlacePlate,
} from "./abode_helpers.js";
import { AbodePlotsSection } from "./AbodePlotsSection.js";
import { AbodeWorksSection } from "./AbodeWorksSection.js";

export const route: WindowRouteMeta = {
  kind: "abode",
  surface: "full_screen",
  hotkey: "a",
  titleKey: "ui.abode.title",
};

function AbodeScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [selectedHerb, setSelectedHerb] = useState<string>("");
  const [sleepSeasons, setSleepSeasons] = useState<number>(4);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "abode_detail",
    { kind: "abode_detail" },
  );

  const data = query.data;

  useEffect(() => {
    const controller = new NonCombatFxController(false);
    fxRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
      controller.attachSpiritArrayLayer(1);
    }
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    if (data === null || fxRef.current === null) return;
    fxRef.current.attachSpiritArrayLayer(Math.max(1, data.array_level));
  }, [data?.array_level]);

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
    sfxCue?: "sfx_field_plant" | "sfx_field_harvest",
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
        fxRef.current.trigger(fxCue, { intensity: 0.78, durationSec: 1.1 }, performance.now());
        fxRef.current.advance(0.18);
      }
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const activeHerb = selectedHerb.length > 0 ? selectedHerb : (data?.known_herbs[0] ?? "");
  const qiPct = data !== null ? Math.max(8, Math.min(100, (data.qi_density / 4.0) * 100)) : 0;

  const preflightItems: PreflightBadgeItem[] = [];
  if (data !== null) {
    preflightItems.push({
      id: "abode_status",
      label: data.has_abode
        ? uiText(lang, `Grade ${data.abode_grade} Sanctuary`, `Động Phủ Bậc ${data.abode_grade}`)
        : uiText(lang, "Unclaimed Grounds", "Chưa Khai Phủ"),
      tone: data.has_abode ? "ok" : "warn",
      icon: data.has_abode ? "ok" : "warn",
    });
    preflightItems.push({
      id: "upkeep",
      label:
        data.unpaid_seasons > 0
          ? uiText(lang, `${data.unpaid_seasons} Unpaid Seasons`, `Nợ ${data.unpaid_seasons} Quý`)
          : uiText(lang, "Upkeep Current", "Không Nợ Phí"),
      tone: data.unpaid_seasons > 0 ? "error" : "ok",
      icon: data.unpaid_seasons > 0 ? "lock" : "ok",
    });
    const ripe = data.plots.filter((p) => p.ripe).length;
    if (ripe > 0) {
      preflightItems.push({
        id: "ripe_herbs",
        label: uiText(lang, `${ripe} Ripe Plots`, `${ripe} Ruộng Đã Chín`),
        tone: "ok",
        icon: "ok",
      });
    }
  }

  return (
    <div
      ref={fxStageRef}
      className="ttd-parchment-window"
      style={ABODE_SCREEN_STYLE}
      data-testid="window-abode"
    >
      <WindowTooltipPortal />

      <div style={{ ...LIST_STACK_STYLE, position: "relative", zIndex: 10 }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="abode-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading Cave Abode...", "Đang tải Động Phủ...")}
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
              title={data.place_name}
              subtitle={uiText(
                lang,
                "Cultivate ambient spiritual qi, tend medicinal plots, and erect protective formations.",
                "Tụ hội linh khí, chăm sóc dược viên và bố trí hộ phủ đại trận.",
              )}
              iconUrl={ABODE_EMBLEM_URL}
              realmTone={Math.max(0, data.abode_grade)}
              testId="abode-hero-frame"
              badge={
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }}>
                  {data.has_abode
                    ? `${uiText(lang, "Grade", "Bậc")} ${data.abode_grade}`
                    : uiText(lang, "Unclaimed", "Chưa khai phủ")}
                </span>
              }
              headerAction={
                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd}
                    data-testid="btn-abode-open"
                    onClick={() =>
                      void runAction(
                        () =>
                          dispatchWindowCommand(
                            data.has_abode
                              ? {
                                  kind: "abode_op",
                                  op: "take_residence",
                                  place_id: data.place_id,
                                  work_id: null,
                                  herb_id: null,
                                  plot_index: null,
                                  seasons: null,
                                }
                              : {
                                  kind: "craft_action",
                                  action: "claim_abode",
                                  recipe_id: data.place_id ?? "",
                                  qty: 1,
                                  target_item_id: null,
                                },
                          ),
                        "abode_heal",
                      )
                    }
                  >
                    {data.has_abode
                      ? uiText(lang, "Take Residence", "Nhập Trú")
                      : uiText(lang, "Claim Abode", "Khai Động Phủ")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-abode-raise"
                    onClick={() =>
                      void runAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "craft_action",
                            action: "raise_abode",
                            recipe_id: data.place_id ?? "",
                            qty: 1,
                            target_item_id: null,
                          }),
                        "abode_heal",
                      )
                    }
                  >
                    {uiText(lang, "Raise Grade", "Nâng Bậc")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-abode-op-open"
                    onClick={() =>
                      void runAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "abode_op",
                            op: "open_abode",
                            place_id: data.place_id,
                            work_id: null,
                            herb_id: null,
                            plot_index: null,
                            seasons: null,
                          }),
                        "abode_heal",
                      )
                    }
                  >
                    {uiText(lang, "Inspect Grounds", "Khảo Sát")}
                  </button>
                </div>
              }
            >
              <div style={{ display: "flex", gap: 12, flexWrap: "wrap", alignItems: "center" }}>
                <div
                  style={{
                    width: 148,
                    height: 92,
                    flexShrink: 0,
                    borderRadius: 4,
                    overflow: "hidden",
                    border: "1.5px solid var(--ttd-sepia-line)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                  }}
                >
                  <img
                    src={resolveAbodePlacePlate(data.place_id)}
                    alt={data.place_name}
                    style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                  />
                </div>

                <div style={{ flex: 1, minWidth: 220, display: "flex", flexDirection: "column", gap: 8 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                    <span
                      style={{
                        fontFamily: "var(--ttd-font-heading)",
                        fontSize: "var(--ttd-text-heading)",
                        fontWeight: 600,
                        color: "var(--ttd-ink-gilt)",
                      }}
                      data-testid="abode-place-name"
                    >
                      {data.place_name}
                    </span>
                    {data.abode_slot !== null && (
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(data.abode_slot)}</span>
                    )}
                    {data.place_id !== null && (
                      <EntityLink
                        entityKey={data.place_id}
                        label={data.place_id}
                        targetKind="provinces"
                      />
                    )}
                  </div>

                  <div
                    style={{
                      display: "grid",
                      gridTemplateColumns: "repeat(auto-fit, minmax(120px, 1fr))",
                      gap: 6,
                    }}
                  >
                    <div style={KPI_BOX_STYLE}>
                      <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                        <img src={ABODE_HUD_QI_URL} alt="" aria-hidden="true" width={12} height={12} />
                        {uiText(lang, "Qi Density", "Mật độ linh khí")}
                      </span>
                      <span style={KPI_VALUE_STYLE} data-testid="abode-qi-density">
                        {formatNum(data.qi_density, 2)}x
                      </span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                        <img src={ABODE_HUD_SECT_URL} alt="" aria-hidden="true" width={12} height={12} />
                        {uiText(lang, "Tu Linh Array", "Tụ Linh Trận")}
                      </span>
                      <span style={KPI_VALUE_STYLE} data-testid="abode-array-level">
                        {uiText(lang, `Lv. ${data.array_level}`, `Cấp ${data.array_level}`)}
                      </span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>
                        {uiText(lang, "Unpaid Seasons", "Quý nợ thuê")}
                      </span>
                      <span
                        style={{
                          ...KPI_VALUE_STYLE,
                          color:
                            data.unpaid_seasons > 0
                              ? "var(--ttd-cinnabar-light)"
                              : "var(--ttd-jade)",
                        }}
                      >
                        {data.unpaid_seasons}
                      </span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                        <img src={ABODE_HUD_LT_URL} alt="" aria-hidden="true" width={12} height={12} />
                        {uiText(lang, "Player Balance", "Linh thạch")}
                      </span>
                      <span style={KPI_VALUE_STYLE} data-testid="abode-balance">
                        {formatLt(data.player_balance)}
                      </span>
                    </div>
                  </div>

                  <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
                    <div
                      style={{
                        height: "100%",
                        width: `${qiPct.toFixed(1)}%`,
                        backgroundColor: "var(--ttd-cult-bar-fill)",
                        borderRadius: 2,
                      }}
                    />
                  </div>
                </div>
              </div>

              <BuildPreflightStrip
                items={preflightItems}
                lang={lang}
                compact
                testId="abode-preflight"
              />
            </IllustratedFrame>

            <div style={ABODE_TWO_COL_STYLE}>
              <AbodePlotsSection
                data={data}
                lang={lang}
                activeHerb={activeHerb}
                onSelectHerb={setSelectedHerb}
                busyCmd={busyCmd}
                onRunAction={runAction}
              />
              <AbodeWorksSection
                data={data}
                lang={lang}
                sleepSeasons={sleepSeasons}
                onChangeSleepSeasons={setSleepSeasons}
                busyCmd={busyCmd}
                onRunAction={runAction}
              />
            </div>
          </>
        )}
      </div>
    </div>
  );
}

export default AbodeScreen;
