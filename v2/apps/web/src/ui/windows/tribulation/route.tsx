/**
 * Auto-registered `tribulation` full screen backed by live `ViewReq::TribulationDetail`.
 *
 * Presents breakthrough preparation, boss preview, `BuildPreflightStrip` warnings,
 * survival estimate gauge, strike playback link, `NonCombatFxController` preview
 * aura (strictly honoring `reduced_motion` and `<= 3 flash/s`), and reward selection
 * via `Command::ChooseTribulationReward`.
 */

import { useEffect, useRef, useState } from "react";
import type { TribulationDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { BuildPreflightStrip, type PreflightBadgeItem } from "../../components/BuildPreflightStrip.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceholderArt,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatNum,
  formatRealm,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "tribulation",
  surface: "full_screen",
  titleKey: "ui.tribulation.title",
};

function TribulationScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxControllerRef = useRef<NonCombatFxController | null>(null);
  const [selectedReward, setSelectedReward] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<TribulationDetailView & { readonly kind: "tribulation_detail" }>(
    "tribulation_detail",
    { kind: "tribulation_detail" },
  );

  useEffect(() => {
    const controller = new NonCombatFxController(false);
    fxControllerRef.current = controller;
    if (fxStageRef.current !== null) {
      controller.attachOverlay(fxStageRef.current);
    }
    return () => {
      controller.dispose();
      fxControllerRef.current = null;
    };
  }, []);

  const triggerPreviewAura = (): void => {
    const controller = fxControllerRef.current;
    if (controller === null) return;
    controller.trigger("breakthrough_aura", { intensity: 0.72, durationSec: 1.2 }, performance.now());
    controller.advance(0.18);
  };

  const runCommand = async (
    fn: () => Promise<WindowCommandResult>,
    pulse = false,
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (pulse) triggerPreviewAura();
      query.refetch();
    }
  };

  const data = query.data;
  const activeReward =
    selectedReward.length > 0
      ? selectedReward
      : (data?.rewards[0]?.reward_id ?? "");

  const preflightItems: PreflightBadgeItem[] = [];
  if (data !== null) {
    const survivalPct = Math.round(data.survival_estimate * 100);
    preflightItems.push({
      id: "survival",
      label: uiText(lang, `Survival ${survivalPct}%`, `Sống sót ${survivalPct}%`),
      tone: survivalPct >= 70 ? "ok" : survivalPct >= 45 ? "warn" : "error",
      icon: survivalPct >= 70 ? "ok" : survivalPct >= 45 ? "warn" : "lock",
      targetKind: "character",
    });
    preflightItems.push({
      id: "waves",
      label: uiText(lang, `${data.strike_waves} Strike Waves`, `${data.strike_waves} Đợt Lôi Kiếp`),
      tone: data.strike_waves >= 5 ? "warn" : "neutral",
      icon: data.strike_waves >= 5 ? "warn" : "ok",
    });
    preflightItems.push({
      id: "talismans",
      label: uiText(lang, "Check Defense Talismans", "Kiểm Tra Hộ Thân Phù"),
      tone: "warn",
      icon: "warn",
      targetKind: "inventory",
    });
  }

  return (
    <div
      ref={fxStageRef}
      data-testid="window-tribulation"
      style={{
        position: "relative",
        height: "100%",
        overflowY: "auto",
        padding: 16,
        backgroundColor: "var(--ttd-rosewood)",
      }}
    >
      <WindowTooltipPortal />

      <div style={{ ...LIST_STACK_STYLE, maxWidth: 960, margin: "0 auto", position: "relative", zIndex: 10 }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="tribulation-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Reading heavenly tribulation forecast...", "Đang tải thiên kiếp dự báo...")}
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
              title={uiText(lang, "Heavenly Tribulation Gate", "Thiên Kiếp Độ Phá")}
              subtitle={`${formatRealm(data.current_realm_index, lang)} → ${data.target_realm_name}`}
              emblemLabel="KIẾP"
              realmTone={data.target_realm_index}
              testId="tribulation-header-frame"
              badge={
                <span
                  style={{
                    ...PILL_BADGE_STYLE,
                    borderColor: data.pending ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                    color: data.pending ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                  }}
                >
                  {data.pending
                    ? uiText(lang, "Active Crisis", "Đang Độ Kiếp")
                    : uiText(lang, "Preparation", "Chuẩn Bị")}
                </span>
              }
              headerAction={
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid="btn-tribulation-preview-aura"
                  onClick={triggerPreviewAura}
                >
                  {uiText(lang, "Aura Pulse", "Xem Hào Quang")}
                </button>
              }
            >
              <div style={{ display: "flex", gap: 14, flexWrap: "wrap", alignItems: "center" }}>
                <PlaceholderArt
                  width={92}
                  height={92}
                  label="BOSS"
                  title={data.boss_name}
                />
                <div style={{ flex: 1, minWidth: 220, display: "flex", flexDirection: "column", gap: 8 }}>
                  <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-amber-wood)" }} data-testid="tribulation-boss-name">
                    {data.boss_name}
                  </div>
                  <div
                    style={{
                      display: "grid",
                      gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
                      gap: 8,
                    }}
                  >
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Target Realm", "Cảnh Giới Đích")}</span>
                      <span style={KPI_VALUE_STYLE}>{data.target_realm_name}</span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Strike Waves", "Số Đợt Sét")}</span>
                      <span style={KPI_VALUE_STYLE}>{data.strike_waves}</span>
                    </div>
                    <div style={KPI_BOX_STYLE}>
                      <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Survival Odds", "Xác Suất Sống")}</span>
                      <span
                        style={{
                          ...KPI_VALUE_STYLE,
                          color: data.survival_estimate >= 0.7 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                        }}
                      >
                        {formatNum(data.survival_estimate * 100, 0)}%
                      </span>
                    </div>
                  </div>
                  <div
                    style={{
                      height: 8,
                      borderRadius: 4,
                      backgroundColor: "var(--ttd-tile-edge)",
                      border: "1px solid var(--ttd-gilt)",
                      overflow: "hidden",
                    }}
                  >
                    <div
                      style={{
                        height: "100%",
                        width: `${Math.max(4, Math.min(100, data.survival_estimate * 100)).toFixed(1)}%`,
                        backgroundColor:
                          data.survival_estimate >= 0.7
                            ? "var(--ttd-jade)"
                            : data.survival_estimate >= 0.45
                              ? "var(--ttd-amber-wood)"
                              : "var(--ttd-cinnabar-light)",
                      }}
                    />
                  </div>
                </div>
              </div>

              <BuildPreflightStrip
                items={preflightItems}
                lang={lang}
                testId="tribulation-preflight"
              />

              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd}
                  data-testid="btn-tribulation-attempt"
                  onClick={() =>
                    void runCommand(
                      () =>
                        dispatchWindowCommand({
                          kind: "attempt_breakthrough",
                          pill_item_id: null,
                          use_talisman: true,
                        }),
                      true,
                    )
                  }
                >
                  {uiText(lang, "Attempt Breakthrough", "Bắt Đầu Độ Kiếp")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  data-testid="btn-tribulation-playback"
                  onClick={() =>
                    navigateToWindow(
                      "fight",
                      data.replay_fight_id ?? data.person_id ?? "",
                      "playback",
                    )
                  }
                >
                  {data.replay_fight_id !== null
                    ? uiText(lang, "View Strike Playback", "Xem Lại Lôi Kiếp")
                    : uiText(lang, "Open Fight Preview", "Xem Trận Mẫu")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  onClick={() => navigateToWindow("dao_do", data.person_id ?? "")}
                >
                  {uiText(lang, "Open Dao Do", "Mở Đạo Đồ")}
                </button>
              </div>
            </IllustratedFrame>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Post-Tribulation Rewards", "Thưởng Sau Độ Kiếp")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.rewards.length}</span>
              </h3>
              <div
                style={{
                  display: "grid",
                  gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))",
                  gap: 8,
                }}
              >
                {data.rewards.map((reward) => {
                  const selected = activeReward === reward.reward_id;
                  return (
                    <button
                      key={reward.reward_id}
                      type="button"
                      data-testid={`tribulation-reward-${reward.reward_id}`}
                      onClick={() => setSelectedReward(reward.reward_id)}
                      style={{
                        display: "flex",
                        flexDirection: "column",
                        gap: 4,
                        padding: 10,
                        borderRadius: 4,
                        border: `1px solid ${selected ? "var(--ttd-amber-wood)" : "var(--ttd-gilt)"}`,
                        backgroundColor: selected ? "var(--ttd-parchment-dim)" : "var(--ttd-recess)",
                        color: "var(--ttd-bone)",
                        fontFamily: "var(--ttd-font-body)",
                        textAlign: "left",
                        cursor: "pointer",
                      }}
                    >
                      <strong style={{ color: "var(--ttd-brass)", fontSize: "var(--ttd-text-small)" }}>
                        {reward.title}
                      </strong>
                      <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                        {reward.summary}
                      </span>
                    </button>
                  );
                })}
              </div>
              <div>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd || activeReward.length === 0}
                  data-testid="btn-tribulation-claim-reward"
                  onClick={() =>
                    void runCommand(
                      () =>
                        dispatchWindowCommand({
                          kind: "choose_tribulation_reward",
                          reward_id: activeReward,
                        }),
                      true,
                    )
                  }
                >
                  {uiText(lang, "Choose Selected Reward", "Chọn Phần Thưởng")}
                </button>
              </div>
            </section>

            {data.prep_notes.length > 0 && (
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Preparation Notes", "Ghi Chú Chuẩn Bị")}</span>
                </h3>
                <ul style={{ margin: 0, paddingLeft: 18, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-parchment)" }}>
                  {data.prep_notes.map((note, idx) => (
                    <li key={`prep-${idx}`}>{note}</li>
                  ))}
                </ul>
              </section>
            )}
          </>
        )}
      </div>
    </div>
  );
}

export default TribulationScreen;
